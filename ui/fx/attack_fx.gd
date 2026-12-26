# Attacks on the map (the user's pick B, 2026-12-09: mockups/shots/app/attack-fx-looks.jpg and
# attack-fx-moments.jpg; "i love the art"): the weapon itself, drawn here in code, with a faint trail.
# An arrow, a crossbow bolt, a sling stone or a thrown axe flies to its target; a sword slashes, an
# axe chops, a club, mace or hammer bashes, a staff spins, a spear, rapier or dagger stabs; a
# monster's claws rake and its jaws bite. A hit strikes with a spark (the target flinches); a miss
# flies off course past the target (a swing passes greyed and the target leans back); a saving
# throw made: the target steps aside and the shot goes through where it stood. Magic Missile's
# darts curve in and always hit. Monsters' and NPCs' attacks play the same against their targets.
# The DM's device says which (ui/hit_card.gd player_attack, ui/dm_card.gd _roll): an "fx" line in
# the table's history {fx: "attack", from_id, to_id, attack, type, glow, how: hit|miss|save|resist,
# crit, spell}: save is a DEX save made (it dodges), resist another save made (it lands, greyed), which every map plays (ui/map_view.gd, ui/map_still.gd) between the two tokens.
extends RefCounted

const K := preload("res://ui/kit.gd")
const SpellFx := preload("res://ui/fx/spell_fx.gd")
const Monsters := preload("res://core/monsters.gd")
const SrdSpells := preload("res://core/srd_spells.gd")

const SWING := 0.3  # a swing, seconds
const AFTER := 0.36  # the spark, then the fade
const FRESH := 4.0  # a line older than this (a map opened later) plays nothing
const PHYSICAL := ["", "slashing", "piercing", "bludgeoning"]

# What the attack's name says, the first match winning ("Light Crossbow" before "bow").
# Spells first; a spell (Ice Knife, Thorn Whip, Mind Whip) is matched by these only, never by a
# weapon's word in its name (Antigravity's read).
const SPELL_WORDS := [
	["magic missile", "missiles"], ["spiritual weapon", "sword"], ["arcane sword", "sword"], ["flame blade", "sword"],
	["arcane hand", "slam"], ["shillelagh", "club"], ["grasp", "touch"], ["touch", "touch"], ["inflict wounds", "touch"],
]
const BY_WORD := SPELL_WORDS + [
	["crossbow", "bolt"], ["bow", "arrow"], ["sling", "stone"], ["blowgun", "dart"], ["dart", "dart"],
	["javelin", "spear"], ["trident", "spear"], ["pike", "spear"], ["lance", "spear"], ["spear", "spear"],
	["axe", "axe"], ["quarterstaff", "staff"], ["staff", "staff"],
	["hammer", "hammer"], ["maul", "hammer"], ["morningstar", "mace"], ["flail", "mace"], ["mace", "mace"], ["club", "club"],
	["rapier", "rapier"], ["dagger", "dagger"], ["knife", "dagger"],
	["sickle", "sword"], ["scimitar", "sword"], ["sword", "sword"], ["glaive", "sword"], ["halberd", "sword"], ["whip", "sword"],
	["claw", "claw"], ["talon", "claw"], ["bite", "bite"], ["beak", "bite"], ["gore", "bite"], ["fang", "bite"],
	["slam", "slam"], ["fist", "slam"], ["unarmed", "slam"], ["punch", "slam"], ["tail", "slam"], ["tentacle", "slam"], ["hoof", "slam"], ["hooves", "slam"],
]
const SHOTS := ["arrow", "bolt", "stone", "dart", "missiles", "spell", "shot"]  # always flown
# A spell's own look on the way (the user's pick D, 2026-12-13: mockups/shots/app/spell-bolt-options.jpg):
# a crackling beam, a straight ray, or (every other spell) a bolt with sparks in its colours; on a
# hit, a burst of its damage type on the target (_burst); a miss flies past with none.
const BEAMS := {"eldritch blast": "crackle", "witch bolt": "crackle", "lightning lure": "crackle", "chain lightning": "crackle",
	"ray of frost": "ray", "ray of sickness": "ray", "ray of enfeeblement": "ray", "scorching ray": "ray", "disintegrate": "ray",
	"finger of death": "ray", "sunbeam": "ray", "negative energy flood": "ray"}
const BURST := 0.6  # a spell's burst on its target, seconds
const SMITE_T := 1.0  # a smite's burst, seconds (the user, 2026-12-16: "a small radiant shader showing that smite delt some damage")
const THROWN := ["spear", "axe", "dagger", "hammer"]  # thrown when the target is out of reach

# The kind of effect: the weapon by its name, else by its damage type (a spell's: a shot in its
# colour). far: the target is more than 10 ft off (a glaive reaches 10).
static func kind_of(attack: String, dtype: String, far: bool, spell := false) -> String:
	var w := (SrdSpells.called(attack) if spell else attack).to_lower()  # (Bigby's Hand: the free rules' Arcane Hand)
	var k := ""
	for p in (SPELL_WORDS if spell else BY_WORD):
		if w.contains(str(p[0])):
			k = str(p[1])
			break
	var dt := dtype.to_lower()
	if k == "":
		if spell or not (dt in PHYSICAL):
			k = "spell"
		else:
			k = {"slashing": "sword", "piercing": "arrow" if far else "rapier", "bludgeoning": "club"}.get(dt, "sword")
	if far and not (k in SHOTS):
		if k in THROWN:
			return "throw_" + k
		return "spell" if k == "touch" or not (dt in PHYSICAL) else "shot"
	return k

static func is_shot(kind: String) -> bool:
	return kind in SHOTS or kind.begins_with("throw_")

static func _span(tk: Dictionary) -> int:
	return Monsters.squares(Monsters.token_size(tk))

static func _mid(tk: Dictionary) -> Vector2:
	var n := _span(tk)
	return Vector2(float(tk.get("c", 0)), float(tk.get("r", 0))) + Vector2(n, n) * 0.5

static func _gap(a: Dictionary, b: Dictionary) -> int:
	var na := _span(a)
	var nb := _span(b)
	var dx := maxi(0, maxi(int(b.get("c", 0)) - (int(a.get("c", 0)) + na - 1), int(a.get("c", 0)) - (int(b.get("c", 0)) + nb - 1)))
	var dy := maxi(0, maxi(int(b.get("r", 0)) - (int(a.get("r", 0)) + na - 1), int(a.get("r", 0)) - (int(b.get("r", 0)) + nb - 1)))
	return maxi(dx, dy)

# A line to play between these two tokens: {kind, a, b (their middles, in squares), ra, rb (their
# radii, in squares), how, crit, glow, seed, t0, hit_t (when it reaches them), life, to_id}.
static func start(e: Dictionary, from_tk: Dictionary, to_tk: Dictionary) -> Dictionary:
	var a := _mid(from_tk)
	var b := _mid(to_tk)
	var dt := str(e.get("type", "")).to_lower()
	var glow := str(e.get("glow", "")).to_lower()
	if glow == "" and not (dt in PHYSICAL):
		glow = dt  # Fire Bolt's fire, Spiritual Weapon's force
	var k := kind_of(str(e.get("attack", "")), dt, _gap(from_tk, to_tk) > 2, e.get("spell", false) == true)
	var how := str(e.get("how", "hit"))
	var p := {"kind": k, "a": a, "b": b, "ra": _span(from_tk) * 0.42, "rb": _span(to_tk) * 0.42, "how": how,
		"crit": e.get("crit", false) == true, "glow": glow, "seed": float(absi(hash(str(e.get("id", "")))) % 1000) / 1000.0,
		"t0": Time.get_ticks_msec(), "to_id": str(to_tk.get("id", "")), "from_id": str(from_tk.get("id", "")), "id": str(e.get("id", ""))}
	if k == "spell":
		var nm := str(e.get("attack", "")).to_lower()
		p["look"] = "bolt"
		for w in BEAMS:
			if nm.contains(str(w)):
				p.look = BEAMS[w]
	if k == "spell" and str(e.get("attack", "")).to_lower().contains("smite"):
		# A smite (Divine Smite, Searing Smite…) comes through the weapon already swung: no bolt from
		# the caster, its burst on the target only (_shot).
		p["look"] = "smite"
		p["hit_t"] = 0.05
		p["life"] = SMITE_T
		return p
	if is_shot(k):
		var fly := clampf(a.distance_to(b) * 0.05, 0.22, 0.55)
		if str(p.get("look", "")) in ["crackle", "ray"]:
			fly = 0.3  # a beam is there at once, and stays a moment
		p["hit_t"] = fly
		p["life"] = fly * (1.3 if how in ["miss", "save"] else 1.0) + (BURST if k == "spell" else AFTER)
	else:
		p["hit_t"] = SWING * 0.85
		p["life"] = SWING + AFTER
	return p

static func age_of(p: Dictionary) -> float:
	return float(Time.get_ticks_msec() - int(p.t0)) / 1000.0

static func done(p: Dictionary) -> bool:
	return age_of(p) > float(p.life)

# How far a token is pushed by the attacks playing on it, in squares: a flinch on a hit, a lean back
# from a missed swing, a step aside from a shot it saved against.
static func offset(plays: Array, tid: String) -> Vector2:
	var off := Vector2.ZERO
	if tid == "":
		return off
	for p in plays:
		if str(p.to_id) != tid:
			continue
		var age := age_of(p)
		var T: float = p.hit_t
		var d: Vector2 = (p.b - p.a).normalized() if p.b != p.a else Vector2.RIGHT
		if p.how == "save":
			var side := Vector2(-d.y, d.x) * (1.0 if float(p.seed) > 0.5 else -1.0)
			off += side * 0.55 * smoothstep(T * 0.3, T * 0.8, age) * (1.0 - smoothstep(T + AFTER * 0.4, T + AFTER * 1.2, age))
		elif p.how == "miss" and not is_shot(str(p.kind)):
			off += d * 0.24 * smoothstep(T * 0.4, T * 0.95, age) * (1.0 - smoothstep(T + AFTER * 0.3, T + AFTER, age))
		elif p.how == "hit":
			off += d * 0.09 * clampf(1.0 - absf(age - T - 0.05) / 0.1, 0.0, 1.0)
	return off

# ---------- drawing ----------

# The trail's colour and its bright edge: steel for a plain weapon, the damage's colours for a
# magic one (Fire Bolt, Flame Arrows' fire); greyed when it missed.
static func _cols(p: Dictionary) -> Array:
	var c := Color(0.9, 0.93, 1.0)
	var hot := Color(1, 1, 1)
	if str(p.glow) != "":
		var r: Array = SpellFx.ramp(str(p.glow))
		c = r[1]
		hot = r[2]
	if p.how in ["miss", "resist"]:
		c = c.lerp(Color(0.6, 0.6, 0.64), 0.6)
		hot = hot.lerp(Color(0.7, 0.7, 0.72), 0.6)
	return [c, hot]

# p's effect on ci (a map's canvas): to_px turns squares into ci's pixels; sqp: a square's pixels.
static func draw(ci: CanvasItem, p: Dictionary, to_px: Callable, sqp: float) -> void:
	var age := age_of(p)
	if age < 0.0 or age > float(p.life):
		return
	var A: Vector2 = to_px.call(p.a)
	var B: Vector2 = to_px.call(p.b)
	if A.distance_to(B) < 1.0:
		return
	var ra: float = float(p.ra) * sqp
	var rb: float = float(p.rb) * sqp
	var k := str(p.kind)
	if is_shot(k):
		_shot(ci, p, A, B, ra, rb, sqp, age)
	elif k in ["claw", "bite"]:
		_natural(ci, p, A, B, rb, age)
	elif k in ["slam", "touch"]:
		_slam(ci, p, A, B, ra, rb, age)
	elif k == "staff":
		_spin(ci, p, A, B, rb, sqp, age)
	elif k in ["spear", "rapier", "dagger"]:
		_stab(ci, p, A, B, ra, rb, sqp, age)
	else:
		_swing(ci, p, A, B, ra, rb, sqp, age)
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

