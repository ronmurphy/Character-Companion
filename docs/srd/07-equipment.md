# 7. Equipment

SRD 5.1 (2014) pages 62–74; SRD 5.2.1 (2024) pages 89–103. Read 2026-12-25, both years side by side.
How a section is read, and what the states mean: [srd-reading.md](../srd-reading.md). Checks are the names
`tests/all.sh` takes. The weapon, armor and gear rows were compared with `core/srd_items.gd` by a script. A sheet
imported from D&D Beyond brings its own numbers; these tables are for what the app adds itself (made characters,
Add an item, loot). `equipment` is this section's own. 2024's Attunement and wearing magic items (p. 102–103) go with section 13.

## Coins, selling, trade

| Rule | 2014 | 2024 | In the app | Check | State |
|---|---|---|---|---|---|
| What each coin is worth | p. 62 | p. 89 | `core/play.gd COIN_CP`, `pay` | unit | right |
| Fifty coins weigh a pound | p. 62 | p. 89 | `core/engine.gd carrying`, counted when the sheet or the table says so | srd_fixes2 | right |
| Equipment sells for half; gems, art and trade goods for all of it | p. 62 | p. 89 | `core/srd_items.gd sells_for`: Sell one on the item's card, half its price, a gem ("Pearl (100 gp)") all of it; ammunition and what the list has no price for: by hand | gear_in_use | **fixed** |
| Trade goods' prices | p. 72 | | None | | at the table |

## Armor

| Rule | 2014 | 2024 | In the app | Check | State |
|---|---|---|---|---|---|
| The table: AC, Strength, Stealth, weight, price (13 rows) | p. 63–64 | p. 92 | `core/srd_items.gd ARMOR`: all equal | item_rules | right |
| Light, medium (DEX to 2), heavy (no DEX, a negative one neither) | p. 63 | p. 92 | `core/engine.gd compute` | item_rules | right |
| Too little Strength: 10 ft slower | p. 63 | p. 92 | `core/engine.gd compute` | item_rules, srd_fixes | right |
| Stealth at disadvantage | p. 63 | p. 92 | `core/engine.gd compute` (skills) | item_rules | right |
| Worn untrained: disadvantage with STR and DEX, no spells | p. 62 | p. 92 | `core/item_rules.gd untrained`, `core/play.gd d20_effects`, `ui/sheet.gd _no_casting` | item_rules, srd_saves | right |
| An untrained shield: 2014 as armor; 2024 no AC | p. 62 | p. 92 | `core/item_rules.gd untrained`, `core/engine.gd compute` | item_rules | right |
| One suit, one shield | p. 63 | p. 92 | `core/play.gd set_equipped` | srd_fixes | right |
| Don and doff: 1, 5, 10 minutes; 1, 1, 5 minutes; a shield an action | p. 64 | p. 92 | In a fight Gear asks first (`ui/sheet.gd _don`, `core/don.gd`): a shield with your action, or a reminder on your next turn; armor when the fight is over. A second shield: the one held comes off first, an action each. 2014's help (half the time, taking it off) is said. Outside a fight: one tap | don | **fixed** |
| A shield takes a hand (not with a Two-Handed weapon) | p. 63, 65 | p. 90 | A Versatile weapon goes to one hand; a Two-Handed one says "two hands · shield" on its line and its roll (`core/engine.gd` handsNo); the shield is the player's to put away | gear_in_use | **fixed** |

## Weapons

