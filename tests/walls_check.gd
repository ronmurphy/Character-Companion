# Walls and doors on the DM's map (core/walls.gd, ui/walls_panel.gd, ui/map_view.gd): the panel's
# taps draw a wall corner by corner, a door in a wall's middle, Undo, Erase; the DM's tap on a
# door's knob opens it; walls from the host land on a guest's map; a player's walk through a wall
# goes back. With OUT and a window (godot-offscreen.sh), it also saves walls.png.
#   godot --headless --path app -s res://tests/walls_check.gd -- DIR [OUT]
extends SceneTree

const K := preload("res://ui/kit.gd")
const Walls := preload("res://core/walls.gd")

var fails := 0

func eq(what: String, got, want) -> void:
	if got == want:
		print("PASS ", what)
	else:
		fails += 1
		print("FAIL ", what, ": got ", got, ", want ", want)

func frames(n := 3) -> void:
	for k in n:
		await process_frame

func _initialize() -> void:
	_run.call_deferred()

func _tap(mv, sq: Vector2) -> void:
	var p: Vector2 = mv._sq_px(sq)
	mv._down(p)
	mv._up(p)

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var dir: String = args[0] if args.size() > 0 else "/tmp"
	var out: String = args[1] if args.size() > 1 else ""
	OS.low_processor_usage_mode = false
	K.S = 1.0
	var map := OS.get_environment("MAP")
	if map == "":
		var img := Image.create(800, 500, false, Image.FORMAT_RGB8)
		img.fill(Color(0.42, 0.36, 0.3))
		map = dir.path_join("walls-map.png")
		img.save_png(map)
	var ch := {"kind": "dm", "identity": {"name": "Morrow"}, "maps": [{"map": map, "grid": {"x": 0.0, "y": 0.0, "w": 1.0 / 16, "h": 0.1, "across": 16, "down": 10, "feet": 5},
		"tokens": [{"id": "g1", "name": "Goblin", "art": "goblin", "c": 4, "r": 3, "hp": 7}, {"id": "p1", "name": "Gwark", "owner": "x", "color": "#4fb36b", "c": 9, "r": 3}]}]}
	var t: Dictionary = load("res://ui/themes.gd").get_theme("obsidian")
	var vp := SubViewport.new()
	vp.size = Vector2i(1200, 750)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var mv = load("res://ui/map_view.gd").new().setup(ch, t)
	vp.add_child(mv)
	mv.size = Vector2(vp.size)
	await frames(4)
	var chip: Array = mv.find_children("WallsChip", "", true, false)
	eq("the DM's bar has Walls", chip.size(), 1)
	load("res://ui/walls_panel.gd").toggle(mv)
	await frames(2)
	eq("the panel opens", mv.walls_edit != null and mv.get_node_or_null("WallsPanel") != null, true)
	# A room's west and south walls: three corners, then the last one again to end.
	for sq in [Vector2(2, 1), Vector2(2.1, 6.2), Vector2(7, 6), Vector2(7, 6)]:
		_tap(mv, sq)
	var walls: Array = Walls.of(mv.current())
	eq("two walls, snapped to the corners, the run ended", [walls.size(), walls[0].a, walls[0].b, walls[1].b, mv.walls_edit.run_from == mv.walls_edit.NONE], [2, [2, 1], [2, 6], [7, 6], true])
	mv.walls_edit.pick("door")
	_tap(mv, Vector2(2, 3.5))
	eq("Door: a wall tapped in its middle becomes one", str(walls[0].k), "door")
	mv.walls_edit.undo()
	eq("Undo: a wall again", str(Walls.of(mv.current())[0].k), "wall")
	mv.walls_edit.pick("erase")
	_tap(mv, Vector2(5, 6))
	eq("Erase: the south wall goes", Walls.of(mv.current()).size(), 1)
	mv.walls_edit.pick("door")
	for sq in [Vector2(7, 6), Vector2(8, 6)]:
		_tap(mv, sq)
	eq("Door: two corners make a new one", [Walls.of(mv.current()).size(), str(Walls.of(mv.current())[1].k)], [2, "door"])
	mv.walls_edit.pick("wall")
	for sq in [Vector2(8, 6), Vector2(11, 6), Vector2(11, 1)]:
		_tap(mv, sq)
	await frames(2)
	if out != "":
		mv.walls_edit.hover = mv._sq_px(Vector2(11.2, 4))
		mv._canvas.queue_redraw()
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		vp.get_texture().get_image().save_png(out.path_join("walls-edit.png"))
	mv.walls_edit.end_run()
	load("res://ui/walls_panel.gd").toggle(mv)
	await frames(2)
	eq("the panel shuts", [mv.walls_edit == null, mv.get_node_or_null("WallsPanel") == null], [true, true])
	# The DM taps the door's knob: it opens; again: it shuts.
	var door: Dictionary = Walls.of(mv.current())[1]
	var knob: Vector2 = (mv._sq_px(Vector2(7, 6)) + mv._sq_px(Vector2(8, 6))) / 2.0
	mv._down(knob)
	mv._up(knob)
	var opened: bool = door.open
	if out != "":
		mv._canvas.queue_redraw()
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		vp.get_texture().get_image().save_png(out.path_join("walls-door-open.png"))
	mv._down(knob)
	mv._up(knob)
	eq("the knob opens the door, then shuts it", [opened, door.open], [true, false])
	# Walls from the host land on a guest's copy of the map (core/table_net.gd "walls").
	var net = load("res://core/table_net.gd").get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	var gch := {"maps": [{"map": dir.path_join("table-x.png"), "grid": {"across": 16, "down": 10}, "tokens": []}]}
	net.ch = gch
	net._guest_message({"t": "walls", "file": "table-x.png", "walls": [{"a": [1, 1], "b": [1, 4], "k": "door"}, {"a": [3, 3], "b": [3, 3]}, "junk"]})
	eq("a guest keeps the host's walls, only the well-formed", [Walls.of(gch.maps[0]).size(), str(Walls.of(gch.maps[0])[0].k), Walls.of(gch.maps[0])[0].open], [1, "door", false])
	# A player's walk into the closed room goes back (the DM's own drags don't).
	ch["kind"] = ""
	var me := {"id": "me", "name": "Gwark", "me": true, "c": 0, "r": 3}
	mv.current().tokens.append(me)
	mv.current()["walls"] = [Walls.make(Vector2i(2, 0), Vector2i(2, 10))]
	mv._drop(me, Vector2i(4, 3))
	eq("a player's walk through a wall: back where it was", [me.c, me.r], [0, 3])
	mv.current()["walls"] = [Walls.make(Vector2i(2, 0), Vector2i(2, 5))]
	mv._drop(me, Vector2i(4, 3))
	eq("with a way round: it goes", [me.c, me.r], [4, 3])
	print("%d failed" % fails)
	quit(1 if fails else 0)
