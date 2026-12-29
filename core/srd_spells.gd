# The free rules' spells (data/srd_spells.json, made by tools/srd_spells.py) fill in a character's
# spells that came without their text: a PDF import gives only each spell's name, level, time, range,
# components and duration (the user, 2026-12-08: "find a way for the loaded pdf sheet or data import,
# if missing this info, gets the info added in, and that the app can read it for spells").
# This work includes material taken from the System Reference Document 5.1 and 5.2 ("SRD 5.1",
# "SRD 5.2") by Wizards of the Coast LLC, available at
# https://dnd.wizards.com/resources/systems-reference-document. The SRD is licensed under the
# Creative Commons Attribution 4.0 International License, https://creativecommons.org/licenses/by/4.0/legalcode.
#   SrdSpells.fill(ch) -> int   # how many spells it filled (or marked as not in the free rules)
# Only what's missing: the text, school, damage, healing, attack, save; what the character file
# already has (D&D Beyond's own, the PDF's numbers) stays. The rules of the character's sheet first
# (2014 → SRD 5.1, 2024 → SRD 5.2), the other edition's if only that has it. Saved in the
# character, so the sheet, the rolls and the agent's tools read it like any other spell.
extends RefCounted

const Edition := preload("res://core/edition.gd")
const U := preload("res://core/util.gd")

const FILE := "res://data/srd_spells.json"
const PDF_NO_TEXT := "The PDF lists no text for this spell"
const NOT_FREE := "This spell isn't in the free rules (the SRD), so the app has no text for it: see your rulebook or D&D Beyond."

# The free rules name some spells without their wizard: "Someone's Hideous Laughter" is the SRD's
# Hideous Laughter (find() drops the name). A few take another word too: by what's left after the name.
const ALIASES := {"hand": "arcane hand", "sword": "arcane sword", "magic aura": "arcanist's magic aura"}

static var _data := {}

# What the player typed in for spells the free rules haven't got, for every character on this
# device (the user, 2026-12-08: "added in to a modified_spells.json that could also be read in and
# applied if the srd has no info"): {lower-case name: {name, damage, save, attack, healing, note}}.
static var MINE: String = OS.get_environment("CC_MY_SPELLS") if OS.get_environment("CC_MY_SPELLS") != "" else "user://my_spells.json"  # tests: their own

static func mine() -> Dictionary:
	if not FileAccess.file_exists(MINE):
		return {}
	var d = JSON.parse_string(FileAccess.get_file_as_string(MINE))
	return d if d is Dictionary else {}

static func save_mine(e: Dictionary) -> void:
	var all := mine()
	all[str(e.name).strip_edges().to_lower()] = e
	var f := FileAccess.open(MINE, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(all, "\t"))

# A brought-in spell's own fields: the condition on a failed save, half on a made one, when its damage comes and what that
# takes of your turn, a teleport and where to, the healing a higher slot adds, your modifier added.
const OWN := ["sc", "onSave", "damageWhen", "againCost", "jump", "jumpTo", "healUp", "addMod"]

# The form's entry back from a typed-in spell (to put it in another device's file).
static func entry_of(sp: Dictionary) -> Dictionary:
	var rd = sp.get("rider")
	var dm = sp.get("damage")
	var src: Dictionary = rd if rd is Dictionary else (dm if dm is Dictionary else {})
	var note := RegEx.create_from_string("<[^>]+>").sub(str(sp.get("description", "")), " ", true).replace("Typed in by you: the free rules haven't got this spell.", "").strip_edges()
	# What the wizard filled in beyond the form (core/fill_in.gd), as it is.
	var own := {}
	for k in OWN:
		if sp.has(k):
			own[k] = sp[k]
	if dm is Dictionary and str(U.orv(dm.get("scaling"), "")) != "":
		own["grows"] = {"scaling": dm.scaling, "steps": dm.get("steps", [])}
	return {"own": own, "t": int(U.num(U.dg(sp, "fill").get("t", 0))), "name": str(sp.get("name", "")), "dice": str(src.get("dice", "")), "type": src.get("type"), "save": sp.get("save"), "attack": sp.get("attack"),
		"healing": str(sp.get("healing", "")) if sp.get("healing") != null else "", "note": note.xml_unescape(), "rider": rd is Dictionary,
		"mark": "mark" in (sp.get("inApp", []) if sp.get("inApp") is Array else [])}

# A spell made from what the player typed: the app's spell fields.
static func apply_mine(sp: Dictionary, e: Dictionary) -> void:
	for k in OWN:
		sp.erase(k)  # (the entry says all of it: a save taken off takes its condition along)
	var dice := str(e.get("dice", "")).strip_edges()
	sp["damage"] = {"dice": dice, "type": e.get("type"), "scaling": null, "steps": []} if dice != "" else null
	# "Adds its dice to my weapon hits" (Ensnaring Strike, Elemental Weapon…): a rider, not a roll of its own.
	var tg := []
	if e.get("rider", false) and dice != "":
		sp["rider"] = {"dice": dice, "type": e.get("type")}
		sp["damage"] = null
		tg.append("rider")
		if e.get("mark", false):
			tg.append("mark")
		if not sp.get("concentration", false):
			tg.append("lasts")
	else:
		sp.erase("rider")
	if sp.get("concentration", false):
		tg.append("concentration")
	sp["inApp"] = tg
	var heal := str(e.get("healing", "")).strip_edges()
	sp["healing"] = heal if heal != "" else null
	sp["save"] = e.get("save")
	sp["attack"] = e.get("attack")
	for k in OWN:
		if U.dg(e, "own").has(k):
			sp[k] = e.own[k]
	if sp.get("damage") is Dictionary and U.dg(e, "own").get("grows") is Dictionary:
		sp.damage.merge(e.own.grows, true)
	var note := str(e.get("note", "")).strip_edges()
	sp["description"] = ("<p>%s</p>" % note.xml_escape() if note != "" else "") + "<p><em>Typed in by you: the free rules haven't got this spell.</em></p>"
	sp["srd"] = "mine"

# A spell's inApp tags (tools/srd_spells.py in_app: choose, rider, mark, lasts, concentration): the
# character's own spell's, else the free rules' by its name (a D&D Beyond import has none).
static func tags(ch: Dictionary, name: String) -> Array:
	for sp in ch.get("spells", []):
		if sp is Dictionary and str(sp.get("name", "")) == name and sp.get("inApp") is Array:
			return sp.inApp
	var rules := Edition.of(ch)
	var t = find(name, rules).get("inApp")
	return t if t is Array else []

static func _st(ch: Dictionary) -> Dictionary:
	if not (ch.get("state") is Dictionary):
		ch["state"] = {}
	return ch.state

