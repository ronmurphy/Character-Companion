# A monster's move on its turn, the DM's no-go squares, the doors on a player's map and Auto-reveal
# (the user, 2026-12-10, after the table's try): its blue squares and "N of 30 ft left" on its turn;
# Move on each player's row of "Who is it attacking?" walks it next to them, round the walls and
# the no-go squares (a river); a door shows a player its outline only where they see it; a player
# walking into a hidden room reveals it when the DM has Auto-reveal on, and its Undo keeps it
# hidden while they stand there.
#   godot --headless --path app -s res://tests/move_check.gd -- DIR
extends SceneTree

const K := preload("res://ui/kit.gd")
const Walls := preload("res://core/walls.gd")
const Fight := preload("res://core/fight.gd")
const MapShade := preload("res://ui/fx/map_shade.gd")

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

func _names(c: Node, nm: String) -> Array:
	return c.find_children(nm, "", true, false)

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var dir: String = args[0] if args.size() > 0 else "/tmp"
	OS.low_processor_usage_mode = false
	K.S = 1.0
	create_timer(120.0).timeout.connect(func():
		print("FAIL timed out (a script error stopped the check)")
		quit(2))

	# 1. The walk itself: no-go squares are gone round like a wall, by a big token too.
	var nogo := {}
	for y in range(0, 9):
		nogo[Vector2i(5, y)] = true  # a river down column 5, a ford at row 9
	var got := Walls.reach([], Vector2i(2, 2), 6, 20, 12, 1, nogo)
	eq("reach: no square in the river, none past it within 6", [got.has(Vector2i(5, 2)), got.has(Vector2i(6, 2)), got.has(Vector2i(4, 2))], [false, false, true])
	eq("walk_steps round the river by the ford", Walls.walk_steps([], Vector2i(2, 5), Vector2i(8, 5), 20, 12, 1, nogo), 8)
	var ap := Fight.approach(Vector2i(2, 5), 1, Rect2i(8, 5, 1, 1), 1, [], [], 20, 12, 20, [], nogo)
	eq("approach: round by the ford, never in the river", [ap.reached, ap.path.any(func(q): return nogo.has(q)), ap.path.any(func(q): return q.y == 9)], [true, false, true])
	eq("a 2-square token doesn't stand half in it", Walls.nogo_hits(nogo, Vector2i(4, 3), 2), true)
	eq("clean_nogo: numbers only, no repeats, none below 0", Walls.clean_nogo([[1, 2], [1, 2], ["a", 3], [-1, 0], [3.0, 4.0], "x"]), [[1, 2], [3, 4]])

	# 2. The DM's map at the table: the goblin's turn.
	var img := Image.create(800, 480, false, Image.FORMAT_RGB8)
	img.fill(Color(0.4, 0.36, 0.3))
	var map_path := dir.path_join("move-map.png")
	img.save_png(map_path)
	var ch := {"kind": "dm", "identity": {"name": "Morrow"}, "maps": [{"map": map_path, "table": true,
		"grid": {"x": 0.0, "y": 0.0, "w": 1.0 / 20, "h": 1.0 / 12, "across": 20, "down": 12, "feet": 5},
		"tokens": [{"id": "g1", "name": "Bandit 5", "art": "bandit", "c": 2, "r": 5, "hp": 11},
			{"id": "p1", "name": "Eri", "owner": "dev-eri", "color": "#4fb36b", "c": 14, "r": 5}]}]}
	var net = load("res://core/table_net.gd").get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.role = "host"
	net.ch = ch
	net.shared_file = load("res://core/map_photo.gd").map_file(ch.maps[0])
	var f := Fight.start(ch.maps[0].tokens, net.device_id())
	f["round"] = 1
	f["cur"] = "g1"
	net.fight = f
	net.peers[99] = {"state": "in", "device": "dev-eri", "name": "Eri", "char": "", "out": []}  # Eri's phone at the table
	var t: Dictionary = load("res://ui/themes.gd").get_theme("obsidian")
	var vp := SubViewport.new()
	vp.size = Vector2i(1200, 720)
	root.add_child(vp)
	var mv = load("res://ui/map_view.gd").new().setup(ch, t)
	vp.add_child(mv)
	mv.size = Vector2(vp.size)
	await frames(4)
	var gob: Dictionary = mv._tokens()[mv._token_index("g1")]
	eq("its turn on the DM's map: the bandit's squares are drawn (30 ft: 6)", [mv._turn_monster_index(net), mv.squares_left(gob)], [mv._token_index("g1"), 6])
	mv._canvas.queue_redraw()
	await frames(2)

	# Move on Eri's row (the bar's and the list's chooser are the same rows).
	var tu = load("res://ui/turn_ui.gd").new()
	tu.t = t
	tu.net = net
	tu._map = mv
	tu._on_map = true
	root.add_child(tu)
	var rows: Control = tu._attack_rows(tu._monster_now())
	tu.add_child(rows)
	eq("Eri's row has Move (she's 11 squares off)", _names(rows, "Move").size(), 1)
	rows.queue_free()
	await tu._move_monster("g1", "p1")
	eq("Move: aimed at Eri, walked its 30 ft toward her, 0 left", [str(gob.get("target", "")), int(gob.c), mv.squares_left(gob)], ["p1", 8, 0])
	rows = tu._attack_rows(tu._monster_now())
	tu.add_child(rows)
	eq("no feet left: no Move on her row", _names(rows, "Move").size(), 0)
	rows.queue_free()

	# Next round, the river between: it goes round by the ford.
	gob.c = 2
	gob.r = 5
	mv.monster_turn.moved = 0
	var river := []
	for y in range(0, 11):
		river.append([5, y])
	mv.current()["nogo"] = river
	mv.current().tokens[1].c = 8
	await tu._move_monster("g1", "p1")
	var went: Array = [int(gob.c), int(gob.r)]
	eq("with a river in the way: it goes round by the ford (row 11), never into it", [went != [2, 5], river.has(went), int(gob.r) > 5], [true, false, true])
	mv.current().erase("nogo")

	# 3. A door on a player's map: outlined where they see it, not under the fog.
	var rec: Dictionary = mv.current()
	rec["walls"] = []
	var pts := PackedVector2Array([Vector2(10, 2), Vector2(16, 2), Vector2(16, 8), Vector2(10, 8)])
	var room := Walls.new_room(pts)
	rec["rooms"] = [room]
	Walls.outline(rec.walls, pts, str(room.id))
	Walls.put_door(rec.walls, PackedVector2Array([Vector2(10, 5)]), "door", true)
	rec["fog"] = true
	var shade = MapShade.new()
	vp.add_child(shade)
	var me := {"id": "pp", "name": "Eri", "me": true, "c": 6, "r": 5}
	shade.renew(rec, [me], mv._tex, Vector2.ZERO, Vector2(20, 12), false, me, 0)
	shade.visible = true
	eq("the room hidden: inside unseen, outside seen", [shade.sees(Vector2(13, 5)), shade.sees(Vector2(8, 5))], [false, true])
	var drawn := []
	var px := func(q: Vector2) -> Vector2:
		drawn.append(q)
		return q * 10.0
	var cv := Control.new()
	vp.add_child(cv)
	cv.draw.connect(func(): MapShade.draw_doors(cv, rec.walls, px, Color.GOLD, shade))
	cv.queue_redraw()
	await frames(2)
	eq("the door on the hidden room's outer wall: outlined (seen from outside)", drawn.size() > 0, true)
	# A door between two hidden rooms: not drawn.
	var pts2 := PackedVector2Array([Vector2(16, 2), Vector2(19, 2), Vector2(19, 8), Vector2(16, 8)])
	var room2 := Walls.new_room(pts2)
	rec.rooms.append(room2)
	rec["walls"] = []
	Walls.outline(rec.walls, pts, str(room.id))
	Walls.outline(rec.walls, pts2, str(room2.id))
	Walls.put_door(rec.walls, PackedVector2Array([Vector2(16, 5)]), "door", true)
	shade.renew(rec, [me], mv._tex, Vector2.ZERO, Vector2(20, 12), false, me, 0)
	drawn.clear()
	cv.queue_redraw()
	await frames(2)
	eq("a door between two hidden rooms: no outline (it would give them away)", drawn.size(), 0)
	Walls.reveal(rec, 0, true)
	shade.renew(rec, [me], mv._tex, Vector2.ZERO, Vector2(20, 12), false, me, 0)
	drawn.clear()
	cv.queue_redraw()
	await frames(2)
	eq("one of them revealed: outlined", drawn.size() > 0, true)
	cv.queue_free()
	shade.queue_free()

	# 4. Auto-reveal on the DM's device.
	rec["rooms"] = [Walls.new_room(pts)]
	rec["walls"] = []
	Walls.outline(rec.walls, pts, str(rec.rooms[0].id))
	var eri: Dictionary = rec.tokens[1]
	eri.c = 12
	eri.r = 5
	mv.set_auto_reveal(false)
	mv._auto_key = []
	mv._canvas.queue_redraw()
	await frames(3)
	eq("Auto-reveal off (as it starts): Eri in the hidden room, it stays hidden", rec.rooms[0].get("shown", false), false)
	mv.set_auto_reveal(true)
	mv._auto_key = []
	mv._canvas.queue_redraw()
	await frames(3)
	eq("on: revealed for everyone, a note with Undo", [rec.rooms[0].get("shown", false), is_instance_valid(mv._note_node)], [true, true])
	var undo: Array = mv._note_node.find_children("*", "Control", true, false).filter(func(c): return c is Control and c.find_children("*", "Label", true, false).any(func(l): return l.text == "Undo"))
	# Undo: hidden again, and it stays hidden while she's in it.
	for id in mv._auto_no.keys():
		mv._auto_no.erase(id)
	Walls.reveal(rec, 0, false)
	mv._auto_no[str(rec.rooms[0].id)] = true
	mv._canvas.queue_redraw()
	await frames(3)
	eq("Undo: hidden again while she stands in it", rec.rooms[0].get("shown", false), false)
	eri.c = 4
	mv._canvas.queue_redraw()
	await frames(2)
	eri.c = 12
	mv._canvas.queue_redraw()
	await frames(3)
	eq("out and in again: revealed", rec.rooms[0].get("shown", false), true)
	mv.set_auto_reveal(false)
	eq("(the note had an Undo)", undo.size() > 0, true)

	net.role = ""
	net.shared_file = ""
	net.fight = {}
	net.peers.erase(99)
	vp.queue_free()
	tu.queue_free()
	await frames(2)
	print("move_check: %d failed" % fails)
	quit(1 if fails else 0)
