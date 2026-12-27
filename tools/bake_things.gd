extends SceneTree
# The furniture (core/things.gd) made ready for the app from Panel Maker's clay pieces, in our colours (the pick of
# 2026-12-27: stone as grey as our walls, a deeper wood, the rest a little quieter): art/things/ID.res, one mesh with its
# colours on the corners; ID.png, seen from above, 128 px a square; ID-icon.png, at an angle, for the DM's list.
# Args: GLBDIR OUTDIR (the GLBs: Panel Maker's clay pieces, and its plants, app/wild.gd plant, as tree-2, fir, bush and so on). It needs a window for the pictures: godot-offscreen.sh, with --path the app and a HOME of its own.
# Then `godot --headless --import`, for the pictures' .import files.
# Each model carries coarser sets of its triangles too (core/lighten.gd): Godot draws those when it's small on the screen.
const Lighten := preload("res://core/lighten.gd")
const PX := 128.0
# These look the same with half their triangles (the user, 2026-12-27: "with our polygon optimizer"). Not tree-2 and tree-3
# (a dent in the trunk) or bush-2 (its berries go).
const HALF := ["tree", "fir", "fir-2", "bush"]

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	OS.low_processor_usage_mode = false  # or no frame is drawn, and it waits for ever
	var a := OS.get_cmdline_user_args()
	for f in DirAccess.get_files_at(a[0]):
		if not f.ends_with(".glb"):
			continue
		var id := f.get_basename()
		var doc := GLTFDocument.new()
		var st := GLTFState.new()
		if doc.append_from_file(a[0].path_join(f), st) != OK:
			print("can't open ", f)
			continue
		var n: Node3D = doc.generate_scene(st)
		root.add_child(n)
		var mesh := one_mesh(n)
		n.queue_free()
		var light := Lighten.mesh(mesh, 0.5 if id in HALF else 1.0)
		var err := ResourceSaver.save(light, a[1].path_join(id + ".res"), ResourceSaver.FLAG_COMPRESS)
		var box := mesh.get_aabb()
		print("%s: saved %s, %d triangles of %d, %s at %s" % [id, error_string(err), Lighten.count(light), Lighten.count(mesh), box.size.snapped(Vector3.ONE * 0.01), box.position.snapped(Vector3.ONE * 0.01)])
		await _picture(mesh, a[1].path_join(id + ".png"), id, true)
		await _picture(mesh, a[1].path_join(id + "-icon.png"), id, false)
	quit()

# All its parts as one surface, so a piece is drawn in one go.
static func one_mesh(n: Node3D) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for mi in n.find_children("*", "MeshInstance3D", true, false):
		var xf: Transform3D = n.global_transform.affine_inverse() * mi.global_transform
		for i in mi.mesh.get_surface_count():
			var arr: Array = mi.mesh.surface_get_arrays(i)
			var cs: PackedColorArray = arr[Mesh.ARRAY_COLOR]
			for k in cs.size():
				cs[k] = toned(cs[k])
			var bare := []
			bare.resize(Mesh.ARRAY_MAX)
			for k in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_INDEX]:
				bare[k] = arr[k]
			bare[Mesh.ARRAY_COLOR] = cs
			var am := ArrayMesh.new()
			am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, bare)
			tool.append_from(am, 0, xf)
	return tool.commit()

# Our colours for a corner's.
static func toned(c: Color) -> Color:
	var l := c.r * 0.3 + c.g * 0.59 + c.b * 0.11
	var grey := 1.0 - smoothstep(0.20, 0.34, c.s) if c.b >= c.g - 0.02 else 0.0
	var brown := smoothstep(0.35, 0.5, c.s) if c.r > c.g and c.g > c.b and c.h > 0.03 and c.h < 0.11 and c.v < 0.68 else 0.0
	var out := Color(c.r * 0.90, c.g * 0.90, c.b * 0.90)
	out = out.lerp(Color(l * 0.98, l * 0.94, l * 0.86), grey)
	var w := Color(c.r * 0.80, c.g * 0.80, c.b * 0.80)
	var wl := w.r * 0.3 + w.g * 0.59 + w.b * 0.11
	return out.lerp(w.lerp(Color(wl, wl, wl), 0.12), brown)

func _picture(mesh: Mesh, to: String, id: String, top: bool) -> void:
	var box := mesh.get_aabb()
	var vp := SubViewport.new()
	vp.own_world_3d = true
	vp.transparent_bg = true
	vp.msaa_3d = Viewport.MSAA_8X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var sq := Vector2(ceilf(box.size.x - 0.08), ceilf(box.size.z - 0.08))
	vp.size = Vector2i(sq * PX) if top else Vector2i(256, 256)
	root.add_child(vp)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = 0.85
	mi.material_override = mat
	vp.add_child(mi)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	vp.add_child(cam)
	if top:
		# Tall ones lean back a little, so the books and the hearth show (else a plain plank).
		var lean := 38.0 if id in ["bookshelf", "fireplace"] else 0.0
		cam.size = sq.y
		if lean > 0.0:
			vp.size = Vector2i(256, 192)
			cam.size = 192.0 / PX
		cam.rotation_degrees = Vector3(-90 + lean, 0, 0)
		cam.position = (box.get_center() if lean > 0.0 else Vector3.ZERO) + cam.basis.z * 10.0
	else:
		cam.size = box.size.length() * 0.92
		var c := box.get_center()
		cam.look_at_from_position(c + Vector3(4, 4.2, 7), c)
	var e := WorldEnvironment.new()
	e.environment = Environment.new()
	e.environment.background_mode = Environment.BG_COLOR
	e.environment.background_color = Color(0, 0, 0, 0)
	e.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.environment.ambient_light_color = Color(0.72, 0.76, 0.86)
	e.environment.ambient_light_energy = 0.75
	vp.add_child(e)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-54, 34, 0)
	vp.add_child(sun)
	for i in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	vp.get_texture().get_image().save_png(to)
	vp.queue_free()
