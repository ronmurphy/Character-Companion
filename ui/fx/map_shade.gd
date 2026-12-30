# The dark over a map's picture: fog of war (core/walls.gd fog_image, ui/fx/fog.gdshader; the user,
# 2026-12-10) and the light (light_image, sight_image, ui/fx/light.gdshader: "walls, doors, light
# sources"; darkvision each player's own). The same on the map sideways (ui/map_view.gd) and on the
# phone held upright (ui/map_still.gd). Over the picture, under the tokens: renew() when the map or
# its tokens change, lay() where the picture is on screen.
#   unseen: the tokens a player here doesn't see (under the fog, or in the dark); the DM sees them dimmed.
extends Control

const Walls := preload("res://core/walls.gd")
const Things := preload("res://core/things.gd")
const MapThings := preload("res://ui/fx/map_things.gd")
const RoughGround := preload("res://ui/fx/rough_ground.gd")
const Monsters := preload("res://core/monsters.gd")
const MP := preload("res://core/map_photo.gd")
const K := preload("res://ui/kit.gd")
const Look := preload("res://core/look.gd")
const Veils := preload("res://core/veils.gd")
const VeilLayer := preload("res://ui/fx/veil_layer.gd")
const FOG_SHADER := preload("res://ui/fx/fog.gdshader")
const LIGHT_SHADER := preload("res://ui/fx/light.gdshader")

var fog_img: Image
var light_img: Image
var sight_img: Image
var los_img: Image  # a player's line of sight from their token, in the dim or dark, or Explore by day (null: all)
var from := Vector2.ZERO
var to := Vector2.ONE
var dm := false
var way := -1  # the way this player looks, in degrees, where the table's rule has them see only what's in front (core/look.gd); -1: all round
var eye := Vector2.ZERO  # …from here, in squares
var by_day := false  # …on a daylight map: all of it stays in grey behind them, else only what they'd see turning round
var eyes := {}  # how far this player gets through a Darkness and a Fog Cloud ({dark, fog}: core/veils.gd), set before renew
var lies := []  # a Web, a Cloudkill… where it lies (core/lying.gd on), set before renew
var veil: Control  # those on the map (ui/fx/veil_layer.gd), over the light and under the fog
var unseen := {}  # token index → true: a player here doesn't see it (the DM: dimmed)
var touched := 0  # when the map was last touched (msec): the fog's drift rests a minute after
var _fog: ColorRect
var _light: ColorRect
var _fog_key := []
var _fog_tex: ImageTexture  # fog_img's texture: the fog's mask
var _memo_img: Image  # …as a picture to ask (look_at_thing)
var _dim_clear := false  # dim light is as clear as bright to this player (light.gdshader dim_clear)
var _under := {}  # "all", "floor" → the map's picture with what lies on it (under)
var _memo_tex: ImageTexture  # Explore's grey memory in the light: _fog_tex, or Walls.memo_image with fog areas
var _memo_on := false  # Explore's grey memory shows on this screen
var _light_key := []
var _sight_key := []
var _los_key := []
var _t := 0.0
var _set := 0.0

func _init() -> void:
	name = "Shade"
	mouse_filter = MOUSE_FILTER_IGNORE
	_light = _rect("Light", LIGHT_SHADER)
	veil = VeilLayer.new()
	veil.name = "Veils"
	add_child(veil)
	_fog = _rect("Fog", FOG_SHADER)  # over the light: a hidden room is dark whatever the light
	_mat(_fog).set_shader_parameter("noise_tex", noise_tex())

# The fog's clouds' noise (ui/fx/fog.gdshader noise_tex): 256 x 256 random values, the same every
# run (seeded), made once. Read from a texture, the clouds cost a slow tablet's graphics chip a
# fraction of four sin() a corner (Christmas, 2026-12-19).
static var _noise: ImageTexture
static func noise_tex() -> ImageTexture:
	if _noise == null:
		var rng := RandomNumberGenerator.new()
		rng.seed = 11
		var ints := PackedInt32Array()
		ints.resize(256 * 256 / 4)
		for i in ints.size():
			ints[i] = rng.randi()
		_noise = ImageTexture.create_from_image(Image.create_from_data(256, 256, false, Image.FORMAT_R8, ints.to_byte_array()))
	return _noise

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

