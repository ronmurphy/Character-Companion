# Characters kept for after an uninstall (core/backup.gd; the user's pick A, 2026-12-14): each save
# keeps a copy in Documents/CharacterCompanion/Characters, and an empty list offers them back.
#   godot --headless --path app -s res://tests/backup_check.gd -- OUTDIR
extends SceneTree

const Backup := preload("res://core/backup.gd")
const Storage := preload("res://core/storage.gd")
const Portraits := preload("res://core/portraits.gd")
const Roster := preload("res://ui/roster.gd")
const Book := preload("res://core/my_book.gd")
const Pages := preload("res://core/my_pages.gd")

var fails := 0

func ok(what: String, cond: bool, got = null) -> void:
	if cond:
		print("PASS ", what)
	else:
		fails += 1
		print("FAIL ", what, "" if got == null else ": got %s" % [got])

func _frames(n := 3) -> void:
	for i in n:
		await process_frame

func _char(id: String, name: String) -> Dictionary:
	return {"format": "dndv-character", "id": id, "identity": {"name": name, "species": "Tiefling"},
		"classes": [{"name": "Wizard", "level": 5, "hitDie": 6.0}], "meta": {"rules": "2014"}, "display": {"theme": "obsidian"},
		"abilities": {"str": {"base": 8.0}, "dex": {"base": 14.0}, "con": {"base": 14.0}, "int": {"base": 16.0}, "wis": {"base": 12.0}, "cha": {"base": 12.0}},
		"state": {"damage": 13}}

func _labels(n: Node) -> Array:
	return n.find_children("*", "Label", true, false).filter(func(l): return l.is_visible_in_tree()).map(func(l): return str(l.text))

func _tap_label(n: Node, text: String) -> bool:
	for l in n.find_children("*", "Label", true, false):
		if str(l.text) == text and l.is_visible_in_tree():
			var p: Node = l
			while p != null and not (p is PanelContainer):
				p = p.get_parent()
			if p == null:
				return false
			for down in [true, false]:
				var ev := InputEventMouseButton.new()
				ev.button_index = MOUSE_BUTTON_LEFT
				ev.pressed = down
				ev.position = Vector2(4, 4)
				p.gui_input.emit(ev)
			return true
	return false

