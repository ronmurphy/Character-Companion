# Wild Shape by the free rules (Duet's SRD gaps, 2026-12-20, docs/srd-gaps-2026-12-20.md): no shape
# with no use left (#10); the beast of the shape's own year (#25); what's on you (Barkskin, Haste,
# Exhaustion…) counts on the beast's AC and speeds (#11); the beast's senses (#28); falling
# unconscious (2014) or Incapacitated (2024) ends the shape (#26); leaving it is a bonus action in a
# fight (#27). Each part fails without its fix.
# Needs no character: they're built here.
# Run through tests/all.sh (srd_druid), in its own HOME.
extends SceneTree

const Play := preload("res://core/play.gd")
const Rules := preload("res://core/engine.gd")
const Themes := preload("res://ui/themes.gd")
const U := preload("res://core/util.gd")
const ItemPlay := preload("res://core/item_play.gd")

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
	_ac_speed()
	_senses()
	await _out_cold()
	await _leave()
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
	var fnet = load("res://core/table_net.gd").get_net(self)  # a fight on: none left is refused
	fnet.process_mode = Node.PROCESS_MODE_DISABLED
	fnet.fight = {"on": true, "id": "f10", "round": 1, "cur": "", "list": []}
	var ws = load("res://ui/wild_shape.gd").open(self, t, pc, func(r): said.append(r))
	await _frames(3)
	ws._pick = Play.wild_beasts(pc).filter(func(b): return str(b.key) == "black-bear")[0]
	ws._show()
	await _frames(2)
	ok("#10 the card with none left: Become dim, and \"None left: a short or long rest brings them back.\"",
		ws._go.modulate.a < 1.0 and _labels(ws).any(func(l): return str(l.text) == "None left: a short or long rest brings them back."), ws._go.modulate.a)
	_tap_text(ws, "Become a Black Bear")
	await _frames(2)
	ok("#10 in a fight, Become with none left: still the wolf, its HP kept, the card open", str(Play.shape(pc).get("key", "")) == "wolf" and _temp(pc) == 11 and said.is_empty() and is_instance_valid(ws) and not ws._sent,
		[Play.shape(pc), said])
	if is_instance_valid(ws):
		ws._finish({"did": ""})
	await _frames(2)
	# Outside a fight the app counts and never stops anyone (MUST_KNOW §3): Become is dim, says none
	# left, and still works, nothing spent.
	fnet.fight = {}
	var ws2 = load("res://ui/wild_shape.gd").open(self, t, pc, func(r): said.append(r))
	await _frames(3)
	ws2._pick = Play.wild_beasts(pc).filter(func(b): return str(b.key) == "black-bear")[0]
	ws2._show()
	await _frames(2)
	_tap_text(ws2, "Become a Black Bear")
	await _frames(2)
	ok("#10 outside a fight, none left: Become (dim) still works, nothing spent", str(Play.shape(pc).get("key", "")) == "black-bear" and _used(pc) == 2, [Play.shape(pc), _used(pc), said])
	Play.leave_shape(pc)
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

# A spell on you, as a caster's buff leaves it (core/item_play.gd add_spell).
static func _spell(ch: Dictionary, name: String) -> void:
	ItemPlay.add_spell(ch, {"name": name, "level": 2, "by": "Sela", "from": "dev-sela", "conc": name, "rounds": 0, "hours": 1.0})

static func _ac(ch: Dictionary) -> int:
	return int(Rules.compute(ch).armorClass.total)

static func _speeds(ch: Dictionary) -> Dictionary:
	var out := {}
	for x in Rules.compute(ch).speeds:
		out[str(x.type)] = int(x.value)
	return out