# Every light on the map, for Walls.light_image: the ones put down, the fires that burn (core/things.gd), the tokens
# carrying one, and the spells that shine.
# dm: the DM's map; elsewhere a monster the DM hides (veiled) gives no light either: a torch in an empty square
# would tell of it.
static func light_list(rec: Dictionary, toks: Array, feet: float, dm := false) -> Array:
	var out := []
	var net = load("res://core/table_net.gd").running(Engine.get_main_loop())
	var host: bool = net != null and net.role == "host"  # a player who isn't here: only the host has their token, and it isn't on the map
	for l in Walls.lights_of(rec) + Things.lights(rec):
		if l is Dictionary and Walls.LIGHTS.has(str(l.get("k", ""))) and l.get("at") is Array:
			var sz: Array = Walls.LIGHTS[str(l.k)]
			if str(l.get("on", "")) != "":  # a Light spell on what somebody has: it goes with them (core/shine.gd)
				for tk in toks:
					if tk is Dictionary and tk.has("c") and str(tk.get("id", "")) == str(l.on) and (dm or not veiled(tk)) and not (host and not net.present(tk)):
						out.append({"at": mid(tk), "bright": sz[0] / feet, "dim": sz[1] / feet, "held": true})
				continue
			out.append({"at": Vector2(float(l.at[0]), float(l.at[1])), "bright": sz[0] / feet, "dim": sz[1] / feet})
	for tk in toks:
		if tk is Dictionary and tk.has("c") and Walls.token_light(tk) != "" and (dm or not veiled(tk)) and not (host and not net.present(tk)):
			var sz: Array = Walls.LIGHTS[Walls.token_light(tk)]
			out.append({"at": mid(tk), "bright": sz[0] / feet, "dim": sz[1] / feet, "held": true})
	for id in Walls.spell_lights:  # a Moonbeam's, a Wall of Fire's (core/spell_light.gd)
		if is_same(Walls.spell_lights[id].rec, rec):
			out.append_array(Walls.spell_lights[id].lights)
	return out

# rec: the map; toks: its tokens; pic: its picture; from, to: the picture's corners in squares;
# dm_: the DM's screen; me: this player's token ({} none) and vision: its darkvision in feet (0 none).
var remade := []  # the pictures the last renew made again ("fog", "light", "darkvision", "line of sight")

