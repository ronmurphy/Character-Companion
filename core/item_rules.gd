# What the free rules' items do in play, by the rules year (the user, 2026-12-12: "wire up all of the
# new items in to the gameplay to make sure that they work as intended... all of them need to be wired
# up correctly, and by the 2014 and 2024 rules"). From SRD 5.1 (2014) and SRD 5.2 (2024), CC-BY-4.0;
# each line checked against that year's text in data/srd_magic_items.json.
#
# For the app's own items (Add an item, the loot claim, the DM's rewards: "own" true). D&D Beyond's
# items come with D&D Beyond's own modifiers, so these aren't added to them; what isn't a modifier
# (armour rules, the rolls' advantage) counts for every item.
extends RefCounted

const U := preload("res://core/util.gd")
const Edition := preload("res://core/edition.gd")

# While worn (equipped, and attuned when the item needs it): modifiers as D&D Beyond's, [type,
# subType, value, more], under "2014", "2024" or "all" (both). more's fields:
#   restriction: when it counts ("against spells"); an advantage with one is a reminder on the save
#     card and in Defenses; on a skill it is still rolled (the common case: "Stealth checks to hide").
#   max: a score raised "to a maximum of 20".
#   add: a sense added to the one you have (Goggles of Night: darkvision 60, or 60 more).
#   weapons: a damage bonus for these weapons only (Bracers of Archery).
#   noShield: an AC bonus only with no shield (Bracers of Defense).
#   noSlow: heavy armour's Strength doesn't slow you (Boots of Striding and Springing).
# A "set" speed of "walk" is your walking speed (Slippers of Spider Climbing).
# A worn item replaces a modifier of its own with the same type and subType (its +2 CON gets its cap).
const WORN := {
	"Boots of Elvenkind": {"2014": [["advantage", "stealth", null, {"restriction": "relying on moving silently"}]], "2024": [["advantage", "stealth", null]]},
	"Cloak of Elvenkind": {"2014": [["advantage", "stealth", null, {"restriction": "made to hide (hood up)"}]], "2024": [["advantage", "stealth", null]]},
	"Eyes of the Eagle": {"all": [["advantage", "perception", null, {"restriction": "relying on sight"}]]},
	"Goggles of Night": {"all": [["sense", "darkvision", 60, {"add": true}]]},
	"Stone of Good Luck": {"all": [["bonus", "ability-checks", 1], ["bonus", "saving-throws", 1]]},
	"Brooch of Shielding": {"all": [["resistance", "force", null]]},
	"Boots of Striding and Springing": {"all": [["set", "innate-speed-walking", 30, {"noSlow": true}]]},
	"Gloves of Swimming and Climbing": {"2024": [["set", "innate-speed-climbing", "walk"], ["set", "innate-speed-swimming", "walk"]]},
	"Slippers of Spider Climbing": {"all": [["set", "innate-speed-climbing", "walk"]]},
	"Ring of Swimming": {"all": [["set", "innate-speed-swimming", 40]]},
	"Cloak of the Manta Ray": {"all": [["set", "innate-speed-swimming", 60]]},
	"Necklace of Adaptation": {"2014": [["advantage", "saving-throws", null, {"restriction": "against harmful gases and vapors"}]],
		"2024": [["advantage", "saving-throws", null, {"restriction": "to avoid or end Poisoned"}]]},
	"Periapt of Health": {"2024": [["advantage", "saving-throws", null, {"restriction": "to avoid or end Poisoned"}]]},
	"Periapt of Proof against Poison": {"all": [["immunity", "poison", null], ["immunity", "poisoned", null]]},
	"Ring of Warmth": {"2014": [["resistance", "cold", null]], "2024": [["reduce", "cold", null, {"dice": "2d8"}]]},
	"Boots of the Winterlands": {"all": [["resistance", "cold", null]]},
	"Belt of Dwarvenkind": {"all": [["bonus", "constitution-score", 2, {"max": 20}], ["advantage", "persuasion", null, {"restriction": "with dwarves"}],
			["sense", "darkvision", 60, {"not_dwarf": true}], ["resistance", "poison", null, {"not_dwarf": true}]],
		"2014": [["language", "dwarvish", null, {"not_dwarf": true}], ["advantage", "saving-throws", null, {"restriction": "against poison", "not_dwarf": true}]],
		"2024": [["language", "dwarvish", null], ["advantage", "saving-throws", null, {"restriction": "to avoid or end Poisoned", "not_dwarf": true}]]},
	"Mantle of Spell Resistance": {"all": [["advantage", "saving-throws", null, {"restriction": "against spells"}]]},
	"Scarab of Protection": {"all": [["advantage", "saving-throws", null, {"restriction": "against spells"}]]},
	"Ring of Spell Turning": {"2014": [["advantage", "saving-throws", null, {"restriction": "against a spell that targets only you (not an area)"}]],
		"2024": [["advantage", "saving-throws", null, {"restriction": "against spells"}]]},
	"Spellguard Shield": {"all": [["advantage", "saving-throws", null, {"restriction": "against spells and other magical effects"}]]},
	"Staff of the Magi": {"all": [["advantage", "saving-throws", null, {"restriction": "against spells"}]]},
	"Holy Avenger": {"all": [["advantage", "saving-throws", null, {"restriction": "against spells and other magical effects (you and friends within 10 ft)"}]]},
	"Cloak of the Bat": {"all": [["advantage", "stealth", null]]},
	"Cloak of Arachnida": {"all": [["resistance", "poison", null], ["set", "innate-speed-climbing", "walk"]]},
	"Robe of Eyes": {"2014": [["advantage", "perception", null, {"restriction": "relying on sight"}], ["sense", "darkvision", 120]],
		"2024": [["advantage", "perception", null, {"restriction": "relying on sight"}], ["sense", "darkvision", 120], ["sense", "truesight", 120]]},
	"Robe of the Archmagi": {"all": [["set", "unarmored-armor-class", 5], ["bonus", "spell-save-dc", 2], ["bonus", "spell-attacks", 2],
		["advantage", "saving-throws", null, {"restriction": "against spells and other magical effects"}]]},
	"Rod of Alertness": {"all": [["advantage", "perception", null], ["advantage", "initiative", null]]},
	"Weapon of Warning": {"all": [["advantage", "initiative", null]]},
	"Luck Blade": {"all": [["bonus", "saving-throws", 1]]},
	"Berserker": {"all": [["bonus", "hit-points-per-level", 1]]},
	# Four of 2024's own.
	"Gloves of Thievery": {"2024": [["bonus", "sleight-of-hand", 5]]},
	"Sentinel Shield": {"2024": [["advantage", "perception", null], ["advantage", "initiative", null]]},
	"Ioun Stone (Awareness)": {"2024": [["advantage", "perception", null], ["advantage", "initiative", null]]},
	"Quarterstaff of the Acrobat": {"2024": [["advantage", "acrobatics", null]]},
	"Frost Brand": {"all": [["resistance", "fire", null]]},
	# Both years: "You have resistance to fire (cold) damage while you hold this staff" (a review, 2026-12-22).
	"Staff of Fire": {"all": [["resistance", "fire", null]]},
	"Staff of Frost": {"all": [["resistance", "cold", null]]},
	# 2014: "If you are a good (an evil) cleric or paladin, … you gain a +2 bonus to spell attack rolls";
	# anyone may attune. The app can't know an alignment reliably, so it only checks the class (classes:
	# engine.gd active_modifiers). 2024's needs no class.
	"Talisman of Pure Good": {"2014": [["bonus", "spell-attacks", 2, {"classes": ["Cleric", "Paladin"]}]]},
	"Talisman of Ultimate Evil": {"2014": [["bonus", "spell-attacks", 2, {"classes": ["Cleric", "Paladin"]}]]},
	"Bracers of Defense": {"all": [["bonus", "unarmored-armor-class", 2, {"noShield": true}]]},
	"Bracers of Archery": {"all": [["proficiency", "longbow", null], ["proficiency", "shortbow", null], ["bonus", "weapon-damage", 2, {"weapons": ["Longbow", "Shortbow"]}]]},
	# 2014: resistance to nonmagical damage, every type (Play.after_defenses: a hit that isn't magic);
	# 2024: bludgeoning, piercing and slashing.
	"Armor of Invulnerability": {"2014": [["resistance", "nonmagical-damage", null]],
		"2024": [["resistance", "bludgeoning", null], ["resistance", "piercing", null], ["resistance", "slashing", null]]},
	"Dragon Scale Mail": {"2014": [["advantage", "saving-throws", null, {"restriction": "against dragons' Frightful Presence and breath weapons"}]],
		"2024": [["advantage", "saving-throws", null, {"restriction": "against dragons' breath weapons"}]]},
	"Demon Armor": {"all": [["unarmed", "slashing", 1, {"dice": "1d8"}], ["language", "abyssal", null]]},
	# Ioun stones (2014): "increases by 2, to a maximum of 20".
	"Ioun Stone (Agility)": {"all": [["bonus", "dexterity-score", 2, {"max": 20}]]},
	"Ioun Stone (Fortitude)": {"all": [["bonus", "constitution-score", 2, {"max": 20}]]},
	"Ioun Stone (Insight)": {"all": [["bonus", "wisdom-score", 2, {"max": 20}]]},
	"Ioun Stone (Intellect)": {"all": [["bonus", "intelligence-score", 2, {"max": 20}]]},
	"Ioun Stone (Leadership)": {"all": [["bonus", "charisma-score", 2, {"max": 20}]]},
	"Ioun Stone (Strength)": {"all": [["bonus", "strength-score", 2, {"max": 20}]]},
	"Ioun Stone (Mastery)": {"all": [["bonus", "proficiency-bonus", 1]]},
}

