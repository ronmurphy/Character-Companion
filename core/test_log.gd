# The play test written down (the user, 2026-12-23: "it takes a map 2d screenshot, then writes a very detailed
# log of everything in the combat, everything that happens … you can read and track their movements from the
# initial screenshot, and the log text file"). A folder for each Fight! and each Explore, on the DM's own
# device only (user://playtests): start.jpg and end.jpg (ui/test_shot.gd: the map from above with its squares
# numbered, whatever the DM's looking at) and log.txt: who stood where, the turn order, every step, roll,
# hit point, condition and door, and why each of them did what she did (core/play_test.gd _why).
# It watches the table and changes nothing on it. A square is (column, row), counted from 0 at the top left.
extends Node

const CombatLog := preload("res://ui/combat_log.gd")
const Fight := preload("res://core/fight.gd")
const Walls := preload("res://core/walls.gd")
const Monsters := preload("res://core/monsters.gd")
const Style := preload("res://core/party_style.gd")
const MP := preload("res://core/map_photo.gd")

const KEEP := 10  # tests on the device: the oldest go
static var dir := "user://playtests"

var pt  # core/play_test.gd
var folder := ""  # the one being written, "" between tests
var last := ""  # the last one finished: the report's window opens it
var _f: FileAccess
var _t0 := 0
var _fight := ""  # the fight it's in
var _round := 0
var _turn := ""
var _was := {}  # token id → {name, at, hp, conds}
var _doors := {}  # a door's place in the walls → [open, locked]
var _said := {}  # history line → the words written for it
var _doing := ""
var _walk := {}  # {id, name, path: [squares]}: steps not written yet, one line for the whole walk
var _tick := 0.0

func _init(play = null) -> void:
	pt = play
	name = "TestLog"

func on() -> bool:
	return folder != ""

# ---------- begin and end ----------

# what: "Fight!" or "Explore: …".
func begin(what: String) -> void:
	if on() or pt == null or pt.net == null:
		return
	var rec: Dictionary = pt.net.host_rec()
	var nm := str(rec.get("name", "")) if str(rec.get("name", "")) != "" else "map"
	var at := dir.path_join((Time.get_datetime_string_from_system(false, true).replace(":", ".") + " " + nm).validate_filename())
	while DirAccess.dir_exists_absolute(at):
		at += "+"
	if DirAccess.make_dir_recursive_absolute(at) != OK:
		return
	_f = FileAccess.open(at.path_join("log.txt"), FileAccess.WRITE)
	if _f == null:
		return
	folder = at
	_tidy()
	_t0 = Time.get_ticks_msec()
	_fight = ""
	_round = 0
	_turn = ""
	_was = {}
	_said = {}
	_doing = ""
	_walk = {}
	for e in pt.net.combat_log:
		_said[str(e.get("id", ""))] = _words(e)  # the lines from before it aren't its own
	var g: Dictionary = rec.get("grid", {}) if rec.get("grid") is Dictionary else {}
	_put("PLAY TEST · %s" % what)
	_put("%s, app build %s" % [Time.get_datetime_string_from_system(false, true), _build()])
	_put("Map: %s, %d by %d squares of %d ft. A square is (column, row), counted from 0 at the top left: the numbers along the edges of start.jpg." % [nm, int(g.get("across", 0)), int(g.get("down", 0)), int(MP.feet(rec))])
	_put("Party: level %d, %s rules, %s leads (%s: %s)" % [pt.level, pt.year, str(pt.girl(pt.leader).name), str(pt.style().word), str(pt.style().does)])
	_put("On Auto: %s%s. Speed %s×." % [", ".join(pt.GIRLS.filter(func(x): return pt.auto.get(x.key, false)).map(func(x): return str(x.name))), ", the monsters" if pt.foes_auto else "", str(pt.speed)])
	_put("")
	_put("WHO'S WHERE")
	for tk in _tokens():
		var x := _look(tk)
		_was[str(tk.id)] = x
		var st: Dictionary = Monsters.of(tk) if pt.mv._is_monster(tk) else {}
		var who: String = pt.seat_of(str(tk.get("owner", "")))
		var more := ""
		if who != "":
			more = ", %s, AC %d" % [str(pt.girl(who)["class"]), int(pt.sheet(who).armorClass.total)]
		elif not st.is_empty():
			more = ", AC %d" % int(st.get("ac", 10))
		_put("  %s at %s, %s%s%s" % [x.name, sq(x.at), _hp(x), more, "" if x.conds.is_empty() else ", " + ", ".join(x.conds)])
	_doors = _doors_now()
	if _doors.size():
		_put("DOORS")
		var walls := Walls.of(rec)
		for k in _doors:
			_put("  %s, %s" % [_door(walls[k]), _door_is(_doors[k])])
	_shot("start.jpg")

