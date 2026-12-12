Scriptname AoT_Contract extends Quest
{A generated guild contract (Fase 9, D038): one quest per archetype and hold, written by the
contract generator. The board starts it, which is only an offer (D026): the note waits in the
board. Taking the note opens the contract in the ledger (TryOpen); the death of the Boss closes
it (TryComplete); the attendant abandons it (TryAbandon). The stage only mirrors the ledger
(D012). Repeatable: the quest stops at the end and the board may offer it again, and the engine
fills the Dungeon alias again on each Start.
Aliases: 0 Hold, 1 Dungeon, 2 Target (Boss), 3 Board (external, the board quest), 4 Missive (the
note, created in the board).}

Int Property Band = 0 Auto
Int Property HoldIndex = -1 Auto
Int Property EventIndex = -1 Auto
Quest Property Counterpart Auto
{Situation contracts only (D042): the common contract of the same archetype and hold. Both fill
the same places, so the board retires its untaken offer before it starts the situation.}
Quest Property Counterpart2 Auto
{Fase 10 (D047): a second quest of the same places (the A2 lair contract has the common contract
as Counterpart and the emergency call as Counterpart2). The board never offers one while the
other runs.}
Quest Property Counterpart3 Auto
{Fase 10 (D047): a third quest of the same places (the S2 dwemer contract shares them with the
common contract, the emergency call and the A2 lair contract).}
Int Property Kind = 0 Auto
{Fase 18 etapa 6 (D204, D253): the kind of the mission in the ledger. 0 is a board contract and writes nothing; 1 to 15
go to aot_contract_kind when the contract opens (1 side mission, 2 guild only).}

; Stages: 0 offered, 20 hunt, 100 complete, 105 failed or abandoned, 110 retired offer.

ObjectReference Function NoteRef()
	ReferenceAlias a = GetAlias(4) as ReferenceAlias
	If a
		Return a.GetReference()
	EndIf
	Return None
EndFunction

Actor Function TargetActor()
	ReferenceAlias a = GetAlias(2) as ReferenceAlias
	If a
		Return a.GetActorReference()
	EndIf
	Return None
EndFunction

Location Function DungeonLocation()
	LocationAlias a = GetAlias(1) as LocationAlias
	If a
		Return a.GetLocation()
	EndIf
	Return None
EndFunction

Bool Function IsOfferable()
	{A started quest is worth offering only with a living Boss and a note in the board.}
	Actor t = TargetActor()
	Return t && !t.IsDead() && NoteRef() && DungeonLocation()
EndFunction

