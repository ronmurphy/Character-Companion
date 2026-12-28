# The rules Duet's SRD night list of 2026-12-20 found wrong: Rage never ended mid-fight; Great Weapon
# Fighting with real dice; carrying too much changed nothing; a Versatile weapon held in two hands.
# Run through tests/all.sh (srd_fixes2), in its own HOME.
extends SceneTree

const Play := preload("res://core/play.gd")
const Rules := preload("res://core/engine.gd")
const Effects := preload("res://core/effects.gd")
const Bonus := preload("res://core/bonus.gd")
const U := preload("res://core/util.gd")

var fails := 0

func ok(what: String, good: bool, got = "") -> void:
	print(("PASS " if good else "FAIL ") + what + ("" if good else "  got: " + str(got)))
	if not good:
		fails += 1

func _initialize() -> void:
	load("res://tests/roll_tap.gd").on(self)  # the roll box's Roll, pressed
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

static func _barb(year: String) -> Dictionary:
	return _pc(year, "Barbarian", 5, {"id": "barb" + year, "features": [{"name": "Rage", "description": "bonus action"}], "resources": [{"name": "Rage", "max": 3, "used": 0, "reset": "long"}]})

func _run() -> void:
	await _rage()
	await _gwf_real()
	_load()
	await _versatile()
	print("srd_fixes2: ", "all passed" if fails == 0 else "%d failed" % fails)
	quit(1 if fails else 0)