# A flight: from A to the target (a hit stops at its rim), past it off course (a miss), or through
# where it stood (it saved: it steps aside, ui offset).
static func _shot(ci: CanvasItem, p: Dictionary, A: Vector2, B: Vector2, ra: float, rb: float, sqp: float, age: float) -> void:
	var k := str(p.kind)
	var cols := _cols(p)
	if str(p.get("look", "")) == "smite":
		if p.how in ["hit", "resist"]:
			_burst(ci, B, p, cols, clampf(age / SMITE_T, 0.0, 1.0), rb, sqp)
		return
	var T: float = p.hit_t
	var d := (B - A).normalized()
	var side := Vector2(-d.y, d.x) * (1.0 if float(p.seed) > 0.5 else -1.0)
	var start := A + d * ra * 0.8
	if k == "missiles":
		for n in 3:
			var bend: float = [0.32, -0.26, 0.12][n] * A.distance_to(B)
			_flight(ci, p, start, B - d * rb * 0.3, bend, T, age - n * 0.06, cols, k, sqp, rb, n == 0)
		return
	var end := B - d * rb * 0.75
	var dur := T
	if p.how == "miss":
		end = B + side * (rb + sqp * 0.45) + d * sqp * 1.3
		dur = T * 1.3
	elif p.how == "save":
		end = B + d * sqp * 1.5
		dur = T * 1.3
	if str(p.get("look", "")) in ["crackle", "ray"]:
		if p.how == "miss":
			end = B + side * (rb + sqp * 0.45)  # a ray that missed stops beside it, not off the map's edge
		_beam(ci, p, start, end, B - d * rb * 0.3, dur, age, cols, sqp, rb)
		return
	var bend := A.distance_to(B) * (0.12 if k == "stone" else (0.0 if k == "spell" else 0.06)) * (-1.0 if float(p.seed) < 0.5 else 1.0)
	_flight(ci, p, start, end, bend, dur, age, cols, k, sqp, rb, true)

# One thing flying from a0 to a1 in dur seconds, bowed sideways by bend pixels; its trail behind
# it, then (on a hit) a spark where it lands and its fade.
static func _flight(ci: CanvasItem, p: Dictionary, a0: Vector2, a1: Vector2, bend: float, dur: float, age: float, cols: Array, k: String, sqp: float, rb: float, spark: bool) -> void:
	if age < 0.0:
		return
	var d := (a1 - a0).normalized()
	var nrm := Vector2(-d.y, d.x)
	var at := func(u: float) -> Vector2: return a0.lerp(a1, u) + nrm * sin(u * PI) * bend
	var u := clampf(age / dur, 0.0, 1.0)
	var hit: bool = p.how in ["hit", "resist"]  # resist: a save other than DEX made, it lands greyed
	var fade := 1.0
	if age > dur:
		fade = 1.0 - clampf((age - dur) / AFTER, 0.0, 1.0)
	elif not hit and u > 0.7:
		fade = 1.0 - (u - 0.7) / 0.3 * 0.7  # off course: it fades as it goes
	if fade <= 0.0:
		if k == "spell" and spark and hit and age >= dur:
			_burst(ci, a1, p, cols, clampf((age - dur) / BURST, 0.0, 1.0), rb, sqp)  # the bolt's gone; its burst plays on
		return
	var tail := 0.45 if k in ["missiles", "spell"] else 0.38
	var burning: bool = str(p.glow) != "" and not (k in ["missiles", "spell"])  # Flame Arrows
	var pts := PackedVector2Array()
	var cs := PackedColorArray()
	var glow := PackedColorArray()
	for i in 12:
		var uu := maxf(0.0, u - tail) + (u - maxf(0.0, u - tail)) * i / 11.0
		pts.append(at.call(uu))
		var f := float(i) / 11.0
		cs.append(Color(cols[1] if burning else cols[0], f * f * 0.95 * fade))
		glow.append(Color(cols[0], f * f * (0.55 if burning else 0.4) * fade))
	var magic: bool = k in ["missiles", "spell"] or str(p.glow) != ""
	if pts[0].distance_to(pts[11]) > 1.0:
		ci.draw_polyline_colors(pts, glow, (16.0 if burning else (13.0 if magic else 8.0)) * K.S, true)
		ci.draw_polyline_colors(pts, cs, (5.0 if magic else 3.0) * K.S, true)
	var head: Vector2 = at.call(u)
	var dir: Vector2 = (at.call(minf(1.0, u + 0.02)) - at.call(maxf(0.0, u - 0.02))).normalized() if u > 0.0 else d
	if burning:
		# Embers off a burning arrow (Flame Arrows): sparks along the trail, flickering, drifting.
		for i in 10:
			var q: Vector2 = at.call(maxf(0.0, u - 0.035 * (i + 1)))
			var fl := 0.5 + 0.5 * sin(age * 40.0 + i * 1.7)
			ci.draw_circle(q + nrm * sin(i * 2.3 + age * 9.0) * 6.0 * K.S, (2.0 + fl * 2.0) * K.S, Color(cols[1] if i % 2 == 0 else cols[0], 0.85 * fade * (1.0 - i / 10.0)))
	if k == "spell":
		# A bolt: sparks shed along its trail, and a pointed head (Fire Bolt's flame, Guiding Bolt's light).
		for i in 9:
			var q: Vector2 = at.call(maxf(0.0, u - 0.04 * (i + 1)))
			var fl := 0.5 + 0.5 * sin(age * 38.0 + i * 2.1)
			ci.draw_circle(q + nrm * sin(i * 2.7 + age * 11.0) * (3.0 + i) * K.S, (1.5 + fl * 2.0) * K.S * (1.0 - i / 12.0), Color(cols[1] if i % 2 == 0 else cols[0], 0.9 * fade * (1.0 - i / 9.0)))
		var hs := maxf(7.0 * K.S, sqp * 0.2)
		ci.draw_circle(head, hs * 1.6, Color(cols[0], 0.3 * fade))
		ci.draw_colored_polygon(PackedVector2Array([head + dir * hs * 1.5, head + Vector2(-dir.y, dir.x) * hs * 0.75, head - dir * hs * 1.4, head - Vector2(-dir.y, dir.x) * hs * 0.75]), Color(cols[0], 0.95 * fade))
		ci.draw_circle(head, hs * 0.6, Color(cols[1], fade))
	elif k == "missiles":
		ci.draw_circle(head, 9.0 * K.S, Color(cols[0], 0.35 * fade))
		ci.draw_circle(head, 4.5 * K.S, Color(cols[1], 0.95 * fade))
	elif k == "stone" or k == "shot":
		var sr := maxf(4.0 * K.S, sqp * 0.1)
		ci.draw_circle(head, sr * 1.9, Color(1, 0.96, 0.86, 0.3 * fade))
		ci.draw_circle(head, sr, Color(0.08, 0.08, 0.09, fade))
		ci.draw_circle(head - Vector2(sr, sr) * 0.15, sr * 0.75, Color(0.66, 0.64, 0.6, fade))
	elif k.begins_with("throw_"):
		var w := k.substr(6)
		var L := maxf(14.0, sqp * {"axe": 0.75, "dagger": 0.6, "hammer": 0.7, "spear": 1.3}.get(w, 0.7))
		var spin := 0.0 if w == "spear" else age * 17.0  # a javelin flies point first
		var c0 := head - (dir.rotated(spin) * L * (0.5 if w != "spear" else 1.0))
		_weapon(ci, w if w != "dagger" else "sword", L, c0, dir.angle() + spin, 1.0, fade, _halo(p, cols))
	else:
		var L := maxf(12.0, sqp * {"arrow": 0.8, "bolt": 0.58, "dart": 0.45}.get(k, 0.7))
		_weapon(ci, k if k != "dart" else "arrow", L, head - dir * L, dir.angle(), 1.0, fade, _halo(p, cols))
	if spark and hit and age >= dur:
		if k == "spell":
			_burst(ci, a1, p, cols, clampf((age - dur) / BURST, 0.0, 1.0), rb, sqp)
		else:
			_spark(ci, a1, cols, clampf((age - dur) / AFTER, 0.0, 1.0), rb, p.crit)

