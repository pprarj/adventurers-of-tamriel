Scriptname AoT_Guilds Hidden
{Fase 19 etapa 9 (D540-D549): the guild board, the individual ranking and the player's ranking points, with no screen.
Names and tables live in Config/AdventurersOfTamriel/guilds.json; the save holds indexes only (D541):
  aot_gld          one entry per guild of the catalogue: state + 8 * relation + 64 * points
                   (state 0 never seen, 1 live, 2 gone; relation 1 neutral)
  aot_gld_day      the game day of the last period boundary (float)
  aot_gld_bottom   1 + the index of the guild last seen at the bottom; aot_gld_bottom_n the periods in a row there
  aot_gld_adv      one entry per hall adventurer, in the order of the FLST of AdventurersOfTamriel_Guilds.esp:
                   1 none, 2 + the guild index
  aot_rkn          one entry per name of the individual ranking: state + 8 * points (0 never seen, 1 on the board,
                   2 retired)
  aot_score        the player's ranking points (never the rank points); aot_score_init 1 or more once started
The count runs at a hall entry (AoT_RequestDispatchAlias.Entered), never on a clock of its own (D207).
Fase 19 etapa 11 (D560-D569): the player's own guild lives in AoT_PlayerGuild (aot_pg_*); its list is read here, at the
two hooks (Tally, OnContractClosed), and _PlayerGuildAdd gives it what the player earns.}

; ---------------------------------------------------------------------------
; Data
; ---------------------------------------------------------------------------

String Function DataPath() Global
	Return "../../../Config/AdventurersOfTamriel/guilds"
EndFunction

Int Function DataInt(String asKey, Int aiDefault) Global
	Return JsonUtil.GetIntValue(DataPath(), asKey, aiDefault)
EndFunction

Int Function DataAt(String asKey, Int aiIndex, Int aiDefault) Global
	If aiIndex < 0 || aiIndex >= JsonUtil.IntListCount(DataPath(), asKey)
		Return aiDefault
	EndIf
	Return JsonUtil.IntListGet(DataPath(), asKey, aiIndex)
EndFunction

Int Function GuildCount() Global
	{Guilds in the catalogue, the Unregistered (index 0) included.}
	Return JsonUtil.StringListCount(DataPath(), "aot_gld_name")
EndFunction

String Function GuildName(Int aiIndex) Global
	Return JsonUtil.StringListGet(DataPath(), "aot_gld_name", aiIndex)
EndFunction

Int Function NameCount() Global
	Return JsonUtil.StringListCount(DataPath(), "aot_rkn_name")
EndFunction

FormList Function Adventurers() Global
	{The 76 hall adventurers (NPC_ bases), append-only. None without the guilds plugin: no affiliation then.}
	If !Game.IsPluginInstalled("AdventurersOfTamriel_Guilds.esp")
		Return None
	EndIf
	Return Game.GetFormFromFile(0x000800, "AdventurersOfTamriel_Guilds.esp") as FormList
EndFunction

Int Function _Pack(Int aiState, Int aiRel, Int aiPoints) Global
	If aiPoints < 0
		aiPoints = 0
	EndIf
	Return aiState + 8 * aiRel + 64 * aiPoints
EndFunction

Int Function _State(Int aiEntry) Global
	Return aiEntry % 8
EndFunction

Int Function _Points(Int aiEntry) Global
	Return aiEntry / 64
EndFunction

Int Function _Period() Global
	Int p = DataInt("aot_gld_period_days", 3)
	If p < 1
		Return 1
	EndIf
	Return p
EndFunction

Bool Function IsSeeded() Global
	Return StorageUtil.IntListCount(None, "aot_gld") > 0
EndFunction

; ---------------------------------------------------------------------------
; Seed (D542)
; ---------------------------------------------------------------------------

Function Seed(Int aiLive = 0) Global
	{The first count of a save: 8 to 12 live guilds drawn (aiLive > 0 forces the number, for the probe), the
	Unregistered live and neutral at index 0, the hall adventurers distributed, 15 names on the individual board.}
	Int n = GuildCount()
	If n < 2
		Debug.Trace("[AoT] Guilds: catalogue missing (" + DataPath() + ".json), not seeded")
		Return
	EndIf
	If !AoT_Core._CanWrite()
		Return
	EndIf
	Int k = aiLive
	If k <= 0
		k = Utility.RandomInt(DataInt("aot_gld_seed_min", 8), DataInt("aot_gld_seed_max", 12))
	EndIf
	If k > n - 1
		k = n - 1
	EndIf
	Int[] g = Utility.CreateIntArray(n, _Pack(0, 1, 0))
	Int pmin = DataInt("aot_gld_seed_pts_min", 40)
	Int pmax = DataInt("aot_gld_seed_pts_max", 160)
	g[0] = _Pack(1, 1, Utility.RandomInt(pmin, pmax))
	Int i = 0
	While i < k
		Int pick = _DrawNever(g)
		g[pick] = _Pack(1, 1, Utility.RandomInt(pmin, pmax))
		i += 1
	EndWhile
	FormList fl = Adventurers()
	Int na = 0
	If fl
		na = fl.GetSize()
	EndIf
	Int[] adv = Utility.CreateIntArray(na, 1)
	Int[] alive = _Alive(fl, na)
	Int minMembers = DataInt("aot_gld_new_min_members", 2)
	i = 1
	While i < n
		If _State(g[i]) == 1
			_Recruit(adv, alive, g, i, minMembers)
		EndIf
		i += 1
	EndWhile
	Int pct = DataInt("aot_gld_adv_join_pct", 60)
	i = 0
	While i < na
		If adv[i] == 1 && alive[i] == 1 && Utility.RandomInt(1, 100) <= pct
			adv[i] = 2 + _RandomLive(g)
		EndIf
		i += 1
	EndWhile
	_Write("aot_gld", g)
	_Write("aot_gld_adv", adv)
	StorageUtil.SetFloatValue(None, "aot_gld_day", Utility.GetCurrentGameTime())
	StorageUtil.UnsetIntValue(None, "aot_gld_bottom")
	StorageUtil.UnsetIntValue(None, "aot_gld_bottom_n")
	_SeedNames()
	Debug.Trace("[AoT] Guilds: seeded live=" + k + " catalogue=" + n + " adventurers=" + na + " day=" + StorageUtil.GetFloatValue(None, "aot_gld_day"))
