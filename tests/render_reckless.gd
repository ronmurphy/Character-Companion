# A picture of the turn bar asking about Reckless Attack at the start of the next turn
# (tests/srd_fixes_check.gd checks it; the user's idea, 2026-12-17).
#   ~/.config/plasmallm/tools/godot-offscreen.sh 480x420 env HOME=/tmp/x XDG_DATA_HOME=/tmp/x/.local/share XDG_CONFIG_HOME=/tmp/x/.config godot --path app -s res://tests/render_reckless.gd -- OUTDIR
extends SceneTree

const Effects := preload("res://core/effects.gd")

func _initialize() -> void:
	OS.low_processor_usage_mode = false
	_run.call_deferred()

func _frames(n := 8) -> void:
	for i in n:
		await process_frame

func _run() -> void:
	var out: String = OS.get_cmdline_user_args()[0]
	var Fight = load("res://core/fight.gd")
	var ch := {"id": "rk", "meta": {"rules": "2024"}, "identity": {"name": "Grit"}, "classes": [{"name": "Barbarian", "level": 5, "hitDie": 12}],
		"abilities": {"str": {"base": 18}, "dex": {"base": 14}, "con": {"base": 16}, "int": {"base": 8}, "wis": {"base": 10}, "cha": {"base": 10}},
		"items": [], "spells": [], "features": [{"name": "Reckless Attack"}, {"name": "Extra Attack"}], "hp": {"base": 55}, "state": {}}
	var net = load("res://core/table_net.gd").get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.role = ""
	net.ch = ch
	net.save_cb = func(): pass
	var f: Dictionary = Fight.start([{"id": "a", "name": "Grit", "owner": net.device_id()}, {"id": "b", "name": "Goblin", "art": "goblin"}], net.device_id())
	Fight.set_init(f, "a", 18, 14)
	Fight.set_init(f, "b", 1, 1)
	Fight.next(f)
	net.fight = f
	net.turn = {}
	Effects.set_on(ch, "Reckless Attack", true)
	net.my_turn()
	Fight.next(f)
	Fight.next(f)
	var bg := ColorRect.new()
	bg.color = Color(0.32, 0.3, 0.26)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(bg)
	var ui = load("res://ui/turn_ui.gd").new()
	root.add_child(ui)
	ui.set_character(ch, "obsidian")
	ui.active = true
	ui.net = net
	await _frames(12)
	root.get_viewport().get_texture().get_image().save_png(out.path_join("reckless-ask.png"))
	print("saved ", out.path_join("reckless-ask.png"))
	quit(0)
