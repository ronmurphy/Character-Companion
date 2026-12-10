# The dark over a map's picture: fog of war (core/walls.gd fog_image, ui/fx/fog.gdshader; the user,
# 2026-12-10) and the light (light_image, sight_image, ui/fx/light.gdshader: "walls, doors, light
# sources"; darkvision each player's own). The same on the map sideways (ui/map_view.gd) and on the
# phone held upright (ui/map_still.gd). Over the picture, under the tokens: renew() when the map or
# its tokens change, lay() where the picture is on screen.
#   unseen: the tokens a player here doesn't see (under the fog, or in the dark); the DM sees them dimmed.
extends Control

const Walls := preload("res://core/walls.gd")
const Monsters := preload("res://core/monsters.gd")
const MP := preload("res://core/map_photo.gd")
const FOG_SHADER := preload("res://ui/fx/fog.gdshader")
const LIGHT_SHADER := preload("res://ui/fx/light.gdshader")

var fog_img: Image
var light_img: Image
var sight_img: Image
var from := Vector2.ZERO
var to := Vector2.ONE
var dm := false
var unseen := {}  # token index → true: a player here doesn't see it (the DM: dimmed)
var touched := 0  # when the map was last touched (msec): the fog's drift rests a minute after
var _fog: ColorRect
var _light: ColorRect
var _fog_key := []
var _light_key := []
var _sight_key := []
var _t := 0.0
var _set := 0.0

func _init() -> void:
	name = "Shade"
	mouse_filter = MOUSE_FILTER_IGNORE
	_light = _rect("Light", LIGHT_SHADER)
	_fog = _rect("Fog", FOG_SHADER)  # over the light: a hidden room is dark whatever the light

func _rect(n: String, sh: Shader) -> ColorRect:
	var r := ColorRect.new()
	r.name = n
	r.mouse_filter = MOUSE_FILTER_IGNORE
	r.set_anchors_preset(PRESET_FULL_RECT)
	var mat := ShaderMaterial.new()
	mat.shader = sh
	r.material = mat
	r.visible = false
	add_child(r)
	return r

static func _mat(r: ColorRect) -> ShaderMaterial:
	return r.material as ShaderMaterial

# A token's middle, in squares.
static func mid(tk: Dictionary) -> Vector2:
	var n := Monsters.squares(Monsters.token_size(tk))
	return Vector2(float(tk.get("c", 0)), float(tk.get("r", 0))) + Vector2(n, n) / 2.0

# Every light on the map, for Walls.light_image: the ones put down, and the tokens carrying one.
static func light_list(rec: Dictionary, toks: Array, feet: float) -> Array:
	var out := []
	for l in Walls.lights_of(rec):
		if l is Dictionary and Walls.LIGHTS.has(str(l.get("k", ""))) and l.get("at") is Array:
			var sz: Array = Walls.LIGHTS[str(l.k)]
			out.append({"at": Vector2(float(l.at[0]), float(l.at[1])), "bright": sz[0] / feet, "dim": sz[1] / feet})
	for tk in toks:
		if tk is Dictionary and tk.has("c") and Walls.token_light(tk) != "":
			var sz: Array = Walls.LIGHTS[Walls.token_light(tk)]
			out.append({"at": mid(tk), "bright": sz[0] / feet, "dim": sz[1] / feet})
	return out

# rec: the map; toks: its tokens; pic: its picture; from, to: the picture's corners in squares;
# dm_: the DM's screen; me: this player's token ({} none) and vision: its darkvision in feet (0 none).
func renew(rec: Dictionary, toks: Array, pic: Texture2D, from_: Vector2, to_: Vector2, dm_: bool, me: Dictionary = {}, vision := 0) -> void:
	from = from_
	to = to_
	dm = dm_
	unseen = {}
	if Walls.fog_on(rec):
		var key := [Walls.rooms_of(rec).hash(), from, to]
		if key != _fog_key:
			_fog_key = key
			touched = Time.get_ticks_msec()  # a room revealed: drift a while
			fog_img = Walls.fog_image(rec, from, to)
			_mat(_fog).set_shader_parameter("mask", ImageTexture.create_from_image(fog_img))
			_mat(_fog).set_shader_parameter("squares", to - from)
		_mat(_fog).set_shader_parameter("see", 1.0 if dm else 0.0)
		_fog.visible = true
	else:
		fog_img = null
		_fog_key = []
		_fog.visible = false
	var base := Walls.place(rec)
	if base == "day":
		light_img = null
		sight_img = null
		_light_key = []
		_sight_key = []
		_light.visible = false
	else:
		var feet := float(MP.feet(rec))
		var walls := Walls.of(rec)
		var lights := light_list(rec, toks, feet)
		var key := [walls.hash(), base, lights.hash(), from, to]
		if key != _light_key:
			_light_key = key
			light_img = Walls.light_image(walls, base, lights, from, to)
			_mat(_light).set_shader_parameter("mask", ImageTexture.create_from_image(light_img))
		var seers := []
		if not dm and vision > 0 and me.has("c"):
			seers.append({"at": mid(me), "range": vision / feet})
		var skey := [walls.hash(), seers.hash(), from, to]
		if skey != _sight_key:
			_sight_key = skey
			sight_img = Walls.sight_image(walls, seers, from, to)
			if sight_img != null:
				_mat(_light).set_shader_parameter("sight", ImageTexture.create_from_image(sight_img))
		_mat(_light).set_shader_parameter("has_sight", 1.0 if sight_img != null else 0.0)
		_mat(_light).set_shader_parameter("pic", pic)
		_mat(_light).set_shader_parameter("squares", to - from)
		_mat(_light).set_shader_parameter("see", 1.0 if dm else 0.0)
		_light.visible = true
	for i in toks.size():
		if hides(fog_img, light_img, sight_img, from, to, toks[i]):
			unseen[i] = true

