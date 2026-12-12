Scriptname AoT_MQ20 extends AoT_MQChapter
{Fase 19 etapa M6 (D810 to D816): chapter 2 of the main quest, "A Borrowed Seal". Started by the dispatcher (AoT_MQDispatch)
in any hall once MQ10 is done, the rank is D or more and two days have passed. Aliases: 0 the player, 1 Odric Venault when
the player stands in the Markarth hall, 2 Svala, 3 to 5 the Hushed, 6 the seal (quest object), 7 the orders, 8 the map
marker of Cliffside Retreat; every alias runs AoT_MQ20Alias. Stages: 10 show the card to Odric (the card is given again when
it was lost), 20 find the seal-seller (T2), 30 the ambush (the player enters Cliffside Retreat, or Svala loads), 40 Svala
dead, 50 the seal taken, 100 the seal returned (T3). The four are placed disabled on the trail when the marker's cell
attaches at stage 20 or later, once per quest, never by the T2 fragment (D813); they are enabled at stage 30.}

Actor Property PlayerRef Auto
Quest Property GuildMasters Auto
ActorBase Property OdricBase Auto
Book Property ForgedCardBook Auto
Location Property CliffsideLocation Auto
ActorBase Property SvalaBase Auto
ActorBase Property Hushed1Base Auto
ActorBase Property Hushed2Base Auto
ActorBase Property Hushed3Base Auto
Faction Property HushedFaction Auto
MiscObject Property Seal Auto
Book Property Orders Auto
Armor Property Signet Auto
Int Property Band = 2 Auto
Int Property HunterId = 0x06AD31 Auto

String Property MarkarthHold = "Markarth" AutoReadOnly

Bool _placed = False
Bool _placing = False
Bool _ready = False
Bool _ambush = False
Int _hall = -1
Int _tries = 0

