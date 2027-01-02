# 1. Making a character

SRD 5.1 (2014) pages 56–60 and 76; SRD 5.2.1 (2024) pages 19–27. Read 2026-12-24, both years side by side.
How a section is read, and what the states mean: [srd-reading.md](../srd-reading.md). Checks are the names
`tests/all.sh` takes. Backgrounds (2014 page 60) are in section 2; advantage's details in section 8.

## The steps and the scores

| Rule | 2014 | 2024 | In the app | Check | State |
|---|---|---|---|---|---|
| The order: class, origin, scores, alignment, details | (not in the SRD) | p. 19 | `ui/make_quick.gd`: class first, the rest picked for you, each open to change | make_quick | right |
| The standard array: 15, 14, 13, 12, 10, 8, and where each class puts it | (2024's used) | p. 21 | `data/srd_origins.json`, `core/maker.gd fill` | srd_making | right |
| Rolled: 4d6, the lowest left out, six times | (2024's used) | p. 21 | `ui/make_quick.gd _scores_win` "Roll" | make_quick | right |
| 27 points, 8 to 15, and what each costs | (2024's used) | p. 21 | `core/maker.gd COST`, `core/build_plan.gd POINTS` | srd_making | right |
| The background raises its three scores: +2 and +1, or +1 each; 20 at most | the species does (section 2) | p. 21 | `core/maker.gd up_ways` | maker | right |
| The modifier: (score − 10) / 2, rounded down; −5 to +10 | p. 76 | p. 21 | `core/util.gd mod_of` | srd_making | right |
| Alignment: one of nine, or unaligned | p. 58–59 | p. 21–22 | The creator's last page asks (`ui/make_quick.gd _alignment_win`), or leaves it; a tap on the name's line shows it and picks one for any character (`ui/sheet.gd _who_card`). Spirit Guardians reads it | eight_rules | **fixed** |
| Common and two standard languages, picked or rolled | the species says which | p. 20 | `core/maker.gd _languages`, `LANGUAGES` | srd_making | right |
| An exotic or secret language, if the DM allows it | p. 59 | rare ones come from features (p. 20) | The creator's languages have the rarer ones folded, "if your DM allows it" (`core/maker.gd RARE`) | eight_rules | **fixed** |
| Primordial's four dialects understand each other | p. 59 | p. 20 | | | at the table |
| Starting gear from class and background, or (2024) coins | section 7 | p. 20 | `core/maker.gd kit_of`, `_gear`, `COINS`: CARRIES on the creator's last page. SRD 5.1 gives no coins to start with instead | maker, table_rules | **fixed** |
| A trinket: a roll on a d100 | (not in the SRD) | p. 26–27 |  |  | **missing**: No trinket: a table of 100 to roll or pick from in the creator, added to Gear. [M · rare · character details] |

## The numbers on the sheet

| Rule | 2014 | 2024 | In the app | Check | State |
|---|---|---|---|---|---|
| Hit points at level 1: the whole die and CON | class pages | p. 22 | `core/maker.gd _begin` | maker | right |
| Saves and skills: the modifier, and the proficiency bonus if trained | p. 76 on | p. 22 | `core/engine.gd compute` | unit | right |
| Passive scores: 10 and the check's bonus | p. 78 | p. 22, 186 | `core/engine.gd compute` | unit, srd_making | right |
| …5 more with advantage on that check, 5 less with disadvantage | p. 78, 81 | p. 186 | `core/engine.gd _passive_edge`: items, features, Poisoned, 2014's Exhaustion; Enhance Ability and Foresight on you too, and not Poisoned while immune to it (2027-01-02) | srd_making, duet02_spells | **fixed** |
| Initiative is a Dexterity check | section 9 | p. 22 | `core/engine.gd compute` | unit | right |
| Armor Class with no armor: 10 and DEX | section 7 | p. 22 | `core/engine.gd compute` | unit | right |
| Attack and damage: STR for melee, DEX for ranged, unless the weapon says | section 9 | p. 22 | `core/engine.gd compute` | unit | right |
| Spell save DC 8, spell attack: the ability and the proficiency bonus | section 10 | p. 23 | `core/engine.gd _spell_dc`, `_spell_atk` | unit | right |

## Going up a level

| Rule | 2014 | 2024 | In the app | Check | State |
|---|---|---|---|---|---|
| The XP for each level | p. 56 | p. 23 | `core/rewards.gd XP_AT`, `level_for` | srd_making | right |
| The proficiency bonus: +2 to +6 by total level | p. 56 | p. 23 | `core/util.gd prof_bonus` | srd_making | right |
| One more hit die; roll it or take the average rounded up; add CON | p. 56 | p. 23 | `core/level_up.gd max_after`, `average` | level_up, srd_making | right |
| …at least 1 hit point a level | no such least | p. 23 | `core/level_up.gd counted` | srd_making | **fixed** (a 1 with CON −2 took one away) |
| CON's modifier goes up: 1 more hit point for every level you have | p. 56 | p. 23 | `core/engine.gd compute`, `core/level_up.gd apply` | srd_making | right |
| Two scores by 1 or one by 2, never over 20 | p. 56 | class pages | `ui/level_up.gd`, `ui/make_build.gd _asi_part`, `core/maker.gd improve`, `choice_of` | level_up, srd_making, duet30_char | **fixed** (went by the score shown, the build's page too: with Gauntlets of Ogre Power's 19, a STR 16 fighter could add only 1) |
| New features, and the choices in them | p. 56 | p. 23 | `core/level_up.gd plan`, `core/maker.gd asks` | level_up, build_level | right |
| The subclass, at its class's own level | class pages | class pages | `core/level_up.gd plan`: not picked then, every later level-up offers it, with what it brought at the levels missed. Nobody has to | level_up, duet30_char | **fixed** (was asked at that one level only) |
| Made at a higher level: that level's least XP | | p. 24 | `core/maker.gd make` | srd_making | right |
| …with more coins and magic items from level 5 (a guide for the DM) |  | p. 24 | Made at any level with level 1's gear |  | **missing**: A character made at level 5+ gets level 1's gear only; offer 2024's table (500 GP + 1d10 x 25 at 5-10, 5,000 and 20,000 higher, and how many magic items) as a DM's guide. [M · sometimes] |
| After level 20: a feat for every 30,000 XP (the DM may) |  | p. 24 |  |  | **missing**: Nothing counts 30,000 XP steps above 355,000 or offers the feat. [S · rare] |
| Tiers of play | | p. 23–24 | | | at the table |

## Several classes

| Rule | 2014 | 2024 | In the app | Check | State |
|---|---|---|---|---|---|
| 13 in the main scores of the new class and every class you have | p. 56 | p. 24 | `core/multiclass.gd why_not` (own scores only: [srd-rulings.md](../srd-rulings.md)); said, not blocked | multiclass | right |
| XP and the proficiency bonus go by total level | p. 57 | p. 25 | `core/level_up.gd due` | srd_making | right |
| Hit points as for a level after 1; hit dice kept by size | p. 57 | p. 25 | `core/play.gd class_die` | multiclass, srd_making | right |
| Only some of the new class's training; no gear | p. 57 | p. 25, class pages | `core/multiclass.gd GAINS` | multiclass | right |
| Channel Divinity from two classes | one pool, no extra use: p. 57 | each class its own: class pages | `core/maker.gd _uses_here` | multiclass | right |
| Extra Attack twice is still two attacks; Thirsting Blade too | p. 57 | p. 25 | `core/fight.gd turn_kit` | invocations, turn_lock | right |
| Unarmored Defense | not gained a second time: p. 57 | one way to work out AC at a time: p. 25 | `core/multiclass.gd has_unarmored`, `core/engine.gd compute` | multiclass, srd_making | right |
| Spells known and prepared: each class as if it were alone | p. 58 | p. 25 | `core/spell_list.gd` | multiclass, srd_making | right |
| Each spell uses its own class's ability and focus | p. 58 | p. 25 (ability) | `core/engine.gd compute`, `core/materials.gd FOCUS` | materials | right |
| Cantrips grow by total level | in each spell | p. 25 | `core/engine.gd compute` | srd_making | right |
| Slots: full casters' levels and half a paladin's and ranger's | half rounded down: p. 58 | rounded up: p. 25 | `core/level_up.gd slots_for`. From a PDF, a paladin's and a ranger's levels count half; a subclass's spells beside another class: the app says to check the book | multiclass, srd_making, duet30_char | **fixed** (a PDF's paladin counted whole) |
| One casting class only: its own table | p. 57–58 | p. 25 | `core/level_up.gd slots_for`, `core/import_ddb.gd` (a 2014 paladin or ranger at 1 casts nothing yet) | multiclass, duet30_char | **fixed** (from a D&D Beyond link) |
| Pact Magic's slots are apart, and either kind casts either's spells | p. 58 | p. 26 | `core/level_up.gd slots_for`, `ui/sheet.gd` (the slot picker) | multiclass | right |

## Inspiration and advantage

| Rule | 2014 | 2024 | In the app | Check | State |
|---|---|---|---|---|---|
| Inspiration: you have it or you don't; spend it for advantage on one attack, save or check | p. 59–60 | (2024's Heroic Inspiration: section 8) | `core/play.gd set_inspiration`, `ui/sheet.gd _insp_info` | | right, no check |
| Give your Inspiration to another player; 2024: a new one, when you have one | p. 60 | p. 8 | `ui/sheet.gd _give_insp`, from Inspiration on Status; `core/table_net.gd _insp_in`: nobody has two, it goes back. Not while the phone is away from the table | table_rules | **fixed** |
| Advantage and disadvantage: two d20s at most; both cancel out | p. 76 | section 8 | `core/play.gd d20_effects` | srd_fixes, dice_hand | right |
| A reroll (a halfling's Lucky) rolls one of the two again | p. 76 | section 8 | `core/play.gd luck_dice` | srd_fixes | right |

## What came of it

- **Fixed (5):** Inspiration given to another player and 2024's coins instead of gear (2026-12-26); passive scores with advantage or disadvantage; 2024's 1 hit point a level at least; raising a
  score by the character's own number, not one an item or a Wild Shape beast shows.
- **Missing (5), on the owner's to-do list:** alignment in the creator and on the sheet; gear for a character made at level 5 or more; the 2024 trinkets; 2014's exotic languages with the
  DM's word; feats after level 20.

## What's left, the ones a table meets most often first

1. Gear and coins for a character made at level 5 or more.
2. Alignment in the creator and on the sheet.
3. The 2024 trinkets; 2014's exotic languages with the DM's word; feats after level 20.