# Lasting spells (Divine Favor in 5.2: no concentration): on from the cast until ended, or until the
# fight it was cast in is over. {name: the fight's id ("" out of a fight)}.
# Its duration in rounds of 6 seconds ("1 minute" → 10, "1 hour" → 600), 10 when it doesn't say.
static func rounds_of(duration: String) -> int:
	var m := RegEx.create_from_string("(\\d+)\\s*(round|minute|hour)").search(duration.to_lower())
	if m == null:
		return 10
	return int(m.get_string(1)) * {"round": 1, "minute": 10, "hour": 600}[m.get_string(2)]

# From the cast: the fight it's in and its round (out of a fight: the clock), for `rounds` rounds.
static func start_lasting(ch: Dictionary, name: String, fight_id: String, round := 0, rounds := 10) -> void:
	if not (_st(ch).get("lasting") is Dictionary):
		ch.state["lasting"] = {}
	ch.state.lasting[name] = {"fight": fight_id, "round": round, "at": int(Time.get_unix_time_from_system()), "rounds": rounds}

# A spell whose damage comes later and lasts without concentration (Fire Shield, Glyph of Warding,
# Guardian of Faith): on the sheet's status row, its Damage a tap away, until its caster ends it or
# a long rest (the review, 2026-12-09: once the cast's notice was gone nothing on screen said so).
# No clock: a fight's minute takes far longer than a minute at the table.
static func start_later(ch: Dictionary, name: String) -> void:
	if not (_st(ch).get("later") is Dictionary):
		ch.state["later"] = {}
	ch.state.later[name] = {"at": int(Time.get_unix_time_from_system())}

static func end_later(ch: Dictionary, name: String) -> void:
	if _st(ch).get("later") is Dictionary:
		ch.state.later.erase(name)

# "The guardian vanishes when it has dealt a total of 60 damage" (both years): what the DM's device says its hits did
# (ui/sheet.gd _dealt).
const GONE_AT := {"Guardian of Faith": 60}

static func later_on(ch: Dictionary) -> Array:
	var l = _st(ch).get("later")
	return l.keys() if l is Dictionary else []

# The rings a character's token shows while a spell lasts (ui/fx/aura_ring.gdshader; the user's
# pick D, 2026-12-09): Spirit Guardians while they concentrate on it (its spirits at 15 ft), Fire
# Shield while it's on the status row (start_later; its flames close round them). pick: the types
# asked at the cast, in words (Fire Shield: warm or chill). → [{kind, name, feet, dt}].
const AURAS := {
	# Radiant if you're good or neutral, necrotic if you're evil (both editions' rules): the sheet's
	# alignment says (aura_type_fixed); with none, the cast asks (the review, 2026-12-09: always gold).
	"Spirit Guardians": {"kind": "spirits", "feet": 15, "dt": "radiant", "ask": "good or evil spirits?",
		"pick": {"radiant": "Radiant: good or neutral", "necrotic": "Necrotic: evil"}, "by_alignment": true},
	"Fire Shield": {"kind": "flames", "feet": 5, "dt": "fire", "ask": "warm or chill?",
		"pick": {"fire": "Warm shield: fire", "cold": "Chill shield: cold"}},
}

# The type a ring's spell takes from the character, not asked: Spirit Guardians' by the sheet's
# alignment ("Chaotic Evil", a PDF's "NE"), else "".
static func aura_type_fixed(ch: Dictionary, name: String) -> String:
	if not AURAS.get(name, {}).get("by_alignment", false):
		return ""
	var idn = ch.get("identity")
	var al := str(idn.get("alignment", "")).strip_edges().to_lower() if idn is Dictionary and idn.get("alignment") != null else ""
	if al == "":
		return ""
	return "necrotic" if al.contains("evil") or al in ["le", "ne", "ce"] else "radiant"

static func auras(ch: Dictionary) -> Array:
	var out := []
	var conc := str(_st(ch).get("concentration", ""))
	var on := later_on(ch)
	for name in AURAS:
		if conc != name and not (name in on):
			continue
		var a := {"kind": AURAS[name].kind, "name": name, "feet": AURAS[name].feet, "dt": AURAS[name].dt}
		for sp in ch.get("spells", []) if ch.get("spells") is Array else []:
			if sp is Dictionary and str(sp.get("name", "")) == name and str(sp.get("lastType", "")) != "":
				a.dt = str(sp.lastType)
		out.append(a)
	return out

# What Fire Shield on you resists: "The warm shield grants you resistance to cold damage, and the chill shield grants
# you resistance to fire damage" (both years), "" when it isn't on.
static func shield_resist(ch: Dictionary) -> String:
	for a in auras(ch) if "Fire Shield" in later_on(ch) else []:
		if str(a.name) == "Fire Shield":
			return "Fire" if str(a.dt) == "cold" else "Cold"
	return ""

# Things a spell puts on the map that the caster sends at someone each turn (the user's pick B,
# 2026-12-09: "the player assigns it a target every turn and it tries to go to the target within
# it's range and tries to attack"): it moves, then attacks a creature within 5 ft of it with the
# spell's own attack. How far it moves: the spell's text ("up to 20 feet"), else this.
const SUMMONS := {"Spiritual Weapon": 20, "Arcane Sword": 20, "Arcane Hand": 60}

static func summon_move(sp: Dictionary) -> int:
	var m := RegEx.create_from_string("up to (\\d+) feet").search(str(sp.get("description", "") if sp.get("description") != null else ""))
	return int(m.get_string(1)) if m != null else int(SUMMONS.get(called(str(sp.get("name", ""))), 20))

# Cast: on the map from now on (its token's id), at the slot it was cast with; conc: it ends with
# the concentration.
# on: the turn it was cast on (LATER_ONLY).
static func start_summon(ch: Dictionary, name: String, id: String, lvl: int, conc: bool, fight_id := "", on := "") -> void:
	if not (_st(ch).get("summons") is Dictionary):
		ch.state["summons"] = {}
	ch.state.summons[name] = {"id": id, "castAt": lvl, "conc": conc, "fight": fight_id, "at": int(Time.get_unix_time_from_system()), "on": on}

# Over (It's over, cast again): its token's id, "" when there was none.
static func end_summon(ch: Dictionary, name: String) -> String:
	var l = _st(ch).get("summons")
	if not (l is Dictionary) or not l.has(name):
		return ""
	var id := str(l[name].get("id", "")) if l[name] is Dictionary else ""
	l.erase(name)
	return id

# The ones on now: [{name, id, castAt}]. One held by concentration ends with it (dropped here).
static func summons_on(ch: Dictionary) -> Array:
	var l = _st(ch).get("summons")
	if not (l is Dictionary):
		return []
	var conc := str(_st(ch).get("concentration", ""))
	var out := []
	for name in l.keys():
		var x = l[name]
		if not (x is Dictionary) or (x.get("conc", false) and conc != str(name)):
			l.erase(name)
			continue
		out.append({"name": str(name), "id": str(x.get("id", "")), "castAt": int(x.get("castAt", 0)), "on": str(x.get("on", ""))})
	return out

