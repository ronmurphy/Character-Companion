# Items in play: the magic items you switch on and the potions that last (the user's picks,
# 2026-12-13). Switches: A+B in mockups/shots/app/item-switch-options.jpg, "if the item is turned
# on or off, and it's a bonus action, list it in the bonus actions". Potions: A in
# drink-options.jpg, "that lasts, status (items in play) and if it applies, listed as a bonus
# action". Each is on the Status card's ITEMS IN PLAY (ui/sheet.gd) with End, and while it's on the
# sheet counts it: speeds, senses, resistances, AC, Strength, advantage, the Invisible condition,
# Flame Tongue's fire, Bless's d4, Haste's extra action.
# From SRD 5.1 (2014) and SRD 5.2 (2024), CC-BY-4.0; each line checked against that year's text in
# data/srd_magic_items.json.
#
# A paladin's Sacred Weapon (id: its weapon) and 2024's Divine Sense are kept here too, kind "feature" (core/oath.gd).
# Stored in state.itemsOn: [{key, kind ("switch" | "potion" | "spell" | "feature"), id (the item's), name, fam, at (the
# clock), fight, round, rounds (a minute or less: ends with the fight), hours, pick, score}]. A second casting
# of the same spell that doesn't count for now: state.itemsWait (_put).
# When Haste (or 2014's Potion of Speed) ends, its lethargy is one more: {kind "spell", tired, made
# (the turn of yours it began in), armed (the turn of yours it ends with)}: LETHARGY.
extends RefCounted

const U := preload("res://core/util.gd")
const Edition := preload("res://core/edition.gd")
const ItemRules := preload("res://core/item_rules.gd")
const InApp := preload("res://core/in_app.gd")
const Clock := preload("res://core/clock.gd")

# An entry's fields (all optional), by family, under "all" and a year ("2014" / "2024" add to or
# replace "all"'s):
#   on / off: what switching it on / off takes: "bonus" (a bonus action: the turn's Bonus list),
#     "action" (2014 an action, 2024 a Magic action: the turn's "Use an object" list), "free".
#   verbs: [switch on, switch off] · state: a word for it while on ("ablaze")
#   mods: modifiers as core/item_rules.gd WORN's rows ([type, subType, value, more]); a "multiply"
#     of "speed-walking" doubles your walking speed (core/engine.gd).
#   adv / dis: [[kind ("attack", "check", "save"), ability ("" any)]] on d20 rolls (core/play.gd).
#   cond: a condition it gives while on · breaks: what ends it early ("attack", "cast", "damage")
#   charge: charges spent to switch it on · carried: works from the pack (not only when equipped)
#   turn_end: until the end of your next turn, as Haste's lethargy (to_turn_end)
#   rounds: lasts this many rounds (a minute or less) · hours: lasts this long (a short rest, an
#     hour, ends what lasts an hour or less) · hours_dice: rolled when drunk ("1d4")
#   temp: temporary hit points · bless: Bless's d4 on attack rolls and saves · haste: Haste's extra
#   action · lethargy: Haste's wave of lethargy when it ends (LETHARGY) · against: disadvantage on
#   attacks against you · opp_dis: on opportunity attacks
#   fire: the weapon's own extra damage (core/item_rules.gd RIDERS) counts only while it's on
#   stays: a rest doesn't end it (until its hours are over)
#   forms: {weapon: its button's words}: which one it becomes
#   dawn: once a dawn (state.itemDawn, as an item's spells) · next_dawn: once off, on again only after the next dawn · hidden: listed only while on: something else puts it on
#   in_all: seconds of it in all until a long rest (state.itemTime {item id: used}; its record has what was left, secs)
#     · least: what one use takes at least · back: only these come back with a long rest
#   wait_dice: once off, not again for 1d(this) hours (a record of kind "wait")
#   again_dc: used again before a long rest, a CON save or a level of exhaustion (state.itemTime counts the uses)
#   weapon_dice: more damage on weapon hits (Growth's 1d4; "-1d4" less) · pick: a damage type (Resistance)
#   ends: conditions it ends when drunk ("Exhaustion": every level) · once: nothing of it lasts · hit_dice: a Hit Die
#   spent gives its most (core/play.gd hit_dice_hp)
#   score: Strength set by the giant in the name · text: what it does, in short
const Lasting := preload("res://core/lasting.gd")
const SWITCHES := {
	"Flame Tongue": {"all": {"on": "bonus", "off": "bonus", "verbs": ["Light", "Put out"], "state": "ablaze", "fire": true,
		"text": "Ablaze: +2d6 fire on every hit, and bright light 40 ft (dim 40 ft more). Until you put it out (a bonus action), drop it or sheathe it."}},
	"Sun Blade": {"all": {"on": "bonus", "off": "bonus", "verbs": ["Bring out the blade", "Let the blade go"], "state": "blade out",
		"text": "The blade of radiance is out: a longsword with Finesse that deals radiant damage, +1d8 radiant on undead, and sunlight 15 ft (dim 15 ft more)."}},
	"Boots of Speed": {"all": {"on": "bonus", "off": "bonus", "verbs": ["Click the heels", "Click them again"], "state": "on", "in_all": 600,
		"mods": [["multiply", "speed-walking", 2]], "opp_dis": true,
		"text": "Your walking speed doubles, and opportunity attacks against you have disadvantage. 10 minutes of it in all, then not again until a long rest."}},
	"Animated Shield": {"all": {"on": "bonus", "off": "bonus", "verbs": ["Animate", "Take it back"], "state": "hovering", "rounds": 10, "out": "Incapacitated",
		"text": "It hovers in your space and protects you as if you held it: your hands are free. For 1 minute, until you end it (a bonus action), or until you're incapacitated."}},
	"Winged Boots": {"2014": {"on": "free", "off": "free", "verbs": ["Fly", "Land"], "state": "flying", "in_all": 14400, "least": 60, "back": 7200, "mods": [["set", "innate-speed-flying", "walk"]],
			"text": "A flying speed equal to your walking speed. 4 hours of flight in all (each flight uses at least 1 minute); 2 hours come back for every 12 the boots aren't used."},
		"2024": {"on": "action", "off": "free", "verbs": ["Fly", "Land"], "state": "flying", "charge": 1, "hours": 1, "mods": [["set", "innate-speed-flying", 30]],
			"text": "A Fly Speed of 30 ft for 1 hour (1 of the boots' 4 charges; 1d4 come back at dawn). Flying when it ends: you descend 30 ft a round until you land."}},
	"Wings of Flying": {"all": {"on": "action", "off": "action", "verbs": ["Spread the wings", "Fold them away"], "state": "flying", "hours": 1, "wait_dice": 12,
		"mods": [["set", "innate-speed-flying", 60]],
		"text": "A flying speed of 60 ft for 1 hour, or until you end it (an action). When the wings go, you can't use them again for 1d12 hours."}},
	"Ring of Invisibility": {"2014": {"on": "action", "off": "bonus", "verbs": ["Turn invisible", "Become visible"], "state": "invisible", "cond": "Invisible",
			"breaks": ["attack", "cast"],
			"text": "Invisible, with what you wear and carry, until you attack or cast a spell, take the ring off, or become visible (a bonus action)."},
		"2024": {"on": "action", "off": "bonus", "verbs": ["Turn invisible", "Become visible"], "state": "invisible", "cond": "Invisible",
			"text": "Invisible until you take the ring off or become visible again (a Bonus Action)."}},
	"Cloak of Invisibility": {"2024": {"on": "action", "off": "free", "verbs": ["Pull the hood up", "Pull it down"], "state": "invisible", "cond": "Invisible", "charge": 1, "hours": 1,
		"text": "Invisible for 1 hour (1 of the cloak's 3 charges; 1d3 come back at dawn), or until you pull the hood down or stop wearing it."}},
	"Broom of Flying": {"2014": {"on": "free", "off": "free", "verbs": ["Ride it", "Land"], "state": "flying", "carried": true, "mods": [["set", "innate-speed-flying", 50]],
			"text": "Astride it, after its command word: a flying speed of 50 ft (30 ft carrying over 200 lb). It stops hovering when you land."},
		"2024": {"on": "action", "off": "free", "verbs": ["Ride it", "Land"], "state": "flying", "carried": true, "mods": [["set", "innate-speed-flying", 50]],
			"text": "Astride it (a Magic action): a Fly Speed of 50 ft (30 ft carrying over 200 lb). It stops hovering when you land or stop riding it."}},
	# Four sizes (the item's "flies": CARPETS), 60 ft until it's said; at half speed over its load. Both years alike.
	"Carpet of Flying": {"all": {"on": "action", "off": "free", "verbs": ["Fly it", "Land"], "state": "flying", "carried": true, "mods": [["set", "innate-speed-flying", "carpet"]],
		"text": "The carpet hovers and flies as you tell it, within 30 ft of you. By its size: 3 × 5 ft, 80 ft (200 lb) · 4 × 6 ft, 60 ft (400 lb) · 5 × 7 ft, 40 ft (600 lb) · 6 × 9 ft, 30 ft (800 lb). Half as fast with more on it, twice that at most."}},
	"Cloak of the Bat": {"all": {"on": "free", "off": "free", "verbs": ["Fly", "Land"], "state": "flying", "mods": [["set", "innate-speed-flying", 40]],
		"text": "In dim light or darkness, gripping the cloak's edges: a flying speed of 40 ft. Lost if you let go or leave the dark."}},
	"Gem of Seeing": {"all": {"on": "action", "off": "free", "verbs": ["Look through it", "Put it away"], "state": "seeing", "charge": 1, "carried": true, "hours": 0.17,
		"mods": [["sense", "truesight", 120]],
		"text": "Truesight out to 120 ft for 10 minutes, while you peer through the gem (1 charge)."}},
	# Its beam and its cone: core/item_spells.gd POWERS. "Until you use another function of the gem" (ui/sheet.gd cast_from_item).
	"Gem of Brightness": {"all": {"on": "action", "off": "bonus", "verbs": ["Light it", "Put it out"], "state": "shining", "carried": true,
		"text": "Bright light 30 ft and dim light 30 ft more, for no charge. Until you put it out (a bonus action) or use the gem another way."}},
	"Armor of Invulnerability": {"2014": {"on": "action", "off": "free", "verbs": ["Become immune", "End it"], "state": "immune", "dawn": true, "hours": 0.17, "mods": [["immunity", "nonmagical-damage", null]],
			"text": "Immune to nonmagical damage for 10 minutes, or until the armor is off. Once a dawn."},
		"2024": {"on": "action", "off": "free", "verbs": ["Metal Shell", "End it"], "state": "immune", "dawn": true, "hours": 0.17,
			"mods": [["immunity", "bludgeoning", null], ["immunity", "piercing", null], ["immunity", "slashing", null]],
			"text": "Immune to bludgeoning, piercing and slashing damage for 10 minutes, or until the armor is off. Once a dawn."}},
	"Robe of Scintillating Colors": {"all": {"on": "action", "off": "free", "verbs": ["Dazzle", "Stop"], "state": "dazzling", "charge": 1, "rounds": 1, "turn_end": true, "against": true,
		"text": "Until the end of your next turn: bright light 30 ft (dim 30 ft more), and creatures that can see you have disadvantage on attacks against you. Those in the bright light who see it start: DC 15 Wisdom save or stunned until it ends (the DM rolls)."}},
	# Both years: "The poison remains for 1 minute or until an attack using this weapon hits a creature" (its RIDERS row).
	"Dagger of Venom": {"all": {"on": "action", "off": "free", "verbs": ["Coat the blade", "Wipe it off"], "state": "poisoned", "rounds": 10, "dawn": true, "fire": true,
			"text": "Black poison on the blade for 1 minute, or until it hits: that creature makes a DC 15 Constitution save, or takes 2d10 poison and is Poisoned for 1 minute. Once a dawn."},
		"2024": {"on": "bonus"}},
	# 2014: "On a hit, the target takes damage from the javelin plus 4d6 lightning damage", with the bolt (core/item_spells.gd POWERS).
	"Javelin of Lightning": {"2014": {"on": "free", "off": "free", "verbs": ["Hurl it", "Put it away"], "state": "a bolt of lightning", "hidden": true, "rounds": 1, "fire": true,
		"text": "The javelin is a bolt of lightning: throw it at your target now, 4d6 lightning more if it hits."},
		"2024": {"on": "free", "off": "free", "verbs": ["Lightning", "Piercing"], "state": "lightning", "stays": true, "text": "Its hits deal lightning damage instead of piercing."}},
	# Its buttons 1 to 3 (both years; the record's form: the weapon it is, asked by ui/sheet.gd item_switch).
	"Rod of Lordly Might": {"all": {"on": "bonus", "off": "bonus", "verbs": ["Press a button", "Back to a mace"], "state": "another weapon", "stays": true, "fire": true,
		"forms": {"Longsword": "Flaming longsword", "Shortsword": "Flaming shortsword", "Battleaxe": "Battleaxe", "Spear": "Spear"},
		"text": "A fiery blade (2d6 fire more, without the +3), a +3 battleaxe or a +3 spear, until you press again."}},
	"Oathbow": {"all": {"on": "free", "off": "free", "verbs": ["Swear an enemy", "It's dead"], "state": "sworn enemy", "fire": true, "hours": 168, "stays": true, "next_dawn": true,
		"text": "The one you aim at is your sworn enemy until it dies or for 7 days: with this bow advantage on it, no cover but total, no disadvantage at long range, 3d6 piercing more. Disadvantage with your other weapons while it lives."}},
	"Ring of X-ray Vision": {"all": {"on": "action", "off": "free", "verbs": ["See through walls", "Stop"], "state": "x-ray", "rounds": 10, "again_dc": 15,
		"text": "X-ray vision out to 30 ft for 1 minute. Using it again before a long rest: a DC 15 Constitution save or 1 level of exhaustion."}},
}

