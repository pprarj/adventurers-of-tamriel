Scriptname AoT_Hall
{Places the guild board in the hall the player stands in and watches the examiner and the attendant, ACHR of the
hall's plugin since Fase 16 etapa 10 (Fase 8, D035, D037, D117).
Same shape as AoT_Attendant.EnsureAttendant: the hall is found by the table of halls, the spot is a
persistent marker of the cloned hall (BoardSpot index 2, ExaminerSpot index 4 of the hall row), the base
is looked up by form file, the ref is kept under an aot_ StorageUtil refKey per hold. No cell override.}

Function _Ensure(Int aiHall, Int aiSpotIdx, String asKeyBase, String asPlugin, Int aiBaseId) Global
	String path = AoT_Attendant.HallsPath()
	String plug = JsonUtil.GetStringValue(path, "aot_hall_plugin_" + aiHall, "")
	If plug == "" || !Game.IsPluginInstalled(plug) || !Game.IsPluginInstalled(asPlugin)
		Return
	EndIf
	String hold = JsonUtil.StringListGet(path, "aot_hall_holds", aiHall)
	String refKey = asKeyBase + hold
	Cell hall = Game.GetFormFromFile(JsonUtil.IntListGet(path, "aot_hall_" + aiHall, 0), plug) as Cell
	ObjectReference cur = StorageUtil.GetFormValue(None, refKey, None) as ObjectReference
	If cur && cur.GetParentCell() == hall
		Actor ca = cur as Actor
		If !ca || !ca.IsDead()
			Return
		EndIf
	EndIf
	ObjectReference spot = Game.GetFormFromFile(JsonUtil.IntListGet(path, "aot_hall_" + aiHall, aiSpotIdx), plug) as ObjectReference
	Form base = Game.GetFormFromFile(aiBaseId, asPlugin)
	If base && hall
		; Fase 13 etapa 6: before placing, adopt a ref of this base already in the hall (one per hall, no duplicate after a reload)
		Int nAll = hall.GetNumRefs(0)
		Int q = 0
		ObjectReference keep = None
		While q < nAll
			ObjectReference rr = hall.GetNthRef(q, 0)
			If rr && rr.GetBaseObject() == base
				Actor ra = rr as Actor
				If !keep && (!ra || !ra.IsDead())
					keep = rr
				ElseIf rr != keep
					rr.Disable()
					rr.Delete()
				EndIf
			EndIf
			q += 1
		EndWhile
		If keep
			StorageUtil.SetFormValue(None, refKey, keep)
			Return
		EndIf
	EndIf
	If !spot || !base
		Debug.Trace("[AoT] Hall: spot or base missing for " + refKey)
		Return
	EndIf
	If !spot.Is3DLoaded()
		Return
	EndIf
	ObjectReference r = spot.PlaceAtMe(base, 1, True, False)
	If r
		StorageUtil.SetFormValue(None, refKey, r)
		Debug.Trace("[AoT] Hall: placed " + refKey + " " + r + " spot=" + spot.GetPositionX() + "," + spot.GetPositionY() + "," + spot.GetPositionZ() + " ref=" + r.GetPositionX() + "," + r.GetPositionY() + "," + r.GetPositionZ() + " cellOk=" + (r.GetParentCell() == hall))
	EndIf
EndFunction

Function ExcludeFromRealNames() Global
	{Fase 16 etapa 12 (D121): Real Names - Extended renames every actor whose base is not Unique, unless the base is in its
	own list RealNamesNonUniqueNoRename (RealNamesChange.ChangeName). The attendant and the examiner lost the Unique flag
	in etapa 10 (nine refs per base), so the two bases are added to that list. No master and no file of the other mod:
	the list is looked up by form file and only when the plugin is installed; the addition stays in the save and is made
	again, if missing, at every load. Without the other mod nothing happens.}
	; Fase 19 etapa 23 (D865): each group of bases has its own check (the staff in AdventurersOfTamriel.esp, the nine masters
	; in AdventurersOfTamriel_Missions.esp); with neither installed there is nothing to list
	If !Game.IsPluginInstalled("RealNamesExtended.esp")
		Return
	EndIf
	If !Game.IsPluginInstalled("AdventurersOfTamriel.esp") && !Game.IsPluginInstalled("AdventurersOfTamriel_Missions.esp")
		Return
	EndIf
	; Fase 16 etapa 9 (D131): one call at a time. The load event of the MCM and the attendant tick can both arrive here
	; in the same second; both read HasForm = False and both add. AdjustIntValue is a single native call, so only the
	; first caller sees 1. A lock left behind by a save made inside the section (time from another session, or older
	; than 30 s) is taken over.
	Float now = Utility.GetCurrentRealTime()
	If StorageUtil.AdjustIntValue(None, "AoT_RneLock", 1) != 1
		Float t = StorageUtil.GetFloatValue(None, "AoT_RneLockT", 0.0)
		If t <= now && now - t < 30.0
			StorageUtil.AdjustIntValue(None, "AoT_RneLock", -1)
			Return
		EndIf
		StorageUtil.SetIntValue(None, "AoT_RneLock", 1)
	EndIf
	StorageUtil.SetFloatValue(None, "AoT_RneLockT", now)
	_ExcludeFromRealNamesLocked()
	StorageUtil.SetIntValue(None, "AoT_RneLock", 0)