# Which die: 8 of "2d8+3" ("8+3".to_int() is 83). 0: none.
static func die_of(dice: String) -> int:
	var m := RegEx.create_from_string("^\\s*\\d+d(\\d+)").search(dice)
	return int(m.get_string(1)) if m != null else 0

# Dice with n more: "1d8+2" and 4, "1d8+6" (a roll reads one number after its dice).
static func with_plus(dice: String, n: int) -> String:
	var m := RegEx.create_from_string("^(\\d+d\\d+)\\s*([+-])\\s*(\\d+)$").search(dice.strip_edges())
	if n == 0 or m == null:
		return dice + (U.signed(n) if n != 0 else "")
	var sum := int(m.get_string(3)) * (-1 if m.get_string(2) == "-" else 1) + n
	return m.get_string(1) + (U.signed(sum) if sum != 0 else "")

# Its save comes after the hit or the damage, and isn't against that damage: "on a hit it must also save or…", a
# smite's (both years), the wizard's on_save "all" (core/fill_in.gd). The damage goes with no save; the save is in words
# on the DM's card (ui/sheet.gd _then_words). The free rules' own spells say it by name (then_of, SECOND).
static func saves_after(sp: Dictionary) -> bool:
	if sp.get("save") == null or str(sp.get("srd", "")) in ["5.1", "5.2"]:
		return false
	if str(sp.get("onSave", "")) == "all":
		return true
	if str(sp.get("name", "")).to_lower().contains("smite") and sp.get("damage") != null and str(sp.get("onSave", "")) != "half":
		return true
	return sp.get("attack") != null and sp.get("sc") is Dictionary

# What the wizard filled in that still fits, once the player has changed the form (ui/sheet.gd _spell_basics).
static func still_own(sp: Dictionary, e: Dictionary) -> Dictionary:
	var own: Dictionary = (entry_of(sp).own as Dictionary).duplicate(true)
	var hurts: bool = str(e.get("dice", "")) != "" and not e.get("rider", false)
	var heals := str(e.get("healing", ""))
	if e.get("save") == null:
		own.erase("onSave")
		if e.get("attack") == null:
			own.erase("sc")
		elif own.get("sc") is Dictionary:
			own.sc.erase("resave")
			own.sc.erase("note")
	if not hurts:
		own.erase("damageWhen")
		own.erase("againCost")
	elif own.has("damageWhen") and e.get("attack") != null and str(own.get("againCost", "")) == "":
		own["againCost"] = "action"  # an attack on a later turn takes something of it
	if not hurts or str(e.dice) != str(U.dg(sp, "damage").get("dice", "")):
		own.erase("grows")
	if die_of(heals) != die_of(str(own.get("healUp", ""))):
		own.erase("healUp")
	if not hurts and heals == "":
		own.erase("addMod")
	return own

# Whether a spell's damage adds the caster's spellcasting modifier to its dice ("1d8 + your
# spellcasting ability modifier": Spiritual Weapon, 2024's Arcane Sword and Flame Blade).
static func adds_mod(sp: Dictionary) -> bool:
	var d = sp.get("damage")
	if not (d is Dictionary) or str(d.get("dice", "")) == "":
		return false
	if sp.get("addMod", false) == true:  # the wizard's (core/fill_in.gd)
		return true
	var txt := str(sp.get("description", "") if sp.get("description") != null else "")
	var m := RegEx.create_from_string("(\\d+d\\d+)\\s*(?:\\+|plus)\\s*your spellcasting ability modifier").search(txt)
	return m != null and m.get_string(1) == str(d.dice)

static func end_lasting(ch: Dictionary, name: String) -> void:
	if _st(ch).get("lasting") is Dictionary:
		ch.state.lasting.erase(name)

# On now: cast in this fight and its rounds not run out (round -1: not counted); out of a fight,
# its minutes not run out.
static func lasting_active(ch: Dictionary, fight_id: String, round := -1) -> Array:
	var l = _st(ch).get("lasting")
	if not (l is Dictionary):
		return []
	var now := int(Time.get_unix_time_from_system())
	return l.keys().filter(func(n):
		var e = l[n]
		if not (e is Dictionary):
			return str(e) == fight_id  # as first saved: the fight's id only
		if str(e.get("fight", "")) != fight_id:
			return false
		if fight_id != "":
			return round < 0 or round - int(e.get("round", 0)) < int(e.get("rounds", 10))
		return now - int(e.get("at", now)) < int(e.get("rounds", 10)) * 6)

# The creature a mark spell (Hunter's Mark, Hex) is on: {spell, id, name}, or {} (none, or that
# spell isn't on any more).
static func set_mark(ch: Dictionary, spell: String, id: String, name: String) -> void:
	_st(ch)["mark"] = {"spell": spell, "id": id, "name": name}

static func mark_of(ch: Dictionary, spell: String) -> Dictionary:
	var m = _st(ch).get("mark")
	return m if m is Dictionary and str(m.get("spell", "")) == spell and str(m.get("id", "")) != "" else {}

# The spells riding on your weapon hits now: the one you concentrate on, and lasting ones cast in
# this fight. [{name, dice, type, mark (true: only on the marked creature)}]
static func riders_now(ch: Dictionary, fight_id: String, round := -1) -> Array:
	var out := []
	var conc := str(_st(ch).get("concentration", ""))
	for name in ([conc] if conc != "" else []) + lasting_active(ch, fight_id, round):
		var r := rider_of(ch, str(name))
		if r.is_empty():
			continue
		r["mark"] = "mark" in tags(ch, str(name))
		out.append(r)
	return out

# The concentration line (the turn strip, the Status card; the user, 2026-12-08): {spell, on (the
# marked creature's name, or ""), down (it's at 0 HP: move the mark), mark (a mark spell)}, or {}.
static func conc_line(ch: Dictionary, net) -> Dictionary:
	var conc := str(_st(ch).get("concentration", ""))
	if conc == "":
		return {}
	var mk := mark_of(ch, conc)
	var down := false
	if not mk.is_empty() and net != null and net.role != "":
		for tk in net.table_tokens():
			if tk is Dictionary and str(tk.get("id", "")) == str(mk.id) and tk.has("hp") and int(tk.hp) <= 0:
				down = true
	return {"spell": conc, "on": str(mk.get("name", "")), "down": down, "mark": "mark" in tags(ch, conc)}

# What a spell adds to your weapon hits while you concentrate on it (Hunter's Mark: {dice, type,
# name}), or {}: from the spell on the sheet, else the free rules by its name.
static func rider_of(ch: Dictionary, name: String) -> Dictionary:
	if name == "":
		return {}
	var r = null
	for sp in ch.get("spells", []):
		if sp is Dictionary and str(sp.get("name", "")) == name and sp.get("rider") is Dictionary:
			r = sp.rider
	if r == null:
		var rules := Edition.of(ch)
		r = find(name, rules).get("rider")
	if not (r is Dictionary) or str(r.get("dice", "")) == "":
		return {}
	# A 2024 ranger 20's Foe Slayer: "The damage die of your Hunter's Mark is a d10 rather than a d6" (SRD 5.2).
	var slayer: bool = name.replace("’", "'") == "Hunter's Mark" and Edition.of(ch) == "2024" and load("res://core/effects.gd").class_level(ch, "Ranger") >= 20
	var dice := str(r.dice).replace("d6", "d10") if slayer else str(r.dice)
	if name == "Conjure Minor Elementals":  # 2024: "increases by 1d8 for each spell slot level above 4"
		dice = "%dd8" % (2 + maxi(0, int(_st(ch).get("concLevel", 0)) - 4))
	return {"dice": dice, "type": r.get("type"), "name": name}

