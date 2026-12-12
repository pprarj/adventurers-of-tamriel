Scriptname AoT_Shop Hidden
{Fase 19 etapa V2 (D670 to D689): the guild shop by rank. The scrolls the guild vendors sell (return, double and
triple rank bonus, merit; Field Aid is vanilla effects only), their names through the translation envelope, and the
parts of the vendor that follow the player's rank (purse, discount perk, weekly item of rank S). Numbers and ids come
from guilds.json (AoT_Guilds.DataPath), written by the generator of the guilds plugin. Every action, done or refused,
logs one line "[AoT] Shop:" or "[AoT] Vendor:".}

String Function GuildsPlugin() Global
	Return "AdventurersOfTamriel_Guilds.esp"
EndFunction

Form Function Own(String asKey) Global
	{A form of the guilds plugin by its id key of guilds.json, or None.}
	Int lid = JsonUtil.GetIntValue(AoT_Guilds.DataPath(), asKey, 0)
	If lid <= 0
		Return None
	EndIf
	Return Game.GetFormFromFile(lid, GuildsPlugin())
EndFunction

Function Refund(String asKey) Global
	{The scroll that was just read goes back to the player (silent), for a read that did nothing.}
	Form s = Own(asKey)
	If s
		Game.GetPlayer().AddItem(s, 1, True)
	EndIf
EndFunction

; ---------------------------------------------------------------- names (D685)

Function NameItems() Global
	{The scrolls, effects and perks of the shop named through the envelope (SetName does not persist: on every load).}
	String g = AoT_Guilds.DataPath()
	Int n = JsonUtil.IntListCount(g, "aot_shop_name_id")
	Int done = 0
	Int i = 0
	While i < n
		Form f = Game.GetFormFromFile(JsonUtil.IntListGet(g, "aot_shop_name_id", i), GuildsPlugin())
		If f
			f.SetName(AoT_Core.T(JsonUtil.StringListGet(g, "aot_shop_name_key", i), JsonUtil.StringListGet(g, "aot_shop_name_en", i)))
			done += 1
		EndIf
		i += 1
	EndWhile
	; Fase 19 etapa S (D1044): the description of the shop's own effects through the envelope. The plugin holds the
	; English (DNAM); the translation is written at every load (session-scoped) by Lodestone 1.29.0 or later.
	Int nd = JsonUtil.IntListCount(g, "aot_shop_desc_id")
	Int dd = 0
	If nd > 0 && Lodestone.GetVersion() >= 1029000
		i = 0
		While i < nd
			MagicEffect me = Game.GetFormFromFile(JsonUtil.IntListGet(g, "aot_shop_desc_id", i), GuildsPlugin()) as MagicEffect
			If me && Lodestone.SetEffectDescription(me, AoT_Core.T(JsonUtil.StringListGet(g, "aot_shop_desc_key", i), JsonUtil.StringListGet(g, "aot_shop_desc_en", i)))
				dd += 1
			EndIf
			i += 1
		EndWhile
	EndIf
	Debug.Trace("[AoT] Shop: names=" + done + " of " + n + " descriptions=" + dd + " of " + nd + " lodestone=" + Lodestone.GetVersion())
EndFunction

; ---------------------------------------------------------------- return scroll (D673, D674)

Int Function HoldHere(Actor akP) Global
	{The hall index of the hold the player is in: the current location climbed by its parents up to one of the nine
	hold locations (aot_return_loc, Skyrim.esm, hall order), interiors included. Without a location, in the Tamriel
	worldspace, the hall whose exterior door is nearest; else -1 (outside Skyrim).}
	String g = AoT_Guilds.DataPath()
	Int n = JsonUtil.IntListCount(g, "aot_return_loc")
	Location loc = akP.GetCurrentLocation()
	Int depth = 0
	While loc && depth < 12
		Int i = 0
		While i < n
			If loc == Game.GetFormFromFile(JsonUtil.IntListGet(g, "aot_return_loc", i), "Skyrim.esm") as Location
				Return i
			EndIf
			i += 1
		EndWhile
		loc = PO3_SKSEFunctions.GetParentLocation(loc)
		depth += 1
	EndWhile
	WorldSpace tamriel = Game.GetFormFromFile(0x00003C, "Skyrim.esm") as WorldSpace
	If akP.GetCurrentLocation() || !tamriel || akP.GetWorldSpace() != tamriel
		Return -1
	EndIf
	Int best = -1
	Float bestD = 0.0
	Int h = 0
	While h < n
		ObjectReference d = HallDoor(h)
		If d && d.GetWorldSpace() == tamriel
			Float dist = akP.GetDistance(d)
			If best < 0 || dist < bestD
				best = h
				bestD = dist
			EndIf
		EndIf
		h += 1
	EndWhile
	Return best
