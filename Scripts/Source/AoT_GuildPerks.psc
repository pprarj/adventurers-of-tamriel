Scriptname AoT_GuildPerks Hidden
{Fase 22 etapa 11 (D1281 to D1292): what a guild member gains. Table: Data/Config/AdventurersOfTamriel/guild_bonus.json.
The guild bonus (D1281 to D1284): six abilities of AdventurersOfTamriel_Guilds.esp in a fixed order (armor, health,
stamina, magicka, magic resistance, damage); the guild at place P of the board, P from 1 to 6, gives the first 7 - P of
them, so the first gives all six and the sixth one. It goes on the player who is a member of that guild (own or joined)
and on the actors the mod places for a guild (the rival group at the door and the allies of the player's guild).
The allowance (D1286, D1287): gold at the hall count, for every 30 game days of unbroken membership, by the place of
the guild at that count. The allies (D1288 to D1291) are drawn by AoT_Rivals when it places a group.}

; ---------------------------------------------------------------------------------------------------- data

String Function DataPath() Global
	{JsonUtil path of guild_bonus.json, relative to Data/SKSE/Plugins/StorageUtilData.}
	Return "../../../Config/AdventurersOfTamriel/guild_bonus"
EndFunction

Int Function DataInt(String asKey, Int aiDefault) Global
	Return JsonUtil.GetIntValue(DataPath(), asKey, aiDefault)
EndFunction

Int Function DataAt(String asKey, Int aiIndex, Int aiDefault) Global
	{An entry of an int list; past the end, the last entry (a table that stops early keeps its last value); aiDefault
	for an empty or missing list.}
	Int n = JsonUtil.IntListCount(DataPath(), asKey)
	If n <= 0 || aiIndex < 0
		Return aiDefault
	EndIf
	If aiIndex >= n
		aiIndex = n - 1
	EndIf
	Return JsonUtil.IntListGet(DataPath(), asKey, aiIndex)
EndFunction

Int Function Top() Global
	{D1281: how many places of the board give a bonus, and how many abilities there are (6).}
	Int n = JsonUtil.IntListCount(DataPath(), "aot_gbonus_spell_id")
	Int t = DataInt("aot_gbonus_top", 6)
	If t > n
		t = n
	EndIf
	Return t
EndFunction

Spell Function BonusSpell(Int aiIndex) Global
	String plugin = JsonUtil.GetStringValue(DataPath(), "aot_gbonus_plugin", "AdventurersOfTamriel_Guilds.esp")
	If !Game.IsPluginInstalled(plugin)
		Return None
	EndIf
	Return Game.GetFormFromFile(JsonUtil.IntListGet(DataPath(), "aot_gbonus_spell_id", aiIndex), plugin) as Spell
EndFunction

Bool Function BonusOn() Global
	{D1284: the guild bonus, on by default; the settings page stores aot_opt_guild_bonus.}
	Return StorageUtil.GetIntValue(None, "aot_opt_guild_bonus", 1) != 0
EndFunction

Int Function AllowancePct() Global
	{D1287: the settings page slider, 0 to 200 percent, 0 turns the allowance off.}
	Int p = StorageUtil.GetIntValue(None, "aot_opt_allowance_pct", 100)
	If p < 0
		Return 0
	ElseIf p > 200
		Return 200
	EndIf
	Return p
EndFunction

; ---------------------------------------------------------------------------------------------------- the board

Int Function BoardPosition(Int aiGuild) Global
	{D1282: the place on the board the ranking shows. aiGuild 0 to 30 a guild of the catalogue (the Unregistered are 0),
	AoT_PlayerGuild.OwnIdx() the player's own guild. A catalogue guild below the player's own guild (fewer points or a
	tie, D553) is one place lower. 0 when the guild is not on the board.}
	If aiGuild == AoT_PlayerGuild.OwnIdx()
		If !AoT_PlayerGuild.HasOwn()
			Return 0
		EndIf
		Return AoT_PlayerGuild.OwnPosition()
	EndIf
	Int pos = AoT_Guilds.GuildPosition(aiGuild)
	If pos > 0 && AoT_PlayerGuild.HasOwn() && AoT_PlayerGuild.OwnPoints() >= AoT_Guilds.GuildPoints(aiGuild)
		pos += 1
	EndIf
	Return pos
EndFunction

Int Function CountFor(Int aiPos) Global
	{D1281: how many abilities a guild at place aiPos gives: 6 at the first, 1 at the sixth, 0 below or off the board.}
	Int t = Top()
	If aiPos < 1 || aiPos > t
		Return 0
	EndIf
	Return t + 1 - aiPos
EndFunction

; ---------------------------------------------------------------------------------------------------- the bonus

Int Function Apply(Actor akActor, Int aiCount) Global
	{Puts the first aiCount abilities on the actor and takes the others off. Idempotent. Returns how many it changed.}
	If !akActor
		Return 0
	EndIf
	Int changed = 0
	Int n = JsonUtil.IntListCount(DataPath(), "aot_gbonus_spell_id")
	Int i = 0
	While i < n
		Spell s = BonusSpell(i)
		If s
			If i < aiCount
				If !akActor.HasSpell(s)
					akActor.AddSpell(s, False)
					changed += 1
				EndIf
			ElseIf akActor.HasSpell(s)
				akActor.RemoveSpell(s)
				changed += 1
			EndIf
		EndIf
		i += 1
	EndWhile
	Return changed
EndFunction

Int Function ApplyForGuild(Actor akActor, Int aiGuild) Global
	{D1283: an actor placed for a guild takes the bonus of that guild's place. The switch turns it off for them too.
	Returns the number of abilities given.}
	Int c = 0
	If BonusOn()
		c = CountFor(BoardPosition(aiGuild))
	EndIf
	Apply(akActor, c)
	Return c
EndFunction

Int Function PlayerCount() Global
	{The number of abilities the player should hold now.}
	If !BonusOn() || !AoT_PlayerGuild.HasGuild()
		Return 0
	EndIf
	Return CountFor(AoT_PlayerGuild.Position())
EndFunction

Function SyncPlayer(String asWhy) Global
	{D1284: the player's abilities follow the guild's place, in the shape of AoT_Core.SyncRankBonus: the load, the hall
	count, joining, leaving, founding, disbanding and the settings page call it; nothing is added twice.}
	Actor p = Game.GetPlayer()
	Int want = PlayerCount()
	Int changed = Apply(p, want)
	Debug.Trace("[AoT] GuildBonus: sync why=" + asWhy + " on=" + BonusOn() + " guild=" + AoT_PlayerGuild.Idx() + ":" + AoT_PlayerGuild.GuildName() + " pos=" + AoT_PlayerGuild.Position() + " count=" + want + " changed=" + changed + " held=" + Held(p))
EndFunction

String Function Held(Actor akActor) Global
	{The abilities the actor holds, by key, for the log: "armor,health".}
	String t = ""
	Int n = JsonUtil.IntListCount(DataPath(), "aot_gbonus_spell_id")
	Int i = 0
	While i < n
		Spell s = BonusSpell(i)
		If s && akActor && akActor.HasSpell(s)
			If t != ""
				t += ","
			EndIf
			t += JsonUtil.StringListGet(DataPath(), "aot_gbonus_key", i)
		EndIf
		i += 1
	EndWhile
	Return t
EndFunction

String Function BonusText() Global
	{D1285, for the card: "" without a guild, "off" with the switch off, "none" below the top places, otherwise the code
	and number of each ability the player's guild gives, "armor=50;health=25;...".}
	If !AoT_PlayerGuild.HasGuild()
		Return ""
	EndIf
	If !BonusOn()
		Return "off"
	EndIf
	Int c = CountFor(AoT_PlayerGuild.Position())
	If c <= 0
		Return "none"
	EndIf
	String t = ""
	Int i = 0
	While i < c
		If t != ""
			t += ";"
		EndIf
		t += JsonUtil.StringListGet(DataPath(), "aot_gbonus_key", i) + "=" + DataAt("aot_gbonus_value", i, 0)
		i += 1
	EndWhile
	Return t
EndFunction

; ---------------------------------------------------------------------------------------------------- the allowance

Float Function StartDay() Global
	{The game day the player's membership began: the day of joining, or the day the own guild was founded
	(aot_pg_since). -1 without a guild.}
	Int i = AoT_PlayerGuild.Idx()
	If i < 0
		Return -1.0
	ElseIf i == AoT_PlayerGuild.OwnIdx()
		Return StorageUtil.GetFloatValue(None, "aot_pg_since", -1.0)
	EndIf
	Return StorageUtil.GetFloatValue(None, "aot_pg_join_day", -1.0)
EndFunction

Int Function AllowanceFor(Int aiPos) Global
	{D1286: the gold of one month at place aiPos, from aot_allow_gold (past the end, the last value), before the slider.}
	If aiPos < 1
		Return 0
	EndIf
	Return DataAt("aot_allow_gold", aiPos - 1, 0)
EndFunction

Function Allowance(String asWhy) Global
	{D1286, D1287: from AoT_Guilds.Tally, at every hall count. The save holds aot_pg_allow_idx (the guild counted),
	aot_pg_allow_start (the start of that membership) and aot_pg_allow_day (the last month boundary). A new guild, or the
	same guild entered again, starts the count at the start of membership; each full aot_allow_days days since the last
	boundary is one month, and months add up, as the periods (at most aot_allow_max_months paid at once). Gold goes
	straight to the player, with a notice.}
	Int idx = AoT_PlayerGuild.Idx()
	If idx < 0
		If StorageUtil.HasIntValue(None, "aot_pg_allow_idx")
			StorageUtil.UnsetIntValue(None, "aot_pg_allow_idx")
			StorageUtil.UnsetFloatValue(None, "aot_pg_allow_start")
			StorageUtil.UnsetFloatValue(None, "aot_pg_allow_day")
			Debug.Trace("[AoT] Allowance: reset why=" + asWhy + " guild=none")
		EndIf
		Return
	EndIf
	If !AoT_Core._CanWrite()
		Return
	EndIf
	Float now = Utility.GetCurrentGameTime()
	Float start = StartDay()
	If start < 0.0
		; an own guild founded before 1.6 has no day; its count starts now
		start = now
		If idx == AoT_PlayerGuild.OwnIdx()
			StorageUtil.SetFloatValue(None, "aot_pg_since", start)
		EndIf
	EndIf
	If StorageUtil.GetIntValue(None, "aot_pg_allow_idx", -1) != idx || StorageUtil.GetFloatValue(None, "aot_pg_allow_start", -1.0) != start
		StorageUtil.SetIntValue(None, "aot_pg_allow_idx", idx)
		StorageUtil.SetFloatValue(None, "aot_pg_allow_start", start)
		StorageUtil.SetFloatValue(None, "aot_pg_allow_day", start)
		Debug.Trace("[AoT] Allowance: start why=" + asWhy + " guild=" + idx + ":" + AoT_PlayerGuild.GuildName() + " start=" + start + " now=" + now)
	EndIf
	Float last = StorageUtil.GetFloatValue(None, "aot_pg_allow_day", start)
	Int days = DataInt("aot_allow_days", 30)
	If days < 1
		days = 1
	EndIf
	Int months = Math.Floor((now - last) / days as Float)
	If months <= 0
		Return
	EndIf
	StorageUtil.SetFloatValue(None, "aot_pg_allow_day", last + (months * days) as Float)
	Int paid = months
	Int cap = DataInt("aot_allow_max_months", 12)
	If paid > cap
		paid = cap
	EndIf
	Int pos = AoT_PlayerGuild.Position()
	Int each = AllowanceFor(pos)
	Int pct = AllowancePct()
	Int gold = (each * paid * pct) / 100
	If gold > 0
		Game.GetPlayer().AddItem(Game.GetForm(0x0000000F), gold, True)
		If paid == 1
			Debug.Notification(AoT_Core.T2("$AoT_Allowance{}{}", "{} pays you your share: {} gold.", AoT_PlayerGuild.GuildName(), "" + gold))
		Else
			Debug.Notification(AoT_Core.T2("$AoT_AllowanceMonths{}{}", "{} pays you your share of several months: {} gold.", AoT_PlayerGuild.GuildName(), "" + gold))
		EndIf
	EndIf
	Debug.Trace("[AoT] Allowance: paid why=" + asWhy + " guild=" + idx + ":" + AoT_PlayerGuild.GuildName() + " pos=" + pos + " months=" + months + " paid=" + paid + " each=" + each + " pct=" + pct + " gold=" + gold + " from=" + last + " now=" + now + " next=" + StorageUtil.GetFloatValue(None, "aot_pg_allow_day", 0.0))
EndFunction

; ---------------------------------------------------------------------------------------------------- the allies

Faction Function AllyFaction() Global
	{D1288: AoT_GuildAllyFaction, a friend of the player's faction and an enemy of AoT_RivalFaction (both ways).}
	String plugin = JsonUtil.GetStringValue(DataPath(), "aot_gbonus_plugin", "AdventurersOfTamriel_Guilds.esp")
	If !Game.IsPluginInstalled(plugin)
		Return None
	EndIf
	Return Game.GetFormFromFile(DataInt("aot_ally_faction", 0), plugin) as Faction
EndFunction

Faction Function RivalFaction() Global
	If !Game.IsPluginInstalled("AdventurersOfTamriel_Guilds.esp")
		Return None
	EndIf
	Return Game.GetFormFromFile(0x000805, "AdventurersOfTamriel_Guilds.esp") as Faction
EndFunction

Int Function AllyChance(Int aiPos) Global
	{D1289: aot_ally_pct_base + aot_ally_pct_step for every place above aot_ally_pct_pivot, never above 100.}
	If aiPos < 1
		Return 0
	EndIf
	Int above = DataInt("aot_ally_pct_pivot", 12) - aiPos
	If above < 0
		above = 0
	EndIf
	Int c = DataInt("aot_ally_pct_base", 20) + DataInt("aot_ally_pct_step", 3) * above
	If c > 100
		Return 100
	EndIf
	Return c
EndFunction

Int Function AllyCount(Int aiPos) Global
	{D1289: aot_ally_max allies for a guild at or above place aot_ally_two_cut, aot_ally_min below.}
	If aiPos >= 1 && aiPos <= DataInt("aot_ally_two_cut", 6)
		Return DataInt("aot_ally_max", 2)
	EndIf
	Return DataInt("aot_ally_min", 1)
EndFunction
