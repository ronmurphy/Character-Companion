# A benchmark for a real phone or tablet, not a check: the 3D view drawn on the device's own screen
# (not a SubViewport), on the made-up dungeon of tools/bench_3d.gd (100 rooms, 341 walls, 4 players,
# 8 goblins, a torch) over a 2048 px map picture, driven the way fingers drive it (two-finger turns,
# a one-finger look in 1st person). Each phase runs a few seconds and prints one line to the device
# log, "CCBENCH …": frames drawn a second, the frame times (median, 95th percentile, worst), the
# render's CPU time, draw calls and objects. The frames are counted by RenderingServer.frame_post_draw
# (frames really drawn, not main-loop passes like CCFPS).
# The app's own settings (user://app.cfg, user://table.cfg) are put back as they were at the end, and
# its folder (user://bench3d) deleted; back the device up first anyway (cc-dev-backup.sh).
# Run it on a debug build: the app runs a copy of it put into its own folder (main.gd _bench: Godot 4.8
# drops the command line, -s, of an app started from outside), once (the copy is deleted first):
#   adb push tools/bench_3d_device.gd /data/local/tmp/ && adb shell chmod 644 /data/local/tmp/bench_3d_device.gd
#   adb shell run-as dev.dndabove.companion --user U cp /data/local/tmp/bench_3d_device.gd files/
#   adb shell am force-stop --user U dev.dndabove.companion
#   adb shell am start --user U -n dev.dndabove.companion/com.godot.game.GodotAppLauncher
#   adb logcat -s godot | grep CCBENCH
# On the laptop the same way: copy it into the app's user folder under a HOME in /tmp (like all.sh) and
# start the app (godot --path .), with "-- real" or "-- dungeon,iso" for a part of it.
extends Node

const SECS := 5.0
const ONLY := ""

var _draws: Array = []  # frame_post_draw times (µs)
var _render_cpu := 0.0
var _render_n := 0
var _keep := {}  # user:// file → its bytes before the bench (or null when it didn't exist)
var root: Window

func say(s: String) -> void:
	print("CCBENCH " + s)

func _ready() -> void:
	root = get_tree().root
	_run.call_deferred()

func _keep_file(p: String) -> void:
	_keep[p] = FileAccess.get_file_as_bytes(p) if FileAccess.file_exists(p) else null

func _put_back() -> void:
	for p in _keep:
		if _keep[p] == null:
			if FileAccess.file_exists(p):
				DirAccess.remove_absolute(ProjectSettings.globalize_path(p))
		else:
			var f := FileAccess.open(p, FileAccess.WRITE)
			if f != null:
				f.store_buffer(_keep[p])
				f.close()

func _rm_tree(p: String) -> void:
	var d := DirAccess.open(p)
	if d == null:
		return
	for f in d.get_files():
		d.remove(f)
	for sub in d.get_directories():
		_rm_tree(p.path_join(sub))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(p))

func _on_drawn() -> void:
	_draws.append(Time.get_ticks_usec())

