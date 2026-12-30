# Riding the steed in a fight, both years ("Mounted Combat": SRD 5.1 p. 99, SRD 5.2.1 p. 15; core/steed.gd): getting on or
# off takes half the rider's own speed, its feet are apart from theirs, its own Dash, Disengage and Dodge, the save to stay on
# it, and who an opportunity attack is at. With tests/turn_start_check.gd's table. Through tests/all.sh (ride): its own
# settings. -- OUT_DIR
extends "res://tests/turn_start_check.gd"

const Opp := preload("res://core/opp.gd")
const TurnUi := preload("res://ui/turn_ui.gd")
const DmCard2 := preload("res://ui/dm_card.gd")
const RIDES := 69

func _run() -> void:
	out = OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args().size() else "/tmp"
	net = Net.get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.save_cb = func(): pass
	for y in ["2014", "2024"]:
		await _feet(y)
		await _acts(y)
		await _seat_kept(y)
		await _whose(y)
	await _picks()
	if ran != RIDES:
		print("FAIL %d checks ran, not %d: one crashed on the way (or RIDES is old)" % [ran, RIDES])
		failed += 1
	print("ride: %d failed" % failed)
	quit(1 if failed else 0)

func _my_tok() -> Dictionary:
	for tk in me.maps[0].tokens:
		if tk.get("me", false):
			return tk
	return {}

func _its_tok() -> Dictionary:
	return net.table_token("sd1")

# A paladin of 30 ft on their turn, their steed (60 ft) right beside them.
func _paladin(y: String, on := false) -> void:
	await _hero_on(y)
	me.speeds = {"walk": 30}
	me.classes = [{"name": "Paladin", "level": 5}]
	Steed.start(me, Steed.make(me, "warhorse", "Celestial", 2, 6), "sd1")
	var at := _my_tok()
	me.maps[0].tokens = me.maps[0].tokens.slice(0, 2) + [{"id": "sd1", "name": "Steed", "of": net.my_id(), "steed": true, "art": "warhorse", "c": int(at.c) + 1, "r": int(at.r), "hp": 25, "hp_max": 25, "ac": 12}]
	if on:
		Steed.ride(me, true)
	mv.rebuild()
	_my_turn()
	ui._dirty = true
	await _frames(4)

func _left() -> int:
	return int(TurnUi.move_left(net.my_turn(), ui._turn_kit(), me)[0])

func _chip_now(n: String) -> Control:
	return ui.find_child(n, true, false)

func _told() -> String:
	return " ".join(mv._toast_node.find_children("*", "Label", true, false).map(func(l): return str(l.text))) if is_instance_valid(mv._toast_node) and not mv._toast_node.is_queued_for_deletion() else ""

func _feet(y: String) -> void:
	await _paladin(y)
	var tu: Dictionary = net.my_turn()
	ok(y + ": beside it, the bar offers the ride and its price", _chip_now("SteedRide") != null and _chip_now("SteedDash") == null and Steed.cost(me) == 15, Steed.cost(me))
	net.turn_moved(1, 5)
	mv._steed_ride(true)
	ok(y + ": on it: 15 of their own 30 ft, and its 60 are all there", Steed.riding(me) and int(tu.moved) == 20 and _left() == 60, [tu, _left()])
	net.turn_moved(4, 5)
	ok(y + ": its steps are its own", int(tu.moved) == 20 and Steed.moved(tu) == 20 and _left() == 40 and Steed.own_left(tu, me) == 10, tu)
	mv._steed_ride(false)
	ok(y + ": 10 ft left: not off again", Steed.riding(me) and int(tu.moved) == 20, _told())
	net.turn_use("action", "Dash")
	ok(y + ": their own Dash is theirs, not its", _left() == 40 and Steed.own_left(tu, me) == 40, [_left(), tu])
	mv._steed_ride(false)
	ok(y + (": once a turn" if y == "2014" else ": off again, for 15 more"), Steed.riding(me) == (y == "2014") and int(tu.moved) == (20 if y == "2014" else 35), [_told(), tu])
	ui._reset_move()
	ok(y + ": Reset: off it, every foot back, and the steed where it stood", not Steed.riding(me) and int(tu.moved) == 0 and Steed.moved(tu) == 0 and not tu.has("rode") and int(_its_tok().c) == int(_my_tok().c) + 1, [tu, _its_tok(), _my_tok()])
	_its_tok().c = int(_my_tok().c) + 4
	mv._steed_ride(true)
	ok(y + ": 20 ft away: not from here", not Steed.riding(me) and "within 5 ft" in _told(), _told())
	_its_tok().c = int(_my_tok().c) + 1
	Play.set_condition(me, "Grappled", true)
	mv._steed_ride(true)
	ok(y + ": held, speed 0: no", not Steed.riding(me) and "speed is 0" in _told(), _told())
	Play.set_condition(me, "Grappled", false)
	Play.set_condition(me, "Prone", true)
	mv._steed_ride(true)
	ok(y + ": Prone: stand up first", not Steed.riding(me) and "stand up" in _told(), _told())
	Play.set_condition(me, "Prone", false)
	net.fight.cur = str(net.fight.list[1].id)
	mv._steed_ride(true)
	ok(y + ": not on another's turn", not Steed.riding(me) and "your turn" in _told(), _told())
	mv._steed_ride(true, false, true)
	ok(y + ": …unless the DM says so", Steed.riding(me))
	mv._steed_ride(false, false, true)
	net.fight = {}
	mv._steed_ride(true)
	ok(y + ": outside a fight it's free, as before", Steed.riding(me))
	await _player_done()

