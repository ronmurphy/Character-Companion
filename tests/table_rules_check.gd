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
const ALL_OF_THEM := 172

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
	await _cut_hp(net)
	await _undone(net)
	await _hits_after(net)
	await _drop_back(net)
	await _slow_fall(net)
	await _cut_roll(net)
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
	# Two with Alert tap the same ally: the second one's numbers are gone.
	net.fight = three()
	net._fight_apply("dev1", op.merged({"has": 9, "sees": 15}))
	ok("…not when the ally's number isn't the one that player saw", Fight.entry(net.fight, "eri").init == 9)
	net._fight_apply("dev1", op.merged({"has": 9, "sees": 21}))
	ok("…done when it is", Fight.entry(net.fight, "eri").init == 21)
	# The party split: theirs is a waiting fight, another one runs.
	var other := Fight.new_fight()
	other.round = 1
	other.list.append({"id": "mira", "name": "Mira", "dev": "dev3", "art": "", "init": 5, "d": 5, "tie": 1, "conds": []})
	other.cur = "mira"
	net.fight = other
	net.held = [three()]
	net._fight_apply("dev1", op.merged({"has": 9, "sees": 21}))
	ok("…in a waiting fight too", Fight.entry(net.held[0], "eri").init == 21 and Fight.entry(net.held[0], "holt").init == 9 and net.fight.list.size() == 1, net.held)
	net.held = []
	# The sheet as it comes in from a phone, all of it and then a part (core/table_net.gd _host_message, _take_sheet).
	for y in ["2014", "2024"]:
		net.sheets = {}
		_sheet_comes(net, hero("Fighter", 5, [], y, ALERT))
		ok(y + ": the host knows the year of a sheet that came in", Edition.of(net._rules_sheet("dev1")) == y and net._surprise_year("dev1") == y, net.sheets)
		net.fight = three()
		net._fight_apply("dev1", op)
		ok("…and swaps by it", (Fight.entry(net.fight, "eri").init == 21) == (y == "2024"))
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
	ok("…tells the host, with the numbers seen, and the card goes", _sent(net).contains("\"op\":\"init_swap\"") and _sent(net).contains("\"with\":\"holt\"") and _sent(net).contains("\"has\":9") and _sent(net).contains("\"sees\":21")
		and _label("Alert: swap initiative?") == null, _sent(net))
	Fight.entry(net.fight, "holt").init = 14  # somebody else had swapped with him first: the host did nothing
	net.alert = {}
	await create_timer(ui.SWAP_S + 0.3).timeout
	await _frames()
	ok("…a swap that wasn't done is said, and the card is back with the number as it is now", str(net.alert.get("text", "")).contains("The swap wasn't done: you still have 9.") and _label("Holt · 14") != null, [net.alert, _labels(ui).map(func(l): return l.text)])
	await _tap("Holt · 14")
	net.fight.round = 1
	net.fight.cur = "g1"
	net.alert = {}
	await create_timer(ui.SWAP_S + 0.3).timeout
	await _frames()
	ok("…not once the turns have begun, only said", not net.alert.is_empty() and _label("Alert: swap initiative?") == null, net.alert)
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
	ok("…and not a natural 20's, nor a critical hit's from an app that doesn't say which", offs.call(c, {"crit": true, "nat20": true}) == ["damage"] and offs.call(c, {"crit": true}) == ["damage"] and offs.call(c, {"crit": false, "nat20": true}) == ["damage"])
	ok("…one that's critical because the ally is out can still miss", offs.call(c, {"crit": true, "nat20": false}) == ["attack", "damage"])
	ok("…a trap isn't a creature", offs.call(c, {"from_id": ""}) == [])
	var hurt := func(hp_was: int, taken: int, more := {}) -> Array: return offs.call(c, {"dmg": taken, "taken": taken, "hp_was": hp_was, "hp": maxi(0, hp_was - taken), "hp_max": 40}.merged(more, true))
	ok("…the damage only when less of it changes something: not on an ally at 0 already", hurt.call(0, 12) == ["attack"] and hurt.call(5, 12) == ["attack", "damage"] and hurt.call(5, 14) == ["attack"], [hurt.call(0, 12), hurt.call(5, 12), hurt.call(5, 14)])
	ok("…but when none may be left, or it kills them outright", hurt.call(0, 6) == ["attack", "damage"] and hurt.call(0, 44) == ["attack", "damage"] and hurt.call(5, 47) == ["attack", "damage"] and hurt.call(5, 60) == ["attack"], [hurt.call(0, 6), hurt.call(0, 44), hurt.call(5, 47), hurt.call(5, 60)])
	ok("…or when their temporary hit points held some of it", hurt.call(5, 14, {"temp_was": 3}) == ["attack", "damage"])
	ok("…nothing with no attack roll, no die left, no such feature, or blinded", offs.call(c, {"roll": 0}) == [] and offs.call(bard("2024", 6, 4)) == [] and offs.call(hero("Bard")) == []
		and offs.call(_with(bard("2024"), "Blinded")) == [])
	ok("…on a hit of the bard's own too", Reactions.for_hit(c, "bludgeoning", HIT).filter(func(r): return r.name == "Cutting Words").size() == 2)
	var out_cold := _with(bard("2024"), "Unconscious")
	var fell := HIT.merged({"hp_was": 10, "hp": 0, "hp_max": 40})
	ok("…one that drops the bard, as Shield is", Reactions.for_hit(out_cold, "bludgeoning", fell).filter(func(r): return r.name == "Cutting Words").size() == 2)
	ok("…an ally's drop doesn't let a bard who's out speak", Reactions.cutting(out_cold, fell) == [])
	var fine := [0, 0]
	for i in 60:
		var b := bard("2014")
		var r: Dictionary = Reactions.cutting(b, HIT)[0]
		var u := Reactions.use(b, r, HIT)
		fine[0] += 1 if int(u.roll) in range(1, 9) and u.misses == (17 - int(u.roll) < 15) and u.effect == "shield" and _left(b) == 2 else 0
		b = bard("2014")
		u = Reactions.use(b, Reactions.cutting(b, HIT)[1], HIT.merged({"dmg": 15, "taken": 7}, true))  # resisted: 15 taken as 7
		fine[1] += 1 if u.effect == "halve" and int(u.back) == 7 - (15 - int(u.roll)) / 2 and u.how == {"cut": int(u.roll)} and _left(b) == 2 else 0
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
	net.reaction_used = false
	line.call("n7", {"from_id": ""})
	await _frames()
	ok("…nor a trap's", not shown.call())
	line.call("n8")
	await _frames()
	var up: bool = shown.call()
	net.use_reaction(true)
	await _frames()
	ok("the reaction spent on something else: the card goes", up and not shown.call())
	# Its button, held by a card that was still up.
	net.reaction_used = false
	line.call("n9")
	await _frames()
	net.reaction_used = true
	net._react_fight = str(net.fight.id)
	var had := _left(c)
	net._out.clear()
	await _tap("Cutting Words: the damage")
	ok("…and a tap without a reaction does nothing: no die spent, nothing sent", _left(c) == had and not _sent(net).contains("\"react\""), [_left(c), had, _sent(net)])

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
	Fight.set_cond(net.fight, "g1", "Deafened", false)
	gob.merge({"name": "Ghoul", "art": "ghoul"}, true)
	HitCard.react(self, Themes.get_theme("obsidian"), {"id": "x:cw", "name": "Cutting Words", "who": "Eri", "effect": "halve", "back": 4, "how": {"cut": 4}, "hit": "zz", "from_id": "g1", "rules": "2014", "lines": ["a"]}, net)
	await _frames()
	ok("…a ghoul can't be charmed: immune", _label("It can't be charmed: no effect.") != null)
	ok("…the DM's button says what it is, not half", _label("Take 4 off") != null and _label("its damage roll") != null and _label_with("half the damage") == null)
	await _clear()
	net.fight = {}

