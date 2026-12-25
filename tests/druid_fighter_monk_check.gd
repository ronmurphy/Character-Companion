# What the Druid's, Fighter's and Monk's features do in play (core/class_play.gd, core/play.gd at_initiative and
# defies_death, core/bonus.gd, core/maker.gd; SRD section 4, docs/srd/04-druid-fighter-monk.md).
# With tests/mastery_check.gd's table and helpers. Through tests/all.sh (druid_fighter_monk): its own settings. -- OUT_DIR
extends "res://tests/mastery_check.gd"

const ClassPlay := preload("res://core/class_play.gd")
const Effects := preload("res://core/effects.gd")
const Play := preload("res://core/play.gd")
const Bonus := preload("res://core/bonus.gd")
const Channel := preload("res://core/channel.gd")
const U := preload("res://core/util.gd")
const BuildPlan := preload("res://core/build_plan.gd")
const ALL_OF_THEM := 78

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	out = args[0] if args.size() else "/tmp"
	_starts()
	_survivor()
	_fury()
	_counters()
	_beast()
	await _strike_asks()
	await _strike_word()
	await _at_the_table()
	if ran != ALL_OF_THEM:
		print("FAIL %d checks ran, not %d: one crashed on the way (or ALL_OF_THEM is old)" % [ran, ALL_OF_THEM])
		failed += 1
	print("druid_fighter_monk: %d failed" % failed)
	quit(1 if failed else 0)

static func feats(names: Array) -> Array:
	return names.map(func(n): return {"name": n, "kind": "class"})

# One with a counter: names on the sheet, the counter's name, its most and how many are used.
func _with(cls: String, lv: int, year: String, names: Array, res: String, most: int, used: int) -> Dictionary:
	return hero(cls, lv, [], year, {"features": feats(names), "resources": [{"name": res, "max": most, "used": used, "reset": "short"}]})

func _starts() -> void:
	var left := func(c: Dictionary) -> int:
		Play.at_initiative(c)
		return int(c.resources[0].max) - int(c.resources[0].used)
	ok("Perfect Self: no ki left, 4 back; with one left, none", left.call(_with("Monk", 20, "2014", ["Perfect Self"], "Ki Points", 20, 20)) == 4 and left.call(_with("Monk", 20, "2014", ["Perfect Self"], "Ki Points", 20, 19)) == 1)
	ok("…by D&D Beyond's name, Ki", left.call(_with("Monk", 20, "2014", ["Perfect Self"], "Ki", 20, 20)) == 4)
	ok("Perfect Focus: 3 or fewer become 4; 5 stay 5", left.call(_with("Monk", 15, "2024", ["Perfect Focus"], "Focus Points", 15, 12)) == 4 and left.call(_with("Monk", 15, "2024", ["Perfect Focus"], "Focus Points", 15, 10)) == 5)
	ok("a monk of 14: nothing comes back", left.call(_with("Monk", 14, "2024", [], "Focus Points", 14, 14)) == 0)
	ok("2024's Archdruid: one Wild Shape back with none left, else none", left.call(_with("Druid", 20, "2024", ["Archdruid"], "Wild Shape", 4, 4)) == 1 and left.call(_with("Druid", 20, "2024", ["Archdruid"], "Wild Shape", 4, 2)) == 2)
	ok("…said in words", Play.at_initiative(_with("Druid", 20, "2024", ["Archdruid"], "Wild Shape", 4, 4)) == ["Archdruid: one use of Wild Shape back"])

