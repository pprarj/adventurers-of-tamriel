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
Aliases: 0 Hold, 3 Board (external), 4 Missive, 5 Letter, 6 Recipient, 7 City, 8 Player, 9 Donor.}

Book Property LetterBase Auto
{The sealed letter the player carries (one base for every courier mission).}

Quest Property Masters Auto
{D742: AoT_GuildMasters; alias hall + 1 holds the master of that hall.}

Bool _closing = False
Int _donorHall = -1
Bool _masterIn = False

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
	Return True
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
	Int i = 0
	While i < n
		AoT_ContractCourier q = StorageUtil.FormListGet(None, "aot_courier_fetch", i) as AoT_ContractCourier
		If q
			Actor d = q.DonorRef()
			Debug.Trace("[AoT] Courier: dialogue with " + who + ", fetch " + q + " stage " + q.GetStage() + " running " + q.IsRunning() + " donor " + d + " match " + (d && d == who))
		EndIf
		i += 1
	EndWhile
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
	StorageUtil.FormListAdd(None, "aot_courier_fetch", self as Quest, False)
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
	{The donor's topic (AoT_TIF_CourierLetter): the letter is made and handed over, objective 15 completes and 20 shows.}
	Actor d = DonorRef()
	If _closing || GetStage() != 20 || !d || d != akSpeaker
		Debug.Trace("[AoT] Courier: letter not handed, stage " + GetStage() + " donor=" + d + " speaker=" + akSpeaker + ", " + self)
		Return False
	EndIf
	ClearDonor()
	GiveLetter()
	SetObjectiveCompleted(15)
	SetObjectiveDisplayed(20, True, True)
	Debug.Trace("[AoT] Courier: letter taken from donor=" + d + " role=" + DonorRole(d) + " letter=" + LetterRef() + " " + Names() + ", " + self)
	Return LetterRef() != None
EndFunction

Function DonorLost(String asWhy)
	{D743: the donor died or is disabled during the fetch: a new draw among those left of the same hall; nobody left,
	the letter goes to the player. The contract never waits on a donor that cannot give.}
	Actor old = DonorRef()
	If _closing || !old || !IsRunning() || GetStage() != 20 || IsStageDone(100) || IsStageDone(105)
		Return
	EndIf
	ClearDonor()
	Actor d = PickDonor(_donorHall, _masterIn)
	If d && d != old && SetDonor(d)
		Debug.Trace("[AoT] Courier: donor lost (" + asWhy + ") " + old + ", new donor=" + d + " role=" + DonorRole(d) + " hall=" + _donorHall + ", " + self)
	Else
		Debug.Trace("[AoT] Courier: donor lost (" + asWhy + ") " + old + ", no donor left in hall " + _donorHall)
		LetterInHand("no donor left")
	EndIf
EndFunction

Function CheckDonor(String asWhy)
	Actor d = DonorRef()
	If !d || GetStage() != 20
		Return
	EndIf
	If d.IsDead()
		DonorLost("dead on " + asWhy)
	ElseIf d.IsDisabled()
		DonorLost("disabled on " + asWhy)
	EndIf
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
