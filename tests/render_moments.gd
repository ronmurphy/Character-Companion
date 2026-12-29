# Pictures of the heart on a moment (ui/moments.gd, the user's picks of 2026-12-24): a player's bar on their
# turn, on another's, folded; the card; the History with hearts (a player's and the DM's); the table's menu.
# godot-offscreen.sh 1600x1000 env HOME=/tmp/x … godot --path . -s res://tests/render_moments.gd -- OUT.png WHAT WxH [SCALE] [THEME]
# WHAT: turn surge busy wait fold down card some history historydm naturals naturalsdm menu listwait tablecard nights nightsdm. W x H in the app's units; SCALE 2 for a sharper picture.
extends SceneTree

const K := preload("res://ui/kit.gd")
const Check := preload("res://tests/help_out_check.gd")
const Themes := preload("res://ui/themes.gd")
const Fight := preload("res://core/fight.gd")

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	OS.low_processor_usage_mode = false
	var a := OS.get_cmdline_user_args()
	var what: String = a[1]
	K.S = float(a[3]) if a.size() > 3 else 2.0
	var th: String = a[4] if a.size() > 4 else "obsidian"
	var t: Dictionary = Themes.get_theme(th)
	var dir: String = a[0].get_base_dir()
	load("res://ui/dm_dock.gd").PREFS = dir.path_join("render-%s.cfg" % what)
	var vp := SubViewport.new()
	vp.size = Vector2i(Vector2(int(a[2].get_slice("x", 0)), int(a[2].get_slice("x", 1))) * K.S)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	root.size = vp.size
	var dm := what.ends_with("dm")
	var img := Image.create(960, 640, false, Image.FORMAT_RGB8)
	img.fill(Color(0.36, 0.32, 0.27))
	for x in range(0, 960, 40):
		img.fill_rect(Rect2i(x, 0, 1, 640), Color(0.29, 0.26, 0.22))
	for y in range(0, 640, 40):
		img.fill_rect(Rect2i(0, y, 960, 1), Color(0.29, 0.26, 0.22))
	var pic := dir.path_join("render-%s.png" % what)
	img.save_png(pic)
	var maps := [{"map": pic, "table": true, "named": true, "name": "Cellar", "grid": {"x": 0.0, "y": 0.0, "w": 1.0 / 24, "h": 1.0 / 16, "across": 24, "down": 16, "feet": 5},
		"tokens": [{"id": "p1", "name": "Holt", "owner": "dev-holt", "me": not dm, "color": "#5a96f0", "c": 9, "r": 8}, {"id": "p2", "name": "Eri", "owner": "dev-eri", "color": "#c86ed2", "c": 7, "r": 6},
			{"id": "p3", "name": "Mira", "owner": "dev-mira", "color": "#4fb36b", "c": 6, "r": 9},
			{"id": "g1", "name": "Bandit", "art": "bandit", "ed": "2024", "c": 11, "r": 8, "hp": 4, "hp_max": 11}, {"id": "g2", "name": "Bandit Captain", "art": "bandit-captain", "ed": "2024", "c": 13, "r": 6, "hp": 30, "hp_max": 52}]}]
	var ch: Dictionary = Check.new().who("Holt", "2024", {"display": {"theme": th}})
	ch["maps"] = maps
	if what in ["surge", "busy"]:  # a level 20 fighter, eight attacks; a turn with all it can hold
		ch["classes"] = [{"name": "Fighter", "level": 20, "hitDie": 10}]
		ch["features"] = [{"name": "Three Extra Attacks" if what == "surge" else "Extra Attack"}, {"name": "Action Surge (1 use)"}]
	if dm:
		ch = {"id": "dm", "kind": "dm", "identity": {"name": "Morrow"}, "display": {"theme": th}, "maps": maps}
	var net = load("res://core/table_net.gd").get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	OS.set_environment("CC_TABLE_ID", "dev-dm" if dm else "dev-holt")
	net.role = "guest"
	net.status = "At Morrow's table"
	net.table_name = "Morrow's table"
	net._dm = "dev-dm"
	net._guest_players = [{"name": "Morrow", "id": "dev-dm", "dm": true, "host": true}, {"name": "Holt", "id": "dev-holt"}, {"name": "Eri", "id": "dev-eri"}, {"name": "Mira", "id": "dev-mira"}].map(func(p): return p.merged({"device": "Phone"}))
	net.ch = ch
	net.shared_file = load("res://core/map_photo.gd").map_file(maps[0])
	var f := Fight.start(maps[0].tokens, net.my_id())
	for x in [["p1", 18], ["g1", 15], ["p2", 12], ["p3", 10], ["g2", 7]]:
		Fight.entry(f, x[0])["init"] = x[1]
	f["round"] = 2
	f["cur"] = "p2" if what in ["wait", "listwait"] else "p1"
	net.fight = f
	var CL = load("res://ui/combat_log.gd")
	net.combat_log = [
		{"id": "l1", "k": "fight", "text": "Round 2"},
		{"id": "l2", "k": "hit", "from": "Bandit Captain", "from_id": "g2", "art": "bandit-captain", "to": "Eri", "to_id": "p2", "to_dev": "dev-eri", "taken": 9, "type": "slashing", "hp": 5, "hp_max": 31,
			"rolls": [CL.roll("to hit", "d20 (17) + 5 = 22", "AC 14", false, true)]},
		{"id": "l3", "k": "heal", "who": "Mira", "to": "Eri", "what": "Cure Wounds", "n": 11, "got": 11, "hp": 16, "hp_max": 31, "to_dev": "dev-eri"},
		{"id": "l4", "k": "check", "who": "Eri", "what": "Persuasion", "total": 24, "said": "natural 20", "at": 1.0, "rolls": [CL.roll("", "d20 (20) + 4 = 24")]},
		{"id": "l5", "k": "hit", "from": "Longsword (Holt)", "to": "Bandit", "to_id": "g1", "art": "bandit", "taken": 7, "type": "slashing", "monster": true, "hp": 4, "hp_max": 11, "crit": true,
			"rolls": [CL.roll("to hit", "d20 (20) + 5 = 25", "AC 12"), CL.roll("damage", "2d8 (1, 3) + 3 = 7 slashing")]}]
	if what.begins_with("history") or what == "some":
		net.combat_log.append_array([
			{"id": "m1", "k": "mark", "by": "Eri", "dev": "dev-eri", "of": "l4", "about": "Eri: Persuasion", "text": "talked the captain into buying his own sword back"},
			{"id": "m2", "k": "mark", "by": "Holt", "dev": "dev-holt", "of": "l5", "about": "Longsword (Holt) → Bandit", "text": "right through the soup pot"},
			{"id": "m3", "k": "mark", "by": "Mira", "dev": "dev-mira", "of": "l5", "about": "Longsword (Holt) → Bandit", "text": ""},
			{"id": "m4", "k": "mark", "by": "Holt", "dev": "dev-holt", "of": "", "text": "the cat knocked the dice off the table"}])
	if what.begins_with("naturals"):  # a natural 20 or 1: a heart by itself (core/naturals.gd)
		net.combat_log = [
			{"id": "n1", "k": "hit", "from": "Longsword (Eri)", "by_dev": "dev-eri", "to": "Bandit", "to_id": "g1", "art": "bandit", "miss": true, "monster": true, "rolls": [CL.roll("to hit", "d20 (6) + 5 = 11").merged({"d": 6})]},
			{"id": "n2", "k": "heal", "who": "Holt", "to": "Eri", "what": "Cure Wounds", "n": 5, "got": 5, "hp": 16, "hp_max": 31, "to_dev": "dev-eri"},
			{"id": "n3", "k": "check", "who": "Mira", "dev": "dev-mira", "what": "Stealth", "total": 4, "nat": 1, "rolls": [CL.roll("", "d20 (1) + 3 = 4  natural 1")]},
			{"id": "n4", "k": "hit", "from": "Longsword (Eri)", "by_dev": "dev-eri", "to": "Bandit Captain", "to_id": "g2", "art": "bandit-captain", "taken": 14, "type": "slashing", "monster": true, "hp": 16, "hp_max": 52,
				"rolls": [CL.roll("to hit", "d20 (20) + 5 = 25  natural 20!").merged({"d": 20}), CL.roll("damage", "2d8 (6, 5) + 3 = 14 slashing")]},
			{"id": "n5", "k": "hit", "from": "Longsword (Holt)", "by_dev": "dev-holt", "to": "Bandit Captain", "to_id": "g2", "art": "bandit-captain", "taken": 16, "type": "slashing", "monster": true, "hp": 0, "hp_max": 52, "down": true,
				"rolls": [CL.roll("to hit", "d20 (20) + 5 = 25  natural 20!").merged({"d": 20})]},
			{"id": "m1", "k": "mark", "by": "Holt", "dev": "dev-holt", "of": "n2", "people": ["Holt"], "way": "said", "text": "Walk it off."},
			{"id": "m2", "k": "mark", "by": "Mira", "dev": "dev-mira", "of": "n5", "people": ["Holt"], "way": "did", "text": "right through the soup pot"}]
	var on_map := what in ["history", "historydm", "naturals", "naturalsdm", "menu", "listwait"]
	var bg := ColorRect.new()
	bg.color = t.bg.fill
	K.full(bg)
	vp.add_child(bg)
	var mv = null
	if on_map:
		mv = load("res://ui/map_view.gd").new().setup(ch, t)
		vp.add_child(mv)
		mv.size = Vector2(vp.size)
	else:
		var sh = load("res://ui/sheet.gd").new().setup(ch)
		vp.add_child(sh)
		sh.size = Vector2(vp.size)
	var tu = load("res://ui/turn_ui.gd").new()
	vp.add_child(tu)
	tu.size = Vector2(vp.size)
	tu.set_character(ch, th)
	tu.active = true
	if what == "down":
		ch.state["damage"] = 999
	for i in 8:
		await process_frame
	if what in ["surge", "busy"]:
		if what == "surge":
			net.turn_use("surge", "Action Surge")
		else:
			load("res://core/play.gd").set_condition(ch, "Prone", true)
			Fight.entry(f, "g1")["conds"] = [{"n": "Grappled"}]
			Fight.entry(f, "g1")["src"] = {"Grappled": {"id": "p1", "gap": 1}}
		net.turn_use("attack")
		tu._kit_for = ""
		tu.mark_dirty()
	if what == "fold":
		tu._folded = true
		tu.mark_dirty()
	if what == "listwait":
		tu._set_tracker("list")
		tu.mark_dirty()
	if what.begins_with("nights"):
		# Made-up nights in the check's own folder (CC_HISTORY_DIR).
		var PH = load("res://core/play_history.gd")
		DirAccess.make_dir_recursive_absolute(PH.dir())
		for x in [["2026-12-25 19-30 Morrow's table", 11520.0, 7, 1500000, "dm" if dm else "player"], ["2026-12-18 17-34 Morrow's table", 14040.0, 3, 2100000, "dm"], ["2026-12-11 18-02 Beastly's table", 5400.0, 0, 800000, "player"], ["2026-12-10 09-00 A try", 20.0, 0, 10, "dm"]]:
			var at: String = PH.dir().path_join(x[0] + ".jsonl")
			var fl := FileAccess.open(at, FileAccess.WRITE)
			fl.store_line(JSON.stringify({"k": "start", "t": 0.0, "table": str(x[0]).substr(17), "at": "%sT%s:00" % [str(x[0]).left(10), str(x[0]).substr(11, 5).replace("-", ":")], "eyes": x[4]}))
			for i in int(x[2]):
				fl.store_line(JSON.stringify({"k": "log", "t": 1.0, "e": {"id": "m%d" % i, "k": "mark"}}))
			fl.store_line(JSON.stringify({"k": "end", "t": x[1]}))
			fl.close()
			var mp := FileAccess.open(at.trim_suffix(".jsonl") + ".map-1.jpg", FileAccess.WRITE)
			mp.store_buffer(PackedByteArray([1]))
			mp.seek(int(x[3]))
			mp.store_8(1)
			mp.close()
		load("res://core/agent_prefs.gd").set_values({"kind": "relay", "relay_host": "boston"})
		var N = load("res://ui/nights.gd")
		if not dm:
			PH.set_night(true)
			N.said[PH.dir().path_join("2026-12-18 17-34 Morrow's table.jsonl")] = "On your computer, in the character's folder, in Nights."
		else:
			net.role = "host"
		var c: Control = N.open(self, t, net, ch)
		c.reparent(vp)
		c.size = Vector2(vp.size)
		for p in c.find_children("*", "CenterContainer", false, false):
			p.get_child(0).custom_minimum_size.x = minf(vp.size.x - 24 * K.S, 480 * K.S)
	if what == "tablecard":
		var ms = load("res://ui/table_map.gd").open(vp.get_child(1), t)
		for i in 6:
			await process_frame
		ms.table_card()
	match what:
		"history", "historydm", "naturals", "naturalsdm":
			CL.toggle(mv)
			mv._rebuild_bar()
			if what.begins_with("naturals"):
				tu.hide()  # (the app folds the turn order away as the History opens)
		"menu": mv._table_menu()
		"card", "some", "typing":
			var c: Control = load("res://ui/moments.gd").open(self, t, net)
			c.reparent(vp)
			c.size = Vector2(vp.size)
			c._center.get_child(0).custom_minimum_size.x = minf(vp.size.x - 24 * K.S, 440 * K.S)
			if what != "some":
				c._text.text = "right through the soup pot"
			if what == "typing":  # a phone's keyboard up, half of a sideways screen
				c._text.grab_focus()
				K.keyboard_fake = maxf(215.0, vp.size.y / K.S * 0.33) * K.S
				var kb := ColorRect.new()
				kb.color = Color(0.2, 0.2, 0.22)
				kb.position = Vector2(0, vp.size.y - K.keyboard_fake)
				kb.size = Vector2(vp.size.x, K.keyboard_fake)
				vp.add_child(kb)
	for i in 24:
		await process_frame
	await RenderingServer.frame_post_draw
	vp.get_texture().get_image().save_png(a[0])
	print("wrote ", a[0])
	net.role = ""
	quit()
