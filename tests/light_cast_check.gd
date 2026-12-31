# Light and Continual Flame light up as they're cast (core/shine.gd): from the sheet's own cast on what you hold, on what
# somebody else has and at a spot, both years; how each ends: End it, cast again, the DM's clock, the DM's Light tool, a
# Darkness; and what must not end one. Through tests/all.sh (light_cast). -- OUT_DIR
extends "res://tests/duet30_cast_check.gd"

const Shine := preload("res://core/shine.gd")
const Walls := preload("res://core/walls.gd")
const Sight := preload("res://core/sight.gd")
const Veils := preload("res://core/veils.gd")
const GearUse := preload("res://core/gear_use.gd")
const SpellLight := preload("res://core/spell_light.gd")
const LightPick := preload("res://ui/light_pick.gd")
const HealPick := preload("res://ui/heal_pick.gd")
const DmDo := preload("res://core/dm_do.gd")
const N := 174

var net
var c := {}
var rec := {}
var sh

func _run() -> void:
	Sub.source_code = "extends \"res://ui/sheet.gd\"\nvar said := \"\"\nvar asks := []\nvar answers := []\nvar spot := {}\nvar card := []\n" \
		+ "func _ask_type(name: String, picks: Array, last: String, words := {}, ask := \"\", hint := \"\") -> String:\n\tasks.append([name, picks, words, hint])\n\treturn str(answers.pop_front()) if answers.size() else \"\"\n" \
		+ "func _veil_ask(sp: Dictionary, lv: int) -> Dictionary:\n\treturn spot\n" \
		+ "func _info_sheet(title: String, col: Color, text: String, buttons: Array) -> Control:\n\tcard = [title, text, buttons]\n\treturn null\n" \
		+ "func _toast(a, b, c = null, d = 4.0, e = null) -> void:\n\tsaid += str(a) + str(b)\n"
	ok("the sheet stand-in reads", Sub.reload() == OK)
	net = Net.get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.save_cb = func(): pass
	for y in ["2014", "2024"]:
		await _held(y)
		await _elsewhere(y)
		await _in_fog(y)
		await _flame(y)
		await _back(y)
	await _back_other()
	await _dark()
	_dm_side()
	await _strip()
	await _rows()
	if ran != N:
		print("FAIL %d checks ran, not %d: one crashed on the way (or N is old)" % [ran, N])
		failed += 1
	print("light_cast: %d failed" % failed)
	quit(1 if failed else 0)

# A player hosts, another device is the DM: the player's cast and the map's lights in one place.
func _table(y: String, place := "dark") -> void:
	if is_instance_valid(sh):
		await _bye(sh)
	c = caster("Wizard", 9, y, [], [sp("Light", y, "Wizard"), sp("Continual Flame", y, "Wizard"), sp("Daylight", y, "Sorcerer")])
	rec = {"map": "res://art/wizard.png", "table": true, "light": place, "grid": {"across": 40, "down": 40, "x": 0.0, "y": 0.0, "w": 0.025, "h": 0.025, "feet": 5}, "walls": [], "tokens": [
		{"id": "e1", "name": "Eri", "me": true, "c": 5, "r": 20}, {"id": "k1", "name": "Kell", "owner": "kell", "c": 6, "r": 20}, {"id": "o1", "name": "Orc", "c": 20, "r": 20, "hp": 15, "hp_max": 15}]}
	c["maps"] = [rec]
	net.role = "host"
	net.make_dm("dmdev")
	net.ch = c
	net.shared_file = "wizard.png"
	net.fight = {}
	net.turn = {}
	net.combat_log = []
	net._lit_on = ""
	net._glow = ""
	net._light_miss = 0
	net.away["kell"] = {"char": "Kell", "name": "Phone", "at": Time.get_ticks_msec()}  # at the table, their screen off
	Shine._asked.clear()
	rec = net.host_rec()
	sh = Sub.new().setup(c)
	root.add_child(sh)
	await _frames()
	_clock(0)
	net.blade_light(c)

func _clock(add: int) -> void:
	Shine._asked.clear()  # (as if the 3 seconds between two askings had passed)
	var k: Dictionary = net.the_clock().duplicate()
	k.e = int(k.e) + add
	k.on = true
	net._clock_go(k)
	net._clock_tick()
	Shine.tick(net)

func _me() -> Dictionary:
	return rec.tokens[0]

func _at(col: int, row := 20) -> int:
	return Sight.light_at(rec, rec.tokens, {"id": "x", "c": col, "r": row})

func _row(i := 0) -> Dictionary:
	var rows: Array = sh._shine_rows()
	return rows[i] if rows.size() > i else {}

func _tap(words: String) -> void:
	for b in sh.card[2]:
		if str(b[0]).begins_with(words):
			b[2].call()
			return
	ok("the card has %s" % words, false, sh.card)

