Scriptname AoT_MissionPlace Hidden
{Fase 18 etapa 8b (D279): a place held by an open board offer is never given to an NPC request, and the reverse. Two
global lists of StorageUtil keep the quests that hold a place: aot_held_board (offers of our board, added by
AoT_GuildBoardAlias.StartOwn) and aot_held_req (requests, added by AoT_RequestDispatchAlias). An entry is the quest, and
its place is read from it at the check (DungeonLocation, alias 1), so a quest restarted with another place is read
right. A quest no longer running is dropped at the check; nothing removes entries on the end paths. The chest of a
board mission or of a request is filled from its place, so one place check covers the chest too. A save from before
this rule seeds aot_held_board once, from every running quest of the board lists (SeedBoard).}

Bool Function HeldByOther(Quest akQuest, Location akLoc, String asList) Global
	{True when a running quest of asList other than akQuest holds akLoc. Back to front: stopped entries leave.}
	If !akLoc
		Return False
	EndIf
	Int i = StorageUtil.FormListCount(None, asList) - 1
	While i >= 0
		AoT_Contract c = StorageUtil.FormListGet(None, asList, i) as AoT_Contract
		If !c || !c.IsRunning()
			StorageUtil.FormListRemoveAt(None, asList, i)
		ElseIf c != (akQuest as AoT_Contract) && c.DungeonLocation() == akLoc
			AoT_Core.Log("[AoT] Place: " + akLoc + " held by " + c + " (" + asList + "), not given to " + akQuest)
			Return True
		EndIf
		i -= 1
	EndWhile
	Return False
EndFunction

Function Hold(Quest akQuest, String asList) Global
	StorageUtil.FormListAdd(None, asList, akQuest, False)
EndFunction

Function SeedBoard() Global
	{Once per save: the offers of our board that started before this rule (every list of OwnListAt, running quests).}
	If StorageUtil.GetIntValue(None, "aot_held_seeded", 0) == 1
		Return
	EndIf
	StorageUtil.SetIntValue(None, "aot_held_seeded", 1)
	AoT_GuildBoardAlias ba = AoT_ContractsCtl.Get().GetAlias(0) as AoT_GuildBoardAlias
	If !ba
		Return
	EndIf
	Int added = 0
	Int k = 0
	While k < ba.OwnListCount()
		FormList L = ba.OwnListAt(k)
		If L
			Int size = L.GetSize()
			Int i = 0
			While i < size
				Quest q = L.GetAt(i) as Quest
				If q && q.IsRunning()
					StorageUtil.FormListAdd(None, "aot_held_board", q, False)
					added += 1
				EndIf
				i += 1
			EndWhile
		EndIf
		k += 1
	EndWhile
	AoT_Core.Log("[AoT] Place: board offers seeded once, " + added + " running")
EndFunction