# way_: which way they look (core/look.gd mine).
func renew(rec: Dictionary, toks: Array, pic: Texture2D, from_: Vector2, to_: Vector2, dm_: bool, me: Dictionary = {}, vision := 0, way_ := -1) -> void:
	remade.clear()
	from = from_
	to = to_
	dm = dm_
	way = way_ if not dm and me.has("c") else -1
	eye = mid(me) if me.has("c") else Vector2.ZERO
	by_day = Walls.place(rec) == "day"
	unseen = {}
	var explore := Walls.explore_on(rec)
	if Walls.fog_on(rec):
		# Explore (Walls.lift): the lifted cells instead of the rooms.
		var seen = rec.get("seen")
		var key := [Walls.rooms_of(rec).hash(), from, to, explore, str(seen.get("d", "")) if explore and seen is Dictionary else "", Walls.fog_areas_of(rec).hash() if explore else 0]
		if key != _fog_key:
			_fog_key = key
			touched = Time.get_ticks_msec()  # a room revealed: drift a while
			fog_img = Walls.fog_image(rec, from, to)
			remade.append("fog")
			_fog_tex = ImageTexture.create_from_image(fog_img)
			# With fog areas, the grey memory only in them (Walls.memo_image).
			_memo_img = Walls.memo_image(rec, fog_img, from, to) if Walls.areas_on(rec) else fog_img
			_memo_tex = ImageTexture.create_from_image(_memo_img) if Walls.areas_on(rec) else _fog_tex
			_mat(_fog).set_shader_parameter("mask", _fog_tex)
			_mat(_fog).set_shader_parameter("squares", to - from)
		_mat(_fog).set_shader_parameter("see", 1.0 if dm else 0.0)
		_fog.visible = true
	else:
		fog_img = null
		_fog_key = []
		_fog.visible = false
	var base := Walls.place(rec)
	# Explore by daylight, a player with a token: their line of sight as in the dark, the rest of
	# what the party has seen remembered in grey, with no monsters (pick A: "where you've been but
	# can't see now is grey and dark, with no monsters shown").
	# So too when they see only what's in front of them (way).
	var day_look := day_explore(rec, dm, me) or (base == "day" and way >= 0)
	if base == "day" and not day_look:
		light_img = null
		sight_img = null
		los_img = null
		_light_key = []
		_sight_key = []
		_los_key = []
		_light.visible = false
	else:
		var feet := float(MP.feet(rec))
		var walls := Walls.sight_walls(rec)
		if day_look:
			if _light_key != ["day"]:
				_light_key = ["day"]
				light_img = all_bright()
				_mat(_light).set_shader_parameter("mask", ImageTexture.create_from_image(light_img))
			sight_img = null
			_sight_key = []
			_mat(_light).set_shader_parameter("has_sight", 0.0)
		else:
			var lights := light_list(rec, toks, feet, dm)
			var key := [walls.hash(), base, lights.hash(), from, to]
			if key != _light_key:
				_light_key = key
				light_img = Walls.light_image(walls, base, lights, from, to)
				remade.append("light")
				_mat(_light).set_shader_parameter("mask", ImageTexture.create_from_image(light_img))
			var mode := Walls.dv_mode(rec)
			var seers := [] if dm else seers_for(mode, lights, me, vision, feet)
			var skey := [walls.hash(), seers.hash(), from, to, mode]
			if skey != _sight_key:
				_sight_key = skey
				sight_img = sight_for(walls, mode, seers, me, vision, feet, from, to)
				remade.append("darkvision")
				if sight_img != null:
					_mat(_light).set_shader_parameter("sight", ImageTexture.create_from_image(sight_img))
			_mat(_light).set_shader_parameter("has_sight", 1.0 if sight_img != null else 0.0)
			_dim_clear = mode == "rules" and vision > 0
			_mat(_light).set_shader_parameter("dim_clear", 1.0 if _dim_clear else 0.0)
			_mat(_light).set_shader_parameter("sight_gain", 1.0 if vision > 0 else night_gain())
		_mat(_light).set_shader_parameter("warm", 0.0 if day_look else 1.0)  # no lights' warmth by day
		# What this player's token has a line of sight to (the user, 2026-12-10: "i also agree with
		# the line of sight"): past the walls, black, whatever the light there.
		var lkey := [walls.hash(), mid(me) if me.has("c") else null, from, to, Walls.fog_areas_of(rec).hash() if Walls.areas_on(rec) else 0, Walls.fog_see(rec), base, way >= 0] if not dm else []
		if lkey != _los_key:
			_los_key = lkey
			los_img = los_for(walls, me, from, to, 8, rec, way < 0) if not dm else null
			remade.append("line of sight")
			if los_img != null:
				_mat(_light).set_shader_parameter("los", ImageTexture.create_from_image(los_img))
		_mat(_light).set_shader_parameter("has_los", 1.0 if los_img != null else 0.0)
		# Only what's in front of them: worked out in the shader, so turning makes no picture again.
		_mat(_light).set_shader_parameter("has_look", 1.0 if way >= 0 else 0.0)
		_mat(_light).set_shader_parameter("look", Look.dir(maxi(way, 0)))
		_mat(_light).set_shader_parameter("eye", eye - from)
		_mat(_light).set_shader_parameter("by_day", 1.0 if by_day else 0.0)
		# Explore: where the party has been but this player can't see now, the map remembered in
		# grey (the user's pick A, 2026-12-14), not black.
		var memo := explore and fog_img != null and not dm
		if memo:
			_mat(_light).set_shader_parameter("memo", _memo_tex)
		_mat(_light).set_shader_parameter("has_memo", 1.0 if memo else 0.0)
		_memo_on = memo
		_mat(_light).set_shader_parameter("pic", under("all", rec, pic) if not dm else pic)
		_mat(_light).set_shader_parameter("squares", to - from)
		_mat(_light).set_shader_parameter("see", 1.0 if dm else 0.0)
		_light.visible = true
	var front := {"at": eye, "deg": way, "walls": Walls.sight_walls(rec)} if way >= 0 else {}
	for i in toks.size():
		if hides(fog_img, light_img, sight_img, from, to, toks[i], los_img, front, rec) or veil_hides(rec, toks, toks[i], me, eyes):
			unseen[i] = true
	veil.renew(self, rec, toks)

