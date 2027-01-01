# Spells cast from magic items: wands, staffs, rings, scrolls (the user's picks, 2026-12-13: A and C
# in mockups/shots/app/cast-from-item-options.jpg). The turn's Cast a spell lists them FROM YOUR
# ITEMS, and Use an object lists them under the item (ui/turn_ui.gd); the sheet casts them as its own
# spells (ui/sheet.gd cast_from_item: placed, aimed, rolled and sent to the DM the same way), with the
# item's save DC and attack bonus, spending its charges (or the scroll) instead of a slot.
# From SRD 5.1 (2014) and SRD 5.2 (2024), CC-BY-4.0; each row checked against that year's text in
# data/srd_magic_items.json, and each spell is in that year's data/srd_spells.json.
extends RefCounted

const U := preload("res://core/util.gd")
const Edition := preload("res://core/edition.gd")
const SrdSpells := preload("res://core/srd_spells.gd")

# family: {"all" | "2014" | "2024": {dc, atk, charges, regain, note, spells: [[spell, charges, more]]}}.
# Drafted from every item's text in both years and checked against them (2026-12-13).
#   dc / atk: the item's own save DC and attack bonus, or "yours" (your spellcasting's); left out
#     when the spell has none. charges / regain: when the item's entry has none (Staff of Charming
#     2014, Eyes of Charming…): put on the item the first time. note: the item's own rule (its last
#     charge, its gems).
#   charges: for the spell's lowest level; 0 = no charge (at will, or once a dawn).
#   power: [fewest, most, what it takes] charges for a power of its own that isn't a spell: the item card's Use
#     (ui/sheet.gd _item_build); what it takes: "action", "reaction", or "hit" (part of the attack that hit).
#   dice: [sides, more] of a d for charges that never come back (a Luck Blade's), rolled once (_rolled).
#   more: level (cast at that level) · up (each extra charge, one level higher) · max (most charges
#     at once) · per_level (charges per spell level) · max_level · self (only on you) · dawn (once a
#     dawn) · times (that many a dawn) · bonus (cast as a bonus action, whatever the spell takes) · gem (the
#     Helm of Brilliance's, one each: GEMS) · tear (again before dawn: 20% more each time that it tears) · note
#     · used_up (one of the item each time) · dc (its own) · drunk (only once that potion is drunk) · once (one cast, then the potion is over)
#     · each (each extra charge, its dice again: the Ring of the Ram) · ft (it reaches only so far) · uncast (not
#     cast: a bead thrown while raging) · bursts (20 in 100 that it explodes: dice and type, on you, the item gone).
# A row whose name is in POWERS is a power of the item's own, not a spell.
const SPELLS := {
	# 2014 + 2024 checked: same spells, costs and DC (2014 also has a non-spell Assisted Escape)
	"Wand of Binding": {
		"all": {
			"dc": 17,
			"regain": "1d6 + 1 at dawn",
			"note": "last charge spent: roll a d20, on a 1 the wand crumbles into ashes and is destroyed",
			"spells": [
				["Hold Monster", 5],
				["Hold Person", 2],
			],
		},
		"2014": {"power": [1, 1, "reaction"]},
	},
	# 2014 + 2024 checked: DIFFERENT. 2014 Command is only 'as with the command spell' and its Cone of Fear is not a named spell; 2024 lists Command and Fear as spells
	"Wand of Fear": {
		"2014": {
			"dc": 15,
			"regain": "1d6 + 1 at dawn",
			"note": "last charge spent: roll a d20, on a 1 the wand crumbles into ashes and is destroyed. Cone of Fear (2 charges) is not a spell in 2014",
			"spells": [
				["Command", 1, {"note": "As with Command: only \"flee\" or \"grovel\""}],
				["Cone of Fear", 2],
			],
		},
		"2024": {
			"dc": 15,
			"regain": "1d6 + 1 at dawn",
			"note": "last charge spent: roll a d20, on a 1 the wand crumbles into ashes and is destroyed",
			"spells": [
				["Command", 1, {"note": "'flee' or 'grovel' only"}],
				["Fear", 3, {"size": 60, "note": "60-foot Cone"}],
			],
		},
	},
	# 2014 + 2024 checked: 2024 caps a cast at 3 charges, 2014 has no cap
	"Wand of Fireballs": {
		"2014": {
			"dc": 15,
			"regain": "1d6 + 1 at dawn",
			"note": "last charge spent: roll a d20, on a 1 the wand crumbles into ashes and is destroyed",
			"spells": [
				["Fireball", 1, {"up": true}],
			],
		},
		"2024": {
			"dc": 15,
			"regain": "1d6 + 1 at dawn",
			"note": "last charge spent: roll a d20, on a 1 the wand crumbles into ashes and is destroyed",
			"spells": [
				["Fireball", 1, {"up": true, "max": 3}],
			],
		},
	},
	# 2014 + 2024 checked: 2024 caps a cast at 3 charges, 2014 has no cap
	"Wand of Lightning Bolts": {
		"2014": {
			"dc": 15,
			"regain": "1d6 + 1 at dawn",
			"note": "last charge spent: roll a d20, on a 1 the wand crumbles into ashes and is destroyed",
			"spells": [
				["Lightning Bolt", 1, {"up": true}],
			],
		},
		"2024": {
			"dc": 15,
			"regain": "1d6 + 1 at dawn",
			"note": "last charge spent: roll a d20, on a 1 the wand crumbles into ashes and is destroyed",
			"spells": [
				["Lightning Bolt", 1, {"up": true, "max": 3}],
			],
		},
	},
	# 2014 + 2024 checked: 2024 caps a cast at 3 charges, 2014 has no cap
	"Wand of Magic Missiles": {
		"2014": {
			"regain": "1d6 + 1 at dawn",
			"note": "last charge spent: roll a d20, on a 1 the wand crumbles into ashes and is destroyed",
			"spells": [
				["Magic Missile", 1, {"up": true}],
			],
		},
		"2024": {
			"regain": "1d6 + 1 at dawn",
			"note": "last charge spent: roll a d20, on a 1 the wand crumbles into ashes and is destroyed",
			"spells": [
				["Magic Missile", 1, {"up": true, "max": 3}],
			],
		},
	},
	# 2014 + 2024 checked: same
	"Wand of Magic Detection": {
		"all": {
			"regain": "1d3 at dawn",
			"spells": [
				["Detect Magic", 1],
			],
		},
	},
	# 2014 + 2024 checked: same
	"Wand of Polymorph": {
		"all": {
			"dc": 15,
			"regain": "1d6 + 1 at dawn",
			"note": "last charge spent: roll a d20, on a 1 the wand crumbles into ashes and is destroyed",
			"spells": [
				["Polymorph", 1],
			],
		},
	},
	# 2014 + 2024 checked: DC differs (15 in 2014, 13 in 2024)
	"Wand of Web": {
		"2014": {
			"dc": 15,
			"regain": "1d6 + 1 at dawn",
			"note": "last charge spent: roll a d20, on a 1 the wand crumbles into ashes and is destroyed",
			"spells": [
				["Web", 1],
			],
		},
		"2024": {
			"dc": 13,
			"regain": "1d6 + 1 at dawn",
			"note": "last charge spent: roll a d20, on a 1 the wand crumbles into ashes and is destroyed",
			"spells": [
				["Web", 1],
			],
		},
	},

	# 2014 + 2024 checked: same spells; 2014 json entry has no charges (text: 10); last-charge result differs
	"Staff of Charming": {
		"2014": {
			"dc": "yours",
			"charges": 10,
			"regain": "1d8 + 2 at dawn",
			"note": "last charge spent: roll a d20, on a 1 the staff becomes a nonmagical quarterstaff",
			"spells": [
				["Charm Person", 1],
				["Command", 1],
				["Comprehend Languages", 1],
			],
		},
		"2024": {
			"dc": "yours",
			"regain": "1d8 + 2 at dawn",
			"note": "last charge spent: roll a d20, on a 1 the staff crumbles to dust and is destroyed",
			"spells": [
				["Charm Person", 1],
				["Command", 1],
				["Comprehend Languages", 1],
			],
		},
	},
	# 2014 + 2024 checked: same
	"Staff of Fire": {
		"all": {
			"dc": "yours",
			"regain": "1d6 + 4 at dawn",
			"note": "last charge spent: roll a d20, on a 1 the staff crumbles into cinders and is destroyed",
			"spells": [
				["Burning Hands", 1],
				["Fireball", 3],
				["Wall of Fire", 4],
			],
		},
	},
	# 2014 + 2024 checked: same
	"Staff of Frost": {
		"all": {
			"dc": "yours",
			"regain": "1d6 + 4 at dawn",
			"note": "last charge spent: roll a d20, on a 1 the staff turns to water and is destroyed",
			"spells": [
				["Cone of Cold", 5],
				["Fog Cloud", 1],
				["Ice Storm", 4],
				["Wall of Ice", 4],
			],
		},
	},
	# 2014 + 2024 checked: same spells and costs (2014 says spell save DC and spellcasting ability modifier, 2024 only the ability modifier; no listed spell has a save)
	"Staff of Healing": {
		"all": {
			"dc": "yours",
			"regain": "1d6 + 4 at dawn",
			"note": "last charge spent: roll a d20, on a 1 the staff vanishes in a flash of light, lost forever",
			"spells": [
				["Cure Wounds", 1, {"per_level": true, "max_level": 4}],
				["Lesser Restoration", 2],
				["Mass Cure Wounds", 5],
			],
		},
	},
	# 2014 + 2024 checked: same spells and costs; 2014 says spell save DC AND spell attack bonus, 2024 only the spell save DC
	"Staff of Power": {
		"2014": {
			"power": [1, 1, "hit"],
			"dc": "yours",
			"atk": "yours",
			"regain": "2d8 + 4 at dawn",
			"note": "last charge spent: roll a d20; on a 1 the staff keeps its +2 to attack and damage but loses all other properties, on a 20 it regains 1d8 + 2 charges",
			"spells": [
				["Cone of Cold", 5],
				["Fireball", 5, {"level": 5}],
				["Globe of Invulnerability", 6],
				["Hold Monster", 5],
				["Levitate", 2],
				["Lightning Bolt", 5, {"level": 5}],
				["Magic Missile", 1],
				["Ray of Enfeeblement", 1],
				["Wall of Force", 5],
			],
		},
		"2024": {
			"dc": "yours",
			"regain": "2d8 + 4 at dawn",
			"note": "last charge spent: roll a d20; on a 1 the staff keeps its +2 to attack and damage but loses all other properties, on a 20 it regains 1d8 + 2 charges",
			"spells": [
				["Cone of Cold", 5],
				["Fireball", 5, {"level": 5}],
				["Globe of Invulnerability", 6],
				["Hold Monster", 5],
				["Levitate", 2],
				["Lightning Bolt", 5, {"level": 5}],
				["Magic Missile", 1],
				["Ray of Enfeeblement", 1],
				["Wall of Force", 5],
			],
		},
	},
	# 2014 + 2024 checked: same spells and costs; 2024 adds 'spell attack modifier' (2014 only the spell save DC). Insect Cloud is not a spell
	"Staff of Swarming Insects": {
		"2014": {
			"power": [1, 1, "action"],
			"dc": "yours",
			"regain": "1d6 + 4 at dawn",
			"note": "last charge spent: roll a d20, on a 1 a swarm of insects consumes and destroys the staff",
			"spells": [
				["Giant Insect", 4],
				["Insect Plague", 5],
			],
		},
		"2024": {
			"power": [1, 1, "action"],
			"dc": "yours",
			"atk": "yours",
			"regain": "1d6 + 4 at dawn",
			"note": "last charge spent: roll a d20, on a 1 a swarm of insects consumes and destroys the staff",
			"spells": [
				["Giant Insect", 4],
				["Insect Plague", 5],
			],
		},
	},
	# 2014 + 2024 checked: same spells and costs (the 0-charge ones are listed in the text as 'without using any charges'); 2014 says spell save DC and spellcasting ability, 2024 only the spell save DC
	"Staff of the Magi": {
		"all": {
			"dc": "yours",
			"regain": "4d6 + 2 at dawn",
			"note": "last charge spent: roll a d20, on a 20 the staff regains 1d12 + 1 charges",
			"spells": [
				["Arcane Lock", 0],
				["Conjure Elemental", 7],
				["Detect Magic", 0],
				["Dispel Magic", 3],
				["Enlarge/Reduce", 0],
				["Fireball", 7, {"level": 7}],
				["Flaming Sphere", 2],
				["Ice Storm", 4],
				["Invisibility", 2],
				["Knock", 2],
				["Light", 0],
				["Lightning Bolt", 7, {"level": 7}],
				["Mage Hand", 0],
				["Passwall", 5],
				["Plane Shift", 7],
				["Protection from Evil and Good", 0],
				["Telekinesis", 5],
				["Wall of Fire", 4],
				["Web", 2],
			],
		},
	},
	# 2014 + 2024 checked: DIFFERENT. 2014: 10 charges, regains 1d6 + 4, Pass without Trace free. 2024: 6 charges, regains 1d6, Pass without Trace costs 2
	"Staff of the Woodlands": {
		"2014": {
			"power": [1, 1, "action"],
			"dc": "yours",
			"regain": "1d6 + 4 at dawn",
			"note": "last charge spent: roll a d20, on a 1 the staff loses its properties and becomes a nonmagical quarterstaff",
			"spells": [
				["Animal Friendship", 1],
				["Awaken", 5],
				["Barkskin", 2],
				["Locate Animals or Plants", 2],
				["Speak with Animals", 1],
				["Speak with Plants", 3],
				["Wall of Thorns", 6],
				["Pass without Trace", 0],
			],
		},
		"2024": {
			"power": [1, 1, "action"],
			"dc": "yours",
			"regain": "1d6 at dawn",
			"note": "last charge spent: roll a d20, on a 1 the staff loses its properties and becomes a nonmagical quarterstaff",
			"spells": [
				["Animal Friendship", 1],
				["Awaken", 5],
				["Barkskin", 2],
				["Locate Animals or Plants", 2],
				["Pass without Trace", 2],
				["Speak with Animals", 1],
				["Speak with Plants", 3],
				["Wall of Thorns", 6],
			],
		},
	},
	# 2014 + 2024 checked: same spells and DC; Fear restriction worded differently
	"Ring of Animal Influence": {
		"2014": {
			"dc": 13,
			"regain": "1d3 at dawn",
			"spells": [
				["Animal Friendship", 1],
				["Fear", 1, {"note": "only beasts that have an Intelligence of 3 or lower"}],
				["Speak with Animals", 1],
			],
		},
		"2024": {
			"dc": 13,
			"regain": "1d3 at dawn",
			"spells": [
				["Animal Friendship", 1],
				["Fear", 1, {"note": "affects Beasts only"}],
				["Speak with Animals", 1],
			],
		},
	},
	# 2014 + 2024 checked: DIFFERENT. DC 17 vs 18; 2014 has Dominate Monster and Control Water, 2024 adds Feather Fall, Earthquake, Fire Storm, Tsunami, Water Walk; a ring is linked to ONE plane
	"Ring of Elemental Command": {
		"2014": {
			"dc": 17,
			"regain": "1d4 + 1 at dawn",
			"note": "Linked to one Elemental Plane (the DM's pick). Dominate Monster works from the start; the plane's other spells once you've helped slay one of its elementals while attuned",
			"spells": [
				["Dominate Monster", 2, {"note": "only on an elemental of the ring's own plane (any of the four rings)"}],
				["Chain Lightning", 3, {"note": "Air ring, after helping slay an air elemental"}],
				["Gust of Wind", 2, {"note": "Air ring, after helping slay an air elemental"}],
				["Wind Wall", 1, {"note": "Air ring, after helping slay an air elemental"}],
				["Stone Shape", 2, {"note": "Earth ring, after helping slay an earth elemental"}],
				["Stoneskin", 3, {"note": "Earth ring, after helping slay an earth elemental"}],
				["Wall of Stone", 3, {"note": "Earth ring, after helping slay an earth elemental"}],
				["Burning Hands", 1, {"note": "Fire ring, after helping slay a fire elemental"}],
				["Fireball", 2, {"note": "Fire ring, after helping slay a fire elemental"}],
				["Wall of Fire", 3, {"note": "Fire ring, after helping slay a fire elemental"}],
				["Create or Destroy Water", 1, {"note": "Water ring, after helping slay a water elemental"}],
				["Control Water", 3, {"note": "Water ring, after helping slay a water elemental"}],
				["Ice Storm", 2, {"note": "Water ring, after helping slay a water elemental"}],
				["Wall of Ice", 3, {"note": "Water ring, after helping slay a water elemental"}],
			],
		},
		"2024": {
			"dc": 18,
			"regain": "1d4 + 1 at dawn",
			"note": "Linked to one Elemental Plane (the DM's pick): only that plane's spells",
			"spells": [
				["Chain Lightning", 3, {"note": "Air ring"}],
				["Feather Fall", 0, {"note": "Air ring"}],
				["Gust of Wind", 2, {"note": "Air ring"}],
				["Wind Wall", 1, {"note": "Air ring"}],
				["Earthquake", 5, {"note": "Earth ring"}],
				["Stone Shape", 2, {"note": "Earth ring"}],
				["Stoneskin", 3, {"note": "Earth ring"}],
				["Wall of Stone", 3, {"note": "Earth ring"}],
				["Burning Hands", 1, {"note": "Fire ring"}],
				["Fireball", 2, {"note": "Fire ring"}],
				["Fire Storm", 4, {"note": "Fire ring"}],
				["Wall of Fire", 3, {"note": "Fire ring"}],
				["Create or Destroy Water", 1, {"note": "Water ring"}],
				["Ice Storm", 2, {"note": "Water ring"}],
				["Tsunami", 5, {"note": "Water ring"}],
				["Wall of Ice", 3, {"note": "Water ring"}],
				["Water Walk", 2, {"note": "Water ring"}],
				["Elemental Compulsion", 0],
			],
		},
	},
	# 2014 + 2024 checked: same (2014 adds 'bonus action, at will')
	"Ring of Jumping": {
		"2014": {
			"spells": [
				["Jump", 0, {"self": true, "bonus": true}],
			],
		},
		"2024": {
			"spells": [
				["Jump", 0, {"self": true}],
			],
		},
	},
	# 2014 + 2024 checked: same spells; 2014 needs dim light or darkness for Dancing Lights and Light. Ball Lightning/Lightning Spheres and Shooting Stars are not spells
	"Ring of Shooting Stars": {
		"2014": {
			"power": [1, 3, "action"],
			"regain": "1d6 at dawn",
			"spells": [
				["Dancing Lights", 0, {"note": "at will, only while wearing the ring in dim light or darkness"}],
				["Light", 0, {"note": "at will, only while wearing the ring in dim light or darkness"}],
				["Faerie Fire", 1],
			],
		},
		"2024": {
			"power": [1, 3, "action"],
			"regain": "1d6 at dawn",
			"spells": [
				["Dancing Lights", 0],
				["Light", 0],
				["Faerie Fire", 1],
			],
		},
	},
	# 2014 + 2024 checked: 2014 limits it to objects not worn or carried, 2024 text has no such limit
	"Ring of Telekinesis": {
		"2014": {
			"spells": [
				["Telekinesis", 0, {"note": "at will, but only objects that aren't being worn or carried"}],
			],
		},
		"2024": {
			"spells": [
				["Telekinesis", 0],
			],
		},
	},
	# 2014 + 2024 checked: same; json has no charges (text: 3)
	"Ring of Three Wishes": {
		"all": {
			"charges": 3,
			"note": "the ring becomes nonmagical when you use the last charge; no regain",
			"spells": [
				["Wish", 1],
			],
		},
	},
	# 2024 only: 2014 text is just 'stand on liquid', no spell
	"Ring of Water Walking": {
		"2024": {
			"spells": [
				["Water Walk", 0, {"self": true}],
			],
		},
	},
	# 2014 + 2024 checked: same idea; check named differently (2014 Intelligence check, 2024 Intelligence (Arcana))
	"Amulet of the Planes": {
		"2014": {
			"spells": [
				["Plane Shift", 0, {"note": "name a location you know on another plane, then make a DC 15 Intelligence check: success casts it, failure sends you and all within 15 feet to a random destination"}],
			],
		},
		"2024": {
			"spells": [
				["Plane Shift", 0, {"note": "name a location you know on another plane, then make a DC 15 Intelligence (Arcana) check: success casts it, failure sends you and all within 15 feet to a random destination"}],
			],
		},
	},
	# 2014 + 2024 checked: same (2014 adds 'action, at will')
	"Boots of Levitation": {
		"all": {
			"spells": [
				["Levitate", 0, {"self": true}],
			],
		},
	},
	# 2014 + 2024 checked: same Gate use (2014 and 2024 both also let a matching cleric or druid cast 1st-level prepared spells free, not a named spell)
	"Candle of Invocation": {
		"all": {
			"spells": [
				["Gate", 0, {"note": "only the first time you light the candle; doing so destroys the candle"}],
			],
		},
	},
	# 2014 + 2024 checked: same
	"Cape of the Mountebank": {
		"all": {
			"spells": [
				["Dimension Door", 0, {"dawn": true}],
			],
		},
	},
	# 2014 + 2024 checked: same
	"Circlet of Blasting": {
		"all": {
			"atk": 5,
			"spells": [
				["Scorching Ray", 0, {"dawn": true}],
			],
		},
	},
	# 2024 checked: casts Knock, 10 uses. 2014 text names no spell. json has no charges (text: 10 uses)
	"Chime of Opening": {
		"2024": {
			"charges": 10,
			"note": "after the tenth use the chime cracks and becomes useless; no regain",
			"spells": [
				["Knock", 1],
			],
		},
	},
	# 2014 + 2024 checked: same
	"Cloak of Arachnida": {
		"all": {
			"dc": 13,
			"spells": [
				["Web", 0, {"dawn": true, "note": "the web fills twice its normal area"}],
			],
		},
	},
	# 2014 + 2024 checked: same
	"Cloak of the Bat": {
		"all": {
			"spells": [
				["Polymorph", 0, {"self": true, "dawn": true, "note": "only in dim light or darkness; you become a bat and keep your Intelligence, Wisdom and Charisma"}],
			],
		},
	},
	# 2014 + 2024 checked: same
	"Crystal Ball": {
		"all": {
			"dc": 17,
			"spells": [
				["Scrying", 0, {"note": "while touching the ball"}],
			],
		},
	},
	# 2014 + 2024 checked: same
	"Crystal Ball of Mind Reading": {
		"all": {
			"dc": 17,
			"spells": [
				["Scrying", 0, {"note": "while touching the ball"}],
				["Detect Thoughts", 0, {"held": "Scrying", "note": "only while scrying with the ball, on creatures you can see within 30 feet of the spell's sensor; no concentration needed, ends when scrying ends"}],
			],
		},
	},
	# 2014 + 2024 checked: same
	"Crystal Ball of Telepathy": {
		"all": {
			"dc": 17,
			"spells": [
				["Scrying", 0, {"note": "while touching the ball"}],
				["Suggestion", 0, {"dawn": true, "held": "Scrying", "note": "only while scrying with the ball, through the sensor on a creature you can see within 30 feet of it; no concentration needed, ends when scrying ends"}],
			],
		},
	},
	# 2014 + 2024 checked: same
	"Crystal Ball of True Seeing": {
		"all": {
			"dc": 17,
			"spells": [
				["Scrying", 0, {"note": "while touching the ball"}],
			],
		},
	},
	# 2024 checked: casts spells from its faces. 2014 text has a barrier, no spells. json has no charges (text: starts with 10)
	"Cube of Force": {
		"2014": {"power": [1, 5, "action"]},  # its faces, 1 to 5 charges
		"2024": {
			"dc": 17,
			"charges": 10,
			"regain": "1d6 at dawn",
			"spells": [
				["Mage Armor", 1],
				["Shield", 1],
				["Tiny Hut", 3],
				["Private Sanctum", 4],
				["Resilient Sphere", 4],
				["Wall of Force", 5],
			],
		},
	},
	# 2014 + 2024 checked: same spells and cost; 2014 gives Plane Shift a DC 17, 2024 gives no DC
	"Cubic Gate": {
		"2014": {
			"dc": 17,
			"regain": "1d3 at dawn",
			"spells": [
				["Gate", 1, {"note": "press one side"}],
				["Plane Shift", 1, {"note": "press one side twice"}],
			],
		},
		"2024": {
			"regain": "1d3 at dawn",
			"spells": [
				["Gate", 1, {"note": "press one side"}],
				["Plane Shift", 1, {"note": "press one side twice"}],
			],
		},
	},
	# 2024 only (2014 calls it Orb of Dragonkind)
	"Dragon Orb": {
		"2024": {
			"dc": 18,
			"regain": "1d4 + 3 at dawn",
			"note": "only while you control the orb (not while it has you charmed)",
			"spells": [
				["Cure Wounds", 4, {"level": 9}],
				["Daylight", 1],
				["Death Ward", 2],
				["Detect Magic", 0],
				["Scrying", 3],
			],
		},
	},
	# 2014 only (2024 calls it Dragon Orb)
	"Orb of Dragonkind": {
		"2014": {
			"dc": 18,
			"regain": "1d4 + 3 at dawn",
			"note": "only while you control the orb (not while it has you charmed)",
			"spells": [
				["Cure Wounds", 3, {"level": 5}],
				["Daylight", 1],
				["Death Ward", 2],
				["Detect Magic", 0],
				["Scrying", 3],
			],
		},
	},
	# 2014 + 2024 checked: DIFFERENT. 2024 lets extra charges raise the spell level; 2014 is 1 charge. json has no charges (text: 3)
	"Eyes of Charming": {
		"2014": {
			"dc": 13,
			"charges": 3,
			"regain": "all expended charges at dawn",
			"spells": [
				["Charm Person", 1, {"note": "on a humanoid within 30 feet that you and it can see each other"}],
			],
		},
		"2024": {
			"dc": 13,
			"charges": 3,
			"regain": "all expended charges at dawn",
			"spells": [
				["Charm Person", 1, {"up": true}],
			],
		},
	},
	# 2014 + 2024 checked: same (only the Silver Raven variant casts)
	"Figurine of Wondrous Power (Silver Raven)": {
		"all": {
			"spells": [
				["Animal Messenger", 0, {"note": "only while the figurine is in raven form, cast on the raven"}],
			],
		},
	},
	# 2014 + 2024 checked: same (2014 adds 'action, at will')
	"Hat of Disguise": {
		"all": {
			"spells": [
				["Disguise Self", 0, {"note": "ends if the hat is removed"}],
			],
		},
	},
	# 2014 + 2024 checked: same; each cast destroys one gem of the named type
	"Helm of Brilliance": {
		"all": {
			"dc": 18,
			"note": "1d10 diamonds, 2d10 rubies, 3d10 fire opals, 4d10 opals; each cast uses up one gem of the named type; when all gems are gone the helm loses its magic",
			"spells": [
				["Daylight", 0, {"gem": "opal", "note": "uses one opal"}],
				["Fireball", 0, {"gem": "fire opal", "note": "uses one fire opal"}],
				["Prismatic Spray", 0, {"gem": "diamond", "note": "uses one diamond"}],
				["Wall of Fire", 0, {"gem": "ruby", "note": "uses one ruby"}],
			],
		},
	},
	# 2014 + 2024 checked: same (2014 adds 'action, at will')
	"Helm of Comprehending Languages": {
		"all": {
			"spells": [
				["Comprehend Languages", 0],
			],
		},
	},
	# 2014 + 2024 checked: DIFFERENT. 2014: Detect Thoughts has no use limit, Suggestion once a dawn; 2024: each spell once a dawn
	"Helm of Telepathy": {
		"2014": {
			"dc": 13,
			"spells": [
				["Detect Thoughts", 0, {"note": "At will; while you concentrate, you can send telepathic messages to the creature you focus on"}],
				["Suggestion", 0, {"dawn": true, "note": "only on a creature you are focusing on with Detect Thoughts"}],
			],
		},
		"2024": {
			"dc": 13,
			"spells": [
				["Detect Thoughts", 0, {"dawn": true}],
				["Suggestion", 0, {"dawn": true}],
			],
		},
	},
	# 2014 + 2024 checked: same
	"Helm of Teleportation": {
		"all": {
			"regain": "1d3 at dawn",
			"spells": [
				["Teleport", 1],
			],
		},
	},
	# 2014 + 2024 checked: charges differ (2014 1d4 - 1, 2024 1d3); json has no charges (text gives dice, so left out of 'charges')
	"Luck Blade": {
		"2014": {
			"dice": [4, -1],
			"note": "has 1d4 - 1 charges when found; loses this property when it has no charges; no regain",
			"spells": [
				["Wish", 1, {"times": 1, "note": "once a dawn, as well as the charge"}],
			],
		},
		"2024": {
			"dice": [3, 0],
			"note": "has 1d3 charges when found; loses this property when it has no charges; no regain",
			"spells": [
				["Wish", 1, {"times": 1, "note": "once a dawn, as well as the charge"}],
			],
		},
	},
	# 2014 + 2024 checked: DIFFERENT charges and regain (3 / 1d3 in 2014, 5 / 1d4 in 2024; json has both)
	"Medallion of Thoughts": {
		"2014": {
			"dc": 13,
			"regain": "1d3 at dawn",
			"spells": [
				["Detect Thoughts", 1],
			],
		},
		"2024": {
			"dc": 13,
			"regain": "1d4 at dawn",
			"spells": [
				["Detect Thoughts", 1],
			],
		},
	},
	# 2014 + 2024 checked: DIFFERENT bead spells (2014: Branding Smite, Planar Ally, Lesser Restoration; 2024: Shining Smite, Guardian of Faith)
	"Necklace of Prayer Beads": {
		"2014": {
			"dc": "yours",
			"note": "1d4 + 2 magic beads; each bead holds one spell, cast as a bonus action, then that bead can't be used until the next dawn",
			"spells": [
				["Bless", 0, {"dawn": true, "bonus": true, "note": "Bead of Blessing"}],
				["Cure Wounds", 0, {"level": 2, "dawn": true, "bonus": true, "note": "Bead of Curing (this or Lesser Restoration)"}],
				["Lesser Restoration", 0, {"dawn": true, "bonus": true, "note": "Bead of Curing (this or Cure Wounds)"}],
				["Greater Restoration", 0, {"dawn": true, "bonus": true, "note": "Bead of Favor"}],
				["Branding Smite", 0, {"dawn": true, "bonus": true, "note": "Bead of Smiting"}],
				["Planar Ally", 0, {"dawn": true, "bonus": true, "note": "Bead of Summons"}],
				["Wind Walk", 0, {"dawn": true, "bonus": true, "note": "Bead of Wind Walking"}],
			],
		},
		"2024": {
			"dc": "yours",
			"note": "1d4 + 2 magic beads; each bead holds one spell, cast as a bonus action, then that bead can't be used until the next dawn",
			"spells": [
				["Bless", 0, {"dawn": true, "bonus": true, "note": "Bead of Blessing"}],
				["Cure Wounds", 0, {"level": 2, "dawn": true, "bonus": true, "note": "Bead of Curing"}],
				["Greater Restoration", 0, {"dawn": true, "bonus": true, "note": "Bead of Favor"}],
				["Shining Smite", 0, {"dawn": true, "bonus": true, "note": "Bead of Smiting"}],
				["Guardian of Faith", 0, {"dawn": true, "bonus": true, "note": "Bead of Summons"}],
				["Wind Walk", 0, {"dawn": true, "bonus": true, "note": "Bead of Wind Walking"}],
			],
		},
	},

	# 2014 + 2024 checked: same; six large stars act as charges (json has none), 1d6 come back at dusk
	"Robe of Stars": {
		"all": {
			"charges": 6,
			"regain": "1d6 removed stars at dusk",
			"spells": [
				["Magic Missile", 1, {"level": 5, "note": "removes one of the six large stars"}],
			],
		},
	},
	# 2014 + 2024 checked: same
	"Rod of Alertness": {
		"all": {
			"spells": [
				["Detect Evil and Good", 0],
				["Detect Magic", 0],
				["Detect Poison and Disease", 0],
				["See Invisibility", 0],
			],
		},
	},
	# 2024 only: "roll 1d20. On a 1, the rod disappears"
	"Rod of Resurrection": {
		"2024": {
			"note": "last charge spent: roll a d20, on a 1 the rod disappears in a harmless burst of radiance",
			"spells": [
				["Heal", 1],
				["Resurrection", 5],
			],
		},
	},
	# 2024 only
	"Sending Stones": {
		"2024": {
			"spells": [
				["Sending", 0, {"dawn": true, "note": "only to whoever has the other stone; once a dawn for the pair"}],
			],
		},
	},
	# 2014 + 2024 checked: same
	"Trident of Fish Command": {
		"all": {
			"dc": 15,
			"regain": "1d3 at dawn",
			"spells": [
				["Dominate Beast", 1, {"note": "only on a beast that has a swimming speed"}],
			],
		},
	},
	# 2014 + 2024 checked: same
	"Wind Fan": {
		"all": {
			"dc": 13,
			"spells": [
				["Gust of Wind", 0, {"tear": true, "note": "using it again before the next dawn: each time a cumulative 20 percent chance it fails and tears into nonmagical tatters"}],
			],
		},
	},
	# Powers of their own that aren't spells (POWERS), each against both years' text (2026-12-25).
	"Mace of Terror": {"all": {"dc": 15, "spells": [["Wave of Terror", 1]]}},
	"Pipes of Haunting": {"all": {"dc": 15, "spells": [["Haunting Tune", 1]]},
		"2014": {"dc": 15, "spells": [["Haunting Tune", 1, {"note": "only if you're proficient with wind instruments"}]]}},
	"Horn of Blasting": {"2014": {"dc": 15, "spells": [["Thunderous Blast", 0, {"bursts": ["10d6", "fire"], "note": "each time, 20 in 100 that the horn explodes: 10d6 fire to you, and it's gone"}]]},
		"2024": {"dc": 15, "spells": [["Thunderous Blast", 0, {"bursts": ["10d6", "force"], "note": "each time, 20 in 100 that the horn explodes: 10d6 force to you, and it's gone"}]]}},
	"Wand of Paralysis": {"all": {"dc": 15, "note": "last charge spent: roll a d20, on a 1 the wand crumbles into ashes and is destroyed", "spells": [["Paralyzing Ray", 1]]}},
	"Ring of the Ram": {"all": {"atk": 7, "spells": [["Ram's Head", 1, {"each": true, "max": 3}]]}},
	"Javelin of Lightning": {"2014": {"dc": 13, "spells": [["Bolt of Lightning", 0, {"dawn": true, "note": "for those in the line but your target; then throw it at your target: 4d6 lightning more if it hits"}]]},
		"2024": {"dc": 13, "spells": [["Bolt of Lightning", 0, {"dawn": true, "note": "in place of an attack: your target and all in the line, up to 120 ft"}]]}},
	# "They detonate as a level 3 Fireball": thrown, not cast. Each more bead a level more (2024: 1d6 more, 12d6 at most).
	"Necklace of Fireballs": {"2014": {"dice": [6, 3], "dc": 15, "spells": [["Fireball", 1, {"up": true, "ft": 60, "uncast": true, "note": "a bead each; each more, a level higher"}]]},
		"2024": {"dice": [6, 3], "dc": 15, "spells": [["Fireball", 1, {"up": true, "max": 5, "ft": 60, "uncast": true, "note": "a bead each; each more, 1d6 more"}]]}},
	"Talisman of Pure Good": {"2014": {"dc": 20, "note": "last charge spent: the talisman is destroyed", "spells": [["Flaming Fissure", 1, {"note": "only if it's evil"}]]},
		"2024": {"dc": 20, "note": "last charge spent: the talisman is destroyed", "spells": [["Pure Rebuke", 1]]}},
	"Talisman of Ultimate Evil": {"2014": {"dc": 20, "note": "last charge spent: the talisman is destroyed", "spells": [["Flaming Fissure", 1, {"note": "only if it's good"}]]},
		"2024": {"dc": 20, "note": "last charge spent: the talisman is destroyed", "spells": [["Ultimate End", 1]]}},
	"Rod of Lordly Might": {"all": {"dc": 17, "spells": [["Terrify", 0, {"dawn": true}]]}},
	"Rod of Rulership": {"all": {"dc": 15, "spells": [["Command Obedience", 0, {"dawn": true}]]}},
	# Only once it's drunk (core/item_play.gd POTIONS): the hour it lasts, or 2024's one cast.
	"Potion of Animal Friendship": {"2014": {"dc": 13, "spells": [["Animal Friendship", 0, {"drunk": "Potion of Animal Friendship", "note": "at will while the potion lasts"}]]},
		"2024": {"dc": 13, "spells": [["Animal Friendship", 0, {"drunk": "Potion of Animal Friendship", "once": true, "level": 3, "note": "once: you drank the potion"}]]}},
	"Bead of Force": {"all": {"dc": 15, "spells": [["Bead of Force", 0, {"used_up": true}]]}},
	"Iron Bands": {"all": {"atk": "dex", "spells": [["Bands of Binding", 0, {"dawn": true}]]}},
	"Gem of Brightness": {"all": {"dc": 15, "note": "last charge spent: it's a nonmagical jewel worth 50 gp", "spells": [["Brilliant Beam", 1], ["Blinding Flare", 5]]}},
	"Staff of Thunder and Lightning": {"all": {"dc": 17, "spells": [["Lightning Strike", 0, {"dawn": true}], ["Thunderclap", 0, {"dawn": true}]]}},
	"Thunderous Greatclub": {"2024": {"dc": 15, "spells": [["Clap of Thunder", 0], ["Earthquake (Greatclub)", 0, {"dawn": true, "dc": 20}]]}},
	"Nine Lives Stealer": {"all": {"dice": [8, 1], "power": [1, 1, "hit"], "spells": []}},  # Use on its card once it has slain (core/item_rules.gd RIDERS)
	"Pearl of Power": {"all": {"spells": [["Regain a Slot", 0, {"dawn": true}]]}},
	"Rope of Entanglement": {"all": {"dc": 15, "spells": [["Entangle with the Rope", 0]]}},
}
# Left out on purpose: the Wand of Wonder (its spell is random: the DM rolls on its table). What else the check of every item's text left out, and why:
# ---- Checked and LEFT OUT (not a named spell cast by the user), for the record:
# Staff of Swarming Insects Insect Cloud, Ring of Shooting Stars Ball Lightning/Lightning Spheres and Shooting Stars,
# Ring of Djinni Summoning, Ring of Invisibility, Staff of Charming reflect enchantment, Chime of Opening 2014 (no spell named).
# Named spell but not cast by the user: Elemental Gem and Bowl/Brazier/Censer/Stone of Commanding Elementals (2014: "as if you had cast conjure elemental"),
# Plate Armor of Etherealness and Half Plate Armor of Etherealness ("gain the effect of the etherealness spell"), Oil of Etherealness,
# Oil of Slipperiness, Potions of Speed/Heroism/Mind Reading/Clairvoyance/Gaseous Form/Growth/Diminution (gain the effect of a spell),
# Efreeti Bottle (the efreeti casts Wish), Deck of Many Things 2014 / Mysterious Deck 2024 (a card grants Wish 1d3 times).
# Spell storage / absorption (no named spell): Ring of Spell Storing, Ioun Stone (Reserve), Rod of Absorption, Ring of Spell Turning.
# Spell Scroll: handled separately.

