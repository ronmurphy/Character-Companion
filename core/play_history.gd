# The play history, saved as it happens (the Friday DM's ask, 2026-12-08: "the history saved with a
# date-time file name in the user's Documents, in a Companion folder"; old ones opened on demand; the
# user's "recap player" plays one back fast). One file a session, one event a line (JSON Lines), so a
# crash loses nothing and a replay reads it in order:
#   Documents/Companion/2026-12-11 19-30 Morrow's table.jsonl   (Android: Documents/CharacterCompanion/History)
# with each map put up beside it (… .map-1.jpg). Recorded on the host's device, on a DM's at someone
# else's table, and on a player's who asked for it (NIGHT_KEY): the group's weekly comic is drawn from it
# (the user, 2026-12-24: "a detailed enough history log ... would make the comic accurate").
# The DM's device writes everything. Any other writes what its player may know ("eyes": "player"): the
# History's lines in the words that player reads, no creature's hit points, no secret rolls, a creature's
# square only when a line names it, and of the walls and rooms only what their own token has had in sight
# (core/seen_walls.gd; the user's yes, 2026-12-27), never a secret door: every device gets all the tokens and
# walls, those under the fog too (only the drawing hides them), so the file must not give them away.
# Events ({"k": kind, "t": seconds from the start, …}):
#   start {v, table, at, by, dev, eyes}  players {list: [names], who: {device: name}}  map {n, file, grid, name}
#   walls {walls, rooms, lights, light, fog, wall_tex, door_tex} (the DM's: all of it, doors opened, rooms revealed; a
#     player's: what they've seen so far, a piece of a wall too)  clock {s, w} (the game clock)
#   face {id, jpg} (a player's picture, base64: id is their device, a token's owner; dev: this device's own)
#   gear {id, who, worn: [names]} (what a player's character wears and holds, and when that changes)
#   hero {id, who, kin, cls: ["Rogue 3"]} (species and classes: every player's in the DM's, only its own in a player's)
#   light {w: "day", "dim" or "dark"} (the place's own light, as every screen at the table shows it)
#   npc {id, name, who, art, mood} (the DM's: an NPC whose token is on the map; never the DM's notes on them)
#   art {key, file} (a creature's picture that isn't the app's own, put beside the file)
#   tok {tk, type} (a token new or changed; type: "undead", "beast", in the DM's)  move {id, c, r}  gone {id}
#   fight {f} (the turn order: round, whose turn)
#   log {e, w: [title, the line under it], hurt, hard, nat} (an entry, new or changed: same id = changed; w: as the History
#     says it; hurt: "Bloodied" or "Barely standing" after it; hard: light, solid, heavy or huge for the target's size;
#     nat: [{by: a player, n: 20 or 1}], their natural 20 or 1: the gold or cracked heart, core/naturals.gd)
#   log_clear (the DM ended the fight)              end
# PlayHistory.read(path) → the events; state_at(events, t) → the table as it stood then.
extends Node

const VERSION := 2  # 2: walls, the clock, the History's words, a player's own copy (2026-12-24)
const CombatLog := preload("res://ui/combat_log.gd")
const Walls := preload("res://core/walls.gd")
const Things := preload("res://core/things.gd")
const Clock := preload("res://core/clock.gd")
const Hurt := preload("res://core/hurt.gd")
const Naturals := preload("res://core/naturals.gd")
const MapPrep := preload("res://core/map_prep.gd")
const Monsters := preload("res://core/monsters.gd")
const SeenWalls := preload("res://core/seen_walls.gd")
const NIGHT_KEY := "keep_the_night"  # user://app.cfg: a player's device keeps a copy too ("1")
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
var _worn := {}  # device → what they wear, as last written
var _heroes := {}  # device → who the character is, as last written
var _light := ""
var _npcs := {}  # NPC id → as last written
var _art := {}  # a creature's key → true once its own picture is beside the file
var _logs := {}  # entry id → the entry as last written (JSON)
var _wait := 0.0
var _full := true  # the DM's device: everything; else only what its player may know
var _walls := 0  # the walls, rooms and lights as last written (their hash)
var _clock := ""
var _seen := {}  # a player's copy: a map's picture → what they've seen of its walls (SeenWalls)
var seen_every := 20.0  # seconds between two lines of them, while they walk on (a check: 0)
var _seen_at := -INF  # when the last was written
var _seen_n := 0  # …and how many walls it had
var _dv := 0  # their darkvision in feet, looked up now and then in the dark
var _dv_at := -INF

