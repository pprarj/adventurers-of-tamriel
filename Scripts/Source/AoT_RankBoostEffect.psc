Scriptname AoT_RankBoostEffect extends ActiveMagicEffect
{Fase 19 etapa V2 (D675): the effect of the double and triple rank bonus scrolls (AoT_ShopBoostEffect for the double,
AoT_ShopBoostEffect3 for the triple, one script on both; the multiplier is which effect it is, AoT_Shop.BoostMultOf,
D893, never the magnitude; the duration 600 s). A newer one replaces it: AoT_Shop.EndBoost takes off what this one
added and sends AoT_BoostEnded with its token, and this effect ends.}

Int _token = 0

Event OnEffectStart(Actor akTarget, Actor akCaster)
	If akTarget != Game.GetPlayer()
		Return
	EndIf
	RegisterForModEvent("AoT_BoostEnded", "OnBoostEnded")
	Int mult = AoT_Shop.BoostMultOf(GetBaseObject())
	AoT_Core.Log("[AoT] Shop: boost effect=" + GetBaseObject() + " mult=" + mult + " magnitude=" + GetMagnitude())
	_token = AoT_Shop.StartBoost(mult)
	If _token <= 0
		Dispel()
	EndIf
EndEvent

Event OnBoostEnded(Int aiToken)
	If aiToken > 0 && aiToken == _token
		_token = 0
		Dispel()
	EndIf
EndEvent

Event OnEffectFinish(Actor akTarget, Actor akCaster)
	AoT_Shop.EndBoost(_token, "ended")
	_token = 0
EndEvent
