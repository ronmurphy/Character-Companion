# Lay on Hands (core/lay_hands.gd, ui/lay_hands.gd): the pool, what it takes by each year's free rules
# (SRD 5.1: an action, a poison or a disease, nothing for undead and constructs; SRD 5.2: a bonus
# action, Poisoned, six more at level 14), healing you, a player and a creature, and every way back.
# Through tests/all.sh (lay_hands): it needs its own settings.
extends SceneTree

const Net := preload("res://core/table_net.gd")
const LH := preload("res://core/lay_hands.gd")
const Play := preload("res://core/play.gd")
const Rules := preload("res://core/engine.gd")
const Bonus := preload("res://core/bonus.gd")
const Maker := preload("res://core/maker.gd")
const CombatLog := preload("res://ui/combat_log.gd")

const CHECKS := 64  # all of them: a crash half way isn't "0 failed"
const ME := {"kind": "me", "name": "You"}

var failed := 0
var ran := 0

func ok(name: String, cond: bool, got = null) -> void:
	ran += 1
	print(("PASS " if cond else "FAIL ") + name + ("" if cond else "  got: " + str(got)))
	if not cond:
		failed += 1

func pal(year: String, lv: int, more := {}) -> Dictionary:
	return {"id": "bee", "identity": {"name": "Bee"}, "meta": {"rules": year, "rulesSet": true}, "classes": [{"name": "Paladin", "level": lv, "hitDie": 10}],
		"abilities": {"cha": {"base": 16}, "con": {"base": 10}}, "hp": {"base": 40}, "state": {},
		"features": [{"name": "Lay On Hands" if year == "2024" else "Lay on Hands", "source": "Paladin", "description": "As a Bonus Action, you can touch a creature" if year == "2024" else "As an action, you can touch a creature"}],
		"resources": [{"name": "Divine Sense", "max": 4, "used": 0, "reset": "long"}, {"name": "Lay On Hands" if year == "2024" else "Lay on Hands", "max": 5 * lv, "used": 0, "reset": "long",
			"activation": "1 bonus action" if year == "2024" else "1 action"}], "items": [], "spells": []}.merged(more, true)

func _initialize() -> void:
	_run.call_deferred()

func _frames(n := 4) -> void:
	for i in n:
		await process_frame

func _run() -> void:
	_rules()
	_rows()
	_you()
	await _table()
	await _window()
	await _turn()
	if ran != CHECKS:
		print("FAIL %d checks ran, not %d: one crashed on the way (or CHECKS is old)" % [ran, CHECKS])
		failed += 1
	print("lay_hands: %d failed" % failed)
	quit(1 if failed else 0)

