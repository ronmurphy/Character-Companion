# Is there a newer Character Companion on GitHub? (the user, 2026-12-11: "a check github for a new
# version > download update", as DroidACP does; Updates in Settings, mockups/shots/app/update-check-options.jpg.)
# When there is one, ui/update_bar.gd says so over every screen (the user, 2027-01-01, after two of five players came to
# the game with an old version: the banner was only on the character list, asked for twice a day, and Later hid it).
# Releases are tagged build-YYYY-MM-DD-HHMM (cc-release.sh) and the app knows its own build time
# (res://build_stamp.json): a release is newer when its tag's digits are bigger. Checked when asked, and by itself as
# the app opens or comes back, a table is joined, and every half hour, never within 10 minutes of the last
# (GitHub allows 60 an hour from one network without a login, and a whole table shares one).
# Android: the APK downloads into Download/, the player opens that folder (one tap) and taps the file;
# the app never asks to install apps itself (no REQUEST_INSTALL_PACKAGES: Play Protect flags apps with
# it, DroidACP's finding), and the next start deletes the APK once this build is that one or newer.
# Windows and Linux: the release's zip opens in the browser.
extends Node

const API := "https://api.github.com/repos/ronmurphy/Character-Companion/releases/latest"
const PAGE := "https://github.com/ronmurphy/Character-Companion/releases/latest"
const CFG := "user://update.cfg"
const FOLDER_URI := "content://com.android.externalstorage.documents/document/primary%3ADownload"
const GAP := 600.0  # seconds between two checks by itself
const STALL := 30  # seconds without a byte: the download has stopped (the connection can stay open, and say nothing)

signal changed

var latest := {}  # {tag, digits, apk, win, linux}: the newest release's
var status := ""  # "", "checking", "new", "none", "error", "downloading", "downloaded"
var said := ""  # the last error or note, in words
var file := ""  # the APK in Download/, once fetched
var os_name := OS.get_name()  # (a check sets another)
var fails := 0  # downloads of the newest that stopped, one after another
var in_browser := false  # a computer: the zip went to the browser
var api := API  # (a check asks a server of its own)
var _http: HTTPRequest
var _dl: HTTPRequest
var _watch: Timer  # each second of a download
var _got := 0  # its bytes, and for how many seconds no more have come
var _still := 0

static var _one: Node  # the one (added to the tree a frame late, so not found by name before then)

static func get_up(tree: SceneTree) -> Node:
	if is_instance_valid(_one):
		return _one
	var u = tree.root.get_node_or_null("Update")
	if u == null:
		u = load("res://core/update.gd").new()
		u.name = "Update"
		tree.root.add_child.call_deferred(u)
		u._load()
	_one = u
	return u

# This build's time as digits ("202612111425"), "" when run from the editor (no stamp).
static func mine() -> String:
	if not FileAccess.file_exists("res://build_stamp.json"):
		return ""
	var s = JSON.parse_string(FileAccess.get_file_as_string("res://build_stamp.json"))
	return digits(str(s.get("built", ""))) if s is Dictionary else ""

static func digits(s: String) -> String:
	var out := ""
	for ch in s:
		if ch >= "0" and ch <= "9":
			out += ch
	return out

# A tag's digits newer than this build's (both a full date and time, 12 digits).
static func newer(tag_digits: String, my_digits: String) -> bool:
	return tag_digits.length() == 12 and my_digits.length() == 12 and tag_digits > my_digits

# "2026-12-11 15:45" from the digits.
static func when(d: String) -> String:
	if d.length() != 12:
		return d
	return "%s-%s-%s %s:%s" % [d.substr(0, 4), d.substr(4, 2), d.substr(6, 2), d.substr(8, 2), d.substr(10, 2)]

