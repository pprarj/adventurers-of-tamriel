Scriptname AoT_GuildMasterPlayerAlias extends ReferenceAlias
{Fase 18 etapa 9 (D281 to D286): the masters of the halls, on the player (alias 0 of AoT_GuildMasters, Start Game
Enabled). Aliases 1 to 9 hold the master of each hall, in the order of aot_hall_holds of halls.json, and Masters holds
their bases in the same order. A master is born once per save, the first time the player is in its hall: placed at the
anchor of the hall row (aot_master_anchor_index), moved by the offset and the heading of the hall's style
(aot_master_place_<style> of missions.json), the mechanism of the giver (D292). It is never removed. Once all nine stand,
the alias stops listening to cell loads. PlayerRank mirrors the player's rank (-1 for a non member) for the conditions of
the master's lines (D284): set on each load, on each promotion (AoT_Promoted) and when the master greets.
Fase 18 etapa 8a conserto 2 (D229): the master is born on the close of the Loading Menu, not on a cell load (a hall that
comes back from the cell buffer sends no cell load). The load and the close both try; one try at a time (_busy, with
no call between the check and the claim), and a hall whose alias is filled is left as it is.
Fase 18 etapa 9 conserto 1 (D330 to D332): the master stands on its point. Once its 3D is loaded it is moved on the
point again and marked as don't move; each time it loads again (aliases 1 to 9, AoT_GuildMasterAlias) it goes back on
it (Repose).
Fase 18 etapa 9 conserto 2 (D335): the don't move mark does not hold the master against the default package's sandbox;
a wait point (Hold) does. D336: the ask returns at once and the offer runs on the next update, since the dispatcher
may make it wait.
Fase 18 etapa 9 conserto 3 (D350, D351): the alias package of aliases 1 to 9 holds the master at the wait point, which
is also its linked ref without keyword; one Hold runs at a time, so a master has one marker.
Fase 19 etapa 26 (D922, D924): the wait point is the master's marker of AoT_HoldMarkers, a ref of the plugin, never one
made by PlaceAtMe; each load puts every master born so far on it again (LoadPass).}

FormList Property Masters Auto
Quest Property Dispatch Auto
GlobalVariable Property PlayerRank Auto

Cell[] _halls
Int _nHalls = 0
Bool _all = False
Bool _busy = False
Actor _ask
Bool _holding = False

Event OnInit()
	Setup()
EndEvent

Event OnPlayerLoadGame()
	Setup()
EndEvent

Function Setup()
	{The hall cells, read once per load; the mod event and the rank; the cell where the player already is.}
	_halls = new Cell[16]
	_nHalls = JsonUtil.StringListCount(AoT_Attendant.HallsPath(), "aot_hall_holds")
	If Masters && _nHalls > Masters.GetSize()
		_nHalls = Masters.GetSize()
	EndIf
	If _nHalls > 9
		_nHalls = 9
	EndIf
	Int i = 0
	While i < _nHalls
		_halls[i] = AoT_RequestGiver.HallCell(i)
		i += 1
	EndWhile
	RegisterForModEvent("AoT_Promoted", "OnPromoted")
	; Fase 19 etapa 23 (D865): a name the other mod already gave a master goes back at every load
	AoT_Hall.ExcludeFromRealNames()
	AoT_Hall.RestoreMasterNames(GetOwningQuest())
	SyncRank()
	_all = AllPlaced()
	PO3_Events_Alias.UnregisterForCellFullyLoaded(self)
	If !_all
		RegisterForMenu("Loading Menu")
		TryHere()
	EndIf
EndFunction

Event OnMenuClose(String asMenuName)
	If asMenuName == "Loading Menu"
		TryHere()
	EndIf
EndEvent

Function TryHere()
	If _all || _busy
		Return
	EndIf
	_busy = True
	TryPlace(Game.GetPlayer().GetParentCell())
	_busy = False
EndFunction

Event OnPromoted(String asEventName, String asStrArg, Float afNumArg, Form akSender)
	SyncRank()
EndEvent

Function SyncRank()
	If PlayerRank
		PlayerRank.SetValueInt(AoT_Core.GetAdventurerRank(Game.GetPlayer()))
	EndIf
