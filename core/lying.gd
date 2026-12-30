# Where a lasting spell lies on the map, till it ends: a Web, a Cloudkill, a Moonbeam (the user's pick, 2026-12-30, A and C
# of mockups/shots/app/spell-area-stays-options.jpg: its own picture under the exact outline and its name).
# Worked out on each device from what it has already, nothing of its own sent: a monster's from what its token keeps
# (core/monster_zones.gd), a player's from the cast's line in History (its "stays", ui/sheet.gd _send_area). Darkness,
# Fog Cloud and Silence are core/veils.gd's. Drawn by ui/fx/veil_layer.gd.
#   on(net, rec, toks) = [{id: the line's ("" for a monster's), by: the monster's token, n: the spell, who, mine, sqs: {square: true}, box, mid, reach, look, ink, body}]
extends RefCounted

const Area := preload("res://core/area.gd")
const Veils := preload("res://core/veils.gd")
const Walls := preload("res://core/walls.gd")
const Zones := preload("res://core/monster_zones.gd")
const SrdSpells := preload("res://core/srd_spells.gd")
const SpellWalls := preload("res://core/spell_walls.gd")
const U := preload("res://core/util.gd")

# look: ui/fx/lying.gdshader's (-1: no picture and no outline, its light shows it: core/spell_light.gd); ink: the outline; body: its picture; rounds: how long one with no concentration lasts.
const SPELLS := {
	"Web": {"look": 1, "ink": Color(0.93, 0.94, 0.97), "body": Color(0.95, 0.96, 1.0)},
	"Cloudkill": {"look": 0, "ink": Color(0.68, 0.9, 0.24), "body": Color(0.55, 0.78, 0.12)},
	"Stinking Cloud": {"look": 0, "ink": Color(0.86, 0.82, 0.32), "body": Color(0.72, 0.68, 0.2)},
	"Incendiary Cloud": {"look": 0, "ink": Color(1.0, 0.58, 0.2), "body": Color(0.92, 0.4, 0.1)},
	"Sleet Storm": {"look": 0, "ink": Color(0.7, 0.9, 1.0), "body": Color(0.75, 0.86, 0.95)},
	"Insect Plague": {"look": 4, "ink": Color(0.86, 0.66, 0.36), "body": Color(0.16, 0.11, 0.05)},
	"Moonbeam": {"look": 3, "ink": Color(0.7, 0.84, 1.0), "body": Color(0.78, 0.88, 1.0)},
	"Flaming Sphere": {"look": 3, "ink": Color(1.0, 0.62, 0.2), "body": Color(1.0, 0.5, 0.1)},
	"Daylight": {"look": -1, "ink": Color(1.0, 0.92, 0.6), "body": Color(1.0, 0.95, 0.75), "rounds": 600},
	"Zone of Truth": {"look": 3, "ink": Color(1.0, 0.82, 0.38), "body": Color(1.0, 0.86, 0.5), "rounds": 100},
	"Entangle": {"look": 2, "ink": Color(0.5, 0.85, 0.4), "body": Color(0.22, 0.5, 0.16)},
	"Spike Growth": {"look": 2, "ink": Color(0.75, 0.78, 0.4), "body": Color(0.42, 0.42, 0.16)},
	"Black Tentacles": {"look": 2, "ink": Color(0.68, 0.5, 0.9), "body": Color(0.1, 0.06, 0.16)},
	"Grease": {"look": 5, "ink": Color(0.8, 0.72, 0.5), "body": Color(0.3, 0.26, 0.16), "rounds": 10},
	# The walls (core/spell_walls.gd): 7 a hatch, 8 blocks nobody walks through (9: the heat beside a Wall of Fire, out[].hot).
	"Wall of Fire": {"look": 7, "wall": true, "ink": Color(1.0, 0.6, 0.2), "body": Color(1.0, 0.4, 0.08)},
	"Wall of Thorns": {"look": 7, "wall": true, "ink": Color(0.55, 0.8, 0.35), "body": Color(0.25, 0.48, 0.14)},
	"Blade Barrier": {"look": 7, "wall": true, "ink": Color(0.86, 0.9, 0.98), "body": Color(0.62, 0.68, 0.82)},
	"Wind Wall": {"look": 7, "wall": true, "ink": Color(0.8, 0.97, 0.95), "body": Color(0.62, 0.86, 0.86)},
	"Prismatic Wall": {"look": 7, "wall": true, "ink": Color(1.0, 0.75, 0.95), "body": Color(0.78, 0.45, 0.95), "rounds": 100},
	"Wall of Ice": {"look": 8, "wall": true, "ink": Color(0.72, 0.93, 1.0), "body": Color(0.5, 0.78, 0.95)},
	"Wall of Stone": {"look": 8, "wall": true, "ink": Color(0.8, 0.76, 0.68), "body": Color(0.5, 0.47, 0.42)},
	"Wall of Force": {"look": 8, "wall": true, "ink": Color(0.72, 0.66, 1.0), "body": Color(0.48, 0.42, 0.9)},
	"Control Water": {"look": 6, "ink": Color(0.4, 0.74, 1.0), "body": Color(0.2, 0.5, 0.8)},
}
const HOUR := 3600.0
const DRIFT_FT := 10
# Those their caster moves by hand. later: not on the turn they're cast. Moonbeam, SRD 5.1: "on each of your turns after
# you cast this spell, you can use an action to move the beam up to 60 feet"; SRD 5.2: "you can take a Magic action on
# later turns". Flaming Sphere, both: "As a bonus action, you can move the sphere up to 30 feet".
const MOVES := {"Moonbeam": {"cost": "action", "ft": 60, "later": true}, "Flaming Sphere": {"cost": "bonus", "ft": 30, "later": false}}