static func data() -> Dictionary:
	if _data.is_empty():
		var d = JSON.parse_string(FileAccess.get_file_as_string(FILE))
		_data = d if d is Dictionary else {"2014": {}, "2024": {}}
	return _data

# When a spell's damage comes: "" at the cast (most), "later" (on a later turn or a trigger: Spirit
# Guardians, Moonbeam 2014, Spike Growth, a Web set alight), "again" (at the cast, and again on later
# turns while it lasts, with no new slot: Call Lightning, Heat Metal, 2024 Moonbeam) or "special" (only
# in a rare case: Dimension Door into an occupied space, Teleport's mishap). The spell's own, else the
# free rules' by its name (tools/srd_spells.py DAMAGE_WHEN), so D&D Beyond's spells get it too.
# A copy filled from the free rules is read from the file, not from itself: it may be older than a fix
# (2024 Prismatic Spray was "special"; the review of 2026-12-23).
static func damage_when(ch: Dictionary, name: String) -> String:
	for sp in ch.get("spells", []) if ch.get("spells") is Array else []:
		if sp is Dictionary and str(sp.get("name", "")) == name and sp.get("damageWhen") != null and not (str(sp.get("srd", "")) in ["5.1", "5.2"]):
			return str(sp.damageWhen)
	var rules := Edition.of(ch)
	var e := find(name, rules)
	var w := str(e.get("damageWhen", ""))
	# 2014's smite spells (Branding Smite, and D&D Beyond's Searing, Thunderous, Wrathful…) are cast
	# first and add their damage to the next weapon hit; 2024's are cast after the hit (Codex's
	# review, 2026-12-17). 2014's Divine Smite is a feature, not a spell.
	# (Searing Smite is in the free rules of 2024 only: find() gives that one, which isn't this one.)
	if (w == "" or str(e.get("edition", "")) != rules) and rules == "2014" and name.to_lower().contains("smite") and name.to_lower() != "divine smite":
		return "later"
	return w

# What a spell's damage again ("again") takes of your turn, by its text (Duet's SRD gaps, 2026-12-20,
# #5): SRD 5.1 "your action" / "a bonus action", SRD 5.2 "a Magic action" / "a Bonus Action", the same
# in both years. Not here: Wall of Fire, Insect Plague and 2024 Moonbeam, whose damage a creature sets
# off (its move, its turn's end), nothing of yours.
const AGAIN_COST := {"Call Lightning": "action", "Heat Metal": "bonus", "Vampiric Touch": "action", "Flame Blade": "action", "Sunbeam": "action", "Conjure Fey": "bonus"}

# "On your later turns" (Heat Metal, Arcane Hand: both years) isn't the turn it was cast on, though the bonus action is
# still free then. Not 2014's Arcane Sword: "on each of your turns".
const LATER_ONLY := {"Heat Metal": "", "Arcane Hand": "", "Arcane Sword": "2024", "Conjure Fey": "2024"}

static func later_only(ch: Dictionary, name: String) -> bool:
	for sp in U.ag(ch, "spells"):
		if sp is Dictionary and str(sp.get("name", "")) == name and sp.has("againCost"):  # the wizard's: "again on later turns"
			return str(sp.get("damageWhen", "")) == "again"
	return str(LATER_ONLY.get(called(name), "-")) in ["", Edition.of(ch)]

# Their area isn't one shape to place (ten cubes, a wall's line or ring): the caster ticks who's in it as it's cast
# (ui/sheet.gd _cast), when it hurts then. SRD 5.1 and 5.2.
const TICKED := ["Fire Storm", "Blade Barrier", "Wall of Fire", "Wall of Ice", "Wall of Thorns", "Tsunami"]

# "action", "bonus" or "" (nothing, or not a spell whose damage comes again). Flame Blade's comes only so: its
# cast makes the blade, and each attack with it is an action.
static func again_cost(ch: Dictionary, name: String) -> String:
	for sp in ch.get("spells", []) if ch.get("spells") is Array else []:
		if sp is Dictionary and str(sp.get("name", "")) == name and sp.has("againCost"):  # the wizard's (core/fill_in.gd)
			return str(sp.againCost) if damage_when(ch, name) in ["later", "again"] else ""
	return str(AGAIN_COST.get(name, "")) if damage_when(ch, name) in ["later", "again"] else ""

# Damage that may be your doing or not, asked on your own turn (ui/sheet.gd roll_later): who it is and what it
# takes of your turn. Dragon's Breath: "the target can take a Magic action" (SRD 5.2); Flaming Sphere: your bonus
# action moves it into someone, or a creature ended its turn within 5 ft of it (both years).
const WHOSE := {
	"Dragon's Breath": {"ask": "who breathes?", "you": "You", "other": "Another creature", "cost": "action", "hint": "It takes a Magic action of the one who breathes."},
	"Flaming Sphere": {"ask": "what happened?", "you": "You rammed it", "other": "It ended its turn beside it", "cost": "bonus", "hint": "Moving the sphere takes your bonus action."}}

# What follows a spell's damage, for the player and the DM's card, 80 letters at most (ui/hit_card.gd); dc: the
# caster's. "" for most. SRD 5.1 and 5.2: Heat Metal; SRD 5.2: Shining Smite.
static func then_of(ch: Dictionary, name: String, dc: int) -> String:
	match called(name):
		"Heat Metal":
			return "DC %d CON save or drop it; if held: disadvantage (attacks, checks) for a round" % dc
		"Shining Smite":
			return "attacks on it have advantage, and being Invisible doesn't help it" if Edition.of(ch) == "2024" else ""
	return ""

# The mark a spell with no save and no roll of its own leaves on who it hits, for the DM's card (ui/hit_card.gd
# _conds_put), {} for most. SRD 5.2: Shining Smite, "attack rolls against it have Advantage, and it can't benefit
# from the Invisible condition", till its concentration ends.
static func leaves(ch: Dictionary, name: String) -> Dictionary:
	return {"mark": "Outlined", "conc": true} if called(name) == "Shining Smite" and Edition.of(ch) == "2024" else {}

# Spells a higher slot frees from concentration, and how long they last then: [[from slot, how long], …]
# (Duet's night list, 2026-12-23; Major Image found beside it). SRD 5.1 and 5.2.
const NO_CONC := {
	"Bestow Curse": {"2014": [[5, "8 hours"], [7, "24 hours"], [9, "until it's dispelled"]], "2024": [[5, "8 hours"], [7, "24 hours"], [9, "until it's dispelled"]]},
	"Major Image": {"2014": [[6, "until it's dispelled"]], "2024": [[4, "until it's dispelled"]]}}

