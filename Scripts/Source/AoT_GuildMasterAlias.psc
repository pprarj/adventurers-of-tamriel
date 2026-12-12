Scriptname AoT_GuildMasterAlias extends ReferenceAlias
{Fase 18 etapa 9 conserto 1 (D332): aliases 1 to 9 of AoT_GuildMasters, each holding the master of a hall. Each time the
master is loaded, it goes back on its point (AoT_GuildMasterPlayerAlias.Repose): the engine puts a placed actor back near
where it first stood when its cell loads again, and the don't move mark does not hold through that.}

Event OnLoad()
	AoT_GuildMasterPlayerAlias p = GetOwningQuest().GetAlias(0) as AoT_GuildMasterPlayerAlias
	If p
		p.Repose(GetActorReference())
	EndIf
	; Fase 19 etapa 23 (D865): a name the Real Names - Extended renaming gave this master goes back to the base's
	AoT_Hall._RestoreName(GetActorReference())
EndEvent
