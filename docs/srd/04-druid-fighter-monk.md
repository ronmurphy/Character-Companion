# 4. Druid, Fighter, Monk

SRD 5.1 (2014) pages 19–29; SRD 5.2.1 (2024) pages 41–52. Read 2026-12-24, both years side by side.
How a section is read, and what the states mean: [srd-reading.md](../srd-reading.md). Checks are the names
`tests/all.sh` takes; `druid_fighter_monk` is this section's own. The class spell lists go with the spells (by
level); the feature tables (slots, cantrips, Wild Shape uses, ki, Martial Arts dice) are in `data/srd_classes.json`.

## All three

| Rule | 2014 | 2024 | In the app | Check | State |
|---|---|---|---|---|---|
| The class tables, levels 1–20 | p. 19, 24, 26 | p. 41, 47, 50 | `data/srd_classes.json` | maker, level_up | right |
| Hit Die, saves, armor, weapons, skills, starting gear | p. 19, 24, 26 | p. 41, 47, 49 | `data/srd_origins.json`, `core/maker.gd`. 2014's Fighter with a bow has the two handaxes | maker, duet_options | **fixed** |
| What a second class trains you in | (p. 57) | p. 41, 47, 49 | `core/multiclass.gd` | multiclass | right |
| Extra Attack (a fighter's 2 at 11, 3 at 20) | p. 25, 27 | p. 48, 51 | `core/fight.gd turn_kit` | turn_lock | right |

## Druid

| Rule | 2014 | 2024 | In the app | Check | State |
|---|---|---|---|---|---|
| Druidic; 2024: Speak with Animals always prepared | p. 19 | p. 42 | `core/maker.gd class_mods`, `data/srd_origins.json` class_spells | srd_duet_1224 | right |
| Spellcasting: prepared, WIS + level (2024: the table), ritual, focus | p. 19–20 | p. 42 | `core/spell_list.gd`, `core/materials.gd` | spell_add, materials | right |
| Primal Order: Magician or Warden | | p. 42 | `core/maker.gd ORDERS` | build_plan | right |
| Wild Shape: 2014 an action, twice a rest; 2024 a bonus action, one back on a short rest | p. 20 | p. 42 | `core/play.gd take_shape`, `core/bonus.gd`. What you wear is merged: no powers, switches or rings (`core/item_rules.gd merged`). A beast's second kind of damage (a spider's poison) is rolled with the hit; one with a save of its own (2014's) once the hit is known. What else its hit does (Prone, a grapple, Poisoned, a charge) is done on the DM's device, and 2024's Constrict, Web and Roar are rows of their own (`core/beast_hit.gd`); 2014's Web, Swallow and diseases are words. The shape keeps your class's own AC and speed (`core/engine.gd SHAPE_KEEPS`: Unarmored Defense, Draconic Resilience, Unarmored and Fast Movement, Roving) | srd_druid, hp_rest, duet_options, srd_1228_sheet, beast_hits, duet30_cast | **fixed** |
| Which beasts: CR 1/4, 1/2, 1; swimming and flying | p. 20 | p. 42 | `core/play.gd wild_limits` | srd_druid | right |
| 2024's four, six, eight known forms |  | p. 42 | `core/play.gd forms_known`, `forms`; picked on the Wild Shape card (`ui/wild_shape.gd`), and then only those show. The one a long rest lets you change is said, not counted | skill_tools | **fixed** |
| In the shape: its numbers, your mind, the higher skill and save, its senses, no spells | p. 20–21 | p. 43 | `core/engine.gd`, `core/effects.gd no_casting` | srd_druid | right |
| Hit points: 2014 the beast's, the rest carries over; 2024 temporary, your level | p. 20 | p. 43 | `core/play.gd wild_temp`, `leave_shape` | srd_druid, hp_rest | right |
| 2014: Preserve Life heals to half of the beast's hit points while in its shape | p. 20 (17) | | `core/channel.gd hurt_of` | druid_fighter_monk | **fixed** |
| What ends it: 0 HP or unconscious (2014), Incapacitated (2024) | p. 20 | p. 42 | `core/play.gd _shape_ends` | srd_druid | right |
| Wild Companion: Find Familiar for a slot or a Wild Shape | | p. 43 | `ui/sheet.gd companion`, from the turn's Action list; the familiar itself is the table's | class_leftovers | **fixed** |
| Wild Resurgence: a slot for a Wild Shape; a Wild Shape for a level 1 slot | | p. 43 | `core/slots_back.gd wild_use`, `wild_slot`; under Wild Shape on the sheet, and its row in the bonus actions | slots_back | **fixed** |
| Elemental Fury, asked at 7 | | p. 43 | `core/maker.gd FURY` | druid_fighter_monk | **fixed** |
| Primal Strike: 1d8 once a turn, a weapon's hit or a beast's, its type asked; 2d8 at 15 | | p. 43 | `core/class_play.gd primal_strike`, `ui/sheet.gd _turn_rider` | druid_fighter_monk | **fixed** |
| Potent Spellcasting: WIS on a druid cantrip; 300 ft farther at 15 | | p. 43 | `core/class_play.gd potent`, `far` | druid_fighter_monk | **fixed** |
| Beast Spells at 18 | p. 21 | p. 43 | `core/effects.gd _beast_spell` | srd_fixes | right |
| Archdruid: 2014 endless Wild Shape, no V, S or cheap M | p. 21 | | `core/play.gd wild_left`, `core/materials.gd`; no words in a Silence or while hidden, `core/hide.gd voiced` | srd_druid, materials, duet02_maker | **fixed** |
| Archdruid: one Wild Shape back at initiative with none left | | p. 43 | `core/play.gd at_initiative` | druid_fighter_monk | **fixed** |
| Archdruid, Nature Magician: Wild Shapes into a slot | | p. 43 | `core/slots_back.gd mage`, in the same window | slots_back | **fixed** |
| Timeless Body, Longevity | p. 21 | p. 43 | | | at the table |
| Land, a bonus cantrip | p. 21 | | `core/spell_list.gd` | spell_add | right |
| Land, Natural Recovery: slots back on a short rest, half your level | p. 21 | p. 46 | `core/slots_back.gd recovery`: asked as a short rest ends, or from its counter. The circle spell cast free once a long rest: `Free` in the opened spell, and asked when its slots are out (`core/play.gd circle_free`) | slots_back, duet_options | **fixed** |
| Land, the circle's spells | p. 21–22 | p. 46 | `core/maker.gd LANDS`: 2014's picked at level 3, 2024's asked after each long rest, Nature's Ward's damage with it. For one made in the app; D&D Beyond sends its own | spell_add, class_leftovers | **fixed** |
| Land's Aid: 2d6 to those you choose in 10 ft, 2d6 back to one | | p. 46 | `ui/sheet.gd lands_aid`, from the turn's Action list, placed as an area spell is | class_leftovers | **fixed** |
| Land's Stride: no extra cost, advantage against magic plants | p. 22 | | The advantage is a reminder on the save card (`core/engine.gd`); rough ground costs them nothing more (`core/footing.gd eased`: the app can't tell a spell's from other) | class_leftovers, rough_ground | **fixed** |
| Nature's Ward: 2014 poison and disease; 2024 Poisoned, and the land's damage | p. 22 | p. 46 | `core/maker.gd class_mods` | srd_duet_1224 | right; 2014's "not charmed or frightened by elementals or fey" is words |
| Nature's Sanctuary | p. 22 | p. 46 | The words only | | at the table |

## Fighter

| Rule | 2014 | 2024 | In the app | Check | State |
|---|---|---|---|---|---|
| Fighting styles (2024: feats) | p. 24 | p. 47 | `core/engine.gd`, `core/play.gd gwf_die` | srd_fixes, srd_duet_1223 | right |
| The Fighter's style given up for another at a Fighter level (2024; not a Champion's second, nor one taken as a feat) | | p. 47 | `core/swap_option.gd`, `ui/level_up.gd _swap_part` | swap_option | **fixed** |
| Second Wind: 1d10 + level; 2024 two to four uses, one back on a short rest | p. 24 | p. 48 | `core/bonus.gd`, `core/play.gd short_rest` | bonus | right |
| Weapon Mastery: 3 kinds, to 6; Tactical Master | | p. 47–48 | `core/mastery.gd` | mastery | right |
| Action Surge: one more action, twice at 17 | p. 25 | p. 48 | `core/table_net.gd attack_acts` | turn_lock | right |
| Action Surge, 2024: "except the Magic action" | | p. 48 | `core/table_net.gd _magic_twice` | druid_fighter_monk | **fixed** |
| Tactical Mind: a Second Wind's d10 on a failed check | | p. 48 | `core/again.gd`: "Did it fail?" on the roll's card | again | **fixed** |
| Tactical Shift: half your Speed with Second Wind, no opportunity attacks | | p. 48 | `ui/turn_ui.gd _bonus_do`, `ui/sheet.gd _free_feet` | class_leftovers | **fixed** |
| Indomitable: a failed save again (2024: + your level) | p. 25 | p. 48 | `core/again.gd`: on the failed save's card, death saves too; once a save | again | **fixed** |
| Studied Attacks: advantage after a miss | | p. 48 | `ui/sheet.gd _studies`, once the DM's device says it missed | class_leftovers | **fixed** |
| Champion, critical on 19, on 18 at 15 | p. 25 | p. 49 | `core/play.gd` | srd_fixes | right; 2014's Unarmed Strike waits for the owner |
| Champion, Remarkable Athlete: 2014 half your bonus; 2024 advantage | p. 25 | p. 49 | `core/engine.gd _half_prof`, `core/maker.gd class_mods` | srd_fixes | right |
| Champion, 2024: half your Speed after a critical hit | | p. 49 | `ui/sheet.gd _walk_watch`, once the DM's device says it hit. After an opportunity attack too, till the turn moves on (`core/table_net.gd off_walk`) | class_leftovers, duet_options | **fixed** |
| Champion, a second style | p. 25 | p. 49 | `core/maker.gd asks` | build_plan | right |
| Champion, Heroic Warrior: Heroic Inspiration as your turn starts | | p. 49 | `core/class_play.gd turn_start` | druid_fighter_monk | **fixed** |
| Champion, Survivor: 5 + CON hit points as your turn starts, at half or less | p. 25 | p. 49 | `core/class_play.gd turn_start` | druid_fighter_monk | **fixed** |
| Champion, Defy Death: advantage on death saves, 18–20 is a 20 | | p. 49 | `core/play.gd defies_death` | druid_fighter_monk | **fixed** |

