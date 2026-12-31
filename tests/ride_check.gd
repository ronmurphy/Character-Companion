# Riding the steed in a fight, both years ("Mounted Combat": SRD 5.1 p. 99, SRD 5.2.1 p. 15; core/steed.gd): getting on or
# off takes half the rider's own speed, its feet are apart from theirs, its own Dash, Disengage and Dodge, the save to stay on
# it, and who an opportunity attack is at. With tests/turn_start_check.gd's table. Through tests/all.sh (ride): its own
# settings. -- OUT_DIR
extends "res://tests/turn_start_check.gd"

const Opp := preload("res://core/opp.gd")
const TurnUi := preload("res://ui/turn_ui.gd")
const DmCard2 := preload("res://ui/dm_card.gd")
const WalkBar := preload("res://ui/walk_bar.gd")
const RIDES := 152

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
		await _taken_back(y)
		await _said_right(y)
		await _walking(y)
		await _in_hand(y)
	await _picks()
	await _card_up()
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

# ---------- what the review of 2026-12-29 found ----------

func _taken_back(y: String) -> void:
	# A drop to 0 hit points, and the DM's Undo of it.
	await _paladin(y, true)
	net.take_hit({"id": "h1", "from": "Wolf", "dmg": _php(), "type": "piercing"})
	await _frames(4)
	ok(y + ": dropped to 0: off it, Prone", not Steed.riding(me) and Play.has_condition(me, "Prone") and Play.has_condition(me, "Unconscious"), Play.conditions(me))
	net._fix("h1", -1, "Undo")
	await _frames(4)
	ok(y + ": …the DM's Undo: in the saddle again, nothing on them", Steed.riding(me) and Play.conditions(me).is_empty(), [Steed.riding(me), Play.conditions(me), _php()])
	net.take_hit({"id": "h2", "from": "Wolf", "dmg": _php(), "type": "piercing"})
	await _frames(4)
	Play.heal(me, 5)
	Play.long_rest(me)
	ok(y + ": dropped, healed, a long rest: on their feet, and not on it", not Steed.riding(me) and Play.conditions(me).is_empty() and not me.state.has("unseated"), Play.conditions(me))
	await _player_done()
	await _paladin(y, true)
	net.take_hit({"id": "h3", "from": "Wolf", "dmg": _php(), "type": "piercing"})
	await _frames(4)
	Play.heal(me, 5)
	Play.set_condition(me, "Prone", false)
	net._fix("h3", -1, "Undo")
	ok(y + ": up and about since: an Undo then doesn't seat them", not Steed.riding(me), me.state.get("unseated"))
	await _player_done()
	# Reset after a fall: the steed comes back too; an undone fall leaves no trace.
	for undone in [false, true]:
		await _paladin(y, true)
		var tu: Dictionary = net.my_turn()
		var from: Array = tu.from.duplicate()
		var mine := _my_tok()
		mine.c = int(mine.c) + 4
		_its_tok().merge({"c": mine.c, "r": mine.r}, true)
		net.turn_moved(4, 5)
		if undone:
			net.take_hit({"id": "h4", "from": "Wolf", "dmg": _php(), "type": "piercing"})
			await _frames(4)
			net._fix("h4", -1, "Undo")
			await _frames(4)
		else:
			mv._steed_fall("You fall off.")
		ui._reset_move()
		net._steed_tick(Steed.of(me))
		ok(y + (": a fall undone, then Reset: riding, both at the start" if undone else ": a fall, then Reset: both at the start, off it still"), Steed.riding(me) == undone and [int(_its_tok().c), int(_its_tok().r)] == from
			and [int(_my_tok().c), int(_my_tok().r)] == from, [Steed.riding(me), from, _its_tok(), _my_tok()])
		await _player_done()