func _rules() -> void:
	var a := pal("2014", 5)
	var b := pal("2024", 5)
	ok("the pool: 5 × the level, by its name in either spelling", LH.left(a) == 25 and LH.left(b) == 25)
	ok("D&D Beyond's \"Lay on Hands: Healing Pool\" too", LH.left(pal("2014", 3, {"resources": [{"name": "Lay on Hands: Healing Pool", "max": 15, "used": 4, "reset": "long"}]})) == 11)
	ok("nobody else has one", LH.pool({"resources": [{"name": "Healing Light", "max": 5}]}).is_empty() and LH.left({}) == 0)
	for y in ["2014", "2024"]:
		var m: Dictionary = JSON.parse_string(JSON.stringify(Maker.make({"year": y, "class": "Paladin", "species": "Human", "level": 4})))
		ok("%s: a paladin made here has 20" % y, LH.left(m) == 20, m.get("resources"))
	ok("2014 an action, 2024 a bonus action", LH.turn(a) == "action" and LH.turn(b) == "bonus")
	ok("2014 ends a poison or a disease", LH.cures(a) == ["Poisoned", LH.DISEASE] and LH.cures(pal("2014", 14)).size() == 2)
	ok("2024 ends Poisoned, six more from level 14", LH.cures(b) == ["Poisoned"] and LH.cures(pal("2024", 13)).size() == 1 and LH.cures(pal("2024", 14)).size() == 7)
	ok("5 points for each, beside the hit points", LH.cost(10, []) == 10 and LH.cost(10, ["Poisoned"]) == 15 and LH.cost(0, ["Poisoned", "Blinded"]) == 10)
	ok("only known words from a message", LH.clean(["Poisoned", "Poisoned", "Rage", 7, null, "a disease"]) == ["Poisoned", "a disease"] and LH.clean("x") == [])
	ok("in words", LH.words(["Poisoned", "Blinded", "Stunned", LH.DISEASE]) == "ends Poisoned, Blinded and Stunned, cures a disease" and LH.words([]) == "")
	var sk := {"kind": "token", "id": "s", "name": "Skeleton", "tk": {"art": "skeleton", "ed": "2014"}}
	var gob := {"kind": "token", "id": "g", "name": "Goblin", "tk": {"art": "goblin", "ed": "2014"}}
	ok("2014: nothing for an undead", LH.why_not(a, sk).contains("undead") and LH.why_not(a, gob) == "", LH.why_not(a, sk))
	ok("2014: nor a construct", LH.why_not(a, {"kind": "token", "name": "Golem", "tk": {"art": "stone-golem", "ed": "2014"}}).contains("construct"))
	ok("2024 has no such line", LH.why_not(b, sk) == "")
	ok("the dead stay dead", LH.why_not(b, {"kind": "player", "name": "Eri", "state": "dead"}).contains("dead") and LH.why_not(b, {"kind": "player", "name": "Eri", "state": "down"}) == "")

func _rows() -> void:
	var b := pal("2024", 5)
	var rows: Array = Bonus.options(b, Rules.compute(b)).filter(func(e): return LH.is_name(str(e.name)))
	ok("2024: one row in the Bonus list, its own kind", rows.size() == 1 and rows[0].kind == "hands" and rows[0].ok and str(rows[0].line).contains("25"), rows)
	b.resources[1].used = 25
	rows = Bonus.options(b, Rules.compute(b)).filter(func(e): return LH.is_name(str(e.name)))
	ok("…greyed with the pool empty", rows.size() == 1 and not rows[0].ok)
	var a := pal("2014", 5)
	ok("2014: not a bonus action", Bonus.options(a, Rules.compute(a)).filter(func(e): return LH.is_name(str(e.name))).is_empty())

func _you() -> void:
	var a := pal("2014", 3, {"state": {"damage": 12}})
	Play.set_condition(a, "Poisoned", true)
	var g := LH.use(null, a, ME, 7, ["Poisoned"])
	ok("you: 7 hit points and Poisoned off, 12 of the 15 points", Rules.compute(a).hitPoints.current == Rules.compute(a).hitPoints.max - 5 and not Play.has_condition(a, "Poisoned") and LH.left(a) == 3, [g, LH.left(a)])
	ok("…and says what it did", int(g.healed) == 7 and g.cured == ["Poisoned"] and str(g.line).contains("ends Poisoned") and g.what == "Lay on Hands", g)
	var was := JSON.stringify(a)
	ok("more than the pool has: refused, nothing spent", LH.use(null, a, ME, 4).is_empty() and LH.use(null, a, ME, 0, ["Poisoned"]).is_empty() and JSON.stringify(a) == was)
	ok("nothing asked: nothing spent", LH.use(null, a, ME, 0).is_empty() and LH.use(null, a, ME, -5).is_empty() and JSON.stringify(a) == was)
	var b := pal("2024", 5)
	ok("2024 at level 5 can't end Blinded, or a disease", LH.use(null, b, ME, 0, ["Blinded", LH.DISEASE]).is_empty() and LH.left(b) == 25)
	Play.set_condition(b, "Poisoned", true)
	g = LH.use(null, b, ME, 0, ["Poisoned"])
	ok("5 points that end Poisoned heal nothing", LH.left(b) == 20 and int(g.healed) == 0 and not Play.has_condition(b, "Poisoned"), g)
	g = LH.use(null, b, ME, 0, ["Poisoned"])
	ok("Poisoned not on the sheet: said so", str(g.line).contains("(your sheet didn't have Poisoned)"), g)
	var c := pal("2024", 5, {"state": {"damage": 40, "deathSaves": {"success": 1, "fail": 3}}})
	ok("dead: refused, nothing spent", Play.heal_blocked(c) != "" and LH.use(null, c, ME, 5).is_empty() and LH.left(c) == 25)
	ok("giving points back, in words", Play.unspend(b, {"pool": "res:1", "n": 5}) == "5 points of Lay On Hands" and LH.left(b) == 20, LH.left(b))
	ok("…never more than was spent", Play.unspend(b, {"pool": "res:1", "n": 99}) == "5 points of Lay On Hands" and LH.left(b) == 25 and Play.unspend(b, {"pool": "res:1", "n": 5}) == "")

