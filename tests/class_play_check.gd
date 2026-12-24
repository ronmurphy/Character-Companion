# What the Barbarian's, Bard's and Cleric's features do in play (core/class_play.gd, core/heal_to.gd life,
# core/play.gd zero_hp, rage_mind, at_initiative; SRD section 3, docs/srd/03-barbarian-bard-cleric.md).
# With tests/mastery_check.gd's table and helpers. Through tests/all.sh (class_play): it needs its own settings. -- OUT_DIR
extends "res://tests/mastery_check.gd"

const ClassPlay := preload("res://core/class_play.gd")
const HealTo := preload("res://core/heal_to.gd")
const Effects := preload("res://core/effects.gd")
const Play := preload("res://core/play.gd")
const ALL_OF_THEM := 49

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	out = args[0] if args.size() else "/tmp"
	_healing()
	_rage()
	_starts()
	await _player_side()
	if ran != ALL_OF_THEM:
		print("FAIL %d checks ran, not %d: one crashed on the way (or ALL_OF_THEM is old)" % [ran, ALL_OF_THEM])
		failed += 1
	print("class_play: %d failed" % failed)
	quit(1 if failed else 0)

static func feats(names: Array) -> Array:
	return names.map(func(n): return {"name": n, "kind": "class"})

func _barb(lv: int, year: String, names: Array, used := 0) -> Dictionary:
	return hero("Barbarian", lv, [weapon("Greataxe", "1d12", "Slashing", ["Heavy", "Two-Handed"])], year,
		{"features": feats(["Rage"] + names), "resources": [{"name": "Rage", "max": 4, "used": used, "reset": "long"}]})

func _healing() -> void:
	for y in ["2014", "2024"]:
		var c := hero("Cleric", 6, [], y, {"features": feats(["Disciple of Life", "Blessed Healer"])})
		ok(y + " Life 6: 2 + the slot's level for each one healed, and for the cleric", HealTo.life(c, 3) == {"add": 5, "back": 5, "most": false}, HealTo.life(c, 3))
		ok(y + "…not a cantrip", HealTo.life(c, 0) == {"add": 0, "back": 0, "most": false})
	ok("without a slot: 2014 yes, 2024 no", int(HealTo.life(hero("Cleric", 3, [], "2014", {"features": feats(["Disciple of Life"])}), 1, false).add) == 3 \
		and int(HealTo.life(hero("Cleric", 3, [], "2024", {"features": feats(["Disciple of Life"])}), 1, false).add) == 0)
	ok("another cleric adds nothing", HealTo.life(hero("Cleric", 6), 3) == {"add": 0, "back": 0, "most": false})
	ok("Supreme Healing: every die its highest", HealTo.highest("2d8 + 3") == ["2d8 (8, 8) + 3 = 19", 19] and HealTo.highest("1d4-1")[1] == 3 and HealTo.highest("70") == ["70", 70], HealTo.highest("2d8 + 3"))
	ok("Disciple of Life in the words and the total", HealTo.with_life(["1d8 (5) + 3 = 8", 8], 3) == ["1d8 (5) + 3 + 3 (Disciple of Life) = 11", 11] and HealTo.with_life(["x = 8", 8], 0) == ["x = 8", 8], HealTo.with_life(["1d8 (5) + 3 = 8", 8], 3))

