#include "Skills/StillbladeCounter/StillbladeCounter.h"

#include "Skills/Backstab/ControlLease.h"
#include "Skills/Pose/FullPose14.h"
#include "Skills/Pose/Pose14.h"
#include "Skills/Pose/Resource.h"
#include "Skills/Poise.h"
#include "Skills/Skills.h"
#include "Skills/StillbladeCounter/KatanaClip.h"
#include "Skills/StillbladeCounter/KatanaEffects.h"

#include <cctype>
#include <condition_variable>
#include <cstring>
#include <format>
#include <unordered_map>

namespace {
using namespace AoT::Pose;
constexpr auto skill = AoT::Skills::Id::StillbladeCounter;
// The approved list (D1215): 2.5x the katana on the cut.
constexpr float cutScale = 2.5f;
using Clock = std::chrono::steady_clock;
using Player = RE::PlayerCharacter;
using Controls = RE::UserEvents::USER_EVENT_FLAG;
using Frame = Pose14::Joint;
enum class Phase { idle, binding, enter, armed, strike, exit };

constexpr auto fieldTime = std::chrono::seconds(10);
constexpr auto bindTime = std::chrono::milliseconds(400);
constexpr auto scanInterval = std::chrono::milliseconds(30);
constexpr auto timeToHit = (KatanaClip::hit - KatanaClip::enter) / KatanaClip::fps;
constexpr float hitTolerance = 28.f;
constexpr float pushForce = 2.5f;
constexpr float blendOut = .16f;
constexpr auto fixedControls = static_cast<unsigned>(Controls::kMovement) |
    static_cast<unsigned>(Controls::kJumping);
static_assert(KatanaClip::frames <= Pose14::frames);

constexpr bool ReadyToDraw(float distance, float closing, float scale)
{
    if (distance > KatanaClip::fieldRadius * scale) {
        return false;
    }
    return distance <= KatanaClip::strikeRadius * scale || (closing >= 25.f * scale &&
        distance - closing * timeToHit <= (KatanaClip::strikeRadius + 12.f) * scale);
}

static_assert(ReadyToDraw(108.f, 0.f, 1.f));
static_assert(!ReadyToDraw(150.f, 0.f, 1.f));
static_assert(ReadyToDraw(150.f, 150.f, 1.f));
static_assert(!ReadyToDraw(163.f, 400.f, 1.f));

Frame props[2][KatanaClip::frames]{};
// The two third-person banks, copied into the shared clip buffer on each start.
std::span<const std::byte> bank;
std::atomic_bool active{}, queued{};
std::atomic_uint generation{};
std::mutex timerMutex;
std::condition_variable_any wake;
std::jthread timer;
ControlLease controls;
KatanaEffects::Scene effects;
Phase phase{Phase::idle};
Clock::time_point since;
Clock::time_point scannedAt;
RE::TESObjectCELL* cell{};
RE::FormID weaponId{};
RE::ActorHandle target;
RE::NiPoint3 origin{};
std::unordered_map<RE::FormID, float> previousDistances;
float frame{}, strikeFrom{}, exitFrame{}, facing{};
bool female{}, swung{}, contacted{};
// D1946: what one use did, for the use line.
RE::FormID useTarget{};
std::uint32_t useHits{};
float useDamage{};

// How a katana is recognized (D1215): the WeapTypeKatana keyword of the
// katana frameworks, or "katana" (or a Blades sword) in the name or the model
// path. The name is the translated one; the model path and the keyword are
// what work in every language.
const RE::TESObjectWEAP* Katana(Player* player)
{
    auto* equipped = player ? player->GetEquippedObject(false) : nullptr;
    const auto* weapon = equipped ? equipped->As<RE::TESObjectWEAP>() : nullptr;
    if (!weapon || !weapon->IsOneHandedSword() || player->GetEquippedObject(true)) {
        return nullptr;
    }
    const auto isKatana = [](const char* name) {
        std::string label = name ? name : "";
        std::ranges::transform(label, label.begin(), [](unsigned char c) { return static_cast<char>(std::tolower(c)); });
        return label.contains("katana") || label.contains("bladessword") ||
            label.contains("dragonbane") || label.contains("blades sword") ||
            label.contains("bolar's oathblade");
    };
    return weapon->HasKeywordString("WeapTypeKatana") || isKatana(weapon->GetName()) ||
        isKatana(weapon->GetModel()) ? weapon : nullptr;
}

bool MenuReady()
{
    auto* ui = RE::UI::GetSingleton();
    auto* map = RE::ControlMap::GetSingleton();
    return ui && map && !ui->GameIsPaused() && !ui->IsItemMenuOpen() &&
        !ui->IsMenuOpen(RE::Console::MENU_NAME) && !ui->IsMenuOpen(RE::DialogueMenu::MENU_NAME) &&
        !ui->IsMenuOpen(RE::TweenMenu::MENU_NAME) && map->GetRuntimeData().textEntryCount == 0;
}

// The first check that keeps the stance from running, or nullptr (D1931).
const char* Refusal(Player* player)
{
    if (!player || !player->GetCharController() || !player->Is3DLoaded()) {
        return "not_loaded";
    }
    const auto* state = player->AsActorState();
    return player->IsDead()               ? "dead" :
           player->IsInRagdollState()     ? "ragdoll" :
           player->IsOnMount()            ? "mounted" :
           state->IsSwimming()            ? "swimming" :
           player->IsInMidair()           ? "midair" :
           state->IsSneaking()            ? "sneaking" :
           !state->IsWeaponDrawn()        ? "sheathed" :
           player->IsStaggering()         ? "staggering" :
           player->IsAttacking()          ? "attacking" :
           player->IsBlocking()           ? "blocking" :
                                            nullptr;
}

bool Ready(Player* player) { return Refusal(player) == nullptr; }

// Being hit, swinging or holding the guard ends on its own: a request made
// then waits for it, up to queueLimit, instead of being refused (D1932).
bool Passing(const char* reason)
{
    return reason && (std::strcmp(reason, "staggering") == 0 || std::strcmp(reason, "attacking") == 0 ||
        std::strcmp(reason, "blocking") == 0);
}

constexpr auto queueLimit = std::chrono::milliseconds(2000);
std::atomic_bool pending{};
Clock::time_point pendingSince;
const char* pendingReason{};

bool ThirdPerson()
{
    const auto* camera = RE::PlayerCamera::GetSingleton();
    return camera && camera->IsInThirdPerson();
}

bool CanReactTo(Player* player, RE::Actor* actor)
{
    return actor && actor != player && !actor->IsDead() && !actor->IsPlayerTeammate() && actor->Is3DLoaded() &&
        !actor->AsActorState()->IsUnconscious();
}

bool Hostile(Player* player, RE::Actor* actor)
{
    return actor->IsHostileToActor(player) ||
        (actor->IsInCombat() && (actor->GetActorRuntimeData().currentCombatTarget == player->GetHandle() ||
            actor->IsAngryWithPlayer()));
}

bool InReach(Player* player, RE::Actor* actor, float radius)
{
    const auto delta = actor->GetPosition() - origin;
    const float scale = player->GetScale();
    const float scaledRadius = radius * scale;
    return std::abs(delta.z) <= 50.f * scale && delta.x * delta.x + delta.y * delta.y <= scaledRadius * scaledRadius;
}

bool Visible(Player* player, RE::Actor* actor)
{
    bool extra{};
    return player->HasLineOfSight(actor, extra) || actor->HasLineOfSight(player, extra);
}

void StopRun(const char* reason)
{
    if (!active.exchange(false)) {
        return;
    }
    AoT::Skills::Poise::Release(skill);
    ++generation;
    phase = Phase::idle;
    effects.Reset();
    FullPose14::Reset();
    const auto flags = controls.Release();
    if (auto* map = RE::ControlMap::GetSingleton(); map && flags) {
        map->ToggleControls(static_cast<Controls>(flags), true, false);
    }
    target = {};
    previousDistances.clear();
    SKSE::log::info("StillbladeCounter | end: {}; contact={}", reason, contacted);
    AoT::Skills::LogEnd(skill, useTarget, useHits, useDamage, reason);
}

void Pose(float sample, float weight)
{
    frame = sample;
    FullPose14::SetTime(sample / 180.f, weight);
    const auto a = static_cast<unsigned>(sample);
    const auto b = std::min(a + 1, KatanaClip::frames - 1);
    effects.Pose(props[female][a], props[female][b], sample - a);
}

void OpenField(Player* player, Clock::time_point now)
{
    origin = player->GetPosition();
    const bool shown = effects.OpenField();
    effects.Play(KatanaEffects::Sound::field, origin);
    since = now;
    scannedAt = now - scanInterval;
    phase = Phase::armed;
    // D1966: the open field is the effect; a cut during the entry costs nothing.
    AoT::Skills::Commit(skill, player);
    SKSE::log::info("StillbladeCounter | field armed: duration={}s radius={:.1f} visible={}",
        fieldTime.count(), KatanaClip::fieldRadius * player->GetScale(), shown);
}

void LeaveField(Clock::time_point now)
{
    effects.CloseField();
    exitFrame = frame;
    since = now;
    phase = Phase::exit;
}

void LookForTarget(Player* player, Clock::time_point now)
{
    if (now - scannedAt < scanInterval) {
        return;
    }
    const float dt = std::chrono::duration<float>(now - scannedAt).count();
    scannedAt = now;
    auto* world = RE::TES::GetSingleton();
    if (!world) {
        return;
    }
    RE::Actor* next{};
    float nextClosing{};
    float best = std::numeric_limits<float>::infinity();
    const float scale = player->GetScale();
    const auto search = (KatanaClip::fieldRadius + 65.f) * scale;
    std::unordered_map<RE::FormID, float> distances;
    world->ForEachReferenceInRange(player, search, [&](RE::TESObjectREFR* reference) {
        auto* actor = reference ? reference->As<RE::Actor>() : nullptr;
        if (CanReactTo(player, actor) && Hostile(player, actor)) {
            const auto id = actor->GetFormID();
            const auto delta = actor->GetPosition() - origin;
            const auto distance = std::hypot(delta.x, delta.y);
            distances.emplace(id, distance);
            const auto previous = previousDistances.find(id);
            const float closing = previous == previousDistances.end() || dt > .20f ? 0.f :
                std::clamp((previous->second - distance) / dt, 0.f, 560.f * scale);
            if (ReadyToDraw(distance, closing, scale) && std::abs(delta.z) <= 50.f * scale && Visible(player, actor) &&
                (distance < best || (next && distance == best && id < next->GetFormID()))) {
                best = distance;
                next = actor;
                nextClosing = closing;
            }
        }
        return RE::BSContainer::ForEachResult::kContinue;
    });
    previousDistances.swap(distances);
    if (!next) {
        return;
    }
    target = next->GetHandle();
    const auto at = next->GetPosition() - origin;
    // The authored cut strikes slightly to the actor's left.
    facing = std::atan2(at.x, at.y) + std::asin(.16f);
    player->SetAngle({0.f, 0.f, facing});
    effects.CloseField();
    effects.Play(KatanaEffects::Sound::draw, origin);
    strikeFrom = frame;
    const auto armedFor = std::chrono::duration<float>(now - since).count();
    since = now;
    phase = Phase::strike;
    SKSE::log::info("StillbladeCounter | field triggered: actor={:08X}, distance={:.1f}, closing={:.1f}, armed-for={:.3f}",
        next->GetFormID(), best, nextClosing, armedFor);
}

bool PushBack(Player* player, RE::Actor* victim)
{
    auto* game = RE::SkyrimVM::GetSingleton();
    auto* vm = game ? game->GetVMRuntimeData().impl.get() : nullptr;
    auto* policy = vm ? vm->GetObjectHandlePolicy() : nullptr;
    if (!policy || !victim->GetCharController() || victim->IsInRagdollState() ||
        victim->IsInKillMove() || victim->AsActorState()->IsBleedingOut()) {
        return false;
    }
    const auto handle = policy->GetHandleForObject(player->GetFormType(), player);
    if (handle == policy->EmptyHandle()) {
        return false;
    }
    RE::BSTSmartPointer<RE::BSScript::IStackCallbackFunctor> callback;
    return vm->DispatchMethodCall(handle, "ObjectReference", "PushActorAway",
        RE::MakeFunctionArguments(static_cast<RE::Actor*>(victim), static_cast<float>(pushForce)), callback);
}

void Cut(Player* player, const RE::TESObjectWEAP& weapon, RE::Actor* victim)
{
    auto* values = victim->AsActorValueOwner();
    const float health = values->GetActorValue(RE::ActorValue::kHealth);
    victim->DoDamage(cutScale * static_cast<float>(weapon.GetAttackDamage()), player, false);
    const float remaining = values->GetActorValue(RE::ActorValue::kHealth);
    const bool pushed = remaining < health && remaining > 0.f && !victim->IsDead() && PushBack(player, victim);
    effects.Play(KatanaEffects::Sound::impact, victim->GetPosition());
    if (remaining < health) {
        ++useHits;
        useDamage += health - remaining;
        if (!useTarget) {
            useTarget = victim->GetFormID();
        }
    }
    SKSE::log::info("StillbladeCounter | cut: actor={:08X} HP={:.1f}->{:.1f}, push-request={}",
        victim->GetFormID(), health, remaining, pushed);
}

// D1950: the draw cuts every hostile actor inside the field, not only the one
// that triggered it. The trigger keeps its reach and sweep checks; every other
// hostile actor within the field radius (plus the hit tolerance), at the
// field's height and in sight, is cut once.
void Hit(Player* player, const RE::TESObjectWEAP& weapon)
{
    const auto victim = target.get();
    std::vector<RE::FormID> cut;
    if (!CanReactTo(player, victim.get()) ||
        !InReach(player, victim.get(), KatanaClip::strikeRadius + hitTolerance) || !Visible(player, victim.get())) {
        SKSE::log::info("StillbladeCounter | cut missed: target left reach or line of sight");
    } else {
        const auto delta = victim->GetPosition() - origin;
        const auto angle = std::remainder(std::atan2(delta.x, delta.y) - facing, 2.f * std::numbers::pi_v<float>);
        if (std::abs(angle) > 1.05f) {
            SKSE::log::info("StillbladeCounter | cut missed: target left the sweep");
        } else {
            Cut(player, weapon, victim.get());
            cut.push_back(victim->GetFormID());
        }
    }
    auto* world = RE::TES::GetSingleton();
    if (!world) {
        return;
    }
    const float scale = player->GetScale();
    const float radius = (KatanaClip::fieldRadius + hitTolerance) * scale;
    std::vector<RE::ActorHandle> others;
    world->ForEachReferenceInRange(player, radius + 65.f * scale, [&](RE::TESObjectREFR* reference) {
        auto* actor = reference ? reference->As<RE::Actor>() : nullptr;
        if (actor && actor != victim.get() && CanReactTo(player, actor) && Hostile(player, actor)) {
            const auto delta = actor->GetPosition() - origin;
            if (std::hypot(delta.x, delta.y) <= radius && std::abs(delta.z) <= 50.f * scale && Visible(player, actor)) {
                others.push_back(actor->GetHandle());
            }
        }
        return RE::BSContainer::ForEachResult::kContinue;
    });
    for (const auto& handle : others) {
        const auto actor = handle.get();
        if (actor && std::ranges::find(cut, actor->GetFormID()) == cut.end()) {
            Cut(player, weapon, actor.get());
            cut.push_back(actor->GetFormID());
        }
    }
    SKSE::log::info("StillbladeCounter | field cut: actors={} radius={:.1f}", cut.size(), radius);
}

void Tick()
{
    auto* player = Player::GetSingleton();
    const auto* weapon = Katana(player);
    if (const auto* refusal = Refusal(player)) {
        StopRun(std::format("interrupted, state:{}", refusal).c_str());
        return;
    }
    if (!MenuReady() || !ThirdPerson() || !FullPose14::MatchesView(player, false) ||
        player->GetParentCell() != cell || !weapon || weapon->GetFormID() != weaponId) {
        StopRun("interrupted");
        return;
    }
    if (phase == Phase::armed && player->GetPosition().GetDistance(origin) > 24.f * player->GetScale()) {
        StopRun("player moved away from the field");
        return;
    }
    const auto now = Clock::now();
    const auto elapsed = std::chrono::duration<float>(now - since).count();
    switch (phase) {
    case Phase::binding:
        if (FullPose14::HasOutput()) {
            if (!effects.Attach(player, *weapon)) {
                StopRun("missing field or weapon node");
                AoT::Skills::Notice(skill, "failed");
                return;
            }
            Pose(0.f, 0.f);
            since = now;
            phase = Phase::enter;
        } else if (now - since >= bindTime) {
            StopRun("missing graph output");
            AoT::Skills::Notice(skill, "failed");
        }
        break;
    case Phase::enter: {
        const float sample = std::min(elapsed * KatanaClip::fps, KatanaClip::arm);
        Pose(sample, std::clamp(elapsed / .16f, 0.f, 1.f));
        if (sample >= KatanaClip::arm) {
            OpenField(player, now);
        }
        break;
    }
    case Phase::armed:
        Pose(std::min(KatanaClip::enter - 1.f, KatanaClip::arm + elapsed * KatanaClip::fps), 1.f);
        if (now - since >= fieldTime) {
            SKSE::log::info("StillbladeCounter | field expired after {:.3f}s", elapsed);
            LeaveField(now);
        } else {
            LookForTarget(player, now);
        }
        break;
    case Phase::strike: {
        // Early entries ease from the actual held guard into the draw.
        const auto transition = std::clamp(elapsed / .10f, 0.f, 1.f);
        const float release = std::lerp(strikeFrom, KatanaClip::enter,
            transition * transition * (3.f - 2.f * transition));
        const float sample = std::min(release + elapsed * KatanaClip::fps,
            static_cast<float>(KatanaClip::frames - 1));
        Pose(sample, 1.f);
        if (!swung && sample >= KatanaClip::drawn) {
            swung = true;
            effects.Play(KatanaEffects::Sound::sweep, player->GetPosition());
            effects.Sweep();
        }
        if (!contacted && sample >= KatanaClip::hit) {
            contacted = true;
            Hit(player, *weapon);
        }
        if (sample >= KatanaClip::hit + 4.f) {
            effects.ClearSweep();
        }
        if (sample == KatanaClip::frames - 1) {
            LeaveField(now);
        }
        break;
    }
    case Phase::exit:
        if (elapsed >= blendOut) {
            StopRun("complete");
        } else {
            Pose(exitFrame, 1.f - elapsed / blendOut);
        }
        break;
    case Phase::idle:
        break;
    }
}

constexpr auto bankSize = KatanaClip::frames * sizeof(Pose14::clips[0][0]);

void Wake()
{
    {
        std::lock_guard lock(timerMutex);
    }
    wake.notify_one();
}

void DropPending(const char* reason)
{
    if (pending.exchange(false)) {
        SKSE::log::info("StillbladeCounter | queued use dropped: {}", reason);
    }
}

// Every check of a request but the cost; nullptr = start now. A passing state
// (D1932) comes back in waitFor and is not a refusal.
bool Check(Player* player, const RE::TESObjectWEAP*& weapon, const char*& waitFor)
{
    waitFor = nullptr;
    weapon = Katana(player);
    auto* map = RE::ControlMap::GetSingleton();
    if (!MenuReady() || !player || !map || !map->IsFightingControlsEnabled()) {
        AoT::Skills::Notice(skill, "controls");
        return false;
    }
    if (!weapon || !player->AsActorState()->IsWeaponDrawn()) {
        AoT::Skills::Notice(skill, "weapon_katana");
        return false;
    }
    if (const auto* refusal = Refusal(player)) {
        if (!Passing(refusal)) {
            AoT::Skills::Notice(skill, "state", refusal);
            return false;
        }
        waitFor = refusal;
    }
    if (!ThirdPerson()) {
        AoT::Skills::Notice(skill, "third_person");
        return false;
    }
    return AoT::Skills::Afford(skill, player);
}

void Begin(Player* player, const RE::TESObjectWEAP* weapon);

// Called by the timer while a request waits (D1932).
void Retry()
{
    if (!pending || active) {
        DropPending("another start");
        return;
    }
    auto* player = Player::GetSingleton();
    const RE::TESObjectWEAP* weapon{};
    const char* waitFor{};
    const auto waited = std::chrono::duration<float>(Clock::now() - pendingSince).count();
    if (Clock::now() - pendingSince >= queueLimit) {
        const auto* refusal = Refusal(player);
        pending = false;
        SKSE::log::info("StillbladeCounter | queued use expired after {:.3f}s, still {}", waited,
            refusal ? refusal : pendingReason);
        AoT::Skills::Notice(skill, "state", refusal ? refusal : pendingReason);
        return;
    }
    if (const auto* refusal = Refusal(player); Passing(refusal)) {
        return;
    }
    pending = false;
    if (!Check(player, weapon, waitFor)) {
        SKSE::log::info("StillbladeCounter | queued use refused after {:.3f}s", waited);
        return;
    }
    SKSE::log::info("StillbladeCounter | queued use released after {:.3f}s (was {})", waited, pendingReason);
    Begin(player, weapon);
}

// A second request while the field is open closes it (no new cost); while a
// request waits (D1932), it cancels the wait.
void Press()
{
    if (pending) {
        DropPending("cancelled by a second request");
        return;
    }
    if (phase == Phase::armed || phase == Phase::enter) {
        SKSE::log::info("StillbladeCounter | field cancelled by a second request");
        LeaveField(Clock::now());
        return;
    }
    if (phase == Phase::binding) {
        StopRun("cancelled during entry");
        return;
    }
    if (active) {
        return;
    }
    auto* player = Player::GetSingleton();
    const RE::TESObjectWEAP* weapon{};
    const char* waitFor{};
    if (!Check(player, weapon, waitFor)) {
        return;
    }
    if (waitFor) {
        pendingReason = waitFor;
        pendingSince = Clock::now();
        pending = true;
        SKSE::log::info("StillbladeCounter | queued: waiting for {} to end, up to {:.1f}s", waitFor,
            std::chrono::duration<float>(queueLimit).count());
        Wake();
        return;
    }
    Begin(player, weapon);
}

void Begin(Player* player, const RE::TESObjectWEAP* weapon)
{
    auto* map = RE::ControlMap::GetSingleton();
    for (unsigned b = 0; b < 2; ++b) {
        std::memcpy(Pose14::clips[b], bank.data() + b * bankSize, bankSize);
    }
    if (!FullPose14::Begin(player, false, true)) {
        AoT::Skills::Notice(skill, "failed");
        return;
    }
    AoT::Skills::Arm(skill);
    AoT::Skills::Poise::Hold(skill);
    female = player->GetActorBase() && static_cast<int>(player->GetActorBase()->GetSex()) == 1;
    cell = player->GetParentCell();
    origin = player->GetPosition();
    weaponId = weapon->GetFormID();
    swung = contacted = false;
    useTarget = 0;
    useHits = 0;
    useDamage = 0.f;
    FullPose14::SetTime(0.f, 0.f);
    std::uint32_t enabled{}, stored{};
    map->GetControlsState(enabled, stored);
    if (const auto flags = controls.Acquire(enabled, fixedControls)) {
        map->ToggleControls(static_cast<Controls>(flags), false, false);
    }
    if (auto* playerControls = RE::PlayerControls::GetSingleton()) {
        playerControls->data.moveInputVec = {};
        playerControls->data.prevMoveVec = {};
    }
    since = Clock::now();
    phase = Phase::binding;
    {
        std::lock_guard lock(timerMutex);
        active = true;
    }
    wake.notify_one();
    SKSE::log::info("StillbladeCounter | start: weapon={:08X} name='{}' model='{}', third person",
        weaponId, weapon->GetName() ? weapon->GetName() : "", weapon->GetModel() ? weapon->GetModel() : "");
}

bool LoadPoses()
{
    const auto bytes = AoT::Pose::Embedded(AoT::Pose::kStillbladeCounter);
    if (bytes.size() != 2 * bankSize + sizeof(props)) {
        return false;
    }
    bank = bytes.first(2 * bankSize);
    std::memcpy(props, bytes.data() + 2 * bankSize, sizeof(props));
    return true;
}
}

