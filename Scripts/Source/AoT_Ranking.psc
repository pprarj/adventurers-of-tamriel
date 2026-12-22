Scriptname AoT_Ranking Hidden
{Fase 19 etapa 10 (D550-D559): what the ranking board shows, read from the state of AoT_Guilds (Fase 19 etapa 9).
The page (Panel/ranking.html) is opened by AoT_RankingBoard, the script of the board; this script builds its payload
and the plain fallback, and changes nothing but the count (Tally) it runs before reading.
Payload, one line per fact, fields after the first "|" as name=value joined by "|":
  r_lang|<code>                                          the panel language (D610)
  g|pos=|name=|pts=|u=|me=                               one per live guild, from the top; u=1 the Unregistered;
                                                         me=1 the player's own guild (Fase 19 etapa 11, D566)
  n|pos=|name=|rank=|hold=|guild=|pts=|me=               the names on the board, from the top, the player among them
                                                         (me=1) when inside; never more than aot_rkn_board lines
  me|score=|position=|in=|gap=|last=|board=              the player: points, place, inside or not, what is missing
                                                         to reach the last place of the board (0 inside)}

Int Function Board() Global
	Return AoT_Guilds.DataInt("aot_rkn_board", 15)
EndFunction

String Function Letter(Int aiRank) Global
	If aiRank < 0 || aiRank > 6
		Return ""
	EndIf
	Return StringUtil.GetNthChar("FEDCBAS", aiRank)
EndFunction

Int[] Function GuildKeys() Global
	{points * 64 + index of every live guild, the Unregistered included, from the top (the order of the dump).}
	Int[] g = AoT_Guilds._Read("aot_gld", AoT_Guilds.GuildCount(), AoT_Guilds._Pack(0, 1, 0))
	Return AoT_Guilds._LiveKeys(g, True)
EndFunction

Int[] Function NameKeys() Global
	{points * 64 + index of every name on the board, from the top (the order of the dump).}
	Int[] r = AoT_Guilds._Read("aot_rkn", AoT_Guilds.NameCount(), 0)
	Int m = 0
	Int i = 0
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
	Return rk
EndFunction

String Function _NameLine(Int aiPos, Int aiKey) Global
	String path = AoT_Guilds.DataPath()
	Int ni = aiKey % 64
	Int guild = AoT_Guilds.DataAt("aot_rkn_guild", ni, 0)
	String gname = ""
	If guild > 0
		gname = AoT_Guilds.GuildName(guild)
	EndIf
	Return "n|pos=" + aiPos + "|name=" + JsonUtil.StringListGet(path, "aot_rkn_name", ni) + "|rank=" + Letter(AoT_Guilds._NameRank(ni)) + "|hold=" + JsonUtil.StringListGet(path, "aot_rkn_hold", ni) + "|guild=" + gname + "|pts=" + (aiKey / 64) + "|me=0"
EndFunction

String Function _PlayerLine(Int aiPos, Int aiScore) Global
	String rank = ""
	If AoT_Core.IsMember()
		rank = Letter(AoT_Core.GetRank())
	EndIf
	Return "n|pos=" + aiPos + "|name=" + Game.GetPlayer().GetDisplayName() + "|rank=" + rank + "|hold=|guild=|pts=" + aiScore + "|me=1"
EndFunction

String Function _MineLine(Int aiPos, Int aiPts) Global
	Return "g|pos=" + aiPos + "|name=" + AoT_PlayerGuild.OwnName() + "|pts=" + aiPts + "|u=0|me=1"
EndFunction

String Function Payload(String asLang) Global
	{The whole page, after the count of the etapa 9 (D552): a board opened before any hall entry of this save, or after
	days with no entry, shows the same board the next entry would.}
	AoT_Guilds.Tally("board")
	String eol = StringUtil.AsChar(10)
	String text = "r_lang|" + asLang + eol
	Int[] keys = GuildKeys()
	; D566: the player's guild stands where its points put it, above a guild with as many (as the player among the names)
	; Fase 22 etapa 10 (D1269): the own guild gets its own line; a joined NPC guild is its line of the board, marked
	Bool mine = AoT_PlayerGuild.HasOwn()
	Int mpts = AoT_PlayerGuild.OwnPoints()
	Int joined = AoT_PlayerGuild.JoinedIdx()
	Int pos = 0
	Int i = 0
	While i < keys.Length
		If mine && keys[i] / 64 <= mpts
			pos += 1
			text += _MineLine(pos, mpts) + eol
			mine = False
		EndIf
		Int idx = keys[i] % 64
		Int u = 0
		String lead = ""
		If idx == 0
			u = 1
			; D969: the leader of the Unregistered, by the end of the main quest
			lead = "|lead=" + AoT_Guilds.LeaderName()
		EndIf
		pos += 1
		text += "g|pos=" + pos + "|name=" + AoT_Guilds.GuildName(idx) + "|pts=" + (keys[i] / 64) + "|u=" + u + "|me=" + ((idx == joined) as Int) + lead + eol
		i += 1
	EndWhile
	If mine
		pos += 1
		text += _MineLine(pos, mpts) + eol
	EndIf
	; D553: the player stands where the dump puts the player (1 + the names above), never in a tie above a name
	Int score = AoT_Guilds.Score()
	Int board = Board()
	Int[] rk = NameKeys()
	Int position = PositionIn(rk, score)
	Bool inside = position <= board
	Bool placed = !inside
	Int shown = 0
	i = 0
	While i < rk.Length && shown < board
		If !placed && rk[i] / 64 <= score
			shown += 1
			text += _PlayerLine(shown, score) + eol
			placed = True
		Else
			shown += 1
			text += _NameLine(shown, rk[i]) + eol
			i += 1
		EndIf
	EndWhile
	If !placed && shown < board
		shown += 1
		text += _PlayerLine(shown, score) + eol
	EndIf
	Int last = 0
	If rk.Length >= board && board > 0
		last = rk[board - 1] / 64
	EndIf
	Int gap = 0
	Int inn = 1
	If !inside
		inn = 0
		gap = last - score
	EndIf
	text += "me|score=" + score + "|position=" + position + "|in=" + inn + "|gap=" + gap + "|last=" + last + "|board=" + board + eol
	Return text
