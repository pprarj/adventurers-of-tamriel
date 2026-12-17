Scriptname AoT_TIF_CourierLetter extends TopicInfo Hidden
{Fase 19 etapa 18 (D744): the end fragment of the player's topic at the donor of a courier contract. It hands over the
letter of the quest that owns the line (TakeLetter). ActionId is kept for the shape of the generator's fragment (1).}

Int Property ActionId = 0 Auto

;BEGIN FRAGMENT Fragment_0
Function Fragment_0(ObjectReference akSpeakerRef)
	; Fase 22 etapa 27 (D1521): the topic of a courier contract hands over its own letter; the one topic of
	; AoT_GuildMasters hands over every fetch the speaker is staff of
	AoT_ContractCourier c = GetOwningQuest() as AoT_ContractCourier
	If c
		c.TakeLetter(akSpeakerRef)
	Else
		AoT_ContractCourier.HandOver(akSpeakerRef)
	EndIf
EndFunction
;END FRAGMENT
