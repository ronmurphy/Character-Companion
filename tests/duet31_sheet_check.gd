# Claude Duet's list of 2026-12-31, the player's sheet: a Transmuted wall's damage on the map, what a dragonborn's breath
# ends, a Spiritual Weapon while you're a misty cloud, where 2024's Daylight goes, your own attacks while a Faerie Fire
# outlines you, and standing up at a speed of 0. And his list of 2027-01-01: what an opportunity attack is made with, a bow beside a Blinded bat, a potion and its spell together. With tests/spells_three_check.gd's table and helpers.
# Through tests/all.sh (duet31_sheet): its own settings. -- OUT_DIR
extends "res://tests/spells_three_check.gd"

const AREA := {"origin": Vector2(6, 5), "area": {"shape": "cone", "size": 15, "at": Vector2(6, 5), "dir": Vector2(1, 0)}, "monsters": [{"id": "g1", "name": "Goblin", "art": "goblin", "c": 6, "r": 5}], "allies": [], "safe": {}}
const DUETS := 45

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	out = args[0] if args.size() else "/tmp"
	net = Net.get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.save_cb = func(): pass
	Sub.source_code = "extends \"res://ui/sheet.gd\"\nvar aims := []\nvar said := \"\"\nvar asked := []\nvar answers := {}\nvar goes := {}\n" \
		+ "func _aim_first(what: String, reach_ft: int, max_ft := -1, many := false) -> String:\n\taims.append([what, reach_ft])\n\treturn \" → Goblin\"\n" \
		+ "func _toast(a, b, c = null, d = 4.0, e = null) -> void:\n\tsaid += str(a) + str(b)\n" \
		+ "func _ask_type(what: String, list: Array, last: String, words := {}, q := \"which type?\", note := \"\") -> String:\n\tasked.append([what, list, q])\n\treturn str(answers.get(what, \"\"))\n" \
		+ "func _veil_ask(_sp: Dictionary, _lv: int) -> Dictionary:\n\treturn goes\n"
	ok("the sheet stand-in reads", Sub.reload() == OK)
	var im := Image.create(400, 400, false, Image.FORMAT_RGB8)
	im.fill(Color(0.4, 0.4, 0.4))
	im.save_jpg("user://t.jpg")
	net.map_in = true
	await _cold_wall()
	await _breath()
	await _weapon_and_cloud()
	await _daylight()
	await _own_attacks()
	await _stand_up()
	await _up_close()
	await _by_a_bat()
	_potion_and_spell()
	if ran != DUETS:
		print("FAIL %d checks ran, not %d: one crashed on the way (or DUETS is old)" % [ran, DUETS])
		failed += 1
	print("duet31_sheet: %d failed" % failed)
	quit(1 if failed else 0)

# ---------- M4: "change that damage type to one of the other listed types" ----------

func _cold_wall() -> void:
	var c := hero("Sorcerer", 10, [], "2024", {"abilities": {"cha": {"base": 18}, "con": {"base": 12}}, "spells": spells(["Wall of Fire"], "2024").map(func(s): return s.merged({"source": "Sorcerer", "ability": "cha"}, true)),
		"features": [{"name": "Metamagic Options: Transmuted Spell", "source": "Metamagic", "description": ""}], "resources": [{"name": "Sorcery Points", "max": 10, "used": 0, "reset": "long"}], "spellSlots": {"standard": SLOTS.duplicate(true)}})
	for x in [["cold", ["Transmuted"]], ["fire", []]]:
		var sh = await sheet(c)
		sh.answers = {"Wall of Fire": "cold"}
		net.combat_log = []
		sh._cast(0, 4, false, false, false, x[1])
		for k in 60:
			await process_frame
			load("res://tests/srd_area_check.gd")._drawn(root)
			for p in root.get_children():
				if p.get_script() == HealPick and not p.is_queued_for_deletion():
					p._finish({"to": []})
				elif p.get_script() == TargetPick and not p.is_queued_for_deletion():
					p._finish({"id": "", "name": ""})
		var up: Array = net.combat_log.filter(func(e): return e.has("wall") and str(e.get("name", "")) == "Wall of Fire")
		var h: Dictionary = up[0].stays.get("h", up[0].get("does", {}).get("h", up[0].get("h", {}))) if up.size() else {}
		ok("a Wall of Fire%s on the map deals %s" % [" made cold with Transmuted Spell" if x[0] == "cold" else ", as it is,", x[0]], up.size() == 1 and str(h.get("type", "")) == x[0], up)
		await bye(sh)

