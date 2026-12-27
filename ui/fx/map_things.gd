# The furniture on a map (core/things.gd): from above on the map's picture (ui/map_view.gd and ui/map_still.gd, under the
# fog and the dark), and as models on the 3D one (ui/map_view_3d.gd).
extends RefCounted

const Things := preload("res://core/things.gd")
const PX := 128.0  # the pictures' pixels a square (tools/bake_things.gd)

static var _pics := {}
static var _meshes := {}
static var _mats := {}

static func picture(k: String) -> Texture2D:
	if not _pics.has(k):
		_pics[k] = load("res://art/things/%s.png" % k)
	return _pics[k]

static func icon(k: String) -> Texture2D:
	return load("res://art/things/%s-icon.png" % k)

# o: where the squares' corner (0, 0) is on the canvas; one: a square's size there; view: what's on screen.
# fires: their flames too.
static func draw(c: CanvasItem, list: Array, o: Vector2, one: Vector2, view: Rect2, fires := true) -> void:
	if list.is_empty():
		return
	for x in list:
		var tex := picture(str(x.k))
		var s := tex.get_size() / PX
		var at: Vector2 = o + Things.at_of(x) * one
		if not view.grow(s.length() * maxf(one.x, one.y) / 2.0).has_point(at):
			continue
		c.draw_set_transform_matrix(Transform2D(0.0, one, 0.0, at) * Transform2D(Things.turn_of(x), Vector2.ZERO))
		c.draw_texture_rect(tex, Rect2(-s / 2.0, s), false)
	c.draw_set_transform(Vector2.ZERO)
	if fires:
		for x in list:
			if Things.burns(x) and view.grow(one.x).has_point(o + Things.at_of(x) * one):
				load("res://ui/fx/map_shade.gd").flame(c, o + Things.at_of(x) * one, one.x * 0.3, false)

# ---------- in 3D ----------

static func mesh(k: String) -> Mesh:
	if not _meshes.has(k):
		_meshes[k] = load("res://art/things/%s.res" % k)
	return _meshes[k]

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

static func material(look: String) -> ShaderMaterial:
	if not _mats.has(look):
		var sh: Shader = _mats.values()[0].shader if _mats.size() else Shader.new()
		if sh.code == "":
			sh.code = CODE
		var m := ShaderMaterial.new()
		m.shader = sh
		m.set_shader_parameter("grey", LOOKS[look][0])
		m.set_shader_parameter("bright", LOOKS[look][1])
		_mats[look] = m
	return _mats[look]

static func model(x: Dictionary, look: String, shadow: bool) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = "Thing"
	mi.mesh = mesh(str(x.k))
	mi.material_override = material(look)
	mi.position = Vector3(Things.at_of(x).x, 0.0, Things.at_of(x).y)
	mi.rotation.y = -Things.turn_of(x)
	if not shadow:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi
