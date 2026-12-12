Scriptname AoT_MQ50Alias extends ReferenceAlias
{Fase 19 etapa M9 (D931): aliases 0, 1, 4, 5, 6 and 17 of AoT_MQ50. The player's change of location, Cassius's load,
the deaths of the Hushed of the chamber and the activation of the First Stone go to the quest, which reads the alias.
Etapa M10: also aliases 2 (Oddvar's unload, V36) and 21 to 23 (the activation of the resonators).}

Event OnLocationChange(Location akOldLoc, Location akNewLoc)
	AoT_MQ50 q = GetOwningQuest() as AoT_MQ50
	If q && q.GetAlias(0) == Self
		q.PlayerMoved(akNewLoc)
	EndIf
EndEvent

Event OnLoad()
	AoT_MQ50 q = GetOwningQuest() as AoT_MQ50
	If q && q.GetAlias(1) == Self
		q.CassiusLoaded()
	EndIf
EndEvent

Event OnDeath(Actor akKiller)
	AoT_MQ50 q = GetOwningQuest() as AoT_MQ50
	If q && (q.GetAlias(4) == Self || q.GetAlias(5) == Self || q.GetAlias(6) == Self)
		q.HushedDied()
	EndIf
EndEvent

Event OnActivate(ObjectReference akActionRef)
	AoT_MQ50 q = GetOwningQuest() as AoT_MQ50
	If !q
		Return
	EndIf
	If q.GetAlias(17) == Self
		q.StoneActivated(akActionRef)
	ElseIf q.GetAlias(21) == Self
		q.ResonatorActivated(akActionRef, 1)
	ElseIf q.GetAlias(22) == Self
		q.ResonatorActivated(akActionRef, 2)
	ElseIf q.GetAlias(23) == Self
		q.ResonatorActivated(akActionRef, 3)
	EndIf
EndEvent

Event OnUnload()
	AoT_MQ50 q = GetOwningQuest() as AoT_MQ50
	If q && q.GetAlias(2) == Self
		q.OddvarUnloaded()
	EndIf
EndEvent
