# The test party finds its own way through the DM's map (Explore on core/play_test.gd's strip; the user,
# 2026-12-22: "self playing Starcraft kind of thing … the dm gets a objective like kill this specific monster
# that is on the map somewhere … it's a good way for the DM to watch and then plan for what the real party may
# do, and the fix any level designs", and "the healer would want more cautious exploring"). They know only what
# they've seen (core/scout.gd), walk in a line behind the fighter, open doors, pick or force locked ones, and
# fight what they meet; between fights they heal and rest by the leader's way (core/party_style.gd). What it
# was like is the run's report, for whoever made the level. One step() at a time: play_test's _process calls
# the next while no fight is on, so Pause, the speed and Stop are its own.
extends RefCounted

const U := preload("res://core/util.gd")
const Walls := preload("res://core/walls.gd")
const Play := preload("res://core/play.gd")
const Brain := preload("res://core/brain.gd")
const Ally := preload("res://core/ally.gd")
const Fight := preload("res://core/fight.gd")
const Monsters := preload("res://core/monsters.gd")
const Checks := preload("res://core/checks.gd")
const Scout := preload("res://core/scout.gd")

const LINE := ["dorothy", "rose", "sophia", "blanche"]  # who walks behind whom
const TRIES := ["blanche", "dorothy", "rose", "blanche"]  # who has a go at a locked door
const NOTICE := 12  # squares: monsters this near to one that's been seen join its fight, when they see it

var pt
var scout: Scout
var on := false
var goal := {}  # {} to clear the map, or {id, name}: kill this one
var said := ""  # what they're doing, in words
var fights := []  # [{rounds, foes [names], left, downs [names], dead [names], hp (the party's share after it), at, place}]
var rests := []  # [{long, after (fights so far)}]
var locks := []  # locked doors they tried: [{at, place, dc, tries, ok, by}]
var alone := {}  # monsters left where they are, by id: nobody got to them
var _met := {}  # monsters they've fought, by id
var _spot := {}  # monsters seen from too far off for a fight, by id: they go and look
var _turn := ""  # the turn whose newcomers were looked for
var _steps := 0
var _was := 0  # how things stood at the last step, and for how many it's been the same
var _same := 0
var _first := Vector2i.ZERO  # where they set out

func _init(play) -> void:
	pt = play
	var g: Dictionary = pt.mv.current().get("grid", {})
	scout = Scout.new(int(g.get("across", 0)), int(g.get("down", 0)))

func start(what: Dictionary) -> void:
	goal = what
	on = true
	_first = _at(LINE[0])
	_say("They set out")

# ---------- who and where ----------

func _at(k: String) -> Vector2i:
	var tk: Dictionary = pt.token(k)
	return Vector2i(int(tk.get("c", 0)), int(tk.get("r", 0)))

# Those on their feet, in line.
func walkers() -> Array:
	return LINE.filter(func(k): return pt.seats.has(k) and pt.token(k).size() > 0 and pt.hp(k).state == "")

func _say(words: String) -> void:
	said = words
	pt.doing = words
	pt.changed.emit()

func _far() -> float:
	return float(Scout.SEES[Walls.place(pt.mv.current())])

func _walls() -> void:
	scout.walls(Walls.of(pt.mv.current()), Walls.nogo_of(pt.mv.current()))

# Every one of them looks round from where she stands.
func look() -> void:
	_walls()
	var sight := Walls.sight_walls(pt.mv.current())
	for k in walkers():
		scout.look(_at(k), sight, _far())

# The monsters somebody sees now, near enough for a fight, those left alone out of it.
func seen() -> Array:
	var walls := Walls.sight_walls(pt.mv.current())
	var near := int(Scout.MEETS[Walls.place(pt.mv.current())])
	var us := walkers().map(func(k): return pt._rect(pt.token(k)))
	var out := []
	for m in pt.hostiles():
		var id := str(m.get("id", ""))
		if alone.has(id) or not _known(m):
			continue
		var r: Rect2i = pt._rect(m)
		if us.any(func(u): return Brain.gap(u, r) <= near and Walls.sees(walls, u, r, true)):
			out.append(m)
		else:
			_spot[id] = true  # its square is one they've seen
	return out

