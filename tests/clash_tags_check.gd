# Two spells that clash on the DM's map (ui/clash_tags.gd; the user's pick A, 2026-12-30): the note is short, the two names
# glow till one is ended, left be or they part, and a tap on one opens End it / Leave it, with Tools closed.
# Through tests/all.sh (clash_tags). -- OUT_DIR
extends "res://tests/lying_check.gd"

const Light := preload("res://core/spell_light.gd")
const ClashTags := preload("res://ui/clash_tags.gd")
const RUNS := 21

func _frames(n := 4) -> void:
	for i in n:
		await process_frame

func _run() -> void:
	var dir: String = OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args().size() else "/tmp"
	var net = load("res://core/table_net.gd").get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.save_cb = func(): pass
	var im := Image.create(400, 400, false, Image.FORMAT_RGB8)
	im.fill(Color(0.5, 0.5, 0.5))
	im.save_png(dir.path_join("m.png"))
	im.save_png(dir.path_join("n.png"))
	var toks := [{"id": "p1", "name": "Eri", "owner": "d1", "c": 2, "r": 17}, {"id": "o1", "name": "Orc", "art": "orc", "c": 18, "r": 18, "hp": 15, "hp_max": 15}]
	var rec := {"map": dir.path_join("m.png"), "table": true, "light": "dark", "grid": {"across": 20, "down": 20, "x": 0.0, "y": 0.0, "w": 0.05, "h": 0.05, "feet": 5}, "walls": [], "tokens": toks}
	net.ch = {"id": "dm", "kind": "dm", "identity": {"name": "DM"}, "state": {}, "maps": [rec, {"map": dir.path_join("n.png"), "table": true, "grid": {"across": 20, "down": 20, "x": 0.0, "y": 0.0, "w": 0.05, "h": 0.05}, "tokens": []}]}
	net.shared_file = "m.png"
	net.role = "host"
	net.make_dm(net.device_id())
	rec = net.host_rec()
	root.size = Vector2i(900, 900)
	var mv = load("res://ui/map_view.gd").new().setup(net.ch, load("res://ui/themes.gd").get_theme("obsidian"))
	root.add_child(mv)
	mv.size = Vector2(900, 900)
	await _frames(8)
	mv.set_view_mode("2d")
	await _frames()
	var tick := func(at: int) -> void:
		Light.lay(net)
		net._clash_tick(at)
		mv.refresh()
		await _frames()
	var glows := func() -> Array:
		var out := ClashTags.tags(mv, mv._sq_px).map(func(x): return x[1])
		out.sort()
		return out
	rec["veils"] = load("res://core/veils.gd").clean([{"id": "dk", "k": "dark", "ft": 15, "at": [10.0, 6.0], "by": "d2", "who": "Kell", "lv": 2}])
	await tick.call(1000)
	ok("a Darkness alone: nothing glows", glows.call() == [] and net.clashing().is_empty())
	var fs := _line(net, "Flaming Sphere", "2024", true, {"shape": "cube", "feet": 5, "bx": 10.0, "by": 13.0, "bn": 1.0})
	_line(net, "Grease", "2024", false, {"shape": "cube", "feet": 10, "bx": 3.0, "by": 3.0, "bn": 2.0})
	await tick.call(10000)
	ok("the note is up for 6 seconds", net.CLASH_SECS == 6.0 and is_instance_valid(mv._note_node))
	ok("a Flaming Sphere's light meets it: both names glow, no other's", glows.call() == ["Darkness · Kell", "Flaming Sphere · Eri"], glows.call())
	var box := func(said: String) -> Rect2:
		var l: Array = ClashTags.tags(mv, mv._sq_px).filter(func(x): return x[1] == said)
		return l[0][0] if l.size() else Rect2()
	var drawn: Array = mv._shade.veil.name_spots(mv._shade, mv.t.fb, mv._sq_px, load("res://ui/kit.gd").S).filter(func(x): return x[0].n == "Flaming Sphere")
	ok("…round the name itself", drawn.size() == 1 and drawn[0][2] == box.call("Flaming Sphere · Eri"), drawn)
	var tap := func(p: Vector2) -> void:
		mv._down(p)
		mv._up(p)
		await _frames()
	var card := func() -> Control: return root.find_child("ClashCard", true, false) if is_instance_valid(mv._pop_node) else null
	var press := func(n: String) -> void:
		var b = root.find_child(n, true, false)
		for down in [true, false]:
			var ev := InputEventMouseButton.new()
			ev.button_index = MOUSE_BUTTON_LEFT
			ev.pressed = down
			if b != null:
				b.gui_input.emit(ev)
		await _frames()
	ok("Tools are closed", mv.get_node_or_null("DmStrip") == null)
	await tap.call(mv._sq_px(Vector2(4.0, 4.5)))
	ok("a tap elsewhere: no card", card.call() == null)
	await tap.call(box.call("Darkness · Kell").get_center())
	ok("a tap on the Darkness's name: its card, in full words", card.call() != null and card.call().find_children("*", "Label", true, false).map(func(l): return l.text) == ["Eri's Flaming Sphere: its light meets Kell's Darkness, which ends light from spells of level 2 or lower.", "End the Flaming Sphere", "Leave it"], card.call())
	await press.call("ClashLeave")
	ok("Leave it: the card and the glow go, both spells stay", card.call() == null and glows.call() == [] and Lying.on(net, rec, toks).size() == 2 and rec.veils.size() == 1, glows.call())
	await tick.call(20000)
	ok("…and it isn't asked again while they meet", glows.call() == [])
	net.log_put({"id": fs, "by": 19.0, "bx": 1.0})
	rec["walls"] = [{"k": "wall", "a": [0.0, 12.0], "b": [20.0, 12.0]}]
	await tick.call(30000)
	rec["walls"] = []
	net.log_put({"id": fs, "by": 13.0, "bx": 10.0})
	await tick.call(40000)
	ok("they part and meet again: both glow again", glows.call().size() == 2, glows.call())
	var under: Rect2 = box.call("Flaming Sphere · Eri")
	await tap.call(under.position + Vector2(under.size.x * 0.5, -6))
	ok("a finger just beside the name does it too", card.call() != null)
	mv._close_pop()
	# A token there: the finger may mean it, unless it's on the name.
	ok("…not where a token stands beside it", ClashTags.at(mv, under.position + Vector2(under.size.x * 0.5, -6), mv._sq_px, false).is_empty() and not ClashTags.at(mv, under.get_center(), mv._sq_px, false).is_empty())
	# Only the DM's, and only on the table's map.
	net.dm = "d9"
	ok("a player's screen: nothing glows", glows.call() == [])
	net.make_dm(net.device_id())
	ok("(the DM's again)", glows.call().size() == 2)
	mv._which = "n.png"
	mv._peek = true
	mv.refresh()
	await _frames()
	ok("the DM looks at another map: nothing glows there", glows.call() == [], [glows.call(), mv.current().map])
	mv._which = "m.png"
	mv._peek = false
	mv.refresh()
	await _frames()
	# End it.
	await tap.call(box.call("Flaming Sphere · Eri").get_center())
	await press.call("ClashEnd")
	ok("End it: the Sphere is off the map, the Darkness stays", not Lying.on(net, rec, toks).any(func(z): return z.n == "Flaming Sphere") and rec.veils.size() == 1 and card.call() == null)
	await tick.call(50000)
	ok("…nothing glows", glows.call() == [], glows.call())
	# A Daylight, which ends the Darkness: at a spot, and on something somebody holds.
	var sun := _line(net, "Daylight", "2024", false, {"shape": "sphere", "feet": 60, "c": 10.0, "r": 14.0})
	await tick.call(60000)
	ok("a Daylight at a spot: both names", glows.call() == ["Darkness · Kell", "Daylight · Eri"], glows.call())
	net.log_put({"id": sun, "over": true})
	net.table_token("p1")["light"] = "daylight"
	await tick.call(70000)
	ok("…one somebody carries has no name of its own: the Darkness's glows", glows.call() == ["Darkness · Kell"], glows.call())
	await tap.call(box.call("Darkness · Kell").get_center())
	await press.call("ClashEnd")
	await tick.call(80000)
	ok("…End it: the Darkness is gone", rec.get("veils", []).is_empty() and glows.call() == [], rec.get("veils"))
	net.role = ""
	ok("off the table: nothing left to settle", net.clashing().is_empty())
	Light.lay(net)
	if ran != RUNS:
		print("FAIL %d checks ran, not %d: one crashed on the way" % [ran, RUNS])
		failed += 1
	print("clash_tags: %d failed" % failed)
	quit(1 if failed else 0)
