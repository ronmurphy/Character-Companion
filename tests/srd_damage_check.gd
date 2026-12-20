# The damage and turn rules Duet's SRD gap list found wrong (2026-12-20, docs/srd-gaps-2026-12-20.md),
# and what a helper noticed beside them: a cantrip's attack in armour worn untrained, the 2024 shield's
# AC behind untrained armour, and the DM's Undo of the hit that set off Relentless Endurance. Each check
# here fails without its fix. No character file needed: each sheet is built in code.
# Run through tests/all.sh (srd_damage), in its own HOME.
extends SceneTree

const Play := preload("res://core/play.gd")
const Rules := preload("res://core/engine.gd")
const SrdSpells := preload("res://core/srd_spells.gd")
const U := preload("res://core/util.gd")

var fails := 0

func ok(what: String, good: bool, got = "") -> void:
	print(("PASS " if good else "FAIL ") + what + ("" if good else "  got: " + str(got)))
	if not good:
		fails += 1

func _initialize() -> void:
	_run.call_deferred()

func _frames(n := 4) -> void:
	for i in n:
		await process_frame

static func _pc(year: String, cls := "Fighter", level := 5, more := {}) -> Dictionary:
	var ch := {"id": "pc" + year + cls, "meta": {"rules": year}, "identity": {"name": "Wren"}, "classes": [{"name": cls, "level": level, "hitDie": 10, "hitDiceUsed": 0}],
		"abilities": {"str": {"base": 16}, "dex": {"base": 12}, "con": {"base": 14}, "int": {"base": 16}, "wis": {"base": 16}, "cha": {"base": 10}},
		"items": [], "spells": [], "features": [], "modifiers": [], "hp": {"base": 44}, "speeds": {"walk": 30}, "state": {}}
	ch.merge(more, true)
	return ch

# What a guest's net sent: the messages of kind t ("attack": each r).
static func _sent(net, t: String) -> Array:
	return net._out.map(func(b): return JSON.parse_string((b as PackedByteArray).get_string_from_utf8()) if b is PackedByteArray else b) \
		.filter(func(m): return m is Dictionary and (m.get("m") is Dictionary and str(m.m.get("t", "")) == t or str(m.get("t", "")) == t)) \
		.map(func(m): return (m.m.r if t == "attack" else m.m) if m.get("m") is Dictionary else m)

# A sheet at a table as a guest, out of a fight, aimed at a bandit: its aims and areas answered by
# the check (no question on screen), its to-hit rolls and toasts kept.
var net
var Sub := GDScript.new()

func _table_sheet(ch: Dictionary) -> Node:
	ch["maps"] = [{"map": "user://t.jpg", "table": true, "tokens": [{"id": "me1", "name": "Wren", "me": true, "c": 1, "r": 1, "target": "b1"},
		{"id": "b1", "name": "Sorrel", "art": "bandit", "c": 2, "r": 1, "hp": 30}]}]
	net.role = "guest"
	net._dm = "dmdev"
	net.ch = ch
	net.shared_file = "t.jpg"
	net.fight = {}
	net.turn = {}
	var ss = Sub.new().setup(ch)
	root.add_child(ss)
	await _frames()
	return ss

# The free rules' own spells of that year, as the class's.
static func _srd(names: Array, year: String, cls := "Wizard") -> Array:
	return names.map(func(n): return SrdSpells.find(n, year).duplicate(true).merged({"source": cls, "prepared": true}, true))

const SLOTS := {"standard": [{"level": 1, "max": 9, "used": 0}, {"level": 2, "max": 9, "used": 0}, {"level": 3, "max": 9, "used": 0}, {"level": 4, "max": 9, "used": 0},
	{"level": 5, "max": 9, "used": 0}, {"level": 6, "max": 9, "used": 0}, {"level": 7, "max": 9, "used": 0}, {"level": 8, "max": 9, "used": 0}, {"level": 9, "max": 9, "used": 0}]}

