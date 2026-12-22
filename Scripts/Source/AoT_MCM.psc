Scriptname AoT_MCM extends SKI_ConfigBase
{Settings page of Adventurers of Tamriel. One job in this phase: choose which perk
trees the adventurer card shows (D016). Five menus, one per card column; each lists
the skills whose tree is loaded, plus "(none)". With every menu on "(none)" the card
shows the five skills of highest level. The choice lives in the save (aot_card_tree_N,
AoT_Core.SetCardTree), never in this script.}

Int[] _opt
Bool _optReady = False
String[] _list
String[] _enum
Int _listCount = 0

Event OnConfigInit()
	ModName = "Adventurers of Tamriel"
	SetPages()
EndEvent

; Fase 22 etapa 6 (D1202): the settings gain a second page, Skills. Version 2 gives an existing save the pages.
Int Function GetVersion()
	Return 2
EndFunction

Event OnVersionUpdate(Int aiVersion)
	If aiVersion >= 2
		SetPages()
	EndIf
EndEvent

Function SetPages()
	Pages = new String[2]
	Pages[0] = "$AoT_MCM_PageGuild"
	Pages[1] = "$AoT_MCM_PageSkills"
EndFunction

Event OnGameReload()
	{D116: the MCM quest hears every load (SKI_QuestBase). The DLC places the contracts must not use (contracts.json) are
	added to the forbidden list here too, so a pack installed while the game was off is covered at once. D238: on a load
	the call comes from AoT_ReloadPlayerAlias, the quest itself has no alias (D237).}
	; D239: unconditional probe line, out of the package of 1.4
	Debug.Trace("[AoT] reload start")
	parent.OnGameReload()
	; D121: before any hall loads, the attendant and the examiner leave the Real Names - Extended renaming
	AoT_Hall.ExcludeFromRealNames()
	; D121: and a name Real Names already picked for the 18 refs is given back (a new game, or the first load with 1.2)
	AoT_Hall.RestoreAllRealNames()
	; D117: a missing PapyrusUtil or table of halls is said once per load
	AoT_Attendant att = Game.GetFormFromFile(0x000DB6, "AdventurersOfTamriel.esp") as AoT_Attendant
	If att
		att.NewLoad()
	EndIf
	AoT_ContractsCtl ctl = AoT_ContractsCtl.Get()
	If ctl
		ctl.EnsureForbidden()
	EndIf
	; D124: the global of the hall murmur follows the stored switch (a save from before 1.2 has no switch: on)
	AoT_Core.SyncHallSound()
	; D231: the ability of the current rank follows the rank and the switch (a save from before 1.4 gets it here)
	AoT_Core.SyncRankBonus("load")
	; Fase 22 etapa 11 (D1284): the guild bonus follows the guild's place and the switch
	AoT_GuildPerks.SyncPlayer("load")
	; D405: the points of a save from before the ladder x3 are multiplied by 3, once
	AoT_Core.MigrateLadderX3()
	; D917: the staff a save already holds change into the guild uniform, once
	AoT_Hall.SwapUniforms()
	; Fase 19 etapa S (D1046): the guild boards play the Missives board animation of Immersive Interactions
	AoT_Hall.RegisterBoardsForII()
	; Fase 19 etapa 26 (D924): masters, vendors and Oddvar back on their markers of the plugin, one line per load
	AoT_HoldMarker.LoadPass()
	; D144: the portrait key is registered on a save from before 1.3 too
	AoT_Card card = CardQuest()
	If card
		card.NewLoad()
	EndIf
	; D604: a Core plugin older than the scripts is said once per session
	AoT_Core.WarnStalePlugin("load")
	; Fase 22 etapa 6 (D1197, D1202): the skill refusals come from the DLL as a mod event; names, powers and keys follow
	RegisterForModEvent("AoT_SkillNotice", "OnSkillNotice")
	AoT_Skills.NameForms()
	AoT_Skills.Sync()
EndEvent

Event OnConfigOpen()
	{D604: an old main plugin has no reload quest, so the settings page checks too.}
	AoT_Core.WarnStalePlugin("settings")
EndEvent

; D077 (Fase 14 etapa 1): the six options of the guild. Values live in the save (AoT_Core reads them at the moment
; of use, nothing is copied here); defaults: card key F7, fee x1.0, points x1.0, 5 offers, D-32 on, debug log off.
Int _optKey = 0
Int _optFee = 0
Int _optPts = 0
Int _optOffers = 0
; D587 (Fase 19 etapa 13): the chance of the rival groups, 0 to 50 (25 = the table, 0 = off)
Int _optRival = 0
Int _optD32 = 0
Int _optDebug = 0
Int _optMod = 0
Int _optSound = 0
; D144: the portrait key (the background page). D1086: it has its own modifier, _optPortraitMod.
Int _optPortrait = 0
Int _optPortraitMod = 0
; D231: the rank bonus switch.
Int _optBonus = 0
; Fase 22 etapa 11 (D1284, D1287): the guild bonus switch and the allowance slider.
Int _optGuildBonus = 0
Int _optAllowance = 0
; D403: the gold multiplier of each gold class (percent) and the weight of each point type.
Int[] _optGold
Int[] _optWeight

