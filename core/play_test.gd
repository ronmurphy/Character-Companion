# The Golden Girls: a test party for the DM (the user's pick A, 2026-12-22: mockups/shots/app/
# girls-cards-options.jpg; the idea, 2026-12-15: "small cards at the bottom of the DM screen … a Auto option
# using the enemy pathfinding and the classes standard attack"). Four characters from the app's own maker
# (core/maker.gd) sit at the DM's table as players do, each on a table_net of her own on this device
# (core/table_net.gd seat_tester), so hits, saves, conditions, death saves and Undo are what the players'
# phones run. This node plays them: on Auto by core/brain.gd, or the DM taps their attacks (ui/girls_bar.gd).
# The monsters can be on Auto too. No XP, no loot, and nothing is kept when the test ends.
extends Node

signal changed  # the cards: something she has, or what's going on now
signal reported(r: Dictionary)  # a fight of the test is over (report, below)
signal explored(r: Dictionary)  # they've been through the map (core/adventure.gd report)

const U := preload("res://core/util.gd")
const Play := preload("res://core/play.gd")
const Rules := preload("res://core/engine.gd")
const Fight := preload("res://core/fight.gd")
const Footing := preload("res://core/footing.gd")
const Brain := preload("res://core/brain.gd")
const Ally := preload("res://core/ally.gd")
const Walls := preload("res://core/walls.gd")
const Area := preload("res://core/area.gd")
const Monsters := preload("res://core/monsters.gd")
const MP := preload("res://core/map_photo.gd")
const Style := preload("res://core/party_style.gd")
const Checks := preload("res://core/checks.gd")
const Scout := preload("res://core/scout.gd")

const GIRLS := [
	{"key": "dorothy", "name": "Dorothy", "class": "Fighter", "color": "#4f8fe6", "does": "Goes in first, and stays on her foe"},
	{"key": "rose", "name": "Rose", "class": "Cleric", "color": "#e0b040", "does": "Heals anyone at %d%% or less, else Sacred Flame"},
	{"key": "blanche", "name": "Blanche", "class": "Rogue", "color": "#e070a8", "does": "Keeps her distance and shoots, Sneak Attack when she can"},
	{"key": "sophia", "name": "Sophia", "class": "Wizard", "color": "#9a78e8", "does": "Fire Bolt, and Fireball on %s or more"},
]
const LEVELS := [1, 3, 5, 8, 11]
const BEAT := 0.9  # seconds between two things she does, so it can be followed
const STEP := 0.14  # a square (ui/map_view.gd walk_into_reach's)
const OPP_SECS := 90.0

var net = null
var mv = null  # the DM's map
var seats := {}  # key → her table_net
var auto := {}  # key → on Auto
var foes_auto := true
var leader := Style.FIRST  # whose way the party plays (core/party_style.gd)
var paused := false
var speed := 1.0
var level := 5
var year := "2014"
var doing := ""  # what's going on, in words
var doing_q := ""  # the opportunity attack the DM is asked about, for a monster on Me
var note := ""  # said between fights (a rest)
var last := {}  # key → what she did last ("19 to hit, 9 piercing")
var asks := {}  # key → the opportunity attack she's asked about (on Me)
var reports := []  # each fight's
var adv = null  # them finding their own way (core/adventure.gd), once Explore was tapped
var runs := []  # each time through the map: its report
var _start_at := {}  # map → key → the square she stood on when the first fight or Explore began (Reset map)
var _brought := false  # the first drag brought the other three along (come_along)
var lock_dc := 0  # the DC of the last lock tried

var _busy := false
var _done := ""  # the turn already played ("fight:round:whose")
var _sneaked := ""  # the turn Sneak Attack went on
var _fight := {}  # the fight under way: {id, round, downs, foes}
var _s := {}  # key → [her sheet as saved text's hash, computed]
var _tick := 0.0
var _sent := 0  # attacks sent to the DM's device, and how many it has settled (_settled)
var _came := 0
var _hp_was := {}

# What she does on Auto, in words, under this leader.
static func does(g: Dictionary, lead: String) -> String:
	var st := Style.of(lead)
	match str(g.key):
		"rose": return str(g.does) % roundi(float(st.heal) * 100)
		"sophia": return str(g.does) % ("two" if int(st.ball) == 2 else "three")
	return str(g.does)

# The test under way, or null.
static func of(tree: SceneTree):
	return load("res://core/table_net.gd").play_test(tree)

# Starts it on this map: {} or {why} it can't. o: {level, auto: {key: bool}, foes_auto, show}. A map only the
# DM sees, with players at the table: they'd see it, so it's asked first: {why, show: true}, then o.show.
static func start(map, o := {}) -> Dictionary:
	var TableNet = load("res://core/table_net.gd")
	var n = TableNet.get_net(map.get_tree())
	if of(map.get_tree()) != null:
		return {"why": "A play test is on already."}
	if n.role == "guest":
		return {"why": "This is someone else's table: they start the play test on their own device."}
	if n.in_fight():
		return {"why": "A fight is on: end it first, then put them on the map."}
	if map.current().is_empty():
		return {"why": "Open a map first."}
	var table_had: String = n.shared_file if n.role == "host" else ""
	if n.role == "host" and table_had != MP.map_file(map.current()) and not o.get("show", false):
		var here: Array = n.players().filter(func(p): return not p.get("dm", false) and not p.get("away", false)).map(func(p): return str(p.name))
		if here.size():
			return {"show": true, "why": "Your players aren't on this map now. The test puts it on their devices too (%s), with the four on it, and takes them back to theirs when it ends." % ", ".join(here)}
	if n.role == "":
		var err: String = n.host(map.ch, map.on_save)
		if err != "":
			return {"why": err}
		o = o.duplicate()
		o["hosted"] = true
	o = o.duplicate()
	o["table_had"] = table_had
	n.share(map.current())
	keep(map.current())
	var p = load("res://core/play_test.gd").new()
	p.name = "PlayTest"
	n.add_child(p)
	p._begin(map, n, o)
	return {}

var bar = null  # the cards on the DM's map (ui/girls_bar.gd)
var jot = null  # everything that happens, written down with a picture of the start (core/test_log.gd)
var hosted := false  # the table was opened for the test: closed with it
var _table_had := ""  # the map the table showed before the test, "" for none: shown again at its end
var _put_on := ""  # the map the test was started on

func _begin(map, n, o: Dictionary) -> void:
	net = n
	mv = map
	hosted = o.get("hosted", false)
	_table_had = str(o.get("table_had", ""))
	_put_on = net.shared_file
	level = int(o.get("level", 5))
	foes_auto = o.get("foes_auto", true)
	speed = float(o.get("speed", 1.0))
	leader = str(o.get("leader", Style.FIRST))
	year = str(net.house_rule("rules"))
	if not year in ["2014", "2024"]:
		year = map_year(net.host_rec())
	for g in GIRLS:
		var ch := make(g, level, year)
		var dev := "test:" + str(g.key)
		auto[g.key] = (o.get("auto", {}) as Dictionary).get(g.key, true)
		_put(g, dev)
		var seat = load("res://core/table_net.gd").new()
		seat.name = "Seat_" + str(g.key)
		seat.as_dev = dev
		seat.ch = ch
		load("res://core/portraits.gd").lend(str(ch.get("id", "")), face(str(g.key)))  # her hello takes it to the table, as a player's
		net.seat_tester(seat)
		seats[g.key] = seat
		seat.opp_asked.connect(_opp_asked.bind(str(g.key)))
		seat.combat_changed.connect(_heard)  # her own device hears a frame or two after the table
	_front_first()
	jot = load("res://core/test_log.gd").new(self)
	add_child(jot)
	explored.connect(func(r): jot.finish("explored: %s" % str(r.get("how", ""))))  # first: the report's window opens it
	net.combat_changed.connect(_heard)
	net.fight_changed.connect(_joined)
	bar = load("res://ui/girls_bar.gd").put(mv, self)
	net.attack_came.connect(func(_r): _came += 1)
	mv._changed()
	mv._canvas.queue_redraw()
	doing = ""

# Her picture (art/party/<key>.png, cut from the user's sheet, 2026-12-22), or null: her initials then.
static func face(key: String) -> Texture2D:
	var p := "res://art/party/%s.png" % key
	return load(p) if ResourceLoader.exists(p) else null

# The rules they play by when the table hasn't said: those most of this map's monsters are from.
static func map_year(rec: Dictionary) -> String:
	var n := {"2014": 0, "2024": 0}
	for tk in rec.get("tokens", []) if rec.get("tokens") is Array else []:
		if tk is Dictionary and n.has(str(tk.get("ed", ""))):
			n[str(tk.ed)] += 1
	if n["2014"] == n["2024"]:
		return Monsters.table_year()
	return "2014" if n["2014"] > n["2024"] else "2024"

# One of them: made by the character maker by the table's rules, with Mage Armor up when she has it.
static func make(g: Dictionary, lv: int, yr: String) -> Dictionary:
	var ch: Dictionary = load("res://core/maker.gd").make({"class": str(g["class"]), "level": lv, "year": yr, "name": str(g.name)})
	ch["tester"] = true
	var i := Ally.spell(ch, "Mage Armor")
	if i >= 0 and Play.cast(ch, i) >= 0:
		load("res://core/item_play.gd").add_spell(ch, {"name": "Mage Armor", "level": 1, "by": "", "pick": "", "choose": "", "mod": 0, "conc": "", "from": "",
			"at": int(Time.get_unix_time_from_system()), "fight": "", "round": 0, "rounds": 0, "hours": 8.0})
	return ch

# Her token, beside the party's others (or the middle of what the DM sees).
func _put(g: Dictionary, dev: String) -> void:
	var rec: Dictionary = net.host_rec()
	if not (rec.get("tokens") is Array):
		rec["tokens"] = []
	var at := _room(rec)
	rec.tokens.append({"name": str(g.name), "color": str(g.color), "c": at.x, "r": at.y, "owner": dev, "frame": "", "id": load("res://core/table_net.gd").new_id()})

# The four squares, the fighter's nearest the monsters and the wizard's farthest: she's no wall.
func _front_first() -> void:
	var foes: Array = net.table_tokens().filter(func(tk): return tk is Dictionary and mv._is_monster(tk)).map(func(tk): return _rect(tk))
	if foes.is_empty():
		return
	var at := GIRLS.map(func(g): return Vector2i(int(token(g.key).c), int(token(g.key).r)))
	var far := func(p: Vector2i) -> int: return foes.map(func(f): return Brain.gap(Rect2i(p, Vector2i.ONE), f) * 100 + int(Vector2(p).distance_to(Vector2(f.position)) * 10)).min()
	at.sort_custom(func(a, b): return far.call(a) < far.call(b))
	for i in GIRLS.size():
		var tk := token(str(GIRLS[i].key))
		tk.c = at[i].x
		tk.r = at[i].y

# A free square: beside the ones already put down, else nearest the middle of the DM's view, never across a
# wall from the first.
func _room(rec: Dictionary) -> Vector2i:
	var g: Dictionary = rec.get("grid", {}) if rec.get("grid") is Dictionary else {}
	var cols := maxi(1, int(g.get("across", 20)))
	var rows := maxi(1, int(g.get("down", 20)))
	var mine: Array = rec.tokens.filter(func(tk): return tk is Dictionary and str(tk.get("owner", "")).begins_with("test:"))
	var from := Vector2i(cols / 2, rows / 2)
	if mine.size():
		from = Vector2i(int(mine[0].c), int(mine[0].r))
	elif mv.has_method("view_square"):
		from = mv.view_square()
	from = Vector2i(clampi(from.x, 0, cols - 1), clampi(from.y, 0, rows - 1))
	var others: Array = rec.tokens.filter(func(tk): return tk is Dictionary and tk.has("c")).map(func(tk): return _rect(tk))
	var w := {"walls": Walls.of(rec), "nogo": Walls.nogo_of(rec), "cols": cols, "rows": rows, "foes": [], "others": others}
	var sq := Brain.squares(Rect2i(from, Vector2i.ONE), 30, w)
	for p in sq:
		if not others.any(func(o): return (o as Rect2i).has_point(p)) and not Walls.nogo_hits(w.nogo, p, 1):
			return p
	return load("res://core/table_net.gd")._free_square(rec)

