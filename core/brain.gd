# Auto's choices in a fight, for the test party (core/play_test.gd) and for the monsters on Auto: who to
# attack, where to stand, who to heal, which of its attacks a stat block's turn makes. Basic on purpose
# (the user, 2026-12-15: "basic attacks and pathfinding on purpose") and with no screen or table in it, so
# a friendly NPC can use the same code later. A place is a creature's rect in squares (Rect2i).
extends RefCounted

const Walls := preload("res://core/walls.gd")
const Monsters := preload("res://core/monsters.gd")
const Area := preload("res://core/area.gd")

const HEAL_AT := 0.4  # "healer will heal any party member that is at 40% or less hp" (the user, 2026-12-22)
const LOOK := 60  # squares a search goes at most, so a huge map stays quick

# Squares between two rects' edges: 0 on each other, 1 side by side (ui/target_pick.gd gap).
static func gap(a: Rect2i, b: Rect2i) -> int:
	var dx := maxi(0, maxi(b.position.x - (a.end.x - 1), a.position.x - (b.end.x - 1)))
	var dy := maxi(0, maxi(b.position.y - (a.end.y - 1), a.position.y - (b.end.y - 1)))
	return maxi(dx, dy)

# ---------- walking ----------

# Where a creature can go: {square: {d (steps), from (the square before), stop (it may stop there)}}. It
# goes through its friends' squares, never a foe's, a wall, a shut door or a no-go square, and stops on
# nobody (the rules core/fight.gd approach uses for the monsters).
# w: {walls, nogo, cols, rows, foes: [rect…], others: [rect…]} (others: everyone but itself).
static func squares(at: Rect2i, steps: int, w: Dictionary) -> Dictionary:
	var n := at.size.x
	var from := at.position
	var cols := int(w.get("cols", 0))
	var rows := int(w.get("rows", 0))
	var walls: Array = w.get("walls", [])
	var by := Walls.by_square(walls, cols, rows)
	var nogo: Dictionary = w.get("nogo", {})
	var foes: Array = w.get("foes", [])
	var others: Array = w.get("others", [])
	var out := {from: {"d": 0, "from": from, "stop": true}}
	var q := [from]
	var head := 0
	while head < q.size():
		var here: Vector2i = q[head]
		head += 1
		var d := int(out[here].d)
		if d >= mini(steps, LOOK):
			continue
		# Straight steps first, so a path of the same length goes straight.
		for s in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1)]:
			var nx: Vector2i = here + s
			if out.has(nx) or nx.x < 0 or nx.y < 0 or (cols > 0 and nx.x + n > cols) or (rows > 0 and nx.y + n > rows):
				continue
			var r := Rect2i(nx, at.size)
			if foes.any(func(o): return r.intersects(o)) or Walls.blocks_by(by, here, nx, n) or Walls.nogo_hits(nogo, nx, n):
				continue
			out[nx] = {"d": d + 1, "from": here, "stop": not others.any(func(o): return r.intersects(o))}
			q.append(nx)
	return out

# The way to a square of squares(): [Vector2i…], each one stepped onto.
static func way(sq: Dictionary, to: Vector2i) -> Array:
	var out := []
	var at := to
	while sq.has(at) and sq[at].from != at:
		out.push_front(at)
		at = sq[at].from
	return out

# How many of the threats' reaches a walk leaves (each: {at: rect, reach: squares}): an opportunity attack.
static func provokes(from: Rect2i, path: Array, threats: Array) -> int:
	var n := 0
	for th in threats:
		var was := from
		for p in path:
			var now := Rect2i(p, from.size)
			if gap(was, th.at) <= int(th.reach) and gap(now, th.at) > int(th.reach):
				n += 1
				break
			was = now
	return n

# ---------- who to attack, and from where ----------