Event OnPageReset(String asPage)
	If asPage == "$AoT_MCM_PageSkills"
		SkillsPage()
		Return
	EndIf
	SetCursorFillMode(TOP_TO_BOTTOM)
	AddHeaderOption("$AoT_MCM_Guild")
	; D1960: every key line can be cleared
	_optKey = AddKeyMapOption("$AoT_MCM_CardKey", AoT_Core.CardKey(), OPTION_FLAG_WITH_UNMAP)
	_optMod = AddMenuOption("$AoT_MCM_CardModifier", ModMenuText(AoT_Core.CardModifier()))
	_optPortrait = AddKeyMapOption("$AoT_MCM_PortraitKey", AoT_Core.PortraitKey(), OPTION_FLAG_WITH_UNMAP)
	_optPortraitMod = AddMenuOption("$AoT_MCM_PortraitModifier", ModMenuText(AoT_Core.PortraitModifier()))
	_optFee = AddSliderOption("$AoT_MCM_FeeMultiplier", AoT_Core.FeeMultiplier(), "x{2}")
	_optPts = AddSliderOption("$AoT_MCM_PointsMultiplier", AoT_Core.PointsMultiplier(), "x{2}")
	_optOffers = AddSliderOption("$AoT_MCM_BoardOffers", AoT_Core.BoardOffers() as Float, "{0}")
	_optRival = AddSliderOption("$AoT_MCM_RivalChance", AoT_Rivals.OptPct() as Float, "{0}")
	_optD32 = AddToggleOption("$AoT_MCM_SuppressBounties", AoT_Core.SuppressVanillaBounties())
	; D124: label by translation key, as the modifier values (D106)
	_optSound = AddToggleOption("$AoT_HallSound", AoT_Core.HallSoundOn())
	_optBonus = AddToggleOption("$AoT_MCM_RankBonus", AoT_Core.RankBonusOn())
	_optGuildBonus = AddToggleOption("$AoT_MCM_GuildBonus", AoT_GuildPerks.BonusOn())
	_optAllowance = AddSliderOption("$AoT_MCM_Allowance", AoT_GuildPerks.AllowancePct() as Float, "{0}%")
	_optDebug = AddToggleOption("$AoT_MCM_DebugLog", AoT_Core.DebugLogOn())
	; D403: gold by class below the guild options; D1087: the rank points by type go under the perk trees, in the right column
	AddHeaderOption("$AoT_MCM_ContractGold")
	_optGold = new Int[4]
	Int gc = 0
	While gc < AoT_Core.GoldClassCount()
		_optGold[gc] = AddSliderOption(GoldLabel(gc), AoT_Core.GoldClassPercent(gc) as Float, "{0}%")
		gc += 1
	EndWhile
	; D105: the ids SkyUI gave and the value the modifier line shows (R1170 item 1, empty value and menu); debug log only
	AoT_Core.Log("[AoT] MCM: page reset page=" + asPage + " key=" + _optKey + " mod=" + _optMod + " dbg=" + _optDebug + " stored=" + StorageUtil.GetIntValue(None, "aot_opt_card_mod", 0) + " modText=[" + ModMenuText(AoT_Core.CardModifier()) + "]")
	; D189: the perk trees in the right column, from the top of the page (SkyUI: odd positions are the right column)
	SetCursorPosition(1)
	If Lodestone.GetVersion() < 1037000
		AddHeaderOption("$AoT_MCM_PerkTrees")
		AddTextOption("$AoT_MCM_NeedsLodestone", "", OPTION_FLAG_DISABLED)
	Else
		BuildList()
		AddHeaderOption("$AoT_MCM_PerkTreesCard")
		_opt = new Int[5]
		_optReady = True
		Int slot = 0
		While slot < AoT_Core.CardSlots()
			_opt[slot] = AddMenuOption(AoT_Core.T1("$AoT_MCM_Column{}", "Column {}", (slot + 1) as String), Shown(AoT_Core.GetCardTree(slot)))
			slot += 1
		EndWhile
	EndIf
	AddHeaderOption("$AoT_MCM_RankPoints")
	_optWeight = new Int[10]
	Int pt = 0
	While pt < AoT_Core.PointTypeCount()
		_optWeight[pt] = AddSliderOption(WeightLabel(pt), AoT_Core.PointWeight(pt) as Float, "x{0}")
		pt += 1
	EndWhile
EndEvent

Function BuildList()
	{The skills that have a loaded perk tree. Index 0 is "(none)".}
	_list = new String[19]
	_enum = new String[19]
	_list[0] = Shown("")
	_enum[0] = ""
	_listCount = 1
	Int i = 0
	While i < AoT_Core.SkillCount()
		String nm = AoT_Core.SkillEnumName(i)
		If Lodestone.GetPerkTreePerks(nm).Length > 0
			_list[_listCount] = Shown(nm)
			_enum[_listCount] = nm
			_listCount += 1
		EndIf
		i += 1
	EndWhile
EndFunction

String Function Shown(String asSkill)
	{D603: the name of a skill as the menu shows it, through the translation file ($AoT_Skill_<enum name>); the enum
	name stays the value kept in the save.}
	If asSkill == ""
		Return AoT_Core.T("$AoT_MCM_None", "(none)")
	EndIf
	Return AoT_Core.T("$AoT_Skill_" + asSkill, SkillEnglish(asSkill))
EndFunction

String Function SkillEnglish(String asSkill)
	{The English name of a skill, by its engine enum name (AoT_Core.SkillEnumName).}
	If asSkill == "OneHanded"
		Return "One-Handed"
	ElseIf asSkill == "TwoHanded"
		Return "Two-Handed"
	ElseIf asSkill == "Marksman"
		Return "Archery"
	ElseIf asSkill == "HeavyArmor"
		Return "Heavy Armor"
	ElseIf asSkill == "LightArmor"
		Return "Light Armor"
	ElseIf asSkill == "Speechcraft"
		Return "Speech"
	EndIf
	Return asSkill
EndFunction

String Function ModMenuText(Int aiMod)
	{D106: the modifier line and its menu show translation keys (Interface/Translations/AdventurersOfTamriel_*.txt), as
	other SkyUI menus do; the plain strings left the line and the menu empty (R1170 item 1, twice).}
	If aiMod == 1
		Return "$AoT_ModShift"
	ElseIf aiMod == 2
		Return "$AoT_ModCtrl"
	ElseIf aiMod == 3
		Return "$AoT_ModAlt"
	EndIf
	Return "$AoT_ModOff"
EndFunction

