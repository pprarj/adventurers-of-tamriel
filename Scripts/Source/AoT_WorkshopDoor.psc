Scriptname AoT_WorkshopDoor extends ObjectReference
{A door of the cellar of a guild hall that opens from a rank up (Fase 22 etapa 13, D1327): the workshop (rank B)
and, since Fase 22 etapa 14, the vault of the storage room (rank A, D1344). Below the rank it stays shut and says
why. Closing an open door is never refused. NPCs are not held: they do not reach the cellar (D1331).}

Int Property MinRank = 4 Auto
{Rank that opens the door: 4 is B (0 F .. 6 S, AoT_Core.GetRank).}

Int Property Kind = 0 Auto
{What the door closes, for the refusal: 0 the workshop, 1 the vault (D1344).}

Event OnInit()
	BlockActivation()
EndEvent

Event OnLoad()
	BlockActivation()
EndEvent

Event OnActivate(ObjectReference akActionRef)
	Actor player = Game.GetPlayer()
	Int rank = AoT_Core.GetRank()
	Int openState = GetOpenState()
	If akActionRef != player || openState == 1 || openState == 2 || (AoT_Core.IsMember() && rank >= MinRank)
		AoT_Core.Log("[AoT] WorkshopDoor open " + Self + " by " + akActionRef + " rank=" + rank + " state=" + openState)
		Activate(akActionRef, True)
		Return
	EndIf
	AoT_Core.Log("[AoT] WorkshopDoor refused " + Self + " kind=" + Kind + " rank=" + rank + " member=" + AoT_Core.IsMember())
	If Kind == 1
		Debug.Notification(AoT_Core.T("$AoT_Msg_VaultRank", "The vault is open to adventurers of rank A and above."))
	Else
		Debug.Notification(AoT_Core.T("$AoT_Msg_WorkshopRank", "The workshop is open to adventurers of rank B and above."))
	EndIf
EndEvent
