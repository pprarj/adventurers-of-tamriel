Scriptname AoT_RequestTrap extends AoT_Contract
{Fase 18 etapa 8b (D276 to D278): an NPC request with the ambush behaviour (emboscar). Offered and accepted as the other
requests (stage 10, then TryOpen, 20); the giver lies. Fase 18 etapa 8a1 (D296): the request line carries no sign
(perceive.mode none), and the decline is the one of the other requests. When the player enters the place (alias 1), or the chest of the place loads (alias 2, the anchor), the
hostile group of FoeA and FoeB is placed at the chest (stage 30). The group dead completes the work (Deliver, 100). The
death of the player closes nothing. The giver never turns hostile (D276).
Cleanup (D278): the placed actors are held in a script array, which keeps them persistent, so their ids are never
reused while the quest knows them. Abandon (105), a retired offer (110) and any Finish disable and delete each of them,
alive or dead, and drop the array; neither call needs the place loaded. At 100 the bodies are only deleted, not
disabled, so the engine removes them once they are no longer loaded.
Fase 18 etapa 8a1 (D291 to D295): the giver is placed beside the counter of the hall after the start, the player
leaving the hall retires the offer (alias 6, cell loads), and the giver leaves with the request.
Aliases: 0 Hold, 1 Dungeon, 2 Chest, 6 Player, 7 City (the seat of the hold), 8 Giver.}

; Stages: 10 offered by the giver, 20 go to the place, 30 the ambush sprung, 100 complete, 105 failed or abandoned,
; 110 retired.

