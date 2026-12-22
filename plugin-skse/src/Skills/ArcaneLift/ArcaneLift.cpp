#include "Skills/ArcaneLift/ArcaneLift.h"

#include "Skills/ArcaneLift/CastingHands.h"
#include "Skills/ArcaneLift/LiftContact.h"
#include "Skills/ArcaneLift/LiftEffects.h"
#include "Skills/ArcaneLift/LiftTiming.h"
#include "Skills/ArcaneLift/Slide.h"
#include "Skills/Backstab/ControlLease.h"
#include "Skills/Pose/FullPose14.h"
#include "Skills/Pose/Pose14.h"
#include "Skills/Pose/Resource.h"
#include "Skills/Skills.h"

#include "TrueDirectionalMovement/TrueDirectionalMovementAPI.h"

#include <condition_variable>
#include <cstring>

namespace
{
using namespace AoT::Pose;
using namespace AoT::ArcaneLift;
constexpr auto skill = AoT::Skills::Id::ArcaneLift;
// RCDATA id of the bank: 100 * skill id + 1 (D1214).
constexpr int bankResource = 1001;

using Clock = std::chrono::steady_clock;
using Player = RE::PlayerCharacter;
using Point = RE::NiPoint3;
using Controls = RE::UserEvents::USER_EVENT_FLAG;
using Frame = Pose14::Joint;

constexpr float blendIn = .10f, blendOut = .32f;
// D1984: the free flight reaches 1100 like Elemental Convergence (680 ended
// short of the enemies in the 1.6.14 round); a chosen enemy is reached up to
// aimRange, the flight time growing with the distance at the same speed.
constexpr float reach = 1100.f, aimRange = 1500.f, flightSeconds = 32.f / 60.f, flightSpeed = 680.f / flightSeconds;
// D1964: a second press releases the orb early; it waits for minCharge (D1965)
// and the pose crosses from the held charge frame to the release frame in
// releaseFade seconds.
constexpr float minCharge = 2.f, releaseFade = .25f;
// D1984: an enemy within aimCone of the camera line counts as under the aim
// (.985, about 10 degrees, found nobody in the 1.6.14 round).
constexpr float aimCone = .966f;

TDM_API::IVTDM2* tdm{};

// D1983: the second press is read here, from the input, and not only through
// Papyrus (OnKeyDown, then Use, then Start): the key that started the cast is
// the last button pressed before it, and pressing it again releases at once.
struct KeyDown
{
	std::uint32_t device{}, code{};
	Clock::time_point at;
	bool shout{};
};
std::mutex keyMutex;
KeyDown lastKey;
std::atomic_bool keyArmed{}, keyRelease{};
KeyDown startKey;
Clock::time_point keyReleaseAt;
constexpr float clipLength = (LiftTiming::timeline - 1) / LiftTiming::fps;

// The bank: four poses (third/first person, male/female) of `samples` frames,
// then the orb path of each. Layout of the approved build (2.0.4).
struct Track
{
	float x, y, z, scale;
};
static_assert(sizeof(Track) == 4 * sizeof(float));
constexpr std::size_t frameBytes = sizeof(Frame) * Pose14::bones;
constexpr std::size_t poseBytes = LiftTiming::samples * frameBytes;
constexpr std::size_t bankBytes = 4 * poseBytes + 4 * LiftTiming::samples * sizeof(Track);

// The shared clip buffer holds Pose14::frames (169) frames per pose; this
// clip has 439. Each tick copies the frames it reads into a fresh group of
// five slots of the buffer and points the clock there: [a, a, b, lean, lean].
// The duplicates make the sampled pair exact whatever the float rounding of
// time * 180. A group is rewritten only after the other 32 were used, long
// after the animation thread last read it; the clock store publishes the
// copy (D1236).
constexpr unsigned groupSlots = 5;
constexpr unsigned groupCount = static_cast<unsigned>(Pose14::frames) / groupSlots;
static_assert(groupCount >= 8);

std::span<const std::byte> bank;
Track tracks[4][LiftTiming::samples];
unsigned nextGroup{};

std::atomic_bool active{}, queued{};
std::atomic_uint generation{};
std::mutex timerMutex;
std::condition_variable_any wake;
std::jthread timer;
ControlLease controls;
CastingHands hands;
Slide glide;
LiftEffects effects;
bool resourcesReady{};

enum class Phase
{
	charge,
	flight,
	fall,
	burst,
	complete
};

struct Cast
{
	RE::TESObjectCELL* cell{};
	Clock::time_point begun;
	Point start{}, center{}, end{}, ground{};
	float phaseTime{}, scale{ 1.f }, yaw{};
	bool first{}, bound{}, poseDone{};
	// D1964: early release state; skip moves the clip clock to the release frame.
	bool releaseAsked{}, early{};
	float skip{}, fadeAt{}, fadeFrom{}, chargeSeconds{}, blastDamage{}, trackScale{ 1.f }, orbScale{ 1.f };
	RE::ActorHandle aimed;
	// D1983-D1986: who asked the release, the flight time to the target, what
	// chose it, and the cut that ended the pose while the orb flew on.
	const char* releaseSource{ "none" };
	const char* aimSource{ "none" };
	const char* poseCut{};
	float flightTime{ flightSeconds };
	unsigned bank{};
	LiftContact::Result use;
	Phase phase{};
} cast;

const Frame* BankFrame(unsigned pose, unsigned frame)
{
	return reinterpret_cast<const Frame*>(bank.data() + pose * poseBytes + frame * frameBytes);
}

// Copies frames a, b and the lean pose into the next group; returns its first slot.
unsigned Stage(unsigned a, unsigned b, unsigned lean)
{
	const unsigned base = nextGroup * groupSlots;
	nextGroup = (nextGroup + 1) % groupCount;
	auto& clip = Pose14::clips[cast.bank];
	std::memcpy(clip[base], BankFrame(cast.bank, a), frameBytes);
	std::memcpy(clip[base + 1], BankFrame(cast.bank, a), frameBytes);
	std::memcpy(clip[base + 2], BankFrame(cast.bank, b), frameBytes);
	std::memcpy(clip[base + 3], BankFrame(cast.bank, lean), frameBytes);
	std::memcpy(clip[base + 4], BankFrame(cast.bank, lean), frameBytes);
	return base;
}

struct Staged
{
	float clip, lean;
};

// Engine times (frame / 180) of clip frame `frame` and of the lean pose.
Staged StageAt(float frame, unsigned lean)
{
	const auto last = static_cast<float>(LiftTiming::timeline - 1);
	frame = std::clamp(frame, 0.f, last);
	const auto a = static_cast<unsigned>(frame);
	const auto b = std::min(a + 1, LiftTiming::timeline - 1);
	const auto base = static_cast<float>(Stage(a, b, lean));
	return { (base + 1.f + (frame - static_cast<float>(a))) / 180.f, (base + 3.5f) / 180.f };
}

float Ease(float fraction)
{
	const auto u = std::clamp(fraction, 0.f, 1.f);
	return u * u * (3.f - 2.f * u);
}

bool MenuReady()
{
	auto* ui = RE::UI::GetSingleton();
	const auto* map = RE::ControlMap::GetSingleton();
	return ui && map && !ui->GameIsPaused() && !ui->IsItemMenuOpen() &&
	       !ui->IsMenuOpen(RE::Console::MENU_NAME) && !ui->IsMenuOpen(RE::DialogueMenu::MENU_NAME) &&
	       !ui->IsMenuOpen(RE::TweenMenu::MENU_NAME) && map->GetRuntimeData().textEntryCount == 0;
}

// Start is strict. Only a position committed by this cast can explain
// transient loss of controller contact during playback.
const char* PoseBlocker(Player* player, bool continuing, float elapsed)
{
	if (!player || !player->GetCharController()) {
		return "missing controller";
	}
	if (!player->Is3DLoaded()) {
		return "3D unloaded";
	}
	if (player->IsDead()) {
		return "dead";
	}
	if (player->IsOnMount()) {
		return "mounted";
	}
	if (player->IsInRagdollState()) {
		return "ragdoll";
	}
	if (player->IsStaggering()) {
		return "stagger";
	}
	if (player->IsSneaking()) {
		return "sneak";
	}
	if (player->IsAttacking()) {
		return "attack";
	}
	if (player->IsBlocking()) {
		return "block";
	}
	if (player->AsActorState()->IsSwimming()) {
		return "swimming";
	}
	if (player->IsInMidair() && (!continuing || !glide.StillSupported(player, elapsed, cast.scale))) {
		return "midair without supported step";
	}
	if (continuing && !hands.Matches(player)) {
		return "equipment or draw state changed";
	}
	if (continuing && !FullPose14::MatchesView(player, cast.first)) {
		return "view root changed";
	}
	if (!CastingHands::SpellIdle(player)) {
		return "other casting state";
	}
	return nullptr;
}

void ReleasePose()
{
	if (cast.poseDone) {
		return;
	}
	FullPose14::Reset();
	glide.End();
	hands.Release();
	const auto flags = controls.Release();
	if (auto* map = RE::ControlMap::GetSingleton(); map && flags) {
		map->ToggleControls(static_cast<Controls>(flags), true, false);
	}
	cast.poseDone = true;
}

void StopRun(const char* reason)
{
	if (active.exchange(false)) {
		++generation;
		keyArmed = false;
		keyRelease = false;
		ReleasePose();
		effects.Reset();
		SKSE::log::info("ArcaneLift | end: {}", reason);
		// D1967: charge in seconds and the burst damage the charge gave.
		AoT::Skills::LogEnd(skill, cast.use.first, cast.use.hits, cast.use.damage, reason,
			fmt::format("charge={:.2f}s early={} blast-damage={:.0f} release-by={} aim-source={} orb-survived-cut={}",
				cast.chargeSeconds, cast.early, cast.blastDamage, cast.releaseSource, cast.aimSource,
				cast.poseCut ? cast.poseCut : "none"));
	}
}

struct Sight
{
	Point eye, right, forward, up;
};

Sight ReadSight(Player* player)
{
	const auto* camera = RE::PlayerCamera::GetSingleton();
	if (cast.first && camera && camera->cameraRoot) {
		const auto eye = RE::PlayerCamera::GetActiveCameraPosition();
		if (eye.GetDistance(player->GetPosition()) < 210.f * cast.scale) {
			const auto& axes = camera->cameraRoot->world.rotate;
			return { eye, axes * Point{ 1, 0, 0 }, axes * Point{ 0, 1, 0 }, axes * Point{ 0, 0, 1 } };
		}
	}
	const auto yaw = player->GetAimHeading();
	const auto pitch = player->GetAimAngle();
	const Point right{ std::cos(yaw), -std::sin(yaw), 0.f };
	const Point forward{ std::sin(yaw) * std::cos(pitch), std::cos(yaw) * std::cos(pitch), -std::sin(pitch) };
	return { player->GetPosition() + Point{ 0, 0, .88f * player->GetHeight() }, right, forward, right.Cross(forward) };
}

Track SampleTrack(float time)
{
	const auto frame = std::clamp(time, 0.f, LiftTiming::release) * LiftTiming::fps;
	const auto i = static_cast<unsigned>(frame);
	const auto fraction = frame - static_cast<float>(i);
	const auto& a = tracks[cast.bank][i];
	const auto& b = tracks[cast.bank][i + 1];
	return { std::lerp(a.x, b.x, fraction), std::lerp(a.y, b.y, fraction), std::lerp(a.z, b.z, fraction),
		std::lerp(a.scale, b.scale, fraction) };
}

Point ChargePoint(Player* player, const Track& track)
{
	if (cast.first) {
		const auto sight = ReadSight(player);
		return sight.eye + (sight.right * track.x + sight.forward * track.y + sight.up * track.z) * cast.scale;
	}
	const Point right{ std::cos(cast.yaw), -std::sin(cast.yaw), 0.f };
	const Point forward{ std::sin(cast.yaw), std::cos(cast.yaw), 0.f };
	return player->GetPosition() + (right * track.x + forward * track.y + Point{ 0, 0, track.z }) * cast.scale;
}

Point BodyCenter(RE::Actor* actor)
{
	static const RE::BSFixedString torso("NPC Spine2 [Spn2]");
	auto* root = actor->Get3D(false);
	auto* node = root && !actor->IsInRagdollState() ? root->GetObjectByName(torso) : nullptr;
	return node ? node->world.translate : root ? root->worldBound.center : actor->GetPosition();
}

// D1984: the line the player aims along. The camera in both views (the 1.6.14
// build read the character's heading in third person, off the crosshair by the
// shoulder offset); the character's sight when the camera disagrees with it.
Sight AimSight(Player* player, const char*& source)
{
	const auto body = ReadSight(player);
	const auto* camera = RE::PlayerCamera::GetSingleton();
	if (!cast.first && camera && camera->cameraRoot) {
		const auto eye = RE::PlayerCamera::GetActiveCameraPosition();
		const auto& axes = camera->cameraRoot->world.rotate;
		const Sight seen{ eye, axes * Point{ 1, 0, 0 }, axes * Point{ 0, 1, 0 }, axes * Point{ 0, 0, 1 } };
		if (eye.GetDistance(player->GetPosition()) < 1000.f * cast.scale && seen.forward.Dot(body.forward) > .5f) {
			source = "camera";
			return seen;
		}
	}
	source = cast.first ? "camera" : "character";
	return body;
}

bool AimEligible(Player* player, RE::Actor* actor)
{
	return LiftContact::Eligible(player, actor) && actor->IsHostileToActor(player) &&
	       BodyCenter(actor).GetDistance(player->GetPosition()) <= aimRange * cast.scale;
}

// D1984: the enemy under the aim, in the order of Elemental Convergence 2.0
// (D1987): the TDM lock, the crosshair's actor, then the hostile actor closest
// to the camera line inside aimCone, in sight. One line says what was near.
RE::Actor* AimedEnemy(Player* player, const Sight& sight, const char*& source)
{
	if (tdm && tdm->GetTargetLockState()) {
		const auto locked = tdm->GetCurrentTarget().get();
		if (AimEligible(player, locked.get())) {
			source = "TDM-lock";
			return locked.get();
		}
	}
	if (auto* pick = RE::CrosshairPickData::GetSingleton()) {
		for (const auto& handle : { pick->GetActiveTarget(), pick->targetActor }) {
			const auto ref = handle.get();
			auto* actor = ref ? ref->As<RE::Actor>() : nullptr;
			if (AimEligible(player, actor)) {
				source = "crosshair";
				return actor;
			}
		}
	}
	RE::Actor* best{};
	float bestDot = aimCone;
	unsigned hostile = 0, inRange = 0;
	float nearest = -1.f, nearestDot = -2.f;
	bool nearestSight{};
	if (auto* actors = RE::ProcessLists::GetSingleton()) {
		actors->ForEachHighActor([&](RE::Actor* actor) {
			if (!LiftContact::Eligible(player, actor) || !actor->IsHostileToActor(player)) {
				return RE::BSContainer::ForEachResult::kContinue;
			}
			++hostile;
			const auto distance = BodyCenter(actor).GetDistance(player->GetPosition());
			const auto to = BodyCenter(actor) - sight.eye;
			const auto length = to.Length();
			const auto dot = length > 1.f ? to.Dot(sight.forward) / length : -1.f;
			bool extra{};
			const bool seen = player->HasLineOfSight(actor, extra);
			if (nearest < 0.f || distance < nearest) {
				nearest = distance;
				nearestDot = dot;
				nearestSight = seen;
			}
			if (distance > aimRange * cast.scale) {
				return RE::BSContainer::ForEachResult::kContinue;
			}
			++inRange;
			if (dot > bestDot && seen) {
				bestDot = dot;
				best = actor;
			}
			return RE::BSContainer::ForEachResult::kContinue;
		});
	}
	source = best ? "cone" : "none";
	SKSE::log::info("ArcaneLift | aim candidates hostile={} in-range={} chosen={:08X} dot={:.3f} nearest={:.0f} nearest-dot={:.3f} nearest-in-sight={}",
		hostile, inRange, best ? best->GetFormID() : 0, best ? bestDot : 0.f, nearest, nearestDot, nearestSight);
	return best;
}

// D1984: with no enemy, the point under the crosshair inside the reach.
std::optional<Point> CrosshairPoint(Player* player)
{
	auto* pick = RE::CrosshairPickData::GetSingleton();
	if (!pick || !pick->targetCollider) {
		return std::nullopt;
	}
	const auto point = pick->collisionPoint;
	const auto range = point.GetDistance(player->GetPosition());
	if (!std::isfinite(range) || range < 60.f * cast.scale || range > reach * cast.scale) {
		return std::nullopt;
	}
	return point;
}

// D1969: 80 at 2 s, 105 at 3 s, 130 at 4 s (25 a second), 160 at the full charge.
float ChargeDamage(float seconds, bool full)
{
	return full ? LiftContact::baseDamage : std::min(LiftContact::baseDamage, 80.f + 25.f * (std::max(seconds, minCharge) - 2.f));
}

void BeginFlight(Player* player, float time)
{
	const char* sightSource = "character";
	const auto sight = AimSight(player, sightSource);
	const auto rangeEnd = cast.center + sight.forward * (reach * cast.scale);
	const char* source = "none";
	auto* enemy = AimedEnemy(player, sight, source);
	std::optional<Point> pointed;
	std::optional<LiftContact::Hit> aim;
	if (!enemy) {
		if ((pointed = CrosshairPoint(player))) {
			source = "crosshair-point";
		} else {
			aim = LiftContact::Ray(player, cast.center + sight.forward * (24.f * cast.scale), rangeEnd);
		}
	}
	cast.start = cast.center;
	cast.aimed = enemy ? enemy->GetHandle() : RE::ActorHandle{};
	cast.aimSource = source;
	cast.end = enemy ? BodyCenter(enemy) : pointed ? *pointed : aim ? aim->point : rangeEnd;
	if (const auto floor = LiftContact::Floor(player, cast.end, cast.scale)) {
		cast.end.z = std::max(cast.end.z, floor->z + (LiftTiming::orbRadius + 5.f) * cast.scale);
	}
	// D1984: the same speed as the approved flight; a farther target takes longer.
	cast.flightTime = std::max(flightSeconds, cast.start.GetDistance(cast.end) / (flightSpeed * cast.scale));
	cast.phase = Phase::flight;
	cast.phaseTime = time;
	if (!cast.early) {
		cast.chargeSeconds = LiftTiming::release;
	}
	cast.blastDamage = ChargeDamage(cast.chargeSeconds, !cast.early);
	cast.orbScale = cast.early ? std::clamp(cast.trackScale / std::max(SampleTrack(LiftTiming::release).scale, .01f), .3f, 1.f) : 1.f;
	// D1952, D1966: the cost and the cooldown are taken when the orb leaves the
	// hands; a cast broken while it gathers (stagger, a hit) costs nothing.
	AoT::Skills::Commit(skill, player);
	SKSE::log::info("ArcaneLift | orb release view={} aim={:08X} aim-source={} sight={} distance={:.0f} flight={:.2f}s charge={:.2f}s early={} release-by={} damage={:.0f}",
		cast.first ? "1P" : "3P", enemy ? enemy->GetFormID() : aim ? aim->actor : 0, source, sightSource,
		cast.start.GetDistance(cast.end), cast.flightTime, cast.chargeSeconds, cast.early, cast.releaseSource, cast.blastDamage);
}

void BeginFall(Player* player, const LiftContact::Touch& contact, float time)
{
	const auto search = contact.actor ? contact.surface : contact.center;
	auto floor = LiftContact::Floor(player, search, cast.scale);
	if (!floor && contact.actor) {
		floor = LiftContact::Floor(player, contact.center, cast.scale);
	}
	if (!floor) {
		cast.phase = Phase::complete;
		effects.Reset();
		SKSE::log::info("ArcaneLift | orb dissipated: no ground below contact target={:08X}", contact.actor);
		return;
	}
	cast.phase = Phase::fall;
	cast.phaseTime = time;
	cast.start = contact.center;
	cast.ground = *floor;
	cast.end = *floor + Point{ 0, 0, 21.f * cast.scale };
	SKSE::log::info("ArcaneLift | orb fracture target={:08X} drop={:.1f}", contact.actor, cast.start.z - cast.end.z);
}

bool TickEffects(Player* player, float time)
{
	if (cast.phase == Phase::charge) {
		if (time < LiftTiming::charge) {
			return true;
		}
		// An early release keeps the orb where the charge left it (D1964).
		if (!cast.early) {
			cast.yaw = player->GetAngleZ();
			const auto track = SampleTrack(time);
			cast.center = ChargePoint(player, track);
			cast.trackScale = track.scale;
		}
		const auto shown = cast.trackScale;
		if (time >= LiftTiming::release) {
			BeginFlight(player, time);
		}
		return effects.ShowOrb(cast.center, shown * cast.scale, time, cast.first);
	}
	if (cast.phase == Phase::flight) {
		const auto progress = std::clamp((time - cast.phaseTime) / cast.flightTime, 0.f, 1.f);
		const float u = progress * (1.22f - .22f * progress);
		// D1968: the orb keeps flying at the aimed enemy while it moves.
		if (const auto enemy = cast.aimed.get(); enemy && LiftContact::Eligible(player, enemy.get())) {
			cast.end = BodyCenter(enemy.get());
		}
		const auto next = cast.start + (cast.end - cast.start) * u + Point{ 0, 0, 32.f * cast.scale * std::sin(3.141593f * u) };
		if (const auto contact = LiftContact::Sweep(player, cast.center, next, cast.scale)) {
			BeginFall(player, *contact, time);
		} else if (progress >= 1.f) {
			BeginFall(player, { next, next, 0 }, time);
		} else {
			cast.center = next;
			return effects.ShowOrb(cast.center, cast.scale * cast.orbScale, time, cast.first);
		}
	}
	const auto age = time - cast.phaseTime;
	if (cast.phase == Phase::fall) {
		if (age < LiftTiming::fall) {
			const auto fraction = std::pow(age / LiftTiming::fall, 1.5f);
			const auto center = cast.start + (cast.end - cast.start) * fraction;
			return effects.ShowFall(center, cast.scale, age);
		}
		effects.Burst(cast.ground, cast.scale, 0.f);
		cast.phase = Phase::burst;
		cast.phaseTime = time;
		const auto sounded = effects.Sound(cast.ground);
		SKSE::log::info("ArcaneLift | ground blast ({:.1f}, {:.1f}, {:.1f}) sound={}",
			cast.ground.x, cast.ground.y, cast.ground.z, sounded);
		// The one hit of the cast: once per burst, never on contact (D1236).
		cast.use = LiftContact::Damage(player, cast.ground, cast.scale, cast.blastDamage);
	} else if (cast.phase == Phase::burst) {
		if (age < LiftTiming::burst) {
			effects.Burst(cast.ground, cast.scale, age);
		} else {
			effects.Reset();
			cast.phase = Phase::complete;
		}
	}
	return true;
}

void Tick()
{
	const auto now = Clock::now();
	auto* player = Player::GetSingleton();
	if (!player || player->IsDead() || player->GetParentCell() != cast.cell || !MenuReady()) {
		StopRun("player or cell changed");
		return;
	}
	if (!cast.poseDone) {
		const auto elapsed = std::chrono::duration<float>(now - cast.begun).count();
		if (const auto* reason = PoseBlocker(player, true, elapsed)) {
			SKSE::log::info("ArcaneLift | interruption f={:.1f} reason={}", elapsed * LiftTiming::fps, reason);
			if (cast.phase == Phase::charge) {
				StopRun(reason);
				return;
			}
			// D1985: once released the orb is on its own; a hit on the caster
			// ends only the pose, and the orb flies, falls and bursts.
			ReleasePose();
			cast.poseCut = reason;
			SKSE::log::info("ArcaneLift | pose cut reason={} phase={} orb continues", reason, static_cast<int>(cast.phase));
		}
	}
	if (!cast.bound) {
		if (!FullPose14::HasOutput()) {
			if (now - cast.begun > std::chrono::milliseconds(400)) {
				StopRun("animation graph did not respond");
				AoT::Skills::Notice(skill, "failed");
			}
			return;
		}
		cast.bound = true;
		effects.StartSound(player->GetPosition() + Point{ 0, 0, 110.f });
		cast.begun = now;
	}
	const auto raw = std::chrono::duration<float>(now - cast.begun).count();
	// D1983: the release read from the input reaches the cast on the next tick.
	if (keyRelease.exchange(false) && cast.phase == Phase::charge && !cast.releaseAsked) {
		cast.releaseAsked = true;
		cast.releaseSource = "input";
		SKSE::log::info("ArcaneLift | release asked source=input device={} code={} charge={:.2f}s",
			startKey.device, startKey.code, raw + cast.skip);
	}
	// D1964: an asked release fires once the charge reaches minCharge; the clip
	// clock then jumps to the release frame and the pose crosses over to it.
	if (cast.releaseAsked && !cast.early && cast.phase == Phase::charge) {
		const auto charged = raw + cast.skip;
		if (charged >= std::max(minCharge, LiftTiming::charge) && charged < LiftTiming::release) {
			cast.early = true;
			cast.chargeSeconds = charged;
			cast.fadeFrom = charged * LiftTiming::fps;
			cast.fadeAt = raw;
			cast.skip = LiftTiming::release - raw;
			SKSE::log::info("ArcaneLift | early release charge={:.2f}s", charged);
		}
	}
	const auto time = raw + cast.skip;
	if (!cast.poseDone) {
		if (time >= clipLength) {
			ReleasePose();
		} else if (cast.early && raw - cast.fadeAt < releaseFade) {
			const auto from = static_cast<unsigned>(std::clamp(std::lround(cast.fadeFrom), 0l, static_cast<long>(LiftTiming::timeline - 1)));
			glide.Update(player, time, cast.scale);
			const auto staged = StageAt(time * LiftTiming::fps, from);
			FullPose14::SetTransition(staged.clip, staged.lean, 1.f - Ease((raw - cast.fadeAt) / releaseFade));
		} else {
			const auto weight = Ease(time / blendIn) * Ease((clipLength - time) / blendOut);
			const float lean = glide.Update(player, time, cast.scale);
			const bool leaning = !cast.first && std::abs(lean) > .0001f;
			const auto side = LiftTiming::timeline + (lean > 0.f ? 1u : 0u);
			const auto staged = StageAt(time * LiftTiming::fps, side);
			if (leaning) {
				FullPose14::SetTransition(staged.clip, staged.lean, std::abs(lean));
			} else {
				FullPose14::SetTime(staged.clip, weight);
			}
		}
	}
	if (!TickEffects(player, time)) {
		StopRun("effect could not be attached");
	} else if (cast.phase == Phase::complete && cast.poseDone) {
		StopRun("complete");
	}
}

void Press()
{
	// D1964: a second press (key or power) while the orb charges releases it.
	if (active) {
		if (cast.phase == Phase::charge && !cast.releaseAsked) {
			cast.releaseAsked = true;
			cast.releaseSource = "papyrus";
			SKSE::log::info("ArcaneLift | release asked source=papyrus");
		} else if (cast.releaseAsked && std::strcmp(cast.releaseSource, "input") == 0) {
			// D1983: how much sooner the input saw the press than the Papyrus path.
			std::lock_guard lock(keyMutex);
			SKSE::log::info("ArcaneLift | release asked source=papyrus input-lead={}ms",
				std::chrono::duration_cast<std::chrono::milliseconds>(Clock::now() - keyReleaseAt).count());
		}
		return;
	}
	auto* player = Player::GetSingleton();
	auto* map = RE::ControlMap::GetSingleton();
	const auto* camera = RE::PlayerCamera::GetSingleton();
	if (!MenuReady() || !map || !map->IsMovementControlsEnabled() || !map->IsFightingControlsEnabled()) {
		AoT::Skills::Notice(skill, "controls");
		return;
	}
	// Any hands are accepted (D1236); only a draw or sheathe in progress refuses.
	if (!player || PoseBlocker(player, false, 0.f) || !CastingHands::Stable(player) ||
		!player->GetParentCell() || !camera || (!camera->IsInFirstPerson() && !camera->IsInThirdPerson())) {
		AoT::Skills::Notice(skill, "state");
		return;
	}
	if (!AoT::Skills::Afford(skill, player)) {
		return;
	}
	const bool first = camera->IsInFirstPerson();
	const auto* base = player->GetActorBase();
	cast = {};
	cast.bank = (first ? 2u : 0u) + (base && base->GetSex() == RE::SEX::kFemale ? 1u : 0u);
	nextGroup = 0;
	const auto opening = StageAt(0.f, LiftTiming::timeline);
	if (!FullPose14::Begin(player, false, true)) {
		AoT::Skills::Notice(skill, "failed");
		return;
	}
	if (!effects.Begin(player)) {
		FullPose14::Reset();
		AoT::Skills::Notice(skill, "failed");
		return;
	}
	hands.Hide(player);
	AoT::Skills::Arm(skill);
	cast.cell = player->GetParentCell();
	cast.scale = player->GetScale();
	cast.first = first;
	cast.yaw = player->GetAngleZ();
	cast.begun = Clock::now();
	std::uint32_t enabled{}, stored{};
	map->GetControlsState(enabled, stored);
	const bool sliding = glide.Begin(map);
	const auto mask = (sliding ? 0u : static_cast<unsigned>(Controls::kMovement)) | static_cast<unsigned>(Controls::kJumping);
	if (const auto flags = controls.Acquire(enabled, mask)) {
		map->ToggleControls(static_cast<Controls>(flags), false, false);
	}
	if (auto* input = RE::PlayerControls::GetSingleton()) {
		input->data.moveInputVec = {};
		input->data.prevMoveVec = {};
	}
	FullPose14::SetTime(opening.clip, 0.f);
	{
		std::lock_guard lock(timerMutex);
		active = true;
	}
	wake.notify_one();
	// D1983: the button pressed last, shortly before this start, is the one
	// that asked it (the skill key, or Shout for the power).
	{
		std::lock_guard lock(keyMutex);
		const auto age = std::chrono::duration<float>(Clock::now() - lastKey.at).count();
		startKey = lastKey;
		keyRelease = false;
		keyArmed = lastKey.at != Clock::time_point{} && age < 1.5f;
		SKSE::log::info("ArcaneLift | start bank={} view={} glide={} release-key={} device={} code={} shout={} key-age={:.2f}s",
			cast.bank, first ? "1P" : "3P", sliding, keyArmed.load(), startKey.device, startKey.code, startKey.shout, age);
	}
}

// D1983: movement, looking and attacking never start the skill, so they never
// count as its key.
bool SkillCandidate(std::string_view user)
{
	for (const std::string_view skip : { "Forward", "Back", "Strafe Left", "Strafe Right", "Move", "Look",
			 "Left Attack/Block", "Right Attack/Block" }) {
		if (user == skip) {
			return false;
		}
	}
	return true;
}

void Key(const RE::ButtonEvent& button)
{
	const std::string_view user = button.QUserEvent().c_str() ? button.QUserEvent().c_str() : "";
	if (!SkillCandidate(user)) {
		return;
	}
	const KeyDown key{ static_cast<std::uint32_t>(button.GetDevice()), button.GetIDCode(), Clock::now(), user == "Shout" };
	std::lock_guard lock(keyMutex);
	lastKey = key;
	if (keyArmed && active && !keyRelease &&
		((key.device == startKey.device && key.code == startKey.code) || (key.shout && startKey.shout))) {
		keyReleaseAt = key.at;
		keyRelease = true;
	}
}

// The left stick feeds the glide; buttons feed the release key (D1983).
class StickSink final : public RE::BSTEventSink<RE::InputEvent*>
{
	RE::BSEventNotifyControl ProcessEvent(RE::InputEvent* const* list, RE::BSTEventSource<RE::InputEvent*>*) override
	{
		for (auto* event = list ? *list : nullptr; event; event = event->next) {
			glide.Stick(event->AsThumbstickEvent());
			if (const auto* button = event->AsButtonEvent(); button && button->IsDown()) {
				Key(*button);
			}
		}
		return RE::BSEventNotifyControl::kContinue;
	}
} stickSink;
bool stickRegistered{};

bool LoadPoses()
{
	const auto bytes = AoT::Pose::Embedded(bankResource);
	if (bytes.size() != bankBytes) {
		return false;
	}
	bank = bytes.first(4 * poseBytes);
	std::memcpy(tracks, bytes.data() + 4 * poseBytes, sizeof(tracks));
	return true;
}
}

