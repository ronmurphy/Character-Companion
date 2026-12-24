# Rewards after a fight (core/rewards.gd, core/table_net.gd, ui/rewards_log.gd, ui/reward_card.gd).
#   unit: the sums (who did the most damage, the ways to share XP, coins split, loot typed).
#   host + guest, two devices on one computer: the host is the DM, the guest a player in the fight.
#     The fight ends → the DM's record (beaten foes ticked, the player's damage from the history);
#     the DM's drawer: Most damage, loot typed in, Give out → on the player's sheet (XP, coins,
#     the item in Gear) and the Spoils card; a second Give out does nothing; a player who isn't
#     connected gets theirs when they're back. Taking it back (D of mockups/shots/app/rewards-undo-
#     options.png): the "Given out" message's Undo → it all comes back off their sheet and a card
#     says so; given out again, it comes again; Take back in the Rewards list (a question first) →
#     off again; one taken back while it waits for a player who's away never arrives.
#   godot --headless --path app -s res://tests/rewards_check.gd -- unit
#   CC_TABLE_PORTS=810 CC_TABLE_CFG=/tmp/x/h.cfg CC_TABLE_ID=aaaa godot --headless --path app -s res://tests/rewards_check.gd -- host /tmp/x &
#   CC_TABLE_PORTS=810 CC_TABLE_ASK=127.0.0.1 CC_TABLE_CFG=/tmp/x/g.cfg CC_TABLE_ID=bbbb godot --headless --path app -s res://tests/rewards_check.gd -- guest /tmp/x
extends SceneTree

const Net := preload("res://core/table_net.gd")
const Rewards := preload("res://core/rewards.gd")
const Card := preload("res://ui/reward_card.gd")

var _fails := 0

func _initialize() -> void:
	_run.call_deferred()

func ok(what: String, good: bool, got = "") -> void:
	print(("PASS " if good else "FAIL ") + what + ("" if good else "  got: " + str(got)))
	if not good:
		_fails += 1

func _wait(cond: Callable, ms: int) -> bool:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < ms:
		if cond.call():
			return true
		await process_frame
	return cond.call()

func _tap(c: Control) -> void:
	for down in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = down
		ev.global_position = c.get_global_rect().get_center()
		c.gui_input.emit(ev)

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args[0] == "unit":
		_unit()
	else:
		if OS.get_environment("CC_TABLE_PORTS") == "":
			print("FAIL set CC_TABLE_PORTS=810, so this test can't join a real table")
			quit(1)
			return
		root.size = Vector2i(1200, 800)
		var net = Net.get_net(self)
		if args[0] == "host":
			await _host(net, args[1])
		else:
			await _guest(net)
	quit(1 if _fails else 0)

func _fight() -> Dictionary:
	return {"on": true, "id": "f1", "at": 100.0, "round": 3, "cur": "", "list": [
		{"id": "p1", "dev": "bbbb", "name": "Kheldar"}, {"id": "p2", "dev": "cccc", "name": "Eri"},
		{"id": "g1", "dev": "", "name": "Goblin 1", "art": "goblin"}, {"id": "g2", "dev": "", "name": "Goblin 2", "art": "goblin"},
		{"id": "o1", "dev": "", "name": "Orc", "art": "orc"}]}