# A beam from a0 to a1: there in a flash, held, then gone; crackling (Eldritch Blast, Witch Bolt)
# or a straight ray with glints (Ray of Frost, Scorching Ray). On a hit, the burst at `at`.
static func _beam(ci: CanvasItem, p: Dictionary, a0: Vector2, a1: Vector2, at: Vector2, dur: float, age: float, cols: Array, sqp: float, rb: float) -> void:
	if age < 0.0:
		return
	var hit: bool = p.how in ["hit", "resist"]
	var grow := clampf(age / (dur * 0.45), 0.0, 1.0)
	var fade := 1.0 - clampf((age - dur) / (BURST * 0.6), 0.0, 1.0)
	if not hit:
		fade *= 1.0 - clampf((age - dur * 0.6) / dur, 0.0, 0.7)
	var d := (a1 - a0).normalized()
	var nrm := Vector2(-d.y, d.x)
	var head := a0.lerp(a1, grow)
	var dark: Color = SpellFx.ramp(str(p.glow))[0] if str(p.glow) != "" else cols[0]
	if fade > 0.0:
		if str(p.look) == "crackle":
			# Jagged, jumping a few times a second; small forks off it.
			var rng := RandomNumberGenerator.new()
			rng.seed = hash(str(p.id)) + int(age * 22.0)
			var pts := PackedVector2Array()
			var n := 12
			for i in n + 1:
				var f := float(i) / n
				var j := 0.0 if i == 0 or i == n else rng.randf_range(-1.0, 1.0) * sqp * 0.14
				pts.append(a0.lerp(head, f) + nrm * j)
			ci.draw_polyline(pts, Color(dark, 0.45 * fade), 12.0 * K.S, true)
			ci.draw_polyline(pts, Color(cols[0], 0.9 * fade), 5.0 * K.S, true)
			ci.draw_polyline(pts, Color(cols[1], fade), 2.0 * K.S, true)
			for i in 3:
				var q := pts[rng.randi_range(2, n - 2)]
				ci.draw_line(q, q + (nrm * rng.randf_range(-1.0, 1.0) + d * 0.4).normalized() * sqp * rng.randf_range(0.2, 0.4), Color(cols[0], 0.8 * fade), 2.0 * K.S, true)
		else:
			var w := 1.0 + 0.15 * sin(age * 40.0)
			ci.draw_line(a0, head, Color(dark, 0.35 * fade), 14.0 * K.S * w, true)
			ci.draw_line(a0, head, Color(cols[0], 0.85 * fade), 6.0 * K.S * w, true)
			ci.draw_line(a0, head, Color(cols[1], fade), 2.0 * K.S, true)
			var L := a0.distance_to(head)
			for i in 7:
				# Glints drifting along it (a frost ray's ice, a scorching ray's sparks).
				var f := fmod(i * 0.143 + age * 1.6, 1.0)
				var q := a0 + d * L * f + nrm * sin(i * 3.1 + age * 9.0) * sqp * 0.1
				var g := maxf(3.0 * K.S, sqp * 0.07)
				ci.draw_line(q - d * g, q + d * g, Color(cols[1], 0.9 * fade), 1.6 * K.S, true)
				ci.draw_line(q - nrm * g, q + nrm * g, Color(cols[1], 0.9 * fade), 1.6 * K.S, true)
		ci.draw_circle(a0, maxf(5.0 * K.S, sqp * 0.12), Color(cols[1], 0.7 * fade))  # where it leaves the caster
	if hit and age >= dur:
		_burst(ci, at, p, cols, clampf((age - dur) / BURST, 0.0, 1.0), rb, sqp)

