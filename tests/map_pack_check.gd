# One map in a file (core/map_pack.gd; Gabe's ask, 2026-12-21: prep on his PC, play from the laptop).
# Exported here, brought in on "another device" (an empty maps list, its own Monsters folder): as a new
# map, beside the one already there (Keep both), and in its place (Replace). The DM's own monster used
# on the map comes along; one the other device already has keeps its own stat block.
# godot --headless --path . -s res://tests/map_pack_check.gd   (tests/all.sh gives it a HOME of its own)
extends SceneTree

const MapPack := preload("res://core/map_pack.gd")
const MP := preload("res://core/map_photo.gd")
const Monsters := preload("res://core/monsters.gd")
const MapView := preload("res://ui/map_view.gd")
const Themes := preload("res://ui/themes.gd")
const TableNet := preload("res://core/table_net.gd")

var failed := 0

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

func _find(n, name: String) -> Node:
	return n.find_child(name, true, false) if n != null and is_instance_valid(n) else null

func _texts(n) -> String:
	return " | ".join(n.find_children("*", "Label", true, false).map(func(l): return str(l.text))) if n != null and is_instance_valid(n) else ""

func _view(prof: Dictionary) -> Control:
	var mv = MapView.new().setup(prof, Themes.get_theme("obsidian"))
	mv.on_save = func(): pass
	mv.on_new = func(): pass
	root.add_child(mv)
	mv.size = Vector2(1200, 800)
	await _frames(4)
	return mv

func _initialize() -> void:
	_run.call_deferred()

# As JSON gives it back (whole numbers as 1.0), so a record compares with one read from a file.
func _j(x):
	return JSON.parse_string(JSON.stringify(x))

# A folder of the check's own, emptied (only ever under /tmp).
func _rm_tree(path: String) -> void:
	if not path.begins_with("/tmp/") or not DirAccess.dir_exists_absolute(path):
		return
	for d in DirAccess.get_directories_at(path):
		_rm_tree(path.path_join(d))
	for f in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path.path_join(f))
	DirAccess.remove_absolute(path)

func _write(path: String, text: String) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(text)
	f.close()

