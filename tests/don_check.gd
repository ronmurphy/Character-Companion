# Armor and shields take time in a fight (core/don.gd, ui/sheet.gd _don; the user's pick A, 2026-12-25): the minutes in
# both years, the card and its buttons, the turn's line, "Not used after all", and what the fight's end puts on.
# With tests/turn_start_check.gd's table. Through tests/all.sh (don): its own settings. -- OUT_DIR
extends "res://tests/turn_start_check.gd"

const Don := preload("res://core/don.gd")
const ALL_DON := 55
const LEATHER := {"id": "le", "name": "Leather Armor", "equipped": true, "quantity": 1, "armor": {"type": "light", "ac": 11}}
const SCALE := {"id": "sc", "name": "Scale Mail", "equipped": false, "quantity": 1, "armor": {"type": "medium", "ac": 14}}
const PLATE := {"id": "pl", "name": "Plate Armor", "equipped": false, "quantity": 1, "armor": {"type": "heavy", "ac": 18}}
const ROPE := {"id": "ro", "name": "Rope", "equipped": false, "quantity": 1}

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	out = args[0] if args.size() else "/tmp"
	net = Net.get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.save_cb = func(): pass
	_times()
	for y in ["2014", "2024"]:
		await _a_shield(y)
	await _swap()
	await _armor()
	await _no_fight()
	if ran != ALL_DON:
		print("FAIL %d checks ran, not %d: one crashed on the way (or ALL_DON is old)" % [ran, ALL_DON])
		failed += 1
	print("don: %d failed" % failed)
	quit(1 if failed else 0)

func _times() -> void:
	ok("the kinds", [LEATHER, SCALE, PLATE, SHIELD, ROPE, null].map(Don.kind) == ["light", "medium", "heavy", "shield", "", ""])
	var bare := hero("Fighter", 5, [SCALE.duplicate(true), PLATE.duplicate(true)], "2024")
	ok("on: 5 minutes (medium), 10 (heavy)", Don.minutes(bare, SCALE, true) == [5, 0, ""] and Don.minutes(bare, PLATE, true) == [10, 0, ""], Don.minutes(bare, SCALE, true))
	ok("off: 1 minute (light, medium), 5 (heavy)", [LEATHER, SCALE, PLATE].map(func(i): return Don.minutes(bare, i, false)[0]) == [1, 1, 5])
	var worn := hero("Fighter", 5, [LEATHER.duplicate(true), PLATE.duplicate(true)], "2014")
	ok("plate over leather: the leather off first, 11 minutes", Don.minutes(worn, PLATE, true) == [10, 1, "Leather Armor"], Don.minutes(worn, PLATE, true))
	var w := Don.words(worn, PLATE, true)
	ok("…said: \"Plate Armor takes 10 minutes\", 110 rounds with the leather off first", w[0] == "Plate Armor takes 10 minutes" and w[1].contains("with Leather Armor off first (1 minute), that's 110 rounds"), w)
	ok("help halves the time to take it off, in 2014's rules only", Don.words(worn, LEATHER, false)[1].contains("halves") and not w[1].contains("halves") and not Don.words(bare, SCALE, false)[1].contains("halves"))
	ok("the AC it would be, and nothing changed yet", Don.ac_with(worn, "pl", true) == 18 and Play.item(worn, "pl").equipped == false and Play.item(worn, "le").equipped == true, Don.ac_with(worn, "pl", true))

# Eri with these, a wolf's turn first.
func _with(y: String, items: Array) -> Control:
	await _hero_on(y)
	me.items = items.map(func(i): return i.duplicate(true))
	for p in ["shields", "light-armor", "medium-armor", "heavy-armor"]:  # (2024: no AC from a shield without its training)
		me.modifiers.append({"type": "proficiency", "subType": p})
	mv._changed()
	await _frames(3)
	return mv

func _is_on(id: String) -> bool:
	return Play.item(me, id).equipped == true