func _run() -> void:
	for p in ["user://app.cfg", "user://table.cfg", "user://table_fight.json"]:
		_keep_file(p)
	var dir := "user://bench3d"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
	var V3 = load("res://ui/map_view_3d.gd")
	V3.CFG_PATH = dir.path_join("app.cfg")
	V3.force_mobile_for_test = true  # on a laptop: the phone's settings (no shadows, no MSAA, 3 torch lights)
	say("device %s | %s | %s | screen %s | renderer %s" % [OS.get_model_name(), OS.get_processor_name(), RenderingServer.get_video_adapter_name(),
		str(root.size) + " (" + str(root.get_visible_rect().size) + " in the app's units)", str(ProjectSettings.get_setting("rendering/renderer/rendering_method.mobile", ""))])
	# What to run: "2d", "real", "dungeon" and the modes ("iso,orbit,fps"); all by default. A device has
	# no command line: ONLY, set in the copy pushed to it.
	var only: Array = []
	for a in OS.get_cmdline_user_args():
		only.append_array(str(a).split(","))
	if only.is_empty() and ONLY != "":
		only.append_array(ONLY.split(","))
	# "nosleep": without the low-processor mode's sleep between frames (project.godot
	# run/low_processor_mode: 6.9 ms a frame, on top of the frame's own work).
	if "nosleep" in only:
		OS.low_processor_usage_mode = false
	elif "sleep0" in only:
		OS.low_processor_usage_mode_sleep_usec = 0
	say("low-processor mode %s, sleep %d µs" % [str(OS.low_processor_usage_mode), OS.low_processor_usage_mode_sleep_usec])
	if "app" in only:
		RenderingServer.frame_post_draw.connect(_on_drawn)
		await _app()
		say("done")
		RenderingServer.frame_post_draw.disconnect(_on_drawn)
		await _frames(3)
		_put_back()
		_rm_tree(dir)
		get_tree().quit(0)
		return
	var net = load("res://core/table_net.gd").get_net(get_tree())
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.role = "guest"
	net.dm = "dev-dm"
	var t: Dictionary = load("res://ui/themes.gd").get_theme("obsidian")
	RenderingServer.frame_post_draw.connect(_on_drawn)
	if _wanted(only, "2d", ["real", "dungeon", "2d"]):
		await _two_d(t, net)
	# A build with the walls merged (ui/map_view_3d.gd _bake_walls) runs each scene both ways: "piece by
	# piece" as before, then "merged".
	var ways: Array = [true, false] if V3.get("bake_off") != null else [null]
	for job in ways.size() * 2:
		var scene: String = ["real", "dungeon"][job / ways.size()]
		var off = ways[job % ways.size()]
		if not _wanted(only, scene, ["real", "dungeon", "2d"]):
			continue
		if off != null:
			V3.bake_off = off
			say("---- %s, walls %s ----" % [scene, "piece by piece" if off else "merged"])
		var rec: Dictionary = _real_map() if scene == "real" else _dungeon(dir)
		if rec.is_empty():
			say("real: no map with walls and your token in user://characters")
			continue
		say("%s: %d walls (%s), %d rooms, %d tokens, %d lights, grid %s×%s" % [scene, Walls.of(rec).size(), _kinds(Walls.of(rec)), Walls.rooms_of(rec).size(),
			(rec.get("tokens", []) as Array).size(), Walls.lights_of(rec).size(), str(rec.grid.get("across")), str(rec.grid.get("down"))])
		var ch := {"id": "char-bench", "identity": {"name": "P0"}, "maps": [rec]}
		net.ch = ch
		net.shared_file = load("res://core/map_photo.gd").map_file(rec)
		var mv = load("res://ui/map_view.gd").new().setup(ch, t)
		root.add_child(mv)
		mv.set_anchors_preset(Control.PRESET_FULL_RECT)
		mv.size = root.get_visible_rect().size
		await _frames(5)
		for mode in ["iso", "orbit", "fps"]:
			if not _wanted(only, mode, ["iso", "orbit", "fps"]):
				continue
			mv.set_view_mode(mode)
			await _frames(10)
			var v3 = mv._view3d
			if mode != "fps":
				v3.set_walls_mode("cutaway")
			await _frames(10)
			RenderingServer.viewport_set_measure_render_time(v3._vp.get_viewport_rid(), true)
			await _parts("%s %s" % [scene, mode], v3)
			await _phase("%s %s turn" % [scene, mode], v3, rec, false)
			if mode == "iso":
				await _phase("%s iso turn + steps" % scene, v3, rec, true)
			if mode != "orbit" and (scene == "real" or "probe" in only) and V3.get("bake_off") != true:
				# What limits it: the same turn with one part left out each time, by ways the view doesn't
				# undo while it runs (layers 0, a light that lights nothing; the half pixels held against
				# the view's own switch: _frame_ema between its two thresholds).
				for pr in _probes(v3):
					await _phase("%s %s turn, %s" % [scene, mode, pr[0]], v3, rec, false, pr[1])
					pr[2].call()
				v3._low_spec_active = false
				v3._sync_vp_size()
		mv.queue_free()
		await _frames(5)
	if V3.get("bake_off") != null:
		V3.bake_off = false
	say("done")
	RenderingServer.frame_post_draw.disconnect(_on_drawn)
	await _frames(3)
	_put_back()
	_rm_tree(dir)
	get_tree().quit(0)

