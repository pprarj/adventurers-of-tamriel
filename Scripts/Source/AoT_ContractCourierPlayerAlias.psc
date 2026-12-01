Scriptname AoT_ContractCourierPlayerAlias extends ReferenceAlias
{Fase 18 etapa 21 (D423): the player (alias 8 of a courier contract). On each load the recipient is read again, so a
recipient disabled or killed while no event reached the alias does not leave the contract stuck.}

Event OnPlayerLoadGame()
	AoT_ContractCourier c = GetOwningQuest() as AoT_ContractCourier
	If c
		c.CheckRecipient("load")
	EndIf
EndEvent
