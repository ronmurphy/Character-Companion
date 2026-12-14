# Renders the turn order with more than one fight (ui/turn_ui.gd, 2026-12-14): the DM's list and
# bar with a fight waiting (its chip goes there), and a phone in the waiting fight (its own fight,
# greyed, "Waiting ·"). Needs a window (godot-offscreen.sh):
#   godot --path app -s res://tests/render_waiting.gd -- OUT_DIR
extends SceneTree

const K := preload("res://ui/kit.gd")
const Themes := preload("res://ui/themes.gd")
const Fight := preload("res://core/fight.gd")

func _initialize() -> void:
	OS.low_processor_usage_mode = false
	K.S = 2.0
	_run.call_deferred()

func _e(id: String, nm: String, init, dev := "") -> Dictionary:
	return {"id": id, "name": nm, "dev": dev, "init": init, "tie": 10, "conds": []}

func _run() -> void:
	var out: String = OS.get_cmdline_user_args()[0]
	var t: Dictionary = Themes.get_theme("obsidian")
	var net = load("res://core/table_net.gd").get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	var me: String = net.device_id()
	var f_run := {"on": true, "id": "fb", "round": 3, "cur": "w1", "list": [_e("w1", "Wolf", 15), _e("j", "Jenna", 12, "devJ"), _e("w2", "Wolf", 6)]}
	var f_wait := {"on": true, "id": "fa", "round": 2, "cur": "b", "list": [_e("e", "Eri", 14, "devE"), _e("g", "Goblin", 11), _e("m", "Mira", 9, me), _e("b", "Bandit", 7)]}
	var vp := SubViewport.new()
	vp.size = Vector2i(1500, 1000)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var bg := ColorRect.new()
	bg.color = t.bg.fill
	bg.size = Vector2(vp.size)
	vp.add_child(bg)
	# The DM (the host): Jenna's fight running, Eri's waiting.
	net.role = "host"
	net.ch = {"kind": "dm", "identity": {"name": "DM"}, "maps": []}
	net.fight = f_run
	net.held = [f_wait]
	var tu = load("res://ui/turn_ui.gd").new()
	tu.t = t
	tu.net = net
	tu.process_mode = Node.PROCESS_MODE_DISABLED  # built here, not by its own frame
	vp.add_child(tu)
	var lst: Control = tu._list(net.fight)
	tu.add_child(lst)
	tu._scroll.custom_minimum_size = Vector2(0, tu._inner.get_combined_minimum_size().y)  # its rows (turn_ui _layout)
	lst.position = Vector2(20, 60)
	lst.size = Vector2(560, 0)
	var bar: Control = tu._bar(net.fight, false)
	tu.add_child(bar)
	bar.position = Vector2(620, 60)
	for s in [["The DM's turn order, as a list", Vector2(20, 14)], ["…as a bar", Vector2(620, 14)], ["Mira's phone: her fight waits", Vector2(620, 330)]]:
		var l := K.L(s[0], t.fh, 15, t.accent)
		l.position = s[1]
		vp.add_child(l)
	for i in 4:
		await process_frame
	# Mira's phone: in the waiting fight (the guest's view).
	net.role = "guest"
	net.dm = "devD"
	net.fight = f_run
	net.held = [f_wait]
	var tp = load("res://ui/turn_ui.gd").new()
	tp.t = t
	tp.net = net
	tp.ch = {}
	tp._area = Rect2(620, 380, 860, 300)
	tp.process_mode = Node.PROCESS_MODE_DISABLED
	vp.add_child(tp)
	tp._build()
	for i in 8:
		await process_frame
	await RenderingServer.frame_post_draw
	vp.get_texture().get_image().save_png(out.path_join("turn-waiting.png"))
	net.role = ""
	quit()