# --- #11: the beast's AC and speeds keep what's on you (spells, potions, Exhaustion), not the worn
# items (the DM's call). SRD 5.1 Barkskin: "AC can't be less than 16"; SRD 5.2: "17 if it's lower" ---
func _ac_speed() -> void:
	var bark14 := _druid("2014", 4)
	Play.take_shape(bark14, "wolf", "Wolf", 11)
	ok("(test) the 2014 wolf: AC 13, walk 40", _ac(bark14) == 13 and _speeds(bark14) == {"walk": 40}, [_ac(bark14), _speeds(bark14)])
	_spell(bark14, "Barkskin")
	var parts: Array = Rules.compute(bark14).armorClass.parts
	ok("#11 2014 Barkskin, then a Wolf: AC 16, said why", _ac(bark14) == 16 and parts.any(func(p): return str(p.label) == "Barkskin: at least 16"), parts)
	var bark24 := _druid("2024", 4)
	_spell(bark24, "Barkskin")
	Play.take_shape(bark24, "wolf", "Wolf", 11)
	ok("#11 2024 Barkskin, a Wolf (AC 12): 17", _ac(bark24) == 17, _ac(bark24))
	var bear := _druid("2014", 4)
	Play.take_shape(bear, "black-bear", "Black Bear", 19)
	_spell(bear, "Shield of Faith")
	ok("#11 Shield of Faith on the Black Bear (AC 11): 13", _ac(bear) == 13, Rules.compute(bear).armorClass)
	_spell(bear, "Shield")
	ok("#11 …and Shield: 18", _ac(bear) == 18, _ac(bear))
	var fast := _druid("2014", 4)
	Play.take_shape(fast, "wolf", "Wolf", 11)
	_spell(fast, "Haste")
	ok("#11 Haste on the Wolf: AC 15, walk 80", _ac(fast) == 15 and _speeds(fast) == {"walk": 80}, [_ac(fast), _speeds(fast)])
	var far := _druid("2014", 4)
	Play.take_shape(far, "black-bear", "Black Bear", 19)
	_spell(far, "Longstrider")
	ok("#11 Longstrider on the Black Bear: walk 50, climb 30", _speeds(far) == {"walk": 50, "climb": 30}, _speeds(far))
	_spell(far, "Fly")
	ok("#11 …and Fly: a flying speed of 60", int(_speeds(far).get("fly", 0)) == 60, _speeds(far))
	var tired24 := _druid("2024", 4)
	Play.take_shape(tired24, "wolf", "Wolf", 11)
	Play.set_exhaustion(tired24, 2)
	ok("#11 2024 Exhaustion 2 as a Wolf: walk 30 (−5 ft a level)", _speeds(tired24) == {"walk": 30}, _speeds(tired24))
	var tired14 := _druid("2014", 4)
	Play.take_shape(tired14, "black-bear", "Black Bear", 19)
	Play.set_exhaustion(tired14, 2)
	ok("#11 2014 Exhaustion 2 as a Black Bear: speed halved, walk 20, climb 15", _speeds(tired14) == {"walk": 20, "climb": 15}, _speeds(tired14))
	ok("#11 …your own speed still halved too (30 → 15)", (func():
		var me := _druid("2014", 4)
		Play.set_exhaustion(me, 2)
		return _speeds(me) == {"walk": 15}).call())
	# Worn: the DM's call, so not counted (Boots of Speed switched on).
	var boots := _druid("2014", 4)
	var d: Dictionary = load("res://core/srd_items.gd").find("Boots of Speed", "2014")
	d["equipped"] = true
	d["attuned"] = true
	var bid := Play.add_item(boots, d)
	Play.set_attuned(boots, bid, true)
	ItemPlay.set_switch(boots, Play.item(boots, bid), true)
	ok("(test) Boots of Speed on: your walk 60", _speeds(boots) == {"walk": 60}, _speeds(boots))
	Play.take_shape(boots, "wolf", "Wolf", 11)
	ok("#11 …as a Wolf: 40, the boots not counted (worn by the beast is the DM's call)", _speeds(boots) == {"walk": 40}, _speeds(boots))

static func _senses_of(ch: Dictionary) -> Dictionary:
	var out := {}
	for x in Rules.compute(ch).senses:
		out[str(x.name)] = int(x.value)
	return out

