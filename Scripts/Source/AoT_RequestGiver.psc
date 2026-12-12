Scriptname AoT_RequestGiver Hidden
{Fase 18 etapa 8a1 (D291 to D295): the giver of an NPC request. The giver is an actor of the missions plugin (one of the
bases of AoT_RequestGivers) that the dispatcher places beside the counter of the hall: the anchor is the ref of the hall
row of halls.json at aot_req_anchor_index, the offset and the heading are those of the hall's style in missions.json.
It is forced into alias 8 of the request, and alias 6 (the player) listens to cell loads while the offer stands, so the
offer leaves when the player leaves the hall. The giver leaves with the request (Remove). Global functions only.
Fase 18 etapa 8a conserto 2 (D229, D230): alias 6 listens to the close of the Loading Menu, not to cell loads (Listen of
AoT_RequestPlayerAlias), and asks once per close; a second call while one runs is skipped there. Place writes where the
giver stands right after the move and right after the enable.
Fase 18 etapa 8a conserto 3 (D300, D301): Place and Assign keep the giver's form id, its base and a mark on the giver
(Keep). After a game load alias 8 can hold a reference whose form no longer resolves; Remove asks the form table for the
kept id and never calls the reference itself, so a dead giver is only dropped from the alias, a master stays, and an id
that now names another reference is left alone. Place moves the giver again once it is enabled and loaded, because the
enable moves an actor off the point it was moved to while disabled.
Fase 18 etapa 8a conserto 4 (D302, D303): the kept id is looked up with Game.GetFormEx, because a placed giver is a
created reference (FF...) and Game.GetForm returns None for every id >= 0x80000000. The placed giver has no package and
the engine gives it its default one, so Place sets it as don't move once it stands on its point (D291: it waits at the
counter).
Fase 18 etapa 8a conserto 5 (D306, D307): after a game load the form table can hand back a script object with no form
bound to it, which reads as not None; Resolve takes such an object for no giver (Bound), and nothing native is called on
it. When the giver's cell loads again (the player left and came back), alias 8 puts it back on its point (Repose).
Fase 18 etapa 8a conserto 6 (D308, D309): the placed giver is a created reference, and alias 8 is what keeps it alive
once its cell is gone; a game load forces the giver into alias 8 again (Rehold), and Remove calls the giver only while
the alias still holds it and clears the alias last.
Fase 18 etapa 8a conserto 7 (D380): after a game load in the hall the giver stands where it stood when the save was
made, which can be off its point, and nothing puts it back; alias 6 puts the giver back on its point after each game
load (ReposeAfterLoad).
Fase 18 etapa 18 (D390, D391): Remove never deletes a giver in dialogue; Defer marks it and the dispatcher deletes it
after the dialogue (SweepLeaving).
Fase 19 etapa 3 (D485, D486): alias 8 of a request carries a hold package (AoT_RequestGiverHoldPosition), which keeps the
giver at its linked ref without keyword; Place and Repose make that marker on the giver's point and link it (HoldOn), and
Forget deletes it. A giver that was paid walks to the interior door of the hall before it is removed (WalkOut); when it
cannot, it is removed where it stands, and the log says why.
Fase 19 etapa 3 conserto 1 (D902, D903): the linked ref of an actor is a plain pointer, and the hold package reads it
each time it runs; a marker deleted while the giver still ran that package crashed the game in BGSProcedureHoldPosition.
Forget no longer deletes the marker. Remove takes it (TakeMarker) and deletes it last (DropMarker): after the giver is
disabled and unlinked when it is removed at once, after alias 8 is cleared when the giver is gone, and, for a giver that
leaves later (Defer), by the sweep that disables it (the marker waits under the giver's form id, LeaveMarker). Every
deleted marker writes one line with the package the giver was on.}

Form Function HallForm(Int aiHall, Int aiIndex) Global
	{The form of the hall row aiHall at aiIndex (0 the cell), from the interior plugin of that hall.}
	If aiHall < 0
		Return None
	EndIf
	String path = AoT_Attendant.HallsPath()
	String plug = JsonUtil.GetStringValue(path, "aot_hall_plugin_" + aiHall, "")
	If plug == ""
		Return None
	EndIf
	Return Game.GetFormFromFile(JsonUtil.IntListGet(path, "aot_hall_" + aiHall, aiIndex), plug)
EndFunction

Cell Function HallCell(Int aiHall) Global
	Return HallForm(aiHall, 0) as Cell
EndFunction

