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
	"Belt of Dwarvenkind": {"all": [["bonus", "constitution-score", 2, {"max": 20}], ["sense", "darkvision", 60], ["resistance", "poison", null],
		["advantage", "saving-throws", null, {"restriction": "against poison"}]], "2024": [["language", "dwarvish", null]]},
	"Mantle of Spell Resistance": {"all": [["advantage", "saving-throws", null, {"restriction": "against spells"}]]},
	"Scarab of Protection": {"all": [["advantage", "saving-throws", null, {"restriction": "against spells"}]]},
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
	"Frost Brand": {"all": [["resistance", "fire", null]]},
	"Bracers of Defense": {"all": [["bonus", "unarmored-armor-class", 2, {"noShield": true}]]},
	"Bracers of Archery": {"all": [["proficiency", "longbow", null], ["proficiency", "shortbow", null], ["bonus", "weapon-damage", 2, {"weapons": ["Longbow", "Shortbow"]}]]},
	"Armor of Invulnerability": {"all": [["resistance", "bludgeoning", null], ["resistance", "piercing", null], ["resistance", "slashing", null]]},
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

# Items whose effect is one damage type the DM picks or rolls (the rules' d10 table), or a dragon's.
const PICK_TYPES := ["Acid", "Cold", "Fire", "Force", "Lightning", "Necrotic", "Poison", "Psychic", "Radiant", "Thunder"]
const PICKS := {"Armor of Resistance": PICK_TYPES, "Ring of Resistance": PICK_TYPES, "Potion of Resistance": PICK_TYPES,
	"Armor of Vulnerability": ["Bludgeoning", "Piercing", "Slashing"], "Dragon Scale Mail": PICK_TYPES}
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

static func _mod(row: Array, from: String, needs: bool) -> Dictionary:
	var m := {"type": row[0], "subType": row[1], "value": row[2] if row.size() > 2 else null, "requiresAttunement": needs, "ability": null,
		"dice": null, "restriction": null, "source": from, "from": from, "item": true}
	if row.size() > 3 and row[3] is Dictionary:
		m.merge(row[3], true)
	return m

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
	if PICKS.has(fam):
		var ty := picked(it)
		if ty != "" and fam != "Potion of Resistance":  # the potion's lasts an hour once drunk
			out.append(_mod(["resistance", ty.to_lower(), null], name, needs))
			if fam == "Armor of Vulnerability" and U.truthy(it.get("attuned")):  # the curse: the other two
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
static func untrained(ch: Dictionary, mods: Array = []) -> String:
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
		var need := "shields" if ty == "shield" else ty + "-armor"
		if ty in ["light", "medium", "heavy", "shield"] and not have.has(need):
			return str(it.get("name", "armour"))
	return ""

# The item of this family the character wears now (equipped, attuned if it needs it), or {}.
static func wearing(ch: Dictionary, fam: String) -> Dictionary:
	for it in U.ag(ch, "items"):
		if U.truthy(it.get("equipped")) and (U.truthy(it.get("attuned")) or not U.truthy(it.get("requiresAttunement"))) \
				and family(str(it.get("name", ""))) == fam:
			return it
	return {}