EndFunction

Function _SeedNames() Global
	Int n = NameCount()
	Int[] r = Utility.CreateIntArray(n, 0)
	Int board = DataInt("aot_rkn_board", 15)
	If board > n
		board = n
	EndIf
	Int i = 0
	While i < board
		_EnterName(r, -1)
		i += 1
	EndWhile
	_Write("aot_rkn", r)
EndFunction

Function _Write(String asKey, Int[] akValues) Global
	StorageUtil.IntListClear(None, asKey)
	If akValues.Length > 0
		StorageUtil.IntListResize(None, asKey, akValues.Length, 0)
		StorageUtil.IntListCopy(None, asKey, akValues)
	EndIf
EndFunction

Int[] Function _Read(String asKey, Int aiLength, Int aiFiller) Global
	{The stored list grown to aiLength with aiFiller (an append-only catalogue that grew since the save).}
	If StorageUtil.IntListCount(None, asKey) < aiLength
		StorageUtil.IntListResize(None, asKey, aiLength, aiFiller)
	EndIf
	Return StorageUtil.IntListToArray(None, asKey)
EndFunction

Int Function _DrawNever(Int[] akGuilds) Global
	{A never-seen guild at random (index 1 up); when the catalogue has none left, a gone one (D543). -1 when none.}
	Int want = 0
	While want <= 2
		If want == 1
			want = 2
		EndIf
		Int m = 0
		Int i = 1
		While i < akGuilds.Length
			If _State(akGuilds[i]) == want
				m += 1
			EndIf
			i += 1
		EndWhile
		If m > 0
			Int r = Utility.RandomInt(0, m - 1)
			i = 1
			While i < akGuilds.Length
				If _State(akGuilds[i]) == want
					If r == 0
						Return i
					EndIf
					r -= 1
				EndIf
				i += 1
			EndWhile
		EndIf
		want += 1
	EndWhile
	Return -1
EndFunction

Int Function _RandomLive(Int[] akGuilds) Global
	{A live NPC guild at random (never the Unregistered); 0 when none.}
	Int m = 0
	Int i = 1
	While i < akGuilds.Length
		If _State(akGuilds[i]) == 1
			m += 1
		EndIf
		i += 1
	EndWhile
	If m == 0
		Return 0
	EndIf
	Int r = Utility.RandomInt(0, m - 1)
	i = 1
	While i < akGuilds.Length
		If _State(akGuilds[i]) == 1
			If r == 0
				Return i
			EndIf
			r -= 1
		EndIf
		i += 1
	EndWhile
	Return 0
EndFunction

Int Function _RandomLiveExcept(Int[] akGuilds, Int aiNot) Global
	{Fase 22 etapa 10 (D1271): a live NPC guild at random other than aiNot (the guild the player joined); 0 when none.}
	Int m = 0
	Int i = 1
	While i < akGuilds.Length
		If _State(akGuilds[i]) == 1 && i != aiNot
			m += 1
		EndIf
		i += 1
	EndWhile
	If m == 0
		Return 0
	EndIf
	Int r = Utility.RandomInt(0, m - 1)
	i = 1
	While i < akGuilds.Length
		If _State(akGuilds[i]) == 1 && i != aiNot
			If r == 0
				Return i
			EndIf
			r -= 1
		EndIf
		i += 1
	EndWhile
	Return 0
EndFunction

; ---------------------------------------------------------------------------
; One guild of the catalogue, for the player's affiliation (Fase 22 etapa 10, D1261, D1266, D1267)
; ---------------------------------------------------------------------------

Int Function GuildState(Int aiGuild) Global
	{0 never seen, 1 live, 2 gone; 0 for a bad index or a save never seeded.}
	If aiGuild < 0 || aiGuild >= StorageUtil.IntListCount(None, "aot_gld")
		Return 0
	EndIf
	Return _State(StorageUtil.IntListGet(None, "aot_gld", aiGuild))
EndFunction

Int Function GuildPoints(Int aiGuild) Global
	If aiGuild < 0 || aiGuild >= StorageUtil.IntListCount(None, "aot_gld")
		Return 0
	EndIf
	Return _Points(StorageUtil.IntListGet(None, "aot_gld", aiGuild))
EndFunction

Int Function GuildPosition(Int aiGuild) Global
	{The 1-based place of a live guild on the board (the Unregistered counted, as the board shows them); 0 otherwise.}
	Int[] g = _Read("aot_gld", GuildCount(), _Pack(0, 1, 0))
	If aiGuild < 0 || aiGuild >= g.Length
		Return 0
	EndIf
	Int[] pos = _Positions(g)
	Return pos[aiGuild]
EndFunction

Int Function GuildMembers(Int aiGuild) Global
	{The living hall adventurers of the guild (the player not counted).}
	FormList fl = Adventurers()
	Int na = 0
	If fl
		na = fl.GetSize()
	EndIf
	If na == 0
		Return 0
	EndIf
	Return _LiveMembers(_Read("aot_gld_adv", na, 1), _Alive(fl, na), aiGuild)
EndFunction