func _run() -> void:
	var home := OS.get_environment("HOME")
	if not home.begins_with("/tmp"):
		print("FAIL the check's HOME isn't under /tmp: it would write into the app's own folders")
		quit(1)
		return
	var E := home.path_join("map_pack")
	_rm_tree(E)  # a run before this one's
	for f in DirAccess.get_files_at(MP.maps_dir()):
		if f.begins_with("map-20261205-203000"):
			DirAccess.remove_absolute(MP.maps_dir().path_join(f))
	# This device: a map picture, the DM's own monster (and one the map doesn't use), its picture.
	DirAccess.make_dir_recursive_absolute(MP.maps_dir())
	var pic := MP.maps_dir().path_join("map-20261205-203000.png")
	var img := Image.create(60, 40, false, Image.FORMAT_RGB8)
	img.fill(Color(0.4, 0.3, 0.2))
	img.save_png(pic)
	Monsters.dir = E.path_join("mons1")
	_write(Monsters.dir.path_join("monsters.json"), JSON.stringify({"gruk-the-ogre": {"name": "Gruk the Ogre", "hp": 59, "ac": 11},
		"unused-thing": {"name": "Unused Thing", "hp": 1}}))
	img.save_png(Monsters.dir.path_join("gruk-the-ogre.png"))
	Monsters.forget()
	var rec := {"map": pic, "photo": "/somewhere/on/this/phone.jpg", "at": "2026-12-05 20:30:00", "edited": "2026-12-20T21:40:00Z",
		"table": "Tamsin's table", "from": "ddb-1", "copied": "x",
		"grid": {"x": 0.0, "y": 0.0, "w": 0.05, "h": 0.05, "across": 20, "down": 20, "feet": 5},
		"walls": [[1, 1, 5, 1]], "fog": true, "rooms": [{"id": "r1", "name": "Crypt"}],
		"tokens": [{"name": "Kenny (Bandit)", "art": "bandit", "ed": "2014", "c": 3, "r": 4, "hp": 7, "conds": ["Prone"]},
			{"name": "Gruk", "art": "gruk-the-ogre", "ed": "2014", "c": 5, "r": 5, "hp": 40}],
		"roster": [{"key": "bandit", "ed": "2014"}], "encounters": [{"id": "en1", "name": "Ambush", "who": [{"key": "gruk-the-ogre", "ed": "2014", "n": 1}]}],
		"npcs": [{"id": "np1", "name": "Old Moll", "key": "commoner", "ed": "2014"}], "loot": [{"id": "lt1", "name": "Crypt", "rows": []}],
		"dm_notes": [{"id": "nt1", "text": "Put 2 bandits and a witch in here", "x": 4.5, "y": 2.0}]}

	ok("the map's monsters: tokens, roster, encounters, NPCs", MapPack.used_monsters(rec).size() == 3 and "gruk-the-ogre" in MapPack.used_monsters(rec) and "commoner" in MapPack.used_monsters(rec), MapPack.used_monsters(rec))
	ok("its file's name: the date it's named by", MapPack.file_name(rec) == "Map 2026-12-05 20-30.zip", MapPack.file_name(rec))
	var out := E.path_join("out").path_join(MapPack.file_name(rec))
	DirAccess.make_dir_recursive_absolute(out.get_base_dir())
	ok("Export: the file is written", MapPack.export_map(rec, out) == "" and FileAccess.file_exists(out), MapPack.export_map(rec, out))
	ok("Export of a map whose picture isn't here: says so", MapPack.export_map({"map": "/nope/x.png"}, E.path_join("out/x.zip")).contains("isn't on this device"))
	var z := ZIPReader.new()
	z.open(out)
	var names := z.get_files()
	z.close()
	ok("…it holds map.json, the picture and the own monster's picture", "map.json" in names and "picture/map-20261205-203000.png" in names and "monsters/gruk-the-ogre.png" in names, names)

	var pack := MapPack.read(out)
	ok("Read: no error", pack.get("error", "?") == "", pack.get("error"))
	var r: Dictionary = pack.get("record", {})
	ok("…no paths of this device, nor where it came from", not r.has("map") and not r.has("photo") and not r.has("table") and not r.has("from") and str(r.get("file", "")) == "map-20261205-203000.png", r.keys())
	ok("…everything the DM made on it", r.get("walls") == _j(rec.walls) and r.get("dm_notes") == _j(rec.dm_notes) and (r.get("tokens") as Array).size() == 2 and r.tokens[0].get("conds") == ["Prone"] and r.get("npcs") == _j(rec.npcs) and r.get("loot") == _j(rec.loot), r)
	ok("…the own monster used, not the unused one nor the app's", pack.monsters.get("2014", {}).has("gruk-the-ogre") and not pack.monsters.get("2014", {}).has("unused-thing") and not pack.monsters.get("2014", {}).has("bandit"), pack.monsters)

	# The other device: an empty list, the picture not there, its own empty Monsters folder.
	DirAccess.remove_absolute(pic)
	Monsters.dir = E.path_join("mons2")
	Monsters.forget()
	var maps := []
	ok("nothing the same here", MapPack.same(maps, pack).is_empty())
	var got := MapPack.import_map(maps, pack, "add")
	ok("Import: no error", got.get("error", "?") == "", got.get("error"))
	ok("…the map is first in the list, its picture saved", maps.size() == 1 and FileAccess.file_exists(str(maps[0].get("map", ""))) and str(maps[0].map).get_file() == "map-20261205-203000.png", maps)
	ok("…the DM's own, not a table's", not maps[0].has("table") and not maps[0].has("file") and str(maps[0].get("photo", "x")) == "", maps[0].keys())
	ok("…tokens, encounters, NPCs and notes as they were", maps[0].tokens == r.tokens and maps[0].encounters == _j(rec.encounters) and maps[0].npcs == _j(rec.npcs) and maps[0].dm_notes == _j(rec.dm_notes), maps[0])
	ok("…Gruk is one of this device's own monsters now, with his picture", got.get("added") == ["gruk-the-ogre"] and int(Monsters.stats("gruk-the-ogre", "2014").get("hp", 0)) == 59
		and FileAccess.file_exists(Monsters.dir.path_join("gruk-the-ogre.png")), [got, Monsters.stats("gruk-the-ogre", "2014")])

	# The DM changes Gruk here; the same file again, kept beside it.
	_write(Monsters.dir.path_join("monsters.json"), JSON.stringify({"gruk-the-ogre": {"name": "Gruk the Ogre", "hp": 80, "ac": 11}}))
	Monsters.forget()
	pack = MapPack.read(out)
	ok("the same map is found here", MapPack.same(maps, pack) == maps[0])
	got = MapPack.import_map(maps, pack, "both")
	ok("Keep both: two maps, the new one first, under a name of its own", maps.size() == 2 and str(maps[0].map).get_file() == "map-20261205-203000-2.png" and FileAccess.file_exists(str(maps[0].map)) and FileAccess.file_exists(str(maps[1].map)), maps.map(func(x): return str(x.map).get_file()))
	ok("…labelled as the file's copy", str(maps[0].get("label", "")) == MapPack.LABEL and not maps[1].has("label"))
	ok("…Gruk keeps this device's changes (80 HP)", got.get("kept") == ["gruk-the-ogre"] and int(Monsters.stats("gruk-the-ogre", "2014").get("hp", 0)) == 80, [got, Monsters.stats("gruk-the-ogre", "2014")])

	# Replace: the older one gives way, in its place.
	pack = MapPack.read(out)
	var older: Dictionary = maps[1]
	older.tokens = []
	got = MapPack.import_map(maps, pack, "replace")
	ok("Replace: still two maps, the file's in the old one's place", maps.size() == 2 and (maps[1].tokens as Array).size() == 2 and str(maps[1].map).get_file() == "map-20261205-203000.png", maps.map(func(x): return [str(x.map).get_file(), (x.tokens as Array).size()]))

	# Files that aren't maps.
	_write(E.path_join("out/notes.zip"), "hello")
	ok("a file that isn't a map: says so", str(MapPack.read(E.path_join("out/notes.zip")).get("error", "")).contains("isn't a map"))
	var zp := ZIPPacker.new()
	zp.open(E.path_join("out/new.zip"))
	zp.start_file("map.json")
	zp.write_file(JSON.stringify({"format": "cc-map", "version": 99, "record": {"file": "a.png"}}).to_utf8_buffer())
	zp.close_file()
	zp.close()
	ok("a map from a newer app: says to update", str(MapPack.read(E.path_join("out/new.zip")).get("error", "")).contains("newer version"))
	var re := RegEx.create_from_string("^(Sun|Mon|Tue|Wed|Thu|Fri|Sat) \\d+ (Jan|Feb|Mar|Apr|May|Jun|Jul|Aug|Sep|Oct|Nov|Dec), \\d\\d:\\d\\d$")
	ok("when each was changed, as the DM reads it", re.search(MapPack.changed(rec)) != null and re.search(MapPack.changed({"at": "2026-12-05 20:30:00"})) != null, [MapPack.changed(rec), MapPack.changed({"at": "2026-12-05 20:30:00"})])
	ok("which is newer", MapPack.newer({"edited": "2026-12-20T21:40:00Z"}, {"edited": "2026-12-21T10:05:00Z"}) == 1 and MapPack.newer(rec, rec) == 0)
	ok("what a map holds, in a line or two", MapPack.summary(rec)[0] == "20 × 20 squares, 2 tokens" and str(MapPack.summary(rec)[1]).contains("1 encounter"), MapPack.summary(rec))

	# ---- The DM's Maps list (the user's pick A, 2026-12-21) ----
	for f in DirAccess.get_files_at(MP.maps_dir()):
		if f.begins_with("map-20261205-203000"):
			DirAccess.remove_absolute(MP.maps_dir().path_join(f))
	img.save_png(pic)
	var rec2: Dictionary = rec.duplicate(true)
	rec2.erase("table")
	var dm := {"kind": "dm", "identity": {"name": "Gabe"}, "maps": [rec2]}
	var mv = await _view(dm)
	mv._maps_menu()
	await _frames()
	ok("the DM's Maps list: Export this map (the open one) and Import a map", _find(mv._pop_node, "ExportMap") != null and _find(mv._pop_node, "ImportMap") != null, _texts(mv._pop_node))
	mv._close_pop()
	var player := {"identity": {"name": "Eri"}, "maps": [rec2.duplicate(true)]}
	var pv = await _view(player)
	pv._maps_menu()
	await _frames()
	ok("…a player's: neither", _find(pv._pop_node, "ExportMap") == null and _find(pv._pop_node, "ImportMap") == null and _texts(pv._pop_node).contains("Remove this map"), _texts(pv._pop_node))
	pv.queue_free()
	var out2 := E.path_join("out/from-the-list.zip")
	ok("Export from the list: written, and said where", mv.export_to(rec2, out2.trim_suffix(".zip")) == "" and FileAccess.file_exists(out2) and _texts(mv).contains("Saved from-the-list.zip"), _texts(mv))
	mv.queue_free()
	await _frames()

	# The laptop: no maps yet, so no Maps list: Import a map is on the empty card.
	DirAccess.remove_absolute(pic)
	Monsters.dir = E.path_join("mons3")
	Monsters.forget()
	var dm2 := {"kind": "dm", "identity": {"name": "Gabe"}, "maps": []}
	var lv = await _view(dm2)
	ok("a DM with no maps: Import a map on the empty card", _find(lv, "ImportMap") != null, _texts(lv))
	lv.import_from(out2)
	await _frames(4)
	ok("Import: the map is in, and open", dm2.maps.size() == 1 and MP.map_file(lv.current()) == "map-20261205-203000.png" and FileAccess.file_exists(str(dm2.maps[0].map)), dm2.maps)
	ok("…and says what came", _texts(lv).contains("Imported the map: 2 tokens, 1 of your own monster."), _texts(lv))
	lv.import_from(out2)
	await _frames()
	var ask: Node = _find(lv._pop_node, "ImportAsk")
	ok("the same file again: asks, with Replace and Keep both", ask != null and _find(ask, "ImportReplace") != null and _find(ask, "ImportBoth") != null and _texts(ask).contains("On this device") and _texts(ask).contains("In the file"), _texts(lv._pop_node))
	if ask != null and _find(ask, "ImportBoth") != null:
		tap(_find(ask, "ImportBoth"))
	await _frames(4)
	ok("Keep both: two maps, the file's copy open", dm2.maps.size() == 2 and str(lv.current().get("label", "")) == MapPack.LABEL, dm2.maps.map(func(x): return str(x.map).get_file()))
	# Replace: a fight saved on the old copy goes with it (the user, 2026-12-21: "removing active combat
	# from a map is a good idea too"); another map's stays.
	var file := "map-20261205-203000.png"
	var saved := {"at": 1.0, "fight": {"on": true, "round": 2, "list": [{"name": "Gruk", "init": 12}]}, "held": []}
	TableNet._fights_write({file: saved, "map-other.png": saved})
	ok("(a fight is saved on that map, and on another)", TableNet.fights_saved().has(file) and TableNet.fights_saved().has("map-other.png"), TableNet.fights_saved().keys())
	lv._which = file
	lv.refresh()
	lv.import_from(out2)
	await _frames()
	ask = _find(lv._pop_node, "ImportAsk")
	ok("…the question says a saved fight goes with Replace", ask != null and _texts(ask).contains("a fight saved on it"), _texts(ask))
	if ask != null and _find(ask, "ImportReplace") != null:
		tap(_find(ask, "ImportReplace"))
	await _frames(4)
	ok("Replace: that map's saved fight is gone, the other map's stays", dm2.maps.size() == 2 and not TableNet.fights_saved().has(file) and TableNet.fights_saved().has("map-other.png"), TableNet.fights_saved().keys())

	# Name this map (the user's pick A, 2026-12-21, mockups/shots/app/map-name-options.jpg).
	ok("(the replaced map is open)", MP.map_file(lv.current()) == file, MP.map_file(lv.current()))
	lv._open_maps()
	await _frames()
	var rn: Node = _find(lv._pop_node, "RenameMap")
	ok("the open map's row: Name this map", rn != null and _texts(rn) == "Name this map", _texts(lv._pop_node))
	if rn != null:
		tap(rn)
	await _frames()
	var box: Node = _find(lv._pop_node, "MapName")
	ok("…tapped: a box for it, the date as its hint", box is LineEdit and box.placeholder_text == "2026-12-05 20:30", box)
	if box is LineEdit:
		box.text = "  Goblin cave  "
		box.text_submitted.emit(box.text)
	await _frames()
	ok("…kept: the list's title is the name, its date under it", str(lv.current().get("name", "")) == "Goblin cave" and _texts(lv._pop_node).contains("Goblin cave | 2026-12-05 20:30 · 20 × 20"), _texts(lv._pop_node))
	ok("…the chip says Rename now", _texts(_find(lv._pop_node, "RenameMap")) == "Rename", _texts(lv._pop_node))
	ok("…the top bar says it", _texts(lv._bar).contains("Goblin cave · 20 × 20"), _texts(lv._bar))
	ok("…saved (the map was changed)", str(lv.current().get("edited", "")) > "2026-12-21", lv.current().get("edited"))
	ok("its exported file is named by it", MapPack.file_name(lv.current()) == "Goblin cave.zip", MapPack.file_name(lv.current()))
	ok("…without the letters Windows won't have", MapPack.file_name({"name": "Lair: the end?", "at": "2026-12-05 20:30:00"}) == "Lair- the end-.zip", MapPack.file_name({"name": "Lair: the end?"}))
	ok("the players never get the name (the table's copy), the DM's file does", not MP.table_record(lv.current()).has("name") and str(MP.shared_record(lv.current()).get("name", "")) == "Goblin cave")
	var lv_out := E.path_join("out/named.zip")
	MapPack.export_map(lv.current(), lv_out)
	ok("…and it comes in with the map on the other device", str(MapPack.read(lv_out).get("record", {}).get("name", "")) == "Goblin cave")
	ok("the top bar short of room: the name cut to 14 letters", MapView._short_title({"name": "The Sunless Citadel, level 2"}) == "The Sunless Ci…" and MapView._short_title({"name": "Goblin cave"}) == "Goblin cave" and MapView._short_title({"at": "2026-12-11 20:00:00"}) == "12-11 20:00")
	lv.rename_map(lv.current(), "x".repeat(60))
	ok("a name is 40 letters at most", str(lv.current().get("name", "")).length() == 40)
	lv.rename_map(lv.current(), "   ")
	ok("an empty box: no name, the date again", not lv.current().has("name") and _texts(lv._bar).contains("12-05 20:30 · 20 × 20"), [lv.current().get("name"), _texts(lv._bar)])
	lv._close_pop()

	# Remove this map: a fight saved on it goes too.
	TableNet._fights_write({file: saved, "map-other.png": saved})
	lv._open_maps()
	await _frames()
	var rm: Node = _find(lv._pop_node, "RemoveMap")
	if rm != null:
		tap(rm)
	await _frames()
	rm = _find(lv._pop_node, "RemoveMap")
	if rm != null:
		tap(rm)
	await _frames(4)
	ok("Remove this map: gone, its saved fight too, the other map's stays", dm2.maps.size() == 1 and not dm2.maps.any(func(x): return MP.map_file(x) == file) and not TableNet.fights_saved().has(file) and TableNet.fights_saved().has("map-other.png"), [dm2.maps.map(func(x): return MP.map_file(x)), TableNet.fights_saved().keys()])
	TableNet._fights_write({})
	# The file comes in again (the list has two again: the -2 copy and this).
	lv.import_from(out2)
	await _frames(4)
	if _find(lv._pop_node, "ImportAsk") != null:
		tap(_find(lv._pop_node, "ImportBoth"))
		await _frames(4)

	# Hosting, with the first one on the table: no Replace.
	var net = TableNet.get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.save_cb = func(): pass
	net.ch = dm2
	net.role = "host"
	net.shared_file = "map-20261205-203000.png"
	lv.import_from(out2)
	await _frames()
	ask = _find(lv._pop_node, "ImportAsk")
	ok("…the map on the table now: Keep both only, and why", ask != null and _find(ask, "ImportReplace") == null and _find(ask, "ImportBoth") != null and _texts(ask).contains("on the table now"), _texts(lv._pop_node))
	lv._close_pop()
	# A fight on it, with another map on the table: no Replace, no Remove (the fight plays on its tokens).
	net.shared_file = "map-other.png"
	net.fight = {"on": true, "round": 1, "list": [{"name": "Gruk", "init": 12}]}
	net._fight_map = file
	lv._which = file
	lv._peek = true
	lv.import_from(out2)
	await _frames()
	ask = _find(lv._pop_node, "ImportAsk")
	ok("…a fight on that map now: Keep both only, and why", ask != null and _find(ask, "ImportReplace") == null and _texts(ask).contains("A fight is on it now"), _texts(lv._pop_node))
	lv._close_pop()
	lv._open_maps()
	await _frames()
	ok("…and its row has no Remove this map", MP.map_file(lv.current()) == file and _find(lv._pop_node, "RemoveMap") == null and _find(lv._pop_node, "RenameMap") != null, _texts(lv._pop_node))
	lv._close_pop()
	net.fight = {}
	net._fight_map = ""
	net.role = ""
	net.shared_file = ""
	lv.queue_free()
	await _frames()
	Monsters.dir = ""
	Monsters.forget()
	print("map_pack_check: %s" % ("all passed" if failed == 0 else "%d failed" % failed))
	quit(1 if failed else 0)
