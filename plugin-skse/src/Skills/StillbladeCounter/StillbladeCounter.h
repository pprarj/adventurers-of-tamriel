#pragma once

// Stillblade Counter (rank C, katana, Strength Matters tree). Opens a field of
// ten seconds around the player in third person; the first hostile to come in
// reach is answered with one draw cut (D1215).
namespace AoT::StillbladeCounter
{
	void OnPostPostLoad();
	void OnDataLoaded();
	void OnPreLoadGame();
	void OnPostLoadGame();

	void Request();
	void Stop();
	bool Running();
	// False when the embedded pose bank is missing or the wrong size.
	bool Supported();
}