# A Carpet of Flying's four sizes, by the speed (both years' tables).
const CARPETS := {"80": "3 × 5 ft: 80 ft", "60": "4 × 6 ft: 60 ft", "40": "5 × 7 ft: 40 ft", "30": "6 × 9 ft: 30 ft"}

# Potions and oils whose effect lasts (healing potions heal at once: core/bonus.gd).
const POTIONS := {
	# Drunk, then cast (core/item_spells.gd SPELLS "drunk"): 2014 at will for an hour, 2024 once.
	"Potion of Animal Friendship": {"2014": {"hours": 1, "text": "For 1 hour you can cast Animal Friendship at will (save DC 13): under Cast a spell, From your items."},
		"2024": {"text": "You can cast Animal Friendship once, at level 3 (save DC 13): under Cast a spell, From your items."}},
	# Not a potion (both years: gear), but drunk and kept the same way: the turn's Use an object drinks it (core/gear_use.gd).
	"Antitoxin": {"2014": {"hours": 1, "mods": [["advantage", "saving-throws", null, {"restriction": "against poison"}]],
			"text": "Advantage on saving throws against poison for 1 hour."},
		"2024": {"hours": 1, "mods": [["advantage", "saving-throws", null, {"restriction": "to avoid or end Poisoned"}]],
			"text": "Advantage on saving throws to avoid or end the Poisoned condition for 1 hour."}},
	"Potion of Climbing": {"all": {"hours": 1, "mods": [["set", "innate-speed-climbing", "walk"], ["advantage", "athletics", null, {"restriction": "to climb"}]],
		"text": "A climbing speed equal to your walking speed, and advantage on Strength (Athletics) checks to climb, for 1 hour."}},
	"Potion of Flying": {"all": {"hours": 1, "mods": [["set", "innate-speed-flying", "walk"]],
		"text": "A flying speed equal to your walking speed for 1 hour, and you can hover. In the air when it ends: you fall."}},
	"Potion of Invisibility": {"2014": {"hours": 1, "cond": "Invisible", "breaks": ["attack", "cast"],
			"text": "Invisible for 1 hour, with what you wear and carry. It ends early if you attack or cast a spell."},
		"2024": {"hours": 1, "cond": "Invisible", "breaks": ["attack", "cast", "damage"],
			"text": "Invisible for 1 hour. It ends early if you make an attack roll, deal damage, or cast a spell."}},
	"Potion of Heroism": {"all": {"hours": 1, "temp": 10, "bless": true,
		"text": "10 temporary hit points, and Bless for 1 hour (no concentration): a d4 added to your attack rolls and saving throws."}},
	"Potion of Speed": {"2014": {"same": "Haste", "rounds": 10, "haste": true, "lethargy": true, "adv": [["save", "dex"]], "mods": [["bonus", "armor-class", 2], ["multiply", "speed-walking", 2]],
			"text": "Haste for 1 minute (no concentration): +2 AC, advantage on Dexterity saves, double speed, and one more action each turn (one weapon attack, Dash, Disengage, Hide or Use an Object). When it ends, you can't move or act until after your next turn."},
		"2024": {"same": "Haste", "rounds": 10, "haste": true, "adv": [["save", "dex"]], "mods": [["bonus", "armor-class", 2], ["multiply", "speed-walking", 2]],
			"text": "Haste for 1 minute (no concentration): +2 AC, Advantage on Dexterity saves, double Speed, and one more action each turn (one weapon attack, Dash, Disengage, Hide or Utilize). No lethargy when it ends."}},
	"Potion of Growth": {"2014": {"same": "Enlarge", "hours_dice": "1d4", "adv": [["check", "str"], ["save", "str"]], "weapon_dice": "1d4",
			"text": "Enlarged for %s (no concentration): one size larger, advantage on Strength checks and saves, +1d4 damage with your weapons."},
		"2024": {"same": "Enlarge", "hours": 0.17, "adv": [["check", "str"], ["save", "str"]], "weapon_dice": "1d4",
			"text": "Enlarged for 10 minutes (no concentration): one size larger, Advantage on Strength checks and saves, +1d4 damage with your weapons."}},
	"Potion of Diminution": {"all": {"same": "Reduce", "hours_dice": "1d4", "dis": [["check", "str"], ["save", "str"]], "weapon_dice": "-1d4",
		"text": "Reduced for %s (no concentration): one size smaller, disadvantage on Strength checks and saves, and your weapons deal 1d4 less damage (at least 1)."}},
	"Potion of Water Breathing": {"2014": {"hours": 1, "text": "You can breathe underwater for 1 hour."},
		"2024": {"hours": 24, "text": "You can breathe underwater for 24 hours."}},
	"Potion of Gaseous Form": {"2014": {"hours": 1, "adv": [["save", "str"], ["save", "dex"], ["save", "con"]], "mods": [["resistance", "nonmagical-damage", null]],
			"text": "Gaseous Form for 1 hour (no concentration), or until you end it (a bonus action): your only speed is flying 10 ft; resistance to nonmagical damage; advantage on Strength, Dexterity and Constitution saves; you can't talk, attack, cast spells or handle objects."},
		"2024": {"hours": 1, "adv": [["save", "str"], ["save", "dex"], ["save", "con"]],
			"mods": [["resistance", "bludgeoning", null], ["resistance", "piercing", null], ["resistance", "slashing", null], ["immunity", "prone", null]],
			"text": "Gaseous Form for 1 hour (no Concentration), or until you end it (a Bonus Action): a Fly Speed of 10 ft (you hover) and no other; Resistance to Bludgeoning, Piercing and Slashing damage; immune to Prone; Advantage on Strength, Dexterity and Constitution saves; you can't attack or cast spells."}},
	"Potion of Invulnerability": {"2024": {"rounds": 10, "mods": [["resistance", "acid", null], ["resistance", "bludgeoning", null], ["resistance", "cold", null], ["resistance", "fire", null],
			["resistance", "force", null], ["resistance", "lightning", null], ["resistance", "necrotic", null], ["resistance", "piercing", null], ["resistance", "poison", null],
			["resistance", "psychic", null], ["resistance", "radiant", null], ["resistance", "slashing", null], ["resistance", "thunder", null]],
		"text": "Resistance to all damage for 1 minute."}},
	"Potion of Resistance": {"all": {"hours": 1, "pick": true, "text": "Resistance to %s damage for 1 hour."}},
	"Potion of Giant Strength": {"all": {"hours": 1, "score": true, "text": "Strength %d for 1 hour (no change if yours is that or higher)."}},
	"Potion of Mind Reading": {"2014": {"rounds": 10, "text": "Detect Thoughts (save DC 13), as the spell: 1 minute."},
		"2024": {"hours": 0.17, "text": "Detect Thoughts (save DC 13) for 10 minutes (no Concentration)."}},
	"Oil of Sharpness": {"all": {"hours": 1, "weapon": true, "text": "The weapon is magical and has +3 to attack and damage rolls for 1 hour (applying it takes 1 minute)."},
		"2024": {"hours": 0, "for_good": true, "text": "A nonmagical melee weapon that deals slashing or piercing damage becomes a +3 weapon (applying it takes 1 minute)."}},
	"Elixir of Health": {"2024": {"once": true, "ends": ["Blinded", "Deafened", "Paralyzed", "Poisoned"],
		"text": "Cures all magical contagions, and ends Blinded, Deafened, Paralyzed and Poisoned on you."}},
	"Potion of Vitality": {"2024": {"hours": 24, "ends": ["Poisoned", "Exhaustion"], "hit_dice": true,
		"text": "Ends all your Exhaustion and Poisoned. For 24 hours each Hit Die you spend gives its most."}},
	"Oil of Slipperiness": {"all": {"hours": 8, "text": "Freedom of Movement for 8 hours (applying it takes 10 minutes)."}},
	"Oil of Etherealness": {"all": {"hours": 1, "text": "Etherealness for 1 hour (applying it takes 10 minutes)."}},
}
const GIANTS := {"hill": 21, "frost": 23, "stone": 23, "fire": 25, "cloud": 27, "storm": 29}