# --- 1. Rage's own clock: the turn's end, its minute (10 minutes in 2024), conditions ---
func _rage() -> void:
	var Fight = load("res://core/fight.gd")
	var net = load("res://core/table_net.gd").get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.role = ""
	net.save_cb = func(): pass
	var turn := func(f: Dictionary) -> void:  # the turn passes on, as the host's Next does
		Fight.next(f)
		net._rage_turns()
	# 2014: raged, then no attack and no damage: it ends with the turn.
	var b14 := _barb("2014")
	net.ch = b14
	var f: Dictionary = Fight.start([{"id": "a", "name": "Wren", "owner": net.device_id()}, {"id": "b", "name": "Goblin", "art": "goblin"}], net.device_id())
	Fight.set_init(f, "a", 18, 14)
	Fight.set_init(f, "b", 1, 1)
	net.fight = f
	turn.call(f)  # round 1, yours
	ok("2014: your turn", net.is_my_turn() and int(f.round) == 1, f)
	Effects.set_on(b14, "Rage", true)
	turn.call(f)  # the goblin's
	ok("2014: raged, no attack, no damage: it ends with your turn", not Effects.is_on(b14, "Rage"), b14.state)
	ok("…the banner says why, with an Undo", str(net.alert.get("kind", "")) == "rage_over" and str(net.alert.get("text", "")).contains("didn't attack") and net.alert.get("undo_rage", false) == true, net.alert)
	net.rage_undo()
	ok("Undo: raging again, no use spent", Effects.is_on(b14, "Rage") and int(b14.resources[0].used) == 1, b14)
	Play.damage(b14, 4)  # the goblin hits
	turn.call(f)  # round 2, yours
	turn.call(f)  # the goblin's
	ok("2014: hit since your last turn: Rage goes on", Effects.is_on(b14, "Rage"), b14.state)
	turn.call(f)  # round 3, yours
	net.turn = {}
	net.turn_use("attack")  # the turn bar's "Just mark it"
	turn.call(f)
	ok("2014: you attacked (marked in the turn bar, real dice): Rage goes on", Effects.is_on(b14, "Rage"), b14.state)
	Effects.rage_kept(b14, "attack", false)  # an opportunity attack on the goblin's turn
	turn.call(f)  # round 4, yours: no attack
	turn.call(f)
	ok("2014: an attack between your turns counts too", Effects.is_on(b14, "Rage"), b14.state)
	# Its minute: started in round 1 (put back by Undo), it's up when round 11 comes.
	for i in 6:
		Play.damage(b14, 1)
		turn.call(f)
		turn.call(f)
	ok("2014: round 10: still raging", int(f.round) == 10 and Effects.is_on(b14, "Rage"), [f.round, b14.state])
	Play.damage(b14, 1)
	turn.call(f)  # round 11, yours
	ok("2014: round 11: its minute is up", int(f.round) == 11 and not Effects.is_on(b14, "Rage") and str(net.alert.get("text", "")).contains("minute is up"), [f.round, net.alert])
	# Conditions: 2014 ends it only when knocked unconscious.
	Effects.set_on(b14, "Rage", true)
	Play.set_condition(b14, "Stunned", true)
	ok("2014: Stunned: still raging", Effects.is_on(b14, "Rage"))
	Play.set_condition(b14, "Stunned", false)
	Play.set_condition(b14, "Unconscious", true)
	ok("2014: Unconscious: Rage ends", not Effects.is_on(b14, "Rage"))
	Play.set_condition(b14, "Unconscious", false)

	# 2024: lasts until the end of your next turn; an attack, a Grapple or Shove, or a bonus action
	# extends it; damage doesn't.
	var b24 := _barb("2024")
	net.ch = b24
	net._rage_key = ""
	var g: Dictionary = Fight.start([{"id": "a", "name": "Wren", "owner": net.device_id()}, {"id": "b", "name": "Goblin", "art": "goblin"}], net.device_id())
	Fight.set_init(g, "a", 18, 14)
	Fight.set_init(g, "b", 1, 1)
	net.fight = g
	turn.call(g)  # round 1, yours
	Effects.set_on(b24, "Rage", true)
	turn.call(g)
	ok("2024: raged this turn, no attack: on until the end of your next turn", Effects.is_on(b24, "Rage"), b24.state)
	Play.damage(b24, 5)
	turn.call(g)  # round 2, yours
	var saved: Dictionary = g.duplicate(true)  # the fight before the Next (the DM's Undo)
	turn.call(g)
	ok("2024: hit, but no attack nor bonus action on your turn: Rage ends", not Effects.is_on(b24, "Rage"), b24.state)
	ok("…the banner says what keeps it", str(net.alert.get("text", "")).contains("bonus action"), net.alert)
	net.fight = saved  # the DM's Undo of that Next: your turn again
	g = saved
	net._rage_turns()
	ok("the DM's Undo of the Next: your turn again, raging again", net.is_my_turn() and Effects.is_on(b24, "Rage"), b24.state)
	var ka: Dictionary = {}
	for e in Bonus.options(b24, Rules.compute(b24)):
		if str(e.name) == "Rage":
			ka = e
	ok("2024 raging: the bonus list's Rage row offers Keep raging", ka.get("btns", []) == ["Keep raging"] and ka.get("ok", false) == true, ka)
	Effects.rage_kept(b24, "bonus", true)
	turn.call(g)
	ok("2024: Keep raging (a bonus action): still raging", Effects.is_on(b24, "Rage"), b24.state)
	turn.call(g)  # round 3, yours
	Effects.rage_kept(b24, "attack", false)  # not on your turn: doesn't count in 2024
	turn.call(g)
	ok("2024: an attack off your turn doesn't extend it", not Effects.is_on(b24, "Rage"), b24.state)
	# The party split: the DM goes to the other room's fight mid-turn: your turn isn't over.
	turn.call(g)  # round 4, yours
	Effects.set_on(b24, "Rage", true)
	var other: Dictionary = Fight.start([{"id": "c", "name": "Orc", "art": "orc"}], net.device_id())
	var mine: Dictionary = net.fight
	net.fight = other
	net._rage_turns()
	net.fight = mine
	net._rage_turns()
	ok("the DM away at another fight and back: still your turn, still raging", net.is_my_turn() and Effects.is_on(b24, "Rage") and net._rage_key != "", [net._rage_key, b24.state])
	Play.set_condition(b24, "Stunned", true)
	ok("2024: Stunned (Incapacitated): Rage ends", not Effects.is_on(b24, "Rage"))
	Play.set_condition(b24, "Stunned", false)
	# A fighter (no Rage): nothing kept on them.
	var fi := _pc("2014")
	Play.damage(fi, 3)
	Effects.rage_kept(fi, "attack", true)
	ok("no Rage feature: nothing kept", not fi.state.has("rageKept"), fi.state)
	net.fight = {}
	net._rage_key = ""
	net.ch = {}

