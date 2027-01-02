# 5. Paladin, Ranger, Rogue

SRD 5.1 (2014) pages 30–41; SRD 5.2.1 (2024) pages 53–64. Read 2026-12-24, both years side by side.
How a section is read, and what the states mean: [srd-reading.md](../srd-reading.md). Checks are the names
`tests/all.sh` takes; `paladin_ranger_rogue` is this section's own. The class spell lists go with the spells (by
level); the feature tables (slots, Channel Divinity, Favored Enemy, Sneak Attack dice) are in `data/srd_classes.json`.

## All three

| Rule | 2014 | 2024 | In the app | Check | State |
|---|---|---|---|---|---|
| The class tables, levels 1–20 | p. 30, 35, 39 | p. 53, 58, 62 | `data/srd_classes.json` | maker, level_up | right |
| Hit Die, saves, armor, weapons, skills, starting gear | p. 30, 35, 39 | p. 53, 57, 61 | `data/srd_origins.json`, `core/maker.gd`. 2014's ranger picks leather or scale mail | maker, duet30_char | **fixed** (leather only) |
| What a second class trains you in | (p. 57) | p. 53, 57, 61 | `core/multiclass.gd` | multiclass | right |
| Extra Attack | p. 32, 37 | p. 55, 59 | `core/fight.gd turn_kit` | turn_lock | right |
| Fighting styles; 2024's Blessed Warrior and Druidic Warrior | p. 31, 36 | p. 54, 59 | `core/engine.gd`, `core/maker.gd` | build_plan, srd_fixes | right |
| Protection: your reaction, disadvantage on the attack | p. 31 | (p. 87) | Named among the reactions; the DM rolls again by hand | | at the table |

## Paladin

