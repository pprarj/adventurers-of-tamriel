Scriptname AoT_RequestDispatchAlias extends ReferenceAlias
{Fase 18 etapa 8a (D273): the dispatcher of the NPC requests, on the player (alias 0 of AoT_RequestDispatch, Start Game
Enabled). It starts one request of Pool whose band is open to the player, as the board gates its bands. No polling: the
only work is one event, and its first line is the time check. The pools are read into arrays on init and on each load
(D207), so the event reads no form list.
Fase 18 etapa 8b (D276): a second pool of the missions plugin (the trap), named by aot_req_extra_flst in missions.json,
joins the array after the first. D279: a request whose place a board offer or another request holds is retired after
its start, and the next one is tried.
Fase 18 etapa 8a1 (D291 to D294): the request is an event of the hall. The event is the load of a cell (the hall has no
location); in the cell of a hall of halls.json, a roll of aot_req_hall_chance decides whether a giver comes. With no
giver the hall is tried again after aot_req_retry_hours; with one, the hall is locked for aot_req_lock_hours. The time
check is per hall, and the first line of the event compares with the soonest of them. A hall never holds two givers, and
at most aot_req_max_open requests run at once. The request of a hall is one whose HoldIndex is that hall; its giver, a
base of Givers, is placed beside the counter (AoT_RequestGiver.Place).
Fase 18 etapa 9 (D285): the master of a hall asks for a request at the player's rank (OfferFromMaster): a request of the
first pool (never the trap) of that hall, of the highest open band, with the master as the giver, accepted at once.
Fase 18 etapa 8a conserto 1 (D228): every offer returns. The start of the request runs on the update thread of this
alias and the offer waits for it at most 5 s of real time (StartBounded). The dispatcher serves one offer at a time by a
claim with a token (TakeBusy, FreeBusy); a claim older than 60 s is stale and is taken over, and the offer of the old
claim retires its request at the next token check. A request of the pools running below stage 10 has no offer: the
count of the cap retires it (CountOpen).
Fase 18 etapa 8a conserto 2 (D229): the entry into a hall is the close of the Loading Menu (SKSE RegisterForMenu), not
the full load of a cell: a cell that comes back from the cell buffer is not loaded again and sends no such event, and
an exterior sends one per cell of the grid. Every interior is entered through a loading screen. The close and the game
load both run Entered; the hall already served since the last entry is not served again, so one entry is one dispatch.
Every entry writes [AoT] Request: hall <h> entered, and every way out of the dispatch writes its own [AoT] line.
Fase 18 etapa 9 conserto 3 (D352, D353): the entry seeds the board offers before it claims the dispatcher, and the cap
counts only the requests offered and not ended.
Fase 18 etapa 18 (D390, D391): the givers a request left in dialogue (AoT_RequestGiver.Defer) are disabled and deleted
here, after the close of the Dialogue Menu, on each game load and on each loading screen (Sweep).}

FormList Property Pool Auto
FormList Property Givers Auto

Float[] _nextHall
Int _inHall = -1
Float _lock = 3.0
Float _retry = 0.25
Int _max = 2
Int _chance = 50
Float _busyAt = 0.0
String _busyWho = ""
Int _gen = 0
Bool _taken = False
AoT_Contract _startQ = None
Int _startSeq = 0
Int _startDone = 0
Bool _startOk = False
AoT_Contract[] _pool
Int[] _hold
Int _n = 0
Int _nMain = 0
Cell[] _halls
Int _nHalls = 0
Bool _sweeping = False

Event OnInit()
	ReadTunables()
EndEvent

Event OnPlayerLoadGame()
	{D229: a load is an entry of the cell where the player stands; the close of its Loading Menu that may follow finds
	the same hall served and is skipped.}
	_inHall = -1
	ReadTunables()
	Sweep("load")
	Entered("load")
EndEvent

Event OnMenuClose(String asMenuName)
	If asMenuName == "Loading Menu"
		Sweep("loading")
		Entered("loading")
	ElseIf asMenuName == "Dialogue Menu"
		Sweep("dialogue")
	EndIf
