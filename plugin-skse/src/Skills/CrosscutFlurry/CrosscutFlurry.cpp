#include "Skills/CrosscutFlurry/CrosscutFlurry.h"

#include "Skills/Backstab/ControlLease.h"
#include "Skills/CrosscutFlurry/FlurryContact.h"
#include "Skills/CrosscutFlurry/FlurryEffects.h"
#include "Skills/Pose/FullPose14.h"
#include "Skills/Pose/Pose14.h"
#include "Skills/Pose/Resource.h"
#include "Skills/Poise.h"
#include "Skills/Skills.h"

#include <condition_variable>
#include <cstring>

namespace
{
	using namespace std::chrono_literals;
	using namespace AoT::Pose;
	using Clock = std::chrono::steady_clock;
	using Control = RE::UserEvents::USER_EVENT_FLAG;

	constexpr auto skill = AoT::Skills::Id::CrosscutFlurry;
	constexpr float duration = 168.f / 180.f;
	constexpr auto movementMask = static_cast<std::uint32_t>(Control::kMovement) |
	                              static_cast<std::uint32_t>(Control::kJumping);

	std::span<const std::byte> bank;
	Clock::time_point started;
	std::atomic_bool playing{}, queued{};
	std::atomic_uint epoch{};
	std::condition_variable_any wake;
	std::mutex gate;
	std::jthread timer;
	bool seenOutput{};
	FlurryHits::Clock contacts;
	FlurryEffects::Player effects;
	ControlLease movement;

	void LockMovement(RE::ControlMap& a_map)
	{
		std::uint32_t enabled{}, stored{};
		a_map.GetControlsState(enabled, stored);
		const auto acquired = movement.Acquire(enabled, movementMask);
		if (acquired) {
			a_map.ToggleControls(static_cast<Control>(acquired), false, false);
		}
		// Clear a held stick or key already sampled on the frame of the request.
		if (auto* controls = RE::PlayerControls::GetSingleton()) {
			controls->data.moveInputVec = { 0.f, 0.f };
			controls->data.prevMoveVec = { 0.f, 0.f };
		}
	}

	void UnlockMovement()
	{
		const auto owned = movement.Release();
		if (auto* map = RE::ControlMap::GetSingleton(); owned && map) {
			map->ToggleControls(static_cast<Control>(owned), true, false);
		}
	}

	bool MenuAllows()
	{
		auto* ui = RE::UI::GetSingleton();
		auto* map = RE::ControlMap::GetSingleton();
		return ui && map && !ui->GameIsPaused() && !ui->IsItemMenuOpen() &&
		       !ui->IsMenuOpen(RE::Console::MENU_NAME) && !ui->IsMenuOpen(RE::DialogueMenu::MENU_NAME) &&
		       !ui->IsMenuOpen(RE::TweenMenu::MENU_NAME) && map->GetRuntimeData().textEntryCount == 0 &&
		       map->IsFightingControlsEnabled();
	}

	bool DualSwords(RE::PlayerCharacter* a_player)
	{
		if (!a_player || !a_player->Is3DLoaded() || a_player->IsDead() || !a_player->AsActorState()->IsWeaponDrawn()) {
			return false;
		}
		for (bool left : { false, true }) {
			auto* form = a_player->GetEquippedObject(left);
			auto* weapon = form ? form->As<RE::TESObjectWEAP>() : nullptr;
			if (!weapon || !weapon->IsOneHandedSword()) {
				return false;
			}
		}
		return true;
	}

	void StopRun(const char* a_reason)
	{
		if (!playing.exchange(false)) {
			return;
		}
		UnlockMovement();
		AoT::Skills::Poise::Release(skill);
		++epoch;
		FullPose14::Reset();
		SKSE::log::info("CrosscutFlurry | fx spawned={} played={} damaging contacts={} crossing={}", effects.spawns, effects.sounds, effects.hits, effects.crossed);
		SKSE::log::info("CrosscutFlurry | stopped: {}, pose output={}", a_reason, seenOutput);
		// D1967: the use line; the first slash frame is the effect (D1966).
		const auto aimed = FlurryContact::aimed.get();
		AoT::Skills::LogEnd(skill, aimed ? aimed->GetFormID() : 0, static_cast<std::uint32_t>(effects.hits), 0.f, a_reason);
		FlurryContact::aimed.reset();
	}

