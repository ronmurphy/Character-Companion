# The app's own debug log (the user, 2026-12-21: "let's add the debugger log for the builds next, if
# Linux is reporting issues then Android most likely is, we just never see it ... by adb you can grab
# the logs"). Godot's log (user://logs/godot.log, ten runs kept) has the errors, with no times and
# nothing of what the player did. This adds two things:
# - in godot.log, a line with the time for each tap, screen, table status and history line
#   ("CC 20:15:03 tap BtnRollinitiative "Roll initiative" (fight_pick)"), so an error has its moment;
# - user://logs/cc-errors.log: every error and warning of every run, with the date and time, its
#   backtrace and the last taps before it, kept across runs (the oldest cut at 1 MB), so an evening's
#   errors are still there after ten restarts.
# Read over adb (a debug build: run-as) with ~/.config/plasmallm/tools/cc-logs.sh; a problem report
# (core/report.gd) carries what's new since the last one. Taps name the button and its words, never
# what was typed into a text box.
extends Logger

const FILE := "user://logs/cc-errors.log"
const MAX_BYTES := 1024 * 1024  # over this at a start: only the newest KEEP_BYTES kept
const KEEP_BYTES := 512 * 1024
const CRUMBS := 10  # the trail lines kept with each error
const RUN_MAX := 200  # errors written in one run (one each frame would fill the file)
const REPORTED := "--- sent in a problem report ---"
const BUILD := "CCBUILD "  # godot.log's line with this run's build

static var _me = null
static var _crumbs: Array = []
static var _lock := Mutex.new()
static var _busy := false
static var _written := 0
static var _last_key := ""
static var _repeats := 0

# Once, as the app starts (main.gd): this run's line in the file, and every error from now on.
static func start() -> void:
	if _me != null:
		return
	_trim()
	_me = load("res://core/trail.gd").new()
	OS.add_logger(_me)
	print(BUILD + build())  # (core/report.gd last_run_trouble)
	_append("\n=== %s · the app started · %s ===\n" % [_stamp(), _about()])
	var gone := _ended_suddenly()
	if gone != "":
		_append("%s The run before (%s) stopped suddenly while open: a crash, or closed by the system.\n" % [_stamp(), gone])

static func build() -> String:
	var j = JSON.parse_string(FileAccess.get_file_as_string("res://build_stamp.json")) if FileAccess.file_exists("res://build_stamp.json") else null
	return str(j.get("built", "?")) if j is Dictionary else "?"

static func _about() -> String:
	return "build %s · %s · %s %s" % [build(), OS.get_model_name(), OS.get_name(), OS.get_version()]

static func _stamp() -> String:
	return Time.get_datetime_string_from_system(false, true)

static func _now() -> String:
	return Time.get_time_string_from_system()

# A step of the trail: kept for the next error, and in godot.log with the time.
static func add(what: String) -> void:
	var line := "%s %s" % [_now(), what.replace("\n", " ").left(160)]
	_lock.lock()
	_crumbs.append(line)
	if _crumbs.size() > CRUMBS:
		_crumbs.pop_front()
	_lock.unlock()
	print("CC " + line)

# A tap or a drag let go (main.gd _input): what was under the finger (Godot's hovered control, which
# a press updates, so a finger's tap with no move before it finds it too: tests/trail_check.gd), and
# on the map where (where(): "at square 12,7 · Goblin", a drag "from … to …").
static func tap(c: Control, moved: bool, from := "", at := "") -> void:
	var s := ("drag to " if moved else "tap ") + describe(c)
	if moved and from != "":
		s += " from " + from
	if at != "":
		s += (" to " if moved and from != "" else " at ") + at
	add(s)

# Where a point of the window falls on the screen under it, when that screen can say (a method
# trail_where(point): the map's square and the token there, ui/map_view.gd and map_view_3d.gd), or "".
static func where(c: Control, p: Vector2) -> String:
	var n: Node = c
	for i in 4:
		if n == null or not is_instance_valid(n):
			return ""
		if n.has_method("trail_where"):
			return str(n.trail_where(p))
		n = n.get_parent()
	return ""

# What a control is, in a few words: the nearest name a person gave it, its words, and the screen
# it's on ("BtnRollinitiative "Roll initiative" (fight_pick)").
static func describe(c: Control) -> String:
	if c == null or not is_instance_valid(c):
		return "nothing"
	var name := ""
	var n: Node = c
	for i in 8:
		if n == null or (n != c and _is_screen(n)):
			break  # not the screen's name, nor Main's above it: they say nothing of what was tapped
		if not str(n.name).begins_with("@") and not (n is Window):
			name = str(n.name)
			break
		n = n.get_parent()
	var words := _words(c)
	var out := name if name != "" else c.get_class()
	if words != "":
		out += " \"%s\"" % words
	var where := _screen_of(c)
	if where != "":
		out += " (%s)" % where
	return out

static func _is_screen(n: Node) -> bool:
	var s = n.get_script()
	return s is Script and str(s.resource_path).begins_with("res://ui/")

