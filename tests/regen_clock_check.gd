# Regeneration by the DM's game clock and on rests (SRD 5.1 pages 227, 237; SRD 5.2.1 pages 228, 238):
# Ioun Stone (Regeneration), 15 hit points an hour; Ring of Regeneration, 1d6 hit points each 10 minutes.
# Through tests/all.sh (regen_clock): its own settings. -- OUT_DIR
extends "res://tests/item_powers_check.gd"

const ALL_REGEN := 38

func _run() -> void:
	var net = Net.get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.save_cb = func(): pass
	var im := Image.create(400, 400, false, Image.FORMAT_RGB8)
	im.fill(Color(0.4, 0.4, 0.4))
	im.save_jpg("user://t.jpg")
	Sub.source_code = "extends \"res://ui/sheet.gd\"\nvar said := \"\"\nfunc _aim_first(what: String, reach_ft: int, max_ft := -1, many := false) -> String:\n\treturn \"\"\n" \
		+ "func _toast(a, b, c = null, d = 4.0, e = null) -> void:\n\tsaid += str(a) + str(b)\n" \
		+ "func _roll_text_real(expr: String, title: String, dmg := false) -> Array:\n\treturn _roll_text(expr)\n"
	ok("the sheet stand-in reads", Sub.reload() == OK)
	# Worn and not attuned it heals nothing: its row in the Gear tab says so (the user's test, 2026-12-30).
	var Look = load("res://core/item_look.gd")
	var ring := {"name": "Ring of Regeneration", "type": "Ring", "rarity": "very rare", "requiresAttunement": true, "equipped": true, "attuned": false}
	ok("worn, not attuned: its row says so first; attuned, or in the pack, it doesn't", Look.line(ring) == "Not attuned · Ring" and Look.line(ring.merged({"attuned": true}, true)) == "Ring · very rare"
		and Look.line(ring.merged({"equipped": false}, true)) == "Ring · very rare" and not Look.dull(ring.merged({"requiresAttunement": false}, true)), Look.line(ring))
	for y in ["2014", "2024"]:
		_ring_clock(y)
		_ioun_clock(y)
		await _rests(y)
		_in_a_fight(y)
	if ran != ALL_REGEN:
		print("FAIL %d checks ran, not %d: one crashed on the way (or ALL_REGEN is old)" % [ran, ALL_REGEN])
		failed += 1
	print("regen_clock: %d failed" % failed)
	quit(1 if failed else 0)

func _guest_clock(net, ch: Dictionary, e0 := 1000) -> void:
	net.role = "guest"
	net.map_in = true
	net._dm = "devD"
	net.host_device = "devD"
	net.fight = {}
	net.held = []
	net.ch = ch
	net.alert = {}
	net.combat_log.clear()
	net._out = []
	net.clock = {"id": "clk-" + str(ch.get("rules", "2014")) + "-" + str(randi()), "e": e0, "off": Clock.START, "on": true, "u": 0, "undo": 0, "tag": "", "at": 1}
	net._clock_tick()

func _move_to(net, e_: int) -> void:
	var n: Dictionary = net.clock.duplicate()
	n["u"] = maxi(0, e_ - int(n.e))
	n["e"] = e_
	net._guest_message({"t": "clock", "c": n})

func _hp(ch: Dictionary) -> int:
	return int(Rules.compute(ch).hitPoints.current)

