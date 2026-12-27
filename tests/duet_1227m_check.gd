# Claude Duet's list of 2026-12-27, the monsters' part: stat blocks (a dragon's save, a pit fiend's mace, a half-dragon's
# claws, shapechangers' sizes, a vampire's attacks) and what their powers' words mean: a Swallow for the one in its grip,
# a dretch's cloud, a mouther's bite, a size that spares from Prone, a ghost's worse failure, all mummies' one immunity,
# and an aura's save with the creature's own traits. With tests/monster_saves_check.gd's table and helpers. The players'
# part: tests/duet_1227_check.gd. Through tests/all.sh (duet_1227m): it needs its own settings. -- OUT_DIR
extends "res://tests/duet_monsters_check.gd"

const TurnDueUi := preload("res://ui/turn_due.gd")
const OF_THESE := 42

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	out = args[0] if args.size() else "/tmp"
	net = Net.get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.save_cb = func(): pass
	_stat_blocks()
	_words_mean()
	_fits()
	await _swallow()
	await _mummies()
	await _aura()
	await _hurled()
	if ran != OF_THESE:
		print("FAIL %d checks ran, not %d: one crashed on the way (or OF_THESE is old)" % [ran, OF_THESE])
		failed += 1
	print("duet_1227m: %d failed" % failed)
	quit(1 if failed else 0)

static func mon(y: String, k: String) -> Dictionary:
	return _all_of(y).get(k, {})

func _stat_blocks() -> void:
	ok("14: 2024's young white dragon: INT saves at -2", Monsters.save_bonus(mon("2024", "young-white-dragon"), "int") == -2 and Monsters.save_bonus(mon("2024", "young-white-dragon"), "dex") > 0, mon("2024", "young-white-dragon").get("saves"))
	var mace: Array = act("2014", "pit-fiend", "Mace").get("dmg", [])
	ok("16: 2014's pit fiend: its mace's 6d6 fire", mace.size() == 2 and mace[1] == {"dice": "6d6", "type": "fire"}, mace)
	var claw: Array = act("2024", "half-dragon", "Claw").get("dmg", [])
	ok("17: 2024's half-dragon: 2d6 more on a claw, its type the DM's to say", claw.size() == 2 and str(claw[1].dice) == "2d6" and str(claw[1].type) == "", claw)
	ok("…said with no empty word", DmCard.types_said({"slashing": 6, "": 7}) == "slashing" and DmCard.types_said({"piercing": 6, "fire": 7}) == "piercing and fire")
	for k in ["vampire-vampire", "vampire-spawn"]:
		ok("18: 2014's %s: two attacks, one of which may be a bite" % k, Monsters.attacks_per_turn(mon("2014", k)) == 2, Monsters.attacks_per_turn(mon("2014", k)))
	ok("…others as they were: a marilith seven, a veteran's three, a bear's two", [["2014", "marilith"], ["2014", "brown-bear"], ["2014", "bandit-captain"]].map(func(x): return Monsters.attacks_per_turn(mon(x[0], x[1]))) == [7, 2, 3],
		[["2014", "marilith"], ["2014", "brown-bear"], ["2014", "bandit-captain"]].map(func(x): return Monsters.attacks_per_turn(mon(x[0], x[1]))))
	var sizes := {}
	for k in _all_of("2014"):
		if RegEx.create_from_string("^(were|vampire)").search(k) != null:
			sizes[k] = str(_all_of("2014")[k].get("size", ""))
	ok("21: 2014's shapechangers, each shape its own size", ["werebear-bear", "werebear-hybrid", "weretiger-tiger"].all(func(k): return sizes.get(k) == "Large") and sizes.get("vampire-bat") == "Tiny" and sizes.get("wererat-rat") == "Small"
		and ["werebear-human", "weretiger-human", "wererat-human", "wererat-hybrid", "werewolf-wolf"].all(func(k): return sizes.get(k) == "Medium"), sizes)