# --- #28: the beast's senses. SRD 5.2: the stat block replaces your game statistics; SRD 5.1: "you
# can't use any of your special senses, such as darkvision, unless your new form also has that sense" ---
func _senses() -> void:
	var MapShade = load("res://ui/fx/map_shade.gd")
	var elf_dv := func(ft: int) -> Dictionary: return {"modifiers": [{"type": "sense", "subType": "darkvision", "value": ft, "from": "Elf"}]}
	var human := _druid("2024", 2)
	ok("(test) a Human druid: no darkvision", MapShade.darkvision(human) == 0)
	Play.take_shape(human, "wolf", "Wolf", 11)
	ok("#28 2024 Human druid as a Wolf: the wolf's darkvision 60 on the map", MapShade.darkvision(human) == 60 and _senses_of(human) == {"Darkvision": 60}, _senses_of(human))
	var elf14 := _druid("2014", 2, 0, elf_dv.call(60))
	ok("(test) an Elf druid: darkvision 60", MapShade.darkvision(elf14) == 60)
	Play.take_shape(elf14, "boar", "Boar", 11)
	ok("#28 2014 Elf druid as a Boar (no darkvision): none", MapShade.darkvision(elf14) == 0 and _senses_of(elf14).is_empty(), _senses_of(elf14))
	Play.leave_shape(elf14)
	ok("#28 …back in their own shape: 60 again", MapShade.darkvision(elf14) == 60)
	var far14 := _druid("2014", 4, 0, elf_dv.call(120))
	Play.take_shape(far14, "giant-spider", "Giant Spider", 26)
	ok("#28 2014, darkvision 120 as a Giant Spider (darkvision 60, blindsight 10): both have it, the longer; and its blindsight",
		_senses_of(far14) == {"Darkvision": 120, "Blindsight": 10}, _senses_of(far14))
	var far24 := _druid("2024", 4, 0, elf_dv.call(120))
	Play.take_shape(far24, "wolf", "Wolf", 11)
	ok("#28 2024, darkvision 120 as a Wolf: the stat block's 60", _senses_of(far24) == {"Darkvision": 60}, _senses_of(far24))
	var bat := _druid("2024", 8, 0, elf_dv.call(60))
	Play.take_shape(bat, "bat", "Bat", 1)
	ok("#28 2024 Elf druid as a Bat: blindsight 60, no darkvision", _senses_of(bat) == {"Blindsight": 60}, _senses_of(bat))

# --- #26: SRD 5.1 "you automatically revert if you fall unconscious, drop to 0 hit points, or die";
# SRD 5.2: you stay in the form until you "have the Incapacitated condition, or die" ---
func _out_cold() -> void:
	var b14 := _druid("2014", 8)
	Play.take_shape(b14, "brown-bear", "Brown Bear", 34)
	Play.set_condition(b14, "Stunned", true)
	ok("#26 2014 Brown Bear Stunned: still a bear (2014 ends it only unconscious)", not Play.shape(b14).is_empty(), b14.state)
	Play.set_condition(b14, "Stunned", false)
	Play.set_condition(b14, "Unconscious", true)
	ok("#26 2014 Brown Bear put to Sleep (Unconscious): back in their own shape, the bear's 34 HP gone, said once",
		Play.shape(b14).is_empty() and _temp(b14) == 0 and b14.state.get("shapeEnded", {}).get("by", "") == "Unconscious", b14.state)
	var w24 := _druid("2024", 4)
	Play.take_shape(w24, "wolf", "Wolf", 11)
	Play.set_condition(w24, "Prone", true)
	ok("#26 2024 Wolf knocked Prone: still a wolf", not Play.shape(w24).is_empty())
	Play.set_condition(w24, "Incapacitated", true)
	ok("#26 2024 Wolf Incapacitated: back in their own shape, the temp HP kept (2024)", Play.shape(w24).is_empty() and _temp(w24) == 4, w24.state)
	var s24 := _druid("2024", 4)
	Play.take_shape(s24, "wolf", "Wolf", 11)
	Play.set_condition(s24, "Stunned", true)
	ok("#26 2024 Wolf Stunned (Incapacitated with it): the shape ends", Play.shape(s24).is_empty(), s24.state)
	# Down at 0 HP in a 2024 shape (its HP are the druid's own): Unconscious, so the shape ends.
	var d24 := _druid("2024", 4)
	Play.take_shape(d24, "wolf", "Wolf", 11)
	Play.damage(d24, int(Rules.compute(d24).hitPoints.current) + 4 + 3)
	ok("#26 2024 Wolf dropped to 0 HP: Unconscious, the shape ended", "Unconscious" in Play.conditions(d24) and Play.shape(d24).is_empty(), d24.state)
	var o24 := _druid("2024", 4)
	Play.take_shape(o24, "wolf", "Wolf", 11)
	Play.damage(o24, int(Rules.compute(o24).hitPoints.current) + 4 + 3)
	Play.never_down(o24)  # Relentless Endurance: 1 HP instead, never down
	ok("#26 …Relentless Endurance (1 HP instead): never down, still a wolf, nothing to say", str(Play.shape(o24).get("key", "")) == "wolf" and not o24.state.has("shapeEnded")
		and int(Rules.compute(o24).hitPoints.current) == 1, o24.state)
	# The sheet says it: a condition set on Status, and one from the DM (outside_hit).
	var sh = load("res://ui/sheet.gd").new().setup(_druid("2014", 8))
	root.add_child(sh)
	await _frames(3)
	Play.take_shape(sh.ch, "brown-bear", "Brown Bear", 34)
	sh._status_set("cond:Unconscious", true)
	await _frames(2)
	var line := "Your Wild Shape ends: you're unconscious, back in your own shape."
	ok("#26 Status: Unconscious on a bear says the shape ended", Play.shape(sh.ch).is_empty() and _labels(root).any(func(l): return str(l.text) == line) and not sh.ch.state.has("shapeEnded"),
		_labels(root).map(func(l): return str(l.text)).filter(func(x): return "Wild" in x or "shape" in x))
	sh._status_set("cond:Unconscious", false)
	Play.take_shape(sh.ch, "brown-bear", "Brown Bear", 34)
	if is_instance_valid(sh._toast_node):
		sh._toast_node.queue_free()
	await _frames(2)
	Play.set_condition(sh.ch, "Unconscious", true)  # as the DM's condition arrives (core/table_net.gd _fight_cond_in)
	sh.outside_hit(0)
	await _frames(2)
	ok("#26 the DM's Unconscious: said on the sheet too", _labels(root).any(func(l): return str(l.text) == line), _labels(root).map(func(l): return str(l.text)).filter(func(x): return "shape" in x))
	# The DM's hit that ends a 2014 beast's hit points: said too (it was lost with the sheet's rebuild).
	Play.set_condition(sh.ch, "Unconscious", false)
	Play.set_used(sh.ch, Play.wild_key(sh.ch), 0)
	Play.take_shape(sh.ch, "brown-bear", "Brown Bear", 34)
	if is_instance_valid(sh._toast_node):
		sh._toast_node.queue_free()
	await _frames(2)
	Play.damage(sh.ch, 36)
	sh.outside_hit(36)
	await _frames(2)
	ok("#26 (the same toast) the DM's hit ends the bear's hit points: \"…hit points ran out…\" shows",
		_labels(root).any(func(l): return str(l.text).begins_with("The Brown Bear's hit points ran out")), _labels(root).map(func(l): return str(l.text)).filter(func(x): return "shape" in x))
	sh.queue_free()
	await _frames(2)