EndFunction

Function _ExcludeFromRealNamesLocked() Global
	{Body of ExcludeFromRealNames, run under its lock.}
	FormList lst = Game.GetFormFromFile(0x000CD7, "RealNamesExtended.esp") as FormList
	If !lst
		Debug.Trace("[AoT] Real Names: list RealNamesNonUniqueNoRename not found")
		Return
	EndIf
	; Fase 19 etapa 15 (D693): every base of the two roles, read from the lists AoT_AttendantBases and AoT_ExaminerBases
	If Game.IsPluginInstalled("AdventurersOfTamriel.esp")
		_ExcludeBases(lst, _StaffList(0), Game.GetFormFromFile(0x000D99, "AdventurersOfTamriel.esp"), "attendant")
		_ExcludeBases(lst, _StaffList(1), Game.GetFormFromFile(0x000E2E, "AdventurersOfTamriel.esp"), "examiner")
	EndIf
	; Fase 19 etapa 23 (D865): the nine guild master bases, AoT_GuildMaster* (000094F to 0000957). They carry Unique, but their
	; template is an adventurer of Skyrim.esm (traits), and the other mod names what it finds below the Unique test
	If Game.IsPluginInstalled("AdventurersOfTamriel_Missions.esp")
		Int m = 0
		While m < 9
			_ExcludeBases(lst, None, Game.GetFormFromFile(0x00094F + m, "AdventurersOfTamriel_Missions.esp"), "master")
			m += 1
		EndWhile
	EndIf
EndFunction

Function _ExcludeBases(FormList akTo, FormList akBases, Form akFallback, String asWho) Global
	{Puts each base of akBases (or akFallback, without the list) on akTo.}
	Int n = 1
	If akBases
		n = akBases.GetSize()
	EndIf
	Int k = 0
	While k < n
		Form b = akFallback
		If akBases
			b = akBases.GetAt(k)
		EndIf
		If b && !akTo.HasForm(b)
			akTo.AddForm(b)
			Debug.Trace("[AoT] Real Names: " + asWho + " base " + b + " added to RealNamesNonUniqueNoRename")
		EndIf
		k += 1
	EndWhile
EndFunction

FormList Function _StaffList(Int aiRole) Global
	{Fase 19 etapa 15 (D693): the FormList of the bases of a role (0 attendant, 1 examiner), aot_staff_lists in halls.json.}
	Int id = JsonUtil.IntListGet(AoT_Attendant.HallsPath(), "aot_staff_lists", aiRole)
	If id <= 0
		Return None
	EndIf
	Return Game.GetFormFromFile(id, "AdventurersOfTamriel.esp") as FormList
EndFunction

