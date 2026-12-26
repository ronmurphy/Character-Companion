# Five rules the app didn't have, both years apart (docs/srd/01-…, 02-…, 03-…, 08-….md, 2026-12-26):
#   2024's Alert swaps initiative (core/fight.gd swap_with, ui/turn_ui.gd), Cutting Words on another player's hit
#   (core/reactions.gd cutting, core/table_net.gd _cut_in), 2024's coins instead of gear (core/maker.gd COINS),
#   Inspiration given to another (ui/sheet.gd _give_insp), Perception by sight in dim light (core/hide.gd gloom).
# With tests/mastery_check.gd's table and helpers. Through tests/all.sh (table_rules): its own settings. -- OUT_DIR
extends "res://tests/mastery_check.gd"

const Play := preload("res://core/play.gd")
const Reactions := preload("res://core/reactions.gd")
const Hide := preload("res://core/hide.gd")
const Call := preload("res://core/check_call.gd")
const Gifts := preload("res://core/gifts.gd")
const Edition := preload("res://core/edition.gd")
const ALL_OF_THEM := 70

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	out = args[0] if args.size() else "/tmp"
	var net = Net.get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.save_cb = func(): pass
	_swap(net)
	await _swap_ui(net)
	_cutting()
	await _cut_card(net)
	await _cut_dm(net)
	await _coins()
	await _inspire(net)
	_light()
	await _by_sight(net)
	if ran != ALL_OF_THEM:
		print("FAIL %d checks ran, not %d: one crashed on the way (or ALL_OF_THEM is old)" % [ran, ALL_OF_THEM])
		failed += 1
	print("table_rules: %d failed" % failed)
	quit(1 if failed else 0)

func _tap(words: String) -> bool:
	var there := _label(words) != null
	tap(_up(_label(words)))
	await _frames()
	return there

# What this phone sent, in words.
func _sent(net) -> String:
	return "".join(net._out.map(func(b): return b.get_string_from_utf8()))

func _clear() -> void:
	for r in root.get_children():
		if r.name.begins_with("HitCards"):
			r.queue_free()
	await _frames()

# ---------- Alert ----------

const ALERT := {"features": [{"name": "Alert"}]}

func three() -> Dictionary:
	var f := fight3()
	f.round = 0
	f.cur = ""
	for x in [["eri", 9, 4], ["holt", 21, 17]]:
		var e := Fight.entry(f, x[0])
		e.init = x[1]
		e.d = x[2]
	Fight.entry(f, "g1").init = 15
	Fight.entry(f, "g2").init = 3
	f.list.sort_custom(func(a, b): return int(a.init) > int(b.init))
	return f

func _swap(net) -> void:
	var ids := func(f: Dictionary, id := "eri") -> Array: return Fight.swap_with(f, id).map(func(e): return str(e.id))
	ok("Alert swaps initiative in 2024 only", Gifts.swaps_init(hero("Fighter", 5, [], "2024", ALERT)) and not Gifts.swaps_init(hero("Fighter", 5, [], "2014", ALERT)) and not Gifts.swaps_init(hero()))
	var f := three()
	ok("…with another player, not a monster", ids.call(f) == ["holt"], ids.call(f))
	Fight.set_cond(f, "holt", "Stunned", true)
	ok("…not one who's Incapacitated", ids.call(f) == [])
	f = three()
	Fight.set_cond(f, "eri", "Unconscious", true)
	ok("…nor when you are", ids.call(f) == [])
	f = three()
	f.round = 1
	ok("…nor once the turns have begun", ids.call(f) == [])
	f = three()
	Fight.entry(f, "holt").init = null
	ok("…nor with one who has still to roll", ids.call(f) == [])
	net.role = "host"
	net.ch = {"id": "dm", "kind": "dm", "identity": {"name": "DM"}, "maps": []}
	net.combat_log = []
	net.sheets = {"dev1": hero("Fighter", 5, [], "2014", ALERT), "dev2": hero("Rogue")}
	net.fight = three()
	var op := {"op": "init_swap", "id": "eri", "with": "holt"}
	var order := func() -> Array: return net.fight.list.map(func(e): return [str(e.id), int(e.init), int(e.d)])
	var was: Array = order.call()
	net._fight_apply("dev1", op)
	ok("the host refuses a 2014 sheet's", order.call() == was, order.call())
	net.sheets["dev1"] = hero("Fighter", 5, [], "2024", ALERT)
	net._fight_apply("dev2", op)
	ok("…and another player's word for it", order.call() == was, order.call())
	net._fight_apply("dev1", op)
	ok("the two change places, each with the other's number", order.call() == [["eri", 21, 17], ["g1", 15, 5], ["holt", 9, 4], ["g2", 3, 5]], order.call())
	ok("…and the history says so", net.combat_log.any(func(e): return str(e).contains("Eri swaps initiative with Holt (Alert): Eri 21, Holt 9.")), net.combat_log)
	net._fight_apply("dev1", op)
	ok("…once", Fight.entry(net.fight, "eri").init == 21)
	Fight.set_init(net.fight, "eri", 12, 7)
	ok("…a new roll, a new swap", ids.call(net.fight) == ["holt"])
	ok("the sheet a phone sends tells its year (Alert, 2014's surprise)", Edition.is_2024(Net.sheet_of(hero())) and not Edition.is_2024(Net.sheet_of(hero("Fighter", 5, [], "2014"))))
	net.fight = {}
	net.sheets = {}

