Scriptname AoT_ContractCourierDonorAlias extends ReferenceAlias
{Fase 19 etapa 18 (D743): the donor of a courier contract during the fetch (alias 9). Its death draws again among those
left in the hall, or gives the letter to the player when nobody is left.}

Event OnDeath(Actor akKiller)
	AoT_ContractCourier c = GetOwningQuest() as AoT_ContractCourier
	If c
		c.DonorLost("died, killer " + akKiller)
	EndIf
EndEvent
