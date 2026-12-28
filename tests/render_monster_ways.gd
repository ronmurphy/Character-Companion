# A creature's turn on the DM's card, in the column's width: hidden, a Recharge with nothing to roll, a hit that grapples
# (ui/dm_card.gd hide_it, _has_row, _grab_lines) → OUT/monster-ways.png. Needs a window (godot-offscreen.sh 1500x1500) and its own table settings:
#   CC_TABLE_CFG=OUT/t.cfg godot --path app -s res://tests/render_monster_ways.gd -- OUT
extends "res://tests/monster_hold_check.gd"

func _run() -> void:
	OS.low_processor_usage_mode = false
	out = OS.get_cmdline_user_args()[0]
	var K = load("res://ui/kit.gd")
	K.S = 2.0
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(1500, 1500)
	net = Net.get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.save_cb = func(): pass
	var th: Dictionary = Themes.get_theme("obsidian")
	var cols = K.HB(16)
	for s in [["goblin-warrior", "Grik"], ["blink-dog", "Rex"], ["crocodile", "Croc"]]:
		await _foes_on([tok("x", s[1], s[0], 11, 10, {"ed": "2024", "target": "eri"})], "2024")
		mv.visible = false
		net.fight.cur = "x"
		mv._sync_turn()
		if s[0] == "goblin-warrior":
			DmCard._hidden_op(net, "x", 18, true)
		if s[0] == "blink-dog":
			var st := DmCard._state(mv, _t("x"))
			var a: Dictionary = DmCard._acts(Monsters.of(_t("x"))).filter(func(q): return str(q.name).begins_with("Teleport"))[0]
			st.lines = DmCard._roll(Monsters.of(_t("x")), a, mv, st, _t("x"))
			net.fight_op({"op": "leg", "id": "x", "k": "spend", "name": str(a.name), "n": 4})
		if s[0] == "crocodile":
			_hits_with("x", "2024", "Bite")
		var v = K.VB(8, [DmCard.move_line(mv, _t("x")), DmCard.turn_panel(mv, _t("x"))])
		v.custom_minimum_size.x = 225 * K.S
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cols.add_child(v)
	var p = K.P({"fill": th.bg.fill, "radius": 0}, cols, [14, 14, 14, 14])
	root.add_child(p)
	p.set_anchors_preset(Control.PRESET_FULL_RECT)
	for i in 10:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join("monster-ways.png"))
	quit()
