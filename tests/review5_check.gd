# The code review of 2026-12-23 on Duet's 17 (a separate Claude's, commits f35b775..1a6f0ad): the save a later
# damage asks for (Earthquake, Prismatic Wall, Symbol, Web), a stored Prismatic Spray, a build's feat at 19,
# 2024 Phantasmal Force's save, messages that vanished, a ritual that wasn't saved, turns counted when
# someone leaves the fight, Prone that ended with the spell, two conditions on a player, Rage and a held
# bead, a second bead, the long rest and Geas, a question closed. Each fails without its fix.
# The sheet's own messages here, not a stand-in: some of these were messages taken away too soon.
# Run through tests/all.sh (review5), in its own HOME.
extends SceneTree

const Play := preload("res://core/play.gd")
const Rules := preload("res://core/engine.gd")
const SrdSpells := preload("res://core/srd_spells.gd")
const Fight := preload("res://core/fight.gd")
const Effects := preload("res://core/effects.gd")
const Maker := preload("res://core/maker.gd")
const Build := preload("res://core/build_plan.gd")
const U := preload("res://core/util.gd")
const BEAD := "Delayed Blast Fireball"

class Disk:
	var n := 0
	func save(_ch) -> void:
		n += 1

var fails := 0
var net
var Sub := GDScript.new()

func ok(what: String, good: bool, got = "") -> void:
	print(("PASS " if good else "FAIL ") + what + ("" if good else "  got: " + str(got)))
	if not good:
		fails += 1

func _initialize() -> void:
	load("res://tests/roll_tap.gd").on(self)  # the roll box's Roll, pressed
	_run.call_deferred()

func _frames(n := 6) -> void:
	for i in n:
		await process_frame

static func _pc(year: String, cls: String, level: int, names := [], more := {}) -> Dictionary:
	var ch := {"id": "pc" + year + cls, "meta": {"rules": year}, "identity": {"name": "Wren"}, "classes": [{"name": cls, "level": level, "hitDie": 10, "hitDiceUsed": 0}],
		"abilities": {"str": {"base": 10}, "dex": {"base": 12}, "con": {"base": 14}, "int": {"base": 16}, "wis": {"base": 16}, "cha": {"base": 16}},
		"items": [], "spells": names.map(func(n): return SrdSpells.find(n, year).duplicate(true).merged({"source": cls, "prepared": true}, true)),
		"features": [], "modifiers": [], "resources": [], "hp": {"base": 90}, "speeds": {"walk": 30}, "state": {},
		"spellSlots": {"standard": range(1, 10).map(func(k): return {"level": k, "max": 9, "used": 0})}}
	ch.merge(more, true)
	return ch

static func _sent(n, t: String) -> Array:
	return n._out.map(func(b): return JSON.parse_string((b as PackedByteArray).get_string_from_utf8()) if b is PackedByteArray else b) \
		.filter(func(m): return m is Dictionary and (m.get("m") is Dictionary and str(m.m.get("t", "")) == t or str(m.get("t", "")) == t)) \
		.map(func(m): return (m.m.r if t == "attack" else m.m) if m.get("m") is Dictionary else (m.op if t == "fight_op" else m))

func _sheet(ch: Dictionary, table := true) -> Node:
	ch["maps"] = [{"map": "user://t.jpg", "table": true, "tokens": [{"id": "me1", "name": "Wren", "me": true, "c": 1, "r": 1, "target": "b1"},
		{"id": "b1", "name": "Sorrel", "art": "bandit", "c": 2, "r": 1, "hp": 30}]}] if table else []
	net.role = "guest" if table else ""
	net._dm = "dmdev"
	net.ch = ch
	net.shared_file = "t.jpg" if table else ""
	net.fight = {}
	net.held = []
	net.turn = {}
	net._out.clear()
	var ss = Sub.new().setup(ch)
	ss.storage = Disk.new()
	root.add_child(ss)
	await _frames()
	return ss

func _bye(ss: Node) -> void:
	ss.queue_free()
	net.fight = {}
	await _frames()

