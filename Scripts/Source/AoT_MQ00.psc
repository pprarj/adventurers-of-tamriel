Scriptname AoT_MQ00 extends AoT_MQChapter
{Fase 19 etapa M3 (D371 to D373): the prologue of the main quest, "A Light to Read By". Alias 0 the player, 1 Oddvar
(filled by script), 2 the door of the home hall (filled while the player is elsewhere, so the first objective has a place).
Stages: 10 speak with Oddvar, 20 complete a contract, 30 tell him, 100 done. The home hall is the hall of the player's
join hold, or the first one visited when the save has none; Oddvar is born there once and leaves when it unloads after 100.
The contract counts by the mod event AoT_ContractClosed (number: the band), sent by the code that closes a contract.
Fase 19 etapa 26 (D922, D925): Oddvar's wait point is slot 27 of AoT_HoldMarkers, a ref of the missions plugin, never
one made by PlaceAtMe; the marker a save made before keeps in _marker is deleted once he is linked to the new one.}

Actor Property PlayerRef Auto
ActorBase Property OddvarBase Auto
MiscObject Property SpareLantern Auto
; Fase 19 etapa M4 (D377): the lantern the player carries; SpareLantern stays the MISC of D374 (the item given or
; traded later). Fase 19 etapa V (D1064): the lantern is worn at the hip (an ARMO in slot 49 that lights), no
; longer a LIGH held in the hand
Armor Property SpareWorn Auto

ObjectReference _marker
Bool _placing = False

String Function ConfigPath() Global
	{JsonUtil path of the main quest table, written by the generator of the plugin.}
	Return "../../../Config/AdventurersOfTamriel/mainquest"
EndFunction

Function Listen()
	RegisterForModEvent("AoT_ContractClosed", "OnContractClosed")
EndFunction

Function HallLoaded(Int aiHall, String asHold)
	If GetStage() < 10
		String path = AoT_Attendant.HallsPath()
		String home = StorageUtil.GetStringValue(None, "aot_mq_home", "")
		String join = StorageUtil.GetStringValue(None, "aot_join_hold", "")
		If home == ""
			home = join
			If home == "" || JsonUtil.StringListFind(path, "aot_hall_holds", home) < 0
				home = asHold
			EndIf
			StorageUtil.SetStringValue(None, "aot_mq_home", home)
		EndIf
		AoT_Core.Log("[AoT] MQ00: opens in " + asHold + ", join=" + join + " home=" + home)
		SetStage(10)
		SetObjectiveDisplayed(10)
	EndIf
	If GetStage() >= 100
		Return
	EndIf
	If asHold == StorageUtil.GetStringValue(None, "aot_mq_home", "")
		(GetAlias(2) as ReferenceAlias).Clear()
		PlaceOddvar(aiHall)
	Else
		PointAtHome()
	EndIf
EndFunction

Function PointAtHome()
	{The outer door of the home hall in alias 2, until Oddvar is born.}
	ReferenceAlias d = GetAlias(2) as ReferenceAlias
	If d.GetReference() || (GetAlias(1) as ReferenceAlias).GetReference()
		Return
	EndIf
	String path = AoT_Attendant.HallsPath()
	Int h = JsonUtil.StringListFind(path, "aot_hall_holds", StorageUtil.GetStringValue(None, "aot_mq_home", ""))
	If h < 0
		Return
	EndIf
	String plug = JsonUtil.GetStringValue(path, "aot_hall_plugin_" + h, "")
	Int lid = JsonUtil.IntListGet(AoT_ContractsCtl.MissionsPath(), "aot_ret_door", h)
	If plug != "" && lid > 0
		ObjectReference r = Game.GetFormFromFile(lid, plug) as ObjectReference
		If r
			d.ForceRefTo(r)
		EndIf
	EndIf
EndFunction