# The test is over: their places, tokens and characters go, and the table with them when it was opened for it.
# closing: the table is ending anyway (core/table_net.gd stop).
func stop(closing := false) -> void:
	var n = net
	if n.in_fight() and _only_girls():
		n.fight_op({"op": "end"})
	set_process(false)
	jot.finish("the test was ended")
	if adv != null:
		adv.on = false
	name = "PlayTestOver"
	queue_free()
	for k in seats:
		load("res://core/portraits.gd").lend(str(seats[k].ch.get("id", "")), null)
	n.unseat_testers()
	if n.role == "host" and not n.host_rec().is_empty():
		n.walls_changed(n.host_rec())  # the doors and what's been explored, as they were, to the players too
	if closing:
		pass
	elif hosted and n.role == "host" and n.players().filter(func(p): return not p.get("dm", false)).is_empty():
		n.stop()
	elif n.role == "host" and _table_had != "" and _table_had != _put_on and n.shared_file == _put_on and not n.in_fight():
		for rec in n.ch.get("maps", []):  # the players' own map again
			if rec is Dictionary and MP.map_file(rec) == _table_had:
				n.share(rec)
				break
	if is_instance_valid(bar):
		bar.queue_free()
	load("res://core/table_net.gd").acting = null
	if mv != null and is_instance_valid(mv):
		mv._canvas.queue_redraw()
		mv._rebuild_bar()

# ---------- they find their own way ----------

func exploring() -> bool:
	return adv != null and adv.on

# Explore: what: {} to clear the map, or {id, name}, the monster to kill. What they know of the map stays
# from one time to the next, until Reset map.
func explore(what := {}) -> void:
	if net.in_fight() or exploring() or not _map_ok():
		return
	_from_here()
	var was = adv
	adv = load("res://core/adventure.gd").new(self)
	if was != null and was.scout.cols == adv.scout.cols and was.scout.rows == adv.scout.rows and MP.map_file(mv.current()) == _known_of:
		adv.scout = was.scout
	_known_of = MP.map_file(mv.current())
	keep(net.host_rec())  # after a Reset map: its doors as they are now
	note = ""
	jot.finish("they went exploring")
	jot.begin("Explore: %s" % ("find and beat %s" % str(what.get("name", "?")) if what.has("id") else "clear the map"))
	adv.start(what)

var _known_of := ""  # the map what they know is about

func stop_exploring() -> void:
	paused = false
	if exploring():
		adv.finish("stopped")

# Where they set out from on this map: kept until Reset map.
func _from_here() -> void:
	var f: String = net.shared_file
	if not _start_at.has(f):
		_start_at[f] = {}
		for k in seats:
			var tk := token(k)
			if tk.size():
				_start_at[f][k] = Vector2i(int(tk.c), int(tk.r))

# Whether anything's happened on this map since the start, for Reset map.
func changed_map() -> bool:
	return _start_at.has(net.shared_file)

# The map as it was at the start of the test, to have another go (the user, 2026-12-22: "we need a Reset Map
# type button somewhere after the fight with the girls, monsters to max hp, original positions, etc"): every
# monster up, with all its hit points, where it stood before it fought; the doors and what's been explored as
# they were; the four rested, back where they set out from, knowing nothing of the map. Another map open now:
# that one. What the DM changes after it (a monster moved, a door locked) stays, unless it's fought again.
func reset_map() -> void:
	if not _map_ok():
		return
	paused = false
	if adv != null:
		adv.on = false
	_fight = {}  # no report of a fight cut short
	if net.in_fight() and _only_girls():
		net.fight_op({"op": "end"})
	adv = null
	_again = {}
	note = ""
	var rec: Dictionary = net.host_rec()
	keep(rec, _all_monsters(rec))
	var was: Dictionary = rec.test_was
	_seen_doors_back(rec, was)
	var hurt := []
	for x in was.tokens:
		var y: Dictionary = x.duplicate(true)
		y["fell"] = true  # back even when it was cleared away
		if y.has("hp") and int(y.hp) < int(y.get("hp_max", y.hp)):
			hurt.append(x)  # it was hurt before the test: so it is again when the test ends
		if y.has("hp") and y.has("hp_max"):
			y["hp"] = int(y.hp_max)
		y.erase("target")
		_token_back(rec, y)
	was["tokens"] = hurt
	was["doors"] = []  # and the DM's from here on (a door locked now stays locked), till the next go at it
	was["doors_next"] = true
	var from: Dictionary = _start_at.get(net.shared_file, {})
	for k in from:
		var tk := token(k)
		if tk.size():
			tk.c = from[k].x
			tk.r = from[k].y
			tk.erase("target")
	_start_at.erase(net.shared_file)
	_brought = true  # they're in their places
	rest(true)
	note = "As it was: every monster back at full health, the doors shut, everyone rested."
	net.walls_changed(rec)
	mv._changed()
	mv._reach_key = []
	mv._canvas.queue_redraw()
	changed.emit()

func _all_monsters(rec: Dictionary) -> Array:
	return rec.get("tokens", []).filter(func(tk): return tk is Dictionary and mv._is_monster(tk) and str(tk.get("id", "")) != "").map(func(tk): return str(tk.id))

# The first time one of them is dragged somewhere far off, the other three come along, round her: they go
# down in the middle of the DM's view, and the party's place is by the entrance. After that each goes alone.
func _come_along(tk: Dictionary, to: Vector2i) -> void:
	if _brought or net.in_fight() or exploring() or Brain.gap(_rect(tk), Rect2i(to, Vector2i.ONE)) < 5:
		return
	_brought = true
	var w := _world(tk, [])
	var sq := Brain.squares(Rect2i(to, Vector2i.ONE), 5, w)
	var free: Array = sq.keys().filter(func(p): return sq[p].stop and p != to and not Walls.nogo_hits(w.nogo, p, 1))
	for g in GIRLS:
		var x := token(str(g.key))
		if x.size() and str(x.get("id", "")) != str(tk.get("id", "")) and free.size():
			var p: Vector2i = free.pop_front()
			x.c = p.x
			x.r = p.y
	mv.map_note("The other three come along. Now drag any of them to where you want her.", Callable(), 4.5)

# Squares' height at the bottom of the map the cards cover (ui/girls_bar.gd): kept clear when the view follows them.
func room_below() -> float:
	return maxf(0.0, mv.size.y - bar.top()) if bar != null and is_instance_valid(bar) else 0.0

# ---------- nothing is kept ----------

# Before a test changes this map: what the players have explored and the doors, and before each fight the
# tokens in it (their hit points and places). It's kept with the map, so a test the app was closed in the
# middle of is put back too (core/table_net.gd sweep_testers). Only the DM's own tokens: a real player's stays
# where they walked it, and one who left doesn't come back (the review, 2026-12-23).
static func keep(rec: Dictionary, ids := []) -> void:
	if rec.is_empty():
		return
	if not (rec.get("test_was") is Dictionary):
		rec["test_was"] = {"seen": rec.seen.duplicate(true) if rec.get("seen") is Dictionary else null, "tokens": [], "doors": [], "doors_next": true}
	if rec.test_was.has("doors_next"):
		rec.test_was.erase("doors_next")
		rec.test_was["doors"] = Walls.of(rec).filter(func(w): return str(w.get("k", "")) == "door").map(func(w): return Checks.door_was(w).merged({"a": w.a, "b": w.b}))
	var had: Array = rec.test_was.tokens.map(func(x): return str(x.get("id", "")))
	for tk in rec.get("tokens", []):
		if tk is Dictionary and str(tk.get("id", "")) in ids and not str(tk.id) in had and _the_dms(tk):
			rec.test_was.tokens.append(tk.duplicate(true))

static func _the_dms(tk: Dictionary) -> bool:
	return str(tk.get("owner", "")) == "" and not tk.get("me", false) and not tk.has("of")

# As it was before the test: true when there was something to put back. Monsters the DM took off the map
# while they were still up stay off; those taken away dead come back.
static func put_back(rec: Dictionary) -> bool:
	if not (rec.get("test_was") is Dictionary):
		return false
	var was: Dictionary = rec.test_was
	rec.erase("test_was")
	_seen_doors_back(rec, was)
	for x in was.get("tokens", []):
		if _the_dms(x):
			_token_back(rec, x)
	return true

static func _seen_doors_back(rec: Dictionary, was: Dictionary) -> void:
	if was.get("seen") is Dictionary:
		rec["seen"] = was.seen.duplicate(true)
	else:
		rec.erase("seen")
	for d in was.get("doors", []):
		for w in rec.get("walls", []):
			if w is Dictionary and str(w.get("k", "")) == "door" and w.get("a") == d.a and w.get("b") == d.b:
				Checks.door_back(w, d)

static func _token_back(rec: Dictionary, x: Dictionary) -> void:
	var y: Dictionary = x.duplicate(true)
	var fell: bool = y.has("fell")
	y.erase("fell")
	for tk in rec.get("tokens", []):
		if tk is Dictionary and str(tk.get("id", "")) == str(y.get("id", "")):
			tk.clear()
			tk.merge(y)
			return
	if fell and rec.get("tokens") is Array:
		rec.tokens.append(y)

# The last fight again: everyone where they stood when it began, the monsters' hit points as they were and
# the party rested.
var _again := {}  # {file, tokens, ids, area, all}

func can_again() -> bool:
	return not _again.is_empty() and not net.in_fight() and _map_ok() and MP.map_file(mv.current()) == str(_again.file)

func again() -> void:
	if not can_again():
		return
	var rec: Dictionary = net.host_rec()
	for x in _again.tokens:
		var k := seat_of(str(x.get("owner", "")))
		if k != "":
			var tk := token(k)
			tk.c = x.c
			tk.r = x.r
			tk.erase("target")
		else:
			var y: Dictionary = x.duplicate(true)
			y["fell"] = true  # back even when it was cleared away
			_token_back(rec, y)
	rest(true)
	mv._changed()
	mv._start_fight([] if _again.all else _again.ids.duplicate(), _again.area.duplicate(true))

# ---------- what the cards read ----------

func seat_of(dev: String) -> String:
	return dev.trim_prefix("test:") if dev.begins_with("test:") and seats.has(dev.trim_prefix("test:")) else ""

static func girl(key: String) -> Dictionary:
	for g in GIRLS:
		if g.key == key:
			return g
	return {}

# Her sheet worked out (core/engine.gd compute), again only when it changed: 0.5 ms a look, not 20.
func sheet(key: String) -> Dictionary:
	var seat = seats[key]
	var h := hash([seat.ch.get("state"), seat.ch.get("resources"), seat.ch.get("spellSlots"), seat.ch.get("items")])
	if not _s.has(key) or _s[key][0] != h:
		_s[key] = [h, Rules.compute(seat.ch)]
	return _s[key][1]

func hp(key: String) -> Dictionary:
	var x: Dictionary = sheet(key).hitPoints
	var ch: Dictionary = seats[key].ch
	# On her feet: no need to work the sheet out again (Play.death_state does; 2 ms, and this is asked all the time).
	var state: String = "" if int(x.current) > 0 and Play.exhaustion(ch) < 6 else Play.death_state(ch)
	return {"now": int(x.current), "max": int(x.max), "temp": int(x.get("temp", 0)), "state": state}

func token(key: String) -> Dictionary:
	for tk in net.table_tokens():
		if tk is Dictionary and str(tk.get("owner", "")) == "test:" + key:
			return tk
	return {}

# Whether the DM's column leaves this turn alone (ui/map_view.gd _monster_turn): one of the party, or a monster
# on Auto.
func plays(dev: String) -> bool:
	return seat_of(dev) != "" or (dev == "" and foes_auto)

# Whose turn it is among them, or "".
func up() -> String:
	if not net.in_fight() or int(net.fight.get("round", 0)) <= 0:
		return ""
	return seat_of(str(Fight.entry(net.fight, str(net.fight.get("cur", ""))).get("dev", "")))

func feet_left(key: String) -> int:
	return feet_raw(key) / seats[key].step_cost()  # crawling, or dragging someone: two feet or more for each

func feet_raw(key: String) -> int:
	var seat = seats[key]
	if Play.speed_zero(seat.ch) != "":
		return 0
	var tu: Dictionary = seat.my_turn()
	return maxi(0, int(Fight.turn_kit(seat.ch, sheet(key)).walk) * (1 + int(tu.get("dash", 0))) - int(tu.get("moved", 0)))

# As far along a path as her feet take her, back to a square with nobody on it.
func _afford(who: String, path: Array, w: Dictionary) -> Array:
	var out := path.duplicate()
	while out.size() and (Walls.path_cost(out, 1, w.get("foot", {})) > feet_left(who) / _feet() or (w.others as Array).any(func(o): return (o as Rect2i).has_point(out[-1]))):
		out.pop_back()
	return out

func set_auto(key: String, on: bool) -> void:
	auto[key] = on
	if on and up() == key and not _busy:
		_done = ""  # hers again, from where the DM left it
	if on and asks.has(key):
		opp_reply(key, true)
	changed.emit()

func set_foes(on: bool) -> void:
	foes_auto = on
	if on and not _busy:
		_done = ""
	changed.emit()

func set_paused(on: bool) -> void:
	paused = on
	changed.emit()

# ---------- the clock ----------

