Scriptname AoT_MQChapter extends Quest
{Fase 19 etapa M3 (D371): what the dispatcher (AoT_MQDispatch) asks of a main quest chapter. A chapter is completed with
CompleteQuest and never stopped: its lines stay.}

Function Listen()
	{On the start of the chapter and on each load of a save where it runs: the mod events it waits for.}
EndFunction

Function HallLoaded(Int aiHall, String asHold)
	{The player stands in hall aiHall (row of halls.json), of the hold asHold. Called on each arrival.}
EndFunction

Function PlayerElsewhere()
	{Fase 19 etapa M conserto 2 (D882): the player's cell is no hall. Called on each arrival outside a hall (the close of the
	Loading Menu, a game load): a chapter whose actor waits for the player to leave reads it here.}
EndFunction

Function Act(Int aiAction)
	{Fase 19 etapa M5 (D807): the end of a line of this chapter (AoT_TIF_MQ, ActionId 10 or more).}
EndFunction
