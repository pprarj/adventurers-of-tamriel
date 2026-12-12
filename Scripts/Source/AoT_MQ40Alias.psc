Scriptname AoT_MQ40Alias extends ReferenceAlias
{Fase 19 etapa M7b (D834): aliases 0, 5, 6, 15 and 20 of AoT_MQ40. The player's change of location, Asvild's and Dagrun's
deaths, the note's move into a container, the marker's cell attach and load go to the quest, which reads the alias.}

Event OnLocationChange(Location akOldLoc, Location akNewLoc)
	AoT_MQ40 q = GetOwningQuest() as AoT_MQ40
	If q && q.GetAlias(0) == Self
		q.PlayerMoved(akNewLoc)
	EndIf
EndEvent

Event OnCellAttach()
	AoT_MQ40 q = GetOwningQuest() as AoT_MQ40
	If q && q.GetAlias(20) == Self
		q.MarkerAttached("cellattach")
	EndIf
EndEvent

Event OnLoad()
	AoT_MQ40 q = GetOwningQuest() as AoT_MQ40
	If q && q.GetAlias(20) == Self
		q.MarkerAttached("load3d")
	EndIf
EndEvent

Event OnDeath(Actor akKiller)
	AoT_MQ40 q = GetOwningQuest() as AoT_MQ40
	If !q
		Return
	EndIf
	If q.GetAlias(5) == Self
		q.AsvildDied()
	ElseIf q.GetAlias(6) == Self
		q.DagrunDied()
	EndIf
EndEvent

Event OnContainerChanged(ObjectReference akNewContainer, ObjectReference akOldContainer)
	AoT_MQ40 q = GetOwningQuest() as AoT_MQ40
	If q && q.GetAlias(15) == Self
		q.NoteMoved(akNewContainer)
	EndIf
EndEvent
