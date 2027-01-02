# Rules engine: derived numbers from our character format ("dndv-character" v1).
# Pure functions, no UI. Port of viewer/index.html <script id="engine">; every number
# carries `parts` ([{label, value}]) so the UI and agents can explain it.
extends RefCounted

const U := preload("res://core/util.gd")
const Edition := preload("res://core/edition.gd")
const Effects := preload("res://core/effects.gd")
const ItemRules := preload("res://core/item_rules.gd")
const Mastery := preload("res://core/mastery.gd")
const BeastHit := preload("res://core/beast_hit.gd")
const ItemPlay := preload("res://core/item_play.gd")
const Ammo := preload("res://core/ammo.gd")
const SrdSpells := preload("res://core/srd_spells.gd")
const ClassPlay := preload("res://core/class_play.gd")
const Steed := preload("res://core/steed.gd")
const Lasting := preload("res://core/lasting.gd")

const ABILS := ["str", "dex", "con", "int", "wis", "cha"]
const FULL := {"str": "strength", "dex": "dexterity", "con": "constitution", "int": "intelligence", "wis": "wisdom", "cha": "charisma"}
const SHORT := {"str": "STR", "dex": "DEX", "con": "CON", "int": "INT", "wis": "WIS", "cha": "CHA"}
const SKILLS := [
	["acrobatics", "dex", "Acrobatics"], ["animal-handling", "wis", "Animal Handling"], ["arcana", "int", "Arcana"],
	["athletics", "str", "Athletics"], ["deception", "cha", "Deception"], ["history", "int", "History"],
	["insight", "wis", "Insight"], ["intimidation", "cha", "Intimidation"], ["investigation", "int", "Investigation"],
	["medicine", "wis", "Medicine"], ["nature", "int", "Nature"], ["perception", "wis", "Perception"],
	["performance", "cha", "Performance"], ["persuasion", "cha", "Persuasion"], ["religion", "int", "Religion"],
	["sleight-of-hand", "dex", "Sleight of Hand"], ["stealth", "dex", "Stealth"], ["survival", "wis", "Survival"]]
const SENSES := ["darkvision", "blindsight", "tremorsense", "truesight"]
const PDF_FROM := "D&D Beyond's PDF"  # core/import_pdf.gd FROM
const WEAPONS := ["club", "dagger", "greatclub", "handaxe", "javelin", "light-hammer", "mace", "quarterstaff", "sickle", "spear",
	"crossbow-light", "light-crossbow", "dart", "shortbow", "sling", "battleaxe", "flail", "glaive", "greataxe", "greatsword",
	"halberd", "lance", "longsword", "maul", "morningstar", "pike", "rapier", "scimitar", "shortsword", "trident", "war-pick",
	"warhammer", "whip", "blowgun", "crossbow-hand", "hand-crossbow", "crossbow-heavy", "heavy-crossbow", "longbow", "net",
	"musket", "pistol"]
const SPEED_SET := {"walk": "walking", "fly": "flying", "swim": "swimming", "climb": "climbing", "burrow": "burrowing"}

# Modifiers that apply now: the character's own plus those of equipped (and attuned, if needed) items.
static func active_modifiers(ch: Dictionary) -> Array:
	var out: Array = U.ag(ch, "modifiers").duplicate()
	# The paladin's own Aura of Protection (D&D Beyond's, a PDF's, the maker's: "from" the feature), off
	# as the allies' is (core/effects.gd aura_off; 2014: "You must be conscious to grant this bonus", 2024:
	# "inactive while you have the Incapacitated condition"). A review, 2026-12-22: it counted while down.
	var own_aura := func(m) -> bool: return m is Dictionary and str(m.get("from", "")) == "Aura of Protection" and str(m.get("subType", "")) == "saving-throws"
	if out.any(own_aura) and Effects.aura_off(ch):
		out = out.filter(func(m): return not own_aura.call(m))
	# "(with a minimum bonus of +1)", both years: at CHA 11 or lower too, as the allies get it (core/effects.gd
	# aura_of; the review, 2026-12-23: a CHA 8 paladin's own saves went down by 1).
	out = out.map(func(m): return m.merged({"least": 1}) if own_aura.call(m) else m)
	# In a beast's shape your gear counts as merged into it (docs/srd-rulings.md): "Equipment that merges with the form has
	# no effect until you leave the form". What sets a score or your hit point maximum stays: those are your own numbers,
	# and the beast's STR, DEX and CON are over them anyway.
	var merged := ItemRules.merged(ch)
	for it in U.ag(ch, "items"):
		var on: bool = U.truthy(it.get("equipped")) and (U.truthy(it.get("attuned")) or not U.truthy(it.get("requiresAttunement")))
		# "While the sword is on your person": a Luck Blade's +1 to saves, carried too.
		on = on or (U.truthy(it.get("attuned")) and str(it.get("name", "")).begins_with("Luck Blade"))
		if not on and not U.truthy(it.get("cursed")):
			continue
		for m in ItemRules.mods_of(it, Edition.of(ch)):  # the app's own items: what they do (core/item_rules.gd)
			if m.get("subType") == "magic":
				continue  # a weapon's own +X: attacks only
			if merged and on and not (str(m.get("subType", "")).ends_with("-score") or str(m.get("subType", "")).begins_with("hit-points")):
				if m.get("type") == "vulnerability" and U.truthy(it.get("cursed")):
					out.append(m.merged({"from": it.get("name")}, true))
				continue
			if not on:  # an Armor of Vulnerability taken off, or its attunement ended: its curse alone stays
				if m.get("type") == "vulnerability":
					out.append(m.merged({"from": it.get("name")}, true))
				continue
			if U.truthy(m.get("requiresAttunement")) and not U.truthy(it.get("attuned")):
				continue
			if m.get("classes") is Array and not (m.classes as Array).any(func(k): return Effects.class_level(ch, str(k)) > 0):
				continue  # only for these classes (2014's talismans: a cleric or paladin)
			if m.get("not_dwarf", false) and RegEx.create_from_string("(?i)dwarf|duergar").search(str(U.dg(ch, "identity").get("species", ""))) != null:
				continue  # a Belt of Dwarvenkind's second half: "if you aren't a dwarf"
			var c: Dictionary = m.duplicate()
			c["from"] = it.get("name")
			out.append(c)
	out.append_array(ItemPlay.mods(ch, not merged))  # items switched on and potions drunk, while they last (core/item_play.gd)
	# 2014's Land's Stride (a Land druid's, a ranger's): "advantage on saving throws against plants that are magically
	# created or manipulated to impede movement". A reminder on the save card. (Its other half, rough ground: core/footing.gd eased.)
	if not Edition.is_2024(ch) and Effects.has_feature(ch, "Land's Stride"):
		out.append({"type": "advantage", "subType": "saving-throws", "restriction": "against magic plants that hold you (Entangle)", "from": "Land's Stride", "item": true})
	# Holy Nimbus, while it's on: a reminder, as an item's "against spells" is.
	if Effects.is_on(ch, "Holy Nimbus"):
		out.append({"type": "advantage", "subType": "saving-throws", "restriction": "a Fiend or an Undead forces" if Edition.is_2024(ch) else "against spells cast by fiends or undead", "from": "Holy Nimbus", "item": true})
	# A paladin's Aura of Protection while you're in it, as the table last saw (core/table_net.gd
	# _aura_check): their bonus on every save.
	var au = U.dg(ch, "state").get("aura")
	if au is Dictionary and int(U.num(au.get("n"))) > 0:
		out.append({"type": "bonus", "subType": "saving-throws", "value": int(U.num(au.n)), "from": "Aura of Protection, %s" % str(au.get("by", "a paladin"))})
	return out

# What a beast's shape keeps of your own AC and speed (Wild Shape). 2014: "You retain the benefit of any features from your
# class, race, or other source and can use them if the new form is physically capable of doing so"; 2024: "you retain … class
# features". By the feature's name, as _speed_on.
const SHAPE_KEEPS := ["Unarmored Defense", "Draconic Resilience", "Unarmored Movement", "Fast Movement", "Roving"]

class Ctx:
	var mods: Array
	var pb: int
	var abilities := {}

	func find(type: String, sub = null) -> Array:
		return mods.filter(func(m): return m.get("type") == type and (sub == null or m.get("subType") == sub))

	func has(type: String, sub = null) -> bool:
		return find(type, sub).size() > 0

	func am(a) -> int:
		return abilities[a].mod if abilities.has(a) else 0

	func mval(m: Dictionary) -> float:
		# prof: the proficiency bonus, whatever it is by now (2024's Alert, core/maker.gd).
		var v: float = U.num(m.get("value")) + (am(m.get("ability")) if m.get("ability") != null else 0) + (pb if U.truthy(m.get("prof")) else 0)
		return maxf(v, U.num(m.least)) if m.has("least") else v  # "(minimum of +1)": 2024's Thaumaturge

	func src(m: Dictionary) -> String:
		return str(m.get("from") if m.get("from") != null else m.get("source"))

	func bonus_parts(subs: Array) -> Array:
		var parts := []
		for sub in subs:
			for m in find("bonus", sub):
				parts.append({"label": src(m) + " (" + U.title(sub) + ")", "value": mval(m)})
		return parts

# What this character adds to every saving throw, whatever its ability: [{label, value}]. A Cloak or Ring of
# Protection, a Stone of Good Luck, a paladin's Aura of Protection. For the death save, which has no ability
# of its own (core/play.gd death_plus).
static func all_saves(ch: Dictionary) -> Array:
	var x := Ctx.new()
	x.mods = active_modifiers(ch)
	var level := 0
	for c in U.ag(ch, "classes"):
		level += int(U.num(c.get("level")))
	x.pb = U.prof_bonus(level)
	x.abilities = _scores(ch, x)
	var out := []
	for m in x.find("bonus", "saving-throws"):
		if int(x.mval(m)) != 0:
			out.append({"label": x.src(m), "value": int(x.mval(m))})
	# Diamond Soul, 2024's Disciplined Survivor (Monk 14): "proficiency in all saving throws".
	if Effects.class_level(ch, "Monk") >= 14:
		out.append({"label": "Disciplined Survivor" if Edition.is_2024(ch) else "Diamond Soul", "value": x.pb})
	return out

# 2024's Primal Knowledge (Barbarian 3): while raging, a check with one of these can be a Strength check (SRD
# 5.2; Duet's night list, 2026-12-24), and a Rage gives those advantage. Taken when it's the better of the two.
const PRIMAL := ["acrobatics", "intimidation", "perception", "stealth", "survival"]

static func primal_rage(ch: Dictionary) -> bool:
	return Edition.is_2024(ch) and Effects.class_level(ch, "Barbarian") >= 3 and Effects.is_on(ch, "Rage")

# A language as it's written: "thieves-cant" is Thieves' Cant.
static func tongue(slug: String) -> String:
	return "Thieves' Cant" if slug.replace("'", "") == "thieves-cant" else U.title(slug)

# The Exhaustion level on the sheet's Status (core/play.gd exhaustion, read here without it).
static func exhaustion_of(ch: Dictionary) -> int:
	for c in U.ag(U.dg(ch, "state"), "conditions"):
		if c is Dictionary and str(c.get("name")) == "Exhaustion":
			return int(U.num(c.get("level")))
	return 0

# Whether a feature's extra speed counts in what you're wearing (Duet's night list, 2026-12-22: it
# always did). By the feature's name, so a character made or imported before this has it right too.
# A Monk's Unarmored Movement: no armor and no shield. A Barbarian's Fast Movement (both years) and a
# 2024 Ranger's Roving: no heavy armor.
static func _speed_on(ch: Dictionary, m: Dictionary, armor, shield) -> bool:
	var from := str(m.get("from", ""))
	if from.begins_with("Unarmored Movement"):
		return armor == null and shield == null
	if from == "Fast Movement" or (from == "Roving" and Edition.own(ch) == "2024"):
		return armor == null or str(armor.armor.get("type")) != "heavy"
	return true

