# 9. Combat

SRD 5.1 (2014) pages 90–99; SRD 5.2.1 (2024) pages 13–18. Read 2026-12-25, both years side by side.
How a section is read, and what the states mean: [srd-reading.md](../srd-reading.md). The Check column names the
suite's checks that touch the rule (found by reading, but for `checks_combat`, this section's own with 8 and 11). The 2024
actions' full words are in the Rules Glossary ([section 11](11-conditions-glossary.md)).

## The order of combat

| Rule | 2014 | 2024 | In the app | Check | State |
|---|---|---|---|---|---|
| Rounds and turns | p. 90 | p. 13 | `core/fight.gd` | unit | right |
| Initiative: a DEX check, one roll for identical creatures; 2024 stat blocks have their own bonus | p. 90 | p. 13 | `core/fight.gd entry_for, monster_init`: by the year the creature was placed in (2027-01-01) | unit, duet31_fight | **fixed** |
| Ties: the DM or the players decide | p. 90 | p. 13 | By Dexterity, a player's own from their sheet (it counted as 10; `core/table_net.gd _init_dex`, `core/fight.gd set_init`); the DM can move entries | surprise | **fixed** |
| Surprise: 2014 no move, action or reaction on the first turn; 2024 disadvantage on initiative | p. 90 | p. 13 | `core/fight.gd` | surprise | right |
| One action and one bonus action, on your turn | p. 90 | p. 14 | `core/table_net.gd act_block` | turn_lock | right |
| One reaction, back at your own turn's start | p. 90 | p. 15 | `core/table_net.gd my_turn`. A reaction spell cast with it spent asks first, "Cast anyway" (`ui/sheet.gd _react_again`, 2027-01-02) | move, duet02_fight | **fixed** |
| One free object interaction | p. 91 | p. 14 | A door, opened or shut on your turn, is the free object, as gear is (the turn's `obj`); a second one takes the action (`ui/door_card.gd cost_now`). Other things: by talking | turn_ways | **fixed** |

## Movement

| Rule | 2014 | 2024 | In the app | Check | State |
|---|---|---|---|---|---|
| Breaking up a move; switching walk and fly | p. 91 | p. 14 | `ui/turn_ui.gd move_left` | move | right |
| Standing up costs half the speed; crawling costs double | p. 91 | p. 14 | `ui/turn_ui.gd`, `ui/map_view.gd stand_up`, `core/reminders.gd step_cost`; a legendary move off its turn crawls too (2027-01-02) | reminders, move, duet02_fight | **fixed** |
| Dropping Prone for free | p. 91 | p. 14 | "Drop prone · free" on the Move tile (`ui/turn_ui.gd _drop_prone`) and on the DM's line for a creature (`ui/map_view.gd drop_prone`); not at Speed 0 in 2024; Reset, or a second tap before it moves on, takes it back | fight_moves | **fixed** |
| Difficult terrain costs double | p. 91 | p. 14 | `core/footing.gd`: the DM's Rough ground; crawling over it, three | rough_ground | **fixed** |
| Moving through others: an ally yes; a hostile one only if two sizes apart (2024 also Incapacitated or Tiny) | p. 92 | p. 14 | `core/footing.gd passes`, for players and monsters; Halfling Nimbleness, a swarm, a ghost, the elementals' Forms | rough_ground | **fixed** |
| Another's space is difficult terrain (2024: not an ally's or a Tiny one's) | p. 92 | p. 14 | `core/footing.gd passes` | rough_ground | **fixed** |
| Not ending a move in another's space | p. 92 | p. 14 | `core/fight.gd`; the DM is only told | move | right |
| 2024: Prone if a turn ends in another's space |  | p. 14 | `core/table_net.gd _shares_space`, as a turn ends, by whoever ends it; Back takes it off. Not one that flies, one that may share a space (a ghost, a swarm), or a smaller one with a bigger one of its own side (a rider). In a hidden creature's space: a line for the DM alone | fight_moves | **fixed** |
| A flyer knocked Prone or stopped falls | p. 92 | glossary | `core/turn_due.gd _falls`: one line in the DM's turn order asks how high it was (10 to 60 ft, Other, On the ground) and rolls the fall; that turn and the next, then it goes. Not one that hovers, nor one held up by the Fly spell; a player only when they had picked Fly | fight_moves | **fixed** |
| Sizes on the grid, corners, diagonals | p. 92 | p. 13–14 | `core/monsters.gd squares`, `core/walls.gd` | walls | right |
| Squeezing | p. 92 |  |  |  | **missing**: 2014: through a gap one size smaller, 1 extra foot a foot, disadvantage on attacks and DEX saves, advantage against it. [M · rare · movement] |

## Actions

| Rule | 2014 | 2024 | In the app | Check | State |
|---|---|---|---|---|---|
| Dash, Disengage | p. 93 | p. 15 | `ui/turn_ui.gd` | move | right |
| Dodge: attacks have disadvantage if you can see the attacker | p. 93 | glossary | `core/attack_mode.gd`: not against an attacker the dodger can't see (Invisible, or the dodger Blinded) | checks_combat | **fixed** |
| Dodge: DEX saves; lost when Incapacitated or at speed 0 | p. 93 | glossary | `core/save_edge.gd`, `core/table_net.gd save_more` | unit, checks_combat | right |
| Dodge, for a monster | p. 93 | glossary | A "Dodge" chip on its turn (`ui/dm_card.gd _stance`), till its next; lost while Incapacitated or at Speed 0 | monster_magic | **fixed** |
| Help | p. 93 | glossary | `core/fight.gd help_add` | help | right |
| Ready: a trigger, then the reaction; a held spell needs concentration | p. 93 | glossary | Ready › asks what: an attack, a spell, a move, another action. A spell is cast as it's readied: its slot and the concentration go then (`ui/sheet.gd ready_spell`, `core/play.gd held_spell`), and it goes off with the reaction. A move, up to the Speed, round walls and past opportunity attacks (`core/table_net.gd ready_walk`) | turn_ways, spellcasting, turn_lock | **fixed** |
| Hide, unseen attackers and targets | p. 94 | p. 14 | Invisible, Blinded and hidden count (`core/hide.gd`: 2014's by passive Perception, 2024's as Invisible), and on a dark map who sees whom in its light (`core/sight.gd`), with darkvision, blindsight, truesight and Devil's Sight to their range: on the sheet, the DM's card and the test party. The table's switch: Fighting in the dark | unit, hide, dark_fight | **fixed** |

## Attacks

| Rule | 2014 | 2024 | In the app | Check | State |
|---|---|---|---|---|---|
| Natural 20 hits and is critical, natural 1 misses | p. 94 | p. 16 | `core/attack_mode.gd` | unit | right |
| Long range: disadvantage; past it, no attack | p. 95 | p. 15 | `core/attack_mode.gd`, `ui/dm_card.gd adv_rules` | unit | right |
| A monster's single range ("range 120 ft."): no attack past it | p. 95 | p. 15 | A word on the attack's row when the target is past it (`ui/dm_card.gd adv_rules`); Roll still works, the DM decides | monster_magic | **fixed** |
| Ranged with an enemy within 5 ft that sees you and isn't Incapacitated: disadvantage | p. 95 | p. 15 | `ui/dm_card.gd adv_rules`, `ui/sheet.gd _target_fx`: not one that is Stunned, Blinded or otherwise can't see or act, but for one with blindsight (2027-01-01). An NPC counts by its mood on the DM's card; on the player's, which isn't told it, once it goes for one of the party | checks_combat, duet_monsters, duet31_sheet, duet31_fight | **fixed** |
| Opportunity attacks: what sets one off (leaving reach, seen, not Disengage, teleport or forced) | p. 95 | p. 15 | `core/opp.gd`. In the dark of the DM's map (`in_dark`): a player who doesn't see the creature leave isn't asked; for a player's walk the DM's device answers for a creature that doesn't see them, and the player's stripes stay round every one. A steed nobody rides has one of its own: its player's phone asks (`loose`, `ui/opp_card.gd _its_steed`). Only the attacks whose own reach they leave are offered, a monster's and a player's (`ui/opp_card.gd _gets_there`, 2027-01-02) | move, srd_1228_table, duet30_char, duet02_fight | **fixed** |
| A monster's opportunity attack: advantage, cover, effects | p. 95 | p. 15 | `ui/opp_card.gd`: worked out from the monster's own token | checks_combat | **fixed** |
| A player's opportunity attack: the target's conditions | p. 95 | p. 15 | `ui/sheet.gd _target_fx`: counted off your turn too | checks_combat | **fixed** |
| Two light weapons: the bonus attack, no modifier unless negative | p. 95 | glossary | `core/engine.gd`, `core/bonus.gd`; 2014, a shield in that hand: said on its line and under the roll, never refused (2027-01-01) | bonus, bonus_ui, duet31_fight | **fixed** |
| Grapple and shove, escape, drag, size limits | p. 95–96 | glossary | `core/grapple.gd`, `ui/hit_card.gd` | grapple, reminders | right |
| Half, three-quarters and total cover | p. 96 | p. 15 | `core/cover.gd` | cover | right |

## Damage and healing

| Rule | 2014 | 2024 | In the app | Check | State |
|---|---|---|---|---|---|
| Critical hit: the dice twice; one damage roll for many targets | p. 96 | p. 16 | `core/play.gd` | unit, hit | right |
| Resistance, vulnerability, immunity of a player: one type of damage | p. 97 | p. 17 | `core/play.gd after_defenses` | unit, hit | right |
| The same, for a monster's attack with two damage types | p. 97 | p. 17 | `ui/dm_card.gd` sends each type as its own part (docs/srd-rulings.md) | checks_combat | **fixed** |
| A monster's resistance to nonmagical weapons (2014) | p. 97 | | `core/monsters.gd after_defences`, by what the attack is made of (`core/play.gd weapon_stuff`: plain, silvered, adamantine, magic, a spell). The DM's card has the other call as a button (`weapon_call`) | checks_combat | **fixed** |
| A monster both resistant and vulnerable | p. 97 | p. 17 | `core/monsters.gd after_defences`: halved, then doubled, as a character's | unit | **fixed** |
| Healing stops at the maximum; the dead can't be healed | p. 97 | p. 17 | `core/play.gd` | unit, hp_rest | right |
| 0 HP: Unconscious; massive damage kills | p. 98 | p. 17 | `core/play.gd` | unit, hp_rest | right |
| Death saves; damage at 0 HP, a critical is two failures | p. 98 | p. 17–18 | `core/play.gd`, `ui/death_saves.gd` | unit, hp_rest | right |
| Stabilizing: Medicine, DC 10 | p. 98 | p. 18 | `ui/turn_ui.gd` | hp_rest | right |
| Stable: 1 HP after 1d4 hours | p. 98 | p. 18 | The 1d4 is rolled as they turn stable; by the DM's game clock they come to with 1 hit point (`core/clock.gd running`, `core/play.gd time_up`), and the DM's Undo of that time takes it back. With no clock in use, by hand | turn_ways | **fixed** |
| Monsters die at 0 HP, the DM may choose otherwise | p. 98 | p. 17 | `ui/dm_card.gd` | fortitude | right |
| Knocking out: 2014 Unconscious and stable; 2024 1 HP, Unconscious, a Short Rest | p. 98 | p. 17 | "Knock it out" on the DM's hit card (an attack roll from within 10 ft; a longer reach or a spell attack is the DM's eye), "Knocked out, not dead" on the token's card (`ui/hit_card.gd knocked_put`). The short rest and the DC 10 Medicine check are the DM's tap. A player knocked out by a monster: not asked | turn_ways | **fixed** |
| Temporary HP: lost first, never added together, gone after a Long Rest | p. 98 | p. 18 | `core/play.gd`; keeps the higher without asking | unit, hp_rest | right |

