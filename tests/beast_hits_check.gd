# What a druid's beast's hit does besides its damage (Wild Shape; core/beast_hit.gd): read from its stat block, both years,
# done on the DM's device once it's known that it hit (ui/hit_card.gd _topple) and taken back by "It misses"; its poison,
# rolled after the hit; its charge, asked before the roll; and 2024's Constrict, Web and Roar as rows of their own.
# With tests/drift2a_check.gd's sheet at a table. Through tests/all.sh (beast_hits): its own settings. -- OUT_DIR
extends "res://tests/drift2a_check.gd"

const BeastHit := preload("res://core/beast_hit.gd")
const U := preload("res://core/util.gd")
const HOW_MANY := 89

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	out = args[0] if args.size() else "/tmp"
	_words()
	_rows()
	await _dm_side()
	await _dm_poison()
	await _dm_grip()
	await _player()
	if ran != HOW_MANY:
		print("FAIL %d checks ran, not %d: one crashed on the way (or HOW_MANY is old)" % [ran, HOW_MANY])
		failed += 1
	print("beast_hits: %d failed" % failed)
	quit(1 if failed else 0)

static func druid(key: String, year: String, more := {}) -> Dictionary:
	var c := hero("Druid", 8, [], year, {"features": [{"name": "Wild Shape"}], "resources": [{"name": "Wild Shape", "max": 3, "used": 0, "reset": "short"}]}.merged(more, true))
	Play.take_shape(c, key, str(Monsters.stats(key, year).name), 11)
	return c

# As the player's sheet sends it: an attack's mastery, {} for none.
static func goes(c: Dictionary, what: String, ran_ := false) -> Dictionary:
	for a in Rules.compute(c).attacks:
		if a.name == what:
			return M.sent(c, a.merged({"ran": true}) if ran_ else a)
	return {}

# ---------- what each one's words say ----------

func _words() -> void:
	# [year, beast, attack, after a run, what it puts on, its save ("" none), the biggest it works on ("" any)]
	for x in [["2014", "wolf", "Bite", false, ["Prone"], "str 11", ""], ["2024", "wolf", "Bite", false, ["Prone"], "", "Medium"],
			["2014", "dire-wolf", "Bite", false, ["Prone"], "str 13", ""], ["2024", "dire-wolf", "Bite", false, ["Prone"], "", "Large"],
			["2014", "mastiff", "Bite", false, ["Prone"], "str 11", ""], ["2024", "mastiff", "Bite", false, ["Prone"], "", "Medium"],
			["2014", "brown-bear", "Claws", false, [], "", ""], ["2024", "brown-bear", "Claw", false, ["Prone"], "", "Large"],
			["2024", "tiger", "Rend", false, ["Prone"], "", "Large"],
			["2014", "tiger", "Claw", false, [], "", ""], ["2014", "tiger", "Claw", true, ["Prone"], "str 13", ""],
			["2014", "panther", "Claw", true, ["Prone"], "str 12", ""], ["2014", "warhorse", "Hooves", true, ["Prone"], "str 14", ""],
			["2014", "boar", "Tusk", true, ["Prone"], "str 11", ""], ["2024", "boar", "Gore", true, ["Prone"], "", "Medium"], ["2024", "boar", "Gore", false, [], "", ""],
			["2024", "elk", "Ram", true, ["Prone"], "", "Large"], ["2024", "goat", "Ram", true, [], "", ""],
			["2014", "constrictor-snake", "Constrict", false, ["Grappled", "Restrained"], "", ""],
			["2014", "giant-crab", "Claw", false, ["Grappled"], "", ""], ["2024", "giant-crab", "Claw", false, ["Grappled"], "", "Medium"],
			["2014", "giant-frog", "Bite", false, ["Grappled", "Restrained"], "", ""], ["2024", "giant-frog", "Bite", false, ["Grappled"], "", "Medium"],
			["2024", "crocodile", "Bite", false, ["Grappled", "Restrained"], "", "Medium"],
			["2014", "giant-centipede", "Bite", false, [], "", ""], ["2024", "giant-centipede", "Bite", false, ["Poisoned"], "", ""],
			["2014", "giant-rat-diseased", "Bite", false, [], "", ""], ["2024", "goblin-warrior", "Scimitar", false, [], "", ""]]:
		var m: Dictionary = M.clean({"p": "Beast", "key": x[1], "ed": x[0], "a": x[2], "ran": x[3]})
		ok("%s %s's %s%s: %s" % [x[0], x[1], x[2], " after a run" if x[3] else "", " and ".join(x[4]) if x[4].size() else "nothing more"],
			U.ag(m, "conds") == x[4] and ("%s %d" % [m.ab, int(m.dc)] if m.has("dc") else "") == x[5] and str(m.get("size", "")) == x[6], m)
	ok("a message with nobody's name, or no such beast: nothing", M.clean({"p": "Beast"}) == {} and M.clean({"p": "Beast", "key": "no-such", "ed": "2024", "a": "Bite"}) == {})
	var w := druid("wolf", "2024")
	ok("the sheet sends which beast's attack it was", goes(w, "Bite") == {"p": "Beast", "key": "wolf", "ed": "2024", "a": "Bite", "ran": false}, goes(w, "Bite"))
	ok("…nothing for one that only does damage", goes(druid("brown-bear", "2014"), "Claws") == {})
	ok("…and says it under the roll", M.if_line(w, atk(w, "Bite")) == "If it hits, and it's Medium or smaller: Prone", M.if_line(w, atk(w, "Bite")))
	var said := []
	for x in [["wolf", "2014", "Bite"], ["constrictor-snake", "2014", "Constrict"], ["giant-centipede", "2024", "Bite"]]:
		var c := druid(x[0], x[1])
		said.append(M.if_line(c, atk(c, x[2])))
	ok("…a save, a grapple, how long", said == ["If it hits: a STR save, DC 11, or Prone", "If it hits: Grappled and Restrained (escape DC 14)", "If it hits: Poisoned until the start of your next turn"], said)