func _ring_clock(y: String) -> void:
	var net = Net.get_net(self)
	var c := hero("Fighter", 8, [], y)  # max HP > 60
	c.hp["base"] = 70
	var mx := int(Rules.compute(c).hitPoints.max)
	c.state["damage"] = 40  # 30+ HP left (>= 1 HP)
	var hp0 := _hp(c)
	var rid := add(c, "Ring of Regeneration")
	# Unattuned or unequipped: nothing.
	Play.set_attuned(c, rid, false)
	_guest_clock(net, c, 1000)
	_move_to(net, 1600)
	var unatt := _hp(c) == hp0
	Play.set_attuned(c, rid, true)
	Play.set_equipped(c, rid, false)
	_move_to(net, 2200)
	var uneq := _hp(c) == hp0
	Play.set_equipped(c, rid, true)
	c.state["shape"] = {"key": "wolf", "name": "Wolf", "temp": 11, "rules": y}
	_move_to(net, 2800)
	var shaped := _hp(c) == hp0
	c.state.erase("shape")
	ok(y + " Ring of Regeneration: needs worn, attuned, and your own shape", unatt and uneq and shaped, [unatt, uneq, shaped, _hp(c), hp0])

	# 5 min + 5 min = 10 min -> 1d6; 15 min -> 1d6 and banks 5 min; +5 min -> second 1d6.
	_guest_clock(net, c, 1000)
	_move_to(net, 1300)
	var half := _hp(c) == hp0
	_move_to(net, 1600)
	var h1 := _hp(c) - hp0
	var logged: bool = net.combat_log.any(func(e): return str(e.get("k", "")) == "heal" and str(e.get("what", "")) == "Ring of Regeneration" and str(e.get("rolls", "")).contains("1d6"))
	var alerted: bool = str(net.alert.get("kind", "")) == "time_heal"
	ok(y + " Ring of Regeneration: 0 at 5 min, 1d6 at 10 min, in History and banner", half and h1 >= 1 and h1 <= 6 and logged and alerted, [half, h1, net.combat_log, net.alert])

	var before15 := _hp(c)
	_move_to(net, 1600 + 900)  # +15 min: 1 tick, 5 min banked
	var d15 := _hp(c) - before15
	var before5 := _hp(c)
	_move_to(net, 1600 + 1200)  # +5 min more: hits 20 min, 2nd tick
	var d5 := _hp(c) - before5
	ok(y + " Ring of Regeneration: 15 min heals 1d6 and banks 5 min for the next +5 min", d15 >= 1 and d15 <= 6 and d5 >= 1 and d5 <= 6, [d15, d5])

	# DM's clock Undo takes back the last step's regenerated HP.
	_move_to(net, 1600 + 900)
	ok(y + " Ring of Regeneration: DM's clock Undo takes back that step's healing", _hp(c) == before5, [_hp(c), before5])

	# Beacon of Hope active at the 10-minute mark (e = 2800, from anchor 2200) gives the maximum 6.
	_move_to(net, 2770)  # 30s before the 2800 tick
	ItemPlay.add_spell(c, {"key": "sp:boh", "kind": "spell", "name": "Beacon of Hope", "year": y, "at": int(Time.get_unix_time_from_system()), "fight": "", "round": 0, "rounds": 10, "hours": 0.0})
	net._clock_tick()
	var pre_boh := _hp(c)
	_move_to(net, 2800)  # Ring's 10-min mark arrives 30s into Beacon's minute
	ok(y + " Ring of Regeneration: Beacon of Hope maximizes 1d6 to 6", _hp(c) - pre_boh == 6, _hp(c) - pre_boh)

	# At 0 HP or dead: 0 healed, and past intervals aren't banked for when healed later.
	c.state["damage"] = mx  # 0 HP
	_move_to(net, 10000)
	var zero_ok := _hp(c) == 0
	Play.heal(c, 1)  # now 1 HP at e = 10000
	_move_to(net, 10300)  # only 5 min at >= 1 HP
	var no_retro := _hp(c) == 1
	c.state["damage"] = mx
	c.state["deathSaves"] = {"success": 0, "fail": 3}  # dead
	_move_to(net, 20000)
	ok(y + " Ring of Regeneration: nothing at 0 HP or dead, and no retroactive ticks", zero_ok and no_retro and _hp(c) == 0, [zero_ok, no_retro, _hp(c)])