func _process(delta: float) -> void:
	_tick -= delta
	if _tick <= 0.0:
		_tick = 0.25
		_watch()
	if _busy or paused or net == null or net.role != "host" or not _map_ok():
		return
	if not net.in_fight():
		if exploring() and _fight.is_empty():  # the last fight's report is in
			_run(adv.step, "explore")
		return
	if exploring():
		adv.newcomers()
	var f: Dictionary = net.fight
	if int(f.get("round", 0)) <= 0:
		_rolls_in()
		return
	if net.between_on() or net.frozen:
		return
	var key := _key()
	if key == _done:
		return
	if _over():
		return
	var e: Dictionary = Fight.entry(f, str(f.get("cur", "")))
	var who := seat_of(str(e.get("dev", "")))
	if who != "" and auto.get(who, false):
		_run(_girl_turn.bind(who), key)
	elif who == "" and str(e.get("dev", "")) == "" and foes_auto and not e.is_empty():
		_run(_foe_turn.bind(str(e.id)), key)

func _run(fn: Callable, key: String) -> void:
	_busy = true
	_done = key
	await fn.call()
	_busy = false
	if is_inside_tree():
		doing = ""
		changed.emit()

func _key() -> String:
	return "%s:%d:%s" % [str(net.fight.get("id", "")), int(net.fight.get("round", 0)), str(net.fight.get("cur", ""))] if net.in_fight() else ""

func _map_ok() -> bool:
	return mv != null and is_instance_valid(mv) and mv.is_inside_tree() and mv.is_visible_in_tree() and mv._table_map(mv.current())

# Initiative: theirs is always the app's; round 1 starts by itself when all of them and the monsters are on
# Auto and nobody else is still rolling.
func _rolls_in() -> void:
	var waiting := false
	for e in net.fight.get("list", []):
		if e.get("init") != null:
			continue
		var who := seat_of(str(e.get("dev", "")))
		if who == "":
			waiting = true
			continue
		var seat = seats[who]
		if seat.my_entry().is_empty() or str(seat.fight.get("id", "")) != str(net.fight.get("id", "")):
			waiting = true  # the fight hasn't reached her yet (a frame or two)
			continue
		var ini = sheet(who).get("initiative")
		var bonus: int = int(ini.get("total", 0)) if ini is Dictionary else 0
		var adv: Array = ["her initiative"] if ini is Dictionary and ini.get("advantage", false) == true else []
		var r := Play.roll_d20(seat.ch, "init", "dex", "", {"adv": adv, "dis": []})
		net.fight_op({"op": "init", "id": str(e.id), "d": int(r.d), "total": int(r.d) + bonus - int(r.minus)})
	if waiting or not foes_auto or auto.values().has(false):
		return
	if _done != "begin:" + str(net.fight.get("id", "")):
		_done = "begin:" + str(net.fight.get("id", ""))
		_run(func():
			doing = "Initiative is in"
			changed.emit()
			await _wait(BEAT * 1.5)
			if net.in_fight() and int(net.fight.get("round", 0)) == 0:
				net.fight_op({"op": "next"}), _done)

# Nobody but the test party on the players' side of this fight.
func _only_girls() -> bool:
	return not net.fight.get("list", []).any(func(e): return str(e.get("dev", "")) != "" and seat_of(str(e.dev)) == "")

# One side is out of it: the fight ends by itself when everybody's on Auto.
func _over() -> bool:
	var hands: bool = not foes_auto or auto.values().has(false)
	if not _only_girls() or (hands and not exploring()):
		return false
	var won := _foes().is_empty()
	var apart := not won and not hands and _quiet_rounds() >= 10  # a river, a wall: nobody gets to anybody
	if not won and not apart and seats.keys().any(func(k): return _in_fight(k) and hp(k).now > 0):
		return false
	_run(func():
		doing = "The party wins" if won else ("Nobody can get to anybody: the fight ends" if apart else "The whole party is down")
		changed.emit()
		await _wait(BEAT * 2.0)
		if net.in_fight() and (won == _foes().is_empty()):
			net.fight_op({"op": "end"}), _key())
	return true

func _in_fight(key: String) -> bool:
	return not Fight.entry(net.fight, str(token(key).get("id", ""))).is_empty()

# Waits (real seconds at speed 1), and longer while it's paused. who: false as soon as it isn't her turn on
# Auto any more ("" for a monster's; "-": nobody's, only the wait).
func _wait(secs: float, who := "-", key := "") -> bool:
	var at := 0.0
	while is_inside_tree():
		if at >= secs and not paused:
			break
		await get_tree().process_frame
		if not is_inside_tree():
			return false
		if not paused:
			at += get_process_delta_time() * speed
		if not _still(who, key):
			return false
	return is_inside_tree() and _still(who, key)

func _still(who: String, key: String) -> bool:
	if who == "-":
		return true
	if net == null or not net.in_fight() or _key() != key or not _map_ok():
		return false
	return foes_auto if who == "" else (auto.get(who, false) or _me_now == who)

var _me_now := ""  # the one doing what the DM just tapped

# ---------- where everyone is ----------

func _rect(tk: Dictionary) -> Rect2i:
	var n := Monsters.squares(Monsters.token_size(tk))
	return Rect2i(int(tk.get("c", 0)), int(tk.get("r", 0)), n, n)

# The monsters in this fight still up, and hostile (an NPC the DM marked Friendly isn't).
func _foes() -> Array:
	return hostiles().filter(func(tk): return not Fight.entry(net.fight, str(tk.get("id", ""))).is_empty())

# …and every one on the map, in this fight or not.
func hostiles() -> Array:
	var out := []
	for tk in net.table_tokens():
		if not (tk is Dictionary) or not mv._is_monster(tk) or (tk.has("hp") and int(tk.hp) <= 0):
			continue
		if str(tk.get("npc", "")) != "":
			var npc: Dictionary = load("res://core/map_prep.gd").npc(mv.current(), str(tk.npc))
			if not npc.is_empty() and str(npc.get("mood", "indifferent")) != "hostile":
				continue
		out.append(tk)
	return out

# The players' side in this fight: their tokens, up or down.
func _party() -> Array:
	return net.table_tokens().filter(func(tk): return tk is Dictionary and not mv._is_monster(tk) and not tk.has("of") and not Fight.entry(net.fight, str(tk.get("id", ""))).is_empty())

# Still up. Hers is read off her own sheet: the table hears of it up to a second later.
func _up(tk: Dictionary) -> bool:
	var k := seat_of(str(tk.get("owner", "")))
	return hp(k).state == "" if k != "" else mv._player_down(tk) == ""

func _hp_of(tk: Dictionary) -> int:
	return int(tk.get("hp", Monsters.of(tk).get("hp", 1)))

# For core/brain.gd: the walls and who's in the way of this token.
func _world(tk: Dictionary, foes: Array) -> Dictionary:
	var rec: Dictionary = mv.current()
	var g: Dictionary = rec.get("grid", {}) if rec.get("grid") is Dictionary else {}
	var bench: Dictionary = mv._bench()
	var toks: Array = mv._tokens()
	var others := []
	for k in toks.size():
		if not bench.has(k) and str(toks[k].get("id", "")) != str(tk.get("id", "")) and not toks[k].has("of"):
			others.append(_rect(toks[k]))
	var w := {"walls": Walls.sight_walls(rec), "nogo": Walls.nogo_of(rec), "cols": int(g.get("across", 0)), "rows": int(g.get("down", 0)),
		"foes": [], "others": others}
	if foes.size():  # (exploring, nobody counts feet)
		var here := range(toks.size()).filter(func(k): return not bench.has(k)).map(func(k): return toks[k])
		w["foot"] = Footing.of(net, rec, tk, here, {}, mv.way_of(tk) == "" and Footing.monster_flies(tk, mv.is_prone(tk)))
	var who := seat_of(str(tk.get("owner", "")))
	if who != "":
		w["sight"] = w.walls
		w.walls = doors_for_her(w.walls)
		if not _hold.is_empty() and str(_hold.who) != who and auto.get(who, false):
			w.foes.append(Rect2i(_hold.at, Vector2i.ONE))  # the doorway is held: nobody goes out past her
	return w

# The walls as she takes them: a shut door is one she opens on her way; a locked one is a wall, and so is a
# secret one, because she can't see it.
static func doors_for_her(walls: Array) -> Array:
	return Scout.opened(walls)

static func secret(w: Dictionary) -> bool:
	return Scout.secret(w)

# The shut doors between two squares side by side, opened by her as she steps through.
func _open_doors(who: String, from: Vector2i, to: Vector2i) -> void:
	var walls: Array = Walls.of(mv.current())
	var ks := Walls.doors_on(walls, from, to).filter(func(k): return not Walls.locked(walls[k]) and not secret(walls[k]))
	for k in ks:
		Checks.apply(walls[k], "open")
	if ks.size():
		_say(who, "opens the door")
		mv.walls_saved()

# ---------- the party together ----------

var _mark := ""  # the monster everybody goes for
var _hold := {}  # {who, at}: the doorway held now
var _hold_off := ""  # the fight in which holding one brought nothing: they go in
var _quiet := [0, 0, ""]  # [the round of the last attack, how many attacks the history had then, the fight]

func style() -> Dictionary:
	return Style.of(leader)

# Whom everybody goes for: the same one until it's down, then the next by the leader's way. Its index in foes.
func _marked(foes: Array) -> int:
	for i in foes.size():
		if str(foes[i].get("id", "")) == _mark:
			return i
	if foes.size() < 2:
		return 0 if foes.size() else -1
	var us := _party().filter(func(p): return _up(p)).map(func(p): return _rect(p))
	var walls := Walls.sight_walls(mv.current(), "aim")
	var list := foes.map(func(m): return {"at": _rect(m), "hp": _hp_of(m), "cr": U.num(Monsters.of(m).get("xp", 0)),
		"seen": us.any(func(r): return Walls.sees(walls, r, _rect(m), true))})
	var i := Brain.pick_mark(list, us, str(style().mark))
	if i >= 0:
		_mark = str(foes[i].get("id", ""))
		_why("the party", "everybody goes for %s now, the %s one%s" % [str(foes[i].name), {"near": "nearest", "weak": "weakest", "strong": "strongest"}.get(str(style().mark), "next"), "" if list[i].seen else ", though nobody sees it"])
	return i

# The doorway the fighter holds this turn, by the leader's way: {} for none.
func _doorway(who: String) -> Dictionary:
	var foes := _foes()
	var us := _party().filter(func(p): return _up(p))
	if not Style.holds(style(), foes.size(), us.size()) or _hold_off == str(net.fight.get("id", "")) or not _all_auto():
		return {}
	if _quiet_rounds() >= 3:
		_hold_off = str(net.fight.get("id", ""))  # three rounds and nobody came
		_say(who, "they aren't coming: in we go")
		return {}
	var tk := token(who)
	var w := _world(tk, foes)
	var sq := Brain.squares(_rect(tk), feet_left(who) / _feet(), w)
	var friends := us.filter(func(p): return str(p.get("id", "")) != str(tk.get("id", ""))).map(func(p): return _rect(p))
	if not foes.any(func(m): return mv.opens_doors(m)):
		w.walls = w.sight
	var got := Brain.hold(sq, foes.map(func(m): return _rect(m)), friends, w)
	if got.size():
		got["way"] = Brain.way(sq, got.to)
	return got

# Rounds since anybody attacked anybody.
func _quiet_rounds() -> int:
	var n: int = net.combat_log.filter(func(e): return e is Dictionary and str(e.get("k", "")) in ["hit", "area"]).size()
	var r := int(net.fight.get("round", 0))
	if n != int(_quiet[1]) or r < int(_quiet[0]) or str(_quiet[2]) != str(net.fight.get("id", "")):
		_quiet = [r, n, str(net.fight.get("id", ""))]
	return r - int(_quiet[0])

func _all_auto() -> bool:
	return not auto.values().has(false)

func _feet() -> int:
	return maxi(1, int(MP.feet(mv.current())))

# The foes whose reach she'd leave: those that still have a reaction and can see her.
func _threats(foes: Array) -> Array:
	var out := []
	for m in foes:
		if mv._opp_reacted(net, m) or Ally._stopped(net, m) or "Blinded" in load("res://ui/dm_card.gd")._fight_conds(net, str(m.get("id", ""))):
			continue
		out.append({"at": _rect(m), "reach": mv._opp_reach(m), "id": str(m.get("id", ""))})
	return out

# ---------- a girl's turn ----------

# Why somebody does what she does: for the log only (core/test_log.gd).
func _why(who: String, words: String) -> void:
	if jot != null and jot.on():
		jot.why(str(girl(who).get("name", who)), words)

static func _sq(p: Vector2i) -> String:
	return "(%d,%d)" % [p.x, p.y]

func _say(key: String, words: String) -> void:
	last[key] = words
	doing = "%s: %s" % [str(girl(key).name), words]
	changed.emit()