func _words_mean() -> void:
	var gh := MS.read(act("2014", "ghost", "Horrifying"))
	ok("15: a ghost, failed by 5 or more: the save again too", gh.get("again", false) == true and gh.get("five", {}).get("again", false) == true, gh)
	var med := MS.read(act("2014", "medusa", "Petrifying"))
	ok("…a medusa's stone at once isn't saved again", med.is_empty() or not med.get("five", {}).has("again"), med)
	for x in [["purple-worm", "Swallow"], ["remorhaz", "Swallow"], ["tarrasque", "Swallow"], ["kraken", "Swallow"]]:
		var a := act("2024", x[0], x[1])
		ok("19: 2024's %s: its Swallow is for the one it's grappling" % x[0], not a.is_empty() and MS.where(a).get("kind", "") == "one" and MS.where(a).get("held", false) == true, MS.where(a))
	ok("…2014's giant toad needs no save, a behir's breath is still a line", MS.where(act("2024", "behir", "Lightning")).get("kind") == "line")
	var gm := MS.put(act("2024", "gibbering-mouther", "Bite"))
	ok("20: 2024's gibbering mouther's bite: Prone, a Medium or smaller one", gm.get("conds") == ["Prone"] and gm.get("size") == "Medium", gm)
	ok("24: 2014's dretch's cloud: 10 ft round it", MS.where(act("2014", "dretch", "Fetid")) == {"kind": "near", "feet": 10}, MS.where(act("2014", "dretch", "Fetid")))
	ok("…2024's the same", MS.where(act("2024", "dretch", "Fetid")).get("kind") == "near", MS.where(act("2024", "dretch", "Fetid")))
	ok("22: 2014's mummies: safe from all of them, but a lord's only from a lord", MS.read(act("2014", "mummy", "Dreadful")).get("safe_all") == ["mummy"] and MS.read(act("2014", "mummy-lord", "Dreadful")).get("safe_all") == ["mummy", "mummy lord"],
		[MS.read(act("2014", "mummy", "Dreadful")), MS.read(act("2014", "mummy-lord", "Dreadful"))])
	ok("…a dragon's only from that dragon's", MS.read(act("2014", "adult-red-dragon", "Frightful")).get("safe", false) and not MS.read(act("2014", "adult-red-dragon", "Frightful")).has("safe_all"))

# 23: "If the target is a Medium or smaller creature, it has the Prone condition": the damage for any.
func _fits() -> void:
	var bash := MS.read(act("2024", "gladiator", "Shield Bash"))
	var rock := MS.read(act("2024", "giant-ape", "Boulder"))
	ok("23: a gladiator's Shield Bash: Prone, a Medium or smaller one", bash.get("conds") == ["Prone"] and bash.get("fits") == "Medium", bash)
	ok("…a giant ape's Boulder: a Large or smaller one", rock.get("conds") == ["Prone"] and rock.get("fits") == "Large", rock)
	var small := cleric(5, "2024")
	small.identity["size"] = "Medium"
	var big := cleric(5, "2024")
	big.identity["size"] = "Medium"
	big.state["shape"] = {"key": "brown-bear", "name": "Brown Bear"}
	ok("…a Medium cleric: knocked down", MS.fit(bash, small).get("conds") == ["Prone"])
	ok("…a brown bear: hurt, still up; by the boulder, down", MS.fit(bash, big).get("conds") == [] and MS.fit(bash, big).get("half") == bash.half and int(MS.fit(bash, big).dc) == int(bash.dc) and MS.fit(rock, big).get("conds") == ["Prone"], MS.fit(bash, big))
	ok("…and it isn't spared the save", MS.spared(bash, big) == "")
	ok("…nor is one whose sheet the DM hasn't got", MS.fit(bash, {}).get("conds") == ["Prone"])

func _use(id: String, name: String) -> Array:
	var tk: Dictionary = _t(id)
	var st := Monsters.of(tk)
	var acts := DmCard._acts(st)
	var i := acts.find_custom(func(a): return str(a.name).begins_with(name))
	var state := DmCard._state(mv, tk)
	state.merge({"target": "Eri", "target_dev": "dev1"}, true)
	state.lines = DmCard._roll(st, acts[i], mv, state, tk)
	return Power.who(mv, tk, state.send, net) if state.get("send") is Dictionary else []

