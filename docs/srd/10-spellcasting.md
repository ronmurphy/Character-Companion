# 10. How spellcasting works

SRD 5.1 (2014) pages 100–104; SRD 5.2.1 (2024) pages 104–107, with the glossary's Concentration, areas and Ritual
(pages 179–188). Read 2026-12-25, both years side by side. How a section is read, and what the states mean:
[srd-reading.md](../srd-reading.md). Checks are the names `tests/all.sh` takes (`unit` is `run_tests.gd`). The spells
one by one are Duet's; here they are only examples.

## Levels, slots, known and prepared

| Rule | 2014 | 2024 | In the app | Check | State |
|---|---|---|---|---|---|
| Spell levels 0–9; a cantrip is 0, at will | p. 100–101 | p. 104 | `core/play.gd cast` | unit | right |
| Only a spell known or prepared can be cast | p. 100 | p. 104 | `ui/sheet.gd _cast` "Not prepared" | | right, no check |
| How many are known or prepared | p. 100 | p. 104 | `core/play.gd prepare_limits`, `core/spell_list.gd`: counts and warns, never blocks (on purpose) | spell_add, srd_fixes | right |
| Which class changes its list when, and how many (one or any) | | p. 104 | The Book's diamonds, any time | | at the table |
| An always-prepared spell doesn't count | | p. 104 | `core/play.gd prepare_limits` | unit | right |
| A cast spends a slot of its level or higher | p. 100 | p. 104 | `core/play.gd cast_options`, `quick_level`; a higher one only when picked | unit, srd_casts | right |
| Slots and Pact Magic both of one level: the player picks | (p. 58) | (p. 26) | `core/play.gd cast` with `pact`: the one tapped, Pact or ordinary | spellcasting | **fixed** |
| Long rest: all slots back | p. 100 | p. 104 | `core/play.gd long_rest` | unit, hp_rest | right |
| A spell without a slot: a feature's, an item's uses | p. 100 | p. 104 | `core/play.gd free_cast`, `core/item_spells.gd` | srd_casts, invocations | right |
| With a higher slot the spell is of that level; more dice, darts, targets, time | p. 100 | p. 104–105 | `ui/sheet.gd _dice_at`, `darts`, `_aim_more`, `core/play.gd longer_at` | srd_casts, srd_area, srd_fixes | right |
| Armor worn without its training: no casting (2024 not for a Shield) | p. 100 | p. 104 | `ui/sheet.gd _no_casting`, `core/item_rules.gd untrained`, `core/reactions.gd` | srd_saves | right |

## Rituals

| Rule | 2014 | 2024 | In the app | Check | State |
|---|---|---|---|---|---|
| No slot, not at a higher level | p. 101 | p. 104 | `ui/sheet.gd _cast` (ritual) | unit | right |
| Who may: 2014 with the feature, 2024 anyone with it prepared; a wizard from the book | p. 101 | p. 104 | `core/play.gd can_ritual`; 2014 not a Fighter's or Rogue's spells either | srd_fixes, unit | **fixed** |
| 10 minutes longer, with concentration all the while | p. 101 | p. 104 | Said, and the spell held ends (`long_cast`); it works at the tap, any time in a fight | srd_second | **partly**: A ritual still works at one tap in the middle of a fight: say it takes 10 minutes more, or cast it over the turns. [S · sometimes · long casts] |
| It is a casting: not while Incapacitated | p. 101–102 | p. 105 | `ui/sheet.gd _cast` asks `_blocked`: not while Stunned or down, nor on someone else's turn | spellcasting | **fixed** |

## Casting time

