Scriptname AoT_ContractCourier extends AoT_Contract
{Fase 18 etapa 21 (D420 to D429): courier work of the board. Objective 20 asks to deliver a sealed letter (alias 5, a
quest object) to a named NPC of another city (alias 6 Recipient, a fixed persistent ref; alias 7 City). The delivery is
a topic of the player at the recipient, whose line is a shared vanilla line with a voice for every voice type; the end
fragment of that line calls Deliver, which takes the letter and pays the courier class of the band with the weight of
the courier type (D400, D402). A recipient dead or disabled before the note is taken makes the offer not offerable;
after it, the contract expires.
Fase 19 etapa 18 (D740 to D749): the letter is fetched at the hall first. Taking the note draws a donor once (D741):
the attendant or the examiner of the hall where the note was taken, and its guild master when the player's rank at
accept is B or above (D742), alive and enabled. The fetch is a sub-state of stage 20 (D740): alias 9 Donor holds the
donor, objective 15 points at it, objective 20 is hidden and no letter exists yet. The donor's topic hands the letter
over (TakeLetter); then objective 20 shows, as before. A donor lost during the fetch draws again among those left, and
with nobody left the letter goes to the player (D743). Stage 20 with an empty Donor alias is the old flow: the letter
is in hand.
Fase 22 etapa 27 (D1521 to D1535): the fetch no longer depends on one exact ref. While a fetch is open, the attendant,
the examiner and (rank B or above at accept) the master of the donor hall are in the fetch faction of missions.json, and
one topic of AoT_GuildMasters asks for that faction: any of them hands over the letter of every fetch of their hall
(HandOver). The switch global (aot_courier_fetch_single) chooses that topic (1) or the old topic per contract (0), which
now also accepts any of them (TakeLetter). Alias 10 DonorCity names the city of the hall in objective 15 (D1523). A fetch
that waited more than aot_courier_fetch_hours, or that was opened by an older version, sends the letter to the player
(D1524, D1525), checked on load and when a dialogue opens. An offer made by an older version is retired on load, so that
it starts again with this version before anyone takes it (D1526).
Aliases: 0 Hold, 3 Board (external), 4 Missive, 5 Letter, 6 Recipient, 7 City, 8 Player, 9 Donor, 10 DonorCity.}

Book Property LetterBase Auto
{The sealed letter the player carries (one base for every courier mission).}

Quest Property Masters Auto
{D742: AoT_GuildMasters; alias hall + 1 holds the master of that hall.}

Bool _closing = False
Int _donorHall = -1
Bool _masterIn = False
Int _fetchV = 0
Float _fetchDay = 0.0
Int _offerV = 0

; Stages: 0 offered, 20 deliver (fetch while alias 9 is filled), 100 complete, 105 failed or abandoned, 110 retired offer.

Int Function MissionGoldClass()
	{D400: courier work (gold class 3, aot_gold_courier).}
	Return 3
EndFunction

Int Function MissionPointType()
	{D402: courier (point type 4, weight 1).}
	Return 4
EndFunction

Int[] Function OwnObjectives()
	{D740: the fetch (15) and the delivery (20).}
	Int[] a = new Int[2]
	a[0] = 15
	a[1] = 20
	Return a
EndFunction

ObjectReference Function LetterRef()
	ReferenceAlias a = GetAlias(5) as ReferenceAlias
	If a
		Return a.GetReference()
	EndIf
	Return None
EndFunction

Actor Function Recipient()
	ReferenceAlias a = GetAlias(6) as ReferenceAlias
	If a
		Return a.GetActorReference()
	EndIf
	Return None
EndFunction

Location Function City()
	LocationAlias a = GetAlias(7) as LocationAlias
	If a
		Return a.GetLocation()
	EndIf
	Return None
EndFunction

Location Function ListLocation()
	{D431: the city of the recipient in the abandon list; the hold when the alias is empty.}
	Location loc = City()
	If loc
		Return loc
	EndIf
	Return Parent.ListLocation()
EndFunction

String Function RecipientWhy()
	{Empty when the recipient can take the letter; otherwise why not.}
	Actor r = Recipient()
	If !r
		Return "no recipient"
	ElseIf r.IsDead()
		Return "dead"
	ElseIf r.IsDisabled()
		Return "disabled"
	EndIf
	Return ""
EndFunction

String Function Names()
	Actor r = Recipient()
	String n = "None"
	If r
		n = r.GetDisplayName() + " " + r
	EndIf
	Return "recipient=" + n + " city=" + City()
