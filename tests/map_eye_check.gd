# A monster the DM hides by hand (ui/map_eye.gd; the user's picks A, B and D, 2026-12-25): Hide from players in the
# hold menu, the eye on the DM's map, an encounter that waits hidden, and what a player's device then shows: nothing
# on the map (flat, 3D, the phone held upright), a "?" in the turn order, no name in the lines, no light.
# CC_TABLE_CFG=OUT/t.cfg godot --headless --path . -s res://tests/map_eye_check.gd -- OUT_DIR
extends SceneTree

const MapView := preload("res://ui/map_view.gd")
const MapEye := preload("res://ui/map_eye.gd")
const MapMenu := preload("res://ui/map_menu.gd")
const EncPlace := preload("res://ui/enc_place.gd")
const MapPrep := preload("res://core/map_prep.gd")
const MapShade := preload("res://ui/fx/map_shade.gd")
const Walls := preload("res://core/walls.gd")
const Net := preload("res://core/table_net.gd")
const Themes := preload("res://ui/themes.gd")
const K := preload("res://ui/kit.gd")

const ALL_OF_THEM := 39
var ran := 0
var failed := 0

func ok(name: String, cond: bool, got = null) -> void:
	ran += 1
	print(("PASS " if cond else "FAIL ") + name + ("" if cond else "  got: " + str(got)))
	if not cond:
		failed += 1

func eq(name: String, got, want) -> void:
	ok(name, got == want, "%s, not %s" % [got, want])

func frames(n := 3) -> void:
	for k in n:
		await process_frame

func tap(c: Control) -> void:
	for down in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = down
		c.gui_input.emit(ev)

func words(n: Node) -> Array:
	return n.find_children("*", "Label", true, false).filter(func(l): return not l.is_queued_for_deletion()).map(func(l): return str(l.text)) if n != null else []

