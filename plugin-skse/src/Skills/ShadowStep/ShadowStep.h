#pragma once

// Shadow Step (rank D, dagger, Agility Matters tree). A blink to a safe spot
// behind the aimed or locked humanoid; a Backstab requested during the step
// fires on arrival. The body pose is an OAR replacement gated on a global of
// the skills plugin; without OAR the step runs with its effects only (D1211).
namespace AoT::ShadowStep
{
	void OnPostPostLoad();
	void OnDataLoaded();
	void OnPreLoadGame();
	void OnPostLoadGame();

	void Request();
	void Stop();
	bool Running();
	// False without the global of the skills plugin.
	bool Supported();
}
