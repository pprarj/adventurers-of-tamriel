Scriptname AoT_MQ10 extends AoT_MQChapter
{Fase 19 etapa M5 (D800 to D808): chapter 1 of the main quest, "The Card That Kept Writing". Started by the dispatcher
(AoT_MQDispatch) in any hall once MQ00 is done, the rank is E or more and three days have passed. Aliases: 0 the player
(AoT_MQ10PlayerAlias), 1 the master of the hall the player stands in, 2 that master when it is Odric Venault, 3 Oddvar's
lantern and 4 the forged card (AoT_MQ10ItemAlias), 5 the body, 6 the register leaf, 7 the outer door of Kagrenzel.
Stages: 10 speak with a master, 20 search Kagrenzel (T1 gives Leaf 1), 30 in Kagrenzel, 40 the lantern taken, 50 the
card taken (from any stage 20 to 40), 100 the card shown to a master (T2 or T2b). The lantern and the body are placed
on the first entry into Kagrenzel at stage 20 or later, once per quest, never by the T1 fragment (D804).}

Actor Property PlayerRef Auto
AoT_MQ00 Property MQ00 Auto
Quest Property GuildMasters Auto
ActorBase Property OdricBase Auto
Location Property KagrenzelLocation Auto
ObjectReference Property Orb Auto
ObjectReference Property LowerDoor Auto
Light Property LanternLight Auto
ActorBase Property DecoyBase Auto
Book Property ForgedCardBook Auto
Book Property Leaf1 Auto
Book Property Leaf2 Auto
Int Property CrystalLevel = 2 Auto
Int Property Band = 1 Auto

Bool _placed = False
Int _hall = -1
Int _tries = 0

