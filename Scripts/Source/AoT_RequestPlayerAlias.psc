Scriptname AoT_RequestPlayerAlias extends ReferenceAlias
{Fase 18 etapa 8a (D273): the player (alias 6 of a request). In a rescue each location change checks the way out again
(as AoT_ContractRescuePlayerAlias). Fase 18 etapa 8b (D276): in a trap, entering the place springs the ambush.
Fase 18 etapa 8a1 (D295): the offer is made in the hall, which has no location, so leaving it is a cell load: while the
offer stands this alias listens to cell loads (registered by AoT_RequestGiver.Place) and the player out of the hall
retires the offer.
Fase 18 etapa 8a conserto 2 (D229, D230): the event is the close of the Loading Menu (Listen, registered by
AoT_RequestGiver.Place and Assign), and a game load asks the same. A cell that comes back from the cell buffer sends no
cell load, and an exterior sends one per cell of the grid; every exit of an interior has one loading screen. One ask at
a time: the check and the claim of _asking have no call between them, so a second thread skips, and once the offer has
left the stage is 110 and the next ask only stops listening.
Fase 18 etapa 8a conserto 6 (D308): a game load forces the giver into alias 8 again (AoT_RequestGiver.Rehold) before
the ask.
Fase 18 etapa 8a conserto 7 (D380): after the ask, a game load puts the giver back on its point while the request runs,
offered or accepted (AoT_RequestGiver.ReposeAfterLoad).}

Bool _asking = False

Function Listen()
	{D229: called when the offer is made. A claim left by a thread that never came back is cleared here.}
	_asking = False
	RegisterForMenu("Loading Menu")
EndFunction

Event OnLocationChange(Location akOldLoc, Location akNewLoc)
	AoT_RequestRescue r = GetOwningQuest() as AoT_RequestRescue
	If r
		r.CheckOut("player moved")
		Return
	EndIf
	AoT_RequestTrap t = GetOwningQuest() as AoT_RequestTrap
	If t
		t.PlayerMoved(akNewLoc)
	EndIf
EndEvent

Event OnMenuClose(String asMenuName)
	If asMenuName == "Loading Menu"
		Ask("loading")
	EndIf
EndEvent

Event OnPlayerLoadGame()
	{D229: menu registrations do not survive a load. An offer that stands listens again and asks once.}
	AoT_Contract q = GetOwningQuest() as AoT_Contract
	If !q || !q.IsRunning()
		Return
	EndIf
	If q.GetStage() >= 10 && q.GetStage() < 20
		AoT_RequestGiver.Rehold(q)
		RegisterForMenu("Loading Menu")
		Ask("load")
	EndIf
	; D380: the ask may have retired the offer; Repose reads the request again
	If q.IsRunning() && q.GetStage() >= 10 && q.GetStage() < 100
		AoT_RequestGiver.ReposeAfterLoad(q)
	EndIf
EndEvent

Function Ask(String asWhy)
	If _asking
		Return
	EndIf
	_asking = True
	AoT_RequestGiver.PlayerCellLoaded(GetOwningQuest() as AoT_Contract, self)
	_asking = False
EndFunction
