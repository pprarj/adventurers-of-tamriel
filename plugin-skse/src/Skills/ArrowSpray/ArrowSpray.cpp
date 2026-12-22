#include "OpenAnimationReplacer/OpenAnimationReplacerAPI-Animations.h"
#include "TrueDirectionalMovement/TrueDirectionalMovementAPI.h"
#include "Skills/ArrowSpray/ArrowSpray.h"
#include "Skills/ArrowSpray/ArrowSprayConfig.h"
#include "Skills/SalvoSound.h"
#include "Skills/Skills.h"

using namespace std::chrono;
namespace {
constexpr auto skill = AoT::Skills::Id::ArrowSpray;
// The OAR global of the skill: 0x840 + id in the skills plugin (D1201).
constexpr RE::FormID selectorID = 0x842;
// The mod name of the OAR folder; the clip hook only touches its clips.
constexpr auto oarName = "AoT - Arrow Spray";
// D1198: the approved list - half the arrow's damage per projectile.
constexpr float projectileDamageScale = .5f;
OAR_API::Animations::IAnimationsInterface* oar{};
TDM_API::IVTDM2* tdm{};
bool yawOwned{};
ArrowSpray::Config runConfig;
float lockedYaw{}, lockedPitch{};
std::atomic<float> clipDuration{3.5f};
std::atomic_bool pendingStart{};
std::atomic_uint requestEpoch{};
RE::TESGlobal* selector{};
std::atomic_bool active{}, seen{}, queued{};
std::atomic<float> elapsed{};
std::atomic<std::uint64_t> seenCount{};
std::atomic_uint sampledPhases{};
std::jthread worker;
RE::ActorHandle owner;
RE::FormID weaponID{}, ammoID{};
steady_clock::time_point requestedAt{}, startedAt{};
bool started{}, waitingForDraw{};
int nextWave{};
float ownedSpeedDelta{};
RE::NiPoint3 initialPosition;
std::mutex clipNameLock;
std::string lastClip;
std::string lastIdleSnapshot;
using GenerateFn = void (*)(RE::hkbClipGenerator*, const RE::hkbContext&, const RE::hkbGeneratorOutput**, RE::hkbGeneratorOutput&, float);
REL::Relocation<GenerateFn> previousGenerate;

void Generate(RE::hkbClipGenerator* clip, const RE::hkbContext& context,
              const RE::hkbGeneratorOutput** children, RE::hkbGeneratorOutput& output, float offset)
{
    if (active.load(std::memory_order_acquire) && oar && clip->animationControl && clip->animationControl->binding &&
        clip->animationControl->binding->animation && std::abs(clip->animationControl->binding->animation->duration - clipDuration.load()) < .003f) {
        auto info = oar->GetCurrentReplacementAnimationInfo(clip);
        if (std::string_view(info.modName.c_str()) == oarName) {
            const auto time = std::clamp(elapsed.load(), 0.f, clipDuration.load()-.01f);
            clip->localTime = time;
            clip->animationControl->localTime = time;
            seen.store(true, std::memory_order_release);
            seenCount.fetch_add(1, std::memory_order_relaxed);
            std::scoped_lock lock(clipNameLock);
            const std::string name(info.animationPath.c_str());
            if (name != lastClip) {
                lastClip = name;
                SKSE::log::info("ArrowSpray01 | clip={} master={:.3f}", name, time);
            }
            const unsigned phase = time < .94f ? 1u : time < 1.74f ? 2u : time < 2.54f ? 4u : 8u;
            if (!(sampledPhases.fetch_or(phase) & phase))
                SKSE::log::info("ArrowSpray03 | sampled master={:.3f} local={:.3f} control={:.3f} path={}",
                    time, clip->localTime, clip->animationControl->localTime, name);
        }
    }
    previousGenerate(clip, context, children, output, offset);
}

void Send(const char* event, const char* detail, float value)
{
    if (auto* source = SKSE::GetModCallbackEventSource()) {
        SKSE::ModCallbackEvent message{RE::BSFixedString(event),RE::BSFixedString(detail),value,RE::PlayerCharacter::GetSingleton()};
        source->SendEvent(&message);
    }
}
void Reject(const char* reason)
{
    SKSE::log::warn("ArrowSpray04 | rejected={}",reason);
    Send("AoTArrowSprayRejected",reason,0.f);
    AoT::Skills::Notice(skill,reason);
}
// The approved list: three salvos of five arrows in a 50 degree cone, the
// aim held for the whole run.
constexpr ArrowSpray::Config fixedConfig{3, 50.f, 5, true};
bool HoldDirection(RE::Actor* actor)
{
    if (!runConfig.lockDirection) return true;
    if (tdm && yawOwned) {
        return tdm->SetPlayerYaw(SKSE::GetPluginHandle(),lockedYaw)==TDM_API::APIResult::OK;
    }
    actor->SetHeading(lockedYaw);
    return true;
}

void StopMain(const char* reason)
{
    const bool wasActive = active.exchange(false);
    // D1198: the arrows of the cost leave the quiver once a salvo has flown.
    if (wasActive && nextWave > 0) {
        if (auto actor = owner.get()) {
            auto* ammo = RE::TESForm::LookupByID<RE::TESAmmo>(ammoID);
            const auto cost = AoT::Skills::CostOf(skill).ammo;
            if (ammo && cost > 0) {
                actor->RemoveItem(ammo, cost, RE::ITEM_REMOVE_REASON::kRemove, nullptr, nullptr);
                SKSE::log::info("ArrowSpray04 | ammo cost removed={} ammo={:08X}", cost, ammoID);
            }
        }
    }
    if (tdm && yawOwned) {
        const auto result=tdm->ReleaseYawControl(SKSE::GetPluginHandle());
        SKSE::log::info("ArrowSpray04 | yaw released result={}",static_cast<int>(result));
        yawOwned=false;
    }
    if (ownedSpeedDelta != 0.f) {
        if (auto actor = owner.get()) {
            auto* values = actor->AsActorValueOwner();
            values->ModActorValue(RE::ACTOR_VALUE_MODIFIER::kTemporary, RE::ActorValue::kSpeedMult, -ownedSpeedDelta);
            SKSE::log::info("ArrowSpray03 | speed restored ownedDelta={:.3f} current={:.3f}",
                ownedSpeedDelta, values->GetActorValue(RE::ActorValue::kSpeedMult));
        }
        ownedSpeedDelta = 0.f;
    }
    if (selector) selector->value = 0.f;
    if (wasActive) {
        auto actor = owner.get();
        const auto distance = actor ? actor->GetPosition().GetDistance(initialPosition) : -1.f;
        SKSE::log::info("ArrowSpray01 | stop reason={} waves={} elapsed={:.3f} distance={:.2f} samples={}", reason, nextWave, elapsed.load(), distance, seenCount.load());
        Send("AoTArrowSprayFinished",reason,static_cast<float>(nextWave));
        // D1967: the use line; the Spray does not count arrow hits, so hit stays 0.
        AoT::Skills::LogEnd(skill,0,0,0.f,reason,fmt::format("waves={} hits=not-counted",nextWave));
    }
    owner.reset();
    started = false;
    waitingForDraw = false;
}

RE::TESObjectWEAP* RangedWeapon(RE::Actor* actor)
{
    for (bool left : {false, true}) {
        auto* item = actor->GetEquippedObject(left);
        auto* weapon = item ? item->As<RE::TESObjectWEAP>() : nullptr;
        if (weapon && (weapon->IsBow() || weapon->IsCrossbow())) return weapon;
    }
    return nullptr;
}

void Snapshot(const char* reason, RE::Actor* actor, bool changedOnly = false)
{
    if (!actor || !actor->Is3DLoaded()) return;
    auto* state = actor->AsActorState();
    auto* weapon = RangedWeapon(actor);
    auto* ammo = actor->GetCurrentAmmo();
    std::uint32_t controls{}, stored{};
    if (auto* map = RE::ControlMap::GetSingleton()) {
        controls = map->GetRuntimeData().enabledControls.underlying();
        stored = map->GetRuntimeData().storedControls.underlying();
    }
    bool equipping{};
    actor->GetGraphVariableBool(RE::BSFixedString("IsEquipping"), equipping);
    const auto text = fmt::format("weapon={:08X} ammo={:08X} drawn={} weaponState={} controls={:08X} stored={:08X} equipping={} selector={:.0f} paused={}",
        weapon ? weapon->GetFormID() : 0, ammo ? ammo->GetFormID() : 0,
        state && state->IsWeaponDrawn(), state ? static_cast<int>(state->GetWeaponState()) : -1,
        controls, stored, equipping, selector ? selector->value : -1.f,
        RE::UI::GetSingleton() && RE::UI::GetSingleton()->GameIsPaused());
    if (!changedOnly || text != lastIdleSnapshot) {
        SKSE::log::info("ArrowSpray02 | {} | {}", reason, text);
        lastIdleSnapshot = text;
    }
}

void Wave(RE::Actor* actor, RE::TESObjectWEAP* weapon, RE::TESAmmo* ammo)
{
    auto origin = actor->GetPosition();
    origin.z += 100.f;
    if (auto root = actor->Get3D()) {
        const auto name = weapon->IsCrossbow() ? "NPC R Hand [RHnd]" : "NPC L Hand [LHnd]";
        if (auto* hand = root->GetObjectByName(RE::BSFixedString(name))) origin = hand->world.translate;
    }
    const auto yaw = runConfig.lockDirection ? lockedYaw : actor->GetAimHeading();
    const auto pitch = runConfig.lockDirection ? lockedPitch : actor->GetAimAngle();
    origin.x += std::sin(yaw) * 18.f;
    origin.y += std::cos(yaw) * 18.f;
    origin.z += 3.f;
    int launched = 0;
    for (int i=0;i<runConfig.arrowsPerSalvo;++i) {
        const auto degrees=ArrowSpray::AngleDegrees(runConfig,i);
        RE::ProjectileHandle handle;
        RE::Projectile::LaunchArrow(&handle, actor, ammo, weapon, origin,
            RE::Projectile::ProjectileRot{pitch, yaw + degrees * std::numbers::pi_v<float> / 180.f});
        if (auto projectile = handle.get()) {
            auto& runtime = projectile->GetProjectileRuntimeData();
            const auto before = runtime.weaponDamage;
            runtime.weaponDamage = before * projectileDamageScale;
            if (i == 0) SKSE::log::info("ArrowSpray04 | projectile damage before={:.2f} after={:.2f}", before, runtime.weaponDamage);
            ++launched;
        }
    }
    SKSE::log::info("ArrowSpray01 | wave={} launched={} elapsed={:.3f} weapon={:08X} ammo={:08X} yaw={:.3f} pitch={:.3f}", nextWave + 1, launched, elapsed.load(), weaponID, ammoID, yaw, pitch);
    if (launched > 0) AoT::SalvoSound::Spray(weapon->IsCrossbow(), nextWave, origin);
    Send("AoTArrowSprayWave",weapon->IsCrossbow()?"crossbow":"bow",static_cast<float>(nextWave+1));
}

void TickMain()
{
    queued.store(false);
    if (!active.load()) return;
    auto actor = owner.get();
    auto* ui = RE::UI::GetSingleton();
    if (!actor || !actor->Is3DLoaded() || actor->IsDead() || actor->AsActorState()->IsSwimming() || actor->IsOnMount() || (ui && ui->GameIsPaused())) {
        StopMain("actor-or-menu"); return;
    }
    auto* weapon = RangedWeapon(actor.get());
    auto* ammo = actor->GetCurrentAmmo();
    if (!weapon || !ammo || weapon->GetFormID() != weaponID || ammo->GetFormID() != ammoID) {
        StopMain("equipment-changed"); return;
    }
    if (!HoldDirection(actor.get())) { StopMain("yaw-ownership-lost"); return; }
    const auto now = steady_clock::now();
    if (waitingForDraw) {
        if (actor->AsActorState()->IsWeaponDrawn()) {
            waitingForDraw = false;
            requestedAt = now;
            selector->value = ArrowSpray::Selector(runConfig,weapon->IsCrossbow());
            actor->NotifyAnimationGraph(RE::BSFixedString("shoutStop"));
            Snapshot("draw-ready", actor.get());
        } else if (now-requestedAt > 2500ms) {
            Snapshot("draw-timeout", actor.get());
            StopMain("draw-timeout");
            AoT::Skills::Notice(skill, "failed");
        }
        return;
    }
    if (!actor->AsActorState()->IsWeaponDrawn()) { StopMain("weapon-sheathed"); return; }
    if (!started) {
        if (seen.load(std::memory_order_acquire)) {
            started = true; startedAt = now;
            auto* values = actor->AsActorValueOwner();
            const auto baseline = values->GetActorValue(RE::ActorValue::kSpeedMult);
            if (std::isfinite(baseline) && baseline > 0.f) {
                ownedSpeedDelta = -baseline * .25f;
                values->ModActorValue(RE::ACTOR_VALUE_MODIFIER::kTemporary, RE::ActorValue::kSpeedMult, ownedSpeedDelta);
                SKSE::log::info("ArrowSpray03 | speed baseline={:.3f} ownedDelta={:.3f} ratio=.75", baseline, ownedSpeedDelta);
            }
            SKSE::log::info("ArrowSpray01 | OAR-entered wait={:.3f}", duration<float>(now-requestedAt).count());
            Send("AoTArrowSprayStarted",weapon->IsCrossbow()?"crossbow":"bow",static_cast<float>(runConfig.salvos));
        } else if (now-requestedAt > 1500ms) {
            StopMain("oar-entry-timeout"); AoT::Skills::Notice(skill, "failed");
        }
        return;
    }
    const auto time = duration<float>(now-startedAt).count();
    elapsed.store(time);
    if (time >= ArrowSpray::Duration(runConfig)) { StopMain("complete"); return; }
    if (nextWave < runConfig.salvos && time >= ArrowSpray::WaveTime(nextWave)) {
        if (time-ArrowSpray::WaveTime(nextWave) > .28f) { StopMain("late-wave"); return; }
        if (nextWave == 0) AoT::Skills::Commit(skill, actor.get());
        Wave(actor.get(), weapon, ammo); ++nextWave;
    }
}

void StartMain(RE::ActorHandle handle, const ArrowSpray::Config& config, bool toggle)
{
    auto actor = handle.get();
    auto* player = RE::PlayerCharacter::GetSingleton();
    if (!actor || actor.get()!=player) {Reject("failed");return;}
    Snapshot("start-attempt", actor.get());
    if (active.load()) {
        if (toggle) StopMain("toggle-cancel");
        else Reject("busy");
        return;
    }
    if (!ArrowSpray::Valid(config)) {Reject("failed");return;}
    if (!oar || !selector) { Reject("missing_oar"); return; }
    auto* weapon = RangedWeapon(actor.get());
    auto* ammo = actor->GetCurrentAmmo();
    if (!weapon) {
        Reject("weapon_ranged"); return;
    }
    if (!ammo) {
        Reject("ammo"); return;
    }
    if (weapon->IsCrossbow() != ammo->IsBolt()) {
        Reject("ammo_type"); return;
    }
    if (actor->AsActorState()->IsSneaking() || actor->AsActorState()->IsSwimming() || actor->IsOnMount() || actor->IsDead()) {
        Reject("state"); return;
    }
    auto* map = RE::ControlMap::GetSingleton();
    if (!map || !map->IsMovementControlsEnabled() || (RE::UI::GetSingleton() && RE::UI::GetSingleton()->GameIsPaused())) {
        Reject("controls"); return;
    }
    // D1196: one skill at a time, the cooldown, the stamina; and the arrows of the cost.
    if (!AoT::Skills::Afford(skill, actor.get())) return;
    if (player->GetItemCount(ammo) < AoT::Skills::CostOf(skill).ammo) {
        Reject("ammo"); return;
    }
    runConfig=config;
    lockedYaw=actor->GetAimHeading();lockedPitch=actor->GetAimAngle();
    if (runConfig.lockDirection && tdm) {
        const auto result=tdm->RequestYawControl(SKSE::GetPluginHandle(),0.f);
        if (result!=TDM_API::APIResult::OK && result!=TDM_API::APIResult::AlreadyGiven) {
            Reject("yaw");return;
        }
        yawOwned=true;
    }
    owner = handle; weaponID=weapon->GetFormID(); ammoID=ammo->GetFormID();
    if (auto* camera=RE::PlayerCamera::GetSingleton()) camera->ForceThirdPerson();
    initialPosition=actor->GetPosition(); requestedAt=steady_clock::now();
    clipDuration.store(ArrowSpray::Duration(runConfig));
    elapsed.store(0.f); seen.store(false); seenCount.store(0); sampledPhases.store(0); nextWave=0; started=false;
    { std::scoped_lock lock(clipNameLock); lastClip.clear(); }
    // Never change global control flags. Menus, hotkeys and powers stay available.
    waitingForDraw = !actor->AsActorState()->IsWeaponDrawn();
    selector->value = waitingForDraw ? 0.f : ArrowSpray::Selector(runConfig,weapon->IsCrossbow());
    active.store(true, std::memory_order_release);
    // D1966: accepted is not yet the effect; the cost waits for the first wave.
    AoT::Skills::Arm(skill);
    if (!HoldDirection(actor.get())) {StopMain("yaw-ownership-lost");return;}
    actor->NotifyAnimationGraph(RE::BSFixedString("shoutStop"));
    if (waitingForDraw) actor->DrawWeaponMagicHands(true);
    SKSE::log::info("ArrowSpray01 | request selector={} weapon={:08X} ammo={:08X}", selector->value, weaponID, ammoID);
    SKSE::log::info("ArrowSpray04 | config salvos={} cone={} arrows={} fixed={} yaw={} pitch={} duration={}",
        runConfig.salvos,runConfig.coneDegrees,runConfig.arrowsPerSalvo,runConfig.lockDirection,lockedYaw,lockedPitch,clipDuration.load());
}

void LoadForms()
{
    auto* data=RE::TESDataHandler::GetSingleton();
    selector=data?data->LookupForm<RE::TESGlobal>(selectorID,AoT::Skills::kPlugin):nullptr;
    if (selector) selector->value=0.f;
    SKSE::log::info("ArrowSpray01 | forms selector={}", selector != nullptr);
}
void StartWorker()
{
    if (worker.joinable()) return;
    worker=std::jthread([](std::stop_token stop){
        while(!stop.stop_requested()) {
            const bool running = active.load();
            if (running && !queued.exchange(true)) SKSE::GetTaskInterface()->AddTask(TickMain);
            std::this_thread::sleep_for(running?12ms:100ms);
        }
    });
}
}

