Scriptname AoT_MQ10ItemAlias extends ReferenceAlias
{Fase 19 etapa M5 (D805): aliases 3 (Oddvar's lantern) and 4 (the forged card) of AoT_MQ10. A move into a container
goes to the quest, which moves the stage when the container is the player.}

Event OnContainerChanged(ObjectReference akNewContainer, ObjectReference akOldContainer)
	AoT_MQ10 q = GetOwningQuest() as AoT_MQ10
	If q
		q.ItemMoved(Self, akNewContainer)
	EndIf
EndEvent
