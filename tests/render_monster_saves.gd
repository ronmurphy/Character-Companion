# A monster's hit that asks for a save (core/monster_saves.gd): the player's card (ui/save_ask.gd) and the DM's row
# (ui/dm_card.gd _goes_row) at a phone's width, 360 → OUT/save-<shot>.png. Needs a window (godot-offscreen.sh 720x1500)
# and its own table settings:
#   CC_TABLE_CFG=OUT/t.cfg godot --path app -s res://tests/render_monster_saves.gd -- OUT [powers]   (powers: only the DM's card for a power that's only a save → save-powers.png; 720x3000)
extends "res://tests/monster_saves_check.gd"

func _run() -> void:
	OS.low_processor_usage_mode = false
	out = OS.get_cmdline_user_args()[0]
	load("res://ui/kit.gd").S = 2.0  # 360 wide at 720 pixels
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED  # (the app's own stretch would scale it twice)
	root.size = Vector2i(720, 1500)
	net = Net.get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.save_cb = func(): pass
	if OS.get_cmdline_user_args().has("powers"):
		await _power_pics()
		quit()
		return
	for s in [["wolf", "Bite", 7, 0, "2014"], ["ghoul", "Claws", 7, 0, "2014"], ["giant-spider", "Bite", 7, 9, "2014"], ["cockatrice", "Bite", 3, 0, "2014"], ["pseudodragon", "Sting", 4, 0, "2014"]]:
		_fight(cleric(5, s[4]))
		net.fight.list[1].name = str(s[0]).capitalize()
		var a := act(s[4], s[0], s[1])
		var hit := {"id": s[0], "from": str(s[0]).capitalize(), "from_id": "w1", "to": "Eri", "to_dev": net.my_id(), "attack": s[1], "dmg": s[2], "type": str(a.dmg[0].type), "roll": 25, "ac": 16, "then_save": true}
		var r := MS.read(a)
		var w := MS.wire(r)
		net._hit_in(hit)
		net._hit_in({"id": s[0] + "s", "from": hit.from, "from_id": "w1", "to": "Eri", "to_dev": net.my_id(), "attack": s[1], "dmg": s[3], "type": str(r.get("type", "")), "save_ab": r.ab, "dc": r.dc, "half": r.half,
			"ask": true, "save_only": s[3] <= 0, "with": s[0], "cond_fail": w.cond, "cond_secs": w.cond_secs, "rider": w.rider})
		await _until_card()
		await create_timer(0.4).timeout
		await _shot(s[0])
		_card()._finish({"n": 1, "app": true})
		await create_timer(0.5).timeout
		if s[0] == "ghoul":
			await _shot("ghoul-failed")
			_cards_gone()
			_turn_to("me")
			_turn_to("w1")
			await _until_card()
			await create_timer(0.4).timeout
			await _shot("ghoul-again")
			_card()._finish({"n": 19, "app": true})
			await create_timer(0.5).timeout
			await _shot("ghoul-over")
		_cards_gone()
	await _dm_pics()
	quit()