# Explore by daylight on a player's screen, with their token on the map (renew): the light layer
# shows their line of sight and the grey memory, all of it bright.
static func day_explore(rec: Dictionary, dm: bool, me: Dictionary) -> bool:
	return not dm and me.has("c") and Walls.place(rec) == "day" and Walls.explore_on(rec)

# A light picture that's bright everywhere (light_at: BRIGHT), for day_explore.
static func all_bright() -> Image:
	return Image.create_from_data(1, 1, false, Image.FORMAT_L8, PackedByteArray([Walls.BRIGHT]))

# Night eyes' grey strength for the shader (ui/fx/light.gdshader's sight_gain): the picture at
# 1 - Walls.NIGHT_DARK of its brightness (darkvision's grey is about 64% of it).
static func night_gain() -> float:
	return (1.0 - Walls.NIGHT_DARK) / 0.64

# Half a token's width, in squares.
static func _half(tk: Dictionary) -> float:
	return Monsters.squares(Monsters.token_size(tk)) / 2.0

# A player's line of sight: everything their token can see past the walls (windows and open doors
# let it through), as a sight_image on the light picture's own grid (8 a square: finer, the light's
# soft edge would show past a wall). No token: null (all). rec: its map, for the fog areas (in one,
# only out to its SEE; by daylight, all the rest: Walls.fog_cut). round_: they see all round (core/look.gd), else what's
# in front of them is cut out of this (the shader, hides), and the walls stop it outside the fog areas too.
static func los_for(walls: Array, me: Dictionary, from_: Vector2, to_: Vector2, k := 8, rec := {}, round_ := true) -> Image:
	if not me.has("c"):
		return null
	var img := Walls.sight_image(walls, [{"at": mid(me), "range": (to_ - from_).length() + 4.0}], from_, to_, k)
	Walls.fog_cut(img, rec, mid(me), from_, to_, k, round_)
	return img

# Where this player's darkvision looks from (Walls.dv_mode): "short", their token out to 10 ft and
# every light out to 10 ft past its dim edge; "rules", their token out to their range. No
# darkvision: night eyes, 5 ft past their token's edge (Walls.NIGHT_FT).
static func seers_for(mode: String, lights: Array, me: Dictionary, vision: int, feet: float) -> Array:
	if not me.has("c"):
		return []
	if vision <= 0:
		return [{"at": mid(me), "range": _half(me) + Walls.NIGHT_FT / feet}]
	if mode == "rules":
		return [{"at": mid(me), "range": vision / feet}]
	var out := [{"at": mid(me), "range": Walls.DV_NEAR / feet}]
	for l in lights:
		out.append({"at": l.at, "range": float(l.dim) + Walls.DV_NEAR / feet, "lamp": not l.get("held", false)})
	return out

# The sight picture for those (ui/fx/light.gdshader's grey); "rules" fades past 10 ft; night eyes
# fade over their outer half.
static func sight_for(walls: Array, mode: String, seers: Array, me: Dictionary, vision: int, feet: float, from_: Vector2, to_: Vector2, k := 8) -> Image:
	var img := Walls.sight_image(walls, seers, from_, to_, k)
	if img == null:
		return img
	if vision <= 0:
		Walls.fade_sight(img, from_, to_, mid(me), _half(me) + Walls.NIGHT_FT / 2.0 / feet, _half(me) + Walls.NIGHT_FT / feet)
	elif mode == "rules":
		Walls.fade_sight(img, from_, to_, mid(me), Walls.DV_NEAR / feet, vision / feet)
	return img