const GS := {"name": "Greatsword", "equipped": true, "weapon": {"category": "martial", "attack": "melee", "damage": "2d6", "damageType": "slashing", "properties": ["Heavy", "Two-Handed"], "baseType": "Greatsword"}}

func _attack(ch: Dictionary, n: String) -> Dictionary:
	for a in Rules.compute(ch).attacks:
		if str(a.name) == n:
			return a
	return {}

func _labels(n: Node) -> Array:
	return n.find_children("*", "Label", true, false)

# --- 3. Great Weapon Fighting with real dice: the pad says how to count them ---
func _gwf_real() -> void:
	var RollPad = load("res://ui/roll_pad.gd")
	RollPad.set_real_dice(true)
	for y in ["2024", "2014"]:
		var gw := _pc(y, "Fighter", 1, {"features": [{"name": "Great Weapon Fighting"}], "items": [GS.duplicate(true)]})
		var sh = load("res://ui/sheet.gd").new().setup(gw)
		root.add_child(sh)
		await _frames()
		var out := [[]]
		var go := func():
			out[0] = await sh._damage_roll(_attack(gw, "Greatsword"), false)
		go.call()
		await _frames(4)
		var said := ""
		for pd in root.get_children():
			if pd.get_script() == RollPad:
				for l in _labels(pd):
					if str(l.text).begins_with("Great Weapon Fighting"):
						said = str(l.text)
				pd._finish({"n": 9, "total": 12})
		await _frames(4)
		var want := "count any 1 or 2 as a 3" if y == "2024" else "roll any 1 or 2 again"
		ok("%s Great Weapon Fighting, real dice: the pad says \"%s\"" % [y, want], said.contains(want) and (out[0] as Array).size() > 1 and int(out[0][1]) == 12, [said, out[0]])
		sh.queue_free()
		await _frames()
	var plain := _pc("2024", "Fighter", 1, {"items": [GS.duplicate(true)]})
	var sp = load("res://ui/sheet.gd").new().setup(plain)
	root.add_child(sp)
	await _frames()
	sp._damage_roll(_attack(plain, "Greatsword"), false)
	await _frames(4)
	var any := false
	for pd in root.get_children():
		if pd.get_script() == RollPad:
			any = any or _labels(pd).any(func(l): return str(l.text).begins_with("Great Weapon Fighting"))
			pd._finish({"cancel": true})
	await _frames(4)
	ok("without the style: no such line", not any)
	sp.queue_free()
	RollPad.set_real_dice(false)
	await _frames()