# ---------- the sheet's rows ----------

func _rows() -> void:
	for x in [["spider", "Bite", "1d4"], ["scorpion", "Sting", "1d6"], ["flying-snake", "Bite", "2d4"]]:
		var d: Array = {}.merged(Monsters.stats(x[0], "2024").actions[0]).dmg
		ok("2024's %s: 1 Piercing and its poison" % x[0], d == [{"dice": "1", "type": "piercing"}, {"dice": x[2], "type": "poison"}], d)
	ok("2024's goat: 1, and 1d4 only after a run", Monsters.stats("goat", "2024").actions[0].dmg == [{"dice": "1", "type": "bludgeoning"}])
	var row := func(key: String, y: String, n: String) -> Dictionary: return atk(druid(key, y), n)
	var p: Dictionary = row.call("giant-spider", "2014", "Bite").riders[0]
	ok("2014's giant spider: its poison has a save of its own, half on a success, and leaves one at 0 alive", p.dice == "2d8" and p.type == "poison" and p.save == {"save_ab": "con", "dc": 11, "half": true, "stable": true}, p)
	p = row.call("spider", "2014", "Bite").riders[0]
	ok("…a small one's: none on a success, and it kills", p.dice == "1d4" and p.save == {"save_ab": "con", "dc": 9, "half": false}, p)
	var c: Dictionary = row.call("constrictor-snake", "2024", "Constrict")
	ok("2024's Constrict: a row with its save", c.kind == "power" and c.toHit == null and c.damage == "3d4 Bludgeoning" and c.power.save == "str" and int(c.power.dc) == 12 and c.power.cond == ["Grappled"] and c.power.size == "Medium" and c.power.turn == "action", c)
	c = row.call("giant-spider", "2024", "Web")
	ok("…the Web, 60 ft, till it's destroyed", c.power.save == "dex" and int(c.power.dc) == 13 and c.power.cond == ["Restrained"] and int(c.power.feet) == 60 and str(c.power.note).begins_with("until the web is destroyed (AC 10; HP 5") and str(c.power.again).begins_with("Recharge 5"), c)
	c = row.call("lion", "2024", "Roar")
	ok("…the lion's Roar, in place of one of its two attacks", c.power.save == "wis" and int(c.power.dc) == 11 and c.power.cond == ["Frightened"] and c.power.till == "start" and c.power.turn == "attack", c)
	ok("Swallow has no row", row.call("giant-toad", "2024", "Swallow") == {} and row.call("giant-frog", "2014", "Swallow") == {})