static func dir() -> String:
	if OS.get_environment("CC_HISTORY_DIR") != "":
		return OS.get_environment("CC_HISTORY_DIR")  # tests: their own
	# A test, a render or the table bot (godot -s res://tests/…, res://tools/table_bot.gd): never the
	# player's Documents (a render's pretend table wrote one there, 2026-12-09).
	if testing():
		return OS.get_cache_dir().path_join("cc-test-history")
	if OS.has_feature("mobile"):
		return OS.get_system_dir(OS.SYSTEM_DIR_DOCUMENTS).path_join("CharacterCompanion").path_join("History")
	return OS.get_system_dir(OS.SYSTEM_DIR_DOCUMENTS).path_join("Companion")

# Where Android keeps it when Documents won't take it (as the maps and the faces do).
static func own_dir() -> String:
	return ProjectSettings.globalize_path("user://history")

static func testing() -> bool:
	var args := OS.get_cmdline_args()
	var si := args.find("-s")
	return si >= 0 and si + 1 < args.size() and (str(args[si + 1]).begins_with("res://tests/") or str(args[si + 1]) == "res://tools/table_bot.gd")

# Where it is, as a player reads it: "Documents/Companion/2026-12-11 19-30 Morrow's table.jsonl".
static func shown(file: String) -> String:
	if file.begins_with(own_dir()):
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

static func night_on() -> bool:
	return load("res://ui/dm_dock.gd").pref(NIGHT_KEY, "0") == "1"

static func set_night(on: bool) -> void:
	load("res://ui/dm_dock.gd").set_pref(NIGHT_KEY, "1" if on else "0")

# Recording: hosting, the DM at someone else's table, or a player who keeps a copy. Test runs (their own ports) only with a
# folder of their own, never into the user's Documents.
func _wanted() -> bool:
	var net = _net()
	if OS.get_environment("CC_TABLE_PORTS") != "" and OS.get_environment("CC_HISTORY_DIR") == "":
		return false
	return net != null and (net.role == "host" or (net.role == "guest" and (net.is_dm() or night_on()) and (str(net.status).begins_with("At ") or _held())))

# On the way back to the table this file is of (the screen was off, the Wi-Fi dropped, the host has to
# let this device in again): the file stays open and waits, so an evening is one file (the review,
# 2026-12-24: each time the screen went off began another).
func _held() -> bool:
	var net = _net()
	return path != "" and net.role == "guest" and not net._retry.is_empty()

func _ready() -> void:
	var net = _net()
	net.changed.connect(_on_changed)
	net.combat_changed.connect(_check_log)
	net.fight_changed.connect(_check_fight)
	net.turn_changed.connect(_check_fight)

func _process(d: float) -> void:
	var sw = _seen.get(_map_key)
	if sw != null and sw.busy():
		sw.step(2000)  # 2 ms a frame: a big map on a phone takes some frames
	_wait -= d
	if _wait > 0.0:
		return
	_wait = CHECK_EVERY
	if path == "":
		if _wanted():
			_start()
		return
	if not _wanted() or _full != _net().is_dm():
		_stop()  # (somebody else is the DM now: a file of its own, from the next look)
		return
	if _held():
		return
	_check_faces()
	_check_heroes()
	_check_map()
	_check_walls()
	_check_clock()

