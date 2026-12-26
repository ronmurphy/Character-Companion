# The DM's wizard (ui/dm_ask.gd, core/agent_tools.gd's DM part), headless:
# - its tools: table, party, monster and a roll only the DM sees; no sheet, no changes; a player's
#   tools as they were; its own instructions; the relay's `sheet` gives the table;
# - the table as text (the map's monsters with hit points, the fight, the history) and the party (the
#   players' sheets the DM's device has), at a pretend table;
# - on the DM's map: Ask turns it on (the chat in a drawer, the hat), a tap on the hat shuts and opens
#   the chat, History and the chat take turns at the right edge, a long press on the hat puts it away
#   (and Ask in the bar too); the DM screen's "Ask the wizard" opens its page, and × comes back;
# - a player's Ask still opens on the sheet.
# Its own ports and folders: CC_TABLE_PORTS=500 CC_AGENT_FILES=DIR/agent_files godot --headless --path app -s res://tests/dm_ask_check.gd -- DIR
extends SceneTree

const K := preload("res://ui/kit.gd")
const Tools := preload("res://core/agent_tools.gd")
const AgentDesk := preload("res://core/agent_desk.gd")
const DmHome := preload("res://ui/dm_home.gd")
const Sheet := preload("res://ui/sheet.gd")

var fails := 0

func ok(what: String, good: bool, got = "") -> void:
	print(("PASS " if good else "FAIL ") + what + ("" if good else "  got: " + str(got)))
	if not good:
		fails += 1

func _initialize() -> void:
	_run.call_deferred()

func _frames(n := 3) -> void:
	for i in n:
		await process_frame

func _labels(n: Node, text: String) -> Array:
	return n.find_children("*", "Label", true, false).filter(func(x): return x.text == text and x.is_visible_in_tree() and not x.is_queued_for_deletion())

func _press(c: Control, down: bool) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = down
	ev.global_position = c.global_position + Vector2(4, 4)
	c.gui_input.emit(ev)

func _tap(c: Control) -> void:
	_press(c, true)
	_press(c, false)

func _sample() -> Dictionary:
	return JSON.parse_string(JSON.stringify(load("res://tests/test_char.gd").load_char()))