# What _exhausted takes off, in words.
static func slow_why(ch: Dictionary) -> String:
	var out := []
	var exh := exhaustion_of(ch)
	if exh > 0 and (exh >= 2 or Edition.is_2024(ch)):
		out.append("Exhaustion %d" % exh)
	var free: bool = ItemPlay.free_of(ch) != ""  # Freedom of Movement: magic can't slow them
	if U.dg(ch, "state").get("spirited", false) == true and not free:
		out.append("Spirit Guardians")
	for c in Lasting.of(U.ag(U.dg(ch, "state"), "conditions")):
		if c == Lasting.HALF or (c in [Lasting.SLOWED, Lasting.CHILLED] and not free):
			out.append(str(c))
	return " and ".join(out)

# A speed after Exhaustion (Duet's SRD check, 2026-12-17): 2014 level 2, speed halved (level 5's 0 is
# core/play.gd speed_zero); 2024, 5 ft. less a level (SRD 5.1 and 5.2). Your own and a beast's.
static func _exhausted(ch: Dictionary, v: float) -> float:
	var exh := exhaustion_of(ch)
	var y24 := Edition.is_2024(ch)
	var slow := Lasting.of(U.ag(U.dg(ch, "state"), "conditions"))
	var spirited: bool = U.dg(ch, "state").get("spirited", false) == true  # in a foe's Spirit Guardians (core/table_net.gd _spirited_tick)
	# Freedom of Movement and its kin, both years: magic can't slow this one (the Slow spell, Spirit Guardians, a Ray of Frost).
	var free: bool = (spirited or Lasting.SLOWED in slow or Lasting.CHILLED in slow) and ItemPlay.free_of(ch) != ""
	if v > 0 and ((exh >= 2 and not y24) or (spirited and not free) or Lasting.HALF in slow or (Lasting.SLOWED in slow and not free)):
		v = floorf(v / 10.0) * 5.0  # half (once, whatever halves it: the Slow spell too), in whole 5 ft. squares
	if v > 0 and Lasting.CHILLED in slow and not free:
		v = maxf(0.0, v - 10.0)
	if v > 0 and exh > 0 and y24:
		v = maxf(0.0, v - 5.0 * exh)
	return v

# The rules year of the Wild Shape you're in: the one it was taken under (core/play.gd shape_rules:
# the DM may change the table's mid-shape), else the sheet's own now.
static func _shape_year(ch: Dictionary, shp: Dictionary) -> String:
	var y := str(shp.get("rules", ""))
	return y if y in Edition.EDITIONS else Edition.of(ch)

# "30 feet for each warlock level" (2024's Eldritch Spear): the levels of the class a bonus counts by, or 1.
static func _levels_of(ch: Dictionary, m: Dictionary) -> int:
	if not m.has("per"):
		return 1
	for c in U.ag(ch, "classes"):
		if str(c.get("name", "")) == str(m.per):
			return int(U.num(c.get("level")))
	return 0

static func total(parts: Array) -> float:
	var s := 0.0
	for p in parts:
		if p.value is int or p.value is float:
			s += p.value
	return s

## A stat block's "Perception +3, Stealth +4" (or "DEX +5, CON +7") as {"perception": 3, "stealth": 4}
## ({"dex": 5, "con": 7}): skills by id, saves by ability.
static func stat_bonuses(s: String) -> Dictionary:
	var out := {}
	for one in s.split(",", false):
		var m := RegEx.create_from_string("^\\s*([A-Za-z' ]+?)\\s*([+-]\\d+)\\s*$").search(one)
		if m != null:
			out[m.get_string(1).to_lower().replace(" ", "-")] = int(m.get_string(2))
	return out

# A skill or save in Wild Shape (2014) that the beast's stat block lists: proficient now if you
# weren't, and the beast's bonus where it's higher than yours (the difference as its own part, so
# the breakdown shows why).
static func _beast_bonus(s: Dictionary, theirs: int, beast_name: String, pb: int) -> void:
	var had = s.get("prof")  # a save's: true/false; a skill's: 0, 0.5 (half), 1, 2 (expertise)
	if not ((had is bool and had) or ((had is float or had is int) and float(had) >= 1.0)):
		s["parts"] = (s.parts as Array).filter(func(p): return not str(p.get("label", "")).begins_with("Half proficiency"))
		s.parts.append({"label": "Proficiency (%s)" % beast_name, "value": pb})
		s["prof"] = true if had is bool else 1.0
	var mine := int(total(s.parts))
	if theirs > mine:
		s.parts.append({"label": "%s's own %+d is higher" % [beast_name, theirs], "value": theirs - mine})
	s["total"] = int(total(s.parts))

# An ability check with no skill (the sheet's STR card, a scroll's spellcasting check, the agent's
# "Dexterity"): {total, parts}, computed's "checks" by ability. 2014's Jack of All Trades adds half the
# proficiency bonus to "any ability check you make that doesn't already include your proficiency bonus"
# (SRD 5.1); 2024's only to a check "that uses a skill proficiency you lack" (SRD 5.2), so not here. And
# what adds to every check, as a skill has it (a Stone of Good Luck's +1). A review, 2026-12-22: only
# the modifier was rolled.
static func _ability_check(x: Ctx, a: String, y24: bool, athlete := false) -> Dictionary:
	var parts: Array = [{"label": SHORT[a] + " modifier", "value": x.am(a)}]
	var half := _half_prof(x, a, not y24 and (x.has("half-proficiency", "ability-checks") or x.has("half-proficiency", FULL[a] + "-ability-checks")), athlete)
	if not half.is_empty():
		parts.append(half)
	parts += x.bonus_parts(["ability-checks", FULL[a] + "-ability-checks"])
	return {"total": int(total(parts)), "parts": parts}

# Half proficiency on a check that doesn't use the proficiency bonus, the part it adds or {}: jack, Jack of
# All Trades' (rounded down); athlete, a 2014 Champion's Remarkable Athlete (7th level: "you can add half
# your proficiency bonus (round up) to any Strength, Dexterity, or Constitution check you make that doesn't
# already use your proficiency bonus", SRD 5.1). The two don't stack: the higher, Remarkable Athlete's on
# STR, DEX and CON. The audit, 2026-12-22: Remarkable Athlete was only words on the sheet.
static func _half_prof(x: Ctx, ab: String, jack: bool, athlete: bool) -> Dictionary:
	if athlete and ab in ["str", "dex", "con"]:
		return {"label": "Half proficiency (Remarkable Athlete)", "value": ceili(x.pb / 2.0)}
	if jack:
		return {"label": "Half proficiency", "value": floori(x.pb / 2.0)}
	return {}

# A 2014 Champion's Remarkable Athlete (above): by the feature's name, or a modifier for it (as D&D
# Beyond may write it). 2024's is advantage on Initiative and Athletics (compute).
static func athlete_2014(ch: Dictionary, x: Ctx) -> bool:
	if Edition.is_2024(ch):
		return false
	return Effects.has_feature(ch, "Remarkable Athlete") or x.has("half-proficiency-round-up")

# The ability scores, with x's modifiers on them: {str: {score, mod, parts}, …}.
static func _scores(ch: Dictionary, x: Ctx) -> Dictionary:
	var abilities := {}
	for a in ABILS:
		var b: Dictionary = U.dg(ch, "abilities").get(a, {"base": 10})
		var score := U.num(b.get("base"))
		var parts: Array = [{"label": "Base score", "value": score, "plain": true}]
		if U.truthy(b.get("bonus")):
			score += U.num(b.bonus)
			parts.append({"label": "Misc bonus", "value": U.signed(b.bonus)})
		for m in x.find("bonus", FULL[a] + "-score"):
			var add := U.num(m.get("value"))
			if m.get("max") != null:  # "increases by 2, to a maximum of 20" (Ioun stones, Belt of Dwarvenkind)
				add = clampf(U.num(m.max) - score, 0.0, add)
			if add == 0.0:
				continue
			score += add
			var up_cap := int(U.num(m.get("capUp")))
			parts.append({"label": x.src(m) + (" (maximum +%d)" % up_cap if up_cap > 0 else ""), "value": U.signed(add)})
		for m in x.find("set", FULL[a] + "-score"):
			if U.num(m.get("value")) > score:
				score = U.num(m.get("value"))
				parts.append({"label": "Set by " + x.src(m), "value": "= " + U.ns(m.get("value"))})
		if b.get("override") != null:
			score = U.num(b.override)
			parts.append({"label": "Override", "value": "= " + U.ns(b.override)})
		abilities[a] = {"score": int(score), "mod": U.mod_of(score), "max": score_cap(ch, a), "parts": parts}
	return abilities

# The most a character's own ability score goes to: 20 (or 2014's 24 with Primal Champion on STR and CON),
# plus 2 for each 2014 manual or tome read for that score ("as does your maximum for that score", SRD 5.1),
# up to 30 (SRD 5.1 page 76). 2024's books raise the score "to a maximum of 30" without raising the 20 limit
# of Ability Score Improvement.
static func score_cap(ch: Dictionary, a: String) -> int:
	var k := a.substr(0, 3).to_lower()
	if not FULL.has(k) or Edition.is_2024(ch):
		return 20
	var sub: String = FULL[k] + "-score"
	var mods := U.ag(ch, "modifiers")
	var cap := 24 if k in ["str", "con"] and (Effects.has_feature(ch, "Primal Champion") or mods.any(func(m): return m is Dictionary and str(m.get("from", "")) == "Primal Champion" and str(m.get("subType", "")) == sub)) else 20
	for m in mods:
		if m is Dictionary and str(m.get("subType", "")) == sub:
			cap += int(U.num(m.get("capUp")))
	return mini(30, cap)

# The character's own scores, {str: 14, …}: base, species or background, feats and level-ups, without what's
# worn, drunk or cast on them, nor a Wild Shape beast's. For multiclassing's 13s (core/multiclass.gd).
static func own_scores(ch: Dictionary) -> Dictionary:
	var x := Ctx.new()
	x.mods = U.ag(ch, "modifiers")
	var ab := _scores(ch, x)
	var out := {}
	for a in ABILS:
		out[a] = int(ab[a].score)
	return out

# What gives disadvantage on every ability check, for the passive scores: Poisoned, and 2014's Exhaustion
# (level 1 and up). Frightened doesn't: only while its source is in sight.
static func _check_trouble(ch: Dictionary) -> String:
	if not Edition.is_2024(ch) and exhaustion_of(ch) >= 1:
		return "Exhaustion %d" % exhaustion_of(ch)
	var ill: bool = U.ag(U.dg(ch, "state"), "conditions").any(func(c): return c is Dictionary and str(c.get("name")) == "Poisoned")
	return "Poisoned" if ill and load("res://core/play.gd").immune_to(ch, "Poisoned") == "" else ""

# A passive score's 5 more with advantage on the check, 5 less with disadvantage, neither with both (SRD
# 5.1 page 78, "Passive Checks"; SRD 5.2 page 186, "Passive Perception"). An advantage that's only for some
# checks (Eyes of the Eagle: "relying on sight") is said, not counted: the DM knows if it's by sight.
static func _passive_edge(ch: Dictionary, x: Ctx, id: String, trouble: String) -> Array:
	var some := func(m) -> bool: return str(U.orv(m.get("restriction"), "")) != ""
	var adv := x.find("advantage", id)
	var dis: Array = x.find("disadvantage", id).filter(func(m): return not some.call(m)).map(func(m): return x.src(m))
	if trouble != "":
		dis.append(trouble)
	var ab := "int" if id == "investigation" else "wis"  # what's on you now: Enhance Ability, Foresight
	dis.append_array(ItemPlay.adv_for(ch, "check", ab, "dis"))
	var out := []
	for m in adv.filter(some):
		out.append({"label": "%s: 5 more %s" % [x.src(m), str(m.restriction)], "value": 0})
	var all: Array = adv.filter(func(m): return not some.call(m)).map(func(m): return x.src(m)) + ItemPlay.adv_for(ch, "check", ab)
	# (A PDF read before this had the same 5 as its own correction, core/import_pdf.gd.)
	if x.find("bonus", "passive-" + id).any(func(m): return int(U.num(m.get("value"))) == 5 and str(m.get("from", "")) == PDF_FROM):
		all = []
	if all.size() and dis.is_empty():
		out.append({"label": "Advantage (%s)" % all[0], "value": 5})
	elif dis.size() and all.is_empty():
		out.append({"label": "Disadvantage (%s)" % dis[0], "value": -5})
	return out