# The friend picker answered with one of its own rows.
func _give(i: int, lv: int, row: Dictionary) -> void:
	sh.answers = ["them"]
	sh._cast(i, lv)
	for k in 12:
		await process_frame
		for p in root.get_children():
			if p.get_script() == HealPick and not p.is_queued_for_deletion():
				p.queue_free()
				p.done.emit({"to": [row]})
				await _frames(6)
				return
	ok("the friend picker came up", false)

func _kell() -> Dictionary:
	return {"kind": "player", "id": "kell", "name": "Kell", "tk": rec.tokens[1]}

# ---------- on something I hold ----------

func _held(y: String) -> void:
	await _table(y, "day")
	sh._cast(0, 0)
	await _frames(6)
	ok("%s: Light in daylight: nothing asked, it's on what you hold" % y, sh.asks.is_empty() and _me().get("light", "") == "light", [sh.asks, _me()])
	# With no fight, from its own row: it had no button there (the user, 2026-12-30, testing Light).
	await _table(y)
	sh.answers = ["me"]
	var b: Control = sh._spell_button(0)
	root.add_child(b)
	tap(b)
	await _frames(6)
	ok("%s: Light's own button, with no fight: it asks, and my token shines" % y, net.fight.is_empty() and sh.asks.size() == 1 and _me().get("light", "") == "light", [sh.asks, _me()])
	b.queue_free()
	await _table(y)
	sh.answers = ["me"]
	sh._cast(0, 0)
	await _frames(6)
	ok("%s: Light in the dark asks where, three ways" % y, sh.asks.size() == 1 and sh.asks[0][1] == ["me", "them", "spot"] and ("a friend then carries" in sh.asks[0][2].them) == (y == "2024"), sh.asks)
	ok("…on what I hold: my token shines, 20 ft and 20 more", _me().get("light", "") == "light" and _at(8) == Walls.BRIGHT and _at(12) == Walls.DIM and _at(14) == Walls.DARK, [_me(), _at(8), _at(12), _at(14)])
	_clock(0)
	_clock(40 * 60)
	ok("…a sun in the row, 20 minutes left on it and on the Light button", _row().get("key", "") == "sun" and _row().get("badge", "") == "20m" and LightPick.left(c, "light") == "20m", _row())
	_clock(20 * 60)
	ok("…after its hour: dark, and no sun", _me().get("light", "") == "" and _row().is_empty() and _at(6) == Walls.DARK, [_me(), _row()])
	_clock(-60)
	ok("…the DM takes that time back: it shines again", _me().get("light", "") == "light" and not _row().is_empty(), [_me(), _row()])
	_row().info.call()
	_tap("End it")
	await _frames()
	ok("…End it on its card: out at once, on the map too", _me().get("light", "") == "" and _row().is_empty() and "Light" in sh.card[0], [_me(), sh.card])
	net.light_my_token("light", "Light (cantrip)")
	ok("…from the Light button: the same", _me().get("light", "") == "light" and _row().get("name", "").begins_with("Light"), _row())
	net.blade_light(c)
	Shine.tick(net)
	_me()["light"] = ""  # the DM's Light tool
	Shine.tick(net)
	ok("…the DM puts it out: one look isn't enough", not _row().is_empty())
	Shine.tick(net)
	ok("…two are: over on the sheet, and it says so", _row().is_empty() and "DM put out" in str(net.alert.get("text", "")), net.alert)

# ---------- in one of the DM's fog areas: it says why it stays dark ----------

func _in_fog(y: String) -> void:
	var says := "s fog here: you only see 10 ft, even in the light."  # (said is str() of its lines, which escapes the ')
	await _table(y)
	rec.merge({"fog": true, "explore": true, "fog_see": 10, "fog_areas": [Walls.new_fog_area(Walls.box_pts(Vector2(0, 15), Vector2(12, 25)))]}, true)
	var cast := func(how: String, i := 0, lv := 0):
		sh.said = ""
		sh.answers = [how]
		sh._cast(i, lv)
		await _frames(6)
	await cast.call("me")
	ok("%s: Light on what I hold, in a fog area: it says so, with the DM's own feet" % y, says in sh.said and _me().get("light", "") == "light", sh.said)
	sh.spot = {"origin": Vector2(8.5, 20.5)}
	await cast.call("spot")
	ok("…at a spot in it: the same", says in sh.said and Walls.lights_of(rec).size() == 1, sh.said)
	await cast.call("spot", 1, 2)
	ok("…a Continual Flame there: the same", says in sh.said, sh.said)
	sh.spot = {"origin": Vector2(8.5, 20.5), "feet": 60, "area": {"shape": "sphere", "size": 60, "at": Vector2(8.5, 20.5)}, "mid": Vector2(8.5, 20.5)}
	await cast.call("spot", 2, 3)
	ok("…a Daylight there: it lights the map, and the same", says in sh.said and "It lights the map there" in sh.said, sh.said)
	sh.spot = {"origin": Vector2(30.5, 10.5)}
	await cast.call("spot")
	ok("…at a spot outside it: no word of fog", not "fog" in sh.said and sh.said != "", sh.said)
	sh.said = ""
	await _give(0, 0, _kell())
	ok("…on what Kell has, who stands in it: it says so", says in sh.said, sh.said)
	# The Light button's own list casts it too (ui/light_pick.gd): it had no words at all.
	var by_button := func() -> String:
		net.light_my_token("")
		net.alert = {}
		LightPick.tap(sh, sh.t, c, net, Rect2(0, 0, 10, 10), "")
		var card: Node = root.get_node_or_null("LightPick")
		var row: Control = card.find_child("Light_light", true, false) if card != null else null
		if row == null:
			return "no row"
		tap(row)
		return str(net.alert.get("text", ""))
	var told: String = by_button.call()
	ok("…from the Light button: the same", told == "There'" + says and _me().get("light", "") == "light", [told, _me()])
	await _frames()
	rec["fog_areas"] = []
	await cast.call("me")
	ok("…the area taken away: no word of it", not "fog" in sh.said and sh.said != "", sh.said)
	told = by_button.call()
	ok("…nor from the button", told == "" and _me().get("light", "") == "light", [told, _me()])
	await _frames()
	rec.merge({"fog_areas": [Walls.new_fog_area(Walls.box_pts(Vector2(0, 15), Vector2(12, 25)))], "fog": false}, true)
	await cast.call("me")
	ok("…nor with the fog switched off", not "fog" in sh.said and sh.said != "", sh.said)