# The bard's die all the way to the ally's hit points: the bard's phone, the DM's button, the ally's phone.
func _cut_hp(net) -> void:
	net.role = "host"
	net.fight = {}
	var on := {"c": {}}  # the sheet that takes it
	# {left: hit points, temp, down: Unconscious or Prone, fail, dead}; hp: before the hit, of 40.
	var at := func() -> Dictionary:
		var c: Dictionary = on.c
		return {"hp": int(Rules.compute(c).hitPoints.current), "temp": int(c.state.get("tempHp", 0)), "down": Play.has_condition(c, "Unconscious") or Play.has_condition(c, "Prone"),
		"fail": int(Play.death_saves(c).fail), "dead": Play.death_state(c) == "dead"}
	var hit := func(id: String, hp: int, dmg: int, more := {}, sheet := {}) -> Dictionary:
		var c := hero("Rogue", 5, [], "2024", sheet.merged({"hp": {"base": 35}}))  # 40
		on.c = c
		var mx := int(Rules.compute(c).hitPoints.max)
		c.state = {"damage": mx - hp, "tempHp": int(more.get("temp", 0))}
		if hp <= 0:
			Play.back_down(c)
		net.ch = c
		net.take_hit({"id": id, "from": "Ogre", "from_id": "g1", "attack": "Club", "dmg": dmg, "type": "bludgeoning", "roll": 17, "ac": 15}.merged(more, true))
		return at.call()
	hit.call("k1", 5, 20)
	net._fix("k1", 4, "Cutting Words", {"cut": 4})
	ok("20 on 5 HP, 4 of it gone: still 0, still down", at.call().hp == 0 and at.call().down, at.call())
	hit.call("k2", 5, 20)
	net._fix("k2", 10, "Uncanny Dodge", {"half": true})
	ok("…half of it, the same", at.call().hp == 0 and at.call().down, at.call())
	hit.call("k3", 5, 20)
	net._fix("k3", 16, "Stone's Endurance")
	ok("…16 of it, from an older DM's app: 1 HP, and up", at.call() == {"hp": 1, "temp": 0, "down": false, "fail": 0, "dead": false}, at.call())
	net._fix("k3", -1, "Undo")
	ok("…and the DM's Undo of the rest: 5 again", at.call().hp == 5, at.call())
	hit.call("k4", 10, 20, {"temp": 6})
	net._fix("k4", 7, "Cutting Words", {"cut": 7})
	ok("temporary hit points soak first: 6 and 10, 13 left: 3 HP", at.call().hp == 3 and at.call().temp == 0 and not at.call().down, at.call())
	hit.call("k5", 10, 8, {"temp": 6})
	net._fix("k5", 5, "Cutting Words", {"cut": 5})
	ok("…and come back last: 3 left of 8", at.call().hp == 10 and at.call().temp == 3, at.call())
	for order in [["cut", "half"], ["half", "cut"]]:
		hit.call("o" + order[0], 30, 12)
		for o in order:
			net._fix("o" + order[0], 6 if o == "half" else 7, "x", {"half": true} if o == "half" else {"cut": 7})
		ok("Uncanny Dodge and a cut of 7 on 12 (%s first): 2 taken" % order[0], at.call().hp == 28 and int(net.log_entry("o" + order[0]).back) == 10, [at.call(), net.log_entry("o" + order[0])])
	var tough := {"modifiers": [{"type": "resistance", "subType": "bludgeoning"}]}
	hit.call("k6", 30, 15, {}, tough)
	net._fix("k6", 1, "Cutting Words", {"cut": 1})
	ok("15 resisted to 7, 1 off the roll: 7 still", at.call().hp == 23, at.call())
	net._fix("k6", 1, "Cutting Words", {"cut": 3})
	ok("…4 off it: 5", at.call().hp == 25, at.call())
	hit.call("k6s", 30, 15, {}, tough)
	net._fix("k6s", 5, "Stone's Endurance", {"off": 10})
	ok("Stone's Endurance, 10 off the 15 and then the resistance: 2 taken, not 0", at.call().hp == 28, at.call())
	var stone := [0, 0]
	for i in 30:
		var u := Reactions.use(hero("Fighter", 5, [], "2024"), {"name": "Stone's Endurance", "kind": "feature", "effect": "reduce", "roll": "1d12"}, HIT.merged({"dmg": 15, "taken": 7}, true))
		stone[0] += 1 if int(u.back) == 7 - maxi(0, 15 - int(u.how.off)) / 2 else 0
		stone[1] += 1 if int(Reactions.use(hero("Fighter", 5, [], "2024"), {"name": "Stone's Endurance", "kind": "feature", "effect": "reduce", "roll": "1d12"}, HIT.merged({"dmg": 5, "taken": 5}, true)).back) <= 5 else 0
	ok("…and the number their phone says is the same", stone == [30, 30], stone)
	hit.call("k7", 30, 20, {"parts": [{"n": 6, "type": "fire"}]}, {"modifiers": [{"type": "immunity", "subType": "bludgeoning"}]})
	net._fix("k7", 4, "Cutting Words", {"cut": 4})
	ok("two types, immune to one: it comes off the other", at.call().hp == 28, at.call())
	# At 0 HP already.
	hit.call("d1", 0, 6)
	var one: int = at.call().fail
	net._fix("d1", 2, "Cutting Words", {"cut": 2})
	ok("hit at 0 HP: a failed death save, and still one with some of it gone", one == 1 and at.call().fail == 1, at.call())
	net._fix("d1", 4, "Cutting Words", {"cut": 4})
	ok("…none with none of it left", at.call().fail == 0 and net.log_entry("d1").undone, at.call())
	hit.call("d2", 0, 44, {"crit": true})
	var dead: bool = at.call().dead
	net._fix("d2", 8, "Cutting Words", {"cut": 8})
	ok("…killed outright by 44 of 40: not by 36, a critical hit's two failures", dead and not at.call().dead and at.call().fail == 2, at.call())
	hit.call("d3", 5, 47)
	dead = at.call().dead
	net._fix("d3", 8, "Cutting Words", {"cut": 8})
	ok("from 5 HP too: down, not dead", dead and not at.call().dead and at.call().hp == 0 and at.call().down and at.call().fail == 0, at.call())
	var orc := {"features": [{"name": "Relentless Endurance"}]}
	hit.call("d4", 5, 10, {}, orc)
	var low: int = at.call().hp
	net._fix("d4", 7, "Cutting Words", {"cut": 7})
	ok("Relentless Endurance not needed after all: 2 HP, and it's theirs again", low == 1 and at.call().hp == 2 and Play.zero_hp(on.c).fired == "Relentless Endurance", [low, at.call()])
	# The whole way, with the DM's button.
	hit.call("w1", 5, 20)
	var e: Dictionary = net.log_entry("w1").merged({"from": "Ogre", "from_id": "g1", "to": "Eri", "to_dev": "devx", "roll": 17, "ac": 15, "dmg": 20})
	ok("their own device's line says what they had", int(e.hp_was) == 5 and int(e.hp_max) == 40, e)
	for w in [["w1", 5, 20, 0], ["w2", 5, 12, 0]]:
		await _clear()
		hit.call(w[0], w[1], w[2])
		await _clear()
		var b := bard("2024")
		var line: Dictionary = {"from": "Ogre", "from_id": "g1", "to": "Eri", "to_dev": net.my_id(), "roll": 17, "ac": 15, "dmg": w[2]}.merged(net.log_entry(w[0]))
		var can := Reactions.cutting(b, line).filter(func(r): return r.off == "damage")
		if w[0] == "w1":
			ok("20 on 5 HP: a d8 can't help, so it isn't offered", can.is_empty(), can)
			continue
		var got := {}
		while got.is_empty() or int(got.roll) != 8:  # an 8
			b = bard("2024")
			got = Reactions.use(b, can[0], line)
		got["id"] = "w2:cw"
		net.ch = {"id": "dm", "kind": "dm", "identity": {"name": "DM"}, "maps": []}  # the DM's screen…
		net.dm = ""
		net.log_put({"id": w[0], "k": "hit", "to_dev": "devx"})
		HitCard.react(self, Themes.get_theme("obsidian"), JSON.parse_string(JSON.stringify(got)), net)
		await _frames()
		var there := await _tap("Take 8 off")
		await _frames()
		var post: Array = net._note_wait.get("devx", []).filter(func(x): return str(x.m.t) == "hit_fix")
		net._note_wait.clear()
		net.ch = on.c  # …and the ally's phone, one device here
		net._fix("w2", 6, "Uncanny Dodge", {"half": true})  # they had halved it themselves
		net.dm = "dmdev"
		for x in post:
			net._combat_in("dmdev", JSON.parse_string(JSON.stringify(x.m)))
		ok("12 on 5 HP, halved, and the bard's 8 off the roll by the DM's button: 2 taken, 3 HP, and up", there and at.call() == {"hp": 3, "temp": 0, "down": false, "fail": 0, "dead": false}, [there, at.call()])
		net.dm = ""
		ok("…and History says a cut, not half", str(net.log_entry("w2:cw").get("result", "")) == "8 off its damage roll", net.log_entry("w2:cw"))
	await _clear()

