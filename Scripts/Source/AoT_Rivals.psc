Scriptname AoT_Rivals extends Quest
{Fase 19 etapa 13 (D580 to D589): rival adventurers at the door of a contract's dungeon. The quest AoT_RivalsQuest of the
guilds plugin, Start Game Enabled, no contract, no objective, no ledger entry. Alias 0 is the player
(AoT_RivalsPlayerAlias); alias 1 is the Target location that MarkerOf forces before it starts AoT_RivalScoutQuest, whose
alias 1 fills with the OutsideEntranceMarker of that place (D581).
The draw (D582): once, when a contract opens (AoT_Contract.TryOpen), kept on the contract quest (aot_rival_cid,
aot_rival_spot, aot_rival_final, aot_rival_done, aot_rival_marker; the per-quest exception of D002), so a load draws
nothing again. A contract opened before this etapa has no key and gets nothing. Spot 1 is the way out (E3): the group is
placed at the marker when the Boss dies with the player inside, and waits there. Spot 2 is the way in (E1): the group
is placed while the marker is not loaded and the player has not gone in. Never a lair contract (AoT_ContractClear), never
a place without the marker, at most one group per contract and one in the world.
The group (D583 to D585) borrows the shape of AoT_RequestTrap: the placed actors are held in a script array, which keeps
them persistent; the PO3 kill event reads the deaths; Release lets them go with the player far away (Disable and
Delete), or, with a member loaded, StopCombat, Disable, one frame, Delete (the order of f19-sg1). Dead bodies are only
deleted, so the engine removes them once they are no longer loaded (D278).
D793: a member stays 3D loaded in the exterior buffer while the player is in an interior, so "far" is also "no loaded
member the player can see" (another cell with an interior on either side, or another worldspace); while one can be
seen, the group is checked again every few seconds by the update the draw also uses.
D797: right after a load the player's location can read None inside the place for many seconds (the f19-sg11c1 round
read None 10 s after the load, in the same interior that read the place before the save). None after a load is not
"out of the place": the group holds, is checked again a few times, and is left to the next location change.
D845: the same holds for the two spots. In an interior, a None location right after a load neither puts an E1 group
at the door nor skips the E3 as "not inside": the decision waits, on the same update and the same tries as the group.
D850: "in the place" is the place or a child of it; a parent of it (the hold's wilderness) is out of the place.}

ObjectReference[] _foes
Int[] _tiers
Int _nFoes = 0
; Fase 22 etapa 11 (D1288 to D1291): the allies of the player's guild placed with the group, released with it
ObjectReference[] _allies
Int _nAllies = 0
Quest _contract = None
Location _place = None
ObjectReference _marker = None
Int _guild = 0
Int _named = -1
Int _spot = 0
Bool _met = False
Bool _relDone = False
Bool _releasing = False
Bool _scouting = False
Bool _retest = False
Bool _afterLoad = False
Int _unresolvedLeft = 0
Bool _unresolvedHeld = False
Bool _entryHeld = False

Float Property RetestSeconds = 3.0 AutoReadOnly
Int Property UnresolvedTries = 10 AutoReadOnly
; ---------------------------------------------------------------------------------------------------- access

String Function PluginName() Global
	Return "AdventurersOfTamriel_Guilds.esp"
EndFunction

AoT_Rivals Function Get() Global
	Return Game.GetFormFromFile(0x803, PluginName()) as AoT_Rivals
EndFunction

Int Function OptPct() Global
	{The settings page's slider, 0 to 50; the table's value (aot_rival_opt_default, 25) when never set. 0 turns rivals off.}
	Int v = StorageUtil.GetIntValue(None, "aot_opt_rival_pct", AoT_Guilds.DataInt("aot_rival_opt_default", 25))
	If v < 0
		Return 0
	ElseIf v > 50
		Return 50
	EndIf
	Return v
EndFunction

Int Function ChanceFor(Int aiValue) Global
	{D582: percent of a contract of this value (GoldFor of its class and band): aot_rival_chance_min at
	aot_rival_value_lo and below, aot_rival_chance_max at aot_rival_value_hi and above, a straight line between; then
	times the slider over its default.}
	Int lo = AoT_Guilds.DataInt("aot_rival_value_lo", 300)
	Int hi = AoT_Guilds.DataInt("aot_rival_value_hi", 2000)
	Int cmin = AoT_Guilds.DataInt("aot_rival_chance_min", 5)
	Int cmax = AoT_Guilds.DataInt("aot_rival_chance_max", 25)
	Float f = 0.0
	If hi > lo
		f = (aiValue - lo) as Float / (hi - lo) as Float
	EndIf
	If f < 0.0
		f = 0.0
	ElseIf f > 1.0
		f = 1.0
	EndIf
	Float base = cmin as Float + (cmax - cmin) as Float * f
	Int def = AoT_Guilds.DataInt("aot_rival_opt_default", 25)
	If def <= 0
		def = 25
	EndIf
	Return Math.Floor(base * OptPct() as Float / def as Float + 0.5)
EndFunction

Bool Function InPlace(Location akLoc, Location akPlace) Global
	{The player's location is the place or one of its children. X.IsChild(Y) is "Y is a child of X" (Location.psc), so a
	parent of the place (the hold, the wilderness around it) is not inside.}
	Return akLoc && akPlace && (akLoc == akPlace || akPlace.IsChild(akLoc))
EndFunction

Outfit Function TierOutfit(Int aiTier) Global
	Return Game.GetFormFromFile(AoT_Guilds.DataAt("aot_rival_outfit", aiTier, 0), PluginName()) as Outfit
EndFunction

ActorBase Function NamedBase(Int aiName) Global
	Return Game.GetFormFromFile(AoT_Guilds.DataAt("aot_rival_npc", aiName, 0), PluginName()) as ActorBase
EndFunction

ActorBase Function GenericBase(Int aiTier, Int aiFace) Global
	Int per = AoT_Guilds.DataInt("aot_rival_per_tier", 4)
	Return Game.GetFormFromFile(AoT_Guilds.DataAt("aot_rival_gen", aiTier * per + aiFace, 0), PluginName()) as ActorBase
EndFunction

Int Function TierOfPosition(Int aiPos) Global
	{D584: the tier of a generic member, by the position of its guild on the board (aot_rival_pos_cut, aot_rival_pos_tier).}
	String path = AoT_Guilds.DataPath()
	Int n = JsonUtil.IntListCount(path, "aot_rival_pos_cut")
	Int i = 0
	While i < n
		If aiPos > 0 && aiPos <= JsonUtil.IntListGet(path, "aot_rival_pos_cut", i)
			Return AoT_Guilds.DataAt("aot_rival_pos_tier", i, 1)
		EndIf
		i += 1
	EndWhile
	Return AoT_Guilds.DataAt("aot_rival_pos_tier", n, 1)
EndFunction

Int Function TierOfName(Int aiName) Global
	{D584: the rank of the name (F to S), one more in the top of the board (aot_rival_top), never above S.}
	Int t = AoT_Guilds._NameRank(aiName)
	Int[] keys = AoT_Ranking.NameKeys()
	Int top = AoT_Guilds.DataInt("aot_rival_top", 3)
	Int i = 0
	While i < keys.Length && i < top
		If keys[i] % 64 == aiName
			If t < 6
				t += 1
			EndIf
			Return t
		EndIf
		i += 1
	EndWhile
	Return t
EndFunction

; ---------------------------------------------------------------------------------------------------- life

Event OnInit()
	Register()
EndEvent

Function Register()
	RegisterForModEvent("AoT_BossDied", "OnBossDied")
	RegisterForModEvent("AoT_RivalForce", "OnRivalForce")
EndFunction

Function NewLoad()
	{Called by the player alias on every load.}
	Register()
	If _nFoes > 0
		PO3_Events_Form.RegisterForActorKilled(self)
	EndIf
	; D797: until the next location change, a None location is "not read yet", not "out of the place"
	_afterLoad = True
	_unresolvedLeft = UnresolvedTries
	_unresolvedHeld = False
	_entryHeld = False
	Actor p = Game.GetPlayer()
	AoT_Core.Log("[AoT] Rivals: load group=" + _nFoes + " contract=" + _contract + " spot=" + _spot + " met=" + _met + " ploc=" + p.GetCurrentLocation() + " pcell=" + p.GetParentCell() + " pinterior=" + p.IsInInterior())
	CheckGroup("load")
	CheckEntrances("load")
	CheckExits("load")
EndFunction

Bool Function Unresolved(String asWhat, String asWhy)
	{D797, D845: True right after a load while the player's location reads None (not read yet). The first read with a
	location ends the wait for everyone.}
	If !_afterLoad
		Return False
	EndIf
	Location loc = Game.GetPlayer().GetCurrentLocation()
	If !loc
		Return True
	EndIf
	If _unresolvedLeft < UnresolvedTries
		AoT_Core.Log("[AoT] Rivals: resolved " + asWhat + " ploc=" + loc + " at=" + asWhy + " tries=" + (UnresolvedTries - _unresolvedLeft))
	EndIf
	_afterLoad = False
	_unresolvedLeft = 0
	Return False
EndFunction

Bool Function HoldUnresolved(String asWhat, String asWhy)
	{D797, D845: one line, and the single update checks again; each retest round spends one of the UnresolvedTries
	(OnUpdate), whoever held. With none left the next location change decides. True when a retest was asked.}
	Actor p = Game.GetPlayer()
	If _unresolvedLeft > 0
		AoT_Core.Log("[AoT] Rivals: hold " + asWhat + " why=unresolved at=" + asWhy + " left=" + _unresolvedLeft + " pcell=" + p.GetParentCell() + " pinterior=" + p.IsInInterior())
		_unresolvedHeld = True
		Wake(RetestSeconds)
		Return True
	EndIf
	AoT_Core.Log("[AoT] Rivals: hold " + asWhat + " why=unresolved at=" + asWhy + " left=0 wait=moved")
	Return False
EndFunction

Event OnRivalForce(Int aiSpot)
	{D588: the test hook. The next draw falls on this spot without the chance (1 out, 2 in, 0 cancels); the slider at 0
	still wins.}
	StorageUtil.SetIntValue(None, "aot_rival_force", aiSpot)
	AoT_Core.Log("[AoT] Rivals: force spot=" + aiSpot)
EndEvent

; ---------------------------------------------------------------------------------------------------- the draw

Function Roll(AoT_Contract akC, Int aiId) Global
	{Called by AoT_Contract.TryOpen when the contract opens in the ledger, never again for the same id.}
	AoT_Rivals r = Get()
	If r && akC && aiId > 0
		r.DoRoll(akC, aiId)
	EndIf
EndFunction

Function DoRoll(AoT_Contract akC, Int aiId)
	If !AoT_Core._CanWrite()
		Return
	EndIf
	Quest q = akC as Quest
	Int forced = StorageUtil.GetIntValue(None, "aot_rival_force", 0)
	StorageUtil.UnsetIntValue(None, "aot_rival_force")
	Int opt = OptPct()
	Int value = AoT_Core.GoldFor(akC.MissionGoldClass(), akC.Band)
	Int chance = ChanceFor(value)
	Int drawn = -1
	Int spot = 0
	String why = ""
	StorageUtil.SetIntValue(q, "aot_rival_cid", aiId)
	StorageUtil.UnsetIntValue(q, "aot_rival_done")
	StorageUtil.UnsetFormValue(q, "aot_rival_marker")
	If opt <= 0
		why = "off"
	ElseIf (akC as AoT_ContractClear)
		why = "lair"
	ElseIf !akC.DungeonLocation() || !akC.TargetActor()
		why = "no-boss"
	ElseIf forced > 0
		spot = forced
	Else
		drawn = Utility.RandomInt(0, 99)
		If drawn < chance
			spot = 2
			If Utility.RandomInt(0, 99) < AoT_Guilds.DataInt("aot_rival_exit_pct", 70)
				spot = 1
			EndIf
		Else
			why = "chance"
		EndIf
	EndIf
	StorageUtil.SetIntValue(q, "aot_rival_spot", spot)
	AoT_Core.Log("[AoT] Rivals: draw q=" + q + " id=" + aiId + " value=" + value + " chance=" + chance + " opt=" + opt + " drawn=" + drawn + " forced=" + forced + " -> " + spot)
	If spot == 0
		Finalize(q, opt, forced, why)
		Return
	EndIf
	; the scout starts a quest: never inside the container menu the note is taken in (the update waits for the game)
	StorageUtil.UnsetIntValue(q, "aot_rival_final")
	StorageUtil.SetIntValue(q, "aot_rival_forced", forced)
	StorageUtil.FormListAdd(None, "aot_rival_pending", q, False)
	Wake(0.5)
EndFunction

Function Wake(Float afSeconds)
	{D793: one single update serves the draw waiting (aot_rival_pending) and the group retest (_retest); a new
	registration replaces the old one, so a draw waiting never waits longer than half a second.}
	If afSeconds > 0.5 && StorageUtil.FormListCount(None, "aot_rival_pending") > 0
		afSeconds = 0.5
	EndIf
	RegisterForSingleUpdate(afSeconds)
EndFunction

Function Finalize(Quest akQ, Int aiOpt, Int aiForced, String asWhy)
	StorageUtil.SetIntValue(akQ, "aot_rival_final", 1)
	ObjectReference m = StorageUtil.GetFormValue(akQ, "aot_rival_marker", None) as ObjectReference
	AoT_Core.Log("[AoT] Rivals: roll q=" + akQ + " id=" + StorageUtil.GetIntValue(akQ, "aot_rival_cid", 0) + " opt=" + aiOpt + " marker=" + m + " forced=" + aiForced + " -> spot=" + StorageUtil.GetIntValue(akQ, "aot_rival_spot", 0) + " why=" + asWhy)
EndFunction

Event OnUpdate()
	Int i = StorageUtil.FormListCount(None, "aot_rival_pending") - 1
	Bool scouted = i >= 0
	While i >= 0
		Quest q = StorageUtil.FormListGet(None, "aot_rival_pending", i) as Quest
		StorageUtil.FormListRemoveAt(None, "aot_rival_pending", i)
		If q
			Scout(q)
		EndIf
		i -= 1
	EndWhile
	; D845: one retest round after a load spends one try, whoever held (group, E1, E3)
	Bool waited = _unresolvedHeld
	_unresolvedHeld = False
	Bool entry = _entryHeld
	_entryHeld = False
	If waited && _unresolvedLeft > 0
		_unresolvedLeft -= 1
	EndIf
	Bool freed = False
	If _retest
		_retest = False
		CheckGroup("retest")
		freed = _nFoes == 0
	EndIf
	If scouted
		CheckEntrances("open")
	ElseIf freed || entry
		CheckEntrances("retest")
	EndIf
	If waited
		CheckExits("retest")
	EndIf
EndEvent

Bool Function Current(Quest akQ)
	{The keys of the draw belong to the contract open now on this quest (a repeatable quest gets a new id each time).}
	If !akQ || !StorageUtil.HasIntValue(akQ, "aot_rival_cid")
		Return False
	EndIf
	Int id = AoT_Core.FindOpenContract(akQ)
	Return id > 0 && id == StorageUtil.GetIntValue(akQ, "aot_rival_cid", 0)
EndFunction

Function Scout(Quest akQ)
	{The second half of the draw: the marker of the place, once.}
	If StorageUtil.GetIntValue(akQ, "aot_rival_final", 0) == 1 || !Current(akQ)
		Return
	EndIf
	AoT_Contract c = akQ as AoT_Contract
	Int spot = StorageUtil.GetIntValue(akQ, "aot_rival_spot", 0)
	String why = ""
	ObjectReference m = MarkerOf(c.DungeonLocation())
	If m
		StorageUtil.SetFormValue(akQ, "aot_rival_marker", m)
		If spot == 2
			StorageUtil.FormListAdd(None, "aot_rival_e1", akQ, False)
		EndIf
	Else
		spot = 0
		why = "no-marker"
		StorageUtil.SetIntValue(akQ, "aot_rival_spot", 0)
	EndIf
	Finalize(akQ, OptPct(), StorageUtil.GetIntValue(akQ, "aot_rival_forced", 0), why)
EndFunction

ObjectReference Function MarkerOf(Location akPlace)
	{D581: the OutsideEntranceMarker of a place, read through the scout quest (the place is forced into the Target, the
	scout fills its alias from it, the reference is read, the scout stops). None when the place has none.}
	If !akPlace
		Return None
	EndIf
	Int n = 0
	While _scouting && n < 50
		Utility.Wait(0.1)
		n += 1
	EndWhile
	_scouting = True
	Float t0 = Utility.GetCurrentRealTime()
	Quest s = Game.GetFormFromFile(0x804, PluginName()) as Quest
	LocationAlias target = GetAlias(1) as LocationAlias
	ObjectReference m = None
	Bool started = False
	If s && target
		If s.IsRunning()
			s.Stop()
		EndIf
		target.ForceLocationTo(akPlace)
		started = s.Start()
		If started
			ReferenceAlias a = s.GetAlias(1) as ReferenceAlias
			If a
				m = a.GetReference()
			EndIf
			s.Stop()
		EndIf
		target.Clear()
	EndIf
	_scouting = False
	AoT_Core.Log("[AoT] Rivals: scout place=" + akPlace + " started=" + started + " marker=" + m + " ms=" + ((Utility.GetCurrentRealTime() - t0) * 1000.0) as Int)
	Return m
EndFunction

; ---------------------------------------------------------------------------------------------------- the two spots

Event OnBossDied(Form akQuest)
	{E3: sent by AoT_ContractTargetAlias when the Boss of a contract dies, before the contract is done.}
	Quest q = akQuest as Quest
	AoT_Contract c = akQuest as AoT_Contract
	If !c
		Return
	EndIf
	If !Current(q)
		AoT_Core.Log("[AoT] Rivals: skip q=" + q + " why=no-roll")
		Return
	EndIf
	If StorageUtil.GetIntValue(q, "aot_rival_done", 0) == 1
		AoT_Core.Log("[AoT] Rivals: skip q=" + q + " why=done")
		Return
	EndIf
	If StorageUtil.GetIntValue(q, "aot_rival_final", 0) != 1
		Scout(q)
	EndIf
	Int spot = StorageUtil.GetIntValue(q, "aot_rival_spot", 0)
	If spot != 1
		AoT_Core.Log("[AoT] Rivals: skip q=" + q + " why=spot-" + spot)
		Return
	EndIf
	If !ExitSpot(q, c, "boss died")
		StorageUtil.FormListAdd(None, "aot_rival_e3", q, False)
	EndIf
EndEvent

Bool Function ExitSpot(Quest akQ, AoT_Contract akC, String asWhy)
	{E3 with the Boss dead: the group at the marker when the player is in the place's interior. D845: in an interior, a
	location not read yet after a load holds the decision (False; aot_rival_e3 keeps the contract).}
	Actor p = Game.GetPlayer()
	If p.IsInInterior() && Unresolved("q=" + akQ + " spot=E3", asWhy)
		HoldUnresolved("q=" + akQ + " spot=E3", asWhy)
		Return False
	EndIf
	If !p.IsInInterior() || !InPlace(p.GetCurrentLocation(), akC.DungeonLocation())
		StorageUtil.SetIntValue(akQ, "aot_rival_done", 1)
		AoT_Core.Log("[AoT] Rivals: skip q=" + akQ + " why=not-inside loc=" + p.GetCurrentLocation() + " at=" + asWhy)
		Return True
	EndIf
	Spawn(akC, 1, asWhy)
	Return True
EndFunction

Function CheckExits(String asWhy)
	{D845: an E3 held after a load is decided again on the retest, on a load and on a location change.}
	Int i = StorageUtil.FormListCount(None, "aot_rival_e3") - 1
	While i >= 0
		Quest q = StorageUtil.FormListGet(None, "aot_rival_e3", i) as Quest
		AoT_Contract c = q as AoT_Contract
		If !c || !Current(q) || StorageUtil.GetIntValue(q, "aot_rival_done", 0) == 1
			StorageUtil.FormListRemoveAt(None, "aot_rival_e3", i)
			AoT_Core.Log("[AoT] Rivals: skip q=" + q + " spot=E3 why=stale at=" + asWhy)
		ElseIf ExitSpot(q, c, asWhy)
			StorageUtil.FormListRemoveAt(None, "aot_rival_e3", i)
		EndIf
		i -= 1
	EndWhile
EndFunction

Function CheckEntrances(String asWhy)
	{E1: every contract waiting with spot 2 gets its group at the marker while the marker is not loaded and the player is
	not in the place's interior; it gives up when the Boss is dead or the player went in first. D845: in an interior, a
	location not read yet after a load holds the contract in the list (no group, no drop).}
	Actor p = Game.GetPlayer()
	Int i = StorageUtil.FormListCount(None, "aot_rival_e1") - 1
	While i >= 0
		Quest q = StorageUtil.FormListGet(None, "aot_rival_e1", i) as Quest
		AoT_Contract c = q as AoT_Contract
		String drop = ""
		Bool held = False
		If !c || !Current(q) || StorageUtil.GetIntValue(q, "aot_rival_done", 0) == 1
			drop = "stale"
		ElseIf !c.TargetActor() || c.TargetActor().IsDead()
			drop = "boss-dead"
		ElseIf p.IsInInterior() && Unresolved("q=" + q + " spot=E1", asWhy)
			held = True
		ElseIf p.IsInInterior() && InPlace(p.GetCurrentLocation(), c.DungeonLocation())
			drop = "player-inside"
		EndIf
		If held
			If HoldUnresolved("q=" + q + " spot=E1", asWhy)
				_entryHeld = True
			EndIf
		ElseIf drop != ""
			StorageUtil.FormListRemoveAt(None, "aot_rival_e1", i)
			If c && Current(q)
				StorageUtil.SetIntValue(q, "aot_rival_done", 1)
			EndIf
			AoT_Core.Log("[AoT] Rivals: skip q=" + q + " spot=E1 why=" + drop + " at=" + asWhy)
		ElseIf Spawn(c, 2, asWhy)
			StorageUtil.FormListRemoveAt(None, "aot_rival_e1", i)
		EndIf
		i -= 1
	EndWhile
EndFunction

Bool Function Spawn(AoT_Contract akC, Int aiSpot, String asWhy)
	{The group at the marker of the contract's place. True when placed, or when the contract gave up for good.}
	Quest q = akC as Quest
	String tag = "E3"
	If aiSpot == 2
		tag = "E1"
	EndIf
	ObjectReference m = StorageUtil.GetFormValue(q, "aot_rival_marker", None) as ObjectReference
	If !m
		m = MarkerOf(akC.DungeonLocation())
	EndIf
	If !m
		StorageUtil.SetIntValue(q, "aot_rival_done", 1)
		AoT_Core.Log("[AoT] Rivals: skip q=" + q + " spot=" + tag + " why=no-marker")
		Return True
	EndIf
	If m.Is3DLoaded()
		AoT_Core.Log("[AoT] Rivals: wait q=" + q + " spot=" + tag + " why=loaded at=" + asWhy)
		If aiSpot == 1
			StorageUtil.SetIntValue(q, "aot_rival_done", 1)
			Return True
		EndIf
		Return False
	EndIf
	If _nFoes > 0 || _releasing
		AoT_Core.Log("[AoT] Rivals: wait q=" + q + " spot=" + tag + " why=busy group=" + _contract)
		If aiSpot == 1
			StorageUtil.SetIntValue(q, "aot_rival_done", 1)
			Return True
		EndIf
		Return False
	EndIf
	Int n = AoT_Guilds.GuildCount()
	Int[] g = AoT_Guilds._Read("aot_gld", n, AoT_Guilds._Pack(0, 1, 0))
	Int guild = PickGuild(g)
	; the claim: one group per contract, before any actor is placed
	StorageUtil.SetIntValue(q, "aot_rival_done", 1)
	If guild < 0
		AoT_Core.Log("[AoT] Rivals: skip q=" + q + " spot=" + tag + " why=no-guild")
		Return True
	EndIf
	Int[] pos = AoT_Guilds._Positions(g)
	Int gtier = 0
	String gname = AoT_Guilds.GuildName(guild)
	If guild == 0
		; D967: the Unregistered come with the tier of the case, never with a name of the ranking
		gtier = AoT_Guilds.UnregTier()
		gname = AoT_Core.T("$AoT_Rank_Unregistered", "Unregistered")
	Else
		gtier = TierOfPosition(pos[guild])
	EndIf
	Int size = Utility.RandomInt(AoT_Guilds.DataInt("aot_rival_size_min", 2), AoT_Guilds.DataInt("aot_rival_size_max", 4))
	If size > 4
		size = 4
	EndIf
	Int named = -1
	If guild > 0 && Utility.RandomInt(0, 99) < AoT_Guilds.DataInt("aot_rival_named_pct", 50)
		named = PickName(guild)
	EndIf
	_foes = new ObjectReference[4]
	_tiers = new Int[4]
	_nFoes = 0
	String line = ""
	If named >= 0
		Int nt = TierOfName(named)
		Actor a = m.PlaceAtMe(NamedBase(named), 1, False, False) as Actor
		If a
			If nt != AoT_Guilds._NameRank(named)
				a.SetOutfit(TierOutfit(nt))
			EndIf
			_foes[0] = a
			_tiers[0] = nt
			_nFoes = 1
			line += " " + a + ":named:" + nt
		EndIf
	EndIf
	String member = AoT_Core.T1("$AoT_Rival_Member{}", "{} adventurer", gname)
	Int per = AoT_Guilds.DataInt("aot_rival_per_tier", 4)
	Int face = Utility.RandomInt(0, per - 1)
	While _nFoes < size
		Actor x = m.PlaceAtMe(GenericBase(gtier, face), 1, False, False) as Actor
		If x
			x.SetDisplayName(member)
			_foes[_nFoes] = x
			_tiers[_nFoes] = gtier
			line += " " + x + ":" + gtier
		EndIf
		face = (face + 1) % per
		_nFoes += 1
	EndWhile
	; Fase 22 etapa 11 (D1283): every member placed for the guild takes the bonus of its place
	Int gb = 0
	Int k = 0
	While k < _nFoes
		gb = AoT_GuildPerks.ApplyForGuild(_foes[k] as Actor, guild)
		k += 1
	EndWhile
	String allies = PlaceAllies(m, per)
	_contract = q
	_place = akC.DungeonLocation()
	_marker = m
	_guild = guild
	_named = named
	_spot = aiSpot
	_relDone = False
	Actor p = Game.GetPlayer()
	_met = InPlace(p.GetCurrentLocation(), _place)
	PO3_Events_Form.RegisterForActorKilled(self)
	String who = "none"
	If named >= 0
		who = named + ":" + JsonUtil.StringListGet(AoT_Guilds.DataPath(), "aot_rkn_name", named)
	EndIf
	AoT_Core.Log("[AoT] Rivals: spawn spot=" + tag + " q=" + q + " place=" + _place + " marker=" + m + " loaded=" + m.Is3DLoaded() + " guild=" + guild + ":" + AoT_Guilds.GuildName(guild) + " pos=" + pos[guild] + " tier=" + gtier + " named=" + who + " members=" + _nFoes + " bonus=" + gb + " allies=" + _nAllies + " case=" + AoT_Guilds.UnregCase() + " ambush=" + AoT_Guilds.UnregAmbushPct() + " refs=[" + line + " ] at=" + asWhy)
	If allies != ""
		AoT_Core.Log("[AoT] Rivals: allies " + allies)
	EndIf
	Return True
EndFunction

String Function PlaceAllies(ObjectReference akMarker, Int aiPer)
	{D1288 to D1291: with the player in a guild (own or joined), a draw puts allies of that guild at the same marker. The
	chance and the number go by the guild's place (AoT_GuildPerks.AllyChance, AllyCount). They are the generic rival
	bases of the tier of that place, moved on the placed actor from AoT_RivalFaction to AoT_GuildAllyFaction, named
	"<guild> adventurer", with the bonus of the guild; friendly hits are ignored. Their death counts for nothing. Returns
	the log text, "" when no draw ran.}
	_allies = new ObjectReference[2]
	_nAllies = 0
	Int gi = AoT_PlayerGuild.Idx()
	If gi < 0
		Return ""
	EndIf
	Int pos = AoT_GuildPerks.BoardPosition(gi)
	Int pct = AoT_GuildPerks.AllyChance(pos)
	Int roll = Utility.RandomInt(0, 99)
	String head = "guild=" + gi + ":" + AoT_PlayerGuild.GuildName() + " pos=" + pos + " pct=" + pct + " roll=" + roll
	Faction af = AoT_GuildPerks.AllyFaction()
	Faction rf = AoT_GuildPerks.RivalFaction()
	If roll >= pct || !af
		Return head + " hit=0 faction=" + (af != None)
	EndIf
	Int want = AoT_GuildPerks.AllyCount(pos)
	If want > 2
		want = 2
	EndIf
	Int tier = TierOfPosition(pos)
	String name = AoT_Core.T1("$AoT_Rival_Member{}", "{} adventurer", AoT_PlayerGuild.GuildName())
	Int face = Utility.RandomInt(0, aiPer - 1)
	String refs = ""
	Int gb = 0
	While _nAllies < want
		Actor x = akMarker.PlaceAtMe(GenericBase(tier, face), 1, False, False) as Actor
		If x
			If rf
				x.RemoveFromFaction(rf)
			EndIf
			x.SetFactionRank(af, 0)
			x.IgnoreFriendlyHits(True)
			x.SetDisplayName(name)
			gb = AoT_GuildPerks.ApplyForGuild(x, gi)
			_allies[_nAllies] = x
			refs += " " + x + ":" + tier + ":rival=" + x.IsInFaction(rf) + ":ally=" + x.IsInFaction(af)
		EndIf
		face = (face + 1) % aiPer
		_nAllies += 1
	EndWhile
	Return head + " hit=1 want=" + want + " tier=" + tier + " bonus=" + gb + " refs=[" + refs + " ]"
EndFunction

Int Function PickGuild(Int[] akGuilds) Global
	{D968: the guild of a group at the door, once the draw (ChanceFor, with the slider) gave one. With the share of the case
	(AoT_Guilds.UnregAmbushPct, 0 for allies and neutrals) the Unregistered (index 0, who never leave the board);
	otherwise a live NPC guild at random, as before. -1 when there is none.}
	Int pct = AoT_Guilds.UnregAmbushPct()
	If pct > 0 && akGuilds.Length > 0 && AoT_Guilds._State(akGuilds[0]) == 1 && Utility.RandomInt(0, 99) < pct
		Return 0
	EndIf
	; Fase 22 etapa 10 (D1271): never the guild the player joined
	Int r = AoT_Guilds._RandomLiveExcept(akGuilds, AoT_PlayerGuild.JoinedIdx())
	If r <= 0
		Return -1
	EndIf
	Return r
EndFunction

Int Function PickName(Int aiGuild)
	{D583: a name on the board of the same guild or of none, at random; -1 when there is none.}
	Int[] r = AoT_Guilds._Read("aot_rkn", AoT_Guilds.NameCount(), 0)
	Int m = 0
	Int i = 0
	While i < r.Length
		If r[i] % 8 == 1 && NameFits(i, aiGuild)
			m += 1
		EndIf
		i += 1
	EndWhile
	If m == 0
		Return -1
	EndIf
	Int k = Utility.RandomInt(0, m - 1)
	i = 0
	While i < r.Length
		If r[i] % 8 == 1 && NameFits(i, aiGuild)
			If k == 0
				Return i
			EndIf
			k -= 1
		EndIf
		i += 1
	EndWhile
	Return -1
EndFunction

Bool Function NameFits(Int aiName, Int aiGuild)
	Int gi = AoT_Guilds.DataAt("aot_rkn_guild", aiName, 0)
	Return gi == 0 || gi == aiGuild
EndFunction

; ---------------------------------------------------------------------------------------------------- deaths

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
	{D585: the first member the player (or a teammate) kills turns the guild of the group rival; the named one dead leaves
	the board for good. No bounty (the faction tracks no crime), no point, no rank: nothing else is called.}
	If _nFoes == 0 || _releasing || !IsFoe(akVictim)
		Return
	EndIf
	Actor p = Game.GetPlayer()
	Bool byPlayer = akKiller && (akKiller == p || akKiller.IsPlayerTeammate())
	Int rel0 = AoT_Guilds.Relation(_guild)
	Bool turn = False
	; D966: an Unregistered member killed leaves their relation to the case of the end of the main quest
	If byPlayer && !_relDone && _guild > 0
		_relDone = True
		turn = True
	EndIf
	If turn
		AoT_Guilds.SetRelation(_guild, 3, "rival")
	EndIf
	Bool isNamed = _named >= 0 && akVictim.GetActorBase() == NamedBase(_named)
	If isNamed
		AoT_Guilds.NameDied(_named, "rival")
	EndIf
	AoT_Core.Log("[AoT] Rivals: killed victim=" + akVictim + " killer=" + akKiller + " byPlayer=" + byPlayer + " named=" + isNamed + " guild=" + _guild + " rel=" + rel0 + "->" + AoT_Guilds.Relation(_guild) + " alive=" + AliveCount())
EndEvent

Int Function AliveCount()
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

; ---------------------------------------------------------------------------------------------------- release

Function PlayerMoved(Location akNewLoc)
	{Called by the player alias. The player in the place has met the group; once met (or with the contract over), the
	player out of the place with no member loaded lets the group go. Then the entrances waiting are checked.}
	_afterLoad = False
	_unresolvedLeft = 0
	If _nFoes > 0
		If InPlace(akNewLoc, _place)
			_met = True
		EndIf
	EndIf
	CheckGroup("moved")
	CheckEntrances("moved")
	CheckExits("moved")
EndFunction

Function CheckGroup(String asWhy)
	{D793: a met group (or one of a contract over) goes once the player is out of the place and no member is loaded, or
	no loaded member can be seen (Apart; Release takes the near order then). Seen: checked again in RetestSeconds, until
	it goes or the player is back in the place. Also on a load (NewLoad). D797: after a load, a location not read yet
	(None) holds the group, checked again UnresolvedTries times, then left to the next location change.}
	If _nFoes == 0 || _releasing
		Return
	EndIf
	Bool over = !Current(_contract)
	Actor p = Game.GetPlayer()
	Bool unresolved = Unresolved("group=" + _contract, asWhy)
	Location loc = p.GetCurrentLocation()
	If !(_met || over) || InPlace(loc, _place)
		_retest = False
		Return
	EndIf
	If unresolved
		; D797: not read yet after a load; checked again a few times, then the next location change decides
		_retest = HoldUnresolved("group=" + _contract, asWhy)
		Return
	EndIf
	If !AnyLoaded()
		Release("player-left:" + asWhy + ":unloaded")
	ElseIf Apart(p)
		Release("player-left:" + asWhy + ":apart")
	Else
		If !_retest
			AoT_Core.Log("[AoT] Rivals: hold group=" + _contract + " why=seen at=" + asWhy + " pcell=" + p.GetParentCell() + " pws=" + p.GetWorldSpace())
		EndIf
		_retest = True
		Wake(RetestSeconds)
	EndIf
EndFunction

Bool Function Apart(Actor akPlayer)
	{D793: True when no loaded member can be seen by the player.}
	Int i = 0
	While i < _nFoes
		If _foes[i] && _foes[i].Is3DLoaded() && Seen(_foes[i], akPlayer)
			Return False
		EndIf
		i += 1
	EndWhile
	Return True
EndFunction

Bool Function Seen(ObjectReference akRef, Actor akPlayer)
	{The same cell, or both cells exterior in the same worldspace. A cell not read counts as seen (the near order).}
	Cell rc = akRef.GetParentCell()
	Cell pc = akPlayer.GetParentCell()
	If !rc || !pc || rc == pc
		Return True
	EndIf
	If rc.IsInterior() || pc.IsInterior()
		Return False
	EndIf
	Return akRef.GetWorldSpace() == akPlayer.GetWorldSpace()
EndFunction

Function Ended(AoT_Contract akC) Global
	{Called by AoT_Contract.Finish (delivered, failed, abandoned): the keys of the draw leave the quest, and its group, if
	any, leaves too (near or far).}
	AoT_Rivals r = Get()
	Quest q = akC as Quest
	If !q
		Return
	EndIf
	StorageUtil.FormListRemove(None, "aot_rival_e1", q, True)
	StorageUtil.FormListRemove(None, "aot_rival_e3", q, True)
	StorageUtil.FormListRemove(None, "aot_rival_pending", q, True)
	StorageUtil.UnsetIntValue(q, "aot_rival_cid")
	StorageUtil.UnsetIntValue(q, "aot_rival_spot")
	StorageUtil.UnsetIntValue(q, "aot_rival_final")
	StorageUtil.UnsetIntValue(q, "aot_rival_done")
	StorageUtil.UnsetIntValue(q, "aot_rival_forced")
	StorageUtil.UnsetFormValue(q, "aot_rival_marker")
	If r && r.GroupContract() == q
		r.Release("contract-end")
	EndIf
EndFunction

Bool Function AnyLoaded()
	Int i = 0
	While i < _nFoes
		If _foes[i] && _foes[i].Is3DLoaded()
			Return True
		EndIf
		i += 1
	EndWhile
	; D1291: the allies are let go with the group, by the same order
	i = 0
	While i < _nAllies
		If _allies[i] && _allies[i].Is3DLoaded()
			Return True
		EndIf
		i += 1
	EndWhile
	Return False
EndFunction

Function Release(String asWhy)
	{D586 (f19-sg1): far away, the living are disabled and every member deleted; with a member loaded, the living stop
	combat and are disabled, one frame passes, and then every member is deleted. Bodies are never disabled.}
	If _releasing || _nFoes == 0
		Return
	EndIf
	_releasing = True
	PO3_Events_Form.UnregisterForActorKilled(self)
	Bool near = AnyLoaded()
	Int bodies = 0
	Int i = 0
	While i < _nFoes
		Actor a = _foes[i] as Actor
		If a && !a.IsDead()
			If near
				a.StopCombat()
			EndIf
			a.Disable()
		EndIf
		i += 1
	EndWhile
	; D1291: the living allies, in the same step
	i = 0
	While i < _nAllies
		Actor b = _allies[i] as Actor
		If b && !b.IsDead()
			If near
				b.StopCombat()
			EndIf
			b.Disable()
		EndIf
		i += 1
	EndWhile
	If near
		Utility.Wait(0.05)
	EndIf
	i = 0
	While i < _nFoes
		ObjectReference r = _foes[i]
		If r
			If (r as Actor) && (r as Actor).IsDead()
				bodies += 1
			EndIf
			r.Delete()
		EndIf
		i += 1
	EndWhile
	Int allyBodies = 0
	i = 0
	While i < _nAllies
		ObjectReference ar = _allies[i]
		If ar
			If (ar as Actor) && (ar as Actor).IsDead()
				allyBodies += 1
			EndIf
			ar.Delete()
		EndIf
		i += 1
	EndWhile
	AoT_Core.Log("[AoT] Rivals: release n=" + _nFoes + " allies=" + _nAllies + " allyBodies=" + allyBodies + " near=" + near + " bodies=" + bodies + " contract=" + _contract + " why=" + asWhy)
	_foes = new ObjectReference[1]
	_tiers = new Int[1]
	_nFoes = 0
	_allies = new ObjectReference[1]
	_nAllies = 0
	_contract = None
	_place = None
	_marker = None
	_guild = 0
	_named = -1
	_spot = 0
	_met = False
	_relDone = False
	_retest = False
	; D845: the after-load wait belongs to the player, not to the group (an E1 or E3 may still hold on it)
	_releasing = False
EndFunction

; ---------------------------------------------------------------------------------------------------- read by tests

Int Function GroupCount()
	Return _nFoes
EndFunction

ObjectReference Function GroupAt(Int aiIndex)
	If aiIndex < 0 || aiIndex >= _nFoes
		Return None
	EndIf
	Return _foes[aiIndex]
EndFunction

Int Function GroupTierAt(Int aiIndex)
	If aiIndex < 0 || aiIndex >= _nFoes
		Return -1
	EndIf
	Return _tiers[aiIndex]
EndFunction

Quest Function GroupContract()
	Return _contract
EndFunction

ObjectReference Function GroupMarker()
	Return _marker
EndFunction

Int Function GroupGuild()
	Return _guild
EndFunction

Int Function GroupNamed()
	Return _named
EndFunction

Int Function GroupSpot()
	Return _spot
EndFunction

Int Function AllyCountPlaced()
	Return _nAllies
EndFunction

ObjectReference Function AllyAt(Int aiIndex)
	If aiIndex < 0 || aiIndex >= _nAllies
		Return None
	EndIf
	Return _allies[aiIndex]
EndFunction