func _survivor() -> void:
	for y in ["2014", "2024"]:
		var c := hero("Fighter", 18, [], y, {"features": feats(["Survivor"])})
		var hp: Dictionary = Rules.compute(c).hitPoints
		var n := 5 + int(Rules.compute(c).abilities.con.mod)
		c.state["damage"] = int(hp.max) - int(hp.max) / 2
		var at := int(Rules.compute(c).hitPoints.current)
		var said := ClassPlay.turn_start(c, "f/1/eri")
		ok(y + " Survivor: 5 + CON back at half", int(Rules.compute(c).hitPoints.current) == at + n and said == ["Survivor: %d hit points back" % n], said)
		c.state["damage"] = int(hp.max) - 1
		ok(y + "…once a turn", ClassPlay.turn_start(c, "f/1/eri") == [] and int(Rules.compute(c).hitPoints.current) == 1)
		c.state["damage"] = int(hp.max) - int(hp.max) / 2 - 1
		ok(y + "…not above half", ClassPlay.turn_start(c, "f/2/eri") == [])
		c.state["damage"] = int(hp.max)
		ok(y + "…not at 0", ClassPlay.turn_start(c, "f/3/eri") == [] and int(Rules.compute(c).hitPoints.current) == 0)
		# Defy Death is 2024's only.
		ok(y + (" Defy Death: advantage on death saves" if y == "2024" else ": no Defy Death"), ("Defy Death" in Play.d20_effects(c, "save", "").adv) == (y == "2024"), Play.d20_effects(c, "save", ""))
		var up := Play.death_save(c, 18)
		ok(y + ("…an 18 gets them up" if y == "2024" else "…an 18 is a success"), int(Rules.compute(c).hitPoints.current) == (1 if y == "2024" else 0) and int(up.success) == (0 if y == "2024" else 1), up)
	ok("not on other saves", not ("Defy Death" in Play.d20_effects(hero("Fighter", 18, [], "2024", {"features": feats(["Survivor"])}), "save", "con").adv))
	var plain := hero("Fighter", 17, [], "2024")
	plain.state["damage"] = 999
	Play.death_save(plain, 19)
	ok("a 19 without it: a success, still down", int(Rules.compute(plain).hitPoints.current) == 0)
	var h := hero("Fighter", 10, [], "2024", {"features": feats(["Heroic Warrior"])})
	ok("Heroic Warrior: Heroic Inspiration as the turn starts", ClassPlay.turn_start(h, "f/1/eri") == ["Heroic Warrior: you have Heroic Inspiration"] and Play.inspiration(h))
	ok("…nothing said when they have it", ClassPlay.turn_start(h, "f/2/eri") == [])