func _unit() -> void:
	var toks := [{"id": "g1", "hp": 0}, {"id": "g2", "hp": 0}, {"id": "o1", "hp": 5}]
	var log_ := [
		{"k": "hit", "by_dev": "bbbb", "to_id": "g1", "taken": 7, "at": 120.0},
		{"k": "hit", "from": "Fire Bolt (Eri)", "to": "Goblin 2", "taken": 5, "at": 130.0},  # an older line: by name
		{"k": "hit", "by_dev": "cccc", "to_id": "g2", "taken": 2, "at": 131.0},
		{"k": "hit", "by_dev": "bbbb", "to_id": "g2", "taken": 3, "at": 132.0},
		{"k": "hit", "by_dev": "bbbb", "to_id": "g1", "taken": 9, "at": 50.0},  # before the fight
		{"k": "hit", "by_dev": "cccc", "to_id": "g1", "taken": 9, "at": 140.0, "undone": true},
		{"k": "hit", "by_dev": "cccc", "to_id": "o1", "taken": 6, "at": 141.0},
		{"k": "hit", "by_dev": "bbbb", "to_id": "o1", "taken": 6, "at": 142.0}]
	var r: Dictionary = Rewards.from_fight(_fight(), log_, toks, 200.0)
	ok("the players in the fight get it; the foes listed, down ones ticked", r.who.map(func(w): return w.dev) == ["bbbb", "cccc"]
		and r.foes.map(func(f): return [f.id, f.on, f.xp]) == [["g1", true, 50], ["g2", true, 50], ["o1", false, 100]], [r.who, r.foes])
	ok("damage from the history since the fight began (old lines by name; undone and earlier ones left out)",
		r.foes[0].dmg == {"bbbb": 7} and r.foes[1].dmg == {"cccc": 7, "bbbb": 3} and r.foes[2].dmg == {"cccc": 6, "bbbb": 6}, r.foes.map(func(f): return f.dmg))
	ok("split equally: 100 XP between 2", Rewards.shares(r) == {"bbbb": 50, "cccc": 50}, Rewards.shares(r))
	var empty: Dictionary = Rewards.from_fight(_fight(), [], [{"id": "g1", "hp": 7}, {"id": "g2", "hp": 7}, {"id": "o1", "hp": 15}], 200.0)
	ok("a fight with nothing beaten or hurt isn't worth a record; one with either is",
		[Rewards.worth_keeping(empty), Rewards.worth_keeping(r)] == [false, true], [empty.foes])
	r.way = "most"
	ok("most damage: each goblin to whoever hurt it most", Rewards.shares(r) == {"bbbb": 50, "cccc": 50}, Rewards.shares(r))
	r.foes[2].on = true  # the orc surrendered: the DM ticks it; a tie, split
	r.extra.append({"what": "the bridge", "xp": 31})
	ok("a tie is split; XP for something else is split equally (the odd one to the first)", Rewards.shares(r) == {"bbbb": 116, "cccc": 115}, Rewards.shares(r))
	r.way = "milestone"
	ok("milestone: no XP", Rewards.shares(r) == {"bbbb": 0, "cccc": 0}, Rewards.shares(r))
	r.way = "split"
	r.who[1].on = false
	ok("a player left out gets nothing; the rest gets it all", Rewards.shares(r) == {"bbbb": 231}, Rewards.shares(r))
	ok("coins split, the rest changed down (12 gp 7 sp between 3)", Rewards.split_coins({"gp": 12, "sp": 7}, 3) == [{"gp": 4, "sp": 2, "cp": 4}, {"gp": 4, "sp": 2, "cp": 3}, {"gp": 4, "sp": 2, "cp": 3}],
		Rewards.split_coins({"gp": 12, "sp": 7}, 3))
	ok("1 gp between 2: 5 sp each (silver, not electrum)", Rewards.split_coins({"gp": 1}, 2) == [{"sp": 5}, {"sp": 5}], Rewards.split_coins({"gp": 1}, 2))
	var l: Array = Rewards.parse_loot("12 gp, Greataxe, 2 Potion of Healing,  7 SP ")
	ok("loot typed: coins, an item, a number of items", l.size() == 4 and l[0].coins == {"gp": 12} and l[1].what == "Greataxe" and l[2].what == "Potion of Healing" and l[2].qty == 2 and l[3].coins == {"sp": 7}, l)
	r.who[1].on = true
	r.loot = Rewards.parse_loot("12 gp, Greataxe, 2 Potion of Healing")
	r.loot[2].to = "cccc"
	var p: Dictionary = Rewards.parts(r)
	ok("each one's part: coins split, the item to the first unless given to someone",
		p.bbbb.coins == {"gp": 6} and p.cccc.coins == {"gp": 6} and p.bbbb.items == [{"name": "Greataxe", "qty": 1}] and p.cccc.items == [{"name": "Potion of Healing", "qty": 2}], p)
	ok("levels by XP", Rewards.level_for(6933) == 5 and Rewards.next_xp(5) == 14000 and Rewards.level_for(14000) == 6 and Rewards.next_xp(20) == 0)