# A spell's burst on its target, by its damage type (f: 0 → 1 over BURST): fire flares, force
# hexagons, ice shards, forked sparks, thunder rings, a radiant star, necrotic wisps drawn in, an
# acid or poison splash, psychic ripples. A critical hit: bigger, with a ring.
static func _burst(ci: CanvasItem, at: Vector2, p: Dictionary, cols: Array, f: float, rb: float, sqp: float) -> void:
	if f >= 1.0:
		return
	var crit: bool = p.get("crit", false)
	var big := 1.25 if crit else 1.0  # not over the name under the token
	var r := maxf(rb * 1.15, 14.0 * K.S) * big
	var al := 1.0 - f * f
	var dark: Color = SpellFx.ramp(str(p.glow))[0] if str(p.glow) != "" else cols[0]
	var spin := float(p.seed) * TAU
	var ease := 1.0 - pow(1.0 - f, 3.0)
	match str(p.glow):
		"fire":
			for i in 12:
				var ang := spin + i * TAU / 12.0
				var l := r * (0.4 + 0.9 * ease) * (1.0 if i % 2 == 0 else 0.7)
				ci.draw_line(at, at + Vector2.from_angle(ang) * l, Color(cols[0], al), 4.0 * K.S, true)
			for i in 8:
				ci.draw_circle(at + Vector2.from_angle(spin + i * 0.8) * r * (0.3 + 1.2 * ease), 2.5 * K.S, Color(cols[1], al))
			ci.draw_circle(at, r * 0.45 * (1.0 - f * 0.6), Color(dark, 0.8 * al))
			ci.draw_circle(at, r * 0.25 * (1.0 - f * 0.6), Color(cols[1], al))
		"force":
			for k in 2:
				var R := r * (0.55 + 0.35 * k + 0.4 * ease)
				var pts := PackedVector2Array()
				for i in 7:
					pts.append(at + Vector2.from_angle(spin + f * (1.0 - 2.0 * k) + i * TAU / 6.0) * R)
				ci.draw_polyline(pts, Color(cols[1] if k == 0 else cols[0], al), (3.5 - k) * K.S, true)
			ci.draw_circle(at, r * 0.3 * (1.0 - f), Color(cols[0], 0.6 * al))
		"cold":
			for i in 8:
				var ang := spin + i * TAU / 8.0
				var tip := at + Vector2.from_angle(ang) * r * (0.5 + 0.7 * ease) * (1.0 if i % 2 == 0 else 0.75)
				var base := at + Vector2.from_angle(ang) * r * 0.2
				var sd := Vector2.from_angle(ang + PI / 2.0) * r * 0.1
				ci.draw_colored_polygon(PackedVector2Array([tip, base + sd, base - sd]), Color(cols[1], al))
			ci.draw_circle(at, r * 0.3, Color(cols[0], 0.5 * al))
		"lightning":
			var rng := RandomNumberGenerator.new()
			rng.seed = hash(str(p.id)) + int(f * 14.0)
			for i in 6:
				var ang := spin + i * TAU / 6.0 + rng.randf_range(-0.3, 0.3)
				var pts := PackedVector2Array([at])
				for s in 4:
					pts.append(at + Vector2.from_angle(ang + rng.randf_range(-0.5, 0.5)) * r * (0.3 + 0.3 * s) * (0.6 + 0.6 * ease))
				ci.draw_polyline(pts, Color(cols[1], al), 2.2 * K.S, true)
			ci.draw_circle(at, r * 0.3 * (1.0 - f), Color(cols[0], 0.8 * al))
		"thunder", "psychic":
			for k in 3:
				var g := clampf(ease * 1.3 - k * 0.2, 0.0, 1.0)
				if g > 0.0:
					ci.draw_arc(at, r * (0.3 + 0.9 * g), 0.0, TAU, 32, Color(cols[1] if k == 0 else cols[0], al * (1.0 - g * 0.6)), (3.0 - k * 0.6) * K.S, true)
		"radiant":
			var L := r * (0.6 + 0.8 * ease)
			for i in 4:
				var ang := spin * 0.25 + i * PI / 2.0
				var a := Vector2.from_angle(ang)
				var sd := Vector2.from_angle(ang + PI / 2.0) * r * 0.12
				ci.draw_colored_polygon(PackedVector2Array([at + a * L, at + sd, at - sd]), Color(cols[1], al))
			ci.draw_arc(at, r * (0.4 + 0.5 * ease), 0.0, TAU, 32, Color(cols[0], 0.7 * al), 2.0 * K.S, true)
			ci.draw_circle(at, r * 0.25, Color(cols[1], al))
		"necrotic":
			for i in 7:
				var ang := spin + i * TAU / 7.0 + f * 2.0
				ci.draw_circle(at + Vector2.from_angle(ang) * r * (1.1 - 0.8 * ease), r * 0.16 * (1.0 - f * 0.5), Color(dark, 0.85 * al))
				ci.draw_circle(at + Vector2.from_angle(ang) * r * (1.1 - 0.8 * ease), r * 0.07, Color(cols[0], al))
			ci.draw_circle(at, r * 0.35 * ease, Color(dark, 0.6 * al))
		"acid", "poison":
			for i in 9:
				var ang := spin + i * TAU / 9.0
				var q := at + Vector2.from_angle(ang) * r * (0.3 + 0.9 * ease) + Vector2(0, r * 0.3 * f * f)
				ci.draw_circle(q, r * (0.12 if i % 2 == 0 else 0.08), Color(cols[0], al))
			ci.draw_circle(at, r * 0.45 * (1.0 - f * 0.4), Color(dark, 0.55 * al))
		_:
			_spark(ci, at, cols, f, rb, crit)
			return
	if crit:
		ci.draw_arc(at, r * (0.7 + f), 0.0, TAU, 32, Color(cols[1], al * 0.8), 2.0 * K.S, true)

# A swing round the attacker: the weapon from its rim, its trail behind (a ring's piece, bright at
# the weapon). The blade, or the axe's head, leads the way it moves.
static func _swing(ci: CanvasItem, p: Dictionary, A: Vector2, B: Vector2, ra: float, rb: float, sqp: float, age: float) -> void:
	var k := str(p.kind)
	var th := (B - A).angle()
	var sg := -1.0 if k == "sword" and float(p.seed) > 0.62 else 1.0  # now and then a backhand
	var a0 := th - 1.25 * sg
	var a1 := th + 0.8 * sg
	if k == "axe":
		a0 = th - 1.9
		a1 = th + 0.15
	elif k in ["club", "mace", "hammer"]:
		a0 = th - 1.1
		a1 = th + 0.08
	var u := clampf(age / SWING, 0.0, 1.0)
	var s := 1.0 - (1.0 - u) * (1.0 - u) if k == "sword" else u * u  # a slash snaps out; a heavy blow gathers
	var a := lerpf(a0, a1, s)
	var reach := maxf(A.distance_to(B) - ra * 0.8 + rb * (0.55 if k == "sword" else 0.15), sqp * 0.8)
	var fade := 1.0 - clampf((age - SWING) / AFTER, 0.0, 1.0)
	var cols := _cols(p)
	var miss: bool = p.how == "miss"
	_crescent(ci, A, ra * 0.8 + reach * 0.35, ra * 0.8 + reach, maxf(a0, a - 1.5) if sg > 0 else minf(a0, a + 1.5), a, cols, (0.55 if miss else 1.0) * fade)
	var pivot := A + Vector2.from_angle(a) * ra * 0.8
	_weapon(ci, k, reach, pivot, a, sg, fade * (0.6 if miss else 1.0), _halo(p, cols))
	if not miss and age >= p.hit_t:
		_spark(ci, B - (B - A).normalized() * rb * 0.35, cols, clampf((age - p.hit_t) / AFTER, 0.0, 1.0), rb, p.crit)

