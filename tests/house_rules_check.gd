# House rules (core/house.gd, ui/house_rules.gd, core/table_net.gd _house_put): the main switch (off:
# the free rules, the DM's own kept), each DM's own, the enemies' initiative by kind, one d20
# for all or each its own (core/fight.gd shared), carried weight (core/edition.gd weigh), potions by each
# year's rule.
# godot --headless --path . -s res://tests/house_rules_check.gd -- OUT_DIR
extends SceneTree

const Fight := preload("res://core/fight.gd")
const Bonus := preload("res://core/bonus.gd")
const GearUse := preload("res://core/gear_use.gd")
const Edition := preload("res://core/edition.gd")
const U := preload("res://core/util.gd")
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
	ok("the menu's line", House.line(net) == "Enemies' initiative: one d20 for all, Potions as a bonus action, Endless ammunition, Carrying weight: each sheet's own, Spell materials: not needed, Max hit points at level-up, How hurt they look", House.line(net))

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
		var d := int(Fight.entry(f, "g0").d)
		same = same and int(Fight.entry(f, "o").d) == d
		apart = apart or int(Fight.entry(f, "n").d) != d
		bonus = bonus and inits(f, ids + ["o"]) == [d + 2, d + 2, d + 2, d + 2, d - 1]
	ok("one d20 for all: the goblins and the ogre have the same die", same)
	ok("…each kind with its own bonus: the goblins' +2, the ogre's −1", bonus)
	ok("…a named NPC still rolls their own", apart)
	var fj := Fight.start(foes, me, [], {}, [], Callable(), {}, "all")
	Fight.follow_tokens(fj, foes + [{"id": "w", "name": "Wolf", "art": "wolf"}], me, Callable(), [], {}, [], "all")
	ok("…a wolf that comes later has it too, with its own +2", int(Fight.entry(fj, "w").init) == int(Fight.entry(fj, "o").d) + 2 and Fight.mates(fj, "w").size() == 6, fj.list)
	var spread := false
	for i in 20:
		var l := inits(Fight.start(foes, me, [], {}, [], Callable(), {}, "each"), ids)
		spread = spread or l.any(func(x): return x != l[0])
	ok("each its own: spread out", spread)
	net.peers = {1: {"tcp": null, "out": [], "device": "devH", "name": "Holt's phone", "char": "Holt", "state": "in"}}
	net.combat_log = []
	net._fight_apply(me, {"op": "start"})
	ok("at the table, by the rule (one d20 for all)", (ids + ["o"]).all(func(x): return int(Fight.entry(net.fight, x).d) == int(Fight.entry(net.fight, "g0").d)))
	var said: Array = net.combat_log.filter(func(x): return x.has("rolls") and str(x.get("text", "")) == "The monsters' initiative")
	ok("…a line for each kind in the DM's history, and one for the NPC", said.size() == 1 and said[0].rolls.size() == 3 and str(said[0].rolls).contains("Goblin × 4"), said)
	net._fight_apply(me, {"op": "init", "id": "g2", "d": 15, "pack": true})
	ok("Set the d20 for all: the DM's own die, and each one's bonus", inits(net.fight, ids + ["o"]) == [17, 17, 17, 17, 14] and net.combat_log.any(func(x): return str(x.get("text", "")) == "Every enemy: a d20 of 15, each with its own bonus."), net.fight.list)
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

	# ---------- carried weight ----------
	var load_of := func(enc: String) -> Dictionary:
		var c := pc("2014")
		c.abilities["str"] = {"base": 10}
		c["gearRules"] = {"encumbrance": enc, "coinWeight": false}
		c["currency"] = {"gp": 500}
		c["items"].append({"id": "r", "name": "Rocks", "type": "Gear", "quantity": 1, "weight": 145})
		return c
	var weigh := func(c: Dictionary) -> Array:
		var w: Dictionary = Rules.compute(c).weight
		return [w.status, U.ns(w.carried)]
	ok("each sheet's own at first: a sheet that counts (no coins), one that doesn't", net.house_rule("weight") == "own" and Edition.weigh == "" and weigh.call(load_of.call("standard")) == ["ok", "145"] and Rules.compute(load_of.call("none")).weight.rule == "none", weigh.call(load_of.call("standard")))
	net.set_house("weight", "off")
	ok("not counted: nobody is slowed, whatever their sheet says", weigh.call(load_of.call("variant"))[0] == "ok" and Rules.compute(load_of.call("standard")).weight.rule == "none", Edition.weigh)
	net.set_house("use", "off")
	ok("house rules off: by the rules, 15 × Strength, coins too (500 gp are 10 lb)", Edition.weigh == "on" and weigh.call(load_of.call("none")) == ["over", "155"], weigh.call(load_of.call("none")))
	net.set_house("use", "on")
	ok("…on again: not counted, as the DM had it", Edition.weigh == "off")
	net.set_house("weight", "own")
	ok("…and each sheet's own", Edition.weigh == "")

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
	ok("the table menu's House rules opens the window: the edition, the main switch, eight rules, cover, the dark", w != null and ["EditionRule", "UseRule", "Rule_mon_init", "Rule_init", "Rule_potion", "Rule_ammo", "Rule_weight", "Rule_materials", "Rule_max_hp", "Rule_hurt", "CoverRule", "DarkRule"].all(func(n): return named(w, n) != null))
	ok("one roll a kind is the free rules: its switch is off", named(w, "Rule_mon_init").get_meta("on") == false and named(w, "Rule_potion").get_meta("on") == true)
	tap(named(w, "Rule_mon_init"))
	await frames()
	ok("a tap: on, one d20 for all, with Each its own beside it", net.house_rule("mon_init") == "all" and named(w, "Way_each") != null, net.house)
	tap(named(w, "Way_each"))
	await frames()
	ok("…Each its own", net.house_rule("mon_init") == "each" and named(w, "Rule_mon_init").get_meta("on") == true)
	tap(named(w, "UseRule"))
	await frames()
	ok("the main switch off: every rule's switch shows off", net.house_rule("use") == "off" and House.RULES.all(func(r): return named(w, "Rule_" + r.k).get_meta("on") == false))
	tap(named(w, "Rule_ammo"))
	await frames()
	ok("…a tap on one says why it doesn't move", net.house_rule("ammo") == "on" and named(w, "HouseHint") != null and named(w, "HouseHint").get_index() == named(w, "Rule_ammo").get_index() + 1)
	mv._moves_pop()
	await frames()
	ok("…and Moves outside a fight has no Initiative switch", named(mv, "InitChip") == null and named(mv, "OrderChip") != null)
	mv._close_pop()
	tap(named(w, "UseRule"))
	await frames()
	ok("on again: each its own, as it was", net.house_rule("mon_init") == "each" and named(w, "HouseHint") == null)
	root.size = Vector2i(412, 915)  # a phone: it scrolls
	await frames(6)
	w._scroll.scroll_vertical = 10000
	await frames()
	var at: int = w._scroll.scroll_vertical
	tap(named(w, "CoverRule"))
	await frames(6)
	ok("scrolled to the end and a switch tapped: it stays there", at > 20 and w._scroll.scroll_vertical > 0 and w._scroll.scroll_vertical == int(w._scroll.get_v_scroll_bar().max_value - w._scroll.get_v_scroll_bar().page) and net.house_rule("cover") == "off", [at, w._scroll.scroll_vertical, net.house_rule("cover")])
	net.set_house("cover", "map")
	w.close()
	await frames()

	# ---------- where the fight starts ----------
	var pick = load("res://ui/fight_pick.gd").open(mv)
	await frames()
	ok("Fight!: the enemies' roll beside Roll initiative", named(pick, "EnemyInitChip") != null)
	tap(named(pick, "EnemyInitChip"))
	await frames()
	ok("…a tap: by kind, the next: one d20 for all", net.house_rule("mon_init") == "group")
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
	net.ch = load_of.call("none")
	net._guest_message({"t": "players", "list": [], "dm": "devG", "house": {"use": "on", "weight": "on"}, "frozen": false})
	ok("a player who carries too much is told, once", Edition.weigh == "on" and str(net.alert).contains("your speed is 5 feet"), net.alert)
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
	net.role = "guest"
	net.house = {"weight": "on"}
	net._sync_edition()
	net.stop()
	ok("away from the table: each sheet's own again", Edition.weigh == "")

	# ---------- from the DM's screen at home (the user asked where the window was, 2026-12-22) ----------
	ok("a table left: its rules don't stay as this device's own", net.house_rule("weight") == "own" and net.house_rule("mon_init") == "all", net.house)
	var DmHome = load("res://ui/dm_home.gd")
	DmHome.PATH = out.path_join("dm.json")
	var home = DmHome.new().setup(null)
	root.add_child(home)
	await frames()
	ok("a row on the DM's screen: how many are on", named(home, "HomeHouseRules") != null and House.short(net) == "7 of 10 on, the rest by the free rules", House.short(net))
	tap(named(home, "HomeHouseRules"))
	await frames()
	w = root.get_node_or_null("HouseRules")
	tap(named(w, "Rule_ammo"))
	tap(named(w, "Rule_max_hp"))
	await frames()
	ok("…it opens there and sets this DM's own", TableNet.saved_house_rule("ammo") == "on" and TableNet.saved_house_rule("max_hp") == "off", net.house)
	w.close()
	await frames(6)
	ok("…closed: the row says so", named(home, "HomeHouseRules").find_children("*", "Label", true, false).any(func(l): return l.text == "5 of 10 on, the rest by the free rules"), House.short(net))
	home.queue_free()
	await frames()
	# Then at a table on another device, as its DM: their rules from home go along, once.
	net.role = "guest"
	net._out = []
	net._guest_message({"t": "players", "list": [], "dm": me, "house": {"use": "on"}, "frozen": false})
	var sends := func() -> Array: return net._out.map(func(b): return b.get_string_from_utf8()).filter(func(x): return x.contains('"house"'))
	var sent: Array = sends.call()
	ok("made the DM elsewhere: the rules from home are sent", sent.size() == TableNet.HOUSE_DEFAULT.size() and sent.any(func(x): return x.contains('"ammo"') and x.contains('"on"')) and str(net.alert).contains("Your house rules from home"), [sent, net.alert])
	net._guest_message({"t": "players", "list": [], "dm": me, "house": {"use": "on", "ammo": "on"}, "frozen": false})
	ok("…once", sends.call().size() == sent.size(), sends.call())
	net.set_house("mon_init", "each")
	ok("…and what the DM sets there is kept on their own device too", TableNet.saved_house_rule("mon_init") == "each")
	net._tcp = null
	net.stop()
	mv = MapView.new().setup({"id": "dm", "kind": "dm", "identity": {"name": "DM"}, "maps": net.ch.get("maps", [])}, th)
	root.add_child(mv)
	await frames()
	ok("the map's ••• has it for the DM", mv._dm_rules() and mv.find_children("*", "Control", true, false).any(func(c): return str(c.tooltip_text).contains("House rules")))
	mv.queue_free()
	print("house rules: %d failed" % failed if failed else "house rules: all passed")
	quit(1 if failed else 0)