func _known(m: Dictionary) -> bool:
	var r: Rect2i = pt._rect(m)
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			if scout.known.has(Vector2i(x, y)):
				return true
	return false

# A place in words: the room's name, or its encounter's, or its number.
func place(at: Vector2i) -> String:
	var rec: Dictionary = pt.mv.current()
	return room_name(rec, Walls.room_at(Walls.rooms_of(rec), Vector2(at) + Vector2(0.5, 0.5)))

static func room_name(rec: Dictionary, i: int) -> String:
	if i < 0:
		return ""
	var rm: Dictionary = Walls.rooms_of(rec)[i]
	if str(U.orv(rm.get("name"), "")) != "":
		return str(rm.name)
	for e in rec.get("encounters", []) if rec.get("encounters") is Array else []:
		if e is Dictionary and str(e.get("room", "")) != "" and str(e.get("room", "")) == str(rm.get("id", "")) and str(e.get("name", "")) != "":
			return str(e.name)
	return "Room %d" % (i + 1)

# ---------- a step: one thing they do ----------

func step() -> void:
	if walkers().is_empty():
		finish("lost")
		return
	if not goal.is_empty() and _dead(str(goal.id)):
		finish("met")
		return
	look()
	# Nothing new three times over, whatever the reason: that's the end of it.
	var now := hash([walkers().map(func(k): return _at(k)), scout.known.size(), Walls.of(pt.mv.current()), fights.size(), alone.size(), scout.stuck.size(), LINE.map(func(k): return [pt.hp(k), _dice(k), _slots(k)] if pt.seats.has(k) else [])])
	_same = _same + 1 if now == _was else 0
	_was = now
	if _same >= 3:
		finish("done")
		return
	var foes := seen()
	if foes.size():
		await _meet(foes)
		return
	if await _tend():
		return
	var st: Dictionary = pt.style()
	var front: String = walkers()[0]
	var others: Array = pt.mv._tokens().filter(_in_the_way).map(func(x): return pt._rect(x))
	var foe_rects: Array = pt.hostiles().filter(func(m): return _known(m)).map(func(m): return pt._rect(m))
	var go := scout.next(_at(front), others, foe_rects, st)
	# A monster seen from far off: straight at it when the fighter leads, else once there's nothing nearer to look
	# at, and before a locked door.
	if str(st.hold) == "never" or go.is_empty() or int(go.kind) == Scout.LOCK:
		var to := _to_spotted(front)
		if to.size():
			go = to
	if go.is_empty():
		finish("done")
		return
	if go.path.size() > 0:
		_say(_going(go, front))
	if not await _line(go):
		return
	if int(go.kind) != Scout.FREE:
		await _door(int(go.door), front)

# Somebody else's token nobody can stop on: a player's, an NPC's, a monster's that isn't dead.
func _in_the_way(x) -> bool:
	if not (x is Dictionary) or x.has("of") or pt.seat_of(str(x.get("owner", ""))) != "" or pt.mv._bench().has(pt.mv._token_index(str(x.get("id", "")))):
		return false
	return not (pt.mv._is_monster(x) and x.has("hp") and int(x.hp) <= 0)

# The way to the nearest monster they've seen and not fought.
func _to_spotted(front: String) -> Dictionary:
	var best := {}
	for m in pt.hostiles():
		var id := str(m.id)
		if not _spot.has(id) or alone.has(id) or _met.has(id) or not _known(m):
			continue
		var go := scout.way_to(_at(front), pt._rect(m))
		if go.is_empty():
			continue  # no way they know of yet
		if go.path.is_empty() and int(go.kind) == Scout.FREE:
			alone[id] = true  # beside it, and still nobody sees it
		elif best.is_empty() or go.path.size() < best.path.size():
			best = go
			best["foe"] = str(m.name)
	return best

