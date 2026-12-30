# Darkness, Fog Cloud and Silence on the map (core/veils.gd; the user's picks of 2026-12-28): what they fill, who sees
# through them, how the host puts them on everyone's map and takes them off, and what a Silence does to who's in it. With
# tests/channel_check.gd's table and helpers. Through tests/all.sh (veils): it needs its own settings. -- OUT_DIR
extends "res://tests/channel_check.gd"

const Veils := preload("res://core/veils.gd")
const Sight := preload("res://core/sight.gd")
const Hide := preload("res://core/hide.gd")
const MapShade := preload("res://ui/fx/map_shade.gd")
const Spells := preload("res://core/srd_spells.gd")
const ALL := 80

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	out = args[0] if args.size() else "/tmp"
	_shape()
	_see()
	_attacks()
	await _host()
	await _guest()
	await _caster()
	if ran != ALL:
		print("FAIL %d checks ran, not %d: one crashed on the way (or ALL is old)" % [ran, ALL])
		failed += 1
	print("veils: %d failed" % failed)
	quit(1 if failed else 0)

static func veil(k: String, c: float, r: float, ft: int, more := {}) -> Dictionary:
	return {"id": "v-" + k, "k": k, "ft": ft, "at": [c, r], "by": "dev1", "who": "Eri", "round": false}.merged(more, true)

static func map_of(veils: Array, more := {}) -> Dictionary:
	return {"map": "x", "grid": {"across": 40, "down": 40}, "veils": veils}.merged(more, true)

# ---------- what they fill ----------

func _shape() -> void:
	var dark := veil("dark", 10, 10, 15)
	var sq := Veils.squares(map_of([dark]), [], dark)
	ok("Darkness, 15 ft: the squares whose middle is within 3 of its point", sq.size() == 32 and sq.has(Vector2i(7, 9)) and not sq.has(Vector2i(6, 10)) and not sq.has(Vector2i(7, 7)), sq.size())
	var eri := {"id": "eri", "me": true, "c": 20, "r": 20}
	var held := veil("dark", 10, 10, 15, {"id": "v-held", "on": "eri"})
	sq = Veils.squares(map_of([held]), [eri], held)
	ok("held by somebody: round their token", sq.has(Vector2i(20, 20)) and sq.has(Vector2i(17, 20)) and sq.has(Vector2i(23, 20)) and not sq.has(Vector2i(10, 10)), sq.keys())
	eri.c = 25
	ok("…and it goes where they go", Veils.squares(map_of([held]), [eri], held).has(Vector2i(28, 20)) and not Veils.squares(map_of([held]), [eri], held).has(Vector2i(20, 20)))
	ok("…their token gone: where it was cast", Veils.squares(map_of([held]), [], held).has(Vector2i(10, 10)))
	var wall := [{"k": "wall", "a": [12, 0], "b": [12, 40]}]
	sq = Veils.squares(map_of([dark], {"walls": wall}), [], dark)
	ok("a wall stops it", sq.has(Vector2i(11, 10)) and not sq.has(Vector2i(12, 10)), sq.size())
	var gap := [{"k": "wall", "a": [12, 0], "b": [12, 11]}, {"k": "wall", "a": [12, 13], "b": [12, 40]}]
	var fog := veil("fog", 10, 10, 20)
	var bent := veil("fog", 10, 10, 20, {"id": "v-round", "round": true})
	ok("2014's goes round a corner, 2024's doesn't", Veils.squares(map_of([bent], {"walls": gap}), [], bent).has(Vector2i(12, 10)) and not Veils.squares(map_of([fog], {"walls": gap}), [], fog).has(Vector2i(12, 9)))
	var big := veil("fog", 20, 20, 100)
	var many := []
	for i in 200:
		many.append({"k": "wall", "a": [i % 20 * 2, i / 20 * 4], "b": [i % 20 * 2 + 1, i / 20 * 4]})
	# The quickest of three: beside 13 other checks one alone took 911 ms (2026-12-29), and says how busy the laptop is.
	var took := []
	for i in 3:
		Veils._kept.clear()  # (else the second try is only remembered)
		var t0 := Time.get_ticks_msec()
		sq = Veils.squares(map_of([big], {"walls": many}), [], big)
		took.append(Time.get_ticks_msec() - t0)
		if took[-1] < 700:
			break
	ok("a fog from a 5th-level slot among 200 walls: worked out in time", sq.size() > 600 and took.min() < 700, [sq.size(), took])
	ok("what comes over the network is checked", Veils.clean([dark, dark, {"id": "x", "k": "sun", "ft": 5, "at": [1, 1]}, {"id": "y", "k": "fog", "ft": 20, "at": ["a", 1]}, "no", {"k": "fog"}]).size() == 1 and Veils.clean("x") == [])
	ok("…at most %d" % Veils.MOST, Veils.clean(range(40).map(func(i): return veil("fog", i, 1, 20, {"id": str(i)}))).size() == Veils.MOST)
	ok("which spells: by D&D Beyond's names too", Veils.kind("Darkness") == "dark" and Veils.kind("Fog Cloud") == "fog" and Veils.kind("Silence") == "hush" and Veils.kind("Fireball") == "")
	ok("Fog Cloud with a 3rd-level slot: 60 ft, both years", ["2014", "2024"].all(func(y): return int(load("res://core/area.gd").of_spell(Spells.find("Fog Cloud", y), 3).size) == 60))