| Rule | 2014 | 2024 | In the app | Check | State |
|---|---|---|---|---|---|
| The table, 2014 (37 rows) | p. 65–66 | | `core/srd_items.gd WEAPONS`: all equal | | right, no check |
| The table, 2024 (38 rows) | | p. 91 | `core/srd_items.gd WEAPONS_2024` for the Lance, Trident, War Pick and Warhammer, magic ones, loot and a 2024 PDF too. One already on a sheet keeps its old numbers until it's added again | equipment | **fixed** |
| The Net | p. 66 | p. 95, 98 | 2024's is gear, thrown with a save (`core/srd_items.gd GEAR_2024`); one already on a sheet as a weapon still works. No damage in either year ("—") | equipment | **fixed** |
| Proficiency adds the bonus | p. 64 | p. 89 | `core/engine.gd _weapon_proficient`: "hand-crossbow" and "crossbow-hand" are one weapon | srd_fixes, equipment | **fixed** |
| Ammunition: one a shot; half back after the fight | p. 64 | p. 89 | `core/ammo.gd`, when the DM counts it | ammo | right |
| Finesse: STR or DEX | p. 64 | p. 89 | `core/engine.gd compute`: the better one, a Dart's too | equipment | **fixed** |
| Heavy: 2014 Small creatures; 2024 STR or DEX 13 | p. 65 | p. 89 | `core/engine.gd compute` | srd_fixes2 | right |
| Light: the other weapon as a bonus action, no modifier to damage | p. 65 | p. 89 | `core/bonus.gd`, `ui/turn_ui.gd _offhand_list`. "A different" one: the only one you swung gets a word on its line, never refused (`_same_hand`, 2027-01-02) | bonus, bonus_ui, duet02_fight | **fixed** |
| Light, 2024: any Light weapon, a Hand Crossbow too | | p. 89 | `core/engine.gd compute` (offhand), `core/bonus.gd` | equipment | **fixed** |
| Loading: one shot an action | p. 65 | p. 90 | `ui/sheet.gd _loading_block`: one from each weapon, two of a kind two | equipment | **fixed** |
| Range: disadvantage past normal, none past long | p. 65 | p. 90 | `ui/sheet.gd _target_fx`, `ui/target_pick.gd`, `ui/dm_card.gd` | bonus_ui | right |
| Reach: 5 ft more | p. 65 | p. 90 | `ui/target_pick.gd attack_reach`, `ui/map_view.gd` | bonus_ui | right |
| Thrown: the melee ability | p. 65 | p. 90 | `core/engine.gd compute` | srd_fixes2 | right |
| Versatile: the bigger die in two hands | p. 65 | p. 90 | `core/engine.gd compute`, `state.hands` | srd_fixes2 | right |
| The Lance, 2014: disadvantage within 5 ft; two hands on foot | p. 65 | | Disadvantage within 5 ft, by itself with a target (`ui/sheet.gd _target_fx`); on foot with a shield the same words as a Two-Handed one | gear_in_use | **fixed** |
| Improvised weapons: 1d4, thrown 20/60 | p. 65 | p. 90 | "Improvised Weapon" in Add an item (`core/srd_items.gd WEAPONS`): equipped, it's an attack; no row by itself | gear_in_use | **fixed** |
| Silvered weapons: 100 gp | p. 65 | | No way to mark one; the DM decides (`core/monsters.gd after_defences`) | | at the table |

## Weapon mastery (2024)

| Rule | 2014 | 2024 | In the app | Check | State |
|---|---|---|---|---|---|
| Each weapon's property (38) | | p. 91 | `core/srd_items.gd MASTERY`: all equal | mastery | right |
| Cleave, Graze, Nick, Push, Sap, Slow, Topple, Vex | | p. 90 | `core/mastery.gd`, `ui/hit_card.gd _mast_apply`, `core/fight.gd mast_put`. Slow's own 10 ft don't add up; another thing's 10 ft do (`core/fight.gd slows`) | mastery, duet_options | **fixed** |

## Tools

| Rule | 2014 | 2024 | In the app | Check | State |
|---|---|---|---|---|---|
| The table: price and weight | p. 70 | p. 93–94 | `core/srd_items.gd GEAR`: all equal | | right, no check |
| Proficiency on the check; 2024 advantage with the skill too | p. 70 | p. 93 | `core/checks.gd player_bonus`; the tool's card (`ui/sheet.gd _tool_card`, from Training on the Skills tab) and the DM's call (`ui/save_call.gd`) | skill_tools | **fixed** |
| 2024: each tool's ability, what Utilize does and its DC |  | p. 93–94 | `core/tool_use.gd`, on the tool's card, each with its DC; in a fight it takes the action | skill_tools | **fixed** |
| 2024: what each tool crafts |  | p. 93–94 | `core/tool_use.gd`: "Makes: …" on the tool's card (making it: the Crafting row) | skill_tools | **fixed** |

## Adventuring gear

