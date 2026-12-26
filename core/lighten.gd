extends RefCounted
# Makes a 3D model light enough for a phone, while the app runs: fewer triangles, smaller pictures.
# The user's idea, 2026-12-26 ("work on a code that you both could use"), shared by two apps, Character
# Companion (its figures on the map) and Panel Maker (its big scenes). Keep the two copies the same:
# nothing in here may know which app it's in.
#
# About 12,000 triangles suit a person on a map. Each model also carries coarser sets of the same
# triangles (LODs): Godot draws one of those once the model is so small on the screen that the
# difference is under a pixel, and the full 12,000 again close up. Nobody has to choose.
#
#   Lighten.scene(root, 12000, 512, shown)   thins every mesh under root, a model that's loaded already
#     shown(name) -> bool: whether that mesh is on show at the start; only those count towards the 12,000
#     (a model may carry ten mouths, one on show). Leave it out when all of them are.
#     The model's own meshes and materials aren't changed (a full-size copy may be on show): its parts
#     get new ones. Paint, mix or measure the parts first, thin last.
#   Lighten.file(state, 12000, 512, shown)   the same for a .glb just read, between GLTFDocument's
#     append_from_file and generate_scene. Much quicker in a running app: nothing is fetched back from
#     the graphics card, which costs a frame for every part.
#   Lighten.mesh(mesh, 0.2)                  one mesh with about a fifth of its triangles, with its LODs
#   Lighten.count(mesh)                      its triangles
#
# It can run in a thread, before the model is in the scene. 0.25 s on a laptop for 100,000 triangles.

static var stop := false  # set it from the main thread (the app closes): file() gives up at its next part

const FEWEST := 200  # triangles: a part this small (an eye, a brow, a buckle) stays whole, and none is thinned below it

static func count(m: Mesh) -> int:
	var n := 0
	if m is ArrayMesh:
		for s in m.get_surface_count():
			n += _corners(m, s) / 3
	return n

static func _corners(m: ArrayMesh, s: int) -> int:
	if m.surface_get_primitive_type(s) != Mesh.PRIMITIVE_TRIANGLES:
		return 0
	var ix := m.surface_get_array_index_len(s)
	return ix if ix > 0 else m.surface_get_array_len(s)

static func scene(root: Node, want: int, px: int, shown := Callable()) -> void:
	var all := root.find_children("*", "MeshInstance3D", true, false)
	if root is MeshInstance3D:
		all.append(root)
	var total := 0
	for mi in all:
		if not shown.is_valid() or shown.call(String(mi.name)):
			total += count(mi.mesh)
	var share := minf(1.0, float(want) / maxf(1.0, total))
	var done := {}   # a mesh -> its thin one: two parts may share it
	var small := {}  # a picture or a material -> its small copy
	for mi in all:
		if not mi.mesh is ArrayMesh:
			continue
		var own: Mesh = mi.mesh
		if not done.has(own):
			done[own] = mesh(own, share)
			if done[own] != own:
				for s in own.get_surface_count():
					done[own].surface_set_material(s, _light(own.surface_get_material(s), px, small))
		mi.mesh = done[own]
		for s in own.get_surface_count():
			var over: Material = mi.get_surface_override_material(s)
			if over == null and done[own] == own:
				over = own.surface_get_material(s)
			if over != null:
				mi.set_surface_override_material(s, _light(over, px, small))

static func file(st: GLTFState, want: int, px: int, shown := Callable()) -> void:
	var meshes := st.get_meshes()
	var total := 0
	for nd in st.get_nodes():
		if nd.mesh >= 0 and nd.mesh < meshes.size() and (not shown.is_valid() or shown.call(String(nd.resource_name))):
			total += _count_of(meshes[nd.mesh].mesh)
	var share := minf(1.0, float(want) / maxf(1.0, total))
	for gm in meshes:
		if stop:
			return
		gm.mesh = _made(gm.mesh, share)
	var small := {}
	for m in st.get_materials():
		if stop:
			return
		if m is BaseMaterial3D:
			_lighter(m, px, small)  # this file was just read: nobody else has these

static func _count_of(im: ImporterMesh) -> int:
	var n := 0
	for s in im.get_surface_count():
		if im.get_surface_primitive_type(s) == Mesh.PRIMITIVE_TRIANGLES:
			var a := im.get_surface_arrays(s)
			n += (a[Mesh.ARRAY_INDEX].size() if a[Mesh.ARRAY_INDEX] != null else a[Mesh.ARRAY_VERTEX].size()) / 3
	return n

# A material's light copy, made once.
static func _light(m: Material, px: int, small: Dictionary) -> Material:
	if not m is BaseMaterial3D:
		return m
	if not small.has(m):
		small[m] = m.duplicate()
		_lighter(small[m], px, small)
	return small[m]