# Casts from items under way (ui/sheet.gd cast_from_item): their spells aren't swept away meanwhile,
# by this sheet or another of the same character (the table view has two).
static var casting := 0

const _RUNS := "It moves away from you as far as it can on each of its turns, and never willingly to within 30 ft. No reactions; its action is only Dash, or getting free."
const _RUNS_24 := "It moves away from you as far as it can on each of its turns. No opportunity attacks; its action is only Dash, or getting free."
const _GONE := "it falls into the fissure and is destroyed"
# An item's own power with a save or an attack roll, written as the free rules' spells are (data/srd_spells.json), so the
# sheet aims or places it, rolls it and sends it to the DM the same way (SPELLS says what it takes, power_of fills in the
# rest). sc: what a failed save does beside the damage, or a hit's, as data/in_app.json's save_cond (core/in_app.gd). turns 10: a minute.
# resave: "at the end of each of its turns, it can repeat the saving throw": the DM gets a line for it then.
const POWERS := {
	"Regain a Slot": {"all": {"range": {"origin": "Self"}}},  # ui/sheet.gd cast_from_item
	"Wave of Terror": {"all": {"save": "wis", "range": {"origin": "Self", "feet": 0, "aoeType": "Sphere", "aoeValue": 30}},
		"2014": {"sc": {"cond": ["Frightened"], "turns": 10, "resave": true, "pick": true, "not_me": true, "note": _RUNS}},
		"2024": {"sc": {"cond": ["Frightened"], "turns": 10, "resave": true, "pick": true, "not_me": true, "note": _RUNS_24}}},
	"Haunting Tune": {"all": {"save": "wis", "range": {"origin": "Self", "feet": 0, "aoeType": "Sphere", "aoeValue": 30},
		"sc": {"cond": ["Frightened"], "turns": 10, "resave": true, "pick": true, "not_me": true, "note": "One that saves is immune to these pipes for 24 hours."}}},
	"Thunderous Blast": {"all": {"save": "con", "range": {"origin": "Self", "feet": 0, "aoeType": "Cone", "aoeValue": 30}, "description": "Half as much damage on a success.",
			"damage": {"dice": "5d6", "type": "thunder"}, "sc": {"cond": ["Deafened"], "turns": 10, "note": "Made of glass or crystal: disadvantage, and 10d6."}},
		"2024": {"damage": {"dice": "5d8", "type": "thunder"}, "sc": {"cond": ["Deafened"], "turns": 10}}},
	"Cone of Fear": {"2014": {"save": "wis", "range": {"origin": "Self", "feet": 0, "aoeType": "Cone", "aoeValue": 60}, "sc": {"cond": ["Frightened"], "turns": 10, "resave": true, "note": _RUNS}}},
	"Paralyzing Ray": {"all": {"save": "con", "range": {"origin": "Ranged", "feet": 60}, "sc": {"cond": ["Paralyzed"], "turns": 10, "resave": true}}},
	"Ram's Head": {"all": {"attack": "ranged", "range": {"origin": "Ranged", "feet": 60}, "damage": {"dice": "2d10", "type": "force"},
		"sc": {"fail": "pushed %d ft away from you"}}},
	"Bolt of Lightning": {"2014": {"castingTime": "with an attack", "spare": true, "save": "dex", "range": {"origin": "Self", "feet": 0, "aoeType": "Line", "aoeValue": 120}, "damage": {"dice": "4d6", "type": "lightning"},
			"description": "Half as much damage on a success. A line 5 feet wide."},
		"2024": {"castingTime": "1 attack", "save": "dex", "range": {"origin": "Self", "feet": 0, "aoeType": "Line", "aoeValue": 120}, "damage": {"dice": "4d6", "type": "lightning"},
			"description": "Half as much damage on a success. A line 5 feet wide."}},
	"Flaming Fissure": {"2014": {"save": "dex", "range": {"origin": "Ranged", "feet": 120}, "sc": {"fail": _GONE}}},
	"Pure Rebuke": {"2024": {"save": "dex", "range": {"origin": "Ranged", "feet": 120}, "sc": {"fail": _GONE, "note": "On a success: 4d6 psychic instead."}}},
	"Ultimate End": {"2024": {"save": "dex", "range": {"origin": "Ranged", "feet": 120}, "sc": {"fail": _GONE, "note": "On a success: 4d6 psychic instead."}}},
	"Terrify": {"all": {"save": "wis", "range": {"origin": "Self", "feet": 0, "aoeType": "Sphere", "aoeValue": 30}, "sc": {"cond": ["Frightened"], "turns": 10, "resave": true, "not_me": true}}},
	"Command Obedience": {"all": {"save": "wis", "range": {"origin": "Self", "feet": 0, "aoeType": "Sphere", "aoeValue": 120},
		"sc": {"cond": ["Charmed"], "pick": true, "not_me": true, "note": "For 8 hours. Over if you or your friends harm it, or it's told to do something against its nature."}}},
	"Bead of Force": {"all": {"save": "dex", "range": {"origin": "Ranged", "feet": 60, "aoeType": "Sphere", "aoeValue": 10}, "damage": {"dice": "5d4", "type": "force"},
		"sc": {"fail": "trapped in a sphere of force for 1 minute (those who save, or are partly out of it, are pushed out)"}}},
	"Bands of Binding": {"all": {"attack": "ranged", "range": {"origin": "Ranged", "feet": 60},
		"sc": {"cond": ["Restrained"], "note": "Huge or smaller. Until you let it go (a bonus action), or the bands break (an action, a DC 20 Strength check: one try a day)."}}},
	"Brilliant Beam": {"all": {"save": "con", "range": {"origin": "Ranged", "feet": 60}, "sc": {"cond": ["Blinded"], "turns": 10, "resave": true}}},
	"Blinding Flare": {"all": {"save": "con", "range": {"origin": "Self", "feet": 0, "aoeType": "Cone", "aoeValue": 30}, "sc": {"cond": ["Blinded"], "turns": 10, "resave": true}}},
	"Lightning Strike": {"all": {"save": "dex", "range": {"origin": "Self", "feet": 0, "aoeType": "Line", "aoeValue": 120}, "damage": {"dice": "9d6", "type": "lightning"},
		"description": "Half as much damage on a success. A line 5 feet wide."}},
	"Thunderclap": {"all": {"save": "con", "range": {"origin": "Self", "feet": 0, "aoeType": "Sphere", "aoeValue": 60}, "damage": {"dice": "2d6", "type": "thunder"},
		"description": "Half as much damage on a success.", "sc": {"cond": ["Deafened"], "turns": 10, "not_me": true}}},
	"Clap of Thunder": {"2024": {"save": "str", "range": {"origin": "Self", "feet": 0, "aoeType": "Cone", "aoeValue": 30}, "sc": {"cond": ["Prone"]}}},
	"Earthquake (Greatclub)": {"2024": {"save": "dex", "range": {"origin": "Self", "feet": 0, "aoeType": "Sphere", "aoeValue": 50},
		"sc": {"cond": ["Prone"], "note": "On the ground there. Concentrating: a DC 20 Constitution save too, or it's broken. Structures there take 50 bludgeoning. You may open a fissure too, 30 ft deep and 10 ft wide: the DM asks those on it."}}},
	"Elemental Compulsion": {"2024": {"save": "wis", "range": {"origin": "Ranged", "feet": 60},
		"sc": {"cond": ["Charmed"], "turns": 1, "till": "start", "note": "An Elemental. You say what it does with its move and action on its next turn."}}},
	# The robe's switch (core/item_play.gd) sends it (ui/sheet.gd _dazzles).
	"Dazzling Hues": {"all": {"save": "wis", "range": {"origin": "Self", "feet": 0, "aoeType": "Sphere", "aoeValue": 30},
		"sc": {"cond": ["Stunned"], "turns": 1, "till": "end", "pick": true, "not_me": true, "note": "Those who can see you, until the end of your next turn."}}},
	"Entangle with the Rope": {"all": {"save": "dex", "range": {"origin": "Ranged", "feet": 20},
		"sc": {"cond": ["Restrained"], "note": "Until it gets free (an action, a DC 15 Strength or Dexterity check) or you let it go (a bonus action)."}}},
}