# --- 4. Carrying: the Gear tab's encumbrance now changes speed and rolls ---
func _load() -> void:
	var rock := func(lb: float) -> Dictionary:
		return {"id": "rk", "name": "Rocks", "weight": lb, "quantity": 1}
	# STR 16: the variant rule, encumbered over 80 lb, heavily over 160, capacity 240.
	var vc := _pc("2014", "Fighter", 1, {"gearRules": {"encumbrance": "variant"}})
	ok("light: speed 30, no disadvantage", _walk(vc) == 30 and Play.d20_effects(vc, "check", "str").dis.is_empty())
	vc.items = [rock.call(100.0)]
	ok("variant, encumbered (100 lb): speed 20, no disadvantage", _walk(vc) == 20 and Play.d20_effects(vc, "save", "dex").dis.is_empty(), [_walk(vc), Rules.compute(vc).weight.status])
	vc.items = [rock.call(200.0)]
	var fx: Dictionary = Play.d20_effects(vc, "check", "str")
	ok("variant, heavily (200 lb): speed 10", _walk(vc) == 10, _walk(vc))
	ok("…disadvantage on STR, DEX and CON checks and saves, initiative too", "Heavily encumbered" in fx.dis and "Heavily encumbered" in Play.d20_effects(vc, "save", "con").dis \
		and "Heavily encumbered" in Play.d20_effects(vc, "init").dis and Play.d20_effects(vc, "save", "wis").dis.is_empty(), fx)
	var sh = load("res://ui/sheet.gd").new().setup(vc)
	root.add_child(sh)
	var dex_hit: Array = await sh._hit_roll(3, "Shortbow", {"ab": "dex", "name": "Shortbow"})
	var spell_hit: Array = await sh._hit_roll(5, "Fire Bolt", {"ab": "", "kind": "spell", "name": "Fire Bolt"})
	ok("…a Dexterity attack has it, a spell attack doesn't", (dex_hit[3] as Array).any(func(x): return str(x[0]).contains("Heavily encumbered")) \
		and not (spell_hit[3] as Array).any(func(x): return str(x[0]).contains("Heavily encumbered")), [dex_hit, spell_hit])
	sh.queue_free()
	vc.items = [rock.call(300.0)]
	ok("over capacity (300 of 240 lb): speed 5", _walk(vc) == 5, _walk(vc))
	# The standard rule (both years): nothing until over capacity, then 5 ft.
	for y in ["2014", "2024"]:
		var st := _pc(y, "Fighter", 1, {"items": [rock.call(200.0)]})
		ok("%s standard rule, 200 lb: speed 30, no disadvantage" % y, _walk(st) == 30 and Play.d20_effects(st, "check", "str").dis.is_empty(), _walk(st))
		st.items = [rock.call(250.0)]
		ok("%s over capacity (250 of 240 lb): speed 5, no disadvantage" % y, _walk(st) == 5 and Play.d20_effects(st, "check", "str").dis.is_empty(), _walk(st))
	var off := _pc("2014", "Fighter", 1, {"gearRules": {"encumbrance": "none"}, "items": [rock.call(400.0)]})
	ok("encumbrance off (D&D Beyond's setting): speed 30", _walk(off) == 30)
	var boots := _pc("2014", "Fighter", 1, {"gearRules": {"encumbrance": "variant"}, "items": [rock.call(100.0)],
		"modifiers": [{"type": "bonus", "subType": "speed", "value": 0, "noSlow": true}]})
	ok("Boots of Striding and Springing: no slowing for weight", _walk(boots) == 30, _walk(boots))

func _walk(ch: Dictionary) -> int:
	for s in Rules.compute(ch).speeds:
		if str(s.type) == "walk":
			return int(s.value)
	return 0

# --- 2. A Versatile weapon in two hands (the pick B of mockups/shots/app/versatile-options.jpg) ---
const LS := {"id": "ls1", "name": "Longsword", "equipped": true, "weapon": {"category": "martial", "attack": "melee", "damage": "1d8", "damageType": "slashing", "properties": ["Versatile"], "baseType": "Longsword", "versatile": "1d10"}}
const SP := {"id": "sp1", "name": "Spear", "equipped": true, "weapon": {"category": "simple", "attack": "melee", "damage": "1d6", "damageType": "piercing", "properties": ["Thrown", "Versatile"], "baseType": "Spear", "versatile": "1d8", "range": 20, "longRange": 60}}
const SH := {"id": "sh1", "name": "Shield", "equipped": true, "armor": {"type": "shield", "ac": 2}}