EndFunction

Bool Function AllPlaced()
	If _nHalls < 1
		Return False
	EndIf
	Int i = 0
	While i < _nHalls
		ReferenceAlias m = GetOwningQuest().GetAlias(i + 1) as ReferenceAlias
		If !m || !m.GetReference()
			Return False
		EndIf
		i += 1
	EndWhile
	Return True
EndFunction

Function TryPlace(Cell akCell)
	{The master of the hall akCell, if that hall has none yet. Placed disabled and persistent, moved, then enabled.}
	If !akCell
		Return
	EndIf
	Int h = _halls.Find(akCell)
	If h < 0 || h >= _nHalls
		Return
	EndIf
	ReferenceAlias m = GetOwningQuest().GetAlias(h + 1) as ReferenceAlias
	If !m || m.GetReference()
		Return
	EndIf
	String mis = AoT_ContractsCtl.MissionsPath()
	ObjectReference anchor = AoT_RequestGiver.HallForm(h, JsonUtil.GetIntValue(mis, "aot_master_anchor_index", 3)) as ObjectReference
	ActorBase base = Masters.GetAt(h) as ActorBase
	If !anchor || !base
		AoT_Core.Log("[AoT] Master: hall " + h + " has no anchor " + anchor + " or base " + base + ", none placed")
		Return
	EndIf
	; Fase 19 etapa 23 (D865): the base is on the list of the other mod's renaming before the master exists
	AoT_Hall.ExcludeFromRealNames()
	ObjectReference a = anchor.PlaceAtMe(base, 1, True, True)
	If !a
		AoT_Core.Log("[AoT] Master: PlaceAtMe of " + base + " failed in hall " + h)
		Return
	EndIf
	String place = "aot_master_place_" + JsonUtil.IntListGet(mis, "aot_master_style", h)
	a.MoveTo(anchor, JsonUtil.FloatListGet(mis, place, 0), JsonUtil.FloatListGet(mis, place, 1), 0.0, False)
	a.SetAngle(0.0, 0.0, JsonUtil.FloatListGet(mis, place, 2))
	m.ForceRefTo(a)
	a.Enable()
	; D331: the enable and the load of the 3D take the master off the point of the move; once the 3D is loaded, it goes
	; back on it and is marked as don't move (the giver's recipe, D301, D303)
	Float t0 = Utility.GetCurrentRealTime()
	While !a.Is3DLoaded() && Utility.GetCurrentRealTime() - t0 < 3.0
		Utility.Wait(0.1)
	EndWhile
	Int before = a.GetDistance(anchor) as Int
	PutOnPoint(a, anchor, h)
	AoT_Core.Log("[AoT] Master: " + a + " of " + base + " born in hall " + h + " at " + place + ", distAnchor " + before + " -> " + a.GetDistance(anchor) as Int + ", 3d " + a.Is3DLoaded())
	; Fase 19 etapa M16 (D1021): the birth is told once the master stands on its point, so a quest that takes the master
	; of a hall reads it then and not only on the next load. A mod event: the listener runs after this try is over.
	GetReference().SendModEvent("AoT_MasterBorn", "", h as Float)
	_all = AllPlaced()
	If _all
		UnregisterForMenu("Loading Menu")
		AoT_Core.Log("[AoT] Master: all " + _nHalls + " masters stand")
	EndIf
EndFunction

ObjectReference Function Anchor(Int h)
	{The anchor of hall h: the hall row entry aot_master_anchor_index of missions.json.}
	Return AoT_RequestGiver.HallForm(h, JsonUtil.GetIntValue(AoT_ContractsCtl.MissionsPath(), "aot_master_anchor_index", 3)) as ObjectReference
EndFunction

