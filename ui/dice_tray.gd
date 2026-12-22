# 3D dice acting out a roll the app has already made (the user's picks: D and way 1 of
# mockups/shots/app/dice-3d-options.jpg, the moments of dice-looks-options.jpg): they fly in from the
# left, land by a spot on the screen with the app's numbers on top, stay a moment and fade. Nothing
# here decides a number, and what's under them stays usable: a tap goes through to it, and with
# `skip` (your own roll) the dice lie still at once.
#   DiceTray.throw(get_tree(), {"dice": [{"kind": "d20", "n": 17}], "look": "theme:obsidian"})
# opts: dice [{kind, n, drop: the one advantage doesn't keep, face: other words for its numbers, nat
# (20: the golden burst; 1: it crumbles), tell (0..1: it glows as it rolls), throw and yaw: which
# recorded throw (another screen's: the same one here)}], look (core/dice_looks.gd id), at (where they
# land, in the window; its middle; with beside 1 or -1, all right or left of it), size (a die's width in dp), tag (whose; tag2: under it, once they
# lie still), nat and tell for the one kept, hold (seconds they stay), skip, landed (called once, when
# they all lie still; the signal too).
extends CanvasLayer

signal landed

const K := preload("res://ui/kit.gd")
const Shapes := preload("res://core/dice_shapes.gd")
const Throws := preload("res://core/dice_throws.gd")
const DiceMesh := preload("res://ui/dice_mesh.gd")

const TILT := 0.17  # the eye leans back this far from straight above (10 degrees): more, and the face next to the top one looks at you more than the number rolled
const MOST := 12  # dice drawn: more (Meteor Swarm's 40) are in the total only
const GOLD := Color("#ffd36a")
const FADE := 0.35

static var _env: Environment
static var _blob: Texture2D
static var _halo: Texture2D
# Kept for good: when the last material of a kind goes, Godot drops its shader, and the next throw
# made it again (Christmas, 2026-12-21: 80 ms at the start of every throw).
static var _shade_mat: StandardMaterial3D
static var _dull: StandardMaterial3D
static var _add: CanvasItemMaterial
static var _warm := false

var dice: Array = []
var hold := 1.3
var tag := ""
var tag2 := ""
var skip := false
var on_landed := Callable()
var at := Vector2.ZERO
var ppu := 40.0  # pixels to a die size (half its width)

var _t := 0.0
var _rest := 0.0  # when the last one lies still
var _is_landed := false
var _skipped := false
var _pic: TextureRect
var _vp: SubViewport
var _cam: Camera3D
var _fx: Control  # light over the dice
var _under: Control  # and round them, behind
var _box := Rect2()  # the part of the window the dice are drawn in

static func throw(tree: SceneTree, opts: Dictionary) -> CanvasLayer:
	var t0 := Time.get_ticks_usec()
	var tray = load("res://ui/dice_tray.gd").new()
	tray._take(opts, tree.root.get_visible_rect().size)
	if tray.dice.is_empty():
		tray.free()
		return null
	tree.root.add_child(tray)
	tray._made = Time.get_ticks_usec() - t0
	return tray