func _ac() -> int:
	return int(Rules.compute(me).armorClass.total)

func _card() -> Control:
	for i in 60:
		await process_frame
		var c := root.find_children("DonCard", "", true, false).filter(func(x): return not x.is_queued_for_deletion() and x.is_visible_in_tree())
		if c.size():
			return c[0]
	return null

func _words_of(c: Control) -> String:
	return " / ".join(c.find_children("*", "Label", true, false).map(func(l): return l.text)) if c != null else ""

# One of its buttons; the card's gone after.
func _press(c: Control, n: String) -> bool:
	var b: Node = c.find_child("Don_" + n, true, false) if c != null else null
	if b == null:
		return false
	tap(b)
	await _frames(8)
	return true

func _a_shield(y: String) -> void:
	var sh: Control = await _with(y, [SHIELD.merged({"equipped": false}, true), ROPE])
	var ac := _ac()
	_my_turn()
	sh._toggle_equip("sh")
	var c: Control = await _card()
	ok("%s: a shield on your turn: it asks, and nothing's on yet" % y, c != null and not _is_on("sh"))
	ok("…\"It takes your action\", and the AC before and after", _words_of(c).contains("It takes your action.") and _words_of(c).contains("AC %d → %d" % [ac, ac + 2]), _words_of(c))
	ok("…Cancel: nothing", await _press(c, "cancel") and not _is_on("sh") and not net.my_turn().get("action", false))
	sh._toggle_equip("sh")
	ok("…Use my action: on, and the action's used", await _press(await _card(), "act") and _is_on("sh") and _ac() == ac + 2 and net.my_turn().get("action", false) == true, [_ac(), net.my_turn()])
	ok("…in the history, with the AC", net.combat_log.any(func(e): return str(e.get("text", "")).contains("puts on the Shield (action): AC %d." % (ac + 2))), net.combat_log)
	var said: String = ui._bonus_undo("act_undo")
	ok("…Not used after all: off again, and the history says so", not _is_on("sh") and said.contains("the Shield is off again") and net.combat_log.any(func(e): return str(e.get("text", "")).contains("puts on the Shield") and e.get("undone", false) == true), said)
	ok("…and the action's there again", net.act_block("action") == "", net.my_turn())
	net.turn_use("action", "Dodge")
	sh._toggle_equip("sh")
	c = await _card()
	ok("…the action's gone: no Use my action, but a reminder", c != null and c.find_child("Don_act", true, false) == null and _words_of(c).contains("Your action is used this turn. / Remind me next turn"), _words_of(c))
	ok("…taken: still off, and no line yet to say it's done", await _press(c, "turn") and not _is_on("sh") and Don.later(me).get("at") == "turn", Don.later(me))
	net.fight.cur = "w1"
	ok("…the wolf's turn: no line", _rows("don").is_empty())
	_my_turn()
	var r: Array = _rows("don")
	ok("…your next turn: the line, with Put it on and Not now", r.size() == 1 and _said(r[0]).contains("Shield: you wanted to put it on") and _said(r[0]).contains("Put it on · action") and _said(r[0]).contains("Not now"), r.map(_said))
	await _tap(r[0], "DueDon")
	await _frames(4)
	ok("…tapped: on, the action used, the line gone", _is_on("sh") and net.my_turn().get("action", false) == true and _rows("don").is_empty(), [net.my_turn(), Don.later(me)])
	# Off, on somebody else's turn.
	net.fight.cur = "w1"
	sh._toggle_equip("sh")
	c = await _card()
	ok("off on the wolf's turn: why not, and Remind me on my turn", _words_of(c).contains("Not your turn") and _words_of(c).contains("Remind me on my turn"), _words_of(c))
	await _press(c, "turn")
	sh._toggle_equip("sh")
	c = await _card()
	ok("…asked again: Never mind", c.find_child("Don_never", true, false) != null, _words_of(c))
	await _press(c, "never")
	ok("…and it's forgotten", Don.later(me).is_empty() and _is_on("sh"))
	sh._toggle_equip("sh")
	await _press(await _card(), "was")
	ok("It was off already: off, and no action used", not _is_on("sh") and net.combat_log.any(func(e): return str(e.get("text", "")).contains("Shield was off already: AC %d." % ac)), net.combat_log.slice(-1))
	sh._item_id = "ro"
	sh._move_to("eq")
	ok("a rope: no card", _is_on("ro"))
	sh._item_id = "sh"
	sh._move_to("eq")
	c = await _card()
	ok("Move to Equipped, on the item's page: the same card", c != null and not _is_on("sh"))
	await _press(c, "cancel")
	await _player_done()

