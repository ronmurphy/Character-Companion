# 8. Checks, saves, exploring, resting, between adventures

SRD 5.1 (2014) pages 76–89; SRD 5.2.1 (2024) pages 5–12, and the glossary's entries those pages send you to (p. 176–191).
Read 2026-12-25, both years side by side. How a section is read, and what the states mean: [srd-reading.md](../srd-reading.md).
Checks are the names `tests/all.sh` takes. Combat's own rules are section 9; the glossary itself is section 11.
`checks_combat` is this section's own, with sections 9 and 11.

## Rolls

| Rule | 2014 | 2024 | In the app | Check | State |
|---|---|---|---|---|---|
| Ability modifiers, scores 1 to 30 | p. 76 | p. 6 | `core/util.gd mod_of` (all 30 run) | unit | right |
| Proficiency bonus by level | p. 77 | p. 8 | `core/util.gd prof_bonus` (1 to 20 run) | unit | right |
| The bonus once only, doubled or halved once | p. 77 | p. 8 | `core/engine.gd compute`: the skill's 0, half, 1 or 2 | unit, srd_fixes | right |
| Advantage, disadvantage: two d20s, never more; both cancel | p. 76 | p. 7–8 | `core/play.gd roll_d20`, `d20_effects` | dice, unit | right |
| …used once, then gone (the one-roll advantage; 2014's Inspiration goes through it) | p. 76 | | `core/play.gd d20_used`: a save the DM calls uses it up too (`core/table_net.gd take_hit`) | checks_combat | **fixed** |
| A reroll with two dice: only one of them, your choice | p. 76 | p. 8 | Halfling's Luck (`luck_dice`); Heroic Inspiration, Indomitable, a monk's point and Seeking Spell reroll the lower of the two (`ui/again.gd one_again`) | dice, unit, checks_combat, again | **fixed** |
| Heroic Inspiration: reroll any die just rolled, the new one stands |  | p. 8 | `ui/sheet.gd _heroic_reroll`: the sheet's last d20; Bless's d4 and a bard's die stay in the total, and it's in History. Not a save the DM calls, nor a die that isn't a d20 | paladin_ranger_rogue (Reliable Talent only), checks_combat | **partly**: Can't reroll a save the DM calls (ui/save_ask.gd never offers it) nor a die that isn't a d20, as a damage die. [M · often] |
| …one at a time; a second may go to someone without |  | p. 8 | "Got another? Give it..." hands the new one to a player, yours stays, and it's sent back when they have one already: `ui/sheet.gd` (_insp_info), `ui/sheet.gd` (_give_insp), `core/table_net.gd` (_insp_in) | table_rules | **fixed** (seen 2026-12-27) |
| Checks and saves: d20, the modifier, proficiency, against a DC | p. 77, 83 | p. 6–7 | `ui/sheet.gd _roll_check`, `core/table_net.gd take_hit` | save_call_unit, unit | right |
| A tie with the DC succeeds | p. 77 | p. 6 | `total >= dc`, everywhere | move, save_call_unit | right |
| Typical DCs, 5 to 30 | p. 77 | p. 6 | The save call's words: 10, 15, 20; its steps go 1 to 30 | | right, no check |
| Choosing to fail a save | | p. 7 | "Fail it by choice" on a 2024 character's save card (`ui/save_ask.gd`) | turn_ways | **fixed** |
| The skills and their abilities | p. 78 | p. 9 | `core/engine.gd SKILLS` | unit | right |
| A skill with another ability (Strength (Intimidation)) | p. 78 | (p. 9: "most often") | By hand |  | **missing**: A roll of a skill with another ability picked for that check: its modifier and the skill's proficiency. [S · sometimes · tools] |
| A tool's proficiency on a check | p. 78 | p. 9 | At a lock, yes; elsewhere the Skills tab's words, "+3 to the check", with nothing to tap | move | **partly**: Only at a lock; the Skills tab's Tools line has nothing to tap: a tool, then an ability, rolls with the proficiency. [S · sometimes · tools] |
| Skill and tool both: advantage | (not a rule) | p. 9 | `core/checks.gd player_bonus`, 2024 only | move (2024), checks_combat | **fixed** |
| Loud armor, items: a skill's own disadvantage and advantage | p. 76 | p. 7 | The sheet, doors and the assistant's roll (`core/agent_tools.gd check`) | unit | **fixed** |
| A monster's check: its conditions | p. 76 | p. 7 | `core/checks.gd monster_bad`: from its card and at a door | checks_combat | **fixed** |
| Real dice at a door: disadvantage said | p. 76 | p. 7 | `core/checks.gd player_mode` | checks_combat | **fixed** |
| Contests: the higher total; a tie changes nothing | p. 77 | (gone) | `core/grapple.gd player_wins`; others at the table | grapple | right |
| Passive checks: 10 and the bonus, 5 more or less | p. 78–79, 81 | p. 186 | `core/engine.gd _passive_edge` | srd_making | right |
| Working together: advantage; only what you could try alone (a lock: thieves' tools) | p. 79 | | `core/help_out.gd`, `ui/help_out.gd` | help, help_out | right |
| Help on a check: a skill or tool you're proficient in | | p. 10, 183 | The same | help, help_out | right |
| The DM asks for a check: a skill or an ability, its DC shown or hidden | p. 77–79 | p. 6–9 | "Call a save", Check (`ui/save_call.gd`); `core/check_call.gd`, `ui/check_ask.gd`, `ui/check_card.gd` | check_call, check_call_unit | **fixed** |
| Group checks: half of them succeed | p. 79 | | The same, "Together: half of them" (both years; 2024's free rules have no such rule) | check_call, check_call_unit | **fixed** |
| Constitution changed: hit points as if always so | p. 81 | | `core/engine.gd compute` | srd_making | right |

## Carrying (2014 p. 79–80; 2024 p. 12, 178)

| Rule | 2014 | 2024 | In the app | Check | State |
|---|---|---|---|---|---|
| 15 × Strength, by size; twice that to push, drag, lift | p. 79–80 | p. 178 | `core/engine.gd carrying`, by the size now: a beast's in its shape | unit, srd_1228_sheet | **fixed** |
| Over it: 5 ft | p. 80 | p. 178 | `core/engine.gd compute` | srd_fixes2 | right |
| Variant encumbrance: 5 ×, 10 ×, 10 and 20 ft slower, disadvantage | p. 80 | | `core/engine.gd carrying`, `core/play.gd heavy_load` | srd_fixes2 | right |
| …and then the armor's Strength column is ignored | p. 80 | | `core/engine.gd compute` | checks_combat | **fixed** |
| A speed brought down to 0 | p. 80 | p. 181 | `core/fight.gd turn_kit` | checks_combat | **fixed** |

## Actions (2024 p. 9–10)

| Rule | 2014 | 2024 | In the app | Check | State |
|---|---|---|---|---|---|
| One action, one bonus action, one reaction | | p. 10 | `core/table_net.gd turn_use`, `act_block` | turn_lock, bonus | right |
| Dash | | p. 9, 180 | `ui/turn_ui.gd move_left` | hp_rest | right |
| Disengage, Ready, Search | | p. 10 | Disengage is marked; Ready asks what ([section 9](09-combat.md)); Search rolls its check ([section 11](11-conditions-glossary.md)) | turn_ways, fight_moves | right |
| Dodge: attacks have disadvantage | | p. 10 | `core/table_net.gd dodging` | hp_rest | right |
| Dodge: DEX saves with advantage | | p. 10 | `core/table_net.gd save_more`: a called save and the sheet's own; a monster's counts | checks_combat | **fixed** |
| Help: a check, an attack, first aid | | p. 10 | `ui/turn_ui.gd _help_list`, `_stable_list` | help | right |
| Hide: a Stealth check | p. 80 | p. 10, 183 | `ui/sheet.gd hide_go`: the Action list, Cunning Action, the token's menu on the map, and the Skills tab's Stealth; 2014 has no DC, the total is against each creature's passive Perception (`core/hide.gd`) | hide | **fixed** |
| Hide: DC 15, then Invisible until found, an attack, a spoken spell | | p. 183 | `core/hide.gd`, shown on the token; the DM's Search or Found ends it (`ui/dm_card.gd search_for`) | hide | **fixed** |
| Influence, Study, Magic, Utilize | | p. 10 | Influence, Study and "Utilize: use an object" in 2024's Action list; Magic is Cast a spell | turn_ways | **fixed** |
| An NPC's attitude: Friendly, Indifferent, Hostile |  | p. 10 | The DM picks it on the card for 2024's Influence, an NPC's own mood ticked (`ui/check_card.gd influence`): Friendly gives advantage, Hostile disadvantage. On a check the DM calls by hand it isn't asked | npc, fight_moves | **fixed** |

## Exploring

| Rule | 2014 | 2024 | In the app | Check | State |
|---|---|---|---|---|---|
| Time: minutes, hours, days; a round 6 seconds | p. 84 | | `core/clock.gd` | clock | right |
| Travel pace: feet, miles, what each does | p. 84 | p. 12 | Nothing: the DM moves the clock |  | **missing**: A travel card for the DM: Slow, Normal or Fast, the miles an hour and a day, what each does (Stealth, Perception), and the clock moved by it. [M · sometimes] |
| Forced march: a CON save each hour past 8 | p. 84 | | The DM's save call; the level of Exhaustion by hand | | at the table |
| Mounts for an hour, vehicles | p. 84 | p. 12 | | | at the table |
| Marching order | | p. 12 | `ui/party_order.gd` | party_order | right |
| Difficult terrain: 1 ft more a foot, never twice | p. 85 | p. 181 | The DM paints Rough ground beside No-go (`ui/dm_strip.gd`); `core/footing.gd`, `core/walls.gd walk`. Freedom of Movement, a Ring of Free Action and 2014's Land's Stride pay nothing more | rough_ground | **fixed** |
| Climbing, swimming: 1 ft more, none with that speed | p. 85 | p. 178, 189 | Climb and Swim beside Walk and Fly on the Move tile (`core/table_net.gd climbs`) and on the DM's line for a creature (`ui/map_view.gd goes_slow`), till the turn ends; with that speed it's the one that counts. Only on a turn: outside a fight nobody's feet are counted by it | fight_moves | **fixed** |
| Crawling: 1 ft more | p. 85 | p. 179 | `core/reminders.gd step_cost` | reminders | right |
| Long jump, high jump: how far | p. 85 | p. 183–185 | Where the sheet explains the speeds: `core/play.gd jumps`. Not counted against the turn's movement: the player moves their token | moves | **fixed** |
| Falling: 1d6 for 10 ft, 20d6 at most, Prone | p. 86 | p. 182 | `ui/hurt_heal.gd` Fall (players; a monster's from its card, "It fell ›"), `core/table_net.gd take_hit` puts Prone; the check over water is the DM's to say | moves | **fixed** |
| Suffocating | p. 86 | p. 189 | Nothing | | at the table |
| Food and water | p. 86–87 | p. 181, 185 | Nothing | | at the table |
| Bright, dim, dark; what a torch, lantern, candle and lamp light | p. 86 | p. 11 | `core/walls.gd LIGHTS`, `light_image` | walls | right |
| Darkness and walls stop sight | p. 86 | p. 11 | `ui/fx/map_shade.gd hides` | walls, explore | right |
| Darkvision, to its range | p. 86 | p. 11 | `core/walls.gd sight_image`; how it fades is the owner's pick | walls | right |
| Blindsight, truesight on the map | p. 86 | p. 11 | `ui/fx/map_shade.gd dark_sight`: the one that reaches farthest | checks_combat | **fixed** |
| Dim light: disadvantage on Perception by sight; the dark: it fails | p. 86 | p. 11 | Asked by the light where your token stands (`core/hide.gd gloom`), with your darkvision: a question on the sheet (`ui/sheet.gd _by_sight`), a line and By sight on the DM's check (`ui/check_ask.gd`). Not on passive Perception | table_rules | **fixed** |
| An object: one free a turn, a second takes the action |  | p. 12 | A door opened or shut on your turn now counts as the free object, and the next door or item takes the action: `ui/door_card.gd` (cost_now), `ui/turn_ui.gd` | turn_ways, srd_fixes | **fixed** (seen 2026-12-27) |
| Forcing, picking a door | p. 79–80, 87 | p. 6, 12 | `core/checks.gd`, `ui/door_card.gd` | move, door_turn | right |
| Breaking and hurting objects | p. 87 | p. 12 | | | at the table |
| Finding hidden things | p. 82 | p. 12 | A Perception check on the sheet; the DM compares | | at the table |

## Resting

| Rule | 2014 | 2024 | In the app | Check | State |
|---|---|---|---|---|---|
| Short rest: Hit Dice one by one, each with CON; 2024 at least 1 each | p. 87 | p. 187 | `ui/sheet.gd _short_rest_menu`, `core/play.gd hit_die_hp` | hp_rest, srd_fixes | right |
| At 0 hit points: 2014 no long rest, 2024 neither | p. 87 | p. 185, 187 | `core/play.gd rest_blocked` (docs/srd-rulings.md) | hp_rest | right |
| Long rest: all hit points; 2014 half the Hit Dice, 2024 all | p. 87 | p. 185 | `core/play.gd long_rest` | hp_rest, srd_fixes | right |
| One level of Exhaustion less (2014: with food and drink) | (p. 86) | p. 185 | `core/play.gd long_rest` | hp_rest | right |
| A lowered hit point maximum or score comes back |  | p. 185 | A maximum lowered by a monster comes back (`core/play.gd hp_cut`, `long_rest`); a score: by hand | monster_saves | **partly**: A lowered ability score (a shadow's Strength Drain) isn't kept, so the player lowers it and a rest doesn't bring it back. [M · sometimes] |
| One a day: 24 hours (2014), 16 between (2024) | p. 87 | p. 185 | `core/clock.gd rest_soon`, with the DM's "Rest anyway" | clock | right |
| No rest in a fight | p. 87 | p. 185, 187 | `ui/sheet.gd _no_rest` | rest_fight | right |
| Interrupted: begin again (2014); an hour more, or a short rest's good (2024) | p. 87 | p. 185, 187 | | | at the table |

## Between adventures (2014 only)

| Rule | 2014 | 2024 | In the app | Check | State |
|---|---|---|---|---|---|
| Lifestyle, crafting, a profession, research, training | p. 88–89 | | Days by the clock, coins by hand | | at the table |
| Recuperating: a DC 15 CON save after three days | p. 88 | | The DM's save call | | at the table |

## What's left, the ones a table meets most often first

1. (Done 2026-12-27: climbing and swimming, on a turn.)
2. (Done 2026-12-27: what an NPC's attitude does to 2024's Influence.)
3. A skill with another ability; tools to tap.
4. Travel pace; dim light on passive Perception. (Done 2026-12-26: dim light on a Perception roll.)
5. Suffocating, going without food or water: the DM's, with the level of Exhaustion by hand. (Done 2026-12-26: jumps and falling.)
