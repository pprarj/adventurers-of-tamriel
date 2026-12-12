Scriptname AoT_MQ20Alias extends ReferenceAlias
{Fase 19 etapa M6 (D813): every alias of AoT_MQ20. The player's change of location, the marker's cell attach and load,
Svala's load and death, the seal's move into a container go to the quest, which reads the alias.}

Event OnLocationChange(Location akOldLoc, Location akNewLoc)
	AoT_MQ20 q = GetOwningQuest() as AoT_MQ20
	If q && q.GetAlias(0) == Self
		q.PlayerMoved(akNewLoc)
	EndIf
EndEvent

Event OnCellAttach()
	AoT_MQ20 q = GetOwningQuest() as AoT_MQ20
	If q && q.GetAlias(8) == Self
		q.MarkerAttached("cellattach")
	EndIf
EndEvent

Event OnLoad()
	AoT_MQ20 q = GetOwningQuest() as AoT_MQ20
	If !q
		Return
	EndIf
	If q.GetAlias(8) == Self
		q.MarkerAttached("load3d")
	ElseIf q.GetAlias(2) == Self
		q.SvalaLoaded()
	EndIf
EndEvent

Event OnDeath(Actor akKiller)
	AoT_MQ20 q = GetOwningQuest() as AoT_MQ20
	If q && q.GetAlias(2) == Self
		q.SvalaDied()
	EndIf
EndEvent

Event OnContainerChanged(ObjectReference akNewContainer, ObjectReference akOldContainer)
	AoT_MQ20 q = GetOwningQuest() as AoT_MQ20
	If q && q.GetAlias(6) == Self
		q.SealMoved(akNewContainer)
	EndIf
EndEvent
