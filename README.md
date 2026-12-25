# Adventurers of Tamriel

An adventurers' guild for Skyrim: a branch of the guild in every hold, a board of ranked contracts from F to S, and
promotion earned through points and proof.

**Status: released.** Version 1.6.0 is on Nexus Mods:
https://www.nexusmods.com/skyrimspecialedition/mods/194936

## What the mod does

- A guild hall in each of the nine holds, with an attendant and a board of contracts.
- Seven ranks, F to S. Points make you eligible; a test (an exam room, or an emergency call) promotes you.
- A fee per band of contracts, paid to the attendant.
- Contracts of its own for the dungeons of the world, and, if you have them, contracts of Missives, Headhunter and
  Monster Hunt Missives served on the same board.
- An adventurer card (a one-screen panel) with your record and the perk trees you chose, where you can spend perk points.
- NPC adventurers who belong to the guild and keep a rank of their own.

## Requirements

What the base mod needs, from the scripts it contains:

- SKSE
- PapyrusUtil SE (the saved state and the tables)
- powerofthree's Papyrus Extender (the contracts that ask you to clear a place)
- Lodestone 1.15.0 or newer (the adventurer card, its portrait, the perk purchase and the guild skills go through it)
- Prisma UI (the card's panel; Magelight UI is the secondary backend)
- SkyUI (the settings page)
- Address Library for SKSE Plugins (AdventurersOfTamriel.dll, the guild skills)
- Optional: Strength Matters, Intelligence Matters and Agility Matters, one or more of them, for the guild skills. The guild vendor sells the manual of a skill only when its mod is installed, and the skill works once that mod has been started:
  - Strength Matters: Crosscut Flurry, Stormfire Lunge, Thunder Lunge, Stillblade Counter, Faultline Slam
  - Intelligence Matters: Elemental Convergence, Arcane Lift
  - Agility Matters: Backstab, Arrow Spray, Shadow Step, Arrow Barrage
- Optional: Open Animation Replacer. Arrow Spray and Arrow Barrage play through it; without it the manuals of those two skills are never on sale
- Optional: SKSE Menu Framework. Only when neither Prisma UI nor Magelight UI can draw the card, the card is a plain list in its window (rank, points, guild, ranking) instead of a message box; a click anywhere closes it. It needs Address Library and SSE Engine Fixes, as the framework does

The adventurer card and its settings page are part of the base mod, not an option: the main plugin carries the two quests
that start them, so a game without Lodestone, a panel framework and SkyUI loses the card and the settings page.

The Missives, Headhunter and Monster Hunt Missives adapters are optional, one each, and each needs its own mod.

## For other mods

A small read-only interface (your rank, any guild member's rank, the points) is documented and versioned in
[DEVELOPMENT.md](DEVELOPMENT.md#public-contract-for-other-mods-version-10).

## Credits

- The murmur of people talking in the guild halls is "Crowd_Talking" by ken788 (Freesound), CC0, via Pixabay, cut
  into a loop.
- The music of the halls is the game's own tavern music.

## License

The code in this repository is licensed under the GNU General Public License v3.0 (GPL-3.0). The full text is in
[LICENSE](LICENSE).

The license covers the code in this repository. It does not cover the mod's art assets (meshes, textures, sounds),
which are not part of this repository. The fonts in `Panel/fonts/` stay under the SIL Open Font License that comes
with them.

## What is in this repository, and what is not

```
Scripts/Source/     Papyrus source (.psc)
Panel/              the web page of the adventurer card
plugin-skse/        SKSE plugin source (C++), when the project has one
```

**This repository holds the source of what players receive.** The development records - design notes, phase logs,
decision history - and the development tools live in a separate private repository, on purpose.

## Building

See [DEVELOPMENT.md](DEVELOPMENT.md).

## Contributing

Issues and patches are welcome. Because the development history lives elsewhere, a pull request is judged on the code
alone - explain the why in the description rather than assuming shared context.
