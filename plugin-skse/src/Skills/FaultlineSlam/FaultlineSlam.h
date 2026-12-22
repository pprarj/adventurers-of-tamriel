#pragma once

// Faultline Slam (rank B, two-handed weapon, Strength Matters tree). The blade
// rises from face height, comes down on the ground in front of the player and
// hits every target around the point of contact (D1232). Third person only.
namespace AoT::FaultlineSlam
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
