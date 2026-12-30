# The start area (the user, 2026-12-29: "a thing where they can draw a area, and the player's tokens will always start
# in that area. Even Gabe asked about that"; the pick: A, a third brush beside No-go, mockups/shots/app/start-area-options.jpg).
# The DM paints it (ui/dm_strip.gd); only the DM sees it. rec["start"]: [[c, r]…], kept as the no-go squares are.
# A player's token new to the map goes in it, one to a square ("large enough for all player tokens to fit 1 per square");
# with no room left, on the nearest free square beside it. Those still on the map from another night: the DM is asked
# (core/table_net.gd _start_ask).
extends RefCounted

const Walls := preload("res://core/walls.gd")
const Monsters := preload("res://core/monsters.gd")
const Fight := preload("res://core/fight.gd")
const FAR := 6000  # squares looked at beside a full one

static func of(rec: Dictionary) -> Dictionary:
	return Walls.nogo_of({"nogo": rec.get("start")})

static func is_player(tk) -> bool:
	return tk is Dictionary and not tk.has("of") and (tk.get("me", false) == true or str(tk.get("owner", "")) != "")

static func at(tk: Dictionary) -> Vector2i:
	return Vector2i(int(tk.get("c", 0)), int(tk.get("r", 0)))

# The squares these tokens stand on (a body, a swarm and a summoned one share theirs: core/fight.gd _shares).
static func taken(toks: Array) -> Dictionary:
	var out := {}
	for tk in toks:
		if tk is Dictionary and tk.has("c") and not Fight._shares(tk):
			var n := Monsters.squares(Monsters.token_size(tk))
			for x in n:
				for y in n:
					out[at(tk) + Vector2i(x, y)] = true
	return out

static func _size(rec: Dictionary) -> Vector2i:
	var g: Dictionary = rec.get("grid", {}) if rec.get("grid") is Dictionary else {}
	return Vector2i(int(g.get("across", 0)), int(g.get("down", 0)))

static func _fits(q: Vector2i, n: int, size: Vector2i, busy: Dictionary) -> bool:
	return q.x >= 0 and q.y >= 0 and (size.x <= 0 or q.x + n <= size.x) and (size.y <= 0 or q.y + n <= size.y) and not Walls.nogo_hits(busy, q, n)

# The free squares of the area, the nearest to its middle first. busy: taken's.
static func open_sq(rec: Dictionary, busy: Dictionary, n := 1) -> Array:
	var set := of(rec)
	if set.is_empty():
		return []
	var mid := Vector2.ZERO
	for q in set:
		mid += Vector2(q)
	mid /= set.size()
	var size := _size(rec)
	var out: Array = set.keys().filter(func(q): return _fits(q, n, size, busy))
	var far := func(q: Vector2i) -> float: return snappedf(Vector2(q).distance_squared_to(mid), 0.001)
	out.sort_custom(func(a, b): return [far.call(a), a.y, a.x] < [far.call(b), b.y, b.x])
	return out

# Where a token n squares wide goes: a free square of the area, else the nearest one beside it with no wall or shut
# door between (nor a no-go square). null: no area here, or nothing free.
static func spot(rec: Dictionary, busy: Dictionary, n := 1) -> Variant:
	var set := of(rec)
	if set.is_empty():
		return null
	var inside := open_sq(rec, busy, n)
	if inside.size():
		return inside[0]
	var size := _size(rec)
	var walls: Array = Walls.of(rec)
	var nogo := Walls.nogo_of(rec)
	var seen := set.duplicate()
	var ring: Array = set.keys()
	ring.sort()
	while ring.size() and seen.size() < set.size() + FAR:
		var nxt := []
		for from in ring:
			for d in [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(1, -1), Vector2i(1, 1), Vector2i(-1, 1), Vector2i(-1, -1)]:
				var q: Vector2i = from + d
				if seen.has(q) or not _fits(q, n, size, {}) or Walls.nogo_hits(nogo, q, n) or Walls.blocks(walls, from, q, n):
					continue
				seen[q] = true
				if _fits(q, n, size, busy):
					return q
				nxt.append(q)
		ring = nxt
	return null

# The players' tokens (of who) that don't stand in it.
static func outside(rec: Dictionary, who: Array) -> Array:
	var set := of(rec)
	return who.filter(func(tk): return is_player(tk) and not set.has(at(tk)))

# These players' tokens into the area, one to a square; those in it already stay, unless two share a square. here: every
# token that takes up room (who's too). What a player summoned comes along: the steed under them, a familiar beside them.
# host: this device, whose own token has no owner written on it.
# {moved: their names, beside: how many found no room in it, was: {id: [c, r]} for the Undo}.
static func gather(rec: Dictionary, who: Array, here: Array, host := "") -> Dictionary:
	var out := {"moved": [], "beside": 0, "was": {}}
	var set := of(rec)
	if set.is_empty():
		return out
	var busy := taken(here.filter(func(tk): return not who.any(func(w): return is_same(w, tk))))
	var go := []
	for tk in who:
		var n := Monsters.squares(Monsters.token_size(tk))
		if set.has(at(tk)) and not Walls.nogo_hits(busy, at(tk), n):
			busy.merge(taken([tk]))
		else:
			go.append(tk)
	for tk in go:
		var q = spot(rec, busy, Monsters.squares(Monsters.token_size(tk)))
		if q == null:
			busy.merge(taken([tk]))
			continue  # no room anywhere: where it is
		if not set.has(q):
			out.beside += 1
		var from := at(tk)
		out.was[str(tk.get("id", ""))] = [from.x, from.y]
		tk["c"] = q.x
		tk["r"] = q.y
		busy.merge(taken([tk]))
		out.moved.append(str(tk.get("name", "?")))
		var dev := str(tk.get("owner", "")) if str(tk.get("owner", "")) != "" else host
		for s in rec.get("tokens", []):
			if not (s is Dictionary) or dev == "" or str(s.get("of", "")) != dev:
				continue
			out.was[str(s.get("id", ""))] = [int(s.get("c", 0)), int(s.get("r", 0))]
			var to: Vector2i = q
			if at(s) != from:
				var alone: Dictionary = s.duplicate()
				alone.erase("of")  # beside them, on a square of its own
				var by = Fight.free_near(here, alone, q, q, _size(rec).x, _size(rec).y, Walls.of(rec))
				to = by if by != null else q
			s["c"] = to.x
			s["r"] = to.y
	return out

# How many the area holds, beside how many players there are: the brush's count. {n: its squares, room: the free ones,
# players: 0 when nobody knows, short: how many squares are missing, text}.
static func room(rec: Dictionary, players: int) -> Dictionary:
	var set := of(rec)
	var others: Array = (rec.get("tokens", []) if rec.get("tokens") is Array else []).filter(func(tk): return not is_player(tk))
	var have := open_sq(rec, taken(others)).size()
	var short := maxi(0, players - have) if set.size() else 0
	var squares := func(n: int) -> String: return "%d square%s" % [n, "" if n == 1 else "s"]
	var text: String = squares.call(set.size())
	if set.size() and players > 0:
		var ps := "%d player%s" % [players, "" if players == 1 else "s"]
		var full := " (%d taken)" % (set.size() - have) if have < set.size() else ""
		text = ("%s%s, %s: paint %d more" % [text, full, ps, short]) if short > 0 else "%s%s for %s" % [text, full, ps]
	return {"n": set.size(), "room": have, "players": players, "short": short, "text": text}
