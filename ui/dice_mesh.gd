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
	var l := Looks.look(look_id, which(kind, face))
	var m := materials(l)
	var n := Node3D.new()
	if l.gummi:
		_add(n, "Inside", _engraved(kind), m.inside)  # its far side, seen through the near one
	if l.engraved or l.gummi:
		_add(n, "Body", _engraved(kind), _engraving(l, kind) if l.engraved else m.body)
	else:
		_add(n, "Body", _body(kind), m.body)
	if l.rim_r > 0.0:
		_add(n, "Rims", _rims(kind, l.rim_r), m.rim)
	var k: float = l.num_k * (ENGRAVED_K.get(which(kind, face), 1.0) if l.engraved else 1.0)
	if l.num_edge.a > 0.0:
		_add(n, "NumEdge", _nums(kind, face, k, true), m.num_edge)
	_add(n, "Nums", _nums(kind, face, k), m.num)
	return n

# Which die of a set it is: a d100's tens ("00", "10"…) are a d10 of their own.
static func which(kind: String, face: Dictionary) -> String:
	return "d%" if kind == "d10" and str(face.get(10, "")) == "00" else kind

# The die in pieces: one node a face (its shard down to the middle, and its number), each at its
# place, with meta "out": the way it flies.
static func broken(kind: String, look_id: String) -> Node3D:
	var m := materials(Looks.look(look_id, kind))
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
	if l.engraved:
		body.albedo_color = l.num  # its shards, on a natural 1, are plain gold
	var rim := _mat(l.rim, l.rim_rough, l.rim_metal)
	if l.rim_glow > 0.0:
		rim.emission_enabled = true
		rim.emission = l.rim
		rim.emission_energy_multiplier = l.rim_glow
	var num := _mat(l.num, 0.6, 0.0)
	if l.num.get_luminance() < 0.35:
		num.metallic_specular = 0.05  # dark, not grey
		num.roughness = 1.0
	if l.num_glow:
		num.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if l.engraved:
		num.emission_enabled = true
		num.emission = l.num
		num.emission_energy_multiplier = 0.35
	_mats[l.id] = {"body": body, "rim": rim, "num": num, "num_edge": _mat(l.num_edge, 1.0, 0.0)}
	_mats[l.id].num_edge.metallic_specular = 0.05
	if l.gummi:
		_mats[l.id].body = _shaded(GUMMI, {"body": l.body})
		_mats[l.id]["inside"] = _shaded(GUMMI_INSIDE, {"body": l.body})
		_mats[l.id].inside.render_priority = -1
	return _mats[l.id]

# A gummy candy: its colour lit from inside, lighter where the light comes through its middle, and
# the far side's faces showing through (the user's own set, 2026-12-23).
const GUMMI := """shader_type spatial;
render_mode blend_mix, cull_back, depth_draw_opaque;
uniform vec4 body : source_color;
void fragment() {
	float side = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float bend = 1.0 - smoothstep(0.012, 0.07, UV2.x);  // its soft edges catch the light
	ALBEDO = body.rgb * 0.75;
	EMISSION = body.rgb * mix(0.55, 0.22, side) + mix(body.rgb, vec3(1.0), 0.35) * bend * 0.3;
	ROUGHNESS = 0.4;
	SPECULAR = 0.5;
	ALPHA = clamp(mix(0.6, 0.9, side) + bend * 0.3, 0.0, 1.0);
}"""
const GUMMI_INSIDE := """shader_type spatial;
render_mode blend_mix, cull_front, unshaded, depth_draw_never;
uniform vec4 body : source_color;
varying vec3 out_way;
void vertex() { out_way = (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz; }
void fragment() {
	float lit = 0.5 + 0.5 * dot(normalize(out_way), normalize(vec3(0.5, -0.45, 0.6)));
	ALBEDO = body.rgb * mix(0.35, 1.5, lit * lit);
	ALPHA = 0.94;
}"""

# Metal lines over a dark ground: each face's edge, a ring round its number and curls between (the
# user's gold d20). UV: from the number's middle; UV2.x: from the face's edge (_engraved).
const ENGRAVED := """shader_type spatial;
uniform sampler2D curls : repeat_enable, filter_linear_mipmap;
uniform vec4 gold : source_color;
uniform vec4 ground : source_color;
uniform float ring;
uniform float rim;
void fragment() {
	float r = length(UV);
	float soft = fwidth(r) + 0.004;
	float edge = 1.0 - smoothstep(rim - soft, rim + soft, UV2.x);
	float band = 1.0 - smoothstep(rim * 0.42 - soft, rim * 0.42 + soft, abs(r - ring));
	float lines = texture(curls, UV * 1.25).r * smoothstep(ring, ring + soft, r);
	// Small (someone else's dice on the map): the ring and the curls fade, or the number is lost among them.
	float near = 1.0 - smoothstep(0.018, 0.031, max(length(dFdx(UV)), length(dFdy(UV))));
	float g = clamp(max(edge, max(band * near, lines * mix(0.12, 1.0, near))), 0.0, 1.0);
	// The tray's sky is too plain to shine in, so the shine is worked out here: a bright window above, a dark floor.
	vec3 to = reflect(-VIEW, NORMAL);
	float shine = 0.42 + 0.48 * smoothstep(-0.35, 0.75, to.y) + 0.9 * pow(max(dot(to, normalize(vec3(-0.35, 0.55, 0.75))), 0.0), 9.0);
	ALBEDO = mix(ground.rgb, gold.rgb * 0.35, g);
	METALLIC = 0.0;
	ROUGHNESS = mix(0.6, 0.3, g);
	SPECULAR = mix(0.15, 0.6, g);
	EMISSION = gold.rgb * g * shine;
}"""
const RING := {"d4": 0.19, "d6": 0.4, "d8": 0.27, "d10": 0.235, "d12": 0.3, "d20": 0.225}  # its middle to its number's ring
const ENGRAVED_K := {"d%": 0.8, "d20": 1.14}  # its numbers' size, to fit the ring (a d100's tens are two digits)