const Walls := preload("res://core/walls.gd")
const MS := preload("res://ui/fx/map_shade.gd")

# The 3D probes: [label, each frame, undo].
func _probes(v3) -> Array:
	var omnis: Array = v3._root3d.find_children("*", "OmniLight3D", true, false)
	var masks := omnis.map(func(o): return o.light_cull_mask)
	var no_lights := func():
		for o in omnis:
			if is_instance_valid(o):
				o.light_cull_mask = 0
	var lights_back := func():
		for i in omnis.size():
			if is_instance_valid(omnis[i]):
				omnis[i].light_cull_mask = masks[i]
	# A mesh, or a node of them (the floor's tiles).
	var hide := func(n): return func():
		if is_instance_valid(n):
			for m in ([n] if n is VisualInstance3D else n.get_children()):
				m.layers = 0
	var show := func(n): return func():
		if is_instance_valid(n):
			for m in ([n] if n is VisualInstance3D else n.get_children()):
				m.layers = 1
	var half := func():
		v3._low_spec_active = true
		v3._frame_ema = 0.02
		v3._vp.scaling_3d_scale = 0.5
	var none := func(): pass
	return [
		["no walls", func(): v3._walls_root.visible = false, func(): v3._walls_root.visible = true],
		["half pixels (held)", half, func(): v3._low_spec_active = false],
		["no torch lights", no_lights, lights_back],
		["no light layer", hide.call(v3._light_mi), show.call(v3._light_mi)],
		["no fog layer", hide.call(v3._fog_mi), show.call(v3._fog_mi)],
		["no floor picture", hide.call(v3._floor_mi), show.call(v3._floor_mi)],
		["no torches, light or fog", func():
			no_lights.call()
			hide.call(v3._light_mi).call()
			hide.call(v3._fog_mi).call(), func():
			lights_back.call()
			show.call(v3._light_mi).call()
			show.call(v3._fog_mi).call()],
	]

