# Dead enemies (core/bodies.gd; the user's pick D, 2026-12-24: mockups/shots/app/dead-enemies-options.jpg):
# a red ring and a big skull until the next turn starts, then a loot bag where it fell (the DM's screen;
# the players' once the loot is shared, or always by a switch); its card (XP, what it carried, Put back,
# Take it off); the dead in one line of the turn order; the View menu's Loot bag / Stay / Gone; End fight
# asks Fled (XP, no loot), Surrendered (both) or Still fighting (nothing) of each one still standing.
# CC_TABLE_PORTS=-19310 CC_TABLE_CFG=DIR/t.cfg CC_AGENT_FILES=DIR/af godot --headless --path app -s res://tests/bodies_check.gd -- DIR
extends SceneTree

const DmHome := preload("res://ui/dm_home.gd")
const DmDock := preload("res://ui/dm_dock.gd")
const Monsters := preload("res://core/monsters.gd")
const Bodies := preload("res://core/bodies.gd")
const Rewards := preload("res://core/rewards.gd")
const Loot := preload("res://core/loot.gd")

var fails := 0

func ok(what: String, good: bool, got = "") -> void:
	print(("PASS " if good else "FAIL ") + what + ("" if good else "  got: " + str(got)))
	if not good:
		fails += 1

func eq(what: String, got, want) -> void:
	ok(what, JSON.stringify(got) == JSON.stringify(want), "%s, want %s" % [got, want])

func _initialize() -> void:
	_run.call_deferred()

func _frames(n := 4) -> void:
	for i in n:
		await process_frame

static func labels(n) -> Array:
	if n == null or not is_instance_valid(n):
		return []
	return n.find_children("*", "Label", true, false).filter(func(l): return l.is_visible_in_tree()).map(func(l): return l.text)

static func tap(c) -> void:
	if c == null or not is_instance_valid(c):
		return
	for down in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = down
		ev.global_position = c.get_global_rect().get_center()
		c.gui_input.emit(ev)

static func panel_of(root_, text: String) -> Control:
	if root_ == null or not is_instance_valid(root_):
		return null
	for l in root_.find_children("*", "Label", true, false):
		if l.is_visible_in_tree() and l.text == text:
			var p: Node = l
			while p != null and not (p is PanelContainer):
				p = p.get_parent()
			return p
	return null