# ---------- on what somebody else has, or at a spot ----------

func _elsewhere(y: String) -> void:
	await _table(y)
	await _give(0, 0, _kell())
	var ls := Walls.lights_of(rec)
	ok("%s: Light on what Kell has: it's on the map, at their token" % y, ls.size() == 1 and str(ls[0].on) == "k1" and str(ls[0].k) == "light" and Walls.light_on_it(rec, rec.tokens[1]) == "light" and _me().get("light", "") == "", ls)
	rec.tokens[1]["c"] = 25
	ok("…it goes with them", _at(28) == Walls.BRIGHT and _at(7) == Walls.DARK, [_at(28), _at(7)])
	ok("…the row says whose", "Kell" in str(_row().get("name", "")), _row())
	Shine.tick(net)
	_clock(0)
	_clock(3600)
	ok("…after an hour: out", Walls.lights_of(rec).is_empty() and _row().is_empty(), [Walls.lights_of(rec), _row()])
	_clock(-60)
	ok("…the time taken back: on the map again", Walls.lights_of(rec).size() == 1 and not _row().is_empty(), [Walls.lights_of(rec), _row()])
	sh.answers = ["spot"]
	sh.spot = {"origin": Vector2(30.5, 10.5)}
	sh._cast(0, 0)
	await _frames(6)
	ls = Walls.lights_of(rec)
	ok("…cast again, at a spot: the first is gone (both years), this one shines there", ls.size() == 1 and str(ls[0].on) == "" and _at(30, 10) == Walls.BRIGHT and _at(25) != Walls.BRIGHT and sh._shine_rows().size() == 1, [ls, sh._shine_rows()])
	sh.answers = ["me"]
	sh._cast(0, 0)
	await _frames(6)
	ok("…and on what I hold: the spot's is gone", Walls.lights_of(rec).is_empty() and _me().get("light", "") == "light" and sh._shine_rows().size() == 1, [Walls.lights_of(rec), _me()])
	sh.answers = ["spot"]
	sh._cast(0, 0)
	await _frames(6)
	ok("…back to a spot: my token is dark again", Walls.lights_of(rec).size() == 1 and _me().get("light", "") == "", _me())
	_row().info.call()
	_tap("End it")
	ok("…End it: off the map at once", Walls.lights_of(rec).is_empty() and _row().is_empty(), Walls.lights_of(rec))
	sh.answers = ["spot"]
	sh.spot = {"cancel": true}
	sh._cast(0, 0)
	await _frames(6)
	ok("…the map closed: not cast", Walls.lights_of(rec).is_empty() and _row().is_empty())
	await _give(0, 0, {"kind": "creature", "id": "o1", "name": "Orc", "tk": rec.tokens[2]})
	ok("%s: on the Orc's things%s" % [y, ", and its DEX save is said" if y == "2014" else ""], str(Walls.lights_of(rec)[0].on) == "o1" and ("DEX save" in sh.said) == (y == "2014"), sh.said)
	Shine.tick(net)
	rec["lights"] = []
	Shine.tick(net)
	Shine.tick(net)
	ok("…the DM puts it out: over on the sheet", _row().is_empty(), _row())
	# Another map: a friend's goes along with them, a spot's stays behind.
	await _give(0, 0, _kell())
	Shine.tick(net)
	var new := {"map": "res://art/rogue.png", "table": true, "light": "dark", "grid": rec.grid, "walls": [], "tokens": [{"id": "e2", "name": "Eri", "me": true, "c": 1, "r": 1}, {"id": "k2", "name": "Kell", "owner": "kell", "c": 9, "r": 9}]}
	c.maps.append(new)
	net.shared_file = "rogue.png"
	Shine._asked.clear()
	Shine.tick(net)
	ok("…another map: it goes along with Kell", Walls.lights_of(new).size() == 1 and str(Walls.lights_of(new)[0].on) == "k2" and not _row().is_empty(), Walls.lights_of(new))
	# Put out there, and back to the first map, that still has it: it stays out (the review, 2026-12-30).
	Shine.tick(net)
	new["lights"] = []
	Shine.tick(net)
	Shine.tick(net)
	ok("…the DM puts it out there: over", _row().is_empty(), _row())
	net.shared_file = "wizard.png" if str(rec.map).ends_with("wizard.png") else str(rec.map).get_file()
	ok("…the first map still has it", Walls.lights_of(rec).any(func(l): return str(l.on) == "k1"), Walls.lights_of(rec))
	Shine._asked.clear()
	Shine.tick(net)
	Shine.tick(net)
	ok("…back there it stays out, and goes off that map", _row().is_empty() and Walls.lights_of(rec).is_empty(), [_row(), Walls.lights_of(rec)])
	# One I hold, the same.
	_me()["light"] = ""
	net.blade_light(c)
	sh.answers = ["me"]
	sh._cast(0, 0)
	await _frames(6)
	ok("…Light on what I hold, on the first map", _me().get("light", "") == "light" and not _row().is_empty(), _me())
	net.shared_file = "rogue.png"
	net.blade_light(c)
	var mine: Dictionary = new.tokens[0]
	ok("…the next map: lit there too", str(mine.get("light", "")) == "light", mine)
	mine["light"] = ""
	Shine.tick(net)
	Shine.tick(net)
	ok("…the DM puts it out there: over on the sheet", _row().is_empty(), _row())
	net.shared_file = str(rec.map).get_file()
	_me()["light"] = "light"
	net.blade_light(c)
	Shine.tick(net)
	Shine.tick(net)
	ok("…back on the first map it stays out, on the token too", _row().is_empty() and _me().get("light", "") == "", [_row(), _me()])