# "Range (20/60)" for a weapon that's shot or thrown; the app aims by it (ui/target_pick.gd attack_reach).
# One saved without its range (typed in, from a PDF): its kind's own in the free rules, else 20/60, the
# rule for throwing something not made for it (SRD 5.1 and 5.2, improvised weapons).
static func range_note(w: Dictionary, year := "2014") -> String:
	var r := int(U.num(w.get("range")))
	var far := int(U.num(w.get("longRange")))
	if r <= 0:
		var b = load("res://core/srd_items.gd").find(str(w.get("baseType", "")), year).get("weapon")
		r = int(U.num(b.get("range"))) if b is Dictionary else 0
		far = int(U.num(b.get("longRange"))) if r > 0 else 60
		r = r if r > 0 else 20
	return "Range (%d/%d)" % [r, far] if far > r else "Range (%d)" % r

static func compute(ch: Dictionary) -> Dictionary:
	var x := Ctx.new()
	x.mods = active_modifiers(ch)
	var level := 0
	for c in U.ag(ch, "classes"):
		level += int(U.num(c.get("level")))
	var pb := U.prof_bonus(level)
	for m in x.find("bonus", "proficiency-bonus"):  # Ioun Stone (Mastery)
		pb += int(U.num(m.get("value")))
	x.pb = pb

	var abilities := _scores(ch, x)
	# Wild Shape (core/play.gd take_shape): the beast's STR, DEX and CON replace yours, both editions,
	# so its saves, skills and attacks use them; your INT, WIS and CHA stay (the review, 2026-12-09).
	# Your hit point maximum keeps your own CON (own_con).
	var own_con: int = abilities.con.mod
	var shp0 = (ch.state as Dictionary).get("shape") if ch.get("state") is Dictionary else null
	var beast := {}  # the beast's stat block while in its shape
	if shp0 is Dictionary and str(shp0.get("key", "")) != "":
		# The beast of the shape's own year, as its AC and attacks below: with no year, the table's
		# (2014 at home), and a 2024 druid there got the 2014 wolf's STR 12, not 14 (Duet's SRD gaps,
		# 2026-12-20, #25).
		var bm0: Dictionary = load("res://core/monsters.gd").stats(str(shp0.key), _shape_year(ch, shp0))
		if not bm0.is_empty():
			beast = bm0
		if bm0.get("abilities") is Array and (bm0.abilities as Array).size() >= 3:
			for k in 3:
				var sc := int(U.num(bm0.abilities[k]))
				abilities[ABILS[k]] = {"score": sc, "mod": U.mod_of(sc), "parts": [{"label": str(bm0.get("name", "")) + " (Wild Shape)", "value": "= %d" % sc}]}
	x.abilities = abilities

	# Saving throws
	var saves := {}
	for a in ABILS:
		var prof := x.has("proficiency", FULL[a] + "-saving-throws")
		var parts: Array = [{"label": SHORT[a] + " modifier", "value": x.am(a)}]
		if prof:
			parts.append({"label": "Proficiency", "value": pb})
		parts += x.bonus_parts(["saving-throws", FULL[a] + "-saving-throws"])
		saves[a] = {"total": int(total(parts)), "prof": prof, "parts": parts}

	# Skills
	var skills := []
	var armor_now = null  # the armour worn (not a shield), for Stealth
	for i in U.ag(ch, "items"):
		if U.truthy(i.get("equipped")) and i.get("armor") is Dictionary and i.armor.get("type") != "shield" and armor_now == null and beast.is_empty():  # (merged into a beast's shape)
			armor_now = i
	var untrained_now := ItemRules.untrained(ch, x.mods, true)  # (2024: not a shield's)
	var athlete := athlete_2014(ch, x)
	# 2024's Remarkable Athlete (Champion 3): "Advantage on Initiative rolls and Strength (Athletics) checks"
	# (SRD 5.2). The maker writes it as modifiers; a sheet with only the feature's name gets it too.
	var athlete24 := Edition.is_2024(ch) and Effects.has_feature(ch, "Remarkable Athlete")
	var primal := primal_rage(ch)
	for s in SKILLS:
		var id: String = s[0]
		var ab: String = s[1]
		var calm := x.am(ab)
		if primal and id in PRIMAL and x.am("str") + 3 >= calm:  # Strength's check has a Rage's advantage: about +3
			ab = "str"
		var prof := 0.0
		if x.has("proficiency", id):
			prof = 1
		# (Ours only on a skill still trained: "choose two of your skill proficiencies". core/maker.gd keep_expertise moves it.)
		if x.find("expertise", id).any(func(m): return prof == 1 or str(m.get("source", "")) != "Expertise"):
			prof = 2
		var parts: Array = [{"label": SHORT[ab] + (" modifier" if ab == s[1] else " modifier (Primal Knowledge, raging)"), "value": x.am(ab)}]
		if prof > 0:
			parts.append({"label": "Expertise" if prof == 2 else "Proficiency", "value": pb * int(prof)})
		else:
			var half := _half_prof(x, ab, x.has("half-proficiency", id) or x.has("half-proficiency", "ability-checks"), athlete)
			if not half.is_empty():
				prof = 0.5
				parts.append(half)
		parts += x.bonus_parts([id, "ability-checks", FULL[ab] + "-ability-checks"])
		# Who gives advantage or disadvantage on it (rolled with it: ui/sheet.gd _skill_btn): an item, a
		# feature, armour that's loud (Stealth), armour worn untrained (STR and DEX checks).
		var adv_from: Array = x.find("advantage", id).map(func(m): return x.src(m))
		var climb: int = x.find("advantage", id).filter(func(m): return str(m.get("restriction", "")) == "to climb").size()
		var dis_from: Array = x.find("disadvantage", id).map(func(m): return x.src(m))
		if id == "athletics" and athlete24 and not ("Remarkable Athlete" in adv_from):
			adv_from.append("Remarkable Athlete")
		if id == "stealth" and armor_now != null and U.truthy(armor_now.armor.get("stealthDisadvantage")) and not ItemRules.is_mithral(armor_now):
			dis_from.append(str(armor_now.name))
		if ab in ["str", "dex"] and untrained_now != "":
			dis_from.append(untrained_now + " (not trained)")
		skills.append({"id": id, "name": s[2], "ability": ab, "prof": prof, "total": int(total(parts)), "parts": parts,
			"advantage": adv_from.size() > 0, "disadvantage": dis_from.size() > 0, "advFrom": adv_from, "disFrom": dis_from})
		if climb > 0 and climb == adv_from.size():
			skills[-1]["climb"] = true  # a Potion of Climbing's alone: not for a grapple or a shove (core/grapple.gd)
		if ab != s[1]:
			skills[-1]["calm"] = int(total(parts)) - x.am(ab) + calm  # its passive score: no check is made
	# Wild Shape, both years: you also gain the beast's skill and save proficiencies, and where its stat
	# block's bonus is higher than yours, you use its bonus (SRD 5.1; SRD 5.2: "in addition to gaining
	# the proficiencies of the creature. If a skill or saving throw modifier in the Beast's stat block is
	# higher than yours, use the one in the stat block"). A review, 2026-12-22: 2024 got none of them.
	if not beast.is_empty():
		var bn := str(beast.get("name", "The beast"))
		var bsk := stat_bonuses(str(beast.get("skills", "")))
		for s in skills:
			if bsk.has(s.id):
				_beast_bonus(s, int(bsk[s.id]), bn, pb)
		var bsv := stat_bonuses(str(beast.get("saves", "")))
		for a in ABILS:
			if bsv.has(a):
				_beast_bonus(saves[a], int(bsv[a]), bn, pb)
	var checks := {}
	for a in ABILS:
		checks[a] = _ability_check(x, a, Edition.is_2024(ch), athlete)
	var skill_by := {}
	for s in skills:
		skill_by[s.id] = s
	var passives := []
	var dis_all := _check_trouble(ch)
	var back := int(U.num(U.dg(ch, "state").get("backMinus")))
	for id in ["perception", "investigation", "insight"]:
		var parts: Array = [{"label": "Base", "value": 10, "plain": true}, {"label": skill_by[id].name, "value": skill_by[id].get("calm", skill_by[id].total) if beast.is_empty() else skill_by[id].total}]
		parts += x.bonus_parts(["passive-" + id])
		parts += _passive_edge(ch, x, id, dis_all)
		# Back from the dead (Raise Dead, Resurrection): −4 on ability checks, and 2014's passive score is "10 +
		# all modifiers that normally apply to the check" (SRD 5.1 page 77; Duet's night list, 2026-12-24).
		if back > 0 and not Edition.is_2024(ch):
			parts.append({"label": "Back from the dead", "value": -back})
		passives.append({"id": id, "name": "Passive " + skill_by[id].name, "total": int(total(parts)), "parts": parts})

	# Initiative
	var init_parts: Array = [{"label": "DEX modifier", "value": x.am("dex")}]
	# 2014's Jack of All Trades: half the proficiency bonus on any ability check without it, and
	# initiative is a DEX check (SRD 5.1). 2024's counts only on a skill's check (SRD 5.2), so not here.
	# (Duet's SRD check, 2026-12-17.)
	# 2014's Remarkable Athlete too (a DEX check), rounded up, and not with Jack's (_half_prof).
	var init_half := _half_prof(x, "dex", not Edition.is_2024(ch) and (x.has("half-proficiency", "initiative") or x.has("half-proficiency", "ability-checks")
			or x.has("half-proficiency", "dexterity-ability-checks")), athlete)
	if not init_half.is_empty():
		init_parts.append(init_half)
	init_parts += x.bonus_parts(["initiative"])
	for m in x.find("bonus", "ability-checks"):  # initiative is a DEX check (both years): the Luckstone's +1
		if m.get("item"):
			init_parts.append({"label": x.src(m), "value": x.mval(m)})
	var init_adv: Array = x.find("advantage", "initiative").map(func(m): return x.src(m))
	if athlete24 and not ("Remarkable Athlete" in init_adv):
		init_adv.append("Remarkable Athlete")
	var initiative := {"total": int(total(init_parts)), "parts": init_parts, "advantage": init_adv.size() > 0, "advFrom": init_adv}

	# Hit points. TODO(tracking): current HP, temp HP and death saves become editable here.
	var hp := U.dg(ch, "hp")
	var st := U.dg(ch, "state")
	var hp_parts: Array = [{"label": "Rolled/fixed HP", "value": U.num(hp.get("base")), "plain": true}]
	if U.truthy(hp.get("bonus")):
		hp_parts.append({"label": "Bonus HP", "value": U.num(hp.bonus)})
	hp_parts.append({"label": "CON modifier x %d levels" % level, "value": own_con * level})
	for m in x.find("bonus", "hit-points-per-level"):
		# Draconic Resilience: 1 for each SORCERER level (both years: "whenever you gain a level in this
		# class"), not each of a sorcerer / fighter's. A dwarf's toughness: every level.
		var of := level
		if x.src(m).begins_with("Draconic Resilience"):
			of = 0
			for c in U.ag(ch, "classes"):
				if str(c.get("name", "")) == "Sorcerer":
					of += int(U.num(c.get("level")))
		hp_parts.append({"label": x.src(m) + " x %d" % of, "value": x.mval(m) * of})
	for m in x.find("bonus", "hit-points"):  # Aid: 5 more (a spell on you, core/item_play.gd)
		hp_parts.append({"label": x.src(m), "value": x.mval(m)})
	var hp_max := U.num(hp.override) if hp.get("override") != null else total(hp_parts)
	if hp.get("override") != null:
		hp_parts.append({"label": "Override", "value": "= " + U.ns(hp.override)})
		for m in x.find("bonus", "hit-points"):  # Aid over an override too
			hp_max += x.mval(m)
	# 2014 Exhaustion 4 and up: "Hit point maximum halved" (SRD 5.1; 2024's has no such level). A review,
	# 2026-12-22: the maximum stayed whole.
	if not Edition.is_2024(ch) and exhaustion_of(ch) >= 4 and hp_max > 0:
		var cut := hp_max - floorf(hp_max / 2.0)
		hp_parts.append({"label": "Exhaustion %d: halved" % exhaustion_of(ch), "value": -cut})
		hp_max -= cut
	# Lowered by a wight, a vampire (core/play.gd hp_cut): a line for each. Never under 1 here: at 0 they're dead.
	var lows := {}
	for r in U.ag(st, "hpCuts"):
		if r is Dictionary and U.num(r.get("n")) > 0:
			lows[str(r.get("by", ""))] = U.num(lows.get(str(r.get("by", "")))) + U.num(r.n)
	for by in lows:
		var low := minf(lows[by], hp_max - 1)
		if low > 0:
			hp_parts.append({"label": "Lowered" + (" by " + by if by != "" else ""), "value": -low})
			hp_max -= low
	var hit_points := {"max": int(hp_max), "current": int(maxf(0, hp_max - U.num(st.get("damage")))), "temp": int(U.num(st.get("tempHp"))), "parts": hp_parts,
		"con": own_con}  # the CON a level's hit points go by: not a Wild Shape beast's

	# Armor class
	var items := U.ag(ch, "items")
	var equipped := items.filter(func(i): return U.truthy(i.get("equipped")))
	var armor = null
	var shield = null
	for i in equipped:
		if i.get("armor") is Dictionary:
			if i.armor.get("type") == "shield":
				if shield == null:
					shield = i
			elif armor == null:
				armor = i
	var ac_parts := []
	var dex := x.am("dex")
	if armor != null:
		ac_parts.append({"label": "%s (%s)" % [armor.name, armor.armor.type], "value": U.num(armor.armor.ac), "plain": true})
		if armor.armor.type == "light":
			ac_parts.append({"label": "DEX modifier", "value": dex})
		elif armor.armor.type == "medium":
			ac_parts.append({"label": "DEX modifier (max 2)", "value": mini(dex, 2)})
		ac_parts += x.bonus_parts(["armored-armor-class"])
	else:
		var best := {"label": "Unarmored 10 + DEX", "value": 10 + dex}
		for m in x.find("set", "unarmored-armor-class"):
			# A Monk's Unarmored Defense (10 + DEX + WIS, the only one by Wisdom) is "while wearing no
			# armor and not wielding a Shield" (both years); a Barbarian's (CON), Mage Armor's and the
			# Robe's allow one (Duet's night list, 2026-12-18: the monk's counted with a shield).
			if shield != null and (U.truthy(m.get("noShield")) or str(m.get("ability")) == "wis"):
				continue
			var v: float = 10 + dex + (x.am(m.ability) if m.get("ability") != null else 0) + U.num(m.get("value"))
			if v > best.value:
				best = {"label": x.src(m) + " (unarmored)", "value": v}
		ac_parts.append({"label": best.label, "value": best.value, "plain": true})
		for m in x.find("bonus", "unarmored-armor-class"):
			if shield != null and U.truthy(m.get("noShield")):
				continue  # Bracers of Defense: "wearing no armor and using no shield"
			ac_parts.append({"label": x.src(m) + " (Unarmored Armor Class)", "value": x.mval(m)})
	# Armour or a shield worn without its training (core/item_rules.gd): 2024's shield gives no AC.
	var untrained := ItemRules.untrained(ch, x.mods)
	if shield != null:
		# The shield's own training, not the first item worn untrained: chain mail before it in the gear
		# hid it (a helper's look at Duet's SRD gaps, 2026-12-20).
		if ItemRules.untrained(ch, x.mods, false, "shield") == str(shield.name) and Edition.is_2024(ch):
			ac_parts.append({"label": "%s (no AC: not trained with shields)" % shield.name, "value": 0})
		else:
			ac_parts.append({"label": shield.name, "value": U.num(shield.armor.ac)})
	ac_parts += x.bonus_parts(["armor-class"])
	# An AC it can't be below (Barkskin: 16 in 2014, 17 in 2024): the difference, as a part.
	for m in x.find("set", "minimum-armor-class"):
		var now := int(total(ac_parts))
		if int(x.mval(m)) > now:
			ac_parts.append({"label": "%s: at least %d" % [x.src(m), int(x.mval(m))], "value": int(x.mval(m)) - now})
	var armor_class := {"total": int(total(ac_parts)), "parts": ac_parts}
	var ov := U.dg(ch, "overrides")
	if ov.get("ac") != null:
		armor_class = {"total": int(U.num(ov.ac)), "parts": ac_parts + [{"label": "Override", "value": "= " + U.ns(ov.ac)}]}

	# Speed and senses
	var strength: int = abilities.str.score
	var weight := carrying(ch, strength)
	var sp := U.dg(ch, "speeds")
	var speeds := []
	var speed_parts := {}  # what each comes from, for a tap on it (game night, 2027-01-01: a speed of 20, and nothing said why)
	var walk := 0.0
	var gained := 0.0  # what makes them faster for a time
	var no_slow := false
	# A 2014 dwarf's "speed is not reduced by wearing heavy armor" (SRD 5.1; Duet's night list,
	# 2026-12-22), wherever the character came from. Only that: what it carries still slows it. Not 2024's.
	var sturdy := Edition.own(ch) == "2014" and str(U.dg(ch, "identity").get("species", "")).to_lower().contains("dwarf")
	for m in x.mods:
		if U.truthy(m.get("noSlow")):
			no_slow = true  # Boots of Striding and Springing
	for k in ["walk", "fly", "swim", "climb", "burrow"]:
		var v := U.num(sp.get(k))
		var from := [[str(U.orv(U.dg(ch, "identity").get("species"), "Base")) if k == "walk" else "Base", v]]  # [why, feet]
		if k == "walk":
			for m in x.find("bonus", "speed") + x.find("bonus", "speed-walking"):
				if _speed_on(ch, m, armor, shield):
					v += x.mval(m)
					from.append([x.src(m), x.mval(m)])
			if Effects.is_on(ch, "Large Form"):  # a 2024 goliath's: "your Speed increases by 10 feet"
				v += 10.0
				gained += 10.0
				from.append(["Large Form", 10.0])
			for m in ItemPlay.mods(ch):  # Longstrider (counted above)
				if str(m.get("type", "")) == "bonus" and str(m.get("subType", "")) in ["speed", "speed-walking"]:
					gained += x.mval(m)
		var as_walk := false
		for m in x.find("set", "innate-speed-" + SPEED_SET[k]):
			as_walk = as_walk or str(m.get("value")) == "walk"
			var at_least := walk if str(m.get("value")) == "walk" else U.num(m.get("value"))  # "walk": your walking speed
			if at_least > v:
				from.append([x.src(m), at_least - v])
				v = at_least
		if k == "walk":
			# Heavy armour without the Strength it asks: 10 ft slower (both years); not in mithral.
			# The variant encumbrance rule: "ignore the Strength column of the Armor table" (SRD 5.1).
			if str(weight.rule) != "variant" and armor != null and U.num(armor.armor.get("strength")) > float(abilities.str.score) and not ItemRules.is_mithral(armor) and not no_slow and not sturdy:
				from.append(["%s asks %d Strength: you have %d" % [str(armor.name), int(U.num(armor.armor.strength)), strength], maxf(0.0, v - 10.0) - v])
				v = maxf(0.0, v - 10.0)
			if x.has("multiply", "speed-walking"):  # Boots of Speed, Haste: doubled (once, however many)
				gained += v
				from.append([x.src(x.find("multiply", "speed-walking")[0]) + ": doubled", v])
				v *= 2.0
			walk = v
		elif k == "fly" and Effects.is_on(ch, "Draconic Flight"):  # a 2024 dragonborn's: "a Fly Speed equal to your Speed"
			from.append(["Draconic Flight: as your Speed", maxf(v, walk) - v])
			v = maxf(v, walk)
			as_walk = true
		elif k == "fly" and Effects.is_on(ch, "Dragon Wings"):  # a sorcerer 14's: 2014 "equal to your current speed", 2024 60 ft
			from.append(["Dragon Wings", maxf(v, 60.0 if Edition.is_2024(ch) else walk) - v])
			v = maxf(v, 60.0 if Edition.is_2024(ch) else walk)
		# "If an effect increases or decreases your Speed for a time, any special speed you have increases or decreases
		# by an equal amount for the same duration" (SRD 5.2, Speed). One that is your walking speed has it already.
		if k != "walk" and v > 0 and gained > 0 and Edition.is_2024(ch) and not as_walk:
			v += gained
			from.append(["As your walking speed, for now", gained])
		from.append([slow_why(ch), _exhausted(ch, v) - v])
		v = _exhausted(ch, v)
		# What you carry (Duet's night list, 2026-12-20: shown on the Gear tab, never applied). The
		# variant rule (2014's, or D&D Beyond's setting): encumbered −10 ft, heavily −20 ft. Over your
		# capacity (both years: pushing or dragging more than it): 5 ft at most.
		var light := v
		if v > 0 and not (no_slow and k == "walk"):  # Boots of Striding and Springing: "isn't reduced if you are encumbered"
			match str(weight.status):
				"encumbered": v = maxf(0.0, v - 10.0)
				"heavy": v = maxf(0.0, v - 20.0)
				"over": v = minf(v, 5.0)
		from.append([{"encumbered": "Encumbered, by the variant weight rule", "heavy": "Heavily encumbered, by the variant weight rule", "over": "More than you can carry"}.get(str(weight.status), ""), v - light])
		if v != 0:
			speeds.append({"type": k, "value": int(v)})
		speed_parts[k] = from.filter(func(p): return int(p[1]) != 0).map(func(p): return {"label": str(p[0]), "value": int(p[1])})
	var senses := []
	for s in SENSES:
		var v := 0.0
		var adds := []
		for m in x.find("set-base", s) + x.find("sense", s):
			if U.truthy(m.get("add")):
				adds.append(U.num(m.get("value")))
			else:
				v = maxf(v, U.num(m.get("value")))
		if s == "truesight" and Effects.has_feature(ch, "Boon of Truesight"):
			v = maxf(v, 60.0)  # 2024's epic boon (SRD 5.2, page 88)
		for a in adds:  # Goggles of Night: darkvision 60 ft, or 60 ft more if you have it
			v = v + a if v > 0 else a
		if v != 0:
			senses.append({"name": U.title(s), "value": int(v)})

	# Defenses
	var defenses := {"resistances": _list(x, "resistance"), "immunities": _list(x, "immunity"), "vulnerabilities": _list(x, "vulnerability"), "advantages": []}
	for r in Effects.resists(ch):  # Rage and the like, while on (core/effects.gd)
		if not (r in defenses.resistances):
			defenses.resistances.append(r)
	var fire_shield: String = SrdSpells.shield_resist(ch)  # while it's on
	if fire_shield != "" and not (fire_shield in defenses.resistances):
		defenses.resistances.append(fire_shield)
	for m in x.find("advantage"):
		if U.truthy(m.get("restriction")):
			defenses.advantages.append("Advantage on " + U.title(m.subType) + " " + str(m.restriction) + ((" (%s)" % x.src(m)) if m.get("item") else ""))
	# Damage cut by a roll (2024's Ring of Warmth: cold damage 2d8 less): [{type, dice, from}].
	defenses["reduce"] = x.find("reduce").map(func(m): return {"type": U.title(m.subType), "dice": str(m.get("dice", "")), "from": x.src(m)})
	if untrained != "":
		defenses["untrained"] = untrained

	# Proficiencies and languages
	var skill_ids := SKILLS.map(func(s): return s[0])
	var prof := {"armor": [], "weapons": [], "tools": [], "languages": []}
	for m in x.find("proficiency"):
		var s = m.get("subType")
		if not U.truthy(s) or s in skill_ids or s.ends_with("-saving-throws") or s.begins_with("choose"):
			continue
		var bucket := "tools"
		if s.ends_with("armor") or s == "shields":
			bucket = "armor"
		elif s.ends_with("weapons") or s in WEAPONS:
			bucket = "weapons"
		var name: String = tool_name(s) if bucket == "tools" else U.title(s)
		if not (name in prof[bucket]):
			prof[bucket].append(name)
	for m in x.find("language"):
		if not (tongue(str(m.subType)) in prof.languages):
			prof.languages.append(tongue(str(m.subType)))
	# The tools whose proficiency counts twice (2014's rogue: "…and your proficiency with thieves' tools").
	var tool_expert: Array = x.find("expertise").map(func(m): return str(U.orv(m.get("subType"), ""))).filter(func(s): return s != "" and not s in skill_ids).map(tool_name).filter(func(n): return n in prof.tools)

	# Spellcasting (per ability)
	# Innate Sorcery on (2024; core/effects.gd): a Sorcerer's spells have +1 to their DC and advantage on
	# their attack rolls (advFrom, ui/sheet.gd _hit_roll).
	var innate := Effects.is_on(ch, "Innate Sorcery")
	var casting := []
	for c in U.ag(ch, "classes"):
		if c.get("spellcasting") is Dictionary:
			var ab: String = c.spellcasting.ability
			var mine: bool = innate and str(c.name) == "Sorcerer"
			casting.append({"className": c.name, "ability": ab, "dc": _spell_dc(x, ab) + int(mine), "attack": _spell_atk(x, ab)})
			if mine:
				casting[-1]["advFrom"] = ["Innate Sorcery"]
	var default_ability: String = casting[0].ability if casting.size() > 0 else "cha"

	var spells := []
	for s in U.ag(ch, "spells"):
		var ab: String = U.orv(s.get("ability"), default_ability)
		var dmg = null
		if s.get("damage") is Dictionary:
			var dice = s.damage.get("dice")
			if s.damage.get("scaling") == "character-level":
				for step in U.ag(s.damage, "steps"):
					if level >= U.num(step.level):
						dice = step.dice
			var bonus := 0.0
			var own_bonus: Array = x.find(U.slug(s.name), "bonus-damage")
			for m in own_bonus:
				bonus += x.mval(m)
			# (A PDF's cantrip comes with its whole "+4" as such a bonus, core/import_pdf.gd: WIS is in it.)
			if own_bonus.is_empty() and ClassPlay.potent(ch, s):
				bonus += int(abilities.wis.mod)
			# A bonus to a spell's damage of one type (Radiant Soul: radiant or fire, +CHA), written by
			# the wizard's fill-in (core/fill_in.gd) as bonus / spell-damage-<type>.
			# "one target" (Radiant Soul's rule): left off an area spell, whose one roll hits them all.
			var dty := str(s.damage.get("type", "")).to_lower()
			var area: bool = s.get("range") is Dictionary and s.range.get("aoeType") != null
			if dty != "":
				for m in x.find("bonus", "spell-damage-" + dty):
					if not (area and str(m.get("restriction", "")) == "one target"):
						bonus += x.mval(m)
			# On one damage roll of the spell only (Elemental Affinity, Empowered Evocation): kept apart, so a spell
			# with more rolls (Scorching Ray's rays, a later turn's) adds it once (ui/sheet.gd _dice_at).
			var once: Dictionary = ClassPlay.spell_more(ch, s, dty, abilities)
			dmg = {"dice": dice, "bonus": int(bonus), "type": s.damage.get("type"),
				"text": str(dice) + (U.signed(bonus + int(once.get("n", 0))) if bonus + int(once.get("n", 0)) != 0 else "") + " " + U.title(s.damage.get("type"))}
			if not once.is_empty():
				dmg["once"] = int(once.n)
				dmg["onceWhy"] = str(once.why)
		var range_bonus := 0.0
		for m in x.find(U.slug(s.name), "bonus-range"):
			range_bonus += U.num(m.get("value")) * _levels_of(ch, m)
		range_bonus += ClassPlay.far(ch, s)  # a 2024 druid's Improved Elemental Fury
		var rng = null
		if s.get("range") is Dictionary:
			rng = s.range.duplicate()
			if str(s.get("name", "")) == "Spare the Dying" and U.num(rng.get("feet")) == 15:
				rng.feet = ClassPlay.spare_ft(int(level))
			if U.truthy(rng.get("feet")):
				rng.feet = U.num(rng.feet) + range_bonus
		var out: Dictionary = s.duplicate()
		if str(s.get("srd", "")) != "mine" and SrdSpells.SAVES.has(str(s.get("name", ""))):
			out["save"] = SrdSpells.SAVES[str(s.name)]  # not another of its saves (Earthquake's CON)
		if str(s.get("name", "")) in SrdSpells.NO_ATTACK:
			out["attack"] = null
		elif str(s.get("attack", "")) == "ranged" and SrdSpells.called(str(s.get("name", ""))) in SrdSpells.MELEE_FAR:
			out["attack"] = "melee"
		out["computed"] = {"ability": ab, "dc": _spell_dc(x, ab), "toHit": _spell_atk(x, ab) if U.truthy(out.get("attack")) else null,
			"damage": dmg, "range": rng, "rangeText": range_text(rng), "rangeOnly": range_text(rng, false), "areaText": area_text(rng)}
		if innate and Effects.sorcerer_spell(ch, s):
			out.computed.dc += 1
			out.computed["advFrom"] = ["Innate Sorcery"]
		var isp = s.get("item")
		if isp is Dictionary:  # cast from an item (core/item_spells.gd): its own save DC and attack bonus
			if isp.get("dc") != null:
				out.computed.dc = int(isp.dc)
			if isp.get("atk") != null and out.computed.toHit != null:
				out.computed.toHit = int(isp.atk)
		if SrdSpells.DCS.has(str(s.get("name", ""))):
			out.computed.dc = int(SrdSpells.DCS[str(s.name)])
		spells.append(out)

	# Attacks: equipped weapons, unarmed strike, attack cantrips
	var attacks := []
	# Dueling, SRD 5.1: "a melee weapon in one hand and no other weapons". The app can't see hands:
	# two melee weapons or more that one hand can hold equipped (a stack counts each, as the off-hand
	# attack does in core/bonus.gd; a Two-Handed one is a weapon to switch to, not a second in hand) and
	# no shield filling the other hand: no +2 (Duet's SRD gaps, 2026-12-20, #18: two scimitars kept it
	# on both lines). 2024's Dueling isn't in SRD 5.2: those sheets as before.
	var melee_held := 0
	# In a hand: not an Animated Shield while it hovers ("leaving your hands free").
	var shield_held: bool = shield != null and not ItemPlay.is_on(ch, str(shield.get("id", "")))
	for it in equipped:
		var wd: Dictionary = ItemRules.weapon_of(it) if it.get("weapon") is Dictionary else {}
		if not wd.is_empty() and wd.get("attack") != "ranged" and not ("Two-Handed" in U.ag(wd, "properties")):
			melee_held += maxi(1, int(U.num(it.get("quantity"))))
	var duel_two: bool = Effects.has_feature(ch, "Dueling") and not Edition.is_2024(ch) and not shield_held and melee_held >= 2
	var dueling: bool = Effects.has_feature(ch, "Dueling") and not duel_two
	# A monk's Martial Arts (both years), with nothing on that turns it off (arts_block): DEX for unarmed
	# strikes and monk weapons when it's better, and the class's die in place of a smaller one.
	var monk_die := martial_arts_die(ch)
	var arts_no := arts_block(ch) if monk_die > 0 else {}
	var arts := monk_die if arts_no.is_empty() else 0
	var mast_kinds: Array = Mastery.kinds(ch)
	var pact_it: Dictionary = ClassPlay.pact_item(ch, equipped)
	var by_spell := _spell_weapons(ch, equipped, spells, level)
	for it in equipped:
		if not (it.get("weapon") is Dictionary):
			continue
		var w: Dictionary = ItemRules.weapon_of(it)  # the Sun Blade's radiant and Finesse, the Dwarven Thrower's Thrown
		if ItemPlay.switch_fam(str(it.get("name", ""))) == "Javelin of Lightning" and ItemPlay.is_on(ch, str(it.get("id", ""))) and Edition.is_2024(ch):
			w = w.merged({"damageType": "Lightning"}, true)
		var form := ItemPlay.form(ch, str(it.get("id", "")))  # a Rod of Lordly Might's button
		if form != "":
			w = load("res://core/srd_items.gd").find(form, Edition.of(ch)).weapon
			it = it.merged({"weapon": w}, true)
		var props: Array = U.ag(w, "properties")
		var ab := "dex" if w.get("attack") == "ranged" else "str"
		var monk: bool = arts > 0 and monk_weapon(w, Edition.is_2024(ch), ch)
		if ("Finesse" in props or monk) and x.am("dex") > x.am("str"):
			ab = "dex"
		elif "Finesse" in props and x.am("str") > x.am("dex"):
			ab = "str"  # a Dart, ranged and Finesse: your choice too
		var pact: bool = not pact_it.is_empty() and is_same(it, pact_it)
		if pact and Edition.is_2024(ch) and x.am("cha") > x.am(ab):
			ab = "cha"
		var sw: Array = by_spell.filter(func(b): return is_same(b.it, it))  # Shillelagh, 2024's True Strike
		for b in sw:
			if b.must or x.am(b.ab) > x.am(ab):
				ab = b.ab
		var magic := 0.0
		# A weapon that needs attunement: its +N only once attuned (the item sweep, 2026-12-17: a worn
		# Defender kept its +3 unattuned).
		# 2014's Hammer of Thunderbolts has its +1 all the same: only its Giant's Bane "Requires Attunement".
		var unattuned: bool = U.truthy(it.get("requiresAttunement")) and not U.truthy(it.get("attuned")) \
			and (Edition.is_2024(ch) or not str(it.get("name", "")).begins_with("Hammer of Thunderbolts"))
		for m in U.ag(it, "modifiers"):
			if m.get("type") == "bonus" and m.get("subType") == "magic" and not unattuned and not form.ends_with("sword"):  # (the rod's fiery blade has no +3)
				magic += U.num(m.get("value"))
		var is_prof := _weapon_proficient(x, it) or pact
		var parts: Array = [{"label": SHORT[ab] + " modifier", "value": x.am(ab)}]
		if is_prof:
			parts.append({"label": "Proficiency", "value": pb})
		if magic != 0:
			parts.append({"label": "Magic", "value": magic})
		var oil := ItemPlay.oiled(ch, str(it.get("id", "-")))
		if oil:
			parts.append({"label": "Oil of Sharpness", "value": 3})
			magic += 3  # to the damage
		parts += x.bonus_parts(["weapon-attacks", "ranged-weapon-attacks" if w.get("attack") == "ranged" else "melee-weapon-attacks"])
		var lit: Dictionary = ItemPlay.lit(ch, it)  # a paladin's Sacred Weapon: CHA on its attack rolls, at least +1
		if not lit.is_empty():
			parts.append({"label": "Sacred Weapon", "value": maxf(1.0, x.am("cha"))})
		var mw: int = ItemPlay.weapon_plus(ch, it)  # the spell Magic Weapon
		if mw > 0:
			parts.append({"label": "Magic Weapon", "value": mw})
		var shot: Dictionary = Ammo.picked(ch, Ammo.shoots(str(it.name))) if "Ammunition" in props else {}  # a +1 arrow, a slaying one
		if int(shot.get("plus", 0)) > 0:
			parts.append({"label": "+%d %s" % [int(shot.plus), Ammo.shoots(str(it.name)).trim_suffix("s")], "value": int(shot.plus)})
		var dmg_bonus: float = x.am(ab) + magic + mw + int(shot.get("plus", 0))
		for m in x.find("bonus", "weapon-damage"):  # Bracers of Archery: +2 with longbows and shortbows
			if str(U.orv(w.get("baseType"), "")).to_lower() in (m.get("weapons", []) as Array).map(func(n): return str(n).to_lower()):
				dmg_bonus += x.mval(m)
		# Raging. 2014's is "a melee weapon attack using Strength" (SRD 5.1), so a Thrown weapon thrown
		# (a ranged attack) gets none: its thrown line below. 2024's is "an attack using Strength", thrown too.
		var rage: int = Effects.melee_bonus(ch) if ab == "str" and (w.get("attack") != "ranged" or Edition.is_2024(ch)) else 0
		dmg_bonus += rage
		var rage_off: int = 0 if Edition.is_2024(ch) else rage
		# Fighting styles (both years; Duet's night list, 2026-12-19: neither counted). Dueling: +2 damage
		# with a melee weapon held in one hand (not a Two-Handed one); the app can't see the other hand,
		# so it counts on the weapon's own line and not on the off-hand attack below (two weapons).
		# Great Weapon Fighting: a Two-Handed melee weapon's damage dice (2014: a 1 or 2 rerolled once;
		# 2024: a 1 or 2 counts as a 3), in ui/sheet.gd _damage_roll. A Versatile weapon's line is its
		# one-handed damage, so it gets Dueling, not Great Weapon Fighting.
		var melee: bool = w.get("attack") != "ranged"
		# A Versatile melee weapon (Duet's night list, 2026-12-20: its line was always one hand, Dueling's
		# +2 and no Great Weapon Fighting, even in two hands): one hand or two, by hands (option B of
		# mockups/shots/app/versatile-options.jpg). A shield on: one hand. Else the player's pick
		# (state.hands, by the item's id: the sheet's tag), else two hands, unless Dueling (one hand
		# hits harder with it). Two hands: the Versatile die, Great Weapon Fighting, no Dueling.
		var hands := 0  # 0 not Versatile, 1, 2
		var hands_lock := ""
		if melee and U.truthy(w.get("versatile")) and not ("Two-Handed" in props):
			var pick := int(U.num(U.dg(U.dg(ch, "state"), "hands").get(str(it.get("id", "")))))
			if shield_held:
				hands = 1
				hands_lock = "shield"
			elif pick in [1, 2]:
				hands = pick
			else:
				hands = 1 if Effects.has_feature(ch, "Dueling") else 2
		var two: bool = "Two-Handed" in props or hands == 2
		var duel := 2 if melee and not two and dueling else 0
		dmg_bonus += duel
		var gwf: bool = melee and two and Effects.has_feature(ch, "Great Weapon Fighting")
		var notes: Array = [U.title(w.get("category"))] + (props.filter(func(n): return n != "Versatile") if hands else props)
		if duel:
			notes.append("Dueling +2 (one weapon in hand)")
		elif melee and not two and duel_two:
			notes.append("No Dueling: another weapon equipped")
		if gwf:
			notes.append("Great Weapon Fighting (%s)" % ("1s and 2s count as 3" if Edition.is_2024(ch) else "1s and 2s rolled again"))
		if (U.truthy(w.get("range")) and w.get("attack") == "ranged") or "Thrown" in props:
			notes.append(range_note(w, "2024" if Edition.is_2024(ch) else "2014"))
		if hands == 2:
			notes.append("Versatile: two hands (%s; %s in one)" % [w.versatile, str(U.orv(w.get("damage"), ""))])
		elif hands == 1:
			notes.append("Versatile: one hand (%s in two%s)" % [w.versatile, ", not with a shield" if hands_lock != "" else ""])
		elif U.truthy(w.get("versatile")):
			notes.append("Versatile (%s)" % w.versatile)
		var ms: Dictionary = Mastery.of_weapon(ch, it, is_prof, mast_kinds)  # 2024: the weapon's mastery
		if ms.get("on", false):
			notes.append("Mastery: " + str(ms.p))
		var die := str(w.versatile) if hands == 2 else str(U.orv(w.get("damage"), ""))
		for b in sw:
			die = b.die if b.die != "" else die
			notes.append(b.name)
		if monk and die.begins_with("1d") and die.substr(2).to_int() < arts:
			die = "1d%d" % arts
			notes.append("Martial Arts d%d" % arts)
		var atk := {"name": it.name, "kind": "weapon", "toHit": int(total(parts)), "parts": parts, "proficient": is_prof,
			"damage": (die + (U.signed(dmg_bonus) if dmg_bonus != 0 else "") + " " + str(U.orv(w.get("damageType"), ""))) if die != "" else "—",  # (a Net deals none)
			"notes": ", ".join(notes), "qty": maxi(1, int(U.num(it.get("quantity")))), "item": str(it.get("id", ""))}  # two daggers in one entry are two weapons
		if not shot.is_empty():
			atk["ammo"] = shot
		if str(U.orv(w.get("baseType"), it.name)).to_lower() == "net":
			atk["net"] = true  # what its hit does (core/gear_use.gd on_hit)
		if atk.has("net") and not Edition.is_2024(ch):
			atk["whole"] = true  # "only one attack regardless of the number of attacks you can normally make" (ui/sheet.gd rail_attack)
		if hands:
			# The sheet's tag (ui/sheet.gd _hands_tag): which, and whether it can change.
			atk["hands"] = hands
			atk["handsItem"] = str(it.get("id", ""))
			if hands_lock != "":
				atk["handsLock"] = hands_lock
		# "Requires two hands when you attack with it" (both years; a Lance only on foot): with a shield in one of them
		# it's said, on its line and on the roll. The shield is the player's to put away.
		var lance: bool = str(U.orv(w.get("baseType"), it.name)).to_lower() == "lance"
		if shield_held and ("Two-Handed" in props or lance) and not (lance and Steed.riding(ch)):
			atk["handsNo"] = str(shield.name)
			atk["notes"] += ", needs both hands, and your %s is in one%s" % [shield.name, " (not when you're mounted)" if lance else ""]
		if lance and not Edition.is_2024(ch):
			atk["lance"] = true  # 2014: disadvantage within 5 ft (ui/sheet.gd _target_fx)
		if "Thrown" in props and (hands == 2 or rage_off != 0):
			# Thrown (ui/sheet.gd throw_line, past its reach): a Versatile one held in two hands is in one,
			# its own die, Dueling as one hand has it; and 2014's Rage is off (a review, 2026-12-22: a
			# raging barbarian's thrown handaxe had it).
			var one: float = dmg_bonus - rage_off + (2 if dueling and hands == 2 else 0)
			var tdie := str(U.orv(w.get("damage"), "")) if hands == 2 else die
			atk["thrownDamage"] = tdie + (U.signed(one) if one != 0 else "") + " " + str(U.orv(w.get("damageType"), ""))
		if not ms.is_empty():
			atk["mastTag"] = ms  # the sheet's tag, one they haven't picked too (ui/sheet.gd _mast_tag)
			if ms.on:
				var am := int(x.am(ab))
				atk["mastery"] = str(ms.p)
				atk["mastMod"] = am
				atk["mastDc"] = 8 + am + int(pb)
				if str(ms.p) == "Cleave" and melee:  # the second creature's: without the modifier, unless it's negative
					var cb: float = dmg_bonus - maxi(0, am)
					atk["cleave"] = die + (U.signed(cb) if cb != 0 else "") + " " + str(U.orv(w.get("damageType"), ""))
		if pact:
			atk["pact"] = true  # a warlock's (Lifedrinker: ui/sheet.gd _rider_roll)
			atk.notes += (", " if str(atk.notes) != "" else "") + "Pact weapon"
		atk["ab"] = ab  # the ability it attacks with (Reckless Attack: Strength; ui/sheet.gd _hit_roll)
		# What it's made of, for 2014's "from nonmagical weapons" (core/play.gd weapon_stuff). "": the app can't
		# tell (a club that Shillelagh may be on): the DM's call. 2014's Sacred Weapon makes one magical while it's on.
		var made := str(it.name).to_lower()
		if sw.size():
			atk["either"] = sw.map(func(b): return b.type).filter(func(ty): return ty != "")  # its damage's type, your choice (ui/sheet.gd _sacred_hit)
		if U.truthy(it.get("magic")) or magic != 0 or mw > 0 or pact or not shot.is_empty() or sw.any(func(b): return b.name == "Shillelagh") or (not lit.is_empty() and not Edition.is_2024(ch)):
			atk["stuff"] = "magic"
		elif made.contains("silver"):
			atk["stuff"] = "silvered"
		elif made.contains("adamantine"):
			atk["stuff"] = "adamantine"
		else:
			var may: bool = str(U.orv(w.get("baseType"), it.name)).to_lower() in ["club", "quarterstaff"] and spells.any(func(sp): return str(sp.get("name", "")) == "Shillelagh")
			atk["stuff"] = "" if may else "plain"
		if not lit.is_empty():
			atk["sacred"] = str(lit.key)  # its tag on the sheet, and 2024's question of the damage (ui/sheet.gd)
		if monk_die > 0 and monk_weapon(w, Edition.is_2024(ch), ch):
			atk["monk"] = true  # an attack with it opens 2014's bonus strike (core/table_net.gd swung)
		if gwf:
			atk["gwf"] = "2024" if Edition.is_2024(ch) else "2014"
		if w.get("attack") == "ranged":
			atk["ranged"] = true  # a ranged weapon (a thrown one is ranged only when thrown: ui/sheet.gd _target_fx)
		# Heavy: 2014, a Small creature has disadvantage with it; 2024, a melee one without Strength 13,
		# a ranged one without Dexterity 13.
		if "Heavy" in props:
			var hv := ""
			if Edition.is_2024(ch):
				var need := "dex" if w.get("attack") == "ranged" else "str"
				if int(abilities[need].score) < 13:
					hv = "a Heavy weapon, %s under 13" % ("Dexterity" if need == "dex" else "Strength")
			elif load("res://core/grapple.gd").size_now(ch) in [0, 1]:  # (as they are now: Enlarge, Reduce)
				hv = "a Heavy weapon, and you're %s" % ["Tiny", "Small"][load("res://core/grapple.gd").size_now(ch)]
			if hv != "":
				atk["disFrom"] = [hv]
		var rides := ItemRules.riders(it, Edition.of(ch))  # Flame Tongue's fire, Holy Avenger on undead (ui/sheet.gd _rider_roll)
		if rides.size() and ItemPlay.switch_fam(str(it.get("name", ""))) != "" and ItemPlay.fire_on(ch, it):
			for r in rides:
				r.erase("if")  # lit (core/item_play.gd): its fire counts, sent with the damage
		elif not ItemPlay.fire_on(ch, it):
			rides = rides.filter(func(r): return r.has("if"))  # no poison on the blade: nothing to say
		if rides.size() and not form in ["Battleaxe", "Spear"]:
			atk["riders"] = rides
		# A Sun Blade is only a hilt until its blade is out (a bonus action: core/item_play.gd).
		if ItemPlay.switch_fam(str(it.get("name", ""))) == "Sun Blade" and not ItemPlay.is_on(ch, str(it.get("id", ""))):
			atk.notes += ", the blade isn't out (a bonus action)"
			atk["off"] = "The Sun Blade's blade isn't out: bring it out first (a bonus action, in the Bonus list or Status)."
		# A Light weapon: 2024's Light property starts with an attack with any of them (a Hand Crossbow
		# too), 2014's two-weapon fighting with a light melee one (core/table_net.gd light_weapon).
		if "Light" in props:
			atk["light"] = true
		# A light weapon's off-hand attack (two-weapon fighting: a melee one in 2014, any Light one in 2024, a
		# Hand Crossbow too; core/bonus.gd): its damage without the ability modifier, unless that's negative or
		# the Two-Weapon Fighting style adds it.
		if "Light" in props and (melee or Edition.is_2024(ch)):
			var off: float = dmg_bonus - duel - (x.am(ab) if x.am(ab) > 0 and not Effects.has_feature(ch, "Two-Weapon Fighting") else 0)
			# Shillelagh's die, a monk's Martial Arts die ("in place of the normal damage of your … Monk weapons"). Two clubs in
			# one row: Shillelagh is on one, so the other hand's is plain.
			var odie := str(U.orv(w.get("damage"), "")) if hands == 2 or (sw.size() and int(atk.qty) > 1) else die
			atk["offhand"] = odie + (U.signed(off) if off != 0 else "") + " " + str(U.orv(w.get("damageType"), ""))
			if shield_held and not Edition.is_2024(ch):
				atk["offhandNo"] = str(shield.name)  # 2014: "holding in the other hand", said as handsNo is
			if atk.has("thrownDamage"):  # thrown off-hand (ui/turn_ui.gd _offhand_list): without 2014's Rage too
				atk["offhandThrown"] = odie + (U.signed(off - rage_off) if off - rage_off != 0 else "") + " " + str(U.orv(w.get("damageType"), ""))
		attacks.append(atk)
	# A burning torch in hand (core/gear_use.gd light_on): 1 fire damage and no more, both years. 2024: "a Simple Melee
	# weapon"; 2014 doesn't call it a weapon, so no proficiency.
	if ItemPlay.records(ch).any(func(r): return str(r.get("kind", "")) == "light" and str(r.get("k", "")) == "torch"):
		var t_prof: bool = Edition.is_2024(ch) and x.has("proficiency", "simple-weapons")
		var t_parts: Array = [{"label": SHORT["str"] + " modifier", "value": x.am("str")}] + ([{"label": "Proficiency", "value": pb}] if t_prof else []) + x.bonus_parts(["weapon-attacks", "melee-weapon-attacks"])
		attacks.append({"name": "Burning Torch", "kind": "weapon", "stuff": "plain", "toHit": int(total(t_parts)), "parts": t_parts, "proficient": t_prof, "damage": "1 Fire",
			"notes": "Your lit torch" + ("" if t_prof else ", no proficiency"), "qty": 1, "ab": "str"})
	var u_ab := "dex" if arts > 0 and x.am("dex") > x.am("str") else "str"
	var u_parts: Array = [{"label": SHORT[u_ab] + " modifier", "value": x.am(u_ab)}, {"label": "Proficiency", "value": pb}]
	var u_dmg := "%d Bludgeoning" % maxi(0, 1 + x.am("str") + Effects.melee_bonus(ch))  # STR 8: 0, as D&D Beyond shows it
	if arts > 0:
		var ub := x.am(u_ab) + (Effects.melee_bonus(ch) if u_ab == "str" else 0)
		u_dmg = "1d%d%s Bludgeoning" % [arts, U.signed(ub) if ub != 0 else ""]
	for m in x.find("unarmed"):  # Demon Armor's claws: 1d8 slashing, +1 to hit and damage
		u_parts.append({"label": x.src(m), "value": x.mval(m)})
		var ub := x.am("str") + int(x.mval(m)) + Effects.melee_bonus(ch)
		u_dmg = "%s%s %s" % [str(m.get("dice", "1d8")), U.signed(ub) if ub != 0 else "", U.title(m.subType)]
		break
	# Ki-Empowered Strikes (6): "your unarmed strikes count as magical"; Demon Armor's claws are magic weapons.
	var u_emp: bool = U.ag(ch, "features").any(func(f): return str(f.get("name", "")).ends_with("Empowered Strikes"))
	var u_magic: bool = u_emp or not x.find("unarmed").is_empty()
	# 2024's Empowered Strikes: "it can deal your choice of Force damage or its normal damage type". Force unless they
	# tapped it off (state.fist, the tag on its line): hardly anything resists it.
	var u_own := u_dmg.get_slice(" ", 1)
	var u_force: bool = u_emp and Edition.is_2024(ch)
	if u_force and str(U.dg(ch, "state").get("fist", "")) != "own":
		u_dmg = u_dmg.get_slice(" ", 0) + " Force"
	attacks.append({"name": "Unarmed Strike", "kind": "unarmed", "stuff": "magic" if u_magic else "plain", "toHit": int(total(u_parts)), "parts": u_parts, "proficient": true,
		"damage": u_dmg, "notes": "Martial Arts d%d" % arts if arts > 0 else ("Martial Arts is off: %s equipped" % arts_no.name if not arts_no.is_empty() else ""), "ab": u_ab})
	if u_force:
		attacks[-1]["fist"] = u_own
	for s in spells:
		if U.num(s.get("level")) == 0 and U.truthy(s.get("attack")) and s.computed.damage != null:
			attacks.append({"name": s.name, "kind": "spell", "toHit": s.computed.toHit,
				"parts": [{"label": "Proficiency", "value": pb}, {"label": str(SHORT.get(s.computed.ability, "No spellcasting")) + " modifier", "value": x.am(s.computed.ability)}],
				"proficient": true, "damage": s.computed.damage.text, "notes": s.computed.rangeText if str(s.name) != "Produce Flame" else "%d ft" % SrdSpells.hurl_ft(ch),
				"ranged": str(s.get("attack", "")) == "ranged"})  # Fire Bolt: a ranged attack (an enemy within 5 ft: disadvantage)
			if s.computed.has("advFrom"):
				attacks[-1]["advFrom"] = s.computed.advFrom
			if str(s.name) == "Produce Flame" and Edition.is_2024(ch) and not ItemPlay.has_spell(ch, "Produce Flame"):
				attacks[-1]["off"] = "No flame in your hand yet: cast Produce Flame first (a bonus action). Then your action hurls fire from it."

	# Wild Shape (core/play.gd take_shape): the beast's AC, speeds and attacks, 2014 and 2024 alike (its
	# statistics replace yours, all but your mind; the review, 2026-12-09: the sheet kept the druid's).
	var shp = (ch.state as Dictionary).get("shape") if ch.get("state") is Dictionary else null
	if shp is Dictionary and str(shp.get("key", "")) != "":
		# The beast of the rules the shape was taken under (core/play.gd shape_rules).
		var bm: Dictionary = load("res://core/monsters.gd").stats(str(shp.key), _shape_year(ch, shp))
		if not bm.is_empty():
			var bname := str(bm.get("name", shp.get("name", "")))
			# What's on you works on the beast too (Duet's SRD gaps, 2026-12-20, #11: its bare numbers threw
			# away Barkskin's "can't be less than 16" (2014) / "17 if it's lower" (2024), Shield of Faith,
			# Shield, Haste, Longstrider, Fly and Exhaustion): the spells, potions and steed in play
			# (core/item_play.gd), worked out as yours above. Not the items: worn by the beast is the DM's call.
			# And your class's own AC and speed, for one that wears no armor (SHAPE_KEEPS).
			var bx := Ctx.new()
			bx.mods = ItemPlay.mods(ch, false) + U.ag(ch, "modifiers").filter(func(m): return SHAPE_KEEPS.any(func(f): return str(m.get("from", "")).begins_with(f)))
			bx.abilities = abilities
			var bac := {"label": bname + " (Wild Shape)", "value": int(U.num(bm.get("ac")))}
			for m in bx.find("set", "unarmored-armor-class"):  # Mage Armor too; one way to work it out, the best
				var v := 10 + bx.am("dex") + int(bx.mval(m))
				if v > int(bac.value):
					bac = {"label": "%s (%s, unarmored)" % [bx.src(m), bname], "value": v}
			var bac_parts: Array = [bac] + bx.bonus_parts(["armor-class"])
			for m in bx.find("set", "minimum-armor-class"):
				var now := int(total(bac_parts))
				if int(bx.mval(m)) > now:
					bac_parts.append({"label": "%s: at least %d" % [bx.src(m), int(bx.mval(m))], "value": int(bx.mval(m)) - now})
			armor_class = {"total": int(total(bac_parts)), "parts": bac_parts}
			var bsp: Dictionary = load("res://core/play.gd").beast_speeds(bm)
			speeds = []
			var bwalk := 0.0
			for k in ["walk", "fly", "swim", "climb", "burrow"]:
				var v := float(bsp.get(k, 0))
				if k == "walk" and v > 0:
					for m in bx.find("bonus", "speed") + bx.find("bonus", "speed-walking"):
						v += bx.mval(m)
				for m in bx.find("set", "innate-speed-" + SPEED_SET[k]):
					v = maxf(v, bwalk if str(m.get("value")) == "walk" else U.num(m.get("value")))  # "walk": the beast's walking speed
				if k == "walk":
					if bx.has("multiply", "speed-walking"):
						v *= 2.0
					bwalk = v
				v = _exhausted(ch, v)
				if int(v) > 0:
					speeds.append({"type": k, "value": int(v)})
			# Its senses (Duet's SRD gaps, 2026-12-20, #28: the druid's stayed, so a Human as a 2024 Wolf had
			# no darkvision on the map and an Elf as a Boar saw 60 ft in the dark). 2024: the stat block
			# replaces your game statistics (SRD 5.2). 2014: "you can't use any of your special senses, such
			# as darkvision, unless your new form also has that sense" (SRD 5.1): one you both have, the longer.
			var mine := {}
			for sn in senses:
				mine[str(sn.name).to_lower()] = int(sn.value)
			var theirs := {}
			for r in RegEx.create_from_string("(" + "|".join(SENSES) + ")\\s+(\\d+)").search_all(str(bm.get("senses", "")).to_lower()):
				theirs[r.get_string(1)] = int(r.get_string(2))
			senses = []
			for k in SENSES:
				var v := int(theirs.get(k, 0))
				if v > 0 and _shape_year(ch, shp) != "2024":
					v = maxi(v, int(mine.get(k, 0)))
				if v > 0:
					senses.append({"name": U.title(k), "value": v})
			attacks = []
			for a in bm.get("actions", []):
				var pw := BeastHit.power(bm, a) if a is Dictionary else {}
				if pw.size():  # a save in place of an attack roll (2024's Constrict, Web, Roar)
					attacks.append({"name": str(a.name), "kind": "power", "toHit": null, "parts": [], "proficient": true, "damage": ("%s %s" % [pw.dice, str(pw.type).capitalize()]).strip_edges(),
						"notes": "Range (%d)" % int(pw.feet) if int(pw.feet) > 10 else ("Reach" if int(pw.feet) > 5 else ""), "beast": bname, "power": pw})
					continue
				if not (a is Dictionary and a.has("hit") and a.get("dmg") is Array and (a.dmg as Array).size() and a.dmg[0] is Dictionary):
					continue
				var desc := str(a.get("desc", ""))
				var rg := RegEx.create_from_string("range (\\d+)/(\\d+) ft").search(desc)
				var note := ("Range (%s/%s)" % [rg.get_string(1), rg.get_string(2)]) if rg != null else ("Reach 15 ft" if "reach 15" in desc else "Reach" if "reach 10" in desc else "")
				attacks.append({"name": str(a.name), "kind": "weapon", "stuff": "plain", "toHit": int(U.num(a.hit)), "parts": [{"label": bname, "value": int(U.num(a.hit))}],
					"proficient": true, "damage": "%s %s" % [str(a.dmg[0].get("dice", "")), str(a.dmg[0].get("type", "")).capitalize()], "notes": note, "beast": bname})
				if Lasting.by_str(bm, a):
					attacks[-1]["ab"] = "str"  # its Strength's (Weakened, Enfeebled)
					# 2014's Rage: "when you make a melee weapon attack using Strength", which a beast's bite is. 2024's: "with
					# either a weapon or an Unarmed Strike", which it isn't.
					var rage := Effects.melee_bonus(ch) if not Edition.is_2024(ch) and desc.begins_with("Melee") else 0
					if rage > 0:
						attacks[-1].damage = "%s %s" % [SrdSpells.with_plus(str(a.dmg[0].get("dice", "")), rage), str(a.dmg[0].get("type", "")).capitalize()]
				# "… plus 7 (2d6) poison damage" (a Giant Spider's Bite): rolled with the hit, as a Flame Tongue's fire (ui/sheet.gd _rider_roll).
				if a.dmg.size() > 1:
					attacks[-1]["riders"] = a.dmg.slice(1).map(func(d): return {"name": str(a.name), "dice": str(d.get("dice", "")), "type": str(d.get("type", ""))})
				var ps := BeastHit.rider(a)
				if ps.size():
					attacks[-1]["riders"] = attacks[-1].get("riders", []) + [ps]

	# Gaseous Form, over everything above, a beast's shape too: it flies 10 ft and nothing else, and no attack is made.
	if ItemPlay.cloud(ch):
		var drift := int(_exhausted(ch, float(ItemPlay.CLOUD_FT)))
		speeds = [{"type": "fly", "value": drift}] if drift > 0 else []
		for a in attacks:
			a["off"] = ItemPlay.CLOUD_WHY

	return {
		"level": level, "profBonus": pb, "abilities": abilities, "saves": saves, "checks": checks, "skills": skills, "passives": passives,
		"initiative": initiative, "hitPoints": hit_points, "armorClass": armor_class, "speeds": Steed.speeds(ch) if Steed.riding(ch) else speeds, "speedParts": speed_parts, "senses": senses,
		"defenses": defenses, "proficiencies": prof, "toolExpertise": tool_expert, "casting": casting, "spells": spells, "attacks": attacks,
		"weight": weight,
	}