| Rule | 2014 | 2024 | In the app | Check | State |
|---|---|---|---|---|---|
| The table: price and weight | p. 69 | p. 95–96 | `core/srd_items.gd GEAR`, with 2024's one Rope (`GEAR_2024`) | equipment | **fixed** |
| Packs: price, weight, contents | p. 70 | p. 96–99 | `core/srd_items.gd PACKS`: right in words | unit | right |
| What's in a pack, used | p. 70 | p. 96–99 | `core/srd_items.gd PACK_ITEMS`, `core/play.gd add_pack`: a pack comes as its container and its things, weighing the same in all. One that's a single item (from before, or D&D Beyond's) has Unpack on its page | equipment | **fixed** |
| Containers: how much they hold | p. 69–70 | p. 96–99 | In the item's words; not counted | | at the table |
| Acid, Alchemist's Fire, Holy Water, Oil, Net, 2024: in place of one attack, a DEX save | | p. 94, 97–98 | `core/gear_use.gd`, `ui/turn_ui.gd _gear_do` | bonus_ui, equipment | right |
| The same, 2014: an action | p. 66–68 | | `ui/turn_ui.gd _gear_do`, `ui/sheet.gd rail_attack` ("Throw"): the action. The Net's own row too, but as Haste's one attack it's only that | equipment | **fixed** |
| The same, 2014: a ranged attack roll | p. 66–68 | | `core/gear_use.gd attack_of`: disadvantage as any ranged attack's (an enemy beside you, the target's conditions, a Net past 5 ft) | equipment | **fixed** |
| Alchemist's Fire: 2014 1d4 at the start of its turns; 2024 1d4 and burning | p. 66 | p. 94 | 2014: a hit sets it burning, no damage at once; 2024: 1d4 and burning on a failed save. Then a line on each of its turns (`core/turn_harm.gd`, `ui/turn_due.gd`), till it's put out; a creature's DC 10 DEX check counts its conditions | turn_start, moves | **fixed** |
| Holy Water: only fiends and undead | p. 67 | p. 97 | `ui/hit_card.gd player_attack`: on another creature it hits, no damage; the DM's card says why, the players see "no effect" | equipment | **fixed** |
| Holy Water, 2024: 2d8 | | p. 97 | `core/srd_items.gd use_of`, by the character's year | equipment | **fixed** |
| Net: Restrained until freed | p. 65 | p. 98 | Put on by the hit, or 2024's failed save (`core/gear_use.gd on_hit`); not on a Huge or (2014) formless creature; its DC 10 in words | gear_in_use, bonus_ui | **fixed** |
| Healer's Kit: stabilizes, no check | p. 67 | p. 97 | `ui/turn_ui.gd _kit_use`: it asks who, within 5 ft, and they're Stable | equipment | **fixed** |
| Healer's Kit: ten uses | p. 67 | p. 97 | Every kit: one added here has ten, one that came with no count gets them at its first use; an empty one isn't offered | equipment | **fixed** |
| Ball Bearings, Caltrops, Hunting Trap | p. 67 | p. 96–98 | `core/gear_use.gd`: the words, the action; the DM rolls the saves | bonus_ui | right |
| Antitoxin: 2014 an action, 2024 a bonus action; an hour of advantage | p. 66 | p. 96 | In play for its hour; picked by itself on a save against poison (`core/play.gd poison_adv`) | gear_in_use, bonus_ui | **fixed** |
| Basic Poison: 2014 an action, a DC 10 save or 1d4; 2024 a bonus action, 1d4 more | p. 68 | p. 99 | Use one asks which weapon; on it for a minute; a hit sends the save (2014) or the 1d4 (2024) to the DM's card (`ui/sheet.gd _coat`) | gear_in_use | **fixed** |
| Potion of Healing: 2d4 + 2; 2014 an action, 2024 a bonus action; to another within 5 ft | p. 68 | p. 99 | `core/bonus.gd`, `core/srd_items.gd USES` | bonus | right |
| Torch, Candle, Lamp, Hooded Lantern: how far | p. 67–68 | p. 96, 98, 100 | `core/walls.gd LIGHTS` | unit | right |
| Bullseye Lantern: a 60 ft cone, 60 more dim | p. 68 | p. 98 | A hooded lantern's circle, 30 and 30 | unit | **partly**: A bullseye lantern is lit as a circle of 30 ft and 30 dim; needs a cone of light, 60 and 60 more dim, that points somewhere. [M · rare · light] |
| Hooded Lantern: the hood down, 5 ft dim | p. 68 | p. 98 | A light of its own in the Light list; the action or bonus action isn't taken from the turn | gear_in_use | **fixed** |
| Lighting one: 2014 an action; 2024 a bonus action | p. 68 | p. 100 | `ui/light_pick.gd takes`: on your turn it spends the action or the bonus action; nobody is asked for the Tinderbox itself | gear_in_use | **fixed** |
| A torch lasts an hour, a flask of oil 6 | p. 68 | p. 99–100 | By the DM's game clock (`core/gear_use.gd light_on`): the torch or the flask is used up, one put out keeps what's left | gear_in_use | **fixed** |
| A burning torch as a weapon: 1 fire | p. 68 | p. 100 | An attack while it's lit, 1 fire (`core/engine.gd`) | gear_in_use | **fixed** |
| Rations: used up one a day | p. 68 | p. 99 | `Use 1`, free in a fight | bonus_ui | right |
| Focuses and the Component Pouch | p. 66–67 | p. 96–97 | `core/materials.gd` | materials | right |
| 2024 Chain, Manacles, Rope: bind a held creature, the DCs to escape |  | p. 96, 98–99 | None; not in Use an object |  | **missing**: Use an object on a held, Incapacitated or Restrained creature: the check to bind it, Restrained, and the DCs to escape or burst it. [M · sometimes] |
| Crowbar, Ram, Climber's Kit, Magnifying Glass; 2024 Book and Map + 5, Costume, Perfume, Pole, Grappling Hook, Blanket, Bedroll | p. 67–68 | p. 96–99 | The Map's note only; a roll takes advantage by hand | | at the table |
| 2024 Spell Scroll, cantrip and level 1: DC 13, + 5 | | p. 99 | `core/item_spells.gd SCROLL` | | right, no check |

