Scriptname AoT_Skills Hidden
{The guild skills (Fase 22, D1192). The natives live in AdventurersOfTamriel.dll; this script holds what Papyrus
decides: which skill is learned, which key or power starts it, and the names of the records. Ids are the order of the
approved list: 1 Backstab, 2 Arrow Spray, 3 Shadow Step, 4 Crosscut Flurry, 5 Stormfire Lunge, 6 Stillblade Counter,
7 Faultline Slam, 8 Elemental Convergence, 9 Arrow Barrage, 10 Arcane Lift, 11 Thunder Lunge (D1677). The records of skill N in the skills
plugin: book 0x810+N, power 0x820+N, power effect 0x830+N, OAR global 0x840+N (D1201).}

; ---------------------------------------------------------------- natives (AdventurersOfTamriel.dll)

Bool Function Start(Int aiId) Global Native
Function Stop(Int aiId) Global Native
Bool Function IsRunning(Int aiId) Global Native
Bool Function IsSupported(Int aiId) Global Native
Float Function CooldownLeft(Int aiId) Global Native
Int Function GetVersion() Global Native
; D1680: the Matter of the skill's family is started (1 Strength, 2 Intelligence, 3 Agility; MatterOf). A Matter not
; installed is not started (D1681).
Bool Function MatterReady(Int aiId) Global Native
Int Function MatterOf(Int aiId) Global Native
; D1715: the plugin of the skill's Matter is loaded, started or not. Buying and learning need only this; using needs
; MatterReady (D1716, D1717).
Bool Function MatterPresent(Int aiId) Global Native
; D1802: the readings behind MatterReady as one short line (present, gpv/prop or global, ready); it also goes to the
; DLL log.
String Function MatterWhy(Int aiId) Global Native
; D1818: the Esc guard of the guild panels (bit 1 the card and its portrait page, bit 4 the guild page). While a bit is
; armed and no game menu is open, the DLL keeps Esc from the game's menu and sends the mod event "AoT_EscGuard" with
; the armed bits as its number. EscGuardState: -1 with the guard not in place, else the armed bits. DLL 1.6.6.
Function EscGuardSet(Int aiBit, Bool abOn) Global Native
Int Function EscGuardState() Global Native

