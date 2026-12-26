# Armor and shields take time in a fight (core/don.gd, ui/sheet.gd _don; the user's pick A, 2026-12-25): the minutes in
# both years, the card and its buttons, the turn's line, "Not used after all", and what the fight's end puts on.
# With tests/turn_start_check.gd's table. Through tests/all.sh (don): its own settings. -- OUT_DIR
extends "res://tests/turn_start_check.gd"

const Don := preload("res://core/don.gd")
const ALL_DON := 82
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
	await _surge()
	await _split()
	await _missed_end()
	await _under_the_card()
	await _other_ways()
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
	ok("…nor in this same turn, with no action left to put it on", _rows("don").is_empty(), _rows("don").map(_said))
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
	ok("…and its line waits for the next one", _rows("don").is_empty() and str(Don.later(me).get("id", "")) == "s2", _rows("don").map(_said))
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
	net.held = [{"id": "another fight", "on": true, "round": 2, "cur": "", "list": []}]
	net._my_fight_over(was)
	ok("what waited in another fight that's still on isn't put on by this one's end", not _is_on("pl") and not Don.later(me).is_empty())
	net.held = []
	Don.clear(me)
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

# ---------- the review of 2026-12-25 ----------

# Two actions in a turn: the swap done in one, and "Not used after all" gives both back.
func _surge() -> void:
	var sh: Control = await _with("2024", [SHIELD, SHIELD.merged({"id": "s2", "name": "Shield, +1", "equipped": false, "armor": {"type": "shield", "ac": 3}}, true)])
	_my_turn()
	sh._toggle_equip("s2")
	await _press(await _card(), "act")
	net.turn_use("surge")
	sh._toggle_equip("s2")
	var c: Control = await _card()
	ok("Action Surge after the old shield came off: Use my action, or Never mind", c != null and c.find_child("Don_act", true, false) != null and c.find_child("Don_never", true, false) != null, _words_of(c))
	await _press(c, "act")
	ok("…on, the same turn", _is_on("s2") and not _is_on("sh") and int(net.my_turn().get("acts", 0)) == 2, net.my_turn())
	var said: String = ui._bonus_undo("act_undo")
	ok("…Not used after all: the new one off, the old one on again, nothing waiting", _is_on("sh") and not _is_on("s2") and Don.later(me).is_empty() and said.contains("the Shield, +1 is off again") and said.contains("the Shield is on again"), said)
	ok("…and both actions there again", int(net.my_turn().get("acts", 0)) == 0 and not net.my_turn().get("action", false), net.my_turn())
	await _player_done()

# The DM is with the others: this player's fight waits, and still counts.
func _split() -> void:
	var sh: Control = await _with("2014", [PLATE, SHIELD.merged({"equipped": false}, true)])
	_my_turn()
	var mine: Dictionary = net.fight
	mine["id"] = "mine"
	net.fight = {"id": "theirs", "on": true, "round": 1, "cur": "x1", "list": [{"id": "x1", "name": "Rat", "dev": "", "init": 3, "d": 3, "tie": 1, "conds": []}]}
	net.held = [mine]
	sh._toggle_equip("pl")
	var c: Control = await _card()
	ok("a fight that waits for the DM: plate asks too", c != null and not _is_on("pl"))
	await _press(c, "end")
	ok("…and waits for that fight's end, not the other one's", str(Don.later(me).get("fight", "")) == "mine", Don.later(me))
	net._my_fight_over(net.fight)
	ok("…the others' fight ends: not on yet", not _is_on("pl") and not Don.later(me).is_empty())
	sh._toggle_equip("sh")
	c = await _card()
	ok("…a shield: a reminder, no action to use", c != null and c.find_child("Don_act", true, false) == null and c.find_child("Don_turn", true, false) != null, _words_of(c))
	await _press(c, "cancel")
	net.fight = {}
	net.held = []
	net._my_fight_over(mine)
	ok("…her own fight is over: on", _is_on("pl") and Don.later(me).is_empty())
	await _player_done()