# A quarterstaff spun round its middle, between the two, both ends trailing.
static func _spin(ci: CanvasItem, p: Dictionary, A: Vector2, B: Vector2, rb: float, sqp: float, age: float) -> void:
	var th := (B - A).angle()
	var C := A.lerp(B, 0.5)
	var L := maxf(A.distance_to(B) * 1.05, sqp * 1.2)
	var u := clampf(age / SWING, 0.0, 1.0)
	var a := lerpf(th - 2.4, th + 0.45, 1.0 - (1.0 - u) * (1.0 - u))
	var fade := 1.0 - clampf((age - SWING) / AFTER, 0.0, 1.0)
	var cols := _cols(p)
	var miss: bool = p.how == "miss"
	for half: float in [0.0, PI]:
		_crescent(ci, C, L * 0.28, L * 0.5, maxf(th - 2.4, a - 1.4) + half, a + half, cols, (0.5 if miss else 0.9) * fade)
	_weapon(ci, "staff", L, C, a, 1.0, fade * (0.6 if miss else 1.0), _halo(p, cols))
	if not miss and age >= p.hit_t:
		_spark(ci, B - (B - A).normalized() * rb * 0.35, cols, clampf((age - p.hit_t) / AFTER, 0.0, 1.0), rb, p.crit)

# A thrust: out to the target's rim and back, speed lines behind it.
static func _stab(ci: CanvasItem, p: Dictionary, A: Vector2, B: Vector2, ra: float, rb: float, sqp: float, age: float) -> void:
	var k := str(p.kind)
	var d := (B - A).normalized()
	var miss: bool = p.how == "miss"
	var L := maxf(14.0, sqp * {"spear": 1.35, "rapier": 1.1, "dagger": 0.6}.get(k, 1.0))
	var tip_to := B - d * rb * (0.2 if not miss else -0.1) + (Vector2(-d.y, d.x) * rb * 1.1 if miss else Vector2.ZERO)
	var g1 := tip_to - (tip_to - A).normalized() * L
	var g0 := A + d * ra * 0.2 - d * L * 0.35
	var u := clampf(age / SWING, 0.0, 1.0)
	var ext := 1.0 - pow(1.0 - minf(1.0, u / 0.75), 3.0)
	if age > SWING:
		ext = 1.0 - smoothstep(0.15, 1.0, (age - SWING) / AFTER)
	var grip := g0.lerp(g1, ext)
	var ang := (tip_to - A).angle()
	var fade := 1.0 - clampf((age - SWING) / AFTER, 0.0, 1.0) * 0.8
	var cols := _cols(p)
	if age < SWING:
		var dd := Vector2.from_angle(ang)
		for i in 3:
			var o := Vector2(-dd.y, dd.x) * (i - 1) * 5.0 * K.S
			ci.draw_line(grip + o - dd * L * 0.1, grip + o - dd * L * (0.1 + 0.5 * u), Color(cols[1], 0.55), 1.6 * K.S, true)
	_weapon(ci, k if k != "dagger" else "sword", L, grip, ang, 1.0, fade * (0.6 if miss else 1.0), _halo(p, cols))
	if not miss and age >= p.hit_t:
		_spark(ci, B - d * rb * 0.25, cols, clampf((age - p.hit_t) / AFTER, 0.0, 1.0), rb, p.crit)

# A monster's claws (three rakes across the target) or bite (jaws closing on it). A miss: beside it, greyed.
static func _natural(ci: CanvasItem, p: Dictionary, A: Vector2, B: Vector2, rb: float, age: float) -> void:
	var d := (B - A).normalized()
	var nrm := Vector2(-d.y, d.x)
	var miss: bool = p.how == "miss"
	var C := B + (nrm * rb * 1.25 if miss else Vector2.ZERO)
	var u := clampf(age / SWING, 0.0, 1.0)
	var fade := 1.0 - clampf((age - SWING) / AFTER, 0.0, 1.0)
	var red := Color(0.92, 0.24, 0.2) if not miss else Color(0.55, 0.55, 0.58)
	var white := Color(1, 0.97, 0.95) if not miss else Color(0.8, 0.8, 0.82)
	if str(p.kind) == "claw":
		var ax := d.rotated(-0.75)  # raked across, top to bottom
		var off := Vector2(-ax.y, ax.x)
		for i in 3:
			var g := clampf(u * 1.5 - i * 0.18, 0.0, 1.0)
			if g <= 0.0:
				continue
			var s0 := C - ax * rb * 0.95 + off * (i - 1) * rb * 0.36
			var pts := PackedVector2Array()
			for j in 9:
				var f := g * j / 8.0
				pts.append(s0 + ax * rb * 1.9 * f + off * sin(f * PI) * rb * 0.14)
			ci.draw_polyline(pts, Color(red, 0.9 * fade), 4.5 * K.S, true)
			ci.draw_polyline(pts, Color(white, fade), 1.8 * K.S, true)
	else:
		var gap := rb * (0.95 - 0.8 * (1.0 - (1.0 - u) * (1.0 - u)))
		for sd: float in [-1.0, 1.0]:
			var jaw := PackedVector2Array()
			for j in 9:
				var f := j / 8.0
				jaw.append(C + nrm * (f - 0.5) * rb * 1.8 + d * sd * (gap + sin(f * PI) * rb * 0.25))
			ci.draw_polyline(jaw, Color(0.1, 0.1, 0.1, 0.8 * fade), 6.0 * K.S, true)
			ci.draw_polyline(jaw, Color(white, fade), 3.0 * K.S, true)
			for j in 5:
				var f := (j + 0.5) / 5.0
				var q := C + nrm * (f - 0.5) * rb * 1.8 + d * sd * (gap + sin(f * PI) * rb * 0.25)
				ci.draw_colored_polygon(PackedVector2Array([q - nrm * rb * 0.09, q + nrm * rb * 0.09, q - d * sd * rb * 0.24]), Color(white, fade))
		if not miss and u >= 1.0:
			ci.draw_circle(C, rb * 0.3 * fade, Color(red, 0.35 * fade))