# ---------- the DM's device ----------

var gob := {}
var th := {}
var net_ = null

func _table_up() -> void:
	net_ = Net.get_net(self)
	net_.process_mode = Node.PROCESS_MODE_DISABLED
	th = Themes.get_theme("obsidian")
	gob = {"id": "g1", "name": "Goblin", "art": "goblin", "ed": "2024", "hp": 30, "hp_max": 30, "ac": 15, "target": "eri", "c": 11, "r": 10}
	net_.ch = {"id": "dm", "identity": {"name": "DM"}, "maps": [{"map": "user://m.png", "table": true, "grid": {"across": 40, "down": 40}, "tokens": [gob,
		{"id": "g2", "name": "Grik", "art": "goblin", "ed": "2024", "hp": 30, "hp_max": 30, "ac": 15, "c": 11, "r": 11}, {"id": "eri", "name": "Eri", "owner": "dev1", "target": "g1", "c": 10, "r": 10}]}]}
	net_.shared_file = "m.png"
	net_.role = "host"
	net_.away["dev1"] = {"name": "Eri"}  # known at this table, so in its fight
	net_.combat_log = []
	net_.fight = fight3()

func _shape(key: String, year: String) -> void:
	net_.sheets["dev1"] = druid(key, year)
	Fight.entry(net_.fight, "eri")["shape"] = key  # (as its line in the log sets it: core/table_net.gd)

func _hit(what: String, m: Dictionary, more := {}) -> Dictionary:
	HitCard.player_attack(self, th, {"who": "Eri", "dev": "dev1", "to_id": "g1", "attack": what, "dmg": 5, "type": "piercing", "roll": 18, "nofx": true, "mastery": m}.merged(more, true), net_)
	return _holder().get_meta("s")

func _holder() -> Control:
	return root.get_node("HitCards/Box").get_child(-1)

func _on(id := "g1") -> Array:
	return Fight.entry(net_.fight, id).conds.map(func(c): return str(c.n))

func _clear() -> void:
	for c in root.get_node("HitCards/Box").get_children():
		c.free()
	net_.fight = fight3()
	gob.merge({"hp": 30, "art": "goblin"}, true)

