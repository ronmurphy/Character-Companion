# A slow 2D map draw logs its parts (ui/map_view.gd _log_slow): game night 2026-12-18, Christmas's draws
# took 100 to 700 ms and the log couldn't say which part. In a debug build on a phone or tablet a draw
# over slow_us prints "CCSLOW map draw N ms: <part> N | … | T tokens, W walls", the fog and sight part
# naming the pictures it made again. Here with the threshold at 0 and slow_log_test on (a laptop isn't
# "mobile"); and off, nothing. The 3D view's slow frames too ("CCSLOW 3D frame …").
#   godot --headless --path app -s res://tests/slow_log_check.gd -- OUTDIR
extends SceneTree

const MV := preload("res://ui/map_view.gd")

var fails := 0

func ok(what: String, cond: bool, got = null) -> void:
	if cond:
		print("PASS ", what)
	else:
		fails += 1
		print("FAIL ", what, "" if got == null else ": got %s" % [got])

func _initialize() -> void:
	_run.call_deferred()

func _frames(n := 3) -> void:
	for i in n:
		await process_frame

func _run() -> void:
	var out: String = OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args().size() else OS.get_user_data_dir()
	var img := Image.create(200, 100, false, Image.FORMAT_RGB8)
	img.fill(Color(0.5, 0.45, 0.4))
	var map_path := out.path_join("slow-map.png")
	img.save_png(map_path)
	var rec := {"map": map_path, "table": true, "fog": true, "explore": true, "light": "dark",
		"grid": {"x": 0.0, "y": 0.0, "w": 0.05, "h": 0.1, "across": 20, "down": 10, "feet": 5},
		"walls": [{"k": "wall", "a": [10, 0], "b": [10, 10]}, {"k": "door", "a": [4, 5], "b": [5, 5], "open": false}],
		"rooms": [], "lights": [{"k": "torch", "at": [3.5, 3.5]}],
		"tokens": [{"id": "p0", "name": "P0", "owner": "dev-p0", "me": true, "c": 3, "r": 3, "hp": 9, "hp_max": 9}]}
	var net = load("res://core/table_net.gd").get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.role = "guest"
	net.dm = "dev-dm"
	var ch := {"id": "char-slow", "identity": {"name": "P0"}, "maps": [rec]}
	net.ch = ch
	var mv = MV.new().setup(ch, load("res://ui/themes.gd").get_theme("obsidian"))
	root.add_child(mv)
	mv.size = Vector2(900, 600)
	MV.slow_log_test = false
	MV.slow_us = 0
	MV.last_slow = ""
	mv._canvas.queue_redraw()
	await _frames()
	ok("1. off (not a phone, no test switch): nothing logged", MV.last_slow == "", MV.last_slow)
	MV.slow_log_test = true
	mv._shade._fog_key = []  # the pictures made again in this draw
	mv._shade._light_key = []
	mv._shade._los_key = []
	mv._canvas.queue_redraw()
	await _frames()
	var line: String = MV.last_slow
	print("  ", line)
	ok("2. a slow draw logged", line.begins_with("CCSLOW map draw "), line)
	ok("3. its parts named", line.contains("fog and sight") and line.contains("tokens") and line.contains("names"), line)
	ok("4. the pictures made again named", line.contains("remade") and line.contains("light") and line.contains("line of sight"), line)
	ok("5. what's on the map", line.ends_with("| 1 tokens, 2 walls"), line)
	# The 3D view's slow frames the same way (ui/map_view_3d.gd _log_slow).
	MV.last_slow = ""
	mv.set_view_mode("iso")
	await _frames(6)
	mv._view3d.mark_dirty()
	await _frames(3)
	print("  ", MV.last_slow)
	ok("6. a slow 3D frame logged, its parts named", MV.last_slow.begins_with("CCSLOW 3D frame ") and MV.last_slow.contains("(iso)") and MV.last_slow.contains("walls") and MV.last_slow.contains("tokens"), MV.last_slow)
	mv.set_view_mode("2d")
	await _frames(3)
	MV.slow_log_test = false
	MV.slow_us = 30000
	mv.queue_free()
	await _frames()
	print("%d failed" % fails if fails else "all passed")
	quit(1 if fails else 0)