# At a table: another player's device, a creature on the DM's, the history, the DM's Undo.
func _table() -> void:
	var net = Net.get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.save_cb = func(): pass
	net.role = "host"
	var eri := pal("2014", 1, {"id": "eri", "identity": {"name": "Eri"}, "state": {"damage": 20}})
	net.ch = eri
	Play.set_condition(eri, "Poisoned", true)
	var hp0: int = Rules.compute(eri).hitPoints.current
	net.log_put({"id": "h1", "k": "heal", "who": "Bee", "to": "Eri", "what": "Lay on Hands", "n": 8, "cure": ["Poisoned"], "to_dev": Net.device_id(), "from_dev": "bee-dev"})
	net._heal_in({"id": "h1", "from": "Bee", "to": "Eri", "what": "Lay on Hands", "n": 8, "cure": ["Poisoned", "Rage"]})
	ok("Eri's device: +8 and Poisoned off", Rules.compute(eri).hitPoints.current == hp0 + 8 and not Play.has_condition(eri, "Poisoned"))
	var e: Dictionary = net.log_entry("h1")
	ok("the history keeps which came off", e.get("cured") == ["Poisoned"] and int(e.got) == 8, e)
	var said: String = _said(e)
	ok("…and says it", said.contains("+8 HP") and said.contains("ends Poisoned"), said)
	net._heal_fix_in("h1")
	ok("the DM's Undo: 8 less, Poisoned again", Rules.compute(eri).hitPoints.current == hp0 and Play.has_condition(eri, "Poisoned") and net.log_entry("h1").undone)
	net.log_put({"id": "h2", "k": "heal", "who": "Bee", "to": "Eri", "what": "Lay on Hands", "n": 0, "cure": ["Poisoned"], "to_dev": Net.device_id()})
	net._heal_in({"id": "h2", "from": "Bee", "to": "Eri", "what": "Lay on Hands", "n": 0, "cure": ["Poisoned"]})
	ok("only a poison ended: off, no hit points", not Play.has_condition(eri, "Poisoned") and Rules.compute(eri).hitPoints.current == hp0)
	said = _said(net.log_entry("h2"))
	ok("…the history says that alone", said.contains("ends Poisoned") and not said.contains("HP"), said)
	net._heal_fix_in("h2")
	ok("…and its Undo", Play.has_condition(eri, "Poisoned") and Rules.compute(eri).hitPoints.current == hp0)
	# The paladin's device: sent to a player, the points kept for the Undo.
	var bee := pal("2024", 5)
	net.ch = bee
	var g := LH.use(net, bee, {"kind": "player", "id": "eri-dev", "name": "Eri", "away": false}, 10, ["Poisoned"])
	e = net.log_entry(str(g.id))
	ok("sent to Eri: 10 and Poisoned, 15 points", LH.left(bee) == 10 and e.n == 10 and e.cure == ["Poisoned"] and e.to_dev == "eri-dev" and g.what == "Lay on Hands to Eri", [g, e])
	net._heal_back_in(str(g.id))
	ok("the DM takes it back: the 15 points too", LH.left(bee) == 25 and not net.heal_spent().has(str(g.id)))
	g = LH.use(net, bee, {"kind": "player", "id": "eri-dev", "name": "Eri", "away": true}, 5)
	ok("Eri's away: told out loud", str(g.line).contains("away") and net.log_entry(str(g.id)).get("told") == true and LH.left(bee) == 20)
	g = LH.use(net, bee, {"kind": "player", "id": "eri-dev", "name": "Eri", "away": true}, 0, ["Poisoned"])
	ok("…with what it ends", _said(net.log_entry(str(g.id))).contains("ends Poisoned · told out loud"), _said(net.log_entry(str(g.id))))
	g = LH.use(net, bee, {"kind": "other", "name": "Someone else"}, 5)
	ok("someone else: in the history only", net.log_entry(str(g.id)).to == "someone else" and LH.left(bee) == 10)
	# You at the table: one line, and its Undo.
	bee.state["damage"] = 9
	Play.set_condition(bee, "Poisoned", true)
	g = LH.use(net, bee, ME, 4, ["Poisoned"])
	e = net.log_entry(str(g.id))
	ok("yourself: one line with both", int(e.got) == 4 and e.cured == ["Poisoned"] and not e.get("told", false) and int(bee.state.damage) == 5, e)
	net._heal_fix_in(str(g.id))
	ok("…taken back", int(bee.state.damage) == 9 and Play.has_condition(bee, "Poisoned"))
	bee.resources[1].used = 0
	g = LH.use(net, bee, ME, 0, ["Poisoned"])
	e = net.log_entry(str(g.id))
	ok("yourself, the poison alone: its line has no hit points, not \"told\"", _said(e).contains("ends Poisoned") and not _said(e).contains("HP") and not e.get("told", false), [e, _said(e)])
	await _frames()