# Haste's end (Duet's SRD gaps, 2026-12-20, #21: the next turn was a normal one). SRD 5.1: "the target
# can't move or take actions until after its next turn" (no_act: the turn lock's action, core/table_net.gd
# act_block: the bonus action too, "anything that deprives you of your ability to take actions also
# prevents you from taking a bonus action"; reactions aren't named, so they stay); SRD 5.2: "the target is
# Incapacitated and has a Speed of 0 until the end of its next turn". Speed 0 both years (core/play.gd
# speed_zero). 2014's Potion of Speed gives "the effect of the haste spell", its lethargy too; 2024's is
# "without suffering the wave of lethargy" (POTIONS: no "lethargy").
const LETHARGY := {
	"2014": {"no_act": true, "text": "Haste is over: you can't move or take actions or a bonus action until after your next turn. Reactions are still yours."},
	"2024": {"cond": "Incapacitated", "text": "Haste is over: you're Incapacitated (no actions, bonus actions or reactions) with a Speed of 0 until the end of your next turn."},
}

# This device's player's turn under way, its key (core/table_net.gd _leth_turns sets it), "" none: a
# lethargy that begins in it lasts through the next one.
static var my_turn := ""

static func _st(ch: Dictionary) -> Dictionary:
	if not (ch.get("state") is Dictionary):
		ch["state"] = {}
	return ch.state

static func year_of(ch: Dictionary) -> String:
	return "2024" if Edition.of(ch) == "2024" else "2014"

# An entry for a year: "all", then the year's fields over it.
static func _entry(table: Dictionary, fam: String, year: String) -> Dictionary:
	var e: Dictionary = table.get(fam, {})
	if e.is_empty():
		return {}
	var out: Dictionary = (e.get("all", {}) as Dictionary).duplicate(true)
	out.merge(e.get(year, {}), true)
	return out

# Which SWITCHES family an item's name is ("Flame Tongue (Longsword)", "Flame Tongue Shortsword"), or "".
static func switch_fam(name: String) -> String:
	for k in SWITCHES:
		if name.strip_edges().begins_with(k):
			return k
	return ""

# Which POTIONS family ("Potion of Hill Giant Strength" and "Potion of Giant Strength (fire)" are
# "Potion of Giant Strength"), or "".
static func potion_fam(name: String) -> String:
	var n := name.strip_edges()
	if RegEx.create_from_string("^Potion of (\\w+ )?Giant Strength").search(n) != null:
		return "Potion of Giant Strength"
	for k in POTIONS:
		if n.begins_with(k):
			return k
	return ""

static func switch_entry(fam: String, year: String) -> Dictionary:
	return _entry(SWITCHES, fam, year)

static func potion_entry(fam: String, year: String) -> Dictionary:
	return _entry(POTIONS, fam, year)

# Is it a potion or oil that lasts (Drink puts it in play), by this character's rules? (2024's Potion of
# Invulnerability on a 2014 sheet, from D&D Beyond: no, it's used one at a time.)
static func lasts(it: Dictionary, year: String) -> bool:
	return not potion_entry(potion_fam(str(it.get("name", ""))), year).is_empty()

# Strength from a giant's potion by the giant in its name; hill when the name doesn't say.
static func giant_score(name: String) -> int:
	var n := name.to_lower()
	for g in GIANTS:
		if n.contains(g):
			return int(GIANTS[g])
	return 21

static func _no_giant(name: String) -> String:
	for g in GIANTS:
		if name.to_lower().contains(g):
			return ""
	return " A hill giant's: the name doesn't say which giant (your DM can name it in the item, as \"Potion of Giant Strength (Fire)\")."

# ---------- what's on ----------

static func records(ch: Dictionary) -> Array:
	return U.ag(_st(ch), "itemsOn").filter(func(r): return r is Dictionary)

# With the castings of a spell that wait behind another one of it (state.itemsWait).
static func all_on(ch: Dictionary) -> Array:
	return U.ag(_st(ch), "itemsWait").filter(func(r): return r is Dictionary) + records(ch)

# The same spell cast twice: "the most potent effect from those castings applies while their durations overlap"
# (both years), the latest one when they're equal (2024). The others wait (under) and count once it's gone: a
# level 2 Aid after a level 5 one, a second cleric's Bless. They're kept apart from what's on, so a device with
# an older build counts only the one that is.
static func _put(ch: Dictionary, list: Array) -> void:
	var best := {}
	for r in list:
		if str(r.get("kind", "")) == "spell" and (not best.has(str(r.name)) or _power(r) >= _power(best[str(r.name)])):
			best[str(r.name)] = r
	var wait := list.filter(func(r): return str(r.get("kind", "")) == "spell" and not is_same(r, best[str(r.name)]))
	for r in wait:
		r["under"] = true
	for r in best.values():
		r.erase("under")
	_st(ch)["itemsOn"] = list.filter(func(r): return not r.get("under", false))
	_st(ch)["itemsWait"] = wait
	if wait.is_empty():
		_st(ch).erase("itemsWait")

# How strong a casting is, against another of the same spell: Aid's hit points, Heroism's temporary ones.
static func _power(r: Dictionary) -> int:
	return int(r.get("hp", 0)) + (int(r.get("mod", 0)) if spell_fx(r).has("temp_turn") else 0)

static func entry_of(ch: Dictionary, r: Dictionary) -> Dictionary:
	if r.get("e") is Dictionary:
		return r.e  # its own (riding your steed: core/steed.gd)
	if r.get("tired", false):
		return LETHARGY.get(str(r.get("year", year_of(ch))), {})
	var y := str(r.get("year", year_of(ch)))
	match str(r.get("kind", "")):
		"switch":
			return switch_entry(str(r.fam), y)
		"spell":
			return spell_fx(r)
		"feature":
			return load("res://core/oath.gd").entry(ch, r)
	return potion_entry(str(r.fam), y)

# ---------- spells on you (data/in_app.json "buff", core/in_app.gd) ----------
# A spell's effect on this character, from their own cast or another player's: {key, kind "spell",
# name (the spell), fam (the same), year (this character's rules), by (the caster's name), from
# (the caster's device; "" this one), level, pick, choose, mod (the caster's spellcasting modifier:
# Heroism), hp (Aid's), conc (the spell, when it ends with the caster's concentration), at, fight,
# round, rounds, hours}. Its numbers come from this device's own in_app.json, for this character's
# year (a 2014 character sees the 2014 rules, whoever cast it).
static func spell_fx(r: Dictionary) -> Dictionary:
	var e := InApp.buff_of(str(r.get("name", "")), str(r.get("year", "2014")))
	var ch_ = e.get("choose")
	if ch_ is Dictionary and str(r.get("choose", "")) != "" and ch_.get(str(r.choose)) is Dictionary:
		e.merge(ch_[str(r.choose)], true)
	return e

# Put a spell's effect on (one of a kind counts at a time, _put; the same caster's again starts over, unless the
# last one is stronger). Returns what's said about a condition it gave.
static func add_spell(ch: Dictionary, r: Dictionary) -> String:
	r["kind"] = "spell"
	r["fam"] = str(r.get("name", ""))
	r["year"] = year_of(ch)
	if not r.has("key"):
		r["key"] = "sp:%s:%d" % [str(r.name), Time.get_ticks_usec()]
	if int(r.get("at", 0)) <= 0:
		r["at"] = int(Time.get_unix_time_from_system())
	var e := spell_fx(r)
	if e.is_empty():
		return ""
	var hp_up := (e.get("mods", []) as Array).any(func(row): return row is Array and row.size() > 1 and str(row[1]) == "hit-points")
	var was0: bool = hp_up and int(load("res://core/engine.gd").compute(ch).hitPoints.current) <= 0
	# Dead: Aid's hit points don't bring you back (Duet's code check, 2026-12-17).
	var P = load("res://core/play.gd")
	if hp_up and P.heal_blocked(ch) != "":
		return P.heal_blocked(ch)
	var old := records(ch).filter(func(x): return str(x.get("kind", "")) == "spell" and str(x.get("name", "")) == str(r.name))
	_put(ch, all_on(ch).filter(func(x): return not (str(x.get("kind", "")) == "spell" and str(x.get("name", "")) == str(r.name) and str(x.get("from", "")) == str(r.get("from", "")) and _power(x) <= _power(r))) + [r])
	if r.get("under", false):
		return "The stronger one on you counts until it ends."
	_conds_after(ch, old, false, true)  # on you again at once: no lethargy between
	if int(r.get("temp", 0)) > 0:
		P.give_temp(ch, int(r.temp), str(r.key))  # Bear's Endurance: "lost when the spell ends"
	if was0:
		P.set_death_saves(ch, 0, 0)  # Aid at 0 HP: up again, the saves cleared
		P.undo_down(ch, false)  # no longer Unconscious (still Prone), as a heal's (Duet)
	return _cond_on(ch, e)

# A caster's concentration on it ended (their device says, or this one's own): it ends here.
# from: the caster's device ("" this one). Names ended.
static func end_spell(ch: Dictionary, name: String, from: String, any := false) -> Array:
	var gone := all_on(ch).filter(func(r): return str(r.get("kind", "")) == "spell" and str(r.get("name" if any else "conc", "")) == name and str(r.get("from", "")) == from)
	if gone.is_empty():
		return []
	_put(ch, all_on(ch).filter(func(r): return not (r in gone)))
	_conds_after(ch, gone)
	return gone.map(func(r): return str(r.name))

# This character's own concentration moved on: what it held on them ends.
static func conc_check(ch: Dictionary, conc_now: String) -> Array:
	var gone := all_on(ch).filter(func(r): return str(r.get("kind", "")) == "spell" and str(r.get("conc", "")) != "" and str(r.get("from", "")) == "" and str(r.conc) != conc_now)
	if gone.is_empty():
		return []
	_put(ch, all_on(ch).filter(func(r): return not (r in gone)))
	_conds_after(ch, gone)
	return gone.map(func(r): return str(r.name))

# Your turn starts: what lasts "until the start of your next turn" ends (Shield's +5 AC; Duet's night
# list, 2026-12-19: it counted for the one hit only). core/table_net.gd _buzz_turn. Names ended.
static func turn_start(ch: Dictionary) -> Array:
	var gone := all_on(ch).filter(func(r): return str(r.get("kind", "")) == "spell" and spell_fx(r).get("until_turn", false))
	if gone.is_empty():
		return []
	_put(ch, all_on(ch).filter(func(r): return not (r in gone)))
	_conds_after(ch, gone)
	return gone.map(func(r): return str(r.name))

# Shield is up on you: no damage from Magic Missile (both years).
static func shielded(ch: Dictionary) -> bool:
	return has_spell(ch, "Shield")

# Temporary hit points at the start of your turn (Heroism: the caster's spellcasting modifier).
static func turn_temp(ch: Dictionary) -> int:
	var n := 0
	for r in records(ch):
		if str(r.get("kind", "")) == "spell" and str(spell_fx(r).get("temp_turn", "")) != "":
			n = maxi(n, int(r.get("mod", 0)))
	return n