EndFunction

Bool Function IsOfferable()
	{The note in the board and a recipient alive and enabled.}
	If !NoteRef()
		Return False
	EndIf
	String why = RecipientWhy()
	If why != ""
		Debug.Trace("[AoT] Courier: recipient not usable at offer (" + why + ") band=" + Band + " hold=" + HoldIndex + " " + Names() + ", " + self)
		Return False
	EndIf
	_offerV = 2
	Return True
EndFunction

Function CheckOffer(String asWhy)
	{D1526: an offer the board made with an older version (no mark of IsOfferable) is retired, so that the board starts it
	again with this version before anyone takes its note.}
	If _offerV == 2 || _closing || !IsRunning() || GetStage() >= 20 || IsStageDone(110)
		Return
	EndIf
	Debug.Trace("[AoT] Courier: offer from an older version on " + asWhy + ", retired to start again, " + Names() + ", " + self)
	Retire()
EndFunction

Bool Function LacksTarget()
	{No place: an offer of this type never forbids a place.}
	Return False
EndFunction

; ---------------------------------------------------------------- the donor (Fase 19 etapa 18)

Actor Function DonorRef()
	ReferenceAlias a = GetAlias(9) as ReferenceAlias
	If a
		Return a.GetActorReference()
	EndIf
	Return None
EndFunction

Bool Function MasterIn()
	Return _masterIn
EndFunction

Int Function DonorHall()
	Return _donorHall
EndFunction

Actor Function StaffOfHall(Int aiHall, Int aiIdx)
	{D741: the attendant (index 5) or the examiner (index 6) of the hall row in halls.json.}
	If aiHall < 0
		Return None
	EndIf
	String path = AoT_Attendant.HallsPath()
	String plug = JsonUtil.GetStringValue(path, "aot_hall_plugin_" + aiHall, "")
	Int refId = JsonUtil.IntListGet(path, "aot_hall_" + aiHall, aiIdx)
	If plug == "" || refId <= 0 || !Game.IsPluginInstalled(plug)
		Return None
	EndIf
	Return Game.GetFormFromFile(refId, plug) as Actor
EndFunction

Actor Function MasterOfHall(Int aiHall)
	{D742: the master of the hall, alias hall + 1 of AoT_GuildMasters.}
	If aiHall < 0 || !Masters
		Return None
	EndIf
	ReferenceAlias m = Masters.GetAlias(aiHall + 1) as ReferenceAlias
	If m
		Return m.GetActorReference()
	EndIf
	Return None
EndFunction

Bool Function CanGive(Actor akRef)
	Return akRef && !akRef.IsDead() && !akRef.IsDisabled()
EndFunction

String Function DonorRole(Actor akRef)
	{attendant, examiner or master of the donor hall; other when none of them.}
	If !akRef
		Return "none"
	ElseIf akRef == StaffOfHall(_donorHall, 5)
		Return "attendant"
	ElseIf akRef == StaffOfHall(_donorHall, 6)
		Return "examiner"
	ElseIf akRef == MasterOfHall(_donorHall)
		Return "master"
	EndIf
	Return "other"
EndFunction

Actor Function PickDonor(Int aiHall, Bool abMaster)
	{D741: one draw among the attendant and the examiner of aiHall, and its master when abMaster (D742), each alive and
	enabled. D745: a candidate that already holds the letter of another running courier contract is left out while
	another one is free. None when nobody qualifies.}
	Actor[] cand = new Actor[3]
	cand[0] = StaffOfHall(aiHall, 5)
	cand[1] = StaffOfHall(aiHall, 6)
	If abMaster
		cand[2] = MasterOfHall(aiHall)
	EndIf
	Actor[] ok = new Actor[3]
	Actor[] free = new Actor[3]
	Int nOk = 0
	Int nFree = 0
	Int i = 0
	While i < 3
		If CanGive(cand[i])
			ok[nOk] = cand[i]
			nOk += 1
			If !HoldsOtherLetter(cand[i])
				free[nFree] = cand[i]
				nFree += 1
			EndIf
		EndIf
		i += 1
	EndWhile
	If nFree > 0
		Return free[Utility.RandomInt(0, nFree - 1)]
	ElseIf nOk > 0
		Return ok[Utility.RandomInt(0, nOk - 1)]
	EndIf
	Return None
EndFunction