namespace AoT::ArrowSpray
{
	void OnPostPostLoad()
	{
		const auto tdmModule = GetModuleHandleW(L"TrueDirectionalMovement.dll");
		const auto requestTDM = tdmModule ? reinterpret_cast<TDM_API::_RequestPluginAPI>(GetProcAddress(tdmModule, "RequestPluginAPI")) : nullptr;
		if (requestTDM) {
			tdm = static_cast<TDM_API::IVTDM2*>(requestTDM(TDM_API::InterfaceVersion::V2));
		}
		const auto module = GetModuleHandleW(L"OpenAnimationReplacer.dll");
		const auto request = module ? reinterpret_cast<OAR_API::Animations::_RequestPluginAPI_Animations>(GetProcAddress(module, "RequestPluginAPI_Animations")) : nullptr;
		if (request) {
			oar = request(OAR_API::Animations::InterfaceVersion::V1, "AdventurersOfTamriel", { 1, 6, 0, 0 });
		}
		if (oar) {
			REL::Relocation<std::uintptr_t> vtable{ RE::VTABLE_hkbClipGenerator[0] };
			previousGenerate = vtable.write_vfunc(0x17, Generate);
			SKSE::log::info("ArrowSpray01 | OAR API ready; clip Generate hook chained TDM={}", tdm != nullptr);
		} else {
			SKSE::log::info("ArrowSpray01 | no OAR animations API: the skill is unavailable");
		}
	}

	void OnDataLoaded()
	{
		LoadForms();
		StartWorker();
	}

	void OnPreLoadGame()
	{
		requestEpoch.fetch_add(1);
		pendingStart.store(false);
		StopMain("pre-load");
	}

	void OnPostLoadGame()
	{
		LoadForms();
		StopMain("load-reset");
	}

	void Request()
	{
		auto* player = RE::PlayerCharacter::GetSingleton();
		if (!player) {
			return;
		}
		StartMain(player->GetHandle(), fixedConfig, false);
	}

	void Stop()
	{
		requestEpoch.fetch_add(1);
		pendingStart.store(false);
		StopMain("stop");
		if (auto* player = RE::PlayerCharacter::GetSingleton()) {
			player->NotifyAnimationGraph(RE::BSFixedString("shoutStop"));
		}
	}

	bool Running() { return active.load() || pendingStart.load(); }

	bool Supported() { return oar != nullptr && selector != nullptr; }
}
