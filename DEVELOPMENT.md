# Building Adventurers of Tamriel

This repository holds source only. Building it produces the files a release
archive carries; it does not produce an installed mod on its own.

## Papyrus

`Scripts/Source/*.psc` compiles with the Papyrus compiler that ships with the
Creation Kit. Besides this repository's source folder, the compiler needs the
script sources of everything these scripts extend or call, and none of them are
redistributable here:

| Import | Why |
|---|---|
| `<this repo>\Scripts\Source` | this project's scripts |
| `<Skyrim>\Data\Scripts\Source` or `<Skyrim>\Data\Source\Scripts` | vanilla and SKSE script sources |
| `<PapyrusUtil SE>\Scripts\Source` | `StorageUtil` and `JsonUtil`, used by the core |
| `<Monster Hunt Missives>\Source\Scripts` | `MMH_RewardScript`, called by the MMH adapter |
| `<Headhunter - Bounties Redone>\Source\Scripts` | the Headhunter scripts the Headhunter adapter calls |

```
PapyrusCompiler.exe <script or folder> ^
  -f="TESV_Papyrus_Flags.flg" ^
  -i="<import 1>;<import 2>;..." ^
  -o="<where you want the .pex>"
```

**The game paths differ between installs**, which is why they are written as
placeholders rather than committed as a script. The Creation Kit puts the
vanilla sources in one of the two game folders above depending on how it was
installed - check which one exists. The list is order-independent and the
separator is `;`.

If the mod depends on another framework's scripts, that framework's
`Scripts\Source` joins the `-i=` list, and a row joins the table above.

## Public contract for other mods (version 1.1)

This is what a mod that wants to read the guild may rely on. Everything else in this file describes the mod's own
internals and may change between releases.

**Contract version: 1.1.** The version changes only by these rules: a new function or a new optional key is a minor
step (1.1 added the contracts API below); a changed meaning, a changed return value, a renamed or removed function, or a changed persisted key
is a major step (2.0) and ships with the old name kept for one major release where that is possible. A mod that calls
only what is listed below keeps working across every 1.x.

**Soft dependency.** Call these scripts only after checking that the mod is installed, so yours still loads without it:

```
if Game.IsPluginInstalled("AdventurersOfTamriel.esp")
    Int rank = AoT_Core.GetRank()
endif
```

All functions are `Global` on the script `AoT_Core`. They never write, never block and never throw; they return the
sentinel written next to them when the guild is absent or the save is empty.

| Function | Returns | If absent / unknown |
|---|---|---|
| `Int GetRank()` | the player's rank, 0 (F) to 6 (S). **0 also means "never joined"**: to tell F from not joined, use the next row with `Game.GetPlayer()` | 0 |
| `Int GetAdventurerRank(Actor a)` | the rank of any actor that belongs to the guild, 0 to 6. For the player: the rank once the player has taken a first contract | **-1** (not a member, the player before the first contract, `None`, or `_Adventurers.esp` not loaded) |
| `Int GetPoints()` | points earned inside the current rank | 0 |
| `Bool IsPromotionEligible()` | the points reached the step of the current rank | False |
| `Int LadderStep(Int rank)` | points needed inside `rank` to become eligible | -1 |
| `Int SchemaVersion()` | version of the persisted format in this save | 0 |

NPC members can also be read with no script at all: `GetFactionRank` on the faction `AoT_GuildFaction`
(`AdventurersOfTamriel.esp`, form `0xE36`) returns the rank, and **-2 for a non-member** (the faction call,
not `GetAdventurerRank`, which maps that case to -1). The player is not in the faction.

**Not part of the contract (internal; may change in any release):** every write function (`OpenContract`,
`CompleteContract`, `AbandonContract`, `ExpireContract`, `VoidContract`, `AdjustPoints`, `MarkBandPaid`, `Promote`,
`SetCardTree`), the contract ledger reads, the card and exam scripts, and the persisted keys. A mod must not write
guild state outside the functions of `AoT_Api` below. If it needs the guild to react to something (for example a contract of its own), ask for a function in
an issue instead of calling a write.

**Promotion event (1.0).** When a promotion happens, `AoT_Core.Promote()` sends the mod event `AoT_Promoted` once, after the rank has risen and the points have restarted. `numArg` is the new rank in the scale of `GetRank()` (0 = F ... 6 = S); `strArg` is empty; the sender is the player. A refused promotion (not eligible, or already S) sends nothing. Register for it the usual way:

```
Event OnInit()
    RegisterForModEvent("AoT_Promoted", "OnAoTPromoted")
EndEvent

Event OnAoTPromoted(String asEventName, String asStr, Float afNewRank, Form akSender)
    Int newRank = afNewRank as Int
    ; react here
EndEvent
```

The registration is per script and does not survive a missing mod, so register again on game load if your script needs it. The name, the arguments and their meaning are frozen for every 1.x.

### Contracts for other mods (1.1)

Another mod can read the guild halls and the combat offers on a hall's board, and let one of its own actors take an
offer. All functions are `Global` on the script `AoT_Api` and never throw: they answer the sentinel in the last column,
and every write answers `0` or a refusal code. Check `Game.IsPluginInstalled("AdventurersOfTamriel.esp")` first.

