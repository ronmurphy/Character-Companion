# Copies of a token at full HP (the DM's request, 2026-12-09: "when tokens are added, adding in 1 at
# a time can be a pain, can we duplicate to full health existing tokens?"): the same stat block,
# picture, colour, frame and size; its own id, full HP, no conditions, no target; a name of its own
# (named: "Moll (Goblin)", core/monster_names.gd) or named on from the original (Goblin → Goblin 2,
# Goblin 3…); in the nearest empty squares around it, the right first,
# then clockwise, ring by ring (three make a 2 × 2 block with it). In a fight a copy joins on the
# original's initiative, right after it (join_as; core/fight.gd follow_tokens), as the rules suggest
# for a group of the same monster. Plain data: the map adds them, sends them and offers Undo.
extends RefCounted

const Monsters := preload("res://core/monsters.gd")
const MonsterNames := preload("res://core/monster_names.gd")

# What a copy keeps; everything else (HP taken, conditions, targets, layer, facing) starts fresh.
const KEEP := ["art", "ed", "color", "frame", "size", "hp_max", "hp_set", "hide", "round"]

# A player's token isn't copied (there's one of each player).
static func can_copy(tk: Dictionary) -> bool:
	return not tk.get("me", false) and str(tk.get("owner", "")) == "" and str(tk.get("id", "")) != ""

# "Goblin 3" → "Goblin": the name the copies count from.
static func base_name(name: String) -> String:
	var m := RegEx.create_from_string("^(.*\\S)\\s+\\d+$").search(name.strip_edges())
	return m.get_string(1) if m != null else name.strip_edges()

# n copies of tk among toks, on a map across × down squares (0: no edge known). new_id: a Callable
# giving a fresh token id. named: each a name of its own when it's a monster (rng for the tests). Fewer come back when the map has no room for them all.
static func copies(toks: Array, tk: Dictionary, n: int, across: int, down: int, new_id: Callable, named := false, rng: RandomNumberGenerator = null) -> Array:
	var out := []
	if not can_copy(tk) or n <= 0:
		return out
	var span := Monsters.squares(Monsters.token_size(tk))
	var taken := {}
	for x in toks:
		if x is Dictionary:
			_cover(taken, Vector2i(int(x.get("c", 0)), int(x.get("r", 0))), Monsters.squares(Monsters.token_size(x)))
	var names := {}
	for x in toks:
		if x is Dictionary:
			names[str(x.get("name", ""))] = true
	var base := base_name(str(tk.get("name", "")))
	var num := 1
	var from := Vector2i(int(tk.get("c", 0)), int(tk.get("r", 0)))
	for sq in _spots(from, span, n, across, down, taken):
		var c := {"id": str(new_id.call()), "c": sq.x, "r": sq.y, "join_as": str(tk.id)}
		for k in KEEP:
			if tk.has(k):
				c[k] = tk[k]
		var given := MonsterNames.pick(names.keys(), MonsterNames.kind_of(tk), rng) if named else ""
		if given != "":
			c["name"] = given
		else:
			num += 1
			while names.has("%s %d" % [base, num]):
				num += 1
			c["name"] = "%s %d" % [base, num]
		names[c.name] = true
		out.append(c)
	return out

static func _cover(taken: Dictionary, at: Vector2i, span: int) -> void:
	for dx in span:
		for dy in span:
			taken[at + Vector2i(dx, dy)] = true

static func _free(taken: Dictionary, at: Vector2i, span: int, across: int, down: int) -> bool:
	if at.x < 0 or at.y < 0 or (across > 0 and at.x + span > across) or (down > 0 and at.y + span > down):
		return false
	for dx in span:
		for dy in span:
			if taken.has(at + Vector2i(dx, dy)):
				return false
	return true

# The nearest free places for a span × span token around one at `from`: ring by ring (squares
# between the two, a diagonal counting one), and in a ring from the right going clockwise.
static func _spots(from: Vector2i, span: int, n: int, across: int, down: int, taken: Dictionary) -> Array:
	var out := []
	var far := maxi(across, down) if across > 0 and down > 0 else 40
	for ring in range(1, far + 1):
		var cands := []
		for dy in range(-ring * span, ring * span + 1):
			for dx in range(-ring * span, ring * span + 1):
				if _ring_of(dx, dy, span) != ring:
					continue
				var a := atan2(float(dy), float(dx))
				cands.append({"at": from + Vector2i(dx, dy), "a": fposmod(a, TAU)})
		cands.sort_custom(func(p, q): return p.a < q.a)
		for cd in cands:
			if _free(taken, cd.at, span, across, down):
				out.append(cd.at)
				_cover(taken, cd.at, span)
				if out.size() >= n:
					return out
	return out

# Which ring a place is in for a big token: how many of its own widths away (a 2 × 2 token's
# neighbours sit 2 squares off).
static func _ring_of(dx: int, dy: int, span: int) -> int:
	return ceili(maxi(absi(dx), absi(dy)) / float(span))