func _swap_ui(net) -> void:
	var me := hero("Fighter", 5, [], "2024", ALERT)
	table_of(net, me)
	net.fight = three()
	Fight.entry(net.fight, "eri").dev = net.device_id()
	var ui = load("res://ui/turn_ui.gd").new()
	root.add_child(ui)
	ui.set_character(me, "obsidian")
	ui.active = true
	ui.net = net
	await _frames(8)
	ok("a card asks after the roll", _label("Alert: swap initiative?") != null and _label("You have 9. Swap with someone who agrees?") != null, _labels(ui).map(func(l): return l.text))
	net._out.clear()
	ok("…a tap on the ally", await _tap("Holt · 21"))
	ok("…tells the host, and the card goes", _sent(net).contains("\"op\":\"init_swap\"") and _sent(net).contains("\"with\":\"holt\"") and _label("Alert: swap initiative?") == null, _sent(net))
	ui.queue_free()
	net.fight = {}
	await _frames()

# ---------- Cutting Words ----------

static func bard(y: String, lv := 6, used := 1) -> Dictionary:
	return hero("Bard", lv, [], y, {"features": [{"name": "Cutting Words"}], "abilities": {"cha": {"base": 18}},
		"resources": [{"name": "Bardic Inspiration", "max": 4, "used": used, "reset": "long"}]})

const HIT := {"k": "hit", "id": "h1", "from": "Ogre", "from_id": "g1", "to": "Holt", "to_dev": "dev2", "attack": "Club", "roll": 17, "ac": 15, "dmg": 12, "taken": 12, "type": "bludgeoning"}

func _left(c: Dictionary) -> int:
	return int(c.resources[0].max) - int(c.resources[0].used)

func _cutting() -> void:
	var offs := func(c: Dictionary, more := {}) -> Array: return Reactions.cutting(c, HIT.merged(more, true)).map(func(r): return r.off)
	for y in ["2014", "2024"]:
		ok(y + ": Cutting Words on the attack or on its damage", offs.call(bard(y)) == ["attack", "damage"], offs.call(bard(y)))
	var c := bard("2024")
	ok("…the attack only while a d8 can make it miss", offs.call(c, {"roll": 22}) == ["attack", "damage"] and offs.call(c, {"roll": 23}) == ["damage"], offs.call(c, {"roll": 23}))
	ok("…and not a natural 20's", offs.call(c, {"crit": true}) == ["damage"])
	ok("…nothing with no attack roll, no die left, no such feature, or blinded", offs.call(c, {"roll": 0}) == [] and offs.call(bard("2024", 6, 4)) == [] and offs.call(hero("Bard")) == []
		and offs.call(_with(bard("2024"), "Blinded")) == [])
	ok("…on a hit of the bard's own too", Reactions.for_hit(c, "bludgeoning", HIT).filter(func(r): return r.name == "Cutting Words").size() == 2)
	var fine := [0, 0]
	for i in 60:
		var b := bard("2014")
		var r: Dictionary = Reactions.cutting(b, HIT)[0]
		var u := Reactions.use(b, r, HIT)
		fine[0] += 1 if int(u.roll) in range(1, 9) and u.misses == (17 - int(u.roll) < 15) and u.effect == "shield" and _left(b) == 2 else 0
		b = bard("2014")
		u = Reactions.use(b, Reactions.cutting(b, HIT)[1], HIT.merged({"taken": 6}, true))  # it resists: 12 taken as 6
		fine[1] += 1 if u.effect == "halve" and int(u.back) == 6 - 6 * (12 - int(u.roll)) / 12 and _left(b) == 2 else 0
	ok("the die comes off the attack roll, and one is spent", fine[0] == 60, fine)
	ok("…or off the damage roll, before a resistance", fine[1] == 60, fine)