func _take(opts: Dictionary, win: Vector2) -> void:
	layer = 58  # over the sheet and the map, under the hit cards (60)
	name = "DiceTray"
	hold = float(opts.get("hold", 1.3))
	tag = str(opts.get("tag", ""))
	tag2 = str(opts.get("tag2", ""))
	skip = opts.get("skip", false) == true
	on_landed = opts.get("landed", Callable())
	at = opts.get("at", win / 2.0)
	var look := str(opts.get("look", "theme:obsidian"))
	var good: Array = opts.get("dice", []).filter(func(x): return int(x.get("n", 0)) >= 1 and int(x.n) <= Shapes.top(str(x.get("kind", ""))))
	good = good.slice(0, MOST)
	var many := good.size()
	var wide: float = float(opts.get("size", 78.0)) * (1.0 if many <= 4 else 0.8 if many <= 8 else 0.68)
	ppu = wide * K.S / 2.0
	var row := mini(many, 4 if many <= 8 else 5)
	for i in many:
		var d: Dictionary = good[i]
		var r := i / row
		var in_row := mini(row, many - r * row)
		var spot := Vector3((i % row - (in_row - 1) / 2.0) * 2.25, 0, (r - (ceili(many / float(row)) - 1) / 2.0) * 2.35)
		if many > 1:
			spot += Vector3(randf_range(-0.14, 0.14), 0, randf_range(-0.2, 0.2))
		var th := [int(d.throw), float(d.get("yaw", 0.0))] if d.has("throw") else _pick(str(d.kind), int(d.n))
		dice.append({"kind": str(d.kind), "n": int(d.n), "drop": d.get("drop", false) == true, "look": str(d.get("look", look)), "face": d.get("face", {}),
			"nat": int(d.get("nat", 0)), "tell": float(d.get("tell", 0.0)), "pieces": null,
			"throw": th[0], "yaw": th[1], "spot": spot, "wait": 0.0 if i == 0 else randf_range(0.02, 0.16), "node": null, "shade": null})
	if dice.size() and (opts.has("nat") or opts.has("tell")):
		_kept().merge({"nat": int(opts.get("nat", 0)), "tell": float(opts.get("tell", 0.0))}, true)
	for d in dice:
		_rest = maxf(_rest, d.wait + Throws.length(d.kind, d.throw))
	# On the screen whole, wherever it was asked for.
	var need := Rect2(Vector2.ZERO, Vector2.ZERO)
	for d in dice:
		need = need.merge(Rect2(_flat(d.spot) * ppu, Vector2.ZERO).grow(ppu * 1.25))
	# Beside `at` (a token), not round it.
	var beside := int(opts.get("beside", 0))
	if beside != 0:
		at.x += -need.position.x if beside > 0 else -need.end.x
	if need.size.x < win.x and need.size.y < win.y:
		at = at.clamp(-need.position, win - need.end)

# A throw whose number ends nearly upright for the reader: [which, the turn of its path].
static func _pick(kind: String, n: int) -> Array:
	var best := [0, 0.0]
	var off := INF
	var up := Vector3.ZERO
	for lab in Shapes.solid(kind).labels:
		if lab.n == n:
			up = lab.up
	for k in 20:
		var i := randi() % maxi(1, Throws.count(kind))
		var yaw := randf_range(-0.6, 0.6)
		var u := Basis(Vector3.UP, yaw) * (Throws.pose(kind, i, 99.0, n).basis * up)
		var a := absf(atan2(u.x, -u.z))
		if a < off:
			off = a
			best = [i, yaw]
		if a < 0.45:
			break
	return best

# Where a point over the table shows, from the landing spot, in die sizes (right, down).
static func _flat(p: Vector3) -> Vector2:
	return Vector2(p.x, p.z * cos(TILT) - p.y * sin(TILT))

func _pose(d: Dictionary, t: float) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, d.yaw), d.spot) * Throws.pose(d.kind, d.throw, t - d.wait, d.n)

func _ready() -> void:
	var win := get_viewport().get_visible_rect()
	# Only as much of the window as they cross: a 3D picture of a whole tablet costs too much.
	_box = Rect2(at, Vector2.ZERO)
	for d in dice:
		for k in range(0, int(Throws.length(d.kind, d.throw) * 15.0) + 1):
			_box = _box.expand(at + _flat(_pose(d, d.wait + k / 15.0).origin) * ppu)
		_box = _box.expand(at + _flat(d.spot) * ppu)
	_box = _box.grow(ppu * 2.3).intersection(win)
	_box = Rect2(_box.position.floor(), _box.size.ceil().max(Vector2.ONE * 8.0))
	_vp = SubViewport.new()
	# As many pixels as the screen has there (the window's units are bigger than a pixel or smaller).
	_vp.size = Vector2i((_box.size * get_viewport().get_final_transform().get_scale()).ceil())
	_vp.transparent_bg = true
	_vp.own_world_3d = true
	_vp.msaa_3d = Viewport.MSAA_4X
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_vp)
	light(_vp)
	_cam = Camera3D.new()
	_cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	_cam.size = _box.size.y / ppu
	_cam.near = 0.1
	_cam.far = 80.0
	var turn := Basis(Vector3.RIGHT, -(PI / 2.0 - TILT))
	var mid := (_box.get_center() - at) / ppu  # the picture's middle, from the landing spot
	_cam.transform = Transform3D(turn, turn * Vector3(mid.x, -mid.y, 40.0))
	_vp.add_child(_cam)
	for d in dice:
		d.shade = _shadow()
		_vp.add_child(d.shade)
		d.node = DiceMesh.die(d.kind, d.look, d.face)
		_vp.add_child(d.node)
	_under = _lit(_draw_under)
	_pic = TextureRect.new()
	_pic.texture = _vp.get_texture()
	_pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_pic.position = _box.position
	_pic.size = _box.size
	_pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_pic)
	_fx = _lit(_draw_fx)
	if tag != "":
		_tag()
	_show(0.0)

