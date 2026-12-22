#pragma once

#include <RE/B/BipedAnim.h>
#include <RE/M/MagicCaster.h>

// The cast does not ask for free hands: whatever the player holds stays
// equipped, and its visual is hidden while the pose plays and shown again at
// the end, with the equipment in the same state.
namespace AoT::ElementalConvergence::Hands
{
	// No spell is being charged or cast from either hand or a power.
	inline bool SpellIdle(RE::PlayerCharacter* a_player)
	{
		using Source = RE::MagicSystem::CastingSource;
		using State = RE::MagicCaster::State;
		for (const auto source : { Source::kLeftHand, Source::kRightHand, Source::kOther }) {
			const auto* caster = a_player->GetMagicCaster(source);
			if (caster && caster->state.get() != State::kNone && caster->state.get() != State::kReady) {
				return false;
			}
		}
		return true;
	}

	// Not in the middle of drawing or sheathing.
	inline bool Stable(RE::PlayerCharacter* a_player)
	{
		const auto state = a_player->AsActorState()->GetWeaponState();
		return state == RE::WEAPON_STATE::kSheathed || state == RE::WEAPON_STATE::kDrawn;
	}

	class Visuals
	{
	public:
		void Hide(RE::PlayerCharacter* a_player)
		{
			initial = a_player->AsActorState()->GetWeaponState();
			equipped = { a_player->GetEquippedObject(true), a_player->GetEquippedObject(false) };
			if (initial != RE::WEAPON_STATE::kDrawn) {
				return;
			}
			using Source = RE::MagicSystem::CastingSource;
			constexpr std::array sources{ Source::kLeftHand, Source::kRightHand };
			constexpr std::array magicNodes{ "NPC L MagicNode [LMag]", "NPC R MagicNode [RMag]" };
			for (std::size_t i = 0; i < sources.size(); ++i) {
				if (equipped[i] && equipped[i]->As<RE::MagicItem>()) {
					if (auto* caster = a_player->GetMagicCaster(sources[i])) {
						Cull(caster->GetMagicNode());
					}
					for (const bool first : { false, true }) {
						if (auto* root = a_player->Get3D(first)) {
							Cull(root->GetObjectByName(RE::BSFixedString(magicNodes[i])));
						}
					}
				}
			}
			for (const bool first : { false, true }) {
				auto* root = a_player->Get3D(first);
				const auto& biped = a_player->GetBiped(first);
				if (biped && root) {
					using Slot = RE::BIPED_OBJECTS;
					for (auto slot = Slot::kOneHandSword; slot < Slot::kQuiver;
						 slot = static_cast<Slot::BIPED_OBJECT>(slot + 1)) {
						HidePart(biped->objects[slot]);
					}
					if (const auto* shield = biped->GetShieldObject()) {
						HidePart(*shield);
					}
					// Weapon nodes are children of the hand and can also hold
					// models moved there by a replacer.
					Cull(root->GetObjectByName(RE::BSFixedString("Weapon")));
					Cull(root->GetObjectByName(RE::BSFixedString("WeaponLeft")));
				}
			}
			SKSE::log::info("ElementalConvergence | hid {} hand visuals for the pose", hidden.size());
		}

		// The equipment and the weapon state are still those of the start.
		bool Matches(RE::PlayerCharacter* a_player) const
		{
			return a_player->AsActorState()->GetWeaponState() == initial &&
			       a_player->GetEquippedObject(true) == equipped[0] && a_player->GetEquippedObject(false) == equipped[1];
		}

		void Release()
		{
			for (auto& node : hidden) {
				node->SetAppCulled(false);
			}
			hidden.clear();
		}

	private:
		void HidePart(const RE::BIPOBJECT& a_part)
		{
			if (a_part.item && (a_part.item == equipped[0] || a_part.item == equipped[1])) {
				Cull(a_part.partClone.get());
			}
		}

		void Cull(RE::NiAVObject* a_node)
		{
			if (a_node && !a_node->GetAppCulled()) {
				hidden.emplace_back(a_node);
				a_node->SetAppCulled(true);
			}
		}

		RE::WEAPON_STATE initial{};
		std::array<RE::TESForm*, 2> equipped{};
		std::vector<RE::NiPointer<RE::NiAVObject>> hidden;
	};
}