func _with(c: Dictionary, cond: String) -> Dictionary:
	Play.set_condition(c, cond, true)
	return c

func _cut_card(net) -> void:
	var line := func(id: String, more := {}) -> void:
		net._log_merge(HIT.merged({"id": id, "at": Time.get_unix_time_from_system()}, true).merged(more, true))
	var shown := func() -> bool: return _label("Ogre hits Holt") != null
	var c := bard("2024")
	table_of(net, c)
	await _clear()
	line.call("n1", {"to_dev": net.my_id()})
	await _frames()
	ok("a hit on the bard: no card for an ally", not shown.call())
	c.maps[0].tokens[1].c = 25
	line.call("n2")
	await _frames()
	ok("a creature more than 60 ft away: no card", not shown.call())
	c.maps[0].tokens[1].c = 6
	line.call("n3")
	await _frames()
	ok("a creature hits another player: the bard is asked", shown.call() and _label("Cutting Words: the attack") != null and _label("Cutting Words: the damage") != null)
	line.call("n3", {"undone": true})
	await _frames()
	ok("…the DM takes the hit back: the card goes", not shown.call())
	line.call("n4")
	line.call("n5", {"to": "Mira"})
	await _frames()
	net._out.clear()
	ok("…a tap", await _tap("Cutting Words: the damage"))
	await _frames()
	ok("…goes to the DM as damage given back", _sent(net).contains("\"effect\":\"halve\"") and _sent(net).contains(":cw") and _left(c) == 2, _sent(net))
	ok("…the reaction is spent, and the other card goes", net.reaction_spent() and _label("Ogre hits Mira") == null)
	await _clear()
	line.call("n6")
	await _frames()
	ok("…so the next hit isn't asked about", not shown.call())

func _cut_dm(net) -> void:
	await _clear()
	net.role = "host"
	var gob := {"id": "g1", "name": "Ogre", "art": "ogre", "ed": "2014", "hp": 30, "hp_max": 59, "c": 6, "r": 5}
	net.shared_file = "t.jpg"
	net.ch = {"id": "dm", "kind": "dm", "identity": {"name": "DM"}, "maps": [{"map": "user://t.jpg", "table": true, "grid": {"across": 30, "down": 30}, "tokens": [gob]}]}
	net.fight = fight3()
	var said := func(y: String) -> bool:
		HitCard.react(self, Themes.get_theme("obsidian"), {"id": "x:cw", "name": "Cutting Words", "who": "Eri", "effect": "shield", "misses": true, "from_id": "g1", "rules": y, "lines": ["a"]}, net)
		await _frames()
		var got := _label("It can't hear it: no effect.") != null
		await _clear()
		return got
	ok("2014: it works on one that hears", not await said.call("2014"))
	Fight.set_cond(net.fight, "g1", "Deafened", true)
	ok("…the DM is told that a deafened one is immune", await said.call("2014"))
	ok("…2024 has no such words", not await said.call("2024"))
	net.fight = {}

# ---------- coins ----------