func _load() -> void:
	var c := ConfigFile.new()
	if c.load(CFG) != OK:
		return
	latest = c.get_value("u", "latest", {})
	file = str(c.get_value("u", "file", ""))
	_half_gone(c)
	if not latest.is_empty():
		status = "new" if newer(str(latest.get("digits", "")), mine()) else "none"
	if file != "" and status == "new" and FileAccess.file_exists(file):
		status = "downloaded"
	_cleanup(c)

# The app was closed in the middle of a download: half an APK is no use, and would be offered as ready to install.
func _half_gone(c: ConfigFile) -> void:
	var part := str(c.get_value("u", "part", ""))
	if part == "":
		return
	if FileAccess.file_exists(part):
		DirAccess.remove_absolute(part)
	if file == part:
		file = ""
	c.set_value("u", "file", file)
	c.set_value("u", "part", "")
	c.save(CFG)

func _save(extra := {}) -> void:
	var c := ConfigFile.new()
	c.load(CFG)
	c.set_value("u", "latest", latest)
	c.set_value("u", "file", file)
	for k in extra:
		c.set_value("u", k, extra[k])
	c.save(CFG)

# The APK downloaded for an update this build already is (or is newer than): deleted (DroidACP does
# it in the new version right after the install; with no receiver here, at the next start).
func _cleanup(c: ConfigFile) -> void:
	var got := str(c.get_value("u", "file_digits", ""))
	if file == "" or got == "" or mine() == "" or mine() < got:
		return
	if FileAccess.file_exists(file):
		DirAccess.remove_absolute(file)
	file = ""
	c.set_value("u", "file", "")
	c.set_value("u", "file_digits", "")
	c.save(CFG)

# What the bar over every screen says (ui/update_bar.gd): "" (this build is the newest, or nobody knows better), "new",
# "downloading", "downloaded" (Android: its file is there to tap), "browser" (a computer: the zip went there), "failed".
# Not by `status`, which a check under way or one without internet changes.
func need() -> String:
	if not newer(str(latest.get("digits", "")), mine()):
		return ""
	if status == "downloading":
		return "downloading"
	if file != "" and file.contains(str(latest.get("tag", "-"))) and FileAccess.file_exists(file):
		return "downloaded"
	if fails > 0:
		return "failed"
	return "browser" if in_browser else "new"

# Asks GitHub. auto: by itself, only when the last check is 10 minutes old.
func check(auto := false) -> void:
	if status in ["checking", "downloading"] or mine() == "":
		return
	if not is_inside_tree():
		await tree_entered
	var c := ConfigFile.new()
	c.load(CFG)
	if auto and Time.get_unix_time_from_system() - float(c.get_value("u", "checked", 0.0)) < GAP:
		return
	if _http == null:
		_http = HTTPRequest.new()
		_http.timeout = 20.0
		add_child(_http)
		_http.request_completed.connect(_checked)
	status = "checking"
	said = ""
	changed.emit()
	if _http.request(api, ["Accept: application/vnd.github+json", "User-Agent: CharacterCompanion"]) != OK:
		status = "error"
		said = "Couldn't reach GitHub."
		changed.emit()

func _checked(result: int, code: int, _h: PackedStringArray, body: PackedByteArray) -> void:
	var j = JSON.parse_string(body.get_string_from_utf8()) if result == HTTPRequest.RESULT_SUCCESS else null
	if code != 200 or not (j is Dictionary):
		status = "error"
		said = "GitHub is busy (too many checks from this Wi-Fi): try again in a while." if code in [403, 429] else "Couldn't reach GitHub (no internet?)."
		_save({"checked": Time.get_unix_time_from_system() + (3600.0 - GAP if code in [403, 429] else 0.0)})  # busy: by itself again in an hour
		changed.emit()
		return
	var tag := str(j.get("tag_name", ""))
	var l := {"tag": tag, "digits": digits(tag)}
	for a in j.get("assets", []):
		var n := str(a.get("name", ""))
		var url := str(a.get("browser_download_url", ""))
		if n.ends_with(".apk") and not l.has("apk"):
			l["apk"] = url
		elif n.ends_with("Windows.zip"):
			l["win"] = url
		elif n.ends_with("Linux.zip"):
			l["linux"] = url
	if str(latest.get("tag", "")) != tag:
		fails = 0
		in_browser = false
	latest = l
	status = "new" if newer(str(l.digits), mine()) else "none"
	if status == "new" and file != "" and FileAccess.file_exists(file) and file.contains(tag):
		status = "downloaded"
	said = ""
	_save({"checked": Time.get_unix_time_from_system()})
	changed.emit()

