# What species' traits and feats do in play (core/gifts.gd; SRD section 2, docs/srd/02-species-backgrounds-feats.md):
# Grappler, Fast Wrestler, Savage Attacker, a goliath's gifts, Large Form and Draconic Flight, on the
# player's sheet and on the DM's device. Adrenaline Rush's row is in tests/bonus_ui_check.gd.
# With tests/mastery_check.gd's table and helpers. Through tests/all.sh (gifts): it needs its own settings. -- OUT_DIR
extends "res://tests/mastery_check.gd"

const Gifts := preload("res://core/gifts.gd")
const Effects := preload("res://core/effects.gd")
const Play := preload("res://core/play.gd")
const Reactions := preload("res://core/reactions.gd")
const Reminders := preload("res://core/reminders.gd")
const Grapple := preload("res://core/grapple.gd")
const Bonus := preload("res://core/bonus.gd")
const ALL_OF_THEM := 53

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	out = args[0] if args.size() else "/tmp"
	_sheet()
	await _dm_side()
	await _player_side()
	if ran != ALL_OF_THEM:
		print("FAIL %d checks ran, not %d: one crashed on the way (or ALL_OF_THEM is old)" % [ran, ALL_OF_THEM])
		failed += 1
	print("gifts: %d failed" % failed)
	quit(1 if failed else 0)

func _made(sp: String, more := {}) -> Dictionary:
	return JSON.parse_string(JSON.stringify(Maker.make({"year": "2024", "class": "Fighter", "species": sp, "level": 5, "id": "eri"}.merged(more, true))))

func _speed(ch: Dictionary, kind: String) -> int:
	for s in Rules.compute(ch).speeds:
		if str(s.type) == kind:
			return int(s.value)
	return 0

func _left(ch: Dictionary, name: String) -> int:
	for r in ch.resources:
		if str(r.name) == name:
			return int(r.max) - int(r.get("used", 0))
	return -1

# ---------- the sheet alone ----------

