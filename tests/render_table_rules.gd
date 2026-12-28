# Pictures of the five rules in tests/table_rules_check.gd, a 360-wide phone at twice its size.
# godot-offscreen.sh 720x1560 env HOME=/tmp/x … godot --path . -s res://tests/render_table_rules.gd -- OUT_DIR WHAT [THEME]
# WHAT: alert-swap cutting-words coins give-inspiration dim-light dim-called
extends SceneTree

const K := preload("res://ui/kit.gd")
const Check := preload("res://tests/mastery_check.gd")
const Themes := preload("res://ui/themes.gd")
const Fight := preload("res://core/fight.gd")
const Play := preload("res://core/play.gd")

func _initialize() -> void:
	load("res://tests/roll_tap.gd").on(self)  # the roll box's Roll, pressed
	_run.call_deferred()

func _frames(n := 8) -> void:
	for i in n:
		await process_frame

func _full(c: Control) -> Control:
	K.full(c)
	root.add_child(c)
	return c

func _run() -> void:
	OS.low_processor_usage_mode = false
	var a := OS.get_cmdline_user_args()
	var what: String = a[1]
	var th: String = a[2] if a.size() > 2 else "obsidian"
	var t: Dictionary = Themes.get_theme(th)
	K.S = 2.0
	root.size = Vector2i(720, 1560)
	root.content_scale_size = root.size
	var bg := ColorRect.new()
	bg.color = t.bg.fill
	_full(bg)
	var net = load("res://core/table_net.gd").get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.save_cb = func(): pass
	if what == "coins":
		var mq = load("res://ui/make_quick.gd").new().setup(t, "2024")
		_full(mq)
		mq._class_picked("Fighter")
		mq.page = "meet"
		mq.show_page()
		await _frames()
		mq._changed({"coins": ["class"]})
		await _frames()
		mq._kit_win()
	else:
		var y := "2014" if what in ["give-inspiration", "dim-light"] else "2024"
		var me: Dictionary = Check.hero("Bard", 6, [], y, {"display": {"theme": th}, "speeds": {"walk": 30}, "features": [{"name": "Alert"}, {"name": "Cutting Words"}],
			"resources": [{"name": "Bardic Inspiration", "max": 4, "used": 1, "reset": "long"}]})
		me.identity.name = "Mira"
		var pic := a[0].path_join("t.png")
		var im := Image.create(960, 960, false, Image.FORMAT_RGB8)
		im.fill(Color("4a4338"))
		im.save_png(pic)
		net.role = "guest"
		net._dm = "dmdev"
		net.ch = me
		net._guest_players = [{"name": "Morrow", "id": "dmdev", "dm": true}, {"name": "Holt", "id": "dev2"}, {"name": "Tamsin", "id": "dev3"}, {"name": "Mira", "id": net.my_id()}]
		me["maps"] = [{"map": pic, "table": true, "light": "dim" if what.begins_with("dim") else "day", "grid": {"across": 14, "down": 14}, "tokens": [{"id": "mira", "name": "Mira", "me": true, "c": 5, "r": 7},
			{"id": "g1", "name": "Mossback", "art": "ogre", "c": 8, "r": 6, "hp": 40, "hp_max": 59}, {"id": "holt", "name": "Holt", "owner": "dev2", "c": 7, "r": 7}]}]
		net.shared_file = "t.png"
		if what in ["alert-swap", "cutting-words"]:
			var f := Fight.new_fight()
			for x in [["holt", "Holt", "dev2", 19, 17], ["g1", "Mossback", "", 12, 13], ["mira", "Mira", net.my_id(), 8, 6], ["tam", "Tamsin", "dev3", null, 0]]:
				f.list.append({"id": x[0], "name": x[1], "dev": x[2], "art": "ogre" if x[2] == "" else "", "init": x[3], "d": x[4], "tie": 10, "conds": []})
			if what == "cutting-words":
				f.round = 2
				f.cur = "g1"
			net.fight = f
			_full(load("res://ui/map_view.gd").new().setup(me, t))
			var tu = load("res://ui/turn_ui.gd").new()
			tu.set_character(me, th)
			tu.active = true
			_full(tu)
			tu.net = net
			await _frames(20)
			if what == "cutting-words":
				net._log_merge({"k": "hit", "id": "h1", "from": "Mossback", "from_id": "g1", "art": "ogre", "to": "Holt", "to_dev": "dev2", "attack": "Greatclub", "roll": 17, "ac": 15, "dmg": 13, "taken": 13,
					"type": "bludgeoning", "at": Time.get_unix_time_from_system()})
		elif what == "dim-called":
			net._check_in({"id": "c1", "ab": "wis", "skill": "perception", "dc": 13, "why": "Watch the tree line"})
			await _frames()
			var on: Control = root.find_child("BySight", true, false)
			for down in [true, false]:
				var ev := InputEventMouseButton.new()
				ev.button_index = MOUSE_BUTTON_LEFT
				ev.pressed = down
				on.gui_input.emit(ev)
		else:
			Play.set_inspiration(me, true)
			var sh = load("res://ui/sheet.gd").new().setup(me)
			_full(sh)
			await _frames(20)
			if what == "dim-light":
				sh._roll_check("Perception check", 3, "check", "wis", {"sight": true})
			else:
				sh._give_insp()
	await _frames(40)
	root.get_texture().get_image().save_png(a[0].path_join("%s.png" % what))
	quit()