func _dm_side() -> void:
	_table_up()
	await _frames()
	_shape("wolf", "2024")
	var bite := goes(net_.sheets.dev1, "Bite")
	var s := _hit("Bite", bite)
	ok("2024's wolf: a goblin it hits is Prone, no save", _on() == ["Prone"] and str(s.mast_line) == "Bite: falls prone", [_on(), s.mast_line])
	ok("…in the history", str(net_.log_entry(str(s.log_id)).mast) == "Bite: falls prone")
	HitCard._dm_apply(self, th, net_, s, _holder(), 1)
	ok("…\"It misses\" takes it back", _on() == [] and int(gob.hp) == 30, _on())
	HitCard._dm_apply(self, th, net_, s, _holder(), 0)
	HitCard._dm_mast(self, th, net_, s, _holder())
	ok("…the DM's \"It stays up\" too", _on() == [] and HitCard._mast_word(s) == "It falls prone", HitCard._mast_word(s))
	_clear()
	_hit("Bite", bite, {"roll": 3})
	ok("a miss: nothing", _on() == [])
	_clear()
	_hit("Bite", bite, {"dmg": 40})
	ok("one that's down: nothing more", _on() == [], _on())
	_clear()
	gob.art = "ogre"
	s = _hit("Bite", bite)
	ok("an ogre is too big for a wolf", _on() == [] and str(s.mast_line).contains("too big (Medium or smaller)") and HitCard._mast_word(s) == "", s.mast_line)
	_shape("dire-wolf", "2024")
	_hit("Bite", goes(net_.sheets.dev1, "Bite"))
	ok("…not for a dire wolf", _on() == ["Prone"], _on())
	_clear()
	gob.art = "ochre-jelly"
	s = _hit("Bite", bite)
	ok("a jelly can't be knocked prone", _on() == [], s.mast_line)
	_clear()
	_shape("wolf", "2014")
	bite = goes(net_.sheets.dev1, "Bite")
	gob.art = "ogre"
	s = _hit("Bite", bite)
	ok("2014's wolf: a STR save against DC 11, for an ogre too", int(s.mast.dc) == 11 and s.mast.has("d") and str(s.mast_line).begins_with("Bite: STR save ") and str(s.mast_line).contains("vs DC 11"), s.mast_line)
	ok("…with its Strength, +4", str(s.mast_line).contains("STR save %d vs" % (int(s.mast.d) + 4)), [s.mast.d, s.mast_line])
	ok("…its dice are the DM's to see, what came of it everyone's", str(net_.log_entry(str(s.log_id)).rolls).contains("STR save") and not str(net_.log_entry(str(s.log_id)).mast).contains("save"), net_.log_entry(str(s.log_id)))
	s.mast.dc = 40
	HitCard._mast_again(self, th, net_, s, _holder())
	ok("…failed: Prone", _on() == ["Prone"], s.mast_line)
	s.mast.dc = 1
	HitCard._mast_again(self, th, net_, s, _holder())
	ok("…made: it stays up", _on() == [] and str(s.mast_line).contains("stays up"), s.mast_line)
	HitCard._dm_mast(self, th, net_, s, _holder())
	ok("…the DM may say it falls all the same", _on() == ["Prone"] and str(s.mast_line).contains("your call"), s.mast_line)
	_clear()
	_shape("giant-centipede", "2024")
	_hit("Bite", goes(net_.sheets.dev1, "Bite"))
	ok("2024's giant centipede: Poisoned till the druid's next turn starts", _on() == ["Poisoned"] and (Fight.entry(net_.fight, "g1").get("mast", []) as Array).any(func(x): return x.p == "Held" and x.by == "eri" and x.till == "start"), Fight.entry(net_.fight, "g1"))
	_clear()

# ---------- its poison ----------

func _dm_poison() -> void:
	net_.sheets["dev1"] = druid("giant-spider", "2014")
	var r := {"who": "Eri", "dev": "dev1", "to_id": "g1", "attack": "Bite: poison", "dmg": 40, "type": "poison", "save": true, "save_ab": "con", "dc": 40, "half": true, "stable": true, "nofx": true}
	HitCard.player_attack(self, th, r, net_)
	var s: Dictionary = _holder().get_meta("s")
	var has := _on()
	has.sort()
	ok("2014's spider poison brings it to 0: it lives, Poisoned and Paralyzed", int(gob.hp) == 0 and HitCard.knocked(net_, "g1") and has == ["Paralyzed", "Poisoned", "Prone", "Unconscious"], [gob.hp, has])
	ok("…the DM is told", _label_with("stable at 0, not dead") != null and str(net_.log_entry(str(s.log_id)).fort).contains("stable, not dead"), net_.log_entry(str(s.log_id)))
	HitCard._dm_ko(self, th, net_, s, _holder())
	ok("…and may let it die", not HitCard.knocked(net_, "g1") and not "Poisoned" in _on() and int(gob.hp) == 0 and HitCard._ko_word(net_, s) == "It lives", [_on(), HitCard._ko_word(net_, s)])
	HitCard._dm_ko(self, th, net_, s, _holder())
	gob.hp = 5
	HitCard.knocked_watch(net_)
	ok("…healed: awake, and still Poisoned and Paralyzed", not "Unconscious" in _on() and "Poisoned" in _on() and "Paralyzed" in _on(), _on())
	_clear()
	HitCard.player_attack(self, th, r.merged({"dmg": 20}, true), net_)
	ok("poison that leaves it up: the damage, no more", int(gob.hp) == 10 and _on() == [], [gob.hp, _on()])
	_clear()
	net_.sheets["dev1"] = druid("wolf", "2024")
	HitCard.player_attack(self, th, r, net_)
	ok("…by a 2024 druid's 2014 spider: at 0 too, not at 1 as a knock-out", int(gob.hp) == 0 and HitCard.knocked(net_, "g1"), gob.hp)
	_clear()
	var plain := r.duplicate()
	plain.erase("stable")
	HitCard.player_attack(self, th, plain, net_)
	ok("any other poison: down is down", int(gob.hp) == 0 and not HitCard.knocked(net_, "g1") and not "Paralyzed" in _on(), _on())
	_clear()

