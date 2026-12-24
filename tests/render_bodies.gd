# Pictures of dead enemies (core/bodies.gd): the skull, the loot bag and its card, the turn order's line,
# End fight, the View menu, Rewards; flat or in 3D.
# godot-offscreen.sh 1465x915 env HOME=/tmp/x … CC_TABLE_PORTS=-19320 CC_TABLE_CFG=/tmp/x/t.cfg CC_AGENT_FILES=/tmp/x/af godot --path . -s res://tests/render_bodies.gd -- OUT_DIR WHAT[,WHAT…] [theme] [WxH] [2d|iso|orbit] [phone]
# WHAT: skull, bag, card, end, view, rewards, history (Help's line)
extends SceneTree

const Check := preload("res://tests/bodies_check.gd")
const Bodies := preload("res://core/bodies.gd")

func _initialize() -> void:
	OS.low_processor_usage_mode = false
	_run.call_deferred()

func _run() -> void:
	var a := OS.get_cmdline_user_args()
	var th: String = a[2] if a.size() > 2 else "obsidian"
	var wh: String = a[3] if a.size() > 3 else "1465x915"
	var mode: String = a[4] if a.size() > 4 else "2d"
	var size := Vector2i(int(wh.get_slice("x", 0)), int(wh.get_slice("x", 1)))
	var phone := a.size() > 5 and a[5] == "phone"  # WxH in its own units, drawn at twice that
	load("res://ui/kit.gd").S = 2.0 if phone else 1.0
	var vp: Viewport = root
	if phone:
		size *= 2
		vp = SubViewport.new()
		vp.size = size
		vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		root.add_child(vp)
	var dir: String = a[0].path_join("data-%s-%s-%s" % [th, wh, mode])
	var w: Dictionary = await Check.table(self, dir, size, th, vp if phone else null, phone)
	var net = w.net
	var mv = w.mv
	var tu = w.tu
	if mode != "2d":
		mv.set_view_mode(mode)
	net.hurt_token("g1", 9, "Longsword (Holt)")
	Check.tick(net)
	net.fight_op({"op": "next"})
	Check.tick(net)
	net.hurt_token("g2", 9, "Fire Bolt (Mira)")
	Check.tick(net)
	for what in a[1].split(","):
		mv._close_pop()
		tu._close_pop()
		mv._sel = -1
		match what:
			"card":
				mv._sel = mv._token_index("g1")
			"end":
				tu._fate_pick = {str(net.fight.get("id", "")): {"bc": "fled"}}
				tu._end_fight()
			"view":
				mv._view_pop()
			"history":  # Help outside a fight, with the DM's No Help
				net.log_put({"k": "fight", "text": "Holt helps Mira: advantage on their next Stealth check.", "at": Time.get_unix_time_from_system(), "help": {"by": "dev-ho", "to": "dev-mi"}})
				load("res://ui/combat_log.gd").toggle(mv)
			"rewards":
				tu._fate_pick = {str(net.fight.get("id", "")): {"bc": "fled"}}
				tu._end_fight()
				for i in 4:
					await process_frame
				Check.tap(Check.panel_of(tu._pop, "End and share ›"))
		mv._show_token_bar()
		tu.mark_dirty()
		for i in 40:
			await process_frame
		await RenderingServer.frame_post_draw
		vp.get_texture().get_image().save_png(a[0].path_join("%s-%s-%s-%s.png" % [what, th, wh, mode]))
	quit()
