#pragma once

// Crosscut Flurry (rank D, two one-handed swords, Strength Matters tree). Four
// alternating stabs and a closing cross, played by the shared pose engine
// (src/Skills/Pose) in either view.
namespace AoT::CrosscutFlurry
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
