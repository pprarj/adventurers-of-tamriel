Scriptname AoT_ContractRescuePersonAlias extends ReferenceAlias
{Fase 18 etapa 7a (D263): the person of the rescue (alias 5, created At the chest, Protected). Events only: the captive
state on init and on each load, the player frees her by activating her, her location changes check the way out, and
her death fails the contract.}

Event OnInit()
	{D225: the alias fills inside the Start() of the quest, which the board waits on. Nothing here calls into the quest:
	the captive state comes from a single update right after, and from OnLoad.}
	If GetActorReference()
		RegisterForSingleUpdate(0.5)
	EndIf
EndEvent

Event OnUpdate()
	AoT_ContractRescue c = GetOwningQuest() as AoT_ContractRescue
	If c && c.IsRunning() && GetActorReference()
		c.Hold()
	EndIf
EndEvent

Event OnLoad()
	AoT_ContractRescue c = GetOwningQuest() as AoT_ContractRescue
	If c
		c.Hold()
		c.CheckOut("person load")
	EndIf
EndEvent

Event OnActivate(ObjectReference akActionRef)
	AoT_ContractRescue c = GetOwningQuest() as AoT_ContractRescue
	If c && akActionRef == Game.GetPlayer()
		c.Free()
	EndIf
EndEvent

Event OnLocationChange(Location akOldLoc, Location akNewLoc)
	AoT_ContractRescue c = GetOwningQuest() as AoT_ContractRescue
	If c
		c.CheckOut("person moved")
	EndIf
EndEvent

Event OnDeath(Actor akKiller)
	AoT_ContractRescue c = GetOwningQuest() as AoT_ContractRescue
	If c
		c.PersonDied(akKiller)
	EndIf
EndEvent