func _going(go: Dictionary, front: String) -> String:
	var who := str(pt.girl(front).name)
	if go.has("foe"):
		return "%s leads them to %s" % [who, str(go.foe)]
	if int(go.kind) == Scout.DOOR:
		return "%s leads them to a door" % who
	if int(go.kind) == Scout.LOCK:
		return "%s leads them to the locked door" % who
	return "%s leads them on" % who

func _dead(id: String) -> bool:
	var tk: Dictionary = pt.net.table_token(id)
	return tk.is_empty() or (tk.has("hp") and int(tk.hp) <= 0)

# Whether they go on: Stop, a fight, another map on the screen.
func _goes() -> bool:
	return on and pt.is_inside_tree() and pt.net != null and not pt.net.in_fight() and pt._map_ok()

# The front one along the path, the others after her, each to where the one before her stood. true: she's there.
func _line(go: Dictionary) -> bool:
	var path: Array = go.path
	for i in path.size():
		var line := walkers()
		if line.is_empty() or not _goes():
			break
		var was := line.map(func(k): return _at(k))
		if Brain.gap(Rect2i(was[0], Vector2i.ONE), Rect2i(path[i], Vector2i.ONE)) > 1:
			break  # the DM moved her meanwhile
		var walls := Walls.of(pt.mv.current())
		pt._open_doors(line[0], was[0], path[i])
		_put(line[0], path[i])
		for n in range(1, line.size()):
			_follow(line[n], was[n - 1], walls)
		_steps += 1
		look()
		pt.mv._canvas.queue_redraw()
		pt.mv.mark_3d_dirty()
		if _steps % 5 == 0:
			pt.net.tokens_changed(pt.mv.current())  # the players' screens; the map's file when they stop
		pt.mv.follow(pt.token(line[0]), pt.room_below())
		if not await pt._wait(pt.STEP) or not _goes():
			break
		if seen().size():
			_settle()
			return false
		if int(go.kind) == Scout.FREE and not go.has("foe") and i < path.size() - 1 and not scout.edge_of_known(go.to):
			break  # she has seen from here what she was going to look at
	_settle()
	return _goes() and walkers().size() > 0 and _at(walkers()[0]) == go.to

func _put(k: String, to: Vector2i) -> void:
	var tk: Dictionary = pt.token(k)
	tk.c = to.x
	tk.r = to.y

func _follow(k: String, to: Vector2i, walls: Array) -> void:
	var at := _at(k)
	var far := Brain.gap(Rect2i(at, Vector2i.ONE), Rect2i(to, Vector2i.ONE))
	if far == 0:
		return
	if far == 1 and not Walls.blocks(walls, at, to):
		_put(k, to)
		return
	var w: Dictionary = pt._world(pt.token(k), [])
	var sq := Brain.squares(Rect2i(at, Vector2i.ONE), mini(far + 8, 40), w)
	var way := Brain.way(sq, to)
	if way.size():
		var next: Vector2i = way[mini(1, way.size() - 1)]  # she catches up: two squares a step
		pt._open_doors(k, at, way[0])
		_put(k, next)

# They stop: nobody on somebody else's square.
func _settle() -> void:
	var taken := {}
	for k in walkers():
		var at := _at(k)
		if taken.has(at):
			var w: Dictionary = pt._world(pt.token(k), [])
			var sq := Brain.squares(Rect2i(at, Vector2i.ONE), 6, w)
			for p in sq:
				if sq[p].stop and not taken.has(p) and p != at:
					_put(k, p)
					at = p
					break
		taken[at] = true
	pt.mv._changed()
	pt.mv._canvas.queue_redraw()

# ---------- doors ----------

