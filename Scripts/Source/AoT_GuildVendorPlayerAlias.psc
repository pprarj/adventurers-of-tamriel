Scriptname AoT_GuildVendorPlayerAlias extends ReferenceAlias
{Fase 19 etapa V1 (D660 to D669): the guild vendors, on the player (alias 0 of AoT_GuildVendorsQuest, Start Game
Enabled, in AdventurersOfTamriel_Guilds.esp). Aliases 1 to 9 hold the vendor of each hall, in the order of
aot_hall_holds of halls.json, and Vendors holds their bases in the same order. A vendor is born once per save, the
first time the player is in its hall, by the recipe of the masters (AoT_GuildMasterPlayerAlias, D283, D331, D335,
D350): placed disabled and persistent at the anchor of the hall row (aot_vendor_anchor_index of guilds.json, the
CounterFront), moved by the offset and heading of the hall's style (aot_vendor_place_<style> of guilds.json, the
style aot_master_style of missions.json), enabled, put on the point again once its 3D is loaded, and held there by
the alias package (D485) at a wait point linked to it. Each load of a vendor puts it back on its point (Repose).
D662: the nine share one vendor faction and one chest (Chest), a ref of the plugin's own cell.
Fase 19 etapa 26 (D922, D924): the wait point is the vendor's marker of AoT_HoldMarkers, a ref of the missions plugin,
never one made by PlaceAtMe; each load puts every vendor born so far on it again (LoadPass).
D665: Restock tops the chest up from the stock files when the player activates a vendor: our aot_stock.json and any
other .json of the same folder (D664), each line up to its quantity when its rank is at most the player's. It runs
when aot_vendor_restock_days game days passed since the last one, or the player's rank rose since then; never on a
timer (D207).}

FormList Property Vendors Auto
ObjectReference Property Chest Auto

Cell[] _halls
Int _nHalls = 0
Bool _all = False
Bool _busy = False
Bool _holding = False
Bool _restocking = False
Float _lastDay = -1.0
Int _lastRank = -1
Int _lines = 0
Int _added = 0
Int _skipped = 0

Event OnInit()
	Setup()
	AoT_Shop.NameItems()
EndEvent

Event OnPlayerLoadGame()
	Setup()
	AoT_Shop.NameItems()
EndEvent

Function Setup()
	{The hall cells, read once per load; the cell where the player already is.}
	_halls = new Cell[16]
	_nHalls = JsonUtil.StringListCount(AoT_Attendant.HallsPath(), "aot_hall_holds")
	If Vendors && _nHalls > Vendors.GetSize()
		_nHalls = Vendors.GetSize()
	EndIf
	If _nHalls > 9
		_nHalls = 9
	EndIf
	Int i = 0
	While i < _nHalls
		_halls[i] = AoT_RequestGiver.HallCell(i)
		i += 1
	EndWhile
	_all = AllPlaced()
	If !_all
		RegisterForMenu("Loading Menu")
		TryHere()
	EndIf
	; Fase 19 etapa S (D1048): the courier fetch is measured when a dialogue opens (AoT_ContractCourier.ProbeFetch)
	RegisterForMenu("Dialogue Menu")
EndFunction

Event OnMenuOpen(String asMenuName)
	If asMenuName == "Dialogue Menu"
		AoT_ContractCourier.ProbeFetch()
		; Fase 22 etapa 47 (D1816): the register topic sees the companions of now
		AoT_PlayerGuild.SyncNewGlobal("talk open")
	EndIf
EndEvent

Event OnMenuClose(String asMenuName)
	If asMenuName == "Loading Menu"
		TryHere()
	ElseIf asMenuName == "Dialogue Menu"
		; D1816: a companion taken (or sent away) in this talk counts at the next one
		AoT_PlayerGuild.SyncNewGlobal("talk close")
	EndIf
EndEvent

Function TryHere()
	If _all || _busy
		Return
	EndIf
	_busy = True
	TryPlace(Game.GetPlayer().GetParentCell())
	_busy = False
EndFunction

