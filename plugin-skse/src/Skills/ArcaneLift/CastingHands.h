#pragma once

// Hides what the hands hold while the pose runs, and restores it on every
// exit. Arcane Lift needs no particular hands: any weapon or spell, drawn or
// sheathed, is accepted as long as it is not being drawn or sheathed.
// A copy for this skill only (D1236); other skills keep their own.
#include <RE/B/BipedAnim.h>
#include <RE/M/MagicCaster.h>
#include <array>
#include <vector>

namespace AoT::ArcaneLift
{
	class CastingHands
	{
	public:
		static bool SpellIdle(RE::PlayerCharacter* player)
		{
			using Source = RE::MagicSystem::CastingSource;
			using State = RE::MagicCaster::State;
			for (const auto source : { Source::kLeftHand, Source::kRightHand, Source::kOther }) {
				const auto* caster = player->GetMagicCaster(source);
				if (caster && caster->state.get() != State::kNone && caster->state.get() != State::kReady) {
					return false;
				}
			}
			return true;
		}

		static bool Stable(RE::PlayerCharacter* player)
		{
			const auto state = player->AsActorState()->GetWeaponState();
			return state == RE::WEAPON_STATE::kSheathed || state == RE::WEAPON_STATE::kDrawn;
		}

		void Hide(RE::PlayerCharacter* player)
		{
			initial = player->AsActorState()->GetWeaponState();
			equipped = { player->GetEquippedObject(true), player->GetEquippedObject(false) };
			if (initial != RE::WEAPON_STATE::kDrawn) {
				return;
			}
			using Source = RE::MagicSystem::CastingSource;
			constexpr std::array sources{ Source::kLeftHand, Source::kRightHand };
			constexpr std::array magicNodes{ "NPC L MagicNode [LMag]", "NPC R MagicNode [RMag]" };
			for (std::size_t i = 0; i < sources.size(); ++i) {
				if (equipped[i] && equipped[i]->As<RE::MagicItem>()) {
					if (auto* caster = player->GetMagicCaster(sources[i])) {
						Cull(caster->GetMagicNode());
					}
					for (const bool first : { false, true }) {
						if (auto* root = player->Get3D(first)) {
							Cull(root->GetObjectByName(RE::BSFixedString(magicNodes[i])));
						}
					}
				}
			}
			for (const bool first : { false, true }) {
				auto* root = player->Get3D(first);
				const auto& biped = player->GetBiped(first);
				if (biped && root) {
					using Slot = RE::BIPED_OBJECTS;
					for (auto slot = Slot::kOneHandSword; slot < Slot::kQuiver;
						slot = static_cast<Slot::BIPED_OBJECT>(slot + 1)) {
						HidePart(biped->objects[slot]);
					}
					if (const auto* shield = biped->GetShieldObject()) {
						HidePart(*shield);
					}
					// Weapon nodes are children of the hand and can also hold models moved by a replacer.
					Cull(root->GetObjectByName(RE::BSFixedString("Weapon")));
					Cull(root->GetObjectByName(RE::BSFixedString("WeaponLeft")));
				}
			}
			SKSE::log::info("ArcaneLift | hid {} ready-hand visuals", hidden.size());
		}

		bool Matches(RE::PlayerCharacter* player) const
		{
			return player->AsActorState()->GetWeaponState() == initial &&
			       player->GetEquippedObject(true) == equipped[0] && player->GetEquippedObject(false) == equipped[1];
		}

		void Release()
		{
			for (auto& node : hidden) {
				node->SetAppCulled(false);
			}
			hidden.clear();
		}

	private:
		void HidePart(const RE::BIPOBJECT& part)
		{
			if (part.item && (part.item == equipped[0] || part.item == equipped[1])) {
				Cull(part.partClone.get());
			}
		}

		void Cull(RE::NiAVObject* node)
		{
			if (node && !node->GetAppCulled()) {
				hidden.emplace_back(node);
				node->SetAppCulled(true);
			}
		}

		RE::WEAPON_STATE initial{};
		std::array<RE::TESForm*, 2> equipped{};
		std::vector<RE::NiPointer<RE::NiAVObject>> hidden;
	};
}
