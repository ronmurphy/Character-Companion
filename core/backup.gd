# A copy of each character, and of the DM's maps list, in Documents/CharacterCompanion/Characters,
# which an uninstall leaves behind, as it left the maps' pictures (the phone, 2026-12-14: Character
# Companion went with an uninstall and its characters with it; D&D Beyond brought most back, but not
# their HP, spent slots, notes or portraits). Written on every save (core/storage.gd, ui/dm_home.gd);
# an empty list after a fresh install offers them back (ui/roster.gd). The user's pick A, 2026-12-14
# (mockups/shots/app/backup-options.jpg); C (Export / Import) and D (the table keeps a copy) come
# after.
extends RefCounted

const U := preload("res://core/util.gd")
const Portraits := preload("res://core/portraits.gd")

# Android 11 and later hide the files a former install wrote (the folder too) until "All files
# access" is on for the app (checked on the phone, 2026-12-14).
const ALL_FILES := "android.permission.MANAGE_EXTERNAL_STORAGE"
static var PREFS := "user://app.cfg"  # tests point it at a file of their own

static var dir := ""  # tests use their own
static var dm_path := "user://dm.json"  # ui/dm_home.gd's PATH (tests use their own)

static func folder() -> String:
	if dir != "":
		return dir
	return OS.get_system_dir(OS.SYSTEM_DIR_DOCUMENTS).path_join("CharacterCompanion").path_join("Characters")

static var hidden_for_test := false  # tests: as on Android without All files access

static func blocked() -> bool:
	return hidden_for_test or (OS.get_name() == "Android" and dir == "" and not (ALL_FILES in OS.get_granted_permissions()))

static func _file(id: String) -> String:
	return folder().path_join(U.slug(id) + ".dndv.json")

static func _pic(id: String) -> String:
	return folder().path_join(U.slug(id) + ".img")

# Keep a copy of a character (or the DM's profile), and its portrait when that's newer than the
# copy's. False when it can't (Android, a folder a former install made, no All files access).
static func keep(ch: Dictionary) -> bool:
	var id := str(ch.get("id", ""))
	if id == "":
		return false
	DirAccess.make_dir_recursive_absolute(folder())
	var path := _file(id)
	# A copy from before this install isn't written over: a fresh import from D&D Beyond before
	# "Bring them back" would have lost its HP, notes and portrait. It goes into Earlier.
	if FileAccess.file_exists(path) and not (id in _mine_ids()) and not _move_to(id, "Earlier", true):
		return false
	var tmp := path + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(ch, "\t"))
	f.close()
	if DirAccess.rename_absolute(tmp, path) != OK:
		DirAccess.remove_absolute(tmp)
		return false
	_mark(id)
	_pic_sync(id)
	return true

# The copy's picture follows the character's: newer copied, taken off (initials) removed, so it
# isn't brought back later.
static func _pic_sync(id: String) -> void:
	var pp := Portraits.path_for(id)
	var cp := _pic(id)
	if FileAccess.file_exists(pp) and (not FileAccess.file_exists(cp) or FileAccess.get_modified_time(pp) > FileAccess.get_modified_time(cp)):
		DirAccess.copy_absolute(pp, cp)
	elif not FileAccess.file_exists(pp) and FileAccess.file_exists(cp):
		DirAccess.remove_absolute(cp)

# Whether a copy can be written now (the list's Settings says so when it can't).
static func writable() -> bool:
	DirAccess.make_dir_recursive_absolute(folder())
	var probe := folder().path_join(".probe")
	var f := FileAccess.open(probe, FileAccess.WRITE)
	if f == null:
		return false
	f.close()
	DirAccess.remove_absolute(probe)
	return true

# A character removed from the list: its copy goes into Removed, so it isn't offered back.
static func set_aside(id: String) -> void:
	if FileAccess.file_exists(_file(id)):
		_move_to(id, "Removed", false)

# Moves a copy and its picture into a folder beside them; `dated`: with the copy's time in the name
# (Earlier keeps each one). False when the copy couldn't be moved.
static func _move_to(id: String, sub: String, dated: bool) -> bool:
	var path := _file(id)
	var away := folder().path_join(sub)
	DirAccess.make_dir_recursive_absolute(away)
	var stem := U.slug(id) + (".%d" % FileAccess.get_modified_time(path) if dated else "")
	if DirAccess.rename_absolute(path, away.path_join(stem + ".dndv.json")) != OK:
		return false
	if FileAccess.file_exists(_pic(id)):
		DirAccess.rename_absolute(_pic(id), away.path_join(stem + ".img"))
	return true