func row_of(n: Node, text: String) -> Control:
	for l in n.find_children("*", "Label", true, false):
		if str(l.text) == text and not l.is_queued_for_deletion():
			var c: Node = l
			while c != null and not (c is PanelContainer):
				c = c.get_parent()
			return c
	return null

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var out: String = OS.get_cmdline_user_args()[0]
	load("res://ui/map_view_3d.gd").CFG_PATH = out.path_join("view.cfg")
	create_timer(50.0).timeout.connect(func():
		print("FAIL timed out")
		quit(2))
	var img := Image.create(800, 480, false, Image.FORMAT_RGB8)
	img.fill(Color(0.5, 0.45, 0.4))
	img.save_png(out.path_join("table-eye.png"))
	var rec := {"map": out.path_join("table-eye.png"), "table": true, "grid": {"across": 20, "down": 12, "x": 0.0, "y": 0.0, "w": 0.05, "h": 1.0 / 12.0},
		"tokens": [{"id": "p1", "name": "Eri", "owner": "d1", "c": 3, "r": 3, "color": "#c86fd6"},
			{"id": "g1", "name": "Grik (Goblin)", "art": "goblin", "c": 6, "r": 3, "hp": 7, "hp_max": 7, "light": "torch"},
			{"id": "g2", "name": "Snag (Goblin)", "art": "goblin", "c": 9, "r": 6, "hp": 7, "hp_max": 7}],
		"roster": [{"key": "bandit", "ed": ""}]}
	var dm := {"kind": "dm", "identity": {"name": "DM"}, "maps": [rec]}
	var th: Dictionary = Themes.get_theme("obsidian")
	var mv = MapView.new().setup(dm, th)
	root.add_child(mv)
	mv.size = Vector2(1000, 640)
	await frames(4)
	var toks: Array = mv._tokens()
	var g1: Dictionary = toks[1]
	var at := func(i: int) -> Vector2: return mv._token_pos(i, mv._tokens()[i], {})

	# ---- the DM: the hold menu, the eye ----
	MapMenu.open(mv, at.call(1))
	await frames()
	var menu: Node = mv.find_child("MapMenu", true, false)
	ok("a goblin's hold menu: Hide from players, only you see it", words(menu).has("Hide from players") and words(menu).has("only you see it"), words(menu))
	tap(row_of(menu, "Hide from players"))
	await frames()
	ok("hidden: the token keeps it, a note says how to show it", g1.get("hide") == true and words(mv._note_node).any(func(w): return w.begins_with("Grik is hidden. Tap the eye")), [g1, words(mv._note_node)])
	eq("the DM still has it: dimmed, tapped and dragged as ever, its eye on it", [mv._unseen(1), mv._fog_hides(1), mv._token_at(at.call(1)), mv._eye_mids().map(func(m): return m[0])], [true, false, 1, [1]])
	MapMenu.open(mv, at.call(0))
	await frames()
	ok("no Hide on a player's token", mv.find_children("MapMenu", "", true, false).size() > 0 and not words(mv._pop_node).has("Hide from players"), words(mv._pop_node))
	mv._close_pop()
	MapMenu.open(mv, at.call(1))
	await frames()
	ok("the same row: Show to players; no Show all for one", words(mv._pop_node).has("Show to players") and not words(mv._pop_node).any(func(w): return w.begins_with("Show all")), words(mv._pop_node))
	mv._close_pop()
	await frames()
	# A tap on the token opens its card; one on the eye shows it.
	var eye := func(i: int) -> Vector2:
		for m in mv._eye_mids():
			if m[0] == i:
				return MapEye.spot(m[1], m[2]).at
		return Vector2(-1, -1)
	eq("the middle of the token isn't its eye", MapEye.under(at.call(1), mv._eye_mids()), -1)
	for z in [0.35, 1.0, 2.5]:
		var small := [[7, Vector2(200, 200), 20.0 * z]]
		ok("the eye and the token each have their own place to tap, at %s size" % z, MapEye.under(MapEye.spot(small[0][1], small[0][2]).at, small) == 7 and MapEye.under(Vector2(200, 200), small) == -1 and MapEye.under(Vector2(195, 205), small) == -1)
	var p: Vector2 = eye.call(1)
	mv._down(p)
	mv._up(p)
	await frames()
	ok("one tap on the eye: the players see it; Undo on the note", g1.get("hide") == false and mv._eye_mids().is_empty() and mv._sel == -1 and words(mv._note_node) == ["The players see Grik now.", "Undo"], [g1, words(mv._note_node)])
	tap(mv._note_node.find_child("NoteUndo", true, false))
	await frames()
	ok("Undo: hidden again", g1.get("hide") == true)
	var twins: Array = load("res://core/token_copy.gd").copies(toks, g1, 1, 20, 12, Net.new_id)
	ok("a copy of a hidden one is hidden too", twins.size() == 1 and twins[0].get("hide") == true, twins)

	# ---- an encounter that waits hidden ----
	EncPlace.edit(mv, "")
	await frames()
	var ed: Control = mv.find_child("EncEdit", true, false)
	ok("a new encounter: Seen at once, or Hidden at first", ed != null and words(ed).has("Seen at once") and words(ed).has("Hidden at first") and words(ed).has("The players see them as soon as you bring them in."), words(ed))
	tap(row_of(ed, "Hidden at first"))
	await frames(5)
	var win: ScrollContainer = ed.get_parent()
	ok("…and Save is in sight, nothing to scroll", ed.get_combined_minimum_size().y <= win.size.y + 1.0, [ed.get_combined_minimum_size().y, win.size.y])
	ok("…picked: it says what happens", words(ed).any(func(w): return w.begins_with("They wait unseen.")), words(ed))
	for k in 3:
		tap(ed.find_child("Who_bandit_*", true, false).find_child("More", true, false))
	tap(ed.find_child("BtnSave", true, false))
	await frames()
	var en: Dictionary = MapPrep.encounters(rec)[0]
	ok("kept with the encounter", en.hide == true and MapPrep.count(en) == 3, en)
	en["box"] = [12, 2, 5, 5]
	MapPrep.put_encounter(rec, en)
	mv.area_place._finish()
	await frames()
	var rng := RandomNumberGenerator.new()
	rng.seed = 4
	var put: Array = EncPlace.start(mv, str(en.id)).bring(rng)
	await frames()
	ok("Bring them in: three, all hidden, and the note says so", put.size() == 3 and put.all(func(x): return x.get("hide") == true) and words(mv._note_node)[0].contains("3 brought in, hidden."), words(mv._note_node))
	var i0: int = mv._tokens().find(put[0])
	MapMenu.open(mv, at.call(i0))
	await frames()
	ok("one's hold menu: Show to players, and Show all 3 (not the goblin hidden by hand)", words(mv._pop_node).has("Show to players") and words(mv._pop_node).has("Show all 3"), words(mv._pop_node))
	mv._close_pop()
	await frames()
	MapEye.show(mv, put[0])
	await frames()
	ok("one shown: the note offers the other two", words(mv._note_node) == ["The players see %s now. 2 more are hidden." % MapEye._name(put[0]), "Show all"], words(mv._note_node))
	tap(mv._note_node.find_child("NoteUndo", true, false))
	await frames()
	ok("Show all: every one of them, the goblin still hidden", put.all(func(x): return x.get("hide") == false) and g1.get("hide") == true, put)
	en = MapPrep.encounter(rec, str(en.id))
	en["hide"] = false
	MapPrep.put_encounter(rec, en)
	put = EncPlace.start(mv, str(en.id)).bring(rng)
	ok("an encounter seen at once: none hidden", put.size() == 3 and not put.any(func(x): return x.get("hide", false)), put)

	# ---- 3D, the DM ----
	mv.set_view_mode("orbit")
	await frames(5)
	var v3 = mv._view3d
	var m3: Array = v3._eye_mids(v3._sq_px_3d())
	ok("3D: its eye there too, on the screen", m3.size() == 1 and m3[0][0] == 1 and Rect2(Vector2.ZERO, v3.size).has_point(m3[0][1]), m3)
	for down in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = down
		ev.position = MapEye.spot(m3[0][1], m3[0][2]).at
		ev.global_position = ev.position
		v3._on_gui_input(ev)
	await frames()
	ok("3D: a tap on it shows the goblin", g1.get("hide") == false, g1)
	MapEye.put(mv, [g1], true)
	mv.set_view_mode("2d")
	await frames()

	# ---- a player's device ----
	mv.queue_free()
	var net = Net.get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	var prec: Dictionary = rec.duplicate(true)
	prec.tokens = prec.tokens.slice(0, 3)
	prec.tokens[0].erase("owner")
	prec.tokens[0]["me"] = true
	prec.tokens[1]["c"] = 4  # right beside Eri
	var pc := {"id": "eri", "identity": {"name": "Eri"}, "maps": [prec]}
	net.role = "guest"
	net._dm = "dmdev"
	net.ch = pc
	net.map_in = true
	net.shared_file = load("res://core/map_photo.gd").map_file(prec)
	net.fight = {"on": true, "id": "f1", "round": 1, "cur": "g1", "list": [{"id": "g1", "name": "Grik (Goblin)", "art": "goblin", "init": 15, "conds": []}, {"id": "p1", "name": "Eri", "dev": net.device_id(), "init": 9, "conds": []},
		{"id": "g2", "name": "Snag (Goblin)", "art": "goblin", "init": 4, "conds": []}]}
	var mp = MapView.new().setup(pc, th)
	root.add_child(mp)
	mp.size = Vector2(1000, 640)
	await frames(4)
	eq("a player, a bright map with no fog: not drawn, can't be tapped, no eye; the other goblin is there", [mp._fog_hides(1), mp._token_at(mp._token_pos(1, mp._tokens()[1], {})) == 1, mp._eye_mids(), mp._fog_hides(2), mp._fog_hides(0)], [true, false, [], false, false])
	var tu = load("res://ui/turn_ui.gd").new()
	root.add_child(tu)
	tu.set_character(pc, "obsidian")
	tu.net = net
	tu._map = mp
	eq("the turn order: a ? without its picture", tu._seen_list(net.fight).map(func(e): return [e.name, e.get("art", "")]), [["?", ""], ["Eri", ""], ["Snag (Goblin)", "goblin"]])
	tu._map = null
	eq("…on the sheet too, with no map on the screen", tu._seen_list(net.fight).map(func(e): return e.name), ["?", "Eri", "Snag (Goblin)"])
	ok("the turn lock doesn't name it", net.act_block("attack") == "Not your turn: a hidden creature is up.", net.act_block("attack"))
	eq("the turn lines: a hidden creature; the others by name", [net.turn_name(net.fight.list[0], true), net.turn_name(net.fight.list[2])], ["A hidden creature", "Snag (Goblin)"])
	var TP = load("res://ui/target_pick.gd")
	eq("beside you, but no hint says so", [TP.threat_near(self, "g2"), TP.beside_count(self)], [{}, 0])
	prec["light"] = "dark"
	eq("its torch gives no light on a player's map; on the DM's it does", [MapShade.light_list(prec, prec.tokens, 5.0).size(), MapShade.light_list(prec, prec.tokens, 5.0, true).size()], [0, 1])
	prec["light"] = "day"
	mp.set_view_mode("orbit")
	await frames(5)
	ok("3D: not there", not mp._view3d._token_nodes.has("1|g1") and mp._view3d._token_nodes.has("2|g2"), mp._view3d._token_nodes.keys())
	var still = load("res://ui/map_still.gd").make(net, {}, th)
	eq("the phone held upright: not there", still.toks.map(func(x): return x.id) if still != null else null, ["p1", "g2"])
	if still != null:
		still.free()
	prec.tokens[1]["hide"] = false
	mp.set_view_mode("2d")
	await frames()
	eq("the DM shows it: on the map, by name in the order, and the hint is back", [mp._fog_hides(1), tu._seen_list(net.fight)[0].name, net.act_block("attack"), TP.beside_count(self)], [false, "Grik (Goblin)", "Not your turn: Grik (Goblin) is up.", 1])
	prec.tokens[0]["hide"] = true
	eq("a player's own token never hides", [mp._fog_hides(0), MapShade.veiled({"owner": "d2", "hide": true})], [false, false])
	prec.tokens[0].erase("hide")
	tu.queue_free()
	mp.queue_free()
	await frames()

	# ---- the DM at someone else's table: the host gets it ----
	var hch := {"id": "bo", "identity": {"name": "Bo"}, "maps": [prec]}
	net.role = "host"
	net.ch = hch
	net._dm_tokens([{"id": "g1", "c": 4, "r": 3, "hide": true}], [])
	ok("a guest DM hides it: the host's map has it", prec.tokens[1].get("hide") == true, prec.tokens[1])
	eq("…and passes it on to the others", net._tokens_for_guests(prec)[1].get("hide"), true)
	net._dm_tokens([{"id": "g1", "c": 4, "r": 3}], [])
	ok("a move alone keeps it hidden", prec.tokens[1].get("hide") == true)
	net._dm_tokens([{"id": "g1", "c": 4, "r": 3, "hide": false}], [])
	ok("shown again", not prec.tokens[1].has("hide"), prec.tokens[1])
	net._dm_tokens([{"id": "p1", "c": 3, "r": 3, "hide": true}], [])
	ok("never a player's token", not MapShade.veiled(prec.tokens[0]))
	net.role = ""
	net.fight = {}
	if ran != ALL_OF_THEM:
		failed += 1
		print("FAIL %d checks ran, not %d: one crashed on the way (or ALL_OF_THEM is old)" % [ran, ALL_OF_THEM])
	print("map_eye: %d failed" % failed)
	quit(1 if failed else 0)