func _acts(y: String) -> void:
	await _paladin(y, true)
	var tu: Dictionary = net.my_turn()
	ok(y + ": on it: its three and Get off, and no dropping prone", ["SteedDash", "SteedDisengage", "SteedDodge", "SteedRide"].all(func(n): return _chip_now(n) != null) and _chip_now("DropProne") == null)
	ui._steed_act("Dash")
	ok(y + ": its Dash: 120 ft, and their action is still theirs", _left() == 120 and tu.action == false and int(tu.dash) == 0, tu)
	ui._steed_act("Dodge")
	ok(y + ": one a turn", Steed.act(tu) == "Dash" and not _its_tok().has("dodge"))
	net.turn_moved(14, 5)
	ui._steed_act("Dash")
	ok(y + ": 70 ft gone: that Dash stays used", Steed.act(tu) == "Dash")
	Steed.part(tu).moved = 30
	ui._steed_act("Dash")
	ok(y + ": taken back with its feet unused", Steed.act(tu) == "" and _left() == 30)
	ui._more_for = str(tu.key)
	ui._action_list()
	await _frames(2)
	var words: Array = ui._pop.find_children("*", "Label", true, false).map(func(l): return str(l.text))
	ok(y + ": their own Dash and Disengage are under More, with a word on the steed's", words.any(func(w): return "after you get off" in w) and words.any(func(w): return "Your steed has its own Disengage" in w), words)
	ui._close_pop()
	ui._more_for = "-"
	ok(y + ": a walk of theirs asks for opportunity attacks", Opp.my_walk(net))
	net.turn_use("action", "Disengage")
	ok(y + ": their own Disengage isn't its", Opp.my_walk(net))
	ui._steed_act("Disengage")
	ok(y + ": its own is", not Opp.my_walk(net))
	ui._steed_act("Disengage")
	ui._steed_act("Dodge")
	ok(y + ": its Dodge is on its token, for the DM's card and its DEX saves", DmCard2._fight_conds(net, "sd1") == ["Dodging"] and DmCard2._fight_conds(net, "eri").is_empty()
		and load("res://core/save_edge.gd").at(net, _its_tok(), "dex").adv.size() == 1, [_its_tok(), DmCard2._fight_conds(net, "sd1")])
	ok(y + ": the turn's line has it", Steed.turn_said(tu, me) == ["the steed's Dodge", "rode 30 ft"], Steed.turn_said(tu, me))
	_my_turn()
	net.my_turn()
	ok(y + ": over as the next turn starts, and all its feet are back", DmCard2._fight_conds(net, "sd1").is_empty() and _left() == 60 and Steed.act(net.my_turn()) == "", _its_tok())
	await _player_done()

