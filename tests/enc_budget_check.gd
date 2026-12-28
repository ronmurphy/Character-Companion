# How hard an encounter is (core/enc_budget.gd, ui/enc_hard.gd): 2024's XP Budget per Character (SRD 5.2.1 pages 202
# and 203) with the book's own three examples; the four things to keep in mind; from which level it's Low; and the
# encounter's window: the party, the mark and the words follow each − and +, and are kept for the next time.
# godot --headless --path . -s res://tests/enc_budget_check.gd -- OUT_DIR   (CC_TABLE_CFG: a file of its own)
extends SceneTree

const Budget := preload("res://core/enc_budget.gd")
const Monsters := preload("res://core/monsters.gd")
const MapView := preload("res://ui/map_view.gd")
const MapPrep := preload("res://core/map_prep.gd")
const Themes := preload("res://ui/themes.gd")
const EncPlace := preload("res://ui/enc_place.gd")
const TableNet := preload("res://core/table_net.gd")

var failed := 0

func ok(name: String, cond: bool, got = null) -> void:
	print(("PASS " if cond else "FAIL ") + name + ("" if cond else "  got: " + str(got)))
	if not cond:
		failed += 1

func tap(c: Control, times := 1) -> void:
	for i in times:
		for down in [true, false]:
			var ev := InputEventMouseButton.new()
			ev.button_index = MOUSE_BUTTON_LEFT
			ev.pressed = down
			c.gui_input.emit(ev)

func who(list: Array, ed := "2024") -> Array:
	return list.map(func(x): return {"key": x[0], "ed": ed, "n": x[1]})

func xp(list: Array, ed := "2024") -> int:
	return int(Budget.add_up(who(list, ed)).xp)