Function PlaceOddvar(Int aiHall)
	{Oddvar is born once: placed disabled and persistent at the anchor of the hall, moved to his point, then enabled and
	put on it again once his 3D is loaded (the recipe of the guild masters, D283 and D331).}
	ReferenceAlias o = GetAlias(1) as ReferenceAlias
	If _placing || o.GetReference()
		Return
	EndIf
	_placing = True
	ObjectReference anchor = Anchor(aiHall)
	Actor a = None
	If anchor && OddvarBase
		a = anchor.PlaceAtMe(OddvarBase, 1, True, True) as Actor
	EndIf
	If !a
		AoT_Core.Log("[AoT] MQ00: no Oddvar in hall " + aiHall + ", anchor " + anchor + " base " + OddvarBase)
		_placing = False
		Return
	EndIf
	OnPoint(a, anchor, aiHall)
	o.ForceRefTo(a)
	a.Enable()
	Float t0 = Utility.GetCurrentRealTime()
	While !a.Is3DLoaded() && Utility.GetCurrentRealTime() - t0 < 3.0
		Utility.Wait(0.1)
	EndWhile
	_placing = False
	Repose(a)
	AoT_Core.Log("[AoT] MQ00: Oddvar " + a + " born in hall " + aiHall + ", 3d " + a.Is3DLoaded() + ", distAnchor " + a.GetDistance(anchor) as Int)
EndFunction

ObjectReference Function Anchor(Int aiHall)
	Return AoT_RequestGiver.HallForm(aiHall, JsonUtil.GetIntValue(ConfigPath(), "aot_mainq_anchor_index", 3)) as ObjectReference
EndFunction

Function OnPoint(ObjectReference akRef, ObjectReference akAnchor, Int aiHall)
	{akRef on Oddvar's point of hall aiHall: the anchor moved by the offset of the hall's style, with its heading.}
	String place = "aot_mainq_oddvar_place_" + JsonUtil.IntListGet(AoT_ContractsCtl.MissionsPath(), "aot_master_style", aiHall)
	akRef.MoveTo(akAnchor, JsonUtil.FloatListGet(ConfigPath(), place, 0), JsonUtil.FloatListGet(ConfigPath(), place, 1), 0.0, False)
	akRef.SetAngle(0.0, 0.0, JsonUtil.FloatListGet(ConfigPath(), place, 2))
EndFunction

Function Repose(Actor akOddvar)
	{Oddvar back on his point, and the marker his hold package keeps him at (the linked ref without keyword, D350). Called
	when he is born and each time he loads again (AoT_MQOddvarAlias); not while the birth runs.}
	If _placing || !akOddvar || GetStage() >= 100
		Return
	EndIf
	_placing = True
	Int h = JsonUtil.StringListFind(AoT_Attendant.HallsPath(), "aot_hall_holds", StorageUtil.GetStringValue(None, "aot_mq_home", ""))
	ObjectReference anchor = Anchor(h)
	If anchor
		OnPoint(akOddvar, anchor, h)
		HoldOddvar(akOddvar, anchor, h)
		akOddvar.EvaluatePackage()
	EndIf
	_placing = False
EndFunction

Int Function HoldOddvar(Actor akOddvar, ObjectReference akAnchor, Int aiHall)
	{Fase 19 etapa 26 (D922, D925): the marker on his point, then the link without keyword to it; a marker of a save made
	before (in _marker, made by PlaceAtMe) is deleted after the link moved off it. Returns AoT_HoldMarker.Link.}
	ObjectReference mk = AoT_HoldMarker.Get(AoT_HoldMarker.OddvarSlot())
	If !mk
		AoT_Core.Log("[AoT] MQ00: no hold marker for Oddvar " + akOddvar)
		Return 0
	EndIf
	OnPoint(mk, akAnchor, aiHall)
	Int r = AoT_HoldMarker.Link(akOddvar, mk, None)
	RetireOld()
	Return r
EndFunction

