# Pictures of Lay on Hands (core/lay_hands.gd, ui/lay_hands.gd): its window on yourself, on a friend,
# at level 14, on a 2014 undead; the row in the Bonus list; the counter on the sheet.
# godot-offscreen.sh 412x915 env HOME=/tmp/x … godot --path . -s res://tests/render_lay_hands.gd -- OUT_DIR me|friend|high|undead|bonus|sheet|features [theme]
extends SceneTree

const Check := preload("res://tests/lay_hands_check.gd")
const Play := preload("res://core/play.gd")
const Themes := preload("res://ui/themes.gd")

func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	var th: String = a[2] if a.size() > 2 else "obsidian"
	var net = load("res://core/table_net.gd").get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.save_cb = func(): pass
	var ch: Dictionary = Check.new().pal("2014" if a[1] == "undead" else "2024", 14 if a[1] == "high" else 5, {"state": {"damage": 14}, "display": {"theme": th}})
	Play.set_condition(ch, "Poisoned", true)
	if a[1] == "high":
		Play.set_condition(ch, "Frightened", true)
	ch.resources[1].used = 4
	net.role = "guest"
	net._dm = "dmdev"
	net.ch = ch
	net.shared_file = "t.jpg"
	net._guest_players = [{"id": "eri-dev", "name": "Eri Moss"}, {"id": "holt-dev", "name": "Holt"}]
	ch["maps"] = [{"map": "user://t.jpg", "table": true, "tokens": [{"id": "me1", "name": "Bee", "me": true, "c": 5, "r": 5},
		{"id": "t-eri", "name": "Eri Moss", "owner": "eri-dev", "c": 6, "r": 5}, {"id": "t-holt", "name": "Holt", "owner": "holt-dev", "c": 12, "r": 5},
		{"id": "sk", "name": "Skeleton", "art": "skeleton", "ed": "2014", "c": 5, "r": 6}]}]
	net.fight = {"on": true, "id": "f1", "round": 1, "cur": "me1", "list": [{"id": "me1", "name": "Bee", "dev": net.device_id(), "conds": [{"n": "Poisoned", "left": -1}]},
		{"id": "t-eri", "name": "Eri Moss", "dev": "eri-dev", "conds": [{"n": "Poisoned", "left": -1}, {"n": "Blinded", "left": -1}]}, {"id": "sk", "name": "Skeleton", "conds": []}]}
	var bg := ColorRect.new()
	bg.color = Themes.get_theme(th).bg.fill
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(bg)
	var sh = load("res://ui/sheet.gd").new().setup(ch)
	sh.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(sh)
	if a[1] == "features":
		sh.tab = "Features"
	sh.rebuild()
	var ui = load("res://ui/turn_ui.gd").new()
	root.add_child(ui)
	ui.net = net
	ui.set_character(ch, th)
	ui.active = a[1] == "bonus"
	for i in 30:
		await process_frame
	if a[1] == "bonus":
		ui._bonus_list()
	elif a[1] in ["me", "friend", "high", "undead"]:
		load("res://ui/lay_hands.gd").ask(self, Themes.get_theme(th), ch)
		await process_frame
		var w = root.get_node("LayHands")
		if a[1] in ["friend", "undead"]:
			for i in w._targets.size():
				if str(w._targets[i].name) == ("Eri Moss" if a[1] == "friend" else "Skeleton"):
					w._to = i
			w._start()
		if a[1] != "undead":
			w._toggle("Poisoned")
		w._fill()
	for i in 40:
		await process_frame
	root.get_texture().get_image().save_png(a[0].path_join("hands-%s.png" % a[1]))
	quit()