func _swap() -> void:
	var sh: Control = await _with("2024", [SHIELD, SHIELD.merged({"id": "s2", "name": "Shield, +1", "equipped": false, "armor": {"type": "shield", "ac": 3}}, true)])
	_my_turn()
	sh._toggle_equip("s2")
	var c: Control = await _card()
	ok("another shield: the one held comes off first, an action each", _words_of(c).contains("The Shield comes off first, and each takes an action"), _words_of(c))
	await _press(c, "act")
	ok("…this turn: the old one off, the new one not on yet", not _is_on("sh") and not _is_on("s2") and net.my_turn().get("action", false) == true)
	_my_turn()
	await _tap(_rows("don")[0], "DueDon")
	await _frames(4)
	ok("…next turn: on", _is_on("s2") and not _is_on("sh") and _rows("don").is_empty())
	await _player_done()

func _armor() -> void:
	var sh: Control = await _with("2014", [LEATHER, PLATE])
	var ac := _ac()
	_my_turn()
	sh._toggle_equip("pl")
	var c: Control = await _card()
	ok("plate in a fight: 10 minutes, too long; After the fight, not an action", _words_of(c).contains("Plate Armor takes 10 minutes") and c.find_child("Don_end", true, false) != null and c.find_child("Don_act", true, false) == null, _words_of(c))
	await _press(c, "end")
	ok("…After the fight: nothing on yet, no action used, no line on your turn", not _is_on("pl") and _is_on("le") and _ac() == ac and not net.my_turn().get("action", false) and _rows("don").is_empty())
	var was: Dictionary = net.fight.duplicate(true)
	net.fight = {}
	net._my_fight_over(was)
	ok("…the fight's over: plate on, leather off", _is_on("pl") and not _is_on("le") and _ac() == 18 and Don.later(me).is_empty(), [_ac(), Don.later(me)])
	net.fight = was
	sh._toggle_equip("pl")
	c = await _card()
	await _press(c, "was")
	ok("It was off already: off at once", not _is_on("pl"))
	Don.set_later(me, "pl", true, "another fight", "end")
	net._my_fight_over(was)
	ok("what waited in another fight isn't put on by this one's end", not _is_on("pl") and Don.later(me).is_empty())
	Don.set_later(me, "pl", true, str(was.id), "end")
	me.items = me.items.filter(func(i): return i.id != "pl")
	ok("sold meanwhile: nothing waits", Don.due(me, str(was.id), "end").is_empty() and Don.fight_over(me, str(was.id)) == "")
	await _player_done()

func _no_fight() -> void:
	var sh: Control = await _with("2024", [SHIELD.merged({"equipped": false}, true), PLATE])
	net.fight.round = 0
	sh._toggle_equip("sh")
	await _frames(4)
	ok("before the first round: one tap, as ever", _is_on("sh"))
	net.fight.round = 1
	net.fight.list = net.fight.list.slice(1)
	sh._toggle_equip("pl")
	await _frames(4)
	ok("a fight you're not in: one tap", _is_on("pl"))
	net.fight = {}
	sh._toggle_equip("pl")
	await _frames(4)
	ok("no fight: one tap", not _is_on("pl"))
	await _player_done()
