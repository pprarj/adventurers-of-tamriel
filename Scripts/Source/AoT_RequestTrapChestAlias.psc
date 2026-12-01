Scriptname AoT_RequestTrapChestAlias extends ReferenceAlias
{Fase 18 etapa 8b (D276): the chest of the place in a trap request (alias 2), the anchor of the hostile group. Its 3D
loading is the second trigger of the ambush, after the player's location change.}

Event OnLoad()
	AoT_RequestTrap t = GetOwningQuest() as AoT_RequestTrap
	If t
		t.ChestLoaded()
	EndIf
EndEvent