# The six books whose 48 hours of study raise an ability score by 2 (SRD 5.1 pages 229-230, 247:
# "as does your maximum for that score"; SRD 5.2.1 pages 229-230, 249-250: "to a maximum of 30").
const SCORE_BOOKS := {
	"Manual of Bodily Health": "con",
	"Manual of Gainful Exercise": "str",
	"Manual of Quickness of Action": "dex",
	"Tome of Clear Thought": "int",
	"Tome of Leadership and Influence": "cha",
	"Tome of Understanding": "wis",
}

static func score_book(it: Dictionary) -> String:
	if U.truthy(it.get("read")) or not U.truthy(it.get("magic", true)):
		return ""
	return str(SCORE_BOOKS.get(str(it.get("name", "")).strip_edges(), ""))

# Items whose effect is one damage type the DM picks or rolls (the rules' d10 table), or a dragon's.
const PICK_TYPES := ["Acid", "Cold", "Fire", "Force", "Lightning", "Necrotic", "Poison", "Psychic", "Radiant", "Thunder"]
# Dragon Scale Mail: the dragon's own type (both years' table), so DRAGONS' types only (a review, 2026-12-22).
const PICKS := {"Armor of Resistance": PICK_TYPES, "Ring of Resistance": PICK_TYPES, "Potion of Resistance": PICK_TYPES,
	"Armor of Vulnerability": ["Bludgeoning", "Piercing", "Slashing"], "Dragon Scale Mail": ["Acid", "Cold", "Fire", "Lightning", "Poison"]}