func _initialize() -> void:
	# ---- the book's examples ----
	ok("example 1: Low for four at level 1 is 200 XP", Budget.budget(4, 1) == [200, 300, 400], Budget.budget(4, 1))
	ok("  a bugbear warrior 200, two giant wasps 200, six giant rats 150: each Low", [xp([["bugbear-warrior", 1]]), xp([["giant-wasp", 2]]), xp([["giant-rat", 6]])] == [200, 200, 150]
		and [200, 200, 150].all(func(n): return Budget.zone(n, Budget.budget(4, 1)) == 0), [xp([["bugbear-warrior", 1]]), xp([["giant-wasp", 2]]), xp([["giant-rat", 6]])])
	ok("example 2: Moderate for five at level 3 is 1,125", Budget.budget(5, 3)[1] == 1125)
	ok("  two druids and nine stirges 1,125; a wight, a warhorse skeleton and six skeletons 1,100: Moderate", xp([["druid", 2], ["stirge", 9]]) == 1125 and xp([["wight", 1], ["warhorse-skeleton", 1], ["skeleton", 6]]) == 1100
		and Budget.zone(1125, Budget.budget(5, 3)) == 1 and Budget.zone(1100, Budget.budget(5, 3)) == 1, [xp([["druid", 2], ["stirge", 9]]), xp([["wight", 1], ["warhorse-skeleton", 1], ["skeleton", 6]])])
	ok("example 3: High for six at level 15 is 46,800; two red dragons and two fire giants are 46,000", Budget.budget(6, 15)[2] == 46800 and xp([["adult-red-dragon", 2], ["fire-giant", 2]]) == 46000, xp([["adult-red-dragon", 2], ["fire-giant", 2]]))
	ok("the table goes up with each level, and Low < Moderate < High", range(1, 21).all(func(l): return Budget.PER[l - 1][0] < Budget.PER[l - 1][1] and Budget.PER[l - 1][1] < Budget.PER[l - 1][2] and (l == 1 or range(3).all(func(i): return Budget.PER[l - 1][i] > Budget.PER[l - 2][i]))) and Budget.PER.size() == 20)
	ok("a creature's XP goes by its CR, the same in 2014", xp([["wight", 1], ["warhorse-skeleton", 1], ["skeleton", 6]], "2014") == 1100, xp([["wight", 1], ["warhorse-skeleton", 1], ["skeleton", 6]], "2014"))
	# ---- from which level ----
	ok("1,300 XP for five: High at 3, Moderate at 4, Low from 5", [3, 4, 5].map(func(l): return Budget.zone(1300, Budget.budget(5, l))) == [2, 1, 0] and Budget.low_from(1300, 5) == 5)
	ok("a tarrasque's 155,000: Low at no level", Budget.low_from(155000, 5) == 0)
	ok("the mark: at a zone's end when it's all spent, in the last tenth when over", is_equal_approx(Budget.along(750, [750, 1125, 2000]), 0.3) and is_equal_approx(Budget.along(2000, [750, 1125, 2000]), 0.9) and Budget.along(2100, [750, 1125, 2000]) > 0.9 and Budget.along(999999, [750, 1125, 2000]) <= 0.98)
	# ---- the four tips ----
	var tips := func(list: Array, players: int, level: int) -> Array:
		return Budget.tips(Budget.add_up(who(list)), players, level, "Ogre", "2")
	ok("two each: no tip; one more: more than two each", tips.call([["skeleton", 10]], 5, 3) == [] and tips.call([["skeleton", 11]], 5, 3).size() == 1 and str(tips.call([["skeleton", 11]], 5, 3)[0]).begins_with("11 creatures for 5 players"), tips.call([["skeleton", 11]], 5, 3))
	ok("an ogre (CR 2) at level 2: no tip; at level 1: it could take someone out", tips.call([["ogre", 1]], 4, 2) == [] and tips.call([["ogre", 1]], 4, 1) == ["Ogre is CR 2, above level 1: one of its turns could take someone out."], tips.call([["ogre", 1]], 4, 1))
	ok("more of CR 0 than players: a swarm instead", tips.call([["rat", 4]], 4, 1) == [] and tips.call([["rat", 5]], 4, 1).size() == 1, tips.call([["rat", 5]], 4, 1))
	ok("a fourth kind of creature: a lot at once", tips.call([["ogre", 1], ["skeleton", 1], ["wolf", 1]], 4, 5) == [] and tips.call([["ogre", 1], ["skeleton", 1], ["wolf", 1], ["stirge", 1]], 4, 5).size() == 1)
	var own := Budget.add_up([{"key": "nobody-we-know", "ed": "", "n": 2}, {"key": "wolf", "ed": "2024", "n": 1}])
	ok("one with no stat block: not counted, and said", int(own.unknown) == 2 and int(own.xp) == 50 and int(own.n) == 3, own)

	# ---- the window ----
	var out: String = OS.get_cmdline_user_args()[0]
	Image.create(320, 320, false, Image.FORMAT_RGB8).save_png(out.path_join("b.png"))
	var rec := {"map": out.path_join("b.png"), "grid": {"across": 20, "down": 20}, "tokens": [], "roster": [{"key": "wight", "ed": "2024"}, {"key": "skeleton", "ed": "2024"}]}
	var mv = MapView.new().setup({"kind": "dm", "identity": {"name": "DM"}, "maps": [rec]}, Themes.get_theme("obsidian"))
	root.add_child(mv)
	mv.size = Vector2(900, 900)
	for i in 4:
		await process_frame
	Budget.keep({"players": 5, "level": 3}, "last")
	EncPlace.edit(mv, "")
	await process_frame
	var ed: Control = mv.find_child("EncEdit", true, false)
	var said := func(n: String) -> String: return (ed.find_child(n, true, false) as Label).text
	ok("away from a table: five at level 3, from the last one", ed.find_child("Party_players", true, false).find_child("Said", true, false).text == "5 players" and said.call("EncPartyFrom") == "from your last table", said.call("EncPartyFrom"))
	ok("each creature's CR and XP on its row", ed.find_children("*", "Label", true, false).any(func(l): return l.text == "CR 3 · 700 XP"))
	ok("nobody in it yet: no zone said", said.call("HardTitle") == "0 XP" and said.call("HardHeads") == "0 in it")
	tap(ed.find_child("Who_wight_2024", true, false).find_child("More", true, false))
	tap(ed.find_child("Who_skeleton_2024", true, false).find_child("More", true, false), 12)
	ok("a wight and twelve skeletons: 1,300 XP, High, 13 in it", said.call("HardTitle") == "1,300 XP: High" and said.call("HardHeads") == "13 in it", [said.call("HardTitle"), said.call("HardHeads")])
	ok("  700 to spare, Low from level 5", said.call("HardWords").begins_with("700 XP to spare. For 5 players it's Low from level 5."), said.call("HardWords"))
	ok("  and the tip: more than two each", ed.find_child("HardTips", true, false).visible and ed.find_child("HardTips", true, false).get_child_count() == 1)
	tap(ed.find_child("Party_level", true, false).find_child("More", true, false), 2)
	ok("two levels up: Low, and nothing said of where the party's from", said.call("HardTitle") == "1,300 XP: Low" and said.call("EncPartyFrom") == "", said.call("HardTitle"))
	ok("kept for the next one", Budget.party(null) == {"players": 5, "level": 5, "from": "you"}, Budget.party(null))
	tap(ed.find_child("Party_players", true, false).find_child("Less", true, false), 9)
	ok("never under one player", ed.find_child("Party_players", true, false).find_child("Said", true, false).text == "1 player")
	mv.queue_free()

	# ---- the players at the table, by their sheets ----
	var net = TableNet.new()
	net.role = "host"
	root.add_child(net)
	net.set_process(false)  # nobody is really connected
	net.make_dm(net.device_id())
	for x in [[1, "d1", "Eri", 4], [2, "d2", "Holt", 5], [3, "d3", "Mira", 5]]:
		net.peers[x[0]] = {"tcp": null, "state": "in", "device": x[1], "name": x[2], "char": x[2], "out": []}
		net._take_sheet(x[1], {"full": {"identity": {"name": x[2]}, "classes": [{"name": "Fighter", "level": x[3] - 1}, {"name": "Rogue", "level": 1}]}})
	ok("three at the table, levels 4, 5 and 5: level 5", Budget.party(net) == {"players": 3, "level": 5, "from": "now"}, Budget.party(net))
	net.peers[3]["away"] = true
	ok("one away: two of them", int(Budget.party(net).players) == 2, Budget.party(net))
	net.peers[3]["away"] = false
	for i in 2:
		await process_frame
	ok("remembered once the table is gone", Budget.party(null) == {"players": 3, "level": 5, "from": "last"}, Budget.party(null))
	# A play test's party (the review, 2026-12-28): counted while it plays alone, never the one remembered.
	for x in [[4, TableNet.TEST_DEV + "1", "Rose", 9], [5, TableNet.TEST_DEV + "2", "Dot", 9]]:
		net.peers[x[0]] = {"tcp": null, "state": "in", "device": x[1], "name": x[2], "char": x[2], "out": []}
		net._take_sheet(x[1], {"full": {"identity": {"name": x[2]}, "classes": [{"name": "Fighter", "level": x[3]}]}})
	for i in 2:
		await process_frame
	ok("a play test beside real players: them only", Budget.party(net) == {"players": 3, "level": 5, "from": "now"}, Budget.party(net))
	for k in [1, 2, 3]:
		net.peers.erase(k)
	net._take_sheet(TableNet.TEST_DEV + "1", {"full": {"identity": {"name": "Rose"}, "classes": [{"name": "Fighter", "level": 9}]}})
	for i in 2:
		await process_frame
	ok("…alone: the two of them, for now", Budget.party(net) == {"players": 2, "level": 9, "from": "now"}, Budget.party(net))
	ok("…and the last table is still the real one", Budget.party(null) == {"players": 3, "level": 5, "from": "last"}, Budget.party(null))
	net.peers.clear()
	net.queue_free()
	await process_frame
	print("enc_budget: %d failed" % failed)
	quit(1 if failed else 0)
