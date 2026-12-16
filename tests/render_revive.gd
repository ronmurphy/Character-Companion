# Pictures of bringing a dead player back (tests/revive_check.gd checks it): the DM's card for a dead
# player with Bring back, and the caster's Revivify list (one in time, one too late).
#   ~/.config/plasmallm/tools/godot-offscreen.sh 900x1000 env HOME=/tmp/x XDG_DATA_HOME=/tmp/x/.local/share XDG_CONFIG_HOME=/tmp/x/.config godot --path app -s res://tests/render_revive.gd -- OUTDIR
extends SceneTree

const K := preload("res://ui/kit.gd")
const MapView := preload("res://ui/map_view.gd")
const Themes := preload("res://ui/themes.gd")

func _initialize() -> void:
	OS.low_processor_usage_mode = false
	_run.call_deferred()

func _frames(n := 6) -> void:
	for i in n:
		await process_frame

func _shot(out: String) -> void:
	await _frames()
	root.get_viewport().get_texture().get_image().save_png(out)
	print("saved ", out)

func _run() -> void:
	var out: String = OS.get_cmdline_user_args()[0]
	var t := Themes.get_theme("obsidian")
	var net = load("res://core/table_net.gd").get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.role = "guest"
	net._dm = net.device_id()  # this device is the DM
	var eri := {"id": "er", "identity": {"name": "Eri"}, "classes": [{"name": "Cleric", "level": 5, "hitDie": 8}], "abilities": {}, "items": [], "spells": [],
		"hp": {"base": 30}, "state": {"damage": 30, "deathSaves": {"success": 1, "fail": 3}, "conditions": [{"name": "Unconscious"}, {"name": "Prone"}]}}
	net.sheets["devE"] = eri
	var img := Image.create(640, 640, false, Image.FORMAT_RGB8)
	img.fill(Color(0.32, 0.3, 0.26))
	img.save_png(out.path_join("rv.png"))
	var dm := {"kind": "dm", "identity": {"name": "DM"}, "maps": [{"map": out.path_join("rv.png"), "grid": {"across": 10, "down": 10},
		"tokens": [{"id": "e1", "name": "Eri", "owner": "devE", "c": 3, "r": 3, "ds": "dead"}]}]}
	var mv = MapView.new().setup(dm, t)
	mv.on_save = func(): pass
	root.add_child(mv)
	mv.size = root.get_viewport().get_visible_rect().size
	await _frames()
	mv._sel = 0
	mv._show_token_bar()
	await _shot(out.path_join("revive-dm-card.png"))
	mv.queue_free()
	# The caster: Holt casts Revivify in round 17; Eri died in 15, Kip in 3.
	net._dm = "dmdev"
	var me: String = net.device_id()
	net.ch = {"id": "ho", "identity": {"name": "Holt"}, "classes": [{"name": "Cleric", "level": 5}], "abilities": {}, "items": [], "spells": []}
	net.fight = {"on": true, "id": "f1", "round": 17, "cur": "p1", "list": [{"id": "p1", "name": "Holt", "dev": me},
		{"id": "p2", "name": "Eri", "dev": "devE", "ds": {"state": "dead", "fail": 3, "died": 15}},
		{"id": "p3", "name": "Kip", "dev": "devK", "ds": {"state": "dead", "fail": 3, "died": 3}}]}
	var tu = load("res://ui/turn_ui.gd").new()
	tu.t = t
	tu.net = net
	tu.ch = net.ch
	root.add_child(tu)
	await process_frame
	tu.set_process(false)
	tu.revive("Revivify")
	await _shot(out.path_join("revive-pick.png"))
	net.role = ""
	quit(0)
