Scriptname AoT_ContractRescuePlayerAlias extends ReferenceAlias
{Fase 18 etapa 7a (D263): the player (alias 6 of the rescue). Each location change of the player checks the way out
again, so a person who left the place before the player counts once the player is out and near her.}

Event OnLocationChange(Location akOldLoc, Location akNewLoc)
	AoT_ContractRescue c = GetOwningQuest() as AoT_ContractRescue
	If c
		c.CheckOut("player moved")
	EndIf
EndEvent