# ---------- Continual Flame ----------

func _flame(y: String) -> void:
	await _table(y)
	sh.answers = ["me"]
	sh._cast(1, 2)
	await _frames(6)
	ok("%s: Continual Flame on what I hold: my token shines, a slot spent" % y, _me().get("light", "") == "flame" and _at(8) == Walls.BRIGHT and int(c.spellSlots.standard[1].used) == 1, [_me(), c.spellSlots.standard[1]])
	ok("…a sun with no time on it", _row().get("key", "") == "sun" and str(_row().get("badge", "")) == "", _row())
	_clock(30 * 3600)
	ItemPlay.rest(c, true)
	Shine.tick(net)
	ok("…a day and a long rest later it still shines", _me().get("light", "") == "flame" and not _row().is_empty(), _me())
	LightPick.tap(sh, sh.t, c, net, Rect2(0, 0, 10, 10), "flame")
	Shine.tick(net)
	ok("…the Light button covers it: dark, still on the sheet", _me().get("light", "") == "" and "covered" in str(_row().get("name", "")) and Walls.gear_lights(c).any(func(g): return g.k == "flame"), [_me(), _row()])
	_row().info.call()
	_tap("Uncover")
	ok("…Uncover it: it shines again", _me().get("light", "") == "flame", _me())
	net.blade_light(c)
	sh.answers = ["me"]
	sh._cast(0, 0)
	await _frames(6)
	ok("…Light over it: the Light, both on the sheet", _me().get("light", "") == "light" and sh._shine_rows().size() == 2, [_me(), sh._shine_rows()])
	_row().info.call()
	_tap("End it")
	ok("…the Light ended: the Flame under it again", _me().get("light", "") == "flame" and sh._shine_rows().size() == 1, _me())
	_row().info.call()
	_tap("End it")
	ok("…End it: gone for good", _me().get("light", "") == "" and _row().is_empty() and not c.state.has("flame"), [_me(), c.state])
	sh.answers = ["spot"]
	sh.spot = {"origin": Vector2(30.5, 10.5)}
	sh._cast(1, 3)
	await _frames(6)
	ok("…at a spot with a level 3 slot: its own kind, that a Darkness leaves", str(Walls.lights_of(rec)[0].k) == "flame+", Walls.lights_of(rec))
	Shine.tick(net)
	_clock(30 * 3600)
	ItemPlay.rest(c, true)
	Shine.tick(net)
	ok("…it outlasts the night too", Walls.lights_of(rec).size() == 1 and not _row().is_empty())
	sh.answers = [""]
	var used := int(c.spellSlots.standard[1].used)
	sh._cast(1, 2)
	await _frames(6)
	ok("…the question closed: no slot spent", int(c.spellSlots.standard[1].used) == used and Walls.lights_of(rec).size() == 1)

# ---------- a Darkness ----------

func _darkness(at: Vector2) -> void:
	rec["veils"] = Veils.clean([{"id": "dk", "k": "dark", "ft": 15, "at": [at.x, at.y], "by": "kell", "who": "Kell", "lv": 2}])

