# How spellcasting works (SRD 5.1 pages 100-104, SRD 5.2.1 pages 104-107): what the read of section 10 found wrong
# (docs/srd/10-spellcasting.md, 2026-12-25): areas and heals that went through walls, which slot is spent, the
# one-spell rules for a reaction, a ritual's turn, the same spell twice on one, what the players hear.
# With tests/mastery_check.gd's table and helpers. Through tests/all.sh (spellcasting): its own settings. -- OUT_DIR
extends "res://tests/mastery_check.gd"

const Play := preload("res://core/play.gd")
const Area := preload("res://core/area.gd")
const Brain := preload("res://core/brain.gd")
const ItemPlay := preload("res://core/item_play.gd")
const HealTo := preload("res://core/heal_to.gd")
const HealPick := preload("res://ui/heal_pick.gd")
const MapStill := preload("res://ui/map_still.gd")
const DmCard := preload("res://ui/dm_card.gd")
const SrdSpells := preload("res://core/srd_spells.gd")
const MapShade := preload("res://ui/fx/map_shade.gd")
const TargetPick := preload("res://ui/target_pick.gd")
const ALL_OF_THEM := 132

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	out = args[0] if args.size() else "/tmp"
	_areas()
	_words()
	_twice()
	await _place()
	await _breath()
	await _none()
	await _caster()
	await _heals()
	await _readied()
	if ran != ALL_OF_THEM:
		print("FAIL %d checks ran, not %d: one crashed on the way (or ALL_OF_THEM is old)" % [ran, ALL_OF_THEM])
		failed += 1
	print("spellcasting: %d failed" % failed)
	quit(1 if failed else 0)

static func wall(x0: float, y0: float, x1: float, y1: float, more := {}) -> Dictionary:
	return {"k": "wall", "a": [x0, y0], "b": [x1, y1]}.merged(more, true)

# Who of the tokens (each on one square) is in it.
func _in(a: Dictionary, sqs: Array) -> Array:
	var toks := sqs.map(func(q): return {"c": q[0], "r": q[1]})
	return Area.in_area(toks, a, 5, func(_tk): return 1).map(func(i): return sqs[i])

# ---------- #1: walls and areas ----------

func _areas() -> void:
	var ball := {"shape": "sphere", "size": 20, "at": Vector2(10, 10)}
	var two := [[8, 9], [12, 9]]
	var w := [wall(11, 0, 11, 40)]
	var mid := Vector2(3.5, 9.5)
	ok("no wall: both sides, the area as it was", _in(ball, two) == two and Area.walled(ball, [], 5, mid) == ball and Area.squares(ball, 5) == null)
	ok("a wall far off: the same", Area.walled(ball, [wall(30, 0, 30, 40)], 5, mid) == ball)
	var cut := Area.walled(ball, w, 5, mid)
	ok("a wall: only this side", _in(cut, two) == [[8, 9]], _in(cut, two))
	ok("a shut door is one, an open one isn't", _in(Area.walled(ball, [wall(11, 0, 11, 40, {"k": "door"})], 5, mid), two) == [[8, 9]] and _in(Area.walled(ball, [wall(11, 0, 11, 40, {"k": "door", "open": true})], 5, mid), two) == two)
	ok("a window or a grate lets it through, as for cover", _in(Area.walled(ball, [wall(11, 0, 11, 40, {"k": "window"})], 5, mid), two) == two and _in(Area.walled(ball, [wall(11, 0, 11, 40, {"k": "door", "tex": "grate"})], 5, mid), two) == two)
	var sqs = Area.squares(cut, 5)
	ok("what's coloured: the squares it gets to", sqs is Array and sqs.size() > 20 and sqs.all(func(q): return q.x < 11) and Area.edges([Vector2i(0, 0), Vector2i(1, 0)]).size() == 12, sqs)
	# The point on the wall itself: the caster's side.
	var on_wall := ball.merged({"at": Vector2(11, 10)}, true)
	ok("a point on the wall: the caster's side of it", _in(Area.walled(on_wall, w, 5, mid), two) == [[8, 9]] and _in(Area.walled(on_wall, w, 5, Vector2(18.5, 9.5)), two) == [[12, 9]])
	# Round a corner: a wall with an end.
	var short := [wall(11, 9, 11, 40)]
	var behind := [[11, 10]]
	ok("behind a wall's end: a straight spell misses, one that spreads round corners doesn't", _in(Area.walled(ball, short, 5, mid), behind) == [] and _in(Area.walled(ball, short, 5, mid, false, true), behind) == behind)
	ok("…a closed room stays shut to it", _in(Area.walled(ball, w, 5, mid, false, true), two) == [[8, 9]])
	var cone := {"shape": "cone", "size": 30, "at": Vector2(9, 9.5), "dir": Vector2.RIGHT}
	ok("a cone and a line stop at it", _in(Area.walled(cone, w, 5, Vector2(8.5, 9.5)), two + [[10, 9]]) == [[10, 9]]
		and _in(Area.walled(cone.merged({"shape": "line", "width": 5}, true), w, 5, Vector2(8.5, 9.5)), two + [[10, 9]]) == [[10, 9]])
	var cube := {"shape": "cube", "size": 15, "box": Rect2(9, 8, 3, 3)}
	ok("Thunderwave's cube too", _in(Area.walled(cube, w, 5, Vector2(8.5, 9.5), true), [[10, 9], [11, 9]]) == [[10, 9]])
	for y in ["2014", "2024"]:
		ok("%s: Fireball goes round corners%s" % [y, "" if y == "2014" else ": not in these words"], Area.goes_round(SrdSpells.find("Fireball", y)) == (y == "2014"))
	ok("Shatter and a cone don't, either year", ["2014", "2024"].all(func(y): return not Area.goes_round(SrdSpells.find("Shatter", y)) and not Area.goes_round(SrdSpells.find("Cone of Cold", y))))
	# A test player's Fireball.
	var me := Rect2i(3, 9, 1, 1)
	var foes := [[9, 9], [9, 10], [12, 9]].map(func(q): return {"at": Rect2i(q[0], q[1], 1, 1)})
	ok("Auto's burst: three together, but not with a wall between", int(Brain.burst(me, foes, [], 20, 150, 5).get("foes", 0)) == 3 and Brain.burst(me, foes, [], 20, 150, 5, 3, w).is_empty() and int(Brain.burst(me, foes, [], 20, 150, 5, 2, w).get("foes", 0)) == 2)

