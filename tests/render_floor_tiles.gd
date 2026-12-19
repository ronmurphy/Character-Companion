# The 3D floor in tiles (ui/map_view_3d.gd _floor_tiles: each tile gets only the torch lights that reach
# it, for a slow tablet's graphics chip) must look as the one plane did: a dark map with torches drawn
# both ways (floor_one), in Iso and 1st person, compared pixel by pixel. Writes floor-<view>-before.png,
# -after.png and -diff.png (8x) to <out dir>; prints the draws and the difference; exits 1 when a picture
# differs by more than a little or there are no tiles.
# Needs a window (godot-offscreen.sh, HOME in /tmp):
# godot --path app -s res://tests/render_floor_tiles.gd -- <out dir>
extends SceneTree

const V3 := preload("res://ui/map_view_3d.gd")

func _initialize() -> void:
	OS.low_processor_usage_mode = false
	_run.call_deferred()

func _frames(n := 4) -> void:
	for i in n:
		await process_frame

func _scene(dir: String) -> Dictionary:
	var img := Image.create(128, 96, false, Image.FORMAT_RGB8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4
	for y in 96:
		for x in 128:
			var v := rng.randf_range(0.3, 0.7)
			img.set_pixel(x, y, Color(v, v * 0.9, v * 0.75) if (x / 16 + y / 16) % 2 == 0 else Color(v * 0.75, v * 0.85, v))
	img.resize(1536, 1152, Image.INTERPOLATE_BILINEAR)
	var map_path := dir.path_join("floor-map.png")
	img.save_png(map_path)
	var walls := [{"k": "wall", "a": [12, 4], "b": [12, 14]}, {"k": "wall", "a": [20, 10], "b": [28, 10]}]
	var toks := [{"id": "p0", "name": "P0", "owner": "dev-p0", "me": true, "color": "#4fb36b", "c": 10, "r": 9, "hp": 20, "hp_max": 20, "vision": {"dark": 60}}]
	return {"map": map_path, "table": true, "fog": false, "light": "dark",
		"grid": {"x": 0.0, "y": 0.0, "w": 1.0 / 32.0, "h": 1.0 / 24.0, "across": 32, "down": 24, "feet": 5},
		"walls": walls, "rooms": [], "tokens": toks,
		"lights": [{"k": "torch", "at": [8.5, 8.5]}, {"k": "torch", "at": [22.5, 14.5]}, {"k": "candle", "at": [27.5, 5.5]}]}

func _shot(rec: Dictionary, mode: String, one: bool) -> Array:
	V3.floor_one = one
	var ch := {"id": "char-floor", "identity": {"name": "P0"}, "maps": [rec.duplicate(true)]}
	var net = load("res://core/table_net.gd").get_net(self)
	net.ch = ch
	net.shared_file = load("res://core/map_photo.gd").map_file(rec)
	var vp := SubViewport.new()
	vp.size = Vector2i(1000, 700)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var mv = load("res://ui/map_view.gd").new().setup(ch, load("res://ui/themes.gd").get_theme("obsidian"))
	vp.add_child(mv)
	mv.size = Vector2(vp.size)
	await _frames(4)
	mv.set_view_mode(mode)
	await _frames(6)
	var v3 = mv._view3d
	v3.cam_yaw = deg_to_rad(35.0)
	v3.cam_pitch = deg_to_rad(52.0)
	v3.fps_yaw = deg_to_rad(60.0)
	v3._apply_camera()
	v3.mark_dirty()
	await _frames(8)
	v3._vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	await _frames(4)
	await RenderingServer.frame_post_draw
	var draws := int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	var tiles: int = v3._floor_mi.get_child_count() if is_instance_valid(v3._floor_mi) else 0
	var im: Image = v3._vp.get_texture().get_image()
	vp.queue_free()
	await _frames(3)
	return [im, draws, tiles]

func _run() -> void:
	var out: String = OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args().size() else OS.get_user_data_dir()
	V3.CFG_PATH = out.path_join("floor-app.cfg")
	V3.force_mobile_for_test = true  # the phone's lights (the 3 nearest torches) and settings
	var net = load("res://core/table_net.gd").get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.role = "guest"
	net.dm = "dev-dm"
	var rec := _scene(out)
	var bad := 0
	for mode in ["iso", "fps"]:
		var a: Array = await _shot(rec, mode, true)
		var b: Array = await _shot(rec, mode, false)
		var ia: Image = a[0]
		var ib: Image = b[0]
		ia.convert(Image.FORMAT_RGB8)
		ib.convert(Image.FORMAT_RGB8)
		var diff := Image.create(ia.get_width(), ia.get_height(), false, Image.FORMAT_RGB8)
		var total := 0.0
		var over := 0
		for y in ia.get_height():
			for x in ia.get_width():
				var ca := ia.get_pixel(x, y)
				var cb := ib.get_pixel(x, y)
				var d := maxf(absf(ca.r - cb.r), maxf(absf(ca.g - cb.g), absf(ca.b - cb.b)))
				total += d
				if d > 4.0 / 255.0:
					over += 1
				diff.set_pixel(x, y, Color(minf(1.0, d * 8.0), minf(1.0, d * 8.0), minf(1.0, d * 8.0)))
		var n := ia.get_width() * ia.get_height()
		ia.save_png(out.path_join("floor-%s-before.png" % mode))
		ib.save_png(out.path_join("floor-%s-after.png" % mode))
		diff.save_png(out.path_join("floor-%s-diff.png" % mode))
		var share := 100.0 * over / n
		print("FLOOR %s: tiles %d before, %d after; draws %d before, %d after | mean difference %.3f/255, pixels off by more than 4/255: %.3f%%" % [mode, a[2], b[2], a[1], b[1], 255.0 * total / n, share])
		if share > 0.05 or b[2] < 4 or a[2] != 1:
			bad += 1
	V3.floor_one = false
	V3.force_mobile_for_test = false
	print("FLOOR %s" % ("FAILED" if bad else "ok"))
	quit(1 if bad else 0)