func _sheet() -> void:
	var feat := {"features": [{"name": "Grappler", "kind": "feat"}]}
	ok("Grappler counts, both years", Gifts.grappler(hero("Fighter", 5, [], "2024", feat)) and Gifts.grappler(hero("Fighter", 5, [], "2014", feat)))
	var weak := feat.merged({"abilities": {"str": {"base": 12}, "dex": {"base": 14}, "con": {"base": 12}}})
	ok("2014: not while Strength is under 13; 2024 has no such words", not Gifts.grappler(hero("Fighter", 5, [], "2014", weak)) and Gifts.grappler(hero("Fighter", 5, [], "2024", weak)))
	ok("no feat, no Grappler", not Gifts.grappler(hero()) and not Gifts.grappler({}))
	# Large Form.
	var g := _made("Goliath", {"lineage": "Hill's Tumble"})
	var was := _speed(g, "walk")
	var cap: float = Rules.compute(g).weight.capacity
	ok("a goliath at 5: Large Form is a switch, off", "Large Form" in Effects.toggles(g) and not Effects.is_on(g, "Large Form"))
	ok("…too big to hold a Huge one", Grapple.size_ok(g, {"size": "Huge"}) == 0)
	Effects.set_on(g, "Large Form", true, "f1", 2)
	ok("Large Form: 10 ft more speed", was == 35 and _speed(g, "walk") == 45, [was, _speed(g, "walk")])
	ok("…advantage on Strength checks, not saves or attacks", Play.d20_effects(g, "check", "str").adv == ["Large Form"] and Play.d20_effects(g, "save", "str").adv.is_empty() and Play.d20_effects(g, "attack", "str").adv.is_empty())
	ok("…Large: it can hold a Huge one, and carries twice as much", Grapple.size_ok(g, {"size": "Huge"}) == 1 and Rules.compute(g).weight.capacity == cap * 2, [cap, Rules.compute(g).weight.capacity])
	ok("…once a long rest", _left(g, "Large Form") == 0 and Effects.set_on(g.merged({"state": {}}), "Large Form", true).begins_with("No "))
	ok("…not over after a minute, nor with the fight", Effects.prune(g, "f1", 13).is_empty() and Effects.prune(g, "f2", 1).is_empty() and Effects.is_on(g, "Large Form"))
	ok("…over after 100 rounds", Effects.prune(g, "f2", 101, true) == ["Large Form"])
	Effects.set_on(g, "Innate Sorcery", true, "f1", 2)
	ok("(a minute's one still ends with its fight)", Effects.prune(g, "f2", 1) == ["Innate Sorcery"])
	# Draconic Flight.
	var d := _made("Dragonborn")
	ok("a dragonborn at 5 has no fly speed", _speed(d, "fly") == 0 and "Draconic Flight" in Effects.toggles(d))
	Effects.set_on(d, "Draconic Flight", true)
	ok("Draconic Flight: a fly speed equal to their speed", _speed(d, "fly") == _speed(d, "walk") and _speed(d, "fly") == 30, Rules.compute(d).speeds)
	Play.set_condition(d, "Prone", true)
	ok("…Prone doesn't end it", Effects.is_on(d, "Draconic Flight"))
	Play.set_condition(d, "Stunned", true)
	ok("…Stunned (Incapacitated) does", not Effects.is_on(d, "Draconic Flight") and _speed(d, "fly") == 0)
	ok("both have their row in the bonus actions", Bonus.options(d, Rules.compute(d)).any(func(e): return e.name == "Draconic Flight" and e.kind == "form" and not e.ok) \
		and Bonus.options(g, Rules.compute(g)).any(func(e): return e.name == "Large Form" and e.kind == "form"))
	# The gifts, by their own counter or D&D Beyond's names.
	var f := _made("Goliath", {"lineage": "Fire's Burn"})
	ok("Fire's Burn: as often as the proficiency bonus", Gifts.on_hit(f).get("name") == "Fire's Burn" and int(Gifts.on_hit(f).left) == 3, Gifts.on_hit(f))
	ok("Stone's Endurance and Storm's Thunder aren't for a hit", Gifts.on_hit(_made("Goliath", {"lineage": "Stone's Endurance"})).is_empty() and Gifts.on_hit(_made("Goliath", {"lineage": "Storm's Thunder"})).is_empty())
	var ddb := hero("Fighter", 5, [], "2024", {"features": [{"name": "Giant Ancestry"}, {"name": "Frost’s Chill (Frost Giant)"}], "resources": [{"name": "Giant Ancestry", "max": 3, "used": 1, "reset": "long"}]})
	ok("under D&D Beyond's names too", Gifts.on_hit(ddb).get("name") == "Frost's Chill" and int(Gifts.on_hit(ddb).left) == 2, Gifts.on_hit(ddb))
	# Storm's Thunder.
	var s := _made("Goliath", {"lineage": "Storm's Thunder"})
	var h := {"from": "Goblin", "from_id": "g1", "attack": "Scimitar", "roll": 18, "ac": 16, "dmg": 5, "type": "slashing", "hp_was": 30, "hp": 25, "from_card": true}
	var rs := Reactions.for_hit(s, "slashing", h).filter(func(x): return x.name == "Storm's Thunder")
	ok("Storm's Thunder answers a hit", rs.size() == 1 and str(rs[0].cost).contains("3 left"), rs)
	var u: Dictionary = Reactions.use(s, rs[0], h) if rs.size() else {}
	ok("…1d8 thunder, no save, one use", int(u.get("dmg", 0)) in range(1, 9) and int(u.get("dc", -1)) == 0 and str(u.type) == "thunder" and str(u.lines).contains("no save") and not str(u.lines).contains("half") and _left(s, "Storm's Thunder") == 2, u)
	for own in [{"name": "Giant Ancestry", "max": 3, "used": 2, "reset": "long"}, {"name": "Storm’s Thunder (Storm Giant)", "max": 3, "used": 2, "reset": "long"}]:
		var imp := hero("Fighter", 5, [], "2024", {"features": [{"name": "Giant Ancestry", "description": "When you are hit you can use your reaction."}, {"name": "Storm’s Thunder (Storm Giant)"}], "resources": [own]})
		var got := Reactions.for_hit(imp, "slashing", h)
		ok("Storm's Thunder by D&D Beyond's names, %s's counter" % str(own.name), got.size() == 1 and got[0].name == "Storm's Thunder" and got[0].effect == "rebuke" and str(got[0].cost).contains("1 left"), got)
		var iu: Dictionary = Reactions.use(imp, got[0], h) if got.size() else {}
		ok("…1d8, its use spent, then not offered", int(iu.get("dmg", 0)) in range(1, 9) and int(imp.resources[0].used) == 3 and Reactions.for_hit(imp, "slashing", h).is_empty(), [iu, imp.resources])
	var stone := hero("Fighter", 5, [], "2024", {"features": [{"name": "Stone’s Endurance (Stone Giant)"}], "resources": [{"name": "Giant Ancestry", "max": 3, "used": 0, "reset": "long"}]})
	ok("Stone's Endurance too", Reactions.for_hit(stone, "slashing", h).map(func(x): return [x.name, x.effect]) == [["Stone's Endurance", "reduce"]], Reactions.for_hit(stone, "slashing", h))
	ok("…a fall has nobody to answer", Reactions.for_hit(s, "bludgeoning", {"attack": "", "roll": 0, "ask": true, "hp_was": 30, "hp": 25}).filter(func(x): return x.name == "Storm's Thunder").is_empty())