# ---------- a hit given back, and the hits after it (core/play.gd hits_again) ----------

# A sheet with `hp` of 40 hit points, at the table, away from a fight.
func _hurt(net, hp: int, c: Dictionary, more := {}) -> Dictionary:
	net.role = "guest"
	net._dm = "dmdev"
	net.fight = {}
	net._hits = {}
	net.combat_log = []
	c.hp = {"base": 40 - int(Rules.compute(c.merged({"hp": {"base": 0}}, true)).hitPoints.max)}
	c["state"] = {"damage": int(Rules.compute(c).hitPoints.max) - hp}.merged(more, true)
	net.ch = c
	return c

func _hp(c: Dictionary) -> int:
	return int(Rules.compute(c).hitPoints.current)

func _took(net, id: String, dmg: int, more := {}) -> void:
	net.take_hit({"id": id, "from": "Ogre", "from_id": "g1", "attack": "Club", "dmg": dmg, "type": "bludgeoning", "roll": 17, "ac": 15}.merged(more, true))

func _lies(c: Dictionary) -> bool:
	return Play.has_condition(c, "Unconscious") or Play.has_condition(c, "Prone")

func _undone(net) -> void:
	var c := _hurt(net, 30, hero("Rogue"))
	for how in [{}, {"half": true}, {"off": 6}]:
		_took(net, "a", 12)
		net._fix("a", -1, "Undo")
		net._out.clear()
		net._fix("a", 6, "Uncanny Dodge", how)
		ok("undone, then 6 of it given back (%s): 30 HP still, and undone" % how, _hp(c) == 30 and net.log_entry("a").get("undone", false) == true, [_hp(c), net.log_entry("a")])
	ok("…and the DM's phone is told nothing changed", _sent(net).contains("\"t\":\"react\"") and _sent(net).contains("None of that hit's damage is left"), _sent(net))
	net._fix("a", -1, "Undo")
	ok("…a second Undo: nothing", _hp(c) == 30)
	# The app started again: it doesn't know the hit.
	_took(net, "b", 12)
	net._hits = {}
	net._out.clear()
	net._fix("b", 6, "Uncanny Dodge", {"half": true})
	ok("a hit this phone doesn't know any more: nothing given back, and the DM hears it", _hp(c) == 18 and _sent(net).contains("doesn't know that hit") and net.combat_log.any(func(e): return str(e.get("lines", "")).contains("nothing changed")), [_hp(c), _sent(net)])
	await _clear()
	# Its reaction card.
	c = _hurt(net, 30, hero("Rogue", 5, [], "2024", {"features": [{"name": "Uncanny Dodge"}]}))
	net.reaction_used = false
	_took(net, "r1", 12)
	await _frames()
	var up := _label("You could react") != null
	net._fix("r1", -1, "Undo")
	await _frames()
	ok("undone: the reaction it offered goes", up and _label("You could react") == null)
	await _clear()
	# Temporary hit points, and a Stable character.
	c = _hurt(net, 30, hero("Rogue"), {"tempHp": 10})
	_took(net, "t1", 10)
	Play.give_temp(c, 8)
	net._fix("t1", -1, "Undo")
	ok("temporary hit points don't add up: 10 back, 8 new ones: 10", int(c.state.tempHp) == 10 and _hp(c) == 30, c.state)
	c = _hurt(net, 30, hero("Rogue"), {"tempHp": 10})
	_took(net, "t2", 10)
	Play.give_temp(c, 12)
	net._fix("t2", 5, "Uncanny Dodge", {"half": true})
	ok("…5 back, 12 new ones: 12", int(c.state.tempHp) == 12, c.state)
	c = _hurt(net, 0, hero("Rogue"))
	Play.back_down(c)
	Play.set_death_saves(c, 3, 0)
	_took(net, "s1", 5)
	var woke := Play.death_state(c)
	net._fix("s1", -1, "Undo")
	ok("a hit on a Stable character, undone: Stable", woke == "down" and Play.death_state(c) == "stable" and Play.has_condition(c, "Unconscious"), [woke, c.state])
	# A save for half: what's sent is what comes off.
	c = _hurt(net, 30, hero("Fighter"))
	var h := {"id": "h1", "from": "Dragon", "attack": "", "dmg": 28, "type": "fire", "save_ab": "dex", "dc": 5, "save_d": 20, "half": true}
	net.take_hit(h)
	var same := 0
	var u := {}
	for i in 20:
		u = Reactions.use(c, {"name": "Stone's Endurance", "kind": "feature", "effect": "reduce", "roll": "1d12"}, h)
		same += 1 if int(u.back) == int(u.how.off) and str(u.lines).contains("(of 14)") else 0
	net._fix("h1", int(u.back), "Stone's Endurance", u.how)
	ok("Stone's Endurance on 28 saved to 14: all it rolls comes off, said and done", int(h.taken) == 14 and same == 20 and _hp(c) == 16 + int(u.back), [h.taken, same, u, _hp(c)])
	await _clear()