Bool Function Place(Quest akQ, Int aiHall, FormList akBases) Global
	{Places a giver of akBases beside the counter of hall aiHall and forces it into alias 8. Placed disabled and moved, so
	it never shows at the anchor first; then enabled, and moved to the same point once its 3D is loaded (D301). False when
	the alias, the anchor or the bases are missing.}
	ReferenceAlias g = akQ.GetAlias(8) as ReferenceAlias
	String mis = AoT_ContractsCtl.MissionsPath()
	ObjectReference anchor = HallForm(aiHall, JsonUtil.GetIntValue(mis, "aot_req_anchor_index", 3)) as ObjectReference
	If !g || !anchor || !akBases || akBases.GetSize() < 1
		AoT_Core.Log("[AoT] Request: no giver placed in hall " + aiHall + ", alias " + g + " anchor " + anchor + ", " + akQ)
		Return False
	EndIf
	ActorBase base = akBases.GetAt(Utility.RandomInt(0, akBases.GetSize() - 1)) as ActorBase
	ObjectReference a = anchor.PlaceAtMe(base, 1, False, True)
	If !a
		AoT_Core.Log("[AoT] Request: PlaceAtMe of " + base + " failed in hall " + aiHall + ", " + akQ)
		Return False
	EndIf
	String place = "aot_req_giver_place_" + JsonUtil.IntListGet(mis, "aot_req_hall_style", aiHall)
	Float x = JsonUtil.FloatListGet(mis, place, 0)
	Float y = JsonUtil.FloatListGet(mis, place, 1)
	Float z = JsonUtil.FloatListGet(mis, place, 2)
	a.MoveTo(anchor, x, y, 0.0, False)
	a.SetAngle(0.0, 0.0, z)
	g.ForceRefTo(a)
	Keep(akQ, a)
	KeepPoint(akQ, anchor, x, y, z)
	; D485: the marker and the link before the enable, so the first package the giver picks is the hold one
	HoldOn(akQ, a)
	a.Enable()
	Float t0 = Utility.GetCurrentRealTime()
	While !a.Is3DLoaded() && Utility.GetCurrentRealTime() - t0 < 3.0
		Utility.Wait(0.1)
	EndWhile
	a.MoveTo(anchor, x, y, 0.0, False)
	a.SetAngle(0.0, 0.0, z)
	; D303: no package of ours, so the engine's default one walks it away; it waits where it stands (D291)
	Actor ac = a as Actor
	If ac
		ac.SetDontMove(True)
	EndIf
	HoldOn(akQ, a)
	Listen(akQ)
	AoT_Core.Log("[AoT] Request: giver " + a + " of " + base + " placed in hall " + aiHall + " at " + place + ", " + akQ)
	Return True
EndFunction

Bool Function Assign(Quest akQ, Actor akGiver) Global
	{Fase 18 etapa 9 (D285): the master of the hall as the giver. Nothing is placed: the master is forced into alias 8,
	and alias 6 listens to cell loads as for a placed giver.}
	ReferenceAlias g = akQ.GetAlias(8) as ReferenceAlias
	If !g || !akGiver
		AoT_Core.Log("[AoT] Request: no master assigned, alias " + g + " master " + akGiver + ", " + akQ)
		Return False
	EndIf
	g.ForceRefTo(akGiver)
	Keep(akQ, akGiver)
	Listen(akQ)
	AoT_Core.Log("[AoT] Request: master " + akGiver + " is the giver of " + akQ)
	Return True
EndFunction