func _on_changed() -> void:
	if path == "" and _wanted():
		_start()
	elif path != "" and (not _wanted() or _full != _net().is_dm()):
		_stop()
	if path != "" and not _held():
		_check_players()

func _start() -> void:
	var net = _net()
	var stamp := Time.get_datetime_string_from_system().replace("T", " ").left(16).replace(":", "-")
	for at in [dir()] + ([own_dir()] if OS.has_feature("mobile") else []):
		DirAccess.make_dir_recursive_absolute(at)
		var base: String = str(at).path_join("%s %s" % [stamp, safe(str(net.table_name) if str(net.table_name) != "" else "table")])
		path = base + ".jsonl"
		var k := 2
		while FileAccess.file_exists(path):
			path = "%s (%d).jsonl" % [base, k]
			k += 1
		_f = FileAccess.open(path, FileAccess.WRITE)
		if _f != null:
			break
	if _f == null:
		path = ""
		return
	_full = net.is_dm()
	_t0 = Time.get_ticks_msec()
	_maps = 0
	_map_key = ""
	_toks = {}
	_fight = ""
	_players = ""
	_faces = {}
	_logs = {}
	_worn = {}
	_heroes = {}
	_light = ""
	_npcs = {}
	_art = {}
	_walls = 0
	_clock = ""
	_seen = {}
	_seen_at = -INF
	_put({"k": "start", "v": VERSION, "table": str(net.table_name), "at": Time.get_datetime_string_from_system(), "by": str(net.device_name()), "dev": str(net.my_id()), "eyes": "dm" if _full else "player"})
	_check_players()
	_check_faces()
	_check_heroes()
	_check_map()
	_check_walls()
	_check_clock()
	_check_fight()
	_check_log()

func _stop() -> void:
	if _f != null:
		_put_seen(true)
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
	var who := {}
	for p in _net().players():
		who[str(p.get("id", ""))] = str(p.get("name", "?"))
	var key := JSON.stringify([names, who])
	if key != _players:
		_players = key
		_put({"k": "players", "list": names, "who": who})
	for p in _net().players():
		if not (p.get("worn") is Array):
			continue  # away, just back, or an older app: not told
		var worn: Array = p.worn
		if worn != _worn.get(str(p.get("id", "")), []):
			_worn[str(p.id)] = worn
			_put({"k": "gear", "id": str(p.id), "who": str(p.get("name", "?")), "worn": worn})

# The players' pictures, so a replay has their faces (the test party's are the app's own).
func _check_faces() -> void:
	var pics: Dictionary = _net().pics
	for d in pics:
		var h := hash(pics[d])
		if _faces.get(d) != h and not str(d).begins_with("test:"):
			_faces[d] = h
			_put({"k": "face", "id": str(d), "jpg": str(pics[d])})

# Who the characters are: the comic can draw a stand-in for one it has no model of (Panel Maker's ask, 2026-12-26).
func _check_heroes() -> void:
	var net = _net()
	for p in net.players():
		var id := str(p.get("id", ""))
		var sh: Dictionary = net.ch if id == net.my_id() else net.sheet_for(id)  # (sheet_for: the DM's device only)
		if sh.is_empty() or net.is_dm_profile(sh) or not (sh.get("identity") is Dictionary):
			continue
		var kin = sh.identity.get("species")
		var x := {"id": id, "who": str(p.get("name", "?")), "kin": str(kin) if kin != null else "",
			"cls": (sh.classes as Array).filter(func(c): return c is Dictionary).map(func(c): return "%s %d" % [str(c.get("name", "")), int(c.get("level", 0))]) if sh.get("classes") is Array else []}
		if _heroes.get(id, {}) != x:
			_heroes[id] = x
			_put({"k": "hero"}.merged(x))