Int Function SlotOf(Int aiOption)
	If !_optReady
		Return -1
	EndIf
	Int slot = 0
	While slot < AoT_Core.CardSlots()
		If _opt[slot] == aiOption
			Return slot
		EndIf
		slot += 1
	EndWhile
	Return -1
EndFunction

Int Function GoldIndexOf(Int aiOption)
	{D403: the gold class of a slider of the page, -1 for another option.}
	If !_optGold
		Return -1
	EndIf
	Return _optGold.Find(aiOption)
EndFunction

Int Function WeightIndexOf(Int aiOption)
	{D403: the point type of a slider of the page, -1 for another option.}
	If !_optWeight
		Return -1
	EndIf
	Return _optWeight.Find(aiOption)
EndFunction

String Function GoldLabel(Int aiClass)
	If aiClass == 0
		Return "$AoT_MCM_Gold0"
	ElseIf aiClass == 1
		Return "$AoT_MCM_Gold1"
	ElseIf aiClass == 2
		Return "$AoT_MCM_Gold2"
	EndIf
	Return "$AoT_MCM_Gold3"
EndFunction

String Function WeightLabel(Int aiType)
	If aiType == 0
		Return "$AoT_MCM_Weight0"
	ElseIf aiType == 1
		Return "$AoT_MCM_Weight1"
	ElseIf aiType == 2
		Return "$AoT_MCM_Weight2"
	ElseIf aiType == 3
		Return "$AoT_MCM_Weight3"
	ElseIf aiType == 4
		Return "$AoT_MCM_Weight4"
	ElseIf aiType == 5
		Return "$AoT_MCM_Weight5"
	ElseIf aiType == 6
		Return "$AoT_MCM_Weight6"
	ElseIf aiType == 7
		Return "$AoT_MCM_Weight7"
	ElseIf aiType == 9
		Return "$AoT_MCM_Weight9"
	EndIf
	Return "$AoT_MCM_WeightOther"
EndFunction

AoT_Card Function CardQuest()
	{The card's quest. D093: it lives in the main plugin (AoT_CardQuest 0xF59) since the card plugin joined it (D080);
	the old lookup in AdventurersOfTamriel_Card.esp found nothing, so a new key was never registered.}
	Return Game.GetFormFromFile(0x000F59, "AdventurersOfTamriel.esp") as AoT_Card
EndFunction

Event OnOptionKeyMapChange(Int aiOption, Int aiKeyCode, String asConflictControl, String asConflictName)
	; D1992, D1994: one line per key event of the MCM, written only with the debug log option on - the Unmap (T) arrives as a code below 1
	AoT_Core.Log("[AoT] MCM: keymap option=" + aiOption + " code=" + aiKeyCode + " skill=" + SkillKeyIndex(aiOption) + " conflict=[" + asConflictControl + "]")
	; D1962: Esc is never stored, on any key line - it closes the card and the game's menus
	If aiKeyCode == 1
		ShowMessage("$AoT_MCM_EscReserved", False)
		Return
	EndIf
	If SkillKeyIndex(aiOption) > 0
		SkillKeyChange(aiOption, aiKeyCode, asConflictControl)
		Return
	EndIf
	If aiOption != _optKey && aiOption != _optPortrait
		Return
	EndIf
	If aiKeyCode > 255
		Return
	EndIf
	If aiKeyCode < 1
		; D1960: unmapped - the line keeps no key
		AoT_Core.Log("[AoT] MCM: guild key cleared, option=" + aiOption + " (code " + aiKeyCode + ")")
		If aiOption == _optPortrait
			StorageUtil.SetIntValue(None, "aot_opt_portrait_key", -1)
		Else
			StorageUtil.SetIntValue(None, "aot_opt_card_key", -1)
		EndIf
		SetKeyMapOptionValue(aiOption, -1)
		AoT_Card ucard = CardQuest()
		If ucard
			ucard.ApplyKey()
		EndIf
		Return
	EndIf
	; D144, D1902: the card and the portrait never share the pair key + modifier; Shift+K and K can live together
	Int cm = AoT_Core.CardModifier()
	Int pm = AoT_Core.PortraitModifier()
	Int own = cm
	If aiOption == _optPortrait
		own = pm
	EndIf
	If aiOption == _optKey && aiKeyCode == AoT_Core.PortraitKey() && cm == pm
		ShowMessage("$AoT_MCM_MsgKeyPortrait", False)
		Return
	ElseIf aiOption == _optPortrait && aiKeyCode == AoT_Core.CardKey() && pm == cm
		ShowMessage("$AoT_MCM_MsgKeyCard", False)
		Return
	ElseIf AoT_Skills.SkillOfShortcut(aiKeyCode, own) > 0
		; D1902, D1961: a skill's pair is the same key with the same modifier
		ShowMessage(AoT_Core.T1("$AoT_MCM_MsgKeySkill{}", "That key starts {}. Pick another key.", AoT_Skills.Name(AoT_Skills.SkillOfShortcut(aiKeyCode, own))), False)
		Return
	EndIf
	; D1901: with a modifier the shortcut is not the key another mod or the game uses alone; no question
	If asConflictControl != "" && own == 0
		If !ShowMessage(AoT_Core.T1("$AoT_MCM_MsgKeyUsed{}", "That key is already used by {}. Use it anyway?", asConflictControl), True)
			Return
		EndIf
	ElseIf asConflictControl != ""
		AoT_Core.Log("[AoT] MCM: key " + aiKeyCode + " also used alone by [" + asConflictControl + "], kept with modifier " + own)
	EndIf
	If aiOption == _optPortrait
		StorageUtil.SetIntValue(None, "aot_opt_portrait_key", aiKeyCode)
	Else
		StorageUtil.SetIntValue(None, "aot_opt_card_key", aiKeyCode)
	EndIf
	SetKeyMapOptionValue(aiOption, aiKeyCode)
	AoT_Card card = CardQuest()
	If card
		card.ApplyKey()
	EndIf