## Mounted and underwater

| Rule | 2014 | 2024 | In the app | Check | State |
|---|---|---|---|---|---|
| Mounting costs half the speed; the DC 10 save to stay on; the mount's turn and its three actions | p. 99 | p. 15–16 | `core/steed.gd` (turn_ride, why_not, left, opp_who), `ui/turn_ui.gd` _steed_chips, `ui/sheet.gd` _hold_on | `ride_check`, `duet30_char` | **right** for Find Steed's (2026-12-29); a rider with 2014's Exhaustion 5 is still carried (`stuck`, 2026-12-30). The steed pushed or knocked Prone is said on its card by its rider. |
| Any other mount: a bought horse, a friend's beast; a mount knocked Prone pays to get up | p. 99 | p. 15 |  |  | **missing**: Only Find Steed's steed can be ridden; one knocked Prone gets up free. [M · sometimes · mounts] |
| Underwater: melee and ranged disadvantage, resistance to fire | p. 99 | p. 16 |  |  | **missing**: A DM's "underwater" switch for the map: weapon attacks at disadvantage by weapon and swim speed, ranged ones miss past normal range, resistance to fire. [M · rare] |

## What's left, the ones a table meets most often first

1. (Done 2026-12-27: Prone if a turn ends in another's space; dropping Prone for free; a flyer that falls.)
2. **Darkness** in attacks: who can't see whom by the map's light.
3. A player knocked out by a monster (they drop to 0, and the DM makes them stable).
4. (Done 2026-12-25: a player's tie in initiative goes by their own Dexterity.)
5. Mounts other than a steed; underwater; squeezing (2014).
