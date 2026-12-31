# Character files on the device: one `<id>.dndv.json` per character in a folder the user owns.
# Writes are atomic (temp file + rename) and keep the previous version as `.bak`.
# Display choices (e.g. the art theme) live in `display`, which a re-import keeps.
extends RefCounted

const U := preload("res://core/util.gd")
const Backup := preload("res://core/backup.gd")
const UNNAMED := "Unnamed character"

var dir: String
var backup := false  # the app's own list: each save also keeps a copy an uninstall leaves (core/backup.gd)

func _init(folder := "user://characters") -> void:
	dir = folder
	backup = folder == "user://characters"
	DirAccess.make_dir_recursive_absolute(dir)

func path_for(id: String) -> String:
	return dir.path_join(U.slug(id) + ".dndv.json")

# [{id, name, summary, rules, theme}], sorted by name.
func list() -> Array:
	var out := []
	for f in DirAccess.get_files_at(dir):
		if not f.ends_with(".dndv.json"):
			continue
		var ch = load_file(dir.path_join(f))
		if ch == null:
			continue
		var cls := ", ".join(U.ag(ch, "classes").filter(func(c): return c is Dictionary and c.get("name") != null).map(func(c): return "%s %d" % [c.get("name"), int(U.num(c.get("level")))]))
		out.append({"id": ch.id, "name": U.dg(ch, "identity").get("name", "?"), "summary": cls,
			"rules": U.dg(ch, "meta").get("rules", "2014"), "theme": U.dg(ch, "display").get("theme", "obsidian")})
	out.sort_custom(func(a, b): return str(a.name).naturalnocasecmp_to(str(b.name)) < 0)
	return out

func load_file(path: String):
	if not FileAccess.file_exists(path):
		return null
	var ch = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not (ch is Dictionary) or ch.get("format") != "dndv-character":
		return null
	# A spell with no name (an empty feat spell from D&D Beyond, 2026-12-07) broke the Spells page.
	if ch.get("spells") is Array:
		ch.spells = ch.spells.filter(func(x): return x is Dictionary and x.get("name") != null and str(x.name) != "")
	# A character with no name (a file with every field empty: ddb-ddb-100000001 on the laptop, from a
	# check run with the app's own folder on 2026-12-09) broke the character list: its card wasn't drawn
	# (the user's report, 2026-12-20: roster.gd:169, "Cannot convert argument 1 from Nil to String").
	# It's "Unnamed character" on every screen, and a long press on its card removes it.
	if not (ch.get("identity") is Dictionary):
		ch["identity"] = {}
	if (str(ch.identity.name) if ch.identity.get("name") != null else "").strip_edges() == "":
		ch.identity["name"] = UNNAMED
	return ch

func get_character(id: String):
	return load_file(path_for(id))

# Save a character. On re-import of an existing id, keep the player's display choices.
func save(ch: Dictionary) -> Error:
	if ch.get("tester", false) == true:
		return OK  # a play test's character (core/play_test.gd): never among the player's own
	load("res://core/play.gd").worn_sync(ch)  # the table's "Worn counts as attuned"
	var path := path_for(ch.id)
	var old = load_file(path)
	if old != null and not ch.has("display") and old.has("display"):
		ch["display"] = old.display
	if not ch.has("display"):
		ch["display"] = {"theme": "obsidian"}
	var tmp := path + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return FileAccess.get_open_error()
	f.store_string(JSON.stringify(ch, "\t"))
	f.close()
	if old != null:
		DirAccess.copy_absolute(path, path + ".bak")
	var err := DirAccess.rename_absolute(tmp, path)
	if err == OK and backup:
		Backup.keep(ch)
	return err

func remove(id: String) -> Error:
	var path := path_for(id)
	if FileAccess.file_exists(path):
		DirAccess.copy_absolute(path, path + ".bak")
		if backup:
			Backup.set_aside(id)
		return DirAccess.remove_absolute(path)
	return ERR_FILE_NOT_FOUND