func _dark() -> void:
	await _table("2014")
	sh.answers = ["spot"]
	sh.spot = {"origin": Vector2(30.5, 10.5)}
	sh._cast(0, 0)
	await _frames(6)
	Shine.tick(net)
	var id := str(Walls.lights_of(rec)[0].id)
	_darkness(Vector2(5, 35))
	ok("a Darkness far from the Light: nothing to ask", SpellLight.clashes(net).is_empty(), SpellLight.clashes(net))
	_darkness(Vector2(30, 14))
	var cl: Array = SpellLight.clashes(net)
	ok("it reaches the Light: the DM is asked to end the Light", cl.size() == 1 and cl[0].n == "Light" and cl[0].end == "light" and cl[0].glow == id and cl[0].dev == net.my_id() and SpellLight.said(cl[0])[1] == "End the Light", cl)
	rec.lights[0]["k"] = "flame"
	ok("…a Continual Flame of level 2 too", SpellLight.clashes(net).size() == 1 and SpellLight.clashes(net)[0].n == "Continual Flame")
	rec.lights[0]["k"] = "flame+"
	ok("…one cast at level 3 or more stays", SpellLight.clashes(net).is_empty())
	rec.lights[0]["k"] = "light"
	net._put_out_in("Light", "A Darkness", id)
	ok("…ended: off the map and the sheet, and it says by what", Walls.lights_of(rec).is_empty() and _row().is_empty() and "A Darkness ended your Light" in str(net.alert.text), [rec.lights, net.alert])
	net.light_my_token("light", "Light (cantrip)")
	_darkness(Vector2(8, 24))
	cl = SpellLight.clashes(net)
	ok("a held one meets it too", cl.size() == 1 and cl[0].glow == "held" and cl[0].whose == "Eri", cl)
	net._put_out_in("Light", "A Darkness", "held")
	ok("…ended: my token is dark", _me().get("light", "") == "" and _row().is_empty(), _me())
	net.light_my_token("torch", "Torch")
	ok("a torch isn't a spell: nothing to ask", SpellLight.clashes(net).is_empty())
	net.light_my_token("flame", "Continual Flame")
	net._put_out_in("Continual Flame", "A Darkness", "held")
	ok("a held Flame dispelled: gone, not covered", not c.state.has("flame") and _me().get("light", "") == "", c.state)
	# The DM's yes, with the caster away: off the map at once.
	rec["lights"] = Walls.clean_lights([{"at": [30.5, 10.5], "k": "light", "id": "zz", "by": "kell|kid", "who": "Kell", "on": ""}])
	_darkness(Vector2(30, 14))
	net.make_dm(net.my_id())
	net.clash_end(SpellLight.clashes(net)[0])
	ok("the DM ends one whose caster is away: off the map", Walls.lights_of(rec).is_empty(), rec.lights)
	net.make_dm("dmdev")
	rec.erase("veils")

# ---------- the host and the DM's tools ----------

func _dm_side() -> void:
	var put := {"id": "a1", "file": "wizard.png", "char": "kid", "put": {"at": [3.5, 3.5], "k": "light", "who": "Kell", "on": ""}}
	rec["lights"] = [{"at": [1.5, 1.5], "k": "brazier"}]
	Shine.take(net, "kell", put)
	ok("a guest's Light: put down by the host, with whose it is", rec.lights.size() == 2 and rec.lights[1].by == "kell|kid" and rec.lights[1].who == "Kell", rec.lights)
	Shine.take(net, "kell", put)
	ok("…asked twice: still one", rec.lights.size() == 2)
	Shine.take(net, "other", {"id": "a1", "file": "wizard.png"})
	ok("…nobody else can take it off", rec.lights.size() == 2)
	Shine.take(net, "other", {"id": "a2", "file": "wizard.png", "put": {"at": [3.5, 3.5], "k": "brazier", "on": ""}})
	Shine.take(net, "other", {"id": "a3", "file": "old.png", "put": {"at": [3.5, 3.5], "k": "light", "on": ""}})
	Shine.take(net, "other", {"id": "a4", "file": "wizard.png", "put": {"at": "here", "k": "light"}})
	ok("…nor a brazier, one for another map, or rubbish", rec.lights.size() == 2, rec.lights)
	var back := Shine.undone(rec.lights, [{"at": [9.5, 9.5], "k": "torch"}, {"at": [3.5, 3.5], "k": "light", "id": "old", "by": "x|y"}])
	ok("the DM's Undo: the DM's lights as they were, the players' as they are", back.size() == 2 and back[0].k == "torch" and str(back[1].id) == "a1", back)
	Shine.take(net, "kell", {"id": "a1", "file": "wizard.png"})
	ok("…the caster ends it: only that one goes", rec.lights.size() == 1 and rec.lights[0].k == "brazier", rec.lights)
	# The caster's app closed: the host's clock ends it, a minute after its hour.
	Shine.take(net, "kell", put)
	Shine.take(net, "kell", {"id": "f1", "file": "wizard.png", "char": "kid", "put": {"at": [7.5, 7.5], "k": "flame", "who": "Kell", "on": ""}})
	ok("a Light has its hour by the DM's clock, a Flame none", int(rec.lights[1].get("till", 0)) == int(net.the_clock().e) + 3600 and not rec.lights[2].has("till") and Walls.clean_lights(rec.lights)[1].has("till"), rec.lights)
	_clock(3600)
	ok("…at its hour, still its caster's to end", rec.lights.size() == 3)
	_clock(60)
	ok("…a minute later the host puts it out; the Flame and the brazier burn on", rec.lights.map(func(l): return l.k) == ["brazier", "flame"], rec.lights)
	net.role = "guest"
	net._dm = "dmdev"
	net._out = []
	net._tcp = StreamPeerTCP.new()
	Shine.put(net, "light", "", "", Vector2(4.5, 4.5), "at a spot on the map")
	var sent := str(net._out)
	ok("a guest's device asks its host", sent != "[]", sent)
	net._tcp = null
	net.role = "host"