func _said(e: Dictionary) -> String:
	return " / ".join(CombatLog.words(e, load("res://ui/themes.gd").get_theme("obsidian"), true).map(func(x): return str(x)))

func _texts(n: Node, out := []) -> Array:
	if n is Label and n.is_visible_in_tree():
		out.append(n.text)
	for c in n.get_children():
		_texts(c, out)
	return out

func _tap(host: Node, nm: String) -> bool:
	var c = host.find_child(nm, true, false)
	if c == null:
		return false
	for on in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = on
		ev.position = c.size / 2.0
		ev.global_position = c.global_position + c.size / 2.0
		c.gui_input.emit(ev)
	return true

# On a phone held sideways the window's own buttons are in sight, whatever the list is scrolled to.
func _sideways(card: Control, btn: Control) -> bool:
	var up: Node = btn.get_parent() if btn != null else null
	while up != null and up != card:
		if up is ScrollContainer:
			return false
		up = up.get_parent()
	return up == card and card != null and card.get_global_rect().encloses(btn.get_global_rect()) and root.get_visible_rect().encloses(card.get_global_rect())

func _window() -> void:
	var net = Net.get_net(self)
	net.role = ""
	var bee := pal("2024", 5, {"state": {"damage": 9}})
	net.ch = bee
	var W = load("res://ui/lay_hands.gd")
	var got := []
	var open := func(): got.append(await W.ask(self, {}, bee))
	open.call()
	await _frames()
	var w = root.get_node("LayHands")
	ok("opens on you, with what you're missing", w._n == 9 and _texts(w).has("Heal 9") and _texts(w).has("25 of 25 left"), _texts(w))
	ok("Poisoned is offered, a level 5's others aren't", w.find_child("End_Poisoned", true, false) != null and w.find_child("End_Blinded", true, false) == null)
	var was := [root.size, root.content_scale_size]
	root.size = Vector2i(915, 412)
	root.content_scale_size = Vector2i(915, 412)
	w._fill()
	await _frames()
	ok("a phone held sideways: its buttons stay in sight", _sideways(w._card, w.find_child("Go", true, false)) and _sideways(w._card, w.find_child("Cancel", true, false)), w._card.get_global_rect())
	root.size = was[0]
	root.content_scale_size = was[1]
	_tap(w, "End_Poisoned")
	await _frames()
	ok("both: 14 points", _texts(w).has("Heal 9, end Poisoned") and _texts(w).has("Takes 14 points: 11 left after."), _texts(w))
	_tap(w, "All")
	await _frames()
	ok("All leaves the 5 for it", w._n == 20)
	_tap(w, "Up5")
	await _frames()
	ok("never past the pool", w._n == 20)
	_tap(w, "None")
	await _frames()
	ok("only the poison", _texts(w).has("End Poisoned") and _texts(w).has("Takes 5 points: 20 left after."), _texts(w))
	_tap(w, "Go")
	await _frames()
	ok("its answer", got.size() == 1 and got[0].n == 0 and got[0].cure == ["Poisoned"] and got[0].to.kind == "me" and root.get_node_or_null("LayHands") == null, got)
	open.call()
	await _frames()
	w = root.get_node("LayHands")
	_tap(w, "None")
	await _frames()
	_tap(w, "Go")
	await _frames()
	ok("nothing picked: the button waits", got.size() == 1)
	_tap(w, "Cancel")
	await _frames()
	ok("Cancel", got.size() == 2 and got[1].get("cancel") == true)
	# A 2024 level 14 paladin: what you have on, not the whole list.
	var hi := pal("2024", 14)
	Play.set_condition(hi, "Frightened", true)
	net.ch = hi
	(func(): got.append(await W.ask(self, {}, hi))).call()
	await _frames()
	w = root.get_node("LayHands")
	ok("level 14: Frightened, which is on you, and Poisoned", w._offers() == ["Poisoned", "Frightened"], w._offers())
	_tap(w, "Who_1")
	await _frames()
	ok("…someone else's aren't known here: all seven", w._offers().size() == 7 and w._n == 5)
	w._finish({"cancel": true})
	await _frames()

