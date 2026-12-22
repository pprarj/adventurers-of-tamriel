Scriptname AoT_Core Hidden
{Adventurers of Tamriel core: rank, points and the single global wallet.
Global functions only. State lives in the PapyrusUtil co-save (StorageUtil);
the scoring table lives in Data/Config/AdventurersOfTamriel/points.json (JsonUtil).
The persisted format is irreversible: see DEVELOPMENT.md, "Persisted state".}

; ---------------------------------------------------------------------------
; Identifiers
; ---------------------------------------------------------------------------
; Ranks: 0 F, 1 E, 2 D, 3 C, 4 B, 5 A, 6 S.
; Bands: 0 Low, 1 Med, 2 High, 3 VeryHigh, 4 own rank-A contract, 5 own rank-S contract.
; Contract states: 1 open, 2 completed, 3 abandoned, 4 expired, 5 void (never stood, no points; D025).

Int Function SchemaCode() Global
	{Persisted-format version this build writes.}
	Return 2
EndFunction

String Function TablePath() Global
	{JsonUtil path of the scoring table, relative to Data/SKSE/Plugins/StorageUtilData.}
	Return "../../../Config/AdventurersOfTamriel/points"
EndFunction

Int Function MaxRank() Global
	Return 6
EndFunction

Int Function MaxBand() Global
	Return 5
EndFunction

; ---------------------------------------------------------------------------
; Reads
; ---------------------------------------------------------------------------

Int Function SchemaVersion() Global
	{Schema stored in this save; 0 when the core never wrote anything.}
	Return StorageUtil.GetIntValue(None, "aot_schema", 0)
EndFunction

Int Function GetRank() Global
	{Current rank, 0 (F) to 6 (S). Global: one wallet for every branch.}
	Return StorageUtil.GetIntValue(None, "aot_rank", 0)
EndFunction

Int Function GetAdventurerRank(Actor akActor) Global
	{Guild rank of any actor, 0 (F) to 6 (S), or -1 when the actor has no rank (not a member, None, or the
	adventurers plugin is not loaded). -1 is never F: F is 0. An NPC carries its rank as its rank in the
	guild faction (AoT_GuildFaction), so a mod without this script can read it with GetFactionRank. The player
	is not in that faction (D-14: one wallet); for the player this returns GetRank() once the player has
	joined (the first contract stamps the join day), and -1 before that.}
	If akActor == None
		Return -1
	EndIf
	If akActor == Game.GetPlayer()
		; D077: the player is a member once the attendant has enrolled them (or an older save already used the guild)
		If IsMember()
			Return GetRank()
		EndIf
		Return -1
	EndIf
	Faction f = Game.GetFormFromFile(0x000E36, "AdventurersOfTamriel.esp") as Faction
	If f == None
		Return -1
	EndIf
	Int r = akActor.GetFactionRank(f)
	If r < 0 || r > 6
		Return -1
	EndIf
	Return r
EndFunction

Bool Function IsMember() Global
	{D077: true when the player is a guild member. A new character becomes one at the attendant ("aot_member" = 1,
	JoinGuild). A save made before that topic existed counts as a member when it already used the guild: any
	points, any rank above F, or any contract ever opened. The join day alone does not count: reading the card
	stamps it (JoinedDay), so it proves nothing about joining.}
	If StorageUtil.GetIntValue(None, "aot_member", 0) == 1
		Return True
	EndIf
	If StorageUtil.GetIntValue(None, "aot_points", 0) > 0 || StorageUtil.GetIntValue(None, "aot_rank", 0) > 0
		Return True
	EndIf
	Return ContractCount() > 0
EndFunction

Bool Function JoinGuild() Global
	{D077: enrols the player at rank F. True when this call enrolled them; false when they already were a member
	or the save cannot be written. Stamps the join day; points and rank stay as they are (0 and F for a new character).}
	If IsMember()
		Return False
	EndIf
	If !_CanWrite()
		Return False
	EndIf
	StorageUtil.SetIntValue(None, "aot_member", 1)
	JoinedDay()
	InvalidateBoards()
	SyncRankBonus("join")
	Return True
EndFunction

Int Function GetPoints() Global
	{Points earned inside the current rank. Never below 0.}
	Return StorageUtil.GetIntValue(None, "aot_points", 0)
EndFunction

Int Function JoinedDay() Global
	{Game day the player joined the guild (D015). A save that never stamped it gets
	today's day on this first read, and keeps it from then on.}
	If StorageUtil.HasIntValue(None, "aot_joined_day")
		Return StorageUtil.GetIntValue(None, "aot_joined_day", 0)
	EndIf
	Int today = Utility.GetCurrentGameTime() as Int
	If _CanWrite()
		StorageUtil.SetIntValue(None, "aot_joined_day", today)
	EndIf
	Return today
EndFunction

Int Function CardSlots() Global
	{How many perk trees the card shows at most.}
	Return 5
EndFunction

Int Function SkillCount() Global
	{The 18 skills, by the engine's enum names (the form Lodestone's perk-tree
	functions take).}
	Return 18
EndFunction

String Function SkillEnumName(Int aiIndex) Global
	{Engine enum name of skill aiIndex (0 to 17); "" for a bad index.}
	If aiIndex == 0
		Return "OneHanded"
	ElseIf aiIndex == 1
		Return "TwoHanded"
	ElseIf aiIndex == 2
		Return "Marksman"
	ElseIf aiIndex == 3
		Return "Block"
	ElseIf aiIndex == 4
		Return "Smithing"
	ElseIf aiIndex == 5
		Return "HeavyArmor"
	ElseIf aiIndex == 6
		Return "LightArmor"
	ElseIf aiIndex == 7
		Return "Pickpocket"
	ElseIf aiIndex == 8
		Return "Lockpicking"
	ElseIf aiIndex == 9
		Return "Sneak"
	ElseIf aiIndex == 10
		Return "Alchemy"
	ElseIf aiIndex == 11
		Return "Speechcraft"
	ElseIf aiIndex == 12
		Return "Alteration"
	ElseIf aiIndex == 13
		Return "Conjuration"
	ElseIf aiIndex == 14
		Return "Destruction"
	ElseIf aiIndex == 15
		Return "Illusion"
	ElseIf aiIndex == 16
		Return "Restoration"
	ElseIf aiIndex == 17
		Return "Enchanting"
	EndIf
	Return ""
EndFunction