# How long a spell cast with a slot of level lv lasts without concentration, "" when it needs it as always.
static func no_conc(ch: Dictionary, name: String, lv: int) -> String:
	var out := ""
	for x in NO_CONC.get(name, {}).get(Edition.of(ch), []):
		if lv >= int(x[0]):
			out = str(x[1])
	return out

# Prismatic Spray's rays by their d8 (both years; Duet, 2026-12-23): a damage type, or a condition on a
# failed save with what follows it. An 8 is two rays (ui/sheet.gd _prismatic).
const RAYS := {1: ["Red", "fire"], 2: ["Orange", "acid"], 3: ["Yellow", "lightning"], 4: ["Green", "poison"], 5: ["Blue", "cold"],
	6: ["Indigo", "", "Restrained", "Indigo: a CON save at the end of each of its turns; three made end it, three failed turn it to stone."],
	7: ["Violet", "", "Blinded", "Violet: a WIS save at the start of the caster's next turn; made, it can see again; failed, it's gone to another plane."]}

# Prismatic Wall's layers that deal damage: which one, asked as it's rolled (ui/sheet.gd roll_later).
const LAYERS := {"Prismatic Wall": ["fire", "acid", "lightning", "poison", "cold"]}

# The save a spell's damage or fall asks for, where a sheet's own copy may name another of its saves
# (both years, SRD 5.1 and 5.2; the review of 2026-12-23): Earthquake's CON is for concentration only,
# Prismatic Wall's for being near it, Symbol's INT for its Insanity. Put on by core/engine.gd.
# Gaseous Form has none: "a willing creature" (its CON is a save the cloud has advantage on).
const SAVES := {"Earthquake": "dex", "Prismatic Wall": "dex", "Symbol": "con", "Gaseous Form": null}

# A save DC the spell says itself (both years: "make a DC 15 Intelligence saving throw", the caster's own save).
const DCS := {"Contact Other Plane": 15}

# No attack roll at the cast, whatever the sheet's own copy says: 2014's Dispel Evil and Good has one in Dismissal,
# a later action.
const NO_ATTACK := ["Dispel Evil and Good"]

# "Make a melee spell attack" from afar, both years: a PDF's sheet has only a "+7" and the range, taken for a ranged one
# (core/import_pdf.gd). Put right by core/engine.gd, for the characters brought in before too.
const MELEE_FAR := ["Spiritual Weapon", "Arcane Sword", "Arcane Hand", "Conjure Fey"]

# Later damage with an attack roll in place of a save, by the rules year (ui/sheet.gd roll_later): 2014's Faithful
# Hound, "The hound's attack bonus is equal to your spellcasting ability modifier + your proficiency bonus".
const BITES := {"Faithful Hound": "2014"}

# A save made halves its damage: "half as much", as the spell's words have it (2024's Prismatic Wall and
# Spray: "Half as much damage").
# Vitriolic Sphere: "half the initial damage"; Control Water's whirlpool: "takes half damage". Not Storm of
# Vengeance's thunder: its "half as much" is the lightning's (SECOND).
# One the wizard brought in says it itself (core/fill_in.gd `onSave`), whatever its words.
static func half(sp: Dictionary) -> bool:
	if sp.has("onSave"):
		return str(sp.onSave) == "half"
	if str(sp.get("name", "")) == "Storm of Vengeance":
		return false
	var d := str(sp.get("description", "")).to_lower()
	return ["half as much", "half the initial damage", "takes half damage"].any(func(w): return d.contains(w))

# Damage that comes after the cast's and isn't the same (damageWhen "again"; found beside Duet's list of
# 2026-12-23: only the first was rolled), by the rules year ("both": SRD 5.1 and 5.2 alike). What's left out
# is as the cast's.
#   dice, type; up: more dice for each slot level above the spell's; save ("": none); half: a save made halves it
#   say: when it comes; then: what the creature does after, for the player and the DM
#   once: over when it's rolled; now: right after the attack (Ice Knife's burst)
#   turns: {the caster's turn, the casting's the first: what comes on it}, the last one for the turns after too
const SECOND := {
	"Acid Arrow": {"both": {"dice": "2d4", "up": "1d4", "save": "", "once": true, "say": "at the end of its next turn, if the arrow hit"}},
	"Ice Knife": {"2024": {"dice": "2d6", "type": "cold", "up": "1d6", "save": "dex", "half": false, "once": true, "now": true,
		"say": "as the shard bursts, hit or miss: the target and each creature within 5 ft of it"}},
	"Phantasmal Killer": {"2024": {"half": false, "say": "when it fails its save at the end of its turn", "then": "a save made ends the spell"}},
	"Searing Smite": {"2024": {"save": "", "say": "at the start of each of its turns", "then": "then a CON save: made, the fire is out"}},
	"Storm of Vengeance": {
		"2014": {"say": "on each of your turns, by the turn", "turns": {
			2: {"dice": "1d6", "type": "acid", "save": ""}, 3: {"dice": "10d6", "type": "lightning", "save": "dex", "half": true, "say": "six bolts, one each"},
			4: {"dice": "2d6", "type": "bludgeoning", "save": ""}, 5: {"dice": "1d6", "type": "cold", "save": ""}}},
		"2024": {"say": "on each of your turns, by the turn", "turns": {
			2: {"dice": "4d6", "type": "acid", "save": ""}, 3: {"dice": "10d6", "type": "lightning", "save": "dex", "half": true, "say": "six bolts, one each"},
			4: {"dice": "2d6", "type": "bludgeoning", "save": ""}, 5: {"dice": "1d6", "type": "cold", "save": ""}}}},
	"Tsunami": {"2024": {"half": false, "say": "as the wall moves on each of your turns, 1d10 less each time", "turns": {
		2: {"dice": "5d10"}, 3: {"dice": "4d10"}, 4: {"dice": "3d10"}, 5: {"dice": "2d10"}, 6: {"dice": "1d10"}}}},
	"Vitriolic Sphere": {"2024": {"dice": "5d4", "save": "", "once": true, "say": "at the end of its next turn, for each that failed the save"}},
	# Its one save is as it appears; after that "deals 5d8 fire damage to each creature that ends its turn within 10 feet
	# of that side or inside the wall" (both years; the read of 2026-12-25: it asked a save for half each time).
	"Wall of Fire": {"both": {"save": "", "say": "to one that ends its turn in the wall or within 10 ft of the side you picked, or enters the wall"}},
	"Wall of Ice": {"both": {"dice": "5d6", "up": "1d6", "save": "con", "say": "when a creature goes through the cold air a broken piece leaves"}},
	"Wall of Thorns": {"both": {"dice": "7d8", "type": "slashing", "up": "1d8", "say": "when a creature enters the wall or ends its turn there"}},
	"Weird": {"2024": {"dice": "5d10", "half": false, "say": "when it fails its save at the end of its turn", "then": "a save made ends the spell for it"}},
}