# A button's or label's words, or the first label inside it, else its icon (ui/kit.gd icon) or its
# tooltip; a text box's typing never.
static func _words(c: Control) -> String:
	if c is LineEdit or c is TextEdit:
		return "a text box"
	if c.has_method("trail_where"):
		return ""  # a map: where on it says more than a chip laid over it (the phone's "Dash")
	if (c is Button or c is Label) and str(c.text) != "":
		return str(c.text).replace("\n", " ").left(40)
	var todo: Array = [c]
	var seen := 0
	var icon := ""
	while not todo.is_empty() and seen < 40:
		var n: Node = todo.pop_front()
		seen += 1
		if icon == "" and n.has_meta("icon"):
			icon = "icon " + str(n.get_meta("icon"))
		for k in n.get_children():
			if k is LineEdit or k is TextEdit:
				continue
			if (k is Label or k is Button) and str(k.text).strip_edges() != "":
				return str(k.text).replace("\n", " ").left(40)
			todo.append(k)
	if icon != "":
		return icon
	return str(c.tooltip_text).replace("\n", " ").left(40)

# The nearest script file of res://ui/ above it: the screen or panel ("sheet", "map_view").
static func _screen_of(c: Node) -> String:
	var n := c
	while n != null:
		if _is_screen(n):
			return str(n.get_script().resource_path).get_file().get_basename()
		n = n.get_parent()
	return ""

# Godot calls this for every error and warning, from any thread.
func _log_error(function: String, file: String, line: int, code: String, rationale: String, _editor_notify: bool, error_type: int, script_backtraces: Array[ScriptBacktrace]) -> void:
	_lock.lock()
	if _busy:  # an error while writing one: not again
		_lock.unlock()
		return
	_busy = true
	var what := rationale if rationale != "" else code
	var key := "%s|%s|%d" % [what, file, line]
	if key == _last_key:
		_repeats += 1
		if _repeats % 100 == 0:
			_append("%s   (the same again: %d times so far)\n" % [_stamp(), _repeats])
	else:
		_repeats_end()
		_last_key = key
		if _written < RUN_MAX:
			_written += 1
			_append(_entry(what, function, file, line, error_type, script_backtraces))
		elif _written == RUN_MAX:
			_written += 1
			_append("%s More than %d errors in this run: the rest are in godot.log only.\n" % [_stamp(), RUN_MAX])
	_busy = false
	_lock.unlock()

func _log_message(_message: String, _error: bool) -> void:
	pass

static func _repeats_end() -> void:
	if _repeats > 0 and _repeats % 100 != 0:
		_append("   (the same again: %d times)\n" % _repeats)
	_repeats = 0

static func _entry(what: String, function: String, file: String, line: int, error_type: int, bts: Array) -> String:
	var kind: String = ["ERROR", "WARNING", "SCRIPT ERROR", "SHADER ERROR"][clampi(error_type, 0, 3)]
	var out := "%s %s: %s\n   at: %s (%s:%d)\n" % [_stamp(), kind, what, function, file, line]
	for bt in bts:
		if bt != null and not bt.is_empty():
			out += bt.format(3, 5) + "\n"
	if not _crumbs.is_empty():
		out += "   Before it:\n"
		for c in _crumbs:
			out += "     " + str(c) + "\n"
	return out

static func _append(text: String) -> void:
	var f := FileAccess.open(FILE, FileAccess.READ_WRITE) if FileAccess.file_exists(FILE) else FileAccess.open(FILE, FileAccess.WRITE)
	if f == null:
		DirAccess.make_dir_recursive_absolute(FILE.get_base_dir())
		f = FileAccess.open(FILE, FileAccess.WRITE)
		if f == null:
			return
	f.seek_end()
	f.store_string(text)
	f.close()

# Over MAX_BYTES: the newest KEEP_BYTES, from a run's start or a line's.
static func _trim() -> void:
	if not FileAccess.file_exists(FILE):
		return
	var f := FileAccess.open(FILE, FileAccess.READ)
	if f == null or f.get_length() <= MAX_BYTES:
		return
	f.seek(f.get_length() - KEEP_BYTES)
	var t := f.get_buffer(KEEP_BYTES).get_string_from_utf8()
	f.close()
	var at := t.find("\n=== ")
	if at < 0:
		at = t.find("\n")
	t = "(older runs cut)\n" + t.substr(at + 1)
	var w := FileAccess.open(FILE, FileAccess.WRITE)
	if w != null:
		w.store_string(t)
		w.close()

# The run before: its last trail line wasn't the app going to the background or closing (Android
# stops a background app without a word; a crash stops it in front). Its log's name, or "".
static func _ended_suddenly() -> String:
	var logs: Array = load("res://core/report.gd").log_files()
	if logs.size() < 2:
		return ""
	var t: String = load("res://core/report.gd")._tail(logs[1])
	var at := t.rfind("\nCC ")
	if at < 0:
		return ""  # a run with no trail (before this build, or nothing tapped)
	var last := t.substr(at + 1).get_slice("\n", 0)
	return "" if (last.contains(" app to the background") or last.contains(" app closing")) else str(logs[1]).get_file()

# What's in the file since the last problem report (core/report.gd), its end if long.
static func since_reported(max_bytes := 40 * 1024) -> String:
	var t := FileAccess.get_file_as_string(FILE)
	var at := t.rfind(REPORTED)
	if at >= 0:
		t = t.substr(at + REPORTED.length())
	t = t.strip_edges()
	if t.length() > max_bytes:
		t = "…(the start left out)\n" + t.substr(t.length() - max_bytes)
	return t

static func mark_reported() -> void:
	_lock.lock()
	_append("%s\n" % REPORTED)
	_lock.unlock()