func _host(net, dir: String) -> void:
	var img := Image.create(64, 64, false, Image.FORMAT_RGB8)
	img.save_png(dir.path_join("m.png"))
	var rec := {"map": dir.path_join("m.png"), "grid": {"across": 8, "down": 8}, "tokens": [
		{"id": "p1", "name": "Old Snag", "owner": "bbbb", "c": 1, "r": 1},
		{"id": "g1", "name": "Goblin 1", "art": "goblin", "c": 2, "r": 1, "hp": 7, "hp_max": 7},
		{"id": "g2", "name": "Goblin 2", "art": "goblin", "c": 3, "r": 1, "hp": 7, "hp_max": 7}]}
	var dm := {"id": "dm", "kind": "dm", "identity": {"name": "Dungeon Master"}, "maps": [rec], "state": {}}
	print("host: ", net.host(dm, func(): pass))  # never saved: nothing written outside the test
	net.shared_file = "m.png"
	var t0 := Time.get_ticks_msec()
	var step := 0
	var mv: Control = null
	var banner: Control = load("res://ui/table_banner.gd").new()
	root.add_child(banner)
	var rid := ""
	while Time.get_ticks_msec() - t0 < 90000 and step < 9:
		await process_frame
		for w in net.waiting():
			net.let_in(w.id, true)
		match step:
			0:
				if net.peers.values().any(func(pp): return str(pp.device) == "bbbb" and pp.state == "in"):
					step = 1
					net.fight_op({"op": "start"})
					await _wait(func(): return false, 300)
					# Old Snag hits both goblins (the DM's damage card's lines), and one goes down.
					net.log_put({"k": "hit", "from": "Longsword (Old Snag)", "to": "Goblin 1", "by_dev": "bbbb", "to_id": "g1", "taken": 7, "monster": true, "at": Time.get_unix_time_from_system()})
					net.hurt_token("g1", 7, "Longsword (Old Snag)", "slashing", "x1")
					net.log_put({"k": "hit", "from": "Longsword (Old Snag)", "to": "Goblin 2", "by_dev": "bbbb", "to_id": "g2", "taken": 3, "monster": true, "at": Time.get_unix_time_from_system()})
					mv = load("res://ui/map_view.gd").new().setup(dm, load("res://ui/themes.gd").get_theme("obsidian"))
					root.add_child(mv)
					await process_frame
					net.fight_op({"op": "end"})
					await process_frame
					var list: Array = net.rewards_open()
					ok("the fight ends: a record for the DM, the player in it, Goblin 1 ticked, Goblin 2 not", list.size() == 1
						and list[0].who.map(func(w): return w.dev) == ["bbbb"] and list[0].foes.map(func(f): return [f.name, f.on]) == [["Goblin 1", true], ["Goblin 2", false]], list)
					ok("the player's damage counted to each", list.size() == 1 and list[0].foes[0].dmg == {"bbbb": 7} and list[0].foes[1].dmg == {"bbbb": 3}, list)
					await _wait(func(): return mv.get_node_or_null("RewardsLog") != null, 2000)
					var drawer: Node = mv.get_node_or_null("RewardsLog")
					ok("the drawer opens by itself", drawer != null)
					if drawer == null:
						return
					await process_frame
					_tap(drawer.find_child("Fate_g2_surrendered", true, false))  # it stood at the end, and surrendered
					await process_frame
					_tap(mv.get_node("RewardsLog").find_child("Way_most", true, false))
					await process_frame
					drawer = mv.get_node("RewardsLog")
					var le: LineEdit = drawer.find_child("LootField", true, false)
					le.text = "12 gp, 2 Potion of Healing, Ring of Resistance"
					_tap(drawer.find_child("LootAdd", true, false))
					await process_frame
					var r: Dictionary = net.rewards_open()[0]
					# A Ring of Resistance's type is the DM's pick (the user, 2026-12-13): chips under it.
					var fire: Node = mv.get_node("RewardsLog").find_child("Type_Fire", true, false)
					ok("the ring's type chips (and Roll d10)", fire != null and mv.get_node("RewardsLog").find_child("TypeRoll", true, false) != null)
					_tap(fire)
					await process_frame
					ok("picked: Ring of Resistance (Fire), no chips now", str(r.loot[2].what) == "Ring of Resistance (Fire)" and mv.get_node("RewardsLog").find_child("Type_Fire", true, false) == null, r.loot)
					r.loot.pop_back()
					net.reward_changed()
					await process_frame
					ok("ticked, most damage, loot typed in (the item to the only player)", r.foes[1].on and r.way == "most" and r.loot.size() == 2 and str(r.loot[1].to) == "bbbb", r)
					ok("the bar shows Rewards · 1", mv.find_children("*", "Label", true, false).any(func(x): return x.text == "Rewards · 1"))
					# The goblins' Scimitar and Shortbow are in the loot claim (tests/loot_check.gd): unticked
					# here, so this is Give out with no claim.
					ok("the loot claim has what Goblin 1 carried", r.get("pool", []).map(func(e): return e.name) == ["Leather Armor", "Shield", "Scimitar", "Shortbow"], r.get("pool"))
					for e in r.get("pool", []):
						e.on = false
					net.reward_changed()
					await process_frame
					_tap(mv.get_node("RewardsLog").find_child("GiveOut", true, false))
					await process_frame
					ok("given out: nothing waiting, the drawer shut", net.rewards_open().is_empty() and mv.get_node_or_null("RewardsLog") == null, net.rewards_open())
					ok("a second Give out does nothing", not net.give_reward(str(r.id)))
					ok("the history says so", net.combat_log.any(func(e): return str(e.get("text", "")) == "Rewards given out: Old Snag 100 XP."), net.combat_log.map(func(e): return e.get("text", "")))
					rid = str(r.id)
					await _wait(func(): return false, 100)
					ok("the message has Undo", str(net.alert.get("kind", "")) == "rewards" and str(net.alert.get("reward", "")) == rid and banner.find_child("RewardsUndo", true, false) != null, net.alert)
					ok("Rewards stays in the bar (Take back is there tonight)", mv.find_children("*", "Label", true, false).any(func(x): return x.text == "Rewards"))
					step = 3
			3:
				if net.combat_log.any(func(e): return str(e.get("text", "")) == "got 1"):
					step = 4
					_tap(banner.find_child("RewardsUndo", true, false))
					await process_frame
					ok("Undo: the record is open again, and the drawer opens on it", net.rewards_open().size() == 1 and mv.get_node_or_null("RewardsLog") != null, net.rewards_open())
					ok("the history says so", net.combat_log.any(func(e): return str(e.get("text", "")).begins_with("Rewards taken back from Old Snag")), net.combat_log.map(func(e): return e.get("text", "")))
					await _wait(func(): return false, 100)
					ok("the message: taken back", str(net.alert.get("text", "")).begins_with("Taken back from Old Snag."), net.alert)
					_tap(mv.get_node("RewardsLog").find_child("GiveOut", true, false))  # fixed: given out again
					await process_frame
					ok("given out again", net.rewards_open().is_empty())
			4:
				if net.combat_log.any(func(e): return str(e.get("text", "")) == "got 2"):
					step = 1
					load("res://ui/rewards_log.gd").toggle(mv)
					await process_frame
					var dr: Node = mv.get_node_or_null("RewardsLog")
					var labels: Array = dr.find_children("*", "Label", true, false).map(func(x): return x.text) if dr else []
					ok("the Rewards list: given out tonight, with what it gave", "GIVEN OUT TONIGHT" in labels and labels.any(func(x): return str(x).begins_with("Old Snag 100 XP · 12 gp · 2 × Potion of Healing")), labels)
					_tap(dr.find_child("TakeBack", true, false) if dr else null)
					await process_frame
					dr = mv.get_node_or_null("RewardsLog")
					ok("Take back asks first", dr != null and dr.find_child("TakeBackYes", true, false) != null and net.rewards_open().is_empty())
					_tap(dr.find_child("TakeBackYes", true, false) if dr else null)
					await process_frame
					ok("taken back: open again", net.rewards_open().size() == 1 and net.rewards_given().is_empty())
					net.rewards().clear()  # thrown away
					net.reward_changed()
			1:
				if not net.peers.values().any(func(pp): return str(pp.device) == "bbbb" and pp.state == "in") and net.rewards_open().is_empty():
					step = 2  # the player went: a reward for them now waits
					var r2: Dictionary = Rewards.from_fight({"id": "f2", "at": 0.0, "list": [{"id": "p1", "dev": "bbbb", "name": "Old Snag"}, {"id": "g9", "dev": "", "name": "Wolf", "art": "wolf"}]}, [], [], Time.get_unix_time_from_system())
					r2.foes[0].on = true
					net.rewards().append(r2)
					ok("a reward for a player who isn't connected waits", net.give_reward(str(r2.id)) and net._note_wait.get("bbbb", []).size() == 1, net._note_wait)
					var r3: Dictionary = Rewards.from_fight({"id": "f3", "at": 0.0, "list": [{"id": "p1", "dev": "bbbb", "name": "Old Snag"}, {"id": "g8", "dev": "", "name": "Wolf", "art": "wolf"}]}, [], [], Time.get_unix_time_from_system())
					r3.foes[0].on = true
					net.rewards().append(r3)
					net.give_reward(str(r3.id))
					ok("taken back while it waits: it never goes", net._note_wait.get("bbbb", []).size() == 2 and net.take_back_reward(str(r3.id)) and net._note_wait.get("bbbb", []).size() == 1, net._note_wait)
			2:
				if net.combat_log.any(func(e): return str(e.get("text", "")) == "done"):
					step = 9
	ok("the host saw every step", step == 9, step)

