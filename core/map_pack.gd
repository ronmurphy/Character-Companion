# One map in a file, to carry it to another device: Gabe preps a map on his PC and plays it from the
# laptop at the table (the user, 2026-12-21; the user's pick A, mockups/shots/app/map-export-options.jpg:
# Export this map and Import a map in the Maps list). Step 1 of the Export / Import plan in TASKLIST
# (step 2: Adventures, several maps together, with the same file inside).
# The file is a zip:
#   map.json              {"format": "cc-map", "version": 1, "exported": "…Z", "record": the map's record
#                         (MP.shared_record: no paths of this device), "monsters": {"2014": {key: stat block},
#                         "2024": {…}}: the DM's own monsters (Monsters/monsters.json) used on the map}
#   picture/<file>        the map's picture
#   monsters/<key>.<ext>  the DM's own pictures for the monsters used on it (Monsters/)
# The record holds the grid, walls, doors, rooms, light, fog, tokens with their HP and conditions, and the
# DM's lists and the map's name (map_photo.gd DM_ONLY: roster, encounters, loot, NPCs, notes, name). Not in the file: a fight in
# progress (user://table_fight.json), house rules and the rules year (user://table.cfg, set on each
# device), the players' characters.
extends RefCounted

const MP := preload("res://core/map_photo.gd")
const Monsters := preload("res://core/monsters.gd")
const Edition := preload("res://core/edition.gd")

const FORMAT := "cc-map"
const VERSION := 1
const LABEL := "the file's copy"  # a map kept beside the one already here (Keep both): the Maps list says so
const PIC_EXT := ["png", "jpg", "jpeg", "webp"]

# The monsters a map names: its tokens' pictures, its roster, its encounters, its NPCs.
static func used_monsters(rec: Dictionary) -> Array:
	var keys := {}
	for tk in rec.get("tokens", []) if rec.get("tokens") is Array else []:
		if tk is Dictionary and str(tk.get("art", "")) != "":
			keys[str(tk.art)] = true
	for e in rec.get("roster", []) if rec.get("roster") is Array else []:
		if e is Dictionary and str(e.get("key", "")) != "":
			keys[str(e.key)] = true
	for en in rec.get("encounters", []) if rec.get("encounters") is Array else []:
		if en is Dictionary and en.get("who") is Array:
			for w in en.who:
				if w is Dictionary and str(w.get("key", "")) != "":
					keys[str(w.key)] = true
	for n in rec.get("npcs", []) if rec.get("npcs") is Array else []:
		if n is Dictionary and str(n.get("key", "")) != "":
			keys[str(n.key)] = true
	return keys.keys()

# A file name for the map: its name ("Goblin cave.zip"), else the date it's named by in the Maps list
# ("Map 2026-12-05 20-30.zip"). Not the characters Windows won't have in a file's name.
static func file_name(rec: Dictionary) -> String:
	var n := str(rec.get("name", "")).strip_edges()
	for c in ["/", "\\", ":", "*", "?", "\"", "<", ">", "|"]:
		n = n.replace(c, "-")
	n = n.strip_edges().rstrip(".")
	if n != "":
		return n + ".zip"
	var at := str(rec.get("at", ""))
	return ("Map " + at.substr(0, 16).replace(":", "-") if at.length() >= 16 else "Map") + ".zip"

# Writes the map's file at path. "" when done, else why not, in the DM's words.
static func export_map(rec: Dictionary, path: String) -> String:
	var pic := str(rec.get("map", ""))
	if pic == "" or not FileAccess.file_exists(pic):
		return "This map's picture isn't on this device, so it can't go in a file."
	var out := MP.shared_record(rec)
	# A table's map (one a host sent) becomes the DM's own on the other device; where it was copied from
	# (ui/dm_home.gd) means nothing there.
	for k in ["table", "from", "copied", "label", "veils"]:
		out.erase(k)
	var used := used_monsters(rec)
	var mons := {}
	for y in Edition.EDITIONS:
		mons[y] = {}
		for pair in Monsters.mine_in(y):
			if pair[0] in used:
				mons[y][pair[0]] = pair[1]
	# Built in the app's own folder, then copied where the DM chose: a picker's place may be a link
	# (Android's content://) that only FileAccess writes.
	var tmp := "user://cc-map-export.zip"
	var zip := ZIPPacker.new()
	var err := zip.open(tmp)
	if err != OK:
		return "The file couldn't be made (%s)." % error_string(err)
	var files := {"map.json": JSON.stringify({"format": FORMAT, "version": VERSION, "exported": Time.get_datetime_string_from_system(true, true) + "Z",
		"record": out, "monsters": mons}, "\t").to_utf8_buffer(), "picture/" + pic.get_file(): FileAccess.get_file_as_bytes(pic)}
	for key in used:
		for ext in PIC_EXT:
			var p := Monsters.my_dir().path_join("%s.%s" % [key, ext])
			if FileAccess.file_exists(p):
				files["monsters/%s.%s" % [key, ext]] = FileAccess.get_file_as_bytes(p)
				break
	for name in files:
		zip.start_file(name)
		zip.write_file(files[name])
		zip.close_file()
	zip.close()
	var bytes := FileAccess.get_file_as_bytes(tmp)
	DirAccess.remove_absolute(tmp)
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return "The file couldn't be saved there (%s)." % error_string(FileAccess.get_open_error())
	f.store_buffer(bytes)
	f.close()
	return ""