Int Function AddGuildPoints(Int aiGuild, Int aiDelta) Global
	{D1267: what the player earns or loses goes to the guild joined, floor 0. Returns the guild's points.}
	If aiGuild <= 0 || aiDelta == 0 || !AoT_Core._CanWrite()
		Return GuildPoints(aiGuild)
	EndIf
	Int[] g = _Read("aot_gld", GuildCount(), _Pack(0, 1, 0))
	If aiGuild >= g.Length
		Return 0
	EndIf
	Int old = _Points(g[aiGuild])
	Int pts = old + aiDelta
	If pts < 0
		pts = 0
	EndIf
	g[aiGuild] = _Pack(_State(g[aiGuild]), (g[aiGuild] / 8) % 8, pts)
	_Write("aot_gld", g)
	Int[] pos = _Positions(g)
	Debug.Trace("[AoT] Guilds: joined add idx=" + aiGuild + " name=" + GuildName(aiGuild) + " delta=" + aiDelta + " pts=" + old + "->" + pts + " position=" + pos[aiGuild])
	Return pts
EndFunction

Int[] Function _Alive(FormList akList, Int aiCount) Global
	{1 for an adventurer whose base never died (GetDeadCount, D545), 0 otherwise.}
	Int[] a = Utility.CreateIntArray(aiCount, 0)
	Int i = 0
	While i < aiCount
		ActorBase b = akList.GetAt(i) as ActorBase
		If b && b.GetDeadCount() == 0
			a[i] = 1
		EndIf
		i += 1
	EndWhile
	Return a
EndFunction

Int Function _LiveMembers(Int[] akAdv, Int[] akAlive, Int aiGuild) Global
	Int c = 0
	Int i = 0
	While i < akAdv.Length
		If akAdv[i] == 2 + aiGuild && akAlive[i] == 1
			c += 1
		EndIf
		i += 1
	EndWhile
	Return c
EndFunction

Int Function _Recruit(Int[] akAdv, Int[] akAlive, Int[] akGuilds, Int aiGuild, Int aiWant) Global
	{Brings aiGuild up to aiWant living members (D544): unaffiliated living adventurers first, then one at a time from
	the largest guild while it keeps more than aiWant. Returns the living members it ends with.}
	Int have = _LiveMembers(akAdv, akAlive, aiGuild)
	While have < aiWant
		Int m = 0
		Int i = 0
		While i < akAdv.Length
			If akAdv[i] == 1 && akAlive[i] == 1
				m += 1
			EndIf
			i += 1
		EndWhile
		Int take = -1
		If m > 0
			Int r = Utility.RandomInt(0, m - 1)
			i = 0
			While i < akAdv.Length && take < 0
				If akAdv[i] == 1 && akAlive[i] == 1
					If r == 0
						take = i
					EndIf
					r -= 1
				EndIf
				i += 1
			EndWhile
		Else
			Int big = -1
			Int bigN = aiWant
			Int g = 1
			While g < akGuilds.Length
				If g != aiGuild && _State(akGuilds[g]) == 1
					Int c = _LiveMembers(akAdv, akAlive, g)
					If c > bigN
						big = g
						bigN = c
					EndIf
				EndIf
				g += 1
			EndWhile
			If big < 0
				Return have
			EndIf
			i = 0
			While i < akAdv.Length && take < 0
				If akAdv[i] == 2 + big && akAlive[i] == 1
					take = i
				EndIf
				i += 1
			EndWhile
		EndIf
		If take < 0
			Return have
		EndIf
		akAdv[take] = 2 + aiGuild
		have += 1
	EndWhile
	Return have
EndFunction

; ---------------------------------------------------------------------------
; The count (D543)
; ---------------------------------------------------------------------------

Function Tally(String asWhy) Global
	{At a hall entry: seeds a save that never was, then runs every period of aot_gld_period_days days elapsed since the
	last boundary, all at once. One line per count that ran a period.}
	; Fase 19 etapa 11 (D564): the player's guild reads its list at the same hook
	AoT_PlayerGuild.Check(asWhy)
	If !IsSeeded()
		Seed(0)
		InitScore()
		ReadEnding(asWhy)
		Return
	EndIf
	InitScore()
	; Fase 19 etapa M12 (D964): the Unregistered read the end of the main quest at the same hook
	ReadEnding(asWhy)
	; Fase 19 etapa 13 (D585): a name dead at the hands of the player leaves a seat; another enters at the next count
	_RefillNames(asWhy)
	Float now = Utility.GetCurrentGameTime()
	Float last = StorageUtil.GetFloatValue(None, "aot_gld_day", now)
	Int period = _Period()
	Int periods = Math.Floor((now - last) / period)
	If periods <= 0
		; Fase 22 etapa 11 (D1284, D1286): the month of the allowance and the bonus by place are read at every count
		AoT_GuildPerks.Allowance(asWhy)
		AoT_GuildPerks.SyncPlayer("tally")
		Return
	EndIf
	If !AoT_Core._CanWrite()
		Return
	EndIf
	Float t0 = Utility.GetCurrentRealTime()
	StorageUtil.SetFloatValue(None, "aot_gld_day", last + (periods * period) as Float)
	Int run = periods
	Int cap = DataInt("aot_gld_max_periods", 120)
	If run > cap
		run = cap
	EndIf
	Int n = GuildCount()
	Int[] g = _Read("aot_gld", n, _Pack(0, 1, 0))
	FormList fl = Adventurers()
	Int na = 0
	If fl
		na = fl.GetSize()
	EndIf
	Int[] adv = _Read("aot_gld_adv", na, 1)
	Int[] alive = _Alive(fl, na)
	Int[] before = _Positions(g)
	; Fase 22 etapa 10 (D1270): the guild the player joined never leaves the board through this count
	Int joined = AoT_PlayerGuild.JoinedIdx()
	String spared = ""
	String gone = ""
	Int i = 0
	String surged = ""
	; D545: a guild with no living member left goes now (only while some adventurer still lives)
	If na > 0 && _CountOnes(alive) > 0
		i = 1
		While i < n
			If _State(g[i]) == 1 && _LiveMembers(adv, alive, i) == 0
				If i == joined
					spared = _Join(spared, GuildName(i) + "(reason=members)")
				Else
					gone = _Join(gone, GuildName(i) + "(reason=members)")
					surged = _Join(surged, _Replace(g, adv, alive, i))
				EndIf
			EndIf
			i += 1
		EndWhile
	EndIf
	Int bottomRun = DataInt("aot_gld_bottom_days", 30) / period
	If bottomRun < 1
		bottomRun = 1
	EndIf
	Int smin = DataInt("aot_gld_step_min", 3)
	Int smax = DataInt("aot_gld_step_max", 12)
	Int lmin = DataInt("aot_gld_step_last_min", 0)
	Int lmax = DataInt("aot_gld_step_last_max", 2)
	Bool member = AoT_Core.IsMember()
	Int[] r = _Read("aot_rkn", NameCount(), 0)
	String retired = ""
	Int p = 0
	While p < run
		Int low = _Bottom(g)
		i = 0
		While i < n
			If _State(g[i]) == 1
				Int step = Utility.RandomInt(smin, smax)
				If i == low
					step = Utility.RandomInt(lmin, lmax)
				EndIf
				g[i] = g[i] + 64 * step
			EndIf
			i += 1
		EndWhile
		low = _Bottom(g)
		If low > 0
			If StorageUtil.GetIntValue(None, "aot_gld_bottom", 0) == low + 1
				StorageUtil.AdjustIntValue(None, "aot_gld_bottom_n", 1)
			Else
				StorageUtil.SetIntValue(None, "aot_gld_bottom", low + 1)
				StorageUtil.SetIntValue(None, "aot_gld_bottom_n", 1)
			EndIf
			If StorageUtil.GetIntValue(None, "aot_gld_bottom_n", 0) >= bottomRun
				If low == joined
					spared = _Join(spared, GuildName(low) + "(reason=bottom)")
				Else
					gone = _Join(gone, GuildName(low) + "(reason=bottom)")
					surged = _Join(surged, _Replace(g, adv, alive, low))
				EndIf
				StorageUtil.UnsetIntValue(None, "aot_gld_bottom")
				StorageUtil.UnsetIntValue(None, "aot_gld_bottom_n")
			EndIf
		EndIf
		If member
			retired = _Join(retired, _NamesPeriod(r))
		EndIf
		p += 1
	EndWhile
	_Write("aot_gld", g)
	_Write("aot_gld_adv", adv)
	_Write("aot_rkn", r)
	Int[] after = _Positions(g)
	String rose = ""
	i = 0
	While i < n
		If before[i] > 0 && after[i] > 0 && after[i] < before[i]
			rose = _Join(rose, GuildName(i) + "(" + before[i] + "->" + after[i] + ")")
		EndIf
		i += 1
	EndWhile
	Int ms = ((Utility.GetCurrentRealTime() - t0) * 1000.0) as Int
	Debug.Trace("[AoT] Guilds: tally why=" + asWhy + " days=" + (now - last) + " periods=" + periods + " ran=" + run + " live=" + _CountLive(g) + " members=" + member + " rose=[" + rose + "] gone=[" + gone + "] new=[" + surged + "] retired=[" + retired + "] joined=" + joined + " spared=[" + spared + "] ms=" + ms)
	; Fase 22 etapa 10: a joined guild off the board by another path takes the player out (D1270); then the invitation,
	; one draw per period that ran (D1263, D1264)
	AoT_PlayerGuild.GuildGone(g)
	AoT_PlayerGuild.ExpireInvite("tally")
	AoT_PlayerGuild.InviteDraw(g, run, asWhy)
	; Fase 22 etapa 11 (D1284, D1286): the allowance by the place this count left, then the bonus of that place
	AoT_GuildPerks.Allowance(asWhy)
	AoT_GuildPerks.SyncPlayer("tally")
EndFunction

String Function _Replace(Int[] akGuilds, Int[] akAdv, Int[] akAlive, Int aiGone) Global
	{aiGone vanishes (state 2, its points kept); a never-seen guild surges at the median of the live NPC guilds and takes
	the living members aiGone had, then the unaffiliated, then one from the largest guild (D544). The dead members of
	aiGone are left with none. Returns the new guild's name.}
	akGuilds[aiGone] = _Pack(2, 1, _Points(akGuilds[aiGone]))
	Int fresh = _DrawNever(akGuilds)
	Int pts = _Median(akGuilds)
	If fresh > 0
		akGuilds[fresh] = _Pack(1, 1, pts)
	EndIf
	Int i = 0
	While i < akAdv.Length
		If akAdv[i] == 2 + aiGone
			If fresh > 0 && akAlive[i] == 1
				akAdv[i] = 2 + fresh
			Else
				akAdv[i] = 1
			EndIf
		EndIf
		i += 1
	EndWhile
	If fresh <= 0
		Return ""
	EndIf
	If akAdv.Length > 0
		_Recruit(akAdv, akAlive, akGuilds, fresh, DataInt("aot_gld_new_min_members", 2))
	EndIf
	Return GuildName(fresh)
EndFunction

Int Function _Bottom(Int[] akGuilds) Global
	{The live NPC guild with the lowest points * 64 + index (the display order, D543); 0 when none.}
	Int best = 0
	Int bestKey = 0
	Int i = 1
	While i < akGuilds.Length
		If _State(akGuilds[i]) == 1
			Int order = _Points(akGuilds[i]) * 64 + i
			If best == 0 || order < bestKey
				best = i
				bestKey = order
			EndIf
		EndIf
		i += 1
	EndWhile
	Return best
EndFunction

Int Function _Median(Int[] akGuilds) Global
	Int[] keys = _LiveKeys(akGuilds, False)
	If keys.Length == 0
		Return DataInt("aot_gld_seed_pts_min", 40)
	EndIf
	Return keys[keys.Length / 2] / 64
EndFunction

Int[] Function _LiveKeys(Int[] akGuilds, Bool abWithUnregistered) Global
	{points * 64 + index of every live guild, sorted from the top (PapyrusUtil.SortIntArray, D543).}
	Int m = 0
	Int i = 0
	While i < akGuilds.Length
		If _State(akGuilds[i]) == 1 && (i > 0 || abWithUnregistered)
			m += 1
		EndIf
		i += 1
	EndWhile
	Int[] keys = Utility.CreateIntArray(m, 0)
	m = 0
	i = 0
	While i < akGuilds.Length
		If _State(akGuilds[i]) == 1 && (i > 0 || abWithUnregistered)
			keys[m] = _Points(akGuilds[i]) * 64 + i
			m += 1
		EndIf
		i += 1
	EndWhile
	PapyrusUtil.SortIntArray(keys, True)
	Return keys
EndFunction

Int[] Function _Positions(Int[] akGuilds) Global
	{1-based position of every live guild on the board (the Unregistered included), 0 for the others.}
	Int[] keys = _LiveKeys(akGuilds, True)
	Int[] pos = Utility.CreateIntArray(akGuilds.Length, 0)
	Int i = 0
	While i < keys.Length
		pos[keys[i] % 64] = i + 1
		i += 1
	EndWhile
	Return pos
EndFunction

Int Function _CountLive(Int[] akGuilds) Global
	Int c = 0
	Int i = 1
	While i < akGuilds.Length
		If _State(akGuilds[i]) == 1
			c += 1
		EndIf
		i += 1
	EndWhile
	Return c
EndFunction

Int Function _CountOnes(Int[] akValues) Global
	Int c = 0
	Int i = 0
	While i < akValues.Length
		If akValues[i] == 1
			c += 1
		EndIf
		i += 1
	EndWhile
	Return c
EndFunction

String Function _Join(String asLeft, String asRight) Global
	If asRight == ""
		Return asLeft
	ElseIf asLeft == ""
		Return asRight
	EndIf
	Return asLeft + ", " + asRight
EndFunction

; ---------------------------------------------------------------------------------------------------- Fase 19 etapa M12
; The Unregistered read the end of the main quest (D964 to D975). The case is 2 * aot_mq_ending + aot_mq_asvild (0 no
; main quest, 2 Break, 4 Exchange, 6 Keep; one more with Asvild dead); the table of the case (relation, tier of their
; group at the door, leader, second, share of the rival groups) is data, the aot_gld_mq_* lists of guilds.json. The save
; holds the case last applied (aot_gld_case) and the relation field of index 0; the rest is read from the table.

Int Function EndingCase() Global
	{D965: the case of the keys of the main quest. An ending out of 1 to 3 is no main quest (0); Asvild is dead only with
	aot_mq_asvild at 1.}
	Int e = StorageUtil.GetIntValue(None, "aot_mq_ending", 0)
	If e < 0 || e > 3
		e = 0
	EndIf
	Int a = 0
	If StorageUtil.GetIntValue(None, "aot_mq_asvild", 0) == 1
		a = 1
	EndIf
	Return e * 2 + a
EndFunction

Int Function UnregCase() Global
	{The case the save holds (aot_gld_case): the one ReadEnding applied last; 0 (no main quest, Asvild alive) when never
	written.}
	Return StorageUtil.GetIntValue(None, "aot_gld_case", 0)
EndFunction

Int Function UnregTier() Global
	{D967: the tier of the members of an Unregistered group at the door (3 C for medium strength, 4 B for high).}
	Return DataAt("aot_gld_mq_tier", UnregCase(), 3)
EndFunction

Int Function UnregAmbushPct() Global
	{D968: the percent of the rival groups at the door that are the Unregistered; 0 for allies and neutrals.}
	Return DataAt("aot_gld_mq_ambush", UnregCase(), 0)
EndFunction

String Function LeaderName() Global
	{D969: the leader of the Unregistered in the case the save holds, from the names of aot_gld_leader.}
	Return JsonUtil.StringListGet(DataPath(), "aot_gld_leader", DataAt("aot_gld_mq_leader", UnregCase(), 0))
EndFunction

String Function SecondName() Global
	{D969: the second of the Unregistered (Asvild under Oddvar in the Exchange), "" when none.}
	Int i = DataAt("aot_gld_mq_second", UnregCase(), -1)
	If i < 0
		Return ""
	EndIf
	Return JsonUtil.StringListGet(DataPath(), "aot_gld_leader", i)
EndFunction

Function ReadEnding(String asWhy) Global
	{D964: the one reading of the end of the main quest, at a hall entry and the board (Tally) and when AoT_MQ50 writes the
	end. Writes only when the case of the keys differs from the case the save holds: a save without the keys (case 0,
	never written) is not written at all, and its Unregistered stay as they were (neutral, Asvild, no ambush). The
	relation goes to index 0 through this path only; SetRelation still refuses it (D966).}
	If !IsSeeded()
		Return
	EndIf
	Int c = EndingCase()
	Int old = UnregCase()
	If c == old
		Return
	EndIf
	If !AoT_Core._CanWrite()
		Return
	EndIf
	Int rel = DataAt("aot_gld_mq_rel", c, 1)
	Int[] g = _Read("aot_gld", GuildCount(), _Pack(0, 1, 0))
	Int rel0 = (g[0] / 8) % 8
	g[0] = _Pack(_State(g[0]), rel, _Points(g[0]))
	_Write("aot_gld", g)
	StorageUtil.SetIntValue(None, "aot_gld_case", c)
	AoT_Core.Log("[AoT] Guilds: unregistered case=" + old + "->" + c + " ending=" + StorageUtil.GetIntValue(None, "aot_mq_ending", 0) + " asvild=" + StorageUtil.GetIntValue(None, "aot_mq_asvild", 0) + " rel=" + rel0 + "->" + Relation(0) + " tier=" + UnregTier() + " leader=" + LeaderName() + " second=" + SecondName() + " ambush=" + UnregAmbushPct() + " why=" + asWhy)
EndFunction

; ---------------------------------------------------------------------------
; Individual ranking (D546)
; ---------------------------------------------------------------------------

Int Function _NameRank(Int aiIndex) Global
	Return DataAt("aot_rkn_rank", aiIndex, 0)
EndFunction

; ---------------------------------------------------------------------------------------------------- Fase 19 etapa 13
; The rivals (D580 to D589). aot_rkn gains state 3, dead: a name killed leaves the board for good (_EnterName takes only
; states 0 and 2). The relation field of aot_gld (1 neutral, 3 rival) is written for the first time.

Int Function Relation(Int aiGuild) Global
	{The relation of a guild with the player: 1 neutral, 2 ally, 3 rival, 4 cold (the Unregistered only, D966); 0 for a
	bad index.}
	Int[] g = _Read("aot_gld", GuildCount(), _Pack(0, 1, 0))
	If aiGuild < 0 || aiGuild >= g.Length
		Return 0
	EndIf
	Return (g[aiGuild] / 8) % 8
EndFunction

Bool Function SetRelation(Int aiGuild, Int aiRel, String asWhy) Global
	{D585: the state and the points stay; only the relation changes. Never the Unregistered (index 0): their relation is
	the case of the end of the main quest, written by ReadEnding only (D966).}
	If aiGuild <= 0 || aiRel < 1 || aiRel > 3 || !AoT_Core._CanWrite()
		Return False
	EndIf
	Int[] g = _Read("aot_gld", GuildCount(), _Pack(0, 1, 0))
	If aiGuild >= g.Length
		Return False
	EndIf
	Int old = (g[aiGuild] / 8) % 8
	g[aiGuild] = _Pack(_State(g[aiGuild]), aiRel, _Points(g[aiGuild]))
	_Write("aot_gld", g)
	AoT_Core.Log("[AoT] Guilds: relation idx=" + aiGuild + " name=" + GuildName(aiGuild) + " rel=" + old + "->" + aiRel + " why=" + asWhy)
	Return True
EndFunction

Bool Function NameDied(Int aiName, String asWhy) Global
	{D585: the name leaves the board for good (state 3); its seat fills at the next count (_RefillNames).}
	If aiName < 0 || aiName >= NameCount() || !AoT_Core._CanWrite()
		Return False
	EndIf
	Int[] r = _Read("aot_rkn", NameCount(), 0)
	Int was = r[aiName]
	If was % 8 == 3
		Return False
	EndIf
	r[aiName] = 3
	_Write("aot_rkn", r)
	AoT_Core.Log("[AoT] Guilds: name dead idx=" + aiName + " name=" + JsonUtil.StringListGet(DataPath(), "aot_rkn_name", aiName) + " was=" + (was % 8) + ":" + (was / 8) + " why=" + asWhy)
	Return True
EndFunction

Function _RefillNames(String asWhy) Global
	{The board back to aot_rkn_board names, a never-seen name first, then a retired one (_EnterName). Writes nothing when
	the board is full.}
	Int[] r = _Read("aot_rkn", NameCount(), 0)
	Int board = DataInt("aot_rkn_board", 15)
	Int on = 0
	Int i = 0
	While i < r.Length
		If r[i] % 8 == 1
			on += 1
		EndIf
		i += 1
	EndWhile
	If on >= board || !AoT_Core._CanWrite()
		Return
	EndIf
	Int[] before = _Read("aot_rkn", NameCount(), 0)
	While on < board && _EnterName(r, -1)
		on += 1
	EndWhile
	String entered = ""
	i = 0
	While i < r.Length
		If r[i] % 8 == 1 && before[i] % 8 != 1
			entered = _Join(entered, "" + i + ":" + JsonUtil.StringListGet(DataPath(), "aot_rkn_name", i))
		EndIf
		i += 1
	EndWhile
	_Write("aot_rkn", r)
	Debug.Trace("[AoT] Guilds: refill why=" + asWhy + " on=" + on + " entered=[" + entered + "]")
EndFunction

Bool Function _EnterName(Int[] akNames, Int aiNot) Global
	{A never-seen name enters the board with the seed points of its rank; with none left, a retired one other than aiNot.}
	Int want = 0
	While want <= 2
		If want == 1
			want = 2
		EndIf
		Int m = 0
		Int i = 0
		While i < akNames.Length
			If _State(akNames[i]) == want && i != aiNot
				m += 1
			EndIf
			i += 1
		EndWhile
		If m > 0
			Int r = Utility.RandomInt(0, m - 1)
			i = 0
			While i < akNames.Length
				If _State(akNames[i]) == want && i != aiNot
					If r == 0
						Int rk = _NameRank(i)
						akNames[i] = 1 + 8 * Utility.RandomInt(DataAt("aot_rkn_seed_min", rk, 100), DataAt("aot_rkn_seed_max", rk, 140))
						Return True
					EndIf
					r -= 1
				EndIf
				i += 1
			EndWhile
		EndIf
		want += 1
	EndWhile
	Return False
EndFunction

String Function _NamesPeriod(Int[] akNames) Global
	{One period of the individual board: each name on it gains the step of its rank; at the cap it retires and another
	enters. Returns the names that retired.}
	String out = ""
	Int i = 0
	While i < akNames.Length
		If akNames[i] % 8 == 1
			Int rk = _NameRank(i)
			Int pts = akNames[i] / 8 + Utility.RandomInt(DataAt("aot_rkn_step_min", rk, 0), DataAt("aot_rkn_step_max", rk, 3))
			If pts >= DataAt("aot_rkn_cap", rk, 260)
				akNames[i] = 2 + 8 * pts
				out = _Join(out, JsonUtil.StringListGet(DataPath(), "aot_rkn_name", i))
				_EnterName(akNames, i)
			Else
				akNames[i] = 1 + 8 * pts
			EndIf
		EndIf
		i += 1
	EndWhile
	Return out
EndFunction

; ---------------------------------------------------------------------------
; The player's ranking points (D547, D548)
; ---------------------------------------------------------------------------

Int Function Score() Global
	Return StorageUtil.GetIntValue(None, "aot_score", 0)
EndFunction

Function InitScore() Global
	{A member's save starts its ranking points at the total of the rank it has, once (D548). Not a member yet: nothing.}
	If StorageUtil.GetIntValue(None, "aot_score_init", 0) > 0 || !AoT_Core.IsMember()
		Return
	EndIf
	_InitScoreAt(AoT_Core.GetRank())
EndFunction

Function _InitScoreAt(Int aiRank) Global
	If StorageUtil.GetIntValue(None, "aot_score_init", 0) > 0
		Return
	EndIf
	If !AoT_Core._CanWrite()
		Return
	EndIf
	; the claim and the check are one native call: of two threads only one sees 1
	If StorageUtil.AdjustIntValue(None, "aot_score_init", 1) != 1
		Return
	EndIf
	Int total = DataAt("aot_score_start_by_rank", aiRank, 0)
	If total > 0
		StorageUtil.AdjustIntValue(None, "aot_score", total)
	EndIf
	Debug.Trace("[AoT] Score: start rank=" + aiRank + " total=" + Score())
EndFunction

Int Function ContractGain(Int aiId, Int aiBand, Int aiType) Global
	{What a contract gives when won: the base of its kind or type times the weight of its band (definition 36).}
	Int base = 0
	Int kind = AoT_Core.ContractKind(aiId)
	If kind > 0
		base = DataAt("aot_score_base_by_kind", kind, 0)
	EndIf
	If base <= 0
		base = DataAt("aot_score_base_by_type", aiType, 0)
	EndIf
	If base <= 0
		base = DataInt("aot_score_base_unknown", 1)
	EndIf
	Return base * DataAt("aot_score_band_weight", aiBand, 1)
EndFunction

Int Function LossFor(Int aiGain) Global
	{Abandoned or expired: aot_score_loss_pct of the gain, rounded up, at least 1.}
	Int loss = (aiGain * DataInt("aot_score_loss_pct", 10) + 99) / 100
	If loss < 1
		Return 1
	EndIf
	Return loss
EndFunction

Function OnContractClosed(Int aiId, Int aiState, Int aiBand, Int aiType) Global
	{From AoT_Core._CloseTyped, once per contract: won adds the gain, abandoned (3) or expired (4) takes the loss with
	the floor at 0, void (5) changes nothing. One line each.}
	InitScore()
	Int gain = ContractGain(aiId, aiBand, aiType)
	Int delta = 0
	If aiState == 2
		delta = gain
	ElseIf aiState == 3 || aiState == 4
		delta = -LossFor(gain)
	EndIf
	; Fase 19 etapa V2 (D678): the merit scroll doubles the ranking points of the next contract delivered
	delta = AoT_Shop.MeritDelta(aiState, delta)
	Int before = Score()
	Int total = _AddScore(delta)
	Debug.Trace("[AoT] Score: close id=" + aiId + " state=" + aiState + " band=" + aiBand + " type=" + aiType + " kind=" + AoT_Core.ContractKind(aiId) + " gain=" + gain + " before=" + before + " total=" + total)
	; Fase 19 etapa 11 (D564): the second hook of the player's guild list
	AoT_PlayerGuild.Check("contract")
EndFunction

Function OnPromoted(Int aiOldRank, Bool abEmergency) Global
	{From AoT_Core.Promote, after the rank is written: the start (of the old rank) first, then the promotion's points
	and, for the emergency call (A to S), its own.}
	_InitScoreAt(aiOldRank)
	Int gain = DataAt("aot_score_promotion", aiOldRank + 1, 0)
	If abEmergency
		gain += DataInt("aot_score_emergency", 40)
	EndIf
	Int total = _AddScore(gain)
	Debug.Trace("[AoT] Score: promotion to=" + (aiOldRank + 1) + " emergency=" + abEmergency + " gain=" + gain + " total=" + total)
EndFunction

Int Function AddMainQuest(Int aiChapter) Global
	{For the main quest trail: the points of chapter aiChapter (0 up). Not called by the 1.5 (D547). Returns the total.}
	InitScore()
	Return _AddScore(DataAt("aot_score_mainquest", aiChapter, 0))
EndFunction

Int Function _AddScore(Int aiDelta) Global
	If aiDelta == 0 || !AoT_Core._CanWrite()
		Return Score()
	EndIf
	Int total = StorageUtil.AdjustIntValue(None, "aot_score", aiDelta)
	If total < 0
		StorageUtil.SetIntValue(None, "aot_score", 0)
		total = 0
	EndIf
	_PlayerGuildAdd(aiDelta)
	Return total
EndFunction

Function _PlayerGuildAdd(Int aiDelta) Global
	{O12 (D549): the player's own guild adds what the player earns or loses (definition 36), floor 0 (Fase 19 etapa 11,
	D565). No effect without that guild.}
	AoT_PlayerGuild.Add(aiDelta)
EndFunction

; ---------------------------------------------------------------------------
; Debug dump, called by the probe (never the console)
; ---------------------------------------------------------------------------

Function DumpToLog(String asTag) Global
	String h = "[AoT] Guilds: dump " + asTag + " "
	Int score = Score()
	If !IsSeeded()
		Debug.Trace(h + "never seeded")
		Debug.Trace(h + "player score=" + score + " init=" + StorageUtil.GetIntValue(None, "aot_score_init", 0) + " member=" + AoT_Core.IsMember() + " rank=" + AoT_Core.GetRank())
		Return
	EndIf
	Int n = GuildCount()
	Int[] g = _Read("aot_gld", n, _Pack(0, 1, 0))
	FormList fl = Adventurers()
	Int na = 0
	If fl
		na = fl.GetSize()
	EndIf
	Int[] adv = _Read("aot_gld_adv", na, 1)
	Int[] alive = _Alive(fl, na)
	Debug.Trace(h + "day=" + StorageUtil.GetFloatValue(None, "aot_gld_day") + " now=" + Utility.GetCurrentGameTime() + " live=" + _CountLive(g) + " bottom=" + (StorageUtil.GetIntValue(None, "aot_gld_bottom", 0) - 1) + " bottom_n=" + StorageUtil.GetIntValue(None, "aot_gld_bottom_n", 0) + " adventurers=" + na)
	Int[] keys = _LiveKeys(g, True)
	Int i = 0
	While i < keys.Length
		Int idx = keys[i] % 64
		String extra = ""
		If idx == 0
			extra = " leader=" + LeaderName() + " second=" + SecondName() + " case=" + UnregCase() + " tier=" + UnregTier() + " ambush=" + UnregAmbushPct() + " mq_ending=" + StorageUtil.GetIntValue(None, "aot_mq_ending", 0) + " mq_asvild=" + StorageUtil.GetIntValue(None, "aot_mq_asvild", 0)
		EndIf
		Debug.Trace(h + "guild pos=" + (i + 1) + " idx=" + idx + " name=" + GuildName(idx) + " state=1 rel=" + (g[idx] / 8) % 8 + " pts=" + _Points(g[idx]) + " members=" + _LiveMembers(adv, alive, idx) + "/" + _AllMembers(adv, idx) + " adv=[" + _MemberList(adv, idx) + "]" + extra)
		i += 1
	EndWhile
	String gone = ""
	i = 1
	While i < n
		If _State(g[i]) == 2
			gone = _Join(gone, "" + i + ":" + GuildName(i) + ":" + _Points(g[i]))
		EndIf
		i += 1
	EndWhile
	Debug.Trace(h + "gone=[" + gone + "] unaffiliated=[" + _MemberList(adv, -1) + "] dead=[" + _DeadList(alive) + "]")
	If AoT_PlayerGuild.HasGuild()
		Debug.Trace(h + "player guild pos=" + AoT_PlayerGuild.Position() + " name=" + AoT_PlayerGuild.GuildName() + " pts=" + AoT_PlayerGuild.Points() + " members=" + AoT_PlayerGuild.Members())
	EndIf
	Int[] r = _Read("aot_rkn", NameCount(), 0)
	Int m = 0
	i = 0
	While i < r.Length
		If r[i] % 8 == 1
			m += 1
		EndIf
		i += 1
	EndWhile
	Int[] rk = Utility.CreateIntArray(m, 0)
	m = 0
	i = 0
	While i < r.Length
		If r[i] % 8 == 1
			rk[m] = (r[i] / 8) * 64 + i
			m += 1
		EndIf
		i += 1
	EndWhile
	PapyrusUtil.SortIntArray(rk, True)
	Int position = 1
	i = 0
	While i < rk.Length
		Int ni = rk[i] % 64
		Int pts = rk[i] / 64
		If pts > score
			position += 1
		EndIf
		Debug.Trace(h + "name pos=" + (i + 1) + " idx=" + ni + " name=" + JsonUtil.StringListGet(DataPath(), "aot_rkn_name", ni) + " rank=" + _NameRank(ni) + " hold=" + JsonUtil.StringListGet(DataPath(), "aot_rkn_hold", ni) + " guild=" + DataAt("aot_rkn_guild", ni, 0) + " pts=" + pts + " cap=" + DataAt("aot_rkn_cap", _NameRank(ni), 0))
		i += 1
	EndWhile
	String retired = ""
	i = 0
	While i < r.Length
		If r[i] % 8 == 2
			retired = _Join(retired, "" + i + ":" + (r[i] / 8))
		EndIf
		i += 1
	EndWhile
	Int board = DataInt("aot_rkn_board", 15)
	String dead = ""
	i = 0
	While i < r.Length
		If r[i] % 8 == 3
			dead = _Join(dead, "" + i + ":" + JsonUtil.StringListGet(DataPath(), "aot_rkn_name", i))
		EndIf
		i += 1
	EndWhile
	Debug.Trace(h + "names on=" + rk.Length + " retired=[" + retired + "] dead=[" + dead + "]")
	Debug.Trace(h + "player score=" + score + " init=" + StorageUtil.GetIntValue(None, "aot_score_init", 0) + " member=" + AoT_Core.IsMember() + " rank=" + AoT_Core.GetRank() + " position=" + position + " in=" + (position <= board))
EndFunction

Int Function _AllMembers(Int[] akAdv, Int aiGuild) Global
	Int c = 0
	Int i = 0
	While i < akAdv.Length
		If akAdv[i] == 2 + aiGuild
			c += 1
		EndIf
		i += 1
	EndWhile
	Return c
EndFunction

String Function _MemberList(Int[] akAdv, Int aiGuild) Global
	{Adventurer indexes of aiGuild; -1 = the unaffiliated.}
	String out = ""
	Int want = 2 + aiGuild
	If aiGuild < 0
		want = 1
	EndIf
	Int i = 0
	While i < akAdv.Length
		If akAdv[i] == want
			out = _Join(out, "" + i)
		EndIf
		i += 1
	EndWhile
	Return out
EndFunction

String Function _DeadList(Int[] akAlive) Global
	String out = ""
	Int i = 0
	While i < akAlive.Length
		If akAlive[i] == 0
			out = _Join(out, "" + i)
		EndIf
		i += 1
	EndWhile
	Return out
EndFunction