func _run() -> void:
	net = load("res://core/table_net.gd").get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.save_cb = func(): pass
	Sub.source_code = "extends \"res://ui/sheet.gd\"\nvar aims := []\nfunc _aim_first(what: String, reach_ft: int, max_ft := -1, many := false) -> String:\n\taims.append([what, reach_ft])\n\treturn \"\"\n" \
		+ "func _area_wanted() -> bool:\n\treturn false\n" \
		+ "var rolled := []\nvar d20s := []\nfunc _hit_roll(bonus: int, title := \"Attack\", a := {}) -> Array:\n\trolled.append(title)\n\tif d20s.is_empty():\n\t\treturn []\n\tvar d: int = d20s.pop_front()\n\treturn [\"To hit: d20 (%d) + %d = %d\" % [d, bonus, d + bonus], d + bonus, d, []]\n" \
		+ "var toasts := []\nfunc _toast(title: String, detail, total, seconds := 4.0) -> void:\n\ttoasts.append([title, str(detail)])\n"
	Sub.reload()

	# --- a cantrip's attack (the rail, the Attacks card) in armour worn without its training: not cast,
	# as _cast (SRD 5.1 and 5.2: no spellcasting in armour you're not trained with) ---
	var chain_it := {"id": "cm", "name": "Chain Mail", "equipped": true, "armor": {"type": "heavy", "ac": 16}}
	var daggers := [{"type": "proficiency", "subType": "daggers"}]  # proficiencies listed, no armour's
	for y in ["2014", "2024"]:
		var wz := _pc(y, "Wizard", 5, {"items": [chain_it.duplicate(true)], "modifiers": daggers.duplicate(true), "spells": _srd(["Fire Bolt"], y)})
		var ws = await _table_sheet(wz)
		var fbs: Array = ws.s.attacks.filter(func(a): return str(a.name) == "Fire Bolt")
		var fb: Dictionary = fbs[0] if fbs.size() else {}
		await ws.rail_attack(fb)
		await ws._roll_attack(fb)
		ok("%s Fire Bolt from the rail and the Attacks card in untrained chain mail: no roll, and why" % y, fbs.size() == 1 and ws.rolled.is_empty()
			and ws.toasts.size() == 2 and ws.toasts.all(func(x): return str(x[1]).contains("not trained")), [ws.rolled, ws.toasts])
		wz.items[0].equipped = false
		await ws.rail_attack(fb)
		ok("…out of it: rolled", ws.rolled.size() == 1, ws.rolled)
		ws.queue_free()
		await _frames()

	# --- the 2024 shield's AC without its training, whatever armour comes before it in the gear ---
	var shield_it := {"id": "sh", "name": "Shield", "equipped": true, "armor": {"type": "shield", "ac": 2}}
	var leather := {"id": "la", "name": "Leather Armor", "equipped": true, "armor": {"type": "light", "ac": 11}}
	var ac_of := func(c: Dictionary) -> int: return int(Rules.compute(c).armorClass.total)
	var lone := _pc("2024", "Wizard", 5, {"items": [shield_it.duplicate(true)], "modifiers": daggers.duplicate(true)})
	var after := _pc("2024", "Wizard", 5, {"items": [leather.duplicate(true), shield_it.duplicate(true)], "modifiers": daggers.duplicate(true)})
	var none := _pc("2024", "Wizard", 5, {"items": [leather.duplicate(true)], "modifiers": daggers.duplicate(true)})
	ok("2024: an untrained shield alone gives no AC (10 + DEX 1 = 11)", ac_of.call(lone) == 11, ac_of.call(lone))
	ok("…untrained leather before it in the gear: still no AC from the shield (12, as without it)", ac_of.call(after) == ac_of.call(none) and ac_of.call(none) == 12,
		[ac_of.call(after), ac_of.call(none), Rules.compute(after).armorClass.parts])
	var trained := _pc("2024", "Wizard", 5, {"items": [leather.duplicate(true), shield_it.duplicate(true)], "modifiers": [{"type": "proficiency", "subType": "shields"}]})
	ok("…trained with shields (not the leather): its +2 counts", ac_of.call(trained) == 14, ac_of.call(trained))
	var old := _pc("2014", "Wizard", 5, {"items": [leather.duplicate(true), shield_it.duplicate(true)], "modifiers": daggers.duplicate(true)})
	ok("2014 keeps a shield's AC untrained (its cost is the disadvantage and no spells)", ac_of.call(old) == 14, ac_of.call(old))

	# --- the DM's Undo of the hit that set off Relentless Endurance: unused again, its counter back ---
	var Effects = load("res://core/effects.gd")
	var orc := _pc("2014", "Fighter", 5, {"features": [{"name": "Relentless Endurance", "kind": "race"}],
		"resources": [{"name": "Relentless Endurance", "max": 1, "used": 0, "reset": "long"}]})
	var os = await _table_sheet(orc)
	var hp_of := func() -> int: return int(Rules.compute(orc).hitPoints.current)
	var hp0: int = hp_of.call()
	net.take_hit({"id": "re1", "from": "Ogre", "dmg": hp0 + 5, "type": "bludgeoning"})
	ok("a hit to 0 HP: Relentless Endurance, 1 HP, its counter spent", hp_of.call() == 1 and int(orc.resources[0].used) == 1, [hp_of.call(), orc.resources])
	net._fix("re1", -1, "Undo")
	ok("…the DM's Undo: HP back, its counter back and not marked used", hp_of.call() == hp0 and int(orc.resources[0].used) == 0
		and not (orc.state.get("effectsUsed", {}) as Dictionary).get("Relentless Endurance", false), [hp_of.call(), orc.resources, orc.state.get("effectsUsed")])
	ok("…so the next drop to 0 has it again", Effects.fire(orc, "zero_hp") == "Relentless Endurance")
	Play.long_rest(orc)
	net.take_hit({"id": "re2", "from": "Ogre", "dmg": hp0 + 5, "type": "bludgeoning"})
	net._fix("re2", 10, "Half")
	ok("…the DM giving back only part of it: still spent", int(orc.resources[0].used) == 1, orc.resources)
	os.queue_free()
	await _frames()

	net.fight = {}
	net.role = ""
	net.ch = {}

	print("srd_damage: ", "all passed" if fails == 0 else "%d failed" % fails)
	quit(1 if fails else 0)