func _ioun_clock(y: String) -> void:
	var net = Net.get_net(self)
	var c := hero("Fighter", 8, [], y)
	c.hp["base"] = 70
	var mx := int(Rules.compute(c).hitPoints.max)
	c.state["damage"] = 50
	var hp0 := _hp(c)
	add(c, "Ioun Stone (Regeneration)")
	_guest_clock(net, c, 0)
	_move_to(net, 1800)  # 30 min
	var half := _hp(c) == hp0
	_move_to(net, 3600)  # 1 hour
	var h1 := _hp(c) - hp0
	_move_to(net, 3600 * 3)  # +2 hours -> +30 HP
	var h3 := _hp(c) - hp0
	_move_to(net, 3600)  # DM's Undo back to 1 hour
	var undone := _hp(c) - hp0
	ok(y + " Ioun Stone (Regeneration): 0 at 30m, +15 at 1h, +45 at 3h, undone back to +15", half and h1 == 15 and h3 == 45 and undone == 15, [half, h1, h3, undone])

	# Full HP: moving the clock logs no extra heal lines.
	c.state["damage"] = 0
	var logs_before: int = net.combat_log.size()
	_move_to(net, 3600 * 5)
	ok(y + " Ioun Stone (Regeneration): silent at full hit points", net.combat_log.size() == logs_before and _hp(c) == mx)

	# Stable at 0 HP (waking after 2 hours): across a 4-hour jump, wakes at 2h with 1 HP and heals 2 * 15 = 30 HP for hours 3 and 4.
	c.state["damage"] = mx
	c.state["deathSaves"] = {"success": 3, "fail": 0}
	c.state["stableH"] = 2
	_guest_clock(net, c, 0)
	_move_to(net, 3600)  # 1 hour: still at 0 HP
	var still_down := _hp(c) == 0
	_move_to(net, 4 * 3600)  # 4 hours total: woke at 2h (1 HP), then 2 hours with >= 1 HP -> 1 + 30 = 31 HP
	ok(y + " Ioun Stone (Regeneration): stable at 0 HP heals only for the hours after waking", still_down and _hp(c) == 31, [still_down, _hp(c)])

	# Healed by the clock, hit since, and the DM takes the time back: 1 hit point is left, nobody is knocked out.
	c.state.erase("deathSaves")
	c.state.erase("stableH")
	c.state["damage"] = mx - 5
	_guest_clock(net, c, 0)
	_move_to(net, 3600)
	var up := _hp(c)
	c.state["damage"] = mx - 3
	_move_to(net, 0)
	ok(y + " Ioun Stone (Regeneration): the DM's Undo leaves 1 hit point if you were hit since", up == 20 and _hp(c) == 1, [up, _hp(c)])

	# A long rest since: the Undo takes nothing from it.
	c.state["damage"] = mx - 5
	_guest_clock(net, c, 0)
	_move_to(net, 8 * 3600)
	Play.long_rest(c)
	_move_to(net, 0)
	ok(y + " Ioun Stone (Regeneration): the DM's Undo takes nothing after a long rest", _hp(c) == int(Rules.compute(c).hitPoints.max), _hp(c))