const DRAGONS := {"Black": "Acid", "Blue": "Lightning", "Brass": "Fire", "Bronze": "Lightning", "Copper": "Acid",
	"Gold": "Fire", "Green": "Poison", "Red": "Fire", "Silver": "Cold", "White": "Cold"}

# The item's family: its name without ", +1" and, when that isn't in WORN, without " (…)"; "Demon
# Leather Armor" (2024) is "Demon Armor"; "Berserker Greataxe" is "Berserker".
static func family(name: String) -> String:
	var n := RegEx.create_from_string(",\\s*\\+\\d$").sub(name.strip_edges(), "")
	if WORN.has(n) or PICKS.has(n):
		return n
	var short := RegEx.create_from_string("\\s*\\(.*\\)$").sub(n, "")
	if n.begins_with("Demon ") and n.ends_with(("Armor")) or n in ["Demon Breastplate", "Demon Chain Shirt", "Demon Chain Mail", "Demon Ring Mail", "Demon Scale Mail"]:
		return "Demon Armor"
	if n.begins_with("Berserker "):
		return "Berserker"
	if n.begins_with("Holy Avenger"):
		return "Holy Avenger"
	if n.begins_with("Frost Brand"):
		return "Frost Brand"
	if n.begins_with("Weapon of Warning"):
		return "Weapon of Warning"
	return short

# The damage type picked for an item of PICKS: the one stored (it.pick), else one named in it
# ("Ring of Resistance (Fire)", "Dragon Scale Mail (Red)"), else "".
static func picked(it: Dictionary) -> String:
	var p := str(it.get("pick", ""))
	if p != "":
		return p
	var name := str(it.get("name", ""))
	for d in DRAGONS:
		if name.contains("(" + d) or name.contains(d + " Dragon") or name.contains(d + ")"):
			return DRAGONS[d]
	for ty in PICK_TYPES + ["Bludgeoning", "Piercing", "Slashing"]:
		if name.to_lower().contains(ty.to_lower()):
			return ty
	return ""

static func needs_pick(it: Dictionary) -> Array:
	return PICKS.get(family(str(it.get("name", ""))), [])

