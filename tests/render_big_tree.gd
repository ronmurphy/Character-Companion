# A tree that hides a token has a round window there and stays solid everywhere else, however big it is (ui/fx/map_things.gd
# SPOTS; the user, 2026-12-27: "a very large tree, like a world tree or a redwood"). Draws a meadow in 3D with a world tree, a
# redwood and a tree, each before a token, with the windows and without, as a computer and as a phone draws it. Writes
# trees-<computer|phone>.png and -solid.png to <out dir>; exits 1 when the two differ away from the tokens, or not at them.
# Needs a window (godot-offscreen.sh, HOME in /tmp):
# godot --path app -s res://tests/render_big_tree.gd -- <out dir>
extends SceneTree

const V3 := preload("res://ui/map_view_3d.gd")
const MapThings := preload("res://ui/fx/map_things.gd")

func _initialize() -> void:
	OS.low_processor_usage_mode = false
	_run.call_deferred()

func _frames(n := 4) -> void:
	for i in n:
		await process_frame

func _run() -> void:
	var out: String = OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args().size() else OS.get_user_data_dir()
	V3.CFG_PATH = out.path_join("trees-app.cfg")
	var img := Image.create(960, 720, false, Image.FORMAT_RGB8)
	img.fill(Color(0.48, 0.62, 0.30))
	img.save_png(out.path_join("trees-map.png"))
	var at := [Vector2(9.5, 7.5), Vector2(18.5, 12.5), Vector2(12.5, 14.5), Vector2(4.5, 13.5)]
	var toks := []
	for i in 4:
		toks.append({"id": "p%d" % i, "name": "P%d" % i, "owner": "dev-p%d" % i, "me": i == 0, "color": ["#4fb36b", "#d9824b", "#5b8fd9", "#c25bd9"][i], "c": int(at[i].x), "r": int(at[i].y), "hp": 20, "hp_max": 20})
	var way := Vector2(sin(deg_to_rad(35.0)), cos(deg_to_rad(35.0)))  # to the camera
	var things := []
	for t in [["world", "tree", 0, 2.5, 6.0], ["redwood", "fir", 1, 1.6, 4.0], ["small", "tree", 2, 1.2, 1.0]]:
		var p: Vector2 = at[t[2]] + way * t[3]
		things.append({"id": t[0], "k": t[1], "at": [p.x, p.y], "turn": 0, "scale": t[4]})
	var rec := {"map": out.path_join("trees-map.png"), "table": true, "fog": false, "light": "day", "walls": [], "rooms": [], "lights": [], "tokens": toks, "things": things,
		"grid": {"x": 0.0, "y": 0.0, "w": 1.0 / 24.0, "h": 1.0 / 18.0, "across": 24, "down": 18, "feet": 5}}
	var net = load("res://core/table_net.gd").get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.role = "guest"
	net.dm = "dev-dm"
	var bad := 0
	for phone in [false, true]:
		V3.force_mobile_for_test = phone
		var ch := {"id": "char-trees", "identity": {"name": "P0"}, "maps": [rec.duplicate(true)]}
		net.ch = ch
		net.shared_file = load("res://core/map_photo.gd").map_file(rec)
		var vp := SubViewport.new()
		vp.size = Vector2i(1200, 900)
		vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		root.add_child(vp)
		var mv = load("res://ui/map_view.gd").new().setup(ch, load("res://ui/themes.gd").get_theme("obsidian"))
		vp.add_child(mv)
		mv.size = Vector2(vp.size)
		await _frames()
		mv.set_view_mode("orbit")
		await _frames(6)
		var v3 = mv._view3d
		v3.cam_yaw = deg_to_rad(35.0)
		v3.cam_pitch = deg_to_rad(42.0)
		v3.mark_dirty()
		await _frames(8)
		v3._vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		await _frames()
		await RenderingServer.frame_post_draw
		var seen: Image = v3._vp.get_texture().get_image()
		var windows: Array = Array(MapThings._through)
		MapThings.through([])
		await _frames()
		await RenderingServer.frame_post_draw
		var solid: Image = v3._vp.get_texture().get_image()
		var nm := "phone" if phone else "computer"
		seen.save_png(out.path_join("trees-%s.png" % nm))
		solid.save_png(out.path_join("trees-%s-solid.png" % nm))
		var spots := windows.map(func(w):
			var mid: Vector2 = v3._cam.unproject_position(Vector3(w.x, w.y, w.z)) / Vector2(v3._vp.size) * Vector2(seen.get_size())
			var edge: Vector2 = v3._cam.unproject_position(Vector3(w.x, w.y, w.z) + v3._cam.global_basis.x * w.w) / Vector2(v3._vp.size) * Vector2(seen.get_size())
			return [mid, mid.distance_to(edge)])
		var far := 0
		var near := spots.map(func(_s): return 0)
		for y in range(0, seen.get_height(), 2):
			for x in range(0, seen.get_width(), 2):
				if seen.get_pixel(x, y).is_equal_approx(solid.get_pixel(x, y)):
					continue
				var there := false
				for i in spots.size():
					if Vector2(x, y).distance_to(spots[i][0]) < spots[i][1] * 1.1 + 2.0:
						near[i] += 1
						there = true
				if not there:
					far += 1
		print("TREES %s: thin %s, windows %d; pixels changed at each %s, elsewhere %d" % [nm, v3._thin.keys(), spots.size(), near, far])
		if spots.size() != 3 or near.any(func(n): return n < 60) or far > 20:
			bad += 1
		vp.queue_free()
		await _frames(3)
	V3.force_mobile_for_test = false
	print("TREES %s" % ("FAILED" if bad else "ok"))
	quit(1 if bad else 0)
