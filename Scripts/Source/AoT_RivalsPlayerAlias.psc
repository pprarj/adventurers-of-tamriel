Scriptname AoT_RivalsPlayerAlias extends ReferenceAlias
{Fase 19 etapa 13 (D581): the player alias of AoT_RivalsQuest. A location change lets a met group go and places a group
waiting at an entrance; a load registers the events again and checks the same.}

Event OnLocationChange(Location akOldLoc, Location akNewLoc)
	AoT_Rivals r = GetOwningQuest() as AoT_Rivals
	If r
		r.PlayerMoved(akNewLoc)
	EndIf
EndEvent

Event OnPlayerLoadGame()
	AoT_Rivals r = GetOwningQuest() as AoT_Rivals
	If r
		r.NewLoad()
	EndIf
EndEvent
