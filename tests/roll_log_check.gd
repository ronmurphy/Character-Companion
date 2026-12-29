# The roll log in History (the user's pick A + C, 2026-12-11, mockups/shots/app/roll-log-options.jpg):
# each line carries its dice (ui/combat_log.gd roll_lines), the DM sees what they were against and a
# monster's own dice, a player doesn't; a monster's miss is a line too, and becomes the hit when the
# DM overrules it; initiative's d20s; the Rolls switch.
# godot --headless --path . -s res://tests/roll_log_check.gd -- <D&D Beyond JSON>
extends SceneTree

const TableNet := preload("res://core/table_net.gd")
const CL := preload("res://ui/combat_log.gd")

var failed := 0

func ok(name: String, cond: bool, got = null) -> void:
	print(("PASS " if cond else "FAIL ") + name + ("" if cond else "  got: " + str(got)))
	if not cond:
		failed += 1

func _initialize() -> void:
	load("res://tests/roll_tap.gd").on(self)  # the roll box's Roll, pressed
	var ch: Dictionary = JSON.parse_string(JSON.stringify(load("res://tests/test_char.gd").read(OS.get_cmdline_user_args()[0])))
	var net = TableNet.get_net(self)  # off a table: this device is its own DM
	net.ch = ch
	await process_frame
	var th: Dictionary = load("res://ui/themes.gd").get_theme("obsidian")

	# 1. The lines: "vs" and a monster's dice only on the DM's screen.
	var e := {"k": "hit", "rolls": [CL.roll("to hit", "Hit: d20 (14) + 5 = 19  natural 20!", "AC 15"), CL.roll("damage", "1d8 (4) + 3 = 7 slashing"),
		CL.roll("to hit", "d20 (9) + 4 = 13", "AC 16", false, true), CL.roll("DEX save", "d20 (5) + 1 = 6", "DC 12", true)]}
	ok("the DM: every line, with what it was against", CL.roll_lines(e, true) == ["to hit d20 (14) + 5 = 19, natural 20! vs AC 15", "damage 1d8 (4) + 3 = 7 slashing",
		"to hit d20 (9) + 4 = 13 vs AC 16", "DEX save d20 (5) + 1 = 6 vs DC 12"], CL.roll_lines(e, true))
	ok("a player: no monster's AC, no monster's dice; an open DC stays", CL.roll_lines(e, false) == ["to hit d20 (14) + 5 = 19, natural 20!", "damage 1d8 (4) + 3 = 7 slashing",
		"DEX save d20 (5) + 1 = 6 vs DC 12"], CL.roll_lines(e, false))
	ok("from another device: kept short, at most 10", CL.clean_rolls([{"t": "x".repeat(400)}, "junk"] + range(20).map(func(i): return {"t": str(i)})).size() == 10 \
		and CL.clean_rolls([{"t": "x".repeat(400)}])[0].t.length() == 140)

	# 2. A player's attack (ui/hit_card.gd player_attack): their dice, and here the goblin's AC.
	var HitCard = load("res://ui/hit_card.gd")
	var toks := [{"id": "gob", "name": "Goblin", "art": "goblin", "hp": 7, "hp_max": 7, "ac": 15, "c": 1, "r": 1},
		{"id": "sela", "name": "Sela", "owner": "dev1", "c": 2, "r": 1}]
	ch["maps"] = [{"map": "/nowhere/rl.png", "tokens": toks}]
	net.shared_file = "rl.png"
	HitCard.player_attack(self, th, {"who": "Sela", "to_id": "gob", "attack": "Scimitar", "dmg": 5, "type": "slashing", "roll": 12,
		"rolls": [CL.roll("to hit", "Hit: d20 (9) + 3 = 12"), CL.roll("damage", "1d6 (2) + 3 = 5 slashing")]}, net)
	var line: Dictionary = net.combat_log[-1]
	ok("a player's miss: one line, missed, its dice", line.get("miss", false) == true and CL.roll_lines(line, true) == ["to hit d20 (9) + 3 = 12 vs AC 15", "damage 1d6 (2) + 3 = 5 slashing"], line)
	ok("the players' History: no AC in it", not ("AC" in str(CL.words(line, th, false)) or "AC" in str(CL.roll_lines(line, false))), [CL.words(line, th, false), CL.roll_lines(line, false)])
	ok("the DM's History: missed, the roll in the dice line (not twice)", str(CL.words(line, th, true)[1]).begins_with("missed") and not ("AC" in str(CL.words(line, th, true)[1])), CL.words(line, th, true))

	# 3. A monster's miss (ui/dm_card.gd miss_line), then the DM's Hit: the same line becomes the hit.
	var mv := Control.new()
	root.add_child(mv)
	var DC = load("res://ui/dm_card.gd")
	var state := {"target": "Sela", "target_dev": "dev1"}
	var mrolls := [CL.roll("to hit", "d20 (3) + 4 = 7", "AC 14", false, true), CL.roll("damage", "1d6 (5) + 2 = 7 slashing", "", false, true)]
	DC.miss_line(mv, {"id": "gob", "name": "Goblin", "art": "goblin"}, state, "Scimitar", mrolls)
	var mid := str(state.get("log_id", ""))
	var ml: Dictionary = net.log_entry(mid)
	ok("a monster's miss is in History", mid != "" and ml.get("miss", false) == true and str(ml.get("to", "")) == "Sela", ml)
	ok("…the player sees missed, not sent, and none of its dice", CL.words(ml, th, false)[1] == "missed" and CL.roll_lines(ml, false).is_empty(), [CL.words(ml, th, false), CL.roll_lines(ml, false)])
	ok("…the DM sees its dice", CL.roll_lines(ml, true).size() == 2, CL.roll_lines(ml, true))
	var n0: int = net.combat_log.size()
	DC.miss_line(mv, {"id": "gob", "name": "Goblin", "art": "goblin"}, state, "Scimitar", mrolls)
	ok("the Miss switch again: the same line, not a second", net.combat_log.size() == n0, net.combat_log.size() - n0)
	var hid: String = net.send_hit("dev1", {"from": "Goblin", "to": "Sela", "attack": "Scimitar", "dmg": 7, "type": "slashing", "roll": 7, "ac": 14, "rolls": mrolls, "id": mid})
	var hl: Dictionary = net.log_entry(hid)
	ok("the DM's Hit and Send: that line is now the hit", hid == mid and net.combat_log.size() == n0 and hl.get("miss", true) == false and CL.words(hl, th, true)[1].begins_with("7 slashing"), [hid, mid, hl])
	ok("…with its dice", CL.roll_lines(hl, true).size() == 2, hl)
	var hid2: String = net.send_hit("dev1", {"from": "Goblin", "to": "Sela", "attack": "Scimitar", "dmg": 3, "type": "slashing", "id": "no-such-line"})
	ok("an id with no line: a new one", hid2 != "no-such-line" and net.combat_log.size() == n0 + 1, hid2)

	# 4. Initiative: the player's d20 in their line, the monsters' in one line only the DM sees.
	net.fight_op({"op": "start"}, toks)
	var mi: Array = net.combat_log.filter(func(x): return str(x.get("text", "")) == "The monsters' initiative")
	ok("the monsters' initiative: the DM's line", mi.size() == 1 and mi[0].get("dm_only", false) == true and CL.roll_lines(mi[0], true)[0].begins_with("Goblin d20 ("), mi)
	net.fight_op({"op": "init", "id": "sela", "total": 17, "d": 14})
	var il: Dictionary = net.combat_log[-1]
	ok("a player's initiative: its d20 and bonus", str(il.get("text", "")) == "Sela: initiative 17." and CL.roll_lines(il, false) == ["initiative d20 (14) + 3 = 17"], il)
	net.fight_op({"op": "init", "id": "sela", "total": 23, "d": 20})
	var nl: Array = load("res://core/naturals.gd").of(net, net.combat_log[-1])
	ok("…a 20: her heart, by her name", nl.size() == 1 and nl[0].dev == "dev1" and nl[0].by == "Sela" and nl[0].n == 20, [nl, net.combat_log[-1]])
	net.fight_op({"op": "init", "id": "sela", "total": 12, "d": 0})
	ok("a total the DM typed: no dice line", CL.roll_lines(net.combat_log[-1], true).is_empty(), net.combat_log[-1])

	# 5. A save against another player's spell asks too (the user, 2026-12-11: "the saves needs to ask,
	# roll on device or enter a rolled dice number"), and its d20 goes in History.
	net._hit_in({"id": "ar1", "from": "Sela's Fireball", "who": "Sela", "attack": "Fireball", "to": "Me", "dmg": 10, "type": "fire",
		"save_ab": "dex", "dc": 15, "half": true, "area": true})
	for i in 3:
		await process_frame
	var pad: Node = root.get_node_or_null("SaveAsk")
	var said := []
	if pad != null:
		for l in pad.find_children("*", "Label", true, false):
			said.append(l.text)
	ok("a save against Sela's Fireball asks: Roll, or I rolled", pad != null and "Roll a save: Sela's Fireball" in said, said)
	if pad != null:
		pad._finish({"n": 12})
		for i in 2:
			await process_frame
	var sl: Dictionary = net.log_entry("ar1")
	var srl: Array = CL.roll_lines(sl, false)
	ok("…the number given is the save, in History with the DC", srl.size() == 1 and str(srl[0]).begins_with("DEX save d20 (12)") and str(srl[0]).ends_with("vs DC 15"), sl)
	ok("…and the d20 itself, for a natural 20 or 1 (core/naturals.gd)", int(sl.get("save_roll", {}).get("d", 0)) == 12, sl)
	var hidden := {"k": "hit", "save_roll": CL.roll("DEX save", "d20 (12) + 2 = 14", "DC 15", false)}
	ok("a DC the DM hid: not on the players' screens", CL.roll_lines(hidden, false) == ["DEX save d20 (12) + 2 = 14"] and CL.roll_lines(hidden, true)[0].ends_with("vs DC 15"))

	# 6. Healing dice, a check from the sheet, a monster joining the fight.
	var HealTo = load("res://core/heal_to.gd")
	var hg: Dictionary = HealTo.give(net, ch, {"kind": "me"}, 6, "Cure Wounds", "1d8 (3) + 3 = 6")
	ok("a heal: its dice in its line", CL.roll_lines(net.log_entry(str(hg.get("id", ""))), false) == ["healing 1d8 (3) + 3 = 6"], net.log_entry(str(hg.get("id", ""))))
	var hg2: Dictionary = HealTo.give(net, ch, {"kind": "me"}, 4, "Hit Dice (short rest)")
	ok("…none given: no dice line", CL.roll_lines(net.log_entry(str(hg2.get("id", ""))), true).is_empty())
	ok("a check with no words after it: just the total", CL.words({"k": "check", "who": "Kheldar", "what": "Athletics check", "total": 17}, th, false)[1] == "17",
		CL.words({"k": "check", "who": "Kheldar", "what": "Athletics check", "total": 17}, th, false))
	net._monster_inits([{"id": "g3", "name": "Goblin 3", "dev": "", "d": 11, "init": 13}])
	ok("a monster joining: its own DM line", str(net.combat_log[-1].get("text", "")) == "Goblin 3 joins the fight" and net.combat_log[-1].get("dm_only", false) == true
		and CL.roll_lines(net.combat_log[-1], true) == ["Goblin 3 d20 (11) + 2 = 13"], net.combat_log[-1])

	# 7. The Rolls switch: kept on this device.
	ok("Rolls is on at first", CL.rolls_on())
	CL.set_rolls_on(false)
	ok("off", not CL.rolls_on())
	CL.set_rolls_on(true)

	# 8. History stays open through the map's refresh (a player's map refreshes on every change to the
	# table's map, and History went with it: the user, 2026-12-11, "goes away after any click").
	var mv2: Control = load("res://ui/map_view.gd").new().setup(ch, th)
	root.add_child(mv2)
	await process_frame
	CL.toggle(mv2)
	await process_frame
	mv2._net_map_changed()  # a token moved somewhere at the table
	mv2.refresh_if_changed()
	ch["maps"][0]["edited"] = "x"  # this sheet saved: the maps' signature changed
	mv2.refresh_if_changed()
	for i in 2:
		await process_frame
	var hlog: Node = mv2.get_node_or_null("CombatLog")
	ok("History stays open when the map refreshes", hlog != null and not hlog.is_queued_for_deletion())
	ok("…on top of the new bar", hlog != null and hlog.get_index() == mv2.get_child_count() - 1, [hlog.get_index() if hlog != null else -1, mv2.get_child_count()])
	CL.toggle(mv2)
	await process_frame
	ok("…and History or ✕ still closes it", mv2.get_node_or_null("CombatLog") == null)
	mv2.queue_free()

	# 9. During the intro tour (ui/tour.gd) a roll is practice: shown ("Practice · …"), not in History.
	var role0: String = net.role
	net.role = "host"
	var sh = load("res://ui/sheet.gd").new().setup(ch, load("res://core/storage.gd").new(OS.get_user_data_dir().path_join("rl-chars")))
	root.add_child(sh)
	await process_frame
	var fake := Node.new()
	fake.name = "Tour"  # Tour.running() finds it
	root.add_child(fake)
	var pn0: int = net.combat_log.size()
	await sh._roll_check("Strength check", 2, "check", "str")
	var t1 := _toast_title(sh)
	ok("in the tour: a practice roll, not in History", t1.begins_with("Practice · Strength check") and net.combat_log.size() == pn0, [t1, net.combat_log.size() - pn0])
	fake.free()
	await sh._roll_check("Strength check", 2, "check", "str")
	var t2 := _toast_title(sh)
	ok("after the tour: a roll, in History", t2 == "Strength check" and net.combat_log.size() == pn0 + 1, [t2, net.combat_log.size() - pn0])
	net.role = role0
	sh.queue_free()

	print("roll_log: %d failed" % failed)
	quit(1 if failed > 0 else 0)

func _toast_title(sh) -> String:
	var tn = sh._toast_node
	if not is_instance_valid(tn):
		return ""
	var ls: Array = tn.find_children("*", "Label", true, false)
	return ls[0].text if ls.size() else ""