# One of POWERS as a spell's entry, for a year ({} for a name that isn't one, or not that year's).
static func power_of(name: String, year: String) -> Dictionary:
	var e: Dictionary = POWERS.get(name, {})
	if not (e.has("all") or e.has(year)):
		return {}
	var out := {"name": name, "level": 0, "castingTime": "1 action", "components": "", "duration": "", "concentration": false, "ritual": false, "healing": null,
		"attack": null, "save": null, "damage": null, "description": "", "sc": {}, "power": true}
	out.merge((e.get("all", {}) as Dictionary).duplicate(true), true)
	out.merge((e.get(year, {}) as Dictionary).duplicate(true), true)
	return out

# Spell scrolls: the spell's save DC and attack bonus by its level (SRD 5.1's table; SRD 5.2 gives
# Cantrip and Level 1, 13 and +5, the same).
const SCROLL := [[13, 5], [13, 5], [13, 5], [15, 7], [15, 7], [17, 9], [17, 9], [18, 10], [18, 10], [19, 11]]

static func year_of(ch: Dictionary) -> String:
	return "2024" if Edition.of(ch) == "2024" else "2014"

# The longest family the name starts with ("Crystal Ball of Mind Reading", not "Crystal Ball").
static func family(name: String) -> String:
	var n := name.strip_edges()
	var best := ""
	for k in SPELLS:
		if n.begins_with(k) and str(k).length() > best.length():
			best = k
	return best