# The best square to attack from, and at whom: {to, path, foe (its index), sees: true} or {} when nobody can
# be attacked this turn. foes: [{at: rect, hp, …}] living ones. o: {reach (squares it attacks from), ranged,
# want (squares it likes to keep between: a bow's 6), threats (provokes), sneak: [the friends' rects] (a foe
# beside one of them is worth more: Sneak Attack), free (leaving a reach costs nothing: Disengage), near (what
# somebody beside it costs a ranged one: 40, about its disadvantage)}.
static func spot(at: Rect2i, foes: Array, sq: Dictionary, w: Dictionary, o: Dictionary) -> Dictionary:
	var best := {}
	var best_v := -INF
	var reach := int(o.get("reach", 1))
	var ranged: bool = o.get("ranged", false)
	var want := int(o.get("want", reach))
	var threats: Array = o.get("threats", [])
	var walls: Array = w.get("walls", [])
	for i in foes.size():
		var f: Dictionary = foes[i]
		var worth := 0.0
		if o.get("sneak") is Array and (o.sneak as Array).any(func(r): return gap(r, f.at) <= 1):
			worth += 30.0
		worth -= minf(20.0, float(f.get("hp", 20)) * 0.25)  # finish the hurt one, when the rest is the same
		for p in sq:
			if not sq[p].stop:
				continue
			var here := Rect2i(p, at.size)
			var g := gap(here, f.at)
			if g > reach or g < 1:
				continue
			var v := worth - float(sq[p].d) * 1.5
			if ranged:
				v -= absf(g - want) * 1.0 if g < want else (g - want) * 0.5
				if threats.any(func(th): return gap(here, th.at) <= 1):
					v -= float(o.get("near", 40))  # someone beside it: disadvantage on a ranged attack (not on a save)
			else:
				v -= 0.6 * _off_line(here, f.at)
			if v <= best_v:
				continue
			# The costly questions last: can it attack from there, and what does the way there cost?
			if ranged:
				if not Walls.sees(walls, here, f.at, true):
					continue
			elif not Walls.in_reach(walls, here, f.at, reach):
				continue
			if not o.get("free", false) and sq[p].d > 0:
				v -= 45.0 * provokes(at, way(sq, p), threats)
				if v <= best_v:
					continue
			best_v = v
			best = {"to": p, "foe": i}
	if not best.is_empty():
		best["path"] = way(sq, best.to)
	return best

# How far a square is from standing straight beside: a walk ends facing its foe, not at its corner.
static func _off_line(a: Rect2i, b: Rect2i) -> float:
	var d := (Vector2(a.position) + Vector2(a.size) / 2.0 - Vector2(b.position) - Vector2(b.size) / 2.0).abs()
	return minf(d.x, d.y)

# Nobody to attack from anywhere it can get to: the square that brings it nearest to one, by the way it
# would walk (sq reaches further than it can go this turn; steps: how far it can). {to, path, foe} or {}.
static func nearer(at: Rect2i, foes: Array, sq: Dictionary, steps: int, reach := 1) -> Dictionary:
	var goal := {}
	for i in foes.size():
		for p in sq:
			if gap(Rect2i(p, at.size), foes[i].at) > reach:
				continue
			if goal.is_empty() or int(sq[p].d) < int(goal.d):
				goal = {"p": p, "d": int(sq[p].d), "foe": i}
	if goal.is_empty():
		# No way there at all (a shut door, a river): as near as it can stand.
		for i in foes.size():
			for p in sq:
				var g := gap(Rect2i(p, at.size), foes[i].at)
				if sq[p].stop and int(sq[p].d) <= steps and (goal.is_empty() or g < int(goal.g) or (g == int(goal.g) and int(sq[p].d) < int(goal.d))):
					goal = {"p": p, "d": int(sq[p].d), "g": g, "foe": i}
		return {} if goal.is_empty() or goal.p == at.position else {"to": goal.p, "path": way(sq, goal.p), "foe": goal.foe}
	var path := way(sq, goal.p).slice(0, steps)
	while path.size() and not sq[path[-1]].stop:
		path.pop_back()
	return {} if path.is_empty() else {"to": path[-1], "path": path, "foe": goal.foe}

# ---------- healing ----------

# Who needs a heal most: of [{hp, max, dead, …}], down at 0 HP first, then the lowest share at 40% or less.
# Its index, or -1.
static func hurt(party: Array, share := HEAL_AT) -> int:
	var best := -1
	var low := share + 0.0001
	for i in party.size():
		var x: Dictionary = party[i]
		if x.get("dead", false) or int(x.get("max", 0)) <= 0:
			continue
		var s := float(x.get("hp", 0)) / float(x.max)
		if s < low or (best < 0 and s <= low):
			low = s
			best = i
	return best