# The map put up and its tokens: a new map's picture beside the file; each token new, moved,
# changed or gone since the last look.
func _check_map() -> void:
	var rec: Dictionary = _net().host_rec()
	var img := str(rec.get("map", ""))
	if img != "" and img != _map_key and FileAccess.file_exists(img):
		_put_seen(true)  # (the map they leave)
		_map_key = img
		_maps += 1
		var copy := path.trim_suffix(".jsonl") + ".map-%d.%s" % [_maps, img.get_extension().to_lower()]
		DirAccess.copy_absolute(ProjectSettings.globalize_path(img), copy)
		_put({"k": "map", "n": _maps, "file": copy.get_file(), "grid": rec.get("grid", {}), "name": str(rec.get("name", ""))})
		_toks = {}  # a new map: its tokens all new
		if _seen.has(img):
			_seen[img].changed = true  # back on a map they know: what they knew of it, at once
			_seen_at = -INF
	if _map_key != "" and Walls.place(rec) != _light:
		_light = Walls.place(rec)
		_put({"k": "light", "w": _light})
	var seen := {}
	for tk in rec.get("tokens", []) if rec.get("tokens") is Array else []:
		if not (tk is Dictionary) or str(tk.get("id", "")) == "":
			continue
		var id := str(tk.id)
		seen[id] = true
		if not _full and str(tk.get("owner", "")) == "" and not tk.get("me", false):
			continue  # a creature: only when the History names it (_show_named)
		_put_npc(rec, str(tk.get("npc", "")))
		var x := _tok(tk)
		var now := JSON.stringify(x)
		if _toks.has(id) and JSON.stringify(_toks[id]) == now:
			continue
		var was = _toks.get(id)  # as it was, not read back (that turns 7 into 7.0)
		_toks[id] = x
		if was is Dictionary and _only_moved(was, x):
			_put({"k": "move", "id": id, "c": int(x.get("c", 0)), "r": int(x.get("r", 0))})
		else:
			var line := {"k": "tok", "tk": x}
			if _full and str(tk.get("owner", "")) == "" and str(tk.get("art", "")) != "":
				line["type"] = str(Monsters.of(tk).get("type", ""))
			_put(line)
			_put_art(x)
	for id in _toks.keys():
		if not seen.has(id):
			_toks.erase(id)
			_put({"k": "gone", "id": id})

# A token as it's written: all of it on the DM's device; for a player, who and where.
const SHOWN := ["id", "name", "art", "size", "color", "c", "r", "owner", "frame", "away", "shape"]

func _tok(tk: Dictionary) -> Dictionary:
	var x := {}
	for k in (tk.keys() if _full else SHOWN):
		if tk.has(k) and k != "me":  # (this device's own mark, not the table's)
			x[k] = tk[k]
	return x

# A player's copy: the creatures a line of the History names, where they stand now. Not one the DM hid: its line has its id.
func _show_named(e: Dictionary) -> void:
	var ids := []
	for k in ["from_id", "to_id", "tid", "tok"]:
		ids.append(str(e.get(k, "")))
	var names := []
	if e.get("in_ids") is Array:
		ids.append_array(e.in_ids)
	elif e.get("in") is Array:
		names.append_array(e["in"])  # an older app's
	# By its name only where the line has no id: of two Goblins, the one still hidden isn't the one hit.
	for side in [["from", "from_id"], ["to", "tok" if e.has("tok") else "to_id"], ["who", "tid"]]:
		if str(e.get(side[1], "")) == "":
			names.append(str(e.get(side[0], "")))
	for tk in _net().table_tokens():
		if not (tk is Dictionary) or str(tk.get("id", "")) == "" or tk.get("hide", false) == true or not (str(tk.id) in ids or (str(tk.get("name", "")) != "" and str(tk.name) in names)):
			continue
		var x := _tok(tk)
		if JSON.stringify(_toks.get(str(tk.id), {})) != JSON.stringify(x):
			_toks[str(tk.id)] = x
			_put({"k": "tok", "tk": x})
			_put_art(x)