EndEvent

Function WatchLeaving()
	{Fase 18 etapa 18 (D390): called by AoT_RequestGiver.Defer. The close of the Dialogue Menu sweeps the givers leaving;
	the registration ends when the list is empty. A game load drops it, and the load sweeps instead.}
	RegisterForMenu("Dialogue Menu")
EndFunction

Function Sweep(String asWhy)
	{D390, D391: one sweep at a time (the check and the claim of _sweeping have no call between them). An empty list
	costs one read.}
	If _sweeping || StorageUtil.IntListCount(None, "aot_req_givers_leaving") < 1
		Return
	EndIf
	_sweeping = True
	If AoT_RequestGiver.SweepLeaving(asWhy) < 1
		UnregisterForMenu("Dialogue Menu")
	Else
		RegisterForMenu("Dialogue Menu")
	EndIf
	_sweeping = False
EndFunction

Function ReadTunables()
	{The tunables of missions.json, the pools and the hall cells, read once per load.}
	_pool = new AoT_Contract[64]
	_hold = new Int[64]
	_n = 0
	String path = AoT_ContractsCtl.MissionsPath()
	ReadPool(Pool)
	_nMain = _n
	If JsonUtil.IntListCount(path, "aot_req_extra_flst") >= 1
		ReadPool(Game.GetFormFromFile(JsonUtil.IntListGet(path, "aot_req_extra_flst", 0), AoT_ContractsCtl.MissionsPluginName()) as FormList)
	EndIf
	_lock = JsonUtil.GetIntValue(path, "aot_req_lock_hours", 72) / 24.0
	_retry = JsonUtil.GetIntValue(path, "aot_req_retry_hours", 6) / 24.0
	_max = JsonUtil.GetIntValue(path, "aot_req_max_open", 2)
	_chance = JsonUtil.GetIntValue(path, "aot_req_hall_chance", 50)
	_halls = new Cell[16]
	_nHalls = JsonUtil.StringListCount(AoT_Attendant.HallsPath(), "aot_hall_holds")
	If _nHalls > 16
		_nHalls = 16
	EndIf
	Int i = 0
	While i < _nHalls
		_halls[i] = AoT_RequestGiver.HallCell(i)
		i += 1
	EndWhile
	If !_nextHall
		_nextHall = new Float[16]
	EndIf
	; D229: the cell load of PO3 is left (a save of 1.3 holds that registration); the Loading Menu is the entry
	PO3_Events_Alias.UnregisterForCellFullyLoaded(self)
	RegisterForMenu("Loading Menu")
EndFunction

