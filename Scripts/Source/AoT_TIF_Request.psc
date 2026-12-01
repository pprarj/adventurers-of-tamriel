Scriptname AoT_TIF_Request extends TopicInfo Hidden
{Fase 18 etapa 8a (D274): the end fragment of the giver's lines. ActionId 1 accepts the request (TryOpen), 2 pays it
at the giver (Deliver), 3 declines it (Retire, the offer leaves and frees the cap of the dispatcher).}

Int Property ActionId = 0 Auto

;BEGIN FRAGMENT Fragment_0
Function Fragment_0(ObjectReference akSpeakerRef)
	AoT_Contract c = GetOwningQuest() as AoT_Contract
	If !c
		Return
	EndIf
	If ActionId == 1
		c.TryOpen()
	ElseIf ActionId == 2
		c.Deliver()
	ElseIf ActionId == 3
		c.Retire()
	EndIf
	AoT_Core.Log("[AoT] Request: action " + ActionId + " by " + akSpeakerRef + " on " + c + ", stage " + c.GetStage())
EndFunction
;END FRAGMENT
