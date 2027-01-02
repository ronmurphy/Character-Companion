# The update check (core/update.gd): a release's tag against this build's time, the words, and the
# downloaded APK deleted once this build is that one or newer. No network.
#   godot --headless --path . -s res://tests/update_check.gd
extends SceneTree

const U := preload("res://core/update.gd")

var fails := 0

func eq(what: String, got, want) -> void:
	if str(got) == str(want):
		print("ok   ", what)
	else:
		fails += 1
		print("FAIL ", what, ": got ", got, ", want ", want)

func _initialize() -> void:
	eq("a tag's digits", U.digits("build-2026-12-11-1545"), "202612111545")
	eq("newer by time", [U.newer("202612111545", "202612111425"), U.newer("202612111425", "202612111425"), U.newer("202612091425", "202612111425")], [true, false, false])
	eq("not a full time: never newer", [U.newer("2026", "202612111425"), U.newer("202612111545", "")], [false, false])
	eq("in words", U.when("202612111545"), "2026-12-11 15:45")
	eq("this build's own (res://build_stamp.json)", U.mine().length(), 12)
	# The APK for this very build, left in a folder: deleted at the start.
	var apk := "user://CharacterCompanion-build-2999-12-31-2359.apk"
	var f := FileAccess.open(apk, FileAccess.WRITE)
	f.store_string("x")
	f.close()
	var c := ConfigFile.new()
	c.set_value("u", "file", ProjectSettings.globalize_path(apk))
	c.set_value("u", "file_digits", U.mine())
	c.set_value("u", "latest", {"tag": "build-x", "digits": U.mine()})
	c.save(U.CFG)
	var up = U.new()
	up._load()
	eq("installed: the APK is deleted, the status says nothing newer", [FileAccess.file_exists(apk), up.file, up.status], [false, "", "none"])
	# One for a newer build than this: kept (not installed yet).
	f = FileAccess.open(apk, FileAccess.WRITE)
	f.store_string("x")
	f.close()
	c.set_value("u", "file", ProjectSettings.globalize_path(apk))
	c.set_value("u", "file_digits", "299912312359")
	c.set_value("u", "latest", {"tag": "build-2999-12-31-2359", "digits": "299912312359"})
	c.save(U.CFG)
	var up2 = U.new()
	up2._load()
	eq("not installed yet: kept, ready to install", [FileAccess.file_exists(apk), up2.status], [true, "downloaded"])
	eq("…which is what the bar over every screen says (ui/update_bar.gd)", [up.need(), up2.need()], ["", "downloaded"])
	DirAccess.remove_absolute(ProjectSettings.globalize_path(apk))
	up2.file = ""
	eq("no file: a new version", up2.need(), "new")
	up2.status = "error"
	eq("no internet since: still a new version", up2.need(), "new")
	up.free()
	up2.free()
	var one = U.get_up(self)
	eq("one update node, even before it's in the tree", U.get_up(self) == one, true)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(apk))
	print("update: %d failed" % fails)
	quit(1 if fails else 0)
