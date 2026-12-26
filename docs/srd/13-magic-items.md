# 13. Magic items: the rules, the list, A to Z, sentient items, the artifact

SRD 5.1 (2014) pages 206–253; SRD 5.2.1 (2024) pages 204–253, and pages 102–103 (attunement, wearing, scribing), which section 7
left for here. Read 2026-12-25 in three parts, both years side by side; the fixes the same day. How a section is read, and what the
states mean: [srd-reading.md](../srd-reading.md). Checks are the names `tests/all.sh` takes; `magic_items` and `item_powers` are this section's own.

## The rules

| Rule | 2014 | 2024 | In the app | Check | State |
|---|---|---|---|---|---|
| Attunement: without it only the item's nonmagical benefits | p. 206 | p. 102 | `core/engine.gd active_modifiers`, its + N in the attacks; `core/item_rules.gd wearing`, `riders` | item_rules | right |
| Three at most | p. 206 | p. 102 | `core/play.gd set_attuned`, `attune_max` | item_rules | right |
| Never two copies of one item | p. 206 | p. 102 | `core/play.gd set_attuned`, `copy_attuned`: a second one is refused, and it says why. The same item is the same full name, "+1" included | magic_items | **fixed** |
| Who may: a class, a spellcaster, a dwarf | p. 206 | p. 205 | In the suggestion's line only; the item keeps yes or no, and anyone attunes | | **missing** |
| A short rest to attune | p. 206 | p. 102 | One tap. In a fight the app says it takes a short rest, "the DM may let it count now" | | at the table |
| It ends: 100 ft for a day, someone else attunes | p. 206 | p. 102–103 | By hand | | at the table |
| It ends when you die | p. 206 | p. 102 | `core/play.gd revive` | revive | right |
| You can't end a cursed item's | p. 206 | p. 103, 206 | The Armor of Vulnerability's curse stays until "Curse lifted" (`core/play.gd lift_curse`); the others' attunement ends with a tap | magic_items | **partly** |
| Worn or wielded for its magic | p. 206 | p. 103 | Modifiers want it equipped; `core/item_spells.gd options` never asks, so an unworn Circlet of Blasting or Cape of the Mountebank casts | item_rules | **partly** |
| One of a kind: one armor (and one shield) | p. 206 | p. 103 | `core/play.gd set_equipped` | srd_fixes | right |
| One of a kind: boots, gloves, bracers, hat, cloak | p. 206 | p. 103 | Any number counts; "you can make exceptions" | | at the table |
| Pairs worn together; fit; odd anatomy | p. 206 | p. 103, 205 | |  | at the table |
| A magic item's action isn't Use an Object (2014 Fast Hands) | p. 207 | | The app has no button for Fast Hands, so nothing breaks it | | at the table |
| Command words, not in silence | p. 207 | p. 206 | |  | at the table |
| Potions: a bonus action to drink | | p. 204 | `core/bonus.gd options`, `core/gear_use.gd turn_of` | bonus, item_play | right |
| Potions: or to give another creature | | p. 204 | Healing ones, within 5 ft; one that lasts is "for you only" (`core/bonus.gd`) | bonus | **partly** |
| Oils: applied, in the time they say | p. 207 | p. 204 | Apply on the item's card; not in the fight's lists | item_play | right |
| Mixing potions, d100 | | p. 204 | |  | at the table |
| Used up when used; an item a charge short does nothing | p. 207 | p. 206 | `core/srd_items.gd is_consumable`, `core/item_spells.gd spend` | item_play | right |
| Spells from items: no slot, no components, lowest level, concentration kept | p. 207 | p. 206 | `core/item_spells.gd spell_entry`, `core/materials.gd`, `ui/sheet.gd _cast` | item_play, materials | right |
| No spellcasting ability: + 0, and the proficiency bonus | p. 207 | p. 206 | `core/item_spells.gd spell_entry`: + 0, not Charisma | magic_items | **fixed** |
| Charges: counted, back at dawn by the item's dice | p. 207 | p. 206 | `core/play.gd recharge_items` on a long rest | hp_rest | right |
| Scrolls: only a spell on your list | p. 242 | p. 244 | `core/item_spells.gd scroll_class` | item_play | right |
| Scrolls: the level's DC and attack bonus, 0 to 9 | p. 242 | p. 244 | `SCROLL`, all ten rows the same as both tables | item_play | right |
| Scrolls: too high a level, a check of 10 + its level | p. 242 | p. 244 | `ui/sheet.gd cast_from_item` | | right, no check |
| Scrolls: the spell's own casting time | p. 242 | p. 244 | Cast, and Gear's "Use one" too (`core/gear_use.gd turn_of`) | item_play, magic_items | **fixed** |
| Ammunition from a magic weapon is magical | | p. 205 | `core/engine.gd` ("stuff") | | right, no check |
| Rods, staffs and wands as an arcane focus | | p. 204–205 | `core/materials.gd _is_focus` | materials | right |
| A staff is a Quarterstaff too | | p. 205 | Not Charming, Fire, Frost, Healing, Swarming Insects, Python, Withering: no base weapon, no attack | 2014 the staffs that say so (Charming and Withering joined them), 2024 every staff: `core/srd_items.gd _fixed`. A staff already on a sheet: add it again | item_powers | **fixed** |
| Values by rarity (100 to 200,000 gp) | | p. 206 | None | | **missing** |
| Crafting: tools, days, cost; helpers | | p. 206–207 | None | | **missing** |
| Scribing scrolls, brewing | | p. 103 | None (section 7) | | **missing** |
| Curses: Identify doesn't show them | | p. 206 | The item's whole text, curse too, is on its card at once | | at the table |
| Identifying: the spell, a short rest, a taste | | p. 102 | |  | at the table |
| Resilience; artifacts | | p. 206 | |  | at the table |
| Charges spent on a power that isn't a spell, on an item that has spells too | p. 237–248 | p. 238–247 | `core/item_spells.gd power`, a Use on the item's card (`ui/sheet.gd _item_build`): Shooting Stars, Swarming Insects, the Woodlands, 2014's Power, Binding, Fear and Cube of Force. The charge only: what the power does is the text | magic_items | **fixed** |

## The list (`data/srd_magic_items.json`, put right as it loads by `core/srd_items.gd _fixed`)

Every item's name, type, rarity, attunement and text was set beside both PDFs by a script, one column at a time. An item already in
a character's gear keeps the rarity, attunement and text it was added with.

| What | 2014 | 2024 | In the app | Check | State |
|---|---|---|---|---|---|
| Every item is there | p. 207–253 | p. 209–253 | `core/srd_items.gd MISSING`, `IOUNS_2024`: 2014's Berserker Axe; 2024's fourteen Ioun Stones and fifteen more items | magic_items | **fixed** |
| Their texts | p. 207–253 | p. 209–253 | The Spell Scroll's, both years; 2024's Donjon card, the giant fly's 19 hit points, the Obsidian Steed's name. The rest is the book's, word for word | magic_items | **fixed** |
| 2014 Deck of Many Things: the avatar's stat block | p. 218 | | The text stops before it | | **partly** |
| Rarity | p. 207–253 | p. 209–253 | `_fixed`: 2024's armor + 1, + 2, + 3 and Potion of Healing; 2014's Ioun Stone of Agility, Staffs of Swarming Insects and the Python | magic_items | **fixed** |
| Rarity, 2024's Horn of Valhalla | | p. 226 | One legendary row (rare to legendary by its metal) | | **partly** |
| Which weapons | p. 211–248 | p. 213–250 | 2024: Dragon Slayer any simple or martial weapon, Defender and Flame Tongue only melee ones. 2014: "any sword" is the Scimitar too; Sharpness and Vorpal no Shortsword | magic_items | **fixed** |
| Attunement | p. 207–253 | p. 209–253 | None for 2024's Ring of Resistance, 2014's Ebony Fly and silver Horn of Valhalla | magic_items, srd_fixes | **fixed** |
| Attunement, 2024's Holy Avenger: by a paladin | | p. 226 | It says only that it needs it | | **partly** |