Function Listen()
	{On a load inside the trail's cells the marker sends no attach: the cell is already attached.}
	If GetStage() >= 20 && GetStage() < 100
		ObjectReference m = (GetAlias(8) as ReferenceAlias).GetReference()
		If m && m.GetParentCell() && m.GetParentCell().IsAttached()
			MarkerAttached("load")
		EndIf
	EndIf
EndFunction

Function HallLoaded(Int aiHall, String asHold)
	If GetStage() < 10
		Int had = PlayerRef.GetItemCount(ForgedCardBook)
		If had < 1
			PlayerRef.AddItem(ForgedCardBook, 1)
		EndIf
		SetStage(10)
		SetObjectiveDisplayed(10)
		AoT_Core.Log("[AoT] MQ20: opens in " + asHold + ", card had " + had + " now " + PlayerRef.GetItemCount(ForgedCardBook))
	EndIf
	If GetStage() >= 100
		Return
	EndIf
	If asHold != MarkarthHold
		(GetAlias(1) as ReferenceAlias).Clear()
		Return
	EndIf
	_hall = aiHall
	_tries = 0
	FillOdric()
EndFunction

Function FillOdric()
	{The master of the Markarth hall in alias 1 when it is Odric; tried again once a second, ten times (as MQ10).}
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
			AoT_Core.Log("[AoT] MQ20: no master in hall " + _hall)
		EndIf
		Return
	EndIf
	Bool odric = m.GetActorBase() == OdricBase
	If odric
		(GetAlias(1) as ReferenceAlias).ForceRefTo(m)
	Else
		(GetAlias(1) as ReferenceAlias).Clear()
	EndIf
	AoT_Core.Log("[AoT] MQ20: master of hall " + _hall + " is " + m + ", odric " + odric + ", tries " + _tries)
EndFunction

Event OnUpdate()
	If GetStage() < 100
		FillOdric()
	EndIf
EndEvent

Function Act(Int aiAction)
	If aiAction == 20
		Ask()
	ElseIf aiAction == 21
		Return2()
	EndIf
EndFunction

Function Ask()
	{T2: Odric names Svala and the trail. Nothing is placed here (D813).}
	If GetStage() != 10
		Return
	EndIf
	SetObjectiveCompleted(10)
	SetStage(20)
	SetObjectiveDisplayed(20)
	AoT_Core.Log("[AoT] MQ20: ask, stage 20")
EndFunction

Function MarkerAttached(String asWhy)
	{AoT_MQ20Alias on alias 8: the marker's cell attached (asWhy cellattach, load3d or load). From stage 20 on, the four are
	placed once per quest; when the player is already in Cliffside Retreat the ambush follows.}
	Int s = GetStage()
	If s < 20 || s >= 100
		Return
	EndIf
	PlaceRefs(asWhy)
	If GetStage() == 20 && PlayerRef.IsInLocation(CliffsideLocation)
		Ambush("placed in location")
	EndIf
EndFunction

Function PlaceRefs(String asWhy)
	{Once per quest: Svala and the three Hushed, disabled, each moved by its offset of mainquest.json from the marker
	(D813); the seal (alias 6) and the orders (alias 7) in Svala's inventory. The claim has no call before it. The claim
	(_placed) only bars a second placing; _ready is set last, when the four are in their aliases, and is what Ambush asks
	for (D873).}
	If _placed
		AoT_Core.Log("[AoT] MQ20: place skipped (" + asWhy + "), already placed")
		Return
	EndIf
	_placed = True
	_placing = True
	ObjectReference mk = (GetAlias(8) as ReferenceAlias).GetReference()
	Actor sv = PlaceAt(SvalaBase, mk, "aot_mainq_mq20_svala", 2)
	PlaceAt(Hushed1Base, mk, "aot_mainq_mq20_hushed1", 3)
	PlaceAt(Hushed2Base, mk, "aot_mainq_mq20_hushed2", 4)
	PlaceAt(Hushed3Base, mk, "aot_mainq_mq20_hushed3", 5)
	ObjectReference sealRef = None
	ObjectReference ord = None
	If sv
		sealRef = mk.PlaceAtMe(Seal, 1, True, False)
		(GetAlias(6) as ReferenceAlias).ForceRefTo(sealRef)
		sv.AddItem(sealRef, 1, True)
		ord = mk.PlaceAtMe(Orders, 1, True, False)
		(GetAlias(7) as ReferenceAlias).ForceRefTo(ord)
		sv.AddItem(ord, 1, True)
	EndIf
	AoT_Core.Log("[AoT] MQ20: placed (" + asWhy + "), marker " + mk + " cell " + mk.GetParentCell() + ", seal " + sealRef + " orders " + ord + " in svala " + sv.GetItemCount(Seal) + " " + sv.GetItemCount(Orders))
	Actor hunter = HunterRef()
	Int i = 2
	While i <= 5
		Actor a = (GetAlias(i) as ReferenceAlias).GetActorReference()
		If a
			AoT_Core.Log("[AoT] MQ20: alias " + i + " " + a + " at " + a.GetPositionX() as Int + " " + a.GetPositionY() as Int + " " + a.GetPositionZ() as Int + ", distMarker " + a.GetDistance(mk) as Int + ", distHunter " + a.GetDistance(hunter) as Int + ", disabled " + a.IsDisabled())
		Else
			AoT_Core.Log("[AoT] MQ20: alias " + i + " empty")
		EndIf
		i += 1
	EndWhile
	_placing = False
	_ready = True
EndFunction

Bool Function IsReady()
	{True when the four are placed and in their aliases (D873). A save made before _ready existed has _placed and no
	_placing: it is ready when aliases 2 to 5 are all filled.}
	If _ready
		Return True
	EndIf
	If !_placed || _placing
		Return False
	EndIf
	If (GetAlias(2) as ReferenceAlias).GetReference() && (GetAlias(3) as ReferenceAlias).GetReference() && (GetAlias(4) as ReferenceAlias).GetReference() && (GetAlias(5) as ReferenceAlias).GetReference()
		_ready = True
		AoT_Core.Log("[AoT] MQ20: placed in an earlier save, the four filled, ready")
		Return True
	EndIf
	Return False
EndFunction

Actor Function PlaceAt(ActorBase akBase, ObjectReference akAnchor, String asKey, Int aiAlias)
	{akBase placed disabled and persistent at akAnchor, moved by the offset asKey (x, y, z, world axes), left disabled.}
	If !akBase || !akAnchor
		AoT_Core.Log("[AoT] MQ20: cannot place " + akBase + " at " + akAnchor)
		Return None
	EndIf
	String path = AoT_MQ00.ConfigPath()
	Actor r = akAnchor.PlaceAtMe(akBase, 1, True, True) as Actor
	If r
		r.MoveTo(akAnchor, JsonUtil.FloatListGet(path, asKey, 0), JsonUtil.FloatListGet(path, asKey, 1), JsonUtil.FloatListGet(path, asKey, 2), False)
		(GetAlias(aiAlias) as ReferenceAlias).ForceRefTo(r)
	EndIf
	Return r
EndFunction

Actor Function HunterRef()
	{The hunter of Cliffside Retreat, read for the log only: no property, so the ref is not made persistent (D813).}
	Return Game.GetFormFromFile(HunterId, "Skyrim.esm") as Actor
EndFunction

Function PlayerMoved(Location akNew)
	{AoT_MQ20Alias on alias 0: entering Cliffside Retreat at stage 20 is the ambush.}
	If akNew == CliffsideLocation && GetStage() == 20
		Ambush("location")
	EndIf
EndFunction

Function SvalaLoaded()
	{AoT_MQ20Alias on alias 2: Svala seen before stage 30 brings it forward.}
	If GetStage() == 20
		Ambush("svala loaded")
	EndIf
EndFunction

Function Ambush(String asWhy)
	{Stage 30: the four are enabled and go for the player. Once; needs the four placed and in their aliases (D873): an
	ambush that comes before that writes nothing and leaves the stage; the one that finishes the placing asks again.}
	If _ambush || GetStage() != 20
		Return
	EndIf
	If !IsReady()
		AoT_Core.Log("[AoT] MQ20: ambush (" + asWhy + ") waits, the four are not placed yet")
		Return
	EndIf
	_ambush = True
	SetObjectiveCompleted(20)
	SetStage(30)
	SetObjectiveDisplayed(30)
	Actor hunter = HunterRef()
	Int i = 2
	While i <= 5
		Actor a = (GetAlias(i) as ReferenceAlias).GetActorReference()
		If a
			a.Enable()
			a.StartCombat(PlayerRef)
			AoT_Core.Log("[AoT] MQ20: ambush alias " + i + " " + a + " hushed " + a.IsInFaction(HushedFaction) + ", hunter " + hunter + ", reaction player " + a.GetFactionReaction(PlayerRef) + " hunter " + a.GetFactionReaction(hunter) + ", dead " + a.IsDead())
		EndIf
		i += 1
	EndWhile
	AoT_Core.Log("[AoT] MQ20: ambush (" + asWhy + "), stage 30")
EndFunction

Function SvalaDied()
	{AoT_MQ20Alias on alias 2: Svala dead is stage 40.}
	Int s = GetStage()
	If s >= 20 && s < 40
		CloseUpTo(30)
		SetStage(40)
		SetObjectiveDisplayed(40)
		AoT_Core.Log("[AoT] MQ20: svala dead at stage " + s)
	EndIf
EndFunction

Function SealMoved(ObjectReference akNewContainer)
	{AoT_MQ20Alias on alias 6: the seal in the player's inventory is stage 50.}
	Int s = GetStage()
	If akNewContainer == PlayerRef && s >= 20 && s < 50
		CloseUpTo(40)
		SetStage(50)
		SetObjectiveDisplayed(50)
		AoT_Core.Log("[AoT] MQ20: seal taken at stage " + s)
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

Function Return2()
	{T3: the seal goes back to Odric. The ring, the Markarth key and the gold of the fees already paid (D815), the
	history, the points, the keys and the end. The stage moves first, so the line pays once. The four bodies are
	released (D816); the orders stay with the player.}
	If GetStage() != 50 || PlayerRef.GetItemCount(Seal) < 1
		Return
	EndIf
	SetObjectiveCompleted(50)
	SetStage(100)
	ReferenceAlias sa = GetAlias(6) as ReferenceAlias
	ObjectReference sealRef = sa.GetReference()
	sa.Clear()
	PlayerRef.RemoveItem(Seal, PlayerRef.GetItemCount(Seal), True)
	If sealRef
		sealRef.Delete()
	EndIf
	PlayerRef.AddItem(Signet, 1)
	Int before = AoT_Attendant.FeeForBand(Band, MarkarthHold)
	StorageUtil.SetIntValue(None, "aot_mq_markarth", 1)
	Int gold = RefundPaid()
	AoT_Card.AddHistory("$AoT_Hist_MQ20_Seal")
	Int given = AoT_Core.AdjustPoints(AoT_Core.PointsForBand(Band))
	StorageUtil.SetIntValue(None, "aot_mq_chapter", 3)
	StorageUtil.SetIntValue(None, "aot_mq_day", AoT_MQDispatch.Today())
	(GetAlias(7) as ReferenceAlias).Clear()
	Int i = 2
	While i <= 5
		ReferenceAlias ra = GetAlias(i) as ReferenceAlias
		ObjectReference r = ra.GetReference()
		ra.Clear()
		If r
			r.Delete()
		EndIf
		i += 1
	EndWhile
	AoT_Attendant.SyncGlobals()
	CompleteQuest()
	AoT_Core.Log("[AoT] MQ20: done, seal " + PlayerRef.GetItemCount(Seal) + ", signet " + PlayerRef.GetItemCount(Signet) + ", orders " + PlayerRef.GetItemCount(Orders) + ", markarth " + StorageUtil.GetIntValue(None, "aot_mq_markarth", 0) + ", fee band " + Band + " in Markarth " + before + " -> " + AoT_Attendant.FeeForBand(Band, MarkarthHold) + ", gold " + gold + ", points " + given + ", day " + StorageUtil.GetIntValue(None, "aot_mq_day", 0))
EndFunction

Int Function RefundPaid()
	{D815: a player who has already paid every band with a fee gets, once, the Markarth share of what was paid: the sum,
	band by band, of the fee anywhere minus the fee in Markarth with the key. Nothing when one band with a fee is unpaid.}
	If StorageUtil.GetIntValue(None, "aot_mq_markarth_refund", 0) != 0
		Return 0
	EndIf
	Int sum = 0
	Int n = 0
	Int b = 1
	While b <= AoT_Core.MaxBand()
		Int fee = AoT_Attendant.FeeForBand(b)
		If fee > 0
			If !AoT_Core.IsBandPaid(b)
				AoT_Core.Log("[AoT] MQ20: refund none, band " + b + " unpaid")
				Return 0
			EndIf
			sum += fee - AoT_Attendant.FeeForBand(b, MarkarthHold)
			n += 1
		EndIf
		b += 1
	EndWhile
	StorageUtil.SetIntValue(None, "aot_mq_markarth_refund", 1)
	If sum > 0
		PlayerRef.AddItem(Game.GetForm(0x0000000F), sum)
	EndIf
	AoT_Core.Log("[AoT] MQ20: refund " + sum + " for " + n + " paid bands")
	Return sum
EndFunction
