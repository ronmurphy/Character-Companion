# "If this is on, then that changes" (the user, 2026-12-07: "we need an if.. then.. for things like
# a Barbarian's rage and other classes or racial abilities that will affect things").
# Two kinds:
# - toggles the player switches on in Status (Rage, Reckless Attack): while on, they change
#   resistances, advantage and damage everywhere the app works those out (core/engine.gd defenses
#   and weapon damage, play.gd d20_effects, table_net.gd take_hit);
# - passives that fire by themselves when their "if" happens (Relentless Endurance at 0 HP).
# Each is found on the sheet by its feature's name, so only characters who have it see it.
# Stored in state.effects (names on) and state.effectsUsed (passives used, until a long rest).
extends RefCounted

const U := preload("res://core/util.gd")
const Edition := preload("res://core/edition.gd")

# key: the feature's name on the sheet. Fields (all optional):
#   resist: damage types halved · adv: [[kind, ability]] (kind "attack", "check", "save")
#   melee_bonus: "rage" (by barbarian level) · uses: the tracker spent when it's switched on
#   ends_conc: switching it on ends concentration · against: what attacks against you get
#   text: one line for the Status sheet · icon: the chip's glyph
const TOGGLES := {
	"Rage": {"resist": ["Bludgeoning", "Piercing", "Slashing"], "adv": [["check", "str"], ["save", "str"]], "melee_bonus": "rage", "uses": "Rage", "ends_conc": true, "icon": "rage",
		"text": "Resistance to bludgeoning, piercing and slashing damage; advantage on Strength checks and saves; +%d damage with Strength melee attacks. No spells or concentration. Lasts 1 minute."},
	"Reckless Attack": {"adv": [["attack", "str"]], "icon": "effect", "against": "advantage",
		"text": "Advantage on Strength melee attacks this turn; attacks against you have advantage until your next turn."},
}
# Passives: if … then … by themselves. once: "long" (once per long rest).
const PASSIVES := {
	"Relentless Endurance": {"if": "zero_hp", "then": "one_hp", "once": "long", "text": "Reduced to 0 HP but not killed outright: you drop to 1 HP instead (once per long rest)."},
}

static func _state(ch: Dictionary) -> Dictionary:
	if not (ch.get("state") is Dictionary):
		ch["state"] = {}
	return ch.state

static func has_feature(ch: Dictionary, name: String) -> bool:
	for f in U.ag(ch, "features"):
		if str(f.get("name", "")) == name:
			return true
	for r in U.ag(ch, "resources"):
		if str(r.get("name", "")) == name:
			return true
	return false

# Aura of Protection (a Paladin's, level 6; SRD 5.1 and 5.2): [the bonus to saves, feet] it gives
# the allies near it, or [] when there's none or it's off (2014: "you must be conscious"; 2024: off
# while Incapacitated). The bonus is the CHA modifier, at least +1; 30 ft from level 18 (2014's Aura
# Improvements, 2024's Aura Expansion). The paladin's own is on their sheet (D&D Beyond's modifier, a
# PDF's from core/import_pdf.gd); the table gives it to the others (core/table_net.gd _aura_check).
# Duet's night list, 2026-12-19: nobody got it.
static func aura_of(ch: Dictionary) -> Array:
	if not has_feature(ch, "Aura of Protection"):
		return []
	var P = load("res://core/play.gd")
	if str(P.death_state(ch)) != "":
		return []  # down, stable or dead: unconscious
	var cant: String = P.cant_act(ch)
	if cant != "" and (Edition.is_2024(ch) or cant == "Unconscious"):
		return []
	var cha := int(load("res://core/engine.gd").compute(ch).abilities.cha.mod)
	var far := has_feature(ch, "Aura Improvements") or has_feature(ch, "Aura improvements") or has_feature(ch, "Aura Expansion")
	return [maxi(1, cha), 30 if far else 10]

# The toggles this character has (their names), for the Status menu.
static func toggles(ch: Dictionary) -> Array:
	return TOGGLES.keys().filter(func(n): return has_feature(ch, n))

static func active(ch: Dictionary) -> Array:
	return U.ag(_state(ch), "effects").map(func(x): return str(x))

# The heavy armour this character wears (its name), or "". Rage gives none of its benefits in it
# (2014: "if you aren't wearing heavy armor"; 2024: you can't start one in it, and putting it on ends
# it). Duet's night list, 2026-12-18: the resistance, damage and advantage counted in plate.
static func heavy_armor(ch: Dictionary) -> String:
	for it in U.ag(ch, "items"):
		if U.truthy(it.get("equipped")) and it.get("armor") is Dictionary and str(it.armor.get("type", "")) == "heavy":
			return str(it.get("name", "heavy armour"))
	return ""

