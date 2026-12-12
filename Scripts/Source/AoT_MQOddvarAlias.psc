Scriptname AoT_MQOddvarAlias extends ReferenceAlias
{Fase 19 etapa M3 (D372): alias 1 of AoT_MQ00. Each time Oddvar loads he goes back on his point; when he unloads after the
end of the chapter, he leaves.}

Event OnLoad()
	AoT_MQ00 q = GetOwningQuest() as AoT_MQ00
	If q
		q.Repose(GetActorReference())
	EndIf
EndEvent

Event OnUnload()
	AoT_MQ00 q = GetOwningQuest() as AoT_MQ00
	If q
		q.Leave(GetReference())
	EndIf
EndEvent