EndFunction

Int Function PositionIn(Int[] akNames, Int aiScore) Global
	{D1166: the place of a score among the names of the board, 1 + the names with more points, never in a tie above a
	name (D553). Pure: it counts the array it is given.}
	Int position = 1
	Int i = 0
	While i < akNames.Length
		If akNames[i] / 64 > aiScore
			position += 1
		EndIf
		i += 1
	EndWhile
	Return position
EndFunction

Int Function PlayerPosition() Global
	{D1166: the player's place as the last count left it. It does not run Tally: the number moves when the player enters a
	guild hall or opens the board (the author accepted it, 2026-12-15); the points are read live. 0 when no name was ever
	counted (no hall entry in this save), so a card never says place 1 of nobody.}
	Int[] rk = NameKeys()
	If rk.Length == 0
		Return 0
	EndIf
	Return PositionIn(rk, AoT_Guilds.Score())
EndFunction

String Function CardLines() Global
	{D1166: c_rk_pos (the place, empty before the first count) and c_rk_pts (the ranking points of the player), always sent.}
	String eol = StringUtil.AsChar(10)
	Int pos = PlayerPosition()
	If pos <= 0
		Return "c_rk_pos|" + eol + "c_rk_pts|" + eol
	EndIf
	Return "c_rk_pos|" + pos + eol + "c_rk_pts|" + AoT_Guilds.Score() + eol
EndFunction

Function ShowPlain(String asWhy) Global
	{No panel, or the panel refused (D554): a message box with the first ten lines of the guild board.}
	AoT_Guilds.Tally("board")
	Int[] keys = GuildKeys()
	String eol = StringUtil.AsChar(10)
	String text = AoT_Core.T("$AoT_Rank_PlainTitle", "Guild rankings") + eol
	; Fase 22 etapa 10 (D1269): the own guild gets its own line; a joined NPC guild is its line of the board, marked
	Bool mine = AoT_PlayerGuild.HasOwn()
	Int mpts = AoT_PlayerGuild.OwnPoints()
	Int joined = AoT_PlayerGuild.JoinedIdx()
	Int total = keys.Length
	If mine
		total += 1
	EndIf
	Int n = total
	If n > 10
		n = 10
	EndIf
	; D566: the player's guild among them, by its points, above a tie
	Int line = 0
	Int i = 0
	While line < n
		If mine && (i >= keys.Length || keys[i] / 64 <= mpts)
			line += 1
			text += eol + line + ". " + AoT_Core.T2("$AoT_Rank_PlainLine{}{}", "{} - {} points", AoT_Core.T1("$AoT_Rank_PlainMine{}", "{} (your guild)", AoT_PlayerGuild.OwnName()), "" + mpts)
			mine = False
		Else
			Int idx = keys[i] % 64
			String name = AoT_Guilds.GuildName(idx)
			If idx == 0
				name = AoT_Core.T1("$AoT_Rank_UnregisteredLed{}", "Unregistered (led by {})", AoT_Guilds.LeaderName())
			ElseIf idx == joined
				name = AoT_Core.T1("$AoT_Rank_PlainMine{}", "{} (your guild)", name)
			EndIf
			line += 1
			text += eol + line + ". " + AoT_Core.T2("$AoT_Rank_PlainLine{}{}", "{} - {} points", name, "" + (keys[i] / 64))
			i += 1
		EndIf
	EndWhile
	If n == 0
		text += eol + AoT_Core.T("$AoT_Rank_PlainEmpty", "No guild on the board yet.")
	EndIf
	Debug.Trace("[AoT] Ranking: plain why=" + asWhy + " lines=" + n)
	Debug.MessageBox(text)
EndFunction
