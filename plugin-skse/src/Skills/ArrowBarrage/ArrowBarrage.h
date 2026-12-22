#pragma once

// Arrow Barrage (rank A, bow only, Agility Matters tree). The archer stands,
// raises the bow and looses with ten spectral copies; 33 real arrows rise and
// fall on the locked, aimed or forward target (D1234). The body animation is an
// OAR replacement gated on a global of the skills plugin (D1235).
namespace AoT::ArrowBarrage
{
	void OnPostPostLoad();
	void OnDataLoaded();
	void OnPreLoadGame();
	void OnPostLoadGame();

	void Request();
	void Stop();
	bool Running();
	// False without Open Animation Replacer: the vendor does not sell the book.
	bool Supported();
}