# --- #27: leaving the shape early is a bonus action (SRD 5.1 "by using a bonus action on your turn";
# SRD 5.2 "leave the form early as a Bonus Action"), through the turn lock; out of a fight, free ---
func _leave() -> void:
	var Fight = load("res://core/fight.gd")
	var dr := _druid("2024", 4)
	dr["id"] = "dr27"
	var net = load("res://core/table_net.gd").get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.save_cb = func(): pass
	net.ch = dr
	net.role = "guest"  # at a table: the turn lock is on
	net.dm = "dm-elsewhere"
	var f: Dictionary = Fight.start([{"id": "d27", "name": "Wren", "owner": net.device_id()}, {"id": "g27", "name": "Goblin", "art": "goblin"}], net.device_id())
	Fight.set_init(f, "d27", 18, 14)
	Fight.set_init(f, "g27", 1, 1)
	Fight.next(f)
	net.fight = f
	net.turn = {}
	var sh = load("res://ui/sheet.gd").new().setup(dr)
	root.add_child(sh)
	var tu = load("res://ui/turn_ui.gd").new()
	root.add_child(tu)
	tu.set_character(dr, "obsidian")
	tu.active = true
	tu.net = net
	await _frames(6)
	var card := func() -> Node: return root.get_node_or_null("WildShape")
	var bonus_by := func() -> String: return str(net.my_turn().get("bonus_by", "")) if net.my_turn().get("bonus", false) else ""
	# The turn's Bonus → Wild Shape card: Leave the shape uses the bonus action.
	Play.take_shape(dr, "wolf", "Wolf", 11)
	ok("(test) my turn, a Wolf, the bonus action free", net.is_my_turn() and bonus_by.call() == "" and not Play.shape(dr).is_empty())
	tu._wild_shape("bonus")
	await _frames(3)
	if card.call() != null:
		_tap_text(card.call(), "Leave the shape")
	await _frames(3)
	ok("#27 2024, the card's Leave the shape in a fight: back in their own shape, the bonus action used", Play.shape(dr).is_empty() and bonus_by.call() == "Leave the shape", [Play.shape(dr), net.my_turn()])
	# Bonus action used: Leave says why and the wolf stays (the card's, and the shape's own card on Status).
	Play.take_shape(dr, "wolf", "Wolf", 11)
	tu._wild_shape("bonus")
	await _frames(3)
	if card.call() != null:
		_tap_text(card.call(), "Leave the shape")
	await _frames(3)
	ok("#27 …the bonus action used: Leave says why, still a wolf, the card closed", str(Play.shape(dr).get("key", "")) == "wolf" and str(net.alert.get("text", "")) == "Your bonus action is used." and card.call() == null,
		[Play.shape(dr), net.alert])
	sh._shape_info()
	await _frames(3)
	_tap_text(root, "Leave the shape")
	await _frames(3)
	ok("#27 the shape's card on Status: Leave goes through the turn (used: still a wolf)", str(Play.shape(dr).get("key", "")) == "wolf", Play.shape(dr))
	net.alert = {}
	sh._shape_info()
	await _frames(3)
	_tap_text(root, "Another beast")
	await _frames(3)
	ok("#27 …and its Another beast too (the bonus action used: no beasts, it says why)", card.call() == null and str(net.alert.get("text", "")) == "Your bonus action is used.", net.alert)
	if card.call() != null:
		card.call()._finish({"did": ""})
	net.turn = {}
	net.my_turn()
	sh._shape_info()
	await _frames(3)
	_tap_text(root, "Leave the shape")
	await _frames(3)
	ok("#27 a new turn: the shape's card's Leave uses the bonus action", Play.shape(dr).is_empty() and bonus_by.call() == "Leave the shape", [Play.shape(dr), net.my_turn()])
	# 2014, not a Moon druid: shaping takes the Action, leaving the bonus action. Action used: the card
	# still opens from Status to leave, and a new beast says the action is used.
	var d14 := _druid("2014", 4)
	d14["id"] = "d14"
	net.ch = d14
	net.turn = {}
	tu.set_character(d14, "obsidian")
	sh.queue_free()
	sh = load("res://ui/sheet.gd").new().setup(d14)
	root.add_child(sh)
	await _frames(4)
	Play.take_shape(d14, "wolf", "Wolf", 11)
	net.turn_use("action", "Dash")
	ok("(test) 2014 druid, a Wolf, the Action used", net.act_block("action") != "" and net.act_block("bonus") == "")
	ok("#27 2014, the Action used: Status's shape still opens the card (to leave)", sh._through_turn("shape") and card.call() != null, net.alert)
	await _frames(3)
	if card.call() != null:
		card.call()._pick = Play.wild_beasts(d14)[0]
		card.call()._show()
		await _frames(2)
		_tap_text(card.call(), "Become a " + str(Play.wild_beasts(d14)[0].name))
	await _frames(3)
	ok("#27 …a new beast with the Action used: no, it says why, still a wolf", str(Play.shape(d14).get("key", "")) == "wolf" and str(net.alert.get("text", "")) == "Your action is used." and card.call() == null,
		[Play.shape(d14), net.alert])
	sh._through_turn("shape")
	await _frames(3)
	if card.call() != null:
		_tap_text(card.call(), "Leave the shape")
	await _frames(3)
	ok("#27 …Leave the shape: done, with the bonus action", Play.shape(d14).is_empty() and bonus_by.call() == "Leave the shape", [Play.shape(d14), net.my_turn()])
	# Out of a fight: free, as before.
	net.fight = {}
	net.turn = {}
	Play.set_used(d14, Play.wild_key(d14), 0)
	Play.take_shape(d14, "wolf", "Wolf", 11)
	sh._shape_info()
	await _frames(3)
	_tap_text(root, "Leave the shape")
	await _frames(3)
	ok("#27 out of a fight: the shape's card's Leave, free", Play.shape(d14).is_empty(), Play.shape(d14))
	tu.queue_free()
	sh.queue_free()
	net.ch = {}
	net.role = ""
	await _frames(2)
