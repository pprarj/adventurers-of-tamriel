#include "Skills/FaultlineSlam/FaultlineSlam.h"

#include "Skills/Backstab/ControlLease.h"
#include "Skills/FaultlineSlam/SlamContact.h"
#include "Skills/FaultlineSlam/SlamEffects.h"
#include "Skills/FaultlineSlam/SlamTiming.h"
#include "Skills/Pose/FullPose14.h"
#include "Skills/Pose/Pose14.h"
#include "Skills/Pose/Resource.h"
#include "Skills/Poise.h"
#include "Skills/Skills.h"

#include <condition_variable>
#include <cstring>

namespace
{
	using namespace AoT::Pose;
	using namespace SlamTiming;
	using Clock = std::chrono::steady_clock;
	using Player = RE::PlayerCharacter;
	using Controls = RE::UserEvents::USER_EVENT_FLAG;

	constexpr auto skill = AoT::Skills::Id::FaultlineSlam;
	// Resource id of the pose bank: 100 * skill id + bank (D1214).
	constexpr int kBankId = 701;
	// Two banks (male, female) of the baked samples, one pose per sample.
	constexpr std::size_t bankSize = sampleCount * sizeof(Pose14::clips[0][0]);
	constexpr float enterTime = .095f;
	constexpr float exitTime = .12f;
	constexpr auto bindingTimeout = std::chrono::milliseconds(400);
	static_assert(sampleCount < Pose14::frames);
	// Disabling Fighting can start a sheathe transition before the ground hit.
	constexpr auto duringSlam = static_cast<std::uint32_t>(Controls::kMovement) |
	                            static_cast<std::uint32_t>(Controls::kJumping);
	static_assert((duringSlam & static_cast<std::uint32_t>(Controls::kFighting)) == 0);

	std::span<const std::byte> bank;
	std::atomic_bool active{}, queued{};
	std::atomic_uint generation{};
	std::mutex timerMutex;
	std::condition_variable_any wake;
	std::jthread timer;

	ControlLease controls;
	SlamEffects::Cues cues;
	Clock::time_point begun;
	RE::FormID weaponId{};
	RE::TESObjectCELL* cell{};
	bool bound{}, reachedImpact{};
	SlamContact::Result use;

	float Ease(float a_time)
	{
		const auto u = std::clamp(a_time, 0.f, 1.f);
		return u * u * (3.f - 2.f * u);
	}

	// The approved list (D1232): any two-handed melee weapon (greatsword,
	// battleaxe, warhammer; the last two share the two-handed axe type).
	RE::TESObjectWEAP* TwoHanded(Player* a_player)
	{
		auto* item = a_player ? a_player->GetEquippedObject(false) : nullptr;
		auto* weapon = item ? item->As<RE::TESObjectWEAP>() : nullptr;
		return weapon && (weapon->IsTwoHandedSword() || weapon->IsTwoHandedAxe()) ? weapon : nullptr;
	}

	bool MenuReady()
	{
		auto* ui = RE::UI::GetSingleton();
		auto* map = RE::ControlMap::GetSingleton();
		return ui && map && !ui->GameIsPaused() && !ui->IsItemMenuOpen() &&
		       !ui->IsMenuOpen(RE::Console::MENU_NAME) && !ui->IsMenuOpen(RE::DialogueMenu::MENU_NAME) &&
		       !ui->IsMenuOpen(RE::TweenMenu::MENU_NAME) && map->GetRuntimeData().textEntryCount == 0;
	}

	const char* ActorInterruption(Player* a_player)
	{
		if (!a_player || !a_player->GetCharController() || !a_player->Is3DLoaded() || a_player->IsDead()) {
			return "player unavailable";
		}
		if (a_player->IsStaggering() || a_player->IsInRagdollState()) {
			return "stagger or ragdoll";
		}
		if (a_player->IsOnMount() || a_player->IsInMidair() || a_player->AsActorState()->IsSwimming()) {
			return "player left the ground";
		}
		if (!a_player->AsActorState()->IsWeaponDrawn()) {
			return "weapon no longer drawn";
		}
		return nullptr;
	}

	bool ThirdPerson()
	{
		const auto* camera = RE::PlayerCamera::GetSingleton();
		return camera && camera->IsInThirdPerson();
	}

	void StopRun(const char* a_reason)
	{
		if (!active.exchange(false)) {
			return;
		}
		AoT::Skills::Poise::Release(skill);
		++generation;
		cues.Reset();
		FullPose14::Reset();
		const auto flags = controls.Release();
		if (auto* map = RE::ControlMap::GetSingleton(); map && flags) {
			map->ToggleControls(static_cast<Controls>(flags), true, false);
		}
		SKSE::log::info("FaultlineSlam | stopped: {}, reached ground contact={}", a_reason, reachedImpact);
		AoT::Skills::LogEnd(skill, use.first, use.hits, use.damage, a_reason);
	}

