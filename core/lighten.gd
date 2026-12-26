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
#   Lighten.scene(root, 12000, 512, shown)   thins every mesh under root, in place
#     shown(name) -> bool: whether that mesh is on show at the start; only those count towards the 12,000
#     (a model may carry ten mouths, one on show). Leave it out when all of them are.
#   Lighten.mesh(mesh, 0.2)                  one mesh with about a fifth of its triangles, with its LODs
#   Lighten.count(mesh)                      its triangles
#
# It can run in a thread, before the model is in the scene. 0.25 s on a laptop for 100,000 triangles.

const FEWEST := 60  # triangles: a small part (an eye, a buckle) is never thinned below this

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
	var small := {}  # a picture -> its small copy
	for mi in all:
		if not mi.mesh is ArrayMesh:
			continue
		if not done.has(mi.mesh):
			done[mi.mesh] = mesh(mi.mesh, share)
		mi.mesh = done[mi.mesh]
		for s in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(s) as BaseMaterial3D
			if m == null:
				continue
			# The dents a normal map draws don't show at this size, and it costs as much as the colours.
			m.normal_enabled = false
			m.normal_texture = null
			m.albedo_texture = _smaller(m.albedo_texture, px, small)
			m.emission_texture = _smaller(m.emission_texture, px, small)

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
	var thin := ImporterMesh.new()
	for s in from.get_surface_count():
		var kind := from.surface_get_primitive_type(s)
		var a := from.surface_get_arrays(s)
		var flags := from.surface_get_format(s) & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS
		if kind == Mesh.PRIMITIVE_TRIANGLES and share < 1.0:
			a = _thin(a, share, flags)
		thin.add_surface(kind, a, [], {}, from.surface_get_material(s), from.surface_get_name(s), flags)
	thin.generate_lods(60.0, 25.0, [])
	var out := thin.get_mesh()
	out.custom_aabb = from.custom_aabb
	return out

# The simplifier halves the triangles again and again: the step nearest to the share asked for.
static func _thin(a: Array, share: float, flags: int) -> Array:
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
		if absi(ix.size() - goal) < absi(best.size() - goal):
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