# A creature's own picture (the DM's folder of monsters, not the app's), once, beside the file.
func _put_art(tk: Dictionary) -> void:
	var key := str(tk.get("art", ""))
	if key == "" or _art.has(key):
		return
	_art[key] = true
	var from: String = Monsters.my_pic_file(key)
	if from == "":
		return
	var copy := path.trim_suffix(".jsonl") + ".art-%s.%s" % [safe(key), from.get_extension().to_lower()]
	if DirAccess.copy_absolute(from, copy) == OK:
		_put({"k": "art", "key": key, "file": copy.get_file()})

# The DM's own copy: who an NPC on the map is. Not the notes: those are the story still to come.
func _put_npc(rec: Dictionary, id: String) -> void:
	var n: Dictionary = MapPrep.npc(rec, id) if _full and id != "" else {}
	if n.is_empty():
		return
	var x := {"id": id, "name": n.name, "who": n.who, "art": n.key, "mood": n.mood}
	if _npcs.get(id, {}) != x:
		_npcs[id] = x
		_put({"k": "npc"}.merged(x))

# The DM's: walls and doors, rooms and what's lifted, the lights, the furniture (core/things.gd). By hash: a big map has hundreds.
func _check_walls() -> void:
	var rec: Dictionary = _net().host_rec()
	if rec.is_empty():
		return
	if not _full:
		_look_round(rec)
		_put_seen()
		return
	var now := {"walls": Walls.of(rec), "rooms": Walls.rooms_of(rec), "lights": Walls.lights_of(rec), "things": Things.of(rec), "light": Walls.place(rec), "fog": Walls.fog_on(rec),
		"wall_tex": Walls.wall_tex(rec), "door_tex": Walls.door_tex(rec)}  # the map's own look; a room's or a wall's is on it
	var h := hash([_map_key, now])
	if h != _walls:
		_walls = h
		_put({"k": "walls"}.merged(now))

# A player's copy: what their own token sees of the walls from where it stands now (core/seen_walls.gd).
func _look_round(rec: Dictionary) -> void:
	var net = _net()
	if _map_key == "" or str(rec.get("map", "")) != _map_key:
		return
	var me := {}
	for tk in net.table_tokens():
		if tk is Dictionary and tk.has("c") and (tk.get("me", false) or str(tk.get("owner", "")) == net.my_id()):
			me = tk
			break
	if me.is_empty():
		return
	if not _seen.has(_map_key):
		_seen[_map_key] = SeenWalls.new()
	var now := Time.get_ticks_msec() / 1000.0
	if Walls.place(rec) == "dark" and now - _dv_at > 30.0:
		_dv_at = now
		_dv = load("res://ui/fx/map_shade.gd").darkvision(net.ch)
	_seen[_map_key].look(rec, me, _dv, load("res://core/look.gd").mine(rec, me))

# …written when there's more of it: at most every seen_every seconds while they walk (all of it each time, so a
# replay needs only the last), and before a fight, another map or the end (now).
func _put_seen(at_once := false) -> void:
	var sw = _seen.get(_map_key)
	if sw == null or _full or not sw.changed or (sw.busy() and not at_once):
		return
	var now := Time.get_ticks_msec() / 1000.0
	if not at_once and now - _seen_at < seen_every * maxf(1.0, _seen_n / 200.0):
		return  # (a map of 600 walls is 36 KB a line: a minute apart)
	_seen_at = now
	var x: Dictionary = sw.out()
	_seen_n = x.walls.size()
	_put({"k": "walls"}.merged(x))

# The game clock, when the minute it shows changes, once the DM has used it.
func _check_clock() -> void:
	var c: Dictionary = _net().the_clock()
	if c.is_empty() or (c.get("on", false) != true and not _full):
		return
	var w: String = Clock.words(c)
	if w != _clock:
		_clock = w
		_put({"k": "clock", "s": Clock.secs(c), "w": w})