static func has(spell: String) -> bool:
	return SPELLS.has(SrdSpells.called(spell))

# What a player's cast says in its line, {} for a spell that leaves nothing lying.
static func stays(net, spell: String, conc: bool, ed: String, wall := false) -> Dictionary:
	if not has(spell) or SPELLS[SrdSpells.called(spell)].has("wall") != wall or SrdSpells.called(spell) == "Control Water":  # (one of four things it does: only the DM's has a whirlpool of its own)
		return {}
	var c: Dictionary = net.the_clock()
	var out := {"map": net.shared_file, "ed": ed, "conc": conc, "clk": [str(c.get("id", "")), int(c.get("e", 0))]}
	if net.in_fight():
		out.merge({"fight": str(net.fight.get("id", "")), "round": int(net.fight.get("round", 0)), "turn": net._turn_key()})
	return out

static func on(net, rec: Dictionary, toks: Array) -> Array:
	if net == null or net.role == "" or rec.is_empty() or not is_same(rec, net.host_rec()):
		return []
	var out := []
	for z in Zones.on(net):
		if has(str(z.n)) and z.at is Array:
			_add(out, "", str(z.n), str(z.who), false, Zones.squares(net, z), Vector2(float(z.at[0]), float(z.at[1])), str(z.by))
	for e in lines(net):
		if e.has("wall"):
			_add(out, str(e.id), str(e.name), str(e.get("who", "")), str(e.get("dev", "")) == net.my_id(), SpellWalls.squares_of(e), Vector2.ZERO, str(e.stays.get("mon", "")))
			var hot := SpellWalls.hot_squares(net, e)
			if hot.size() and out.size() and out[-1].id == str(e.id):
				out[-1]["hot"] = hot
			continue
		var a := shape(net, e)
		var at: Vector2 = a.box.get_center() if a.get("box") is Rect2 else a.get("at", Vector2.ZERO)
		_add(out, str(e.id), str(e.name), str(e.get("who", "")), str(e.get("dev", "")) == net.my_id(), squares(net, e, a) if SPELLS[SrdSpells.called(str(e.name))].look >= 0 else {Vector2i(at.floor()): true}, at)
	return out

static func _add(out: Array, id: String, n: String, who: String, mine: bool, sqs: Dictionary, at: Vector2, by := "") -> void:
	if sqs.is_empty():
		return
	var box := Rect2i(sqs.keys()[0], Vector2i.ONE)
	for q in sqs:
		box = box.merge(Rect2i(q, Vector2i.ONE))
	var its: Dictionary = SPELLS[SrdSpells.called(n)]
	out.append({"id": id, "by": by, "n": n, "who": who, "mine": mine, "sqs": sqs, "box": box, "mid": at, "reach": maxf(box.size.x, box.size.y) * 0.5, "look": its.look, "ink": its.ink, "body": its.body, "wall": its.has("wall")})

