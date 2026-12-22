Scriptname AoT_GuildPage extends Quest
{Fase 22 etapa 12 (D1301 to D1315): the guild page (Panel/guild.html), through Lodestone's WebUI bridge, the way
AoT_RankingBoard opens the board: create, wait for the view, show, send the payload, take the focus only after the
page's "ready", a watchdog that closes on a lost focus; Esc and the page's close button close it. The quest
AoT_GuildPageQuest of AdventurersOfTamriel_Guilds.esp (0x8BF) hosts it. Two ways in: the attendant's topic (action 45,
the page waits for the talk to end) and the button on the player's guild in the ranking board.
Three states, by AoT_PlayerGuild.Idx(): the own guild, an NPC guild the player joined, no guild. The page reads; its
two actions are the ones that already exist (AoT_PlayerGuild.Disband for the own guild, AoT_PlayerGuild.LeaveGuild for
a joined guild at JoinState 3), each confirmed on the page in two steps and checked again here.}

String Property ViewId    = "AdventurersOfTamrielGuild" AutoReadOnly
String Property ViewPath  = "AdventurersOfTamriel/guild.html" AutoReadOnly
String Property FnPage    = "AoTOnGuild" AutoReadOnly
String Property FnAction  = "AoTGuildAction" AutoReadOnly
String Property EvtAction = "AoT_WebUIGuildAction" AutoReadOnly
String Property FnLog     = "AoTGuildLog" AutoReadOnly
String Property EvtLog    = "AoT_WebUIGuildLog" AutoReadOnly
String Property EvtReady  = "LodestoneWebUIViewReady" AutoReadOnly
; the gates of the card and of the board
Int Property WebUIMinVersion      = 1023000 AutoReadOnly
Int Property WebUIFocusMinVersion = 1022000 AutoReadOnly
Int Property EscCode = 1 AutoReadOnly
; D1818: this page's bit in the DLL's Esc guard
Int Property EscGuardBit = 4 AutoReadOnly
; D1822: the bridge gives the focus back a moment after the hide (the card's RetakeSettle)
Float Property TabSettle = 0.25 AutoReadOnly
Float Property HelloSeconds    = 6.0 AutoReadOnly
Float Property WatchdogSeconds = 1.0 AutoReadOnly

Bool _pending = False
Bool _visible = False
Bool _wanted = False
Bool _awaitingHello = False
Bool _payloadSent = False
Bool _closing = False
Bool _waitDialogue = False
String _by = ""

AoT_GuildPage Function Get() Global
	If !Game.IsPluginInstalled("AdventurersOfTamriel_Guilds.esp")
		Return None
	EndIf
	Return Game.GetFormFromFile(0x0008BF, "AdventurersOfTamriel_Guilds.esp") as AoT_GuildPage
EndFunction

Function OpenFrom(String asBy) Global
	{The one entry: "talk" (AoT_Attendant.RunAction 45), "board" (the ranking board's button) or "portrait" (the Guild
	tab of the portrait page, D1821).}
	AoT_GuildPage p = Get()
	If !p
		Debug.Trace("[AoT] GuildPage: no host quest by=" + asBy)
		Return
	EndIf
	p.Begin(asBy)
EndFunction

; ---------------------------------------------------------------------------
; The payload (D1303 to D1309)
; ---------------------------------------------------------------------------

String Function HoldOfLocation(Location akLoc) Global
	{D1305: the hold of a location, as the key of halls.json (Whiterun, Markarth, ...): the location and its parents
	(PO3 GetParentLocation), up to eight steps, against the nine hold locations of Skyrim.esm. "" when none matches.}
	Location l = akLoc
	Int steps = 0
	While l && steps < 8
		Int id = l.GetFormID()
		If id == 0x016772
			Return "Whiterun" ; not-text: a hold key, the page shows hold.<key> (D1305)
		ElseIf id == 0x016769
			Return "Markarth" ; not-text: a hold key, the page shows hold.<key> (D1305)
		ElseIf id == 0x01676A
			Return "Windhelm" ; not-text: a hold key, the page shows hold.<key> (D1305)
		ElseIf id == 0x01676D
			Return "Dawnstar" ; not-text: a hold key, the page shows hold.<key> (D1305)
		ElseIf id == 0x01676C
			Return "Riften" ; not-text: a hold key, the page shows hold.<key> (D1305)
		ElseIf id == 0x01676B
			Return "Winterhold" ; not-text: a hold key, the page shows hold.<key> (D1305)
		ElseIf id == 0x01676E
			Return "Morthal" ; not-text: a hold key, the page shows hold.<key> (D1305)
		ElseIf id == 0x016770
			Return "Solitude" ; not-text: a hold key, the page shows hold.<key> (D1305)
		ElseIf id == 0x01676F
			Return "Falkreath" ; not-text: a hold key, the page shows hold.<key> (D1305)
		EndIf
		l = PO3_SKSEFunctions.GetParentLocation(l)
		steps += 1
	EndWhile
	Return ""
EndFunction

String Function GuildHold(Int aiGuild) Global
	{D1304: the crest of a guild. The own guild: the hold where the player joined AoT (aot_join_hold, the card's crest).
	A guild of the catalogue: the hold most of its named adventurers come from (aot_rkn_hold), the first in the list
	on a tie; "" when it has none.}
	If aiGuild == AoT_PlayerGuild.OwnIdx()
		Return StorageUtil.GetStringValue(None, "aot_join_hold", "")
	EndIf
	String path = AoT_Guilds.DataPath()
	Int n = JsonUtil.IntListCount(path, "aot_rkn_guild")
	Int[] count = new Int[9]
	String[] keys = new String[9]
	Int used = 0
	Int i = 0
	While i < n
		If JsonUtil.IntListGet(path, "aot_rkn_guild", i) == aiGuild
			String h = JsonUtil.StringListGet(path, "aot_rkn_hold", i)
			If h != ""
				Int k = keys.Find(h)
				If k < 0 && used < 9
					keys[used] = h
					k = used
					used += 1
				EndIf
				If k >= 0
					count[k] = count[k] + 1
				EndIf
			EndIf
		EndIf
		i += 1
	EndWhile
	String best = ""
	Int top = 0
	i = 0
	While i < used
		If count[i] > top
			top = count[i]
			best = keys[i]
		EndIf
		i += 1
	EndWhile
	Return best
EndFunction

Int Function DaysSince(Float afDay) Global
	If afDay < 0.0
		Return 0
	EndIf
	Int d = Math.Floor(Utility.GetCurrentGameTime() - afDay)
	If d < 0
		Return 0
	EndIf
	Return d
EndFunction

String Function GainLines(Int aiIdx) Global
	{D1307, D1308: the bonus, the allowance and the protection of the guild aiIdx, each with its own switch.}
	String eol = StringUtil.AsChar(10)
	Int pos = AoT_GuildPerks.BoardPosition(aiIdx)
	; the bonus: on=0 the settings page turned it off; list = the abilities the place gives, "key=value;..."
	String list = ""
	Int c = AoT_GuildPerks.CountFor(AoT_PlayerGuild.Position())
	Int i = 0
	While i < c
		If list != ""
			list += ";"
		EndIf
		list += JsonUtil.StringListGet(AoT_GuildPerks.DataPath(), "aot_gbonus_key", i) + "=" + AoT_GuildPerks.DataAt("aot_gbonus_value", i, 0)
		i += 1
	EndWhile
	String text = "b|on=" + (AoT_GuildPerks.BonusOn() as Int) + "|n=" + c + "|top=" + AoT_GuildPerks.Top() + "|list=" + list + eol
	; the allowance: gold of one month at this place with the slider, and the days to the next month boundary
	Int pct = AoT_GuildPerks.AllowancePct()
	Int days = AoT_GuildPerks.DataInt("aot_allow_days", 30)
	If days < 1
		days = 1
	EndIf
	Float start = AoT_GuildPerks.StartDay()
	Float last = start
	If StorageUtil.GetIntValue(None, "aot_pg_allow_idx", -1) == aiIdx && StorageUtil.GetFloatValue(None, "aot_pg_allow_start", -1.0) == start
		last = StorageUtil.GetFloatValue(None, "aot_pg_allow_day", start)
	EndIf
	Int nextIn = -1
	If start >= 0.0
		nextIn = Math.Ceiling(last + days as Float - Utility.GetCurrentGameTime())
		If nextIn < 0
			nextIn = 0
		EndIf
	EndIf
	Int gold = (AoT_GuildPerks.AllowanceFor(AoT_PlayerGuild.Position()) * pct) / 100
	text += "a|on=" + ((pct > 0) as Int) + "|pct=" + pct + "|gold=" + gold + "|next=" + nextIn + "|days=" + days + eol
	; the protection: the allies come only with a rival group, so the rivals' slider at 0 turns it off too
	text += "p|on=" + ((AoT_Rivals.OptPct() > 0) as Int) + "|chance=" + AoT_GuildPerks.AllyChance(pos) + "|n=" + AoT_GuildPerks.AllyCount(pos) + eol
	Return text
EndFunction

String Function Payload() Global
	{D1303: one line per fact, "kind|name=value|...". r_lang; st (own, joined, none); g (the guild); m (one per
	registered member of the own guild); b, a, p (the gains); inv (an open invitation); f (what founding needs).}
	String eol = StringUtil.AsChar(10)
	String text = "r_lang|" + AoT_Card.PanelLang() + eol
	Int idx = AoT_PlayerGuild.Idx()
	If idx == AoT_PlayerGuild.OwnIdx()
		text += "st|own" + eol
		String left = ""
		If StorageUtil.GetFloatValue(None, "aot_pg_day", -1.0) >= 0.0
			left = "" + AoT_PlayerGuild.DaysLeft()
		EndIf
		text += "g|name=" + AoT_PlayerGuild.OwnName() + "|hold=" + GuildHold(idx) + "|pos=" + AoT_PlayerGuild.OwnPosition() + "|pts=" + AoT_PlayerGuild.OwnPoints() + "|n=" + AoT_PlayerGuild.OwnMembers() + "|days=" + DaysSince(StorageUtil.GetFloatValue(None, "aot_pg_since", -1.0)) + "|min=" + AoT_PlayerGuild.Min() + "|cap=" + AoT_PlayerGuild.Cap() + "|mgr=" + AoT_PlayerGuild.Manager() + "|left=" + left + "|go=" + AoT_PlayerGuild.GuildOnlyLive() + "|gocap=" + AoT_PlayerGuild.GuildOnlyCap() + eol
		; D1306: the registered members as the list holds them now; the dead stay until a hook clears them (Check)
		Actor[] here = AoT_PlayerGuild.Present()
		Int n = StorageUtil.FormListCount(None, "aot_pg_members")
		Int i = 0
		While i < n
			Actor a = StorageUtil.FormListGet(None, "aot_pg_members", i) as Actor
			If a
				Int dead = a.IsDead() as Int
				Int there = (here.Find(a) >= 0) as Int
				text += "m|name=" + a.GetDisplayName() + "|lvl=" + a.GetLevel() + "|hold=" + HoldOfLocation(a.GetEditorLocation()) + "|dead=" + dead + "|here=" + there + eol
			EndIf
			i += 1
		EndWhile
		text += GainLines(idx)
	ElseIf idx >= 1
		text += "st|joined" + eol
		Int served = AoT_PlayerGuild.DaysJoined()
		Int wait = AoT_PlayerGuild.LeaveDays() - served
		If wait < 0
			wait = 0
		EndIf
		text += "g|name=" + AoT_PlayerGuild.GuildName() + "|hold=" + GuildHold(idx) + "|pos=" + AoT_PlayerGuild.Position() + "|pts=" + AoT_PlayerGuild.Points() + "|n=" + AoT_PlayerGuild.Members() + "|days=" + served + "|wait=" + wait + "|js=" + AoT_PlayerGuild.JoinState() + "|go=" + AoT_PlayerGuild.GuildOnlyLive() + "|gocap=" + AoT_PlayerGuild.GuildOnlyCap() + eol
		text += GainLines(idx)
	Else
		text += "st|none" + eol
		AoT_PlayerGuild.ExpireInvite("page")
		Int inv = AoT_PlayerGuild.InvitedIdx()
		If inv >= 1
			Float since = StorageUtil.GetFloatValue(None, "aot_pg_inv_day", Utility.GetCurrentGameTime())
			Int dl = Math.Ceiling(since + AoT_PlayerGuild.InviteDays() as Float - Utility.GetCurrentGameTime())
			If dl < 0
				dl = 0
			EndIf
			text += "inv|name=" + AoT_Guilds.GuildName(inv) + "|days=" + dl + eol
		EndIf
		text += "f|member=" + (AoT_Core.IsMember() as Int) + "|rank=" + AoT_Ranking.Letter(AoT_PlayerGuild.MinRank()) + "|mine=" + AoT_Ranking.Letter(AoT_Core.GetRank()) + "|ok=" + ((AoT_Core.GetRank() >= AoT_PlayerGuild.MinRank()) as Int) + "|price=" + AoT_PlayerGuild.Price() + "|need=" + (AoT_PlayerGuild.Min() - 1) + "|pct=" + AoT_PlayerGuild.InvitePct() + eol
	EndIf
	Return text
EndFunction

; ---------------------------------------------------------------------------
; Opening (the board's order)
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

Function NoPanel(String asWhy)
	{D1310: no panel, a refused view or a page that does not answer: one notice, the log says why.}
	Debug.Trace("[AoT] GuildPage: plain why=" + asWhy + " by=" + _by)
	Debug.Notification(AoT_Core.T("$AoT_GPage_NoPanel", "The guild page needs Prisma UI or Magelight UI."))
EndFunction

Function Begin(String asBy)
	_by = asBy
	Debug.Trace("[AoT] GuildPage: open by=" + asBy + " idx=" + AoT_PlayerGuild.Idx() + " pending=" + _pending + " visible=" + _visible)
	If !CanUsePanel()
		NoPanel("no panel")
		Return
	EndIf
	; the topic says Goodbye: the page opens once the talk is over (register first, then look), as the name page
	RegisterForMenu("Dialogue Menu")
	If UI.IsMenuOpen("Dialogue Menu")
		_waitDialogue = True
		Debug.Trace("[AoT] GuildPage: waits for the talk to end")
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
	Open()
EndEvent

Function Open()
	If _visible || _awaitingHello || _closing
		Return
	EndIf
	; An orphan from before a load: the view outlives the flags.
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
	RegisterForModEvent(EvtReady, "OnGuildReady")
	_pending = True
	RegisterForSingleUpdate(HelloSeconds)
	If !Lodestone.WebUICreateView(ViewId, ViewPath)
		_pending = False
		_wanted = False
		UnregisterForUpdate()
		Debug.Trace("[AoT] GuildPage: WebUICreateView refused " + ViewPath)
		NoPanel("refused")
		Return
	EndIf
	Debug.Trace("[AoT] GuildPage: WebUICreateView accepted " + ViewPath)
EndFunction

Function Listen()
	RegisterForModEvent(EvtAction, "OnGuildAction")
	RegisterForModEvent(EvtLog, "OnGuildLog")
	Lodestone.WebUIRegisterListener(ViewId, FnAction, EvtAction)
	Lodestone.WebUIRegisterListener(ViewId, FnLog, EvtLog)
EndFunction

Event OnGuildReady(String asEvent, String asViewId, Float afNum, Form akSender)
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

Function SendPayload(String asWhy)
	String text = Payload()
	; D1822: opened from the portrait page, the page shows the two tabs (Portrait goes back there)
	If _by == "portrait"
		text += "tabs|1" + StringUtil.AsChar(10)
	EndIf
	; Always on: one per opening and per action, so a bench can compare it with AoT_PlayerGuild.DumpToLog
	Debug.Trace("[AoT] GuildPage: payload why=" + asWhy + " " + PapyrusUtil.StringJoin(PapyrusUtil.StringSplit(text, StringUtil.AsChar(10)), " ~ "))
	Lodestone.WebUICall(ViewId, FnPage, text)
EndFunction

Function OpenNow()
	{Show, payload, and the focus only after the page's "ready" (the card's order, D103).}
	_awaitingHello = True
	_payloadSent = False
	EscArm()
	RegisterForSingleUpdate(HelloSeconds)
	Lodestone.WebUIShow(ViewId)
	_visible = True
	SendPayload("open " + _by)
	_payloadSent = True
EndFunction

Event OnGuildAction(String asEvent, String asAction, Float afNum, Form akSender)
	Action(AoT_PlayerGuild.Unwrap(asAction))
EndEvent

Event OnGuildLog(String asEvent, String asText, Float afNum, Form akSender)
	If !_visible && !_awaitingHello
		Return
	EndIf
	Debug.Trace("[AoT] GuildPage page: " + AoT_PlayerGuild.Unwrap(asText))
EndEvent

Function Action(String asAction)
	{The page's words: "ready-..", "esc", "close", "disband" and "leave" (each after the page's second step). The
	probe sends the same mod event.}
	If StringUtil.Find(asAction, "ready") == 0
		If !_awaitingHello || !_payloadSent
			Return
		EndIf
		_awaitingHello = False
		If !Lodestone.WebUIFocusView(ViewId)
			Debug.Trace("[AoT] GuildPage: WebUIFocusView refused")
			Close("focus refused")
			NoPanel("focus refused")
			Return
		EndIf
		Debug.Trace("[AoT] GuildPage: page said " + asAction + ", focus taken")
		RegisterForSingleUpdate(WatchdogSeconds)
		Return
	EndIf
	If !_visible
		Debug.Trace("[AoT] GuildPage: page word while closed: " + asAction)
		Return
	EndIf
	If asAction == "esc" || asAction == "close"
		Close(asAction)
		Return
	EndIf
	If asAction == "tab|portrait"
		ToPortrait()
		Return
	EndIf
	If asAction == "disband"
		; D1311: checked again here; the page only offers it on the own guild
		If !AoT_PlayerGuild.HasOwn() || !AoT_Core._CanWrite()
			Debug.Trace("[AoT] GuildPage: action disband refused own=" + AoT_PlayerGuild.HasOwn())
			SendPayload("disband refused")
			Return
		EndIf
		Debug.Trace("[AoT] GuildPage: action disband name=" + AoT_PlayerGuild.OwnName() + " pts=" + AoT_PlayerGuild.OwnPoints() + " members=" + AoT_PlayerGuild.OwnMembers())
		AoT_PlayerGuild.Disband("page", "player")
		SendPayload("disband")
		Return
	EndIf
	If asAction == "leave"
		; D1311: LeaveGuild keeps its own guard; the page offers it only at JoinState 3
		Int js = AoT_PlayerGuild.JoinState()
		If js != 3
			Debug.Trace("[AoT] GuildPage: action leave refused joinstate=" + js + " days=" + AoT_PlayerGuild.DaysJoined() + " need=" + AoT_PlayerGuild.LeaveDays())
			SendPayload("leave refused")
			Return
		EndIf
		Debug.Trace("[AoT] GuildPage: action leave guild=" + AoT_PlayerGuild.JoinedIdx() + ":" + AoT_PlayerGuild.GuildName() + " days=" + AoT_PlayerGuild.DaysJoined())
		AoT_PlayerGuild.LeaveGuild()
		SendPayload("leave")
		Return
	EndIf
	Debug.Trace("[AoT] GuildPage: unknown page word: " + asAction)
EndFunction

Function ToPortrait()
	{D1822: the Portrait tab: this page closes and the card's portrait key does the rest (the page, or a capture first
	when no portrait was confirmed).}
	Close("tab")
	Utility.Wait(TabSettle)
	AoT_Card c = Game.GetFormFromFile(0x000F59, "AdventurersOfTamriel.esp") as AoT_Card
	If !c
		Debug.Trace("[AoT] GuildPage: tab portrait, no card quest")
		Return
	EndIf
	c.PortraitPressed()