Bool Function EscGuardAvailable() Global
	{D1820: the guard came with DLL 1.6.6; an older DLL keeps the key event alone (the game's menu opens too).}
	Return GetVersion() >= 10606
EndFunction

Function EscGuard(Int aiBit, Bool abOn) Global
	If EscGuardAvailable()
		EscGuardSet(aiBit, abOn)
	EndIf
EndFunction

; D1830: the graph watch of the card in the hand. While on, a sink on every graph of the player writes each AoTCard* and
; AnimObj* event to the DLL log with its time in ms since the watch was armed; CardGraphMark writes a line on the same
; clock; CardGraphSend sends an animation event to the player on the main thread and logs what the graph answered.
; DLL 1.6.7.
Function CardGraphWatch(Bool abOn) Global Native
Function CardGraphMark(String asWhat) Global Native
Function CardGraphSend(String asEvent) Global Native

Bool Function CardGraphAvailable() Global
	{D1830: the watch came with DLL 1.6.7.}
	Return GetVersion() >= 10607
EndFunction

; ---------------------------------------------------------------- catalog

Int Function MaxId() Global
	Return 11
EndFunction

Bool Function Implemented(Int aiId) Global
	{The skills this version carries end to end: ranks E to A, the ten of the approved list (D1192, D1211, D1231) and
	the Thunder Lunge (D1677).}
	Return aiId >= 1 && aiId <= 11
EndFunction

String Function Plugin() Global
	Return "AdventurersOfTamriel_Skills.esp"
EndFunction

Bool Function DllLoaded() Global
	{D1194: a native called without the DLL is an error line in the Papyrus log, so every call is guarded.}
	Return SKSE.GetPluginVersion("AdventurersOfTamriel") > 0
EndFunction

Bool Function Supported(Int aiId) Global
	{The skill can start here: the plugin, the DLL and what the skill needs (OAR for Arrow Spray, D1200).}
	If !Implemented(aiId) || !Game.IsPluginInstalled(Plugin()) || !DllLoaded()
		Return False
	EndIf
	Return IsSupported(aiId)
EndFunction

String Function NameKey(Int aiId) Global
	Return "$AoT_Skill_Name" + aiId
EndFunction

String Function NameEnglish(Int aiId) Global
	If aiId == 1
		Return "Backstab"
	ElseIf aiId == 2
		Return "Arrow Spray"
	ElseIf aiId == 3
		Return "Shadow Step"
	ElseIf aiId == 4
		Return "Crosscut Flurry"
	ElseIf aiId == 5
		Return "Stormfire Lunge"
	ElseIf aiId == 6
		Return "Stillblade Counter"
	ElseIf aiId == 7
		Return "Faultline Slam"
	ElseIf aiId == 8
		Return "Elemental Convergence"
	ElseIf aiId == 9
		Return "Arrow Barrage"
	ElseIf aiId == 10
		Return "Arcane Lift"
	ElseIf aiId == 11
		Return "Thunder Lunge"
	EndIf
	Return ""
EndFunction

String Function Name(Int aiId) Global
	Return AoT_Core.T(NameKey(aiId), NameEnglish(aiId))
EndFunction

Book Function BookOf(Int aiId) Global
	Return Game.GetFormFromFile(0x810 + aiId, Plugin()) as Book
EndFunction

Spell Function PowerOf(Int aiId) Global
	Return Game.GetFormFromFile(0x820 + aiId, Plugin()) as Spell
EndFunction

; ---------------------------------------------------------------- state (the save, StorageUtil)

Bool Function Learned(Int aiId) Global
	Return StorageUtil.GetIntValue(None, "aot_skill_learned_" + aiId, 0) == 1
EndFunction

Function Learn(Int aiId) Global
	{Reading the book. The book also carries the engine's "teaches spell" flag, so the power arrives even before this
	runs (D1203); this records the skill as learned and keeps the power switch on.}
	If !Implemented(aiId) || Learned(aiId)
		Return
	EndIf
	StorageUtil.SetIntValue(None, "aot_skill_learned_" + aiId, 1)
	SetMode(aiId, 0)
	Debug.Notification(AoT_Core.T1("$AoT_Skill_Learned{}", "You learned {}.", Name(aiId)))
	Debug.Trace("[AoT] Skills: learned " + aiId)
	Apply()
EndFunction

Int Function KeyOf(Int aiId) Global
	{D1202: no key by default; the player picks one in the Skills page. The key counts only in the Hotkey mode.}
	Return StorageUtil.GetIntValue(None, "aot_skill_key_" + aiId, -1)
EndFunction

Function SetKey(Int aiId, Int aiKey) Global
	StorageUtil.SetIntValue(None, "aot_skill_key_" + aiId, aiKey)
EndFunction

Int Function ModOf(Int aiId) Global
	{D1961: the modifier the skill's key needs, as the card's: 0 none (the default), 1 Shift, 2 Ctrl, 3 Alt.}
	Int m = StorageUtil.GetIntValue(None, "aot_skill_mod_" + aiId, 0)
	If m < 0 || m > 3
		Return 0
	EndIf
	Return m
EndFunction

Function SetMod(Int aiId, Int aiMod) Global
	StorageUtil.SetIntValue(None, "aot_skill_mod_" + aiId, aiMod)
EndFunction

Int Function ModeOf(Int aiId) Global
	{D1683: how the skill starts - 0 Power (the default), 1 Hotkey; never both, as the Strength Matters page.}
	Int m = StorageUtil.GetIntValue(None, "aot_skill_mode_" + aiId, -1)
	If m == 0 || m == 1
		Return m
	EndIf
	; D1684: a save from before the modes keeps what it used - a key already set is Hotkey, otherwise Power
	If KeyOf(aiId) > 0
		Return 1
	EndIf
	Return 0
EndFunction

Function SetMode(Int aiId, Int aiMode) Global
	{D1683: Power takes the key away; Hotkey takes the power away (Apply).}
	If aiMode != 1
		aiMode = 0
		SetKey(aiId, -1)
		SetMod(aiId, 0)
	EndIf
	StorageUtil.SetIntValue(None, "aot_skill_mode_" + aiId, aiMode)
	AoT_Core.Log("[AoT] Skills: skill " + aiId + " mode=" + aiMode + " key=" + KeyOf(aiId))
EndFunction

Bool Function PowerOn(Int aiId) Global
	Return ModeOf(aiId) == 0
EndFunction

Int Function SkillOfKey(Int aiKey) Global
	{The learned skill in the Hotkey mode bound to a key, or 0.}
	If aiKey < 1
		Return 0
	EndIf
	Int id = 1
	While id <= MaxId()
		If Learned(id) && ModeOf(id) == 1 && KeyOf(id) == aiKey
			Return id
		EndIf
		id += 1
	EndWhile
	Return 0
EndFunction

Int Function SkillOfShortcut(Int aiKey, Int aiMod) Global
	{D1961: the learned skill in the Hotkey mode bound to this key with this modifier, or 0. Two shortcuts clash
	only on the same key and the same modifier, as the card and the portrait (D1902).}
	If aiKey < 1
		Return 0
	EndIf
	Int id = 1
	While id <= MaxId()
		If Learned(id) && ModeOf(id) == 1 && KeyOf(id) == aiKey && ModOf(id) == aiMod
			Return id
		EndIf
		id += 1
	EndWhile
	Return 0
EndFunction

Int Function SkillOfHeldModifier(Int aiKey) Global
	{D1961: the skill on this key whose modifier is held now, or 0; a skill with no modifier never counts here.}
	If aiKey < 1
		Return 0
	EndIf
	Int id = 1
	While id <= MaxId()
		If Learned(id) && ModeOf(id) == 1 && KeyOf(id) == aiKey && ModOf(id) != 0 && AoT_Core.ModifierHeld(ModOf(id))
			Return id
		EndIf
		id += 1
	EndWhile
	Return 0
EndFunction

Int Function SkillOfPress(Int aiKey) Global
	{D1961: the skill a press of this key starts: the one whose modifier is held, else the one with no modifier.}
	Int id = SkillOfHeldModifier(aiKey)
	If id > 0
		Return id
	EndIf
	Return SkillOfShortcut(aiKey, 0)
EndFunction

Bool Function MatterInstalled(Int aiId) Global
	{D1716: the Matter of the skill is installed; false without the DLL (the native would be an error line, D1194).}
	Return DllLoaded() && MatterPresent(aiId)
EndFunction

String Function MatterReason(Int aiId) Global
	{The notice reason for a skill whose Matter is not started (D1682): "started" when the Matter is there and not
	started, "installed" when it is not there (D1718).}
	Int m = 0
	If DllLoaded()
		m = MatterOf(aiId)
	EndIf
	String r = "unsupported"
	If m == 1
		r = "matter_sm"
	ElseIf m == 2
		r = "matter_im"
	ElseIf m == 3
		r = "matter_am"
	Else
		Return r
	EndIf
	If !MatterPresent(aiId)
		r += "_absent"
	EndIf
	Return r
EndFunction

; ---------------------------------------------------------------- the load

Function Sync() Global
	{A power the player has without the learned mark (the book was read before the script ran, or on a save from before
	the scripts) marks the skill learned; a learned skill whose switch is off loses the power the book gave.}
	If !Game.IsPluginInstalled(Plugin())
		Return
	EndIf
	Actor p = Game.GetPlayer()
	Int id = 1
	While id <= MaxId()
		If Implemented(id)
			Spell pw = PowerOf(id)
			If pw && p.HasSpell(pw) && !Learned(id)
				StorageUtil.SetIntValue(None, "aot_skill_learned_" + id, 1)
				SetMode(id, 0)
				Debug.Trace("[AoT] Skills: learned " + id + " (power already held)")
			EndIf
		EndIf
		id += 1
	EndWhile
	Apply()
EndFunction

Function Apply() Global
	{The powers follow the modes (D1683: a skill in the Hotkey mode has no power); the keys are registered by the settings quest (AoT_MCM.ApplySkillKeys).}
	Actor p = Game.GetPlayer()
	Int id = 1
	While id <= MaxId()
		Spell pw = PowerOf(id)
		If pw
			If Learned(id) && PowerOn(id)
				If !p.HasSpell(pw)
					p.AddSpell(pw, False)
				EndIf
			ElseIf p.HasSpell(pw)
				p.RemoveSpell(pw)
			EndIf
		EndIf
		id += 1
	EndWhile
	AoT_MCM mcm = Game.GetFormFromFile(0x000F5A, "AdventurersOfTamriel.esp") as AoT_MCM
	If mcm
		mcm.ApplySkillKeys()
	EndIf
EndFunction

Function NameForms() Global
	{Book, power and effect names through the translation (SetName does not persist: on every load).}
	Int id = 1
	While id <= MaxId()
		If Implemented(id)
			Form b = Game.GetFormFromFile(0x810 + id, Plugin())
			Form pw = Game.GetFormFromFile(0x820 + id, Plugin())
			Form fx = Game.GetFormFromFile(0x830 + id, Plugin())
			If b
				b.SetName(AoT_Core.T1("$AoT_Skill_Book{}", "Guild Manual: {}", Name(id)))
			EndIf
			If pw
				pw.SetName(Name(id))
			EndIf
			If fx
				fx.SetName(Name(id))
			EndIf
		EndIf
		id += 1
	EndWhile
EndFunction

Function Use(Int aiId) Global
	{The key or the power. Learned and supported, the DLL takes it; its refusals come back as AoT_SkillNotice.}
	If !Learned(aiId)
		Return
	EndIf
	If !Supported(aiId)
		Notice(aiId, "unsupported")
		Return
	EndIf
	; D1680, D1682, D1717: using needs the Matter of the skill's family started; a short line says which
	If !MatterReady(aiId)
		; D1803: always written, not behind the debug option, with what was read
		Debug.Trace("[AoT] Skills: skill " + aiId + " refused, matter " + MatterOf(aiId) + " not started: " + MatterWhy(aiId))
		Notice(aiId, MatterReason(aiId))
		Return
	EndIf
	Start(aiId)
EndFunction

Function Notice(Int aiId, String asReason) Global
	{D1197: the DLL writes no text; the line for each reason is here, translated.}
	String en = ""
	If asReason == "busy"
		en = "{} must wait: another guild skill is running."
	ElseIf asReason == "cooldown"
		en = "{} is not ready yet."
	ElseIf asReason == "stamina"
		en = "Not enough stamina for {}."
	ElseIf asReason == "magicka"
		en = "Not enough magicka for {}."
	ElseIf asReason == "weapon_dagger"
		en = "{} needs a dagger in the right hand."
	ElseIf asReason == "weapon_ranged"
		en = "{} needs a bow or a crossbow."
	ElseIf asReason == "ammo"
		en = "{} needs at least three arrows or bolts."
	ElseIf asReason == "ammo_type"
		en = "{} needs arrows with a bow, bolts with a crossbow."
	ElseIf asReason == "no_target"
		en = "{} found no target to strike from behind."
	ElseIf asReason == "state"
		en = "{} needs you standing on firm ground."
	ElseIf asReason == "controls"
		en = "{} cannot start now."
	ElseIf asReason == "yaw"
		en = "{} cannot start while another mod turns the character."
	ElseIf asReason == "weapon_dual_swords"
		en = "{} needs a sword in each hand."
	ElseIf asReason == "weapon_sword"
		en = "{} needs a one-handed sword."
	ElseIf asReason == "weapon_katana"
		en = "{} needs a katana in the right hand and the left hand free."
	ElseIf asReason == "third_person"
		en = "{} needs the third-person camera."
	ElseIf asReason == "no_sight"
		en = "{} needs the target in sight."
	ElseIf asReason == "no_landing"
		en = "{} found no safe ground behind the target."
	ElseIf asReason == "weapon_twohanded"
		en = "{} needs a two-handed weapon."
	ElseIf asReason == "weapon_bow"
		en = "{} needs a bow."
	ElseIf asReason == "ammo_ten"
		en = "{} needs at least ten arrows."
	ElseIf asReason == "hands_busy"
		en = "{} must wait until your hands are free."
	ElseIf asReason == "missing_oar"
		en = "{} needs Open Animation Replacer."
	ElseIf asReason == "unsupported"
		en = "{} is not available in this game."
	ElseIf asReason == "matter_sm"
		en = "{} needs Strength Matters started."
	ElseIf asReason == "matter_im"
		en = "{} needs Intelligence Matters started."
	ElseIf asReason == "matter_am"
		en = "{} needs Agility Matters started."
	ElseIf asReason == "matter_sm_absent"
		en = "{} needs Strength Matters installed and started."
	ElseIf asReason == "matter_im_absent"
		en = "{} needs Intelligence Matters installed and started."
	ElseIf asReason == "matter_am_absent"
		en = "{} needs Agility Matters installed and started."
	Else
		en = "{} could not start."
	EndIf
	Debug.Notification(AoT_Core.T1("$AoT_Skill_" + asReason + "{}", en, Name(aiId)))
EndFunction