static func _idx(ss: Node, n: String) -> int:
	for j in ss.s.spells.size():
		if str(ss.s.spells[j].name) == n:
			return j
	return -1

func _answer(to = null) -> bool:
	for x in root.get_children():
		if x.get_script() == load("res://ui/heal_pick.gd") and not x.is_queued_for_deletion():
			x._finish({"cancel": true} if to == null else {"to": to})
			await _frames()
			return true
	return false

const FOE := [{"kind": "token", "id": "b1", "name": "Sorrel"}]

func _cast(ss: Node, n: String, lv: int, ritual := false) -> Array:
	net._out.clear()
	ss._cast(_idx(ss, n), lv, ritual)
	await _frames()
	return _sent(net, "attack")

func _later(ss: Node, n: String) -> Array:
	net._out.clear()
	ss.roll_later(_idx(ss, n))
	await _frames()
	await _answer(FOE)
	return _sent(net, "attack")

# What the sheet's message says now, "" when there's none to read.
static func _said(ss: Node) -> String:
	var h = ss._toast_node
	if not is_instance_valid(h) or not h.is_inside_tree() or h.is_queued_for_deletion():
		return ""
	return " / ".join(h.find_children("*", "Label", true, false).map(func(l): return str(l.text)))

static func _waits(ch: Dictionary) -> Array:
	return U.dg(U.dg(ch, "state"), "later").keys()

func _run() -> void:
	net = load("res://core/table_net.gd").get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.save_cb = func(): pass
	Sub.source_code = "extends \"res://ui/sheet.gd\"\nfunc _aim_first(what: String, reach_ft: int, max_ft := -1, many := false) -> String:\n\treturn \"\"\n" \
		+ "func _area_wanted() -> bool:\n\treturn false\nfunc _worth_ok(sp: Dictionary, n := 1) -> bool:\n\treturn true\n" \
		+ "var says := []\nvar asked := []\nfunc _ask_type(name: String, picks: Array, last: String, words := {}, ask := \"\", hint := \"\") -> String:\n\tasked.append([name, picks])\n\treturn str(says.pop_front()) if says.size() else str(picks[0])\n" \
		+ "var rolled := []\nvar dice := []\nfunc _roll_text_real(expr: String, title: String, dmg := false) -> Array:\n\trolled.append(expr)\n\tif dice.is_empty():\n\t\treturn await super(expr, title, dmg)\n\tvar n: int = dice.pop_front()\n\treturn [\"%s = %d\" % [expr, n], n]\n"
	var err := Sub.reload()
	ok("the check's own sheet loads", err == OK, err)
	if err == OK:
		await _saves()
		await _spray()
		await _plan()
		await _phantasm()
		await _messages()
		await _turns()
		await _prone()
		await _two_conds()
		await _beads()
		await _rests()
	print("review5: ", "all passed" if fails == 0 else "%d failed" % fails)
	quit(1 if fails else 0)

# ---------- 1, 2: the save its damage asks for, and half on a save ----------
func _saves() -> void:
	for x in [["2014", "Earthquake", 8, "dex"], ["2024", "Earthquake", 8, "dex"], ["2014", "Prismatic Wall", 9, "dex"], ["2024", "Prismatic Wall", 9, "dex"], ["2014", "Symbol", 7, "con"], ["2024", "Symbol", 7, "con"]]:
		var file: Dictionary = SrdSpells.find(x[1], x[0])
		ok("1: %s %s in the free rules' file: a %s save" % [x[0], x[1], str(x[3]).to_upper()], file.save == x[3], file.save)
		var ch := _pc(x[0], "Wizard", 17, [x[1]])
		ch.spells[0].save = "wis"  # a sheet's own copy, from D&D Beyond or from before
		var ss = await _sheet(ch)
		await _cast(ss, x[1], x[2])
		var sent := await _later(ss, x[1])
		ok("1: …its Damage asks for that one, half on a save, whatever the sheet's copy says", sent.size() == 1 and int(sent[0].dmg) > 0 and sent[0].save == true and sent[0].save_ab == x[3] and sent[0].half == true, sent)
		await _bye(ss)
	for y in ["2014", "2024"]:
		var wss = await _sheet(_pc(y, "Wizard", 17, ["Web"]))
		var web := await _later(wss, "Web")
		ok("2: %s Web's fire: 2d4 with no save" % y, web.size() == 1 and web[0].save == false and int(web[0].dmg) >= 2, web)
		await _bye(wss)
	var ps := SrdSpells.find("Prismatic Spray", "2024")
	ok("2: \"Half as much\" with a capital counts", SrdSpells.half(ps) and not SrdSpells.half(SrdSpells.find("Hold Person", "2024")))