# The 2D map, the real map as a player sees it (game night, 2026-12-18: on Christmas a 2D map draw
# took 100 to 700 ms, nearly every time): the draw with nothing moving, a pan, this player's token
# stepping; then each picture of the fog and sight (MapShade.renew) made on its own.
func _two_d(t: Dictionary, net) -> void:
	var rec := _real_map()
	if rec.is_empty():
		say("2d: no map with walls and your token in user://characters")
		return
	say("---- real, 2D ----")
	var ch := {"id": "char-bench", "identity": {"name": "P0"}, "maps": [rec]}
	net.ch = ch
	net.shared_file = load("res://core/map_photo.gd").map_file(rec)
	var mv = load("res://ui/map_view.gd").new().setup(ch, t)
	root.add_child(mv)
	mv.set_anchors_preset(Control.PRESET_FULL_RECT)
	mv.size = root.get_visible_rect().size
	await _frames(5)
	mv.set_view_mode("2d")
	await _frames(20)
	for kind in ["still", "pan", "steps"]:
		await _phase_2d(kind, mv)
	# The graphics chip's share: frames drawn with no map draw (a dot redrawn each frame makes Godot
	# draw the whole screen again from what it kept), each layer hidden in turn.
	var shade = mv._shade
	var tick := Control.new()
	tick.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tick.size = Vector2(2, 2)
	tick.draw.connect(func(): tick.draw_rect(Rect2(0, 0, 2, 2), Color(0, 0, 0, 0.02)))
	root.add_child(tick)
	var layers := [["all layers", []], ["no light layer", [shade._light]], ["no fog layer", [shade._fog]],
		["no light or fog", [shade._light, shade._fog]], ["no map at all", [mv._canvas]]]
	for ly in layers:
		await _chip(ly[0], tick, ly[1], shade)
	# How much of the fog is clear (ui/fx/fog.gdshader makes no clouds there).
	var seen := 0
	if shade.fog_img != null:
		var d: PackedByteArray = shade.fog_img.get_data()
		for b in d:
			if b == 0:
				seen += 1
		say("2D fog picture: %d%% of it seen (clear), %s" % [100 * seen / maxi(1, d.size()), str(shade.fog_img.get_format())])
	# The fog over all of the map (an adventure's start: nothing clear to skip).
	var fm := shade._fog.material as ShaderMaterial
	var was_mask = fm.get_shader_parameter("mask")
	var all_hidden := Image.create(8, 8, false, Image.FORMAT_L8)
	all_hidden.fill(Color.WHITE)
	fm.set_shader_parameter("mask", ImageTexture.create_from_image(all_hidden))
	await _chip("fog over all of it", tick, [], shade)
	fm.set_shader_parameter("mask", was_mask)
	tick.queue_free()
	# Each picture made on its own (as when this player's token moves to a new square: the sight
	# outlines' cache cleared too), the median of 3, in ms.
	var toks: Array = mv._tokens()
	var g: Array = mv._grid()
	var from: Vector2 = -g[0] / g[1]
	var to: Vector2 = (Vector2(mv._tex.get_size()) - g[0]) / g[1]
	var mi: int = mv._my_token()
	var me: Dictionary = toks[mi] if mi >= 0 else {}
	var walls := Walls.sight_walls(rec)
	var feet := float(load("res://core/map_photo.gd").feet(rec))
	var lights: Array = MS.light_list(rec, toks, feet)
	var vision: int = mv._darkvision()
	var mode := Walls.dv_mode(rec)
	var seers: Array = MS.seers_for(mode, lights, me, vision, feet)
	var jobs := {
		"sight walls": func(): Walls.sight_walls(rec),
		"fog picture": func(): Walls.fog_image(rec, from, to),
		"light picture": func(): Walls.light_image(walls, Walls.place(rec), lights, from, to),
		"darkvision picture": func(): MS.sight_for(walls, mode, seers, me, vision, feet, from, to),
		"line of sight picture": func(): MS.los_for(walls, me, from, to, 8, rec),
		"all of renew": func():
			shade._fog_key = []
			shade._light_key = []
			shade._sight_key = []
			shade._los_key = []
			mv._fog_update(toks),
		"renew, nothing changed": func(): mv._fog_update(toks),
	}
	var out := "2D pictures (ms, median of 3; %d walls, %d lights, %d seers, %s, vision %d, picture %dx%d):" % [walls.size(), lights.size(), seers.size(), mode, vision,
		int(shade.fog_img.get_width()) if shade.fog_img != null else 0, int(shade.fog_img.get_height()) if shade.fog_img != null else 0]
	for name in jobs:
		var ts := []
		for r in 3:
			Walls._polys.clear()
			var t0 := Time.get_ticks_usec()
			jobs[name].call()
			ts.append((Time.get_ticks_usec() - t0) / 1000.0)
		ts.sort()
		out += " | %s %.1f" % [name, ts[1]]
	say(out)
	mv.queue_free()
	await _frames(5)