# Spells on a weapon in hand, in the order they count: [{it, name, ab, must (that ability, not only when it's better), die,
# type (its damage may be this too)}].
# Shillelagh (state.itemsOn, core/item_play.gd), on the first club or quarterstaff. Both years: "you can use your spellcasting
# ability instead of Strength … and the weapon's damage die becomes a d8"; 2024: d10, d12, 2d6 at 5, 11, 17, and Force if you like.
# 2024's True Strike, for its one attack (ch.strike: the weapon's name; ui/sheet.gd _true_strike).
static func _spell_weapons(ch: Dictionary, equipped: Array, spells: Array, level: int) -> Array:
	var out := []
	var ab := func(n: String) -> String:
		for sp in spells:
			if str(sp.get("name", "")) == n:
				return str(sp.computed.ability)
		return "wis"
	if ItemPlay.has_spell(ch, "Shillelagh"):
		for it in equipped:
			if it.get("weapon") is Dictionary and str(U.orv(it.weapon.get("baseType"), it.get("name", ""))).to_lower() in ["club", "quarterstaff"]:
				var y24 := Edition.is_2024(ch)
				out.append({"it": it, "name": "Shillelagh", "ab": ab.call("Shillelagh"), "must": false, "type": "force" if y24 else "",
					"die": "1d8" if not y24 or level < 5 else ("1d10" if level < 11 else ("1d12" if level < 17 else "2d6"))})
				break
	if str(ch.get("strike", "")) != "":
		for it in equipped:
			if it.get("weapon") is Dictionary and str(it.get("name", "")) == str(ch.strike):
				out.append({"it": it, "name": "True Strike", "ab": ab.call("True Strike"), "must": true, "type": "radiant", "die": ""})
				break
	return out