Bool Function AllPlaced()
	If _nHalls < 1
		Return False
	EndIf
	Int i = 0
	While i < _nHalls
		ReferenceAlias v = GetOwningQuest().GetAlias(i + 1) as ReferenceAlias
		If !v || !v.GetReference()
			Return False
		EndIf
		i += 1
	EndWhile
	Return True
EndFunction

String Function Place(Int h)
	{The key of the vendor's place in hall h: offset x, offset y, heading, by the hall's style.}
	Return "aot_vendor_place_" + JsonUtil.IntListGet(AoT_ContractsCtl.MissionsPath(), "aot_master_style", h)
EndFunction

ObjectReference Function Anchor(Int h)
	{The anchor of hall h: the hall row entry aot_vendor_anchor_index of guilds.json.}
	Return AoT_RequestGiver.HallForm(h, JsonUtil.GetIntValue(AoT_Guilds.DataPath(), "aot_vendor_anchor_index", 3)) as ObjectReference
EndFunction

Function TryPlace(Cell akCell)
	{The vendor of the hall akCell, if that hall has none yet. Placed disabled and persistent, moved, then enabled.}
	If !akCell
		Return
	EndIf
	Int h = _halls.Find(akCell)
	If h < 0 || h >= _nHalls
		Return
	EndIf
	ReferenceAlias v = GetOwningQuest().GetAlias(h + 1) as ReferenceAlias
	If !v || v.GetReference()
		Return
	EndIf
	ObjectReference anchor = Anchor(h)
	ActorBase base = Vendors.GetAt(h) as ActorBase
	If !anchor || !base
		AoT_Core.Log("[AoT] Vendor: hall " + h + " has no anchor " + anchor + " or base " + base + ", none placed")
		Return
	EndIf
	ObjectReference a = anchor.PlaceAtMe(base, 1, True, True)
	If !a
		AoT_Core.Log("[AoT] Vendor: PlaceAtMe of " + base + " failed in hall " + h)
		Return
	EndIf
	String g = AoT_Guilds.DataPath()
	String place = Place(h)
	a.MoveTo(anchor, JsonUtil.FloatListGet(g, place, 0), JsonUtil.FloatListGet(g, place, 1), 0.0, False)
	a.SetAngle(0.0, 0.0, JsonUtil.FloatListGet(g, place, 2))
	v.ForceRefTo(a)
	Named(a, h)
	a.Enable()
	; D331: the enable and the load of the 3D take an actor off the point of the move; once the 3D is loaded, it goes
	; back on it and is marked as don't move
	Float t0 = Utility.GetCurrentRealTime()
	While !a.Is3DLoaded() && Utility.GetCurrentRealTime() - t0 < 3.0
		Utility.Wait(0.1)
	EndWhile
	Int before = a.GetDistance(anchor) as Int
	PutOnPoint(a, anchor, h)
	AoT_Core.Log("[AoT] Vendor: " + a + " of " + base + " born in hall " + h + " at " + place + ", distAnchor " + before + " -> " + a.GetDistance(anchor) as Int + ", 3d " + a.Is3DLoaded())
	_all = AllPlaced()
	If _all
		UnregisterForMenu("Loading Menu")
		AoT_Core.Log("[AoT] Vendor: all " + _nHalls + " vendors stand")
	EndIf
EndFunction

Function Named(ObjectReference akVendor, Int h)
	{D667, D686: the vendor's generic name through the translation envelope; the English is the base's name.}
	akVendor.SetDisplayName(AoT_Core.T("$AoT_Vendor_Name", akVendor.GetBaseObject().GetName()), True)
EndFunction