# ---------- 3: a Prismatic Spray stored before the fix ----------
func _spray() -> void:
	var ch := _pc("2024", "Wizard", 17, ["Prismatic Spray"])
	ch.spells[0].damage = {"dice": "1d8", "type": "lightning", "scaling": null, "steps": []}
	ch.spells[0]["damageWhen"] = "special"
	ok("3: a 2024 Prismatic Spray stored before the fix comes at the cast, whatever its copy says", SrdSpells.damage_when(ch, "Prismatic Spray") == "", SrdSpells.damage_when(ch, "Prismatic Spray"))
	ok("3: …its sheet's dice put right, once", SrdSpells.follow(ch) and ch.spells[0].damage.dice == "12d6" and not SrdSpells.follow(ch), ch.spells[0].damage)
	ch.spells[0].erase("srd")  # D&D Beyond's own copy: no mark, its first die
	ch.spells[0].erase("damageWhen")
	ch.spells[0].damage = {"dice": "1d8", "type": "lightning", "scaling": null, "steps": []}
	var ss = await _sheet(ch)
	ss.dice = [5, 40]
	var sent := await _cast(ss, "Prismatic Spray", 7)
	ok("3: …D&D Beyond's copy with the die's own 1d8: its ray is 12d6", ss.rolled == ["1d8", "12d6"] and sent.size() == 1 and int(sent[0].dmg) == 40 and sent[0].type == "cold", [ss.rolled, sent])
	ch.spells[0]["srd"] = "5.2"
	ch.spells[0].damage = {"dice": "14d6", "type": "fire", "scaling": null, "steps": []}
	SrdSpells.follow(ch)
	ok("3: …but not dice of the player's own", ch.spells[0].damage.dice == "14d6", ch.spells[0].damage)
	# Off the map with nobody aimed at: how many? Closed, it isn't cast.
	ch.maps[0].tokens[0].erase("target")
	var used := int(ch.spellSlots.standard[6].used)
	ss.says = [""]
	ss.rolled.clear()
	ss.asked.clear()
	sent = await _cast(ss, "Prismatic Spray", 7)
	ok("13: \"how many are in the cone?\" closed: not cast, the slot kept, and said", ss.asked.size() == 1 and sent.is_empty() and ss.rolled.is_empty() and int(ch.spellSlots.standard[6].used) == used
		and _said(ss).contains("Not cast"), [ss.asked, sent, ss.rolled, ch.spellSlots.standard[6], _said(ss)])
	await _bye(ss)

# ---------- 4: a build's feat at 19 in the level-up window ----------
func _plan() -> void:
	for x in [["Grappler", 0], ["Boon of Combat Prowess", 1]]:
		var raw := {"year": "2024", "species": "Human", "scores": {"str": 15, "dex": 13, "con": 14, "int": 8, "wis": 12, "cha": 10}, "levels": range(18).map(func(_k): return "Fighter") + [{"class": "Fighter", "feat": x[0], "up": {"str": 1}}]}
		var ch: Dictionary = Maker.make(Build.choices(Build.clean(raw).build, {"name": "Oren", "id": "bl"}))
		for k in 17:
			Maker.level(ch, Build.rest(ch)[0].step)
		ch.abilities.str.base = int(ch.abilities.str.base) + 20 - int(Rules.compute(ch).abilities.str.score)
		var ss = await _sheet(ch, false)
		load("res://ui/level_up.gd").open_level(ss, -1)
		await _frames()
		var win := root.find_child("LevelUpWindow", true, false)
		var st: Dictionary = win.get_meta("w").st if win != null else {}
		ok("4: the plan's %s at 19 with STR 20: %s" % [x[0], "to 21, a boon's cap is 30" if x[1] else "no more, its cap is 20"], st.get("by_plan", false) == true and st.pick == x[0] and int(st.up.get("strength", 0)) == x[1], [st.get("by_plan"), st.get("pick"), st.get("up")])
		await _bye(ss)