# ---------- 11: "immediately after the target … deals damage" ----------

func _hidden_one(y: String) -> Dictionary:
	var c := caster(y, ["Fireball"])
	ItemPlay.add_spell(c, {"name": "Invisibility", "mod": 3, "hours": 1.0, "from": "dev2", "year": y})
	return c

func _breath() -> void:
	for y in ["2014", "2024"]:
		var c := _hidden_one(y)
		var sh = await sheet(c)
		ok("%s: invisible" % y, "Invisible" in Play.conditions(c), c.state)
		sh._send_area({"name": "Breath Weapon", "level": 0}, AREA, 12, "fire", {"save_ab": "dex", "dc": 14, "half": true, "magic": false})
		await _frames(6)
		ok("…a dragonborn's breath on the map %s" % ("ends it: damage dealt" if y == "2024" else "doesn't end 2014's (an attack or a spell does)"), ("Invisible" in Play.conditions(c)) == (y == "2014"), c.state)
		await bye(sh)

# ---------- 12: "no attacks and no spells" ----------

func _weapon_and_cloud() -> void:
	for y in ["2014", "2024"]:
		var c := caster(y, ["Spiritual Weapon"])
		var sh = await sheet(c)
		net.lock_off = false
		picks = [""]
		await cast(sh, "Spiritual Weapon", 2)
		picks = []
		await _shut()
		for w in SrdSpells.summons_on(c):
			if not net.table_tokens().any(func(x): return str(x.get("id", "")) == str(w.id)):
				c.maps[0].tokens.append({"id": w.id, "name": "Spiritual Weapon", "of": "eri", "c": 6, "r": 4})
		net.fight.round = int(net.fight.round) + 1
		net.turn = {}
		sh.said = ""
		(func(): sh.summon_turn("Spiritual Weapon")).call()
		await _frames(6)
		ok("%s: a Spiritual Weapon out, your next turn: who does it go for?" % y, await _shut() == 1, [SrdSpells.summons_on(c), sh.said, net.alert])
		ItemPlay.add_spell(c, {"name": "Gaseous Form", "mod": 3, "hours": 1.0, "from": "dev2", "year": y})
		sh.said = ""
		(func(): sh.summon_turn("Spiritual Weapon")).call()
		await _frames(6)
		ok("…a misty cloud: it attacks nobody, and why", await _shut() == 0 and "misty cloud" in sh.said, sh.said)
		await bye(sh)

# "Who does it go for?", closed: how many there were.
func _shut() -> int:
	var n := 0
	for p in root.get_children():
		if p.get_script() in [TargetPick, HealPick] and not p.is_queued_for_deletion():
			p._finish({"cancel": true})
			n += 1
	await _frames(3)
	return n

# ---------- 16: "an object that isn't being worn or carried" ----------

func _daylight() -> void:
	for y in ["2014", "2024"]:
		var c := caster(y, ["Daylight"])
		var sh = await sheet(c)
		c.maps[0]["light"] = "dark"
		sh.answers = {"Daylight": "me"}
		sh.goes = {"origin": Vector2(5, 5), "feet": 60, "area": {"shape": "sphere", "size": 60, "at": Vector2(5, 5)}, "mid": Vector2(5, 5)}
		await cast(sh, "Daylight")
		var lies: bool = net.combat_log.any(func(e): return str(e.get("name", "")) == "Daylight" and e.get("stays") is Dictionary)
		if y == "2014":
			ok("2014's Daylight: on something you hold, or at a spot", sh.asked.size() == 1 and Walls.token_light(c.maps[0].tokens[0]) == "daylight" and not lies, sh.asked)
		else:
			ok("2024's isn't for what you hold: at a spot, nothing to ask", sh.asked.is_empty() and Walls.token_light(c.maps[0].tokens[0]) != "daylight" and lies, [sh.asked, sh.said, net.combat_log])
		await bye(sh)