# Android: the APK into Download/ (then open_folder); elsewhere the zip in the browser.
func download() -> void:
	if latest.is_empty():
		return
	if os_name != "Android":
		var url := str(latest.get("win" if os_name == "Windows" else "linux", ""))
		in_browser = true
		OS.shell_open(url if url != "" else PAGE)
		changed.emit()
		return
	if not latest.has("apk"):
		status = "error"
		fails += 1
		said = "The new version is still being put up: try again in a few minutes."
		changed.emit()
		return
	var dir := OS.get_system_dir(OS.SYSTEM_DIR_DOWNLOADS)
	var path := dir.path_join("CharacterCompanion-%s.apk" % str(latest.tag))
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)
	if _dl == null:
		_dl = HTTPRequest.new()
		_dl.timeout = 0.0
		add_child(_dl)
		_dl.request_completed.connect(_downloaded)
		_watch = Timer.new()
		_watch.timeout.connect(_look_still)
		add_child(_watch)
	if file != "" and file != path and FileAccess.file_exists(file):
		DirAccess.remove_absolute(file)  # an older one, never installed
	_dl.download_file = path
	file = path
	status = "downloading"
	said = ""
	_save({"part": path})
	_got = 0
	_still = 0
	_watch.start()
	changed.emit()
	if _dl.request(str(latest.apk), ["User-Agent: CharacterCompanion"]) != OK:
		_stopped("Couldn't start the download.")

# Nothing has come for half a minute: stopped, so Try again is there (a download that hung had no way out but a restart).
# Counted in the app's own seconds: a phone asleep doesn't count.
func _look_still() -> void:
	if status != "downloading":
		_watch.stop()
		return
	var got := _dl.get_downloaded_bytes()
	_still = _still + 1 if got == _got else 0
	_got = got
	if _still >= STALL:
		_dl.cancel_request()
		_stopped("The download stopped: nothing came for %d seconds" % STALL)

func _stopped(why: String) -> void:
	_watch.stop()
	if file != "" and FileAccess.file_exists(file):
		DirAccess.remove_absolute(file)  # a failed download goes at once
	status = "error"
	fails += 1
	said = why
	file = ""
	_save({"part": ""})
	changed.emit()

func _downloaded(result: int, code: int, _h: PackedStringArray, _b: PackedByteArray) -> void:
	if result != HTTPRequest.RESULT_SUCCESS or code != 200 or not FileAccess.file_exists(file):
		_stopped("The download stopped (code %d). Try again, or download it in the browser." % code if code > 0 else "The download couldn't be saved to the Download folder: download it in the browser instead.")
		return
	_watch.stop()
	status = "downloaded"
	fails = 0
	_save({"file_digits": str(latest.get("digits", "")), "part": ""})
	changed.emit()

# The APK in the browser (Android, when the app couldn't save it): the browser installs it.
func browser() -> void:
	OS.shell_open(str(latest.get("apk", PAGE)))

# How far the download is, "24 of 80 MB", "" when not downloading.
func progress() -> String:
	if status != "downloading" or _dl == null:
		return ""
	var got := _dl.get_downloaded_bytes() / 1048576
	var all := _dl.get_body_size() / 1048576
	return ("%d of %d MB" % [got, all]) if all > 0 else "%d MB" % got

# Files at the Download folder (DroidACP's URI); false when nothing opened it (say it in words).
func open_folder() -> bool:
	return OS.shell_open(FOLDER_URI) == OK

func file_name() -> String:
	return file.get_file()
