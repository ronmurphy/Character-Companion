# The furniture on a map (core/things.gd): from above on the map's picture (ui/map_view.gd and ui/map_still.gd, under the
# fog and the dark), and as models on the 3D one (ui/map_view_3d.gd).
extends RefCounted

const Things := preload("res://core/things.gd")
const PX := 128.0  # the pictures' pixels a square (tools/bake_things.gd)

static var _pics := {}
static var _meshes := {}
static var _mats := {}

# a: its art's name (Things.art), as for mesh.
static func picture(a: String) -> Texture2D:
	if not _pics.has(a):
		_pics[a] = load("res://art/things/%s.png" % a)
	return _pics[a]

static func icon(k: String) -> Texture2D:
	return load("res://art/things/%s-icon.png" % k)

# o: where the squares' corner (0, 0) is on the canvas; one: a square's size there; view: what's on screen.
# fires: their flames too.
static func draw(c: CanvasItem, list: Array, o: Vector2, one: Vector2, view: Rect2, fires := true) -> void:
	if list.is_empty():
		return
	for x in list:
		var tex := picture(Things.art(x))
		var s := tex.get_size() / PX * Things.big(x)
		var at: Vector2 = o + Things.at_of(x) * one
		if not view.grow(s.length() * maxf(one.x, one.y) / 2.0).has_point(at):
			continue
		c.draw_set_transform_matrix(Transform2D(0.0, one, 0.0, at) * Transform2D(Things.turn_of(x), Vector2.ZERO))
		c.draw_texture_rect(tex, Rect2(-s / 2.0, s), false)
	c.draw_set_transform(Vector2.ZERO)
	if fires:
		for x in list:
			if Things.burns(x) and not Things.ALL[x.k].get("own", false) and view.grow(one.x).has_point(o + Things.at_of(x) * one):
				load("res://ui/fx/map_shade.gd").flame(c, o + Things.at_of(x) * one, one.x * 0.3 * Things.big(x), false)

# ---------- in 3D ----------

static func mesh(a: String) -> Mesh:
	if not _meshes.has(a):
		_meshes[a] = load("res://art/things/%s.res" % a)
	return _meshes[a]

# How it stands there: "clear", "dim", "grey" (darkvision) or "memo" (Explore's memory: seen before, not now).
const LOOKS := {"clear": [0.0, 1.0], "dim": [0.0, 0.6], "grey": [1.0, 0.62], "memo": [1.0, 0.3]}
const CODE := """shader_type spatial;
uniform float grey = 0.0;
uniform float bright = 1.0;
vec3 lin(vec3 c) { return mix(pow((c + vec3(0.055)) / 1.055, vec3(2.4)), c / 12.92, lessThan(c, vec3(0.04045))); }
void vertex() { if (!OUTPUT_IS_SRGB) { COLOR.rgb = lin(COLOR.rgb); } }
void fragment() {
	vec3 c = mix(COLOR.rgb, vec3(dot(COLOR.rgb, vec3(0.3, 0.59, 0.11))) * vec3(0.92, 0.97, 1.08), grey);
	ALBEDO = c * bright;
	ROUGHNESS = 0.85;
}"""

# thin: a round window in it where it hides a token (through), a fine net of holes; the rest stays solid, so a very big tree
# still looks like one (the user, 2026-12-27: "like a world tree or a redwood"). A shader of its own: holes in the plain one
# would slow every piece on a phone. Its shadow has no window.
const MOST_THROUGH := 16
const SPOTS := """uniform vec4 figures[%d];
uniform int figure_count = 0;
void fragment() {
	float open = 0.0;
	for (int i = 0; i < figure_count; i++) {
		vec3 f = (VIEW_MATRIX * vec4(figures[i].xyz, 1.0)).xyz;
		float along = dot(VERTEX, f) / dot(f, f);
		if (along < 0.985) { open = max(open, 1.0 - smoothstep(0.7, 1.0, distance(VERTEX, f * along) / (figures[i].w * along))); }
	}
	vec2 p = floor(mod(FRAGCOORD.xy, 4.0));
	vec2 h = floor(p / 2.0);
	vec2 q = mod(p, 2.0);
	if (!IN_SHADOW_PASS && fract(q.x * 0.5 + q.y * 0.75) + 0.25 * fract(h.x * 0.5 + h.y * 0.75) < 0.8 * open) { discard; }
""" % MOST_THROUGH
static var _through := PackedVector4Array()

# The tokens to be seen through the thin ones: each its middle (3D) and how far round it the window goes.
static func through(figures: Array) -> void:
	_through = PackedVector4Array(figures.slice(0, MOST_THROUGH))
	for key in _mats:
		if str(key).ends_with("-thin"):
			_tell(_mats[key])

static func _tell(m: ShaderMaterial) -> void:
	m.set_shader_parameter("figure_count", _through.size())
	m.set_shader_parameter("figures", _through)

static var _shaders := {}

static func material(look: String, thin := false) -> ShaderMaterial:
	var key := look + ("-thin" if thin else "")
	if not _mats.has(key):
		if not _shaders.has(thin):
			_shaders[thin] = Shader.new()
			_shaders[thin].code = CODE.replace("void fragment() {\n", SPOTS) if thin else CODE
		var m := ShaderMaterial.new()
		m.shader = _shaders[thin]
		m.set_shader_parameter("grey", LOOKS[look][0])
		m.set_shader_parameter("bright", LOOKS[look][1])
		if thin:
			_tell(m)
		_mats[key] = m
	return _mats[key]

# How high its top is, in squares.
static func top(x: Dictionary) -> float:
	return mesh(Things.art(x)).get_aabb().end.y * Things.big(x)

# Where it stands, how it's turned and how big it is.
static func stands(x: Dictionary) -> Transform3D:
	var at := Things.at_of(x)
	var way := Basis(Vector3.UP, -Things.turn_of(x)).scaled(Vector3.ONE * Things.big(x))
	var by := Vector3.ZERO
	if Things.ALL[x.k].has("joins"):
		# Two counters laid over each other, in a line or over a corner: a hair apart, or the faces they share would flicker.
		# One turned stands a little higher; along a line each is a little to the side of the one before.
		var along := fposmod(at.rotated(-Things.turn_of(x)).x * 0.618, 1.0)
		by = way * Vector3(0.0, 0.012 * fposmod(rad_to_deg(Things.turn_of(x)), 180.0) / 180.0 + 0.003 * along, 0.012 * along)
	return Transform3D(way, Vector3(at.x, 0.0, at.y) + by)

static func model(x: Dictionary, look: String, shadow: bool, thin := false) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = "Thing"
	mi.mesh = mesh(Things.art(x))
	mi.material_override = material(look, thin)
	mi.transform = stands(x)
	if not shadow:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi

# Many with the same art and one look, drawn in one go.
static func models(list: Array, look: String, shadow: bool) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh(Things.art(list[0]))
	mm.instance_count = list.size()
	for i in list.size():
		mm.set_instance_transform(i, stands(list[i]))
	var mi := MultiMeshInstance3D.new()
	mi.name = "Things"
	mi.multimesh = mm
	mi.material_override = material(look)
	if not shadow:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi
