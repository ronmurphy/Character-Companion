# What the app does when a spell is used, beyond its roll, from data/in_app.json (the user's idea,
# 2026-12-09: "a Spell section, name Misty Step, effect inApp Move … read in the load of the app,
# and when the player or dm uses misty step, it's checked against the loaded file"). The file only
# names verbs; what each verb does is the app's own code:
#   teleport {ft}: your token to a square within ft on the map, no movement spent (Misty Step: 30).
#     The sheet's cast starts it (ui/sheet.gd _cast, TableNet.start_jump); the map lights the
#     squares (ui/map_view.gd _draw_reach, ui/table_map.gd _start).
#   buff {who, up, mods, adv, dis, bless, haste, lethargy, against, cond, breaks, pick, choose, temp_turn, temp_ends, hp_turn (hit points back as each turn starts), temp, temp_up, instant, kinds,
#     hp_up, until_turn, text; "2014" / "2024": what that year says instead}: what the spell does to its targets,
#     on their sheets while it lasts (core/item_play.gd, the Status card's SPELLS ON YOU; the user,
#     2026-12-13: "the in app tag system works for items and such having its effects applied").
#     The caster picks who ("Who is it for?", up to who, and up more a slot level above), a damage
#     type (pick) or a form (choose; null: that one puts nothing on anybody); each target's own device builds it from
#     its own rules year. of: something else picked, said in the text's %s (2024's Guidance: a skill; its Resistance: a
#     damage type; core/item_play.gd chosen). d4: 1d4 on one roll of these kinds, and it ends (2014's: core/again.gd).
#     ask, hint: the words of that question. only: the one rules year it's for (2024's Thaumaturgy).
#   steed {forms (2014: a beast's stat block), looks and block (2024: the Otherworldly Steed), types}:
#     the caster's steed on the map beside them, to ride or send in (core/steed.gd).
#   save_cond {pool, pool_up, unmoved, area, wake (2014's Sleep: core/hp_pool.gd), cond: [conditions], choose: [the caster picks one] (or {name: {cond or fail, note}}: 2014 Contagion's diseases), note, turns, up; "2014" / "2024": what
#     that year says instead}: on the creature it's aimed at when it fails the spell's save (Hold
#     Person: Paralyzed): the DM's card rolls the save and puts the condition on its turn-order entry;
#     the caster's concentration ending takes it off, or turns: after that many of its own turns
#     (2024's Color Spray, which isn't concentration). up: one more creature for each slot level above
#     the spell's (Hold Person with a 4th-level slot: three), each picked and saving on its own
#     (ui/sheet.gd _aim_more). many: that many at the spell's own level (Bane: three). stays: of its conditions, those that don't end with the spell (Earthquake's
#     Prone: it gets up on its turn). fail: what a failed save does in words, when it's no condition of
#     the rules (2024 Phantasmal Force), on the DM's card; fails: the caster picks one of these (Bestow Curse). An area's spell is placed on the map and goes to
#     each creature in it, a player's save on their own device (ui/sheet.gd _send_area). one: one creature's,
#     whatever size it names. pick: "of your choice" (2024 Sleep): allies start left out. not_me: not the
#     caster (2024 Entangle). breaks: a failure ends its concentration too, shakes: a CON save of its own for that
#     (Sleet Storm, 2024 and 2014). at_turn: it's for one who starts their turn there (Web), so a player is asked
#     then, and a creature's on the DM's device (core/table_net.gd _zones). later: only with the damage that comes later (2014 Black Tentacles); again: with it as well as
#     at the cast (Sunbeam). mark: what the rolls after it read on the creature (Guiding Bolt "Guiding", Faerie Fire
#     "Outlined", Bane "Baned": core/fight.gd mast_put). till: "end", a condition that lasts until the end of the
#     caster's next turn (2024 Ray of Sickness); an older app goes by its turns. A spell with an attack: on its hit (2024 Ray of Sickness). cond_all: immune to the first of its conditions, none of them (Hypnotic Pattern).
#     resave: the same save as each of its turns ends (Hold Person). three {ab, then}: that save till three are made (over) or
#     three failed (then: ["Petrified"], or it stays: Contagion). hurt: "adv", "plain" or "ours" (core/turn_due.gd OURS), a save each time it takes damage.
#     For a player it's cast on (core/monster_saves.gd spell): unseen: it saves again only as a turn of its own ends out
#     of the caster's sight (Fear); you: what it does besides its conditions, in words for them.
# Read once, at the first ask (Reload on the DM's monsters reads it again). A name matches in any case.
# The app's own file is built in; the DM's or player's own, in_app.json beside their monsters.json
# (the user, 2026-12-09: "we already have a outside file that is read in, the monsters.json, we
# should keep in_app.json file with that one"), adds to it: the same name replaces the app's. That
# one is for homebrew and what the free rules haven't got, which the public app can't carry.
extends RefCounted