func _fury() -> void:
	var made := func(order: String, pick: Array, to := 7) -> Dictionary:
		var c: Dictionary = Maker.make({"year": "2024", "class": "Druid", "picks": {"order": [order]}})
		for i in to - 1:
			Maker.level(c, {"class": "Druid", "picks": {"blessed": pick} if i == 5 and pick.size() else {}})
		return c
	var six: Dictionary = made.call("Warden", [], 6)
	ok("asked at level 7, not at 6", Maker.asks(six, 0, 7).any(func(a): return a.key == "blessed" and a.from.size() == 2 and a.from[0].name == "Primal Strike") and not Maker.asks(six, 0, 6).any(func(a): return a.key == "blessed"))
	var w: Dictionary = made.call("Warden", [])
	var m: Dictionary = made.call("Magician", [])
	var q: Dictionary = made.call("Warden", ["Potent Spellcasting"])
	ok("the app's: by the Primal Order", ClassPlay.fury(w) == "strike" and ClassPlay.fury(m) == "potent" and ClassPlay.fury(six) == "", [ClassPlay.fury(w), ClassPlay.fury(m)])
	ok("or the player's", ClassPlay.fury(q) == "potent", q.features.map(func(f): return f.name))
	ok("a druid's isn't a cleric's", ClassPlay.blessed(q) == "" and ClassPlay.blessed(w) == "" and not q.features.any(func(f): return str(f.name).begins_with("Blessed Strikes")))
	ok("a build's own words find it", BuildPlan._pick("2024", "Druid", "blessed", "primal strike") == "Primal Strike" and BuildPlan._pick("2024", "Cleric", "blessed", "divine strike") == "Divine Strike")
	var wis := int(Rules.compute(q).abilities.wis.mod)
	var flame := {"name": "Produce Flame", "level": 0, "source": "Druid", "ability": "wis", "damage": {"dice": "2d8", "type": "fire"}, "range": {"origin": "Ranged", "feet": 60}}
	var get := func(c: Dictionary) -> Dictionary:
		c["spells"] = [flame.duplicate(true)]
		return Rules.compute(c).spells[0].computed
	ok("Potent Spellcasting: WIS on Produce Flame, not with Primal Strike", wis > 0 and int(get.call(q).damage.bonus) == wis and int(get.call(w).damage.bonus) == 0, [wis, get.call(q).damage, get.call(w).damage])
	var sword := {"name": "Scimitar", "kind": "weapon"}
	ok("Primal Strike: 1d8 thunder on a weapon's hit, not a spell's or a fist's", ClassPlay.primal_strike(w, sword) == {"dice": "1d8", "type": "thunder", "picks": ["thunder", "cold", "fire", "lightning"]} and ClassPlay.primal_strike(w, {"kind": "spell"}) == {} and ClassPlay.primal_strike(w, {"kind": "unarmed"}) == {})
	ok("…not with Potent Spellcasting", ClassPlay.primal_strike(q, sword) == {})
	var w15 := hero("Druid", 15, [], "2024", {"features": feats(["Elemental Fury", "Primal Order: Warden"])})
	var m15 := hero("Druid", 15, [], "2024", {"features": feats(["Elemental Fury", "Primal Order: Magician"])})
	ok("at 15: 2d8", ClassPlay.primal_strike(w15, sword).dice == "2d8")
	ok("…or a cantrip 300 ft farther", int(get.call(m15).range.feet) == 360 and int(get.call(w15).range.feet) == 60 and int(get.call(q).range.feet) == 60, [get.call(m15).range, get.call(w15).range])
	flame.range.feet = 5
	ok("…not one of under 10 ft", int(get.call(m15).range.feet) == 5, get.call(m15).range)
	# A beast's bite is one: "a Beast form's attack in Wild Shape".
	var wolf := hero("Druid", 8, [], "2024", {"features": feats(["Elemental Fury: Primal Strike"]), "resources": [{"name": "Wild Shape", "max": 3, "used": 0, "reset": "long"}]})
	Play.take_shape(wolf, "wolf", "Wolf", 11)
	var bite: Dictionary = atk(wolf, "Bite")
	ok("a wolf's Bite gets Primal Strike", not bite.is_empty() and ClassPlay.primal_strike(wolf, bite).get("dice", "") == "1d8", Rules.compute(wolf).attacks)

func _counters() -> void:
	var made := func(y: String, cn: String, sub: String, to: int) -> Dictionary:
		var c: Dictionary = Maker.make({"year": y, "class": cn})
		for i in to - 1:
			Maker.level(c, {"class": cn, "sub": sub})
		return c
	var res := func(c: Dictionary, n: String) -> Dictionary:
		for r in c.resources:
			if r.name == n:
				return r
		return {}
	ok("a made Land druid's Natural Recovery: 2014 from 2, 2024 from 6", not res.call(made.call("2014", "Druid", "Land", 2), "Natural Recovery").is_empty()
		and res.call(made.call("2024", "Druid", "Circle of the Land", 5), "Natural Recovery").is_empty() and not res.call(made.call("2024", "Druid", "Circle of the Land", 6), "Natural Recovery").is_empty())
	for y in ["2014", "2024"]:
		var c: Dictionary = made.call(y, "Monk", "Open Hand" if y == "2014" else "Warrior of the Open Hand", 6)
		var e := {}
		for x in Bonus.options(c, Rules.compute(c)):
			if x.name == "Wholeness of Body":
				e = x
		var wis := int(Rules.compute(c).abilities.wis.mod)
		ok(y + " Wholeness of Body: " + ("18, the Action, once" if y == "2014" else "the die + WIS, a bonus action, WIS times"),
			str(e.get("roll", "")) == ("18" if y == "2014" else "1d8+%d" % wis) and str(e.get("turn", "")) == ("action" if y == "2014" else "bonus") and int(U.dg(e, "uses").get("max", 0)) == (1 if y == "2014" else maxi(1, wis)), e)

