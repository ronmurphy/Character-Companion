# The app started for real (main.tscn, as on a phone) with a table seat kept: it goes back to the table
# by itself. The phone's log, 2026-12-16 and 12-18: "Parent node is busy setting up children" from
# core/table_net.gd get_net (main.gd open_sheet in _ready): the table never joined the app, so going
# back after a restart never ran. Fixed by the first screen a frame later (main.gd _first_screen).
# A check script's own scene can't show it (the root isn't busy then), so this one prepares the files
# and runs the app itself, in the same HOME, and reads its log. The DM's home (ui/dm_home.gd) too.
# Run through tests/all.sh (launch), in its own HOME.
extends SceneTree

var fails := 0

func ok(what: String, cond: bool, got = null) -> void:
	if cond:
		print("PASS ", what)
	else:
		fails += 1
		print("FAIL ", what, "  got: ", got)

func _seat(who: String) -> void:
	var tc := ConfigFile.new()
	tc.set_value("table", "seat", {"ip": "127.0.0.1", "port": 1, "id": "t1", "table": "Test table", "char": who, "at": Time.get_unix_time_from_system()})
	tc.save("user://table.cfg")

func _app() -> String:
	var out := []
	OS.execute(OS.get_executable_path(), ["--headless", "--path", ProjectSettings.globalize_path("res://"), "--quit-after", "120"], out, true)
	return "\n".join(out)

func _initialize() -> void:
	var cf := ConfigFile.new()
	# A player: Eri's sheet, at a table when the app stopped.
	var eri := {"format": "dndv-character", "id": "er", "identity": {"name": "Eri"}, "classes": [], "abilities": {}, "items": [], "spells": []}
	load("res://core/storage.gd").new().save(eri)
	cf.set_value("app", "last", "er")
	cf.save("user://app.cfg")
	_seat("er")
	var log := _app()
	ok("a player's app restarted mid-game: no \"busy setting up children\"", not log.contains("busy setting up children"), log.right(1500))
	ok("…going back to the table by itself", log.contains("table: Getting back to Test table") and log.contains("table: guest"), log.right(1500))
	# The DM: the DM's home, at a table when the app stopped.
	var dm: Dictionary = load("res://ui/dm_home.gd").load_profile()
	cf.set_value("app", "last", "dm")
	cf.save("user://app.cfg")
	_seat(str(dm.get("id", "")))
	log = _app()
	ok("the DM's app restarted mid-game: no \"busy setting up children\"", not log.contains("busy setting up children"), log.right(1500))
	ok("…going back to the table by itself", log.contains("table: Getting back to Test table") and log.contains("table: guest"), log.right(1500))
	print("launch_check: %s" % ("all passed" if fails == 0 else "%d failed" % fails))
	quit(1 if fails else 0)
