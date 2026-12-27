# 12. The DM's part: travel, traps, poisons, diseases, madness, objects, environment, encounters

SRD 5.1 (2014) pages 195–205; SRD 5.2.1 (2024) pages 192–203. Read 2026-12-25, both years side by side.
How a section is read, and what the states mean: [srd-reading.md](../srd-reading.md). Checks are the names
`tests/all.sh` takes; this section's own is dm_part. Pace, food, falling, light and suffocating as players meet
them are in [section 8](08-checks-exploring-resting.md); the glossary's object entries in [section 11](11-conditions-glossary.md).

What the app has for this chapter: the DM's two cards, **Call a save** (`ui/save_call.gd`) and **Hurt / heal**
(`ui/hurt_heal.gd`), the assistant's `save` and `damage` steps (`core/dm_do.gd`), both years' poisons as items, and doors with
a DC. It has no list of traps, diseases, madness, weather or encounter budgets. SRD 5.1 has no travel, environment or
encounter-building pages in this chapter, so those are 2024's only.

## Travel (2024 p. 192)

| Rule | 2014 | 2024 | In the app | Check | State |
|---|---|---|---|---|---|
| Pace itself: Fast, Normal, Slow |  | p. 192 | Section 8's row |  | **missing**: No Fast, Normal or Slow pace: nothing gives miles by hour and day or what each does (Perception, Survival, Stealth); the DM moves the clock by hand. [M · sometimes · travel] |
| Travel Terrain: 11 terrains' fastest pace, encounter distance, foraging, navigation and search DCs |  | p. 192 | Nothing |  | **missing**: The Travel Terrain table is nowhere: fastest pace, encounter distance, foraging, navigation and search DCs for the 11 terrains. [M · rare · travel] |
| Good road: one pace faster; a member at half Speed: Slow | | p. 192 | Nothing | | at the table |
| Past 8 hours: a CON save at each hour's end, DC 10 + 1 an hour past 8, or 1 Exhaustion | | p. 192 | Call a save, CON; the level by the player's own tap | | at the table |
| Special movement: miles an hour = Speed ÷ 10; Fast × 1⅓, Slow × ⅔ | | p. 192 | Nothing | | at the table |
| Vehicles: their own speed, no pace | | p. 192 | | | at the table |

## Making a background (2024 p. 192–193)

| Rule | 2014 | 2024 | In the app | Check | State |
|---|---|---|---|---|---|
| Three abilities, an Origin feat, two skills, one tool | | p. 192–193 | `ui/my_book.gd`: 3, 2, the Origin feats as chips | | right, no check |
| 50 GP of equipment, no Martial weapons or armor | | p. 193 | Items and gold typed; nothing adds them up | | at the table |

## Curses (2024 p. 193)

| Rule | 2014 | 2024 | In the app | Check | State |
|---|---|---|---|---|---|
| Bestow Curse as the measure; ended by Remove Curse | | p. 193 | `core/srd_spells.gd` its lengths by slot; RESTORES "a curse" is said and written down | srd_duet_1223 | right |
| Cursed creatures, narrative curses | | p. 193 | | | at the table |
| Cursed magic items | | p. 193 | Section 13 | | (section 13) |
| Demonic Possession: DC 15 CHA; a 1 on a D20 Test gives it control; a save after each Long Rest | | p. 193 | Nothing; Call a save, CHA | | at the table |

## Traps

