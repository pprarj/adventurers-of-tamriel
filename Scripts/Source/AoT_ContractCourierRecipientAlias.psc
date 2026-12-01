Scriptname AoT_ContractCourierRecipientAlias extends ReferenceAlias
{Fase 18 etapa 21 (D423): the recipient of a courier contract (alias 6). Its death retires the offer or expires the
contract.}

Event OnDeath(Actor akKiller)
	AoT_ContractCourier c = GetOwningQuest() as AoT_ContractCourier
	If c
		c.RecipientLost("died, killer " + akKiller)
	EndIf
EndEvent
