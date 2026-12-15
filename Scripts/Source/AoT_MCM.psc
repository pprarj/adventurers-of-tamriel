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
EndEvent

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
; D403: the gold multiplier of each gold class (percent) and the weight of each point type.
Int[] _optGold
Int[] _optWeight

Event OnPageReset(String asPage)
	SetCursorFillMode(TOP_TO_BOTTOM)
	AddHeaderOption("$AoT_MCM_Guild")
	_optKey = AddKeyMapOption("$AoT_MCM_CardKey", AoT_Core.CardKey())
	_optMod = AddMenuOption("$AoT_MCM_CardModifier", ModMenuText(AoT_Core.CardModifier()))
	_optPortrait = AddKeyMapOption("$AoT_MCM_PortraitKey", AoT_Core.PortraitKey())
	_optPortraitMod = AddMenuOption("$AoT_MCM_PortraitModifier", ModMenuText(AoT_Core.PortraitModifier()))
	_optFee = AddSliderOption("$AoT_MCM_FeeMultiplier", AoT_Core.FeeMultiplier(), "x{2}")
	_optPts = AddSliderOption("$AoT_MCM_PointsMultiplier", AoT_Core.PointsMultiplier(), "x{2}")
	_optOffers = AddSliderOption("$AoT_MCM_BoardOffers", AoT_Core.BoardOffers() as Float, "{0}")
	_optRival = AddSliderOption("$AoT_MCM_RivalChance", AoT_Rivals.OptPct() as Float, "{0}")
	_optD32 = AddToggleOption("$AoT_MCM_SuppressBounties", AoT_Core.SuppressVanillaBounties())
	; D124: label by translation key, as the modifier values (D106)
	_optSound = AddToggleOption("$AoT_HallSound", AoT_Core.HallSoundOn())
	_optBonus = AddToggleOption("$AoT_MCM_RankBonus", AoT_Core.RankBonusOn())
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
	If aiOption != _optKey && aiOption != _optPortrait
		Return
	EndIf
	If aiKeyCode < 1 || aiKeyCode > 255
		Return
	EndIf
	; D144: the card key and the portrait key are never the same key
	If aiOption == _optKey && aiKeyCode == AoT_Core.PortraitKey()
		ShowMessage("$AoT_MCM_MsgKeyPortrait", False)
		Return
	ElseIf aiOption == _optPortrait && aiKeyCode == AoT_Core.CardKey()
		ShowMessage("$AoT_MCM_MsgKeyCard", False)
		Return
	EndIf
	If asConflictControl != ""
		If !ShowMessage(AoT_Core.T1("$AoT_MCM_MsgKeyUsed{}", "That key is already used by {}. Use it anyway?", asConflictControl), True)
			Return
		EndIf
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
	If aiOption == _optPortraitMod
		If aiIndex >= 0 && aiIndex <= 3
			StorageUtil.SetIntValue(None, "aot_opt_portrait_mod", aiIndex)
			SetMenuOptionValue(aiOption, ModMenuText(aiIndex))
		EndIf
		Return
	EndIf
	If aiOption == _optMod
		If aiIndex >= 0 && aiIndex <= 3
			StorageUtil.SetIntValue(None, "aot_opt_card_mod", aiIndex)
			SetMenuOptionValue(aiOption, ModMenuText(aiIndex))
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
		StorageUtil.SetIntValue(None, "aot_opt_card_key", 65)
		SetKeyMapOptionValue(aiOption, 65)
		AoT_Card card = CardQuest()
		If card
			card.ApplyKey()
		EndIf
		Return
	ElseIf aiOption == _optPortrait
		; D144: the default F8 only when the card key is not on it
		If AoT_Core.CardKey() == 66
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
		StorageUtil.SetIntValue(None, "aot_opt_card_mod", 0)
		SetMenuOptionValue(aiOption, ModMenuText(0))
		SetMenuOptionValue(_optPortraitMod, ModMenuText(AoT_Core.PortraitModifier()))
		Return
	ElseIf aiOption == _optPortraitMod
		; D1088: the default is no saved value, so the portrait follows the card modifier again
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
