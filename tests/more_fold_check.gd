# Only the buttons that fit now, the rest under "More ›" (core/fits.gd, ui/more_fold.gd; the user's pick A, 2026-12-28:
# mockups/shots/app/button-fold-options.jpg): a monster's row, its Roll with, a player's Action list and Move box, and the
# DM's "Water or climbing here". Nothing goes missing, the order stays, and a button in view never tells of a hidden foe.
# With tests/fight_moves_check.gd's table and helpers. Through tests/all.sh (more_fold): its own settings. -- OUT_DIR
extends "res://tests/fight_moves_check.gd"

const Fits := preload("res://core/fits.gd")
const TargetPick := preload("res://ui/target_pick.gd")
const Kit := preload("res://ui/kit.gd")
const FOLDS := 73

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	out = args[0] if args.size() else "/tmp"
	net = Net.get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.save_cb = func(): pass
	await _its_row()
	await _its_reach()
	await _switched_on()
	await _water()
	await _roll_with()
	await _my_list("2014")
	await _my_list("2024")
	await _no_leak()
	await _it_moves()
	await _my_more()
	await _my_move()
	_over_the_air()
	if ran != FOLDS:
		print("FAIL %d checks ran, not %d: one crashed on the way (or FOLDS is old)" % [ran, FOLDS])
		failed += 1
	print("more_fold: %d failed" % failed)
	quit(1 if failed else 0)

# ---------- the DM's ----------

const ITS := ["StandUp", "LetGo", "Move", "Dash", "Disengage", "Hide", "Dodge", "Reckless", "DropProne", "Climb", "Swim", "WaysHere", "MoreChip"]

# A monster's row as it is now: [the names in view, the names under More], in their order.
func _row_now(id: String) -> Array:
	var v: Control = DmCard.move_line(mv, _tok(id))
	root.add_child(v)
	var got := _split(v, func(n): return n in ITS)
	v.free()
	return got

func _split(v: Control, want: Callable) -> Array:
	var list: Control = v.find_child("MoreList", true, false)
	var got := [[], []]
	for c in v.find_children("*", "Control", true, false):
		if want.call(str(c.name)):
			got[1 if list != null and list.is_ancestor_of(c) else 0].append(str(c.name))
	return got

func _press(id: String, n: String) -> void:
	_on_line(_tok(id), n)

func _at(id: String, c: int, r: int) -> void:
	_tok(id).merge({"c": c, "r": r}, true)
	net.table_token(id).merge({"c": c, "r": r}, true)

func _its_row() -> void:
	await _foes([["g1", "Goblin", "goblin"], ["b1", "Bandit", "bandit"]])
	_her_sheet("2024")
	_to("g1")
	_at("g1", 11, 10)
	ok("a goblin beside Eri: Dash, Disengage, Hide, then More", _row_now("g1")[0] == ["Dash", "Disengage", "Hide", "MoreChip"], _row_now("g1"))
	ok("…the rest under it, in the same order", _row_now("g1")[1] == ["Dodge", "DropProne", "Climb", "Swim", "WaysHere"], _row_now("g1"))
	_at("g1", 20, 10)
	_tok("g1")["target"] = ""
	ok("…far from her: Disengage is under More too, first as it was", _row_now("g1") == [["Dash", "Hide", "MoreChip"], ["Disengage", "Dodge", "DropProne", "Climb", "Swim", "WaysHere"]], _row_now("g1"))
	_to("b1")
	_at("b1", 11, 10)
	ok("a bandit is no sneak: its Hide is under More", _row_now("b1") == [["Dash", "Disengage", "MoreChip"], ["Hide", "Dodge", "DropProne", "Climb", "Swim", "WaysHere"]], _row_now("b1"))
	_tok("b1")["target"] = "eri"
	_at("b1", 14, 10)
	ok("…aiming at one it isn't beside: Move is in view, before Dash", _row_now("b1")[0] == ["Move", "Dash", "MoreChip"], _row_now("b1"))
	Fight.set_cond(net.fight, "b1", "Prone", true)
	ok("…Prone: Stand up first; no Climb, Swim or Drop prone", _row_now("b1") == [["StandUp", "Move", "Dash", "MoreChip"], ["Disengage", "Hide", "Dodge", "WaysHere"]], _row_now("b1"))
	Fight.set_cond(net.fight, "b1", "Prone", false)
	Fight.set_cond(net.fight, "b1", "Restrained", true)
	ok("…held: it can't move, so no More either", _row_now("b1") == [[], []], _row_now("b1"))
	Fight.set_cond(net.fight, "b1", "Restrained", false)
	await _dm_done()

