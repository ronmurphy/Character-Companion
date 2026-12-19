# The fog and light layers over a map (ui/fx/fog.gdshader, light.gdshader) after making them cheaper
# for a slow tablet's graphics chip (Christmas, 2026-12-19): drawn with the old shaders and the new on
# the same masks, compared pixel by pixel.
#   the light layer: the same (the line of sight read once instead of twice at the same points);
#   the fog where it's clear: the same (nothing drawn, as before);
#   the fog's clouds: the noise now from a texture (a different random pattern of the same kind):
#     their brightness and contrast as before.
# Writes fog-before.png, fog-after.png, fog-diff.png (8x), light-diff.png to <out dir>; exits 1 when a
# rule fails. Needs a window (godot-offscreen.sh, HOME in /tmp) and the old shaders, e.g.:
#   git show <commit>:ui/fx/fog.gdshader > /tmp/x/old_fog.gdshader (and light), then
#   godot --path app -s res://tests/render_fog_check.gd -- <out dir> /tmp/x/old_fog.gdshader /tmp/x/old_light.gdshader
extends SceneTree

const MapShade := preload("res://ui/fx/map_shade.gd")

var fails := 0

func ok(what: String, cond: bool, got = null) -> void:
	if cond:
		print("PASS ", what)
	else:
		fails += 1
		print("FAIL ", what, "" if got == null else ": got %s" % [got])

func _initialize() -> void:
	OS.low_processor_usage_mode = false
	_run.call_deferred()

# A 72 x 54 mask (8 a square over 9 x 6.75 squares): clear, with a hidden room, a hidden round
# patch and a soft-edged strip (values between).
func _mask() -> Image:
	var img := Image.create(72, 54, false, Image.FORMAT_L8)
	img.fill(Color(0, 0, 0))
	for y in 54:
		for x in 72:
			var v := 0.0
			if x >= 8 and x < 32 and y >= 8 and y < 40:
				v = 1.0
			if Vector2(x, y).distance_to(Vector2(52, 20)) < 10.0:
				v = 1.0
			if y >= 44 and x >= 40:
				v = clampf((x - 40) / 24.0, 0.0, 1.0)
			img.set_pixel(x, y, Color(v, v, v))
	return img

func _shot(sh: Shader, params: Dictionary) -> Image:
	var vp := SubViewport.new()
	vp.size = Vector2i(864, 648)
	vp.transparent_bg = false
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var bg := ColorRect.new()
	bg.color = Color(0.55, 0.5, 0.42)
	bg.size = Vector2(vp.size)
	vp.add_child(bg)
	var r := ColorRect.new()
	r.size = Vector2(vp.size)
	var m := ShaderMaterial.new()
	m.shader = sh
	for k in params:
		m.set_shader_parameter(k, params[k])
	r.material = m
	vp.add_child(r)
	for i in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	var im: Image = vp.get_texture().get_image()
	im.convert(Image.FORMAT_RGB8)
	vp.queue_free()
	await process_frame
	return im