func _door(k: int, front: String) -> void:
	var walls: Array = Walls.of(pt.mv.current())
	if k < 0 or k >= walls.size() or not Walls.shut(walls[k]):
		return
	if not Walls.locked(walls[k]):
		Checks.apply(walls[k], "open")
		pt.mv.walls_saved()
		_say("%s opens the door" % str(pt.girl(front).name))
		look()
		await pt._wait(pt.BEAT * 0.5)
		return
	var w: Dictionary = walls[k]
	var mid := (Walls.a_of(w) + Walls.b_of(w)) / 2.0
	var got := {"at": [mid.x, mid.y], "place": place(_at(front)), "dc": 0, "tries": 0, "ok": false, "by": ""}
	for who in TRIES:
		if not _goes():
			return
		if not who in walkers():
			continue
		got.tries += 1
		got.ok = await pt._try_lock(who, k)
		got.dc = pt.lock_dc
		got.by = str(pt.girl(who).name)
		_say(str(pt.doing))
		await pt._wait(pt.BEAT)
		if got.ok:
			break
	if not got.ok:
		scout.stuck[Scout.door_key(w)] = true
		_say("The door stays locked: they go on without it")
	locks.append(got)

# ---------- a fight ----------

# They see monsters: the fight starts with those, and whoever's with them (the same closed-in place, or near and
# in sight of one of them). Nobody else on the map is in it.
func _meet(foes: Array) -> void:
	var ids := {}
	for m in foes:
		ids[str(m.id)] = true
	var walls := Walls.of(pt.mv.current())
	var rooms := foes.map(func(m): return Walls.region(walls, Vector2i(int(m.c), int(m.r)), scout.cols, scout.rows))
	for m in pt.hostiles():
		if ids.has(str(m.id)) or alone.has(str(m.id)):
			continue
		var r: Rect2i = pt._rect(m)
		for i in foes.size():
			if (rooms[i] as Dictionary).has(r.position) or (Brain.gap(r, pt._rect(foes[i])) <= NOTICE and Walls.sees(walls, r, pt._rect(foes[i]))):
				ids[str(m.id)] = true
				break
	var names := foes.map(func(m): return str(m.name))
	_say("They see " + (names[0] if names.size() == 1 else "%s and %d more" % [names[0], names.size() - 1]))
	pt.mv.bring_in([pt.token(walkers()[0])] + foes.slice(0, 4))
	if not await pt._wait(pt.BEAT) or not _goes():
		return
	for k in LINE:
		if pt.token(k).size() and pt.hp(k).state != "dead":
			ids[str(pt.token(k).id)] = true
	var out: Array = pt.mv._tokens().filter(func(x): return x is Dictionary and str(x.get("id", "")) != "" and not x.has("of") and not ids.has(str(x.id))).map(func(x): return str(x.id))
	_turn = ""
	pt.mv._start_fight(ids.keys(), {}, out)

# While it's on, once a turn: a monster that comes into view (a door opened, they ran on) joins.
func newcomers() -> void:
	var key: String = pt._key()
	if key == _turn or int(pt.net.fight.get("round", 0)) <= 0:
		return
	_turn = key
	look()
	for m in seen():
		if Fight.entry(pt.net.fight, str(m.id)).is_empty():
			pt.net.fight_op({"op": "join", "id": str(m.id)}, pt.mv._fight_tokens())

# A fight of theirs is over (play_test's report of it; ids: the monsters in it).
func fought(r: Dictionary, ids: Array, at: Vector2i) -> void:
	for id in ids:
		_met[str(id)] = true
		if not _dead(str(id)):
			alone[str(id)] = true  # nobody could get to it, or the DM stopped the fight: they don't start on it again
	var hp := 0.0
	var top := 0.0
	for g in r.girls:
		hp += float(g.hp)
		top += float(g.max)
	fights.append({"rounds": int(r.rounds), "foes": r.foe_names, "left": int(r.left), "hp": hp / maxf(1.0, top), "at": [at.x, at.y], "place": place(at),
		"downs": r.girls.filter(func(g): return int(g.down) > 0).map(func(g): return str(g.name)), "dead": r.girls.filter(func(g): return str(g.state) == "dead").map(func(g): return str(g.name))})

