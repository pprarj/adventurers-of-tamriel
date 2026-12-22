Scriptname AoT_SharedChest extends ObjectReference
{The chest of the vault of a guild hall (Fase 22 etapa 14, D1345). It holds nothing itself: it opens the one
shared container of all the halls, a persistent reference in a cell of its own named in halls.json
(aot_shared_chest in the plugin aot_shared_plugin). The container is opened where it stands; if the container
menu does not come up that way, the container is brought under this chest, opened, and sent back to its marker
(aot_shared_home) when the menu closes.}

Int Property MinRank = 5 Auto
{Rank that opens the vault chest: 5 is A (0 F .. 6 S, AoT_Core.GetRank).}

ObjectReference box

Event OnInit()
	BlockActivation()
EndEvent

Event OnLoad()
	BlockActivation()
EndEvent

ObjectReference Function SharedRef(String asKey) Global
	{A reference of the shared container named in halls.json, or None.}
	String path = AoT_Attendant.HallsPath()
	String plug = JsonUtil.GetStringValue(path, "aot_shared_plugin", "")
	If plug == "" || !Game.IsPluginInstalled(plug)
		Return None
	EndIf
	Return Game.GetFormFromFile(JsonUtil.GetIntValue(path, asKey, 0), plug) as ObjectReference
EndFunction

Event OnActivate(ObjectReference akActionRef)
	Actor player = Game.GetPlayer()
	If akActionRef != player
		Return
	EndIf
	Int rank = AoT_Core.GetRank()
	If !AoT_Core.IsMember() || rank < MinRank
		AoT_Core.Log("[AoT] SharedChest refused " + Self + " rank=" + rank + " member=" + AoT_Core.IsMember())
		Debug.Notification(AoT_Core.T("$AoT_Msg_VaultRank", "The vault is open to adventurers of rank A and above."))
		Return
	EndIf
	box = SharedRef("aot_shared_chest")
	If !box
		AoT_Core.Log("[AoT] SharedChest missing " + Self)
		Return
	EndIf
	box.Activate(player)
	Utility.WaitMenuMode(0.5)
	If UI.IsMenuOpen("ContainerMenu")
		AoT_Core.Log("[AoT] SharedChest remote " + Self + " box=" + box + " items=" + box.GetNumItems())
		Return
	EndIf
	AoT_Core.Log("[AoT] SharedChest fallback " + Self + " box=" + box)
	RegisterForMenu("ContainerMenu")
	box.MoveTo(Self, 0.0, 0.0, -192.0)
	box.Activate(player)
EndEvent

Event OnMenuClose(String asMenuName)
	If asMenuName != "ContainerMenu"
		Return
	EndIf
	UnregisterForMenu("ContainerMenu")
	ObjectReference home = SharedRef("aot_shared_home")
	If box && home
		box.MoveTo(home)
	EndIf
	AoT_Core.Log("[AoT] SharedChest home " + box + " at " + home + " items=" + box.GetNumItems())
EndEvent