# What the DM picks for an item (the user, 2026-12-13: "that's DMs choice"; B in
# mockups/shots/app/item-type-pick-options.jpg): a PICKS item's damage type when its name names
# none, or the giant of 2024's Potion of Giant Strength. [] when there's nothing to pick. The pick
# goes in the name (with_pick), where picked() and core/item_play.gd giant_score read it.
const GIANT_PICKS := ["Hill", "Frost", "Stone", "Fire", "Cloud", "Storm"]
static func choices(name: String) -> Array:
	var n := name.strip_edges()
	if PICKS.has(family(n)) and picked({"name": n}) == "":
		return PICKS[family(n)]
	if n.begins_with("Potion of Giant Strength") and not n.contains("("):
		return GIANT_PICKS
	if n.begins_with("Ring of Elemental Command") and not n.contains("("):
		return ["Air", "Earth", "Fire", "Water"]  # its plane (core/item_spells.gd plane_of)
	return []

static func with_pick(name: String, pick: String) -> String:
	return "%s (%s)" % [name.strip_edges(), pick]

static func _mod(row: Array, from: String, needs: bool) -> Dictionary:
	var m := {"type": row[0], "subType": row[1], "value": row[2] if row.size() > 2 else null, "requiresAttunement": needs, "ability": null,
		"dice": null, "restriction": null, "source": from, "from": from, "item": true}
	if row.size() > 3 and row[3] is Dictionary:
		m.merge(row[3], true)
	return m

# Attuning to it curses you until the curse is lifted, on or off (both years; core/play.gd set_attuned, lift_curse).
static func curses(it: Dictionary) -> bool:
	return family(str(it.get("name", ""))) in ["Armor of Vulnerability", "Berserker", "Demon Armor"]

# What a Ring of Elemental Command does while worn, by its plane. 2014's others come once you've helped slay one of its
# elementals, as its spells do (core/item_spells.gd).
const RING := {
	"2014": {"Air": [["language", "auran", null]], "Earth": [["language", "terran", null]], "Fire": [["language", "ignan", null], ["resistance", "fire", null]], "Water": [["language", "aquan", null]]},
	"2024": {"Air": [["language", "auran", null], ["resistance", "lightning", null], ["set", "innate-speed-flying", "walk"]], "Earth": [["language", "terran", null], ["resistance", "acid", null]],
		"Fire": [["language", "ignan", null], ["immunity", "fire", null]], "Water": [["language", "aquan", null], ["set", "innate-speed-swimming", 60]]}}

# What item `it` does while worn, for a character playing by `year`'s rules: [modifier…].
static func worn(it: Dictionary, year: String) -> Array:
	year = "2024" if year == "2024" else "2014"
	var name := str(it.get("name", ""))
	var fam := family(name)
	var needs := U.truthy(it.get("requiresAttunement"))
	var out := []
	var e: Dictionary = WORN.get(fam, {})
	for row in e.get("all", []) + e.get(year, []):
		out.append(_mod(row, name, needs))
	if fam == "Ring of Elemental Command":
		for row in RING[year].get(load("res://core/item_spells.gd").plane_of(name), []):
			out.append(_mod(row, name, needs))
	if PICKS.has(fam):
		var ty := picked(it)
		if ty != "" and fam != "Potion of Resistance":  # the potion's lasts an hour once drunk
			out.append(_mod(["resistance", ty.to_lower(), null], name, needs))
			if curses(it) and (U.truthy(it.get("attuned")) or U.truthy(it.get("cursed"))):  # the curse: the other two
				for o in ["Bludgeoning", "Piercing", "Slashing"]:
					if o != ty:
						out.append(_mod(["vulnerability", o.to_lower(), null], name + " (curse)", needs))
	return out

# The item's modifiers as they count now: its own (stored when it was added), with WORN's for the
# app's own items; a WORN modifier replaces a stored one of the same type and subType.
static func mods_of(it: Dictionary, year: String) -> Array:
	var own: Array = U.ag(it, "modifiers")
	if not U.truthy(it.get("own")):
		return own
	var add := worn(it, year)
	if add.is_empty():
		return own
	var keys := {}
	for m in add:
		keys["%s|%s" % [m.type, m.subType]] = true
	return own.filter(func(m): return not keys.has("%s|%s" % [m.get("type"), m.get("subType")])) + add

# Mithral: no Strength need and no Stealth disadvantage (both years). Elven Chain: worn as if trained.
static func is_mithral(it: Dictionary) -> bool:
	return str(it.get("name", "")).begins_with("Mithral")

static func trained_anyway(it: Dictionary) -> bool:
	return str(it.get("name", "")).begins_with("Elven Chain")