# A monk's Martial Arts die by level (the class table's column; 0: no monk).
static func martial_arts_die(ch: Dictionary) -> int:
	for c in U.ag(ch, "classes"):
		if str(c.get("name", "")).to_lower() == "monk":
			var lv := clampi(int(U.num(c.get("level"))), 1, 20)
			var row = load("res://core/level_up.gd").data(Edition.of(ch)).get("classes", {}).get("Monk", {}).get("levels", [])
			return str(row[lv].get("extra", {}).get("Martial Arts die", "1d4")).get_slice("d", 1).to_int() if row.size() > lv else 4
	return 0

# A monk weapon. 2014: a shortsword, or a simple melee weapon that isn't Two-Handed or Heavy. 2024: a
# simple melee weapon, or a martial melee one that's Light. ch: a Kensei's own kensei weapons too, and one
# ticked "Dedicated Weapon" on D&D Beyond (core/import_ddb.gd).
static func monk_weapon(w: Dictionary, y24: bool, ch := {}) -> bool:
	if U.truthy(w.get("dedicated")) or _words(str(U.orv(w.get("baseType"), ""))) in kensei_weapons(ch):
		return true
	if w.get("attack") == "ranged":
		return false
	var props: Array = U.ag(w, "properties")
	if y24:
		return w.get("category") == "simple" or "Light" in props
	return U.slug(w.get("baseType")) == "shortsword" or (w.get("category") == "simple" and not ("Two-Handed" in props or "Heavy" in props))

