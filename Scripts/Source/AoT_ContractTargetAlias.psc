Scriptname AoT_ContractTargetAlias extends ReferenceAlias
{The Boss of the contract (alias 2): its death closes the contract by function call (D012).}

Event OnDeath(Actor akKiller)
	Quest q = GetOwningQuest()
	If !q || q.GetStage() < 20 || q.IsStageDone(100)
		Return
	EndIf
	AoT_Contract c = q as AoT_Contract
	If c
		Debug.Trace("[AoT] Boss died on " + q)
		AoT_Crystals.GiveLarge(c, GetActorReference(), "boss")
		; Fase 19 etapa 13 (D582): the way out of the rivals (E3) hears the death, before the contract is done
		Int h = ModEvent.Create("AoT_BossDied")
		If h
			ModEvent.PushForm(h, q)
			ModEvent.Send(h)
		EndIf
		c.TryComplete()
	EndIf
EndEvent