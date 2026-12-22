Scriptname AoT_RankChest extends ObjectReference
{The storage chest of the cellar of a guild hall (Fase 22 etapa 14, D1344): it opens for a member from rank E up;
below that it stays shut and says why. Its base does not respawn, so what the player leaves stays.}

Int Property MinRank = 1 Auto
{Rank that opens the chest: 1 is E (0 F .. 6 S, AoT_Core.GetRank).}

Event OnInit()
	BlockActivation()
EndEvent

Event OnLoad()
	BlockActivation()
EndEvent

Event OnActivate(ObjectReference akActionRef)
	If akActionRef != Game.GetPlayer()
		Return
	EndIf
	Int rank = AoT_Core.GetRank()
	If AoT_Core.IsMember() && rank >= MinRank
		AoT_Core.Log("[AoT] RankChest open " + Self + " rank=" + rank)
		Activate(akActionRef, True)
		Return
	EndIf
	AoT_Core.Log("[AoT] RankChest refused " + Self + " rank=" + rank + " member=" + AoT_Core.IsMember())
	Debug.Notification(AoT_Core.T("$AoT_Msg_ChestRank", "The storage chest is open to adventurers of rank E and above."))
EndEvent