**Halls.** A hall is an index from 0 to `HallCount() - 1`, the same order in every save.

| Function | Returns | If absent / unknown |
|---|---|---|
| `Int ApiVersion()` | 1 | (the script is missing: the call fails, so check the plugin first) |
| `Int HallCount()` | how many halls exist (9 in 1.6) | 0 |
| `Location HallSeat(Int hall)` | the city of the hall (a `Skyrim.esm` location) | `None` |
| `Cell HallCell(Int hall)` | the hall's interior cell | `None` |
| `ObjectReference HallDoor(Int hall)` | the hall's exterior door | `None` |
| `Int HallNear(ObjectReference ref, Float radius = 4096.0)` | the hall `ref` stands in; else the hall whose exterior door is nearest in the same worldspace, within `radius` | -1 |

**Offers.** `CombatOffers(hall)` lists the combat offers on that hall's board right now: dungeon, lair, risen boss and
relic contracts of the guild itself. Missions, the emergency call, guild-only contracts and other mods' notes are not
listed. Each offer has an id (an `Int` above 0). The id names that one offer: when the guild offers the same contract
again later, it gets a new id and the old one answers state 0.

| Function | Returns | If absent / unknown |
|---|---|---|
| `Int[] CombatOffers(Int hall)` | the ids of the combat offers on the hall's board | empty array |
| `Int OfferState(Int id)` | 0 gone or unknown, 1 on the board, 2 claimed, 3 captured, 4 handed to the player, 5 settled | 0 |
| `Int OfferBand(Int id)` | the band, 0 (F) to 5 (S) | -1 |
| `Int OfferType(Int id)` | 0 dungeon, 1 lair, 2 risen boss, 3 relic | -1 |
| `Location OfferLocation(Int id)` | the place | `None` |
| `Int OfferGold(Int id)` | the gold the offer pays (what its note promises the player) | -1 |
| `Actor OfferClaimant(Int id)` | the actor that claimed it | `None` |

**Claims.** An actor that is not the player can claim an offer: its note leaves the board and nothing enters the
player's contract list. The claim then ends in one of two ways. **Settle** closes it for the actor: on success the
actor gets the offer's gold and points, on failure nothing is paid and nothing is lost; either way the offer is gone
and the board offers something new on its next refresh. **Capture** marks it as taken over, and **hand** gives it to
the player as if the player had taken the note: it enters the player's list and the guild pays the player on
delivery, as for any contract.

| Function | Does | Answers |
|---|---|---|
| `Int ClaimOffer(Int id, Actor who)` | `who` claims the offer. An actor without a guild rank joins the guild at rank F (0) | 0, 1, 2, 3, 4, 5, 6 |
| `Int SettleClaim(Int id, Bool success)` | closes a claimed or captured offer for its actor | 0, 1, 2 |
| `Int CaptureClaim(Int id)` | a claimed offer becomes captured | 0, 1, 2, 8 |
| `Location ClaimPlace(Int id)` | where a claimed or captured offer takes place | the place, or `None` |
| `ObjectReference ClaimSpot(Int id)` | the living boss, or the relic chest, of a claimed or captured offer | the reference, or `None` |
| `Int HandClaimToPlayer(Int id)` | a captured offer goes to the player | 0, 1, 2, 8, 9, 10 |
| `Int GetAdventurerPoints(Actor a)` | the points of a member: the player's points inside the current rank, or an NPC's points from settled claims | -1 for a non-member or `None` |

Answer codes: **0** done; **1** the guild is not ready (plugin missing, or a save newer than the mod); **2** unknown
id, or the offer is not in the state the call needs; **3** not a combat offer; **4** the actor is the player; **5** the
actor is `None` or dead; **6** already claimed; **8** the contract cannot go on (its boss is dead, its relic is gone,
or the guild ended it); **9** the player is not a guild member; **10** the player's contract list did not open. 7 is
unused.

```
if Game.IsPluginInstalled("AdventurersOfTamriel.esp")
    Int hall = AoT_Api.HallNear(follower)
    Int[] offers = AoT_Api.CombatOffers(hall)
    if offers.Length > 0 && AoT_Api.ClaimOffer(offers[0], follower) == 0
        ; later, when your actor is done:
        AoT_Api.SettleClaim(offers[0], true)
    endif
endif
```

An NPC's points live in the save under the actor (`aot_npc_points`) and only grow by `SettleClaim`; they do not
promote the NPC. A claim does not expire on its own: settle or hand every claim you make.

The sections below document the whole core, for contributors. Only the tables above are the contract.

## The core API (`AoT_Core`)

`Scripts/Source/AoT_Core.psc` is the surface every other part of the mod
calls: the contract board, the attendant, the adventurer card, the promotion
exam. It is a script of global functions only - call it as
`AoT_Core.GetRank()`, with no form and no property to fill. It needs
PapyrusUtil SE at runtime.

### Identifiers

| Rank | 0 | 1 | 2 | 3 | 4 | 5 | 6 |
|---|---|---|---|---|---|---|---|
| letter | F | E | D | C | B | A | S |

