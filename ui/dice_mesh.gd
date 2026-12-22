# A die to look at, built from its shape (core/dice_shapes.gd) and look (core/dice_looks.gd): the
# body, the rims along its edges and the numbers, each one mesh and one material, so a handful of
# dice stays cheap on an old phone (three draws a die, not one for each face and number). Meshes and
# materials are made once and shared. broken() gives the same die in pieces, for a natural 1.
extends RefCounted

const K := preload("res://ui/kit.gd")
const Shapes := preload("res://core/dice_shapes.gd")
const Looks := preload("res://core/dice_looks.gd")

const NUM_H := {"d4": 0.36, "d6": 0.72, "d8": 0.46, "d10": 0.36, "d12": 0.42, "d20": 0.32}  # a number's height
const TEX := 0.42  # how much of a skin's picture a die's width shows

static var _meshes := {}
static var _mats := {}

# A die as a node: "Body", "Rims" (when the look has them), "Nums". face: other words for the numbers
# (a d100's tens: "00", "10"…), by number.
static func die(kind: String, look_id: String, face := {}) -> Node3D:
	var l := Looks.look(look_id)
	var m := materials(l)
	var n := Node3D.new()
	_add(n, "Body", _body(kind), m.body)
	if l.rim_r > 0.0:
		_add(n, "Rims", _rims(kind, l.rim_r), m.rim)
	_add(n, "Nums", _nums(kind, face), m.num)
	return n

# The die in pieces: one node a face (its shard down to the middle, and its number), each at its
# place, with meta "out": the way it flies.
static func broken(kind: String, look_id: String) -> Node3D:
	var m := materials(Looks.look(look_id))
	var s := Shapes.solid(kind)
	var root := Node3D.new()
	for fi in s.faces.size():
		var c := Vector3.ZERO
		for i in s.faces[fi]:
			c += s.v[i]
		c /= s.faces[fi].size()
		var p := Node3D.new()
		p.position = c
		p.set_meta("out", s.normals[fi])
		root.add_child(p)
		var key := "shard %s %d" % [kind, fi]
		if not _meshes.has(key):
			var st := _start()
			_face(st, s, fi, -c)
			var f: Array = s.faces[fi]
			for k in f.size():
				var a: Vector3 = s.v[f[k]] - c
				var b: Vector3 = s.v[f[(k + 1) % f.size()]] - c
				var inner := -c * 0.85
				var out: Vector3 = (b - a).cross(inner - a).normalized()
				if out.dot((a + b) / 2.0) < 0.0:
					out = -out
				_tri(st, a, b, inner, out, [Vector2(a.x, a.y), Vector2(b.x, b.y), Vector2(inner.x, inner.y)])
			_meshes[key] = st.commit()
		_add(p, "Body", _meshes[key], m.body)
		var nk := "shard num %s %d" % [kind, fi]
		if not _meshes.has(nk):
			var st := _start()
			for lab in s.labels:
				if lab.face == fi:
					_print(st, kind, lab, str(lab.n), -c)
			_meshes[nk] = st.commit()
		_add(p, "Nums", _meshes[nk], m.num)
	return root

# {body, rim, num}: the look's materials, shared by every die that wears it.
static func materials(l: Dictionary) -> Dictionary:
	if _mats.has(l.id):
		return _mats[l.id]
	var body := _mat(l.body, l.rough, l.metal)
	body.metallic_specular = l.spec
	if l.tex != "" and ResourceLoader.exists(l.tex):
		body.albedo_texture = load(l.tex)
		body.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	if l.glass:
		body.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var rim := _mat(l.rim, l.rim_rough, l.rim_metal)
	if l.rim_glow > 0.0:
		rim.emission_enabled = true
		rim.emission = l.rim
		rim.emission_energy_multiplier = l.rim_glow
	var num := _mat(l.num, 0.6, 0.0)
	if l.num_glow:
		num.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mats[l.id] = {"body": body, "rim": rim, "num": num}
	return _mats[l.id]

