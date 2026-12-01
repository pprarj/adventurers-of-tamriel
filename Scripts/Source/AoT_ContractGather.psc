Scriptname AoT_ContractGather extends AoT_Contract
{Fase 18 etapa 20 (D412 to D415): gather and crafted work of the board. The note asks for N of one item or of a form
list (any member counts). There is no place and no target: aliases 0 Hold, 3 Board (external), 4 Missive, 5 Player
(AoT_ContractGatherPlayerAlias, which hears the items of Wanted come and go). With the N in the inventory objective 20 is
done, objective 40 is shown and the contract waits for the report; below the N it goes back to objective 20. The report
at the attendant takes the N and pays the gather class of the band, with the weight of the point type (gather 2 or
crafted 3).}

Form Property Wanted Auto
{The item asked for: one base form, or a FormList whose members all count.}
Int Property Needed = 1 Auto
{How many the note asks for.}
Int Property PointType = 2 Auto
{D402: 2 gather, 3 crafted.}

Bool _closing = False

; Stages: 0 offered, 20 gather, 40 bring them, 100 complete, 105 failed or abandoned, 110 retired offer.

Int[] Function OwnObjectives()
	{D446: the objectives of this class's quests.}
	Int[] a = new Int[2]
	a[0] = 20
	a[1] = 40
	Return a
EndFunction

Int Function MissionGoldClass()
	{D400: gather work (gold class 2), for the gathered and the crafted items alike.}
	Return 2
EndFunction

Int Function MissionPointType()
	{D402: the point type of the data, gather (2) or crafted (3); weight 1 for both.}
	Return PointType
EndFunction

Bool Function IsOfferable()
	{No place and no target: the note in the board is enough.}
	Return NoteRef() != None
EndFunction

Bool Function LacksTarget()
	{No alias 2: an offer of this type never forbids a place.}
	Return False
EndFunction

Int Function Have()
	{How many of Wanted the player holds now (every member of a list counts).}
	Actor pl = Game.GetPlayer()
	FormList fl = Wanted as FormList
	If !fl
		If Wanted
			Return pl.GetItemCount(Wanted)
		EndIf
		Return 0
	EndIf
	Int n = 0
	Int i = fl.GetSize() - 1
	While i >= 0
		Form f = fl.GetAt(i)
		If f
			n += pl.GetItemCount(f)
		EndIf
		i -= 1
	EndWhile
	Return n
EndFunction

Function Recount(String asWhy)
	{Called by the player alias on each change of a Wanted item, and by TryOpen and Deliver. Only an open contract moves.}
	If _closing || !IsRunning() || GetStage() < 20 || IsStageDone(100) || IsStageDone(105) || IsStageDone(110)
		Return
	EndIf
	Int n = Have()
	Bool listed = StorageUtil.FormListHas(None, "aot_to_report", self as Quest)
	If n >= Needed
		If !listed && TryComplete()
			MirrorStage(40)
			SetObjectiveDisplayed(40)
			Debug.Trace("[AoT] Gather: has " + n + "/" + Needed + " (" + asWhy + "), to report, " + self)
		EndIf
	ElseIf listed || IsObjectiveDisplayed(40)
		StorageUtil.FormListRemove(None, "aot_to_report", self as Quest, True)
		SetObjectiveDisplayed(40, False)
		SetObjectiveCompleted(20, False)
		SetObjectiveDisplayed(20)
		Debug.Trace("[AoT] Gather: below the count " + n + "/" + Needed + " (" + asWhy + "), back to objective 20, " + self)
	EndIf
EndFunction

Function TryOpen()
	Bool was = GetStage() >= 20
	Parent.TryOpen()
	If !was && GetStage() >= 20
		Debug.Trace("[AoT] Gather: accepted band=" + Band + " hold=" + HoldIndex + " needed=" + Needed + " of " + Wanted + " type=" + PointType + " has=" + Have() + ", " + self)
		AoT_ContractGatherPlayerAlias a = GetAlias(5) as AoT_ContractGatherPlayerAlias
		If a
			a.Watch()
		EndIf
		Recount("accepted")
	EndIf
EndFunction

Bool Function TakeItems()
	{The N leave the player, member by member of a list. False when fewer than N were there.}
	Actor pl = Game.GetPlayer()
	Int left = Needed
	FormList fl = Wanted as FormList
	If !fl
		If pl.GetItemCount(Wanted) < left
			Return False
		EndIf
		pl.RemoveItem(Wanted, left, True)
		Return True
	EndIf
	If Have() < left
		Return False
	EndIf
	Int i = 0
	Int size = fl.GetSize()
	While i < size && left > 0
		Form f = fl.GetAt(i)
		If f
			Int c = pl.GetItemCount(f)
			If c > left
				c = left
			EndIf
			If c > 0
				pl.RemoveItem(f, c, True)
				left -= c
			EndIf
		EndIf
		i += 1
	EndWhile
	Return left <= 0
EndFunction

Bool Function Deliver()
	{The report: below the N the contract leaves the report list and nothing is paid; otherwise the N leave the player
	and the base pays (points and gold).}
	Int n = Have()
	If n < Needed
		Recount("report")
		StorageUtil.FormListRemove(None, "aot_to_report", self as Quest, True)
		Debug.Trace("[AoT] Gather: report refused, has " + n + "/" + Needed + ", " + self)
		Return False
	EndIf
	_closing = True
	If !TakeItems()
		_closing = False
		Recount("take failed")
		Debug.Trace("[AoT] Gather: report refused, the items could not be taken, " + self)
		Return False
	EndIf
	Debug.Trace("[AoT] Gather: delivered " + Needed + " of " + Wanted + " band=" + Band + " type=" + PointType + ", " + self)
	Bool ok = Parent.Deliver()
	_closing = False
	Return ok
EndFunction

Function Finish(Int aiId)
	_closing = True
	AoT_ContractGatherPlayerAlias a = GetAlias(5) as AoT_ContractGatherPlayerAlias
	If a
		a.RemoveAllInventoryEventFilters()
	EndIf
	Parent.Finish(aiId)
	_closing = False
EndFunction