| Rule | 2014 | 2024 | In the app | Check | State |
|---|---|---|---|---|---|
| A save, damage on a fail, half on a success, a condition too | p. 196–198 | p. 199–201 | `ui/save_call.gd` to `core/table_net.gd take_hit`: DC 1–30, dice rolled once for all, resistance, Evasion | save_call, save_call_unit | right |
| …two kinds of damage (a pit's fall and its spikes; the needle's 1 piercing and 2d10 poison) | p. 197–198 | p. 201 | `ui/save_call.gd parse_dmg` reads "1d6 bludgeoning plus 2d8 piercing" (and "and", "+", a comma); each kind meets its own resistance on the player's device. Hurt too | dm_part | **fixed** |
| …damage with no save at all (the pit's fall) | p. 197 | p. 200 | `ui/hurt_heal.gd` | | right, no check |
| …a misspelled kind of damage |  |  | Refused in both cards | dm_part | **fixed** |
| …the conditions a trap gives: Prone, Restrained, Poisoned | p. 196–198 | p. 199–201 | Any number at once (2014's net: call it again for its Prone) | dm_part, save_call | **fixed** |
| …a condition for a minute or an hour | p. 196–198 | p. 199–201 | A chip in Call a save; it ends by itself (`core/item_play.gd cond_for`) | gear_in_use | **fixed** |
| A monster caught in it | p. 195 | p. 199 | Its card's save, `core/save_edge.gd`; the assistant's `save` takes both | srd_saves, dm_do | right |
| A trap's attack roll (darts + 8; setback + 3 to + 5, dangerous + 6 to + 8, deadly + 9 to + 12) | p. 196–198 | | Hurt's "Rolls to hit" (`ui/hurt_heal.gd _attack`): a d20 for each against their AC, the bonus the DM's; a 20 doubles the dice | gear_in_use | **fixed** |
| Save DCs and damage by level: 10–11, 12–15, 16–20; 1d10 to 24d10 | p. 196 | (each trap's own table) | Nothing; the card says "10 easy · 15 medium · 20 hard" (section 8's checks) |  | **missing**: Call a save and Hurt offer no trap severity (setback, dangerous, deadly) that fills in the DC and the damage dice for the party's level (2014). [S · sometimes · traps] |
| The example traps, with their higher levels: 2014 Collapsing Roof, Falling Net, Fire-Breathing Statue, 4 pits, Poison Darts, Poison Needle, Rolling Sphere, Sphere of Annihilation; 2024 Collapsing Roof, Falling Net, Fire-Casting Statue, Hidden Pit, Poisoned Darts, Poisoned Needle, Rolling Stone, Spiked Pit | p. 196–198 | p. 199–201 | None as a list; the DM types each |  | **missing**: No list of each year's example traps to pick that fills in the save, DC, damage, condition or attack roll, and the 2024 higher-level numbers. [M · sometimes · traps] |
| Finding it: Perception or Investigation, or the passive score | p. 195 | p. 199–201 | The players' passive is on the DM's card of each; a check can't be called (section 8) | | at the table |
| Disarming: thieves' tools (2014); Sleight of Hand (2024's needle) | p. 195–198 | p. 201 | Tools roll at a lock only (`core/checks.gd`, section 8) | move | **partly**: The DM can call a DEX (Sleight of Hand) check, but not one with thieves' tools: the tools' proficiency (and 2024's advantage for both) counts only at a lock, not to disarm a trap. [S · sometimes · traps] |
| Dispel Magic on a magic trap, Arcana | p. 195 | p. 200 | | | at the table |
| A trap with a turn (complex traps; the rolling sphere: initiative + 8) | p. 196, 198 | p. 201 | A token of the DM's own monsters (`core/monsters.gd mine_in`), written by hand; none ready | | at the table |
| A trap's place on the map | | | The DM's own note there (`ui/map_notes.gd`); it doesn't go off when stepped on | map_notes | at the table |
| A set trap of a player's: the Hunting Trap | (p. 67) | (p. 97) | `core/gear_use.gd` (section 7) | bonus_ui | right |
| 2024 Set the Trap: a net trap, 10 minutes, DC 13 Sleight of Hand | | p. 199 | Nothing | | at the table |

## Poisons

| Rule | 2014 | 2024 | In the app | Check | State |
|---|---|---|---|---|---|
| The 14 poisons: price, kind, DC, dice | p. 204–205 | | `core/srd_items.gd POISONS`: every price, kind and word compared by a script, all 14 the same | unit (Malice) | right |
| The 14 poisons of 2024 |  | p. 197–198 | `core/srd_items.gd POISONS_2024`, with how its kind is taken | dm_part | **fixed** |
| …what 2024 changed: Purple Worm DC 21, 35 (10d6), was DC 19, 42 (12d6); Wyvern DC 14, was 15; Torpor halves Speed, was Incapacitated; Spider's Sting for Drow Poison | p. 204–205 | p. 197–198 | Its own table | dm_part | **fixed** |
| Four kinds: contact, ingested, inhaled (a 5-ft cube), injury | p. 204 | p. 197 | In each item's words, 2014 | | right, no check |
| Injury poison on a weapon or ammunition, until a wound | p. 204 | p. 197 | On the weapon, or one piece of ammunition, till a hit that does damage; its save on the DM's card (`core/gear_use.gd poison_of`, `ui/sheet.gd _coat`) | gear_in_use | **fixed** |
| …2024: a Bonus Action |  | p. 197 | `core/gear_use.gd turn_of`: every injury poison | dm_part | **fixed** |
| Poisoned, with Unconscious, Paralyzed or Blinded for as long | p. 204 | p. 197–198 | Both in one call | dm_part | **fixed** |
| …for 1 hour, 8, 24; until damage or a shake | p. 204 | p. 197–198 | A condition from a call has no end: off by hand |  | **partly**: 1 minute and 1 hour end by themselves; still no 8 or 24 hours, and "Damage ends it" shows only for a spell, not for a poison typed in (Essence of Ether, Torpor). [S · rare · call lengths] |
| A save again at the end of each turn (Crawler Mucus), or the start (Burnt Othur Fumes) | p. 204 | p. 197 | Another call by the DM | | at the table |
| Pale Tincture's damage can't be healed; Midnight Tears waits | p. 204–205 | p. 197–198 | | | at the table |
| Harvesting: 1d6 minutes, DC 20 Nature with a Poisoner's Kit; 5 short, you're poisoned | (three name their creature) | p. 197 | Nothing | | at the table |
| Advantage against poison (a dwarf) on such a save | (p. 3) | (p. 84) | Picked by itself on the save card (`core/play.gd poison_adv`) | gear_in_use | **fixed** |

## Diseases (2014), magical contagions (2024)

| Rule | 2014 | 2024 | In the app | Check | State |
|---|---|---|---|---|---|
| Cackle Fever, Sewer Plague, Sight Rot | p. 199–200 | p. 194 | Nothing: the app keeps no diseases (`core/lay_hands.gd:22`) |  | **missing**: No disease is kept on a character: no Cackle Fever, Sewer Plague or Sight Rot, with their start, their save after each long rest, and their cure. [L · rare · diseases] |
| Cured by Lesser Restoration, Heal; Lay on Hands (2014) | p. 199–200 | p. 194 (Sight Rot) | 2014 "cures a disease" in words; 2024 both spells end Blinded, which is all Sight Rot does | lay_hands, srd_second | right |
| Cackle Fever: its Exhaustion stays until cured | p. 199 | p. 194 | A long rest always takes a level off (`core/play.gd long_rest`); put back by hand | | at the table |
| Sewer Plague: Hit Dice heal half; a long rest no hit points; 2024 no level off either | p. 199 | p. 194 | The rest gives all of them; put back by hand | | at the table |
| Sight Rot 2014: − 1 a day on attacks and checks by sight, to − 5, then blind | p. 199–200 | | | | at the table |
| 3 days' rest: DC 15 CON for advantage | | p. 194 | | | at the table |

## Madness (2014), fear and mental stress (2024)

| Rule | 2014 | 2024 | In the app | Check | State |
|---|---|---|---|---|---|
| Short-term (1d10 minutes), long-term (1d10 × 10 hours), indefinite: the d100 tables | p. 201–202 |  | Nothing |  | **missing**: The 2014 short-term, long-term and indefinite madness tables aren't in the app, so there's no d100 roll and no length. [M · rare · fear and madness] |
| Fear: a WIS save, DC 10, 15 or 20, or Frightened | | p. 196 | Call a save, WIS, Frightened | save_call | right |
| …a save again each turn; the optional extras | | p. 196 | Another call by the DM | | at the table |
| Mental stress: DC 10, 15, 20 for 1d6, 3d6, 9d6 Psychic | | p. 196 | Call a save, "3d6 psychic"; the examples aren't listed | save_call | right |
| Prolonged: Frightened, Incapacitated or Stunned for 1d10 minutes |  | p. 196 | Incapacitated is in the call's list; no end of its own |  | **partly**: All three conditions can be called and end after a minute or an hour; there's no 1d10 minutes, rolled as it's sent (the monsters' powers have it: core/monster_saves.gd:463). [S · rare · call lengths] |
| Lesser Restoration ends short and long ones, Greater the indefinite; Calm Emotions holds them off | p. 202 | p. 196 | Nothing said (`core/srd_spells.gd RESTORES`) | | at the table |

## Objects (2014 p. 203; 2024's are in the glossary)

| Rule | 2014 | 2024 | In the app | Check | State |
|---|---|---|---|---|---|
| AC by material: 11, 13, 15, 17, 19, 21, 23 | p. 203 | (p. 177–178) | Nothing: a door has a DC, no AC or hit points (`core/checks.gd dc`) |  | **missing**: No AC by material (cloth 11 to adamantine 23) for a door or an object. [M · sometimes · objects] |
| Hit points by size: fragile 2, 3, 4, 5; resilient 5, 10, 18, 27 | p. 203 | (p. 177–178) | Nothing |  | **missing**: No hit points by size, fragile or resilient, for a door or an object. [M · sometimes · objects] |
| Immune to poison and psychic; damage threshold; Huge ones in parts | p. 203 | (p. 177–178) | | | at the table |

## Environment (2024 p. 195)

| Rule | 2014 | 2024 | In the app | Check | State |
|---|---|---|---|---|---|
| Extreme cold: DC 10 CON each hour, or 1 Exhaustion |  | p. 195 | "On a fail" has Exhaustion, a level more; the DM's Undo takes it back | dm_part | **fixed** |
| Extreme heat: DC 5 + 1 an hour; disadvantage in Medium or Heavy armor |  | p. 195 | The same; the armor is the DM's word | dm_part | **fixed** |
| Frigid water: CON score in minutes, then DC 10 a minute; deep water: DC 10 an hour |  | p. 195 | The same | dm_part | **fixed** |
| Resistance or Immunity to Cold (or Fire): the save made by itself | | p. 195 | Nothing says it: a player with it is asked to roll | | at the table |
| Heavy rain or snow: Lightly Obscured, disadvantage on Perception; flames out |  | p. 195 | Nothing: no weather on the map |  | **missing**: No weather on a map: heavy rain or snow doesn't make it Lightly Obscured, give disadvantage on Perception or put out open flames. [M · rare · weather] |
| Strong wind: disadvantage on ranged weapon attacks; flames out; flyers land |  | p. 195 | Nothing; the player picks Disadvantage |  | **missing**: No strong wind to switch on: no disadvantage on ranged weapon attacks, flames stay lit, flyers aren't told to land. [M · rare · weather] |
| High altitude: an hour counts as two | | p. 195 | | | at the table |
| Slippery ice: DC 10 DEX or Prone; Difficult Terrain | | p. 195 | Call a save, Prone; the terrain is section 8's | save_call | right |
| Thin ice: 3d10 × 10 pounds | | p. 195 | | | at the table |

## Combat encounters (2024 p. 202–203)

| Rule | 2014 | 2024 | In the app | Check | State |
|---|---|---|---|---|---|
| XP Budget per Character: levels 1–20, Low, Moderate, High |  | p. 202 | Nothing: `ui/enc_place.gd` counts heads ("7 in it"), no XP, CR or difficulty |  | **missing**: An encounter counts heads only ("7 in it"): no XP total and no Low, Moderate or High against the party's 2024 budget. [M · often · encounter budget] |
| The creatures' XP that the budget spends | | p. 202–203 | `data/srd_monsters_2024.json`: one XP for each CR; the 10 creatures in the three examples match | | right, no check |
| Warnings: over two creatures a character; a CR above the party's level; many CR 0; over three stat blocks |  | p. 203 | Nothing |  | **missing**: No warning when an encounter has over two creatures a character, one above the party's level, many of CR 0, or over three kinds of stat block. [S · sometimes · encounter budget] |
| Elevation, defensive places, mixed groups, reasons to move | | p. 202 | | | at the table |

SRD 5.1 has no encounter budget, so a 2014 table gets none from the free rules.

## What's left, the ones a table meets most often first

1. **An encounter's XP and difficulty** (2024). Pictures first.
2. **The example traps ready to pick** in Call a save, each year's own. Pictures first.
3. Object AC and hit points; wind and rain; travel terrain.
4. Contagions and madness: the least met.
