# Reading the SRD front to back, beside the app's code

The owner's plan (2026-12-23): "a 1 to 1, side by side comparison", with "a list of what's done from the
srd and also in code". One section a day, 2014 and 2024 side by side, from Thursday 2026-12-24. This page
is the list of sections; each section read gets a file of its own in `docs/srd/`.

The books: SRD 5.1 (2014, 403 pages) and SRD 5.2.1 (2024, 364 pages), both CC-BY-4.0, free from D&D
Beyond. The page numbers here are the PDF's. Only these two: nothing from the PHB or DMG goes in the app
(the owner: "ok to the srd only"); a player's own book is read in on their own device.

## How a section is read

1. **Read the book first,** every paragraph and table of it, in both years. Don't start from the code: a
   rule the app has never heard of only shows up this way.
2. **Write each rule as a row** in the section's file (`docs/srd/01-making-a-character.md`, …):

   | Rule | 2014 | 2024 | In the app | Check | State |
   |---|---|---|---|---|---|

   "In the app" is the file and function. "Check" is the test that `tests/all.sh` runs. The rule in our
   own few words, with its page.
3. **State** is one of: **right** · **right, no check** · **partly** (say what's missing) · **wrong** ·
   **missing** · **at the table** (the DM and players do it by talking: nothing to build).
4. **Fix what's wrong the same day,** with a check that fails without the fix. What's missing goes to the
   owner's to-do list, the ones a table meets most often first. Something people will see gets pictures first.
5. **Two ways to read it?** Look in [srd-rulings.md](srd-rulings.md); if it isn't there, ask the owner and
   write the answer there.
6. **Fill in the row below:** the day, who read it, and the counts.
7. **The index:** [srd-index.md](srd-index.md) is every rule on one page, with what's left first, the ones a table meets
   most at the top. It's made from the pages by `cc-srd-index.py`: when a rule is built, change its State on its page and
   make it again. A State that's left ends with its size (S, M, L), how often a table meets it, and a name shared by the
   rows one change would settle.

## The sections

| # | Section | 2014 pages | 2024 pages | Read | Rules | Right | Fixed | At the table | Left |
|---|---|---|---|---|---|---|---|---|---|
| 1 | [Making a character](srd/01-making-a-character.md): the steps, scores, levels, multiclassing, alignment, languages, inspiration | 56–60, 76 | 19–27 | 2026-12-24, Claude | 48 | 36 | 5 | 2 | 5 |
| 2 | [Species, backgrounds, feats](srd/02-species-backgrounds-feats.md) | 3–7, 60–61, 75 | 83–88 | 2026-12-24, Claude | 50 | 21 | 18 | 4 | 7 |
| 3 | [Barbarian, Bard, Cleric](srd/03-barbarian-bard-cleric.md) | 8–18 | 28–40 | 2026-12-24, Claude | 61 | 31 | 27 | 0 | 3 |
| 4 | [Druid, Fighter, Monk](srd/04-druid-fighter-monk.md) | 19–29 | 41–52 | 2026-12-24, Claude | 72 | 28 | 35 | 6 | 3 |
| 5 | [Paladin, Ranger, Rogue](srd/05-paladin-ranger-rogue.md) | 30–41 | 53–64 | 2026-12-24, Claude | 79 | 26 | 35 | 9 | 9 |
| 6 | [Sorcerer, Warlock, Wizard](srd/06-sorcerer-warlock-wizard.md) | 42–55 | 64–82 | 2026-12-25, Claude | 57 | 20 | 26 | 3 | 8 |
| 7 | [Equipment](srd/07-equipment.md): coins, weapons, armor, tools, gear, mounts, expenses, crafting | 62–74 | 89–103 | 2026-12-25, Claude | 76 | 29 | 28 | 8 | 11 |
| 8 | [Checks, saves, advantage, actions, exploring, moving, light, resting, downtime](srd/08-checks-exploring-resting.md) | 76–89 | 5–12 | 2026-12-25, Claude | 72 | 34 | 22 | 9 | 7 |
| 9 | [Combat, damage, healing, dying](srd/09-combat.md) | 90–99 | 13–18 | 2026-12-25, Claude | 50 | 26 | 16 | 0 | 8 |
| 10 | [How spellcasting works](srd/10-spellcasting.md) | 100–104 | 104–107 | 2026-12-25, Claude | 58 | 35 | 13 | 6 | 4 |
| 11 | [Conditions and the rules glossary](srd/11-conditions-glossary.md) | 358–359 | 176–191 | 2026-12-25, Claude | 96 | 56 | 23 | 7 | 10 |
| 12 | [The DM's part](srd/12-dms-part.md): travel, traps, poisons, diseases, madness, objects, environment, encounters | 195–205 | 192–203 | 2026-12-25, Claude | 68 | 13 | 14 | 26 | 15 |
| 13 | [Magic items](srd/13-magic-items.md): the rules, then A–Z | 206–253 | 204–253 | 2026-12-25, Claude | 352 | 135 | 79 | 57 | 81 |
| 14 | [Monsters](srd/14-monsters.md): the stat block's rules, then A–Z (the numbers by a tool, the traits by reading) | 254–357, 366–403 | 254–364 | 2026-12-25, Claude | 110 | 37 | 43 | 6 | 24 |

Not read: 2014's pantheons and planes (360–365), which have no rules.

## The spells

By level, both years together: each spell's text (`data/srd_spells.json`) beside what casting it does in
the app (`data/in_app.json`, `core/srd_spells.gd`, `core/in_app.gd`, `ui/sheet.gd _cast`, `ui/dm_card.gd`).
The class lists (2014 pages 105–113, and each class's list in 2024) go with their level.

| Level | 2014 | 2024 | Read | Page | Rows | Right | Fixed | At the table | Left |
|---|---|---|---|---|---|---|---|---|---|
| Cantrips | 24 | 27 | 2026-12-25, Claude | [spells-0](srd/spells-0.md) | 31 | 8 | 13 | 8 | 2 |
| 1 | 49 | 57 | 2026-12-25, Claude | [spells-1](srd/spells-1.md) | 57 | 16 | 24 | 14 | 3 |
| 2 | 54 | 57 | 2026-12-25, Claude | [spells-2](srd/spells-2.md) | 58 | 22 | 18 | 14 | 4 |
| 3 | 42 | 42 | 2026-12-25, Claude | [spells-3](srd/spells-3.md) | 42 | 8 | 20 | 10 | 4 |
| 4 | 31 | 34 | 2026-12-25, Claude | [spells-4](srd/spells-4.md) | 34 | 10 | 16 | 4 | 4 |
| 5 | 37 | 38 | 2026-12-25, Claude | [spells-5](srd/spells-5.md) | 38 | 7 | 13 | 9 | 9 |
| 6 | 31 | 31 | 2026-12-25, Claude | [spells-6](srd/spells-6.md) | 30 | 8 | 4 | 9 | 9 |
| 7 | 20 | 20 | 2026-12-25, Claude | [spells-7](srd/spells-7.md) | 19 | 5 | 5 | 5 | 4 |
| 8 and 9 | 31 | 33 | 2026-12-25, Claude | [spells-8](srd/spells-8.md) | 41 | 9 | 16 | 8 | 8 |

For each spell: casting time, range, area, targets, save or attack, damage and its type, higher levels,
duration and concentration, conditions, what it costs, and what ends it.