# Three players near a purple worm that's holding one of them.
func _swallow() -> void:
	var near := [{"id": "holt", "name": "Holt", "art": "", "owner": "dev2", "c": 13, "r": 10}, {"id": "mira", "name": "Mira", "art": "", "owner": "dev3", "c": 13, "r": 12}]
	await _foes_on([tok("pw", "Worm", "purple-worm", 14, 10, {"target": "eri"})] + near, "2024")
	for x in [["holt", "dev2"], ["mira", "dev3"]]:
		Fight.entry(net.fight, x[0])["dev"] = x[1]
		net.sheets[x[1]] = cleric(5, "2024")
		net.away[x[1]] = {"char": x[0].capitalize(), "name": "", "until": Time.get_ticks_msec() + 600000}
	var who := func() -> Array: return _use("pw", "Swallow").filter(func(x): return x.on).map(func(x): return x.id)
	net.fight_op({"op": "cond", "id": "holt", "n": "Grappled", "on": true, "left": -1, "who": "pw"})
	ok("19: a worm holding Holt: its Swallow asks Holt alone", who.call() == ["holt"], [_use("pw", "Swallow"), Fight.entry(net.fight, "holt")])
	ok("…the others say why", _use("pw", "Swallow").filter(func(x): return not x.on).all(func(x): return x.why == "not in its grip"), _use("pw", "Swallow"))
	net.fight_op({"op": "cond", "id": "holt", "n": "Grappled", "on": false})
	ok("…holding nobody by the app: the one it's going for, at most", who.call().size() <= 1 and not "mira" in who.call(), who.call())
	# Those that do damage on the failed save go by the card's own Send: at the one held too (the review, 2026-12-27).
	for x in [["kraken", "Swallow"], ["glabrezu", "Pummel"]]:
		await _foes_on([tok("kr", "Beast", x[0], 14, 10, {"ed": "2024", "target": "eri"})] + near, "2024")
		for y in [["holt", "dev2"], ["mira", "dev3"]]:
			Fight.entry(net.fight, y[0])["dev"] = y[1]
			net.sheets[y[1]] = cleric(5, "2024")
			net.away[y[1]] = {"char": y[0].capitalize(), "name": "", "until": Time.get_ticks_msec() + 600000}
		_use("kr", x[1])
		var sent: Dictionary = DmCard._state(mv, _t("kr")).send
		ok("19: 2024's %s, %s, holding nobody: at the one it's aimed at" % x, int(sent.dmg) > 0 and [sent.to, sent.to_dev, sent.to_id] == ["Eri", "dev1", "eri"], sent)
		net.fight_op({"op": "cond", "id": "holt", "n": "Grappled", "on": true, "left": -1, "who": "kr"})
		_use("kr", x[1])
		sent = DmCard._state(mv, _t("kr")).send
		ok("…holding Holt: at him, though it's aimed at Eri", [sent.to, sent.to_dev, sent.to_id] == ["Holt", "dev2", "holt"], sent)

# 22: a save made against one mummy counts against another, and a mummy lord's against both kinds; a dragon's, its own.
func _mummies() -> void:
	await _foes_on([tok("m1", "Mummy", "mummy", 11, 10, {"ed": "2014", "target": "eri"}), tok("m2", "Mummy 2", "mummy", 9, 10, {"ed": "2014", "target": "eri"}), tok("ml", "Lord", "mummy-lord", 10, 9, {"ed": "2014", "target": "eri"}),
		tok("d1", "Ash", "adult-red-dragon", 14, 10, {"ed": "2014", "target": "eri"}), tok("d2", "Cinder", "adult-red-dragon", 6, 10, {"ed": "2014", "target": "eri"})])
	var on := func(id: String, n: String) -> bool:
		var l: Array = _use(id, n).filter(func(x): return x.id == "eri")
		return l.size() == 1 and l[0].on
	ok("22: two mummies, a lord, two dragons: Eri is asked by each", on.call("m1", "Dreadful") and on.call("m2", "Dreadful") and on.call("ml", "Dreadful") and on.call("d1", "Frightful") and on.call("d2", "Frightful"))
	net.log_put({"id": "s1", "k": "hit", "from": "Mummy", "from_id": "m1", "to": "Eri", "to_dev": "dev1", "attack": "Dreadful Glare", "saved": true, "taken": 0, "at": Time.get_unix_time_from_system()})
	net.log_put({"id": "s2", "k": "hit", "from": "Ash", "from_id": "d1", "to": "Eri", "to_dev": "dev1", "attack": "Frightful Presence", "saved": true, "taken": 0, "at": Time.get_unix_time_from_system()})
	ok("…saved from one mummy: safe from the other (\"but not mummy lords\")", not on.call("m1", "Dreadful") and not on.call("m2", "Dreadful") and on.call("ml", "Dreadful"))
	ok("…saved from one dragon: not from the other", not on.call("d1", "Frightful") and on.call("d2", "Frightful"))
	net.combat_log = [{"id": "s3", "k": "hit", "from": "Lord", "from_id": "ml", "to": "Eri", "to_dev": "dev1", "attack": "Dreadful Glare", "saved": true, "taken": 0, "at": Time.get_unix_time_from_system()}]
	ok("…saved from the lord: safe from it and from both mummies", not on.call("ml", "Dreadful") and not on.call("m1", "Dreadful") and not on.call("m2", "Dreadful"))

