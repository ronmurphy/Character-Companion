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
	await _stalled(one)
	print("update: %d failed" % fails)
	quit(1 if fails else 0)

# A download that stops halfway and says nothing (the review, 2027-01-01: the bar said "5 of 80 MB" for good, without a
# button), and one the app was closed in the middle of.
func _stalled(up) -> void:
	var dir := OS.get_system_dir(OS.SYSTEM_DIR_DOWNLOADS)
	if not dir.begins_with("/tmp"):
		eq("the check's Download folder is under /tmp", dir, "/tmp…")
		return
	DirAccess.make_dir_recursive_absolute(dir)
	var srv := TCPServer.new()
	srv.listen(0, "127.0.0.1")
	while not up.is_inside_tree():
		await process_frame
	up.os_name = "Android"
	up.latest = {"tag": "build-2999-12-31-2359", "digits": "299912312359", "apk": "http://127.0.0.1:%d/x.apk" % srv.get_local_port()}
	up.status = "new"
	up.download()
	var path: String = up.file
	var con: StreamPeerTCP
	var sent := false
	var t0 := Time.get_ticks_msec()
	while up._dl.get_downloaded_bytes() < 100 and Time.get_ticks_msec() - t0 < 8000:
		if con == null and srv.is_connection_available():
			con = srv.take_connection()
		if con != null and not sent:
			con.poll()
			if con.get_available_bytes() > 0:
				con.get_data(con.get_available_bytes())
				con.put_data(("HTTP/1.1 200 OK\r\nContent-Length: 5000\r\n\r\n" + "x".repeat(100)).to_ascii_buffer())
				sent = true
		await process_frame
	eq("a hundred bytes came, then no more", [up._dl.get_downloaded_bytes(), up.need(), FileAccess.file_exists(path)], [100, "downloading", true])
	var c := ConfigFile.new()
	c.load(U.CFG)
	eq("its half file is written down", c.get_value("u", "part", ""), path)
	# The app closed here, and opened again.
	var next = U.new()
	next._load()
	eq("closed in the middle: the half APK is gone, and not offered to install", [FileAccess.file_exists(path), next.need()], [false, "new"])
	next.free()
	up._got = 100
	up._still = U.STALL - 2  # (not the whole half minute)
	t0 = Time.get_ticks_msec()
	while up.status == "downloading" and Time.get_ticks_msec() - t0 < 6000:
		await process_frame
	eq("half a minute without a byte: stopped, and it can be tried again", [up.need(), up.fails, up.file, FileAccess.file_exists(path)], ["failed", 1, "", false])
	eq("…in words", up.said.begins_with("The download stopped"), true)
	c.clear()
	c.load(U.CFG)
	eq("…nothing half left behind", c.get_value("u", "part", ""), "")
	srv.stop()
