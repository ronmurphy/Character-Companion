# The 3D view's made-in-code textures are loaded from ui/tex3d/*.bin (tools/bake_textures_3d.gd) instead of
# being made at run time: making them took 8.7 s on a slow tablet the first time a map went 3D in each
# run (Christmas, 2026-12-19). They must be the same pictures, byte for byte with their smaller sizes,
# as the code makes now (so a change to how one is made, without baking again, fails here); every one
# of them there; loading fast; and the files in every export.
#   godot --headless --path app -s res://tests/textures_3d_check.gd
extends SceneTree

const T := preload("res://ui/textures_3d.gd")
const V3 := preload("res://ui/map_view_3d.gd")

var fails := 0

func ok(what: String, cond: bool, got = null) -> void:
	if cond:
		print("PASS ", what)
	else:
		fails += 1
		print("FAIL ", what, "" if got == null else ": got %s" % [got])

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var names := []
	for item in T.WALL_LIST:
		names.append("wall_" + str(item[0]))
	for item in T.DOOR_LIST:
		names.append("door_" + str(item[0]))
	names.append_array(["v3_stone", "v3_wood"])
	var missing := names.filter(func(n): return not FileAccess.file_exists(T.BAKED.path_join(n + ".bin")))
	ok("1. every texture saved (%d)" % names.size(), missing.is_empty(), missing)
	# Loading them, as the first 3D map of a run does.
	T.clear()
	var t0 := Time.get_ticks_usec()
	T.ensure_built()
	var load_ms := (Time.get_ticks_usec() - t0) / 1000.0
	var loaded := {}
	for id in T._wall_imgs:
		loaded["wall_" + id] = T._wall_imgs[id]
	for id in T._door_imgs:
		loaded["door_" + id] = T._door_imgs[id]
	loaded["v3_stone"] = T.baked("v3_stone")
	loaded["v3_wood"] = T.baked("v3_wood")
	# Made by the code now.
	T.clear()
	var t1 := Time.get_ticks_usec()
	T._make_wall_textures()
	T._make_door_textures()
	var make_ms := (Time.get_ticks_usec() - t1) / 1000.0
	var made := {}
	for id in T._wall_imgs:
		made["wall_" + id] = T._wall_imgs[id]
	for id in T._door_imgs:
		made["door_" + id] = T._door_imgs[id]
	made["v3_stone"] = (V3._make_stone_wall_texture() as ImageTexture).get_image()
	made["v3_wood"] = (V3._make_wood_texture() as ImageTexture).get_image()
	T.clear()
	var differ := []
	for n in names:
		var a: Image = loaded.get(n)
		var b: Image = made.get(n)
		if a == null or b == null or a.get_format() != b.get_format() or a.get_size() != b.get_size() or a.has_mipmaps() != b.has_mipmaps() or a.get_data() != b.get_data():
			differ.append(n)
	ok("2. the same pictures as the code makes, smaller sizes too (run tools/bake_textures_3d.gd after changing one)", differ.is_empty(), differ)
	print("TEXTURES loaded in %.0f ms, made in %.0f ms" % [load_ms, make_ms])
	ok("3. loading them is quick (under a tenth of making them)", load_ms * 10.0 < make_ms, [load_ms, make_ms])
	var presets := FileAccess.get_file_as_string("res://export_presets.cfg")
	var filters := RegEx.create_from_string('(?m)^include_filter="([^"]*)"').search_all(presets)
	ok("4. in every export (%d presets)" % filters.size(), filters.size() >= 3 and filters.all(func(m): return m.get_string(1).contains("ui/tex3d/*.bin")))
	print("%d failed" % fails if fails else "all passed")
	quit(1 if fails else 0)
