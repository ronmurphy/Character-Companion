# Concentration ending takes its spell off (game night 2026-12-18: Charlie's paladin failed the save
# and Shield of Faith's +2 AC stayed): the question after a hit is never lost, and the spell's effect
# goes with the concentration at a table, away from one and after a restart.
# godot --headless --path . -s res://tests/conc_check.gd -- OUT_DIR   (with CC_TABLE_PORTS)
extends SceneTree

const Maker := preload("res://core/maker.gd")
const Play := preload("res://core/play.gd")
const ItemPlay := preload("res://core/item_play.gd")
const Rules := preload("res://core/engine.gd")
const TableNet := preload("res://core/table_net.gd")

var failed := 0

func ok(name: String, cond: bool, got = null) -> void:
	print(("PASS " if cond else "FAIL ") + name + ("" if cond else "  got: " + str(got)))
	if not cond:
		failed += 1

func _pal() -> Dictionary:
	var ch: Dictionary = Maker.make({"year": "2014", "class": "Paladin", "level": 5})
	ch["id"] = "pal"
	Rules.compute(ch)
	return ch

func _ac(ch: Dictionary) -> int:
	return int(Rules.compute(ch).armorClass.total if Rules.compute(ch).armorClass is Dictionary else Rules.compute(ch).armorClass)

func _faith(ch: Dictionary) -> void:
	Play.concentrate(ch, "Shield of Faith", "", 1)
	ItemPlay.add_spell(ch, {"name": "Shield of Faith", "level": 1, "conc": "Shield of Faith", "from": "", "by": "", "hours": 0.17})

func _button(sh: Control, words: String) -> Control:
	for l in root.find_children("*", "Label", true, false):
		if str(l.text).begins_with(words) and not l.is_queued_for_deletion() and l.is_visible_in_tree():
			var p: Node = l
			while p != null and p != sh.get_parent():
				if p.is_queued_for_deletion():
					break
				if p is PanelContainer:
					return p
				p = p.get_parent()
	return null

func _tap(c: Control) -> void:
	for down in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = down
		c.gui_input.emit(ev)

func _wait(sec: float) -> void:
	await create_timer(sec).timeout
	await process_frame

func _initialize() -> void:
	create_timer(50).timeout.connect(func():
		print("FAIL conc_check: stopped partway")
		quit(1))
	_run.call_deferred()