# ---------- between fights ----------

# The wounded first, then a rest by the leader's way. true: something was done.
func _tend() -> bool:
	var st: Dictionary = pt.style()
	for k in LINE:
		if pt.seats.has(k) and pt.hp(k).state in ["down", "stable"]:
			await _wake(k)
			return true
	var alive := walkers()
	if alive.any(func(k): return pt._share(k) < float(st.rest)):
		if alive.any(func(k): return pt._share(k) < float(st.rest) and _dice(k) > 0):
			await _rest(false)
		else:
			await _rest(true)
		return true
	if alive.any(func(k): return _slots(k) < float(st.long)):
		await _rest(true)
		return true
	return false

# Someone at 0 HP: a healing spell when there's a slot left, else they see to her and rest.
func _wake(k: String) -> void:
	var nm := str(pt.girl(k).name)
	if "rose" in walkers():
		for sp in ["Cure Wounds", "Healing Word"]:
			var i := Ally.spell(pt.seats.rose.ch, sp)
			if i < 0 or not Play.can_cast(pt.seats.rose.ch, i):
				continue
			var got := Ally.heal(pt.seats.rose, i, "test:" + k, nm)
			if got.is_empty():
				continue
			_say("Rose: " + str(got.line))
			await pt._wait(pt.BEAT)
			var at := Time.get_ticks_msec()  # her own device hears of it a frame or two later
			while pt.is_inside_tree() and pt.hp(k).state != "" and Time.get_ticks_msec() - at < 3000:
				await pt.get_tree().process_frame
			if pt.hp(k).state == "":
				return
	Play.set_death_saves(pt.seats[k].ch, 3, 0)  # they have the time to see to her
	pt.seats[k]._saved()
	_say("They bandage %s" % nm)
	await pt._wait(pt.BEAT)
	await _rest(false)

func _dice(k: String) -> int:
	return Play.hit_dice(pt.seats[k].ch).reduce(func(n, d): return n + int(d.left), 0)

# The share of her spell slots left, by their levels; 1 for one without any.
func _slots(k: String) -> float:
	var left := 0
	var top := 0
	for x in Ally.left(pt.seats[k].ch):
		if str(x.k) == "slot":
			left += int(x.left) * int(x.level)
			top += int(x.max) * int(x.level)
	return float(left) / top if top > 0 else 1.0

func _rest(long: bool) -> void:
	var line := "A long rest: hit points and spells are back"
	if long:
		for k in LINE:
			if pt.seats.has(k) and pt.hp(k).state != "dead":
				pt.rest_one(k, true)
	else:
		var gave := []
		for k in LINE:
			if not pt.seats.has(k) or pt.hp(k).state == "dead":
				continue
			var got := short_rest(pt.seats[k].ch, float(pt.style().rest))
			pt.seats[k]._saved()
			if int(got.n) > 0:
				gave.append("%s +%d" % [str(pt.girl(k).name), int(got.hp)])
		line = "A short rest" + (": " + ", ".join(gave) if gave.size() else "")
	rests.append({"long": long, "after": fights.size()})
	pt.last.clear()
	_say(line)
	await pt._wait(pt.BEAT * 2.0)

# An hour's rest by the rules: up with 1 HP if she was stable, then hit dice while a whole one is worth it, or
# until she has this share of her hit points. {n, hp}: the dice, and what they gave.
static func short_rest(ch: Dictionary, share := 0.0) -> Dictionary:
	if Play.death_state(ch) != "":
		Play.heal(ch, 1)
	Play.short_rest(ch)
	var out := {"n": 0, "hp": 0}
	var top := int(load("res://core/engine.gd").compute(ch).hitPoints.max)
	while true:
		var dice := Play.hit_dice(ch).filter(func(d): return int(d.left) > 0)
		var lost := int(U.num(U.dg(ch, "state").get("damage")))
		if dice.is_empty() or lost <= 0 or (lost < int(dice[0].die) / 2 + 1 and top - lost >= top * share):
			break
		Play.spend_hit_dice(ch, int(dice[0].die), 1)
		var n := Play.hit_die_hp(ch, randi_range(1, int(dice[0].die)), int(dice[0].die))
		Play.heal(ch, n)
		out.n += 1
		out.hp += mini(n, lost)
	return out

