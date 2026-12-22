Scriptname AoT_PlayerGuild extends Quest
{Fase 19 etapa 11 (D560-D569): the player's own guild (definitions 1 to 4 and 16 of the design, O3, O12). The quest
AoT_PlayerGuildQuest of AdventurersOfTamriel_Guilds.esp (0x802) hosts the two things that need a form: the page that
names the guild (Panel/guildname.html, through Lodestone's WebUI bridge, the way AoT_RankingBoard opens the board) and
the one game-time timer of the deadline. Everything else is Global.
The save holds:
  aot_pg_name     the name; present = the guild exists
  aot_pg_members  FormList: the companions registered at the attendant (never the player)
  aot_pg_pts      the guild's ranking points (the same delta as the player's, definition 36)
  aot_pg_since    the game day it was founded
  aot_pg_day      the game day it fell below the minimum (absent = not below)
Members (O3): alive, IsPlayerTeammate, ActorTypeNPC, not commanded, and registered. The list is read at the hooks that
already exist (a hall entry, AoT_Guilds.Tally; a closed contract, AoT_Guilds.OnContractClosed): dead, dismissed or gone
leaves. Below the minimum: one warning, a game-time timer that fires twice (D1142, which revokes D207): the first at 24 hours before the deadline, which
warns, the second at the deadline, which disbands. aot_pg_days is 2 (48 hours);
back at the minimum cancels; expiring disbands (every aot_pg_* key deleted). The values live in guilds.json.}

String Property ViewId    = "AdventurersOfTamrielGuildName" AutoReadOnly
String Property ViewPath  = "AdventurersOfTamriel/guildname.html" AutoReadOnly
String Property FnPage    = "AoTOnGuildName" AutoReadOnly
String Property FnAction  = "AoTGuildNameAction" AutoReadOnly
String Property EvtAction = "AoT_GuildName_Action" AutoReadOnly
String Property FnLog     = "AoTGuildNameLog" AutoReadOnly
String Property EvtLog    = "AoT_GuildName_Log" AutoReadOnly
String Property EvtReady  = "LodestoneWebUIViewReady" AutoReadOnly
; the gates of the card (AoT_Card) and of the ranking board
Int Property WebUIMinVersion      = 1023000 AutoReadOnly
Int Property WebUIFocusMinVersion = 1022000 AutoReadOnly
Int Property EscCode = 1 AutoReadOnly
Float Property HelloSeconds    = 6.0 AutoReadOnly
Float Property WatchdogSeconds = 1.0 AutoReadOnly

Bool _founding = False       ; a founding waits for its name
Bool _waitDialogue = False   ; the page opens when the talk with the attendant is over
Bool _pending = False
Bool _visible = False
Bool _wanted = False
Bool _awaitingHello = False
Bool _payloadSent = False
Bool _closing = False

; ---------------------------------------------------------------------------
; Values and state (Global)
; ---------------------------------------------------------------------------

AoT_PlayerGuild Function Get() Global
	If !Game.IsPluginInstalled("AdventurersOfTamriel_Guilds.esp")
		Return None
	EndIf
	Return Game.GetFormFromFile(0x000802, "AdventurersOfTamriel_Guilds.esp") as AoT_PlayerGuild
EndFunction

Int Function Price() Global
	Return AoT_Guilds.DataInt("aot_pg_price", 1000)
EndFunction

Int Function MinRank() Global
	Return AoT_Guilds.DataInt("aot_pg_rank", 3)
EndFunction

Int Function Days() Global
	Return AoT_Guilds.DataInt("aot_pg_days", 2)
EndFunction