# ---------- #2: the free rules' words ----------

func _words() -> void:
	ok("2014's Shatter and 2024's Moonbeam have their area", str(Area.of_spell(SrdSpells.find("Shatter", "2014")).get("shape", "")) == "sphere" and not Area.of_spell(SrdSpells.find("Moonbeam", "2024")).is_empty(),
		[Area.of_spell(SrdSpells.find("Shatter", "2014")), Area.of_spell(SrdSpells.find("Moonbeam", "2024"))])
	ok("2024's Greater Invisibility says what it does", str(SrdSpells.find("Greater Invisibility", "2024").description).contains("Invisible condition"), SrdSpells.find("Greater Invisibility", "2024").description)

# ---------- #5: the same spell twice on one ----------

func _hp(c: Dictionary) -> Array:
	var h: Dictionary = Rules.compute(c).hitPoints
	return [int(h.current), int(h.max)]

func _cast_on(c: Dictionary, n: String, from: String, more := {}) -> String:
	return ItemPlay.add_spell(c, {"name": n, "from": from, "by": from, "hours": 8.0}.merged(more, true))

func _twice() -> void:
	for y in ["2014", "2024"]:
		var c := hero("Fighter", 5, [], y)
		var was := _hp(c)
		var up := func(n: int) -> Array: return [was[0] + n, was[1] + n]
		_cast_on(c, "Aid", "a", {"hp": 20})
		_cast_on(c, "Aid", "b", {"hp": 5})
		ok("%s: a weaker Aid after a stronger: the stronger holds" % y, _hp(c) == up.call(20), [was, _hp(c)])
		var strong := ItemPlay.records(c).filter(func(r): return int(r.get("hp", 0)) == 20)
		ItemPlay.end(c, str(strong[0].key))
		ok("…it ends: the weaker still lasts, and counts", _hp(c)[1] == was[1] + 5 and ItemPlay.records(c).size() == 1, [was, _hp(c), ItemPlay.records(c)])
		ItemPlay.end(c, str(ItemPlay.records(c)[0].key))
		ok("…both over: as before", _hp(c)[1] == was[1] and not c.state.has("itemsWait"), _hp(c))
		var d := hero("Fighter", 5, [], y)
		_cast_on(d, "Aid", "a", {"hp": 5})
		_cast_on(d, "Aid", "b", {"hp": 20})
		ok("…a stronger over a weaker: twenty in all, not twenty-five", _hp(d) == up.call(20), [was, _hp(d)])
		ItemPlay.end(d, str(ItemPlay.all_on(d).filter(func(r): return int(r.hp) == 5)[0].key))
		ok("…the one that waited ends: nothing changes", _hp(d) == up.call(20), _hp(d))
		var hurt := hero("Fighter", 5, [], y)
		hurt.state["damage"] = 30
		_cast_on(hurt, "Aid", "a", {"hp": 5})
		_cast_on(hurt, "Aid", "b", {"hp": 20})
		ok("…the same while hurt: twenty more than before", _hp(hurt) == [was[0] - 10, was[1] + 20], [was, _hp(hurt)])
		# Two clerics' Bless.
		var e := hero("Fighter", 5, [], y)
		_cast_on(e, "Bless", "a", {"conc": "Bless"})
		_cast_on(e, "Bless", "b", {"conc": "Bless"})
		ok("two clerics' Bless: once on the sheet", ItemPlay.records(e).filter(func(r): return r.name == "Bless").size() == 1)
		ItemPlay.end_spell(e, "Bless", "b")
		ok("…one stops concentrating: the other's holds", ItemPlay.records(e).any(func(r): return r.name == "Bless" and r.from == "a"), ItemPlay.all_on(e))
		ItemPlay.end_spell(e, "Bless", "a")
		ok("…both stop: gone", ItemPlay.all_on(e).is_empty())
		_cast_on(e, "Bless", "a", {"conc": "Bless"})
		_cast_on(e, "Bless", "a", {"conc": "Bless"})
		ok("…the same cleric's again: starts over", ItemPlay.all_on(e).size() == 1)
	# An Undo of the stronger one's end puts it back.
	var u := hero()
	var w0 := _hp(u)
	_cast_on(u, "Aid", "a", {"hp": 20})
	_cast_on(u, "Aid", "b", {"hp": 5})
	u.state["damage"] = 18
	var now := _hp(u)
	var gone := ItemPlay.records(u).duplicate()
	ItemPlay.end_these(u, gone)
	ok("ended while hurt: fifteen fewer at the most, not below what's left", _hp(u) == [mini(now[0], w0[1] + 5), w0[1] + 5], [now, _hp(u)])
	ItemPlay.undo_end(u, gone)
	ok("…undone: as it was, the weaker waits again", _hp(u) == now and ItemPlay.all_on(u).size() == 2 and int(ItemPlay.records(u)[0].hp) == 20, [now, _hp(u)])
	var old := hero()
	old.state["itemsOn"] = [{"key": "k1", "kind": "spell", "name": "Bless", "fam": "Bless", "from": "", "by": "", "hours": 0.0, "rounds": 10, "at": int(Time.get_unix_time_from_system()), "conc": "Bless"}]
	ok("a character saved before: read as it was", ItemPlay.records(old).size() == 1 and ItemPlay.end_spell(old, "Bless", "") == ["Bless"] and ItemPlay.all_on(old).is_empty())
	# Haste from two: its lethargy only when the last one ends.
	var h := hero()
	_cast_on(h, "Haste", "a", {"conc": "Haste"})
	_cast_on(h, "Haste", "b", {"conc": "Haste"})
	ItemPlay.end_spell(h, "Haste", "b")
	ok("two Hastes: no lethargy while one lasts", ItemPlay.lethargy(h) == "" and ItemPlay.records(h).size() == 1, ItemPlay.all_on(h))