# Reads a map's file: {"error": "" or why not, "record", "monsters", "file" (the picture's name),
# "exported", "zip" (a copy in the app's own folder, for import_map)}.
static func read(path: String) -> Dictionary:
	var bytes := FileAccess.get_file_as_bytes(path)
	if bytes.is_empty():
		return {"error": "That file couldn't be read."}
	var tmp := "user://cc-map-import.zip"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return {"error": "That file couldn't be read."}
	f.store_buffer(bytes)
	f.close()
	var z := ZIPReader.new()
	if z.open(tmp) != OK:
		return {"error": "That file isn't a map from Character Companion."}
	var names := z.get_files()
	var d = JSON.parse_string(z.read_file("map.json").get_string_from_utf8()) if "map.json" in names else null
	if not (d is Dictionary) or d.get("format") != FORMAT or not (d.get("record") is Dictionary):
		z.close()
		return {"error": "That file isn't a map from Character Companion."}
	if int(d.get("version", 0)) > VERSION:
		z.close()
		return {"error": "That map was made by a newer version of the app: update this one first."}
	var file := MP.map_file(d.record).get_file()
	var ok_name := file != "" and file.is_valid_filename() and file.get_extension().to_lower() in PIC_EXT
	var has_pic := ("picture/" + file) in names
	z.close()
	if not ok_name or not has_pic:
		return {"error": "The map's picture is missing from that file."}
	return {"error": "", "record": d.record, "monsters": d.get("monsters", {}) if d.get("monsters") is Dictionary else {},
		"file": file, "exported": str(d.get("exported", "")), "zip": tmp}

# The map already here with the same picture (the key every device knows a map by), or {}.
static func same(maps: Array, pack: Dictionary) -> Dictionary:
	for r in maps:
		if r is Dictionary and MP.map_file(r) == str(pack.get("file", "")) and FileAccess.file_exists(str(r.get("map", ""))):
			return r
	return {}

# Brings the file's map in. how: "add" (not here yet), "replace" (the one here gives way: its tokens,
# fog and lists) or "both" (the file's beside it, its picture under a name of its own).
# {"error", "record" (the new one, in maps), "added": [monster keys added], "kept": [ones already here]}.
static func import_map(maps: Array, pack: Dictionary, how: String) -> Dictionary:
	var z := ZIPReader.new()
	if z.open(str(pack.get("zip", ""))) != OK:
		return {"error": "That file couldn't be read again."}
	var dir := MP.maps_dir()
	DirAccess.make_dir_recursive_absolute(dir)
	var name: String = pack.file
	if how == "both":
		var n := 2
		while FileAccess.file_exists(dir.path_join(name)):
			name = "%s-%d.%s" % [str(pack.file).get_basename(), n, str(pack.file).get_extension()]
			n += 1
	var dest := dir.path_join(name)
	var f := FileAccess.open(dest, FileAccess.WRITE)
	if f == null:
		z.close()
		return {"error": "The map's picture couldn't be saved on this device (%s)." % error_string(FileAccess.get_open_error())}
	f.store_buffer(z.read_file("picture/" + str(pack.file)))
	f.close()
	var rec := MP.local_record(pack.record, dest)
	for k in ["table", "from", "copied", "label", "veils"]:
		rec.erase(k)
	if how == "both":
		rec["label"] = LABEL
	var old := same(maps, pack) if how == "replace" else {}
	if not old.is_empty():
		maps[maps.find(old)] = rec
	else:
		maps.push_front(rec)
		if maps.size() > MP.MAPS_KEPT:
			maps.resize(MP.MAPS_KEPT)
	var got := _add_monsters(z, pack.get("monsters", {}))
	z.close()
	DirAccess.remove_absolute(str(pack.zip))
	return {"error": "", "record": rec, "added": got[0], "kept": got[1], "monsters_note": got[2]}