# Who's close enough for a Disengage to matter.
func _its_reach() -> void:
	await _foes([["g1", "Goblin", "goblin"], ["g2", "Goblin 2", "goblin"]])
	_to("g1")
	_at("g1", 11, 10)
	_at("g2", 11, 11)
	var c := _her_sheet("2024")
	var dis := func() -> bool: return "Disengage" in _row_now("g1")[0]
	ok("beside her: Disengage", dis.call())
	var rec: Dictionary = mv.current()
	rec["walls"] = []
	Walls.add(rec.walls, Vector2(11, 8), Vector2(11, 13), "wall", "")
	ok("…a wall between them: not", Walls.of(rec).size() > 0 and not dis.call(), rec.walls)
	rec.walls = []
	_at("g1", 12, 10)
	ok("…10 ft away: not, with nothing longer than a sword", not dis.call())
	c.items = [weapon("Glaive", "1d10", "Slashing", ["Heavy", "Reach", "Two-Handed"])]
	ok("…but from a glaive's reach", dis.call(), Rules.compute(c).attacks.map(func(a): return [a.name, a.get("range")]))
	_at("g1", 11, 10)
	c.state["damage"] = 999
	ok("…she's down: nobody to strike at it", not dis.call(), Rules.compute(c).hitPoints)
	ok("two goblins beside each other: not enemies", not "Disengage" in _row_now("g1")[0])
	mv.current().tokens = mv.current().tokens.filter(func(x): return str(x.id) != "eri")
	ok("no players on the map: the app can't know, so it shows", dis.call())
	await _dm_done()

func _switched_on() -> void:
	await _foes([["g1", "Goblin", "goblin"]])
	_to("g1")
	_at("g1", 20, 10)
	_press("g1", "MoreChip")
	ok("More opens, and stays open when the row is built again", mv.monster_turn.get("fold") == true and _open_row("g1") == [true, "Less"], _open_row("g1"))
	_press("g1", "MoreChip")
	ok("…Less closes it", _open_row("g1") == [false, "More ›"], _open_row("g1"))
	_press("g1", "MoreChip")
	_press("g1", "Disengage")
	ok("Disengage from under More: on, in view in its own place, and More closed", mv.monster_turn.get("disengage") == true and _row_now("g1")[0] == ["Dash", "Disengage", "Hide", "MoreChip"] and not _open_row("g1")[0], _row_now("g1"))
	_press("g1", "Dodge")
	_press("g1", "Climb")
	ok("Dodge and Climb: the same", "Dodging" in _conds(net, "g1") and mv.way_of(_tok("g1")) == "climb" and _row_now("g1") == [["Dash", "Disengage", "Hide", "Dodge", "Climb", "MoreChip"], ["DropProne", "Swim", "WaysHere"]], _row_now("g1"))
	_press("g1", "Disengage")
	_press("g1", "Climb")
	ok("…tapped off again: back under More", _row_now("g1") == [["Dash", "Hide", "Dodge", "MoreChip"], ["Disengage", "DropProne", "Climb", "Swim", "WaysHere"]], _row_now("g1"))
	_press("g1", "MoreChip")
	_to("eri")
	_to("g1")
	ok("its next turn: closed", not _open_row("g1")[0], mv.monster_turn)
	await _dm_done()

# [whether its list shows, More's word].
func _open_row(id: String) -> Array:
	var v: Control = DmCard.move_line(mv, _tok(id))
	root.add_child(v)
	var got := [v.find_child("MoreList", true, false).is_visible_in_tree(), v.find_child("MoreChip", true, false).find_children("*", "Label", true, false)[0].text]
	v.free()
	return got

