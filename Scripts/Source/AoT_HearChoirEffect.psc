Scriptname AoT_HearChoirEffect extends ActiveMagicEffect
{Fase 19 etapa M10 (D948, V28): the power Hear the Choir, the prize of the Keep (stage 130 of AoT_MQ50). Cast, it listens
for the open contracts in ledger order: the first with a living target loaded near the caster is told by direction and
paces; else the first with a place is told by the place's name; with nothing to tell, the Choir is silent.}

Float Property PaceUnits = 64.0 AutoReadOnly

Event OnEffectStart(Actor akTarget, Actor akCaster)
	Actor me = akCaster
	If !me
		me = akTarget
	EndIf
	String said = ""
	String place = ""
	String why = "no open contract"
	Int n = StorageUtil.IntListCount(None, "aot_open")
	Int i = 0
	While i < n && said == ""
		Int id = StorageUtil.IntListGet(None, "aot_open", i)
		AoT_Contract c = AoT_Attendant.ContractQuest(id) as AoT_Contract
		If c
			Actor t = c.TargetActor()
			If t && !t.IsDead() && t.Is3DLoaded() && me
				Float a = me.GetHeadingAngle(t)
				String paces = ((me.GetDistance(t) / PaceUnits) as Int) as String
				String who = t.GetDisplayName()
				If a >= -45.0 && a <= 45.0
					said = AoT_Core.T2("$AoT_Choir_Ahead{}{}", "The Choir hums ahead: {}, {} paces.", who, paces)
				ElseIf a > 45.0 && a <= 135.0
					said = AoT_Core.T2("$AoT_Choir_Right{}{}", "The Choir hums to your right: {}, {} paces.", who, paces)
				ElseIf a < -45.0 && a >= -135.0
					said = AoT_Core.T2("$AoT_Choir_Left{}{}", "The Choir hums to your left: {}, {} paces.", who, paces)
				Else
					said = AoT_Core.T2("$AoT_Choir_Behind{}{}", "The Choir hums behind you: {}, {} paces.", who, paces)
				EndIf
				why = "contract " + id + " target " + t + " angle " + a as Int + " paces " + paces
			ElseIf place == "" && c.DungeonLocation()
				place = c.DungeonLocation().GetName()
				why = "contract " + id + " place " + c.DungeonLocation()
			EndIf
		EndIf
		i += 1
	EndWhile
	If said == "" && place != ""
		said = AoT_Core.T1("$AoT_Choir_Place{}", "The Choir hums toward {}.", place)
	ElseIf said == ""
		said = AoT_Core.T("$AoT_Choir_None", "The Choir is silent. No one is calling.")
	EndIf
	Debug.Notification(said)
	AoT_Core.Log("[AoT] Choir: " + why + ", open " + n)
EndEvent
