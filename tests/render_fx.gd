# Films the spell effects (ui/fx/*.gdshader) on a map, frame by frame: either the classic
# Fireball sequence (bead + 4 ages) or any shader/damage_type/shape combination.
# Usage:
#   ~/.config/plasmallm/tools/godot-offscreen.sh 900x560 --path . -s res://tests/render_fx.gd -- MAP_JPG OUT_DIR [specs...]
# Spec format:
#   shader                                    -> sphere, fire ramp, default 5 frames (backward compatible)
#   shader:damage_type[:shape[:arriving]]     -> e.g. fire_ball:cold:cone, arc_bolts:lightning:line,
#                                                mist_step:teleport:token:0, mist_step:teleport:token:1
# Env vars:
#   FX_OCTAVES=3          -> render as on a phone/tablet
#   FX_SHAPE=cone         -> default shape when omitted in spec (sphere|cone|line|cube|token)
#   FX_DAMAGE=cold        -> default damage type when omitted in spec
#   FX_SPAN=0.12          -> line width / length ratio (default 0.14)
#   FX_TIMES=0.25,1.1,2.4 -> comma-separated ages in seconds (skips bead; ideal for contact sheets)
extends SceneTree

const SpellFx := preload("res://ui/fx/spell_fx.gd")

func _parse_times(life_val: float) -> Array:
	var env := OS.get_environment("FX_TIMES").strip_edges()
	if env == "":
		return [["proj", 0.6], ["age", 0.12], ["age", 0.8], ["age", 1.8], ["age", 2.7]]
	var out := []
	for part in env.split(","):
		var s := part.strip_edges()
		if s.ends_with("%"):
			out.append(["age", float(s.trim_suffix("%")) / 100.0 * life_val])
		elif s != "":
			out.append(["age", float(s)])
	return out

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var img := Image.load_from_file(args[0])
	var out: String = args[1]
	var opts: Array = args.slice(2) if args.size() > 2 else ["fire_ball", "fire_wave", "fire_embers"]
	var def_damage := OS.get_environment("FX_DAMAGE").strip_edges()
	var def_shape := OS.get_environment("FX_SHAPE").strip_edges()
	var span_val := float(OS.get_environment("FX_SPAN")) if OS.get_environment("FX_SPAN") != "" else 0.14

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
	var state := {"t": -1.0, "mode": "sphere", "origin": at, "dir": Vector2.RIGHT, "rad": rad}

	var toks := Control.new()
	toks.size = Vector2(900, 560)
	vp.add_child(toks)
	toks.draw.connect(func():
		var mode: String = state.mode
		if mode == "token":
			# Single Medium creature centred on the frame: rect is 3 squares wide, token rim at r = 0.4.
			var c: Vector2 = state.origin
			var tr: float = float(state.rad) * 0.4
			toks.draw_circle(c, tr, Color("4a7bd0"))
			toks.draw_arc(c, tr, 0, TAU, 48, Color(1, 1, 1), 3.0, true)
		elif mode == "cone" or mode == "line":
			var o: Vector2 = state.origin
			var d: Vector2 = state.dir
			var side := Vector2(-d.y, d.x)
			var l: float = float(state.rad)
			# Caster at origin, goblins inside the cone/line.
			toks.draw_circle(o, 22, Color("4a7bd0"))
			toks.draw_arc(o, 22, 0, TAU, 32, Color(1, 1, 1), 2.0, true)
			var gs := [o + d * (l * 0.45) + side * (l * 0.08 if mode == "cone" else 0.0),
				o + d * (l * 0.75) - side * (l * 0.14 if mode == "cone" else 0.0),
				o + d * (l * 0.85) + side * (l * 0.22 if mode == "cone" else 0.0)]
			for g in gs:
				toks.draw_circle(g, 20, Color(0.33, 0.48, 0.2))
				toks.draw_arc(g, 20, 0, TAU, 32, Color(0.9, 0.3, 0.25), 3.0, true)
		else:
			toks.draw_circle(sela, 22, Color("4a7bd0"))
			toks.draw_arc(sela, 22, 0, TAU, 32, Color(1, 1, 1), 2.0, true)
			for g in [at + Vector2(-40, 30), at + Vector2(55, -20), at + Vector2(10, 90)]:
				toks.draw_circle(g, 20, Color(0.33, 0.48, 0.2))
				toks.draw_arc(g, 20, 0, TAU, 32, Color(0.9, 0.3, 0.25), 3.0, true)
			if state.t >= 0.0:
				for k in 10:
					var ff := maxf(0.0, state.t - k * 0.025)
					var pp: Vector2 = sela.lerp(at, ff) + Vector2(0, -sin(ff * PI) * 70)
					toks.draw_circle(pp, 11.0 - k, Color(1, 0.55, 0.15, 0.55 - k * 0.05))
				var pos: Vector2 = sela.lerp(at, state.t) + Vector2(0, -sin(state.t * PI) * 70)
				toks.draw_circle(pos, 13, Color(1, 0.6, 0.2, 0.6))
				toks.draw_circle(pos, 8, Color(1, 0.95, 0.8)))

	var fx := ColorRect.new()
	var mat := ShaderMaterial.new()
	fx.material = mat
	vp.add_child(fx)

	for raw_opt in opts:
		var spec := str(raw_opt)
		var parts := spec.split(":")
		var opt := parts[0]
		var dmg := parts[1] if parts.size() > 1 and parts[1] != "" else (def_damage if def_damage != "" else "fire")
		var sh := parts[2] if parts.size() > 2 and parts[2] != "" else (def_shape if def_shape != "" else "sphere")
		var arr := parts.size() > 3 and parts[3] in ["1", "true", "arrive", "in"]
		var has_custom := parts.size() > 1 or def_damage != "" or def_shape != ""

		var shd := SpellFx.shader(opt)
		if shd == null:
			push_error("render_fx: missing shader %s" % opt)
			continue
		mat.shader = shd
		var life_val := SpellFx.life_for(opt) if sh == "token" else SpellFx.LIFE
		mat.set_shader_parameter("life", life_val)
		mat.set_shader_parameter("seed", 1.0)
		if OS.get_environment("FX_OCTAVES") != "":
			mat.set_shader_parameter("octaves", int(OS.get_environment("FX_OCTAVES")))

		var origin := at
		var fx_rad := rad
		var dir_v := Vector2(0.92, -0.39).normalized()
		if sh == "cone" or sh == "line":
			origin = Vector2(210, 340)
			fx_rad = 380.0 if sh == "line" else 310.0
			dir_v = Vector2(0.94, -0.34).normalized()
		elif sh == "token":
			origin = Vector2(450, 280)
			fx_rad = 175.0
		else:
			origin = at
			fx_rad = rad

		state.mode = sh
		state.origin = origin
		state.dir = dir_v
		state.rad = fx_rad
		fx.size = Vector2(fx_rad * 2.4, fx_rad * 2.4)
		fx.position = origin - fx.size / 2.0

		var shader_shape := "sphere" if sh == "token" else sh
		if has_custom:
			SpellFx.apply(mat, dmg, shader_shape, dir_v, span_val, arr)
		else:
			# Preserve exact default uniforms for plain backward-compatible calls.
			SpellFx.apply(mat, "fire", "sphere", Vector2.RIGHT, span_val, false)

		var times := _parse_times(life_val)
		var tag := opt if not has_custom else spec.replace(":", "-")
		for k in times.size():
			var tt: Array = times[k]
			if tt[0] == "proj":
				state.t = tt[1]
				fx.visible = false
			else:
				state.t = -1.0
				fx.visible = true
				mat.set_shader_parameter("age", float(tt[1]))
			toks.queue_redraw()
			for i in 3:
				await process_frame
			vp.get_texture().get_image().save_png(out.path_join("fx-%s-%d.png" % [tag, k]))
	quit()
