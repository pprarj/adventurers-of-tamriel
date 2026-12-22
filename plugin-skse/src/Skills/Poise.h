#pragma once

#include "Skills/Skills.h"

// D1863: a guild fighting skill in motion cannot be staggered by an incoming
// hit. The plugin holds one perk (Mod Incoming Stagger x 0, no conditions); the
// DLL gives it to the player while a fighting sequence runs and takes it back
// when the last one ends. Every call runs on the game thread.
namespace AoT::Skills::Poise
{
	inline constexpr RE::FormID kPerk = 0x850;

	inline std::uint32_t& Holders()
	{
		static std::uint32_t holders{};
		return holders;
	}

	inline RE::BGSPerk* Perk()
	{
		auto* data = RE::TESDataHandler::GetSingleton();
		return data ? data->LookupForm<RE::BGSPerk>(kPerk, kPlugin) : nullptr;
	}

	inline void Hold(Id a_id)
	{
		auto& holders = Holders();
		const auto bit = 1u << static_cast<std::uint32_t>(a_id);
		const bool first = holders == 0;
		holders |= bit;
		auto* player = RE::PlayerCharacter::GetSingleton();
		auto* perk = Perk();
		if (first && player && perk && !player->HasPerk(perk)) {
			player->AddPerk(perk);
		}
		SKSE::log::info("Poise | hold skill={} perk={}", static_cast<int>(a_id), perk != nullptr);
	}

	inline void Release(Id a_id)
	{
		auto& holders = Holders();
		const auto bit = 1u << static_cast<std::uint32_t>(a_id);
		if (!(holders & bit)) {
			return;
		}
		holders &= ~bit;
		auto* player = RE::PlayerCharacter::GetSingleton();
		auto* perk = Perk();
		if (holders == 0 && player && perk && player->HasPerk(perk)) {
			player->RemovePerk(perk);
		}
		SKSE::log::info("Poise | release skill={}", static_cast<int>(a_id));
	}

	// A save written while a skill ran keeps the perk; a load clears it.
	inline void Clear()
	{
		Holders() = 0;
		auto* player = RE::PlayerCharacter::GetSingleton();
		auto* perk = Perk();
		if (player && perk && player->HasPerk(perk)) {
			player->RemovePerk(perk);
			SKSE::log::info("Poise | cleared on load");
		}
	}
}