# Regenerate on them, both years: "the target regains 1 hit point at the start of each of its turns", at 0 too, not when
# dead. Once a turn (key), whatever starts the app again. What they got back.
static func turn_heal(ch: Dictionary, key: String) -> int:
	var n := 0
	for r in records(ch):
		if str(r.get("kind", "")) == "spell":
			n = maxi(n, int(spell_fx(r).get("hp_turn", 0)))
	var P = load("res://core/play.gd")
	if n <= 0 or key == "" or P.heal_blocked(ch) != "" or str(P._state(ch).get("regrew", "")) == key:
		return 0
	P._state(ch)["regrew"] = key
	var was: int = P.heal_pool(ch)
	P.heal(ch, n)
	return P.heal_pool(ch) - was

# The casting those come from when they go with it (2014's Heroism: "the target loses any remaining temporary hit
# points from this spell"; core/play.gd give_temp), else "".
static func turn_temp_from(ch: Dictionary) -> String:
	for r in records(ch):
		if str(r.get("kind", "")) == "spell" and spell_fx(r).get("temp_ends", false) and int(r.get("mod", 0)) == turn_temp(ch):
			return str(r.get("key", ""))
	return ""

# The switches this character has, usable now (equipped, or carried for the broom and the gem;
# attuned when it needs it): [{id, name, fam, e, on}], in the gear's order. None in a beast's shape: what was on goes off.
static func switches(ch: Dictionary) -> Array:
	if ItemRules.merged(ch):
		return []
	var y := year_of(ch)
	var out := []
	for it in U.ag(ch, "items"):
		var fam := switch_fam(str(it.get("name", "")))
		if fam == "" or int(U.num(it.get("quantity", 1))) <= 0:
			continue
		var e := switch_entry(fam, y)
		if e.is_empty():  # the other year's (2024's Cloak of Invisibility)
			continue
		if U.truthy(it.get("requiresAttunement")) and not U.truthy(it.get("attuned")):
			continue
		if not U.truthy(it.get("equipped")) and not e.get("carried", false):
			continue
		if e.get("hidden", false) and not is_on(ch, str(it.get("id", ""))):
			continue
		out.append({"id": str(it.get("id", "")), "name": str(it.get("name", "")), "fam": fam, "e": e, "on": is_on(ch, str(it.get("id", "")))})
	return out

# The switch items that can't be switched on yet, and why ("attune", "equip"): Gwark's Flame Tongue
# added in a fight (the user's test, 2026-12-13: "did not see a way to turn on flame tongue"). The
# Bonus list says so, with the item's card to attune or equip it.
static func switch_waits(ch: Dictionary) -> Array:
	if ItemRules.merged(ch):
		return []
	var y := year_of(ch)
	var out := []
	for it in U.ag(ch, "items"):
		var fam := switch_fam(str(it.get("name", "")))
		if fam == "" or int(U.num(it.get("quantity", 1))) <= 0:
			continue
		var e := switch_entry(fam, y)
		if e.is_empty() or e.get("hidden", false):
			continue
		var why := ""
		if U.truthy(it.get("requiresAttunement")) and not U.truthy(it.get("attuned")):
			why = "equip" if not U.truthy(it.get("equipped")) and load("res://core/play.gd").wear_attunes(ch, it) else "attune"
		elif not U.truthy(it.get("equipped")) and not e.get("carried", false):
			why = "equip"
		if why != "":
			out.append({"id": str(it.get("id", "")), "name": str(it.get("name", "")), "fam": fam, "e": e, "why": why})
	return out

static func is_on(ch: Dictionary, id: String) -> bool:
	return records(ch).any(func(r): return str(r.get("kind", "")) == "switch" and str(r.get("id", "")) == id)

# A potion of that kind, drunk and still on ("Potion of Animal Friendship": core/item_spells.gd options).
static func drunk(ch: Dictionary, fam: String) -> Dictionary:
	for r in records(ch):
		if str(r.get("kind", "")) == "potion" and str(r.get("fam", "")) == fam:
			return r
	return {}

static func drunk_done(ch: Dictionary, fam: String) -> void:
	_put(ch, all_on(ch).filter(func(r): return not (str(r.get("kind", "")) == "potion" and str(r.get("fam", "")) == fam)))

# The weapon a Rod of Lordly Might is now, "" for its mace.
static func form(ch: Dictionary, id: String) -> String:
	for r in records(ch):
		if str(r.get("id", "")) == id and str(r.get("fam", "")) == "Rod of Lordly Might":
			return str(r.get("form", "Longsword"))
	return ""

# An Oil of Sharpness is on this weapon (2014's hour).
static func oiled(ch: Dictionary, id: String) -> bool:
	return records(ch).any(func(r): return str(r.get("blade", "")) == id)

# An Oathbow's sworn enemy, once named (its switch): the record, with who, its token's id. Else {}.
static func sworn(ch: Dictionary) -> Dictionary:
	for r in records(ch):
		if str(r.get("fam", "")) == "Oathbow":
			return r
	return {}

# Switch an item on or off. Returns what the player should hear ("" if nothing): no charges left,
# the condition it gave or took away. undo: the turn's Undo of one (ui/turn_ui.gd): that use, or its end, never was.
static func set_switch(ch: Dictionary, it: Dictionary, on: bool, fight_id := "", round := 0, undo := false) -> String:
	var id := str(it.get("id", ""))
	var fam := switch_fam(str(it.get("name", "")))
	var e := switch_entry(fam, year_of(ch))
	if e.is_empty():
		return ""
	if not on:
		var gone := records(ch).filter(func(r): return str(r.get("kind", "")) == "switch" and str(r.get("id", "")) == id)
		_put(ch, all_on(ch).filter(func(r): return not (r in gone)))
		for r in gone:
			# Off again within a minute, out of a fight: a slip, as below.
			r["slip"] = undo or (str(r.get("fight", "")) == "" and Time.get_unix_time_from_system() - U.num(r.get("at")) <= 60)
			if int(e.get("again_dc", 0)) > 0 and r.slip and (undo or not r.has("saved")):
				_time(ch, id, -1)
				if U.truthy(r.get("tired_by")):
					var P = load("res://core/play.gd")
					P.set_exhaustion(ch, P.exhaustion(ch) - 1)
		# Off within a minute: switched on by mistake, and another can be sworn at once (the review, 2026-12-26).
		if e.get("next_dawn", false) and gone.any(func(r): return Time.get_unix_time_from_system() - U.num(r.get("at")) > 60):
			_st(ch)["itemDawn"] = U.dg(_st(ch), "itemDawn").merged({"sw:" + id: 1}, true)
		return _conds_after(ch, gone)
	if is_on(ch, id):
		return ""
	if undo:
		_put(ch, all_on(ch).filter(func(r): return str(r.get("key", "")) != "wait:" + id))
	var no := switch_no(ch, id, e)
	if no != "":
		return no
	if e.get("next_dawn", false) and int(U.num(U.dg(_st(ch), "itemDawn").get("sw:" + id))) > 0:
		return "No charges left: a new one after the next dawn (a long rest brings it)."
	if e.get("dawn", false):
		var used := U.dg(_st(ch), "itemDawn")
		if int(U.num(used.get("sw:" + id))) > 0:
			return "No charges left: once a dawn (a long rest brings it back)."
		used["sw:" + id] = 1
		_st(ch)["itemDawn"] = used
	if int(e.get("charge", 0)) > 0:
		var c = it.get("charges")
		if c is Dictionary and U.num(c.get("max")) > 0:
			if int(U.num(c.max)) - int(U.num(c.get("used"))) < int(e.charge):
				return "No charges left: %s." % (str(c.get("resetText", "")) if str(c.get("resetText", "")) != "" else "they come back at dawn")
			c["used"] = int(U.num(c.get("used"))) + int(e.charge)
	var r := {"key": "sw:" + id, "kind": "switch", "id": id, "name": str(it.get("name", "")), "fam": fam, "year": year_of(ch),
		"at": int(Time.get_unix_time_from_system()), "fight": fight_id, "round": round, "rounds": int(e.get("rounds", 0)), "hours": float(e.get("hours", 0))}
	if e.get("turn_end", false):
		r["made"] = my_turn  # (it lasts through the next one)
	if int(e.get("in_all", 0)) > 0:
		r["secs"] = time_left(ch, id, e)
	Clock.forget(ch, "item:" + str(r.key))  # (its last time on isn't this one)
	var said := ""
	if int(e.get("again_dc", 0)) > 0 and not undo:
		# Both years: "Whenever you use the ring again before taking a long rest, you must succeed on a DC 15
		# Constitution saving throw or gain one level of exhaustion." The app rolls it, as Relentless Rage's.
		if _time_of(ch, id) > 0:
			var P = load("res://core/play.gd")
			var s: Dictionary = P.own_save(ch, "con", int(e.again_dc))
			r["saved"] = s.ok
			said = "Again before a long rest: %s, %s." % [s.said, "saved" if s.ok else "failed: a level of exhaustion"]
			if not s.ok:
				P.set_exhaustion(ch, P.exhaustion(ch) + 1)
				r["tired_by"] = true
		_time(ch, id, 1)
	_put(ch, all_on(ch) + [r])
	return " ".join([said, _cond_on(ch, e)]).strip_edges()

# ---------- a switch's time in all, and its wait ----------

static func _time_of(ch: Dictionary, id: String) -> int:
	return int(U.num(U.dg(_st(ch), "itemTime").get(id)))

static func _time(ch: Dictionary, id: String, more: int) -> void:
	var t := U.dg(_st(ch), "itemTime")
	t[id] = _time_of(ch, id) + more
	if int(t[id]) <= 0:
		t.erase(id)
	_st(ch)["itemTime"] = t
	if t.is_empty():
		_st(ch).erase("itemTime")

# How long this one has been on, in seconds: the rounds of a fight at the table and the DM's steps (core/clock.gd),
# not this world's time.
static func _ran(ch: Dictionary, r: Dictionary) -> int:
	var s := int(U.num(r.get("secs")))
	return clampi(s - Clock.left_of(ch, "item:" + str(r.key), s), 0, s) if Clock.seen(ch, "item:" + str(r.get("key", ""))) else 0

# Seconds left of what it has in all (in_all), now.
static func time_left(ch: Dictionary, id: String, e: Dictionary) -> int:
	var n := int(e.get("in_all", 0)) - _time_of(ch, id)
	for r in records(ch):
		if str(r.get("kind", "")) == "switch" and str(r.get("id", "")) == id:
			n -= _ran(ch, r)
	return maxi(0, n)

# The wait it's in once off (Wings of Flying), {} for none.
static func waiting(ch: Dictionary, id: String) -> Dictionary:
	for r in records(ch):
		if str(r.get("key", "")) == "wait:" + id:
			return r
	return {}