# ---------- 5: 2024 Phantasmal Force's INT save ----------
func _phantasm() -> void:
	var ss = await _sheet(_pc("2024", "Wizard", 9, ["Phantasmal Force"]))
	var sent := await _cast(ss, "Phantasmal Force", 2)
	ok("5: 2024 Phantasmal Force: an INT save goes to the DM's card, no damage yet", sent.size() == 1 and int(sent[0].dmg) == 0 and sent[0].save == true and sent[0].save_ab == "int" and str(sent[0].get("fail", "")) != "", sent)
	ok("5: …the caster reads it", _said(ss).contains("on a failed INT save, it takes the phantasm for real"), _said(ss))
	var r: Dictionary = sent[0].duplicate(true) if sent.size() else {}
	sent = await _later(ss, "Phantasmal Force")
	ok("5: …its 2d8 on a later turn, no new save", sent.size() == 1 and sent[0].save == false and int(sent[0].dmg) >= 2, sent)
	for dc in [30, 1]:  # the bandit can't make it, then can't miss it
		var had := root.get_children()
		load("res://ui/hit_card.gd").player_attack(self, load("res://ui/themes.gd").get_theme("obsidian"), r.merged({"id": "pf%d" % dc, "dc": dc, "dev": "wrendev"}, true), net)
		await _frames()
		var words := " / ".join(root.find_children("*", "Label", true, false).filter(func(l): return not l.is_queued_for_deletion()).map(func(l): return str(l.text)))
		ok("5: …the DM's card says which: %s" % ("failed" if dc == 30 else "saved"), words.contains("It failed" if dc == 30 else "It saved") and words.contains("if it fails, it takes the phantasm for real") and words.contains("2d8 psychic if it's in") == (dc == 30), words.right(700))
		for x in root.get_children():
			if not x in had:
				x.queue_free()
		await _frames()
	await _bye(ss)

# ---------- 6, 7: messages that stay, a ritual that's saved ----------
func _messages() -> void:
	var ch := _pc("2024", "Wizard", 17, [BEAD, "Detect Magic", "Forbiddance"])
	var ss = await _sheet(ch)
	await _cast(ss, BEAD, 7)
	await _later(ss, BEAD)
	ok("6: the bead gone off: its damage stays on screen", _said(ss).contains("Damage:") and _said(ss).contains(BEAD) and Play.concentration(ch) == "", _said(ss))
	var n: int = ss.storage.n
	await _cast(ss, "Detect Magic", -1, true)
	ok("7: a ritual: its message stays, and it's saved", _said(ss).contains("ritual") and ss.storage.n > n and Play.concentration(ch) == "Detect Magic", [_said(ss), ss.storage.n - n])
	# Forbiddance's type is each casting's own.
	ch.spells[_idx(ss, "Forbiddance")]["lastType"] = "necrotic"
	await _cast(ss, "Forbiddance", -1, true)
	ss.asked.clear()
	ss.says = ["radiant"]
	var sent := await _later(ss, "Forbiddance")
	ok("10: Forbiddance as a ritual: its Damage asks radiant or necrotic, not the last casting's", ss.asked.size() == 1 and sent.size() == 1 and sent[0].type == "radiant", [ss.asked, sent])
	await _bye(ss)

# ---------- 8: the turns that ended ----------
func _fight(foes: Array) -> Dictionary:
	var f: Dictionary = Fight.start([{"id": "me1", "name": "Wren", "owner": net.device_id()}] + foes.map(func(x): return {"id": x[0], "name": x[0], "art": "bandit"}), net.device_id())
	Fight.set_init(f, "me1", 18, 14)
	for x in foes:
		Fight.set_init(f, x[0], x[1], 1)
	Fight.next(f)
	return f

