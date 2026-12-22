#pragma once

// The first opening of the card in a boot (D1911-D1914).
//
// The card clips (Animations\AoTCard\*.hkx in the first person project) are
// loaded by the game's animation file manager when a clip generator first
// activates. That manager has one load slot and a pending list: after a game
// is loaded, the graphs of every actor in the area ask for their clips at
// once, and a clip asked for in that backlog waits its turn (measured in
// f22e49: the entry clip of the first opening started 10.9-17.8 s after
// AoTCardOpen; from the second opening on, 41 ms).
//
// After a game is loaded (or a new game starts), once the player's first
// person graph exists, the card clips are put in the manager's queue by their
// binding index, through a stand-in clip generator that carries only that
// index (the way Open Animation Replacer preloads its replacements). Nothing
// is played and nothing is shown; the clips are never unloaded. A watch then
// writes to the log when the entry clip is seen loaded, and the size of the
// manager's queue, so a run says what was preloaded, when and how long it took.
//
// The clips are then moved to the end of the queue the game serves next
// (D1921): after a load the queue holds thousands of other requests, and a
// clip asked for at its far end waited for all of them (measured in f22u).

namespace AoT::CardPreload
{
	// kPostLoadGame / kNewGame: start a preload for this game.
	void OnGameLoaded();

	// kPreLoadGame: a pending preload of the previous game stops.
	void Cancel();

	// Main thread: whether the entry clip is loaded and, if not, its place in
	// the game's queue (D1921), for the lines of the card graph.
	std::string Describe();
}
