Scriptname AoT_ReloadPlayerAlias extends ReferenceAlias
{D238: the player alias of AoT_ReloadQuest (Start Game Enabled). SkyUI calls OnGameReload on a load only from a player
alias of the config quest itself (SKI_PlayerLoadGameAlias), and AoT_MCMQuest has none (D237); this alias makes that call
on every load. OnInit covers the first load of a save made before this quest existed: the quest starts during that
load, after the load event went out. On a new game AoT_MCM.OnInit makes the same call once more; every step of
OnGameReload can run twice.}

Event OnInit()
	Reload()
EndEvent

Event OnPlayerLoadGame()
	Reload()
EndEvent

Function Reload()
	AoT_MCM mcm = Game.GetFormFromFile(0x000F5A, "AdventurersOfTamriel.esp") as AoT_MCM
	If mcm
		mcm.OnGameReload()
	Else
		Debug.Trace("[AoT] Reload: AoT_MCMQuest not found, OnGameReload not called")
	EndIf
EndFunction