func _said_right(y: String) -> void:
	# In the air as the turn began, then walked on it: down.
	await _paladin(y, true)
	var tu: Dictionary = net.my_turn()
	tu["up"] = true
	ok(y + ": up there till it moves", TurnDue.up(tu))
	net.turn_moved(4, 5)
	ok(y + ": …its steps on the ground bring them down", not TurnDue.up(tu), tu)
	# Its Dodge, lost on the way, or taken back before the first answer.
	net._summon_send({"op": "gone", "id": "nobody"})
	Steed.part(tu).act = "Dodge"
	net._steed_dodge_tick()
	ok(y + ": a Dodge the table never got: said again", _its_tok().has("dodge"), _its_tok())
	Steed.part(tu).act = ""
	net._steed_dodge_tick()
	ok(y + ": …and one that isn't so: taken off", not _its_tok().has("dodge"), _its_tok())
	net.role = "guest"
	net._tcp = StreamPeerTCP.new()
	net._out.clear()
	ui._steed_act("Dodge")
	ui._steed_act("Dodge")
	net._steed_dodge_tick()
	var said: Array = sent(net).filter(func(m): return m.get("t") == "summon").map(func(m): return m.get("dodge"))
	ok(y + ": a guest's two quick taps: on, then off", said == [true, false], said)
	Steed.part(tu).act = "Dodge"
	for i in 30:
		net._steed_dodge_tick()
		net._dodge_said.ms = int(net._dodge_said.ms) - 4000
	said = sent(net).filter(func(m): return m.get("t") == "summon")
	ok(y + ": a host that doesn't know it: not told for ever", said.size() == 20, said.size())
	net._tcp = null
	net.role = "host"
	# Paused, or surprised (2014): no ride, none of its actions.
	Steed.part(tu).act = ""
	net.frozen = true
	ui._steed_act("Dash")
	mv._steed_ride(false)
	ok(y + ": paused by the DM: no action of its, and no getting off", Steed.act(tu) == "" and Steed.riding(me) and "Paused" in _told(), [tu, _told()])
	net.frozen = false
	# Its own attack while they ride it.
	mv.steed_attack({"name": "Kick", "hit": 5, "dice": "1d6", "type": "bludgeoning"})
	await _frames(2)
	ok(y + (": ridden, it has no attack" if y == "2024" else ": ridden, its attack is the rider's call"), ("only the Dash" in _told()) == (y == "2024"), _told())
	for p in root.get_children():
		if p.is_in_group("cc_popup"):
			p.queue_free()
	# Who the opportunity attack was at, as they hear it.
	ok(y + ": \"on your steed\" when it's at it", [Opp.said_me(net, "Wolf", true, false), Opp.said_me(net, "Wolf", true, true), Opp.said_me(net, "Wolf", false, true)]
		== ["Wolf makes an opportunity attack on your steed." if y == "2024" else "Wolf makes an opportunity attack on you.", "Wolf makes an opportunity attack on your steed.", "Wolf lets you go."], Opp.said_me(net, "Wolf", true, false))
	await _player_done()
	if y == "2024":
		return
	# 2014's reaction as it falls: the last fight's doesn't count, and one they can't take isn't offered.
	await _paladin(y, true)
	net.reaction_used = true
	net._react_fight = "another"
	mv._steed_down()
	await _frames(2)
	ok("2014: a reaction spent in the last fight: still offered", Steed.riding(me) and root.find_children("*", "Label", true, false).any(func(l): return str(l.text) == "Use your reaction"), _told())
	await _player_done()
	await _paladin(y, true)
	net.reaction_used = false
	net.my_entry()["surp"] = "2014"
	net.fight.round = 1
	var early: bool = net.surprised()
	mv._steed_down()
	ok("2014: surprised: they fall with it", early and not Steed.riding(me) and Play.has_condition(me, "Prone"), [early, net.my_entry()])
	await _player_done()

# The DM's card on their screen, 2014.
func _card_up() -> void:
	var q := {"id": "o1", "mover": "Eri", "mover_id": "eri", "steed": "Eri's steed", "steed_id": "sd1", "foe": "Wolf", "foe_id": "w1", "from_dev": "d1"}
	var Card = load("res://ui/opp_card.gd")
	await _paladin("2014", true)
	net.dm = ""  # the DM's device
	var mine := _my_tok()
	q["at"] = [int(mine.c), int(mine.r)]
	var c = Card.open(self, net, q.duplicate(true))
	await _frames(2)
	ok("the card is up, with the two to pick from", c != null and c._two != null, net.is_dm())
	_press_up(c.find_child("OppWhom1", true, false))
	var again = Card.open(self, net, q.duplicate(true).merged({"id": "o2"}, true))
	await _frames(2)
	ok("the steed picked, and the same one asked again: the new question alone", again != c and again.q.id == "o2" and again.later.is_empty() and (not is_instance_valid(c) or c._sent), again.q)
	_press_up(again.find_child("OppWhom1", true, false))
	again._picked = "Bite"
	again._hint = Label.new()
	again.add_child(again._hint)
	net.host_rec().tokens = net.host_rec().tokens.filter(func(tk): return str(tk.id) != "sd1")
	await _frames(2)
	ok("the steed gone with the attack waiting: it isn't turned on the rider", again._picked == "" and again.q.mover_id == "eri" and not again._two.visible and "steed is gone" in again._hint.text, [again._picked, again.q])
	again._answer(false)
	await _frames(2)
	c = Card.open(self, net, q.duplicate(true))
	ok("…asked once it's gone: at the rider, nothing to pick", c != null and c._two == null and c.q.mover_id == "eri", c)
	if c != null:
		c._answer(false)
	await _player_done()
	await _paladin("2014", true)
	net.dm = ""
	for e in net.fight.list:
		if str(e.id) == "w1":
			e.conds = [{"n": "Charmed"}]
			e["src"] = {"Charmed": {"id": "eri"}}
	c = Card.open(self, net, q.duplicate(true))
	ok("Charmed by the rider: at the steed, nothing to pick", c != null and c._two == null and c.q.mover_id == "sd1", c)
	if c != null:
		c._answer(false)
	await _player_done()