# A blow with no weapon (a slam, a fist, a tail) or a spell's touch: a lunge's streak, then rings.
static func _slam(ci: CanvasItem, p: Dictionary, A: Vector2, B: Vector2, ra: float, rb: float, age: float) -> void:
	var d := (B - A).normalized()
	var cols := _cols(p)
	var miss: bool = p.how == "miss"
	var u := clampf(age / (SWING * 0.7), 0.0, 1.0)
	var s := A + d * ra
	var e := B - d * rb * (0.5 if not miss else -0.6) + (Vector2(-d.y, d.x) * rb if miss else Vector2.ZERO)
	var tail := s.lerp(e, maxf(0.0, u - 0.5))
	var head := s.lerp(e, u)
	var f0 := 1.0 - clampf((age - SWING) / AFTER, 0.0, 1.0)
	if head.distance_to(tail) > 1.0:
		ci.draw_line(tail, head, Color(cols[0], 0.35 * f0), 9.0 * K.S, true)
		ci.draw_line(tail, head, Color(cols[1], 0.8 * f0), 3.0 * K.S, true)
	if miss or age < SWING * 0.7:
		return
	var f := clampf((age - SWING * 0.7) / (AFTER + SWING * 0.3), 0.0, 1.0)
	for i in 2:
		var rr := rb * (0.35 + f * (1.0 + i * 0.5))
		ci.draw_arc(e, rr, 0.0, TAU, 32, Color(cols[1], (1.0 - f) * (0.9 - i * 0.35)), (4.0 - i * 1.5) * K.S, true)
	if p.crit:
		ci.draw_arc(e, rb * (0.6 + f * 2.2), 0.0, TAU, 40, Color(cols[0], (1.0 - f) * 0.6), 2.5 * K.S, true)

# The trail of a swing: a piece of ring from b0 to b1 (radians), faint at b0, bright at b1.
static func _crescent(ci: CanvasItem, C: Vector2, r0: float, r1: float, b0: float, b1: float, cols: Array, alpha: float) -> void:
	if absf(b1 - b0) < 0.02 or alpha <= 0.0:
		return
	var n := 18
	var edge := PackedVector2Array()
	var ecol := PackedColorArray()
	for i in n:
		var t0 := float(i) / n
		var t1 := float(i + 1) / n
		var c0 := lerpf(b0, b1, t0)
		var c1 := lerpf(b0, b1, t1)
		var ri0 := lerpf(r1 - (r1 - r0) * 0.45, r0, t0)  # thin at the tail, full at the weapon
		var ri1 := lerpf(r1 - (r1 - r0) * 0.45, r0, t1)
		var q := PackedVector2Array([C + Vector2.from_angle(c0) * ri0, C + Vector2.from_angle(c0) * r1, C + Vector2.from_angle(c1) * r1, C + Vector2.from_angle(c1) * ri1])
		var a0 := pow(t0, 1.5) * 0.75 * alpha
		var a1 := pow(t1, 1.5) * 0.75 * alpha
		ci.draw_primitive(q, PackedColorArray([Color(cols[0], a0 * 0.4), Color(cols[0], a0), Color(cols[0], a1), Color(cols[0], a1 * 0.4)]), PackedVector2Array())
		edge.append(C + Vector2.from_angle(c0) * (r1 - 1.5 * K.S))
		ecol.append(Color(cols[1], t0 * t0 * alpha))
	edge.append(C + Vector2.from_angle(b1) * (r1 - 1.5 * K.S))
	ecol.append(Color(cols[1], alpha))
	var soft := PackedColorArray()
	for c in ecol:
		soft.append(Color(c, c.a * 0.3))
	ci.draw_polyline_colors(edge, soft, 8.0 * K.S, true)
	ci.draw_polyline_colors(edge, ecol, 2.8 * K.S, true)

# Where it struck: rays out from a bright middle, growing as they fade (f: 0 → 1); bigger on a crit.
static func _spark(ci: CanvasItem, at: Vector2, cols: Array, f: float, rb: float, crit: bool) -> void:
	if f >= 1.0:
		return
	var big := 1.5 if crit else 1.0
	var r := maxf(rb * 0.55, 8.0 * K.S) * big
	var al := 1.0 - f
	for i in 8:
		var ang := i * TAU / 8.0 + 0.3
		var l := r * (0.5 + 0.7 * f) * (1.0 if i % 2 == 0 else 0.6)
		ci.draw_line(at + Vector2.from_angle(ang) * r * 0.15, at + Vector2.from_angle(ang) * l, Color(cols[1], al), 2.2 * K.S, true)
	ci.draw_circle(at, r * 0.3 * (1.0 - f * 0.5), Color(cols[0], 0.85 * al))
	if crit:
		ci.draw_arc(at, r * (0.6 + f), 0.0, TAU, 32, Color(cols[1], al * 0.8), 2.0 * K.S, true)

# ---------- the weapons, drawn from the grip (0) along +x to the tip (L); the leading side is +y ----------

static func _quad(x0: float, x1: float, hw: float) -> PackedVector2Array:
	return PackedVector2Array([Vector2(x0, -hw), Vector2(x1, -hw), Vector2(x1, hw), Vector2(x0, hw)])