Bool Function HoldsOtherLetter(Actor akRef)
	{D745: akRef is the donor of another running courier contract.}
	Int n = StorageUtil.FormListCount(None, "aot_courier_fetch")
	Int i = 0
	While i < n
		AoT_ContractCourier o = StorageUtil.FormListGet(None, "aot_courier_fetch", i) as AoT_ContractCourier
		If o && o != self && o.IsRunning() && o.DonorRef() == akRef
			Return True
		EndIf
		i += 1
	EndWhile
	Return False
EndFunction

Function ProbeFetch() Global
	{Fase 19 etapa S (D1048): when a dialogue opens and a courier contract waits for its letter (the list
	aot_courier_fetch of SetDonor), one line per such contract: who the player talks to (the crosshair ref), the donor in
	alias 9, the stage and whether they match. The donor's topic asks for alias 9 on the speaker and stage 20; in a test
	round of 1.5.0 an attendant was the donor and no topic showed, and no line of the game said why. Nothing changes.}
	Int n = StorageUtil.FormListCount(None, "aot_courier_fetch")
	If n <= 0
		Return
	EndIf
	ObjectReference who = Game.GetCurrentCrosshairRef()
	Actor wa = who as Actor
	Faction fa = FetchFaction()
	Bool member = wa && fa && wa.IsInFaction(fa)
	String where = "None"
	If who
		where = who.GetParentCell() + ""
	EndIf
	Int i = n - 1
	While i >= 0
		AoT_ContractCourier q = StorageUtil.FormListGet(None, "aot_courier_fetch", i) as AoT_ContractCourier
		If q
			Actor d = q.DonorRef()
			; Fase 22 etapa 27 (D1527): the hall of the fetch, whether the speaker is its staff and in the faction, the age
			Debug.Trace("[AoT] Courier: dialogue with " + who + ", fetch " + q + " stage " + q.GetStage() + " running " + q.IsRunning() + " donor " + d + " match " + (d && d == who) + " staff " + q.IsFetchStaff(who) + " member " + member + " hall " + q.DonorHall() + " cell " + where + " age_h " + q.FetchAgeHours() + " v " + q.FetchVersion() + " single " + FetchSingle())
			q.CheckFetch("dialogue")
		EndIf
		i -= 1
	EndWhile
EndFunction

; ---------------------------------------------------------------- the fetch at any staff (Fase 22 etapa 27)

Faction Function FetchFaction() Global
	{D1521: the faction of missions.json that holds the staff of every open fetch.}
	Int id = JsonUtil.GetIntValue(AoT_ContractsCtl.MissionsPath(), "aot_courier_fetch_faction", 0)
	If id <= 0
		Return None
	EndIf
	Return Game.GetFormFromFile(id, AoT_ContractsCtl.MissionsPluginName()) as Faction
EndFunction

Int Function FetchSingle() Global
	{D1522: the switch global; 1 the one topic of AoT_GuildMasters, 0 the topic per contract, -1 when it is missing.}
	Int id = JsonUtil.GetIntValue(AoT_ContractsCtl.MissionsPath(), "aot_courier_fetch_single", 0)
	GlobalVariable g = None
	If id > 0
		g = Game.GetFormFromFile(id, AoT_ContractsCtl.MissionsPluginName()) as GlobalVariable
	EndIf
	If !g
		Return -1
	EndIf
	Return g.GetValueInt()
EndFunction

Location Function SeatOfHall(Int aiHall) Global
	{D1523: the city of a hall, the Skyrim.esm location of aot_courier_seat in hall order.}
	If aiHall < 0
		Return None
	EndIf
	Int id = JsonUtil.IntListGet(AoT_ContractsCtl.MissionsPath(), "aot_courier_seat", aiHall)
	If id <= 0
		Return None
	EndIf
	Return Game.GetFormFromFile(id, "Skyrim.esm") as Location
EndFunction

Bool Function IsFetchStaff(ObjectReference akRef)
	{D1521: akRef may hand over this contract's letter: the donor, or the attendant, the examiner or (rank B or above at
	accept) the master of the donor hall.}
	If !akRef
		Return False
	EndIf
	Actor d = DonorRef()
	If d && akRef == d
		Return True
	ElseIf _donorHall < 0
		Return False
	ElseIf akRef == StaffOfHall(_donorHall, 5) || akRef == StaffOfHall(_donorHall, 6)
		Return True
	EndIf
	Return _masterIn && akRef == MasterOfHall(_donorHall)
EndFunction