# Why it can't be switched on now, for its time used up or its wait ("" it can).
static func switch_no(ch: Dictionary, id: String, e: Dictionary) -> String:
	if int(e.get("in_all", 0)) > 0 and time_left(ch, id, e) <= 0:
		return "No time left: its %s are used up. A long rest brings %s back." % [Clock.long(int(e.in_all)), Clock.long(int(e.back)) if e.has("back") else "them"]
	var w := waiting(ch, id)
	return "" if w.is_empty() else "Not yet: it needs 1d%d hours after each use (%s)." % [int(e.get("wait_dice", 12)), time_line(ch, w)]

# A few words for its row: the time it has left once some is used, its wait, a save at the next use. "" none.
static func switch_note(ch: Dictionary, id: String, e: Dictionary) -> String:
	var no := switch_no(ch, id, e)
	if no != "" and not is_on(ch, id):
		return no
	if int(e.get("in_all", 0)) > 0 and (is_on(ch, id) or _time_of(ch, id) > 0):
		return "%s left of its %s." % [Clock.left_words(time_left(ch, id, e)), Clock.long(int(e.in_all))]
	if int(e.get("again_dc", 0)) > 0 and _time_of(ch, id) > 0 and not is_on(ch, id):
		return "Used since your last long rest: a DC %d CON save, or a level of exhaustion." % int(e.again_dc)
	return ""

# Freedom of Movement on them (the spell, the Oil of Slipperiness, a Ring of Free Action): its name, "" for none. Both
# years: difficult terrain costs nothing more, and magic "can neither reduce [their] speed nor cause [them] to be
# paralyzed or restrained". What isn't magic still can (a net, a ghoul's claws).
const FREES := ["Paralyzed", "Restrained"]
static func free_of(ch: Dictionary) -> String:
	for r in records(ch):
		if str(r.get("name", "")) in ["Freedom of Movement", "Oil of Slipperiness"]:
			return str(r.name)
	for it in [] if ItemRules.merged(ch) else U.ag(ch, "items"):
		if it is Dictionary and str(it.get("name", "")) == "Ring of Free Action" and U.truthy(it.get("equipped")) and U.truthy(it.get("attuned")):
			return "Ring of Free Action"
	return ""

# In the misty cloud of Gaseous Form (the spell or its potion). Both years: "the target's only method of movement is" a
# flying speed of 10 feet, and "the target can't attack or cast spells". Speeds and attacks: core/engine.gd; spells:
# core/effects.gd no_casting; the turn: core/table_net.gd act_block and my_turn.
const CLOUDS := ["Gaseous Form", "Potion of Gaseous Form"]
const CLOUD_FT := 10
const CLOUD_WHY := "You're a misty cloud (Gaseous Form): no attacks and no spells."

static func cloud(ch: Dictionary) -> bool:
	return records(ch).any(func(r): return str(r.get("name", "")) in CLOUDS)

# "The spell ends if the creature drops to 0 hit points": not with any other Unconscious. The records ended, for an undo.
# One held by their own concentration ends with that.
static func cloud_falls(ch: Dictionary) -> Array:
	var gone := records(ch).filter(func(r): return str(r.get("name", "")) in CLOUDS and (str(r.get("conc", "")) == "" or str(r.get("from", "")) != ""))
	if gone.size():
		_put(ch, all_on(ch).filter(func(r): return not (r in gone)))
	return gone

# These went off: the time they ran is used up, a wait begins. all: the clock ended them, so all they had.
static func _used_up(ch: Dictionary, gone: Array, all := false) -> void:
	for r in gone:
		if str(r.get("kind", "")) != "switch" or r.has("spent"):
			continue
		var e := entry_of(ch, r)
		var id := str(r.get("id", ""))
		var slip: bool = r.get("slip", false) == true
		if int(e.get("in_all", 0)) > 0:
			var s := int(U.num(r.get("secs")))
			r["spent"] = s if all else mini(s, maxi(_ran(ch, r), 0 if slip else int(e.get("least", 0))))
			_time(ch, id, int(r.spent))
		elif int(e.get("wait_dice", 0)) > 0 and not slip:
			r["spent"] = 0
			_put(ch, all_on(ch).filter(func(x): return str(x.get("key", "")) != "wait:" + id) + [{"key": "wait:" + id, "kind": "wait", "id": id, "name": str(r.name) + " (folded)",
				"fam": str(r.fam), "at": int(Time.get_unix_time_from_system()), "fight": "", "round": 0, "rounds": 0, "hours": float(randi_range(1, int(e.wait_dice))),
				"e": {"text": "Used: it can't be used again until this is over."}}])

# A rest and those two: a long one brings the time back (2014's Winged Boots: 2 hours of it, our reading of "2 hours
# for every 12 they aren't in use"), and a wait is shorter by the rest's hours (the DM's clock, when used, says so itself).
static func _time_rest(ch: Dictionary, long: bool) -> void:
	if long:
		for id in U.dg(_st(ch), "itemTime").keys():
			var it = load("res://core/play.gd").item(ch, str(id))
			var e := switch_entry(switch_fam(str(it.get("name", ""))), year_of(ch)) if it is Dictionary else {}
			_time(ch, str(id), -(int(e.back) if e.has("back") else _time_of(ch, str(id))))
	if Clock.used(ch):
		return
	for r in all_on(ch):
		if str(r.get("kind", "")) == "wait":
			r["hours"] = float(r.get("hours", 0)) - (8.0 if long else 1.0)
	_put(ch, all_on(ch).filter(func(r): return str(r.get("kind", "")) != "wait" or float(r.get("hours", 0)) > 0.0))

# Two potions of one kind that do the same: the same damage type, Strength or weapon.
static func _does_same(a: Dictionary, b: Dictionary) -> bool:
	return ["pick", "score", "blade"].all(func(k): return a.get(k) == b.get(k))

# Drink a potion that lasts (one is used up by the caller): in play from now. pick: the damage type
# for Resistance (the DM's choice). blade: an Oil of Sharpness's weapon. Returns {said, temp (temporary HP to give), hours (rolled), rec}.
static func drink(ch: Dictionary, it: Dictionary, pick := "", fight_id := "", round := 0, blade := "") -> Dictionary:
	var name := str(it.get("name", ""))
	var fam := potion_fam(name)
	var e := potion_entry(fam, year_of(ch))
	if e.is_empty():
		return {"said": "", "temp": 0}
	var r := {"key": "po:%s:%d" % [fam, Time.get_ticks_usec()], "kind": "potion", "id": str(it.get("id", "")), "name": name, "fam": fam, "year": year_of(ch),
		"at": int(Time.get_unix_time_from_system()), "fight": fight_id, "round": round, "rounds": int(e.get("rounds", 0)), "hours": float(e.get("hours", 0))}
	if str(e.get("hours_dice", "")) != "":
		r.hours = float(randi_range(1, 4))  # 1d4 hours
	if e.get("pick", false):
		r["pick"] = pick if pick != "" else ItemRules.picked(it)
	if e.get("score", false):
		r["score"] = giant_score(name)
	if blade != "":
		r["blade"] = blade
	var out := {"said": _cond_on(ch, e), "temp": 0, "hours": r.hours, "rec": r}
	if e.has("ends"):
		out.said = _ends(ch, e, r)
	if e.get("once", false):
		return out
	# The same potion again starts it over, and what's left of its temporary hit points goes with the new one. Not one
	# that does something else: resistance to another damage type, another giant's Strength (the higher one counts), oil
	# on another weapon.
	var same := func(x) -> bool: return str(x.get("kind", "")) == "potion" and str(x.get("fam", "")) == fam and _does_same(x, r)
	if all_on(ch).any(func(x): return same.call(x) and str(x.get("key", "")) == str(_st(ch).get("tempFrom", "-"))):
		ch.state["tempFrom"] = r.key
	_put(ch, all_on(ch).filter(func(x): return not same.call(x)) + [r])
	if int(e.get("temp", 0)) > 0:
		out.temp = int(e.temp)
	return out

# The conditions it ends; what went is kept in r, for the turn's Undo (undrink).
static func _ends(ch: Dictionary, e: Dictionary, r: Dictionary) -> String:
	var P = load("res://core/play.gd")
	r["ended"] = (e.ends as Array).filter(func(c): return c != "Exhaustion" and P.on_sheet(ch, c))
	for c in r.ended:
		P.set_condition(ch, c, false)
	var said: Array = r.ended.duplicate()
	if "Exhaustion" in e.ends and P.exhaustion(ch) > 0:
		r["tired_was"] = P.exhaustion(ch)
		P.set_exhaustion(ch, 0)
		said.append("Exhaustion")
	return "Over: %s." % ", ".join(said) if said.size() else ""

static func undrink(ch: Dictionary, r: Dictionary) -> void:
	var P = load("res://core/play.gd")
	for c in U.ag(r, "ended"):
		P.set_condition(ch, str(c), true)
	if int(U.num(r.get("tired_was"))) > 0:
		P.set_exhaustion(ch, int(r.tired_was))

# A Potion of Vitality is at work: Hit Dice give their most.
static func full_dice(ch: Dictionary) -> bool:
	return records(ch).any(func(r): return entry_of(ch, r).get("hit_dice", false))

static func _cond_on(ch: Dictionary, e: Dictionary) -> String:
	var c := str(e.get("cond", ""))
	if c == "":
		return ""
	var Play = load("res://core/play.gd")
	if not (c in Play.conditions(ch)):
		return str(Play.set_condition(ch, c, true))
	return ""

# After some went: the conditions they gave, unless something still on gives them too; and their
# extra hit points (Aid): the most comes down, the hit points you have stay, up to it (both years;
# the damage taken is counted down by as many, so the drop isn't taken as damage). Haste among them:
# its lethargy begins (LETHARGY), unless tired is false (a rest, the fight's end, cast on you again).
# again: a new casting of the same spell took over: all its hit points are new after the same caster's, only the
# difference after one that waits now. Else, when one that waited counts now, only the difference goes; one that
# waited itself gave nothing.
static func _conds_after(ch: Dictionary, gone: Array, tired := true, again := false) -> String:
	var Play = load("res://core/play.gd")
	_used_up(ch, gone)
	var now_on := {}
	for r in records(ch):
		if str(r.get("kind", "")) == "spell" and not again:
			now_on[str(r.get("name", ""))] = int(r.get("hp", 0))
	for r in gone:
		var hp := -int(now_on.get(str(r.get("name", "")), 0))
		for row in entry_of(ch, r).get("mods", []):
			if row is Array and row.size() > 2 and str(row[1]) == "hit-points" and not r.get("under", false):
				hp += int(r.get("hp", row[2]))
		if hp > 0 and ch.get("state") is Dictionary:
			var dmg := int(U.num(ch.state.get("damage", 0)))
			ch.state["damage"] = maxi(0, dmg - hp)
			r["cut"] = mini(dmg, hp)  # (an Undo puts it back: undo_end)
	# A Potion of Heroism's temporary hit points "last for 1 hour": what's left of them goes with it.
	if ch.get("state") is Dictionary and gone.any(func(r): return str(r.get("key", "")) == str(ch.state.get("tempFrom", "-"))):
		Play.set_temp(ch, 0)
	var still := {}
	for r in records(ch):
		var c := str(entry_of(ch, r).get("cond", ""))
		if c != "":
			still[c] = true
	var said := []
	for r in gone:
		var c := str(entry_of(ch, r).get("cond", ""))
		# (had: the lethargy's Incapacitated was on already, from something else: it stays)
		if c != "" and not still.has(c) and c in Play.conditions(ch) and not r.get("had", false):
			Play.set_condition(ch, c, false)
			said.append("You're no longer %s." % c.to_lower())
	for r in gone:
		if tired and entry_of(ch, r).get("lethargy", false) and not now_on.has(str(r.get("name", ""))):
			said.append(_lethargy_on(ch, str(r.get("name", "Haste"))))
			break
	return " ".join(said.filter(func(x): return str(x) != ""))

