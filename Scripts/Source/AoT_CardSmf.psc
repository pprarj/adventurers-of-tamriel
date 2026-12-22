Scriptname AoT_CardSmf Hidden
{Fase 22 etapa 5 (D1181-D1190): the adventurer card as a list of reading lines, drawn by the SKSE Menu Framework through the
Lodestone bridge (MenuPromptList). Used ONLY as the step before the plain message box of AoT_Card.ShowPlain: the panel
(Prisma, Magelight) was not possible and the framework is there. Any click closes the window (the list is a prompt, so every
line is a choice; the answer is dropped). Rank, points, guild and ranking only: no perk, no portrait.
Show() returns True when the player saw the window, False when nothing was shown and the caller must give the box.}

String Function RankLetter(Int aiRank) Global
	{The letter of a rank, as AoT_Card.RankLetter (that one is not global).}
	If aiRank < 0 || aiRank > 6
		Return "?"
	EndIf
	Return StringUtil.GetNthChar("FEDCBAS", aiRank)
EndFunction

Bool Function Available() Global
	{True when the window can be asked for. Asked before every use (D1182): a probe, never a failure.}
	; 1026000: the Lodestone DLL that has MenuPromptList (L-U8); an older one gets the box
	If Lodestone.GetVersion() < 1026000
		Return False
	EndIf
	Return Lodestone.MenuPromptAvailable()
EndFunction

String Function BonusWords(String asCode) Global
	{The words of AoT_Core.RankBonusText, "health=50;gold=5": "+50 health, +5% contract gold". "" when there is none to say (not a
	member, or no known column); the same wording as the page.}
	String code = asCode
	If code == "" || code == "none"
		Return ""
	EndIf
	String out = ""
	String[] items = StringUtil.Split(code, ";")
	Int i = 0
	While i < items.Length
		String[] kv = StringUtil.Split(items[i], "=")
		If kv.Length == 2
			String w = ""
			If kv[0] == "health"
				w = AoT_Core.T1("$AoT_Smf_BonusHealth{}", "+{} health", kv[1])
			ElseIf kv[0] == "magicka"
				w = AoT_Core.T1("$AoT_Smf_BonusMagicka{}", "+{} magicka", kv[1])
			ElseIf kv[0] == "stamina"
				w = AoT_Core.T1("$AoT_Smf_BonusStamina{}", "+{} stamina", kv[1])
			ElseIf kv[0] == "gold"
				w = AoT_Core.T1("$AoT_Smf_BonusGold{}", "+{}% contract gold", kv[1])
			ElseIf kv[0] == "fee"
				w = AoT_Core.T1("$AoT_Smf_BonusFee{}", "-{}% guild fees", kv[1])
			EndIf
			If w != ""
				If out != ""
					out += ", "
				EndIf
				out += w
			EndIf
		EndIf
		i += 1
	EndWhile
	Return out
EndFunction

