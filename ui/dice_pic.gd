# A look's d20 (core/dice_looks.gd), lying on its 20, as a still picture for a row of choices: drawn
# once in 3D when it comes on the screen, no cost after.
extends RefCounted

const K := preload("res://ui/kit.gd")
const Shapes := preload("res://core/dice_shapes.gd")
const Throws := preload("res://core/dice_throws.gd")
const DiceMesh := preload("res://ui/dice_mesh.gd")
const DiceTray := preload("res://ui/dice_tray.gd")

static func of(look_id: String, dp: float, kind := "d20") -> Control:
	var vp := SubViewport.new()
	vp.transparent_bg = true
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_4X
	vp.size = Vector2i.ONE * int(dp * K.S * 2.0)
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	DiceTray.light(vp)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 2.15
	var turn := Basis(Vector3.RIGHT, -(PI / 2.0 - DiceTray.TILT))
	cam.transform = Transform3D(turn, turn * Vector3(0, 0, 10))
	vp.add_child(cam)
	var n := Shapes.top(kind)
	var d := DiceMesh.die(kind, look_id)
	var th: Array = _still(kind, n)
	d.basis = Basis(Vector3.UP, th[1]) * Throws.pose(kind, th[0], 99.0, n).basis
	vp.add_child(d)
	var pic := TextureRect.new()
	pic.custom_minimum_size = Vector2.ONE * dp * K.S
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pic.add_child(vp)
	pic.texture = vp.get_texture()
	return pic

# A locked one: no colour, and dimmer.
static var _grey: ShaderMaterial

static func grey(pic: CanvasItem) -> void:
	if _grey == null:
		_grey = ShaderMaterial.new()
		_grey.shader = Shader.new()
		_grey.shader.code = "shader_type canvas_item;\nvoid fragment() { vec4 c = texture(TEXTURE, UV); COLOR = vec4(vec3(dot(c.rgb, vec3(0.3, 0.6, 0.1)) * 0.55 + 0.04), c.a * 0.9); }"
	pic.material = _grey

static var _stills := {}

# The same pose each time: the first throw, turned until its number stands upright.
static func _still(kind: String, n: int) -> Array:
	if not _stills.has(kind):
		var up: Vector3 = Shapes.solid(kind).labels.filter(func(l): return l.n == n)[0].up
		var u: Vector3 = Throws.pose(kind, 0, 99.0, n).basis * up
		_stills[kind] = [0, atan2(u.x, -u.z)]
	return _stills[kind]
