Scriptname AoT_GuildVendorAlias extends ReferenceAlias
{Fase 19 etapa V1 (D663, D665): aliases 1 to 9 of AoT_GuildVendorsQuest, the vendor of each hall. On each load the
vendor goes back on its point (AoT_GuildVendorPlayerAlias.Repose, D332); when the player activates the vendor, the
shared chest is restocked before the barter topic can be chosen.}

Event OnLoad()
	AoT_GuildVendorPlayerAlias p = GetOwningQuest().GetAlias(0) as AoT_GuildVendorPlayerAlias
	Actor a = GetReference() as Actor
	If p && a
		p.Repose(a)
	EndIf
EndEvent

Event OnActivate(ObjectReference akActionRef)
	If akActionRef != Game.GetPlayer()
		Return
	EndIf
	AoT_GuildVendorPlayerAlias p = GetOwningQuest().GetAlias(0) as AoT_GuildVendorPlayerAlias
	If p
		p.Restock("talk")
	EndIf
EndEvent