EndEvent

Event OnOptionSliderOpen(Int aiOption)
	Int gc = GoldIndexOf(aiOption)
	If gc >= 0
		SetSliderDialogStartValue(AoT_Core.GoldClassPercent(gc) as Float)
		SetSliderDialogDefaultValue(100.0)
		SetSliderDialogRange(0.0, 300.0)
		SetSliderDialogInterval(10.0)
		Return
	EndIf
	Int pt = WeightIndexOf(aiOption)
	If pt >= 0
		SetSliderDialogStartValue(AoT_Core.PointWeight(pt) as Float)
		SetSliderDialogDefaultValue(AoT_Core.TableWeight(pt) as Float)
		SetSliderDialogRange(0.0, 5.0)
		SetSliderDialogInterval(1.0)
		Return
	EndIf
	If aiOption == _optFee
		SetSliderDialogStartValue(AoT_Core.FeeMultiplier())
		SetSliderDialogDefaultValue(1.0)
		SetSliderDialogRange(0.0, 3.0)
		SetSliderDialogInterval(0.25)
	ElseIf aiOption == _optPts
		SetSliderDialogStartValue(AoT_Core.PointsMultiplier())
		SetSliderDialogDefaultValue(1.0)
		SetSliderDialogRange(0.25, 3.0)
		SetSliderDialogInterval(0.25)
	ElseIf aiOption == _optOffers
		SetSliderDialogStartValue(AoT_Core.BoardOffers() as Float)
		SetSliderDialogDefaultValue(5.0)
		SetSliderDialogRange(3.0, 15.0)
		SetSliderDialogInterval(1.0)
	ElseIf aiOption == _optAllowance
		SetSliderDialogStartValue(AoT_GuildPerks.AllowancePct() as Float)
		SetSliderDialogDefaultValue(100.0)
		SetSliderDialogRange(0.0, 200.0)
		SetSliderDialogInterval(10.0)
	ElseIf aiOption == _optRival
		SetSliderDialogStartValue(AoT_Rivals.OptPct() as Float)
		SetSliderDialogDefaultValue(AoT_Guilds.DataInt("aot_rival_opt_default", 25) as Float)
		SetSliderDialogRange(0.0, 50.0)
		SetSliderDialogInterval(1.0)
	EndIf
EndEvent

Event OnOptionSliderAccept(Int aiOption, Float afValue)
	Int gc = GoldIndexOf(aiOption)
	If gc >= 0
		StorageUtil.SetIntValue(None, "aot_opt_gold_pct_" + gc, afValue as Int)
		SetSliderOptionValue(aiOption, AoT_Core.GoldClassPercent(gc) as Float, "{0}%")
		Return
	EndIf
	Int pt = WeightIndexOf(aiOption)
	If pt >= 0
		StorageUtil.SetIntValue(None, "aot_opt_weight_" + pt, afValue as Int)
		SetSliderOptionValue(aiOption, AoT_Core.PointWeight(pt) as Float, "x{0}")
		Return
	EndIf
	If aiOption == _optFee
		StorageUtil.SetFloatValue(None, "aot_opt_fee_mult", afValue)
		SetSliderOptionValue(aiOption, afValue, "x{2}")
		AoT_Attendant.SyncGlobals()
	ElseIf aiOption == _optPts
		StorageUtil.SetFloatValue(None, "aot_opt_points_mult", afValue)
		SetSliderOptionValue(aiOption, afValue, "x{2}")
	ElseIf aiOption == _optOffers
		StorageUtil.SetIntValue(None, "aot_board_offers", afValue as Int)
		SetSliderOptionValue(aiOption, afValue, "{0}")
	ElseIf aiOption == _optRival
		StorageUtil.SetIntValue(None, "aot_opt_rival_pct", afValue as Int)
		SetSliderOptionValue(aiOption, AoT_Rivals.OptPct() as Float, "{0}")
	ElseIf aiOption == _optAllowance
		StorageUtil.SetIntValue(None, "aot_opt_allowance_pct", afValue as Int)
		SetSliderOptionValue(aiOption, AoT_GuildPerks.AllowancePct() as Float, "{0}%")
	EndIf
EndEvent

Event OnOptionSelect(Int aiOption)
	If aiOption == _optD32
		Bool on = !AoT_Core.SuppressVanillaBounties()
		If on
			StorageUtil.SetIntValue(None, "aot_opt_d32", 1)
		Else
			StorageUtil.SetIntValue(None, "aot_opt_d32", 0)
		EndIf
		AoT_Core.SyncD32()
		SetToggleOptionValue(aiOption, on)
	ElseIf aiOption == _optSound
		Bool snd = !AoT_Core.HallSoundOn()
		If snd
			StorageUtil.SetIntValue(None, "aot_opt_hall_sound", 1)
		Else
			StorageUtil.SetIntValue(None, "aot_opt_hall_sound", 0)
		EndIf
		SetToggleOptionValue(aiOption, snd)
		AoT_Core.SyncHallSound(True)
	ElseIf aiOption == _optBonus
		Bool bon = !AoT_Core.RankBonusOn()
		If bon
			StorageUtil.SetIntValue(None, "aot_opt_rank_bonus", 1)
		Else
			StorageUtil.SetIntValue(None, "aot_opt_rank_bonus", 0)
		EndIf
		SetToggleOptionValue(aiOption, bon)
		AoT_Core.SyncRankBonus("settings")
	ElseIf aiOption == _optGuildBonus
		Bool gon = !AoT_GuildPerks.BonusOn()
		If gon
			StorageUtil.SetIntValue(None, "aot_opt_guild_bonus", 1)
		Else
			StorageUtil.SetIntValue(None, "aot_opt_guild_bonus", 0)
		EndIf
		SetToggleOptionValue(aiOption, gon)
		AoT_GuildPerks.SyncPlayer("settings")
	ElseIf aiOption == _optDebug
		Bool dbg = !AoT_Core.DebugLogOn()
		If dbg
			StorageUtil.SetIntValue(None, "aot_opt_debug", 1)
		Else
			StorageUtil.SetIntValue(None, "aot_opt_debug", 0)
		EndIf
		SetToggleOptionValue(aiOption, dbg)
	EndIf