# A Ring of Elemental Command's plane, by its name ("Ring of Elemental Command (Fire)"): the DM's
# pick (core/item_rules.gd choices). "" when the name doesn't say.
const PLANES := ["Air", "Earth", "Fire", "Water"]
static func plane_of(name: String) -> String:
	for p in PLANES:
		if name.contains("(" + p) or name.contains(p + ")"):
			return p
	return ""

static func entry(fam: String, year: String) -> Dictionary:
	var e: Dictionary = SPELLS.get(fam, {})
	if e.is_empty():
		return {}
	var out: Dictionary = (e.get("all", {}) as Dictionary).duplicate(true)
	out.merge(e.get(year, {}), true)
	return out

# The spell a scroll holds, by its name ("Spell Scroll (Fireball)", "Spell Scroll of Web",
# "Spell Scroll (1st Level): Magic Missile"), or "" when the name doesn't say.
static func scroll_spell(name: String, year: String) -> String:
	var n := name.strip_edges()
	if not n.begins_with("Spell Scroll"):
		return ""
	var rest := n.substr(12)
	for part in RegEx.create_from_string("[(),:;]").sub(rest, "|", true).split("|", false):
		var p := part.strip_edges()
		if p.begins_with("of "):
			p = p.substr(3)
		if p == "" or RegEx.create_from_string("(?i)^(cantrip|level \\d|\\d(st|nd|rd|th) level)$").search(p) != null:
			continue
		var sp := SrdSpells.find(p, year)
		if not sp.is_empty():
			return str(sp.name)
	return ""