	void Tick()
	{
		auto* player = RE::PlayerCharacter::GetSingleton();
		auto* camera = RE::PlayerCamera::GetSingleton();
		// D1863: one reason per check, so the log says which one ended a run.
		const char* why = !MenuAllows()            ? "menu or controls" :
		                  !camera                  ? "no camera" :
		                  !DualSwords(player)      ? "weapons changed" :
		                  player->IsStaggering()   ? "staggered" :
		                  player->IsOnMount()      ? "mounted" :
		                  !FullPose14::MatchesView(player, camera->IsInFirstPerson()) ? "view changed" :
		                                             nullptr;
		if (why) {
			StopRun(why);
			return;
		}
		float elapsed = std::chrono::duration<float>(Clock::now() - started).count();
		if (!seenOutput) {
			if (FullPose14::HasOutput()) {
				seenOutput = true;
				started = Clock::now();
				elapsed = 0;
			} else if (elapsed > .35f) {
				StopRun("no animation output");
				AoT::Skills::Notice(skill, "failed");
				return;
			} else {
				return;
			}
		}
		const auto blades = FlurryEffects::Blades(player, camera->IsInFirstPerson());
		effects.Advance(player, blades, elapsed);
		contacts.Advance(elapsed, [&](std::size_t i, FlurryHits::Hand h) {
			AoT::Skills::Commit(skill, player);
			if (auto hit = FlurryContact::Apply(player, i, h)) {
				effects.Hit(player, *hit, blades, i);
			}
		});
		if (elapsed >= duration) {
			StopRun("complete");
			return;
		}
		const float blend = std::clamp(std::min(elapsed / .035f, (duration - elapsed) / .065f), 0.f, 1.f);
		FullPose14::SetTime(elapsed, blend * blend * (3 - 2 * blend));
	}

	void Start()
	{
		auto* player = RE::PlayerCharacter::GetSingleton();
		if (!player || playing) {
			return;
		}
		if (!MenuAllows()) {
			AoT::Skills::Notice(skill, "controls");
			return;
		}
		if (!DualSwords(player)) {
			AoT::Skills::Notice(skill, "weapon_dual_swords");
			return;
		}
		if (player->IsOnMount() || player->IsInMidair() || player->IsStaggering() || player->AsActorState()->IsSwimming()) {
			AoT::Skills::Notice(skill, "state");
			return;
		}
		auto* map = RE::ControlMap::GetSingleton();
		if (!map || !AoT::Skills::Afford(skill, player)) {
			return;
		}
		std::memcpy(Pose14::clips, bank.data(), sizeof(Pose14::clips));
		if (!FullPose14::Begin(player)) {
			AoT::Skills::Notice(skill, "failed");
			return;
		}
		AoT::Skills::Arm(skill);
		AoT::Skills::Poise::Hold(skill);
		LockMovement(*map);
		effects = {};
		contacts = {};
		FlurryContact::aimed = FlurryContact::Select(player);
		seenOutput = false;
		started = Clock::now();
		FullPose14::SetTime(0, 0);
		{
			std::lock_guard lock(gate);
			playing = true;
		}
		wake.notify_one();
		SKSE::log::info("CrosscutFlurry | started");
	}
}

namespace AoT::CrosscutFlurry
{
	void OnPostPostLoad()
	{
		FlurryContact::FindLockAPI();
		bank = AoT::Pose::Embedded(AoT::Pose::kCrosscutFlurry);
		if (bank.size() != sizeof(Pose14::clips)) {
			SKSE::log::error("CrosscutFlurry | pose bank missing or wrong size ({} bytes)", bank.size());
			bank = {};
		}
	}

	void OnDataLoaded()
	{
		FlurryEffects::Load();
		FullPose14::Install();
		if (timer.joinable()) {
			return;
		}
		timer = std::jthread([](std::stop_token a_stop) {
			while (!a_stop.stop_requested()) {
				std::unique_lock lock(gate);
				wake.wait(lock, a_stop, [] { return playing.load(); });
				lock.unlock();
				if (a_stop.stop_requested()) {
					return;
				}
				if (!queued.exchange(true)) {
					const auto gen = epoch.load();
					SKSE::GetTaskInterface()->AddTask([gen] {
						if (playing && epoch == gen) {
							Tick();
						}
						queued = false;
					});
				}
				std::this_thread::sleep_for(8ms);
			}
		});
	}

	void OnPreLoadGame()
	{
		++epoch;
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

	bool Running() { return playing.load(); }

	bool Supported() { return !bank.empty(); }
}
