Scriptname AoT_RequestRescue extends AoT_ContractRescue
{Fase 18 etapa 8a (D271 to D274): an NPC request with the rescue behaviour. As AoT_RequestRecovery: the dispatcher
starts it in the city of alias 7, the giver (alias 8) offers it (stage 10) and accepting opens it (20). The person is
freed (30) and led out of the place (40); then the giver pays (Deliver, 100), or the attendant when the giver is dead
(objective 45). Before the player accepts, the death of the giver or the player leaving the city retires the offer.
Fase 18 etapa 8a1 (D291 to D295): as AoT_RequestRecovery, the request is an event of the hall of HoldIndex, the giver is
placed beside the counter after the start, the player leaving the hall retires the offer, and the giver leaves with the
request.
Aliases: 0 Hold, 1 Dungeon, 2 Chest, 5 Person, 6 Player, 7 City (the seat of the hold), 8 Giver.}

; Stages: 10 offered by the giver, 20 find and free, 30 lead out, 40 back to the giver, 100 complete, 105 failed or
; abandoned, 110 retired.

Bool _leaving = False

Int[] Function OwnObjectives()
	{D446: the objectives of this class's quests.}
	Int[] a = new Int[4]
	a[0] = 20
	a[1] = 30
	a[2] = 40
	a[3] = 45
	Return a
EndFunction

Int Function MissionPointType()
	{D435: a request is worth more than the board (point type 9, weight 4).}
	Return 9
EndFunction

Actor Function GiverActor()
	ReferenceAlias a = GetAlias(8) as ReferenceAlias
	If a
		Return a.GetActorReference()
	EndIf
	Return None
EndFunction

Location Function CityLocation()
	LocationAlias a = GetAlias(7) as LocationAlias
	If a
		Return a.GetLocation()
	EndIf
	Return None
EndFunction

Bool Function IsOfferable()
	{No note: the giver offers it. The chest, the living person and the place; the giver comes after (D291).}
	Actor p = PersonActor()
	Return p && !p.IsDead() && ChestRef() && DungeonLocation()
EndFunction

Bool Function TryComplete()
	Bool ok = Parent.TryComplete()
	If ok
		MirrorStage(40)
		PointTheWay()
	EndIf
	Return ok
EndFunction

Function PointTheWay()
	{D273: the report goes to the giver while the giver lives; with the giver dead, to the attendant (aot_to_report).}
	If !IsRunning() || !IsStageDone(40) || IsStageDone(100) || IsStageDone(105)
		Return
	EndIf
	Actor g = GiverActor()
	If g && !g.IsDead()
		StorageUtil.FormListRemove(None, "aot_to_report", self as Quest, True)
		SetObjectiveDisplayed(45, False)
		SetObjectiveDisplayed(40)
	Else
		StorageUtil.FormListAdd(None, "aot_to_report", self as Quest, False)
		SetObjectiveDisplayed(40, False)
		SetObjectiveDisplayed(45)
		AoT_Core.Log("[AoT] Request: the giver " + g + " is dead, the report goes to the attendant, " + self)
	EndIf
EndFunction

Function GiverDied()
	{Called by the Giver alias. Before the player accepted, the offer leaves; after the way out, the report moves.}
	If !IsRunning() || IsStageDone(100) || IsStageDone(105)
		Return
	EndIf
	AoT_Core.Log("[AoT] Request: the giver died at stage " + GetStage() + ", " + self)
	If GetStage() < 20
		Retire()
	ElseIf IsStageDone(40)
		PointTheWay()
	EndIf
EndFunction

Function Retire()
	{Fase 18 etapa 8a1 (D294): an offer that leaves takes its giver with it. Fase 18 etapa 8a conserto 2 (D230): one
	retire at a time; a call while one runs is skipped (the check and the claim of _leaving have no call between them),
	and a call after it finds the stage at 110 and touches nothing.}
	If _leaving
		Return
	EndIf
	_leaving = True
	If IsRunning() && GetStage() < 20
		AoT_RequestGiver.Remove(self)
	EndIf
	Parent.Retire()
	_leaving = False
EndFunction

Function Finish(Int aiId)
	{Fase 18 etapa 8a1 (D294): paid, failed or abandoned, the giver leaves with the request.}
	AoT_RequestGiver.Remove(self)
	Parent.Finish(aiId)
EndFunction