# Haste's lethargy begins (from: what ended, "Haste"). One at a time. Returns what's said.
static func _lethargy_on(ch: Dictionary, from: String) -> String:
	var Play = load("res://core/play.gd")
	var y := year_of(ch)
	var e: Dictionary = LETHARGY[y]
	var c := str(e.get("cond", ""))
	var r := {"key": "sp:lethargy:%d" % Time.get_ticks_usec(), "kind": "spell", "name": "Lethargy (%s ended)" % from, "fam": "Lethargy", "year": y, "tired": true,
		"made": my_turn, "at": int(Time.get_unix_time_from_system()), "fight": "", "round": 0, "rounds": 1, "hours": 0.0, "had": c != "" and c in Play.conditions(ch)}
	_put(ch, all_on(ch).filter(func(x): return not x.get("tired", false)) + [r])
	var ended := _cond_on(ch, e)  # 2024's Incapacitated: the concentration it ends
	return str(e.text) + ((" %s ends." % ended) if ended != "" else "")

# The lethargy on you (its name: "Lethargy (Haste ended)"), or "". no_act: only the one that stops your
# actions without a condition (2014's: the turn lock, core/table_net.gd act_block).
static func lethargy(ch: Dictionary, no_act := false) -> String:
	for r in records(ch):
		if r.get("tired", false) and (not no_act or entry_of(ch, r).get("no_act", false)):
			return str(r.name)
	return ""

# Does it last until the end of your next turn (a lethargy, a Robe of Scintillating Colors)?
static func to_turn_end(ch: Dictionary, r: Dictionary) -> bool:
	return r.get("tired", false) or entry_of(ch, r).get("turn_end", false)

# Your turn starts (key: core/table_net.gd _turn_key): a lethargy from before it ends with this turn
# (armed); one begun in it (made) waits for the next. One armed for a turn of yours whose end this
# device missed (the app closed) is over. Names ended.
static func lethargy_turn_start(ch: Dictionary, key: String) -> Array:
	var gone := []
	for r in records(ch):
		if not to_turn_end(ch, r):
			continue
		var armed := str(r.get("armed", ""))
		if armed != "" and armed != key:
			gone.append(r)
		elif str(r.get("made", "")) != key:
			r["armed"] = key
	return _lethargy_off(ch, gone)

# Your turn ends: the lethargy that was to end with it is over. Names ended.
static func lethargy_turn_end(ch: Dictionary, key: String) -> Array:
	return _lethargy_off(ch, records(ch).filter(func(r): return to_turn_end(ch, r) and str(r.get("armed", "")) == key))

static func _lethargy_off(ch: Dictionary, gone: Array) -> Array:
	if gone.is_empty():
		return []
	_put(ch, all_on(ch).filter(func(r): return not (r in gone)))
	_conds_after(ch, gone)
	return gone.map(func(r): return str(r.name))

# A condition with a time of its own (the DM's call: "Poisoned for 1 hour"), kept beside the potions till it's up; a
# minute counts the rounds of a fight. Taken off by hand, its time goes too (core/play.gd set_condition).
static func cond_for(ch: Dictionary, name: String, secs: int, from: String, fight_id := "", round := 0) -> void:
	var short := secs <= 60
	_put(ch, all_on(ch) + [{"key": "cond:%s:%d" % [name, Time.get_ticks_usec()], "kind": "cond", "id": "", "name": "%s (%s)" % [name, from], "fam": name, "at": int(Time.get_unix_time_from_system()),
		"fight": fight_id if short else "", "round": round, "rounds": 10 if short else 0, "hours": 0.0 if short else secs / 3600.0, "e": {"cond": name, "text": "From %s." % from}}])

static func cond_time(ch: Dictionary, name: String) -> Dictionary:
	for r in records(ch):
		if str(r.get("kind", "")) == "cond" and str(r.get("fam", "")) == name:
			return r
	return {}

# End one (End on its card). Returns what's said about a condition it took away.
static func end(ch: Dictionary, key: String) -> String:
	var gone := all_on(ch).filter(func(r): return str(r.get("key", "")) == key)
	_put(ch, all_on(ch).filter(func(r): return str(r.get("key", "")) != key))
	return _conds_after(ch, gone)

# Dispel Magic on you, both years: the spells of the slot's level or lower end, or those whose check was made
# (keys). {ended: names, left: [{key, name, level}] (each needs a check), held: [[caster's device, "" you; spell]…], those
# ended that were concentrated on (core/table_net.gd dispelled)}.
static func dispel(ch: Dictionary, lv: int, keys := []) -> Dictionary:
	var out := {"ended": [], "left": [], "held": []}
	for r in all_on(ch).filter(func(x): return str(x.get("kind", "")) == "spell" and not x.get("tired", false)):  # (Haste's lethargy is no spell)
		if int(r.get("level", 0)) <= lv or str(r.key) in keys:
			out.ended.append(str(r.name))
			if str(r.get("conc", "")) != "":
				out.held.append([str(r.get("from", "")), str(r.conc)])
			end(ch, str(r.key))
		else:
			out.left.append({"key": str(r.key), "name": str(r.name), "level": int(r.level)})
	return out

# What has run out: a minute or less, by the fight's rounds, or (out of a fight) by the clock.
# Removed; their names returned.
static func prune(ch: Dictionary, fight_id: String, round := -1) -> Array:
	var now := int(Time.get_unix_time_from_system())
	# Cast just before the fight (Bless at the door), then the DM started it: it joins this fight
	# and counts its rounds from now, not the clock (Duet, 2026-12-17: gone after a real minute,
	# usually still round 1). Cast more than 10 minutes ago: the clock's, gone below.
	if fight_id != "" and round >= 0:
		for r in all_on(ch):
			if int(r.get("rounds", 0)) > 0 and str(r.get("fight", "")) == "" and now - int(r.get("at", now)) < 600:
				r["fight"] = fight_id
				r["round"] = round
	var gone := all_on(ch).filter(func(r):
		var n := int(r.get("rounds", 0))
		if n <= 0:
			return false
		if to_turn_end(ch, r):
			# Haste's lethargy ends with your next turn (lethargy_turn_end). With no fight, after a minute of
			# the clock (or the first turn of a fight started meanwhile, which takes it in above); in one, two
			# rounds at most, in case this device missed that turn's end.
			if str(r.get("fight", "")) == "":
				return now - int(r.get("at", now)) >= 60
			n = 2
		if str(r.get("fight", "")) != "":
			if str(r.fight) == fight_id:
				# Until the start of your next turn (Shield): turn_start ends it; a round more here only in
				# case this device missed its turn's start.
				if str(r.get("kind", "")) == "spell" and spell_fx(r).get("until_turn", false):
					n += 1
				# A minute lasts to your own turn in its last round, as your concentration does (core/table_net.gd
				# _clock_tick), not to the top of that round; a round more if this device missed that turn.
				var went := round - int(r.get("round", 0))
				return round >= 0 and (went > n or (went == n and (n < 10 or my_turn != "")))
			# Its fight is over (or another one is on): gone; with no fight to be seen (a phone off the
			# table for a moment), after an hour.
			return fight_id != "" or now - int(r.get("at", now)) >= 3600
		return not Clock.holds(ch, "item:" + str(r.get("key", ""))) and now - int(r.get("at", now)) >= n * 6)
	# A switch on an item put away, unattuned, gone or merged into a beast's shape: off (its flame doesn't burn in the
	# pack). An Oathbow's oath waits for the shape's end: it's sworn until the next dawn.
	var usable := {}
	for w in switches(ch):
		usable[str(w.id)] = true
	gone.append_array(records(ch).filter(func(r): return str(r.get("kind", "")) == "switch" and not usable.has(str(r.get("id", ""))) and not (r in gone) \
		and not (ItemRules.merged(ch) and entry_of(ch, r).get("next_dawn", false))))
	# A Sacred Weapon you don't carry any more.
	gone.append_array(records(ch).filter(func(r): return str(r.get("kind", "")) == "feature" and str(r.get("id", "")) != "" and not (r in gone) \
		and not U.ag(ch, "items").any(func(it): return it is Dictionary and str(it.get("id", "")) == str(r.id))))
	if gone.is_empty():
		return []
	_put(ch, all_on(ch).filter(func(r): return not (r in gone)))
	# Ended with a fight that's over: no lethargy after it (as end_of_fight).
	var over := gone.filter(func(r): return str(r.get("fight", "")) != "" and str(r.fight) != fight_id)
	_conds_after(ch, gone.filter(func(r): return not (r in over)))
	_conds_after(ch, over, false)
	return gone.map(func(r): return str(r.name))

# The fight is over: what lasts a minute or less ends with it. Returns the records (for an undo).
static func end_of_fight(ch: Dictionary, fight_id: String, conc_ended := "") -> Array:
	# conc_ended: the concentration the fight's end took (core/play.gd): what it held on you goes
	# with it, in the undo (Keep them puts it back).
	var gone := all_on(ch).filter(func(r):
		var timed: bool = int(r.get("rounds", 0)) > 0 and fight_id != "" and str(r.get("fight", "")) == fight_id
		var held: bool = conc_ended != "" and str(r.get("kind", "")) == "spell" and str(r.get("from", "")) == "" and str(r.get("conc", "")) == conc_ended
		return timed or held)
	if gone.size():
		_put(ch, all_on(ch).filter(func(r): return not (r in gone)))
		_conds_after(ch, gone, false)  # out of the fight: no turns for a lethargy to last
	return gone

# These are over (the game clock, core/clock.gd): in a fight Haste's lethargy begins.
static func end_these(ch: Dictionary, gone: Array) -> String:
	_put(ch, all_on(ch).filter(func(r): return not (r in gone)))
	_used_up(ch, gone, true)
	return _conds_after(ch, gone, my_turn != "")