Function PutOnPoint(ObjectReference akMaster, ObjectReference akAnchor, Int h)
	{D331: the master on its point - the anchor moved by the offset of the hall's style, with the heading of that style -
	and marked as don't move, so the engine's default package does not walk it away (D330).}
	String mis = AoT_ContractsCtl.MissionsPath()
	String place = "aot_master_place_" + JsonUtil.IntListGet(mis, "aot_master_style", h)
	akMaster.MoveTo(akAnchor, JsonUtil.FloatListGet(mis, place, 0), JsonUtil.FloatListGet(mis, place, 1), 0.0, False)
	akMaster.SetAngle(0.0, 0.0, JsonUtil.FloatListGet(mis, place, 2))
	Actor ac = akMaster as Actor
	If ac
		ac.SetDontMove(True)
		Hold(ac, akAnchor, h, JsonUtil.FloatListGet(mis, place, 0), JsonUtil.FloatListGet(mis, place, 1), JsonUtil.FloatListGet(mis, place, 2))
	EndIf
EndFunction

Int Function Hold(Actor akMaster, ObjectReference akAnchor, Int h, Float afX, Float afY, Float afZ)
	{D335: the master's wait point. The engine's default package (DefaultMasterPackage) runs, before its sandbox around
	the editor location, a Travel to the linkWaitPoint linked ref when the actor has one and Variable04 is 0. A
	persistent marker on the point, linked to the master by that keyword, makes that branch take him back to the point
	wherever the sandbox or a reload left him. The marker is moved on the point again on each call.
	Fase 19 etapa 26 (D922): the marker is slot h of AoT_HoldMarkers (AoT_HoldMarker.MasterSlot), a ref of the plugin.
	A marker made here by PlaceAtMe after the save was gone after the next load of the same process, and the link left on
	the master pointed at it: the next GetLinkedRef crashed the game (f19-s25). Returns AoT_HoldMarker.Link: 1 both links
	already on the marker, 2 a link set, 0 nothing done.}
	Keyword k = Game.GetFormFromFile(0x0AA90E, "Skyrim.esm") as Keyword
	If !k
		AoT_Core.Log("[AoT] Master: " + akMaster + " in hall " + h + ", no linkWaitPoint keyword, no wait point")
		Return 0
	EndIf
	; D351: one Hold at a time. The birth (TryPlace) and the first load (Repose, from OnLoad of the master's alias) both
	; call it within a second; each read no linked ref before the other linked one, and each made a marker. The check
	; and the claim have no call between them.
	Float t0 = Utility.GetCurrentRealTime()
	While _holding && Utility.GetCurrentRealTime() - t0 < 10.0
		Utility.Wait(0.1)
	EndWhile
	_holding = True
	ObjectReference p = AoT_HoldMarker.Get(AoT_HoldMarker.MasterSlot(h))
	If !p
		_holding = False
		AoT_Core.Log("[AoT] Master: " + akMaster + " in hall " + h + ", no marker, no wait point")
		Return 0
	EndIf
	; Fase 19 etapa M9 (D928): a hall the main quest marked (aot_mq_moved) keeps its marker where the main quest put it;
	; the link is still set below, since a link does not outlive the save.
	If Moved(h)
		AoT_Core.Log("[AoT] Master: " + akMaster + " in hall " + h + " moved by the main quest, marker " + p + " left where it is")
	Else
		; the marker on the point before any link, so no package sees it anywhere else
		p.MoveTo(akAnchor, afX, afY, 0.0, False)
		p.SetAngle(0.0, 0.0, afZ)
	EndIf
	; D350: the alias package of aliases 1 to 9 (AoT_GuildMasterHoldPosition) holds the master at its linked ref without
	; keyword, radius 32; the default package travels to the linkWaitPoint one. Both point at the marker.
	Int r = AoT_HoldMarker.Link(akMaster, p, k)
	_holding = False
	akMaster.EvaluatePackage()
	AoT_Core.Log("[AoT] Master: " + akMaster + " waits at " + p + " in hall " + h + ", set " + (r == 2) + ", linked " + (akMaster.GetLinkedRef(k) == p) + ", held " + (akMaster.GetLinkedRef() == p) + ", package " + akMaster.GetCurrentPackage() + ", distPoint " + akMaster.GetDistance(p) as Int + ", distAnchor " + p.GetDistance(akAnchor) as Int)
	Return r
EndFunction

Function LoadPass(Int[] akTally)
	{Fase 19 etapa 26 (D924): called on each load by AoT_HoldMarker.LoadPass. Every master born so far: its marker moved on
	its point and the master linked to it (Hold); the master is not moved (its OnLoad does that, Repose). akTally:
	masters, links already on the marker, set now, links found on another ref.}
	Keyword k = Game.GetFormFromFile(0x0AA90E, "Skyrim.esm") as Keyword
	String mis = AoT_ContractsCtl.MissionsPath()
	Int n = GetOwningQuest().GetNumAliases() - 1
	If n > 9
		n = 9
	EndIf
	Int i = 0
	While i < n
		ReferenceAlias a = GetOwningQuest().GetAlias(i + 1) as ReferenceAlias
		Actor ac = None
		If a
			ac = a.GetActorReference()
		EndIf
		ObjectReference anchor = Anchor(i)
		If ac && anchor
			Int o = AoT_HoldMarker.Other(ac, k)
			String place = "aot_master_place_" + JsonUtil.IntListGet(mis, "aot_master_style", i)
			AoT_HoldMarker.Count(akTally, Hold(ac, anchor, i, JsonUtil.FloatListGet(mis, place, 0), JsonUtil.FloatListGet(mis, place, 1), JsonUtil.FloatListGet(mis, place, 2)), o)
		EndIf
		i += 1
	EndWhile
EndFunction

Function Repose(Actor akMaster)
	{D332: called by aliases 1 to 9 (AoT_GuildMasterAlias) each time a master is loaded. The engine puts a placed actor
	back near where it first stood when its cell loads again, and the don't move mark does not hold through that; the
	master goes back on its point, heading and mark. An actor that is no master of ours is left alone.}
	Int h = HallOf(akMaster)
	If h < 0
		Return
	EndIf
	; Fase 19 etapa M9 (D928): a master the main quest moved is the main quest's to place.
	If Moved(h)
		AoT_Core.Log("[AoT] Master: " + akMaster + " in hall " + h + " moved by the main quest, not reposed on load")
		Return
	EndIf
	ObjectReference anchor = Anchor(h)
	If !anchor
		Return
	EndIf
	Int before = akMaster.GetDistance(anchor) as Int
	PutOnPoint(akMaster, anchor, h)
	AoT_Core.Log("[AoT] Master: " + akMaster + " reposed in hall " + h + " on load, distAnchor " + before + " -> " + akMaster.GetDistance(anchor) as Int)
EndFunction

Bool Function Moved(Int h)
	{Fase 19 etapa M9 (D928): hall h is in aot_mq_moved (StorageUtil on None), the rows of halls.json whose master the
	main quest has moved. Empty for every save that never reached chapter 5.}
	Return StorageUtil.IntListHas(None, "aot_mq_moved", h)
EndFunction

Int Function HallOf(Actor akActor)
	{The hall whose master is akActor, or -1.}
	If !akActor
		Return -1
	EndIf
	Int i = 0
	While i < _nHalls
		ReferenceAlias m = GetOwningQuest().GetAlias(i + 1) as ReferenceAlias
		If m && m.GetReference() == akActor
			Return i
		EndIf
		i += 1
	EndWhile
	Return -1
EndFunction

Function Ask(Actor akMaster)
	{The rank line of a master (D285): the dispatcher offers a request of that hall with the master as the giver.}
	SyncRank()
	Int h = HallOf(akMaster)
	AoT_RequestDispatchAlias d = None
	If Dispatch
		d = Dispatch.GetAlias(0) as AoT_RequestDispatchAlias
	EndIf
	If h < 0 || !d
		AoT_Core.Log("[AoT] Master: " + akMaster + " asked, hall " + h + ", dispatcher " + d + ", nothing offered")
		Return
	EndIf
	_ask = akMaster
	RegisterForSingleUpdate(0.1)
EndFunction

Event OnUpdate()
	{D336: the offer runs here, out of the caller's thread, since it may wait for the dispatcher up to 60 s.}
	Actor m = _ask
	_ask = None
	Int h = HallOf(m)
	AoT_RequestDispatchAlias d = None
	If Dispatch
		d = Dispatch.GetAlias(0) as AoT_RequestDispatchAlias
	EndIf
	If h >= 0 && d
		d.OfferFromMaster(h, m)
	EndIf
EndEvent
