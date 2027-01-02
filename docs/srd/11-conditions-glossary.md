# 11. Conditions and the rules glossary

SRD 5.1 (2014) pages 358–359; SRD 5.2.1 (2024) pages 176–191. Read 2026-12-25, both years side by side.
How a section is read, and what the states mean: [srd-reading.md](../srd-reading.md). Checks are the names
`tests/all.sh` takes ("unit" is `tests/run_tests.gd`). A check is named where a test touches the rule; not every line of
each was read. Rules with a section of their own (light, travel, spellcasting, magic items) are only named here.

## The conditions

| Rule | 2014 | 2024 | In the app | Check | State |
|---|---|---|---|---|---|
| A condition doesn't stack; each instance keeps its own duration | p. 358 | p. 179 | `core/fight.gd hold_two`, `hold_off`: the one that lasts longest is shown, the others wait behind it, and each effect's end (its rounds, its spell, the DM's undo of its hit) takes only its own off. A player's: `core/play.gd hold_also`, and two counted in rounds as a creature's | checks_combat, srd_area, turn_ways | **fixed** |
| Blinded: own attacks at disadvantage, attacks against at advantage | p. 358 | p. 177 | `core/play.gd d20_effects`, `core/attack_mode.gd` | unit | right |
| Blinded, Deafened: checks that need sight or hearing fail | p. 358 | p. 177, 181 | The condition's words; the roll goes through as usual | | at the table |
| Blinded, Invisible: no opportunity attack on what you can't see | p. 95 | p. 185 | `core/opp.gd able`, but by blindsight that reaches (`_senses`, 2027-01-01); not seen in the dark: `in_dark` | move, srd_1228_table, duet31_fight | **fixed** |
| Charmed: can't attack or harm the charmer | p. 358 | p. 178 | A player's attack or spell aimed at the charmer asks first, "Anyway" goes on (`ui/sheet.gd _charm_stop`); a monster's says why, and the same tap again rolls it (`ui/dm_card.gd charm_stop`), and it has no opportunity attack on them. Only when the app knows who it was (`core/reminders.gd from_whom`) | reminders, turn_ways | **fixed** |
| Charmed: the charmer has advantage on social checks | p. 358 | p. 178 | The words only | | at the table |
| Frightened: disadvantage on attacks and checks while the source is in sight | p. 358 | p. 182 | `core/play.gd`, `core/attack_mode.gd`: always on; "Not this time", or the DM's switch | unit, reminders | right |
| Frightened: can't move closer | p. 358 | p. 182 | Its own walk nearer says so on the map, the upright phone's map and the DM's card (`core/reminders.gd fear_said`); it isn't stopped | reminders, turn_ways | **fixed** |
| Grappled: speed 0 | p. 358 | p. 182 | `core/play.gd speed_zero`, `ui/map_view.gd held_by` | hp_rest, srd_damage | right |
| Grappled: disadvantage against anyone but the grappler | | p. 182 | `core/attack_mode.gd`, `core/play.gd` (a player's is always on; "Not this time") | srd_duet_1224 | right |
| Grappled: dragged along, 1 extra foot a foot (2024), half speed (2014), free for one two sizes smaller (2024 Tiny too) | p. 96 | p. 182 | `core/reminders.gd step_cost`, `drags` | reminders | right |
| Grappled ends: the grappler Incapacitated, or out of reach | p. 358 | p. 182 | `ui/hit_card.gd grapple_watch` | srd_duet_1224 | right |
| Incapacitated: no action, bonus action or reaction | p. 358 | p. 184 | `core/table_net.gd act_block`, `ui/opp_card.gd`, `core/reactions.gd`; a monster by a reminder | hp_rest | right |
| Incapacitated: concentration ends | p. 358 | p. 184 | `core/play.gd set_condition` | conc | right |
| Incapacitated: can't speak; disadvantage on initiative | | p. 184 | `core/play.gd d20_effects` ("init") | srd_fixes | right |
| Invisible: attacks by it at advantage, against it at disadvantage | p. 359 | p. 184 | `core/play.gd`, `core/attack_mode.gd` | unit | right |
| Invisible: not against one that can see it (Blindsight, Truesight) |  | p. 177, 184, 190 | `core/sight.gd sees_unseen`: Blindsight, and Truesight unless Blinded, within their range, both ways round, on a sheet (`ui/sheet.gd _target_fx`), on the DM's card (`ui/dm_card.gd adv_rules`) and for the test party. An opportunity attack on an Invisible one too, by either sense (`core/opp.gd _senses`, 2027-01-01) | fight_moves, dark_fight, duet31_fight | **fixed** |
| Invisible: advantage on initiative |  | p. 184 | A player's, and the invisible stalker's, which always is (`core/fight.gd unseen_24`). Another monster has no conditions before the fight | srd_fixes, dec30_rules | **partly**: a monster made Invisible before the fight gets no second d20: a creature has no conditions until then. [S · rare · initiative] |
| Paralyzed: Incapacitated, can't move, STR and DEX saves fail, advantage against, a hit within 5 ft is critical | p. 358–359 | p. 186 | `core/play.gd`, `core/save_edge.gd`, `core/attack_mode.gd` | srd_kinds, hit, unit | right |
| Petrified: Incapacitated, can't move, STR and DEX saves fail, advantage against | p. 359 | p. 186 | The same | srd_duet_1224 | right |
| Petrified: resistance to all damage; 2014 immune to poison, 2024 to Poisoned | p. 359 | p. 186 | `core/play.gd after_defenses`, `core/monsters.gd`: damage with no type too | srd_duet_1224, checks_combat | **fixed** |
| Poisoned: disadvantage on attacks and checks | p. 359 | p. 186 | `core/play.gd`, `core/attack_mode.gd`, `core/grapple.gd` | unit | right |
| Prone: own attacks at disadvantage; against it advantage within 5 ft, else disadvantage | p. 359 | p. 186 | `core/attack_mode.gd` | unit | right |
| Prone: crawling, or half the speed to stand; not with speed 0 | p. 359 | p. 186 | `ui/turn_ui.gd _stand_up`, `ui/map_view.gd stand_feet` | hp_rest, reminders | right |
| Restrained: speed 0, attacks, DEX saves | p. 359 | p. 187 | `core/play.gd`, `core/save_edge.gd` | srd_kinds, hp_rest | right |
| Stunned: Incapacitated, saves fail, advantage against; 2014 can't move, 2024 can | p. 359 | p. 189 | `core/play.gd speed_zero`, `ui/map_view.gd held_by` | hp_rest | right |
| Unconscious: Incapacitated, Prone (which stays), saves fail, advantage, critical within 5 ft | p. 359 | p. 191 | `core/play.gd set_condition`, `core/fight.gd set_cond` | srd_duet_1224 | right |
| Unconscious: drops what it holds | p. 359 | p. 191 | The words only | | at the table |
| A monster's conditions on its saves: against a spell, a player's attack, the DM's agent | p. 358–359 | p. 177–191 | `core/save_edge.gd` | srd_kinds | right |
| A monster's conditions on "Save or check ›" on its card | p. 358–359 | p. 177–191 | `ui/dm_card.gd _check_roll`, with `core/save_edge.gd` and `core/checks.gd monster_bad` | checks_combat | **fixed** |
| A target's conditions on a player's attack on their own turn | p. 358–359 | p. 177–191 | `ui/sheet.gd _target_fx` | hit | right |
| A target's conditions on a player's opportunity attack | p. 358–359 | p. 177–191 | `ui/sheet.gd _target_fx`, aimed by `ui/opp_card.gd` | checks_combat | **fixed** |
| Exhaustion, a player's: 2014 six levels; 2024 −2 a level on d20s, −5 ft a level | p. 358 | p. 181 | `core/play.gd d20_effects`, `core/engine.gd _exhausted` | srd_fixes | right |
| Exhaustion: a 2024 speed brought to 0 | | p. 181 | `core/fight.gd turn_kit` | checks_combat | **fixed** |
| Exhaustion 6 is death; a long rest takes a level off | p. 358 | p. 181, 185 | `core/play.gd death_state`, `long_rest` | srd_fixes | right |
| Exhaustion: the long rest needs food and drink | p. 358 | p. 181, 185 | Not said | | at the table |
| Exhaustion on a monster | p. 358 | p. 181 | The level in its Conditions (`ui/turn_ui.gd _tired_rows`), a condition named "Exhaustion 3"; `core/save_edge.gd tired`, `tires`: its attacks, saves and checks; `ui/map_view.gd slowed_ft`, `held_by`: its speed. 2014's halved hit points and death at 6: said, the DM's to do | moves | **fixed** |

## Actions

| Rule | 2014 | 2024 | In the app | Check | State |
|---|---|---|---|---|---|
| Attack, with moves between | p. 93 | p. 177 | `core/table_net.gd act_block` | turn_lock | right |
| Dash: the speed after modifiers again | p. 93 | p. 180 | `ui/turn_ui.gd move_left` | hp_rest | right |
| Disengage | p. 93 | p. 181 | `ui/map_view.gd _opp_check` | move | right |
| Dodge: attacks against you at disadvantage | p. 93 | p. 181 | `core/table_net.gd dodging`, `core/attack_mode.gd` | hp_rest | right |
| Dodge: only from an attacker you can see | p. 93 | p. 181 | `core/attack_mode.gd mode` | checks_combat | **fixed** |
| Dodge: advantage on DEX saves | p. 93 | p. 181 | `core/table_net.gd save_more` | checks_combat | **fixed** |
| Dodge ends with Incapacitated or speed 0 | p. 93 | p. 181 | `core/table_net.gd dodging` | srd_fixes | right |
| Dodge, a monster's | p. 93 | p. 181 | Dodge on its card (`ui/dm_card.gd _stance`), over at Speed 0, 2014's Exhaustion 5 too | monster_magic, moves | **fixed** |
| Help: a check; an attack within 5 ft; until your next turn | p. 93 | p. 182–183 | `core/fight.gd help_add`, `core/help_out.gd` | help, help_out | right |
| Hide: a Stealth check; 2024 DC 15, then Invisible; what ends it | p. 93 | p. 183 | `core/hide.gd`, `ui/sheet.gd hide_go`; an attack, a spoken spell or being found ends it | hide | **fixed** |
| Influence, and Friendly, Indifferent, Hostile |  | p. 182–184 | 2024's Action list: the player picks one of the five skills (`ui/sheet.gd act_check`), the DM how the creature feels and the DC, 15 or its Intelligence (`ui/check_card.gd influence`), and that asks for the roll. "Roll it now" in the history when the DM doesn't answer. The 24 hours before another try are the DM's | fight_moves, turn_ways | **fixed** |
| Magic: a casting of a minute or more holds concentration | | p. 185 | `core/play.gd long_cast` | srd_second | right |
| Ready: a trigger, then the reaction; a spell held by concentration | p. 93 | p. 186–187 | `ui/turn_ui.gd _ready_list`, `ui/sheet.gd ready_spell`, `core/table_net.gd ready_walk` ([section 9](09-combat.md)) | spellcasting, turn_ways | **fixed** |
| Search | p. 94 | p. 187 | The Action list asks which skill and rolls it (`ui/sheet.gd act_check`, `core/checks.gd ACTION_SKILLS`); what it finds is the DM's to say | fight_moves | **fixed** |
| Study | | p. 189 | In 2024's Action list; the checks are on the sheet | turn_ways | **fixed** |
| Utilize | | p. 191 | "Utilize: use an object ›" in 2024's Action list (`ui/turn_ui.gd`) | bonus_ui, turn_ways | right |
| Opportunity attacks: a reaction, as it leaves the reach; not by teleport | p. 95 | p. 185, 190 | `ui/map_view.gd _opp_check`, `ui/opp_card.gd`: with any melee weapon, one you could throw too, never thrown (`_up_close`, 2027-01-01) | move, duet31_sheet | **fixed** |
| Reaction: one until your next turn | p. 91 | p. 186 | `core/table_net.gd use_reaction` | turn_lock | right |

## Unarmed Strike, Grappling

| Rule | 2014 | 2024 | In the app | Check | State |
|---|---|---|---|---|---|
| Unarmed Strike's damage: 1 + STR, proficient | p. 95 | p. 190 | `core/engine.gd` | unit | right |
| Grapple and Shove: a contest (2014), a save against 8 + STR + PB (2024); one size larger at most | p. 95–96 | p. 190 | `core/grapple.gd`, `ui/turn_ui.gd _grapple` | grapple | right |
| A free hand; one creature a hand | p. 95 | p. 182 | A shield and a weapon, or whom you hold already, fill both: asked before the roll (`core/grapple.gd hands_full`) | eight_rules | **fixed** |
| Escape, a monster's: its action | p. 95 | p. 182 | `ui/dm_card.gd _escape_row` | grapple | right |
| Escape, a player's: their action, Athletics or Acrobatics | p. 95 | p. 182 | "Escape the grapple ›" in the Action list (`ui/turn_ui.gd _escape_list`): Athletics or Acrobatics; the DM's device settles it (`ui/hit_card.gd player_escape`, `core/grapple.gd escape_dc`): the attack's own DC, else a contest (2014) or 8 + STR + PB (2024). A holder the app doesn't know: the DM is told the number | turn_ways | **fixed** |
| Letting go: no action | p. 95 | p. 182 | `core/reminders.gd let_go` | reminders | right |

## Hazards and moving

| Rule | 2014 | 2024 | In the app | Check | State |
|---|---|---|---|---|---|
| Burning: 1d4 fire each turn until put out | | p. 178 | A line at the start of its turn with Roll, and "Put it out" (its action, Prone); the DM's chip puts it on by hand (`core/turn_harm.gd`) | turn_start | **fixed** |
| Dehydration, Malnutrition | p. 86 | p. 181, 185 |  |  | **missing**: Nothing counts food or water by the day: the DM adds the Exhaustion by hand (no day's need, no CON save, no level that can't be rested off until they eat or drink). [M · rare · survival] |
| Falling: 1d6 for 10 ft, 20d6 at most, Prone; 2024 half into water with a check | p. 86 | p. 182 | `ui/hurt_heal.gd` Fall (players; a monster's from its card, "It fell ›"), `core/table_net.gd take_hit` puts Prone; the check over water is the DM's to say | moves | **fixed** |
| Suffocation: 2024 a level of Exhaustion each turn, all back with air | p. 86 | p. 189 |  |  | **missing**: Nothing for holding breath: no 1 + CON modifier minutes, no 2014 drop to 0 HP after CON modifier rounds, no 2024 level of Exhaustion at each turn's end that comes back with air. [M · rare · survival] |
| Flying: fall when Incapacitated, Prone or with Fly Speed 0, unless hovering | p. 92 | p. 182 | As section 9: one line in the DM's turn order asks how high it was and rolls the fall (`core/turn_due.gd _falls`) | fight_moves | **fixed** |
| High Jump, Long Jump | p. 85 | p. 183–185 | Where the sheet explains the speeds: `core/play.gd jumps` | moves | **fixed** |
| Crawling costs double | p. 91 | p. 179 | `core/reminders.gd step_cost` | reminders | right |
| Special speeds rise and fall with your Speed | | p. 188 | `core/engine.gd compute`: Haste, Large Form and Longstrider raise them too | srd_fixes, checks_combat | **fixed** |
| Switching speeds mid-move | p. 91 | p. 188 | `ui/turn_ui.gd move_left` | | right, no check |
| Carrying capacity by size; 5 ft over it | p. 79 | p. 178 | `core/engine.gd carrying`, by the size now: a beast's in its shape | srd_fixes2, srd_origins, srd_1228_sheet | **fixed** |
| Teleportation: no movement spent, no opportunity attack | | p. 190 | `core/table_net.gd start_jump`, `ui/table_map.gd` | bonus | right |

## Damage, healing, resting

| Rule | 2014 | 2024 | In the app | Check | State |
|---|---|---|---|---|---|
| Bloodied: half the hit points or fewer | | p. 177 | `core/hurt.gd` | moments | right |
| Critical Hit: a 20 hits, the dice twice | p. 96 | p. 179 | `ui/sheet.gd`, `ui/dm_card.gd` | hit, dice | right |
| Concentration: another one ends it; the save, DC 10 or half (30 at most in 2024) | p. 102 | p. 179 | `core/play.gd concentrate`, `concentration_dc` | conc | right |
| Concentration, a monster's | p. 102 | p. 179 | The DM says on what; a hit rolls its CON save, and what it held ends with it (`core/table_net.gd conc_put`, [section 14](14-monsters.md)) | monster_magic | **fixed** |
| Dead: back with 1 Exhaustion less, attunement gone | | p. 180 | `core/play.gd revive` | revive | right |
| Death saves, Stable | p. 98 | p. 181, 188 | `core/play.gd death_save`; 1 hit point after 1d4 hours by the game's clock | hp_rest, srd_fixes, turn_ways | right |
| Resistance, then vulnerability, each once; immunity | p. 97 | p. 183, 187, 191 | `core/play.gd after_defenses` | srd_fixes | right |
| Knocking out: 2014 stable at 0; 2024 1 hit point, Unconscious, a short rest | p. 98 | p. 184 | `ui/hit_card.gd knocked_put` ([section 9](09-combat.md)) | turn_ways | **fixed** |
| Temporary hit points don't add up | p. 98 | p. 190 | `core/play.gd give_temp` | hp_rest | right |
| Long Rest: hit points, Hit Dice, Exhaustion, 1 hit point to start | p. 87 | p. 185 | `core/play.gd long_rest`, `rest_blocked` | hp_rest, srd_fixes | right |
| Long Rest: 16 hours before another | | p. 185 | `core/clock.gd rest_soon`, with the DM's clock | clock | right |
| Short Rest: Hit Dice one at a time, 1 hit point least from each | p. 87 | p. 187 | `core/play.gd hit_die_hp` | hp_rest | right |
| A rest interrupted | p. 87 | p. 185, 187 | None during a fight; the rest by talking | rest_fight | at the table |
| Breaking objects: AC and hit points by material and size; damage threshold | p. 203 | p. 177–178, 180 | A door's DC only (`core/checks.gd`) |  | **missing**: Objects have no AC, hit points, damage threshold or immunity to poison and psychic; a door has a DC only, so it can't be attacked. [M · sometimes · objects] |

## Other entries

| Rule | 2014 | 2024 | In the app | Check | State |
|---|---|---|---|---|---|
| Area of effect: a place with Total Cover from its point of origin isn't in it | p. 102 | p. 177 | `core/area.gd walled`, on the map and in the list of who's in it ([section 10](10-spellcasting.md)) | spellcasting | **fixed** |
| Cover, half and three-quarters: AC and DEX saves | p. 96 | p. 179 | `core/cover.gd`, `core/table_net.gd save_cover` | cover | right |
| Passive Perception: 10 + the bonus, 5 for advantage or disadvantage | p. 78 | p. 186 | `core/engine.gd _passive_edge`; a spell on you counts too: Enhance Ability, Foresight (2027-01-02) | srd_making, duet02_spells | **fixed** |
| Initiative; Surprise: 2014 no first turn, 2024 disadvantage | p. 90 | p. 184, 189 | `core/fight.gd`, `ui/turn_ui.gd` | surprise | right |
| Initiative score instead of a roll (the DM's option) |  | p. 184 |  |  | **missing**: No choice to use 10 + the initiative bonus (5 more with advantage, 5 less with disadvantage) in place of rolling, for monsters or players; the score is only printed on the stat block. [S · rare · initiative] |
| Improvised weapons: 1d4, no proficiency, 20/60 ft | p. 64–65 | p. 183 | "Improvised Weapon" can be added from Add an item: 1d4, thrown 20/60, no proficiency, both years; the damage type stays the DM's: `core/srd_items.gd`, `core/engine.gd` | gear_in_use | **fixed** (seen 2026-12-27) |
| Attunement: three at most | p. 206 | p. 177 | `core/play.gd set_attuned` | item_rules | right |
| Armor Training | p. 62 | p. 177 | `core/item_rules.gd untrained` | item_rules | right |
| Curses, Illusions, Possession, Shape-Shifting, Simultaneous Effects, Telepathy, Tremorsense | | p. 179, 183–190 | The spell's or the trait's words | | at the table |
| Plain meanings (Action, Ally, Campaign, Creature, Monster, Object, Skill, Target, Weapon and so on) | | p. 176–191 | | | at the table |

## What's left, the ones a table meets most often first

1. (Done 2026-12-25: a monster's concentration.)
2. (Done 2026-12-25 and 26: burning, falling, jumps, a monster's Dodge and Exhaustion.)
3. (Done 2026-12-27: a flying creature that falls: the DM is asked how high it was. Search, Influence, and Invisible against Blindsight and Truesight.)
4. Suffocation; Dehydration and Malnutrition: the levels of Exhaustion by hand.
