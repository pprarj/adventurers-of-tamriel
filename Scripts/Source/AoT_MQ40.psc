Scriptname AoT_MQ40 extends AoT_MQChapter
{Fase 19 etapa M7b (D830 to D839): chapter 4 of the main quest, "Hall to Hall". Started by the dispatcher (AoT_MQDispatch)
in any hall once MQ30 is done, the rank is B or more and three days have passed. Aliases: 0 the player, 1 to 4 the
masters Cassius, Livia, Ancarwe and Halvard (each when the player stands in that master's hall), 5 Asvild, 6 Dagrun, 7 to 9
the Unregistered, 10 to 13 the Hushed, 14 the summons, 15 the note C.V. (quest object), 16 and 17 the two letters, 18 the
key, 19 the Burnt Card, 20 the map marker of Reachwind Eyrie; aliases 0, 5, 6, 15 and 20 run AoT_MQ40Alias.
Stages: 10 the summons; 20 the ledger asked (T2); 22 and 24 Livia and Ancarwe asked (optional); 30 the camp found (the
player enters Reachwind Eyrie, or T6a/T6b); 40 the Hushed come (T6); 41 Dagrun dead, Asvild alive; 45 Asvild dead before
41; 46 both dead; 50 the note taken, Asvild alive; 55 the note taken with Asvild dead, or Asvild dead after 50; 100 or 105
the end (T11). The nine are put below the tower when the marker's cell attaches from stage 20 on, once per quest, never by
the T2 fragment (D813, D834). Asvild's death writes aot_mq_asvild at any stage (V21); alive, she stays at the camp (H5).}

Actor Property PlayerRef Auto
Faction Property PlayerFaction Auto
Quest Property GuildMasters Auto
ActorBase Property CassiusBase Auto
ActorBase Property LiviaBase Auto
ActorBase Property AncarweBase Auto
ActorBase Property HalvardBase Auto
ActorBase Property AsvildBase Auto
ActorBase Property DagrunBase Auto
ActorBase Property UnregisteredBase Auto
ActorBase Property Hushed1Base Auto
ActorBase Property Hushed2Base Auto
ActorBase Property Hushed3Base Auto
Faction Property HushedFaction Auto
Faction Property UnregisteredFaction Auto
Location Property ReachwindLocation Auto
Book Property Summons Auto
Book Property NoteCV Auto
Book Property OdricLetter Auto
Book Property AncarweLetter Auto
Key Property SolitudeKey Auto
Armor Property BurntCard Auto
Book Property Leaf3 Auto
Book Property Leaf4 Auto
AoT_MQ10 Property MQ10 Auto
Int Property Band = 4 Auto

String Property CCPlugin = "ccbgssse061-ba_dwarven.esl" AutoReadOnly

Bool _placed = False
Bool _turned = False
Int _hall = -1
Int _tries = 0

Function Listen()
	{On a load inside the marker's cells the marker sends no attach: the cell is already attached.}
	Int s = GetStage()
	If s >= 20 && s < 100
		ObjectReference m = Marker()
		If m && m.GetParentCell() && m.GetParentCell().IsAttached()
			MarkerAttached("load")
		EndIf
	EndIf
EndFunction

Function HallLoaded(Int aiHall, String asHold)
	If GetStage() < 10
		ObjectReference r = PlayerRef.PlaceAtMe(Summons, 1, True, False)
		(GetAlias(14) as ReferenceAlias).ForceRefTo(r)
		PlayerRef.AddItem(r, 1, False)
		SetStage(10)
		SetObjectiveDisplayed(10)
		AoT_Core.Log("[AoT] MQ40: opens in " + asHold + ", summons " + PlayerRef.GetItemCount(Summons))
	EndIf
	If GetStage() >= 100
		Return
	EndIf
	_hall = aiHall
	_tries = 0
	FillMasters()
EndFunction

Function FillMasters()
	{The master of the hall the player stands in goes to alias 1 to 4 by base (Cassius, Livia, Ancarwe, Halvard); the
	other three are cleared. Tried again once a second, ten times (as MQ20 and MQ30).}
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
			AoT_Core.Log("[AoT] MQ40: no master in hall " + _hall)
		EndIf
		Return
	EndIf
	ActorBase b = m.GetActorBase()
	Int which = 0
	If b == CassiusBase
		which = 1
	ElseIf b == LiviaBase
		which = 2
	ElseIf b == AncarweBase
		which = 3
	ElseIf b == HalvardBase
		which = 4
	EndIf
	Int i = 1
	While i <= 4
		If i == which
			(GetAlias(i) as ReferenceAlias).ForceRefTo(m)
		Else
			(GetAlias(i) as ReferenceAlias).Clear()
		EndIf
		i += 1
	EndWhile
	AoT_Core.Log("[AoT] MQ40: master of hall " + _hall + " is " + m + ", alias " + which + ", tries " + _tries)
EndFunction

Event OnUpdate()
	If GetStage() < 100
		FillMasters()
	EndIf
EndEvent

Function Act(Int aiAction)
	If aiAction == 40
		Need()
	ElseIf aiAction == 41
		Optional(22, "livia")
	ElseIf aiAction == 42
		Optional(24, "ancarwe")
	ElseIf aiAction == 43
		Heard("topic")
	ElseIf aiAction == 44
		Fight()
	ElseIf aiAction == 45
		Turn()
	ElseIf aiAction == 46
		GiveCard()
	ElseIf aiAction == 47
		DagrunTurns("topic")
	ElseIf aiAction == 48
		Letters()
	ElseIf aiAction == 49
		Done()
	EndIf
EndFunction

Function Need()
	{T2: Cassius wants the ledger, stage 20; the two optional questions are shown. Nothing is placed here (D813).}
	If GetStage() != 10
		Return
	EndIf
	SetObjectiveCompleted(10)
	SetStage(20)
	SetObjectiveDisplayed(20)
	SetObjectiveDisplayed(22)
	SetObjectiveDisplayed(24)
	AoT_Core.Log("[AoT] MQ40: need, stage 20")
EndFunction

Function Optional(Int aiStage, String asWho)
	{T4 (22) and T5b (24): the optional objective is completed whenever asked; the stage is set only before 30 (A.4).}
	Int s = GetStage()
	If s < 20 || s >= 100
		Return
	EndIf
	If IsObjectiveDisplayed(aiStage) && !IsObjectiveCompleted(aiStage)
		SetObjectiveCompleted(aiStage)
	EndIf
	If s < 30 && !GetStageDone(aiStage)
		SetStage(aiStage)
	EndIf
	AoT_Core.Log("[AoT] MQ40: asked " + asWho + " at stage " + s + ", now " + GetStage())
EndFunction

Function MarkerAttached(String asWhy)
	{AoT_MQ40Alias on alias 20: the marker's cell attached (asWhy cellattach, load3d or load). From stage 20 on the nine
	are put once per quest; when the player is already in Reachwind Eyrie, stage 30 follows.}
	Int s = GetStage()
	If s < 20 || s >= 100
		Return
	EndIf
	PlaceRefs(asWhy)
	If GetStage() < 30 && PlayerRef.IsInLocation(ReachwindLocation)
		Heard("placed in location")
	EndIf
EndFunction

Function PlaceRefs(String asWhy)
	{Once per quest (D813, D834): Asvild (protected), Dagrun (essential), the three Unregistered, enabled, and the four
	Hushed, disabled, each moved by its offset of mainquest.json from the marker; the note C.V. in Dagrun's inventory (V23).
	The claim has no call before it.}
	If _placed
		AoT_Core.Log("[AoT] MQ40: place skipped (" + asWhy + "), already placed")
		Return
	EndIf
	_placed = True
	ObjectReference mk = Marker()
	AsvildBase.SetProtected(True)
	DagrunBase.SetEssential(True)
	PlaceAt(AsvildBase, mk, "asvild", 5, True)
	Actor dag = PlaceAt(DagrunBase, mk, "dagrun", 6, True)
	PlaceAt(UnregisteredBase, mk, "unregistered1", 7, True)
	PlaceAt(UnregisteredBase, mk, "unregistered2", 8, True)
	PlaceAt(UnregisteredBase, mk, "unregistered3", 9, True)
	PlaceAt(Hushed1Base, mk, "hushed1", 10, False)
	PlaceAt(Hushed2Base, mk, "hushed2", 11, False)
	PlaceAt(Hushed3Base, mk, "hushed3", 12, False)
	PlaceAt(Hushed1Base, mk, "hushed4", 13, False)
	ObjectReference note = None
	If dag
		note = mk.PlaceAtMe(NoteCV, 1, True, False)
		(GetAlias(15) as ReferenceAlias).ForceRefTo(note)
		dag.AddItem(note, 1, True)
	EndIf
	Bool cc = Game.IsPluginInstalled(CCPlugin)
	ObjectReference b1 = None
	ObjectReference b2 = None
	If cc
		b1 = Game.GetFormFromFile(0x000823, CCPlugin) as ObjectReference
		b2 = Game.GetFormFromFile(0x000824, CCPlugin) as ObjectReference
	EndIf
	ObjectReference top = Game.GetFormFromFile(0x032CB0, "Skyrim.esm") as ObjectReference
	AoT_Core.Log("[AoT] MQ40: placed (" + asWhy + "), marker " + mk + " cell " + mk.GetParentCell() + ", note " + note + " on dagrun " + dag.GetItemCount(NoteCV) + ", asvild protected " + AsvildBase.IsProtected() + " essential " + AsvildBase.IsEssential() + ", dagrun essential " + DagrunBase.IsEssential() + ", cc " + cc + " bandits " + b1 + " " + b2 + ", top door " + top)
	Int i = 5
	While i <= 13
		Actor a = (GetAlias(i) as ReferenceAlias).GetActorReference()
		If a
			String d = ", distMarker " + a.GetDistance(mk) as Int
			If top
				d += ", distTopDoor " + a.GetDistance(top) as Int
			EndIf
			If b1
				d += ", distCC823 " + a.GetDistance(b1) as Int
			EndIf
			If b2
				d += ", distCC824 " + a.GetDistance(b2) as Int
			EndIf
			AoT_Core.Log("[AoT] MQ40: alias " + i + " " + a + " at " + a.GetPositionX() as Int + " " + a.GetPositionY() as Int + " " + a.GetPositionZ() as Int + d + ", disabled " + a.IsDisabled() + ", unregistered " + a.IsInFaction(UnregisteredFaction) + " hushed " + a.IsInFaction(HushedFaction))
		Else
			AoT_Core.Log("[AoT] MQ40: alias " + i + " empty")
		EndIf
		i += 1
	EndWhile
EndFunction

Actor Function PlaceAt(ActorBase akBase, ObjectReference akAnchor, String asKey, Int aiAlias, Bool abEnable)
	{akBase placed disabled and persistent at akAnchor, moved by the offset aot_mainq_mq40_<asKey> (x, y, z, world
	axes), enabled when abEnable.}
	If !akBase || !akAnchor
		AoT_Core.Log("[AoT] MQ40: cannot place " + akBase + " at " + akAnchor)
		Return None
	EndIf
	String path = AoT_MQ00.ConfigPath()
	String k = "aot_mainq_mq40_" + asKey
	Actor r = akAnchor.PlaceAtMe(akBase, 1, True, True) as Actor
	If r
		r.MoveTo(akAnchor, JsonUtil.FloatListGet(path, k, 0), JsonUtil.FloatListGet(path, k, 1), JsonUtil.FloatListGet(path, k, 2), False)
		(GetAlias(aiAlias) as ReferenceAlias).ForceRefTo(r)
		If abEnable
			r.Enable()
		EndIf
	EndIf
	Return r
EndFunction

Function PlayerMoved(Location akNew)
	{AoT_MQ40Alias on alias 0: entering Reachwind Eyrie from stage 20 to 29, with the nine put, is stage 30.}
	If akNew == ReachwindLocation && _placed && GetStage() >= 20 && GetStage() < 30
		Heard("location")
	EndIf
EndFunction

Function Heard(String asWhy)
	{Stage 30, once: the camp found. The Hello of Asvild only speaks (V9); this is the way that is not a Hello.}
	Int s = GetStage()
	If s < 20 || s >= 30 || !_placed
		Return
	EndIf
	SetObjectiveCompleted(20)
	SetStage(30)
	SetObjectiveDisplayed(30)
	AoT_Core.Log("[AoT] MQ40: camp found (" + asWhy + ") at stage " + s + ", stage 30")
EndFunction

Function Fight()
	{T6, stage 40: Dagrun turns (not essential, out of the Unregistered and into the Hushed), the Hushed are enabled and
	go for the player, the Unregistered become the player's allies and the Hushed's enemies.}
	Int s = GetStage()
	If s < 20 || s >= 40 || _turned
		Return
	EndIf
	Move(40, False)
	UnregisteredFaction.SetAlly(PlayerFaction)
	UnregisteredFaction.SetEnemy(HushedFaction)
	Actor dag = Dagrun()
	DagrunBase.SetEssential(False)
	If dag && !dag.IsDead()
		dag.RemoveFromFaction(UnregisteredFaction)
		dag.AddToFaction(HushedFaction)
		dag.StartCombat(PlayerRef)
	EndIf
	Int i = 10
	While i <= 13
		Actor h = (GetAlias(i) as ReferenceAlias).GetActorReference()
		If h
			h.Enable()
			h.StartCombat(PlayerRef)
		EndIf
		i += 1
	EndWhile
	Actor asv = Asvild()
	Actor u1 = (GetAlias(7) as ReferenceAlias).GetActorReference()
	Actor h1 = (GetAlias(10) as ReferenceAlias).GetActorReference()
	AoT_Core.Log("[AoT] MQ40: fight at stage " + s + ", stage 40, dagrun " + dag + " hushed " + dag.IsInFaction(HushedFaction) + " essential " + DagrunBase.IsEssential() + ", reaction asvild-player " + asv.GetFactionReaction(PlayerRef) + " unregistered1-player " + u1.GetFactionReaction(PlayerRef) + " unregistered1-hushed1 " + u1.GetFactionReaction(h1) + " hushed1-player " + h1.GetFactionReaction(PlayerRef) + ", hushed1 disabled " + h1.IsDisabled())
EndFunction

Function Turn()
	{T7: Asvild and the Unregistered go for the player; Dagrun steps out of their faction and waits.}
	Int s = GetStage()
	If s < 20 || s >= 40 || _turned
		Return
	EndIf
	_turned = True
	UnregisteredFaction.SetEnemy(PlayerFaction)
	Actor dag = Dagrun()
	If dag
		dag.RemoveFromFaction(UnregisteredFaction)
	EndIf
	Actor asv = Asvild()
	If asv
		asv.StartCombat(PlayerRef)
	EndIf
	Int i = 7
	While i <= 9
		Actor u = (GetAlias(i) as ReferenceAlias).GetActorReference()
		If u
			u.StartCombat(PlayerRef)
		EndIf
		i += 1
	EndWhile
	AoT_Core.Log("[AoT] MQ40: turned at stage " + s + ", reaction asvild-player " + asv.GetFactionReaction(PlayerRef) + " dagrun-player " + dag.GetFactionReaction(PlayerRef) + ", asvild protected " + AsvildBase.IsProtected())
EndFunction

Function AsvildDied()
	{AoT_MQ40Alias on alias 5: aot_mq_asvild at any stage (V21). From 20 to 40 it is 45 (Dagrun alive) or 46; at 41 it is
	46; at 50 it is 55.}
	StorageUtil.SetIntValue(None, "aot_mq_asvild", 1)
	Int s = GetStage()
	Actor dag = Dagrun()
	If s >= 20 && s <= 40
		If dag && !dag.IsDead()
			DagrunBase.SetEssential(False)
			Move(45, True)
		Else
			Move(46, True)
		EndIf
	ElseIf s == 41
		Move(46, True)
	ElseIf s == 50
		Move(55, False)
	EndIf
	AoT_Core.Log("[AoT] MQ40: asvild dead at stage " + s + ", now " + GetStage() + ", key " + StorageUtil.GetIntValue(None, "aot_mq_asvild", 0) + ", dagrun essential " + DagrunBase.IsEssential())
	NoteCheck("asvild dead")
EndFunction

Function DagrunDied()
	{AoT_MQ40Alias on alias 6: from 20 to 40 it is 41 (Asvild alive) or 46; at 45 it is 46.}
	Int s = GetStage()
	If s >= 20 && s <= 40
		If AsvildAlive()
			Move(41, False)
		Else
			Move(46, False)
		EndIf
	ElseIf s == 45
		Move(46, False)
	Else
		Return
	EndIf
	Actor dag = Dagrun()
	AoT_Core.Log("[AoT] MQ40: dagrun dead at stage " + s + ", now " + GetStage() + ", note on body " + dag.GetItemCount(NoteCV))
	EndFight("dagrun dead")
	NoteCheck("dagrun dead")
EndFunction

Function NoteMoved(ObjectReference akNewContainer)
	{AoT_MQ40Alias on alias 15: the note in the player's inventory.}
	If akNewContainer == PlayerRef
		NoteCheck("container")
	EndIf
EndFunction

Function NoteCheck(String asWhy)
	{At 41, 45 or 46 with the note in the player's inventory: 50 with Asvild alive, 55 with her dead.}
	Int s = GetStage()
	If (s != 41 && s != 45 && s != 46) || PlayerRef.GetItemCount(NoteCV) < 1
		Return
	EndIf
	EndFight("note taken")
	If AsvildAlive()
		Move(50, False)
	Else
		Move(55, False)
	EndIf
	AoT_Core.Log("[AoT] MQ40: note taken (" + asWhy + ") at stage " + s + ", now " + GetStage())
EndFunction

Function Move(Int aiStage, Bool abAsvildLost)
	{Every shown, open objective below aiStage is completed (objective 30 failed when Asvild is lost, the optional 22 and
	24 left as they are); then the stage and its objective.}
	Int i = 0
	While i < 9
		Int o = Objective(i)
		If o < aiStage && IsObjectiveDisplayed(o) && !IsObjectiveCompleted(o) && !IsObjectiveFailed(o)
			If abAsvildLost && o == 30
				SetObjectiveFailed(o)
			Else
				SetObjectiveCompleted(o)
			EndIf
		EndIf
		i += 1
	EndWhile
	SetStage(aiStage)
	SetObjectiveDisplayed(aiStage)
EndFunction

Int Function Objective(Int i)
	{The objectives the story walks through, in order (22 and 24 are not here).}
	If i == 0
		Return 10
	ElseIf i == 1
		Return 20
	ElseIf i == 2
		Return 30
	ElseIf i == 3
		Return 40
	ElseIf i == 4
		Return 41
	ElseIf i == 5
		Return 45
	ElseIf i == 6
		Return 46
	ElseIf i == 7
		Return 50
	EndIf
	Return 55
EndFunction

Function GiveCard()
	{T8: the Burnt Card (alias 19), once.}
	If GetStage() != 50 || PlayerRef.GetItemCount(BurntCard) > 0
		Return
	EndIf
	ObjectReference r = PlayerRef.PlaceAtMe(BurntCard, 1, True, False)
	(GetAlias(19) as ReferenceAlias).ForceRefTo(r)
	PlayerRef.AddItem(r, 1, False)
	AoT_Core.Log("[AoT] MQ40: burnt card " + PlayerRef.GetItemCount(BurntCard))
	FightState("burnt card")
EndFunction

Function DagrunTurns(String asWhy)
	{T9, at 45: Dagrun goes for the player (not essential since 45).}
	If GetStage() != 45
		Return
	EndIf
	Actor dag = Dagrun()
	DagrunBase.SetEssential(False)
	If dag && !dag.IsDead()
		dag.RemoveFromFaction(UnregisteredFaction)
		dag.AddToFaction(HushedFaction)
		dag.StartCombat(PlayerRef)
	EndIf
	AoT_Core.Log("[AoT] MQ40: dagrun turns (" + asWhy + "), reaction dagrun-player " + dag.GetFactionReaction(PlayerRef) + ", essential " + DagrunBase.IsEssential())
EndFunction

Function Letters()
	{T10: Odric's and Ancarwe's letters (aliases 16 and 17), each when the player has none.}
	Int s = GetStage()
	If s < 50 || s >= 100
		Return
	EndIf
	If PlayerRef.GetItemCount(OdricLetter) < 1
		ObjectReference r = PlayerRef.PlaceAtMe(OdricLetter, 1, True, False)
		(GetAlias(16) as ReferenceAlias).ForceRefTo(r)
		PlayerRef.AddItem(r, 1, False)
	EndIf
	If PlayerRef.GetItemCount(AncarweLetter) < 1
		ObjectReference r2 = PlayerRef.PlaceAtMe(AncarweLetter, 1, True, False)
		(GetAlias(17) as ReferenceAlias).ForceRefTo(r2)
		PlayerRef.AddItem(r2, 1, False)
	EndIf
	AoT_Core.Log("[AoT] MQ40: letters at stage " + s + ", odric " + PlayerRef.GetItemCount(OdricLetter) + " ancarwe " + PlayerRef.GetItemCount(AncarweLetter))
EndFunction

Function Done()
	{T11: the key, Leaf 4 in place of Leaf 3 (MQ10's leaf alias), the points of band 4, the history line, the keys and the
	end. 100 from 50, 105 from 55. The stage moves first, so the line pays once. The Hushed are released; Asvild, alive,
	and the Unregistered stay at the camp (H5).}
	Int s = GetStage()
	If s != 50 && s != 55
		Return
	EndIf
	SetObjectiveCompleted(s)
	If s == 50
		SetStage(100)
	Else
		SetStage(105)
	EndIf
	ObjectReference k = PlayerRef.PlaceAtMe(SolitudeKey, 1, True, False)
	(GetAlias(18) as ReferenceAlias).ForceRefTo(k)
	PlayerRef.AddItem(k, 1, False)
	If MQ10 && MQ10.IsRunning()
		MQ10.GiveLeaf(Leaf4, Leaf3)
	Else
		PlayerRef.RemoveItem(Leaf3, PlayerRef.GetItemCount(Leaf3), True)
		PlayerRef.AddItem(Leaf4, 1, True)
	EndIf
	AoT_Card.AddHistory("$AoT_Hist_MQ40_Proof")
	Int given = AoT_Core.AdjustPoints(AoT_Core.PointsForBand(Band))
	StorageUtil.SetIntValue(None, "aot_mq_chapter", 5)
	StorageUtil.SetIntValue(None, "aot_mq_day", AoT_MQDispatch.Today())
	(GetAlias(15) as ReferenceAlias).Clear()
	Int i = 10
	While i <= 13
		ReferenceAlias ra = GetAlias(i) as ReferenceAlias
		ObjectReference r = ra.GetReference()
		ra.Clear()
		If r
			r.Delete()
		EndIf
		i += 1
	EndWhile
	CompleteQuest()
	Actor asv = Asvild()
	String a = "none"
	If asv
		a = asv + " dead " + asv.IsDead() + " disabled " + asv.IsDisabled() + " distMarker " + asv.GetDistance(Marker()) as Int
	EndIf
	AoT_Core.Log("[AoT] MQ40: done, stage " + GetStage() + ", key " + PlayerRef.GetItemCount(SolitudeKey) + ", leaf4 " + PlayerRef.GetItemCount(Leaf4) + " leaf3 " + PlayerRef.GetItemCount(Leaf3) + ", burnt card " + PlayerRef.GetItemCount(BurntCard) + ", points " + given + ", asvild key " + StorageUtil.GetIntValue(None, "aot_mq_asvild", 0) + ", chapter " + StorageUtil.GetIntValue(None, "aot_mq_chapter", 0) + ", day " + StorageUtil.GetIntValue(None, "aot_mq_day", 0) + ", asvild " + a)
EndFunction

String Function TargetOf(Actor akA)
	{The combat target of akA as text: none, the player, or the actor.}
	Actor t = akA.GetCombatTarget()
	If !t
		Return "none"
	ElseIf t == PlayerRef
		Return "player"
	EndIf
	Return t as String
EndFunction

Int Function EnemiesAlive()
	{Dagrun, when not dead, and the four Hushed, enabled and not dead: what Asvild and the Unregistered can still fight.}
	Int n = 0
	Actor dag = Dagrun()
	If dag && !dag.IsDead()
		n += 1
	EndIf
	Int i = 10
	While i <= 13
		Actor h = (GetAlias(i) as ReferenceAlias).GetActorReference()
		If h && !h.IsDead() && !h.IsDisabled()
			n += 1
		EndIf
		i += 1
	EndWhile
	Return n
EndFunction

Function FightState(String asWhy)
	{D883: one line with the fight state of Asvild (5), Dagrun (6), the Unregistered (7 to 9) and the Hushed (10 to 13): dead,
	off, combat state, target. The measure of who holds Asvild's combat after the fight.}
	String s = "[AoT] MQ40: fight state (" + asWhy + ") stage " + GetStage() + " enemies " + EnemiesAlive()
	Int i = 5
	While i <= 13
		Actor a = (GetAlias(i) as ReferenceAlias).GetActorReference()
		If a
			s += ", a" + i + " dead " + a.IsDead() + " off " + a.IsDisabled() + " cs " + a.GetCombatState() + " t " + TargetOf(a)
		Else
			s += ", a" + i + " none"
		EndIf
		i += 1
	EndWhile
	AoT_Core.Log(s)
EndFunction

Function EndFight(String asWhy)
	{D883: the end of the fight. With no enemy of the quest left (Dagrun dead, the Hushed dead or never enabled), Asvild and
	the Unregistered that are still in combat stop it, so that Asvild's Hello speaks (T8). One whose target is the player is
	left as it is: that reaction is the design's, not this call's.}
	FightState(asWhy)
	If EnemiesAlive() > 0
		Return
	EndIf
	Int stopped = 0
	Int i = 5
	While i <= 9
		If i != 6
			Actor a = (GetAlias(i) as ReferenceAlias).GetActorReference()
			If a && !a.IsDead() && a.IsInCombat() && a.GetCombatTarget() != PlayerRef
				a.StopCombat()
				a.StopCombatAlarm()
				stopped += 1
			EndIf
		EndIf
		i += 1
	EndWhile
	AoT_Core.Log("[AoT] MQ40: end of the fight (" + asWhy + "), stopped " + stopped)
EndFunction

Bool Function AsvildAlive()
	Actor a = Asvild()
	Return a && !a.IsDead()
EndFunction

Actor Function Asvild()
	Return (GetAlias(5) as ReferenceAlias).GetActorReference()
EndFunction

Actor Function Dagrun()
	Return (GetAlias(6) as ReferenceAlias).GetActorReference()
EndFunction

ObjectReference Function Marker()
	Return (GetAlias(20) as ReferenceAlias).GetReference()
EndFunction
