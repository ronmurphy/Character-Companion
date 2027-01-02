# What opens while the "Update needed" bar is up starts under it (ui/update_bar.gd; the review of 2027-01-01: on a phone on
# its side the HP pad's Heal and Temp HP, and a few windows' titles, were behind it): each window over the whole screen, a
# phone upright and on its side; one that was open before the bar came; the turn order as a list; a picker dragged up.
#   CC_TABLE_PORTS=-19970 godot --headless --path . -s res://tests/under_bar_check.gd
extends SceneTree

const K := preload("res://ui/kit.gd")
const Themes := preload("res://ui/themes.gd")
const Fight := preload("res://core/fight.gd")
const HpPad := preload("res://ui/hp_pad.gd")
const BAR := 36.0

var fails := 0

func ok(what: String, good: bool, got = "") -> void:
	print(("PASS " if good else "FAIL ") + what + ("" if good else "  got: " + str(got)))
	if not good:
		fails += 1

func _initialize() -> void:
	_run.call_deferred()

func _frames(n := 6) -> void:
	for i in n:
		await process_frame

func _mouse(c: Control, at: Vector2, down) -> void:
	var ev: InputEventMouse = InputEventMouseMotion.new() if down == null else InputEventMouseButton.new()
	if down != null:
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = down
	ev.global_position = at
	c.gui_input.emit(ev)

# The window's card: what stands in its middle.
func _card_of(v: Node) -> Control:
	for c in v.find_children("*", "CenterContainer", true, false):
		if c.is_in_group("cc_under_bar"):
			return c.get_child(0)
	return null

