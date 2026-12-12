Scriptname AoT_RequestTrap extends AoT_Contract
{Fase 18 etapa 8b (D276 to D278): an NPC request with the ambush behaviour (emboscar). Offered and accepted as the other
requests (stage 10, then TryOpen, 20); the giver lies. Fase 18 etapa 8a1 (D296): the request line carries no sign
(perceive.mode none), and the decline is the one of the other requests. When the player enters the place (alias 1), or the chest of the place loads (alias 2, the anchor), the
hostile group of FoeA and FoeB is placed at the chest (stage 30). The group dead completes the work (Deliver, 100). The
death of the player closes nothing. The giver never turns hostile (D276).
Cleanup (D278): the placed actors are held in a script array, which keeps them persistent, so their ids are never
reused while the quest knows them. Abandon (105), a retired offer (110) and any Finish disable and delete each of them,
alive or dead, and drop the array; neither call needs the place loaded. At 100 the bodies are only deleted, not
disabled. Fase 19 etapa 8 conserto 1 (D905, D906): Delete on a body does not wait for the place to unload (the f19-sg6
retest lost two of three bodies, and the reward in them, 15 s after the delivery), so at 100 an ambush that carried its
reward hands the bodies to the dispatcher (AoT_RequestDispatchAlias.Keep) instead, and they are deleted when the player is
out of the place; an ambush sprung by a save without the wallets is deleted at 100 as before.
Fase 18 etapa 8a1 (D291 to D295): the giver is placed beside the counter of the hall after the start, the player
leaving the hall retires the offer (alias 6, cell loads), and the giver leaves with the request.
Fase 19 etapa 8 (D525 to D527): the reward rides with the ambush. When it springs, GoldFor(1, band) goes into the
inventory of the placed foes, and the delivery pays no gold; an ambush sprung by a save without the wallets is paid at
the delivery as before.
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
; D526, D527: the reward of this ambush went into the wallets of the placed foes. A script variable, not a property: a
; save made before it existed loads it as False, so an ambush sprung by that save is still paid at the delivery.
Bool _walletPlaced = False
Int _walletGold = 0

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
	FillWallets()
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

Function FillWallets()
	{D526: the reward of the request rides with the ambush, not with the guild: GoldFor(1, band) of this moment (the
	settings percentage, D403, and the rank bonus, D231) goes into the inventory of the placed foes, split evenly, the
	remainder on the first. The bodies stay lootable (D278). The flag is set before any gold moves, so a delivery can
	never pay twice.}
	_walletPlaced = True
	_walletGold = AoT_Core.GoldFor(MissionGoldClass(), Band)
	If _walletGold <= 0 || _nFoes <= 0
		AoT_Core.Log("[AoT] Request: ambush wallet " + _walletGold + " gold on " + _nFoes + " foes, nothing to carry, " + self)
		Return
	EndIf
	Int share = _walletGold / _nFoes
	Int rest = _walletGold - share * _nFoes
	Form septim = Game.GetForm(0x0000000F)
	String after = ""
	Int i = 0
	While i < _nFoes
		ObjectReference r = _foes[i]
		Int n = share
		If i == 0
			n += rest
		EndIf
		If r
			If n > 0
				r.AddItem(septim, n, True)
			EndIf
			after += " " + r.GetItemCount(septim)
		EndIf
		i += 1
	EndWhile
	AoT_Core.Log("[AoT] Request: ambush wallet " + _walletGold + " gold on " + _nFoes + " foes, " + share + " each and " + rest + " more on the first, band " + Band + ", after=" + after + ", " + self)
EndFunction

Bool Function WalletPlaced()
	{D527: True when this ambush carries the reward; False before the ambush and for one sprung by a save without it.
	Read by tests.}
	Return _walletPlaced
EndFunction

Int Function WalletGold()
	{D526: the gold put in the wallets of this ambush (0 without them); read by tests.}
	Return _walletGold
EndFunction

Int Function DeliveryGold(Int aiClass)
	{D525: the guild pays nothing at the delivery of an ambush that carried its reward; an ambush sprung by a save
	without the wallets (D527) is paid as before.}
	If _walletPlaced
		Return 0
	EndIf
	Return Parent.DeliveryGold(aiClass)
EndFunction

String Function DeliveryGoldNote(Int aiGold)
	{D525: the delivery line says 0 and where the reward went.}
	If _walletPlaced
		Return (aiGold as String) + ",in-ambush-wallets:" + _walletGold
	EndIf
	Return Parent.DeliveryGoldNote(aiGold)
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

Bool Function HandBodies()
	{D905: the delivery of an ambush that carried its reward leaves the bodies, with the reward, for the player to loot.
	The quest stops at the delivery, so the dispatcher (always running) holds them until the player is out of the place.
	False, with a line, when there is no dispatcher: the bodies are deleted as before.}
	AoT_RequestDispatchAlias d = AoT_RequestGiver.Dispatcher()
	If !d
		AoT_Core.Log("[AoT] Request: no dispatcher to keep the bodies, deleted at the delivery, " + self)
		Return False
	EndIf
	d.Keep(_foes, _nFoes, DungeonLocation())
	Return True
EndFunction

Function Release(Bool abKeepBodies)
	{D278: every placed actor leaves with the quest. Disable and Delete act on the reference itself, loaded or not; the
	array is dropped last, which ends the persistence it gave them. D905: at 100, with the reward on the bodies
	(_walletPlaced), the bodies go to the dispatcher instead of the Delete here.}
	PO3_Events_Form.UnregisterForActorKilled(self)
	Bool handed = False
	If abKeepBodies && _walletPlaced && _nFoes > 0
		handed = HandBodies()
	EndIf
	Int i = 0
	While i < _nFoes && !handed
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
		AoT_Core.Log("[AoT] Request: " + _nFoes + " placed actors released, bodies kept " + abKeepBodies + ", handed " + handed + ", " + self)
	EndIf
	_foes = new ObjectReference[1]
	_nFoes = 0
	_sprung = False
	_walletPlaced = False
	_walletGold = 0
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