# ---------- a table with a wall ----------

# Eri at (5, 5), the goblin beside, the others past a wall between columns 6 and 7. Two more players: Holt this
# side, Kas behind the wall.
func _table(me: Dictionary, walls := [wall(7, 0, 7, 30)]):
	var net = Net.get_net(self)
	table_of(net, me)
	net.fight = {}
	Image.create(300, 300, false, Image.FORMAT_RGB8).save_png(out.path_join("w.png"))
	net.shared_file = "w.png"
	net.map_in = true
	var rec: Dictionary = me.maps[0]
	rec.merge({"map": out.path_join("w.png"), "walls": walls}, true)
	rec.tokens[3].merge({"c": 8, "r": 5}, true)
	rec.tokens.append_array([{"id": "holt", "name": "Holt", "owner": "dev2", "c": 5, "r": 6}, {"id": "kas", "name": "Kas", "owner": "dev3", "c": 8, "r": 6}])
	net._guest_players = [{"id": "dmdev", "name": "DM", "dm": true}, {"id": net.my_id(), "name": "Eri"}, {"id": "dev2", "name": "Holt"}, {"id": "dev3", "name": "Kas"}]
	return net

func _place() -> void:
	var net = _table(hero("Wizard", 5))
	var th: Dictionary = Themes.get_theme("obsidian")
	var spec := {"shape": "sphere", "size": 20, "range": 150, "title": "Fireball", "from_self": false}
	# The map sideways, and in 3D.
	var mv = load("res://ui/map_view.gd").new().setup(net.ch, th)
	root.add_child(mv)
	await _frames()
	var p = load("res://ui/area_place.gd").new()
	p.mv = mv
	p.t = th
	p.spec = spec
	mv.add_child(p)
	p._start()
	p.origin = Vector2(6, 5)
	var ids := func() -> Array: return p._inside().map(func(x): return str(x[1].id))
	ok("placed on the map: those past the wall aren't in it", ids.call() == ["eri", "g1", "g2", "holt"], ids.call())
	p.spec = spec.merged({"round": true}, true)
	net.ch.maps[0].walls = [wall(7, 5, 7, 30)]
	ok("…with an end to the wall, Fireball's 2014 words get round it", ids.call().has("g3"), ids.call())
	p.spec = spec
	net.ch.maps[0].walls = []
	ok("…no walls: all of them, as before", ids.call().size() == 6, ids.call())
	# A room under the fog, with a wall in it: the shape a player sees doesn't stop there, nor name who's in it.
	var rec: Dictionary = net.ch.maps[0]
	rec.merge({"fog": true, "rooms": [{"pts": [[8, 0], [30, 0], [30, 8], [8, 8]], "shown": false}],
		"grid": {"x": 0.0, "y": 0.0, "w": 1.0 / 30, "h": 1.0 / 30, "across": 30, "down": 30}}, true)
	rec.walls = [wall(9, 0, 9, 30)]
	mv._fog_update(mv._tokens())
	p.origin = Vector2(7, 5)
	ok("(the far goblin is under the fog)", mv.fog_hides_id("g3") and not mv.fog_hides_id("g2"))
	ok("a wall under the fog cuts who's in it, not what's drawn", not Area.open_to(p._walled(), 10, 4) and Area.open_to(p._shown(), 10, 4) and not Area.open_to(p._shown(), 10, 12), p._shown())
	ok("…who's hidden there is in it, and not named", ids.call().has("g3") and not p._inside_seen().any(func(x): return str(x[1].id) == "g3"), ids.call())
	p._build_bar()
	await _frames()
	ok("…nor in the bar", _label_with("In it: Goblin, Grik") != null and _label_with("Far one") == null, _labels(root).map(func(l): return l.text))
	var seen: Array = MapShade.seen_part(rec.walls, mv._shade)
	ok("…of a wall half under it, the part they see", seen.size() == 1 and absf(float(seen[0].a[1]) - 8.0) <= 0.5 and float(seen[0].b[1]) == 30.0, seen)
	rec.rooms[0].shown = true
	mv._fog_update(mv._tokens())
	ok("…the room shown: the wall counts", p._shown().has("walls") and MapShade.seen_part(rec.walls, mv._shade) == rec.walls)
	rec.fog = false
	mv._fog_update(mv._tokens())
	p.origin = Vector2(6, 5)
	net.ch.maps[0].walls = [wall(7, 0, 7, 30)]
	mv._canvas.queue_redraw()
	await _frames()
	p.queue_free()
	mv.area_place = null
	mv.queue_free()
	await _frames()
	# The phone held upright.
	var pic: Control = MapStill.make(net, net.ch, th, {})
	pic.size = Vector2(300, 300)
	pic.area_spec = spec
	pic.aim = Vector2(6, 5)
	root.add_child(pic)
	await _frames()
	ok("…the same on a phone's picture", pic.area_ids() == ["eri", "g1", "g2", "holt"], pic.area_ids())
	pic.queue_free()
	await _frames()

