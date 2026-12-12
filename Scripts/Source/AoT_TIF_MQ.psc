Scriptname AoT_TIF_MQ extends TopicInfo Hidden
{Fase 19 etapa M3: the end fragment of the main quest lines. ActionId 2 is Oddvar's request (T2 of AoT_MQ00), 3 the
report of the contract (T3). From Fase 19 etapa M5 (D807), ActionId 10 or more goes to Act of the chapter that owns
the line (AoT_MQChapter).}

Int Property ActionId = 0 Auto

;BEGIN FRAGMENT Fragment_0
Function Fragment_0(ObjectReference akSpeakerRef)
	If ActionId >= 10
		AoT_MQChapter c = GetOwningQuest() as AoT_MQChapter
		If c
			c.Act(ActionId)
		EndIf
		Return
	EndIf
	AoT_MQ00 q = GetOwningQuest() as AoT_MQ00
	If !q
		Return
	EndIf
	If ActionId == 2
		q.Agree()
	ElseIf ActionId == 3
		q.Finish()
	EndIf
EndFunction
;END FRAGMENT