# Knocked Prone while riding: a DC 10 DEX save, or off it.
func _seat_kept(y: String) -> void:
	var seen := {}
	for i in 40:
		if seen.size() == 2:
			break
		await _paladin(y, true)
		seed(i)
		Play.set_condition(me, "Prone", true)
		for f in 60:  # (with no screen the roll box answers itself: tests/roll_box_check.gd has the box)
			await process_frame
			if "DC 10" in _told():
				break
		var total := int(_told().get_slice("= ", 1))
		seen[total >= 10] = [Steed.riding(me), Play.has_condition(me, "Prone"), total]
		await _player_done()
	ok(y + ": knocked Prone, 10 or more: still on it, and not Prone", seen.has(true) and seen[true].slice(0, 2) == [true, false], seen)
	ok(y + ": …less: off it, Prone", seen.has(false) and seen[false].slice(0, 2) == [false, true], seen)
	await _paladin(y, true)
	Play.set_condition(me, "Unconscious", true)
	await _frames(3)
	ok(y + ": unconscious: off, with no roll", not Steed.riding(me) and Play.has_condition(me, "Prone") and root.find_child("RollBox", true, false) == null, _told())
	await _player_done()
	# The steed knocked Prone: 2014 a reaction (or a fall), 2024 the save.
	await _paladin(y, true)
	net.reaction_used = false
	if y == "2014":
		mv._steed_down()
		await _frames(2)
		var btn: Control = null
		for l in root.find_children("*", "Label", true, false):
			if str(l.text) == "Use your reaction":
				btn = l
		_press_up(btn)
		await _frames(2)
		ok("2014: it falls: their reaction lands them on their feet", not Steed.riding(me) and not Play.has_condition(me, "Prone") and net.reaction_used, [_told(), net.reaction_used])
		Steed.ride(me, true)
		mv._steed_down()
		ok("2014: …the reaction gone: Prone beside it", not Steed.riding(me) and Play.has_condition(me, "Prone"), _told())
	await _player_done()

func _press_up(c: Control) -> void:
	while c is Label or c is MarginContainer or c is BoxContainer:
		c = c.get_parent()
	for down in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = down
		c.gui_input.emit(ev)

# Who the attack of opportunity is at.
func _whose(y: String) -> void:
	await _paladin(y, true)
	var mine := _my_tok()
	_its_tok().merge({"c": int(mine.c), "r": int(mine.r)}, true)
	var q := _question(mine)
	if y == "2014":
		ok("2014: the DM may pick the rider or the steed", q.get("mover_id") == "eri" and q.get("steed_id") == "sd1" and q.get("steed") == "Eri's steed", q)
	else:
		ok("2024: it's at the steed", q.get("mover_id") == "sd1" and q.get("mover") == "Eri's steed" and not q.has("steed_id"), q)
	Play.set_condition(me, "Invisible", true)
	for c in net.fight.list:
		if str(c.id) == "eri":
			c.conds = [{"n": "Invisible"}]
	ok(y + ": an invisible rider's steed is seen all the same", Opp.able(net, me.maps[0], mine, {"mine": true}).size() == 1)
	Steed.ride(me, false)
	ok(y + ": afoot and invisible: nobody's asked", Opp.able(net, me.maps[0], mine, {"mine": true}).is_empty())
	for c in net.fight.list:
		c.conds = []
	q = _question(mine)
	ok(y + ": afoot: at them, as ever", q.get("mover_id") == "eri" and not q.has("steed_id"), q)
	await _player_done()

func _question(mine: Dictionary) -> Dictionary:
	net._guest_players = [{"id": "dmdev", "name": "DM", "dm": true}, {"id": net.device_id(), "name": "Eri"}]
	net.role = "guest"
	net._dm = "dmdev"
	net._out.clear()
	Opp.ask(net, mine, {"foe": me.maps[0].tokens[1], "dev": "dmdev", "at": Vector2i(5, 5)})
	var got: Array = sent(net).filter(func(m): return m.get("t") == "relay" and m.m.get("t") == "opp_ask").map(func(m): return m.m.q)
	net.role = "host"
	return got[0] if got.size() else {}

# The DM's card, 2014: a tap picks the steed.
func _picks() -> void:
	await _paladin("2014", true)
	var c = load("res://ui/opp_card.gd").new()
	c.net = net
	c.t = ui.t
	c.q = {"id": "o1", "mover": "Eri", "mover_id": "eri", "steed": "Eri's steed", "steed_id": "sd1", "foe": "Wolf", "foe_id": "w1"}
	var row: Control = c._whom("Eri")
	root.add_child(row)
	await _frames(2)
	_press_up(row.find_child("OppWhom1", true, false))
	ok("the DM's card: a tap on the steed, and the attack goes at it", c.q.mover_id == "sd1" and c.q.mover == "Eri's steed", c.q)
	var cols := [0, 1].map(func(k): return row.find_child("OppWhom%d" % k, true, false).find_children("*", "Label", true, false)[0].label_settings.font_color)
	ok("…the picked one stands out", cols == [ui.t.text2, ui.t.accent], cols)
	_press_up(row.find_child("OppWhom0", true, false))
	ok("…and back to the rider", c.q.mover_id == "eri" and c.q.mover == "Eri", c.q)
	row.free()
	c.free()
	await _player_done()