static func _second(ch: Dictionary, name: String) -> Dictionary:
	if damage_when(ch, name) != "again":
		return {}
	# By the year the free rules' copy is from: a 2014 sheet's Vitriolic Sphere is only in 2024's.
	var e := find(name, Edition.of(ch))
	var x: Dictionary = SECOND.get(str(e.get("name", name)), {})
	return x.get("both", x.get(str(e.get("edition", "")), {}))

# Which of the caster's turns there's something for ({} when it's the same on each).
static func turns_of(ch: Dictionary, name: String) -> Dictionary:
	return _second(ch, name).get("turns", {})

# The damage that comes after the cast's, for a slot of level lv: SECOND's, its dice worked out; {} when it's
# the cast's own again, or none. turn: which of the caster's turns (turns_of).
static func second_of(ch: Dictionary, name: String, lv: int, turn := 0) -> Dictionary:
	var x := _second(ch, name).duplicate(true)
	if x.is_empty():
		return {}
	var best := 0
	for k in x.get("turns", {}):
		if (int(k) <= turn or best == 0) and int(k) > best:
			best = int(k)
	if best > 0 and turn > 0:  # (0: said at the cast, before it's known which)
		x.merge(x.turns[best], true)
		x.erase("turns")
	var more := lv - int(find(name, Edition.of(ch)).get("level", lv))
	if x.has("up") and more > 0:
		var up := RegEx.create_from_string("^(\\d+)d").search(str(x.up))
		var m := RegEx.create_from_string("^(\\d+)d(\\d+)").search(str(x.dice))
		x["dice"] = "%dd%s" % [int(m.get_string(1)) + more * int(up.get_string(1)), m.get_string(2)]
	return x

# An attack that misses and still deals half its damage (both years: "On a miss, the arrow splashes the target
# with acid for half as much of the initial damage"): the DM's card has it on "It misses".
static func miss_half(ch: Dictionary, name: String) -> bool:
	return splashes(str(find(name, Edition.of(ch)).get("name", "")))

static func splashes(name: String) -> bool:
	return name == "Acid Arrow"

# The most a roll like "8d8" or "4d8+3" can come to.
static func most(dice: String) -> int:
	var n := 0
	for m in RegEx.create_from_string("([+-]?)\\s*(\\d+)(?:d(\\d+))?").search_all(dice):
		n += int(m.get_string(2)) * (int(m.get_string(3)) if m.get_string(3) != "" else 1) * (-1 if m.get_string(1) == "-" else 1)
	return n

# What a healing spell ends as well (SRD 5.1: "also ends blindness, deafness, and any diseases"; SRD 5.2:
# the conditions by name), in core/lay_hands.gd's words. Mass Heal: on each creature it heals.
const ENDS := {
	"Heal": {"2014": ["Blinded", "Deafened", "a disease"], "2024": ["Blinded", "Deafened", "Poisoned"]},
	"Mass Heal": {"2014": ["Blinded", "Deafened", "a disease"], "2024": ["Blinded", "Deafened", "Poisoned"]},
	"Power Word Heal": {"2024": ["Charmed", "Frightened", "Paralyzed", "Poisoned", "Stunned"]}}

static func ends_of(ch: Dictionary, name: String) -> Array:
	var ed := Edition.of(ch)
	return ENDS.get(str(find(name, ed).get("name", name)), {}).get(ed, [])

# The spells that end one thing on who you touch, of your choice (Lesser and Greater Restoration), or the one
# they're for, in core/lay_hands.gd's words (found 2026-12-23: a cast only spent the slot).
const RESTORES := {
	"Lesser Restoration": {"2014": ["Blinded", "Deafened", "Paralyzed", "Poisoned", "a disease"], "2024": ["Blinded", "Deafened", "Paralyzed", "Poisoned"]},
	"Greater Restoration": {
		"2014": ["a level of exhaustion", "Charmed", "Petrified", "a curse", "a lowered ability score", "a lowered hit point maximum"],
		"2024": ["a level of exhaustion", "Charmed", "Petrified", "a curse", "a lowered ability score", "a lowered hit point maximum"]},
	"Protection from Poison": {"2014": ["Poisoned"], "2024": ["Poisoned"]},
	"Remove Curse": {"2014": ["a curse"], "2024": ["a curse"]}}

static func restores_of(ch: Dictionary, name: String) -> Array:
	var ed := Edition.of(ch)
	return RESTORES.get(str(find(name, ed).get("name", name)), {}).get(ed, [])

# Chain Lightning, both years: "Three bolts then leap from that target to as many as three other targets", one
# more for each slot level above the 6th (ui/sheet.gd _cast).
const CHAIN := 3

# How far Produce Flame's fire is hurled (its range is Self: the flame's in your hand).
static func hurl_ft(ch: Dictionary) -> int:
	return 60 if Edition.is_2024(ch) else 30

# 2014's healing spells: "This spell has no effect on undead or constructs" (Cure Wounds to Mass Heal).
static func not_undead(sp: Dictionary) -> bool:
	return RegEx.create_from_string("(?i)no effect on (undead|constructs)").search(str(sp.get("description", ""))) != null

# How many days a spell on the status row (start_later) lasts, by its duration: a long rest ends those
# under a day (core/play.gd). 0: hours or less; -1: until it's dispelled or triggered (Symbol).
static func days_of(ch: Dictionary, name: String) -> int:
	var d := ""
	for sp in ch.get("spells", []) if ch.get("spells") is Array else []:
		if name == "Geas" and sp is Dictionary and str(sp.get("name", "")) == name and int(U.num(sp.get("castAt"))) >= 7:
			return -1 if int(sp.castAt) >= 9 else 365  # both years: a year with a slot of level 7 or 8, 9 until it's ended
		if sp is Dictionary and str(sp.get("name", "")) == name and sp.get("duration") != null:
			d = str(sp.duration).to_lower()
			break
	if d == "":
		d = str(find(name, Edition.of(ch)).get("duration", "")).to_lower()
	if d.contains("dispelled") or d.contains("permanent"):
		return -1
	var m := RegEx.create_from_string("(\\d+)\\s*(day|hour)").search(d)
	if m == null:
		return 0
	return int(m.get_string(1)) if m.get_string(2) == "day" else int(m.get_string(1)) / 24

# A long rest: what's on the status row and over by then goes (Fire Shield, Dream); Geas, Forbiddance,
# Symbol and the like stay for their days, one long rest a day (the review of 2026-12-23: they all went).
static func later_rest(ch: Dictionary) -> void:
	for name in later_on(ch):
		var days := days_of(ch, str(name))
		var e: Dictionary = ch.state.later[name] if ch.state.later[name] is Dictionary else {}
		e["rests"] = int(e.get("rests", 0)) + 1
		ch.state.later[name] = e
		if days >= 0 and int(e.rests) > days:
			end_later(ch, str(name))
	if later_on(ch).is_empty():
		_st(ch).erase("later")