## Monk

| Rule | 2014 | 2024 | In the app | Check | State |
|---|---|---|---|---|---|
| Unarmored Defense, Unarmored Movement | p. 26–27 | p. 50–51 | `core/engine.gd` | maker | right |
| Martial Arts: the die, Dexterity, a strike as a bonus action | p. 26–27 | p. 50 | `core/engine.gd arts_block`, `core/bonus.gd`. The off hand's Light weapon rolls the die too | srd_fixes, duet_options | **fixed** |
| Dexterous Attacks: a Grapple's or Shove's save DC by Dexterity | | p. 50 | `core/grapple.gd strength`: the better of the two, while Martial Arts is on | grapple | **fixed** |
| Ki and Focus Points; Flurry of Blows, Patient Defense, Step of the Wind | p. 27 | p. 50–51 | `core/bonus.gd _focus` | bonus, srd_fixes | right |
| Heightened Focus | | p. 51–52 | `core/bonus.gd` | srd_fixes | right |
| Uncanny Metabolism: all points back at initiative, and hit points | | p. 51 | `ui/sheet.gd metabolize`: offered in the fight's first round, points back, the die + level healed | class_leftovers | **fixed** |
| Deflect Missiles / Attacks: 1d10 + DEX + level off; Deflect Energy | p. 27 | p. 51–52 | `core/reactions.gd` | srd_fixes | right |
| …throwing it back for a point, once nothing gets through | p. 27 | p. 51 | `core/after_hit.gd throw_back`, on the hit's own card. 2014: a ranged attack, 20/60 ft; 2024: a DEX save, 5 ft for a melee attack, 60 ft for a ranged one | after_hit | **fixed** |
| Slow Fall: 5 × monk level off a fall's damage | p. 27 | p. 51 | `core/reactions.gd KNOWN`, on the card of a fall that hurt; nothing left of it: not Prone either | table_rules | **fixed** |
| Stunning Strike: a CON save or Stunned (2024: once a turn; a save made: half its Speed, advantage on the next attack) | p. 28 | p. 51 | `core/after_hit.gd`: asked once it hits, saved on the DM's device | after_hit | **fixed** |
| Ki-Empowered / Empowered Strikes: magical (2014), Force if you like (2024) | p. 28 | p. 51 | Magical in both years; 2024: force, or its own type by a tap on the attack's line (`core/engine.gd` fist) | small_rules | **fixed** |
| Evasion | p. 28 | p. 51 | `core/play.gd evasion` | srd_fixes | right |
| Stillness of Mind; Self-Restoration | p. 28 | p. 52 | A tap on the condition takes it off | | at the table |
| Acrobatic Movement: up walls, over water | p. 27 | p. 51 | | | at the table |
| Purity of Body | p. 28 | | `core/maker.gd class_mods` | srd_duet_1224 | right |
| Diamond Soul, Disciplined Survivor: every save | p. 28 | p. 52 | `core/engine.gd`; a point for a failed one again: `core/again.gd` | srd_fixes, again | **fixed** |
| Empty Body; Superior Defense: resistance to all but Force for a minute | p. 28 | p. 52 | `core/effects.gd` toggles, with their points, minute and Invisible; Empty Body's Astral Projection is the table's | class_leftovers | **fixed** |
| Perfect Self (2014, 20), Perfect Focus (2024, 15): 4 points at initiative | p. 28 | p. 52 | `core/play.gd at_initiative` | druid_fighter_monk | **fixed** |
| Body and Mind: DEX and WIS +4, to 25 | | p. 52 | `core/maker.gd class_mods` | srd_review2 | right |
| Tongue of the Sun and Moon, Timeless Body | p. 28 | | | | at the table |
| Open Hand Technique: prone, pushed 15 ft, or no reactions (2024: no opportunity attacks) | p. 28 | p. 52 | `core/after_hit.gd`: on the same card, for a Flurry of Blows hit | after_hit | **fixed** |
| Wholeness of Body: 3 × level (2024: the die + WIS) | p. 28 | p. 52 | `core/bonus.gd`, its counter `core/maker.gd sub_uses` | druid_fighter_monk | **fixed** |
| Tranquility | p. 29 | | | | at the table |
| Fleet Step: Step of the Wind after another bonus action | | p. 52 | `core/class_play.gd fleet`; both undone together | class_leftovers | **fixed** |
| Quivering Palm | p. 29 | p. 52 | The words only |  | **missing**: Words only: 3 ki (2024: 4 focus) on an unarmed hit, the vibrations kept for days, then the action to end them with a CON save and its damage. [M · rare] |