func finish(how: String) -> void:
	if not on():
		return
	_step_out()
	_put("")
	_put("THE END · %s" % how)
	for id in _was:
		_put("  %s at %s, %s" % [_was[id].name, sq(_was[id].at), _hp(_was[id])])
	_shot("end.jpg")
	_f.close()
	_f = null
	last = folder
	folder = ""

func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and _f != null:
		_f.close()

# The newest few stay. Only folders this wrote: one with a log.txt in it, and only its own three files go.
func _tidy() -> void:
	var all := Array(DirAccess.get_directories_at(dir)).filter(func(d): return FileAccess.file_exists(dir.path_join(d).path_join("log.txt")))
	all.sort()  # they begin with the date
	for d in all.slice(0, maxi(0, all.size() - KEEP)):
		for x in ["log.txt", "start.jpg", "end.jpg"]:
			DirAccess.remove_absolute(dir.path_join(d).path_join(x))
		DirAccess.remove_absolute(dir.path_join(d))

static func _build() -> String:
	var b = JSON.parse_string(FileAccess.get_file_as_string("res://build_stamp.json")) if FileAccess.file_exists("res://build_stamp.json") else null
	return str((b as Dictionary).values()[0]) if b is Dictionary and b.size() else "?"

# ---------- watching ----------

func _process(delta: float) -> void:
	if pt == null or pt.net == null or pt.net.role != "host":
		return
	var f: Dictionary = pt.net.fight if pt.net.in_fight() else {}
	if not on():
		if f.is_empty() or str(f.get("id", "")) == _fight:
			return
		begin("Fight!")
		if not on():
			return
	_moved()
	_tick -= delta
	var slow := _tick <= 0.0
	if slow:
		_tick = 0.2
		_doors_look()
	if str(f.get("id", "")) != _fight:
		_fight = str(f.get("id", ""))
		_round = 0
		if _fight != "":
			_put("")
			_put("A FIGHT BEGINS")
	if not f.is_empty():
		_turns(f)
	_history()
	_hurt(slow)
	if pt.doing != _doing:
		_doing = pt.doing
		if _doing != "" and not _doing.ends_with("'s turn"):
			line(_doing)

func _tokens() -> Array:
	return pt.net.table_tokens().filter(func(tk): return tk is Dictionary and not tk.has("of") and str(tk.get("id", "")) != "" and pt.mv != null and is_instance_valid(pt.mv))

func _look(tk: Dictionary) -> Dictionary:
	var who: String = pt.seat_of(str(tk.get("owner", "")))
	var out := {"name": str(tk.get("name", "?")), "at": Vector2i(int(tk.get("c", 0)), int(tk.get("r", 0))), "hp": -1, "max": -1, "conds": _conds(str(tk.id))}
	if who != "":
		var h: Dictionary = pt.hp(who)
		out.merge({"hp": int(h.now), "max": int(h.max)}, true)
	elif pt.mv._is_monster(tk):
		var most := int(tk.get("hp_max", Monsters.of(tk).get("hp", 1)))
		out.merge({"hp": int(tk.get("hp", most)), "max": most}, true)
	return out

func _conds(id: String) -> Array:
	var e: Dictionary = Fight.entry(pt.net.fight, id) if pt.net.in_fight() else {}
	return (e.get("conds", []) as Array).map(func(c): return str(c.get("n", ""))) if e.get("conds") is Array else []

# Every step, kept until something else happens: one line for a whole walk.
func _moved() -> void:
	for tk in _tokens():
		var id := str(tk.id)
		var at := Vector2i(int(tk.get("c", 0)), int(tk.get("r", 0)))
		if not _was.has(id):
			_was[id] = _look(tk)
			line("%s is on the map, at %s, %s" % [_was[id].name, sq(at), _hp(_was[id])])
		elif _was[id].at != at:
			if str(_walk.get("id", "")) != id:
				_step_out()
				_walk = {"id": id, "name": _was[id].name, "path": [_was[id].at]}
			_walk.path.append(at)
			_was[id].at = at

func _step_out() -> void:
	if _walk.is_empty():
		return
	var w := _walk
	_walk = {}
	var n := 0
	for i in range(1, w.path.size()):
		var d: Vector2i = (w.path[i] - w.path[i - 1]).abs()
		n += maxi(d.x, d.y)
	line("%s moves %d ft: %s" % [w.name, n * int(pt._feet()), " > ".join(w.path.map(func(p): return sq(p)))])

