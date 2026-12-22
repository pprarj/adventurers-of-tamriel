#pragma once

// The lateral glide while the pose is held (D1236). It owns the movement
// handler for the length of the pose and steps the player itself with the
// strafe keys or the left stick; True Directional Movement, when installed,
// is asked to stand aside.
#include <Windows.h>

#include "Skills/ArcaneLift/GlideStep.h"
#include "Skills/ArcaneLift/LiftContact.h"
#include "Skills/ArcaneLift/SlideCurve.h"
#include "TrueDirectionalMovement/TrueDirectionalMovementAPI.h"

#include <RE/A/AutoMoveHandler.h>
#include <RE/B/BSWin32KeyboardDevice.h>
#include <RE/M/MovementHandler.h>
#include <RE/T/ThumbstickEvent.h>

namespace AoT::ArcaneLift
{
	class Slide
	{
		TDM_API::IVTDM1* tdm{};
		bool ownedTDM{}, ownedMove{}, ownedAuto{}, resumeAuto{};
		std::uint32_t left{}, right{};
		float tilt{}, last{}, axis{};
		int logged{};
		Glide::Support<RE::NiPoint3> support{};
		unsigned supportedTicks{};
		std::array<unsigned, 5> outcomes{};
		RE::NiPoint3 start{};
		std::atomic<float> pad{};
		std::atomic<ULONGLONG> padAt{};

	public:
		void Init()
		{
			if (GetModuleHandleW(L"TrueDirectionalMovement.dll")) {
				tdm = static_cast<TDM_API::IVTDM1*>(TDM_API::RequestPluginAPI(TDM_API::InterfaceVersion::V1));
			}
		}

		void Stick(const RE::ThumbstickEvent* e)
		{
			if (e && e->IsLeft()) {
				pad.store(e->xValue);
				padAt.store(GetTickCount64());
			}
		}

		bool StillSupported(RE::PlayerCharacter* player, float seconds, float scale)
		{
			if (!ownedMove || !support.valid(seconds, player->GetPosition(), scale,
								  [player](auto a, auto b) { return LiftContact::Ray(player, a, b); })) {
				return false;
			}
			if (++supportedTicks == 1) {
				SKSE::log::info("ArcaneLift | midair with floor after glide f={:.1f} age={:.3f}", seconds * 60.f, seconds - support.movedAt);
			}
			return true;
		}

		bool Begin(RE::ControlMap* map)
		{
			support = {};
			supportedTicks = 0;
			auto* pc = RE::PlayerControls::GetSingleton();
			auto* names = RE::UserEvents::GetSingleton();
			if (!pc || !names || !pc->movementHandler || !pc->movementHandler->IsInputEventHandlingEnabled()) {
				return false;
			}
			start = RE::PlayerCharacter::GetSingleton()->GetPosition();
			left = map->GetMappedKey(names->strafeLeft.c_str(), RE::INPUT_DEVICE::kKeyboard);
			right = map->GetMappedKey(names->strafeRight.c_str(), RE::INPUT_DEVICE::kKeyboard);
			if (tdm && tdm->GetTDMThreadId() == GetCurrentThreadId()) {
				ownedTDM = tdm->RequestDisableDirectionalMovement(SKSE::GetPluginHandle()) == TDM_API::APIResult::OK;
			}
			// Own lateral input for the duration of the pose, with no native walk vector.
			pc->movementHandler->SetInputEventHandlingEnabled(false);
			ownedMove = true;
			resumeAuto = pc->data.autoMove;
			if (pc->autoMoveHandler && pc->autoMoveHandler->IsInputEventHandlingEnabled()) {
				ownedAuto = true;
				pc->autoMoveHandler->SetInputEventHandlingEnabled(false);
			}
			pc->data.autoMove = false;
			tilt = last = axis = 0.f;
			logged = 0;
			outcomes.fill(0);
			SKSE::log::info("ArcaneLift | glide ready L={} R={} TDM={}", left, right, ownedTDM);
			return true;
		}

		float Update(RE::PlayerCharacter* player, float seconds, float scale)
		{
			auto* pc = RE::PlayerControls::GetSingleton();
			if (!ownedMove || !pc) {
				return 0.f;
			}
			auto* mgr = RE::BSInputDeviceManager::GetSingleton();
			auto* kb = mgr ? mgr->GetKeyboard() : nullptr;
			auto* map = RE::ControlMap::GetSingleton();
			const auto down = [kb](std::uint32_t code) { return kb && code < 256 && (kb->GetRuntimeData().curState[code] & 0x80) != 0; };
			const float frame = seconds * 60.f;
			const float stick = (GetTickCount64() - padAt.load() < 180 && mgr && mgr->IsGamepadEnabled()) ? pad.load() : 0.f;
			axis = (map && map->IsMovementControlsEnabled() && !pc->blockPlayerInput) ?
			           SlideCurve::command(frame, down(left), down(right), stick) :
			           0.f;
			const float dt = seconds - last;
			last = seconds;
			pc->data.autoMove = false;
			pc->data.moveInputVec = {};
			pc->data.prevMoveVec = {};
			const auto result = Glide::step(
				player->GetPosition(), player->GetAngleZ(), scale, axis, dt,
				[player](auto p, auto q) { return LiftContact::Ray(player, p, q); },
				[this, player, seconds](auto p) {
					player->SetPosition(p, true);
					support.record(seconds, p);
				});
			++outcomes[static_cast<unsigned>(result)];
			tilt = SlideCurve::lean(tilt, result == Glide::Result::moved ? axis : 0.f, frame, dt);
			const int dir = (axis > 0.f) - (axis < 0.f);
			if (logged != dir) {
				logged = dir;
				const auto delta = player->GetPosition() - start;
				SKSE::log::info("ArcaneLift | strafe={} f={:.1f} delta=({:.1f},{:.1f})", dir, frame, delta.x, delta.y);
			}
			return tilt;
		}

		void End()
		{
			if (auto* pc = RE::PlayerControls::GetSingleton(); pc && ownedMove) {
				pc->data.moveInputVec = {};
				pc->data.prevMoveVec = {};
				pc->data.autoMove = resumeAuto;
				if (pc->movementHandler) {
					pc->movementHandler->SetInputEventHandlingEnabled(true);
				}
				if (ownedAuto && pc->autoMoveHandler) {
					pc->autoMoveHandler->SetInputEventHandlingEnabled(true);
				}
			}
			if (ownedMove) {
				if (auto* player = RE::PlayerCharacter::GetSingleton()) {
					const auto d = player->GetPosition() - start;
					SKSE::log::info("ArcaneLift | glide final delta=({:.1f},{:.1f}) steps={} floor={} edge={} wall={} supportedTicks={}",
						d.x, d.y, outcomes[1], outcomes[2], outcomes[3], outcomes[4], supportedTicks);
				}
			}
			if (ownedTDM && tdm) {
				tdm->ReleaseDisableDirectionalMovement(SKSE::GetPluginHandle());
			}
			support = {};
			ownedTDM = ownedAuto = ownedMove = false;
			tilt = axis = 0.f;
		}
	};
}
