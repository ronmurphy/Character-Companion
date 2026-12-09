# The agent's picture in each frame shape, on each theme: one picture to choose from.
#   godot-offscreen.sh 1200x700 godot --path app -s res://tests/render_frames.gd -- OUT.png
extends SceneTree

const K := preload("res://ui/kit.gd")
const Themes := preload("res://ui/themes.gd")
const Sheet := preload("res://ui/sheet.gd")

func _initialize() -> void:
	K.S = 2.0
	_run.call_deferred()

func _run() -> void:
	var out: String = OS.get_cmdline_user_args()[0]
	var vp := SubViewport.new()
	vp.size = Vector2i(1200, 230 * Themes.IDS.size())
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var col := VBoxContainer.new()
	vp.add_child(col)
	var pool: Array = load("res://core/agent_prefs.gd").wizards()  # the pack's, or "Wizard"
	var faces: Array = []
	for i in 6:
		faces.append(pool[i % pool.size()])
	for id in Themes.IDS:
		var t: Dictionary = Themes.get_theme(id)
		var row := K.HB(18)
		for i in K.FRAMES.size():
			var shape: String = K.FRAMES[i]
			var f: Control = K.framed(load(load("res://core/agent_prefs.gd").wizard_pic(faces[i])), 70, shape, t)
			row.add_child(K.VB(6, [K.center(f), K.L(shape, t.fb, 12, t.text2, HORIZONTAL_ALIGNMENT_CENTER)]))
		col.add_child(K.P(t.sheet, K.VB(8, [K.L(str(t.name), t.fh, 14, t.text), row]), [16, 10, 16, 10]))
	for i in 10:
		await process_frame
	vp.get_texture().get_image().save_png(out)
	quit()
