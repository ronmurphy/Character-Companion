# Draws the app icon (app/icon.png, 512 px): a gold d20 on an obsidian tile.
# Needs a window: godot --path app -s res://tests/render_icon.gd
extends SceneTree

const K := preload("res://ui/kit.gd")
const Themes := preload("res://ui/themes.gd")

func _initialize() -> void:
	OS.low_processor_usage_mode = false  # draw every frame: renders wait for one
	K.S = 1.0
	_run.call_deferred()

func _run() -> void:
	var t := Themes.get_theme("obsidian")
	var vp := SubViewport.new()
	vp.size = Vector2i(512, 512)
	vp.transparent_bg = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var tile := K.shader_rect({"fill": Color("#1b222d"), "fill2": Color("#0d1117"), "radius": 112, "border": Color(t.accent, 0.8), "bw": 10.0, "top_hi": Color(1, 1, 1, 0.1)})
	tile.position = Vector2(0, 0)
	tile.size = Vector2(512, 512)
	tile.material.set_shader_parameter("size", tile.size)
	vp.add_child(tile)
	K.S = 8.0  # thicker lines: the icon's strokes scale with S
	var d := K.icon("d20", t.accent, 37.5)
	d.position = Vector2(106, 100)
	d.size = Vector2(300, 300)
	vp.add_child(d)
	for i in 8:
		await process_frame
	await RenderingServer.frame_post_draw
	vp.get_texture().get_image().save_png(ProjectSettings.globalize_path("res://icon.png"))
	print("saved icon")
	quit()
