#pragma once

// Arcane Lift (rank A, magic, Intelligence Matters tree, D1236). The caster
// rises into a held pose, may glide sideways, and throws an orb that breaks on
// contact and bursts on the ground below it: one magic hit per target in the
// area.
namespace AoT::ArcaneLift
{
	void OnPostPostLoad();
	void OnDataLoaded();
	void OnPreLoadGame();
	void OnPostLoadGame();

	void Request();
	void Stop();
	bool Running();
	// False when the embedded pose bank is missing or the wrong size, or when
	// the effect files did not load.
	bool Supported();
}
