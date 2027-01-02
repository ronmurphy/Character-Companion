# The app's root: opens the last character's sheet, or the character list when there is none.
# The sheet's ‹ and portrait, and the phone's Back on the sheet, go back to the list.
extends Control

const Sheet := preload("res://ui/sheet.gd")
const Roster := preload("res://ui/roster.gd")
const Storage := preload("res://core/storage.gd")
const Splash := preload("res://ui/splash.gd")
const Table := preload("res://ui/table.gd")
const TableBanner := preload("res://ui/table_banner.gd")
const UpdateBar := preload("res://ui/update_bar.gd")
const DmHome := preload("res://ui/dm_home.gd")
const ReportSheet := preload("res://ui/report_sheet.gd")
const Report := preload("res://core/report.gd")
const TurnUI := preload("res://ui/turn_ui.gd")
const Tour := preload("res://ui/tour.gd")
const TableCall := preload("res://ui/table_call.gd")
const Monsters := preload("res://core/monsters.gd")
const TableNetScript := preload("res://core/table_net.gd")
const BackRule := preload("res://ui/back_rule.gd")
const HoldTurn := preload("res://ui/hold_turn.gd")
const TextSize := preload("res://core/text_size.gd")
const Trail := preload("res://core/trail.gd")

# Wider than this (in the app's units, 412 wide on a phone): the table view, with the sheet
# in a panel beside a big area (tablets in landscape, laptop and Chromebook windows).
const TABLE_MIN_W := 820.0
const U := preload("res://core/util.gd")

const PREFS := "user://app.cfg"

var storage
var screen: Control

var current_ch = null  # the open character (null on the list)
var _wide := false
var banner: Control  # Play together's messages, over every screen
var turn_ui: Control  # the fight: turn tracker, initiative, your turn (ui/turn_ui.gd), over every screen

# The app closing: the 3D view's kept art and materials let go (only when it was used).
func _exit_tree() -> void:
	Trail.add("app closing")
	if ResourceLoader.has_cached("res://ui/map_view_3d.gd"):
		load("res://ui/map_view_3d.gd").clear_caches()

func _ready() -> void:
	Trail.start()  # the debug log: every error with its time and the taps before it (core/trail.gd)
	# Tablets and phones may turn to landscape: the table view (on a phone, the map with a rail
	# that tucks into a corner: the user's pick D, 2026-12-06).
	if OS.has_feature("mobile"):
		DisplayServer.screen_set_orientation(DisplayServer.SCREEN_SENSOR)
	_fit_phone()
	_fit_desktop()
	if _bench():
		return
	_start()

# The app's screens. A device test (_bench) can start them itself, to measure the real screen
# (tools/bench_3d_device.gd "app").
func _start() -> void:
	get_viewport().size_changed.connect(_on_resize)
	TextSize.apply(get_window())  # the player's text size (core/text_size.gd), before the 820 line
	_wide = _is_wide()
	turn_ui = TurnUI.new()
	add_child(turn_ui)
	banner = TableBanner.new()
	add_child(banner)
	add_child(UpdateBar.new().setup(self))  # "Update needed", over every screen
	var back := BackRule.new()  # the phone's Back: closes what's open, never the app at a table
	back.name = "BackRule"
	add_child(back)
	storage = Storage.new()
	# The first screen a frame later: while the app starts, the root is still taking this scene in and
	# can't take the table (core/table_net.gd get_net, for going back to a table after a restart:
	# "Parent node is busy setting up children" in the phone's log, 2026-12-16, and no rejoin).
	_first_screen.call_deferred()

func _first_screen() -> void:
	var last := _pref("last")
	var ch = storage.get_character(last) if last != "" and last != "dm" else null
	if last == "dm":
		show_dm()
	elif ch != null:
		open_sheet(ch)
	else:
		show_list()
		add_child(Splash.new().setup(""))  # a random theme over the list
		# A new phone: the intro tour's question once the splash has faded (the user's pick,
		# 2026-12-12: "I'm a player" or "I'm the DM", then that one's tour). Not in the checks.
		if DisplayServer.get_name() != "headless":
			get_tree().create_timer(1.8).timeout.connect(func():
				Tour.first_run(get_tree(), preload("res://ui/themes.gd").get_theme("obsidian"), storage.list().is_empty()))
	# D's question (the user's pick, 2026-12-07): the last run logged an error or a crash.
	var trouble := Report.last_run_trouble()
	if trouble != "":
		Report.mark_asked(trouble)
		show_report("Something went wrong the last time the app ran. A report helps fix it: say what you were doing if you remember. Tap outside to skip.")

func _pref(key: String) -> String:
	var cf := ConfigFile.new()
	cf.load(PREFS)
	return str(cf.get_value("app", key, ""))