func _water() -> void:
	await _foes([["g1", "Goblin", "goblin"], ["c1", "Crocodile", "crocodile"]])
	_to("g1")
	_press("g1", "MoreChip")
	_press("g1", "WaysHere")
	ok("Water or climbing here: kept with the map, Climb and Swim in view", Fits.ways(mv.current()) and Fits.ways(net.host_rec()) and _row_now("g1")[0].slice(-3) == ["Climb", "Swim", "MoreChip"] and _row_now("g1")[1].has("WaysHere"), _row_now("g1"))
	ok("…More closed again", not _open_row("g1")[0])
	_to("c1")
	ok("…for the next one too", _row_now("c1")[0].slice(-3) == ["Climb", "Swim", "MoreChip"], _row_now("c1"))
	_press("c1", "WaysHere")
	ok("…tapped again: under More as before", not Fits.ways(mv.current()) and not "Swim" in _row_now("c1")[0], _row_now("c1"))
	await _dm_done()

# ---------- Roll with ----------

func _box() -> Control:
	var tk := _tok("g1")
	var b: Control = DmCard._adv_box(mv, tk, Monsters.of(tk), Monsters.of(tk).actions, DmCard._state(mv, tk))
	root.add_child(b)
	return b

func _roll_with() -> void:
	await _foes([["g1", "Berserker", "berserker"], ["b1", "Bandit", "bandit"]])
	_her_sheet("2024")
	_to("g1")
	_at("g1", 11, 10)
	_tok("g1")["target"] = "eri"
	var see := func() -> Array:
		var b := _box()
		var got: Array = ["RollWith", "Adv_0", "Adv_1", "Adv_-1", "CoverChip", "RollWithLess"].filter(func(n): return b.find_child(n, true, false) != null and b.find_child(n, true, false).is_visible_in_tree())
		got.append(b.find_child("RollWith", true, false).find_children("*", "Label", true, false)[0].text)
		b.free()
		return got
	var hit := func(n: String) -> void:
		var b := _box()
		tap(b.find_child(n, true, false))
		b.queue_free()
	var state: Dictionary = DmCard._state(mv, _tok("g1"))
	ok("Roll with: one button that says it all", see.call() == ["RollWith", "Normal · no cover ›"], see.call())
	hit.call("RollWith")
	ok("…tapped: the three, the cover and Less", see.call().slice(0, 5) == ["Adv_0", "Adv_1", "Adv_-1", "CoverChip", "RollWithLess"], see.call())
	hit.call("CoverChip")
	ok("…a tap on the cover leaves it open, for the next one", int(state.get("cov_dm", 0)) == 2 and see.call()[0] == "Adv_0", see.call())
	hit.call("Adv_1")
	ok("…Advantage picked: one button again, with both", int(state.get("adv_dm", 0)) == 1 and see.call() == ["RollWith", "Advantage · half cover +2 ›"], see.call())
	hit.call("RollWith")
	hit.call("RollWithLess")
	ok("…Less closes it, nothing changed", see.call() == ["RollWith", "Advantage · half cover +2 ›"], see.call())
	hit.call("RollWith")
	_to("eri")
	_to("g1")
	ok("…its next turn: closed", see.call()[0] == "RollWith", see.call())
	_tok("b1").merge({"c": 9, "r": 10, "target": "eri"}, true)
	var bb: Control = DmCard._adv_box(mv, _tok("b1"), Monsters.of(_tok("b1")), Monsters.of(_tok("b1")).actions, {})
	ok("a bandit beside her, its crossbow worse than its scimitar: By the rules", str(bb.find_child("RollWith", true, false).find_children("*", "Label", true, false)[0].text) == "By the rules · no cover ›")
	bb.free()
	await _dm_done()

# ---------- a player's Action list ----------

const HERS := ["Attack ›", "Cast a spell ›", "Grapple ›", "Shove ›", "Dash", "Disengage", "Dodge", "Help ›", "Hide", "Ready ›", "Search ›", "Influence ›", "Study", "Utilize: use an object ›", "Use an object ›", "More ›", "Less"]