Function HallLoaded(Int aiHall, String asHold)
	If GetStage() < 10
		; stage 0: Oddvar is gone from his hall before the chapter opens (he leaves only after MQ00's end)
		ObjectReference o = (MQ00.GetAlias(1) as ReferenceAlias).GetReference()
		MQ00.Leave(o)
		Bool off = False
		If o
			off = o.IsDisabled()
		EndIf
		AoT_Core.Log("[AoT] MQ10: opens in " + asHold + ", oddvar " + o + " disabled " + off)
		SetStage(10)
		SetObjectiveDisplayed(10)
	EndIf
	If GetStage() >= 100
		Return
	EndIf
	_hall = aiHall
	_tries = 0
	FillMaster()
EndFunction

Function FillMaster()
	{The master of the hall in alias 1, and in alias 2 when it is Odric. The master is born on the same arrival, so an
	empty hall alias is tried again once a second, ten times.}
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
			AoT_Core.Log("[AoT] MQ10: no master in hall " + _hall)
		EndIf
		Return
	EndIf
	(GetAlias(1) as ReferenceAlias).ForceRefTo(m)
	Bool odric = m.GetActorBase() == OdricBase
	If odric
		(GetAlias(2) as ReferenceAlias).ForceRefTo(m)
	Else
		(GetAlias(2) as ReferenceAlias).Clear()
	EndIf
	AoT_Core.Log("[AoT] MQ10: master of hall " + _hall + " is " + m + ", odric " + odric + ", tries " + _tries)
EndFunction

Event OnUpdate()
	If GetStage() < 100
		FillMaster()
	EndIf
EndEvent

Function Act(Int aiAction)
	If aiAction == 10
		Search()
	ElseIf aiAction == 11
		Report()
	EndIf
EndFunction

Function Search()
	{T1: the master gives the leaf and sends the player to Kagrenzel.}
	If GetStage() != 10
		Return
	EndIf
	SetObjectiveCompleted(10)
	SetStage(20)
	GiveLeaf(Leaf1, None)
	SetObjectiveDisplayed(20)
	AoT_Core.Log("[AoT] MQ10: search, leaf 1 " + PlayerRef.GetItemCount(Leaf1))
EndFunction

Function GiveLeaf(Book akLeaf, Book akOld)
	{The leaf in alias 6, a quest item; akOld leaves the inventory first.}
	ReferenceAlias a = GetAlias(6) as ReferenceAlias
	ObjectReference old = a.GetReference()
	If akOld
		a.Clear()
		PlayerRef.RemoveItem(akOld, PlayerRef.GetItemCount(akOld), True)
		If old
			old.Delete()
		EndIf
	EndIf
	ObjectReference r = PlayerRef.PlaceAtMe(akLeaf, 1, True, False)
	a.ForceRefTo(r)
	PlayerRef.AddItem(r, 1, True)
EndFunction

Function PlayerMoved(Location akNew)
	{AoT_MQ10PlayerAlias: the first entry into Kagrenzel from stage 20 on places the refs; at 20 it is stage 30.}
	Int s = GetStage()
	If akNew != KagrenzelLocation || s < 20 || s >= 100
		Return
	EndIf
	PlaceRefs()
	If GetStage() == 20
		SetObjectiveCompleted(20)
		SetStage(30)
		SetObjectiveDisplayed(30)
		AoT_Core.Log("[AoT] MQ10: in Kagrenzel, stage 30")
	EndIf
EndFunction

Function PlaceRefs()
	{Once per quest: the lit lantern by the orb and the body by the lower door, each moved by its offset of
	mainquest.json (D804); the forged card in the body's inventory. The claim has no call before it.}
	If _placed
		Return
	EndIf
	_placed = True
	Cell c = LowerDoor.GetParentCell()
	Float t0 = Utility.GetCurrentRealTime()
	While c && !c.IsAttached() && Utility.GetCurrentRealTime() - t0 < 5.0
		Utility.Wait(0.2)
	EndWhile
	Bool attached = False
	If c
		attached = c.IsAttached()
	EndIf
	Float waited = Utility.GetCurrentRealTime() - t0
	ObjectReference lantern = PlaceAt(LanternLight, Orb, "aot_mainq_mq10_lantern")
	(GetAlias(3) as ReferenceAlias).ForceRefTo(lantern)
	Actor body = PlaceAt(DecoyBase, LowerDoor, "aot_mainq_mq10_corpse") as Actor
	ObjectReference card = None
	If body
		Float t1 = Utility.GetCurrentRealTime()
		While !body.Is3DLoaded() && Utility.GetCurrentRealTime() - t1 < 3.0
			Utility.Wait(0.1)
		EndWhile
		card = body.PlaceAtMe(ForgedCardBook, 1, True, False)
		(GetAlias(4) as ReferenceAlias).ForceRefTo(card)
		body.AddItem(card, 1, True)
		body.KillSilent()
		(GetAlias(5) as ReferenceAlias).ForceRefTo(body)
	EndIf
	AoT_Core.Log("[AoT] MQ10: placed, cell " + c + " attached " + attached + " after " + waited + " s")
	If lantern
		AoT_Core.Log("[AoT] MQ10: lantern " + lantern + " at " + lantern.GetPositionX() as Int + " " + lantern.GetPositionY() as Int + " " + lantern.GetPositionZ() as Int + ", distOrb " + lantern.GetDistance(Orb) as Int)
	EndIf
	If body
		AoT_Core.Log("[AoT] MQ10: body " + body + " at " + body.GetPositionX() as Int + " " + body.GetPositionY() as Int + " " + body.GetPositionZ() as Int + ", distDoor " + body.GetDistance(LowerDoor) as Int + ", dead " + body.IsDead() + ", card " + card + " " + body.GetItemCount(ForgedCardBook))
	EndIf
EndFunction

ObjectReference Function PlaceAt(Form akBase, ObjectReference akAnchor, String asKey)
	{akBase placed disabled and persistent at akAnchor, moved by the offset asKey (x, y, z, world axes), enabled.}
	If !akBase || !akAnchor
		AoT_Core.Log("[AoT] MQ10: cannot place " + akBase + " at " + akAnchor)
		Return None
	EndIf
	String path = AoT_MQ00.ConfigPath()
	ObjectReference r = akAnchor.PlaceAtMe(akBase, 1, True, True)
	If r
		r.MoveTo(akAnchor, JsonUtil.FloatListGet(path, asKey, 0), JsonUtil.FloatListGet(path, asKey, 1), JsonUtil.FloatListGet(path, asKey, 2), False)
		r.Enable()
	EndIf
	Return r
EndFunction

Function ItemMoved(ReferenceAlias akAlias, ObjectReference akNewContainer)
	{AoT_MQ10ItemAlias: the lantern (alias 3) or the card (alias 4) went into a container.}
	If akNewContainer != PlayerRef
		Return
	EndIf
	Int s = GetStage()
	If akAlias == GetAlias(3) as ReferenceAlias
		If s >= 20 && s < 40
			CloseUpTo(30)
			SetStage(40)
			SetObjectiveDisplayed(40)
			AoT_Core.Log("[AoT] MQ10: lantern taken at stage " + s)
		EndIf
	ElseIf akAlias == GetAlias(4) as ReferenceAlias
		If s >= 20 && s < 50
			CloseUpTo(40)
			SetStage(50)
			SetObjectiveDisplayed(50)
			AoT_Core.Log("[AoT] MQ10: card taken at stage " + s)
		EndIf
	EndIf
EndFunction

Function CloseUpTo(Int aiLast)
	{Every objective from 20 to aiLast that is shown and open is completed.}
	Int i = 20
	While i <= aiLast
		If IsObjectiveDisplayed(i) && !IsObjectiveCompleted(i)
			SetObjectiveCompleted(i)
		EndIf
		i += 10
	EndWhile
EndFunction

Function Report()
	{T2 or T2b: the card is shown. Leaf 2 replaces Leaf 1, the lantern is the player's (given when it was never
	taken, and the one in Kagrenzel goes), the body goes, the card stays with the player as a common item; then the
	reward, the keys and the end. The stage moves first, so the line pays once.}
	If GetStage() != 50 || PlayerRef.GetItemCount(ForgedCardBook) < 1
		Return
	EndIf
	SetObjectiveCompleted(50)
	SetStage(100)
	GiveLeaf(Leaf2, Leaf1)
	ReferenceAlias la = GetAlias(3) as ReferenceAlias
	ObjectReference l = la.GetReference()
	Bool had = PlayerRef.GetItemCount(LanternLight) > 0
	la.Clear()
	If !had
		If l
			l.Disable()
			l.Delete()
		EndIf
		PlayerRef.AddItem(LanternLight, 1)
	EndIf
	ReferenceAlias ba = GetAlias(5) as ReferenceAlias
	ObjectReference body = ba.GetReference()
	ba.Clear()
	If body
		body.Disable()
		body.Delete()
	EndIf
	(GetAlias(4) as ReferenceAlias).Clear()
	MiscObject crystal = AoT_Crystals.Crystal(CrystalLevel, False)
	If crystal
		PlayerRef.AddItem(crystal, 1)
	EndIf
	AoT_Card.AddHistory("$AoT_Hist_MQ10_Missing")
	Int given = AoT_Core.AdjustPoints(AoT_Core.PointsForBand(Band))
	StorageUtil.SetIntValue(None, "aot_mq_chapter", 2)
	StorageUtil.SetIntValue(None, "aot_mq_day", AoT_MQDispatch.Today())
	CompleteQuest()
	AoT_Core.Log("[AoT] MQ10: done, lantern had " + had + " now " + PlayerRef.GetItemCount(LanternLight) + ", leaf2 " + PlayerRef.GetItemCount(Leaf2) + " leaf1 " + PlayerRef.GetItemCount(Leaf1) + ", crystal " + crystal + ", points " + given + ", day " + StorageUtil.GetIntValue(None, "aot_mq_day", 0))
EndFunction