# The weapons a Kensei chose, as D&D Beyond's export has them: a "kensei" (or "monk-weapon") modifier each,
# its subType the weapon. [] without any.
static func kensei_weapons(ch: Dictionary) -> Array:
	return U.ag(ch, "modifiers").filter(func(m): return m is Dictionary and str(m.get("type", "")) in ["kensei", "monk-weapon"]).map(func(m): return _words(str(m.get("subType", "")))).filter(func(n): return n != "")

# "Crossbow, Hand" and "hand-crossbow" are one weapon.
static func _words(s: String) -> String:
	var p := Array(U.slug(s).split("-", false))
	p.sort()
	return "-".join(p)

# Any weapon may be one of theirs, and the character doesn't say which (the user's pick, 2026-12-23: then no
# weapon turns Martial Arts off): a Kensei without the weapons they chose, or Tasha's Dedicated Weapon with
# none ticked. D&D Beyond gives an optional feature's number only (meta.unnamedFeatures): it may be that one.
static func _unsaid(ch: Dictionary) -> bool:
	var feat := func(n: String) -> bool: return U.ag(ch, "features").any(func(f): return f is Dictionary and str(f.get("name", "")).to_lower().contains(n))
	if kensei_weapons(ch).is_empty() and (feat.call("kensei") or U.ag(ch, "classes").any(func(c): return c is Dictionary and str(c.get("subclass", "")).to_lower().contains("kensei"))):
		return true
	return (feat.call("dedicated weapon") or int(U.num(U.dg(ch, "meta").get("unnamedFeatures"))) > 0) \
		and not U.ag(ch, "items").any(func(it): return it is Dictionary and it.get("weapon") is Dictionary and U.truthy(it.weapon.get("dedicated")))

