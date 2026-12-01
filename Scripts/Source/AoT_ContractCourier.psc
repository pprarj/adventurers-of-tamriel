Scriptname AoT_ContractCourier extends AoT_Contract
{Fase 18 etapa 21 (D420 to D429): courier work of the board. Taking the note gives the player a sealed letter (alias 5,
a quest object); objective 20 asks to deliver it to a named NPC of another city (alias 6 Recipient, a fixed persistent
ref; alias 7 City). The delivery is a topic of the player at the recipient, whose line is a shared vanilla line with a
voice for every voice type; the end fragment of that line calls Deliver, which takes the letter and pays the courier
class of the band with the weight of the courier type (D400, D402). A recipient dead or disabled before the note is
taken makes the offer not offerable; after it, the contract expires.
Aliases: 0 Hold, 3 Board (external), 4 Missive, 5 Letter, 6 Recipient, 7 City, 8 Player.}

Book Property LetterBase Auto
{The sealed letter the player carries (one base for every courier mission).}

Bool _closing = False

; Stages: 0 offered, 20 deliver, 100 complete, 105 failed or abandoned, 110 retired offer.

Int Function MissionGoldClass()
	{D400: courier work (gold class 3, aot_gold_courier).}
	Return 3
EndFunction

Int Function MissionPointType()
	{D402: courier (point type 4, weight 1).}
	Return 4
EndFunction

ObjectReference Function LetterRef()
	ReferenceAlias a = GetAlias(5) as ReferenceAlias
	If a
		Return a.GetReference()
	EndIf
	Return None
EndFunction

Actor Function Recipient()
	ReferenceAlias a = GetAlias(6) as ReferenceAlias
	If a
		Return a.GetActorReference()
	EndIf
	Return None
EndFunction

Location Function City()
	LocationAlias a = GetAlias(7) as LocationAlias
	If a
		Return a.GetLocation()
	EndIf
	Return None
EndFunction

Location Function ListLocation()
	{D431: the city of the recipient in the abandon list; the hold when the alias is empty.}
	Location loc = City()
	If loc
		Return loc
	EndIf
	Return Parent.ListLocation()
EndFunction

String Function RecipientWhy()
	{Empty when the recipient can take the letter; otherwise why not.}
	Actor r = Recipient()
	If !r
		Return "no recipient"
	ElseIf r.IsDead()
		Return "dead"
	ElseIf r.IsDisabled()
		Return "disabled"
	EndIf
	Return ""
EndFunction

String Function Names()
	Actor r = Recipient()
	String n = "None"
	If r
		n = r.GetDisplayName() + " " + r
	EndIf
	Return "recipient=" + n + " city=" + City()
EndFunction

Bool Function IsOfferable()
	{The note in the board and a recipient alive and enabled.}
	If !NoteRef()
		Return False
	EndIf
	String why = RecipientWhy()
	If why != ""
		Debug.Trace("[AoT] Courier: recipient not usable at offer (" + why + ") band=" + Band + " hold=" + HoldIndex + " " + Names() + ", " + self)
		Return False
	EndIf
	Return True
EndFunction

Bool Function LacksTarget()
	{No place: an offer of this type never forbids a place.}
	Return False
EndFunction

Function TryOpen()
	Bool was = GetStage() >= 20
	Parent.TryOpen()
	If was || GetStage() < 20
		Return
	EndIf
	GiveLetter()
	Debug.Trace("[AoT] Courier: accepted band=" + Band + " hold=" + HoldIndex + " " + Names() + " letter=" + LetterRef() + ", " + self)
	String why = RecipientWhy()
	If why != ""
		RecipientLost(why + " at accept")
	EndIf
EndFunction

Function GiveLetter()
	{The sealed letter goes to the player as the quest object of alias 5 (the way the recovery places its item, D255).}
	If LetterRef() || !LetterBase
		Return
	EndIf
	Actor pl = Game.GetPlayer()
	ObjectReference l = pl.PlaceAtMe(LetterBase, 1, True, False)
	If !l
		Debug.Trace("[AoT] Courier: could not create the letter on " + self)
		Return
	EndIf
	ReferenceAlias a = GetAlias(5) as ReferenceAlias
	If a
		a.ForceRefTo(l)
	EndIf
	pl.AddItem(l, 1, True)
EndFunction

Function RecipientLost(String asWhy)
	{Called by the recipient alias on death and by the player alias on load. Before the note is taken the offer leaves
	the board; after it the contract expires (the ledger's expired delta) and the letter leaves with it.}
	If _closing || !IsRunning() || IsStageDone(100) || IsStageDone(105) || IsStageDone(110)
		Return
	EndIf
	If GetStage() < 20
		Debug.Trace("[AoT] Courier: recipient not usable (" + asWhy + ") before the note was taken, offer retired, " + Names() + ", " + self)
		Retire()
		Return
	EndIf
	Int id = AoT_Core.FindOpenContract(self as Quest)
	If id == 0
		Return
	EndIf
	Bool ok = AoT_Core.ExpireContract(id)
	Debug.Trace("[AoT] Courier: recipient not usable (" + asWhy + "), contract " + id + " expired -> " + ok + " band=" + Band + " " + Names() + ", " + self)
	If ok
		CloseObjectives()
		MirrorStage(105)
		Finish(id)
	EndIf
EndFunction

Function CheckRecipient(String asWhy)
	If GetStage() < 20
		Return
	EndIf
	String why = RecipientWhy()
	If why != ""
		RecipientLost(why + " on " + asWhy)
	EndIf
EndFunction

Bool Function Deliver()
	{The topic at the recipient: the letter leaves the player and the base pays (points and gold).}
	Actor pl = Game.GetPlayer()
	If GetStage() != 20 || IsStageDone(100) || !LetterBase || pl.GetItemCount(LetterBase) < 1
		Debug.Trace("[AoT] Courier: delivery refused, stage " + GetStage() + " letters " + pl.GetItemCount(LetterBase) + ", " + self)
		Return False
	EndIf
	Debug.Trace("[AoT] Courier: delivered band=" + Band + " hold=" + HoldIndex + " " + Names() + ", " + self)
	SetObjectiveCompleted(20)
	Return Parent.Deliver()
EndFunction

Function Finish(Int aiId)
	{Delivered, expired or abandoned: the letter never stays with the player.}
	_closing = True
	ObjectReference l = LetterRef()
	If l
		Game.GetPlayer().RemoveItem(l, 1, True)
		l.Delete()
	EndIf
	ReferenceAlias a = GetAlias(5) as ReferenceAlias
	If a
		a.Clear()
	EndIf
	Parent.Finish(aiId)
	_closing = False
EndFunction