static func _only_moved(a: Dictionary, b: Dictionary) -> bool:
	var a2 := a.duplicate()
	var b2 := b.duplicate()
	for k in ["c", "r"]:
		a2.erase(k)
		b2.erase(k)
	return JSON.stringify(a2) == JSON.stringify(b2)

func _check_fight() -> void:
	if path == "" or _held():
		return
	var f: Dictionary = _net().fight
	if not _full:  # (the list has the monsters' initiative dice, and those still hidden)
		f = {"id": f.get("id", ""), "round": f.get("round", 0)} if not f.is_empty() else {}
	var key := JSON.stringify(f)
	if key != _fight:
		if not _full and str(f.get("id", "")) != "" and not _fight.contains(str(f.id)):
			_put_seen(true)  # a fight begins: where, as far as they know it
		_fight = key
		_put({"k": "fight", "f": f})

func _check_log() -> void:
	if path == "" or _held():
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
			var x: Dictionary = e if _full else for_player(e)
			if x.is_empty():
				continue
			if not _full:
				_show_named(e)
			var line := {"k": "log", "e": x}
			if str(e.get("k", "")) != "fx":
				line["w"] = CombatLog.words(e, PLAIN, _full, Hurt.on(_net())).slice(0, 2)
				# How hurt they are after it, and how hard it was, for the comic's poses: a creature's
				# in a player's copy only while the table tells its players.
				if _full or Hurt.on(_net()) or not CombatLog._creature(e):
					for x2 in [["hurt", Hurt.of_line(e)], ["hard", Hurt.hard_of(e)]]:
						if x2[1] != "":
							line[x2[0]] = x2[1]
				var nats := nat_of(_net(), e)
				if nats.size():
					line["nat"] = nats
			_put(line)

const PLAIN := {"danger": Color.WHITE, "success": Color.WHITE, "accent": Color.WHITE, "text": Color.WHITE, "text2": Color.WHITE}
# What a player's copy keeps of a line, besides its words and its open dice: who, what and where it's
# drawn. Named one by one, so that a new field of the DM's never gets in by itself.
const LINE := ["id", "k", "at", "from", "to", "who", "dev", "by_dev", "to_dev", "from_id", "to_id", "tid", "name", "what", "attack", "spell", "type", "dt",
	"fx", "taken", "crit", "nat1", "miss", "saved", "down", "dead", "undone", "in", "shape", "feet", "c", "r", "fc", "fr", "mx", "my", "ax", "ay", "dx", "dy", "w", "bx", "by", "bn",
	"art", "glow", "auras", "total", "d", "got", "temp", "up", "dies"]
const MARK := ["id", "k", "at", "by", "dev", "of", "about", "people", "way", "text", "late", "undone"]  # a heart's (ui/moments.gd)

# A player's natural 20 or 1 on a line, its heart in the History by itself (core/naturals.gd).
static func nat_of(net, e: Dictionary) -> Array:
	return Naturals.of(net, e).map(func(x): return {"by": x.by, "n": x.n})

# A line as a player's copy has it, {} for one the player's History doesn't show (ui/combat_log.gd).
static func for_player(e: Dictionary) -> Dictionary:
	if e.get("dm_only", false) == true or (str(e.get("k", "")) == "hit" and e.get("area", false) and not e.has("taken")):
		return {}
	var x := {}
	for k in (MARK if str(e.get("k", "")) == "mark" else LINE):
		if e.has(k):
			x[k] = e[k]
	if str(e.get("k", "")) == "fx":  # an effect's: hit or miss (a hit's "how" says the AC), the shape before
		for k in ["how", "was"]:
			if e.has(k):
				x[k] = e[k]
	var rolls := CombatLog.roll_lines(e, false)
	if rolls.size():
		x["rolls"] = rolls.map(func(l): return {"t": l})
	return x

# ---------- the saved nights (ui/nights.gd) ----------