# The armour or shield the character wears without the training for it (its name), or "": then
# (both years) disadvantage on d20 tests with STR or DEX (2014: checks, saves and attacks) and no
# spellcasting; 2024 also loses a shield's AC. Only when the sheet lists proficiencies at all (an
# import without them shouldn't make every roll worse).
# penalty: only what brings the disadvantage and the no spellcasting. SRD 5.2's Armor Training puts
# those on Light, Medium and Heavy armour only: a 2024 shield without its training just gives no AC
# (engine.gd asks without penalty). SRD 5.1's shield is armour: the full penalty stays (Duet's SRD
# gaps, 2026-12-20, #22: a 2024 wizard with a shield could cast nothing).
# only: that kind alone ("shield": engine.gd's 2024 shield AC, which asked for the first item worn
# untrained and missed the shield when untrained armour came before it in the gear; a helper's look
# at Duet's SRD gaps, 2026-12-20).
static func untrained(ch: Dictionary, mods: Array = [], penalty := false, only := "") -> String:
	if merged(ch):
		return ""  # no effect
	if mods.is_empty():
		mods = U.ag(ch, "modifiers")
	var have := {}
	var any := false
	for m in mods:
		if m.get("type") == "proficiency":
			any = true
			have[str(m.get("subType", ""))] = true
	if not any:
		return ""
	for it in U.ag(ch, "items"):
		if not U.truthy(it.get("equipped")) or not (it.get("armor") is Dictionary) or trained_anyway(it):
			continue
		var ty := str(it.armor.get("type", ""))
		if penalty and ty == "shield" and Edition.is_2024(ch):
			continue
		if only != "" and ty != only:
			continue
		var need := "shields" if ty == "shield" else ty + "-armor"
		if ty in ["light", "medium", "heavy", "shield"] and not have.has(need):
			return str(it.get("name", "armor"))
	return ""

# In a beast's shape your gear is merged into it, without effect (docs/srd-rulings.md).
static func merged(ch: Dictionary) -> bool:
	return str(U.dg(U.dg(ch, "state"), "shape").get("key", "")) != ""

# The item of this family the character wears now (equipped, attuned if it needs it), or {}.
static func wearing(ch: Dictionary, fam: String) -> Dictionary:
	if merged(ch):
		return {}
	for it in U.ag(ch, "items"):
		if U.truthy(it.get("equipped")) and (U.truthy(it.get("attuned")) or not U.truthy(it.get("requiresAttunement"))) \
				and family(str(it.get("name", ""))) == fam:
			return it
	return {}