# The DM's screen, hosting: two goblins, a bandit captain, a wolf and a named NPC; Holt and Mira at the
# table. {home, tu, net, mv}. Also used by tests/render_bodies.gd.
static func table(tree: SceneTree, dir: String, size: Vector2i, theme := "obsidian", into: Viewport = null, phone := false) -> Dictionary:
	var pic := ""
	DirAccess.make_dir_recursive_absolute(dir.path_join("mon"))
	DmDock.PREFS = dir.path_join("app.cfg")
	DmHome.PATH = dir.path_join("dm.json")
	Monsters.dir = dir.path_join("mon")
	if pic == "":
		var img := Image.create(560, 320, false, Image.FORMAT_RGB8)
		img.fill(Color(0.36, 0.32, 0.27))
		for x in range(0, 560, 40):
			img.fill_rect(Rect2i(x, 0, 1, 320), Color(0.42, 0.38, 0.33))
		for y in range(0, 320, 40):
			img.fill_rect(Rect2i(0, y, 560, 1), Color(0.42, 0.38, 0.33))
		pic = dir.path_join("m.jpg")
		img.save_jpg(pic)
	var f := FileAccess.open(DmHome.PATH, FileAccess.WRITE)
	f.store_string(JSON.stringify({"id": "dm", "kind": "dm", "identity": {"name": "Dungeon Master"}, "display": {"theme": theme},
		"maps": [{"map": pic, "at": "2026-12-24 10:00:00", "grid": {"x": 0, "y": 0, "w": 1.0 / 14, "h": 1.0 / 8, "across": 14, "down": 8}, "tokens": [
			{"name": "Fenna (Goblin)", "art": "goblin", "ed": "2014", "c": 5, "r": 3, "id": "g1", "hp": 7, "hp_max": 7},
			{"name": "Osk (Goblin)", "art": "goblin", "ed": "2014", "c": 8, "r": 5, "id": "g2", "hp": 7, "hp_max": 7},
			{"name": "Kenny (Bandit Captain)", "art": "bandit-captain", "ed": "2014", "c": 10, "r": 3, "id": "bc", "hp": 65, "hp_max": 65},
			{"name": "Wolf", "art": "wolf", "ed": "2014", "c": 10, "r": 6, "id": "wo", "hp": 11, "hp_max": 11},
			{"name": "Sana", "art": "scout", "ed": "2014", "npc": "n1", "c": 2, "r": 6, "id": "np", "hp": 16, "hp_max": 16},
			{"name": "Holt", "c": 3, "r": 3, "id": "ho", "owner": "dev-ho", "color": "#5a96f0"},
			{"name": "Mira", "c": 6, "r": 5, "id": "mi", "owner": "dev-mi", "color": "#c86ad2"}]}]}))
	f.close()
	var home: Control = DmHome.new().setup(load("res://core/storage.gd").new(dir.path_join("chars")))
	home.size = Vector2(size)
	home.phone = phone
	if into == null:
		tree.root.size = size
		into = tree.root
	into.add_child(home)
	var tu: Control = load("res://ui/turn_ui.gd").new()
	into.add_child(tu)
	tu.set_character({}, theme)
	tu.active = true
	for i in 4:
		await tree.process_frame
	var net = load("res://core/table_net.gd").get_net(tree)
	home._host()
	for i in 4:
		await tree.process_frame
	net.process_mode = Node.PROCESS_MODE_DISABLED  # no real phones to poll
	for k in 2:
		net.peers[90 + k] = {"tcp": null, "state": "in", "device": ["dev-ho", "dev-mi"][k], "name": ["Holt", "Mira"][k], "char": "", "out": []}
	home.mv._start_fight()
	for i in 4:
		await tree.process_frame
	for p in [["ho", 18], ["g1", 15], ["bc", 12], ["mi", 10], ["g2", 8], ["wo", 6], ["np", 4]]:
		net.fight_op({"op": "init", "id": p[0], "total": p[1]})
	net.fight_op({"op": "next"})
	for i in 8:
		await tree.process_frame
	return {"home": home, "tu": tu, "net": net, "mv": home.mv}

static var _now := 100000
# The table's clock, a moment on (ms).
static func tick(net, ms := 600) -> void:
	_now += ms
	net._body_tick(_now)

