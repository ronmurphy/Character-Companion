# Claude Duet's list of 2026-12-29 (numbers as there): 20, a beast's Pack Tactics for its druid; 21, a steed's own speed; 22, a
# grapple that holds as far as it reaches; 23, Cutting Words' sight and 60 ft; 24, what a rebuke's caster adds and Weakened
# takes off; 25, a player's own size against a charge; 26, Conjure Celestial's Healing Light and the Life domain; 27, Divine
# Spark and walls. With tests/charge_check.gd's table and helpers. Through tests/all.sh (duet_1229c): its own settings. -- OUT_DIR
extends "res://tests/charge_check.gd"

const Reactions := preload("res://core/reactions.gd")
const ItemPlay := preload("res://core/item_play.gd")
const Spells := preload("res://core/srd_spells.gd")
const Steed := preload("res://core/steed.gd")
const Saves := preload("res://core/monster_saves.gd")
const OF_THESE := 49

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	out = args[0] if args.size() else "/tmp"
	_steed()
	_reach()
	_cutting()
	_rebuke()
	await _table()
	_holds()
	await _bear()
	mv.queue_free()
	await _frames()
	await _pack()
	await _light()
	await _spark()
	net.fight = {}
	net.role = ""
	await _frames()
	if ran != OF_THESE:
		print("FAIL %d checks ran, not %d: one crashed on the way (or OF_THESE is old)" % [ran, OF_THESE])
		failed += 1
	print("duet_1229c: %d failed" % failed)
	quit(1 if failed else 0)

func spell(n: String, y: String, src: String, ab := "cha") -> Dictionary:
	return Spells.find(n, y).duplicate(true).merged({"prepared": true, "source": src, "ability": ab}, true)

func on_me(c: Dictionary, n: String, from := "") -> void:
	ItemPlay.add_spell(c, {"name": n, "level": 3, "from": from, "by": from, "conc": "", "at": int(Time.get_unix_time_from_system()), "fight": "", "round": 0, "rounds": 0, "hours": 1.0})

# ---------- 21 ----------

func speeds(c: Dictionary) -> Dictionary:
	var o := {}
	for x in Rules.compute(c).speeds:
		o[x.type] = int(x.value)
	return o

func _steed() -> void:
	for y in ["2014", "2024"]:
		var plate := {"id": "pl", "name": "Plate", "equipped": true, "quantity": 1, "armor": {"type": "heavy", "ac": 18, "strength": 15}}
		var c := hero("Paladin", 7, [plate], y, {"abilities": {"str": {"base": 13}}, "speeds": {"walk": 30, "swim": 30}, "state": {"exhaustion": 1}})
		var afoot := speeds(c)
		Steed.start(c, Steed.make(c, "warhorse", "Celestial", 4 if y == "2024" else 2, 6), "st1")
		Steed.ride(c, true)
		ok("21: %s: on a steed, in plate and tired: its 60 ft, not 10 less" % y, afoot.walk < 30 and speeds(c) == ({"walk": 60, "fly": 60} if y == "2024" else {"walk": 60}), [afoot, speeds(c)])
		on_me(c, "Longstrider")
		on_me(c, "Haste", "holt")
		ok("…%s: your own Longstrider %s, a friend's Haste on you doesn't" % [y, "reaches it too" if y == "2014" else "doesn't"], speeds(c).walk == (70 if y == "2014" else 60), speeds(c))
		on_me(c, "Haste")
		ok("…%s: your own Haste" % y, speeds(c).walk == (140 if y == "2014" else 60), speeds(c))
		Steed.ride(c, false)
		c.state["itemsOn"] = []
		ok("…%s: off it, your own again" % y, speeds(c) == afoot, [afoot, speeds(c)])

# ---------- 22 ----------

func _reach() -> void:
	for x in [["kraken", "2014", 30], ["kraken", "2024", 30], ["roper", "2014", 50], ["salamander", "2024", 10], ["bugbear-stalker", "2024", 10], ["giant-constrictor-snake", "2024", 10],
			["crocodile", "2014", 5], ["goblin", "2014", 0]]:
		ok("22: %s %s holds as far as %d ft" % [x[1], x[0], x[2]], Saves.grip_feet(Monsters.stats(x[0], x[1])) == x[2], Saves.grip_feet(Monsters.stats(x[0], x[1])))

