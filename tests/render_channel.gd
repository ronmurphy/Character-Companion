# Pictures of a cleric's Channel Divinity (ui/channel.gd) and 2024's Brutal Strike: the window's three uses, the
# DM's cards, the turn's bar and the question after the hit (the user's four picks of 2026-12-24).
# godot-offscreen.sh 1000x700 env HOME=/tmp/x … godot --path . -s res://tests/render_channel.gd -- OUT.png WHAT WxH [SCALE] [THEME]
# A paladin's (core/oath.gd; the pick of 2026-12-25), WHAT: psacred pabjure psense, 2014's punholy psense14, plist
# plist14 (the Action list), pbonus, prow (the tag on the attack), pstatus, pask (radiant?), pdm (Abjure Foes), pcard phorde (Divine Sense's).
# WHAT: list turn spark foe life dm dm14 bar on fold ask order. W x H in the app's units (412x915: a phone).
extends SceneTree

const K := preload("res://ui/kit.gd")
const Check := preload("res://tests/channel_check.gd")
const Themes := preload("res://ui/themes.gd")
const Channel := preload("res://core/channel.gd")
const Effects := preload("res://core/effects.gd")
const Fight := preload("res://core/fight.gd")
const Pal := preload("res://tests/oath_check.gd")
const Oath := preload("res://core/oath.gd")

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	OS.low_processor_usage_mode = false
	var a := OS.get_cmdline_user_args()
	var what: String = a[1]
	K.S = float(a[3]) if a.size() > 3 else 2.0
	var th: String = a[4] if a.size() > 4 else "obsidian"
	var t: Dictionary = Themes.get_theme(th)
	var size := Vector2i(Vector2(int(a[2].get_slice("x", 0)), int(a[2].get_slice("x", 1))) * K.S)
	var vp := SubViewport.new()  # (the window can't be bigger than the screen: it draws here, and pop-ups move in)
	vp.size = size
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	root.size = size
	var net = load("res://core/table_net.gd").get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.save_cb = func(): pass
	var ck = Check.new()
	var barb := what in ["bar", "on", "fold", "ask"]
	var pal := what.begins_with("p")
	var old := what in ["punholy", "psense14", "plist14"]
	var me: Dictionary = Check.barb(17 if what == "ask" else 9) if barb else Check.cleric(7, "2024", ["Preserve Life"])
	if pal:
		me = Pal.pal(9, "2014" if old else "2024", Pal.DEVOTION if old else ["Channel Divinity", "Sacred Weapon", "Abjure Foes"])
	if barb:
		Effects.set_on(me, "Reckless Attack", true)
	elif not pal:
		me["state"] = {"damage": 34}
	elif what in ["prow", "pstatus", "pask"]:
		Oath.light(me, "w-longsword")
		if what != "prow":
			Oath.sense(me)
	me["display"] = {"theme": th}
	ck.table_of(net, me)
	net.lock_off = true
	var toks: Array = me.maps[0].tokens
	if not barb:
		toks[1].merge({"name": "Skeleton 1", "art": "skeleton"}, true)
		toks[2].merge({"name": "Skeleton 2", "art": "skeleton"}, true)
		toks[3].merge({"name": "Ghoul", "art": "ghoul", "c": 9} if not pal else {"name": "Hell Hound", "art": "hell-hound", "c": 9}, true)
		if pal:
			toks.append({"id": "og", "name": "Ogre", "art": "ogre", "ed": "2024", "c": 8, "r": 7})
		toks.append({"id": "z", "name": "Zombie", "art": "zombie", "ed": "2024", "c": 14, "r": 5})
		for x in [["holt", "Holt", "dev2", 4], ["mira", "Mira", "dev3", 3], ["bee", "Bee", "dev4", 2]]:
			toks.append({"id": x[0], "name": x[1], "owner": x[2], "color": "#5a96f0", "c": x[3], "r": 5})
		net._guest_players = [{"id": net.device_id(), "name": "Eri"}, {"id": "dev2", "name": "Holt", "hurt": [16, 2]}, {"id": "dev3", "name": "Mira", "hurt": [5, 1]}, {"id": "dev4", "name": "Bee", "hurt": [0, 0]}, {"id": "dmdev", "name": "Morrow", "dm": true}]
	var bg := ColorRect.new()
	bg.color = t.bg.fill
	K.full(bg)
	vp.add_child(bg)
	var sh = load("res://ui/sheet.gd").new().setup(me)
	vp.add_child(sh)
	sh.size = Vector2(size)
	var ui = load("res://ui/turn_ui.gd").new()
	vp.add_child(ui)
	ui.size = Vector2(size)
	ui.set_character(me, th)
	ui.active = true
	for i in 20:
		await process_frame
	var tu: Dictionary = net.my_turn()
	tu.erase("reckless_ask")
	if barb:
		Effects.set_on(me, "Reckless Attack", true)
	var before := root.get_children()
	match what:
		"list", "plist", "plist14": ui._action_list()
		"pbonus": ui._bonus_list()
		"pstatus": sh._status_menu()
		"prow": pass
		"pask": sh._sacred_hit(Check.new().atk(me, "Longsword"))
		"turn", "spark", "foe", "life", "psacred", "pabjure", "psense", "punholy", "psense14":
			load("res://ui/channel.gd").ask_at(self, t, me, {"pabjure": Oath.ABJURE, "psense": Oath.SENSE, "psense14": Oath.SENSE, "punholy": Oath.UNHOLY}.get(what, ""))
			await process_frame
			var w: Node = root.get_node("ChannelDivinity")
			for x in {"spark": ["Do_DivineSpark", "Who_0"], "foe": ["Do_DivineSpark"], "life": ["Do_PreserveLife"]}.get(what, []):
				ck_tap(ck, x)
				for i in 3:
					await process_frame
			w.reparent(vp)
			w.size = Vector2(size)
			for i in 3:
				await process_frame
			w._place()
			for i in 3:
				await process_frame
			w._place()
			before.append(w)
		"bar": ui.mark_dirty()
		"order":  # what the turn order says of those turned (2014, 2024) and staggered
			Fight.entry(net.fight, "g1")["conds"] = [{"n": "Turned", "left": 10}]
			Fight.entry(net.fight, "g2")["conds"] = [{"n": "Frightened", "left": 10}, {"n": "Incapacitated", "left": 10}]
			Fight.mast_put(net.fight, "g3", {"p": "Stagger", "by": "eri", "uid": "x", "name": "Eri"})
			ui._set_tracker("list")
			ui.mark_dirty()
		"on", "fold":
			tu["brutal"] = "on" if what == "on" else ""
			ui._folded = what == "fold"
			ui.mark_dirty()
		"ask":
			sh._brutal_wait = [{"name": "Greataxe", "ms": Time.get_ticks_msec(), "seen": [], "tg": net.my_target().duplicate()}]
			net._log_merge({"id": "c2", "k": "hit", "from": "Greataxe (Eri)", "to": "Goblin", "by_dev": net.device_id(), "miss": false, "down": false, "undone": false, "dmg": 21, "taken": 21})
			sh._verdict("_brutal_wait")
		"pdm", "pcard", "phorde":
			sh.queue_free()
			ui.queue_free()
			var foes := [Check.tok("s1", "Skeleton 1", "skeleton", 12, 10), Check.tok("im", "Quiet Man", "imp", 8, 14), Check.tok("v", "Baron Vane", "vampire-spawn", 9, 11, {"hp": 82, "hp_max": 82}), Check.tok("og", "Ogre", "ogre", 13, 12, {"hp": 60, "hp_max": 60})]
			ck.out = a[0].get_base_dir()
			ck._dm_table(net, foes)
			net.sheets["dev1"] = me
			seed(int(a[5]) if a.size() > 5 else 3)
			net.ch["display"] = {"theme": th}
			if what == "phorde":
				for i in 14:
					net.ch.maps[0].tokens.append(Check.tok("h%d" % i, "Skeleton %d" % (i + 2), "skeleton", 6 + i % 8, 5 + i / 8))
			if what != "pdm":
				net._note_in({"id": "n1", "from_dev": "dev1", "from": "Eri", "to": "dm", "to_name": "the DM", "text": Oath.question(Pal.pal(9, "2014")), "fam": "raven", "at": 0.0, "dm": false}, false)
			else:
				for f in [foes[0], foes[2], foes[3]]:
					load("res://ui/hit_card.gd").player_attack(self, t, Oath.abjure_message(me, "Eri", f).merged({"dev": "dev1"}), net)
		"dm", "dm14":
			sh.queue_free()
			ui.queue_free()
			var y := "2014" if what == "dm14" else "2024"
			var foes := [Check.tok("s1", "Skeleton 1", "skeleton", 12, 10, {"ed": y, "hp": 13, "hp_max": 13}), Check.tok("s2", "Skeleton 2", "skeleton", 11, 11, {"ed": y, "hp": 13, "hp_max": 13}), Check.tok("v", "Baron Vane", "vampire-spawn", 9, 11, {"ed": y, "hp": 82, "hp_max": 82})]
			ck.out = a[0].get_base_dir()
			ck._dm_table(net, foes)
			net.sheets["dev1"] = Check.cleric(7, y)
			var r := Channel.turn_message(net.sheets["dev1"], "Eri", ["s1", "s2"], [], 17 if y == "2024" else 0)
			r["dev"] = "dev1"
			seed(int(a[5]) if a.size() > 5 else 3)
			load("res://ui/hit_card.gd").player_attack(self, t, r, net)
	for i in 6:
		await process_frame
	for c in root.get_children():  # what opened over the window
		if not c in before and c != vp and (c is Control or c is CanvasLayer):
			if c is CanvasLayer:
				for x in c.get_children():
					if x is Control:
						x.reparent(vp)
						if c.name == "HitCards":  # as on that screen (ui/hit_card.gd _layer asked the window's)
							x.position.y = size.y * (0.29 if size.y > size.x else 0.08)
							x.custom_minimum_size.x = minf(size.x - 24 * K.S, 520 * K.S)
							x.size = Vector2(x.custom_minimum_size.x, 0)
							x.position.x = (size.x - x.size.x) / 2.0
			else:
				c.reparent(vp)
				c.size = Vector2(size)
	for i in 40:
		await process_frame
	await RenderingServer.frame_post_draw
	vp.get_texture().get_image().save_png(a[0])
	print("wrote ", a[0])
	net.role = ""
	quit()

func ck_tap(ck, n: String) -> void:
	ck.tap(root.find_child(n, true, false))