# ---------- its grapple ----------

func _dm_grip() -> void:
	_shape("constrictor-snake", "2014")
	var m := goes(net_.sheets.dev1, "Constrict")
	var s := _hit("Constrict", m)
	ok("2014's constrictor: Grappled and Restrained", _on() == ["Grappled", "Restrained"] and str(s.mast_line) == "Constrict: Grappled and Restrained", [_on(), s.mast_line])
	var Rem = load("res://core/reminders.gd")
	ok("…by the druid", str(Rem.grip(net_, Fight.entry(net_.fight, "g1")).get("by_id", "")) == "eri")
	HitCard._dm_apply(self, th, net_, s, _holder(), 1)
	ok("…\"It misses\": neither", _on() == [], _on())
	HitCard._dm_apply(self, th, net_, s, _holder(), 0)
	var g: Dictionary = HitCard.grapple_on(net_, "g1")
	ok("…its turn: Escape, against the snake's DC 14", str(g.get("who", "")) == "Eri" and int(g.get("dc", 0)) == 14 and str(g.get("rules", "")) == "2024", g)
	ok("…a 1 doesn't do it", HitCard.grapple_escape(net_, "g1", 1, 1).get("free") == false and _on() == ["Grappled", "Restrained"])
	ok("…a 20 does: free of both", HitCard.grapple_escape(net_, "g1", 20, 20).get("free") == true and _on() == [], _on())
	HitCard._dm_apply(self, th, net_, _hit("Constrict", m), _holder(), 0)
	var s2 := _hit("Constrict", m, {"to_id": "g2"})
	ok("…a second one while it holds the first: the DM is told", str(s2.mast_line).contains("holding Goblin already"), s2.mast_line)
	_clear()
	_shape("giant-octopus", "2014")
	_hit("Tentacles", goes(net_.sheets.dev1, "Tentacles"))
	ok("a giant octopus holds as far as its 15 ft reach", int(Rem.grip(net_, Fight.entry(net_.fight, "g1")).get("gap", 0)) == 3, Rem.grip(net_, Fight.entry(net_.fight, "g1")))
	_clear()

# ---------- the player's sheet ----------

