Scriptname AoT_ContractRecoveryChestAlias extends ReferenceAlias
{Fase 18 etapa 6 (D255): the chest of an item recovery (alias 2). When the chest loads or resets, the contract checks
that the item is still in it and places it again if the reset took it.}

Event OnLoad()
	AoT_ContractRecovery c = GetOwningQuest() as AoT_ContractRecovery
	If c
		c.EnsureItem("load")
	EndIf
EndEvent

Event OnReset()
	AoT_ContractRecovery c = GetOwningQuest() as AoT_ContractRecovery
	If c
		c.EnsureItem("reset")
	EndIf
EndEvent
