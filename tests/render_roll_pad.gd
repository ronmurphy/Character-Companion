# A picture of the dice pad with its Send key (the user, 2026-12-17: "make the close and the send
# button the same then, a 'send and close' … we can use the general 'messenger send' icon"; pick B).
#   ~/.config/plasmallm/tools/godot-offscreen.sh 420x720 env HOME=/tmp/x XDG_DATA_HOME=/tmp/x/.local/share XDG_CONFIG_HOME=/tmp/x/.config godot --path app -s res://tests/render_roll_pad.gd -- OUTDIR
extends SceneTree

const RollPad := preload("res://ui/roll_pad.gd")
const Themes := preload("res://ui/themes.gd")

func _initialize() -> void:
	load("res://tests/roll_tap.gd").on(self)  # the roll box's Roll, pressed
	OS.low_processor_usage_mode = false
	_run.call_deferred()

func _frames(n := 8) -> void:
	for i in n:
		await process_frame

func _run() -> void:
	var out: String = OS.get_cmdline_user_args()[0]
	var t: Dictionary = Themes.get_theme("obsidian")
	var bg := ColorRect.new()
	bg.color = Color(0.32, 0.3, 0.26)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(bg)
	for lk in ["send"]:
		var p = RollPad.new().setup(t, "Longsword damage", "1d8", 3)
		root.add_child(p)
		p._press("6")
		await _frames(10)
		root.get_viewport().get_texture().get_image().save_png(out.path_join("pad-%s.png" % lk))
		p.queue_free()
		await _frames(2)
	print("saved ", out)
	quit(0)