Function RetireOld()
	{D925: the marker a save made before this version kept in _marker, made by PlaceAtMe. Nothing links to it any more.}
	If _marker && !AoT_HoldMarker.IsOurs(_marker)
		ObjectReference old = _marker
		_marker = None
		old.Disable()
		old.Delete()
		AoT_Core.Log("[AoT] MQ00: old hold marker " + old + " deleted")
	EndIf
EndFunction

Function LoadPass(Int[] akTally)
	{Fase 19 etapa 26 (D924): called on each load by AoT_HoldMarker.LoadPass. Oddvar, born and not gone, linked to his
	marker on his point; he is not moved (his OnLoad does that, Repose). akTally: as AoT_HoldMarker.Count.}
	If _placing || GetStage() >= 100
		Return
	EndIf
	Actor a = (GetAlias(1) as ReferenceAlias).GetActorReference()
	If !a || a.IsDisabled()
		Return
	EndIf
	Int h = JsonUtil.StringListFind(AoT_Attendant.HallsPath(), "aot_hall_holds", StorageUtil.GetStringValue(None, "aot_mq_home", ""))
	ObjectReference anchor = Anchor(h)
	If !anchor
		Return
	EndIf
	Int o = AoT_HoldMarker.Other(a, None)
	AoT_HoldMarker.Count(akTally, HoldOddvar(a, anchor, h), o)
	a.EvaluatePackage()
EndFunction

ObjectReference Function Marker()
	Return AoT_HoldMarker.Get(AoT_HoldMarker.OddvarSlot())
EndFunction

Function Agree()
	{The line that asks for a contract (T2).}
	If GetStage() == 10
		SetObjectiveCompleted(10)
		SetStage(20)
		SetObjectiveDisplayed(20)
	EndIf
EndFunction

Event OnContractClosed(String asEventName, String asStrArg, Float afNumArg, Form akSender)
	Int s = GetStage()
	If s == 20
		SetObjectiveCompleted(20)
		SetStage(30)
		SetObjectiveDisplayed(30)
		AoT_Core.Log("[AoT] MQ00: contract closed, band " + afNumArg as Int)
	Else
		AoT_Core.Log("[AoT] MQ00: contract closed at stage " + s + ", not counted")
	EndIf
EndEvent

Function Finish()
	{The last line (T3): the reward, the keys and the end. The stage moves first, so the line pays once. The quest is
	completed and keeps running.}
	If GetStage() != 30
		Return
	EndIf
	SetObjectiveCompleted(30)
	SetStage(100)
	PlayerRef.AddItem(SpareWorn, 1)
	; Fase 19 etapa M4 (D376): the first line of the card's history, by key
	AoT_Card.AddHistory("$AoT_Hist_MQ00_Fire")
	Int given = AoT_Core.AdjustPoints(AoT_Core.PointsForBand(0))
	StorageUtil.SetIntValue(None, "aot_mq_chapter", 1)
	StorageUtil.SetIntValue(None, "aot_mq_day", AoT_MQDispatch.Today())
	CompleteQuest()
	AoT_Core.Log("[AoT] MQ00: done, points " + given + ", day " + StorageUtil.GetIntValue(None, "aot_mq_day", 0) + ", lantern " + SpareWorn + " " + PlayerRef.GetItemCount(SpareWorn))
EndFunction

Function Leave(ObjectReference akOddvar)
	{Oddvar's hall unloaded (AoT_MQOddvarAlias): after the end, he is gone from it.}
	If GetStage() >= 100 && akOddvar && !akOddvar.IsDisabled()
		akOddvar.Disable()
		; Fase 19 etapa 22 (D783): the link goes before any marker is deleted; Fase 19 etapa 26 (D925): the marker of the
		; plugin stays, only one a save made before kept is deleted
		PO3_SKSEFunctions.SetLinkedRef(akOddvar, None)
		RetireOld()
		AoT_Core.Log("[AoT] MQ00: Oddvar left the hall, " + akOddvar)
	EndIf
EndFunction
