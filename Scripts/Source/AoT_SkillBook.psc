Scriptname AoT_SkillBook extends ObjectReference
{The guild manual of a skill (D1203). The book also teaches the power through the engine's spell-tome flag; this marks
the skill learned for the Skills page.}

Int Property SkillId Auto

Event OnRead()
	AoT_Skills.Learn(SkillId)
EndEvent