func _rage() -> void:
	# Mindless Rage.
	for y in ["2014", "2024"]:
		var b := _barb(6, y, ["Mindless Rage"])
		Play.set_condition(b, "Frightened", true)
		Play.hold_cond(b, "Frightened", "Fear", "dev9")
		var said := Effects.set_on(b, "Rage", true)
		ok(y + " Mindless Rage: Frightened goes as the Rage starts", not Play.has_condition(b, "Frightened") and said.contains("not frightened"), said)
		Play.set_condition(b, "Charmed", true)
		ok(y + "…and Charmed can't take hold", not Play.has_condition(b, "Charmed") and Play.immune_to(b, "Charmed") == "Mindless Rage")
		Effects.set_on(b, "Rage", false)
		ok(y + ("…only held off: back when it ends" if y == "2014" else "…over for good"), Play.has_condition(b, "Frightened") == (y == "2014"), Play.conditions(b))
		if y == "2014":
			ok("…and it's still that spell's", Play.free_held(b, "Fear", "dev9") == ["Frightened"] and not Play.has_condition(b, "Frightened"))
			Play.set_condition(b, "Frightened", true)
			Play.hold_cond(b, "Frightened", "Fear", "dev9")
			Effects.set_on(b, "Rage", true)
			Play.free_held(b, "Fear", "dev9")
			Effects.set_on(b, "Rage", false)
			ok("…not back when the spell ended meanwhile", not Play.has_condition(b, "Frightened"))
	# Relentless Rage.
	for y in ["2014", "2024"]:
		var up := 0
		var wrong := []
		for i in 60:
			seed(i)
			var b := _barb(11, y, ["Relentless Rage"])
			Effects.set_on(b, "Rage", true)
			Play.damage(b, int(Rules.compute(b).hitPoints.current))
			var z := Play.zero_hp(b)
			var hp := int(Rules.compute(b).hitPoints.current)
			if z.up:
				up += 1
			if hp != ((22 if y == "2024" else 1) if z.up else 0) or Effects.is_on(b, "Rage") != z.up or not str(z.said).contains("vs DC 10") or z.fired != "Relentless Rage":
				wrong.append([z, hp])
		ok(y + " Relentless Rage: a CON save, then %s HP and still raging" % ("twice the level in" if y == "2024" else "1"), wrong.is_empty() and up > 20 and up < 60, [up, wrong.slice(0, 2)])
	var r := _barb(11, "2014", ["Relentless Rage", "Relentless Endurance"])
	var dcs := []
	for i in 3:
		Effects.set_on(r, "Rage", true)
		Play.damage(r, 500 if int(Rules.compute(r).hitPoints.current) > 500 else int(Rules.compute(r).hitPoints.current))
		dcs.append(str(Play.zero_hp(r).said).get_slice("vs DC ", 1).get_slice(":", 0).to_int())
		Play.heal(r, 200)
	ok("…5 more each time", dcs == [10, 15, 20], dcs)
	Effects.unfire(r, "Relentless Rage")
	ok("…the DM's Undo gives one back", int(r.state.relentless) == 2)
	Play.short_rest(r)
	ok("…10 again after a short rest", not r.state.has("relentless"))
	var calm := _barb(11, "2014", ["Relentless Rage"])
	Play.damage(calm, int(Rules.compute(calm).hitPoints.current))
	ok("…not without a Rage", Play.zero_hp(calm) == {"fired": "", "said": "", "up": false})
	# Persistent Rage.
	for y in ["2014", "2024"]:
		for lv in [14, 15]:
			var b := _barb(lv, y, ["Persistent Rage"] if lv == 15 else [])
			Effects.set_on(b, "Rage", true)
			for n in [1, 2]:
				Effects.rage_turn_start(b, "f1/%d/b" % n, "f1", n)
				Effects.rage_turn_end(b, "f1/%d/b" % n)
			ok("%s level %d: nothing done for two turns, the Rage %s" % [y, lv, "stays" if lv == 15 else "ends"], Effects.is_on(b, "Rage") == (lv == 15))
	var p := _barb(15, "2024", ["Persistent Rage"])
	Effects.set_on(p, "Rage", true)
	Play.set_condition(p, "Stunned", true)
	ok("2024 Persistent Rage: Stunned doesn't end it", Effects.is_on(p, "Rage"))
	Play.set_condition(p, "Unconscious", true)
	ok("…Unconscious does", not Effects.is_on(p, "Rage"))
	# 2014's level 20.
	for y in ["2014", "2024"]:
		var b := _barb(20, y, [], 3)
		Effects.set_on(b, "Rage", true)
		ok(y + " level 20: a Rage takes " + ("no use" if y == "2014" else "one"), int(b.resources[0].used) == (3 if y == "2014" else 4) and Effects.is_on(b, "Rage"), b.resources)
	# Indomitable Might.
	var m14 := _barb(18, "2014", ["Indomitable Might"])
	var m24 := _barb(18, "2024", ["Indomitable Might"])
	var score := int(Rules.compute(m14).abilities.str.score)
	ok("Indomitable Might: Strength checks, 2024's saves too", ClassPlay.might(m14, "check", "str") == score and ClassPlay.might(m14, "save", "str") == 0 and ClassPlay.might(m24, "save", "str") == score \
		and ClassPlay.might(m24, "check", "dex") == 0 and ClassPlay.might(_barb(17, "2014", []), "check", "str") == 0)

func _starts() -> void:
	var bard := func(y: String, used: int, names := ["Superior Inspiration"]) -> Dictionary:
		return hero("Bard", 20, [], y, {"features": feats(names), "resources": [{"name": "Bardic Inspiration", "max": 4, "used": used, "reset": "short"}]})
	var left := func(c: Dictionary) -> int:
		Play.at_initiative(c)
		return int(c.resources[0].max) - int(c.resources[0].used)
	ok("2014 Superior Inspiration: one when none are left", left.call(bard.call("2014", 4)) == 1 and left.call(bard.call("2014", 3)) == 1 and left.call(bard.call("2014", 2)) == 2)
	ok("2024: up to two", left.call(bard.call("2024", 4)) == 2 and left.call(bard.call("2024", 3)) == 2 and left.call(bard.call("2024", 1)) == 3)
	ok("no such feature: nothing", left.call(bard.call("2024", 4, [])) == 0)
	var b := _barb(15, "2024", ["Persistent Rage"], 4)
	ok("2024 Persistent Rage: all the Rages at initiative", left.call(b) == 4)
	b.resources[0].used = 4
	ok("…once a long rest", left.call(b) == 0)
	Play.long_rest(b)
	b.resources[0].used = 4
	ok("…then again", left.call(b) == 4)
	ok("2014's doesn't", left.call(_barb(15, "2014", ["Persistent Rage"], 4)) == 0)