EndEvent

Event OnOptionMenuOpen(Int aiOption)
	AoT_Core.Log("[AoT] MCM: menu open option=" + aiOption + " mod=" + _optMod + " slot=" + SlotOf(aiOption))
	Int smod = SkillModIndex(aiOption)
	If smod > 0
		String[] smods = new String[4]
		Int si = 0
		While si < 4
			smods[si] = ModMenuText(si)
			si += 1
		EndWhile
		SetMenuDialogOptions(smods)
		SetMenuDialogStartIndex(AoT_Skills.ModOf(smod))
		SetMenuDialogDefaultIndex(0)
		Return
	EndIf
	Int sm = SkillModeIndex(aiOption)
	If sm > 0
		SetMenuDialogOptions(SkillModeLabels())
		SetMenuDialogStartIndex(AoT_Skills.ModeOf(sm))
		SetMenuDialogDefaultIndex(0)
		Return
	EndIf
	If aiOption == _optPortraitMod
		String[] pmods = new String[4]
		Int pm = 0
		While pm < 4
			pmods[pm] = ModMenuText(pm)
			pm += 1
		EndWhile
		SetMenuDialogOptions(pmods)
		SetMenuDialogStartIndex(AoT_Core.PortraitModifier())
		SetMenuDialogDefaultIndex(AoT_Core.CardModifier())
		Return
	EndIf
	If aiOption == _optMod
		String[] mods = new String[4]
		Int m = 0
		While m < 4
			mods[m] = ModMenuText(m)
			m += 1
		EndWhile
		AoT_Core.Log("[AoT] MCM: modifier options=[" + mods[0] + "|" + mods[1] + "|" + mods[2] + "|" + mods[3] + "] len=" + mods.Length + " start=" + AoT_Core.CardModifier())
		SetMenuDialogOptions(mods)
		SetMenuDialogStartIndex(AoT_Core.CardModifier())
		SetMenuDialogDefaultIndex(0)
		Return
	EndIf
	Int slot = SlotOf(aiOption)
	If slot < 0
		Return
	EndIf
	String current = AoT_Core.GetCardTree(slot)
	Int start = 0
	Int i = 0
	While i < _listCount
		If _enum[i] == current
			start = i
		EndIf
		i += 1
	EndWhile
	String[] shown = Utility.CreateStringArray(_listCount)
	i = 0
	While i < _listCount
		shown[i] = _list[i]
		i += 1
	EndWhile
	SetMenuDialogOptions(shown)
	SetMenuDialogStartIndex(start)
	SetMenuDialogDefaultIndex(0)
EndEvent

Event OnOptionMenuAccept(Int aiOption, Int aiIndex)
	AoT_Core.Log("[AoT] MCM: menu accept option=" + aiOption + " index=" + aiIndex + " mod=" + _optMod)
	Int smod = SkillModIndex(aiOption)
	If smod > 0
		If aiIndex >= 0 && aiIndex <= 3
			SkillModChange(aiOption, smod, aiIndex)
		EndIf
		Return
	EndIf
	Int sm = SkillModeIndex(aiOption)
	If sm > 0
		; D1683: Power takes the key away, Hotkey the power; the page is redrawn to show or hide the key
		If aiIndex == 0 || aiIndex == 1
			AoT_Skills.SetMode(sm, aiIndex)
			AoT_Skills.Apply()
			ForcePageReset()
		EndIf
		Return
	EndIf
	If aiOption == _optPortraitMod
		If aiIndex >= 0 && aiIndex <= 3
			If ShortcutsClash(AoT_Core.CardModifier(), aiIndex, True)
				Return
			EndIf
			StorageUtil.SetIntValue(None, "aot_opt_portrait_mod", aiIndex)
			SetMenuOptionValue(aiOption, ModMenuText(aiIndex))
		EndIf
		Return
	EndIf
	If aiOption == _optMod
		If aiIndex >= 0 && aiIndex <= 3
			If ShortcutsClash(aiIndex, PortraitModifierAfter(aiIndex), False)
				Return
			EndIf
			StorageUtil.SetIntValue(None, "aot_opt_card_mod", aiIndex)
			SetMenuOptionValue(aiOption, ModMenuText(aiIndex))
			SetMenuOptionValue(_optPortraitMod, ModMenuText(AoT_Core.PortraitModifier()))
			AoT_Core.Log("[AoT] MCM: modifier stored=" + StorageUtil.GetIntValue(None, "aot_opt_card_mod", 0) + " text=[" + ModMenuText(aiIndex) + "]")
		EndIf
		Return
	EndIf
	Int slot = SlotOf(aiOption)
	If slot < 0 || aiIndex < 0 || aiIndex >= _listCount
		Return
	EndIf
	If !AoT_Core.SetCardTree(slot, _enum[aiIndex])
		ShowMessage("$AoT_MCM_MsgTreeShown", False)
		Return
	EndIf
	SetMenuOptionValue(aiOption, Shown(_enum[aiIndex]))
EndEvent