| Band | 0 | 1 | 2 | 3 | 4 | 5 |
|---|---|---|---|---|---|---|
| meaning | Low | Med | High | VeryHigh | own rank-A contract | own rank-S contract |

The rank is not the band: there are more ranks than bands, and which bands a
rank draws from is data (the weights below), not code.

Contract states: 1 open, 2 completed, 3 abandoned, 4 expired.

### Reads

| Function | Returns |
|---|---|
| `Int GetRank()` | current rank, 0 to 6. One rank for the whole guild, every branch |
| `Int GetAdventurerRank(Actor a)` | guild rank of any actor, 0 (F) to 6 (S); **-1 when the actor has no rank** (not a member, `None`, or the adventurers plugin is not loaded). Never 0 for "no rank": 0 is F. NPC members carry the rank as their rank in the faction `AoT_GuildFaction` (`AdventurersOfTamriel.esp`, form `0xE36`), so a mod can also read it with `GetFactionRank`. The player is not in the faction: for the player it is `GetRank()` once the player has joined, -1 before |
| `Int GetPoints()` | points earned inside the current rank; never below 0 |
| `Bool IsPromotionEligible()` | points reached the ladder step of the current rank. Points only make the player eligible; the exam is what promotes |
| `Int LadderStep(Int rank)` | points needed inside `rank` to become eligible; -1 at S or on a table error |
| `Int PointsForBand(Int band)` | what a completed contract of `band` is worth; -1 on error |
| `Int BandWeight(Int rank, Int band)` | draw weight of `band` for `rank`; -1 on error |
| `Bool IsBandPaid(Int band)` | the fee of `band` was paid |
| `Int ContractCount()` | contracts ever opened; ids run from 1 to this |
| `Int ContractState(Int id)` | 1 to 5, or 0 for an unknown id |
| `Int ContractBand(Int id)` | band, or -1 for an unknown id |
| `Int ContractDelta(Int id)` | points the contract actually applied, after the floor; 0 while open |
| `Int FindOpenContract(Quest q)` | id of the open contract of `q`, or 0 |
| `Int SchemaVersion()` | persisted-format version in this save; 0 if the core never wrote |
| `Int JoinedDay()` | the game day the player joined the guild (the day of the first contract, or of the first read in a save that predates the stamp); kept from then on |
| `Int CardSlots()` | how many perk-tree columns the card shows at most (5) |
| `String GetCardTree(Int slot)` | the skill (engine enum name, e.g. `OneHanded`) chosen for a card column; `""` when empty |
| `Int SkillCount()`, `String SkillEnumName(Int i)`, `Int SkillLevel(String skill)` | the 18 skills by enum name, and the player's level in one |

### Writes

| Function | Does |
|---|---|
| `Int OpenContract(Quest q, Int band)` | registers a contract the player took; returns its id, or 0 on error. `q` may be `None` (a contract with no quest). Opening a quest whose contract is still open returns the same id; opening it again after that contract ended returns a new one |
| `Bool CompleteContract(Int id)` | adds the band's points |
| `Bool AbandonContract(Int id)` | explicit abandon at the attendant: applies the table's abandon delta |
| `Bool ExpireContract(Int id)` | the quest's own deadline passed: applies the table's expired delta. The core keeps no timer; the deadline belongs to the quest that owns it, and the caller reports it |
| `Bool MarkBandPaid(Int band)` | records the fee of `band`; true only the first time |
| `Bool Promote()` | the exam's outcome: rank + 1, points restart at 0. Refused unless eligible |
| `Int AdjustPoints(Int delta)` | low level, floored, **not** idempotent; returns the delta applied |
| `Bool SetCardTree(Int slot, String skill)` | chooses the skill of a card column; `""` empties it. Refused (False) for a bad slot, for a skill already in another column, or when the save is newer than this build |

**Every contract event acts once.** An event changes only an open contract,
and the event claims the contract by removing its id from `aot_open` with
one native call (`StorageUtil.IntListRemove`), which returns how many copies
it removed. Of two callers racing on the same id only one sees `1`, so a
second call for the same contract - or a complete after an abandon - returns
`False` and changes nothing. (`IntListSet` cannot serve as the claim: it
returns the value just written, not the previous one.)

**Points never go below the floor, and the floor never goes below 0.** The
delta stored for the contract is the one actually applied.

**Losing points never lowers the rank.** `Promote()` is the only function that
writes the rank, and it only adds.

### The scoring table

`Data/Config/AdventurersOfTamriel/points.json`, read with `JsonUtil` and never
written. There is no scoring number in the scripts: a missing key makes the
event refuse and log, instead of falling back to a built-in value.