static func is_scroll(it: Dictionary) -> bool:
	return str(it.get("name", "")).strip_edges().begins_with("Spell Scroll")

# d dice of so many sides, rolled once for an item: by its id, so every device and both sheets of the character
# get the same ones, with nothing to save.
const NEVER := "they never come back"  # the charges it rolled for an item (options; core/refresh.gd keeps them)
static func _rolled(it: Dictionary, what: String, d: int, sides: int, more := 0) -> int:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(str(it.get("id", "")) + what)
	for i in d:
		more += rng.randi_range(1, sides)
	return maxi(0, more)

# A Helm of Brilliance's gems (both years: 1d10 diamonds, 2d10 rubies, 3d10 fire opals, 4d10 opals), each cast
# one fewer (spend): {gem: how many}.
const GEMS := {"diamond": 1, "ruby": 2, "fire opal": 3, "opal": 4}
static func gems(it: Dictionary) -> Dictionary:
	if it.get("gems") is Dictionary:
		return it.gems
	var out := {}
	for g in GEMS:
		out[g] = _rolled(it, g, GEMS[g], 10)
	return out

static func gem_words(n: int, gem: String) -> String:
	return "%d %s" % [n, gem if n == 1 else ("rubies" if gem == "ruby" else gem + "s")]

# The power of an item's own that isn't a spell ([fewest, most, what it takes]: SPELLS), [] with none.
static func power(ch: Dictionary, it: Dictionary) -> Array:
	return entry(family(str(it.get("name", ""))), year_of(ch)).get("power", [])

