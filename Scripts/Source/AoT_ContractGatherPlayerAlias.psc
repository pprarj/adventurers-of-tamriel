Scriptname AoT_ContractGatherPlayerAlias extends ReferenceAlias
{Fase 18 etapa 20 (D413): the player (alias 5 of a gather contract). Only the items of Wanted reach the events: the
filter is set when the quest starts, when the note is taken and on each load. Each change counts the items again.}

Event OnInit()
	Watch()
EndEvent

Event OnPlayerLoadGame()
	Watch()
EndEvent

Function Watch()
	{The inventory filter: Wanted, a base form or a FormList (each member).}
	AoT_ContractGather c = GetOwningQuest() as AoT_ContractGather
	If !c || !c.Wanted
		Return
	EndIf
	RemoveAllInventoryEventFilters()
	AddInventoryEventFilter(c.Wanted)
EndFunction

Event OnItemAdded(Form akBaseItem, int aiItemCount, ObjectReference akItemReference, ObjectReference akSourceContainer)
	AoT_ContractGather c = GetOwningQuest() as AoT_ContractGather
	If c && c.GetStage() >= 20
		c.Recount("added " + aiItemCount + " " + akBaseItem)
	EndIf
EndEvent

Event OnItemRemoved(Form akBaseItem, int aiItemCount, ObjectReference akItemReference, ObjectReference akDestContainer)
	AoT_ContractGather c = GetOwningQuest() as AoT_ContractGather
	If c && c.GetStage() >= 20
		c.Recount("removed " + aiItemCount + " " + akBaseItem)
	EndIf
EndEvent