# ---------- areas ----------

# Where a round area does most: {at (a grid corner), foes: n} over the most foes with no friend in it, or {}
# under `least` foes. feet: its radius; range_ft from `me`; sq_ft: a square's feet.
static func burst(me: Rect2i, foes: Array, friends: Array, feet: int, range_ft: int, sq_ft: int, least := 3, walls: Array = []) -> Dictionary:
	var best := {}
	var tried := {}
	var in_it := func(at: Vector2, r: Rect2i) -> bool:
		for x in r.size.x:
			for y in r.size.y:
				if Area.square_in_sphere(r.position.x + x, r.position.y + y, at, feet, sq_ft):
					return true
		return false
	var rad := maxi(1, feet / maxi(1, sq_ft))
	for f in foes:
		for dx in range(-rad, rad + 1):
			for dy in range(-rad, rad + 1):
				var c: Vector2i = f.at.position + Vector2i(dx, dy)
				if tried.has(c):
					continue
				tried[c] = true
				var at := Vector2(c)
				if at.distance_to(Vector2(me.position) + Vector2(me.size) / 2.0) * sq_ft > range_ft:
					continue
				if in_it.call(at, me) or friends.any(func(r): return in_it.call(at, r)):
					continue
				var n := foes.filter(func(x): return in_it.call(at, x.at)).size()
				if n < least or n <= int(best.get("foes", 0)):
					continue
				if not Walls.sees(walls, me, Rect2i(c, Vector2i.ONE), true):
					continue
				best = {"at": at, "foes": n}
	return best

# ---------- a stat block's turn ----------

# The attack rolls it can make: its actions with a to-hit, as {a (the action), melee, ranged, reach (feet),
# range (feet, its normal one), avg (its damage)}.
static func attacks_of(st: Dictionary) -> Array:
	var out := []
	for a in st.get("actions", []):
		if not (a is Dictionary) or not a.has("hit") or not (a.get("dmg") is Array) or (a.dmg as Array).is_empty():
			continue
		if Monsters.recharge_of(a) > 0 or a.has("usage"):
			continue
		var d := str(a.get("desc", ""))
		var head := d.substr(0, 60)
		var re := RegEx.create_from_string("reach (\\d+)").search(d)
		var rg := RegEx.create_from_string("range (\\d+)").search(d)
		var melee: bool = head.contains("Melee") or (re != null and not head.contains("Ranged"))
		var ranged: bool = rg != null and (head.contains("Ranged") or head.contains("or Ranged"))
		if not melee and not ranged:
			melee = true
		out.append({"a": a, "melee": melee, "ranged": ranged, "reach": int(re.get_string(1)) if re != null else 5,
			"range": int(rg.get_string(1)) if rg != null else 0, "avg": average(a.dmg)})
	return out

# The average of damage dice: [{dice: "2d6+3"}…].
static func average(dmg: Array) -> float:
	var n := 0.0
	for d in dmg:
		var m := RegEx.create_from_string("(\\d+)d(\\d+)\\s*([+-]\\s*\\d+)?").search(str(d.get("dice", "")).replace("−", "-"))
		if m != null:
			n += int(m.get_string(1)) * (int(m.get_string(2)) + 1) / 2.0 + int(m.get_string(3).replace(" ", ""))
		else:
			n += float(str(d.get("dice", "0")))
	return n

