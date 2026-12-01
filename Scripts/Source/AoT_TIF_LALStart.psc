Scriptname AoT_TIF_LALStart extends TopicInfo Hidden
{Fase 18 etapa 3 (D221) and etapa 16 (D320, D321): one hold line of the start option of Alternate Start - Live
Another Life. Keeps the hold the player picked ("" = wherever fate takes them, drawn by the stage fragment) and hands
the start to the LAL chargen quest, which runs stage 10 of AoT_LALStartQuest once the player leaves the cell through
the bed.}

ARTH_LAL_StartQuest Property ChargenQuest Auto
Quest Property AoTStartQuest Auto
String Property Hold Auto

;BEGIN FRAGMENT Fragment_0
Function Fragment_0(ObjectReference akSpeakerRef)
	; D321: the pick waits in StorageUtil for the stage fragment, which reads it and clears it
	StorageUtil.SetStringValue(None, AoT_QF_LALStart.PickKey(), Hold)
	ChargenQuest.SetAddonQuestStage(10, AoTStartQuest)
EndFunction
;END FRAGMENT