# ---------- "Put it back": the DM put one out by mistake ----------

func _looks(n := 2) -> void:
	for i in n:
		Shine._asked.clear()
		Shine.tick(net)

func _spot() -> void:
	sh.answers = ["spot"]
	sh.spot = {"origin": Vector2(30.5, 10.5)}
	sh._cast(0, 0)
	await _frames(6)
	Shine.tick(net)

# The caster's side: what the DM took off the map is there again.
func _back(y: String) -> void:
	await _table(y)
	await _spot()
	_clock(0)
	_clock(20 * 60)
	var l: Dictionary = rec.lights[0].duplicate(true)
	rec["lights"] = []
	_looks()
	ok("%s: put out at a spot: over on the sheet" % y, _row().is_empty(), _row())
	_clock(5 * 60)
	rec["lights"] = [l.duplicate(true)]
	_looks(1)
	ok("…put back: on the sheet again, and it says so", _row().get("key", "") == "sun" and "The DM put back your Light at a spot" in str(net.alert.get("text", "")), [_row(), net.alert])
	_looks(3)
	ok("…and it stays on the map", rec.lights.size() == 1, rec.lights)
	_clock(0)
	ok("…with the time it had, its hour gone on meanwhile", _row().get("badge", "") == "35m", _row())
	_clock(35 * 60)
	ok("…out at its hour", rec.lights.is_empty() and _row().is_empty(), [rec.lights, _row()])
	await _spot()
	l = rec.lights[0].duplicate(true)
	rec["lights"] = []
	_looks(1)
	rec["lights"] = [l.duplicate(true)]
	net.alert = {}
	_looks(3)
	ok("…back before the caster's app noticed: nothing said, nothing lost", rec.lights.size() == 1 and not _row().is_empty() and net.alert.is_empty(), [rec.lights, net.alert])
	rec["lights"] = []
	_looks()
	sh.answers = ["me"]
	sh._cast(0, 0)
	await _frames(6)
	rec["lights"] = [l.duplicate(true)]
	_looks()
	ok("…cast again since: only the new one shines", rec.lights.is_empty() and _me().get("light", "") == "light" and sh._shine_rows().size() == 1, [rec.lights, _me(), sh._shine_rows()])
	# What I hold.
	_clock(0)
	_clock(10 * 60)
	net.blade_light(c)
	_me()["light"] = ""
	_looks()
	ok("%s: the one I hold put out" % y, _row().is_empty(), _row())
	_me()["light"] = "light"
	_looks()
	_clock(0)
	ok("…put back: my token shines, and the sheet has it with its time", _me().get("light", "") == "light" and _row().get("badge", "") == "50m" and "put your Light back" in str(net.alert.get("text", "")), [_me(), _row(), net.alert])
	_row().info.call()
	_tap("End it")
	await _frames()
	_looks(3)
	ok("…End it still ends it", _me().get("light", "") == "" and _row().is_empty(), [_me(), _row()])