# The DM's "Also ask" for a breath: who's behind a wall is greyed and says so, still the DM's to ask.
func _breath() -> void:
	var net = _table(hero("Wizard", 5))
	var mv = load("res://ui/map_view.gd").new().setup(net.ch, Themes.get_theme("obsidian"))
	root.add_child(mv)
	await _frames()
	var chip := func(dev: String, from_it: bool) -> Array:
		var rows: Control = DmCard._asked_rows(mv, net.ch.maps[0].tokens[1], {"asked": [], "send": {"dc_ab": "DEX", "dc_n": 15, "dmg": 20, "from_it": from_it}}, net)
		root.add_child(rows)
		var c: Control = rows.find_child("AlsoAsk_" + dev, true, false)
		var got := [_labels(c)[0].text, c.modulate.a < 1.0]
		rows.queue_free()
		return got
	var kas: Array = chip.call("dev3", true)
	var holt: Array = chip.call("dev2", true)
	ok("a breath: Kas is behind a wall, Holt isn't", kas == ["Kas · behind a wall", true] and not str(holt[0]).contains("wall") and not holt[1], [kas, holt])
	ok("…a fireball at a point: nothing said", chip.call("dev3", false) == ["Kas", false], chip.call("dev3", false))
	mv.queue_free()
	await _frames()

# ---------- #9: a spell that can't affect it ----------

