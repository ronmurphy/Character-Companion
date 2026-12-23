# The questions a player gets on a phone held upright, and the DM's reaction card, after the
# table run of 2026-12-09 (the user):
#   - "Burning Hands · who's in it?" fits the phone: Cancel and Cast on screen (they were under its
#     bottom edge, and Gwark had to leave the table), and the phone's Back cancels it.
#   - the lists' faces have the rings the map's picture has ("the list needs the same ring colors").
#   - the turn strip's Move with no map on screen opens the map instead of spending all the feet.
#   - Hellish Rebuke: the app rolls the monster's save, a green check on that button.
#   godot --headless --path app -s res://tests/pickers_check.gd -- ../samples/ddb-100000001.json OUTDIR
extends SceneTree

const K := preload("res://ui/kit.gd")
const Fight := preload("res://core/fight.gd")
const Themes := preload("res://ui/themes.gd")

var fails := 0

func eq(what: String, got, want) -> void:
	if str(got) == str(want):
		print("ok   ", what)
	else:
		fails += 1
		print("FAIL ", what, ": got ", got, ", want ", want)

func _label(n: Node, text: String, ends := false) -> Label:
	if n == null:
		return null
	if n is Label and ((n as Label).text == text or (ends and (n as Label).text.ends_with(text))):
		return n
	for k in n.get_children():
		var r := _label(k, text, ends)
		if r != null:
			return r
	return null

func _named(n: Node, nm: String) -> Array:
	var out := []
	if n.name == nm:
		out.append(n)
	for k in n.get_children():
		out.append_array(_named(k, nm))
	return out

# A tap on the tappable control around a label, as a finger would.
func tap(lb: Node) -> bool:
	var c: Node = lb
	while c is Control:
		if (c as Control).mouse_default_cursor_shape == Control.CURSOR_POINTING_HAND:
			var d := InputEventMouseButton.new()
			d.button_index = MOUSE_BUTTON_LEFT
			d.pressed = true
			c.gui_input.emit(d)
			var u: InputEventMouseButton = d.duplicate()
			u.pressed = false
			c.gui_input.emit(u)
			return true
		c = c.get_parent()
	return false