# The attacks of its turn in order, of one kind ("melee" or "ranged"): those its Multiattack names, as often
# as it says ("one with its bite and two with its claws", "two Claw attacks and one Tail attack"), else its
# best one, as many times as Multiattack counts. Each: one of attacks_of's.
static func turn_attacks(st: Dictionary, kind: String) -> Array:
	var can := attacks_of(st).filter(func(x): return x[kind])
	if can.is_empty():
		return []
	var top: Dictionary = can[0]
	for x in can:
		if float(x.avg) > float(top.avg):
			top = x
	var many := maxi(1, Monsters.attacks_per_turn(st))
	var desc := ""
	for a in st.get("actions", []):
		if a is Dictionary and str(a.get("name", "")).to_lower() == "multiattack":
			desc = str(a.get("desc", "")).to_lower()
	desc = RegEx.create_from_string("(replace|in place of) (one|two)[^.]*").sub(desc, "", true)
	if desc == "" or desc.contains("in any combination"):
		return _times(top, many)
	var best := []
	# "or it makes two hurl flame attacks", "Or the captain makes two ranged attacks": one way or the other.
	for part in RegEx.create_from_string("(?:[.,]\\s*|\\s)or (?:it |the [\\w' ]+? )?makes ").sub(desc, "|", true).split("|"):
		var got := []
		for x in can:
			var nm := RegEx.create_from_string("\\s*\\(.*").sub(str(x.a.name).to_lower(), "").strip_edges().trim_suffix("s")
			var m := RegEx.create_from_string("\\b(one|two|three|four|five|six)\\s+(?:attacks?\\s+)?(?:with\\s+(?:its|his|her|their|a|the)\\s+)?%ss?\\b" % _esc(nm)).search(part)
			if m != null:
				got.append_array(_times(x, int(Monsters._NUM[m.get_string(1)])))
		if got.size() > best.size():
			best = got
	if Monsters.attacks_per_turn(st) <= 0 and best.size():
		return best  # "as many Bite attacks as it has heads": what it names
	return (best + _times(top, many - best.size())) if best.size() < many else best.slice(0, many)

static func _times(x: Dictionary, n: int) -> Array:
	var out := []
	for i in n:
		out.append(x)
	return out

static func _esc(s: String) -> String:
	return RegEx.create_from_string("([.*+?^${}()|\\[\\]\\\\])").sub(s, "\\$1", true)

# Its breath or burst that's ready: the first action with a save and damage, no to-hit, whose words give a
# cone, line or sphere from itself: {a, area (core/area.gd of_spell's)} or {}. spent: names used and not back.
static func breath(st: Dictionary, spent: Dictionary) -> Dictionary:
	for a in st.get("actions", []):
		if not (a is Dictionary) or not a.has("dc") or a.has("hit") or not (a.get("dmg") is Array) or (a.dmg as Array).is_empty():
			continue
		if Monsters.recharge_of(a) <= 0 or spent.has(str(a.get("name", ""))):
			continue
		var d := str(a.get("desc", "")).to_lower()
		var m := RegEx.create_from_string("(\\d+)-foot[- ]cone").search(d)
		if m != null:
			return {"a": a, "area": {"shape": "cone", "size": int(m.get_string(1))}}
		# "a 60-foot line that is 5 feet wide" (2014), "a 60-foot-long, 5-foot-wide Line" (2024).
		m = RegEx.create_from_string("(\\d+)-foot(?:-long)?,? (?:\\d+-foot-?wide )?line").search(d)
		if m != null:
			var wide := RegEx.create_from_string("(\\d+)[- ](?:feet|foot|ft\\.?)[- ]?wide").search(d)
			return {"a": a, "area": {"shape": "line", "size": int(m.get_string(1)), "width": int(wide.get_string(1)) if wide != null else 5}}
	return {}

# Where it breathes: the way (a unit vector from its middle) that takes in the most foes, at least `least`:
# {area (core/area.gd covers), on: [their indexes]} or {}.
static func breath_at(me: Rect2i, foes: Array, area: Dictionary, sq_ft: int, least := 1, walls: Array = []) -> Dictionary:
	var from := Vector2(me.position) + Vector2(me.size) / 2.0
	var best := {}
	for f in foes:
		var to := Vector2(f.at.position) + Vector2(f.at.size) / 2.0
		if to.distance_to(from) < 0.01:
			continue
		var a := {"shape": str(area.shape), "size": int(area.size) + me.size.x * sq_ft / 2, "width": int(area.get("width", 5)), "at": from, "dir": (to - from).normalized()}
		var on := []
		for i in foes.size():
			var r: Rect2i = foes[i].at
			var hit := false
			for x in r.size.x:
				for y in r.size.y:
					hit = hit or Area.covers(a, r.position.x + x, r.position.y + y, sq_ft)
			if hit and Walls.sees(walls, me, r, true):
				on.append(i)
		if on.size() >= least and on.size() > (best.get("on", []) as Array).size():
			best = {"area": a, "on": on}
	return best