static var _shaders := {}

static func _shaded(code: String, params: Dictionary) -> ShaderMaterial:
	if not _shaders.has(code):
		_shaders[code] = Shader.new()
		_shaders[code].code = code
	var m := ShaderMaterial.new()
	m.shader = _shaders[code]
	for k in params:
		m.set_shader_parameter(k, params[k])
	return m

static func _engraving(l: Dictionary, kind: String) -> ShaderMaterial:
	var key := "%s %s" % [l.id, kind]
	if not _mats.has(key):
		_mats[key] = _shaded(ENGRAVED, {"curls": load(Looks.ART + "curls.png"), "gold": l.num, "ground": l.body, "ring": RING[kind], "rim": 0.055 if kind != "d20" else 0.042})
	return _mats[key]

# The body for ENGRAVED: each face as triangles round the middle of its number (a d4's three numbers:
# a third of the face each).
static func _engraved(kind: String) -> Mesh:
	var key := "engraved " + kind
	if _meshes.has(key):
		return _meshes[key]
	var s := Shapes.solid(kind)
	var st := _start()
	for lab in s.labels:
		var f: Array = s.faces[lab.face]
		var n: Vector3 = lab.normal
		var x: Vector3 = (lab.up as Vector3).cross(n)
		var c := Vector3.ZERO
		for i in f:
			c += s.v[i]
		c /= f.size()
		var ring := []  # what goes round: the face's corners, or a d4's third
		if kind == "d4":
			var k := 0
			for i in f.size():
				if s.v[f[i]].distance_to(lab.at) < s.v[f[k]].distance_to(lab.at):
					k = i
			var here: Vector3 = s.v[f[k]]
			ring = [c, (here + s.v[f[(k + 2) % 3]]) / 2.0, here, (here + s.v[f[(k + 1) % 3]]) / 2.0]
		else:
			ring = f.map(func(i): return s.v[i])
		var far := func(p: Vector3) -> float:  # to the nearest edge
			var best := INF
			for i in f.size():
				var a: Vector3 = s.v[f[i]]
				var along: Vector3 = (s.v[f[(i + 1) % f.size()]] - a).normalized()
				best = minf(best, ((p - a) - along * (p - a).dot(along)).length())
			return best
		for i in ring.size():
			var tri := [lab.at, ring[i], ring[(i + 1) % ring.size()]]
			if (tri[1] - tri[0]).cross(tri[2] - tri[0]).dot(n) > 0.0:
				tri = [tri[0], tri[2], tri[1]]
			for p in tri:
				st.set_normal(n)
				st.set_uv(Vector2((p - lab.at).dot(x), (p - lab.at).dot(lab.up)))
				st.set_uv2(Vector2(far.call(p), 0.0))
				st.add_vertex(p)
	_meshes[key] = st.commit()
	return _meshes[key]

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

# edge: a little wider all round, to lie under the number as its outline (num_edge).
static func _nums(kind: String, face: Dictionary, size := 1.0, edge := false) -> Mesh:
	var key := "nums %s %s" % [kind, face] + ("" if size == 1.0 else " %s" % size) + (" edge" if edge else "")
	if not _meshes.has(key):
		var st := _start()
		for lab in Shapes.solid(kind).labels:
			var said := str(face.get(lab.n, lab.n))
			if not edge:
				_print(st, kind, lab, said, Vector3.ZERO, size)
				continue
			var side: Vector3 = (lab.up as Vector3).cross(lab.normal)
			for i in 8:
				var way: Vector2 = Vector2.RIGHT.rotated(i * PI / 4.0) * NUM_H[kind] * 0.055
				_print(st, kind, lab, said, side * way.x + lab.up * way.y - lab.normal * 0.004, size)
		_meshes[key] = st.commit()
	return _meshes[key]

# A number as flat shapes on its face, no picture needed: sharp at any size. A 6 and a 9 get their
# dot where both are on the die.
static func _print(st: SurfaceTool, kind: String, lab: Dictionary, text: String, move: Vector3, size := 1.0) -> void:
	if text in ["6", "9"] and Shapes.top(kind) > 8:
		text += "."
	var tm := TextMesh.new()
	tm.font = K.font("Lora", 700, true)  # Alegreya's, Fraunces' and Source Sans' 6 and 9 can't be made into shapes
	tm.font_size = 32
	tm.pixel_size = NUM_H[kind] * size * 1.3 / 32.0
	tm.depth = 0.0
	tm.curve_step = 1.0
	tm.text = text
	if tm.get_surface_count() == 0:
		return
	var up: Vector3 = lab.up
	var b := Basis(up.cross(lab.normal), up, lab.normal)
	st.append_from(tm, 0, Transform3D(b, lab.at + move + lab.normal * 0.008))
