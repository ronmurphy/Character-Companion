# Automated check for the separate 3D tabletop battlemap renderer (ui/map_view_3d.gd) and its
# themed 2D <-> 3D view switcher on ui/map_view.gd (2026-12-18):
#   1. 2D default untouched; ViewChip & ViewPopover switch cleanly across 2D, 3D Iso, 3D Table, 1st.
#   2. Standees vs Pucks; Cutaway / Low / Full / Off walls sampled from the map floor colors,
#      with dynamic camera-facing cutaway lowering front walls so tokens behind stay tappable.
#   3. DM-controlled fog of war & vision parity (MapShade): hidden rooms hide both monsters and
#      unseen back walls from players in 3D while keeping them visible (dimmed) to the DM;
#      revealing a room brings both into view.
#   4. Mouse & screen-tap interaction in 3D: raycast floor projection, token drag-to-move,
#      two-finger touch pinch/twist, 1st-person look/walk & mini room-compass, DM door toggle
#      and player DoorCard.
#   5. 3D SpellFx spatial shaders, persistent aura_ring, area_place aiming, and Godot 4.8 Trail3D
#      attack/spell ribbons (ranged arrow, 3-dart Magic Missile, melee arc, fireball bead).
extends SceneTree

const K := preload("res://ui/kit.gd")
const Walls := preload("res://core/walls.gd")
const Fight := preload("res://core/fight.gd")
const MapView3D := preload("res://ui/map_view_3d.gd")

var fails := 0
var passes := 0

func eq(what: String, got, want) -> void:
	if got == want:
		passes += 1
		print("PASS ", what)
	else:
		fails += 1
		print("FAIL ", what, ": got ", got, ", want ", want)

func ok(what: String, cond: bool, detail := "") -> void:
	if cond:
		passes += 1
		print("PASS ", what)
	else:
		fails += 1
		print("FAIL ", what, (": " + detail) if detail != "" else "")

func frames(n := 3) -> void:
	for _k in n:
		await process_frame

func _press(c: Control) -> void:
	var at := c.get_global_rect().get_center()
	for down in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = down
		ev.global_position = at
		ev.position = c.size * 0.5
		c.gui_input.emit(ev)

func _mouse_tap(v3: Control, p: Vector2) -> void:
	for down in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = down
		ev.position = p
		ev.global_position = p
		v3._on_gui_input(ev)

func _mouse_drag(v3: Control, from: Vector2, to: Vector2, steps := 8) -> void:
	var down := InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_LEFT
	down.pressed = true
	down.position = from
	down.global_position = from
	v3._on_gui_input(down)
	var prev := from
	for i in range(1, steps + 1):
		var cur := from.lerp(to, float(i) / float(steps))
		var mm := InputEventMouseMotion.new()
		mm.button_mask = MOUSE_BUTTON_MASK_LEFT
		mm.position = cur
		mm.global_position = cur
		mm.relative = cur - prev
		v3._on_gui_input(mm)
		prev = cur
	var up := InputEventMouseButton.new()
	up.button_index = MOUSE_BUTTON_LEFT
	up.pressed = false
	up.position = to
	up.global_position = to
	v3._on_gui_input(up)