# Whether this player sees a point (squares), as a token there would show (hides).
func sees(p: Vector2) -> bool:
	return knows(p) and (not visible or dm or way < 0 or (Look.ahead(eye, way, p) and Walls.in_view(los_img, from, to, p)))

# …or would, turning round (by day: any place the fog doesn't cover): what stays on their map behind them, in grey.
# A door's outline (ui/map_view.gd), the 3D walls.
func knows(p: Vector2) -> bool:
	if not visible or dm:
		return true
	return not ((fog_img != null and not Walls.fog_seen(fog_img, from, to, p)) or (light_img != null and (Walls.light_at(light_img, from, to, p, sight_img) == Walls.DARK or not (_all_known() or Walls.in_view(los_img, from, to, p)))))

func _all_known() -> bool:
	return way >= 0 and by_day

# How a player sees a piece of furniture (core/things.gd), for the 3D map: "clear", "dim", "grey" (darkvision), "memo"
# (Explore: seen before, not now; or behind them: way) or "" (not at all): the best of its squares. The DM sees them all.
func look_at_thing(x: Dictionary) -> String:
	if not visible or dm:
		return "clear"
	var best := 4
	for p in Things.mids(x):
		best = mini(best, _look_at(p))
	return ["clear", "dim", "grey", "memo", ""][best]

func _look_at(p: Vector2) -> int:
	if fog_img != null and not Walls.fog_seen(fog_img, from, to, p):
		return 4
	if light_img == null:
		return 0
	var l := Walls.light_at(light_img, from, to, p, sight_img)
	var view := Walls.in_view(los_img, from, to, p)
	if way >= 0 and l != Walls.DARK and (_all_known() or view) and not (view and Look.ahead(eye, way, p)):
		return 3
	if view:
		if l == Walls.GREY:
			return 2
		if l != Walls.DARK:
			return 0 if l >= Walls.BRIGHT or _dim_clear else 1
	return 3 if _memo_on and Walls.fog_seen(_memo_img, from, to, p) else 4

# The map's picture for the grey of darkvision and of Explore's memory, which light.gdshader draws again over all that
# lies on the map: so with that drawn on it too, or a player in the dark never saw the rough ground and the furniture.
# which: "all", or "floor" for the 3D map, where the furniture stands up. Drawn once each time something there changes.
func under(which: String, rec: Dictionary, pic: Texture2D) -> Texture2D:
	var things := Things.of(rec) if which == "all" else []
	var rough = rec.get("rough")
	if pic == null or (things.is_empty() and not (rough is Array and rough.size())):
		if _under.has(which):
			_under[which].vp.queue_free()
			_under.erase(which)
		return pic
	if not _under.has(which):
		var vp := SubViewport.new()
		vp.name = "Under" + which.capitalize()
		vp.disable_3d = true
		vp.gui_disable_input = true
		vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
		var c := Control.new()
		c.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		vp.add_child(c)
		add_child(vp)
		_under[which] = {"vp": vp, "c": c, "key": []}
		c.draw.connect(_draw_under.bind(which, c))
	var u: Dictionary = _under[which]
	var key := [pic.get_instance_id(), things.hash(), rough.hash() if rough is Array else 0, from, to]
	if u.key != key:
		u.key = key
		u.merge({"pic": pic, "things": Things.good(rec) if which == "all" else [], "rough": Walls.rough_of(rec)}, true)
		var s := pic.get_size()
		u.vp.size = Vector2i((s * minf(1.0, 2048.0 / maxf(s.x, s.y))).ceil())
		u.c.size = Vector2(u.vp.size)
		u.c.queue_redraw()
		u.vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	return u.vp.get_texture()