Function AddStaffTo(Faction akFaction)
	{D1521: the donor and the staff of the donor hall who can give join the fetch faction (list aot_courier_fetch_staff).}
	Actor[] s = new Actor[4]
	s[0] = DonorRef()
	s[1] = StaffOfHall(_donorHall, 5)
	s[2] = StaffOfHall(_donorHall, 6)
	If _masterIn
		s[3] = MasterOfHall(_donorHall)
	EndIf
	Int i = 0
	While i < 4
		If CanGive(s[i])
			s[i].AddToFaction(akFaction)
			StorageUtil.FormListAdd(None, "aot_courier_fetch_staff", s[i], False)
		EndIf
		i += 1
	EndWhile
EndFunction

Function SyncFetchStaff() Global
	{D1521: the fetch faction holds the staff of every open fetch and nobody else. Everyone of the last sync leaves it, then
	the staff of each fetch of the list aot_courier_fetch joins it.}
	Faction f = FetchFaction()
	If !f
		Return
	EndIf
	Int n = StorageUtil.FormListCount(None, "aot_courier_fetch_staff")
	Int i = 0
	While i < n
		Actor a = StorageUtil.FormListGet(None, "aot_courier_fetch_staff", i) as Actor
		If a
			a.RemoveFromFaction(f)
		EndIf
		i += 1
	EndWhile
	StorageUtil.FormListClear(None, "aot_courier_fetch_staff")
	n = StorageUtil.FormListCount(None, "aot_courier_fetch")
	i = 0
	While i < n
		AoT_ContractCourier q = StorageUtil.FormListGet(None, "aot_courier_fetch", i) as AoT_ContractCourier
		If q && q.IsRunning() && q.GetStage() == 20 && q.DonorRef()
			q.AddStaffTo(f)
		EndIf
		i += 1
	EndWhile
EndFunction

Int Function HandOver(ObjectReference akSpeaker) Global
	{D1521: the topic of AoT_GuildMasters (AoT_TIF_CourierLetter on a quest that is not a courier contract): the speaker
	hands over the letter of every open fetch it is staff of. Returns how many letters were handed.}
	Int n = StorageUtil.FormListCount(None, "aot_courier_fetch")
	Int handed = 0
	Int i = n - 1
	While i >= 0
		AoT_ContractCourier q = StorageUtil.FormListGet(None, "aot_courier_fetch", i) as AoT_ContractCourier
		If q && q.IsRunning() && q.GetStage() == 20 && q.IsFetchStaff(akSpeaker)
			If q.TakeLetter(akSpeaker)
				handed += 1
			EndIf
		EndIf
		i -= 1
	EndWhile
	Debug.Trace("[AoT] Courier: hand over at " + akSpeaker + ", letters " + handed + " of " + n + " fetch")
	Return handed
EndFunction

Float Function FetchAgeHours()
	{Game hours since the fetch opened; -1 outside a fetch.}
	If !DonorRef() || GetStage() != 20
		Return -1.0
	EndIf
	Return (Utility.GetCurrentGameTime() - _fetchDay) * 24.0
EndFunction

Int Function FetchVersion()
	Return _fetchV
EndFunction

Int Function OfferVersion()
	{2 once IsOfferable of this version ran for the offer on the board (D1526); read by probes.}
	Return _offerV
EndFunction

Function CheckFetch(String asWhy)
	{D1524, D1525: a fetch opened by an older version, or one that waited more than aot_courier_fetch_hours, sends the
	letter to the player; the contract never waits on a hand-over that does not come.}
	If _closing || !DonorRef() || GetStage() != 20 || IsStageDone(100) || IsStageDone(105)
		Return
	EndIf
	If _fetchV != 2
		LetterInHand("fetch from an older version on " + asWhy)
		Return
	EndIf
	Int hours = JsonUtil.GetIntValue(AoT_ContractsCtl.MissionsPath(), "aot_courier_fetch_hours", 24)
	Float age = FetchAgeHours()
	If hours > 0 && age > hours
		LetterInHand("fetch waited " + (age as Int) + " h of " + hours + " on " + asWhy)
	EndIf
EndFunction

