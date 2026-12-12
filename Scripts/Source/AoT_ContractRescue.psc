Scriptname AoT_ContractRescue extends AoT_Contract
{Fase 18 etapa 7a (D261 to D263): the rescue, the second mission type of the missions plugin. The quest creates the
person at the chest at the end of the Dungeon (alias 2 Chest, ref type BossContainer; alias 5 Person, created At the
chest, D261). Until the player frees her she is a captive: the Protected alias, the vanilla CaptiveFaction and
SetDontMove keep her alive and in place (D263). After the note the player frees her by activating her (stage 30); she
then follows the player by a package override (ActorUtil, AoT_RescueFollowPlayer since D1055), never as a teammate. Leaving the Dungeon with
her completes the work, and the report at the attendant pays (stage 100). Her death after the note fails the contract
(105). The abandon, the failure, the end and a retired offer take the override away and delete her.
Aliases: 0 Hold, 1 Dungeon, 2 Chest, 3 Board (external), 4 Missive, 5 Person, 6 Player.}

; Stages: 0 offered, 20 find and free, 30 lead out, 100 complete, 105 failed or abandoned, 110 retired offer.

Faction _captive = None
Package _follow = None
Bool _freed = False
Bool _out = False
Bool _closing = False
Bool _followOwn = False

Int[] Function OwnObjectives()
	{D446: the objectives of this class's quests.}
	Int[] a = new Int[2]
	a[0] = 20
	a[1] = 30
	Return a
EndFunction

Int Function MissionGoldClass()
	{D400: the rescue, and the rescue whose person goes back alone, are client work (gold class 1).}
	Return 1
EndFunction

Int Function MissionPointType()
	{D402: client work (point type 1).}
	Return 1
EndFunction

Event OnInit()
	Forms()
EndEvent

Function Forms()
	{D207: the vanilla faction, read once by GetFormFromFile. D1055: the follow package is AoT_RescueFollowPlayer of the
	missions plugin (aot_rescue_follow of missions.json), a Package that uses the template FollowPlayer. FollowPlayer
	itself (Skyrim.esm 0x0750BE, the package up to 1.4.1) is a package template and does not run as an override, so a
	freed person stood where she was. A save whose freed person still carries it moves her to the new package here.}
	If !_captive
		_captive = Game.GetFormFromFile(0x05ADD2, "Skyrim.esm") as Faction
	EndIf
	If _followOwn
		Return
	EndIf
	Package own = None
	Int id = JsonUtil.GetIntValue(AoT_ContractsCtl.MissionsPath(), "aot_rescue_follow", 0)
	If id > 0
		own = Game.GetFormFromFile(id, AoT_ContractsCtl.MissionsPluginName()) as Package
	EndIf
	If !own
		Debug.Trace("[AoT] Rescue: no follow package (aot_rescue_follow=" + id + "), " + self)
		Return
	EndIf
	Package old = _follow
	_follow = own
	_followOwn = True
	If old && old != own && _freed && !_out && !_closing
		Actor p = PersonActor()
		If p && !p.IsDead()
			ActorUtil.RemovePackageOverride(p, old)
			ActorUtil.AddPackageOverride(p, _follow, 100, 1)
			p.EvaluatePackage()
			Debug.Trace("[AoT] Rescue: " + p + " moved from " + old + " to " + _follow + ", " + self)
		EndIf
	EndIf
EndFunction

ObjectReference Function ChestRef()
	ReferenceAlias a = GetAlias(2) as ReferenceAlias
	If a
		Return a.GetReference()
	EndIf
	Return None
EndFunction

Actor Function PersonActor()
	ReferenceAlias a = GetAlias(5) as ReferenceAlias
	If a
		Return a.GetActorReference()
	EndIf
	Return None
EndFunction

Bool Function IsOfferable()
	Actor p = PersonActor()
	Return ChestRef() && p && !p.IsDead() && NoteRef() && DungeonLocation()
EndFunction

Bool Function LacksTarget()
	{D256, D261: alias 2 is the chest, never an actor; an offer that is not offerable does not forbid its place.}
	Return False
EndFunction

Function Hold()
	{D263: a captive until freed, out of the hostiles' reach (CaptiveFaction) and standing still. Called by the Person
	alias on init and on each load of her 3D, the only time a hostile can reach her. D1055: a freed person only gets
	the follow package of this build (Forms).}
	If _closing
		Return
	EndIf
	If _freed
		Forms()
		Return
	EndIf
	Actor p = PersonActor()
	If !p || p.IsDead()
		Return
	EndIf
	Forms()
	p.AddToFaction(_captive)
	p.SetDontMove(True)
EndFunction

Function TryOpen()
	If IsRunning() && GetStage() < 20
		_freed = False
		_out = False
	EndIf
	Parent.TryOpen()
	Actor p = PersonActor()
	If p && p.IsDead()
		PersonDied(None)
	EndIf
EndFunction

Function Free()
	{The player activated her after the note: she leaves the captive state and follows the player (D263).}
	If _freed || _closing || !IsRunning() || GetStage() < 20 || IsStageDone(100) || IsStageDone(105)
		Return
	EndIf
	Actor p = PersonActor()
	If !p || p.IsDead()
		Return
	EndIf
	Forms()
	If !_follow
		Return
	EndIf
	_freed = True
	p.RemoveFromFaction(_captive)
	p.SetDontMove(False)
	ActorUtil.AddPackageOverride(p, _follow, 100, 1)
	p.EvaluatePackage()
	MirrorStage(30)
	SetObjectiveCompleted(20)
	SetObjectiveDisplayed(30)
	Debug.Trace("[AoT] Rescue: freed " + p + ", follow override " + _follow + ", running " + p.GetCurrentPackage() + ", " + self)
EndFunction

Function CheckOut(String asWhy)
	{D263: the work is done when the freed person is out of the Dungeon (children count, IsInLocation) with the player
	out too and near her. Leaving without her does not count, and nothing fails: she keeps the override and the check
	runs again on the next location change of either of them, or when her 3D loads.}
	If !_freed || _out || _closing || !IsRunning() || IsStageDone(100) || IsStageDone(105)
		Return
	EndIf
	Actor p = PersonActor()
	Location dun = DungeonLocation()
	If !p || p.IsDead() || !dun || p.IsInLocation(dun)
		Return
	EndIf
	Actor pc = Game.GetPlayer()
	If pc.IsInLocation(dun) || !Near(p, pc)
		AoT_Core.Log("[AoT] Rescue: " + p + " out of the place without the player near (" + asWhy + "), " + self)
		Return
	EndIf
	_out = True
	ActorUtil.RemovePackageOverride(p, _follow)
	p.EvaluatePackage()
	TryComplete()
	SetObjectiveCompleted(30)
	Debug.Trace("[AoT] Rescue: " + p + " led out of " + dun + " (" + asWhy + "), to report, " + self)
EndFunction

Bool Function Near(Actor akA, Actor akB)
	{Same worldspace, or the same interior cell, and within 4096 units: GetDistance needs one of the two.}
	WorldSpace w = akA.GetWorldSpace()
	If w
		If w != akB.GetWorldSpace()
			Return False
		EndIf
	ElseIf akB.GetWorldSpace() || akA.GetParentCell() != akB.GetParentCell()
		Return False
	EndIf
	Return akA.GetDistance(akB) <= 4096.0
EndFunction

Function PersonDied(Actor akKiller)
	{D263: her death after the note and before the work is done fails the contract (105). The ledger has no failed
	state, so it closes as an abandon. Before the note the offer just stops being offerable.}
	If _closing || _out || !IsRunning() || GetStage() < 20 || IsStageDone(100) || IsStageDone(105)
		Return
	EndIf
	Int id = AoT_Core.FindOpenContract(self as Quest)
	If id == 0
		Return
	EndIf
	Bool ok = AoT_Core.AbandonContractTyped(id, MissionPointType())
	AoT_Core.Log("[AoT] Rescue: the person died (killer " + akKiller + "), contract " + id + " failed -> " + ok + ", " + self)
	If ok
		CloseObjectives()
		MirrorStage(105)
		Finish(id)
	EndIf
EndFunction

Function Release()
	{The override and the captive state leave her, and she is deleted: the engine takes her away when her cell unloads.}
	Actor p = PersonActor()
	If !p
		Return
	EndIf
	Forms()
	ActorUtil.RemovePackageOverride(p, _follow)
	ActorUtil.RemovePackageOverride(p, Game.GetFormFromFile(0x0750BE, "Skyrim.esm") as Package)   ; D1055: the 1.4.1 one
	p.RemoveFromFaction(_captive)
	p.SetDontMove(False)
	p.Delete()
	AoT_Core.Log("[AoT] Rescue: released and deleted " + p + ", " + self)
EndFunction

Function Retire()
	If !IsRunning() || GetStage() >= 20
		Return
	EndIf
	_closing = True
	Release()
	Parent.Retire()
	_freed = False
	_out = False
	_closing = False
EndFunction

Function Finish(Int aiId)
	{Delivered, failed or abandoned: the person leaves with the contract (D263).}
	_closing = True
	Release()
	_freed = False
	_out = False
	Parent.Finish(aiId)
	_closing = False
EndFunction