# ---------- the end ----------

# how: "done" (nothing left to look at), "met" (the one to kill is dead), "lost" (nobody's on her feet) or "stopped".
func finish(how: String) -> void:
	if not on:
		return
	on = false
	said = ""
	var r := report(how)
	pt.runs.append(r)
	pt.explored.emit(r)
	pt.changed.emit()

func report(how: String) -> Dictionary:
	var rec: Dictionary = pt.mv.current()
	var rooms := Walls.rooms_of(rec)
	var been := {}  # stood in, or most of it seen
	for i in rooms.size():
		var box := Rect2i(0, 0, scout.cols, scout.rows)
		var n := 0
		var got := 0
		var pts := Walls.pts_of(rooms[i])
		if pts.size():
			var lo := pts[0]
			var hi := pts[0]
			for p in pts:
				lo = lo.min(p)
				hi = hi.max(p)
			box = box.intersection(Rect2i(Vector2i(lo.floor()), Vector2i(hi.ceil() - lo.floor())))
		for y in range(box.position.y, box.end.y):
			for x in range(box.position.x, box.end.x):
				if Walls.in_room(rooms[i], Vector2(x + 0.5, y + 0.5)):
					n += 1
					got += 1 if scout.known.has(Vector2i(x, y)) else 0
					if scout.stood.has(Vector2i(x, y)):
						been[i] = true
		if n > 0 and got * 2 >= n:
			been[i] = true
	var missed := []
	for i in rooms.size():
		if not been.has(i):
			var mid := Walls.middle(Walls.pts_of(rooms[i]), Walls.holes_of(rooms[i]))
			missed.append({"name": room_name(rec, i), "at": [mid.x, mid.y]})
	var secrets := []
	for w in Walls.of(rec):
		if w is Dictionary and str(w.get("k", "")) == "door" and Scout.secret(w):
			var mid := (Walls.a_of(w) + Walls.b_of(w)) / 2.0
			secrets.append({"at": [mid.x, mid.y], "place": place(Vector2i(mid))})
	var never: Array = pt.hostiles().filter(func(m): return not _met.has(str(m.id))).map(func(m): return {"name": str(m.name), "at": [int(m.c) + 0.5, int(m.r) + 0.5], "seen": _spot.has(str(m.id))})
	var left: Array = pt.hostiles().filter(func(m): return _met.has(str(m.id))).map(func(m): return {"name": str(m.name), "at": [int(m.c) + 0.5, int(m.r) + 0.5]})
	_walls()
	return {"how": how, "goal": goal.duplicate(), "leader": pt.leader, "level": pt.level, "year": pt.year, "fights": fights.duplicate(true), "rests": rests.duplicate(true), "locks": locks.duplicate(true),
		"rooms": rooms.size(), "been": been.size(), "missed": missed, "secrets": secrets, "never": never, "left": left, "share": scout.share(_first, Walls.of(rec)),
		"dead": LINE.filter(func(k): return pt.seats.has(k) and pt.hp(k).state == "dead").map(func(k): return str(pt.girl(k).name))}

# The hardest of its fights: whoever died, went down, or the least hit points left after it; -1 with none.
static func hardest(r: Dictionary) -> int:
	var best := -1
	var most := 0.0
	for i in r.fights.size():
		var f: Dictionary = r.fights[i]
		var v: float = f.dead.size() * 100.0 + f.downs.size() * 10.0 + (1.0 - float(f.hp)) + 0.001
		if v > most:
			most = v
			best = i
	return best