# 2014: in a beast's shape the hit points are the beast's (Preserve Life heals to half of those).
func _beast() -> void:
	var d := hero("Druid", 8, [], "2014", {"features": feats(["Wild Shape"]), "resources": [{"name": "Wild Shape", "max": 2, "used": 0, "reset": "short"}]})
	d.state["damage"] = int(Rules.compute(d).hitPoints.max) - 5  # badly hurt before the shape
	var own: Array = Channel.hurt_of(d)
	Play.take_shape(d, "brown-bear", "Brown Bear", 34)
	ok("a hurt druid, a fresh bear: not hurt", own[0] > 0 and Channel.hurt_of(d) == [0, 0], [own, Channel.hurt_of(d)])
	d.state["tempHp"] = 10
	ok("the bear at 10 of 34: 7 more to its half", Channel.hurt_of(d) == [7, 1], Channel.hurt_of(d))

# "Choose when you hit": the type is asked, the last pick lit; closed, the strike waits for a later hit. At a table,
# aimed at someone, once the DM's device says it hit: the swing itself never waits.
func _strike_asks() -> void:
	var net = load("res://core/table_net.gd").get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	var c := hero("Druid", 8, [], "2024", {"features": feats(["Elemental Fury: Primal Strike"])})
	table_of(net, c)
	net.lock_off = true
	var sh = load("res://ui/sheet.gd").new().setup(c)
	var now := [sh]  # the sheet on screen (a lambda keeps the first one's)
	root.add_child(sh)
	await _frames()
	var staff := {"name": "Quarterstaff", "kind": "weapon", "toHit": 5, "damage": "1d8+3 Bludgeoning"}
	const ASKS := "Primal Strike · which type?"
	var got := []
	var hit := func(crit := false):
		got.clear()
		got.append(await now[0]._rider_roll(staff, crit, ""))
	var says := func(id: String, more := {}):
		net._log_merge({"id": id, "k": "hit", "from": "Quarterstaff (Eri)", "to": "Goblin", "to_id": "g1", "by_dev": net.device_id(), "miss": false, "down": false, "undone": false, "taken": 6, "dmg": 6}.merged(more, true))
		await _frames(8)
	var chips := func() -> Array: return ["Thunder", "Cold", "Fire", "Lightning"].filter(func(n): return _label(n) != null)
	var close := func():
		var asked := _label(ASKS)
		while asked.get_parent() != null and not asked.is_in_group("cc_popup"):
			asked = asked.get_parent()
		asked.queue_free()
	sent(net)
	hit.call()
	await _frames()
	ok("Primal Strike at a table: the swing goes at once, nothing asked before the DM's word", got.size() == 1 and int(got[0].add) == 0 and _label(ASKS) == null and sh._strike_wait.size() == 1, got)
	await says.call("ps0", {"miss": true})
	ok("…a miss: nothing asked", _label(ASKS) == null and sh._strike_wait.is_empty())
	hit.call()
	hit.call()
	await _frames()
	await says.call("ps1")
	ok("…a hit: which type, for the first of two swings", _label(ASKS) != null and chips.call().size() == 4 and sh._strike_wait.size() == 1, [chips.call(), sh._strike_wait])
	# A redraw of the sheet (a hit or a heal from the table) brings it back.
	sh.outside_hit(0)
	await _frames(6)
	ok("…a redraw doesn't take it away", _label(ASKS) != null and chips.call().size() == 4, chips.call())
	# So does a new sheet (the phone turned: main.gd _swap).
	var turned = load("res://ui/sheet.gd").new().setup(c)
	sh.queue_free()
	root.add_child(turned)
	sh = turned
	now[0] = turned
	await _frames(10)
	ok("…nor a turned phone's new sheet, the second swing still waiting too", _label(ASKS) != null and chips.call().size() == 4 and sh._strike_wait.size() == 1, [chips.call(), sh._strike_wait])
	tap(_up(_label("Fire")))
	await _frames(12)
	var gone := attacks_in(sent(net))
	ok("…Fire: the DM gets it as fire, for the one that was hit", gone.size() == 1 and str(gone[0].attack) == "Primal Strike" and str(gone[0].type) == "fire" and int(gone[0].dmg) in range(1, 9) and str(gone[0].to_id) == "g1" and _label(ASKS) == null, gone)
	await says.call("ps2")
	ok("…the second swing hit too: once a turn, not asked", _label(ASKS) == null and sh._strike_wait.is_empty(), sh._strike_wait)
	hit.call()
	await _frames()
	ok("…nor a third", sh._strike_wait.is_empty() and not str(got[0].lines).contains("Primal Strike"), got)
	net.fight.round = 7
	hit.call(true)
	await _frames()
	await says.call("ps3")
	var lit = _up(_label("Fire"))
	ok("the next turn: the last pick first, its dice doubled on a critical hit", lit != null and lit.get_index() == 0 and _label_with("2d8 more") != null, lit)
	close.call()
	await _frames(12)
	ok("…closed: kept for a later hit, nothing sent", _label(ASKS) == null and attacks_in(sent(net)).is_empty() and sh._asks.is_empty())
	hit.call()
	await _frames()
	await says.call("ps4")
	ok("…and that one asks", _label(ASKS) != null)
	tap(_up(_label("Cold")))
	await _frames(12)
	gone = attacks_in(sent(net))
	ok("…Cold this time", gone.size() == 1 and str(gone[0].type) == "cold" and str(c.state.strikeLast["Primal Strike"]) == "cold", gone)
	# Aimed at nobody, or no table: asked at once, its dice beside the attack's.
	net.fight.round = 8
	c.maps[0].tokens[0].erase("target")
	hit.call()
	await _frames()
	ok("aimed at nobody: asked at once, before anything is rolled", _label(ASKS) != null and got.is_empty())
	tap(_up(_label("Thunder")))
	await _frames(12)
	ok("…Thunder, with the attack's own dice", got.size() == 1 and str(got[0].lines).contains("Primal Strike: 1d8") and got[0].parts.size() == 1 and got[0].parts[0].type == "thunder", got)
	net.fight.round = 9
	hit.call()
	await _frames()
	close.call()
	await _frames(12)
	ok("…closed there: kept for a later hit", got.size() == 1 and int(got[0].add) == 0 and str(got[0].lines).contains("Primal Strike: kept for a later hit"), got)
	# A cleric's Divine Strike: 2024 radiant or necrotic; 2014 only when the domain offers a choice.
	var ds := func(y: String, words: String) -> Dictionary:
		var f: Array = [{"name": "Divine Strike", "kind": "class", "description": words}] if y == "2014" else feats(["Blessed Strikes: Divine Strike"])
		return ClassPlay.divine_strike(hero("Cleric", 8, [], y, {"features": f}), staff)
	ok("2024 Divine Strike: radiant or necrotic", ds.call("2024", "").get("picks") == ["radiant", "necrotic"])
	ok("2014: Life's radiant isn't a choice; a domain with three types is", not ds.call("2014", "an extra 1d8 radiant damage to the target.").has("picks") \
		and ds.call("2014", "an extra 1d8 cold, fire, or lightning damage (your choice) to the target. At 14th, 2d8 radiant.").get("picks") == ["cold", "fire", "lightning"], ds.call("2014", "an extra 1d8 cold, fire, or lightning damage (your choice) to the target."))
	net.lock_off = false
	net.fight = {}
	net.role = ""
	net.combat_log = []
	sh.queue_free()
	await _frames()