| Key | Type | Meaning |
|---|---|---|
| `aot_table_version` | int | format of this file |
| `aot_points_by_band` | int list, 6 | points per completed contract, by band, before the weight of its type |
| `aot_point_weight` | int list, 10 | weight of each point type: 0 combat, 1 client request, 2 gathering, 3 crafted goods, 4 courier, 5 missive kill or bounty hunt, 6 missive retrieve or track, 7 missive courier or gather, 8 missive of an unknown family, 9 request of a giver met in a hall (a list without it gives 4). A completed contract gives its band's points times this weight (`PointsFor`); the settings page can override each one |
| `aot_missive_family`, `aot_missive_family_type` | string list, int list | the script name on a missive's quest (read with PO3 `GetScriptsAttachedToForm`) and the point type it maps to; a name ending in `*` matches by prefix |
| `aot_gold_combat`, `aot_gold_client`, `aot_gold_gather`, `aot_gold_courier` | int list, 6 | gold of a reported contract by class and band (`GoldFor`), before the class percent of the settings page and the rank bonus. Missives quests are paid by Missives |
| `aot_fee_by_band` | int list, 6 | fee that unlocks each band at the attendant |
| `aot_ladder` | int list, 6 | points to become eligible from rank F, E, D, C, B, A (three times the 1.3 ladder since table version 4; a save from before has its points multiplied by 3 once, flag `aot_ladder_x3`) |
| `aot_delta_abandon` | int | delta of an abandon |
| `aot_delta_expired` | int | delta of an expired deadline |
| `aot_floor` | int | floor of the points; a negative value is read as 0 |
| `aot_band_weight_rank0` to `aot_band_weight_rank6` | int list, 6 | draw weight of each band for that rank |

`JsonUtil` caches the file for the session; a change on disk is seen after
the next save load, or after `JsonUtil.Unload` on the path
`../../../Config/AdventurersOfTamriel/points`.

### The rank bonus (D231)

`Data/Config/AdventurersOfTamriel/rank_bonus.json`, read with `JsonUtil`. One
row per rank, index 0 (F) to 6 (S), and the table is **substitutive**: row N is
the whole bonus of rank N, nothing adds up across ranks, and only the current
rank's bonus applies. Members only; the settings page turns it off.

| Key | Type | Meaning |
|---|---|---|
| `aot_rank_bonus_version` | int | format of this file |
| `aot_bonus_carry` | int list, 7 | carry weight of each rank's ability |
| `aot_bonus_poison` | int list, 7 | poison resistance (percent) of each rank's ability |
| `aot_bonus_gold_pct` | int list, 7 | percent added to the gold of a reported contract (`GoldFor`) |
| `aot_bonus_fee_pct` | int list, 7 | percent taken off every band fee (`AoT_Attendant.FeeForBand`) |
| `aot_bonus_spell_id` | int list, 7 | object id of each rank's ability in `aot_bonus_plugin` |
| `aot_bonus_plugin` | string | the plugin that holds the abilities |

Carry weight and poison resistance live in records: one constant-effect
ability per rank (`AoT_RankBonus_F` to `AoT_RankBonus_S`, shown under Active
Effects). `AoT_Core.SyncRankBonus` puts the current rank's ability on the
player and takes every other one off; it runs on the join, on a promotion, on
every save load (the settings page hears it) and when the switch changes, and
it adds nothing that is already there. The two percent columns are read at the
moment of use and rounded half up in whole numbers (`AoT_Core.ApplyPercent`).
Changing a record column means rebuilding the abilities, so their magnitudes
in the plugin and in this file must agree.

The switch is the save key `aot_opt_rank_bonus` (Int, global; absent or 1 =
on, 0 = off). It is an option like the other `aot_opt_*` keys, not part of the
persisted format below.

### Persisted state

Everything lives in the PapyrusUtil co-save (`StorageUtil`), next to the game
save. **This format does not change in place**: a save written by one version
must load in every later one. A new key may be added without a schema change;
a change in the meaning or layout of an existing key bumps `aot_schema`, takes
a new key name, and ships with a migration. A build that finds a schema newer
than its own refuses to write.