Function Keep(Quest akQ, ObjectReference akGiver) Global
	{D300: the giver's form id and base on the request, and the request on the giver, read back by Remove (Own).}
	StorageUtil.SetIntValue(akQ, "aot_req_giver_id", akGiver.GetFormID())
	StorageUtil.SetFormValue(akQ, "aot_req_giver_base", akGiver.GetBaseObject())
	StorageUtil.SetFormValue(akGiver, "aot_req_giver_of", akQ)
EndFunction

Function KeepPoint(Quest akQ, ObjectReference akAnchor, Float afX, Float afY, Float afZ) Global
	{D307: the point of the giver (anchor, offset and heading), read back by Repose. A master has none.}
	StorageUtil.SetFormValue(akQ, "aot_req_giver_anchor", akAnchor)
	StorageUtil.SetFloatValue(akQ, "aot_req_giver_x", afX)
	StorageUtil.SetFloatValue(akQ, "aot_req_giver_y", afY)
	StorageUtil.SetFloatValue(akQ, "aot_req_giver_z", afZ)
	StorageUtil.UnsetIntValue(akQ, "aot_req_giver_holding")
EndFunction

Function HoldOn(Quest akQ, ObjectReference akGiver) Global
	{D485: the marker of the giver's hold package, on the kept point, put back on the point on each call and linked to the
	giver without keyword. One call at a time: the count is taken by one native call.
	Fase 19 etapa 26 (D922, D925): the marker is the giver slot of the request's hall in AoT_HoldMarkers (every giver of a
	hall stands on the same point), a ref of the missions plugin, never one made by PlaceAtMe (f19-s25). The marker a
	save made before kept for the request is deleted (DropMarker) once the giver is linked to the new one.}
	Actor ac = akGiver as Actor
	ObjectReference anchor = StorageUtil.GetFormValue(akQ, "aot_req_giver_anchor") as ObjectReference
	If !ac || !anchor
		Return
	EndIf
	If StorageUtil.AdjustIntValue(akQ, "aot_req_giver_holding", 1) > 1
		StorageUtil.AdjustIntValue(akQ, "aot_req_giver_holding", -1)
		Return
	EndIf
	Int h = -1
	AoT_Contract c = akQ as AoT_Contract
	If c
		h = c.HoldIndex
	EndIf
	ObjectReference p = None
	If h >= 0 && h < 9
		p = AoT_HoldMarker.Get(AoT_HoldMarker.GiverSlot(h))
	EndIf
	ObjectReference old = StorageUtil.GetFormValue(akQ, "aot_req_giver_marker") as ObjectReference
	Int r = 0
	If p
		; the marker on the point before the link, so no package sees it anywhere else
		p.MoveTo(anchor, StorageUtil.GetFloatValue(akQ, "aot_req_giver_x"), StorageUtil.GetFloatValue(akQ, "aot_req_giver_y"), 0.0, False)
		p.SetAngle(0.0, 0.0, StorageUtil.GetFloatValue(akQ, "aot_req_giver_z"))
		r = AoT_HoldMarker.Link(ac, p, None)
		If old != p
			StorageUtil.SetFormValue(akQ, "aot_req_giver_marker", p)
			If old
				DropMarker(old, ac, PackageOf(ac), "replaced by the marker of the plugin, " + akQ)
			EndIf
		EndIf
		ac.EvaluatePackage()
	EndIf
	StorageUtil.AdjustIntValue(akQ, "aot_req_giver_holding", -1)
	AoT_Core.Log("[AoT] Request: giver " + ac + " holds at " + p + " (hall " + h + "), set " + (r == 2) + ", linked " + (ac.GetLinkedRef() == p) + ", package " + ac.GetCurrentPackage() + ", " + akQ)
EndFunction

ObjectReference Function Forget(Quest akQ) Global
	{What the request kept of its giver. D902: the hold marker is not deleted here; it is taken off the request and
	returned, and the caller deletes it last (DropMarker) or hands it to the sweep (LeaveMarker).}
	ObjectReference m = StorageUtil.GetFormValue(akQ, "aot_req_giver_marker") as ObjectReference
	StorageUtil.UnsetFormValue(akQ, "aot_req_giver_marker")
	StorageUtil.UnsetIntValue(akQ, "aot_req_giver_holding")
	StorageUtil.UnsetIntValue(akQ, "aot_req_giver_id")
	StorageUtil.UnsetFormValue(akQ, "aot_req_giver_base")
	StorageUtil.UnsetFormValue(akQ, "aot_req_giver_anchor")
	StorageUtil.UnsetFloatValue(akQ, "aot_req_giver_x")
	StorageUtil.UnsetFloatValue(akQ, "aot_req_giver_y")
	StorageUtil.UnsetFloatValue(akQ, "aot_req_giver_z")
	Return m
EndFunction

String Function PackageOf(ObjectReference akGiver) Global
	{D903: the package the giver runs now, for the line of DropMarker; read before the giver is disabled.}
	Actor ac = None
	If Bound(akGiver)
		ac = akGiver as Actor
	EndIf
	If !ac
		Return "none (no giver)"
	EndIf
	Return ac.GetCurrentPackage() as String
EndFunction