func _hits_after(net) -> void:
	for x in [["20 and then", 20, 0], ["12 and then", 12, 1]]:
		var c := _hurt(net, 20, hero("Rogue"))
		_took(net, "a", 15)
		_took(net, "b", int(x[1]))
		net._fix("a", 8, "Uncanny Dodge", {"half": true})
		ok("20 HP, hit for 15 and %d, half the first off: %d" % [x[1], x[2]], _hp(c) == int(x[2]) and _lies(c) == (int(x[2]) == 0), [_hp(c), c.state])
		var e: Dictionary = net.log_entry("b")
		ok("…the second one's line says so", int(e.hp_was) == 13 and int(e.hp) == int(x[2]) and e.down == (int(x[2]) == 0), e)
		net._fix("b", 6, "Cutting Words", {"cut": 10})
		ok("…10 off the second after it: %d" % (13 - int(x[1]) + 10), _hp(c) == 13 - int(x[1]) + 10 and not _lies(c), [_hp(c), c.state])
		net._fix("a", -1, "Undo")
		ok("…and the first undone: %d" % (20 - int(x[1]) + 10), _hp(c) == 20 - int(x[1]) + 10, _hp(c))
	var c := _hurt(net, 20, hero("Rogue"))
	_took(net, "a", 15)
	_took(net, "b", 20)
	net._fix("a", -1, "Undo")
	ok("15 and 20 on 20 HP, the first undone: 0 still, and down", _hp(c) == 0 and Play.has_condition(c, "Unconscious"), c.state)
	net._fix("b", -1, "Undo")
	ok("…the second too: 20, on their feet", _hp(c) == 20 and not _lies(c), c.state)
	# Healed in between, and new temporary hit points.
	c = _hurt(net, 20, hero("Rogue"))
	_took(net, "a", 15)
	Play.heal(c, 8)
	Play.give_temp(c, 5)
	_took(net, "b", 12)
	net._fix("a", 8, "Uncanny Dodge", {"half": true})
	ok("healed 8 and given 5 in between: 13 + 8, less 7", _hp(c) == 14 and int(c.state.tempHp) == 0, c.state)
	# A hit while down.
	c = _hurt(net, 10, hero("Rogue"))
	_took(net, "a", 15)
	_took(net, "b", 5)
	var one := int(Play.death_saves(c).fail)
	net._fix("a", 8, "Uncanny Dodge", {"half": true})
	ok("down by the first, hit again: half the first off, and the second drops them: no failed death save", one == 1 and _hp(c) == 0 and int(Play.death_saves(c).fail) == 0 and int(net.log_entry("b").fails) == 0, [one, c.state])
	net._fix("b", 3, "Cutting Words", {"cut": 3})
	ok("…3 off the second: 1 HP, and up", _hp(c) == 1 and not _lies(c), c.state)
	# Damage of their own in between, on the sheet.
	c = _hurt(net, 20, hero("Rogue"))
	_took(net, "a", 15)
	Play.damage(c, 12)
	net.hurt_said({"id": "own", "dmg": 12, "taken": 12, "hp_lost": 5, "temp_lost": 0, "hp": 0, "hp_max": 40, "down": true})
	net._fix("a", -1, "Undo")
	ok("the sheet's own damage counts as a hit: 20 − 12", _hp(c) == 8 and not _lies(c), c.state)
	net._fix("own", -1, "Undo")
	ok("…and is undone as one", _hp(c) == 20, c.state)
	# Relentless Endurance.
	var orc := {"features": [{"name": "Relentless Endurance"}]}
	c = _hurt(net, 10, hero("Fighter", 5, [], "2024", orc))
	_took(net, "a", 12)
	_took(net, "b", 3)
	net._fix("a", 6, "Uncanny Dodge", {"half": true})
	ok("Relentless Endurance used on the first, not needed: 4 HP, less 3, and it's theirs again", _hp(c) == 1 and Play.zero_hp(c).fired == "Relentless Endurance", c.state)
	c = _hurt(net, 10, hero("Fighter", 5, [], "2024", orc.duplicate(true)))
	_took(net, "a", 12)
	_took(net, "b", 11)
	net._fix("a", -1, "Undo")
	ok("…needed on the second instead: 1 HP, and used", _hp(c) == 1 and not _lies(c) and Play.zero_hp(c).fired == "", c.state)
	# A maximum the second one lowered.
	c = _hurt(net, 40, hero("Rogue"))
	_took(net, "a", 5)
	_took(net, "b", 10, {"type": "necrotic", "drain": {"type": "Necrotic"}})
	net._fix("a", -1, "Undo")
	ok("the first undone, the second lowers the maximum: 30 of 30", _hp(c) == 30 and int(Rules.compute(c).hitPoints.max) == 30, c.state)