# A layer that only adds light.
func _lit(draw: Callable) -> Control:
	var c := Control.new()
	K.full(c)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if _add == null:
		_add = CanvasItemMaterial.new()
		_add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	c.material = _add
	c.draw.connect(draw)
	add_child(c)
	return c

static func light(vp: SubViewport) -> void:
	if _env == null:
		_env = Environment.new()
		_env.background_mode = Environment.BG_CLEAR_COLOR
		var sm := ProceduralSkyMaterial.new()
		sm.sky_top_color = Color(0.46, 0.48, 0.54)
		sm.sky_horizon_color = Color(0.62, 0.56, 0.48)
		sm.ground_bottom_color = Color(0.3, 0.28, 0.26)
		sm.ground_horizon_color = Color(0.55, 0.5, 0.44)
		var sky := Sky.new()
		sky.sky_material = sm
		sky.radiance_size = Sky.RADIANCE_SIZE_64
		_env.sky = sky
		_env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
		_env.ambient_light_energy = 0.55
		_env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	var we := WorldEnvironment.new()
	we.environment = _env
	vp.add_child(we)
	for l in [[1.3, Vector3(-55, -35, 0)], [0.45, Vector3(-30, 140, 0)]]:
		var sun := DirectionalLight3D.new()
		sun.light_energy = l[0]
		sun.rotation_degrees = l[1]
		vp.add_child(sun)

# A soft dark spot on the table under a die: small and faint while it's high.
func _shadow() -> MeshInstance3D:
	if _shade_mat == null:
		_blob = _round(Color(0, 0, 0, 0.55), Color(0, 0, 0, 0.34))
		_shade_mat = StandardMaterial3D.new()
		_shade_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_shade_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_shade_mat.albedo_texture = _blob
	var q := PlaneMesh.new()
	q.size = Vector2(2.8, 2.8)
	var mi := MeshInstance3D.new()
	mi.mesh = q
	mi.material_override = _shade_mat.duplicate()  # its own: each die's is as dark as it's low
	return mi

# The first throw's work, done before anyone rolls: the shapes and their numbers, and each shader, on
# a small picture nobody sees, one kind of die a picture. Once for the app's run.
static func warm(tree: SceneTree, look: String) -> void:
	if _warm or tree == null:
		return
	_warm = true
	Throws.count("d20")
	var box := CanvasLayer.new()
	box.name = "DiceWarm"
	box.layer = -120  # under everything
	var vp := SubViewport.new()
	vp.size = Vector2i(64, 64)
	vp.transparent_bg = true
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	box.add_child(vp)
	light(vp)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 4.0
	cam.position = Vector3(0, 0, 10)
	vp.add_child(cam)
	var glow := ColorRect.new()
	glow.size = Vector2.ONE
	glow.color = Color(0, 0, 0, 1)
	glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(glow)
	tree.root.add_child(box)
	for kind in Shapes.KINDS:
		var d := DiceMesh.die(kind, look)
		vp.add_child(d)
		if kind == Shapes.KINDS[0]:
			var maker = load("res://ui/dice_tray.gd").new()
			vp.add_child(maker._shadow())
			var lit: Control = maker._lit(func(): pass)
			glow.material = lit.material
			maker.free()
		else:
			dull(d)
		await tree.process_frame
		await tree.process_frame
	box.queue_free()

# The die advantage or disadvantage doesn't keep goes dull.
static func dull(die: Node3D) -> void:
	if _dull == null:
		_dull = StandardMaterial3D.new()
		_dull.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_dull.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_dull.albedo_color = Color(0.13, 0.14, 0.16, 0.66)
	for c in die.get_children():
		c.material_overlay = _dull

# A round picture fading out to its edge, by way of `half`.
static func _round(middle: Color, half: Color) -> Texture2D:
	var g := Gradient.new()
	g.set_color(0, middle)
	g.set_color(1, Color(middle, 0.0))
	g.add_point(0.45, half)
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(1.0, 0.5)
	gt.width = 64
	gt.height = 64
	return gt