func _none() -> void:
	var net = Net.get_net(self)
	var th: Dictionary = Themes.get_theme("obsidian")
	net.role = "host"
	net._dm = net.my_id()
	net.combat_log = []
	var zom := {"id": "z1", "name": "Zombie", "art": "zombie", "ed": "2014", "hp": 22, "hp_max": 22, "ac": 8, "c": 6, "r": 5}
	net.ch = {"id": "dm", "identity": {"name": "DM"}, "state": {}, "maps": [{"map": out.path_join("w.png"), "table": true, "grid": {"across": 30, "down": 30}, "tokens": [zom]}]}
	net.fight = {}
	var line := func(n: String, more: Dictionary, dm: bool) -> String:
		HitCard.player_attack(self, th, {"who": "Eri", "dev": "dev1", "to": "Zombie", "to_id": "z1", "attack": n, "dmg": 0, "type": "", "save": true, "save_ab": "wis", "dc": 15, "spell": true, "ed": "2014", "nofx": true}.merged(more, true), net, 3)
		return str(CombatLog.words(net.combat_log[-1], th, dm)[1])
	ok("Hold Monster on a zombie: the DM reads no effect", str(line.call("Hold Monster", {"cond": ["Paralyzed"]}, true)).begins_with("no effect"), net.combat_log)
	var said: String = line.call("Hold Monster", {"cond": ["Paralyzed"]}, false)
	ok("…a player, a save that was made", said.begins_with("saved") and not said.contains("effect"), said)
	said = line.call("Blight", {"save_ab": "con", "dmg": 30, "type": "necrotic", "half": true}, false)
	ok("…Blight halves on a save, so they see it did nothing", said.begins_with("no effect"), said)
	if root.has_node("HitCards"):
		root.get_node("HitCards").free()
	await _frames()

# ---------- #3, #4, #6: the caster ----------