const WOLF := {"key": "wolf", "name": "Wolf", "temp": 0}

func _drop_back(net) -> void:
	for y in ["2014", "2024"]:
		var c := _hurt(net, 6, hero("Barbarian", 5, [], y, {"features": [{"name": "Rage"}]}))
		var rages := func() -> bool: return Reactions.Effects.is_on(c, "Rage")
		c.state["effects"] = ["Rage"]
		_took(net, "a", 16)
		var ended: bool = not rages.call()
		net._fix("a", 4, "Stone's Endurance", {"off": 8})
		ok("%s: raging on 6 HP, hit for 16, 8 of it off: 2 HP and raging" % y, ended and _hp(c) == 2 and rages.call() and not _lies(c), c.state)
		net._fix("a", -1, "Undo")
		ok("…all of it: 6, and raging", _hp(c) == 6 and rages.call(), c.state)
		_took(net, "b", 16)
		_took(net, "c", 11)
		net._fix("b", 5, "Stone's Endurance", {"off": 10})
		ok("…10 off, and a second one of 11: resisted now: 3 HP less 5, down, the Rage over", _hp(c) == 0 and not rages.call() and int(net._hits["c"].dmg) == 5, [c.state, net._hits])
		net._fix("c", 3, "Uncanny Dodge", {"half": true})
		ok("…half of the second: 1 HP and raging", _hp(c) == 1 and rages.call(), c.state)
		_took(net, "d", 16)
		Reactions.Effects.rest(c, false)
		net._fix("d", -1, "Undo")
		ok("…a rest since: the Rage stays over", _hp(c) == 1 and not rages.call(), c.state)
		# A fight's Rage, and the fight is over.
		c = _hurt(net, 6, hero("Barbarian", 5, [], y, {"features": [{"name": "Rage"}]}), {"effects": ["Rage"]})
		net.fight = fight3()
		net.fight.list[0].dev = net.my_id()
		_took(net, "e", 16)
		net.fight = {}
		net._fix("e", -1, "Undo")
		ok("…the fight over since: so is the Rage", _hp(c) == 6 and not Reactions.Effects.is_on(c, "Rage"), c.state)
		# Wild Shape.
		c = _hurt(net, 5, hero("Druid", 5, [], y), {"shape": WOLF.merged({"rules": y})})
		_took(net, "w", 8)
		ended = Play.shape(c).is_empty()
		net._fix("w", 4, "Uncanny Dodge", {"half": true})
		ok("%s: a wolf dropped to 0, half of it off: a wolf on 1 HP" % y, ended and _hp(c) == 1 and str(Play.shape(c).get("name", "")) == "Wolf" and not c.state.has("shapeEnded"), c.state)
	for back in [[7, 3], [-1, 10]]:
		var c := _hurt(net, 30, hero("Druid", 5, [], "2014"), {"tempHp": 10, "shape": {"key": "brown-bear", "name": "Brown Bear", "temp": 34, "rules": "2014"}})
		_took(net, "b", 14)
		var own := Play.shape(c).is_empty() and _hp(c) == 26
		net._fix("b", int(back[0]), "Uncanny Dodge", {"half": true})
		ok("2014: a bear on 10 HP hit for 14, %s: still a bear, on %d" % ["half off" if back[0] > 0 else "undone", back[1]], own and _hp(c) == 30 and int(c.state.tempHp) == int(back[1]) and str(Play.shape(c).get("name", "")) == "Brown Bear" and not c.state.has("shapeDropped"), c.state)
	await _clear()

