# A problem report (the user's pick, 2026-12-07: A, plus D's question after a crash; picture in
# mockups/shots/app/report-options.png): one plain text file with the player's note, the device
# and app version, the characters' sheets, and the app's log (this run and the one before), for
# the user to hand to their agent. Sent to the table's host, or saved in Downloads to email.
extends RefCounted

const LOG_DIR := "user://logs"
const LOG_TAIL := 150 * 1024  # bytes of each log kept: the end, where the trouble is
const PREFS := "user://app.cfg"

# The report's text. sheets: the characters (dictionaries) to put in.
static func build(note: String, sheets: Array, with_log := true) -> String:
	var out := PackedStringArray()
	out.append("Character Companion problem report")
	out.append("When: %s" % Time.get_datetime_string_from_system(false, true))
	out.append("App: %s%s" % [str(ProjectSettings.get_setting("application/config/version", "?")), " (test build)" if OS.is_debug_build() else ""])
	out.append("Device: %s · %s %s · %s" % [OS.get_model_name(), OS.get_name(), OS.get_version(), _screen()])
	out.append("")
	out.append("== What happened (the player's words) ==")
	out.append(note.strip_edges() if note.strip_edges() != "" else "(no note)")
	out.append("")
	if with_log:
		var logs := log_files()
		for i in range(mini(2, logs.size())):
			out.append("== The app's log: %s (%s) ==" % ["this run" if i == 0 else "the run before", logs[i].get_file()])
			out.append(_tail(logs[i]))
			out.append("")
		# Every run's errors with their times and the taps before them (core/trail.gd), since the last report.
		var errs: String = load("res://core/trail.gd").since_reported()
		if errs != "":
			out.append("== Errors since the last report, every run (cc-errors.log) ==")
			out.append(errs)
			out.append("")
	for c in sheets:
		if c is Dictionary:
			out.append("== Sheet: %s ==" % str(c.get("identity", {}).get("name", "?") if c.get("identity") is Dictionary else "?"))
			out.append(JSON.stringify(c, "  ", false))
			out.append("")
	return "\n".join(out)

static func _screen() -> String:
	var s := DisplayServer.screen_get_size()
	return "%d×%d, %d dpi" % [s.x, s.y, DisplayServer.screen_get_dpi()]

# The log files, newest first: godot.log is this run; Godot renames the older ones with the time.
static func log_files() -> Array:
	var names := Array(DirAccess.get_files_at(LOG_DIR)).filter(func(f): return f.begins_with("godot") and f.ends_with(".log"))
	names.sort()
	names.reverse()  # godot2026-…T…log by time, newest first
	var out := []
	if "godot.log" in names:
		out.append(LOG_DIR.path_join("godot.log"))
	for f in names:
		if f != "godot.log":
			out.append(LOG_DIR.path_join(f))
	return out

static func _tail(path: String) -> String:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return "(can't read it)"
	var n := f.get_length()
	if n > LOG_TAIL:
		f.seek(n - LOG_TAIL)
	var t := f.get_buffer(mini(n, LOG_TAIL)).get_string_from_utf8()
	return ("…(the start left out)\n" if n > LOG_TAIL else "") + t

# A short name for the file: who and when.
static func file_name(who: String) -> String:
	var d := Time.get_datetime_dict_from_system()
	var safe := who.to_lower().validate_filename().replace(" ", "-")
	return "CharacterCompanion-report-%s-%04d%02d%02d-%02d%02d%02d.txt" % [safe if safe != "" else "player", d.year, d.month, d.day, d.hour, d.minute, d.second]

# Where a report is saved on this device: Downloads (the phone's Files app can email it), or the
# app's own folder when Downloads can't be written.
static func save(text: String, who: String, folder := "") -> String:
	var dirs := [folder] if folder != "" else []
	dirs.append(OS.get_system_dir(OS.SYSTEM_DIR_DOWNLOADS))
	dirs.append("user://reports")
	for d in dirs:
		if d == "":
			continue
		DirAccess.make_dir_recursive_absolute(d)
		var p: String = d.path_join(file_name(who))
		var f := FileAccess.open(p, FileAccess.WRITE)
		if f != null:
			f.store_string(text)
			f.close()
			return ProjectSettings.globalize_path(p)
	return ""

# The host keeps the reports players send in one folder: Documents/Character Companion reports on
# a computer (where the user's agent reads them), Downloads on a phone or tablet.
static func host_folder() -> String:
	if OS.get_environment("CC_REPORT_DIR") != "":  # tests: not the user's Documents
		return OS.get_environment("CC_REPORT_DIR")
	if OS.has_feature("mobile"):
		return OS.get_system_dir(OS.SYSTEM_DIR_DOWNLOADS)
	var docs := OS.get_system_dir(OS.SYSTEM_DIR_DOCUMENTS)
	return (docs if docs != "" else OS.get_user_data_dir()).path_join("Character Companion reports")

# D's question: the run before this one logged a script error or a crash, and hasn't been asked
# about. Returns that log's file name, or "". Not for a run of another build (the user, 2026-12-21:
# 'the laptop is showing "report a problem" again', for an error the new build had already fixed): the
# app was updated since. That error is still in cc-errors.log, and goes with the next report.
static func last_run_trouble() -> String:
	var logs := log_files()
	if logs.size() < 2:
		return ""
	var prev: String = logs[1]
	var cf := ConfigFile.new()
	cf.load(PREFS)
	if str(cf.get_value("app", "report_asked", "")) == prev.get_file():
		return ""
	var Trail = load("res://core/trail.gd")
	if not _has_line(prev, Trail.BUILD + Trail.build()):
		return ""
	var t := _tail(prev)
	var sent := t.rfind(REPORTED)
	if sent >= 0:
		t = t.substr(sent)  # only what went wrong after the report
	return prev.get_file() if (t.contains("SCRIPT ERROR") or t.contains("crashed")) else ""

# Near the top of a log (this run's build is written there as the app starts).
static func _has_line(path: String, line: String) -> bool:
	var f := FileAccess.open(path, FileAccess.READ)
	for i in 200:
		if f == null or f.eof_reached():
			return false
		if f.get_line() == line:
			return true
	return false

# Once a report is sent or saved, the older runs' logs go, so the next launch doesn't ask about
# them again (the user, 2026-12-07: "once a report has been sent, or the file saved, delete the
# log, so a restart won't show a old log error"). This run's log can't go (Godot writes to it):
# a line in it marks what's been reported, and last_run_trouble only reads past it.
const REPORTED := "CC: problem report sent"

static func logs_reported() -> void:
	for p in log_files():
		if p.get_file() != "godot.log":
			DirAccess.remove_absolute(p)
	print(REPORTED)
	load("res://core/trail.gd").mark_reported()

static func mark_asked(log_name: String) -> void:
	var cf := ConfigFile.new()
	cf.load(PREFS)
	cf.set_value("app", "report_asked", log_name)
	cf.save(PREFS)
