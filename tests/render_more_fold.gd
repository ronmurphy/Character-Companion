# A turn's buttons, closed and with More open (ui/more_fold.gd): a monster's row in the turn list's width and in the wide
# card, and a player's Action list on a phone, upright and on its side → OUT/fold-*.png. Needs a window
# (godot-offscreen.sh 1900x1900) and its own table settings: CC_TABLE_CFG=OUT/t.cfg godot --path app -s res://tests/render_more_fold.gd -- OUT
extends "res://tests/more_fold_check.gd"

const K := preload("res://ui/kit.gd")

func _shot(n: String, size: Vector2i) -> void:
	root.size = size
	for i in 12:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join("fold-%s.png" % n))

func _run() -> void:
	OS.low_processor_usage_mode = false
	out = OS.get_cmdline_user_args()[0]
	K.S = 2.0
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	net = Net.get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.save_cb = func(): pass
	var th: Dictionary = Themes.get_theme("obsidian")
	# The DM's: the list's width (225) and the card's (400), closed, open, Roll with open.
	for w in [225, 400]:
		var cols = K.HB(20)
		for way in ["closed", "more", "roll"]:
			await _foes([["b1", "Bandit", "bandit"]])
			_her_sheet("2024")
			_to("b1")
			_at("b1", 11, 10)
			_tok("b1")["target"] = "eri"
			mv.monster_turn["fold"] = way == "more"
			var state: Dictionary = DmCard._state(mv, _tok("b1"))
			state["adv_open"] = way == "roll"
			var tk := _tok("b1")
			var v = K.VB(8, [DmCard.move_line(mv, tk), DmCard._adv_box(mv, tk, Monsters.of(tk), DmCard._acts(Monsters.of(tk)), state, w == 225)])
			v.custom_minimum_size.x = w * K.S
			cols.add_child(v)
			mv.visible = false
			ui.visible = false
		var p = K.P({"fill": th.bg.fill, "radius": 0}, cols, [14, 14, 14, 14])
		root.add_child(p)
		await _shot("dm%d" % w, Vector2i(int((w * 3 + 40) * K.S) + 56, 900))
		p.queue_free()
		await process_frame
	# A player's: a wolf beside her.
	for size in [Vector2i(824, 1786), Vector2i(1786, 824), Vector2i(720, 1280)]:
		root.size = size
		for open in [false, true]:
			await _with_wolf("2024")
			mv.visible = false
			var e := _eri_at()
			_wolf(e.x + 1, e.y)
			ui.set_anchors_preset(Control.PRESET_FULL_RECT)
			ui._more_for = str(net.my_turn().get("key", "")) if open else "-"
			ui._action_list()
			await _shot("me-%d-%s" % [size.x, "open" if open else "closed"], size)
			ui._close_pop()
			await _player_done()
	quit()
