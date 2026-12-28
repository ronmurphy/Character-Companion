# Pictures of "Your turn" on a muted device (ui/turn_call.gd), over a picture of a screen or a plain colour.
# godot-offscreen.sh WxH env HOME=/tmp/x … godot --path . -s res://tests/render_turn_call.gd -- OUTDIR phone|laptop THEME WxH [BEHIND.png]
# OUTDIR gets words.png (1 s), glow.png (4 s) and gone.png (after the mouse moves).
extends SceneTree

const K := preload("res://ui/kit.gd")
const Call := preload("res://ui/turn_call.gd")
const Themes := preload("res://ui/themes.gd")

func _initialize() -> void:
	_run.call_deferred()

func _shot(to: String) -> void:
	for k in 3:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(to)

func _run() -> void:
	OS.low_processor_usage_mode = false
	var a := OS.get_cmdline_user_args()
	root.size = Vector2i(int(a[3].get_slice("x", 0)), int(a[3].get_slice("x", 1)))
	root.content_scale_size = Vector2i(915, 412) if a[1] == "phone" and root.size.x > root.size.y else Vector2i(412, 915)  # as main.gd _fit_phone
	var t: Dictionary = Themes.get_theme(a[2])
	var bg := ColorRect.new()
	bg.color = t.bg.fill
	K.full(bg)
	root.add_child(bg)
	if a.size() > 4:
		var im := TextureRect.new()
		im.texture = ImageTexture.create_from_image(Image.load_from_file(a[4]))
		im.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		im.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		K.full(im)
		root.add_child(im)
	var c := Call.call_out(self, t, "Goblin 1", OS.get_environment("LINE") if OS.get_environment("LINE") != "" else "Goblin 1, after Blanche", load("res://ui/map_view.gd").monster_pic("goblin"))
	c.set_process(false)
	c._process(1.2)
	await _shot(a[0].path_join("words.png"))
	c._process(2.4)
	await _shot(a[0].path_join("glow.png"))
	c._input(InputEventMouseMotion.new())
	c._process(0.5)
	await _shot(a[0].path_join("gone.png"))
	print("gone: ", Call.showing(self) == null)
	quit()