func _run() -> void:
	if not OS.get_environment("HOME").begins_with("/tmp"):
		print("FAIL the check's HOME isn't under /tmp")
		quit(1)
		return
	K.S = 1.0
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED  # (main.gd does: a unit is a pixel here)
	load("res://ui/dm_dock.gd").PREFS = "user://under_bar.cfg"
	var t: Dictionary = Themes.get_theme("obsidian")
	var net = load("res://core/table_net.gd").get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.ch = {"id": "dm", "kind": "dm", "identity": {"name": "Dungeon Master"}, "state": {}, "maps": []}
	net.role = "host"
	var druid := {"id": "d", "identity": {"name": "Eri"}, "classes": [{"name": "Druid", "level": 8, "hitDie": 8}], "items": [], "spells": [], "state": {}}
	var wins := {
		"the clock": func(): return load("res://ui/clock_card.gd").open(self, t, net),
		"House rules": func(): return load("res://ui/house_rules.gd").open(self, t, net),
		"Hurt or heal": func(): return load("res://ui/hurt_heal.gd").open(self, t, net),
		"Saved nights": func(): return load("res://ui/nights.gd").open(self, t, net, net.ch),
		"the party's order": func(): return load("res://ui/party_order.gd").open(self, t, net),
		"Ask for a save": func(): return load("res://ui/save_call.gd").open(self, t, net),
		"A trap": func(): return load("res://ui/trap_pick.gd").open(self, t, net, {}, null),
		"Wild Shape": func(): return load("res://ui/wild_shape.gd").open(self, t, druid, func(_r): pass),
		"a moment": func(): return load("res://ui/moments.gd").open(self, t, net),
	}
	for w in [Vector2i(915, 412), Vector2i(412, 915)]:
		root.size = w
		await _frames(3)
		for k in wins:
			K.top_bar = BAR
			var v: Control = wins[k].call()
			await _frames(8)
			var card := _card_of(v)
			var r := card.get_global_rect() if card != null else Rect2()
			ok("%s, %d × %d: all of it under the bar" % [k, w.x, w.y], card != null and r.position.y >= BAR - 0.6 and r.end.y <= w.y + 0.6, r)
			v.queue_free()
			await _frames(2)
	# One that's open as the bar comes, and as it goes (the bar's own doing: ui/update_bar.gd _room).
	K.top_bar = 0.0
	root.size = Vector2i(412, 915)
	var app := Control.new()
	K.full(app)
	root.add_child(app)
	var bar = load("res://ui/update_bar.gd").new().setup(app)
	app.add_child(bar)
	bar.set_process(false)
	var open: Control = wins["House rules"].call()
	await _frames()
	var mid: Control = _card_of(open).get_parent()
	ok("no bar: from the window's top", mid.offset_top == 0.0)
	bar._room(BAR)
	ok("the bar comes: the open window moves under it", mid.offset_top == BAR and app.offset_top == BAR)
	bar._room(0.0)
	ok("…and back once it's gone", mid.offset_top == 0.0 and app.offset_top == 0.0)
	open.queue_free()
	# The HP pad, whose keys are beside the rest on a low screen.
	for w in [Vector2i(915, 412), Vector2i(412, 915), Vector2i(1465, 915)]:
		root.size = w
		K.top_bar = BAR
		await _frames(3)
		var pad = HpPad.open(self, t, druid, func(_r): pass)
		await _frames()
		var card: Control = pad._lift.get_child(0)
		var r := card.get_global_rect()
		ok("the HP pad, %d × %d: all of it under the bar" % [w.x, w.y], r.position.y >= BAR - 0.6 and r.end.y <= w.y + 0.6 and r.position.x >= 0 and r.end.x <= w.x, r)
		ok("…its keys %s" % ("beside the rest" if w.y < 500 else "under the rest"), pad._mid.vertical == (w.y >= 500))
		if w == Vector2i(915, 412):
			pad._types.visible = true
			await _frames()
			ok("…with the types of damage open too", card.get_global_rect().position.y >= BAR - 0.6, card.get_global_rect())
		pad.queue_free()
		await _frames(2)
	# A picker dragged to the top: its handle can still be grabbed.
	root.size = Vector2i(412, 915)
	var box := ColorRect.new()
	box.size = Vector2(300, 200)
	box.position = Vector2(50, 300)
	root.add_child(box)
	var grip := ColorRect.new()
	grip.size = Vector2(300, 30)
	box.add_child(grip)
	K.drag_keep(box, grip, "under_bar_check")
	_mouse(grip, Vector2(100, 310), true)
	_mouse(grip, Vector2(100, 200), null)
	_mouse(grip, Vector2(100, 1), null)
	ok("a picker dragged to the top stops under the bar", box.global_position.y == BAR, box.global_position)
	_mouse(grip, Vector2(100, 1), false)
	box.queue_free()
	# The turn order as a list: in the app's own screen, which starts under the bar.
	K.top_bar = BAR
	app.offset_top = BAR
	net.fight = Fight.start([{"id": "g1", "name": "Bandit", "c": 3, "r": 2, "hp": 30, "hp_max": 52}, {"id": "g2", "name": "Wolf", "c": 4, "r": 2, "hp": 11, "hp_max": 11}], net.my_id())
	net.fight["cur"] = "g1"
	var tu = load("res://ui/turn_ui.gd").new()
	app.add_child(tu)
	tu.set_character(net.ch, "obsidian")
	tu.active = true
	tu.set_process(false)
	tu._hook(net)
	tu.force_mode = "list"
	tu._on_map = true
	for w in [Vector2i(915, 412), Vector2i(1465, 915)]:
		root.size = w
		await _frames(3)
		tu._area = Rect2(0, 86, w.x, w.y - 86)
		tu._build()
		await _frames()
		ok("the turn order as a list, %d × %d: at the top of its room" % [w.x, w.y], is_instance_valid(tu._tracker) and absf(tu._tracker.global_position.y - 86.0) < 0.6, tu._tracker.global_position if is_instance_valid(tu._tracker) else null)
	K.top_bar = 0.0
	net.fight = {}
	net.role = ""
	app.queue_free()
	await _frames()
	print("under_bar: %d failed" % fails)
	quit(1 if fails else 0)