# An Undo of an end. What's on again by now (cast or drunk since) stays the new one; a potion that does something else
# (drink) isn't that one. The lethargy a Haste's
# end brought goes with it.
static func undo_end(ch: Dictionary, back: Array) -> void:
	back = back.filter(func(r): return not all_on(ch).any(func(x): return str(x.get("key", "")) == str(r.get("key", "")) or (str(x.get("kind", "")) == str(r.get("kind", "")) and str(r.get("kind", "")) != "switch" and str(x.get("fam", x.get("name", ""))) == str(r.get("fam", r.get("name", ""))) and str(x.get("from", "")) == str(r.get("from", "")) and (str(r.get("kind", "")) != "potion" or _does_same(x, r)))))
	for r in back.filter(func(x): return str(x.get("kind", "")) == "switch"):  # its time not used, no wait
		_time(ch, str(r.get("id", "")), -int(U.num(r.get("spent"))))
		r.erase("spent")
		_put(ch, all_on(ch).filter(func(x): return str(x.get("key", "")) != "wait:" + str(r.get("id", ""))))
	var tired := records(ch).filter(func(x): return x.get("tired", false) and back.any(func(r): return str(x.name) == "Lethargy (%s ended)" % str(r.get("name", ""))))
	_put(ch, all_on(ch).filter(func(x): return not (x in tired)) + back)
	_conds_after(ch, tired, false)
	for r in back.filter(func(x): return not x.get("under", false)):
		if int(r.get("cut", 0)) > 0:
			ch.state["damage"] = int(U.num(ch.state.get("damage", 0))) + int(r.cut)
		r.erase("cut")
		_cond_on(ch, entry_of(ch, r))

# A rest: a long one (8 hours) ends everything but what lasts longer (24 hours of water breathing: the second one
# ends that, an Oathbow's seven days the eighth); a short one (an hour) what lasts an hour or less, and the switches
# (a flame put out, boots stopped) but those that stay (a Rod of Lordly Might's axe, until its button is pressed).
static func rest(ch: Dictionary, long: bool) -> void:
	var gone := all_on(ch).filter(func(r):
		var h := float(r.get("hours", 0))
		if str(r.get("kind", "")) == "switch":
			if not entry_of(ch, r).get("stays", false):
				return true
			if h <= 0.0:
				return false
		return h <= (8.0 if long else 1.0) or (long and h <= 24.0 * _nights(r)))
	# A Light spell is over, as others of an hour, unless the DM's clock ends it; a Continual Flame never (core/shine.gd).
	var timed: bool = Clock.used(ch)
	if not timed:
		load("res://core/shine.gd").forget(ch, "light")  # (one the DM put out before it)
	gone = gone.filter(func(r): return not (str(r.get("kind", "")) in ["light", "glow", "wait"] and (str(r.get("k", "")) != "light" or timed)) and not (str(r.get("kind", "")) == "coat" and int(r.get("rounds", 0)) == 0))  # an injury poison stays on its weapon till it's delivered, a torch burns by the clock (core/gear_use.gd)
	if long:
		for r in all_on(ch):
			r["nights"] = _nights(r) + 1
	_put(ch, all_on(ch).filter(func(r): return not (r in gone)))
	_conds_after(ch, gone, false)  # an hour of rest: its lethargy long over
	_time_rest(ch, long)

# The long rests it has been on for (slept: an older app's, one or more).
static func _nights(r: Dictionary) -> int:
	return int(U.num(r.get("nights", 1 if r.get("slept", false) else 0)))

# You attacked, cast a spell or dealt damage: Invisibility that ends on it ends. Names ended. Whoever concentrates on it
# (you, a friend) stops, when nobody else has it: core/table_net.gd _broke_watch. Not on Mislead: its double stays.
static var broke_from := []  # [[ch, their device ("": ch's own), the spell, what]…], not told yet
static func broken_by(ch: Dictionary, what: String) -> Array:
	var gone := all_on(ch).filter(func(r): return what in (entry_of(ch, r).get("breaks", []) as Array))
	if gone.is_empty():
		return []
	_put(ch, all_on(ch).filter(func(r): return not (r in gone)))
	_conds_after(ch, gone)
	for r in gone:
		if str(r.get("conc", "")) != "" and str(r.conc) != "Mislead":
			broke_from.append([ch, str(r.get("from", "")), str(r.conc), what])
	return gone.map(func(r): return str(r.name))

# ---------- what they do while on ----------

# A potion that gives a spell's effect ("same"), with that spell on them too: the same effect twice doesn't add up (both
# years), so its numbers count once, the spell's, and the potion's again when the spell is over.
static func _by_spell(ch: Dictionary, r: Dictionary) -> bool:
	var s := str(entry_of(ch, r).get("same", "")) if str(r.get("kind", "")) == "potion" else ""
	return s != "" and records(ch).any(func(x): return str(x.get("kind", "")) == "spell" and s in [str(x.get("name", "")), str(x.get("choose", ""))])

# Their modifiers, as items' (core/engine.gd active_modifiers): speeds, senses, AC, resistances,
# Strength set by a giant's potion. worn false: the spells, potions and steed on you only, not the
# items switched on (a Wild Shape beast's numbers: whether it wears them is the DM's call, SRD 5.1
# and 5.2; Duet's SRD gaps, 2026-12-20, #11).
static func mods(ch: Dictionary, worn := true) -> Array:
	var out := []
	var usable := {}
	if records(ch).any(func(r): return str(r.get("kind", "")) == "switch"):
		for w in switches(ch):
			usable[str(w.id)] = true
	var slow := Lasting.less(U.ag(U.dg(ch, "state"), "conditions"))  # the Slow spell, off AC and DEX saves
	if slow > 0:
		for s in ["armor-class", "dexterity-saving-throws"]:
			out.append(ItemRules._mod(["bonus", s, -slow], "Slow", false))
	for r in records(ch):
		if str(r.get("kind", "")) == "switch" and not (worn and usable.has(str(r.get("id", "")))):
			continue  # its item put away, unattuned or gone (or not asked for)
		if _by_spell(ch, r):
			continue
		var e := entry_of(ch, r)
		var rows: Array = (e.get("mods", []) as Array).duplicate()
		if str(r.get("pick", "")) != "":
			rows.append(["resistance", str(r.pick).to_lower(), null])
		if int(r.get("score", 0)) > 0:
			rows.append(["set", "strength-score", int(r.score)])
		for row in rows:
			if row.size() > 2 and str(row[2]) == "carpet":
				var rug: Array = U.ag(ch, "items").filter(func(x): return str(x.get("id", "")) == str(r.get("id", "")))
				row = [row[0], row[1], int(str(rug[0].get("flies", "60"))) if rug.size() else 60]
			if row.size() > 2 and str(row[1]) == "hit-points" and int(r.get("hp", 0)) > 0:
				row = [row[0], row[1], int(r.hp)]  # Aid: 5, and 5 more a slot level above 2nd
			out.append(ItemRules._mod(row, str(r.name), false))
	return out

# Advantage or disadvantage they give on a d20 roll: [the item's name…] (core/play.gd d20_effects).
static func adv_for(ch: Dictionary, kind: String, ab: String, which := "adv") -> Array:
	var out := []
	for r in records(ch):
		for a in entry_of(ch, r).get(which, []):
			# (a death save has no ability: "death" is only that one, Beacon of Hope's)
			if a[0] == kind and (a[1] == "" or a[1] == ab or (a[1] == "death" and ab == "")) and not (str(r.name) in out):
				out.append(str(r.name))
	return out

# A spell's effect is on this character (Shillelagh, Produce Flame's flame).
static func has_spell(ch: Dictionary, name: String) -> bool:
	return records(ch).any(func(r): return str(r.get("kind", "")) == "spell" and str(r.get("name", "")) == name)

static func _with(ch: Dictionary, field: String) -> String:
	for r in records(ch):
		if entry_of(ch, r).get(field, false):
			return str(r.name)
	return ""

static func bless(ch: Dictionary) -> String:
	return _with(ch, "bless")

# 2024's Guidance or Resistance on this character, for a check with its skill ("Stealth check") or damage of its
# type: the record, {} when none is.
static func chosen(ch: Dictionary, name: String, what: String) -> Dictionary:
	for r in records(ch):
		if str(r.get("name", "")) == name and entry_of(ch, r).has("of") and str(r.get("choose", "")) != "" and what.to_lower().begins_with(str(r.choose).to_lower()):
			return r
	return {}

# 2014's Guidance or Resistance was used: "the spell then ends" (another caster's, waiting behind it, counts next). A
# friend's cast: their device is told, for their concentration (core/table_net.gd _conc_watch).
static var used_from := []  # [[their device, the spell]…], not told yet
static func spell_used(ch: Dictionary, name: String) -> void:
	var gone := records(ch).filter(func(r): return str(r.get("kind", "")) == "spell" and str(r.get("name", "")) == name)
	_put(ch, all_on(ch).filter(func(r): return not (r in gone)))
	for r in gone:
		if str(r.get("from", "")) != "":
			used_from.append([str(r.from), name])
	var P = load("res://core/play.gd")
	if gone.any(func(r): return str(r.get("from", "")) == "") and P.concentration(ch) == name:
		P.end_concentration(ch)

# Beacon of Hope: any healing gives the most it can (core/heal_to.gd most).
static func max_heal(ch: Dictionary) -> String:
	return _with(ch, "heal_max")

static func haste(ch: Dictionary) -> String:
	return _with(ch, "haste")

static func opp_dis(ch: Dictionary) -> String:
	return _with(ch, "opp_dis")

# Disadvantage on attacks against you (the DM's card, core/item_rules.gd against_you). type: the attacker's, for a
# spell that says whose (Protection from Evil and Good, Dispel Evil and Good: "celestials, elementals, fey…").
# sensed: the attacker has you in its blindsight or truesight, which Blur does nothing against (its "senses").
static func against(ch: Dictionary, type := "", sensed := false) -> Array:
	return records(ch).filter(func(r):
		if sensed and entry_of(ch, r).get("senses", false) == true:
			return false
		var a = entry_of(ch, r).get("against", false)
		return a.any(func(k): return type.to_lower().contains(k)) if a is Array else a == true).map(func(r): return str(r.name))

# Death Ward on you ("" none), gone as it's used (core/play.gd zero_hp), and back with the DM's Undo of that hit.
static func ward(ch: Dictionary) -> String:
	return _with(ch, "ward")

static func ward_off(ch: Dictionary) -> void:
	var gone := records(ch).filter(func(r): return entry_of(ch, r).get("ward", false))
	_put(ch, all_on(ch).filter(func(r): return not (r in gone)))
	_st(ch)["wardOff"] = gone

static func ward_back(ch: Dictionary) -> void:
	undo_end(ch, U.ag(_st(ch), "wardOff"))
	_st(ch).erase("wardOff")

# Who a turn begun at 0 hit points brings back up (2024's Aura of Life): the records of it on you.
static func lifts(ch: Dictionary) -> Array:
	return records(ch).filter(func(r): return entry_of(ch, r).get("up_at_0", false))

