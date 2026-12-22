# Walls from a colour copy (core/map_colours.gd, ui/wall_copy.gd; Ann's idea, 2026-12-21; the user's
# pick A + C of mockups/shots/app/annart-options.jpg): a five-colour picture drawn here, as an art AI
# draws one (a little off the grid, thick walls with corner posts, soft JPEG edges), read into walls,
# doors, maybe windows and rooms; then the wand's steps, the check on the map, the question, Use
# these, Undo and Cancel. The two pictures Gemini made are read too where they are (not in the repo).
# godot --headless --path . -s res://tests/map_colours_check.gd -- OUT_DIR
extends SceneTree

const C := preload("res://core/map_colours.gd")
const Walls := preload("res://core/walls.gd")
const MapView := preload("res://ui/map_view.gd")
const DmStrip := preload("res://ui/dm_strip.gd")
const TableNet := preload("res://core/table_net.gd")
const Themes := preload("res://ui/themes.gd")
const MPh := preload("res://core/map_photo.gd")
const REAL := "/home/brad/.local/share/dndabove-work/annart/"
const PX := 50  # the drawn picture's pixels a square
const R := Color(1, 0, 0)
const G := Color(0, 1, 0)
const B := Color(0, 0, 1)

var failed := 0
var img: Image

func ok(name: String, cond: bool, got = null) -> void:
	print(("PASS " if cond else "FAIL ") + name + ("" if cond else "  got: " + str(got)))
	if not cond:
		failed += 1

func tap(c: Control) -> void:
	for down in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = down
		c.gui_input.emit(ev)

func _frames(n := 3) -> void:
	for i in n:
		await process_frame

func rect(x0: float, y0: float, x1: float, y1: float, col: Color) -> void:
	img.fill_rect(Rect2i(int(x0 * PX), int(y0 * PX), int((x1 - x0) * PX), int((y1 - y0) * PX)), col)

# A level or upright line, w squares thick, its middle a bit off the grid's (as Gemini's were).
func line(a: Vector2, b: Vector2, w := 0.42, col := R) -> void:
	var off := Vector2(0.08, -0.07)
	var lo := a.min(b) + off - Vector2(w, w) / 2.0
	var hi := a.max(b) + off + Vector2(w, w) / 2.0
	rect(lo.x, lo.y, hi.x, hi.y, col)

# Two rooms side by side with a door, a corridor under them, a round nook, a cave drawn thin, and rock
# closed in between: 24 × 16 squares.
func draw_copy() -> void:
	img = Image.create(24 * PX, 16 * PX, false, Image.FORMAT_RGB8)
	rect(2, 2, 8, 7, Color.WHITE)
	rect(8, 2, 14, 7, Color.WHITE)
	rect(2, 10, 14, 12, Color.WHITE)
	for y in range(0, 4 * PX):
		for x in range(0, 5 * PX):
			var d := Vector2(x, y).distance_to(Vector2(2 * PX, 2.0 * PX)) / PX
			if d < 1.5:
				img.set_pixel(14 * PX + x - 2 * PX, int(2.5 * PX) + y, Color.WHITE if d < 1.1 or x < 2 * PX else R)
	for l in [[Vector2(2, 2), Vector2(14, 2)], [Vector2(2, 7), Vector2(14, 7)], [Vector2(2, 2), Vector2(2, 12)], [Vector2(8, 2), Vector2(8, 7)],
			[Vector2(14, 2), Vector2(14, 3)], [Vector2(14, 6), Vector2(14, 12)], [Vector2(2, 10), Vector2(14, 10)], [Vector2(2, 12), Vector2(14, 12)]]:
		line(l[0], l[1])
	for p in [Vector2(2, 2), Vector2(8, 2), Vector2(14, 2), Vector2(2, 7), Vector2(14, 7), Vector2(2, 12), Vector2(14, 12)]:
		rect(p.x - 0.26, p.y - 0.36, p.x + 0.42, p.y + 0.3, R)  # corner posts, wider than the walls
	# The door's leaf is drawn thinner than the wall, as Gemini drew them.
	rect(7.7, 4, 8.5, 5, Color.WHITE)
	line(Vector2(8, 4.0), Vector2(8, 5.0), 0.14, G)
	line(Vector2(4, 2), Vector2(5, 2), 0.42, B)
	# The cave: a thin wandering line round some floor.
	var cave := [Vector2(17, 3), Vector2(20, 2.4), Vector2(22.3, 4.1), Vector2(21.7, 8), Vector2(19, 9.3), Vector2(16.6, 7), Vector2(17, 3)]
	for y in range(2 * PX, 10 * PX):
		for x in range(16 * PX, 23 * PX):
			if Geometry2D.is_point_in_polygon(Vector2(x, y) / PX, PackedVector2Array(cave)):
				img.set_pixel(x, y, Color.WHITE)
	for i in cave.size() - 1:
		for s in 400:
			var q: Vector2 = cave[i].lerp(cave[i + 1], s / 400.0)
			rect(q.x - 0.06, q.y - 0.06, q.x + 0.06, q.y + 0.06, R)