# ---------- who sees through them ----------

func _see() -> void:
	var a := Vector2(3.5, 10.5)
	var b := Vector2(17.5, 10.5)
	var in_it := Vector2(10.5, 10.5)
	var rec := map_of([veil("dark", 10, 10, 15)])
	ok("into it, out of it, through it: nobody sees", Veils.between(rec, [], a, in_it) == "dark" and Veils.between(rec, [], in_it, a) == "dark" and Veils.between(rec, [], a, b) == "dark")
	ok("past its side: they do", Veils.between(rec, [], Vector2(3.5, 3.5), Vector2(17.5, 3.5)) == "" and Veils.between(rec, [], a, Vector2(3.5, 20.5)) == "")
	ok("Devil's Sight and truesight that reach see through it, and no farther", Veils.between(rec, [], a, b, {"dark": 120}) == "" and Veils.between(rec, [], a, b, {"dark": 60}) == "dark")
	var foggy := map_of([veil("fog", 10, 10, 20)])
	ok("fog: truesight doesn't, blindsight does", Veils.between(foggy, [], a, b, {"dark": 120, "fog": 0}) == "fog" and Veils.between(foggy, [], a, b, {"dark": 120, "fog": 120}) == "")
	ok("a Silence hides nobody", Veils.between(map_of([veil("hush", 10, 10, 20)]), [], a, in_it) == "")
	ok("the senses of a sheet", Veils.through([{"name": "Darkvision", "value": 60}]) == {"dark": 0, "fog": 0} and Veils.through([{"name": "Truesight", "value": 30}]) == {"dark": 30, "fog": 0} and Veils.through([{"name": "Blindsight", "value": 10}], 120) == {"dark": 120, "fog": 10})
	# On a player's map, by day.
	var me := {"id": "eri", "me": true, "c": 3, "r": 10}
	var gob := {"id": "g1", "art": "goblin", "c": 10, "r": 10}
	var pal := {"id": "holt", "owner": "dev2", "c": 10, "r": 11}
	var far := {"id": "g2", "art": "goblin", "c": 17, "r": 10}
	var toks := [me, gob, pal, far]
	rec["tokens"] = toks
	var hid := func(eyes := {}) -> Array: return MapShade.hidden_ids(rec, false, 60, eyes).keys()
	ok("by day: the goblin in the Darkness isn't on a player's map, nor the one behind it; a friend is", hid.call() == ["g1", "g2"], hid.call())
	ok("…with Devil's Sight they are", hid.call({"dark": 120, "fog": 0}) == [], hid.call({"dark": 120, "fog": 0}))
	ok("…the DM sees all", MapShade.hidden_ids(rec, true) == {})
	me.c = 9
	ok("beside it, inside: the goblin next to you shows, the one outside doesn't", hid.call() == ["g2"], hid.call())
	rec.veils = [veil("hush", 10, 10, 20)]
	ok("a Silence: all of them show", hid.call() == [], hid.call())
	rec.erase("veils")
	ok("none on the map: all of them show", hid.call() == [], hid.call())

