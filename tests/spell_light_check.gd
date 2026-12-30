# The light spells give on the map (core/spell_light.gd): how far, on both sides of a wall spell and not through a real one,
# what Explore lifts by it, a Flaming Sphere's place and its move, and what a Darkness and a Daylight end.
# Through tests/all.sh (spell_light). -- OUT_DIR
extends "res://tests/lying_check.gd"

const Light := preload("res://core/spell_light.gd")
const SpellWalls := preload("res://core/spell_walls.gd")
const Sight := preload("res://core/sight.gd")
const Area := preload("res://core/area.gd")
const SrdSpells := preload("res://core/srd_spells.gd")

class Told extends "res://core/table_net.gd":
	var sent := 0
	func _send_seen(_rec: Dictionary) -> void:
		sent += 1
	func present(_tk: Dictionary) -> bool:
		return true

# 6. What the review found (2026-12-30): the fog a light lifts is sent on, a map sent again, the DM's clock and a rest.
func _later() -> void:
	var net := Told.new()
	net.save_cb = func(): pass
	root.add_child(net)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	var rec := {"map": "res://art/wizard.png", "table": true, "light": "dark", "explore": true, "fog": true, "grid": {"across": 40, "down": 40, "x": 0.0, "y": 0.0, "w": 0.025, "h": 0.025, "feet": 5}, "walls": [],
		"tokens": [{"id": "p1", "name": "Eri", "owner": "d1", "c": 2, "r": 20}]}
	net.ch = {"id": "dm", "kind": "dm", "identity": {"name": "DM"}, "state": {}, "maps": [rec]}
	net.shared_file = "wizard.png"
	net.role = "host"
	net.make_dm(net.device_id())
	rec = net.host_rec()
	Walls.cover_all(rec)
	net._lift_seen(rec)
	var tick := func(): net._spell_walls_tick(net._spell_walls_at + 1000)
	tick.call()
	net.sent = 0
	var spot := {"shape": "sphere", "feet": 60, "c": 20.0, "r": 20.0}
	var id := _line(net, "Daylight", "2014", false, spot)
	tick.call()
	ok("6. the fog a Daylight lifts goes to the players", net.sent == 1, net.sent)
	tick.call()
	ok("6. …once", net.sent == 1, net.sent)
	net.ch.maps = [rec.duplicate(true)]
	ok("6. the map sent again: a redraw, with its light", Light.lay(net) and is_same(Walls.spell_lights[net.get_instance_id()].rec, net.host_rec()) and not Light.lay(net))
	rec = net.host_rec()
	var shines := func() -> bool: return Lying.on(net, rec, []).any(func(z): return z.n == "Daylight")
	net.clock = net.the_clock().merged({"on": true, "e": 3599}, true)
	ok("6. a minute short of an hour by the DM's clock: it shines", shines.call())
	net.clock["e"] = 3600
	ok("6. …an hour: over", not shines.call())
	net.clock["e"] = 60
	ok("6. …the time taken back: it shines again", shines.call())
	Lying.rested(net)
	ok("6. a rest while the clock runs: the clock's to end", shines.call())
	net.clock["on"] = false
	net.log_put({"id": id, "dev": "d1"})
	Lying.rested(net)
	ok("6. my rest leaves somebody else's", shines.call())
	net.log_put({"id": id, "dev": net.my_id()})
	Lying.rested(net)
	ok("6. …and ends mine", not shines.call())
	net.role = ""
	Light.lay(net)
	net.queue_free()