# [the buttons in view, the rows under More], by their words.
func _list_now() -> Array:
	ui._action_list()
	await _frames(3)
	var list: Control = ui.find_child("MoreList", true, false)
	var got := [[], []]
	for l in ui._pop.find_children("*", "Label", true, false):
		if l.text in HERS:
			got[1 if list.is_ancestor_of(l) else 0].append(l.text)
	return got

func _wolf(c: int, r: int, more := {}) -> void:
	for tk in me.maps[0].tokens:
		if str(tk.id) == "w1":
			tk.merge({"c": c, "r": r}.merged(more), true)

# Her turn, with only the wolf on the map.
func _with_wolf(y: String) -> void:
	await _hero_on(y)
	me.maps[0].tokens = me.maps[0].tokens.slice(0, 2)
	_my_turn()

func _eri_at() -> Vector2i:
	for tk in me.maps[0].tokens:
		if tk.get("me", false):
			return Vector2i(int(tk.c), int(tk.r))
	return Vector2i.ZERO

func _my_list(y: String) -> void:
	await _with_wolf(y)
	var e := _eri_at()
	var talk: Array = ["Influence ›", "Study"] if y == "2024" else []
	var thing := "Utilize: use an object ›" if y == "2024" else "Use an object ›"
	_wolf(e.x + 1, e.y)
	me.abilities["str"] = {"base": 10.0}
	var l: Array = await _list_now()
	ok(y + ": a wolf beside her: Attack, Cast, Dash, Disengage, More", l[0] == ["Attack ›", "Cast a spell ›", "Dash", "Disengage", "More ›"], l)
	ok("…the rest under More, in the old order", l[1] == ["Grapple ›", "Shove ›", "Dodge", "Help ›", "Hide", "Ready ›", "Search ›"] + talk + [thing], l)
	me.modifiers.append_array([{"type": "proficiency", "subType": "athletics"}, {"type": "proficiency", "subType": "stealth"}])
	l = await _list_now()
	ok("…trained in Athletics and Stealth: Grapple, Shove and Hide are in view, in their places", l[0] == ["Attack ›", "Cast a spell ›", "Grapple ›", "Shove ›", "Dash", "Disengage", "Hide", "More ›"], l)
	# Not trained, but strong; and a 2024 monk by their DEX, whose save DC goes by it.
	me.modifiers = me.modifiers.filter(func(m): return str(m.get("subType", "")) != "athletics")
	var was: Dictionary = me.abilities.duplicate(true)
	var shows := func(ab: String, n: float) -> bool:
		me.abilities = was.duplicate(true)
		me.abilities[ab] = {"base": n}
		return (await _list_now())[0].has("Grapple ›")
	ok("…no training: Strength 14 isn't enough, 16 is", [await shows.call("str", 14.0), await shows.call("str", 16.0)] == [false, true])
	ok("…Dexterity is only a monk's", not await shows.call("dex", 20.0))
	me.abilities = was
	_wolf(e.x + 6, e.y)
	l = await _list_now()
	ok("…the wolf is far: only Hide of those", l[0] == ["Attack ›", "Cast a spell ›", "Dash", "Hide", "More ›"] and l[1].slice(0, 3) == ["Grapple ›", "Shove ›", "Disengage"], l)
	Play.set_condition(me, "Grappled", true)
	await _list_now()
	ok("…held: the way out is in view", ui.find_child("EscapeChip", true, false) != null and ui.find_child("EscapeChip", true, false).is_visible_in_tree())
	ui._close_pop()
	await _player_done()