# Sizes up (Enlarge, a Potion of Growth) or down (Reduce, Diminution): 1, 0 or -1; two of a kind count once.
static func grown(ch: Dictionary) -> int:
	var dice := weapon_dice(ch).map(func(x): return str(x.dice))
	return int(dice.any(func(d): return not d.begins_with("-"))) - int(dice.any(func(d): return d.begins_with("-")))

# More damage on weapon hits (Growth's 1d4): [{name, dice}].
static func weapon_dice(ch: Dictionary) -> Array:
	var out := []
	for r in records(ch):
		var d := str(entry_of(ch, r).get("weapon_dice", ""))
		if d != "" and not _by_spell(ch, r):
			out.append({"name": str(r.name), "dice": d})
	return out

# Equipped weapons that aren't magical: what Magic Weapon can go on.
static func plain_weapons(ch: Dictionary) -> Array:
	return U.ag(ch, "items").filter(func(it): return it is Dictionary and it.get("weapon") is Dictionary and U.truthy(it.get("equipped")) and not U.truthy(it.get("magic")) \
		and not U.ag(it, "modifiers").any(func(m): return m is Dictionary and m.get("type") == "bonus" and m.get("subType") == "magic"))

# Magic Weapon on this weapon now: its bonus, 0 without. Another player's says no weapon (they don't know your
# gear), nor does one since unequipped: the first it can go on.
static func weapon_plus(ch: Dictionary, it: Dictionary) -> int:
	var best := 0
	for r in records(ch):
		var by = entry_of(ch, r).get("weapon_plus")
		var w := magic_weapon(ch, r) if by is Dictionary else {}
		if w.is_empty() or not (is_same(w, it) or (str(w.get("id", "")) != "" and str(w.id) == str(it.get("id", "")))):
			continue
		for lv in by:
			if int(r.get("level", 0)) >= int(lv):
				best = maxi(best, int(by[lv]))
	return best

static func magic_weapon(ch: Dictionary, r: Dictionary) -> Dictionary:
	var can := plain_weapons(ch)
	for it in can:
		if str(it.get("id", "")) != "" and str(it.id) == str(r.get("weapon", "")):
			return it
	return can[0] if can.size() else {}

# Whether this character's own casting of it is known to be somewhere: on them, or on a friend.
static func placed(ch: Dictionary, spell: String) -> bool:
	return U.dg(_st(ch), "heldOn").has(spell) or records(ch).any(func(r): return str(r.get("kind", "")) == "spell" and str(r.get("name", "")) == spell)

# Resistance to all damage, of no type too (Warding Bond): what gives it, "" without.
static func resist_all(ch: Dictionary) -> String:
	return _with(ch, "resist_all")

# See Invisibility: an invisible creature is no harder to hit, and its attacks no better.
static func sees_invisible(ch: Dictionary) -> bool:
	return _with(ch, "see_invisible") != ""

# Mirror Image, as an attack hits you: a duplicate is hit instead, or it's you: {gone, said, r}; {} without the
# spell. 2014: a d20, 6 and up with three of them, 8 with two, 11 with one, and the roll has to reach a duplicate's
# AC, 10 + DEX (SRD 5.1); 2024: a d6 for each that's left, a 3 or higher on any (SRD 5.2).
static func image_hit(ch: Dictionary, h: Dictionary) -> Dictionary:
	for r in records(ch):
		if not entry_of(ch, r).get("images", false):
			continue
		var left := clampi(int(r.get("left", 3)), 1, 3)
		var out := {"gone": false, "r": r}
		if str(r.get("year", "")) == "2024":
			var dice := range(left).map(func(_k): return randi_range(1, 6))
			out.gone = dice.max() >= 3
			out["said"] = "%dd6 (%s)" % [left, ", ".join(dice.map(func(d): return str(d)))]
		else:
			var d := randi_range(1, 20)
			var need: int = [11, 8, 6][left - 1]
			out.gone = d >= need
			out["said"] = "d20 %d, %d or higher" % [d, need]
			var ac := 10 + int(load("res://core/engine.gd").compute(ch).abilities.dex.mod)
			if out.gone and h.get("crit", false) != true and int(h.get("roll", 0)) < ac:
				out["said"] = "%s: at a duplicate, and it misses its AC of %d" % [out.said, ac]
				return out.merged({"gone": true, "missed": true}, true)
		if out.gone:
			images_put(ch, r, left - 1)
			out.said += ": a duplicate is hit instead, %s" % ("%d left" % (left - 1) if left > 1 else "the last one")
		else:
			out.said += ": it's you"
		return out
	return {}

# Its duplicates left: none, and the spell is over; back again with the DM's Undo.
static func images_put(ch: Dictionary, r: Dictionary, left: int) -> void:
	r["left"] = left
	_put(ch, all_on(ch).filter(func(x): return str(x.get("key", "")) != str(r.key)) + ([r] if left > 0 else []))

# The devices of those who take the damage you take (Warding Bond).
static func bonds(ch: Dictionary) -> Array:
	return records(ch).filter(func(r): return entry_of(ch, r).get("bond", false) and str(r.get("from", "")) != "")

# A paladin's Sacred Weapon on this weapon now: its record, {} when it isn't.
static func lit(ch: Dictionary, it: Dictionary) -> Dictionary:
	for r in records(ch):
		if str(r.get("kind", "")) == "feature" and str(r.get("name", "")) == "Sacred Weapon" and str(r.get("id", "")) != "" and str(r.id) == str(it.get("id", "")):
			return r
	return {}

# A condition came on: what ends with it (2014's Sacred Weapon with Unconscious; 2024's Divine Sense and an Animated
# Shield with Incapacitated or any that has it: incap). The records ended, for an undo.
static func cond_ends(ch: Dictionary, name: String, incap: bool) -> Array:
	var gone := records(ch).filter(func(r): return str(r.get("kind", "")) in ["feature", "switch"] and str(entry_of(ch, r).get("out", "")) in [name, "Incapacitated" if incap else name])
	if gone.size():
		_put(ch, all_on(ch).filter(func(r): return not (r in gone)))
	return gone

# Is this weapon's own extra damage on now (Flame Tongue ablaze)? True for weapons without a switch.
static func fire_on(ch: Dictionary, it: Dictionary) -> bool:
	var fam := switch_fam(str(it.get("name", "")))
	if fam == "" or not switch_entry(fam, year_of(ch)).get("fire", false):
		return true
	return is_on(ch, str(it.get("id", "")))

# 2014's Enhance Ability, Cat's Grace: "it also doesn't take damage from falling 20 feet or less if it isn't
# incapacitated". ft: how far they fell (0: no fall).
static func soft_fall(ch: Dictionary, ft: int) -> bool:
	return ft > 0 and ft <= 20 and load("res://core/play.gd").cant_act(ch) == "" and records(ch).any(func(r): return entry_of(ch, r).get("soft_fall", false) == true)

# ---------- words ----------

# What it does, with its numbers filled in.
static func text_of(ch: Dictionary, r: Dictionary) -> String:
	if str(r.get("kind", "")) == "feature":
		return load("res://core/oath.gd").text(ch, r)
	var e := entry_of(ch, r)
	var t := str(e.get("text", ""))
	if str(r.get("kind", "")) == "spell":
		if e.has("weapon_plus"):
			var w := magic_weapon(ch, r)
			t = ("Your %s: %+d to its attack and damage rolls, and it counts as magical." % [str(w.get("name", "weapon")), weapon_plus(ch, w)]) if not w.is_empty() \
				else "On a nonmagical weapon you have equipped: none now."
		if e.get("images", false):
			t = t % int(r.get("left", 3))
		elif t.contains("%s"):
			t = t % ((str(r.choose) if str(r.get("choose", "")) != "" else "none") if e.has("of") else (str(r.get("pick", "")).to_lower() if str(r.get("pick", "")) != "" else "one damage type"))
		elif t.contains("%d"):
			t = t % (int(r.get("hp", 5)) if r.has("hp") else int(r.get("mod", 0)))
		return t + ((" (from %s)" % str(r.by)) if str(r.get("by", "")) != "" else "")
	if e.get("pick", false):
		return t % (str(r.get("pick", "")).to_lower() if str(r.get("pick", "")) != "" else "one damage type (the DM's choice)")
	if e.get("score", false):
		return t % int(r.get("score", 21)) + _no_giant(str(r.name))
	if str(e.get("hours_dice", "")) != "" and t.contains("%s"):
		return t % _hours(float(r.get("hours", 1)))
	return t

# What a potion will do, before it's drunk (the Bonus list's line): its type or Strength filled in,
# "1d4 hours" as the rules say.
static func preview(ch: Dictionary, it: Dictionary) -> String:
	var name := str(it.get("name", ""))
	var fam := potion_fam(name)
	var e := potion_entry(fam, year_of(ch))
	var t := str(e.get("text", ""))
	if e.get("pick", false):
		var p := ItemRules.picked(it)
		return t % (p.to_lower() if p != "" else "one damage type (the DM's choice)")
	if e.get("score", false):
		return t % giant_score(name) + _no_giant(name)
	if str(e.get("hours_dice", "")) != "" and t.contains("%s"):
		return t % (str(e.hours_dice) + " hours")
	return t

static func _hours(h: float) -> String:
	if h < 1.0:
		return "%d minutes" % int(round(h * 60.0))
	return "1 hour" if h == 1.0 else "%d hours" % int(h)

# Its time, in short: "7 rounds left" in a fight, "1 hour · since 20:42", "" for a switch with no end.
static func time_line(ch: Dictionary, r: Dictionary, fight_id := "", round := -1) -> String:
	if to_turn_end(ch, r):
		return "until the end of this turn" if my_turn != "" and str(r.get("armed", "")) == my_turn else "until the end of your next turn"
	var n := int(r.get("rounds", 0))
	if n > 0 and str(r.get("fight", "")) != "" and str(r.fight) == fight_id and round >= 0:
		var left := n - (round - int(r.get("round", 0)))
		if left <= 0:
			return "until your turn"
		return "%d round%s left" % [left, "" if left == 1 else "s"]
	if int(U.num(r.get("secs"))) > 0:  # what's left of its time in all, its rounds counted whether or not the DM uses the clock
		return "%s left" % Clock.left_words(int(U.num(r.secs)) - _ran(ch, r))
	var k := "item:" + str(r.get("key", ""))
	var secs := Clock.item_secs(r)
	if secs > 0 and Clock.holds(ch, k):  # the DM's game clock
		return "%s left" % Clock.left_words(Clock.left_of(ch, k, secs))
	if n > 0:
		return "1 minute" if n == 10 else ("until the end of your next turn" if n == 1 else "%d rounds" % n)
	var h := float(r.get("hours", 0))
	if h <= 0.0:
		return ""
	var at := Time.get_datetime_dict_from_unix_time(int(r.get("at", 0)) + int(Time.get_time_zone_from_system().get("bias", 0)) * 60)
	return "%s · since %02d:%02d" % [_hours(h), int(at.hour), int(at.minute)]
