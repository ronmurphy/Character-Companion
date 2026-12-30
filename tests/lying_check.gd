# A lasting spell where it lies on the map (core/lying.gd, ui/fx/veil_layer.gd): a player's from its line in History, a
# monster's from its token; what ends each; Cloudkill moving on; its picture and its name on both maps.
# Through tests/all.sh (lying). -- OUT_DIR
extends "res://tests/monster_zones_check.gd"

const Lying := preload("res://core/lying.gd")
const VeilLayer := preload("res://ui/fx/veil_layer.gd")

func _line(net, name: String, ed: String, conc: bool, area: Dictionary, dev := "d1") -> String:
	var id: String = net.new_id()
	net.log_put({"id": id, "k": "area", "who": "Eri", "name": name, "dev": dev, "in": [], "in_ids": [], "safe": [], "at": Time.get_unix_time_from_system(), "stays": Lying.stays(net, name, conc, ed)}.merged(area))
	return id

func _run() -> void:
	var net = load("res://core/table_net.gd").get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.save_cb = func(): pass
	var toks := [{"id": "p1", "name": "Eri", "owner": "d1", "c": 2, "r": 8}, {"id": "o1", "name": "Orc", "c": 9, "r": 7, "hp": 15, "hp_max": 15}]
	var rec := {"map": "res://art/wizard.png", "table": true, "grid": {"across": 20, "down": 20, "x": 0.0, "y": 0.0, "w": 0.05, "h": 0.05, "feet": 5}, "walls": [], "tokens": toks}
	net.ch = {"id": "dm", "kind": "dm", "identity": {"name": "DM"}, "state": {}, "maps": [rec]}
	net.shared_file = "wizard.png"
	net.role = "host"
	net.make_dm(net.device_id())
	var names := func() -> Array: return Lying.on(net, net.host_rec(), net.table_tokens()).map(func(z): return z.n)
	ok("nothing cast: nothing lies there", names.call() == [])
	var web := _line(net, "Web", "2024", true, {"shape": "cube", "feet": 20, "bx": 4.0, "by": 4.0, "bn": 4.0})
	var z: Dictionary = Lying.on(net, net.host_rec(), net.table_tokens())[0]
	ok("a Web: its 16 squares, and no more", z.sqs.size() == 16 and z.box == Rect2i(4, 4, 4, 4), z)
	ok("on a map that isn't the table's: none", Lying.on(net, rec.duplicate(true), toks) == [])
	net.log_put({"id": web, "over": true})
	ok("its concentration over: gone", names.call() == [])
	net.log_put({"id": web, "over": false})
	ok("an Undo of that: back", names.call() == ["Web"])
	_line(net, "Moonbeam", "2014", true, {"shape": "sphere", "feet": 5, "c": 10.0, "r": 3.0})
	ok("the same player's next concentration takes its place", names.call() == ["Moonbeam"], names.call())
	var first := _line(net, "Grease", "2024", false, {"shape": "cube", "feet": 10, "bx": 12.0, "by": 12.0, "bn": 2.0})
	ok("one with no concentration lies beside it", names.call().size() == 2 and "Grease" in names.call(), names.call())
	ok("a Fireball leaves nothing", Lying.stays(net, "Fireball", false, "2024").is_empty() and Lying.stays(net, "Control Water", true, "2024").is_empty())
	net.log_put({"id": first, "undone": true})
	ok("a cast taken back: gone", not "Grease" in names.call(), names.call())
	# In a fight: Cloudkill, by its caster's own turns.
	net.fight = {"on": true, "id": "f1", "round": 1, "cur": "p1", "map": "wizard.png", "list": [{"id": "p1", "dev": "d1", "name": "Eri", "init": 15, "conds": [], "conc": "Cloudkill"}, {"id": "o1", "dev": "", "name": "Orc", "init": 9, "conds": []}]}
	ok("a fight whose caster holds another spell: the Moonbeam is gone", not "Moonbeam" in names.call(), names.call())
	var ck := _line(net, "Cloudkill", "2024", true, {"shape": "sphere", "feet": 20, "c": 8.0, "r": 8.0}, "d1")
	var c0: Dictionary = Lying.on(net, net.host_rec(), net.table_tokens()).filter(func(x): return x.n == "Cloudkill")[0]
	var want := {}
	for r in 20:
		for c in 20:
			if net._in_zone({"id": "x", "c": c, "r": r}, Lying.shape(net, net.log_entry(ck))):
				want[Vector2i(c, r)] = true
	ok("a Cloudkill: exactly the squares whose creatures save", c0.sqs.size() == want.size() and want.size() > 40 and want.keys().all(func(q): return c0.sqs.has(q)), [c0.sqs.size(), want.size()])
	net.as_dev = "d1"
	ok("on the turn it was cast it stays put", Lying.drifts(net, net.table_token("p1")) == [])
	net.fight.round = 2
	var d: Array = Lying.drifts(net, net.table_token("p1"))
	ok("as its caster's next turn starts it's 10 ft further away", d.size() == 1 and d[0][1].c == 10.0 and d[0][1].r == 8.0, d)
	net.log_put({"id": ck}.merged(d[0][1]))
	ok("…once a turn", Lying.drifts(net, net.table_token("p1")) == [])
	ok("…and the outline goes along", Lying.on(net, net.host_rec(), net.table_tokens()).filter(func(x): return x.n == "Cloudkill")[0].mid == Vector2(10, 8))
	ok("it's no spell to move by hand", Lying.mine_to_move(net).is_empty())
	net.as_dev = ""
	net.fight.list[0].conc = ""
	ok("it's lost with the concentration in the fight, whoever's device is gone", not "Cloudkill" in names.call(), names.call())
	net.fight.list[0].conc = "Moonbeam"
	var mb := _line(net, "Moonbeam", "2014", true, {"shape": "sphere", "feet": 5, "c": 10.0, "r": 3.0})
	net.as_dev = "d1"
	var mine: Dictionary = Lying.mine_to_move(net)
	ok("a Moonbeam is its caster's to move", str(mine.get("id", "")) == mb, mine)
	# In a fight it takes the caster's action (the user, 2026-12-30: "if it does, then it's counted as such").
	var dm: String = net.dm
	net.dm = "d9"
	ok("not on the turn it's cast", "next turn" in Lying.stuck(net, mine, Vector2(6, 6)), Lying.stuck(net, mine, Vector2(6, 6)))
	net.fight.round = 3
	net.fight.cur = "o1"
	ok("not on another's turn", Lying.go(net, mine, Vector2(6, 6)).begins_with("Not your turn") and float(net.log_entry(mb).c) == 10.0, Lying.stuck(net, mine, Vector2(6, 6)))
	net.fight.cur = "p1"
	ok("not 65 ft away", "65 ft" in Lying.go(net, mine, Vector2(10, 16)) and not net.my_turn().get("action", false), Lying.stuck(net, mine, Vector2(10, 16)))
	ok("60 ft: it goes, and the action is used", Lying.go(net, mine, Vector2(6, 6)) == "" and net.my_turn().get("action", false) == true and float(net.log_entry(mb).c) == 6.0, net.my_turn())
	ok("…so not a second time", Lying.go(net, net.log_entry(mb), Vector2(7, 7)) == "Your action is used.", Lying.stuck(net, mine, Vector2(7, 7)))
	ok("…and what \"Not used after all\" puts back is kept", net.my_turn().get("act_undo", {}).get("lies") == {"id": mb, "c": 10.0, "r": 3.0, "mx": 10.0, "my": 3.0}, net.my_turn().get("act_undo"))
	var sig: int = Lying.sig(net)
	net.log_put({"id": mb, "c": 7.0})
	ok("the upright phone hears that it moved", Lying.sig(net) != sig)
	net.log_put({"id": mb, "c": 6.0})
	net.dm = dm
	net.fight.round = 2
	net.as_dev = "d2"
	ok("…and nobody else's", Lying.mine_to_move(net).is_empty())
	net.as_dev = ""
	ok("moved: its 4 squares are round the new crossing", Lying.on(net, net.host_rec(), net.table_tokens()).filter(func(x): return x.n == "Moonbeam")[0].box == Rect2i(5, 5, 2, 2))
	# A slick with no concentration: its ten rounds, in the fight it was cast in.
	var gr := _line(net, "Grease", "2024", false, {"shape": "cube", "feet": 10, "bx": 1.0, "by": 1.0, "bn": 2.0})
	net.fight.round = 11
	ok("a Grease in its tenth round is there", Lying.lines(net).any(func(e): return str(e.id) == gr))
	net.fight.round = 12
	ok("…and gone after it", not Lying.lines(net).any(func(e): return str(e.id) == gr))
	net.veil_off(mb)
	ok("the DM takes one off", not "Moonbeam" in names.call(), names.call())
	# A monster's, from its token.
	Fight.entry(net.fight, "o1")["mconc"] = "Cloudkill"
	net.token_put("o1", {"keeps": {"Cloudkill": {"g": "", "round": 12, "turn": "x", "fight": "f1", "zone": {"y": "2024", "ab": "con", "dc": 15, "dice": "5d8", "type": "poison", "half": true, "conc": true, "rounds": 100, "at": [14, 14]}}}})
	var m: Array = Lying.on(net, net.host_rec(), net.table_tokens())
	ok("a monster's Cloudkill lies there too", m.size() == 1 and m[0].n == "Cloudkill" and m[0].who == "Orc" and m[0].mid == Vector2(14, 14), m)
	if m.size():
		ok("…the squares the turn order asks about", m[0].sqs.keys().all(func(q): return Zones.inside(net, Zones.on(net)[0], {"id": "y", "c": q.x, "r": q.y}, [])))
	Fight.entry(net.fight, "o1").erase("mconc")
	ok("…till it loses its concentration", names.call() == [], names.call())
	# The layer: a picture each, flat and first, and nothing that has to be drawn again.
	var MapShade = load("res://ui/fx/map_shade.gd")
	var sh = MapShade.new()
	root.add_child(sh)
	Fight.entry(net.fight, "o1")["mconc"] = "Cloudkill"
	sh.lies = Lying.on(net, net.host_rec(), net.table_tokens())
	var tex := ImageTexture.create_from_image(Image.create(200, 200, false, Image.FORMAT_RGB8))
	sh.renew(net.host_rec(), net.table_tokens(), tex, Vector2.ZERO, Vector2(20, 20), true)
	ok("the layer has its picture", sh.veil.shown.size() == 1 and sh.veil.shown[0].fx == "lying" and sh.veil.shown[0].box == (sh.lies[0].box as Rect2i).grow(1), sh.veil.shown)
	ok("…a still one: the map may rest", sh.veil.smokes == false)
	ok("the 3D map has every setting it's given", sh.veil.shown[0].has.all(func(n): return sh.veil.shown[0].mat.get_shader_parameter(n) != null))
	# Two spells side by side: no name over another (the pictures of 2026-12-30: "Moonbeam" lay over "Cloudkill").
	var both := [{"n": "Cloudkill", "who": "Orc", "ink": Color.GREEN, "box": Rect2i(4, 4, 8, 8), "sqs": {Vector2i(6, 4): true, Vector2i(7, 4): true, Vector2i(8, 4): true, Vector2i(9, 4): true}},
		{"n": "Moonbeam", "who": "Eri", "ink": Color.BLUE, "box": Rect2i(6, 4, 2, 2), "sqs": {Vector2i(6, 4): true, Vector2i(7, 4): true}}]
	sh.veil.lies = both
	sh.dm = true
	var f: Font = load("res://ui/themes.gd").get_theme("obsidian").fb
	for px in [60.0, 14.0]:
		var at: Array = sh.veil.name_spots(sh, f, func(v: Vector2) -> Vector2: return v * px, 2.0)
		ok("two spells' names, a square %d wide: both there, clear of each other" % px, at.size() == 2 and not at[0][2].intersects(at[1][2]), at.map(func(x): return [x[1], x[2]]))
	var cl: Rect2 = sh.veil.clear_of(Rect2(100, 50, 80, 20), 60, 260, [Rect2(90, 50, 60, 20)], 4.0)
	ok("…the wide one moves along its own edge", cl == Rect2(154, 50, 80, 20), cl)
	sh.lies = []
	sh.renew(net.host_rec(), net.table_tokens(), tex, Vector2.ZERO, Vector2(20, 20), true)
	ok("over: the layer is empty", sh.veil.shown.is_empty())
	sh.queue_free()
	net.role = ""
	if ran != 40:
		print("FAIL %d checks ran, not 40: one crashed on the way" % ran)
		failed += 1
	print("lying: %d failed" % failed)
	quit(1 if failed else 0)
