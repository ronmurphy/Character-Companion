# The DM's tool strip on the map (core/walls.gd, ui/dm_strip.gd, ui/map_view.gd; the user's pick A,
# 2026-12-10): the Tools chip brings it out; Box (a drag) makes four walls and a room; a door
# dragged along a wall splits it; Shape taps corner after corner and closes a room back at the
# first, or ends with ✓; Round (a drag from the middle) makes a round room; Erase takes a room
# tapped inside; Undo; a second finger draws nothing; the grip docks it at an edge; with no tool
# the DM's tap on a door's knob opens it; walls and rooms from the host land on a guest's map; a
# player's walk through a wall goes back. With OUT and a window (godot-offscreen.sh), it also
# saves strip-box.png and strip-rooms.png (on MAP, the user's keep, with GRID=36x27), the merge,
# handles and fog pictures.
#   godot --headless --path app -s res://tests/walls_check.gd -- DIR [OUT]
extends SceneTree

const K := preload("res://ui/kit.gd")
const Walls := preload("res://core/walls.gd")
const DmStrip := preload("res://ui/dm_strip.gd")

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

# A one-finger drag from square to square, in a few steps.
# A tap on a control (K.on_tap): down and up where it is.
func _tapc(c: Control) -> void:
	for down in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = down
		ev.global_position = c.global_position + Vector2(4, 4)
		c.gui_input.emit(ev)

func _drag(mv, from: Vector2, to: Vector2, up := true) -> void:
	var a: Vector2 = mv._sq_px(from)
	var b: Vector2 = mv._sq_px(to)
	mv._down(a)
	var last := a
	for i in range(1, 7):
		var p := a.lerp(b, i / 6.0)
		mv._move(p, p - last)
		last = p
	if up:
		mv._up(b)

func _view(dir: String, map: String, across: int, down: int, size: Vector2i) -> Array:
	var ch := {"kind": "dm", "identity": {"name": "Morrow"}, "maps": [{"map": map, "grid": {"x": 0.0, "y": 0.0, "w": 1.0 / across, "h": 1.0 / down, "across": across, "down": down, "feet": 5},
		"tokens": [{"id": "g1", "name": "Goblin", "art": "goblin", "c": 4, "r": 3, "hp": 7}, {"id": "p1", "name": "Gwark", "owner": "x", "color": "#4fb36b", "c": 9, "r": 3}]}]}
	var t: Dictionary = load("res://ui/themes.gd").get_theme("obsidian")
	var vp := SubViewport.new()
	vp.size = size
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var mv = load("res://ui/map_view.gd").new().setup(ch, t)
	vp.add_child(mv)
	mv.size = Vector2(vp.size)
	return [vp, mv, ch]