# Outside a fight (the user, 2026-12-30: "add in to the bottom turn move if a steed is active, a dismount steed button"):
# on the walking bar, by the DM's Turns and by their Speed alike.
func _bar_chip() -> Control:
	var r: Control = WalkBar.row(net, load("res://ui/themes.gd").get_theme("obsidian"))
	root.add_child(r)
	return r.find_child("WalkSteed", true, false)

func _walking(y: String) -> void:
	await _paladin(y, true)
	net.fight = {}
	for by in ["walk", "pace"]:
		net.walk = {"on": true, "cur": net.my_id(), "n": 1} if by == "walk" else {}
		net.pace = {"on": true, "n": 1, "done": []} if by == "pace" else {}
		if not Steed.riding(me):
			Steed.ride(me, true)
		var was := WalkBar.state_key(net)
		var c := _bar_chip()
		ok("%s, %s: riding: Get off your steed" % [y, by], WalkBar.shows(net) and c != null and _bar_words(c) == "Get off your steed", _bar_words(c) if c != null else null)
		if c == null:
			continue
		_press_up(c)
		await _frames(2)
		ok("…a tap: off it, no feet spent, and the bar is made again", not Steed.riding(me) and not _told().contains("of your own movement") and WalkBar.state_key(net) != was, _told())
		c = _bar_chip()
		ok("…beside it: Ride your steed, and a tap gets on", c != null and _bar_words(c) == "Ride your steed" and _pressed(c) and Steed.riding(me), _bar_words(c) if c != null else null)
	Steed.ride(me, false)
	_its_tok().c = int(_my_tok().c) + 6
	ok(y + ": far from it: no button", _bar_chip() == null)
	Steed.ride(me, true)
	net.dm = net.my_id()
	ok(y + ": not on the DM's bar", _bar_chip() == null)
	net.dm = "dmdev"
	Steed.end(me)
	ok(y + ": no steed: no button", _bar_chip() == null)
	for r in root.get_children().filter(func(x): return x.find_child("Walk_*", true, false) != null and x is HBoxContainer):
		r.queue_free()
	net.walk = {}
	net.pace = {}
	await _player_done()

func _pressed(c: Control) -> bool:
	_press_up(c)
	return true

func _bar_words(c: Control) -> String:
	return " ".join(c.find_children("*", "Label", true, false).map(func(l): return str(l.text)))

# A finger on the map (the user's test, 2026-12-30: "every time i try to move bee, the map moves, not my token"): the steed's
# token, newer than its rider's, took every touch, and a player can't move that one.
func _dragged(map: Control, from: Vector2, by: Vector2i) -> Array:
	var tk := _my_tok()
	var was := Vector2i(int(tk.c), int(tk.r))
	var off: Vector2 = map._off
	var to: Vector2 = from + Vector2(by) * map._grid()[1] * map._scale
	map._down(from)
	map._move(from.lerp(to, 0.5), (to - from) * 0.5)
	map._move(to, (to - from) * 0.5)
	map._up(to)
	var gone := Vector2i(int(tk.c), int(tk.r)) - was
	var slid: bool = map._off != off
	map._off = off
	tk.merge({"c": was.x, "r": was.y}, true)
	net.turn["moved"] = 0
	net.turn.erase("steed")
	return [gone, slid]