Location Function ListLocation()
	{D431: the place the abandon list shows for this contract, never empty: the Dungeon (alias 1); a mission without one
	(gather and crafted work) answers its hold (alias 0). The courier answers the recipient's city.}
	Location loc = DungeonLocation()
	If loc
		Return loc
	EndIf
	LocationAlias a = GetAlias(0) as LocationAlias
	If a
		Return a.GetLocation()
	EndIf
	Return None
EndFunction

Bool Function LacksTarget()
	{D137, D256: a started quest with a place and no Boss; the board forbids that place. A mission whose alias 2 is not an
	actor answers False.}
	Return DungeonLocation() && !TargetActor()
EndFunction

Function TryOpen()
	{The player took the note: the contract opens in the ledger and the hunt starts.}
	If !IsRunning() || GetStage() >= 20
		Return
	EndIf
	Int id = AoT_Core.FindOpenContract(self as Quest)
	Bool opened = False
	If id == 0
		id = AoT_Core.OpenContract(self as Quest, Band)
		opened = id > 0
		If id > 0 && Kind > 0
			AoT_Core.SetContractKind(id, Kind)
		EndIf
	EndIf
	Debug.Trace("[AoT] TryOpen " + self + " band=" + Band + " hold=" + HoldIndex + " -> id=" + id + " dungeon=" + DungeonLocation())
	If id > 0
		StorageUtil.SetFormValue(None, "aot_own_q" + id, self as Quest)
		MirrorStage(20)
		SetObjectiveDisplayed(20)
		AoT_Crystals.Arm(self)
		; Fase 19 etapa 13 (D582): the rival draw, once, when the ledger entry is new
		If opened
			AoT_Rivals.Roll(self, id)
		EndIf
	EndIf
EndFunction

Bool Function TryComplete()
	{Fase 14 etapa 2 (Reportar): the work is done, and the contract waits for the report at the attendant
	(aot_to_report), who pays the points and the gold (Deliver). Calling it again changes nothing.}
	Int id = AoT_Core.FindOpenContract(self as Quest)
	If id == 0
		Debug.Trace("[AoT] TryComplete no open contract on " + self)
		Return False
	EndIf
	If !StorageUtil.FormListHas(None, "aot_to_report", self as Quest)
		StorageUtil.FormListAdd(None, "aot_to_report", self as Quest, False)
		SetObjectiveCompleted(20)
		Debug.Trace("[AoT] contract done, to report: id=" + id + " " + self)
	EndIf
	Return True
EndFunction

Int Function MissionGoldClass()
	{D400: the gold class of the mission (AoT_Core.GoldFor). The dungeon, situation and emergency contracts are combat (0);
	a subclass of another class answers its own.}
	Return 0
EndFunction

Int Function MissionPointType()
	{D402: the point type of the mission (AoT_Core.PointsFor). Combat (0) here; a subclass of another type answers its own.}
	Return 0
EndFunction

Int Function DeliveryGold(Int aiClass)
	{D525: the gold the guild puts on the player at the delivery: GoldFor of the class and band (D400). A subclass whose
	reward was paid elsewhere answers 0.}
	Return AoT_Core.GoldFor(aiClass, Band)
EndFunction

String Function DeliveryGoldNote(Int aiGold)
	{D525: the gold field of the delivery line (AoT_Core.LogDelivery): the number, or where the reward went.}
	Return aiGold as String
EndFunction

Bool Function Deliver()
	{Fase 14 etapa 2: reported at the attendant. The ledger closes as completed (the band's points times the weight of the
	mission's type, D402) and the gold of the mission's class and band is paid (AoT_Core.GoldFor, D400); then the quest
	ends as before.}
	Int id = AoT_Core.FindOpenContract(self as Quest)
	If id == 0
		StorageUtil.FormListRemove(None, "aot_to_report", self as Quest, True)
		Debug.Trace("[AoT] Deliver no open contract on " + self)
		Return False
	EndIf
	Int goldClass = MissionGoldClass()
	Int pointType = MissionPointType()
	Bool ok = AoT_Core.CompleteContractTyped(id, pointType)
	Int gold = 0
	If ok
		gold = DeliveryGold(goldClass)
		If gold > 0
			Game.GetPlayer().AddItem(Game.GetForm(0x0000000F), gold)
		EndIf
		AoT_Core.LogDelivery(id, goldClass, Band, DeliveryGoldNote(gold), pointType)
		CompleteShownObjectives()
		MirrorStage(100)
		Finish(id)
	EndIf
	Debug.Trace("[AoT] Deliver id=" + id + " -> " + ok + " gold=" + gold + " points=" + AoT_Core.GetPoints())
	Return ok
EndFunction

Int[] Function OwnObjectives()
	{D446: the objectives the quests of this class have. Asking a quest for one it does not have writes a line in the
	Papyrus log, so only these are asked. A subclass with others answers its own.}
	Int[] a = new Int[1]
	a[0] = 20
	Return a
EndFunction

Function CompleteShownObjectives()
	{D430: a delivered contract leaves the journal. Every objective still shown and open is completed before the stage and
	the stop (a quest stopped with an open objective stays in the Miscellaneous list, D105), for every subclass: they all
	deliver through the base. An objective never shown is left alone, so the notice of a step the player did not see does
	not appear. D446: only the objectives of the class (OwnObjectives); the lines are built only for the debug log.}
	Bool dbg = AoT_Core.DebugLogOn()
	String before = ""
	If dbg
		before = ShownObjectives()
	EndIf
	Int[] a = OwnObjectives()
	Int i = 0
	While i < a.Length
		CompleteIfShown(a[i])
		i += 1
	EndWhile
	If dbg
		AoT_Core.Log("[AoT] Contract: objectives completed on delivery, " + before + " -> " + ShownObjectives() + ", " + self)
	EndIf
EndFunction

Function CompleteIfShown(Int aiObjective)
	If IsObjectiveDisplayed(aiObjective) && !IsObjectiveCompleted(aiObjective) && !IsObjectiveFailed(aiObjective)
		SetObjectiveCompleted(aiObjective)
	EndIf
EndFunction

String Function ShownObjectives()
	{displayed/completed/failed of the class's objectives, for the debug line.}
	String line = ""
	Int[] a = OwnObjectives()
	Int i = 0
	While i < a.Length
		If i > 0
			line += " "
		EndIf
		line += a[i] + "=" + ObjectiveState(a[i])
		i += 1
	EndWhile
	Return line
EndFunction

Bool Function TryAbandon()
	Int id = AoT_Core.FindOpenContract(self as Quest)
	If id == 0
		Debug.Trace("[AoT] TryAbandon no open contract on " + self)
		Return False
	EndIf
	Bool ok = AoT_Core.AbandonContractTyped(id, MissionPointType())
	Debug.Trace("[AoT] AbandonContract id=" + id + " -> " + ok)
	If ok
		CloseObjectives()
		MirrorStage(105)
		Finish(id)
	EndIf
	Return ok
EndFunction

Function CloseObjectives()
	{D106: an abandoned contract leaves the journal. Hiding the objective and stopping the quest left it in the
	Miscellaneous list (D105, R1170 item 2), so the objectives are failed before the stage and the stop, the order the
	Missives family of mods uses to give up a quest. The line reads objective 20 before and after (debug log only).}
	If !AoT_Core.DebugLogOn()
		FailAllObjectives()
		Return
	EndIf
	String before = ObjectiveState(20)
	FailAllObjectives()
	AoT_Core.Log("[AoT] Contract: objectives failed on abandon, obj20 " + before + " -> " + ObjectiveState(20) + ", " + self)
EndFunction

String Function ObjectiveState(Int aiObjective)
	{displayed/completed/failed of one objective, for the debug line.}
	Return IsObjectiveDisplayed(aiObjective) + "/" + IsObjectiveCompleted(aiObjective) + "/" + IsObjectiveFailed(aiObjective)
EndFunction

Bool Function TryExpire()
	{Generated contracts do not expire in Fase 9; kept for the shape of the 2b contract.}
	Return False
EndFunction

Function Retire()
	{An offer nobody took: the note leaves the board and the quest stops, free for the next offer.}
	If !IsRunning() || GetStage() >= 20
		Return
	EndIf
	ObjectReference note = NoteRef()
	ObjectReference board = StorageUtil.GetFormValue(self as Quest, "aot_offer_board", None) as ObjectReference
	If note && board
		board.RemoveItem(note, 1, True)
	EndIf
	If note
		note.Delete()
	EndIf
	MirrorStage(110)
	Stop()
	Debug.Trace("[AoT] retired offer " + self)
EndFunction

Bool Function WaitStopped()
	{After Retire or Stop: wait until the engine let the quest go, so that it can start again in
	the same refresh (D042). True when it stopped within 3 s.}
	Int n = 0
	While (IsRunning() || IsStopping()) && n < 30
		Utility.Wait(0.1)
		n += 1
	EndWhile
	Return !IsRunning()
EndFunction

Function Finish(Int aiId)
	{End of a taken contract: the note leaves the player and the quest stops (repeatable). The crystal kill event
	is released first (D143). Fase 19 etapa 13 (D586): the rival group of the contract, if any, leaves with it.}
	AoT_Crystals.Disarm(self)
	AoT_Rivals.Ended(self)
	ObjectReference note = NoteRef()
	If note
		Game.GetPlayer().RemoveItem(note, 1, True)
		note.Delete()
	EndIf
	If aiId > 0
		StorageUtil.UnsetFormValue(None, "aot_own_q" + aiId)
	EndIf
	StorageUtil.FormListRemove(None, "aot_to_report", self as Quest, True)
	Stop()
EndFunction

Function MirrorStage(Int aiStage)
	{Journal mirror only. Nothing listens to the stage, so this cannot re-enter.}
	If !IsStageDone(aiStage)
		SetStage(aiStage)
	EndIf
EndFunction