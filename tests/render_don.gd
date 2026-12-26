# Pictures of armor and shields in a fight (ui/sheet.gd _don; the user's pick A, 2026-12-25), on the real sheet, with
# tests/don_check.gd's table.
# godot-offscreen.sh 1000x700 env HOME=/tmp/x … godot --path . -s res://tests/render_don.gd -- OUT.png WHAT WxH [SCALE] [THEME]
# WHAT: shield, used (the action's gone), swap, plate, due (the line on your next turn).
extends SceneTree

const K := preload("res://ui/kit.gd")
const Check := preload("res://tests/don_check.gd")
const Themes := preload("res://ui/themes.gd")

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	OS.low_processor_usage_mode = false
	var a := OS.get_cmdline_user_args()
	var what: String = a[1]
	K.S = float(a[3]) if a.size() > 3 else 2.0
	var th: String = a[4] if a.size() > 4 else "obsidian"
	var size := Vector2i(Vector2(int(a[2].get_slice("x", 0)), int(a[2].get_slice("x", 1))) * K.S)
	var vp := SubViewport.new()
	vp.size = size
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	root.size = size
	var net = load("res://core/table_net.gd").get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.save_cb = func(): pass
	var ck = Check.new()
	var bg := ColorRect.new()
	bg.color = Themes.get_theme(th).bg.fill
	K.full(bg)
	vp.add_child(bg)
	var mail := {"id": "cm", "name": "Chain Mail", "equipped": true, "quantity": 1, "armor": {"type": "heavy", "ac": 16}}
	var items := [mail, Check.weapon("Longsword", "1d8", "Slashing", ["Versatile"], {"versatile": "1d10"}), Check.SHIELD.merged({"equipped": what == "swap"}, true), Check.PLATE.duplicate(true)]
	if what == "swap":
		items.append(Check.SHIELD.merged({"id": "s2", "name": "Shield, +1", "equipped": false, "armor": {"type": "shield", "ac": 3}}, true))
	var me: Dictionary = Check.hero("Fighter", 5, items, "2024", {"display": {"theme": th}, "identity": {"name": "Holt", "species": "Human"}})
	for p in ["shields", "light-armor", "medium-armor", "heavy-armor"]:
		me.modifiers.append({"type": "proficiency", "subType": p})
	ck.table_of(net, me)
	net.role = "host"
	net.dm = "dmdev"
	net.lock_off = false
	net.fight.list = [net.fight.list[0].merged({"name": "Holt", "init": 15}, true), {"id": "w1", "name": "Wolf", "dev": "", "art": "wolf", "init": 5, "d": 5, "tie": 10, "conds": []}]
	me.maps[0].tokens[0].name = "Holt"
	net.fight.cur = "eri"
	if what == "due":
		load("res://core/don.gd").set_later(me, "sh", true, str(net.fight.id), "turn")
	if what == "used":
		net.turn_use("action", "Dodge")
	var page: Control = load("res://ui/sheet.gd").new().setup(me)
	vp.add_child(page)
	page.size = Vector2(size)
	var ui = load("res://ui/turn_ui.gd").new()
	vp.add_child(ui)
	ui.size = Vector2(size)
	ui.set_character(net.ch, th)
	ui.net = net
	ui.force_mode = "list" if what == "due" else ""
	ui.active = what == "due"
	ui.mark_dirty()
	for i in 20:
		await process_frame
	if what != "due":
		page._go("Gear")
		for i in 10:
			await process_frame
		page._toggle_equip({"plate": "pl", "swap": "s2"}.get(what, "sh"))
	for i in 60:
		await process_frame
	await RenderingServer.frame_post_draw
	vp.get_texture().get_image().save_png(a[0])
	print("wrote ", a[0])
	net.role = ""
	quit()