# Weapons that deal more on a hit: the weapon's riders (ui/sheet.gd _rider_roll, beside the spells'
# Hunter's Mark), by family and that year's text, for every item (D&D Beyond's add none of these to
# the damage either). Rows [dice ("2d6", or a number), type ("" = the weapon's own), more]. more:
#   vs: only on these creature types; not: never on these (the target's stat block says, else "if").
#   crit: only on a critical hit, its dice not doubled (the item's own extra for it).
#   nat: and only when the d20 is a 20 ("When you roll a 20"), not on a Champion's 19 nor a paralyzed target.
#   if: a condition the app can't know ("it's ablaze"): rolled, shown, not sent to the DM.
#   instead: other dice on a creature type (Dwarven Thrower: 2d8 on a giant).
#   temp: you gain as many temporary hit points (Life Stealing).
#   note: a line for the DM with it (a save the target makes); a row with no dice is only its note.
#   save: {save_ab, dc, half, cond, cond_left}: damage of its own once the DM's device says it hit, all of it on
#     that save (ui/sheet.gd _strike_wait), not doubled by a critical hit: the save deals it.
#   sworn: once the bow's switch says who the enemy is, only on that one.
#   once: then the item's switch is off (core/item_play.gd).
# On a "fire" switch, a row with no if is nothing at all while it's off.
const RIDERS := {
	"Flame Tongue": {"all": [["2d6", "fire", {"if": "it's ablaze (a bonus action to light it)"}]]},
	"Frost Brand": {"all": [["1d6", "cold"]]},
	"Holy Avenger": {"all": [["2d10", "radiant", {"vs": ["fiend", "undead"]}]]},
	"Mace of Disruption": {"all": [["2d6", "radiant", {"vs": ["fiend", "undead"],
		"note": "At 25 HP or fewer now: DC 15 Wisdom save or it's destroyed; on a success it's frightened of you until the end of your next turn"}]]},
	"Dragon Slayer": {"all": [["3d6", "", {"vs": ["dragon"]}]]},
	"Giant Slayer": {"all": [["2d6", "", {"vs": ["giant"], "note": "DC 15 Strength save or it falls prone"}]]},
	"Sun Blade": {"all": [["1d8", "radiant", {"vs": ["undead"]}]]},
	"Thunderous Greatclub": {"2024": [["1d8", "thunder"]]},
	"Vicious Weapon": {"2014": [["2d6", "", {"crit": true, "nat": true}]], "2024": [["2d6", ""]]},
	"Life Stealing": {"2014": [["3d6", "necrotic", {"crit": true, "nat": true, "not": ["construct", "undead"], "temp": true}]],
		"2024": [["15", "necrotic", {"crit": true, "nat": true, "not": ["construct", "undead"], "temp": true}]]},
	"Sharpness": {"2014": [["4d6", "slashing", {"crit": true, "nat": true, "note": "Roll another d20: on a 20 it loses a limb (the DM says what that does)"}]],
		"2024": [["14", "slashing", {"crit": true, "nat": true, "note": "It also gains 1 Exhaustion level"}]]},
	"Wounding": {"2014": [["", "", {"note": "Once a turn you may wound it: 1d4 necrotic per wound at the start of each of its turns, until a DC 15 Constitution save"}]],
		"2024": [["2d6", "necrotic", {"note": "DC 15 Constitution save or it can't regain hit points for 1 hour; it saves again at the end of each of its turns"}]]},
	"Mace of Smiting": {"2014": [["2", "", {"vs": ["construct"]}], ["2d6", "bludgeoning", {"crit": true, "nat": true, "instead": {"construct": "4d6"},
			"note": "A construct at 25 HP or fewer now is destroyed"}]],
		"2024": [["2", "", {"vs": ["construct"]}], ["7", "bludgeoning", {"crit": true, "nat": true, "instead": {"construct": "14"},
			"note": "A construct at 25 HP or fewer now is destroyed"}]]},
	"Dagger of Venom": {"all": [["2d10", "poison", {"save": {"save_ab": "con", "dc": 15, "half": false, "cond": ["Poisoned"], "cond_left": 10}, "once": true}]]},
	"Javelin of Lightning": {"2014": [["4d6", "lightning", {"once": true}]]},
	"Rod of Lordly Might": {"all": [["2d6", "fire"]]},  # its fiery blade
	"Dwarven Thrower": {"2014": [["1d8", "", {"if": "thrown", "instead": {"giant": "2d8"}}]],
		"2024": [["1d8", "force", {"if": "thrown", "instead": {"giant": "2d8"}}]]},
	"Oathbow": {"all": [["3d6", "piercing", {"if": "it's your sworn enemy", "sworn": true}]]},
	"Vorpal": {"2014": [["", "", {"crit": true, "nat": true, "note": "Off with a head, if it has one: it dies if it can't live without it"}],
			["6d8", "slashing", {"crit": true, "nat": true, "if": "its head can't come off (none, immune to slashing, legendary actions, or too big)"}]],
		"2024": [["", "", {"crit": true, "nat": true, "note": "Off with a head, if it has one: it dies if it can't live without it"}],
			["30", "slashing", {"crit": true, "nat": true, "if": "its head can't come off (none, immune to slashing, or too big; Legendary Resistance can save it)"}]]},
	"Nine Lives Stealer": {"2014": [["", "", {"crit": true, "note": "Under 100 HP: DC 15 Constitution save or it's slain (constructs and undead are immune). Slain: spend a charge (Use, on the sword's card)"}]],
		"2024": [["", "", {"crit": true, "nat": true, "note": "Under 100 HP: DC 15 Constitution save or it's slain (constructs and undead succeed). Slain: spend a charge (Use, on the weapon's card)"}]]},
}

# Which RIDERS family a weapon's name is ("Flame Tongue Longsword", "Longsword of Life Stealing",
# "Vicious Rapier", "Vorpal Sword (Longsword)"), or "".
static func rider_family(name: String) -> String:
	var n := name.strip_edges()
	for f in ["Flame Tongue", "Frost Brand", "Holy Avenger", "Mace of Disruption", "Dragon Slayer", "Giant Slayer", "Sun Blade",
			"Mace of Smiting", "Dagger of Venom", "Javelin of Lightning", "Rod of Lordly Might", "Dwarven Thrower", "Oathbow", "Nine Lives Stealer", "Thunderous Greatclub", "Energy Bow", "Quarterstaff of the Acrobat"]:
		if n.begins_with(f):
			return f
	if n.begins_with("Vicious "):
		return "Vicious Weapon"
	if n.begins_with("Vorpal "):
		return "Vorpal"
	for f in ["Life Stealing", "Sharpness", "Wounding"]:
		if (n.contains(" of " + f) or n.ends_with(" of " + f)) and not n.begins_with("Oil of"):
			return f
	return ""

