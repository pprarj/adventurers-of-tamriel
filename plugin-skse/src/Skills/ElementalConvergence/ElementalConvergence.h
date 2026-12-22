#pragma once

// Elemental Convergence (rank B, magic, Intelligence Matters tree). The player
// gathers an orb between the hands, holds the pose and throws it at the aim;
// on contact or at full range it bursts in fire, frost and shock around the
// point (D1233).
namespace AoT::ElementalConvergence
{
	void OnPostPostLoad();
	void OnDataLoaded();
	void OnPreLoadGame();
	void OnPostLoadGame();

	void Request();
	void Stop();
	bool Running();
	// False when the embedded pose bank is missing or the wrong size, or when
	// a mesh or sound of the effect is missing.
	bool Supported();
}