# Charges left and the most: [left, max], [0, 0] with none.
static func charges(it: Dictionary) -> Array:
	var c = it.get("charges")
	if c is Dictionary and U.num(c.get("max")) > 0:
		return [int(U.num(c.max)) - int(U.num(c.get("used"))), int(U.num(c.max))]
	return [0, 0]

# Cast only while it's worn ("while wearing this circlet", both years): from the pack it says so (why_not), with Equip
# beside it on your turn. A wand, staff, rod or orb is "while holding it": taken out as you cast, so it isn't asked.
const WORN := ["Ring of ", "Amulet of ", "Boots of ", "Cape of ", "Circlet of ", "Cloak of ", "Eyes of ", "Hat of ", "Helm of ", "Medallion of ",
	"Necklace of Prayer", "Robe of "]
static func unworn(it: Dictionary) -> bool:
	return not U.truthy(it.get("equipped")) and WORN.any(func(w): return family(str(it.get("name", ""))).begins_with(w))

# A potion you cast from once it's drunk: 1 it is (this very one), 0 not yet; -1 for any other item.
static func _drunk(ch: Dictionary, it: Dictionary) -> int:
	var fam := family(str(it.get("name", "")))
	if fam != "Potion of Animal Friendship":
		return -1
	return 1 if str(load("res://core/item_play.gd").drunk(ch, fam).get("id", "")) == str(it.get("id", "-")) else 0

