Scriptname AoT_RequestGiverAlias extends ReferenceAlias
{Fase 18 etapa 8a (D271, D273): the giver (alias 8 of a request), an NPC of the loaded area chosen by the conditions of
the alias. Its death retires an offer not yet accepted, or sends the report to the attendant (in a trap, Fase 18 etapa
8b, only the offer).
Fase 18 etapa 8a conserto 5 (D307): each time the giver loads, it goes back on its point (AoT_RequestGiver.Repose).}

Event OnLoad()
	AoT_RequestGiver.Repose(GetOwningQuest(), GetReference())
EndEvent

Event OnDeath(Actor akKiller)
	AoT_RequestRecovery c = GetOwningQuest() as AoT_RequestRecovery
	If c
		c.GiverDied()
		Return
	EndIf
	AoT_RequestRescue r = GetOwningQuest() as AoT_RequestRescue
	If r
		r.GiverDied()
		Return
	EndIf
	AoT_RequestTrap t = GetOwningQuest() as AoT_RequestTrap
	If t
		t.GiverDied()
	EndIf
EndEvent