func _attacks() -> void:
	var me := {"id": "eri", "me": true, "c": 3, "r": 10}
	var gob := {"id": "g1", "art": "goblin", "c": 10, "r": 10}
	var toks := [me, gob]
	var rec := map_of([veil("dark", 10, 10, 15)])
	var human := {"dark": 0, "only": 0}
	var goblin := Sight.of_block(Monsters.stats("goblin", "2014"))
	ok("by daylight, one of them in the Darkness: neither sees the other", Sight.between(rec, toks, me, gob, human, goblin, 35) == {"no_see": "veil_dark", "not_seen": "veil_dark"}, Sight.between(rec, toks, me, gob, human, goblin, 35))
	ok("…a warlock with Devil's Sight sees it, unseen", Sight.between(rec, toks, me, gob, human.merged({"dark": 120, "devil": 120}, true), goblin, 35) == {"no_see": "", "not_seen": "veil_dark"})
	ok("…a devil too, both years' stat blocks", ["2014", "2024"].all(func(y): return int(Sight.of_block(Monsters.stats("bearded-devil", y)).get("devil", 0)) == 120), Sight.of_block(Monsters.stats("bearded-devil", "2024")))
	rec.veils = [veil("fog", 10, 10, 20)]
	ok("in fog: not even with Devil's Sight; said so", Sight.between(rec, toks, me, gob, human.merged({"dark": 120, "devil": 120}, true), goblin, 35).no_see == "veil_fog" and Veils.said("veil_fog") == "in the fog")
	ok("hiding: in the fog, nobody seems to see you", Hide.in_dark(rec, toks, gob) and not Hide.in_dark(rec, toks, me))
	ok("a check by sight in it: as in the dark", Hide.gloom_at(rec, toks, gob, hero()) == "dark" and Hide.gloom_at(rec, toks, me, hero()) == "")

# ---------- the host ----------

func _line(net, dev: String, name := "Darkness", c := 10, r := 10, y := "2014") -> Dictionary:
	var e := Veils.line(net, Spells.find(name, y), "Eri", {"origin": Vector2(c, r), "feet": 15, "area": {"shape": "sphere", "size": 15, "at": Vector2(c, r)}})
	e.merge({"id": net.new_id(), "dev": dev}, true)
	return e

