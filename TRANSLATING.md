# Translating Adventurers of Tamriel

From version 1.4.1 every text the player reads can be translated without touching a
script: the plugins, the settings menu, the script messages and the adventurer
card. Version 1.5.0 keeps it that way for everything it adds: the player's own
guild, the guild rankings board, the rival adventurers and the new contracts.
Voice lines stay in English; a translation covers subtitles and on-screen text.

## What to translate

1. **The plugins.** `AdventurersOfTamriel.esp` and `AdventurersOfTamriel_Missions.esp`
   hold almost all the text; the Alternate Start adapter
   (`AdventurersOfTamriel_LAL.esp`) has the hall choice dialogue, and
   the three `AdventurersOfTamriel_Interiors` plugins hold the name of the halls and
   their doors. `AdventurersOfTamriel_Guilds.esp` (from 1.5.0) holds the name of the
   rankings board in the halls ("Guild Rankings") and the names of the rival
   adventurers: the generic "Rival Adventurer" and the given names, which are proper
   names and may stay as they are. `AdventurersOfTamriel_Missives.esp` has the
   objective "Report to the guild". `AdventurersOfTamriel_MainQuest.esp` (from
   1.5.0) holds the main quest: its dialogue, objectives, books and notes, and the
   names of its people and places. The other plugins have no text the player
   reads. Use xTranslator or SSE Translator and ship the translated .esp under the same file name. The
   plugins are not localized (no .STRINGS files): the text is inline. Translate
   names, book and note text, quest objectives, dialogue topics, player prompts
   and responses.
2. **The text file** `Interface\Translations\AdventurersOfTamriel_<LANGUAGE>.txt`,
   one per game language (CHINESE, CZECH, ENGLISH, FRENCH, GERMAN, ITALIAN,
   JAPANESE, POLISH, PORTUGUESE, RUSSIAN, SPANISH). The mod ships the English text
   under all eleven names; your file replaces the one of your language. It feeds
   the settings menu, the script messages and notifications, and it tells the
   card which dictionary to load.
3. **The card dictionary** `lang\<CODE>.css` next to `card.html`, in both
   `PrismaUI\views\AdventurersOfTamriel\` and `Magelight\AdventurersOfTamriel\`
   (the same file in both). Start from a copy of `lang\ENGLISH.css`; the comment
   at its top repeats the rules below. The same dictionary serves the portrait
   page and, from 1.5, the guild rankings board (`ranking.html`, keys `rank-*`;
   the guild and adventurer names on it are proper names and stay as they are)
   and the page that names the player's guild (`guildname.html`, keys
   `gname-*`; the names of its list are proper names too).

## The text file

- UTF-16 LE with a byte order mark, one `key<TAB>text` per line, CRLF line ends.
  Keep that encoding (Notepad: "Save as", encoding "UTF-16 LE").
- **Keys** are everything left of the TAB (`$AoT_...`). Never change them;
  translate only the text after the TAB.
- **`{}` marks a value** the game inserts (a place, a band, a number). The key
  carries one `{}` per value: `$AoT_List_PlaceBand{}{}` holds `{}, band {}`.
  You may move a `{}` inside the sentence, but keep the same number of them;
  otherwise a value goes missing or lands in the wrong place.
- **A text never holds a line break.** Text that spans lines in game is split
  into one key per line, and the mod joins them.
- **`$AoT_PanelLang`** is empty in the English file, and empty means the card
  stays in English. In your file, write the code of your card dictionary: the
  name of your .css file without `.css`, for example `GERMAN` for `lang\GERMAN.css`.
  The code is capital letters A to Z, digits, `_` and `-`, starts with a letter
  and has at most 32 characters.

### When a key is missing from your text file

It depends on who reads the key, so copy the whole English file first and
translate line by line:

- **Script messages and notifications, and the names built from parts in the
  settings menu** (the tree columns, the key-conflict message, skill names, hold
  and material names): a key missing from your file shows the English text.
- **The rest of the settings menu** (headers, option names, help text) is
  translated by SkyUI itself: a key missing from your file shows the raw
  `$AoT_...` key on screen.

## The card dictionary

- UTF-8. Each line is `--name: "text";`. Translate only the text between the
  quotes; keep the name, the colon, the two quotes and the semicolon.
- The file is data, never a program: a mistake in it can not stop the game. A
  line not written as above shows in English, and so may the line after it;
  the rest of the card stays in your language.
- **`{marker}` marks a value** (`{rank}`, `{day}`, `{month}`, `{year}`,
  `{points}` and others). Keep every marker of a line; put it where your
  language wants it.
- **A missing line, an empty text, or a text without one of its markers shows
  that line in English**; the rest of the card stays in your language. A
  dictionary that is missing or does not load shows the whole card in English.
- Write a quote inside a text as `\"`, a backslash as `\\`, and a line break
  as `\A` followed by a space (`"POINTS\A TO SPEND"`).