# Frames drawn for 3 s with no map draw (tick redrawn each frame), with hide's nodes hidden.
func _chip(label: String, tick: Control, hide: Array, shade) -> void:
	var was := []
	for n in hide:
		was.append(n.visible)
		n.visible = false
	await _frames(3)
	_draws.clear()
	var t0 := Time.get_ticks_usec()
	while Time.get_ticks_usec() - t0 < 3000000:
		tick.queue_redraw()
		await get_tree().process_frame
	var secs := (Time.get_ticks_usec() - t0) / 1000000.0
	var gaps := []
	for i in range(1, _draws.size()):
		gaps.append((_draws[i] - _draws[i - 1]) / 1000.0)
	gaps.sort()
	say("2D chip, %-22s %5.1f fps drawn | frame ms median %5.1f p95 %5.1f | draws %d | light %s, fog %s" % [label, _draws.size() / secs,
		gaps[gaps.size() / 2] if gaps.size() else 0.0, gaps[int(gaps.size() * 0.95)] if gaps.size() else 0.0,
		Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), str(shade._light.visible), str(shade._fog.visible)])
	for i in hide.size():
		hide[i].visible = was[i]

func _shade_keys(shade) -> Array:
	if not is_instance_valid(shade):
		return [[], [], [], []]
	return [shade._fog_key.duplicate(), shade._light_key.duplicate(), shade._sight_key.duplicate(), shade._los_key.duplicate()]

func _phase_2d(kind: String, mv) -> void:
	var MV = load("res://ui/map_view.gd")
	var toks: Array = mv._tokens()
	var mi: int = mv._my_token()
	var start_c: int = int(toks[mi].c) if mi >= 0 else 0
	await _frames(3)
	MV.PERF.fill(0)
	_draws.clear()
	var remade := [0, 0, 0, 0]
	var last := _shade_keys(mv._shade)
	var t0 := Time.get_ticks_usec()
	var k := 0
	while Time.get_ticks_usec() - t0 < int(SECS * 1000000):
		k += 1
		match kind:
			"pan":
				mv._off += Vector2(3.0 if (k / 60) % 2 == 0 else -3.0, 0.0)
			"steps":
				if mi >= 0 and k % 20 == 0:
					toks[mi]["c"] = start_c + (1 if (k / 20) % 2 == 1 else 0)
		mv._canvas.queue_redraw()
		await get_tree().process_frame
		var now := _shade_keys(mv._shade)
		for j in 4:
			if now[j] != last[j]:
				remade[j] += 1
		last = now
	var secs := (Time.get_ticks_usec() - t0) / 1000000.0
	if mi >= 0:
		toks[mi]["c"] = start_c
	var gaps := []
	for i in range(1, _draws.size()):
		gaps.append((_draws[i] - _draws[i - 1]) / 1000.0)
	gaps.sort()
	var pf: Array = MV.PERF
	say("2D %-6s %5.1f fps drawn | frame ms median %5.1f p95 %5.1f worst %6.1f | map draws %d, %.1f ms each | pictures remade: fog %d, light %d, darkvision %d, line of sight %d | draws %d" % [
		kind, _draws.size() / secs, gaps[gaps.size() / 2] if gaps.size() else 0.0, gaps[int(gaps.size() * 0.95)] if gaps.size() else 0.0, gaps[-1] if gaps.size() else 0.0,
		pf[1], pf[0] / 1000.0 / maxf(1.0, pf[1]), remade[0], remade[1], remade[2], remade[3], Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)])

static func _wanted(only: Array, what: String, group: Array) -> bool:
	return not only.any(func(o): return o in group) or what in only

static func _kinds(walls: Array) -> String:
	var n := {}
	for w in walls:
		if w is Dictionary:
			n[str(w.get("k", "wall"))] = int(n.get(str(w.get("k", "wall")), 0)) + 1
	return ", ".join(n.keys().map(func(k): return "%d %s" % [n[k], k]))

