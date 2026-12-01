Scriptname AoT_ContractReturnPlayerAlias extends AoT_ContractRescuePlayerAlias
{Fase 18 etapa 7b (D267): the player (alias 6) of the rescue that goes back alone. Each location change looks for the
person at the hall door (the rescue's event); each game load sets her linked ref again and looks once more.}

Event OnPlayerLoadGame()
	AoT_ContractReturn c = GetOwningQuest() as AoT_ContractReturn
	If c
		c.Reapply("game load")
		c.CheckOut("game load")
	EndIf
EndEvent