func _caster() -> void:
	var spells := [{"name": "Shield", "level": 1, "castingTime": "1 Reaction", "prepared": true, "source": "Wizard", "description": "+5 to AC when you are hit by an attack."},
		{"name": "Misty Step", "level": 2, "castingTime": "1 Bonus Action", "prepared": true, "source": "Wizard", "description": "You teleport up to 30 feet."},
		{"name": "Magic Missile", "level": 1, "castingTime": "1 Action", "prepared": true, "source": "Wizard", "description": "Three darts."},
		{"name": "Detect Magic", "level": 1, "castingTime": "1 Action", "prepared": true, "ritual": true, "source": "Wizard", "description": "You sense magic."},
		{"name": "Fire Bolt", "level": 0, "castingTime": "1 Action", "prepared": true, "source": "Wizard", "description": "A mote of fire."}]
	var mage := func(y: String) -> Dictionary:
		return hero("Wizard", 5, [], y, {"spells": spells.duplicate(true), "spellSlots": {"standard": [{"level": 1, "max": 4, "used": 0}, {"level": 2, "max": 3, "used": 0}], "pact": {"level": 2, "max": 2, "used": 0}}})
	# The Pact slot.
	var c: Dictionary = mage.call("2014")
	ok("the Pact slot tapped is the one spent", Play.cast(c, 1, 2, 1, true) == 2 and int(c.spellSlots.pact.used) == 1 and int(c.spellSlots.standard[1].used) == 0, c.spellSlots)
	ok("…the other one, the ordinary", Play.cast(c, 1, 2) == 2 and int(c.spellSlots.pact.used) == 1 and int(c.spellSlots.standard[1].used) == 1, c.spellSlots)
	var net = Net.get_net(self)
	table_of(net, c)
	net.fight = {}
	net.lock_off = false
	var sh = load("res://ui/sheet.gd").new().setup(c)
	root.add_child(sh)
	await _frames()
	var open: Control = sh._spell_open(1)
	root.add_child(open)
	await _frames()
	# The button says what it casts (the user's pick A, 2026-12-28: mockups/shots/app/cast-button-options.jpg).
	var row_b: Control = sh._spell_button(1)
	var row_l = row_b.find_child("CastWords", true, false)
	ok("the row's button: Misty Step, level 2", row_l != null and row_l.text == "Misty Step,\nlevel 2", row_l.text if row_l != null else "no words")
	row_b.free()
	ok("the open spell: its levels a row each, the pact slots' own", open.find_child("CastLv2", true, false) != null and open.find_child("CastLv2Pact", true, false) != null
		and _label("Misty Step, level 2") != null and _label_with("1 pact left") != null and _label_with("2 left") != null)
	ok("a cantrip's words: its name only", Play.cast_words("Spare the Dying", 0) == "Spare the Dying" and Play.cast_words("Fireball", 5) == "Fireball, level 5")
	_press(_label_with("1 pact left"))
	await _frames(8)
	ok("…on the sheet, the pact row", int(c.spellSlots.pact.used) == 2 and int(c.spellSlots.standard[1].used) == 1, c.spellSlots)
	open.queue_free()
	# A ritual.
	var said := func(what: String) -> bool: return _label_with(what) != null
	Play.set_condition(c, "Stunned", true)
	await sh._cast(3, -1, true)
	await _frames()
	ok("a ritual while Stunned: no", not said.call("No slot spent."))
	Play.set_condition(c, "Stunned", false)
	net.fight = fight3()
	net.fight.list[0].dev = net.device_id()
	net.fight.cur = "g1"
	await sh._cast(3, -1, true)
	await _frames()
	ok("…nor on a goblin's turn", not said.call("No slot spent."))
	net.fight = {}
	await sh._cast(3, -1, true)
	await _frames()
	ok("…else as before", said.call("No slot spent."))
	sh.queue_free()
	await _frames()
	# Reactions and the one-spell rules, on your own turn.
	for y in ["2014", "2024"]:
		var m: Dictionary = mage.call(y)
		table_of(net, m)
		net.fight.list[0].dev = net.device_id()
		net.fight.cur = "eri"
		var shield := {"spell": m.spells[0]}
		var info := func(i: int) -> Dictionary: return Fight.spell_info(m.spells[i], m)
		ok("%s, your turn, no spell yet: Shield is free" % y, net.act_block("reaction", 0, shield) == "", net.act_block("reaction", 0, shield))
		net.spell_cast(info.call(1))
		ok("…after Misty Step, a bonus action and a slot: no Shield", net.act_block("reaction", 0, shield) != "")
		ok("…a reaction that's no spell: yes", net.act_block("reaction") == "")
		_hit_me(net, m)
		await _frames()
		ok("…nor on the hit's card", _label("Shield") == null and _label_with("hits you") != null)
		net.turn = {}
		_hit_me(net, m)
		await _frames()
		ok("…with none cast, the card has it", _label("Shield") != null)
		_press(_label("Shield"))
		await _frames()
		ok("…Shield first, then a bonus-action spell%s" % (": no" if y == "2014" else " with a slot: no"), net.act_block("bonus", 0, {"spell": m.spells[1]}) != "", net.my_turn())
		ok("…%s" % ("then Magic Missile: yes (2014's rule is about bonus actions)" if y == "2014" else "nor Magic Missile, another slot"), (net.act_block("cast", 0, {"spell": m.spells[2]}) == "") == (y == "2014"))
		ok("…a cantrip: yes", net.act_block("cast", 0, {"spell": m.spells[4]}) == "")
		net.turn = {}
		net.reaction_used = false
		net.fight.cur = "g1"
		ok("…on the goblin's turn it's free", net.act_block("reaction", 0, shield) == "")
		root.get_node("HitCards").free()
		await _frames()

func _hit_me(net, m: Dictionary) -> void:
	if root.has_node("HitCards"):
		root.get_node("HitCards").free()
	var ac := int(Rules.compute(m).armorClass.total)
	HitCard.hit(self, m, {"id": "h1", "from": "Goblin", "attack": "Scimitar", "type": "slashing", "dmg": 5, "taken": 5, "roll": ac + 1, "ac": ac, "hp_was": 40, "hp": 35})

# A tap on the button a label is in.
func _press(l: Control) -> void:
	var p: Node = l
	while p != null and not (p is PanelContainer):
		p = p.get_parent()
	for down in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = down
		(p as Control).gui_input.emit(ev)

# ---------- #8: who a heal can go to ----------

func _heals() -> void:
	var net = _table(hero("Cleric", 5))
	var th: Dictionary = Themes.get_theme("obsidian")
	var walled := func() -> Array: return HealTo.targets(net, net.ch, 60).filter(func(x): return x.get("walled", false)).map(func(x): return x.name)
	ok("behind the wall: Kas and the far goblin, not Holt", walled.call() == ["Kas", "Far one"], HealTo.targets(net, net.ch, 60).map(func(x): return [x.name, x.get("walled")]))
	var rows := func(aside: bool) -> Array:
		var p = load("res://ui/heal_pick.gd").new()
		p._aside = aside
		p.setup(self, th, net.ch, "Healing Word", 60)
		root.add_child(p)
		var got: Array = p._targets.filter(func(x): return x.name in ["Holt", "Kas"]).map(func(x):
			var r: Control = p._row(x)
			var g := [x.name, _labels(r).any(func(l): return l.text == "behind a wall"), r.modulate.a < 1.0]
			r.free()
			return g)
		p._finish({"cancel": true})
		return got
	ok("Healing Word: Kas greyed, behind a wall", rows.call(false) == [["Holt", false, false], ["Kas", true, true]], rows.call(false))
	ok("Mass Cure Wounds, round a point you pick: nobody is", rows.call(true) == [["Holt", false, false], ["Kas", false, false]], rows.call(true))
	net.ch.maps[0].walls = []
	ok("no walls: as before", walled.call() == [] and rows.call(false) == [["Holt", false, false], ["Kas", false, false]], rows.call(false))
	await _frames()