GlobalVariable Function NFFMax() Global
	{nwsFollowerMaxCount of Nether's Follower Framework, read without the plugin as a master; None without NFF.}
	If !Game.IsPluginInstalled("nwsFollowerFramework.esp")
		Return None
	EndIf
	Return Game.GetFormFromFile(0x38895D, "nwsFollowerFramework.esp") as GlobalVariable
EndFunction

String Function Manager() Global
	{D760: which follower manager is loaded. "nff" (NFFMax), else "plugin:<name>" for the first name of the list
	aot_pg_mgr_plugin of guilds.json that Game.IsPluginInstalled finds, else "dll:<name>" for the first name of
	aot_pg_mgr_dll that SKSE.GetPluginVersion knows (-1 = not loaded; the name is the one the DLL declares to SKSE),
	else "vanilla". The lists live in the data, so a new manager needs no recompile.}
	If NFFMax()
		Return "nff"
	EndIf
	String path = AoT_Guilds.DataPath()
	Int n = JsonUtil.StringListCount(path, "aot_pg_mgr_plugin")
	Int i = 0
	While i < n
		String esp = JsonUtil.StringListGet(path, "aot_pg_mgr_plugin", i)
		If esp != "" && Game.IsPluginInstalled(esp)
			Return "plugin:" + esp
		EndIf
		i += 1
	EndWhile
	n = JsonUtil.StringListCount(path, "aot_pg_mgr_dll")
	i = 0
	While i < n
		String dll = JsonUtil.StringListGet(path, "aot_pg_mgr_dll", i)
		If dll != "" && SKSE.GetPluginVersion(dll) != -1
			Return "dll:" + dll
		EndIf
		i += 1
	EndWhile
	Return "vanilla"
EndFunction

Int Function MinFor(String asManager) Global
	{With a manager aot_pg_min (3: the player and 2); vanilla aot_pg_min_nonff (2: the player and 1), because the vanilla
	system gives one human follower (D761).}
	If asManager == "vanilla"
		Return AoT_Guilds.DataInt("aot_pg_min_nonff", 2)
	EndIf
	Return AoT_Guilds.DataInt("aot_pg_min", 3)
EndFunction

Int Function Min() Global
	{The members a guild needs, the player counted, by the follower manager loaded (D760, D761). One log line says what
	was detected.}
	String m = Manager()
	Int v = MinFor(m)
	Debug.Trace("[AoT] PlayerGuild: manager=" + m + " min=" + v)
	Return v
EndFunction

Int Function Cap() Global
	{The most members a guild takes, the player counted: 1 + nwsFollowerMaxCount with NFF; 1 + aot_pg_max_followers
	with another manager (no other manager has a global we read, D762); the minimum without one. Never below the
	minimum.}
	String mgr = Manager()
	Int m = MinFor(mgr)
	Int c = m
	If mgr == "nff"
		GlobalVariable g = NFFMax()
		If g
			c = 1 + g.GetValueInt()
		EndIf
	ElseIf mgr != "vanilla"
		c = 1 + AoT_Guilds.DataInt("aot_pg_max_followers", 10)
	EndIf
	If c > m
		Return c
	EndIf
	Return m
EndFunction

Bool Function HasOwn() Global
	Return StorageUtil.GetStringValue(None, "aot_pg_name", "") != ""
EndFunction

String Function OwnName() Global
	Return StorageUtil.GetStringValue(None, "aot_pg_name", "")
EndFunction

Int Function OwnPoints() Global
	Return StorageUtil.GetIntValue(None, "aot_pg_pts", 0)
EndFunction

Int Function OwnMembers() Global
	{The player and the registered companions.}
	Return 1 + StorageUtil.FormListCount(None, "aot_pg_members")
EndFunction

; ---------------------------------------------------------------------------
; The facade (Fase 22 etapa 10, D1261): which guild the player is in, own or of the catalogue
; ---------------------------------------------------------------------------

Int Function OwnIdx() Global
	{D1261: the fixed index of the player's own guild, past the 31 entries of the catalogue (0 to 30). The own guild keeps
	its keys aot_pg_*; an index of the catalogue at or past this one is never joined (Join refuses it).}
	Return 31
EndFunction

Int Function JoinedIdx() Global
	{D1262: the catalogue guild the player joined (aot_pg_join, 1 to 30), -1 when none. A save without the key has none.}
	Return StorageUtil.GetIntValue(None, "aot_pg_join", -1)
EndFunction

Int Function Idx() Global
	{D1261: -1 in no guild; 1 to 30 a member of that NPC guild of the catalogue; OwnIdx() for the own guild. One guild at
	a time (D1263): with the own guild there is no joined one.}
	If HasOwn()
		Return OwnIdx()
	EndIf
	Int j = JoinedIdx()
	If j >= 1 && j < OwnIdx()
		Return j
	EndIf
	Return -1
EndFunction

Bool Function HasGuild() Global
	{Any guild, own or joined (the readers that only show it: card, board, ranking, the guild-only gate, D1269).}
	Return Idx() >= 0
EndFunction

Bool Function IsJoined() Global
	Int i = Idx()
	Return i >= 1 && i < OwnIdx()
EndFunction

String Function GuildName() Global
	Int i = Idx()
	If i == OwnIdx()
		Return OwnName()
	ElseIf i >= 1
		Return AoT_Guilds.GuildName(i)
	EndIf
	Return ""
EndFunction

Int Function Points() Global
	Int i = Idx()
	If i == OwnIdx()
		Return OwnPoints()
	ElseIf i >= 1
		Return AoT_Guilds.GuildPoints(i)
	EndIf
	Return 0
EndFunction

Int Function Members() Global
	{The own guild: the player and the registered companions. A joined one: its living hall adventurers and the player,
	an extra member (D1266).}
	Int i = Idx()
	If i == OwnIdx()
		Return OwnMembers()
	ElseIf i >= 1
		Return 1 + AoT_Guilds.GuildMembers(i)
	EndIf
	Return 0
EndFunction

Int Function Position() Global
	Int i = Idx()
	If i == OwnIdx()
		Return OwnPosition()
	ElseIf i >= 1
		Return AoT_Guilds.GuildPosition(i)
	EndIf
	Return 0
EndFunction

; ---------------------------------------------------------------------------
; The invitation and the affiliation (Fase 22 etapa 10, D1262 to D1272)
; The save holds, next to aot_pg_*:
;   aot_pg_join      the catalogue index of the guild joined (absent = none)
;   aot_pg_join_day  the game day it was joined
;   aot_pg_inv       the catalogue index of the guild that invites (absent = no open invitation)
;   aot_pg_inv_day   the game day the letter came
;   aot_pg_left      the catalogue index of the guild last left; aot_pg_left_day the game day
; The values (chance, days) live in guilds.json.
; ---------------------------------------------------------------------------

Int Function InvitedIdx() Global
	Return StorageUtil.GetIntValue(None, "aot_pg_inv", -1)
EndFunction

Int Function InvitePct() Global
	Return AoT_Guilds.DataInt("aot_pg_invite_pct", 15)
EndFunction

Int Function InviteDays() Global
	Return AoT_Guilds.DataInt("aot_pg_invite_days", 7)
EndFunction

Int Function LeaveDays() Global
	Return AoT_Guilds.DataInt("aot_pg_leave_days", 7)
EndFunction

Int Function RejoinDays() Global
	{D1265: the days a guild the player left stays out of the draw.}
	Return AoT_Guilds.DataInt("aot_pg_rejoin_days", 30)
EndFunction

Form Function Letter() Global
	{D1264: the invitation letter (AoT_GuildInviteLetter, a BOOK of AdventurersOfTamriel_Guilds.esp).}
	If !Game.IsPluginInstalled("AdventurersOfTamriel_Guilds.esp")
		Return None
	EndIf
	Return Game.GetFormFromFile(0x0008A5, "AdventurersOfTamriel_Guilds.esp")
EndFunction

Function _TakeLetter() Global
	Form f = Letter()
	Actor player = Game.GetPlayer()
	If f && player.GetItemCount(f) > 0
		player.RemoveItem(f, player.GetItemCount(f), True)
	EndIf
EndFunction

Function _ClearInvite(String asWhy) Global
	Int inv = InvitedIdx()
	If inv < 0
		Return
	EndIf
	StorageUtil.UnsetIntValue(None, "aot_pg_inv")
	StorageUtil.UnsetFloatValue(None, "aot_pg_inv_day")
	_TakeLetter()
	Debug.Trace("[AoT] PlayerGuild: invite closed why=" + asWhy + " guild=" + inv + ":" + AoT_Guilds.GuildName(inv))
EndFunction

Int Function JoinState() Global
	{AoT_PGJoin for the attendant's topics (D1267): 0 nothing; 1 an invitation is open; 2 a member of an NPC guild who may
	not leave yet; 3 one who may leave.}
	If IsJoined()
		If DaysJoined() >= LeaveDays()
			Return 3
		EndIf
		Return 2
	EndIf
	If InvitedIdx() >= 1 && !HasOwn()
		Return 1
	EndIf
	Return 0
EndFunction

Int Function DaysJoined() Global
	If !IsJoined()
		Return 0
	EndIf
	Return Math.Floor(Utility.GetCurrentGameTime() - StorageUtil.GetFloatValue(None, "aot_pg_join_day", Utility.GetCurrentGameTime()))
EndFunction

Function SyncJoinGlobal() Global
	{From AoT_Attendant.SyncGlobals: an invitation past its days closes, then AoT_PGJoin (0x8A6 of the guilds plugin) is
	set.}
	ExpireInvite("sync")
	If !Game.IsPluginInstalled("AdventurersOfTamriel_Guilds.esp")
		Return
	EndIf
	GlobalVariable g = Game.GetFormFromFile(0x0008A6, "AdventurersOfTamriel_Guilds.esp") as GlobalVariable
	If g
		g.SetValue(JoinState() as Float)
	EndIf
EndFunction

Function ExpireInvite(String asWhy) Global
	{D1264: an open invitation lasts aot_pg_invite_days game days, and closes with its letter when the guild left the
	board or turned rival.}
	Int inv = InvitedIdx()
	If inv < 0
		Return
	EndIf
	Float since = StorageUtil.GetFloatValue(None, "aot_pg_inv_day", 0.0)
	If Utility.GetCurrentGameTime() >= since + InviteDays() as Float
		_ClearInvite("expired at=" + asWhy)
	ElseIf AoT_Guilds.GuildState(inv) != 1 || AoT_Guilds.Relation(inv) == 3
		_ClearInvite("void at=" + asWhy + " state=" + AoT_Guilds.GuildState(inv) + " rel=" + AoT_Guilds.Relation(inv))
	EndIf
EndFunction

Bool Function CanBeInvited() Global
	Return AoT_Core.IsMember() && Idx() < 0 && InvitedIdx() < 0 && Get() != None
EndFunction

Bool Function InviteDraw(Int[] akGuilds, Int aiPeriods, String asWhy) Global
	{D1263, D1264: from AoT_Guilds.Tally once its periods ran: one draw per period (aot_pg_invite_pct), until one hits.
	Only an AoT member with no guild and no open invitation; the guild is a live NPC guild of the catalogue (never the
	Unregistered), neutral or ally, not the one left in the last aot_pg_rejoin_days days. The letter goes to the player
	(D1264). One log line per Tally that drew.}
	If aiPeriods <= 0 || !CanBeInvited()
		Return False
	EndIf
	Int pct = InvitePct()
	Int leftIdx = StorageUtil.GetIntValue(None, "aot_pg_left", -1)
	Float now = Utility.GetCurrentGameTime()
	If leftIdx >= 0 && now >= StorageUtil.GetFloatValue(None, "aot_pg_left_day", 0.0) + RejoinDays() as Float
		leftIdx = -1
	EndIf
	Int m = 0
	Int i = 1
	While i < akGuilds.Length && i < OwnIdx()
		Int rel = (akGuilds[i] / 8) % 8
		If AoT_Guilds._State(akGuilds[i]) == 1 && (rel == 1 || rel == 2) && i != leftIdx
			m += 1
		EndIf
		i += 1
	EndWhile
	String seen = ""
	Int hit = -1
	Int p = 0
	While p < aiPeriods && hit < 0 && m > 0
		Int roll = Utility.RandomInt(0, 99)
		seen += " " + roll
		If roll < pct
			Int r = Utility.RandomInt(0, m - 1)
			i = 1
			While i < akGuilds.Length && i < OwnIdx() && hit < 0
				Int rel2 = (akGuilds[i] / 8) % 8
				If AoT_Guilds._State(akGuilds[i]) == 1 && (rel2 == 1 || rel2 == 2) && i != leftIdx
					If r == 0
						hit = i
					EndIf
					r -= 1
				EndIf
				i += 1
			EndWhile
		EndIf
		p += 1
	EndWhile
	If hit < 0
		Debug.Trace("[AoT] PlayerGuild: invite draw why=" + asWhy + " periods=" + aiPeriods + " pct=" + pct + " candidates=" + m + " left=" + leftIdx + " rolls=[" + seen + " ] hit=0")
		Return False
	EndIf
	StorageUtil.SetIntValue(None, "aot_pg_inv", hit)
	StorageUtil.SetFloatValue(None, "aot_pg_inv_day", now)
	Form f = Letter()
	If f
		Game.GetPlayer().AddItem(f, 1, True)
	EndIf
	Debug.Trace("[AoT] PlayerGuild: invite draw why=" + asWhy + " periods=" + aiPeriods + " pct=" + pct + " candidates=" + m + " left=" + leftIdx + " rolls=[" + seen + " ] hit=1 guild=" + hit + ":" + AoT_Guilds.GuildName(hit) + " rel=" + (akGuilds[hit] / 8) % 8 + " letter=" + (f != None) + " days=" + InviteDays())
	Debug.Notification(AoT_Core.T1("$AoT_PG_InviteCame{}", "A courier brings you a letter: {} invites you to join them. Answer at the attendant of any hall.", AoT_Guilds.GuildName(hit)))
	Return True
EndFunction

Function AcceptInvite() Global
	{Action 42 (D1266): the player enters the inviting guild as an extra member (its adventurers stay as they are), and
	the guild turns ally.}
	ExpireInvite("accept")
	Int inv = InvitedIdx()
	If inv < 1 || inv >= OwnIdx() || HasOwn() || IsJoined()
		Debug.Trace("[AoT] PlayerGuild: accept refused inv=" + inv + " own=" + HasOwn() + " joined=" + JoinedIdx())
		Debug.Notification(AoT_Core.T("$AoT_PG_NoInvite", "There is no invitation to answer."))
		AoT_Attendant.SyncGlobals()
		Return
	EndIf
	If !AoT_Core._CanWrite()
		Debug.Trace("[AoT] PlayerGuild: accept refused why=write")
		Return
	EndIf
	Int rel0 = AoT_Guilds.Relation(inv)
	StorageUtil.SetIntValue(None, "aot_pg_join", inv)
	StorageUtil.SetFloatValue(None, "aot_pg_join_day", Utility.GetCurrentGameTime())
	StorageUtil.UnsetIntValue(None, "aot_pg_inv")
	StorageUtil.UnsetFloatValue(None, "aot_pg_inv_day")
	_TakeLetter()
	AoT_Guilds.SetRelation(inv, 2, "joined")
	Debug.Trace("[AoT] PlayerGuild: joined guild=" + inv + ":" + AoT_Guilds.GuildName(inv) + " rel=" + rel0 + "->" + AoT_Guilds.Relation(inv) + " pts=" + Points() + " position=" + Position() + " members=" + Members() + " day=" + Utility.GetCurrentGameTime())
	Debug.Notification(AoT_Core.T1("$AoT_PG_Joined{}", "You are now a member of {}.", AoT_Guilds.GuildName(inv)))
	; Fase 22 etapa 11 (D1284): the bonus of the guild's place
	AoT_GuildPerks.SyncPlayer("join")
	AoT_Attendant.SyncGlobals()
EndFunction

Function DeclineInvite() Global
	{Action 43 (D1266): the invitation closes, with no consequence.}
	Int inv = InvitedIdx()
	If inv >= 0
		String name = AoT_Guilds.GuildName(inv)
		_ClearInvite("declined")
		Debug.Notification(AoT_Core.T1("$AoT_PG_Declined{}", "You turned down the invitation of {}.", name))
	EndIf
	AoT_Attendant.SyncGlobals()
EndFunction

Function LeaveGuild() Global
	{Action 44 (D1268): leaving costs nothing, once aot_pg_leave_days game days have passed since joining; the guild goes
	back to neutral and stays out of the draw for aot_pg_rejoin_days.}
	If !IsJoined()
		AoT_Attendant.SyncGlobals()
		Return
	EndIf
	Int served = DaysJoined()
	If served < LeaveDays()
		Debug.Trace("[AoT] PlayerGuild: leave refused guild=" + JoinedIdx() + " days=" + served + " need=" + LeaveDays())
		Debug.Notification(AoT_Core.T1("$AoT_PG_LeaveWait{}", "A new member serves {} days before leaving.", "" + LeaveDays()))
		Return
	EndIf
	_Leave("left", True)
EndFunction

Function _Leave(String asWhy, Bool abNeutral) Global
	Int j = JoinedIdx()
	If j < 0
		Return
	EndIf
	String name = AoT_Guilds.GuildName(j)
	Int served = DaysJoined()
	StorageUtil.UnsetIntValue(None, "aot_pg_join")
	StorageUtil.UnsetFloatValue(None, "aot_pg_join_day")
	StorageUtil.SetIntValue(None, "aot_pg_left", j)
	StorageUtil.SetFloatValue(None, "aot_pg_left_day", Utility.GetCurrentGameTime())
	If abNeutral && AoT_Guilds.Relation(j) == 2
		AoT_Guilds.SetRelation(j, 1, "left")
	EndIf
	Debug.Trace("[AoT] PlayerGuild: left why=" + asWhy + " guild=" + j + ":" + name + " days=" + served + " rel=" + AoT_Guilds.Relation(j))
	If asWhy == "left"
		Debug.Notification(AoT_Core.T1("$AoT_PG_Left{}", "You are no longer a member of {}.", name))
	Else
		Debug.Notification(AoT_Core.T1("$AoT_PG_GuildGone{}", "{} has left the board. You are no longer a member.", name))
	EndIf
	; Fase 22 etapa 11 (D1284): no guild, no bonus
	AoT_GuildPerks.SyncPlayer("leave")
	AoT_Attendant.SyncGlobals()
EndFunction

Function GuildGone(Int[] akGuilds) Global
	{D1270: from AoT_Guilds.Tally after it wrote the board. Tally spares the joined guild; any other path that took it off
	the board takes the player out, with a notification.}
	Int j = JoinedIdx()
	If j < 1 || j >= akGuilds.Length
		Return
	EndIf
	If AoT_Guilds._State(akGuilds[j]) != 1
		_Leave("gone", False)
	EndIf
EndFunction

Bool Function IsCompanion(Actor akActor) Global
	{O3: alive, a teammate, a person (ActorTypeNPC), not a summon; never the player.}
	If !akActor || akActor == Game.GetPlayer() || akActor.IsDead() || !akActor.IsPlayerTeammate() || akActor.IsCommandedActor()
		Return False
	EndIf
	Return akActor.HasKeyword(Game.GetFormFromFile(0x013794, "Skyrim.esm") as Keyword)
EndFunction

Actor[] Function Present() Global
	{The companions with the player now (PO3 GetPlayerFollowers, then the test of O3).}
	Actor[] all = PO3_SKSEFunctions.GetPlayerFollowers()
	Int n = 0
	Int i = 0
	While i < all.Length
		If IsCompanion(all[i])
			n += 1
		EndIf
		i += 1
	EndWhile
	Actor[] out = PapyrusUtil.ActorArray(n)
	n = 0
	i = 0
	While i < all.Length
		If IsCompanion(all[i])
			out[n] = all[i]
			n += 1
		EndIf
		i += 1
	EndWhile
	Return out
EndFunction

Int Function OwnPosition() Global
	{1 + the live guilds with more points (a tie puts the player's guild above, as the player among the names, D553).}
	Int[] keys = AoT_Ranking.GuildKeys()
	Int pts = OwnPoints()
	Int pos = 1
	Int i = 0
	While i < keys.Length
		If keys[i] / 64 > pts
			pos += 1
		EndIf
		i += 1
	EndWhile
	Return pos
EndFunction

Int Function DaysLeft() Global
	{Whole days left before the guild is undone, 0 when it is not below the minimum.}
	Float day = StorageUtil.GetFloatValue(None, "aot_pg_day", -1.0)
	If day < 0.0 || !HasOwn()
		Return 0
	EndIf
	Int left = Math.Ceiling(day + Days() as Float - Utility.GetCurrentGameTime())
	If left < 0
		Return 0
	EndIf
	Return left
EndFunction

Int Function TalkState() Global
	{AoT_PGState for the attendant's topics: 2 has a guild; 1 may found it (member, rank, companions present; the gold is
	the topic's own condition); 0 neither; 3 a member of an NPC guild (D1263: the founding topic refuses, with its text).}
	If HasOwn()
		Return 2
	EndIf
	If IsJoined()
		Return 3
	EndIf
	If !Get() || !AoT_Core.IsMember() || AoT_Core.GetRank() < MinRank()
		Return 0
	EndIf
	If Present().Length < Min() - 1
		Return 0
	EndIf
	Return 1
EndFunction

String Function Refusal() Global
	{Why the player cannot found a guild now; empty when they can.}
	If !Get()
		Return "plugin"
	EndIf
	If !AoT_Core.IsMember()
		Return "member"
	EndIf
	If HasOwn()
		Return "has"
	EndIf
	If IsJoined()
		Return "joined"
	EndIf
	If AoT_Core.GetRank() < MinRank()
		Return "rank"
	EndIf
	If Game.GetPlayer().GetGoldAmount() < Price()
		Return "gold"
	EndIf
	Int have = Present().Length
	If have < Min() - 1
		Return "companions have=" + have + " need=" + (Min() - 1)
	EndIf
	Return ""
EndFunction

Function _Refuse(String asWhy) Global
	Debug.Trace("[AoT] PlayerGuild: refused why=" + asWhy + " rank=" + AoT_Core.GetRank() + " gold=" + Game.GetPlayer().GetGoldAmount() + " min=" + Min())
	If StringUtil.Find(asWhy, "companions") == 0
		; Fase 19 etapa T (D1051): one companion is said in the singular
		Int need = Min() - 1
		If need == 1
			Debug.Notification(AoT_Core.T("$AoT_PG_NeedCompanion", "You need one companion at your side to found a guild."))
		Else
			Debug.Notification(AoT_Core.T1("$AoT_PG_NeedCompanions{}", "You need {} companions at your side to found a guild.", "" + need))
		EndIf
	ElseIf asWhy == "rank"
		Debug.Notification(AoT_Core.T("$AoT_PG_NeedRank", "Only adventurers of rank C or higher may found a guild."))
	ElseIf asWhy == "gold"
		Debug.Notification(AoT_Core.T1("$AoT_PG_NeedGold{}", "Founding a guild costs {} gold.", "" + Price()))
	ElseIf asWhy == "has"
		; Fase 22 etapa 10 (D1263): the branch the refusal never had
		Debug.Notification(AoT_Core.T1("$AoT_PG_HasOwn{}", "You already lead {}.", OwnName()))
	ElseIf asWhy == "joined"
		; Fase 22 etapa 10 (D1263): one guild at a time
		Debug.Notification(AoT_Core.T1("$AoT_PG_InGuild{}", "You belong to {}. Leave it before founding a guild of your own.", GuildName()))
	EndIf
EndFunction

; ---------------------------------------------------------------------------
; The attendant's two actions (AoT_Attendant.RunAction 40 and 41)
; ---------------------------------------------------------------------------

Function Found() Global
	{Action 40: "I want to found my own guild." The gold is taken only when the guild is written, after the name.}
	String why = Refusal()
	If why != ""
		_Refuse(why)
		Return
	EndIf
	Get().BeginFound()
EndFunction

Function Register() Global
	{Action 41: "Register my companions." Clears the gone first, then writes the companions present up to the cap.}
	If !HasOwn()
		_Refuse("none")
		Return
	EndIf
	Check("register")
	Int cap = Cap()
	Actor[] fs = Present()
	Int added = 0
	Int full = 0
	Int i = 0
	While i < fs.Length
		If StorageUtil.FormListFind(None, "aot_pg_members", fs[i]) < 0
			If OwnMembers() < cap
				StorageUtil.FormListAdd(None, "aot_pg_members", fs[i], False)
				added += 1
			Else
				full = 1
			EndIf
		EndIf
		i += 1
	EndWhile
	Debug.Trace("[AoT] PlayerGuild: registered added=" + added + " full=" + full + " present=" + fs.Length + " members=" + OwnMembers() + " cap=" + cap)
	If OwnMembers() >= Min() && StorageUtil.GetFloatValue(None, "aot_pg_day", -1.0) >= 0.0
		_Cancel()
	EndIf
	If full == 1
		Debug.Notification(AoT_Core.T1("$AoT_PG_Full{}", "Your guild is full: {} members.", "" + cap))
	ElseIf added == 0
		; D1817: the topic showed and nobody new was left (a companion went away between the list and the click): the
		; book is not written again, and the player is told so
		Debug.Notification(AoT_Core.T("$AoT_PG_AllIn", "Everyone at your side is already in the guild's book."))
	Else
		Debug.Notification(AoT_Core.T2("$AoT_PG_Registered{}{}", "{} has {} members.", OwnName(), "" + OwnMembers()))
	EndIf
	AoT_Attendant.SyncGlobals()
EndFunction

Int Function NewCount() Global
	{D1816: the companions present (O3) not yet in the book of the own guild; 0 without an own guild.}
	If !HasOwn()
		Return 0
	EndIf
	Actor[] fs = Present()
	Int n = 0
	Int i = 0
	While i < fs.Length
		If StorageUtil.FormListFind(None, "aot_pg_members", fs[i]) < 0
			n += 1
		EndIf
		i += 1
	EndWhile
	Return n
EndFunction

Function SyncNewGlobal(String asWhy) Global
	{D1816: AoT_PGNew = NewCount(), the condition of the register topic. From SyncGlobals (asWhy "") and from the
	Dialogue Menu opening and closing (AoT_GuildVendorPlayerAlias), so a companion taken in a talk counts at the next.}
	Int n = NewCount()
	AoT_Attendant._SetGlobal("pgnew", n)
	If asWhy != ""
		AoT_Core.Log("[AoT] PlayerGuild: new=" + n + " by " + asWhy)
	EndIf
EndFunction

; ---------------------------------------------------------------------------
; The hooks: the list, the deadline, the points
; ---------------------------------------------------------------------------

Function Check(String asWhy) Global
	{From AoT_Guilds.Tally (a hall entry, the board), AoT_Guilds.OnContractClosed and the timer: the gone leave the list;
	below the minimum the deadline starts once; back at it, it stops; past it (the timer, or a hook when the timer did not
	run), the guild is undone.}
	If !HasOwn()
		Return
	EndIf
	Int removed = 0
	Int i = StorageUtil.FormListCount(None, "aot_pg_members") - 1
	While i >= 0
		Actor a = StorageUtil.FormListGet(None, "aot_pg_members", i) as Actor
		If !IsCompanion(a)
			StorageUtil.FormListRemoveAt(None, "aot_pg_members", i)
			removed += 1
		EndIf
		i -= 1
	EndWhile
	Int n = OwnMembers()
	Int need = Min()
	Float now = Utility.GetCurrentGameTime()
	Float day = StorageUtil.GetFloatValue(None, "aot_pg_day", -1.0)
	Debug.Trace("[AoT] PlayerGuild: check why=" + asWhy + " removed=" + removed + " members=" + n + " min=" + need)
	If n >= need
		If day >= 0.0
			_Cancel()
		EndIf
		Return
	EndIf
	If day < 0.0
		StorageUtil.SetFloatValue(None, "aot_pg_day", now)
		StorageUtil.UnsetIntValue(None, "aot_pg_warned")
		AoT_PlayerGuild q = Get()
		If q
			; D1142: the first shot at 24 hours before the deadline (the warning); a deadline of one day or less has none.
			Int firstHours = Days() * 24 - 24
			If firstHours <= 0
				StorageUtil.SetIntValue(None, "aot_pg_warned", 1)
				firstHours = Days() * 24
			EndIf
			q.RegisterForSingleUpdateGameTime(firstHours as Float)
		EndIf
		Debug.Trace("[AoT] PlayerGuild: below min members=" + n + " min=" + need + " day=" + now + " deadline=" + (now + Days() as Float) + " armed=" + (q != None))
		Debug.Notification(AoT_Core.T2("$AoT_PG_Below{}{}", "{} has too few members. Register more companions within {} hours, or it is undone.", OwnName(), "" + (Days() * 24)))
		Return
	EndIf
	If now + 0.001 >= day + Days() as Float
		String by = "hook"
		If asWhy == "timer"
			by = "timer"
		EndIf
		Disband("deadline", by)
		Return
	EndIf
	; D1142: inside the last 24 hours the warning is given once, from the timer or from any hook; the timer is then armed for what is left.
	Float remaining = day + Days() as Float - now
	If StorageUtil.GetIntValue(None, "aot_pg_warned", 0) == 0 && (remaining <= 1.001 || asWhy == "timer")
		StorageUtil.SetIntValue(None, "aot_pg_warned", 1)
		Int hoursLeft = Math.Ceiling(remaining * 24.0)
		Debug.Trace("[AoT] PlayerGuild: deadline warning hours=" + hoursLeft + " by=" + asWhy)
		Debug.Notification(AoT_Core.T2("$AoT_PG_Warn{}{}", "{} is about to be undone: {} hours left to register more companions.", OwnName(), "" + hoursLeft))
		AoT_PlayerGuild w = Get()
		If w
			w.RegisterForSingleUpdateGameTime(remaining * 24.0)
		EndIf
	EndIf
EndFunction

Function _Cancel() Global
	StorageUtil.UnsetFloatValue(None, "aot_pg_day")
	StorageUtil.UnsetIntValue(None, "aot_pg_warned")
	AoT_PlayerGuild q = Get()
	If q
		q.UnregisterForUpdateGameTime()
	EndIf
	Debug.Trace("[AoT] PlayerGuild: deadline cancelled members=" + OwnMembers())
	Debug.Notification(AoT_Core.T1("$AoT_PG_Safe{}", "{} has enough members again.", OwnName()))
EndFunction

Function Disband(String asWhy, String asBy) Global
	String name = OwnName()
	Int pts = OwnPoints()
	StorageUtil.UnsetStringValue(None, "aot_pg_name")
	StorageUtil.UnsetIntValue(None, "aot_pg_pts")
	StorageUtil.UnsetFloatValue(None, "aot_pg_day")
	StorageUtil.UnsetIntValue(None, "aot_pg_warned")
	StorageUtil.UnsetFloatValue(None, "aot_pg_since")
	StorageUtil.FormListClear(None, "aot_pg_members")
	AoT_PlayerGuild q = Get()
	If q
		q.UnregisterForUpdateGameTime()
	EndIf
	Debug.Trace("[AoT] PlayerGuild: disbanded why=" + asWhy + " by=" + asBy + " name=" + name + " pts=" + pts)
	Debug.Notification(AoT_Core.T1("$AoT_PG_Disbanded{}", "{} is no more.", name))
	; Fase 22 etapa 11 (D1284): no guild, no bonus
	AoT_GuildPerks.SyncPlayer("disband")
	AoT_Attendant.SyncGlobals()
EndFunction

Function Add(Int aiDelta) Global
	{O12, definition 36: what the player earns or loses goes to the guild too, floor 0. From AoT_Guilds._PlayerGuildAdd.}
	If aiDelta == 0
		Return
	EndIf
	If IsJoined()
		; Fase 22 etapa 10 (D1267): a member of an NPC guild adds to that guild's entry of the catalogue
		AoT_Guilds.AddGuildPoints(JoinedIdx(), aiDelta)
		Return
	EndIf
	If !HasOwn()
		Return
	EndIf
	Int pts = OwnPoints() + aiDelta
	If pts < 0
		pts = 0
	EndIf
	StorageUtil.SetIntValue(None, "aot_pg_pts", pts)
	Debug.Trace("[AoT] PlayerGuild: add delta=" + aiDelta + " pts=" + pts)
EndFunction

; ---------------------------------------------------------------------------
; Guild-only missions (Fase 19 etapa 12, D572 to D574)
; ---------------------------------------------------------------------------

Int Function GuildOnlyCap() Global
	{The guild-only quests that may run at once, offers counted (aot_guild_only_cap of missions.json).}
	Return JsonUtil.GetIntValue(AoT_ContractsCtl.MissionsPath(), "aot_guild_only_cap", 2)
EndFunction

FormList Function GuildOnlyList(Int aiIndex) Global
	{0 to 5: the guild-only board list of that band (aot_mis_guild_flst); 6: the master's guild-only requests
	(aot_req_guild_flst). None without the missions plugin or the key, or for a band with no guild-only mission.}
	String path = AoT_ContractsCtl.MissionsPath()
	String plug = AoT_ContractsCtl.MissionsPluginName()
	String listKey = "aot_mis_guild_flst"
	Int i = aiIndex
	If aiIndex == 6
		listKey = "aot_req_guild_flst"
		i = 0
	EndIf
	If i < 0 || !Game.IsPluginInstalled(plug) || JsonUtil.IntListCount(path, listKey) <= i
		Return None
	EndIf
	Int lid = JsonUtil.IntListGet(path, listKey, i)
	If lid <= 0
		Return None
	EndIf
	Return Game.GetFormFromFile(lid, plug) as FormList
EndFunction

Int Function GuildOnlyLive() Global
	{D572: the guild-only quests that run and have not ended - an offer on a board, a request the master gave, a contract
	taken (running, not stopping, below stage 100). An untaken offer counts, so the master and the board never put a
	third one in the player's reach.}
	Int live = 0
	Int k = 0
	While k <= 6
		FormList fl = GuildOnlyList(k)
		If fl
			Int n = fl.GetSize()
			Int i = 0
			While i < n
				Quest q = fl.GetAt(i) as Quest
				If q && q.IsRunning() && !q.IsStopping() && q.GetStage() < 100
					live += 1
				EndIf
				i += 1
			EndWhile
		EndIf
		k += 1
	EndWhile
	Return live
EndFunction

Int Function GuildOnlyOpen() Global
	{The open contracts of kind 2 in the ledger (aot_open), for the gate's log line.}
	Int n = StorageUtil.IntListCount(None, "aot_open")
	Int open2 = 0
	Int i = 0
	While i < n
		If AoT_Core.ContractKind(StorageUtil.IntListGet(None, "aot_open", i)) == 2
			open2 += 1
		EndIf
		i += 1
	EndWhile
	Return open2
EndFunction

Bool Function GuildOnlyGate(String asWho) Global
	{D572: the one gate of a guild-only offer, read by the master and by the board: the player has a guild and fewer
	guild-only quests run than the cap. D574: a guild disbanded with one open closes the gate; the open one goes on.}
	; Fase 22 etapa 10 (D1269): a member of an NPC guild passes too
	Bool guild = HasGuild()
	Int live = GuildOnlyLive()
	Int cap = GuildOnlyCap()
	Bool pass = guild && live < cap
	Debug.Trace("[AoT] GuildOnly: gate who=" + asWho + " guild=" + (guild as Int) + " live=" + live + " cap=" + cap + " open2=" + GuildOnlyOpen() + " pass=" + pass)
	Return pass
EndFunction

; ---------------------------------------------------------------------------
; What the card and the board read; the dump for the probe
; ---------------------------------------------------------------------------

String Function CardLines() Global
	{D566: always the four lines, empty without a guild, so a card drawn for another save loses the old one.}
	String eol = StringUtil.AsChar(10)
	If !HasGuild()
		Return "c_guild|" + eol + "c_guild_n|" + eol + "c_guild_pos|" + eol + "c_guild_left|" + eol
	EndIf
	If IsJoined()
		; Fase 22 etapa 10 (D1269): a joined guild shows its name, its members and its place; it has no cap and no deadline
		Return "c_guild|" + GuildName() + eol + "c_guild_n|" + Members() + eol + "c_guild_pos|" + Position() + eol + "c_guild_left|" + eol
	EndIf
	String left = ""
	If StorageUtil.GetFloatValue(None, "aot_pg_day", -1.0) >= 0.0
		left = "" + DaysLeft()
	EndIf
	Return "c_guild|" + OwnName() + eol + "c_guild_n|" + OwnMembers() + "/" + Cap() + eol + "c_guild_pos|" + OwnPosition() + eol + "c_guild_left|" + left + eol
EndFunction

Function DumpToLog(String asTag) Global
	String h = "[AoT] PlayerGuild: dump " + asTag + " "
	Debug.Trace(h + "idx=" + Idx() + " joined=" + JoinedIdx() + " join_day=" + StorageUtil.GetFloatValue(None, "aot_pg_join_day", -1.0) + " joinstate=" + JoinState() + " inv=" + InvitedIdx() + " inv_day=" + StorageUtil.GetFloatValue(None, "aot_pg_inv_day", -1.0) + " left=" + StorageUtil.GetIntValue(None, "aot_pg_left", -1) + " name=" + GuildName() + " pts=" + Points() + " position=" + Position() + " members=" + Members())
	If !HasOwn()
		Debug.Trace(h + "none state=" + TalkState() + " present=" + Present().Length + " min=" + Min() + " cap=" + Cap() + " nff=" + (NFFMax() != None) + " manager=" + Manager() + " rank=" + AoT_Core.GetRank() + " gold=" + Game.GetPlayer().GetGoldAmount())
		Return
	EndIf
	String names = ""
	Int i = 0
	Int n = StorageUtil.FormListCount(None, "aot_pg_members")
	While i < n
		Form f = StorageUtil.FormListGet(None, "aot_pg_members", i)
		If names != ""
			names += ","
		EndIf
		names += f
		i += 1
	EndWhile
	String deadline = ""
	Float day = StorageUtil.GetFloatValue(None, "aot_pg_day", -1.0)
	If day >= 0.0
		deadline = " day=" + day + " deadline=" + (day + Days() as Float) + " left=" + DaysLeft()
	EndIf
	Debug.Trace(h + "name=" + OwnName() + " pts=" + OwnPoints() + " position=" + OwnPosition() + " members=" + OwnMembers() + "/" + Cap() + " min=" + Min() + " nff=" + (NFFMax() != None) + " manager=" + Manager() + " since=" + StorageUtil.GetFloatValue(None, "aot_pg_since", -1.0) + " now=" + Utility.GetCurrentGameTime() + deadline + " list=[" + names + "]")
EndFunction

; ---------------------------------------------------------------------------
; The founding: the name page (or the fixed list), then the guild is written
; ---------------------------------------------------------------------------

Bool Function CanUsePanel()
	If Lodestone.GetVersion() < WebUIFocusMinVersion || Lodestone.GetVersion() < WebUIMinVersion
		Return False
	EndIf
	If !Lodestone.WebUIAvailable()
		Return False
	EndIf
	Return Lodestone.WebUIHasCapability("view-focus")
EndFunction

Function BeginFound()
	If _founding
		Debug.Trace("[AoT] PlayerGuild: found already waiting for a name")
		Return
	EndIf
	_founding = True
	RegisterForModEvent(EvtAction, "OnNameAction")
	If !CanUsePanel()
		Plain("no panel")
		Return
	EndIf
	; the topic says Goodbye: the page opens once the talk is over (register first, then look)
	RegisterForMenu("Dialogue Menu")
	If UI.IsMenuOpen("Dialogue Menu")
		_waitDialogue = True
		Debug.Trace("[AoT] PlayerGuild: found waits for the talk to end")
		Return
	EndIf
	UnregisterForMenu("Dialogue Menu")
	Open()
EndFunction

Event OnMenuClose(String asMenuName)
	If asMenuName != "Dialogue Menu" || !_waitDialogue
		Return
	EndIf
	_waitDialogue = False
	UnregisterForMenu("Dialogue Menu")
	If _founding
		Open()
	EndIf
EndEvent

Function Plain(String asWhy)
	{No panel, or the page failed: a name of the fixed list (aot_pg_names), told by a notification.}
	String path = AoT_Guilds.DataPath()
	Int n = JsonUtil.StringListCount(path, "aot_pg_names")
	If n <= 0
		_founding = False
		Debug.Trace("[AoT] PlayerGuild: no name list in " + path)
		Return
	EndIf
	Int i = Utility.RandomInt(0, n - 1)
	Debug.Trace("[AoT] PlayerGuild: plain why=" + asWhy + " pick=" + i)
	Complete(JsonUtil.StringListGet(path, "aot_pg_names", i), "plain")
EndFunction

Function Complete(String asName, String asBy)
	If !_founding
		Return
	EndIf
	_founding = False
	String why = Refusal()
	If why != ""
		_Refuse(why)
		Return
	EndIf
	If !AoT_Core._CanWrite()
		Debug.Trace("[AoT] PlayerGuild: refused why=write")
		Return
	EndIf
	Actor player = Game.GetPlayer()
	Int price = Price()
	Int before = player.GetGoldAmount()
	player.RemoveItem(Game.GetForm(0x0000000F) as MiscObject, price)
	StorageUtil.FormListClear(None, "aot_pg_members")
	StorageUtil.SetStringValue(None, "aot_pg_name", asName)
	StorageUtil.SetIntValue(None, "aot_pg_pts", 0)
	StorageUtil.SetFloatValue(None, "aot_pg_since", Utility.GetCurrentGameTime())
	StorageUtil.UnsetFloatValue(None, "aot_pg_day")
	StorageUtil.UnsetIntValue(None, "aot_pg_warned")
	Int cap = Cap()
	Actor[] fs = Present()
	Int i = 0
	While i < fs.Length && OwnMembers() < cap
		StorageUtil.FormListAdd(None, "aot_pg_members", fs[i], False)
		i += 1
	EndWhile
	Debug.Trace("[AoT] PlayerGuild: founded name=" + asName + " by=" + asBy + " members=" + OwnMembers() + " cap=" + cap + " price=" + price + " gold " + before + " -> " + player.GetGoldAmount())
	Debug.Notification(AoT_Core.T1("$AoT_PG_Founded{}", "{} is registered with the guild.", asName))
	; Fase 22 etapa 11 (D1284): the bonus of the new guild's place
	AoT_GuildPerks.SyncPlayer("found")
	; Fase 22 etapa 10 (D1263): founding closes an open invitation
	_ClearInvite("founded")
	AoT_Attendant.SyncGlobals()
EndFunction

Function Cancel(String asWhy)
	If !_founding
		Return
	EndIf
	_founding = False
	_waitDialogue = False
	Debug.Trace("[AoT] PlayerGuild: found cancelled why=" + asWhy)
EndFunction

String Function CleanName(String asText) Global
	{The typed name, trimmed; empty when it cannot be written into a payload line or is too long.}
	String s = asText
	While StringUtil.GetLength(s) > 0 && StringUtil.GetNthChar(s, 0) == " "
		s = StringUtil.Substring(s, 1)
	EndWhile
	While StringUtil.GetLength(s) > 0 && StringUtil.GetNthChar(s, StringUtil.GetLength(s) - 1) == " "
		s = StringUtil.Substring(s, 0, StringUtil.GetLength(s) - 1)
	EndWhile
	Int n = StringUtil.GetLength(s)
	If n == 0 || n > AoT_Guilds.DataInt("aot_pg_name_max", 32)
		Return ""
	EndIf
	If StringUtil.Find(s, "|") >= 0 || StringUtil.Find(s, StringUtil.AsChar(10)) >= 0 || StringUtil.Find(s, StringUtil.AsChar(13)) >= 0 || StringUtil.Find(s, StringUtil.AsChar(34)) >= 0 || StringUtil.Find(s, "\\") >= 0
		Return ""
	EndIf
	Return s
EndFunction

; ---------------------------------------------------------------------------
; The page (the ranking board's order: create, ready, show, payload, the focus after the page's "ready", watchdog)
; ---------------------------------------------------------------------------

Function Open()
	If _visible || _awaitingHello || _closing
		Return
	EndIf
	If Lodestone.WebUIIsViewReady(ViewId) && Lodestone.WebUIIsViewVisible(ViewId)
		Lodestone.WebUIClearFocus(ViewId)
		Lodestone.WebUIHide(ViewId)
	EndIf
	_wanted = True
	If Lodestone.WebUIIsViewReady(ViewId)
		Listen()
		OpenNow()
		Return
	EndIf
	If _pending
		Return
	EndIf
	RegisterForModEvent(EvtReady, "OnNameReady")
	_pending = True
	RegisterForSingleUpdate(HelloSeconds)
	If !Lodestone.WebUICreateView(ViewId, ViewPath)
		_pending = False
		_wanted = False
		UnregisterForUpdate()
		Debug.Trace("[AoT] PlayerGuild: WebUICreateView refused " + ViewPath)
		Plain("refused")
		Return
	EndIf
	Debug.Trace("[AoT] PlayerGuild: WebUICreateView accepted " + ViewPath)
EndFunction

Function Listen()
	RegisterForModEvent(EvtAction, "OnNameAction")
	RegisterForModEvent(EvtLog, "OnNameLog")
	Lodestone.WebUIRegisterListener(ViewId, FnAction, EvtAction)
	Lodestone.WebUIRegisterListener(ViewId, FnLog, EvtLog)
EndFunction

Event OnNameReady(String asEvent, String asViewId, Float afNum, Form akSender)
	If asViewId != ViewId || !_pending
		Return
	EndIf
	_pending = False
	Listen()
	If !_wanted
		Return
	EndIf
	OpenNow()
EndEvent

String Function Payload()
	String eol = StringUtil.AsChar(10)
	String path = AoT_Guilds.DataPath()
	String text = "r_lang|" + AoT_Card.PanelLang() + eol
	text += "max|" + AoT_Guilds.DataInt("aot_pg_name_max", 32) + eol
	text += "price|" + Price() + eol
	text += "members|" + (1 + Present().Length) + "|" + Cap() + eol
	Int n = JsonUtil.StringListCount(path, "aot_pg_names")
	Int i = 0
	While i < n
		text += "name|" + i + "|" + JsonUtil.StringListGet(path, "aot_pg_names", i) + eol
		i += 1
	EndWhile
	Return text
EndFunction

Function OpenNow()
	_awaitingHello = True
	_payloadSent = False
	RegisterForKey(EscCode)
	RegisterForSingleUpdate(HelloSeconds)
	Lodestone.WebUIShow(ViewId)
	_visible = True
	String text = Payload()
	Debug.Trace("[AoT] PlayerGuild: payload " + PapyrusUtil.StringJoin(PapyrusUtil.StringSplit(text, StringUtil.AsChar(10)), " ~ "))
	Lodestone.WebUICall(ViewId, FnPage, text)
	_payloadSent = True
EndFunction

Event OnNameAction(String asEvent, String asAction, Float afNum, Form akSender)
	Action(Unwrap(asAction))
EndEvent

Event OnNameLog(String asEvent, String asText, Float afNum, Form akSender)
	If !_visible && !_awaitingHello
		Return
	EndIf
	Debug.Trace("[AoT] PlayerGuild page: " + Unwrap(asText))
EndEvent

String Function Unwrap(String asRaw) Global
	{The bridge may hand the page's word back in JSON quotes (as AoT_RankingBoard.Unwrap, which is not Global).}
	Int n = StringUtil.GetLength(asRaw)
	If n < 2
		Return asRaw
	EndIf
	String quote = StringUtil.AsChar(34)
	If StringUtil.GetNthChar(asRaw, 0) != quote || StringUtil.GetNthChar(asRaw, n - 1) != quote
		Return asRaw
	EndIf
	Return StringUtil.Substring(asRaw, 1, n - 2)
EndFunction

Function Action(String asAction)
	{The page's words: "ready-..", "esc", "close", "name|<text>", "pick|<index>". The probe sends the same mod event.}
	If StringUtil.Find(asAction, "ready") == 0
		If !_awaitingHello || !_payloadSent
			Return
		EndIf
		_awaitingHello = False
		If !Lodestone.WebUIFocusView(ViewId)
			Debug.Trace("[AoT] PlayerGuild: WebUIFocusView refused")
			Close("focus refused")
			Plain("focus refused")
			Return
		EndIf
		Debug.Trace("[AoT] PlayerGuild: page said " + asAction + ", focus taken")
		RegisterForSingleUpdate(WatchdogSeconds)
		Return
	EndIf
	If !_founding
		Debug.Trace("[AoT] PlayerGuild: page word with no founding: " + asAction)
		Return
	EndIf
	If asAction == "esc" || asAction == "close"
		Close(asAction)
		Cancel(asAction)
		Return
	EndIf
	If StringUtil.Find(asAction, "name|") == 0
		String name = CleanName(StringUtil.Substring(asAction, 5))
		If name == ""
			Debug.Trace("[AoT] PlayerGuild: name refused: " + asAction)
			If _visible
				Lodestone.WebUICall(ViewId, FnPage, "bad|1")
			EndIf
			Return
		EndIf
		Close("name")
		Complete(name, "typed")
		Return
	EndIf
	If StringUtil.Find(asAction, "pick|") == 0
		Int i = StringUtil.Substring(asAction, 5) as Int
		String path = AoT_Guilds.DataPath()
		If i < 0 || i >= JsonUtil.StringListCount(path, "aot_pg_names")
			Debug.Trace("[AoT] PlayerGuild: pick out of the list: " + asAction)
			Return
		EndIf
		Close("pick")
		Complete(JsonUtil.StringListGet(path, "aot_pg_names", i), "list " + i)
	EndIf
EndFunction

Event OnKeyDown(Int aiKeyCode)
	If aiKeyCode != EscCode
		Return
	EndIf
	If _visible || _awaitingHello
		Close("esc")
		Cancel("esc")
	Else
		UnregisterForKey(EscCode)
	EndIf
EndEvent

Function Close(String asVia)
	If _closing
		Return
	EndIf
	_closing = True
	Bool had = _visible || _awaitingHello
	_wanted = False
	_awaitingHello = False
	UnregisterForKey(EscCode)
	UnregisterForUpdate()
	If _visible
		Lodestone.WebUIClearFocus(ViewId)
		Lodestone.WebUIHide(ViewId)
		_visible = False
	EndIf
	If had
		Debug.Trace("[AoT] PlayerGuild: closed by " + asVia)
	EndIf
	_closing = False
EndFunction

Event OnUpdate()
	If _pending
		_pending = False
		_wanted = False
		Debug.Trace("[AoT] PlayerGuild: view not ready in time")
		Plain("view timeout")
		Return
	EndIf
	If _awaitingHello
		Debug.Trace("[AoT] PlayerGuild: page did not answer in " + HelloSeconds + " s; focus NOT taken")
		Close("hello timeout")
		Plain("hello timeout")
		Return
	EndIf
	If !_visible
		Return
	EndIf
	If Lodestone.WebUIIsViewFocused(ViewId)
		RegisterForSingleUpdate(WatchdogSeconds)
		Return
	EndIf
	; Lost the focus (panic key, load, a pausing menu): the founding is called off, nothing paid.
	Close("watchdog")
	Cancel("watchdog")
EndEvent

Event OnUpdateGameTime()
	{The deadline timer (D1142, revokes D207): armed at the fall below the minimum for 24 h before the deadline, then once more by the warning, for the deadline itself.}
	Check("timer")
EndEvent
