Scriptname AoT_GuildMasterAlias extends ReferenceAlias
{Fase 18 etapa 9 conserto 1 (D332): aliases 1 to 9 of AoT_GuildMasters, each holding the master of a hall. Each time the
master is loaded, it goes back on its point (AoT_GuildMasterPlayerAlias.Repose): the engine puts a placed actor back near
where it first stood when its cell loads again, and the don't move mark does not hold through that.}

Event OnLoad()
	AoT_GuildMasterPlayerAlias p = GetOwningQuest().GetAlias(0) as AoT_GuildMasterPlayerAlias
	If p
		p.Repose(GetActorReference())
	EndIf
EndEvent