func _run() -> void:
	root.size = Vector2i(420, 900)

	# ---- 1. away from a table ----
	var ch := _pal()
	var ac := _ac(ch)
	_faith(ch)
	ok("1. Shield of Faith: +2 AC", _ac(ch) == ac + 2, [ac, _ac(ch)])
	var sh: Control = load("res://ui/sheet.gd").new().setup(ch)
	root.add_child(sh)
	sh.size = Vector2(420, 900)
	await _wait(0.1)
	sh._status_set("conc", "")
	await _wait(0.1)
	ok("1. End it, away from a table: the +2 goes", _ac(ch) == ac, [ac, _ac(ch)])

	# ---- 2. the question after a hit ----
	_faith(ch)
	sh.outside_hit(9)
	await _wait(2.7)
	ok("2. 9 damage: the question comes", _button(sh, "Lost it") != null)
	sh.outside_hit(0)  # anything from the table: a condition, a heal, the DM's Undo
	await _wait(0.2)
	ok("2. the sheet made again: the question is still there", _button(sh, "Lost it") != null and Play.concentration(ch) == "Shield of Faith")
	if _button(sh, "Lost it") != null:
		_tap(_button(sh, "Lost it"))
	await _wait(0.2)
	ok("2. Lost it: over, and the +2 with it", Play.concentration(ch) == "" and _ac(ch) == ac and _button(sh, "Lost it") == null, [Play.concentration(ch), _ac(ch), ac])

	# ---- 3. closed by accident, and the app closed ----
	_faith(ch)
	sh.outside_hit(24)
	await _wait(2.7)
	sh._conc_pop.queue_free()  # a tap beside it
	await _wait(0.1)
	sh.outside_hit(0)
	await _wait(0.2)
	ok("3. closed unanswered: it doesn't jump back up at every redraw", _button(sh, "Lost it") == null)

	# ---- what a cast said, up still when the table redraws the sheet (an Invisibility its own cast ended: the review, 2027-01-02) ----
	sh._toast("Misty Step", "You're there.", "")
	await _wait(0.2)
	sh.outside_hit(0)
	await _wait(0.2)
	var up: bool = is_instance_valid(sh._toast_node) and not sh._toast_node.is_queued_for_deletion() and sh._toast_node.get_parent() == sh.overlay and sh._toast_node.is_visible_in_tree()
	ok("3. a message stays up as the sheet is made again", up and sh._toast_node.find_children("*", "Label", true, false).any(func(l): return str(l.text) == "Misty Step"))
	sh.outside_hit(0)
	sh._toast("Shield", "+5", "")
	await _wait(0.2)
	ok("…the next one takes its place", sh.overlay.find_children("*", "Label", true, false).filter(func(l): return str(l.text) in ["Misty Step", "Shield"]).map(func(l): return str(l.text)) == ["Shield"])
	await _wait(4.8)
	ok("…and it still goes by itself", not is_instance_valid(sh._toast_node))
	var line: Control = sh.conc_line_ui()
	root.add_child(line)
	ok("3. the concentration line has Save DC 12", line.find_child("ConcSave", true, false) != null and line.find_child("ConcSave", true, false).find_children("*", "Label", true, false)[0].text == "Save DC 12")
	line.free()
	sh.queue_free()
	await _wait(0.1)
	var ch2: Dictionary = JSON.parse_string(JSON.stringify(ch))  # as saved and opened again
	sh = load("res://ui/sheet.gd").new().setup(ch2)
	root.add_child(sh)
	await _wait(0.3)
	ok("3. the app opened again: the save still owed is asked", _button(sh, "Lost it") != null and Play.conc_due(ch2) == [24], Play.conc_due(ch2))
	_tap(_button(sh, "Kept it"))
	await _wait(0.2)
	ok("3. Kept it: still concentrating, nothing owed", Play.concentration(ch2) == "Shield of Faith" and Play.conc_due(ch2).is_empty() and _ac(ch2) == ac + 2)

	# ---- 4. at a table: the DM's hit, and its Undo ----
	var net = TableNet.get_net(self)
	net.host(ch2, func(): pass)
	await _wait(0.1)
	net.take_hit({"id": "h1", "from": "Goblin", "dmg": 7, "type": "slashing"})
	net.take_hit({"id": "h2", "from": "Goblin", "dmg": 22, "type": "slashing"})
	await _wait(2.8)
	ok("4. two hits from the DM: a save for each", Play.conc_due(ch2) == [7, 22] and _button(sh, "Roll CON saves") != null, Play.conc_due(ch2))
	net._fix("h2", 10, "half")
	ok("4. the DM halves the second: its save is for 12", Play.conc_due(ch2) == [7, 12], Play.conc_due(ch2))
	net._fix("h2", -1, "Undo")
	ok("4. …undoes it: one save left", Play.conc_due(ch2) == [7], Play.conc_due(ch2))
	await _wait(0.3)
	ok("4. the question follows", _button(sh, "Roll CON save ") != null and _button(sh, "Roll CON saves") == null)
	net._fix("h1", -1, "Undo")
	await _wait(0.3)
	ok("4. both undone: no question", Play.conc_due(ch2).is_empty() and _button(sh, "Lost it") == null)
	sh._status_set("conc", "")
	await _wait(0.2)
	ok("4. ended at the table: the +2 goes", _ac(ch2) == ac, _ac(ch2))

	# ---- 5. held on a friend, the app restarted before it ends ----
	Play.concentrate(ch2, "Shield of Faith", "", 1)
	await _wait(0.1)
	net.send_buff("devF", {"name": "Shield of Faith", "conc": "Shield of Faith", "level": 1})
	ok("5. kept with the character who it's on", ch2.state.get("heldOn", {}).get("Shield of Faith", {}).has("devF"), ch2.state.get("heldOn"))
	net.stop()
	await _wait(0.1)
	net._note_wait = {}
	net.host(ch2, func(): pass)
	await _wait(0.1)
	ok("5. back at a table: taken up again", net._buff_sent.has("Shield of Faith"), net._buff_sent)
	sh._status_set("conc", "")
	await _wait(0.2)
	ok("5. it ends: the friend's device is told, and it's forgotten", JSON.stringify(net._note_wait).contains("buff_end") and not ch2.state.has("heldOn"), [net._note_wait, ch2.state.get("heldOn")])
	net.stop()
	sh.queue_free()
	await _wait(0.1)
	print("conc_check: %d failed" % failed)
	quit(1 if failed else 0)
