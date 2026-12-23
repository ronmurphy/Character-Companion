# The play history, saved as it happens (the Friday DM's ask, 2026-12-08: "the history saved with a
# date-time file name in the user's Documents, in a Companion folder"; old ones opened on demand; the
# user's "recap player" plays one back fast). One file a session, one event a line (JSON Lines), so a
# crash loses nothing and a replay reads it in order:
#   Documents/Companion/2026-12-11 19-30 Morrow's table.jsonl   (Android: the app's own history folder)
# with each map put up beside it (… .map-1.jpg). Recorded on the host's device, and on a DM's at
# someone else's table. Events ({"k": kind, "t": seconds from the start, …}):
#   start {v, table, at, by, dev}  players {list: [names]}     map {n, file, grid, name}
#   face {id, jpg} (a player's picture, base64: id is their device, a token's owner; dev: this device's own)
#   tok {tk} (a token new or changed)  move {id, c, r}  gone {id}
#   fight {f} (the turn order: round, whose turn)   log {e} (an entry, new or changed: same id = changed)
#   log_clear (the DM ended the fight)              end
# PlayHistory.read(path) → the events; state_at(events, t) → the table as it stood then.
extends Node

const VERSION := 1
const CHECK_EVERY := 0.5  # tokens and maps are compared this often; the rest comes by signal

var path := ""  # the file being written, "" when not recording
var _f: FileAccess
var _t0 := 0  # ticks (ms) at the start
var _maps := 0
var _map_key := ""  # the map file now
var _toks := {}  # id → the token as last written
var _fight := ""
var _players := ""
var _faces := {}  # device → its picture's hash, as last written
var _logs := {}  # entry id → the entry as last written (JSON)
var _wait := 0.0

static func dir() -> String:
	if OS.get_environment("CC_HISTORY_DIR") != "":
		return OS.get_environment("CC_HISTORY_DIR")  # tests: their own
	# A test, a render or the table bot (godot -s res://tests/…, res://tools/table_bot.gd): never the
	# player's Documents (a render's pretend table wrote one there, 2026-12-09).
	if testing():
		return OS.get_cache_dir().path_join("cc-test-history")
	if OS.has_feature("mobile"):
		return ProjectSettings.globalize_path("user://history")
	return OS.get_system_dir(OS.SYSTEM_DIR_DOCUMENTS).path_join("Companion")

static func testing() -> bool:
	var args := OS.get_cmdline_args()
	var si := args.find("-s")
	return si >= 0 and si + 1 < args.size() and (str(args[si + 1]).begins_with("res://tests/") or str(args[si + 1]) == "res://tools/table_bot.gd")

# Where it is, as a player reads it: "Documents/Companion/2026-12-11 19-30 Morrow's table.jsonl".
static func shown(file: String) -> String:
	if OS.has_feature("mobile"):
		return "the app's history folder: " + file.get_file()
	var docs := OS.get_system_dir(OS.SYSTEM_DIR_DOCUMENTS)
	return ("Documents/" + file.trim_prefix(docs).trim_prefix("/")) if docs != "" and file.begins_with(docs) else file

# A name Windows takes: no : / \ * ? " < > |.
static func safe(s: String) -> String:
	var out := ""
	for c in s:
		if c.unicode_at(0) < 32:
			continue
		out += "-" if c in ":/\\*?\"<>|" else c
	return out.strip_edges().left(60)

func _net():
	return get_parent()

# Recording: hosting, or the DM at someone else's table. Test runs (their own ports) only with a
# folder of their own, never into the user's Documents.
func _wanted() -> bool:
	var net = _net()
	if OS.get_environment("CC_TABLE_PORTS") != "" and OS.get_environment("CC_HISTORY_DIR") == "":
		return false
	return net != null and (net.role == "host" or (net.role == "guest" and net.is_dm() and str(net.status).begins_with("At ")))