# Which creature a strike is for, a miss the DM calls a hit after all, a swing with no damage, and two questions on
# one hit with the phone turned between them (the review, 2026-12-24).
func _strike_word() -> void:
	var net = load("res://core/table_net.gd").get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	var c := hero("Druid", 8, [], "2024", {"features": feats(["Elemental Fury: Primal Strike", "Fire's Burn"]), "resources": [{"name": "Fire's Burn", "max": 3, "used": 0, "reset": "long"}]})
	table_of(net, c)
	net.lock_off = true
	var sh = load("res://ui/sheet.gd").new().setup(c)
	root.add_child(sh)
	await _frames()
	var staff := {"name": "Quarterstaff", "kind": "weapon", "toHit": 5, "damage": "1d8+3 Bludgeoning"}
	const ASKS := "Primal Strike · which type?"
	const BURN := "Fire's Burn · on this hit?"
	var says := func(id: String, to: String, more := {}):
		net._log_merge({"id": id, "k": "hit", "from": "Quarterstaff (Eri)", "to": to, "to_id": to, "by_dev": net.device_id(), "miss": false, "down": false, "undone": false, "taken": 6}.merged(more, true))
		await _frames(8)
	var close := func(text: String):
		var asked := _label(text)
		while asked.get_parent() != null and not asked.is_in_group("cc_popup"):
			asked = asked.get_parent()
		asked.queue_free()
		await _frames(8)
	var aim := func(id: String): c.maps[0].tokens[0].target = id
	# A swing that did no damage is still sent, since a strike waits for its word.
	sent(net)
	await sh._rider_roll(staff, false, "")
	sh._send_attack("Quarterstaff", 15, false, 0, "bludgeoning", false)
	await _frames()
	var out0 := attacks_in(sent(net))
	ok("a swing with no damage goes to the DM too when a strike waits on it", out0.size() == 1 and int(out0[0].dmg) == 0 and int(out0[0].roll) == 15, out0)
	sh._send_attack("Dagger", 15, false, 0, "piercing", false)
	await _frames()
	ok("…one nothing waits on doesn't", attacks_in(sent(net)).is_empty())
	# The next swing, at another creature, hits first: the strike is for that one.
	aim.call("g2")
	await sh._rider_roll(staff, false, "")
	await says.call("w1", "g2")
	ok("the hit on Grik asks about Grik, not the goblin swung at before", _label(ASKS) != null and _label_with("on Grik") != null and sh._strike_wait.size() == 1 and str(sh._strike_wait[0].tg.id) == "g1", sh._strike_wait)
	tap(_up(_label("Cold")))
	await _frames(12)
	var gone := attacks_in(sent(net))
	ok("…and goes to Grik", gone.size() == 1 and str(gone[0].to_id) == "g2", gone)
	# A miss, then the DM's tap on "It hits".
	aim.call("g1")
	net.fight.round = 7
	sh._strike_wait.clear()
	await sh._rider_roll(staff, false, "")
	await says.call("w2", "g1", {"miss": true, "taken": 0})
	ok("a miss: nothing asked, but it's kept", _label(ASKS) == null and sh._strike_wait.is_empty() and sh._missed.size() == 1, sh._missed)
	await says.call("w2", "g1")
	ok("…the DM calls it a hit after all: asked now", _label(ASKS) != null and sh._missed.is_empty())
	tap(_up(_label("Cold")))
	await _frames(12)
	gone = attacks_in(sent(net))
	ok("…once", gone.size() == 1 and str(gone[0].to_id) == "g1" and _label(ASKS) == null, gone)
	await sh._rider_roll(staff, false, "")
	ok("…and that was this turn's", sh._strike_wait.is_empty())
	await says.call("w2", "g1", {"miss": true, "taken": 0})
	await sh._rider_roll(staff, false, "")
	ok("…until the DM says it missed after all", sh._strike_wait.size() == 1)
	# One hit, two questions; the phone turned while the first is up.
	net.fight.round = 8
	sh._strike_wait.clear()
	var rr: Dictionary = await sh._rider_roll(staff, false, "")
	await sh._gift(staff, false, true, rr)
	await says.call("w3", "g1")
	ok("a hit with two questions: one at a time", int(_label(ASKS) != null) + int(_label(BURN) != null) == 1 and sh._asks.size() == 2, sh._asks)
	var turned = load("res://ui/sheet.gd").new().setup(c)
	sh.queue_free()
	root.add_child(turned)
	sh = turned
	await _frames(12)
	var one := ASKS if _label(ASKS) != null else BURN
	ok("…the phone turned: both still there", int(_label(ASKS) != null) + int(_label(BURN) != null) == 1 and sh._asks.size() == 2, sh._asks)
	await close.call(one)
	ok("…the second after the first", _label(one) == null and _label(BURN if one == ASKS else ASKS) != null and sh._asks.size() == 1, sh._asks)
	await close.call(BURN if one == ASKS else ASKS)
	ok("…and then none", sh._asks.is_empty() and _label(ASKS) == null and _label(BURN) == null)
	net.lock_off = false
	net.fight = {}
	net.role = ""
	net.combat_log = []
	sh.queue_free()
	await _frames()

