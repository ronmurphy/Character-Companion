# Pictures of Help on a check outside a fight (ui/help_out.gd): the Skills tab's row, who, what with,
# helping, helped, the Status row and its card.
# godot-offscreen.sh 412x915 env HOME=/tmp/x … godot --path . -s res://tests/render_help_out.gd -- OUT_DIR row|who|what|helping|helped|status|card [theme] [2014|2024] [WxH]
extends SceneTree

const Check := preload("res://tests/help_out_check.gd")
const Themes := preload("res://ui/themes.gd")

func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	var th: String = a[2] if a.size() > 2 else "obsidian"
	var year: String = a[3] if a.size() > 3 else "2024"
	var net := Check.Dev.new()
	net.name = "TableNet"
	root.add_child(net)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	var ch: Dictionary = Check.new().who("Holt", year, {"display": {"theme": th}})
	ch.modifiers.append({"type": "proficiency", "subType": "thieves-tools"})
	ch["tester"] = true
	net.as_dev = "dev-holt"
	net.role = "guest"
	net.ch = ch
	if a[1] in ["helped", "status", "card"]:
		net._combat_in("dev-eri", {"t": "helped", "text": "", "rec": {"skill": "Stealth", "ab": ""}})
	if a[1] == "helping":
		net.help_out("dev-eri", "Eri", {"skill": "Athletics", "ab": ""})
	var vp: Viewport = root
	if a.size() > 4:  # "915x412": a phone on its side
		vp = SubViewport.new()
		vp.size = Vector2i(int(a[4].get_slice("x", 0)), int(a[4].get_slice("x", 1)))
		vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		root.add_child(vp)
	var bg := ColorRect.new()
	bg.color = Themes.get_theme(th).bg.fill
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	vp.add_child(bg)
	var sh = load("res://ui/sheet.gd").new().setup(ch)
	sh.set_anchors_preset(Control.PRESET_FULL_RECT)
	sh.tab = "Sheet" if a[1] == "status" else "Skills"
	vp.add_child(sh)
	for i in 20:
		await process_frame
	match a[1]:
		"who": sh.HelpOut.who(sh)
		"what": sh.HelpOut.what(sh, "dev-eri", "Eri")
		"card": sh.HelpOut.info(sh, sh.HelpOut.Core.on_me(net, ch)[0])
	for i in 40:
		await process_frame
	vp.get_texture().get_image().save_png(a[0].path_join("help-%s-%s-%s-%d.png" % [a[1], th, year, vp.size.x]))
	quit()