func _back_other() -> void:
	# A Flame, held: covered by the DM, uncovered again. Ended for good since: it stays out.
	await _table("2014")
	net.light_my_token("flame", "Continual Flame")
	net.blade_light(c)
	_me()["light"] = ""
	_looks()
	ok("a held Flame the DM put out: covered", c.state.flame.on == false, c.state.flame)
	_me()["light"] = "flame"
	_looks()
	ok("…put back: it shines, on the sheet too", c.state.flame.on == true and _me().get("light", "") == "flame", [c.state.flame, _me()])
	_me()["light"] = ""
	_looks()
	c.state.erase("flame")
	_me()["light"] = "flame"
	_looks()
	ok("…ended since: out again", _me().get("light", "") == "" and not c.state.has("flame"), [_me(), c.state])
	# A torch burns on from what was left of it.
	c["items"] = c.get("items", []) + [{"id": "t1", "name": "Torch", "quantity": 3}]
	net.light_my_token("torch", "Torch")
	net.blade_light(c)
	_clock(0)
	_clock(20 * 60)
	_me()["light"] = ""
	_clock(0)
	ok("a torch the DM put out: 20 minutes of it burnt", GearUse.light_of(c).is_empty() and int(c.items[-1].get("burnt", 0)) == 1200, c.items[-1])
	_clock(30 * 60)
	_me()["light"] = "torch"
	_looks(1)
	_clock(0)
	ok("…put back: it burns on, 40 minutes left, none lost while it was out", LightPick.left(c, "torch") in ["40m", ""] and Shine.badge(c, GearUse.light_of(c)) == "40m" and _me().get("light", "") == "torch" and int(c.items[-1].quantity) == 3, [GearUse.light_of(c), _me()])
	net.light_my_token("")
	_me()["light"] = "torch"
	_looks(3)
	ok("the DM's own torch on my token: mine doesn't burn for it", GearUse.light_of(c).is_empty() and _me().get("light", "") == "torch", GearUse.light_of(c))
	# Without the clock, a rest ends a Light: one put out before it doesn't come back after.
	await _table("2024")
	net.the_clock()["on"] = false
	c.state.erase("clk")
	await _spot()
	var l: Dictionary = rec.lights[0].duplicate(true)
	rec["lights"] = []
	_looks()
	load("res://core/item_play.gd").rest(c, false)
	rec["lights"] = [l]
	_looks()
	ok("slept on it: not back", rec.lights.is_empty() and _row().is_empty(), [rec.lights, _row()])

# The DM's side: the Light tool's taps on a real map, its note and its Undo.
func _strip() -> void:
	await _bye(sh)
	Image.create(400, 400, false, Image.FORMAT_RGB8).save_jpg("user://t.jpg")
	rec["map"] = OS.get_user_data_dir().path_join("t.jpg")
	rec["light"] = "dark"
	rec["lights"] = [{"at": [3.5, 3.5], "k": "light", "id": "a1", "by": "kell|kid", "who": "Kell", "on": ""}, {"at": [6.5, 6.5], "k": "flame", "id": "a2", "by": "kell|kid", "who": "Kell", "on": "o1"}]
	rec["tokens"] = [{"id": "k1", "name": "Kell", "owner": "kell", "c": 10, "r": 10, "light": "torch"}, {"id": "b1", "name": "Bo", "owner": "bo", "c": 14, "r": 10, "light": "light"}, {"id": "o1", "name": "Orc", "c": 20, "r": 20, "hp": 15, "hp_max": 15}, {"id": "o2", "name": "Orc 2", "c": 24, "r": 20, "hp": 15, "hp_max": 15}]
	net.ch = c
	net.role = "host"
	net.make_dm(net.my_id())
	net.shared_file = "t.jpg"
	for d in ["kell", "bo"]:
		net.away[d] = {"char": d.capitalize(), "name": "Phone", "at": Time.get_ticks_msec()}  # at the table: not on the bench
	var DmStrip = load("res://ui/dm_strip.gd")
	var mv = load("res://ui/map_view.gd").new().setup(c, load("res://ui/themes.gd").get_theme("obsidian"))
	root.add_child(mv)
	mv.size = Vector2(1200, 720)
	mv._which = "t.jpg"
	mv.refresh()
	await _frames(4)
	if mv.get_node_or_null("DmStrip") == null:
		DmStrip.toggle(mv)
		await _frames(3)
	var st = mv.get_node_or_null("DmStrip")
	st.pick("light")
	st.light_kind = "torch"
	rec = mv.current()
	var tap := func(at: Vector2): st._light_tap(mv._sq_px(at) if mv.has_method("_sq_px") else at, at)
	var ids := func() -> Array: return Walls.lights_of(rec).map(func(l): return str(l.get("id", "")))
	var note := func() -> String:
		var got: Array = mv._note_node.find_children("", "Label", true, false).map(func(x): return x.text) if is_instance_valid(mv._note_node) and not mv._note_node.is_queued_for_deletion() else []
		return " / ".join(got)
	var press := func():
		mv._note_node.find_child("NoteUndo", true, false).gui_input.emit(_click(true))
		mv._note_node.find_child("NoteUndo", true, false).gui_input.emit(_click(false))
	tap.call(Vector2(3.5, 3.5))
	ok("the DM taps Kell's Light: out, with Put it back", ids.call() == ["a2"] and note.call() == "Kell's Light is out. / Put it back", [ids.call(), note.call()])
	press.call()
	ok("…Put it back: there again, as it was", ids.call() == ["a2", "a1"] and rec.lights[1].by == "kell|kid" and st._undo.is_empty(), rec.lights)
	tap.call(Vector2(3.5, 3.5))
	st.undo()
	ok("…Undo does it too, and only that", ids.call() == ["a2", "a1"] and st._undo.is_empty(), [ids.call(), st._undo.size()])
	tap.call(Vector2(20.5, 20.5))
	ok("the Flame on the Orc: out the same way", ids.call() == ["a1"] and "Kell's Continual Flame is out." in note.call(), [ids.call(), note.call()])
	st.undo()
	ok("…and back on the Orc", rec.lights.size() == 2 and rec.lights[1].on == "o1", rec.lights)
	var tk := func(id: String) -> Dictionary: return mv._tokens().filter(func(x): return x.id == id)[0]
	tap.call(Vector2(14.5, 10.5))
	ok("Bo's held Light: out, whichever kind is picked", tk.call("b1").light == "" and note.call() == "Bo's Light is out. / Put it back", [tk.call("b1"), note.call()])
	# Something else done since, then the note's button: only the light.
	tap.call(Vector2(20.5, 20.5))
	st.undo()
	mv.map_note("x")
	DmStrip.put_back(mv, {"out": {"tk": "b1", "k": "light"}})
	ok("…put back on Bo's token", tk.call("b1").light == "light", tk.call("b1"))
	tap.call(Vector2(10.5, 10.5))
	ok("Kell's torch: the same", tk.call("k1").light == "" and note.call() == "Kell's torch is out. / Put it back", [tk.call("k1"), note.call()])
	st._undo.append({"did": ["fog"], "fog": Walls.fog_on(rec)})
	press.call()
	ok("…its own step only: what the DM did since keeps its Undo", tk.call("k1").light == "torch" and st._undo.any(func(x): return x.get("did") == ["fog"]) and not st._undo.any(func(x): return x.has("out") and str(x.out.get("tk", "")) == "k1"), st._undo.map(func(x): return x.get("did")))
	st._undo.clear()
	# Cast again meanwhile: the old one stays out, and the DM is told why.
	tap.call(Vector2(3.5, 3.5))
	rec.lights.append({"at": [8.5, 8.5], "k": "light", "id": "a9", "by": "kell|kid", "who": "Kell", "on": ""})
	press.call()
	ok("cast again since: not back, and it says why", not ids.call().has("a1") and "Kell has cast Light again since" in note.call(), [ids.call(), note.call()])
	tap.call(Vector2(14.5, 10.5))
	tk.call("b1")["light"] = "lantern"
	press.call()
	ok("another light in hand since: that one stays", tk.call("b1").light == "lantern" and "Bo has another light now" in note.call(), [tk.call("b1"), note.call()])
	st._undo.clear()
	# The DM's own: as before. An Undo of theirs leaves a light a player lit since alone.
	tk.call("b1")["light"] = ""
	mv.map_note("x")
	tap.call(Vector2(24.5, 20.5))
	ok("an orc's torch: no note, the tool's own words", tk.call("o2").light == "torch" and note.call() == "x", note.call())
	tk.call("b1")["light"] = "light"
	st.undo()
	ok("…its Undo: the orc is dark, Bo's Light cast since shines on", tk.call("o2").get("light", "") == "" and tk.call("b1").light == "light", [tk.call("o2"), tk.call("b1")])
	# Tools closed with the note up: the button still works.
	tap.call(Vector2(14.5, 10.5))
	DmStrip.toggle(mv)
	await _frames(3)
	ok("Tools closed: the note is still up", mv.get_node_or_null("DmStrip") == null and "Put it back" in note.call() and tk.call("b1").light == "", note.call())
	press.call()
	ok("…and its button works", tk.call("b1").light == "light", tk.call("b1"))
	mv.queue_free()
	await _frames(2)
	net.make_dm("dmdev")