# The ids this install has kept copies of. user:// goes with an uninstall, so a copy of another id
# is from before: keep() sets it aside rather than write over it.
static var _mine = null

static func _mine_ids() -> Array:
	if _mine == null:
		var cf := ConfigFile.new()
		cf.load(PREFS)
		var v = cf.get_value("app", "backup_mine", [])
		_mine = v if v is Array else []
	return _mine

static func _mark(id: String) -> void:
	if id in _mine_ids():
		return
	_mine.append(id)
	var cf := ConfigFile.new()
	cf.load(PREFS)
	cf.set_value("app", "backup_mine", _mine)
	cf.save(PREFS)

# Once a run (the list, ui/roster.gd): a copy of each character that has none yet, and of the DM's
# maps list; a picture that came after a copy, into it. Characters from before copies were kept would otherwise get theirs only on their next
# save (the phone, 2026-12-14: the folder made, still empty).
static var _caught := false

static func catch_up(storage) -> void:
	if _caught or storage == null or not storage.backup:
		return
	_caught = true
	# A copy that couldn't be written (no All files access yet, a folder a former install made) is
	# tried again the next time the list opens, as after Settings (Codex's review, 2026-12-15).
	for f in DirAccess.get_files_at(storage.dir):
		if not f.ends_with(".dndv.json"):
			continue
		var ch = storage.load_file(storage.dir.path_join(f))
		if ch == null:
			continue
		if not FileAccess.file_exists(_file(str(ch.id))):
			if not keep(ch):
				_caught = false
		else:
			_pic_sync(str(ch.id))  # a picture downloaded after the last save
	if FileAccess.file_exists(dm_path) and not FileAccess.file_exists(_file("dm")):
		var dm = JSON.parse_string(FileAccess.get_file_as_string(dm_path))
		if dm is Dictionary and not keep(dm):
			_caught = false
	for path in FILES:
		if FileAccess.file_exists(path) and not FileAccess.file_exists(folder().path_join(FILES[path])) and not keep_file(path):
			_caught = false

# A portrait downloaded after the character's copy was written (an import's, core/portraits.gd):
# into the copy too, not only at the next save (Codex's review, 2026-12-15).
static func pic_came(id: String) -> void:
	if id != "" and FileAccess.file_exists(_file(id)) and id in _mine_ids():
		_pic_sync(id)

# The copies that aren't on this device: [{ch, name, saved (unix time), dm}], characters by name,
# the DM's last.
static func found(storage) -> Array:
	var out := []
	if not DirAccess.dir_exists_absolute(folder()):
		return out
	for f in DirAccess.get_files_at(folder()):
		if not f.ends_with(".dndv.json"):
			continue
		var path := folder().path_join(f)
		var ch = JSON.parse_string(FileAccess.get_file_as_string(path))
		if not (ch is Dictionary) or str(ch.get("id", "")) == "":
			continue
		var dm: bool = str(ch.get("kind", "")) == "dm"
		if dm:
			if FileAccess.file_exists(dm_path):
				continue
		elif ch.get("format") != "dndv-character" or storage.get_character(str(ch.id)) != null:
			continue
		var name := str(ch.identity.get("name", "?")) if ch.get("identity") is Dictionary else "?"
		out.append({"ch": ch, "name": name, "saved": FileAccess.get_modified_time(path), "dm": dm})
	out.sort_custom(func(a, b): return a.dm != b.dm and b.dm or (a.dm == b.dm and a.name.naturalnocasecmp_to(b.name) < 0))
	return out

# The copy's portrait, for the question (null when it has none).
static func portrait(id: String) -> Texture2D:
	var cp := _pic(id)
	var img := Portraits.image_from_bytes(FileAccess.get_file_as_bytes(cp)) if FileAccess.file_exists(cp) else null
	return ImageTexture.create_from_image(img) if img != null else null