Function ReadPool(FormList akPool)
	{One pool after what the array already holds (at most 32 each, 64 in all), with each request's hall.}
	If !akPool
		Return
	EndIf
	Int size = akPool.GetSize()
	If size > 32
		size = 32
	EndIf
	Int i = 0
	While i < size && _n < _pool.Length
		AoT_Contract q = akPool.GetAt(i) as AoT_Contract
		If q
			_pool[_n] = q
			_hold[_n] = q.HoldIndex
			_n += 1
		EndIf
		i += 1
	EndWhile
EndFunction

Int Function TakeBusy(String asWho)
	{D228: the dispatcher serves one offer at a time. The claim is the real time it was taken; one older than 60 s is
	stale (an offer never takes that long: its start waits at most 5 s) and is taken over. The time is read first, and
	the check and the claim have no call between them. Returns 0 when busy, else the token of the new claim.}
	Float now = Utility.GetCurrentRealTime()
	Float was = _busyAt
	If was > 0.0 && now > was - 1.0 && now < was + 60.0
		Return 0
	EndIf
	_gen += 1
	_busyAt = now + 0.001
	_busyWho = asWho
	Return _gen
EndFunction

Function FreeBusy(Int aiTok)
	{D228: only the claim that holds the current token frees the dispatcher.}
	If aiTok == _gen
		_busyAt = 0.0
	EndIf
EndFunction

Function Entered(String asWhy)
	{D229: the player's cell after a loading screen or a game load. Out of every hall, the next hall entered is a new
	entry. In hall h already served since the player came in, nothing (the load and its loading screen are one entry).
	The check and the claim of _inHall have no call between them, so two threads never serve one entry twice.}
	If !_halls
		Return
	EndIf
	Cell c = Game.GetPlayer().GetParentCell()
	Int h = -1
	If c
		h = _halls.Find(c)
	EndIf
	If h < 0 || h >= _nHalls
		_inHall = -1
		Return
	EndIf
	If h == _inHall
		Return
	EndIf
	_inHall = h
	AoT_Core.Log("[AoT] Request: hall " + h + " entered (" + asWhy + ")")
	; D352: the board offers are seeded (once per save, a read of every board list) before the claim, not inside the
	; offer: in the f18e9-r4 the first entry held the dispatcher 66 s in it and the master's ask waited for that
	AoT_MissionPlace.SeedBoard()
	Int tok = TakeBusy("hall " + h)
	If tok == 0
		AoT_Core.Log("[AoT] Request: hall " + h + ": the dispatcher is busy since " + _busyAt + " (" + _busyWho + "), entry skipped")
		Return
	EndIf
	Dispatch(h, tok)
	FreeBusy(tok)
EndFunction

Int Function CountOpen(Int aiHall)
	{The running requests of the pools, for the cap, and whether hall aiHall has one (_taken). D228: a request running
	below stage 10 was started and never offered, so it has no giver; it is retired here and not counted.
	D353: a request that ended (stage 100 delivered, 105 abandoned, 110 retired) or is stopping still answers IsRunning
	until its stop completes; it is not open and is not counted.}
	Int open = 0
	_taken = False
	Int i = 0
	While i < _n
		AoT_Contract q = _pool[i]
		If q.IsRunning()
			Int s = q.GetStage()
			If s >= 100 || q.IsStopping()
				AoT_Core.Log("[AoT] Request: " + q + " runs at stage " + s + ", stopping " + q.IsStopping() + ", ended, not counted")
			ElseIf s < 10
				q.Retire()
			Else
				open += 1
				_taken = _taken || _hold[i] == aiHall
			EndIf
		EndIf
		i += 1
	EndWhile
	Return open
EndFunction

Function Dispatch(Int aiHall, Int aiTok)
	Float now = Utility.GetCurrentGameTime()
	If now < _nextHall[aiHall]
		AoT_Core.Log("[AoT] Request: hall " + aiHall + ": next try at " + _nextHall[aiHall] + ", now " + now)
		Return
	EndIf
	If !AoT_Core.IsMember()
		AoT_Core.Log("[AoT] Request: hall " + aiHall + ": the player is not a member")
		Return
	EndIf
	_nextHall[aiHall] = now + _retry
	Int n = _n
	Int open = CountOpen(aiHall)
	Bool taken = _taken
	If taken || open >= _max
		AoT_Core.Log("[AoT] Request: hall " + aiHall + " has a giver " + taken + ", " + open + " open, cap " + _max + ", none offered")
		Return
	EndIf
	Int roll = Utility.RandomInt(1, 100)
	If roll > _chance
		AoT_Core.Log("[AoT] Request: hall " + aiHall + " rolled " + roll + " over " + _chance + ", no giver this time")
		Return
	EndIf
	Int rank = AoT_Core.GetRank()
	Int start = Utility.RandomInt(0, n - 1)
	Int i = 0
	While i < n
		Int k = (start + i) % n
		If _hold[k] == aiHall
			AoT_Contract q = _pool[k]
			If !q.IsRunning() && BandOpen(q.Band, rank)
				If TryOffer(q, aiHall, aiTok)
					_nextHall[aiHall] = Utility.GetCurrentGameTime() + _lock
					Return
				EndIf
				If aiTok != _gen
					Return
				EndIf
			EndIf
		EndIf
		i += 1
	EndWhile
	AoT_Core.Log("[AoT] Request: hall " + aiHall + " rolled " + roll + ", no request of it could be offered")
EndFunction

Bool Function BandOpen(Int aiBand, Int aiRank)
	{The gate of the board (AoT_GuildBoardAlias): a paid or free band, with weight at the player's rank.}
	If !BandPaidOrFree(aiBand)
		Return False
	EndIf
	Return AoT_Core.BandWeight(aiRank, aiBand) > 0
EndFunction

Bool Function BandPaidOrFree(Int aiBand)
	Return aiBand == 0 || AoT_Core.IsBandPaid(aiBand) || AoT_Attendant.FeeForBand(aiBand) <= 0
EndFunction

Bool Function OfferFromMaster(Int aiHall, Actor akMaster)
	{Fase 18 etapa 9 (D285): the master of hall aiHall offers a request at or above the rank floor of missions.json. The
	same cap and the same one-giver-per-hall rule as Dispatch, no roll and no weight gate: among the requests of the first
	pool of that hall, not running, of a paid or free band, the highest band is tried first. The offer is accepted at once
	(TryOpen) and the hall is locked as after a giver. False, with a log line, when none could be offered.
	D336: the master holds to the dispatcher's one claim at a time (D228) and waits for it, at most until that claim
	turns stale; the ask is not lost to an offer in flight.}
	String mis = AoT_ContractsCtl.MissionsPath()
	Int floor = JsonUtil.GetIntValue(mis, "aot_master_rank_floor", 4)
	Int rank = AoT_Core.GetAdventurerRank(Game.GetPlayer())
	Int tok = 0
	If akMaster && aiHall >= 0 && aiHall < _nHalls && rank >= floor
		tok = TakeBusy("master of hall " + aiHall)
		If tok == 0
			; D336: a claim in flight (the entry offer, most often) is waited for, never past its own 60 s
			Float t0 = Utility.GetCurrentRealTime()
			Float until = _busyAt + 60.0
			AoT_Core.Log("[AoT] Master: hall " + aiHall + " rank " + rank + " waits for the dispatcher, busy since " + _busyAt + " (" + _busyWho + "), until " + until)
			While tok == 0 && Utility.GetCurrentRealTime() < until + 1.0
				Utility.Wait(0.5)
				tok = TakeBusy("master of hall " + aiHall)
			EndWhile
			AoT_Core.Log("[AoT] Master: hall " + aiHall + " waited " + (Utility.GetCurrentRealTime() - t0) as Int + " s, token " + tok)
		EndIf
	EndIf
	If tok == 0
		AoT_Core.Log("[AoT] Master: hall " + aiHall + " rank " + rank + " floor " + floor + " busy " + (_busyAt > 0.0) + ", nothing offered")
		Return False
	EndIf
	Int open = CountOpen(aiHall)
	Bool taken = _taken
	If taken || open >= _max || _nMain < 1
		AoT_Core.Log("[AoT] Master: hall " + aiHall + " has a giver " + taken + ", " + open + " open, cap " + _max + ", nothing offered")
		FreeBusy(tok)
		Return False
	EndIf
	Bool[] tried = new Bool[64]
	Int start = Utility.RandomInt(0, _nMain - 1)
	Int round = 0
	Int i = 0
	While round < _nMain
		Int best = -1
		i = 0
		While i < _nMain
			Int k = (start + i) % _nMain
			If !tried[k] && _hold[k] == aiHall && !_pool[k].IsRunning() && BandPaidOrFree(_pool[k].Band)
				If best < 0 || _pool[k].Band > _pool[best].Band
					best = k
				EndIf
			EndIf
			i += 1
		EndWhile
		If best < 0
			round = _nMain
		Else
			tried[best] = True
			AoT_Contract q = _pool[best]
			If TryOffer(q, aiHall, tok, akMaster)
				q.TryOpen()
				_nextHall[aiHall] = Utility.GetCurrentGameTime() + _lock
				AoT_Core.Log("[AoT] Master: " + akMaster + " gave " + q + " band " + q.Band + " in hall " + aiHall + ", stage " + q.GetStage())
				FreeBusy(tok)
				Return True
			EndIf
			If tok != _gen
				Return False
			EndIf
			round += 1
		EndIf
	EndWhile
	AoT_Core.Log("[AoT] Master: hall " + aiHall + " has no request of an open band to give")
	FreeBusy(tok)
	Return False
EndFunction

Int Function StartBounded(AoT_Contract akQ)
	{D228: the start runs on the update thread of this alias (OnUpdate), and the caller waits for it at most 5 s of real
	time. 1: it returned True; 0: it returned False; 2: no return in 5 s and the quest runs; -1: no return in 5 s and the
	quest does not run.}
	_startSeq += 1
	Int seq = _startSeq
	_startQ = akQ
	_startOk = False
	RegisterForSingleUpdate(0.01)
	Float t0 = Utility.GetCurrentRealTime()
	While _startDone != seq && Utility.GetCurrentRealTime() - t0 < 5.0
		Utility.Wait(0.1)
	EndWhile
	If _startDone == seq
		If _startOk
			Return 1
		EndIf
		Return 0
	EndIf
	Bool running = akQ.IsRunning()
	AoT_Core.Log("[AoT] Request: the start of " + akQ + " did not return in 5 s, running " + running + ", call " + seq)
	If running
		Return 2
	EndIf
	Return -1
EndFunction

Event OnUpdate()
	{D228: the start of one request, for StartBounded. A start that returns after its caller stopped waiting is logged
	and changes nothing.}
	AoT_Contract q = _startQ
	Int seq = _startSeq
	_startQ = None
	If !q
		Return
	EndIf
	Bool ok = q.Start()
	If seq == _startSeq
		_startOk = ok
		_startDone = seq
	EndIf
EndEvent

Bool Function Superseded(AoT_Contract akQ, Int aiTok)
	{D228: the claim of this offer was taken over as stale; the offer leaves.}
	If aiTok == _gen
		Return False
	EndIf
	akQ.Retire()
	Return True
EndFunction

Bool Function TryOffer(AoT_Contract akQ, Int aiHall, Int aiTok, Actor akGiver = None)
	{Every return writes a line: offered, or why not (D228).}
	Int started = StartBounded(akQ)
	If started == 0
		AoT_Core.Log("[AoT] Request: " + akQ + " did not start (an alias did not fill)")
		Return False
	ElseIf started < 0
		Return False
	EndIf
	If !akQ.IsOfferable()
		AoT_Core.Log("[AoT] Request: " + akQ + " started but not offerable, retired")
		akQ.Retire()
		Return False
	EndIf
	; D279: never the place of an open board offer or of another request
	AoT_MissionPlace.SeedBoard()
	Location loc = akQ.DungeonLocation()
	Quest me = akQ as Quest
	If AoT_MissionPlace.HeldByOther(me, loc, "aot_held_board") || AoT_MissionPlace.HeldByOther(me, loc, "aot_held_req")
		AoT_Core.Log("[AoT] Request: " + akQ + " drew a held place " + loc + ", retired")
		akQ.Retire()
		Return False
	EndIf
	If Superseded(akQ, aiTok)
		Return False
	EndIf
	If akGiver
		If !AoT_RequestGiver.Assign(me, akGiver)
			akQ.Retire()
			Return False
		EndIf
	ElseIf !AoT_RequestGiver.Place(me, aiHall, Givers)
		akQ.Retire()
		Return False
	EndIf
	If Superseded(akQ, aiTok)
		Return False
	EndIf
	AoT_MissionPlace.Hold(me, "aot_held_req")
	akQ.MirrorStage(10)
	AoT_Core.Log("[AoT] Request: offered " + akQ + " in hall " + aiHall)
	Return True
EndFunction