# Whether a token is out of sight for a player: under the fog, or in the dark (past their
# darkvision). A player's token always shows.
static func hides(fog: Image, light: Image, sight: Image, from_: Vector2, to_: Vector2, tk) -> bool:
	if not (tk is Dictionary) or tk.get("me", false) or str(tk.get("owner", "")) != "":
		return false
	var p := mid(tk)
	return (fog != null and not Walls.fog_seen(fog, from_, to_, p)) or (light != null and Walls.light_at(light, from_, to_, p, sight) == Walls.DARK)

# This player's darkvision in feet, from their sheet (0 none).
static func darkvision(ch: Dictionary) -> int:
	if ch.is_empty():
		return 0
	for s in load("res://core/engine.gd").compute(ch).get("senses", []):
		if s is Dictionary and str(s.get("name", "")).to_lower() == "darkvision":
			return int(s.get("value", 0))
	return 0

# The ids of the tokens a player doesn't see on a map, worked out without its picture (coarser):
# for the turn order when no map is on the screen (the phone held upright, on the sheet; the review,
# 2026-12-10). The DM: none.
static func hidden_ids(rec: Dictionary, dm: bool, vision := 0) -> Dictionary:
	var out := {}
	if dm or rec.is_empty():
		return out
	var g: Dictionary = rec.get("grid", {}) if rec.get("grid") is Dictionary else {}
	var to_ := Vector2(maxf(1.0, float(g.get("across", 1))), maxf(1.0, float(g.get("down", 1))))
	var toks: Array = rec.get("tokens", []) if rec.get("tokens") is Array else []
	var fog: Image = Walls.fog_image(rec, Vector2.ZERO, to_, 4) if Walls.fog_on(rec) else null
	var light: Image = null
	var sight: Image = null
	var base := Walls.place(rec)
	if base != "day":
		var feet := float(MP.feet(rec))
		var walls := Walls.of(rec)
		light = Walls.light_image(walls, base, light_list(rec, toks, feet), Vector2.ZERO, to_, 4)
		for tk in toks:
			if vision > 0 and tk is Dictionary and tk.get("me", false) and tk.has("c"):
				sight = Walls.sight_image(walls, [{"at": mid(tk), "range": vision / feet}], Vector2.ZERO, to_, 4)
	if fog == null and light == null:
		return out
	for tk in toks:
		if hides(fog, light, sight, Vector2.ZERO, to_, tk):
			out[str(tk.get("id", ""))] = true
	return out

# A small flame: a light put down (on the DM's map) or carried (on a token's edge, on every screen).
static func flame(c: CanvasItem, at: Vector2, s: float, ring := true) -> void:
	if ring:
		c.draw_circle(at, s, Color(0.12, 0.09, 0.06, 0.95))
		c.draw_arc(at, s, 0, TAU, 24, Color("#d9a84f"), maxf(1.0, s * 0.14), true)
	var k := s * 0.62
	c.draw_colored_polygon(PackedVector2Array([at + Vector2(0, -1.2) * k, at + Vector2(0.7, 0.1) * k, at + Vector2(0.45, 0.75) * k, at + Vector2(-0.45, 0.75) * k, at + Vector2(-0.7, 0.1) * k]), Color(1.0, 0.59, 0.16))
	c.draw_colored_polygon(PackedVector2Array([at + Vector2(0, -0.45) * k, at + Vector2(0.35, 0.3) * k, at + Vector2(0, 0.7) * k, at + Vector2(-0.35, 0.3) * k]), Color(1.0, 0.92, 0.6))

# Where the picture is on screen (the from..to squares).
func lay(r: Rect2) -> void:
	position = r.position
	size = r.size

# Whether the players' fog drifts now (not on the DM's, and resting a minute after the last touch).
func drifts() -> bool:
	return _fog.visible and not dm and is_visible_in_tree() and Time.get_ticks_msec() - touched < 60000

# The fog's drift: 5 steps a second on a phone or tablet, 10 on a computer (slow enough that the
# steps don't show), only while it drifts (the battery, through a long session).
func step(d: float) -> void:
	if not drifts():
		return
	_t += d
	if _t - _set < (0.2 if OS.has_feature("mobile") else 0.1):
		return
	_set = _t
	_mat(_fog).set_shader_parameter("t", _t)