func _run() -> void:
	var net = load("res://core/table_net.gd").get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.save_cb = func(): pass
	var toks := [{"id": "p1", "name": "Eri", "owner": "d1", "c": 2, "r": 20}, {"id": "o1", "name": "Orc", "c": 20, "r": 20, "hp": 15, "hp_max": 15}]
	var rec := {"map": "res://art/wizard.png", "table": true, "light": "dark", "grid": {"across": 40, "down": 40, "x": 0.0, "y": 0.0, "w": 0.025, "h": 0.025, "feet": 5}, "walls": [], "tokens": toks}
	net.ch = {"id": "dm", "kind": "dm", "identity": {"name": "DM"}, "state": {}, "maps": [rec]}
	net.shared_file = "wizard.png"
	net.role = "host"
	net.make_dm(net.device_id())
	rec = net.host_rec()
	var at := func(c: int, r: int) -> int: return Sight.light_at(rec, [], {"id": "x", "c": c, "r": r})
	var put := func(name: String, ed: String, conc: bool, area: Dictionary, lv := 0) -> String:
		var id := _line(net, name, ed, conc, area)
		if lv > 0:
			net.log_put({"id": id, "stays": net.log_entry(id).stays.merged({"lv": lv})})
		Light.lay(net)
		return id
	var gone := func(id: String) -> void:
		net.log_put({"id": id, "over": true})
		Light.lay(net)

	# 1. How far.
	ok("1. a dark map: dark", at.call(10, 10) == Walls.DARK and not Light.lay(net))
	var mb: String = put.call("Moonbeam", "2014", true, {"shape": "sphere", "feet": 5, "c": 10.0, "r": 10.0})
	ok("1. a Moonbeam: dim in it, dark beside it", at.call(9, 9) == Walls.DIM and at.call(10, 10) == Walls.DIM and at.call(11, 10) == Walls.DARK and at.call(10, 8) == Walls.DARK, [at.call(9, 9), at.call(11, 10)])
	ok("1. …nothing new: no redraw", not Light.lay(net))
	gone.call(mb)
	ok("1. …over: dark again", at.call(10, 10) == Walls.DARK and Walls.spell_lights.is_empty())
	var sp: Dictionary = Area.of_spell(SrdSpells.find("Flaming Sphere", "2014"))
	ok("1. a Flaming Sphere is placed on one square, both years", sp.shape == "cube" and sp.size == 5 and Area.of_spell(SrdSpells.find("Flaming Sphere", "2024")).shape == "cube", sp)
	var fs: String = put.call("Flaming Sphere", "2024", true, {"shape": "cube", "feet": 5, "bx": 10.0, "by": 10.0, "bn": 1.0})
	ok("1. …and lies on that one", Lying.on(net, rec, toks)[0].sqs.keys() == [Vector2i(10, 10)], Lying.on(net, rec, toks)[0].sqs)
	ok("1. …20 ft bright, 20 more dim, then dark", [at.call(13, 10), at.call(15, 10), at.call(17, 10), at.call(19, 10)] == [Walls.BRIGHT, Walls.DIM, Walls.DIM, Walls.DARK], [at.call(13, 10), at.call(15, 10), at.call(17, 10), at.call(19, 10)])
	gone.call(fs)
	var sun: String = put.call("Daylight", "2014", false, {"shape": "sphere", "feet": 60, "c": 20.0, "r": 20.0})
	ok("1. a Daylight at a spot: 60 ft bright, 60 more dim", [at.call(31, 20), at.call(32, 20), at.call(39, 20)] == [Walls.BRIGHT, Walls.DIM, Walls.DIM], [at.call(31, 20), at.call(32, 20), at.call(39, 20)])
	ok("1. …no outline of its own: one square, for its name", Lying.on(net, rec, toks)[0].look == -1 and Lying.on(net, rec, toks)[0].sqs.size() == 1)
	gone.call(sun)

	# 2. A wall lights both its sides, all along; a real wall stops that.
	var wall := func(name: String, sqs: Array) -> String:
		var e := SpellWalls.line(net, name, "Eri", sqs, true, "2014", {}, {})
		net.log_put(e.merged({"dev": "d1"}, true))
		SpellWalls.lay(net)
		Light.lay(net)
		return str(e.id)
	var sqs: Array = range(8, 20).map(func(c): return Vector2i(c, 10))
	var wf: String = wall.call("Wall of Fire", sqs)
	var both := range(8, 20).all(func(c): return at.call(c, 13) == Walls.BRIGHT and at.call(c, 7) == Walls.BRIGHT and at.call(c, 17) == Walls.DIM and at.call(c, 3) == Walls.DIM and at.call(c, 19) == Walls.DARK)
	ok("2. a Wall of Fire: 20 ft bright and 20 more dim on both sides, along all of it", both, range(8, 20).map(func(c): return [at.call(c, 13), at.call(c, 7), at.call(c, 17), at.call(c, 3), at.call(c, 19)]))
	ok("2. …past its ends too", at.call(5, 10) == Walls.BRIGHT and at.call(22, 10) == Walls.BRIGHT, [at.call(5, 10), at.call(22, 10)])
	ok("2. …a few lights, not one a square", Walls.spell_lights.values()[0].lights.size() <= 7, Walls.spell_lights.values()[0].lights.size())
	rec["walls"] = [{"k": "wall", "a": [0.0, 12.0], "b": [40.0, 12.0]}]
	SpellWalls.lay(net)
	ok("2. …a real wall keeps it out", at.call(12, 13) == Walls.DARK and at.call(12, 7) == Walls.BRIGHT, [at.call(12, 13), at.call(12, 7)])
	rec["walls"] = []
	# Explore lifts what a token sees by it, and not what lies behind the fire.
	rec["explore"] = true
	rec["fog"] = true
	Walls.cover_all(rec)
	var Shade = load("res://ui/fx/map_shade.gd")
	Walls.lift(rec, [{"at": Vector2(12.5, 24.5), "eyes": 1.5}], Shade.light_list(rec, [], 5.0))
	var img = Walls.fog_image(rec, Vector2.ZERO, Vector2(40, 40))
	var seen := func(c: int, r: int) -> bool: return Walls.fog_seen(img, Vector2.ZERO, Vector2(40, 40), Vector2(c + 0.5, r + 0.5))
	ok("2. Explore: the ground lit by the fire is lifted, 70 ft off; the dark between and behind it isn't", seen.call(12, 13) and seen.call(12, 17) and not seen.call(12, 20) and not seen.call(12, 7), [seen.call(12, 13), seen.call(12, 17), seen.call(12, 20), seen.call(12, 7)])
	for k in ["seen", "fog", "explore"]:
		rec.erase(k)
	gone.call(wf)
	SpellWalls.lay(net)
	var pw: String = wall.call("Prismatic Wall", sqs)
	ok("2. a Prismatic Wall: 100 ft bright, 100 more dim", at.call(12, 29) == Walls.BRIGHT and at.call(12, 32) == Walls.DIM, [at.call(12, 29), at.call(12, 32)])
	gone.call(pw)
	SpellWalls.lay(net)

	# 3. A Flaming Sphere moves for a bonus action, 30 ft; ramming somebody with it is the same one.
	fs = put.call("Flaming Sphere", "2024", true, {"shape": "cube", "feet": 5, "bx": 10.0, "by": 10.0, "bn": 1.0})
	net.fight = {"on": true, "id": "f1", "round": 1, "cur": "p1", "map": "wizard.png", "list": [{"id": "p1", "dev": "d1", "name": "Eri", "init": 15, "conds": [], "conc": "Flaming Sphere"}, {"id": "o1", "dev": "", "name": "Orc", "init": 9, "conds": []}]}
	net.make_dm("dm-dev")
	net.as_dev = "d1"
	net.ch = {"id": "eri", "identity": {"name": "Eri"}, "state": {}, "maps": [rec]}
	var mine: Dictionary = Lying.mine_to_move(net)
	ok("3. its caster may move it", str(mine.get("name", "")) == "Flaming Sphere" and Lying.price(mine) == "your bonus action, 30 ft", mine)
	ok("3. a tap: that square", Lying.to_at(mine, Vector2(12.7, 9.9)) == Vector2(12, 9))
	ok("3. not 35 ft", "35 ft" in Lying.go(net, mine, Vector2(17, 10)) and not net.my_turn().get("bonus", false), Lying.stuck(net, mine, Vector2(17, 10)))
	ok("3. 30 ft: there, for the bonus action, the action still free", Lying.go(net, mine, Vector2(16, 10)) == "" and net.my_turn().get("bonus", false) == true and net.my_turn().get("action", false) != true and float(net.log_entry(fs).bx) == 16.0, net.my_turn())
	Light.lay(net)
	ok("3. …its light with it", at.call(19, 10) == Walls.BRIGHT and at.call(10, 10) == Walls.DIM, [at.call(19, 10), at.call(10, 10)])
	ok("3. …rammed into somebody then: no second one", Lying.paid(net, "Flaming Sphere", false))
	ok("3. …but no second move", Lying.go(net, net.log_entry(fs), Vector2(15, 10)) != "")
	net.my_turn().did.append("Bonus: Flaming Sphere again")
	ok("3. …and no third thing", not Lying.paid(net, "Flaming Sphere", false) and not Lying.paid(net, "Flaming Sphere", true))
	net.my_turn().did = ["Bonus: Flaming Sphere again"]
	ok("3. rammed first, then moved on the map: free, once", Lying.go(net, net.log_entry(fs), Vector2(14, 10)) == "" and Lying.go(net, net.log_entry(fs), Vector2(13, 10)) != "", net.my_turn())
	ok("3. a Moonbeam's price is as it was", Lying.price({"name": "Moonbeam"}) == "your action, 60 ft" and not Lying.paid(net, "Moonbeam", true))
	net.fight = {}
	net.as_dev = ""
	net.ch = {"id": "dm", "kind": "dm", "identity": {"name": "DM"}, "state": {}, "maps": [rec]}
	net.make_dm(net.device_id())
	gone.call(fs)

	# 4. A Darkness and a light.
	var Veils = load("res://core/veils.gd")
	var dark := func(c: float, r: float, lv := 2) -> void:
		rec["veils"] = Veils.clean([{"id": "dk%d" % lv, "k": "dark", "ft": 15, "at": [c, r], "by": "d2", "who": "Kell", "lv": lv}])
	dark.call(20.0, 20.0)
	ok("4. a Darkness alone: nothing to ask", Light.clashes(net).is_empty() and rec.veils[0].lv == 2)
	mb = put.call("Moonbeam", "2014", true, {"shape": "sphere", "feet": 5, "c": 21.0, "r": 20.0}, 2)
	var c: Array = Light.clashes(net)
	ok("4. a Moonbeam in it: the Moonbeam ends", c.size() == 1 and c[0].end == "light" and c[0].n == "Moonbeam" and c[0].id == mb and c[0].dev == "d1", c)
	ok("4. …in words for the DM", Light.said(c[0]) == ["Eri's Moonbeam: its light meets Kell's Darkness, which ends light from spells of level 2 or lower.", "End the Moonbeam"], Light.said(c[0]))
	net.log_put({"id": mb, "stays": net.log_entry(mb).stays.merged({"lv": 3}, true)})
	ok("4. …cast with a level 3 slot it doesn't", Light.clashes(net).is_empty())
	net.log_put({"id": mb, "stays": net.log_entry(mb).stays.merged({"lv": 2}, true)})
	var asked := []
	net.clash_came.connect(func(x): asked.append(x))
	net._clash_tick(1000)
	net._clash_tick(1300)
	ok("4. the DM is asked once", asked.size() == 1 and asked[0].n == "Moonbeam", asked)
	net.clash_end(asked[0])
	ok("4. End it: off the map, and said in History", Lying.on(net, rec, toks).is_empty() and net.log_entry(mb).get("cleared") == true and net.combat_log.any(func(e): return str(e.get("text", "")) == "Eri's Moonbeam goes out in the Darkness."), net.combat_log.slice(-2))
	Light.lay(net)
	fs = put.call("Flaming Sphere", "2024", true, {"shape": "cube", "feet": 5, "bx": 28.0, "by": 20.0, "bn": 1.0}, 2)
	ok("4. a Flaming Sphere whose light only reaches it: that too", Light.clashes(net).size() == 1 and Light.clashes(net)[0].n == "Flaming Sphere", Light.clashes(net))
	rec["walls"] = [{"k": "wall", "a": [25.0, 0.0], "b": [25.0, 40.0]}]
	ok("4. …not with a wall between", Light.clashes(net).is_empty(), Light.clashes(net))
	rec["walls"] = []
	gone.call(fs)
	wf = wall.call("Wall of Fire", [Vector2i(20, 20), Vector2i(21, 20)])
	ok("4. a Wall of Fire is level 4: both stay", Light.clashes(net).is_empty())
	gone.call(wf)
	SpellWalls.lay(net)
	sun = put.call("Daylight", "2014", false, {"shape": "sphere", "feet": 60, "c": 32.0, "r": 20.0}, 3)
	c = Light.clashes(net)
	ok("4. a Daylight that touches it: the Darkness ends", c.size() == 1 and c[0].end == "dark" and c[0].id == "dk2" and c[0].dev == "d2" and Light.said(c[0])[1] == "End the Darkness", c)
	dark.call(20.0, 20.0, 4)
	ok("4. …not one cast with a level 4 slot", Light.clashes(net).is_empty(), Light.clashes(net))
	dark.call(10.0, 20.0)
	ok("4. …nor one only its dim light reaches", Light.clashes(net).is_empty(), Light.clashes(net))
	gone.call(sun)
	net.table_token("p1")["light"] = "daylight"
	c = Light.clashes(net)
	ok("4. a Daylight somebody carries does it too", c.size() == 1 and c[0].end == "dark" and c[0].by == "Eri's Daylight", c)
	net.clash_end(c[0])
	ok("4. …End it: the Darkness is off the map", Veils.of(rec).is_empty() and Light.clashes(net).is_empty())
	net.table_token("p1").erase("light")

	# 5. Its caster's own device: concentration over.
	net.make_dm("dm-dev")
	net.ch = {"id": "eri", "identity": {"name": "Eri"}, "state": {"concentration": "Moonbeam"}, "maps": [rec]}
	net._put_out_in("Flaming Sphere", "A Darkness")
	ok("5. another spell's end leaves mine", load("res://core/play.gd").concentration(net.ch) == "Moonbeam")
	net._put_out_in("Moonbeam", "A Darkness")
	ok("5. mine: I stop concentrating", load("res://core/play.gd").concentration(net.ch) == "")
	net.role = ""
	Light.lay(net)
	ok("5. off the table: no lights left behind", Walls.spell_lights.is_empty())
	_later()
	if ran != 51:
		print("FAIL %d checks ran, not 51: one crashed on the way" % ran)
		failed += 1
	print("spell_light: %d failed" % failed)
	quit(1 if failed else 0)
