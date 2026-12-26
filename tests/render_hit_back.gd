# Pictures of what a monster does as it's hit, or drops (ui/hit_back.gd, ui/turn_due.gd's burst; the user's pick A,
# 2026-12-25), on the real screens, with tests/hit_back_check.gd's table.
# godot-offscreen.sh 1000x700 env HOME=/tmp/x … godot --path . -s res://tests/render_hit_back.gd -- OUT.png WHAT WxH [SCALE] [THEME]
# WHAT: parry, parried, two, boar, burst, burstdone (the DM's, with the map); hot, told (a player's phone).
extends SceneTree

const K := preload("res://ui/kit.gd")
const Check := preload("res://tests/hit_back_check.gd")
const Themes := preload("res://ui/themes.gd")
const HitCard := preload("res://ui/hit_card.gd")
const HitBackUi := preload("res://ui/hit_back.gd")
const TurnDue := preload("res://core/turn_due.gd")
const TurnDueUi := preload("res://ui/turn_due.gd")

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	OS.low_processor_usage_mode = false
	var a := OS.get_cmdline_user_args()
	var what: String = a[1]
	K.S = float(a[3]) if a.size() > 3 else 2.0
	var th: String = a[4] if a.size() > 4 else "obsidian"
	var size := Vector2i(Vector2(int(a[2].get_slice("x", 0)), int(a[2].get_slice("x", 1))) * K.S)
	var vp := SubViewport.new()
	vp.size = size
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED  # (the app's own stretch would scale it twice)
	root.size = size
	var net = load("res://core/table_net.gd").get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.save_cb = func(): pass
	var ck = Check.new()
	ck.net = net
	ck.out = a[0].get_base_dir()
	var bg := ColorRect.new()
	bg.color = Themes.get_theme(th).bg.fill
	K.full(bg)
	vp.add_child(bg)
	var ui = load("res://ui/turn_ui.gd").new()
	var page: Control
	var phone: bool = what in ["hot", "told"]
	if phone:
		var me: Dictionary = Check.hero("Fighter", 5, [Check.weapon("Longsword", "1d8", "Slashing", ["Versatile"], {"versatile": "1d10"})], "2014", {"display": {"theme": th}, "identity": {"name": "Holt", "species": "Human"}})
		ck.table_of(net, me)
		net.role = "host"
		net.dm = "dmdev"
		net.fight.list = [net.fight.list[0].merged({"name": "Holt", "init": 15}, true), {"id": "az", "name": "Azer", "dev": "", "art": "azer", "init": 5, "d": 5, "tie": 10, "conds": []}]
		me.maps[0].tokens[0].name = "Holt"
		me.maps[0].tokens[1].merge({"id": "az", "name": "Azer", "art": "azer", "ed": "2014"}, true)
		net.fight.cur = "eri"
		page = load("res://ui/sheet.gd").new().setup(me)
	else:
		var foes := [["m", "Bandit Captain", "bandit-captain", {"hp": 65, "hp_max": 65}]]
		if what == "boar":
			foes = [["m", "Boar", "boar", {"hp": 5, "hp_max": 11, "ac": 11}]]
		if what.begins_with("burst"):
			foes = [["m", "Magma Mephit", "magma-mephit", {"hp": 5, "hp_max": 22, "ac": 11, "c": 11, "r": 13}], ["mira", "Mira", "", {"owner": "dev3", "dev": "dev3", "c": 13, "r": 13}], ["g", "Goblin", "goblin", {"c": 12, "r": 14}]]
		Image.create(400, 400, false, Image.FORMAT_RGB8).save_png(ck.out.path_join("gu.png"))
		var toks := [{"id": "eri", "name": "Holt", "owner": net.my_id(), "me": true, "c": 10, "r": 13}]
		net.role = "host"
		net.fight = ck.fight3()
		net.fight.list = [net.fight.list[0].merged({"dev": net.my_id(), "name": "Holt", "init": 20}, true)]
		for x in foes:
			toks.append({"id": x[0], "name": x[1], "art": x[2], "ed": "2014", "hp": 39, "hp_max": 39, "ac": 15, "c": 11, "r": 12 + toks.size()}.merged(x[3], true))
			net.fight.list.append({"id": x[0], "name": x[1], "dev": str(x[3].get("dev", "")), "art": x[2], "init": 10 - toks.size(), "d": 1, "tie": 1, "conds": []})
		net.fight.cur = "eri"
		net.ch = {"id": "dm", "identity": {"name": "DM"}, "display": {"theme": th}, "maps": [{"map": ck.out.path_join("gu.png"), "table": true, "grid": {"across": 40, "down": 40}, "tokens": toks}]}
		net.shared_file = "gu.png"
		page = load("res://ui/map_view.gd").new().setup(net.ch, Themes.get_theme(th))
	vp.add_child(page)
	page.size = Vector2(size)
	vp.add_child(ui)
	ui.size = Vector2(size)
	ui.set_character(net.ch, th)
	ui.net = net
	ui.force_mode = "list" if page.has_method("dock_turn") else ""
	ui.active = true
	ui.mark_dirty()
	for i in 20:
		await process_frame
	var t := Themes.get_theme(th)
	var hit := {"who": "Holt", "dev": net.my_id(), "attack": "Longsword", "dmg": 9, "type": "slashing", "to_id": "m", "roll": 16, "melee": true, "nofx": true}
	match what:
		"hot":
			net.harm_put("eri", {"name": "Heated Body", "dice": "1d10", "type": "fire", "at": "now", "whose": "own", "tie": ""}, "u1", net.table_token("az"))
		"told":
			net._log_merge({"id": "p1", "k": "hit", "by_dev": net.my_id(), "miss": true, "parry": "Bandit Captain turns your Longsword aside. No damage.", "at": Time.get_unix_time_from_system()})
		"boar":
			HitCard.player_attack(self, t, hit.merged({"dmg": 6}, true), net)
		_:
			HitCard.player_attack(self, t, hit, net)
			if what == "two":
				HitCard.player_attack(self, t, hit.merged({"roll": 15, "dmg": 5}, true), net)
			await process_frame
			if what == "parried":
				ck.tap(ck._up(root.find_child("ParryCall", true, false)))
			if what == "burstdone":
				ck.ui = ui
				for c in root.get_node("HitCards/Box").get_children():
					c.queue_free()
				TurnDueUi.burst(ui, TurnDue.rows(net)[0])
	ui.mark_dirty()
	for i in 90 if what == "burstdone" else 40:
		await process_frame
	for c in root.get_children():  # what opened over the window
		if c is CanvasLayer:
			root.remove_child(c)
			vp.add_child(c)
	for i in 3:
		await process_frame
	await RenderingServer.frame_post_draw
	vp.get_texture().get_image().save_png(a[0])
	print("wrote ", a[0])
	net.role = ""
	quit()