func _turns() -> void:
	var ch := _pc("2014", "Barbarian", 9, [BEAD], {"features": [{"name": "Rage", "description": ""}]})
	var ss = await _sheet(ch)
	var f := _fight([["a1", 20], ["b1", 1]])
	Fight.next(f)
	net.fight = f
	net._grow_turns()
	Play.concentrate(ch, BEAD, str(f.id), 7)
	ok("8: (its own turn)", net.is_my_turn(), f)
	f.list = f.list.filter(func(e): return str(e.id) != "a1")  # the one before it is taken out
	Fight.next(f)
	net._grow_turns()
	ok("8: someone above leaves the fight in the caster's turn: the turn still counts", SrdSpells.grown(ch) == 1, [ch.state.get("grown"), f.cur])
	# A new fight straight after: each clock follows it, one that waits is waited for.
	var g := _fight([["b1", 1]])
	for held in [true, false]:
		for k in ["_rage_key", "_leth_key", "_grow_key"]:
			net.set(k, "%s/1/me1" % f.id)
		net.held = [f] if held else []
		net.fight = g
		net._rage_turns()
		net._leth_turns()
		net._grow_turns()
		var keys := [net._rage_key, net._leth_key, net._grow_key]
		var want := "%s/%s" % [(f if held else g).id, "1/me1"]
		ok("8: another fight runs, yours %s: the clocks %s" % ["waits" if held else "is over", "wait" if held else "go on with this one"], keys.all(func(x): return x == want), [keys, want])
	net.held = []
	for k in ["_rage_key", "_leth_key", "_grow_key"]:
		net.set(k, "")
	await _bye(ss)

# ---------- 9: what ends with the spell, and what doesn't ----------
func _prone() -> void:
	for x in [["2014", "Earthquake", 8, {"Prone": ""}], ["2024", "Earthquake", 8, {"Prone": ""}], ["2014", "Hideous Laughter", 1, {"Prone": "", "Incapacitated": "Hideous Laughter"}],
			["2024", "Hideous Laughter", 1, {"Prone": "Hideous Laughter", "Incapacitated": "Hideous Laughter"}]]:
		var ss = await _sheet(_pc(x[0], "Wizard", 17, [x[1]]))
		var sent := await _cast(ss, x[1], x[2])
		net.fight = _fight([["b1", 1]])
		net._out.clear()
		if sent.size():
			load("res://ui/hit_card.gd").player_attack(self, load("res://ui/themes.gd").get_theme("obsidian"), sent[0].merged({"id": "pr" + x[0] + x[1], "dc": 40, "dev": "wrendev"}, true), net)
		await _frames()
		var got := {}
		for o in _sent(net, "fight_op"):
			if str(o.get("op", "")) == "cond" and o.on == true:
				got[str(o.n)] = str(o.get("spell", ""))
		ok("9: %s %s: which conditions the spell's end takes off" % [x[0], x[1]], got == x[3], [got, sent])
		await _bye(ss)