# ---------- 4: your own attacks, outlined ----------

func _own_attacks() -> void:
	var c := _hidden_one("2014")
	var sh = await sheet(c)
	var fx: Dictionary = sh._target_fx({"name": "Dagger", "kind": "weapon", "readied": true})
	ok("invisible, and the goblin doesn't see you: your advantage stands", fx.get("seen", false) != true, fx)
	net.my_entry()["conds"] = [{"n": "Outlined", "left": 10}]
	var then: Dictionary = sh._target_fx({"name": "Dagger", "kind": "weapon", "readied": true})
	ok("…outlined by a Faerie Fire: as good as seen, no advantage from it", then.get("seen", false) == true, then)
	await bye(sh)

# ---------- M7c: nobody stands up at a speed of 0 ----------

func _stand_up() -> void:
	for x in [[2, true], [4, false]]:
		var c := hero("Fighter", 5, [], "2024", {"speeds": {"walk": 30}, "speed": {"walk": 30}})
		c.state = {"conditions": [{"name": "Prone", "level": null}, {"name": "Exhaustion", "level": x[0]}, {"name": load("res://core/lasting.gd").CHILLED, "level": null}]}
		table_of(net, c)
		net.fight.cur = "eri"
		var ui = load("res://ui/turn_ui.gd").new()
		root.add_child(ui)
		ui.set_character(c, "obsidian")
		ui.net = net
		await _frames()
		var ways: Array = Rules.compute(c).speeds
		var ft := int(ways[0].value) if ways.size() else 0
		var v: Control = ui._move_tile(net.my_turn(), ui._turn_kit())
		root.add_child(v)
		tap(_up(v.find_child("StandUp", true, false)))
		await _frames()
		ok("speed %d, Prone: %s" % [ft, "up, for half of it" if x[1] else "no standing up"], ft == (30 - 5 * int(x[0]) - 10) and Play.has_condition(c, "Prone") != x[1], [ft, c.state])
		v.queue_free()
		ui.queue_free()
		await _frames()

# ---------- 2027-01-01, M1: "one melee attack", with a weapon you could throw too ----------

func _up_close() -> void:
	var OppCard = load("res://ui/opp_card.gd")
	for y in ["2014", "2024"]:
		var c := hero("Barbarian", 5, [], y, {"abilities": {"str": {"base": 16}, "dex": {"base": 12}, "con": {"base": 14}}})
		for n in ["Handaxe", "Spear", "Longbow"]:
			var it: Dictionary = load("res://core/srd_items.gd").find(n, y)
			it["equipped"] = true
			Play.add_item(c, it)
		var sh = await sheet(c)
		net.lock_off = false
		net.fight.cur = "g1"
		c.maps[0].tokens[1].c = 11  # it has walked on, 30 ft away
		var card = OppCard.new()
		card.net = net
		card.q = {"foe_id": "eri", "mover_id": "g1"}
		card.t = sh.t
		var rows: Array = card._rows(self)
		var names := rows.map(func(r): return r[0])
		ok(y + ": a handaxe and a spear for an opportunity attack, and no longbow", "Handaxe" in names and "Spear" in names and "Unarmed Strike" in names and not "Longbow" in names, names)
		var spear: Dictionary = sh.s.attacks.filter(func(a): return str(a.name) == "Spear")[0]
		ok("…a spear in both hands: 1d8, though it's 30 ft away by now", not sh._thrown_far(spear.merged({"opp": true})) and sh._thrown_far(spear) and str(spear.damage).begins_with("1d8") and str(sh.throw_line(spear, true).damage).begins_with("1d6"), spear)
		var r := []
		for i in 30:
			seed(40 + i)
			net.reaction_used = false
			sent(net)
			await rows[names.find("Handaxe")][2].call()
			await _frames(6)
			r = attacks_in(sent(net))
			if r.size() and not r[0].get("nat1", false):
				break
		ok("…rolled at the goblin, as a melee attack, with no disadvantage", r.size() == 1 and r[0].to_id == "g1" and r[0].get("melee", false) == true and not str(r[0].rolls).contains("disadvantage"), r)
		card.free()
		await bye(sh)
	for x in [[{"kind": "weapon", "beast": "Giant Octopus", "notes": "Reach 15 ft"}, true], [{"kind": "weapon", "beast": "Giant Ape", "notes": "Range (50/100)"}, false],
		[{"kind": "weapon", "ranged": true, "notes": "Martial, Thrown, Range (5/15)"}, false], [{"kind": "spell", "notes": ""}, false]]:
		ok("an opportunity attack with %s: %s" % [x[0].get("beast", "a Net" if x[0].kind == "weapon" else "a spell"), "yes" if x[1] else "no"], OppCard._up_close(x[0]) == x[1], x)