func _ready() -> void:
	var net = _net()
	net.changed.connect(_on_changed)
	net.combat_changed.connect(_check_log)
	net.fight_changed.connect(_check_fight)
	net.turn_changed.connect(_check_fight)

func _process(d: float) -> void:
	_wait -= d
	if _wait > 0.0:
		return
	_wait = CHECK_EVERY
	if path == "":
		if _wanted():
			_start()
		return
	if not _wanted():
		_stop()
		return
	_check_faces()
	_check_map()

func _on_changed() -> void:
	if path == "" and _wanted():
		_start()
	elif path != "" and not _wanted():
		_stop()
	if path != "":
		_check_players()

func _start() -> void:
	var net = _net()
	DirAccess.make_dir_recursive_absolute(dir())
	var stamp := Time.get_datetime_string_from_system().replace("T", " ").left(16).replace(":", "-")
	var base := dir().path_join("%s %s" % [stamp, safe(str(net.table_name) if str(net.table_name) != "" else "table")])
	path = base + ".jsonl"
	var k := 2
	while FileAccess.file_exists(path):
		path = "%s (%d).jsonl" % [base, k]
		k += 1
	_f = FileAccess.open(path, FileAccess.WRITE)
	if _f == null:
		path = ""
		return
	_t0 = Time.get_ticks_msec()
	_maps = 0
	_map_key = ""
	_toks = {}
	_fight = ""
	_players = ""
	_faces = {}
	_logs = {}
	_put({"k": "start", "v": VERSION, "table": str(net.table_name), "at": Time.get_datetime_string_from_system(), "by": str(net.device_name()), "dev": str(net.my_id())})
	_check_players()
	_check_faces()
	_check_map()
	_check_fight()
	_check_log()

func _stop() -> void:
	if _f != null:
		_put({"k": "end"})
		_f.close()
	_f = null
	path = ""

func _exit_tree() -> void:
	_stop()

func _put(e: Dictionary) -> void:
	if _f == null:
		return
	e["t"] = snappedf((Time.get_ticks_msec() - _t0) / 1000.0, 0.1)
	_f.store_line(JSON.stringify(e))
	_f.flush()  # on the disk now: a crash keeps it

func _check_players() -> void:
	var names: Array = _net().players().map(func(p): return str(p.get("name", "?")) + (" (DM)" if p.get("dm", false) else ""))
	var key := JSON.stringify(names)
	if key != _players:
		_players = key
		_put({"k": "players", "list": names})

# The players' pictures, so a replay has their faces (the test party's are the app's own).
func _check_faces() -> void:
	var pics: Dictionary = _net().pics
	for d in pics:
		var h := hash(pics[d])
		if _faces.get(d) != h and not str(d).begins_with("test:"):
			_faces[d] = h
			_put({"k": "face", "id": str(d), "jpg": str(pics[d])})

# The map put up and its tokens: a new map's picture beside the file; each token new, moved,
# changed or gone since the last look.
func _check_map() -> void:
	var rec: Dictionary = _net().host_rec()
	var img := str(rec.get("map", ""))
	if img != "" and img != _map_key and FileAccess.file_exists(img):
		_map_key = img
		_maps += 1
		var copy := path.trim_suffix(".jsonl") + ".map-%d.%s" % [_maps, img.get_extension().to_lower()]
		DirAccess.copy_absolute(ProjectSettings.globalize_path(img), copy)
		_put({"k": "map", "n": _maps, "file": copy.get_file(), "grid": rec.get("grid", {}), "name": str(rec.get("name", ""))})
		_toks = {}  # a new map: its tokens all new
	var seen := {}
	for tk in rec.get("tokens", []) if rec.get("tokens") is Array else []:
		if not (tk is Dictionary) or str(tk.get("id", "")) == "":
			continue
		var id := str(tk.id)
		seen[id] = true
		var x: Dictionary = tk.duplicate()
		x.erase("me")  # this device's own mark, not the table's
		var now := JSON.stringify(x)
		if _toks.has(id) and JSON.stringify(_toks[id]) == now:
			continue
		var was = _toks.get(id)  # as it was, not read back (that turns 7 into 7.0)
		_toks[id] = x
		if was is Dictionary and _only_moved(was, x):
			_put({"k": "move", "id": id, "c": int(x.get("c", 0)), "r": int(x.get("r", 0))})
		else:
			_put({"k": "tok", "tk": x})
	for id in _toks.keys():
		if not seen.has(id):
			_toks.erase(id)
			_put({"k": "gone", "id": id})