| Rule | 2014 | 2024 | In the app | Check | State |
|---|---|---|---|---|---|
| Divine Sense: 2014 an action, 1 + CHA times | p. 30 | | Its counter, `core/maker.gd class_uses`. It follows Charisma as it changes (`core/play.gd trackers`) | maker, duet_options | **fixed** |
| Divine Sense: 2024 a use of Channel Divinity, 10 minutes. Both years: which are near is the DM's to say | | p. 55 | `core/oath.gd`: asked by a private note, answered from the DM's card (`ui/sense_card.gd`) | oath | **fixed** |
| Lay on Hands: 5 × level; poison (and 2014's disease) for 5 | p. 31 | p. 54 | `core/lay_hands.gd` | lay_hands | right |
| Spellcasting: prepared, CHA, focus | p. 31 | p. 54 | `core/spell_list.gd`, `core/materials.gd` | spell_add, materials | right |
| Divine Smite: 2d8 + 1d8 a slot level, 1d8 more on undead and fiends; 2014 5d8 at most | p. 31–32 | p. 54 | `core/play.gd smite_d8`, `ui/sheet.gd _smite`. 2024's after a thrown melee weapon's hit too, but not when no spell can be cast (raging, in a beast's shape, in armor worn untrained) | smite, duet_options, srd_1228_sheet | **fixed** |
| Paladin's Smite: prepared, once free | | p. 54 | `core/play.gd smite_free` | smite, maker | right |
| Divine Health: immune to disease | p. 32 | | `core/maker.gd class_mods` | paladin_ranger_rogue | **fixed** |
| Channel Divinity: 2014 once a rest; 2024 two, three at 11, one back on a short rest | p. 32 | p. 54 | `core/maker.gd class_uses`, `core/play.gd short_rest` | maker, hp_rest | right |
| Faithful Steed: Find Steed prepared, once free | | p. 55 | `data/srd_origins.json` class_spells | maker | right |
| Aura of Protection, 30 ft at 18; one at a time | p. 32 | p. 55 | `core/effects.gd aura_of`, `core/table_net.gd aura_from`; the saves of a friendly NPC and of a Find Steed's steed on the DM's device (`core/save_edge.gd aura_on`) | srd_fixes, srd_review2, srd_1228_table, duet30_char | **fixed** |
| Aura of Courage: you and your allies can't be frightened in it | p. 32 | p. 55 | `core/maker.gd class_mods`, `core/play.gd aura_no`; a friendly NPC or a steed: `core/monsters.gd now` | paladin_ranger_rogue, srd_1228_table, duet30_char | **fixed** |
| Abjure Foes: CHA creatures, a WIS save or Frightened, and one of move, action, bonus action | | p. 55 | `core/oath.gd abjure_message`; the saves are the DM's device's. An NPC may be chosen too, picked by itself only when it's going for the party (`foes`) | oath, srd_1228_table | **fixed** |
| Improved Divine Smite; Radiant Strikes | p. 32 | p. 55 | `core/play.gd radiant_strikes` | srd_review2 | right |
| Cleansing Touch: CHA times, ends a spell | p. 32 | | Its counter now; the spell is ended by hand | paladin_ranger_rogue | **fixed** |
| Restoring Touch: more conditions for 5 points each | | p. 55 | `core/lay_hands.gd` | lay_hands | right |
| Devotion, the oath's spells | p. 33 | p. 56 | `data/srd_origins.json` sub_spells | spell_add | right |
| Devotion, Sacred Weapon: CHA on attack rolls; 2014 magical, 2024 radiant if you like | p. 33 | p. 56 | `core/oath.gd light`, `core/engine.gd`, `ui/sheet.gd _sacred_hit`; its light is put on the map with the Light button | oath | **fixed** |
| Devotion, Turn the Unholy: fiends and undead | p. 33 | | `core/channel.gd unholy_message`, as a cleric's Turn Undead | oath | **fixed** |
| Devotion, Aura of Devotion: not charmed | p. 33 | p. 56 | As Aura of Courage | paladin_ranger_rogue | **fixed** |
| Devotion, Purity of Spirit: always Protection from Evil and Good | p. 33 |  | `ui/dm_card.gd adv_rules`: disadvantage on those six kinds' attacks. That they can't charm or frighten the paladin is the DM's | class_leftovers | **partly**: The attacks' disadvantage works; the six kinds can still charm, frighten or possess the paladin, as nothing looks at the creature's type (the spell itself has the same gap). [M · rare] |
| Devotion, Smite of Protection: Half Cover in the aura | | p. 57 | `core/class_play.gd smite_aura`, `ui/target_pick.gd cover_of`, in a fight, where the table's cover comes from the map | class_leftovers | **fixed** |
| Devotion, Holy Nimbus | p. 33 | p. 57 | A switch as Rage is (`core/effects.gd nimbus`); its damage goes to the DM by itself (`core/table_net.gd _nimbus_turn`), not for a Friendly or Indifferent NPC; the saves' advantage is a reminder on the save card. The light isn't drawn | class_leftovers, duet_monsters | **fixed** |
| Breaking your oath | p. 33–34 | p. 54 | | | at the table |

## Ranger

| Rule | 2014 | 2024 | In the app | Check | State |
|---|---|---|---|---|---|
| Spellcasting: 2014 known, 2024 prepared; WIS; 2024's focus | p. 36 | p. 57–58 | `core/spell_list.gd`, `core/materials.gd` | spell_add, materials | right |
| Favored Enemy: a language each time; advantage to track and recall | p. 35 |  | The languages are asked; the advantage after a Survival or Intelligence roll, as only the player knows what it's about (`core/again.gd _enemy`) | maker, small_rules | **fixed** |
| Favored Enemy: Hunter's Mark prepared, free casts | | p. 58 | `core/play.gd free_cast` | maker, srd_fixes | right |
| Natural Explorer | p. 36 | | The words only | | at the table |
| Deft Explorer: an Expertise, two languages; Expertise at 9 | | p. 59 | `core/maker.gd expertise_at`, `asks` | maker | right |
| Primeval Awareness: a slot, a minute a level | p. 37 | | The slot is ticked by hand | | at the table |
| Roving: 10 ft more, climb and swim | | p. 59 | `core/engine.gd` | maker | right |
| Land's Stride | p. 37 | | As the druid's: the advantage is a reminder on the save card, and rough ground costs nothing more | class_leftovers, rough_ground | **fixed** |
| Tireless: 1d8 + WIS temporary HP; a short rest takes a level of Exhaustion | | p. 59 | `core/bonus.gd`, `core/play.gd short_rest` | paladin_ranger_rogue | **fixed** |
| Hide in Plain Sight: + 10 to Stealth | p. 37 | | The words only | | at the table |
| Relentless Hunter: damage can't end Hunter's Mark | | p. 59 | `core/play.gd conc_proof` | paladin_ranger_rogue | **fixed** |
| Vanish: Hide as a bonus action | p. 37 | | `core/bonus.gd` | paladin_ranger_rogue | **fixed** |
| Nature's Veil: Invisible until the end of your next turn | | p. 59 | Its row puts Invisible on, off again after the next turn (`ui/turn_ui.gd`) | paladin_ranger_rogue, class_leftovers | **fixed** |
| Precise Hunter: advantage on the marked creature | | p. 59 | `core/class_play.gd precise` | paladin_ranger_rogue | **fixed** |
| Feral Senses: 2024 blindsight 30 ft | | p. 59 | `core/maker.gd class_mods` | paladin_ranger_rogue | **fixed** |
| Feral Senses: 2014 no disadvantage against what you can't see | p. 37 |  | The ranger's own attacks take none from the dark or an invisible target (`ui/sheet.gd _target_fx`) | dark_fight | **fixed** |
| Foe Slayer: 2024 Hunter's Mark's d10 | | p. 59 | `core/srd_spells.gd rider_of` | paladin_ranger_rogue | **fixed** |
| Foe Slayer: 2014 WIS on one attack or damage roll a turn | p. 37 |  | The words only |  | **missing**: 2014: once a turn, offer Wisdom's modifier on an attack or damage roll against a favored enemy. [S · rare] |
| Hunter, its choices at 3 and 7 (2014: 11 and 15 too) | p. 37–38 | p. 61 | `core/maker.gd HUNTER`: they were never asked. A Hunter made before is asked when the sheet opens (`hunter_due`). 2024: the other one can be taken as any rest ends (`hunter_swaps`), for one made in the app | paladin_ranger_rogue, duet_options | **fixed** |
| Hunter, Hunter's Lore: its immunities, resistances and vulnerabilities | | p. 61 | The words only | | at the table |
| Hunter, Colossus Slayer: 1d8 once a turn on a hurt creature | p. 37–38 | p. 61 | `core/class_play.gd colossus`, `ui/sheet.gd _colossus` | paladin_ranger_rogue | **fixed** |
| Hunter, Giant Killer | p. 38 | | The words only | | at the table |
| Hunter, Horde Breaker | p. 38 | p. 61 | `core/fight.gd turn_kit` | turn_lock | right |
| Hunter, Escape the Horde: disadvantage on opportunity attacks | p. 38 | p. 61 | `ui/dm_card.gd adv_rules` | | **fixed** |
| Hunter, Multiattack Defense: 2014 + 4 AC, 2024 disadvantage, after a first hit | p. 38 | p. 61 | `core/class_play.gd multi_defense`, on the DM's device; it isn't kept if that app restarts, and an undone hit still counts | class_leftovers | **fixed** |
| Hunter, Steel Will | p. 38 | | A reminder on the saves, as a halfling's Brave | paladin_ranger_rogue | **fixed** |
| Hunter, Volley and Whirlwind Attack | p. 38 |  | The words only |  | **missing**: One action that makes a separate attack roll on each creature picked: within 10 ft of a point (Volley, an arrow each) or within 5 ft (Whirlwind). [M · rare] |
| Hunter, Superior Hunter's Prey: the mark's damage to a second creature | | p. 61 | `ui/sheet.gd _prey_watch`: asked once a turn, after the mark's damage | class_leftovers | **fixed** |
| Hunter, Superior Hunter's Defense: 2014 Evasion, Uncanny Dodge | p. 38 | | `core/play.gd evasion`, `core/reactions.gd` | paladin_ranger_rogue | right |
| Hunter, Superior Hunter's Defense: 2024 resistance for the turn; 2014 Stand Against the Tide | p. 38 | p. 61 | 2024's resistance holds until the turn ends (`core/effects.gd resists`), and isn't offered for a damage already halved by a resistance (`core/reactions.gd _half_back`); Stand Against the Tide is by hand | class_leftovers, duet_spells | **partly**: 2014's Stand Against the Tide isn't offered when a melee attack misses: a reaction that repeats it on another creature. [M · rare] |

## Rogue

| Rule | 2014 | 2024 | In the app | Check | State |
|---|---|---|---|---|---|
| Expertise, at 1 and 6; 2014 with thieves' tools | p. 39 | p. 61 | `core/maker.gd asks`; never on a skill they aren't trained in, `keep_expertise`, `core/engine.gd` | maker, duet02_maker | **fixed** |
| Sneak Attack | p. 39 | p. 61–62 | `core/play.gd sneak_now`, `ui/sheet.gd _sneak_roll`. Beside the target (`ui/target_pick.gd ally_by`): a player, a steed, or an NPC the DM has aimed at it (2014: a monster turned on it too); of any other friendly NPC the phones don't know | srd_fixes, srd_1228_table | **fixed** |
| Thieves' Cant, and 2024's one more language | p. 39 | p. 62 | `core/maker.gd` | maker | right |
| Cunning Action | p. 40 | p. 62 | `core/bonus.gd` | bonus | right |
| Steady Aim: advantage on the next attack, no moving | | p. 62 | `core/class_play.gd aim_no`, `ui/turn_ui.gd` | paladin_ranger_rogue | **fixed** |
| Uncanny Dodge | p. 40 | p. 63 | `core/reactions.gd`; their hit points are those before the hit less the half (`core/table_net.gd _fix_part`), and the hits after it again from there (`core/play.gd hits_again`). Not against one you can't see, Invisible or in the dark (`ui/dm_card.gd seen_from`) | hit, srd_fixes, table_rules, srd_1228_table | **fixed** |
| Cunning Strike (5), two at once (11), Devious Strikes (14) | | p. 63 | `core/cunning.gd`, the card in `ui/cunning.gd` once the DM's device says it hit, before the dice. The saves are the DM's device's (`ui/after_hit.gd`); the save again at the end of each turn is said on its turn, and the DM's to roll. Knock Out isn't ended by its own hit's other dice, a gift's or a poison's (`ui/after_hit.gd swing`, 2027-01-02) | cunning, duet02_fight | **fixed** |
| Evasion | p. 40 | p. 63 | `core/play.gd evasion` | srd_fixes | right |
| Reliable Talent: 9 or lower is a 10; 2014 from 11, 2024 from 7 | p. 40 | p. 63 | `core/play.gd reliable`: skills, doors, grapples, stabilizing, the reroll and the agent's rolls | paladin_ranger_rogue | **fixed** |
| Blindsense: what's hidden within 10 ft | p. 40 | | | | at the table |
| Slippery Mind | p. 40 | p. 63 | `core/maker.gd class_mods` | maker | right |
| Elusive: no advantage against you | p. 40 | p. 63 | `core/class_play.gd elusive` | paladin_ranger_rogue | **fixed** |
| Stroke of Luck: a miss is a hit, a failed roll a 20 | p. 40 | p. 63 | `core/again.gd`, on the roll's card: a failed roll is a 20; a missed attack a hit (2014) or a 20, a critical hit (2024), once the DM's device says it missed | paladin_ranger_rogue, again | **fixed** |
| Thief, Fast Hands | p. 40–41 | p. 64 | The words only | | at the table |
| Thief, Second-Story Work: 2024 a Climb Speed; 2014 no extra cost | p. 41 | p. 64 | `core/maker.gd class_mods` (2024), `core/table_net.gd climbs` (2014) | paladin_ranger_rogue, srd_1228_table | **fixed** |
| Thief, Supreme Sneak: 2024's Stealth Attack, a Cunning Strike | | p. 64 | `core/cunning.gd`: its price, and the words (still hidden is the table's) | cunning | **fixed** |
| Thief, Supreme Sneak: 2014 advantage on Stealth at half Speed | p. 41 |  | The words only |  | **missing**: 2014: advantage on Stealth when no more than half the Speed was moved this turn (tu.moved is there to ask). [S · rare] |
| Thief, Use Magic Device: 2024 four attunements | | p. 64 | `core/play.gd attune_max` | paladin_ranger_rogue | **fixed** |
| Thief, Use Magic Device: any item (2014); a 6 keeps the charge, any scroll (2024) | p. 41 | p. 64 | The words only |  | **missing**: 2014: ignore an item's class, race and level needs; 2024: a d6 when charges are spent (a 6 keeps them), and any Spell Scroll by INT, with an Arcana check above level 1. [M · rare] |
| Thief's Reflexes: two turns in the first round | p. 41 | p. 64 | The words only |  | **missing**: A second turn at initiative -10 in round 1; the turn order holds one place for each. [M · rare] |

## What's left, the ones a table meets most often first

1. 2014's Stand Against the Tide.
2. High levels: Volley and Whirlwind Attack, Thief's Reflexes,
   2014's Foe Slayer and Feral Senses.