func _girl_turn(who: String) -> void:
	var key := _key()
	var seat = seats[who]
	doing = "%s's turn" % str(girl(who).name)
	changed.emit()
	# Her own device hears whose turn it is a frame or two after the table.
	for i in 60:
		if seat.is_my_turn():
			break
		await get_tree().process_frame
	if not await _wait(BEAT * 0.7, who, key):
		return
	if await _down_turn(who, key):
		return
	if Play.cant_act(seat.ch) == "" and not seat.turn_lost():
		_stand_up(who)
		match str(girl(who)["class"]):
			"Fighter": await _fighter(who, key)
			"Cleric": await _cleric(who, key)
			"Rogue": await _rogue(who, key)
			"Wizard": await _wizard(who, key)
	if await _wait(BEAT * 0.6, who, key) and seat.is_my_turn():
		Ally.end_turn(seat)

# Down at 0 HP: a death save, and her turn is over. true: that was her turn.
func _down_turn(who: String, key: String) -> bool:
	var seat = seats[who]
	var st := Play.death_state(seat.ch)
	if st == "":
		return false
	if str(_hold.get("who", "")) == who:
		_hold = {}
	if st == "down" and not (seat.my_turn().get("dsave") is Dictionary):
		_say(who, "death save: " + Ally.death_save(seat))
		if Play.death_state(seat.ch) == "":  # a natural 20: up, and the turn is hers
			return not await _wait(BEAT, who, key)
		await _wait(BEAT, who, key)
	if seat.is_my_turn() and _still(who, key):
		Ally.end_turn(seat)
	return true

# Prone: up first, for half her speed.
func _stand_up(who: String) -> void:
	var seat = seats[who]
	if not Play.has_condition(seat.ch, "Prone") or feet_left(who) <= 0:
		return
	var half := int(Fight.turn_kit(seat.ch, sheet(who)).walk) / 2
	if feet_left(who) * seat.step_cost() < half:
		return
	Play.set_condition(seat.ch, "Prone", false)
	net.fight_op({"op": "cond", "id": str(token(who).get("id", "")), "n": "Prone", "on": false})
	seat.my_turn().did.append("stood up")
	seat.my_turn().moved = int(seat.my_turn().moved) + half  # (not turn_moved: whoever she holds isn't dragged by it)
	seat.turn_changed.emit()
	seat._saved()

func _fighter(who: String, key: String) -> void:
	var seat = seats[who]
	if _share(who) <= 0.5:
		var sw := Ally.second_wind(seat, sheet(who))
		if sw != "":
			_say(who, "Second Wind, " + sw)
			if not await _wait(BEAT, who, key):
				return
	var was: Dictionary = _hold
	_hold = {}
	var gate := _doorway(who)
	if gate.size():
		_hold = {"who": who, "at": gate.to}
		if was.get("at") != gate.to:
			_say(who, "holds the doorway")
			if not await _wait(BEAT * 0.6, who, key):
				return
		if not await _walk(who, gate.way, key):
			return
		await _swing(who, key, "melee", true)
		if _still(who, key) and not _swung(seat):
			await _swing(who, key, "ranged", true)
		if _still(who, key) and seat.act_block("action") == "" and not _swung(seat):
			seat.turn_use("action", "Dodge")
			_say(who, "holds the doorway, and dodges")
			await _wait(BEAT, who, key)
			return
	else:
		await _swing(who, key, "melee")
	# Action Surge as soon as somebody's still standing beside her: more swings now are fewer hits later.
	if _still(who, key) and _in_reach(who, _best(who, "melee")).size() and seat.act_block("attack") != "" and Ally.surge(seat):
		_say(who, "Action Surge")
		if await _wait(BEAT, who, key):
			await _swing(who, key, "melee")

# Whether she has made an attack roll this turn.
func _swung(seat) -> bool:
	return load("res://core/table_net.gd").weapon_swings(seat.my_turn()) > 0

func _rogue(who: String, key: String) -> void:
	var seat = seats[who]
	var foes := _foes()
	var me := _rect(token(who))
	var close := foes.filter(func(m): return Brain.gap(me, _rect(m)) <= 1)
	# Somebody beside her: Cunning Action's Disengage, then away and shoot.
	if close.size() and Fight.turn_kit(seat.ch, sheet(who)).cunning and seat.act_block("bonus") == "" and feet_left(who) > 0:
		seat.turn_use("bonus", "Bonus: Disengage")
		_say(who, "Disengages")
		if not await _wait(BEAT * 0.6, who, key):
			return
	await _swing(who, key, "ranged")

func _wizard(who: String, key: String) -> void:
	var seat = seats[who]
	var foes := _foes()
	var me := _rect(token(who))
	var sh := sheet(who)
	var bu := Ally.burst(seat.ch, sh)
	if not bu.is_empty() and seat.act_block("cast", 0, {"spell": seat.ch.spells[bu.i]}) == "":
		var friends := _party().filter(func(tk): return str(tk.get("owner", "")) != "test:" + who).map(func(tk): return _rect(tk))
		var at := Brain.burst(me, foes.map(func(m): return {"at": _rect(m)}), friends, int(bu.area.size), int(bu.area.range), _feet(), int(style().ball), Walls.sight_walls(mv.current(), "burst"), Area.goes_round(bu.sp))
		if at.is_empty():
			_why(who, "no place for %s with %d of them and no friend in it" % [str(bu.sp.name), int(style().ball)])
		else:
			var on := foes.filter(func(m): return _ball(m, at.area))
			var lv := Ally.cast(seat, int(bu.i))
			if lv > 0:
				_why(who, "%s at the corner %s, on %s" % [str(bu.sp.name), _sq(Vector2i(at.at)), ", ".join(on.map(func(m): return str(m.name)))])
				_sent += on.size()
				_say(who, Ally.send_burst(seat, bu.sp, bu.area, at.at, on, token(who), lv))
				await _settled(who, key)
				await _wait(BEAT, who, key)
				return
	# Somebody beside her: Magic Missile needs no attack roll, so it has no disadvantage.
	var close := foes.filter(func(m): return Brain.gap(me, _rect(m)) <= 1)
	if close.size() and _missiles(who, close[0]):
		if await _wait(BEAT, who, key):
			await _settled(who, key)
		return
	await _swing(who, key, "ranged")

func _ball(m: Dictionary, area: Dictionary) -> bool:
	return Area.in_area([m], area, _feet(), func(tk): return _rect(tk).size.x).size() > 0

# Magic Missile, every dart at one foe. false: not hers now.
func _missiles(who: String, foe: Dictionary) -> bool:
	var seat = seats[who]
	var i := Ally.spell(seat.ch, "Magic Missile")
	if i < 0 or not Play.can_cast(seat.ch, i) or seat.act_block("cast", 0, {"spell": seat.ch.spells[i]}) != "":
		return false
	var lv := Ally.cast(seat, i)
	if lv < 1:
		return false
	_aim(who, foe)
	var n := 2 + lv
	var dmg := 0
	var said := []
	for k in n:
		var g := Play.roll("1d4+1")
		dmg += int(g.total)
		said.append(str(int(g.total)))
	_sent += 1
	seat.send_attack({"who": Ally.name_of(seat.ch), "attack": "Magic Missile", "to": str(foe.name), "to_id": str(foe.id), "dmg": dmg, "type": "force", "crit": false, "save": false,
		"spell": true, "rolls": [load("res://ui/combat_log.gd").roll("damage", "%d darts (1d4+1 each: %s) = %d force" % [n, ", ".join(said), dmg])]})
	seat._saved()
	_say(who, "Magic Missile on %s, %d force" % [str(foe.name), dmg])
	return true

func _cleric(who: String, key: String) -> void:
	var seat = seats[who]
	await _mend(who, key)
	if not _still(who, key):
		return
	var i := Ally.spell(seat.ch, "Sacred Flame")
	if i < 0:
		await _swing(who, key, "melee")
		return
	if seat.act_block("cast", 0, {"spell": seat.ch.spells[i]}) != "":
		return
	var sp: Dictionary = {}
	for x in sheet(who).get("spells", []):
		if str(x.get("name", "")) == "Sacred Flame":
			sp = x
	var foes := _foes()
	var w := _world(token(who), foes)
	var me := _rect(token(who))
	var sq := Brain.squares(me, feet_left(who) / _feet(), w)
	# A save, not an attack roll: somebody beside her doesn't matter, so she steps back only for free.
	var go := Brain.spot(me, _brain(foes), sq, w, {"reach": 60 / _feet(), "ranged": true, "want": 5, "threats": _threats(foes), "near": 8, "mark": _marked(foes)})
	if go.is_empty():
		await _closer(who, key, foes, 60 / _feet())
		return
	if not await _walk(who, go.path, key):
		return
	var foe: Dictionary = foes[go.foe]
	_aim(who, foe)
	if Ally.cast(seat, i) < 0:
		return
	var got := Ally.save_spell(seat, sp, foe)
	_sent += 1
	seat.send_attack(got.r)
	await _settled(who, key)
	_say(who, _landed(who, "Sacred Flame", foe, got))
	await _wait(BEAT, who, key)

# Heals whoever needs it most: down, or at the leader's share or less. Healing Word from afar (the bonus
# action), Cure Wounds by hand when they're still up and within a walk nobody strikes at.
func _mend(who: String, key: String) -> void:
	var seat = seats[who]
	var list := []
	for tk in _party():
		var x := _health(tk)
		if not x.is_empty():
			list.append(x)
	var j := Brain.hurt(list, float(style().heal))
	if j < 0:
		_why(who, "nobody to heal: all over %d%%" % roundi(float(style().heal) * 100))
		return
	_why(who, "%s needs a heal, at %d/%d" % [str(list[j].name), int(list[j].hp), int(list[j].max)])
	var tg: Dictionary = list[j]
	var me := _rect(token(who))
	var at := _rect(tg.tk)
	var hw := Ally.spell(seat.ch, "Healing Word")
	var cw := Ally.spell(seat.ch, "Cure Wounds")
	var can := func(i: int, kind: String) -> bool:
		return i >= 0 and Play.can_cast(seat.ch, i) and seat.act_block(kind, 0, {"spell": seat.ch.spells[i]}) == ""
	var foes := _foes()
	var self_: bool = str(tg.dev) == "test:" + who
	if int(tg.hp) > 0 and can.call(cw, "cast"):
		var go := {"path": []}
		if not self_ and Brain.gap(me, at) > 1:
			var w := _world(token(who), foes)
			go = Brain.spot(me, [{"at": at, "hp": 0}], Brain.squares(me, feet_left(who) / _feet(), w), w, {"reach": 1, "threats": _threats(foes)})
		# A walk that lets somebody strike at her: a word from where she is, when she has one.
		var struck: bool = not go.is_empty() and Brain.provokes(me, go.path, _threats(foes)) > 0 and can.call(hw, "bonus") \
			and Brain.gap(me, at) <= 60 / _feet() and Walls.sees(Walls.sight_walls(mv.current(), "aim"), me, at, true)
		if struck:
			_why(who, "the walk there would be struck at: Healing Word from here")
		if not go.is_empty() and not struck:
			if not await _walk(who, go.path, key):
				return
			_healed(who, Ally.heal(seat, cw, str(tg.dev), str(tg.name)))
			await _wait(BEAT, who, key)
			return
	if not can.call(hw, "bonus"):
		return
	var far := 60 / _feet()
	if not self_ and (Brain.gap(me, at) > far or not Walls.sees(Walls.sight_walls(mv.current(), "aim"), me, at, true)):
		var w := _world(token(who), foes)
		var go := Brain.spot(me, [{"at": at, "hp": 0}], Brain.squares(me, feet_left(who) / _feet(), w), w, {"reach": far, "ranged": true, "want": 5, "threats": _threats(foes)})
		if go.is_empty() or not await _walk(who, go.path, key):
			return
	_healed(who, Ally.heal(seat, hw, str(tg.dev), str(tg.name)))
	await _wait(BEAT, who, key)

func _healed(who: String, got: Dictionary) -> void:
	if not got.is_empty():
		_say(who, str(got.line))

# A player's hit points, theirs or a real player's (their sheet as the table has it): {tk, dev, name, hp, max, dead}.
func _health(tk: Dictionary) -> Dictionary:
	var dev := str(tk.get("owner", ""))
	var k := seat_of(dev)
	if k != "":
		var h := hp(k)
		return {"tk": tk, "dev": dev, "name": str(tk.name), "hp": h.now, "max": h.max, "dead": h.state == "dead"}
	var sh: Dictionary = net.sheet_for(dev) if dev != "" else {}
	if sh.is_empty():
		return {}
	var x: Dictionary = Rules.compute(sh).hitPoints
	return {"tk": tk, "dev": dev, "name": str(tk.name), "hp": int(x.current), "max": int(x.max), "dead": Play.death_state(sh) == "dead"}