# The real game's map: the map with the most walls among this device's characters' maps that has
# your token on it ("me") and its picture here. Read only; a copy is used.
func _real_map() -> Dictionary:
	var best := {}
	var d := DirAccess.open("user://characters")
	if d == null:
		return best
	for f in d.get_files():
		if not f.ends_with(".dndv.json"):
			continue
		var j = JSON.parse_string(FileAccess.get_file_as_string("user://characters".path_join(f)))
		if not (j is Dictionary) or not (j.get("maps") is Array):
			continue
		for m in j.maps:
			if not (m is Dictionary) or not (m.get("walls") is Array) or not (m.get("tokens") is Array):
				continue
			if not m.tokens.any(func(tk): return tk is Dictionary and tk.get("me", false)):
				continue
			if not FileAccess.file_exists(str(m.get("map", ""))) and not FileAccess.file_exists(ProjectSettings.globalize_path(str(m.get("map", "")))):
				continue
			if best.is_empty() or m.walls.size() > best.walls.size():
				best = m
	return best.duplicate(true)

# The id of the character whose map _real_map picks.
func _real_map_char() -> String:
	var best := ""
	var most := -1
	var d := DirAccess.open("user://characters")
	if d == null:
		return best
	for f in d.get_files():
		if not f.ends_with(".dndv.json"):
			continue
		var j = JSON.parse_string(FileAccess.get_file_as_string("user://characters".path_join(f)))
		if not (j is Dictionary) or not (j.get("maps") is Array):
			continue
		for m in j.maps:
			if not (m is Dictionary) or not (m.get("walls") is Array) or not (m.get("tokens") is Array):
				continue
			if not m.tokens.any(func(tk): return tk is Dictionary and tk.get("me", false)):
				continue
			if not FileAccess.file_exists(str(m.get("map", ""))) and not FileAccess.file_exists(ProjectSettings.globalize_path(str(m.get("map", "")))):
				continue
			if m.walls.size() > most:
				most = m.walls.size()
				best = str(j.get("id", ""))
	return best

# The real screen (game night 2026-12-18: Christmas drew 300 to 600 calls a frame, the bench's map
# alone 100 to 150): the app started as usual (main.gd _start), the character with the real map
# opened in the tablet's layout (the map with the sheet over it), then the 2D map and the 3D views
# measured with all of it on screen. Nothing of the character is changed by the bench (the device
# is backed up and restored anyway).
func _app() -> void:
	var main = get_parent()
	if main == null or not main.has_method("_start"):
		say("app: not started by the app (main.gd _bench)")
		return
	main._start()
	await _frames(30)
	var cid := _real_map_char()
	if cid != "" and (main.current_ch == null or str(main.current_ch.get("id", "")) != cid):
		var ch = main.storage.get_character(cid)
		if ch != null:
			main.open_sheet(ch)
	await _frames(60)
	var scr = main.screen
	# The map on screen: floating, the table's own (table.gd map_view); docked, the one in the big
	# area's Map tab.
	var MVS = load("res://ui/map_view.gd")
	var mv = null
	if scr != null:
		for n in scr.find_children("*", "Control", true, false):
			if n.get_script() == MVS and n.is_visible_in_tree():
				mv = n
				break
	say("app: %s (%s), wide %s, the map %s, draws %d" % [str(scr.get_script().resource_path.get_file()) if scr != null and scr.get_script() != null else "?", str(scr.get("mode")) if scr != null else "", str(main._wide),
		"on screen" if mv != null and mv.is_visible_in_tree() else "not shown", Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)])
	if mv == null or not mv.is_visible_in_tree():
		return
	var was_mode: String = mv.view_mode()
	if was_mode != "2d":
		mv.set_view_mode("2d")
		await _frames(20)
	for kind in ["still", "pan"]:
		await _phase_2d(kind, mv)
	var rec: Dictionary = mv.current()
	for mode in ["iso", "fps"]:
		mv.set_view_mode(mode)
		await _frames(20)
		var v3 = mv._view3d
		if mode != "fps":
			v3.set_walls_mode("cutaway")
		await _frames(10)
		RenderingServer.viewport_set_measure_render_time(v3._vp.get_viewport_rid(), true)
		await _phase("app %s turn" % mode, v3, rec, false)
		# The sheet over the map hidden: what it costs.
		var panel = scr.get("panel")
		if panel is Control and panel.visible:
			panel.visible = false
			await _phase("app %s turn, no sheet" % mode, v3, rec, false)
			panel.visible = true
	mv.set_view_mode(was_mode)
	await _frames(10)

