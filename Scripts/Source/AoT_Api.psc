Scriptname AoT_Api Hidden
{Contracts for other mods (public contract 1.1, D1744): the halls, the combat offers of a hall's board, and the claim of
an offer by a non-player actor, settled for that actor or handed to the player. Every function is Global and answers a
sentinel instead of failing: -1, None, an empty array, or a refusal code above 0 (D1750). Call it only after
Game.IsPluginInstalled("AdventurersOfTamriel.esp"); the reference is the "Contracts for other mods" section of
DEVELOPMENT.md.}

; Refusal codes (D1750)
; 0 done, 1 not ready, 2 unknown id or wrong state, 3 not a combat offer, 4 the actor is the player, 5 actor None or dead,
; 6 already claimed, 8 the contract cannot go on, 9 the player is not a member, 10 the ledger did not open.
; Offer states: 0 gone or unknown, 1 on the board, 2 claimed, 3 captured, 4 handed to the player, 5 settled.

Int Function ApiVersion() Global
	{The version of this API: 1 (public contract 1.1).}
	Return 1
EndFunction

; ---------------------------------------------------------------- halls (D1753)

Int Function HallCount() Global
	{How many guild halls exist (the order of halls.json); 0 without the data.}
	Return JsonUtil.StringListCount(AoT_Attendant.HallsPath(), "aot_hall_holds")
EndFunction

Location Function HallSeat(Int aiHall) Global
	{The city of hall aiHall (a Skyrim.esm location), or None.}
	If aiHall < 0 || aiHall >= HallCount()
		Return None
	EndIf
	Return AoT_ContractCourier.SeatOfHall(aiHall)
EndFunction

Cell Function HallCell(Int aiHall) Global
	{The interior cell of hall aiHall, or None.}
	If aiHall < 0 || aiHall >= HallCount()
		Return None
	EndIf
	Return AoT_Exam._HallCell(aiHall)
EndFunction

ObjectReference Function HallDoor(Int aiHall) Global
	{The exterior door of hall aiHall, or None.}
	If aiHall < 0 || aiHall >= HallCount()
		Return None
	EndIf
	Return AoT_Shop.HallDoor(aiHall)
EndFunction

Int Function HallNear(ObjectReference akRef, Float afRadius = 4096.0) Global
	{The hall akRef stands in (its interior cell), else the hall whose exterior door is nearest to akRef in the same
	worldspace and within afRadius; -1 when none.}
	If !akRef
		Return -1
	EndIf
	Int n = HallCount()
	Cell here = akRef.GetParentCell()
	Int i = 0
	While i < n
		If here && here == HallCell(i)
			Return i
		EndIf
		i += 1
	EndWhile
	WorldSpace ws = akRef.GetWorldSpace()
	If !ws
		Return -1
	EndIf
	Int best = -1
	Float bestD = afRadius
	i = 0
	While i < n
		ObjectReference d = HallDoor(i)
		If d && d.GetWorldSpace() == ws
			Float dist = akRef.GetDistance(d)
			If dist <= bestD
				best = i
				bestD = dist
			EndIf
		EndIf
		i += 1
	EndWhile
	Return best
EndFunction

; ---------------------------------------------------------------- offers (D1745, D1746)

Int[] Function CombatOffers(Int aiHall) Global
	{The ids of the combat offers on the board of hall aiHall, now. An empty array when there is none, the hall is
	unknown or the guild is not ready.}
	Int[] tmp = new Int[128]
	Int n = 0
	Cell hall = HallCell(aiHall)
	AoT_GuildBoardAlias ba = _Board()
	If hall && ba
		Int k = 0
		While k < ba.OwnListCount() && n < tmp.Length
			FormList L = ba.OwnListAt(k)
			If L
				Int size = L.GetSize()
				Int i = 0
				While i < size && n < tmp.Length
					AoT_Contract c = L.GetAt(i) as AoT_Contract
					If c && c.IsRunning() && c.GetStage() < 20 && _IsCombat(c)
						ObjectReference board = StorageUtil.GetFormValue(c as Quest, "aot_offer_board", None) as ObjectReference
						If board && board.GetParentCell() == hall && c.NoteRef()
							tmp[n] = _Register(c)
							n += 1
						EndIf
					EndIf
					i += 1
				EndWhile
			EndIf
			k += 1
		EndWhile
	EndIf
	Int[] out = Utility.CreateIntArray(n)
	Int j = 0
	While j < n
		out[j] = tmp[j]
		j += 1
	EndWhile
	Return out
EndFunction