func _draw_under(which: String, c: Control) -> void:
	if not _under.has(which) or _under[which].c != c:
		return  # one on its way out
	var u: Dictionary = _under[which]
	var all := Rect2(Vector2.ZERO, Vector2(u.vp.size))
	u.c.draw_texture_rect(u.pic, all, false)
	var one: Vector2 = all.size / (to - from)
	if u.rough.size():
		RoughGround.draw(u.c, u.rough, -from * one, one, all, false, K.S)
	MapThings.draw(u.c, u.things, -from * one, one, all, false)

# The doors on a player's map (A, the user's pick, 2026-12-10: mockups/shots/app/door-options.jpg,
# "so the players know 'this is a door'"): a gold outline over the doorway, the map's own door
# showing through; dashed when it's open. Only where they see a side of it (not under the fog,
# not in the dark): a door in the fog would give a hidden room away. px: squares → the canvas.
# Whether a player sees a side of a door (its outline is drawn, and a tap on it opens its card:
# ui/door_card.gd). shade null: everything is seen.
static func door_seen(shade, w: Dictionary) -> bool:
	if shade == null:
		return true
	var a: Vector2 = Walls.a_of(w)
	var b: Vector2 = Walls.b_of(w)
	if a.distance_to(b) < 0.1:
		return false
	var nrm := (b - a).normalized().orthogonal()
	var m := (a + b) / 2.0
	return shade.knows(m + nrm * 0.35) or shade.knows(m - nrm * 0.35)

static func _cut(w: Dictionary, a: Vector2, b: Vector2) -> Dictionary:
	return w.merged({"a": [a.x, a.y], "b": [b.x, b.y]}, true)

# The parts of these walls a player sees a side of, for an area being placed (core/area.gd walled): one drawn cut off
# by a wall under the fog or in the dark gave a hidden room away (a review, 2026-12-25). shade null, the DM's, or a map
# with nothing hidden: the walls as they are.
static func seen_part(walls: Array, shade) -> Array:
	if shade == null or shade.dm or not shade.visible:
		return walls
	var out := []
	for w in walls:
		var a: Vector2 = Walls.a_of(w)
		var b: Vector2 = Walls.b_of(w)
		var n := maxi(1, ceili(a.distance_to(b) * 2.0))
		var from_n := -1
		for i in n + 1:
			var seen: bool = i < n and door_seen(shade, _cut(w, a.lerp(b, float(i) / n), a.lerp(b, float(i + 1) / n)))
			if seen and from_n < 0:
				from_n = i
			elif not seen and from_n >= 0:
				out.append(w if from_n == 0 and i == n else _cut(w, a.lerp(b, float(from_n) / n), a.lerp(b, float(i) / n)))
				from_n = -1
	return out

# look: the map's own door look (Walls.door_tex). A secret door isn't drawn while it's shut.
static func draw_doors(c: CanvasItem, walls: Array, px: Callable, gold: Color, shade = null, look := "") -> void:
	var lw := maxf(1.5, 2.0 * K.S)
	for w in walls:
		if not (w is Dictionary) or str(w.get("k", "")) != "door" or Walls.secret_shut(w, look):
			continue
		var a: Vector2 = Walls.a_of(w)
		var b: Vector2 = Walls.b_of(w)
		if a.distance_to(b) < 0.1:
			continue
		var nrm := (b - a).normalized().orthogonal()
		if not door_seen(shade, w):
			continue
		var half := nrm * 0.17
		var along := (b - a).normalized() * 0.04
		var pts := PackedVector2Array()
		for q in [a + along + half, b - along + half, b - along - half, a + along - half, a + along + half]:
			pts.append(px.call(q))
		if w.get("open", false) == true:
			for k in 4:
				c.draw_dashed_line(pts[k], pts[k + 1], gold, lw, 5 * K.S, true)
		else:
			c.draw_polyline(pts, Color(0, 0, 0, 0.45), lw + 2.0 * K.S, true)
			c.draw_polyline(pts, gold, lw, true)

