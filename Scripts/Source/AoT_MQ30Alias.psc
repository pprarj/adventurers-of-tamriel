Scriptname AoT_MQ30Alias extends ReferenceAlias
{Fase 19 etapa M7 (D824): aliases 2, 8 and 10 of AoT_MQ30. Sevrin's unload and death, the card's move into a container,
the anchor's cell attach and load go to the quest, which reads the alias.}

Event OnUnload()
	AoT_MQ30 q = GetOwningQuest() as AoT_MQ30
	If q && q.GetAlias(2) == Self
		q.SevrinUnloaded()
	EndIf
EndEvent

Event OnDeath(Actor akKiller)
	AoT_MQ30 q = GetOwningQuest() as AoT_MQ30
	If q && q.GetAlias(2) == Self
		q.SevrinDied()
	EndIf
EndEvent

Event OnCellAttach()
	AoT_MQ30 q = GetOwningQuest() as AoT_MQ30
	If q && q.GetAlias(10) == Self
		q.AnchorAttached("cellattach")
	EndIf
EndEvent

Event OnLoad()
	AoT_MQ30 q = GetOwningQuest() as AoT_MQ30
	If q && q.GetAlias(10) == Self
		q.AnchorAttached("load3d")
	EndIf
EndEvent

Event OnContainerChanged(ObjectReference akNewContainer, ObjectReference akOldContainer)
	AoT_MQ30 q = GetOwningQuest() as AoT_MQ30
	If q && q.GetAlias(8) == Self
		q.CardMoved(akNewContainer)
	EndIf
EndEvent