func _click(down: bool) -> InputEventMouseButton:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = down
	return e

# ---------- the row and its card ----------

func _rows() -> void:
	await _table("2014")
	net.light_my_token("light", "Light (cantrip)")
	var list: Array = sh.status_list()
	ok("one sun in the row, not a bolt beside it", list.filter(func(s): return s.key == "sun").size() == 1 and list.filter(func(s): return s.key == "effect").is_empty(), list)
	_clock(0)
	var chips := func() -> Array: return sh._status_flow.find_children("", "Label", true, false).filter(func(l): return not l.is_queued_for_deletion() and str(l.text).ends_with("m")).map(func(l): return str(l.text))
	_clock(120)
	ok("the row's badge follows the clock", chips.call() == ["58m"], chips.call())
	_clock(60)
	await _frames(2)
	ok("…minute by minute", chips.call() == ["57m"], chips.call())
	_clock(3)
	var words := LightPick.content(sh.t, "light", 0, "", LightPick.left(c, "light"))
	ok("…the Light button says it too", words.find_children("", "Label", true, false)[0].text == "Light spell · 57m", words.find_children("", "Label", true, false)[0].text)
	words.free()
	var aged := [0]
	var count := func(): aged[0] += 1
	net.light_aged.connect(count)
	_clock(3)
	net.light_aged.disconnect(count)
	ok("…and draws nothing again within the minute", aged[0] == 0, aged)
	_row().info.call()
	ok("2014: its card says it ends as an action too", "or as an action" in sh.card[1], sh.card[1])
	net.light_my_token("")
	net.role = ""
	sh.asks = []
	sh._cast(0, 0)
	await _frames(6)
	ok("away from a table: nothing asked, nothing kept", sh.asks.is_empty() and _row().is_empty(), [sh.asks, _row()])