Event OnOptionDefault(Int aiOption)
	Int smod = SkillModIndex(aiOption)
	If smod > 0
		SkillModChange(aiOption, smod, 0)
		Return
	EndIf
	Int sk = SkillKeyIndex(aiOption)
	If sk > 0
		AoT_Skills.SetKey(sk, -1)
		SetKeyMapOptionValue(aiOption, -1)
		ApplySkillKeys()
		Return
	EndIf
	sk = SkillModeIndex(aiOption)
	If sk > 0
		AoT_Skills.SetMode(sk, 0)
		AoT_Skills.Apply()
		ForcePageReset()
		Return
	EndIf
	Int gc = GoldIndexOf(aiOption)
	If gc >= 0
		StorageUtil.UnsetIntValue(None, "aot_opt_gold_pct_" + gc)
		SetSliderOptionValue(aiOption, AoT_Core.GoldClassPercent(gc) as Float, "{0}%")
		Return
	EndIf
	Int pt = WeightIndexOf(aiOption)
	If pt >= 0
		; D403: the default is the table's weight, so the key leaves the save
		StorageUtil.UnsetIntValue(None, "aot_opt_weight_" + pt)
		SetSliderOptionValue(aiOption, AoT_Core.PointWeight(pt) as Float, "x{0}")
		Return
	EndIf
	If aiOption == _optKey
		; D1902: the default F7 only when it is not the pair of the portrait or of a skill
		If (AoT_Core.PortraitKey() == 65 && AoT_Core.CardModifier() == AoT_Core.PortraitModifier()) || AoT_Skills.SkillOfShortcut(65, AoT_Core.CardModifier()) > 0
			Return
		EndIf
		StorageUtil.SetIntValue(None, "aot_opt_card_key", 65)
		SetKeyMapOptionValue(aiOption, 65)
		AoT_Card card = CardQuest()
		If card
			card.ApplyKey()
		EndIf
		Return
	ElseIf aiOption == _optPortrait
		; D144, D1902: the default F8 only when it is not the pair of the card or of a skill
		If (AoT_Core.CardKey() == 66 && AoT_Core.CardModifier() == AoT_Core.PortraitModifier()) || AoT_Skills.SkillOfShortcut(66, AoT_Core.PortraitModifier()) > 0
			Return
		EndIf
		StorageUtil.SetIntValue(None, "aot_opt_portrait_key", 66)
		SetKeyMapOptionValue(aiOption, 66)
		AoT_Card pcard = CardQuest()
		If pcard
			pcard.ApplyKey()
		EndIf
		Return
	ElseIf aiOption == _optMod
		If ShortcutsClash(0, PortraitModifierAfter(0), False)
			Return
		EndIf
		StorageUtil.SetIntValue(None, "aot_opt_card_mod", 0)
		SetMenuOptionValue(aiOption, ModMenuText(0))
		SetMenuOptionValue(_optPortraitMod, ModMenuText(AoT_Core.PortraitModifier()))
		Return
	ElseIf aiOption == _optPortraitMod
		; D1088: the default is no saved value, so the portrait follows the card modifier again
		If ShortcutsClash(AoT_Core.CardModifier(), AoT_Core.CardModifier(), True)
			Return
		EndIf
		StorageUtil.UnsetIntValue(None, "aot_opt_portrait_mod")
		SetMenuOptionValue(aiOption, ModMenuText(AoT_Core.PortraitModifier()))
		Return
	ElseIf aiOption == _optD32
		StorageUtil.SetIntValue(None, "aot_opt_d32", 1)
		AoT_Core.SyncD32()
		SetToggleOptionValue(aiOption, True)
		Return
	ElseIf aiOption == _optSound
		StorageUtil.SetIntValue(None, "aot_opt_hall_sound", 1)
		SetToggleOptionValue(aiOption, True)
		AoT_Core.SyncHallSound(True)
		Return
	ElseIf aiOption == _optBonus
		StorageUtil.SetIntValue(None, "aot_opt_rank_bonus", 1)
		SetToggleOptionValue(aiOption, True)
		AoT_Core.SyncRankBonus("settings")
		Return
	ElseIf aiOption == _optGuildBonus
		StorageUtil.SetIntValue(None, "aot_opt_guild_bonus", 1)
		SetToggleOptionValue(aiOption, True)
		AoT_GuildPerks.SyncPlayer("settings")
		Return
	ElseIf aiOption == _optAllowance
		StorageUtil.UnsetIntValue(None, "aot_opt_allowance_pct")
		SetSliderOptionValue(aiOption, AoT_GuildPerks.AllowancePct() as Float, "{0}%")
		Return
	ElseIf aiOption == _optDebug
		StorageUtil.SetIntValue(None, "aot_opt_debug", 0)
		SetToggleOptionValue(aiOption, False)
		Return
	ElseIf aiOption == _optRival
		StorageUtil.UnsetIntValue(None, "aot_opt_rival_pct")
		SetSliderOptionValue(aiOption, AoT_Rivals.OptPct() as Float, "{0}")
		Return
	EndIf
	Int slot = SlotOf(aiOption)
	If slot < 0
		Return
	EndIf
	AoT_Core.SetCardTree(slot, "")
	SetMenuOptionValue(aiOption, Shown(""))
EndEvent

