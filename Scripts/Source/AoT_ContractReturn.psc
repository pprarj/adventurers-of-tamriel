Scriptname AoT_ContractReturn extends AoT_ContractRescue
{Fase 18 etapa 7b (D265 to D269): the rescue whose person goes back alone. Found and freed as in the rescue (D263); once
freed she does not follow the player: she walks alone to the exterior door of the hall of HoldIndex (D266), by a Travel
package override (vanilla defaultTravelToLinkCustom01) on her linked ref LinkCustom01, set to that door (D267). The end
of that package at the door reports the arrival; her loads and location changes, and the player's, look for her at
the door too. A single game-time timer, armed when she is freed, moves her to the door while neither she nor the door
is loaded (D268), the only chain of the type. At the door a hold package keeps her there; the work is done and the
report at the attendant pays (100). Her death on the way fails the contract (105); the abandon and the end delete her.
Aliases: 0 Hold, 1 Dungeon, 2 Chest, 3 Board (external), 4 Missive, 5 Person, 6 Player.}

; Stages: 0 offered, 20 find and free, 30 she walks back, 100 complete, 105 failed or abandoned, 110 retired offer.

Package _travel = None
Package _stay = None
Keyword _link = None
Faction _captiveR = None
ObjectReference _door = None
Bool _sent = False
Bool _arrived = False
Bool _ending = False
Int _endsAway = 0

Function FormsR()
	{D207: the vanilla forms of the walk, read once by GetFormFromFile.}
	If !_travel
		_travel = Game.GetFormFromFile(0x0235E0, "Skyrim.esm") as Package
	EndIf
	If !_stay
		_stay = Game.GetFormFromFile(0x101C01, "Skyrim.esm") as Package
	EndIf
	If !_link
		_link = Game.GetFormFromFile(0x05D5E6, "Skyrim.esm") as Keyword
	EndIf
	If !_captiveR
		_captiveR = Game.GetFormFromFile(0x05ADD2, "Skyrim.esm") as Faction
	EndIf
EndFunction

