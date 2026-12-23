# House rules (core/house.gd, ui/house_rules.gd, core/table_net.gd _house_put): the main switch (off:
# the free rules, the DM's own kept), each DM's own, the enemies' initiative by kind, all together or
# each its own (core/fight.gd shared), potions by each year's rule, max hit points at a level-up.
# godot --headless --path . -s res://tests/house_rules_check.gd -- OUT_DIR
extends SceneTree

const Fight := preload("res://core/fight.gd")
const Bonus := preload("res://core/bonus.gd")
const GearUse := preload("res://core/gear_use.gd")
const House := preload("res://core/house.gd")
const Rules := preload("res://core/engine.gd")
const TableNet := preload("res://core/table_net.gd")
const MapView := preload("res://ui/map_view.gd")
const Themes := preload("res://ui/themes.gd")

var failed := 0
var net

func ok(name: String, cond: bool, got = null) -> void:
	print(("PASS " if cond else "FAIL ") + name + ("" if cond else "  got: " + str(got)))
	if not cond:
		failed += 1

static func named(n: Node, nm: String) -> Node:
	for c in n.find_children(nm, "", true, false) if n != null else []:
		if not c.is_queued_for_deletion():
			return c
	return null

func tap(c: Node) -> void:
	if c == null:
		return
	for down in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = down
		c.gui_input.emit(ev)

func frames(n := 3) -> void:
	for i in n:
		await process_frame

static func pc(year: String) -> Dictionary:
	return {"id": "pc", "identity": {"name": "Holt"}, "meta": {"rules": year}, "classes": [{"name": "Fighter", "level": 5}],
		"abilities": {"dex": {"base": 14}, "con": {"base": 14}}, "hp": {"base": 40}, "state": {}, "features": [],
		"items": [{"id": "p", "name": "Potion of Healing", "type": "Potion", "quantity": 2}]}

func inits(f: Dictionary, ids: Array) -> Array:
	return ids.map(func(x): return int(Fight.entry(f, x).init))