Int Function SkillLevel(String asSkill) Global
	{The player's current level in a skill, by enum name.}
	Return Game.GetPlayer().GetActorValue(asSkill) as Int
EndFunction

String Function GetCardTree(Int aiSlot) Global
	{The skill (engine enum name, e.g. "OneHanded") the player put in slot aiSlot of the
	card; "" when the slot is empty (the card then fills it, D016).}
	If aiSlot < 0 || aiSlot >= CardSlots()
		Return ""
	EndIf
	Return StorageUtil.GetStringValue(None, "aot_card_tree_" + aiSlot, "")
EndFunction

Bool Function SetCardTree(Int aiSlot, String asSkill) Global
	{Puts a skill in a slot; "" empties it. False when the slot is bad, the same skill
	already sits in another slot, or the save is newer than this build.}
	If aiSlot < 0 || aiSlot >= CardSlots()
		Return False
	EndIf
	If !_CanWrite()
		Return False
	EndIf
	If asSkill != ""
		Int i = 0
		While i < CardSlots()
			If i != aiSlot && GetCardTree(i) == asSkill
				Return False
			EndIf
			i += 1
		EndWhile
	EndIf
	StorageUtil.SetStringValue(None, "aot_card_tree_" + aiSlot, asSkill)
	Return True
EndFunction

Int Function LadderStep(Int aiRank) Global
	{Points needed inside aiRank to become eligible for the next rank; -1 at S or on a table error.}
	If aiRank < 0 || aiRank >= MaxRank()
		Return -1
	EndIf
	If JsonUtil.IntListCount(TablePath(), "aot_ladder") <= aiRank
		Debug.Trace("[AoT] table: aot_ladder missing or short")
		Return -1
	EndIf
	Return JsonUtil.IntListGet(TablePath(), "aot_ladder", aiRank)
EndFunction

Bool Function IsPromotionEligible() Global
	{Points enable, the exam promotes: true when the points reached the ladder step of the current rank.}
	Int stepNeeded = LadderStep(GetRank())
	Return stepNeeded >= 0 && GetPoints() >= stepNeeded
EndFunction

Int Function ExamKind(Int aiRank) Global
	{How the promotion out of aiRank is decided (the ladder cut, Fase 8, D-18): 0 no exam, 1 exam in the
	exam room, 2 the emergency call (A to S, Fase 9). -1 on a table error. Data, not code: points.json.}
	If aiRank < 0 || aiRank >= MaxRank()
		Return -1
	EndIf
	If JsonUtil.IntListCount(TablePath(), "aot_exam_required") <= aiRank
		Debug.Trace("[AoT] table: aot_exam_required missing or short")
		Return -1
	EndIf
	Return JsonUtil.IntListGet(TablePath(), "aot_exam_required", aiRank)
EndFunction

Bool Function CanOfferExam() Global
	{True when the attendant may offer the room exam: points enable it and the cut asks for one.}
	Return IsPromotionEligible() && ExamKind(GetRank()) == 1
EndFunction

Bool Function PromoteWithoutExam() Global
	{The ladder steps below the cut: the attendant promotes straight away. Same guard as the exam.}
	If !IsPromotionEligible() || ExamKind(GetRank()) != 0
		Return False
	EndIf
	Return Promote()
EndFunction

Int Function PointsForBand(Int aiBand) Global
	{Points a completed contract of this band is worth; -1 on a bad band or a table error.}
	If aiBand < 0 || aiBand > MaxBand()
		Return -1
	EndIf
	If JsonUtil.IntListCount(TablePath(), "aot_points_by_band") <= aiBand
		Debug.Trace("[AoT] table: aot_points_by_band missing or short")
		Return -1
	EndIf
	Int base = JsonUtil.IntListGet(TablePath(), "aot_points_by_band", aiBand)
	Return ScaleByOption(base, PointsMultiplier())
EndFunction

Int Function GoldForBand(Int aiBand) Global
	{Fase 14 etapa 2, kept for callers of the 1.3 surface: the gold of a combat contract of this band (GoldFor class 0).}
	Return GoldFor(0, aiBand)
EndFunction

; ---------------------------------------------------------------------------
; Gold by class and points by type (Fase 18 etapa 19, D400 to D409). Gold classes: 0 combat (dungeon, situation and
; emergency contracts), 1 client (recovery, rescue, ambush and lost item requests), 2 gathering and crafted goods,
; 3 courier. Point types: 0 combat, 1 client, 2 gathering, 3 crafted goods, 4 courier, 5 missive kill or bounty hunt,
; 6 missive retrieve or track, 7 missive courier or gather, 8 missive of a family the table does not know, 9 request of
; a giver met in a hall (D435).
; ---------------------------------------------------------------------------

Int Function GoldClassCount() Global
	Return 4
EndFunction

Int Function PointTypeCount() Global
	Return 10
EndFunction

String Function GoldClassKey(Int aiClass) Global
	{The table key of a gold class; "" for a bad class.}
	If aiClass == 0
		Return "aot_gold_combat"
	ElseIf aiClass == 1
		Return "aot_gold_client"
	ElseIf aiClass == 2
		Return "aot_gold_gather"
	ElseIf aiClass == 3
		Return "aot_gold_courier"
	EndIf
	Return ""
EndFunction

String Function GoldClassName(Int aiClass) Global
	If aiClass == 0
		Return "combat"
	ElseIf aiClass == 1
		Return "client"
	ElseIf aiClass == 2
		Return "gather"
	ElseIf aiClass == 3
		Return "courier"
	ElseIf aiClass == -1
		Return "missive"
	EndIf
	Return "class" + aiClass
EndFunction

String Function PointTypeName(Int aiType) Global
	If aiType == 0
		Return "combat"
	ElseIf aiType == 1
		Return "client"
	ElseIf aiType == 2
		Return "gather"
	ElseIf aiType == 3
		Return "crafted"
	ElseIf aiType == 4
		Return "courier"
	ElseIf aiType == 5
		Return "missive-kill"
	ElseIf aiType == 6
		Return "missive-retrieve"
	ElseIf aiType == 7
		Return "missive-courier"
	ElseIf aiType == 8
		Return "missive-other"
	ElseIf aiType == 9
		Return "request"
	EndIf
	Return "none"
EndFunction

String Function BandLetter(Int aiBand) Global
	{F to A for the bands 0 to 5, the letters the gold table uses.}
	If aiBand == 0
		Return "F"
	ElseIf aiBand == 1
		Return "E"
	ElseIf aiBand == 2
		Return "D"
	ElseIf aiBand == 3
		Return "C"
	ElseIf aiBand == 4
		Return "B"
	ElseIf aiBand == 5
		Return "A"
	EndIf
	Return "?" + aiBand
EndFunction

Int Function GoldClassPercent(Int aiClass) Global
	{D403: the settings page's multiplier of a gold class, in percent, 0 to 300; 100 by default.}
	Int v = StorageUtil.GetIntValue(None, "aot_opt_gold_pct_" + aiClass, 100)
	If v < 0
		Return 0
	ElseIf v > 300
		Return 300
	EndIf
	Return v
EndFunction

Int Function GoldFor(Int aiClass, Int aiBand) Global
	{D400: the one function every gold payment of the guild goes through. The table of the class (aot_gold_<class>, F to
	A), then the class multiplier of the settings page (D403), then the rank bonus (D231). 0 on a bad class or band. A
	table without the class key (an older points.json) pays the old aot_gold_by_band, with one line in the log (D401).}
	If aiBand < 0 || aiBand > MaxBand()
		Return 0
	EndIf
	String k = GoldClassKey(aiClass)
	If k == ""
		Debug.Trace("[AoT] GoldFor: bad class " + aiClass)
		Return 0
	EndIf
	Int base = 0
	If JsonUtil.IntListCount(TablePath(), k) > aiBand
		base = JsonUtil.IntListGet(TablePath(), k, aiBand)
	ElseIf JsonUtil.IntListCount(TablePath(), "aot_gold_by_band") > aiBand
		Debug.Trace("[AoT] table: " + k + " missing, paying the old aot_gold_by_band")
		base = JsonUtil.IntListGet(TablePath(), "aot_gold_by_band", aiBand)
	Else
		Debug.Trace("[AoT] table: " + k + " missing or short")
		Return 0
	EndIf
	base = ApplyPercent(base, GoldClassPercent(aiClass) - 100)
	; D231: the rank bonus raises the reward by a percentage of the current rank
	Return ApplyPercent(base, RankBonus("aot_bonus_gold_pct"))
EndFunction

Int Function TableWeight(Int aiType) Global
	{D402: the weight of a point type in the table (aot_point_weight); when the entry is missing, 1, or 4 for the request
	(D435: a table from before type 9 keeps the request above the board).}
	If aiType < 0 || aiType >= PointTypeCount()
		Return 1
	EndIf
	If JsonUtil.IntListCount(TablePath(), "aot_point_weight") <= aiType
		Debug.Trace("[AoT] table: aot_point_weight missing or short for type " + aiType)
		If aiType == 9
			Return 4
		EndIf
		Return 1
	EndIf
	Int w = JsonUtil.IntListGet(TablePath(), "aot_point_weight", aiType)
	If w < 0
		Return 0
	EndIf
	Return w
EndFunction

Int Function PointWeight(Int aiType) Global
	{D402, D403: the weight of a point type, 0 to 5: the settings page's value when it set one, else the table's. A type
	outside the list (-1, a caller of the 1.3 surface) weighs 1.}
	If aiType < 0 || aiType >= PointTypeCount()
		Return 1
	EndIf
	String k = "aot_opt_weight_" + aiType
	If StorageUtil.HasIntValue(None, k)
		Int v = StorageUtil.GetIntValue(None, k, 1)
		If v < 0
			Return 0
		ElseIf v > 5
			Return 5
		EndIf
		Return v
	EndIf
	Return TableWeight(aiType)
EndFunction

Int Function PointsFor(Int aiBand, Int aiType) Global
	{D402: points a completed contract is worth: the band's points times the weight of its type, times the points
	multiplier of the settings page. -1 on a bad band or a table error; 0 with weight 0.}
	If aiBand < 0 || aiBand > MaxBand()
		Return -1
	EndIf
	If JsonUtil.IntListCount(TablePath(), "aot_points_by_band") <= aiBand
		Debug.Trace("[AoT] table: aot_points_by_band missing or short")
		Return -1
	EndIf
	Int base = JsonUtil.IntListGet(TablePath(), "aot_points_by_band", aiBand) * PointWeight(aiType)
	Return ScaleByOption(base, PointsMultiplier())
EndFunction

Function LogDelivery(Int aiId, Int aiClass, Int aiBand, String asGold, Int aiType) Global
	{D404: the line of every delivery, always written (the in-game test reads it).}
	Debug.Trace("[AoT] deliver id=" + aiId + " class=" + GoldClassName(aiClass) + " band=" + BandLetter(aiBand) + " gold=" + asGold + " type=" + PointTypeName(aiType) + " weight=" + PointWeight(aiType) + " points=" + ContractDelta(aiId) + " total=" + GetPoints() + "/" + LadderStep(GetRank()) + " rank=" + GetRank())
EndFunction

Function MigrateLadderX3() Global
	{D405: the ladder of 1.4 needs three times the points (aot_ladder x3, table version 4), so the points a save already
	holds inside its rank are multiplied by 3, once. The flag aot_ladder_x3 is written first, so a second call (load and
	write paths both call this) changes nothing. A save newer than this build is left alone.}
	If StorageUtil.HasIntValue(None, "aot_ladder_x3")
		Return
	EndIf
	If StorageUtil.GetIntValue(None, "aot_schema", 0) > SchemaCode()
		Return
	EndIf
	StorageUtil.SetIntValue(None, "aot_ladder_x3", 1)
	Int before = StorageUtil.GetIntValue(None, "aot_points", 0)
	If before > 0
		StorageUtil.SetIntValue(None, "aot_points", before * 3)
	EndIf
	Debug.Trace("[AoT] ladder x3: points " + before + " -> " + StorageUtil.GetIntValue(None, "aot_points", 0) + " rank=" + GetRank())
EndFunction

Int Function ApplyPercent(Int aiValue, Int aiPct) Global
	{D231: aiValue changed by aiPct percent (negative = less), rounded half up in whole numbers (no float: 1.05 is not
	exact in a float, and 52.5 would round down). A positive value never goes below 1; -100 or less gives 0.}
	If aiValue <= 0 || aiPct == 0
		Return aiValue
	EndIf
	If aiPct <= -100
		Return 0
	EndIf
	Int r = (aiValue * (100 + aiPct) + 50) / 100
	If r < 1
		r = 1
	EndIf
	Return r
EndFunction

; ---------------------------------------------------------------------------
; Rank bonus (Fase 18 etapa 4, D231). Table: Data/Config/AdventurersOfTamriel/rank_bonus.json, SUBSTITUTIVE (row N
; is the whole bonus of rank N, nothing adds up across ranks). Health, magicka and stamina (D234) are one ability per
; rank (aot_bonus_spell_id), only the current rank's on the player; contract gold (GoldForBand, all zero since D235)
; and guild fees (AoT_Attendant.FeeForBand) read their column at the moment of use. Members only; the settings page
; turns it off.
; ---------------------------------------------------------------------------

String Function BonusPath() Global
	{JsonUtil path of the rank bonus table, relative to Data/SKSE/Plugins/StorageUtilData.}
	Return "../../../Config/AdventurersOfTamriel/rank_bonus"
EndFunction

Bool Function RankBonusOn() Global
	{D231: the rank bonus, on by default. Stored by the settings page (aot_opt_rank_bonus).}
	Return StorageUtil.GetIntValue(None, "aot_opt_rank_bonus", 1) != 0
EndFunction

Int Function RankBonus(String asColumn) Global
	{D231: one column of rank_bonus.json at the player's current rank, 0 when the bonus is off, the player has not
	joined, or the entry is missing. Never below 0.}
	If !RankBonusOn() || !IsMember()
		Return 0
	EndIf
	Int r = GetRank()
	If r < 0 || r > MaxRank()
		Return 0
	EndIf
	If JsonUtil.IntListCount(BonusPath(), asColumn) <= r
		Debug.Trace("[AoT] rank bonus: " + asColumn + " missing or short")
		Return 0
	EndIf
	Int v = JsonUtil.IntListGet(BonusPath(), asColumn, r)
	If v < 0
		Return 0
	EndIf
	Return v
EndFunction

Function SyncRankBonus(String asWhy) Global
	{D231: puts on the player the ability of the current rank and takes every other rank's off (substitutive: one at a
	time). With the bonus off, or before joining, takes all of them off. Idempotent: a load, a promotion, the join and
	the settings page all call it, and an ability already in place is not added twice. No demotion exists (D-21), so a
	rank never goes back and the ability of a lower rank only leaves.}
	Actor p = Game.GetPlayer()
	String path = BonusPath()
	String plugin = JsonUtil.GetStringValue(path, "aot_bonus_plugin", "AdventurersOfTamriel.esp")
	Int want = -1
	If RankBonusOn() && IsMember()
		want = GetRank()
	EndIf
	Int n = JsonUtil.IntListCount(path, "aot_bonus_spell_id")
	If n <= MaxRank()
		Debug.Trace("[AoT] rank bonus: aot_bonus_spell_id missing or short (" + n + ")")
	EndIf
	Int added = 0
	Int removed = 0
	Int i = 0
	While i < n
		Spell s = Game.GetFormFromFile(JsonUtil.IntListGet(path, "aot_bonus_spell_id", i), plugin) as Spell
		If !s
			If i == want
				Debug.Trace("[AoT] rank bonus: no ability for rank " + i + " in " + plugin)
			EndIf
		ElseIf i == want
			If !p.HasSpell(s)
				p.AddSpell(s, False)
				added += 1
			EndIf
		ElseIf p.HasSpell(s)
			p.RemoveSpell(s)
			removed += 1
		EndIf
		i += 1
	EndWhile
	Log("[AoT] rank bonus " + asWhy + ": rank=" + GetRank() + " on=" + RankBonusOn() + " member=" + IsMember() + " ability=" + want + " added=" + added + " removed=" + removed)
EndFunction

String Function RankBonusText() Global
	{D231, D234, D611: the bonus of the current rank as code and number, "health=50;magicka=50;stamina=50;gold=5;fee=15",
	only the columns that are not zero; the page writes the words. "none" with no bonus, "off" when the settings page
	turned it off, "" before joining.}
	If !IsMember()
		Return ""
	EndIf
	If !RankBonusOn()
		Return "off"
	EndIf
	String t = ""
	Int v = RankBonus("aot_bonus_health")
	If v > 0
		t = "health=" + v
	EndIf
	v = RankBonus("aot_bonus_magicka")
	If v > 0
		t = _JoinBonus(t, "magicka=" + v)
	EndIf
	v = RankBonus("aot_bonus_stamina")
	If v > 0
		t = _JoinBonus(t, "stamina=" + v)
	EndIf
	v = RankBonus("aot_bonus_gold_pct")
	If v > 0
		t = _JoinBonus(t, "gold=" + v)
	EndIf
	v = RankBonus("aot_bonus_fee_pct")
	If v > 0
		t = _JoinBonus(t, "fee=" + v)
	EndIf
	If t == ""
		Return "none"
	EndIf
	Return t
EndFunction

String Function _JoinBonus(String asLeft, String asRight) Global
	If asLeft == ""
		Return asRight
	EndIf
	Return asLeft + ";" + asRight
EndFunction

; ---------------------------------------------------------------------------
; Options (D077): the six values of the settings page. They live in the save (StorageUtil, no key
; object), are read at the moment of use and never copied into a property. Missing key = the default.
; ---------------------------------------------------------------------------

Int Function CardKey() Global
	{DirectInput scancode of the card key; 65 (F7) by default.}
	Int k = StorageUtil.GetIntValue(None, "aot_opt_card_key", 65)
	If k == -1
		; D1960: the player cleared the key in the settings page - the card has no key
		Return -1
	ElseIf k < 1 || k > 255
		Return 65
	EndIf
	Return k
EndFunction

Int Function PortraitKey() Global
	{D144: DirectInput scancode of the portrait key; 66 (F8) by default. Its modifier is PortraitModifier() (D1086).}
	Int k = StorageUtil.GetIntValue(None, "aot_opt_portrait_key", 66)
	If k == -1
		; D1960: cleared in the settings page - the portrait has no key
		Return -1
	ElseIf k < 1 || k > 255
		Return 66
	EndIf
	Return k
EndFunction

Int Function CardModifier() Global
	{D093: the modifier the card key needs to OPEN the card: 0 none (default), 1 Shift, 2 Ctrl, 3 Alt.}
	Int m = StorageUtil.GetIntValue(None, "aot_opt_card_mod", 0)
	If m < 0 || m > 3
		Return 0
	EndIf
	Return m
EndFunction

Bool Function ModifierHeld(Int aiMod) Global
	{D1961: True when the modifier aiMod (1 Shift, 2 Ctrl, 3 Alt) is held, left or right; always True with 0.}
	If aiMod == 1
		Return Input.IsKeyPressed(42) || Input.IsKeyPressed(54)
	ElseIf aiMod == 2
		Return Input.IsKeyPressed(29) || Input.IsKeyPressed(157)
	ElseIf aiMod == 3
		Return Input.IsKeyPressed(56) || Input.IsKeyPressed(184)
	EndIf
	Return True
EndFunction

Bool Function CardModifierHeld() Global
	{D093: True when the modifier of CardModifier() is held, left or right; always True with none.}
	Int m = CardModifier()
	If m == 1
		Return Input.IsKeyPressed(42) || Input.IsKeyPressed(54)
	ElseIf m == 2
		Return Input.IsKeyPressed(29) || Input.IsKeyPressed(157)
	ElseIf m == 3
		Return Input.IsKeyPressed(56) || Input.IsKeyPressed(184)
	EndIf
	Return True
EndFunction

Int Function PortraitModifier() Global
	{D1086: the modifier the portrait key needs, 0 none, 1 Shift, 2 Ctrl, 3 Alt. With no value saved it is the card's modifier,
	so a save from before 1.5.1 keeps what it had until the player picks one in the MCM.}
	Int m = StorageUtil.GetIntValue(None, "aot_opt_portrait_mod", -1)
	If m < 0 || m > 3
		Return CardModifier()
	EndIf
	Return m
EndFunction

Bool Function PortraitModifierHeld() Global
	{D1086: True when the modifier of PortraitModifier() is held, left or right; always True with none.}
	Int m = PortraitModifier()
	If m == 1
		Return Input.IsKeyPressed(42) || Input.IsKeyPressed(54)
	ElseIf m == 2
		Return Input.IsKeyPressed(29) || Input.IsKeyPressed(157)
	ElseIf m == 3
		Return Input.IsKeyPressed(56) || Input.IsKeyPressed(184)
	EndIf
	Return True
EndFunction

String Function CardModifierName(Int aiMod) Global
	If aiMod == 1
		Return "Shift"
	ElseIf aiMod == 2
		Return "Ctrl"
	ElseIf aiMod == 3
		Return "Alt"
	EndIf
	Return "no modifier"
EndFunction

Float Function FeeMultiplier() Global
	{Multiplier on the fee of every band, 0 to 3; 1.0 by default. 0 = no fee at all.}
	Float m = StorageUtil.GetFloatValue(None, "aot_opt_fee_mult", 1.0)
	If m < 0.0
		Return 0.0
	ElseIf m > 3.0
		Return 3.0
	EndIf
	Return m
EndFunction

Float Function PointsMultiplier() Global
	{Multiplier on the points of a completed contract, 0.25 to 3; 1.0 by default.}
	Float m = StorageUtil.GetFloatValue(None, "aot_opt_points_mult", 1.0)
	If m < 0.25
		Return 0.25
	ElseIf m > 3.0
		Return 3.0
	EndIf
	Return m
EndFunction

Int Function BoardOffers() Global
	{Contracts the board offers per refresh, 3 to 15; 5 by default. The key aot_board_offers of the save wins over
	the one of contracts.json (D077: the settings page writes it).}
	Int n = StorageUtil.GetIntValue(None, "aot_board_offers", 0)
	If n <= 0
		n = JsonUtil.GetIntValue("../../../Config/AdventurersOfTamriel/contracts", "aot_board_offers", 5)
	EndIf
	If n < 3
		Return 3
	ElseIf n > 15
		Return 15
	EndIf
	Return n
EndFunction

Function InvalidateBoards() Global
	{Fase 14 etapa 2 (B2b): what the boards may offer changed (a fee paid, the join, a promotion). Every board refreshes
	at its next check, on the same game day.}
	StorageUtil.AdjustIntValue(None, "aot_board_epoch", 1)
EndFunction

Bool Function SuppressVanillaBounties() Global
	{D-32 switch, on by default. Stored by the settings page; SyncD32 copies it to AoT_D32Suppress.}
	Return StorageUtil.GetIntValue(None, "aot_opt_d32", 1) != 0
EndFunction

Function SyncD32() Global
	{Fase 14 etapa 2 (D082): the eight vanilla lines that hand out BQ01-04 (steward and innkeeper) show only while the
	global AoT_D32Suppress (main plugin 0xF5E, 1 by default) is 0. It follows the switch.}
	GlobalVariable g = Game.GetFormFromFile(0x000F5E, "AdventurersOfTamriel.esp") as GlobalVariable
	If !g
		Return
	EndIf
	Float v = 0.0
	If SuppressVanillaBounties()
		v = 1.0
	EndIf
	If g.GetValue() != v
		g.SetValue(v)
		Log("[AoT] D-32: AoT_D32Suppress -> " + v)
	EndIf
EndFunction

Bool Function HallSoundOn() Global
	{D124: the murmur of people talking in the halls, on by default. Stored by the settings page; SyncHallSound copies
	it to AoT_HallSoundOn.}
	Return StorageUtil.GetIntValue(None, "aot_opt_hall_sound", 1) != 0
EndFunction

Function SyncHallSound(Bool abRestart = False) Global
	{D124: the murmur's sound descriptor (AoT_HallCrowdLPSD, main plugin 0xF69) plays only while the global
	AoT_HallSoundOn (0xF68, 1 by default) is 1, the condition of the descriptor. The engine reads that condition when the
	marker starts, so with abRestart the marker of the hall the player stands in (a ref of AoT_HallCrowdLP 0xF6A, the
	closest within 4096 units; every hall has one) is disabled and enabled again once the menu is closed.}
	GlobalVariable g = Game.GetFormFromFile(0x000F68, "AdventurersOfTamriel.esp") as GlobalVariable
	If !g
		Return
	EndIf
	Float v = 0.0
	If HallSoundOn()
		v = 1.0
	EndIf
	If g.GetValue() != v
		g.SetValue(v)
		Log("[AoT] hall sound: AoT_HallSoundOn -> " + v)
	EndIf
	If !abRestart
		Return
	EndIf
	Form base = Game.GetFormFromFile(0x000F6A, "AdventurersOfTamriel.esp")
	ObjectReference m = None
	If base
		m = Game.FindClosestReferenceOfTypeFromRef(base, Game.GetPlayer(), 4096.0)
	EndIf
	If !m
		Log("[AoT] hall sound: no marker near the player, AoT_HallSoundOn=" + v)
		Return
	EndIf
	m.DisableNoWait()
	Utility.Wait(0.5)
	m.EnableNoWait()
	Log("[AoT] hall sound: marker " + m + " restarted, AoT_HallSoundOn=" + g.GetValue())
EndFunction

Bool Function DebugLogOn() Global
	{Off by default: the guild's informational lines go to the Papyrus log only when this is on.}
	Return StorageUtil.GetIntValue(None, "aot_opt_debug", 0) != 0
EndFunction

Function Log(String asText) Global
	{Informational line of the guild: written only when the debug option is on. Errors keep Debug.Trace.}
	If DebugLogOn()
		Debug.Trace(asText)
	EndIf
EndFunction

Int Function ScaleByOption(Int aiValue, Float afMult) Global
	{aiValue * afMult rounded to the nearest whole; a positive value never rounds down to 0 unless the multiplier is 0.}
	If aiValue <= 0 || afMult <= 0.0
		Return 0
	EndIf
	Int r = Math.Floor(aiValue * afMult + 0.5) as Int
	If r < 1
		r = 1
	EndIf
	Return r
EndFunction

Int Function BandWeight(Int aiRank, Int aiBand) Global
	{Draw weight of a band for a rank, from the table; -1 on bad arguments or a table error.}
	If aiRank < 0 || aiRank > MaxRank() || aiBand < 0 || aiBand > MaxBand()
		Return -1
	EndIf
	String listKey = "aot_band_weight_rank" + aiRank
	If JsonUtil.IntListCount(TablePath(), listKey) <= aiBand
		Debug.Trace("[AoT] table: " + listKey + " missing or short")
		Return -1
	EndIf
	Return JsonUtil.IntListGet(TablePath(), listKey, aiBand)
EndFunction

Bool Function IsBandPaid(Int aiBand) Global
	{True when the fee of this band was paid.}
	Return StorageUtil.IntListHas(None, "aot_bands_paid", aiBand)
EndFunction

Int Function ContractCount() Global
	{Contracts ever opened. Ids run from 1 to this number.}
	Return StorageUtil.IntListCount(None, "aot_contracts")
EndFunction

Int Function ContractState(Int aiId) Global
	{1 open, 2 completed, 3 abandoned, 4 expired, 5 void; 0 for an unknown id.}
	Int entry = _Entry(aiId)
	If entry <= 0
		Return 0
	EndIf
	Return entry % 8
EndFunction

Int Function ContractBand(Int aiId) Global
	{Band of the contract; -1 for an unknown id.}
	Int entry = _Entry(aiId)
	If entry <= 0
		Return -1
	EndIf
	Return (entry / 8) % 8
EndFunction

Int Function ContractDelta(Int aiId) Global
	{Points the contract actually applied, after the floor; 0 while open or for an unknown id.}
	Int entry = _Entry(aiId)
	If entry <= 0
		Return 0
	EndIf
	Return (entry / 64) - 1024
EndFunction

Int Function FindOpenContract(Quest akQuest) Global
	{Id of the open contract of this quest; 0 when it has none.}
	If !akQuest
		Return 0
	EndIf
	Int id = StorageUtil.GetIntValue(akQuest, "aot_contract_id", 0)
	If id > 0 && ContractState(id) == 1
		Return id
	EndIf
	Return 0
EndFunction

; ---------------------------------------------------------------------------
; Writes
; ---------------------------------------------------------------------------

Int Function OpenContract(Quest akQuest, Int aiBand) Global
	{Registers a contract the player took. Returns its id (1 or more), or 0 on error.
	akQuest may be None for a contract without a quest. Opening a quest whose contract is
	still open returns that same id.}
	If aiBand < 0 || aiBand > MaxBand()
		Debug.Trace("[AoT] OpenContract: bad band " + aiBand)
		Return 0
	EndIf
	If !_CanWrite()
		Return 0
	EndIf
	Int openId = FindOpenContract(akQuest)
	If openId > 0
		Return openId
	EndIf
	JoinedDay()
	Int idx = StorageUtil.IntListAdd(None, "aot_contracts", _Pack(1, aiBand, 0), True)
	If idx < 0
		Debug.Trace("[AoT] OpenContract: ledger append failed")
		Return 0
	EndIf
	Int id = idx + 1
	StorageUtil.IntListAdd(None, "aot_open", id, False)
	If akQuest
		StorageUtil.SetIntValue(akQuest, "aot_contract_id", id)
	EndIf
	; Fase 15 etapa 12 (D107): the abandon list's quest restarts with the new contract
	AoT_Attendant.MarkListDirty("open id=" + id)
	Return id
EndFunction

Bool Function CompleteContract(Int aiId) Global
	{Completed: adds the band's points with weight 1 (the 1.3 surface). The guild's own callers use CompleteContractTyped.
	Acts once per contract, and only while it is open.}
	Return _CloseTyped(aiId, 2, -1)
EndFunction

Bool Function CompleteContractTyped(Int aiId, Int aiType) Global
	{D402: completed, worth the band's points times the weight of aiType (PointsFor). Once per contract, while open.}
	Return _CloseTyped(aiId, 2, aiType)
EndFunction

Bool Function AbandonContract(Int aiId) Global
	{Explicit abandon at the attendant: applies the table's abandon delta, floored. Once per contract.}
	Return _Close(aiId, 3)
EndFunction

Bool Function ExpireContract(Int aiId) Global
	{The other mod's deadline passed: applies the table's expired delta, floored. Once per contract.}
	Return _Close(aiId, 4)
EndFunction

Bool Function AbandonContractTyped(Int aiId, Int aiType) Global
	{D547: AbandonContract that also names the point type of the mission, so the ranking loss is the share of what it
	would give. The rank points are the same as AbandonContract.}
	Return _CloseTyped(aiId, 3, aiType)
EndFunction

Bool Function ExpireContractTyped(Int aiId, Int aiType) Global
	{D547: ExpireContract with the mission's point type (see AbandonContractTyped).}
	Return _CloseTyped(aiId, 4, aiType)
EndFunction

Bool Function VoidContract(Int aiId) Global
	{The contract never stood (its quest was cleaned up before anything happened): closes it
	with no points and no loss. Once per contract.}
	Return _Close(aiId, 5)
EndFunction

Int Function AdjustPoints(Int aiDelta) Global
	{Low-level: adds aiDelta to the points, floored. NOT idempotent - contract events
	go through the contract functions. Returns the delta actually applied.}
	If !_CanWrite()
		Return 0
	EndIf
	Return _Apply(aiDelta)
EndFunction

Bool Function MarkBandPaid(Int aiBand) Global
	{Records the fee of a band as paid. True when it was not paid before.}
	If aiBand < 0 || aiBand > MaxBand()
		Debug.Trace("[AoT] MarkBandPaid: bad band " + aiBand)
		Return False
	EndIf
	If !_CanWrite()
		Return False
	EndIf
	If StorageUtil.IntListHas(None, "aot_bands_paid", aiBand)
		Return False
	EndIf
	Return StorageUtil.IntListAdd(None, "aot_bands_paid", aiBand, False) >= 0
EndFunction

Bool Function Promote() Global
	{The exam's outcome: rank + 1 and the points restart inside the new rank.
	Only when eligible. This is the only writer of the rank, and it never lowers it.}
	If !_CanWrite()
		Return False
	EndIf
	Int current = GetRank()
	If current >= MaxRank() || !IsPromotionEligible()
		Return False
	EndIf
	StorageUtil.SetIntValue(None, "aot_rank", current + 1)
	StorageUtil.SetIntValue(None, "aot_points", 0)
	; D547: the ranking points of the promotion (and of the emergency call, A to S), where the rank is written
	AoT_Guilds.OnPromoted(current, ExamKind(current) == 2)
	InvalidateBoards()
	SyncRankBonus("promotion")
	; Public contract 1.0: tell other mods. numArg = the new rank (0 = F ... 6 = S), strArg empty.
	Game.GetPlayer().SendModEvent("AoT_Promoted", "", (current + 1) as Float)
	Return True
EndFunction

; ---------------------------------------------------------------------------
; Internals
; ---------------------------------------------------------------------------

Function _MigrateBootContract() Global
	{D025: up to the build that opened it on every boot, the first contract (the Whiterun
	bandit camp) opened by itself, with no offer. Such a contract is still open with its
	quest short of the hunt stage (20); it is closed void, once, at the first write.
	The flag is set first: _Close writes, and a write comes back through here.}
	If StorageUtil.HasIntValue(None, "aot_boot_contract_checked")
		Return
	EndIf
	StorageUtil.SetIntValue(None, "aot_boot_contract_checked", 1)
	Quest q = Game.GetFormFromFile(0x000D97, "AdventurersOfTamriel.esp") as Quest
	If !q
		Return
	EndIf
	Int id = FindOpenContract(q)
	If id > 0 && !q.IsStageDone(20)
		Bool ok = _Close(id, 5)
		Debug.Trace("[AoT] boot-opened contract id=" + id + " closed void: " + ok)
	EndIf
EndFunction

Int Function ContractKind(Int aiId) Global
	{Fase 18 etapa 6 (D204, D253): the kind of a ledger entry, read from aot_contract_kind (id * 16 + kind). 0 = a board
	contract: the key is absent in every save before 1.4 and holds only the missions that are not of the board.}
	Int n = StorageUtil.IntListCount(None, "aot_contract_kind")
	Int i = 0
	While i < n
		Int e = StorageUtil.IntListGet(None, "aot_contract_kind", i)
		If e / 16 == aiId
			Return e % 16
		EndIf
		i += 1
	EndWhile
	Return 0
EndFunction

Bool Function SetContractKind(Int aiId, Int aiKind) Global
	{D204, D253: writes the kind of an open ledger entry once. Kind 1 to 15; an id outside the ledger, a kind already
	written or a newer save schema change nothing.}
	If aiId <= 0 || aiId > ContractCount() || aiKind < 1 || aiKind > 15
		Debug.Trace("[AoT] SetContractKind: bad id " + aiId + " or kind " + aiKind)
		Return False
	EndIf
	If ContractKind(aiId) != 0 || !_CanWrite()
		Return False
	EndIf
	StorageUtil.IntListAdd(None, "aot_contract_kind", aiId * 16 + aiKind, True)
	Return True
EndFunction

Bool Function _CanWrite() Global
	{Stamps the schema on the first write; refuses to write over a newer format.}
	Int stored = StorageUtil.GetIntValue(None, "aot_schema", 0)
	If stored == 0
		StorageUtil.SetIntValue(None, "aot_schema", SchemaCode())
		MigrateLadderX3()
		_MigrateBootContract()
		Return True
	EndIf
	If stored > SchemaCode()
		Debug.Trace("[AoT] save schema " + stored + " is newer than this build (" + SchemaCode() + "): not writing")
		Return False
	EndIf
	If stored < SchemaCode()
		; Migration 1 -> 2 (D015): only added keys (aot_joined_day, aot_card_tree_N); nothing
		; that version 1 wrote changes meaning, so the migration is the stamp itself.
		StorageUtil.SetIntValue(None, "aot_schema", SchemaCode())
		Debug.Trace("[AoT] save schema " + stored + " migrated to " + SchemaCode())
	EndIf
	MigrateLadderX3()
	_MigrateBootContract()
	Return True
EndFunction

Int Function _Floor() Global
	Int floorValue = JsonUtil.GetIntValue(TablePath(), "aot_floor", 0)
	If floorValue < 0
		Return 0
	EndIf
	Return floorValue
EndFunction

Int Function _Apply(Int aiDelta) Global
	{Adds aiDelta and cuts at the floor. Returns the delta actually applied.}
	Int floorValue = _Floor()
	Int after = StorageUtil.AdjustIntValue(None, "aot_points", aiDelta)
	If after < floorValue
		StorageUtil.SetIntValue(None, "aot_points", floorValue)
		Return aiDelta + (floorValue - after)
	EndIf
	Return aiDelta
EndFunction

Int Function _Pack(Int aiState, Int aiBand, Int aiDelta) Global
	{One ledger entry: state + 8 * band + 64 * (delta + 1024).}
	Int clamped = aiDelta
	If clamped < -1024
		clamped = -1024
	ElseIf clamped > 1023
		clamped = 1023
	EndIf
	Return aiState + 8 * aiBand + 64 * (clamped + 1024)
EndFunction

Int Function _Entry(Int aiId) Global
	If aiId < 1 || aiId > ContractCount()
		Return 0
	EndIf
	Return StorageUtil.IntListGet(None, "aot_contracts", aiId - 1)
EndFunction

Bool Function _Close(Int aiId, Int aiNewState) Global
	Return _CloseTyped(aiId, aiNewState, -1)
EndFunction

Bool Function _CloseTyped(Int aiId, Int aiNewState, Int aiType) Global
	{Moves an open contract to a final state and applies its delta, once. aiType weighs only a completion (D402); the
	abandon and expired deltas of the table do not change. The ranking points follow from here (D547).}
	Int entry = _Entry(aiId)
	If entry <= 0 || entry % 8 != 1
		Return False
	EndIf
	If !_CanWrite()
		Return False
	EndIf
	Int band = (entry / 8) % 8
	Int delta = 0
	If aiNewState == 2
		delta = PointsFor(band, aiType)
		If delta < 0
			Return False
		EndIf
	ElseIf aiNewState == 3
		delta = JsonUtil.GetIntValue(TablePath(), "aot_delta_abandon", 9999)
	ElseIf aiNewState == 5
		delta = 0
	Else
		delta = JsonUtil.GetIntValue(TablePath(), "aot_delta_expired", 9999)
	EndIf
	If delta == 9999
		Debug.Trace("[AoT] table: loss delta missing")
		Return False
	EndIf
	; Claim the contract: IntListRemove is one native call that returns how many instances it
	; removed, so of two callers racing on the same id only one sees 1. IntListSet cannot do
	; this: it returns the value just written, not the previous one.
	If StorageUtil.IntListRemove(None, "aot_open", aiId, True) < 1
		Return False
	EndIf
	Int applied = _Apply(delta)
	StorageUtil.IntListSet(None, "aot_contracts", aiId - 1, _Pack(aiNewState, band, applied))
	; Fase 15 etapa 12 (D107): completed, abandoned, expired or void, the contract leaves the abandon list
	AoT_Attendant.MarkListDirty("close id=" + aiId + " state=" + aiNewState)
	AoT_Guilds.OnContractClosed(aiId, aiNewState, band, aiType)
	; Fase 19 etapa M4 (D372, D375): a completion tells its listeners, after the close is written and once per contract
	; (the claim above lets one caller through); numArg is the band. Abandoned, expired and void send nothing.
	If aiNewState == 2
		Game.GetPlayer().SendModEvent("AoT_ContractClosed", "", band as Float)
	EndIf
	Return True
EndFunction

; ---------------------------------------------------------------------------
; Text the player reads (D600 to D603)
; ---------------------------------------------------------------------------
; Every line the player reads goes through T, T1 or T2: the key is looked up in
; Interface/Translations/AdventurersOfTamriel_<LANGUAGE>.txt by Lodestone, and the
; English written here is shown when the key does not resolve (no Lodestone with
; the translator, the table not up yet, the key missing or empty). The key itself
; never reaches the screen. Keys are written with their "{}" as the file holds them.

String Function T(String asKey, String asEnglish) Global
	{The translation of a key with no value, or asEnglish.}
	If Lodestone.GetVersion() < 1033000 || Lodestone.GetTranslationStatus(asKey) != 0
		Return asEnglish
	EndIf
	Return Lodestone.TranslatePlain(asKey)
EndFunction

String Function T1(String asKey, String asEnglish, String asArg) Global
	{The translation of a key with one a slot, filled with asArg; else asEnglish filled the same way.}
	If Lodestone.GetVersion() < 1033000 || Lodestone.GetTranslationStatus(asKey) != 0
		Return _Fill(asEnglish, asArg, "", 1)
	EndIf
	Return Lodestone.TranslateOne(asKey, asArg)
EndFunction

String Function T2(String asKey, String asEnglish, String asArg1, String asArg2) Global
	{The translation of a key with two slots, filled in order; else asEnglish filled the same way.}
	If Lodestone.GetVersion() < 1033000 || Lodestone.GetTranslationStatus(asKey) != 0
		Return _Fill(asEnglish, asArg1, asArg2, 2)
	EndIf
	Return Lodestone.TranslateTwo(asKey, asArg1, asArg2)
EndFunction

String Function _Fill(String asText, String asArg1, String asArg2, Int aiCount) Global
	{The English fallback filled as Lodestone fills a translation: one value takes the last a slot, two values take the
	first two in order. The values are inserted as they are, a slot marker inside one included.}
	Int p1 = StringUtil.Find(asText, "{}")
	If p1 < 0
		Return asText
	EndIf
	If aiCount == 1
		Int nxt = StringUtil.Find(asText, "{}", p1 + 2)
		While nxt >= 0
			p1 = nxt
			nxt = StringUtil.Find(asText, "{}", p1 + 2)
		EndWhile
		Return _Head(asText, p1) + asArg1 + StringUtil.Substring(asText, p1 + 2)
	EndIf
	Int p2 = StringUtil.Find(asText, "{}", p1 + 2)
	If p2 < 0
		Return _Head(asText, p1) + asArg1 + StringUtil.Substring(asText, p1 + 2)
	EndIf
	Return _Head(asText, p1) + asArg1 + StringUtil.Substring(asText, p1 + 2, p2 - p1 - 2) + asArg2 + StringUtil.Substring(asText, p2 + 2)
EndFunction

String Function _Head(String asText, Int aiLen) Global
	{The first aiLen characters ("" for 0: Substring with length 0 means "to the end").}
	If aiLen <= 0
		Return ""
	EndIf
	Return StringUtil.Substring(asText, 0, aiLen)
EndFunction

String Function HoldLabel(String asHold) Global
	{D601: the name of a hold as the player reads it. asHold is the key of halls.json and stays the key everywhere else.}
	If asHold == ""
		Return ""
	EndIf
	Return T("$AoT_Hold_" + asHold, asHold)
EndFunction

String Function MaterialLabel(String asMaterial) Global
	{D601: the name of a rank material (aot_rank_material of points.json) as the player reads it.}
	If asMaterial == ""
		Return ""
	EndIf
	Return T("$AoT_Mat_" + asMaterial, asMaterial)
EndFunction

; D602: the labels the board writes after a note's name. Each starts with one space, written here and not in the file.
String Function NoteBand(Int aiBand) Global
	Return " " + T1("$AoT_Note_Band{}", "[Band {}]", StringUtil.Substring("FEDCBA", aiBand, 1))
EndFunction

String Function NoteAboveRank() Global
	Return " " + T("$AoT_Note_AboveRank", "[Above Rank]")
EndFunction

String Function NoteNear(String asHold) Global
	Return " " + T1("$AoT_Note_Near{}", "[Near {}]", HoldLabel(asHold))
EndFunction

String Function NoteCompany() Global
	{Fase 19 etapa 12 (D576): the mark of a guild-only mission, written last after the other labels. Fase 19 etapa T
	(D1050): "[Your Guild]"; the key keeps its name.}
	Return " " + T("$AoT_Note_Company", "[Your Guild]")
EndFunction

Int Function NoteCut(String asName) Global
	{D602: where the labels of a note's name begin, -1 without one. Both spellings are searched: the English one (a note
	labelled before a translation was installed, or in a save from 1.4.0) and the one this language writes. A label
	with a value is searched by its fixed part, the text before its slot (filled with the slot marker itself, which Lodestone
	inserts as it is).}
	Int cut = _Earlier(-1, StringUtil.Find(asName, " [Band "))
	cut = _Earlier(cut, StringUtil.Find(asName, " [Above Rank]"))
	cut = _Earlier(cut, StringUtil.Find(asName, " [Near "))
	cut = _Earlier(cut, _FindStem(asName, " " + T1("$AoT_Note_Band{}", "[Band {}]", "{}")))
	cut = _Earlier(cut, _FindStem(asName, NoteAboveRank()))
	cut = _Earlier(cut, StringUtil.Find(asName, " [Company]"))
	cut = _Earlier(cut, StringUtil.Find(asName, " [Your Guild]"))
	cut = _Earlier(cut, _FindStem(asName, NoteCompany()))
	Return _Earlier(cut, _FindStem(asName, " " + T1("$AoT_Note_Near{}", "[Near {}]", "{}")))
EndFunction

Int Function _FindStem(String asName, String asLabel) Global
	{The position of asLabel cut before its slot; -1 when what is left is only the space (a label that starts with
	its value has no fixed part to search, and the English spelling still cuts it).}
	String stem = asLabel
	Int at = StringUtil.Find(stem, "{}")
	If at >= 0
		stem = _Head(stem, at)
	EndIf
	If StringUtil.GetLength(stem) < 2
		Return -1
	EndIf
	Return StringUtil.Find(asName, stem)
EndFunction

Int Function _Earlier(Int aiCut, Int aiAt) Global
	If aiAt > 0 && (aiCut < 0 || aiAt < aiCut)
		Return aiAt
	EndIf
	Return aiCut
EndFunction

; ---------------------------------------------------------------------------
; Plugin older than the scripts (D604)
; ---------------------------------------------------------------------------
String Function StalePlugin() Global
	{The first plugin of the Core that is installed and lacks a record it gained in 1.4.0 (most often a translated
	plugin of an older version over this one); "" when every one is current. A plugin not installed is not checked.
	_Missions is new in 1.4.0: no older one exists to be checked.}
	If _Stale("AdventurersOfTamriel.esp", 0x000FCD)
		Return "AdventurersOfTamriel.esp"
	ElseIf _Stale("AdventurersOfTamriel_Interiors1.esp", 0x000EE1)
		Return "AdventurersOfTamriel_Interiors1.esp"
	ElseIf _Stale("AdventurersOfTamriel_Interiors2.esp", 0x000ED3)
		Return "AdventurersOfTamriel_Interiors2.esp"
	ElseIf _Stale("AdventurersOfTamriel_Interiors3.esp", 0x000F6E)
		Return "AdventurersOfTamriel_Interiors3.esp"
	EndIf
	Return ""
EndFunction

Bool Function _Stale(String asFile, Int aiId) Global
	Return Game.IsPluginInstalled(asFile) && !Game.GetFormFromFile(aiId, asFile)
EndFunction

Function WarnStalePlugin(String asWhere) Global
	{D604: one message box per game session when a Core plugin is older than the scripts. Called on load, on opening
	the settings page and on the card key, because an old main plugin has no reload quest. The session is told by the
	play time at which it started (real time minus real hours played), kept in the save: it does not move while one
	save is played, and it changes when another save is loaded or the game starts again.}
	String bad = StalePlugin()
	If bad == ""
		Return
	EndIf
	Float mark = Utility.GetCurrentRealTime() - Game.GetRealHoursPassed() * 3600.0
	Float last = StorageUtil.GetFloatValue(None, "aot_stale_mark", 0.0)
	Debug.Trace("[AoT-F20e1] stale plugin " + bad + " at " + asWhere + " mark=" + mark + " last=" + last)
	If last != 0.0 && Math.Abs(mark - last) < 300.0
		Return
	EndIf
	StorageUtil.SetFloatValue(None, "aot_stale_mark", mark)
	Debug.MessageBox(T1("$AoT_Msg_StalePlugin{}", "Adventurers of Tamriel: {} is older than the mod's scripts, and parts of the guild will be missing. The usual cause is a translation made for another version of the mod installed over this one. Install the translation made for this version, or remove it.", bad))
EndFunction