ActorBase Function StaffBase(Int aiHall, Int aiRole, Int aiFallback) Global
	{Fase 19 etapa 15 (D690, D693): the base of a role (0 attendant, 1 examiner) in a hall, by the hall's style:
	aot_hall_staff_<hall> in halls.json. Without the key, today's base (aiFallback).}
	Int id = JsonUtil.IntListGet(AoT_Attendant.HallsPath(), "aot_hall_staff_" + aiHall, aiRole)
	If id <= 0
		id = aiFallback
	EndIf
	Return Game.GetFormFromFile(id, "AdventurersOfTamriel.esp") as ActorBase
EndFunction

Function RetireOld(Int aiHall) Global
	{Fase 19 etapa 15 (D694): the refs of today's base that a hall's style replaced (aot_hall_retired_<hall> in halls.json)
	leave an old save: Disable, one frame, Delete. The plugin marks them Initially Disabled, so a new game starts without
	them and this finds them disabled. Never while the player is in a conversation: the retirement waits for the next
	tick after the Dialogue Menu closes, and the wait is logged once. Nothing the guild keeps lives on these refs
	(membership, rank, points, contracts are on None, the quest or the player); the StorageUtil key of the hall moves
	to the new ref in WatchNpc.}
	String path = AoT_Attendant.HallsPath()
	String rkey = "aot_hall_retired_" + aiHall
	Int n = JsonUtil.IntListCount(path, rkey)
	If n <= 0
		Return
	EndIf
	String plug = JsonUtil.GetStringValue(path, "aot_hall_plugin_" + aiHall, "")
	If plug == "" || !Game.IsPluginInstalled(plug)
		Return
	EndIf
	String hold = JsonUtil.StringListGet(path, "aot_hall_holds", aiHall)
	Int k = 0
	While k < n
		Actor old = Game.GetFormFromFile(JsonUtil.IntListGet(path, rkey, k), plug) as Actor
		If old && !old.IsDisabled()
			If UI.IsMenuOpen("Dialogue Menu")
				AoT_Attendant.Warn("retirewait" + old, "[AoT] Staff: retirement of " + old + " in " + hold + " waits (dialogue open)")
				Return
			EndIf
			old.Disable()
			Utility.Wait(0.05)
			old.Delete()
			Debug.Trace("[AoT] Staff: retired " + old + " (base " + old.GetActorBase() + ") in " + hold + ", the hall's style is " + JsonUtil.GetStringValue(path, "aot_hall_style_" + aiHall, ""))
		EndIf
		k += 1
	EndWhile
EndFunction

Function _RestoreName(Actor akRef) Global
	{Gives back the name Real Names - Extended already picked for the ref (key RNE_Name in StorageUtil, which the other mod
	writes when it names an actor): the key is cleared and the display name set to the base's. Being on the list later does
	not undo a name, so a new game, or the first load with 1.2, can leave one. Without the other mod the key does not exist
	and nothing happens. Mechanism studied in another mod's fix for the same case; code is ours.}
	If !akRef || !StorageUtil.HasStringValue(akRef, "RNE_Name")
		Return
	EndIf
	ActorBase b = akRef.GetActorBase()
	If !b
		Return
	EndIf
	String renamed = StorageUtil.GetStringValue(akRef, "RNE_Name", "")
	StorageUtil.UnsetStringValue(akRef, "RNE_Name")
	akRef.SetDisplayName(b.GetName(), True)
	StorageUtil.SetStringValue(akRef, "AoT_RneNameGivenBack", renamed)
	Debug.Trace("[AoT] Real Names: name '" + renamed + "' given back to '" + b.GetName() + "' on " + akRef)
EndFunction

Function RestoreMasterNames(Quest akMasters) Global
	{Fase 19 etapa 23 (D865): the nine masters (aliases 1 to 9 of AoT_GuildMasters) give back a name Real Names - Extended
	already picked, as the attendant and the examiner do. Called at every load (AoT_GuildMasterPlayerAlias.Setup) and each
	time a master loads (AoT_GuildMasterAlias.OnLoad). No-op without the other mod.}
	If !akMasters || !Game.IsPluginInstalled("RealNamesExtended.esp")
		Return
	EndIf
	Int i = 1
	While i <= 9
		ReferenceAlias a = akMasters.GetAlias(i) as ReferenceAlias
		If a
			_RestoreName(a.GetActorReference())
		EndIf
		i += 1
	EndWhile
EndFunction

Function RestoreRealNames(Int aiHall) Global
	{Fase 16 etapa 12 (D121): the attendant (index 5) and the examiner (index 6) of one hall give back a name Real Names
	already picked.}
	String path = AoT_Attendant.HallsPath()
	String plug = JsonUtil.GetStringValue(path, "aot_hall_plugin_" + aiHall, "")
	If plug == "" || !Game.IsPluginInstalled(plug)
		Return
	EndIf
	Int idA = JsonUtil.IntListGet(path, "aot_hall_" + aiHall, 5)
	Int idE = JsonUtil.IntListGet(path, "aot_hall_" + aiHall, 6)
	If idA > 0
		_RestoreName(Game.GetFormFromFile(idA, plug) as Actor)
	EndIf
	If idE > 0
		_RestoreName(Game.GetFormFromFile(idE, plug) as Actor)
	EndIf
EndFunction

Function RestoreAllRealNames() Global
	{The 18 refs (nine halls); called at every load. No-op without Real Names - Extended.}
	If !Game.IsPluginInstalled("RealNamesExtended.esp")
		Return
	EndIf
	Int n = JsonUtil.StringListCount(AoT_Attendant.HallsPath(), "aot_hall_holds")
	Int i = 0
	While i < n
		RestoreRealNames(i)
		i += 1
	EndWhile
EndFunction

Function SwapUniforms() Global
	{Fase 19 etapa 24 (D917): the staff a save already holds change into the guild uniform, once per save. A new default
	outfit in a plugin does not reach an actor whose inventory is in the save: the old pieces stay there, worn. Looks at the
	attendant and the examiner of the nine halls (indexes 5 and 6 of the hall row) and the nine vendors (aliases 1 to 9 of
	AoT_GuildVendorsQuest). Called at every load (AoT_MCM.OnGameReload) and says how many changed. Without the guilds
	plugin or the table of halls nothing happens and the save is not marked.}
	String gplug = "AdventurersOfTamriel_Guilds.esp"
	String path = AoT_Attendant.HallsPath()
	Int n = JsonUtil.StringListCount(path, "aot_hall_holds")
	If n <= 0 || !Game.IsPluginInstalled(gplug) || !(Game.GetFormFromFile(0x00089E, gplug) as Outfit)
		Return
	EndIf
	; D918: AdjustIntValue is one native call, so of two callers at once only one sees 1
	Bool swap = !(StorageUtil.GetIntValue(None, "aot_uniform_swap", 0) > 0 || StorageUtil.AdjustIntValue(None, "aot_uniform_swap", 1) != 1)
	; D1043: a second pass, once per save too, for a save the swap of D917 already went through
	Bool clean = !(StorageUtil.GetIntValue(None, "aot_uniform_clean", 0) > 0 || StorageUtil.AdjustIntValue(None, "aot_uniform_clean", 1) != 1)
	If !swap && !clean
		Debug.Trace("[AoT] Uniform: 0 actors changed outfit on this load (done before in this save)")
		Return
	EndIf
	Quest vendors = Game.GetFormFromFile(0x000851, gplug) as Quest
	Int changed = 0
	Int dropped = 0
	Int i = 0
	While i < n
		String plug = JsonUtil.GetStringValue(path, "aot_hall_plugin_" + i, "")
		Actor a = None
		Actor e = None
		If plug != "" && Game.IsPluginInstalled(plug)
			a = Game.GetFormFromFile(JsonUtil.IntListGet(path, "aot_hall_" + i, 5), plug) as Actor
			e = Game.GetFormFromFile(JsonUtil.IntListGet(path, "aot_hall_" + i, 6), plug) as Actor
		EndIf
		Actor v = None
		If vendors
			ReferenceAlias va = vendors.GetAlias(i + 1) as ReferenceAlias
			If va
				v = va.GetActorReference()
			EndIf
		EndIf
		If swap
			changed += _SwapUniform(a, 0) + _SwapUniform(e, 1) + _SwapUniform(v, 2)
		EndIf
		dropped += _DropOldParts(a, 0) + _DropOldParts(e, 1) + _DropOldParts(v, 2)
		i += 1
	EndWhile
	Debug.Trace("[AoT] Uniform: " + changed + " actors changed outfit on this load, " + dropped + " old pieces taken out (swap=" + swap + " clean=" + clean + ")")
EndFunction

Function RegisterBoardsForII() Global
	{Fase 19 etapa S (D1046): Immersive Interactions plays its board animation (idlestudy, then the activation) for a base
	in its FormList AR_Interact_MissiveBoard (0FDA4E of ImmersiveInteractions.esp); its container entry leaves that list
	out, so the contracts board, a container, takes the board entry too. Its MCM adds the Missives board the same way,
	by AddForm. Puts in the contracts board (container 0xDB8), the old board (activator 0xE35) and the ranking board
	(activator 0x801 of the guilds plugin), when absent. At every load; without Immersive Interactions nothing happens.}
	If !Game.IsPluginInstalled("ImmersiveInteractions.esp")
		Return
	EndIf
	FormList boards = Game.GetFormFromFile(0x0FDA4E, "ImmersiveInteractions.esp") as FormList
	If !boards
		Debug.Trace("[AoT] II: board list 0FDA4E not found, nothing registered")
		Return
	EndIf
	Int added = _AddToList(boards, Game.GetFormFromFile(0x000DB8, "AdventurersOfTamriel.esp"))
	added += _AddToList(boards, Game.GetFormFromFile(0x000E35, "AdventurersOfTamriel.esp"))
	If Game.IsPluginInstalled("AdventurersOfTamriel_Guilds.esp")
		added += _AddToList(boards, Game.GetFormFromFile(0x000801, "AdventurersOfTamriel_Guilds.esp"))
	EndIf
	Debug.Trace("[AoT] II: " + added + " guild boards added to the board list on this load, size " + boards.GetSize())
EndFunction

Int Function _AddToList(FormList akList, Form akForm) Global
	If !akForm || akList.HasForm(akForm)
		Return 0
	EndIf
	akList.AddForm(akForm)
	Return 1
EndFunction

Int Function _OldOutfitId(Int aiRole) Global
	{The outfit of Skyrim.esm the role wore before the uniform (D917): attendant, examiner, vendor.}
	If aiRole == 1
		Return 0x057A2D
	ElseIf aiRole == 2
		Return 0x0330B9
	EndIf
	Return 0x09D5E0
EndFunction

Int Function _DropOldParts(Actor akActor, Int aiRole) Global
	{Fase 19 etapa S (D1043): the pieces of the outfit the role wore before (an armor part of it, not a leveled list) that
	an actor in the uniform still holds go out of its inventory. SetOutfit took the old body away because the uniform
	covers that slot, but the examiner's leather bracers stayed worn: the uniform has nothing for the hands. Returns how
	many pieces went out.}
	If !akActor
		Return 0
	EndIf
	Outfit uniform = Game.GetFormFromFile(0x00089E + aiRole, "AdventurersOfTamriel_Guilds.esp") as Outfit
	Outfit old = Game.GetFormFromFile(_OldOutfitId(aiRole), "Skyrim.esm") as Outfit
	ActorBase base = akActor.GetActorBase()
	If !uniform || !old || !base || base.GetOutfit() != uniform
		Return 0
	EndIf
	Int out = 0
	Int k = old.GetNumParts()
	While k > 0
		k -= 1
		Armor piece = old.GetNthPart(k) as Armor
		If piece
			Int c = akActor.GetItemCount(piece)
			If c > 0
				akActor.RemoveItem(piece, c, True)
				out += c
				Debug.Trace("[AoT] Uniform: " + akActor + " role " + aiRole + " old piece " + piece + " x" + c + " taken out, hands now " + akActor.GetWornForm(0x00000008))
			EndIf
		EndIf
	EndWhile
	Return out
EndFunction

Int Function _SwapUniform(Actor akActor, Int aiRole) Global
	{D917: one actor of a role (0 attendant, 1 examiner, 2 vendor). 1 when it was changed. An actor with nothing on the
	body has no inventory in the save yet and the game dresses it from its base; one already in the uniform, or whose base
	another mod gave a different outfit, is left alone.
	SetOutfit does nothing when asked for the outfit the base already has, and it removes the pieces of the base's current
	outfit only. So the base goes back to the outfit the role wore before (Skyrim.esm), then to the uniform: the second
	call takes the old pieces out and puts the new ones on.}
	If !akActor
		Return 0
	EndIf
	String gplug = "AdventurersOfTamriel_Guilds.esp"
	Form body = Game.GetFormFromFile(0x000898 + aiRole, gplug)
	Outfit uniform = Game.GetFormFromFile(0x00089E + aiRole, gplug) as Outfit
	ActorBase base = akActor.GetActorBase()
	Form worn = akActor.GetWornForm(0x00000004)
	If !body || !uniform || !base || !worn || worn == body || base.GetOutfit() != uniform
		Return 0
	EndIf
	Int oldId = _OldOutfitId(aiRole)
	Outfit old = Game.GetFormFromFile(oldId, "Skyrim.esm") as Outfit
	If !old
		Debug.Trace("[AoT] Uniform: outfit " + oldId + " of Skyrim.esm not found, " + akActor + " not changed")
		Return 0
	EndIf
	akActor.SetOutfit(old)
	akActor.SetOutfit(uniform)
	Debug.Trace("[AoT] Uniform: " + akActor + " role " + aiRole + " wore " + worn + ", now wears " + akActor.GetWornForm(0x00000004))
	Return 1
EndFunction

Function EnsureFixtures() Global
	{Board and examiner of the hall the player is in; no-op elsewhere. Called from the attendant tick.
	Fase 16 etapa 10 (D117): the examiner is a persistent ACHR of the hall's plugin (index 6 of the hall row), watched.}
	ExcludeFromRealNames()
	Int hall = AoT_Exam.HallIndexOfPlayer()
	If hall < 0
		If StorageUtil.GetIntValue(None, "aot_staffgap_hall", -1) != -1
			StorageUtil.SetIntValue(None, "aot_staffgap_hall", -1)
		EndIf
		Return
	EndIf
	RestoreRealNames(hall)
	_EnsureBoard(hall)
	_EnsureRankBoard(hall)
	If Game.IsPluginInstalled("AdventurersOfTamriel.esp")
		RetireOld(hall)
		WatchNpc(hall, 4, 6, StaffBase(hall, 1, 0x000E2E), "aot_exm_ref_", "Examiner")
	EndIf
	_LogStaffGap(hall)
EndFunction

Function _LogStaffGap(Int aiHall) Global
	{Fase 19 etapa S (D1042): once per entry into a hall, where the attendant and the vendor stand behind the counter and
	how far apart (the vendor lines of AoT_GuildVendorPlayerAlias go to AoT_Core.Log, off without the debug switch, so
	round 1 had no position at all). Not marked until both have their 3D: the next tick tries again.}
	If StorageUtil.GetIntValue(None, "aot_staffgap_hall", -1) == aiHall || !Game.IsPluginInstalled("AdventurersOfTamriel_Guilds.esp")
		Return
	EndIf
	String path = AoT_Attendant.HallsPath()
	String plug = JsonUtil.GetStringValue(path, "aot_hall_plugin_" + aiHall, "")
	If plug == "" || !Game.IsPluginInstalled(plug)
		Return
	EndIf
	Actor att = Game.GetFormFromFile(JsonUtil.IntListGet(path, "aot_hall_" + aiHall, 5), plug) as Actor
	Actor ven = None
	Quest vendors = Game.GetFormFromFile(0x000851, "AdventurersOfTamriel_Guilds.esp") as Quest
	If vendors
		ReferenceAlias va = vendors.GetAlias(aiHall + 1) as ReferenceAlias
		If va
			ven = va.GetActorReference()
		EndIf
	EndIf
	If !att || !ven || !att.Is3DLoaded() || !ven.Is3DLoaded()
		Return
	EndIf
	StorageUtil.SetIntValue(None, "aot_staffgap_hall", aiHall)
	Debug.Trace("[AoT] Hall: staff in hall " + aiHall + ", attendant " + att + " at " + att.GetPositionX() as Int + "," + att.GetPositionY() as Int + ", vendor " + ven + " at " + ven.GetPositionX() as Int + "," + ven.GetPositionY() as Int + ", distance " + att.GetDistance(ven) as Int)
EndFunction

Bool Function _Created(ObjectReference akRef) Global
	{True for a ref the game created at runtime (FormID FF000000 to FFFFFFFF); never true for a plugin's ref.}
	Int id = akRef.GetFormID()
	Return id < 0 && id >= -16777216
EndFunction

Actor Function WatchNpc(Int aiHall, Int aiSpotIdx, Int aiRefIdx, ActorBase akBase, String asKeyBase, String asWho) Global
	{Fase 16 etapa 10 (D117): the NPC of a hall is the plugin's persistent ACHR named by index aiRefIdx of the hall row in
	halls.json. Migration of a 1.0/1.1 save: every ref of the base the script created by PlaceAtMe in this hall (FF
	FormID), the one kept under the old StorageUtil key included, is disabled and deleted; the plugin's ref stays.
	The plugin's ref is restored only when disabled, dead or out of the hall, and the reason is logged.
	Returns the plugin's ref, or None when the plugin or the table has none for this hall.}
	String path = AoT_Attendant.HallsPath()
	String plug = JsonUtil.GetStringValue(path, "aot_hall_plugin_" + aiHall, "")
	If plug == "" || !akBase || !Game.IsPluginInstalled(plug)
		Return None
	EndIf
	String hold = JsonUtil.StringListGet(path, "aot_hall_holds", aiHall)
	String refKey = asKeyBase + hold
	Cell hall = Game.GetFormFromFile(JsonUtil.IntListGet(path, "aot_hall_" + aiHall, 0), plug) as Cell
	Actor mine = None
	Int refId = JsonUtil.IntListGet(path, "aot_hall_" + aiHall, aiRefIdx)
	If refId > 0
		mine = Game.GetFormFromFile(refId, plug) as Actor
	EndIf
	If !hall || !mine || mine.GetActorBase() != akBase
		AoT_Attendant.Warn("noref" + asWho + hold, "[AoT] " + asWho + ": no ref of the plugin for " + hold + " (halls.json index " + aiRefIdx + " = " + refId + " in " + plug + "), nothing watched")
		Return None
	EndIf
	; migration (D117): the plugin's ref wins over any created one, the stored one included (it was the keeper before)
	ObjectReference stored = StorageUtil.GetFormValue(None, refKey, None) as ObjectReference
	If stored && stored != mine && _Created(stored)
		Debug.Trace("[AoT] " + asWho + ": created ref removed " + stored + " (stored key " + refKey + "), the plugin's is " + mine)
		stored.Disable()
		stored.Delete()
	EndIf
	Int n = hall.GetNumRefs(43)
	Int k = 0
	While k < n
		ObjectReference r = hall.GetNthRef(k, 43)
		If r && r != mine && r != stored && r.GetBaseObject() == akBase && _Created(r)
			Debug.Trace("[AoT] " + asWho + ": created ref removed " + r + " in " + hold + ", the plugin's is " + mine)
			r.Disable()
			r.Delete()
		EndIf
		k += 1
	EndWhile
	String why = ""
	If mine.IsDisabled()
		why += " disabled"
		mine.Enable()
	EndIf
	If mine.IsDead()
		why += " dead"
		mine.Resurrect()
	EndIf
	If mine.GetParentCell() != hall
		why += " out of the hall"
		ObjectReference spot = Game.GetFormFromFile(JsonUtil.IntListGet(path, "aot_hall_" + aiHall, aiSpotIdx), plug) as ObjectReference
		If spot
			mine.MoveTo(spot)
		EndIf
	EndIf
	If why != ""
		Debug.Trace("[AoT] " + asWho + ": plugin ref " + mine + " restored in " + hold + " (" + why + " )")
	EndIf
	; D126: the examiner's base package became stay-at-editor-location; a save that already holds the ref re-evaluates
	; it once, with the 3D loaded, so she walks back to her spot on this load and not at the next package change
	String pkgKey = refKey + "_pkg"
	If StorageUtil.GetIntValue(None, pkgKey, 0) < 1 && mine.Is3DLoaded()
		mine.EvaluatePackage()
		StorageUtil.SetIntValue(None, pkgKey, 1)
		Debug.Trace("[AoT] " + asWho + ": package re-evaluated once for " + mine + " in " + hold)
	EndIf
	If stored != mine
		StorageUtil.SetFormValue(None, refKey, mine)
		Debug.Trace("[AoT] " + asWho + ": watching the plugin ref " + mine + " (base " + akBase + ") in " + hold)
	EndIf
	Return mine
EndFunction

Function _EnsureBoard(Int aiHall) Global
	{Fase 9 (D039): the board is a container that holds the contract notes. Without the contracts
	plugin the Fase 8 activator stays. The Fase 8 activator of the hold is removed once.
	Fase 16 etapa 13 (D123): our board (0x000DB8) always stands at the BoardSpot (index 2 of the hall row), key
	aot_cboard_ref_<hold>, alias 0, with our offers. With Missives installed the Missives board (Missives.esp 0x0012CB)
	stands at the second spot (index 7), key aot_mboard_ref_<hold>, alias 1, with the Missives offers: a Missives or
	Monster Hunt quest creates its note in the nearest board of that base (GetIsID), never in ours.
	A save of 1.0 to 1.2 with Missives kept the Missives board under aot_cboard_ref_: that ref is adopted as the Missives
	board (moved to its spot, its notes stay) and our untaken offers on it leave.}
	String plugin = AoT_ContractsCtl.PluginName()
	If !Game.IsPluginInstalled(plugin)
		_Ensure(aiHall, 2, "aot_board_ref_", "AdventurersOfTamriel.esp", 0x000E35)
		Return
	EndIf
	String path = AoT_Attendant.HallsPath()
	String plug = JsonUtil.GetStringValue(path, "aot_hall_plugin_" + aiHall, "")
	If plug == "" || !Game.IsPluginInstalled(plug)
		Return
	EndIf
	String hold = JsonUtil.StringListGet(path, "aot_hall_holds", aiHall)
	ObjectReference old = StorageUtil.GetFormValue(None, "aot_board_ref_" + hold, None) as ObjectReference
	If old
		old.Disable()
		old.Delete()
		StorageUtil.UnsetFormValue(None, "aot_board_ref_" + hold)
		Debug.Trace("[AoT] Hall: Fase 8 board removed " + old)
	EndIf
	Form ours = Game.GetFormFromFile(0x000DB8, plugin)
	Form miss = None
	If Game.IsPluginInstalled("Missives.esp")
		miss = Game.GetFormFromFile(0x0012CB, "Missives.esp")
	EndIf
	Cell hall = Game.GetFormFromFile(JsonUtil.IntListGet(path, "aot_hall_" + aiHall, 0), plug) as Cell
	AoT_ContractsCtl ctl = AoT_ContractsCtl.Get()
	AoT_GuildBoardAlias ba = None
	AoT_GuildBoardAlias bm = None
	If ctl
		ba = ctl.GetAlias(0) as AoT_GuildBoardAlias
		bm = ctl.GetAlias(1) as AoT_GuildBoardAlias
	EndIf
	String refKey = "aot_cboard_ref_" + hold
	String missKey = "aot_mboard_ref_" + hold
	ObjectReference cur = StorageUtil.GetFormValue(None, refKey, None) as ObjectReference
	If cur && cur.GetBaseObject() != ours
		If miss && cur.GetBaseObject() == miss && !StorageUtil.GetFormValue(None, missKey, None)
			; D123: the Missives board of a save with one board becomes the Missives board; our offers on it leave
			StorageUtil.SetFormValue(None, missKey, cur)
			If ba
				ba.RetireOwn(cur)
			EndIf
			StorageUtil.SetIntValue(None, "aot_board_epoch", StorageUtil.GetIntValue(None, "aot_board_epoch", 0) + 1)
			Debug.Trace("[AoT] Hall: one-board save, " + cur + " adopted as the Missives board of " + hold)
		Else
			Debug.Trace("[AoT] Hall: board base changed, replacing " + cur)
			cur.Disable()
			cur.Delete()
		EndIf
		StorageUtil.UnsetFormValue(None, refKey)
		cur = None
	EndIf
	cur = _PlaceBoard(aiHall, plug, hall, ours, refKey, 2, cur)
	If ctl && cur
		ctl.SetBoard(cur)
		; Fase 14 etapa 2: fill the board while the player is in the hall, not on activation (R2-6, R2-7)
		If ba
			ba.RequestRefresh()
		EndIf
	EndIf
	ObjectReference mb = StorageUtil.GetFormValue(None, missKey, None) as ObjectReference
	If !miss
		If mb || StorageUtil.GetFormValue(None, missKey, None)
			StorageUtil.UnsetFormValue(None, missKey)
		EndIf
		If ctl
			ctl.SetMissBoard(None)
		EndIf
		Return
	EndIf
	If mb && mb.GetBaseObject() != miss
		mb.Disable()
		mb.Delete()
		StorageUtil.UnsetFormValue(None, missKey)
		mb = None
	EndIf
	mb = _PlaceBoard(aiHall, plug, hall, miss, missKey, 7, mb)
	If ctl && mb
		ctl.SetMissBoard(mb)
		If bm
			bm.RequestRefresh()
		EndIf
	EndIf
EndFunction

Function _EnsureRankBoard(Int aiHall) Global
	{Fase 19 etapa 10 (D550, D551): the ranking board (ACTI 0x801 of AdventurersOfTamriel_Guilds.esp), one per hall, key
	aot_rboard_ref_<hold>. Its spot is not a marker of the hall's plugin but the float list aot_hall_rankboard_<n> of the
	table of halls: x, y, z and the rotation Z in degrees, in the hall cell. Placed at the BoardSpot (index 2) while its
	3D is loaded, then set on its spot; a ref of the base already in the hall is adopted (one per hall after a reload),
	any other removed; a ref more than 8 u off goes back. No-op without the guilds plugin, or while the BoardSpot has no
	3D (D1045: the search starts from it).}
	String gplug = "AdventurersOfTamriel_Guilds.esp"
	If !Game.IsPluginInstalled(gplug)
		Return
	EndIf
	String path = AoT_Attendant.HallsPath()
	String plug = JsonUtil.GetStringValue(path, "aot_hall_plugin_" + aiHall, "")
	String spotKey = "aot_hall_rankboard_" + aiHall
	If plug == "" || !Game.IsPluginInstalled(plug) || JsonUtil.FloatListCount(path, spotKey) < 4
		Return
	EndIf
	Float x = JsonUtil.FloatListGet(path, spotKey, 0)
	Float y = JsonUtil.FloatListGet(path, spotKey, 1)
	Float z = JsonUtil.FloatListGet(path, spotKey, 2)
	Float rz = JsonUtil.FloatListGet(path, spotKey, 3)
	String hold = JsonUtil.StringListGet(path, "aot_hall_holds", aiHall)
	String refKey = "aot_rboard_ref_" + hold
	Cell hall = Game.GetFormFromFile(JsonUtil.IntListGet(path, "aot_hall_" + aiHall, 0), plug) as Cell
	Form base = Game.GetFormFromFile(0x000801, gplug)
	If !hall || !base
		Debug.Trace("[AoT] Hall: cell or base missing for " + refKey)
		Return
	EndIf
	ObjectReference spot = Game.GetFormFromFile(JsonUtil.IntListGet(path, "aot_hall_" + aiHall, 2), plug) as ObjectReference
	If !spot || !spot.Is3DLoaded()
		Return
	EndIf
	ObjectReference cur = StorageUtil.GetFormValue(None, refKey, None) as ObjectReference
	If cur && (cur.GetParentCell() != hall || cur.GetBaseObject() != base)
		cur = None
	EndIf
	; Fase 19 etapa S (D1045): one native search for the boards of the base near the spot, instead of a walk over every
	; ref of the cell (some 400 refs, two calls each, measured 13 s between the contracts board and this one). The first
	; ref of the hall is kept when none is stored; any other is removed, so two callers at once (the two boards of
	; Dawnstar in a test round of 1.5.0) end with one at the next pass.
	ObjectReference[] found = PO3_SKSEFunctions.FindAllReferencesOfType(spot, base, 8192.0)
	Int q = 0
	While q < found.Length
		ObjectReference rr = found[q]
		If rr && rr != cur && rr.GetParentCell() == hall
			If !cur
				cur = rr
			Else
				Debug.Trace("[AoT] Hall: extra " + refKey + " " + rr + " removed, kept " + cur)
				rr.Disable()
				rr.Delete()
			EndIf
		EndIf
		q += 1
	EndWhile
	If !cur
		; placed disabled, set on its spot, then shown: never seen at the BoardSpot
		cur = spot.PlaceAtMe(base, 1, True, True)
		If !cur
			Return
		EndIf
		cur.SetPosition(x, y, z)
		cur.SetAngle(0.0, 0.0, rz)
		cur.Enable()
		StorageUtil.SetFormValue(None, refKey, cur)
		Debug.Trace("[AoT] Hall: placed " + refKey + " " + cur + " at " + cur.GetPositionX() + "," + cur.GetPositionY() + "," + cur.GetPositionZ() + " rz=" + cur.GetAngleZ() + " cellOk=" + (cur.GetParentCell() == hall) + " found=" + found.Length)
		Return
	EndIf
	If StorageUtil.GetFormValue(None, refKey, None) != cur
		StorageUtil.SetFormValue(None, refKey, cur)
	EndIf
	Float dx = cur.GetPositionX() - x
	Float dy = cur.GetPositionY() - y
	Float dz = cur.GetPositionZ() - z
	If dx * dx + dy * dy + dz * dz > 64.0
		cur.SetPosition(x, y, z)
		cur.SetAngle(0.0, 0.0, rz)
		Debug.Trace("[AoT] Hall: " + refKey + " " + cur + " moved to its spot")
	EndIf
	If cur.IsDisabled()
		cur.Enable()
	EndIf
EndFunction

ObjectReference Function _PlaceBoard(Int aiHall, String asPlug, Cell akHall, Form akBase, String asKey, Int aiSpotIdx, ObjectReference akCur) Global
	{Fase 16 etapa 13 (D123): the board of base akBase at the spot of index aiSpotIdx of the hall row, kept under asKey.
	A ref of the hall more than 8 u off its spot goes to it (the adopted Missives board, D123). A ref out of the hall
	is replaced by a new one, placed only when the spot's 3D is loaded. Returns the ref, or None.}
	If !akBase || !akHall
		Return None
	EndIf
	ObjectReference spot = None
	Int spotId = JsonUtil.IntListGet(AoT_Attendant.HallsPath(), "aot_hall_" + aiHall, aiSpotIdx)
	If spotId > 0
		spot = Game.GetFormFromFile(spotId, asPlug) as ObjectReference
	EndIf
	If akCur && akCur.GetParentCell() == akHall
		If spot && akCur.GetDistance(spot) > 8.0
			akCur.MoveTo(spot)
			Debug.Trace("[AoT] Hall: " + asKey + " " + akCur + " moved to its spot " + spot)
		EndIf
		Return akCur
	EndIf
	If !spot || !spot.Is3DLoaded()
		Return None
	EndIf
	ObjectReference r = spot.PlaceAtMe(akBase, 1, True, False)
	If r
		StorageUtil.SetFormValue(None, asKey, r)
		Debug.Trace("[AoT] Hall: placed " + asKey + " " + r + " base=" + akBase)
	EndIf
	Return r
EndFunction