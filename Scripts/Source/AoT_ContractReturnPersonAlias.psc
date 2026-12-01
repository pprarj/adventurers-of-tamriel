Scriptname AoT_ContractReturnPersonAlias extends AoT_ContractRescuePersonAlias
{Fase 18 etapa 7b (D267): the person of the rescue that goes back alone (alias 5). The events of the rescue person; each
load of her 3D sets her linked ref again, and the end of her travel package reports the arrival at the hall door.}

Event OnLoad()
	AoT_ContractReturn c = GetOwningQuest() as AoT_ContractReturn
	If c
		c.Reapply("person load")
	EndIf
	Parent.OnLoad()
EndEvent

Event OnPackageEnd(Package akOldPackage)
	AoT_ContractReturn c = GetOwningQuest() as AoT_ContractReturn
	If c
		c.PackageEnded(akOldPackage)
	EndIf
EndEvent