func _guest(net) -> void:
	var gch := {"id": "g1", "identity": {"name": "Old Snag", "xp": 6500}, "classes": [{"name": "Fighter", "level": 5}], "maps": [],
		"currency": {"gp": 3}, "items": [{"id": "own-1", "name": "Potion of Healing", "quantity": 1}], "meta": {"source": "dndbeyond"}}
	net.look(gch, func(): pass)
	ok("finds the table", await _wait(func(): return net.found.size() > 0, 8000), net.found)
	if net.found.is_empty():
		return
	var t: Dictionary = net.found.values()[0]
	net.join(t.ip, t.port)
	ok("let in", await _wait(func(): return net.status.begins_with("At "), 8000), net.status)
	ok("the Spoils card comes", await _wait(func(): return Card.showing(self) != null, 20000))
	var v: Control = Card.showing(self)
	ok("XP onto the sheet: 6500 + 100", int(gch.identity.xp) == 6600, gch.identity)
	ok("coins: 3 + 12 gp", int(gch.currency.get("gp", 0)) == 15, gch.currency)
	var pot: Array = gch.items.filter(func(i): return str(i.get("name", "")) == "Potion of Healing")
	ok("2 Potions of Healing more, on the one they had (3, one line)", pot.size() == 1 and int(pot[0].get("quantity", 0)) == 3, gch.items)
	var texts: Array = v.find_children("*", "Label", true, false).map(func(x): return x.text) if v else []
	ok("the card: +100 XP, the way to level 6, the coins, the potions", "+100 XP" in texts and "6,600 of 14,000 XP to level 6" in texts and "12 gp" in texts and "2 × Potion of Healing" in texts, texts)
	if v != null:
		_tap(v.find_child("OnMySheet", true, false))
	ok("On my sheet closes it", await _wait(func(): return Card.showing(self) == null, 2000))
	# The same reward again (a resend): nothing twice.
	net._reward_in({"id": str(gch.state.rewards_got[0]), "xp": 100})
	ok("a reward that came already isn't added twice", int(gch.identity.xp) == 6600, gch.identity)
	# The DM's Undo on the "Given out" message: it comes back off, and a card says so.
	net.log_put({"k": "fight", "text": "got 1"})
	ok("the DM's Undo: the XP comes back off", await _wait(func(): return int(gch.identity.xp) == 6500, 15000), gch.identity)
	var pot2: Array = gch.items.filter(func(i): return str(i.get("name", "")) == "Potion of Healing")
	ok("the coins and the potions too", int(gch.currency.get("gp", 0)) == 3 and pot2.size() == 1 and int(pot2[0].quantity) == 1, [gch.currency, gch.items])
	var said: Array = root.find_children("*", "Label", true, false).map(func(x): return x.text).filter(func(x): return str(x).begins_with("The DM took back"))
	ok("a card says so", said == ["The DM took back the spoils: −100 XP, 12 gp, 2 × Potion of Healing."], said)
	ok("given out again: it comes again", await _wait(func(): return int(gch.identity.xp) == 6600, 15000), gch.identity)
	await _wait(func(): return Card.showing(self) != null, 3000)
	if Card.showing(self) != null:
		_tap(Card.showing(self).find_child("OnMySheet", true, false))
	await _wait(func(): return Card.showing(self) == null, 2000)
	gch.currency["gp"] = 10  # they spent 5 of the 12 gp meanwhile
	net.log_put({"k": "fight", "text": "got 2"})
	ok("Take back in the DM's list: off again, the coins they have", await _wait(func(): return int(gch.identity.xp) == 6500 and int(gch.currency.get("gp", 0)) == 0, 15000), [gch.identity, gch.currency])
	ok("the history says what was already spent", net.combat_log.any(func(e): return str(e.get("text", "")) == "Old Snag had already used some of it: 2 gp."), net.combat_log.map(func(e): return e.get("text", "")))
	# Away for a moment: a reward comes meanwhile, and arrives when we're back.
	net.stop()
	await _wait(func(): return false, 2500)
	net.look(gch, func(): pass)
	await _wait(func(): return net.found.size() > 0, 8000)
	if net.found.size():
		t = net.found.values()[0]
		net.join(t.ip, t.port)
	ok("back at the table", await _wait(func(): return net.status.begins_with("At "), 8000), net.status)
	ok("the reward that came while away arrives: 50 XP more (not the one taken back)", await _wait(func(): return int(gch.identity.xp) == 6550, 15000), gch.identity)
	await _wait(func(): return false, 1500)
	ok("and only that one", int(gch.identity.xp) == 6550, gch.identity)
	await _wait(func(): return Card.showing(self) != null, 3000)
	var v2: Control = Card.showing(self)
	var texts2: Array = v2.find_children("*", "Label", true, false).map(func(x): return x.text) if v2 else []
	ok("its card", "+50 XP" in texts2, texts2)
	net.log_put({"k": "fight", "text": "done"})
	await _wait(func(): return false, 1000)
