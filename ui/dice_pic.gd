# A look's d20 (core/dice_looks.gd), lying on its 20, as a still picture for a row of choices: drawn
# once in 3D when it comes on the screen, no cost after. A set whose dice differ: three of them.
extends RefCounted

const K := preload("res://ui/kit.gd")
const Shapes := preload("res://core/dice_shapes.gd")
const Throws := preload("res://core/dice_throws.gd")
const DiceMesh := preload("res://ui/dice_mesh.gd")
const Looks := preload("res://core/dice_looks.gd")
const DiceTray := preload("res://ui/dice_tray.gd")

static func of(look_id: String, dp: float, kind := "d20") -> Control:
	var vp := SubViewport.new()
	vp.transparent_bg = true
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_4X
	vp.size = Vector2i.ONE * int(dp * K.S * 2.0)
	vp.render_target_update_mode = SubViewport.UPDATE_DISABLED  # (till _draw_soon)
	DiceTray.light(vp)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 2.15
	var turn := Basis(Vector3.RIGHT, -(PI / 2.0 - DiceTray.TILT))
	cam.transform = Transform3D(turn, turn * Vector3(0, 0, 10))
	vp.add_child(cam)
	# [kind, where on the picture, how high (what's in front), how big]
	for x in ([["d8", Vector2(-0.5, 0.42), 0.0, 0.66], ["d6", Vector2(0.54, 0.44), 0.0, 0.66], ["d20", Vector2(0.0, -0.3), 3.0, 0.78]] if Looks.SETS.has(look_id) else [[kind, Vector2.ZERO, 0.0, 1.0]]):
		var n := Shapes.top(x[0])
		var d := DiceMesh.die(x[0], look_id)
		var th: Array = _still(x[0], n)
		d.basis = (Basis(Vector3.UP, th[1]) * Throws.pose(x[0], th[0], 99.0, n).basis).scaled(Vector3.ONE * x[3])
		d.position = turn * Vector3(x[1].x, x[1].y, x[2])
		vp.add_child(d)
	var pic := TextureRect.new()
	pic.custom_minimum_size = Vector2.ONE * dp * K.S
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pic.add_child(vp)
	pic.texture = vp.get_texture()
	pic.ready.connect(_draw_soon.bind(pic, vp))
	return pic

# Its one drawing, a frame after it came: in the frame it came, the camera and the dice may not be in
# their places yet, and the picture stayed empty (the card of a skin earned with no dice in the air,
# 2026-12-23).
static func _draw_soon(pic: Control, vp: SubViewport) -> void:
	await pic.get_tree().process_frame
	if is_instance_valid(vp):
		vp.render_target_update_mode = SubViewport.UPDATE_ONCE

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
