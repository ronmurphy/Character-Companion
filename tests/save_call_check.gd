# The DM's call for a save (core/table_net.gd call_save, ui/save_ask.gd, ui/save_call.gd, ui/dm_card.gd).
#   unit: the damage typed in the call ("2d6 fire", "10", nothing, nonsense); the history's words.
#   host + guest, two devices on one computer: the host is the DM, the guest a player.
#     The dragon's Fire Breath: "Ask Old Snag to roll" on its card → the player's phone asks, the
#     DM's card says they're rolling, the player rolls with advantage, the damage follows the save,
#     and the card shows what they took (no second, floating card while the card is open; its
#     waiting line has "Type the number"). Then "Call for a save" (a pit trap, CON, DC 17, no
#     damage, the DC hidden, Prone on a fail) → the DM types the number the player says (3) →
#     failed, nothing taken, Prone on their sheet, "Failed" on the phone. Then the player is away
#     when a save is called: it waits, and comes when they're back.
#   godot --headless --path app -s res://tests/save_call_check.gd -- unit
#   CC_TABLE_PORTS=820 CC_TABLE_CFG=/tmp/x/h.cfg CC_TABLE_ID=aaaa godot --headless --path app -s res://tests/save_call_check.gd -- host /tmp/x &
#   CC_TABLE_PORTS=820 CC_TABLE_ASK=127.0.0.1 CC_TABLE_CFG=/tmp/x/g.cfg CC_TABLE_ID=bbbb godot --headless --path app -s res://tests/save_call_check.gd -- guest /tmp/x
extends SceneTree

const Net := preload("res://core/table_net.gd")
const SaveCall := preload("res://ui/save_call.gd")
const CombatLog := preload("res://ui/combat_log.gd")
const Themes := preload("res://ui/themes.gd")

var _fails := 0

func _initialize() -> void:
	_run.call_deferred()

func ok(what: String, good: bool, got = "") -> void:
	print(("PASS " if good else "FAIL ") + what + ("" if good else "  got: " + str(got)))
	if not good:
		_fails += 1

func _wait(cond: Callable, ms: int) -> bool:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < ms:
		if cond.call():
			return true
		await process_frame
	return cond.call()

func _tap(c: Control) -> void:
	if c == null:
		return
	for down in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = down
		ev.global_position = c.get_global_rect().get_center()
		c.gui_input.emit(ev)

func _labels(n: Node) -> Array:
	return n.find_children("*", "Label", true, false).filter(func(x): return x.is_visible_in_tree()).map(func(x): return x.text) if n != null else []

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args[0] == "unit":
		_unit()
	else:
		if OS.get_environment("CC_TABLE_PORTS") == "":
			print("FAIL set CC_TABLE_PORTS=820, so this test can't join a real table")
			quit(1)
			return
		root.size = Vector2i(1400, 900)
		var net = Net.get_net(self)
		if args[0] == "host":
			await _host(net, args[1])
		else:
			await _guest(net)
	quit(1 if _fails else 0)

func _unit() -> void:
	var a: Dictionary = SaveCall.parse_dmg("2d6 fire")
	ok("2d6 fire: rolled, 2 to 12, fire", int(a.get("dmg", 0)) >= 2 and int(a.dmg) <= 12 and a.type == "fire" and str(a.text).begins_with("2d6 ("), a)
	var b: Dictionary = SaveCall.parse_dmg("d8 + 2 cold")
	ok("d8 + 2 cold: 3 to 10, cold", int(b.get("dmg", 0)) >= 3 and int(b.dmg) <= 10 and b.type == "cold", b)
	ok("10: ten, no type", SaveCall.parse_dmg("10") == {"dmg": 10, "type": "", "text": "10"}, SaveCall.parse_dmg("10"))
	ok("nothing typed: no damage", int(SaveCall.parse_dmg("  ").dmg) == 0)
	ok("nonsense: can't be read", SaveCall.parse_dmg("lots of fire").is_empty(), SaveCall.parse_dmg("lots of fire"))
	var t: Dictionary = Themes.get_theme("obsidian")
	var w: Array = CombatLog.words({"k": "hit", "from": "A pit trap", "to": "Eri", "ask": true, "save_only": true, "save_ab": "con", "dc": 17}, t)
	ok("the history: a save asked for, still rolling", w[1] == "CON save, DC 17 · rolling", w)
	w = CombatLog.words({"k": "hit", "from": "A pit trap", "to": "Eri", "save_only": true, "taken": 0, "saved": false, "note": "CON save: their d20 (3) + 0 = 3 vs DC 17: failed"}, t)
	ok("the history: failed, with the roll", w[1] == "failed the save (CON save: their d20 (3) + 0 = 3 vs DC 17: failed)", w)