Bool Function SetDonor(Actor akDonor)
	{The fetch: alias 9 holds the donor, objective 15 shows and 20 hides. False when the alias cannot take it (a save whose
	running quest predates alias 9): the caller gives the letter.}
	ReferenceAlias a = GetAlias(9) as ReferenceAlias
	If !a || !akDonor
		Return False
	EndIf
	a.ForceRefTo(akDonor)
	If a.GetActorReference() != akDonor
		Return False
	EndIf
	_fetchV = 2
	_fetchDay = Utility.GetCurrentGameTime()
	LocationAlias c = GetAlias(10) as LocationAlias
	Location seat = SeatOfHall(_donorHall)
	If c && seat
		c.ForceLocationTo(seat)
	EndIf
	StorageUtil.FormListAdd(None, "aot_courier_fetch", self as Quest, False)
	SyncFetchStaff()
	SetObjectiveDisplayed(20, False)
	SetObjectiveDisplayed(15, True, True)
	Return True
EndFunction

Function ClearDonor()
	ReferenceAlias a = GetAlias(9) as ReferenceAlias
	If a
		a.Clear()
	EndIf
	StorageUtil.FormListRemove(None, "aot_courier_fetch", self as Quest, True)
	SyncFetchStaff()
EndFunction

Function LetterInHand(String asWhy)
	{D743: no donor: the letter goes to the player and objective 20 shows, as before etapa 18.}
	ClearDonor()
	If IsObjectiveDisplayed(15) && !IsObjectiveCompleted(15)
		SetObjectiveDisplayed(15, False)
	EndIf
	GiveLetter()
	SetObjectiveDisplayed(20, True, True)
	Debug.Trace("[AoT] Courier: " + asWhy + ", the letter goes to the player, letter=" + LetterRef() + " " + Names() + ", " + self)
EndFunction

Function TryOpen()
	Bool was = GetStage() >= 20
	Parent.TryOpen()
	If was || GetStage() < 20
		Return
	EndIf
	Int hall = AoT_Exam.HallIndexOfPlayer()
	If hall < 0
		hall = HoldIndex
	EndIf
	Int rank = AoT_Core.GetRank()
	_donorHall = hall
	_masterIn = rank >= 4
	Actor d = PickDonor(hall, _masterIn)
	If d && SetDonor(d)
		Debug.Trace("[AoT] Courier: accepted band=" + Band + " hold=" + HoldIndex + " " + Names() + " donor=" + d + " role=" + DonorRole(d) + " hall=" + hall + " rank=" + rank + " master_in=" + _masterIn + ", " + self)
	ElseIf d
		Debug.Trace("[AoT] Courier: accepted, donor " + d + " not taken by alias 9 (hall=" + hall + " rank=" + rank + " master_in=" + _masterIn + ")")
		LetterInHand("no donor alias")
	Else
		Debug.Trace("[AoT] Courier: accepted, no donor in hall " + hall + " (rank " + rank + " master_in=" + _masterIn + ")")
		LetterInHand("no donor in hall " + hall + " (rank " + rank + ") at accept")
	EndIf
	String why = RecipientWhy()
	If why != ""
		RecipientLost(why + " at accept")
	EndIf
EndFunction

Bool Function TakeLetter(ObjectReference akSpeaker)
	{The donor's topic (AoT_TIF_CourierLetter): the letter is made and handed over, objective 15 completes and 20 shows.
	D1521: any staff of the donor hall hands it over, not only the donor (IsFetchStaff).}
	Actor d = DonorRef()
	If _closing || GetStage() != 20 || !d || !IsFetchStaff(akSpeaker)
		Debug.Trace("[AoT] Courier: letter not handed, stage " + GetStage() + " donor=" + d + " speaker=" + akSpeaker + " hall=" + _donorHall + ", " + self)
		Return False
	EndIf
	String role = DonorRole(akSpeaker as Actor)
	ClearDonor()
	GiveLetter()
	SetObjectiveCompleted(15)
	SetObjectiveDisplayed(20, True, True)
	Debug.Trace("[AoT] Courier: letter taken from " + akSpeaker + " role=" + role + " donor=" + d + " letter=" + LetterRef() + " " + Names() + ", " + self)
	Return LetterRef() != None
EndFunction

Function DonorLost(String asWhy)
	{D743: the donor died or is disabled during the fetch: a new draw among those left of the same hall; nobody left,
	the letter goes to the player. The contract never waits on a donor that cannot give.}
	Actor old = DonorRef()
	If _closing || !old || !IsRunning() || GetStage() != 20 || IsStageDone(100) || IsStageDone(105)
		Return
	EndIf
	Float day = _fetchDay
	ClearDonor()
	Actor d = PickDonor(_donorHall, _masterIn)
	If d && d != old && SetDonor(d)
		_fetchDay = day   ; D1524: a new donor does not restart the wait
		Debug.Trace("[AoT] Courier: donor lost (" + asWhy + ") " + old + ", new donor=" + d + " role=" + DonorRole(d) + " hall=" + _donorHall + ", " + self)
	Else
		Debug.Trace("[AoT] Courier: donor lost (" + asWhy + ") " + old + ", no donor left in hall " + _donorHall)
		LetterInHand("no donor left")
	EndIf
