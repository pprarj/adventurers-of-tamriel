Scriptname AoT_SkillPowerEffect extends ActiveMagicEffect
{The power of a skill: casting it starts the skill, as its key does (D1202).}

Int Property SkillId Auto

Event OnEffectStart(Actor akTarget, Actor akCaster)
	If akCaster == Game.GetPlayer()
		AoT_Skills.Use(SkillId)
	EndIf
EndEvent
