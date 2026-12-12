Scriptname AoT_MQ50 extends AoT_MQChapter
{Fase 19 etapa M9 (D927 to D939): chapter 5 of the main quest, "The Choir Below", stages 10 to 50. Started by the
dispatcher (AoT_MQDispatch) in any hall once MQ40 is done (aot_mq_chapter 5) and the rank is A or more, with no lock.
Aliases: 0 the player, 1 Cassius (from alias 8 of AoT_GuildMasters), 2 Oddvar, 3 Merel, 4 to 6 the Hushed of the
chamber, 7 and 8 the Hushed of dead-end 8, 9 to 12 the automata, 13 to 15 the echoes, 16 Sevrin's echo, 17 the First
Stone, 18 Merel's Ring, 19 the Solitude master door, 20 Halvard, 21 to 23 the resonators; aliases 0, 1, 2, 4, 5, 6, 17
and 21 to 23 run AoT_MQ50Alias.
Stages: 10 the room to open; 20 Cassius heard (HC10); 25 the stone to touch (T2); 30 the First Stone touched, the player
in Vardnchuz; 40 the echo room reached; 45 the lantern given (T4); 48 the chamber reached; 50 the three Hushed dead.
The room opens on a load of the Solitude hall with the key (plan A, f19-sg3): the door unlocks, the First Stone is put
once, and Cassius goes to the room. The hall marks him as moved by the main quest (aot_mq_moved, D928), so the reposition
of the guild masters leaves him where this script puts him. Vardnchuz is filled once, at the first touch of the stone,
on the markers of etapa M8; the triggers of 40 and 48 are distances read once a second while the player is in the cell.
Etapa M10 (D941 to D955), stages 60 to 130: 60 Cassius fought (T6) and the resonators to silence, 61 and 62 one and two
silenced, 63 the third (the collapse: Cassius dies, Oddvar comes to the chamber); 70 Cassius gone with Merel's ring (T7);
80 Cassius gives the Choir up (T8, Oddvar to the chamber); 63 and 80 pass to 91 and 93 by a 30 s timer, never by the
Hello (V9). 91 to 93 the player, Halvard (his hall marked moved, D928) and at 92 Oddvar in the Solitude room; T12 is the
end: 110 Break, 120 Exchange, 130 Keep; 121 Oddvar at the Reachwind camp (V36). From 130, a hall load writes "Walked."
on the card at most once every 7 days.
Etapa M11 (D956 to D970): the end (110, 120, 130) unlocks the nine master doors and sets RoomsOpen, the global of the
missions plugin that hides the D288 room topic; from 110 a hall load unlocks that hall's door again if it is locked and
puts the hall's master in alias 24 (HallMaster), who answers T14.}

Actor Property PlayerRef Auto
Quest Property GuildMasters Auto
ActorBase Property CassiusBase Auto
Keyword Property MasterKeyword Auto
ActorBase Property OddvarBase Auto
ActorBase Property MerelBase Auto
ActorBase Property PetroniaBase Auto
ActorBase Property EchoBase Auto
ActorBase Property SevrinBase Auto
ActorBase Property Hushed1Base Auto
ActorBase Property Hushed2Base Auto
ActorBase Property Hushed3Base Auto
Form Property SpiderBase Auto
Form Property SphereBase Auto
Key Property SolitudeKey Auto
Light Property Lantern Auto
Armor Property MerelRing Auto
Activator Property FirstStoneBase Auto
FormList Property Spots Auto
FormList Property LightSets Auto
ObjectReference Property Door910 Auto
Cell Property VardnCell Auto
Location Property VardnLocation Auto
; etapa M10
ActorBase Property HalvardBase Auto
Faction Property HushedFaction Auto
Activator Property ResonatorBase Auto
; Fase 19 etapa V (D1064): the Ever-Lit Lantern is worn at the hip, as the spare one
Armor Property EverLitWorn Auto
Armor Property ScorchedCard Auto
Spell Property HearChoir Auto
Book Property Leaf4 Auto
Book Property PageBreak Auto
Book Property PageExchange Auto
Book Property PageKeep Auto
Quest Property MQ10 Auto
ObjectReference Property CampMarker Auto
; etapa M11
GlobalVariable Property RoomsOpen Auto
Int Property Band = 5 Auto

String Property DoorPlugin = "AdventurersOfTamriel_Interiors3.esp" AutoReadOnly
Int Property DoorId = 0x00098B AutoReadOnly
String Property MovedKey = "aot_mq_moved" AutoReadOnly
Float Property TriggerRadius = 256.0 AutoReadOnly
Float Property TimerSeconds = 30.0 AutoReadOnly
String Property WalkedKey = "aot_mq_walked_day" AutoReadOnly
Int Property WalkDays = 7 AutoReadOnly

; the order of Spots (FLST AoT_MQ50Spots, data mq50.spots)
Int Property SpotArrival = 0 AutoReadOnly
Int Property SpotOddvar = 11 AutoReadOnly
Int Property SpotTrigger40 = 12 AutoReadOnly
Int Property SpotAlcove = 13 AutoReadOnly
Int Property SpotTrigger48 = 14 AutoReadOnly
Int Property SpotCassius = 15 AutoReadOnly
Int Property SpotResonator1 = 19 AutoReadOnly
Int Property SpotOddvarChamber = 22 AutoReadOnly

Bool _stone = False
Bool _placed = False
Bool _going = False
Bool _polling = False
Bool _resonators = False
Int _silent = 0
Int _hmHall = -1
Int _hmTries = 0
Bool _lanterning = False
Bool _oddvarGoing = False

; ---------------------------------------------------------------- the dispatcher

Function Listen()
	{On the start and on each load of a save where the chapter runs: Cassius in his alias, on the point of the stage
	(the room or the chamber), and from 30 the state of Vardnchuz taken up again (V25). Etapa M16 (D1021): the birth of a
	guild master (AoT_MasterBorn) is listened for here.}
	RegisterForModEvent("AoT_MasterBorn", "OnMasterBorn")
	Int s = GetStage()
	If s < 10
		Return
	EndIf
	If s >= 60
		Later("listen")
		Return
	EndIf
	FillCassius("listen")
	If s < 30
		If _stone
			RoomPoint("listen")
		EndIf
	Else
		Resume("load")
	EndIf
EndFunction

Function HallLoaded(Int aiHall, String asHold)
	If GetStage() < 10
		SetStage(10)
		SetObjectiveDisplayed(10)
		AoT_Core.Log("[AoT] MQ50: opens in " + asHold + ", chapter " + StorageUtil.GetIntValue(None, "aot_mq_chapter", 0) + ", rank " + AoT_Core.GetAdventurerRank(PlayerRef) + ", key " + PlayerRef.GetItemCount(SolitudeKey))
	EndIf
	Int s = GetStage()
	If s >= 110
		OddvarAway("hall " + asHold)
		If asHold != "Solitude"
			ReleaseHalvard("hall " + asHold)
		EndIf
		ReopenRoom(asHold)
		FillHallMaster(aiHall)
		If s >= 130
			Walked()
			AsvildLeaves("hall " + asHold)
		EndIf
		Return
	EndIf
	If s >= 60
		Return
	EndIf
	FillCassius("hall " + asHold)
	If asHold == "Solitude" && s < 30
		OpenRoom(aiHall)
	EndIf
EndFunction

Function Act(Int aiAction)
	If aiAction == 50
		Heard()
	ElseIf aiAction == 51
		Sent()
	ElseIf aiAction == 52
		GiveLantern()
	ElseIf aiAction == 53
		GiveRing()
	ElseIf aiAction == 54
		Confront()
	ElseIf aiAction == 55
		FreeMerel()
	ElseIf aiAction == 56
		GiveUp()
	ElseIf aiAction == 57
		End()
	ElseIf aiAction == 58
		GiveScorched()
	EndIf
EndFunction

Function PlayerElsewhere()
	{From 110: Halvard is released once the player is out of the halls (D945).}
	If GetStage() >= 110
		OddvarAway("elsewhere")
		ReleaseHalvard("elsewhere")
		_hmHall = -1
		(GetAlias(24) as ReferenceAlias).Clear()
	EndIf
EndFunction

; ---------------------------------------------------------------- Cassius and the room (10 to 29)

Int Function SolitudeHall()
	{The row of Solitude in halls.json, and so alias SolitudeHall() + 1 of AoT_GuildMasters.}
	Return JsonUtil.StringListFind(AoT_Attendant.HallsPath(), "aot_hall_holds", "Solitude")
EndFunction

Function FillCassius(String asWhy)
	{Alias 1 from the master alias of Solitude, when the actor there is Cassius's base (Petronia, later, is not).}
	Actor c = Cassius()
	If c
		Return
	EndIf
	Int h = SolitudeHall()
	ReferenceAlias src = None
	If h >= 0 && GuildMasters
		src = GuildMasters.GetAlias(h + 1) as ReferenceAlias
	EndIf
	Actor m = None
	If src
		m = src.GetActorReference()
	EndIf
	If m && m.GetActorBase() == CassiusBase
		(GetAlias(1) as ReferenceAlias).ForceRefTo(m)
	EndIf
	AoT_Core.Log("[AoT] MQ50: Cassius (" + asWhy + ") hall " + h + ", master " + m + ", alias " + Cassius())
EndFunction

Event OnMasterBorn(String asEventName, String asStrArg, Float afNumArg, Form akSender)
	{Fase 19 etapa M16 (D1021): AoT_GuildMasterPlayerAlias tells each birth of a guild master once it stands on its
	point. On the first load of the Solitude hall the dispatcher's HallLoaded may run before that master exists: FillCassius
	read no master and nothing called it again until the next load, so alias 1 stayed empty (f19-residual-c1,
	f19-m10-preparo). From 10 to 59, with alias 1 empty, the birth in the Solitude hall fills it and puts Cassius on the
	point of the stage, as the HallLoaded of that load would have.}
	Int s = GetStage()
	If s < 10 || s >= 60 || afNumArg as Int != SolitudeHall() || Cassius()
		Return
	EndIf
	FillCassius("born")
	If !Cassius()
		Return
	EndIf
	If s < 30
		If _stone
			RoomPoint("born")
		EndIf
	Else
		ChamberPoint("born")
	EndIf
EndEvent

Function OpenRoom(Int aiHall)
	{Stage 10 to 29, the Solitude hall loaded (plan A, f19-sg3): with the key, the master door unlocks (resolved by
	GetFormFromFile, the ref is not persistent), Solitude is marked as moved by the main quest, the First Stone is put
	once and Cassius goes to the room. Without the key, nothing.}
	Int keys = PlayerRef.GetItemCount(SolitudeKey)
	ObjectReference rd = Game.GetFormFromFile(DoorId, DoorPlugin) as ObjectReference
	If keys < 1 || !rd
		String st = "none"
		If rd
			st = "locked " + rd.IsLocked()
		EndIf
		AoT_Core.Log("[AoT] MQ50: Solitude at stage " + GetStage() + ", key " + keys + ", door " + rd + " " + st + ", room not opened")
		Return
	EndIf
	Bool was = rd.IsLocked()
	rd.Lock(False)
	(GetAlias(19) as ReferenceAlias).ForceRefTo(rd)
	Mark(SolitudeHall(), "room")
	PlaceStone(rd)
	RoomPoint("hall")
	AoT_Core.Log("[AoT] MQ50: room open at stage " + GetStage() + ", hall " + aiHall + ", door " + rd + " locked " + was + " -> " + rd.IsLocked() + ", stone " + Stone())
EndFunction

Function Mark(Int h, String asWhy)
	{D928: hall h's master is the main quest's to place; AoT_GuildMasterPlayerAlias.Repose and Hold read it.}
	If h < 0
		Return
	EndIf
	StorageUtil.IntListAdd(None, MovedKey, h, False)
	AoT_Core.Log("[AoT] MQ50: hall " + h + " marked moved (" + asWhy + "), " + MovedKey + " has " + StorageUtil.IntListHas(None, MovedKey, h) + ", count " + StorageUtil.IntListCount(None, MovedKey))
EndFunction

Function PlaceStone(ObjectReference akDoor)
	{Once per quest (D929): the First Stone, persistent, moved by aot_mainq_mq50_stone (x, y, z on world axes, heading)
	from the master door; alias 17. The claim has no call before it.}
	If _stone
		AoT_Core.Log("[AoT] MQ50: stone skipped, already placed " + Stone())
		Return
	EndIf
	_stone = True
	String path = AoT_MQ00.ConfigPath()
	String k = "aot_mainq_mq50_stone"
	ObjectReference r = akDoor.PlaceAtMe(FirstStoneBase, 1, True, False)
	r.MoveTo(akDoor, JsonUtil.FloatListGet(path, k, 0), JsonUtil.FloatListGet(path, k, 1), JsonUtil.FloatListGet(path, k, 2), False)
	r.SetAngle(0.0, 0.0, JsonUtil.FloatListGet(path, k, 3))
	(GetAlias(17) as ReferenceAlias).ForceRefTo(r)
	AoT_Core.Log("[AoT] MQ50: stone placed " + r + " at " + r.GetPositionX() as Int + " " + r.GetPositionY() as Int + " " + r.GetPositionZ() as Int + ", distDoor " + r.GetDistance(akDoor) as Int + ", cell " + r.GetParentCell() + ", door cell " + akDoor.GetParentCell())
EndFunction

Function RoomPoint(String asWhy)
	{Cassius's wait point in the room: the hold marker of Solitude (AoT_HoldMarker, D922) moved to the First Stone plus
	aot_mainq_mq50_room, Cassius linked to it (the alias package and the default package hold him there) and, when not
	near it, moved onto it.}
	Actor c = Cassius()
	ObjectReference st = Stone()
	If !c || !st
		AoT_Core.Log("[AoT] MQ50: room point (" + asWhy + ") skipped, cassius " + c + ", stone " + st)
		Return
	EndIf
	String path = AoT_MQ00.ConfigPath()
	String k = "aot_mainq_mq50_room"
	ObjectReference p = AoT_HoldMarker.Get(AoT_HoldMarker.MasterSlot(SolitudeHall()))
	If p
		p.MoveTo(st, JsonUtil.FloatListGet(path, k, 0), JsonUtil.FloatListGet(path, k, 1), JsonUtil.FloatListGet(path, k, 2), False)
		p.SetAngle(0.0, 0.0, JsonUtil.FloatListGet(path, k, 3))
	EndIf
	PutOn(c, p, asWhy, "room")
EndFunction

Function ChamberPoint(String asWhy)
	{From stage 30: Cassius's wait point is the marker M_Cassius of the chamber (room 11).}
	Actor c = Cassius()
	ObjectReference spot = Spot(SpotCassius)
	ObjectReference p = AoT_HoldMarker.Get(AoT_HoldMarker.MasterSlot(SolitudeHall()))
	If !c || !spot
		AoT_Core.Log("[AoT] MQ50: chamber point (" + asWhy + ") skipped, cassius " + c + ", spot " + spot)
		Return
	EndIf
	If p
		p.MoveTo(spot)
	EndIf
	PutOn(c, p, asWhy, "chamber")
EndFunction

Function PutOn(Actor akC, ObjectReference akP, String asWhy, String asWhere)
	PutActor(akC, akP, asWhy, asWhere, "Cassius")
EndFunction

Function PutActor(Actor akC, ObjectReference akP, String asWhy, String asWhere, String asWho)
	{The actor on the marker (moved there when not within 128), linked to it, the package evaluated; one log line.}
	Keyword k = Game.GetFormFromFile(0x0AA90E, "Skyrim.esm") as Keyword
	Int before = -1
	If akP && akC.GetParentCell() == akP.GetParentCell()
		before = akC.GetDistance(akP) as Int
	EndIf
	If akP && (before < 0 || before > 128)
		akC.MoveTo(akP)
	EndIf
	Int r = 0
	If akP && k
		r = AoT_HoldMarker.Link(akC, akP, k)
	EndIf
	akC.EvaluatePackage()
	String d = ""
	ObjectReference rd = Game.GetFormFromFile(DoorId, DoorPlugin) as ObjectReference
	If rd && akC.GetParentCell() == rd.GetParentCell()
		d = ", distDoor " + akC.GetDistance(rd) as Int
	EndIf
	If Stone() && akC.GetParentCell() == Stone().GetParentCell()
		d += ", distStone " + akC.GetDistance(Stone()) as Int
	EndIf
	AoT_Core.Log("[AoT] MQ50: " + asWho + " to the " + asWhere + " (" + asWhy + ") stage " + GetStage() + ", marker " + akP + ", distPoint " + before + " -> " + akC.GetDistance(akP) as Int + ", link " + r + ", cell " + akC.GetParentCell() + d)
EndFunction

Function CassiusLoaded()
	{AoT_MQ50Alias on alias 1: each load of Cassius puts him back on the point of the stage; the reposition of the
	guild masters leaves him alone while his hall is marked (D928).}
	Int s = GetStage()
	If s >= 10 && s < 30 && _stone
		RoomPoint("onload")
	ElseIf s >= 30 && s < 60
		ChamberPoint("onload")
	EndIf
EndFunction

Function Heard()
	{HC10: stage 20 when still below 20 (A.5). The Hello speaks; T1 and T2 do not need it (V9).}
	Int s = GetStage()
	If s >= 10 && s < 20
		SetObjectiveCompleted(10)
		SetStage(20)
		SetObjectiveDisplayed(20)
	EndIf
	AoT_Core.Log("[AoT] MQ50: HC10 at stage " + s + ", now " + GetStage())
EndFunction

Function Sent()
	{T2: stage 25, touch the stone.}
	Int s = GetStage()
	If s < 10 || s >= 25
		Return
	EndIf
	SetObjectiveCompleted(10)
	If IsObjectiveDisplayed(20)
		SetObjectiveCompleted(20)
	EndIf
	SetStage(25)
	SetObjectiveDisplayed(25)
	AoT_Core.Log("[AoT] MQ50: T2 at stage " + s + ", stage 25")
EndFunction

; ---------------------------------------------------------------- the First Stone and Vardnchuz (30 to 50)

Function StoneActivated(ObjectReference akActionRef)
	{AoT_MQ50Alias on alias 17. At 25: stage 30 and into Vardnchuz. From 30 to 59, the player is taken back to the point
	of the stage (the player left the cell some other way). Below 25, nothing.}
	If akActionRef != PlayerRef
		Return
	EndIf
	Int s = GetStage()
	If s < 25 || s >= 60
		AoT_Core.Log("[AoT] MQ50: stone touched at stage " + s + ", nothing")
		Return
	EndIf
	If s == 25
		SetObjectiveCompleted(25)
		SetStage(30)
		SetObjectiveDisplayed(30)
	EndIf
	GoIn("stone at " + s)
EndFunction

Function GoIn(String asWhy)
	{Fade, Vardnchuz filled (once), Cassius to the chamber, the player moved to the point of the stage.}
	If _going
		Return
	EndIf
	_going = True
	PlaceVardn(asWhy)
	ObjectReference dest = StagePoint()
	Game.FadeOutGame(True, True, 0.0, 1.0)
	Utility.Wait(1.0)
	ChamberPoint(asWhy)
	PlayerRef.MoveTo(dest)
	Game.FadeOutGame(False, True, 0.5, 1.0)
	_going = False
	AoT_Core.Log("[AoT] MQ50: in (" + asWhy + ") stage " + GetStage() + ", to " + dest + ", player cell " + PlayerRef.GetParentCell() + ", distPoint " + PlayerRef.GetDistance(dest) as Int)
	Arrived("stone")
EndFunction

ObjectReference Function StagePoint()
	Int s = GetStage()
	If s < 40
		Return Spot(SpotArrival)
	ElseIf s < 48
		Return Spot(SpotTrigger40)
	EndIf
	Return Spot(SpotTrigger48)
EndFunction

Function Arrived(String asWhy)
	{The player in Vardnchuz from 30 to 49: the lantern back at 30 (A.5), and the triggers read.}
	Int s = GetStage()
	If s < 30 || s >= 50 || PlayerRef.GetParentCell() != VardnCell
		Return
	EndIf
	If s == 30
		RestoreLantern(asWhy)
	EndIf
	Poll()
EndFunction

Function RestoreLantern(String asWhy)
	{Fase 19 etapa M15 (D1001): one delivery at a time. The stone (GoIn) and the Location change (PlayerMoved) both reach
	Arrived at 30 in the same arrival, and the script lets go of its lock at each call: both read had 0 before either
	AddItem landed, and the player had two lanterns (f19-m9-45). The check and the claim have no call between them; a
	caller that finds the claim taken writes a line and leaves, and the one that holds it counts again.}
	If _lanterning
		AoT_Core.Log("[AoT] MQ50: lantern (" + asWhy + ") skipped, another delivery running")
		Return
	EndIf
	_lanterning = True
	Int had = PlayerRef.GetItemCount(Lantern)
	If had < 1
		PlayerRef.AddItem(Lantern, 1, False)
	EndIf
	Int now = PlayerRef.GetItemCount(Lantern)
	_lanterning = False
	AoT_Core.Log("[AoT] MQ50: lantern (" + asWhy + ") had " + had + ", now " + now)
EndFunction

Function PlayerMoved(Location akNew)
	{AoT_MQ50Alias on alias 0.}
	If akNew == VardnLocation
		Arrived("location")
	EndIf
	OddvarAway("location")
EndFunction

Function PlaceVardn(String asWhy)
	{Once per quest (D930): the echoes in room 2 (Sevrin's only when aot_mq_sevrin is 1), the automata in dead-ends 4
	and 6, two Hushed in dead-end 8, Oddvar standing in room 9, Merel in the alcove of room 10, three Hushed in the chamber
	(disabled until 48). Each is put on its marker of etapa M8, persistent. Neither essential nor protected is set on a
	Hushed. The claim has no call before it.}
	If _placed
		AoT_Core.Log("[AoT] MQ50: Vardnchuz skipped (" + asWhy + "), already placed")
		Return
	EndIf
	_placed = True
	Put(EchoBase, 1, 13, True)
	Put(EchoBase, 2, 14, True)
	Put(EchoBase, 3, 15, True)
	If StorageUtil.GetIntValue(None, "aot_mq_sevrin", 0) == 1
		Put(SevrinBase, 4, 16, True)
	EndIf
	Put(SpiderBase, 5, 9, True)
	Put(SpiderBase, 6, 10, True)
	Put(SphereBase, 7, 11, True)
	Put(SphereBase, 8, 12, True)
	Put(Hushed1Base, 9, 7, True)
	Put(Hushed2Base, 10, 8, True)
	Put(OddvarBase, SpotOddvar, 2, True)
	Put(MerelBase, SpotAlcove, 3, True)
	Put(Hushed1Base, 16, 4, False)
	Put(Hushed2Base, 17, 5, False)
	Put(Hushed3Base, 18, 6, False)
	Int i = 2
	While i <= 16
		Actor a = (GetAlias(i) as ReferenceAlias).GetActorReference()
		If a
			If i == 3 || i >= 13
				a.SetGhost(True)
				a.SetAlpha(0.4, False)
			EndIf
			If i == 2 || i == 3
				a.SetDontMove(True)
			EndIf
		EndIf
		i += 1
	EndWhile
	AoT_Core.Log("[AoT] MQ50: Vardnchuz placed (" + asWhy + "), sevrin key " + StorageUtil.GetIntValue(None, "aot_mq_sevrin", 0) + ", hushed essential " + Hushed1Base.IsEssential() + " " + Hushed2Base.IsEssential() + " " + Hushed3Base.IsEssential() + " protected " + Hushed1Base.IsProtected() + " " + Hushed2Base.IsProtected() + " " + Hushed3Base.IsProtected())
	State_("placed")
	PlaceResonators(asWhy)
EndFunction

Function Put(Form akBase, Int aiSpot, Int aiAlias, Bool abEnable)
	ObjectReference spot = Spot(aiSpot)
	If !akBase || !spot
		AoT_Core.Log("[AoT] MQ50: cannot put " + akBase + " at spot " + aiSpot)
		Return
	EndIf
	ObjectReference r = spot.PlaceAtMe(akBase, 1, True, True)
	If r
		(GetAlias(aiAlias) as ReferenceAlias).ForceRefTo(r)
		If abEnable
			r.Enable()
		EndIf
	EndIf
EndFunction

Function State_(String asWhy)
	{One line per alias 1 to 23: the ref, its cell, the distance to its marker (when in the same cell), disabled, dead.}
	Int i = 1
	While i <= 23
		ObjectReference r = (GetAlias(i) as ReferenceAlias).GetReference()
		String s = "[AoT] MQ50: state (" + asWhy + ") stage " + GetStage() + " alias " + i + " " + r
		If r
			s += " cell " + r.GetParentCell() + " disabled " + r.IsDisabled()
			Actor a = r as Actor
			If a
				s += " dead " + a.IsDead() + " ghost " + a.IsGhost()
			EndIf
			ObjectReference spot = SpotOf(i)
			If spot && r.GetParentCell() == spot.GetParentCell()
				s += " distSpot " + r.GetDistance(spot) as Int
			EndIf
		EndIf
		AoT_Core.Log(s)
		i += 1
	EndWhile
	If VardnCell
		AoT_Core.Log("[AoT] MQ50: state (" + asWhy + ") actors in Vardnchuz " + VardnCell.GetNumRefs(62) + ", lights on " + LightsOn() + ", door910 locked " + Door910.IsLocked() + " open " + Door910.GetOpenState())
	EndIf
EndFunction

ObjectReference Function SpotOf(Int aiAlias)
	{The marker alias aiAlias was put on (the inverse of PlaceVardn), or None.}
	If aiAlias == 1
		Return Spot(SpotCassius)
	ElseIf aiAlias == 2
		Return Spot(SpotOddvar)
	ElseIf aiAlias == 3
		Return Spot(SpotAlcove)
	ElseIf aiAlias >= 4 && aiAlias <= 6
		Return Spot(aiAlias + 12)
	ElseIf aiAlias == 7 || aiAlias == 8
		Return Spot(aiAlias + 2)
	ElseIf aiAlias >= 9 && aiAlias <= 12
		Return Spot(aiAlias - 4)
	ElseIf aiAlias >= 13 && aiAlias <= 16
		Return Spot(aiAlias - 12)
	ElseIf aiAlias >= 21 && aiAlias <= 23
		Return Spot(aiAlias - 2)
	EndIf
	Return None
EndFunction

Function Poll()
	{Once a second while the player is in Vardnchuz and a trigger waits: 40 near M_Gatilho40 from 30 to 39, 48 near
	M_Gatilho48 from 45 to 47. Stops when the player leaves the cell or the stage passes 49.}
	UnregisterForUpdate()
	_polling = False
	Int s = GetStage()
	If PlayerRef.GetParentCell() != VardnCell || s < 30 || s >= 50
		Return
	EndIf
	If s < 40
		Float d40 = PlayerRef.GetDistance(Spot(SpotTrigger40))
		If d40 < TriggerRadius
			Reach40(d40)
		EndIf
	ElseIf s >= 45 && s < 48
		Float d48 = PlayerRef.GetDistance(Spot(SpotTrigger48))
		If d48 < TriggerRadius
			Reach48(d48)
		EndIf
	EndIf
	If GetStage() < 50
		_polling = True
		RegisterForSingleUpdate(1.0)
	EndIf
EndFunction

Event OnUpdate()
	{The poll of the triggers (30 to 49) and, at 63 and 80, the timer to 91 and 93 (D944).}
	Int s = GetStage()
	If s == 63 || s == 80
		Int dest = 91
		If s == 80
			dest = 93
		EndIf
		AoT_Core.Log("[AoT] MQ50: timer at stage " + s + " -> " + dest)
		ToSolitude(dest)
		Return
	EndIf
	If s >= 110
		HallMasterAgain()
		Return
	EndIf
	Poll()
EndEvent

Function Reach40(Float afDist)
	SetObjectiveCompleted(30)
	SetStage(40)
	SetObjectiveDisplayed(40)
	AoT_Core.Log("[AoT] MQ50: echo room reached, stage 40, distTrigger " + afDist as Int + ", oddvar " + Oddvar() + " distOddvar " + PlayerRef.GetDistance(Oddvar()) as Int + ", lantern " + PlayerRef.GetItemCount(Lantern))
EndFunction

Function GiveLantern()
	{T4: the lantern to Oddvar, the door from room 9 to 10 unlocked and open, the four light sets of the gallery on
	(their parents enabled), stage 45.}
	Int s = GetStage()
	If s != 40
		Return
	EndIf
	Actor o = Oddvar()
	PlayerRef.RemoveItem(Lantern, 1, True, o)
	Door910.Lock(False)
	Door910.SetOpen(True)
	Int i = 0
	While i < LightSets.GetSize()
		(LightSets.GetAt(i) as ObjectReference).Enable()
		i += 1
	EndWhile
	SetObjectiveCompleted(40)
	SetStage(45)
	SetObjectiveDisplayed(45)
	AoT_Core.Log("[AoT] MQ50: lantern given, stage 45, player " + PlayerRef.GetItemCount(Lantern) + " oddvar " + o.GetItemCount(Lantern) + ", door910 locked " + Door910.IsLocked() + " open " + Door910.GetOpenState() + ", lights on " + LightsOn())
EndFunction

Int Function LightsOn()
	Int n = 0
	Int i = 0
	While i < LightSets.GetSize()
		ObjectReference r = LightSets.GetAt(i) as ObjectReference
		If r && !r.IsDisabled()
			n += 1
		EndIf
		i += 1
	EndWhile
	Return n
EndFunction

Function GiveRing()
	{T5: Merel's Ring (alias 18), once while the player has none.}
	Int s = GetStage()
	If s < 45 || s >= 60 || PlayerRef.GetItemCount(MerelRing) > 0
		Return
	EndIf
	ObjectReference r = PlayerRef.PlaceAtMe(MerelRing, 1, True, False)
	(GetAlias(18) as ReferenceAlias).ForceRefTo(r)
	PlayerRef.AddItem(r, 1, False)
	AoT_Core.Log("[AoT] MQ50: T5 at stage " + s + ", ring " + PlayerRef.GetItemCount(MerelRing) + " " + r)
EndFunction

Function Reach48(Float afDist)
	{The chamber reached: the three Hushed (aliases 4 to 6) enabled and at the player, stage 48.}
	SetObjectiveCompleted(45)
	SetStage(48)
	SetObjectiveDisplayed(48)
	WakeHushed()
	; Fase 19 etapa M16 (D1022): a log line reads Cassius only when alias 1 holds him; -1 otherwise
	Actor c = Cassius()
	Int dc = -1
	If c
		dc = PlayerRef.GetDistance(c) as Int
	EndIf
	AoT_Core.Log("[AoT] MQ50: chamber reached, stage 48, distTrigger " + afDist as Int + ", hushed alive " + HushedAlive() + ", distCassius " + dc)
EndFunction

Function WakeHushed()
	Int i = 4
	While i <= 6
		Actor h = (GetAlias(i) as ReferenceAlias).GetActorReference()
		If h && !h.IsDead()
			h.Enable()
			h.StartCombat(PlayerRef)
		EndIf
		i += 1
	EndWhile
EndFunction

Int Function HushedAlive()
	Int n = 0
	Int i = 4
	While i <= 6
		Actor h = (GetAlias(i) as ReferenceAlias).GetActorReference()
		If h && !h.IsDead()
			n += 1
		EndIf
		i += 1
	EndWhile
	Return n
EndFunction

Function HushedDied()
	{AoT_MQ50Alias on aliases 4 to 6: the third death at 48 is stage 50.}
	Int s = GetStage()
	Int alive = HushedAlive()
	AoT_Core.Log("[AoT] MQ50: a Hushed of the chamber died at stage " + s + ", alive " + alive)
	If s == 48 && alive == 0
		SetObjectiveCompleted(48)
		SetStage(50)
		SetObjectiveDisplayed(50)
		; Fase 19 etapa M16 (D1022): the line read Cassius().IsDead() with alias 1 empty (f19-m10-log); now only when he is there
		Actor c = Cassius()
		String cs = "None"
		If c
			cs = "" + c + " dead " + c.IsDead()
		EndIf
		AoT_Core.Log("[AoT] MQ50: the Hushed dead, stage 50, cassius " + cs)
	EndIf
EndFunction

Function Resume(String asWhy)
	{V25: a load from 30 to 59 takes the stage up again. Vardnchuz filled if it was not, Cassius on the chamber point,
	the door and the lights as T4 left them from 45, the Hushed of the chamber awake from 48 (50 when all are dead),
	and the triggers read when the player is in the cell.}
	Int s = GetStage()
	PlaceVardn(asWhy)
	ChamberPoint(asWhy)
	PlaceResonators(asWhy)
	If s >= 45
		Door910.Lock(False)
		Int i = 0
		While i < LightSets.GetSize()
			(LightSets.GetAt(i) as ObjectReference).Enable()
			i += 1
		EndWhile
	EndIf
	If s == 48
		If HushedAlive() == 0
			HushedDied()
		Else
			WakeHushed()
		EndIf
	EndIf
	AoT_Core.Log("[AoT] MQ50: resume (" + asWhy + ") at stage " + s + ", player cell " + PlayerRef.GetParentCell() + ", in Vardnchuz " + (PlayerRef.GetParentCell() == VardnCell))
	State_(asWhy)
	Arrived(asWhy)
EndFunction

; ---------------------------------------------------------------- the decision and the ends (50 to 130), etapa M10

Function Later(String asWhy)
	{A load from 60 on (V25): the resonators put if they were not, and the timer of 63 and 80 taken up again (a load
	starts its 30 s over).}
	Int s = GetStage()
	PlaceResonators(asWhy)
	OddvarAway(asWhy)
	If s == 63 || s == 80
		RegisterForSingleUpdate(TimerSeconds)
	EndIf
	AoT_Core.Log("[AoT] MQ50: later (" + asWhy + ") at stage " + s + ", timer " + (s == 63 || s == 80) + ", silent " + _silent + ", halvard " + Halvard())
EndFunction

Function PlaceResonators(String asWhy)
	{Once per quest (D943): the three resonators, an activator of ours, put on M_Res1 to M_Res3 of etapa M8 (aliases 21
	to 23), persistent. They answer from stage 60 (ResonatorActivated). The claim has no call before it.}
	If _resonators
		Return
	EndIf
	_resonators = True
	If (GetAlias(21) as ReferenceAlias).GetReference()
		Return
	EndIf
	String s = "[AoT] MQ50: resonators placed (" + asWhy + ")"
	Int i = 0
	While i < 3
		ObjectReference spot = Spot(SpotResonator1 + i)
		If spot && ResonatorBase
			ObjectReference r = spot.PlaceAtMe(ResonatorBase, 1, True, False)
			(GetAlias(21 + i) as ReferenceAlias).ForceRefTo(r)
			s += " " + (i + 1) + " " + r + " distSpot " + r.GetDistance(spot) as Int
		Else
			s += " " + (i + 1) + " none, spot " + spot
		EndIf
		i += 1
	EndWhile
	AoT_Core.Log(s)
EndFunction

Function ResonatorActivated(ObjectReference akActionRef, Int aiIndex)
	{AoT_MQ50Alias on aliases 21 to 23 (aiIndex 1 to 3). Below 60 the resonator does not answer; from 60 to 62 each one
	silenced once moves the stage to 60 plus the count silenced, and the third is 63, the collapse.}
	If akActionRef != PlayerRef
		Return
	EndIf
	Int s = GetStage()
	If s < 60 || s > 62
		If s < 60
			Debug.Notification(AoT_Core.T("$AoT_MQ50_NoAnswer", "It does not answer."))
		EndIf
		AoT_Core.Log("[AoT] MQ50: resonator " + aiIndex + " at stage " + s + ", nothing")
		Return
	EndIf
	Int bit = 1
	If aiIndex == 2
		bit = 2
	ElseIf aiIndex == 3
		bit = 4
	EndIf
	If (_silent / bit) % 2 == 1
		AoT_Core.Log("[AoT] MQ50: resonator " + aiIndex + " already silent at stage " + s)
		Return
	EndIf
	_silent += bit
	Int n = (_silent % 2) + ((_silent / 2) % 2) + ((_silent / 4) % 2)
	SetStage(60 + n)
	AoT_Core.Log("[AoT] MQ50: resonator " + aiIndex + " silenced at stage " + s + ", now " + GetStage())
	If n == 3
		Collapse()
	EndIf
EndFunction

Function Collapse()
	{Stage 63 (A.5): the chamber comes down on Cassius (his base stops being essential here and only here), Oddvar comes
	to the chamber, and 91 follows in 30 s (V9: HO63 only speaks).}
	SetObjectiveCompleted(60)
	Actor c = Cassius()
	If c
		CassiusBase.SetEssential(False)
		c.StopCombat()
		c.Kill()
	EndIf
	Game.ShakeCamera(None, 1.0, 2.0)
	OddvarToChamber()
	SetObjectiveDisplayed(63)
	RegisterForSingleUpdate(TimerSeconds)
	String cs = "none"
	If c
		cs = "" + c + " essential " + CassiusBase.IsEssential() + " dead " + c.IsDead()
	EndIf
	AoT_Core.Log("[AoT] MQ50: collapse at stage " + GetStage() + ", cassius " + cs + ", oddvar " + Oddvar() + " distSpot " + DistTo(Oddvar(), Spot(SpotOddvarChamber)) + ", timer " + TimerSeconds as Int)
EndFunction

Function OddvarToChamber()
	Actor o = Oddvar()
	ObjectReference p = Spot(SpotOddvarChamber)
	If o && p
		o.SetDontMove(False)
		o.MoveTo(p)
		o.SetDontMove(True)
	EndIf
EndFunction

Function Confront()
	{T6: stage 60. Cassius fights (the Hushed faction, combat with the player) and stays essential until 63 (D952).}
	Int s = GetStage()
	If s != 50
		Return
	EndIf
	SetObjectiveCompleted(50)
	SetStage(60)
	SetObjectiveDisplayed(60)
	PlaceResonators("T6")
	Actor c = Cassius()
	Bool hostile = False
	If c
		c.AddToFaction(HushedFaction)
		c.StartCombat(PlayerRef)
		hostile = c.IsHostileToActor(PlayerRef)
	EndIf
	AoT_Core.Log("[AoT] MQ50: T6 at stage " + s + ", stage 60, cassius " + c + " hostile " + hostile + ", essential " + CassiusBase.IsEssential())
EndFunction

Function FreeMerel()
	{T7 with Merel's Ring: stage 70. The ring goes to Cassius, who leaves with Merel (both faded out), then 92.}
	Int s = GetStage()
	If s != 50 || PlayerRef.GetItemCount(MerelRing) < 1
		Return
	EndIf
	SetObjectiveCompleted(50)
	SetStage(70)
	Actor c = Cassius()
	Actor m = (GetAlias(3) as ReferenceAlias).GetActorReference()
	PlayerRef.RemoveItem(MerelRing, 1, True, c)
	If c
		c.Disable(True)
	EndIf
	If m
		m.Disable(True)
	EndIf
	Bool off = DisabledSoon(c)
	AoT_Core.Log("[AoT] MQ50: T7 at stage " + s + ", stage 70, cassius " + c + " disabled " + off + ", merel " + m + ", ring " + PlayerRef.GetItemCount(MerelRing))
	ToSolitude(92)
EndFunction

Function GiveUp()
	{T8: stage 80. Cassius gives up and is gone (faded out, H6); Oddvar comes to the chamber; 93 follows in 30 s.}
	Int s = GetStage()
	If s != 50
		Return
	EndIf
	SetObjectiveCompleted(50)
	SetStage(80)
	Actor c = Cassius()
	If c
		c.Disable(True)
	EndIf
	OddvarToChamber()
	SetObjectiveDisplayed(80)
	RegisterForSingleUpdate(TimerSeconds)
	Bool off = DisabledSoon(c)
	AoT_Core.Log("[AoT] MQ50: T8 at stage " + s + ", stage 80, cassius " + c + " disabled " + off + ", oddvar " + Oddvar() + " distSpot " + DistTo(Oddvar(), Spot(SpotOddvarChamber)) + ", timer " + TimerSeconds as Int)
EndFunction

Function ToSolitude(Int aiStage)
	{91 to 93 (A.5, D945): fade; Halvard (alias 20) and the player in the Solitude room by the First Stone, Oddvar too at
	92. Halvard's hall is marked moved (D928), so the reposition of the masters leaves him there until the end.}
	Int from = GetStage()
	If from >= 91 || _going
		Return
	EndIf
	_going = True
	UnregisterForUpdate()
	If IsObjectiveDisplayed(63)
		SetObjectiveCompleted(63)
	EndIf
	If IsObjectiveDisplayed(80)
		SetObjectiveCompleted(80)
	EndIf
	SetStage(aiStage)
	ObjectReference st = Stone()
	String path = AoT_MQ00.ConfigPath()
	Game.FadeOutGame(True, True, 0.0, 1.0)
	Utility.Wait(1.0)
	Actor hv = FillHalvard("stage " + aiStage)
	Int wh = HallOfHold("Whiterun")
	Mark(wh, "halvard")
	ObjectReference p = AoT_HoldMarker.Get(AoT_HoldMarker.MasterSlot(wh))
	If p && st
		p.MoveTo(st, JsonUtil.FloatListGet(path, "aot_mainq_mq50_room", 0), JsonUtil.FloatListGet(path, "aot_mainq_mq50_room", 1), JsonUtil.FloatListGet(path, "aot_mainq_mq50_room", 2), False)
		p.SetAngle(0.0, 0.0, JsonUtil.FloatListGet(path, "aot_mainq_mq50_room", 3))
	EndIf
	If hv
		PutActor(hv, p, "stage " + aiStage, "room", "Halvard")
	EndIf
	Actor o = Oddvar()
	If aiStage == 92 && o && st
		o.SetDontMove(False)
		o.MoveTo(st, JsonUtil.FloatListGet(path, "aot_mainq_mq50_oddvar", 0), JsonUtil.FloatListGet(path, "aot_mainq_mq50_oddvar", 1), JsonUtil.FloatListGet(path, "aot_mainq_mq50_oddvar", 2), False)
		o.SetAngle(0.0, 0.0, JsonUtil.FloatListGet(path, "aot_mainq_mq50_oddvar", 3))
		o.SetDontMove(True)
	EndIf
	If st
		PlayerRef.MoveTo(st, JsonUtil.FloatListGet(path, "aot_mainq_mq50_arrival", 0), JsonUtil.FloatListGet(path, "aot_mainq_mq50_arrival", 1), JsonUtil.FloatListGet(path, "aot_mainq_mq50_arrival", 2), False)
	EndIf
	Game.FadeOutGame(False, True, 0.5, 1.0)
	SetObjectiveDisplayed(91)
	_going = False
	AoT_Core.Log("[AoT] MQ50: to Solitude, stage " + aiStage + " from " + from + ", halvard " + hv + " distStone " + DistTo(hv, st) + ", oddvar " + o + " distStone " + DistTo(o, st) + ", player cell " + PlayerRef.GetParentCell() + " distStone " + DistTo(PlayerRef, st) + ", hall " + wh + " moved " + StorageUtil.IntListHas(None, MovedKey, wh))
EndFunction

Actor Function FillHalvard(String asWhy)
	{Alias 20 from the master alias of Whiterun, when the actor there is Halvard's base.}
	Actor h = Halvard()
	If h
		Return h
	EndIf
	Int wh = HallOfHold("Whiterun")
	Actor m = None
	If wh >= 0 && GuildMasters
		m = (GuildMasters.GetAlias(wh + 1) as ReferenceAlias).GetActorReference()
	EndIf
	If m && m.GetActorBase() == HalvardBase
		(GetAlias(20) as ReferenceAlias).ForceRefTo(m)
	EndIf
	AoT_Core.Log("[AoT] MQ50: Halvard (" + asWhy + ") hall " + wh + ", master " + m + ", alias " + Halvard())
	Return Halvard()
EndFunction

Function End()
	{T12 at 91 to 93 (A.5, D949): 110 Break, 120 Exchange, 130 Keep. aot_mq_ending 1 to 3, chapter 6, the day, the points
	of band 5, the card's line by key, the prize (the Ever-Lit Lantern; the Scorched Card comes from Oddvar by T13; the
	power Hear the Choir), the last page of the register in place of Leaf 4 (D947), both marked halls unmarked, Petronia
	in the Solitude master alias (V12), CompleteQuest. Halvard is released when the player leaves the hall.}
	Int s = GetStage()
	If s < 91 || s > 93
		Return
	EndIf
	Int ending = s - 90
	SetObjectiveCompleted(91)
	SetStage(100 + ending * 10)
	Int today = AoT_MQDispatch.Today()
	StorageUtil.SetIntValue(None, "aot_mq_ending", ending)
	StorageUtil.SetIntValue(None, "aot_mq_chapter", 6)
	StorageUtil.SetIntValue(None, "aot_mq_day", today)
	Int pts = AoT_Core.PointsForBand(Band)
	Int given = 0
	If pts > 0
		given = AoT_Core.AdjustPoints(pts)
	EndIf
	Book page = PageKeep
	String hist = "$AoT_Hist_MQ50_Keeper"
	If ending == 1
		page = PageBreak
		hist = "$AoT_Hist_MQ50_Silenced"
		PlayerRef.AddItem(EverLitWorn, 1, False)
	ElseIf ending == 2
		page = PageExchange
		hist = "$AoT_Hist_MQ50_Traded"
	Else
		PlayerRef.AddSpell(HearChoir, True)
		StorageUtil.SetIntValue(None, WalkedKey, today)
	EndIf
	Bool line = AoT_Card.AddHistory(hist)
	AoT_MQ10 m10 = MQ10 as AoT_MQ10
	If m10
		m10.GiveLeaf(page, Leaf4)
	EndIf
	Int sol = SolitudeHall()
	Int wh = HallOfHold("Whiterun")
	StorageUtil.IntListRemove(None, MovedKey, sol, True)
	StorageUtil.IntListRemove(None, MovedKey, wh, True)
	Actor p = PlacePetronia()
	OpenRooms("end " + ending)
	; Fase 19 etapa M12 (D964, D970): the guilds read the end now; in the Keep Asvild leaves the camp
	AoT_Guilds.ReadEnding("end " + ending)
	AsvildLeaves("end " + ending)
	String here = AoT_Attendant.HallHoldHere()
	If here != ""
		FillHallMaster(HallOfHold(here))
	EndIf
	CompleteQuest()
	AoT_Core.Log("[AoT] MQ50: ending " + ending + " at stage " + s + ", stage " + GetStage() + ", chapter " + StorageUtil.GetIntValue(None, "aot_mq_chapter", 0) + ", day " + today + ", points " + given + " of " + pts + " (band " + Band + "), line " + hist + " " + line + ", page " + page + " " + PlayerRef.GetItemCount(page) + ", leaf4 " + PlayerRef.GetItemCount(Leaf4) + ", lantern " + PlayerRef.GetItemCount(EverLitWorn) + ", power " + PlayerRef.HasSpell(HearChoir) + ", walked " + StorageUtil.GetIntValue(None, WalkedKey, 0) + ", petronia " + p + ", moved " + sol + " " + StorageUtil.IntListHas(None, MovedKey, sol) + " " + wh + " " + StorageUtil.IntListHas(None, MovedKey, wh))
EndFunction

Function AsvildLeaves(String asWhy)
	{D970: in the Keep (130) Asvild leaves the camp below Reachwind Eyrie (roteiro B, epilogue): alive and enabled, she is
	disabled; dead, or already gone, nothing. Her ref is MQ40's alias 5 (H5: she stays at the camp in the other ends).
	At the end and again at every hall load from 130 (a save that reached it before this etapa).}
	If GetStage() < 130
		Return
	EndIf
	AoT_MQ40 m40 = Game.GetFormFromFile(0x000805, "AdventurersOfTamriel_MainQuest.esp") as AoT_MQ40
	Actor a = None
	If m40
		a = m40.Asvild()
	EndIf
	If !a || a.IsDead() || a.IsDisabled()
		Return
	EndIf
	a.Disable()
	AoT_Core.Log("[AoT] MQ50: Asvild leaves the camp (" + asWhy + "), " + a + " disabled " + DisabledSoon(a))
EndFunction

Bool Function DisabledSoon(ObjectReference akRef)
	{Fase 19 etapa M15 (D1004): the disabled of the T7, T8 and Asvild lines is the state, never the request. Read right
	after Disable it answered False while the fade ran (f19-residual, keep). Waits up to 5 s of real time, in steps of
	0.25 s, for IsDisabled, and returns it; nothing else waits on it.}
	If !akRef
		Return False
	EndIf
	Float t0 = Utility.GetCurrentRealTime()
	While !akRef.IsDisabled() && Utility.GetCurrentRealTime() - t0 < 5.0
		Utility.Wait(0.25)
	EndWhile
	Return akRef.IsDisabled()
EndFunction

Function ReleaseHalvard(String asWhy)
	{From 110 (D945): Halvard back to his own hall by the reposition of the masters (his hall was unmarked by the end),
	alias 20 cleared. Called when the player is out of the Solitude hall.}
	Actor h = Halvard()
	If !h
		Return
	EndIf
	AoT_GuildMasterPlayerAlias pa = GuildMasters.GetAlias(0) as AoT_GuildMasterPlayerAlias
	(GetAlias(20) as ReferenceAlias).Clear()
	Int hall = -1
	If pa
		pa.Repose(h)
		hall = pa.HallOf(h)
	EndIf
	AoT_Core.Log("[AoT] MQ50: Halvard released (" + asWhy + ") " + h + ", cell " + h.GetParentCell() + ", hallOf " + hall + ", moved " + StorageUtil.IntListHas(None, MovedKey, HallOfHold("Whiterun")))
EndFunction

Function GiveScorched()
	{T13 at 92 or 120: Oddvar's Scorched Card, once.}
	Int s = GetStage()
	If (s != 92 && s != 120) || PlayerRef.GetItemCount(ScorchedCard) > 0
		Return
	EndIf
	PlayerRef.AddItem(ScorchedCard, 1, False)
	AoT_Core.Log("[AoT] MQ50: T13 at stage " + s + ", card " + PlayerRef.GetItemCount(ScorchedCard))
EndFunction

Function OddvarUnloaded()
	{AoT_MQ50Alias on alias 2 (V36, D950): the unload of Oddvar is one of the ways to OddvarAway (D1002).}
	OddvarAway("unload")
EndFunction

Function OddvarAway(String asWhy)
	{Fase 19 etapa M15 (D1002): at 120, with the Scorched Card given, Oddvar goes to the Reachwind camp once the player
	is not in his cell; stage 121. The unload of his alias (V36, D950) was the only way, and a hall in the cell buffer
	sends none: Oddvar stayed in the Solitude hall at 120 (f19-m10-121). Now also each close of the Loading Menu (the
	dispatcher: HallLoaded from 110, PlayerElsewhere), each Location change of the player and each load from 60 (Later).
	The check and the claim have no call between them. One line when he goes, and one on an unload that leaves him.}
	If _oddvarGoing
		Return
	EndIf
	_oddvarGoing = True
	Int s = GetStage()
	Actor o = Oddvar()
	If s != 120 || !o
		_oddvarGoing = False
		Return
	EndIf
	Bool card = PlayerRef.GetItemCount(ScorchedCard) > 0
	Cell from = o.GetParentCell()
	Cell here = PlayerRef.GetParentCell()
	If card && CampMarker && from != here
		o.SetDontMove(False)
		o.MoveTo(CampMarker)
		SetStage(121)
		_oddvarGoing = False
		AoT_Core.Log("[AoT] MQ50: Oddvar to Reachwind (" + asWhy + ") at stage " + s + ", card " + card + ", from " + from + ", player in " + here + ", to " + CampMarker + ", cell " + o.GetParentCell() + ", stage " + GetStage())
		Return
	EndIf
	_oddvarGoing = False
	If asWhy == "unload"
		AoT_Core.Log("[AoT] MQ50: Oddvar stays (" + asWhy + ") at stage " + s + ", card " + card + ", camp " + CampMarker + ", cell " + from + ", player in " + here)
	EndIf
EndFunction

Function Walked()
	{From 130 (D951): a hall load writes "Walked." on the card, at most once every WalkDays days (aot_mq_walked_day).}
	Int today = AoT_MQDispatch.Today()
	Int last = StorageUtil.GetIntValue(None, WalkedKey, 0)
	Bool w = today - last >= WalkDays
	If w
		w = AoT_Card.AddHistoryAgain("$AoT_Hist_MQ50_Walked")
		StorageUtil.SetIntValue(None, WalkedKey, today)
	EndIf
	AoT_Core.Log("[AoT] MQ50: walked at day " + today + ", last " + last + ", written " + w)
EndFunction

; ---------------------------------------------------------------- the nine rooms (from 110), etapa M11

Function OpenRooms(String asWhy)
	{The end (D956): the nine master doors unlock, each resolved by GetFormFromFile from the room lists of mainquest.json
	(the refs are not persistent; f19-sg3: the unlock holds with the cell unloaded, over save, load and a cell reset), and
	RoomsOpen goes to 1, which hides the D288 room topic of the missions plugin (D957). One line per door.}
	String path = AoT_MQ00.ConfigPath()
	Int n = JsonUtil.StringListCount(path, "aot_mainq_room_holds")
	Int open = 0
	Int i = 0
	While i < n
		If UnlockRoom(path, i, asWhy)
			open += 1
		EndIf
		i += 1
	EndWhile
	RoomsOpen.SetValue(1.0)
	AoT_Core.Log("[AoT] MQ50: rooms open (" + asWhy + "): " + open + " of " + n + ", global " + RoomsOpen.GetValue())
EndFunction

Function ReopenRoom(String asHold)
	{From 110, a load of the hall asHold (D960): its master door unlocked again if something locked it, and RoomsOpen put
	back to 1 if it is not. One line, with the state before and after.}
	String path = AoT_MQ00.ConfigPath()
	Int i = JsonUtil.StringListFind(path, "aot_mainq_room_holds", asHold)
	If i < 0
		AoT_Core.Log("[AoT] MQ50: room " + asHold + " (load): no room in mainquest.json")
		Return
	EndIf
	UnlockRoom(path, i, "load")
	If RoomsOpen.GetValue() != 1.0
		AoT_Core.Log("[AoT] MQ50: rooms global was " + RoomsOpen.GetValue() + ", set to 1 (load " + asHold + ")")
		RoomsOpen.SetValue(1.0)
	EndIf
EndFunction

Bool Function UnlockRoom(String asPath, Int aiRow, String asWhy)
	{Row aiRow of the room lists: Lock(False) on the door when it is locked. True when the door is unlocked after.}
	String hold = JsonUtil.StringListGet(asPath, "aot_mainq_room_holds", aiRow)
	Int id = JsonUtil.IntListGet(asPath, "aot_mainq_room_doors", aiRow)
	String plugin = JsonUtil.StringListGet(asPath, "aot_mainq_room_plugins", aiRow)
	ObjectReference rd = Game.GetFormFromFile(id, plugin) as ObjectReference
	If !rd
		AoT_Core.Log("[AoT] MQ50: room " + hold + " (" + asWhy + "): door " + id + " of " + plugin + " not resolved")
		Return False
	EndIf
	Bool was = rd.IsLocked()
	If was
		rd.Lock(False)
	EndIf
	Bool attached = False
	Cell c = rd.GetParentCell()
	If c
		attached = c.IsAttached()
	EndIf
	Bool now = rd.IsLocked()
	AoT_Core.Log("[AoT] MQ50: room " + hold + " (" + asWhy + "): door " + rd + " locked " + was + " -> " + now + ", cell attached " + attached)
	Return !now
EndFunction

Function FillHallMaster(Int aiHall)
	{From 110 (D959): the master of hall aiHall (alias aiHall + 1 of AoT_GuildMasters) in alias 24, HallMaster, the
	speaker of T14. The master may be put on the same arrival, so an empty hall alias is tried again once a second, ten
	times (as MQ10).}
	_hmHall = aiHall
	_hmTries = 0
	HallMasterAgain()
EndFunction

Function HallMasterAgain()
	If _hmHall < 0
		Return
	EndIf
	Actor m = None
	ReferenceAlias src = GuildMasters.GetAlias(_hmHall + 1) as ReferenceAlias
	If src
		m = src.GetActorReference()
	EndIf
	If !m
		If _hmTries < 10
			_hmTries += 1
			RegisterForSingleUpdate(1.0)
		Else
			AoT_Core.Log("[AoT] MQ50: no master in hall " + _hmHall + " for T14")
		EndIf
		Return
	EndIf
	(GetAlias(24) as ReferenceAlias).ForceRefTo(m)
	AoT_Core.Log("[AoT] MQ50: hall master of hall " + _hmHall + " is " + m + ", tries " + _hmTries)
EndFunction

Int Function HallOfHold(String asHold)
	Return JsonUtil.StringListFind(AoT_Attendant.HallsPath(), "aot_hall_holds", asHold)
EndFunction

Int Function DistTo(ObjectReference akA, ObjectReference akB)
	{-1 when either is None or they are in different cells.}
	If !akA || !akB || akA.GetParentCell() != akB.GetParentCell()
		Return -1
	EndIf
	Return akA.GetDistance(akB) as Int
EndFunction

; ---------------------------------------------------------------- Petronia (V12)

Actor Function PlacePetronia()
	{V12 (D933): Petronia put by PlaceAtMe on the anchor of the Solitude master and forced into alias 8 of
	AoT_GuildMasters, so HallOf finds her and the reposition of the masters takes her (unless the hall is still marked
	moved). Called by End (etapa M10), after the Solitude hall is unmarked.}
	Int h = SolitudeHall()
	AoT_GuildMasterPlayerAlias pa = GuildMasters.GetAlias(0) as AoT_GuildMasterPlayerAlias
	ObjectReference anchor = None
	If pa
		anchor = pa.Anchor(h)
	EndIf
	If !anchor
		AoT_Core.Log("[AoT] MQ50: Petronia not placed, hall " + h + ", player alias " + pa + ", no anchor")
		Return None
	EndIf
	Actor p = anchor.PlaceAtMe(PetroniaBase, 1, True, False) as Actor
	ReferenceAlias a = GuildMasters.GetAlias(h + 1) as ReferenceAlias
	a.ForceRefTo(p)
	pa.Repose(p)
	AoT_Core.Log("[AoT] MQ50: Petronia " + p + " in alias " + (h + 1) + " " + a.GetReference() + ", keyword " + p.HasKeyword(MasterKeyword) + ", hallOf " + pa.HallOf(p) + ", distAnchor " + p.GetDistance(anchor) as Int + ", moved " + StorageUtil.IntListHas(None, MovedKey, h))
	Return p
EndFunction

; ---------------------------------------------------------------- refs

ObjectReference Function Spot(Int i)
	Return Spots.GetAt(i) as ObjectReference
EndFunction

Actor Function Cassius()
	Return (GetAlias(1) as ReferenceAlias).GetActorReference()
EndFunction

Actor Function Oddvar()
	Return (GetAlias(2) as ReferenceAlias).GetActorReference()
EndFunction

Actor Function Halvard()
	Return (GetAlias(20) as ReferenceAlias).GetActorReference()
EndFunction

ObjectReference Function Resonator(Int aiIndex)
	Return (GetAlias(20 + aiIndex) as ReferenceAlias).GetReference()
EndFunction

Int Function Silent()
	Return _silent
EndFunction

ObjectReference Function Stone()
	Return (GetAlias(17) as ReferenceAlias).GetReference()
EndFunction