namespace AoT::StillbladeCounter
{
	void OnPostPostLoad()
	{
		if (!LoadPoses()) {
			bank = {};
			SKSE::log::error("StillbladeCounter | pose bank missing or wrong size");
		}
	}

	void OnDataLoaded()
	{
		effects.Load();
		FullPose14::Install();
		if (timer.joinable()) {
			return;
		}
		timer = std::jthread([](std::stop_token token) {
			while (!token.stop_requested()) {
				std::unique_lock lock(timerMutex);
				wake.wait(lock, token, [] { return active.load() || pending.load(); });
				lock.unlock();
				if (token.stop_requested()) {
					break;
				}
				if (!queued.exchange(true)) {
					const auto requested = generation.load();
					SKSE::GetTaskInterface()->AddTask([requested] {
						if (generation == requested) {
							if (active) {
								Tick();
							} else if (pending) {
								Retry();
							}
						}
						queued = false;
					});
				}
				std::this_thread::sleep_for(std::chrono::milliseconds(8));
			}
		});
	}

	void OnPreLoadGame()
	{
		++generation;
		DropPending("save lifecycle");
		StopRun("save lifecycle");
	}

	void OnPostLoadGame()
	{
		DropPending("load-reset");
		StopRun("load-reset");
	}

	void Request()
	{
		if (Supported()) {
			Press();
		}
	}

	void Stop()
	{
		DropPending("stop");
		StopRun("stop");
	}

	bool Running() { return active.load(); }

	bool Supported() { return !bank.empty(); }
}
