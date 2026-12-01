Scriptname AoT_QF_LALStart extends Quest Hidden
{Fase 18 etapa 3 (D221, D222), etapa 16 (D320 to D323) and its fix 1 (D355 to D358): stage 10 of AoT_LALStartQuest, run by the LAL chargen
quest after the bed. Outfits the player, puts them in front of the attendant of the hall of the hold picked at the
statue (or of one drawn among the halls whose plugin is installed), and enrols them through the same join the
attendant runs (AoT_Attendant.RunAction 7). The world goes back to LAL before the move, which waits for the
chargen stage that keeps the prison failsafe of LAL from moving the player back to the cell.}

Quest Property RumorsOfWarQuest Auto
Armor Property Cuirass Auto
Armor Property Boots Auto
Armor Property Gauntlets Auto
Armor Property Helmet Auto
Weapon Property Sword Auto
Potion Property HealingPotion Auto
MiscObject Property Gold Auto
ObjectReference Property FallbackMarker Auto

Int Property SpotIndex = 3 AutoReadOnly

String Function PickKey() Global
	{D321: the StorageUtil key (on None) where the statue line keeps the hold picked; "" = draw one.}
	Return "aot_lal_start_hold"
EndFunction

Int Function HallRowOf(String asHold) Global
	{D322: the row of asHold in the table of halls, -1 when it has no row or its plugin is not installed.}
	String path = AoT_Attendant.HallsPath()
	Int i = JsonUtil.StringListFind(path, "aot_hall_holds", asHold)
	If i < 0
		Return -1
	EndIf
	String plug = JsonUtil.GetStringValue(path, "aot_hall_plugin_" + i, "")
	If plug == "" || !Game.IsPluginInstalled(plug)
		Return -1
	EndIf
	Return i
EndFunction

String Function DrawHold() Global
	{D322: one hold drawn among the rows of the table of halls whose plugin is installed; "" when there is none.}
	String path = AoT_Attendant.HallsPath()
	Int n = JsonUtil.StringListCount(path, "aot_hall_holds")
	Int ok = 0
	Int i = 0
	While i < n
		If HallRowOf(JsonUtil.StringListGet(path, "aot_hall_holds", i)) == i
			ok += 1
		EndIf
		i += 1
	EndWhile
	If ok <= 0
		Return ""
	EndIf
	Int k = Utility.RandomInt(0, ok - 1)
	i = 0
	While i < n
		String h = JsonUtil.StringListGet(path, "aot_hall_holds", i)
		If HallRowOf(h) == i
			If k == 0
				Return h
			EndIf
			k -= 1
		EndIf
		i += 1
	EndWhile
	Return ""
EndFunction

String _hold = ""

;BEGIN FRAGMENT Fragment_0
Function Fragment_0()
	Actor player = Game.GetPlayer()
	player.EquipItem(Cuirass, False, True)
	player.EquipItem(Boots, False, True)
	player.EquipItem(Gauntlets, False, True)
	player.EquipItem(Helmet, False, True)
	player.EquipItem(Sword, False, True)
	player.AddItem(HealingPotion, 3, True)
	player.AddItem(Gold, 100, True)
	; D321: the hold picked at the statue; "" means draw one now (D322)
	String hold = StorageUtil.GetStringValue(None, PickKey(), "")
	StorageUtil.UnsetStringValue(None, PickKey())
	String how = "chosen"
	If hold == ""
		hold = DrawHold()
		how = "random"
	EndIf
	AoT_Core.Log("[AoT] LAL start: hold " + hold + " (" + how + ")")
	_hold = hold
	; D356: the world goes back to LAL first (its rumors quest takes the chargen quest to stage 35), and the player is
	; moved from an update of this quest, out of the chain of the chargen stage 30
	RumorsOfWarQuest.RegisterForSingleUpdate(0.25)
	RegisterForSingleUpdate(0.5)
EndFunction
;END FRAGMENT

Event OnUpdate()
	Actor player = Game.GetPlayer()
	String hold = _hold
	; D355, D356: the prison failsafe of LAL moves the player back to the cell when they leave its trigger while the
	; chargen quest is below stage 20; the move waits for that stage, up to 20 s
	Quest chargen = Game.GetFormFromFile(0x000DAF, "Alternate Start - Live Another Life.esp") as Quest
	Int t = 0
	While chargen && chargen.GetStage() < 20 && t < 40
		Utility.Wait(0.5)
		t += 1
	EndWhile
	If chargen
		AoT_Core.Log("[AoT] LAL start: chargen stage " + chargen.GetStage() + " after " + t + " waits")
	EndIf
	; D222: the hall is looked up by hold name in the table of halls; the spot is CounterFront, in front of the attendant
	String path = AoT_Attendant.HallsPath()
	Int i = HallRowOf(hold)
	Cell hall = None
	ObjectReference spot = None
	If i >= 0
		String plug = JsonUtil.GetStringValue(path, "aot_hall_plugin_" + i, "")
		hall = Game.GetFormFromFile(JsonUtil.IntListGet(path, "aot_hall_" + i, 0), plug) as Cell
		spot = Game.GetFormFromFile(JsonUtil.IntListGet(path, "aot_hall_" + i, SpotIndex), plug) as ObjectReference
	EndIf
	If spot && hall
		Bool there = False
		Int tries = 0
		While !there && tries < 3
			tries += 1
			player.MoveTo(spot)
			Int w = 0
			While player.GetParentCell() != hall && w < 20
				Utility.Wait(0.5)
				w += 1
			EndWhile
			AoT_Core.Log("[AoT] LAL start: in the hall of " + hold + " " + (player.GetParentCell() == hall))
			; D357: the failsafe moves 3 s after its trigger is left; the cell is read again past that, and a move back is undone
			Utility.Wait(4.0)
			there = player.GetParentCell() == hall
			If !there
				AoT_Core.Log("[AoT] LAL start: not in the hall of " + hold + " after the wait (try " + tries + ")")
			EndIf
		EndWhile
	Else
		AoT_Core.Log("[AoT] LAL start: no hall of " + hold + " in the table, fallback marker")
		player.MoveTo(FallbackMarker)
	EndIf
	; D221, D323: the same join the attendant runs; it stamps the hold of the hall the player stands in (StampJoinHold)
	AoT_Attendant.RunAction(7, 0)
	; D358: a member never starts without the hold of the crest; outside a hall it is the hold picked or drawn
	If hold != "" && AoT_Core.IsMember() && StorageUtil.GetStringValue(None, "aot_join_hold", "") == "" && AoT_Core._CanWrite()
		StorageUtil.SetStringValue(None, "aot_join_hold", hold)
		AoT_Core.Log("[AoT] LAL start: join hold " + hold + " (outside the hall)")
	EndIf
	AoT_Core.Log("[AoT] LAL start: member=" + AoT_Core.IsMember() + " rank=" + AoT_Core.GetRank())
	Stop()
EndEvent