# What this character can cast from their items now: [{key, id (the item's), item (its name),
# spell, sp (the free rules' spell), cost, more, dc, atk, left, max, scroll, off (not worn)}], in the gear's order.
# An item that needs attunement needs it; a scroll naming no spell comes with spell "".
static func options(ch: Dictionary) -> Array:
	var y := year_of(ch)
	var out := []
	for it in U.ag(ch, "items"):
		var name := str(it.get("name", ""))
		var drunk := _drunk(ch, it)
		if int(U.num(it.get("quantity", 1))) <= 0 and drunk != 1:
			continue
		if drunk == 0:  # a potion still in its bottle
			continue
		if U.truthy(it.get("requiresAttunement")) and not U.truthy(it.get("attuned")):
			continue
		var id := str(it.get("id", ""))
		var ch2 := charges(it)
		if is_scroll(it):
			var sn := scroll_spell(name, y)
			var sp := SrdSpells.find(sn, y) if sn != "" else {}
			var lv := int(sp.get("level", 0)) if not sp.is_empty() else 0
			out.append({"key": "%s:%s" % [id, sn], "id": id, "item": name, "spell": sn, "sp": sp, "cost": 0, "more": {}, "scroll": true,
				"dc": SCROLL[clampi(lv, 0, 9)][0], "atk": SCROLL[clampi(lv, 0, 9)][1], "left": int(U.num(it.get("quantity", 1))), "max": 0})
			continue
		var e := entry(family(name), y)
		if e.is_empty():
			continue
		if int(e.get("charges", 0)) > 0 and not (it.get("charges") is Dictionary):
			# Charges the item's entry hadn't got: on the item now, to count down and come back.
			it["charges"] = {"max": int(e.charges), "used": 0, "resetText": str(e.get("regain", "")), "reset": "dawn" if str(e.get("regain", "")) != "" else "other"}
			ch2 = charges(it)
		elif e.has("dice") and not (it.get("charges") is Dictionary):
			it["charges"] = {"max": _rolled(it, "charges", 1, int(e.dice[0]), int(e.dice[1])), "used": 0, "resetText": NEVER, "reset": "other"}
			ch2 = charges(it)
		if str(e.get("atk", "")) == "dex":  # "your Dexterity modifier plus your proficiency bonus"
			var c: Dictionary = load("res://core/engine.gd").compute(ch)
			e["atk"] = int(c.abilities.dex.mod) + int(c.profBonus)
		var plane := plane_of(name)
		for row in e.get("spells", []):
			var sp := power_of(str(row[0]), y)
			if sp.is_empty():
				sp = SrdSpells.find(str(row[0]), y)
			if sp.is_empty():
				continue
			var more: Dictionary = (row[2] as Dictionary).duplicate() if row.size() > 2 else {}
			# A Ring of Elemental Command: only its own plane's spells.
			var rn := str(more.get("note", ""))
			if PLANES.any(func(p): return rn.begins_with(p + " ring") and p != plane):
				continue
			if str(e.get("note", "")) != "":
				more["item_note"] = str(e.note)
			if more.get("bonus", false):
				sp = sp.merged({"castingTime": "1 bonus action"}, true)
			if more.has("ft"):
				sp = sp.merged({"range": U.dg(sp, "range").merged({"feet": int(more.ft)}, true)}, true)
			if more.has("size"):  # a bigger area than the spell's own (2024's Wand of Fear: a 60-foot Cone)
				sp = sp.merged({"range": U.dg(sp, "range").merged({"aoeValue": int(more.size)}, true)}, true)
			if more.get("uncast", false):
				sp = sp.merged({"power": true}, true)
			if more.has("gem"):
				more["gems"] = int(gems(it).get(more.gem, 0))
			if more.get("tear", false):
				more["torn"] = mini(100, 20 * int(U.dg(U.dg(ch, "state"), "itemDawn").get("%s:%s" % [id, str(row[0])], 0)))
			out.append({"key": "%s:%s" % [id, str(row[0])], "id": id, "item": name, "spell": str(sp.name), "sp": sp, "cost": int(row[1]), "more": more,
				"scroll": false, "dc": more.get("dc", e.get("dc")), "atk": e.get("atk"), "left": ch2[0], "max": ch2[1], "off": unworn(it)})
	return out

# The spell's level for `n` charges (n = cost: its lowest).
static func level_for(o: Dictionary, n: int) -> int:
	var more: Dictionary = o.more
	var base := int(more.get("level", int(o.sp.get("level", 0))))
	if more.get("per_level", false):
		return maxi(base, n / maxi(1, int(o.cost)))
	if more.get("up", false):
		return base + maxi(0, n - int(o.cost))
	return base

# The most charges one cast may take now (cost when it can't take more).
static func most(o: Dictionary) -> int:
	var more: Dictionary = o.more
	var top := int(o.left) if int(o.max) > 0 else int(o.cost)
	if more.get("up", false) or more.get("each", false):
		if more.has("max"):
			top = mini(top, int(more.max))
		if more.has("max_level"):
			top = mini(top, int(o.cost) + int(more.max_level) - level_for(o, int(o.cost)))
		return maxi(int(o.cost), top)
	if more.get("per_level", false):
		var ml := int(more.get("max_level", 9))
		return maxi(int(o.cost) * int(o.sp.get("level", 1)), mini(top - top % maxi(1, int(o.cost)), int(o.cost) * ml))
	return int(o.cost)

# The fewest charges (a per-level spell: its own level's).
static func least(o: Dictionary) -> int:
	if o.more.get("per_level", false):
		return int(o.cost) * maxi(1, int(o.sp.get("level", 1)))
	return int(o.cost)

# Can it be cast now: charges, the scroll, once a dawn. "" if so, else why not.
static func why_not(ch: Dictionary, o: Dictionary) -> String:
	if o.get("off", false):
		return "Not worn: put it on (Equip) to use it."
	if load("res://core/item_rules.gd").merged(ch) and not o.more.has("drunk"):  # (a potion drunk isn't gear)
		return "Merged into your beast's shape: it works again once you're out of it."
	if str(o.spell) == "":
		return "Its spell isn't named: write it in the item's name, as \"Spell Scroll (Fireball)\"."
	if o.get("scroll", false) and scroll_class(ch, o).is_empty():
		return "%s isn't on your class's spell list, so the scroll's writing means nothing to you." % str(o.spell)
	if o.more.get("dawn", false) or int(o.more.get("times", 0)) > 0:
		var used := int(U.dg(U.dg(ch, "state"), "itemDawn").get(str(o.key), 0))
		if used >= maxi(1, int(o.more.get("times", 1))):
			return "Used: it comes back at dawn (a long rest)."
	if o.more.has("held") and str(U.orv(U.dg(ch, "state").get("concentration"), "")) != str(o.more.held):
		return "Only while you're scrying with it: cast %s first." % str(o.more.held)
	if int(o.more.get("gems", 1)) <= 0:
		return "None left in the helm: it takes a %s." % str(o.more.gem)
	if int(o.cost) > 0 and int(o.left) < least(o):
		return "No charges left." if int(o.left) <= 0 else "Not enough charges (%d left)." % int(o.left)
	return ""

# The spell as one of the character's own for the cast (ui/sheet.gd cast_from_item): the free
# rules' spell, prepared, no slot; item: {id, key, name, dc, atk, n (charges), level, scroll, dawn}.
static func spell_entry(ch: Dictionary, o: Dictionary, n: int) -> Dictionary:
	var e: Dictionary = (o.sp as Dictionary).duplicate(true)
	if e.is_empty():
		return {}
	var mine := _caster(ch)
	e["prepared"] = true
	e["usesSlot"] = false
	e["source"] = "item"
	if o.more.has("held"):  # no concentration of its own: it ends with the one it goes by (a Crystal Ball's Scrying)
		e["concentration"] = false
		e["held"] = str(o.more.held)
	if o.more.get("self", false):
		e["range"] = {"origin": "Self"}  # only on you (Boots of Levitation): nothing to aim at
	if o.more.get("each", false):  # each charge, its dice again, and 5 ft further (the Ring of the Ram)
		e.damage["dice"] = "%dd%s" % [int(str(e.damage.dice).get_slice("d", 0)) * n, str(e.damage.dice).get_slice("d", 1)]
		e.sc["fail"] = str(e.sc.fail) % (5 * n)
	e["item"] = {"id": str(o.id), "key": str(o.key), "drunk": str(o.more.get("drunk", "")) if o.more.get("once", false) else "", "name": str(o.item), "n": n, "level": level_for(o, n), "scroll": o.scroll, "used_up": o.more.get("used_up", false),
		"dawn": o.more.get("dawn", false) or o.more.get("tear", false) or int(o.more.get("times", 0)) > 0,
		"times": 99 if o.more.get("tear", false) else maxi(1, int(o.more.get("times", 1))), "gem": str(o.more.get("gem", "")),
		"dc": null if o.get("dc") == null or str(o.dc) == "yours" else int(o.dc),
		"atk": null if o.get("atk") == null or str(o.atk) == "yours" else int(o.atk)}
	if o.get("scroll", false):
		var sc := scroll_class(ch, o)
		if sc.get("spellcasting") is Dictionary and str(sc.spellcasting.get("ability", "")) != "":
			mine = str(sc.spellcasting.ability)  # the check uses the ability of the class whose list has it
		elif SUB_LIST.has(str(U.orv(sc.get("subclass"), "")).to_lower()):
			mine = "int"
	# No spellcasting ability (a fighter's Ring of Shooting Stars): +0 and the proficiency bonus, both years ("none"
	# is no ability: core/engine.gd counts +0 for it), not Charisma.
	e["ability"] = mine if mine != "" else "none"
	return e

# Subclasses that cast from another class's list (both years).
const SUB_LIST := {"eldritch knight": "Wizard", "arcane trickster": "Wizard"}

