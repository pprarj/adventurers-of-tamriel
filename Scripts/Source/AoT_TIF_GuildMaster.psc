Scriptname AoT_TIF_GuildMaster extends TopicInfo Hidden
{Fase 18 etapa 9 (D284, D285): the end fragment of the master's lines. ActionId 1 sets the rank global (the greeting,
before the topics are read), 2 asks the dispatcher for a request of the master's hall.}

Int Property ActionId = 0 Auto

;BEGIN FRAGMENT Fragment_0
Function Fragment_0(ObjectReference akSpeakerRef)
	AoT_GuildMasterPlayerAlias p = GetOwningQuest().GetAlias(0) as AoT_GuildMasterPlayerAlias
	If !p
		Return
	EndIf
	If ActionId == 1
		p.SyncRank()
	ElseIf ActionId == 2
		p.Ask(akSpeakerRef as Actor)
	EndIf
EndFunction
;END FRAGMENT