func _initialize() -> void:
	create_timer(40).timeout.connect(func():  # a script error stops it partway: say so instead of hanging
		print("FAIL house rules: stopped partway")
		quit(1))
	var out: String = OS.get_cmdline_user_args()[0]
	OS.set_environment("CC_TABLE_CFG", out.path_join("house_table.cfg"))
	DirAccess.remove_absolute(out.path_join("house_table.cfg"))
	net = TableNet.get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED  # no real devices to listen to
	net.save_cb = func(): pass
	await process_frame
	var me: String = net.device_id()
	var img := Image.create(400, 400, false, Image.FORMAT_RGB8)
	img.save_png(out.path_join("h.png"))
	var gobs := range(4).map(func(i): return {"id": "g%d" % i, "name": "Goblin %d" % (i + 1), "art": "goblin", "c": i, "r": 2})
	var foes: Array = gobs + [{"id": "o", "name": "Ogre", "art": "ogre", "c": 6, "r": 6}, {"id": "n", "name": "Mags", "art": "goblin", "npc": "n1", "c": 7, "r": 7}]
	var holt := {"id": "h", "name": "Holt", "owner": "devH", "c": 8, "r": 8}
	net.ch = {"id": "dm", "kind": "dm", "identity": {"name": "DM"}, "state": {}, "maps": [{"map": out.path_join("h.png"), "table": true, "grid": {"across": 20, "down": 20}, "tokens": foes + [holt]}]}
	net.shared_file = "h.png"
	net.role = "host"

	# ---------- the main switch ----------
	ok("a table as before: house rules on, a potion as a bonus action, ammunition not counted, one roll a kind", [net.house_rule("use"), net.house_rule("potion"), net.house_rule("ammo"),
		net.house_rule("mon_init"), net.house_rule("init"), net.house_rule("max_hp")] == ["on", "bonus", "off", "group", "roll", "on"], net.house)
	ok("every rule in the window has the free rules' way, and only real choices", House.RULES.size() == TableNet.HOUSE_SRD.size() and House.RULES.all(func(r):
		return TableNet.HOUSE_SRD.has(r.k) and House.way(r, TableNet.HOUSE_SRD[r.k]).is_empty() and r.ways.all(func(w): return w[0] in TableNet.HOUSE_CHOICES[r.k])))
	net.set_house("mon_init", "all")
	net.set_house("init", "order")
	net.set_house("use", "off")
	ok("off: every one by the free rules", TableNet.HOUSE_SRD.keys().all(func(k): return net.house_rule(k) == TableNet.HOUSE_SRD[k]), net.house)
	ok("…and said so", House.line(net) == "Off: the game runs by the free rules", House.line(net))
	net.set_house("mon_init", "each")
	ok("off: a house rule can't be changed", net.house_rule("mon_init") == "group")
	net.set_house("cover", "off")
	net.set_house("rules", "2024")
	ok("…the edition and who works out cover can (they aren't house rules)", net.house_rule("cover") == "off" and net.house_rule("rules") == "2024")
	net.house = {}
	ok("kept on this device", net.house_rule("use") == "off" and net.house_rule("ammo") == "on" and TableNet.saved_house_rule("use") == "off", net.house)
	net.set_house("use", "on")
	ok("on again: as the DM had them", [net.house_rule("mon_init"), net.house_rule("init"), net.house_rule("potion"), net.house_rule("ammo")] == ["all", "order", "bonus", "off"] and not net.house.has("kept"), net.house)
	net.set_house("init", "roll")
	net.set_house("rules", "own")
	net.set_house("cover", "map")
	ok("the menu's line", House.line(net) == "Enemies' initiative: all together, Potions as a bonus action, Endless ammunition, Max hit points at level-up", House.line(net))

	# ---------- each DM's own ----------
	net.peers = {1: {"tcp": null, "out": [], "device": "devG", "name": "Gabe's PC", "char": "Gabe", "state": "in"}}
	net.make_dm("devG")
	ok("Gabe is the DM for the first time: the table's rules as they were", net.house_rule("mon_init") == "all")
	net._host_message(1, {"t": "house", "k": "mon_init", "v": "each"})
	ok("Gabe's switch, from another device", net.house_rule("mon_init") == "each")
	net.set_house("mon_init", "group")
	ok("the host isn't the DM: theirs does nothing", net.house_rule("mon_init") == "each")
	net.make_dm(me)
	ok("the host is the DM again: their own back", net.house_rule("mon_init") == "all", net.house)
	net.make_dm("devG")
	ok("Gabe again: each its own", net.house_rule("mon_init") == "each", net.house)
	net._host_message(1, {"t": "house", "k": "use", "v": "off"})
	net._host_message(1, {"t": "house", "k": "mon_init", "v": "all"})
	ok("Gabe's main switch off: the free rules, and no rule changes under it", net.house_rule("use") == "off" and net.house_rule("mon_init") == "group", net.house)
	net._host_message(1, {"t": "house", "k": "use", "v": "on"})
	net.make_dm(me)
	net.peers = {}

	# ---------- the enemies' initiative ----------
	var ids := ["g0", "g1", "g2", "g3"]
	var same := true
	var apart := false
	var bonus := true
	for i in 30:
		var f := Fight.start(foes, me, [], {}, [], Callable(), {}, "all")
		var l := inits(f, ids + ["o"])
		same = same and l.all(func(x): return x == l[0])
		apart = apart or int(Fight.entry(f, "n").d) != int(Fight.entry(f, "g0").d)
		bonus = bonus and int(Fight.entry(f, "o").init) - int(Fight.entry(f, "o").d) == roundi((4 * Fight.monster_init(gobs[0]) + Fight.monster_init(foes[4])) / 5.0)
	ok("all together: the goblins and the ogre have one initiative", same)
	ok("…a d20 and the average of their bonuses", bonus)
	ok("…a named NPC still rolls their own", apart)
	var fj := Fight.start(foes, me, [], {}, [], Callable(), {}, "all")
	Fight.follow_tokens(fj, foes + [{"id": "w", "name": "Wolf", "art": "wolf"}], me, Callable(), [], {}, [], "all")
	ok("…a wolf that comes later goes with them", int(Fight.entry(fj, "w").init) == int(Fight.entry(fj, "o").init) and Fight.mates(fj, "w").size() == 6, fj.list)
	var spread := false
	for i in 20:
		var l := inits(Fight.start(foes, me, [], {}, [], Callable(), {}, "each"), ids)
		spread = spread or l.any(func(x): return x != l[0])
	ok("each its own: spread out", spread)
	net.peers = {1: {"tcp": null, "out": [], "device": "devH", "name": "Holt's phone", "char": "Holt", "state": "in"}}
	net.combat_log = []
	net._fight_apply(me, {"op": "start"})
	ok("at the table, by the rule (all together)", inits(net.fight, ids + ["o"]).all(func(x): return x == int(Fight.entry(net.fight, "g0").init)))
	var said: Array = net.combat_log.filter(func(x): return x.has("rolls") and str(x.get("text", "")) == "The monsters' initiative")
	ok("…one line for them in the DM's history, one for the NPC", said.size() == 1 and said[0].rolls.size() == 2 and str(said[0].rolls).contains("Every enemy × 5"), said)
	net._fight_apply(me, {"op": "init", "id": "g2", "total": 17, "pack": true})
	ok("Set it for all: the DM's own roll for every enemy", inits(net.fight, ids + ["o"]) == [17, 17, 17, 17, 17] and net.combat_log.any(func(x): return str(x.get("text", "")).begins_with("Every enemy: initiative 17")), net.fight.list)
	net._fight_apply(me, {"op": "init", "id": "g2", "total": 9})
	ok("…or for one alone", inits(net.fight, ["g1", "g2"]) == [17, 9])
	net._fight_apply("devH", {"op": "init", "id": "h", "total": 12, "pack": true})
	ok("a player's roll is only theirs", int(Fight.entry(net.fight, "h").init) == 12 and int(Fight.entry(net.fight, "g1").init) == 17)
	net._fight_apply(me, {"op": "end"})
	net.set_house("mon_init", "group")
	net._fight_apply(me, {"op": "start"})
	net._fight_apply(me, {"op": "init", "id": "g0", "total": 3, "pack": true})
	ok("by kind: Set it for all is the four goblins", inits(net.fight, ids) == [3, 3, 3, 3] and Fight.mates(net.fight, "o") == ["o"] and Fight.mates_name(Fight.entry(net.fight, "g0"), 4) == "Goblin × 4")
	net._fight_apply(me, {"op": "end"})

	# ---------- potions, by the free rules ----------
	for y in [["2014", "action"], ["2024", "bonus"]]:
		var c := pc(y[0])
		var row: Array = Bonus.options(c, Rules.compute(c), "srd").filter(func(e): return e.kind == "potion")
		ok("%s: a potion takes the %s" % y, row.size() == 1 and row[0].turn == y[1] and GearUse.turn_of(c, c["items"][0], "srd") == y[1], row)

	# ---------- the window ----------
	var th: Dictionary = Themes.get_theme("obsidian")
	var mv = MapView.new().setup(net.ch, th)
	root.add_child(mv)
	await frames()
	mv._table_menu()
	await frames()
	tap(named(mv, "HouseRulesRow"))
	await frames()
	var w = root.get_node_or_null("HouseRules")
	ok("the table menu's House rules opens the window: the edition, the main switch, five rules, cover", w != null and ["EditionRule", "UseRule", "Rule_mon_init", "Rule_init", "Rule_potion", "Rule_ammo", "Rule_max_hp", "CoverRule"].all(func(n): return named(w, n) != null))
	ok("one roll a kind is the free rules: its switch is off", named(w, "Rule_mon_init").get_meta("on") == false and named(w, "Rule_potion").get_meta("on") == true)
	tap(named(w, "Rule_mon_init"))
	await frames()
	ok("a tap: on, all together, with Each its own beside it", net.house_rule("mon_init") == "all" and named(w, "Way_each") != null, net.house)
	tap(named(w, "Way_each"))
	await frames()
	ok("…Each its own", net.house_rule("mon_init") == "each" and named(w, "Rule_mon_init").get_meta("on") == true)
	tap(named(w, "UseRule"))
	await frames()
	ok("the main switch off: every rule's switch shows off", net.house_rule("use") == "off" and House.RULES.all(func(r): return named(w, "Rule_" + r.k).get_meta("on") == false))
	tap(named(w, "Rule_ammo"))
	await frames()
	ok("…a tap on one says why it doesn't move", net.house_rule("ammo") == "on" and named(w, "HouseHint") != null)
	mv._moves_pop()
	await frames()
	ok("…and Moves outside a fight has no Initiative switch", named(mv, "InitChip") == null and named(mv, "OrderChip") != null)
	mv._close_pop()
	tap(named(w, "UseRule"))
	await frames()
	ok("on again: each its own, as it was", net.house_rule("mon_init") == "each" and named(w, "HouseHint") == null)
	w.close()
	await frames()

	# ---------- where the fight starts ----------
	var pick = load("res://ui/fight_pick.gd").open(mv)
	await frames()
	ok("Fight!: the enemies' roll beside Roll initiative", named(pick, "EnemyInitChip") != null)
	tap(named(pick, "EnemyInitChip"))
	await frames()
	ok("…a tap: by kind, the next: all together", net.house_rule("mon_init") == "group")
	tap(named(pick, "EnemyInitChip"))
	await frames()
	ok("…and it's the same rule as in the window", net.house_rule("mon_init") == "all")
	pick.picked = {"g0": true, "h": true}
	pick._build_bar()
	await frames()
	ok("one enemy: nothing to choose", named(pick, "EnemyInitChip") == null)
	pick.picked = {"g0": true, "o": true}
	net.set_house("use", "off")
	pick._build_bar()
	await frames()
	ok("house rules off: by the free rules, no switch", named(pick, "EnemyInitChip") == null)
	net.set_house("use", "on")
	pick._finish()

	# ---------- a player ----------
	net.role = "guest"
	net._dm = "devG"
	net._guest_message({"t": "players", "list": [], "dm": "devG", "house": {"use": "on", "mon_init": "each"}, "frozen": false})
	var r = load("res://ui/house_rules.gd").open(self, th, net)
	await frames()
	tap(named(r, "Rule_potion"))
	tap(named(r, "UseRule"))
	tap(named(r, "CoverRule"))
	await frames()
	ok("a player reads them, and can't change them", net.house == {"use": "on", "mon_init": "each"} and named(r, "Way_each") != null and named(r, "Way_all") == null, net.house)
	net._guest_message({"t": "players", "list": [], "dm": "devG", "house": {"use": "off", "mon_init": "group", "kept": {"mon_init": "each"}}, "frozen": false})
	await frames()
	ok("…and sees the DM's change as it's made", named(r, "UseRule").get_meta("on") == false and named(r, "Rule_mon_init").get_meta("on") == false)
	r.close()
	print("house rules: %d failed" % failed if failed else "house rules: all passed")
	quit(1 if failed else 0)