# What turns a monk's Martial Arts off, {} for nothing, else {name, weapon: it's a weapon}. Both years: "while
# you are unarmed or wielding only monk weapons and you aren't wearing armor or wielding a shield". What's
# equipped is wielded (the user's pick, 2026-12-23); a Two-Handed or ranged weapon is one to switch to, not
# in hand, as for Dueling above. One whose extra monk weapons the import doesn't say (_unsaid): not by a weapon.
static func arts_block(ch: Dictionary) -> Dictionary:
	var on := U.ag(ch, "items").filter(func(it): return it is Dictionary and U.truthy(it.get("equipped")))
	for it in on:
		if it.get("armor") is Dictionary:
			return {"name": str(it.get("name", "armor")), "weapon": false}
	if _unsaid(ch):
		return {}
	for it in on:
		if it.get("weapon") is Dictionary:
			var w: Dictionary = ItemRules.weapon_of(it)
			if w.get("attack") != "ranged" and not "Two-Handed" in U.ag(w, "properties") and not monk_weapon(w, Edition.is_2024(ch), ch):
				return {"name": str(it.get("name", "a weapon")), "weapon": true}
	return {}

# How much an item weighs toward carrying: its own weight times every container it's in
# (a Bag of Holding's contents count 0). Nested containers multiply.
static func counted_weight(ch: Dictionary, it: Dictionary) -> float:
	var w := U.num(it.get("weight")) * U.num(it.get("quantity"))
	var by_id := {}
	for i in U.ag(ch, "items"):
		by_id[str(i.get("id"))] = i
	var cid = it.get("containerId")
	var seen := 0
	while cid != null and by_id.has(str(cid)) and seen < 8:
		var box: Dictionary = by_id[str(cid)]
		w *= U.num(box.get("contentsWeight", 1.0))
		cid = box.get("containerId")
		seen += 1
	return w