func _versatile() -> void:
	for y in ["2014", "2024"]:
		# Thrown, and saved without its range (typed in, from a PDF): its kind's own, or an improvised one's.
		var bare := func(n: String, more := {}): return {"id": "b1", "name": n, "equipped": true, "weapon": {"category": "simple", "attack": "melee", "damage": "1d6", "damageType": "piercing", "properties": ["Thrown"], "baseType": n, "range": null, "longRange": null}.merged(more, true)}
		for x in [["Javelin", {}, "Range (30/120)", [30, 120]], ["Moon Disc", {}, "Range (20/60)", [20, 60]], ["Moon Disc", {"range": 40.0}, "Range (40)", [40, 40]], ["Spear", {"range": 20, "longRange": 60}, "Range (20/60)", [20, 60]]]:
			var thr := _attack(_pc(y, "Fighter", 1, {"items": [bare.call(x[0], x[1])]}), x[0])
			var TP = load("res://ui/target_pick.gd")
			ok("%s %s %s: %s, and the app aims that far" % [y, x[0], x[1], x[2]], str(thr.notes).contains(x[2]) and not str(thr.notes).contains("null") and [TP.attack_reach(thr), TP.attack_reach_max(thr)] == x[3], thr.notes)
		var g := _pc(y, "Fighter", 1, {"features": [{"name": "Great Weapon Fighting"}], "items": [LS.duplicate(true), SP.duplicate(true)]})
		var a := _attack(g, "Longsword")
		ok("%s GWF, nothing in the other hand: Longsword in two hands, 1d10+3, Great Weapon Fighting" % y,
			str(a.damage).begins_with("1d10+3 ") and str(a.get("gwf", "")) == y and int(a.get("hands", 0)) == 2 and str(a.notes).contains("two hands"), a)
		var sp := _attack(g, "Spear")
		var Sheet = load("res://ui/sheet.gd")
		ok("%s the Spear in two hands: 1d8+3, GWF; thrown (out of reach), one hand: 1d6+3, no GWF" % y, str(sp.damage).begins_with("1d8+3 ") and sp.has("gwf")
			and str(Sheet.throw_line(sp, true).damage).begins_with("1d6+3 ") and not Sheet.throw_line(sp, true).has("gwf") and str(Sheet.throw_line(sp, false).damage).begins_with("1d8+3 "), sp)
		g.state["hands"] = {"ls1": 1}
		a = _attack(g, "Longsword")
		ok("%s the player's pick, one hand: 1d8+3, no Great Weapon Fighting" % y, str(a.damage).begins_with("1d8+3 ") and not a.has("gwf") and int(a.hands) == 1, a)
		g.items.append(SH.duplicate(true))
		g.state.erase("hands")
		a = _attack(g, "Longsword")
		ok("%s a shield on: one hand, 1d8+3, no Great Weapon Fighting, can't switch" % y, str(a.damage).begins_with("1d8+3 ") and not a.has("gwf") and str(a.get("handsLock", "")) == "shield", a)
		var du := _pc(y, "Fighter", 1, {"features": [{"name": "Dueling"}], "items": [LS.duplicate(true)]})
		a = _attack(du, "Longsword")
		ok("%s Dueling: one hand by itself, 1d8+5" % y, str(a.damage).begins_with("1d8+5 ") and int(a.hands) == 1, a)
		du.state["hands"] = {"ls1": 2}
		a = _attack(du, "Longsword")
		ok("%s Dueling, two hands picked: 1d10+3, no Dueling" % y, str(a.damage).begins_with("1d10+3 ") and not str(a.notes).contains("Dueling"), a)
	var plain := _pc("2014", "Fighter", 1, {"items": [{"id": "gs1"}.merged(GS)]})
	ok("a Two-Handed weapon: no hands tag", not _attack(plain, "Greatsword").has("hands"))
	# The sheet's tag: a tap switches it; with a shield, it says so and doesn't switch.
	var g2 := _pc("2014", "Fighter", 1, {"features": [{"name": "Great Weapon Fighting"}], "items": [LS.duplicate(true)]})
	var sh = load("res://ui/sheet.gd").new().setup(g2)
	root.add_child(sh)
	await _frames()
	var tag: Node = sh.find_child("HandsTag", true, false)
	ok("the sheet: the Longsword's row has \"two hands ⇄\"", tag != null and _labels(tag).any(func(l): return str(l.text) == "two hands  ⇄"))
	if tag != null:
		_tap(tag)
	await _frames()
	ok("…a tap: one hand, 1d8+3, kept for that weapon", int(U.dg(g2.state, "hands").get("ls1", 0)) == 1 and str(_attack(g2, "Longsword").damage).begins_with("1d8+3 ")
		and sh.find_child("HandsTag", true, false) != null and _labels(sh.find_child("HandsTag", true, false)).any(func(l): return str(l.text) == "one hand  ⇄"), g2.state)
	g2.items.append(SH.duplicate(true))
	sh.rebuild()
	await _frames()
	tag = sh.find_child("HandsTag", true, false)
	ok("…a shield on: \"one hand · shield\"", tag != null and _labels(tag).any(func(l): return str(l.text) == "one hand · shield"))
	if tag != null:
		_tap(tag)
	await _frames()
	ok("…and a tap changes nothing", int(U.dg(g2.state, "hands").get("ls1", 0)) == 1 and str(_attack(g2, "Longsword").damage).begins_with("1d8+3 "))
	sh.queue_free()
	await _frames()

func _tap(c: Node) -> void:
	for down in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = down
		(c as Control).gui_input.emit(ev)