# The players' casts that lie on this map now: the newest of each player's concentration, and every one with none.
static func lines(net) -> Array:
	var out := []
	var had := {}
	for i in range(net.combat_log.size() - 1, -1, -1):
		var e = net.combat_log[i]
		if not (e is Dictionary) or str(e.get("k", "")) != "area" or not (e.get("stays") is Dictionary) or not has(str(e.get("name", ""))):
			continue
		var s: Dictionary = e.stays
		if SPELLS[SrdSpells.called(str(e.name))].has("wall") != (e.get("wall") is Array):
			continue
		if s.get("conc", false) == true:
			var by := str(e.get("dev", "")) + str(s.get("mon", ""))
			if had.has(by):
				continue
			had[by] = true
		if str(s.get("map", "")) == net.shared_file and not over(net, e):
			out.append(e)
	return out

# Changes as one is cast, moved or over (the upright phone's map looks, ui/map_still.gd _process).
static func sig(net) -> int:
	return lines(net).map(func(e): return [e.id, e.get("c"), e.get("r"), e.get("bx"), e.get("by"), e.get("wall")]).hash()

static func over(net, e: Dictionary) -> bool:
	if Veils.over(e):
		return true
	var s: Dictionary = e.stays
	var its: Dictionary = SPELLS[SrdSpells.called(str(e.name))]
	var here: bool = net.in_fight() and str(s.get("fight", "")) == str(net.fight.get("id", ""))
	if s.get("hand", false) == true:
		return false  # the DM's own: till they take it off
	if s.get("conc", false) == true:
		if str(s.get("mon", "")) != "":
			return not here or str(net.conc_of(str(s.mon))) != str(e.name)
		if net.in_fight():  # (its caster's device may be gone, with nobody to say it's over)
			for x in net.fight.get("list", []):
				if str(x.get("dev", "")) == str(e.get("dev", "-")):
					return str(x.get("conc", "")) != str(e.name).left(40)
		return net.line_age(e) > HOUR
	var rounds := int(its.get("rounds", 10))
	if here:
		return int(net.fight.get("round", 0)) - int(U.num(s.get("round"))) >= rounds
	var c: Dictionary = net.the_clock()  # while the DM uses it only its time counts (core/clock.gd), so a Daylight and a Light end together
	if c.get("on", false) == true and s.get("clk") is Array and s.clk.size() == 2 and str(s.clk[0]) == str(c.get("id", "")):
		return int(c.e) - int(U.num(s.clk[1])) >= rounds * 6
	return net.line_age(e) > rounds * 6.0

# I rested, and the DM doesn't use the clock: an hour or eight have gone by for what I cast that needs no concentration.
static func rested(net) -> void:
	if net.the_clock().get("on", false) == true:
		return
	for e in lines(net):
		var s: Dictionary = e.stays
		if str(e.get("dev", "")) == net.my_id() and not (s.get("conc", false) == true or s.get("hand", false) == true or str(s.get("mon", "")) != ""):
			net.log_put({"id": str(e.id), "over": true})

static func shape(net, e: Dictionary) -> Dictionary:
	return net._zone_shape(e, str(e.stays.get("ed", "2014")))

static var _kept := {}  # a line's id → [what it was worked out from, its squares]

static func squares(net, e: Dictionary, a: Dictionary) -> Dictionary:
	var feet: int = net.grid_feet()
	var key := [e.get("c"), e.get("r"), e.get("bx"), e.get("by"), e.get("ax"), e.get("ay"), e.get("dx"), e.get("dy"), feet, Walls.sight_walls(net.host_rec(), "burst").hash()]
	var had: Array = _kept.get(str(e.id), [])
	if had.size() and had[0] == key:
		return had[1]
	var out := {}
	var n := ceili(float(a.size) / feet) + 1
	var at: Vector2 = a.box.get_center() if a.get("box") is Rect2 else a.at
	for r in range(floori(at.y) - n, floori(at.y) + n + 1):
		for c in range(floori(at.x) - n, floori(at.x) + n + 1):
			if Area.covers(a, c, r, feet) and Area.open_to(a, c, r):
				out[Vector2i(c, r)] = true
	if _kept.size() > 40:
		_kept.clear()
	_kept[str(e.id)] = [key, out]
	return out

# "The fog moves 10 feet away from you at the start of each of your turns" (Cloudkill, both years): what my own lines
# become as my turn starts, [[line's id, what changes]]. A monster's is the DM's line in the turn order.
static func drifts(net, me: Dictionary) -> Array:
	var out := []
	if not net.in_fight() or not me.has("c"):
		return out
	for e in lines(net):
		var w := Zones.rule(str(e.name), str(e.stays.get("ed", "")))
		if str(e.get("dev", "")) != net.my_id() or str(w.get("moves", "")) != "drift" or not e.has("c") or str(e.stays.get("turn", "")) == net._turn_key():
			continue
		var from := Veils.mid(me)
		var at := Vector2(float(e.c), float(e.r))
		var to: Vector2 = at + (at - from).normalized() * (float(DRIFT_FT) / net.grid_feet())
		out.append([str(e.id), moved(e, to.round(), net._turn_key())])
	return out

