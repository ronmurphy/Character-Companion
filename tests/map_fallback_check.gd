# A map from the table that the maps folder won't take goes into the app's own folder (the phone,
# 2026-12-14: reinstalled that morning, it joined the laptop's table and the map never came, "The
# DM hasn't put a map on the table yet": Documents still had the old install's copy of the same map,
# which Android doesn't let a new install see or write over).
#   godot --headless --path app -s res://tests/map_fallback_check.gd -- OUTDIR
extends SceneTree

const Net := preload("res://core/table_net.gd")
const MP := preload("res://core/map_photo.gd")

const FILE := "Beastly 2026-12-09 2203 map.jpg"

var fails := 0

func ok(what: String, cond: bool, got = null) -> void:
	if cond:
		print("PASS ", what)
	else:
		fails += 1
		print("FAIL ", what, "" if got == null else ": got %s" % [got])

func _initialize() -> void:
	var out: String = OS.get_cmdline_user_args()[0]
	var docs := out.path_join("Documents/CharacterCompanion/Maps")
	MP.own_maps = out.path_join("own_maps")
	# The old install's file, as the new one finds it: there, and not to be written over (a folder
	# by its name does the same on a computer).
	DirAccess.make_dir_recursive_absolute(docs.path_join(FILE))
	var img := Image.create(16, 16, false, Image.FORMAT_RGB8)
	img.fill(Color.DARK_GREEN)
	var data := Marshalls.raw_to_base64(img.save_jpg_to_buffer())

	var net = Net.new()
	net.maps_dir = docs
	net.save_cb = func(): pass
	net.table_name = "Beastly's table"
	net.ch = {"id": "ddb-7", "maps": []}
	net._got_map({"rec": {"file": FILE, "tokens": [], "grid": {"x": 0.0, "y": 0.0, "w": 0.1}}, "data": data})
	var rec: Dictionary = net.host_rec()
	ok("the table's map is the one shown", net.shared_file == FILE, net.shared_file)
	ok("kept in the app's own folder, Documents not taking it", str(rec.get("map", "")) == MP.own_maps.path_join(FILE), rec.get("map"))
	ok("…and the picture is there", FileAccess.file_exists(str(rec.get("map", ""))) and Image.load_from_file(str(rec.get("map", ""))) != null)
	net._got_map({"rec": {"file": FILE, "tokens": []}, "data": ""})  # sent again, no picture
	ok("sent again without its picture: still found in the app's folder", str(net.host_rec().get("map", "")) == MP.own_maps.path_join(FILE), net.host_rec().get("map"))
	net._got_map({"rec": {"file": "Beastly 2026-12-14 2010 map.jpg", "tokens": []}, "data": data})
	ok("a map Documents can take still goes there", str(net.host_rec().get("map", "")) == docs.path_join("Beastly 2026-12-14 2010 map.jpg"), net.host_rec().get("map"))
	ok("write_received: the path written", MP.write_received(docs, "x.png", PackedByteArray([1, 2, 3])) == docs.path_join("x.png"))
	for src in ["res://core/plasma_link.gd", "res://core/table_net.gd"]:
		var code := FileAccess.get_file_as_string(src)
		ok("%s saves received maps through write_received" % src.get_file(), code.contains("write_received(") and not code.contains("_write(p, b3)"))
	net.free()
	print("map_fallback: %d failed" % fails)
	quit(1 if fails else 0)