func _initialize() -> void:
	var out: String = OS.get_cmdline_user_args()[0]
	Backup.dir = out.path_join("Documents/CharacterCompanion/Characters")
	Backup.dm_path = out.path_join("dm.json")
	Backup.PREFS = out.path_join("app.cfg")  # never the app's own
	Portraits.dir = out.path_join("portraits")
	DirAccess.make_dir_recursive_absolute(Portraits.dir)

	# ---- 1. every save keeps a copy ----
	var st := Storage.new(out.path_join("chars"))
	ok("1. a test's own folder keeps no copies", st.backup == false)
	ok("1. the app's own list does", Storage.new().backup == true)
	st.backup = true
	var img := Image.create(8, 8, false, Image.FORMAT_RGB8)
	img.fill(Color.RED)
	img.save_png(Portraits.path_for("42"))
	var eri := _char("42", "Eri")
	st.save(eri)
	st.save(_char("43", "Gwark"))
	var copy = JSON.parse_string(FileAccess.get_file_as_string(Backup.folder().path_join("42.dndv.json")))
	ok("1. a save writes the copy", copy is Dictionary and copy.identity.name == "Eri" and int(copy.state.damage) == 13)
	ok("1. …and the portrait beside it", FileAccess.file_exists(Backup.folder().path_join("42.img")))
	eri.state.damage = 20
	st.save(eri)
	copy = JSON.parse_string(FileAccess.get_file_as_string(Backup.folder().path_join("42.dndv.json")))
	ok("1. the next save updates it (20 damage taken)", int(copy.state.damage) == 20)
	ok("1. no temp file left", not FileAccess.file_exists(Backup.folder().path_join("42.dndv.json.tmp")))
	img.save_png(Portraits.path_for("43"))
	st.save(_char("43", "Gwark"))
	Portraits.remove("43")
	st.save(_char("43", "Gwark"))
	ok("1. a picture taken off (initials) leaves the copy too, so it isn't brought back",
		not FileAccess.file_exists(Backup.folder().path_join("43.img")))
	st.remove("43")
	ok("1. Remove sets the copy aside (Removed), so it isn't offered back",
		not FileAccess.file_exists(Backup.folder().path_join("43.dndv.json")) and FileAccess.file_exists(Backup.folder().path_join("Removed/43.dndv.json")))
	ok("1. the copies can be written here", Backup.writable())
	Backup.keep({"id": "dm", "kind": "dm", "identity": {"name": "DM"}, "maps": [{"map": "x.jpg", "tokens": []}]})

	# ---- 2. a fresh install: the list is empty, the copies are still there ----
	for f in DirAccess.get_files_at(Portraits.dir):
		DirAccess.remove_absolute(Portraits.dir.path_join(f))
	Portraits._cache.clear()
	Backup._mine = []  # a new install: none of the copies are its own
	var fresh := Storage.new(out.path_join("fresh"))
	fresh.backup = true
	var found := Backup.found(fresh)
	ok("2. found: Eri and the DM's maps (not the removed Gwark), the DM last",
		found.map(func(x): return x.name) == ["Eri", "DM"] and found[1].dm == true, found.map(func(x): return x.name))
	ok("2. the copy's portrait", Backup.portrait("42") != null)

	# ---- 3. the list asks ----
	var r = Roster.new().setup(fresh)
	r.size = Vector2(412, 915)
	root.add_child(r)
	await _frames(4)
	var seen := _labels(r)
	ok("3. Welcome back on the empty list", "Welcome back" in seen, seen)
	ok("3. what's there", "1 character and the DM's maps from before are on this device." in seen, seen)
	ok("3. tap Bring them back", _tap_label(r, "Bring them back"))
	await _frames(4)
	ok("3. Eri is back, with her 20 damage", fresh.get_character("42") != null and int(fresh.get_character("42").state.damage) == 20)
	ok("3. her portrait too", FileAccess.file_exists(Portraits.path_for("42")))
	ok("3. the DM's maps too", FileAccess.file_exists(Backup.dm_path) and JSON.parse_string(FileAccess.get_file_as_string(Backup.dm_path)).maps.size() == 1)
	seen = _labels(r)
	ok("3. the question is gone, Eri is on the list", not ("Welcome back" in seen) and "Eri" in seen, seen)
	ok("3. asked once on this install", Backup.asked())
	ok("3. bringing back doesn't set the copies aside as Earlier ones", not DirAccess.dir_exists_absolute(Backup.folder().path_join("Earlier")))
	r.queue_free()
	await _frames()

	# ---- 4. Start fresh ----
	var cf := ConfigFile.new()
	cf.load(Backup.PREFS)
	cf.set_value("app", "backup_asked", "")
	cf.save(Backup.PREFS)
	var empty := Storage.new(out.path_join("empty"))
	r = Roster.new().setup(empty)
	r.size = Vector2(412, 915)
	root.add_child(r)
	await _frames(4)
	ok("4. asked again on another empty list", "Welcome back" in _labels(r))
	_tap_label(r, "Start fresh")
	await _frames(4)
	ok("4. Start fresh: gone, nothing brought back", not ("Welcome back" in _labels(r)) and empty.list().is_empty())
	r.rebuild()
	await _frames(2)
	ok("4. …and it stays gone", not ("Welcome back" in _labels(r)))
	r.queue_free()
	await _frames()

	# ---- 5. Android without All files access: it asks to look first ----
	cf.set_value("app", "backup_asked", "")
	cf.save(Backup.PREFS)
	Backup.hidden_for_test = true
	r = Roster.new().setup(Storage.new(out.path_join("empty2")))
	r.size = Vector2(412, 915)
	root.add_child(r)
	await _frames(4)
	seen = _labels(r)
	ok("5. hidden: \"Had characters on this phone before?\" with Look for them", "Had characters on this phone before?" in seen and "Look for them" in seen, seen)
	ok("5. Settings shows nothing while copies can be written", r._copies_row().is_empty())
	# Back from Android's switch (the emulator, 2026-12-14: a redraw during the notification failed
	# and left the screen grey): as the engine sends it, to the list and everything in it.
	Backup.hidden_for_test = false
	r._asked_files = true
	r.propagate_notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	await _frames(3)
	seen = _labels(r)
	ok("5. back from the switch, the copies can be read: Welcome back (the list redrawn, not grey)", "Welcome back" in seen and "Your characters" in seen, seen)
	r.queue_free()
	await _frames()

	# ---- 6. characters from before copies were kept get theirs when the list opens ----
	var later := Storage.new(out.path_join("later"))
	later.save(_char("50", "Pell"))  # no copy: saved as before this version
	later.backup = true
	DirAccess.remove_absolute(Backup.folder().path_join("dm.dndv.json"))
	ok("6. Pell has no copy yet", not FileAccess.file_exists(Backup.folder().path_join("50.dndv.json")))
	Backup._caught = false
	r = Roster.new().setup(later)
	r.size = Vector2(412, 915)
	root.add_child(r)
	await _frames(2)
	ok("6. the list opened: Pell's copy is made", FileAccess.file_exists(Backup.folder().path_join("50.dndv.json")))
	ok("6. …and the DM's maps list's", FileAccess.file_exists(Backup.folder().path_join("dm.dndv.json")))
	r.queue_free()
	await _frames()

	# ---- 7. a new install's import doesn't write over the copy from before ----
	Backup._mine = []
	st.save(_char("42", "Eri"))  # imported again from D&D Beyond: 13 damage, not her 20
	var earlier := Backup.folder().path_join("Earlier")
	var older := Array(DirAccess.get_files_at(earlier)).filter(func(f): return f.begins_with("42.") and f.ends_with(".dndv.json"))
	copy = JSON.parse_string(FileAccess.get_file_as_string(Backup.folder().path_join("42.dndv.json")))
	ok("7. the copy is the new one", int(copy.state.damage) == 13)
	var old_copy = JSON.parse_string(FileAccess.get_file_as_string(earlier.path_join(older[0]))) if older.size() == 1 else null
	ok("7. the one from before is in Earlier, with her 20 damage", old_copy is Dictionary and int(old_copy.state.damage) == 20, older)
	ok("7. …and its portrait", Array(DirAccess.get_files_at(earlier)).any(func(f): return f.begins_with("42.") and f.ends_with(".img")))
	st.save(_char("42", "Eri"))
	ok("7. the next save writes over this install's own copy", Array(DirAccess.get_files_at(earlier)).filter(func(f): return f.ends_with(".dndv.json")).size() == 1)

	# ---- 8. Codex's review, 2026-12-15 ----
	# A catch-up that couldn't write (no All files access yet) tries again when the list next opens.
	var good_dir := Backup.dir
	var blocker := out.path_join("not_a_folder")
	var bf := FileAccess.open(blocker, FileAccess.WRITE)
	bf.store_string("x")
	bf.close()
	Backup.dir = blocker.path_join("Characters")  # under a file: nothing can be written
	var late2 := Storage.new(out.path_join("late2"))
	late2.save(_char("60", "Tamsin"))
	late2.backup = true
	Backup._caught = false
	Backup.catch_up(late2)
	ok("8. a catch-up that couldn't write isn't done", Backup._caught == false)
	Backup.dir = good_dir
	Backup.catch_up(late2)
	ok("8. …so the next one makes Tamsin's copy", FileAccess.file_exists(Backup.folder().path_join("60.dndv.json")) and Backup._caught)
	# A portrait downloaded after the copy (an import's) goes into the copy too.
	st.save(_char("44", "Rook"))
	ok("8. Rook's copy, no picture yet", FileAccess.file_exists(Backup.folder().path_join("44.dndv.json")) and not FileAccess.file_exists(Backup.folder().path_join("44.img")))
	img.save_png(Portraits.path_for("44"))
	var pd = Portraits.new()
	pd._queue = [["44", "https://example.invalid/rook.png"]]
	pd._finish(true)
	ok("8. the download done: the copy has the picture", FileAccess.file_exists(Backup.folder().path_join("44.img")))
	pd.free()
	# The DM's table saves after the map screen closed (back at DM Home): the copy follows.
	var net = load("res://core/table_net.gd").get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.save_cb = Callable()
	net.ch = {"id": "dm", "kind": "dm", "maps": [{"map": "cave.png", "tokens": [{"id": "g1", "name": "Goblin", "c": 7, "r": 3}]}]}
	net._saved()
	var dmc = JSON.parse_string(FileAccess.get_file_as_string(Backup.folder().path_join("dm.dndv.json")))
	ok("8. a move at the table with the map closed: the DM's copy has it", dmc is Dictionary and int(dmc.maps[0].tokens[0].c) == 7, dmc)
	DirAccess.remove_absolute("user://dm.json")

	# ---- 9. what they added from their books (2026-12-22): copied, and offered back with the characters ----
	Backup.dir = out.path_join("Documents9/CharacterCompanion/Characters")
	Backup._mine = []
	Book.keep("feats", {"name": "Long Reach", "year": "2014", "book": true, "said": {}})
	Pages.keep("https://example.com/feats", "Feats", "2014", [{"kind": "feats", "name": "Long Reach"}])
	var bc := Backup.folder().path_join("my-book.json")
	ok("9. adding to the book keeps a copy", FileAccess.get_file_as_string(bc).contains("Long Reach"))
	ok("9. …and of their pages", FileAccess.get_file_as_string(Backup.folder().path_join("my-pages.json")).contains("example.com/feats"))
	# A fresh install: the book and pages are gone, the copies aren't.
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Book.FILE))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Pages.FILE))
	Book.reread()
	Backup._mine = []
	cf.set_value("app", "backup_asked", "")
	cf.save(Backup.PREFS)
	ok("9. found: both", Backup.files_found().size() == 2, Backup.files_found())
	var none := Storage.new(out.path_join("none9"))
	r = Roster.new().setup(none)
	r.size = Vector2(412, 915)
	root.add_child(r)
	await _frames(4)
	seen = _labels(r)
	ok("9. with no characters, the book alone is offered", "Welcome back" in seen and "What you added from your rulebooks from before is on this device." in seen, seen)
	_tap_label(r, "Bring them back")
	await _frames(4)
	ok("9. brought back: the book has it again", Book.of("feats", "2014").size() == 1 and Pages.all().size() == 1 and Backup.files_found().is_empty())
	Book.keep("feats", {"name": "Keen Nose", "year": "2014", "book": true, "said": {}})
	ok("9. …and the copy is this install's: written over, nothing in Earlier", FileAccess.get_file_as_string(bc).contains("Keen Nose") and not DirAccess.dir_exists_absolute(Backup.folder().path_join("Earlier")))
	r.queue_free()
	await _frames()
	# Start fresh, then something added: the copy from before goes into Earlier, not lost.
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Book.FILE))
	Book.reread()
	Backup._mine = []
	Book.keep("feats", {"name": "Sharp Eye", "year": "2014", "book": true, "said": {}})
	var kept := Array(DirAccess.get_files_at(Backup.folder().path_join("Earlier"))) if DirAccess.dir_exists_absolute(Backup.folder().path_join("Earlier")) else []
	ok("9. a new install's book doesn't write over the one from before", FileAccess.get_file_as_string(bc).contains("Sharp Eye") and kept.size() == 1 and FileAccess.get_file_as_string(Backup.folder().path_join("Earlier").path_join(kept[0] if kept.size() else "x")).contains("Keen Nose"), kept)
	# Settings offers what that one had and this one lacks (the user's ok, 2026-12-22); nothing here is written over.
	ok("9. the book in Earlier: what this one lacks", Backup.earlier_book().map(func(x): return x.e.name) == ["Long Reach", "Keen Nose"], Backup.earlier_book())
	r = Roster.new().setup(Storage.new(out.path_join("none9")))
	r.size = Vector2(412, 915)
	root.add_child(r)
	await _frames(4)
	r._gear_menu()
	await _frames(4)
	seen = _labels(r)
	ok("9. Settings says so", "From your rulebooks before" in seen and seen.any(func(x): return str(x).begins_with("Long Reach, Keen Nose. Added on an earlier install.")), seen)
	_tap_label(r, "From your rulebooks before")
	await _frames(6)
	ok("9. tapped: all three in the book, and Settings has nothing more to offer", Book.of("feats", "2014").map(func(e): return e.name) == ["Sharp Eye", "Long Reach", "Keen Nose"] and Backup.earlier_book().is_empty() and not ("From your rulebooks before" in _labels(r).slice(_labels(r).rfind("Settings"))), Book.of("feats", "2014"))
	r.queue_free()
	await _frames()
	# A book from before copies were kept gets one when the list opens.
	DirAccess.remove_absolute(bc)
	var on9 := Storage.new(out.path_join("none9"))
	on9.backup = true
	Backup._caught = false
	Backup.catch_up(on9)
	ok("9. catch-up with copies on: the book's copy is made", FileAccess.get_file_as_string(bc).contains("Sharp Eye"))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Book.FILE))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Pages.FILE))
	Book.reread()

	print("backup: %d failed" % fails)
	quit(1 if fails else 0)