# What's on and working: active(), less a Rage in heavy armour.
static func _working(ch: Dictionary) -> Array:
	var on := active(ch)
	return on.filter(func(n): return n != "Rage") if "Rage" in on and heavy_armor(ch) != "" else on

static func is_on(ch: Dictionary, name: String) -> bool:
	return name in active(ch)

# Switch one on or off. Returns what the player should hear ("" if nothing): no uses left, the
# concentration it ended.
static func set_on(ch: Dictionary, name: String, on: bool) -> String:
	var list := active(ch).filter(func(x): return x != name)
	var said := ""
	if on:
		var e: Dictionary = TOGGLES.get(name, {})
		var heavy := heavy_armor(ch) if name == "Rage" else ""
		if heavy != "" and Edition.is_2024(ch):
			return "No rage in heavy armour: take off your %s first (Gear)." % heavy
		if heavy != "":
			said = "In your %s (heavy armour), Rage gives none of its benefits." % heavy
		if e.has("uses"):
			for r in U.ag(ch, "resources"):
				if str(r.get("name", "")) == str(e.uses) and U.num(r.get("max")) > 0:
					if int(U.num(r.get("used"))) >= int(U.num(r.max)):
						return "No %s left: a long rest brings them back." % str(e.uses).to_lower()
					r["used"] = int(U.num(r.get("used"))) + 1
		if e.get("ends_conc", false) and str(U.orv(_state(ch).get("concentration"), "")) != "":
			said = ((said + " ") if said != "" else "") + "%s ends: you can't concentrate while raging." % _state(ch).concentration
			_state(ch)["concentration"] = ""
		list.append(name)
	_state(ch)["effects"] = list
	return said

# Why this character can't cast a spell now, or "": raging (both years: "you can't cast them or
# concentrate on them while raging", 2014; "you can't cast spells", 2024). Duet's night list,
# 2026-12-18: Rage only ended the concentration running when it started.
static func no_casting(ch: Dictionary) -> String:
	return "You can't cast spells while raging." if is_on(ch, "Rage") else ""

# Rests end what's on; a long rest gives the once-per-rest passives back.
static func rest(ch: Dictionary, long: bool) -> void:
	_state(ch)["effects"] = []
	_state(ch).erase("displacedOff")  # a Cloak of Displacement hit before the rest works again
	if long:
		_state(ch)["effectsUsed"] = {}

static func class_level(ch: Dictionary, cls: String) -> int:
	for c in U.ag(ch, "classes"):
		if str(c.get("name", "")) == cls:
			return int(U.num(c.get("level")))
	return 0

static func rage_bonus(ch: Dictionary) -> int:
	var lv := class_level(ch, "Barbarian")
	return 4 if lv >= 16 else (3 if lv >= 9 else 2)

# What the toggles on now add: resistances (titled, as engine.gd's defenses), and the extra
# damage on Strength melee weapon attacks.
static func resists(ch: Dictionary) -> Array:
	var out := []
	for n in _working(ch):
		for r in TOGGLES.get(n, {}).get("resist", []):
			if not (r in out):
				out.append(r)
	return out

static func melee_bonus(ch: Dictionary) -> int:
	var n := 0
	for name in _working(ch):
		if TOGGLES.get(name, {}).get("melee_bonus", "") == "rage":
			n += rage_bonus(ch)
	return n

# Advantage from what's on, for a d20 roll: [why…] (play.gd d20_effects).
static func adv_for(ch: Dictionary, kind: String, ab: String) -> Array:
	var out := []
	for n in _working(ch):
		for a in TOGGLES.get(n, {}).get("adv", []):
			if a[0] == kind and (a[1] == "" or a[1] == ab):
				out.append(n)
	return out

static func text(ch: Dictionary, name: String) -> String:
	var t := str(TOGGLES.get(name, PASSIVES.get(name, {})).get("text", ""))
	return t % rage_bonus(ch) if "%d" in t else t

# A passive whose "if" just happened, unused: its name, and it's marked used. "" if none.
static func fire(ch: Dictionary, when: String) -> String:
	var used: Dictionary = _state(ch).get("effectsUsed", {}) if _state(ch).get("effectsUsed") is Dictionary else {}
	for n in PASSIVES:
		var p: Dictionary = PASSIVES[n]
		if p.if == when and has_feature(ch, n) and not used.get(n, false):
			used[n] = true
			_state(ch)["effectsUsed"] = used
			return n
	return ""