# A weapon's riders in a year: [{name, dice, type, vs, not, crit, if, instead, temp, note}]. Not
# without its attunement when it needs one.
static func riders(it: Dictionary, year: String) -> Array:
	if U.truthy(it.get("requiresAttunement")) and not U.truthy(it.get("attuned")):
		return []
	var e: Dictionary = RIDERS.get(rider_family(str(it.get("name", ""))), {})
	var left: Array = load("res://core/item_spells.gd").charges(it)
	if rider_family(str(it.get("name", ""))) == "Nine Lives Stealer" and int(left[1]) > 0 and int(left[0]) <= 0:
		return []  # "When the sword has no charges remaining, it loses this property", both years
	var out := []
	for row in e.get("all", []) + e.get("2024" if year == "2024" else "2014", []):
		var r := {"name": str(it.get("name", "")), "id": str(it.get("id", "")), "dice": str(row[0]), "type": str(row[1])}
		if row.size() > 2:
			r.merge(row[2])
		out.append(r)
	return out

# "a fiend or an undead"
static func _kinds(types: Array) -> String:
	var bits := []
	for ty in types:
		bits.append(("an " if str(ty)[0] in "aeiou" else "a ") + str(ty))
	return " or ".join(bits)

# Does a creature type ("undead", "swarm of tiny beasts") count as one of these?
static func _is(ctype: String, types: Array) -> bool:
	for ty in types:
		if ctype.begins_with(str(ty)) or ctype.contains(" " + str(ty)):
			return true
	return false

# How a rider counts on this hit, at a creature of type `ctype` ("" unknown: no table, nobody aimed
# at, or the DM's own creature): {go: "yes" (sent to the DM with the damage), "if" (rolled and
# shown with its condition, not sent) or "" (not at all), dice, cond}. nat: the d20 of this critical hit was a 20.
static func rider_now(r: Dictionary, crit: bool, ctype: String, nat := true) -> Dictionary:
	var out := {"go": "yes", "dice": str(r.get("dice", "")), "cond": ""}
	if r.get("crit", false) and not (crit and (nat or not r.get("nat", false))):
		return {"go": "", "dice": "", "cond": ""}
	var ifs := []
	ctype = ctype.to_lower()
	var vs: Array = r.get("vs", [])
	var nt: Array = r.get("not", [])
	if vs.size():
		if ctype == "":
			ifs.append("it's " + _kinds(vs))
		elif not _is(ctype, vs):
			return {"go": "", "dice": "", "cond": ""}
	if nt.size():
		if ctype == "":
			ifs.append("it isn't " + _kinds(nt))
		elif _is(ctype, nt):
			return {"go": "", "dice": "", "cond": ""}
	var inst: Dictionary = r.get("instead", {})
	for k in inst:
		if ctype != "" and _is(ctype, [k]):
			out.dice = str(inst[k])
	if str(r.get("if", "")) != "":
		ifs.push_front(str(r["if"]))
	if ifs.size():
		out.go = "if"
		out.cond = " and ".join(ifs)
	if ctype == "" and inst.size():
		var more := []
		for k in inst:
			more.append("%s on %s" % [inst[k], _kinds([k])])
		out.cond += ("; " if out.cond != "" else "") + ", ".join(more)
	return out

# A weapon as these items change it (both years): the Sun Blade's radiant damage and Finesse, the
# Dwarven Thrower's Thrown (20/60 ft), 2024's staff of the Acrobat (30/120 ft) and Energy Bow.
static func weapon_of(it: Dictionary) -> Dictionary:
	var w: Dictionary = it.get("weapon", {})
	var f := rider_family(str(it.get("name", "")))
	if f == "Sun Blade":
		w = w.duplicate()
		w["damageType"] = "Radiant"
		if not ("Finesse" in U.ag(w, "properties")):
			w["properties"] = U.ag(w, "properties") + ["Finesse"]
	elif f in ["Dwarven Thrower", "Quarterstaff of the Acrobat"] and not ("Thrown" in U.ag(w, "properties")):
		w = w.duplicate()
		w["properties"] = U.ag(w, "properties") + ["Thrown"]
		w["range"] = 20 if f == "Dwarven Thrower" else 30
		w["longRange"] = 60 if f == "Dwarven Thrower" else 120
	elif f == "Energy Bow":  # its own golden arrows: no ammunition, Force damage
		w = w.duplicate()
		w["damageType"] = "Force"
		w["properties"] = U.ag(w, "properties").filter(func(p): return p != "Ammunition")
	return w