func _slow_fall(net) -> void:
	for y in ["2014", "2024"]:
		var monk := {"features": [{"name": "Slow Fall"}]}
		var fell := func(dmg: int, lv := 5) -> Array:
			var c := _hurt(net, 35, hero("Monk", lv, [], y, monk.duplicate(true)))
			net.reaction_used = false
			var h := {"id": "f%d" % dmg, "from": "A fall", "attack": "", "dmg": dmg, "type": "bludgeoning", "fall": 60}
			net.take_hit(h)
			return [c, h]
		var x: Array = fell.call(20)
		await _frames()
		net._out.clear()
		ok("%s Slow Fall: offered on the fall's card" % y, _label("You could react") != null and await _tap("Slow Fall"))
		ok("…five times the monk level off, to the DM", _sent(net).contains("\"off\":25") and _sent(net).contains("\"back\":20"), _sent(net))
		net._fix("f20", 20, "Slow Fall", {"off": 25})
		ok("…none of it left: not Prone", _hp(x[0]) == 35 and not _lies(x[0]), x[0].state)
		await _clear()
		x = fell.call(30)
		net._fix("f30", 25, "Slow Fall", {"off": 25})
		ok("…5 left of 30: Prone", _hp(x[0]) == 30 and Play.has_condition(x[0], "Prone"), x[0].state)
		ok("…not for a hit, nor a fall that did nothing", not Reactions.for_hit(x[0], "bludgeoning", HIT).any(func(r): return r.name == "Slow Fall")
			and not Reactions.for_hit(x[0], "bludgeoning", x[1].merged({"taken": 0}, true)).any(func(r): return r.name == "Slow Fall"))
		await _clear()
	net.role = "host"
	net._dm = ""
	net._hits = {}

