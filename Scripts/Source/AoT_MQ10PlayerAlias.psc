Scriptname AoT_MQ10PlayerAlias extends ReferenceAlias
{Fase 19 etapa M5 (D804): alias 0 of AoT_MQ10. Each change of location goes to the quest, which waits for Kagrenzel.}

Event OnLocationChange(Location akOldLoc, Location akNewLoc)
	AoT_MQ10 q = GetOwningQuest() as AoT_MQ10
	If q
		q.PlayerMoved(akNewLoc)
	EndIf
EndEvent

Event OnPlayerLoadGame()
	AoT_MQ10 q = GetOwningQuest() as AoT_MQ10
	If q
		q.Loaded()
	EndIf
EndEvent
