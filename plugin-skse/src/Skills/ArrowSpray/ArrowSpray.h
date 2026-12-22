#pragma once

// Arrow Spray (rank E, bow or crossbow, Agility Matters tree). Three salvos of
// five arrows; the body animation is an OAR replacement gated on a global of
// the skills plugin (D1200).
namespace AoT::ArrowSpray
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
