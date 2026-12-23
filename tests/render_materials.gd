# Spell materials on a player's sheet (core/materials.gd): the open spell with and without its diamond,
# the cast's message, a plain spell without a pouch.
# godot-offscreen.sh 412x915 env HOME=/tmp/x … godot --path . -s res://tests/render_materials.gd -- OUT_DIR none|have|cast|plain
extends SceneTree

const Check := preload("res://tests/materials_check.gd")
const M := preload("res://core/materials.gd")
const Themes := preload("res://ui/themes.gd")

func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	var net = load("res://core/table_net.gd").get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.save_cb = func(): pass
	var list: Array = [["Light", "Cleric"], ["Bless", "Cleric"], ["Cure Wounds", "Cleric"], ["Identify", "Wizard"], ["Revivify", "Cleric"], ["Greater Restoration", "Cleric"]].map(func(x): return Check.spell(x[0], "2024", x[1]))
	if a[1] in ["none", "have"]:
		list = [list[4], list[2]]
	var gear := [Check.item("Amulet (holy symbol)"), Check.item("Diamond Dust (1,000 gp)")] + ([Check.item("Diamond (300 gp)")] if a[1] in ["have", "cast"] else [])
	if a[1] == "plain":
		gear = []
	var ch: Dictionary = Check.pc("2024", "Cleric", gear, list, {"display": {"theme": "obsidian"}})
	load("res://core/srd_spells.gd").fill(ch)
	net.ch = ch
	M.rule = "all" if a[1] == "plain" else "costly"
	var bg := ColorRect.new()
	bg.color = Themes.get_theme("obsidian").bg.fill
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(bg)
	var sh = load("res://ui/sheet.gd").new().setup(ch)
	sh.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(sh)
	sh.tab = "Spells"
	sh.open_spell = 0 if a[1] == "plain" else (5 if a[1] == "cast" else 0)
	sh.rebuild()
	for i in 30:
		await process_frame
	if a[1] == "cast":
		await sh._cast(4, -1)
	for i in 40:
		await process_frame
	root.get_texture().get_image().save_png(a[0].path_join("mat-%s.png" % a[1]))
	quit()