# In a fight, through the turn: marked, once, and "Not used after all".
func _turn() -> void:
	var net = Net.get_net(self)
	net.role = "guest"  # not the DM's device: the turn lock is for players
	net._dm = "dmdev"
	var ui = load("res://ui/turn_ui.gd").new()
	root.add_child(ui)
	ui.net = net
	ui.active = true
	for y in ["2024", "2014"]:
		var bee := pal(y, 5, {"state": {"damage": 12}})
		Play.set_condition(bee, "Poisoned", true)
		net.ch = bee
		net.turn = {}
		net.fight = {"on": true, "id": "f" + y, "round": 1, "cur": "t-bee", "list": [{"id": "t-bee", "name": "Bee", "dev": Net.device_id(), "conds": []}]}
		ui.set_character(bee, "obsidian")
		var kind := "bonus" if y == "2024" else "action"
		if y == "2014":
			ui._action_list()
			await _frames()
			ok("2014: in the Action list", ui.find_child("HandsChip", true, false) != null and _texts(ui.find_child("HandsChip", true, false)).any(func(x): return str(x).contains("25")), [ui.find_child("HandsChip", true, false), _texts(ui)])
		ui.lay_hands()
		await _frames()
		var w = root.get_node_or_null("LayHands")
		w._finish({"to": ME, "n": 10, "cure": ["Poisoned"]})
		await _frames()
		ok("%s: healed, 15 points, the %s used" % [y, kind], int(bee.state.damage) == 2 and LH.left(bee) == 10 and net.my_turn()[kind] == true and net.my_turn()["action" if kind == "bonus" else "bonus"] == false, net.my_turn())
		ui.lay_hands()
		await _frames()
		ok("%s: a second one this turn is stopped" % y, root.get_node_or_null("LayHands") == null and LH.left(bee) == 10)
		var back: String = ui._bonus_undo("act_undo" if kind == "action" else "bonus_undo")
		ok("%s: Not used after all: points, hit points and Poisoned back" % y, LH.left(bee) == 25 and int(bee.state.damage) == 12 and Play.has_condition(bee, "Poisoned") and back.contains("15 points"), [back, LH.left(bee), bee.state])
		ok("%s: …and the DM's Undo doesn't give them twice" % y, net.heal_spent().is_empty(), net.heal_spent())
	ui.queue_free()
	await _frames()