func _load_shader(path: String) -> Shader:
	var sh := Shader.new()
	sh.code = FileAccess.get_file_as_string(path)
	return sh

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 3:
		print("usage: -- <out dir> <old fog.gdshader> <old light.gdshader>")
		quit(2)
		return
	var out: String = args[0]
	var mask := _mask()
	var mtex := ImageTexture.create_from_image(mask)
	# One mask texel a square for the fog: many of the noise's cells, so its contrast isn't down to
	# the luck of a few random corners.
	var fog_squares := Vector2(72.0, 54.0)
	var squares := Vector2(9.0, 6.75)
	# Each mask texel: 0 clear, 1 deep in the fog, 2 near an edge (2 texels round).
	var cls := PackedByteArray()
	cls.resize(72 * 54)
	for my in 54:
		for mx in 72:
			var lo := 1.0
			var hi := 0.0
			for oy in range(-2, 3):
				for ox in range(-2, 3):
					var v := mask.get_pixel(clampi(mx + ox, 0, 71), clampi(my + oy, 0, 53)).r
					lo = minf(lo, v)
					hi = maxf(hi, v)
			cls[my * 72 + mx] = 0 if hi == 0.0 else (1 if lo == 1.0 else 2)
	for see in [0.0, 1.0]:
		var p := {"mask": mtex, "squares": fog_squares, "t": 37.0, "see": see, "noise_tex": MapShade.noise_tex()}
		var a: Image = await _shot(_load_shader(args[1]), p)
		var b: Image = await _shot(load("res://ui/fx/fog.gdshader"), p)
		var diff := Image.create(a.get_width(), a.get_height(), false, Image.FORMAT_RGB8)
		var clear_off := 0
		var clear_n := 0
		var deep := [[], []]  # luminance inside the hidden room, before and after
		for y in a.get_height():
			for x in a.get_width():
				var ca := a.get_pixel(x, y)
				var cb := b.get_pixel(x, y)
				var d := maxf(absf(ca.r - cb.r), maxf(absf(ca.g - cb.g), absf(ca.b - cb.b)))
				diff.set_pixel(x, y, Color(minf(1.0, d * 8.0), minf(1.0, d * 8.0), minf(1.0, d * 8.0)))
				var c: int = cls[int(y * 54 / a.get_height()) * 72 + int(x * 72 / a.get_width())]
				if c == 0:
					clear_n += 1
					if d > 1.0 / 255.0:
						clear_off += 1
				elif c == 1:
					deep[0].append(ca.get_luminance())
					deep[1].append(cb.get_luminance())
		var tag := "DM" if see > 0.0 else "player"
		if see == 0.0:
			a.save_png(out.path_join("fog-before.png"))
			b.save_png(out.path_join("fog-after.png"))
			diff.save_png(out.path_join("fog-diff.png"))
		ok("fog, %s: where it's clear, the same (%d pixels)" % [tag, clear_n], clear_n > 1000 and clear_off == 0, clear_off)
		var st := [_stats(deep[0]), _stats(deep[1])]
		print("FOG %s deep fog: before mean %.4f sd %.4f, after mean %.4f sd %.4f (%d pixels)" % [tag, st[0][0], st[0][1], st[1][0], st[1][1], deep[0].size()])
		ok("fog, %s: the clouds as bright as before" % tag, deep[0].size() > 1000 and absf(st[0][0] - st[1][0]) < 3.0 / 255.0, [st[0][0], st[1][0]])
		ok("fog, %s: and as cloudy (contrast within a third)" % tag, st[0][1] > 0.0 and absf(st[1][1] / st[0][1] - 1.0) < 0.34, [st[0][1], st[1][1]])
	# The 3D view's copy of the fog (ui/map_view_3d.gd _spatial_shader), on a plane over a pale floor,
	# seen from above: dark over the hidden room, the floor where it's clear. A copy that doesn't
	# compile draws nothing (the first build of this change, 2026-12-19: two COLOR =).
	var vp3 := SubViewport.new()
	vp3.size = Vector2i(400, 300)
	vp3.own_world_3d = true
	vp3.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp3)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 6.75
	cam.position = Vector3(0, 10, 0)
	cam.rotation_degrees = Vector3(-90, 0, 0)
	vp3.add_child(cam)
	var fl := MeshInstance3D.new()
	var fpm := PlaneMesh.new()
	fpm.size = Vector2(9.0, 6.75)
	fl.mesh = fpm
	var flm := StandardMaterial3D.new()
	flm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	flm.albedo_color = Color(0.8, 0.78, 0.72)
	fl.material_override = flm
	vp3.add_child(fl)
	var fog3 := MeshInstance3D.new()
	fog3.mesh = fpm
	fog3.position.y = 0.01
	var f3m := ShaderMaterial.new()
	f3m.shader = load("res://ui/map_view_3d.gd")._spatial_shader("fog")
	for k in {"mask": mtex, "squares": squares, "t": 37.0, "see": 0.0, "noise_tex": MapShade.noise_tex()}.keys():
		f3m.set_shader_parameter(k, {"mask": mtex, "squares": squares, "t": 37.0, "see": 0.0, "noise_tex": MapShade.noise_tex()}[k])
	fog3.material_override = f3m
	vp3.add_child(fog3)
	for i in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	var im3: Image = vp3.get_texture().get_image()
	im3.save_png(out.path_join("fog-3d.png"))
	var hidden_l := im3.get_pixel(int(0.28 * 400), int(0.44 * 300)).get_luminance()
	var clear_l := im3.get_pixel(int(0.47 * 400), int(0.15 * 300)).get_luminance()
	ok("fog in 3D: drawn, dark over the hidden room (%.2f) and clear elsewhere (%.2f)" % [hidden_l, clear_l], hidden_l < 0.2 and clear_l > 0.45)
	vp3.queue_free()
	# The light layer: the same.
	var pic := Image.create(64, 48, false, Image.FORMAT_RGB8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for y in 48:
		for x in 64:
			pic.set_pixel(x, y, Color(rng.randf(), rng.randf(), rng.randf()))
	var lmask := Image.create(72, 54, false, Image.FORMAT_L8)
	var los := Image.create(72, 54, false, Image.FORMAT_L8)
	var sight := Image.create(72, 54, false, Image.FORMAT_L8)
	for y in 54:
		for x in 72:
			lmask.set_pixel(x, y, Color.from_hsv(0, 0, [0.0, 160.0 / 255.0, 1.0][(x / 12 + y / 9) % 3]))
			los.set_pixel(x, y, Color.WHITE if x < 44 or y < 20 else Color.BLACK)
			sight.set_pixel(x, y, Color.WHITE if Vector2(x, y).distance_to(Vector2(30, 27)) < 18.0 else Color.BLACK)
	var lp := {"mask": ImageTexture.create_from_image(lmask), "sight": ImageTexture.create_from_image(sight), "pic": ImageTexture.create_from_image(pic),
		"los": ImageTexture.create_from_image(los), "memo": mtex, "has_sight": 1.0, "has_los": 1.0, "has_memo": 1.0, "squares": squares, "see": 0.0}
	var la: Image = await _shot(_load_shader(args[2]), lp)
	var lb: Image = await _shot(load("res://ui/fx/light.gdshader"), lp)
	var loff := 0
	var ldiff := Image.create(la.get_width(), la.get_height(), false, Image.FORMAT_RGB8)
	for y in la.get_height():
		for x in la.get_width():
			var ca := la.get_pixel(x, y)
			var cb := lb.get_pixel(x, y)
			var d := maxf(absf(ca.r - cb.r), maxf(absf(ca.g - cb.g), absf(ca.b - cb.b)))
			ldiff.set_pixel(x, y, Color(minf(1.0, d * 8.0), minf(1.0, d * 8.0), minf(1.0, d * 8.0)))
			if d > 1.0 / 255.0:
				loff += 1
	ldiff.save_png(out.path_join("light-diff.png"))
	ok("light: the same everywhere", loff == 0, loff)
	print("%d failed" % fails if fails else "all passed")
	quit(1 if fails else 0)

static func _stats(v: Array) -> Array:
	if v.is_empty():
		return [0.0, 0.0]
	var mean := 0.0
	for x in v:
		mean += x
	mean /= v.size()
	var sd := 0.0
	for x in v:
		sd += (x - mean) * (x - mean)
	return [mean, sqrt(sd / v.size())]