func _player_side() -> void:
	# Divine Strike by the year, level and choice.
	var mace := weapon("Mace", "1d6", "Bludgeoning")
	var cl := func(lv: int, y: String, names: Array) -> Dictionary:
		return ClassPlay.divine_strike(hero("Cleric", lv, [mace], y, {"features": feats(names)}), {"kind": "weapon"})
	ok("Divine Strike: 1d8 radiant, 2d8 at 14", cl.call(8, "2014", ["Divine Strike"]) == {"dice": "1d8", "type": "radiant"} and cl.call(14, "2024", ["Blessed Strikes: Divine Strike"]).dice == "2d8")
	ok("2024's choice: Potent Spellcasting instead, or by the Divine Order when it isn't said", cl.call(7, "2024", ["Blessed Strikes: Potent Spellcasting"]).is_empty() \
		and cl.call(7, "2024", ["Blessed Strikes", "Divine Order: Thaumaturge"]).is_empty() and not cl.call(7, "2024", ["Blessed Strikes", "Divine Order: Protector"]).is_empty())
	var net = Net.get_net(self)
	var me := hero("Cleric", 8, [mace], "2014", {"features": feats(["Divine Strike"]), "identity": {"name": "Eri", "size": "Medium"}})
	table_of(net, me)
	net.lock_off = true
	var sh = load("res://ui/sheet.gd").new().setup(me)
	root.add_child(sh)
	await _frames()
	var said := func(n: String, id: String, more := {}):
		net._log_merge({"id": id, "k": "hit", "from": "%s (Eri)" % n, "to": "Goblin", "by_dev": net.device_id(), "miss": false, "down": false, "undone": false, "taken": 6, "dmg": 6}.merged(more, true))
		net.combat_changed.emit()
	var a := atk(me, "Mace")
	ok("a miss: no Divine Strike", not str((await sh._rider_roll(a, false, "miss")).lines).contains("Divine Strike"))
	var r: Dictionary = await sh._rider_roll(a, false, "")
	ok("a hit: 1d8 radiant, its own type", str(r.lines).contains("Divine Strike: 1d8") and r.parts.size() == 1 and r.parts[0].type == "radiant" and int(r.add) == int(r.parts[0].n) and int(r.add) in range(1, 9), r)
	r = await sh._rider_roll(a, false, "")
	ok("the next, before the DM's word: only if that one missed", int(r.add) == 0 and str(r.lines).contains("if your last attack missed"), r)
	said.call("Mace", "d1")
	ok("…it hit: used this turn", not str((await sh._rider_roll(a, false, "")).lines).contains("Divine Strike"))
	net.fight.round = 3
	r = await sh._rider_roll(a, true, "")
	ok("the next turn, a critical hit: 2d8", str(r.lines).contains("Divine Strike: 2d8"), r.lines)
	net.fight.round = 4
	var was: String = str(net.fight.cur)
	net.fight.cur = "g1"
	ok("not on another's turn", not str((await sh._rider_roll(a, false, "")).lines).contains("Divine Strike"))
	net.fight.cur = was
	sh.queue_free()
	await _frames()
	# Frenzy and Indomitable Might.
	var b := _barb(9, "2024", ["Frenzy", "Reckless Attack", "Indomitable Might"])
	b["identity"] = {"name": "Eri", "size": "Medium"}
	table_of(net, b)
	net.lock_off = true
	sh = load("res://ui/sheet.gd").new().setup(b)
	root.add_child(sh)
	await _frames()
	a = atk(b, "Greataxe")
	Effects.set_on(b, "Rage", true)
	ok("2024 Frenzy: not without Reckless Attack", not str((await sh._rider_roll(a, false, "")).lines).contains("Frenzy"))
	Effects.set_on(b, "Reckless Attack", true)
	r = await sh._rider_roll(a, false, "adv")
	ok("…with it: 3d6 at level 9, the axe's type", str(r.lines).contains("Frenzy: 3d6") and r.parts.is_empty() and int(r.add) >= 3, r)
	var low := 99
	for i in 20:
		seed(i)
		low = mini(low, int((await sh._d20("check", "str", -5))[1]))
	ok("Indomitable Might: a Strength check never under the score", low >= int(Rules.compute(b).abilities.str.score), low)
	sh.queue_free()
	net.lock_off = false
	await _frames()