func _host(net, dir: String) -> void:
	var img := Image.create(64, 64, false, Image.FORMAT_RGB8)
	img.save_png(dir.path_join("m.png"))
	var rec := {"map": dir.path_join("m.png"), "grid": {"across": 8, "down": 8}, "tokens": [
		{"id": "p1", "name": "Old Snag", "owner": "bbbb", "c": 1, "r": 1},
		{"id": "d1", "name": "Young Red Dragon", "art": "young-red-dragon", "c": 3, "r": 1, "hp": 178, "hp_max": 178, "target": "p1"}]}
	var dm := {"id": "dm", "kind": "dm", "identity": {"name": "Dungeon Master"}, "maps": [rec], "state": {}}
	print("host: ", net.host(dm, func(): pass))  # never saved: nothing written outside the test
	load("res://ui/dm_dock.gd").PREFS = dir.path_join("app.cfg")  # the DC switch remembered here, not in the app's own
	net.shared_file = "m.png"
	var t: Dictionary = Themes.get_theme("obsidian")
	var t0 := Time.get_ticks_msec()
	var in_ := false
	while Time.get_ticks_msec() - t0 < 20000 and not in_:
		await process_frame
		for x in net.waiting():
			net.let_in(x.id, true)
		in_ = net.peers.values().any(func(pp): return str(pp.device) == "bbbb" and pp.state == "in")
	ok("the player is in", in_)
	if not in_:
		return
	var mv: Control = load("res://ui/map_view.gd").new().setup(dm, t)
	root.add_child(mv)
	await _wait(func(): return false, 300)
	# The dragon's card, its Fire Breath rolled (40 fire, DC 17 DEX) at Old Snag.
	for i in mv._tokens().size():
		if str(mv._tokens()[i].get("id", "")) == "d1":
			mv._sel = i
			mv.card_for = "d1"
	mv.card_state["d1"] = {"target": "", "lines": [["Fire Breath → Old Snag", 12, Color.WHITE]], "typing": -1,
		"send": {"attack": "Fire Breath", "dmg": 40, "type": "fire", "dc": true, "crit": false, "ac": 0, "dc_n": 17, "dc_ab": "DEX"}}
	mv._show_token_bar()
	await _wait(func(): return false, 200)
	var ask: Control = mv._card_node.find_child("AskToRoll", true, false) if is_instance_valid(mv._card_node) else null
	ok("the card: Ask Old Snag to roll, beside Failed and Saved", ask != null and "Ask Old Snag to roll ›" in _labels(ask) and "Failed: send 40 ›" in _labels(mv._card_node), _labels(mv._card_node) if is_instance_valid(mv._card_node) else "no card")
	_tap(ask)
	await _wait(func(): return false, 200)
	var hit: Dictionary = {}
	for e in net.combat_log:
		if e.get("ask", false) and str(e.get("to_dev", "")) == "bbbb":
			hit = e
	ok("asked: in the history, a DEX save at DC 17 for Old Snag", str(hit.get("save_ab", "")) == "dex" and int(hit.get("dc", 0)) == 17 and str(hit.get("attack", "")) == "Fire Breath", hit)
	ok("the card says they're rolling, with Type the number", "Old Snag: rolling their DEX save…" in _labels(mv._card_node)
		and mv._card_node.find_child("TypeNum_bbbb", true, false) != null, _labels(mv._card_node))
	await _wait(func(): return false, 1000)  # the player's card is up by now; the DM's floating card would be too
	ok("no second, floating card for it while the monster's card is open", not _labels(root).any(func(x): return str(x).begins_with("Waiting for their DEX save")), _labels(root))
	ok("the player's save comes back", await _wait(func(): return net.log_entry(str(hit.get("id", ""))).has("taken"), 15000))
	var e1: Dictionary = net.log_entry(str(hit.get("id", "")))
	var made: bool = e1.get("saved", false)
	ok("the damage follows the save: 20 if made, 40 if not", int(e1.get("taken", -1)) == (20 if made else 40) and str(e1.get("note", "")).contains("advantage:"), e1)
	await _wait(func(): return false, 300)
	ok("the card shows what they took", _labels(mv._card_node).any(func(x): return str(x).begins_with("Old Snag took %d fire · " % int(e1.get("taken", 0)))), _labels(mv._card_node))
	# Call for a save: a pit trap, CON, DC 17, no damage; the DM types the number the player says.
	var pop: Control = SaveCall.open(self, t, net)
	await _wait(func(): return false, 100)
	(pop.find_child("What", true, false) as LineEdit).text = "A pit trap"
	_tap(pop.find_child("Ab_CON", true, false))
	await process_frame
	_tap(pop.find_child("DcUp", true, false))
	await process_frame
	_tap(pop.find_child("DcUp", true, false))
	await process_frame
	_tap(pop.find_child("HideDc", true, false))
	await process_frame
	_tap(pop.find_child("Cond_Prone", true, false))
	await process_frame
	var half: Control = pop.find_child("Half", true, false)
	ok("no damage typed: no Half on a success", half != null and not half.visible)
	pop._dmg.text = "2d6 fire"
	pop._dmg.text_changed.emit(pop._dmg.text)
	ok("damage typed: Half on a success shows", half != null and half.visible)
	pop._dmg.text = ""
	pop._dmg.text_changed.emit("")
	ok("the call: Old Snag ticked, Ask 1 to roll, the DC hidden, Prone on a fail", "Ask 1 to roll ›" in _labels(pop) and "17" in _labels(pop)
		and "DC hidden from them" in _labels(pop) and load("res://ui/save_call.gd").hides_dc() and pop._conds == ["Prone"], _labels(pop))
	_tap(pop.find_child("SendCall", true, false))
	await _wait(func(): return false, 200)
	ok("the call closes", root.get_node_or_null("SaveCall") == null)
	var trap: Dictionary = {}
	for e in net.combat_log:
		if e.get("ask", false) and str(e.get("from", "")) == "A pit trap":
			trap = e
	ok("the trap's save in the history: CON, DC 17, nothing to take", str(trap.get("save_ab", "")) == "con" and int(trap.get("dc", 0)) == 17 and trap.get("save_only", false), trap)
	await _wait(func(): return _labels(root).any(func(x): return str(x).begins_with("Waiting for their CON save (DC 17)")), 5000)
	net.send_save_num("bbbb", str(trap.get("id", "")), 3)
	ok("the number the DM typed decides it: failed, nothing taken", await _wait(func(): return net.log_entry(str(trap.get("id", ""))).has("taken"), 10000)
		and int(net.log_entry(str(trap.id)).taken) == 0 and not net.log_entry(str(trap.id)).get("saved", true) and str(net.log_entry(str(trap.id)).note).contains("their d20 (3)"), net.log_entry(str(trap.get("id", ""))))
	var note := str(net.log_entry(str(trap.get("id", ""))).get("note", ""))
	ok("the history: no DC (hidden), and now prone", not note.contains("vs DC") and note.contains("(now prone)"), note)
	ok("the DM's card for the trap says Failed", await _wait(func(): return "Failed" in _labels(root) and "A pit trap · CON save" in _labels(root), 3000), _labels(root))
	# The player goes (their phone asleep): a save called now waits for them.
	var gone := await _wait(func(): return not net.peers.values().any(func(pp): return str(pp.device) == "bbbb" and pp.state == "in"), 15000)
	ok("the player went", gone)
	var rock: Array = net.call_save(["bbbb"], {"what": "A falling rock", "ab": "dex", "dc": 12})
	ok("a save called while they're away waits for them", net._note_wait.get("bbbb", []).size() == 1, net._note_wait)
	var back := false
	var t1 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t1 < 20000 and not back:
		await process_frame
		for x in net.waiting():
			net.let_in(x.id, true)
		back = net.peers.values().any(func(pp): return str(pp.device) == "bbbb" and pp.state == "in")
	ok("they're back, and it went to them", back and not net._note_wait.has("bbbb"), net._note_wait)
	ok("their roll comes back", await _wait(func(): return net.log_entry(str(rock[0]) if rock.size() else "").has("taken"), 15000))
	net.log_put({"k": "fight", "text": "done"})
	await _wait(func(): return false, 1500)