const FILE := "res://data/in_app.json"
const VERBS := ["teleport", "extra", "instead", "buff", "save_cond", "steed"]
const U := preload("res://core/util.gd")
const Monsters := preload("res://core/monsters.gd")
const SrdSpells := preload("res://core/srd_spells.gd")

static var _data := {}
static var _shown := {}  # a lower-case name → as the file writes it
static var dir := ""  # tests: their own folder

static func my_file() -> String:
	return (dir if dir != "" else Monsters.my_dir()).path_join("in_app.json")

# Read the files again at the next ask. Not reload(): that name is Godot's own Script.reload(),
# which recompiled the script instead (found 2026-12-09).
static func forget() -> void:
	_data = {}
	_shown = {}

static func data() -> Dictionary:
	if _data.is_empty():
		_data = Dictionary()
		_data["spells"] = Dictionary()
		_add(JSON.parse_string(FileAccess.get_file_as_string(FILE)) if FileAccess.file_exists(FILE) else null)
		if FileAccess.file_exists(my_file()):
			_add(JSON.parse_string(FileAccess.get_file_as_string(my_file())))
	return _data

static func _add(d) -> void:
	if not (d is Dictionary):
		return
	for sec in d:
		if not (d[sec] is Dictionary) or str(sec).begins_with("_"):
			continue
		if not _data.has(sec):
			_data[sec] = Dictionary()
		var by: Dictionary = _data[sec]
		for n in d[sec]:
			if d[sec][n] is Array:
				_shown[str(n).strip_edges().to_lower().replace("’", "'")] = str(n).strip_edges()
				by[str(n).strip_edges().to_lower().replace("’", "'")] = (d[sec][n] as Array).filter(func(s): return s is Dictionary and str(s.get("do", "")) in VERBS)
		_data[sec] = by

# A spell's steps ([] when the file has none for it): by its own name, else by what the free rules call it
# (D&D Beyond's "Evard's Black Tentacles").
static func steps(section: String, name: String) -> Array:
	var by: Dictionary = data().get(section, {})
	var key := name.strip_edges().to_lower().replace("’", "'")
	if section == "spells" and not by.has(key):
		key = SrdSpells.called(name.strip_edges()).to_lower()
	return by.get(key, [])

# A monster's attack's damage that counts only sometimes (ui/dm_card.gd dmg_now): its own tags
# (the data's "in_app", made by tools/srd_monsters.py from the rule's words; never shown in the stat
# block), then the DM's in_app.json "monsters" section, "Goblin Warrior: Scimitar": [steps].
#   extra {dice, type, if, size?}: added when "if" holds; instead {…}: in place of its first damage.
#   if: advantage (the roll had it), bloodied (the monster at half its HP or less), target_bloodied,
#   target_grappled, charge (it moved "ft" or more straight at the target: the DM says).
static func monster_steps(st: Dictionary, a: Dictionary) -> Array:
	var own: Array = (a.get("in_app", []) as Array).filter(func(s): return s is Dictionary and str(s.get("do", "")) in VERBS) if a.get("in_app") is Array else []
	return own + steps("monsters", "%s: %s" % [str(st.get("name", "")), str(a.get("name", ""))])

# What a spell does to its targets for a rules year ({} when it does nothing the app counts): the
# buff step with the year's own fields over it, "2014" and "2024" left out.
static func buff_of(name: String, year: String) -> Dictionary:
	for s in steps("spells", name):
		if str(s.do) == "buff" and str(s.get("only", year)) == year:
			var out: Dictionary = (s as Dictionary).duplicate(true)
			var own = out.get("2024" if year == "2024" else "2014")
			out.erase("2014")
			out.erase("2024")
			if own is Dictionary:
				out.merge(own, true)
			return out
	return {}

# Find Steed's step for a rules year ({}: none): its forms or looks, types, the 2024 block.
static func steed_of(name: String, year: String) -> Dictionary:
	for s in steps("spells", name):
		if str(s.do) == "steed":
			var out: Dictionary = (s as Dictionary).duplicate(true)
			var own = out.get("2024" if year == "2024" else "2014")
			out.erase("2014")
			out.erase("2024")
			if own is Dictionary:
				out.merge(own, true)
			return out
	return {}