# ---------- 11: both of an 8's conditions on a player ----------
func _two_conds() -> void:
	var ch := _pc("2024", "Wizard", 17, ["Prismatic Spray"])
	var ss = await _sheet(ch)
	var place := {"origin": Vector2(1, 1), "feet": 60, "area": {}, "monsters": [], "allies": [{"id": "p1", "name": "p1", "c": 3, "r": 3, "owner": "dev-p1"}], "safe": {}}
	net._out.clear()
	ss._send_area(ss.s.spells[0], place, 0, "", {"save_ab": "dex", "dc": 17, "half": true, "each": {"p1": {"dmg": 0, "type": "", "cond": ["Restrained", "Blinded"], "rolls": []}}})
	await _frames()
	var raw := str(net._out.map(func(b): return (b as PackedByteArray).get_string_from_utf8() if b is PackedByteArray else JSON.stringify(b)))
	var line: Array = net.combat_log.filter(func(e): return e.get("k", "") == "area")
	ok("11: the History's line has who's in it by id too", line.size() > 0 and line[-1].get("in_ids", []) == ["p1"] and line[-1].get("in", []) == ["p1"], line)
	ok("11: indigo and violet on a player: both go", raw.contains("Restrained, Blinded"), raw.left(900))
	net.take_hit({"id": "z1", "from": "Wren's Prismatic Spray", "to": "Wren", "dmg": 0, "type": "", "save_ab": "dex", "dc": 40, "save_d": 2, "save_only": true, "cond_fail": "Restrained, Blinded"})
	ok("11: …the failed save puts both on", Play.has_condition(ch, "Restrained") and Play.has_condition(ch, "Blinded"), Play.conditions(ch))
	net._fix("z1", -1, "undone")
	ok("11: …the DM's Undo takes both off", Play.conditions(ch).is_empty(), Play.conditions(ch))
	await _bye(ss)

# ---------- 12: a held bead: Rage, and a second one ----------
func _beads() -> void:
	var ch := _pc("2014", "Barbarian", 9, [BEAD], {"features": [{"name": "Rage", "description": ""}]})
	Play.concentrate(ch, BEAD, "", 7)
	ch.state["grown"] = {"a": true}
	Effects.set_on(ch, "Rage", true)
	ok("12: Rage ends concentration: the bead goes off, its Damage waits", Effects.is_on(ch, "Rage") and Play.concentration(ch) == "" and BEAD in _waits(ch) and int(ch.state.later[BEAD].grown) == 1, ch.state)
	var sor := _pc("2024", "Sorcerer", 17, [BEAD])
	var ss = await _sheet(sor)
	await _cast(ss, BEAD, 7)
	sor.state["grown"] = {"a": true, "b": true}
	net.fight = _fight([["b1", 1]])
	net._out.clear()
	ss.rolled.clear()
	ss._cast(_idx(ss, BEAD), 8)
	await _frames()
	ok("12: a second bead with one held: who the first one hits is asked", await _answer(), ss.rolled)
	ok("12: …closed: nothing cast, the first one still held", int(sor.spellSlots.standard[7].used) == 0 and ss.rolled.is_empty() and Play.concentration(sor) == BEAD and int(sor.spells[0].castAt) == 7, [sor.spellSlots.standard[7], ss.rolled])
	ss._cast(_idx(ss, BEAD), 8)
	await _frames()
	await _answer(FOE)
	await _frames()
	var sent := _sent(net, "attack")
	ok("12: …picked: it goes off at its own slot and turns, 14d6, and the second is held from now", ss.rolled == ["14d6"] and sent.size() == 1 and int(sor.spellSlots.standard[7].used) == 1 and Play.concentration(sor) == BEAD
		and SrdSpells.grown(sor) == 0 and int(sor.spells[0].castAt) == 8 and _waits(sor).is_empty(), [ss.rolled, sent, sor.spellSlots.standard[7], sor.state])
	await _bye(ss)

# ---------- 14: the long rest ----------
func _rests() -> void:
	for y in ["2014", "2024"]:
		var ch := _pc(y, "Wizard", 17, ["Fire Shield", "Dream", "Forbiddance", "Geas", "Symbol", "Glyph of Warding"])
		for sp in ch.spells:
			SrdSpells.start_later(ch, sp.name)
		Play.long_rest(ch)
		ok("14: %s: a long rest ends Fire Shield and Dream, not the longer ones" % y, _waits(ch) == ["Forbiddance", "Geas", "Symbol", "Glyph of Warding"], _waits(ch))
		Play.long_rest(ch)
		ok("14: …the next, Forbiddance (a day)", _waits(ch) == ["Geas", "Symbol", "Glyph of Warding"], _waits(ch))
		for k in 29:
			Play.long_rest(ch)
		ok("14: …the thirty-first, Geas; the others until they go off", _waits(ch) == ["Symbol", "Glyph of Warding"], _waits(ch))
