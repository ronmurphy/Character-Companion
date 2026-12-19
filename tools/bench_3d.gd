# A benchmark, not a check: the 3D view on a big made-up dungeon (100 rooms, 341 walls, doors and
# windows), a player's screen with fog and Explore, 4 players and 8 goblins. Prints ms for a monster's
# step (the whole scene sync) and for each step of a cutaway turn (its second round).
# Run with its own HOME, like tests/all.sh, and a folder for its map picture:
#   D=$(mktemp -d) && HOME=$D XDG_DATA_HOME=$D/.local/share XDG_CONFIG_HOME=$D/.config CC_TABLE_CFG=$D/t.cfg \
#     godot --headless --path . -s res://tools/bench_3d.gd -- $D
# The laptop, 2026-12-19: a monster's step 18.5 ms before the speed fixes (d80b0ae), 1.5 ms after;
# the worst cutaway step 3.2 ms before, 0.38 ms after. Christmas (the tablet) is several times slower.
extends SceneTree

func frames(n := 1) -> void:
	for i in n:
		await process_frame

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var dir: String = OS.get_cmdline_user_args()[0]
	var Walls = load("res://core/walls.gd")
	var img := Image.create(1600, 1600, false, Image.FORMAT_RGB8)
	img.fill(Color(0.45, 0.40, 0.33))
	var map_path := dir.path_join("bench-map.png")
	img.save_png(map_path)
	var walls := []
	var rooms := []
	var N := 10  # 10 x 10 rooms of 4 x 4 squares
	for i in N:
		for j in N:
			var x := 1 + i * 4
			var y := 1 + j * 4
			rooms.append({"pts": [[x, y], [x + 4, y], [x + 4, y + 4], [x, y + 4]], "shown": i < 3 and j < 3})
	for i in N + 1:
		for j in N:
			var x := 1 + i * 4
			var y := 1 + j * 4
			walls.append({"k": "wall", "a": [x, y], "b": [x, y + 1]})
			walls.append({"k": "door" if i % 2 == 0 else "window", "a": [x, y + 1], "b": [x, y + 2], "open": false})
			walls.append({"k": "wall", "a": [x, y + 2], "b": [x, y + 4]})
	for j in N + 1:
		var y := 1 + j * 4
		walls.append({"k": "wall", "a": [1, y], "b": [1 + N * 4, y]})
	var toks := []
	for p in 4:
		toks.append({"id": "p%d" % p, "name": "P%d" % p, "owner": "dev-p%d" % p, "me": p == 0, "color": "#4fb36b", "c": 2 + p, "r": 2, "hp": 20, "hp_max": 20, "vision": {"dark": 60}})
	for m in 8:
		toks.append({"id": "g%d" % m, "name": "Goblin %d" % m, "art": "goblin", "c": 3 + m, "r": 6, "hp": 7, "hp_max": 7})
	var rec := {"map": map_path, "table": true, "fog": true, "explore": true, "light": "dark",
		"grid": {"x": 0.0, "y": 0.0, "w": 1.0 / 40.0, "h": 1.0 / 40.0, "across": 40, "down": 40, "feet": 5},
		"walls": walls, "rooms": rooms, "lights": [{"k": "torch", "at": [5.5, 5.0]}], "tokens": toks}
	Walls.lift(rec, [{"at": Vector2(3.5, 2.5), "eyes": 12.0}], [{"at": Vector2(3.5, 2.5), "bright": 8.0, "dim": 12.0}])
	var ch := {"id": "char-p0", "identity": {"name": "P0"}, "maps": [rec]}
	var net = load("res://core/table_net.gd").get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.role = "guest"
	net.dm = "dev-dm"
	net.ch = ch
	net.shared_file = load("res://core/map_photo.gd").map_file(rec)
	var t: Dictionary = load("res://ui/themes.gd").get_theme("obsidian")
	var vp := SubViewport.new()
	vp.size = Vector2i(1280, 760)
	root.add_child(vp)
	var mv = load("res://ui/map_view.gd").new().setup(ch, t)
	vp.add_child(mv)
	mv.size = Vector2(vp.size)
	await frames(3)
	mv.set_view_mode("iso")
	await frames(5)
	var v3 = mv._view3d
	v3.set_walls_mode("cutaway")
	await frames(3)
	print("walls %d, wall entries %d" % [walls.size(), v3._wall_entries.size()])
	# A monster's step: the whole scene sync.
	var steps := []
	for k in 20:
		rec.tokens[4 + (k % 8)]["c"] = 3 + (k % 8) + (1 if k % 2 == 0 else 0)
		var t0 := Time.get_ticks_usec()
		v3._sync_scene(0.016)
		steps.append((Time.get_ticks_usec() - t0) / 1000.0)
	steps.sort()
	print("monster step sync ms: median %.1f  max %.1f" % [steps[steps.size() / 2], steps[-1]])
	# A cutaway turn: two rounds, 15 degrees a step.
	var rot := []
	for k in 48:
		var t0 := Time.get_ticks_usec()
		v3.rotate_by(15.0)
		v3._apply_camera()
		v3._update_cutaway_walls()
		rot.append((Time.get_ticks_usec() - t0) / 1000.0)
	var second: Array = rot.slice(24)
	second.sort()
	print("cutaway turn step ms (2nd round): median %.2f  max %.2f" % [second[second.size() / 2], second[-1]])
	print("objects now: %d" % Performance.get_monitor(Performance.OBJECT_COUNT))
	quit(0)
