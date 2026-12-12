Scriptname AoT_HoldMarker Hidden
{Fase 19 etapa 26 (D922 to D926): the wait points of the hold packages. A runtime linked ref (PO3 SetLinkedRef) is not
in the save, but it stays on an actor the save also holds when the same process loads a save again; a marker made by
PlaceAtMe after that save is gone after the load, and the next read of the link crashed the game (f19-s25). So the
point a master, a vendor, a request giver or Oddvar is linked to is never made at runtime: it is a persistent XMarker
of AdventurersOfTamriel_Missions.esp, the list AoT_HoldMarkers (its local id is aot_hold_markers of missions.json),
which lives as long as the process. Slots: masters 0 to 8, vendors 9 to 17, request givers 18 to 26 (one per hall:
every giver of a hall stands on the same point), Oddvar 27.
Each load (AoT_MCM.OnGameReload) puts the masters, the vendors and Oddvar on their markers again (LoadPass) and writes
one line: how many links were already on the marker, how many were set, how many were on another ref.}

String Function PluginName() Global
	Return "AdventurersOfTamriel_Missions.esp"
EndFunction

FormList Function List() Global
	Int lid = JsonUtil.GetIntValue(AoT_ContractsCtl.MissionsPath(), "aot_hold_markers", 0)
	If lid <= 0 || !Game.IsPluginInstalled(PluginName())
		Return None
	EndIf
	Return Game.GetFormFromFile(lid, PluginName()) as FormList
EndFunction

Int Function MasterSlot(Int aiHall) Global
	Return aiHall
EndFunction

Int Function VendorSlot(Int aiHall) Global
	Return 9 + aiHall
EndFunction

Int Function GiverSlot(Int aiHall) Global
	Return 18 + aiHall
EndFunction

Int Function OddvarSlot() Global
	Return 27
EndFunction

ObjectReference Function Get(Int aiSlot) Global
	{The marker of slot aiSlot, or None (no list, or the slot is out of it).}
	FormList l = List()
	If !l || aiSlot < 0 || aiSlot >= l.GetSize()
		Return None
	EndIf
	Return l.GetAt(aiSlot) as ObjectReference
EndFunction

Bool Function IsOurs(ObjectReference akRef) Global
	{True when akRef is one of the markers: it is never deleted.}
	If !akRef
		Return False
	EndIf
	FormList l = List()
	Return l && l.HasForm(akRef)
EndFunction

Int Function Link(Actor akActor, ObjectReference akMarker, Keyword akKeyword) Global
	{akActor linked to akMarker without keyword and, when akKeyword is given, by it too. 1 when both links already
	pointed at akMarker, 2 when a link was set, 0 when nothing could be done. The caller moved akMarker on the point
	first, so no package ever sees the marker anywhere else. A link read here can only point at a ref of a plugin.}
	If !akActor || !akMarker
		Return 0
	EndIf
	Int r = 1
	If akActor.GetLinkedRef() != akMarker
		PO3_SKSEFunctions.SetLinkedRef(akActor, akMarker)
		r = 2
	EndIf
	If akKeyword && akActor.GetLinkedRef(akKeyword) != akMarker
		PO3_SKSEFunctions.SetLinkedRef(akActor, akMarker, akKeyword)
		r = 2
	EndIf
	Return r
EndFunction

Int Function Other(Actor akActor, Keyword akKeyword) Global
	{How many of the actor's two links (without keyword, by akKeyword) point at a ref that is no marker of ours. Read
	before Link, for the line of the load.}
	If !akActor
		Return 0
	EndIf
	Int n = 0
	ObjectReference p = akActor.GetLinkedRef()
	If p && !IsOurs(p)
		n += 1
	EndIf
	If akKeyword
		ObjectReference w = akActor.GetLinkedRef(akKeyword)
		If w && !IsOurs(w)
			n += 1
		EndIf
	EndIf
	Return n
EndFunction

Function Count(Int[] akTally, Int aiResult, Int aiOther) Global
	{akTally: actors, already on the marker, set now, links found on another ref.}
	If aiResult <= 0
		Return
	EndIf
	akTally[0] = akTally[0] + 1
	If aiResult == 1
		akTally[1] = akTally[1] + 1
	Else
		akTally[2] = akTally[2] + 1
	EndIf
	akTally[3] = akTally[3] + aiOther
EndFunction

String Function Said(String asWho, Int[] akTally) Global
	Return asWho + " " + akTally[0] + " (kept " + akTally[1] + ", set " + akTally[2] + ", other " + akTally[3] + ")"
EndFunction

Function LoadPass() Global
	{Called on every load. The masters, the vendors and Oddvar back on their markers, linked to them. Unconditional line
	(the in-game test reads it): "[AoT] Hold: load, markers <n>, masters <a> (kept, set, other), vendors ..., oddvar ...".
	A request giver is put on its marker by its own load path (AoT_RequestGiver.HoldOn).}
	FormList l = List()
	If !l
		Debug.Trace("[AoT] Hold: load, no marker list (" + PluginName() + " id " + JsonUtil.GetIntValue(AoT_ContractsCtl.MissionsPath(), "aot_hold_markers", 0) + "), nothing linked")
		Return
	EndIf
	Int[] ms = new Int[4]
	Int[] vs = new Int[4]
	Int[] os = new Int[4]
	Quest mq = Game.GetFormFromFile(0x000959, PluginName()) as Quest
	AoT_GuildMasterPlayerAlias m = None
	If mq
		m = mq.GetAlias(0) as AoT_GuildMasterPlayerAlias
	EndIf
	If m
		m.LoadPass(ms)
	EndIf
	If Game.IsPluginInstalled("AdventurersOfTamriel_Guilds.esp")
		Quest vq = Game.GetFormFromFile(0x000851, "AdventurersOfTamriel_Guilds.esp") as Quest
		If vq
			AoT_GuildVendorPlayerAlias v = vq.GetAlias(0) as AoT_GuildVendorPlayerAlias
			If v
				v.LoadPass(vs)
			EndIf
		EndIf
	EndIf
	If Game.IsPluginInstalled("AdventurersOfTamriel_MainQuest.esp")
		AoT_MQ00 q = Game.GetFormFromFile(0x000801, "AdventurersOfTamriel_MainQuest.esp") as AoT_MQ00
		If q
			q.LoadPass(os)
		EndIf
	EndIf
	Debug.Trace("[AoT] Hold: load, markers " + l.GetSize() + ", " + Said("masters", ms) + ", " + Said("vendors", vs) + ", " + Said("oddvar", os))
EndFunction
