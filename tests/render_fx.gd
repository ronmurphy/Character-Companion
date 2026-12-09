# Films the spell effects (ui/fx/*.gdshader) on a map, frame by frame: the bead flying from
# the caster, then the fire at several moments. For picking and checking the effects.
# ~/.config/plasmallm/tools/godot-offscreen.sh 900x560 --path . -s res://tests/render_fx.gd -- MAP_JPG OUT_DIR [shader names]
# FX_OCTAVES=3 in the environment: as a phone draws them.
extends SceneTree

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var img := Image.load_from_file(args[0])
	var out: String = args[1]
	var opts: Array = args.slice(2) if args.size() > 2 else ["fire_ball", "fire_wave", "fire_embers"]
	var vp := SubViewport.new()
	vp.size = Vector2i(900, 560)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var bg := TextureRect.new()
	var w := mini(img.get_width(), 900)
	var h := mini(img.get_height(), 560)
	bg.texture = ImageTexture.create_from_image(img.get_region(Rect2i((img.get_width() - w) / 2, (img.get_height() - h) / 2, w, h)))
	bg.size = Vector2(900, 560)
	bg.stretch_mode = TextureRect.STRETCH_SCALE
	vp.add_child(bg)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.2)
	dim.size = Vector2(900, 560)
	vp.add_child(dim)
	var sela := Vector2(130, 440)
	var at := Vector2(600, 230)
	var rad := 150.0
	var proj := {"t": -1.0}
	var toks := Control.new()
	toks.size = Vector2(900, 560)
	vp.add_child(toks)
	toks.draw.connect(func():
		toks.draw_circle(sela, 22, Color("4a7bd0"))
		toks.draw_arc(sela, 22, 0, TAU, 32, Color(1, 1, 1), 2.0, true)
		for g in [at + Vector2(-40, 30), at + Vector2(55, -20), at + Vector2(10, 90)]:
			toks.draw_circle(g, 20, Color(0.33, 0.48, 0.2))
			toks.draw_arc(g, 20, 0, TAU, 32, Color(0.9, 0.3, 0.25), 3.0, true)
		if proj.t >= 0.0:
			for k in 10:
				var ff := maxf(0.0, proj.t - k * 0.025)
				var pp: Vector2 = sela.lerp(at, ff) + Vector2(0, -sin(ff * PI) * 70)
				toks.draw_circle(pp, 11.0 - k, Color(1, 0.55, 0.15, 0.55 - k * 0.05))
			var pos: Vector2 = sela.lerp(at, proj.t) + Vector2(0, -sin(proj.t * PI) * 70)
			toks.draw_circle(pos, 13, Color(1, 0.6, 0.2, 0.6))
			toks.draw_circle(pos, 8, Color(1, 0.95, 0.8)))
	var fx := ColorRect.new()
	fx.size = Vector2(rad * 2.4, rad * 2.4)
	fx.position = at - fx.size / 2
	var mat := ShaderMaterial.new()
	fx.material = mat
	vp.add_child(fx)
	var times := [["proj", 0.6], ["age", 0.12], ["age", 0.8], ["age", 1.8], ["age", 2.7]]
	for opt in opts:
		mat.shader = load("res://ui/fx/%s.gdshader" % opt)
		if OS.get_environment("FX_OCTAVES") != "":
			mat.set_shader_parameter("octaves", int(OS.get_environment("FX_OCTAVES")))  # 3: as on a phone
		for k in times.size():
			var tt: Array = times[k]
			if tt[0] == "proj":
				proj.t = tt[1]
				fx.visible = false
			else:
				proj.t = -1.0
				fx.visible = true
				mat.set_shader_parameter("age", float(tt[1]))
			toks.queue_redraw()
			for i in 3:
				await process_frame
			vp.get_texture().get_image().save_png(out.path_join("fx-%s-%d.png" % [opt, k]))
	quit()