func _at_the_table() -> void:
	var net: Node = load("res://core/table_net.gd").new()
	root.add_child(net)
	await _frames()
	var c := hero("Fighter", 18, [], "2024", {"features": feats(["Survivor", "Heroic Warrior", "Action Surge"])})
	c.state["damage"] = int(Rules.compute(c).hitPoints.max) - 3
	table_of(net, c)
	net.fight["on"] = true
	net.fight["round"] = 2
	net.fight["cur"] = "g1"
	net._buzz_turn()
	ok("on another's turn nothing comes", int(Rules.compute(c).hitPoints.current) == 3 and not Play.inspiration(c))
	net.fight["cur"] = net.my_entry().id
	net._buzz_turn()
	ok("your turn: Survivor and Heroic Warrior", int(Rules.compute(c).hitPoints.current) == 3 + 5 + int(Rules.compute(c).abilities.con.mod) and Play.inspiration(c), [Rules.compute(c).hitPoints, net.my_entry(), net.is_my_turn()])
	# 2024's Action Surge: not for a second Magic action. 2014's may be.
	var ray := {"name": "Fire Bolt", "kind": "spell", "toHit": 5, "damage": "1d10 fire"}
	var sword := {"name": "Longsword", "kind": "weapon", "toHit": 7, "damage": "1d8+4 slashing"}
	var rnd := 10
	for y in ["2024", "2014"]:
		c.meta.rules = y
		rnd += 1
		net.fight["round"] = rnd
		net.turn = {}
		net.my_turn()["surge"] = true
		ok(y + ", surging: the first cantrip is fine", net.act_block("attack", 0, ray) == "", net.act_block("attack", 0, ray))
		net.cantrip_used(ray, 1)
		ok(y + ": a second one " + ("isn't" if y == "2024" else "is"), (net.act_block("attack", 0, ray) == net.SURGE_MAGIC) == (y == "2024") and (net.act_block("attack", 0, ray) == "") == (y == "2014"), net.act_block("attack", 0, ray))
		ok(y + ": the sword is", net.act_block("attack", 0, sword) == "", net.act_block("attack", 0, sword))
	c.meta.rules = "2024"
	net.fight["round"] = 20
	net.turn = {}
	net.my_turn()["surge"] = true
	net.turn_use("action", "Hold Person")
	net.spell_cast({"lv": 2, "slot": true, "ct": "action"})
	ok("2024, a spell cast: no cantrip with the surge, by either button", net.act_block("cast", 0, {"spell": {"name": "Light", "level": 0, "castingTime": "1 action"}}) == net.SURGE_MAGIC and net.act_block("attack", 0, ray) == net.SURGE_MAGIC, net.act_block("cast", 0, {"spell": {"name": "Light", "level": 0, "castingTime": "1 action"}}))
	net.queue_free()
