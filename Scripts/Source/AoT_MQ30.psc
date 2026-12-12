Scriptname AoT_MQ30 extends AoT_MQChapter
{Fase 19 etapa M7 (D820 to D828): chapter 3 of the main quest, "The Man Who Came Back". Started by the dispatcher
(AoT_MQDispatch) in any hall once MQ20 is done, the rank is C or more and three days have passed. Aliases: 0 the player,
1 Ancarwe when the player stands in the Winterhold hall, 2 Sevrin, 3 to 5 the Hushed, 6 the hall ledger and 8 Sevrin's
card (quest objects), 7 Sevrin's note, 9 the fork, 10 the anchor in Mzinchaleft; aliases 2, 8 and 10 run AoT_MQ30Alias.
Stages: 10 Sevrin at the counter of the hall where it opens, essential; 20 the ledger (T2); 30 Sevrin gone (his unload
after 20): the note in the player's pack, Sevrin protected; 40 freed (T3); 45 Sevrin dead between 30 and 49; 50 Sevrin in
the Winterhold hall, essential again; 55 his card taken from the body; 100 or 105 the end (T6, from 50 or 55). Sevrin and
the three Hushed are put in Mzinchaleft when the anchor's cell attaches from stage 30 on, once per quest (D824).}

Actor Property PlayerRef Auto
Quest Property GuildMasters Auto
ActorBase Property AncarweBase Auto
ActorBase Property SevrinBase Auto
ActorBase Property Hushed1Base Auto
ActorBase Property Hushed2Base Auto
ActorBase Property Hushed3Base Auto
Faction Property HushedFaction Auto
Book Property HallLedger Auto
Book Property SevrinNote Auto
Book Property SevrinCard Auto
MiscObject Property Fork Auto
Book Property Leaf2 Auto
Book Property Leaf3 Auto
AoT_MQ10 Property MQ10 Auto
Int Property Band = 3 Auto
Int Property CrystalLevel = 3 Auto
Int Property MalurilId = 0x020047 Auto

String Property WinterholdHold = "Winterhold" AutoReadOnly
Int Property CounterIndex = 3 AutoReadOnly
Int Property AttendantIndex = 5 AutoReadOnly

Bool _placed = False
Bool _gone = False
Bool _sent = False
Int _hall = -1
Int _tries = 0

Function Listen()
	{On a load inside Mzinchaleft the anchor sends no attach: the cell is already attached.}
	Int s = GetStage()
	If s >= 20 && s < 100
		ObjectReference a = Anchor()
		If a && a.GetParentCell() && a.GetParentCell().IsAttached()
			AnchorAttached("load")
		EndIf
	EndIf
EndFunction

Function HallLoaded(Int aiHall, String asHold)
	CheckLeft("player in another hall")
	If GetStage() < 10
		Actor sv = PlaceAtCounter(None, aiHall)
		SetStage(10)
		SetObjectiveDisplayed(10)
		AoT_Core.Log("[AoT] MQ30: opens in " + asHold + ", sevrin " + sv + " essential " + SevrinBase.IsEssential() + " protected " + SevrinBase.IsProtected())
	EndIf
	If asHold != WinterholdHold
		(GetAlias(1) as ReferenceAlias).Clear()
		Return
	EndIf
	If GetStage() == 40
		Arrive(aiHall, "hall")
	EndIf
	_hall = aiHall
	_tries = 0
	FillAncarwe()
EndFunction

Actor Function PlaceAtCounter(Actor akSevrin, Int aiHall)
	{Sevrin by the CounterFront of hall aiHall (row index 3 of halls.json), moved by the offset aot_mainq_mq30_counter (world
	axes: every hall style has the CounterFront at the same heading) and turned as the marker. Placed, persistent, when
	akSevrin is None; enabled.}
	ObjectReference c = AoT_RequestGiver.HallForm(aiHall, CounterIndex) as ObjectReference
	If !c || !SevrinBase
		AoT_Core.Log("[AoT] MQ30: no counter in hall " + aiHall + ", " + c)
		Return akSevrin
	EndIf
	Actor a = akSevrin
	If !a
		a = c.PlaceAtMe(SevrinBase, 1, True, True) as Actor
		(GetAlias(2) as ReferenceAlias).ForceRefTo(a)
	EndIf
	String path = AoT_MQ00.ConfigPath()
	String k = "aot_mainq_mq30_counter"
	a.Enable()
	Float t0 = Utility.GetCurrentRealTime()
	While !a.Is3DLoaded() && Utility.GetCurrentRealTime() - t0 < 2.0
		Utility.Wait(0.1)
	EndWhile
	Float waited = Utility.GetCurrentRealTime() - t0
	AoT_Core.Log("[AoT] MQ30: counter measure, after Enable " + a.GetPositionX() as Int + " " + a.GetPositionY() as Int + " " + a.GetPositionZ() as Int + " d " + a.GetDistance(c) as Int + ", 3D " + a.Is3DLoaded() + " after " + waited + " s")
	a.MoveTo(c, JsonUtil.FloatListGet(path, k, 0), JsonUtil.FloatListGet(path, k, 1), JsonUtil.FloatListGet(path, k, 2), False)
	a.SetAngle(0.0, 0.0, c.GetAngleZ())
	AoT_Core.Log("[AoT] MQ30: counter measure, counter " + c.GetPositionX() as Int + " " + c.GetPositionY() as Int + " " + c.GetPositionZ() as Int + " heading " + c.GetAngleZ() as Int + ", offset " + JsonUtil.FloatListGet(path, k, 0) as Int + " " + JsonUtil.FloatListGet(path, k, 1) as Int + " " + JsonUtil.FloatListGet(path, k, 2) as Int + ", after MoveTo " + a.GetPositionX() as Int + " " + a.GetPositionY() as Int + " " + a.GetPositionZ() as Int + " d " + a.GetDistance(c) as Int + ", 3D " + a.Is3DLoaded())
	AoT_Core.Log("[AoT] MQ30: sevrin " + a + " at the counter of hall " + aiHall + ", cell " + a.GetParentCell() + ", distCounter " + a.GetDistance(c) as Int)
	Utility.Wait(1.0)
	AoT_Core.Log("[AoT] MQ30: counter measure, one second later " + a.GetPositionX() as Int + " " + a.GetPositionY() as Int + " " + a.GetPositionZ() as Int + " d " + a.GetDistance(c) as Int)
	Return a
EndFunction

Function FillAncarwe()
	{The master of the Winterhold hall in alias 1 when it is Ancarwe; tried again once a second, ten times (as MQ20).}
	Actor m = None
	If _hall >= 0 && GuildMasters
		ReferenceAlias src = GuildMasters.GetAlias(_hall + 1) as ReferenceAlias
		If src
			m = src.GetActorReference()
		EndIf
	EndIf
	If !m
		If _tries < 10
			_tries += 1
			RegisterForSingleUpdate(1.0)
		Else
			AoT_Core.Log("[AoT] MQ30: no master in hall " + _hall)
		EndIf
		Return
	EndIf
	Bool anc = m.GetActorBase() == AncarweBase
	If anc
		(GetAlias(1) as ReferenceAlias).ForceRefTo(m)
	Else
		(GetAlias(1) as ReferenceAlias).Clear()
	EndIf
	AoT_Core.Log("[AoT] MQ30: master of hall " + _hall + " is " + m + ", ancarwe " + anc + ", tries " + _tries)
EndFunction

Event OnUpdate()
	FillAncarwe()
EndEvent

Function Act(Int aiAction)
	If aiAction == 30
		Ledger()
	ElseIf aiAction == 31
		Free()
	ElseIf aiAction == 32
		Done()
	EndIf
EndFunction

Function Ledger()
	{T2: the hall ledger (alias 6, a quest item), stage 20.}
	If GetStage() != 10
		Return
	EndIf
	SetObjectiveCompleted(10)
	SetStage(20)
	SetObjectiveDisplayed(20)
	ObjectReference r = PlayerRef.PlaceAtMe(HallLedger, 1, True, False)
	(GetAlias(6) as ReferenceAlias).ForceRefTo(r)
	PlayerRef.AddItem(r, 1, True)
	AoT_Core.Log("[AoT] MQ30: ledger, stage 20, ledger " + PlayerRef.GetItemCount(HallLedger))
EndFunction

Function SevrinUnloaded()
	{AoT_MQ30Alias on alias 2: after 20 his unload is stage 30 (he is gone); after 40 he goes to Winterhold.}
	Int s = GetStage()
	Actor sv = Sevrin()
	AoT_Core.Log("[AoT] MQ30: sevrin unload event, stage " + s + ", 3D " + sv.Is3DLoaded() + ", sevrin cell " + sv.GetParentCell() + ", player cell " + PlayerRef.GetParentCell() + ", gone " + _gone + " sent " + _sent)
	If s == 20
		Gone("unload")
	ElseIf s == 40
		Send("unload")
	EndIf
EndFunction

Function PlayerElsewhere()
	{D882: AoT_MQDispatch on the player, outside every hall: Sevrin's cell is not the player's, so he is gone (20) or sent (40).}
	CheckLeft("player left")
EndFunction

Function CheckLeft(String asWhy)
	{The second way out of Sevrin, from the player's side (D882), beside his OnUnload: at 20 Gone, at 40 Send, when the
	player's cell is not Sevrin's. Each is once only, so the order of the two ways does not matter.}
	Int s = GetStage()
	If s != 20 && s != 40
		Return
	EndIf
	Actor a = Sevrin()
	If !a
		Return
	EndIf
	Cell sc = a.GetParentCell()
	If sc && sc == PlayerRef.GetParentCell()
		Return
	EndIf
	AoT_Core.Log("[AoT] MQ30: " + asWhy + " at stage " + s + ", sevrin cell " + sc + ", player cell " + PlayerRef.GetParentCell())
	If s == 20
		Gone(asWhy)
	Else
		Send(asWhy)
	EndIf
EndFunction

Function Gone(String asWhy)
	{Stage 30, once: Sevrin disabled, the note in the player's pack (alias 7), Sevrin protected and not essential (V24).}
	If _gone || GetStage() != 20
		Return
	EndIf
	_gone = True
	Actor a = Sevrin()
	If a
		a.Disable()
	EndIf
	SevrinBase.SetProtected(True)
	ObjectReference r = PlayerRef.PlaceAtMe(SevrinNote, 1, True, False)
	(GetAlias(7) as ReferenceAlias).ForceRefTo(r)
	PlayerRef.AddItem(r, 1, True)
	If IsObjectiveDisplayed(20) && !IsObjectiveCompleted(20)
		SetObjectiveCompleted(20)
	EndIf
	SetStage(30)
	SetObjectiveDisplayed(30)
	AoT_Core.Log("[AoT] MQ30: gone (" + asWhy + "), stage 30, sevrin " + a + " disabled " + a.IsDisabled() + ", note " + PlayerRef.GetItemCount(SevrinNote) + ", essential " + SevrinBase.IsEssential() + " protected " + SevrinBase.IsProtected())
EndFunction

Function AnchorAttached(String asWhy)
	{AoT_MQ30Alias on alias 10: the anchor's cell attached (asWhy cellattach, load3d or load). At 20 Sevrin is gone first
	(he did not unload); from 30 on the refs are put once per quest.}
	Int s = GetStage()
	If s == 20
		Gone("anchor")
		s = GetStage()
	EndIf
	If s < 30 || s >= 100
		Return
	EndIf
	PlaceRefs(asWhy)
EndFunction

Function PlaceRefs(String asWhy)
	{Once per quest (D824): Sevrin moved by his offset from the anchor and enabled; the three Hushed placed there, enabled.
	The claim has no call before it. Nothing is put when Sevrin is already dead or sent on.}
	If _placed
		AoT_Core.Log("[AoT] MQ30: place skipped (" + asWhy + "), already placed")
		Return
	EndIf
	_placed = True
	ObjectReference an = Anchor()
	Actor a = Sevrin()
	If a && !a.IsDead() && GetStage() < 40
		MoveBy(a, an, "aot_mainq_mq30_sevrin")
		a.Enable()
	EndIf
	PlaceAt(Hushed1Base, an, "aot_mainq_mq30_hushed1", 3)
	PlaceAt(Hushed2Base, an, "aot_mainq_mq30_hushed2", 4)
	PlaceAt(Hushed3Base, an, "aot_mainq_mq30_hushed3", 5)
	ObjectReference mal = Game.GetFormFromFile(MalurilId, "Skyrim.esm") as ObjectReference
	AoT_Core.Log("[AoT] MQ30: placed (" + asWhy + "), anchor " + an + " cell " + an.GetParentCell() + ", maluril " + mal + ", sevrin essential " + SevrinBase.IsEssential() + " protected " + SevrinBase.IsProtected())
	Int i = 2
	While i <= 5
		Actor r = (GetAlias(i) as ReferenceAlias).GetActorReference()
		If r
			String d = ""
			If mal
				d = ", distMaluril " + r.GetDistance(mal) as Int
			EndIf
			AoT_Core.Log("[AoT] MQ30: alias " + i + " " + r + " at " + r.GetPositionX() as Int + " " + r.GetPositionY() as Int + " " + r.GetPositionZ() as Int + ", distAnchor " + r.GetDistance(an) as Int + d + ", disabled " + r.IsDisabled() + ", hushed " + r.IsInFaction(HushedFaction))
		Else
			AoT_Core.Log("[AoT] MQ30: alias " + i + " empty")
		EndIf
		i += 1
	EndWhile
EndFunction

Function MoveBy(ObjectReference akRef, ObjectReference akAnchor, String asKey)
	String path = AoT_MQ00.ConfigPath()
	akRef.MoveTo(akAnchor, JsonUtil.FloatListGet(path, asKey, 0), JsonUtil.FloatListGet(path, asKey, 1), JsonUtil.FloatListGet(path, asKey, 2), False)
EndFunction

Actor Function PlaceAt(ActorBase akBase, ObjectReference akAnchor, String asKey, Int aiAlias)
	{akBase placed disabled and persistent at akAnchor, moved by the offset asKey (x, y, z, world axes), then enabled.}
	If !akBase || !akAnchor
		AoT_Core.Log("[AoT] MQ30: cannot place " + akBase + " at " + akAnchor)
		Return None
	EndIf
	Actor r = akAnchor.PlaceAtMe(akBase, 1, True, True) as Actor
	If r
		MoveBy(r, akAnchor, asKey)
		(GetAlias(aiAlias) as ReferenceAlias).ForceRefTo(r)
		r.Enable()
	EndIf
	Return r
EndFunction

Function Free()
	{T3: Sevrin is told to go to Ancarwe, stage 40. He leaves on his next unload, or the Winterhold hall moves him.}
	If GetStage() != 30
		Return
	EndIf
	SetObjectiveCompleted(30)
	SetStage(40)
	SetObjectiveDisplayed(40)
	AoT_Core.Log("[AoT] MQ30: freed, stage 40")
EndFunction

Function Send(String asWhy)
	{Stage 40, once: Sevrin disabled and moved to the attendant of the Winterhold hall (a persistent ref of the row, index
	5), to wait for that hall to load.}
	If _sent || GetStage() != 40
		Return
	EndIf
	Actor a = Sevrin()
	If !a || a.IsDead()
		Return
	EndIf
	_sent = True
	a.Disable()
	Int h = WinterholdHall()
	ObjectReference at = AoT_RequestGiver.HallForm(h, AttendantIndex) as ObjectReference
	If at
		a.MoveTo(at, 0.0, 0.0, 0.0, False)
	EndIf
	AoT_Core.Log("[AoT] MQ30: sent (" + asWhy + ") to hall " + h + " by " + at + ", cell " + a.GetParentCell() + ", disabled " + a.IsDisabled())
EndFunction

Int Function WinterholdHall()
	Return JsonUtil.StringListFind(AoT_Attendant.HallsPath(), "aot_hall_holds", WinterholdHold)
EndFunction

Function Arrive(Int aiHall, String asWhy)
	{The Winterhold hall loaded at stage 40: Sevrin at its counter (moved even when he never unloaded), enabled, essential
	again (V24); stage 50.}
	Actor a = Sevrin()
	If !a || a.IsDead() || GetStage() != 40
		Return
	EndIf
	_sent = True
	PlaceAtCounter(a, aiHall)
	SevrinBase.SetEssential(True)
	SetObjectiveCompleted(40)
	SetStage(50)
	SetObjectiveDisplayed(50)
	AoT_Core.Log("[AoT] MQ30: in Winterhold (" + asWhy + "), stage 50, sevrin " + a + " disabled " + a.IsDisabled() + ", essential " + SevrinBase.IsEssential() + " protected " + SevrinBase.IsProtected())
EndFunction

Function SevrinDied()
	{AoT_MQ30Alias on alias 2: Sevrin dead between 30 and 49 is stage 45; his card goes on the body (alias 8).}
	Int s = GetStage()
	If s < 30 || s >= 50 || s == 45
		Return
	EndIf
	Actor a = Sevrin()
	StorageUtil.SetIntValue(None, "aot_mq_sevrin", 1)
	ObjectReference c = None
	If a
		c = a.PlaceAtMe(SevrinCard, 1, True, False)
		(GetAlias(8) as ReferenceAlias).ForceRefTo(c)
		a.AddItem(c, 1, True)
	EndIf
	Int i = 30
	While i <= 40
		If IsObjectiveDisplayed(i) && !IsObjectiveCompleted(i)
			SetObjectiveFailed(i)
		EndIf
		i += 10
	EndWhile
	SetStage(45)
	SetObjectiveDisplayed(45)
	AoT_Core.Log("[AoT] MQ30: sevrin dead at stage " + s + ", card " + c + " on body " + a.GetItemCount(SevrinCard))
EndFunction

Function CardMoved(ObjectReference akNewContainer)
	{AoT_MQ30Alias on alias 8: Sevrin's card in the player's inventory at 45 is stage 55.}
	If akNewContainer == PlayerRef && GetStage() == 45
		SetObjectiveCompleted(45)
		SetStage(55)
		SetObjectiveDisplayed(55)
		AoT_Core.Log("[AoT] MQ30: card taken, stage 55")
	EndIf
EndFunction

Function Done()
	{T6: the fork, Leaf 3 in place of Leaf 2 (MQ10's leaf alias), crystal III, the points of band 3, the history line,
	the keys and the end. 100 from 50 (Sevrin stays in Winterhold), 105 from 55 (the card stays with Ancarwe). The stage
	moves first, so the line pays once. The Hushed are released.}
	Int s = GetStage()
	If s != 50 && s != 55
		Return
	EndIf
	If s == 50
		SetObjectiveCompleted(50)
		SetStage(100)
	Else
		SetObjectiveCompleted(55)
		SetStage(105)
	EndIf
	ObjectReference f = PlayerRef.PlaceAtMe(Fork, 1, True, False)
	(GetAlias(9) as ReferenceAlias).ForceRefTo(f)
	PlayerRef.AddItem(f, 1)
	If MQ10 && MQ10.IsRunning()
		MQ10.GiveLeaf(Leaf3, Leaf2)
	Else
		PlayerRef.RemoveItem(Leaf2, PlayerRef.GetItemCount(Leaf2), True)
		PlayerRef.AddItem(Leaf3, 1, True)
	EndIf
	MiscObject crystal = AoT_Crystals.Crystal(CrystalLevel, False)
	If crystal
		PlayerRef.AddItem(crystal, 1)
	EndIf
	AoT_Card.AddHistory("$AoT_Hist_MQ30_Heard")
	Int given = AoT_Core.AdjustPoints(AoT_Core.PointsForBand(Band))
	StorageUtil.SetIntValue(None, "aot_mq_chapter", 4)
	StorageUtil.SetIntValue(None, "aot_mq_day", AoT_MQDispatch.Today())
	If s == 55
		ReferenceAlias ca = GetAlias(8) as ReferenceAlias
		ObjectReference card = ca.GetReference()
		ca.Clear()
		PlayerRef.RemoveItem(SevrinCard, PlayerRef.GetItemCount(SevrinCard), True)
		If card
			card.Delete()
		EndIf
		ReferenceAlias sa = GetAlias(2) as ReferenceAlias
		ObjectReference body = sa.GetReference()
		sa.Clear()
		If body
			body.Delete()
		EndIf
	EndIf
	(GetAlias(6) as ReferenceAlias).Clear()
	(GetAlias(7) as ReferenceAlias).Clear()
	Int i = 3
	While i <= 5
		ReferenceAlias ra = GetAlias(i) as ReferenceAlias
		ObjectReference r = ra.GetReference()
		ra.Clear()
		If r
			r.Delete()
		EndIf
		i += 1
	EndWhile
	CompleteQuest()
	AoT_Core.Log("[AoT] MQ30: done, stage " + GetStage() + ", fork " + PlayerRef.GetItemCount(Fork) + ", leaf3 " + PlayerRef.GetItemCount(Leaf3) + " leaf2 " + PlayerRef.GetItemCount(Leaf2) + ", crystal " + crystal + ", points " + given + ", card " + PlayerRef.GetItemCount(SevrinCard) + ", sevrin key " + StorageUtil.GetIntValue(None, "aot_mq_sevrin", 0) + ", chapter " + StorageUtil.GetIntValue(None, "aot_mq_chapter", 0) + ", day " + StorageUtil.GetIntValue(None, "aot_mq_day", 0))
EndFunction

Actor Function Sevrin()
	Return (GetAlias(2) as ReferenceAlias).GetActorReference()
EndFunction

ObjectReference Function Anchor()
	Return (GetAlias(10) as ReferenceAlias).GetReference()
EndFunction