func _share(who: String) -> float:
	var h := hp(who)
	return float(h.now) / maxf(1.0, float(h.max))

func _best(who: String, kind: String) -> Dictionary:
	var list := Ally.attacks(sheet(who))
	if kind == "ranged" and str(girl(who)["class"]) == "Rogue":
		var bow := Ally.best(list, "ranged", func(x): return Play.sneak_weapon(x.a) and int(x.range) >= 30)
		if not bow.is_empty():
			return bow
	return Ally.best(list, kind)

func _brain(foes: Array) -> Array:
	return foes.map(func(m): return {"at": _rect(m), "hp": _hp_of(m)})

func _in_reach(who: String, x: Dictionary) -> Array:
	if x.is_empty():
		return []
	var me := _rect(token(who))
	var walls := Walls.of(mv.current())
	return _foes().filter(func(m): return Walls.in_reach(walls, me, _rect(m), maxi(1, int(x.reach) / _feet())))

# Her Attack action: into place, then every swing she has, on to the next foe when one falls.
# stay: from where she stands (a doorway she holds).
func _swing(who: String, key: String, kind: String, stay := false) -> void:
	var seat = seats[who]
	for n in 12:  # (never more swings than this in a turn)
		if not _still(who, key) or Play.death_state(seat.ch) != "":
			return
		var foes := _foes()
		if foes.is_empty():
			return
		var x := _best(who, kind)
		if x.is_empty() or seat.act_block("attack", 0, x.a) != "":
			return
		var tk := token(who)
		var me := _rect(tk)
		var w := _world(tk, foes)
		var steps := 0 if stay else feet_left(who) / _feet()
		var sq := Brain.squares(me, steps, w)
		var free: bool = load("res://core/bonus.gd").did(seat.my_turn().get("did", []), "Disengage")
		var o := {"threats": _threats(foes), "free": free, "mark": _marked(foes)}
		if kind == "melee":
			o.merge({"reach": maxi(1, int(x.reach) / _feet())})
		else:
			o.merge({"reach": maxi(1, int(x.range) / _feet()), "ranged": true, "want": mini(6 if str(girl(who)["class"]) == "Rogue" else 10, maxi(1, int(x.range) / _feet()))})
			if str(girl(who)["class"]) == "Rogue":
				o["sneak"] = _party().filter(func(p): return str(p.get("owner", "")) != "test:" + who and _up(p)).map(func(p): return _rect(p))
		var go := Brain.spot(me, _brain(foes), sq, w, o)
		if go.is_empty() and kind == "melee":
			# Too far to reach this turn: something to throw or shoot from where she gets to, or she runs.
			var far := _best(who, "ranged")
			if not far.is_empty() and seat.act_block("attack", 0, far.a) == "":
				go = Brain.spot(me, _brain(foes), sq, w, {"reach": maxi(1, int(far.range) / _feet()), "ranged": true, "want": 1, "threats": o.threats, "mark": o.mark})
				x = far
		if go.is_empty() and stay:
			return
		if go.is_empty():
			_why(who, "nobody to attack with %s from anywhere %d ft away or less" % [str(x.a.name), feet_left(who)])
			await _closer(who, key, foes, int(o.reach))
			return
		var g := Brain.gap(Rect2i(go.to, me.size), _rect(foes[go.foe]))
		_why(who, "%s with %s from %s%s, %d ft off, %s%s" % [str(foes[go.foe].name), str(x.a.name), _sq(go.to), " where she stands" if go.path.is_empty() else "", g * _feet(),
			"the party's one" if go.foe == int(o.mark) else "better for her than %s" % (str(foes[o.mark].name) if int(o.mark) >= 0 else "the rest"),
			", with one beside her" if foes.any(func(m): return Brain.gap(Rect2i(go.to, me.size), _rect(m)) <= 1) and g > 1 else ""])
		if not await _walk(who, go.path, key):
			return
		if not await _hit(who, x, foes[go.foe], key):
			return

# Nobody to attack this turn: nearer, and a Dash when she still has the action (the rogue's bonus one first).
func _closer(who: String, key: String, foes: Array, reach: int) -> void:
	var seat = seats[who]
	if not _hold.is_empty() and str(_hold.who) != who:
		_say(who, "waits behind %s" % str(girl(str(_hold.who)).name))
		return
	var tk := token(who)
	var w := _world(tk, foes)
	var sq := Brain.squares(_rect(tk), Brain.LOOK, w)
	var cun: bool = Fight.turn_kit(seat.ch, sheet(who)).cunning
	var bonus: bool = cun and seat.act_block("bonus") == ""
	var dash: bool = bonus or seat.act_block("action") == ""
	var steps := (feet_left(who) + (int(Fight.turn_kit(seat.ch, sheet(who)).walk) if dash else 0)) / _feet()
	var list := _brain(foes)
	# Far enough to shoot, but not in sight (a wall, a corner, a shut door): along the way to them.
	var go := Brain.nearer(_rect(tk), list, sq, steps, reach) if reach > 1 else {}
	if go.is_empty():
		go = Brain.nearer(_rect(tk), list, sq, steps, 1, w.walls)
	if go.is_empty() or go.has("shut_out"):
		if await _lock_between(who, key, list) or go.is_empty():
			return
	# The fighter goes first: nobody else ends her turn nearer to them than she is.
	if who != "dorothy" and token("dorothy").size() and _up(token("dorothy")) and auto.get("dorothy", false):
		var line := Brain.gap(_rect(token("dorothy")), list[go.foe].at)
		while go.path.size() and (Brain.gap(Rect2i(go.path[-1], Vector2i.ONE), list[go.foe].at) <= line or not sq[go.path[-1]].stop):
			go.path.pop_back()
		if go.path.is_empty():
			_say(who, "waits for Dorothy to go first")
			return
	if Walls.path_cost(go.path, 1, w.get("foot", {})) > feet_left(who) / _feet():
		seat.turn_use("bonus" if bonus else "action", "Dash")
	_say(who, "runs toward %s" % str(foes[go.foe].name))
	await _walk(who, go.path, key)

# No way to them but through a locked door: she goes to it, and picks the lock or forces it (core/checks.gd,
# her own sheet's roll and the door's DC). true: that's what her turn went on.
func _lock_between(who: String, key: String, foes: Array) -> bool:
	var tk := token(who)
	var w := _world(tk, _foes())
	var walls: Array = w.sight
	w.walls = walls.map(func(x): return x if not (x is Dictionary) or str(x.get("k", "")) != "door" or secret(x) else (x as Dictionary).merged({"open": true}, true))
	var go := Brain.nearer(_rect(tk), foes, Brain.squares(_rect(tk), Brain.LOOK, w), Brain.LOOK, 1, w.walls)
	if go.has("shut_out"):
		_say(who, "no way to them")
		return true
	var at := _rect(tk).position
	var walk := []
	for p in go.get("path", []):
		var ks := Walls.doors_on(walls, at, p).filter(func(k): return Walls.locked(walls[k]))
		if ks.size():
			if walk.size() and not await _walk(who, _afford(who, walk, w), key):
				return true
			if _rect(token(who)).position == at:
				await _try_lock(who, ks[0], key)
			return true
		walk.append(p)
		at = p
	# Somebody stands right behind it: beside the door, then the lock.
	if walk.size() and not await _walk(who, _afford(who, walk, w), key):
		return true
	for k in walls.size():
		if walls[k] is Dictionary and Walls.locked(walls[k]) and not secret(walls[k]) and Walls.beside(walls[k], _rect(token(who))):
			await _try_lock(who, k, key)
			return true
	_say(who, "no way to them")
	return true

# The lock's own check: Blanche picks it with her tools, anyone else forces the door. true: it's open now.
func _try_lock(who: String, k: int, key := "") -> bool:
	var seat = seats[who]
	var w: Dictionary = Walls.of(mv.current())[k]
	var c := Checks.of("pick_lock")
	if str(girl(who)["class"]) != "Rogue" or Checks.missing(seat.ch, c) != "":
		c = Checks.of("force_door")
	if key != "":
		if seat.act_block("action") != "":
			_say(who, "at the locked door")
			return false
		seat.turn_use("action", str(c.name))
	lock_dc = Checks.dc(w, c)
	var got := Checks.roll_player(seat.ch, c, lock_dc)
	_say(who, "%s: %d vs DC %d. %s" % ["picks the lock" if c.id == "pick_lock" else "forces the locked door", int(got.total), int(got.dc), str(c.ok if got.ok else c.fail)])
	if got.ok:
		Checks.apply(w, "burst")
		mv.walls_saved()
	if key != "":
		await _wait(BEAT, who, key)
	return got.ok

# One attack roll at this foe, sent and counted. false: her turn is over meanwhile.
func _hit(who: String, x: Dictionary, foe: Dictionary, key: String) -> bool:
	var seat = seats[who]
	var got := _roll_at(who, x, foe)
	Ally.used(seat, x.a)
	_send(seat, got, foe)
	seat._saved()
	doing = "%s: %s at %s" % [str(girl(who).name), str(x.a.name), str(foe.name)]
	changed.emit()
	var on := await _settled(who, key)
	_say(who, _landed(who, str(x.a.name), foe, got))
	return on and await _wait(BEAT, who, key)

# What became of it, as the table has it (cover counted, the creature's resistances): "Longsword hits Goblin 2,
# 24 vs AC 15: 8 slashing, it's down".
func _landed(who: String, what: String, foe: Dictionary, got: Dictionary) -> String:
	var at := "%s at %s: " % [what, str(foe.name)]
	if got.get("nat1", false):
		return at + "a natural 1, a miss"
	for i in range(net.combat_log.size() - 1, maxi(-1, net.combat_log.size() - 12), -1):
		var e = net.combat_log[i]
		if not (e is Dictionary) or str(e.get("k", "")) != "hit" or str(e.get("by_dev", "")) != "test:" + who or str(e.get("to_id", str(foe.id))) != str(foe.id):
			continue
		var roll := str(e.get("how", ""))
		# What it took ("taken": the save, its resistances), not what the dice said: "it saves … 11 radiant" was
		# a Sacred Flame that did nothing (the user's recording, 2026-12-22).
		var n := int(e.get("taken", e.get("dmg", got.r.dmg)))
		var took := (". %d %s" % [n, str(e.get("type", got.r.type))] if n > 0 else ". No damage") + (", and it's down" if e.get("down", false) else (". Undead Fortitude: it stays up at 1 HP" if str(e.get("fort", "")).ends_with("stays up") else ""))
		if roll.contains(" save"):  # a spell with a save: "it fails, DEX save: d20 (10) + 2 = 12 vs DC 15"
			return at + ("it saves, " if e.get("saved", false) else "it fails, ") + roll + took
		if e.get("miss", false):
			return at + "a miss" + (", " + roll if roll != "" else "") + (took if n > 0 else "")  # (Graze)
		return at + "a hit" + (", " + roll if roll != "" else "") + took
	return at + str(got.text)

func _send(seat, got: Dictionary, foe: Dictionary) -> void:
	if not got.nat1 or load("res://core/mastery.gd").graze(got.r.get("mastery", {})) > 0:
		_sent += 1
	Ally.send(seat, got, foe)

# The DM's device has taken in everything sent (an arrow flies first, a Fireball lands): the next swing
# sees who's still up. At most a few seconds.
func _settled(who: String, key: String) -> bool:
	var at := Time.get_ticks_msec()
	while _came < _sent and Time.get_ticks_msec() - at < 6000 and is_inside_tree():
		await get_tree().process_frame
	_came = maxi(_came, _sent)
	return is_inside_tree() and _still(who, key)

func _roll_at(who: String, x: Dictionary, foe: Dictionary) -> Dictionary:
	_aim(who, foe)
	var me := token(who)
	var beside := _party().any(func(p): return str(p.get("id", "")) != str(me.get("id", "")) and _up(p) and Brain.gap(_rect(p), _rect(foe)) <= 1 and not Ally._stopped(net, p))
	var turn := _key()
	var got := Ally.roll(seats[who], x, me, foe, _foes(), Walls.of(mv.current()), beside, _sneaked == turn)
	if got.sneak and int(got.r.roll) >= int(foe.get("ac", Monsters.of(foe).get("ac", 0))):
		_sneaked = turn
	return got

func _aim(who: String, foe: Dictionary) -> void:
	var i: int = mv._token_index(str(token(who).get("id", "")))
	var j: int = mv._token_index(str(foe.get("id", "")))
	if i >= 0 and j >= 0 and str(mv._tokens()[i].get("target", "")) != str(foe.id):
		mv.aim(i, j)