func _tag() -> void:
	var old := get_node_or_null("Tag")
	if old != null:
		old.name = "TagGone"
		old.queue_free()
	var low := -INF
	for d in dice:
		low = maxf(low, _flat(d.spot).y)
	var l := K.P({"fill": Color(0.05, 0.07, 0.09, 0.86), "radius": 9, "border": Color(GOLD, 0.7), "bw": 1.0},
		K.L(tag + (" · " + tag2 if tag2 != "" and _is_landed else ""), K.font("IBMPlexSans", 600), 12, GOLD), [8, 3, 8, 3])
	l.name = "Tag"
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(l)
	l.reset_size()
	l.position = at + Vector2(-l.size.x / 2.0, (low + 1.35) * ppu)

var _slowest := 0.0
var _pictures := 0
var _first := []  # how long the first few took, ms: making the dice shows there
var _made := 0  # µs spent making them, before the first picture

func _process(delta: float) -> void:
	if not _is_landed:
		_pictures += 1
		_slowest = maxf(_slowest, delta if _pictures > 1 else 0.0)
		if _pictures in [2, 3, 4]:
			_first.append(int(delta * 1000))
	# One slow picture (the first time dice show, an old phone) doesn't skip the throw.
	_t += minf(delta, 0.05)
	_show(_t)
	if not _is_landed and _t >= _rest:
		_land()
	var over := _rest + hold - _t
	if over < 0.0:
		for c in [_pic, _fx, _under, get_node_or_null("Tag")]:
			if c != null:
				c.modulate.a = clampf(1.0 + over / FADE, 0.0, 1.0)
	if over < -FADE:
		queue_free()

# These dice for another screen (core/table_net.gd show_dice): the numbers and which throw each is.
func sent() -> Array:
	return dice.map(func(d):
		var x := {"kind": d.kind, "n": d.n, "throw": d.throw, "yaw": snappedf(d.yaw, 0.01)}
		if d.drop:
			x["drop"] = true
		if d.nat != 0:
			x["nat"] = d.nat
		if d.tell > 0.0:
			x["tell"] = d.tell
		if not d.face.is_empty():
			x["pct"] = "tens" if str(d.face.get(10, "")) == "00" else "ones"
		return x)

func is_down() -> bool:
	return _is_landed

# Off the table now, for the next throw: said to have landed first, for whatever waits on it.
func sweep() -> void:
	if not _is_landed:
		_land()
	queue_free()

func _land() -> void:
	_is_landed = true
	for d in dice:
		if d.drop:
			dull(d.node)
	if tag != "" and tag2 != "":
		_tag()
	# How smoothly they rolled, in the device log (debug builds on a phone or tablet), as CCSLOW's map draws.
	if OS.is_debug_build() and OS.has_feature("mobile"):
		print("CCDICE %d dice, made in %d ms, first pictures %s ms, slowest %d ms, %d pictures in %.2f s%s, %s" % [dice.size(), _made / 1000, _first, int(_slowest * 1000), _pictures, _t,
			" (skipped)" if _skipped else "", _vp.size if _vp != null else Vector2i.ZERO])
	if on_landed.is_valid():
		on_landed.call()
	landed.emit()

# Your own dice, and you tapped (anywhere: the tap still does what it does there): no more waiting.
func _input(ev: InputEvent) -> void:
	if skip and not _is_landed and _t > 0.12 and ((ev is InputEventScreenTouch or ev is InputEventMouseButton or ev is InputEventKey) and ev.is_pressed() and not ev.is_echo()):
		_t = _rest
		_skipped = true

func _show(t: float) -> void:
	for d in dice:
		var x := _pose(d, t)
		d.node.transform = x
		var high: float = maxf(0.0, x.origin.y - 0.8)
		d.shade.position = Vector3(x.origin.x + 0.12 + high * 0.1, 0.0, x.origin.z + 0.1 + high * 0.08)
		d.shade.scale = Vector3.ONE * (1.0 + high * 0.12)
		d.shade.material_override.albedo_color.a = clampf(1.0 - high * 0.2, 0.15, 1.0)
		if d.nat == 1 and t > _rest + 0.45:
			_crumble(d, t - _rest - 0.45)
	if dice.any(func(d): return d.nat == 20 or d.tell > 0.0):
		_fx.queue_redraw()
		_under.queue_redraw()

# The kept die: the one whose 20 or 1 it is.
func _kept() -> Dictionary:
	for d in dice:
		if not d.drop:
			return d
	return dice[0]