func frames(n := 3) -> void:
	for k in n:
		await process_frame

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var dir: String = args[1] if args.size() > 1 else "/tmp"
	var ch: Dictionary = load("res://tests/test_char.gd").read(args[0])
	var t := Themes.get_theme("obsidian")
	var img := Image.create(600, 400, false, Image.FORMAT_RGB8)
	img.fill(Color(0.4, 0.35, 0.3))
	var map_path := dir.path_join("pickmap.png")
	img.save_png(map_path)
	var net = load("res://core/table_net.gd").get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.map_in = true  # the table's map has come
	net.role = "guest"
	net.ch = ch
	net.shared_file = map_path.get_file()
	# Goblin and its copies (all one colour, as copies are), Gwark and Eri.
	ch["maps"] = [{"map": map_path, "table": true, "grid": {"x": 0.0, "y": 0.0, "w": 1.0 / 30, "h": 0.05, "across": 30, "down": 20},
		"tokens": [{"id": "me", "name": "Gwark da Nasty", "me": true, "c": 12, "r": 12, "color": "#4f8fd9"},
		{"id": "g1", "name": "Goblin", "art": "goblin", "c": 14, "r": 8, "color": "#d9a84f"},
		{"id": "g2", "name": "Goblin 2", "art": "goblin", "c": 15, "r": 8, "color": "#d9a84f", "join_as": "g1"},
		{"id": "g3", "name": "Goblin 3", "art": "goblin", "c": 16, "r": 8, "color": "#d9a84f", "join_as": "g1"},
		{"id": "e", "name": "Eri", "owner": "y", "c": 10, "r": 12, "color": "#e07bb5"}]}]

	# 1. Who's in it, on a phone upright (412 × 915), laid out as it opens on the phone: the card
	# and its buttons on the screen.
	var phone := Control.new()
	phone.size = Vector2(412, 915)
	root.add_child(phone)
	var chosen := {}
	var pic: Control = load("res://ui/map_still.gd").make(net, ch, t, chosen)
	eq("the table's map makes a picture", pic != null, true)
	var q = load("res://ui/map_still.gd").new()
	q.t = t
	q._modal = true
	q._ask_area(self, net, pic, chosen, {"shape": "cone", "size": 15, "title": "Burning Hands · 3d6 fire · DEX DC 16, half on a save"})
	var res := []
	q.done.connect(func(r): res.append(r))
	phone.add_child(q)
	await frames(6)
	var card: Control = q.get_child(q.get_child_count() - 1)
	var cast := _label(q, "Tick who's in it")
	var cancel := _label(q, "Cancel")
	eq("the card ends above the phone's bottom edge", card.get_global_rect().end.y <= 915.0 + 0.5, true)
	eq("Cancel and Cast are on the screen", [cancel != null and cancel.get_global_rect().end.y <= 915.0, cast != null and cast.get_global_rect().end.y <= 915.0], [true, true])
	eq("the phone's Back is the question's, not the app's, while it's up", quit_on_go_back, false)
	# Each face's ring: the picture's colour for that token, and the three goblins told apart.
	var TP = load("res://ui/target_pick.gd")
	var rings: Array = ["g1", "g2", "g3"].map(func(id): return pic.ring_for(id))
	eq("the goblins' rings on the picture differ (copies share a colour)", [rings[0] != rings[1], rings[1] != rings[2], rings[0] != rings[2]], [true, true, true])
	eq("a list's ring is the picture's", TP.ring_color(pic, {"id": "g2", "color": "#d9a84f"}) == rings[1], true)
	eq("with no picture, the map's own colour", TP.ring_color(null, {"id": "g2", "color": "#d9a84f"}) == Color("#d9a84f"), true)
	root.propagate_notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	await frames(2)
	eq("Back cancels it", res, [{"cancel": true}])
	eq("and Back is the app's again", quit_on_go_back, true)

	# 2. Who are you attacking (in a fight, my turn): Back cancels; the pegboard under it stays.
	# The three goblins in the fight (the list has only those in my fight: the user's test, 2026-12-20).
	var f := Fight.start([{"id": "me", "name": "Gwark da Nasty", "owner": net.device_id()}, {"id": "g1", "name": "Goblin", "art": "goblin"},
		{"id": "g2", "name": "Goblin 2", "art": "goblin"}, {"id": "g3", "name": "Goblin 3", "art": "goblin"}], net.device_id())
	Fight.set_init(f, "me", 18, 14)
	for gid in ["g1", "g2", "g3"]:
		Fight.set_init(f, gid, 1, 1)
	Fight.next(f)
	net.fight = f
	net.turn = {}
	var sh = load("res://ui/sheet.gd").new().setup(ch)
	root.add_child(sh)
	var ui = load("res://ui/turn_ui.gd").new()
	root.add_child(ui)
	ui.set_character(ch, "obsidian")
	ui.active = true
	ui.net = net
	await frames(4)
	eq("Gwark's turn", net.is_my_turn(), true)
	var mv := _label(ui, " ft left", true)
	eq("the strip shows Move", mv != null, true)
	var tu: Dictionary = net.my_turn()
	tap(mv)
	await frames(4)
	var pegs: Array = root.get_children().filter(func(n): return n.get_script() == load("res://ui/table_map.gd"))
	eq("Move with no map on screen: the map comes up to walk on, no feet spent", [pegs.size(), int(tu.get("moved", 0))], [1, 0])
	var tp = TP.new()
	var ok: bool = tp.setup(self, t, "Vicious Shortbow", 80, 320)
	eq("the attack's question opens", ok, true)
	var got := []
	tp.done.connect(func(r): got.append(r))
	root.add_child(tp)
	await frames(2)
	eq("its list has the picture above it", tp._pic != null, true)
	# A sword's question: the goblins 4 squares away are past its reach, greyed, still there to pick
	# (the user, 2026-12-09); the bow's are all in range, none greyed.
	var tp2 = TP.new()
	tp2.setup(self, t, "Longsword", 5)
	var lab := func(n: Node) -> Array: return n.find_children("*", "Label", true, false).map(func(l): return str(l.text))
	var grey_rows := func(n: Node) -> int: return n.find_children("*", "", true, false).filter(func(c): return c.has_meta("greyed")).size()
	eq("the sword: 3 goblins greyed, and it says why", [grey_rows.call(tp2), lab.call(tp2).has("Greyed: farther than Longsword reaches (1 square).")], [3, true])
	eq("the bow: none greyed, no words", [grey_rows.call(tp), lab.call(tp).any(func(w): return w.begins_with("Greyed"))], [0, false])
	tp2.free()
	root.propagate_notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	await frames(2)
	eq("Back cancels the attack's question", got, [{"cancel": true}])
	eq("and leaves the map under it open", pegs.size() and is_instance_valid(pegs[0]) and not pegs[0].is_queued_for_deletion(), true)
	for p in pegs:
		p.queue_free()
	ui.queue_free()
	sh.queue_free()
	net.fight = {}
	await frames(2)

	# 3. Hellish Rebuke on the DM's screen: the goblin's save rolled, a green check on that button;
	# a token with no stat block: no roll, no check. Many times, so both outcomes come up.
	net.role = "host"
	var HC = load("res://ui/hit_card.gd")
	var seen := {}
	var right := 0
	for k in 40:
		HC.react(self, t, {"effect": "rebuke", "name": "Hellish Rebuke", "who": "Eri", "dmg": 12, "type": "fire", "dc": 14,
			"save": "Dexterity", "target": "Goblin 2", "target_id": "g2", "lines": ["→ Goblin 2 · DC 14 Dexterity save"]}, net)
		await process_frame
		var box: Control = HC._layer(self)
		var c: Node = box.get_child(box.get_child_count() - 1)
		var said: Array = _named(c, "RebukeRoll")
		var ticks: Array = _named(c, "Rolled")
		if said.size() == 1 and ticks.size() == 1:
			var s: String = said[0].text
			var saved := s.ends_with(": saved")
			seen[saved] = true
			# The check sits in the button that says what the roll said.
			var btn: Node = ticks[0].get_parent()
			var words := _label(btn, "Saved: 6") != null if saved else _label(btn, "Failed: 12") != null
			if words and s.begins_with("Goblin 2's DEX save: d20 ("):
				right += 1
		c.queue_free()
	eq("40 rebukes: the roll said and the check on the button it says", right, 40)
	eq("both a save and a fail came up", seen.size(), 2)
	HC.react(self, t, {"effect": "rebuke", "name": "Hellish Rebuke", "who": "Eri", "dmg": 12, "type": "fire", "dc": 14,
		"save": "Dexterity", "target": "Crate", "target_id": "nope", "lines": []}, net)
	await process_frame
	var box2: Control = HC._layer(self)
	var c2: Node = box2.get_child(box2.get_child_count() - 1)
	eq("no stat block: no roll, no check, both buttons", [_named(c2, "RebukeRoll").size(), _named(c2, "Rolled").size(), _label(c2, "Failed: 12") != null, _label(c2, "Saved: 6") != null], [0, 0, true, true])

	# 4. The table's message on a phone (the user's screenshot, 2026-12-09: Gwark's initiative
	# centred on the left edge, half off the screen): added to a screen already its size, as the app
	# adds it; the message in the middle, all of it on the screen.
	var scr := Control.new()
	scr.size = Vector2(412, 915)
	root.add_child(scr)
	var bn: Control = load("res://ui/table_banner.gd").new()
	scr.add_child(bn)
	await frames(2)
	net.say("init", "Initiative: d20 (14) + 5 = 19", 5)
	await frames(4)
	var msg := _label(bn, "Initiative: d20 (14) + 5 = 19")
	var cr: Rect2 = bn._card.get_child(0).get_global_rect() if bn._card != null and bn._card.get_child_count() else Rect2()
	eq("the banner fills its screen", bn.size, Vector2(412, 915))
	eq("its message is on the screen, in the middle", [msg != null, cr.position.x >= 0.0, cr.end.x <= 412.0, absf(cr.get_center().x - 206.0) < 2.0], [true, true, true, true])
	print("%d failed" % fails)
	quit(1 if fails else 0)
