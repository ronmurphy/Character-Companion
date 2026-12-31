# House rules as built (ui/house_rules.gd) and the enemies' roll in the Fight! bar (ui/fight_pick.gd).
# godot-offscreen.sh 1200x800 env HOME=/tmp/x … godot --path . -s res://tests/render_house_rules.gd -- OUT_DIR on|off|player|fight|menu|more|home NAME
# (another size: --resolution 1200x800 after --path .)
extends SceneTree

const TableNet := preload("res://core/table_net.gd")
const MapView := preload("res://ui/map_view.gd")
const Themes := preload("res://ui/themes.gd")

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var out: String = args[0]
	var shot: String = args[1]
	var img := Image.create(1600, 1000, false, Image.FORMAT_RGB8)
	for y in 1000:
		for x in 1600:
			var s := 0.30 + 0.03 * float((x / 50 + y / 50) % 2)
			img.set_pixel(x, y, Color(s * 0.95, s * 0.9, s * 0.8))
	img.save_png(out.path_join("m.png"))
	var th: Dictionary = Themes.get_theme("obsidian")
	var toks: Array = range(4).map(func(i): return {"id": "g%d" % i, "name": "Goblin %d" % (i + 1), "art": "goblin", "ed": "2014", "hp": 7, "hp_max": 7, "ac": 15, "c": 10 + i * 2, "r": 8})
	toks += [{"id": "o1", "name": "Ogre", "art": "ogre", "hp": 59, "hp_max": 59, "ac": 11, "c": 13, "r": 11}, {"id": "holt", "name": "Holt", "owner": "dev1", "color": "#4f9fd0", "c": 15, "r": 14}]
	var rec := {"map": out.path_join("m.png"), "table": true, "grid": {"across": 32, "down": 20}, "tokens": toks}
	var net = TableNet.get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.ch = {"id": "dm", "identity": {"name": "DM"}, "maps": [rec], "display": {"theme": "obsidian"}}
	net.shared_file = "m.png"
	net.role = "guest"
	net.status = "At Brightwater's table"
	net._dm = net.device_id()
	await process_frame
	var bg := ColorRect.new()
	bg.color = th.bg.fill
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(bg)
	var mv = MapView.new().setup(net.ch, th)
	mv.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(mv)
	for i in 20:
		await process_frame
	net.house = {"use": "on", "potion": "bonus", "mon_init": "all", "ammo": "off", "max_hp": "on", "weight": "off", "materials": "costly", "attune": "on"}
	match shot:
		"off":
			net.set_house("use", "off")
		"player":
			net._dm = "someone"
	match shot:
		"on", "off", "player":
			load("res://ui/house_rules.gd").open(self, th, net)
		"menu":
			mv._table_menu()
		"more":
			for c in mv.find_children("*", "Label", true, false).filter(func(l): return l.text == "•••"):
				var p: Node = c
				while p is Control and p.gui_input.get_connections().is_empty():
					p = p.get_parent()
				for down in [true, false]:
					var ev := InputEventMouseButton.new()
					ev.button_index = MOUSE_BUTTON_LEFT
					ev.pressed = down
					p.gui_input.emit(ev)
		"home":
			mv.queue_free()
			net.role = ""
			var Home = load("res://ui/dm_home.gd")
			Home.PATH = out.path_join("dm.json")
			var home = Home.new().setup(null)
			root.add_child(home)
		"fight":
			var p = load("res://ui/fight_pick.gd").open(mv)
			await process_frame
			p._whole_map()
	for i in 40:
		await process_frame
	root.get_texture().get_image().save_png(out.path_join("house-%s.png" % (args[2] if args.size() > 2 else shot)))
	quit()
