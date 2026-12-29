Scriptname AoT_MQ10 extends AoT_MQChapter
{Fase 19 etapa M5 (D800 to D808): chapter 1 of the main quest, "The Card That Kept Writing". Started by the dispatcher
(AoT_MQDispatch) in any hall once MQ00 is done, the rank is E or more and three days have passed. Aliases: 0 the player
(AoT_MQ10PlayerAlias), 1 the master of the hall the player stands in, 2 that master when it is Odric Venault, 3 Oddvar's
lantern and 4 the forged card (AoT_MQ10ItemAlias), 5 the body, 6 the register leaf, 7 the outer door of Kagrenzel.
Stages: 10 speak with a master, 20 search Kagrenzel (T1 gives Leaf 1), 30 in Kagrenzel, 40 the lantern taken, 50 the
card taken (from any stage 20 to 40), 100 the card shown to a master (T2 or T2b). The lantern and the body are placed
on the first entry into Kagrenzel at stage 20 or later, once per quest, never by the T1 fragment (D804). A light stands
by the body while the card is still on it (D2841), and a body placed by an older version at another spot is moved to
the spot of mainquest.json (D2842).}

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
Bool _lit = False
Bool _moving = False
ObjectReference _bodyLight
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
	MoveBody()
EndFunction

Function Loaded()
	{AoT_MQ10PlayerAlias, on each load: only a load inside Kagrenzel goes on to MoveBody, so a load anywhere else does
	not wait and writes no log.}
	If PlayerRef.GetCurrentLocation() != KagrenzelLocation || !PlayerRef.IsInInterior()
		Return
	EndIf
	MoveBody()
EndFunction

Function PlayerElsewhere()
	{AoT_MQDispatch, at the end of each loading screen and on each load outside a hall: inside Kagrenzel (the cell of the
	lower door) this is MoveBody. The upper door changes no location, so no other call comes for it. Anywhere else it
	returns at once, the dispatcher waits for this function.}
	Cell c = LowerDoor.GetParentCell()
	If !c || PlayerRef.GetParentCell() != c
		Return
	EndIf
	MoveBody()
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
	Actor body = MakeBody()
	ObjectReference card = None
	If body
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

Actor Function MakeBody()
	{The chapter's dead man, alive, at the spot of mainquest.json; returns once his 3D is loaded or after 3 s. He is
	killed by the caller, after the 3D, so he stays dressed.}
	Actor body = PlaceAt(DecoyBase, LowerDoor, "aot_mainq_mq10_corpse") as Actor
	If body
		Float t1 = Utility.GetCurrentRealTime()
		While !body.Is3DLoaded() && Utility.GetCurrentRealTime() - t1 < 3.0
			Utility.Wait(0.1)
		EndWhile
	EndIf
	Return body
EndFunction

Function MoveBody()
	{Each entry into Kagrenzel and each load there, while the card is on the body (stage 20 to 49). The location change
	comes before the cell is attached, so this waits up to 10 s for the body's cell to be attached and be the player's,
	then reads the quest again. One caller at a time gets to PutBody. With the player outdoors it returns without waiting:
	PlayerElsewhere comes once the player is inside.}
	Int s = GetStage()
	If !_placed || s < 20 || s >= 50 || !PlayerRef.IsInInterior()
		Return
	EndIf
	ObjectReference body = (GetAlias(5) as ReferenceAlias).GetReference()
	If !body
		Return
	EndIf
	Cell c = body.GetParentCell()
	Cell pc = PlayerRef.GetParentCell()
	Float t0 = Utility.GetCurrentRealTime()
	Int i = 0
	While i < 50 && !(c && c == pc && c.IsAttached())
		Utility.Wait(0.2)
		i += 1
		c = body.GetParentCell()
		pc = PlayerRef.GetParentCell()
	EndWhile
	Float waited = Utility.GetCurrentRealTime() - t0
	If !(c && c == pc && c.IsAttached())
		AoT_Core.Log("[AoT] MQ10: body not checked, body cell " + c + ", player cell " + pc + ", waited " + waited + " s")
		Return
	EndIf
	AoT_Core.Log("[AoT] MQ10: body cell ready, waited " + waited + " s")
	If _moving
		Return
	EndIf
	_moving = True
	PutBody()
	_moving = False
EndFunction