# Whether a token is out of sight for a player: under the fog, in the dark (past their darkvision),
# or, in the dim or dark, behind a wall from their token (los). A player's token always shows, and so does what one of
# them called up ("of": a steed, a Spiritual Weapon; the one they ride went from under them when they looked up). front: they see only
# what's in front of them ({at, deg, walls}): any part of it will do, as for a guard who looks at them (Look.in_cone).
# rec: its map: one that stands in a wall spell is seen from both sides of it (core/walls.gd clear_of).
static func hides(fog: Image, light: Image, sight: Image, from_: Vector2, to_: Vector2, tk, los: Image = null, front := {}, rec := {}) -> bool:
	if not (tk is Dictionary) or tk.get("me", false) or str(tk.get("owner", "")) != "":
		return false
	if veiled(tk):
		return true
	if tk.has("of"):
		return false
	return _spots(tk, rec).all(func(p): return _dark_at(fog, light, sight, from_, to_, tk, los, front, p))

# Its middle (on a wall's line: in the room it stands in, not the next one); in a wall spell's squares, round it too.
static func _spots(tk: Dictionary, rec: Dictionary) -> Array:
	var m := mid(tk)
	var out := [m + Walls.HAIR]
	var sqs: Dictionary = Walls.spell_on(rec).get("sqs", {})
	if tk.has("c") and sqs.size() and Walls.nogo_hits(sqs, Vector2i(int(tk.c), int(tk.r)), Monsters.squares(Monsters.token_size(tk))):
		for k in 4:
			var q := m + Vector2.from_angle(TAU * (k + 0.5) / 4.0) * _half(tk) * 0.8
			if not Walls.line_blocked(Walls.of(rec), m, q):
				out.append(q)
	return out

static func _dark_at(fog: Image, light: Image, sight: Image, from_: Vector2, to_: Vector2, tk: Dictionary, los: Image, front: Dictionary, p: Vector2) -> bool:
	return (fog != null and not Walls.fog_seen(fog, from_, to_, p)) or (light != null and (Walls.light_at(light, from_, to_, p, sight) == Walls.DARK or not (Walls.in_view(los, from_, to_, p) if front.is_empty() else _in_front(los, from_, to_, tk, front))))

# …or in a Darkness or a Fog Cloud, or past one (core/veils.gd). Within 5 ft of their own token it shows, as night eyes
# have it in the dark: where a creature is, so it can be fought; an attack on it still has disadvantage (core/sight.gd).
# me: this player's token ({}: none, so only what stands in one).
static func veil_hides(rec: Dictionary, toks: Array, tk, me: Dictionary, eyes_: Dictionary) -> bool:
	if Veils.of(rec).is_empty() or not (tk is Dictionary) or not tk.has("c") or tk.get("me", false) or str(tk.get("owner", "")) != "" or tk.has("of"):
		return false
	if not me.has("c"):
		return Veils.stands_in(rec, toks, tk) != ""
	var gap := maxf(absf(mid(tk).x - mid(me).x), absf(mid(tk).y - mid(me).y)) - _half(tk) - _half(me)  # squares between them
	return gap > 0.01 and Veils.between(rec, toks, mid(me), mid(tk), eyes_, int(roundf(gap + 1.0) * MP.feet(rec))) != ""

static func _in_front(los: Image, from_: Vector2, to_: Vector2, tk: Dictionary, front: Dictionary) -> bool:
	var m := mid(tk)
	var walls := Walls.clear_of(front.walls, [Rect2i(int(tk.c), int(tk.r), roundi(_half(tk) * 2.0), roundi(_half(tk) * 2.0))]) if tk.has("c") else []
	if Look.ahead(front.at, front.deg, m) and Walls.in_view(los, from_, to_, m + Walls.HAIR):
		return true
	for k in 8:
		var q := m + Vector2.from_angle(TAU * k / 8.0) * _half(tk) * 0.7
		if Look.ahead(front.at, front.deg, q) and Walls.in_view(los, from_, to_, q + Walls.HAIR) and not Walls.line_blocked(walls, m, q):
			return true
	return false