| Key | Type | Holder | Content |
|---|---|---|---|
| `aot_schema` | Int | global | persisted-format version, 2 (a save at 1 is migrated on its first write; no other key changes) |
| `aot_joined_day` | Int | global | game day the player joined (schema 2) |
| `aot_card_tree_0` to `aot_card_tree_4` | String | global | skill chosen for each card column; absent or empty = none (schema 2) |
| `aot_uniform_swap` | Int | global | 1 or more once the staff the save already held were changed into the guild uniform (`AoT_Hall.SwapUniforms`, at load) |
| `aot_rank` | Int | global | the rank; its only writer is `Promote()` |
| `aot_points` | Int | global | points inside the current rank |
| `aot_bands_paid` | Int list | global | bands whose fee was paid |
| `aot_contracts` | Int list | global | the contract ledger, one packed entry per contract |
| `aot_open` | Int list | global | ids of the contracts still open |
| `aot_contract_kind` | Int list | global | kind of a contract, one entry `id * 16 + kind` written once at open, kind 1 to 15; absent = a board contract. Added without a schema change: the ledger entry keeps its layout |
| `aot_contract_id` | Int | the contract's `Quest` | id of that quest's latest contract |
| `aot_gld` | Int list | global | the guild board, one entry per guild of `guilds.json` (index 0 = the Unregistered): `state + 8 * relation + 64 * points`, state 0 never seen, 1 live, 2 gone; relation 1 neutral. Absent = never seeded (the first hall entry seeds it) |
| `aot_gld_day` | Float | global | game day of the last count's period boundary |
| `aot_gld_bottom`, `aot_gld_bottom_n` | Int | global | 1 + the index of the guild last at the bottom of the board, and the periods in a row it stayed there |
| `aot_gld_adv` | Int list | global | the guild of each hall adventurer, in the order of the form list of `AdventurersOfTamriel_Guilds.esp`: 1 none, 2 + the guild index |
| `aot_rkn` | Int list | global | the individual ranking, one entry per name of `guilds.json`: `state + 8 * points`, state 0 never seen, 1 on the board, 2 retired |
| `aot_score` | Int | global | the player's ranking points (not the rank points) |
| `aot_score_init` | Int | global | 1 or more once the ranking points started (a member's save starts at the total of its rank, once) |
| `aot_pg_name` | String | global | the name of the player's own guild; present = it exists |
| `aot_pg_members` | Form list | global | the companions registered at the attendant (never the player) |
| `aot_pg_pts` | Int | global | the guild's ranking points (the same delta as `aot_score`, floor 0) |
| `aot_pg_since` | Float | global | game day the guild was founded |
| `aot_pg_day` | Float | global | game day it fell below the minimum of members; absent = not below |
| package override (`ActorUtil`) | `FollowPlayer`, priority 100 | the rescued person | added when the player frees her, removed when she is led out of the place and when the contract closes (D263) |

Ledger entry: `state + 8 * band + 64 * (delta + 1024)`, with `state` 1 to 5 (5 = void: closed with no points),
`band` 0 to 5 and `delta` -1024 to 1023 - every term non-negative, so integer
division decodes it. Zero is never a valid entry, id or state, because
`StorageUtil` stores 0 as an unset key.

Eligibility, career totals and per-state counts are derived from these keys
and are never stored.

## Translatable text

How to make a translation, for translators: [TRANSLATING.md](TRANSLATING.md).
This section is how the code reads the text.

Every line the player reads from a script or from the settings page comes from
`Interface/Translations/AdventurersOfTamriel_<LANGUAGE>.txt` (UTF-16 LE with a
byte order mark, one `key<TAB>value` per line, CRLF). The release ships the
English file under all eleven language names, so a missing translation shows
English and never a raw key.

- **Keys** start with `$AoT_`, then the area (`MCM`, `Msg`, `List`, `Card`,
  `Note`, `Skill`, `Hold`, `Mat`) and a name in CamelCase:
  `$AoT_MCM_CardKey`, `$AoT_Msg_NotMember`.
- **Values** are marked by `{}`, and the key carries one `{}` per value, in
  the same number as the text: `$AoT_List_PlaceBand{}{}` holds `{}, band {}`.
  A translation may move a `{}` but must keep the count. A value is inserted as
  it is.
- **A line break is never inside a value.** Text that spans lines is split into
  one key per line, and the script joins them.
- **The settings page** (`AoT_MCM`) passes `$AoT_...` keys to SkyUI, which
  looks them up itself. Text built from parts (the column labels, the
  key-conflict message, skill names) goes through the script functions below.
- **Scripts** call `AoT_Core.T(key, english)`, `T1(key, english, value)` or
  `T2(key, english, value1, value2)`. The lookup is Lodestone's translator; when
  it is missing or the key does not resolve, the English written in the call is
  shown, filled the same way. The English in the call and the English file must
  say the same thing.
- **Identifiers stay English.** Hold names and rank materials are keys of the
  JSON config and of saved state; only their label is translated
  (`$AoT_Hold_<name>`, `$AoT_Mat_<name>`, `AoT_Core.HoldLabel`,
  `AoT_Core.MaterialLabel`). The labels a contract note gets on the board
  (`[Band X]`, `[Above Rank]`, `[Near <hold>]`) are translated too, and the
  board removes them before labelling again in either spelling, so a note
  labelled in English in an older save is relabelled cleanly.

## The adventurer card (`AoT_Card`, `Panel/card.html`, `AoT_MCM`)

A one-screen web panel with the player's own record (rank, level, joined date, points toward the next rank, promotion exam ready, contracts completed / in progress / failed, fee status) and the perk trees the player chose. It reads `AoT_Core` at every opening and keeps no guild state of its own, and it has no action on the guild. The one thing it does is spend a perk point: a click on a node asks `Lodestone.TryBuyPerk`, which buys in one atomic step or changes nothing.

- Opens on a hotkey (F7, DirectX scan code 65, `AoT_Card.HotkeyCode`). The same key closes it, and so do Esc and the Close button.
- Goes through the Lodestone `WebUI*` bridge. Version floors, never one number: `WebUIMinVersion` 1023000 for the web surface, `WebUIFocusMinVersion` 1022000 for focus, and `PerkMinVersion` 1037000 for the perk surface; it also asks `WebUIHasCapability("view-focus")`. Without the web floors the key shows the same facts in a message box; without the perk floor the card opens with no trees and says so.
- Handshake: the view is shown first and focus is asked only after the page itself calls `AoTCardAction("ready-...")` (a loaded page is not necessarily our page). No answer in 6 s: hide, no focus, message box. A watchdog polls `WebUIIsViewFocused` every second and closes the panel if the focus is gone.
- Payloads are partial: a header first, then `c_trees|N`, then one payload per column, so the first tree draws while the next ones are still being read. The page asks nothing of the game's rules: the state of every node (0 locked, 1 can buy, 2 owned, 3 partly owned and the next rank can be bought, 4 partly owned) comes from Papyrus, which reads `HasPerk` and `IsPerkEligible` per node. A tree node is the first rank of a perk; later ranks hang on `Perk.GetNextPerk`, and the perk bought next is the one after the highest rank owned.
- A buy is `AoTCardAction("buy|column|node")`. Papyrus re-reads the tree of that column, works out the perk, calls `TryBuyPerk`, logs `[AoT] Card: buy ... points before -> after, owned` and pushes the column again.
- Which trees: the skills chosen in the MCM page (`AoT_MCM`, five menus, each listing the skills whose tree is loaded plus "(none)"; the same skill is refused twice). With every menu on "(none)" the card shows the five skills of highest level. The choice lives in the save, never in a script.
- The page is `Panel/card.html` plus `Panel/fonts/` (Cinzel 500 and 700 as `.woff2`, `OFL.txt` with the license; no request leaves the page). The whole folder is packed for `PrismaUI/views/AdventurersOfTamriel/` (Prisma UI, the backend the card is tested on) and `Magelight/AdventurersOfTamriel/` (Magelight UI, same page). ES5 only, so the same file runs on both.
- The main plugin `AdventurersOfTamriel.esp` carries two Start Game Enabled quests: `AoT_CardQuest` (script `AoT_Card`) and `AoT_MCMQuest` (script `AoT_MCM`, a SkyUI `SKI_ConfigBase`). The card and the settings page are part of the base mod, and Lodestone, a panel framework (Prisma UI or Magelight UI) and SkyUI are requirements of the mod.

## The ranking board (`AoT_RankingBoard`, `AoT_Ranking`, `Panel/ranking.html`)

From 1.5 every hall has a second board, "Guild Rankings": the activator `AoT_GuildRankingBoard` (`0x801` of
`AdventurersOfTamriel_Guilds.esp`, the mesh of the contracts board) with the object script `AoT_RankingBoard`.

- `AoT_Hall._EnsureRankBoard` places one per hall, under the StorageUtil key `aot_rboard_ref_<hold>`. Its spot is the
  float list `aot_hall_rankboard_<n>` of `Config/AdventurersOfTamriel/halls.json` (x, y, z and the rotation Z in degrees,
  in the hall cell), not a marker of the hall plugin: it is placed disabled at the contracts board marker, set on its
  spot, then enabled. Without the guilds plugin nothing is placed.
- Activating it runs the guild count (`AoT_Guilds.Tally`, a no-op when no period is due) and opens `ranking.html` through
  the same `WebUI*` bridge and handshake as the card (view `AdventurersOfTamrielRanking`; the page says `ready`, then
  focus; a watchdog closes it when the focus is lost). Esc and the Close button close it.
- Payload (`AoT_Ranking.Payload`): `r_lang|<code>`, one `g|pos=|name=|pts=|u=|me=` per live guild (u=1 the Unregistered,
  me=1 the player's own guild),
  one `n|pos=|name=|rank=|hold=|guild=|pts=|me=` per name on the board with the player among them when inside, and
  `me|score=|position=|in=|gap=|last=|board=`. The order is the one of `AoT_Guilds.DumpToLog`.
- No panel, a refused view or a page that does not answer: `AoT_Ranking.ShowPlain`, a message box with the first ten
  guild lines.

## The player's guild (`AoT_PlayerGuild`, `Panel/guildname.html`)

From 1.5 a member of rank C or higher may found a guild at the attendant, for `aot_pg_price` gold, with companions at
their side. The quest `AoT_PlayerGuildQuest` (`0x802` of `AdventurersOfTamriel_Guilds.esp`) carries the script; the
values live in `guilds.json` (`aot_pg_*`).

- Topics: "I want to found my own guild." (action 40) and "Register my companions." (action 41) of
  `AoT_Attendant.RunAction`; the globals `AoT_PGState` and `AoT_PGPrice` gate them. The refusal has two lines, picked
  by the global `AoT_PGNeed` (the companions needed, the player not counted, `MinFor(Manager()) - 1`): one companion,
  else two.
- A member is alive, a player teammate, an NPC (`ActorTypeNPC`), not a summon, and registered. The count includes the
  player. Minimum `aot_pg_min` when a follower manager is loaded, `aot_pg_min_nonff` with the vanilla follower system
  only. `AoT_PlayerGuild.Manager()` detects the manager: Nether's Follower Framework (read without a master), else the
  first plugin of the list `aot_pg_mgr_plugin` that is loaded, else the first SKSE plugin of `aot_pg_mgr_dll` that
  `SKSE.GetPluginVersion` knows (the name the DLL declares to SKSE, not the file name). A new manager is a line in
  `guilds.json`, with no recompile. The cap is `1 + nwsFollowerMaxCount` with NFF, `1 + aot_pg_max_followers` with
  another manager, else the minimum. Each minimum computed logs `[AoT] PlayerGuild: manager=<nff|plugin:..|dll:..|vanilla>`.
- The list is read at a hall entry and the ranking board (`AoT_Guilds.Tally`) and when a contract closes; below the
  minimum one game-time timer of `aot_pg_days` days starts, and the guild is undone when it runs out.
- The name page (`AoTOnGuildName`, `AoTGuildNameAction`, `AoTGuildNameLog`) has a text field and a clickable list of
  `aot_pg_names`; without a panel a name of that list is drawn. The gold is taken only when a name comes back.
- The card gets `c_guild`, `c_guild_n`, `c_guild_pos`, `c_guild_left`, always sent and empty without a guild.

### Work for the player's guild: missions only for a guild

Missions of kind 2 (`AoT_Contract.Kind`, written to the ledger by `TryOpen`) are given only to a player with a
guild. Their lists are in `missions.json`: `aot_mis_guild_flst` (one FormList per band, local ids of the missions
plugin, 0 for a band with none) and `aot_req_guild_flst` (the master's requests).

- One gate, `AoT_PlayerGuild.GuildOnlyGate(who)`: the player's guild exists and fewer than `aot_guild_only_cap` of these quests
  run (an untaken offer counts). It logs `[AoT] GuildOnly: gate who= guild= live= cap= open2= pass=`.
- The master's rank line tries a guild request first, outside the common request cap; without a guild, or at the
  cap, the common request as before. The giver roll of the hall never draws them.
- The board adds at most `aot_guild_board_offers` of them per refresh, after the common offers and outside their count;
  the note name ends with ` [Your Guild]` (`$AoT_Note_Company`; 1.5.0 test builds wrote ` [Company]`, still cut).
- A guild undone while one is open: that contract goes on until it closes; the gate stays closed.

## The missions plugin (`AdventurersOfTamriel_Missions.esp`)

Contract types beyond the dungeon contracts live in their own light plugin, with masters `Skyrim.esm` and
`AdventurersOfTamriel.esp` only. Its quests use the same quest base as every board contract (`AoT_Contract`), so the
ledger, points, fees and the report at the attendant work for them unchanged. The board reads the FormList of each band
from `Config/AdventurersOfTamriel/missions.json` (`aot_mis_band_flst`, local ids) and draws those quests together with
its own lists; with the plugin absent the lists are empty and the board behaves as before.

The first type is item recovery (`AoT_ContractRecovery`, one quest per hold): the quest creates a quest item in the
chest at the end of a camp, objective 20 asks to recover it and objective 40 to bring it to the attendant, who takes it
on the report. When the chest loads or resets without the item, and the player does not hold it, the chest alias puts a
new one in it.

## The Missives adapter (soft dependency, D-35)

Missives, Headhunter and MMH are **soft** (D-35, Rev 24): the core never has a third-party master. Each gains an adapter in its own plugin, with that mod as master. The first adapter is `AdventurersOfTamriel_Missives.esp` (masters `Skyrim.esm, Update.esm, Missives.esp`).

Presence check (runtime, no error when missing):

```
if Game.GetFormFromFile(0x001D95, "Missives.esp") != None
    ; adapter present, board serves both pools
endif
```

Without the adapter the board serves only our own contracts. The board reads the Missives FormLists (`_M_ListQuests*`) **in game** via `Game.GetFormFromFile` so SkyPatcher injections are visible, and tests each entry as `Quest` before use. BadGuys lists are not read: it does not expose `_D_ListQuests*` (D029). A quest the board starts is only an offer (`aot_missives_offer`, band in `aot_offer_band`); the adapter opens the contract when the quest reaches stage 20 and closes it by stage 100, 103, 105 or 110 (D026). See D005/D006 for stage table, D-30 via(c) re-apply and E-12 above-rank note (StoresText on 00F0C6, alias Missive index 6).

## The promotion exam (`AoT_Exam`, `AoT_Hall`)

Promotion stays "points enable, a test promotes" (`IsPromotionEligible`, then `Promote`). Where the ladder asks for a test is data, in `Config/AdventurersOfTamriel/points.json` (indexed by the current rank, F to A): `aot_exam_required` (0 none, 1 exam room, 2 emergency call), `aot_exam_foes` (bandits) and `aot_exam_boss` (bosses).

```
Int  AoT_Core.ExamKind(Int aiRank) Global      ; -1 on a short table
Bool AoT_Core.CanOfferExam() Global            ; eligible and the step asks for the room exam
Bool AoT_Core.PromoteWithoutExam() Global      ; eligible and the step asks for none
Bool AoT_Exam.StartExam() Global               ; spawns the foes at the examiner spot
Function AoT_Exam.Tick() Global                ; win -> Promote; leaving, dying or a lost record -> abort
```

State lives under `aot_exam_state`, `aot_exam_rank`, `aot_exam_hall` and the FormList `aot_exam_foes`. Losing or fleeing touches neither points nor rank. `AoT_Hall.EnsureFixtures` places the guild board (`AdventurersOfTamriel_ExamTalk.esp`) and the examiner (`AdventurersOfTamriel_Exam.esp`) at the markers of the hall the player stands in. `AoT_HeadhunterAdapter.FindReadyQuest` and `AoT_MMHAdapter.FindReadyQuest` scan the quest ids of `adapters.json` for one at stage 40; with the mod absent they return `None`.

## The SKSE plugin

`plugin-skse/` builds `AdventurersOfTamriel.dll`, the guild skills. It targets
Skyrim SE and AE through the Address Library (no VR), on CommonLibSSE-NG
(`extern/commonlibsse-ng`, a git submodule pinned to alandtse/CommonLibVR `ng`,
v6.7.1). Clone with `--recurse-submodules`, or run
`git submodule update --init --recursive` after cloning.

You need Visual Studio 2022 (C++ workload, CMake) and vcpkg with `VCPKG_ROOT`
pointing at it. The dependencies come from `vcpkg.json`. From a Developer
Command Prompt:

```
cd plugin-skse
cmake --preset vs2022-windows
cmake --build build --config Release
```

The DLL is copied after each build to `AOT_OUTPUT_FOLDER`, by default
`../../SKSE/Plugins` (the mod folder that holds this repository); pass
`-DAOT_OUTPUT_FOLDER=<your Data>/SKSE/Plugins` to the configure step to put it
somewhere else. The developer command prompt can replace `VCPKG_ROOT` with
Visual Studio's own copy of vcpkg; set it again after opening the prompt if
yours lives elsewhere. A long checkout path can push vcpkg's build tree past
the Windows path limit; `VCPKG_INSTALL_OPTIONS=--x-buildtrees-root=<short dir>`
moves it.

The plugin writes `AdventurersOfTamriel.log` in the SKSE log folder.

### The skills

A skill is a module under `src/Skills/<Name>/`, with the same entry points
(`OnPostPostLoad`, `OnDataLoaded`, `OnPreLoadGame`, `OnPostLoadGame`,
`Request`, `Stop`, `Running`, `Supported`). `src/Skills/Skills.cpp` holds what
they share: the id, the stamina or magicka cost and cooldown of each skill, one skill at a
time, and the Papyrus natives. The DLL never reads a key and never writes text
on the screen: Papyrus decides what starts a skill, and a refusal comes back as
the mod event `AoT_SkillNotice` (`strArg` = reason, `numArg` = skill id), which
`AoT_Skills.Notice` turns into a translated line.

```
Bool  AoT_Skills.Start(Int id) Global Native        ; queued to the game thread; a refusal sends the notice
      AoT_Skills.Stop(Int id) Global Native
Bool  AoT_Skills.IsRunning(Int id) Global Native
Bool  AoT_Skills.IsSupported(Int id) Global Native  ; Arrow Spray needs Open Animation Replacer
Float AoT_Skills.CooldownLeft(Int id) Global Native ; seconds; a load clears every cooldown
Int   AoT_Skills.GetVersion() Global Native         ; 10600 for 1.6.0
```

The records live in `AdventurersOfTamriel_Skills.esp`, keyed by the skill id N:
the manual (BOOK `0x810+N`), the power (SPEL `0x820+N`), its effect (MGEF
`0x830+N`) and, for a skill whose body animation is an Open Animation Replacer
replacement, the global its conditions read (GLOB `0x840+N`). Arrow Spray's
replacement is `meshes/actors/character/animations/OpenAnimationReplacer/AdventurersOfTamriel_ArrowSpray`,
gated on GLOB `0x842` of that plugin: 1 with a bow, 2 with a crossbow, 0 when idle.
Shadow Step's is `.../OpenAnimationReplacer/AdventurersOfTamriel_ShadowStep`, gated
on GLOB `0x843` (1 while the step runs); without Open Animation Replacer the step
still runs, with its smoke and sound and no body pose.
Arrow Barrage's is `.../OpenAnimationReplacer/AdventurersOfTamriel_ArrowBarrage`, gated
on GLOB `0x849`; like Arrow Spray it needs Open Animation Replacer to run.

Crosscut Flurry, Stormfire Lunge and Stillblade Counter drive the whole body
from baked pose banks instead: one shared pose engine in `src/Skills/Pose/`
(namespace `AoT::Pose`), and the banks embedded in the DLL as RCDATA resources
by `src/Skills/skills.rc` (id = 100 x skill id + bank). Each skill copies its
bank into the engine's clip buffer when it starts; one skill at a time means
the buffer is never shared. Faultline Slam, Elemental Convergence and Arcane
Lift use the same engine; Arcane Lift's bank is longer than the buffer, so it
copies the frames it needs into the buffer on each tick instead of once. A bank of the wrong size leaves its skill
unsupported and says so in the log. Backstab keeps its own engine under
`src/Skills/Backstab/`.
The manuals are sold by the guild vendor through `vendor/aot_skills.json`, whose
two extra lists (`aot_stock_requires`, `aot_stock_skill`) keep a manual off the
shelf while its Matter plugin is missing, the skill cannot run, or the player
already knows it.

## What the author's own tree does differently, and why you do not need it

The author develops inside a Mod Organizer 2 instance, where this repository
sits inside the mod folder and the compiler writes `.pex` up into it, so the
game loads a build immediately. That arrangement is convenient and entirely
optional: it is one way of pointing `-o=`, and nothing in the source depends
on it.