# A spell that waits and grows: Delayed Blast Fireball, +1d6 at the end of each of the caster's turns (both
# years), going off when the spell ends (Duet, 2026-12-23). state.grown {turn's key: true}: the turns
# that ended in a fight while it waited, so the DM's Undo of a Next takes one off again.
const GROWS := {"Delayed Blast Fireball": 6}

static func grow_turn(ch: Dictionary, key: String, over: bool) -> bool:
	var g = _st(ch).get("grown")
	var spell := str(_st(ch).get("concentration")) if _st(ch).get("concentration") != null else ""
	if over and (GROWS.has(spell) or not turns_of(ch, spell).is_empty()):  # (Storm of Vengeance: which turn it's on)
		if not (g is Dictionary):
			g = {}
			ch.state["grown"] = g
		if not g.has(key):
			g[key] = true
			return true
	elif not over and g is Dictionary and g.has(key):
		g.erase(key)
		return true
	return false

static func grown(ch: Dictionary) -> int:
	var g = _st(ch).get("grown")
	return mini(10, g.size()) if g is Dictionary else 0  # a minute at most

# "12d6" and two turns waited: "14d6".
static func grown_dice(name: String, dice: String, turns: int) -> String:
	var m := RegEx.create_from_string("^(\\d+)d(\\d+)").search(dice)
	if m == null or not GROWS.has(name) or m.get_string(2) != str(GROWS[name]):
		return dice
	return "%dd%s" % [int(m.get_string(1)) + turns, m.get_string(2)] + dice.substr(m.get_end())

# A spell's second damage part, of another type, rolled with the first and sent beside it (Ice Storm's
# 4d6 cold with its bludgeoning, Flame Strike's radiant, Meteor Swarm's bludgeoning; Duet's SRD gaps,
# 2026-12-20, #7: only the first was rolled): {dice, type, scaling, steps}, or {} for one part. The
# sheet's own (damage.plus, filled from the free rules), else the free rules' by the spell's name when
# the sheet's one part is one of their two (D&D Beyond's spells bring their first damage only).
static func plus_of(ch: Dictionary, sp: Dictionary) -> Dictionary:
	var dm = sp.get("damage")
	if not (dm is Dictionary):
		return {}
	if dm.get("plus") is Dictionary:
		return dm.plus
	var e = find(str(sp.get("name", "")), Edition.of(ch)).get("damage")
	if not (e is Dictionary) or not (e.get("plus") is Dictionary):
		return {}
	var ty := str(dm.get("type", "")).to_lower()
	if ty == str(e.get("type", "")).to_lower():
		return e.plus
	if ty == str(e.plus.get("type", "")).to_lower():
		var first: Dictionary = (e as Dictionary).duplicate(true)
		first.erase("plus")
		return first
	return {}

# A spell with no text of its own (a PDF import's, or none at all).
# After the rules edition changed (core/edition.gd set_own): the spells filled from the free
# rules take the new edition's text and in-app rules. What the import gave (the PDF's numbers,
# D&D Beyond's own text) stays; only what fill() wrote from SRD 5.1 or 5.2 goes and comes back.
# The numbers fill() copied (school, dice, attack, save, ritual, concentration) go too when they're
# the old edition's own (74 of the 317 spells in both differ: Cure Wounds 1d8 → 2d8); numbers the
# PDF gave that differ from it stay.
static func refill(ch: Dictionary) -> int:
	for sp in (ch.get("spells") if ch.get("spells") is Array else []):
		if sp is Dictionary and str(sp.get("srd", "")) in ["5.1", "5.2"]:
			var was := find(str(sp.get("name", "")), "2024" if str(sp.srd) == "5.2" else "2014")
			for k in ["school", "damage", "healing", "attack", "save", "ritual", "concentration"]:
				if sp.get(k) != null and was.get(k) != null and JSON.stringify(sp[k]) == JSON.stringify(was[k]):
					sp.erase(k)
			for k in ["description", "srd", "rider", "inApp", "damageWhen"]:
				sp.erase(k)
	return fill(ch)

# The spells filled from the free rules follow the edition in force (Edition.of: a DM's table may
# set it while the device is there, core/table_net.gd _sync_edition): refilled when they don't.
# True when it changed something.
# Also when the app's own data for one of them was put right since (Duet, 2026-12-23: a character made
# before kept the old Dissonant Whispers, with no dice for a higher slot): only that spell filled again.
# Its damage too when it was wrong and only the numbers changed: only the old ones, so what a player or
# the wizard put there stays (the review of 2026-12-23).
# (By its dice, or its type: 2024 Wall of Thorns pierces as it appears.)
const WAS := {"Prismatic Spray": ["dice", "1d8"], "Wall of Thorns": ["type", "slashing"], "Heroes' Feast": ["dice", "2d10"]}
# The casting times (2024) and saves that were wrong, right in the app's data since 2026-12-25: a character made in
# the app has the old ones. An import's, or another time put there since, stays.
const WAS_TIME := {"1 minute": ["Clairvoyance", "Contingency", "Control Weather", "Fabricate", "Hallucinatory Terrain", "Heroes' Feast", "Legend Lore", "Mirage Arcane",
		"Planar Ally", "Private Sanctum", "Scrying"], "1 hour": ["Awaken", "Hallow", "Plant Growth", "Simulacrum"]}
const WAS_SAVE := {"Heroes' Feast": ["5.1", "wis"], "Gaseous Form": ["", "con"]}

static func follow(ch: Dictionary) -> bool:
	var rules := Edition.of(ch)
	var old := false
	for sp in (ch.get("spells") if ch.get("spells") is Array else []):
		if not (sp is Dictionary) or not (str(sp.get("srd", "")) in ["5.1", "5.2"]):
			continue
		var e := find(str(sp.get("name", "")), rules)
		if str(e.get("srd", sp.srd)) != str(sp.srd):
			refill(ch)
			return true
		if e.is_empty():
			continue
		var n := str(e.get("name", ""))
		if str(U.dg(ch, "meta").get("source", "")) == "made":
			if str(sp.srd) == "5.2" and n in WAS_TIME.get(str(sp.get("castingTime", "")), []):
				sp["castingTime"] = e.castingTime
				old = true
			if WAS_SAVE.has(n) and str(WAS_SAVE[n][0]) in ["", str(sp.srd)] and str(U.orv(sp.get("save"), "")) == str(WAS_SAVE[n][1]):
				sp["save"] = null
				old = true
		if WAS.has(str(sp.get("name", ""))) and str(sp.srd) == "5.2" and str(U.orv(U.dg(sp, "damage").get(str(WAS[str(sp.name)][0])), "")).to_lower() == str(WAS[str(sp.name)][1]):
			sp["damage"] = e.get("damage")
			sp.erase("damageWhen")
			old = true
		if not str(sp.get("description", "")).ends_with(str(e.description)) or ["damage", "healing"].any(func(k): return sp.get(k) == null and e.get(k) != null):
			sp.erase("description")
			sp.erase("damageWhen")
			old = true
	if old:
		fill(ch)
	return old