func _holds() -> void:
	var grab := func(art: String) -> int:
		gob["art"] = art
		net.fight_op({"op": "cond", "id": "eri", "n": "Grappled", "on": false, "left": -1})
		net.fight_op({"op": "cond", "id": "eri", "n": "Grappled", "on": true, "left": -1, "who": "g1"})
		var g: Array = load("res://core/reminders.gd").grips(net, Fight.entry(net.fight, "eri"))
		return int(g[0].gap) if g.size() else -1
	ok("22: a kraken's hold on one beside it: 6 squares", grab.call("kraken") == 6, grab.call("kraken"))
	eri["c"] = int(gob.c) + 6
	var Rem = load("res://core/reminders.gd")
	ok("…so a push 10 ft off doesn't free them", Rem.dragging(net).is_empty(), Rem.dragging(net))
	eri["c"] = 10
	ok("…a crocodile's: one", grab.call("crocodile") == 1, grab.call("crocodile"))
	gob["art"] = "mage"
	net.fight_op({"op": "cond", "id": "eri", "n": "Grappled", "on": false, "left": -1})

# ---------- 23 ----------

func struck(more := {}) -> Dictionary:
	return {"from": "Goblin", "from_id": "g1", "attack": "Scimitar", "roll": 14, "ac": 12, "dmg": 5, "taken": 5, "type": "slashing", "kind": "melee", "hp_was": 40, "hp": 35, "id": "h1"}.merged(more, true)

func _cutting() -> void:
	for y in ["2014", "2024"]:
		var b := hero("Bard", 6, [], y, {"features": [{"name": "Cutting Words"}], "abilities": {"cha": {"base": 18}}, "resources": [{"name": "Bardic Inspiration", "max": 4, "used": 0, "reset": "long"}]})
		var words := func(h: Dictionary) -> int: return Reactions.for_hit(b, "slashing", h).filter(func(x): return x.name == "Cutting Words").size()
		ok("23: %s: Cutting Words on a hit on the bard, 60 ft off and seen" % y, words.call(struck()) > 0 and words.call(struck({"ft": 60})) > 0)
		ok("…%s: not from 65 ft, nor by one out of sight" % y, words.call(struck({"ft": 65})) == 0 and words.call(struck({"ft": 10, "unseen": true})) == 0)

# ---------- 24 ----------

func _rebuke() -> void:
	for y in ["2014", "2024"]:
		var c := hero("Sorcerer", 9, [], y, {"abilities": {"cha": {"base": 18}}, "spells": [spell("Hellish Rebuke", y, "Sorcerer")],
			"features": [{"name": "Elemental Affinity"}], "modifiers": [{"type": "resistance", "subType": "fire", "source": "Elemental Affinity"}],
			"spellSlots": {"standard": range(9).map(func(i): return {"level": i + 1, "max": 4 if i < 5 else 0, "used": 0}), "pact": null}})
		var go := func() -> Dictionary:
			c.spellSlots.standard[0].used = 0
			var r := Reactions.for_hit(c, "slashing", struck()).filter(func(x): return x.name == "Hellish Rebuke")
			return Reactions.use(c, r[0], struck()) if r.size() else {}
		var one: Dictionary = go.call()
		ok("24: %s: a fire sorcerer's Hellish Rebuke has its +4" % y, str(one.get("dice", "")).begins_with("2d10 (") and str(one.dice).ends_with(") + 4") and int(one.dmg) >= 6, one)
		c.erase("features")
		ok("…%s: without Elemental Affinity, the dice alone" % y, str(go.call().get("dice", "")).ends_with(")"))
	var w := hero("Sorcerer", 9, [], "2024", {"spells": [spell("Hellish Rebuke", "2024", "Sorcerer")], "state": {"conditions": [{"name": "Weakened −1d8"}]},
		"spellSlots": {"standard": [{"level": 1, "max": 4, "used": 0}], "pact": null}})
	var r := Reactions.for_hit(w, "slashing", struck()).filter(func(x): return x.name == "Hellish Rebuke")
	var got: Dictionary = Reactions.use(w, r[0], struck()) if r.size() else {}
	ok("24: a Weakened caster's: 1d8 less, said, never below 0", str(got.get("dice", "")).contains("less 1d8 (") and int(got.get("dmg", -1)) in range(0, 20), got)

# ---------- 25 ----------

func _bear() -> void:
	gob["art"] = "boar"
	gob["ed"] = "2024"
	net.fight.cur = "g1"
	mv._sync_turn()
	eri["r"] = 10
	var druid := hero("Druid", 8, [], "2024")
	net.sheets["dev1"] = druid
	var size := {"ft": 20, "size": "Medium"}
	ran_up(5)
	ok("25: a boar's run at a player: Medium, it counts", DmCard.charge_read(mv, gob, size).contains("ft straight"), DmCard.charge_read(mv, gob, size))
	Play.take_shape(druid, "brown-bear", "Brown Bear", 34)
	ok("…a Large bear of a druid: too big", DmCard.charge_read(mv, gob, size) == "")
	ok("…not for a charge that takes Large ones", DmCard.charge_read(mv, gob, size.merged({"size": "Large"}, true)) != "")
	net.sheets.erase("dev1")
	ok("…no sheet yet: Medium, as before", DmCard.charge_read(mv, gob, size) != "")
	await _frames()

