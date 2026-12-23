# The faces of the players at a table, kept on this device (the user, 2026-12-23: "yes [to] saving tokens
# to a cache"; the last game's were only in memory, gone when the app closed). One JPEG a character, by
# name, in Documents/CharacterCompanion/Players, beside the maps: they can be seen and copied, and an
# uninstall leaves them. Every device at a table keeps them, a player's too. Nothing here is sent on.
extends Node

const PH := preload("res://core/play_history.gd")
const Portraits := preload("res://core/portraits.gd")
const CHECK_EVERY := 2.0
const MOST := 60  # pictures written in one run of the app: a device that keeps changing its own can't fill the storage

var _kept := {}  # device → [their name, their picture's hash] as last kept
var _wrote := 0
var _wait := 0.0

# "" when nothing is to be kept: a check, a render, the table bot (none of them in the player's Documents).
static func folder() -> String:
	if OS.get_environment("CC_FACES_DIR") != "":
		return OS.get_environment("CC_FACES_DIR")
	if PH.testing() or OS.get_environment("CC_TABLE_PORTS") != "":
		return ""
	return OS.get_system_dir(OS.SYSTEM_DIR_DOCUMENTS).path_join("CharacterCompanion").path_join("Players")

func _process(d: float) -> void:
	_wait -= d
	if _wait > 0.0:
		return
	_wait = CHECK_EVERY
	var net = get_parent()
	if net.role != "" and net.pics.size():
		look(net)

# Who's at the table with a picture: kept when it, or their name, is new. Not this device's own (its
# portrait is here already), nor the test party's.
func look(net) -> void:
	if folder() == "":
		return
	var names := {}
	for p in net.players():
		if not (p is Dictionary):
			continue
		var dev := str(p.get("id", ""))
		if dev == "" or dev == str(net.my_id()) or dev.begins_with("test:") or str(net.pics.get(dev, "")) == "":
			continue
		var who := PH.safe(str(p.get("name", ""))).lstrip(". ")  # (a dot first hides a file)
		who = who if who != "" else "Player"
		var file := who
		var n := 2
		while names.has(file.to_lower()):  # two of the same name at one table
			file = "%s %d" % [who, n]
			n += 1
		names[file.to_lower()] = true
		var now := [file, hash(net.pics[dev])]
		if _kept.get(dev) == now or _wrote >= MOST:
			continue
		_kept[dev] = now
		if keep(file, str(net.pics[dev])) != "":
			_wrote += 1

# Written as a picture made here from theirs, never their bytes as they came. Returns the file's path,
# "" when it isn't a picture or can't be written.
static func keep(who: String, b64: String) -> String:
	var img := Portraits.image_from_bytes(Marshalls.base64_to_raw(b64))
	if img == null or folder() == "":
		return ""
	img.convert(Image.FORMAT_RGB8)
	var bytes := img.save_jpg_to_buffer(0.95)
	var places := [folder()]
	if OS.get_environment("CC_FACES_DIR") == "":
		places.append("user://players")  # (Documents won't take it: the app's own folder, as the maps do)
	for at in places:
		DirAccess.make_dir_recursive_absolute(at)
		# Android won't let this install write over a former one's file, or see it: then beside it.
		for n in range(1, 10):
			var path: String = str(at).path_join((who if n == 1 else "%s (%d)" % [who, n]) + ".jpg")
			if FileAccess.file_exists(path) and FileAccess.get_file_as_bytes(path) == bytes:
				return path
			var f := FileAccess.open(path, FileAccess.WRITE)
			if f != null:
				f.store_buffer(bytes)
				f.close()
				return path
	return ""