# The DM's card says which critical hits are a natural 20, and the line everyone gets says it too.
func _cut_roll(net) -> void:
	Image.create(400, 400, false, Image.FORMAT_RGB8).save_png(out.path_join("cr.png"))
	var gob := {"id": "g1", "name": "Goblin", "art": "goblin", "ed": "2014", "hp": 30, "hp_max": 30, "ac": 15, "target": "eri", "c": 11, "r": 10}
	net.ch = {"id": "dm", "kind": "dm", "identity": {"name": "DM"}, "maps": [{"map": out.path_join("cr.png"), "table": true, "grid": {"across": 40, "down": 40}, "tokens": [gob, {"id": "eri", "name": "Eri", "owner": "dev1", "target": "g1", "c": 10, "r": 10}]}]}
	net.dm = ""
	net.shared_file = "cr.png"
	net.fight = fight3()
	net.away = {"dev1": {"char": "Eri", "name": ""}}
	net.sheets["dev1"] = hero()
	Fight.set_cond(net.fight, "eri", "Unconscious", true)
	var mv = load("res://ui/map_view.gd").new().setup(net.ch, Themes.get_theme("obsidian"))
	root.add_child(mv)
	await _frames()
	var DmCard = load("res://ui/dm_card.gd")
	var bite := {"name": "Bite", "desc": "Melee Weapon Attack: +5 to hit, reach 5 ft., one target.", "hit": 5, "dmg": [{"dice": "1d8+3", "type": "piercing"}]}
	var got := {}
	for i in 600:
		var state: Dictionary = DmCard._state(mv, gob)
		DmCard._roll(load("res://core/monsters.gd").of(gob), bite, mv, state, gob)
		var send: Dictionary = state.get("send", {})
		if send.get("crit", false):
			got[send.nat20] = send.duplicate(true)
			if not str(send.rolls[0]).contains("natural 20") == send.nat20:
				got["wrong"] = send
		if got.size() > 1:
			break
	ok("a hit on one who's out is critical, a natural 20 or not, and the card knows which", got.has(true) and got.has(false) and not got.has("wrong"), got)
	var said := [true, false].map(func(k):
		var d := {"send": got[k].merged({"to": "Eri", "to_dev": "dev1", "to_id": "eri"}, true)}
		DmCard.send_parked(mv, gob, d)
		return net.log_entry(str(d.sent)).get("nat20"))
	ok("…so does the line everyone gets", said == [true, false], said)
	mv.queue_free()
	net.fight = {}
	net.sheets = {}
	net.away = {}
	await _clear()

# A phone's sheet as the host gets it: through JSON, all of it, then only what changed.
func _sheet_comes(net, c: Dictionary) -> void:
	net.peers[77] = {"state": "in", "device": "dev1", "char": "Eri", "name": "", "out": []}
	for m in [{"t": "sheet", "full": Net.sheet_of(c)}, {"t": "sheet", "set": {"hp": {"base": 41}}, "gone": []}]:
		net._host_message(77, JSON.parse_string(JSON.stringify(m)))
	net.peers.erase(77)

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
		net._tcp = StreamPeerTCP.new()
		net.status = "At Snag's table"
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
		# On its way back to the table: what's sent now would be lost.
		Play.set_inspiration(c, true)
		net._tcp = null
		net._out.clear()
		sh._give_insp()
		await _frames()
		tap(root.find_child("Insp_dev2", true, false))
		await _frames()
		ok("…not while the phone is away from the table: kept, and said", Play.inspiration(c) and net._out.is_empty() and _label("Not given") != null, _sent(net))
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
	net.map_in = false
	ok("the table's map put away: its light isn't asked about", Hide.gloom(self, c) == "")
	net.map_in = true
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
