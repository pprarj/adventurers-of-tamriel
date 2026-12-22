#pragma once

// Backstab (rank E, dagger, Agility Matters tree). A strike from behind with a
// native full-body pose; no OAR (D1199).
namespace AoT::Backstab
{
	void OnPostPostLoad();
	void OnDataLoaded();
	void OnPreLoadGame();
	void OnPostLoadGame();

	// Game thread only. Checks, charges and starts; a refusal sends a notice.
	void Request();
	void Stop();
	bool Running();
	bool Supported();
}