func _coins() -> void:
	var made := func(y: String, coins: Array) -> Dictionary: return Maker.make({"year": y, "class": "Fighter", "species": "Human", "background": "Soldier" if y == "2024" else "Acolyte", "coins": coins})
	var names := func(c: Dictionary) -> Array: return c["items"].map(func(i): return str(i.name))
	var gear: Dictionary = made.call("2024", [])
	var both: Dictionary = made.call("2024", ["class", "background"])
	ok("2024: coins for both, 155 and 50 gp, and no gear", int(both.currency.gp) == 205 and both["items"].is_empty(), [both.currency, names.call(both)])
	var one: Dictionary = made.call("2024", ["class"])
	ok("…for the class's alone: the background's things stay", int(one.currency.gp) > 155 and one["items"].size() > 0 and one["items"].size() < gear["items"].size(), [one.currency, names.call(one)])
	ok("…kept with what was chosen", one.made.coins == ["class"] and not gear.made.has("coins"))
	var old: Dictionary = made.call("2014", ["class", "background"])
	ok("2014 has no such choice", old["items"].size() > 0 and not old.made.has("coins"))
	var sums := ["Barbarian", "Bard", "Cleric", "Druid", "Fighter", "Monk", "Paladin", "Ranger", "Rogue", "Sorcerer", "Warlock", "Wizard"].map(func(n): return int(Maker.COINS[n]))
	ok("every class's own sum", sums == [75, 90, 110, 50, 155, 50, 150, 150, 100, 50, 100, 55], sums)
	for y in ["2024", "2014"]:
		var mq: Control = load("res://ui/make_quick.gd").new().setup(Themes.get_theme("obsidian"), y)
		root.add_child(mq)
		mq.size = Vector2(360, 760)
		mq._class_picked("Fighter")
		mq.page = "meet"
		mq.show_page()
		await _frames()
		var was: Dictionary = mq.hero.duplicate(true)
		mq._kit_win()
		await _frames()
		if y == "2024":
			ok("the window offers both", _label("155 gp instead") != null and _label("50 gp instead") != null, _labels(mq).map(func(l): return l.text))
			await _tap("155 gp instead")
			ok("…and a tap takes them", mq.hero.made.get("coins", []) == ["class"] and int(mq.hero.currency.gp) > int(was.currency.gp), mq.hero.currency)
		else:
			ok("…not in 2014", _label_with("gp instead") == null)
		mq.queue_free()
		await _frames()

# ---------- Inspiration ----------

func _inspire(net) -> void:
	for y in ["2014", "2024"]:
		await _clear()
		var c := hero("Fighter", 5, [], y)
		table_of(net, c)
		Play.set_inspiration(c, true)
		net._guest_players = [{"name": "Host", "id": "dmdev", "dm": true}, {"name": "Holt", "id": "dev2"}, {"name": "Eri", "id": net.my_id()}]
		var sh = load("res://ui/sheet.gd").new().setup(c)
		root.add_child(sh)
		await _frames(8)
		sh._insp_info()
		await _frames()
		var had := await _tap("Give it to…" if y == "2014" else "Got another? Give it…")
		var ask := _label("Who gets it?") != null
		net._out.clear()
		var to: Array = sh._insp_to()
		var b: Control = root.find_child("Insp_" + (str(to[0].id) if to.size() else ""), true, false)
		var there := b != null
		tap(b)
		await _frames()
		ok(y + ": Inspiration for another player: who gets it?", had and ask and there, [had, ask, to])
		ok("…sent, and %s" % ("yours is gone" if y == "2014" else "yours stays"), _sent(net).contains("\"insp\":true") and Play.inspiration(c) == (y == "2024"), _sent(net))
		sh.queue_free()
		# The other end.
		var h := hero("Rogue", 5, [], y)
		table_of(net, h)
		var g := {"id": "i1", "from": "Eri", "from_dev": "dev1", "to": "Holt", "what": "Inspiration", "insp": true, "keeps": y == "2024"}
		net._heal_in(g)
		ok("…it's on their Status", Play.inspiration(h))
		net._out.clear()
		net._heal_in(g.merged({"id": "i2"}, true))
		ok("…a second one goes back: nobody has two", _sent(net).contains("\"back\":true"), _sent(net))
		h = hero("Fighter", 5, [], y)
		table_of(net, h)
		net._heal_in(g.merged({"back": true}, true))
		ok("…%s" % ("and the giver has it again" if y == "2014" else "and the giver has no more than the one kept"), Play.inspiration(h) == (y == "2014"))
	await _clear()

# ---------- dim light ----------