String[] Function Lines() Global
	{D1183: the lines, from the same getters as AoT_Card.BuildPayload. At most nine, far from the 128 of the literal.}
	String[] lines = new String[12]
	Int n = 0
	Int rank = AoT_Core.GetRank()
	; rank and level
	lines[n] = AoT_Core.T2("$AoT_Smf_Rank{}{}", "Rank {}, level {}", RankLetter(rank), Game.GetPlayer().GetLevel() as String)
	n += 1
	; points with their step, and the exam
	String pts = AoT_Core.GetPoints() as String
	Int step = AoT_Core.LadderStep(rank)
	If step >= 0
		pts += " / " + step
	EndIf
	String ptsLine = AoT_Core.T1("$AoT_Card_PlainPoints{}", "Points {}.", pts)
	If AoT_Core.IsPromotionEligible()
		ptsLine += " " + AoT_Core.T("$AoT_Card_PlainExam", "Ready for the promotion exam.")
	EndIf
	lines[n] = ptsLine
	n += 1
	; the bonus of the rank
	String code = AoT_Core.RankBonusText()
	If code == "off"
		lines[n] = AoT_Core.T("$AoT_Smf_BonusOff", "Rank bonus: off")
		n += 1
	ElseIf code == "none"
		lines[n] = AoT_Core.T("$AoT_Smf_BonusNone", "Rank bonus: none")
		n += 1
	ElseIf code != ""
		String words = BonusWords(code)
		If words != ""
			lines[n] = AoT_Core.T1("$AoT_Smf_Bonus{}", "Rank bonus: {}", words)
			n += 1
		EndIf
	EndIf
	; the contracts, counted as the card does
	Int done = 0
	Int failed = 0
	Int open = 0
	Int total = AoT_Core.ContractCount()
	Int id = 1
	While id <= total
		Int cstate = AoT_Core.ContractState(id)
		If cstate == 2
			done += 1
		ElseIf cstate == 3 || cstate == 4
			failed += 1
		ElseIf cstate == 1
			open += 1
		EndIf
		id += 1
	EndWhile
	lines[n] = AoT_Core.T2("$AoT_Smf_Contracts{}{}", "Contracts: {} done, {} failed", done as String, failed as String) + ", " + AoT_Core.T1("$AoT_Smf_ContractsOpen{}", "{} open", open as String)
	n += 1
	; the player's guild
	If AoT_PlayerGuild.HasGuild()
		; Fase 22 etapa 10 (D1269): a joined NPC guild has no cap of the player's
		String count = AoT_PlayerGuild.Members() + "/" + AoT_PlayerGuild.Cap()
		If AoT_PlayerGuild.IsJoined()
			count = "" + AoT_PlayerGuild.Members()
		EndIf
		lines[n] = AoT_Core.T2("$AoT_Smf_Guild{}{}", "Guild: {} - {} members", AoT_PlayerGuild.GuildName(), count)
		n += 1
		lines[n] = AoT_Core.T2("$AoT_Smf_GuildPlace{}{}", "Guild place {}, {} points", AoT_PlayerGuild.Position() as String, AoT_PlayerGuild.Points() as String)
		n += 1
		Int left = AoT_PlayerGuild.DaysLeft()
		If left > 0
			lines[n] = AoT_Core.T1("$AoT_Smf_GuildLeft{}", "{} days left before the guild is undone", left as String)
			n += 1
		EndIf
	Else
		lines[n] = AoT_Core.T("$AoT_Smf_NoGuild", "No guild of your own")
		n += 1
	EndIf
	; the place on the board, as the last count left it (no Tally here, D1166)
	Int rkPos = AoT_Ranking.PlayerPosition()
	If rkPos > 0
		lines[n] = AoT_Core.T2("$AoT_Card_PlainRank{}{}", "Ranking: place {}, {} points.", rkPos as String, AoT_Guilds.Score() as String)
		n += 1
	EndIf
	String[] out = Utility.CreateStringArray(n)
	Int i = 0
	While i < n
		out[i] = lines[i]
		i += 1
	EndWhile
	Return out
EndFunction

Bool Function Show() Global
	{The window, or False and nothing shown. The call WAITS for the player; any line or Cancel or Escape closes it, and the
	answer means nothing (D1181). -2 is another window open in the load order, or the framework gone: a short message of
	our own and False, so the caller gives the box (D1184).}
	If !Available()
		Return False
	EndIf
	String[] lines = Lines()
	; D1646: always on, before the latent call: the window was asked for, by this script, with these many lines. The
	; line after it is written only when the player closes the window, so a run that ends with the window open has this one.
	Debug.Trace("[AoT] CardSmf: window asked lines=" + lines.Length)
	Int r = Lodestone.MenuPromptList(AoT_Core.T("$AoT_Smf_Title", "Adventurer card"), lines)
	Debug.Trace("[AoT] CardSmf: window lines=" + lines.Length + " answer=" + r)
	If r == -2
		Debug.Notification(AoT_Core.T("$AoT_Smf_Busy", "Another window is open; the card is below."))
		Return False
	EndIf
	Return True
EndFunction