func _count_trails(n: Node) -> int:
	var total := 1 if n.get_class() == "Trail3D" else 0
	for c in n.get_children():
		total += _count_trails(c)
	return total

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var dir: String = args[0] if args.size() > 0 else "/tmp"
	load("res://ui/map_view_3d.gd").CFG_PATH = dir.path_join("view_prefs.cfg")
	OS.low_processor_usage_mode = false
	K.S = 1.0
	create_timer(90.0).timeout.connect(func():
		print("FAIL timed out in map_3d_check")
		quit(2))

	# Paint a two-room dungeon floor image with distinct warm sandstone on the west room and
	# cool slate stone on the east room so map-sampled wall tinting can be verified too.
	var img := Image.create(800, 480, false, Image.FORMAT_RGB8)
	img.fill_rect(Rect2i(0, 0, 400, 480), Color(0.56, 0.43, 0.30))
	img.fill_rect(Rect2i(400, 0, 400, 480), Color(0.28, 0.38, 0.50))
	var map_path := dir.path_join("table-3d-map.png")
	img.save_png(map_path)

	# Room 0 (west, shown): x 2..10, y 2..8. Room 1 (east, hidden): x 10..18, y 2..8.
	# Dividing wall at x=10 with a closed door from (10,4) to (10,6) and a barred window (10,2)->(10,3).
	var walls := [
		{"k": "wall", "a": [2, 2], "b": [10, 2]},
		{"k": "wall", "a": [2, 8], "b": [10, 8]},
		{"k": "wall", "a": [2, 2], "b": [2, 8]},
		{"k": "window", "a": [10, 2], "b": [10, 3]},
		{"k": "wall", "a": [10, 3], "b": [10, 4]},
		{"k": "door", "a": [10, 4], "b": [10, 6], "open": false},
		{"k": "wall", "a": [10, 6], "b": [10, 8]},
		{"k": "wall", "a": [10, 2], "b": [18, 2]},
		{"k": "wall", "a": [10, 8], "b": [18, 8]},
		{"k": "wall", "a": [18, 2], "b": [18, 8]},
	]
	var rooms := [
		{"pts": [[2, 2], [10, 2], [10, 8], [2, 8]], "shown": true},
		{"pts": [[10, 2], [18, 2], [18, 8], [10, 8]], "shown": false},
	]
	var rec := {
		"map": map_path,
		"table": true,
		"fog": true,
		"light": "dark",
		"grid": {"x": 0.0, "y": 0.0, "w": 1.0 / 20.0, "h": 1.0 / 12.0, "across": 20, "down": 12, "feet": 5},
		"walls": walls,
		"rooms": rooms,
		"lights": [{"k": "torch", "at": [5.5, 5.0]}, {"k": "torch", "at": [14.5, 5.0]}],
		"tokens": [
			{"id": "p1", "name": "Eri", "me": true, "owner": "dev-eri", "color": "#4fb36b", "c": 5, "r": 5, "hp": 24, "hp_max": 28, "vision": {"dark": 60}},
			{"id": "g1", "name": "Goblin 1", "art": "goblin", "c": 7, "r": 5, "hp": 7, "hp_max": 7},
			{"id": "g2", "name": "Ogre Boss", "art": "ogre", "size": "L", "c": 14, "r": 4, "hp": 59, "hp_max": 59},
		],
	}

	var ch_dm := {"kind": "dm", "identity": {"name": "Morrow"}, "maps": [rec]}
	var net = load("res://core/table_net.gd").get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.role = "host"
	net.ch = ch_dm
	net.shared_file = load("res://core/map_photo.gd").map_file(rec)
	net.peers[99] = {"state": "in", "device": "dev-eri", "name": "Eri", "char": "", "out": []}

	var t: Dictionary = load("res://ui/themes.gd").get_theme("obsidian")
	var vp := SubViewport.new()
	vp.size = Vector2i(1280, 760)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)

	var mv = load("res://ui/map_view.gd").new().setup(ch_dm, t)
	vp.add_child(mv)
	mv.size = Vector2(vp.size)
	await frames(4)

	# 1. Default 2D renderer untouched, ViewChip on top bar, ViewPopover switches 2D <-> 3D modes.
	eq("starts in classic 2D mode by default", [mv.view_mode(), mv.is_3d(), mv._canvas.visible], ["2d", false, true])
	var view_chip: Control = mv._bar.find_child("ViewChip", true, false)
	ok("ViewChip exists on top map bar", view_chip != null)
	_press(view_chip)
	await frames(2)
	var pop: Control = mv._pop_node.find_child("ViewPopover", true, false) if is_instance_valid(mv._pop_node) else null
	ok("tapping ViewChip opens themed ViewPopover", pop != null)
	var iso_btn: Control = pop.find_child("ViewMode_iso", true, false)
	_press(iso_btn)
	await frames(4)

	var v3 = mv._view3d
	eq("switched to 3D Iso: 2D canvas hidden, MapView3D visible", [mv.view_mode(), mv.is_3d(), mv._canvas.visible, v3.visible], ["iso", true, false, true])
	ok("floor mesh uses loaded map texture", v3._floor_mi != null and v3._floor_mi.visible and mv._tex != null)
	# The UI audit #14 (the user's pick B, 2026-12-20): in 3D the round Fit stays at the map's edge,
	# over the 3D view (+ and − hide: the camera pad has its own); a tap frames the whole map.
	var zfit: Control = mv.find_child("ZoomFit", true, false)
	var zin: Control = mv.find_child("ZoomIn", true, false)
	ok("UI audit #14: in 3D the round Fit shows, over the 3D view; + and − hide", zfit != null and zfit.is_visible_in_tree() and zin != null and not zin.is_visible_in_tree()
		and mv._zoom_box.get_index() > v3.get_index())
	v3.cam_dist = 66.0
	if zfit != null:
		_press(zfit)
	await frames(2)
	ok("UI audit #14: …its tap frames the whole map in 3D", v3.cam_dist < 60.0, str(v3.cam_dist))
	# The floor in tiles, so each gets only the torch lights that reach it (Christmas, 2026-12-19:
	# one plane held 3D Iso at 45 fps): more than one, one material, together the whole map, their
	# picture's coordinates running on from tile to tile (tests/render_floor_tiles.gd compares the look).
	var tiles: Array = v3._floor_mi.get_children() if v3._floor_mi != null else []
	var fb: Rect2 = v3._map_bounds_sq()
	var all_aabb := AABB()
	var uv_ok := true
	var mats := {}
	for ti in tiles.size():
		var tmi := tiles[ti] as MeshInstance3D
		if tmi == null:
			uv_ok = false
			continue
		mats[tmi.material_override] = true
		var ab: AABB = tmi.global_transform * tmi.mesh.get_aabb()
		all_aabb = ab if ti == 0 else all_aabb.merge(ab)
		var arr: Array = tmi.mesh.surface_get_arrays(0)
		var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var us: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV]
		for k in vs.size():
			var want := Vector2((vs[k].x - fb.position.x) / fb.size.x, (vs[k].z - fb.position.y) / fb.size.y)
			if us[k].distance_to(want) > 0.0001:
				uv_ok = false
	ok("the floor in tiles (%d), one material" % tiles.size(), tiles.size() > 1 and mats.size() == 1)
	ok("the tiles cover the map, the picture running on across them", uv_ok and Vector2(all_aabb.position.x, all_aabb.position.z).is_equal_approx(fb.position) and Vector2(all_aabb.end.x, all_aabb.end.z).is_equal_approx(fb.end), "%s vs %s" % [all_aabb, fb])
	ok("CamPad3D shown in 3D Iso, RoomCompass3D only in 1st-person", is_instance_valid(v3._cam_pad) and not is_instance_valid(v3._compass_card))

	# Verify projection round-trip (world XZ -> screen -> floor XZ).
	var test_world := Vector3(5.5, 0.0, 5.5)
	var scr_pt: Vector2 = v3.world_to_screen(test_world)
	var back_xz: Vector2 = v3.screen_to_floor(scr_pt, 0.0)
	ok("3D raycast floor round-trip within 0.03 squares", back_xz.distance_to(Vector2(5.5, 5.5)) < 0.03, str(back_xz))

	# Panning follows the finger (the user's tablet test, 2026-12-18: up and down were flipped): a
	# drag up on empty floor moves a floor point up the screen, a drag right moves it right.
	var cam_kept: Vector3 = v3.cam_focus
	v3._drag_token = -1
	v3._held = false
	v3._moved = true
	var y0: float = v3.world_to_screen(test_world).y
	v3._pointer_move(scr_pt + Vector2(0, -40), Vector2(0, -40))
	var y1: float = v3.world_to_screen(test_world).y
	var x0: float = v3.world_to_screen(test_world).x
	v3._pointer_move(scr_pt + Vector2(40, -40), Vector2(40, 0))
	var x1: float = v3.world_to_screen(test_world).x
	ok("dragging the 3D table up moves it up, dragging right moves it right", y1 < y0 - 10.0 and x1 > x0 + 10.0, "y %s -> %s, x %s -> %s" % [y0, y1, x0, x1])
	v3._moved = false
	v3.cam_focus = cam_kept
	v3._apply_camera()

	# 2. Token styles (Standees vs Pucks) & Wall styles (Cutaway vs Full vs Low vs Off) + map color sampling.
	var tint_west: Color = v3._sample_wall_tint(Vector2(2, 2), Vector2(8, 2))
	var tint_east: Color = v3._sample_wall_tint(Vector2(12, 2), Vector2(18, 2))
	ok("wall masonry color is sampled from the map floor image (warm west vs cool east)", tint_west.r > tint_west.b and tint_east.b > tint_east.r)

	eq("DM sees all 3 tokens in 3D (including Ogre in hidden east room)", v3._token_nodes.size(), 3)
	v3.set_tokens_mode("pucks")
	await frames(2)
	eq("switched tokens to 3D Pucks", [v3.token_style, v3._token_nodes.size()], ["pucks", 3])
	v3.set_tokens_mode("standees")
	await frames(2)
	eq("switched tokens back to billboard Standees", [v3.token_style, v3._token_nodes.size()], ["standees", 3])

	# Cutaway lowers south/front wall (y=8) when camera looks from +Z toward -Z, while north/back wall (y=2) stays full,
	# keeping scale.y == 1.0 and floor-anchored triplanar UVs so bricks and timber beams never vertically squash!
	v3.set_walls_mode("cutaway")
	v3.cam_yaw = 0.0
	v3._apply_camera()
	await frames(2)
	var front_h := 2.0
	var back_h := 0.0
	var front_scale_y := 0.0
	var front_uv_anchored := false
	for e in v3._wall_entries:
		if e.kind == "wall" and is_instance_valid(e.scale_node):
			if absf((e.mid as Vector2).y - 8.0) < 0.05 and (e.mid as Vector2).x < 10.0:
				front_h = float(e.get("cur_h", 1.42))
				front_scale_y = (e.scale_node as Node3D).scale.y
				var s0: Dictionary = (e.get("slabs", []) as Array)[0]
				var bm0 := s0.get("bm") as BoxMesh
				var mat0 := s0.get("mat") as StandardMaterial3D
				front_uv_anchored = is_equal_approx(bm0.size.y, front_h) and is_equal_approx(mat0.uv1_offset.y, front_h * 0.5 * 0.65)
			elif absf((e.mid as Vector2).y - 2.0) < 0.05 and (e.mid as Vector2).x < 10.0:
				back_h = float(e.get("cur_h", 0.0))
	ok("cutaway wall mode lowers camera-facing south wall mesh at 1:1 UV scale (scale.y == 1.0) while keeping north wall full height",
		front_h < 0.55 and back_h > 1.35 and is_equal_approx(front_scale_y, 1.0) and front_uv_anchored,
		"front_h=%s back_h=%s sy=%s uv=%s" % [front_h, back_h, front_scale_y, front_uv_anchored])

	v3.rotate_by(180.0)
	await frames(2)
	var front_after := 0.0
	var back_after := 2.0
	for e in v3._wall_entries:
		if e.kind == "wall" and is_instance_valid(e.scale_node):
			if absf((e.mid as Vector2).y - 8.0) < 0.05 and (e.mid as Vector2).x < 10.0:
				front_after = float(e.get("cur_h", 0.0))
			elif absf((e.mid as Vector2).y - 2.0) < 0.05 and (e.mid as Vector2).x < 10.0:
				back_after = float(e.get("cur_h", 2.0))
	ok("rotating camera 180 deg flips which walls cut away", front_after > 1.35 and back_after < 0.55, "south=%s north=%s" % [front_after, back_after])
	v3.rotate_by(-180.0)
	await frames(2)

	v3.set_walls_mode("off")
	await frames(2)
	eq("WallStyle Off clears supplemental 3D walls", v3._wall_entries.size(), 0)
	v3.set_walls_mode("cutaway")
	await frames(2)
	ok("WallStyle Cutaway restores 3D walls, door and window", v3._wall_entries.size() >= 9)

	# 3. DM door tap toggles door open/shut in 3D!
	var door_scr: Vector2 = v3.world_to_screen(Vector3(10.0, 0.55, 5.0))
	eq("3D door raycast picks dividing door (index 5)", v3.pick_door_at(door_scr), 5)
	_mouse_tap(v3, door_scr)
	await frames(2)
	eq("DM tapping 3D door swings it open", walls[5].get("open", false), true)
	_mouse_tap(v3, door_scr)
	await frames(2)
	eq("DM tapping open 3D door closes it again", walls[5].get("open", false), false)

	# 4. Player fog-of-war parity in 3D: unseen monsters AND unseen back walls are hidden from players!
	var rec_player: Dictionary = rec.duplicate(true)
	var ch_player := {"kind": "pc", "identity": {"name": "Eri"}, "maps": [rec_player]}
	net.role = "guest"
	net.ch = ch_player
	net.shared_file = load("res://core/map_photo.gd").map_file(rec_player)
	var mv_p = load("res://ui/map_view.gd").new().setup(ch_player, t)
	vp.add_child(mv_p)
	mv_p.size = Vector2(vp.size)
	mv_p.set_view_mode("orbit")
	await frames(5)

	var v3_p = mv_p._view3d
	eq("player in 3D Orbit sees Eri + Goblin in room 0, NOT Ogre in unrevealed room 1", [mv_p._fog_hides(2), v3_p._token_nodes.has("2|g2"), v3_p._token_nodes.size()], [true, false, 2])
	var ogre_scr: Vector2 = v3_p.world_to_screen(Vector3(15.0, 0.5, 5.0))
	eq("player cannot tap/pick hidden Ogre through fog in 3D", v3_p.pick_token_at(ogre_scr), -1)

	var east_back_walls := 0
	for e in v3_p._wall_entries:
		if (e.mid as Vector2).x > 11.0:
			east_back_walls += 1
	eq("unrevealed room's back walls are not extruded on player's 3D screen (no layout spoilers)", east_back_walls, 0)
	ok("spatial MapShade fog & light overlays active on player's 3D floor", v3_p._fog_mi != null and v3_p._fog_mi.visible)
	# The clouds' noise from a texture (ui/fx/fog.gdshader; Christmas, 2026-12-19): the 3D fog gets it too.
	ok("the 3D fog has the clouds' noise texture", v3_p._fog_mat.get_shader_parameter("noise_tex") == load("res://ui/fx/map_shade.gd").noise_tex())

	# Also verify daytime room-fog ("light": "day") never leaks unrevealed room's outer perimeter walls!
	rec_player["light"] = "day"
	mv_p.walls_saved()
	v3_p.mark_dirty()
	await frames(3)
	var east_day_walls := 0
	for e in v3_p._wall_entries:
		if (e.mid as Vector2).x > 11.0:
			east_day_walls += 1
	eq("daytime room-fog also hides unrevealed room's outer perimeter walls in 3D", east_day_walls, 0)
	# Verify an unbroken 16-square wall (2,2)->(18,2) spanning BOTH revealed room 0 and unrevealed room 1
	# clips flush at the T-junction (x <= 10.5) on a player's screen with zero overhang into room 1!
	var saved_walls: Array = rec_player.walls.duplicate(true)
	rec_player["walls"] = [
		{"k": "wall", "a": [2, 2], "b": [18, 2]},
		{"k": "door", "a": [10, 4], "b": [10, 6], "open": false},
		{"k": "wall", "a": [10, 2], "b": [10, 4]},
		{"k": "wall", "a": [10, 6], "b": [10, 8]},
	]
	rec_player["light"] = "day"
	mv_p.walls_saved()
	v3_p.mark_dirty()
	await frames(3)
	var overhang_spans := 0
	for sp in v3_p._visible_wall_spans(rec_player, rec_player.walls[0]):
		if (sp[0] as Vector2).x > 10.5 or (sp[1] as Vector2).x > 10.5:
			overhang_spans += 1
	eq("unbroken shared wall (2,2)->(18,2) clips flush at fog boundary (x<=10) with zero overhang", overhang_spans, 0)
	rec_player["walls"] = saved_walls
	rec_player["light"] = "dark"
	mv_p.walls_saved()
	v3_p.mark_dirty()
	await frames(3)

	# Player tapping the seen closed door opens DoorCard!
	var p_door_scr: Vector2 = v3_p.world_to_screen(Vector3(10.0, 0.55, 5.0))
	_mouse_tap(v3_p, p_door_scr)
	await frames(2)
	ok("player tapping seen 3D door opens DoorCard popover", is_instance_valid(mv_p._pop_node) and mv_p._pop_node.get_child_count() > 0)
	mv_p._close_pop()

	# DM reveals room 1 and opens the door -> Ogre and east room walls appear on player's 3D screen!
	rec_player.walls[5]["open"] = true
	Walls.reveal(rec_player, 1, true)
	mv_p.walls_saved()
	v3_p.mark_dirty()
	await frames(4)
	var east_walls_after := 0
	for e in v3_p._wall_entries:
		if (e.mid as Vector2).x > 11.0:
			east_walls_after += 1
	ok("revealing room 1 + opening door makes Ogre and east walls appear in player's 3D view", v3_p._token_nodes.has("2|g2") and east_walls_after >= 2)

	# 5. Mouse drag-to-move a token on the 3D floor + two-finger touch pinch & twist + 1st-person walk!
	var eri_from: Vector2 = v3_p.world_to_screen(Vector3(5.5, 0.25, 5.5))
	var eri_to: Vector2 = v3_p.world_to_screen(Vector3(5.5, 0.0, 3.5))
	eq("pick_token_at finds Eri's standee before drag", v3_p.pick_token_at(eri_from), 0)
	_mouse_drag(v3_p, eri_from, eri_to)
	await frames(3)
	eq("dragging Eri across 3D floor moves her token to (5, 3)", [int(rec_player.tokens[0].c), int(rec_player.tokens[0].r)], [5, 3])

	# Two-finger screen pinch & twist!
	var dist_before: float = v3_p.cam_dist
	var yaw_before: float = v3_p.cam_yaw
	for idx in [0, 1]:
		var st := InputEventScreenTouch.new()
		st.index = idx
		st.pressed = true
		st.position = Vector2(500 + idx * 120, 380)
		v3_p._on_gui_input(st)
	var sd0 := InputEventScreenDrag.new()
	sd0.index = 0
	sd0.position = Vector2(450, 340)
	v3_p._on_gui_input(sd0)
	var sd1 := InputEventScreenDrag.new()
	sd1.index = 1
	sd1.position = Vector2(690, 430)
	v3_p._on_gui_input(sd1)
	for idx in [0, 1]:
		var st_up := InputEventScreenTouch.new()
		st_up.index = idx
		st_up.pressed = false
		st_up.position = Vector2(500, 380)
		v3_p._on_gui_input(st_up)
	ok("two-finger touch pinch zooms and twist rotates 3D camera", v3_p.cam_dist < dist_before and absf(v3_p.cam_yaw - yaw_before) > 0.02)
	# A twist turns the map with the fingers, not against them (the user, 2026-12-19, on Christmas and
	# the phone: "if i move my finger that is supposed to rotate the map to the left, the map rotates to
	# the right"; a mouse's right-button drag was right). One finger held, the other turned round it
	# clockwise on the screen: a point of the floor turns clockwise round the middle of the view too.
	var pivot := Vector2(600, 380)
	var floor_mid := Vector3(v3_p.cam_focus.x, 0.0, v3_p.cam_focus.z)
	var floor_pt := floor_mid + Vector3(2.0, 0.0, 0.0)
	var pt_ang := func() -> float:
		var d: Vector2 = v3_p.world_to_screen(floor_pt) - v3_p.world_to_screen(floor_mid)
		return atan2(d.y, d.x)
	var map_ang0: float = pt_ang.call()
	for idx in [0, 1]:
		var tw := InputEventScreenTouch.new()
		tw.index = idx
		tw.pressed = true
		tw.position = pivot + Vector2(150.0 * idx, 0.0)
		v3_p._on_gui_input(tw)
	for step in range(1, 7):
		var tdrag := InputEventScreenDrag.new()
		tdrag.index = 1
		tdrag.position = pivot + Vector2.from_angle(0.05 * step) * 150.0
		v3_p._on_gui_input(tdrag)
	for idx in [0, 1]:
		var tw_up := InputEventScreenTouch.new()
		tw_up.index = idx
		tw_up.pressed = false
		tw_up.position = pivot
		v3_p._on_gui_input(tw_up)
	var map_turn := wrapf(pt_ang.call() - map_ang0, -PI, PI)
	ok("a two-finger twist turns the map the way the fingers turn (fingers +0.30, map %+.2f)" % map_turn, map_turn > 0.1)

	# Switch player to First-Person ("fps")!
	mv_p.set_view_mode("fps")
	await frames(4)
	eq("First-Person mode active with RoomCompass3D & CamPad3D", [mv_p.view_mode(), is_instance_valid(v3_p._compass_card), is_instance_valid(v3_p._cam_pad)], ["fps", true, true])
	# The room compass asks only the walls that reach its circle whether they're seen (Christmas,
	# 2026-12-19: asking every wall of a 100-room map on each frame the camera turned held 1st person
	# at 28 fps). A wall far off the circle, then the compass drawn.
	rec_player.walls.append({"k": "wall", "a": [60, 60], "b": [62, 60]})
	v3_p.mark_dirty()
	await frames(3)
	v3_p._compass_draw.queue_redraw()
	await frames(2)
	var near_n := 0
	var focus_c := Vector2(v3_p.cam_focus.x, v3_p.cam_focus.z)
	for w in rec_player.walls:
		if Geometry2D.get_closest_point_to_segment(focus_c, Walls.a_of(w), Walls.b_of(w)).distance_to(focus_c) <= 6.5:
			near_n += 1
	ok("the room compass asks only the walls near it (%d of %d, %d near)" % [v3_p.compass_checked, rec_player.walls.size(), near_n],
		v3_p.compass_checked > 0 and v3_p.compass_checked <= near_n and near_n < rec_player.walls.size())
	rec_player.walls.pop_back()
	v3_p.mark_dirty()
	await frames(3)
	eq("First-Person hides player's own upright standee body so camera view isn't blocked", (v3_p._token_nodes["0|p1"].body as Node3D).visible, false)
	v3_p.fps_yaw = 0.0  # facing +Z (south, from r=3 -> r=4)
	v3_p._apply_camera()
	v3_p._fps_step(1)
	await frames(3)
	eq("First-Person ▲ Step walks Eri 1 square forward to (5, 4) and moves eye focus", [int(rec_player.tokens[0].c), int(rec_player.tokens[0].r), roundi(v3_p.cam_focus.z - 0.5)], [5, 4, 4])
	# Verify taller 1st-person walls (WALL_H_FPS) & doorway lintel badge occlusion adjustment!
	v3_p.fps_yaw = deg_to_rad(90.0)  # looking east through open door (10,4..6) at Ogre (15, 5)
	v3_p._apply_camera()
	var adj_open: float = v3_p._fps_adjust_badge_y(rec_player, Vector2(11.5, 5.0), 2.36)
	rec_player.walls[5]["open"] = false
	var adj_shut: float = v3_p._fps_adjust_badge_y(rec_player, Vector2(11.5, 5.0), 2.36)
	rec_player.walls[5]["open"] = true
	ok("1st-person badge lowers under open doorway lintel and hides behind closed door", adj_open > 0.4 and adj_open < 2.1 and adj_shut < 0.0, "open=%s shut=%s" % [adj_open, adj_shut])
	# First person walks, it doesn't place (the user's tablet test, 2026-12-18: walked through walls):
	# from (9, 6) a step east crosses the wall (10,6)-(10,8), though (10, 6) is 3 steps round by the
	# open door, which the 2D drag's check allowed.
	rec_player.tokens[0]["c"] = 9
	rec_player.tokens[0]["r"] = 6
	v3_p.fps_yaw = deg_to_rad(90.0)
	v3_p._apply_camera()
	v3_p._fps_step(1)
	await frames(2)
	eq("player's 1st-person step into a wall stays put, even when the square is reachable round by a door", [int(rec_player.tokens[0].c), int(rec_player.tokens[0].r)], [9, 6])

	mv_p.queue_free()
	await frames(2)

	# Restore DM table state and test 3D SpellFx, aura_ring, area_place, and Trail3D AttackFx!
	net.role = "host"
	net.ch = ch_dm
	net.shared_file = load("res://core/map_photo.gd").map_file(rec)
	net.peers[99] = {"state": "in", "device": "dev-eri", "name": "Eri", "char": "", "out": []}
	mv.set_view_mode("iso")
	await frames(3)

	# 6. 3D SpellFx burst + Trail3D bead + persistent aura_ring + 3D area_place + Trail3D AttackFx!
	var now_s := Time.get_unix_time_from_system()
	net.combat_log.append_array([
		{"id": "fx-fb", "k": "area", "at": now_s, "t": now_s, "fx": "fire_ball", "dt": "fire", "shape": "sphere", "feet": 20, "mx": 8.0, "my": 5.0, "fc": 5.5, "fr": 5.5},
		{"id": "fx-bow", "k": "fx", "fx": "attack", "at": now_s, "t": now_s, "from_id": "p1", "to_id": "g2", "attack": "Longbow", "type": "piercing", "how": "hit"},
		{"id": "fx-mm", "k": "fx", "fx": "attack", "at": now_s, "t": now_s, "from_id": "p1", "to_id": "g2", "attack": "Magic Missile", "type": "force", "spell": true, "how": "hit"},
		{"id": "fx-sw", "k": "fx", "fx": "attack", "at": now_s, "t": now_s, "from_id": "p1", "to_id": "g1", "attack": "Longsword", "type": "slashing", "how": "hit"},
		{"id": "fx-aur", "k": "fx", "at": now_s, "t": now_s, "dev": "dev-eri", "auras": [{"name": "Spirit Guardians", "feet": 15, "dt": "radiant", "kind": "spirits"}]},
	])
	rec.tokens[0]["me"] = false  # as seen on DM's table from Eri's peer device
	mv._area_landed()
	v3.mark_dirty()
	await frames(3)

	ok("3D SpellFx creates spatial shader burst + arcing bead", v3._burst_nodes.size() == 1)
	ok("persistent aura_ring creates 3D spatial shader plane around caster", v3._aura_nodes.size() == 1)
	var trail_count := _count_trails(v3._fx_root)
	ok("Godot 4.8 Trail3D ribbons created for spell bead, arrow, 3 Magic Missile darts & sword swing (>= 6 Trail3D nodes)", trail_count >= 6, "trail_count=%d" % trail_count)

	# 3D area_place aiming!
	var ap = load("res://ui/area_place.gd").new()
	ap.mv = mv
	ap.t = t
	ap.spec = {"title": "Burning Hands", "shape": "cone", "size": 15, "caster": Vector2(5.5, 5.5)}
	mv.add_child(ap)
	ap._start()
	await frames(3)
	ok("3D area_place projects aiming template meshes onto 3D floor", mv.area_place != null and v3._targets_root.get_child_count() >= 2)
	var aim_to: Vector2 = v3.world_to_screen(Vector3(8.5, 0.0, 5.5))
	_mouse_tap(v3, aim_to)
	await frames(2)
	ap._finish({"cancel": true})
	await frames(1)

	# Fight!'s room picker on the 3D table (the laptop's log, 2026-12-21 20:01: "Nonexistent function
	# '_far' in base 'Control (fight_pick.gd)'", three times: no room lit, no ticks, no aims drawn).
	mv.set_view_mode("orbit")
	await frames(3)
	for i in rooms.size():
		rec.rooms[i]["id"] = "room%d" % i
	mv._fight_pick()
	var fp = mv.area_place
	await frames(3)
	var on_floor := func(nm: String) -> int: return v3._targets_root.find_children(nm + "*", "", true, false).filter(func(x): return not x.is_queued_for_deletion()).size()
	eq("Fight! in 3D: both rooms outlined, none lit yet", [fp != null and fp.has_method("look_3d"), on_floor.call("PickLine"), on_floor.call("PickFill")], [true, 2, 0])
	_mouse_tap(v3, v3.world_to_screen(Vector3(3.5, 0.0, 3.5)))
	await frames(3)
	var ticked: Array = fp.picked.keys()
	ticked.sort()
	eq("a tap in the west room: it's lit, Eri and the goblin ticked", [str(fp.e.room), on_floor.call("PickFill"), ticked], ["room0", 1, ["g1", "p1"]])
	var gob: int = mv._token_index("g1")
	var head: Vector2 = v3.world_to_screen(Vector3(7.5, 0.55, 5.5))
	if v3.pick_token_at(head) == gob:
		_mouse_tap(v3, head)
	await frames(2)
	eq("a tap on the goblin's figure takes it out", fp.picked.keys(), ["p1"])
	fp._whole_map()
	await frames(2)
	eq("Whole map, from its bar: no room lit, everyone ticked", [on_floor.call("PickFill"), fp.picked.size()], [0, 3])
	fp._finish()
	await frames(2)
	eq("the picker gone: nothing of it left on the floor", [on_floor.call("PickLine"), on_floor.call("PickFill"), mv.area_place], [0, 0, null])
	# The DM's card closed while a player's sheet changes (the laptop's log, 18:46: "Left operand of
	# 'is' is a previously freed instance"): the card is on_floor again, no error.
	mv._sel = gob
	mv.card_state["g1"] = {"target": "", "target_dev": "dev-eri", "lines": [], "typing": -1}
	var gone_l := Label.new()
	mv.set_meta("target_label", gone_l)
	gone_l.free()
	mv._net_sheets_changed()
	ok("a closed card's target line: the card is made again", not mv.has_meta("target_label") or is_instance_valid(mv.get_meta("target_label")))
	mv._sel = -1
	mv._show_token_bar()
	for i in rooms.size():
		rec.rooms[i].erase("id")
	mv.set_view_mode("iso")
	await frames(3)

	# First person as the DM: a step into a wall stays put too (walking isn't placing), and so does
	# the free camera when there's no token to look from.
	mv.set_view_mode("fps")
	await frames(2)
	var eri_was := Vector2i(int(rec.tokens[0].c), int(rec.tokens[0].r))
	mv._sel = 0
	rec.tokens[0]["c"] = 9
	rec.tokens[0]["r"] = 6
	v3.fps_yaw = deg_to_rad(90.0)
	v3._fps_step(1)
	await frames(1)
	var dm_at := Vector2i(int(rec.tokens[0].c), int(rec.tokens[0].r))
	var kept_toks: Array = rec.tokens
	rec["tokens"] = []
	mv._sel = -1
	v3.cam_focus = Vector3(9.5, 0.0, 6.5)
	v3._fps_step(1)
	var cam_x: float = v3.cam_focus.x
	v3.cam_focus = Vector3(5.5, 0.0, 5.5)
	v3._fps_step(1)
	var cam_x_free: float = v3.cam_focus.x
	rec["tokens"] = kept_toks
	rec.tokens[0]["c"] = eri_was.x
	rec.tokens[0]["r"] = eri_was.y
	eq("DM's 1st-person step and free camera are stopped by walls; an open step still moves", [dm_at, is_equal_approx(cam_x, 9.5), is_equal_approx(cam_x_free, 6.5)], [Vector2i(9, 6), true, true])
	mv.set_view_mode("iso")
	await frames(2)

	# Door pictures aren't stretched (the user's test, 2026-12-18: planks too wide, the grate showing
	# only part of its bars): each side of a leaf is a flat quad showing the whole picture, repeated
	# once per ~0.8 square, so the 2-square door (10,4)-(10,6) shows it twice across; no BoxMesh
	# carries a door picture (a BoxMesh gives each face a sixth of it).
	v3.set_walls_mode("full")
	await frames(2)
	var door_faces: Array = v3._walls_root.find_children("DoorFace*", "MeshInstance3D", true, false)
	var boxed_door_pic := false
	for mi in v3._walls_root.find_children("*", "MeshInstance3D", true, false):
		var dmat := (mi as MeshInstance3D).material_override as StandardMaterial3D
		if dmat != null and dmat.albedo_texture != null and (mi as MeshInstance3D).mesh is BoxMesh:
			for did in ["oak", "iron", "rustic", "grate", "secret"]:
				if dmat.albedo_texture == load("res://ui/textures_3d.gd").door_tex(did):
					boxed_door_pic = true
	var door_look := ""
	for de in v3._wall_entries:
		if str(de.get("kind", "")) == "door":
			door_look = str(de.get("door_look", ""))
	var want_faces := 1 if door_look == "grate" else 2  # a grate is one see-through quad
	var face_ok := door_faces.size() == want_faces and door_faces.all(func(f): return (f as MeshInstance3D).mesh is QuadMesh)
	var u_rep: float = ((door_faces[0] as MeshInstance3D).material_override as StandardMaterial3D).uv1_scale.x if door_faces.size() else 0.0
	ok("3D door leaves show their picture on flat quads, repeated across a 2-square door, never on a BoxMesh", face_ok and is_equal_approx(u_rep, 2.0) and not boxed_door_pic, "look=%s faces=%d u=%s boxed=%s" % [door_look, door_faces.size(), u_rep, boxed_door_pic])
	v3.set_walls_mode("cutaway")
	await frames(2)

	# 7. Verify all remaining downside fixes:
	# (a) DM Fog tool stays in 3D & clamps Reveal/Hide pills clear of DmStrip; wall-drawing tools auto-switch to 2D!
	load("res://ui/dm_strip.gd").toggle(mv)
	mv.walls_edit.pick("fog")
	await frames(2)
	eq("picking Fog tool on DmStrip stays in 3D mode", mv.view_mode(), "iso")
	mv.walls_edit.pick("box")
	await frames(2)
	eq("picking Box room drawing tool on DmStrip auto-switches to 2D for drawing", mv.view_mode(), "2d")
	load("res://ui/dm_strip.gd").toggle(mv)
	mv.set_view_mode("iso")
	await frames(2)

	# (b) No-walls hint in ViewPopover when map has no drawn walls yet!
	var kept_walls: Array = rec.walls.duplicate(true)
	rec["walls"] = []
	mv._view_pop()
	await frames(2)
	var pop_labels: Array = mv._pop_node.find_children("*", "Label", true, false).map(func(l): return l.text)
	ok("ViewPopover shows plain-words hint when no walls are drawn on map yet", pop_labels.any(func(s): return str(s).contains("No walls drawn on this map yet")), str(pop_labels))
	mv._close_pop()
	rec["walls"] = kept_walls

	# (c) Covered-page pause & adaptive GPU frame-budget scaling!
	v3._frame_ema = 0.032
	v3._update_gpu_budget(0.032, true)
	var low_scale: float = v3._vp.scaling_3d_scale
	v3._frame_ema = 0.012
	v3._update_gpu_budget(0.012, false)
	var full_scale: float = v3._vp.scaling_3d_scale
	ok("adaptive GPU budget lowers 3D viewport scale under heavy frame time and restores 1.0 when idle", low_scale < 0.9 and is_equal_approx(full_scale, 1.0))
	var fake_page := Control.new()
	fake_page.name = "LootPage"
	mv.add_child(fake_page)
	v3._process(0.016)
	eq("full-screen LootPage pauses 3D SubViewport updates", [v3._is_covered_by_page(), v3._vp.render_target_update_mode], [true, SubViewport.UPDATE_DISABLED])
	fake_page.free()

	# (d) Narrow 412px phone: ViewChip overflows into •••. Since the UI audit's odd controls
	# (2026-12-20) the hold menu is about the square, with no 2D/3D row: View is in •••.
	mv.size = Vector2(412, 760)
	mv._rebuild_bar()
	await frames(2)
	load("res://ui/map_menu.gd").open(mv, Vector2(200, 300))
	await frames(2)
	var menu_labels: Array = mv._pop_node.find_children("*", "Label", true, false).map(func(l): return l.text)
	ok("narrow 412px phone: the hold menu has no 2D/3D row", not menu_labels.any(func(s): return str(s).contains("2D map view") or str(s).contains("3D tabletop view")), str(menu_labels))
	mv._close_pop()
	await frames(1)
	var dots: Array = mv._bar.find_children("*", "Label", true, false).filter(func(l): return l.text == "•••")
	ok("narrow 412px phone: View isn't on the bar, ••• is", mv._bar.find_child("ViewChip", true, false) == null and dots.size() == 1)
	if dots.size() == 1:
		_press(dots[0].get_parent().get_parent())
		await frames(2)
		var more_labels: Array = mv._pop_node.find_children("*", "Label", true, false).map(func(l): return l.text) if is_instance_valid(mv._pop_node) else []
		ok("narrow 412px phone: ••• has View", more_labels.has("View"), str(more_labels))
	mv._close_pop()
	mv.size = Vector2(vp.size)
	mv._rebuild_bar()

	# 8. Built-in 3D wall & door art (`ui/textures_3d.gd`), white-map fallback, ViewPopover defaults,
	#    MapMenu per-wall/room/door overrides, spoiler-safe Secret Stone door & 2D DmStrip preset chip!
	var Textures3D := load("res://ui/textures_3d.gd")
	Textures3D.ensure_built()
	var grate_img: Image = Textures3D.door_tex("grate").get_image()
	ok("all 7 wall & 5 door clean-room 256x256 textures built; Iron Portcullis has see-through alpha gaps",
		Textures3D.wall_tex("tavern").get_width() == 256 and grate_img.get_pixel(5, 50).a > 0.9 and grate_img.get_pixel(25, 50).a < 0.05)

	# Smart auto fallback: colored sandstone floor samples map tint, while plain white/parchment falls back to Stone!
	var colored_fb: bool = v3._needs_stone_fallback(Vector2(2, 2), Vector2(8, 2))
	var saved_map_img: Image = v3._map_img
	var white_img := Image.create(64, 64, false, Image.FORMAT_RGB8)
	white_img.fill(Color(0.95, 0.93, 0.89))
	v3._map_img = white_img
	var white_fb: bool = v3._needs_stone_fallback(Vector2(2, 2), Vector2(8, 2))
	v3._map_img = saved_map_img
	eq("Auto wall texture samples colored maps and falls back to Stone on white/parchment maps", [colored_fb, white_fb], [false, true])

	# ViewPopover DM map-wide default wall & door swatches:
	mv.set_view_mode("iso")
	await frames(2)
	mv._view_pop()
	await frames(2)
	var mw_brick: Control = mv._pop_node.find_child("MapWallTex_brick", true, false)
	var md_iron: Control = mv._pop_node.find_child("MapDoorTex_iron", true, false)
	ok("DM ViewPopover includes map-wide wall & door swatch grids", mw_brick != null and md_iron != null)
	_press(mw_brick)
	await frames(2)
	md_iron = mv._pop_node.find_child("MapDoorTex_iron", true, false)
	_press(md_iron)
	await frames(2)
	mv._close_pop()
	eq("ViewPopover swatches set map default wall_tex and door_tex", [Walls.wall_tex(rec), Walls.door_tex(rec)], ["brick", "iron"])

	# Empty floor square center does NOT show WallTexBox, while holding a 3D wall face opens WallTexBox + ApplyRoomTex!
	rec.rooms[0]["id"] = "rm_west"
	rec.walls[0]["room"] = "rm_west"
	rec.walls[1]["room"] = "rm_west"
	rec.walls[2]["room"] = "rm_west"
	load("res://ui/map_menu.gd").open(mv, mv._sq_px(Vector2(5.5, 5.5)))
	await frames(2)
	eq("empty square center MapMenu omits WallTexBox", mv._pop_node.find_child("WallTexBox", true, false) == null, true)
	mv._close_pop()

	var wall_face_scr: Vector2 = v3.world_to_screen(Vector3(6.0, 0.75, 2.0))
	ok("3D pick_wall_at hits north wall face at mid-height", v3.pick_wall_at(wall_face_scr) == 0, "got=%d" % v3.pick_wall_at(wall_face_scr))
	v3._open_menu_at_3d(wall_face_scr)
	await frames(2)
	var seg_tav: Control = mv._pop_node.find_child("SegWallTex_tavern", true, false)
	ok("holding 3D wall opens MapMenu with WallTexBox swatches", seg_tav != null)
	_press(seg_tav)
	await frames(2)
	eq("wall swatch overrides single wall segment texture", Walls.seg_tex(rec.walls[0]), "tavern")
	v3._open_menu_at_3d(wall_face_scr)
	await frames(2)
	var apply_rm: Control = mv._pop_node.find_child("ApplyRoomTex", true, false)
	ok("room wall MapMenu offers 1-tap Apply to all walls of this room", apply_rm != null)
	_press(apply_rm)
	await frames(2)
	eq("ApplyRoomTex tags every wall of that room and preserves through Walls.clean",
		[Walls.seg_tex(rec.walls[0]), Walls.seg_tex(rec.walls[1]), Walls.seg_tex(Walls.clean(rec.walls)[2])], ["tavern", "tavern", "tavern"])

	# Secret Stone door spoiler protection on player's 3D view:
	var door_scr_dm: Vector2 = v3.world_to_screen(Vector3(10.0, 0.7, 5.0))
	v3._open_menu_at_3d(door_scr_dm)
	await frames(2)
	var seg_sec: Control = mv._pop_node.find_child("SegDoorTex_secret", true, false)
	ok("holding 3D door opens MapMenu with DoorTexBox swatches", seg_sec != null)
	_press(seg_sec)
	await frames(2)
	rec.walls[5]["open"] = false
	v3.mark_dirty()
	await frames(2)
	var dm_sees_secret: bool = v3._door_boxes.size() == 1
	# Check player guest view of closed Secret Stone door:
	var rec_sec := rec.duplicate(true)
	rec_sec.tokens[0]["me"] = true
	net.role = "guest"
	net.dm = "dev-dm"
	var ch_sec := {"id": "char-eri", "identity": {"name": "Eri"}, "maps": [rec_sec]}
	var mv_sec = load("res://ui/map_view.gd").new().setup(ch_sec, t)
	vp.add_child(mv_sec)
	mv_sec.size = Vector2(vp.size)
	mv_sec.set_view_mode("iso")
	await frames(3)
	var v3_sec: Control = mv_sec._view3d
	var player_closed_doors: int = v3_sec._door_boxes.size()
	rec_sec.walls[5]["open"] = true
	v3_sec.mark_dirty()
	await frames(2)
	var player_open_doors: int = v3_sec._door_boxes.size()
	mv_sec.queue_free()
	await frames(1)
	net.role = "host"
	net.dm = ""
	net.ch = ch_dm
	eq("closed Secret Stone door stays tappable for DM but disguised as flush wall for players until opened",
		[dm_sees_secret, player_closed_doors, player_open_doors], [true, 0, 1])

	# The UI audit's #15 (pick B, 2026-12-20): Tools draws in 2D, where no 3D look shows, so it has no
	# look chip; a room drawn takes the map's look. A door cut into a room's marble walls (its hold
	# menu's Apply to the room, or an older map's) keeps both halves marble.
	mv.set_view_mode("2d")
	await frames(2)
	load("res://ui/dm_strip.gd").toggle(mv)
	mv.walls_edit.pick("box")
	await frames(2)
	ok("UI audit #15: Tools' Box tool: no 3D look chip", mv.walls_edit.find_child("WallArtToggle", true, false) == null and mv.walls_edit.find_child("WallArtBar", true, false) == null)
	mv.walls_edit._room(Walls.box_pts(Vector2(2, 9), Vector2(6, 11)))
	var new_rm_id := str(rec.rooms[-1].id)
	var drawn: Array = rec.walls.filter(func(w): return str(w.get("room", "")) == new_rm_id)
	ok("UI audit #15: a room drawn in Tools takes the map's look", drawn.size() == 4 and drawn.all(func(w): return Walls.seg_tex(w) == "") and Walls.room_wall_tex(rec.rooms[-1]) == "")
	for w in drawn:
		w["tex"] = "marble"
	var marble_walls: Array = rec.walls.filter(func(w): return str(w.get("room", "")) == new_rm_id and Walls.seg_tex(w) == "marble")
	Walls.put_door(rec.walls, PackedVector2Array([Vector2(4.0, 11.0)]), "door", true, "grate")
	var split_marble: Array = rec.walls.filter(func(w): return str(w.get("room", "")) == new_rm_id and str(w.get("k", "")) == "wall" and Walls.seg_tex(w) == "marble")
	var split_grate: Array = rec.walls.filter(func(w): return str(w.get("room", "")) == new_rm_id and str(w.get("k", "")) == "door" and Walls.seg_tex(w) == "grate")
	eq("a Grate door cut into Marble walls: both halves stay Marble",
		[marble_walls.size(), split_marble.size(), split_grate.size()], [4, 5, 1])
	load("res://ui/dm_strip.gd").toggle(mv)
	mv.set_view_mode("iso")
	await frames(2)

	# Two-sided shared room-dividing walls + spoiler-free fog face culling + single-segment solo override:
	rec.rooms[0]["id"] = "rm_west"
	rec.rooms[1]["id"] = "rm_east"
	rec.rooms[1]["shown"] = true
	mv.set_room_wall_tex("rm_west", "tavern")
	mv.set_room_wall_tex("rm_east", "cavern")
	await frames(2)
	eq("Walls.clean_rooms preserves room wall_tex over network sync",
		[Walls.room_wall_tex(Walls.clean_rooms(rec.rooms)[0]), Walls.room_wall_tex(Walls.clean_rooms(rec.rooms)[1])],
		["tavern", "cavern"])
	var div_slabs: Array = []
	var outer_slab_count := 0
	for e in v3._wall_entries:
		if e.kind == "wall":
			var m2: Vector2 = e.mid
			if is_equal_approx(m2.x, 10.0) and m2.y > 6.0 and m2.y < 8.0:
				div_slabs = e.get("slabs", [])
			elif is_equal_approx(m2.x, 2.0) and m2.y > 2.0 and m2.y < 8.0:
				outer_slab_count = (e.get("slabs", []) as Array).size()
	# Segment (10,6)->(10,8) has dir2 = (0,1), so local +Z = (-1,0) points West (tavern) and -Z = (+1,0) points East (cavern)!
	eq("shared wall between Timber west room and Cavern east room renders two back-to-back face slabs while outer wall uses one",
		[div_slabs.size(), str(div_slabs[0].get("tex_id", "")) if div_slabs.size() == 2 else "", str(div_slabs[1].get("tex_id", "")) if div_slabs.size() == 2 else "", outer_slab_count],
		[2, "tavern", "cavern", 1])

	# Explicit per-segment override ("solo") overrides both faces of that segment:
	mv.set_segment_tex(6, "brick")
	await frames(2)
	var solo_slabs := 0
	var solo_tex := ""
	for e in v3._wall_entries:
		if int(e.get("idx", -1)) == 6 and e.kind == "wall":
			var sl: Array = e.get("slabs", [])
			solo_slabs = sl.size()
			if sl.size() >= 1:
				solo_tex = str(sl[0].get("tex_id", ""))
	eq("single-segment override on dividing wall applies solo texture to whole wall", [solo_slabs, solo_tex], [1, "brick"])
	mv.set_segment_tex(6, "")
	await frames(2)

	# Closed Iron Portcullis ("grate") lets sight, torchlight, Explore fog & 1st-person badges through while still blocking walk steps:
	var port_walls := [
		{"k": "wall", "a": [0, 0], "b": [0, 4]},
		{"k": "door", "a": [2, 0], "b": [2, 4], "open": false, "tex": "oak"},
	]
	var oak_stops: bool = Walls.stops_light(port_walls[1])
	var oak_sees: bool = Walls.sees(port_walls, Rect2i(0, 1, 1, 1), Rect2i(3, 1, 1, 1), true)
	var oak_blocks: bool = Walls.blocks(port_walls, Vector2i(1, 1), Vector2i(2, 1))
	port_walls[1]["tex"] = "grate"
	var grate_stops: bool = Walls.stops_light(port_walls[1])
	var grate_sees: bool = Walls.sees(port_walls, Rect2i(0, 1, 1, 1), Rect2i(3, 1, 1, 1), true)
	var grate_blocks: bool = Walls.blocks(port_walls, Vector2i(1, 1), Vector2i(2, 1))
	var exp_rec := {
		"fog": true, "explore": true, "light": "dark",
		"grid": {"x": 0.0, "y": 0.0, "w": 0.1, "h": 0.1, "across": 10, "down": 10, "feet": 5},
		"walls": port_walls,
	}
	Walls.lift(exp_rec, [{"at": Vector2(1.5, 1.5), "eyes": 6.0}], [{"at": Vector2(1.5, 1.5), "bright": 4.0, "dim": 8.0}])
	var exp_img := Walls.fog_image(exp_rec, Vector2.ZERO, Vector2(10, 10))
	var lifted_past_grate: bool = Walls.fog_seen(exp_img, Vector2.ZERO, Vector2(10, 10), Vector2(3.5, 1.5))
	eq("closed Iron Portcullis (grate) blocks movement but lets sight, light and Explore fog pass through bars",
		[oak_stops, oak_sees, oak_blocks, grate_stops, grate_sees, grate_blocks, lifted_past_grate],
		[true, false, true, false, true, true, true])

	# 9. Android drawing, refresh-rate, OmniLight3D budget, high-DPI scale & fast standee bake checks:
	var MapView3D := load("res://ui/map_view_3d.gd")
	MapView3D.force_mobile_for_test = true
	mv._bursts.clear()
	mv._swings.clear()
	mv._points.clear()
	net.combat_log.clear()
	# The 2 s change watcher paused for these two: on a busy computer (all checks at once) it fired
	# within the frames below and woke the view (2026-12-19).
	v3._watch_timer.paused = true
	v3.mark_dirty()
	await frames(3)
	eq("idle 3D map with no active FX stops _process (0 FPS battery sleep)", v3.is_processing(), false)

	# Camera-only rotation takes fast _cam_dirty path and goes straight back to 0 FPS sleep:
	v3.rotate_by(45.0)
	var cam_only_flag: bool = (v3._cam_dirty and not v3._dirty)
	await frames(2)
	eq("camera rotation uses _cam_dirty without _dirty scene rebuild and sleeps right after", [cam_only_flag, v3.is_processing()], [true, false])
	v3._watch_timer.paused = false

	# Persistent aura steps at 12 FPS on mobile (0.083s) and rests to 0 FPS after 60s untouched:
	net.combat_log.append({"id": "fx-aur2", "k": "fx", "dev": "dev-eri", "auras": [{"name": "Spirit Guardians", "feet": 15, "dt": "radiant", "kind": "spirits"}]})
	v3.mark_dirty()
	await frames(2)
	v3._aura_last_push = v3._aura_clock
	var skip_short: bool = not v3._step_ambient_fx(0.016)
	var fire_step: bool = v3._step_ambient_fx(0.075)
	v3._last_touch_ms = Time.get_ticks_msec() - 65000
	v3._process(0.016)
	var rested_after_60s: bool = not v3.is_processing()
	net.combat_log.clear()
	eq("mobile persistent aura throttles to 12 FPS and rests to 0 FPS after 60s untouched",
		[skip_short, fire_step, rested_after_60s], [true, true, true])

	# Mobile OmniLight3D budget caps active GLES3 point lights to 3 nearest while keeping all 6 torch nodes:
	var old_lights: Array = rec.lights.duplicate(true)
	rec["lights"] = [
		{"k": "torch", "at": [3.0, 3.0]}, {"k": "torch", "at": [5.0, 5.0]}, {"k": "torch", "at": [6.0, 5.0]},
		{"k": "torch", "at": [12.0, 3.0]}, {"k": "torch", "at": [15.0, 5.0]}, {"k": "torch", "at": [17.0, 7.0]},
	]
	v3.cam_focus = Vector3(5.5, 0.0, 5.0)
	v3._wall_sig = []
	v3.mark_dirty()
	await frames(2)
	var lit_omnis := 0
	for item in v3._torch_omni_entries:
		var om := item.get("omni") as OmniLight3D
		if is_instance_valid(om) and om.visible:
			lit_omnis += 1
	eq("mobile GLES3 torch light budget keeps all 6 torches on floor while capping active OmniLight3Ds to 3 nearest",
		[v3._torch_omni_entries.size(), lit_omnis], [6, 3])
	rec["lights"] = old_lights

	# High-DPI mobile tablet (2560x1600) caps internal 3D scale while keeping native 2D HUD:
	var prev_sz: Vector2 = v3.size
	v3.size = Vector2(2560, 1600)
	var hi_dpi_scale: float = v3._base_3d_scale()
	v3.size = prev_sz

	# Fast C++ standee shape-mask baking (< 25 ms for 6 uncached standees on mobile 128x158):
	# The best of five sets of six new ones: tests/all.sh runs 14 checks at once, and one set's time was the
	# laptop's load, not the baking's (55 ms there, 20 alone, 2026-12-22).
	var sample_tex: ImageTexture = null
	var bake_ms := INF
	for go in 5:
		var t_bake0 := Time.get_ticks_usec()
		for bi in 6:
			sample_tex = MapView3D._get_standee_texture("circle" if bi % 2 == 0 else "shield", null, Color.from_hsv(float(bi) / 6.0, 0.7 - go * 0.05, 0.8), Color.GOLD, "T%d" % (go * 6 + bi), bi == 5, bi == 4)
		bake_ms = minf(bake_ms, float(Time.get_ticks_usec() - t_bake0) / 1000.0)
	ok("mobile high-DPI 3D scale cap (~0.58) and fast standee baking (< 40 ms for 6 tokens)",
		hi_dpi_scale < 0.65 and hi_dpi_scale >= 0.57 and sample_tex != null and sample_tex.get_width() == 128 and bake_ms < 40.0,
		"scale=%s w=%d bake_ms=%.2f" % [hi_dpi_scale, sample_tex.get_width() if sample_tex != null else -1, bake_ms])
	MapView3D.force_mobile_for_test = false

	# Switch cleanly back to 2D and ensure 2D canvas returns untouched!
	mv.set_view_mode("2d")
	await frames(2)
	eq("switching back to 2D restores classic 2D canvas and hides 3D viewport", [mv.view_mode(), mv.is_3d(), mv._canvas.visible, v3.visible], ["2d", false, true, false])

	# 10. Speed (game night 2026-12-18 on Christmas: Table and Iso stuttered, worse as the night went on;
	# ~/CCA-build/feedback-2026-12-18.md). (a) A cutaway rotate makes and frees no nodes once each wall
	# has been at both heights: a door or a window was rebuilt, new materials and all, every time it
	# crossed the cut. (b) The walls' fog spans are worked out again only when what they depend on
	# changes (the walls, the fog and light pictures, the players' tokens): a monster's move doesn't.
	mv.set_view_mode("iso")
	await frames(3)
	v3.set_walls_mode("cutaway")
	await frames(2)
	var ids_under := func(n: Node) -> Array:
		var out := []
		for c in n.find_children("*", "", true, false):
			out.append(c.get_instance_id())
		out.sort()
		return out
	for k in 24:  # once round: every wall at both heights
		v3.rotate_by(15.0)
		await frames(1)
	var ids0: Array = ids_under.call(v3._walls_root)
	var dw_low := 9.0
	for k in 24:
		v3.rotate_by(15.0)
		await frames(1)
		for e in v3._wall_entries:
			if str(e.kind) in ["door", "window"]:
				dw_low = minf(dw_low, float(e.get("cur_h", 9.0)))
	var ids1: Array = ids_under.call(v3._walls_root)
	eq("a cutaway rotate, round again: the door and window were cut, and no node made or freed", [dw_low < 0.6, ids0.size() > 20, ids0 == ids1], [true, true, true])
	mv.set_view_mode("2d")
	await frames(2)
	var rec_sp: Dictionary = rec.duplicate(true)
	rec_sp.tokens[0]["me"] = true
	var ch_sp := {"id": "char-eri", "identity": {"name": "Eri"}, "maps": [rec_sp]}
	net.role = "guest"
	net.dm = "dev-dm"
	net.ch = ch_sp
	net.shared_file = load("res://core/map_photo.gd").map_file(rec_sp)
	var mv_sp = load("res://ui/map_view.gd").new().setup(ch_sp, t)
	vp.add_child(mv_sp)
	mv_sp.size = Vector2(vp.size)
	mv_sp.set_view_mode("iso")
	await frames(5)
	var v3_sp = mv_sp._view3d
	var runs0: int = v3_sp.spans_runs
	rec_sp.tokens[1]["c"] = 8  # the goblin steps
	v3_sp.mark_dirty()
	await frames(3)
	var runs1: int = v3_sp.spans_runs
	rec_sp.tokens[0]["c"] = 4  # Eri steps: what she sees may change
	v3_sp.mark_dirty()
	await frames(4)
	var runs2: int = v3_sp.spans_runs
	rec_sp.walls[5]["open"] = true  # the door opens
	v3_sp.mark_dirty()
	await frames(3)
	var runs3: int = v3_sp.spans_runs
	eq("the walls' fog spans: not again for a goblin's step; again for Eri's step and an opened door", [runs0 > 0, runs1 == runs0, runs2 > runs1, runs3 > runs2], [true, true, true, true])
	mv_sp.queue_free()
	await frames(1)
	net.role = "host"
	net.dm = ""
	net.ch = ch_dm

	# 11. The walls drawn merged (game night's map: its 40 walls were ~170 draw calls a frame, and a frame
	# of 500 took Christmas's Mali-G57 ~33 ms): every shown wall, door and window piece with a solid look
	# is out of the camera's sight (layers 0) and in the merged meshes, a surface per look, as many
	# triangles as the pieces; the doorways' see-through gold lines are left as they were; a cutaway turn
	# merges again only the parts of the map whose walls changed height. How it looks, merged or not:
	# tests/render_walls_merge.gd (pixels; needs a window).
	mv.set_view_mode("iso")
	await frames(3)
	v3.set_walls_mode("cutaway")
	await frames(3)
	var solid := 0
	var solid_hidden := 0
	var tris_pieces := 0
	var clear_kept := true
	for e in v3._wall_entries:
		for mi in (e.node as Node).find_children("*", "MeshInstance3D", true, false):
			if not v3._shown_in_walls(mi):
				continue
			var mt = mi.material_override
			if mt is BaseMaterial3D and mt.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA:
				clear_kept = clear_kept and mi.layers != 0
				continue
			solid += 1
			solid_hidden += int(mi.layers == 0)
			tris_pieces += (MapView3D._piece_local(mi.mesh, mt)[0] as PackedVector3Array).size() / 3
	var tris_merged := 0
	var surfaces := 0
	for part in v3._walls_baked.get_children():
		if part.mesh != null:
			for si in part.mesh.get_surface_count():
				surfaces += 1
				tris_merged += part.mesh.surface_get_array_len(si) / 3
	eq("the walls merged: every solid piece out of sight and in the merged meshes (as many triangles), a third fewer surfaces than pieces at least (here 43 in 26: 9 parts of the map), the doorways' see-through lines as they were",
		[solid > 20, solid_hidden == solid, tris_merged == tris_pieces, surfaces * 3 < solid * 2, clear_kept], [true, true, true, true, true])
	var parts0 := {}
	for part in v3._walls_baked.get_children():
		parts0[str(part.name)] = part.mesh
	var bakes0: int = v3.bake_runs
	for k in 12:
		v3.rotate_by(7.5)
		await frames(1)
		if v3.bake_runs > bakes0:
			break
	var changed := 0
	for part in v3._walls_baked.get_children():
		changed += int(parts0.get(str(part.name)) != part.mesh)
	eq("a cutaway turn merges again only the parts of the map whose walls changed (%d of %d)" % [changed, parts0.size()], [parts0.size() > 1, v3.bake_runs > bakes0, changed >= 1, changed < parts0.size()], [true, true, true, true])
	# The texture placement written into the UVs, as Godot's triplanar places it (checked against its
	# own picture): a 1 x 0.5 x 0.2 box at 0.65 a square, from the floor; its corner (0.5, 0.25, 0.1).
	var bx := BoxMesh.new()
	bx.size = Vector3(1.0, 0.5, 0.2)
	var tm := StandardMaterial3D.new()
	tm.uv1_triplanar = true
	tm.uv1_scale = Vector3(0.58, 0.65, 0.58)
	tm.uv1_offset = Vector3(0.0, 0.1625, 0.0)
	var loc: Array = MapView3D._piece_local(bx, tm)
	var got := {}
	for i in (loc[0] as PackedVector3Array).size():
		if (loc[0][i] as Vector3).is_equal_approx(Vector3(0.5, 0.25, 0.1)):
			var nn: Vector3 = loc[1][i]
			got["top" if nn.y > 0.9 else ("front" if nn.z > 0.9 else ("side" if nn.x > 0.9 else "?"))] = (loc[2][i] as Vector2).snapped(Vector2(0.001, 0.001))
	var want_uv := {"top": Vector2(0.29, 0.058), "front": Vector2(0.29, -0.325), "side": Vector2(-0.058, -0.325)}
	ok("a wall's texture placement in its UVs: top x,z; front x,y; side -z,y", got.size() == 3 and want_uv.keys().all(func(k): return got.has(k) and (got[k] as Vector2).is_equal_approx(want_uv[k])), str(got))

	print("map_3d_check: %d passed, %d failed" % [passes, fails])
	quit(1 if fails > 0 else 0)