Int Function OfferState(Int aiId) Global
	{0 gone or unknown, 1 on the board, 2 claimed, 3 captured, 4 handed to the player, 5 settled.}
	AoT_Contract c = _Live(aiId)
	If !c
		Return 0
	EndIf
	Return _State(c)
EndFunction

Int Function OfferBand(Int aiId) Global
	{The band of the offer, 0 (F) to 5 (S); -1 when unknown.}
	AoT_Contract c = _Live(aiId)
	If !c
		Return -1
	EndIf
	Return c.Band
EndFunction

Int Function OfferType(Int aiId) Global
	{0 dungeon, 1 lair, 2 risen, 3 relic; -1 when unknown.}
	AoT_Contract c = _Live(aiId)
	If !c
		Return -1
	EndIf
	Return _Type(c)
EndFunction

Location Function OfferLocation(Int aiId) Global
	{The place of the offer, or None.}
	AoT_Contract c = _Live(aiId)
	If !c || _State(c) == 0
		Return None
	EndIf
	Return c.DungeonLocation()
EndFunction

Int Function OfferGold(Int aiId) Global
	{The gold the offer pays (the number its note promises, D1743); -1 when unknown.}
	AoT_Contract c = _Live(aiId)
	If !c
		Return -1
	EndIf
	Return AoT_Core.GoldFor(0, c.Band)
EndFunction

Actor Function OfferClaimant(Int aiId) Global
	{The actor that claimed the offer, or None.}
	AoT_Contract c = _Live(aiId)
	If !c || _State(c) < 2
		Return None
	EndIf
	Return StorageUtil.GetFormValue(c as Quest, "aot_api_actor", None) as Actor
EndFunction

Bool Function IsClaimed(Quest akQuest) Global
	{True while an offer of akQuest is claimed or captured by an actor (the board leaves it alone, D1748).}
	AoT_Contract c = akQuest as AoT_Contract
	If !c || !c.IsRunning()
		Return False
	EndIf
	Int s = StorageUtil.GetIntValue(akQuest, "aot_api_state", 0)
	Return (s == 2 || s == 3) && StorageUtil.GetIntValue(akQuest, "aot_api_id", 0) > 0
EndFunction

; ---------------------------------------------------------------- claims (D1747, D1749, D1751, D1752)