func _turns(f: Dictionary) -> void:
	var r := int(f.get("round", 0))
	if r <= 0:
		return
	if r != _round:
		_step_out()
		if _round == 0:
			_put("Turn order: " + ", ".join(f.get("list", []).map(func(e): return "%s %s" % [str(e.get("name", "?")), str(e.get("init", "?"))])))
		_round = r
		_put("")
		_put("ROUND %d" % r)
	var key: String = pt._key()
	if key != _turn:
		_step_out()
		_turn = key
		var id := str(f.get("cur", ""))
		var x: Dictionary = _was.get(id, {})
		if not x.is_empty():
			_put("%s · %s's turn, at %s, %s%s" % [_time(), x.name, sq(x.at), _hp(x), "" if x.conds.is_empty() else ", " + ", ".join(x.conds)])

func _hurt(all: bool) -> void:
	for tk in _tokens():
		var id := str(tk.id)
		var now := _look(tk)
		var was: Dictionary = _was[id]
		if now.hp != was.hp:
			var by: int = now.hp - was.hp
			line("  %s: %d → %d of %d HP (%s%d)%s" % [now.name, was.hp, now.hp, now.max, "+" if by > 0 else "−", absi(by), " · DOWN" if now.hp <= 0 else ""])
		if all and now.conds != was.conds:
			for c in now.conds:
				if not c in was.conds:
					line("  %s is %s" % [now.name, c])
			for c in was.conds:
				if not c in now.conds:
					line("  %s is no longer %s" % [now.name, c])
		else:
			now.conds = was.conds
		_was[id] = now

# The history's own lines with their dice, again when one changes (a save rolled, a hit undone).
func _history() -> void:
	var h: Array = pt.net.combat_log
	for i in range(maxi(0, h.size() - 14), h.size()):
		var id := str(h[i].get("id", ""))
		var said := _words(h[i])
		if said != "" and str(_said.get(id, "")) != said:
			_said[id] = said
			line("  " + said)

# "" for what this log says its own way: whose turn it is, an effect on the map.
func _words(e: Dictionary) -> String:
	var rolls := CombatLog.roll_lines(e, true)
	var w: Array = CombatLog.words(e, pt.mv.t, true)
	if str(e.get("k", "")) == "fx" or w.is_empty() or (str(w[1]) == "the fight" and rolls.is_empty()):
		return ""
	var out := ": ".join(w.slice(0, 2).map(func(x): return str(x).strip_edges().trim_suffix(".")).filter(func(x): return not x in ["", "the fight"]))
	return out + (" [%s]" % " | ".join(rolls) if rolls.size() else "")

func _doors_now() -> Dictionary:
	var out := {}
	var walls: Array = Walls.of(pt.net.host_rec())
	for k in walls.size():
		if walls[k] is Dictionary and str(walls[k].get("k", "")) == "door":
			out[k] = [walls[k].get("open", false) == true, Walls.locked(walls[k])]
	return out

func _doors_look() -> void:
	var now := _doors_now()
	if now == _doors:
		return
	var walls := Walls.of(pt.net.host_rec())
	for k in now:
		if _doors.get(k) != now[k]:
			line("  %s: now %s" % [_door(walls[k]), _door_is(now[k])])
	_doors = now

# ---------- a line ----------

func why(who: String, words: String) -> void:
	if on():
		line("  (%s: %s)" % [who, words])

func line(words: String) -> void:
	if not on():
		return
	_step_out()
	_put("%s   %s" % [_time(), words])

func _put(words: String) -> void:
	if _f != null:
		_f.store_line(words)
		_f.flush()  # it's all there if the app closes

func _time() -> String:
	var s := (Time.get_ticks_msec() - _t0) / 1000.0
	return "%d:%04.1f" % [int(s) / 60, fmod(s, 60.0)]

static func sq(at: Vector2i) -> String:
	return "(%d,%d)" % [at.x, at.y]

static func _hp(x: Dictionary) -> String:
	return "%d/%d HP" % [x.hp, x.max] if int(x.max) >= 0 else "a player's own"

static func _door(w: Dictionary) -> String:
	var a := Walls.a_of(w)
	var b := Walls.b_of(w)
	return "Door from corner (%s,%s) to (%s,%s)" % [String.num(a.x, 1).trim_suffix(".0"), String.num(a.y, 1).trim_suffix(".0"), String.num(b.x, 1).trim_suffix(".0"), String.num(b.y, 1).trim_suffix(".0")]

static func _door_is(x: Array) -> String:
	return "open" if x[0] else ("locked" if x[1] else "shut")

func _shot(file: String) -> void:
	if DisplayServer.get_name() != "headless":
		load("res://ui/test_shot.gd").take(get_tree(), pt.net.host_rec(), _was.duplicate(true), folder.path_join(file))