func _run() -> void:
	if OS.get_environment("CC_TABLE_PORTS") == "" or OS.get_environment("CC_AGENT_FILES") == "":
		print("FAIL set CC_TABLE_PORTS and CC_AGENT_FILES, so this check meets no real table and keeps out of the app's own chats")
		quit(1)
		return
	var dir: String = OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args().size() else "/tmp/cc-dm-ask"
	DirAccess.make_dir_recursive_absolute(dir)
	DmHome.PATH = dir.path_join("dm.json")
	load("res://core/monsters.gd").dir = dir.path_join("mon")
	var dm := DmHome.load_profile()

	# ---- the tools ----
	var names: Array = Tools.list_for(dm).map(func(t): return t.name)
	ok("the DM's tools: table, party, monster, roll, rules_lookup, files", ["table", "party", "monster", "roll", "rules_lookup", "files", "journal_write"].all(func(n): return n in names), names)
	ok("no sheet and no changes for the DM", not ("sheet" in names) and not ("propose_change" in names) and not ("check" in names), names)
	var player := _sample()
	ok("a player's tools as they were", Tools.list_for(player).map(func(t): return t.name) == Tools.list().map(func(t): return t.name))
	var sp := Tools.system_prompt(dm)
	ok("the DM's own instructions", sp.contains("Dungeon Master's helper") and sp.contains("`table`") and sp.contains("players can't see this chat"), sp.left(200))
	ok("a player's instructions unchanged", Tools.system_prompt(player).contains("chatting with the player of"))
	var desk = AgentDesk.new()  # not for_character: nothing kept on disk
	desk.ch = dm
	var mon := str(Tools.run(desk, "monster", {"name": "goblin"}).content[0].text)
	ok("monster: the Goblin's stat block", mon.contains("AC 15") and mon.contains("Nimble Escape") and mon.contains("Scimitar") and mon.contains("SRD 5.1"), mon.left(300))
	ok("monster by part of its name", str(Tools.run(desk, "monster", {"name": "owlbe"}).content[0].text).contains("Owlbear"))
	ok("monster without a name: the list", str(Tools.run(desk, "monster", {}).content[0].text).contains("monsters in the app"))
	ok("the DM's propose_change is turned down", Tools.run(desk, "propose_change", {"ops": []}).get("isError", false))
	ok("off a table: no party", str(Tools.run(desk, "party", {}).content[0].text).contains("No players' sheets"))
	var r: Dictionary = Tools.run(desk, "roll", {"expr": "1d20+6", "reason": "Goblin 2 Stealth"})
	ok("a roll for the DM, in the DM's chat", str(r.content[0].text).contains("= ") and desk.messages.size() == 1 and desk.messages[0].who == "roll", desk.messages)

	# ---- at a pretend table: the map, the fight, the history, the party ----
	var net = load("res://core/table_net.gd").get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.role = "host"
	net.ch = dm
	net.table_name = "Morrow's table"
	dm["maps"] = [{"map": dir.path_join("m.jpg"), "at": "2026-12-11 20:00:00", "grid": {"across": 24, "down": 16, "feet": 5},
		"tokens": [{"name": "Goblin 2", "art": "goblin", "c": 12, "r": 8, "id": "g2", "hp": 3}, {"name": "Sela", "c": 11, "r": 9, "id": "p1", "owner": "dev1"}]}]
	net.shared_file = load("res://core/map_photo.gd").map_file(dm.maps[0])
	var sela := _sample()
	sela.identity["name"] = "Sela Ashgrove"
	net.sheets = {"dev1": sela}
	net.fight = {"on": true, "id": "f1", "round": 2, "cur": "g2", "list": [{"id": "p1", "name": "Sela", "init": 17, "conds": [{"n": "Prone", "left": -1}]}, {"id": "g2", "name": "Goblin 2", "init": 12, "conds": []}]}
	net.combat_log = [{"id": "h1", "k": "hit", "from": "Goblin 2", "to": "Sela", "dmg": 5, "type": "piercing", "taken": 5}]
	var tt := str(Tools.run(desk, "table", {}).content[0].text)
	ok("table: the map's goblin with its hit points and AC", tt.contains("Goblin 2 at (12, 8)") and tt.contains("HP 3/7") and tt.contains("AC 15"), tt)
	ok("table: the fight, round 2, the goblin's turn, Sela prone", tt.contains("round 2") and tt.contains("→ Goblin 2") and tt.contains("Prone"), tt)
	ok("table: the history's words", tt.contains("Goblin 2 → Sela") and tt.contains("5 piercing"), tt)
	var pt := str(Tools.run(desk, "party", {}).content[0].text)
	ok("party: Sela in short (AC, HP, passive Perception)", pt.contains("Sela Ashgrove") and pt.contains("AC ") and pt.contains("passive Perception"), pt)
	ok("party with a name: the whole sheet", str(Tools.run(desk, "party", {"name": "sela"}).content[0].text).contains("Abilities:"))
	ok("the relay's sheet: the table and the party", str(Tools.run(desk, "sheet", {}).content[0].text).contains("Goblin 2 at") and str(Tools.run(desk, "sheet", {}).content[0].text).contains("Sela Ashgrove"))
	net.role = ""
	net.fight = {}
	net.combat_log = []
	net.sheets = {}
	dm.erase("maps")

	# ---- on the DM's map ----
	var holder := Control.new()
	root.add_child(holder)
	holder.size = Vector2(1465, 915)
	var img := Image.create(64, 48, false, Image.FORMAT_RGB8)
	img.save_jpg(dir.path_join("m.jpg"))
	var f := FileAccess.open(DmHome.PATH, FileAccess.WRITE)
	f.store_string(JSON.stringify({"id": "dm", "kind": "dm", "identity": {"name": "Dungeon Master"},
		"maps": [{"map": dir.path_join("m.jpg"), "at": "2026-12-11 20:00:00", "grid": {"across": 8, "down": 6}, "tokens": [{"name": "Goblin", "art": "goblin", "c": 3, "r": 2, "id": "g1", "hp": 7}]}]}))
	f.close()
	var home: Control = DmHome.new().setup(load("res://core/storage.gd").new(dir.path_join("chars")))
	holder.add_child(home)
	home.size = holder.size
	await _frames()
	ok("the DM screen has \"Ask the wizard\"", _labels(home, "Ask the wizard").size() == 1)
	# The UI audit's #13 C: one way to a table, named as everywhere else (it was "Host a table as DM"
	# and "Join a table as DM").
	ok("the DM screen's way to a table is one \"Play together\"", _labels(home, "Play together").size() == 1 and _labels(home, "Host a table as DM").is_empty() and _labels(home, "Join a table as DM").is_empty())
	home._open_map()
	await _frames()
	var da: Control = home.get_node_or_null("DmAsk")
	ok("the map has the wizard, put away at first", da != null and not da.is_on() and not is_instance_valid(da._hat))
	var ask_chip := func() -> Control:
		var ls := _labels(home.mv._bar, "Ask") + (_labels(home.mv._rail, "Ask") if is_instance_valid(home.mv._rail) else [])  # the DM's rail
		return ls[0].get_parent().get_parent() if ls.size() else null
	ok("Ask in the map's bar", ask_chip.call() != null)
	_tap(ask_chip.call())
	await _frames()
	ok("Ask: the chat opens in a drawer, the hat on the map", da.is_open() and is_instance_valid(da._hat) and da.is_on() and home.dm.display.ask_hat == true)
	ok("the drawer at the right edge, under the bar", da._card.position.x > holder.size.x / 2 and da._card.position.y >= home.mv._bar.get_global_rect().end.y - 1)
	ok("the hat in the bottom right corner", da._hat.position.x > holder.size.x * 0.8 and da._hat.position.y > holder.size.y * 0.8, da._hat.position)
	ok("Ask lit in the bar", home.mv.ask_on)
	# The UI audit's odd controls: the chat's foot says how to put the wizard away (a tablet shows no
	# tooltips, and only one told of the hold).
	var away: Control = da._card.find_child("PutAway", true, false) if da.is_open() else null
	ok("the chat's foot has Put the wizard away", away != null and _labels(away, "Put the wizard away").size() == 1)
	if away != null:
		_tap(away)
		await _frames()
		ok("…which puts it away: the chat and the hat go, Ask unlit", not da.is_on() and not da.is_open() and not is_instance_valid(da._hat) and not home.mv.ask_on)
		_tap(ask_chip.call())
		await _frames()
		ok("Ask brings it back", da.is_on() and da.is_open())
	await _frames()
	var d2 = AgentDesk.new()
	d2.ch = home.dm
	# (Its name may be the map's own by now, "Rook (Goblin)": seen when the laptop was busy, 2026-12-25.)
	ok("off a table, table reads the map on the screen", str(Tools.run(d2, "table", {}).content[0].text).contains(" at (3, 2) · Goblin, HP 7/7"), Tools.run(d2, "table", {}).content[0].text)
	var ring: Control = da._hat.get_child(0)
	# A drag moves the hat (and isn't a tap); the spot is kept.
	var from: Vector2 = ring.global_position + Vector2(10, 10)
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = true
	ev.global_position = from
	ring.gui_input.emit(ev)
	for k in 5:
		var mm := InputEventMouseMotion.new()
		mm.global_position = from - Vector2(120, 100) * (k + 1) / 5.0
		ring.gui_input.emit(mm)
	ev = ev.duplicate()
	ev.pressed = false
	ev.global_position = from - Vector2(120, 100)
	ring.gui_input.emit(ev)
	await _frames()
	var moved_to: Vector2 = da._hat.position
	ok("a drag moves the hat, and the chat stays open (not a tap)", da.is_open() and home.dm.display.get("ask_hat_at") is Array and moved_to.x < holder.size.x - 150, [moved_to, home.dm.display.get("ask_hat_at")])
	_tap(ask_chip.call())
	await _frames()
	_tap(ask_chip.call())
	await _frames()
	ok("put away and back: the hat where it was dragged", da._hat.position.distance_to(moved_to) < 2.0, [da._hat.position, moved_to])
	# Dragged over the DM's rail (Antigravity, 2026-12-14): it waits right of it, the rail's buttons clear.
	var mrr: Rect2 = home.mv.rail_rect()
	var rr := Rect2(home.mv.global_position + mrr.position - da.global_position, mrr.size) if mrr.size.x > 0 else Rect2()
	if rr.size.x > 0:
		var keep_at = home.dm.display.get("ask_hat_at")
		var hs: float = da.HAT * K.S
		home.dm.display["ask_hat_at"] = [(da.size.x - hs - rr.position.x - 4) / K.S, (da.size.y - hs - rr.position.y - 20) / K.S]
		var hat_at: Vector2 = da._hat_at()
		ok("the hat dragged onto the DM's rail: it waits right of it", hat_at.x >= rr.end.x, [hat_at, rr])
		ok("…and the chat's drawer never reaches over the rail", da._right() - da._drawer_w() >= rr.end.x, [da._right(), da._drawer_w(), rr])
		home.dm.display["ask_hat_at"] = keep_at
	else:
		ok("the DM's rail on a laptop-sized map (for the hat's check)", false)
	ring = da._hat.get_child(0)
	_tap(ring)
	await _frames()
	ok("a tap on the hat shuts the chat; the hat stays", not da.is_open() and is_instance_valid(da._hat))
	_tap(ring)
	await _frames()
	ok("another tap opens it again", da.is_open())
	# History from the bar: the chat shuts (one drawer at a time); Ask's chat back: History shuts.
	net.role = "host"  # History is there at a table
	home.mv._rebuild_bar()
	await _frames()
	var hist := _labels(home.mv._bar, "History") + (_labels(home.mv._rail, "History") if is_instance_valid(home.mv._rail) else [])  # the DM's rail
	if hist.size():
		_tap(hist[0].get_parent().get_parent())
		await _frames()
		ok("History opens, the wizard's chat shuts", home.mv.get_node_or_null("CombatLog") != null and not da.is_open())
		ok("the hat waits beside History", da._hat.position.x + da._hat.size.x <= da._log_card().global_position.x - holder.global_position.x + 1)
		_tap(da._hat.get_child(0))
		await _frames()
		ok("the hat's chat: History shuts", da.is_open() and home.mv.get_node_or_null("CombatLog") == null)
	else:
		ok("History in the bar at a table", false)
	net.role = ""
	# Hold the hat: put away.
	var held: Control = da._hat.get_child(0)
	_press(held, true)
	await create_timer(0.8).timeout
	if is_instance_valid(held):
		_press(held, false)
	await _frames()
	ok("a long press on the hat puts the wizard away (and isn't a tap)", not da.is_on() and not is_instance_valid(da._hat) and not da.is_open() and not home.mv.ask_on)
	_tap(ask_chip.call())
	await _frames()
	_tap(ask_chip.call())
	await _frames()
	ok("Ask in the bar twice: on, then away", not da.is_on() and not is_instance_valid(da._hat) and not da.is_open())
	# The DM screen's page.
	home._home()
	await _frames()
	_tap(_labels(home, "Ask the wizard")[0].get_parent().get_parent().get_parent().get_parent())
	await _frames()
	var page: Control = home.get_node_or_null("DmAsk")
	ok("\"Ask the wizard\" opens the chat on a page", page != null and page.mv == null and is_instance_valid(page.chat) and page.chat.field.placeholder_text.begins_with("Ask about a monster"))
	if page != null and is_instance_valid(page.chat):
		page.chat.host.ask_close()
		await _frames()
		ok("its × comes back to the DM screen", home.get_node_or_null("DmAsk") == null and _labels(home, "Run the game").size() == 1)
	holder.queue_free()

	# ---- a player's Ask, on the sheet ----
	var sh = Sheet.new().setup(_sample())
	var h2 := Control.new()
	root.add_child(h2)
	h2.size = Vector2(412, 915)
	h2.add_child(sh)
	sh.size = h2.size
	await _frames()
	sh._ask_open(false)
	await _frames()
	ok("a player's Ask still opens, about the character", is_instance_valid(sh._chat) and sh._chat.field.placeholder_text.begins_with("Ask about ") and not sh._chat.field.placeholder_text.contains("monster"))
	h2.queue_free()

	print("%d failed" % fails)
	quit(1 if fails else 0)