Function DropMarker(ObjectReference akMarker, ObjectReference akGiver, String asPackage, String asWhen) Global
	{D902, D903: deletes the hold marker of a giver, as the last step of its removal. The giver, when it is still there,
	is already disabled or out of alias 8; it is unlinked here before the delete, so no actor keeps a pointer to a deleted
	marker. One line per deleted marker: when, the giver, the package it was on (asPackage, read by the caller before it
	touched the giver), whether it was linked, and its link after.}
	If !Bound(akMarker) || akMarker.GetBaseObject() != Game.GetFormFromFile(0x00003B, "Skyrim.esm")
		Return
	EndIf
	If AoT_HoldMarker.IsOurs(akMarker)
		; Fase 19 etapa 26 (D925): a marker of the plugin is shared by the givers of its hall and never deleted; only the
		; giver that leaves lets go of it
		Actor g = None
		If Bound(akGiver)
			g = akGiver as Actor
		EndIf
		If g && g.GetLinkedRef() == akMarker
			PO3_SKSEFunctions.SetLinkedRef(g, None)
		EndIf
		AoT_Core.Log("[AoT] Request: hold marker " + akMarker + " of the plugin kept (" + asWhen + "), giver " + akGiver + " let go")
		Return
	EndIf
	Actor ac = None
	If Bound(akGiver)
		ac = akGiver as Actor
	EndIf
	Bool linked = False
	ObjectReference now = None
	If ac
		linked = ac.GetLinkedRef() == akMarker
		If linked
			PO3_SKSEFunctions.SetLinkedRef(ac, None)
		EndIf
		now = ac.GetLinkedRef()
	EndIf
	akMarker.Disable()
	akMarker.Delete()
	AoT_Core.Log("[AoT] Request: hold marker " + akMarker + " deleted (" + asWhen + "), giver " + akGiver + " was on package " + asPackage + ", linked " + linked + ", link now " + now)
EndFunction

Function LeaveMarker(ObjectReference akGiver, ObjectReference akMarker) Global
	{D903: the hold marker of a giver that leaves later (Defer) waits under the giver's form id, in the co-save; the sweep
	that removes the giver deletes it after it (LeftMarker), and a giver that no longer resolves drops it too.}
	If Bound(akMarker) && Bound(akGiver)
		StorageUtil.SetFormValue(None, "aot_req_leaving_marker_" + akGiver.GetFormID(), akMarker)
	EndIf
EndFunction

ObjectReference Function LeftMarker(Int aiId) Global
	{D903: the marker LeaveMarker kept for the giver of form id aiId, taken off the store.}
	String k = "aot_req_leaving_marker_" + aiId
	ObjectReference m = StorageUtil.GetFormValue(None, k) as ObjectReference
	StorageUtil.UnsetFormValue(None, k)
	Return m
EndFunction

Bool Function Bound(ObjectReference akRef) Global
	{D306: akRef is not None and has a form bound to it. A script object whose form left the table is not None, and any
	native call on it fails; its string names it a nullptr form, and reading the string calls nothing on it.}
	If !akRef
		Return False
	EndIf
	Return StringUtil.Find(akRef as String, "<nullptr form>") < 0
EndFunction

ObjectReference Function Resolve(Quest akQ) Global
	{D300: the reference the kept id names now, from the form table (GetFormEx, D302: the id of a placed giver is FF...);
	None when the id no longer resolves, or when it hands back an object with no form (D306). An id kept before conserto
	3 is missing (0): then the alias is read as before.}
	Int id = StorageUtil.GetIntValue(akQ, "aot_req_giver_id", 0)
	ObjectReference r = None
	If id == 0
		ReferenceAlias g = akQ.GetAlias(8) as ReferenceAlias
		If g
			r = g.GetReference()
		EndIf
	Else
		r = Game.GetFormEx(id) as ObjectReference
	EndIf
	If !Bound(r)
		Return None
	EndIf
	Return r
EndFunction