# What a line says once it lies somewhere else (its picture's middle goes along). to: its new crossing, or its square's corner.
static func moved(e: Dictionary, to: Vector2, turn: String) -> Dictionary:
	var out := {"stays": (e.stays as Dictionary).merged({"turn": turn}, true)}
	if e.has("bx"):
		var half := float(e.get("bn", 1.0)) * 0.5
		return out.merged({"bx": to.x, "by": to.y, "mx": to.x + half, "my": to.y + half})
	return out.merged({"c": to.x, "r": to.y, "mx": to.x, "my": to.y})

# My own that I may move by hand (MOVES), or {}.
static func mine_to_move(net) -> Dictionary:
	for e in lines(net) if net != null and net.role != "" else []:
		if str(e.get("dev", "")) == net.my_id() and MOVES.has(SrdSpells.called(str(e.name))) and (e.has("c") or e.has("bx")):
			return e
	return {}

static func spot(e: Dictionary) -> Vector2:
	return Vector2(float(e.bx), float(e.by)) if e.has("bx") else Vector2(float(e.c), float(e.r))

# Where it goes for a tap there (in squares): the nearest crossing, or for one that fills a square, the square.
static func to_at(e: Dictionary, p: Vector2) -> Vector2:
	return p.floor() if e.has("bx") else p.round()

# "your action, 60 ft"
static func price(e: Dictionary) -> String:
	var m: Dictionary = MOVES[SrdSpells.called(str(e.name))]
	return "your %s, %d ft" % ["bonus action" if m.cost == "bonus" else "action", m.ft]

# A Flaming Sphere rolled and rammed into somebody is one bonus action: the turn has one of the two already ("Move …" here,
# "Bonus: … again" from ui/sheet.gd roll_later), so the other is free, once.
static func paid(net, spell: String, moving: bool) -> bool:
	var did: Array = net.my_turn().get("did", []) if net.my_turn().get("did") is Array else []
	var m := "Move " + spell in did
	var hit := "Bonus: %s again" % spell in did
	return str(MOVES.get(SrdSpells.called(spell), {}).get("cost", "")) == "bonus" and (hit and not m if moving else m and not hit)

# Why it can't go there now, "" when it can: in a fight it's its caster's to pay for, and only so far (MOVES). Out of a fight
# nobody counts either.
static func stuck(net, e: Dictionary, to: Vector2) -> String:
	if not net.in_fight() or net.my_entry().is_empty():
		return ""
	var m: Dictionary = MOVES[SrdSpells.called(str(e.name))]
	var why: String = net.act_block(m.cost) if not paid(net, str(e.name), true) else ""
	if why != "":
		return why
	if m.later and str(e.stays.get("turn", "")) == net._turn_key():
		return "%s moves from your next turn on." % str(e.name)
	var d := (to - spot(e)).abs()
	var ft := int(maxf(d.x, d.y) * net.grid_feet())
	return "That's %d ft from where it is: %s moves it up to %d ft." % [ft, "a bonus action" if m.cost == "bonus" else "an action", m.ft] if ft > m.ft else ""

# Moves it, for what it costs; "Not used after all" (ui/turn_ui.gd) puts it back. Why it can't, or "".
static func go(net, e: Dictionary, to: Vector2) -> String:
	var why := stuck(net, e, to)
	if why != "":
		return why
	var back := {"id": str(e.id), "mx": e.get("mx", spot(e).x), "my": e.get("my", spot(e).y)}
	for k in ["c", "r", "bx", "by"]:
		if e.has(k):
			back[k] = e[k]
	var free := paid(net, str(e.name), true)
	net.log_put({"id": str(e.id)}.merged(moved(e, to, str(e.stays.get("turn", "")))))
	if net.in_fight() and net.is_my_turn():
		var cost: String = MOVES[SrdSpells.called(str(e.name))].cost
		if free:
			net.my_turn().did.append("Move " + str(e.name))
			return ""
		net.turn_use(cost, "Move " + str(e.name))
		net.undo_keep({"turn": cost, "what": "Move " + str(e.name), "lies": back, "thing": str(e.name)})
	return ""
