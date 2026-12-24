# Pictures of what the Bard's and Cleric's features do on screen (core/class_play.gd): a short rest with a
# bard's Song of Rest, 2024's Font of Inspiration on the sheet and in the bonus actions, Blessed Strikes asked
# at Cleric 7.
# godot-offscreen.sh 824x1830 env HOME=/tmp/x SC=2 godot --path . -s res://tests/render_class_play.gd -- OUT_DIR rest|sheet|bonus|level [theme]
extends SceneTree

const Check := preload("res://tests/mastery_check.gd")
const Themes := preload("res://ui/themes.gd")
const Maker := preload("res://core/maker.gd")
const Play := preload("res://core/play.gd")

func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	var th: String = a[2] if a.size() > 2 else "obsidian"
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	root.content_scale_size = Vector2i(412, 915)
	var net = load("res://core/table_net.gd").get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.save_cb = func(): pass
	var ck = Check.new()
	var me := {}
	match a[1]:
		"rest":
			me = Check.hero("Fighter", 5, [], "2014", {"identity": {"name": "Eri", "size": "Medium"}})
			Play.damage(me, 24)
		"level":
			me = Maker.make({"year": "2024", "class": "Cleric", "name": "Maud"})
			me.identity["levelling"] = "milestone"
			for i in 5:
				Maker.level(me, {"class": "Cleric"})
		_:
			me = Maker.make({"year": "2024", "class": "Bard", "name": "Linnet"})
			for i in 4:
				Maker.level(me, {"class": "Bard"})
			for r in me.resources:
				if r.name == "Bardic Inspiration":
					r["used"] = 2
	me["display"] = {"theme": th}
	ck.table_of(net, me)
	net.lock_off = true
	if a[1] in ["rest", "level"]:
		net.fight = {}
	var bg := ColorRect.new()
	bg.color = Themes.get_theme(th).bg.fill
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(bg)
	var sh = load("res://ui/sheet.gd").new().setup(me)
	sh.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(sh)
	sh.rebuild()
	var ui = load("res://ui/turn_ui.gd").new()
	root.add_child(ui)
	ui.net = net
	ui.set_character(me, th)
	ui.active = a[1] == "bonus"
	for i in 30:
		await process_frame
	match a[1]:
		"rest":
			net._guest_players = [{"name": "Eri", "id": net.my_id()}, {"name": "Linnet", "id": "d2", "song": 6}]
			sh._short_rest_menu()
			await process_frame
			seed(4)
			ck.tap(root.find_child("HdRoll", true, false))
		"sheet":
			var f = root.find_child("FontUse", true, false)
			var sc = f.get_parent() if f != null else null
			while sc != null and not sc is ScrollContainer:
				sc = sc.get_parent()
			if sc != null:
				sc.scroll_vertical = int(f.global_position.y - 500)
			print("FontUse ", f != null)
		"bonus":
			ui._bonus_list()
		"level":
			load("res://ui/level_up.gd").open_level(sh, 0)
	for i in 260 if a[1] == "rest" else 60:  # (the dice lie still first)
		await process_frame
	root.get_texture().get_image().save_png(a[0].path_join("class-%s.png" % a[1]))
	quit()