const NIGHT_SHORT := 120.0  # a night shorter than this with no heart in it isn't listed (a try, a table opened by mistake)

# The saved nights, newest first, at most `most`: [about(file)]. skipped, when given, gets how many
# short ones were left out.
static func nights(most := 12, now := "", skipped := []) -> Array:
	var files := []
	for at in [dir()] + ([own_dir()] if OS.has_feature("mobile") else []):
		if DirAccess.dir_exists_absolute(at):
			for f in DirAccess.get_files_at(at):
				if f.ends_with(".jsonl"):
					files.append(str(at).path_join(f))
	files.sort_custom(func(a, b): return a.get_file() > b.get_file())  # each name starts with its date and time
	var out := []
	for f in files.slice(0, most * 4):
		if out.size() >= most:
			break
		var n := about(f)
		if n.is_empty() or (f != now and float(n.secs) < NIGHT_SHORT and int(n.hearts) == 0):
			skipped.append(f)
			continue
		out.append(n)
	return out

# What a night is, without reading all of it: {file, table, at, eyes, secs, hearts, bytes (its pictures
# too)}, or {} (not one of ours).
static func about(file: String) -> Dictionary:
	var f := FileAccess.open(file, FileAccess.READ)
	if f == null:
		return {}
	var first = JSON.parse_string(f.get_line())
	if not (first is Dictionary) or str(first.get("k", "")) != "start":
		return {}
	var marks := {}
	var last := ["", ""]
	while not f.eof_reached():
		var line := f.get_line()
		if line == "":
			continue
		last = [last[1], line]
		if line.contains("\"k\":\"mark\""):
			var e = JSON.parse_string(line)
			if e is Dictionary and e.get("e") is Dictionary and str(e.e.get("k", "")) == "mark":
				marks[str(e.e.get("id", ""))] = not bool(e.e.get("undone", false))
	var secs := 0.0
	for line in last:  # the last may be cut short by a crash: then the one before it
		var e = JSON.new()
		if line != "" and e.parse(line) == OK and e.data is Dictionary:
			secs = maxf(secs, float(e.data.get("t", 0.0)))
	return {"file": file, "table": str(first.get("table", "")), "at": str(first.get("at", "")), "eyes": str(first.get("eyes", "dm")), "secs": secs,
		"hearts": marks.values().count(true), "bytes": parts(file).reduce(func(n, x): return n + FileAccess.get_size(x), 0)}

# A night's files: its maps and creature pictures first, the night itself last (so once it's there, all is).
static func parts(file: String) -> Array:
	var at := file.get_base_dir()
	var base := file.get_file().trim_suffix(".jsonl")
	var out := []
	for f in DirAccess.get_files_at(at):
		if f.begins_with(base + ".map-") or f.begins_with(base + ".art-"):
			out.append(at.path_join(f))
	out.sort()
	return out + [file]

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
# fight, log: [entries], players: [names], faces: {device: base64 JPEG}, walls: {walls, rooms, lights, …},
# clock: "Day 2 · 9:40 am", worn: {device: [names]}, npcs: {id: {name, who, art, mood}}, heroes: {device: {who, kin, cls}},
# light: "day", "dim" or "dark", ended}.
static func state_at(events: Array, t := INF) -> Dictionary:
	var s := {"map": {}, "tokens": {}, "order": [], "fight": {}, "log": [], "players": [], "faces": {}, "walls": {}, "clock": "", "worn": {}, "npcs": {}, "heroes": {}, "light": "", "ended": false}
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
			s.walls = {}
		"walls": s.walls = e
		"clock": s.clock = str(e.get("w", ""))
		"gear": s.worn[str(e.get("id", ""))] = e.get("worn", [])
		"npc": s.npcs[str(e.get("id", ""))] = e
		"hero": s.heroes[str(e.get("id", ""))] = e
		"light": s.light = str(e.get("w", ""))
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
