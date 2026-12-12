Scriptname AoT_ContractCourierPlayerAlias extends ReferenceAlias
{Fase 18 etapa 21 (D423): the player (alias 8 of a courier contract). On each load the recipient is read again, so a
recipient disabled or killed while no event reached the alias does not leave the contract stuck. Fase 19 etapa 18
(D743): the donor of the fetch is read again too.}

Event OnPlayerLoadGame()
	AoT_ContractCourier c = GetOwningQuest() as AoT_ContractCourier
	If c
		c.CheckDonor("load")
		c.CheckRecipient("load")
	EndIf
EndEvent