const COIN_VALUE := {"pp": 1000, "gp": 100, "ep": 50, "sp": 10, "cp": 1}

const SIZES := ["Tiny", "Small", "Medium", "Large", "Huge", "Gargantuan"]

# A goliath's Powerful Build (SRD 5.2, page 86: "You also count as one size larger when determining your
# carrying capacity"), and the same words on any sheet (a firbolg's from the player's own book).
static func powerful_build(ch: Dictionary) -> bool:
	return U.ag(ch, "features").any(func(f): return f is Dictionary and (str(f.get("name", "")) == "Powerful Build" \
		or str(f.get("description", "")).contains("count as one size larger when determining your carrying")))

# Carried weight and the limits. Coins weigh 50 to a pound when the character counts them
# (D&D Beyond's setting, or the player's own switch in state.coinWeight). Carrying capacity
# is 15 x Strength (doubled per size above Medium, halved for Tiny). The variant rule adds
# encumbered (over 5 x Str: speed -10 ft) and heavily encumbered (over 10 x Str: speed -20 ft,
# disadvantage on Str/Dex/Con rolls).
static func carrying(ch: Dictionary, strength: int) -> Dictionary:
	var items_w := 0.0
	for i in U.ag(ch, "items"):
		items_w += counted_weight(ch, i)
	var coins := 0
	for k in COIN_VALUE:
		coins += int(U.num(U.dg(ch, "currency").get(k)))
	var gr := U.dg(ch, "gearRules")
	var st := U.dg(ch, "state")
	var count_coins: bool = Edition.weigh == "on" or st.get("coinWeight", gr.get("coinWeight", false)) == true
	var coin_w := coins / 50.0 if count_coins else 0.0
	var mult := 1.0
	# The size now: a beast's in its shape, Large Form, Enlarge and Reduce in it. None on the sheet: Medium.
	var now: int = load("res://core/grapple.gd").size_now(ch)
	if now < 0:
		now = clampi(2 + ItemPlay.grown(ch), 0, 5)
	# (2024: a species' trait isn't among what a beast's shape keeps.)
	if powerful_build(ch) and (U.dg(st, "shape").is_empty() or _shape_year(ch, st.shape) != "2024"):
		now = mini(now + 1, 5)
	match SIZES[now]:
		"Tiny": mult = 0.5
		"Large": mult = 2.0
		"Huge": mult = 4.0
		"Gargantuan": mult = 8.0
	var cap: float = strength * 15 * mult * (2 if ItemPlay._with(ch, "carry") != "" else 1)  # 2014's Bull's Strength: "carrying capacity doubles"
	var carried: float = round((items_w + coin_w) * 100.0) / 100.0
	var rule: String = {"on": "standard", "off": "none"}.get(Edition.weigh, str(gr.get("encumbrance", "standard")))  # the table's (a house rule), else the sheet's
	var status := "ok"
	if rule != "none":
		if carried > cap:
			status = "over"
		elif rule == "variant" and carried > strength * 10 * mult:
			status = "heavy"
		elif rule == "variant" and carried > strength * 5 * mult:
			status = "encumbered"
	return {"carried": carried, "capacity": cap, "pushDragLift": cap * 2, "coins": round(coin_w * 100.0) / 100.0, "countCoins": count_coins,
		"rule": rule, "status": status, "encumberedAt": strength * 5 * mult, "heavyAt": strength * 10 * mult}

static func _list(x: Ctx, type: String) -> Array:
	var out := []
	for m in x.find(type):
		var t := U.title(m.get("subType"))
		if not (t in out):
			out.append(t)
	return out

# A tool's name from its slug, with the apostrophe the slug has lost: "calligraphers-supplies" →
# "Calligrapher's Supplies", "thieves-tools" → "Thieves' Tools".
static func tool_name(slug: String) -> String:
	if slug == "three-dragon-ante-set":
		return "Three-Dragon Ante Set"
	if slug.contains("-or-"):  # a book's "artisan's tools or a musical instrument"
		return " or ".join(Array(slug.split("-or-")).map(func(x): return tool_name(x)))
	var n := U.title(slug)
	for end in [" Tools", " Supplies", " Utensils", " Kit"]:
		if n.ends_with("s" + end) and not n.contains("'"):
			var who := n.trim_suffix(end)
			return (who + "'" if who == "Thieves" else who.trim_suffix("s") + "'s") + end
	return n

static func _spell_dc(x: Ctx, ab: String) -> int:
	var v := 8.0 + x.pb + x.am(ab)
	for m in x.find("bonus", "spell-save-dc"):
		v += x.mval(m)
	return int(v)

static func _spell_atk(x: Ctx, ab: String) -> int:
	var v := float(x.pb + x.am(ab))
	for m in x.find("bonus", "spell-attacks"):
		v += x.mval(m)
	return int(v)

static func _weapon_proficient(x: Ctx, it: Dictionary) -> bool:
	var w: Dictionary = it.weapon
	if w.get("category") == "simple" and x.has("proficiency", "simple-weapons"):
		return true
	if w.get("category") == "martial" and x.has("proficiency", "martial-weapons"):
		return true
	if ItemRules.rider_family(str(it.get("name", ""))) == "Sun Blade" and x.has("proficiency", "shortsword"):
		return true  # proficient with shortswords or longswords (both years)
	var kind := U.slug(U.orv(w.get("baseType"), it.get("name")))
	var turned := Array(kind.split("-"))  # "crossbow-hand" and "hand-crossbow" (WEAPONS has both) are one weapon
	turned.reverse()
	return x.has("proficiency", kind) or x.has("proficiency", "-".join(turned))

static func range_text(r, with_area := true) -> String:
	if not (r is Dictionary):
		return ""
	var t := (U.ns(r.get("feet")) + " ft.") if r.get("origin") == "Ranged" else str(U.orv(r.get("origin"), ""))
	var ft := int(U.num(r.get("feet")))
	if r.get("origin") == "Ranged" and ft >= 5280 and ft % 5280 == 0:  # Clairvoyance's "1 mile", not 5280 ft.
		t = "%d mile%s" % [ft / 5280, "" if ft == 5280 else "s"]
	if with_area and U.truthy(r.get("aoeType")):
		t += " (%s)" % area_text(r)
	return t

# "20 ft. Sphere", or "" when the spell has no area.
static func area_text(r) -> String:
	if not (r is Dictionary) or not U.truthy(r.get("aoeType")):
		return ""
	return "%s ft. %s" % [U.ns(r.get("aoeValue")), r.aoeType]
