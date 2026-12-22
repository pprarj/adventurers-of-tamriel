#pragma once

// The graph watch of the adventurer card (D1830-D1832).
//
// The card in the hand is driven by animation events of the player's
// behavior graphs (the aotc patch): AoTCardOpen, AoTCardFlip, AoTCardReturn
// in, clip triggers AoTCardReady, AoTCardBack, AoTCardFront out. Papyrus
// receives the triggers through OnAnimationEvent, behind the VM queue, so its
// timings mix the graph and the VM. While Papyrus arms the watch, a sink on
// every graph of the player writes each AoTCard* and AnimObj* event to the DLL
// log with the time it reached the graph, in ms since the watch was armed.
// Papyrus writes marks on the same clock (the moment it sent an event, the
// moment its OnAnimationEvent ran), and the turn events go through
// CardGraphSend, which logs what the graph answered.

namespace AoT::CardGraph
{
	// A loaded game starts with the watch off.
	void Reset();

	bool RegisterPapyrus(RE::BSScript::IVirtualMachine* a_vm);
}