# ---------- 20 ----------

func _pack() -> void:
	for y in ["2014", "2024"]:
		var me := hero("Druid", 8, [], y)
		table_of(net, me)
		var toks: Array = me.maps[0].tokens
		toks.append({"id": "holt", "name": "Holt", "owner": "dev2", "c": 7, "r": 6})
		var sh = load("res://ui/sheet.gd").new().setup(me)
		root.add_child(sh)
		await _frames(4)
		var pack := func() -> bool: return str(sh._target_fx({"kind": "weapon", "name": "Bite"}).get("adv", [])).contains("Pack Tactics: Holt")
		ok("20: %s: no shape: no Pack Tactics" % y, not pack.call())
		Play.take_shape(me, "wolf", "Wolf", 11)
		ok("…%s: as a wolf, Holt beside the target: advantage" % y, pack.call(), sh._target_fx({"kind": "weapon", "name": "Bite"}))
		toks[-1].c = 9
		ok("…%s: Holt 10 ft from it: none" % y, not pack.call())
		toks[-1].c = 7
		Fight.set_cond(net.fight, "holt", "Stunned", true)
		ok("…%s: Holt Stunned: none" % y, not pack.call())
		Fight.set_cond(net.fight, "holt", "Stunned", false)
		Play.leave_shape(me)
		Play.take_shape(me, "brown-bear", "Brown Bear", 34)
		ok("…%s: a bear has no pack" % y, not pack.call())
		sh.queue_free()
		await _frames(2)

# ---------- 26 ----------

func _light() -> void:
	var me := hero("Cleric", 17, [], "2024", {"abilities": {"wis": {"base": 16}}, "features": [{"name": "Disciple of Life"}, {"name": "Blessed Healer"}], "spells": [spell("Conjure Celestial", "2024", "Cleric", "wis")]})
	me.state = {"damage": 90}
	me.hp = {"base": 120}
	table_of(net, me)
	var sh = load("res://ui/sheet.gd").new().setup(me)
	root.add_child(sh)
	await _frames(4)
	var sp: Dictionary = sh.s.spells[0]
	var holt := [{"id": "holt", "name": "Holt", "owner": "dev2"}]
	var said := func(r: Array) -> String: return " | ".join(r.map(func(l): return str(l[0])))
	var at_cast: String = said.call(await sh._healing_light(sp, 7, holt, true))
	ok("26: Healing Light as it's cast at level 7: 9 more, and Blessed Healer's 9 for the cleric", at_cast.contains("+ 9") and at_cast.contains("Blessed Healer") and int(me.state.damage) == 81, [at_cast, me.state.get("damage")])
	var later: String = said.call(await sh._healing_light(sp, 7, holt))
	ok("…on a later turn: neither", not later.contains("+ 9") and not later.contains("Blessed Healer") and int(me.state.damage) == 81, [later, me.state.get("damage")])
	var mine: String = said.call(await sh._healing_light(sp, 7, [{"id": "eri", "name": "Eri", "me": true}], true))
	ok("…only on the cleric: no Blessed Healer", not mine.contains("Blessed Healer"), mine)
	sh.queue_free()
	await _frames(2)

# ---------- 27 ----------

func _name(n: String) -> Control:
	return root.find_child(n, true, false)

func _spark() -> void:
	var me := hero("Cleric", 7, [], "2024", {"abilities": {"wis": {"base": 18}}, "resources": [{"name": "Channel Divinity", "max": 3, "used": 0, "reset": "short"}]})
	table_of(net, me)
	for wall in [false, true]:
		me.maps[0]["walls"] = [{"k": "wall", "a": [6, 0], "b": [6, 30]}] if wall else []
		var got := []
		var run := func(): got.append(await load("res://ui/channel.gd").ask(self, Themes.get_theme("obsidian"), me))
		run.call()
		await _frames(6)
		if _name("Do_DivineSpark") != null:
			tap(_name("Do_DivineSpark"))
			await _frames(4)
		var W: Node = root.get_node("ChannelDivinity")
		var at: int = W._targets.map(func(x): return str(x.id)).find("g1")
		if not wall:
			ok("27: no wall: the goblin aimed at comes first", W._to == at and at >= 0, [W._to, at])
		else:
			ok("…a wall between: not the one it starts on", W._to != at, [W._to, at])
			ok("…it's there, greyed, and says why", str(_name("Who_%d" % at).find_children("*", "Label", true, false).map(func(l): return l.text)).contains("behind a wall"), _name("Who_%d" % at))
			W._pick_spark(at)
			W._fill()
			await _frames(3)
			ok("…and can't be sent if it was picked", has_label("is behind a wall."))
		tap(_name("Cancel"))
		await _frames(4)

func has_label(w: String) -> bool:
	return root.find_children("*", "Label", true, false).any(func(l): return str(l.text).contains(w))
