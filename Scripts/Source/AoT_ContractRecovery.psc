Scriptname AoT_ContractRecovery extends AoT_ContractRelic
{Fase 18 etapa 6 (D252 to D255): item recovery, the first mission type of the missions plugin. The quest creates the
item in the chest at the end of the Dungeon (alias 2 Chest, ref type BossContainer; alias 5 Item). The item is a quest
object (D254): the player cannot drop or sell it while the contract runs. Taking it after the note completes objective 20
and shows objective 40 (bring it to the guild); the report at the attendant pays and takes the item. An offer that
leaves, or an abandoned contract, takes the item away, as the relic does. When the chest loads or resets without the
item and the player does not hold it, the chest alias puts a new one in it (D255).
Aliases: 0 Hold, 1 Dungeon, 2 Chest, 3 Board (external), 4 Missive, 5 Item.}

MiscObject Property ItemBase Auto
{The base object of the item, to place it again when the chest lost it.}

Bool _held = False
Bool _closing = False
; D258: the container the item of alias 5 was last moved into (None: the world, or not known yet)
ObjectReference _where = None
Bool _ensuring = False

; Stages: 0 offered, 20 recover, 40 bring it back, 100 complete, 105 failed or abandoned, 110 retired offer.

Int[] Function OwnObjectives()
	{D446: the objectives of this class's quests.}
	Int[] a = new Int[2]
	a[0] = 20
	a[1] = 40
	Return a
EndFunction

Int Function MissionGoldClass()
	{D400: the recovery and the lost item are client work (gold class 1), on the board and as a request.}
	Return 1
EndFunction

Int Function MissionPointType()
	{D402: client work (point type 1).}
	Return 1
EndFunction

Bool Function TryComplete()
	{The item reached the player: objective 20 done, objective 40 shown, and the contract waits for the report.}
	Bool ok = Parent.TryComplete()
	If ok
		MirrorStage(40)
		SetObjectiveDisplayed(40)
	EndIf
	Return ok
EndFunction

Function RelicMoved(ObjectReference akNewContainer)
	_where = akNewContainer
	_held = akNewContainer && akNewContainer == Game.GetPlayer()
	Parent.RelicMoved(akNewContainer)
	If !_held && !_closing && IsRunning() && IsStageDone(40) && !IsStageDone(100)
		; only a script or the console takes a quest object from the player: back to objective 20
		StorageUtil.FormListRemove(None, "aot_to_report", self as Quest, True)
		SetObjectiveDisplayed(40, False)
		SetObjectiveCompleted(20, False)
		AoT_Core.Log("[AoT] Recovery: the item left the player, back to objective 20, " + self)
	EndIf
EndFunction

Bool Function Deliver()
	If !_held
		StorageUtil.FormListRemove(None, "aot_to_report", self as Quest, True)
		Debug.Trace("[AoT-F18] Recovery: Deliver without the item on " + self)
		Return False
	EndIf
	Return Parent.Deliver()
EndFunction

Bool Function LacksTarget()
	{D256: alias 2 is the chest, never an actor; an offer that is not offerable does not forbid its place.}
	Return False
EndFunction

Function EnsureItem(String asWhy)
	{Called by the Chest alias when the chest loads or resets (D255). The item goes back into the chest only while the
	contract runs, before the player took it. D258: the item is in the chest when the alias ref was last moved into the
	chest and the chest holds one of its base; IsDeleted is not read. A lost item leaves the container it was last in
	before it is deleted, and the alias moves to the new one before that, so no change of the old one reaches the
	contract.}
	ObjectReference item = RelicRef()
	ObjectReference chest = ChestRef()
	Int count = -1
	If chest && ItemBase
		count = chest.GetItemCount(ItemBase)
	EndIf
	If !IsRunning() || _held || _closing || _ensuring || IsStageDone(100) || IsStageDone(105) || IsStageDone(110)
		Return
	EndIf
	If !chest || !ItemBase
		Return
	EndIf
	_ensuring = True
	; D260: an empty _where is not known, not lost. The start of a stopped quest gives the script variables their
	; initial values after the container event of the new item ran (f18e6-r2), so the chest with one of its base counts
	; as intact, and _where is written again here.
	If item && (!_where || _where == chest)
		If count < 1
			; the count may lag the load of the chest: read it once more before the item counts as lost
			Utility.Wait(1.0)
			count = chest.GetItemCount(ItemBase)
		EndIf
		If count >= 1
			If !_where
				_where = chest
			EndIf
			_ensuring = False
			Return
		EndIf
	EndIf
	ObjectReference fresh = chest.PlaceAtMe(ItemBase, 1, True, False)
	If !fresh
		Debug.Trace("[AoT-F18] Recovery: could not place the item again in " + chest + " on " + self)
		_ensuring = False
		Return
	EndIf
	ReferenceAlias a = GetAlias(5) as ReferenceAlias
	If a
		a.ForceRefTo(fresh)
	EndIf
	If item && item != fresh
		; the old one may still sit in a container: Delete alone leaves it there (D258)
		ObjectReference was = _where
		If !was
			was = chest
		EndIf
		was.RemoveItem(item, 1, True)
		item.Delete()
	EndIf
	chest.AddItem(fresh, 1, True)
	_where = chest
	_ensuring = False
	Debug.Trace("[AoT-F18] Recovery: item placed again (" + asWhy + ") in " + chest + " on " + self + ", was " + item + ", now " + fresh)
EndFunction

Function Retire()
	If !IsRunning() || GetStage() >= 20
		Return
	EndIf
	_closing = True
	Parent.Retire()
	_held = False
	_closing = False
EndFunction

Function Finish(Int aiId)
	{The item never stays with the player: delivered, it goes to the guild; abandoned, it leaves with the contract.}
	_closing = True
	ObjectReference item = RelicRef()
	If item && _held
		Game.GetPlayer().RemoveItem(item, 1, True)
		item.Delete()
	EndIf
	_held = False
	Parent.Finish(aiId)
	_closing = False
EndFunction
