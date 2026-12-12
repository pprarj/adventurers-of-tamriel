Scriptname AoT_TIF_CourierLetter extends TopicInfo Hidden
{Fase 19 etapa 18 (D744): the end fragment of the player's topic at the donor of a courier contract. It hands over the
letter of the quest that owns the line (TakeLetter). ActionId is kept for the shape of the generator's fragment (1).}

Int Property ActionId = 0 Auto

;BEGIN FRAGMENT Fragment_0
Function Fragment_0(ObjectReference akSpeakerRef)
	AoT_ContractCourier c = GetOwningQuest() as AoT_ContractCourier
	If !c
		Return
	EndIf
	c.TakeLetter(akSpeakerRef)
EndFunction
;END FRAGMENT