func _host() -> void:
	var net = Net.get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.save_cb = func(): pass
	_dm_table(net, [tok("g1", "Goblin", "goblin", 10, 9, {"hp": 7}), tok("d1", "Drow", "drow", 12, 12, {"hp": 13})])
	var rec: Dictionary = net.host_rec()
	var e := _line(net, "dev1")
	net._log_merge(e)
	ok("a player's cast comes in: it's on the host's map, spreading round corners (2014)", Veils.of(rec).size() == 1 and rec.veils[0].k == "dark" and rec.veils[0].by == "dev1" and rec.veils[0].round == true, Veils.of(rec))
	net._log_merge(e)
	ok("…once", Veils.of(rec).size() == 1)
	net._log_merge({"id": e.id, "over": true})
	ok("their concentration ends: off", Veils.of(rec).is_empty() and not rec.has("veils"))
	net._log_merge({"id": e.id, "over": false})
	ok("…taken back: on again", Veils.of(rec).size() == 1)
	net._veil_gone("dev2", false, str(e.id), "")
	ok("another player can't take it off", Veils.of(rec).size() == 1)
	net.veil_off(str(e.id))
	ok("the DM can", Veils.of(rec).is_empty() and net.log_entry(str(e.id)).get("cleared", false) == true)
	net._log_merge({"id": e.id, "over": true})
	net._log_merge({"id": e.id, "over": false})
	ok("…and the caster's Undo doesn't bring that back", Veils.of(rec).is_empty())
	e = _line(net, "dev1")
	net._log_merge(e)
	net.combat_log = []
	net._veil_gone("dev1", false, "", "dark")
	ok("its line gone from the history: its caster still ends it", Veils.of(rec).is_empty())
	e = _line(net, "dev1")
	e.veil.map = "another.png"
	net._log_merge(e)
	ok("cast on another map than the table's: not put here", Veils.of(rec).is_empty())
	# Another map up when it ends.
	e = _line(net, "dev1")
	net._log_merge(e)
	net.ch.maps.push_front({"map": out.path_join("n.png"), "table": true, "grid": {"across": 10, "down": 10}, "tokens": []})
	net.shared_file = "n.png"
	net._log_merge({"id": e.id, "over": true})
	ok("it ends while another map is up: off the first one", Veils.of(rec).is_empty())
	net.ch.maps.pop_front()
	net.shared_file = "m.png"
	# A creature's own.
	var d := _line(net, net.my_id())
	d.veil.merge({"mon": "d1", "conc": true})
	Fight.entry(net.fight, "d1")["mconc"] = "Darkness"
	net._log_merge(d)
	net._veil_tick(10000)
	ok("a drow's, while it concentrates: stays, with its name for the DM", Veils.of(rec).size() == 1 and Veils.title(rec.veils[0], rec.tokens) == "Darkness · Drow", Veils.of(rec))
	Fight.entry(net.fight, "d1")["mconc"] = ""
	net._veil_tick(20000)
	ok("…its concentration breaks: off", Veils.of(rec).is_empty())
	Fight.entry(net.fight, "d1")["mconc"] = "Darkness"
	net._veil_tick(30000)
	ok("…that hit undone: on again", Veils.of(rec).size() == 1)
	net.table_token("d1")["hp"] = 0
	net._veil_tick(40000)
	ok("…down at 0: off", Veils.of(rec).is_empty())
	# The review of 2026-12-29: cast again elsewhere, the first one goes, and doesn't come back beside it.
	net.table_token("d1")["hp"] = 13
	net._veil_tick(50000)
	var d2 := _line(net, net.my_id(), "Darkness", 25, 25)
	d2.veil.merge({"mon": "d1", "conc": true})
	net._log_merge(d2)
	net._veil_tick(60000)
	net._veil_tick(70000)
	var ids := func() -> Array: return Veils.of(rec).map(func(v): return str(v.id))
	ok("the drow casts it again elsewhere: only the new one", ids.call() == [str(d2.id)], ids.call())
	net._log_merge({"id": d2.id, "k": "fight", "cleared": true})
	net._veil_tick(80000)
	ok("…that one taken back by the DM: the first again", ids.call() == [str(d.id)], ids.call())
	var d3 := _line(net, net.my_id(), "Darkness", 20, 20)
	d3.veil.merge({"mon": "d1", "conc": true})
	net._log_merge(d3)
	net._veil_tick(90000)
	net.veil_off(str(d3.id))
	net._veil_tick(100000)
	ok("…the new one off by the Light tool: the old one stays gone", ids.call().is_empty(), ids.call())
	# The party split: its fight waits while another runs.
	var d4 := _line(net, net.my_id(), "Darkness", 21, 21)
	d4.veil.merge({"mon": "d1", "conc": true})
	net._log_merge(d4)
	var first: Dictionary = net.fight
	net.held = [first]
	net.fight = {"on": true, "id": "f2", "list": [{"id": "g1", "name": "Goblin", "init": 9}], "cur": "g1", "round": 1}
	net._veil_tick(110000)
	ok("its fight waits while another runs: it stays", ids.call() == [str(d4.id)], ids.call())
	net.held = []
	net.fight = first
	# The app closed in the fight and opened again: nothing runs, the fight's saved, the History is empty.
	var log: Array = net.combat_log
	net.combat_log = []
	net.fight = {}
	net._fought = false
	net._fight_offers = {"m.png": {"fight": first, "held": []}}
	net._veil_tick(120000)
	ok("a saved fight not picked up yet: it stays", ids.call() == [str(d4.id)], ids.call())
	first.list.filter(func(x): return x.id == "d1")[0]["mconc"] = ""
	net._veil_tick(130000)
	ok("…one it wasn't concentrating in: off", ids.call().is_empty(), ids.call())
	net._fight_offers = {}
	net.fight = first
	net.combat_log = log
	rec.erase("veils")
	# Deafened by a Silence alone: nothing a cure ends, so its Undo leaves nothing.
	var LayHands = load("res://core/lay_hands.gd")
	for own in [false, true]:
		var deaf := {"meta": {"rules": "2024"}, "state": {"hushed": true, "conditions": [{"name": "Deafened"}] if own else []}}
		var cured: Array = LayHands.end_on(deaf, ["Deafened"])
		LayHands.back_on(deaf, cured)
		deaf.state.erase("hushed")
		ok("a cure in a Silence and its Undo: %s" % ("their own Deafened is back" if own else "no Deafened stays on them"), load("res://core/play.gd").has_condition(deaf, "Deafened") == own and cured.size() == int(own), [cured, deaf.state])
	# A creature inside a Silence.
	rec["veils"] = [veil("hush", 10, 10, 20)]
	ok("a goblin inside a Silence: thunder does nothing, fire does", Monsters.after_defences(Monsters.now(net, net.table_token("g1")), 9, "Thunder")[0] == 0 and Monsters.after_defences(Monsters.now(net, net.table_token("g1")), 9, "fire")[0] == 9)
	net.table_token("g1").c = 30
	ok("…outside: all of it", Monsters.after_defences(Monsters.now(net, net.table_token("g1")), 9, "Thunder")[0] == 9)
	net.table_token("g1").merge({"c": 13, "r": 9, "size": "Large"}, true)
	ok("…a Large one half in it: \"entirely inside\"", not net.hushed("g1"))
	rec.erase("veils")
	# The DM's Light tool lists what's on the map; one that lands a moment after its Cast (a DM who joined as a guest) too.
	var im := Image.create(200, 200, false, Image.FORMAT_RGB8)
	im.fill(Color(0.6, 0.6, 0.6))
	im.save_png(str(rec.map))
	net.ch["kind"] = "dm"
	var mv = load("res://ui/map_view.gd").new().setup(net.ch, load("res://ui/themes.gd").get_theme("obsidian"))
	root.add_child(mv)
	await _frames()
	load("res://ui/dm_strip.gd").toggle(mv)
	await _frames()
	var st = mv.walls_edit
	st.pick("light")
	var chips := func() -> int: return st.find_children("VeilOff*", "", true, false).filter(func(n): return not n.is_queued_for_deletion()).size()
	ok("the Light tool: the three spells, none on the map", ["VeilDarkness", "VeilFogCloud", "VeilSilence"].all(func(n): return st.find_child(n, true, false) != null) and chips.call() == 0, chips.call())
	st._veils_again()
	rec["veils"] = [veil("fog", 10, 10, 20)]
	await create_timer(0.5).timeout
	ok("…one that lands a moment later is listed", chips.call() == 1, chips.call())
	st._veil_off("v-fog", "Fog Cloud")
	await create_timer(0.5).timeout
	ok("…a tap on its name takes it off, and off the list", Veils.of(rec).is_empty() and chips.call() == 0, [Veils.of(rec), chips.call()])
	await _by_hand(net, mv, rec)
	mv.queue_free()
	await _frames()
	rec.erase("veils")
	net.role = ""
	await _frames()

