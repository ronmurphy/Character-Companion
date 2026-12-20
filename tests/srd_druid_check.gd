# Wild Shape by the free rules (Duet's SRD gaps, 2026-12-20, docs/srd-gaps-2026-12-20.md): no shape
# with no use left (#10); the beast of the shape's own year (#25). Each part fails without its fix.
# Needs no character: they're built here.
# Run through tests/all.sh (srd_druid), in its own HOME.
extends SceneTree

const Play := preload("res://core/play.gd")
const Rules := preload("res://core/engine.gd")
const Themes := preload("res://ui/themes.gd")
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
		"abilities": {"str": {"base": 16}, "dex": {"base": 12}, "con": {"base": 14}, "int": {"base": 10}, "wis": {"base": 10}, "cha": {"base": 10}},
		"items": [], "spells": [], "features": [], "modifiers": [], "hp": {"base": 44}, "speeds": {"walk": 30}, "state": {}}
	ch.merge(more, true)
	return ch

# A druid with the Wild Shape counter, `used` of 2 spent.
static func _druid(year: String, level: int, used := 0, more := {}) -> Dictionary:
	var m := {"resources": [{"name": "Wild Shape", "max": 2, "used": used, "reset": "short"}]}
	m.merge(more, true)
	return _pc(year, "Druid", level, m)

static func _used(ch: Dictionary) -> int:
	return int(Play.trackers(ch).filter(func(x): return str(x.name) == "Wild Shape")[0].used)

static func _temp(ch: Dictionary) -> int:
	return int(Rules.compute(ch).hitPoints.temp)

func _labels(n: Node) -> Array:
	return n.find_children("*", "Label", true, false)

func _tap_text(n: Node, text: String) -> void:
	for l in n.find_children("*", "Label", true, false):
		if str(l.text) == text:
			var c: Node = l
			while c != null and not (c is Control and not (c as Control).gui_input.get_connections().is_empty()):
				c = c.get_parent()
			if c != null:
				for down in [true, false]:
					var ev := InputEventMouseButton.new()
					ev.button_index = MOUSE_BUTTON_LEFT
					ev.pressed = down
					c.gui_input.emit(ev)
			return

func _run() -> void:
	await _uses()
	_year()
	print("srd_druid: ", "all passed" if fails == 0 else "%d failed" % fails)
	quit(1 if fails else 0)