EndFunction

ObjectReference Function HallDoor(Int h) Global
	{D266: the exterior door of hall h (aot_ret_door of missions.json, in the hall's interior plugin).}
	String plug = JsonUtil.GetStringValue(AoT_Attendant.HallsPath(), "aot_hall_plugin_" + h, "")
	String mis = AoT_ContractsCtl.MissionsPath()
	If plug == "" || JsonUtil.IntListCount(mis, "aot_ret_door") <= h
		Return None
	EndIf
	Int lid = JsonUtil.IntListGet(mis, "aot_ret_door", h)
	If lid <= 0
		Return None
	EndIf
	Return Game.GetFormFromFile(lid, plug) as ObjectReference
EndFunction

Function ReadReturn(Actor akTarget) Global
	{D673: to the door of the hall of the hold the player is in, where the game puts who walks out of the hall (offset
	and heading from the door, aot_return_off_* of guilds.json). D674: outside Skyrim, in combat or with fast travel
	off, nothing moves and the scroll goes back. "Fast travel off" is the script flag (EnableFastTravel(false), what a
	quest or a scene sets): conserto 1 of V2 (D894) took it from IsFastTravelEnabled, which measured False inside the
	Bannered Mare with nothing having turned fast travel off, and which tests the map's travel, not a MoveTo.}
	Actor p = Game.GetPlayer()
	If akTarget != p
		Return
	EndIf
	String why = ""
	Int h = HoldHere(p)
	ObjectReference hallDoor = None
	If h >= 0
		hallDoor = HallDoor(h)
	EndIf
	If h < 0 || !hallDoor
		why = "outside"
	ElseIf p.IsInCombat()
		why = "combat"
	ElseIf !Game.IsFastTravelControlsEnabled()
		why = "fasttravel"
	EndIf
	If why != ""
		Refund("aot_shop_return")
		If why == "outside"
			Debug.Notification(AoT_Core.T("$AoT_Msg_ReturnOutside", "The scroll finds no guild hall from here."))
		ElseIf why == "combat"
			Debug.Notification(AoT_Core.T("$AoT_Msg_ReturnCombat", "The scroll will not work in combat."))
		Else
			Debug.Notification(AoT_Core.T("$AoT_Msg_ReturnBlocked", "The scroll will not work here."))
		EndIf
		AoT_Core.Log("[AoT] Shop: return refused why=" + why + " hall=" + h + " loc=" + p.GetCurrentLocation() + " ftcontrols=" + Game.IsFastTravelControlsEnabled() + " ftenabled=" + Game.IsFastTravelEnabled())
		Return
	EndIf
	String g = AoT_Guilds.DataPath()
	Bool ftc = Game.IsFastTravelControlsEnabled()
	Bool fte = Game.IsFastTravelEnabled()
	p.MoveTo(hallDoor, JsonUtil.FloatListGet(g, "aot_return_off_x", h), JsonUtil.FloatListGet(g, "aot_return_off_y", h), JsonUtil.FloatListGet(g, "aot_return_off_z", h), False)
	p.SetAngle(0.0, 0.0, JsonUtil.FloatListGet(g, "aot_return_heading", h))
	AoT_Core.Log("[AoT] Shop: return hall=" + h + " moved=True door=" + hallDoor + " ftcontrols=" + ftc + " ftenabled=" + fte)
EndFunction

; ---------------------------------------------------------------- double and triple rank bonus (D675)

Int Function BoostMult() Global
	{The rank bonus multiplier of the active scroll (2 or 3), 1 without one. The fee discount reads it live.}
	Int m = StorageUtil.GetIntValue(None, "aot_rank_boost", 0)
	If m < 1
		Return 1
	EndIf
	Return m
EndFunction

Int Function BoostMultOf(MagicEffect akEffect) Global
	{Conserto 1 of V2 (D893): the multiplier of a boost effect is WHICH effect it is, never its magnitude (the first
	version read GetMagnitude() and measured 0 on the effect with No Magnitude, so every read was refused). The double
	scroll carries AoT_ShopBoostEffect (aot_shop_boost2_effect), the triple one AoT_ShopBoostEffect3
	(aot_shop_boost3_effect). Any other effect: 0.}
	If !akEffect
		Return 0
	EndIf
	If akEffect == (Own("aot_shop_boost3_effect") as MagicEffect)
		Return 3
	EndIf
	If akEffect == (Own("aot_shop_boost2_effect") as MagicEffect)
		Return 2
	EndIf
	Return 0
EndFunction

Int Function StartBoost(Int aiMult) Global
	{From AoT_RankBoostEffect, with the multiplier BoostMultOf gave (2 or 3). With the rank bonus off (or before
	joining) refuses: the scroll that was read goes back (the double one for 2, the triple one for 3, the mapping of
	the effect that read it), 0. Else ends the boost in place (the newest replaces it), adds (aiMult - 1) times the
	rank's health, magicka and stamina and returns this boost's token.}
	Actor p = Game.GetPlayer()
	If aiMult < 2 || !AoT_Core.RankBonusOn() || !AoT_Core.IsMember()
		If aiMult >= 3
			Refund("aot_shop_triple")
		ElseIf aiMult == 2
			Refund("aot_shop_double")
		EndIf
		Debug.Notification(AoT_Core.T("$AoT_Msg_BoostOff", "The rank bonus is off; the scroll does nothing."))
		AoT_Core.Log("[AoT] Shop: boost refused why=off mult=" + aiMult)
		Return 0
	EndIf
	If StorageUtil.GetIntValue(None, "aot_rank_boost", 0) > 0
		EndBoost(StorageUtil.GetIntValue(None, "aot_rank_boost_token", 0), "replaced")
	EndIf
	Int hp = (aiMult - 1) * AoT_Core.RankBonus("aot_bonus_health")
	Int mp = (aiMult - 1) * AoT_Core.RankBonus("aot_bonus_magicka")
	Int sp = (aiMult - 1) * AoT_Core.RankBonus("aot_bonus_stamina")
	p.ModActorValue("Health", hp as Float)
	p.ModActorValue("Magicka", mp as Float)
	p.ModActorValue("Stamina", sp as Float)
	Int token = StorageUtil.AdjustIntValue(None, "aot_rank_boost_serial", 1)
	StorageUtil.SetIntValue(None, "aot_rank_boost_token", token)
	StorageUtil.SetIntValue(None, "aot_rank_boost", aiMult)
	StorageUtil.SetIntValue(None, "aot_rank_boost_hp", hp)
	StorageUtil.SetIntValue(None, "aot_rank_boost_mp", mp)
	StorageUtil.SetIntValue(None, "aot_rank_boost_sp", sp)
	StorageUtil.SetFloatValue(None, "aot_rank_boost_t0", Utility.GetCurrentRealTime())
	AoT_Core.Log("[AoT] Shop: boost mult=" + aiMult + " token=" + token + " hp=" + hp + " mp=" + mp + " sp=" + sp)
	Return token
EndFunction

Function EndBoost(Int aiToken, String asWhy) Global
	{Takes off what boost aiToken added, if it is still the one in place; tells its effect to end (AoT_BoostEnded).}
	If aiToken <= 0 || StorageUtil.GetIntValue(None, "aot_rank_boost_token", 0) != aiToken || StorageUtil.GetIntValue(None, "aot_rank_boost", 0) <= 0
		Return
	EndIf
	Actor p = Game.GetPlayer()
	p.ModActorValue("Health", -StorageUtil.GetIntValue(None, "aot_rank_boost_hp", 0) as Float)
	p.ModActorValue("Magicka", -StorageUtil.GetIntValue(None, "aot_rank_boost_mp", 0) as Float)
	p.ModActorValue("Stamina", -StorageUtil.GetIntValue(None, "aot_rank_boost_sp", 0) as Float)
	Int m = StorageUtil.GetIntValue(None, "aot_rank_boost", 0)
	StorageUtil.SetIntValue(None, "aot_rank_boost", 0)
	StorageUtil.SetIntValue(None, "aot_rank_boost_hp", 0)
	StorageUtil.SetIntValue(None, "aot_rank_boost_mp", 0)
	StorageUtil.SetIntValue(None, "aot_rank_boost_sp", 0)
	Int elapsed = (Utility.GetCurrentRealTime() - StorageUtil.GetFloatValue(None, "aot_rank_boost_t0", 0.0)) as Int
	AoT_Core.Log("[AoT] Shop: boost " + asWhy + " mult=" + m + " token=" + aiToken + " elapsed=" + elapsed)
	Int e = ModEvent.Create("AoT_BoostEnded")
	If e
		ModEvent.PushInt(e, aiToken)
		ModEvent.Send(e)
	EndIf
EndFunction

; ---------------------------------------------------------------- merit (D677, D678)

Function ReadMerit(Actor akTarget) Global
	{D677: arms the merit: the next contract delivered gives double ranking points (definition 36). Already armed, or
	not a member: the scroll goes back.}
	If akTarget != Game.GetPlayer()
		Return
	EndIf
	String why = ""
	If !AoT_Core.IsMember()
		why = "member"
	ElseIf StorageUtil.GetIntValue(None, "aot_merit", 0) != 0
		why = "armed"
	EndIf
	If why != ""
		Refund("aot_shop_merit")
		If why == "armed"
			Debug.Notification(AoT_Core.T("$AoT_Msg_MeritArmed", "Your next contract already counts double."))
		Else
			Debug.Notification(AoT_Core.T("$AoT_Msg_NotMember", "You are not a member of the Adventurers Guild."))
		EndIf
		AoT_Core.Log("[AoT] Shop: merit refused why=" + why)
		Return
	EndIf
	StorageUtil.SetIntValue(None, "aot_merit", 1)
	Debug.Notification(AoT_Core.T("$AoT_Msg_MeritOn", "Your next contract delivered counts double for the guild ranking."))
	AoT_Core.Log("[AoT] Shop: merit armed")
EndFunction

Int Function MeritDelta(Int aiState, Int aiDelta) Global
	{From AoT_Guilds.OnContractClosed. D678: armed, a delivered contract (2) doubles its ranking points and spends the
	merit; abandoned or expired (3, 4) spends it for nothing; void (5) keeps it.}
	If StorageUtil.GetIntValue(None, "aot_merit", 0) == 0
		Return aiDelta
	EndIf
	If aiState == 2
		StorageUtil.SetIntValue(None, "aot_merit", 0)
		AoT_Core.Log("[AoT] Shop: merit used gain=" + aiDelta + " -> " + (aiDelta * 2))
		Return aiDelta * 2
	ElseIf aiState == 3 || aiState == 4
		StorageUtil.SetIntValue(None, "aot_merit", 0)
		AoT_Core.Log("[AoT] Shop: merit spent state=" + aiState)
	EndIf
	Return aiDelta
EndFunction

; ---------------------------------------------------------------- the vendor by rank (D679 to D681)

Int Function Purse(ObjectReference akChest, Int aiRank) Global
	{D679: the vendor's gold topped up to the purse of the rank (aot_vendor_gold_by_rank). Returns the gold after.}
	String g = AoT_Guilds.DataPath()
	Int n = JsonUtil.IntListCount(g, "aot_vendor_gold_by_rank")
	If !akChest || n < 1
		Return -1
	EndIf
	Int r = aiRank
	If r >= n
		r = n - 1
	EndIf
	Int want = JsonUtil.IntListGet(g, "aot_vendor_gold_by_rank", r)
	Form gold = Game.GetForm(0x0000000F)
	Int have = akChest.GetItemCount(gold)
	If have < want
		akChest.AddItem(gold, want - have, True)
	EndIf
	AoT_Core.Log("[AoT] Vendor: purse rank=" + aiRank + " want=" + want + " gold " + have + " -> " + akChest.GetItemCount(gold))
	Return akChest.GetItemCount(gold)
EndFunction

Function SyncDiscount(Int aiRank) Global
	{D680: the player carries the discount perk of the rank only (aot_vendor_discount_perk, 0 = none at F); the perk
	itself is limited to the guild vendors (their faction).}
	String g = AoT_Guilds.DataPath()
	Actor p = Game.GetPlayer()
	Int n = JsonUtil.IntListCount(g, "aot_vendor_discount_perk")
	Perk want = None
	Int i = 0
	While i < n
		Int lid = JsonUtil.IntListGet(g, "aot_vendor_discount_perk", i)
		If lid > 0
			Perk k = Game.GetFormFromFile(lid, GuildsPlugin()) as Perk
			If k
				If i == aiRank
					want = k
					If !p.HasPerk(k)
						p.AddPerk(k)
					EndIf
				ElseIf p.HasPerk(k)
					p.RemovePerk(k)
				EndIf
			EndIf
		EndIf
		i += 1
	EndWhile
	AoT_Core.Log("[AoT] Vendor: discount rank=" + aiRank + " pct=" + JsonUtil.IntListGet(g, "aot_vendor_discount_pct", aiRank) + " perk=" + want)
EndFunction

Bool Function IsBoostLine(String asPlugin, Int aiId) Global
	{The stock lines of the double and triple scrolls (they leave the stock while the rank bonus is off, D675).}
	If asPlugin != GuildsPlugin()
		Return False
	EndIf
	String g = AoT_Guilds.DataPath()
	Return aiId == JsonUtil.GetIntValue(g, "aot_shop_double", -1) || aiId == JsonUtil.GetIntValue(g, "aot_shop_triple", -1)
EndFunction

Function PruneBoost(ObjectReference akChest) Global
	{With the rank bonus off, the double and triple scrolls leave the vendor's chest.}
	If !akChest || AoT_Core.RankBonusOn()
		Return
	EndIf
	Int gone = 0
	Form d = Own("aot_shop_double")
	Form t = Own("aot_shop_triple")
	If d && akChest.GetItemCount(d) > 0
		gone += akChest.GetItemCount(d)
		akChest.RemoveItem(d, akChest.GetItemCount(d), True)
	EndIf
	If t && akChest.GetItemCount(t) > 0
		gone += akChest.GetItemCount(t)
		akChest.RemoveItem(t, akChest.GetItemCount(t), True)
	EndIf
	AoT_Core.Log("[AoT] Vendor: boost lines pruned (rank bonus off), removed " + gone)
EndFunction

Function Weekly(ObjectReference akChest, Int aiRank) Global
	{D681: at rank S, one rare piece per aot_vendor_weekly_days game days, from the weekly list in turn, quantity 1.
	A new week takes the last week's piece out of the chest (if still there) and puts the new one in; a piece bought
	comes back only with the next week.}
	String g = AoT_Guilds.DataPath()
	Int n = JsonUtil.StringListCount(g, "aot_vendor_weekly_form")
	If !akChest || n < 1 || aiRank < 6
		Return
	EndIf
	Int days = JsonUtil.GetIntValue(g, "aot_vendor_weekly_days", 7)
	If days < 1
		days = 7
	EndIf
	Int week = (Utility.GetCurrentGameTime() / days as Float) as Int
	Int last = StorageUtil.GetIntValue(None, "aot_vendor_week", -1)
	If week == last
		Return
	EndIf
	If last >= 0
		Form old = WeeklyItem(last % n)
		If old && akChest.GetItemCount(old) > 0
			akChest.RemoveItem(old, akChest.GetItemCount(old), True)
		EndIf
	EndIf
	Int i = week % n
	Form item = WeeklyItem(i)
	StorageUtil.SetIntValue(None, "aot_vendor_week", week)
	If !item
		AoT_Core.Log("[AoT] Vendor: week=" + week + " item " + i + " not found, none added")
		Return
	EndIf
	If akChest.GetItemCount(item) < 1
		akChest.AddItem(item, 1, True)
	EndIf
	AoT_Core.Log("[AoT] Vendor: week=" + week + " item=" + i + " " + JsonUtil.StringListGet(g, "aot_vendor_weekly_name", i) + " " + item + " have=" + akChest.GetItemCount(item))
EndFunction

Form Function WeeklyItem(Int i) Global
	String g = AoT_Guilds.DataPath()
	String plugin = JsonUtil.StringListGet(g, "aot_vendor_weekly_plugin", i)
	Int fid = AoT_GuildVendorPlayerAlias.Hex(JsonUtil.StringListGet(g, "aot_vendor_weekly_form", i))
	If plugin == "" || fid < 0 || !Game.IsPluginInstalled(plugin)
		Return None
	EndIf
	Return Game.GetFormFromFile(fid, plugin)
EndFunction
