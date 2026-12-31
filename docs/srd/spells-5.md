# Spells: level 5

SRD 5.1 (2014) pages 105-194, 37 spells; SRD 5.2.1 (2024) pages 107-175, 38. Read 2026-12-25, both years side by side.
Class lists: right in both years. 2024 by a script against the spell headers; 2014 by a script for Bard, Paladin and Sorcerer, the other five by eye (the PDF's columns run together).

| Spell | 2014 | 2024 | In the app | Check | State |
|---|---|---|---|---|---|
| Animate Objects | p. 116: up to 10 objects by size, table of stats; +2 objects a level | p. 108: as many as the spell modifier; stat block; slam grows a level | Concentration only; no tokens, no attacks; 2024 text on the card lacks the stat block |  | **missing**: No objects as tokens with their stats (2014 by size, up to ten; 2024 as many as the casting modifier) and no bonus action to send them in to attack. [L · rare · summon tokens] |
| Antilife Shell | p. 116: 10 ft, undead and constructs pass | p. 109: the same, an Emanation | Concentration and the words; no ring on the map |  | **missing**: No 10-ft ring round the caster's token (core/srd_spells.gd:157 AURAS has two spells), and nothing says who may not come in or reach through. [S · rare · aura ring] |
| Arcane Hand | p. 118: 4d8 force, +2d8 a level; pushes by a contest, 2d6 crush | p. 110: 5d8; pushes and grapples by a save, 4d6 crush | `core/srd_spells.gd SUMMONS`, `ui/sheet.gd summon_turn`: moves 60 ft, fist; Push, Grapple and Crush on its card (`_hand_form`), any of them as it's cast, its bonus action from your next turn on; its rolls by the one it attacks; AC 20 and its hit points in words. The token itself can't be hit; the cover: words | fight_end, srd_spells, spells_mid, duet_spells, srd_1228_sheet | **partly**: The hand's token has no AC 20 or hit points and can't be targeted or destroyed (only a steed's gets them, core/table_net.gd:10693); its half cover is words. [M · rare · summon tokens] |
| Awaken | p. 120: 8 hours | p. 111: 8 hours | The data has the book's time in both years | spells_high | **fixed** |
| Cloudkill | p. 125: 5d8 poison, CON half, on entering or starting a turn there | p. 116: also at the cast; on entering, ending a turn or when it moves over you | 2024 deals its 5d8 at the cast too. Moving 10 ft a turn and Heavily Obscured: words only | spells_mid | **fixed** |
| Commune | p. 126: 3 questions, 25% a further cast | p. 116: the same | The words |  | at the table |
| Commune With Nature | p. 126: 3 facts | p. 116: the same, another list | The words |  | at the table |
| Cone Of Cold | p. 127: 8d8 cold, 60-ft cone, CON half, +1d8 | p. 117: the same | `_cast`, `_send_area` | spellcasting | right, no check |
| Conjure Elemental | p. 128: a CR 5 elemental, 1 minute to cast; hostile when concentration breaks | p. 118: a spirit: 8d8, DEX, Restrained | 2014: concentration only, the DM adds it. 2024: `data/in_app.json`; the 4d8 is known |  | **partly**: 2014: no CR 5 elemental on the map, nor its turning hostile when concentration breaks. 2024: no spirit token, and the Restrained one's save at each turn's start for 4d8 is only words. [L · rare · summon tokens] |
| Contact Other Plane | p. 129: INT save DC 15, or 6d6 psychic and insane till a long rest | p. 119: the same; Incapacitated | DC 15; your own INT save asked at the cast (`ui/sheet.gd _own_save`), but for a 2024 warlock's free one (Contact Patron): 6d6 psychic, 2024 Incapacitated until a long rest, 2014 in words | spells_mid, duet30_cast | **fixed** |
| Contagion | p. 129: melee spell attack; one of six diseases; CON saves, 3 made or 3 failed | p. 119: CON save: 11d8 necrotic and Poisoned; 3 made or 3 failed | 2014: asks which disease before the cast (closed: nothing spent), and the to-hit goes to the DM with it; each disease is a word on the creature (`core/lasting.gd ILL`) with its disadvantage on checks and saves, Filth Fever's on Strength attacks too, Mindfire's d10 as Confusion's. The save again as each of its turns ends, counted till three are made or failed, each casting's own (`Fight.three`, `ui/turn_due.gd _nap_end`), both years. In words: Flesh Rot's vulnerability, Seizure's Dexterity attacks, Slimy Doom's stun, 2024's ability | srd_area, spells_mid, wizard_casts, resave_three | **fixed** |
| Creation | p. 132: a 5-ft cube, longer by material | p. 121: the same | The words |  | at the table |
| Dispel Evil And Good | p. 136: five kinds have disadvantage on you; ends for a touch or a Dismissal (attack, CHA save) | p. 124: the same, Dismissal with no attack | No to-hit at the cast (`NO_ATTACK`); disadvantage on the DM's card for those five kinds (`core/item_play.gd against`). Break Enchantment and Dismissal: words | spells_mid | **fixed** |
| Dominate Person | p. 138: a humanoid, WIS, Charmed; longer with 6th, 7th, 8th | p. 126: the same | `data/in_app.json`, `core/save_edge.gd`, `core/play.gd longer_at`; the save again each time it takes damage: a line and a button for the DM (`core/turn_due.gd _hurts`), in 2024 with advantage when a player's hit did it, else plain; damage the DM types on one turn is one save till it's rolled | srd_kinds, srd_fixes, resave_three | **fixed** |
| Dream | p. 138: WIS or 3d6 psychic and no rest | p. 126: the same | `damageWhen` later, on the status row | srd_duet_1223 | right |
| Flame Strike | p. 145: 4d6 fire + 4d6 radiant, DEX half; +1d6 to one, your choice | p. 132: 5d6 + 5d6, both grow | 2014 with a higher slot now asks which damage grows, fire or radiant, and adds the 1d6 there; 2024 already grew both: `ui/sheet.gd` | spells_high (_strike) | **fixed** (seen 2026-12-27) |
| Geas | p. 148: WIS, Charmed 30 days, 5d10 once a day; 7th a year, 9th for good | p. 135: the same | The slot was all that was lacking: 7 or 8 now lasts 365 days and 9 until it's ended, in both years; the Charmed save and the 5d10 were there: `core/srd_spells.gd` days_of, used by later_rest | spells_high (_numbers), review5 | **fixed** (seen 2026-12-27) |
| Greater Restoration | p. 150: one of six things | p. 137: the same | `core/srd_spells.gd RESTORES`, `core/lay_hands.gd` | srd_kinds, materials | right |
| Hallow | p. 152: 24 hours; ward and one effect | p. 138: 24 hours; ward and one effect, Resistance among them | 2024: Resistance in the words. The data still says 1 hour to cast | spells_mid | **fixed** (words), **wrong** (2024's casting time) |
| Hold Monster | p. 154: WIS or Paralyzed, not undead, +1 a level, saves at the end of its turns | p. 140: the same, undead too | Each year's own note and text. The save again: as each of its turns ends a line and a button for the DM, with an Undo (`core/turn_due.gd _again`) | srd_kinds, srd_inspire, spells_mid, resave | **fixed** |
| Insect Plague | p. 157: 4d10 piercing, 20 ft, CON half, +1d10, again | p. 143: the same | `damageWhen` again. Difficult terrain: words | srd_damage | right |
| Legend Lore | p. 158: 10 minutes | p. 144: 10 minutes | The data has the book's time in both years | spells_high | **fixed** |
| Mass Cure Wounds | p. 162: 3d8 + modifier, six in 30 ft, +1d8, no undead or constructs | p. 147: 5d8 + modifier | `ui/heal_pick.gd most_of`, `core/heal_to.gd` | spellcasting, srd_review2 | right |
| Mislead | p. 165: invisible till you attack or cast; a double | p. 150: the same, or deal damage | Invisible until you attack or cast (2024: or deal damage); the double stays while you concentrate, with no token | spells_mid | **fixed** |
| Modify Memory | p. 166: WIS, Charmed and Incapacitated | p. 150: the same | `data/in_app.json`, `core/save_edge.gd`. Damage ends it | srd_kinds, duet30_fight | **fixed** |
| Passwall | p. 167: 5 by 8 by 20 ft | p. 151: the same | The words |  | at the table |
| Planar Binding | p. 168: CHA; 24 hours, longer by slot | p. 153: the same | The words; no save goes to the DM |  | at the table |
| Raise Dead | p. 173: 10 days, 1 HP, -4 less 1 a long rest | p. 157: the same | `core/play.gd REVIVE`, `ui/turn_ui.gd revive` | revive, srd_duet_1224 | right |
| Reincarnate | p. 174: a new body | p. 158: another table | Known already |  | **partly**: The cast only takes the slot and materials: it isn't among the spells that bring a dead player back, and the new body isn't rolled (2014 d100, 2024's own table). The new species' traits are for the DM and player. [S · rare] |
| Scrying | p. 176: 10 minutes; WIS with a modifier | p. 160: 10 minutes | The data has the book's time in both years | spells_high | **fixed** |
| Seeming | p. 177: CHA if unwilling | p. 160: the same | The words |  | at the table |
| Summon Dragon | - | p. 166: a Draconic Spirit, AC 14 + level, 50 HP + 10 | Concentration only; no token, no stat block on the card |  | **missing**: 2024 only: no Draconic Spirit token with its stat block (AC 14 + level, 50 HP + 10, as the page has it) that acts right after the caster. [L · rare · summon tokens] |
| Telekinesis | p. 185: a contest; Restrained till the end of your next turn; again each turn | p. 167: STR save, the same | 2024: a STR save on the DM's card, Restrained for a turn. 2014: your check rolled, the creature's is the DM's. Again on the concentration line: your action, no slot (`ui/sheet.gd _grip_again`). 2024: till the caster's next turn ends, not its own (`till` in `data/in_app.json`) | spells_mid, duet30_fight | **partly**: 2014: after your check, the DM's card should roll the creature's Strength check and put Restrained on it until the end of your next turn; today both are words. [M · rare] |
| Telepathic Bond | p. 185: eight creatures, an hour, ritual | p. 168: the same | The words |  | at the table |
| Teleportation Circle | p. 186: 10 ft across | p. 168: 5-ft radius | The words |  | at the table |
| Tree Stride | p. 188: 500 ft, once a round | p. 170: once a turn | Concentration and the words |  | at the table |
| Wall Of Force | p. 190: ten panels, or a dome or sphere of 10 ft | p. 172: the same | Drawn on the map before the slot is spent, and it stands there till it ends (`core/spell_walls.gd`, `ui/wall_place.gd`): a straight line, or a ring for the 10-foot dome; nobody walks or shoots through, everyone sees through | spell_walls | **fixed** |
| Wall Of Stone | p. 191: ten panels, AC 15, 30 HP an inch; DEX if closed in | p. 173: the same | Drawn on the map before the slot is spent, and it stands there till it ends (`core/spell_walls.gd`, `ui/wall_place.gd`), 200 ft of it with the 3-inch panels: no way through, no sight, cover | spell_walls, duet31_fight | **partly**: Its AC 15 and 30 HP an inch, and the DEX save of one closed in, are the DM's. [M · rare] |

## What's left, the ones a table meets most often first

1. Animate Objects, Summon Dragon, 2014 Conjure Elemental: no creatures.
2. Antilife Shell: not on the map. Wall of Stone's hit points.
3. Telekinesis 2014: the creature's Strength check and Restrained by the app (a card for a contest on the DM's screen).
4. Arcane Hand: a token that can be hit, with its AC and hit points; 2014's Grapple and Push by the app.
5. 2024 casting times: Awaken, Hallow, Legend Lore, Scrying.
6. 2014 Flame Strike's extra die, fire or radiant. Geas with a 7th-level slot or higher.
7. Contagion: 2024's picked ability; Flesh Rot's vulnerability, Seizure's attacks and Slimy Doom's stun, by the app. On a player,
   Dominate Person and 2024's Contagion from a monster: by Call a save (save_spell); a player's own: creatures only.
8. Dispel Evil and Good's Dismissal and Break Enchantment as buttons.