# Along a path, a square at a time, stopping for the opportunity attacks it draws. false: her turn is over,
# or she went down on the way.
func _walk(who: String, path: Array, key: String) -> bool:
	var seat = seats[who]
	var tk := token(who)
	var free: bool = load("res://core/bonus.gd").did(seat.my_turn().get("did", []), "Disengage")
	var walls := Walls.of(mv.current())
	var ground: Dictionary = _world(tk, _foes()).get("foot", {}).get("rough", {})  # what costs her double
	var asked := {}
	var went := false
	for p in path:
		var slow := Walls.nogo_hits(ground, p)
		if feet_raw(who) < _feet() * seat.step_cost(p, slow):
			break
		var now := _rect(tk)
		if not free:
			for th in _threats(_foes()):
				if asked.has(th.id) or not Walls.in_reach(walls, now, th.at, th.reach) or Walls.in_reach(walls, Rect2i(p, now.size), th.at, th.reach):
					continue
				asked[th.id] = true
				if went:
					mv._changed()  # she's here when it swings
				await _foe_reacts(str(th.id), who)
				if not _still(who, key) or Play.death_state(seat.ch) != "" or Play.speed_zero(seat.ch) != "":
					return false
				tk = token(who)
		_open_doors(who, now.position, p)
		walls = Walls.of(mv.current())
		tk.c = p.x
		tk.r = p.y
		went = true
		seat.turn_moved(1, _feet(), p, int(slow))
		mv._canvas.queue_redraw()
		if not await _wait(STEP, who, key):
			mv._changed()
			return false
		tk = token(who)
	if went:
		mv._changed()
		mv._canvas.queue_redraw()
	return _still(who, key)

# ---------- opportunity attacks ----------

# This monster's reaction as she leaves its reach: rolled when the monsters are on Auto, else the DM is
# asked as at any table (ui/opp_card.gd).
func _foe_reacts(id: String, who: String) -> void:
	var m: Dictionary = net.table_token(id)
	var me := token(who)
	if foes_auto:
		var best := {}
		for x in Brain.attacks_of(Monsters.of(m)):
			if x.melee and Brain.gap(_rect(m), _rect(me)) <= maxi(1, int(x.reach) / _feet()) and (best.is_empty() or float(x.avg) > float(best.avg)):
				best = x
		if best.is_empty():
			return
		net.fight_op({"op": "reacted", "id": id, "on": true})
		doing = "%s: opportunity attack on %s" % [str(m.name), str(me.name)]
		changed.emit()
		var was := str(m.get("target", ""))
		await _foe_attack(m, best, me)
		m["target"] = was
		return
	var seat = seats[who]
	var q := {"id": "opp%d-%s" % [Time.get_ticks_msec(), id], "mover": str(me.name), "mover_id": str(me.id), "mover_art": "", "foe": str(m.name), "foe_id": id, "foe_art": str(m.get("art", ""))}
	var got := []
	var hear := func(a: Dictionary):
		if str(a.get("id", "")) == str(q.id):
			got.append(a.get("yes", false))
	seat.opp_answered.connect(hear)
	doing_q = str(q.id)
	seat.opp_ask(net.dm_device(), q)
	doing = "%s leaves %s's reach: your opportunity attack?" % [str(me.name), str(m.name)]
	changed.emit()
	var at := Time.get_ticks_msec()
	while got.is_empty() and Time.get_ticks_msec() - at < OPP_SECS * 1000 and net.in_fight() and is_inside_tree():
		await get_tree().process_frame
	seat.opp_answered.disconnect(hear)
	if got.size() and got[0]:
		await _wait(BEAT * 2.0)

# A monster leaves her reach (ui/map_view.gd _opp_send): on Auto she always swings; on Me her card asks.
func _opp_asked(q: Dictionary, from: String, who: String) -> void:
	q = q.duplicate()
	q["from_dev"] = from
	asks[who] = q
	if auto.get(who, false):
		opp_reply(who, true)
	changed.emit()

func opp_reply(who: String, yes: bool) -> void:
	if not asks.has(who):
		return
	var q: Dictionary = asks[who]
	asks.erase(who)
	var seat = seats[who]
	var foe: Dictionary = net.table_token(str(q.get("mover_id", "")))
	var x := _best(who, "melee")
	yes = yes and not foe.is_empty() and not x.is_empty() and seat.act_block("reaction") == "" and not seat.reaction_spent()
	if yes:
		seat.use_reaction(true)
		var got := _roll_at(who, x, foe)
		_send(seat, got, foe)
		_say(who, "opportunity attack on %s: %s" % [str(foe.name), str(got.text)])
	seat.opp_answer(q, yes)
	changed.emit()

# ---------- a monster's turn ----------

func _foe_turn(id: String) -> void:
	var key := _key()
	var tk: Dictionary = net.table_token(id)
	if tk.is_empty():
		net.fight_op({"op": "next"})
		return
	doing = "%s's turn" % str(tk.get("name", "?"))
	changed.emit()
	if not await _wait(BEAT * 0.7, "", key):
		return
	var e: Dictionary = Fight.entry(net.fight, id)
	if not (tk.has("hp") and int(tk.hp) <= 0) and not Ally._stopped(net, tk) and not Fight.cant_yet(e) and tk in _foes():
		await _foe_acts(id, key)
	if await _wait(BEAT * 0.4, "", key):
		net.fight_op({"op": "next"})

func _targets() -> Array:
	return _party().filter(func(p): return _up(p))

func _foe_acts(id: String, key: String) -> void:
	var st: Dictionary = Monsters.of(net.table_token(id))
	if await _breathe(id, st, key) or not _still("", key):
		return
	var tk0: Dictionary = net.table_token(id)
	if mv.is_turn_of(tk0) and mv.is_prone(tk0):
		mv.stand_up(tk0)  # for half its speed
	var melee := Brain.turn_attacks(st, "melee")
	var ranged := Brain.turn_attacks(st, "ranged")
	var how := melee
	var at := _foe_way(id, melee, ranged)
	if at.is_empty():
		return
	if at.kind == "ranged":
		how = ranged
	_why(str(net.table_token(id).get("name", "?")), "for %s, %s" % [str(at.tg.get("name", "?")), "too far to reach this turn" if at.get("run", false) else ("with a shot" if at.kind == "ranged" else "hand to hand")])
	# Into place (it opens doors, and is stopped by the opportunity attacks it draws).
	var tg: Dictionary = at.tg
	if not await _foe_walks(id, str(tg.id), int(at.reach), key):
		return
	var done := 0
	for x in how:
		var tk: Dictionary = net.table_token(id)
		if tk.is_empty() or (tk.has("hp") and int(tk.hp) <= 0) or Ally._stopped(net, tk):
			return
		tg = net.table_token(str(tg.id))
		var far := maxi(1, (int(x.reach) if at.kind == "melee" else int(x.range)) / _feet())
		if tg.is_empty() or not _up(tg) or not _can(tk, tg, far, at.kind == "ranged"):
			# That one's down, or out of its reach: the nearest it can attack from here, else a few steps on.
			var next := _targets().filter(func(p): return _can(tk, p, far, at.kind == "ranged"))
			if next.is_empty():
				var again := _foe_way(id, [x] if at.kind == "melee" else [], [x] if at.kind == "ranged" else [])
				if again.is_empty() or again.get("run", false) or not await _foe_walks(id, str(again.tg.id), far, key):
					break
				tk = net.table_token(id)
				next = [net.table_token(str(again.tg.id))].filter(func(p): return _can(tk, p, far, at.kind == "ranged"))
				if next.is_empty():
					break
			next.sort_custom(func(a, b): return Brain.gap(_rect(tk), _rect(a)) < Brain.gap(_rect(tk), _rect(b)))
			tg = next[0]
		await _foe_attack(tk, x, tg)
		done += 1
		if not await _wait(BEAT * 0.8, "", key):
			return
	if done == 0 and at.kind == "melee" and _still("", key):
		# Too far: it Dashes, its action.
		mv.is_turn_of(net.table_token(id))
		mv.monster_turn["dash"] = int(mv.monster_turn.get("dash", 0)) + 1
		doing = "%s runs at %s" % [str(net.table_token(id).get("name", "?")), str(at.tg.get("name", "?"))]
		changed.emit()
		await _foe_walks(id, str(at.tg.id), int(at.reach), key)

func _can(tk: Dictionary, tg: Dictionary, far: int, ranged: bool) -> bool:
	var walls := Walls.sight_walls(mv.current(), "aim")
	var a := _rect(tk)
	var b := _rect(tg)
	return Brain.gap(a, b) <= far and Walls.sees(walls, a, b, true) if ranged else Walls.in_reach(walls, a, b, far)

# Who it goes for, and how: somebody it can get beside this turn, else a shot at the nearest it sees, else
# the nearest by the way it would walk. {tg, kind, reach (squares), run}
func _foe_way(id: String, melee: Array, ranged: Array) -> Dictionary:
	var tk: Dictionary = net.table_token(id)
	var tgs := _targets()
	if tk.is_empty() or tgs.is_empty():
		return {}
	var me := _rect(tk)
	var w := _world(tk, _party())
	w.walls = Walls.doors_open(w.walls) if mv.opens_doors(tk) else w.walls
	var list := tgs.map(func(p): return {"at": _rect(p), "hp": 20})
	mv.is_turn_of(tk)
	var steps: int = mv.squares_left(tk)
	var far := Brain.squares(me, Brain.LOOK, w)
	var reach := 1
	if melee.size():
		reach = maxi(1, melee.map(func(x): return int(x.reach)).min() / _feet())
		var near := {}
		for p in far:
			if int(far[p].d) <= steps:
				near[p] = far[p]
		var threats := _party().filter(func(p): return _up(p) and not mv._opp_reacted(net, p)).map(func(p): return {"at": _rect(p), "reach": 1})
		var go := Brain.spot(me, list, near, w, {"reach": reach, "threats": threats})
		if not go.is_empty():
			return {"tg": tgs[go.foe], "kind": "melee", "reach": reach}
	if ranged.size():
		var rs := maxi(1, int(ranged[0].range) / _feet())
		var see := range(tgs.size()).filter(func(i): return _can(tk, tgs[i], rs, true))
		see.sort_custom(func(a, b): return Brain.gap(me, list[a].at) < Brain.gap(me, list[b].at))
		if see.size():
			return {"tg": tgs[see[0]], "kind": "ranged", "reach": rs}
		var nr := Brain.nearer(me, list, far, steps, rs)
		if not nr.is_empty():
			return {"tg": tgs[nr.foe], "kind": "ranged", "reach": rs}
	var go2 := Brain.nearer(me, list, far, steps, reach)
	if go2.is_empty():
		return {}
	return {"tg": tgs[go2.foe], "kind": "melee", "reach": reach, "run": true}

# Its walk (ui/map_view.gd), again after each opportunity attack it drew. false: it's over, or its turn is.
func _foe_walks(id: String, to: String, reach: int, key: String) -> bool:
	for n in 6:
		var i: int = mv._token_index(id)
		var j: int = mv._token_index(to)
		if i < 0 or j < 0:
			return false
		var r: Dictionary = await mv.walk_into_reach(i, j, reach)
		if not is_inside_tree() or not _still("", key):
			return false
		if not (r.has("opp") or r.has("waiting")):
			return true
		doing = "%s leaves %s's reach" % [str(net.table_token(id).get("name", "?")), str(r.get("opp", r.get("waiting", "")))]
		changed.emit()
		while not mv._opp_wait.is_empty() and _still("", key):
			await get_tree().process_frame
		if not await _wait(BEAT, "", key):
			return false
		var tk: Dictionary = net.table_token(id)
		if tk.is_empty() or (tk.has("hp") and int(tk.hp) <= 0):
			return false
	return true

# One attack roll by the DM's card's own dice (ui/dm_card.gd), sent when it hits.
func _foe_attack(tk: Dictionary, x: Dictionary, tg: Dictionary) -> void:
	var DmCard = load("res://ui/dm_card.gd")
	var i: int = mv._token_index(str(tk.id))
	var j: int = mv._token_index(str(tg.id))
	if i < 0 or j < 0:
		return
	mv.aim(i, j)
	tk = mv._tokens()[i]
	var st: Dictionary = Monsters.of(tk)
	var state: Dictionary = DmCard._state(mv, tk)
	state["lines"] = DmCard._roll(st, x.a, mv, state, tk)
	var send: Dictionary = state.get("send", {})
	var hits: bool = not send.is_empty() and not send.get("miss", false)
	doing = "%s: %s at %s, %s" % [str(tk.name), str(x.a.name), str(tg.name), ("%d %s" % [int(send.dmg), str(send.type)]) if hits else "a miss"]
	changed.emit()
	if hits and str(send.get("to_dev", "")) != "":
		send["log_id"] = str(state.get("log_id", ""))
		var d := {"send": send}
		DmCard.send_parked(mv, tk, d)
		state["sent"] = d.get("sent", "")
		await _taken([str(state.sent)])
	await _wait(BEAT * 0.4)