# Its end is never heard of as hers: the DM took her out of it, or the app was closed.
func _missed_end() -> void:
	var sh: Control = await _with("2014", [PLATE])
	_my_turn()
	sh._toggle_equip("pl")
	await _press(await _card(), "end")
	net.fight.list = net.fight.list.slice(1)
	net._don_late()
	ok("taken out of the fight: the plate still waits for its end", not _is_on("pl") and not Don.later(me).is_empty())
	var was: Dictionary = net.fight
	net.fight = {}
	net._my_fight_over(was)
	ok("…over: on", _is_on("pl") and Don.later(me).is_empty())
	Play.set_equipped(me, "pl", false)
	Don.set_later(me, "pl", true, "last week's", "end")
	net.role = "guest"
	net._guest_message({"t": "fight", "f": {}, "held": []})
	ok("the app was closed as it ended: on as the table says there's no fight", _is_on("pl") and Don.later(me).is_empty())
	net.role = "host"
	await _player_done()

# The fight ends while the card is up.
func _under_the_card() -> void:
	var sh: Control = await _with("2024", [PLATE, SHIELD, SHIELD.merged({"id": "s2", "name": "Shield, +1", "equipped": false, "armor": {"type": "shield", "ac": 3}}, true)])
	for x in [["pl", "end"], ["s2", "act"]]:
		_my_turn()
		var was: Dictionary = net.fight
		sh._toggle_equip(x[0])
		var c: Control = await _card()
		net.fight = {}
		await _press(c, x[1])
		ok("the fight ends under the card, then \"%s\": on at once, nothing left waiting" % x[1], _is_on(x[0]) and Don.later(me).is_empty(), Don.later(me))
		net.fight = was
	ok("…and one shield, not none", _is_on("s2") and not _is_on("sh"))
	await _player_done()

# An Animated Shield's own Equip, the assistant, a bag, a shield she isn't trained with.
func _other_ways() -> void:
	var bag := {"id": "bg", "name": "Backpack", "equipped": false, "quantity": 1, "isContainer": true}
	var sh: Control = await _with("2024", [SHIELD.merged({"id": "as", "name": "Animated Shield", "equipped": false, "attuned": true, "requiresAttunement": true}, true), SHIELD, ROPE, bag, LEATHER])
	_my_turn()
	ui._item_ready("as")
	await _frames(3)
	var b := root.find_children("*", "Label", true, false).filter(func(l): return l.text == "Equip" and l.is_visible_in_tree())
	ok("an Animated Shield not in hand: Equip, in the turn's own window", b.size() == 1, b.size())
	tap(_up(b[0]))
	var c: Control = await _card()
	ok("…asks for the action, as any shield", c != null and not _is_on("as") and _words_of(c).contains("each takes an action"), _words_of(c))
	await _press(c, "cancel")
	var desk = load("res://core/agent_desk.gd").new()
	desk.ch = me
	var no: Dictionary = desk.propose([{"op": "equip", "item": "Leather Armor", "on": false}])
	ok("the assistant, in a fight: not armor", no.get("ok") == false and no.get("error") == "in_fight" and str(no.get("why", "")) == Don.IN_A_FIGHT, no)
	ok("…a rope, yes", desk.propose([{"op": "equip", "item": "Rope"}]).get("ok") == true)
	var was: Dictionary = net.fight
	net.fight = {}
	var p: Dictionary = desk.propose([{"op": "equip", "item": "Leather Armor", "on": false}])
	net.fight = was
	ok("…asked before the fight, Yes in it: not changed, and why", p.get("ok") == true and desk.answer(str(p.id), true) == "in_fight" and _is_on("le") and str(load("res://core/agent_tools.gd").outcome(desk, str(p.id)).content[0].text).contains(Don.IN_A_FIGHT), p)
	sh._item_id = "sh"
	sh._move_to("box:bg")
	await _press(await _card(), "act")
	ok("a shield into the backpack: off with the action, and in it", not _is_on("sh") and str(Play.item(me, "sh").get("containerId")) == "bg", Play.item(me, "sh"))
	sh._item_id = "le"
	sh._move_to("box:bg")
	await _press(await _card(), "end")
	ok("…armor: still worn", _is_on("le") and Play.item(me, "le").get("containerId") != "bg")
	net.fight = {}
	net._my_fight_over(was)
	ok("…off and in it once the fight's over", not _is_on("le") and str(Play.item(me, "le").get("containerId")) == "bg", Play.item(me, "le"))
	net.fight = was
	me.modifiers = me.modifiers.filter(func(m): return str(m.get("subType", "")) != "shields")
	mv._changed()
	_my_turn()
	sh._toggle_equip("sh")
	c = await _card()
	ok("2024, not trained with shields: the card says why the AC stays", _words_of(c).contains("You aren't trained with shields, so it adds nothing to your AC."), _words_of(c))
	await _press(c, "cancel")
	await _player_done()