2024's attunement that the to-do list was unsure of: the book asks for it on the Broom of Flying (p. 214) and the Cloak of the Manta
Ray (p. 216), not on the Eyes of the Eagle (p. 221). The app has all three right.

## The items in play, A to Z

"Text" or "words only": the card shows the rules, and nothing is counted, rolled or sent. Where both years do the same, one row. A row
that starts with "…" goes on with the item above it. `SWITCHES` and `POTIONS` are in `core/item_play.gd`, `WORN` and `RIDERS` in
`core/item_rules.gd`, `SPELLS` in `core/item_spells.gd`; `mods` is what the list's own entry gives.

| Item | 2014 | 2024 | What the app does | Check | State |
|---|---|---|---|---|---|
| Adamantine Armor | p. 207 | p. 209 | A critical hit is a normal one (`item_rules.gd against_you`), a trap's from "Hurt or heal" too | layer, duet_monsters | right |
| Ammunition, + 1 to + 3 | p. 207 | p. 209 | A row under the bow picks it before the shot, and it stays picked: its bonus to hit and to damage, a magic hit, one fewer each shot: `core/ammo.gd` | item_hit | **fixed** |
| Amulet of Health | p. 207 | p. 209 | CON 19, hit points, saves | item_rules | right |
| Amulet of Proof against Detection | p. 207 | p. 209 | Text | | at the table |
| Amulet of the Planes | p. 207 | p. 209 | Casts Plane Shift; the DC 15 check is a note | item_play | **partly** |
| Animated Shield | p. 208 | p. 209 | On for 10 rounds, a bonus action; the hands are free while it hovers (`core/engine.gd compute`) | item_play, item_powers | **fixed** |
| Apparatus of the Crab | p. 208 | p. 210 | Text | | at the table |
| Armor, + N | p. 208 | p. 210 | AC | item_rules | right |
| Armor of Invulnerability: the resistance | p. 208 | p. 210 | By year | item_rules | right |
| … its 10 minutes of immunity | p. 208 | p. 210 | Text | | **missing** |
| Armor of Resistance | p. 208 | p. 210 | The DM's type | item_rules | right |
| Armor of Vulnerability | p. 209 | p. 211 | `core/item_rules.gd curses`, `core/play.gd lift_curse`: the two vulnerabilities stay, worn or not, attuned or not, until "Curse lifted" on its card (Remove Curse or the like), which ends the attunement too | item_rules, magic_items | **fixed** |
| Arrow, Ammunition of Slaying | p. 209 | p. 209 | The same row; once it did damage to one of its kind: 6d10 (2014 piercing, 2024 force), half on a CON save, DC 17. On another kind the DM's card says "No effect" | item_hit | **fixed** |
| Arrow-Catching Shield: + 2 against ranged attacks | p. 209 | p. 211 | `against_you` | layer | right |
| … the reaction | p. 209 | p. 211 | Text | | at the table |
| Bag of Beans, of Devouring | p. 209–210 | p. 211–212 | Text | | at the table |
| Bag of Holding: weighs 15 lb (2024 5), whatever is in it | p. 210 | p. 212 | Yes; its 500 lb isn't checked | item_rules | right |
| Bag of Tricks | p. 210 | p. 212 | Text: no roll, no beast on the map, no count of three | | **missing** |
| Bead of Force | p. 211 | p. 212 | Used up; no save, no 5d4 | | **missing** |
| Bead of Nourishment | | p. 213 | In the list now, its text | | at the table |
| Belt of Dwarvenkind | p. 211 | p. 213 | CON to 20, darkvision, poison. 2014's Dwarvish isn't added; 2024's advantage is "to avoid or end Poisoned", the app says "against poison" | item_rules | **partly** |
| Belts of Giant Strength | p. 211 | p. 213 | 21, 23, 25, 27, 29 | item_rules | right |
| Berserker Axe: + 1, a hit point a level | p. 211 | p. 213 | Both years (2014's three axes were missing) | item_rules, magic_items | **fixed** |
| … the curse: disadvantage with other weapons, DC 15 or berserk | p. 211 | p. 213 | Text | | **missing** |
| Boots of Elvenkind | p. 212 | p. 213 | Advantage on Stealth | item_rules | right |
| Boots of Levitation | p. 212 | p. 213 | Levitate on you, at will | item_play | right |
| Boots of Speed | p. 212 | p. 214 | Speed doubled, opportunity attacks; the 10 minutes in all aren't counted | item_play | **partly** |
| Boots of Striding and Springing | p. 212 | p. 214 | Speed 30, never slowed; the jump with the sheet's speeds (`core/play.gd jumps`) | item_rules, moves | right |
| Boots of the Winterlands | p. 212 | p. 214 | Cold resistance; ice is the DM's | item_rules | right |
| Bowl, Brazier, Censer: an elemental | p. 212–213 | p. 214–215 | Text: nothing on the map, no once a dawn | | **missing** |
| Bracers of Archery | p. 212 | p. 214 | Proficiency, + 2 damage | item_rules | right |
| Bracers of Defense | p. 212 | p. 214 | + 2 with no armor and no shield | item_rules | right |
| Brooch of Shielding: resists force | p. 212 | p. 214 | Yes | item_rules | right |
| … no damage from Magic Missile | p. 212 | p. 214 | None (`core/table_net.gd take_hit`) | magic_items | **fixed** |
| Broom of Flying | p. 213 | p. 214 | Fly 50; the 30 when loaded is text | item_play | right |
| Candle of Invocation | p. 213 | p. 214 | Gate again and again (the candle is never used up); no advantage in its light, no free level 1 spells; "Use one" burns a whole one | item_play | **partly** |
| Cape of the Mountebank | p. 213 | p. 215 | Dimension Door, once a dawn; from the pack too | item_play | **partly** |
| Carpet of Flying | p. 213 | p. 215 | Text: no fly speed, no size to pick | | **missing** |
| Chime of Opening | p. 213 | p. 215 | Ten uses; 2024 casts Knock | item_play | right |
| Circlet of Blasting | p. 214 | p. 215 | Scorching Ray, + 5, once a dawn; from the pack too | item_play | **partly** |
| Cloak of Arachnida | p. 214 | p. 215 | Resistance, climb, Web DC 13 once a dawn | item_play | right |
| Cloak of Displacement | p. 214 | p. 215 | Disadvantage, off after damage. 2024 is off only at Speed 0; the app also stops it while Incapacitated or Stunned | layer | **partly** |
| Cloak of Elvenkind: Stealth | p. 214 | p. 215 | Yes | item_rules | right |
| … disadvantage to see you | p. 214 | p. 215 | Text | | at the table |
| Cloak of Invisibility: a charge, an hour | | p. 215 | `SWITCHES`; it was missing from the list | magic_items | **fixed** |
| Cloak of Protection | p. 214 | p. 216 | + 1 AC and saves | item_rules | right |
| Cloak of the Bat | p. 214 | p. 216 | Stealth, fly 40, Polymorph once a dawn | item_play | right |
| Cloak of the Manta Ray | p. 214 | p. 216 | Swim 60 | item_rules | right |
| Crystal Balls, all four | p. 214–215 | p. 216 | Scrying, Detect Thoughts, Suggestion, DC 17 | item_play | right |
| Cube of Force | p. 215 | p. 216 | 2024: its six spells and charges. 2014: its card's Use takes the face's 1 to 5 charges; the barrier, and what drains more, is text | item_play, magic_items | **partly** |
| Cubic Gate | p. 215 | p. 216 | Gate, Plane Shift, 3 charges | item_play | right |
| Dagger of Venom: + 1 | p. 215 | p. 216 | Yes | | right, no check |
| … the poison, DC 15, 2d10, once a dawn | p. 215 | p. 216 | Text | | **missing** |
| Dancing Sword | p. 215 | p. 217 | In the Bonus list: an attack out to 35 ft (`core/bonus.gd`). It isn't on the map, and its fourth attack, when it comes back, isn't counted: tossing it again attacks too | item_powers | **fixed** |
| Decanter of Endless Water | p. 216 | p. 217 | Text | | at the table |
| Decks | p. 216–218 | p. 217 | Text | | at the table |
| Defender: + 3 | p. 218 | p. 218 | Yes, attuned | item_rules | right |
| … moving the bonus to AC | p. 218 | p. 218 | Text | | **missing** |
| Demon Armor: + 1, claws 1d8 + 1, Abyssal | p. 218 | p. 218 | Yes, all twelve of 2024's | item_rules | right |
| … the curse: disadvantage on demons | p. 218 | p. 218 | Text | | **missing** |
| Dimensional Shackles | p. 219 | p. 218 | Text | | at the table |
| Dragon Orb | | p. 218 | Its five spells, 7 charges; the save to control it is a note | item_play | right |
| Dragon Scale Mail | p. 219 | p. 218–219 | + 1, resistance by the dragon, the save as a reminder by year | item_rules | right |
| Dragon Slayer: + 3d6 on dragons | p. 219 | p. 219 | 2024's is any simple or martial weapon now, + 1 too; 2014's has the Scimitar | item_rules, magic_items | **fixed** |
| Dust of Disappearance | p. 219 | p. 219 | Used up, nobody turns invisible. In 2024 it takes no action in a fight | item_rules | **partly** |
| Dust of Dryness, Sneezing and Choking | p. 219 | p. 219 | Used up; the saves are the DM's | item_rules | at the table |
| Dwarven Plate | p. 220 | p. 219 | + 2 AC | | right, no check |
| Dwarven Thrower | p. 220 | p. 219 | + 3, thrown 20/60. Past its reach the 1d8 (2d8 on a giant) goes with the damage; next to you it's "if thrown". Anyone attunes | item_rules, item_powers | **fixed** |
| Efficient Quiver | p. 220 | p. 219 | Text; it holds nothing | | at the table |
| Efreeti Bottle, Eversmoking Bottle | p. 220 | p. 220 | Text | | at the table |
| Elemental Gem | p. 220 | p. 220 | Text: no elemental, no "Use one" | | **missing** |
| Elixir of Health: ends Blinded, Deafened, Paralyzed, Poisoned | | p. 220 | In the list now, its text; the conditions by hand | | **missing** |
| Elven Chain | p. 220 | p. 220 | + 1, no training needed | item_rules | right |
| Energy Bow: + 1, Force damage, no ammunition | | p. 220 | Yes; it was missing from the list | magic_items | **fixed** |
| … its three special arrows | | p. 220 | Text | | **missing** |
| Eyes of Charming | p. 220 | p. 221 | Charm Person DC 13, 3 charges; 2024 more charges, higher level | item_play | right |
| Eyes of Minute Seeing | p. 221 | p. 221 | Text | | at the table |
| Eyes of the Eagle | p. 221 | p. 221 | Advantage on Perception. Attunement: 2014 yes, 2024 no, as the app has it | item_rules | right |
| Feather Tokens (the whip: + 9, 1d6 + 5 force) | p. 221 | p. 221 | Used up one at a time; the rest is words | | at the table |
| Figurine, Silver Raven: Animal Messenger | p. 222–223 | p. 222 | `core/item_spells.gd` | item_play | right |
| Figurine, Obsidian Steed | p. 222 | p. 222 | 2024's was "Obsidian Stead" | magic_items | **fixed** |
| Figurines of Wondrous Power: what they become, how long, how long until again | p. 221–223 | p. 221–222 | The words; the creatures are the DM's (`data/srd_monsters.json`), but for the giant fly, in neither year's monsters nor, in 2014, in the item's text | | **partly** |
| Flame Tongue: lit with a bonus action, + 2d6 fire | p. 223 | p. 223 | `core/item_play.gd SWITCHES`, `core/item_rules.gd RIDERS` | item_play, riders | right |
| Flame Tongue, its light (40 ft and 40 more) | p. 223 | p. 223 | The words only: not a light on the map | | **missing** |
| Folding Boat, Horseshoes (both), Immovable Rod | p. 223, 226 | p. 223, 226–227 | |  | at the table |
| Frost Brand: + 1d6 cold, resistance to fire | p. 223 | p. 223 | `RIDERS`, `WORN` | | right, no check |
| Frost Brand: light in the cold, puts out flames | p. 223 | p. 223 | |  | at the table |
| Gauntlets of Ogre Power: Strength 19 | p. 223 | p. 223 | `mods`, `core/engine.gd _scores` | | right, no check |
| Gem of Brightness: 50 charges; the light; a beam and a cone, CON DC 15 or Blinded | p. 223 | p. 223 | The charges, yes; no save goes to the DM, no light on the map | | **partly** |
| Gem of Seeing: a charge, truesight 120 ft, 10 minutes | p. 223 | p. 223 | `SWITCHES` | item_play | right |
| Giant Slayer: + 1; a giant takes 2d6 more, STR DC 15 or Prone | p. 224 | p. 223 | `RIDERS`; the save is said on the hit | riders | right |
| Glamoured Studded Leather: + 1 AC; it looks like what you want | p. 224 | p. 223–224 | `mods`; the looks at the table | | right, no check |
| Gloves of Missile Snaring: a reaction, 1d10 + DEX off a ranged hit | p. 224 | p. 224 | On the hit's card (`core/reactions.gd for_hit`): a ranged or thrown weapon's hit | item_powers | **fixed** |
| Gloves of Swimming and Climbing: the speeds | p. 224 | p. 224 | 2024's speeds, yes; 2014's "no extra movement" at the table | item_rules | right |
| Gloves of Swimming and Climbing: + 5 to Athletics to climb or swim | p. 224 | p. 224 | The words only | | **missing** |
| Gloves of Thievery: + 5 to Sleight of Hand | | p. 224 | `WORN`; it was missing from the list | magic_items | **fixed** |
| Goggles of Night: darkvision 60 ft, or 60 more | p. 224 | p. 224 | `WORN` | item_rules | right |
| Hammer of Thunderbolts: + 1 | p. 224 | p. 224 | 2014's without attunement now (`core/engine.gd`) | magic_items | **fixed** |
| Hammer of Thunderbolts, Giant's Bane: + 4 Strength (30 at most); on a 20 a giant, CON DC 17 or dead | p. 224 | p. 224 | The words only | | **missing** |
| Hammer of Thunderbolts, a charge to throw it 20/60 ft, CON DC 17 or Stunned within 30 ft | p. 224 | p. 224 | The 5 charges, yes; the throw and the save, no | | **missing** |
| Handy Haversack: 5 lb whatever's in it | p. 224 | p. 224 | `MAGIC_LB`; how much it holds at the table | | right, no check |
| Hat of Disguise: Disguise Self at will | p. 225 | p. 224 | `core/item_spells.gd` | item_play | right |
| Hat of Many Spells | | p. 224–225 | In the list now, its text. Casting a spell you haven't prepared (Arcana, 10 + its level) is by hand | magic_items | **partly** |
| Headband of Intellect: Intelligence 19 | p. 225 | p. 225 | As above | | right, no check |
| Helm of Brilliance: its four spells, DC 18 | p. 225 | p. 225 | `core/item_spells.gd` | item_play | right |
| Helm of Brilliance: each cast destroys a gem | p. 225 | p. 225 | `core/item_spells.gd gems`: how many of each is rolled once from the item, shown on the spell's line; none left, no cast | magic_items | **fixed** |
| Helm of Brilliance: a ruby's fire resistance, an opal's flaming weapon (1d6 fire), a diamond's light | p. 225 | p. 225 | The words only | | **missing** |
| Helm of Comprehending Languages: at will | p. 225 | p. 226 | `core/item_spells.gd` | item_play | right |
| Helm of Telepathy: Detect Thoughts and Suggestion, DC 13 (2024 each once a dawn) | p. 225 | p. 226 | `core/item_spells.gd`; the telepathy at the table | item_play | right |
| Helm of Teleportation: 3 charges, Teleport | p. 225 | p. 226 | `core/item_spells.gd` | item_play | right |
| Holy Avenger: + 3; 2d10 radiant on a fiend or undead | p. 225 | p. 226 | `RIDERS` | riders | right |
| Holy Avenger: advantage on saves against magic, friends within 10 ft (30 at paladin 17) too | p. 225–226 | p. 226 | The wielder's save card says it, not rolled; friends aren't told; always "10 ft" | | **partly** |
| Horn of Blasting: 30 ft cone, CON DC 15, 5d6 (2024 5d8) thunder and Deafened, half; 20% it explodes, 10d6 | p. 226 | p. 226 | A row of its own (`core/item_spells.gd POWERS`), placed and sent as a spell is; the d100 and its 10d6 to you (`ui/sheet.gd _bursts`). 2014's glass and crystal are words | item_powers | **fixed** |
| Horn of Valhalla: the berserkers, by its metal | p. 226 | p. 226 | The words; the berserkers are the DM's | | at the table |
| Instant Fortress: 2014 DEX DC 15, 10d10, half | p. 226–227 | p. 227 | |  | at the table |
| Ioun Stone, Awareness: 2014 never surprised; 2024 advantage on initiative and Perception | p. 227 | p. 227 | 2014 `core/effects.gd no_surprise`; 2024 `WORN` | magic_items | **fixed** |
| Ioun Stone, Absorption: a reaction, 20 levels (Greater: 2014 50, 2024 20) | p. 227 | p. 227 | The words only | | **missing** |
| Ioun Stone, Regeneration: 15 hit points an hour | p. 227 | p. 228 | The words only | | **missing** |
| Ioun Stone, Reserve: 3 spell levels (2024 4) | p. 227 | p. 228 | The words only | | **missing** |
| Ioun Stone, Sustenance | p. 227 | p. 228 | |  | at the table |
| Ioun Stones, the six scores, 20 at most | p. 227 | p. 227–228 | Both years | magic_items | **fixed** |
| Ioun Stones, Mastery + 1 proficiency, Protection + 1 AC | p. 227 | p. 228 | Both years | magic_items | **fixed** |
| Iron Bands (of Binding): a roll with DEX and proficiency, Restrained; STR DC 20 | p. 228 | p. 228 | The words only: no roll | | **missing** |
| Iron Flask, Mirror of Life Trapping, Portable Hole, Marvelous Pigments, Manual of Golems | p. 228–233 | p. 228–235 | |  | at the table |
| Javelin of Lightning, 2014: a line, DEX DC 13, 4d6 (half); the target hit takes 4d6 more; once a dawn | p. 228 | | A plain javelin; the rest is words | `POWERS`: the bolt, not the one it's thrown at; then its own throw carries 4d6 more | item_powers | **fixed** |
| Javelin of Lightning, 2024: lightning instead of piercing; or the bolt, DEX DC 13, 4d6 (half), once a dawn | | p. 228 | A plain javelin; the rest is words | `POWERS`: in place of an attack; lightning instead of piercing is a switch | item_powers | **fixed** |
| Lantern of Revealing: a light, 30 ft and 30 more | p. 228 | p. 228 | `core/walls.gd gear_lights`, as a hooded lantern | | right, no check |
| Lantern of Revealing: the invisible are seen in it | p. 228 | p. 228 | The words only | | at the table |
| Luck Blade: + 1 to hit and damage | p. 229 | p. 229 | `mods` | | right, no check |
| Luck Blade: + 1 to saves while it's on your person | p. 229 | p. 229 | Attuned and carried, in hand or not (`core/engine.gd active_modifiers`) | magic_items | **fixed** |
| Luck Blade, Luck: a reroll a dawn | p. 229 | p. 229 | The words only | | **missing** |
| Luck Blade, Wish: 1d4 − 1 charges (2024 1d3), never back | p. 229 | p. 229 | `core/item_spells.gd _rolled`: rolled once from the item itself (every device the same); no rest brings them back | magic_items | **fixed** |
| Mace of Disruption: 2d6 radiant on a fiend or undead; at 25 hit points WIS DC 15 or destroyed | p. 229 | p. 229 | `RIDERS`; the save is said on the hit | riders | right |
| Mace of Disruption, its light (20 ft and 20 more) | p. 229 | p. 229 | Not a light on the map | | **missing** |
| Mace of Smiting: + 1, + 3 against a construct | p. 229 | p. 229 | `HIT_VS`, `RIDERS` | riders | right |
| Mace of Smiting: "when you roll a 20", 2d6 (2024 7), a construct 4d6 (14) | p. 229 | p. 229 | `nat` in `RIDERS`: only a 20 on the d20 | riders, magic_items | **fixed** |
| Mace of Terror: a charge, 30 ft, WIS DC 15 or Frightened, a minute | p. 229 | p. 229 | `POWERS`: the save goes to the DM's card, the creatures of your choice | item_powers | **fixed** |
| Mantle of Spell Resistance: advantage on saves against spells | p. 229 | p. 229 | Said on the save card, not rolled by itself | item_rules | right |
| Manuals of Bodily Health, Gainful Exercise, Quickness of Action: + 2 and the most goes up 2 (2024 30 at most) | p. 229–230 | p. 229–230 | The words only | | **missing** |
| Medallion of Thoughts: 3 charges, 1d3 back (2024 5 and 1d4) | p. 230 | p. 230 | `core/item_spells.gd` | item_play | right |
| Mithral Armor: no Stealth disadvantage, no Strength needed | p. 231 | p. 231 | `ItemRules.is_mithral` | item_rules | right |
| Mysterious Deck | | p. 231–232 | The words, without the Donjon card | | at the table |
| Necklace of Adaptation: advantage against gases (2024 against Poisoned) | p. 231 | p. 232 | `WORN`, said on the save card | | right, no check |
| Necklace of Fireballs: 1d6 + 3 beads, Fireball DC 15; more beads, a level each (2024 1d6 each, 12d6 at most) | p. 231 | p. 233 | `core/item_spells.gd`: 1d6 + 3 beads, rolled as it's added; one or more thrown, 60 ft | item_powers | **fixed** |
| Necklace of Prayer Beads: the spells, your own DC, each once a dawn | p. 231 | p. 233 | `core/item_spells.gd`: all six beads, though a necklace has 1d4 + 2, some of them the same | item_play | **partly** |
| Necklace of Prayer Beads: cast as a bonus action | p. 231 | p. 233 | `bonus` in `SPELLS`: every bead a bonus action | magic_items | **fixed** |
| Nine Lives Stealer: + 2; under 100 hit points CON DC 15 or slain | p. 231 | p. 233 | `RIDERS`: 2024 only a 20 on the d20; 2014 any critical hit, as its words say | riders, magic_items | **fixed** |
| Nine Lives Stealer: 1d8 + 1 charges | p. 231 | p. 233 | Not counted | | **missing** |
| Oathbow: 3d6 more on the sworn enemy | p. 231 | p. 233 | Sworn with its switch at the one aimed at (`core/item_play.gd sworn`): then the 3d6 goes with the hit, on that one only. Once it's dead, the next one after the next dawn (`next_dawn`) | item_play, item_powers, duet_spells | **fixed** |
| Oathbow: advantage on it, no cover, no long range; disadvantage with other weapons while it lives | p. 231 | p. 233 | `ui/sheet.gd _target_fx`, `_no_cover`; the other weapons are free again once it's at 0 hit points, or switched off | item_powers | **fixed** |
| Oil of Etherealness, an hour; Oil of Slipperiness, 8 hours | p. 231–232 | p. 233–234 | `POTIONS`: the time and the words | | right, no check |
| Oil of Sharpness: 2014 + 3 for an hour; 2024 a + 3 weapon from then on | p. 232 | p. 233 | Apply asks which weapon: 2014 + 3 for an hour, 2024 a "+3" weapon from then on. Ammunition is by hand | item_powers | **fixed** |
| Pearl of Power: an action, a slot back (3rd at most), once a dawn | p. 232 | p. 234 | `core/slots_back.gd pearl`: the highest spent slot up to level 3; 2014 a higher one comes back as a level 3 | item_powers | **fixed** |
| Periapt of Health: 2014 no disease; 2024 2d4 + 2 once a dawn, advantage against Poisoned | p. 232 | p. 234 | `USES`, `WORN`; diseases at the table | item_rules | right |
| Periapt of Proof against Poison: immune to poison and Poisoned | p. 232 | p. 234 | `WORN` | | right, no check |
| Periapt of Wound Closure: 2014 stable at your turn; 2024 a 9 or lower is a 10; Hit Dice doubled | p. 232 | p. 234 | `core/play.gd death_save, hit_dice_hp` | item_rules | right |
| Philter of Love | p. 232 | p. 234 | Used up, the words | | at the table |
| Pipes of Haunting: 3 charges, 30 ft, WIS DC 15 or Frightened | p. 232 | p. 234 | `POWERS`: the save goes to the DM's card | item_powers | **fixed** |
| Pipes of the Sewers: 3 charges, swarms of rats | p. 232–233 | p. 234 | The charges; the rats are the DM's | | at the table |
| Plate Armor of Etherealness: Etherealness, 10 minutes (2024: as the spell), once a dawn | p. 233 | p. 234 | 2024 has the half plate too. The use isn't counted | | at the table |
| Potion of Animal Friendship: 2014 the spell at will for an hour, DC 13; 2024 once, at level 3 | p. 233 | p. 235 | Used up, the words only: nothing to cast | | **missing** |
| Potion of Clairvoyance | p. 233 | p. 235 | Used up, the words only | | at the table |
| Potion of Climbing: a climbing speed as you walk, an hour | p. 233 | p. 235 | `POTIONS` | | right, no check |
| Potion of Climbing: advantage on Athletics "to climb" | p. 233 | p. 235 | A check to climb; `core/grapple.gd athletics` leaves it out of a grapple or a shove. The sheet's own Athletics still has it: you roll that to climb | magic_items | **fixed** |
| Potion of Diminution: Reduce, 1d4 hours; disadvantage on Strength | p. 233 | p. 235 | `POTIONS` | item_play | right |
| Potion of Diminution: 1d4 less weapon damage | p. 233 | p. 235 | Said on Status, not taken off the roll (the spell's Reduce as well) | | **partly** |
| Potion of Flying: a flying speed as you walk, an hour | p. 234 | p. 235 | `POTIONS` | | right, no check |
| Potion of Gaseous Form: an hour; resistance, advantage on STR, DEX, CON saves | p. 234 | p. 235 | `POTIONS` | | right, no check |
| Potion of Gaseous Form: only a flying speed of 10 ft; no attacks, no spells | p. 234 | p. 235 | Said; the sheet still has walk 30 and no fly, and attacks aren't stopped | | **partly** |
| Potion of Giant Strength: 21, 23, 23, 25, 27, 29; an hour; nothing if yours is as high | p. 234 | p. 235 | `core/item_play.gd GIANTS`, `core/engine.gd _scores` | item_play | right |
| Potion of Growth: Enlarge; 2014 1d4 hours, 2024 10 minutes; + 1d4 damage | p. 234 | p. 235 | `POTIONS` | item_play | right |
| Potion of Healing: 2d4 + 2, 4d4 + 4, 8d4 + 8, 10d4 + 20 | p. 234 | p. 236 | `core/srd_items.gd USES` | item_play | right |
| Potion of Heroism: 10 temporary hit points and Bless, an hour | p. 234 | p. 236 | `POTIONS` | item_play | right |
| Potion of Heroism: the temporary hit points "last for 1 hour" | p. 234 | p. 236 | `core/item_play.gd`: what's left of them goes when the hour does. Others you got since stay | magic_items | **fixed** |
| Potion of Invisibility: an hour; an attack or a spell ends it (2024 damage too) | p. 234 | p. 236 | `POTIONS`, `broken_by` | item_play | right |
| Potion of Invulnerability: resistance to all damage, a minute | | p. 236 | `POTIONS` | magic_items | **fixed** |
| Potion of Longevity | | p. 236 | In the list now, its text | | at the table |
| Potion of Mind Reading: Detect Thoughts, DC 13 (2024 10 minutes) | p. 234 | p. 236 | `POTIONS`: its time and words | | right, no check |
| Potion of Poison: 2014 3d6, CON DC 13 or Poisoned, 3d6 a turn; 2024 4d6, CON DC 13 or Poisoned an hour | p. 234 | p. 236 | `core/srd_items.gd USES`: the damage to you, and the save as any the DM calls. 2014's 3d6 each turn after is words | item_powers | **fixed** |
| Potion of Resistance: one of ten types, an hour; the DM's pick or a d10 | p. 235 | p. 236 | `POTIONS`, `ui/sheet.gd drink_item` | item_play, item_rules | right |
| Potion of Speed: Haste, a minute; 2014 its lethargy, 2024 none | p. 235 | p. 236 | `POTIONS`, `LETHARGY` | item_play | right |
| Potion of Vitality: no Exhaustion, no Poisoned; Hit Dice give their most for 24 hours | | p. 236 | In the list now, its text: Exhaustion, Poisoned and the Hit Dice by hand | | **missing** |
| Potion of Water Breathing: 2014 an hour, 2024 24 hours | p. 235 | p. 236 | 2024: a long rest leaves it, a second one ends it | magic_items | **fixed** |
| Potions: drinking one | |  | `core/bonus.gd options`, `core/gear_use.gd turn_of`, or the DM's rule | item_play | right |
| Quarterstaff of the Acrobat: + 2, Acrobatics, + 5 AC as a reaction, thrown 30/120 | | p. 237 | + 2, Acrobatics, thrown 30/120; the + 5 AC and the light are text | magic_items | **partly** |
| Restorative Ointment: 2d8 + 2, an action | p. 235 | | `core/srd_items.gd USES` | srd_fixes | right |
| … a jar has 1d4 + 1 doses; ends Poisoned, cures disease | p. 235 | | One jar is one dose; Poisoned stays | | **partly** |
| Ring of Animal Influence: 3 charges, three spells, DC 13 | p. 235 | p. 237 | `core/item_spells.gd` | | right, no check |
| Ring of Djinni Summoning | p. 235 | p. 237 | Text; the djinni is the DM's | | at the table |
| Ring of Elemental Command: its plane's spells, 5 charges, DC 17 (2024 18) | p. 235–236 | p. 237–238 | `core/item_spells.gd plane_of` | item_play | right |
| … what it gives while worn: 2014 fire resists, air and the rest once an elemental is slain; 2024 resist lightning or acid, immune to fire, fly, swim 60 | p. 235–236 | p. 237 | Text: no resistance, no speed | | **missing** |
| … advantage on elementals, they have disadvantage on you | p. 235 | p. 237 | Text | | **missing** |
| … 2024 Elemental Compulsion, WIS DC 18 | | p. 237 | Text | | **missing** |
| Ring of Evasion: a reaction, a failed DEX save succeeds | p. 236 | p. 238 | On the failed save's own card (`core/again.gd`): a charge and the reaction | item_powers | **fixed** |
| Ring of Feather Falling | p. 236 | p. 238 | Text | | at the table |
| Ring of Free Action: difficult terrain; no magic slows, paralyzes or restrains you | p. 236 | p. 238 | Rough ground costs nothing more (`core/footing.gd eased`); Paralyzed and Restrained aren't questioned | rough_ground | **partly** |
| Ring of Invisibility: by year what ends it | p. 236 | p. 238 | `core/item_play.gd` | item_play | right |
| Ring of Jumping: Jump on you | p. 236 | p. 238 | 2014 a bonus action, 2024 an action | magic_items | **fixed** |
| Ring of Mind Shielding | p. 236 | p. 238 | Text | | at the table |
| Ring of Protection: + 1 AC and saves | p. 237 | p. 238 | `mods` | | right, no check |
| Ring of Regeneration: 1d6 each 10 minutes | p. 237 | p. 238 | Text: nothing on a rest or by the clock | | **missing** |
| Ring of Resistance: one of ten types | p. 237 | p. 238 | `core/item_rules.gd PICKS`, all ten | item_rules | right |
| Ring of Shooting Stars: three spells | p. 237 | p. 238 | `core/item_spells.gd` | | right, no check |
| … Lightning Spheres (2 charges), Shooting Stars (5d4, DC 15; 2014 fire, 2024 radiant) | p. 237 | p. 238–239 | The charges are its card's Use; the damage and the save are text | magic_items | **partly** |
| Ring of Spell Storing: 5 levels | p. 237 | p. 239 | Text: nothing stored, nothing cast | | **missing** |
| Ring of Spell Turning: advantage | p. 237 | p. 239 | By year, said on the save card | item_rules | right |
| … the spell turned back | p. 237 | p. 239 | Text | | at the table |
| Ring of Swimming: 40 ft | p. 238 | p. 239 | `WORN` | item_rules | right |
| Ring of Telekinesis | p. 238 | p. 239 | `core/item_spells.gd` | | right, no check |
| Ring of the Ram: + 7, 2d10 force a charge, pushed 5 ft a charge | p. 238 | p. 239 | `POWERS`: 1 to 3 charges, the attack, the damage, the push in words | item_powers | **fixed** |
| Ring of Three Wishes: 3 charges, never back | p. 238 | p. 239 | `core/item_spells.gd` | | right, no check |
| Ring of Warmth: 2014 resists cold; 2024 2d8 off cold damage | p. 238 | p. 239 | `WORN` | item_rules | right |
| Ring of Water Walking: 2014 you stand on liquid; 2024 the spell on you | p. 238 | p. 239 | 2024 cast; 2014 text | | right, no check |
| Ring of X-ray Vision: a minute | p. 238 | p. 239–240 | `SWITCHES`; the CON DC 15 or Exhaustion for a second use is words | item_play | **partly** |
| Robe of Eyes: Perception, darkvision 120; 2024 truesight 120 | p. 238 | p. 240 | `WORN` | | right, no check |
| … 2014 sees the invisible, 120 ft | p. 238 | | Text | | at the table |
| Robe of Scintillating Colors: a charge, disadvantage against you | p. 238 | p. 240 | `SWITCHES` | item_play | right |
| … "until the end of your next turn" | p. 238 | p. 240 | `turn_end` in `SWITCHES`: until your next turn ends | item_play, magic_items | **fixed** |
| … WIS DC 15 or Stunned | p. 238 | p. 240 | Words: "the DM rolls" | | **partly** |
| Robe of Stars: + 1 to saves; six stars, Magic Missile at level 5, 1d6 back | p. 239 | p. 240 | `mods`, `core/item_spells.gd` | | right, no check |
| … the Astral Plane | p. 239 | p. 240 | Text | | at the table |
| Robe of the Archmagi: AC 15 + DEX, + 2 DC and spell attacks, advantage | p. 239 | p. 240 | `WORN`: AC 17, DC and attack 2 up | | right, no check |
| Robe of Useful Items | p. 239 | p. 240–241 | Text | | at the table |
| Rod of Absorption: a reaction, 50 levels, slots from them | p. 239–240 | p. 241 | Text: no count | | **missing** |
| Rod of Alertness: Perception, initiative, four spells | p. 240 | p. 241 | `WORN`, `core/item_spells.gd` | srd_fixes | right |
| … Protective Aura: + 1 AC and saves for you and friends, 10 minutes, once a dawn | p. 240 | p. 241 | Text | | **missing** |
| Rod of Lordly Might: a + 3 mace, battleaxe, spear; a flaming blade | p. 240 | p. 241 | A + 3 mace; a bonus action asks which button: the fiery blade (2d6 fire, no + 3), the axe or the spear (`core/item_play.gd form`). From one to another by way of the mace: a bonus action more than the book's | item_powers | **partly** |
| … Drain Life (4d6), Paralyze (2014 STR, 2024 CON), Terrify, DC 17 | p. 240 | p. 242 | Terrify: `POWERS`, the save goes to the DM's card. The other two, on a hit, are words | item_powers | **partly** |
| Rod of Resurrection: 5 charges, Heal 1, Resurrection 5 | | p. 242 | `core/item_spells.gd`; it was missing from the list | magic_items | **fixed** |
| Rod of Rulership: WIS DC 15 or Charmed 8 hours | p. 240–241 | p. 242 | `POWERS`; the 8 hours are words | item_powers | **fixed** |
| Rod of Security | p. 241 | p. 242 | Text | | at the table |
| Rope of Climbing | p. 241 | p. 242 | Text | | at the table |
| Rope of Entanglement: DEX DC 15 or Restrained | p. 241 | p. 242–243 | `POWERS`; getting free is words | item_powers | **fixed** |
| Scarab of Protection: advantage against spells; 2024 + 1 AC | p. 241 | p. 243 | `WORN`, `mods` | | right, no check |
| … 12 charges, a failed save succeeds | p. 241 | p. 243 | The charges, by hand | | **partly** |
| Scimitar of Speed: + 2 | p. 241 | p. 243 | Yes; its bonus-action attack is in the Bonus list | item_powers | **fixed** |
| … an attack as a bonus action each turn | p. 241 | p. 243 | Not in the Bonus list | | **missing** |
| Sending Stones: Sending | | p. 243 | `core/item_spells.gd`, once a dawn; it was missing from the list | magic_items | **fixed** |
| Sentinel Shield: advantage on initiative and Perception | | p. 243 | `WORN`; it was missing from the list | magic_items | **fixed** |
| Shield, + 1 to + 3 | p. 242 | p. 243 | AC 15, 16, 17 from 12 | run_tests | right |
| Shield of Missile Attraction: resists ranged weapon attacks | p. 242 | p. 243 | `core/table_net.gd take_hit`: half of a ranged weapon's damage from the DM. The curse is at the table | item_powers | **fixed** |
| … the curse | p. 242 | p. 243 | Text | | at the table |
| Shield of the Cavalier: + 2, a bash of 2d6 + 2, a field | | p. 243 | + 2 and the shield's own; the bash and the field are text | magic_items | **partly** |
| Slippers of Spider Climbing | p. 242 | p. 244 | `WORN` | item_rules | right |
| Sovereign Glue, Universal Solvent | p. 242, 248 | p. 244, 250 | Used up | | at the table |
| Spell Scroll copied to the spellbook: Arcana, DC 10 + its level; the scroll is destroyed | p. 242 | p. 244 | `ui/spell_add.gd` takes the gold and hours; no check, and the scroll stays in Gear | | **missing** |
| Spellguard Shield: advantage on saves against magic; spell attacks against you at disadvantage | p. 242 | p. 244 | `WORN`, on the save card; `core/item_rules.gd against_you`, for the monsters' attacks whose words say "Spell Attack" (2014's) | magic_items, monsters_play | **fixed** |
| … spell attacks have disadvantage against you | p. 242 | p. 244 | `core/item_rules.gd against_you` knows it, once it's told the attack is a spell; the DM's card (`ui/dm_card.gd`) doesn't tell it yet | magic_items | **partly** |
| Sphere of Annihilation, Talisman of the Sphere | p. 242–243, 247 | p. 244–245, 249 | Text | | at the table |
| Staffs: the spells, charges and dawns of Charming, Fire, Frost, Healing, Power, Swarming Insects, the Magi, the Woodlands | p. 243–245 | p. 245–247 | Every cost, level and die as in the book, both years | item_play | right |
| Staffs of Charming and Withering: a magic quarterstaff (2024 every staff, p. 205) | p. 243, 246 | p. 248 | Both, both years; 2024 the others too | item_powers | **fixed** |
| Staffs of Fire and Frost: resistance to their own | p. 243 | p. 245 | `WORN` | item_play, srd_fixes | right |
| Staff of Charming: an enchantment's failed save succeeds, once a dawn; turned back | p. 243 | p. 245 | Text | | **missing** |
| Staff of Power: + 2 to hit, damage, AC, saves, spell attacks | p. 243 | p. 245 | `mods`: all of them | | right, no check |
| Staff of Power, Power Strike: a charge, 1d6 force | p. 244 | | On the hit's card: 1 charge, 1d6 force: `core/item_hit.gd` | item_hit | **fixed** |
| Staff of Power, the Magi: Retributive Strike | p. 244–245 | p. 246–247 | Text | | at the table |
| Staff of Striking: + 3 | p. 244 | p. 246 | Yes | | right, no check |
| Staff of Striking: up to 3 charges on a hit, 1d6 force each | p. 244 | p. 246 | On the hit's card: None, 1, 2 or 3; the dice go to the DM as damage of their own: `core/item_hit.gd` | item_hit | **fixed** |
| Staff of Swarming Insects: the cloud | p. 244 | p. 246 | Its charge is its card's Use; the cloud is text | magic_items | **partly** |
| Staff of the Magi: + 2 to hit, damage, spell attacks; advantage against spells | p. 244 | p. 246 | `mods`, `WORN` | | right, no check |
| Staff of the Magi: Spell Absorption | p. 244 | p. 246 | Text | | **missing** |
| Staff of the Python: a giant constrictor snake | p. 245 | p. 247 | Text: nothing on the map | | **missing** |
| Staff of the Woodlands: + 2 to hit, damage, spell attacks | p. 245 | p. 247 | `mods` | | right, no check |
| Staff of the Woodlands: the tree, a charge | p. 245 | p. 247 | Its charge is its card's Use | magic_items | at the table |
| Staff of Thunder and Lightning: + 2 | p. 245 | p. 247 | Yes | | right, no check |
| Staff of Thunder and Lightning: 2d6 lightning, DC 17 or Stunned on a hit; 9d6 line; 2d6 burst; each once a dawn | p. 245–246 | p. 247–248 | Lightning and Thunder on the hit's card, each once a dawn; 2024 also both at once for the bonus action. The 9d6 line and the 2d6 burst are text | item_hit | **partly** |
| Staff of Withering: a charge on a hit, 2d10 necrotic, CON DC 15 | p. 246 | p. 248 | On the hit's card; the DM's device rolls the save, and Withered is disadvantage on its STR and CON checks and saves: `core/item_hit.gd` | item_hit | **fixed** |
| Stone of Controlling Earth Elementals | p. 246 | p. 248 | Text: nothing on the map, no once a dawn | | **missing** |
| Stone of Good Luck: + 1 to checks and saves | p. 246 | p. 248 | `WORN`: initiative and tools too. Only when equipped, not "on your person" | item_rules, srd_fixes | right |
| Sun Blade: a bonus action, + 2, radiant, Finesse, 1d8 on undead, shortsword training | p. 246 | p. 248 | `SWITCHES`, `RIDERS`, `weapon_of` | item_play, item_rules | right |
| … its sunlight, 15 ft and 15 more | p. 246 | p. 248 | Not a light on the map | | **missing** |
| Sword of Life Stealing: on a 20, 3d6 (2024 15) necrotic, as many temporary hit points | p. 246 | p. 248 | `RIDERS`, not on constructs or undead | riders, item_rules | right |
| Sword of Sharpness: on a 20, 4d6 (2024 14 and 1 Exhaustion) | p. 246 | p. 248 | `RIDERS`; the rest is said | | right, no check |
| Sword of Wounding, 2014: 1d4 necrotic a wound each turn, CON DC 15; no healing but rests | p. 246–247 | | Said on the hit; nothing kept | | **partly** |
| Sword of Wounding, 2024: 2d6 necrotic, CON DC 15 or no healing for an hour | | p. 248 | `RIDERS`; the save is said | | right, no check |
| Swords that say "when you roll a 20" (Vicious 2014, Life Stealing, Sharpness, Vorpal) | p. 246, 248 | p. 248, 250 | `nat` in `RIDERS`: only a 20 on the d20 (`core/item_rules.gd rider_now`) | riders, magic_items | **fixed** |
| Talismans of Pure Good, Ultimate Evil: + 2 spell attacks | p. 247 | p. 248–249 | `WORN` (2014 a cleric or paladin) | srd_fixes | right |
| … a charge, DEX DC 20 or destroyed; 2024 4d6 psychic on a success | p. 247 | p. 249 | `POWERS`: the save goes to the DM's card; destroyed, and the 4d6 on a success, are words for the DM (2014 the charge only against the other alignment) | item_powers | **fixed** |
| Thunderous Greatclub: Strength 20, 1d8 thunder | | p. 249 | Strength 20, 1d8 thunder; its clap and its quake are text | magic_items | **partly** |
| Tomes of Clear Thought, Leadership, Understanding: + 2 (2014 the most too; 2024 30 at most) | p. 247 | p. 249–250 | Text; the score by hand | | **missing** |
| Trident of Fish Command: Dominate Beast, DC 15, 3 charges | p. 247–248 | p. 250 | `core/item_spells.gd` | | right, no check |
| Vicious Weapon: 2014 2d6 on a 20; 2024 on every hit | p. 248 | p. 250 | `RIDERS` | riders | right |
| Vorpal Sword: + 3; on a 20 the head, or 6d8 (2024 30) | p. 248 | p. 250 | `RIDERS`; the DM says which. It goes past a resistance to slashing (`core/monsters.gd after_defences`) | riders, item_powers | **fixed** |
| … it ignores resistance to slashing | p. 248 | p. 250 | The DM's card still halves it | | **missing** |
| Wand of Binding, 2014: a charge for advantage on a save or an escape | p. 248 | | Its charge is its card's Use, a reaction; the advantage is by hand | magic_items | **partly** |
| Wand of Enemy Detection, Secrets | p. 248–249 | p. 250–251 | Charges; the DM answers | | at the table |
| Wand of Fear: Command, a charge; 2024 Fear, 3 charges, 60 ft | p. 248 | p. 250 | `core/item_spells.gd` | | right, no check |
| Wand of Fear, 2014: Cone of Fear, 2 charges, WIS DC 15 or Frightened | p. 248 | | Its 2 charges are its card's Use; no save goes to the DM | `POWERS`: a row of its own, the save goes to the DM's card | magic_items, item_powers | **fixed** |
| Wand of Paralysis: a charge, CON DC 15 or Paralyzed | p. 249 | p. 251 | `POWERS`: the save goes to the DM's card | item_powers | **fixed** |
| Wand of the War Mage: + 1 to + 3 to spell attacks, no half cover | p. 249 | p. 251 | `mods`, `core/cover.gd ignores` | cover | right |
| Wand of Web: DC 15; 2024 DC 13 | p. 249 | p. 251 | `core/item_spells.gd` | | right, no check |
| Wand of Wonder | p. 249–250 | p. 251–252 | Charges; the d100 table is text, rolled by hand | | at the table |
| Wands and staffs: the last charge: a d20, on a 1 it's gone (Power, the Magi on a 20: charges back) | p. 243–250 | p. 245–251 | Asked as soon as it's spent, by the item's own words, whatever spent it: a card with the d20, and what a 1 or a 20 does is done: `core/item_hit.gd last` | item_hit | **fixed** |
| Wands of Binding (DC 17), Fireballs, Lightning Bolts, Magic Detection, Magic Missiles, Polymorph (DC 15): costs, levels, 7 or 3 charges, back at dawn; 2024 3 charges at most | p. 248–249 | p. 250–251 | `core/item_spells.gd` | item_play | right |
| Weapon, + 1 to + 3 | p. 250 | p. 253 | To hit and damage, every weapon | item_rules | right |
| Weapon of Warning: advantage on initiative | | p. 253 | `WORN`, yours | | right, no check |
| … friends within 30 ft too; nobody sleeps through it | | p. 253 | Text | | **missing** |
| Well of Many Worlds | p. 250 | p. 253 | Text | | at the table |
| Wind Fan: Gust of Wind, DC 13 | p. 250 | p. 253 | `core/item_spells.gd` | | right, no check |
| … again before dawn, 20% more each time that it tears | p. 250–251 | p. 253 | A d100 as you cast it again (`ui/sheet.gd cast_from_item`): torn, it's gone, and the action with it | magic_items | **fixed** |
| Winged Boots: 2014 as you walk; 2024 a charge, 30 ft, an hour | p. 251 | p. 253 | `SWITCHES` | item_play, item_rules | right |
| … 2014's 4 hours in all, 2 back for every 12 | p. 251 | | Words | | **partly** |
| Wings of Flying: 60 ft, an hour | p. 251 | p. 253 | `SWITCHES` | item_play | right |
| … then not for 1d12 hours | p. 251 | p. 253 | Words: on again at once | | **partly** |

## Sentient items and the artifact

| Rule | 2014 | 2024 | In the app | Check | State |
|---|---|---|---|---|---|
| Sentient items: scores, speech, senses, alignment, purpose, demands | p. 251–252 | p. 207–208 | None; a DM's note | | at the table |
| Conflict: 2014 a Charisma contest; 2024 a CHA save, DC 12 + the item's Charisma; Charmed 1d12 hours | p. 252 | p. 208 | The DM can call the save | | at the table |
| Orb of Dragonkind: 7 charges, 1d4 + 3 back, DC 18, its five spells | p. 252–253 | (p. 218) | `core/item_spells.gd` | | right, no check |
| … CHA DC 15 to control it, the call, the random properties | p. 252–253 | | A note | | at the table |

## What's left, the ones a table meets most often first

1. The Staff of Thunder and Lightning's line and burst (9d6 and 2d6, each once a dawn).
2. Done 2026-12-25: charges spent on a hit, magic ammunition, the last charge's d20.
3. The Rod of Lordly Might's Drain Life and Paralyze on a hit. A lasting potion given to another.
4. An item's reaction: the Staff of Charming, the Acrobat's + 5 AC.
5. Summons on the map: the Bag of Tricks, the elementals, the Python, the berserkers. The Carpet's speed.
6. The other curses (the Berserker Axe, Demon Armor), and who may attune.
7. The Defender's AC; Boots of Speed's 10 minutes; the lights of the Flame Tongue, the Sun Blade and the Mace of Disruption.
8. The helm's other gifts by its gems, and the DM's own number of gems or Wishes (the app rolls them; nothing to type them in).
9. The Elixir of Health's and the Potion of Vitality's conditions; the Ring of Elemental Command's resistances and speeds; Regeneration;
   Spell Storing; the Rod of Absorption; the tomes and manuals.
10. Copying a scroll to the spellbook with its Arcana check; crafting, and values by rarity.