Event OnOptionHighlight(Int aiOption)
	If SkillKeyIndex(aiOption) > 0
		SetInfoText("$AoT_MCM_InfoSkillKey")
		Return
	ElseIf SkillModIndex(aiOption) > 0
		SetInfoText("$AoT_MCM_InfoSkillModifier")
		Return
	ElseIf SkillModeIndex(aiOption) > 0
		SetInfoText("$AoT_MCM_InfoSkillMode")
		Return
	EndIf
	If aiOption == _optKey
		SetInfoText("$AoT_MCM_InfoCardKey")
	ElseIf aiOption == _optMod
		SetInfoText("$AoT_MCM_InfoCardModifier")
	ElseIf aiOption == _optPortrait
		SetInfoText("$AoT_MCM_InfoPortraitKey")
	ElseIf aiOption == _optPortraitMod
		SetInfoText("$AoT_MCM_InfoPortraitModifier")
	ElseIf aiOption == _optFee
		SetInfoText("$AoT_MCM_InfoFeeMultiplier")
	ElseIf aiOption == _optPts
		SetInfoText("$AoT_MCM_InfoPointsMultiplier")
	ElseIf aiOption == _optOffers
		SetInfoText("$AoT_MCM_InfoBoardOffers")
	ElseIf aiOption == _optD32
		SetInfoText("$AoT_MCM_InfoSuppressBounties")
	ElseIf aiOption == _optSound
		SetInfoText("$AoT_MCM_InfoHallSound")
	ElseIf aiOption == _optBonus
		SetInfoText("$AoT_MCM_InfoRankBonus")
	ElseIf aiOption == _optGuildBonus
		SetInfoText("$AoT_MCM_InfoGuildBonus")
	ElseIf aiOption == _optAllowance
		SetInfoText("$AoT_MCM_InfoAllowance")
	ElseIf aiOption == _optDebug
		SetInfoText("$AoT_MCM_InfoDebugLog")
	ElseIf aiOption == _optRival
		SetInfoText("$AoT_MCM_InfoRivalChance")
	EndIf
	If GoldIndexOf(aiOption) >= 0
		SetInfoText("$AoT_MCM_InfoGold")
	ElseIf WeightIndexOf(aiOption) >= 0
		SetInfoText("$AoT_MCM_InfoWeight")
	EndIf
	If SlotOf(aiOption) >= 0
		SetInfoText("$AoT_MCM_InfoColumn")
	EndIf
EndEvent

; ---------------------------------------------------------------- Skills page (Fase 22 etapa 6, D1202)

Int[] _optSkillKey
Int[] _optSkillMode
Int[] _optSkillMod

Function SkillsPage()
	{D1685: two columns, half the learned skills in each (the left one takes the odd one out). One block per skill: its
	name, how it starts (D1683: Power or Hotkey, never both, as the Strength Matters page) and, in the Hotkey mode only,
	its key and the key's modifier (D1961); in the Power mode two empty rows keep the blocks of the two columns level. A skill not learned does not
	show; with none learned, one line says where the books are.}
	SetCursorFillMode(TOP_TO_BOTTOM)
	_optSkillKey = new Int[12]
	_optSkillMode = new Int[12]
	_optSkillMod = new Int[12]
	If !Game.IsPluginInstalled(AoT_Skills.Plugin()) || !AoT_Skills.DllLoaded()
		AddHeaderOption("$AoT_MCM_Skills")
		AddTextOption("$AoT_MCM_SkillsMissing", "", OPTION_FLAG_DISABLED)
		Return
	EndIf
	Int total = 0
	Int id = 1
	While id <= AoT_Skills.MaxId()
		If AoT_Skills.Learned(id)
			total += 1
		EndIf
		id += 1
	EndWhile
	If total == 0
		AddHeaderOption("$AoT_MCM_Skills")
		AddTextOption("$AoT_MCM_NoSkills", "", OPTION_FLAG_DISABLED)
		Return
	EndIf
	Int left = (total + 1) / 2
	Int shown = 0
	id = 1
	While id <= AoT_Skills.MaxId()
		If AoT_Skills.Learned(id)
			If shown == left
				SetCursorPosition(1)
			ElseIf shown > 0
				AddEmptyOption()
			EndIf
			AddHeaderOption(AoT_Skills.Name(id))
			Int mode = AoT_Skills.ModeOf(id)
			_optSkillMode[id] = AddMenuOption("$AoT_MCM_SkillMode", SkillModeLabel(mode))
			If mode == 1
				_optSkillKey[id] = AddKeyMapOption("$AoT_MCM_SkillKey", AoT_Skills.KeyOf(id), OPTION_FLAG_WITH_UNMAP)
				_optSkillMod[id] = AddMenuOption("$AoT_MCM_SkillModifier", ModMenuText(AoT_Skills.ModOf(id)))
			Else
				AddEmptyOption()
				AddEmptyOption()
			EndIf
			shown += 1
		EndIf
		id += 1
	EndWhile
EndFunction

String[] Function SkillModeLabels()
	String[] labels = new String[2]
	labels[0] = "$AoT_MCM_ModePower"
	labels[1] = "$AoT_MCM_ModeHotkey"
	Return labels
EndFunction

String Function SkillModeLabel(Int aiMode)
	If aiMode == 1
		Return "$AoT_MCM_ModeHotkey"
	EndIf
	Return "$AoT_MCM_ModePower"
EndFunction

Int Function SkillKeyIndex(Int aiOption)
	If !_optSkillKey
		Return 0
	EndIf
	Int id = 1
	While id <= AoT_Skills.MaxId()
		If _optSkillKey[id] == aiOption && aiOption != 0
			Return id
		EndIf
		id += 1
	EndWhile
	Return 0
EndFunction

Int Function SkillModIndex(Int aiOption)
	If !_optSkillMod
		Return 0
	EndIf
	Int id = 1
	While id <= AoT_Skills.MaxId()
		If _optSkillMod[id] == aiOption && aiOption != 0
			Return id
		EndIf
		id += 1
	EndWhile
	Return 0
EndFunction