Bool Function Own(Quest akQ, ObjectReference akLive) Global
	{D300: the live reference is the giver this request placed: its base is the kept base and its mark names akQ. A
	reference that took the id later (another request's giver, a master, a rescued person) fails one of the two.}
	If StorageUtil.GetIntValue(akQ, "aot_req_giver_id", 0) == 0
		Return True
	EndIf
	Return akLive.GetBaseObject() == StorageUtil.GetFormValue(akQ, "aot_req_giver_base") && StorageUtil.GetFormValue(akLive, "aot_req_giver_of") == akQ
EndFunction

Function Listen(Quest akQ) Global
	{D229: alias 6 of the request listens to the close of the Loading Menu while the offer stands.}
	AoT_RequestPlayerAlias p = akQ.GetAlias(6) as AoT_RequestPlayerAlias
	If p
		p.Listen()
	Else
		AoT_Core.Log("[AoT] Request: alias 6 of " + akQ + " is not the player alias, the offer does not leave with the player")
	EndIf
EndFunction

Bool Function IsMaster(ObjectReference akRef) Global
	{Fase 18 etapa 9 (D286): a master carries the keyword aot_master_keyword of missions.json.}
	Int id = JsonUtil.GetIntValue(AoT_ContractsCtl.MissionsPath(), "aot_master_keyword", 0)
	If !Bound(akRef) || id <= 0
		Return False
	EndIf
	Keyword kw = Game.GetFormFromFile(id, AoT_ContractsCtl.MissionsPluginName()) as Keyword
	Return kw && akRef.HasKeyword(kw)
EndFunction

Function Remove(Quest akQ) Global
	{The giver leaves with the request (D294): the actor is disabled and deleted, then the alias is cleared. Fase 18
	etapa 18 (D390): a giver the player is talking to (the pay or the decline line) is neither disabled nor deleted here;
	it is marked (Defer) and the dispatcher removes it after the dialogue (SweepLeaving).
	Fase 18 etapa 9 (D286): a master only leaves the alias; it stays in its hall.
	Fase 18 etapa 8a conserto 3 (D300): the reference of the alias is never called. The kept id is looked up in the form
	table (Resolve): no form, the giver is gone and nothing else is touched; a master stays; a reference that is not
	this request's giver (Own) stays.
	Fase 18 etapa 8a conserto 6 (D309): every call on the giver comes while alias 8 still holds it; the alias is cleared
	last, on every path.}
	Alias p = akQ.GetAlias(6)
	If p
		PO3_Events_Alias.UnregisterForCellFullyLoaded(p)
		p.UnregisterForMenu("Loading Menu")
	EndIf
	ReferenceAlias g = akQ.GetAlias(8) as ReferenceAlias
	; D902: the hold marker is deleted last on every path (DropMarker), never before the giver stops using it
	If !g
		DropMarker(Forget(akQ), None, "none (no alias 8)", "no alias, " + akQ)
		Return
	EndIf
	ObjectReference live = Resolve(akQ)
	Int id = StorageUtil.GetIntValue(akQ, "aot_req_giver_id", 0)
	ObjectReference m = None
	If !live
		If id != 0
			AoT_Core.Log("[AoT] Request: the giver of " + akQ + " (form id " + id + ") no longer resolves, only the alias is cleared")
		EndIf
		m = Forget(akQ)
		g.Clear()
		DropMarker(m, None, "none (no giver)", "giver gone, " + akQ)
		Return
	EndIf
	If IsMaster(live)
		String mp = PackageOf(live)
		m = Forget(akQ)
		g.Clear()
		DropMarker(m, live, mp, "master stays, " + akQ)
		AoT_Core.Log("[AoT] Request: master " + live + " left the request and stays, " + akQ)
		Return
	EndIf
	If !Own(akQ, live)
		m = Forget(akQ)
		g.Clear()
		DropMarker(m, None, "none (not the giver)", "id taken, " + akQ)
		AoT_Core.Log("[AoT] Request: the form id " + id + " of the giver of " + akQ + " now names " + live + ", left untouched")
		Return
	EndIf
	m = Forget(akQ)
	StorageUtil.UnsetFormValue(live, "aot_req_giver_of")
	; D486: a giver that was paid walks to the door of the hall; the sweep of the dispatcher walks it and then removes it
	Bool talking = live.IsInDialogueWithPlayer()
	Bool paid = akQ.IsStageDone(100)
	String why = ""
	If paid
		why = WalkBlock(live as Actor, (akQ as AoT_Contract).HoldIndex)
	EndIf
	If paid && why == ""
		StorageUtil.SetIntValue(live, "aot_req_giver_walk", (akQ as AoT_Contract).HoldIndex + 1)
		; D903: the marker stays until the sweep has disabled the giver
		LeaveMarker(live, m)
		Defer(live, akQ)
		g.Clear()
		If !talking
			; no menu close will come for a giver that is not talking
			AoT_RequestDispatchAlias d = Dispatcher()
			If d
				d.RegisterForSingleUpdateGameTime(0.01)
			EndIf
		EndIf
		Return
	EndIf
	If talking
		; D390: a giver deleted in the middle of its dialogue left the topic manager on a deleted actor (the crash of
		; round 1 of 1.4.0); the dispatcher disables and deletes it once the dialogue is over (SweepLeaving)
		LeaveMarker(live, m)
		Defer(live, akQ)
		g.Clear()
		Return
	EndIf
	; D902: the package is read first; the disable stops the giver's AI, the marker goes (unlinked first), then the giver
	String pkg = PackageOf(live)
	live.Disable()
	DropMarker(m, live, pkg, "removed at once, " + akQ)
	live.Delete()
	g.Clear()
	If why != ""
		why = ", no walk to the door: " + why
	EndIf
	AoT_Core.Log("[AoT] Request: giver " + live + " removed" + why + ", " + akQ)
EndFunction

ObjectReference Function ExitDoor(Int aiHall) Global
	{D486: the interior door of hall aiHall (aot_req_exit of missions.json, in the hall's interior plugin).}
	If aiHall < 0
		Return None
	EndIf
	String plug = JsonUtil.GetStringValue(AoT_Attendant.HallsPath(), "aot_hall_plugin_" + aiHall, "")
	Int id = JsonUtil.IntListGet(AoT_ContractsCtl.MissionsPath(), "aot_req_exit", aiHall)
	If plug == "" || id <= 0
		Return None
	EndIf
	Return Game.GetFormFromFile(id, plug) as ObjectReference
EndFunction

String Function WalkBlock(Actor akGiver, Int aiHall) Global
	{D486: why the giver cannot walk to the door of hall aiHall now, or empty when it can.}
	If !akGiver
		Return "no actor"
	ElseIf akGiver.IsDead()
		Return "dead"
	ElseIf !akGiver.Is3DLoaded()
		Return "not loaded"
	ElseIf Game.GetPlayer().GetParentCell() != HallCell(aiHall)
		Return "the player is out of the hall"
	ElseIf !ExitDoor(aiHall)
		Return "no door"
	EndIf
	Return ""
EndFunction

String Function WalkOut(Actor akGiver, Int aiHall, Int aiId) Global
	{D486: the paid giver walks to the interior door of hall aiHall, by the Travel package override of the rescued person
	(defaultTravelToLinkCustom01) on its linked ref LinkCustom01. Waits in steps of half a second, aot_req_leave_seconds at
	most, until the giver is within aot_req_leave_radius of the door; ends at once when the player leaves the hall, the
	giver unloads or dies, or a game load has already swept it from the list. Returns how it ended. Nothing depends on
	the package end event: a path that does not close ends by the time.}
	String how = WalkBlock(akGiver, aiHall)
	If how != ""
		Return "no walk to the door: " + how
	EndIf
	String mis = AoT_ContractsCtl.MissionsPath()
	ObjectReference out = ExitDoor(aiHall)
	Package travel = Game.GetFormFromFile(0x0235E0, "Skyrim.esm") as Package
	Keyword link = Game.GetFormFromFile(0x05D5E6, "Skyrim.esm") as Keyword
	Int all = JsonUtil.GetIntValue(mis, "aot_req_leave_seconds", 30) * 2
	Int steps = 0
	Float near = JsonUtil.GetIntValue(mis, "aot_req_leave_radius", 220) as Float
	Int was = akGiver.GetDistance(out) as Int
	akGiver.SetDontMove(False)
	PO3_SKSEFunctions.SetLinkedRef(akGiver, out, link)
	ActorUtil.AddPackageOverride(akGiver, travel, 100, 1)
	akGiver.EvaluatePackage()
	AoT_Core.Log("[AoT] Request: giver " + akGiver + " walks to door " + out + " of hall " + aiHall + ", distance " + was + ", package " + akGiver.GetCurrentPackage())
	While how == "" && steps < all
		Utility.Wait(0.5)
		steps += 1
		If !Bound(akGiver) || !StorageUtil.IntListHas(None, "aot_req_givers_leaving", aiId)
			Return "removed by another sweep"
		EndIf
		how = WalkBlock(akGiver, aiHall)
		If how == "" && akGiver.GetDistance(out) <= near
			how = "at the door"
		EndIf
	EndWhile
	If how == ""
		how = "time over"
	EndIf
	ActorUtil.RemovePackageOverride(akGiver, travel)
	Return "walk ended: " + how + ", " + (steps / 2) + " s, distance " + was + " -> " + akGiver.GetDistance(out) as Int
EndFunction

Bool Function Talking(ObjectReference akRef) Global
	{D391: waits for the end of the dialogue, at most 5 s of real time; True when it still goes on.}
	Float t0 = Utility.GetCurrentRealTime()
	While akRef.IsInDialogueWithPlayer() && Utility.GetCurrentRealTime() - t0 < 5.0
		Utility.Wait(0.25)
	EndWhile
	Return akRef.IsInDialogueWithPlayer()
EndFunction

Function Defer(ObjectReference akGiver, Quest akQ) Global
	{Fase 18 etapa 18 (D390, D391): a giver the player is talking to is not deleted. Its form id joins the list
	aot_req_givers_leaving of StorageUtil (kept in the co-save) and the giver carries its own base under
	aot_req_giver_leaving, so a later sweep touches only that reference; the dispatcher listens to the close of the
	Dialogue Menu and sweeps the list then, on each game load and on each loading screen (SweepLeaving).}
	StorageUtil.SetFormValue(akGiver, "aot_req_giver_leaving", akGiver.GetBaseObject())
	StorageUtil.IntListAdd(None, "aot_req_givers_leaving", akGiver.GetFormID(), False)
	AoT_RequestDispatchAlias d = Dispatcher()
	If d
		d.WatchLeaving()
	EndIf
	AoT_Core.Log("[AoT] Request: giver " + akGiver + " is in dialogue " + akGiver.IsInDialogueWithPlayer() + ", removal deferred (dispatcher " + d + "), " + akQ)
EndFunction

AoT_RequestDispatchAlias Function Dispatcher() Global
	{D390: alias 0 of the dispatcher quest, by the id aot_req_dispatch of missions.json.}
	Int id = JsonUtil.GetIntValue(AoT_ContractsCtl.MissionsPath(), "aot_req_dispatch", 0)
	If id <= 0
		Return None
	EndIf
	Quest q = Game.GetFormFromFile(id, AoT_ContractsCtl.MissionsPluginName()) as Quest
	If !q
		Return None
	EndIf
	Return q.GetAlias(0) as AoT_RequestDispatchAlias
EndFunction

Int Function SweepLeaving(String asWhy) Global
	{D390, D391: every giver of aot_req_givers_leaving that is no longer in dialogue is disabled and deleted. An id that
	no longer resolves (the engine dropped the reference) or that now names a reference without the mark leaves the list
	untouched; a giver still in dialogue after the wait (at most 5 s of real time per giver) stays for the next sweep.
	D486: a paid giver first walks to the door (WalkOut), except in a sweep of a game load or a loading screen, and the
	dialogue is asked about again after the walk. The thread that takes the id off the list is the one that deletes.
	Returns how many stay in the list.}
	String k = "aot_req_givers_leaving"
	Int i = StorageUtil.IntListCount(None, k) - 1
	While i >= 0
		Int id = StorageUtil.IntListGet(None, k, i)
		ObjectReference r = Game.GetFormEx(id) as ObjectReference
		If !Bound(r)
			; D903: the thread that takes the id off the list drops the marker; no giver is left to hold it
			If StorageUtil.IntListRemove(None, k, id, True) > 0
				DropMarker(LeftMarker(id), None, "none (no giver)", "leaving giver gone, " + asWhy)
			EndIf
			AoT_Core.Log("[AoT] Request: a giver leaving (form id " + id + ") no longer resolves, dropped from the list (" + asWhy + ")")
		ElseIf !r.GetBaseObject() || StorageUtil.GetFormValue(r, "aot_req_giver_leaving") != r.GetBaseObject()
			If StorageUtil.IntListRemove(None, k, id, True) > 0
				DropMarker(LeftMarker(id), None, "none (not the giver)", "leaving id taken, " + asWhy)
			EndIf
			AoT_Core.Log("[AoT] Request: the form id " + id + " of a giver leaving now names " + r + ", left untouched (" + asWhy + ")")
		Else
			Bool busy = Talking(r)
			String how = ""
			Int hall = StorageUtil.GetIntValue(r, "aot_req_giver_walk", 0) - 1
			If !busy && hall >= 0 && (asWhy == "dialogue" || asWhy == "update")
				StorageUtil.UnsetIntValue(r, "aot_req_giver_walk")
				how = ", " + WalkOut(r as Actor, hall, id)
				busy = Bound(r) && Talking(r)
			EndIf
			If busy
				AoT_Core.Log("[AoT] Request: giver " + r + " still in dialogue, kept for the next sweep (" + asWhy + ")")
			ElseIf StorageUtil.IntListRemove(None, k, id, True) > 0
				ObjectReference lm = LeftMarker(id)
				If Bound(r)
					StorageUtil.UnsetFormValue(r, "aot_req_giver_leaving")
					StorageUtil.UnsetIntValue(r, "aot_req_giver_walk")
					; D903: as Remove (D902): package read, giver disabled, marker unlinked and deleted, giver deleted
					String pkg = PackageOf(r)
					r.Disable()
					DropMarker(lm, r, pkg, "after the giver left, " + asWhy)
					r.Delete()
				Else
					DropMarker(lm, None, "none (no giver)", "after the giver left, " + asWhy)
				EndIf
				AoT_Core.Log("[AoT] Request: giver " + r + " removed after the dialogue (" + asWhy + ")" + how)
			EndIf
		EndIf
		i -= 1
		If i >= StorageUtil.IntListCount(None, k)
			i = StorageUtil.IntListCount(None, k) - 1
		EndIf
	EndWhile
	Return StorageUtil.IntListCount(None, k)
EndFunction

Function Rehold(Quest akQ) Global
	{D308: called by alias 6 on a game load while the offer stands. The giver this request placed (Own, not a master) is
	forced into alias 8 again, so the alias holds it before its cell can go; the cell is the one the save was made in.}
	ReferenceAlias g = akQ.GetAlias(8) as ReferenceAlias
	ObjectReference live = Resolve(akQ)
	If !g || !live || StorageUtil.GetIntValue(akQ, "aot_req_giver_id", 0) == 0 || !Own(akQ, live) || IsMaster(live)
		Return
	EndIf
	g.ForceRefTo(live)
EndFunction

Bool Function Repose(Quest akQ, ObjectReference akGiver) Global
	{D307: called by alias 8 each time the giver is loaded. The engine puts a placed giver back near where it first stood
	when its cell loads again, and the don't move mark does not hold it; while the request runs, the giver this request
	placed (Own) goes back on its kept point, heading and mark. A master, or a giver with no kept point, is left alone.
	D380: True when the giver was put back.}
	If !akQ || !akQ.IsRunning() || !Bound(akGiver)
		Return False
	EndIf
	ObjectReference anchor = StorageUtil.GetFormValue(akQ, "aot_req_giver_anchor") as ObjectReference
	If !anchor || !Own(akQ, akGiver) || IsMaster(akGiver)
		Return False
	EndIf
	akGiver.MoveTo(anchor, StorageUtil.GetFloatValue(akQ, "aot_req_giver_x"), StorageUtil.GetFloatValue(akQ, "aot_req_giver_y"), 0.0, False)
	akGiver.SetAngle(0.0, 0.0, StorageUtil.GetFloatValue(akQ, "aot_req_giver_z"))
	Actor ac = akGiver as Actor
	If ac
		ac.SetDontMove(True)
	EndIf
	HoldOn(akQ, akGiver)
	Return True
EndFunction

Function ReposeAfterLoad(Quest akQ) Global
	{D380: called by alias 6 on a game load while the request runs (offer or accepted). The giver this request placed, if
	its 3D is loaded (the save was made in its hall), goes back on its point as on a cell load (Repose). A giver whose
	cell is not loaded waits for its OnLoad.}
	ObjectReference g = Resolve(akQ)
	If !g || !g.Is3DLoaded()
		Return
	EndIf
	ObjectReference anchor = StorageUtil.GetFormValue(akQ, "aot_req_giver_anchor") as ObjectReference
	If !anchor
		Return
	EndIf
	Int was = g.GetDistance(anchor) as Int
	If Repose(akQ, g)
		AoT_Core.Log("[AoT] Request: giver " + g + " back on its point after a game load, anchor distance " + was + " -> " + g.GetDistance(anchor) as Int + ", " + akQ)
	EndIf
EndFunction

Function PlayerCellLoaded(AoT_Contract akQ, Alias akPlayer) Global
	{Called by alias 6 after each loading screen and each game load while the offer stands: the player out of the hall
	retires the offer (D295, D229). After the player accepted (20) or the request ended, the alias stops listening.}
	If !akQ.IsRunning() || akQ.GetStage() >= 20
		PO3_Events_Alias.UnregisterForCellFullyLoaded(akPlayer)
		akPlayer.UnregisterForMenu("Loading Menu")
		Return
	EndIf
	Cell hall = HallCell(akQ.HoldIndex)
	If hall && Game.GetPlayer().GetParentCell() != hall
		AoT_Core.Log("[AoT] Request: the player left hall " + akQ.HoldIndex + " without accepting, offer retired, " + akQ)
		akQ.Retire()
	EndIf
EndFunction