Int Function ClaimOffer(Int aiId, Actor akActor) Global
	{akActor takes the offer: its note leaves the board, nothing enters the player's ledger. 0 or a refusal code.}
	Int code = _ClaimOffer(aiId, akActor)
	Debug.Trace("[AoT] Api: claim id=" + aiId + " actor=" + akActor + " quest=" + _Live(aiId) + " -> " + code)
	Return code
EndFunction

Int Function SettleClaim(Int aiId, Bool abSuccess) Global
	{Closes a claimed or captured offer for its actor. Success pays the actor the offer's gold and points; failure pays
	nothing and takes nothing. The offer does not come back. 0 or a refusal code.}
	AoT_Contract c = _Live(aiId)
	Int s = 0
	If c
		s = _State(c)
	EndIf
	Int code = 0
	Int gold = 0
	Int points = 0
	Actor who = None
	If !_Ready(True)
		code = 1
	ElseIf !c || (s != 2 && s != 3)
		code = 2
	Else
		who = StorageUtil.GetFormValue(c as Quest, "aot_api_actor", None) as Actor
		If abSuccess && who
			gold = AoT_Core.GoldFor(0, c.Band)
			points = AoT_Core.PointsFor(c.Band, 0)
			If gold > 0
				who.AddItem(Game.GetForm(0x0000000F), gold, True)
			Else
				gold = 0
			EndIf
			If points > 0
				StorageUtil.AdjustIntValue(who, "aot_npc_points", points)
			Else
				points = 0
			EndIf
		EndIf
		_Close(c)
		StorageUtil.SetIntValue(c as Quest, "aot_api_state", 5)
	EndIf
	Debug.Trace("[AoT] Api: settle id=" + aiId + " success=" + abSuccess + " actor=" + who + " gold=" + gold + " points=" + points + " -> " + code)
	Return code
EndFunction

Int Function CaptureClaim(Int aiId) Global
	{The claimed offer is captured (it can still be handed to the player). 0 or a refusal code.}
	AoT_Contract c = _Live(aiId)
	Int code = 0
	If !_Ready(True)
		code = 1
	ElseIf !c || _State(c) != 2
		code = 2
	ElseIf !_CanGoOn(c)
		code = 8
	Else
		StorageUtil.SetIntValue(c as Quest, "aot_api_state", 3)
	EndIf
	Debug.Trace("[AoT] Api: capture id=" + aiId + " quest=" + c + " -> " + code)
	Return code
EndFunction

Location Function ClaimPlace(Int aiId) Global
	{Where a claimed or captured offer takes place, or None.}
	AoT_Contract c = _Live(aiId)
	If !c
		Return None
	EndIf
	Int s = _State(c)
	If s != 2 && s != 3
		Return None
	EndIf
	Return c.DungeonLocation()
EndFunction

ObjectReference Function ClaimSpot(Int aiId) Global
	{The target of a claimed or captured offer: the living boss, or the relic chest; None otherwise.}
	AoT_Contract c = _Live(aiId)
	If !c
		Return None
	EndIf
	Int s = _State(c)
	If s != 2 && s != 3
		Return None
	EndIf
	AoT_ContractRelic r = c as AoT_ContractRelic
	If r
		Return r.ChestRef()
	EndIf
	Actor t = c.TargetActor()
	If t && !t.IsDead()
		Return t
	EndIf
	Return None
EndFunction

Int Function HandClaimToPlayer(Int aiId) Global
	{A captured offer goes to the player as a normal accept: the note enters the player and the ledger opens. 0 or a
	refusal code.}
	AoT_Contract c = _Live(aiId)
	Int code = 0
	Int ledger = 0
	If !_Ready(True)
		code = 1
	ElseIf !c || _State(c) != 3
		code = 2
	ElseIf !AoT_Core.IsMember()
		code = 9
	ElseIf !_CanGoOn(c)
		code = 8
	Else
		Actor p = Game.GetPlayer()
		ObjectReference note = c.NoteRef()
		ObjectReference hold = _Holder(None)
		If hold
			hold.RemoveItem(note, 1, True, p)
		Else
			p.AddItem(note, 1, True)
		EndIf
		ledger = AoT_Core.FindOpenContract(c as Quest)
		Int n = 0
		While ledger == 0 && n < 50
			Utility.Wait(0.1)
			ledger = AoT_Core.FindOpenContract(c as Quest)
			n += 1
		EndWhile
		If ledger == 0
			c.TryOpen()
			ledger = AoT_Core.FindOpenContract(c as Quest)
		EndIf
		If ledger > 0
			StorageUtil.SetIntValue(c as Quest, "aot_api_state", 4)
		Else
			If hold
				p.RemoveItem(note, 1, True, hold)
			EndIf
			code = 10
		EndIf
	EndIf
	Debug.Trace("[AoT] Api: hand id=" + aiId + " quest=" + c + " ledger=" + ledger + " -> " + code)
	Return code
EndFunction

; ---------------------------------------------------------------- points (D1749)

Int Function GetAdventurerPoints(Actor akActor) Global
	{Points of akActor inside the guild: the player's points of the current rank, or an NPC's points earned by settled
	claims; -1 for a non member or None.}
	If !akActor
		Return -1
	EndIf
	If akActor == Game.GetPlayer()
		If AoT_Core.IsMember()
			Return AoT_Core.GetPoints()
		EndIf
		Return -1
	EndIf
	If AoT_Core.GetAdventurerRank(akActor) < 0
		Return -1
	EndIf
	Return StorageUtil.GetIntValue(akActor, "aot_npc_points", 0)
EndFunction

; ---------------------------------------------------------------- inside

Bool Function _Ready(Bool abWrite) Global
	If !AoT_ContractsCtl.Get()
		Return False
	EndIf
	If abWrite
		Return AoT_Core._CanWrite()
	EndIf
	Return True
EndFunction

AoT_GuildBoardAlias Function _Board() Global
	AoT_ContractsCtl ctl = AoT_ContractsCtl.Get()
	If !ctl
		Return None
	EndIf
	Return ctl.GetAlias(0) as AoT_GuildBoardAlias
EndFunction

Bool Function _IsCombat(AoT_Contract akC) Global
	{D1746: gold class 0, point type 0, a board contract (Kind 0), not the emergency call.}
	If (akC as Quest) as AoT_Emergency
		Return False
	EndIf
	Return akC.Kind == 0 && akC.MissionGoldClass() == 0 && akC.MissionPointType() == 0
EndFunction

Int Function _Type(AoT_Contract akC) Global
	Quest q = akC as Quest
	If q as AoT_ContractRelic
		Return 3
	ElseIf q as AoT_ContractRisen
		Return 2
	ElseIf q as AoT_ContractClear
		Return 1
	EndIf
	Return 0
EndFunction

Int Function _Register(AoT_Contract akC) Global
	{D1745: the id of this offer; a new note is a new offer.}
	Quest q = akC as Quest
	ObjectReference note = akC.NoteRef()
	Int id = StorageUtil.GetIntValue(q, "aot_api_id", 0)
	If id > 0 && StorageUtil.GetFormValue(q, "aot_api_note", None) == note
		Return id
	EndIf
	StorageUtil.FormListAdd(None, "aot_api_offers", q, True)
	id = StorageUtil.FormListCount(None, "aot_api_offers")
	StorageUtil.SetIntValue(q, "aot_api_id", id)
	StorageUtil.SetFormValue(q, "aot_api_note", note)
	StorageUtil.SetIntValue(q, "aot_api_state", 1)
	StorageUtil.UnsetFormValue(q, "aot_api_actor")
	StorageUtil.UnsetFormValue(q, "aot_api_board")
	Return id
EndFunction

AoT_Contract Function _Live(Int aiId) Global
	{The quest of id aiId while that offer is still its current one; None otherwise.}
	If aiId <= 0 || aiId > StorageUtil.FormListCount(None, "aot_api_offers")
		Return None
	EndIf
	Quest q = StorageUtil.FormListGet(None, "aot_api_offers", aiId - 1) as Quest
	If !q || StorageUtil.GetIntValue(q, "aot_api_id", 0) != aiId
		Return None
	EndIf
	Return q as AoT_Contract
EndFunction

Int Function _State(AoT_Contract akC) Global
	Quest q = akC as Quest
	Int s = StorageUtil.GetIntValue(q, "aot_api_state", 0)
	If s == 1
		If !akC.IsRunning() || akC.GetStage() >= 20 || !StorageUtil.GetFormValue(q, "aot_offer_board", None) || akC.NoteRef() != StorageUtil.GetFormValue(q, "aot_api_note", None)
			Return 0
		EndIf
	EndIf
	Return s
EndFunction

Bool Function _CanGoOn(AoT_Contract akC) Global
	{D1750 code 8: the quest still runs as an offer, its note exists, and its target is there.}
	If !akC.IsRunning() || akC.GetStage() >= 20 || !akC.NoteRef()
		Return False
	EndIf
	AoT_ContractRelic r = akC as AoT_ContractRelic
	If r
		Return r.ChestRef() && r.RelicRef()
	EndIf
	Actor t = akC.TargetActor()
	Return t && !t.IsDead()
EndFunction

Int Function _ClaimOffer(Int aiId, Actor akActor) Global
	If !_Ready(True)
		Return 1
	EndIf
	If !akActor || akActor.IsDead()
		Return 5
	EndIf
	If akActor == Game.GetPlayer()
		Return 4
	EndIf
	AoT_Contract c = _Live(aiId)
	If !c
		Return 2
	EndIf
	Int s = _State(c)
	If s >= 2
		Return 6
	ElseIf s != 1
		Return 2
	EndIf
	If !_IsCombat(c)
		Return 3
	EndIf
	Quest q = c as Quest
	ObjectReference board = StorageUtil.GetFormValue(q, "aot_offer_board", None) as ObjectReference
	ObjectReference note = c.NoteRef()
	ObjectReference hold = _Holder(board)
	If !hold
		Return 1
	EndIf
	board.RemoveItem(note, 1, True, hold)
	StorageUtil.UnsetFormValue(q, "aot_offer_board")
	StorageUtil.SetFormValue(q, "aot_api_board", board)
	StorageUtil.SetFormValue(q, "aot_api_actor", akActor)
	StorageUtil.SetIntValue(q, "aot_api_state", 2)
	If AoT_Core.GetAdventurerRank(akActor) < 0
		Faction f = Game.GetFormFromFile(0x000E36, "AdventurersOfTamriel.esp") as Faction
		If f
			akActor.AddToFaction(f)
			akActor.SetFactionRank(f, 0)
		EndIf
	EndIf
	Return 0
EndFunction

ObjectReference Function _Holder(ObjectReference akNear) Global
	{D1747: the disabled container that keeps the notes of claimed offers; placed once, at the first board that needs
	it.}
	ObjectReference hold = StorageUtil.GetFormValue(None, "aot_api_hold", None) as ObjectReference
	If hold || !akNear
		Return hold
	EndIf
	Form base = Game.GetFormFromFile(0x000DB8, AoT_ContractsCtl.PluginName())
	If !base
		Return None
	EndIf
	hold = akNear.PlaceAtMe(base, 1, True, True)
	If hold
		StorageUtil.SetFormValue(None, "aot_api_hold", hold)
	EndIf
	Return hold
EndFunction

Function _Close(AoT_Contract akC) Global
	{The note leaves the holder and the offer retires (stage 110; the relic leaves its chest).}
	ObjectReference note = akC.NoteRef()
	ObjectReference hold = _Holder(None)
	If note && hold
		hold.RemoveItem(note, 1, True)
	EndIf
	akC.Retire()
EndFunction