Function PutBody()
	{MoveBody, the body's cell being the player's: the light stands by the body, and a body more than 400 from the spot
	of mainquest.json is replaced there, with its light. A dead actor moved loses his clothes, so a new body is made,
	takes over the card and whatever else was put on the old one, and the old one is deleted. There is one card, never a
	copy: it goes from body to body, and if the player has it by then the old body stays. Moves no stage; running it
	again does nothing more.}
	Int s = GetStage()
	If s < 20 || s >= 50
		Return
	EndIf
	ObjectReference body = (GetAlias(5) as ReferenceAlias).GetReference()
	If !body || body.GetItemCount(ForgedCardBook) < 1
		Return
	EndIf
	LightBody()
	String path = AoT_MQ00.ConfigPath()
	If JsonUtil.FloatListCount(path, "aot_mainq_mq10_corpse") != 3
		Return
	EndIf
	Float ox = JsonUtil.FloatListGet(path, "aot_mainq_mq10_corpse", 0)
	Float oy = JsonUtil.FloatListGet(path, "aot_mainq_mq10_corpse", 1)
	Float oz = JsonUtil.FloatListGet(path, "aot_mainq_mq10_corpse", 2)
	Float x = body.GetPositionX()
	Float y = body.GetPositionY()
	Float z = body.GetPositionZ()
	Float dx = x - LowerDoor.GetPositionX() - ox
	Float dy = y - LowerDoor.GetPositionY() - oy
	Float dz = z - LowerDoor.GetPositionZ() - oz
	If dx * dx + dy * dy + dz * dz <= 160000.0
		Return
	EndIf
	Actor old = body as Actor
	Actor fresh = MakeBody()
	If !fresh
		Return
	EndIf
	If !fresh.Is3DLoaded()
		AoT_Core.Log("[AoT] MQ10: body not replaced, no 3D " + fresh)
		fresh.Disable()
		fresh.Delete()
		Return
	EndIf
	fresh.KillSilent()
	; the player may have taken the card while the new body was loading
	If GetStage() < 50 && old.GetItemCount(ForgedCardBook) > 0
		old.RemoveItem(ForgedCardBook, 1, True, fresh)
	EndIf
	If fresh.GetItemCount(ForgedCardBook) < 1
		AoT_Core.Log("[AoT] MQ10: body not replaced, the card left it at stage " + GetStage())
		fresh.Disable()
		fresh.Delete()
		Return
	EndIf
	(GetAlias(5) as ReferenceAlias).ForceRefTo(fresh)
	; what the new body does not already have was put on the old one
	Int extra = 0
	Int i = old.GetNumItems()
	While i > 0
		i -= 1
		Form f = old.GetNthForm(i)
		If f && f != ForgedCardBook
			Int n = old.GetItemCount(f) - fresh.GetItemCount(f)
			If n > 0
				old.RemoveItem(f, n, True, fresh)
				extra += n
			EndIf
		EndIf
	EndWhile
	old.Disable()
	old.Delete()
	body = fresh
	If _bodyLight
		_bodyLight.MoveTo(LowerDoor, JsonUtil.FloatListGet(path, "aot_mainq_mq10_light", 0), JsonUtil.FloatListGet(path, "aot_mainq_mq10_light", 1), JsonUtil.FloatListGet(path, "aot_mainq_mq10_light", 2), False)
	EndIf
	AoT_Core.Log("[AoT] MQ10: body moved from " + x as Int + " " + y as Int + " " + z as Int + " to " + body.GetPositionX() as Int + " " + body.GetPositionY() as Int + " " + body.GetPositionZ() as Int + ", distDoor " + body.GetDistance(LowerDoor) as Int + ", new " + body + ", card " + body.GetItemCount(ForgedCardBook) + ", extra items " + extra)
EndFunction

Function LightBody()
	{A lit vanilla light that cannot be picked up (LightSpellLightStatic), by the body and moved from the lower door by
	its own offset of mainquest.json (D2841). Once per quest, while the card is on the body. The claim has no call
	before it.}
	If _lit || !_placed || GetStage() >= 50
		Return
	EndIf
	If !(GetAlias(5) as ReferenceAlias).GetReference()
		Return
	EndIf
	_lit = True
	_bodyLight = PlaceAt(Game.GetFormFromFile(0x00072759, "Skyrim.esm"), LowerDoor, "aot_mainq_mq10_light")
	AoT_Core.Log("[AoT] MQ10: light by the body " + _bodyLight)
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
	If _bodyLight
		_bodyLight.Disable()
		_bodyLight.Delete()
		_bodyLight = None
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