# --- #10: Wild Shape with no use left takes no shape (SRD 5.1: twice, back on a short or long rest;
# SRD 5.2: twice (more at 6 and 17), one back on a Short Rest, all on a Long Rest) ---
func _uses() -> void:
	var d24 := _druid("2024", 3, 2)
	ok("#10 2024 druid 3, 0 of 2 left: no shape, no temp HP, the counter as it was",
		Play.take_shape(d24, "wolf", "Wolf", 11) == -1 and Play.shape(d24).is_empty() and _temp(d24) == 0 and _used(d24) == 2, d24.state)
	var d14 := _druid("2014", 4, 2)
	ok("#10 2014 druid 4, 0 of 2 left: no Black Bear's 19 HP",
		Play.take_shape(d14, "black-bear", "Black Bear", 19) == -1 and Play.shape(d14).is_empty() and _temp(d14) == 0, d14.state)
	var one := _druid("2014", 4, 1)
	ok("#10 one left: the shape, the last use spent", Play.take_shape(one, "wolf", "Wolf", 11) == 11 and str(Play.shape(one).get("key", "")) == "wolf" and _used(one) == 2, one.state)
	Play.leave_shape(one)
	ok("#10 …then none: refused", Play.take_shape(one, "wolf", "Wolf", 11) == -1 and Play.shape(one).is_empty(), one.state)
	var arch := _druid("2014", 20, 2)
	ok("#10 2014 druid 20 (Archdruid: unlimited): taken with the counter at 0", Play.take_shape(arch, "wolf", "Wolf", 11) == 11 and not Play.shape(arch).is_empty(), arch.state)
	var arch24 := _druid("2024", 20, 2)
	ok("#10 2024 druid 20 (no unlimited uses in 2024): refused", Play.take_shape(arch24, "wolf", "Wolf", 11) == -1, arch24.state)
	var bare := _pc("2014", "Druid", 4)
	ok("#10 a sheet with no Wild Shape counter still shapes", Play.take_shape(bare, "wolf", "Wolf", 11) == 11 and not Play.shape(bare).is_empty(), bare.state)
	# The beasts' card: Become dim, "None left", a tap does nothing, and an old shape stays.
	var t := Themes.get_theme("obsidian")
	var pc := _druid("2014", 4, 1)
	Play.take_shape(pc, "wolf", "Wolf", 11)
	var said := []
	var ws = load("res://ui/wild_shape.gd").open(self, t, pc, func(r): said.append(r))
	await _frames(3)
	ws._pick = Play.wild_beasts(pc).filter(func(b): return str(b.key) == "black-bear")[0]
	ws._show()
	await _frames(2)
	ok("#10 the card with none left: Become dim, and \"None left: a short or long rest brings them back.\"",
		ws._go.modulate.a < 1.0 and _labels(ws).any(func(l): return str(l.text) == "None left: a short or long rest brings them back."), ws._go.modulate.a)
	_tap_text(ws, "Become a Black Bear")
	await _frames(2)
	ok("#10 Become with none left: still the wolf, its HP kept, the card open", str(Play.shape(pc).get("key", "")) == "wolf" and _temp(pc) == 11 and said.is_empty() and is_instance_valid(ws) and not ws._sent,
		[Play.shape(pc), said])
	if is_instance_valid(ws):
		ws._finish({"did": ""})
	await _frames(2)

# --- #25: a 2024 druid away from a 2024 table gets the 2024 beast's STR, DEX and CON (SRD 5.2: the
# Beast's stat block replaces your game statistics) ---
func _year() -> void:
	var ab := func(ch: Dictionary) -> Array:
		var a: Dictionary = Rules.compute(ch).abilities
		return [int(a.str.score), int(a.dex.score), int(a.con.score)]
	ok("(test) at home: no table year", load("res://core/edition.gd").lock == "" and load("res://core/monsters.gd").table_year() == "2014")
	var w := _druid("2024", 2)
	Play.take_shape(w, "wolf", "Wolf", 11)
	ok("#25 2024 druid 2 at home as a Wolf: the 2024 wolf's STR 14, DEX 15, CON 12 (not the 2014 one's STR 12)", ab.call(w) == [14, 15, 12], ab.call(w))
	var h := _druid("2024", 2)
	Play.take_shape(h, "riding-horse", "Riding Horse", 13)
	ok("#25 …as a Riding Horse: DEX 13 (2014's is 10)", ab.call(h) == [16, 13, 12], ab.call(h))
	var s := _druid("2024", 4)
	Play.take_shape(s, "giant-venomous-snake", "Giant Venomous Snake", 19)
	ok("#25 …as a Giant Venomous Snake (2024's only): its STR 10, DEX 18, CON 13, not the druid's own", ab.call(s) == [10, 18, 13], ab.call(s))
	var old := _druid("2024", 2)
	old.state["shape"] = {"key": "wolf", "name": "Wolf", "temp": 2}  # saved before shapes kept their year
	ok("#25 a shape with no year: the sheet's (2024 wolf, AC 12 and STR 14)", ab.call(old)[0] == 14 and int(Rules.compute(old).armorClass.total) == 12,
		[ab.call(old), Rules.compute(old).armorClass.total])
	var w14 := _druid("2014", 2)
	Play.take_shape(w14, "wolf", "Wolf", 11)
	ok("#25 a 2014 druid as a Wolf: still the 2014 wolf's STR 12", ab.call(w14) == [12, 15, 12], ab.call(w14))