func _rests(y: String) -> void:
	# Short rest without the DM's clock: Ring heals 6d6, Ioun Stone heals 15.
	var r := hero("Fighter", 8, [], y)
	r.hp["base"] = 70
	r.state["damage"] = 50
	var r0 := _hp(r)
	add(r, "Ring of Regeneration")
	if y == "2024":
		Play.prayed(r)
	var after_prayer := _hp(r)
	var got_words := Play.short_rest(r)
	var healed_ring := _hp(r) - r0
	ok(y + " Ring of Regeneration on a short rest (no clock): 6d6 HP, Prayer of Healing 0", after_prayer == r0 and healed_ring >= 6 and healed_ring <= 36
		and got_words.any(func(s): return str(s).begins_with("Ring of Regeneration: +") and str(s).contains("6d6")), [healed_ring, got_words])

	var s := hero("Fighter", 8, [], y)
	s.hp["base"] = 70
	var mx := int(Rules.compute(s).hitPoints.max)
	s.state["damage"] = 40
	var s0 := _hp(s)
	add(s, "Ioun Stone (Regeneration)")
	var sh = await sheet_of(s)
	var net = Net.get_net(self)
	net.fight = {}
	net.clock = {}
	sh.said = ""
	sh._finish_short_rest({"rolls": [], "hp": 0})
	ok(y + " Ioun Stone (Regeneration) on the sheet's short rest: +15 HP, not listed as charges", _hp(s) == s0 + 15
		and sh.said.contains("Ioun Stone (Regeneration): +15 HP") and not sh.said.contains("regained charges"), [_hp(s), sh.said])
	sh.queue_free()
	await _frames()

	# At 0 HP with no Hit Dice spent (allowed in 2014): 0 healed; with the DM's clock in use: short_rest doesn't double-heal.
	var z := hero("Fighter", 8, [], y)
	z.hp["base"] = 70
	z.state["damage"] = mx
	add(z, "Ioun Stone (Regeneration)")
	add(z, "Ring of Regeneration")
	Play.short_rest(z)
	var zero_rest := _hp(z) == 0
	z.state["damage"] = 40
	var z0 := _hp(z)
	_guest_clock(net, z, 1000)
	Play.short_rest(z)
	ok(y + ": 0 HP short rest heals 0; with the DM's clock on, short_rest waits for the clock's hour", zero_rest and _hp(z) == z0, [zero_rest, _hp(z), z0])
	net.role = ""
	net.clock = {}

# The review, 2026-12-31: due in a fight on a goblin's turn, it healed and took it back at every look (2 seconds), a line in
# History each time; and a rage, with or without a ring, had the character's file written at every look.
func _in_a_fight(y: String) -> void:
	var net = Net.get_net(self)
	var c := hero("Barbarian", 8, [], y)
	c.hp["base"] = 70
	c.state["damage"] = 40
	add(c, "Ring of Regeneration")
	_guest_clock(net, c, 1000)
	net.fight = {"on": true, "id": "fr1", "round": 1, "t0": 1000, "cur": "gob", "list": [{"id": "gob", "dev": "", "name": "Goblin", "art": "goblin", "init": 20, "d": 10, "tie": 1, "conds": []}, {"id": "eri", "dev": net.my_id(), "name": "Eri", "init": 5, "d": 5, "tie": 1, "conds": []}]}
	net._clock_tick()
	var lines := func() -> int: return net.combat_log.filter(func(e): return str(e.get("k", "")) == "heal" and str(e.get("what", "")) == "Ring of Regeneration").size()
	var hp0 := _hp(c)
	net.fight.round = 100  # its 10 minutes
	for i in 6:
		net._clock_tick()
	ok(y + " Ring of Regeneration, due in a fight on a goblin's turn: not yet", lines.call() == 0 and _hp(c) == hp0, [lines.call(), _hp(c), hp0])
	net.fight.cur = "eri"
	for i in 6:
		net._clock_tick()
	var got := _hp(c) - hp0
	ok("…1d6 on their own turn, once", lines.call() == 1 and got >= 1 and got <= 6, [lines.call(), got])
	net.fight.cur = "gob"
	net._clock_tick()
	ok("…the DM's Back to the goblin's turn takes it back", _hp(c) == hp0, [_hp(c), hp0])
	# Its file: written when something changed.
	var calm := hero("Barbarian", 8, [], y)
	calm.state["effects"] = ["Rage"]
	net.ch = calm
	net._clock_tick()
	var saves := [0]
	var was: Callable = net.save_cb
	net.save_cb = func(): saves[0] += 1
	for i in 5:
		net._clock_tick()
	net.save_cb = was
	ok(y + " a rage in a fight: nothing to write at each look", saves[0] == 0, saves)
	net.fight = {}