static func _lighter(m: BaseMaterial3D, px: int, small: Dictionary) -> void:
	# The dents a normal map draws don't show at this size, and it costs as much as the colours.
	m.normal_enabled = false
	m.normal_texture = null
	for k in ["albedo_texture", "emission_texture", "metallic_texture", "roughness_texture", "ao_texture"]:
		m.set(k, _smaller(m.get(k), px, small))  # the last three are often one picture: made once

static func _smaller(t: Texture2D, px: int, small: Dictionary) -> Texture2D:
	if t == null or maxi(t.get_width(), t.get_height()) <= px:
		return t
	if not small.has(t):
		var im := t.get_image()
		if im == null:
			return t
		if im.is_compressed():
			im.decompress()
		var k := float(px) / maxi(im.get_width(), im.get_height())
		im.resize(maxi(1, roundi(im.get_width() * k)), maxi(1, roundi(im.get_height() * k)), Image.INTERPOLATE_LANCZOS)
		im.generate_mipmaps()
		small[t] = ImageTexture.create_from_image(im)
	return small[t]

static func mesh(from: ArrayMesh, share: float) -> ArrayMesh:
	if from.get_blend_shape_count() > 0:
		return from  # its shapes would have to be thinned the same way
	var whole := ImporterMesh.new()
	for s in from.get_surface_count():
		whole.add_surface(from.surface_get_primitive_type(s), from.surface_get_arrays(s), [], {}, from.surface_get_material(s),
			from.surface_get_name(s), from.surface_get_format(s) & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS)
	var out := _made(whole, share).get_mesh()
	out.custom_aabb = from.custom_aabb
	return out

static func _made(from: ImporterMesh, share: float) -> ImporterMesh:
	if from.get_blend_shape_count() > 0:
		return from
	var thin := ImporterMesh.new()
	for s in from.get_surface_count():
		var kind := from.get_surface_primitive_type(s)
		var a := from.get_surface_arrays(s)
		var flags := from.get_surface_format(s) & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS
		if kind == Mesh.PRIMITIVE_TRIANGLES and share < 1.0:
			a = _thin(a, share, flags)
		thin.add_surface(kind, a, [], {}, from.get_surface_material(s), from.get_surface_name(s), flags)
	thin.resource_name = from.resource_name
	thin.generate_lods(60.0, 25.0, [])
	return thin

# The simplifier halves the triangles again and again: the step nearest to the share asked for.
static func _thin(a: Array, share: float, flags: int) -> Array:
	if (a[Mesh.ARRAY_INDEX].size() if a[Mesh.ARRAY_INDEX] != null else a[Mesh.ARRAY_VERTEX].size()) <= FEWEST * 3:
		return a
	var im := ImporterMesh.new()
	im.add_surface(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, null, "", flags)
	im.generate_lods(60.0, 25.0, [])
	a = im.get_surface_arrays(0)
	if a[Mesh.ARRAY_INDEX] == null:
		return a
	var best: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	var goal := maxi(FEWEST * 3, int(best.size() * share))
	for l in im.get_surface_lod_count(0):
		var ix := im.get_surface_lod_indices(0, l)
		# By proportion: in plain numbers the coarser of two is always the nearer, and hair made of loose
		# locks went from 3,400 triangles to 1,100 for a goal of 2,100, and lost its whole front.
		if ix.size() > 0 and absf(log(float(ix.size()) / goal)) < absf(log(float(best.size()) / goal)):
			best = ix
	return _pack(a, best)

# Only the corners those triangles still use: a phone moves every corner with the bones, used or not.
static func _pack(a: Array, ix: PackedInt32Array) -> Array:
	var n: int = a[Mesh.ARRAY_VERTEX].size()
	var to := PackedInt32Array()
	to.resize(n)
	to.fill(-1)
	var from := PackedInt32Array()
	var new_ix := PackedInt32Array()
	new_ix.resize(ix.size())
	for k in ix.size():
		var i := ix[k]
		if to[i] < 0:
			to[i] = from.size()
			from.append(i)
		new_ix[k] = to[i]
	var out := []
	out.resize(Mesh.ARRAY_MAX)
	for k in Mesh.ARRAY_MAX:
		var src = a[k]
		if src == null or k == Mesh.ARRAY_INDEX:
			continue
		var each: int = src.size() / n
		var dst = src.duplicate()
		dst.resize(from.size() * each)
		for j in from.size():
			for e in each:
				dst[j * each + e] = src[from[j] * each + e]
		out[k] = dst
	out[Mesh.ARRAY_INDEX] = new_ix
	return out