func _set_pref(key: String, val: String) -> void:
	var cf := ConfigFile.new()
	cf.load(PREFS)
	cf.set_value("app", key, val)
	cf.save(PREFS)

func _swap(c: Control) -> void:
	var s = c.get_script()
	Trail.add("screen: " + (str(s.resource_path).get_file().get_basename() if s is Script else c.get_class()))
	if screen:
		screen.queue_free()
	screen = c
	add_child(c)
	if is_instance_valid(turn_ui):
		move_child(turn_ui, -1)
	if is_instance_valid(banner):
		move_child(banner, -1)

# A tablet (core/util.gd is_tablet: a short side of 3.4 inches or more, not phone-shaped).
func _is_tablet() -> bool:
	return U.is_tablet()

func _is_phone() -> bool:
	return OS.has_feature("mobile") and not _is_tablet()

# A phone on its side is 915 × 412 units (the same phone, turned), not 915 tall (tiny).
func _fit_phone() -> void:
	if not _is_phone():
		return
	var px := DisplayServer.window_get_size()
	get_window().content_scale_size = Vector2i(915, 412) if px.x > px.y else Vector2i(412, 915)

# Linux and Windows open in the tablet's wide layout (the user, 2026-12-07: "start off with the
# tablet mode wide display. does not need to be full screen"): a 16:10 window, like the tablet on
# its side, as big as fits in 85% of the screen, centred. The player can still resize it.
func _fit_desktop() -> void:
	if not OS.has_feature("pc") or DisplayServer.get_name() == "headless":
		return
	await get_tree().process_frame  # after the window first shows, or it opens at the project's size
	var win := get_window()
	if win.mode != Window.MODE_WINDOWED:
		return
	var s := DisplayServer.window_get_current_screen()
	var area := DisplayServer.screen_get_usable_rect(s)
	if area.size.x <= 0 or area.size.y <= 0:
		return
	var w := minf(area.size.x * 0.85, area.size.y * 0.85 * 1.6)
	var size := Vector2i(int(w), int(w / 1.6))
	win.size = size
	win.position = area.position + (area.size - size) / 2

func _is_wide() -> bool:
	return get_viewport().get_visible_rect().size.x >= TABLE_MIN_W

# Turning the tablet (or resizing the window) past the line swaps the sheet and the table view.
func _on_resize() -> void:
	_fit_phone()
	TextSize.apply(get_window())  # as far as the new size has room for
	var w := _is_wide()
	if w != _wide:
		if current_ch != null and HoldTurn.on(get_tree()):
			_turn_later()
			return
		_wide = w
		if current_ch != null:
			_show_character(current_ch)

# A question or a roll is up (ui/hold_turn.gd): the sheet it answers to stays until it's done, with a moment for
# what comes next (the damage after the hit).
var _turn_waits := false

func _turn_later() -> void:
	if _turn_waits:
		return
	_turn_waits = true
	var since := Time.get_ticks_msec()
	while Time.get_ticks_msec() - since < 300:
		await get_tree().process_frame
		if HoldTurn.on(get_tree()):
			since = Time.get_ticks_msec()
	_turn_waits = false
	_on_resize()

# Ctrl + / Ctrl − / Ctrl 0 on a computer: the text size a step up, down, or back to Normal
# (core/text_size.gd), as in a web browser. Before the screens, so a text box with the focus
# doesn't keep the keys.
func _input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		_trail_tap(e)
	if not (e is InputEventKey) or not e.pressed or e.echo or not (e.ctrl_pressed or e.meta_pressed):
		return
	var by := 0
	match e.keycode:
		KEY_EQUAL, KEY_PLUS, KEY_KP_ADD:
			by = 1
		KEY_MINUS, KEY_KP_SUBTRACT:
			by = -1
		KEY_0, KEY_KP_0:
			by = -9
		_:
			return
	if by == -9:
		TextSize.set_chosen("Normal")
		TextSize.apply(get_window())
	else:
		TextSize.step(get_window(), by)
	get_viewport().set_input_as_handled()

# The debug log's trail (core/trail.gd): what each tap or drag let go on, and on the map where. Where
# a drag started is read a moment after the press, once Godot has the control under the finger (a
# finger has no hover before it) and before the drag pans the map.
var _press_at := Vector2.ZERO
var _press_where := ""
func _trail_tap(e: InputEventMouseButton) -> void:
	if e.pressed:
		_press_at = e.position
		_press_where = ""
		_trail_press.call_deferred(e.position)
	else:
		var c := get_viewport().gui_get_hovered_control()
		Trail.tap(c, e.position.distance_to(_press_at) > 24.0, _press_where, Trail.where(c, e.position))