Function PutOnPoint(ObjectReference akVendor, ObjectReference akAnchor, Int h)
	{D331: the vendor on its point and heading, marked as don't move, and held at its wait point.}
	String g = AoT_Guilds.DataPath()
	String place = Place(h)
	Float x = JsonUtil.FloatListGet(g, place, 0)
	Float y = JsonUtil.FloatListGet(g, place, 1)
	Float z = JsonUtil.FloatListGet(g, place, 2)
	akVendor.MoveTo(akAnchor, x, y, 0.0, False)
	akVendor.SetAngle(0.0, 0.0, z)
	Actor ac = akVendor as Actor
	If ac
		ac.SetDontMove(True)
		Hold(ac, akAnchor, h, x, y, z)
	EndIf
EndFunction

Int Function Hold(Actor akVendor, ObjectReference akAnchor, Int h, Float afX, Float afY, Float afZ)
	{D335, D350, D485: a persistent marker on the point, linked to the vendor without keyword (the alias package holds
	it there) and by linkWaitPoint (the default package's travel). Moved on the point on each call; one Hold at a time
	(D351). Fase 19 etapa 26 (D922): the marker is slot 9 + h of AoT_HoldMarkers (AoT_HoldMarker.VendorSlot), a ref of
	the plugin, never one made by PlaceAtMe (f19-s25). Returns AoT_HoldMarker.Link: 1 kept, 2 set, 0 nothing done.}
	Keyword k = Game.GetFormFromFile(0x0AA90E, "Skyrim.esm") as Keyword
	Float t0 = Utility.GetCurrentRealTime()
	While _holding && Utility.GetCurrentRealTime() - t0 < 10.0
		Utility.Wait(0.1)
	EndWhile
	_holding = True
	ObjectReference p = AoT_HoldMarker.Get(AoT_HoldMarker.VendorSlot(h))
	If !p
		_holding = False
		AoT_Core.Log("[AoT] Vendor: " + akVendor + " in hall " + h + ", no marker, no wait point")
		Return 0
	EndIf
	; the marker on the point before any link, so no package sees it anywhere else
	p.MoveTo(akAnchor, afX, afY, 0.0, False)
	p.SetAngle(0.0, 0.0, afZ)
	Int r = AoT_HoldMarker.Link(akVendor, p, k)
	_holding = False
	akVendor.EvaluatePackage()
	AoT_Core.Log("[AoT] Vendor: " + akVendor + " waits at " + p + " in hall " + h + ", set " + (r == 2) + ", held " + (akVendor.GetLinkedRef() == p) + ", package " + akVendor.GetCurrentPackage() + ", distPoint " + akVendor.GetDistance(p) as Int)
	Return r
EndFunction

Function LoadPass(Int[] akTally)
	{Fase 19 etapa 26 (D924): called on each load by AoT_HoldMarker.LoadPass. Every vendor born so far: its marker moved
	on its point and the vendor linked to it (Hold); the vendor is not moved (its OnLoad does that, Repose). akTally:
	vendors, links already on the marker, set now, links found on another ref.}
	Keyword k = Game.GetFormFromFile(0x0AA90E, "Skyrim.esm") as Keyword
	String g = AoT_Guilds.DataPath()
	Int n = GetOwningQuest().GetNumAliases() - 1
	If n > 9
		n = 9
	EndIf
	Int i = 0
	While i < n
		ReferenceAlias a = GetOwningQuest().GetAlias(i + 1) as ReferenceAlias
		Actor ac = None
		If a
			ac = a.GetActorReference()
		EndIf
		ObjectReference anchor = Anchor(i)
		If ac && anchor
			Int o = AoT_HoldMarker.Other(ac, k)
			String place = Place(i)
			AoT_HoldMarker.Count(akTally, Hold(ac, anchor, i, JsonUtil.FloatListGet(g, place, 0), JsonUtil.FloatListGet(g, place, 1), JsonUtil.FloatListGet(g, place, 2)), o)
		EndIf
		i += 1
	EndWhile
EndFunction

Function Repose(Actor akVendor)
	{D332: called by aliases 1 to 9 (AoT_GuildVendorAlias) each time a vendor is loaded: back on its point, heading,
	mark and name. An actor that is no vendor of ours is left alone.}
	Int h = HallOf(akVendor)
	If h < 0
		Return
	EndIf
	ObjectReference anchor = Anchor(h)
	If !anchor
		Return
	EndIf
	Int before = akVendor.GetDistance(anchor) as Int
	PutOnPoint(akVendor, anchor, h)
	Named(akVendor, h)
	AoT_Core.Log("[AoT] Vendor: " + akVendor + " reposed in hall " + h + " on load, distAnchor " + before + " -> " + akVendor.GetDistance(anchor) as Int)
EndFunction

Int Function HallOf(Actor akActor)
	{The hall whose vendor is akActor, or -1.}
	If !akActor
		Return -1
	EndIf
	Int i = 0
	While i < _nHalls
		ReferenceAlias v = GetOwningQuest().GetAlias(i + 1) as ReferenceAlias
		If v && v.GetReference() == akActor
			Return i
		EndIf
		i += 1
	EndWhile
	Return -1
EndFunction

; ---------------------------------------------------------------- stock (D664, D665)

String Function StockFolder() Global
	Return "../../../Config/AdventurersOfTamriel/vendor"
EndFunction

String Function OwnStock() Global
	Return StockFolder() + "/aot_stock.json"
EndFunction

Int Function RankOf(String asLetter) Global
	{F to S as 0 to 6, or -1.}
	If StringUtil.GetLength(asLetter) != 1
		Return -1
	EndIf
	Return StringUtil.Find("FEDCBAS", asLetter)
EndFunction

Int Function Hex(String asHex) Global
	{The value of up to six hex digits, or -1.}
	Int n = StringUtil.GetLength(asHex)
	If n < 1 || n > 6
		Return -1
	EndIf
	String digits = "0123456789ABCDEFabcdef"
	Int v = 0
	Int i = 0
	While i < n
		Int d = StringUtil.Find(digits, StringUtil.GetNthChar(asHex, i))
		If d < 0
			Return -1
		ElseIf d > 15
			d -= 6
		EndIf
		v = v * 16 + d
		i += 1
	EndWhile
	Return v
EndFunction

String Function FileName(String asPath) Global
	{The last part of a path, whichever separator it uses.}
	Int i = StringUtil.GetLength(asPath) - 1
	While i >= 0
		String c = StringUtil.GetNthChar(asPath, i)
		If c == "/" || c == "\\"
			Return StringUtil.Substring(asPath, i + 1)
		EndIf
		i -= 1
	EndWhile
	Return asPath
EndFunction

Function Restock(String asWhy)
	{D665: the chest topped up to the stock of the player's rank (a non member buys at F), when the restock days passed
	or the rank rose since the last restock. Called by a vendor's alias on the player's activation.}
	If !Chest
		AoT_Core.Log("[AoT] Vendor: no chest, no restock (" + asWhy + ")")
		Return
	EndIf
	Float t0 = Utility.GetCurrentRealTime()
	While _restocking && Utility.GetCurrentRealTime() - t0 < 10.0
		Utility.Wait(0.1)
	EndWhile
	_restocking = True
	Int rank = AoT_Core.GetAdventurerRank(Game.GetPlayer())
	If rank < 0
		rank = 0
	EndIf
	; Fase 19 etapa V2: on every activation, the discount of the rank (D680), the double and triple out while the rank
	; bonus is off (D675) and the weekly piece of rank S (D681)
	AoT_Shop.SyncDiscount(rank)
	AoT_Shop.PruneBoost(Chest)
	AoT_Shop.Weekly(Chest, rank)
	Float now = Utility.GetCurrentGameTime()
	Float days = JsonUtil.GetIntValue(AoT_Guilds.DataPath(), "aot_vendor_restock_days", 2) as Float
	If _lastDay >= 0.0 && rank <= _lastRank && now - _lastDay < days
		_restocking = False
		AoT_Core.Log("[AoT] Vendor: restock skipped (" + asWhy + "), rank " + rank + ", last rank " + _lastRank + ", days since last " + (now - _lastDay) + " < " + days)
		Return
	EndIf
	_lines = 0
	_added = 0
	_skipped = 0
	Int files = 1
	StockFile(OwnStock(), rank)
	String own = FileName(OwnStock())
	String[] others = JsonUtil.JsonInFolder(StockFolder())
	Int i = 0
	While i < others.Length
		String f = FileName(others[i])
		If f != "" && f != own
			StockFile(StockFolder() + "/" + f, rank)
			files += 1
		EndIf
		i += 1
	EndWhile
	AoT_Shop.Purse(Chest, rank)
	_lastDay = now
	_lastRank = rank
	_restocking = False
	AoT_Core.Log("[AoT] Vendor: restocked (" + asWhy + ") at rank " + rank + ", files " + files + ", lines " + _lines + ", added " + _added + ", skipped " + _skipped)
EndFunction

Function StockFile(String asPath, Int aiRank)
	{The lines of one stock file whose rank is at most aiRank: each item topped up to its quantity. A line whose plugin
	is not loaded, whose form is not found or that is malformed is skipped and logged. Fase 22 etapa 6 (D1204): two
	optional lists, read only when the file has them - aot_stock_requires (a plugin that must be installed, "" for
	none: the Matter of a skill tree) and aot_stock_skill (a guild skill id, 0 for none: its book is sold only while
	the skill can run here and is not learned yet).}
	Int n = JsonUtil.StringListCount(asPath, "aot_stock_plugin")
	Bool hasReq = JsonUtil.StringListCount(asPath, "aot_stock_requires") == n
	Bool hasSkill = JsonUtil.IntListCount(asPath, "aot_stock_skill") == n
	If n <= 0
		AoT_Core.Log("[AoT] Vendor: stock file " + asPath + " has no line " + JsonUtil.GetErrors(asPath))
		Return
	EndIf
	Int i = 0
	While i < n
		String plugin = JsonUtil.StringListGet(asPath, "aot_stock_plugin", i)
		String id = JsonUtil.StringListGet(asPath, "aot_stock_form", i)
		Int r = RankOf(JsonUtil.StringListGet(asPath, "aot_stock_rank", i))
		Int qty = JsonUtil.IntListGet(asPath, "aot_stock_qty", i)
		Int fid = Hex(id)
		_lines += 1
		If r < 0 || qty <= 0 || fid < 0 || plugin == ""
			_skipped += 1
			AoT_Core.Log("[AoT] Vendor: " + asPath + " line " + i + " malformed (" + plugin + " " + id + " rank " + r + " qty " + qty + "), skipped")
		ElseIf r <= aiRank
			String req = ""
			If hasReq
				req = JsonUtil.StringListGet(asPath, "aot_stock_requires", i)
			EndIf
			Int skill = 0
			If hasSkill
				skill = JsonUtil.IntListGet(asPath, "aot_stock_skill", i)
			EndIf
			If !AoT_Core.RankBonusOn() && AoT_Shop.IsBoostLine(plugin, fid)
				_skipped += 1
			ElseIf req != "" && !Game.IsPluginInstalled(req)
				_skipped += 1
				AoT_Core.Log("[AoT] Vendor: " + asPath + " line " + i + " " + plugin + " " + id + ": needs " + req + ", skipped")
			ElseIf skill > 0 && (!AoT_Skills.Supported(skill) || AoT_Skills.Learned(skill) || !AoT_Skills.MatterInstalled(skill))
				; D1716: the manual is sold while the Matter of its family is installed, started or not
				_skipped += 1
				AoT_Core.Log("[AoT] Vendor: " + asPath + " line " + i + " skill " + skill + ": supported=" + AoT_Skills.Supported(skill) + " learned=" + AoT_Skills.Learned(skill) + " matter_installed=" + AoT_Skills.MatterInstalled(skill) + ", skipped")
			ElseIf !Game.IsPluginInstalled(plugin)
				_skipped += 1
				AoT_Core.Log("[AoT] Vendor: " + asPath + " line " + i + " " + plugin + " " + id + ": plugin absent, skipped")
			Else
				Form item = Game.GetFormFromFile(fid, plugin)
				If !item
					_skipped += 1
					AoT_Core.Log("[AoT] Vendor: " + asPath + " line " + i + " " + plugin + " " + id + ": no such form, skipped")
				Else
					Int have = Chest.GetItemCount(item)
					If have < qty
						Chest.AddItem(item, qty - have, True)
						_added += qty - have
					EndIf
				EndIf
			EndIf
		EndIf
		i += 1
	EndWhile
EndFunction