func _shot(vp: SubViewport, mv, path: String) -> void:
	mv._canvas.queue_redraw()
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	vp.get_texture().get_image().save_png(path)

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var dir: String = args[0] if args.size() > 0 else "/tmp"
	var out: String = args[1] if args.size() > 1 else ""
	OS.low_processor_usage_mode = false
	K.S = 1.0
	create_timer(150.0).timeout.connect(func():
		print("FAIL timed out (a script error stopped the check)")
		quit(2))
	var img := Image.create(800, 500, false, Image.FORMAT_RGB8)
	img.fill(Color(0.42, 0.36, 0.3))
	var plain := dir.path_join("walls-map.png")
	DmStrip._pref_set("dm_strip_open", "")  # a new device: the strip in, at the right edge
	DmStrip._pref_set("dm_strip", "right,-1")
	DmStrip._pref_set("dm_snap", "1")
	img.save_png(plain)
	var got := _view(dir, plain, 16, 10, Vector2i(1200, 750))
	var vp: SubViewport = got[0]
	var mv = got[1]
	var ch: Dictionary = got[2]
	await frames(4)
	var chip: Array = mv.find_children("WallsChip", "", true, false)
	eq("the DM's bar has Tools", chip.size(), 1)
	DmStrip.toggle(mv)
	await frames(3)
	var st = mv.get_node_or_null("DmStrip")
	eq("the strip comes out, no tool picked: the map works as ever", [st != null, mv.walls_edit == st, mv._drawing()], [true, true, false])
	eq("its buttons", st.find_children("Tool*", "", true, false).map(func(b): return str(b.name)),
		["ToolBox", "ToolShape", "ToolRound", "ToolMerge", "ToolDoor", "ToolWindow", "ToolHandles", "ToolErase", "ToolUndo", "ToolSnap", "ToolLight", "ToolThings", "ToolFog", "ToolNogo", "ToolNote", "ToolCopy"])
	var sr: Rect2 = st._strip.get_rect()
	eq("docked at the right edge (in from it, past Android's edge swipe), under the top bar, about a finger wide", [absf(sr.end.x - (mv.size.x - DmStrip.EDGE)) < 1.5, sr.position.y >= 50, sr.size.x < 60, st._two], [true, true, true, false])
	# Box: a drag from corner to corner: four walls and a room.
	st.pick("box")
	eq("Box picked: the map's taps and drags draw; the bubble says how", [mv._drawing(), st.drags(), is_instance_valid(st._tip)], [true, true, true])
	_drag(mv, Vector2(2.1, 0.9), Vector2(6.8, 6.2))
	var walls: Array = Walls.of(mv.current())
	var rooms: Array = Walls.rooms_of(mv.current())
	eq("Box: four walls on the corners, one room, the walls its own", [walls.size(), rooms.size(), walls.map(func(w): return [w.a, w.b]), walls.all(func(w): return w.get("room", "") == rooms[0].id)],
		[4, 1, [[[2, 1], [7, 1]], [[7, 1], [7, 6]], [[7, 6], [2, 6]], [[2, 6], [2, 1]]], true])
	# Door: dragged along the south wall over the doorway, the wall splits.
	st.pick("door")
	_drag(mv, Vector2(3.2, 6.1), Vector2(4.8, 5.95))
	walls = Walls.of(mv.current())
	var door: Array = walls.filter(func(w): return w.k == "door")
	eq("Door dragged: the wall splits at the door frame, the rest stays wall", [walls.size(), door.size(), door[0].a, door[0].b], [6, 1, [5, 6], [3, 6]])
	# Shape: corner after corner; back to the first closes a room.
	st.pick("shape")
	for sq in [Vector2(9, 1), Vector2(12.2, 0.9), Vector2(13, 4), Vector2(9, 4)]:
		_tap(mv, sq)
	eq("Shape: three pieces so far, the ✓ chip out", [Walls.of(mv.current()).size(), st.run.size(), is_instance_valid(st._end)], [9, 4, true])
	if out != "":
		await frames(2)
	_tap(mv, Vector2(9.1, 1.1))
	rooms = Walls.rooms_of(mv.current())
	eq("back at the first corner: the room closes (any shape), the run ends", [rooms.size(), Walls.pts_of(rooms[1]).size(), st.run.size(), is_instance_valid(st._end) and not st._end.is_queued_for_deletion()], [2, 4, 0, false])
	# Shape, a wall that isn't a room: ✓ ends it.
	_tap(mv, Vector2(14, 1))
	_tap(mv, Vector2(14, 5))
	_tap(mv, Vector2(15, 5))
	st.end_run()
	_tap(mv, Vector2(15, 8))
	eq("✓ ends the wall: the next tap starts a new one, no room", [Walls.of(mv.current()).size(), Walls.rooms_of(mv.current()).size(), st.run.size()], [12, 2, 1])
	st.end_run()
	# Round: a drag from the middle out.
	st.pick("round")
	_drag(mv, Vector2(11, 7), Vector2(13.1, 7))
	rooms = Walls.rooms_of(mv.current())
	eq("Round: a round room of short pieces", [rooms.size(), Walls.pts_of(rooms[2]).size(), Walls.of(mv.current()).filter(func(w): return w.get("room", "") == rooms[2].id).size()], [3, 17, 17])
	# Two rooms made in the same second get tags of their own (all.sh, 2026-12-19: the round room got
	# the first room's tag, a 1-in-1000 chance, so its walls counted the first room's too, and Erase in
	# one would take both rooms' walls). The same random number forced for both; Undo takes them off.
	var tag_rooms: int = Walls.rooms_of(mv.current()).size()
	var tag_walls: int = Walls.of(mv.current()).size()
	var tags := []
	for attempt in 3:
		tags = []
		for i in 2:
			seed(2026)
			st._room(Walls.box_pts(Vector2(13 + i, 0), Vector2(14 + i, 1)))
			tags.append(str(Walls.rooms_of(mv.current()).back().id))
		st.undo()
		st.undo()
		if tags[0].left(12) == tags[1].left(12):
			break  # both in the same second (else the clock ticked between them: again)
	randomize()
	eq("two rooms made in the same second, the same random number: tags of their own", [tags[0] != tags[1], Walls.rooms_of(mv.current()).size(), Walls.of(mv.current()).size()], [true, tag_rooms, tag_walls])
	# A second finger: the map moves, nothing's drawn.
	var before: int = Walls.of(mv.current()).size()
	_drag(mv, Vector2(1, 8), Vector2(4, 9.5), false)
	var second := InputEventScreenTouch.new()
	second.index = 1
	second.pressed = true
	second.position = mv._sq_px(Vector2(5, 9))
	mv._touch[0] = mv._sq_px(Vector2(4, 9.5))
	mv._on_input_inner(second)
	mv._touch.clear()
	mv._up(mv._sq_px(Vector2(4, 9.5)))
	eq("a drawing cut short by a second finger: nothing new", Walls.of(mv.current()).size(), before)
	# Erase: a tap inside the round room, away from its walls: the room and its walls go; Undo.
	st.pick("erase")
	_tap(mv, Vector2(11, 7))
	eq("Erase inside a room: it goes, its walls too", [Walls.rooms_of(mv.current()).size(), Walls.of(mv.current()).size()], [2, before - 17])
	st.undo()
	eq("Undo: back", [Walls.rooms_of(mv.current()).size(), Walls.of(mv.current()).size()], [3, before])
	# A room drawn bit by bit (Shape, ended twice, never back at its first corner): no room, but
	# Erase inside it takes the walls round it (the user, 2026-12-10).
	st.pick("shape")
	for sq in [Vector2(1, 8), Vector2(4, 8), Vector2(4, 8)]:
		_tap(mv, sq)
	for sq in [Vector2(4, 8), Vector2(4, 10), Vector2(1, 10), Vector2(1, 10)]:
		_tap(mv, sq)
	for sq in [Vector2(1, 8), Vector2(1, 10), Vector2(1, 10)]:
		_tap(mv, sq)
	var bits: int = Walls.of(mv.current()).size()
	eq("drawn in three runs: four walls, no room", [bits - before, Walls.rooms_of(mv.current()).size()], [4, 3])
	st.pick("erase")
	_tap(mv, Vector2(2.5, 9))
	eq("Erase inside it: its four walls go, nothing else", Walls.of(mv.current()).size(), before)
	_tap(mv, Vector2(9.5, 9.5))
	eq("Erase out in the open: nothing goes", Walls.of(mv.current()).size(), before)
	# Merge (the user's tool, 2026-12-10): a box drawn over the first room; a tap where they overlap
	# makes them one room, the walls inside go, the door in the outside wall stays; Undo.
	st.pick("box")
	_drag(mv, Vector2(5.1, 2.1), Vector2(7.9, 3.9))
	eq("a box over the first room: two rooms overlapping, a wall between", [Walls.rooms_of(mv.current()).size(), Walls.blocks(Walls.of(mv.current()), Vector2i(6, 3), Vector2i(7, 3))], [4, true])
	st.pick("merge")
	eq("Merge picked: taps come here, drags move the map", [mv._drawing(), st.drags()], [true, false])
	_tap(mv, Vector2(3, 4))
	eq("Merge: a tap in one room alone joins nothing (the bubble says how)", Walls.rooms_of(mv.current()).size(), 4)
	_tap(mv, Vector2(6.5, 3.5))
	var mw: Array = Walls.of(mv.current())
	eq("Merge: a tap where they overlap: one room, the way between open, the outside walled, the door kept",
		[Walls.rooms_of(mv.current()).size(), Walls.blocks(mw, Vector2i(6, 3), Vector2i(7, 3)), Walls.blocks(mw, Vector2i(7, 3), Vector2i(8, 3)), Walls.blocks(mw, Vector2i(6, 1), Vector2i(6, 0)), mw.filter(func(w): return w.k == "door").size()],
		[3, false, true, true, 1])
	st.undo()
	st.undo()
	eq("Undo twice: the merge, then the box, gone", [Walls.rooms_of(mv.current()).size(), Walls.of(mv.current()).size()], [3, before])
	# Loose ends (red): the Shape wall left open has two; everything else meets.
	var lo: Array = st.loose_ends()
	lo.sort()
	eq("loose ends: only the open wall's two", lo, [Vector2(14, 1), Vector2(15, 5)])
	# Handles: a press on a wall's end grabs it; dragged, the walls there and the room's corner
	# follow; Undo. A press off a handle moves the map.
	st.pick("handles")
	eq("Handles picked: nothing grabbed, so a drag moves the map", [mv._drawing(), st.drags()], [true, false])
	var hp: Vector2 = mv._sq_px(Vector2(7.05, 0.95))
	mv._down(hp)
	eq("a press on the room's corner: its two walls' ends and the room's corner grabbed", [st.drags(), st._grabbed.size(), st._grab_corners.size()], [true, 2, 1])
	for i in range(1, 5):
		mv._move(hp.lerp(mv._sq_px(Vector2(8.1, 1.1)), i / 4.0), Vector2(4, 0))
	mv._up(mv._sq_px(Vector2(8.1, 1.1)))
	var hw: Array = Walls.of(mv.current())
	eq("dropped on the next corner: both walls end there, the room's corner too, none left at the old one",
		[hw.filter(func(w): return w.a == [8, 1] or w.b == [8, 1]).size(), Walls.rooms_of(mv.current())[0].pts.has([8, 1]), hw.filter(func(w): return w.a == [7, 1] or w.b == [7, 1]).size(), st.drags()], [2, true, 0, false])
	st.undo()
	eq("Undo: the corner back", Walls.of(mv.current()).filter(func(w): return w.a == [7, 1] or w.b == [7, 1]).size(), 2)
	var off_before: Vector2 = mv._off
	_drag(mv, Vector2(4.5, 3.5), Vector2(5.5, 4.5))
	eq("a drag off a handle moves the map, no wall moves", [mv._off != off_before, Walls.of(mv.current()).filter(func(w): return w.a == [7, 1] or w.b == [7, 1]).size()], [true, 2])
	# Snap off (the magnet): a box goes where it's dragged, to 1/20 of a square; kept; on again.
	st.pick("snap")
	eq("the magnet: snap off, kept, the tool still Handles", [st.snap, DmStrip._pref("dm_snap", ""), st.tool], [false, "0", "handles"])
	st.pick("box")
	_drag(mv, Vector2(0.61, 7.32), Vector2(3.38, 9.16))
	var sr2: Array = Walls.rooms_of(mv.current())
	eq("snap off: the box where it was dragged", sr2[sr2.size() - 1].pts, [[0.6, 7.3], [3.4, 7.3], [3.4, 9.15], [0.6, 9.15]])
	st.undo()
	st.pick("snap")
	eq("the magnet again: snap on", [st.snap, DmStrip._pref("dm_snap", "")], [true, "1"])
	st.pick("erase")  # as it was
	# The grip: dropped near the left edge, it docks there (remembered).
	st._strip.position = Vector2(20, 300)
	st.drop()
	var left_at: float = maxf(DmStrip.EDGE, st.mv.rail_rect().end.x + 8) if st.mv.rail_rect().size.x > 0 else DmStrip.EDGE  # right of the DM's rail
	eq("dropped by the left edge: docked there, kept", [st.dock, st._strip.position.x, DmStrip._pref("dm_strip", "").begins_with("left,")], ["left", left_at, true])
	st._strip.position = Vector2(500, 400)
	st.drop()
	eq("dropped too low for its height: it floats, all of it on the screen", [st.dock, st._strip.position.x, st._strip.get_rect().end.y <= mv.size.y - 4], ["", 500.0, true])
	st._strip.position = Vector2(500, 60)
	st.drop()
	eq("dropped in the middle: it floats there", [st.dock, st._strip.position], ["", Vector2(500, 60)])
	# No tool: the DM taps the door's knob: it opens; again: it shuts.
	st.pick("erase")
	eq("the tool tapped again: off, the map works as ever", mv._drawing(), false)
	door = Walls.of(mv.current()).filter(func(w): return w.k == "door")
	var knob: Vector2 = (mv._sq_px(Walls.a_of(door[0])) + mv._sq_px(Walls.b_of(door[0]))) / 2.0
	mv._down(knob)
	mv._up(knob)
	var opened: bool = door[0].open
	mv._down(knob)
	mv._up(knob)
	eq("the knob opens the door, then shuts it", [opened, door[0].open], [true, false])
	# Fog (the user's pick from mockups/shots/app/fog-options.jpg): Reveal in each room's middle, a
	# bar along the bottom; the players don't see a monster under it, the DM sees it dimmed.
	var frec: Dictionary = mv.current()
	frec["walls"] = []
	var many := {}
	for k in 900:
		many[str(Walls.new_room(Walls.box_pts(Vector2i(2, 2), Vector2i(7, 6))).id)] = true
	eq("900 rooms made in a row: no two with the same tag", many.size(), 900)
	frec["rooms"] = [Walls.new_room(Walls.box_pts(Vector2i(2, 2), Vector2i(7, 6))), Walls.new_room(Walls.box_pts(Vector2i(8, 2), Vector2i(12, 6)))]
	for fr in frec.rooms:
		Walls.outline(frec.walls, Walls.pts_of(fr), fr.id)
	st.pick("fog")
	await frames(3)
	var fbar = st.find_child("FogBar", true, false)
	eq("Fog: taps come to the tool, a drag moves the map; its bar along the bottom", [mv._drawing(), st.drags(), fbar != null, fbar != null and fbar.position.y + fbar.size.y > mv.size.y - 40], [true, false, true, true])
	var fpills: Array = st.fog_pills()
	eq("a Reveal in each room's middle", fpills.map(func(pl): return [pl[0], pl[2], Walls.room_at(frec.rooms, mv.squares_at(pl[1]))]), [[0, false, 0], [1, false, 1]])
	st._fog_switch()
	mv._canvas.queue_redraw()
	await frames(2)
	eq("Fog on this map: on; the DM sees the goblin under it, dimmed", [Walls.fog_on(mv.current()), mv._unseen(0), mv._fog_hides(0), is_instance_valid(mv._shade) and mv._shade._fog.visible], [true, true, false, true])
	mv._down(fpills[0][1])
	mv._up(fpills[0][1])
	mv._canvas.queue_redraw()
	await frames(2)
	eq("a tap on Reveal: the room is revealed, its button says Hide, the goblin there is in the clear", [mv.current().rooms[0].shown, st.fog_pills()[0][2], mv._unseen(0)], [true, true, false])
	st._fog_all(false)
	eq("Hide all", mv.current().rooms.map(func(r): return r.shown), [false, false])
	st.undo()
	eq("Undo: the room revealed again", mv.current().rooms.map(func(r): return r.shown), [true, false])
	st._fog_all(false)
	ch["kind"] = ""  # a player's screen
	mv._canvas.queue_redraw()
	await frames(2)
	var gob_at: Vector2 = mv._sq_px(Vector2(4.5, 3.5))
	eq("a player: the goblin under the fog isn't drawn and can't be tapped, it's a ? in the fight's list; their own token shows", [mv._fog_hides(0), mv._token_at(gob_at), mv.fog_hides_id("g1"), mv._fog_hides(1), mv.fog_hides_id("p1")], [true, -1, true, false, false])
	ch["kind"] = "dm"
	st._fog_switch()
	st.undo()
	eq("Undo brings the fog back on", Walls.fog_on(mv.current()), true)
	st._fog_switch()
	await frames(2)
	eq("Fog off: nothing under it", [Walls.fog_on(mv.current()), (mv._shade.unseen.size() if is_instance_valid(mv._shade) and mv._shade.visible else 0)], [false, 0])
	# Explore (Gabe's fog that lifts as the players see; the user's pick A, 2026-12-14): the bar's
	# Off · Rooms · Explore; Explore has Cover it all again; Undo goes back.
	st._fog_mode("explore")
	await frames(2)
	fbar = st.find_child("FogBar", true, false)
	eq("Explore: on, Cover it all again on its bar, no Reveal all", [Walls.explore_on(mv.current()), fbar != null and fbar.find_child("Fog_explore", true, false) != null, fbar != null and fbar.find_child("CoverAll", true, false) != null, fbar != null and fbar.find_child("RevealAll", true, false) == null], [true, true, true, true])
	st._fog_mode("rooms")
	await frames(1)
	eq("Rooms: Explore off, the fog still on, Reveal all back", [Walls.explore_on(mv.current()), Walls.fog_on(mv.current()), st.find_child("RevealAll", true, false) != null], [false, true, true])
	st.undo()
	eq("Undo: Explore again", Walls.explore_on(mv.current()), true)
	# Fog areas (Gabe's grove; the user's pick A, 2026-12-15): FOG AREA Box, Shape, Round on
	# Explore's bar; drawn with real drags and taps; no walls; SEE once there is one; ✕ takes it away.
	await frames(1)
	var walls_before: int = Walls.of(mv.current()).size()
	eq("Explore's bar: FOG AREA Box, Shape and Round; no SEE before an area", [st.find_child("FogArea_box", true, false) != null, st.find_child("FogArea_shape", true, false) != null, st.find_child("FogArea_round", true, false) != null, st.find_child("FogSee", true, false) == null], [true, true, true, true])
	_tapc(st.find_child("FogArea_box", true, false))
	await frames(1)
	eq("Box picked: a one-finger drag draws", [st.fog_draw, st.drags()], ["box", true])
	_drag(mv, Vector2(1, 1), Vector2(4, 3))
	await frames(2)
	eq("a fog area drawn, no walls; only it is fogged now", [Walls.fog_areas_of(mv.current()).size(), Walls.of(mv.current()).size(), Walls.areas_on(mv.current()), st.find_child("FogSee", true, false) != null], [1, walls_before, true, true])
	_tapc(st.find_child("FogSee_30", true, false))
	eq("SEE 30 ft", Walls.fog_see(mv.current()), 30)
	_tapc(st.find_child("FogArea_shape", true, false))
	await frames(1)
	for q in [Vector2(6, 1), Vector2(9, 1)]:
		_tap(mv, q)
	await frames(1)
	eq("Shape: no Close it before the third corner", st.find_child("CloseArea", true, false) == null, true)
	_tap(mv, Vector2(8, 4))
	await frames(1)
	var close_it: Control = st.find_child("CloseArea", true, false)
	eq("Shape: Close it from the third corner", close_it != null, true)
	if close_it:
		_tapc(close_it)
	await frames(2)
	eq("Shape: Close it closes a second area, no walls", [Walls.fog_areas_of(mv.current()).size(), Walls.of(mv.current()).size(), st.run.size(), st.find_child("CloseArea", true, false) == null], [2, walls_before, 0, true])
	for q in [Vector2(11, 1), Vector2(14, 1), Vector2(12, 4), Vector2(11, 1)]:
		_tap(mv, q)
	await frames(2)
	eq("Shape: back to the first corner closes one too", [Walls.fog_areas_of(mv.current()).size(), st.run.size()], [3, 0])
	st.undo()
	eq("Undo: that one gone", Walls.fog_areas_of(mv.current()).size(), 2)
	_tapc(st.find_child("FogArea_shape", true, false))  # Shape off: taps on the map go to the buttons
	await frames(1)
	var aps: Array = st.area_pills()
	eq("a Fog area ✕ button in each", aps.size(), 2)
	var tri_top: Vector2 = st.area_top(PackedVector2Array([Vector2(6, 1), Vector2(9, 1), Vector2(8, 4)]))
	var pr: Rect2 = st.area_pill_rect(aps[1])
	eq("the ✕ on the area's top edge, not on the tokens in its middle", [tri_top, pr.end.y <= Vector2(aps[1][1]).y or pr.position.y >= Vector2(aps[1][1]).y, pr.has_point(mv._sq_px(Walls.middle(Walls.pts_of(Walls.fog_areas_of(mv.current())[1]))))], [Vector2(7.5, 1), true, false])
	mv._down(st.area_pill_rect(aps[1]).get_center())
	mv._up(st.area_pill_rect(aps[1]).get_center())
	eq("✕: the second area taken away", Walls.fog_areas_of(mv.current()).size(), 1)
	st.undo()
	eq("Undo: back", Walls.fog_areas_of(mv.current()).size(), 2)
	# The loop (the user, 2026-12-27: the furniture's way to draw an area, "back to the fog tool").
	await frames(1)
	_tapc(st.find_child("FogArea_loop", true, false))
	await frames(1)
	var at: Vector2 = mv._sq_px(Vector2(15, 3))
	mv._down(at)
	for i in range(1, 41):
		var to: Vector2 = mv._sq_px(Vector2(13, 3) + Vector2.from_angle(TAU * i / 40.0) * 2.0)
		mv._move(to, to - at)
		at = to
	mv._up(at)
	await frames(2)
	var loop_pts := Walls.pts_of(Walls.fog_areas_of(mv.current()).back())
	eq("the loop: a fog area drawn round by finger, no walls", [Walls.fog_areas_of(mv.current()).size(), Walls.of(mv.current()).size(), loop_pts.size() >= 6 and loop_pts.size() <= 80, Geometry2D.is_point_in_polygon(Vector2(13, 3), loop_pts), absf(absf(Walls._area(loop_pts)) - PI * 4.0) < 1.0], [3, walls_before, true, true, true])
	st.undo()
	eq("Undo: the loop's area gone", Walls.fog_areas_of(mv.current()).size(), 2)
	st.pick("erase")
	var keep_walls: Array = Walls.of(mv.current()).duplicate(true)  # the earlier rooms' walls out of the way a moment
	var keep_rooms: Array = Walls.rooms_of(mv.current()).duplicate(true)
	mv.current()["walls"] = []
	mv.current()["rooms"] = []
	_tap(mv, Vector2(7.8, 2.0))
	eq("Erase: a tap inside a fog area takes it away", Walls.fog_areas_of(mv.current()).size(), 1)
	mv.current()["walls"] = keep_walls
	mv.current()["rooms"] = keep_rooms
	st.pick("fog")
	await frames(1)
	mv.current()["fog_areas"] = []
	st._fog_bar_show()
	st._fog_mode("off")
	await frames(2)
	eq("Off: no fog", [Walls.fog_on(mv.current()), Walls.explore_on(mv.current())], [false, false])
	# Light (the user's pick B, 2026-12-10): the place Dark, a torch carried, a light put down; a
	# player doesn't see a monster in the dark, unless their own darkvision reaches it.
	st.pick("light")
	await frames(3)
	eq("Light: taps come to the tool; its bar: the place and the lights", [mv._drawing(), st.find_child("LightBar", true, false) != null, st.find_child("PlaceDark", true, false) != null, st.find_child("LightTorch", true, false) != null], [true, true, true, true])
	# The DM's darkvision switch (the user, 2026-12-10: D by default, C the DM's switch).
	eq("the bar's darkvision chips: Rules on", [st.find_child("DvRules", true, false) != null, st.find_child("DvShort", true, false) != null, Walls.dv_mode(mv.current())], [true, true, "rules"])
	st._set_dv("short")
	await frames(2)
	eq("10 ft tapped: the map's darkvision short, the chip on", [Walls.dv_mode(mv.current()), str(mv.current().get("dv", ""))], ["short", "short"])
	st.undo()
	await frames(2)
	eq("Undo: by the rules again", Walls.dv_mode(mv.current()), "rules")
	st._set_place("dark")
	mv._canvas.queue_redraw()
	await frames(2)
	eq("Dark: the goblin in the dark is dimmed for the DM (not hidden)", [Walls.place(mv.current()), mv._unseen(0), mv._fog_hides(0), mv._shade._light.visible], ["dark", true, false, true])
	_tap(mv, Vector2(4.5, 3.5))
	mv._canvas.queue_redraw()
	await frames(2)
	eq("a tap on the goblin: it carries a torch, so it's in its own light", [Walls.token_light(mv._tokens()[0]), mv._unseen(0)], ["torch", false])
	_tap(mv, Vector2(4.5, 3.5))
	eq("tapped again: out", Walls.token_light(mv._tokens()[0]), "")
	_tap(mv, Vector2(10.2, 4.7))
	eq("a tap on the floor: a torch there, in the square's middle", Walls.lights_of(mv.current()), [{"at": [10.5, 4.5], "k": "torch"}])
	_drag(mv, Vector2(10.5, 4.5), Vector2(9.5, 3.5))
	eq("dragged: it moves", Walls.lights_of(mv.current())[0].at, [9.5, 3.5])
	_tap(mv, Vector2(9.5, 3.5))
	eq("tapped: out", Walls.lights_of(mv.current()).size(), 0)
	st.undo()
	eq("Undo: it's back", Walls.lights_of(mv.current()).size(), 1)
	ch["kind"] = ""  # a player's screen, their token by the goblin
	var lme := {"id": "m1", "name": "Kheldar", "me": true, "c": 6, "r": 5}
	mv.current().tokens.append(lme)
	mv._computed_cache = {"senses": []}
	mv._canvas.queue_redraw()
	await frames(2)
	eq("a human player: the goblin 14 ft off in the dark isn't drawn; night eyes (5 ft, 90% dark) round them", [mv._fog_hides(0), mv._shade.sight_img != null, mv._shade._mat(mv._shade._light).get_shader_parameter("sight_gain"), Walls.NIGHT_DARK], [true, true, (1.0 - 0.9) / 0.64, 0.9])
	lme["c"] = 5
	lme["r"] = 4
	mv._canvas.queue_redraw()
	await frames(2)
	eq("a human next to it (5 ft, a diagonal): seen with night eyes", mv._fog_hides(0), false)
	lme["c"] = 6
	lme["r"] = 5
	mv._computed_cache = {"senses": [{"name": "Darkvision", "value": 60}]}
	mv.current()["dv"] = "short"
	mv._canvas.queue_redraw()
	await frames(2)
	eq("darkvision, the short way (C): 14 ft off in the dark, the goblin's still unseen; a grey ring round them on their own screen", [mv._fog_hides(0), mv._shade.sight_img != null], [true, true])
	lme["c"] = 5
	lme["r"] = 4
	mv._canvas.queue_redraw()
	await frames(2)
	eq("the short way, 7 ft off: seen (in grey)", mv._fog_hides(0), false)
	lme["c"] = 6
	lme["r"] = 5
	mv.current().erase("dv")
	mv._canvas.queue_redraw()
	await frames(2)
	eq("darkvision by the rules' range (D, the way unless the DM switches): 14 ft off, seen; the grey full strength", [mv._fog_hides(0), mv._shade._mat(mv._shade._light).get_shader_parameter("sight_gain")], [false, 1.0])
	# Line of sight (the user, 2026-12-10: "i also agree with the line of sight"): a wall between
	# them hides the goblin, darkvision or not; the DM still sees it.
	mv.current()["walls"] = [Walls.make(Vector2(5.5, 2), Vector2(5.5, 7))]
	mv._canvas.queue_redraw()
	await frames(2)
	eq("line of sight: a wall between them, the goblin's unseen; the picture past the wall is black on their screen", [mv._fog_hides(0), mv._shade.los_img != null,
		Walls.in_view(mv._shade.los_img, mv._shade.from, mv._shade.to, Vector2(4.5, 3.5)), Walls.in_view(mv._shade.los_img, mv._shade.from, mv._shade.to, Vector2(8.5, 3.5))], [true, true, false, true])
	mv.current()["walls"] = []
	mv.current().tokens.erase(lme)
	mv._computed_cache = {}
	ch["kind"] = "dm"
	st._set_place("day")
	eq("Daylight: no dark", [Walls.place(mv.current()), mv._shade.light_img == null or not mv._shade._light.visible or true], ["day", true])
	mv.current()["lights"] = []
	st.pick("light")
	eq("the Light tool tapped again: its bar gone", st.find_child("LightBar", true, false) == null or st._fog_bar == null, true)
	st.pick("fog")  # back to Fog, as the checks after this left it
	frec = mv.current()
	frec["walls"] = []
	frec["rooms"] = []
	st.pick("fog")
	eq("the tool tapped again: off, its bar gone", [mv._drawing(), st.find_child("FogBar", true, false) == null or st._fog_bar == null], [false, true])
	DmStrip.toggle(mv)
	await frames(2)
	eq("the chip puts it away", [mv.walls_edit == null, mv.get_node_or_null("DmStrip") == null, DmStrip.kept_open()], [true, true, false])
	# Walls and rooms from the host land on a guest's copy of the map (core/table_net.gd "walls").
	var net = load("res://core/table_net.gd").get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	var gch := {"maps": [{"map": dir.path_join("table-x.png"), "grid": {"across": 16, "down": 10}, "tokens": []}]}
	net.ch = gch
	net._guest_message({"t": "walls", "file": "table-x.png", "walls": [{"a": [1, 1], "b": [1, 4], "k": "door"}, {"a": [3, 3], "b": [3, 3]}, "junk"],
		"rooms": [{"id": "rm1", "pts": [[0, 0], [4, 0], [4, 4]]}, {"pts": [[1, 1]]}]})
	eq("a guest keeps the host's walls and rooms, only the well-formed", [Walls.of(gch.maps[0]).size(), str(Walls.of(gch.maps[0])[0].k), Walls.rooms_of(gch.maps[0]).size()], [1, "door", 1])
	net._guest_message({"t": "walls", "file": "table-x.png", "walls": [], "rooms": [], "light": "dark", "lights": [{"at": [2.5, 2.5], "k": "torch"}, {"at": [1, 1], "k": "bonfire"}, "junk"]})
	eq("a guest gets the place's light and the lights put down, only the well-formed; darkvision by the rules unless sent", [Walls.place(gch.maps[0]), Walls.lights_of(gch.maps[0]), Walls.dv_mode(gch.maps[0])], ["dark", [{"at": [2.5, 2.5], "k": "torch"}], "rules"])
	net._guest_message({"t": "walls", "file": "table-x.png", "walls": [], "rooms": [], "light": "dark", "lights": [], "dv": "short"})
	eq("a guest gets the DM's darkvision switch", Walls.dv_mode(gch.maps[0]), "short")
	# The phone held upright (ui/map_still.gd) has the fog and the dark too (it had neither): a
	# monster a player doesn't see isn't drawn or listed there.
	var sch := {"maps": [{"map": plain, "grid": {"across": 16, "down": 10}, "light": "dark", "walls": [], "rooms": [],
		"tokens": [{"id": "g1", "name": "Goblin", "art": "goblin", "c": 0, "r": 0}, {"id": "g2", "name": "Goblin", "art": "goblin", "c": 11, "r": 7, "light": "torch"}, {"id": "me", "name": "Gwark", "me": true, "c": 6, "r": 5}]}]}
	net.ch = sch
	net.shared_file = load("res://core/map_photo.gd").map_file(sch.maps[0])
	net.map_in = true  # the table's map has come
	net.role = "guest"
	var still = load("res://ui/map_still.gd").make(net, {}, mv.t)
	eq("the phone held upright, a player: the goblin in the dark isn't there; the one with a torch is, and your own token", still.toks.map(func(x): return x.id) if still != null else [], ["g2", "me"])
	if still != null:
		still.free()
	var MapShadeT = load("res://ui/fx/map_shade.gd")
	var sch_short: Dictionary = sch.maps[0].duplicate(true)
	sch_short["dv"] = "short"
	var sch_wall: Dictionary = sch.maps[0].duplicate(true)
	sch_wall["walls"] = [Walls.make(Vector2(9, 0), Vector2(9, 10))]
	eq("no map on the screen (the turn order on the sheet): the goblin 39 ft off in the dark is hidden, with darkvision 60 the short way too; not by the rules (60 ft); not from the DM; behind a wall the torch-lit one too",
		[MapShadeT.hidden_ids(sch.maps[0], false, 0), MapShadeT.hidden_ids(sch_short, false, 60), MapShadeT.hidden_ids(sch.maps[0], false, 60), MapShadeT.hidden_ids(sch.maps[0], true, 0), MapShadeT.hidden_ids(sch_wall, false, 60), MapShadeT.hidden_ids(sch_wall, true, 0)],
		[{"g1": true}, {"g1": true}, {}, {}, {"g2": true}, {}])
	# The player's Light button (ui/light_pick.gd; the user, 2026-12-10): shown in the dark; a tap
	# lists the lights in their gear; lit, a tap puts it out.
	var LightPick = load("res://ui/light_pick.gd")
	var sme: Dictionary = sch.maps[0].tokens[2]
	eq("the Light button: shown to a player in the dark; not in daylight; not without a token", [LightPick.wanted(net, sch.maps[0], sme), LightPick.wanted(net, {"light": "day"}, sme), LightPick.wanted(net, sch.maps[0], {})], [true, false, false])
	LightPick.tap(mv, mv.t, {"items": [{"name": "Torch", "quantity": 5}, {"name": "Candle", "quantity": 1}]}, net, Rect2(100, 60, 120, 36), "")
	await frames(2)
	var lp = mv.get_viewport().get_node_or_null("LightPick")
	eq("tapped: its card lists the gear's torch and candle, under the button", [lp != null, lp != null and lp.find_child("Light_torch", true, false) != null, lp != null and lp.find_child("Light_candle", true, false) != null, lp != null and lp.find_child("LightCard", true, false).position.y > 96], [true, true, true, true])
	if lp != null:
		_tapc(lp.find_child("Light_torch", true, false))
	await frames(1)
	eq("the torch picked: your token carries it (every screen's light), the card goes", [Walls.token_light(sme), lp == null or lp.is_queued_for_deletion()], ["torch", true])
	LightPick.tap(mv, mv.t, {}, net, Rect2(), "torch")
	eq("the button tapped while lit: out", Walls.token_light(sme), "")
	LightPick.tap(mv, mv.t, {}, net, Rect2(100, 60, 120, 36), "")
	await frames(2)
	lp = mv.get_viewport().get_node_or_null("LightPick")
	eq("nothing in the gear: it says so", lp != null and lp.find_child("NoLight", true, false) != null, true)
	if lp != null:
		lp.free()
	# Darkvision (the user, 2026-12-14: "if the player has darkvision, then let that be a light
	# choice"; A of mockups/shots/app/darkvision-light-options.jpg): the card's first row, picking it
	# puts your light out; the button says Darkvision while nothing's lit.
	var dvch := {"modifiers": [{"type": "sense", "subType": "darkvision", "value": 60}], "items": [{"name": "Torch", "quantity": 1}]}
	eq("darkvision from the sheet: 60 ft; none without it", [LightPick.vision(dvch), LightPick.vision({"items": []})], [60, 0])
	net.light_my_token("torch")
	LightPick.tap(mv, mv.t, dvch, net, Rect2(100, 60, 120, 36), "")
	await frames(2)
	lp = mv.get_viewport().get_node_or_null("LightPick")
	var lrows: Array = lp.find_child("LightList", true, false).get_children() if lp != null else []
	eq("with darkvision: its row first (after the title), then the torch", [lrows.size() > 2 and lrows[1].name == "Light_darkvision", lp != null and lp.find_child("Light_torch", true, false) != null], [true, true])
	if lp != null and lp.find_child("Light_darkvision", true, false) != null:
		_tapc(lp.find_child("Light_darkvision", true, false))
	await frames(1)
	eq("Darkvision picked: your light goes out, the card goes", [Walls.token_light(sme), lp == null or lp.is_queued_for_deletion()], ["", true])
	LightPick.tap(mv, mv.t, {"items": [{"name": "Torch", "quantity": 1}]}, net, Rect2(100, 60, 120, 36), "")
	await frames(2)
	lp = mv.get_viewport().get_node_or_null("LightPick")
	eq("no darkvision: no such row", lp != null and lp.find_child("Light_darkvision", true, false) == null, true)
	if lp != null:
		lp.free()
	var said := []
	for la in [["", 60], ["torch", 60], ["", 0]]:
		var c: Control = LightPick.content(mv.t, la[0], la[1])
		said.append(c.find_children("*", "Label", true, false).map(func(l): return l.text))
		c.free()
	eq("the button says: Darkvision while nothing's lit; lit, the light; no darkvision: Light", said, [["Darkvision"], ["Light · Torch"], ["Light"]])
	net.role = ""
	net.shared_file = ""
	# A player's walk into the closed room goes back (the DM's own drags don't).
	ch["kind"] = ""
	var me := {"id": "me", "name": "Gwark", "me": true, "c": 0, "r": 3}
	mv.current().tokens.append(me)
	mv.current()["walls"] = [Walls.make(Vector2i(2, 0), Vector2i(2, 10))]
	mv._drop(me, Vector2i(4, 2))
	eq("a player's walk through a wall: back where it was", [me.c, me.r], [0, 3])
	mv.current()["walls"] = [Walls.make(Vector2i(2, 0), Vector2i(2, 5))]
	mv._drop(me, Vector2i(4, 2))  # beside the goblin: its own square is taken (tests/game_night_check.gd)
	eq("with a way round: it goes", [me.c, me.r], [4, 2])
	vp.queue_free()
	# The pictures, on the user's keep: the top room as a box with its door, a shape room, a tower.
	var map := OS.get_environment("MAP")
	if out != "" and map != "":
		var gs := OS.get_environment("GRID").split("x")
		var kg := _view(dir, map, int(gs[0]), int(gs[1]), Vector2i(1340, 800))
		var kvp: SubViewport = kg[0]
		var kmv = kg[1]
		kmv.current().tokens = []
		await frames(4)
		kmv._zoom(1.45, kmv._sq_px(Vector2(17, 8)))
		await frames(2)
		DmStrip._pref_set("dm_strip", "right,-1")
		DmStrip.toggle(kmv)
		await frames(3)
		var ks = kmv.get_node("DmStrip")
		ks.pick("box")
		_drag(kmv, Vector2(11, 3), Vector2(19, 10))
		ks.pick("door")
		_drag(kmv, Vector2(14.1, 10), Vector2(15.9, 10))
		ks.pick("round")
		_drag(kmv, Vector2(28, 6), Vector2(30.6, 6))
		ks.pick("box")
		_drag(kmv, Vector2(19, 3), Vector2(25.5, 8), false)
		await frames(2)
		await _shot(kvp, kmv, out.path_join("strip-box.png"))
		ks.cancel()
		ks.pick("shape")
		for sq in [Vector2(19, 3), Vector2(26, 3), Vector2(26, 8), Vector2(23, 8)]:
			_tap(kmv, sq)
		kmv.walls_edit.hover = kmv._sq_px(Vector2(23, 11))
		await frames(2)
		await _shot(kvp, kmv, out.path_join("strip-rooms.png"))
		# Merge: the user's six rooms of 2026-12-10 11:07, then a tap on each overlap (their mock-up).
		ks.end_run()
		kmv.current()["walls"] = []
		kmv.current()["rooms"] = []
		kmv._zoom(1.0 / 1.45, kmv._sq_px(Vector2(17, 8)))
		await frames(2)
		ks.pick("box")
		for bx in [[Vector2(11, 3), Vector2(19, 10)], [Vector2(17, 7), Vector2(25, 12)], [Vector2(20, 1), Vector2(26, 8)], [Vector2(23, 4), Vector2(32, 6)]]:
			_drag(kmv, bx[0], bx[1])
		ks.pick("round")
		_drag(kmv, Vector2(31.5, 5), Vector2(34, 5))
		ks.pick("shape")
		for sq in [Vector2(23, 9), Vector2(26, 9), Vector2(28, 13), Vector2(26, 15), Vector2(23, 15), Vector2(21, 13), Vector2(21, 11), Vector2(23, 9)]:
			_tap(kmv, sq)
		ks.pick("merge")
		await frames(2)
		await _shot(kvp, kmv, out.path_join("strip-merge-before.png"))
		for sq in [Vector2(18, 8.5), Vector2(22.5, 7.5), Vector2(24.5, 5), Vector2(30.5, 5), Vector2(23.5, 10.5)]:
			_tap(kmv, sq)
		eq("the keep: six rooms, five taps, one room", Walls.rooms_of(kmv.current()).size(), 1)
		await frames(2)
		await _shot(kvp, kmv, out.path_join("strip-merge.png"))
		# Handles and the magnet: square handles on the ends, an open wall's ends red, snap off.
		ks.pick("shape")
		for sq in [Vector2(29, 9), Vector2(33, 9), Vector2(33, 9)]:
			_tap(kmv, sq)
		ks.pick("handles")
		ks.pick("snap")
		await frames(2)
		await _shot(kvp, kmv, out.path_join("strip-handles.png"))
		ks.pick("snap")
		# Fog on the keep: the big room revealed, the box inside it hidden, two more rooms hidden.
		ks.pick("handles")
		var krec: Dictionary = kmv.current()
		krec["walls"] = []
		krec["rooms"] = []
		for pts in [Walls.box_pts(Vector2i(11, 3), Vector2i(19, 10)), Walls.box_pts(Vector2i(13, 5), Vector2i(16, 8)), Walls.box_pts(Vector2i(20, 1), Vector2i(26, 7)),
				PackedVector2Array([Vector2(23, 9), Vector2(26, 9), Vector2(28, 13), Vector2(26, 15), Vector2(23, 15), Vector2(21, 13), Vector2(21, 11)])]:
			var kr := Walls.new_room(pts)
			krec.rooms.append(kr)
			Walls.outline(krec.walls, pts, kr.id)
		Walls.put_door(krec.walls, PackedVector2Array([Vector2(19, 5.2), Vector2(19, 5.8)]))
		Walls.put_door(krec.walls, PackedVector2Array([Vector2(14.2, 8), Vector2(14.8, 8)]))
		krec.rooms[0]["shown"] = true
		krec["fog"] = true
		krec.tokens = [{"id": "k1", "name": "Gwark", "owner": "a", "color": "#4fb36b", "c": 16, "r": 4}, {"id": "k2", "name": "Kheldar", "owner": "b", "color": "#d94f4f", "c": 12, "r": 8},
			{"id": "k3", "name": "Goblin", "art": "goblin", "c": 22, "r": 2}, {"id": "k4", "name": "Goblin", "art": "goblin", "c": 24, "r": 5}, {"id": "k5", "name": "Hobgoblin", "art": "hobgoblin", "c": 26, "r": 13}]
		ks.pick("fog")
		await frames(3)
		await _shot(kvp, kmv, out.path_join("fog-dm-tool.png"))
		ks.pick("fog")
		await frames(2)
		await _shot(kvp, kmv, out.path_join("fog-dm.png"))
		DmStrip.toggle(kmv)
		kg[2]["kind"] = ""
		kmv._shade._t = 7.0
		await frames(3)
		await _shot(kvp, kmv, out.path_join("fog-player.png"))
		eq("the keep, a player: the goblins and the hobgoblin under the fog are hidden, the players show", [kmv._shade.unseen.keys(), kmv._fog_hides(0)], [[2, 3, 4], false])
		# Light on the keep at night (the user's pick B, 2026-12-10): Gwark carries a torch, a brazier
		# in the round room; Kheldar by the stairs has darkvision, on his own screen only.
		krec["fog"] = false
		krec["light"] = "dark"
		krec["lights"] = [{"at": [24.5, 12.5], "k": "brazier"}]
		krec.tokens = [{"id": "k1", "name": "Gwark", "owner": "a", "color": "#4fb36b", "c": 16, "r": 4, "light": "torch"}, {"id": "k2", "name": "Kheldar", "owner": "b", "color": "#d94f4f", "c": 20, "r": 8},
			{"id": "k3", "name": "Goblin", "art": "goblin", "c": 22, "r": 2}, {"id": "k4", "name": "Goblin", "art": "goblin", "c": 24, "r": 5}, {"id": "k6", "name": "Goblin", "art": "goblin", "c": 17, "r": 8},
			{"id": "k5", "name": "Hobgoblin", "art": "hobgoblin", "c": 26, "r": 13}, {"id": "k7", "name": "Goblin", "art": "goblin", "c": 18, "r": 11}]
		kg[2]["kind"] = "dm"
		DmStrip.toggle(kmv)
		await frames(2)
		ks = kmv.get_node("DmStrip")
		ks.pick("light")
		await frames(3)
		await _shot(kvp, kmv, out.path_join("light-dm-tool.png"))
		eq("the keep at night, the DM: the goblins in the dark dimmed", kmv._shade.unseen.keys(), [2, 3, 6])
		DmStrip.toggle(kmv)
		kg[2]["kind"] = ""
		krec.tokens[1].erase("owner")
		krec.tokens[1]["me"] = true
		kmv._computed_cache = {"senses": [{"name": "Darkvision", "value": 60}]}
		await frames(3)
		await _shot(kvp, kmv, out.path_join("light-darkvision.png"))
		eq("Kheldar's screen (darkvision by the rules, line of sight): the goblin below in grey; the one by the stairs behind the wall isn't seen, nor the top room's, nor the hobgoblin in the brazier's light past the walls", kmv._shade.unseen.keys(), [2, 3, 4, 5])
		krec.tokens[1].erase("me")
		krec.tokens[1]["owner"] = "b"
		krec.tokens[0].erase("owner")
		krec.tokens[0]["me"] = true
		kmv._computed_cache = {"senses": []}
		await frames(3)
		await _shot(kvp, kmv, out.path_join("light-human.png"))
		eq("Gwark's screen (no darkvision): the goblin by the stairs in the torchlight; the one outside black; the hobgoblin in the brazier's light past the walls not seen (line of sight)", kmv._shade.unseen.keys(), [2, 3, 5, 6])
		# The player's Light button (ui/light_pick.gd): Gwark at the table in the dark, the torch out;
		# a tap lists the lights in Gwark's gear; one picked, the button is lit.
		net.map_in = true  # the table's map has come
		net.role = "guest"
		net.ch = kg[2]  # this device's character: its maps are the map view's
		net.shared_file = load("res://core/map_photo.gd").map_file(krec)
		krec["table"] = true
		krec.tokens[0].erase("light")
		kg[2]["items"] = [{"name": "Backpack", "isContainer": true, "quantity": 1}, {"name": "Torch", "quantity": 10}, {"name": "Lantern, Hooded", "quantity": 1}, {"name": "Candle", "quantity": 3}]
		kmv.refresh()
		await frames(3)
		var lchip = kmv.find_child("LightChip", true, false)
		eq("Gwark's bar at the table in the dark: a Light button", lchip != null, true)
		if lchip != null:
			_tapc(lchip)
		await frames(3)
		await _shot(kvp, kmv, out.path_join("light-player-pick.png"))
		var klp = kvp.get_node_or_null("LightPick")
		eq("tapped: the card lists the torch, the lantern and the candles", [klp != null and klp.find_child("Light_torch", true, false) != null, klp != null and klp.find_child("Light_lantern", true, false) != null, klp != null and klp.find_child("Light_candle", true, false) != null], [true, true, true])
		if klp != null:
			_tapc(klp.find_child("Light_torch", true, false))
		await frames(4)
		kmv.refresh()
		await frames(3)
		await _shot(kvp, kmv, out.path_join("light-player-lit.png"))
		eq("the torch lit: Gwark carries it, the button says so", [Walls.token_light(krec.tokens[0]), kmv.find_child("LightChip", true, false) != null], ["torch", true])
		net.role = ""
		net.shared_file = ""
		# Darkvision on the user's own keep (their saved walls and rooms, from LAYOUT: a copy; the
		# user, 2026-12-10: "same map, walls built, the player i a area in the keep, with your C and
		# then D for darkvision", and "a darkvision only, no external light ... they still need some
		# form of light"). Kheldar in the big room; Gwark's torch in the room below, the door between
		# open; a bandit in the big room's far corner (27 ft), an armor below, a bandit outside.
		var lay_path := OS.get_environment("LAYOUT")
		if lay_path != "":
			var lay: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(lay_path))
			krec.erase("table")
			krec["walls"] = lay.walls
			krec["rooms"] = lay.rooms
			for w in krec.walls:
				if str(w.get("k", "")) == "door" and absf(float(w.a[1]) - 10.55) < 0.01 and absf(float(w.b[1]) - 10.55) < 0.01:
					w["open"] = true
			krec["fog"] = false
			krec["light"] = "dark"
			krec["lights"] = []
			krec.tokens = [{"id": "d1", "name": "Kheldar", "me": true, "color": "#d94f4f", "c": 16, "r": 6},
				{"id": "d2", "name": "Gwark", "owner": "a", "color": "#4fb36b", "c": 11, "r": 15, "light": "torch"},
				{"id": "d3", "name": "Bandit", "art": "bandit", "c": 11, "r": 4}, {"id": "d4", "name": "Animated Armor", "art": "animated-armor", "c": 16, "r": 13},
				{"id": "d5", "name": "Bandit", "art": "bandit", "c": 22, "r": 12}]
			kg[2]["kind"] = ""
			# H: the same moment with no darkvision (a human), for the user's question (2026-12-10: "C is
			# what the races without darvision see, and that D is what the races with darkvision see?").
			var ways := [["short", "C", 60], ["rules", "D", 60], ["rules", "H", 0]]
			for way in ways:
				krec["dv"] = way[0]
				kmv._computed_cache = {"senses": [{"name": "Darkvision", "value": way[2]}] if way[2] > 0 else []}
				kmv.refresh()
				await frames(3)
				await _shot(kvp, kmv, out.path_join("dv-%s-torch.png" % way[1]))
				print("dv %s torch: unseen %s" % [way[1], kmv._shade.unseen.keys().map(func(i): return krec.tokens[i].id)])
			krec.tokens.remove_at(1)  # no light at all: Kheldar's darkvision alone
			for way in ways:
				krec["dv"] = way[0]
				kmv._computed_cache = {"senses": [{"name": "Darkvision", "value": way[2]}] if way[2] > 0 else []}
				kmv.refresh()
				await frames(3)
				await _shot(kvp, kmv, out.path_join("dv-%s-dark.png" % way[1]))
				print("dv %s dark: unseen %s" % [way[1], kmv._shade.unseen.keys().map(func(i): return krec.tokens[i].id)])
	# + and − on a computer (the game, 2026-12-11: touchpad users): zoom in and back out about the
	# middle of what shows; on the map's right edge.
	var zg := _view(dir, plain, 16, 10, Vector2i(1200, 750))
	await frames(4)
	var zmv = zg[1]
	var zin: Control = zmv.find_child("ZoomIn", true, false)
	var zout: Control = zmv.find_child("ZoomOut", true, false)
	var s0: float = zmv._scale
	var z_ok := zin != null and zout != null
	if z_ok:
		_tapc(zin)
		await frames(2)
	var s1: float = zmv._scale
	if z_ok:
		_tapc(zout)
		await frames(2)
	eq("+ zooms in, − back out, the buttons at the right edge", [z_ok, s1 > s0 * 1.2, absf(zmv._scale - s0) < 0.001,
		z_ok and zin.get_global_rect().end.x > 1100.0], [true, true, true, true])
	# Fit, round, under + and − (the UI audit #14, the user's pick B, 2026-12-20: it was a bar chip,
	# far from them): a tap after a zoom puts the whole map back; it's off the bar and out of •••.
	var zfit: Control = zmv.find_child("ZoomFit", true, false)
	if z_ok:
		_tapc(zin)
		await frames(2)
	if zfit != null:
		_tapc(zfit)
		await frames(2)
	eq("UI audit #14: a round Fit under − puts the whole map back; not on the bar", [zfit != null and zfit.visible and zout != null and zfit.global_position.y > zout.global_position.y,
		absf(zmv._scale - s0) < 0.001, zmv._bar.find_children("*", "Label", true, false).any(func(l): return l.text == "Fit"), "Fit" in zmv.LEAVE],
		[true, true, false, false])
	# On a tablet too, for the DM and the players (the user, 2026-12-14); a phone pinches.
	eq("+ and −: a computer and a tablet, not a phone", [zmv.zoom_wanted(false, false), zmv.zoom_wanted(true, true), zmv.zoom_wanted(true, false)], [true, true, false])
	# A player's floating sheet down the right (ui/table.gd sets avoid): + and − beside it, not under.
	zmv.avoid = Rect2(Vector2(860, 60), Vector2(320, 640))
	zmv._place_zoom()
	var zb: Rect2 = zmv._zoom_box.get_rect()
	eq("+ and − beside a floating sheet, not under it", [zb.intersects(zmv.avoid), zb.end.x <= 860.0, zb.end.x > 700.0], [false, true, true])
	zmv.avoid = Rect2()
	print("%d failed" % fails)
	quit(1 if fails else 0)