Function SkillModChange(Int aiOption, Int aiSkill, Int aiMod)
	{D1961: the modifier of a skill's key; refused when the key with it is already the card's, the portrait's or
	another skill's shortcut (same key and same modifier, D1902).}
	Int k = AoT_Skills.KeyOf(aiSkill)
	If k > 0
		If (k == AoT_Core.CardKey() && AoT_Core.CardModifier() == aiMod) || (k == AoT_Core.PortraitKey() && AoT_Core.PortraitModifier() == aiMod)
			ShowMessage("$AoT_MCM_MsgKeyGuild", False)
			Return
		EndIf
		Int other = AoT_Skills.SkillOfShortcut(k, aiMod)
		If other > 0 && other != aiSkill
			ShowMessage(AoT_Core.T1("$AoT_MCM_MsgKeySkill{}", "That key starts {}. Pick another key.", AoT_Skills.Name(other)), False)
			Return
		EndIf
	EndIf
	AoT_Skills.SetMod(aiSkill, aiMod)
	SetMenuOptionValue(aiOption, ModMenuText(aiMod))
	AoT_Core.Log("[AoT] MCM: skill " + aiSkill + " key=" + k + " modifier=" + aiMod)
	ApplySkillKeys()
EndFunction

Int Function SkillModeIndex(Int aiOption)
	If !_optSkillMode
		Return 0
	EndIf
	Int id = 1
	While id <= AoT_Skills.MaxId()
		If _optSkillMode[id] == aiOption && aiOption != 0
			Return id
		EndIf
		id += 1
	EndWhile
	Return 0
EndFunction

Function SkillKeyChange(Int aiOption, Int aiKeyCode, String asConflictControl)
	Int sk = SkillKeyIndex(aiOption)
	If aiKeyCode < 1 || aiKeyCode > 255
		; unmapped: the skill has no key again
		AoT_Core.Log("[AoT] MCM: skill " + sk + " key cleared (code " + aiKeyCode + ")")
		AoT_Skills.SetKey(sk, -1)
		SetKeyMapOptionValue(aiOption, -1)
		ApplySkillKeys()
		Return
	EndIf
	; D1902, D1961: the pair is the same key with the same modifier, against the card, the portrait and the skills
	Int m = AoT_Skills.ModOf(sk)
	If (aiKeyCode == AoT_Core.CardKey() && AoT_Core.CardModifier() == m) || (aiKeyCode == AoT_Core.PortraitKey() && AoT_Core.PortraitModifier() == m)
		ShowMessage("$AoT_MCM_MsgKeyGuild", False)
		Return
	EndIf
	Int other = AoT_Skills.SkillOfShortcut(aiKeyCode, m)
	If other > 0 && other != sk
		ShowMessage(AoT_Core.T1("$AoT_MCM_MsgKeySkill{}", "That key starts {}. Pick another key.", AoT_Skills.Name(other)), False)
		Return
	EndIf
	; D1901, D1961: with a modifier the shortcut is not the key another mod or the game uses alone; no question
	If asConflictControl != "" && m == 0
		If !ShowMessage(AoT_Core.T1("$AoT_MCM_MsgKeyUsed{}", "That key is already used by {}. Use it anyway?", asConflictControl), True)
			Return
		EndIf
	ElseIf asConflictControl != ""
		AoT_Core.Log("[AoT] MCM: skill " + sk + " key " + aiKeyCode + " also used alone by [" + asConflictControl + "], kept with modifier " + m)
	EndIf
	AoT_Skills.SetKey(sk, aiKeyCode)
	SetKeyMapOptionValue(aiOption, aiKeyCode)
	ApplySkillKeys()
EndFunction

Int Function PortraitModifierAfter(Int aiCardMod)
	{D1088: the portrait modifier once the card modifier becomes aiCardMod - its own when saved, the card's otherwise.}
	Int p = StorageUtil.GetIntValue(None, "aot_opt_portrait_mod", -1)
	If p < 0 || p > 3
		Return aiCardMod
	EndIf
	Return p
EndFunction

Bool Function ShortcutsClash(Int aiCardMod, Int aiPortraitMod, Bool abPortrait)
	{D1902: True, with the message shown, when these modifiers would give the card and the portrait the same key and
	modifier, or leave one of them with no modifier on a skill's key (a skill has no modifier). abPortrait: the
	portrait line is the one being changed.}
	If AoT_Core.CardKey() > 0 && AoT_Core.CardKey() == AoT_Core.PortraitKey() && aiCardMod == aiPortraitMod
		If abPortrait
			ShowMessage("$AoT_MCM_MsgKeyCard", False)
		Else
			ShowMessage("$AoT_MCM_MsgKeyPortrait", False)
		EndIf
		Return True
	EndIf
	; D1961: a skill clashes on the same key with the same modifier
	Int sk = 0
	If !abPortrait
		sk = AoT_Skills.SkillOfShortcut(AoT_Core.CardKey(), aiCardMod)
	EndIf
	If sk == 0
		sk = AoT_Skills.SkillOfShortcut(AoT_Core.PortraitKey(), aiPortraitMod)
	EndIf
	If sk > 0
		ShowMessage(AoT_Core.T1("$AoT_MCM_MsgKeySkill{}", "That key starts {}. Pick another key.", AoT_Skills.Name(sk)), False)
		Return True
	EndIf
	Return False
EndFunction

Function ApplySkillKeys()
	{The keys of the learned skills in the Hotkey mode, and only those, are registered on this quest (D1202: none by
	default; D1683: a skill in the Power mode has no key).}
	UnregisterForAllKeys()
	Int id = 1
	While id <= AoT_Skills.MaxId()
		If AoT_Skills.Learned(id) && AoT_Skills.ModeOf(id) == 1 && AoT_Skills.KeyOf(id) > 0
			RegisterForKey(AoT_Skills.KeyOf(id))
		EndIf
		id += 1
	EndWhile
EndFunction

Event OnKeyDown(Int aiKeyCode)
	If Utility.IsInMenuMode() || UI.IsTextInputEnabled()
		Return
	EndIf
	; D1903: the key with the modifier of the card or portrait shortcut on it is theirs, not the skill's
	If aiKeyCode == AoT_Core.CardKey() && AoT_Core.CardModifier() != 0 && AoT_Core.CardModifierHeld()
		Return
	EndIf
	If aiKeyCode == AoT_Core.PortraitKey() && AoT_Core.PortraitModifier() != 0 && AoT_Core.PortraitModifierHeld()
		Return
	EndIf
	; D1961: the skill whose modifier is held, else the one with no modifier
	Int id = AoT_Skills.SkillOfPress(aiKeyCode)
	If id > 0
		AoT_Skills.Use(id)
	EndIf
EndEvent

Event OnSkillNotice(String asEventName, String asReason, Float afId, Form akSender)
	AoT_Skills.Notice(afId as Int, asReason)
EndEvent