# The made-up dungeon (tools/bench_3d.gd's): 10 x 10 rooms, a door or window in every wall across.
func _dungeon(dir: String) -> Dictionary:
	var small := Image.create(256, 256, false, Image.FORMAT_RGB8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for y in 256:
		for x in 256:
			var v := rng.randf_range(0.30, 0.55)
			small.set_pixel(x, y, Color(v, v * 0.9, v * 0.75))
	small.resize(2048, 2048, Image.INTERPOLATE_BILINEAR)
	var map_path := ProjectSettings.globalize_path(dir.path_join("bench-map.jpg"))
	small.save_jpg(map_path, 0.85)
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
	return rec

func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame

# Where the draw calls go, standing still: the draws with each part of the scene hidden in turn.
func _draws_now(v3) -> int:
	v3._vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	await _frames(3)
	var n := int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	return n

func _parts(mode: String, v3) -> void:
	var all: int = await _draws_now(v3)
	var out := "%s parts: all %d" % [mode, all]
	var omnis: Array = v3._root3d.find_children("*", "OmniLight3D", true, false).filter(func(o): return o.visible)
	var parts := [["walls", v3._walls_root], ["tokens", v3._tokens_root], ["floor", v3._floor_root], ["reach", v3._reach_root],
		["auras", v3._auras_root], ["targets", v3._targets_root], ["points", v3._points_root], ["fx", v3._fx_root], ["fill light", v3._fill], ["sun", v3._sun]]
	for pr in parts:
		var n: Node3D = pr[1]
		if not is_instance_valid(n) or not n.visible:
			continue
		n.visible = false
		var d: int = await _draws_now(v3)
		n.visible = true
		out += " | %s %d" % [pr[0], all - d]
	for o in omnis:
		o.visible = false
	var d2: int = await _draws_now(v3)
	for o in omnis:
		o.visible = true
	out += " | %d torch lights %d" % [omnis.size(), all - d2]
	v3._svc.visible = false
	v3._vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	await _frames(3)
	var d3 := int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	v3._svc.visible = true
	out += " | the 3D view %d (the rest, 2D: %d)" % [all - d3, d3]
	var meshes: Array = v3._root3d.find_children("*", "MeshInstance3D", true, false).filter(func(m): return m.is_visible_in_tree())
	out += " | %d meshes shown" % meshes.size()
	# The walls by kind: pieces (spans) and meshes shown.
	var by := {}
	for e in v3._wall_entries:
		var kd := str(e.get("kind", "?"))
		var nd: Node = e.get("node")
		var m := 0
		if is_instance_valid(nd):
			m = nd.find_children("*", "MeshInstance3D", true, false).filter(func(x): return x.is_visible_in_tree()).size()
		var cur: Array = by.get(kd, [0, 0])
		by[kd] = [cur[0] + 1, cur[1] + m]
	for kd in by:
		out += " | %s: %d pieces, %d meshes" % [kd, by[kd][0], by[kd][1]]
	v3._vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	say(out)

# One phase: fingers on the 3D view for SECS seconds; then a line of numbers.
func _phase(label: String, v3, rec: Dictionary, steps: bool, each: Callable = Callable()) -> void:
	var c := Vector2(v3.size) / 2.0
	var r := minf(v3.size.x, v3.size.y) * 0.2
	var ang := 0.0
	var fps: bool = v3.view_mode == "fps"
	var tch := func(i: int, at: Vector2, down: bool):
		var e := InputEventScreenTouch.new()
		e.index = i
		e.position = at
		e.pressed = down
		v3._on_gui_input(e)
	var drag := func(i: int, at: Vector2, rel: Vector2):
		var e := InputEventScreenDrag.new()
		e.index = i
		e.position = at
		e.relative = rel
		v3._on_gui_input(e)
	if fps:
		tch.call(0, c, true)
	else:
		tch.call(0, c + Vector2(r, 0), true)
		tch.call(1, c - Vector2(r, 0), true)
	await _frames(2)
	_draws.clear()
	var b0: int = int(v3.get("bake_runs")) if v3.get("bake_runs") != null else 0
	var bus0: int = int(v3.get("bake_us")) if v3.get("bake_us") != null else 0
	var vrid: RID = v3._vp.get_viewport_rid()
	var cpu := []
	var proc := []
	var t0 := Time.get_ticks_usec()
	var k := 0
	var look_x := 0.0
	while Time.get_ticks_usec() - t0 < int(SECS * 1000000):
		k += 1
		if fps:
			var dx := 6.0 if (k / 60) % 2 == 0 else -6.0
			look_x += dx
			drag.call(0, c + Vector2(look_x, 0), Vector2(dx, 0))
		else:
			ang += 0.02
			var a := c + Vector2(cos(ang), sin(ang)) * r
			var b := c - Vector2(cos(ang), sin(ang)) * r
			drag.call(0, a, Vector2.ZERO)
			drag.call(1, b, Vector2.ZERO)
		if each.is_valid():
			each.call()
		if steps and k % 20 == 0:
			var toks: Array = rec.tokens.filter(func(x): return x is Dictionary and not x.get("me", false) and str(x.get("owner", "")) == "")
			if toks.is_empty():
				toks = rec.tokens.filter(func(x): return x is Dictionary and not x.get("me", false))
			var g: Dictionary = toks[(k / 20) % toks.size()]
			g["c"] = int(g.c) + (1 if (k / 160) % 2 == 0 else -1)
			v3.mark_dirty()
		await get_tree().process_frame
		cpu.append(RenderingServer.viewport_get_measured_render_time_cpu(vrid) + RenderingServer.get_frame_setup_time_cpu())
		proc.append(Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0)
	var secs := (Time.get_ticks_usec() - t0) / 1000000.0
	if fps:
		tch.call(0, c + Vector2(look_x, 0), false)
	else:
		tch.call(1, c, false)
		tch.call(0, c, false)
	var gaps := []
	for i in range(1, _draws.size()):
		gaps.append((_draws[i] - _draws[i - 1]) / 1000.0)
	gaps.sort()
	cpu.sort()
	proc.sort()
	var med: float = gaps[gaps.size() / 2] if gaps.size() else 0.0
	var p95: float = gaps[int(gaps.size() * 0.95)] if gaps.size() else 0.0
	var worst: float = gaps[-1] if gaps.size() else 0.0
	var bakes: int = (int(v3.get("bake_runs")) if v3.get("bake_runs") != null else 0) - b0
	var bake_ms: float = ((int(v3.get("bake_us")) if v3.get("bake_us") != null else 0) - bus0) / 1000.0 / maxf(1.0, bakes)
	say("%-26s %5.1f fps drawn | frame ms median %5.1f p95 %5.1f worst %6.1f | render cpu ms median %4.1f, scripts median %4.1f p95 %4.1f | draws %d objs %d prims %dk | 3D scale %.2f%s | vram %d MB mem %d MB | walls merged %d times, %.1f ms each" % [
		label, _draws.size() / secs, med, p95, worst, cpu[cpu.size() / 2] if cpu.size() else 0.0, proc[proc.size() / 2] if proc.size() else 0.0, proc[int(proc.size() * 0.95)] if proc.size() else 0.0,
		Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME),
		int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 1000), v3._vp.scaling_3d_scale, " (low)" if v3._low_spec_active else "",
		int(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576), int(Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576), bakes, bake_ms])
	await _frames(5)
