#pragma once

// Stormfire Lunge (rank C, one-handed sword, Strength Matters tree). A lunge
// along the authored path; a hit turns into a fire spin around the player.
// The range reads the Strength Matters STR when that mod is installed (D1213).
// The same module runs the Thunder Lunge, the lunge alone (D1677).
#include "Skills/Skills.h"

namespace AoT::StormfireLunge
{
	void OnPostPostLoad();
	void OnDataLoaded();
	void OnPreLoadGame();
	void OnPostLoadGame();

	// a_id: Skills::Id::StormfireLunge (lunge and spin) or ThunderLunge (lunge only).
	void Request(Skills::Id a_id);
	void Stop(Skills::Id a_id);
	bool Running(Skills::Id a_id);
	// False when an embedded pose bank is missing or the wrong size.
	bool Supported();
}