| Rule | 2014 | 2024 | In the app | Check | State |
|---|---|---|---|---|---|
| An action (2024 the Magic action), a bonus action, a reaction | p. 101 | p. 105 | `core/table_net.gd act_block`, `turn_use` | turn_lock, srd_casts | right |
| 2014: with a bonus-action spell, only a cantrip of 1 action in the turn | p. 101 | | `core/fight.gd spell_block`; a reaction spell on your own turn is asked and counted (`core/table_net.gd spell_why`, `ui/hit_card.gd`) | srd_casts, srd_fixes, spellcasting | **fixed** |
| 2024: one spell slot a turn | | p. 105 | `core/fight.gd spell_block`, Divine Smite and a reaction spell on your own turn too | srd_casts, srd_fixes, spellcasting | **fixed** |
| A reaction when its trigger comes | p. 101 | p. 105 | `core/reactions.gd for_hit`, on the hit card | hit, srd_fixes | right |
| A minute or more: the action each turn, concentration, no slot spent if it breaks | p. 101 | p. 105 | The spell held ends (`long_cast`); else cast at one tap, no action spent, the slot at once | srd_second | **partly**: In a fight a cast of a minute or more is over at one tap: no action each turn, and the slot goes at once though it should stay if concentration breaks. [M · rare · long casts] |

## Range and components

| Rule | 2014 | 2024 | In the app | Check | State |
|---|---|---|---|---|---|
| The target within range; touch; self | p. 101 | p. 105 | `ui/target_pick.gd`, `ui/area_place.gd _far` | hp_rest, move | right |
| Once cast, its effects aren't held to its range | p. 101 | p. 105 | `ui/sheet.gd roll_later`, summoned weapons | srd_second | right |
| Verbal: not gagged or in magical silence | p. 101 | p. 105 | The letters on the spell's card only | | at the table |
| Somatic and material: a free hand; a focus is held | p. 101–102 | p. 105–106 | The letters only; hands aren't counted | | at the table |
| Material: a pouch or the class's focus for what has no cost | p. 102 | p. 105–106 | `core/materials.gd focus`, the table's rule "All" | materials | right |
| One with a cost: that very thing; used up when the spell says so | p. 102 | p. 105 | `core/materials.gd check`, `take`, the table's rule (off at first, the owner's pick) | materials | right |

## Duration and concentration

| Rule | 2014 | 2024 | In the app | Check | State |
|---|---|---|---|---|---|
| Rounds, minutes, hours, until dispelled | p. 102 | p. 106 | `core/play.gd spell_rounds`, `core/clock.gd` | srd_fixes | right |
| 2024: end your own time-span spell, no action, not Incapacitated | | p. 106 | End it on the status row | | right, no check |
| Concentration ended at will | p. 102 | p. 179 | `ui/sheet.gd _conc_info` | conc | right |
| Another concentration spell ends the first | p. 102 | p. 179 | `core/play.gd concentrate` | unit | right |
| Damage: a CON save, 10 or half; 2024 no more than 30; one for each hit | p. 102 | p. 179 | `core/play.gd concentration_dc`, `ui/sheet.gd _conc_roll` | unit, conc | right |
| Incapacitated or dead ends it | p. 102 | p. 179 | `core/play.gd set_condition`, `ui/sheet.gd _conc_ask` | unit, conc | right |
| When it ends, what it did to others ends too | p. 102 | p. 179 | `core/table_net.gd _conc_watch` | conc | right |
| The DM's DC 10 save for a wave or the like | p. 102 | | | | at the table |
| A monster's concentration: all of the above | p. 102 | p. 179 | The DM says on what, on its card; a hit rolls its CON save, and its spells' conditions end with it (`core/table_net.gd conc_put`, `core/monsters.gd conc_save`) | monster_magic | **fixed** |

## Targets and areas