# ---------- the DM's device ----------

func _dm_side() -> void:
	var net = Net.get_net(self)
	var th: Dictionary = Themes.get_theme("obsidian")
	Image.create(400, 400, false, Image.FORMAT_RGB8).save_png(out.path_join("m.png"))
	var gob := {"id": "g1", "name": "Goblin", "art": "goblin", "ed": "2024", "hp": 30, "hp_max": 30, "ac": 15, "target": "eri", "c": 11, "r": 10}
	var eri := {"id": "eri", "name": "Eri", "owner": "dev1", "target": "g1", "c": 10, "r": 10}
	var rec := {"map": out.path_join("m.png"), "table": true, "grid": {"across": 40, "down": 40}, "tokens": [gob, eri]}
	net.ch = {"id": "dm", "identity": {"name": "DM"}, "maps": [rec]}
	net.shared_file = "m.png"
	net.role = "host"
	net.fight = fight3()
	net.sheets["dev1"] = hero()
	var mv = load("res://ui/map_view.gd").new().setup(net.ch, th)
	root.add_child(mv)
	await _frames()
	var e := func() -> Dictionary: return Fight.entry(net.fight, "g1")
	var prone := func() -> bool: return e.call().conds.any(func(c): return str(c.n) == "Prone")
	var hit := func(r: Dictionary) -> Dictionary:
		HitCard.player_attack(self, th, {"who": "Eri", "dev": "dev1", "to_id": "g1", "nofx": true}.merged(r, true), net)
		return root.get_node("HitCards/Box").get_child(-1).get_meta("s")
	var tumble := {"attack": "Hill's Tumble", "dmg": 0, "type": "", "mastery": {"p": "Tumble"}}
	var s: Dictionary = hit.call(tumble)
	ok("Hill's Tumble: the goblin is Prone, no save", prone.call() and str(s.mast_line) == "It falls prone" and int(gob.hp) == 30, [e.call(), s.get("mast_line")])
	var words := str(CombatLog.words(net.log_entry(str(s.log_id)), th))
	ok("…History says so, with no damage", words.contains("falls prone") and not words.contains("0 damage") and not words.contains(" for 0"), words)
	HitCard._dm_apply(self, th, net, s, root.get_node("HitCards/Box").get_child(-1), 1)
	ok("…the DM's Undo stands it up", not prone.call(), e.call())
	gob["size"] = "Huge"
	s = hit.call(tumble)
	ok("…not a Huge one", not prone.call() and str(s.mast_line).contains("too big"), s.get("mast_line"))
	gob.erase("size")
	s = hit.call({"attack": "Frost's Chill", "dmg": 4, "type": "cold", "mastery": {"p": "Slow"}})
	ok("Frost's Chill: its cold damage, and 10 ft slower", int(gob.hp) == 26 and Fight.mast_by(e.call(), "Slow") == ["Eri"], [gob.hp, e.call()])
	# 2014's mimic.
	var DmCard = load("res://ui/dm_card.gd")
	var stat: Dictionary = Monsters.of(gob).duplicate(true)
	var scim: Dictionary = stat.actions.filter(func(x): return x.has("hit"))[0]
	# (Eri's device isn't connected here, so the table took them out of the order: back in.)
	net.fight.list = net.fight.list.filter(func(x): return x.id != "eri") + [{"id": "eri", "name": "Eri", "dev": "dev1", "init": 9, "d": 5, "tie": 10, "conds": [{"n": "Grappled"}]}]
	var ent: Dictionary = Fight.entry(net.fight, "eri")
	ent["src"] = {"Grappled": {"id": "g1", "gap": 1}}
	net.sheets["dev1"].state["conditions"] = [{"name": "Grappled", "level": null}]
	ok("a creature without the trait: nothing for holding", not str(DmCard.adv_rules(mv, gob, stat, scim).adv).contains("Grappler"))
	stat["traits"] = [{"name": "Grappler", "desc": "x"}]
	ok("a mimic holding its target attacks with advantage", "Grappler: it's holding Eri" in DmCard.adv_rules(mv, gob, stat, scim).adv, DmCard.adv_rules(mv, gob, stat, scim))
	ent.src.Grappled.id = "g2"
	ok("…not when another one holds it", not str(DmCard.adv_rules(mv, gob, stat, scim).adv).contains("Grappler"))
	mv.queue_free()
	root.get_node("HitCards").queue_free()
	await _frames()