# ---------- the Ready action: one attack or one spell off your turn, with your reaction (SRD 5.1 p. 93) ----------

# A sheet whose every d20 is a 1.
class FailSheet extends "res://ui/sheet.gd":
	func _d20(kind: String, ab: String, bonus: int, title := "", extra := "", more := {}) -> Array:
		return ["d20 (1) = 1", 1, 1, [], "", false]

func _readied() -> void:
	var net = Net.get_net(self)
	net.lock_off = false
	var bolt := {"name": "Fire Bolt", "level": 0, "castingTime": "1 Action", "prepared": true, "source": "Wizard", "attack": "ranged", "range": {"origin": "Ranged", "feet": 120}, "damage": {"dice": "1d10", "type": "fire"}, "description": "A mote of fire."}
	var orb := {"name": "Guiding Bolt", "level": 1, "castingTime": "1 Action", "prepared": true, "source": "Wizard", "attack": "ranged", "range": {"origin": "Ranged", "feet": 120}, "damage": {"dice": "4d6", "type": "radiant"}, "description": "A flash of light."}
	var step := {"name": "Misty Step", "level": 2, "castingTime": "1 Bonus Action", "prepared": true, "source": "Wizard", "description": "You teleport up to 30 feet."}
	var rit := {"name": "Detect Magic", "level": 1, "castingTime": "1 Action", "prepared": true, "ritual": true, "concentration": true, "source": "Wizard", "description": "You sense magic."}
	for y in ["2014", "2024"]:
		var m: Dictionary = hero("Wizard", 5, [], y, {"spells": [bolt, orb, step, rit].duplicate(true), "spellSlots": {"standard": [{"level": 1, "max": 4, "used": 0}, {"level": 2, "max": 3, "used": 0}]}})
		# It starts again: your turn in round 2, Ready or not, then the goblin's.
		var after := func(ready: bool) -> void:
			table_of(net, m)
			net.fight.cur = "eri"
			net.reaction_used = false
			net.my_turn()
			if ready:
				net.turn_use("action", "Ready")
			net.fight.cur = "g1"
		after.call(false)
		ok("%s, no Ready: nothing off your turn" % y, net.act_block("attack") != "" and net.act_block("cast") != "" and not net.readied())
		after.call(true)
		ok("…Ready: an attack or a spell on the goblin's turn", net.act_block("attack") == "" and net.act_block("cast", 0, {"spell": m.spells[1]}) == "")
		ok("…no bonus action, no walk, no Dash, no ritual", net.act_block("bonus") != "" and net.act_block("move") != "" and net.act_block("action") != "" and net.act_block("cast", 0, {"ritual": true}) != "")
		net.fight.round = 3
		ok("…still so in the next round, before your turn", net.readied())
		net.fight.round = 4
		ok("…not a round later", not net.readied())
		net.fight.round = 3
		net.fight.cur = "eri"
		net.my_turn()
		net.fight.cur = "g1"
		ok("…nor once your next turn has begun", not net.readied() and net.act_block("attack") != "")
		after.call(true)
		Play.set_condition(m, "Stunned", true)
		ok("…nor while Stunned", net.act_block("attack") != "")
		Play.set_condition(m, "Stunned", false)
		# It counts as cast on the turn it was readied in, for the one-spell rules (a review, 2026-12-25).
		after.call(true)
		net.turn["spells"] = [{"lv": 2, "slot": true, "ct": "bonus"}]
		var two: String = net.act_block("cast", 0, {"spell": m.spells[1]})
		ok("…Misty Step on your turn: no readied Guiding Bolt, a cantrip is fine", two.contains("on the turn you readied it") and net.act_block("cast", 0, {"spell": m.spells[0]}) == "", two)
		# A teleport you readied: there, off your turn; nowhere else, and not in the DM's Freeze.
		after.call(true)
		net.start_jump("Dimension Door", 20)
		var at := Vector2i(5, 5)
		ok("…a readied teleport moves you, only as far as it goes", net.move_why(at, Vector2i(9, 5), 5) == "" and net.move_why(at, Vector2i(10, 5), 5) != "" and net.act_block("move") != "")
		net._tcp = StreamPeerTCP.new()
		sent(net)
		net.move_mine("t.jpg", 9, 5)
		net.jump_done(true)
		net.move_mine("t.jpg", 9, 5)  # (the map sideways says it once the token has landed)
		var told: Array = sent(net).filter(func(x): return x.t == "move").map(func(x): return x.get("jump", false))
		net._tcp = null
		ok("…the host is told it's one", told == [true, true], told)
		net.frozen = true
		net.start_jump("Dimension Door", 20)
		ok("…not while the DM's Freeze is on", net.move_why(at, Vector2i(9, 5), 5) != "" and not net._may_jump("dev2"))
		net.frozen = false
		net.jump_done()
		ok("…the host lets a teleport through off its turn, not a walk", net._may_jump("dev2") and not net._may_walk("dev2") and not net._may_jump("nobody"))
		# A scroll above your slots, readied, and its check failed: gone, and the reaction with it.
		m["items"] = [{"id": "sc", "name": "Spell Scroll (Fireball)", "quantity": 1}]
		var fs = FailSheet.new().setup(m)
		root.add_child(fs)
		await _frames()
		after.call(true)
		await fs.cast_from_item(load("res://core/item_spells.gd").options(m)[0], 0)
		ok("…a readied scroll whose check fails: used up, and your reaction", int(m.items[0].quantity) == 0 and net.reaction_used, [m.items, net.turn])
		m["items"] = []
		fs.queue_free()
		await _frames()
		var sh = load("res://ui/sheet.gd").new().setup(m)
		root.add_child(sh)
		await _frames()
		# The attack.
		await sh.rail_attack(atk(m, "Fire Bolt"))
		await _frames()
		ok("…one attack: the reaction spent, no action of the turn", net.reaction_used and int(net.turn.get("attacks", 0)) == 0 and not net.turn.has("cantrip") and int(net.turn.get("rolls", 0)) == 0, net.turn)
		ok("…and no second one", net.act_block("attack") != "" and net.act_block("cast") != "")
		# At your target, with its conditions.
		after.call(true)
		net.fight.list[1].conds = [{"n": "Restrained"}]
		net.reaction_used = true  # as its roll finds it
		ok("…the target's conditions count", sh._target_fx(atk(m, "Fire Bolt").merged({"readied": true})).get("adv", []).size() == 1)
		net.reaction_used = false
		# The spell: its slot, the reaction, and the concentration it takes.
		Play.concentrate(m, "Detect Magic", "", 1)
		var was := int(m.spellSlots.standard[0].used)
		await sh._cast(1, 1)
		await _frames()
		ok("…a spell: its slot and the reaction", int(m.spellSlots.standard[0].used) == was + 1 and net.reaction_used and not net.turn.has("spells"), [m.spellSlots, net.turn])
		ok("…holding it ended the one concentrated on, and says so", Play.concentration(m) == "" and _label_with("holding a readied spell") != null, Play.concentration(m))
		await sh._cast(1, 1)
		ok("…once only", int(m.spellSlots.standard[0].used) == was + 1)
		# On your own turn nothing changes.
		after.call(false)
		net.fight.cur = "eri"
		await sh.rail_attack(atk(m, "Fire Bolt"))
		ok("…on your turn: the action, not the reaction", not net.reaction_used and str(net.turn.get("cantrip", "")) == "Fire Bolt", net.turn)
		sh.queue_free()
		await _frames()
	# Eldritch Blast: one spell, all its beams, with the one reaction.
	var w: Dictionary = hero("Warlock", 5, [], "2014", {"spells": [bolt.merged({"name": "Eldritch Blast", "source": "Warlock", "damage": {"dice": "1d10", "type": "force"}}, true)]})
	table_of(net, w)
	net.fight.cur = "eri"
	net.reaction_used = false
	net.my_turn()
	net.turn_use("action", "Ready")
	net.fight.cur = "g1"
	var eb := {"name": "Eldritch Blast"}
	net.ready_use(eb, 2)
	ok("Eldritch Blast: its second beam asks for a target too", TargetPick.wanted(self))
	ok("…and is still to come", net.reaction_used and net.act_block("attack", 2, eb) == "" and net.act_block("attack") != "")
	net.ready_use(eb, 2)
	ok("…and no third", net.act_block("attack", 2, eb) != "" and not TargetPick.wanted(self))
	net.ready_back()
	ok("…a beam not rolled after all: that one again", net.act_block("attack", 2, eb) == "" and net.reaction_used)
	net.ready_back()
	ok("…the first too: the reaction back", not net.reaction_used and net.readied())
	net.fight = {}
