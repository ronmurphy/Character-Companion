# Light and Continual Flame, cast by a player (the user, 2026-12-30: "light and continual flame should take effect when the
# caster starts it, within rules (again, magical darkness, etc) and the caster should be able to cancel it by choice or by
# the time system we have"). TASKLIST.md has the design.
#   On something they hold: their token's light. Light burns an hour as a torch does (core/gear_use.gd light_on: a record of
#   kind "light"); a Flame is ch.state.flame {k, on} (on false: covered).
#   On something somebody else has, or at a spot: one of the map's lights, with an id (core/walls.gd clean_lights): {at, k,
#   id, by: the caster's device|character, who, on: the token it goes with}, and a record of kind "glow" on the caster's
#   sheet. tick() compares the two on the caster's device; the host keeps the map's (take), and puts a Light out when its
#   hour is over with the caster's app closed (burn_down; till: by the DM's clock).
# "flame+": a Flame cast at level 3 or more, which a Darkness doesn't end.
extends RefCounted

const U := preload("res://core/util.gd")
const ItemPlay := preload("res://core/item_play.gd")
const GearUse := preload("res://core/gear_use.gd")
const Walls := preload("res://core/walls.gd")
const MP := preload("res://core/map_photo.gd")
const Clock := preload("res://core/clock.gd")

const NAMES := {"light": "Light", "flame": "Continual Flame", "flame+": "Continual Flame"}
const AGAIN := 3000  # ms: not on the map yet, asked for again

static func kind(spell: String, lv: int) -> String:
	return "light" if spell == "Light" else ("flame+" if lv >= 3 else "flame")

# One of the map's lights that a player cast (the DM's own have no id).
static func cast_one(l) -> bool:
	return l is Dictionary and str(l.get("id", "")) != "" and NAMES.has(str(l.get("k", "")))

static func by_me(net) -> String:
	return "%s|%s" % [net.my_id(), str(net.ch.get("id", ""))]

static func glows(ch: Dictionary) -> Array:
	return ItemPlay.records(ch).filter(func(r): return str(r.get("kind", "")) == "glow")

# "The spell ends if you cast it again" (both years): the Light that's out there, not the one held.
static func end_light(ch: Dictionary) -> void:
	for r in glows(ch):
		if str(r.k) == "light":
			ItemPlay.end(ch, str(r.key))

# Cast on what somebody else has (on: their token's id, dev: their device, "" for a creature) or at a spot (at, in squares).
# where: "on Kell's things", "on the floor", for the row's words.
static func put(net, k: String, on: String, dev: String, at: Vector2, where: String) -> void:
	var ch: Dictionary = net.ch
	if k == "light":
		end_light(ch)
		if str(GearUse.light_of(ch).get("k", "")) == "light":
			hold_out(net, ch)
	var id := "%x" % randi()
	ItemPlay._put(ch, ItemPlay.all_on(ch) + [{"key": "glow:" + id, "kind": "glow", "id": "", "gid": id, "name": NAMES[k], "fam": "glow:" + id, "k": k, "where": where,
		"at": int(Time.get_unix_time_from_system()), "fight": "", "round": 0, "rounds": 0, "hours": 1 if k == "light" else 0, "map": net.shared_file, "to": on, "dev": dev,
		"sq": [at.x, at.y], "up": false, "miss": 0, "e": {"text": "It shines %s." % where}}])
	tick(net)

# What burns on what I hold is out: my token shows what else I have that shines, a Flame or a blade.
static func hold_out(net, ch: Dictionary) -> void:
	GearUse.light_off(ch)
	show_own(net, ch)

static func show_own(net, ch: Dictionary) -> void:
	if net != null and net.role != "" and not net.is_dm():
		net.light_my_token(net._own_light(ch))
		net._clock_told()

# The time left for the sun's badge and the Light button, short ("58m", "1h"); "" without the DM's clock or an end.
static func badge(ch: Dictionary, r: Dictionary) -> String:
	var secs := Clock.item_secs(r)
	var k := "item:" + str(r.get("key", ""))
	if secs <= 0 or not Clock.holds(ch, k):
		return ""
	var m := ceili(maxi(0, Clock.left_of(ch, k, secs)) / 60.0)
	return "%dh" % (m / 60) if m >= 60 and m % 60 == 0 else "%dm" % m if m < 60 else "%dh%02d" % [m / 60, m % 60]

# What the DM's Undo leaves of the map's lights: their own as they were (was), the players' as they are now.
static func undone(now: Array, was: Array) -> Array:
	return was.filter(func(l): return not cast_one(l)) + now.filter(cast_one)

# Dispelled by a Darkness on the map (core/spell_light.gd clashes; id: the map's light, or "held"): off my sheet. Its name.
static func dispelled(net, ch: Dictionary, id: String) -> String:
	if id == "held":
		var k: String = net._burns(ch)
		if k == "light":
			hold_out(net, ch)
		elif k == "flame":
			ch.state.erase("flame")
			show_own(net, ch)
		else:
			return ""
		return NAMES[k]
	for r in glows(ch):
		if str(r.gid) == id:
			ItemPlay.end(ch, str(r.key))
			tick(net)
			return NAMES.get(str(r.k), "")
	return ""

# For the redraw of what shows them (core/table_net.gd _light_ages).
static func times(ch: Dictionary) -> Array:
	return ItemPlay.records(ch).filter(func(r): return str(r.get("kind", "")) in ["light", "glow"]).map(func(r): return badge(ch, r))

# The host: a Light whose hour is over by the clock, a minute after its caster's own app puts it out: that one is closed.
static func burn_down(net) -> void:
	var rec: Dictionary = net.host_rec()
	var c: Dictionary = net.the_clock()
	if rec.is_empty() or c.get("on", false) != true:
		return
	var left := Walls.lights_of(rec).filter(func(l): return not (l is Dictionary) or int(U.num(l.get("till", 0))) <= 0 or int(c.e) < int(U.num(l.till)) + 60)
	if left.size() == Walls.lights_of(rec).size():
		return
	rec["lights"] = left
	MP.touch(rec)
	net._saved()
	net.walls_changed(rec)
	net.map_changed.emit()

static var _asked := {}  # what was last asked of the host: "table's id, light's id, put or off" → when (ms)

static func _ask(net, id: String, m: Dictionary) -> void:
	var k := "%d %s %s" % [net.get_instance_id(), id, m.has("put")]
	var now := Time.get_ticks_msec()
	if now - int(_asked.get(k, -AGAIN)) < AGAIN:
		return
	_asked[k] = now
	net.shine_do(m.merged({"id": id}))

# The caster's device, now and then (core/table_net.gd _check_me) and at each cast or end: the sheet's lights and the map's.
static func tick(net) -> void:
	var rec: Dictionary = net.host_rec() if net.role != "" else {}
	if rec.is_empty() or net.is_dm() or net.ch.is_empty():
		return
	var ch: Dictionary = net.ch
	var by := by_me(net)
	var there := {}
	for l in Walls.lights_of(rec):
		if cast_one(l) and str(l.get("by", "")) == by:
			there[str(l.id)] = true
	var gone := []
	for r in glows(ch):
		var id := str(r.gid)
		var on_map: bool = there.has(id)
		there.erase(id)
		if str(r.map) != net.shared_file:  # another map: it goes with the one who has it
			var its: Array = net.table_tokens().filter(func(tk): return str(r.get("dev", "")) != "" and tk is Dictionary and str(tk.get("owner", "")) == str(r.dev) and not tk.has("of"))
			if its.is_empty():
				continue
			r.merge({"map": net.shared_file, "to": str(its[0].get("id", "")), "up": false, "miss": 0}, true)
		if on_map:
			r["up"] = true
			r["miss"] = 0
		elif r.get("up", false) == true:
			r["miss"] = int(U.num(r.get("miss"))) + 1
			if r.miss >= 2:  # (twice: a map just loaded has none for a moment)
				gone.append(r)
		else:
			_ask(net, id, {"put": {"at": r.sq, "k": str(r.k), "who": net.char_name(ch), "on": str(r.to)}})
	for id in there:  # ended on the sheet
		_ask(net, id, {})
	for r in gone:
		ItemPlay.end(ch, str(r.key))
	if gone.size():
		_said(net, "The DM put out your %s." % " and your ".join(gone.map(func(r): return "%s %s" % [r.name, r.where])))
	_held(net, ch)

# What I hold and my token's light. Ended on the sheet (a rest, cast again elsewhere): out on the map too. Put out by the DM's
# Light tool: over on the sheet, a Flame covered. Only on the token last looked at (blade_light lights a new map's).
static func _held(net, ch: Dictionary) -> void:
	for tk in net.table_tokens():
		if not (tk is Dictionary) or not net._mine_tk(tk) or tk.has("of"):
			continue
		if net._lit_on != "%s|%s" % [net.shared_file, tk.get("id", "")]:
			return
		var has := Walls.token_light(tk)
		var own: String = net._own_light(ch)
		if NAMES.has(has) and own != has:
			net.light_my_token(own)
		elif has == "" and NAMES.has(own):
			net._light_miss += 1
			if net._light_miss >= 2:
				net.light_my_token("")
				_said(net, "The DM put out your light." if own == "light" else "The DM covered your Continual Flame.")
			return
		net._light_miss = 0
		return

static func _said(net, words: String) -> void:
	net._saved()
	if net.is_inside_tree():
		net._tell_sheets(0)
	net.say("light", words, 7.0)

# The host: put one on the map, or off it. Only the sender's own.
static func take(net, dev: String, m: Dictionary) -> void:
	var rec: Dictionary = net.host_rec()
	var id := str(m.get("id", "")).left(24)
	if rec.is_empty() or id == "" or str(m.get("file", "")) != net.shared_file:
		return
	var was := Walls.lights_of(rec)
	var list := was.filter(func(l): return not (cast_one(l) and str(l.id) == id and str(l.get("by", "")).get_slice("|", 0) == dev))
	if m.get("put") is Dictionary:
		var c := Walls.clean_lights([(m.put as Dictionary).merged({"id": id, "by": "%s|%s" % [dev, str(m.get("char", ""))]}, true)])
		if c.is_empty() or not cast_one(c[0]):
			return
		if str(c[0].k) == "light" and net.the_clock().get("on", false) == true:
			c[0]["till"] = int(net.the_clock().e) + 3600
		list.append(c[0])
	if list == was:
		return
	rec["lights"] = list
	MP.touch(rec)
	net._saved()
	net.walls_changed(rec)
	net.map_changed.emit()