func _dm_pics() -> void:
	var th: Dictionary = Themes.get_theme("obsidian")
	net._dm = ""
	_dm_table(net, [tok("w", "Wolf", "wolf", 11, 10, {"target": "eri"})])
	net.sheets["dev1"] = cleric(5, "2014")
	var mv = load("res://ui/map_view.gd").new().setup(net.ch, th)
	mv.visible = false
	root.add_child(mv)
	await _frames()
	var tk: Dictionary = mv._tokens()[0]
	var K = load("res://ui/kit.gd")
	var v = K.VB(14)
	for s in [["2014", "wolf", "Bite", ""], ["2014", "wolf", "Bite", "sent"], ["2014", "giant-spider", "Bite", "failed"], ["2014", "ghoul", "Claws", "skipped"], ["2024", "wolf", "Bite", ""]]:
		var goes := DmCard.save_with(mv, {}, act(s[0], s[1], s[2]))
		var state := {"target": "Eri", "target_dev": "dev1", "send": {"attack": s[2], "dmg": 7, "type": "piercing", "by": {"piercing": 7}, "dc": false, "crit": false, "ac": 16, "roll": 25, "miss": false, "to": "Eri", "to_dev": "dev1", "to_id": "eri", "goes": goes}}
		var box = K.VB(6)
		for l in DmCard.save_lines(th, goes, "Eri", []):
			box.add_child(K.L(l[0], th.fb, l[1], l[2], HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
		if s[3] != "":
			var row: Control = DmCard._send_row(mv, tk, state)
			root.add_child(row)
			_press(row, "Send 7 to Eri and ask ›")
			row.queue_free()
			net.log_put({"id": str(state.sent), "taken": 7})
			if s[3] == "failed":
				net.log_put({"id": str(state.goes_sent.id), "taken": 9, "saved": false, "note": "CON save: d20 (3) + 1 = 4 vs DC 11: failed"})
			elif s[3] == "skipped":
				net.log_put({"id": str(state.goes_sent.id), "undone": true, "skipped": true, "why": "Skipped"})
		box.add_child(DmCard._send_row(mv, tk, state))
		var p = K.P({"fill": Color(th.accent, 0.1), "radius": 10, "border": th.accent, "bw": 1.5}, box, [12, 8, 12, 8])
		v.add_child(p)
	var bg := ColorRect.new()
	bg.color = Color(th.bg.fill2)
	K.full(bg)
	root.add_child(bg)
	v.position = Vector2(20, 20)
	v.custom_minimum_size.x = 680
	v.size.x = 680
	root.add_child(v)
	await create_timer(0.3).timeout
	await _shot("dm")

func _shot(n: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join("save-%s.png" % n))

# The powers that are only a save (ui/dm_power.gd): a dragon's Frightful Presence before, during and after, its row, a
# breath's cone and a mummy's glare.
func _power_pics() -> void:
	var th: Dictionary = Themes.get_theme("obsidian")
	net._dm = ""
	_dm_table(net, [tok("d", "Ash", "adult-red-dragon", 10, 14, {"ed": "2014", "target": "eri"}), tok("m", "Mummy", "mummy", 12, 9, {"ed": "2024", "target": "eri"}),
		{"id": "holt", "name": "Holt", "art": "", "owner": "dev2", "c": 16, "r": 15}, {"id": "mira", "name": "Mira", "art": "", "owner": "dev3", "c": 11, "r": 9}, {"id": "bee", "name": "Bee", "art": "", "owner": "dev4", "c": 39, "r": 14}])
	net.away = {}
	net.sheets = {}
	for x in [["eri", "dev1", "Eri"], ["holt", "dev2", "Holt"], ["mira", "dev3", "Mira"], ["bee", "dev4", "Bee"]]:
		net.away[x[1]] = {"char": x[2], "name": x[0]}
		net.sheets[x[1]] = cleric(5, "2014")
		for f in net.fight.list:
			if f.id == x[0]:
				f.dev = x[1]
	var mv = load("res://ui/map_view.gd").new().setup(net.ch, th)
	mv.visible = false
	root.add_child(mv)
	await _frames()
	var tk: Dictionary = mv._tokens().filter(func(x): return str(x.get("id", "")) == "d")[0]
	var st := Monsters.of(tk)
	var acts := DmCard._acts(st)
	var fp := acts.find_custom(func(a): return str(a.name) == "Frightful Presence")
	var K = load("res://ui/kit.gd")
	var v = K.VB(14)
	var state := DmCard._state(mv, tk)
	state.merge({"target": "Eri", "target_dev": "dev1"}, true)
	v.add_child(DmCard._attack_row(mv, tk, st, acts[fp], fp, state))
	for step in ["ask", "rolling", "answered", "gold", "slow"]:
		var a: Dictionary = acts[fp]
		if step in ["gold", "slow"]:
			a = MS.modes(act("2014", "adult-copper-dragon" if step == "slow" else "adult-gold-dragon", "Breath"))[1]
		if step in ["ask", "gold", "slow"]:
			state.lines = DmCard._roll(st, a, mv, state, tk)
		if step == "rolling":
			for x in Power.who(mv, tk, state.send, net):
				if x.on:
					Power.ask(mv, tk, state, net, x)
			net.log_put({"id": str(state.asked[0].id), "taken": 0, "saved": false, "save_only": true, "note": "WIS save: d20 (4) + 4 = 8 vs DC 19: failed (now frightened)"})
			net.log_put({"id": str(state.asked[1].id), "taken": 0, "saved": true, "save_only": true, "note": "WIS save: d20 (17) + 4 = 21 vs DC 19: made it"})
		elif step == "answered":
			net.log_put({"id": str(state.asked[2].id), "taken": 0, "saved": false, "save_only": true, "note": "WIS save: d20 (9) + 4 = 13 vs DC 19: failed (now frightened)"})
		v.add_child(DmCard._result(mv, tk, st, acts, state))
	var bg := ColorRect.new()
	bg.color = Color(th.bg.fill2)
	K.full(bg)
	root.add_child(bg)
	v.position = Vector2(20, 20)
	v.custom_minimum_size.x = 680
	v.size.x = 680
	root.add_child(v)
	root.size.y = 3000
	await create_timer(0.4).timeout
	await _shot("powers")