# These hits (their ids in the history) are on the sheets they went to: the next swing sees who's still up.
# At most a few seconds (a real player's phone may ask them something first).
func _taken(ids: Array) -> void:
	var at := Time.get_ticks_msec()
	while Time.get_ticks_msec() - at < 6000 and is_inside_tree() and ids.any(func(i): return i != "" and not net.log_entry(i).is_empty() and not net.log_entry(i).has("taken")):
		await get_tree().process_frame

# Its breath when it's ready and takes in two of them (or the only one left): everyone in it saves.
func _breathe(id: String, st: Dictionary, key: String) -> bool:
	var e: Dictionary = Fight.entry(net.fight, id)
	var b := Brain.breath(st, e.get("spent", {}) if e.get("spent") is Dictionary else {})
	if b.is_empty():
		return false
	var DmCard = load("res://ui/dm_card.gd")
	var tk: Dictionary = net.table_token(id)
	var tgs := _targets()
	var got := Brain.breath_at(_rect(tk), tgs.map(func(p): return {"at": _rect(p)}), b.area, _feet(), mini(2, tgs.size()), Walls.sight_walls(mv.current(), "burst"))
	if got.is_empty() or tgs.is_empty():
		return false
	var i: int = mv._token_index(id)
	mv.aim(i, mv._token_index(str(tgs[got.on[0]].id)))
	tk = mv._tokens()[i]
	var state: Dictionary = DmCard._state(mv, tk)
	state["lines"] = DmCard._roll(st, b.a, mv, state, tk)
	net.fight_op({"op": "leg", "k": "spend", "id": id, "name": str(b.a.name), "n": Monsters.recharge_of(b.a)})
	# Everyone in it, those already down too ("each creature in that area").
	var A = load("res://core/area.gd")
	var toks: Array = mv._tokens()
	var hit: Array = A.in_area(toks, got.area, _feet(), func(x): return Monsters.squares(Monsters.token_size(x)), i).map(func(k): return toks[k])
	hit = hit.filter(func(x): return not Fight.entry(net.fight, str(x.get("id", ""))).is_empty() and not mv._is_monster(x) and not x.has("of") and Walls.sees(Walls.sight_walls(mv.current(), "burst"), _rect(tk), _rect(x), true))
	for x in hit:
		DmCard._ask(mv, tk, state, str(x.owner) if str(x.get("owner", "")) != "" else net.my_id())
	doing = "%s: %s on %s" % [str(tk.name), str(b.a.name), ", ".join(hit.map(func(x): return str(x.name)))]
	changed.emit()
	await _taken((state.get("asked", []) as Array).map(func(x): return str(x.id)))
	await _wait(BEAT * 1.5, "", key)
	return true

# ---------- the DM plays one of them (Me) ----------

# What her card offers now: [{id, text, why (greyed, and why)}].
func moves(who: String) -> Array:
	var seat = seats[who]
	var out := []
	if up() != who or not seat.is_my_turn():
		return out
	var st := Play.death_state(seat.ch)
	if st == "down":
		var did: bool = seat.my_turn().get("dsave") is Dictionary
		return [{"id": "dsave", "text": "Death save", "why": "Rolled this turn." if did else "", "main": not did}, {"id": "end", "text": "End turn", "why": "", "main": did}]
	if st != "":
		return [{"id": "end", "text": "End turn", "why": "", "main": true}]
	var n := 0
	var swings := int(Fight.turn_kit(seat.ch, sheet(who)).attacks)
	for x in _picks(who):
		var bonus_hit := int(x.a.toHit)
		var many := " · %d attacks" % swings if swings > 1 and str(x.a.kind) == "weapon" else ""
		out.append({"id": "a:" + str(x.a.name), "text": "%s %s%d" % [str(x.a.name), "+" if bonus_hit >= 0 else "−", absi(bonus_hit)], "sub": str(x.a.damage).get_slice(" ", 0) + many,
			"why": seat.act_block("attack", 0, x.a), "x": x, "icon": "ranged" if x.ranged and not x.melee else "melee", "lead": n == 0})
		n += 1
	for nm in ["Sacred Flame", "Magic Missile", "Healing Word", "Cure Wounds"]:
		var i := Ally.spell(seat.ch, nm)
		if i < 0:
			continue
		var bonus: bool = nm == "Healing Word"
		var why: String = seat.act_block("bonus" if bonus else "cast", 0, {"spell": seat.ch.spells[i]})
		out.append({"id": "s:" + nm, "text": nm, "sub": ("bonus · " if bonus else "") + ("cantrip" if nm == "Sacred Flame" else "level 1 slot"), "lead": nm == "Sacred Flame", "why": why if why != "" else ("" if Play.can_cast(seat.ch, i) else "No slots left."), "bonus": bonus})
	var bu := Ally.burst(seat.ch, sheet(who))
	if not bu.is_empty():
		out.append({"id": "burst", "text": str(bu.sp.name), "sub": "%d ft ball · level %d slot" % [int(bu.area.size), int(U.num(bu.sp.get("level")))], "why": seat.act_block("cast", 0, {"spell": seat.ch.spells[bu.i]})})
	if Fight.turn_kit(seat.ch, sheet(who)).cunning:
		out.append({"id": "disengage", "text": "Disengage", "sub": "bonus", "why": seat.act_block("bonus"), "bonus": true})
	for e in load("res://core/bonus.gd").options(seat.ch, sheet(who)):
		if str(e.name) == "Second Wind":
			out.append({"id": "wind", "text": "Second Wind", "sub": "bonus · " + str(e.roll), "why": seat.act_block("bonus") if e.ok else "No uses left.", "bonus": true})
	if Play.trackers(seat.ch).any(func(tr): return str(tr.name).begins_with("Action Surge") and int(tr.used) < int(tr.max)) and not seat.my_turn().get("surge", false):
		out.append({"id": "surge", "text": "Action Surge", "sub": "one more action", "why": ""})
	out.append({"id": "move", "text": "Move", "sub": "%d ft" % feet_left(who), "why": "" if feet_left(who) >= _feet() else "No movement left.", "lit": moving == who})
	out.append({"id": "dodge", "text": "Dodge", "why": seat.act_block("action")})
	out.append({"id": "dash", "text": "Dash", "why": seat.act_block("action")})
	out.append({"id": "end", "text": "End turn", "why": "", "main": true})
	return out

# The attacks her card shows: her best for how she fights first, then her best the other way, then the rest
# by their damage; four at most.
func _picks(who: String) -> Array:
	var list := Ally.attacks(sheet(who)).filter(func(x): return str(x.a.kind) != "unarmed")
	var far: bool = str(girl(who)["class"]) in ["Rogue", "Wizard"]
	var out := []
	for kind in (["ranged", "melee"] if far else ["melee", "ranged"]):
		var b := _best(who, kind)
		if not b.is_empty() and not out.any(func(x): return x.a.name == b.a.name) and str(b.a.kind) != "unarmed":
			out.append(b)
	list.sort_custom(func(a, b): return float(a.avg) > float(b.avg))
	for x in list:
		if out.size() < 4 and not out.any(func(y): return y.a.name == x.a.name):
			out.append(x)
	return out

# Who she's aimed at: her token's target, else the nearest foe. {} with none.
func target(who: String) -> Dictionary:
	var foes := _foes() if net.in_fight() and _map_ok() else []
	var me := token(who)
	for m in foes:
		if str(m.get("id", "")) == str(me.get("target", "")):
			return m
	foes.sort_custom(func(a, b): return Brain.gap(_rect(me), _rect(a)) < Brain.gap(_rect(me), _rect(b)))
	return foes[0] if foes.size() else {}

func feet_to(who: String, foe: Dictionary) -> int:
	return Brain.gap(_rect(token(who)), _rect(foe)) * _feet()

# The next foe, nearest first (a tap on her target).
func next_target(who: String) -> void:
	var me := token(who)
	var foes := _foes()
	foes.sort_custom(func(a, b): return Brain.gap(_rect(me), _rect(a)) < Brain.gap(_rect(me), _rect(b)) or (Brain.gap(_rect(me), _rect(a)) == Brain.gap(_rect(me), _rect(b)) and str(a.id) < str(b.id)))
	if foes.is_empty():
		return
	var at := foes.find(target(who))
	_aim(who, foes[(at + 1) % foes.size()])
	changed.emit()

# Whoever a heal goes to on Me: the one with the lowest share of their hit points.
func _neediest() -> Dictionary:
	var list := []
	for tk in _party():
		var x := _health(tk)
		if not x.is_empty():
			list.append(x)
	var j := Brain.hurt(list, 0.999)
	return list[j] if j >= 0 else {}

# A tap on her card. She walks into reach first when an attack needs it.
func act(who: String, id: String) -> void:
	if _busy or paused or up() != who:
		return
	if id == "move":
		moving = "" if moving == who else who
		changed.emit()
		return
	moving = ""
	_me_now = who
	_busy = true
	await _act(who, id, _key())
	_busy = false
	_me_now = ""
	if is_inside_tree():
		changed.emit()

func _act(who: String, id: String, key: String) -> void:
	var seat = seats[who]
	var foe := target(who)
	for m in moves(who):
		if m.id != id:
			continue
		if str(m.why) != "":
			_say(who, str(m.why))
			return
		if id.begins_with("a:"):
			if foe.is_empty():
				return
			var x: Dictionary = m.x
			if await _into_place(who, key, foe, x):
				await _hit(who, x, foe, key)
		elif id == "s:Sacred Flame":
			for sp in sheet(who).get("spells", []):
				if str(sp.name) == "Sacred Flame" and not foe.is_empty() and await _into_place(who, key, foe, {"melee": false, "ranged": true, "range": 60, "reach": 5}):
					_aim(who, foe)
					if Ally.cast(seat, Ally.spell(seat.ch, "Sacred Flame")) >= 0:
						var got := Ally.save_spell(seat, sp, foe)
						_sent += 1
						seat.send_attack(got.r)
						await _settled(who, key)
						_say(who, _landed(who, "Sacred Flame", foe, got))
		elif id == "s:Magic Missile":
			if not foe.is_empty() and await _into_place(who, key, foe, {"melee": false, "ranged": true, "range": 120, "reach": 5}):
				_missiles(who, foe)
		elif id in ["s:Healing Word", "s:Cure Wounds"]:
			await _heal_me(who, key, id.trim_prefix("s:"))
		elif id == "burst":
			var bu := Ally.burst(seat.ch, sheet(who))
			var friends := _party().filter(func(tk): return str(tk.get("owner", "")) != "test:" + who).map(func(tk): return _rect(tk))
			var foes := _foes()
			var at := Brain.burst(_rect(token(who)), foes.map(func(f): return {"at": _rect(f)}), friends, int(bu.area.size), int(bu.area.range), _feet(), 1, Walls.sight_walls(mv.current(), "burst"), Area.goes_round(bu.sp))
			if at.is_empty():
				_say(who, "%s: nowhere to put it without a friend in it" % str(bu.sp.name))
				return
			var on := foes.filter(func(f): return _ball(f, at.area))
			var lv := Ally.cast(seat, int(bu.i))
			if lv > 0:
				_sent += on.size()
				_say(who, Ally.send_burst(seat, bu.sp, bu.area, at.at, on, token(who), lv))
				await _settled(who, key)
		elif id == "wind":
			_say(who, "Second Wind, " + Ally.second_wind(seat, sheet(who)))
		elif id == "surge":
			Ally.surge(seat)
			_say(who, "Action Surge")
		elif id == "disengage":
			seat.turn_use("bonus", "Bonus: Disengage")
			_say(who, "Disengages")
		elif id == "dodge":
			seat.turn_use("action", "Dodge")
			_say(who, "Dodges")
		elif id == "dash":
			seat.turn_use("action", "Dash")
			_say(who, "Dashes: %d ft left" % feet_left(who))
		elif id == "dsave":
			_say(who, "death save: " + Ally.death_save(seat))
		elif id == "end":
			Ally.end_turn(seat)
		seat._saved()
		return

func _heal_me(who: String, key: String, nm: String) -> void:
	var tg := _neediest()
	if tg.is_empty():
		_say(who, "nobody is hurt")
		return
	var far := 1 if nm == "Cure Wounds" else 60 / _feet()
	var me := _rect(token(who))
	var at := _rect(tg.tk)
	if str(tg.dev) != "test:" + who and (Brain.gap(me, at) > far or not Walls.sees(Walls.sight_walls(mv.current(), "aim"), me, at, true)):
		var w := _world(token(who), _foes())
		var go := Brain.spot(me, [{"at": at, "hp": 0}], Brain.squares(me, feet_left(who) / _feet(), w), w, {"reach": far, "ranged": far > 1, "want": far, "threats": _threats(_foes())})
		if go.is_empty():
			_say(who, "%s is too far" % str(tg.name))
			return
		if not await _walk(who, go.path, key):
			return
	_healed(who, Ally.heal(seats[who], Ally.spell(seats[who].ch, nm), str(tg.dev), str(tg.name)))

