Scriptname AoT_MQDispatch extends ReferenceAlias
{Fase 19 etapa M3 (D371): the main quest dispatcher, on the player (alias 0 of AoT_MQDispatch, Start Game Enabled).
Arriving in a hall is the close of the Loading Menu and the load of a save inside it (D229, as the guild masters): a hall
that comes back from the cell buffer sends no cell load. On each arrival it starts the next chapter when the player's rank
and the days since the last one allow it, then tells every running chapter the hall; outside a hall it tells them
that instead (D882). Chapters holds the quests in order;
the rank and the days of each are the lists aot_mainq_rank and aot_mainq_lock_days of mainquest.json. The chapter reached
is aot_mq_chapter (how many are done) and the day of the last one aot_mq_day, both written by the chapter itself.}

FormList Property Chapters Auto
; Fase 19 etapa V (D1065): a save from before the worn lantern carries the old hand-held ones; each load swaps
; them for the worn ones, one for one
Light Property OldSpareLight Auto
Light Property OldEverLit Auto
Armor Property SpareLantern Auto
Armor Property EverLitLantern Auto

Bool _busy = False

Event OnInit()
	Setup()
EndEvent

Event OnPlayerLoadGame()
	Setup()
EndEvent

Function Setup()
	SwapLanterns()
	RegisterForMenu("Loading Menu")
	_busy = False
	Int i = 0
	While i < Chapters.GetSize()
		AoT_MQChapter q = Chapters.GetAt(i) as AoT_MQChapter
		If q && q.IsRunning()
			q.Listen()
		EndIf
		i += 1
	EndWhile
	Arrive()
EndFunction

Function SwapLanterns()
	{Fase 19 etapa V (D1065): the hand-held lantern of 1.5 test builds becomes the worn one; a no-op once swapped.}
	Actor player = GetReference() as Actor
	If !player
		Return
	EndIf
	SwapOne(player, OldSpareLight, SpareLantern)
	SwapOne(player, OldEverLit, EverLitLantern)
EndFunction

Function SwapOne(Actor player, Light old, Armor worn)
	If !old || !worn
		Return
	EndIf
	Int n = player.GetItemCount(old)
	If n <= 0
		Return
	EndIf
	player.RemoveItem(old, n, True)
	player.AddItem(worn, n, True)
	AoT_Core.Log("[AoT] MQ: lantern swapped " + old + " -> " + worn + " x" + n + ", now " + player.GetItemCount(worn))
EndFunction

Event OnMenuClose(String asMenuName)
	If asMenuName == "Loading Menu"
		Arrive()
	EndIf
EndEvent

Function Arrive()
	{One arrival at a time; the check and the claim have no call between them.}
	If _busy
		Return
	EndIf
	_busy = True
	String hold = AoT_Attendant.HallHoldHere()
	If hold != ""
		Int hall = JsonUtil.StringListFind(AoT_Attendant.HallsPath(), "aot_hall_holds", hold)
		StartNext()
		Int i = 0
		While i < Chapters.GetSize()
			AoT_MQChapter q = Chapters.GetAt(i) as AoT_MQChapter
			If q && q.IsRunning()
				q.HallLoaded(hall, hold)
			EndIf
			i += 1
		EndWhile
	Else
		Int j = 0
		While j < Chapters.GetSize()
			AoT_MQChapter c = Chapters.GetAt(j) as AoT_MQChapter
			If c && c.IsRunning()
				c.PlayerElsewhere()
			EndIf
			j += 1
		EndWhile
	EndIf
	_busy = False
EndFunction

Function StartNext()
	Int c = StorageUtil.GetIntValue(None, "aot_mq_chapter", 0)
	If c < 0 || c >= Chapters.GetSize()
		Return
	EndIf
	AoT_MQChapter q = Chapters.GetAt(c) as AoT_MQChapter
	If !q || q.IsRunning()
		Return
	EndIf
	Int rank = AoT_Core.GetAdventurerRank(Game.GetPlayer())
	If rank < JsonUtil.IntListGet(AoT_MQ00.ConfigPath(), "aot_mainq_rank", c) || rank < 0
		Return
	EndIf
	Int since = Today() - StorageUtil.GetIntValue(None, "aot_mq_day", 0)
	If c > 0 && since < JsonUtil.IntListGet(AoT_MQ00.ConfigPath(), "aot_mainq_lock_days", c)
		Return
	EndIf
	If !AoT_Core._CanWrite()
		Return
	EndIf
	Bool ok = q.Start()
	AoT_Core.Log("[AoT] MQ: chapter " + c + " started " + ok + ", " + q + ", rank " + rank)
	If ok
		q.Listen()
	EndIf
EndFunction

Int Function Today() Global
	{The game day, whole.}
	Return Utility.GetCurrentGameTime() as Int
EndFunction