static func _mat(c: Color, rough: float, metal: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic = metal
	return m

static func _add(to: Node3D, name: String, mesh: Mesh, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	mi.name = name
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF  # the tray lays its own soft one
	to.add_child(mi)

static func _start() -> SurfaceTool:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	return st

static func _body(kind: String) -> Mesh:
	var key := "body " + kind
	if not _meshes.has(key):
		var s := Shapes.solid(kind)
		var st := _start()
		for fi in s.faces.size():
			_face(st, s, fi, Vector3.ZERO)
		_meshes[key] = st.commit()
	return _meshes[key]

# A face, flat, a different patch of the skin's picture on each.
static func _face(st: SurfaceTool, s: Dictionary, fi: int, move: Vector3) -> void:
	var f: Array = s.faces[fi]
	var n: Vector3 = s.normals[fi]
	var x := n.cross(Vector3.UP if absf(n.y) < 0.9 else Vector3.RIGHT).normalized()
	var y := n.cross(x)
	var patch := Vector2(fi * 0.37, fi * 0.61)
	var uv := func(i): return Vector2(s.v[i].dot(x), s.v[i].dot(y)) * TEX + patch
	for k in range(1, f.size() - 1):
		_tri(st, s.v[f[0]] + move, s.v[f[k]] + move, s.v[f[k + 1]] + move, n, [uv.call(f[0]), uv.call(f[k]), uv.call(f[k + 1])])

# One triangle facing out along n (Godot's front faces wind clockwise).
static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, n: Vector3, uv: Array) -> void:
	var ps := [[a, uv[0]], [b, uv[1]], [c, uv[2]]]
	if (b - a).cross(c - a).dot(n) > 0.0:
		ps = [ps[0], ps[2], ps[1]]
	for p in ps:
		st.set_normal(n)
		st.set_uv(p[1])
		st.add_vertex(p[0])

# A rod along each edge and a ball at each corner, as one mesh.
static func _rims(kind: String, r: float) -> Mesh:
	var key := "rims %s %s" % [kind, r]
	if _meshes.has(key):
		return _meshes[key]
	var s := Shapes.solid(kind)
	var st := _start()
	var seen := {}
	for f in s.faces:
		for k in f.size():
			var a: int = mini(f[k], f[(k + 1) % f.size()])
			var b: int = maxi(f[k], f[(k + 1) % f.size()])
			if seen.has([a, b]):
				continue
			seen[[a, b]] = true
			var rod := CylinderMesh.new()
			rod.top_radius = r
			rod.bottom_radius = r
			rod.height = s.v[a].distance_to(s.v[b])
			rod.radial_segments = 6
			rod.rings = 0
			rod.cap_top = false
			rod.cap_bottom = false
			var y: Vector3 = (s.v[b] - s.v[a]).normalized()
			var x := y.cross(Vector3.UP if absf(y.y) < 0.9 else Vector3.RIGHT).normalized()
			st.append_from(rod, 0, Transform3D(Basis(x, y, x.cross(y)), (s.v[a] + s.v[b]) / 2.0))
	for p in s.v:
		var ball := SphereMesh.new()
		ball.radius = r * 1.04
		ball.height = r * 2.08
		ball.radial_segments = 6
		ball.rings = 3
		st.append_from(ball, 0, Transform3D(Basis.IDENTITY, p))
	_meshes[key] = st.commit()
	return _meshes[key]

static func _nums(kind: String, face: Dictionary) -> Mesh:
	var key := "nums %s %s" % [kind, face]
	if not _meshes.has(key):
		var st := _start()
		for lab in Shapes.solid(kind).labels:
			_print(st, kind, lab, str(face.get(lab.n, lab.n)), Vector3.ZERO)
		_meshes[key] = st.commit()
	return _meshes[key]

# A number as flat shapes on its face, no picture needed: sharp at any size. A 6 and a 9 get their
# dot where both are on the die.
static func _print(st: SurfaceTool, kind: String, lab: Dictionary, text: String, move: Vector3) -> void:
	if text in ["6", "9"] and Shapes.top(kind) > 8:
		text += "."
	var tm := TextMesh.new()
	tm.font = K.font("Lora", 700, true)  # Alegreya's, Fraunces' and Source Sans' 6 and 9 can't be made into shapes
	tm.font_size = 32
	tm.pixel_size = NUM_H[kind] * 1.3 / 32.0
	tm.depth = 0.0
	tm.curve_step = 1.0
	tm.text = text
	if tm.get_surface_count() == 0:
		return
	var up: Vector3 = lab.up
	var b := Basis(up.cross(lab.normal), up, lab.normal)
	st.append_from(tm, 0, Transform3D(b, lab.at + move + lab.normal * 0.008))