# A Demon Armor's curse, both years: "disadvantage on attack rolls against demons and on saving throws against their
# spells and special abilities", attuned or not, until the curse is lifted. st: the creature's stat block. "" for no.
static func demon_curse(ch: Dictionary, st: Dictionary) -> String:
	var on := U.ag(ch, "items").any(func(it): return it is Dictionary and U.truthy(it.get("equipped")) and (U.truthy(it.get("cursed")) or U.truthy(it.get("attuned"))) and family(str(it.get("name", ""))) == "Demon Armor")
	return "Demon Armor, against a demon" if on and load("res://core/save_edge.gd")._is(st, "demon") else ""

# A Ring of Elemental Command: advantage on attacks against an elemental, and disadvantage on its against you. 2014:
# only "elementals from the linked plane", by our ruling those that speak its tongue. Its name, "" for none.
static func elemental_ring(ch: Dictionary, st: Dictionary) -> String:
	if merged(ch) or not load("res://core/save_edge.gd")._is(st, "elemental"):
		return ""
	for it in U.ag(ch, "items"):
		if it is Dictionary and family(str(it.get("name", ""))) == "Ring of Elemental Command" and U.truthy(it.get("equipped")) and U.truthy(it.get("attuned")):
			var tongue: String = {"Air": "Auran", "Earth": "Terran", "Fire": "Ignan", "Water": "Aquan"}.get(load("res://core/item_spells.gd").plane_of(str(it.name)), "-")
			if load("res://core/edition.gd").is_2024(ch) or str(st.get("languages", "")).contains(tongue):
				return "Ring of Elemental Command"
	return ""

# What a character's worn items do to an attack against them (the DM's monster card, ui/dm_card.gd
# adv_rules), both years: {dis: [why] (Cloak of Displacement: not while incapacitated or unable to
# move, 2024 at a Speed of 0, nor after damage until the start of their next turn: state.displacedOff), ac: more AC
# (Arrow-Catching Shield, +2 against ranged attacks), spell: it's a spell attack (Spellguard Shield), no_crit: the armour that turns a critical hit
# into a normal one (Adamantine), or ""}.
const NO_MOVE := ["Grappled", "Incapacitated", "Paralyzed", "Petrified", "Restrained", "Stunned", "Unconscious"]
static func against_you(ch: Dictionary, ranged: bool, conds: Array, who: String, spell := false, by := "", sensed := false) -> Dictionary:  # by: the attacker's creature type; sensed: core/item_play.gd against
	var out := {"dis": [], "ac": 0, "no_crit": ""}
	if spell and not wearing(ch, "Spellguard Shield").is_empty():
		out.dis.append("%s's Spellguard Shield" % who)
	var st = ch.get("state")
	var hurt: bool = st is Dictionary and U.truthy(st.get("displacedOff"))
	var P = load("res://core/play.gd")
	var no_go: Array = P.SPEED_ZERO if load("res://core/edition.gd").is_2024(ch) else NO_MOVE
	if not wearing(ch, "Cloak of Displacement").is_empty() and not hurt and P.speed_zero(ch) == "" and not conds.any(func(c): return str(c) in no_go):
		out.dis.append("%s's Cloak of Displacement" % who)
	for n in load("res://core/item_play.gd").against(ch, by, sensed):  # a Robe of Scintillating Colors dazzling (core/item_play.gd)
		out.dis.append("%s's %s" % [who, n])
	if ranged and not wearing(ch, "Arrow-Catching Shield").is_empty():
		out.ac = 2
	var ad := wearing(ch, "Adamantine Armor")
	if not ad.is_empty():
		out.no_crit = str(ad.get("name", "Adamantine Armor"))
	return out

# More to hit (and to damage: its RIDERS row) against a creature type: the Mace of Smiting's +3
# instead of +1 on a construct, both years. 0 when the type isn't known.
const HIT_VS := {"Mace of Smiting": {"construct": 2}}
static func hit_vs(name: String, ctype: String) -> int:
	var e: Dictionary = HIT_VS.get(rider_family(name), {})
	for k in e:
		if ctype != "" and _is(ctype.to_lower(), [k]):
			return int(e[k])
	return 0