func at(list: Array, k: String, a: Vector2, b: Vector2, tol := 0.12) -> bool:
	for w in list:
		var p: Vector2 = w.a if w.a is Vector2 else Walls.a_of(w)
		var q: Vector2 = w.b if w.b is Vector2 else Walls.b_of(w)
		if w.k == k and ((p.distance_to(a) <= tol and q.distance_to(b) <= tol) or (p.distance_to(b) <= tol and q.distance_to(a) <= tol)):
			return true
	return false

# How much of the traced walls' length has a read wall within a quarter of a square.
func found(traced: Array, got: Array) -> float:
	var hit := 0
	var all := 0
	for w in traced:
		var a := Walls.a_of(w)
		var b := Walls.b_of(w)
		var n := maxi(1, int(a.distance_to(b) * 10))
		for i in n:
			var p := a.lerp(b, (i + 0.5) / n)
			all += 1
			for x in got:
				if Geometry2D.get_closest_point_to_segment(p, Walls.a_of(x), Walls.b_of(x)).distance_to(p) <= 0.25:
					hit += 1
					break
	return hit / float(maxi(1, all))

func _initialize() -> void:
	var out: String = OS.get_cmdline_user_args()[0]
	var grid := {"x": 0.0, "y": 0.0, "w": 1.0 / 24.0, "h": 1.0 / 16.0, "across": 24, "down": 16, "feet": 5}

	# ---- 1. colours, by hue ----
	ok("1. exact and drifted colours", C.kind_of(255, 0, 0) == C.RED and C.kind_of(214, 48, 40) == C.RED and C.kind_of(40, 200, 70) == C.GREEN and C.kind_of(30, 60, 220) == C.BLUE)
	ok("1. white, black and greys", C.kind_of(255, 255, 255) == C.WHITE and C.kind_of(228, 226, 220) == C.WHITE and C.kind_of(0, 0, 0) == C.BLACK and C.kind_of(40, 38, 45) == C.BLACK)

	# ---- 2. the drawn copy, through JPEG as the AIs save it ----
	draw_copy()
	var jpg := img.save_jpg_to_buffer(0.85)
	var pic: Image = load("res://ui/wall_copy.gd").picture(jpg)
	ok("2. a JPEG by its bytes, whatever its name", pic != null and pic.get_width() == 24 * PX)
	ok("2. not a picture: none", load("res://ui/wall_copy.gd").picture("hello there, no picture".to_utf8_buffer()) == null)
	var rd := C.read(pic, grid, 1.5)
	ok("2. read, no complaint", rd.error == "" and rd.warn == "", [rd.error, rd.warn])
	var ps: Array = rd.pieces
	var ends := ps.filter(func(p): return not p.thin).map(func(p): return [p.k, p.a, p.b])
	ok("2. the door, on the wall's grid line", at(ps, "door", Vector2(8, 4), Vector2(8, 5), 0.25) and ps.filter(func(p): return p.k == "door").size() == 1, ends)
	ok("2. the window is a maybe", ps.filter(func(p): return p.as == "maybe" and p.k == "window").size() == 1, ends)
	ok("2. straight walls snap to the grid", at(ps, "wall", Vector2(2, 10), Vector2(14, 10)) and at(ps, "wall", Vector2(2, 7), Vector2(2, 10)) and at(ps, "wall", Vector2(8, 2), Vector2(8, 4), 0.25), ends)
	ok("2. the cave's line is thin, the built walls aren't", ps.any(func(p): return p.thin) and ps.all(func(p): return p.thin == (minf(p.a.x, p.b.x) > 15.9)), ps.filter(func(p): return p.thin != (minf(p.a.x, p.b.x) > 15.9)))
	ok("2. the round nook stays round: corners off the grid", ps.any(func(p): return not p.thin and p.a.x > 14.6 and p.a.x < 15.9), ends)
	var all: Dictionary = C.result(rd, true)
	var built: Dictionary = C.result(rd, false)
	ok("2. rooms: two, the corridor and the cave; the rock between isn't one", all.rooms.size() == 4 and built.rooms.size() == 3, [all.rooms.size(), built.rooms.size()])
	ok("2. a room for a point in each, none in the rock", Walls.room_at(built.rooms, Vector2(5, 4)) >= 0 and Walls.room_at(built.rooms, Vector2(11, 4)) >= 0 and Walls.room_at(built.rooms, Vector2(6, 11)) >= 0 and Walls.room_at(built.rooms, Vector2(6, 8.5)) < 0)
	ok("2. the maybe window is wall until told", built.walls.all(func(w): return w.k != "window") and Walls.line_blocked(built.walls, Vector2(4.5, 1), Vector2(4.5, 3)))
	ok("2. no gap: only the door leads from room to room", not Walls.region(built.walls, Vector2i(5, 4), 24, 16).is_empty() and not Walls.region(built.walls, Vector2i(5, 4), 24, 16).has(Vector2i(10, 4)))
	ok("2. the app keeps them all as they are", Walls.clean(built.walls).size() == built.walls.size() and Walls.clean_rooms(built.rooms).size() == built.rooms.size())

	# ---- 3. rooms already there keep their id, revealed and look ----
	var was := [{"id": "rmOld", "pts": [[2, 2], [8, 2], [8, 7], [2, 7]], "shown": true, "wall_tex": "brick"}]
	var again: Dictionary = C.result(rd, false, was)
	var kept: Array = again.rooms.filter(func(r): return r.id == "rmOld")
	ok("3. the same room keeps its id, revealed, its look", kept.size() == 1 and kept[0].shown == true and kept[0].get("wall_tex", "") == "brick", again.rooms.map(func(r): return r.id))

	# ---- 4. a grid that starts inside the picture (a photo's edge), pictures that aren't copies ----
	var g2 := {"x": 2.0 / 24.0, "y": 1.0 / 16.0, "w": 1.0 / 24.0, "h": 1.0 / 16.0, "across": 22, "down": 15}
	ok("4. the grid's own start counts", at(C.read(pic, g2, 1.5).pieces, "wall", Vector2(0, 9), Vector2(12, 9)))
	var art := Image.create(300, 200, false, Image.FORMAT_RGB8)
	for y in 200:
		for x in 300:
			art.set_pixel(x, y, Color(0.35 + 0.2 * sin(x * 0.3), 0.3 + 0.1 * cos(y * 0.2), 0.25))
	ok("4. the map's own art: says so", C.read(art, grid).error.contains("doesn't look like a colour copy"), C.read(art, grid).error)
	ok("4. no picture, no grid: says so", C.read(null, grid).error != "" and C.read(pic, {}).error != "")
	ok("4. another shape: a warning, still read", C.read(pic, grid, 1.2).warn != "" and C.read(pic, grid, 1.2).error == "")
	ok("4. the prompt names the five colours", ["#FF0000", "#00FF00", "#0000FF", "#FFFFFF", "#000000"].all(func(c): return C.PROMPT.contains(c)))

	# ---- 4b. a straight wall halfway between two grid lines, other walls ending on it (the user's Tavern) ----
	img = Image.create(24 * PX, 16 * PX, false, Image.FORMAT_RGB8)
	rect(2, 2, 20, 14, Color.WHITE)
	for l in [[Vector2(2, 2), Vector2(20, 2)], [Vector2(2, 14), Vector2(20, 14)], [Vector2(2, 2), Vector2(2, 14)], [Vector2(20, 2), Vector2(20, 14)]]:
		line(l[0], l[1])
	rect(9.45, 2, 9.75, 9, R)  # one wall, its middle at 9.6, then 9.72: each half would go its own way
	rect(9.57, 9, 9.87, 14, R)
	rect(9.6, 8.8, 20, 9.2, R)
	rect(9.4, 10, 9.9, 11.2, Color.WHITE)
	rect(9.65, 10, 9.79, 11.2, G)
	# A fence on the outside: thin, with posts as thick as the walls.
	rect(20, 11.95, 23.05, 12.05, R)
	rect(22.95, 4, 23.05, 12, R)
	for y in [5.0, 7.0, 9.0]:
		rect(22.8, y, 23.2, y + 0.8, R)
	var tav := C.read(img, grid)
	var mid: Array = tav.pieces.filter(func(p): return minf(p.a.x, p.b.x) > 8.5 and maxf(p.a.x, p.b.x) < 11.0)
	ok("4b. the wall is one straight line, its door too", mid.size() >= 3 and mid.all(func(p): return p.a.x == mid[0].a.x and p.b.x == mid[0].a.x) and mid.any(func(p): return p.k == "door"), mid.map(func(p): return [p.k, p.a, p.b]))
	ok("4b. with the thin lines off no post is left standing", C.result(tav, false).walls.all(func(w): return maxf(Walls.a_of(w).x, Walls.b_of(w).x) <= 21.0), C.result(tav, false).walls.filter(func(w): return maxf(Walls.a_of(w).x, Walls.b_of(w).x) > 21.0))
	ok("4b. with them on the fence is there", C.result(tav, true).walls.any(func(w): return maxf(Walls.a_of(w).x, Walls.b_of(w).x) > 22.0))

	# ---- 5. the wand on the DM's map ----
	art.resize(24 * PX, 16 * PX)
	art.save_png(out.path_join("ann.png"))
	var rec := {"map": out.path_join("ann.png"), "grid": grid, "tokens": [], "walls": [Walls.make(Vector2(1, 1), Vector2(3, 1))], "rooms": [], "fog": false, "light": "day"}
	var ch := {"id": "dm", "kind": "dm", "identity": {"name": "Beastly"}, "maps": [rec]}
	var mv = MapView.new().setup(ch, Themes.get_theme("obsidian"))
	mv.size = Vector2(1280, 800)
	root.add_child(mv)
	await _frames(4)
	if mv.walls_edit == null:
		DmStrip.toggle(mv)
	await _frames()
	var st = mv.walls_edit
	ok("5. the wand is on the strip", st.find_child("ToolCopy", true, false) != null)
	st.pick("copy")
	await _frames()
	ok("5. the two steps, no check yet", st.find_child("CopySteps", true, false) != null and not st.copy_check())
	st.copy.save_to(out.path_join("saved"))
	ok("5. the map's picture saved as it is, its ending added", FileAccess.get_file_as_bytes(out.path_join("saved.png")) == FileAccess.get_file_as_bytes(rec.map))
	await st.copy.take(art)
	await _frames()
	ok("5. a wrong picture: said on the card, nothing up", not st.copy_check() and str(st.copy.find_child("CopySay", true, false).text).contains("colour copy"))
	await st.copy.take(pic)
	await _frames()
	ok("5. the copy read: the check is up, the steps gone", st.copy_check() and is_instance_valid(st._fog_bar) and st.find_child("CopyUse", true, false) != null and not is_instance_valid(st.copy._card))
	ok("5. nothing kept yet", rec.walls.size() == 1 and rec.rooms.is_empty())
	ok("5. few thin lines or many: here the cave is off or on by its share", mv.get_meta("wall_copy").thin == (rd.thin_share <= st.copy.THIN_MOST), rd.thin_share)
	mv.get_meta("wall_copy").thin = true
	st.copy._count()
	st._fog_bar_show()
	tap(st.find_child("CopyThin", true, false))
	await _frames()
	ok("5. caves and bridges off: three rooms", st.copy._res.rooms.size() == 3 and st.copy._res.walls.all(func(w): return maxf(Walls.a_of(w).x, Walls.b_of(w).x) < 16.0))

	mv.size = Vector2(390, 844)
	await _frames(6)
	var bar: Control = st._fog_bar
	ok("5. a phone turned upright: the bar still fits on the screen", bar.position.x >= 0.0 and bar.position.x + bar.size.x <= mv.size.x and bar.position.y + bar.size.y <= mv.size.y, [bar.position, bar.size])
	mv.size = Vector2(1280, 800)
	await _frames(6)

	# ---- 6. "What is this?" ----
	var win: Dictionary = mv.get_meta("wall_copy").rd.pieces.filter(func(p): return p.k == "window")[0]
	st.tap(mv._sq_px((win.a + win.b) / 2.0) + Vector2(3, 3))
	await _frames()
	ok("6. a tap on the ? asks", mv.find_child("CopyAsk", true, false) != null)
	tap(mv.find_child("CopyIs_window", true, false))
	await _frames()
	ok("6. Window: it is one, none left to ask", st.copy._res.walls.filter(func(w): return w.k == "window").size() == 1 and st.copy.maybes().is_empty() and st.find_child("CopyMaybes", true, false) == null)
	st.tap(mv._sq_px(Vector2(8, 4.5)))
	await _frames()
	tap(mv.find_child("CopyIs_open", true, false))
	await _frames()
	ok("6. a door taken away: a gap to walk through, the two rooms stay two", not st.copy._res.walls.any(func(w): return w.k == "door") and st.copy._res.rooms.size() == 3 and not Walls.line_blocked(st.copy._res.walls, Vector2(7, 4.5), Vector2(9, 4.5)))
	st.tap(mv._sq_px(Vector2(8, 4.5)))
	await _frames()
	tap(mv.find_child("CopyIs_door", true, false))
	await _frames()
	st.tap(mv._sq_px(Vector2(8, 10)))
	await _frames()
	ok("6. a long wall: only kept or taken away", mv.find_child("CopyIs_open", true, false) != null and mv.find_child("CopyIs_door", true, false) == null)
	mv._close_pop()
	win.as = "maybe"
	st.copy.next()
	await _frames()
	tap(mv.find_child("CopyIs_wall", true, false))
	await _frames()
	ok("6. going through them: the last answered, the card closes", mv.find_child("CopyAsk", true, false) == null or mv.find_child("CopyAsk", true, false).is_queued_for_deletion())

	# ---- 7. another tool and back, the strip closed and out again: still there ----
	st.pick("box")
	await _frames()
	ok("7. Box picked: the map's own walls again", not st.copy_check() and not is_instance_valid(st._fog_bar))
	DmStrip.toggle(mv)
	await _frames()
	DmStrip.toggle(mv)
	await _frames()
	st = mv.walls_edit
	st.pick("copy")
	await _frames()
	ok("7. back at the wand: the check as it was left", st.copy_check() and st.copy._res.rooms.size() == 3)

	# ---- 7b. the map drawn again (a player moved): the strip stays, its tool and Undo too ----
	mv.refresh()
	await _frames()
	ok("7b. a refresh: the same strip, the check still up", is_instance_valid(st) and mv.walls_edit == st and mv.get_node_or_null("DmStrip") == st and st.copy_check())
	st.pick("box")
	st._push()
	mv.refresh()
	await _frames()
	ok("7b. with its tool and its Undo", is_instance_valid(st) and st.tool == "box" and st._undo.size() == 1)
	st._undo.clear()
	st.pick("copy")
	var other := {"map": out.path_join("ann2.png"), "grid": grid, "tokens": [], "walls": [], "rooms": []}
	art.save_png(other.map)
	ch.maps.append(other)
	mv._which = MPh.map_file(other)
	mv.refresh()
	await _frames()
	ok("7b. another map: put away (its Undo isn't that map's)", not is_instance_valid(st) and mv.get_node_or_null("DmStrip") == null)
	mv._which = MPh.map_file(rec)
	mv.refresh()
	DmStrip.toggle(mv)
	await _frames()
	st = mv.walls_edit
	st.pick("copy")
	await _frames()
	ok("7b. back on this map: the check is still there", st.copy_check())
	st.copy.take(pic)
	DmStrip.toggle(mv)  # closed while it reads: no error, no crash
	await create_timer(1.5).timeout
	DmStrip.toggle(mv)
	await _frames()
	st = mv.walls_edit
	st.pick("copy")
	await _frames()

	# ---- 8. Use these, Undo, Cancel ----
	var saves := [0]
	mv.on_save = func(): saves[0] += 1
	st.copy.use()
	await _frames()
	ok("8. Use these: on the map, saved, the tool off", rec.walls.size() > 10 and rec.rooms.size() == 3 and saves[0] >= 1 and st.tool == "" and not mv.has_meta("wall_copy"), [rec.walls.size(), rec.rooms.size(), saves[0], st.tool])
	st.undo()
	ok("8. one Undo: the walls from before", rec.walls.size() == 1 and rec.rooms.is_empty())
	st.pick("copy")
	await st.copy.take(pic)
	await _frames()
	st.copy.cancel()
	await _frames()
	ok("8. Cancel: nothing changed, nothing left", rec.walls.size() == 1 and not mv.has_meta("wall_copy") and st.tool == "")

	# ---- 9. not in the middle of a fight on this map (its rooms are the fight's) ----
	var net = TableNet.get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.role = "host"
	net.ch = ch
	net.shared_file = MPh.map_file(rec)
	net.fight = {"on": true, "order": [{"id": "x", "name": "X"}], "cur": "x", "turn": 0, "round": 1}
	st.pick("copy")
	await st.copy.take(pic)
	st.copy.use()
	await _frames()
	ok("9. a fight on this map: not put down, still waiting", net.in_fight() and rec.walls.size() == 1 and mv.has_meta("wall_copy"), [net.in_fight(), rec.walls.size()])
	net.fight = {}
	net.role = ""

	# ---- 10. Gemini's own two (2026-12-21), where they are ----
	for t in [["undead-colour-copy.jpeg", 40, 30, "traced.json", 0.97, 22, 17], ["house-colour-copy.jpeg", 36, 27, "house-traced.json", 0.96, 5, 5]]:
		if not FileAccess.file_exists(REAL + t[0]):
			print("SKIP 10. %s isn't here" % t[0])
			continue
		var j = JSON.parse_string(FileAccess.get_file_as_string(REAL + t[3]))
		var rg := {"x": 0.0, "y": 0.0, "w": 1.0 / t[1], "h": 1.0 / t[2], "across": t[1], "down": t[2]}
		var real := C.read(Image.load_from_file(REAL + t[0]), rg, 4.0 / 3.0)
		var got: Dictionary = C.result(real, true, j.rooms)
		var share := found(j.walls, got.walls)
		ok("10. %s: the traced walls found, every door, the maybes" % t[0], share >= t[4] and got.walls.filter(func(w): return w.k == "door").size() == t[5] and real.pieces.filter(func(p): return p.as == "maybe").size() == t[6], [share, got.walls.filter(func(w): return w.k == "door").size()])
	# The user's Tavern (2026-12-21) on every grid size: no bent wall, no fence post left, all 14 windows and 10 doors.
	if FileAccess.file_exists(REAL + "tavern-colour-copy.jpeg"):
		var pub := Image.load_from_file(REAL + "tavern-colour-copy.jpeg")
		var odd := []
		for n in [28, 30, 37, 40, 43, 44, 46, 54, 59]:
			var tr := C.read(pub, {"x": 0.0, "y": 0.0, "w": 1.0 / n, "h": 4.0 / 3.0 / n, "across": n, "down": roundi(n * 0.75)}, 4.0 / 3.0)
			var tg: Dictionary = C.result(tr, false)
			var bent: bool = tr.pieces.any(func(p): return not p.thin and p.a.distance_to(p.b) > 0.3 and minf(absf(p.a.x - p.b.x), absf(p.a.y - p.b.y)) > 0.001)
			var post: bool = tg.walls.any(func(w): return w.k == "wall" and minf(Walls.a_of(w).y, Walls.b_of(w).y) > n * 0.4 and maxf(Walls.a_of(w).y, Walls.b_of(w).y) < n * 0.7 and Walls.a_of(w).x > n * 0.94)
			if bent or post or tg.rooms.size() != 9 or tr.pieces.filter(func(p): return p.k == "door").size() != 10 or tr.pieces.filter(func(p): return p.as == "maybe").size() != 14:
				odd.append([n, bent, post, tg.rooms.size()])
		ok("10. the Tavern on nine grid sizes: straight, no posts left, every door and window", odd.is_empty(), odd)
	print("map_colours_check: %d failed" % failed)
	quit(1 if failed else 0)
