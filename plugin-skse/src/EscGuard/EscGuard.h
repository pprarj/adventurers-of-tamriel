#pragma once

// The Esc guard of the guild panels (D1818-D1820).
//
// While a panel of the guild is open (the adventurer card, the portrait page,
// the guild page), Esc must close the panel and must not open the game's
// System/Journal menu. Papyrus arms one bit per panel; while any bit is armed
// and no game menu is open, an input sink placed first in the input chain
// stops the keyboard Esc before MenuControls sees it, and sends the ModEvent
// "AoT_EscGuard" so Papyrus closes the panel. With every bit clear the guard
// does nothing and Esc stays the game's.

namespace AoT::EscGuard
{
	// Bits, one per panel. Same numbers on the Papyrus side.
	inline constexpr std::int32_t kCard = 1;
	inline constexpr std::int32_t kPortrait = 2;
	inline constexpr std::int32_t kGuildPage = 4;

	// Places the sink first in the input chain. Call once the input manager
	// exists (kInputLoaded or kDataLoaded); a second call does nothing.
	void Install();

	// Clears every bit: a loaded game has no panel open.
	void Reset();

	bool RegisterPapyrus(RE::BSScript::IVirtualMachine* a_vm);
}