func _light() -> void:
	var tk := {"id": "eri", "me": true, "c": 5, "r": 5}
	var at := func(place: String, more := {}, c := hero(), walls := []) -> String:
		return Hide.gloom_at({"map": "user://t.jpg", "light": place, "grid": {"across": 30, "down": 30}, "walls": walls}.merged(more, true), [tk], tk, c)
	var sense := func(n: String, ft := 60) -> Dictionary: return hero("Fighter", 5, [], "2024", {"modifiers": [{"type": "sense", "subType": n, "value": ft}]})
	ok("daylight: bright; a dim place: dim; a dark one: dark", [at.call("day"), at.call("dim"), at.call("dark")] == ["", "dim", "dark"], [at.call("day"), at.call("dim"), at.call("dark")])
	var torch := func(c: int) -> Dictionary: return {"lights": [{"k": "torch", "at": [c + 0.5, 5.5]}]}
	ok("by a torch: bright to 20 ft, dim to 40, then dark", [at.call("dark", torch.call(8)), at.call("dark", torch.call(11)), at.call("dark", torch.call(15))] == ["", "dim", "dark"], [at.call("dark", torch.call(8)), at.call("dark", torch.call(11)), at.call("dark", torch.call(15))])
	ok("…not through a wall", at.call("dark", torch.call(8), hero(), [{"k": "wall", "a": [7, 0], "b": [7, 12]}]) == "dark", at.call("dark", torch.call(8), hero(), [{"k": "wall", "a": [7, 0], "b": [7, 12]}]))
	ok("darkvision: dim light is as bright, the dark is dim", at.call("dim", {}, sense.call("darkvision")) == "" and at.call("dark", {}, sense.call("darkvision")) == "dim")
	ok("truesight and Devil's Sight see it all; blindsight isn't sight", at.call("dark", {}, sense.call("truesight")) == "" and at.call("dark", {}, hero("Warlock", 5, [], "2024", {"features": [{"name": "Devil's Sight"}]})) == ""
		and at.call("dark", {}, sense.call("blindsight", 10)) == "dark")

func _by_sight(net) -> void:
	var c := hero("Fighter", 5, [], "2014")
	table_of(net, c)
	net.fight = {}
	c.maps[0]["light"] = "dim"
	var sh = load("res://ui/sheet.gd").new().setup(c)
	root.add_child(sh)
	await _frames(8)
	var eye := {}
	for sk in sh.s.skills:
		if str(sk.id) == "perception":
			eye = sk
	var roll := func(id_: String) -> bool:
		net.combat_log.clear()
		var b: Control = sh._skill_btn(sh.s.skills.filter(func(x): return str(x.id) == id_)[0])
		sh.add_child(b)
		tap(_up(b.find_children("*", "Label", true, false)[0]))
		await _frames()
		b.queue_free()
		return _label_with("by sight?") != null
	ok("Perception in dim light: asked first", await roll.call("perception") and net.combat_log.is_empty())
	await _tap("By sight: disadvantage")
	await create_timer(0.3).timeout
	ok("…by sight: two dice, for dim light", str(net.combat_log).contains("dim light"), net.combat_log)
	await roll.call("perception")
	await _tap("Not by sight")
	await create_timer(0.3).timeout
	ok("…not by sight: a plain roll", net.combat_log.size() == 1 and not str(net.combat_log).contains("dim light"), net.combat_log)
	ok("…another skill isn't asked about", not await roll.call("insight"))
	c.maps[0].light = "dark"
	await roll.call("perception")
	await _tap("By sight: it fails")
	await create_timer(0.3).timeout
	ok("…in the dark by sight it fails, with no roll", net.combat_log.is_empty() and _label_with("too dark to see") != null, net.combat_log)
	c.maps[0].light = "day"
	ok("…in daylight nothing is asked", not await roll.call("perception"))
	sh.queue_free()
	await _frames()
	# The DM's call for a check.
	var ask := func(skill: String, place: String) -> Control:
		c.maps[0].light = place
		net._check_in({"id": "c%d" % randi(), "ab": "wis", "skill": skill, "dc": 12})
		await _frames()
		return root.find_child("CheckAsk*", true, false)
	var card: Control = await ask.call("perception", "dim")
	ok("the DM's check in dim light: the card says so, and picks nothing by itself", _label_with("It's dim where you stand") != null and card._mode == 0)
	await _tap("By sight")
	ok("…By sight: disadvantage", card._mode == 2)
	await _tap("Not by sight")
	ok("…Not by sight: as it was", card._mode == 0)
	card.queue_free()
	await _frames()
	card = await ask.call("perception", "dark")
	ok("…in the dark: by sight it fails", _label_with("by sight it fails") != null)
	card.queue_free()
	await _frames()
	card = await ask.call("insight", "dim")
	ok("…nothing of it for Insight", card.find_child("CheckDim", true, false) == null)
	card.queue_free()
	await _frames()
	var good := hero("Fighter", 5, [], "2014", {"state": {}})
	ok("advantage and dim light cancel", Call.rolls_with(good, {"ab": "wis", "skill": "perception"}, "Holt's Help", "dim light").mode == "" and Call.rolls_with(good, {"ab": "wis", "skill": "perception"}, "", "dim light").mode == "dis")
