Scriptname AoT_MeritScrollEffect extends ActiveMagicEffect
{Fase 19 etapa V2 (D677): the effect of the merit scroll (AoT_ShopMeritEffect).}

Event OnEffectStart(Actor akTarget, Actor akCaster)
	AoT_Shop.ReadMerit(akTarget)
EndEvent