# Bring found() copies back to this device, portraits too. How many came back.
static func bring_back(storage, items: Array) -> int:
	var n := 0
	for it in items:
		var ch: Dictionary = it.ch
		var id := str(ch.id)
		_mark(id)  # this install's copy now: the save below writes it, not into Earlier
		# The portrait first: the save below keeps a copy, and a copy without one drops its picture.
		var cp := _pic(id)
		if FileAccess.file_exists(cp) and not FileAccess.file_exists(Portraits.path_for(id)):
			DirAccess.make_dir_recursive_absolute(Portraits.path_for(id).get_base_dir())
			DirAccess.copy_absolute(cp, Portraits.path_for(id))
			Portraits._cache.erase(id)
		if it.dm:
			if FileAccess.file_exists(dm_path):
				continue
			var f := FileAccess.open(dm_path, FileAccess.WRITE)
			if f == null:
				continue
			f.store_string(JSON.stringify(ch, "\t"))
			f.close()
		elif storage.save(ch) != OK:
			continue
		n += 1
	for path in files_found():
		if DirAccess.copy_absolute(folder().path_join(FILES[path]), ProjectSettings.globalize_path(path)) == OK:
			_mark(FILES[path])
	load("res://core/my_book.gd").reread()
	return n

# Asked once on this install: brought back, or "Start fresh".
static func asked() -> bool:
	var cf := ConfigFile.new()
	cf.load(PREFS)
	return str(cf.get_value("app", "backup_asked", "")) != ""

static func set_asked() -> void:
	var cf := ConfigFile.new()
	cf.load(PREFS)
	cf.set_value("app", "backup_asked", "1")
	cf.save(PREFS)

# ---------- what they added from their books ----------
# The player's book (core/my_book.gd) and their pages (core/my_pages.gd) went with an uninstall while the
# characters came back (2026-12-22): a copy beside theirs on every save, brought back with them. A copy from
# before this install goes into Earlier rather than be written over, as a character's does.
const FILES := {"user://my_book.json": "my-book.json", "user://my_pages.json": "my-pages.json"}

static func keep_file(path: String) -> bool:
	var name: String = FILES.get(path, "")
	if name == "" or not FileAccess.file_exists(path):
		return false
	DirAccess.make_dir_recursive_absolute(folder())
	var copy := folder().path_join(name)
	if FileAccess.file_exists(copy) and not (name in _mine_ids()):
		var away := folder().path_join("Earlier")
		DirAccess.make_dir_recursive_absolute(away)
		if DirAccess.rename_absolute(copy, away.path_join("%s.%d.json" % [name.get_basename(), FileAccess.get_modified_time(copy)])) != OK:
			return false
	var tmp := copy + ".tmp"
	if DirAccess.copy_absolute(ProjectSettings.globalize_path(path), tmp) != OK or DirAccess.rename_absolute(tmp, copy) != OK:
		DirAccess.remove_absolute(tmp)
		return false
	_mark(name)
	return true

# Their copies, where this device has none: the user:// paths.
static func files_found() -> Array:
	if blocked() or not DirAccess.dir_exists_absolute(folder()):
		return []
	return FILES.keys().filter(func(p): return not FileAccess.file_exists(p) and FileAccess.file_exists(folder().path_join(FILES[p])))

static func file_saved(path: String) -> int:
	return FileAccess.get_modified_time(folder().path_join(FILES[path]))

# What the book copies in Earlier have that this device's book doesn't: after "Start fresh", or an uninstall
# that wasn't asked about (the user's ok, 2026-12-22). [{kind, e}], each once, the newest copy's.
static func earlier_book() -> Array:
	var away := folder().path_join("Earlier")
	if blocked() or not DirAccess.dir_exists_absolute(away):
		return []
	var stem: String = FILES["user://my_book.json"].get_basename() + "."
	var files := Array(DirAccess.get_files_at(away)).filter(func(f): return f.begins_with(stem) and f.ends_with(".json"))
	files.sort()
	files.reverse()  # the copy's time is in its name
	var Book = load("res://core/my_book.gd")
	var out := []
	var seen := {}
	for f in files:
		var j := JSON.new()
		if j.parse(FileAccess.get_file_as_string(away.path_join(f))) != OK or not j.data is Dictionary:
			continue
		for kind in Book.KINDS:
			for e in U.ag(j.data, kind):
				if not e is Dictionary or str(e.get("name", "")) == "" or not str(e.get("year", "")) in ["2014", "2024"]:
					continue
				var key := "%s|%s|%s|%s" % [kind, str(e.year), str(e.get("class", "")), str(e.name).to_lower()]
				if seen.has(key) or not Book.find(kind, str(e.year), str(e.name), str(e.get("class", ""))).is_empty():
					continue
				seen[key] = true
				out.append({"kind": kind, "e": e})
	return out

# Into the book, beside what's there. How many.
static func bring_earlier() -> int:
	var Book = load("res://core/my_book.gd")
	var list := earlier_book()
	for x in list:
		Book.keep(x.kind, x.e)
	return list.size()