func _run() -> void:
	if OS.get_environment("CC_TABLE_PORTS") == "" or OS.get_environment("CC_AGENT_FILES") == "":
		print("FAIL set CC_TABLE_PORTS and CC_AGENT_FILES, so this check meets no real table and keeps out of the app's own chats")
		quit(1)
		return
	_rules()
	var dir: String = OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args().size() else "/tmp/cc-bodies"
	var w: Dictionary = await table(self, dir, Vector2i(1465, 915))
	var net = w.net
	var mv = w.mv
	var tu = w.tu
	var tok := func(id: String) -> Dictionary: return net.table_token(id)
	var i_of := func(id: String) -> int: return mv._token_index(id)
	var seen_as := func(id: String) -> Array: return [Bodies.look(tok.call(id), true), Bodies.look(tok.call(id), false)]

	# ---- it falls, and the next turn starts ----
	net.hurt_token("g1", 9, "Longsword (Holt)")
	tick(net)
	tick(net, 60000)
	eq("Fenna falls on Holt's turn: a skull for everyone, however long the turn takes", [seen_as.call("g1"), mv._body(i_of.call("g1"))], [["skull", "skull"], "skull"])
	await _frames(6)
	ok("…still a row of its own in the turn order", labels(tu._tracker).has("Fenna (Goblin)") and tu._tracker.find_child("DeadRow", true, false) == null, labels(tu._tracker))
	net.fight_op({"op": "next"})
	tick(net)
	eq("the next turn starts: a loot bag on the DM's screen, nothing on the players'", [str(net.fight.cur) != "ho", seen_as.call("g1")], [true, ["bag", "gone"]])
	ok("…its token still in the map's list, so the rewards and an Undo find it", tok.call("g1").size() > 0 and int(tok.call("g1").hp) == 0)
	await _frames(6)
	var dr = tu._tracker.find_child("DeadRow", true, false)
	ok("the turn order: one line, \"1 dead · 50 XP\", and no row for Fenna", labels(dr).has("1 dead · 50 XP") and not labels(tu._tracker).has("Fenna (Goblin)"), labels(tu._tracker))
	tap(dr)
	await _frames(6)
	ok("…a tap shows her row, another hides it", labels(tu._tracker).has("Fenna (Goblin)"), labels(tu._tracker))
	tap(tu._tracker.find_child("DeadRow", true, false))
	await _frames(6)
	ok("…hidden again", not labels(tu._tracker).has("Fenna (Goblin)"))
	net.dm = "dev-ho"
	var plain: Control = tu._dead_row([{"art": "goblin", "ed": "2014"}])
	root.add_child(plain)
	eq("a player's line says no XP", labels(plain)[0], "1 dead")
	plain.queue_free()
	net.dm = ""

	# ---- on the map ----
	var at: Vector2 = mv._token_pos(i_of.call("g1"), tok.call("g1"), mv._bench())
	eq("a tap where she fell: the bag", mv._token_at(at), i_of.call("g1"))
	var ho: Dictionary = tok.call("ho")
	var ho_at := [ho.c, ho.r]
	ho.c = 5
	ho.r = 3
	eq("…with Holt standing on it: Holt", mv._token_at(at), i_of.call("ho"))
	ho.c = ho_at[0]
	ho.r = ho_at[1]
	# A bag later in the list than the one standing on it (the wolf's, for a moment, under Osk).
	var wo: Dictionary = tok.call("wo")
	var os: Dictionary = tok.call("g2")
	var was := [wo.hp, os.c, os.r]
	wo.hp = 0
	wo["body"] = "bag"
	os.c = wo.c
	os.r = wo.r
	eq("…and a bag drawn after them is still under them", mv._token_at(mv._token_pos(i_of.call("wo"), wo, mv._bench())), i_of.call("g2"))
	wo.hp = was[0]
	wo.erase("body")
	os.c = was[1]
	os.r = was[2]
	mv._sel = i_of.call("g1")
	mv._show_token_bar()
	await _frames(4)
	var card = mv.find_child("BagCard", true, false)
	ok("the DM taps it: her card, XP and what she carried", card != null and labels(card).has("Dead · 50 XP") and labels(card).any(func(x): return x.to_lower() == "scimitar") and labels(card).any(func(x): return x.to_lower() == "shortbow"), labels(card))
	tap(card.find_child("FullCard", true, false) if card != null else null)
	await _frames(4)
	ok("…Full card: her stat block, to heal her", mv.find_child("BagCard", true, false) == null and mv.card_shown() and labels(mv._card_node).any(func(x): return x.contains("CR ")), labels(mv))
	mv._sel = -1
	mv._show_token_bar()
	mv._sel = i_of.call("g1")
	mv._show_token_bar()
	await _frames(4)
	card = mv.find_child("BagCard", true, false)
	tap(card.find_child("PutBack", true, false) if card != null else null)
	net.fight_op({"op": "next"})
	tick(net)
	tick(net)
	eq("Put back: her token with its skull, and it stays that way", [str(tok.call("g1").body), seen_as.call("g1")], ["stay", ["skull", "skull"]])
	net.hurt_token("g1", -4, "Undo")
	tick(net)
	eq("an Undo (or healing): on her feet, nothing left of the bag", [seen_as.call("g1"), str(tok.call("g1").get("body", ""))], [["", ""], ""])
	net.hurt_token("g1", 9, "Longsword (Holt)")
	tick(net)
	net.fight_op({"op": "next"})
	tick(net)
	eq("down again later: a bag again", seen_as.call("g1"), ["bag", "gone"])
	net.bodies_put({"g1": "off"})
	tick(net)
	eq("Take it off: gone from every screen, and it stays gone", [seen_as.call("g1"), mv._fog_hides(i_of.call("g1")), mv._token_at(at)], [["gone", "gone"], true, -1])
	ok("…but no secret: the turn order still knows her name", not mv.fog_hides_id("g1"))
	mv._view_pop()
	await _frames(4)
	var vp = mv.find_child("ViewPopover", true, false)
	ok("the View menu: Dead enemies, Loot bag / Stay / Gone, and Bring back 1", vp != null and labels(vp).has("Dead enemies") and labels(vp).has("Bring back 1 off the map")
		and vp.find_child("DeadWay_bag", true, false) != null and vp.find_child("DeadWay_stay", true, false) != null and vp.find_child("DeadWay_gone", true, false) != null, labels(vp))
	tap(vp.find_child("BringBack", true, false) if vp != null else null)
	await _frames(4)
	eq("…Bring back: her skull again", seen_as.call("g1"), ["skull", "skull"])
	net.bodies_put({"g1": "bag"})

	# ---- the DM's switches ----
	vp = mv.find_child("ViewPopover", true, false)
	tap(vp.find_child("BagsSeenChip", true, false) if vp != null else null)
	tick(net)
	eq("Players see the bags: Always", [Bodies.players_see(), seen_as.call("g1")], [true, ["bag", "bag"]])
	# A player's own screen (the DM's role lent to Holt for a moment).
	net.dm = "dev-ho"
	mv._sel = i_of.call("g1")
	mv._show_token_bar()
	await _frames(2)
	ok("a player taps an open bag: the DM shares it out; no card, no Attack", labels(mv._card_node).any(func(x): return x.contains("the DM shares it out")) and mv.find_child("BagCard", true, false) == null, labels(mv._card_node))
	tok.call("ho")["me"] = true
	eq("nobody can aim at a bag (the wolf, yes)", [mv._can_aim(i_of.call("g1")), mv._can_aim(i_of.call("wo"))], [false, true])
	tok.call("ho").erase("me")
	tok.call("g1")["body"] = "bag"
	eq("…a bag that's the DM's alone isn't on the player's map at all", [mv._body(i_of.call("g1")), mv._fog_hides(i_of.call("g1")), mv._token_at(at)], ["gone", true, -1])
	net.dm = ""
	mv._sel = -1
	mv._show_token_bar()
	Bodies.set_players_see(false)
	tick(net)
	eq("…back: the DM's alone", seen_as.call("g1"), ["bag", "gone"])
	Bodies.set_way("stay")
	tick(net)
	eq("Stay: the skull, for everyone", seen_as.call("g1"), ["skull", "skull"])
	Bodies.set_way("gone")
	tick(net)
	eq("Gone: off every screen", seen_as.call("g1"), ["gone", "gone"])
	Bodies.set_way("bag")
	tick(net)
	eq("Loot bag again", seen_as.call("g1"), ["bag", "gone"])
	# The DM's own NPC may be saved yet: her skull stays.
	net.hurt_token("np", 20, "Bite")
	tick(net)
	net.fight_op({"op": "next"})
	tick(net)
	eq("an NPC of the DM's keeps her skull", seen_as.call("np"), ["skull", "skull"])
	net.hurt_token("np", -20, "Undo")
	tick(net)

	# ---- a DM who isn't the host, and the players' copies ----
	eq("the players' phones get it with the token", net._tokens_for_guests(net.host_rec()).filter(func(x): return str(x.id) == "g1").map(func(x): return str(x.get("body", ""))), ["bag"])
	net._dm_tokens([{"id": "g1", "c": 5, "r": 3, "body": "open"}], [])
	eq("a guest DM's change reaches the host", str(tok.call("g1").get("body", "")), "open")
	net._dm_tokens([{"id": "g1", "c": 5, "r": 3, "body": ""}], [])
	eq("…and \"\" takes it away", tok.call("g1").has("body"), false)
	net._dm_tokens([{"id": "g1", "c": 5, "r": 3, "body": "<b>"}], [])
	eq("…a word it doesn't know, never", tok.call("g1").has("body"), false)
	eq("what the guest DM's device sends: \"\" too", net.dm_send({"id": "g1", "c": 1, "r": 1, "body": "bag"}, {"id": "g1", "c": 1, "r": 1, "body": ""}).get("body"), "")
	net.bodies_put({"g1": "bag"})

	# ---- End fight with some still standing ----
	net.combat_log.append({"k": "hit", "from": "Bow (Mira)", "by_dev": "dev-mi", "to": "Fenna (Goblin)", "to_id": "g1", "taken": 7, "at": Time.get_unix_time_from_system()})
	tu._end_fight()
	await _frames(4)
	var pop = tu._pop
	ok("End fight: the dead in one line, a choice for each still standing", labels(pop).has("Fenna") and labels(pop).has("Dead · 50 XP") and pop.find_child("Fate_bc_fled", true, false) != null
		and pop.find_child("Fate_g2_surrendered", true, false) != null and pop.find_child("Fate_wo_fighting", true, false) != null, labels(pop))
	var sum0 := str(pop.find_child("ToShare", true, false).text)
	tap(pop.find_child("Fate_bc_fled", true, false))
	await _frames(2)
	tap(pop.find_child("Fate_g2_surrendered", true, false))
	await _frames(2)
	var sum1 := str(pop.find_child("ToShare", true, false).text)
	var gear: int = Loot.gear_of(Monsters.stats("goblin", "")).size()
	eq("50 XP for Fenna alone; Kenny fled (450) and Osk surrendered (50): 550 XP, and two goblins' gear, not Kenny's",
		[sum0, sum1], ["50 XP and %d items to share" % gear, "550 XP and %d items to share" % (gear * 2)])
	tap(panel_of(pop, "Not yet"))
	await _frames(2)
	tu._end_fight()
	await _frames(4)
	pop = tu._pop
	eq("Not yet, and End again: the choices are kept", str(pop.find_child("ToShare", true, false).text), sum1)
	tap(panel_of(pop, "End and share ›"))
	await _frames(8)
	var rec: Dictionary = net.rewards()[-1] if net.rewards().size() else {}
	var by := {}
	for fo in rec.get("foes", []):
		by[str(fo.id)] = [fo.get("on", false), str(fo.get("fate", "-"))]
	eq("the fight's over; its record: Fenna beaten, Kenny fled, Osk surrendered, the wolf and Sana nothing", [net.in_fight(), by.get("g1"), by.get("bc"), by.get("g2"), by.get("wo"), by.get("np")],
		[false, [true, "-"], [true, "fled"], [true, "surrendered"], [false, ""], [false, ""]])
	eq("550 XP, and no gear of Kenny's", [Rewards.total_xp(rec), rec.get("pool", []).any(func(g): return str(g.get("src", "")).contains("Kenny"))], [550, false])
	ok("Kenny is off the map, and it says so with an Undo", tok.call("bc").is_empty() and str(net.alert.get("text", "")).contains("Off the map: Kenny.") and net.aims_undo.is_valid(), net.alert)
	ok("Rewards opened on it, with the same choice for those who stood", mv.get_node_or_null("RewardsLog") != null and mv.get_node("RewardsLog").find_child("Fate_bc_fled", true, false) != null)
	var drawer: Control = mv.get_node("RewardsLog").get_child(0)
	ok("Rewards fits a phone (290 wide), and the map's + and − are under it", drawer.get_combined_minimum_size().x <= 290 * load("res://ui/kit.gd").S and mv._zoom_box.get_index() < mv.get_node("RewardsLog").get_index(), [drawer.get_combined_minimum_size().x, mv._zoom_box.get_index(), mv.get_node("RewardsLog").get_index()])
	net.aims_undo.call()
	eq("Undo: Kenny back where they stood", [int(tok.call("bc").get("c", -1)), int(tok.call("bc").get("hp", 0))], [10, 65])
	# Later, with the Undo gone: Rewards takes Kenny off again, or puts them back, fled or not.
	var in_rw := func(n: String): return mv.get_node("RewardsLog").find_child(n, true, false)
	tap(in_rw.call("Fate_bc_fled"))
	await _frames(2)
	eq("Fled in Rewards: off the map, with a way back", [tok.call("bc").is_empty(), in_rw.call("FledBack_bc") != null], [true, true])
	tap(in_rw.call("FledBack_bc"))
	await _frames(2)
	eq("Put it back on the map: Kenny's there, the 450 XP still count", [int(tok.call("bc").get("hp", 0)), Rewards.total_xp(rec), in_rw.call("FledBack_bc") == null], [65, 550, true])
	tap(in_rw.call("Fate_bc_fled"))
	await _frames(2)
	var up: String = net.shared_file
	net.shared_file = "other.jpg"
	eq("…on another map there's no way back to this one", net.fled_here(rec.foes.filter(func(x): return x.id == "bc")[0]), false)
	net.shared_file = up
	tap(in_rw.call("Fate_bc_fighting"))
	eq("Still fighting: back where they stood", [int(tok.call("bc").get("c", -1)), rec.foes.any(func(x): return x.has("off"))], [10, false])
	eq("the DM changes their mind in Rewards: nothing for Kenny", Rewards.total_xp(rec), 100)
	tick(net)
	eq("the fight over, Fenna's bag waits for the loot", seen_as.call("g1"), ["bag", "gone"])

	# ---- the loot's shared: the players see the bag, then it's gone ----
	net.give_reward(str(rec.id))
	net.claim_start(str(rec.id))
	rec["given_at"] = Time.get_unix_time_from_system() - 60.0
	tick(net)
	eq("the loot's being shared: everyone sees the bag", [net.claim.get("on", false), seen_as.call("g1")], [true, ["bag", "bag"]])
	net.claim_op({"op": "end"})
	tick(net)
	tick(net)
	eq("shared out: the bag's gone, and stays gone", seen_as.call("g1"), ["gone", "gone"])

	# ---- outside a fight; End only ----
	net.hurt_token("wo", 20, "a trap")
	tick(net)
	tick(net, 3000)
	var soon: Array = seen_as.call("wo")
	tick(net, 4000)
	eq("outside a fight there's no next turn: a skull for 6 seconds, then the bag", [soon, seen_as.call("wo")], [["skull", "skull"], ["bag", "gone"]])
	load("res://ui/rewards_log.gd").toggle(mv, false)
	await _frames(4)
	var FP = load("res://ui/fight_pick.gd")
	var p: Control = FP.open(mv)
	eq("the next Fight! leaves the dead out", [p.picked.has("wo"), p.picked.has("g1"), p.picked.has("g2")], [false, false, true])
	p._finish()
	mv._start_fight()
	await _frames(4)
	mv._tokens().append({"name": "Ruk (Goblin)", "art": "goblin", "ed": "2014", "c": 12, "r": 2, "id": "g3", "hp": 7, "hp_max": 7})
	mv._changed()
	net._fight_follow()
	for x in [["ho", 18], ["mi", 10], ["g2", 8], ["bc", 5], ["np", 4], ["g3", 3]]:
		net.fight_op({"op": "init", "id": x[0], "total": x[1]})
	net.fight_op({"op": "next"})
	await _frames(4)
	var left := Node.get_orphan_node_ids().size()
	tu._end_fight()
	await _frames(4)
	tu._close_pop()
	await _frames(4)
	ok("End the fight with nothing to share yet, then Not yet: nothing left behind", Node.get_orphan_node_ids().size() <= left, Node.get_orphan_node_ids().size() - left)
	tu._end_fight()
	await _frames(4)
	tap(tu._pop.find_child("Fate_all_surrendered", true, false))
	await _frames(2)
	ok("All still standing: one tap for the lot, but not the DM's NPC, who may be a friend", str(tu._pop.find_child("ToShare", true, false).text).begins_with("550 XP"), labels(tu._pop))
	var many: int = net.rewards().size()
	tap(panel_of(tu._pop, "End only"))
	await _frames(8)
	eq("End only: the record's made, Rewards doesn't open by itself", [net.rewards().size(), mv.get_node_or_null("RewardsLog") == null, net.quiet_end], [many + 1, true, false])
	# ---- thrown away; a map that comes up with old bodies ----
	tick(net)
	tick(net, 9000)
	eq("the wolf lived through the fight whose loot is out, and died later: its bag still lies there", seen_as.call("wo"), ["bag", "gone"])
	var junk := {"id": "junk", "given": false, "foes": [{"id": "wo", "on": true, "xp": 50}], "who": []}
	net.rewards().append(junk)
	tick(net)
	net.reward_drop(junk)
	tick(net)
	tick(net, 9000)
	eq("Throw away: the record and the bag are gone, and stay gone", [net.reward("junk"), seen_as.call("wo")], [{}, ["gone", "gone"]])
	tok.call("wo").erase("body")
	net._body_file = "?"
	tick(net)
	tick(net, 9000)
	eq("a body that was on the map before it came up stays as it was", seen_as.call("wo"), ["skull", "skull"])
	net.bodies_again()
	tick(net, 9000)
	eq("…until the DM taps the setting: it counts for all of them", seen_as.call("wo"), ["bag", "gone"])
	print("bodies: %d failed" % fails)
	quit(1 if fails else 0)

