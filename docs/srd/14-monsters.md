# 14. Monsters: how the app plays them

SRD 5.1 (2014) pages 254–260 and the blocks 261–357, 366–403; SRD 5.2.1 (2024) pages 254–257 and the blocks 258–364.
Read 2026-12-25, both years side by side. How a section is read, and what the states mean:
[srd-reading.md](../srd-reading.md). Checks are the names `tests/all.sh` takes. The blocks' numbers are compared by a
tool (`monster_book`), so this page is the rules of the stat block and what each trait and action does in a fight at the
DM's table, by family. (n) is how many blocks have it, 2014 · 2024; a page is the first one, or one, that has it.
"The words only": it's in the full stat block on the monster's card, and nothing else happens.

## The stat block's rules

| Rule | 2014 | 2024 | In the app | Check | State |
|---|---|---|---|---|---|
| Size: squares on the map | p. 254 | p. 254 | `core/monsters.gd squares, token_size` | walls | right |
| Type and tags: what spells and features look at | p. 254–255 | p. 254 | `core/save_edge.gd _is`, `core/channel.gd` | srd_kinds, channel | right |
| Hit points: the average, or rolled; not both | p. 255–256 | p. 255 | The average; the DM may type another | layer | right |
| Initiative: a modifier of its own, or its score | | p. 254 | `core/fight.gd`; the score only in the block's words | unit | right |
| Walking speed counted on its turn | p. 256 | p. 255 | `ui/map_view.gd squares_left`; a farther drag goes back | move | right |
| Fly: "all or part of its movement to fly"; swim, burrow | p. 256 | p. 255 | `ui/map_view.gd speed_feet`: the better of walking and flying, once more for each Dash. The DM's drag may use its swimming, climbing or burrowing speed, and says so (the app doesn't know the water). Prone, it crawls and stands up by its walking speed, however slow that is (2027-01-02) | monsters_play, duet02_fight | **fixed** |
| Saving throws: the listed bonus, else the ability's | p. 256 | p. 254 | `core/monsters.gd save_bonus` | srd_kinds | right |
| Skills: the listed bonus | p. 256 | p. 255 | `core/checks.gd monster_bonus` | checks_combat | right |
| Damage vulnerabilities, resistances, immunities | p. 257 | p. 255 | `core/monsters.gd after_defences` | srd_kinds | right |
| Condition immunities | p. 257 | p. 255 | `ui/hit_card.gd _immune_to`: a player's spell. The DM's own tap isn't stopped | srd_kinds | right |
| Senses, passive Perception, languages, telepathy | p. 257 | p. 256 | On the card and in the block | | at the table |
| XP by challenge | p. 258 | p. 256 | `data/`, `ui/turn_ui.gd` | monster_book | right |
| Average damage or rolled | p. 259 | p. 257 | Rolls, or "I rolled"; no button for the average | dm_column | right |
| Multiattack: how many | p. 259 | p. 257 | `core/monsters.gd attacks_per_turn`: a count, and a flag for one more; 2014's veteran's shortsword and grick's beak in it | tracker_b, srd_1228_table | **fixed** |
| An opportunity attack is a single melee attack | p. 259 | | `ui/opp_card.gd` | checks_combat | right |
| Ammunition: 2d4 thrown, 2d10 shots; 2024 what it needs | p. 259 | p. 255 | `core/ammo.gd`: off unless the DM counts; then 10, 20 or 40 | ammo | at the table |
| Reactions, as printed | p. 259 | p. 257 | Parry (below); the others the words only | hit_back | **partly**: Only Parry and Riposte are offered; the rest are words with no button and don't use up its reaction by themselves: 2014 Shield, Split, Rock Catching, Unnerving Mask, Shriek; 2024 Protection, Protective Magic, Redirect Attack, Deflect Missile, Pursuit, Ink Cloud, Split and more. [M · sometimes · reactions] |
| X/Day: spent, back on a long rest | p. 259 | p. 257 | `core/monsters.gd day_uses`, `ui/dm_card.gd _day_uses`: a chip each on its card with what's left ("Healing Touch 2/3"), its spells a day too; an attack with dice counts itself. Back with "New day", or when the DM moves the clock on for a long rest | monster_magic | **fixed** |
| Recharge X–Y: a d6 at the start of its turn | p. 259 | p. 257 | `core/fight.gd turn_start`, for the DM only | dm_column | right |
| Recharge, for an action with no damage dice | p. 259 | p. 257 | Each has a row with Use, Used and its d6: those that ask a save, and the 13 with nothing to roll or save against (a blink dog's Teleport, a drider's spells, War Cry, Swoop, a vampire's Charm…), which say their words (`ui/dm_card.gd _has_row`). 2024's Hasten takes the Dash and the Disengage too | monster_ways | **fixed** (2026-12-28) |
| Recharge after a rest | p. 259 | p. 257 | The same chips; back with a short rest on the clock too (`core/monsters.gd rested`) | monster_magic | **fixed** |
| Grapple on a hit: no check, its escape DC (else 10 + Athletics): 26 · 27 attacks | p. 259 | p. 182 | Send puts Grappled on with the hit, held by that creature, and the Restrained (a rug's Blinded, 2024's roper's Poisoned) that lasts as long; they go when the grapple goes, whichever way it ends, and with the hit's Undo or a Shield (`core/monster_saves.gd grab`, `core/table_net.gd _grip_over`). An NPC: "Grapple Guard ›" under the roll. Too big, immune, or 2014's behir, chain devil and chuul with their grip full: no grapple, and why; any other that holds somebody already: a line. Two may hold the same one (`core/reminders.gd grips`). Not by themselves: a choice (2014's vampire and its spawn, 2024's rug), both slams (2014's shambling mound), a mimic's Adhesive (2014), a failed save (2014's water elemental; 2024's behir, bugbear stalker, constrictors, couatl, invisible stalker, marilith, salamander, shambling mound, water elemental) | monster_hold | **fixed** (2026-12-28) |
| Escaping it, a player's action | p. 259 | p. 182 | "Escape the grapple" in the Action list rolls Athletics or Acrobatics, uses the action, and the DM's device takes Grappled off against the escape DC (or 2014's contest): `ui/turn_ui.gd`, :3128; `ui/hit_card.gd` | turn_ways | **fixed** (seen 2026-12-27) |
| Legendary actions: how many; back at its turn's start; what each costs | p. 260 | p. 257 | `core/monsters.gd leg_left, leg_cost`, `core/table_net.gd "leg"` | dm_column | right |
| Legendary actions: 2024's "4 in lair", once a round ones | | p. 257 | The card's tick box; `leg_once` | dm_column | right |
| Legendary actions: only after another creature's turn; none while Incapacitated | p. 260 | p. 257 | "After another's turn" on its own, "Can't: it's incapacitated" | monsters_play | **fixed** |
| Legendary actions: 2014, surprised: none till its first turn is over | p. 260 | | `ui/dm_card.gd _legendary` | surprise | right |
| Lair actions (initiative 20), regional effects | p. 260 | | No block of the free rules has one | | at the table |
| Taking a legendary creature's form gives none of its legendary actions | p. 260 | | Wild Shape takes beasts only | | right, no check |
| 2024: "Half damage only" on a success, only where the block says it |  | p. 256 | `ui/dm_card.gd saves_half` reads the words: "Nothing on a save", "Saved: nothing", and the phone is told | monsters_play | **fixed** |

## Attacks and saves it makes

| Rule | 2014 | 2024 | In the app | Check | State |
|---|---|---|---|---|---|
| An attack's hit and damage, second type apart, critical | p. 259 | p. 256 | `ui/dm_card.gd _roll, hit_dmg` | layer, checks_combat | right |
| A hit, then a save (wolf, ghoul, giant spider, giant wasp…): 73 attacks · 18 | p. 312, 379, 393 | p. 288 | `core/monster_saves.gd read`: Send takes the hit and its save to the player's phone, one card; 2024's hits that put a condition on with no save do it with the hit (an otyugh's Poisoned too; a darkmantle's Blinded only when it had Advantage). 2014's webs (giant spider, ettercap) and the lamia's Intoxicating Touch have no save: put on with the hit too (`put`) | monster_saves, duet_monsters, duet30_fight | **fixed** |
| Poison with its own save, half on a success: the assassin | p. 396 |  | Not in what the hit sends; its save is said under the roll | monsters_play | **fixed** |
| The same: giant spider, wasp, scorpion, centipede, snakes, wyvern, imp | p. 379–380 |  | Rolled with the hit, taken by the save. Brought to 0 hit points by it: stable, Poisoned for an hour and Paralyzed while they are, healed or not, both years' spiders, centipede and wasp (`core/monster_saves.gd zero`, `core/table_net.gd _zero_on`); one of the DM's creatures: by hand | monster_saves, duet30_fight | **fixed** |
| Aboleth's tentacle: 1d12 acid only "every 10 minutes" out of water, once diseased | p. 261 |  | Not in the hit | monsters_play | **fixed** |
| A save for damage, half on a success (breaths) | p. 280 | p. 264 | `_roll`, Ask to roll, Failed, Saved | dm_column | right |
| A save with nothing on a success: Wing Attack (20), Whelm, Engulf · 51: Constrict, Life Drain, Shield Bash, Sting, Mockery, Death Glare | p. 281 | p. 289, 341, 347 | `saves_half`, as above | monsters_play | **fixed** |
| The condition a failed save puts on, beside damage: 20 · 43 | p. 281 | p. 288 | Goes with the ask, for as long as the words say. The DM's own "Failed" puts it on too. 2024's Nightmare: Unconscious with 20 hit points or fewer, else the damage. One that lasts until the monster's next turn ends when that would have come round, though it's dead or off the map (`core/fight.gd next, _until`) | monster_saves, duet_monsters, duet30_fight | **fixed** |
| A save with no damage: Frightful Presence, Web (2024), gazes, 2014's metallic breaths: 84 · 113 with the Spellcastings | p. 280, 292 | p. 324, 354 | `ui/dm_power.gd`: a row with Use; who it reaches ticked; "Ask 3 players" | monster_saves | **fixed** |
| 2014's metallic dragons' Fire, Cold, Lightning or Acid breath | p. 291–299 | | `MonsterSaves.modes`: each breath its own row, one Recharge for both | monster_saves | **fixed** |
| Effect repeats its save at the end of each turn | p. 312 | p. 288 | The phone asks as their turn ends (`core/table_net.gd _again_turns`), in a fight; with disadvantage while a 2014 quasit or tarrasque is in sight; after a dust mephit's burst too. One hit during your own turn doesn't end as that turn does. On a creature: a line and a button for the DM, a Legendary Resistance too (`core/turn_due.gd _again`) | monster_saves, duet_monsters, resave | **fixed** |
| 24 hours' immunity after a success (Frightful Presence, Stench) | p. 280, 311 | p. 288 | Not ticked again for 24 real hours (`ui/dm_power.gd safe_from`, from History), nor, where 2014 says "or the effect ends for it" (a succubus's Charm: "or if the effect on it ends"), once it's over. A creature that saved against an aura has it on its token's day, till a long rest | monster_saves, lasting, srd_1228_table | **fixed** |
| Extra damage with Advantage (goblins, chimera) | | p. 290, 273 | `ui/dm_card.gd dmg_now` | layer | right |
| Reach, two ranges, long range | p. 259 | p. 256 | `ui/dm_card.gd adv_rules, out_of_reach`. 2014's bugbear throws its Javelin for 1d6, not 2d6 (`dmg_now`) | layer, duet30_fight | **fixed** |
| Swallow (5 · 7) | p. 266 | p. 354 | Blinded and Restrained; its damage a line on the monster's turn, for as long as it's up. A toad's, which asks for no save: the DM's tap. Thrown up after 30 damage from inside: the words only | turn_start | **partly**: Still by hand: being thrown up, Prone, after 30 damage (each creature's number) from inside in one turn with its CON save; and the swallowed one's total cover from outside. [M · rare · swallow and engulf] |
| Engulf, Whelm | p. 338, 307 | p. 323 | The save and damage; its damage each turn too (`core/turn_harm.gd lasting`); pushed out, no breath: the words only | turn_start | **partly**: 2014's gelatinous cube puts no Restrained on whom it engulfs ; getting out (an action and its STR check) and no breath inside are the words only. [M · rare · swallow and engulf] |
| Life Drain, a vampire's bite, a succubus's kiss, a clay golem's Slam: hit point maximum down by the damage taken | p. 347 | p. 327 | On a player's sheet by itself: after the failed save, or with the hit when there's none, and only the necrotic or acid part where the words say so (`core/monster_saves.gd drain_of`, `core/table_net.gd _lowered`). Back with a long rest, Greater Restoration or the DM's Undo (2014's clay golem: not with a rest); dead at 0. Those of every 24 hours (mummy, otyugh, death dog) and the vampire's own healing: the DM's | monster_saves | **fixed** |
| Attached: stirge, cloaker, darkmantle | p. 349, 268 | p. 329, 279 | Blood Drain a line on the stirge's turn, from its next one; 2014's lets go after 10; "Pull it off" on the player's takes one of them. A cloaker's and a darkmantle's other effects: the words only | turn_start | **partly**: The stirge is whole, and a 2024 cloaker's and darkmantle's Blinded goes on with the hit; still missing: the 2014 ones' blinding and no breath, any Attached for those two, and the check to pull them off. [M · rare · attached] |

## Traits that change its attacks

| Rule | 2014 | 2024 | In the app | Check | State |
|---|---|---|---|---|---|
| Pack Tactics (17 · 20): advantage | p. 393 | p. 302 | `ui/dm_card.gd adv_rules` | layer | right |
| Pack Tactics: the ally isn't Incapacitated | p. 393 | p. 302 | An ally on its feet, on its own side: not a friendly or indifferent NPC | monsters_play | **fixed** |
| Charge (14 · 14 as a rider) | p. 373 | p. 346 | 2024's by itself (`ui/dm_card.gd charge_read`). 2014's trait puts the same Charged chip on its attack, on by itself when the map saw it run: the extra dice, then the save, Prone or the push on a hit (`core/charge.gd`). The five of 2024 that only knock Prone too (elephant, gorgon, mammoth, warhorse skeleton, allosaurus with its Bite) | dm_column, charge, duet30_fight | **fixed** |
| Pounce (6), Trampling Charge (5 · 1): STR save or Prone, then a bonus attack | p. 383, 318 | p. 272 | 2014: the same chip: the STR save after the hit, and on a fail Prone with the bonus attack offered on it (`core/charge.gd`, `ui/dm_card.gd _charge_after`); 2024's centaur has its row | charge | **fixed** |
| Martial Advantage: 2d6 once a turn | p. 322 | | `ui/dm_card.gd trait_rider`: in the hit when an ally of its that can act is within 5 ft of the target, once a turn; a tap takes it off | monster_magic | **fixed** |
| Sneak Attack (spy, assassin) | p. 402 | | The same: with advantage, or such an ally and no disadvantage | monster_magic | **fixed** |
| Blood Frenzy; 2024 "(with Advantage if the target doesn't have all its Hit Points)" | p. 343 | p. 321, 356 | `ui/dm_card.gd adv_rules`: advantage at a target that has lost hit points | monster_magic | **fixed** |
| Bloodied Fury (boars), Bloodied Frenzy (berserker) on attacks |  | p. 346, 263 | Advantage, and why | monsters_play | **fixed** |
| Aura of Authority: it and allies, attacks and saves | | p. 299 | `ui/dm_card.gd adv_rules`, `core/save_edge.gd authority_by`: within 10 ft of one that isn't Incapacitated | monster_magic | **fixed** |
| Reckless (berserker, minotaur), both ways | p. 397, 333 | | A "Reckless" chip on its turn, till its next: advantage on its melee attacks, and on attacks against it | monster_magic | **fixed** |
| Grappler, "with Advantage if Grappled by it" (mimic, ankheg, bugbears) | p. 333 | p. 309, 271 | Its own hold, both years | checks_combat, monsters_play | **fixed** |
| 2024 mimic's bite, 2d8 on one it grapples |  | p. 309 | 2d8 on one it holds itself (or when nobody noted whose hold it is) | monsters_play | **fixed** |
| Sunlight Sensitivity (7 · 5), Sunlight, Light Sensitivity | p. 324 | p. 302 | A word above its attacks (`ui/dm_card.gd sun_word`): the app doesn't know where the sun shines, so it's the DM's Disadvantage switch | monster_magic | **partly**: A word on its card on a day map only; the disadvantage is the DM's tap. A "direct sunlight" switch on the map would make it count by itself (our own reading in srd-rulings.md: "Sunlight is the DM's switch"). [M · sometimes · sunlight] |
| Surprise Attack, Ambusher, Assassinate | p. 266, 280, 396 | | `dmg_now`, `adv_rules` | surprise | right |
| Magic Weapons (12): past nonmagical resistance | p. 269 | | `ui/dm_card.gd magic_hits` | | right, no check |
| Angelic Weapons (3), Hellish Weapons: "weapon attacks are magical" | p. 262, 276 |  | `ui/dm_card.gd magic_hits` reads the words | monsters_play | **fixed** |
| Brute, Heated Weapons, Angelic's 4d8: "included in the attack" | p. 266, 265 | | In the dice | monster_book | right |
| Aversion to Fire: disadvantage after fire | p. 316 | p. 285 | `core/table_net.gd averse`: disadvantage till the end of its next turn, after fire damage | monster_magic | **fixed** |
| Blurred Form: attacks on it at disadvantage | | p. 308 | `ui/sheet.gd _target_fx`: disadvantage, unless it's Incapacitated | monster_magic | **fixed** |
| Steadfast, Dark Devotion, Brave (frightened) | p. 274 |  | `core/monsters.gd now`, `_steady`: no Frightened while an ally that's up is within 30 ft and it isn't Blinded (a wall between them is the DM's) | srd_kinds, monster_magic | **fixed** |

## Traits when it's hit, or makes a save

| Rule | 2014 | 2024 | In the app | Check | State |
|---|---|---|---|---|---|
| Magic Resistance (31 · 34) | p. 262 | p. 261 | `core/save_edge.gd` | srd_kinds | right |
| Gnome Cunning, Duergar Resilience, Brave, Two Heads, Fey Ancestry, Dark Devotion | p. 308 | | `core/save_edge.gd` | srd_kinds | right |
| Turn Resistance, Turn Defiance | p. 326, 311 | | `core/save_edge.gd ghast_by` | channel | right |
| Evasion | p. 396 | p. 260 | `core/save_edge.gd`. 2014's assassin has it Paralyzed or Stunned too: only 5.2 takes it away while Incapacitated | srd_kinds, duet30_fight | **fixed** |
| Limited, Greater Magic Resistance (rakshasa) | p. 341 | p. 317 | `core/save_edge.gd` | srd_kinds | right |
| Legendary Resistance (25 · 34), more in its lair | p. 280 | p. 264 | A button on a failed save, counted on its token | dm_column | right |
| Undead Fortitude | p. 357 | p. 343 | `core/monsters.gd fort_rolls` | fortitude | right |
| Relentless (boars, wereboars): at 1 instead | p. 373 | | Stays at 1 by itself after a hit that small, once until it rests; "It goes down" is the DM's other call (`core/hit_back.gd tough`) | hit_back | **fixed** |
| Regeneration (7 · 4): hit points at its turn's start, not after acid or fire | p. 351 | p. 333 | A line as its turn starts with "+15 HP"; none the turn after acid or fire (`core/turn_due.gd`, `ui/turn_due.gd`) | turn_start | **fixed** |
| A troll dies only if it starts its turn at 0 and doesn't regenerate | p. 351 | p. 333 | At 0 in a fight: "not dead yet", its turn still comes: it heals and gets up, or "It's dead"; Next with no heal after acid or fire, or under Chill Touch: dead. Dropped during its own turn, it's the next one that says (`core/turn_due.gd dies`). A player can still aim at it, and set it alight | turn_start | **fixed** |
| Lightning, Fire, Acid Absorption: healed | p. 316 | p. 285 | `core/monsters.gd absorbed`: a hit gives it that much back by itself, the DM's other call too (the players read only "immune to fire"); the DM's own damage step as well | monsters_play, monster_magic | **fixed** |
| Swarm: shares a space | p. 389 | p. 361 | `core/fight.gd` | walls | right |
| Swarm: half its dice at half its hit points | p. 389 | p. 361 | Both years | layer, monsters_play | **fixed** |
| Swarm: no healing, no temporary hit points | p. 389 | p. 361 | `core/monsters.gd no_heal`: a heal does nothing and the history says why. No monster can be given temporary hit points in the app. The DM's own + on its hit points still works | monster_magic | **fixed** |
| Swarm: can't be grappled, prone and so on | p. 389 | p. 361 | Its condition immunities | srd_kinds | right |
| Heated Body, Corrosive Form, Fire Form: hurts who touches or hits it | p. 265, 274 | p. 262 | In a fight, whoever hit it up close gets a card to roll it, or the DM rolls; "Not this time" takes it off (`core/hit_back.gd heat`). Only touching it: the words only | hit_back | **partly**: Hitting it up close is done (azer, remorhaz, salamander, fire elemental, black pudding, balor); touching or grappling it isn't, nor a fire elemental entering someone's space (its damage, and 2014's catching fire). [M · rare] |
| Barbed Hide: hurts whoever holds the devil (or is held by it, 2024), at the start of its own turn | p. 274 | p. 262 | A line as its turn starts while someone holds it (2024: or it holds someone) | turn_start | **fixed** |
| Rust Metal, Corrode Metal | p. 343 | p. 265 | The words only |  | **missing**: A nonmagical metal weapon that hits it (or armor its touch reaches) gets no lasting -1 that destroys it at -5 (armor: at AC 10), and ammunition isn't destroyed; the 2024 oozes' Corrosive Form too. [M · rare · corroded gear] |
| Damage Transfer, 2024's Attach | p. 264, 268 | p. 279 | The words only |  | **missing**: A hit on a cloaker or rug holding someone isn't halved with the other half sent to whom it holds. [M · rare · attached] |
| Split (puddings, ochre jelly) | p. 337 | p. 265 | The words only |  | **missing**: Lightning or slashing on a black pudding or ochre jelly doesn't offer to split it in two tokens with half its hit points each, a size smaller. [M · rare · reactions] |
| Freeze, Berserk, Loathsome Limbs, hydra's heads | p. 316 | p. 333 | The words only |  | **missing**: None happens or is said when due: Freeze's 20 ft less after cold, a golem's d6 for Berserk as its turn starts, a troll's severed limbs, a hydra's heads lost and regrown (and its attacks by heads). [L · rare · trait reminders] |
| Death Burst (5 · 5), Death Throes | p. 329 | p. 307 | In a fight, a line in the turn order as it drops: who was near ticked, one button asks the players and rolls for the rest, and all of it goes back if the hit that dropped it was a miss; out of one, its words on the hit card (`core/hit_back.gd burst`) | hit_back | **fixed** |
| Parry (6 · 7): + AC against one melee hit; 2024's pirate captain's Riposte | p. 397 | p. 261 | A button on the DM's card for a hit, only when it would turn it into a miss; its reaction is used, and dice that rode on that hit go with it (`ui/hit_back.gd offer`, `_riders`) | hit_back | **fixed** |
| Redirect Attack, Protective Magic, Shield Guardian's | p. 345 | p. 290, 304, 314 | The words only |  | **missing**: No button on the hit card for a 2024 goblin boss's Redirect Attack (swap with an ally), Protective Magic (Shield, Counterspell), or a shield guardian's +2 AC (2014) and Protection (2024), nor is the reaction spent. [M · sometimes · reactions] |

## Traits at a turn's start or end, and auras

| Rule | 2014 | 2024 | In the app | Check | State |
|---|---|---|---|---|---|
| Stench, Fear Aura, Petrifying Gaze (2014), Horrific Appearance: on who starts a turn near it | p. 311, 265 | p. 287 | A line as that turn starts, "Ghast: Stench: a CON save, DC 10…", one button: a player's phone is asked, a creature's save is rolled (`core/turn_due.gd _asks`, `core/monster_saves.gd near_start`). Also a gibbering mouther's two and a chain devil's reaction. Not one that's safe from it, has it still, can't see a gaze or can't be poisoned; 2014's averted eyes are words. A gaze's Restrained is saved against once more as its next turn ends, or it's Petrified (`then`). A gaze isn't asked through a Darkness, a fog or the dark, where the table counts it (`_dark_between`) | lasting, resave, duet30_fight | **fixed** |
| Fire Aura, Heat Aura (1 · 5) | p. 270 | p. 261 | A line as its turn starts (2014) or ends (2024): who's in reach ticked, one roll for all; 2024's fire elemental sets them burning; none from an azer that's Incapacitated. Touching it: the words only | turn_start, duet_monsters | **fixed** |
| Its reminders at its turn (`core/reminders.gd`) |  |  | Its traits now come as its turn starts or ends, as a line and in the token's flash: Regeneration, fire auras, Barbed Hide, whom it can swallow, saves near it; Berserk and hydra heads are row 117's: `core/turn_due.gd`, `ui/turn_ui.gd`, :738 | turn_start | **fixed** (seen 2026-12-27) |

## Moving

| Rule | 2014 | 2024 | In the app | Check | State |
|---|---|---|---|---|---|
| Flyby (3 · 7), Agile (2): no opportunity attack | p. 385 | p. 286, 347 | No opportunity attack asked, no red stripes, unless a flier is Prone; a druid in an owl's shape too (`ui/map_view.gd slips_by`) | monsters_play, monster_magic | **fixed** |
| Nimble Escape (1 · 6), Cunning Action: Disengage or Hide as a bonus action | p. 315, 402 | p. 290 | Disengage and Hide are chips in its row on its turn. Hide rolls its Stealth (2024: DC 15) and keeps it, the DM's alone ("Hidden 17"); whoever's passive Perception is under it doesn't notice it: advantage on its next attack, which ends it, hit or miss (`core/hide.gd creature`, `ui/dm_card.gd hide_it`). Its token stays on the players' maps till the DM's eye hides it, so a player who aims at it there rolls as usual | monster_ways | **fixed** (2026-12-28) |
| Aggressive, Rampage, 2024 Charge, Leap: a move as a bonus action | p. 339, 315 | p. 289 | Dash gives the feet; the words only |  | **partly**: Dash gives the feet, with no limit: Aggressive isn't tied to going toward a foe, Rampage and Charge don't give half its Speed, and nothing offers Rampage and its attack when it's due (2014: it drops one to 0; 2024: it hurts a Bloodied one, once a day). [M · sometimes · bonus moves] |
| Spider Climb, Web Walker, Ice Walk, Earth Glide, Standing Leap, Hold Breath, Amphibious, Water Breathing, Sure-Footed | p. 304 | p. 281 | The words only | | at the table |
| Incorporeal Movement: 1d10 force if it ends inside something | p. 311 | p. 287 | The DM may drag it through. On no-go ground or in a Wall of Stone, the turn's card rolls the 1d10 force as its turn ends (`core/turn_due.gd inside`); elsewhere the map can't tell what's solid | dec30_rules | **fixed** |
| Teleport, Misty Step | p. 263 | p. 304 | `core/in_app.gd teleports_in`: in its token's menu | move | right |

## Spells and the rest

| Rule | 2014 | 2024 | In the app | Check | State |
|---|---|---|---|---|---|
| Spellcasting, Innate Spellcasting: slots, uses a day, DC, attack | p. 258 | p. 257 | Its spells a day are counted (above), and 2014's slots by level (`core/monster_slots.gd`); cast from its card or its turn, to hit or with the save ready to ask (`core/monster_cast.gd`, `ui/dm_cast.gd`); one that goes on hurting whoever is in it has its lines as turns pass, its ring and its half speed (`core/monster_zones.gd`). Its own Invisibility ends as it attacks or casts, 2024's as it deals damage too, a stat block's own by its words (`ui/dm_card.gd shown`, `core/monsters.gd shows_itself`). 2024's spells with an entry of their own, a legendary one too, are cast from the same box, with the entry's uses (`core/monster_cast.gd entry`, `legend`). A Spiritual Weapon that comes again leaves its caster where it is. The DM's own monster for both years casts by its token's rules, else the table's (`core/monsters.gd cast_year`, 2027-01-02) | monster_magic, monster_slots, monster_cast, monster_entry, monster_zones, duet30_fight, duet02_fight | **fixed** |
| Its concentration | p. 258 | p. 257 | The DM says on what ("Concentrating ›" on its card); a hit rolls its CON save, and what it held ends with it (`core/table_net.gd conc_put`, `ui/hit_card.gd _conc`) | monster_magic | **fixed** |
| Divine Eminence, Divine Aid | p. 401 | p. 278 | Eminence: a chip a slot on its turn, its dice in each melee hit till the turn ends (`ui/dm_card.gd _eminence_row`); Aid: its uses a day, a chip | monster_slots | **fixed** 2026-12-28 (casting Aid's spell: with its other spells, above) |
| Shapechanger, Shape-Shift (23 · 22) | p. 326 | p. 285 | A form is a block of its own; no way to change to it and keep the hit points. As a kind (Moonbeam, Polymorph): right | srd_kinds | **partly**: Its forms are blocks of their own; there's no way to change a token on the map to another form's block and keep its hit points, conditions and place in the fight. [M · sometimes] |
| Keen senses: advantage on Perception | p. 393 |  | `core/checks.gd keen`: two d20 on "Save or check ›" and when it Searches for someone hidden, with the trait's name; Keen Sight not while it's Blinded. Which sense a check goes by is the DM's to say. 2024's blocks have no such trait | fight_moves | **fixed** |
| Sunlight's disadvantage on Perception; 2024 all checks | p. 324 | p. 302 | `ui/dm_card.gd sun_check`: on a bright map the number it would be in sunlight is under the roll | monster_magic | **fixed** |
| Illumination | p. 265 | p. 261 | The DM gives the token a light by hand | | at the table |
| False Appearance, Mimicry, Rejuvenation, the 2024 Restorations, Immutable Form, Telepathic Bond, Siege Monster, Antimagic Susceptibility, vampire weaknesses | p. 264, 278 | p. 262 | The words only | | at the table |
| 2024's bonus actions with dice: a row of their own | | p. 257 | `ui/dm_card.gd _acts` | layer | right |

## What's left, the ones a table meets most often first

1. **The hit points a vampire gets back by its bite:** by the DM's hand. (Done 2026-12-25: a lowered hit point maximum, on a player's sheet.)
2. (Done 2026-12-26: what a failed save does with no condition of its own, Slowing Breath, a stone golem's Slow, Weakening Breath: a word like a condition's, counted on a sheet and on a creature, `core/lasting.gd`, check `lasting`. "An action or a bonus action, not both" is said as the turn starts, not blocked.)
3. A look at a basilisk or a medusa by one who averted their eyes, a creature's own disadvantage for averting them, and a mouther's d8: by hand. (Done 2026-12-26: the saves at a turn's start near a ghast, a pit fiend, a medusa. Done 2026-12-25: Regeneration, a troll that isn't dead yet, the fire auras, Barbed Hide, Swallow's and a stirge's damage.)
4. **Reactions** other than Parry (Redirect Attack, Protective Magic). (Done 2026-12-25: Parry, Heated Body for whoever hits it.)
5. (Done 2026-12-25: Death Burst and Relentless.)
6. (Done 2026-12-25: a Recharge X–Y action with no damage dice has its row, its d6 and its Used.)
7. A shape changed with its hit points kept.
8. (Done 2026-12-28: 2014's spell slots.) Sunlight is a word: the map doesn't know where the sun shines.
