# The spells Darkness, Fog Cloud and Silence as the map shows them (core/veils.gd; ui/fx/veil.gdshader): a rect each,
# held to the map by its anchors, so a moved or zoomed map takes them along. Inside MapShade, over the light and under
# the fog of war: a hidden room's stay hidden. The 3D map draws the same ones on its floor (ui/map_view_3d.gd _sync_veils).
extends Control

const Veils := preload("res://core/veils.gd")
const VEIL_SHADER := preload("res://ui/fx/veil.gdshader")
const LYING_SHADER := preload("res://ui/fx/lying.gdshader")
const KINDS := {"dark": 0.0, "fog": 1.0, "hush": 2.0}

var smokes := false  # one is up: it drifts, as the fog does
var lies := []  # what lies on the map till its spell ends (core/lying.gd): still pictures, under these
var shown := []  # [{id, box (Rect2i, in squares), mat, fx: its shader, has: what that is given}]
var _key := []

func _init() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_preset(PRESET_FULL_RECT)

# shade: the MapShade it's in, just renewed.
func renew(shade, rec: Dictionary, toks: Array) -> void:
	var up := []
	for v in Veils.of(rec):
		var sqs: Dictionary = Veils.squares(rec, toks, v)
		if sqs.size():
			up.append([v, sqs, _box(sqs)])
	smokes = up.size() > 0
	lies = shade.lies
	var key := [shade.dm, shade.from, shade.to]
	var masks := []
	for u in up:
		var data := _mask(shade, u[1], u[2])
		masks.append(data)
		key.append([u[0].id, u[0].k, Veils.at_of(u[0], toks), u[2], data])
	var flat := []  # (what lies on the ground first, under a fog or a Darkness)
	for z in lies:
		var bx: Rect2i = (z.box as Rect2i).grow(1)
		flat.append([z, bx, _mask(shade, z.sqs, bx)])
		key.append([z.id, z.n, z.mid, bx, flat[-1][2]])
	if key == _key:
		return
	_key = key
	for c in get_children():
		remove_child(c)
		c.queue_free()
	shown = []
	for f in flat:
		var z: Dictionary = f[0]
		var m := ShaderMaterial.new()
		m.shader = LYING_SHADER
		m.set_shader_parameter("mask", ImageTexture.create_from_image(Image.create_from_data(f[1].size.x, f[1].size.y, false, Image.FORMAT_RG8, f[2])))
		m.set_shader_parameter("noise_tex", shade.noise_tex())
		m.set_shader_parameter("squares", Vector2(f[1].size))
		m.set_shader_parameter("origin", Vector2(posmod(f[1].position.x, 256), posmod(f[1].position.y, 256)))
		m.set_shader_parameter("mid", z.mid - Vector2(f[1].position))
		for x in ["reach", "look"]:
			m.set_shader_parameter(x, z[x])
		for x in ["ink", "body"]:
			m.set_shader_parameter(x, Vector3(z[x].r, z[x].g, z[x].b))
		_put(shade, f[1], m)
		shown.append({"id": str(z.id), "box": f[1], "mat": m, "fx": "lying", "has": ["mask", "noise_tex", "squares", "origin", "mid", "reach", "look", "ink", "body"]})
	for i in up.size():
		var v: Dictionary = up[i][0]
		var box: Rect2i = up[i][2]
		var mat := ShaderMaterial.new()
		mat.shader = VEIL_SHADER
		mat.set_shader_parameter("mask", ImageTexture.create_from_image(Image.create_from_data(box.size.x, box.size.y, false, Image.FORMAT_RG8, masks[i])))
		mat.set_shader_parameter("noise_tex", shade.noise_tex())
		mat.set_shader_parameter("squares", Vector2(box.size))
		mat.set_shader_parameter("origin", Vector2(posmod(box.position.x, 256), posmod(box.position.y, 256)))
		mat.set_shader_parameter("mid", Veils.at_of(v, toks) - Vector2(box.position))
		mat.set_shader_parameter("reach", float(v.ft) / maxi(1, int(Veils.MP.feet(rec))))
		mat.set_shader_parameter("kind", KINDS[v.k])
		mat.set_shader_parameter("see", 1.0 if shade.dm else 0.0)
		mat.set_shader_parameter("t", shade._t)
		_put(shade, box, mat)
		shown.append({"id": str(v.id), "box": box, "mat": mat, "fx": "veil", "has": ["mask", "noise_tex", "squares", "origin", "mid", "reach", "kind", "see", "t"]})

func _put(shade, box: Rect2i, mat: ShaderMaterial) -> void:
	var r := ColorRect.new()
	r.mouse_filter = MOUSE_FILTER_IGNORE
	r.material = mat
	var all: Vector2 = (shade.to - shade.from).max(Vector2.ONE * 0.01)
	var a: Vector2 = (Vector2(box.position) - shade.from) / all
	var b: Vector2 = (Vector2(box.end) - shade.from) / all
	r.anchor_left = a.x
	r.anchor_top = a.y
	r.anchor_right = b.x
	r.anchor_bottom = b.y
	add_child(r)

# Its name over its outline, for everyone, and whose for the DM; none where a player can't see it (its top squares).
# to_px: a square's corner → the screen; s: the screen's scale (ui/kit.gd S).
func names(c: CanvasItem, shade, font: Font, to_px: Callable, s: float) -> void:
	for z in lies:
		var top: Array = (z.sqs as Dictionary).keys().filter(func(q): return q.y == z.box.position.y and (shade.dm or shade._look_at(Vector2(q) + Vector2.ONE * 0.5) < 3))
		if top.is_empty():
			continue
		var x0: int = top.map(func(q): return q.x).min()
		var x1: int = top.map(func(q): return q.x).max() + 1
		var said: String = z.n + (" · " + z.who if shade.dm and z.who != "" else "")
		var fs := int(12 * s)
		var w := font.get_string_size(said, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var at: Vector2 = to_px.call(Vector2((x0 + x1) * 0.5, z.box.position.y))
		var box := Rect2(at - Vector2(w * 0.5 + 9 * s, 20 * s), Vector2(w + 18 * s, 21 * s))
		var st := StyleBoxFlat.new()
		st.bg_color = Color(0.07, 0.09, 0.12, 0.94)
		st.set_corner_radius_all(int(10.5 * s))
		st.set_border_width_all(maxi(1, int(1.2 * s)))
		st.border_color = z.ink
		c.draw_style_box(st, box)
		c.draw_string(font, box.position + Vector2(9 * s, 15 * s), said, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0.95, 0.96, 0.98))

func step(t: float) -> void:
	for x in shown.filter(func(y): return y.fx == "veil"):
		x.mat.set_shader_parameter("t", t)

# Its squares and one more all round, for the wisps.
static func _box(sqs: Dictionary) -> Rect2i:
	var r := Rect2i(sqs.keys()[0], Vector2i.ONE)
	for q in sqs:
		r = r.merge(Rect2i(q, Vector2i.ONE))
	return r.grow(1)

# Two bytes a square: it's in it, and how light it is there for this player (dark or out of their sight: none of it shows).
static func _mask(shade, sqs: Dictionary, box: Rect2i) -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(box.size.x * box.size.y * 2)
	for q in sqs:
		var i: int = ((q.y - box.position.y) * box.size.x + q.x - box.position.x) * 2
		out[i] = 255
		out[i + 1] = 255 if shade.dm else [255, 190, 130, 0, 0][shade._look_at(Vector2(q) + Vector2.ONE * 0.5)]
	return out