# A scroll's spell on your class's list: that class's entry; {} when none has it (SRD 5.1 and 5.2
# Spell Scroll: "If the spell is on your class's spell list, you can read the scroll … Otherwise,
# the scroll is unintelligible"; Duet, 2026-12-17). {"any": true} when the spell's lists aren't
# known, or it's already one of your own spells (a Bard's Magical Secrets, a patron's list).
static func scroll_class(ch: Dictionary, o: Dictionary) -> Dictionary:
	var lists = (o.get("sp", {}) as Dictionary).get("classes") if o.get("sp") is Dictionary else null
	if not (lists is Array) or (lists as Array).is_empty():
		return {"any": true}
	var nm := str(o.get("spell", "")).to_lower()
	for c in U.ag(ch, "classes"):
		if c is Dictionary and (str(c.get("name", "")) in lists or str(SUB_LIST.get(str(U.orv(c.get("subclass"), "")).to_lower(), "")) in lists):
			return c
	for sp in U.ag(ch, "spells"):
		if sp is Dictionary and str(sp.get("name", "")).to_lower() == nm and str(sp.get("source", "")) != "item":
			return {"any": true}
	return {}

# The level of a warlock spell's scroll that your Mystic Arcanum reaches, 0 with none: up to there you "can normally
# cast", so reading it asks for no check (the user's ruling, 2026-12-29: docs/srd-rulings.md).
static func scroll_arcanum(ch: Dictionary, o: Dictionary) -> int:
	if not "Warlock" in U.ag(U.dg(o, "sp"), "classes"):
		return 0
	var top := 0
	for c in U.ag(ch, "classes"):
		if c is Dictionary and str(c.get("name", "")).strip_edges().to_lower() == "warlock":
			top = maxi(top, load("res://core/spell_list.gd").arcanum(int(U.num(c.get("level")))))
	return top

static func _caster(ch: Dictionary) -> String:
	for c in U.ag(ch, "classes"):
		if c.get("spellcasting") is Dictionary and str(c.spellcasting.get("ability", "")) != "":
			return str(c.spellcasting.ability)
	return ""

# Spend what the cast takes (core/play.gd cast): its charges, the scroll, or its once a dawn.
# False when it can't.
# Gives back what spend() took (a spell attack's to-hit pad closed: not cast; the review,
# 2026-12-17). The words for it ("your Spell Scroll (Fire Bolt)"), or "".
static func unspend(ch: Dictionary, isp: Dictionary) -> String:
	if isp.has("res"):
		var tr = load("res://core/play.gd")._target(ch, str(isp.res))
		if not (tr is Dictionary) or int(U.num(tr.get("used"))) <= 0:
			return ""
		load("res://core/play.gd").set_used(ch, str(isp.res), int(U.num(tr.used)) - 1)
		return "your use for %s" % str(isp.get("name", "it"))
	var it = null
	for x in U.ag(ch, "items"):
		if str(x.get("id", "")) == str(isp.get("id", "")):
			it = x
	if not (it is Dictionary):
		return ""
	if isp.get("scroll", false) or isp.get("used_up", false):
		it["quantity"] = int(U.num(it.get("quantity", 0))) + 1
		return "your %s" % str(it.get("name", "scroll"))
	if str(isp.get("gem", "")) != "":
		it["gems"] = gems(it)
		it.gems[isp.gem] = int(it.gems.get(isp.gem, 0)) + 1
		return "your %s's %s" % [str(it.get("name", "")), str(isp.gem)]
	var n := int(isp.get("n", 0))
	if isp.get("dawn", false) and ch.get("state") is Dictionary and ch.state.get("itemDawn") is Dictionary:
		var k := str(isp.get("key", ""))
		if int(ch.state.itemDawn.get(k, 0)) > 0:
			ch.state.itemDawn[k] = int(ch.state.itemDawn[k]) - 1
	var c = it.get("charges")
	if n > 0 and c is Dictionary:
		c["used"] = maxi(0, int(U.num(c.get("used"))) - n)
		return "%d charge%s of your %s" % [n, "" if n == 1 else "s", str(it.get("name", ""))]
	return "your %s's use" % str(it.get("name", ""))

static func spend(ch: Dictionary, isp: Dictionary) -> bool:
	if isp.has("res"):  # a class feature's own use, no item (ui/sheet.gd cast_by)
		return load("res://core/class_play.gd").spend_one(ch, str(isp.res))
	var it = null
	for x in U.ag(ch, "items"):
		if str(x.get("id", "")) == str(isp.get("id", "")):
			it = x
	if not (it is Dictionary):
		return false
	if str(isp.get("drunk", "")) != "":  # 2024's Potion of Animal Friendship: its one cast
		load("res://core/item_play.gd").drunk_done(ch, str(isp.drunk))
		return true
	if isp.get("scroll", false) or isp.get("used_up", false):
		if int(U.num(it.get("quantity", 1))) <= 0:
			return false
		it["quantity"] = int(U.num(it.get("quantity", 1))) - 1
		return true
	if str(isp.get("gem", "")) != "":
		it["gems"] = gems(it)
		if int(it.gems.get(isp.gem, 0)) <= 0:
			return false
		it.gems[isp.gem] = int(it.gems[isp.gem]) - 1
	var n := int(isp.get("n", 0))
	if isp.get("dawn", false):
		# Once (or so many times) a dawn; with a charge too (a Luck Blade's Wish): both.
		var st: Dictionary = ch.state if ch.get("state") is Dictionary else {}
		ch["state"] = st
		if not (st.get("itemDawn") is Dictionary):
			st["itemDawn"] = {}
		if int(st.itemDawn.get(str(isp.key), 0)) >= int(isp.get("times", 1)):
			return false
		if n > 0 and charges(it)[0] < n:
			return false
		st.itemDawn[str(isp.key)] = int(st.itemDawn.get(str(isp.key), 0)) + 1
		if n <= 0:
			return true
	if n <= 0:
		return true
	var c = it.get("charges")
	if not (c is Dictionary) or int(U.num(c.get("max"))) - int(U.num(c.get("used"))) < n:
		return false
	c["used"] = int(U.num(c.get("used"))) + n
	return true

static func can(ch: Dictionary, isp: Dictionary) -> bool:
	if isp.has("res"):
		return load("res://core/bonus.gd").left_of(ch, str(isp.res)) > 0
	for x in U.ag(ch, "items"):
		if str(x.get("id", "")) == str(isp.get("id", "")):
			if isp.get("scroll", false) or isp.get("used_up", false):
				return int(U.num(x.get("quantity", 1))) > 0
			if str(isp.get("gem", "")) != "" and int(gems(x).get(isp.gem, 0)) <= 0:
				return false
			if isp.get("dawn", false):
				var used := int(U.dg(U.dg(ch, "state"), "itemDawn").get(str(isp.get("key", "")), 0))
				if used >= int(isp.get("times", 1)):
					return false
			return int(isp.get("n", 0)) <= 0 or charges(x)[0] >= int(isp.n)
	return false

# A long rest: once-a-dawn uses come back.
static func rest(ch: Dictionary) -> void:
	if ch.get("state") is Dictionary:
		ch.state.erase("itemDawn")

# Left from a cast that didn't finish (the app closed in the middle), or held past its end: not
# the character's spells. One still lasting (concentrated on, its damage later, on the map) stays.
static func clean(ch: Dictionary) -> void:
	if not (ch.get("spells") is Array) or casting > 0:
		return
	ch["spells"] = (ch.spells as Array).filter(func(sp): return not (sp is Dictionary and sp.get("item") is Dictionary) or lasting(ch, str(sp.get("name", ""))))

# Is a spell of this name still lasting on the character: concentrated on, its damage to come
# (Fire Shield, Wall of Fire), or on the map (Spiritual Weapon)?
static func lasting(ch: Dictionary, name: String) -> bool:
	var st: Dictionary = ch.get("state") if ch.get("state") is Dictionary else {}
	if str(st.get("concentration", "") if st.get("concentration") != null else "") == name:
		return true
	if st.get("later") is Dictionary and st.later.has(name):
		return true
	return st.get("summons") is Dictionary and st.summons.has(name)

# A row's words: "Wand of Fireballs · DEX DC 15 · 5 of 7 charges".
static func line(o: Dictionary) -> String:
	var bits := [str(o.item)]
	var sv := str(o.sp.get("save", "")) if o.sp.get("save") != null else ""
	if o.get("dc") != null and sv != "":
		bits.append("%s DC %s" % [sv.to_upper(), str(o.dc) if str(o.dc) != "yours" else "yours"])
	elif o.get("atk") != null and o.sp.get("attack") != null:
		bits.append(("+%d to hit" % int(o.atk)) if str(o.atk) != "yours" else "your spell attack")
	if o.scroll:
		bits.append("used up when cast")
	elif o.more.get("used_up", false):
		bits.append("used up")
	elif o.more.get("dawn", false):
		bits.append("once a dawn")
	elif o.more.has("gems"):
		bits.append(gem_words(int(o.more.gems), str(o.more.gem)) + " left")
	elif o.more.get("tear", false):
		bits.append("again before dawn: %d%% that it tears" % int(o.more.torn) if int(o.more.torn) > 0 else "once a dawn without a risk")
	elif int(o.more.get("times", 0)) > 0:
		bits.append("%d a dawn" % int(o.more.times))
	elif int(o.cost) == 0:
		bits.append("at will")
	elif int(o.max) > 0:
		bits.append("%d of %d charges" % [int(o.left), int(o.max)])
	return " · ".join(bits)