# The Light tool's own spell or wall, with Tools closed while the DM looks for the place (the laptop, 2026-12-30: "Cast
# here" did nothing).
func _by_hand(net, mv, rec: Dictionary) -> void:
	var strip = load("res://ui/dm_strip.gd")
	var note := func() -> String: return " ".join(mv._note_node.find_children("", "Label", true, false).map(func(l): return str(l.text))) if is_instance_valid(mv._note_node) and not mv._note_node.is_queued_for_deletion() else ""
	mv.walls_edit._veil_put("Darkness")
	await _frames()
	_press(_button("Cast here"))
	await _frames()
	ok("the DM's own Darkness, Tools open: on the map, its name to tap", Veils.of(rec).size() == 1 and is_instance_valid(mv.walls_edit._tip) and not note.call().contains("everyone's map"), [Veils.of(rec), note.call()])
	mv.walls_edit._veil_off(str(rec.veils[0].id), "Darkness")
	mv.walls_edit._veil_put("Fog Cloud")
	await _frames()
	strip.toggle(mv)
	await _frames()
	ok("…Tools closed meanwhile: still being placed", mv.walls_edit == null and is_instance_valid(mv.area_place))
	_press(_button("Cast here"))
	await _frames()
	ok("…\"Cast here\" puts it on the map, and the map says so", Veils.of(rec).map(func(v): return str(v.k)) == ["fog"] and note.call().begins_with("Fog Cloud is on everyone's map."), [Veils.of(rec), note.call()])
	_press(_button("Undo"))
	await _frames()
	ok("…its Undo takes it off", Veils.of(rec).is_empty(), Veils.of(rec))
	# A wall, the same way.
	var SW = load("res://core/spell_walls.gd")
	for how in ["put", "cancel", "swap"]:
		strip.toggle(mv)
		await _frames()
		mv.walls_edit.pick("light")
		mv.walls_edit._wall_put("Wall of Force")
		await _frames()
		strip.toggle(mv)
		await _frames()
		var p = root.find_child("WallPlace", true, false)
		var asked := p != null  # (freed once it's answered)
		if how == "swap":
			net.shared_file = "other.png"
		if p != null:
			p._finish({"cancel": true} if how == "cancel" else {"wall": [Vector2i(3, 3), Vector2i(4, 3)]})
		await _frames()
		net.shared_file = "m.png"
		var up: int = SW.on(net, rec).size()
		if how == "put":
			ok("a wall, Tools closed meanwhile: it stands, and the map says so", asked and up == 1 and note.call().begins_with("Wall of Force stands on everyone's map."), [up, note.call()])
			_press(_button("Undo"))
			await _frames()
			ok("…its Undo takes it off", SW.on(net, rec).is_empty() and note.call() == "", note.call())
		elif how == "cancel":
			ok("…cancelled: nothing stands, nothing's said", asked and up == 0 and note.call() == "", [up, note.call()])
		else:
			ok("…another map on the table by then: not put there, and it says so", asked and up == 0 and note.call().begins_with("The table's map changed"), [up, note.call()])