# Hidden by the DM's own hand (ui/map_eye.gd), wherever it stands. Never a player's token.
static func veiled(tk) -> bool:
	return tk is Dictionary and tk.get("hide", false) == true and not tk.get("me", false) and str(tk.get("owner", "")) == ""

# How far this player sees in the dark, in feet, from their sheet (0 none): darkvision, or blindsight ("can perceive
# its surroundings without relying on sight") or truesight ("see in normal and magical darkness") when that reaches
# farther (SRD 5.1 and 5.2; the SRD read, 2026-12-25: a druid as a bat saw nothing).
static func darkvision(ch: Dictionary) -> int:
	return int(dark_sight(ch).ft)

# {name ("Darkvision", "Blindsight", "Truesight"; "" none), ft}.
static func dark_sight(ch: Dictionary) -> Dictionary:
	return dark_of(load("res://core/engine.gd").compute(ch).get("senses", [])) if not ch.is_empty() else {"name": "", "ft": 0}

static func dark_of(senses: Array) -> Dictionary:
	var out := {"name": "", "ft": 0}
	for want in ["Darkvision", "Truesight", "Blindsight"]:
		for s in senses:
			if s is Dictionary and str(s.get("name", "")).to_lower() == want.to_lower() and int(s.get("value", 0)) > int(out.ft):
				out = {"name": want, "ft": int(s.value)}
	return out

# The ids of the tokens a player doesn't see on a map, worked out without its picture (coarser):
# for the turn order when no map is on the screen (the phone held upright, on the sheet; the review,
# 2026-12-10). The DM: none. eyes_: how they get through a Darkness or a fog (Veils.of_sheet).
static func hidden_ids(rec: Dictionary, dm: bool, vision := 0, eyes_ := {}) -> Dictionary:
	var out := {}
	if dm or rec.is_empty():
		return out
	var g: Dictionary = rec.get("grid", {}) if rec.get("grid") is Dictionary else {}
	var to_ := Vector2(maxf(1.0, float(g.get("across", 1))), maxf(1.0, float(g.get("down", 1))))
	var toks: Array = rec.get("tokens", []) if rec.get("tokens") is Array else []
	var fog: Image = Walls.fog_image(rec, Vector2.ZERO, to_, 4) if Walls.fog_on(rec) else null
	var light: Image = null
	var sight: Image = null
	var los: Image = null
	var front := {}
	for tk in toks:
		if tk is Dictionary and tk.get("me", false) and Look.mine(rec, tk) >= 0:
			front = {"at": mid(tk), "deg": Look.mine(rec, tk), "walls": Walls.sight_walls(rec)}
	var base := Walls.place(rec)
	if base == "day" and (Walls.explore_on(rec) or not front.is_empty()):  # Explore by day: their line of sight (renew's day_look)
		for tk in toks:
			if tk is Dictionary and tk.get("me", false) and tk.has("c"):
				light = all_bright()
				los = los_for(Walls.sight_walls(rec), tk, Vector2.ZERO, to_, 4, rec, front.is_empty())
	elif base != "day":
		var feet := float(MP.feet(rec))
		var walls := Walls.sight_walls(rec)
		var lights := light_list(rec, toks, feet)
		light = Walls.light_image(walls, base, lights, Vector2.ZERO, to_, 4)
		for tk in toks:
			if tk is Dictionary and tk.get("me", false) and tk.has("c"):
				var mode := Walls.dv_mode(rec)
				sight = sight_for(walls, mode, seers_for(mode, lights, tk, vision, feet), tk, vision, feet, Vector2.ZERO, to_, 4)
				los = los_for(walls, tk, Vector2.ZERO, to_, 4, rec, front.is_empty())
	var mine := {}
	for tk in toks:
		if tk is Dictionary and tk.get("me", false):
			mine = tk
	for tk in toks:
		if hides(fog, light, sight, Vector2.ZERO, to_, tk, los, front, rec) or veil_hides(rec, toks, tk, mine, eyes_):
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
	return (_fog.visible or veil.smokes) and not dm and is_visible_in_tree() and Time.get_ticks_msec() - touched < 60000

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
	veil.step(_t)