static func needs(sp: Dictionary) -> bool:
	var d := str(sp.get("description", "") if sp.get("description") != null else "")
	return d.strip_edges() == "" or d.contains(PDF_NO_TEXT)

# What the free rules call a spell: D&D Beyond's "Tasha's Hideous Laughter" is their "Hideous Laughter", its
# "Bigby's Hand" their "Arcane Hand". The app's own tables go by these names (data/in_app.json, SUMMONS,
# core/save_edge.gd KINDS), so an imported caster's must be turned into them first (the third review of
# 2026-12-23: nothing of Hideous Laughter reached the DM). One they haven't got keeps its own.
static var _called := {}

static func called(name: String) -> String:
	if not name.replace("’", "'").contains("'s "):
		return name
	if not _called.has(name):
		_called[name] = str(find(name, "2014").get("name", name))
	return _called[name]

# The free rules' spell for a name ({} when they haven't got it), from the edition asked first.
static func find(name: String, rules: String) -> Dictionary:
	var key := name.strip_edges().to_lower().replace("’", "'")
	var keys := [key]
	# "Someone's Spell" → "Spell" (the SRD drops the names of wizards it doesn't own).
	var m := RegEx.create_from_string("^[a-z]+'s (.+)$").search(key)
	if m != null:
		keys.append(m.get_string(1))
		if ALIASES.has(m.get_string(1)):
			keys.append(ALIASES[m.get_string(1)])
	var order := ["2024", "2014"] if rules == "2024" else ["2014", "2024"]
	for ed in order:
		var book: Dictionary = data().get(ed, {})
		for k in keys:
			if book.has(k):
				var e: Dictionary = (book[k] as Dictionary).duplicate(true)
				e["srd"] = "5.2" if ed == "2024" else "5.1"
				e["edition"] = ed
				return e
	return {}

static func fill(ch: Dictionary) -> int:
	var spells = ch.get("spells")
	if not (spells is Array):
		return 0
	# A character's typed-in spells this device's file hasn't got (it came from another device):
	# into the file, so this device's other characters get them too.
	if spells.any(func(sp): return sp is Dictionary and str(sp.get("srd", "")) == "mine"):
		var have := mine()
		for sp in spells:
			# (Or the wizard filled it in again since: core/fill_in.gd, fill.t.)
			if sp is Dictionary and str(sp.get("srd", "")) == "mine" and (not have.has(str(sp.get("name", "")).to_lower()) \
					or int(U.num(U.dg(sp, "fill").get("t", 0))) > int(U.num(U.dg(have, str(sp.get("name", "")).to_lower()).get("t", 0)))):
				save_mine(entry_of(sp))
	# Spells marked as not in the free rules: what the player typed for them on this device.
	var n0 := 0
	if spells.any(func(sp): return sp is Dictionary and str(sp.get("srd", "-")) == ""):
		var my := mine()
		for sp in spells:
			if sp is Dictionary and str(sp.get("srd", "-")) == "" and my.has(str(sp.get("name", "")).to_lower()):
				apply_mine(sp, my[str(sp.name).to_lower()])
				n0 += 1
	if not spells.any(func(sp): return sp is Dictionary and needs(sp)):
		return n0  # nothing else to do: the file isn't even read
	var rules := Edition.of(ch)
	var n := n0
	var my := {}
	for sp in spells:
		if not (sp is Dictionary) or not needs(sp):
			continue
		n += 1
		var e := find(str(sp.get("name", "")), rules)
		if e.is_empty():
			if my.is_empty():
				my = mine()
			if my.has(str(sp.get("name", "")).to_lower()):
				apply_mine(sp, my[str(sp.name).to_lower()])
				continue
			sp["description"] = "<p>%s</p>" % NOT_FREE
			sp["srd"] = ""
			continue
		var other := str(e.edition) != (rules if rules in ["2014", "2024"] else "2014")
		sp["description"] = ("<p><em>From the %s free rules: your sheet's rules have no text for it.</em></p>" % e.edition if other else "") + str(e.description)
		sp["srd"] = e.srd
		for k in ["school", "damage", "healing", "attack", "save", "rider", "inApp", "damageWhen"]:
			if sp.get(k) == null and e.get(k) != null:
				sp[k] = e[k]
		# A ritual or concentration the PDF didn't mark.
		if e.get("ritual", false):
			sp["ritual"] = true
		if e.get("concentration", false):
			sp["concentration"] = true
		var dm = sp.get("damage")
		if dm is Dictionary and dm.get("scaling") == null and e.get("damage") is Dictionary and str(e.damage.get("type", "")) == str(dm.get("type", "")).to_lower():
			# The PDF's cantrip damage (from its attacks) is today's dice: the free rules say how it grows.
			dm["scaling"] = e.damage.get("scaling")
			dm["steps"] = (e.damage.get("steps", []) as Array).duplicate(true)
			if e.damage.get("slots") is Dictionary:
				dm["slots"] = (e.damage.slots as Dictionary).duplicate()
	return n

# Damage dice with a slot of level lv: a slot-level step adds its dice per level above the spell's.
static func dice_at(sp: Dictionary, base: String, lv: int) -> String:
	var dm := U.dg(sp, "damage")
	var steps: Array = U.ag(dm, "steps")
	var up := lv - int(U.num(sp.get("level")))
	# The free rules' dice at each slot, when a level up doesn't add the same dice (core/srd_spells.gd).
	var slots = dm.get("slots")
	if up > 0 and slots is Dictionary and slots.has(str(lv)):
		var bm := RegEx.create_from_string("^\\d+d\\d+").search(base)
		return str(slots[str(lv)]) + (base.substr(bm.get_end()) if bm != null else "")
	if up <= 0 or steps.is_empty() or str(dm.get("scaling", "")) != "slot-level":
		return base
	var re := RegEx.create_from_string("^(\\d+)d(\\d+)")
	var b := re.search(base)
	var st := re.search(str(steps[0].get("dice", "")))
	if b == null or st == null or b.get_string(2) != st.get_string(2) or int(U.num(steps[0].get("level"))) != 1:
		return base
	return "%dd%s" % [int(b.get_string(1)) + up * int(st.get_string(1)), b.get_string(2)] + base.substr(b.get_end())

# Spells whose higher slots add darts or rays, each with its own roll: [count at the spell's level, word].
const MULTI := {"Magic Missile": [3, "darts"], "Scorching Ray": [3, "rays"]}

static func darts(sp: Dictionary, lv: int) -> int:
	var m = MULTI.get(str(sp.get("name", "")), [1, ""])
	return int(m[0]) + maxi(0, lv - int(U.num(sp.get("level"))))