Int[] Function OwnObjectives()
	{D446: the objectives of this class's quests.}
	Int[] a = new Int[2]
	a[0] = 20
	a[1] = 30
	Return a
EndFunction

Int Function MissionGoldClass()
	{D400: the ambush request is client work (gold class 1), though it ends in a fight: the giver hired the player.}
	Return 1
EndFunction

Int Function MissionPointType()
	{D435: a request is worth more than the board (point type 9, weight 4).}
	Return 9
EndFunction

Form Property FoeA Auto
Int Property FoeACount = 0 Auto
Form Property FoeB Auto
Int Property FoeBCount = 0 Auto

ObjectReference[] _foes
Int _nFoes = 0
Bool _sprung = False
Bool _closing = False
Bool _groupDead = False

Bool _leaving = False

Actor Function GiverActor()
	ReferenceAlias a = GetAlias(8) as ReferenceAlias
	If a
		Return a.GetActorReference()
	EndIf
	Return None
EndFunction

Location Function CityLocation()
	LocationAlias a = GetAlias(7) as LocationAlias
	If a
		Return a.GetLocation()
	EndIf
	Return None
EndFunction

ObjectReference Function ChestRef()
	ReferenceAlias a = GetAlias(2) as ReferenceAlias
	If a
		Return a.GetReference()
	EndIf
	Return None
EndFunction

Bool Function IsOfferable()
	{No note: the giver offers it. The chest that anchors the group, and the place; the giver comes after (D291).}
	Return ChestRef() && DungeonLocation()
EndFunction

Bool Function LacksTarget()
	{Alias 2 is the chest, never an actor; an offer that is not offerable does not forbid its place (D256).}
	Return False
EndFunction

Bool Function IsOver()
	Return !IsRunning() || IsStageDone(100) || IsStageDone(105) || IsStageDone(110)
EndFunction

Function PlayerMoved(Location akNewLoc)
	{Called by the Player alias. An accepted request springs when the player enters the place; an offer not accepted
	leaves by the cell load out of the hall (D295), not here.}
	If _sprung || IsOver() || GetStage() < 20
		Return
	EndIf
	Location dun = DungeonLocation()
	If akNewLoc && dun && (akNewLoc == dun || dun.IsChild(akNewLoc))
		Spring("the player entered " + akNewLoc)
	EndIf
EndFunction

Function ChestLoaded()
	{Called by the Chest alias: the second trigger, for a place the player reaches without a location change.}
	If _sprung || GetStage() < 20 || IsOver()
		Return
	EndIf
	Spring("the chest loaded")
EndFunction

Function GiverDied()
	{Called by the Giver alias. Before the player accepted, the offer leaves; after, the trap stands.}
	If IsOver()
		Return
	EndIf
	AoT_Core.Log("[AoT] Request: the giver died at stage " + GetStage() + ", " + self)
	If GetStage() < 20
		Retire()
	EndIf
EndFunction

Function Spring(String asWhy)
	ObjectReference chest = ChestRef()
	If _sprung || _closing || !chest
		Return
	EndIf
	_sprung = True
	_groupDead = False
	_foes = new ObjectReference[8]
	_nFoes = 0
	Place(FoeA, FoeACount, chest)
	Place(FoeB, FoeBCount, chest)
	If _nFoes == 0
		_sprung = False
		AoT_Core.Log("[AoT] Request: ambush not placed (no base), " + self)
		Return
	EndIf
	PO3_Events_Form.RegisterForActorKilled(self)
	SetObjectiveCompleted(20)
	MirrorStage(30)
	SetObjectiveDisplayed(30)
	AoT_Core.Log("[AoT] Request: ambush sprung, " + asWhy + ", " + _nFoes + " foes at " + chest + ", " + self)
EndFunction

Function Place(Form akBase, Int aiCount, ObjectReference akAt)
	Int i = 0
	While akBase && i < aiCount && _nFoes < _foes.Length
		ObjectReference r = akAt.PlaceAtMe(akBase, 1, False, False)
		If r
			_foes[_nFoes] = r
			_nFoes += 1
		EndIf
		i += 1
	EndWhile
EndFunction

Int Function PlacedCount()
	{The placed actors the quest holds now (0 before the ambush and after the cleanup); read by tests.}
	Return _nFoes
EndFunction

ObjectReference Function PlacedAt(Int aiIndex)
	If aiIndex < 0 || aiIndex >= _nFoes
		Return None
	EndIf
	Return _foes[aiIndex]
EndFunction

Int Function AliveFoes()
	Int alive = 0
	Int i = 0
	While i < _nFoes
		Actor a = _foes[i] as Actor
		If a && !a.IsDead()
			alive += 1
		EndIf
		i += 1
	EndWhile
	Return alive
EndFunction

Bool Function IsFoe(Actor akActor)
	Int i = 0
	While i < _nFoes
		If _foes[i] == akActor
			Return True
		EndIf
		i += 1
	EndWhile
	Return False
EndFunction

Event OnActorKilled(Actor akVictim, Actor akKiller)
	If !_sprung || _closing || !IsFoe(akVictim)
		Return
	EndIf
	If AliveFoes() > 0
		Return
	EndIf
	; D647: two foes dying together send two events, and AliveFoes() calls other objects, so both can get here. The
	; check and the claim of _groupDead have no call between them: only the first event delivers.
	If _groupDead
		Return
	EndIf
	_groupDead = True
	PO3_Events_Form.UnregisterForActorKilled(self)
	SetObjectiveCompleted(30)
	AoT_Core.Log("[AoT] Request: the ambush group is dead, " + self)
	Deliver()
EndEvent

Function Release(Bool abKeepBodies)
	{D278: every placed actor leaves with the quest. Disable and Delete act on the reference itself, loaded or not; the
	array is dropped last, which ends the persistence it gave them.}
	PO3_Events_Form.UnregisterForActorKilled(self)
	Int i = 0
	While i < _nFoes
		ObjectReference r = _foes[i]
		If r
			If !abKeepBodies
				r.Disable()
			EndIf
			r.Delete()
		EndIf
		i += 1
	EndWhile
	If _nFoes > 0
		AoT_Core.Log("[AoT] Request: " + _nFoes + " placed actors released, bodies kept " + abKeepBodies + ", " + self)
	EndIf
	_foes = new ObjectReference[1]
	_nFoes = 0
	_sprung = False
EndFunction

Function Retire()
	{Fase 18 etapa 8a conserto 2 (D230): one retire at a time; a call while one runs is skipped (the check and the
	claim of _leaving have no call between them).}
	If _leaving
		Return
	EndIf
	_leaving = True
	If !IsRunning() || GetStage() >= 20
		_leaving = False
		Return
	EndIf
	_closing = True
	Release(False)
	AoT_RequestGiver.Remove(self)
	Parent.Retire()
	_closing = False
	_leaving = False
EndFunction

Function Finish(Int aiId)
	{Delivered, failed or abandoned: the group leaves with the contract (D278).}
	_closing = True
	Release(IsStageDone(100))
	AoT_RequestGiver.Remove(self)
	Parent.Finish(aiId)
	_closing = False
EndFunction