func _press(c: Control) -> void:
	if c == null:
		return
	for down in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = down
		c.gui_input.emit(ev)

# The button under a label with these words.
func _button(words: String) -> Control:
	for l in root.find_children("", "Label", true, false):
		if str(l.text) == words and l.is_visible_in_tree() and not l.is_queued_for_deletion():
			var c: Node = l
			while c != null and not (c is Control and c.gui_input.get_connections().size()):
				c = c.get_parent()
			if c != null and not c.is_queued_for_deletion():
				return c
	return null

# ---------- a player's device ----------

static func _sent(net) -> String:
	return "".join(net._out.map(func(b): return b.get_string_from_utf8()))

func _guest() -> void:
	var net = Net.get_net(self)
	var me := hero("Fighter", 5, [weapon("Longsword", "1d8", "Slashing")], "2024")
	table_of(net, me)
	net.map_in = true
	net.map_there = true
	var rec: Dictionary = me.maps[0]
	var walls := {"t": "walls", "file": "t.jpg", "walls": [], "rooms": [], "fog": false, "light": "day", "lights": [], "nogo": []}
	net._guest_message(walls.merged({"veils": [veil("hush", 5, 5, 20)]}))
	ok("the host's word brings it to a player's map", Veils.of(rec).size() == 1, rec.get("veils"))
	ok("not Deafened yet, before it's looked at", not Play.has_condition(me, "Deafened"))
	net._hush_tick()
	ok("inside a Silence: Deafened", Play.has_condition(me, "Deafened") and Play.conditions(me).count("Deafened") == 1)
	ok("…and immune to thunder, not to fire", Play.after_defenses(me, 10, "thunder")[0] == 0 and Play.after_defenses(me, 10, "fire")[0] == 10, Play.after_defenses(me, 10, "thunder"))
	rec.tokens[0].c = 20
	net._hush_tick()
	ok("out of it: neither", not Play.has_condition(me, "Deafened") and Play.after_defenses(me, 10, "thunder")[0] == 10)
	rec.tokens[0].c = 5
	net._hush_tick()
	net._guest_message(walls)
	net._hush_tick()
	ok("it ends: off their map, and they hear again", Veils.of(rec).is_empty() and not Play.has_condition(me, "Deafened"))
	net._out.clear()
	net._dm = net.device_id()
	rec["veils"] = [veil("dark", 5, 5, 15)]
	net.walls_changed(rec)
	ok("a DM at a player's table never sends the host its own copy", net._out.size() == 1 and _sent(net).contains("dm_walls") and not _sent(net).contains("veils"))
	net._dm = "dmdev"
	rec.erase("veils")
	await _frames()