# A natural 1: it held on the 1 for a moment, then falls apart.
func _crumble(d: Dictionary, s: float) -> void:
	var _pieces: Node3D = d.pieces
	if _pieces == null:
		_pieces = DiceMesh.broken(d.kind, d.look)
		d.pieces = _pieces
		_vp.add_child(_pieces)
		_pieces.transform = d.node.transform
		for p in _pieces.get_children():
			p.set_meta("from", p.transform)
			p.set_meta("spin", Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * 5.0)
			p.set_meta("push", randf_range(0.7, 1.5))
		d.node.visible = false
	var back := _pieces.basis.inverse()
	for p in _pieces.get_children():
		var from: Transform3D = p.get_meta("from")
		var start: Vector3 = _pieces.basis * from.origin + _pieces.position
		var out: Vector3 = _pieces.basis * (p.get_meta("out") as Vector3)
		var go := Vector3(out.x, maxf(out.y, 0.0) * 0.6, out.z) * float(p.get_meta("push")) * (1.0 - exp(-3.0 * s)) * 0.75
		var y := maxf(0.06, start.y + go.y - 9.0 * s * s)
		var lying := clampf(s * 3.0, 0.0, 1.0)
		p.position = back * (Vector3(start.x + go.x, y, start.z + go.z) - _pieces.position)
		p.basis = from.basis * Basis.from_euler((p.get_meta("spin") as Vector3) * 0.22 * lying)
	d.shade.material_override.albedo_color.a = maxf(0.25, 1.0 - s * 1.5)

# How strong the tell is now: up as it rolls, gone soon after it lands.
func _telling(d: Dictionary) -> float:
	return d.tell * 0.85 * clampf(_t * 3.0, 0.0, 1.0) * (1.0 if _t < _rest else maxf(0.0, 1.0 - (_t - _rest) * 2.5))

# Behind the dice: the tell's trail, and a natural 20's glow and rays.
func _draw_under() -> void:
	for d in dice:
		var a := _telling(d)
		if a > 0.0:
			for k in 8:
				_glow(_under, at + _flat(_pose(d, _t - k * 0.03).origin) * ppu, ppu * (2.5 - k * 0.2), a * (0.75 if k == 0 else 0.34 * (1.0 - k / 8.0)))
		if d.nat == 20 and _t > _rest:
			var s := _t - _rest
			var go := 1.0 - exp(-4.5 * s)
			a = clampf(1.0 - s / 1.2, 0.0, 1.0)
			var here := at + _flat(d.node.position) * ppu
			_glow(_under, here, ppu * (2.4 + 1.9 * go), 0.95 * a)
			for k in 16:
				var way := Vector2.from_angle(k * TAU / 16.0 + 0.08)
				var far := ppu * (1.0 + (3.0 if k % 2 == 0 else 2.0) * go)
				var side := way.orthogonal() * ppu * (0.2 if k % 2 == 0 else 0.13)
				var c := Color(GOLD, 0.62 * a)
				_under.draw_polygon(PackedVector2Array([here + way * ppu * 0.6 - side, here + way * far, here + way * ppu * 0.6 + side]),
					PackedColorArray([c, Color(GOLD, 0.0), c]))

# Over them: a little of the light on the die itself, and the ring that runs out.
func _draw_fx() -> void:
	for d in dice:
		var here := at + _flat(d.node.position) * ppu
		_glow(_fx, here, ppu * 1.5, _telling(d) * 0.3)
		if d.nat == 20 and _t > _rest:
			var s := _t - _rest
			var go := 1.0 - exp(-4.5 * s)
			var a := clampf(1.0 - s / 1.2, 0.0, 1.0)
			_glow(_fx, here, ppu * 1.9, 0.6 * clampf(1.0 - s * 3.0, 0.0, 1.0))
			_fx.draw_arc(here, ppu * (0.9 + 2.3 * go), 0.0, TAU, 72, Color(GOLD, 0.8 * a), maxf(1.5, ppu * 0.1 * a), true)

func _glow(on: Control, p: Vector2, r: float, a: float) -> void:
	if a <= 0.01:
		return
	if _halo == null:
		_halo = _round(Color.WHITE, Color(1, 1, 1, 0.4))
	on.draw_texture_rect(_halo, Rect2(p - Vector2(r, r), Vector2(r, r) * 2.0), false, Color(GOLD, a))