# A spell's condition on a failed save for a rules year ({} when it has none): the save_cond step
# with the year's own fields over it, "2014" and "2024" left out, as buff_of. A year that puts no
# condition on gets {}: 2014's Sleep and Color Spray have no save (a pool of hit points), and 2014's
# Stinking Cloud only takes the turn's action (Duet's SRD gaps, 2026-12-20, #1).
static func save_cond_of(name: String, year: String) -> Dictionary:
	for s in steps("spells", name):
		if str(s.do) == "save_cond":
			var out: Dictionary = (s as Dictionary).duplicate(true)
			var own = out.get("2024" if year == "2024" else "2014")
			out.erase("2014")
			out.erase("2024")
			if own is Dictionary:
				out.merge(own, true)
			if not (out.get("cond") is Array and (out.cond as Array).size()) and not (out.get("choose") is Array or out.get("choose") is Dictionary) and str(out.get("fail", "")) == "":
				return {}
			return out
	return {}

# The same for the spell itself: its own (an item's power, core/item_spells.gd; one the wizard brought in, core/fill_in.gd
# `sc`), else by its name.
static func save_cond_in(sp: Dictionary, year: String) -> Dictionary:
	return (sp.sc as Dictionary).duplicate(true) if sp.get("sc") is Dictionary else save_cond_of(str(sp.get("name", "")), year)

# How far a spell teleports you, its own (core/fill_in.gd `jump`) else by its name; and where to.
static func teleport_in(sp: Dictionary) -> int:
	return int(U.num(sp.jump)) if sp.has("jump") else teleport_ft(str(sp.get("name", "")))

static func teleport_where(sp: Dictionary) -> String:
	return str(sp.get("jumpTo", "you can see")) if sp.has("jump") else teleport_to(str(sp.get("name", "")))

# How far a spell teleports you, in feet (0: it doesn't).
static func teleport_ft(name: String) -> int:
	for s in steps("spells", name):
		if str(s.do) == "teleport":
			return int(s.get("ft", 0))
	return 0

# Where to, away from a map: "you can see", or the spell's own (Dimension Door needs no sight).
static func teleport_to(name: String) -> String:
	for s in steps("spells", name):
		if str(s.do) == "teleport":
			return str(s.get("to", "you can see"))
	return "you can see"

# Whether a teleport that goes there (teleport_to, teleport_where) needs its square seen: core/landing.gd.
static func needs_sight(where: String) -> bool:
	return where == "you can see"

# The teleport spells a stat block names (a monster's Spellcasting: an archmage's misty step), for
# the DM's token menu: [{name, ft}], in the file's order.
static func teleports_in(block: Dictionary) -> Array:
	var txt := JSON.stringify(block).to_lower()
	var out := []
	for n in (data().get("spells", {}) as Dictionary):
		var ft := teleport_ft(str(n))
		if ft > 0 and RegEx.create_from_string("\\b%s\\b" % str(n)).search(txt) != null:
			out.append({"name": str(_shown.get(n, n)), "ft": ft})
	return out

# The spells of a stat block that ask a player for a save the app can go on with (core/monster_saves.gd spell), for the DM's
# Call a save: [{name, dc, lv: the level it's cast at, 0 where it isn't said}], in the file's order. Only where the block
# casts (its Spellcasting, "the dragon casts Fear"): a Sleep Breath is no spell.
static func save_spells_in(block: Dictionary, year: String) -> Array:
	var parts := []
	for sec in ["traits", "actions", "bonus", "reactions", "legendary"]:
		for a in block.get(sec, []) if block.get(sec) is Array else []:
			var d := str(a.get("desc", "")).replace("’", "'") if a is Dictionary else ""
			var m := RegEx.create_from_string("spell save DC (\\d+)").search(d)
			if m != null or RegEx.create_from_string("(?i)\\bcasts? ").search(d) != null:
				parts.append({"d": d, "dc": int(m.get_string(1)) if m != null else 0})
	var dcs: Array = parts.map(func(p): return p.dc).filter(func(n): return n > 0)
	var out := []
	for n in (data().get("spells", {}) as Dictionary) if dcs.size() else []:
		if load("res://core/monster_saves.gd").spell(str(n), year).is_empty():
			continue
		for p in parts:
			var m := RegEx.create_from_string("(?i)%s%s\\b(?: \\(level (\\d+))?" % ["\\b" if p.dc > 0 else "\\bcasts? (?:the )?", str(n)]).search(p.d)
			if m != null:
				out.append({"name": str(_shown.get(n, n)), "dc": p.dc if p.dc > 0 else dcs[0], "lv": int(m.get_string(1))})
				break
	return out