func _guest(net) -> void:
	var gch := {"id": "g1", "identity": {"name": "Old Snag"}, "classes": [{"name": "Fighter", "level": 5}], "maps": [],
		"hp": {"base": 44}, "abilities": {"dex": {"base": 14}, "con": {"base": 10}}, "state": {}}
	net.look(gch, func(): pass)
	ok("finds the table", await _wait(func(): return net.found.size() > 0, 8000), net.found)
	if net.found.is_empty():
		return
	var tb: Dictionary = net.found.values()[0]
	net.join(tb.ip, tb.port)
	ok("let in", await _wait(func(): return net.status.begins_with("At "), 8000), net.status)
	ok("the DM asks for a save", await _wait(func(): return root.get_node_or_null("SaveAsk") != null, 15000))
	var card: Control = root.get_node_or_null("SaveAsk")
	var texts := _labels(card)
	ok("the card: DEX, DC 17, Fire Breath, your bonus, the damage", "The DM asks for a save" in texts and "DEX save · DC 17 · Fire Breath" in texts
		and "Your DEX save: +2" in texts and "On a fail: 40 fire. On a success: half." in texts, texts)
	await _wait(func(): return false, 1200)  # the DM sees it waiting
	_tap(card.find_child("Mode_Advantage", true, false))
	await process_frame
	_tap(card.find_child("SaveRoll", true, false))
	ok("Roll closes it", await _wait(func(): return root.get_node_or_null("SaveAsk") == null, 2000))
	var hp: int = load("res://core/engine.gd").compute(gch).hitPoints.current
	ok("the damage is on the sheet: 44 less 20 or 40", hp == 24 or hp == 4, hp)
	# The trap: the DM types the number (3) while the card is up.
	ok("the DM asks again (the trap)", await _wait(func(): return root.get_node_or_null("SaveAsk") != null, 15000))
	ok("the trap's card: CON and what it is, the DC hidden, prone on a fail", "CON save · A pit trap" in _labels(root.get_node_or_null("SaveAsk"))
		and "On a fail: prone." in _labels(root.get_node_or_null("SaveAsk")), _labels(root.get_node_or_null("SaveAsk")))
	ok("the DM's number closes it", await _wait(func(): return root.get_node_or_null("SaveAsk") == null, 15000))
	ok("Failed, on the phone", await _wait(func(): return "Failed" in _labels(root), 3000), _labels(root))
	ok("nothing taken", int(load("res://core/engine.gd").compute(gch).hitPoints.current) == hp)
	ok("prone, on the sheet and the card", load("res://core/play.gd").has_condition(gch, "Prone") and "You're prone now: it's on your sheet." in _labels(root), _labels(root))
	# Away for a moment (the phone asleep): the DM's next save waits, and comes when we're back.
	await _wait(func(): return false, 500)
	net.stop()
	await _wait(func(): return false, 3000)
	net.look(gch, func(): pass)
	await _wait(func(): return net.found.size() > 0, 8000)
	if net.found.size():
		tb = net.found.values()[0]
		net.join(tb.ip, tb.port)
	ok("back at the table", await _wait(func(): return net.status.begins_with("At "), 8000), net.status)
	ok("the save called while away comes", await _wait(func(): return root.get_node_or_null("SaveAsk") != null, 15000))
	var rk: Control = root.get_node_or_null("SaveAsk")
	ok("it's the falling rock, DC 12", "DEX save · DC 12 · A falling rock" in _labels(rk), _labels(rk))
	if rk != null:
		_tap(rk.find_child("SaveRoll", true, false))
	await _wait(func(): return net.combat_log.any(func(e): return str(e.get("text", "")) == "done"), 20000)