# A foe this player doesn't see never brings a button into view.
func _no_leak() -> void:
	await _with_wolf("2024")
	me.modifiers.append({"type": "proficiency", "subType": "athletics"})
	var e := _eri_at()
	_wolf(e.x + 6, e.y)
	me.maps[0].tokens.append({"id": "w2", "name": "Wolf 2", "art": "wolf", "ed": "2024", "hp": 11, "c": e.x + 1, "r": e.y, "hide": true})
	var l: Array = await _list_now()
	ok("a wolf the DM hides stands beside her: no Disengage, Grapple or Shove in view", l[0] == ["Attack ›", "Cast a spell ›", "Dash", "More ›"], l)
	me.maps[0].tokens[-1].erase("hide")
	l = await _list_now()
	ok("…shown to the players: there they are", l[0].has("Disengage") and l[0].has("Grapple ›"), l)
	me.maps[0].tokens[-1]["hp"] = 0
	l = await _list_now()
	ok("…dead: gone again", not l[0].has("Disengage") and not l[0].has("Grapple ›"), l)
	_wolf(e.x + 6, e.y, {"hp": 0})
	l = await _list_now()
	ok("…all of them dead: still nobody beside her", not l[0].has("Disengage") and not l[0].has("Grapple ›"), l)
	me.maps[0].tokens = me.maps[0].tokens.filter(func(x): return str(x.id) == "eri" or x.get("me", false))
	l = await _list_now()
	ok("nobody else on the map: the app can't know, so they show", l[0].has("Disengage") and l[0].has("Grapple ›"), l)
	ui._close_pop()
	await _player_done()

# The list is open, and someone comes up or goes.
func _it_moves() -> void:
	await _with_wolf("2024")
	ui.net = null
	ui._hook(net)  # (it listens to the table)
	var e := _eri_at()
	_wolf(e.x + 6, e.y)
	await _list_now()
	await _more()
	var pop: Control = ui._pop
	net.map_changed.emit()
	await create_timer(0.5).timeout
	ok("the map changed, nobody nearer: the open list stays as it is", ui._pop == pop)
	_wolf(e.x + 1, e.y)
	net.map_changed.emit()
	await create_timer(0.5).timeout
	await _frames(3)
	var dis := func() -> bool:
		var l := _label("Disengage")
		return l != null and not ui.find_child("MoreList", true, false).is_ancestor_of(l)
	ok("the wolf comes up to her: Disengage comes out, More still open", dis.call() and ui.find_child("MoreList", true, false).is_visible_in_tree())
	ui._close_pop()
	_wolf(e.x + 6, e.y)
	net.map_changed.emit()
	await create_timer(0.5).timeout
	ok("…a closed list isn't opened by it", not is_instance_valid(ui._pop))
	# Sideways: two columns, all of it on the screen.
	var size0 := root.size
	var small := Kit.S
	for x in [[Vector2i(int(893 * small), int(412 * small)), 2], [Vector2i(int(412 * small), int(893 * small)), 1]]:
		root.size = x[0]
		await _frames(3)
		ui._more_for = str(net.my_turn().get("key", ""))
		ui._action_list()
		await _frames(4)
		var list: Control = ui.find_child("MoreList", true, false)
		var lefts := {}
		for r in list.find_children("More_*", "", true, false):
			lefts[roundi(r.global_position.x)] = true
		var card := _panel(list)
		var sc: ScrollContainer = list.get_parent()
		ok("%s: %d column%s, on the screen, nothing to scroll" % ["sideways" if x[1] == 2 else "upright", x[1], "s" if x[1] == 2 else ""],
			lefts.size() == x[1] and root.get_visible_rect().encloses(card.get_global_rect()) and list.get_combined_minimum_size().y <= sc.size.y + 1.0, [lefts, card.get_global_rect(), root.get_visible_rect(), list.get_combined_minimum_size(), sc.size])
		ui._close_pop()
	root.size = size0
	await _player_done()