static func _pv(xy: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in range(0, xy.size(), 2):
		out.append(Vector2(xy[i], xy[i + 1]))
	return out

static func _circle(c: Vector2, r: float, n := 10) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in n:
		out.append(c + Vector2.from_angle(TAU * i / n) * r)
	return out

# [polygon, colour] for each part.
static func shape(kind: String, L: float) -> Array:
	var wood := Color(0.73, 0.55, 0.35)
	var dark_wood := Color(0.42, 0.27, 0.15)
	var steel := Color(0.85, 0.87, 0.91)
	var gold := Color(0.76, 0.64, 0.36)
	match kind:
		"sword":
			return [[_quad(0, L * 0.18, maxf(L * 0.035, 1.5)), dark_wood], [_quad(L * 0.17, L * 0.21, L * 0.11), gold],
				[_pv([L * 0.21, -L * 0.06, L * 0.86, -L * 0.055, L, 0.0, L * 0.86, L * 0.055, L * 0.21, L * 0.06]), steel]]
		"axe":
			var head := [Vector2(L * 0.72, -L * 0.03), Vector2(L * 0.70, L * 0.12)]
			for i in 9:  # the blade's edge, bulging out on the leading side
				var t := i / 8.0
				head.append(Vector2(L * (0.58 + 0.42 * t), L * (0.30 + 0.09 * sin(t * PI))))
			head.append_array([Vector2(L * 0.92, L * 0.12), Vector2(L * 0.90, -L * 0.03), Vector2(L * 0.84, -L * 0.08), Vector2(L * 0.78, -L * 0.03)])
			return [[_quad(0, L * 0.95, maxf(L * 0.03, 1.5)), wood], [PackedVector2Array(head), steel]]
		"club":
			var pts := PackedVector2Array()
			for i in 9:
				var t := i / 8.0
				pts.append(Vector2(L * t, -(L * 0.035 + t * t * L * 0.1)))
			for i in range(8, -1, -1):
				var t := i / 8.0
				pts.append(Vector2(L * t, L * 0.035 + t * t * L * 0.1))
			return [[pts, wood]]
		"mace":
			var flanges := PackedVector2Array()
			for i in 8:
				var ang := TAU * i / 8.0
				flanges.append(Vector2(L * 0.88, 0) + Vector2.from_angle(ang) * L * (0.15 if i % 2 == 0 else 0.09))
			return [[_quad(0, L * 0.82, maxf(L * 0.03, 1.5)), wood], [flanges, steel]]
		"hammer":
			return [[_quad(0, L * 0.9, maxf(L * 0.03, 1.5)), wood], [_pv([L * 0.8, -L * 0.17, L * 0.98, -L * 0.17, L * 0.98, L * 0.17, L * 0.8, L * 0.17]), steel]]
		"staff":
			return [[_quad(-L * 0.5, L * 0.5, maxf(L * 0.022, 1.5)), wood], [_quad(L * 0.45, L * 0.52, L * 0.04), gold], [_quad(-L * 0.52, -L * 0.45, L * 0.04), gold]]
		"spear":
			return [[_quad(0, L * 0.8, maxf(L * 0.022, 1.5)), wood], [_pv([L * 0.76, -L * 0.06, L * 0.88, -L * 0.05, L, 0.0, L * 0.88, L * 0.05, L * 0.76, L * 0.06]), steel]]
		"rapier":
			return [[_quad(0, L * 0.14, maxf(L * 0.03, 1.5)), dark_wood], [_quad(L * 0.13, L * 0.17, L * 0.09), gold],
				[_pv([L * 0.17, -maxf(L * 0.02, 1.2), L, 0.0, L * 0.17, maxf(L * 0.02, 1.2)]), steel]]
		"arrow":
			return [[_quad(0, L * 0.84, maxf(L * 0.028, 1.2)), Color(0.84, 0.69, 0.49)], [_pv([L * 0.78, -L * 0.1, L, 0.0, L * 0.78, L * 0.1]), steel],
				[_pv([0.0, -L * 0.02, L * 0.2, -L * 0.02, L * 0.08, -L * 0.13, -L * 0.05, -L * 0.13]), Color(0.88, 0.27, 0.24)],
				[_pv([0.0, L * 0.02, L * 0.2, L * 0.02, L * 0.08, L * 0.13, -L * 0.05, L * 0.13]), Color(0.88, 0.27, 0.24)]]
		"bolt":
			return [[_quad(0, L * 0.8, maxf(L * 0.045, 1.5)), Color(0.6, 0.45, 0.3)], [_pv([L * 0.74, -L * 0.12, L, 0.0, L * 0.74, L * 0.12]), steel],
				[_pv([0.0, -L * 0.03, L * 0.16, -L * 0.03, L * 0.1, -L * 0.12, -L * 0.02, -L * 0.12]), Color(0.75, 0.75, 0.78)],
				[_pv([0.0, L * 0.03, L * 0.16, L * 0.03, L * 0.1, L * 0.12, -L * 0.02, L * 0.12]), Color(0.75, 0.75, 0.78)]]
	return []

# The weapon at `at` (its grip; a staff's middle), pointing along ang; mirror -1 puts its leading
# side the other way (a backhand). A light halo and a dark edge, so it reads on any map.
# The halo round a weapon: warm white for a plain one; its damage's colour for a magic one
# (Spiritual Weapon's force, a burning arrow).
static func _halo(p: Dictionary, cols: Array) -> Color:
	return Color(cols[1], 0.6) if str(p.glow) != "" and p.how != "miss" else Color(1.0, 0.96, 0.86, 0.3)

static func _weapon(ci: CanvasItem, kind: String, L: float, at: Vector2, ang: float, mirror: float, alpha: float, halo := Color(1.0, 0.96, 0.86, 0.3)) -> void:
	var parts := shape(kind, L)
	if parts.is_empty() or alpha <= 0.0:
		return
	ci.draw_set_transform(at, ang, Vector2(1.0, mirror))
	for pc in parts:
		var ring: PackedVector2Array = (pc[0] as PackedVector2Array).duplicate()
		ring.append(ring[0])
		ci.draw_polyline(ring, Color(halo, halo.a * alpha), (6.0 if halo.a < 0.5 else 9.0) * K.S, true)
	for pc in parts:
		var ring: PackedVector2Array = (pc[0] as PackedVector2Array).duplicate()
		ring.append(ring[0])
		ci.draw_polyline(ring, Color(0.05, 0.05, 0.06, 0.9 * alpha), 2.6 * K.S, true)
	for pc in parts:
		ci.draw_colored_polygon(pc[0], Color(pc[1], alpha))
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