func _in_hand(y: String) -> void:
	await _paladin(y, true)
	var mine := _my_tok()
	_its_tok().merge({"c": int(mine.c), "r": int(mine.r)}, true)
	Image.create(600, 600, false, Image.FORMAT_RGB8).save_png("user://t.png")
	me.maps[0].merge({"map": "user://t.png", "grid": {"across": 20, "down": 20, "x": 0.0, "y": 0.0, "w": 0.05, "h": 0.05, "feet": 5}}, true)
	me.maps[0].tokens[1].merge({"c": 15, "r": 15}, true)  # the wolf, out of the way
	net.shared_file = "t.png"
	var map: Control = load("res://ui/map_view.gd").new().setup(me, load("res://ui/themes.gd").get_theme("obsidian"))
	root.add_child(map)
	map.size = Vector2(900, 900)
	await _frames(6)
	map.set_view_mode("2d")
	await _frames(2)
	mine = _my_tok()
	var n: int = map._span(_its_tok())
	var sq: Vector2 = map._grid()[1] * map._scale
	var toks: Array = map._tokens()
	var on_me: Vector2 = map._span_center(Vector2i(int(mine.c), int(mine.r)), 1)
	var on_it: Vector2 = on_me + sq * Vector2(0.9, 0.9)  # the horse's own body: its far corner's square
	var step := Vector2i(1, 0)
	ok(y + ": a finger on the rider is on the rider, not the steed under them", n == 2 and toks[map._token_at(on_me)] == mine, [n, map._token_at(on_me)])
	ok(y + ": …on the steed's own body: the steed", toks[map._token_at(on_it)] == _its_tok(), map._token_at(on_it))
	var d := _dragged(map, on_me, step)
	ok(y + ": riding: the rider's token goes, the map stays", d == [step, false], [d, _said_on(map)])
	d = _dragged(map, on_it, step)
	ok(y + ": …held by the steed: the same step for both", d == [step, false], [d, _said_on(map)])
	net.my_turn()["moved"] = 30  # (off it and on again: the user's test, 2026-12-30, "the player's 30 is used up, so you can't actually move")
	d = _dragged(map, on_me, Vector2i(3, 4))
	ok(y + ": …the rider's own 30 ft gone: the steed's 60 still carry them", d == [Vector2i(3, 4), false], [d, _said_on(map)])
	var pic: Control = load("res://ui/map_still.gd").new()
	pic.tex = ImageTexture.create_from_image(Image.create(400, 400, false, Image.FORMAT_RGB8))
	pic.sq = Vector2(40, 40)
	pic._scale = 1.0
	pic.toks = [mine, _its_tok()]
	var edge: Vector2 = pic._off + pic._at(mine) * pic._scale + Vector2(13, 13)
	ok(y + ": the upright phone's map: the rider's edge is the rider", pic.token_at(edge) == mine, pic.token_at(edge).get("id"))
	pic.toks = [_its_tok(), mine]
	ok(y + ": …whichever came first", pic.token_at(edge) == mine and pic.token_at(edge + Vector2(20, 20)) == _its_tok(), pic.token_at(edge).get("id"))
	pic.free()
	var TM = load("res://ui/table_map.gd")
	ok(y + ": …a tap on the steed there picks the two up", TM._my_steed(net, _its_tok()) and not TM._my_steed(net, mine))
	var v3: Control = await _in_3d(map)
	var top: Vector2 = v3.world_to_screen(Vector3(int(mine.c) + 0.5, 0.25, int(mine.r) + 0.5))
	var far: Vector2 = v3.world_to_screen(Vector3(int(mine.c) + 1.6, 0.25, int(mine.r) + 1.6))
	ok(y + ": in 3D: a finger on the rider is on the rider, on the steed's body the steed", toks[v3.pick_token_at(top)] == mine and toks[v3.pick_token_at(far)] == _its_tok(), [v3.pick_token_at(top), v3.pick_token_at(far)])
	v3._pointer_down(far)
	ok(y + ": …and held by either, it's the rider that goes", v3._drag_token == toks.find(mine), v3._drag_token)
	v3._drag_token = -1
	v3._stop_hold()
	map.set_view_mode("2d")
	await _frames(2)
	Steed.ride(me, false)
	ok(y + ": …not once they're off it", not TM._my_steed(net, _its_tok()))
	d = _dragged(map, on_me, step)
	ok(y + ": off it on the same square: their own token goes", d == [step, false], [d, _said_on(map)])
	d = _dragged(map, on_it, step)
	ok(y + ": …and the steed isn't theirs to drag", d == [Vector2i.ZERO, true], d)
	me.maps[0].tokens.append({"id": "sw1", "name": "Weapon", "of": net.my_id(), "c": int(mine.c), "r": int(mine.r)})
	d = _dragged(map, on_me, step)
	ok(y + ": a summoned weapon over them: their own token goes", d == [step, false], [d, _said_on(map)])
	map.queue_free()
	await _player_done()

func _in_3d(map: Control) -> Control:
	map.set_view_mode("iso")
	await _frames(6)
	return map._view3d

func _said_on(map: Control) -> String:
	return " ".join(map.find_children("*", "Label", true, false).filter(func(l): return l.is_visible_in_tree()).map(func(l): return str(l.text))).right(160)
