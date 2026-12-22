Scriptname AoT_RankingBoard extends ObjectReference
{Fase 19 etapa 10 (D550-D559): the ranking board of the halls (ACTI AoT_GuildRankingBoard of
AdventurersOfTamriel_Guilds.esp, placed by AoT_Hall). Activating it opens Panel/ranking.html through Lodestone's WebUI
bridge (Prisma UI or Magelight UI), the way the card opens its portrait page: create, wait for the view, show, send the
payload, take the focus only after the page's "ready", a watchdog that closes on a lost focus; Esc and the page's
close button close it. No panel, a refused view or a page that does not answer: the plain board (AoT_Ranking.ShowPlain).
Every board of every hall shares the one view; the flags live on the board that was activated.}

String Property ViewId   = "AdventurersOfTamrielRanking" AutoReadOnly
String Property ViewPath = "AdventurersOfTamriel/ranking.html" AutoReadOnly
String Property FnPage   = "AoTOnRanking" AutoReadOnly
String Property FnAction = "AoTRankingAction" AutoReadOnly
String Property EvtAction = "AoT_WebUIRankingAction" AutoReadOnly
String Property FnLog    = "AoTRankingLog" AutoReadOnly
String Property EvtLog   = "AoT_WebUIRankingLog" AutoReadOnly
String Property EvtReady = "LodestoneWebUIViewReady" AutoReadOnly
; the gates of the card (AoT_Card): the web surface and the focus surface
Int Property WebUIMinVersion      = 1023000 AutoReadOnly
Int Property WebUIFocusMinVersion = 1022000 AutoReadOnly
Int Property EscCode = 1 AutoReadOnly
Float Property HelloSeconds    = 6.0 AutoReadOnly
Float Property WatchdogSeconds = 1.0 AutoReadOnly

Bool _pending = False
Bool _visible = False
Bool _wanted = False
Bool _awaitingHello = False
Bool _payloadSent = False
Bool _closing = False

Event OnActivate(ObjectReference akActionRef)
	If akActionRef != Game.GetPlayer()
		Return
	EndIf
	Debug.Trace("[AoT] Ranking: activated " + Self + " pending=" + _pending + " visible=" + _visible)
	Open()
EndEvent

Bool Function CanUsePanel()
	If Lodestone.GetVersion() < WebUIFocusMinVersion || Lodestone.GetVersion() < WebUIMinVersion
		Return False
	EndIf
	If !Lodestone.WebUIAvailable()
		Return False
	EndIf
	Return Lodestone.WebUIHasCapability("view-focus")
EndFunction

Function Open()
	If _visible || _awaitingHello || _closing
		Return
	EndIf
	If !CanUsePanel()
		AoT_Ranking.ShowPlain("no panel")
		Return
	EndIf
	; An orphan from before a load, or left by the board of another hall: the view outlives both, the flags do not.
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
	; Register BEFORE asking, as the card does
	RegisterForModEvent(EvtReady, "OnRankingReady")
	_pending = True
	RegisterForSingleUpdate(HelloSeconds)
	If !Lodestone.WebUICreateView(ViewId, ViewPath)
		_pending = False
		_wanted = False
		UnregisterForUpdate()
		Debug.Trace("[AoT] Ranking: WebUICreateView refused " + ViewPath)
		AoT_Ranking.ShowPlain("refused")
		Return
	EndIf
	Debug.Trace("[AoT] Ranking: WebUICreateView accepted " + ViewPath)
EndFunction

Function Listen()
	{The page's two channels, on this board: a view made by the board of another hall answers here too.}
	RegisterForModEvent(EvtAction, "OnRankingAction")
	RegisterForModEvent(EvtLog, "OnRankingLog")
	Lodestone.WebUIRegisterListener(ViewId, FnAction, EvtAction)
	Lodestone.WebUIRegisterListener(ViewId, FnLog, EvtLog)
EndFunction

Event OnRankingReady(String asEvent, String asViewId, Float afNum, Form akSender)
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

Function OpenNow()
	{Show, payload, and the focus only after the page's "ready" (the card's order, D103).}
	_awaitingHello = True
	_payloadSent = False
	RegisterForKey(EscCode)
	RegisterForSingleUpdate(HelloSeconds)
	Lodestone.WebUIShow(ViewId)
	_visible = True
	String text = AoT_Ranking.Payload(AoT_Card.PanelLang())
	String eol = StringUtil.AsChar(10)
	; Always on: one per opening, so a bench can compare it with the dump
	Debug.Trace("[AoT] Ranking: payload " + PapyrusUtil.StringJoin(PapyrusUtil.StringSplit(text, eol), " ~ "))
	Lodestone.WebUICall(ViewId, FnPage, text)
	_payloadSent = True
EndFunction

Event OnRankingAction(String asEvent, String asAction, Float afNum, Form akSender)
	Action(Unwrap(asAction))
EndEvent

Event OnRankingLog(String asEvent, String asText, Float afNum, Form akSender)
	If !_visible && !_awaitingHello
		Return
	EndIf
	; Always on: a few lines per opening (language, rows, fitting), what a bench compares with the payload
	Debug.Trace("[AoT] Ranking page: " + Unwrap(asText))
EndEvent

String Function Unwrap(String asRaw)
	{The bridge may hand the page's word back in JSON quotes (as AoT_Card.Unwrap).}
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
	{The page's words: "ready-..", "esc" (Esc on the page), "close" (its button), "guild" (the button on the
	player's guild, D1313).}
	If StringUtil.Find(asAction, "ready") == 0
		If !_awaitingHello || !_payloadSent
			Return
		EndIf
		_awaitingHello = False
		If !Lodestone.WebUIFocusView(ViewId)
			Debug.Trace("[AoT] Ranking: WebUIFocusView refused")
			Close("focus refused")
			AoT_Ranking.ShowPlain("focus refused")
			Return
		EndIf
		Debug.Trace("[AoT] Ranking: page said " + asAction + ", focus taken")
		RegisterForSingleUpdate(WatchdogSeconds)
		Return
	EndIf
	If !_visible
		Return
	EndIf
	If asAction == "esc" || asAction == "close"
		Close(asAction)
		Return
	EndIf
	; Fase 22 etapa 12 (D1313): the button on the player's guild opens the guild page in place of the board
	If asAction == "guild"
		If !AoT_PlayerGuild.HasGuild()
			Debug.Trace("[AoT] Ranking: guild page refused, no guild")
			Return
		EndIf
		Close("guild")
		AoT_GuildPage.OpenFrom("board")
	EndIf
EndFunction

Event OnKeyDown(Int aiKeyCode)
	If aiKeyCode != EscCode
		Return
	EndIf
	If _visible || _awaitingHello
		Close("esc")
	Else
		UnregisterForKey(EscCode)
	EndIf
EndEvent

Function Close(String asVia)
	{asVia: "esc", "close", "guild", "watchdog", "hello timeout" or "focus refused".}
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
		Debug.Trace("[AoT] Ranking: closed by " + asVia)
	EndIf
	_closing = False
EndFunction

Event OnUpdate()
	If _pending
		; The view never became ready: wrong path or a backend that went away.
		_pending = False
		_wanted = False
		Debug.Trace("[AoT] Ranking: view not ready in time")
		AoT_Ranking.ShowPlain("view timeout")
		Return
	EndIf
	If _awaitingHello
		Debug.Trace("[AoT] Ranking: page did not answer in " + HelloSeconds + " s; focus NOT taken")
		Close("hello timeout")
		AoT_Ranking.ShowPlain("hello timeout")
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