	void Tick()
	{
		auto* player = Player::GetSingleton();
		if (const auto* reason = ActorInterruption(player)) {
			StopRun(reason);
			return;
		}
		if (!MenuReady()) {
			StopRun("menu opened");
			return;
		}
		if (player->IsAttacking() || player->IsBlocking()) {
			StopRun("normal attack or block");
			return;
		}
		if (!ThirdPerson() || !FullPose14::MatchesView(player, false)) {
			StopRun("camera or graph changed");
			return;
		}
		const auto* weapon = TwoHanded(player);
		if (!weapon || weapon->GetFormID() != weaponId || player->GetParentCell() != cell) {
			StopRun("weapon or cell changed");
			return;
		}

		const auto now = Clock::now();
		if (!bound) {
			if (!FullPose14::HasOutput()) {
				if (now - begun > bindingTimeout) {
					StopRun("no animation output");
					AoT::Skills::Notice(skill, "failed");
				}
				return;
			}
			bound = true;
			begun = now;
		}

		const auto elapsed = std::chrono::duration<float>(now - begun).count();
		if (elapsed < enterTime) {
			FullPose14::SetTime(0.f, Ease(elapsed / enterTime));
			return;
		}
		const float playbackTime = elapsed - enterTime;
		cues.Advance(player, playbackTime);
		if (!reachedImpact && playbackTime >= groundContact) {
			reachedImpact = true;
			// D1966: the ground contact is the effect.
			AoT::Skills::Commit(skill, player);
			auto impact = SlamEffects::Impact(player);
			cues.dust = std::move(impact.dust);
			use = SlamContact::Damage(player, *weapon, impact.point);
			SKSE::log::info("FaultlineSlam | ground contact (sample 45) at {:.3f}s", playbackTime);
		}
		if (playbackTime >= playbackDuration + exitTime) {
			StopRun("complete");
			return;
		}
		const auto weight = 1.f - Ease((playbackTime - playbackDuration) / exitTime);
		// The engine interpolates at 180 slots per second; each slot here is a 60 fps sample.
		FullPose14::SetTime(std::min(SampleTime(playbackTime), clipDuration) * (sampleRate / 180.f), weight);
	}

	void Start()
	{
		if (active) {
			return;
		}
		auto* player = Player::GetSingleton();
		auto* map = RE::ControlMap::GetSingleton();
		if (!player || !map || !MenuReady() || !map->IsFightingControlsEnabled()) {
			AoT::Skills::Notice(skill, "controls");
			return;
		}
		const auto* weapon = TwoHanded(player);
		if (!weapon || !player->AsActorState()->IsWeaponDrawn()) {
			AoT::Skills::Notice(skill, "weapon_twohanded");
			return;
		}
		if (ActorInterruption(player) || player->IsAttacking() || player->IsBlocking()) {
			AoT::Skills::Notice(skill, "state");
			return;
		}
		if (!ThirdPerson()) {
			AoT::Skills::Notice(skill, "third_person");
			return;
		}
		if (!AoT::Skills::Afford(skill, player)) {
			return;
		}
		for (unsigned b = 0; b < 2; ++b) {
			std::memcpy(Pose14::clips[b], bank.data() + b * bankSize, bankSize);
			// Hold the last sample in the next slot, so the final sample never
			// interpolates toward what another skill left in the buffer.
			std::memcpy(Pose14::clips[b][sampleCount], Pose14::clips[b][sampleCount - 1], sizeof(Pose14::clips[b][0]));
		}
		if (!FullPose14::Begin(player)) {
			AoT::Skills::Notice(skill, "failed");
			return;
		}
		AoT::Skills::Arm(skill);
		AoT::Skills::Poise::Hold(skill);

		weaponId = weapon->GetFormID();
		cell = player->GetParentCell();
		std::uint32_t enabled{}, stored{};
		map->GetControlsState(enabled, stored);
		if (const auto flags = controls.Acquire(enabled, duringSlam)) {
			map->ToggleControls(static_cast<Controls>(flags), false, false);
		}
		if (auto* playerControls = RE::PlayerControls::GetSingleton()) {
			playerControls->data.moveInputVec = {};
			playerControls->data.prevMoveVec = {};
		}
		cues.Reset();
		bound = reachedImpact = false;
		use = {};
		begun = Clock::now();
		FullPose14::SetTime(0.f, 0.f);
		{
			std::lock_guard lock(timerMutex);
			active = true;
		}
		wake.notify_one();
		SKSE::log::info("FaultlineSlam | started weapon={:08X} base={} third person", weaponId, weapon->GetAttackDamage());
	}
}

namespace AoT::FaultlineSlam
{
	void OnPostPostLoad()
	{
		bank = AoT::Pose::Embedded(kBankId);
		if (bank.size() != 2 * bankSize) {
			SKSE::log::error("FaultlineSlam | pose bank missing or wrong size ({} bytes)", bank.size());
			bank = {};
		}
	}

	void OnDataLoaded()
	{
		SlamEffects::Load();
		FullPose14::Install();
		if (timer.joinable()) {
			return;
		}
		timer = std::jthread([](std::stop_token a_stop) {
			while (!a_stop.stop_requested()) {
				std::unique_lock lock(timerMutex);
				wake.wait(lock, a_stop, [] { return active.load(); });
				lock.unlock();
				if (a_stop.stop_requested()) {
					return;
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
		StopRun("game lifecycle");
	}

	void OnPostLoadGame() { StopRun("load-reset"); }

	void Request()
	{
		if (Supported()) {
			Start();
		}
	}

	void Stop() { StopRun("stop"); }

	bool Running() { return active.load(); }

	bool Supported() { return !bank.empty(); }
}