namespace AoT::ArcaneLift
{
	void OnPostPostLoad()
	{
		if (!LoadPoses()) {
			bank = {};
			SKSE::log::error("ArcaneLift | pose bank missing or wrong size (expected {} bytes)", bankBytes);
		}
		// D1984: optional; the TDM target lock is the first choice of the aim.
		const auto module = GetModuleHandleW(L"TrueDirectionalMovement.dll");
		const auto request = module ? reinterpret_cast<TDM_API::_RequestPluginAPI>(GetProcAddress(module, "RequestPluginAPI")) : nullptr;
		tdm = request ? static_cast<TDM_API::IVTDM2*>(request(TDM_API::InterfaceVersion::V2)) : nullptr;
		SKSE::log::info("ArcaneLift | optional TDM API available={}", tdm != nullptr);
	}

	void OnDataLoaded()
	{
		glide.Init();
		resourcesReady = effects.Load();
		SKSE::log::info("ArcaneLift | resources ready={}", resourcesReady);
		FullPose14::Install();
		if (!stickRegistered) {
			if (auto* inputManager = RE::BSInputDeviceManager::GetSingleton()) {
				inputManager->AddEventSink(&stickSink);
				stickRegistered = true;
			}
		}
		if (timer.joinable()) {
			return;
		}
		timer = std::jthread([](std::stop_token token) {
			while (!token.stop_requested()) {
				std::unique_lock lock(timerMutex);
				wake.wait(lock, token, [] { return active.load(); });
				lock.unlock();
				if (token.stop_requested()) {
					break;
				}
				if (!queued.exchange(true)) {
					const auto requested = generation.load();
					SKSE::GetTaskInterface()->AddTask([requested] {
						if (active && generation == requested) {
							Tick();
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
		StopRun("save lifecycle");
	}

	void OnPostLoadGame() { StopRun("load-reset"); }

	void Request()
	{
		if (Supported()) {
			Press();
		}
	}

	void Stop() { StopRun("stop"); }

	bool Running() { return active.load(); }

	bool Supported() { return !bank.empty() && resourcesReady; }
}
