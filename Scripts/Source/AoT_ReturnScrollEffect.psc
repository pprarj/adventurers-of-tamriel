Scriptname AoT_ReturnScrollEffect extends ActiveMagicEffect
{Fase 19 etapa V2 (D673, D674): the effect of the guild return scroll (AoT_ShopReturnEffect).}

Event OnEffectStart(Actor akTarget, Actor akCaster)
	AoT_Shop.ReadReturn(akTarget)
EndEvent