func _trail_press(p: Vector2) -> void:
	_press_where = Trail.where(get_viewport().gui_get_hovered_control(), p)

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED:
		Trail.add("app to the background")
	elif what == NOTIFICATION_APPLICATION_RESUMED:
		Trail.add("app back")

func open_sheet(ch: Dictionary) -> void:
	# At a table with this character already: the table's copy, which its hits and moves go into
	# (a second copy from the disk would miss them, and the two would overwrite each other).
	var net = get_tree().root.get_node_or_null("TableNet")
	# At a table as someone else (the game, 2026-12-11: at the table as Gwark, Eri opened from the
	# list, and the phone was half Eri, half Gwark): leave the table first, or stay. Play Eri there by
	# joining again as Eri.
	if net != null and net.role != "" and net.ch is Dictionary and not net.ch.is_empty() and str(net.ch.get("id", "")) != str(ch.get("id", "")):
		var now := TableNetScript.char_name(ch)
		if _leave_first("open " + now, "To play %s there, join again from %s's sheet." % [now, now], open_sheet.bind(ch)):
			return
	if net != null and net.role != "" and net.ch is Dictionary and str(net.ch.get("id", "")) == str(ch.get("id", "")):
		ch = net.ch
	_set_pref("last", str(ch.id))
	# Back after the app restarted mid-game (the gauntlet, 2026-12-15: Join had to be tapped again):
	# to that table by itself, as a lost one is tried again (core/table_net.gd rejoin). Before the
	# screen is built, so its map finds the table running; the sheet's own save after.
	var back := false
	if (net == null or str(net.role) == "") and not TableNetScript.seat_for(ch).is_empty():
		back = TableNetScript.get_net(get_tree()).rejoin(ch, Callable())
	_show_character(ch)
	if back and screen.has_method("_map_saved"):
		TableNetScript.get_net(get_tree()).save_cb = screen._map_saved
	# The opening screen in this character's theme, fading into the sheet: on launch and
	# whenever a character is opened from the list (the user's wish).
	add_child(Splash.new().setup(str(U.dg(ch, "display").get("theme", ""))))

# At a table: ask before leaving it to `what` ("open Eri", "run the game"); Stay keeps the table,
# the other stops it and calls `go`. False (nothing asked) with no screen to ask over.
func _leave_first(what: String, rejoin: String, go: Callable) -> bool:
	var net = get_tree().root.get_node_or_null("TableNet")
	if net == null or not is_instance_valid(screen):
		return false
	var host: bool = net.role == "host"
	var was := "the DM" if TableNetScript.is_dm_profile(net.ch) else TableNetScript.char_name(net.ch)
	var table := str(net.table_name) if str(net.table_name) != "" else "the table"
	preload("res://ui/table_panel.gd").ask(screen, preload("res://ui/themes.gd").get_theme("obsidian"),
		("Stop hosting to %s?" if host else "Leave the table to %s?") % what,
		"You're at %s as %s. %s" % [table, was, "Everyone at the table is let go; your maps stay on this device." if host else rejoin],
		"Stay as %s" % was, ("Stop hosting, %s" if host else "Leave, %s") % what, func():
			var n = get_tree().root.get_node_or_null("TableNet")
			if n != null:
				n.stop()
			go.call())
	return true

# A phone turns sideways only with a character open (the map); the list stays upright.
# Tablets turn anywhere.
func _turning(yes: bool) -> void:
	if OS.has_feature("mobile"):
		DisplayServer.screen_set_orientation(DisplayServer.SCREEN_SENSOR if yes or not _is_phone() else DisplayServer.SCREEN_PORTRAIT)

func _show_character(ch: Dictionary) -> void:
	_turning(true)
	current_ch = ch
	Monsters.dm_year = ""  # a player's screen: the table's rules, else 2014 (core/monsters.gd)
	if is_instance_valid(banner):
		banner.apply_theme(str(U.dg(ch, "display").get("theme", "obsidian")))
	if is_instance_valid(turn_ui):
		turn_ui.set_character(ch, str(U.dg(ch, "display").get("theme", "obsidian")))
		turn_ui.active = true
	var sh: Control = (Table.new() if _wide else Sheet.new()).setup(ch, storage)
	if _wide:
		sh.phone = _is_phone()
	sh.back_requested.connect(show_list)
	# The phone's Back, with nothing open over the sheet and no table: the list too (the UI audit's
	# #20, pick C, 2026-12-20; ui/back_rule.gd step 4). On the list it closes the app.
	BackRule.home(sh, show_list)
	sh.refresh_requested.connect(func(c): show_list().refresh_later(c))
	_swap(sh)
	TableCall.on(sh, ch, _wide)  # "Gabe's table is open": the table finds the player
	Tour.opened(get_tree(), "player_sheet", preload("res://ui/themes.gd").get_theme(str(U.dg(ch, "display").get("theme", "obsidian"))))