# ---------- 2027-01-01, M3 and J2: "within 5 feet of an enemy who can see you" ----------

func _by_a_bat() -> void:
	for y in ["2014", "2024"]:
		var sh = await sheet(hero("Fighter", 5, [], y))
		var toks: Array = net.ch.maps[0].tokens
		toks[2].c = 12  # the other goblins are off
		toks[3].c = 13
		toks[0].target = "g3"
		for x in [["giant-bat", true], ["goblin", false]]:
			toks[1].merge({"art": x[0], "ed": y}, true)
			Fight.set_cond(net.fight, "g1", "Blinded", false)
			var near := func() -> bool: return str(sh._target_fx({"name": "Longbow", "kind": "weapon", "ranged": true, "notes": "Range (150/600)", "readied": true}).get("dis", [])).contains("is within 5 ft of you")
			ok("%s: a bow beside a %s: disadvantage" % [y, x[0]], near.call())
			Fight.set_cond(net.fight, "g1", "Blinded", true)
			ok("…Blinded: %s" % ("still, by its blindsight" if x[1] else "none"), near.call() == x[1])
		await bye(sh)

# ---------- 2027-01-01, 3: "the effects of the same spell cast multiple times don't combine" ----------

func _potion_and_spell() -> void:
	for y in ["2014", "2024"]:
		var c := hero("Fighter", 5, [], y)
		var ac := func() -> int: return int(Rules.compute(c).armorClass.total)
		var dice := func() -> Array: return ItemPlay.weapon_dice(c).map(func(w): return str(w.dice))
		var was: int = ac.call()
		ItemPlay.drink(c, {"id": "p1", "name": "Potion of Speed"})
		ok(y + ": a Potion of Speed, +2 AC", ac.call() == was + 2, ac.call() - was)
		ItemPlay.add_spell(c, {"name": "Haste", "from": "dev2", "by": "Wiz"})
		ok("…Haste on top of it: still +2", ac.call() == was + 2, ac.call() - was)
		ItemPlay._put(c, ItemPlay.all_on(c).filter(func(r): return str(r.kind) != "spell"))
		ok("…Haste over: the potion's +2 is left", ac.call() == was + 2, ac.call() - was)
		ItemPlay.drink(c, {"id": "p2", "name": "Potion of Growth"})
		ItemPlay.add_spell(c, {"name": "Enlarge/Reduce", "choose": "Enlarge", "from": "dev2", "by": "Wiz"})
		ok("…a Potion of Growth and Enlarge: one d4 more", dice.call() == ["1d4"] and ItemPlay.grown(c) == 1, dice.call())
		ItemPlay._put(c, ItemPlay.all_on(c).filter(func(r): return str(r.kind) != "spell"))
		ItemPlay.add_spell(c, {"name": "Enlarge/Reduce", "choose": "Reduce", "from": "dev2", "by": "Wiz"})
		ok("…Growth and Reduce: a d4 more and a d4 less", dice.call().size() == 2 and ItemPlay.grown(c) == 0, dice.call())