# ---------- casting ----------

func _caster() -> void:
	var net = Net.get_net(self)
	var me := cleric(5)
	table_of(net, me)
	net.map_in = true
	net.map_there = true
	me.maps[0].veils = [veil("hush", 5, 5, 20)]
	net._hush_tick()
	var sh = load("res://ui/sheet.gd").new().setup(me)
	root.add_child(sh)
	await _frames()
	var word := Spells.find("Healing Word", "2024")
	ok("inside a Silence: no spell with words", sh._no_casting("Healing Word", word))
	ok("…a Subtle one, or one with none, is cast", not sh._no_casting("Healing Word", word, Callable(), false, true) and not sh._no_casting("Quiet", {"name": "Quiet", "components": "S"}))
	me.maps[0].erase("veils")
	net._hush_tick()
	ok("outside: cast", not sh._no_casting("Healing Word", word))
	net.combat_log = []
	var said: Array = sh._veil_send(Spells.find("Fog Cloud", "2024"), {"origin": Vector2(9, 9), "feet": 40, "area": {"shape": "sphere", "size": 40, "at": Vector2(9, 9)}, "from": Vector2(5.5, 5.5)})
	var e: Dictionary = net.combat_log.back() if net.combat_log.size() else {}
	ok("cast: a line for the host, where it goes and how wide", said.size() == 1 and str(e.get("k", "")) == "area" and Veils.from_line(e).get("ft", 0) == 40 and Veils.from_line(e).at == [9.0, 9.0] and Veils.from_line(e).k == "fog", e)
	ok("…in History, in words", str(load("res://ui/combat_log.gd").words(e, sh.t)).contains("40 ft round it, on the map"))
	ok("no map to put it on: nothing sent", sh._veil_send(Spells.find("Fog Cloud", "2024"), {}).is_empty())
	net._zone_over("Fog Cloud", true)
	ok("its concentration ends: the line says so, for the host", net.log_entry(str(e.id)).get("over", false) == true)
	net.combat_log = []
	net._out.clear()
	me.maps[0].veils = [veil("fog", 5, 5, 20)]
	net._zone_over("Fog Cloud", true)
	ok("…its line gone from the history: the host is told another way", _sent(net).contains("veil_off"), _sent(net))
	sh.queue_free()
	await _frames()