static func _only_moved(a: Dictionary, b: Dictionary) -> bool:
	var a2 := a.duplicate()
	var b2 := b.duplicate()
	for k in ["c", "r"]:
		a2.erase(k)
		b2.erase(k)
	return JSON.stringify(a2) == JSON.stringify(b2)

func _check_fight() -> void:
	if path == "":
		return
	var f: Dictionary = _net().fight
	var key := JSON.stringify(f)
	if key != _fight:
		_fight = key
		_put({"k": "fight", "f": f})

func _check_log() -> void:
	if path == "":
		return
	var entries: Array = _net().combat_log
	if entries.is_empty() and not _logs.is_empty():
		_logs = {}
		_put({"k": "log_clear"})
		return
	for e in entries:
		var id := str(e.get("id", ""))
		var now := JSON.stringify(e)
		if id != "" and _logs.get(id, "") != now:
			_logs[id] = now
			_put({"k": "log", "e": e})

# ---------- reading one back (the recap player builds on this) ----------

static func read(file: String) -> Array:
	var out := []
	var f := FileAccess.open(file, FileAccess.READ)
	if f == null:
		return out
	while not f.eof_reached():
		var line := f.get_line().strip_edges()
		if line == "":
			continue
		var e = JSON.parse_string(line)
		if e is Dictionary:
			out.append(e)  # a line cut short by a crash is skipped
	return out

static func duration(events: Array) -> float:
	return float(events[-1].get("t", 0.0)) if events.size() else 0.0

# The table as it stood at `t` seconds: {map: {n, file, grid, name}, tokens: {id: token}, order: [ids],
# fight, log: [entries], players: [names], faces: {device: base64 JPEG}, ended}.
static func state_at(events: Array, t := INF) -> Dictionary:
	var s := {"map": {}, "tokens": {}, "order": [], "fight": {}, "log": [], "players": [], "faces": {}, "ended": false}
	for e in events:
		if float(e.get("t", 0.0)) > t:
			break
		apply(s, e)
	return s

static func apply(s: Dictionary, e: Dictionary) -> void:
	match str(e.get("k", "")):
		"players": s.players = e.get("list", [])
		"face": s.faces[str(e.get("id", ""))] = str(e.get("jpg", ""))
		"map":
			s.map = {"n": e.get("n"), "file": e.get("file"), "grid": e.get("grid", {}), "name": e.get("name", "")}
			s.tokens = {}
			s.order = []
		"tok":
			var tk: Dictionary = e.get("tk", {})
			var id := str(tk.get("id", ""))
			if not s.tokens.has(id):
				s.order.append(id)
			s.tokens[id] = tk.duplicate()
		"move":
			var tk = s.tokens.get(str(e.get("id", "")))
			if tk is Dictionary:
				tk["c"] = e.get("c")
				tk["r"] = e.get("r")
		"gone":
			s.tokens.erase(str(e.get("id", "")))
			s.order.erase(str(e.get("id", "")))
		"fight": s.fight = e.get("f", {})
		"log":
			var le: Dictionary = e.get("e", {})
			var done := false
			for x in s.log:
				if str(x.get("id", "")) == str(le.get("id", "")):
					x.merge(le, true)
					done = true
			if not done:
				s.log.append(le.duplicate(true))
		"log_clear": s.log = []
		"end": s.ended = true
