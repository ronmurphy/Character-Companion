# Pictures of hiding (core/hide.gd; the user's picks D + 2, 2026-12-10).
# godot-offscreen.sh 1000x1900 env HOME=/tmp/x … godot --path . -s res://tests/render_hide.gd -- OUT.png WHAT WxH [SCALE] [THEME] [MAP.jpg]
# WHAT: skills (the Skills tab's Stealth came to 15 or more, with Undo), fail (2024, under 15), old (2014), status (the
# chip in Status), menu (your token's menu), map (hidden, on the map; map3d; phone: the upright phone's), dm (a monster's
# card at its Search row), faces (who it can attack), search (the DM's pick), found (the DM's menu on their token).
extends SceneTree

const K := preload("res://ui/kit.gd")
const Check := preload("res://tests/hide_check.gd")
const Themes := preload("res://ui/themes.gd")
const MapMenu := preload("res://ui/map_menu.gd")
const Hide := preload("res://core/hide.gd")

func _initialize() -> void:
	load("res://tests/roll_tap.gd").on(self)  # the roll box's Roll, pressed
	_run.call_deferred()

func _wait(n: int) -> void:
	for i in n:
		await process_frame

func _run() -> void:
	OS.low_processor_usage_mode = false
	var a := OS.get_cmdline_user_args()
	var what: String = a[1]
	K.S = float(a[3]) if a.size() > 3 else 2.0
	var th: String = a[4] if a.size() > 4 else "obsidian"
	var t: Dictionary = Themes.get_theme(th)
	var size := Vector2i(Vector2(int(a[2].get_slice("x", 0)), int(a[2].get_slice("x", 1))) * K.S)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = size
	var vp := root
	var net = load("res://core/table_net.gd").get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.save_cb = func(): pass
	var ck = Check.new()
	ck.out = a[0].get_base_dir()
	var me: Dictionary = Check.sneak("2014" if what == "old" else "2024", ["Cunning Action"] if what == "menu" else [])
	me["display"] = {"theme": th}
	var pic: String = ck.out.path_join("m.png")
	var img := Image.load_from_file(a[5]) if a.size() > 5 else Image.create(400, 400, false, Image.FORMAT_RGB8)
	var grid := {"across": 14, "down": 14}
	var bg := ColorRect.new()
	bg.color = t.bg.fill
	K.full(bg)
	vp.add_child(bg)
	var dm := what in ["dm", "faces", "search", "found"]
	if dm:
		ck._dm_table(net, [Check.tok("b", "Bandit", "bandit", 4, 5, {"target": "sela"})])
		net.ch.maps[0].tokens.append({"id": "sela", "name": "Sela", "owner": "dev2", "c": 5, "r": 6})
		net.ch.maps[0].tokens[1].merge({"c": 8, "r": 7, "hid": 17}, true)
		Hide.start(me, 17)
		net.sheets["dev1"] = me
		for x in [[7, "dev1", "Eri"], [8, "dev2", "Sela"]]:
			net.peers[x[0]] = {"tcp": null, "state": "in", "device": x[1], "name": x[2], "char": "", "out": []}
		net.fight.cur = "b"
	else:
		ck.table_of(net, me)
		me.maps[0].tokens = [{"id": "eri", "name": "Eri", "me": true, "c": 8, "r": 7, "target": "g1"}, Check.tok("g1", "Bandit", "bandit", 4, 5),
			{"id": "holt", "name": "Holt", "owner": "dev2", "c": 5, "r": 8, "hid": 21}]
	net.ch.maps[0].merge({"map": pic, "grid": grid}, true)
	net.shared_file = "m.png"
	net.map_in = true
	img.save_png(pic)
	var sh = null
	if not dm:
		sh = load("res://ui/sheet.gd").new().setup(me)
		sh.tab = "Skills" if what in ["skills", "old", "fail"] else "Sheet"
		vp.add_child(sh)
		sh.size = Vector2(size)
		await _wait(20)
	var mv = null
	if dm or what in ["menu", "map", "map3d"]:
		mv = load("res://ui/map_view.gd").new().setup(net.ch, t)
		mv.start_on_me = false
		vp.add_child(mv)
		mv.size = Vector2(size)
		await _wait(20)
		mv._fit()
	match what:
		"skills", "old", "fail":
			await sh._roll_check("Stealth check", 25 if what != "fail" else -10, "check", "dex", {"hide": "skill"})
		"status":
			net.hide_me(17)
			sh._status_menu()
		"menu":
			MapMenu.open(mv, mv._token_pos(0, mv._tokens()[0], {}))
		"map", "map3d":
			net.hide_me(17)
			mv.refresh()
			if what == "map3d":
				mv.set_view_mode("orbit")
				await _wait(40)
		"phone":
			net.hide_me(17)
			var ms = load("res://ui/map_still.gd").make(net, me, t)
			vp.add_child(ms)
			ms.size = Vector2(size)
		"dm", "faces", "search":
			mv._sel = 0
			mv._show_token_bar()
			await _wait(10)
			if what == "search":
				ck.tap(root.find_child("Search_Eri", true, false))
			elif what == "faces":
				mv._card_scroll.scroll_vertical = int(215 * K.S)
			else:
				mv._card_scroll.ensure_control_visible(root.find_child("Search_Eri", true, false))
		"found":
			MapMenu.open(mv, mv._token_pos(1, mv._tokens()[1], {}))
	await _wait(6)
	for i in 150 if sh != null and sh.tab == "Skills" else 40:
		await process_frame
		var skin := root.get_node_or_null("DiceMoment")  # the first game's dice skin: not what's pictured
		if skin != null:
			skin.free()
	await RenderingServer.frame_post_draw
	vp.get_texture().get_image().save_png(a[0])
	print("wrote ", a[0])
	net.role = ""
	quit()