# 4: an aura's save as a turn starts: Brave, Magic Resistance.
func _aura() -> void:
	await _foes_on([tok("h", "Hag", "sea-hag", 11, 10, {"ed": "2014"}), tok("gl", "Gladiator", "gladiator", 12, 10, {"ed": "2014"}), tok("gd", "Guard", "guard", 12, 11, {"ed": "2014"})])
	var hag: Dictionary = MS.near_start(mon("2014", "sea-hag"))[0].merged({"from_id": "h", "from": "Hag"})
	var rec := MS.read(hag)
	ok("4: a sea hag's look: Frightened", rec.get("conds") == ["Frightened"], rec)
	var tries := 400
	var saves := func(id: String, n: String) -> int:
		var made := 0
		seed(9)
		for i in tries:
			var s: String = TurnDueUi._burst_on(net, {"id": id, "name": n}, hag, {"total": 0, "parts": []}, rec, {"t": "", "hits": [], "toks": []}, 0, "u%d" % i)
			made += int(s.contains(" saves"))
			Fight.set_cond(net.fight, id, "Frightened", false)
		return made
	# DC 11 with +1: 55% on one die, 80% on the better of two.
	for x in [["gl", "Gladiator", true], ["gd", "Guard", false]]:
		var b := Monsters.save_bonus(mon("2014", Monsters.of(_t(x[0])).get("key", "gladiator" if x[0] == "gl" else "guard")), "wis")
		var one := clampf((21.0 - (int(hag.dc) - b)) / 20.0, 0.0, 1.0)
		var want := (1.0 - (1.0 - one) * (1.0 - one)) if x[2] else one
		var got: int = saves.call(x[0], x[1])
		ok("…%s: %s" % [x[1], "Brave, advantage" if x[2] else "a plain save"], absf(got / float(tries) - want) < 0.08, [got, one, want])

# 9: the mark goes from the DM's card to the player's phone with the hit (what the phone does with it: the players' part).
func _hurled() -> void:
	for x in [["barbed-devil", "Hurl Flame", true], ["bandit", "Light Crossbow", false]]:
		await _foes_on([tok("f", "Foe", x[0], 14, 10, {"ed": "2014", "target": "eri"})])
		var send := {}
		for i in 60:  # (till one hits)
			_use("f", x[1])
			send = DmCard._state(mv, _t("f")).get("send", {})
			if int(send.get("dmg", 0)) > 0 and send.get("miss", false) != true:
				break
		var row: Control = DmCard._send_row(mv, _t("f"), DmCard._state(mv, _t("f")))
		root.add_child(row)
		net.role = "guest"  # (the DM's device at another's table: what it sends is seen on its way out)
		net._dm = net.device_id()
		net._out.clear()
		for l in row.find_children("*", "Label", true, false):
			if str(l.text).begins_with("Send "):
				_press(row, l.text)
				break
		await _frames()
		row.queue_free()
		var got: Array = sent(net).filter(func(m): return m.get("t") == "relay" and m.m.get("t") == "hit").map(func(m): return m.m.h)
		ok("9: a %s's %s: %s" % [x[0], x[1], "a spell's attack, the phone is told" if x[2] else "a weapon's"], send.get("spell_hit") == x[2] and got.size() == 1 and got[0].get("spell_hit") == x[2], [send, got])