func _player() -> void:
	net_.save_cb = func(): pass
	var sh = await _sheet(net_, druid("elk", "2024"))
	var asks := "Ram · after a 20 ft run?"
	seed(3)
	var go := func(): await sh.rail_attack(atk(sh.ch, "Ram"))
	go.call()
	await _frames(12)
	var got := attacks_in(sent(net_))
	ok("an elk that hasn't moved this turn: not asked", got.size() == 1 and not got[0].has("mastery") and _label(asks) == null, got)
	net_.my_turn().moved = 30
	go.call()
	await _frames(12)
	ok("after 30 ft: asked, with what it adds", _label(asks) != null and _label_with("1d6 bludgeoning more and Prone (Large or smaller)") != null)
	seed(3)
	tap(_up(_label("Yes")))
	await _frames(12)
	got = attacks_in(sent(net_))
	ok("…Yes: Prone with the hit, and its dice", got.size() == 1 and got[0].get("mastery", {}).get("ran", false) == true and str(got[0].rolls).contains("Charge: 1d6"), got)
	go.call()
	await _frames(12)
	seed(3)
	tap(_up(_label("No")))
	await _frames(12)
	got = attacks_in(sent(net_))
	ok("…No: the plain hit", got.size() == 1 and not got[0].has("mastery") and not str(got[0].rolls).contains("Charge"), got)
	sh.ch.maps[0].tokens[1].art = "adult-red-dragon"
	seed(3)
	go.call()
	await _frames(12)
	ok("…not asked at a dragon: too big", _label(asks) == null and attacks_in(sent(net_)).size() == 1)
	sh.queue_free()
	await _frames()
	# The poison, once the DM's device says it hit.
	sh = await _sheet(net_, druid("giant-spider", "2014"))
	seed(3)
	await sh.rail_attack(atk(sh.ch, "Bite"))
	got = attacks_in(sent(net_))
	ok("a giant spider's bite goes without its poison", got.size() == 1 and str(got[0].type) == "piercing" and sh._strike_wait.size() == 1, got)
	_said(net_, str(got[0].log), "Bite")
	await _frames(12)
	got = attacks_in(sent(net_))
	ok("…it hit: the poison with its save", got.size() == 1 and str(got[0].attack) == "Bite: poison" and got[0].save == true and str(got[0].save_ab) == "con" and int(got[0].dc) == 11 and got[0].half == true and got[0].stable == true and int(got[0].dmg) in range(2, 17), got)
	seed(3)
	await sh.rail_attack(atk(sh.ch, "Bite"))
	got = attacks_in(sent(net_))
	_said(net_, str(got[0].log), "Bite", {"miss": true, "taken": 0})
	await _frames(12)
	ok("…a miss: no poison", attacks_in(sent(net_)).is_empty() and sh._strike_wait.is_empty())
	sh.queue_free()
	await _frames()
	# A save in place of an attack roll.
	sh = await _sheet(net_, druid("constrictor-snake", "2024"))
	ok("Constrict's row says its DC", _label("DC 12") != null and _label_with("STR save") != null)
	await sh.rail_attack(atk(sh.ch, "Constrict"))
	got = attacks_in(sent(net_))
	ok("…sent as a save: STR 12, 3d4, Grappled", got.size() == 1 and got[0].save == true and not got[0].has("roll") and str(got[0].save_ab) == "str" and int(got[0].dc) == 12 and got[0].cond == ["Grappled"] and got[0].half == false and int(got[0].dmg) in range(3, 13), got)
	ok("…it takes the action", net_.my_turn().action == true, net_.my_turn())
	net_.turn = {}
	var ui = load("res://ui/turn_ui.gd").new()
	root.add_child(ui)
	ui.net = net_
	ui.active = true
	ui.set_character(sh.ch, "obsidian")
	ui._attack_list()
	await _frames()
	ok("…on the turn strip's Attack › with its DC", _label_with("Constrict · DC 12") != null and _label_with("Bite · +4") != null)
	ui.queue_free()
	var opp = load("res://ui/opp_card.gd").new()
	opp.net = net_
	opp.q = {"foe_id": "eri", "mover_id": "g1"}
	opp.t = sh.t
	var rows: Array = opp._rows(self).map(func(r): return r[0])
	ok("…never an opportunity attack: the bite is", rows == ["Bite"], rows)
	opp.free()
	await _frames()
	sh.ch.maps[0].tokens[1].art = "ogre"
	await sh.rail_attack(atk(sh.ch, "Constrict"))
	ok("…not at an ogre: nothing sent or spent", attacks_in(sent(net_)).is_empty() and not net_.my_turn().action)
	sh.queue_free()
	await _frames()
	# Nobody to ask: the words, as before.
	net_.role = ""
	net_.fight = {}
	var alone := druid("giant-spider", "2014")
	sh = load("res://ui/sheet.gd").new().setup(alone)
	root.add_child(sh)
	await _frames()
	var rr: Dictionary = await sh._rider_roll(atk(alone, "Bite"), false)
	ok("alone: the poison in words", str(rr.lines).contains("a CON save, DC 11, or 2d8 poison (half on a success)") and int(rr.add) == 0, rr.lines)
	sh.queue_free()
	await _frames()