func show_list() -> Control:
	_turning(false)
	current_ch = null
	if is_instance_valid(banner):
		banner.apply_theme("obsidian")  # the list's theme, not the last character's
	_set_pref("last", "")
	if is_instance_valid(turn_ui):
		turn_ui.active = false
	var r: Control = Roster.new().setup(storage)
	r.open_character.connect(open_sheet)
	r.open_dm.connect(show_dm)
	r.report_requested.connect(show_report)
	_swap(r)
	Tour.gear_later(get_tree(), preload("res://ui/themes.gd").get_theme("obsidian"))  # the tour's last step, if it's owed
	return r

# Report a problem (ui/report_sheet.gd), over whatever is on screen: the open character's sheet,
# or every character on this device from the list.
func show_report(intro := "") -> void:
	var chars: Array = [current_ch] if current_ch != null else storage.list().map(func(r): return storage.get_character(str(r.id)))
	var th: Dictionary = {}
	if current_ch != null:
		th = preload("res://ui/themes.gd").get_theme(str(U.dg(current_ch, "display").get("theme", "obsidian")))
	add_child(ReportSheet.new().setup(th, chars, intro))
	if is_instance_valid(banner):
		move_child(banner, -1)

# The DM's screen (ui/dm_home.gd): a name and maps, no sheet. Opens again on launch, like a character.
func show_dm() -> void:
	# At a table as a character (the gauntlet, 2026-12-15: Run the game, then Host a table as DM,
	# ended Sildah's table for everyone without a word): leave it first, or stay.
	var net = get_tree().root.get_node_or_null("TableNet")
	if net != null and net.role != "" and net.ch is Dictionary and not net.ch.is_empty() and not TableNetScript.is_dm_profile(net.ch):
		if _leave_first("run the game", "You can join it again as the DM.", show_dm):
			return
	_turning(true)
	current_ch = null
	# The DM's monsters away from a table: the rules their table plays (core/monsters.gd).
	Monsters.dm_year = TableNetScript.saved_house_rule("rules")
	if is_instance_valid(banner):
		banner.apply_theme("obsidian")
	_set_pref("last", "dm")
	if is_instance_valid(turn_ui):
		turn_ui.set_character({}, "obsidian")
		turn_ui.active = true
	var d: Control = DmHome.new().setup(storage)
	d.phone = _is_phone()
	d.back_requested.connect(show_list)
	_swap(d)
	Tour.opened(get_tree(), "dm_home", preload("res://ui/themes.gd").get_theme("obsidian"))

# A test on a real device (tools/bench_3d_device.gd): a debug build runs a script put into its own
# folder (with adb's run-as, which only a debug build allows), in place of its screens, once: the
# file is deleted before it runs, so the next start is the app. Godot 4.8 drops the command line (-s)
# of an app started from outside (GodotActivity.sanitizeLaunchIntent), so this is the way in. Nothing
# the app receives is written there (received maps go into a Maps folder, by name only).
const BENCH := "user://bench_3d_device.gd"
func _bench() -> bool:
	if not OS.is_debug_build() or not FileAccess.file_exists(BENCH):
		return false
	var gs := GDScript.new()
	gs.source_code = FileAccess.get_file_as_string(BENCH)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(BENCH))
	if gs.reload() != OK or not gs.can_instantiate() or gs.get_instance_base_type() != &"Node":
		print("CCBENCH %s didn't load as a Node script: the app starts as usual" % BENCH)
		return false
	var n := Node.new()
	n.name = "Bench"
	n.set_script(gs)
	add_child(n)
	return true

# Debug builds on a phone or tablet: the frame rate and memory in the device log every 30 s ("CCFPS
# 58"; every 2 s before 2026-12-21, which buried the errors in a long game), with the time.
var _fps_at := 0
func _process(_d: float) -> void:
	if not OS.is_debug_build() or not OS.has_feature("mobile"):
		set_process(false)
		return
	if _fps_at == 0 or Time.get_ticks_msec() - _fps_at > 30000:
		_fps_at = Time.get_ticks_msec()
		var pf: Array = preload("res://ui/map_view.gd").PERF
		print("CCFPS %s %d mem %d MB proc %.1f ms draws %d calls/frame | map draw %d×%d µs, input %d×%d µs" % [Time.get_time_string_from_system(), Engine.get_frames_per_second(), int(Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576), Performance.get_monitor(Performance.TIME_PROCESS) * 1000, Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), pf[1], pf[0] / maxi(1, pf[1]), pf[3], pf[2] / maxi(1, pf[3])])
		pf.fill(0)