| Rule | 2014 | 2024 | In the app | Check | State |
|---|---|---|---|---|---|
| A clear path: not one behind total cover | p. 102 | p. 106 | `ui/target_pick.gd walled` for a spell aimed at a foe | unit, move | right |
| The same for a heal or a spell on friends | p. 102 | p. 106 | `core/heal_to.gd targets`, `ui/heal_pick.gd`: greyed, "behind a wall"; not for a spell round a point you pick (Mass Cure Wounds) | spellcasting | **fixed** |
| An area stops where a wall is between it and its point of origin | p. 103 | p. 179 | `core/area.gd walled`, `open_to`: a wall or a shut door stops it, a window or a grate doesn't, as for cover. A player's area, a breath's list and Auto's; what's coloured on the map is what it hits | spellcasting | **fixed** |
| "Spreads around corners": Fireball, fogs and the like | (the spells) | | `core/area.gd goes_round`, from the spell's own words; 2024 hasn't got them, so they go straight | spellcasting | **fixed** |
| A point out of sight behind a wall lands on the near side | p. 102 |  | A sphere or a cube aimed past a wall starts on the caster's side of it, and the bar says so: `core/area.gd` (placed), `core/walls.gd` (near_side), called at `ui/area_place.gd` and `ui/map_still.gd` | walls_shots | **fixed** (seen 2026-12-27) |
| You may pick yourself; you can be in your own area | p. 102 | p. 106 | `ui/heal_pick.gd`, `ui/area_place.gd _inside` | srd_area | right |
| Cone: as wide as it's far; its origin left out | p. 103 | p. 179 | `core/area.gd covers` | unit | right |
| Cube: the origin on a face; left out | p. 103 | p. 179 | `core/area.gd cube_beside`, `feet_from` | unit, move | right |
| Cylinder, sphere: from the middle | p. 103 | p. 180, 188 | `core/area.gd` (a cylinder is flat) | unit | right |
| Line: its length and width | p. 103 | p. 184 | `core/area.gd line_share` | unit | right |
| Emanation: so far out from the creature, all round |  | p. 181 | Measured from the caster's middle: 5 ft leaves out the diagonals, a Large caster is 5 ft short. No SRD spell is placed so; an imported one can be |  | **partly**: Still measured from the caster's middle: 5 ft leaves out the diagonal squares; measure from the edge of their space. No free-rules spell is placed so. [S · rare] |
| The area from the spell's own words | p. 102 | p. 106 | `core/area.gd _from_text`; 2014 Shatter's hyphens and 2024 Moonbeam's first paragraph put right in the data (`tools/srd_spells.py`) | spellcasting | **fixed** |
| A creature may not know it was targeted | p. 102 | p. 106 | | | at the table |
| 2024: an invalid target seems to have made its save; the slot is spent | | p. 106 | The slot is spent; the players' History says it saved, the DM's "no effect" (`ui/combat_log.gd`) | spellcasting | **fixed** |

## Saves, attacks, combining

| Rule | 2014 | 2024 | In the app | Check | State |
|---|---|---|---|---|---|
| Save DC 8 + ability + proficiency (+ special) | p. 103 | p. 106 | `core/engine.gd _spell_dc` | unit, sneak_innate | right |
| Attack: ability + proficiency | p. 103 | p. 106 | `core/engine.gd _spell_atk` | unit | right |
| A ranged spell attack with an enemy within 5 ft: disadvantage | p. 103 | (section 9) | `ui/sheet.gd _target_fx` | | right, no check |
| Different spells add up | p. 104 | p. 106 | `core/item_play.gd` | item_play | right |
| The same spell twice: once only | p. 104 | p. 106 | `core/item_play.gd add_spell` | spellcasting | right |
| … and the more potent one counts; the other goes on when it ends | p. 104 | p. 106 | `core/item_play.gd _put`: the weaker one waits (`state.itemsWait`) and counts once the stronger is gone; two clerics' Bless too | spellcasting | **fixed** |
| 2024: know an ongoing spell, Study and DC 15 Arcana | | p. 106 | | | at the table |
| Schools: no rules of their own | p. 103–104 | p. 105 | On the spell's card; Sculpt Spells and the like read it | unit | right |

## The DM's monsters

| Rule | 2014 | 2024 | In the app | Check | State |
|---|---|---|---|---|---|
| Their spells, slots, uses a day | p. 100 | p. 104 | Uses a day are counted, a chip each on its card (`core/monsters.gd day_uses`); 2014's slots aren't, and only a teleport is played (`core/in_app.gd`) | monster_magic | **partly**: 2014's casters (12 blocks) have no count of slots by level on the card; and spells are played only as a teleport or a called save. [M · often · monster spells] |

## What's left, the ones a table meets most often first

1. **Monsters' spells**: casting them, and 2014's slots: only the stat block's words, and a teleport.
2. **A casting of a minute or more, and a ritual, in a fight**: they work at one tap, no action each turn, the slot at
   once. A picture first.
3. A point picked out of sight behind a wall (2014: it lands on the near side).
4. An Emanation (2024) is measured from the caster's middle. Only an imported spell is placed that way.
5. 2024 Heroes' Feast has "2d10 poison" as its damage in the data: to look at with the spells.