# The file's own monsters into Monsters/monsters.json: the ones not here yet. One already here (the same
# key) keeps this device's stat block, as the DM may have changed it here. Their pictures likewise.
# [added keys, kept keys, a note when they couldn't be written].
static func _add_monsters(z: ZIPReader, mons: Dictionary) -> Array:
	var have := {}
	var incoming := {}  # key → {year: block}
	for y in Edition.EDITIONS:
		have[y] = {}
		for pair in Monsters.mine_in(y):
			have[y][pair[0]] = true
		if mons.get(y) is Dictionary:
			for k in mons[y]:
				if mons[y][k] is Dictionary and str(k) != "" and not str(k).begins_with("_"):
					if not incoming.has(str(k)):
						incoming[str(k)] = {}
					incoming[str(k)][y] = mons[y][k]
	if incoming.is_empty():
		return [[], [], ""]
	if Monsters.blocked():
		return [[], [], "Your own monsters in it need file access on this device (Monsters on the DM's page)."]
	var dir := Monsters.my_dir()
	DirAccess.make_dir_recursive_absolute(dir)
	var path := dir.path_join("monsters.json")
	var u = {}
	if FileAccess.file_exists(path):
		u = JSON.parse_string(FileAccess.get_file_as_string(path))
		if not (u is Dictionary):
			return [[], [], "Your monsters.json couldn't be read, so its monsters weren't added."]
	# Plain entries count for both years: in "monsters" when the file has it (its top level is then only
	# the year sections), else at the top (core/monsters.gd mine_in).
	var plain: Dictionary = u.monsters if u.get("monsters") is Dictionary else u
	var added := []
	var kept := []
	for k in incoming:
		var by: Dictionary = incoming[k]
		if Edition.EDITIONS.all(func(y): return have[y].has(k)) or (by.size() == 1 and have[by.keys()[0]].has(k)):
			kept.append(k)
			continue
		var b14 = by.get("2014")
		var b24 = by.get("2024")
		if b14 != null and b24 != null and JSON.stringify(b14) == JSON.stringify(b24):
			plain[k] = b14
		else:
			for y in by:
				if have[y].has(k):
					continue
				if not (u.get(y) is Dictionary):
					u[y] = {}
				u[y][k] = by[y]
		added.append(k)
	for name in z.get_files():
		if name.begins_with("monsters/") and name.get_file().get_basename() in added:
			var file := name.get_file()
			if file.is_valid_filename() and file.get_extension().to_lower() in PIC_EXT and not FileAccess.file_exists(dir.path_join(file)):
				var pf := FileAccess.open(dir.path_join(file), FileAccess.WRITE)
				if pf != null:
					pf.store_buffer(z.read_file(name))
					pf.close()
	if not added.is_empty():
		var f := FileAccess.open(path, FileAccess.WRITE)
		if f == null:
			return [[], kept, "Its monsters couldn't be written to Monsters/monsters.json."]
		f.store_string(JSON.stringify(u, "\t"))
		f.close()
		Monsters.forget()
		Monsters._my_files = null
	return [added, kept, ""]

# When a map was last changed, for the DM to compare: "Sun 20 Dec, 21:40" (this device's time).
static func changed(rec: Dictionary) -> String:
	var e := str(rec.get("edited", ""))
	var unix := 0
	if e.ends_with("Z"):
		unix = Time.get_unix_time_from_datetime_string(e.trim_suffix("Z")) + int(Time.get_time_zone_from_system().get("bias", 0)) * 60
	elif str(rec.get("at", "")) != "":
		unix = Time.get_unix_time_from_datetime_string(str(rec.at).replace(" ", "T"))
	if unix <= 0:
		return "when isn't known"
	var d := Time.get_datetime_dict_from_unix_time(unix)
	var days := ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]
	var months := ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
	return "%s %d %s, %02d:%02d" % [days[int(d.weekday)], int(d.day), months[int(d.month) - 1], int(d.hour), int(d.minute)]

# The newer of two records by when each was changed (for "(newer)" by one of them): 1 the file's, -1 here's, 0 alike.
static func newer(here: Dictionary, theirs: Dictionary) -> int:
	var a := _stamp(here)
	var b := _stamp(theirs)
	return 0 if a == b else (1 if b > a else -1)

static func _stamp(rec: Dictionary) -> int:
	var e := str(rec.get("edited", ""))
	if e.ends_with("Z"):
		return Time.get_unix_time_from_datetime_string(e.trim_suffix("Z"))
	return Time.get_unix_time_from_datetime_string(str(rec.get("at", "")).replace(" ", "T")) if str(rec.get("at", "")) != "" else 0

# What a map holds, in a line or three: "9 tokens · 3 encounters", "NPCs 5 · loot tables 2".
static func summary(rec: Dictionary) -> Array:
	var n := func(k: String) -> int: return (rec.get(k) as Array).size() if rec.get(k) is Array else 0
	var g: Dictionary = rec.get("grid", {}) if rec.get("grid") is Dictionary else {}
	var out := ["%d × %d squares, %d token%s" % [int(g.get("across", 0)), int(g.get("down", 0)), n.call("tokens"), "" if n.call("tokens") == 1 else "s"]]
	var lists := []
	for pair in [["encounters", "encounter"], ["npcs", "NPC"], ["loot", "loot table"], ["dm_notes", "note"], ["walls", "wall"], ["rooms", "room"]]:
		var c: int = n.call(pair[0])
		if c > 0:
			lists.append("%d %s%s" % [c, pair[1], "" if c == 1 else "s"])
	if not lists.is_empty():
		out.append(" · ".join(lists.slice(0, 3)))
	if lists.size() > 3:
		out.append(" · ".join(lists.slice(3)))
	return out