ObjectReference Function Door()
	{D266: the exterior door of the hall of HoldIndex (aot_ret_door of missions.json, in the hall's interior plugin).}
	If !_door
		String plug = JsonUtil.GetStringValue(AoT_Attendant.HallsPath(), "aot_hall_plugin_" + HoldIndex, "")
		String mis = AoT_ContractsCtl.MissionsPath()
		If plug != "" && JsonUtil.IntListCount(mis, "aot_ret_door") > HoldIndex
			Int lid = JsonUtil.IntListGet(mis, "aot_ret_door", HoldIndex)
			If lid > 0
				_door = Game.GetFormFromFile(lid, plug) as ObjectReference
			EndIf
		EndIf
	EndIf
	Return _door
EndFunction

Bool Function AtDoor(Actor akP, ObjectReference akDoor)
	{Arrived: the worldspace of the door and within aot_ret_arrive_radius of it.}
	WorldSpace w = akDoor.GetWorldSpace()
	If !w || akP.GetWorldSpace() != w
		Return False
	EndIf
	Float r = JsonUtil.GetIntValue(AoT_ContractsCtl.MissionsPath(), "aot_ret_arrive_radius", 1024) as Float
	Return akP.GetDistance(akDoor) <= r
EndFunction

Float Function FallbackHours(Actor akP, ObjectReference akDoor)
	{D268: hours_min + units / units_per_hour, between hours_min and hours_max; units is the straight distance to the
	door in its worldspace, or far_units from an interior or another worldspace.}
	String mis = AoT_ContractsCtl.MissionsPath()
	Float lo = JsonUtil.GetIntValue(mis, "aot_ret_hours_min", 2) as Float
	Float hi = JsonUtil.GetIntValue(mis, "aot_ret_hours_max", 12) as Float
	Float per = JsonUtil.GetIntValue(mis, "aot_ret_units_per_hour", 12000) as Float
	Float units = JsonUtil.GetIntValue(mis, "aot_ret_far_units", 72000) as Float
	WorldSpace w = akDoor.GetWorldSpace()
	If w && akP.GetWorldSpace() == w
		units = akP.GetDistance(akDoor)
	EndIf
	If per <= 0.0
		per = 12000.0
	EndIf
	Float h = lo + units / per
	If h > hi
		h = hi
	EndIf
	If h < lo
		h = lo
	EndIf
	Return h
EndFunction

Function Hold()
	{The captive state of the rescue, until she is sent home.}
	If _sent || _ending
		Return
	EndIf
	Parent.Hold()
EndFunction

Function TryOpen()
	If IsRunning() && GetStage() < 20
		_sent = False
		_arrived = False
		_endsAway = 0
	EndIf
	Parent.TryOpen()
EndFunction

Function Free()
	{D267: the player activated her after the note: she leaves the captive state and walks to the door of the hall. The
	fallback timer is armed here (D268).}
	If _sent || _ending || !IsRunning() || GetStage() < 20 || IsStageDone(100) || IsStageDone(105)
		Return
	EndIf
	Actor p = PersonActor()
	If !p || p.IsDead()
		Return
	EndIf
	FormsR()
	ObjectReference d = Door()
	If !d || !_travel || !_link
		AoT_Core.Log("[AoT] Return: no door or package for hall " + HoldIndex + " (door " + d + ", travel " + _travel + ", link " + _link + "), she stays, " + self)
		Return
	EndIf
	_sent = True
	_endsAway = 0
	p.RemoveFromFaction(_captiveR)
	p.SetDontMove(False)
	PO3_SKSEFunctions.SetLinkedRef(p, d, _link)
	ActorUtil.AddPackageOverride(p, _travel, 100, 1)
	p.EvaluatePackage()
	MirrorStage(30)
	SetObjectiveCompleted(20)
	SetObjectiveDisplayed(30)
	Float h = FallbackHours(p, d)
	RegisterForSingleUpdateGameTime(h)
	AoT_Core.Log("[AoT] Return: freed " + p + ", walking to door " + d + " of hall " + HoldIndex + " (linked " + p.GetLinkedRef(_link) + ", package " + p.GetCurrentPackage() + "), fallback in " + h + " h, " + self)
EndFunction

Function Reapply(String asWhy)
	{Each game load and each load of her 3D set her linked ref again (whether PO3 saves it is not documented) and make
	her pick her package again.}
	If !_sent || _ending || !IsRunning()
		Return
	EndIf
	Actor p = PersonActor()
	ObjectReference d = Door()
	If !p || !d || p.IsDead()
		Return
	EndIf
	FormsR()
	If _arrived
		PO3_SKSEFunctions.SetLinkedRef(p, d, None)
	Else
		PO3_SKSEFunctions.SetLinkedRef(p, d, _link)
	EndIf
	p.EvaluatePackage()
	AoT_Core.Log("[AoT] Return: linked ref set again (" + asWhy + "), arrived " + _arrived + ", package " + p.GetCurrentPackage() + ", " + self)
EndFunction

Function PackageEnded(Package akOld)
	{D267: the Travel package ends when she reaches the door (its template completes on success). An end away from the
	door (combat, a broken path) is logged, three times at most; the override stays and she takes it again.}
	If !_sent || _arrived || _ending
		Return
	EndIf
	FormsR()
	If akOld != _travel
		Return
	EndIf
	Actor p = PersonActor()
	ObjectReference d = Door()
	If !p || !d || p.IsDead()
		Return
	EndIf
	If AtDoor(p, d)
		Arrive("package end")
	ElseIf _endsAway < 3
		_endsAway += 1
		AoT_Core.Log("[AoT] Return: travel package ended away from the door (" + p.GetDistance(d) + " u, cell " + p.GetParentCell() + "), " + self)
	EndIf
EndFunction

Function CheckOut(String asWhy)
	{D267: her loads and location changes, and the player's location changes, look for her at the door: the arrival a
	package end did not report (out of sight).}
	If !_sent || _arrived || _ending || !IsRunning()
		Return
	EndIf
	Actor p = PersonActor()
	ObjectReference d = Door()
	If p && d && !p.IsDead() && AtDoor(p, d)
		Arrive("check: " + asWhy)
	EndIf
EndFunction

Function Arrive(String asHow)
	{D267: at the door. The travel override leaves and a hold package keeps her by the door (default linked ref); the
	work is done and waits for the report (TryComplete).}
	If !_sent || _arrived || _ending || !IsRunning() || IsStageDone(100) || IsStageDone(105)
		Return
	EndIf
	Actor p = PersonActor()
	ObjectReference d = Door()
	If !p || !d || p.IsDead()
		Return
	EndIf
	_arrived = True
	UnregisterForUpdateGameTime()
	FormsR()
	ActorUtil.RemovePackageOverride(p, _travel)
	PO3_SKSEFunctions.SetLinkedRef(p, d, None)
	ActorUtil.AddPackageOverride(p, _stay, 100, 1)
	p.EvaluatePackage()
	TryComplete()
	SetObjectiveCompleted(30)
	AoT_Core.Log("[AoT] Return: " + p + " arrived at door " + d + " of hall " + HoldIndex + " by " + asHow + " (" + DistText(p, d) + "), " + PlayerWhere(p, d) + ", to report, " + self)
EndFunction

String Function PlayerWhere(Actor p, ObjectReference d)
	{D305: where the player is when the fallback decides or she arrives: his cell, whether it is interior, his worldspace
	and the door's, and the two 3D states.}
	Actor pl = Game.GetPlayer()
	Cell pc = pl.GetParentCell()
	Bool inner = False
	If pc
		inner = pc.IsInterior()
	EndIf
	Return "player cell " + pc + " interior " + inner + " ws " + pl.GetWorldSpace() + ", door ws " + d.GetWorldSpace() + ", her loaded " + p.Is3DLoaded() + ", door loaded " + d.Is3DLoaded()
EndFunction

String Function DistText(Actor p, ObjectReference d)
	{D305: GetDistance only with the two in one worldspace and both with 3D. Otherwise n/a (two unloaded refs gave
	FLT_MAX in f18e7b) and the offset of the stored positions.}
	If p.GetWorldSpace() == d.GetWorldSpace() && p.Is3DLoaded() && d.Is3DLoaded()
		Return "" + p.GetDistance(d) + " u"
	EndIf
	Return "n/a, offset " + ((p.GetPositionX() - d.GetPositionX()) as Int) + "," + ((p.GetPositionY() - d.GetPositionY()) as Int) + "," + ((p.GetPositionZ() - d.GetPositionZ()) as Int)
EndFunction

Event OnUpdateGameTime()
	{D268: the fallback, the only chain of the type. At the door already: the arrival. She loaded, or the door loaded
	with the player in the door's worldspace (D304): again in aot_ret_retry_hours, never a move in front of the player.
	Otherwise (the player in an interior cell, the hall included, or in another worldspace) she is moved to the spot
	where the hall door lets the player out (aot_ret_spot) and arrives. Its exits: the arrival, the failure, the
	abandon and the end.}
	If !_sent || _arrived || _ending || !IsRunning() || IsStageDone(100) || IsStageDone(105)
		Return
	EndIf
	Actor p = PersonActor()
	ObjectReference d = Door()
	If !p || !d || p.IsDead()
		Return
	EndIf
	If AtDoor(p, d)
		Arrive("fallback, already at the door")
		Return
	EndIf
	String mis = AoT_ContractsCtl.MissionsPath()
	If p.Is3DLoaded() || (d.Is3DLoaded() && Game.GetPlayer().GetWorldSpace() == d.GetWorldSpace())
		Float h = JsonUtil.GetIntValue(mis, "aot_ret_retry_hours", 1) as Float
		RegisterForSingleUpdateGameTime(h)
		AoT_Core.Log("[AoT] Return: fallback refused (her loaded, or the door loaded with the player in its worldspace), " + PlayerWhere(p, d) + ", again in " + h + " h, " + self)
		Return
	EndIf
	Int k = HoldIndex * 3
	p.MoveTo(d, JsonUtil.FloatListGet(mis, "aot_ret_spot", k), JsonUtil.FloatListGet(mis, "aot_ret_spot", k + 1), JsonUtil.FloatListGet(mis, "aot_ret_spot", k + 2), False)
	Arrive("fallback move")
EndEvent

Function PersonDied(Actor akKiller)
	{D269: her death on the way fails the contract (105, the rescue's PersonDied); after the arrival nothing changes.}
	If _arrived
		Return
	EndIf
	If _sent
		AoT_Core.Log("[AoT] Return: she died on the way (killer " + akKiller + "), " + self)
	EndIf
	Parent.PersonDied(akKiller)
EndFunction

Function Release()
	{D269: the timer and the two overrides of the walk leave her, then the rescue's release deletes her.}
	UnregisterForUpdateGameTime()
	Actor p = PersonActor()
	If p
		FormsR()
		ActorUtil.RemovePackageOverride(p, _travel)
		ActorUtil.RemovePackageOverride(p, _stay)
	EndIf
	Parent.Release()
EndFunction

Function Finish(Int aiId)
	_ending = True
	Parent.Finish(aiId)
	_sent = False
	_arrived = False
	_endsAway = 0
	_ending = False
EndFunction