- **Length.** A text longer than its place first gets smaller, then is cut with
  `...`. Prefer short words in fixed boxes (the portrait note, "POINTS / TO
  SPEND", the portrait buttons).
- **Fonts.** The title font of the card and of the pages draws Western and
  Central European letters (Polish, Czech and the rest of Latin Extended) in
  Cinzel, and Cyrillic (Russian, Ukrainian) in Cormorant SC, a matching
  small-caps face. The body text uses Georgia, which draws the same letters.
  Japanese and Chinese have no font of their own in the card; they fall back
  to a system font, which may draw differently or not at all. Tell us if your
  language needs a font.

## What not to touch

- **Alias tokens and markup in plugin text:** `<Alias=Dungeon>`, `<Alias=Item>`,
  `<font face="$HandwrittenFont">`, `<font size="40">`, `<p align="center">`.
  Translate the words around them.
- **`Config\AdventurersOfTamriel\*.json`.** Hold names and other words there are
  lookup keys of the mod and of saved games. Translating them breaks the guild
  halls. Their on-screen labels are in the text file (`$AoT_Hold_...`,
  `$AoT_Mat_...`).
- **The crest images.** "ADVENTURERS OF TAMRIEL" on the crest is the guild's name.
- **Form IDs, masters, records.** A translation changes text only. Do not add,
  remove or move records.

## One translated plugin per mod version

A translated .esp belongs to the version it was made from. Installed over a newer
version, it can remove the records that version added. When the mod finds a
plugin older than its scripts, it says so in game with a message that names the
plugin. Name your download with the version you translated.

The plugins of 1.4.1 are the same files as those of 1.4.0, so a plugin
translation made from 1.4.0 fits 1.4.1. The changelog says when a version
changes a plugin.

Version 1.5.0 changes five plugins and adds two, so a plugin translation made
from 1.4.x does not fit 1.5.0:

- `AdventurersOfTamriel.esp`: new dialogue with the attendant (the help topics,
  founding a guild, registering companions).
- `AdventurersOfTamriel_Missions.esp`: the new contracts, among them those only a
  player's guild can take.
- `AdventurersOfTamriel_Missives.esp`: one new objective.
- `AdventurersOfTamriel_Interiors1.esp` and `AdventurersOfTamriel_Interiors3.esp`:
  the attendant and the examiner of some halls changed.
- `AdventurersOfTamriel_Guilds.esp`: new in 1.5.0.
- `AdventurersOfTamriel_MainQuest.esp`: new in 1.5.0.

The plugins 1.4.1 already had and that are not listed above are the same files in
1.5.0, and a translation of them made from 1.4.x still fits. The text file and
the card dictionary gained keys in 1.5.0: start again from the English ones and
keep your translated lines.

## How to test

1. Set the game language (`sLanguage` in `Skyrim.ini`, or the launcher) to yours.
2. Install the mod, then your translation so it overwrites the mod's files.
3. Check, in a new game or a save where you joined the guild:
   - the guild attendant's dialogue and the contract notes on the board;
   - a contract's quest objectives in the journal;
   - the settings menu, both pages, and the help text of a few options;
   - the adventurer card (hotkey set in the settings menu): every tab, a perk
     star, the portrait page;
   - a message box: talk to the attendant and open "abandon a contract";
   - from 1.5.0, the guild rankings board in a hall and, with a guild of
     your own, the page that names it.
4. Anything still in English, any `$AoT_...` or `{}` on screen, or any text cut
   short: note where, and report it with the mod version.

## Permission

Translations follow the permissions on the mod's Nexus Mods page.