EndFunction

Function EscArm()
	{Esc while the page is open: the key event, and the DLL's guard (D1818) that keeps the press from the game's
	System/Journal menu and tells this script by mod event.}
	RegisterForKey(EscCode)
	RegisterForModEvent("AoT_EscGuard", "OnEscGuard")
	AoT_Skills.EscGuard(EscGuardBit, True)
EndFunction

Function EscDisarm()
	UnregisterForKey(EscCode)
	AoT_Skills.EscGuard(EscGuardBit, False)
EndFunction

Event OnEscGuard(String asEvent, String asWhat, Float afBits, Form akSender)
	If Math.LogicalAnd(afBits as Int, EscGuardBit) == 0
		Return
	EndIf
	; Close is idempotent: the key event of the same press, if it also comes, finds the page closed
	If _visible || _awaitingHello
		Debug.Trace("[AoT] GuildPage: Esc by guard")
		Close("esc")
	EndIf
EndEvent

Event OnKeyDown(Int aiKeyCode)
	If aiKeyCode != EscCode
		Return
	EndIf
	If _visible || _awaitingHello
		Close("esc")
	Else
		EscDisarm()
	EndIf
EndEvent

Function Close(String asVia)
	{asVia: "esc", "close", "tab", "watchdog", "hello timeout" or "focus refused".}
	If _closing
		Return
	EndIf
	_closing = True
	Bool had = _visible || _awaitingHello
	_wanted = False
	_awaitingHello = False
	EscDisarm()
	UnregisterForUpdate()
	If _visible
		Lodestone.WebUIClearFocus(ViewId)
		Lodestone.WebUIHide(ViewId)
		_visible = False
	EndIf
	If had
		Debug.Trace("[AoT] GuildPage: closed by " + asVia)
	EndIf
	_closing = False
EndFunction

Event OnUpdate()
	If _pending
		_pending = False
		_wanted = False
		Debug.Trace("[AoT] GuildPage: view not ready in time")
		NoPanel("view timeout")
		Return
	EndIf
	If _awaitingHello
		Debug.Trace("[AoT] GuildPage: page did not answer in " + HelloSeconds + " s; focus NOT taken")
		Close("hello timeout")
		NoPanel("hello timeout")
		Return
	EndIf
	If !_visible
		Return
	EndIf
	If Lodestone.WebUIIsViewFocused(ViewId)
		RegisterForSingleUpdate(WatchdogSeconds)
		Return
	EndIf
	; Lost the focus (panic key, load, a pausing menu). Do not ask it back.
	Close("watchdog")
EndEvent