func _my_more() -> void:
	await _with_wolf("2024")
	var e := _eri_at()
	_wolf(e.x + 6, e.y)
	await _list_now()
	var list: Control = ui.find_child("MoreList", true, false)
	ok("closed at first", not list.is_visible_in_tree())
	await _more()
	list = ui.find_child("MoreList", true, false)
	ok("More opens it in place, and says Less", list != null and list.is_visible_in_tree() and _label("Less") != null and _label("Dodge") != null)
	ok("…each with a line on what it does", _label("Give a friend advantage on an attack or a check") != null and _label("Look for something: a Wisdom check") != null)
	var chip: Control = ui.find_child("MoreChip", true, false)
	ok("…More is the last button", chip.get_index() == chip.get_parent().get_child_count() - 1)
	var card: Control = _panel(list)
	ok("…all of it on the screen", root.get_visible_rect().encloses(card.get_global_rect()), [root.get_visible_rect(), card.get_global_rect()])
	tap(_up(_label("Ready ›")))
	await _frames(4)
	tap(_up(_label("Another action"))) if _label("Another action") != null else null
	ok("Ready from under More does what it did", "Ready" in str(net.my_turn().get("did", [])), net.my_turn())
	await _list_now()
	ok("…still open this turn when the list comes back", ui.find_child("MoreList", true, false).is_visible_in_tree())
	var used: Dictionary = net.my_turn().duplicate(true)
	tap(ui.find_child("More_Dodge", true, false))
	await _frames(4)
	ok("the action's used: greyed under More as well, and a tap only says why", net.my_turn() == used and ui.find_child("More_Dodge", true, false).modulate.a < 0.6 and str(net.alert.get("text", "")) != "", [net.my_turn(), net.alert])
	ui._close_pop()
	await _frames(2)
	_my_turn()
	await _list_now()
	ok("the next turn: closed", not ui.find_child("MoreList", true, false).is_visible_in_tree())
	ui._close_pop()
	await _player_done()

# The pop-up's card: the last panel over the list.
func _panel(c: Control) -> Control:
	var p: Control = c
	while p.get_parent() != ui._pop:
		p = p.get_parent()
	return p

# ---------- the Move box ----------

func _ways_now() -> Array:
	var v: Control = ui._move_tile(net.my_turn(), ui._turn_kit())
	root.add_child(v)
	var got: Array = ["Mode_walk", "Mode_climb", "Mode_swim", "Mode_more"].filter(func(n): return v.find_child(n, true, false) != null and v.find_child(n, true, false).is_visible_in_tree())
	v.free()
	return got

func _my_move() -> void:
	await _with_wolf("2024")
	ok("the Move box: Walk, and More for the others", _ways_now() == ["Mode_walk", "Mode_more"], _ways_now())
	_tile("Mode_more")
	ok("…tapped: Climb and Swim, for this turn", _ways_now() == ["Mode_walk", "Mode_climb", "Mode_swim"], _ways_now())
	_my_turn()
	ok("…the next turn: folded again", _ways_now() == ["Mode_walk", "Mode_more"], _ways_now())
	_tile("Mode_climb")
	ok("climbing: Climb stays in view", str(net.my_turn().mode) == "climb" and _ways_now() == ["Mode_walk", "Mode_climb", "Mode_more"], _ways_now())
	_my_turn()
	me.maps[0]["ways"] = true
	ok("the DM says there's water or climbing: both in view", _ways_now() == ["Mode_walk", "Mode_climb", "Mode_swim"], _ways_now())
	me.maps[0].erase("ways")
	me.modifiers.append({"type": "set", "subType": "innate-speed-swimming", "value": 30})
	ui._kit_for = ""
	ok("a swimming speed of her own: Swim in view", _ways_now() == ["Mode_walk", "Mode_swim", "Mode_more"], [_ways_now(), ui._turn_kit()])
	me.maps[0].tokens = me.maps[0].tokens.filter(func(x): return not x.get("me", false) and str(x.id) != "eri")
	ok("she isn't on the map: nothing is folded", _ways_now() == ["Mode_walk", "Mode_climb", "Mode_swim"], _ways_now())
	await _player_done()

# ---------- to the others ----------

func _over_the_air() -> void:
	var c := {"id": "p", "maps": [{"map": out.path_join("gu.png"), "table": true, "grid": {"across": 40, "down": 40}, "tokens": []}]}
	net.ch = c
	net.shared_file = "gu.png"
	net.role = "guest"
	net._guest_message({"t": "walls", "file": "gu.png", "walls": [], "rooms": [], "ways": true})
	ok("the DM's switch reaches a player's map", Fits.ways(c.maps[0]), c.maps[0].keys())
	net._guest_message({"t": "walls", "file": "gu.png", "walls": [], "rooms": []})
	ok("…and goes off with it (an older host never sends it)", not Fits.ways(c.maps[0]))
	net.role = ""