func _rules() -> void:
	var g := {"art": "goblin", "hp": 0}
	eq("who counts: a monster at 0 HP; not a player's token, a summons, or one still up", [Bodies.fallen(g), Bodies.fallen({"art": "goblin", "hp": 0, "owner": "d"}),
		Bodies.fallen({"art": "goblin", "hp": 0, "of": "d"}), Bodies.fallen({"art": "goblin", "hp": 1}), Bodies.fallen({"art": "goblin"})], [true, false, false, false, false])
	eq("switched off by default: Loot bag, the DM's alone", [Bodies.way(), Bodies.players_see()], ["bag", false])
	var fo := func(id: String, art: String, fate) -> Dictionary: return {"id": id, "name": id, "art": art, "xp": 50, "on": true, "dmg": {}, "fate": fate}
	var six := []
	for k in 6:
		six.append(fo.call("g%d" % k, "goblin", "fled" if k > 1 else "surrendered"))
	var pool := Loot.build({"foes": six})
	eq("six goblins, four fled: two sets of gear, and no random drops for those that got away", [pool.filter(func(e): return e.kind == "gear").all(func(e): return int(e.qty) == 2),
		pool.filter(func(e): return e.kind == "drop").size()], [true, 0])
	six[2].fate = "surrendered"
	eq("…one more surrendered: three sets and a drop", [Loot.refresh({"foes": six, "pool": pool}).filter(func(e): return e.kind == "gear").all(func(e): return int(e.qty) == 3),
		Loot.refresh({"foes": six, "pool": pool}).filter(func(e): return e.kind == "drop").size()], [true, 1])