# ---------- the player's sheet ----------

func _player_side() -> void:
	var net = Net.get_net(self)
	var gs := weapon("Greatsword", "2d6", "Slashing", ["Heavy", "Two-Handed"])
	var me := hero("Fighter", 5, [gs], "2024", {"features": [{"name": "Grappler", "kind": "feat"}, {"name": "Savage Attacker", "kind": "feat"}, {"name": "Fire's Burn", "kind": "species"}],
		"resources": [{"name": "Fire's Burn", "max": 3, "used": 0, "reset": "long"}], "identity": {"name": "Eri", "size": "Medium"}})
	table_of(net, me)
	net.lock_off = true
	var sh = load("res://ui/sheet.gd").new().setup(me)
	root.add_child(sh)
	await _frames()
	var g1: Dictionary = Fight.entry(net.fight, "g1")
	# Grappler and Fast Wrestler.
	ok("holding nobody: no advantage", not str(sh._target_fx(atk(me, "Greatsword"))).contains("Grappler"))
	g1.conds = [{"n": "Grappled"}]
	g1["src"] = {"Grappled": {"id": "eri", "gap": 1}}
	ok("holding the one aimed at: advantage", "Grappler: you're holding Goblin" in sh._target_fx(atk(me, "Greatsword")).get("adv", []), sh._target_fx(atk(me, "Greatsword")))
	net.table_token("g1")["size"] = "Medium"
	var mine: Dictionary = net.my_entry()
	ok("Fast Wrestler: one your size costs no extra feet", Reminders.step_cost(net, mine, false) == 1, Reminders.holds(net, mine))
	net.table_token("g1")["size"] = "Large"
	ok("…a bigger one does", Reminders.step_cost(net, mine, false) == 2, Reminders.holds(net, mine))
	net.table_token("g1").erase("size")
	g1.src.Grappled.id = "holt"
	ok("someone else holds it: no advantage", not str(sh._target_fx(atk(me, "Greatsword"))).contains("Grappler"))
	g1.conds = []
	g1.erase("src")
	# Savage Attacker.
	var said := func(n: String, id: String, more := {}):
		net._log_merge({"id": id, "k": "hit", "from": "%s (Eri)" % n, "to": "Goblin", "by_dev": net.device_id(), "miss": false, "down": false, "undone": false, "taken": 6, "dmg": 6}.merged(more, true))
		net.combat_changed.emit()
	var worst := 99
	var low := 0
	for i in 60:
		seed(i)
		sh._savage = {}
		var r: Array = await sh._damage_roll(atk(me, "Greatsword"), false)
		var m := RegEx.create_from_string("2d6 \\((\\d), (\\d)\\) \\+ 3 = (\\d+) .*kept over (\\d), (\\d)").search(str(r[0]))
		if m == null or int(m.get_string(3)) != int(r[1]) or int(r[1]) != int(m.get_string(1)) + int(m.get_string(2)) + 3:
			low = -99
		else:
			worst = mini(worst, int(r[1]) - 3 - int(m.get_string(4)) - int(m.get_string(5)))
			low += 1
	ok("Savage Attacker: the dice twice, the better kept, and said", low == 60 and worst >= 0, [low, worst])
	ok("…once a turn", not str((await sh._damage_roll(atk(me, "Greatsword"), false))[0]).contains("Savage"))
	said.call("Greatsword", "s1", {"miss": true})
	ok("…a miss doesn't use it", str((await sh._damage_roll(atk(me, "Greatsword"), false))[0]).contains("Savage"))
	said.call("Greatsword", "s2")
	ok("…a hit does", not str((await sh._damage_roll(atk(me, "Greatsword"), false))[0]).contains("Savage"))
	net.fight.round = 3
	ok("…back on the next turn", str((await sh._damage_roll(atk(me, "Greatsword"), false))[0]).contains("Savage"))
	net.fight.round = 4
	ok("…not with an unarmed strike, nor by the 2014 rules", not Gifts.savage(me, {"kind": "unarmed"}) and not Gifts.savage(hero("Fighter", 5, [], "2014", {"features": me.features}), {"kind": "weapon"}))
	# Fire's Burn, after the DM's device says it hit.
	var swing := func():
		for i in 40:
			seed(1000 + i)
			await sh.rail_attack(atk(me, "Greatsword"))
			if attacks_in(sent(net)).size():
				return
	await swing.call()
	ok("Fire's Burn waits for the DM's word", not sh._gift_wait.is_empty() and _label("Fire's Burn · on this hit?") == null)
	said.call("Greatsword", "f1", {"miss": true})
	await _frames(8)
	ok("a miss: nothing asked, nothing spent", _label("Fire's Burn · on this hit?") == null and _left(me, "Fire's Burn") == 3)
	await swing.call()
	said.call("Greatsword", "f2")
	await _frames(8)
	sent(net)
	ok("a hit: asked", _label("Fire's Burn · on this hit?") != null)
	tap(_up(_label("Not now")))
	await _frames(8)
	ok("Not now: nothing sent, nothing spent", attacks_in(sent(net)).is_empty() and _left(me, "Fire's Burn") == 3)
	await swing.call()
	said.call("Greatsword", "f3")
	await _frames(8)
	sent(net)
	tap(_up(_label("Use it · 1d10")))
	await _frames(12)
	var a := attacks_in(sent(net))
	ok("Use it: 1d10 fire to the DM, one use", a.size() == 1 and str(a[0].attack) == "Fire's Burn" and str(a[0].type) == "fire" and int(a[0].dmg) in range(1, 11) and str(a[0].to_id) == "g1" and _left(me, "Fire's Burn") == 2, [a, _left(me, "Fire's Burn")])
	# Hill's Tumble sends no damage, and still goes.
	me.features[2].name = "Hill's Tumble"
	me.resources[0].name = "Hill's Tumble"
	await swing.call()
	said.call("Greatsword", "f4")
	await _frames(8)
	sent(net)
	tap(_up(_label("Use it · Prone")))
	await _frames(12)
	a = attacks_in(sent(net))
	ok("Hill's Tumble: Prone, to the DM", a.size() == 1 and a[0].mastery.p == "Tumble" and int(a[0].dmg) == 0 and _left(me, "Hill's Tumble") == 1, a)
	sh.queue_free()
	net.lock_off = false
	await _frames()