## Carrying

| Rule | 2014 | 2024 | In the app | Check | State |
|---|---|---|---|---|---|
| What everything weighs, bags in bags | p. 69–70 | p. 95 | `core/engine.gd counted_weight` | unit | right |
| Too much carried (the rule itself: section 8) | | | `core/engine.gd carrying` | srd_fixes2, srd_origins | right |

## Mounts, vehicles, living, crafting

| Rule | 2014 | 2024 | In the app | Check | State |
|---|---|---|---|---|---|
| Mounts: price, speed, what they carry | p. 71–72 | p. 100 | None |  | **missing**: No mounts in the item list: price, speed and what each carries. [S · rare · mounts] |
| Barding: four times the price, twice the weight | p. 71 | p. 100 | None |  | **missing**: No barding to add: an armor at four times its price and twice its weight. [S · rare · mounts] |
| Tack and drawn vehicles | p. 72 | p. 100 | Three saddles; no pack saddle, saddlebags, bit and bridle, cart, wagon or feed |  | **partly**: Three saddles only: add the pack saddle, saddlebags, bit and bridle, feed, stabling, carts, wagon and the rest. [S · rare · mounts] |
| A Military Saddle: advantage to stay mounted | p. 71 | p. 100 | None | | at the table |
| Ships; 2024 crew, HP, repairs | p. 72 | p. 100–101 | None | | at the table |
| Lifestyle, food, lodging, hirelings, services | p. 72–74 | p. 101–102 | None | | at the table |
| A caster hired: 2024 prices by level | p. 74 | p. 102 | None | | at the table |
| Crafting: half the price, a day for each 10 gp |  | p. 103 | None |  | **missing**: 2024: make an item for half its price, a day for each 10 gp, by the clock, with the tool's proficiency. [M · sometimes · crafting] |
| Brewing a Potion of Healing: 25 gp, a day |  | p. 103 | None |  | **missing**: 2024: a Herbalism Kit's proficiency, 25 gp and a day make a Potion of Healing. [S · sometimes · crafting] |
| Scribing a scroll: days and gp by level |  | p. 103 | None |  | **missing**: 2024: a prepared spell written as a scroll: Arcana or the supplies, days and gp by its level. [S · sometimes · crafting] |

## What's left, the ones a table meets most often first

1. (Done 2026-12-25: armor and shields take their time in a fight, `core/don.gd`.)
2. (Done 2026-12-25: Alchemist's Fire keeps burning.)
3. **Light**: a Bullseye Lantern lights a circle, not a cone (a light on the map has no direction); lighting one takes no
   action.
4. 2024's Chain, Manacles and Rope to bind someone. (Done 2026-12-28: each tool's ability, Utilize and DC.)
5. Outside a fight a Healer's Kit only counts a use: nobody is asked.
6. Crafting, brewing and scribing; mounts, barding, carts and feed.
