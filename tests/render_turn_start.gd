# Pictures of what happens by itself as a turn starts or ends (ui/turn_due.gd; the user's pick A, 2026-12-25), on the
# real screens, with tests/turn_start_check.gd's table.
# godot-offscreen.sh 1000x700 env HOME=/tmp/x … godot --path . -s res://tests/render_turn_start.gd -- OUT.png WHAT WxH [SCALE] [THEME]
# WHAT: burn, burndone, toad, slowed (a player's phone); troll, trollfire, aura, gulp, late, stench, stenchfoe, guard (a priest's Spirit Guardians: the DM's, with the map).
extends SceneTree

const K := preload("res://ui/kit.gd")
const Check := preload("res://tests/turn_start_check.gd")
const Themes := preload("res://ui/themes.gd")
const Rules := preload("res://core/engine.gd")
const TurnHarm := preload("res://core/turn_harm.gd")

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
	if what in ["burn", "burndone", "toad", "slowed"]:
		var me: Dictionary = Check.hero("Fighter", 5, [Check.weapon("Longsword", "1d8", "Slashing", ["Versatile"], {"versatile": "1d10"})], "2024", {"display": {"theme": th}, "speeds": {"walk": 30}, "identity": {"name": "Holt", "species": "Human"}})
		ck.table_of(net, me)
		net.role = "host"
		net.dm = "dmdev"
		net.fight.list = [net.fight.list[0].merged({"name": "Holt", "init": 15}, true), {"id": "toad", "name": "Giant Toad", "dev": "", "art": "giant-toad", "init": 5, "d": 5, "tie": 10, "conds": []}]
		me.maps[0].tokens[0].name = "Holt"
		me.maps[0].tokens[1].merge({"id": "toad", "name": "Giant Toad", "art": "giant-toad", "ed": "2024"}, true)
		net.fight.cur = "eri"
		if what == "toad":
			net.fight_op({"op": "cond", "id": "eri", "n": "Blinded", "on": true, "left": -1, "uid": "h", "who": "toad"})
			net.fight_op({"op": "cond", "id": "eri", "n": "Restrained", "on": true, "left": -1, "uid": "h", "who": "toad"})
			net.harm_put("eri", TurnHarm.lasting(Check.act("giant-toad", "2024", "Swallow")), "h", net.table_token("toad"))
		elif what == "slowed":
			for n in ["Slowed", "Weakened −1d6"]:
				me.get_or_add("state", {}).get_or_add("conditions", []).append({"name": n, "level": null})
				net.fight_op({"op": "cond", "id": "eri", "n": n, "on": true, "left": 10, "uid": "h", "who": "toad", "again": "WIS save, DC 15"})
		else:
			net.harm_put("eri", TurnHarm.burning("2024"), "h")
			if what == "burndone":
				var h: Dictionary = net.my_entry().harm[0]
				net.due_did(str(load("res://core/turn_due.gd").rows(net)[0].k), {"t": "3 fire", "hits": [net.turn_harm(h, 3)]})
		page = load("res://ui/sheet.gd").new().setup(me)
	else:
		var foes := {"troll": [["m", "Troll", "troll", {"hp": 0, "hp_max": 94}]], "trollfire": [["m", "Troll", "troll", {"hp": 0, "hp_max": 94}]],
			"aura": [["m", "Azer", "azer-sentinel", {"c": 10, "r": 12}], ["holt", "Holt", "", {"owner": "dev2", "dev": "dev2", "c": 11, "r": 12}], ["mira", "Mira", "", {"owner": "dev3", "dev": "dev3", "c": 13, "r": 12}]],
			"gulp": [["m", "Giant Toad", "giant-toad", {}], ["holt", "Holt", "", {"owner": "dev2", "dev": "dev2"}]], "stench": [["m", "Ghast", "ghast", {}], ["holt", "Holt", "", {"owner": "dev2", "dev": "dev2", "c": 12, "r": 13}]], "stenchfoe": [["m", "Ghast", "ghast", {}], ["ogre", "Ogre", "ogre", {"c": 12, "r": 13}]],
			"guard": [["m", "Priest", "priest", {"ed": "2014", "c": 12, "r": 13, "target": ""}], ["g", "Guard", "guard", {"ed": "2014", "c": 14, "r": 12}]],
			"late": [["m", "Giant Toad", "giant-toad", {}], ["holt", "Holt", "", {"owner": "dev2", "dev": "dev2"}], ["g", "Goblin", "goblin", {}]]}
		# (As turn_start_check's _foes, without its waits: that tree isn't the one running.)
		var floor_ := Image.create(400, 400, false, Image.FORMAT_RGB8)
		floor_.fill(Color("4a4238") if what == "guard" else Color.BLACK)
		floor_.save_png(ck.out.path_join("gu.png"))
		var toks := [{"id": "eri", "name": "Eri", "owner": net.my_id(), "me": true, "c": 10, "r": 13}]
		net.role = "host"
		net.fight = ck.fight3()
		net.fight.list = [net.fight.list[0].merged({"dev": net.my_id(), "init": 20}, true)]
		for x in foes[what]:
			toks.append({"id": x[0], "name": x[1], "art": x[2], "ed": "2024", "hp": 39, "hp_max": 39, "ac": 15, "c": 11, "r": 12 + toks.size()}.merged(x[3], true))
			net.fight.list.append({"id": x[0], "name": x[1], "dev": str(x[3].get("dev", "")), "art": x[2], "init": 10 - toks.size(), "d": 1, "tie": 1, "conds": []})
		net.fight.cur = "eri"
		net.ch = {"id": "dm", "identity": {"name": "DM"}, "maps": [{"map": ck.out.path_join("gu.png"), "table": true, "grid": {"across": 40, "down": 40}, "tokens": toks}]}
		net.shared_file = "gu.png"
		if what == "trollfire":
			net.no_regen("m", true)
		if what == "gulp":
			net.fight_op({"op": "cond", "id": "holt", "n": "Grappled", "on": true, "left": -1, "who": "m"})
		if what == "late":
			net.harm_put("holt", TurnHarm.lasting(Check.act("giant-toad", "2024", "Swallow")), "h", net.table_token("m"))
		if what == "guard":
			var act: Dictionary = {}
			for g in load("res://core/monster_cast.gd").of(load("res://core/monsters.gd").stats("priest", "2014")):
				for x in g.spells:
					if x.name == "Spirit Guardians":
						act = load("res://core/monster_cast.gd").action(x, "2014", 3)
			ck._to("m")
			net.token_put("m", {"keeps": {"Spirit Guardians": {"g": "3rd level", "round": 1, "turn": net._turn_key(), "fight": str(net.fight.id), "zone": act.lasts}}})
			net.conc_put("m", "Spirit Guardians")
			net._mon_aura_at = -9999
			net._mon_aura_tick()
		ck._to("eri" if what == "guard" else foes[what][1][0] if what.begins_with("stench") else "m")
		if what == "late":
			ck._next()
		net.ch["display"] = {"theme": th}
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
	for i in 30:
		await process_frame
	if what == "guard":  # the priest in the middle, its ring whole
		page._scale *= 0.45
		page._off = page._canvas.size * Vector2(0.62, 0.45) - (page._grid()[0] + page._grid()[1] * Vector2(12.5, 13.5)) * page._scale
		page._canvas.queue_redraw()
	for i in 30:
		await process_frame
	await RenderingServer.frame_post_draw
	vp.get_texture().get_image().save_png(a[0])
	print("wrote ", a[0])
	net.role = ""
	quit()