# On Me: into reach of the one she's aimed at, when she isn't. false: too far this turn (said).
func _into_place(who: String, key: String, foe: Dictionary, x: Dictionary) -> bool:
	var me := _rect(token(who))
	var walls := Walls.sight_walls(mv.current(), "aim")
	var near := maxi(1, int(x.reach) / _feet())
	if x.melee and Walls.in_reach(walls, me, _rect(foe), near):
		return true
	var far := maxi(1, int(x.range) / _feet()) if x.ranged else 0
	if x.ranged and Brain.gap(me, _rect(foe)) <= far and Walls.sees(walls, me, _rect(foe), true):
		return true
	var w := _world(token(who), _foes())
	var sq := Brain.squares(me, feet_left(who) / _feet(), w)
	var go := Brain.spot(me, [{"at": _rect(foe), "hp": 0}], sq, w, {"reach": near if x.melee else far, "ranged": not x.melee, "want": near if x.melee else mini(far, 6), "threats": _threats(_foes())})
	if go.is_empty() and x.melee and x.ranged:
		go = Brain.spot(me, [{"at": _rect(foe), "hp": 0}], sq, w, {"reach": far, "ranged": true, "want": 1, "threats": _threats(_foes())})
	if go.is_empty():
		_say(who, "%s is too far (%d ft to go this turn)" % [str(foe.name), feet_left(who)])
		return false
	return await _walk(who, go.path, key)

# Move on her card was tapped: the next tap on the map is where she walks (ui/map_view.gd _up). true: taken.
var moving := ""

func tap(sq: Vector2i) -> bool:
	if moving == "" or up() != moving or auto.get(moving, false):
		moving = ""
		return false
	var tk := token(moving)
	moving = ""
	changed.emit()
	if sq != Vector2i(int(tk.c), int(tk.r)):
		drag(tk, sq)
	return true

# Whose squares the map shows in blue, as a player's on their turn, and how many feet: ["", 0] for nobody's.
func walk_shown() -> Array:
	var who := up()
	if who == "" or auto.get(who, false) or not _map_ok() or Play.death_state(seats[who].ch) != "":
		return ["", 0]
	return [str(token(who).get("id", "")), feet_left(who)]

# The DM dragged her token (ui/map_view.gd _drop). On her turn she walks there by the rules: her feet, the
# walls, the opportunity attacks. true: done here; false: an ordinary drag (before the fight, off her turn).
func drag(tk: Dictionary, to: Vector2i) -> bool:
	var who := seat_of(str(tk.get("owner", "")))
	if who != "":
		_come_along(tk, to)
	if who == "" or up() != who or auto.get(who, false):
		return false
	mv._canvas.queue_redraw()
	if _busy or paused or not seats[who].is_my_turn() or Play.death_state(seats[who].ch) != "":
		return true
	var sq := Brain.squares(_rect(tk), feet_left(who) / _feet(), _world(tk, _foes()))
	if not sq.has(to) or not sq[to].stop:
		mv.map_note("%s has %d ft left this turn." % [str(tk.name), feet_left(who)], Callable(), 3.5)
		return true
	_me_now = who
	_busy = true
	_drag_go(who, Brain.way(sq, to))
	return true

func _drag_go(who: String, path: Array) -> void:
	await _walk(who, path, _key())
	_busy = false
	_me_now = ""
	changed.emit()

# ---------- the report ----------

func _heard() -> void:
	changed.emit()

# Someone's in the fight now: a monster as it is before it does anything, one that joins later too (it
# came through a door, or the DM's "Into the fight"), to be put back when the test ends and for the same
# fight again (the review, 2026-12-23: it stayed dead, or where it had walked).
func _joined() -> void:
	if net == null or not net.in_fight() or net.host_rec().is_empty():
		return
	var rec: Dictionary = net.host_rec()
	var ids: Array = net.fight.get("list", []).map(func(e): return str(e.get("id", "")))
	keep(rec, ids)
	if str(_fight.get("id", "")) == str(net.fight.get("id", "")) and not _again.is_empty() and str(_again.file) == MP.map_file(rec):
		var had: Array = _again.tokens.map(func(x): return str(x.get("id", "")))
		for tk in rec.get("tokens", []):
			if tk is Dictionary and str(tk.get("id", "")) in ids and not str(tk.id) in had:
				_again.tokens.append(tk.duplicate(true))

# Concentration saves owed (half the damage, at least 10): rolled for her when she's on Auto, or while her
# sheet isn't open to ask (core/table_net.gd _tell_sheets).
func _conc_saves() -> void:
	for k in seats:
		var ch: Dictionary = seats[k].ch
		var due := Play.conc_due(ch)
		if due.is_empty() or (not auto.get(k, true) and get_tree().get_nodes_in_group("cc_sheets").any(func(sh): return is_same(sh.ch, ch))):
			continue
		var conc := Play.concentration(ch)
		var kept: bool = hp(k).now > 0
		var said := []
		for n in due if kept else []:
			var dc := int(Play.concentration_dc(ch, int(n)))
			var d := Play.roll_d20(ch, "save", "con", "", {"adv": Play.concentration_adv(ch)})
			var tot := int(d.d) + int(sheet(k).saves.con.total) - int(d.minus)
			kept = tot >= dc
			said.append("CON save %d vs DC %d" % [tot, dc])
			if not kept:
				break
		Play.conc_due_set(ch, [])
		if not kept:
			Play.end_concentration(ch)
		seats[k]._saved()
		_say(k, "%s: %s%s" % [conc, (", ".join(said) + ": ") if said.size() else "", "she keeps it" if kept else "it ends"])

# Four times a second: who went down and when, and the fight's start and end.
func _watch() -> void:
	if net == null or net.role != "host":
		return
	_find_map()
	var hp_now := {}
	for k in seats:
		var h := hp(k)
		hp_now[k] = [h.now, h.temp, h.state]
	if hp_now != _hp_was:
		_hp_was = hp_now
		changed.emit()
	_conc_saves()
	if net.in_fight():
		if str(_fight.get("id", "")) != str(net.fight.get("id", "")):
			_fight = {"id": str(net.fight.get("id", "")), "downs": [], "foes": {}, "start": {}}
			_mark = ""
			_hold = {}
			note = ""
			_brought = true
			_from_here()
			_fight["at"] = _middle(_foes())
			_remember()
			for k in seats:
				_fight.start[k] = {"hp": hp(k).now, "left": Ally.left(seats[k].ch)}
		_fight["round"] = int(net.fight.get("round", 0))
		for m in net.table_tokens():
			if m is Dictionary and mv != null and is_instance_valid(mv) and mv._is_monster(m) and not Fight.entry(net.fight, str(m.get("id", ""))).is_empty():
				_fight.foes[str(m.id)] = {"name": str(m.name), "down": m.has("hp") and int(m.hp) <= 0}
				_fell(str(m.id), _fight.foes[str(m.id)].down)
		for k in seats:
			if hp_now[k][2] != "" and not _fight.downs.any(func(d): return d.key == k and not d.up):
				_fight.downs.append({"key": k, "round": _fight.round, "up": false})
			elif hp_now[k][2] == "":
				for d in _fight.downs:
					if d.key == k:
						d["up"] = true
	elif not _fight.is_empty():
		var f := _fight
		_fight = {}
		if int(f.get("round", 0)) > 0:
			var r := report(f)
			reports.append(r)
			var how := "%d rounds, %d of %d foes still up, %d of the party went down" % [int(r.rounds), int(r.left), int(r.foes), r.girls.filter(func(g): return int(g.down) > 0).size()]
			if exploring():
				jot.line("THE FIGHT IS OVER: " + how)
				adv.fought(r, f.foes.keys(), f.get("at", Vector2i.ZERO))
			else:
				jot.finish(how)
				reported.emit(r)
			changed.emit()

# Where a fight is: the monster nearest the middle of them all.
func _middle(foes: Array) -> Vector2i:
	if foes.is_empty():
		return Vector2i.ZERO
	var sum := Vector2.ZERO
	for m in foes:
		sum += Vector2(int(m.c), int(m.r))
	var far := func(m) -> float: return Vector2(int(m.c), int(m.r)).distance_to(sum / foes.size())
	var best: Dictionary = foes.reduce(func(a, b): return a if far.call(a) <= far.call(b) else b)
	return Vector2i(int(best.c), int(best.r))

# Whether a monster of the test is dead now: cleared off the map after that, it still comes back at the end.
func _fell(id: String, down: bool) -> void:
	var was = net.host_rec().get("test_was")
	for x in was.get("tokens", []) if was is Dictionary else []:
		if str(x.get("id", "")) == id:
			if down:
				x["fell"] = true
			else:
				x.erase("fell")

# The DM went off the map and came back: a new one on the screen, and the cards on it again.
func _find_map() -> void:
	if mv != null and is_instance_valid(mv) and mv.is_inside_tree() and not mv.is_queued_for_deletion():
		if not is_instance_valid(bar):
			bar = load("res://ui/girls_bar.gd").put(mv, self)
		return
	for m in get_tree().get_nodes_in_group("cc_maps"):
		if m.is_visible_in_tree() and m.has_method("walk_into_reach") and not m.is_queued_for_deletion() and m._table_map(m.current()):
			mv = m
			bar = load("res://ui/girls_bar.gd").put(mv, self)
			mv._rebuild_bar()
			return

# A fight begins: the monsters as they are now, put back when the test ends, or for the same fight again.
func _remember() -> void:
	var rec: Dictionary = net.host_rec()
	var ids: Array = net.fight.get("list", []).map(func(e): return str(e.get("id", "")))
	keep(rec, ids)
	var toks: Array = rec.get("tokens", []).filter(func(tk): return tk is Dictionary and str(tk.get("id", "")) in ids)
	_again = {"file": MP.map_file(rec), "tokens": toks.duplicate(true), "ids": ids, "area": net.fight.get("area", {}) if net.fight.get("area") is Dictionary else {},
		"all": not net.fight.has("area") and rec.get("tokens", []).all(func(tk): return not (tk is Dictionary) or tk.has("of") or str(tk.get("id", "")) in ids)}

# A fight in short: {rounds, foes, left (foes still up), level, year, girls: [{key, name, class, hp, max, state,
# down (the round she first went down, 0: never), left: [slots and uses], spent: [what the fight took]}]}
func report(f: Dictionary) -> Dictionary:
	var out := {"rounds": int(f.get("round", 0)), "foes": f.foes.size(), "left": f.foes.values().filter(func(x): return not x.down).size(), "level": level, "year": year, "leader": leader, "girls": []}
	for g in GIRLS:
		var h := hp(str(g.key))
		var downs: Array = f.downs.filter(func(d): return d.key == g.key)
		var left := Ally.left(seats[g.key].ch)
		var spent := []
		var was: Array = f.start.get(g.key, {}).get("left", [])
		for i in mini(was.size(), left.size()):
			if int(left[i].left) < int(was[i].left):
				var n := int(was[i].left) - int(left[i].left)
				spent.append(("%d level %d slot%s" % [n, int(left[i].level), "" if n == 1 else "s"]) if left[i].k == "slot" else (str(left[i].name) if n == 1 else "%s ×%d" % [str(left[i].name), n]))
		out.girls.append({"key": g.key, "name": g.name, "class": g["class"], "hp": h.now, "max": h.max, "state": h.state,
			"down": int(downs[0].round) if downs.size() else 0, "left": left, "spent": spent})
	out["foe_names"] = f.foes.values().map(func(x): return str(x.name))
	return out

# A rest between two fights: everyone in full (a long one), or what a short one gives back.
func rest(long := true) -> void:
	for k in seats:
		rest_one(str(k), long)
	last.clear()
	changed.emit()

func rest_one(k: String, long: bool) -> void:
	var ch: Dictionary = seats[k].ch
	if long:
		Play.long_rest(ch)
		ch.state["damage"] = 0
		Play.set_death_saves(ch, 0, 0)
		for c in Play.conditions(ch).duplicate():
			Play.set_condition(ch, str(c.get("n", "")) if c is Dictionary else str(c), false)
		var i := Ally.spell(ch, "Mage Armor")
		if i >= 0 and Play.cast(ch, i) >= 0:
			load("res://core/item_play.gd").add_spell(ch, {"name": "Mage Armor", "level": 1, "by": "", "pick": "", "choose": "", "mod": 0, "conc": "", "from": "",
				"at": int(Time.get_unix_time_from_system()), "fight": "", "round": 0, "rounds": 0, "hours": 8.0})
	else:
		Play.short_rest(ch)
	seats[k]._saved()
