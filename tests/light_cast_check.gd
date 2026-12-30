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
const N := 96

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
		await _flame(y)
	await _dark()
	_dm_side()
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
	c = caster("Wizard", 9, y, [], [sp("Light", y, "Wizard"), sp("Continual Flame", y, "Wizard")])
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