EndFunction

Function CheckDonor(String asWhy)
	{On load (the player alias): D1526 the offer of an older version; D743 the donor dead or disabled; D1524, D1525 the
	fetch of an older version or past its hours; D1521 the fetch faction read again.}
	If GetStage() < 20
		CheckOffer(asWhy)
		Return
	EndIf
	Actor d = DonorRef()
	If !d || GetStage() != 20
		Return
	EndIf
	If d.IsDead()
		DonorLost("dead on " + asWhy)
	ElseIf d.IsDisabled()
		DonorLost("disabled on " + asWhy)
	EndIf
	CheckFetch(asWhy)
	SyncFetchStaff()
EndFunction

; ---------------------------------------------------------------- the letter and the recipient

Function GiveLetter()
	{The sealed letter goes to the player as the quest object of alias 5 (the way the recovery places its item, D255).}
	If LetterRef() || !LetterBase
		Return
	EndIf
	Actor pl = Game.GetPlayer()
	ObjectReference l = pl.PlaceAtMe(LetterBase, 1, True, False)
	If !l
		Debug.Trace("[AoT] Courier: could not create the letter on " + self)
		Return
	EndIf
	ReferenceAlias a = GetAlias(5) as ReferenceAlias
	If a
		a.ForceRefTo(l)
	EndIf
	pl.AddItem(l, 1, True)
EndFunction

Function RecipientLost(String asWhy)
	{Called by the recipient alias on death and by the player alias on load. Before the note is taken the offer leaves
	the board; after it the contract expires (the ledger's expired delta) and the letter leaves with it.}
	If _closing || !IsRunning() || IsStageDone(100) || IsStageDone(105) || IsStageDone(110)
		Return
	EndIf
	If GetStage() < 20
		Debug.Trace("[AoT] Courier: recipient not usable (" + asWhy + ") before the note was taken, offer retired, " + Names() + ", " + self)
		Retire()
		Return
	EndIf
	Int id = AoT_Core.FindOpenContract(self as Quest)
	If id == 0
		Return
	EndIf
	Bool ok = AoT_Core.ExpireContractTyped(id, MissionPointType())
	Debug.Trace("[AoT] Courier: recipient not usable (" + asWhy + "), contract " + id + " expired -> " + ok + " band=" + Band + " " + Names() + ", " + self)
	If ok
		CloseObjectives()
		MirrorStage(105)
		Finish(id)
	EndIf
EndFunction

Function CheckRecipient(String asWhy)
	If GetStage() < 20
		Return
	EndIf
	String why = RecipientWhy()
	If why != ""
		RecipientLost(why + " on " + asWhy)
	EndIf
EndFunction

Bool Function Deliver()
	{The topic at the recipient: the letter leaves the player and the base pays (points and gold). D740: during the fetch
	this contract's letter does not exist yet, so nothing is delivered.}
	Actor pl = Game.GetPlayer()
	If GetStage() != 20 || IsStageDone(100) || !LetterBase || !LetterRef() || pl.GetItemCount(LetterBase) < 1
		Debug.Trace("[AoT] Courier: delivery refused, stage " + GetStage() + " letters " + pl.GetItemCount(LetterBase) + " letter=" + LetterRef() + " donor=" + DonorRef() + ", " + self)
		Return False
	EndIf
	Debug.Trace("[AoT] Courier: delivered band=" + Band + " hold=" + HoldIndex + " " + Names() + ", " + self)
	SetObjectiveCompleted(20)
	Return Parent.Deliver()
EndFunction

Function Finish(Int aiId)
	{Delivered, expired or abandoned: the letter never stays with the player, and a donor in the fetch is let go.}
	_closing = True
	ObjectReference l = LetterRef()
	If l
		Game.GetPlayer().RemoveItem(l, 1, True)
		l.Delete()
	EndIf
	ReferenceAlias a = GetAlias(5) as ReferenceAlias
	If a
		a.Clear()
	EndIf
	ClearDonor()
	Parent.Finish(aiId)
	_closing = False
EndFunction
