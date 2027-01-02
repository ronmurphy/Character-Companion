# Separate 3D tabletop battlemap renderer (the user's pick, 2026-12-17: combining angled 3D Iso,
# rotatable/tiltable 3D Table orbit, and First-Person token's-eye view; billboard sprite standees
# or 3D pucks; the loaded map image as the floor with MapShade's DM-controlled fog of war, rooms,
# lights and darkvision; map-tinted supplemental 3D walls, doors and windows; SpellFx shaders and
# AttackFx projectiles/swings with Godot 4.8's Trail3D ribbons; themed ui/kit.gd controls; full
# mouse and touch tap/drag/pinch support). Kept completely separate from ui/map_view.gd's 2D canvas.
extends Control

const K := preload("res://ui/kit.gd")
const MP := preload("res://core/map_photo.gd")
const TableNet := preload("res://core/table_net.gd")
const SpellFx := preload("res://ui/fx/spell_fx.gd")
const AttackFx := preload("res://ui/fx/attack_fx.gd")
const Area := preload("res://core/area.gd")
const Walls := preload("res://core/walls.gd")
const Figures := preload("res://core/figures.gd")
const Monsters := preload("res://core/monsters.gd")
const Bodies := preload("res://core/bodies.gd")
const Fight := preload("res://core/fight.gd")
const MapMenu := preload("res://ui/map_menu.gd")
const MapEye := preload("res://ui/map_eye.gd")
const DoorCard := preload("res://ui/door_card.gd")
const MonsterNames := preload("res://core/monster_names.gd")
const NameTags := preload("res://ui/name_tags.gd")
const MapShade := preload("res://ui/fx/map_shade.gd")
const MapThings := preload("res://ui/fx/map_things.gd")
const Things := preload("res://core/things.gd")
const Furnish := preload("res://ui/map_furnish.gd")
const Textures3D := preload("res://ui/textures_3d.gd")
const ClashTags := preload("res://ui/clash_tags.gd")

static var CFG_PATH := "user://app.cfg"
static var force_mobile_for_test := false
static var bake_off := false  # the walls' pieces drawn one by one, as before the merge (tests/render_walls_merge.gd compares)
const MODES := ["2d", "iso", "orbit", "fps"]
const TOKEN_STYLES := ["standees", "pucks", "figures"]  # figures: the hidden one (core/figures.gd)
const WALL_STYLES := ["cutaway", "low", "full", "off"]

const MONSTER_AREA := Color(0.96, 0.45, 0.12)
const MONSTER_INK := Color(1.0, 0.85, 0.7)
const RISK_COL := Color(0.91, 0.14, 0.28)
const WALL_H_FULL := 1.42
const WALL_H_FPS := 1.98
const WALL_H_LOW := 0.34
const MAX_MOBILE_3D_LONG_EDGE := 1440.0
const MAX_MOBILE_TORCH_LIGHTS := 3
const MAX_DESKTOP_TORCH_LIGHTS := 8
const AMBIENT_REST_MS := 60000

static var _spatial_shaders := {}  # fx name -> compiled spatial Shader
static var _wall_tex: ImageTexture
static var _wood_tex: ImageTexture
static var _standee_cache := {}  # cache key -> ImageTexture
static var _shape_mask_cache := {}  # "shape|tw|th" -> {fill_mask, keyline_img, down_img, rim_pts}
static var _disc_cache := {}  # cache key -> ImageTexture
static var _cap_mesh_cache := {}  # radius_key -> ArrayMesh
static var _wall_mat_cache := {}  # mat_key -> StandardMaterial3D
static var _uv_meshes := {}  # "mesh|its material's texture placement" -> the mesh with that placement in its UVs
static var _flat_twins := {}  # a material's look -> its twin that reads the mesh's UVs (_bake_walls)

# The app closing (main.gd _exit_tree): what the 3D view keeps between maps let go, so Godot doesn't
# list it as "leaked at exit" (the user's terminal, 2026-12-18: 22 textures, about 3 MB).
static func clear_caches() -> void:
	_spatial_shaders.clear()
	_wall_tex = null
	_wood_tex = null
	_standee_cache.clear()
	_shape_mask_cache.clear()
	_disc_cache.clear()
	_cap_mesh_cache.clear()
	_wall_mat_cache.clear()
	_uv_meshes.clear()
	_flat_twins.clear()
	Textures3D.clear()
	_drop_figures()
	_figs = []
	_figs_read = false

static func _is_mobile() -> bool:
	return force_mobile_for_test or OS.has_feature("mobile")

var mv = null  # parent MapView (ui/map_view.gd)
var view_mode := "iso"  # "iso" | "orbit" | "fps"
var token_style := "standees"  # "standees" | "pucks" | "figures"
var wall_style := "cutaway"  # "cutaway" | "low" | "full" | "off"

# Camera state (in grid-square world units: 1.0 = 1 grid square on X and Z, Y = up).
var cam_yaw := deg_to_rad(32.0)
var cam_pitch := deg_to_rad(48.0)
var cam_dist := 14.5
var cam_focus := Vector3(6.0, 0.0, 4.5)
var fps_yaw := 0.0
var _look_timer: Timer  # first person: the camera has come to rest (_fps_look)
var fps_pitch := deg_to_rad(-4.0)
var _cam_fitted_map := ""
var _fps_last_sq := Vector2i(-9999, -9999)

# 3D viewport & scene nodes.
var _svc: SubViewportContainer
var _vp: SubViewport
var _root3d: Node3D
var _env_node: WorldEnvironment
var _sun: DirectionalLight3D
var _fill: DirectionalLight3D
var _cam: Camera3D

var _floor_root: Node3D
var _reach_root: Node3D
var _guards_root: Node3D  # which way each guard looks (ui/guard_look.gd)
var _walls_root: Node3D
var _things_root: Node3D  # the furniture (_sync_things)
var _things_sig := []
var _auras_root: Node3D
var _tokens_root: Node3D
var _targets_root: Node3D
var _fx_root: Node3D

# Cached floor & fog nodes.
var _plinth_mi: MeshInstance3D
var _floor_mi: Node3D  # the map's picture: "Floor", its tiles as children (_floor_tiles)
var _grid_mi: MeshInstance3D
var _light_mi: MeshInstance3D
var _fog_mi: MeshInstance3D
var _light_mat: ShaderMaterial
var _fog_mat: ShaderMaterial
var _floor_sig := []
var _light_uni_sig := []
var _fog_uni_sig := []
var _map_img: Image
var _map_img_tex: Texture2D

# Cached walls & tokens for incremental updates and cutaway.
var _wall_sig := []
var _wall_entries := []  # [{node, body, mid, nrm, kind, idx, full_h, door_pivot, open_now}]
var _walls_baked: Node3D  # the walls' pieces merged: a mesh for each part of the map, a surface per look (_bake_walls)
var _bake_dirty := false
var _bake_parts := {}  # part of the map ("x,y") -> true: to merge again
var _bake_span := 8.0  # squares a part is across
var bake_runs := 0  # how many times they were merged (the checks)
var bake_us := 0  # and the time it took, µs (tools/bench_3d_device.gd)
var _door_boxes := []  # [{idx, a, b, mid, h}]
var _reach_sig := []
var _targets_sig := []
var _points_root: Node3D
var _token_nodes := {}  # token key -> Dictionary of Node3Ds
var _aura_nodes := {}  # "tid|spell" -> MeshInstance3D
var _burst_nodes := {}  # burst index/id -> Dictionary {root, bead, trail, floor_mi, plume_mi}
var _swing_nodes := {}  # swing key -> Dictionary {root, tip, trail, extra...}

# 2D HUD & themed overlays inside MapView3D.
var _hud: Control
var _hud_tag_sb: StyleBoxFlat
var _hud_pill_sb: StyleBoxFlat
var _hud_fog_sb: StyleBoxFlat
var _cam_pad: Control
var _compass_card: Control
var _compass_draw: Control
var compass_checked := 0  # the walls the last compass draw asked whether they're seen (a check)
var _pad_sig := []
var _fog_pill_rects := []  # [[rect, callable]] when DM Fog tool is active

# Touch & mouse interaction state.
var _touches := {}  # finger index -> Vector2
var _pinch_dist := 0.0
var _pinch_ang := 0.0
var _pinch_mid := Vector2.ZERO
var _press_at := Vector2.ZERO
var _press_btn := 0
var _moved := false
var _right_moved := false
var _held := false
var _hold_timer: Timer
var _drag_token := -1
var _drag_to := Vector2i.ZERO
var _grab := Vector2i.ZERO
var _drag_path: Array = []  # Array[Vector2i] stepping stones during token drag
var _drag_ft := 0  # what that way costs
var _dirty := true
var _cam_dirty := false
var _active := false
var _watch_timer: Timer
var _watch_sig := []
var _last_touch_ms := 0
var _fx_accum := 0.0
var _aura_clock := 0.0
var _aura_last_push := -10.0
var _fog_last_t := -10.0

# ---------- Preferences ----------

static func pref_get(key: String, def_val: String) -> String:
	var cf := ConfigFile.new()
	cf.load(CFG_PATH)
	return str(cf.get_value("app", key, def_val))

static func pref_set(key: String, val: String) -> void:
	var cf := ConfigFile.new()
	cf.load(CFG_PATH)
	cf.set_value("app", key, val)
	cf.save(CFG_PATH)

static func saved_view_mode() -> String:
	var m := pref_get("map_view_mode", "2d")
	return m if m in MODES else "2d"

static func saved_last_3d() -> String:
	var m := pref_get("map_last_3d", "iso")
	return m if m in ["iso", "orbit", "fps"] else "iso"

static func saved_token_style() -> String:
	var s := pref_get("map_token_3d", "standees")
	if s == "figures" and not figures_found():
		return "standees"
	return s if s in TOKEN_STYLES else "standees"

# The hidden 3D figures (a player's idea, 2026-12-26), found on this device or not yet.
static func figures_found() -> bool:
	return pref_get("map_figures", "") == "on"

# Joking, Every day or Boss fight (core/figures.gd LOOKS), on this device.
static func figures_look() -> int:
	var n := int(pref_get("map_figures_look", "3"))
	return n if Figures.LOOKS.has(n) else 3

func set_figures_look(n: int) -> void:
	if not Figures.LOOKS.has(n) or n == figures_look():
		return
	pref_set("map_figures_look", str(n))
	_forget_scenes()  # the other look's go; their kept copies open again in a moment
	mark_dirty()

static func saved_wall_style() -> String:
	var s := pref_get("map_walls_3d", "cutaway")
	return s if s in WALL_STYLES else "cutaway"

# ---------- Lifecycle & Setup ----------

func setup(map_view) -> Control:
	mv = map_view
	name = "MapView3D"
	set_meta("cc_stay", true)
	token_style = saved_token_style()
	wall_style = saved_wall_style()
	var m := saved_view_mode()
	view_mode = m if m in ["iso", "orbit", "fps"] else saved_last_3d()
	return self

func _ready() -> void:
	K.full(self)
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	_ensure_shared_textures()
	_build_viewport_3d()
	_build_hud()
	_hold_timer = Timer.new()
	_hold_timer.one_shot = true
	_hold_timer.wait_time = 0.55
	_hold_timer.timeout.connect(_on_hold_timeout)
	add_child(_hold_timer)
	_look_timer = Timer.new()
	_look_timer.one_shot = true
	_look_timer.wait_time = 0.2
	_look_timer.timeout.connect(func(): mv.guards.looked(_fps_deg()))
	add_child(_look_timer)
	_watch_timer = Timer.new()
	_watch_timer.wait_time = 2.0 if _is_mobile() else 1.2
	_watch_timer.autostart = true
	_watch_timer.timeout.connect(_check_external_changes)
	add_child(_watch_timer)
	_last_touch_ms = Time.get_ticks_msec()
	gui_input.connect(_on_gui_input)
	resized.connect(func():
		_sync_vp_size()
		_place_overlays()
		mark_dirty())
	_sync_vp_size()
	mark_dirty()

func set_active(on: bool) -> void:
	_active = on
	visible = on
	if is_instance_valid(_watch_timer):
		_watch_timer.paused = not on
	if is_instance_valid(_vp):
		_vp.render_target_update_mode = SubViewport.UPDATE_ONCE if on else SubViewport.UPDATE_DISABLED
	if on:
		set_process(true)
		mark_dirty()
	else:
		_clear_fx_nodes()
		set_process(false)

func _check_external_changes() -> void:
	if not _active or mv == null or not is_inside_tree() or not is_visible_in_tree():
		return
	var rec: Dictionary = mv.current()
	var toks: Array = mv._tokens()
	var tsig := []
	for i in toks.size():
		var tk = toks[i]
		if tk is Dictionary:
			tsig.append([tk.get("c"), tk.get("r"), tk.get("hp"), tk.get("target"), tk.get("light"), tk.get("frame")])
	var net = TableNet.running(get_tree())
	var fsig := [net.fight.get("round"), net.fight.get("cur"), net.aims_now()] if net != null else []
	var covered := _is_covered_by_page()
	var sig := [MP.map_file(rec), mv._sel, tsig, Walls.of(rec).hash(), Walls.rooms_of(rec).hash(), Walls.lights_of(rec).hash(), Things.of(rec).hash(),
		Walls.fog_on(rec), Walls.place(rec), mv._ruler_on, mv._ruler, mv._bursts.size(), mv._swings.size(), mv._points.size(),
		mv.avoid, mv.area_place != null, mv._drawing(), covered, fsig, _fig_count]
	if sig != _watch_sig:
		_watch_sig = sig
		mark_dirty()

func _is_covered_by_page() -> bool:
	if mv == null:
		return false
	for page_nm in ["LootPage", "NpcPage"]:
		var pg: Node = mv.get_node_or_null(page_nm)
		if pg is Control and (pg as Control).visible:
			return true
	return false

func mark_dirty() -> void:
	_dirty = true
	_last_touch_ms = Time.get_ticks_msec()
	if _active and is_inside_tree():
		set_process(true)
		if is_instance_valid(_vp) and _vp.render_target_update_mode == SubViewport.UPDATE_DISABLED:
			_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
		if is_instance_valid(_hud):
			_hud.queue_redraw()

# Fast camera-only dirty flag: updates camera, cutaway walls and HUD projection without rebuilding
# reach BFS, wall visibility spans, token/target meshes or floor shaders (100x lighter on Android drags).
func mark_cam_dirty() -> void:
	_cam_dirty = true
	if mv != null:
		Furnish.place(mv)  # its card goes with the camera
	_last_touch_ms = Time.get_ticks_msec()
	if _active and is_inside_tree():
		set_process(true)
		if is_instance_valid(_vp):
			_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
		if is_instance_valid(_hud):
			_hud.queue_redraw()

# Wakes _process solely for active spell bursts, projectiles/swings, Point-here rings or fog drift
# without marking _dirty (so static scene layers are never re-evaluated at 60-120 Hz).
func wake_fx() -> void:
	_last_touch_ms = Time.get_ticks_msec()
	if _active and is_inside_tree():
		set_process(true)

func set_mode(m: String) -> void:
	if not (m in ["iso", "orbit", "fps"]):
		return
	var prev := view_mode
	view_mode = m
	pref_set("map_last_3d", m)
	pref_set("map_view_mode", m)
	if m == "fps" and prev != "fps":
		_snap_fps_to_my_token(true)
	_wall_sig = []  # rebuild wall heights / cutaway for fps vs overhead
	_pad_sig = []
	_apply_camera()
	_rebuild_overlays()
	mark_dirty()

func set_tokens_mode(s: String) -> void:
	if not (s in TOKEN_STYLES):
		return
	token_style = s
	pref_set("map_token_3d", s)
	_figs_read = false  # a model put in the folder since: look again
	_forget_scenes()
	_clear_token_nodes()
	mark_dirty()

func set_walls_mode(s: String) -> void:
	if not (s in WALL_STYLES):
		return
	wall_style = s
	pref_set("map_walls_3d", s)
	_wall_sig = []
	mark_dirty()

func rotate_by(deg: float) -> void:
	if view_mode == "fps":
		fps_yaw = wrapf(fps_yaw + deg_to_rad(deg), -PI, PI)
		_fps_look()
	else:
		cam_yaw = wrapf(cam_yaw + deg_to_rad(deg), -PI, PI)
	_apply_camera()
	_update_cutaway_walls()
	mark_cam_dirty()

func tilt_step(dir_sign := 1.0) -> void:
	if view_mode == "fps":
		fps_pitch = clampf(fps_pitch + deg_to_rad(10.0 * dir_sign), deg_to_rad(-36.0), deg_to_rad(32.0))
	else:
		var presets := [deg_to_rad(30.0), deg_to_rad(46.0), deg_to_rad(64.0)]
		if dir_sign == 0.0:
			var best := 0
			for i in presets.size():
				if absf(cam_pitch - presets[i]) < 0.08:
					best = (i + 1) % presets.size()
					break
			cam_pitch = presets[best]
		else:
			cam_pitch = clampf(cam_pitch + deg_to_rad(10.0 * dir_sign), deg_to_rad(22.0), deg_to_rad(78.0))
	_apply_camera()
	_update_cutaway_walls()
	mark_cam_dirty()

func zoom_by(factor: float) -> void:
	if view_mode == "fps":
		return
	cam_dist = clampf(cam_dist / maxf(0.1, factor), 3.2, 68.0)
	_apply_camera()
	mark_cam_dirty()

func fit_map(force := true) -> void:
	if mv == null:
		return
	var b := _map_bounds_sq()
	var center := b.get_center()
	cam_focus = Vector3(center.x, 0.0, center.y)
	var span := maxf(b.size.x, b.size.y * 1.35)
	cam_dist = clampf(span * 0.86, 5.5, 58.0)
	if force:
		cam_yaw = deg_to_rad(32.0)
		cam_pitch = deg_to_rad(46.0 if view_mode == "iso" else 50.0)
	if view_mode == "fps":
		_snap_fps_to_my_token(force)
	_apply_camera()
	_update_cutaway_walls()
	mark_cam_dirty()

func center_on_token(idx: int) -> void:
	if mv == null:
		return
	var toks: Array = mv._tokens()
	if idx < 0 or idx >= toks.size():
		return
	var tk: Dictionary = toks[idx]
	var sp: int = mv._span(tk)
	center_on(Vector2(float(tk.get("c", 0)), float(tk.get("r", 0))) + Vector2(sp, sp) * 0.5)

# In squares.
func center_on(mid: Vector2) -> void:
	cam_focus = Vector3(mid.x, 0.0, mid.y)
	cam_dist = clampf(minf(cam_dist, 10.5), 4.5, 24.0)
	if view_mode == "fps":
		_snap_fps_to_my_token(false)
	_apply_camera()
	_update_cutaway_walls()
	mark_cam_dirty()

# The camera goes over these squares as it is, neither nearer nor farther (ui/map_view.gd follow).
func look_to(mid: Vector2) -> void:
	cam_focus = Vector3(mid.x, 0.0, mid.y)
	_apply_camera()
	_update_cutaway_walls()
	mark_cam_dirty()

# A place on the floor (in squares) on the screen.
func sq_to_screen(mid: Vector2) -> Vector2:
	return world_to_screen(Vector3(mid.x, 0.0, mid.y))

# ---------- 3D Viewport & Lighting ----------

func _build_viewport_3d() -> void:
	_svc = SubViewportContainer.new()
	_svc.stretch = true
	_svc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	K.full(_svc)
	add_child(_svc)

	_vp = SubViewport.new()
	_vp.own_world_3d = true
	_vp.handle_input_locally = false
	_vp.msaa_3d = Viewport.MSAA_DISABLED if _is_mobile() else Viewport.MSAA_4X
	_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	_svc.add_child(_vp)

	_root3d = Node3D.new()
	_vp.add_child(_root3d)

	_env_node = WorldEnvironment.new()
	_env_node.environment = Environment.new()
	_root3d.add_child(_env_node)

	_sun = DirectionalLight3D.new()
	_sun.rotation_degrees = Vector3(-54, 34, 0)
	_sun.light_color = Color(1.0, 0.96, 0.90)
	_sun.light_energy = 1.12
	_sun.shadow_enabled = not _is_mobile()
	_sun.shadow_opacity = 0.48
	_sun.directional_shadow_max_distance = 55.0
	_root3d.add_child(_sun)

	_fill = DirectionalLight3D.new()
	_fill.rotation_degrees = Vector3(-32, -138, 0)
	_fill.light_color = Color(0.66, 0.76, 0.96)
	_fill.light_energy = 0.42
	_root3d.add_child(_fill)

	_cam = Camera3D.new()
	_cam.near = 0.08
	_cam.far = 220.0
	_cam.current = true
	_root3d.add_child(_cam)

	_floor_root = Node3D.new()
	_reach_root = Node3D.new()
	_guards_root = Node3D.new()
	_walls_root = Node3D.new()
	_things_root = Node3D.new()
	_auras_root = Node3D.new()
	_tokens_root = Node3D.new()
	_targets_root = Node3D.new()
	_points_root = Node3D.new()
	_fx_root = Node3D.new()
	for g in [_floor_root, _guards_root, _reach_root, _walls_root, _things_root, _auras_root, _tokens_root, _targets_root, _points_root, _fx_root]:
		_root3d.add_child(g)

func _base_3d_scale() -> float:
	if not _is_mobile():
		return 1.0
	var long_edge := maxf(size.x, size.y)
	if long_edge <= MAX_MOBILE_3D_LONG_EDGE:
		return 1.0
	return clampf(MAX_MOBILE_3D_LONG_EDGE / long_edge, 0.58, 1.0)

func _sync_vp_size() -> void:
	if is_instance_valid(_vp) and size.x >= 2 and size.y >= 2:
		var want := Vector2i(maxi(2, int(round(size.x))), maxi(2, int(round(size.y))))
		if _vp.size != want:
			_vp.size = want
		if not _low_spec_active:
			var bs := _base_3d_scale()
			if not is_equal_approx(_vp.scaling_3d_scale, bs):
				_vp.scaling_3d_scale = bs

func _sync_environment() -> void:
	if mv == null or not is_instance_valid(_env_node):
		return
	var env := _env_node.environment
	var bg: Color = Color(mv.t.bg.fill)
	var place := Walls.place(mv.current())
	var dark_place := place != "day"
	env.background_mode = Environment.BG_COLOR
	env.background_color = bg.darkened(0.35 if dark_place else 0.15)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.72, 0.76, 0.86) if not dark_place else Color(0.54, 0.58, 0.72)
	env.ambient_light_energy = 0.82 if not dark_place else 0.58
	if is_instance_valid(_sun):
		_sun.light_energy = 1.08 if not dark_place else 0.72

# ---------- Spatial Shader Conversion (reuses all 30 ui/fx/*.gdshader files directly) ----------

static func _spatial_shader(fx_name: String) -> Shader:
	if _spatial_shaders.has(fx_name):
		return _spatial_shaders[fx_name]
	var path := "res://ui/fx/%s.gdshader" % fx_name
	if not ResourceLoader.exists(path):
		return null
	var base_sh: Shader = load(path)
	if base_sh == null:
		return null
	var code := base_sh.code
	var helper := """shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;
vec3 _cc_srgb_to_lin(vec3 c) {
	return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(vec3(0.04045), c));
}"""
	code = code.replace("shader_type canvas_item;", helper)
	code = code.replace('#include "fx_common.gdshaderinc"', '#include "res://ui/fx/fx_common.gdshaderinc"')
	var idx := code.rfind("COLOR =")
	if idx >= 0:
		var semi := code.find(";", idx)
		if semi > idx:
			var expr := code.substr(idx + 7, semi - (idx + 7)).strip_edges()
			var repl := "vec4 _cc_c = %s; ALBEDO = OUTPUT_IS_SRGB ? _cc_c.rgb : _cc_srgb_to_lin(_cc_c.rgb); ALPHA = _cc_c.a;" % expr
			code = code.substr(0, idx) + repl + code.substr(semi + 1)
	var sp := Shader.new()
	sp.code = code
	_spatial_shaders[fx_name] = sp
	return sp

static func _spatial_fx_material(fx: String, damage_type: String, area: Dictionary, life := SpellFx.LIFE, arriving := false) -> ShaderMaterial:
	var sh := _spatial_shader(fx)
	if sh == null:
		return null
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("seed", randf() * 10.0)
	m.set_shader_parameter("life", life)
	m.set_shader_parameter("octaves", 3 if _is_mobile() else 5)
	var sh_kind := str(area.get("shape", "sphere"))
	var dir: Vector2 = area.get("dir", Vector2.RIGHT) if area.get("dir") is Vector2 else Vector2.RIGHT
	var span := float(area.get("width", 5)) / maxf(1.0, float(area.get("size", 60))) if sh_kind == "line" else 0.15
	SpellFx.apply(m, SpellFx.ramp_key(fx, damage_type), sh_kind, dir, span, arriving)
	return m

static func _spatial_aura_material(aura: Dictionary) -> ShaderMaterial:
	var sh := _spatial_shader("aura_ring")
	if sh == null:
		return null
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("seed", randf() * 6.0)
	m.set_shader_parameter("octaves", 3 if _is_mobile() else 4)
	m.set_shader_parameter("mode", 1 if str(aura.get("kind", "")) == "flames" else 0)
	var r: Array = SpellFx.ramp(SpellFx.ramp_key("aura_ring", str(aura.get("dt", ""))))
	var c0: Color = r[0]
	var c1: Color = r[1]
	var c2: Color = r[2]
	m.set_shader_parameter("col_dark", Vector3(c0.r, c0.g, c0.b))
	m.set_shader_parameter("col_mid", Vector3(c1.r, c1.g, c1.b))
	m.set_shader_parameter("col_hot", Vector3(c2.r, c2.g, c2.b))
	return m

# ---------- Main Per-Frame Sync Loop ----------

var _frame_ema := 0.016
var _low_spec_active := false
var _torch_omni_entries: Array = []  # [{omni: OmniLight3D, pos: Vector2}]

func _process(delta: float) -> void:
	if not _active or mv == null or not is_inside_tree() or not is_visible_in_tree():
		set_process(false)
		return
	if _is_covered_by_page():
		if is_instance_valid(_vp):
			_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
		set_process(false)
		return
	var _t0 := Time.get_ticks_usec()
	var _parts := []  # [part, µs when it ended], for a slow frame's line (_log_slow)
	_sync_vp_size()
	var fast_fx := _has_fast_fx()
	var ambient_fx := _has_ambient_fx()
	var any_anim := fast_fx or ambient_fx or _drag_token >= 0 or not _touches.is_empty()
	_update_gpu_budget(delta, any_anim)

	var need_vp_frame := false
	var need_hud := false
	var need_compass := false

	if _dirty:
		_scene_parts = _parts
		_sync_scene(delta)
		_scene_parts = []
		_parts.append(["scene, the rest", Time.get_ticks_usec()])
		_dirty = false
		_cam_dirty = false
		need_vp_frame = true
		need_hud = true
		need_compass = true
	elif _cam_dirty:
		_apply_camera()
		_update_cutaway_walls()
		_thin_things()
		_update_active_torch_lights()
		_cam_dirty = false
		_parts.append(["camera", Time.get_ticks_usec()])
		need_vp_frame = true
		need_hud = true
		need_compass = true

	if fast_fx:
		_fx_accum += delta
		var min_step := (1.0 / 60.0) if (_is_mobile() and DisplayServer.get_name() != "headless") else 0.0
		if _fx_accum >= min_step or need_vp_frame:
			_fx_accum = 0.0
			_tick_fast_fx()
			need_vp_frame = true
			if not mv._points.is_empty() or not mv._swings.is_empty():
				need_hud = true
		_parts.append(["effects", Time.get_ticks_usec()])

	if ambient_fx:
		if _step_ambient_fx(delta):
			need_vp_frame = true
		_parts.append(["ambient effects", Time.get_ticks_usec()])

	if _bake_dirty:
		_bake_walls()
		_parts.append(["walls merged", Time.get_ticks_usec()])
	if need_vp_frame and is_instance_valid(_vp):
		_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	if need_hud and is_instance_valid(_hud):
		_hud.queue_redraw()
	if need_compass and is_instance_valid(_compass_draw) and is_instance_valid(_compass_card) and _compass_card.visible:
		_compass_draw.queue_redraw()

	_log_slow(_t0, _parts)
	if token_style == "figures" and _attackers() != _attackers_drawn:
		mark_dirty()  # a blow began or is over: that figure's pose
	if not _dirty and not _cam_dirty and not _has_fast_fx() and not _has_ambient_fx():
		set_process(false)

# A slow frame's parts in the device log, like the 2D map's (ui/map_view.gd _log_slow): game night
# 2026-12-18, Christmas's 3D had 45 ms peaks every few seconds that the log couldn't explain. Debug
# builds on a phone or tablet, frames over 30 ms, at most one line a second.
var _slow_at := -100000
var _scene_parts := []  # this frame's parts while _sync_scene runs (its own marks go in)
func _scene_mark(part: String) -> void:
	if _scene_parts.size() < 64:  # called outside _process (tools/bench_3d.gd): not kept growing
		_scene_parts.append([part, Time.get_ticks_usec()])

func _log_slow(t0: int, parts: Array) -> void:
	var took := Time.get_ticks_usec() - t0
	if took <= mv.get_script().slow_us or not (mv.get_script().slow_log_test or (OS.is_debug_build() and OS.has_feature("mobile"))):
		return
	if Time.get_ticks_msec() - _slow_at < 1000 and not mv.get_script().slow_log_test:
		return
	_slow_at = Time.get_ticks_msec()
	var bits := []
	var was := t0
	for pr in parts:
		bits.append("%s %d" % [pr[0], (pr[1] - was) / 1000])
		was = pr[1]
	mv.get_script().last_slow = "CCSLOW 3D frame %d ms (%s): %s | %d walls, %d tokens" % [took / 1000, view_mode, " | ".join(bits) if not bits.is_empty() else "nothing marked", _wall_entries.size(), _token_nodes.size()]
	print(mv.get_script().last_slow)

func _update_gpu_budget(delta: float, animating: bool) -> void:
	if not is_instance_valid(_vp):
		return
	if animating and delta > 0.0 and delta < 0.25:
		_frame_ema = lerpf(_frame_ema, delta, 0.18)
	elif not animating:
		_frame_ema = lerpf(_frame_ema, 0.014, 0.25)
	var mob := _is_mobile()
	var base_s := _base_3d_scale()
	var heavy_fx: bool = (mv._bursts.size() + _aura_nodes.size() >= 2) and mob
	var want_low: bool = animating and (_frame_ema > 0.024 or heavy_fx)
	var release_low: bool = (not animating) or (_frame_ema < 0.017 and not heavy_fx)
	if want_low and not _low_spec_active:
		_low_spec_active = true
		_vp.scaling_3d_scale = minf(0.82, base_s * 0.78) if mob else 0.82
		_vp.msaa_3d = Viewport.MSAA_DISABLED
	elif release_low and _low_spec_active:
		_low_spec_active = false
		_vp.scaling_3d_scale = base_s
		_vp.msaa_3d = Viewport.MSAA_DISABLED if mob else Viewport.MSAA_4X

func _has_fast_fx() -> bool:
	if mv == null:
		return false
	return not mv._bursts.is_empty() or not mv._swings.is_empty() or not mv._points.is_empty()

func _has_ambient_fx() -> bool:
	if mv == null:
		return false
	if Time.get_ticks_msec() - _last_touch_ms >= AMBIENT_REST_MS:
		return false
	return not _aura_nodes.is_empty() or mv._fog_drifts()

func _has_live_animations() -> bool:
	return _has_fast_fx() or _has_ambient_fx() or _drag_token >= 0 or not _touches.is_empty()

func _tick_fast_fx() -> void:
	var rec: Dictionary = mv.current()
	if rec.is_empty():
		return
	_sync_bursts_and_swings(rec)
	_sync_points_3d()
	if not mv._swings.is_empty():
		var toks: Array = mv._tokens()
		for k in _token_nodes.keys():
			var entry: Dictionary = _token_nodes[k]
			var idx := int(entry.get("idx", -1))
			var rnode := entry.get("root") as Node3D
			if idx >= 0 and idx < toks.size() and idx != _drag_token and is_instance_valid(rnode):
				var tk: Dictionary = toks[idx]
				var sp: int = mv._span(tk)
				var mid := Vector2(float(tk.get("c", 0)), float(tk.get("r", 0))) + Vector2(sp, sp) * 0.5
				mid += AttackFx.offset(mv._swings, str(tk.get("id", "")))
				var steed_lift := 0.0 if tk.get("steed", false) == true else 0.015
				rnode.position = Vector3(mid.x, steed_lift, mid.y)

func _step_ambient_fx(delta: float) -> bool:
	var stepped := false
	if not _aura_nodes.is_empty():
		_aura_clock += delta
		var step_s := 0.083 if _is_mobile() else SpellFx.aura_step_s()
		if _aura_clock - _aura_last_push >= step_s:
			_aura_last_push = _aura_clock
			for k in _aura_nodes.keys():
				var mi := _aura_nodes[k] as MeshInstance3D
				if is_instance_valid(mi):
					var smat := mi.material_override as ShaderMaterial
					if smat != null:
						smat.set_shader_parameter("t", _aura_clock)
			stepped = true
	var fogged: bool = is_instance_valid(_fog_mi) and _fog_mi.visible and _fog_mat != null
	if (fogged or _veil_mis.size()) and mv._fog_drifts():
		var shade = mv._shade
		var was: float = shade._set
		shade.step(delta)
		if shade._set != was:
			for m in _veil_mis:
				if is_instance_valid(m):
					m.material_override.set_shader_parameter("t", shade._set)
					stepped = true
		if fogged and is_instance_valid(shade._fog):
			var src_f := shade._fog.material as ShaderMaterial
			if src_f != null:
				var ft := float(src_f.get_shader_parameter("t"))
				if not is_equal_approx(ft, _fog_last_t):
					_fog_last_t = ft
					_fog_mat.set_shader_parameter("t", ft)
					stepped = true
	return stepped

func _sync_scene(_delta: float) -> void:
	var rec: Dictionary = mv.current()
	if rec.is_empty() or mv._tex == null:
		_floor_root.visible = false
		_walls_root.visible = false
		_tokens_root.visible = false
		_reach_root.visible = false
		_guards_root.visible = false
		_auras_root.visible = false
		_targets_root.visible = false
		_points_root.visible = false
		_fx_root.visible = false
		return
	_floor_root.visible = true
	_walls_root.visible = true
	_tokens_root.visible = true
	_reach_root.visible = true
	_guards_root.visible = true
	_auras_root.visible = true
	_targets_root.visible = true
	_points_root.visible = true
	_fx_root.visible = true

	var toks: Array = mv._tokens()
	# Keep MapView's auto-reveal and MapShade fog/light masks up-to-date while _canvas is hidden!
	mv._auto_reveal_check(toks)
	mv.guards.watch(toks)
	mv._fog_update(toks)
	_scene_mark("fog and sight")

	var map_id := MP.map_file(rec)
	if map_id != _cam_fitted_map:
		_cam_fitted_map = map_id
		fit_map(true)
		if mv.start_on_me and mv._my_token() >= 0:
			center_on_token(mv._my_token())
	elif view_mode == "fps":
		_follow_fps_token_if_moved()

	_sync_environment()
	_apply_camera()
	_sync_floor_and_fog(rec)
	_scene_mark("floor")
	_sync_reach_and_risk(rec, toks)
	_fps_look()
	_sync_guards()
	_scene_mark("squares")
	_sync_walls(rec)
	_update_cutaway_walls()
	_scene_mark("walls")
	_sync_things(rec)
	_scene_mark("furniture")
	_sync_tokens(rec, toks)
	_scene_mark("tokens")
	_thin_things()
	_update_active_torch_lights()
	_sync_auras(rec, toks)
	_sync_targets_and_overlays(rec, toks)
	_sync_points_3d()
	_sync_bursts_and_swings(rec)
	_scene_mark("auras, targets, effects")
	if _bake_dirty:
		_bake_walls()
	_ensure_overlays()

# ---------- Camera Math & Coordinate Transforms ----------

func _map_bounds_sq() -> Rect2:
	if mv == null or mv._tex == null:
		return Rect2(0, 0, 12, 8)
	var g: Array = mv._grid()
	var from: Vector2 = -g[0] / g[1]
	var to: Vector2 = (Vector2(mv._tex.get_size()) - g[0]) / g[1]
	return Rect2(from, to - from)

func _fps_eye_token_index() -> int:
	if mv == null:
		return -1
	var mi: int = mv._my_token()
	if mi >= 0:
		return mi
	var net = TableNet.running(get_tree()) if is_inside_tree() else null
	var mt: int = mv._turn_monster_index(net) if net != null else -1
	if mt >= 0:
		return mt
	if mv._sel >= 0 and mv._sel < mv._tokens().size():
		return mv._sel
	return 0 if mv._tokens().size() > 0 else -1

func _snap_fps_to_my_token(aim_into_room: bool) -> void:
	if mv == null:
		return
	var idx := _fps_eye_token_index()
	var toks: Array = mv._tokens()
	if idx >= 0 and idx < toks.size():
		var tk: Dictionary = toks[idx]
		var sp: int = mv._span(tk)
		_fps_last_sq = Vector2i(int(tk.get("c", 0)), int(tk.get("r", 0)))
		var mid := Vector2(_fps_last_sq) + Vector2(sp, sp) * 0.5
		cam_focus = Vector3(mid.x, 0.0, mid.y)
		if aim_into_room and mv.guards.my_way() >= 0:
			# The look rule: the way they look already, so another view of the map doesn't turn them.
			var way: Vector2 = mv.guards.Look.dir(mv.guards.my_way())
			fps_yaw = atan2(way.x, way.y)
			fps_pitch = deg_to_rad(-5.0)
		elif aim_into_room:
			# Face the nearest monster or the map's center so 1st-person opens looking at the action!
			var best := _map_bounds_sq().get_center()
			var best_d := INF
			for i in toks.size():
				if i == idx or mv._fog_hides(i) or mv._bench().has(i):
					continue
				var o: Dictionary = toks[i]
				if mv._is_monster(o):
					var om: Vector2 = Vector2(float(o.get("c", 0)), float(o.get("r", 0))) + Vector2.ONE * float(mv._span(o)) * 0.5
					var d := mid.distance_to(om)
					if d > 0.2 and d < best_d:
						best_d = d
						best = om
			var dir := best - mid
			if dir.length() > 0.1:
				fps_yaw = atan2(dir.x, dir.y)
			fps_pitch = deg_to_rad(-5.0)

# With the look rule on (core/look.gd) a player in first person looks the way the camera does, so what's in front of it is
# what they see: as they look round, after a step back, when a fight's over. Told to the table once the camera rests.
func _fps_look() -> void:
	if view_mode == "fps" and mv != null and mv.guards.look_to(_fps_deg()) and is_instance_valid(_look_timer) and _look_timer.is_inside_tree():
		_look_timer.start()

# The camera's way as a token's: whole degrees, 0 to the right, 90 down the map.
func _fps_deg() -> int:
	return posmod(roundi(rad_to_deg(Vector2(sin(fps_yaw), cos(fps_yaw)).angle())), 360)

func _follow_fps_token_if_moved() -> void:
	var idx := _fps_eye_token_index()
	var toks: Array = mv._tokens()
	if idx >= 0 and idx < toks.size():
		var tk: Dictionary = toks[idx]
		var sq := Vector2i(int(tk.get("c", 0)), int(tk.get("r", 0)))
		if sq != _fps_last_sq:
			_fps_last_sq = sq
			var sp: int = mv._span(tk)
			var mid := Vector2(sq) + Vector2(sp, sp) * 0.5
			cam_focus = Vector3(mid.x, 0.0, mid.y)

func _effective_focus() -> Vector3:
	# Shift camera target slightly away from any floating character sheet or docked DM column so the
	# active focus sits centered in the uncovered map area!
	if mv == null or size.x < 10 or view_mode == "fps":
		return cam_focus
	var span: Vector2 = mv.free_span()
	var free_mid_x := (span.x + span.y) * 0.5
	var shift_px := (size.x * 0.5 - free_mid_x)
	if absf(shift_px) < 4.0:
		return cam_focus
	var right := Vector3(cos(cam_yaw), 0.0, -sin(cam_yaw))
	var world_per_px := cam_dist * 0.85 / maxf(200.0, size.y)
	return cam_focus + right * (shift_px * world_per_px)

func _apply_camera() -> void:
	if not is_instance_valid(_cam):
		return
	if view_mode == "fps":
		var idx := _fps_eye_token_index()
		var eye_h := 0.68
		if mv != null and idx >= 0 and idx < mv._tokens().size():
			eye_h = 0.64 + 0.22 * float(mv._span(mv._tokens()[idx]) - 1)
		var eye := Vector3(cam_focus.x, eye_h, cam_focus.z)
		var fwd := Vector3(sin(fps_yaw) * cos(fps_pitch), sin(fps_pitch), cos(fps_yaw) * cos(fps_pitch))
		_cam.projection = Camera3D.PROJECTION_PERSPECTIVE
		_cam.fov = 66.0
		_cam.look_at_from_position(eye, eye + fwd * 6.0, Vector3.UP)
		return

	var focus := _effective_focus()
	var is_iso := (view_mode == "iso")
	_cam.projection = Camera3D.PROJECTION_PERSPECTIVE
	_cam.fov = 22.0 if is_iso else 44.0
	var eff_dist := cam_dist * (2.12 if is_iso else 1.0)
	var h := sin(cam_pitch) * eff_dist
	var horiz := cos(cam_pitch) * eff_dist
	var eye := focus + Vector3(sin(cam_yaw) * horiz, h, cos(cam_yaw) * horiz)
	_cam.look_at_from_position(eye, focus + Vector3(0.0, 0.16, 0.0), Vector3.UP)

# Raycasts a local screen point (in MapView3D pixels) onto plane y = plane_y, returning world XZ (in grid squares).
func screen_to_floor(screen_pos: Vector2, plane_y := 0.0) -> Vector2:
	if not is_instance_valid(_cam) or size.x < 2 or size.y < 2:
		return Vector2(cam_focus.x, cam_focus.z)
	var vp_pos := screen_pos * (Vector2(_vp.size) / size)
	var orig := _cam.project_ray_origin(vp_pos)
	var dir := _cam.project_ray_normal(vp_pos)
	if absf(dir.y) < 0.0001:
		return Vector2(cam_focus.x, cam_focus.z)
	var t_hit := (plane_y - orig.y) / dir.y
	if t_hit < 0.0:
		t_hit = 12.0
	var hit := orig + dir * minf(t_hit, 180.0)
	return Vector2(hit.x, hit.z)

# The piece of furniture under a screen point (its index in the map's things), -1 for none: from the top down, so a tap on
# a tree's top is that tree and not the floor behind it.
func pick_thing_at(p: Vector2) -> int:
	var list := Things.of(mv.current())
	if list.is_empty():
		return -1
	var high := 2.4
	for x in list:
		if Things.fits(x) and Things.big(x) > 1.0:
			high = maxf(high, MapThings.top(x))
	for i in range(ceili(high / 0.2), -1, -1):
		var y := i * 0.2
		if y >= _cam.global_position.y and y > 2.4:
			continue  # (over the camera: no floor of that height under the finger)
		var at := Things.under(mv.current(), screen_to_floor(p, y))
		if at >= 0 and MapThings.top(list[at]) >= y:
			return at
	return -1

func _on_floor(q: Vector2) -> Vector2:
	return world_to_screen(Vector3(q.x, 0.1, q.y))

func world_to_screen(world_pos: Vector3) -> Vector2:
	if not is_instance_valid(_cam) or size.x < 2 or size.y < 2 or _vp.size.x < 2:
		return Vector2(-9999, -9999)
	if _cam.is_position_behind(world_pos):
		return Vector2(-9999, -9999)
	return _cam.unproject_position(world_pos) * (size / Vector2(_vp.size))

# ---------- Floor, Grid, and Live MapShade Fog & Light ----------

const RoughGround := preload("res://ui/fx/rough_ground.gd")
var _rough_mi: MeshInstance3D
var _rough_sig := []

func _sync_floor_and_fog(rec: Dictionary) -> void:
	var tex: Texture2D = mv._tex
	if tex != _map_img_tex:
		_map_img_tex = tex
		_map_img = tex.get_image() if tex != null else null
		if _map_img != null and _map_img.is_compressed():
			_map_img.decompress()
		_wall_sig = []  # resample wall palette from new map image!

	var b := _map_bounds_sq()
	var gr: Dictionary = rec.get("grid", {}) if rec.get("grid") is Dictionary else {}
	var across := int(gr.get("across", roundi(b.size.x)))
	var down := int(gr.get("down", roundi(b.size.y)))
	var sig := [tex, b.position, b.size, across, down]
	if sig != _floor_sig:
		_floor_sig = sig
		for c in _floor_root.get_children():
			c.queue_free()
		_plinth_mi = null
		_floor_mi = null
		_grid_mi = null
		_light_mi = null
		_fog_mi = null
		_light_uni_sig = []
		_fog_uni_sig = []

		var mid := b.get_center()
		# 4 slim outer border rails around the map perimeter (instead of a solid full-map BoxMesh under the
		# opaque floor, eliminating 100% hidden Z-buffer overdraw across the entire map on mobile tile GPUs!).
		var plinth_mat := StandardMaterial3D.new()
		plinth_mat.albedo_color = Color(0.16, 0.13, 0.11)
		plinth_mat.albedo_texture = _wood_tex
		plinth_mat.uv1_triplanar = true
		plinth_mat.uv1_scale = Vector3(0.35, 0.35, 0.35)
		plinth_mat.roughness = 0.86
		var border := 0.35
		var rail_specs := [
			[Vector3(b.size.x + border * 2.0, 0.36, border), Vector3(mid.x, -0.19, b.position.y - border * 0.5)],
			[Vector3(b.size.x + border * 2.0, 0.36, border), Vector3(mid.x, -0.19, b.end.y + border * 0.5)],
			[Vector3(border, 0.36, b.size.y), Vector3(b.position.x - border * 0.5, -0.19, mid.y)],
			[Vector3(border, 0.36, b.size.y), Vector3(b.end.x + border * 0.5, -0.19, mid.y)],
		]
		for rs in rail_specs:
			var rbm := BoxMesh.new()
			rbm.size = rs[0]
			var rmi := MeshInstance3D.new()
			rmi.mesh = rbm
			rmi.material_override = plinth_mat
			rmi.position = rs[1]
			if _is_mobile():
				rmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_floor_root.add_child(rmi)
			if _plinth_mi == null:
				_plinth_mi = rmi

		# Map image floor plane (exact 1:1 grid-square alignment with 2D!).
		var fmat := StandardMaterial3D.new()
		fmat.albedo_texture = tex
		fmat.roughness = 0.90
		fmat.metallic_specular = 0.12
		_floor_mi = _floor_tiles(b, fmat)
		_floor_root.add_child(_floor_mi)

		# Subtle tactical grid overlay lines across the calibrated floor.
		_grid_mi = _build_grid_lines_mesh(b, across, down)
		_floor_root.add_child(_grid_mi)

		# Native spatial light.gdshader and fog.gdshader overlay planes over the floor!
		var shade_pm := PlaneMesh.new()
		shade_pm.size = b.size

		_light_mat = ShaderMaterial.new()
		_light_mat.shader = _spatial_shader("light")
		_light_mat.render_priority = 1
		_light_mi = MeshInstance3D.new()
		_light_mi.mesh = shade_pm
		_light_mi.material_override = _light_mat
		_light_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_light_mi.position = Vector3(mid.x, 0.005, mid.y)
		_light_mi.visible = false
		_floor_root.add_child(_light_mi)

		_fog_mat = ShaderMaterial.new()
		_fog_mat.shader = _spatial_shader("fog")
		_fog_mat.render_priority = 2
		_fog_mi = MeshInstance3D.new()
		_fog_mi.mesh = shade_pm
		_fog_mi.material_override = _fog_mat
		_fog_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_fog_mi.position = Vector3(mid.x, 0.010, mid.y)
		_fog_mi.visible = false
		_floor_root.add_child(_fog_mi)

	# Rough ground, under the light and the fog.
	var rsig := [mv.rough_set().hash(), sig.hash()]
	if rsig != _rough_sig:
		_rough_sig = rsig
		if is_instance_valid(_rough_mi):
			_rough_mi.queue_free()
		_rough_mi = null
		if mv.rough_set().size():
			_rough_mi = RoughGround.mesh(mv.rough_set(), 0.004)
			_floor_root.add_child(_rough_mi)

	# Sync uniforms directly from mv._shade only when values/textures actually changed!
	var shade = mv._shade if is_instance_valid(mv._shade) and mv._shade.visible else null
	if is_instance_valid(_light_mi):
		if shade != null and is_instance_valid(shade._light) and shade._light.visible:
			var src_l: ShaderMaterial = shade._light.material as ShaderMaterial
			var l_names := ["mask", "sight", "pic", "has_sight", "squares", "soft", "see", "dim_clear", "sight_gain", "los", "has_los", "memo", "has_memo", "warm", "has_look", "look", "eye", "by_day"]
			var l_vals := []
			for p_name in l_names:
				# (Its picture without the furniture, which stands up here.)
				l_vals.append(shade.under("floor", rec, tex) if p_name == "pic" and not shade.dm else src_l.get_shader_parameter(p_name))
			if l_vals != _light_uni_sig:
				_light_uni_sig = l_vals
				for pi in l_names.size():
					_light_mat.set_shader_parameter(l_names[pi], l_vals[pi])
			_light_mi.visible = true
		else:
			_light_mi.visible = false
	if is_instance_valid(_fog_mi):
		if shade != null and is_instance_valid(shade._fog) and shade._fog.visible:
			var src_f: ShaderMaterial = shade._fog.material as ShaderMaterial
			var f_names := ["mask", "squares", "t", "see", "soft", "noise_tex"]
			var f_vals := []
			for p_name in f_names:
				f_vals.append(src_f.get_shader_parameter(p_name))
			if f_vals != _fog_uni_sig:
				_fog_uni_sig = f_vals
				_fog_last_t = float(f_vals[2]) if f_vals[2] != null else 0.0
				for pi in f_names.size():
					_fog_mat.set_shader_parameter(f_names[pi], f_vals[pi])
			_fog_mi.visible = true
		else:
			_fog_mi.visible = false
	_sync_veils(shade)

# Darkness, Fog Cloud and Silence (ui/fx/veil_layer.gd): the flat map's own, laid on the floor between the light and the fog.
var _veil_mis := []  # a plane each
var _veil_mats := []  # …and the layer's materials they were made from

func _sync_veils(shade) -> void:
	var mats: Array = shade.veil.shown.map(func(x): return x.mat) if shade != null else []
	if mats != _veil_mats or _veil_mis.any(func(m): return not is_instance_valid(m)):
		_veil_mats = mats
		for m in _veil_mis:
			if is_instance_valid(m):
				m.queue_free()
		_veil_mis = []
		for x in shade.veil.shown if shade != null else []:
			var mat := ShaderMaterial.new()
			mat.shader = _spatial_shader(x.fx)
			mat.render_priority = 2
			for n in x.has:
				mat.set_shader_parameter(n, x.mat.get_shader_parameter(n))
			var pm := PlaneMesh.new()
			pm.size = Vector2(x.box.size)
			var mi := MeshInstance3D.new()
			mi.mesh = pm
			mi.material_override = mat
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var at := Vector2(x.box.position) + Vector2(x.box.size) * 0.5
			mi.position = Vector3(at.x, 0.0075, at.y)
			_floor_root.add_child(mi)
			_veil_mis.append(mi)
			if x.has("wall") and (x.wall.sqs as Array).size():
				var up := MeshInstance3D.new()
				up.name = "SpellWall"
				up.mesh = _wall_mesh(x.wall)
				up.material_override = _wall_mat()
				up.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				_floor_root.add_child(up)
				_veil_mis.append(up)

# A wall spell stood up (the user, 2026-12-30: "a small 3d wall … in the appropriate color"): its outer sides, see-through
# towards the top but for a solid one's, which has a top too.
const WALL_UP := 0.9

static func _wall_mesh(w: Dictionary) -> ArrayMesh:
	var set := {}
	for q in w.sqs:
		set[q] = true
	var solid: bool = w.solid
	var low := Color(w.body, 0.88 if solid else 0.78)
	var high := Color(w.ink, 0.7 if solid else 0.12)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var quad := func(a: Vector3, b: Vector3, c: Vector3, d: Vector3, ca: Color, cb: Color) -> void:  # a, b below; c over b, d over a
		for v in [[a, ca], [b, ca], [c, cb], [a, ca], [c, cb], [d, cb]]:
			st.set_color(v[1])
			st.add_vertex(v[0])
	for q in set:
		var x0 := float(q.x)
		var z0 := float(q.y)
		for e in [[Vector2i(0, -1), Vector2(0, 0), Vector2(1, 0)], [Vector2i(0, 1), Vector2(0, 1), Vector2(1, 1)], [Vector2i(-1, 0), Vector2(0, 0), Vector2(0, 1)], [Vector2i(1, 0), Vector2(1, 0), Vector2(1, 1)]]:
			if not set.has(q + e[0]):
				var a := Vector3(x0 + e[1].x, 0.01, z0 + e[1].y)
				var b := Vector3(x0 + e[2].x, 0.01, z0 + e[2].y)
				quad.call(a, b, b + Vector3.UP * WALL_UP, a + Vector3.UP * WALL_UP, low, high)
		if solid:
			var y := WALL_UP + 0.01
			quad.call(Vector3(x0, y, z0), Vector3(x0 + 1, y, z0), Vector3(x0 + 1, y, z0 + 1), Vector3(x0, y, z0 + 1), high, high)
	return st.commit()

static func _wall_mat() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.render_priority = 3
	return m

# The map's picture as the floor, in tiles of about 6 squares (at most 8 x 8 of them), one material.
# Each tile gets only the torch lights that reach it: one plane had every pixel of the map work out
# every torch's light, which held a slow tablet's 3D Iso at 45 fps (Christmas, 2026-12-19: 60 with
# the floor in tiles, or with no torches). The light is the same at every pixel either way.
# floor_one: the one plane, for a comparison (tests/render_floor_tiles.gd).
static var floor_one := false

func _floor_tiles(b: Rect2, fmat: StandardMaterial3D) -> Node3D:
	var root := Node3D.new()
	root.name = "Floor"
	var span := maxf(6.0, ceilf(maxf(b.size.x, b.size.y) / 8.0))
	var nx := 1 if floor_one else maxi(1, ceili(b.size.x / span))
	var nz := 1 if floor_one else maxi(1, ceili(b.size.y / span))
	for j in nz:
		for i in nx:
			var x0 := b.position.x + b.size.x * i / nx
			var x1 := b.position.x + b.size.x * (i + 1) / nx
			var z0 := b.position.y + b.size.y * j / nz
			var z1 := b.position.y + b.size.y * (j + 1) / nz
			var u0 := float(i) / nx
			var u1 := float(i + 1) / nx
			var v0 := float(j) / nz
			var v1 := float(j + 1) / nz
			var verts := PackedVector3Array([Vector3(x0, 0, z0), Vector3(x1, 0, z0), Vector3(x1, 0, z1), Vector3(x0, 0, z0), Vector3(x1, 0, z1), Vector3(x0, 0, z1)])
			var uvs := PackedVector2Array([Vector2(u0, v0), Vector2(u1, v0), Vector2(u1, v1), Vector2(u0, v0), Vector2(u1, v1), Vector2(u0, v1)])
			var nrm := PackedVector3Array()
			nrm.resize(6)
			nrm.fill(Vector3.UP)
			var arr := []
			arr.resize(Mesh.ARRAY_MAX)
			arr[Mesh.ARRAY_VERTEX] = verts
			arr[Mesh.ARRAY_NORMAL] = nrm
			arr[Mesh.ARRAY_TEX_UV] = uvs
			var am := ArrayMesh.new()
			am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
			var mi := MeshInstance3D.new()
			mi.name = "%d_%d" % [i, j]
			mi.mesh = am
			mi.material_override = fmat
			if _is_mobile():
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			root.add_child(mi)
	return root

func _build_grid_lines_mesh(b: Rect2, across: int, down: int) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_LINES)
	var x0 := floori(b.position.x)
	var x1 := ceili(b.end.x)
	var z0 := floori(b.position.y)
	var z1 := ceili(b.end.y)
	if across > 0:
		x0 = mini(x0, 0)
		x1 = maxi(x1, across)
	if down > 0:
		z0 = mini(z0, 0)
		z1 = maxi(z1, down)
	for x in range(x0, x1 + 1):
		var fx := float(x)
		if fx >= b.position.x - 0.01 and fx <= b.end.x + 0.01:
			st.add_vertex(Vector3(fx, 0.002, b.position.y))
			st.add_vertex(Vector3(fx, 0.002, b.end.y))
	for z in range(z0, z1 + 1):
		var fz := float(z)
		if fz >= b.position.y - 0.01 and fz <= b.end.y + 0.01:
			st.add_vertex(Vector3(b.position.x, 0.002, fz))
			st.add_vertex(Vector3(b.end.x, 0.002, fz))
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(1.0, 1.0, 1.0, 0.17)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi

# ---------- Supplemental 3D Walls, Doors, Windows & Floor Lights ----------

# Whether a wall/door/window segment should be visible in 3D:
# - DM always sees all walls/doors/windows (dimmed slightly over unrevealed rooms).
# - Players see a wall/door/window only if they currently see at least one side of it, OR remember
#   at least one side in Explore mode's lifted fog memory (never spoiling unrevealed rooms!).
func _point_pair_visibility(rec: Dictionary, p1: Vector2, p2: Vector2, shade) -> float:
	if shade.fog_img != null and (shade.los_img == null or shade._all_known()) and not Walls.explore_on(rec):
		var f1 := Walls.fog_seen(shade.fog_img, shade.from, shade.to, p1)
		var f2 := Walls.fog_seen(shade.fog_img, shade.from, shade.to, p2)
		if not f1 and not f2:
			return 0.0
		if not f1 or not f2:
			var clear_p := p1 if f1 else p2
			return 1.0 if _day_fog_side_seen(rec, clear_p, shade) else 0.0
	if shade.knows(p1) or shade.knows(p2):
		return 1.0
	if Walls.explore_on(rec) and shade.fog_img != null:
		if Walls.fog_seen(shade.fog_img, shade.from, shade.to, p1) or Walls.fog_seen(shade.fog_img, shade.from, shade.to, p2):
			return 0.55
	return 0.0

func _segment_visibility(rec: Dictionary, w: Dictionary) -> float:
	if mv._dm_here():
		var shade_dm = mv._shade if is_instance_valid(mv._shade) and mv._shade.visible else null
		if shade_dm != null and shade_dm.fog_img != null:
			var a := Walls.a_of(w)
			var b := Walls.b_of(w)
			var m := (a + b) * 0.5
			var nrm := (b - a).normalized().orthogonal() if a.distance_to(b) > 0.05 else Vector2.RIGHT
			var s1 := Walls.fog_seen(shade_dm.fog_img, shade_dm.from, shade_dm.to, m + nrm * 0.35)
			var s2 := Walls.fog_seen(shade_dm.fog_img, shade_dm.from, shade_dm.to, m - nrm * 0.35)
			if not s1 and not s2:
				return 0.62  # DM sees unrevealed rooms' walls slightly dimmed
		return 1.0
	var shade = mv._shade if is_instance_valid(mv._shade) and mv._shade.visible else null
	if shade == null:
		return 1.0
	var a2 := Walls.a_of(w)
	var b2 := Walls.b_of(w)
	var len2 := a2.distance_to(b2)
	if len2 < 0.05:
		return 0.0
	var nrm2 := (b2 - a2).normalized().orthogonal()
	var n_samples := 1 if len2 <= 1.6 else mini(7, ceili(len2 / 1.5))
	var best_vis := 0.0
	for si in n_samples:
		var frac := 0.5 if n_samples == 1 else lerpf(0.14, 0.86, float(si) / float(n_samples - 1))
		var pt := a2.lerp(b2, frac)
		var v := _point_pair_visibility(rec, pt + nrm2 * 0.35, pt - nrm2 * 0.35, shade)
		if v >= 0.99:
			return 1.0
		best_vis = maxf(best_vis, v)
	return best_vis

# Splits long wall segments at fog/sight boundaries on a player's screen so an unbroken corridor wall
# shared across a revealed room and an unrevealed room stops flush at the T-junction with zero spoilers!
func _visible_wall_spans(rec: Dictionary, w: Dictionary) -> Array:
	var a := Walls.a_of(w)
	var b := Walls.b_of(w)
	var len_sq := a.distance_to(b)
	if len_sq < 0.06:
		return []
	var kind := str(w.get("k", "wall"))
	var shade = mv._shade if is_instance_valid(mv._shade) and mv._shade.visible else null
	if mv._dm_here() or shade == null or kind != "wall" or len_sq <= 1.25:
		var v0 := _segment_visibility(rec, w)
		return [[a, b, v0]] if v0 > 0.01 else []
	var nrm := (b - a).normalized().orthogonal()
	var n_steps := clampi(ceili(len_sq * 2.0), 2, 64)
	var out := []
	var run_start := -1
	var run_vis := 0.0
	for i in n_steps:
		var fm := (float(i) + 0.5) / float(n_steps)
		var pt := a.lerp(b, fm)
		var v := _point_pair_visibility(rec, pt + nrm * 0.35, pt - nrm * 0.35, shade)
		if v > 0.01:
			if run_start < 0:
				run_start = i
				run_vis = v
			else:
				run_vis = maxf(run_vis, v)
		elif run_start >= 0:
			var f0 := float(run_start) / float(n_steps)
			var f1 := float(i) / float(n_steps)
			out.append([a.lerp(b, f0), a.lerp(b, f1), run_vis])
			run_start = -1
			run_vis = 0.0
	if run_start >= 0:
		var f0 := float(run_start) / float(n_steps)
		out.append([a.lerp(b, f0), b, run_vis])
	return out

func _day_fog_side_seen(rec: Dictionary, pt: Vector2, shade) -> bool:
	for rm in Walls.rooms_of(rec):
		if rm is Dictionary and rm.get("shown", false) == true and Geometry2D.is_point_in_polygon(pt, Walls.pts_of(rm)):
			return true
	var walls: Array = Walls.of(rec)
	var def_dt := Walls.door_tex(rec)
	var toks: Array = mv._tokens()
	for tk in toks:
		if not (tk is Dictionary) or mv._is_monster(tk):
			continue
		var sp: int = mv._span(tk)
		var origin := Vector2(float(tk.get("c", 0)), float(tk.get("r", 0))) + Vector2(sp, sp) * 0.5
		if shade.fog_img != null and not Walls.fog_seen(shade.fog_img, shade.from, shade.to, origin):
			continue
		var blocked := false
		for seg in walls:
			if not (seg is Dictionary):
				continue
			if not Walls.stops_light(seg, def_dt):
				continue
			var sa := Walls.a_of(seg)
			var sb := Walls.b_of(seg)
			if sa.distance_to(pt) < 0.38 or sb.distance_to(pt) < 0.38:
				continue
			var hit = Geometry2D.segment_intersects_segment(origin, pt, sa, sb)
			if hit != null and (hit as Vector2).distance_to(pt) > 0.36:
				blocked = true
				break
		if not blocked:
			return true
	return false

func _sample_wall_tint(a: Vector2, b: Vector2, side_dir := Vector2.ZERO) -> Color:
	var fallback := Color(0.54, 0.52, 0.50)
	if _map_img == null or _map_img.is_empty() or mv == null:
		return fallback
	var g: Array = mv._grid()
	var iw := _map_img.get_width()
	var ih := _map_img.get_height()
	var nrm := side_dir.normalized() if side_dir.length_squared() > 0.001 else ((b - a).normalized().orthogonal() if a.distance_to(b) > 0.05 else Vector2.UP)
	var offsets := [0.08, 0.24, 0.40] if side_dir.length_squared() > 0.001 else [-0.24, 0.0, 0.24]
	var acc := Color(0, 0, 0, 0)
	var weight := 0.0
	for u in [0.2, 0.5, 0.8]:
		var base_sq := a.lerp(b, float(u))
		for side in offsets:
			var px: Vector2 = g[0] + (base_sq + nrm * float(side)) * g[1]
			var ix := clampi(int(px.x), 0, iw - 1)
			var iy := clampi(int(px.y), 0, ih - 1)
			var c := _map_img.get_pixel(ix, iy)
			var lum := c.get_luminance()
			# Weight mid-tones higher so pure black wall-ink lines don't turn walls pitch black.
			var w := 1.0 if (lum > 0.10 and lum < 0.88) else 0.18
			acc += c * w
			weight += w
	if weight <= 0.01:
		return fallback
	var avg := acc / weight
	# Keep saturation tasteful and brightness readable under 3D lighting.
	avg.s = clampf(avg.s * 0.78, 0.04, 0.52)
	avg.v = clampf(avg.v * 1.08, 0.34, 0.78)
	avg.a = 1.0
	return avg

func _needs_stone_fallback(a: Vector2, b: Vector2) -> bool:
	if _map_img == null or _map_img.is_empty() or mv == null:
		return true
	var g: Array = mv._grid()
	var iw := _map_img.get_width()
	var ih := _map_img.get_height()
	var nrm := (b - a).normalized().orthogonal() if a.distance_to(b) > 0.05 else Vector2.UP
	var mid_samples := 0
	var sat_sum := 0.0
	var total := 0
	for u in [0.2, 0.5, 0.8]:
		var base_sq := a.lerp(b, float(u))
		for side in [-0.24, 0.0, 0.24]:
			var px: Vector2 = g[0] + (base_sq + nrm * float(side)) * g[1]
			var c := _map_img.get_pixel(clampi(int(px.x), 0, iw - 1), clampi(int(px.y), 0, ih - 1))
			var lum := c.get_luminance()
			total += 1
			sat_sum += c.s
			if lum > 0.12 and lum < 0.84:
				mid_samples += 1
	# Plain white/parchment paper, black void, or low-saturation monochrome line-art -> crisp Cut Stone fallback.
	return mid_samples < 3 or (total > 0 and (sat_sum / float(total)) < 0.07)

func _wall_look_for_id(wid: String, a: Vector2, b: Vector2, vis: float, side_dir := Vector2.ZERO) -> Array:
	var eff := wid if wid != "" else "auto"
	var tex: Texture2D
	var col: Color
	if eff == "auto":
		tex = Textures3D.wall_tex("stone")
		if _needs_stone_fallback(a, b):
			col = Color(0.92, 0.90, 0.87)
		else:
			var sampled := _sample_wall_tint(a, b, side_dir)
			# Brighten so multiplying against the 256x256 stone relief keeps crisp mortar & block contrast.
			sampled.s = clampf(sampled.s * 0.85, 0.05, 0.55)
			sampled.v = clampf(sampled.v * 1.48, 0.68, 1.0)
			col = sampled
	else:
		tex = Textures3D.wall_tex(eff)
		col = Color.WHITE
	if vis < 0.99:
		col = col.darkened(0.32)
	return [eff, tex, col]

func _resolve_wall_look(rec: Dictionary, w: Dictionary, a: Vector2, b: Vector2, vis: float) -> Array:
	var wid := Walls.seg_tex(w)
	if wid == "":
		wid = Walls.wall_tex(rec)
	return _wall_look_for_id(wid, a, b, vis)

func _build_room_tex_map(rec: Dictionary) -> Dictionary:
	var out := {}
	for rm in Walls.rooms_of(rec):
		if rm is Dictionary:
			var rtex := Walls.room_wall_tex(rm)
			var rid := str(rm.get("id", ""))
			if rid != "" and rtex != "":
				out[rid] = rtex
	var counts := {}
	for w in Walls.of(rec):
		if not (w is Dictionary) or str(w.get("k", "wall")) == "door" or w.get("solo", false) == true:
			continue
		var rid := str(w.get("room", ""))
		var st := Walls.seg_tex(w)
		if rid == "" or st == "" or out.has(rid):
			continue
		if not counts.has(rid):
			counts[rid] = {}
		var bucket: Dictionary = counts[rid]
		bucket[st] = int(bucket.get(st, 0)) + 1
	for rid in counts.keys():
		var bucket: Dictionary = counts[rid]
		var best_t := ""
		var best_n := 0
		for st in bucket.keys():
			var n := int(bucket[st])
			if n > best_n:
				best_n = n
				best_t = str(st)
		if best_t != "":
			out[rid] = best_t
	return out

func _side_seen_for_face(rec: Dictionary, room: Dictionary, pt: Vector2, shade) -> bool:
	if shade == null or not shade.visible:
		return true
	if (shade.light_img == null or shade._all_known()) and shade.fog_img != null and not Walls.explore_on(rec):
		return room.get("shown", false) == true or Walls.fog_seen(shade.fog_img, shade.from, shade.to, pt)
	return shade.knows(pt)

func _resolve_wall_faces(rec: Dictionary, w: Dictionary, a: Vector2, b: Vector2, pos_z_2d: Vector2, vis: float, room_tex_map: Dictionary, dm: bool, shade) -> Array:
	if str(w.get("k", "")) == "door":
		# A door's own look ("secret", "oak") isn't a wall's: round it is the wall it's in. Taken for one it drew plain
		# stone, which showed the players where a shut secret door was (the review, 2026-12-27).
		var all: Array = Walls.of(rec)
		var at := all.find(w)
		var by := Walls.runs_on(all, at) if at >= 0 else {}
		w = {"room": by.get("room", w.get("room", ""))}.merged({"tex": by.tex, "solo": by.get("solo", false)} if by.has("tex") else {})
	var seg_t := Walls.seg_tex(w)
	var solo: bool = w.get("solo", false) == true and seg_t != ""
	var rooms: Array = Walls.rooms_of(rec)
	var mid := (a + b) * 0.5
	var w_rm := str(w.get("room", ""))
	var map_def := Walls.wall_tex(rec)
	if not solo and rooms.size() >= 2:
		var p_pos := mid + pos_z_2d * 0.25
		var p_neg := mid - pos_z_2d * 0.25
		var ri_pos := Walls.room_at(rooms, p_pos)
		var ri_neg := Walls.room_at(rooms, p_neg)
		if ri_pos >= 0 and ri_neg >= 0 and ri_pos != ri_neg:
			var rm_pos: Dictionary = rooms[ri_pos]
			var rm_neg: Dictionary = rooms[ri_neg]
			var rid_pos := str(rm_pos.get("id", ""))
			var rid_neg := str(rm_neg.get("id", ""))
			var wid_pos := str(room_tex_map.get(rid_pos, ""))
			if wid_pos == "":
				wid_pos = seg_t if (seg_t != "" and w_rm == rid_pos) else map_def
			var wid_neg := str(room_tex_map.get(rid_neg, ""))
			if wid_neg == "":
				wid_neg = seg_t if (seg_t != "" and w_rm == rid_neg) else map_def
			var seen_pos := true if dm else _side_seen_for_face(rec, rm_pos, p_pos, shade)
			var seen_neg := true if dm else _side_seen_for_face(rec, rm_neg, p_neg, shade)
			if not dm and seen_pos != seen_neg:
				return [_wall_look_for_id(wid_pos, a, b, vis, pos_z_2d)] if seen_pos else [_wall_look_for_id(wid_neg, a, b, vis, -pos_z_2d)]
			var look_pos := _wall_look_for_id(wid_pos, a, b, vis, pos_z_2d)
			var look_neg := _wall_look_for_id(wid_neg, a, b, vis, -pos_z_2d)
			var col_pos: Color = look_pos[2]
			var col_neg: Color = look_neg[2]
			if look_pos[0] != look_neg[0] or look_pos[1] != look_neg[1] or not col_pos.is_equal_approx(col_neg):
				return [look_pos, look_neg]
	var wid := seg_t
	if wid == "" and w_rm != "" and room_tex_map.has(w_rm):
		wid = str(room_tex_map[w_rm])
	if wid == "" and not rooms.is_empty():
		var ri_a := Walls.room_at(rooms, mid + pos_z_2d * 0.25)
		var ri_b := Walls.room_at(rooms, mid - pos_z_2d * 0.25)
		var ri_hit := ri_a if ri_a >= 0 else ri_b
		if ri_hit >= 0:
			var rhit_id := str((rooms[ri_hit] as Dictionary).get("id", ""))
			if room_tex_map.has(rhit_id):
				wid = str(room_tex_map[rhit_id])
	if wid == "":
		wid = map_def
	return [_wall_look_for_id(wid, a, b, vis)]

func _resolve_door_look(rec: Dictionary, w: Dictionary) -> String:
	var did := Walls.seg_tex(w)
	return did if did != "" else Walls.door_tex(rec)

var spans_runs := 0  # how many times every wall's fog spans were worked out (tests/map_3d_check.gd)
var _spans_key_was := []
var _spans_kept := [[], []]

# What the walls' fog spans depend on (_sync_walls): the walls (doors open or shut, their art), the
# rooms (shown), whose screen, Explore and the day, the shade's pictures (by instance: it makes new
# ones only when theirs change), and the players' tokens (by day a wall side is seen from them).
func _spans_key(rec: Dictionary, walls: Array, dm: bool) -> Array:
	var shade = mv._shade if is_instance_valid(mv._shade) and mv._shade.visible else null
	var imgs := []
	if shade != null:
		for im in [shade.fog_img, shade.light_img, shade.sight_img, shade.los_img]:
			imgs.append(im.get_instance_id() if im != null else 0)
		imgs.append(shade.dm)
	var players := []
	for tk in mv._tokens():
		if tk is Dictionary and not mv._is_monster(tk):
			players.append([tk.get("c"), tk.get("r"), tk.get("size")])
	return [walls.hash(), Walls.rooms_of(rec).hash(), dm, Walls.explore_on(rec), Walls.place(rec), Walls.door_tex(rec), shade != null, imgs, players]

func _sync_walls(rec: Dictionary) -> void:
	var walls: Array = Walls.of(rec)
	var lights: Array = Walls.lights_of(rec)
	var is_fps := (view_mode == "fps")
	var eff_style := "full" if is_fps and wall_style != "off" else wall_style
	var dm: bool = mv._dm_here()
	var me_i: int = mv._my_token()
	var me_mid := DoorCard._mid(mv, mv._tokens()[me_i]) if me_i >= 0 and me_i < mv._tokens().size() else Vector2(-1e6, -1e6)

	# Build a visibility + sub-span signature so walls rebuild whenever walls, doors, or fog boundaries change!
	var spans_per_wall := []
	var spans_sig := []
	var door_states := []
	# The fog spans of every wall (up to 64 fog samples a wall, and by day each sample against every
	# wall for every player) only when what they depend on has changed: the walls, the rooms, the fog,
	# light and sight pictures (the 2D shade makes new ones only when theirs change), the players'
	# tokens. A monster's step, a roll or a turn used to redo them all (game night 2026-12-18 on
	# Christmas: the worst frame each second grew to 125-290 ms).
	var vkey := _spans_key(rec, walls, dm)
	if vkey == _spans_key_was:
		spans_per_wall = _spans_kept[0]
		spans_sig = _spans_kept[1]
	else:
		spans_runs += 1
		for k in walls.size():
			var w = walls[k]
			if not (w is Dictionary):
				spans_per_wall.append([])
				spans_sig.append([])
				continue
			var sp_list := _visible_wall_spans(rec, w)
			spans_per_wall.append(sp_list)
			var s_entry := []
			for sp in sp_list:
				s_entry.append([snappedf((sp[0] as Vector2).x, 0.05), snappedf((sp[0] as Vector2).y, 0.05),
					snappedf((sp[1] as Vector2).x, 0.05), snappedf((sp[1] as Vector2).y, 0.05), snappedf(float(sp[2]), 0.05)])
			spans_sig.append(s_entry)
		_spans_key_was = vkey
		_spans_kept = [spans_per_wall, spans_sig]
	for k in walls.size():
		var w = walls[k]
		if not (w is Dictionary):
			continue
		if str(w.get("k", "")) == "door":
			var lk := Walls.locked(w) if dm else (DoorCard.looks(mv, w, me_mid) in ["locked", "mine"])
			door_states.append([k, w.get("open", false) == true, lk])

	var sig := [walls.hash(), Walls.rooms_of(rec).hash(), lights.hash(), eff_style, is_fps, dm, Walls.place(rec), Walls.wall_tex(rec), Walls.door_tex(rec), spans_sig, door_states]
	if sig == _wall_sig:
		return
	_wall_sig = sig
	_bake_dirty = true
	_bake_parts = {"all": true}
	var gd: Dictionary = rec.get("grid", {}) if rec.get("grid") is Dictionary else {}
	_bake_span = maxf(4.0, ceilf(maxf(float(gd.get("across", 24)), float(gd.get("down", 24))) / 3.0))

	for c in _walls_root.get_children():
		if c != _walls_baked:
			c.queue_free()
	_wall_entries.clear()
	_door_boxes.clear()
	_torch_omni_entries = _torch_omni_entries.filter(func(e): return e.owner == "thing")  # (the fires keep theirs: _sync_things)

	var shade = mv._shade if is_instance_valid(mv._shade) and mv._shade.visible else null
	if eff_style != "off":
		var full_h := WALL_H_LOW if eff_style == "low" else (WALL_H_FPS if is_fps else WALL_H_FULL)
		var room_tex_map := _build_room_tex_map(rec)
		for k in walls.size():
			var w = walls[k]
			if not (w is Dictionary):
				continue
			var kind := str(w.get("k", "wall"))
			for sp_item in spans_per_wall[k]:
				var a: Vector2 = sp_item[0]
				var b: Vector2 = sp_item[1]
				var vis: float = float(sp_item[2])
				var len_sq := a.distance_to(b)
				if len_sq < 0.06 or vis <= 0.01:
					continue
				var mid := (a + b) * 0.5
				var dir2 := (b - a) / len_sq
				var ang := -atan2(dir2.y, dir2.x)
				var nrm := dir2.orthogonal()
				var pos_z_2d := Vector2(-dir2.y, dir2.x)
				var faces := _resolve_wall_faces(rec, w, a, b, pos_z_2d, vis, room_tex_map, dm, shade)
				var look0: Array = faces[0]
				var wall_tex_obj: Texture2D = look0[1]
				var tint: Color = look0[2]

				var seg_root := Node3D.new()
				seg_root.position = Vector3(mid.x, 0.0, mid.y)
				seg_root.rotation.y = ang
				_walls_root.add_child(seg_root)

				if kind == "door":
					var is_open: bool = w.get("open", false) == true
					var door_look := _resolve_door_look(rec, w)
					if not dm and Walls.secret_shut(w, Walls.door_tex(rec)):
						# Closed secret door on a player's screen looks like an unbroken wall matching each room's face!
						var sbuilt := _build_stone_wall_segment(seg_root, len_sq, full_h, faces)
						_wall_entries.append({"idx": k, "a": a, "b": b, "node": seg_root, "scale_node": sbuilt.holder, "mid": mid, "nrm": nrm, "kind": "wall", "full_h": full_h, "cur_h": full_h, "slabs": sbuilt.slabs, "caps": sbuilt.caps, "faces": faces})
					else:
						var show_lock: bool = Walls.locked(w) if dm else (DoorCard.looks(mv, w, me_mid) in ["locked", "mine"])
						_build_door_segment(seg_root, len_sq, full_h, tint, wall_tex_obj, door_look, is_open, show_lock, dm, vis, full_h)
						_door_boxes.append({"idx": k, "a": a, "b": b, "mid": mid, "h": maxf(0.48, full_h)})
						_wall_entries.append({"idx": k, "a": a, "b": b, "node": seg_root, "scale_node": seg_root, "mid": mid, "nrm": nrm, "kind": kind, "full_h": full_h, "cur_h": full_h, "len_sq": len_sq, "tint": tint, "wall_tex_obj": wall_tex_obj, "door_look": door_look, "is_open": is_open, "show_lock": show_lock, "dm": dm, "vis": vis, "door_box_idx": _door_boxes.size() - 1})
				elif kind == "window":
					_build_window_segment(seg_root, len_sq, full_h, tint, wall_tex_obj)
					_wall_entries.append({"idx": k, "a": a, "b": b, "node": seg_root, "scale_node": seg_root, "mid": mid, "nrm": nrm, "kind": kind, "full_h": full_h, "cur_h": full_h, "len_sq": len_sq, "tint": tint, "wall_tex_obj": wall_tex_obj})
				else:
					var built := _build_stone_wall_segment(seg_root, len_sq, full_h, faces)
					_wall_entries.append({"idx": k, "a": a, "b": b, "node": seg_root, "scale_node": built.holder, "mid": mid, "nrm": nrm, "kind": kind, "full_h": full_h, "cur_h": full_h, "slabs": built.slabs, "caps": built.caps, "faces": faces})
	else:
		# Even with 3D walls set to "Off", still draw subtle floor doorway frames and keep doors tappable!
		for k in walls.size():
			var w = walls[k]
			if w is Dictionary and str(w.get("k", "")) == "door" and not (spans_per_wall[k] as Array).is_empty():
				var is_open_off: bool = w.get("open", false) == true
				if _resolve_door_look(rec, w) == "secret" and not is_open_off and not dm:
					continue
				var a := Walls.a_of(w)
				var b := Walls.b_of(w)
				if a.distance_to(b) >= 0.1:
					var mid := (a + b) * 0.5
					var seg_root := Node3D.new()
					seg_root.position = Vector3(mid.x, 0.0, mid.y)
					seg_root.rotation.y = -atan2(b.y - a.y, b.x - a.x)
					_walls_root.add_child(seg_root)
					_build_door_threshold(seg_root, a.distance_to(b), is_open_off)
					_door_boxes.append({"idx": k, "a": a, "b": b, "mid": mid, "h": 0.28})

	# Placed floor lights (braziers / torches / candles from Walls.lights_of).
	var day := Walls.place(rec) == "day"
	for l in lights:
		if not (l is Dictionary and l.get("at") is Array) or str(l.get("on", "")) != "":  # (one on what somebody has: at their token)
			continue
		var at2 := Vector2(float(l.at[0]), float(l.at[1]))
		if not dm and shade != null and not shade.knows(at2):
			continue
		var holder := _build_torch_node(not day, float(Walls.LIGHTS.get(str(l.get("k", "torch")), [20, 40])[1]) / maxf(5.0, float(MP.feet(rec))))
		holder.position = Vector3(at2.x, 0.0, at2.y)
		_walls_root.add_child(holder)
		var omni := holder.get_node_or_null("TorchOmni") as OmniLight3D
		if omni != null:
			_torch_omni_entries.append({"omni": omni, "pos": at2, "owner": "wall"})

# The furniture (core/things.gd): a model each, as bright as that player sees it, with its flame while it burns.
const THINGS_MANY := 2  # this many alike in a block are drawn as one
const THINGS_BLOCK := 8.0  # squares: what of a wood the camera doesn't look at is still left out
func _sync_things(rec: Dictionary) -> void:
	var shade = mv._shade if is_instance_valid(mv._shade) and mv._shade.visible else null
	var list := Things.good(rec)
	var looks := list.map(func(x): return shade.look_at_thing(x) if shade != null else "clear")
	var day := Walls.place(rec) == "day"
	var picked := Furnish.picked(mv)  # the DM's tapped one: a ring round it
	var sig := [list.hash(), looks, day, MP.feet(rec), picked, _thin]
	if sig == _things_sig:
		return
	_things_sig = sig
	for c in _things_root.get_children():
		_things_root.remove_child(c)
		c.queue_free()
	_torch_omni_entries = _torch_omni_entries.filter(func(e): return e.owner != "thing")
	# Many of a kind that look the same (a wood; the user's idea, 2026-12-27: "if many trees are placed, they become a
	# combined mesh?") are drawn as one, a block of the map at a time. Each stays its own piece to tap, move and take away.
	var many := {}
	for i in list.size():
		if looks[i] != "" and not Things.ALL[list[i].k].has("fire") and not _thin.has(str(list[i].id)) and (picked == "" or str(list[i].id) != picked):
			var block := [Things.art(list[i]), looks[i], (Things.at_of(list[i]) / THINGS_BLOCK).floor()]
			if not many.has(block):
				many[block] = []
			many[block].append(i)
	var grouped := {}
	for block in many:
		if many[block].size() >= THINGS_MANY:
			_things_root.add_child(MapThings.models(many[block].map(func(i): return list[i]), block[1], not _is_mobile()))
			for i in many[block]:
				grouped[i] = true
	for i in list.size():
		if looks[i] == "" or grouped.has(i):
			continue
		var x: Dictionary = list[i]
		var n := MapThings.model(x, looks[i], not _is_mobile(), _thin.has(str(x.id)))
		_things_root.add_child(n)
		if picked != "" and str(x.id) == picked:
			var ring := _thing_ring(Things.takes(x).length() / 2.0)
			ring.scale /= Things.big(x)  # (n has its size already: the ring stays as thin)
			n.add_child(ring)
		if not Things.burns(x) or looks[i] == "memo":
			continue
		var f: Array = Things.ALL[x.k].fire
		if not Things.ALL[x.k].get("own", false):
			var fire := _build_fire(0.7 if x.k == "fireplace" else 1.0)
			fire.position = Vector3(f[0], f[1], f[2])
			n.add_child(fire)
		if not day:
			var omni := _torch_omni(float(Walls.LIGHTS[Things.light_of(str(x.k))][1]) / maxf(5.0, float(MP.feet(rec))))
			omni.position = Vector3(f[0], float(f[1]) + 0.5, float(f[2]) + 0.3)
			omni.scale /= Things.big(x)  # (it lights as far at any size)
			n.add_child(omni)
			_torch_omni_entries.append({"omni": omni, "pos": Things.at_of(x), "owner": "thing"})

# The tall pieces (a tree) that stand between the camera and a token on this screen: thin, with a window in them where it is
# (ui/fx/map_things.gd). One this player can't see has no figure here, so nothing thins for it.
var _thin := {}  # their ids
const THING_TALL := 1.3

func _thin_things() -> void:
	var now := {}
	var hidden := []  # those tokens: where the window goes, and how big
	var rec: Dictionary = mv.current()
	var tall := Things.good(rec).filter(func(x): return MapThings.top(x) >= THING_TALL)
	if not tall.is_empty() and view_mode != "fps" and is_instance_valid(_cam):
		tall = tall.map(func(x):
			var s := Things.takes(x) / 2.0
			return [str(x.id), Things.at_of(x), minf(s.x, s.y) + 0.15, MapThings.top(x)])
		var eye := _cam.global_position
		var toks: Array = mv._tokens()
		for k in _token_nodes:
			var root := _token_nodes[k].get("root") as Node3D
			if not is_instance_valid(root) or root.is_queued_for_deletion() or eye.y < 1.0:
				continue
			# The line from its middle to the eye, where that is between knee height and the tree's top.
			var a := Vector2(root.position.x, root.position.z)
			var way := (Vector2(eye.x, eye.z) - a) / (eye.y - 0.4)
			var behind := false
			for x in tall:
				var near := Geometry2D.get_closest_point_to_segment(x[1], a + way * 0.2, a + way * (minf(x[3], eye.y) - 0.4))
				if near.distance_to(x[1]) < x[2]:
					now[x[0]] = true
					behind = true
			if behind:
				var i := int(_token_nodes[k].get("idx", -1))
				var sp: int = mv._span(toks[i]) if i >= 0 and i < toks.size() else 1
				hidden.append(Vector4(a.x, 0.55 * sp, a.y, 0.95 * sp))
	MapThings.through(hidden)
	if now != _thin:
		_thin = now
		_sync_things(rec)

func _thing_ring(r: float) -> MeshInstance3D:
	var ring := MeshInstance3D.new()
	ring.name = "Ring"
	var m := TorusMesh.new()
	m.inner_radius = r
	m.outer_radius = r + 0.09
	m.rings = 40
	m.ring_segments = 6
	ring.mesh = m
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = mv.t.accent
	ring.material_override = mat
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring.position.y = 0.05
	return ring

# A campfire's flame: two cones, the hot one in front.
static func _build_fire(s: float) -> Node3D:
	var n := Node3D.new()
	n.name = "Fire"
	for f in [[0.20, 0.62, Color(1.0, 0.45, 0.10), 0.0], [0.13, 0.42, Color(1.0, 0.80, 0.28), 0.06]]:
		var cone := CylinderMesh.new()
		cone.top_radius = 0.0
		cone.bottom_radius = f[0] * s
		cone.height = f[1] * s
		cone.radial_segments = 12
		cone.rings = 1
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = f[2]
		var mi := MeshInstance3D.new()
		mi.mesh = cone
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.position = Vector3(0, f[1] * s * 0.5 - 0.1, f[3])
		n.add_child(mi)
	return n

static func _torch_omni(range_sq: float) -> OmniLight3D:
	var mob := _is_mobile()
	var omni := OmniLight3D.new()
	omni.name = "TorchOmni"
	omni.light_color = Color(1.0, 0.72, 0.36)
	omni.light_energy = 0.95
	omni.omni_range = clampf(range_sq * 0.85, 2.5, 11.0 if mob else 14.0)
	omni.omni_attenuation = 1.35 if mob else 1.0
	omni.shadow_enabled = false
	return omni

static func _get_shared_wall_mat(tex: Texture2D, tint: Color, h_for_uv: float, rough: float) -> StandardMaterial3D:
	var use_tex := tex if tex != null else Textures3D.wall_tex("stone")
	var key := "%d|%d|%d|%d" % [use_tex.get_rid().get_id(), tint.to_rgba32(), roundi(h_for_uv * 200.0), roundi(rough * 100.0)]
	if _wall_mat_cache.has(key):
		return _wall_mat_cache[key]
	if _wall_mat_cache.size() > 256:
		_wall_mat_cache.clear()
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = use_tex
	mat.albedo_color = tint
	mat.uv1_triplanar = true
	mat.uv1_scale = Vector3(0.58, 0.65, 0.58)
	mat.uv1_offset = Vector3(0.0, h_for_uv * 0.5 * 0.65, 0.0)
	mat.roughness = rough
	_wall_mat_cache[key] = mat
	return mat

func _build_stone_wall_segment(parent: Node3D, len_sq: float, h: float, faces: Array) -> Dictionary:
	var scale_holder := Node3D.new()
	parent.add_child(scale_holder)

	var mob := _is_mobile()
	var thick := 0.22
	var cap_thick := thick + 0.05
	var two_sided := faces.size() >= 2
	var slabs: Array = []
	var caps: Array = []
	var count := 2 if two_sided else 1
	for i in count:
		var face: Array = faces[i]
		var ftex: Texture2D = face[1]
		var ftint: Color = face[2]
		var use_tex := ftex if ftex != null else Textures3D.wall_tex("stone")
		var sgn_z := (1.0 if i == 0 else -1.0) if two_sided else 0.0
		var slab_t := (thick * 0.5 - 0.001) if two_sided else thick
		var z_off := sgn_z * (thick * 0.25 + 0.0005)
		var bm := BoxMesh.new()
		bm.size = Vector3(len_sq + 0.12, h, slab_t)
		var mat := _get_shared_wall_mat(use_tex, ftint, h, 0.88)
		var mi := MeshInstance3D.new()
		mi.mesh = bm
		mi.material_override = mat
		mi.position = Vector3(0.0, h * 0.5, z_off)
		if mob:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		scale_holder.add_child(mi)
		slabs.append({"mi": mi, "bm": bm, "mat": mat, "tex": use_tex, "tint": ftint, "tex_id": str(face[0])})

		var cap_t := (cap_thick * 0.5 - 0.001) if two_sided else cap_thick
		var cap_z := sgn_z * (cap_thick * 0.25 + 0.0005)
		var cap_bm := BoxMesh.new()
		cap_bm.size = Vector3(len_sq + 0.15, 0.06, cap_t)
		var cap_mat := _get_shared_wall_mat(use_tex, ftint.darkened(0.08), 0.0, 0.78)
		var cap := MeshInstance3D.new()
		cap.mesh = cap_bm
		cap.material_override = cap_mat
		cap.position = Vector3(0.0, h + 0.02, cap_z)
		if mob:
			cap.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		scale_holder.add_child(cap)
		caps.append({"mi": cap})
	return {"holder": scale_holder, "slabs": slabs, "caps": caps}

func _build_door_threshold(parent: Node3D, len_sq: float, is_open: bool) -> void:
	var gold: Color = Color(mv.t.accent, 0.85 if not is_open else 0.48)
	var tm := BoxMesh.new()
	tm.size = Vector3(maxf(0.2, len_sq - 0.08), 0.022, 0.32)
	var tmat := StandardMaterial3D.new()
	tmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	tmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	tmat.albedo_color = Color(gold, 0.22 if not is_open else 0.10)
	var tmi := MeshInstance3D.new()
	tmi.mesh = tm
	tmi.material_override = tmat
	tmi.position.y = 0.015
	parent.add_child(tmi)

	for sgn in [-1.0, 1.0]:
		var em := BoxMesh.new()
		em.size = Vector3(maxf(0.2, len_sq - 0.06), 0.026, 0.03)
		var emat := StandardMaterial3D.new()
		emat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		emat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		emat.albedo_color = gold
		var emi := MeshInstance3D.new()
		emi.mesh = em
		emi.material_override = emat
		emi.position = Vector3(0.0, 0.018, sgn * 0.16)
		parent.add_child(emi)

func _build_door_segment(parent: Node3D, len_sq: float, h: float, wall_tint: Color, wall_tex_obj: Texture2D, door_look: String, is_open: bool, show_lock: bool, dm: bool, vis: float = 1.0, full_h: float = -1.0) -> void:
	_build_door_threshold(parent, len_sq, is_open)
	var jamb_w := minf(0.14, len_sq * 0.18)
	var leaf_w := maxf(0.22, len_sq - jamb_w * 2.0)
	var ref_h := full_h if full_h > 0.0 else h
	var full_door_h := minf(ref_h * 0.90, 1.74 if (view_mode == "fps" or len_sq >= 1.75) else 1.28)
	var door_h := minf(h * 0.90, full_door_h)
	var v_ratio := clampf(door_h / maxf(0.1, full_door_h), 0.1, 1.0)

	var frame_mat := StandardMaterial3D.new()
	frame_mat.albedo_texture = wall_tex_obj if wall_tex_obj != null else Textures3D.wall_tex("stone")
	frame_mat.albedo_color = wall_tint.darkened(0.16)
	frame_mat.uv1_triplanar = true
	frame_mat.uv1_scale = Vector3(0.58, 0.65, 0.58)
	frame_mat.uv1_offset = Vector3(0.0, h * 0.5 * 0.65, 0.0)
	frame_mat.roughness = 0.82
	for sgn in [-1.0, 1.0]:
		var jm := BoxMesh.new()
		jm.size = Vector3(jamb_w, h, 0.26)
		var jmi := MeshInstance3D.new()
		jmi.mesh = jm
		jmi.material_override = frame_mat
		jmi.position = Vector3(sgn * (len_sq * 0.5 - jamb_w * 0.5), h * 0.5, 0.0)
		parent.add_child(jmi)

	if h > door_h + 0.05:
		var lm := BoxMesh.new()
		lm.size = Vector3(len_sq, h - door_h, 0.24)
		var lmi := MeshInstance3D.new()
		lmi.mesh = lm
		lmi.material_override = frame_mat
		lmi.position = Vector3(0.0, door_h + (h - door_h) * 0.5, 0.0)
		parent.add_child(lmi)

	# Hinged 3D door leaf that swings open to 82 degrees!
	var hinge := Node3D.new()
	hinge.position = Vector3(-leaf_w * 0.5, 0.0, 0.0)
	hinge.rotation.y = deg_to_rad(-82.0) if is_open else 0.0
	parent.add_child(hinge)

	# The leaf's picture goes on a flat quad on each side (the user's test, 2026-12-18: on a BoxMesh
	# each face got a sixth of the picture, so planks looked too wide and the grate showed only part
	# of its bars). Each side shows the whole door picture, repeated once per ~0.8 square of width
	# (a 2-square door reads as a double door instead of one stretched leaf); a lowered (cutaway)
	# door shows the picture's bottom part, unsquashed. The grate is one see-through quad.
	var leaf_mat := StandardMaterial3D.new()
	leaf_mat.albedo_texture = Textures3D.door_tex(door_look)
	var lcol := Color.WHITE if not show_lock else Color(0.88, 0.84, 0.82)
	if door_look == "secret":
		lcol = wall_tint
	if vis < 0.99:
		lcol = lcol.darkened(0.28)
	leaf_mat.albedo_color = lcol
	var u_rep := maxf(1.0, roundf(leaf_w / 0.8))
	leaf_mat.uv1_scale = Vector3(u_rep, v_ratio, 1.0)
	leaf_mat.uv1_offset = Vector3(0.0, 1.0 - v_ratio, 0.0)
	leaf_mat.texture_repeat = true
	var is_grate := door_look == "grate"
	if is_grate:
		leaf_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		leaf_mat.alpha_scissor_threshold = 0.45
		leaf_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	leaf_mat.metallic = 0.46 if door_look in ["iron", "grate"] else 0.06
	leaf_mat.roughness = 0.48 if door_look in ["iron", "grate"] else 0.78
	var leaf_t := 0.10
	var face_q := QuadMesh.new()
	face_q.size = Vector2(leaf_w, door_h)
	var faces: Array = [0.0] if is_grate else [1.0, -1.0]
	for fz in faces:
		var face := MeshInstance3D.new()
		face.name = "DoorFaceFront" if float(fz) >= 0.0 else "DoorFaceBack"
		face.mesh = face_q
		face.material_override = leaf_mat
		face.position = Vector3(leaf_w * 0.5, door_h * 0.5, float(fz) * (leaf_t * 0.5 + 0.002))
		if float(fz) < 0.0:
			face.rotation.y = PI  # the back faces the other room
		hinge.add_child(face)
	if not is_grate:
		# The leaf's thickness: a plain edge box behind the two pictures, in the door's own colour.
		var edge_box := BoxMesh.new()
		edge_box.size = Vector3(leaf_w, door_h, leaf_t)
		var edge_mat := StandardMaterial3D.new()
		edge_mat.albedo_color = (Textures3D.door_mid_color(door_look) * lcol).darkened(0.25)
		edge_mat.roughness = leaf_mat.roughness
		edge_mat.metallic = leaf_mat.metallic
		var edge := MeshInstance3D.new()
		edge.name = "DoorEdge"
		edge.mesh = edge_box
		edge.material_override = edge_mat
		edge.position = Vector3(leaf_w * 0.5, door_h * 0.5, 0.0)
		hinge.add_child(edge)

	# Iron straps on Oak & Iron Vault doors + handle knob.
	if door_look in ["oak", "iron"]:
		var iron_mat := StandardMaterial3D.new()
		iron_mat.albedo_color = Color(0.22, 0.23, 0.26)
		iron_mat.metallic = 0.55
		iron_mat.roughness = 0.45
		var straps := [0.34] if v_ratio < 0.55 else [0.24, 0.76]
		for yf in straps:
			var sm := BoxMesh.new()
			sm.size = Vector3(leaf_w * 0.92, 0.05, 0.125)
			var smi := MeshInstance3D.new()
			smi.mesh = sm
			smi.material_override = iron_mat
			smi.position = Vector3(leaf_w * 0.5, door_h * float(yf), 0.0)
			hinge.add_child(smi)

	var knob_col := Color(0.92, 0.28, 0.24) if show_lock else (Color(0.42, 0.78, 1.0) if dm else Color(0.88, 0.72, 0.30))
	var km := SphereMesh.new()
	km.radius = 0.075 if dm else 0.058
	km.height = km.radius * 2.0
	km.radial_segments = 10  # a 6 cm knob: 64 x 32 sides were 2,000 points each
	km.rings = 5
	var kmat := StandardMaterial3D.new()
	kmat.albedo_color = knob_col
	kmat.emission_enabled = true
	kmat.emission = knob_col * (0.45 if show_lock else 0.22)
	kmat.metallic = 0.5
	kmat.roughness = 0.32
	for sgn_z in [-1.0, 1.0]:
		var kmi := MeshInstance3D.new()
		kmi.mesh = km
		kmi.material_override = kmat
		kmi.position = Vector3(leaf_w * 0.82, door_h * 0.48, float(sgn_z) * 0.075)
		hinge.add_child(kmi)

func _build_window_segment(parent: Node3D, len_sq: float, h: float, tint: Color, tex_override: Texture2D = null) -> void:
	var sill_h := minf(0.42, h * 0.36)
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = tex_override if tex_override != null else Textures3D.wall_tex("stone")
	mat.albedo_color = tint
	mat.uv1_triplanar = true
	mat.uv1_scale = Vector3(0.58, 0.65, 0.58)
	mat.uv1_offset = Vector3(0.0, sill_h * 0.5 * 0.65, 0.0)
	mat.roughness = 0.86
	var sill_bm := BoxMesh.new()
	sill_bm.size = Vector3(len_sq + 0.08, sill_h, 0.22)
	var sill := MeshInstance3D.new()
	sill.mesh = sill_bm
	sill.material_override = mat
	sill.position.y = sill_h * 0.5
	parent.add_child(sill)

	if h > 0.65:
		var top_h := h * 0.22
		var lintel_bm := BoxMesh.new()
		lintel_bm.size = Vector3(len_sq + 0.10, top_h, 0.22)
		var lintel := MeshInstance3D.new()
		lintel.mesh = lintel_bm
		lintel.material_override = mat
		lintel.position.y = h - top_h * 0.5
		parent.add_child(lintel)

		var bar_mat := StandardMaterial3D.new()
		bar_mat.albedo_color = Color(0.32, 0.36, 0.42)
		bar_mat.metallic = 0.65
		bar_mat.roughness = 0.38
		var bar_h := maxf(0.1, h - sill_h - top_h)
		var n_bars := maxi(2, int(round(len_sq * 3.0)))
		for i in n_bars:
			var fx := -len_sq * 0.36 + (len_sq * 0.72) * (float(i) / maxf(1.0, float(n_bars - 1)))
			var cm := CylinderMesh.new()
			cm.top_radius = 0.022
			cm.bottom_radius = 0.022
			cm.height = bar_h
			cm.radial_segments = 8  # a 2 cm bar (64 sides were 600 points each)
			cm.rings = 1
			var cmi := MeshInstance3D.new()
			cmi.mesh = cm
			cmi.material_override = bar_mat
			cmi.position = Vector3(fx, sill_h + bar_h * 0.5, 0.0)
			parent.add_child(cmi)

func _build_torch_node(lit: bool, range_sq: float) -> Node3D:
	var mob := _is_mobile()
	var n := Node3D.new()
	var base_m := CylinderMesh.new()
	base_m.top_radius = 0.08
	base_m.bottom_radius = 0.12
	base_m.height = 0.28
	base_m.radial_segments = 12 if mob else 24
	var bmat := StandardMaterial3D.new()
	bmat.albedo_color = Color(0.24, 0.22, 0.20)
	bmat.metallic = 0.45
	bmat.roughness = 0.6
	var bmi := MeshInstance3D.new()
	bmi.mesh = base_m
	bmi.material_override = bmat
	bmi.position.y = 0.14
	if mob:
		bmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.add_child(bmi)

	if lit:
		var fm := SphereMesh.new()
		fm.radius = 0.085
		fm.height = 0.22
		fm.radial_segments = 10 if mob else 20
		fm.rings = 6 if mob else 12
		var fmat := StandardMaterial3D.new()
		fmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		fmat.albedo_color = Color(1.0, 0.78, 0.30)
		var fmi := MeshInstance3D.new()
		fmi.mesh = fm
		fmi.material_override = fmat
		fmi.position.y = 0.34
		fmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		n.add_child(fmi)

		var omni := _torch_omni(range_sq)
		omni.position.y = 0.55
		n.add_child(omni)
	return n

# Caps active OmniLight3D nodes in gl_compatibility (OpenGL ES 3 renders an extra additive mesh pass
# per overlapping light!). Nearest 3 lights to cam_focus stay active on mobile (8 on desktop), while
# every torch's glowing flame sphere and MapShade's floor light pools remain 100% visible everywhere.
func _update_active_torch_lights() -> void:
	var all_lights: Array = []
	for item in _torch_omni_entries:
		var om := item.get("omni") as OmniLight3D
		if is_instance_valid(om):
			all_lights.append([om, item.get("pos") as Vector2])
	for k in _token_nodes.keys():
		var td: Dictionary = _token_nodes[k]
		var tom := td.get("torch_omni") as OmniLight3D
		var trn := td.get("root") as Node3D
		if is_instance_valid(tom) and is_instance_valid(trn):
			all_lights.append([tom, Vector2(trn.position.x, trn.position.z)])
	var budget := MAX_MOBILE_TORCH_LIGHTS if _is_mobile() else MAX_DESKTOP_TORCH_LIGHTS
	if all_lights.size() <= budget:
		for pair in all_lights:
			(pair[0] as OmniLight3D).visible = true
		return
	var focus2 := Vector2(cam_focus.x, cam_focus.z)
	all_lights.sort_custom(func(a, b): return (a[1] as Vector2).distance_squared_to(focus2) < (b[1] as Vector2).distance_squared_to(focus2))
	for idx in all_lights.size():
		(all_lights[idx][0] as OmniLight3D).visible = (idx < budget)

func _apply_wall_entry_height(e: Dictionary, target_h: float) -> void:
	var prev_h := float(e.get("cur_h", e.get("full_h", target_h)))
	if absf(prev_h - target_h) <= 0.005:
		return
	e["cur_h"] = target_h
	_bake_dirty = true
	_bake_parts[_bake_part(e)] = true
	if e.has("slabs"):
		var slabs: Array = e.slabs
		for s in slabs:
			var sd: Dictionary = s
			var mi := sd.get("mi") as MeshInstance3D
			var bm := sd.get("bm") as BoxMesh
			if is_instance_valid(mi) and bm != null:
				# A box for each height it has been, kept and swapped in, not the one resized (a new mesh
				# each time a wall crossed the cut while the view turned: game night 2026-12-18).
				var hk := roundi(target_h * 1000.0)
				if not (sd.get("boxes") is Dictionary):
					sd["boxes"] = {roundi(prev_h * 1000.0): bm}
				var box = sd.boxes.get(hk)
				if box == null:
					box = BoxMesh.new()
					box.size = Vector3(bm.size.x, target_h, bm.size.z)
					sd.boxes[hk] = box
				mi.mesh = box
				sd["bm"] = box
				mi.position.y = target_h * 0.5
				var new_mat := _get_shared_wall_mat(sd.get("tex") as Texture2D, sd.get("tint", Color.WHITE) as Color, target_h, 0.88)
				mi.material_override = new_mat
				sd["mat"] = new_mat
		var caps: Array = e.get("caps", [])
		for c in caps:
			var cd: Dictionary = c
			var cmi := cd.get("mi") as MeshInstance3D
			if is_instance_valid(cmi):
				cmi.position.y = target_h + 0.02
		return
	var seg_node := e.get("node") as Node3D
	if not is_instance_valid(seg_node):
		return
	var kind := str(e.get("kind", ""))
	if kind != "window" and kind != "door":
		return
	# A door or a window: each height it has been built at is kept, and only shown or hidden as the
	# view turns. It was freed and built again, new materials and all, every time it crossed the cut.
	var looks: Dictionary = e.get("looks", {}) if e.get("looks") is Dictionary else {}
	if looks.is_empty():
		# The first change: what was built becomes its look at the height it was.
		var was := Node3D.new()
		for c in seg_node.get_children():
			c.reparent(was, false)
		seg_node.add_child(was)
		looks[roundi(prev_h * 1000.0)] = was
		e["looks"] = looks
	var hk := roundi(target_h * 1000.0)
	if not looks.has(hk):
		var holder := Node3D.new()
		seg_node.add_child(holder)
		if kind == "window":
			_build_window_segment(holder, float(e.get("len_sq", 1.0)), target_h, e.get("tint", Color.WHITE) as Color, e.get("wall_tex_obj") as Texture2D)
		else:
			_build_door_segment(holder, float(e.get("len_sq", 1.0)), target_h, e.get("tint", Color.WHITE) as Color, e.get("wall_tex_obj") as Texture2D,
				str(e.get("door_look", "oak")), e.get("is_open", false) == true, e.get("show_lock", false) == true,
				e.get("dm", false) == true, float(e.get("vis", 1.0)), float(e.get("full_h", target_h)))
		looks[hk] = holder
	for k in looks:
		(looks[k] as Node3D).visible = k == hk
	if kind == "door":
		var db_idx := int(e.get("door_box_idx", -1))
		if db_idx >= 0 and db_idx < _door_boxes.size():
			_door_boxes[db_idx]["h"] = maxf(0.48, target_h)

func _update_cutaway_walls() -> void:
	if _wall_entries.is_empty():
		return
	var eff_style := "full" if view_mode == "fps" and wall_style != "off" else wall_style
	if eff_style != "cutaway":
		for e in _wall_entries:
			_apply_wall_entry_height(e, float(e.get("full_h", WALL_H_FULL)))
		return
	# Lower walls situated on the camera-facing side of the focus point without vertical scale squash!
	var focus2 := Vector2(cam_focus.x, cam_focus.z)
	var cam_dir := Vector2(sin(cam_yaw), cos(cam_yaw))  # from focus toward camera
	for e in _wall_entries:
		var rel: Vector2 = e.mid - focus2
		var toward_cam := rel.dot(cam_dir)
		var facing := absf((e.nrm as Vector2).dot(cam_dir))
		# Walls in front of the focus that run across the camera's line of sight drop to curb height.
		var cut := toward_cam > 0.35 and facing > 0.32
		var full_h := float(e.get("full_h", WALL_H_FULL))
		var target_h := minf(WALL_H_LOW, full_h) if cut else full_h
		_apply_wall_entry_height(e, target_h)

# ---------- The walls as a few meshes ----------
# Every piece of a wall, door or window is a mesh of its own (a door is about 12), and each was a draw
# call every frame: the game-night map's 40 walls took about 170, and on Christmas (a Mali-G57) a frame
# of 500 draws took about 33 ms. The pieces stay as they are (the cutaway, the doors' looks and the
# checks use them) but out of the camera's sight (layers 0); their meshes are merged by look into one
# mesh, drawn once per look. Each piece's texture placement (the walls' triplanar mapping, a door's
# repeat) is written into the merged mesh's UVs, and its colour into its vertex colours, so it looks
# the same. Merged again when a piece
# changes: the walls rebuilt, or a wall crossing the cut as the view turns. See-through pieces (the
# doorways' gold lines) are left as they are: merged, they'd lose their sorting.
# The part of the map a wall is in: up to 3 x 3 parts, each merged on its own, so a wall crossing
# the cut as the view turns merges only its part again (all of them: 3 ms a time on the laptop).
func _bake_part(e: Dictionary) -> String:
	var m: Vector2 = e.get("mid", Vector2.ZERO)
	return "%d,%d" % [floori(m.x / _bake_span), floori(m.y / _bake_span)]

func _bake_walls() -> void:
	var t0 := Time.get_ticks_usec()
	_bake_dirty = false
	if bake_off:
		return
	bake_runs += 1
	if not is_instance_valid(_walls_root):
		return
	if not is_instance_valid(_walls_baked):
		_walls_baked = Node3D.new()
		_walls_baked.name = "WallsBaked"
		_walls_root.add_child(_walls_baked)
		_bake_parts = {"all": true}
	var every := _bake_parts.has("all")
	var by_part := {}  # part -> its entries
	for e in _wall_entries:
		var pk := _bake_part(e)
		if every or _bake_parts.has(pk):
			if not by_part.has(pk):
				by_part[pk] = []
			by_part[pk].append(e)
	_bake_parts = {}
	if every:
		var keep := by_part.keys().map(func(k): return str(k).replace(",", "_"))
		for c in _walls_baked.get_children():
			if not (str(c.name) in keep):
				_walls_baked.remove_child(c)
				c.queue_free()
	var inv := _walls_root.global_transform.affine_inverse()
	for pk in by_part:
		var mi_part := _walls_baked.get_node_or_null(pk.replace(",", "_")) as MeshInstance3D
		if mi_part == null:
			mi_part = MeshInstance3D.new()
			mi_part.name = pk.replace(",", "_")
			_walls_baked.add_child(mi_part)
		mi_part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if _is_mobile() else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		mi_part.mesh = _bake_entries(by_part[pk], inv)
	bake_us += Time.get_ticks_usec() - t0

# These entries' shown pieces merged into one mesh, a surface per look (null for none); each piece
# merged is kept out of the camera's sight (layers 0), one that can't be merged is shown as it was.
func _bake_entries(entries: Array, inv: Transform3D) -> ArrayMesh:
	var groups := {}  # look -> [its twin, [each piece's arrays]]
	var order := []
	for e in entries:
		var nd = e.get("node")
		if not is_instance_valid(nd):
			continue
		for n in (nd as Node).find_children("*", "MeshInstance3D", true, false):
			var mi := n as MeshInstance3D
			if not _shown_in_walls(mi):
				continue
			var mat: Material = mi.material_override
			if mat == null and mi.mesh != null and mi.mesh.get_surface_count() == 1:
				mat = mi.mesh.surface_get_material(0)
			var twin := _flat_twin(mat)
			if twin == null or mi.mesh == null or mi.mesh.get_surface_count() != 1 or mi.transparency > 0.0:
				if mi.has_meta("cc_baked"):
					mi.layers = int(mi.get_meta("cc_baked"))
					mi.remove_meta("cc_baked")
				continue
			var look: String = twin.get_meta("cc_look")
			if not groups.has(look):
				groups[look] = [twin, []]
				order.append(look)
			(groups[look][1] as Array).append(_piece_arrays(mi, mat as BaseMaterial3D, inv * mi.global_transform))
			if not mi.has_meta("cc_baked"):
				mi.set_meta("cc_baked", mi.layers)
			mi.layers = 0
	if order.is_empty():
		return null
	var am := ArrayMesh.new()
	for look in order:
		var pv := PackedVector3Array()
		var pn := PackedVector3Array()
		var pu := PackedVector2Array()
		var pc := PackedColorArray()
		for a in groups[look][1]:
			pv.append_array(a[0])
			pn.append_array(a[1])
			pu.append_array(a[2])
			pc.append_array(a[3])
		var arrs := []
		arrs.resize(Mesh.ARRAY_MAX)
		arrs[Mesh.ARRAY_VERTEX] = pv
		arrs[Mesh.ARRAY_NORMAL] = pn
		arrs[Mesh.ARRAY_TEX_UV] = pu
		arrs[Mesh.ARRAY_COLOR] = pc
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrs)
		am.surface_set_material(am.get_surface_count() - 1, groups[look][0])
	return am

# One piece's triangles in the walls' space, ready to merge: [points, normals, UVs, colours], kept on
# the piece until its mesh, material or place changes (a wall crossing the cut swaps its box).
static func _piece_arrays(mi: MeshInstance3D, mat: BaseMaterial3D, xf: Transform3D) -> Array:
	var key := [mi.mesh.get_rid().get_id(), mat.get_instance_id(), xf]
	var kept = mi.get_meta("cc_arr") if mi.has_meta("cc_arr") else null
	if kept is Array and kept[0] == key:
		return kept[1]
	var loc := _piece_local(mi.mesh, mat)
	var out := [xf * (loc[0] as PackedVector3Array), Transform3D(xf.basis.inverse().transposed(), Vector3.ZERO) * (loc[1] as PackedVector3Array), loc[2], loc[3]]
	mi.set_meta("cc_arr", [key, out])
	return out

# Shown, counting every holder up to the walls' root (a door's other heights are hidden holders).
func _shown_in_walls(n: Node) -> bool:
	while n != null and n != _walls_root:
		if n is Node3D and not (n as Node3D).visible:
			return false
		n = n.get_parent()
	return n == _walls_root

# The material's twin that takes its texture placement and its colour from the mesh (no triplanar,
# UV scale 1, offset 0; white, times the mesh's colours), the same one for every material that looks
# the same but for those (every wall's tint is sampled from the map picture, so each was a look of its
# own); null for one that can't be merged (see-through, or a feature these pieces don't use).
static func _flat_twin(mat: Material) -> BaseMaterial3D:
	if not (mat is BaseMaterial3D):
		return null
	if mat.has_meta("cc_flat"):
		var f = mat.get_meta("cc_flat")
		return f if f is BaseMaterial3D else null
	var b := mat as BaseMaterial3D
	var c := b.albedo_color
	if b.transparency in [BaseMaterial3D.TRANSPARENCY_ALPHA, BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS] or b.normal_enabled \
			or b.billboard_mode != BaseMaterial3D.BILLBOARD_DISABLED or b.detail_enabled or b.heightmap_enabled or b.refraction_enabled \
			or b.rim_enabled or b.clearcoat_enabled or b.ao_enabled or b.subsurf_scatter_enabled or b.backlight_enabled \
			or b.proximity_fade_enabled or b.distance_fade_mode != BaseMaterial3D.DISTANCE_FADE_DISABLED or b.grow or b.uv1_world_triplanar \
			or b.vertex_color_use_as_albedo or b.anisotropy_enabled or b.next_pass != null or b.use_point_size or b.fixed_size \
			or c.r > 1.0 or c.g > 1.0 or c.b > 1.0 or c.r < 0.0 or c.g < 0.0 or c.b < 0.0:
		b.set_meta("cc_flat", false)
		return null
	var look := str([b.albedo_texture, b.roughness, b.metallic, b.metallic_specular, b.emission_enabled, b.emission,
		b.emission_energy_multiplier, b.emission_operator, b.transparency, b.alpha_scissor_threshold, b.cull_mode, b.shading_mode, b.texture_repeat,
		b.texture_filter, b.specular_mode, b.diffuse_mode, b.disable_receive_shadows, b.disable_ambient_light, b.disable_fog, b.no_depth_test,
		b.depth_draw_mode, b.blend_mode, b.metallic_texture, b.roughness_texture, b.emission_texture, b.albedo_texture_force_srgb, b.shadow_to_opacity])
	var twin: BaseMaterial3D = _flat_twins.get(look)
	if twin == null:
		if _flat_twins.size() > 256:
			_flat_twins.clear()
		twin = b.duplicate()
		twin.uv1_triplanar = false
		twin.uv1_scale = Vector3.ONE
		twin.uv1_offset = Vector3.ZERO
		twin.albedo_color = Color.WHITE
		twin.vertex_color_use_as_albedo = true
		twin.vertex_color_is_srgb = true  # the colour as the material's own colour is read
		twin.set_meta("cc_look", look)
		_flat_twins[look] = twin
	b.set_meta("cc_flat", twin)
	return twin

# A piece's mesh in its own space as triangles written out (no index), with its material's colour
# in the vertex colours and its texture placement in the UVs, as Godot's own shader places it:
# triplanar (in the mesh's own space) p = vertex * scale + offset, y turned over, each face by its
# normal's axis (z: p.xy, x: -p.z, p.y, y: p.xz; each checked against Godot's own picture); otherwise
# UV * scale + offset.
static func _piece_local(mesh: Mesh, mat: BaseMaterial3D) -> Array:
	var tri := mat.uv1_triplanar
	var sc := mat.uv1_scale
	var off := mat.uv1_offset
	var col := mat.albedo_color
	var key := "%d|%s|%s|%s|%s|%s" % [mesh.get_rid().get_id(), tri, sc, off, col, mesh.get_aabb()]
	if _uv_meshes.has(key):
		return _uv_meshes[key]
	if _uv_meshes.size() > 2048:
		_uv_meshes.clear()
	var arr := mesh.surface_get_arrays(0)
	var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var ns: PackedVector3Array = arr[Mesh.ARRAY_NORMAL] if arr[Mesh.ARRAY_NORMAL] != null else PackedVector3Array()
	var us: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV] if arr[Mesh.ARRAY_TEX_UV] != null else PackedVector2Array()
	ns.resize(vs.size())
	us.resize(vs.size())
	var place := tri or sc != Vector3.ONE or off != Vector3.ZERO
	if place:
		for i in vs.size():
			if tri:
				var p := vs[i] * sc + off
				p.y = -p.y
				var n := ns[i].abs()
				if n.z >= n.x and n.z >= n.y:
					us[i] = Vector2(p.x, p.y)
				elif n.x >= n.y:
					us[i] = Vector2(-p.z, p.y)
				else:
					us[i] = Vector2(p.x, p.z)
			else:
				us[i] = us[i] * Vector2(sc.x, sc.y) + Vector2(off.x, off.y)
	var idx = arr[Mesh.ARRAY_INDEX]
	var v2 := vs
	var n2 := ns
	var u2 := us
	if idx is PackedInt32Array and (idx as PackedInt32Array).size() > 0:
		var ix: PackedInt32Array = idx
		v2 = PackedVector3Array()
		n2 = PackedVector3Array()
		u2 = PackedVector2Array()
		v2.resize(ix.size())
		n2.resize(ix.size())
		u2.resize(ix.size())
		for i in ix.size():
			var j := ix[i]
			v2[i] = vs[j]
			n2[i] = ns[j]
			u2[i] = us[j]
	var cols := PackedColorArray()
	cols.resize(v2.size())
	cols.fill(col)
	var out := [v2, n2, u2, cols]
	_uv_meshes[key] = out
	return out

# ---------- Reachable Squares, Opportunity-Attack Risk & Stepping-Stone Path ----------

func _compute_active_reach(rec: Dictionary, toks: Array) -> Dictionary:
	var net = TableNet.running(get_tree()) if is_inside_tree() else null
	var jp: Dictionary = mv.token_jump_now()
	var i: int = mv._token_index(str(jp.get("id", ""))) if not jp.is_empty() else -1
	var whose := "your token"
	var mt := -1
	var tester_ft := 0
	if i >= 0:
		whose = str(toks[i].get("name", "it"))
	else:
		if net == null:
			return {}
		jp = net.jump_now()
		if jp.is_empty() and not net.is_my_turn():
			mt = mv._turn_monster_index(net)
			var pt = TableNet.play_test(get_tree())
			if pt != null and pt.walk_shown()[1] > 0:
				i = mv._token_index(pt.walk_shown()[0])  # one of the test party the DM plays: her squares
				tester_ft = pt.walk_shown()[1]
				whose = str(toks[i].get("name", "she")) if i >= 0 else whose
			elif mt >= 0:
				i = mt
			elif net.pace_counts() and net.act_block("move") == "":
				i = mv._my_token()
			else:
				return {}
		else:
			i = mv._my_token()
	if i < 0 or i >= toks.size():
		return {}
	var n := 0
	var col := Color(0.72, 0.50, 1.0, 0.28)
	if not jp.is_empty():
		n = int(jp.ft) / maxi(1, MP.feet(rec))
	elif tester_ft > 0:
		n = tester_ft / maxi(1, MP.feet(rec))
		col = Color(0.35, 0.62, 0.98, 0.25)
	elif mt >= 0:
		n = mv.squares_left(toks[mt])
		col = Color(MONSTER_AREA, 0.26)
	else:
		var tu: Dictionary = net.my_turn()
		n = mv.my_feet_left() / maxi(1, MP.feet(rec))
		var fly := str(tu.get("mode", "walk")) == "fly"
		col = Color(0.62, 0.80, 1.0, 0.20) if fly else Color(0.35, 0.62, 0.98, 0.25)
	var tk: Dictionary = toks[i]
	var at := Vector2i(int(tk.get("c", 0)), int(tk.get("r", 0)))
	var label := ""
	if n <= 0:
		if mt >= 0 and not mv.flashing(str(tk.get("id", ""))):
			label = mv.no_move_text(tk)
		return {"idx": i, "at": at, "inside": {}, "col": col, "label": label, "edge": Color(MONSTER_AREA, 0.85), "ink": MONSTER_INK}
	var gr: Dictionary = rec.get("grid", {}) if rec.get("grid") is Dictionary else {}
	var across := int(gr.get("across", 0))
	var down := int(gr.get("down", 0))
	var walls: Array = Walls.of(rec) if jp.is_empty() or jp.get("walk", false) else []
	var nogo: Dictionary = Walls.nogo_of(rec) if mt >= 0 else {}
	var foot: Dictionary = mv.footing(tk) if jp.is_empty() or jp.get("walk", false) else {}  # rough ground, others' squares
	n = mv.walk_budget(tk, n, mt >= 0, jp, tester_ft > 0)
	var can := {}
	var round_any := walls.size() > 0 or nogo.size() > 0 or foot.size() > 0
	if round_any:
		# Kept until something in it changes, as the flat map does: a flier's 16 squares take a third of a second,
		# and this runs on each square a drag crosses.
		var key := [at, n, across, down, mv._span(tk), walls.hash(), nogo.hash(), foot.hash()]
		if _can_key != key:
			_can_key = key
			_can = Walls.reach(walls, at, n, across, down, mv._span(tk), nogo, foot)
		can = _can
	if jp.get("sight", false):  # Misty Step: only where it sees (core/landing.gd)
		round_any = true
		can = mv.landing(tk, jp)
	var inside := {at: true}
	var hi_x := (mini(across - 1, at.x + n) if across > 0 else at.x + n)
	var hi_y := (mini(down - 1, at.y + n) if down > 0 else at.y + n)
	for x in range(maxi(0, at.x - n), hi_x + 1):
		for y in range(maxi(0, at.y - n), hi_y + 1):
			var q := Vector2i(x, y)
			if q == at or (round_any and not can.has(q)):
				continue
			inside[q] = true
	var edge_col := Color(col.r, col.g, col.b, 0.82)
	var ink_col := Color.WHITE
	if not jp.is_empty():
		label = mv.jump_words(jp, whose, inside.size() > 1)
		edge_col = Color(0.72, 0.5, 1.0, 0.85)
		ink_col = Color(0.88, 0.8, 1.0)
	elif tester_ft > 0:
		label = "%s · %d ft left" % [whose, tester_ft]
	elif mt >= 0:
		var ft := MP.feet(rec)
		label = mv.reach_words(tk)
		edge_col = Color(MONSTER_AREA, 0.85)
		ink_col = MONSTER_INK
	return {"idx": i, "at": at, "inside": inside, "col": col, "label": label, "edge": edge_col, "ink": ink_col, "shut": mv.shut_marks(foot, inside) if mt < 0 else []}

var _last_reach_info := {}
var _can_key := []  # what _can was worked out for (_compute_active_reach)
var _can := {}

func _sync_reach_and_risk(rec: Dictionary, toks: Array) -> void:
	_last_reach_info = _compute_active_reach(rec, toks)
	var bench: Dictionary = mv._bench()
	var zones: Array = mv.risk_zones(toks, bench)
	var inside: Dictionary = _last_reach_info.get("inside", {})
	var col: Color = _last_reach_info.get("col", Color.TRANSPARENT)
	var sig := [inside.keys(), col, zones, _drag_token, _drag_to, _drag_path]
	if sig == _reach_sig:
		return
	_reach_sig = sig
	for c in _reach_root.get_children():
		c.queue_free()

	# 1. Reachable squares fill + outer perimeter outline on the floor.
	if inside.size() > 1:
		var st_fill := SurfaceTool.new()
		st_fill.begin(Mesh.PRIMITIVE_TRIANGLES)
		var st_edge := SurfaceTool.new()
		st_edge.begin(Mesh.PRIMITIVE_LINES)
		var y_fill := 0.014
		var y_edge := 0.017
		for q in inside:
			var sq: Vector2i = q
			if sq != _last_reach_info.get("at", Vector2i(-999, -999)):
				var x0 := float(sq.x) + 0.03
				var z0 := float(sq.y) + 0.03
				var x1 := float(sq.x) + 0.97
				var z1 := float(sq.y) + 0.97
				st_fill.add_vertex(Vector3(x0, y_fill, z0))
				st_fill.add_vertex(Vector3(x1, y_fill, z0))
				st_fill.add_vertex(Vector3(x1, y_fill, z1))
				st_fill.add_vertex(Vector3(x0, y_fill, z0))
				st_fill.add_vertex(Vector3(x1, y_fill, z1))
				st_fill.add_vertex(Vector3(x0, y_fill, z1))
			var ox0 := float(sq.x)
			var oz0 := float(sq.y)
			if not inside.has(sq + Vector2i.UP):
				_add_thick_line_3d(st_edge, Vector3(ox0, y_edge, oz0), Vector3(ox0 + 1.0, y_edge, oz0))
			if not inside.has(sq + Vector2i.DOWN):
				_add_thick_line_3d(st_edge, Vector3(ox0, y_edge, oz0 + 1.0), Vector3(ox0 + 1.0, y_edge, oz0 + 1.0))
			if not inside.has(sq + Vector2i.LEFT):
				_add_thick_line_3d(st_edge, Vector3(ox0, y_edge, oz0), Vector3(ox0, y_edge, oz0 + 1.0))
			if not inside.has(sq + Vector2i.RIGHT):
				_add_thick_line_3d(st_edge, Vector3(ox0 + 1.0, y_edge, oz0), Vector3(ox0 + 1.0, y_edge, oz0 + 1.0))

		var fmat := StandardMaterial3D.new()
		fmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		fmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		fmat.cull_mode = BaseMaterial3D.CULL_DISABLED
		fmat.no_depth_test = false
		fmat.render_priority = 3
		fmat.albedo_color = col
		var fmi := MeshInstance3D.new()
		fmi.mesh = st_fill.commit()
		fmi.material_override = fmat
		fmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_reach_root.add_child(fmi)

		var emat := StandardMaterial3D.new()
		emat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		emat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		emat.render_priority = 4
		emat.albedo_color = Color(col.r, col.g, col.b, 0.88)
		var emi := MeshInstance3D.new()
		emi.mesh = st_edge.commit()
		emi.material_override = emat
		emi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_reach_root.add_child(emi)

	# 2. Crimson diagonal hatched opportunity-attack risk zones (matching 2D _draw_risk!).
	if not zones.is_empty():
		var all_risk := {}
		for z in zones:
			all_risk.merge(z)
		var st_risk := SurfaceTool.new()
		st_risk.begin(Mesh.PRIMITIVE_LINES)
		var yr := 0.019
		for q in all_risk:
			var sq: Vector2i = q
			var x := float(sq.x)
			var z := float(sq.y)
			st_risk.add_vertex(Vector3(x, yr, z))
			st_risk.add_vertex(Vector3(x + 1.0, yr, z + 1.0))
			st_risk.add_vertex(Vector3(x + 0.5, yr, z))
			st_risk.add_vertex(Vector3(x + 1.0, yr, z + 0.5))
			st_risk.add_vertex(Vector3(x, yr, z + 0.5))
			st_risk.add_vertex(Vector3(x + 0.5, yr, z + 1.0))
			if not all_risk.has(sq + Vector2i.UP):
				_add_thick_line_3d(st_risk, Vector3(x, yr, z), Vector3(x + 1.0, yr, z))
			if not all_risk.has(sq + Vector2i.DOWN):
				_add_thick_line_3d(st_risk, Vector3(x, yr, z + 1.0), Vector3(x + 1.0, yr, z + 1.0))
			if not all_risk.has(sq + Vector2i.LEFT):
				_add_thick_line_3d(st_risk, Vector3(x, yr, z), Vector3(x, yr, z + 1.0))
			if not all_risk.has(sq + Vector2i.RIGHT):
				_add_thick_line_3d(st_risk, Vector3(x + 1.0, yr, z), Vector3(x + 1.0, yr, z + 1.0))
		var rmat := StandardMaterial3D.new()
		rmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		rmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		rmat.render_priority = 5
		rmat.albedo_color = Color(RISK_COL, 0.86)
		var rmi := MeshInstance3D.new()
		rmi.mesh = st_risk.commit()
		rmi.material_override = rmat
		rmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_reach_root.add_child(rmi)

	# 3. Live 3D stepping-stone drag path & destination ring while dragging a token!
	if _drag_token >= 0 and _drag_token < toks.size() and _drag_path.size() >= 2:
		var tk_d: Dictionary = toks[_drag_token]
		var sp_d: int = mv._span(tk_d)
		var half_off := Vector2(sp_d, sp_d) * 0.5
		var path_col: Color = Color(mv.t.accent, 0.92)
		for idx_p in range(1, _drag_path.size()):
			var sq_p: Vector2i = _drag_path[idx_p]
			var c2 := Vector2(sq_p) + half_off
			var is_last := (idx_p == _drag_path.size() - 1)
			var tm := TorusMesh.new()
			tm.inner_radius = (0.34 * sp_d) if is_last else 0.10
			tm.outer_radius = (0.42 * sp_d) if is_last else 0.16
			tm.rings = 24
			tm.ring_segments = 8
			var tmat := StandardMaterial3D.new()
			tmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			tmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			tmat.render_priority = 6
			tmat.albedo_color = path_col
			var tmi := MeshInstance3D.new()
			tmi.mesh = tm
			tmi.material_override = tmat
			tmi.position = Vector3(c2.x, 0.028, c2.y)
			_reach_root.add_child(tmi)

# The guards' cones on the floor, and their arrows in front of them (the DM's), or a player's own arrow (ui/guard_look.gd).
# Made again when one changes.
var _guards_sig := 0

func _sync_guards() -> void:
	var list: Array = mv.guards.all(_drag_token, _drag_to)
	var tint: Array = mv.guards.tints(list)
	var arrows: Array = mv.guards.arrows(list)
	if view_mode == "fps":
		arrows = arrows.filter(func(g): return g.i != _fps_eye_token_index())  # their own: the camera is it
	var sig := hash([list, tint, arrows]) if list.size() or arrows.size() else 0
	if sig == _guards_sig:
		return
	_guards_sig = sig
	for c in _guards_root.get_children():
		c.queue_free()
	if sig == 0:
		return
	var fill := SurfaceTool.new()
	fill.begin(Mesh.PRIMITIVE_TRIANGLES)
	var edge := SurfaceTool.new()
	edge.begin(Mesh.PRIMITIVE_LINES)
	var arrow := SurfaceTool.new()
	arrow.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in list.size():
		var g: Dictionary = list[i]
		fill.set_color(Color(mv.guards.RED, tint[i] * 1.15))
		edge.set_color(Color(mv.guards.RED, 0.8 if tint[i] > 0.06 else 0.4))
		for k in g.seen.idx:
			fill.add_vertex(Vector3(g.seen.pts[k].x, 0.010, g.seen.pts[k].y))
		for e in g.seen.edge:
			for k in e.size():
				var a: Vector2 = e[k]
				var b: Vector2 = e[(k + 1) % e.size()]
				_add_thick_line_3d(edge, Vector3(a.x, 0.012, a.y), Vector3(b.x, 0.012, b.y))
	for g in arrows:
		arrow.set_color(g.col)
		var at := _guard_arrow(g)
		var u: Vector2 = mv.guards.Look.dir(g.deg)
		var s := u.orthogonal()
		for q in [at + u * 0.32, at - u * 0.21 + s * 0.27, at - u * 0.08, at + u * 0.32, at - u * 0.08, at - u * 0.21 - s * 0.27]:
			arrow.add_vertex(Vector3(q.x, 0.05, q.y))
	for m in [[fill, Color.WHITE, 2], [edge, Color.WHITE, 3], [arrow, Color.WHITE, 6]]:
		if (m[0] == arrow and arrows.is_empty()) or (m[0] != arrow and list.is_empty()):
			continue
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mat.render_priority = m[2]
		mat.albedo_color = m[1]
		mat.vertex_color_use_as_albedo = true
		mat.vertex_color_is_srgb = true
		mat.no_depth_test = m[0] == arrow  # seen past a token: it's what you take hold of
		var mi := MeshInstance3D.new()
		mi.mesh = m[0].commit()
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_guards_root.add_child(mi)

# Where a guard's arrow lies, in squares: just past its base.
func _guard_arrow(g: Dictionary) -> Vector2:
	return g.at + mv.guards.Look.dir(g.deg) * (float(g.n) * 0.5 + 0.35)

# A press on one takes hold of it (as mv.guards.press on the flat map).
func _press_guard(p: Vector2) -> bool:
	var on_screen := func(q: Vector2) -> Vector2: return world_to_screen(Vector3(q.x, 0.05, q.y))
	var bench: Dictionary = mv._bench()
	return mv.guards._grab(p, mv.guards.held().map(func(g): return [g, on_screen.call(_guard_arrow(g))]).filter(func(s): return Rect2(Vector2.ZERO, size).has_point(s[1])),
		range(mv._tokens().size()).filter(func(i): return not bench.has(i) and not mv._fog_hides(i) and not _cam.is_position_behind(_mid_up(i))).map(func(i): return world_to_screen(_mid_up(i))))

static func _add_thick_line_3d(st: SurfaceTool, a: Vector3, b: Vector3) -> void:
	st.add_vertex(a)
	st.add_vertex(b)
	st.add_vertex(a + Vector3(0.0, 0.004, 0.0))
	st.add_vertex(b + Vector3(0.0, 0.004, 0.0))

# The way a dragged token goes and its feet, as the drop counts them (ui/map_view.gd _drop; core/walls.gd walk_path): over
# rough ground and round whoever's in the way while its feet count, straight for a teleport. (A walk of its own here
# knew only the walls: 20 ft shown through mud, 40 taken: the audit for repeated code, 2026-12-26.)
func _drag_along(tk: Dictionary, to: Vector2i) -> void:
	var from := Vector2i(int(tk.c), int(tk.r))
	var net = TableNet.running(get_tree()) if is_inside_tree() else null
	var me: bool = net != null and tk.get("me", false)
	var jp: Dictionary = net.jump_now() if me else {}
	var tj: Dictionary = mv.token_jump_now()
	var feet: int = MP.feet(mv.current())
	var far := Fight.squares_between(from, to)
	var hop: bool = far * feet <= (int(tj.ft) if not tj.is_empty() and str(tj.id) == str(tk.get("id", "-")) else int(jp.ft) if not jp.is_empty() and not jp.get("walk", false) else -1)
	var counts: bool = mv.is_turn_of(tk) or (me and (net.is_my_turn() or net.pace_counts() or jp.get("walk", false)))
	var foot: Dictionary = mv.footing(tk, to) if counts and not hop else {}
	var gd: Dictionary = mv.current().get("grid", {}) if mv.current().get("grid") is Dictionary else {}
	var n: int = mv._span(tk)
	var path := Walls.walk_path([] if hop else Walls.of(mv.current()), from, to, int(gd.get("across", 0)), int(gd.get("down", 0)), n, {}, foot)
	_drag_path = [from] + (path if path.size() or far == 0 else [to])  # shut off: only where it would land
	_drag_ft = (Walls.path_cost(path, n, foot) if path.size() else far * int(foot.get("a", 1))) * feet

# ---------- 3D Tokens: Billboard Sprite Standees & Bevelled 3D Pucks ----------

func _clear_token_nodes() -> void:
	for k in _token_nodes:
		var d: Dictionary = _token_nodes[k]
		if is_instance_valid(d.get("root")):
			d.root.queue_free()
	_token_nodes.clear()

func _sync_tokens(rec: Dictionary, toks: Array) -> void:
	var bench: Dictionary = mv._bench()
	var net = TableNet.running(get_tree()) if is_inside_tree() else null
	var in_fight: bool = net != null and net.in_fight()
	var cur_turn_id := str(net.fight.get("cur", "")) if in_fight and int(net.fight.get("round", 0)) > 0 else ""
	var fps_hide_idx := _fps_eye_token_index() if view_mode == "fps" else -1
	var day := Walls.place(rec) == "day"
	var fig_look := figures_look() if token_style == "figures" else 0
	_attackers_drawn = _attackers() if token_style == "figures" else {}

	var seen_keys := {}
	for i in toks.size():
		if bench.has(i) and i != _drag_token:
			continue
		if mv._fog_hides(i):
			continue
		var tk: Dictionary = toks[i]
		var tkey := "%d|%s" % [i, str(tk.get("id", tk.get("name", i)))]
		seen_keys[tkey] = true

		var sp: int = mv._span(tk)
		var tiny: bool = sp == 1 and Monsters.token_size(tk).begins_with("T")
		var rad := (0.31 if tiny else 0.43) if sp == 1 else (float(sp) * 0.47)

		var sq_pos := _drag_to if i == _drag_token else Vector2i(int(tk.get("c", 0)), int(tk.get("r", 0)))
		var mid := Vector2(sq_pos) + Vector2(sp, sp) * 0.5
		if i != _drag_token and not mv._swings.is_empty():
			mid += AttackFx.offset(mv._swings, str(tk.get("id", "")))

		if mv._body(i) == "bag":
			_sync_bag(tkey, i, tk, mid, mv._unseen(i) and i != _drag_token)
			continue
		var is_mon: bool = mv._is_monster(tk)
		var pdown: String = "" if is_mon else mv._player_down(tk)
		var is_dead := (is_mon and tk.has("hp") and int(tk.hp) <= 0) or pdown == "dead"
		var is_down := is_dead or pdown in ["down", "stable"]
		var is_prone := is_down or _token_is_prone(tk, net)
		var fly_lift := _token_fly_lift(tk, net) if not is_down else 0.0

		var fade := 0.58 if (mv._unseen(i) and i != _drag_token) else 1.0
		if mv._invisible(tk):
			fade = minf(fade, 0.36)

		var is_sel: bool = (i == mv._sel or i == _drag_token)
		var is_turn := (str(tk.get("id", "")) != "" and str(tk.get("id", "")) == cur_turn_id)
		var shape: String = mv._token_frame(tk)
		var pic: Texture2D = mv._token_pic(tk)
		var col := Color(str(tk.get("color", mv.COLORS[0])))
		if is_down:
			col = Color(0.45, 0.45, 0.48)
		var rim_col: Color = mv.t.accent if (is_sel or is_turn) else mv.DEAD_RED if is_dead else (col if pic != null else Color(0.95, 0.95, 0.98))
		var hp_ratio := _token_hp_ratio(tk, net)
		var torch_k := Walls.token_light(tk)
		if torch_k == "":
			torch_k = Walls.light_on_it(rec, tk)

		var fig := _figure_for(tk, fig_look) if token_style == "figures" else {}
		var moment := "" if fig.is_empty() else "hurt" if is_down else "attack" if _attackers_drawn.has(str(tk.get("id", ""))) else "stand"

		var build_sig := [token_style, fig.get("key", ""), moment, sp, tiny, shape, pic, col, rim_col.to_html(), is_dead, is_down, is_prone, snappedf(fly_lift, 0.05), snappedf(fade, 0.05), snappedf(hp_ratio, 0.05), is_sel, is_turn, torch_k, day]
		var entry: Dictionary = _token_nodes.get(tkey, {})
		if entry.is_empty() or not is_instance_valid(entry.get("root")) or entry.get("sig") != build_sig:
			if is_instance_valid(entry.get("root")):
				entry.root.queue_free()
			entry = _build_token_3d(tk, sp, rad, shape, pic, col, rim_col, is_dead, is_down, is_prone, fly_lift, fade, hp_ratio, is_sel or is_turn, torch_k, day, rec, fig, moment)
			entry["sig"] = build_sig
			_tokens_root.add_child(entry.root)
			_token_nodes[tkey] = entry
		entry["idx"] = i

		var rnode: Node3D = entry.root
		# Rider over steed slight vertical lift when sharing squares.
		var steed_lift := 0.0 if tk.get("steed", false) == true else 0.015
		rnode.position = Vector3(mid.x, steed_lift, mid.y)
		if is_instance_valid(entry.get("body")):
			entry.body.visible = (i != fps_hide_idx)
		if is_instance_valid(entry.get("figure")):
			entry.figure.rotation.y = _figure_yaw(i, tk, mid, toks, is_mon)

	for k in _token_nodes.keys():
		if not seen_keys.has(k):
			if is_instance_valid(_token_nodes[k].get("root")):
				_token_nodes[k].root.queue_free()
			_token_nodes.erase(k)

# A dead enemy's loot bag (core/bodies.gd): a small sack on the floor, a gold tie round its neck.
func _sync_bag(tkey: String, i: int, tk: Dictionary, mid: Vector2, dim: bool) -> void:
	var picked: bool = i == mv._sel or i == _drag_token
	var sig := ["bag", picked, dim]
	var entry: Dictionary = _token_nodes.get(tkey, {})
	if entry.is_empty() or not is_instance_valid(entry.get("root")) or entry.get("sig") != sig:
		if is_instance_valid(entry.get("root")):
			entry.root.queue_free()
		entry = {"root": _build_bag_3d(picked, 0.58 if dim else 1.0), "sig": sig}
		_tokens_root.add_child(entry.root)
		_token_nodes[tkey] = entry
	entry["idx"] = i
	entry.root.position = Vector3(mid.x, 0.0, mid.y)

func _build_bag_3d(picked: bool, fade: float) -> Node3D:
	var root_n := Node3D.new()
	root_n.name = "LootBag"
	var seg := 12 if _is_mobile() else 24
	var part := func(mesh: PrimitiveMesh, col: Color, y: float, grow: Vector3, glow := 0.0) -> void:
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(col, fade)
		m.roughness = 0.8
		if glow > 0.0:
			m.emission_enabled = true
			m.emission = col * glow
		if fade < 0.99:
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.material_override = m
		mi.position.y = y
		mi.scale = grow
		if _is_mobile():
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root_n.add_child(mi)
	var floor_m := CylinderMesh.new()  # its shadow, and a gold ring so it's found on a dark floor
	floor_m.top_radius = 0.27
	floor_m.bottom_radius = 0.27
	floor_m.height = 0.01
	floor_m.radial_segments = seg
	part.call(floor_m, Color(0.05, 0.05, 0.06), 0.012, Vector3.ONE)
	var ring := TorusMesh.new()
	ring.inner_radius = 0.25
	ring.outer_radius = 0.29 if not picked else 0.33
	ring.rings = seg
	ring.ring_segments = 6
	part.call(ring, mv.t.accent if picked else mv.BAG_GOLD, 0.02, Vector3(1, 0.5, 1), 0.5)
	var body := SphereMesh.new()
	body.radius = 0.2
	body.height = 0.4
	body.radial_segments = seg
	body.rings = seg / 2
	part.call(body, Color(0.62, 0.45, 0.24), 0.16, Vector3(1.0, 0.82, 1.0), 0.12)
	var top := CylinderMesh.new()
	top.bottom_radius = 0.06
	top.top_radius = 0.12
	top.height = 0.1
	top.radial_segments = seg
	part.call(top, Color(0.68, 0.5, 0.28), 0.37, Vector3.ONE, 0.12)
	var tie := TorusMesh.new()
	tie.inner_radius = 0.045
	tie.outer_radius = 0.09
	tie.rings = seg
	tie.ring_segments = 6
	part.call(tie, mv.BAG_GOLD, 0.32, Vector3.ONE, 0.5)
	return root_n

func _token_is_prone(tk: Dictionary, net) -> bool:
	if tk.get("me", false) and not TableNet.is_dm_profile(mv.ch):
		if load("res://core/play.gd").has_condition(mv.ch, "Prone"):
			return true
	if net != null and net.in_fight():
		var e: Dictionary = Fight.entry(net.fight, str(tk.get("id", "")))
		for c in e.get("conds", []):
			if str(c.get("n", "")) == "Prone":
				return true
	return false

func _token_fly_lift(tk: Dictionary, net) -> float:
	if tk.has("fly_ft") and int(tk.get("fly_ft", 0)) > 0:
		return clampf(float(tk.fly_ft) / 25.0, 0.38, 1.35)
	if tk.get("me", false) and net != null and net.is_my_turn():
		if str(net.my_turn().get("mode", "walk")) == "fly":
			return 0.52
	return 0.0

func _token_hp_ratio(tk: Dictionary, net) -> float:
	if mv._is_monster(tk):
		if not mv._dm_here():
			return -1.0  # players don't see exact monster HP arc unless down
		var st := Monsters.of(tk)
		var mx := int(tk.get("hp_max", st.get("hp", 0)))
		if mx <= 0:
			return -1.0
		return clampf(float(tk.get("hp", mx)) / float(mx), 0.0, 1.0)
	var sh := {}
	if tk.get("me", false) and not TableNet.is_dm_profile(mv.ch):
		sh = mv.ch
	elif net != null and net.is_dm() and str(tk.get("owner", "")) != "":
		sh = net.sheet_for(str(tk.owner))
	if not sh.is_empty() and sh.get("classes") is Array and not (sh.classes as Array).is_empty():
		var hp_d: Dictionary = load("res://core/engine.gd").compute(sh).get("hitPoints", {})
		var mx_p := int(hp_d.get("max", 0))
		if mx_p > 0:
			var st_d: Dictionary = sh.get("state", {}) if sh.get("state") is Dictionary else {}
			var cur_p := clampi(mx_p - int(st_d.get("damage", 0)), 0, mx_p)
			return float(cur_p) / float(mx_p)
	if tk.has("hp") and int(tk.get("hp_max", 0)) > 0:
		return clampf(float(tk.get("hp", 0)) / float(tk.get("hp_max", 1)), 0.0, 1.0)
	return -1.0

func _build_token_3d(tk: Dictionary, sp: int, rad: float, shape: String, pic: Texture2D, col: Color, rim_col: Color, is_dead: bool, is_down: bool, is_prone: bool, fly_lift: float, fade: float, hp_ratio: float, highlighted: bool, torch_k: String, day: bool, rec: Dictionary, fig := {}, moment := "stand") -> Dictionary:
	var mob := _is_mobile()
	var root_n := Node3D.new()
	var body_n := Node3D.new()
	root_n.add_child(body_n)

	# Ground shadow disc directly on the grid square (vital for flying standees!).
	var sh_m := CylinderMesh.new()
	sh_m.top_radius = rad * 0.98
	sh_m.bottom_radius = rad * 1.02
	sh_m.height = 0.01
	sh_m.radial_segments = 16 if mob else 28
	var sh_mat := StandardMaterial3D.new()
	sh_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sh_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sh_mat.albedo_color = Color(0.0, 0.0, 0.0, 0.42 * fade)
	var sh_mi := MeshInstance3D.new()
	sh_mi.mesh = sh_m
	sh_mi.material_override = sh_mat
	sh_mi.position.y = 0.012
	sh_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root_n.add_child(sh_mi)

	# Glowing selection / active-turn floor halo + HP arc!
	if highlighted:
		var halo_m := TorusMesh.new()
		halo_m.inner_radius = rad * 1.02
		halo_m.outer_radius = rad * 1.13
		halo_m.rings = 18 if mob else 32
		halo_m.ring_segments = 6 if mob else 10
		var hmat := StandardMaterial3D.new()
		hmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		hmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		hmat.albedo_color = Color(mv.t.accent, 0.92 * fade)
		var hmi := MeshInstance3D.new()
		hmi.mesh = halo_m
		hmi.material_override = hmat
		hmi.position.y = 0.024
		hmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root_n.add_child(hmi)

	if hp_ratio >= 0.0 and hp_ratio < 0.999 and not is_dead:
		var hp_col: Color = mv.t.success if hp_ratio > 0.5 else (mv.t.accent if hp_ratio > 0.25 else mv.t.danger)
		var arc_mi := _build_hp_arc_3d(rad * 1.04, rad * 1.12, hp_ratio, Color(hp_col, 0.92 * fade))
		arc_mi.position.y = 0.028
		root_n.add_child(arc_mi)

	if fly_lift > 0.02:
		var stem_m := CylinderMesh.new()
		stem_m.top_radius = 0.03
		stem_m.bottom_radius = 0.05
		stem_m.height = fly_lift
		stem_m.radial_segments = 10 if mob else 18
		var smat := StandardMaterial3D.new()
		smat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		smat.albedo_color = Color(0.75, 0.88, 1.0, 0.42 * fade)
		smat.roughness = 0.2
		var smi := MeshInstance3D.new()
		smi.mesh = stem_m
		smi.material_override = smat
		smi.position.y = fly_lift * 0.5
		if mob:
			smi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		body_n.add_child(smi)

	var initials: String = mv._initials(str(tk.get("name", "?")))
	var figure: Node3D = null
	if not fig.is_empty():
		_populate_base_3d(body_n, rad, rim_col, fly_lift, fade)
		figure = _build_figure_3d(fig, moment, sp, rad, is_prone, is_dead, fade)
		figure.position.y = fly_lift + 0.075
		body_n.add_child(figure)
	elif token_style == "pucks":
		_populate_puck_3d(body_n, rad, sp, pic, col, rim_col, initials, is_dead, is_down, fly_lift, fade)
	else:
		_populate_standee_3d(body_n, rad, sp, shape, pic, col, rim_col, initials, is_dead, is_down, is_prone, fly_lift, fade)

	var torch_omni: OmniLight3D = null
	if torch_k != "":
		var rng_sq := float(Walls.LIGHTS.get(torch_k, [20, 40])[1]) / maxf(5.0, float(MP.feet(rec)))
		var tnode := _build_torch_node(not day, rng_sq)
		tnode.scale = Vector3.ONE * 0.72
		tnode.position = Vector3(rad * 0.78, fly_lift, rad * 0.65)
		body_n.add_child(tnode)
		torch_omni = tnode.get_node_or_null("TorchOmni") as OmniLight3D

	return {"root": root_n, "body": body_n, "torch_omni": torch_omni, "figure": figure}

# ---------- The hidden 3D figures (core/figures.gd) ----------

static var _figs := []           # what's in the player's folder
static var _figs_read := false
static var _fig_scenes := {}     # a figure's key -> its scene, null when its file can't be opened
static var _fig_busy := ""       # the one being made ready, in a thread: one at a time, a phone has little memory
static var _fig_task := -1       # …its task
static var _fig_count := 0       # how many were made ready: each open map draws again when it grows
var _attackers_drawn := {}       # whose blow was in the air when the tokens were last drawn

# The figure that stands for this token, once it's ready; {} for none (its standee stands meanwhile).
func _figure_for(tk: Dictionary, look: int) -> Dictionary:
	if not _figs_read:
		_figs_read = true
		_figs = Figures.all()
		Figures.tidy(_figs)
	if _figs.is_empty():
		return {}
	var fig := Figures.pick(_figs, _figure_names(tk), look)
	if fig.is_empty():
		return {}
	if _fig_scenes.has(fig.key):
		return fig if _fig_scenes[fig.key] != null else {}
	if _fig_busy == "":
		_fig_busy = fig.key
		_fig_task = WorkerThreadPool.add_task(_ready_figure.bind(fig, weakref(self)), false, "a 3D figure")
	return {}

# What a figure may be called to stand for this token: what its picture shows, as mv._token_pic picks
# it. A shaped druid is the beast, and only that. A monster's own kind, under a name the DM gave it,
# only where its picture tells it too.
func _figure_names(tk: Dictionary) -> Array:
	var art := str(tk.get("art", ""))
	var beast := ""
	if art == "":
		var hold = mv._shape_hold(tk)
		var o := str(tk.get("owner", ""))
		var net = TableNet.running(get_tree()) if o != "" and is_inside_tree() else null
		if hold != null:
			beast = str(hold)
		elif tk.get("me", false):
			var shp = mv.ch.get("state", {}).get("shape") if mv.ch.get("state") is Dictionary else null
			beast = str(shp.get("key", "")) if shp is Dictionary else ""
		elif net != null:
			beast = net.shape_of(o)
	if beast != "":
		return [beast.replace("-", " ")]
	var out := [str(tk.get("name", ""))]
	if art != "" and (mv._dm_here() or mv.monster_pic(art) != null):
		out.append(art.replace("-", " "))
	elif art == "" and not mv._is_monster(tk):
		# A player with no figure of their own name: their class's (fighter.glb), the one with the most levels.
		var net2 = TableNet.running(get_tree()) if is_inside_tree() else null
		var cls := ""
		if tk.get("me", false):
			cls = "" if TableNet.is_dm_profile(mv.ch) else TableNet.main_class(mv.ch)
		elif net2 != null:
			cls = net2.class_of(str(tk.get("owner", "")))
		if cls != "":
			out.append(cls)
	return out

static func _ready_figure(fig: Dictionary, who: WeakRef) -> void:
	var ps := Figures.ready_scene(fig)
	_figure_done.call_deferred(fig.key, ps, who)

static func _figure_done(key: String, ps: PackedScene, who: WeakRef) -> void:
	if key != _fig_busy:
		return  # the app is closing
	WorkerThreadPool.wait_for_task_completion(_fig_task)
	_fig_scenes[key] = ps
	_fig_busy = ""
	_fig_task = -1
	_fig_count += 1
	var v = who.get_ref()
	if v != null:
		v.mark_dirty()

static func _forget_scenes() -> void:
	_fig_scenes.clear()
	_fig_mats.clear()

# The app closes. A model being made needs this thread for its work on the graphics card, so waiting for
# it with folded hands would wait for ever: it's told to give up, and served until it has.
static func _drop_figures() -> void:
	if _fig_task >= 0:
		Figures.Lighten.stop = true
		var t0 := Time.get_ticks_msec()
		while not WorkerThreadPool.is_task_completed(_fig_task) and Time.get_ticks_msec() - t0 < 5000:
			RenderingServer.force_sync()
			OS.delay_msec(2)
		if WorkerThreadPool.is_task_completed(_fig_task):
			WorkerThreadPool.wait_for_task_completion(_fig_task)
			Figures.Lighten.stop = false
		_fig_busy = ""
		_fig_task = -1
	_forget_scenes()

# The files in the player's folder that couldn't be opened, for Table view.
static func figures_failed(figs: Array, bad: Array) -> Array:
	return bad + figs.filter(func(f): return _fig_scenes.has(f.key) and _fig_scenes[f.key] == null).map(func(f): return f.path.get_file())

# Whose blow is in the air now: {token id: true}.
func _attackers() -> Dictionary:
	var out := {}
	for p in mv._swings:
		if str(p.get("from_id", "")) != "" and not AttackFx.done(p):
			out[str(p.from_id)] = true
	return out

# A person is about 1.2 squares tall; a goblin (its file tells its height) shorter; a Large one twice.
const FIGURE_PERSON := 1.06  # a person's height in Panel Maker's measure

func _build_figure_3d(fig: Dictionary, moment: String, sp: int, rad: float, prone: bool, dead: bool, fade: float) -> Node3D:
	var turn := Node3D.new()
	var n := (_fig_scenes[fig.key] as PackedScene).instantiate() as Node3D
	Figures.pose(n, moment)
	var tall: float = n.get_meta("tall", 1.0)
	var told: float = n.get_meta("height", 0.0)
	var want := 1.2 * float(sp) * (rad / 0.43 if sp == 1 else 1.0)
	if told > 0.0:
		want *= clampf(told / FIGURE_PERSON, 0.4, 1.25)
	var k := want / tall
	k = minf(k, 1.15 * float(sp) / maxf(0.001, float(n.get_meta("wide", 0.5))))  # never far outside its squares
	n.scale = Vector3.ONE * k
	if prone:
		n.rotation.x = -PI * 0.5
		n.position = Vector3(0.0, 0.16 * k, tall * k * 0.5)
	for mi: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
		for s in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(s) as BaseMaterial3D
			if m != null:
				mi.set_surface_override_material(s, _figure_mat(m, dead, fade))
	if _is_mobile():
		for mi: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	turn.add_child(n)
	return turn

# The map's lights are set for pictures and stone, and burn a model's own colours out (a white skeleton,
# neon goblins): its colours a step down, no shine. One kept copy of each, shared by all who look alike.
static var _fig_mats := {}
const FIGURE_TONE := Color(0.60, 0.60, 0.62)

static func _figure_mat(m: BaseMaterial3D, dead: bool, fade: float) -> BaseMaterial3D:
	var key := [m, dead, snappedf(fade, 0.02)]
	if not _fig_mats.has(key):
		var c: BaseMaterial3D = m.duplicate()
		c.albedo_color = m.albedo_color * (FIGURE_TONE * Color(0.6, 0.6, 0.66) if dead else FIGURE_TONE)
		c.albedo_color.a = m.albedo_color.a * fade
		c.metallic_specular = 0.2
		if fade < 0.99:
			c.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS
		_fig_mats[key] = c
	return _fig_mats[key]

# A figure looks at the nearest foe this screen shows (never at one it hides: that would tell where it
# is), up to 12 squares away, else towards where the camera starts.
func _figure_yaw(i: int, tk: Dictionary, mid: Vector2, toks: Array, is_mon: bool) -> float:
	if mv.guards.faces(tk):  # the DM's rule: the way it looks, for everyone who sees it
		var way: Vector2 = mv.guards.Look.dir(mv.guards.deg(tk, mid if i == _drag_token else null))
		return atan2(way.x, way.y)
	var to := Vector2.ZERO
	var near := 12.0
	for j in toks.size():
		var o: Dictionary = toks[j]
		if j == i or mv._is_monster(o) == is_mon or mv._fog_hides(j) or mv._unseen(j) or mv._invisible(o) or mv._body(j) == "bag":
			continue
		if mv._is_monster(o) and o.has("hp") and int(o.hp) <= 0:
			continue
		var osp: int = mv._span(o)
		var d := Vector2(int(o.get("c", 0)), int(o.get("r", 0))) + Vector2(osp, osp) * 0.5 - mid
		if d.length() < near and d.length() > 0.01:
			near = d.length()
			to = d
	return atan2(to.x, to.y) if to != Vector2.ZERO else deg_to_rad(32.0)

# The moulded base a standee or a figure stands on, its rim in the token's colour.
func _populate_base_3d(body_n: Node3D, rad: float, rim_col: Color, fly_lift: float, fade: float) -> void:
	var mob := _is_mobile()
	# Moulded miniature base plinth + slot clip.
	var base_h := 0.075
	var base_m := CylinderMesh.new()
	base_m.top_radius = rad * 0.86
	base_m.bottom_radius = rad * 0.96
	base_m.height = base_h
	base_m.radial_segments = 16 if mob else 28
	var bmat := StandardMaterial3D.new()
	bmat.albedo_color = Color(0.14, 0.14, 0.17, fade)
	bmat.roughness = 0.55
	if fade < 0.99:
		bmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var bmi := MeshInstance3D.new()
	bmi.mesh = base_m
	bmi.material_override = bmat
	bmi.position.y = fly_lift + base_h * 0.5
	if mob:
		bmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body_n.add_child(bmi)

	var rim_m := TorusMesh.new()
	rim_m.inner_radius = rad * 0.84
	rim_m.outer_radius = rad * 0.93
	rim_m.rings = 16 if mob else 28
	rim_m.ring_segments = 6 if mob else 10
	var rmat := StandardMaterial3D.new()
	rmat.albedo_color = Color(rim_col, fade)
	rmat.emission_enabled = true
	rmat.emission = rim_col * 0.30
	rmat.roughness = 0.35
	if fade < 0.99:
		rmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var rmi := MeshInstance3D.new()
	rmi.mesh = rim_m
	rmi.material_override = rmat
	rmi.position.y = fly_lift + base_h * 0.82
	if mob:
		rmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body_n.add_child(rmi)

func _populate_standee_3d(body_n: Node3D, rad: float, sp: int, shape: String, pic: Texture2D, col: Color, rim_col: Color, initials: String, is_dead: bool, is_down: bool, is_prone: bool, fly_lift: float, fade: float) -> void:
	var mob := _is_mobile()
	var base_h := 0.075
	_populate_base_3d(body_n, rad, rim_col, fly_lift, fade)
	var st_tex := _get_standee_texture(shape, pic, col, rim_col, initials, is_dead, is_down)
	var w := rad * 2.05
	var h := w * 1.24
	var qm := QuadMesh.new()
	qm.size = Vector2(w, h)
	var smat := StandardMaterial3D.new()
	smat.albedo_texture = st_tex
	smat.albedo_color = Color(1.0, 1.0, 1.0, fade)
	smat.roughness = 0.65
	smat.cull_mode = BaseMaterial3D.CULL_DISABLED
	if fade < 0.99:
		smat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	else:
		smat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		smat.alpha_scissor_threshold = 0.35
	var qmi := MeshInstance3D.new()
	qmi.mesh = qm
	if is_prone:
		# Tipped flat onto the tabletop floor like a downed/prone miniature!
		qmi.rotation.x = -PI * 0.47
		qmi.position.y = fly_lift + base_h + 0.045
	else:
		smat.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
		smat.billboard_keep_scale = true
		qmi.position.y = fly_lift + base_h + h * 0.48
	if mob:
		qmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	qmi.material_override = smat
	body_n.add_child(qmi)

func _populate_puck_3d(body_n: Node3D, rad: float, sp: int, pic: Texture2D, col: Color, rim_col: Color, initials: String, is_dead: bool, is_down: bool, fly_lift: float, fade: float) -> void:
	var mob := _is_mobile()
	var puck_h := 0.18 + 0.04 * float(sp - 1)
	var cyl := CylinderMesh.new()
	cyl.top_radius = rad * 0.94
	cyl.bottom_radius = rad * 1.0
	cyl.height = puck_h
	cyl.radial_segments = 18 if mob else 32
	var cmat := StandardMaterial3D.new()
	cmat.albedo_color = Color(col.darkened(0.35), fade)
	cmat.metallic = 0.25
	cmat.roughness = 0.48
	if fade < 0.99:
		cmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var cmi := MeshInstance3D.new()
	cmi.mesh = cyl
	cmi.material_override = cmat
	cmi.position.y = fly_lift + puck_h * 0.5
	if mob:
		cmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body_n.add_child(cmi)

	var rim_m := TorusMesh.new()
	rim_m.inner_radius = rad * 0.88
	rim_m.outer_radius = rad * 0.97
	rim_m.rings = 18 if mob else 32
	rim_m.ring_segments = 6 if mob else 10
	var rmat := StandardMaterial3D.new()
	rmat.albedo_color = Color(rim_col, fade)
	rmat.emission_enabled = true
	rmat.emission = rim_col * 0.28
	rmat.metallic = 0.4
	rmat.roughness = 0.32
	if fade < 0.99:
		rmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var rmi := MeshInstance3D.new()
	rmi.mesh = rim_m
	rmi.material_override = rmat
	rmi.position.y = fly_lift + puck_h * 0.95
	if mob:
		rmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body_n.add_child(rmi)

	var disc_tex := _get_disc_texture(pic, col, initials, is_dead, is_down)
	var cap_mesh := _get_planar_disc_mesh(rad * 0.89)
	var tmat := StandardMaterial3D.new()
	tmat.albedo_texture = disc_tex
	tmat.albedo_color = Color(1.0, 1.0, 1.0, fade)
	tmat.roughness = 0.55
	tmat.cull_mode = BaseMaterial3D.CULL_DISABLED
	if fade < 0.99:
		tmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var tmi := MeshInstance3D.new()
	tmi.mesh = cap_mesh
	tmi.material_override = tmat
	tmi.position.y = fly_lift + puck_h + 0.004
	body_n.add_child(tmi)

static func _get_planar_disc_mesh(radius: float) -> ArrayMesh:
	var rkey := snappedi(int(radius * 1000.0), 5)
	if _cap_mesh_cache.has(rkey):
		return _cap_mesh_cache[rkey]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs := 32
	for i in segs:
		var a0 := TAU * float(i) / float(segs)
		var a1 := TAU * float(i + 1) / float(segs)
		st.set_normal(Vector3.UP)
		st.set_uv(Vector2(0.5, 0.5))
		st.add_vertex(Vector3.ZERO)
		st.set_normal(Vector3.UP)
		st.set_uv(Vector2(0.5 + cos(a1) * 0.49, 0.5 + sin(a1) * 0.49))
		st.add_vertex(Vector3(cos(a1) * radius, 0.0, sin(a1) * radius))
		st.set_normal(Vector3.UP)
		st.set_uv(Vector2(0.5 + cos(a0) * 0.49, 0.5 + sin(a0) * 0.49))
		st.add_vertex(Vector3(cos(a0) * radius, 0.0, sin(a0) * radius))
	var m := st.commit()
	_cap_mesh_cache[rkey] = m
	return m

static func _build_hp_arc_3d(r_in: float, r_out: float, ratio: float, col: Color) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs := maxi(3, int(round(28.0 * ratio)))
	var span_ang := TAU * clampf(ratio, 0.05, 1.0)
	var start_ang := -PI * 0.5
	for i in segs:
		var a0 := start_ang + span_ang * float(i) / float(segs)
		var a1 := start_ang + span_ang * float(i + 1) / float(segs)
		var p0i := Vector3(cos(a0) * r_in, 0.0, sin(a0) * r_in)
		var p0o := Vector3(cos(a0) * r_out, 0.0, sin(a0) * r_out)
		var p1i := Vector3(cos(a1) * r_in, 0.0, sin(a1) * r_in)
		var p1o := Vector3(cos(a1) * r_out, 0.0, sin(a1) * r_out)
		st.add_vertex(p0i)
		st.add_vertex(p0o)
		st.add_vertex(p1o)
		st.add_vertex(p0i)
		st.add_vertex(p1o)
		st.add_vertex(p1i)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_color = col
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi

# ---------- Clean-Room Standee, Disc, Wall & Wood Texture Synthesis ----------

static func _ensure_shared_textures() -> void:
	# Saved as made (ui/textures_3d.gd baked: tools/bake_textures_3d.gd), else made here.
	if _wall_tex == null:
		var img := Textures3D.baked("v3_stone")
		_wall_tex = ImageTexture.create_from_image(img) if img != null else _make_stone_wall_texture()
	if _wood_tex == null:
		var img2 := Textures3D.baked("v3_wood")
		_wood_tex = ImageTexture.create_from_image(img2) if img2 != null else _make_wood_texture()

static func _make_stone_wall_texture() -> ImageTexture:
	var w := 128
	var h := 128
	var img := Image.create(w, h, true, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 90177
	for y in h:
		var row := y / 32
		var row_y := y % 32
		var shift := (row % 2) * 32
		for x in w:
			var col_x := (x + shift) % 64
			var mortar := row_y < 3 or col_x < 3
			var n := sin(float(x) * 0.17) * cos(float(y) * 0.21) * 0.05 + rng.randf_range(-0.03, 0.03)
			var v := (0.36 + n * 0.4) if mortar else (0.76 + n + float((row * 7 + (x + shift) / 64) % 5 - 2) * 0.035)
			v = clampf(v, 0.18, 0.96)
			img.set_pixel(x, y, Color(v, v * 0.99, v * 0.97, 1.0))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

static func _make_wood_texture() -> ImageTexture:
	var w := 128
	var h := 128
	var img := Image.create(w, h, true, Image.FORMAT_RGBA8)
	for y in h:
		var plank := y % 32
		for x in w:
			var grain := sin(float(x) * 0.14 + sin(float(y) * 0.35) * 1.4) * 0.06
			var seam := 0.55 if plank < 2 else 1.0
			var v := clampf((0.78 + grain) * seam, 0.25, 0.95)
			img.set_pixel(x, y, Color(v, v * 0.86, v * 0.72, 1.0))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

# Signed distance (< 0 inside, > 0 outside) to a closed 2D polygon from K.frame_points.
static func _poly_sdf(pt: Vector2, poly: PackedVector2Array) -> float:
	var min_d := INF
	var n := poly.size()
	for i in n:
		var a := poly[i]
		var b := poly[(i + 1) % n]
		var q := Geometry2D.get_closest_point_to_segment(pt, a, b)
		min_d = minf(min_d, pt.distance_to(q))
	var inside := Geometry2D.is_point_in_polygon(pt, poly)
	return -min_d if inside else min_d

# Pre-bakes a shape's interior mask, dark inner keyline, downed overlay and sparse rim pixel list ONCE
# per frame shape (using an analytic arch SDF for "circle"), so individual tokens assemble via native C++
# Image.resize + Image.blit_rect_mask in < 0.3 ms instead of 790,000 GDScript _poly_sdf calls!
static func _get_standee_shape_mask(shape: String, tw: int, th: int) -> Dictionary:
	var mkey := "%s|%d|%d" % [shape, tw, th]
	if _shape_mask_cache.has(mkey):
		return _shape_mask_cache[mkey]
	var fill_bytes := PackedByteArray()
	fill_bytes.resize(tw * th * 4)
	var key_bytes := PackedByteArray()
	key_bytes.resize(tw * th * 4)
	var down_bytes := PackedByteArray()
	down_bytes.resize(tw * th * 4)
	var rim_pts := PackedInt32Array()

	var scale_k := float(tw) / 160.0
	var rad := float(tw) * 0.44
	var cx := float(tw) * 0.5
	var dome_y := float(th) * 0.42
	var bot_y := float(th) * 0.96
	var rc := float(tw) * 0.075
	var use_arch := (shape == "circle")
	var poly := PackedVector2Array()
	var bb := Rect2(0, 0, tw, th)
	if not use_arch:
		poly = K.frame_points(shape, Vector2(tw * 0.5, th * 0.46), rad * 1.02)
		if poly.size() >= 3:
			bb = Rect2(poly[0], Vector2.ZERO)
			for p in poly:
				bb = bb.expand(p)
			bb = bb.grow(3.0)

	var r_in := -4.6 * scale_k
	var k_in := -6.5 * scale_k
	if use_arch:
		for y in th:
			var fy := float(y) + 0.5
			var dy_dome := fy - dome_y
			var qy := fy - (bot_y - rc)
			for x in tw:
				var dx := absf(float(x) + 0.5 - cx)
				var d: float
				if fy <= dome_y:
					d = sqrt(dx * dx + dy_dome * dy_dome) - rad
				else:
					var qx := dx - (rad - rc)
					var mx := maxf(qx, 0.0)
					var my := maxf(qy, 0.0)
					d = sqrt(mx * mx + my * my) + minf(maxf(qx, qy), 0.0) - rc
				if d > 1.2:
					continue
				var alpha := clampi(roundi(clampf(1.0 - (d + 0.4) / 1.5, 0.0, 1.0) * 255.0), 0, 255)
				if alpha <= 0:
					continue
				var off := (y * tw + x) * 4
				if d > r_in:
					rim_pts.append(x)
					rim_pts.append(y)
					rim_pts.append(alpha)
				elif d > k_in:
					key_bytes[off] = 20
					key_bytes[off + 1] = 20
					key_bytes[off + 2] = 28
					key_bytes[off + 3] = alpha
				else:
					fill_bytes[off] = 255
					fill_bytes[off + 1] = 255
					fill_bytes[off + 2] = 255
					fill_bytes[off + 3] = alpha
					down_bytes[off + 3] = 133
	elif poly.size() >= 3:
		# Fast scanline inside-fill + narrow-band (7 px) edge distance: ~30x faster than full-frame _poly_sdf!
		var np := poly.size()
		var inside := PackedByteArray()
		inside.resize(tw * th)
		for y in th:
			var fy := float(y) + 0.5
			if fy < bb.position.y or fy > bb.end.y:
				continue
			var xs := PackedFloat32Array()
			for ei in np:
				var pa := poly[ei]
				var pb := poly[(ei + 1) % np]
				if (pa.y > fy) != (pb.y > fy):
					xs.append(pa.x + (fy - pa.y) * (pb.x - pa.x) / (pb.y - pa.y))
			xs.sort()
			var row_off := y * tw
			var xi := 0
			while xi + 1 < xs.size():
				var x0 := maxi(0, ceili(xs[xi] - 0.5))
				var x1 := mini(tw - 1, floori(xs[xi + 1] - 0.5))
				for x in range(x0, x1 + 1):
					inside[row_off + x] = 1
				xi += 2
		var band := absf(k_in) + 1.5
		var min_d2 := PackedFloat32Array()
		min_d2.resize(tw * th)
		min_d2.fill(9999.0)
		for ei in np:
			var pa := poly[ei]
			var pb := poly[(ei + 1) % np]
			var ab := pb - pa
			var len2 := ab.length_squared()
			var ex0 := maxi(0, floori(minf(pa.x, pb.x) - band))
			var ex1 := mini(tw - 1, ceili(maxf(pa.x, pb.x) + band))
			var ey0 := maxi(0, floori(minf(pa.y, pb.y) - band))
			var ey1 := mini(th - 1, ceili(maxf(pa.y, pb.y) + band))
			for y in range(ey0, ey1 + 1):
				var fy := float(y) + 0.5
				var row_off := y * tw
				for x in range(ex0, ex1 + 1):
					var p := Vector2(float(x) + 0.5, fy)
					var t_seg := clampf((p - pa).dot(ab) / len2, 0.0, 1.0) if len2 > 0.0001 else 0.0
					var d2 := p.distance_squared_to(pa + ab * t_seg)
					var idx := row_off + x
					if d2 < min_d2[idx]:
						min_d2[idx] = d2
		var k_in2 := k_in * k_in
		for y in th:
			var row_off := y * tw
			for x in tw:
				var idx := row_off + x
				var is_in := inside[idx] != 0
				var d2 := min_d2[idx]
				if not is_in and d2 > 1.44:
					continue
				if is_in and d2 > k_in2:
					var off_in := idx * 4
					fill_bytes[off_in] = 255
					fill_bytes[off_in + 1] = 255
					fill_bytes[off_in + 2] = 255
					fill_bytes[off_in + 3] = 255
					down_bytes[off_in + 3] = 133
					continue
				var d := -sqrt(d2) if is_in else sqrt(d2)
				if d > 1.2:
					continue
				var alpha := clampi(roundi(clampf(1.0 - (d + 0.4) / 1.5, 0.0, 1.0) * 255.0), 0, 255)
				if alpha <= 0:
					continue
				var off := idx * 4
				if d > r_in:
					rim_pts.append(x)
					rim_pts.append(y)
					rim_pts.append(alpha)
				elif d > k_in:
					key_bytes[off] = 20
					key_bytes[off + 1] = 20
					key_bytes[off + 2] = 28
					key_bytes[off + 3] = alpha
				else:
					fill_bytes[off] = 255
					fill_bytes[off + 1] = 255
					fill_bytes[off + 2] = 255
					fill_bytes[off + 3] = alpha
					down_bytes[off + 3] = 133

	var res := {
		"fill_mask": Image.create_from_data(tw, th, false, Image.FORMAT_RGBA8, fill_bytes),
		"keyline_img": Image.create_from_data(tw, th, false, Image.FORMAT_RGBA8, key_bytes),
		"down_img": Image.create_from_data(tw, th, false, Image.FORMAT_RGBA8, down_bytes),
		"rim_pts": rim_pts,
	}
	_shape_mask_cache[mkey] = res
	return res

static func _get_standee_texture(shape: String, pic: Texture2D, fill_col: Color, rim_col: Color, initials: String, is_dead: bool, is_down: bool) -> ImageTexture:
	var mob := _is_mobile()
	var tw := 128 if mob else 160
	var th := 158 if mob else 198
	var pkey := str(pic.get_rid().get_id()) if pic != null else ("init:" + initials + ":" + fill_col.to_html())
	var key := "%s|%d|%s|%s|%d|%d" % [shape, tw, pkey, rim_col.to_html(), int(is_dead), int(is_down)]
	if _standee_cache.has(key):
		return _standee_cache[key]
	if _standee_cache.size() > 160:
		_standee_cache.clear()

	var mdata := _get_standee_shape_mask(shape, tw, th)
	var fill_mask: Image = mdata.fill_mask
	var keyline_img: Image = mdata.keyline_img
	var down_img: Image = mdata.down_img
	var rim_pts: PackedInt32Array = mdata.rim_pts

	var img := Image.create(tw, th, false, Image.FORMAT_RGBA8)
	var src: Image = pic.get_image() if pic != null else null
	if src != null and src.is_compressed():
		src.decompress()

	var rad := float(tw) * 0.44
	var full_rect := Rect2i(0, 0, tw, th)
	var src_canvas := Image.create(tw, th, false, Image.FORMAT_RGBA8)
	if src != null and src.get_width() > 0 and src.get_height() > 0:
		var sw := src.get_width()
		var sh := src.get_height()
		var side := maxi(1, mini(sw, sh))
		var ox := int((float(sw - side)) * 0.5)
		var oy := int((float(sh - side)) * 0.20)
		var sub := src.get_region(Rect2i(ox, oy, side, side))
		if sub.get_format() != Image.FORMAT_RGBA8:
			sub.convert(Image.FORMAT_RGBA8)
		var pw := maxi(2, roundi(rad * 2.0))
		var ph := maxi(2, roundi(float(th) * 0.90))
		sub.resize(pw, ph, Image.INTERPOLATE_BILINEAR)
		src_canvas.fill(Color(0.08, 0.08, 0.11, 1.0))
		src_canvas.blit_rect(sub, Rect2i(0, 0, pw, ph), Vector2i(roundi(float(tw) * 0.5 - rad), roundi(float(th) * 0.04)))
	else:
		var base_c := fill_col.darkened(0.52) if is_down else fill_col
		base_c.a = 1.0
		src_canvas.fill(base_c)

	img.blit_rect_mask(src_canvas, fill_mask, full_rect, Vector2i.ZERO)
	if is_down and src != null:
		img.blend_rect(down_img, full_rect, Vector2i.ZERO)
	img.blend_rect(keyline_img, full_rect, Vector2i.ZERO)

	var rc := rim_col.darkened(0.52) if is_down and not is_dead else rim_col
	var n_rim := rim_pts.size()
	var k := 0
	while k < n_rim:
		img.set_pixel(rim_pts[k], rim_pts[k + 1], Color(rc.r, rc.g, rc.b, float(rim_pts[k + 2]) / 255.0))
		k += 3

	if src == null:
		_stamp_initials_on_image(img, initials, Vector2(tw * 0.5, th * 0.47), fill_col)
	if is_dead:
		_stamp_skull_on_image(img, Vector2(tw * 0.5, th * 0.46), tw * 0.36)

	img.generate_mipmaps()
	var out := ImageTexture.create_from_image(img)
	_standee_cache[key] = out
	return out

static func _get_disc_texture(pic: Texture2D, fill_col: Color, initials: String, is_dead: bool, is_down: bool) -> ImageTexture:
	var sz := 128 if _is_mobile() else 160
	var pkey := str(pic.get_rid().get_id()) if pic != null else ("init:" + initials + ":" + fill_col.to_html())
	var key := "disc|%d|%s|%d|%d" % [sz, pkey, int(is_dead), int(is_down)]
	if _disc_cache.has(key):
		return _disc_cache[key]
	if _disc_cache.size() > 160:
		_disc_cache.clear()

	var img: Image
	var src: Image = pic.get_image() if pic != null else null
	if src != null and src.is_compressed():
		src.decompress()
	if src != null and src.get_width() > 0 and src.get_height() > 0:
		var sw := src.get_width()
		var sh := src.get_height()
		var side := maxi(1, mini(sw, sh))
		var ox := int((float(sw - side)) * 0.5)
		var oy := int((float(sh - side)) * 0.22)
		img = src.get_region(Rect2i(ox, oy, side, side))
		if img.get_format() != Image.FORMAT_RGBA8:
			img.convert(Image.FORMAT_RGBA8)
		img.resize(sz, sz, Image.INTERPOLATE_BILINEAR)
		if is_down:
			var dark := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
			dark.fill(Color(0, 0, 0, 0.52))
			img.blend_rect(dark, Rect2i(0, 0, sz, sz), Vector2i.ZERO)
	else:
		img = Image.create(sz, sz, false, Image.FORMAT_RGBA8)
		var fc := fill_col.darkened(0.52) if is_down else fill_col
		fc.a = 1.0
		img.fill(fc)

	if src == null:
		_stamp_initials_on_image(img, initials, Vector2(sz * 0.5, sz * 0.5), fill_col)
	if is_dead:
		_stamp_skull_on_image(img, Vector2(sz * 0.5, sz * 0.5), sz * 0.4)

	img.generate_mipmaps()
	var out := ImageTexture.create_from_image(img)
	_disc_cache[key] = out
	return out

# Clean procedural 5x7 pixel-font glyph renderer for token initials when a token has no portrait image.
const GLYPH_5X7 := {
	"A": [14, 17, 17, 31, 17, 17, 17], "B": [30, 17, 17, 30, 17, 17, 30], "C": [14, 17, 16, 16, 16, 17, 14],
	"D": [28, 18, 17, 17, 17, 18, 28], "E": [31, 16, 16, 30, 16, 16, 31], "F": [31, 16, 16, 30, 16, 16, 16],
	"G": [14, 17, 16, 23, 17, 17, 14], "H": [17, 17, 17, 31, 17, 17, 17], "I": [14, 4, 4, 4, 4, 4, 14],
	"J": [7, 2, 2, 2, 18, 18, 12], "K": [17, 18, 20, 24, 20, 18, 17], "L": [16, 16, 16, 16, 16, 16, 31],
	"M": [17, 27, 21, 21, 17, 17, 17], "N": [17, 25, 21, 19, 17, 17, 17], "O": [14, 17, 17, 17, 17, 17, 14],
	"P": [30, 17, 17, 30, 16, 16, 16], "Q": [14, 17, 17, 17, 21, 18, 13], "R": [30, 17, 17, 30, 20, 18, 17],
	"S": [15, 16, 16, 14, 1, 1, 30], "T": [31, 4, 4, 4, 4, 4, 4], "U": [17, 17, 17, 17, 17, 17, 14],
	"V": [17, 17, 17, 17, 17, 10, 4], "W": [17, 17, 17, 21, 21, 27, 17], "X": [17, 17, 10, 4, 10, 17, 17],
	"Y": [17, 17, 10, 4, 4, 4, 4], "Z": [31, 1, 2, 4, 8, 16, 31], "?": [14, 17, 1, 6, 4, 0, 4],
	"0": [14, 17, 19, 21, 25, 17, 14], "1": [4, 12, 4, 4, 4, 4, 14], "2": [14, 17, 1, 6, 8, 16, 31],
	"3": [30, 1, 1, 14, 1, 1, 30], "4": [2, 6, 10, 18, 31, 2, 2], "5": [31, 16, 30, 1, 1, 17, 14],
	"6": [14, 16, 30, 17, 17, 17, 14], "7": [31, 1, 2, 4, 8, 8, 8], "8": [14, 17, 17, 14, 17, 17, 14],
	"9": [14, 17, 17, 15, 1, 1, 14],
}

static func _stamp_initials_on_image(img: Image, txt: String, mid: Vector2, bg: Color) -> void:
	var up := txt.strip_edges().to_upper().left(2)
	if up == "":
		up = "?"
	var ink := Color(0.08, 0.08, 0.11, 1.0) if bg.get_luminance() > 0.55 else Color.WHITE
	var sc := 7 if up.length() == 1 else 6
	var total_w := up.length() * 5 * sc + (up.length() - 1) * sc
	var x0 := int(mid.x - total_w * 0.5)
	var y0 := int(mid.y - (7 * sc) * 0.5)
	for ci in up.length():
		var ch_s := up.substr(ci, 1)
		var rows: Array = GLYPH_5X7.get(ch_s, GLYPH_5X7["?"])
		var gx := x0 + ci * 6 * sc
		for ry in 7:
			var bits := int(rows[ry])
			for rx in 5:
				if (bits & (1 << (4 - rx))) != 0:
					for py in sc:
						for px in sc:
							var ix := gx + rx * sc + px
							var iy := y0 + ry * sc + py
							if ix >= 0 and ix < img.get_width() and iy >= 0 and iy < img.get_height():
								if img.get_pixel(ix, iy).a > 0.3:
									img.set_pixel(ix, iy, ink)

static func _stamp_skull_on_image(img: Image, mid: Vector2, r: float) -> void:
	var skull := Color(0.93, 0.90, 0.85, 0.96)
	var dark := Color(0.06, 0.06, 0.08, 0.96)
	var x0 := maxi(0, int(mid.x - r * 1.2))
	var x1 := mini(img.get_width() - 1, int(mid.x + r * 1.2))
	var y0 := maxi(0, int(mid.y - r * 1.2))
	var y1 := mini(img.get_height() - 1, int(mid.y + r * 1.3))
	for y in range(y0, y1 + 1):
		for x in range(x0, x1 + 1):
			if img.get_pixel(x, y).a < 0.35:
				continue
			var p := (Vector2(x, y) - mid) / maxf(1.0, r)
			var cranium := p.distance_to(Vector2(0, -0.15)) <= 0.82
			var jaw := absf(p.x) <= 0.44 and p.y >= 0.35 and p.y <= 0.88
			if cranium or jaw:
				var eye_l := p.distance_to(Vector2(-0.30, -0.10)) <= 0.20
				var eye_r := p.distance_to(Vector2(0.30, -0.10)) <= 0.20
				var nose := absf(p.x) <= 0.10 and p.y >= 0.12 and p.y <= 0.32
				var teeth := p.y >= 0.62 and (absf(p.x) < 0.04 or absf(absf(p.x) - 0.22) < 0.04)
				img.set_pixel(x, y, dark if (eye_l or eye_r or nose or teeth) else skull)

# ---------- Persistent Token Auras (Spirit Guardians, Fire Shield) ----------

func _sync_auras(rec: Dictionary, toks: Array) -> void:
	var seen := {}
	var bench: Dictionary = mv._bench()
	var sq_ft := maxi(1, MP.feet(rec))
	for i in toks.size():
		if bench.has(i) or mv._fog_hides(i):
			continue
		var tk: Dictionary = toks[i]
		for a in mv._auras_for(tk):
			var key := "%s|%s" % [str(tk.get("id", i)), str(a.get("name", ""))]
			seen[key] = true
			var sig := JSON.stringify(a)
			var mi: MeshInstance3D = _aura_nodes.get(key)
			if not is_instance_valid(mi) or str(mi.get_meta("sig", "")) != sig:
				if is_instance_valid(mi):
					mi.queue_free()
				var pm := PlaneMesh.new()
				pm.size = Vector2.ONE
				mi = MeshInstance3D.new()
				mi.mesh = pm
				mi.material_override = _spatial_aura_material(a)
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				mi.set_meta("sig", sig)
				_auras_root.add_child(mi)
				_aura_nodes[key] = mi
			var sp: int = mv._span(tk)
			var tr_sq := (0.31 if Monsters.token_size(tk).begins_with("T") else 0.43) if sp == 1 else (float(sp) * 0.47)
			var sq_pos := _drag_to if i == _drag_token else Vector2i(int(tk.get("c", 0)), int(tk.get("r", 0)))
			var mid := Vector2(sq_pos) + Vector2(sp, sp) * 0.5
			var pl: Array = SpellFx.aura_place(a, mid, tr_sq, 1.0, sq_ft, sp)
			var rr: Rect2 = pl[0]
			mi.scale = Vector3(rr.size.x, 1.0, rr.size.y)
			mi.position = Vector3(mid.x, 0.022, mid.y)
			var smat := mi.material_override as ShaderMaterial
			if smat != null:
				smat.set_shader_parameter("ring", pl[1])
				smat.set_shader_parameter("inner", pl[2])
				smat.set_shader_parameter("t", mv._aura_t)

	for k in _aura_nodes.keys():
		if not seen.has(k):
			if is_instance_valid(_aura_nodes[k]):
				_aura_nodes[k].queue_free()
			_aura_nodes.erase(k)

# ---------- 3D Target Arcs, Ruler, Point-Here Rings, and Area Spell Aiming ----------

func _sync_targets_and_overlays(rec: Dictionary, toks: Array) -> void:
	var bench: Dictionary = mv._bench()
	var shown: String = mv._aims_shown()
	var arcs_data := []
	for i in toks.size():
		if bench.has(i) or mv._fog_hides(i):
			continue
		var tk: Dictionary = toks[i]
		var tid := str(tk.get("target", ""))
		if tid == "":
			continue
		var my_id := str(tk.get("id", ""))
		var j: int = mv._token_index(tid)
		var show_it: bool = (shown == "all") or (shown != "" and shown == my_id) or (i == mv._sel) or (j >= 0 and j == mv._sel) or (tk.get("me", false) and mv._sel < 0)
		if not show_it:
			continue
		if j < 0 or j == i or bench.has(j) or mv._fog_hides(j):
			continue
		var from_m: Vector2 = Vector2(float(tk.get("c", 0)), float(tk.get("r", 0))) + Vector2.ONE * float(mv._span(tk)) * 0.5
		var to_m: Vector2 = Vector2(float(toks[j].get("c", 0)), float(toks[j].get("r", 0))) + Vector2.ONE * float(mv._span(toks[j])) * 0.5
		var acol: Color = mv.aim_color(tk)
		arcs_data.append([from_m, to_m, acol])

	var ruler_pair := []
	if mv._ruler_on and mv._ruler.size() == 2:
		var a_sq := Vector2(mv._ruler[0]) + Vector2(0.5, 0.5)
		var b_sq := Vector2(mv._ruler[1]) + Vector2(0.5, 0.5)
		if mv._ruler_tok != "":
			for tk in toks:
				if str(tk.get("id", "")) == mv._ruler_tok:
					a_sq = Vector2(float(tk.get("c", 0)), float(tk.get("r", 0))) + Vector2.ONE * mv._span(tk) * 0.5
					break
		ruler_pair = [a_sq, b_sq]

	var ap_sig = null
	# A spell's area, or the DM's room picker (Fight!, an encounter: ui/enc_place.gd) in the same place.
	var pick = _pick_look()
	if pick != null:
		ap_sig = pick
	elif mv.area_place != null and is_instance_valid(mv.area_place):
		ap_sig = [mv.area_place._area(), mv.area_place._far(), mv.area_place.safe.keys()]

	var tsig := [arcs_data, ruler_pair, ap_sig]
	if tsig == _targets_sig:
		return
	_targets_sig = tsig

	for c in _targets_root.get_children():
		c.queue_free()

	for arc in arcs_data:
		_targets_root.add_child(_build_target_arc_3d(arc[0], arc[1], arc[2]))
	if ruler_pair.size() == 2:
		_targets_root.add_child(_build_ruler_3d(ruler_pair[0], ruler_pair[1]))
	if pick != null:
		_build_pick_3d(pick)
	elif mv.area_place != null and is_instance_valid(mv.area_place):
		_build_area_place_3d(rec, mv.area_place, bench)

# What the room picker shows now (ui/enc_place.gd look_3d), or null when it isn't out.
func _pick_look() -> Variant:
	var ap = mv.area_place
	return ap.look_3d() if ap != null and is_instance_valid(ap) and ap.has_method("look_3d") else null

# The room picker on the floor: the chosen area filled, its outline and the other rooms' dashed. The
# lines show through the walls that stand on them. The ticks are _draw_hud's.
func _build_pick_3d(l: Dictionary) -> void:
	for poly in l.fills:
		var tris := Geometry2D.triangulate_polygon(poly)
		if tris.is_empty():
			continue
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for i in tris:
			st.add_vertex(Vector3(poly[i].x, 0.028, poly[i].y))
		_pick_mesh("PickFill", st, Color(mv.t.accent, 0.3), false)
	for ln in l.lines:
		var pts: PackedVector2Array = ln[0]
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var any := false
		for k in pts.size():
			var a := pts[k]
			var b := pts[(k + 1) % pts.size()]
			var far := a.distance_to(b)
			if far < 0.01:
				continue
			any = true
			var way := (b - a) / far
			var side := way.orthogonal() * (0.03 if ln[2] else 0.05)
			var dash := 0.3 if ln[2] else far
			var at := 0.0
			while at < far:
				var p := a + way * at
				var q := a + way * minf(far, at + dash)
				for v in [p - side, p + side, q + side, p - side, q + side, q - side]:
					st.add_vertex(Vector3(v.x, 0.034, v.y))
				at += dash * 2.0
		if any:
			_pick_mesh("PickLine", st, ln[1], true)

func _pick_mesh(nm: String, st: SurfaceTool, col: Color, through: bool) -> void:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.no_depth_test = through
	mat.albedo_color = col
	var mi := MeshInstance3D.new()
	mi.name = nm
	mi.mesh = st.commit()
	mi.material_override = mat
	_targets_root.add_child(mi, true)

func _sync_points_3d() -> void:
	if not is_instance_valid(_points_root):
		return
	for c in _points_root.get_children():
		c.queue_free()
	if mv == null or mv._points.is_empty():
		return
	var mob := _is_mobile()
	var now_ms := Time.get_ticks_msec()
	var keep_pts := []
	for pt in mv._points:
		var t0 := int(pt.get("t0", pt.get("at", now_ms)))
		var age_p := float(now_ms - t0) / 3500.0
		if age_p < 0.0 or age_p >= 1.0:
			continue
		keep_pts.append(pt)
		var c_sq := Vector2(pt.sq) + Vector2(0.5, 0.5)
		for ring_k in 2:
			var ph: float = fposmod(age_p * 2.2 + float(ring_k) * 0.5, 1.0)
			var tm := TorusMesh.new()
			tm.inner_radius = 0.18 + ph * 0.55
			tm.outer_radius = tm.inner_radius + 0.06
			tm.rings = 16 if mob else 28
			tm.ring_segments = 6 if mob else 8
			var pmat := StandardMaterial3D.new()
			pmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			pmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			pmat.albedo_color = Color(mv.t.accent, (1.0 - ph) * (1.0 - age_p * 0.6))
			var pmi := MeshInstance3D.new()
			pmi.mesh = tm
			pmi.material_override = pmat
			pmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			pmi.position = Vector3(c_sq.x, 0.032, c_sq.y)
			_points_root.add_child(pmi)
	mv._points = keep_pts

func _build_target_arc_3d(a: Vector2, b: Vector2, col: Color) -> Node3D:
	var n := Node3D.new()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	var dist := a.distance_to(b)
	var lift := clampf(dist * 0.14, 0.18, 0.85)
	var d2 := (b - a).normalized() if dist > 0.01 else Vector2.RIGHT
	var side := Vector3(-d2.y, 0.0, d2.x) * 0.045
	var segs := 20
	for k in segs + 1:
		var u := float(k) / float(segs)
		var p2 := a.lerp(b, u)
		var y := 0.08 + sin(u * PI) * lift
		var center := Vector3(p2.x, y, p2.y)
		var w := 1.0 - u * 0.25
		st.add_vertex(center - side * w)
		st.add_vertex(center + side * w)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_color = Color(col, 0.86)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	n.add_child(mi)

	var ring := TorusMesh.new()
	ring.inner_radius = 0.22
	ring.outer_radius = 0.29
	ring.rings = 24
	ring.ring_segments = 8
	var rmi := MeshInstance3D.new()
	rmi.mesh = ring
	rmi.material_override = mat
	rmi.position = Vector3(b.x, 0.03, b.y)
	n.add_child(rmi)
	return n

func _build_ruler_3d(a: Vector2, b: Vector2) -> Node3D:
	var n := Node3D.new()
	var gold := Color(1.0, 0.85, 0.30, 0.95)
	var d := b - a
	var len_r := d.length()
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = gold
	if len_r > 0.05:
		var bm := BoxMesh.new()
		bm.size = Vector3(len_r, 0.025, 0.07)
		var lmi := MeshInstance3D.new()
		lmi.mesh = bm
		lmi.material_override = mat
		var mid := (a + b) * 0.5
		lmi.position = Vector3(mid.x, 0.04, mid.y)
		lmi.rotation.y = -atan2(d.y, d.x)
		n.add_child(lmi)
	for p in [a, b]:
		var sm := SphereMesh.new()
		sm.radius = 0.10
		sm.height = 0.20
		var smi := MeshInstance3D.new()
		smi.mesh = sm
		smi.material_override = mat
		smi.position = Vector3(p.x, 0.05, p.y)
		n.add_child(smi)
	return n

func _build_area_place_3d(rec: Dictionary, ap, bench: Dictionary) -> void:
	var sq_ft := maxi(1, MP.feet(rec))
	var area: Dictionary = ap._shown()
	var far: bool = ap._far()
	var edge := Color(0.62, 0.62, 0.65, 0.9) if far else Color(1.0, 0.60, 0.20, 0.95)
	var caster: Dictionary = ap._caster()
	var rings := []  # [middle, feet, colour]: the spell's range, and 2024's Call Lightning's cloud
	if not caster.is_empty() and int(ap.spec.get("range", 0)) > 0 and not ap._from_self():
		rings.append([Vector2(float(caster.get("c", 0)) + 0.5, float(caster.get("r", 0)) + 0.5), float(ap.spec.range), Color(0.5, 0.72, 1.0, 0.55)])
	if ap.spec.has("cloud"):
		rings.append([Area.cloud_at(ap.spec), float(Area.CLOUD_FT), Area.CLOUD_RING])
	for ring in rings:
		var cmid: Vector2 = ring[0]
		var rr: float = ring[1] / float(sq_ft)
		var rng_m := TorusMesh.new()
		rng_m.inner_radius = maxf(0.2, rr - 0.04)
		rng_m.outer_radius = rr + 0.04
		rng_m.rings = 64
		rng_m.ring_segments = 8
		var rmat := StandardMaterial3D.new()
		rmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		rmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		rmat.albedo_color = ring[2]
		var rmi := MeshInstance3D.new()
		rmi.mesh = rng_m
		rmi.material_override = rmat
		rmi.position = Vector3(cmid.x, 0.025, cmid.y)
		_targets_root.add_child(rmi)

	var pts2 := PackedVector2Array()
	var sqs = Area.squares(area, sq_ft)  # walls cut it: the squares it gets to (else null)
	var tris := PackedVector2Array()
	var ln := PackedVector2Array()
	if sqs != null:
		for q in sqs:
			var p := Vector2(q)
			tris.append_array([p, p + Vector2.RIGHT, p + Vector2.ONE, p, p + Vector2.ONE, p + Vector2.DOWN])
		ln = Area.edges(sqs)
	elif str(area.get("shape", "sphere")) == "sphere":
		var rad := float(ap.spec.size) / float(sq_ft)
		var at: Vector2 = area.at
		for k in 48:
			var ang := TAU * float(k) / 48.0
			pts2.append(at + Vector2(cos(ang), sin(ang)) * rad)
	else:
		for q in Area.outline(area, sq_ft):
			pts2.append(q)

	if pts2.size() >= 3:
		for ti in Geometry2D.triangulate_polygon(pts2):
			tris.append(pts2[ti])
		for k in pts2.size():
			ln.append_array([pts2[k], pts2[(k + 1) % pts2.size()]])
	if ln.size():
		if tris.size() >= 3:
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			for p in tris:
				st.add_vertex(Vector3(p.x, 0.028, p.y))
			var fmat := StandardMaterial3D.new()
			fmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			fmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			fmat.cull_mode = BaseMaterial3D.CULL_DISABLED
			fmat.albedo_color = Color(edge, 0.24)
			var fmi := MeshInstance3D.new()
			fmi.mesh = st.commit()
			fmi.material_override = fmat
			_targets_root.add_child(fmi)

		var st_l := SurfaceTool.new()
		st_l.begin(Mesh.PRIMITIVE_LINES)
		for k in range(0, ln.size(), 2):
			var p0 := ln[k]
			var p1 := ln[k + 1]
			_add_thick_line_3d(st_l, Vector3(p0.x, 0.034, p0.y), Vector3(p1.x, 0.034, p1.y))
		var lmat := StandardMaterial3D.new()
		lmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		lmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		lmat.albedo_color = edge
		var lmi := MeshInstance3D.new()
		lmi.mesh = st_l.commit()
		lmi.material_override = lmat
		_targets_root.add_child(lmi)

	# Highlight tokens caught inside the spell area (monsters red, allies blue, sculpted soft blue).
	var spared: Dictionary = ap._spared(ap._inside())
	for x in ap._inside_seen():
		var ti_in: int = x[0]
		if bench.has(ti_in):
			continue
		var tk_in: Dictionary = x[1]
		var is_m: bool = x[2]
		var kept: bool = spared.has(str(tk_in.get("id", "")))
		var tcol := Color(0.55, 0.78, 1.0, 0.55) if kept else (Color("eb5046") if is_m else Color(0.42, 0.78, 1.0))
		var sp_in: int = mv._span(tk_in)
		var r_in := (0.46 if sp_in == 1 else float(sp_in) * 0.5)
		var mid_in := Vector2(float(tk_in.get("c", 0)), float(tk_in.get("r", 0))) + Vector2(sp_in, sp_in) * 0.5
		var tm := TorusMesh.new()
		tm.inner_radius = r_in
		tm.outer_radius = r_in + 0.09
		tm.rings = 28
		tm.ring_segments = 8
		var tmat := StandardMaterial3D.new()
		tmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		tmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		tmat.albedo_color = tcol
		var tmi := MeshInstance3D.new()
		tmi.mesh = tm
		tmi.material_override = tmat
		tmi.position = Vector3(mid_in.x, 0.038, mid_in.y)
		_targets_root.add_child(tmi)

# ---------- 3D SpellFx Shaders & AttackFx Projectiles/Swings with Godot 4.8 Trail3D ----------

func _clear_fx_nodes() -> void:
	for k in _burst_nodes:
		if is_instance_valid(_burst_nodes[k].get("root")):
			_burst_nodes[k].root.queue_free()
	_burst_nodes.clear()
	for k in _swing_nodes:
		if is_instance_valid(_swing_nodes[k].get("root")):
			_swing_nodes[k].root.queue_free()
	_swing_nodes.clear()

static func _make_trail_3d(cols: Array, width: float, life_s: float) -> Trail3D:
	var tr := Trail3D.new()
	tr.emitting = true
	tr.limit_mode = Trail3D.LIMIT_MODE_LIFETIME
	tr.lifetime = life_s
	tr.min_section_length = 0.04
	tr.width = width
	tr.mesh_alignment = LineBase3D.MESH_ALIGNMENT_BILLBOARD
	tr.material_mode = LineBase3D.MATERIAL_MODE_ADD
	var curve := Curve.new()
	curve.add_point(Vector2(0.0, 1.0))
	curve.add_point(Vector2(0.5, 0.55))
	curve.add_point(Vector2(1.0, 0.0))
	tr.width_curve = curve
	var c_hot: Color = cols[2] if cols.size() >= 3 else cols[1]
	var c_mid: Color = cols[1] if cols.size() >= 3 else cols[0]
	var c_dark: Color = cols[0]
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.38, 1.0])
	grad.colors = PackedColorArray([Color(c_hot, 0.95), Color(c_mid, 0.72), Color(c_dark, 0.0)])
	tr.color_gradient = grad
	return tr

func _sync_bursts_and_swings(rec: Dictionary) -> void:
	var now := Time.get_ticks_msec()
	var sq_ft := maxi(1, MP.feet(rec))

	# 1. Spell bursts (_bursts): arcing 3D spell bead with Trail3D -> 3D spatial SpellFx shaders!
	var keep_bursts := []
	var live_bkeys := {}
	for bi in mv._bursts.size():
		var b: Dictionary = mv._bursts[bi]
		var el := float(now - int(b.t0)) / 1000.0
		var fly: float = SpellFx.FLY if b.from != null else 0.0
		var has_fx: bool = b.get("has", false)
		var life_b: float = float(b.get("life", SpellFx.LIFE))
		var age := el - fly
		if age > ((life_b + (0.1 if b.has("tok") else 0.8)) if has_fx else 1.3):
			if is_instance_valid(b.get("rect")) and b.get("rect") is ColorRect:
				b.rect.queue_free()
			continue
		keep_bursts.append(b)
		if age < 0.0 and b.from == null:
			continue
		var bkey := "%d_%s_%s" % [int(b.t0), str(b.get("fx", "")), str(b.at)]
		live_bkeys[bkey] = true
		var node_d: Dictionary = _burst_nodes.get(bkey, {})
		if node_d.is_empty() or not is_instance_valid(node_d.get("root")):
			node_d = _create_burst_3d(b, sq_ft)
			_fx_root.add_child(node_d.root)
			_burst_nodes[bkey] = node_d
		_update_burst_3d(node_d, b, el, fly, age, sq_ft)
	mv._bursts = keep_bursts

	for k in _burst_nodes.keys():
		if not live_bkeys.has(k):
			if is_instance_valid(_burst_nodes[k].get("root")):
				_burst_nodes[k].root.queue_free()
			_burst_nodes.erase(k)

	# 2. Weapon & spell attacks (_swings): 3D flying shots / Magic Missiles / beams / melee slashes with Trail3D!
	mv._swings = mv._swings.filter(func(p): return not AttackFx.done(p))
	var live_skeys := {}
	for si in mv._swings.size():
		var p: Dictionary = mv._swings[si]
		var skey := "%d_%s_%s" % [int(p.t0), str(p.get("id", si)), str(p.kind)]
		live_skeys[skey] = true
		var snode: Dictionary = _swing_nodes.get(skey, {})
		if snode.is_empty() or not is_instance_valid(snode.get("root")):
			snode = _create_swing_3d(p)
			_fx_root.add_child(snode.root)
			_swing_nodes[skey] = snode
		_update_swing_3d(snode, p)

	for k in _swing_nodes.keys():
		if not live_skeys.has(k):
			if is_instance_valid(_swing_nodes[k].get("root")):
				_swing_nodes[k].root.queue_free()
			_swing_nodes.erase(k)

func _create_burst_3d(b: Dictionary, sq_ft: int) -> Dictionary:
	var root_n := Node3D.new()
	var fx := str(b.get("fx", ""))
	var dt := str(b.get("dt", ""))
	var ramp_cols: Array = SpellFx.ramp(SpellFx.ramp_key(fx, dt))

	# Flying caster bead + Trail3D ribbon!
	var bead_n := Node3D.new()
	var orb_m := SphereMesh.new()
	orb_m.radius = 0.14
	orb_m.height = 0.28
	var omat := StandardMaterial3D.new()
	omat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	omat.albedo_color = ramp_cols[2]
	var omi := MeshInstance3D.new()
	omi.mesh = orb_m
	omi.material_override = omat
	bead_n.add_child(omi)

	var halo_m := SphereMesh.new()
	halo_m.radius = 0.24
	halo_m.height = 0.48
	var hmat := StandardMaterial3D.new()
	hmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	hmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	hmat.albedo_color = Color(ramp_cols[1], 0.55)
	var hmi := MeshInstance3D.new()
	hmi.mesh = halo_m
	hmi.material_override = hmat
	bead_n.add_child(hmi)

	var trail := _make_trail_3d(ramp_cols, 0.28, 0.34)
	bead_n.add_child(trail)
	if b.from is Vector2:
		var p0: Vector2 = b.from
		bead_n.position = Vector3(p0.x, 0.65, p0.y)
	root_n.add_child(bead_n)

	# 3D Spatial SpellFx floor projection + vertical rising plume billboard!
	var floor_mi: MeshInstance3D = null
	var plume_mi: MeshInstance3D = null
	var floor_mat: ShaderMaterial = null
	var plume_mat: ShaderMaterial = null
	var life_b := float(b.get("life", SpellFx.LIFE))
	if b.get("has", false) and _spatial_shader(fx) != null:
		var to_sq := func(q: Vector2) -> Vector2: return q
		var rr: Rect2 = SpellFx.rect_for(b.area, sq_ft, to_sq, 1.0, b.at, int(b.feet))
		if b.has("tok"):
			var side := 3.0 * float(b.tok)
			rr = Rect2((b.at as Vector2) - Vector2(side, side) * 0.5, Vector2(side, side))
		var center := rr.get_center()

		floor_mat = _spatial_fx_material(fx, dt, b.area, life_b, bool(b.get("arriving", false)))
		floor_mat.render_priority = 8
		var pm := PlaneMesh.new()
		pm.size = rr.size
		floor_mi = MeshInstance3D.new()
		floor_mi.mesh = pm
		floor_mi.material_override = floor_mat
		floor_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		floor_mi.position = Vector3(center.x, 0.036, center.y)
		floor_mi.visible = false
		root_n.add_child(floor_mi)

		# Rising vertical Y-billboard plume for sphere/cube/single-creature bursts so flames,
		# portals, frost blasts, and healing motes rise off the tabletop floor in 3D!
		var sh_kind := str(b.area.get("shape", "sphere"))
		if sh_kind in ["sphere", "cube"] or b.has("tok"):
			plume_mat = _spatial_fx_material(fx, dt, {"shape": "sphere"}, life_b, bool(b.get("arriving", false)))
			plume_mat.render_priority = 9
			var qm := QuadMesh.new()
			var pw := minf(rr.size.x * 0.85, 4.8)
			qm.size = Vector2(pw, pw * 0.82)
			plume_mi = MeshInstance3D.new()
			plume_mi.mesh = qm
			plume_mi.material_override = plume_mat
			plume_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			plume_mi.position = Vector3(center.x, pw * 0.34, center.y)
			plume_mi.visible = false
			root_n.add_child(plume_mi)

	var light := OmniLight3D.new()
	light.light_color = ramp_cols[1]
	light.omni_range = clampf(float(b.feet) / float(sq_ft) * 1.8, 2.5, 12.0)
	light.light_energy = 0.0
	var at_v: Vector2 = b.at
	light.position = Vector3(at_v.x, 0.85, at_v.y)
	root_n.add_child(light)

	return {"root": root_n, "bead": bead_n, "trail": trail, "floor_mi": floor_mi, "plume_mi": plume_mi, "floor_mat": floor_mat, "plume_mat": plume_mat, "light": light}

func _update_burst_3d(d: Dictionary, b: Dictionary, el: float, fly: float, age: float, _sq_ft: int) -> void:
	var bead_n: Node3D = d.bead
	var trail: Trail3D = d.trail
	var light: OmniLight3D = d.light
	if age < 0.0 and b.from is Vector2:
		var a0: Vector2 = b.from
		var a1: Vector2 = b.at
		var f := clampf(el / maxf(0.01, fly), 0.0, 1.0)
		var p2 := a0.lerp(a1, f)
		var arc_h := clampf(a0.distance_to(a1) * 0.24, 0.6, 2.8)
		bead_n.visible = true
		trail.emitting = true
		bead_n.position = Vector3(p2.x, 0.55 + sin(f * PI) * arc_h, p2.y)
		light.position = bead_n.position
		light.light_energy = 1.25
		return

	trail.emitting = false
	bead_n.visible = false
	var life_b := float(b.get("life", SpellFx.LIFE))
	var fade := 1.0 - clampf((age - (life_b - 0.8)) / 0.8, 0.0, 1.0)
	light.light_energy = clampf(1.6 * fade, 0.0, 1.8)
	if is_instance_valid(d.floor_mi):
		d.floor_mi.visible = true
		(d.floor_mat as ShaderMaterial).set_shader_parameter("age", age)
	if is_instance_valid(d.plume_mi):
		d.plume_mi.visible = true
		# Rotate vertical plume to face the camera around Y!
		if is_instance_valid(_cam):
			var cpos := _cam.global_position
			var ppos: Vector3 = d.plume_mi.global_position
			d.plume_mi.rotation.y = atan2(cpos.x - ppos.x, cpos.z - ppos.z)
		(d.plume_mat as ShaderMaterial).set_shader_parameter("age", age)

func _create_swing_3d(p: Dictionary) -> Dictionary:
	var root_n := Node3D.new()
	var cols: Array = AttackFx._cols(p)
	var ramp3 := [cols[0].darkened(0.35), cols[0], cols[1]]
	var kind := str(p.kind)
	var look := str(p.get("look", ""))
	var darts := []

	if kind == "missiles":
		for n in 3:
			var dn := _build_projectile_head("missiles", cols)
			var tr := _make_trail_3d(ramp3, 0.16, 0.26)
			dn.add_child(tr)
			dn.position = Vector3((p.a as Vector2).x, 0.62, (p.a as Vector2).y)
			root_n.add_child(dn)
			darts.append({"node": dn, "trail": tr})
	elif look == "smite":
		pass
	elif look in ["crackle", "ray"]:
		var beam_mi := MeshInstance3D.new()
		var bmat := StandardMaterial3D.new()
		bmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		bmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		bmat.cull_mode = BaseMaterial3D.CULL_DISABLED
		bmat.albedo_color = cols[1]
		beam_mi.material_override = bmat
		root_n.add_child(beam_mi)
		darts.append({"beam": beam_mi, "mat": bmat})
	elif AttackFx.is_shot(kind):
		var head := _build_projectile_head(kind, cols)
		var tr2 := _make_trail_3d(ramp3, 0.20 if kind == "spell" else 0.12, 0.28)
		head.add_child(tr2)
		head.position = Vector3((p.a as Vector2).x, 0.62, (p.a as Vector2).y)
		root_n.add_child(head)
		darts.append({"node": head, "trail": tr2})
	else:
		# Melee weapon tip + Trail3D slash wake + immediate 3D arc ribbon!
		var tip := _build_melee_weapon_3d(kind, cols)
		var tr3 := _make_trail_3d(ramp3, 0.24, 0.20)
		tip.add_child(tr3)
		tip.position = Vector3((p.a as Vector2).x, 0.62, (p.a as Vector2).y)
		root_n.add_child(tip)
		var arc_mi := MeshInstance3D.new()
		var amat := StandardMaterial3D.new()
		amat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		amat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		amat.cull_mode = BaseMaterial3D.CULL_DISABLED
		amat.albedo_color = Color(cols[0], 0.72)
		arc_mi.material_override = amat
		root_n.add_child(arc_mi)
		darts.append({"node": tip, "trail": tr3, "arc": arc_mi, "mat": amat})

	# Impact burst / Divine Smite shader burst on hit!
	var burst_mi: MeshInstance3D = null
	var burst_mat: ShaderMaterial = null
	if kind == "spell" or look == "smite":
		var bfx := "radiant_rays" if look == "smite" else SpellFx.pick("", str(p.glow) if str(p.glow) != "" else "force")
		if bfx == "":
			bfx = "force_pulse"
		burst_mat = _spatial_fx_material(bfx, str(p.glow) if str(p.glow) != "" else "radiant", {"shape": "sphere"}, AttackFx.SMITE_T if look == "smite" else AttackFx.BURST)
		if burst_mat != null:
			burst_mat.render_priority = 9
			var pm := PlaneMesh.new()
			var side := maxf(1.5, float(p.rb) * 4.5)
			pm.size = Vector2(side, side)
			burst_mi = MeshInstance3D.new()
			burst_mi.mesh = pm
			burst_mi.material_override = burst_mat
			burst_mi.position = Vector3((p.b as Vector2).x, 0.042, (p.b as Vector2).y)
			burst_mi.visible = false
			root_n.add_child(burst_mi)

	var spark_mi := MeshInstance3D.new()
	var sp_m := SphereMesh.new()
	sp_m.radius = 0.20
	sp_m.height = 0.40
	var sp_mat := StandardMaterial3D.new()
	sp_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sp_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sp_mat.albedo_color = Color(cols[1], 0.0)
	spark_mi.mesh = sp_m
	spark_mi.material_override = sp_mat
	spark_mi.position = Vector3((p.b as Vector2).x, 0.62, (p.b as Vector2).y)
	spark_mi.visible = false
	root_n.add_child(spark_mi)

	return {"root": root_n, "darts": darts, "burst_mi": burst_mi, "burst_mat": burst_mat, "spark": spark_mi, "spark_mat": sp_mat}

func _build_projectile_head(kind: String, cols: Array) -> Node3D:
	var n := Node3D.new()
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = cols[1]
	if kind in ["arrow", "bolt", "dart", "throw_spear", "throw_dagger"]:
		var shaft := BoxMesh.new()
		shaft.size = Vector3(0.035, 0.035, 0.48 if kind != "throw_dagger" else 0.30)
		var smat := StandardMaterial3D.new()
		smat.albedo_color = Color(0.62, 0.44, 0.26) if kind in ["arrow", "bolt", "throw_spear"] else cols[0]
		var smi := MeshInstance3D.new()
		smi.mesh = shaft
		smi.material_override = smat
		n.add_child(smi)

		var tip_m := CylinderMesh.new()
		tip_m.top_radius = 0.0
		tip_m.bottom_radius = 0.06
		tip_m.height = 0.16
		var tmi := MeshInstance3D.new()
		tmi.mesh = tip_m
		tmi.material_override = mat
		tmi.rotation.x = -PI * 0.5
		tmi.position.z = -0.26
		n.add_child(tmi)
	elif kind in ["throw_axe", "throw_hammer"]:
		var head_m := BoxMesh.new()
		head_m.size = Vector3(0.06, 0.24, 0.18)
		var hmi := MeshInstance3D.new()
		hmi.mesh = head_m
		hmi.material_override = mat
		n.add_child(hmi)
	else:
		var orb := SphereMesh.new()
		orb.radius = 0.11 if kind != "missiles" else 0.085
		orb.height = orb.radius * 2.0
		var omi := MeshInstance3D.new()
		omi.mesh = orb
		omi.material_override = mat
		n.add_child(omi)

	# Immediate luminous wake streak attached behind the head so frame-1 snapshots also look crisp!
	var wake := BoxMesh.new()
	wake.size = Vector3(0.05, 0.05, 0.44)
	var wmat := StandardMaterial3D.new()
	wmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	wmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	wmat.albedo_color = Color(cols[0], 0.55)
	var wmi := MeshInstance3D.new()
	wmi.mesh = wake
	wmi.material_override = wmat
	wmi.position.z = 0.26
	n.add_child(wmi)
	return n

func _build_melee_weapon_3d(kind: String, cols: Array) -> Node3D:
	var n := Node3D.new()
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = cols[1]
	var blade := BoxMesh.new()
	blade.size = Vector3(0.06, 0.04, 0.55 if not (kind in ["claw", "bite", "slam", "touch"]) else 0.26)
	var bmi := MeshInstance3D.new()
	bmi.mesh = blade
	bmi.material_override = mat
	n.add_child(bmi)
	return n

func _update_swing_3d(d: Dictionary, p: Dictionary) -> void:
	var age := AttackFx.age_of(p)
	var A: Vector2 = p.a
	var B: Vector2 = p.b
	if A.distance_to(B) < 0.05:
		return
	var kind := str(p.kind)
	var look := str(p.get("look", ""))
	var hit: bool = p.how in ["hit", "resist"]
	var T: float = float(p.hit_t)
	var dir := (B - A).normalized()
	var side := Vector2(-dir.y, dir.x) * (1.0 if float(p.seed) > 0.5 else -1.0)
	var start2 := A + dir * float(p.ra) * 0.8

	if look == "smite":
		if hit and is_instance_valid(d.burst_mi):
			d.burst_mi.visible = true
			(d.burst_mat as ShaderMaterial).set_shader_parameter("age", age)
		return

	if kind == "missiles":
		var end_m := B - dir * float(p.rb) * 0.3
		for n in 3:
			var entry: Dictionary = d.darts[n]
			var dn: Node3D = entry.node
			var tr: Trail3D = entry.trail
			var da := age - float(n) * 0.06
			if da < 0.0 or da > T + AttackFx.AFTER:
				dn.visible = false
				tr.emitting = false
				continue
			var u := clampf(da / maxf(0.01, T), 0.0, 1.0)
			var bend: float = [0.32, -0.26, 0.12][n] * A.distance_to(B)
			var p2 := start2.lerp(end_m, u) + Vector2(-dir.y, dir.x) * sin(u * PI) * bend
			var lift_m: float = [0.35, 0.15, 0.48][n]
			var y: float = 0.62 + sin(u * PI) * lift_m
			var next_u := minf(1.0, u + 0.05)
			var next2 := start2.lerp(end_m, next_u) + Vector2(-dir.y, dir.x) * sin(next_u * PI) * bend
			var pos3 := Vector3(p2.x, y, p2.y)
			dn.visible = da <= T
			tr.emitting = da <= T
			if pos3.distance_to(Vector3(next2.x, y, next2.y)) > 0.01:
				dn.look_at_from_position(pos3, Vector3(next2.x, y, next2.y), Vector3.UP)
			else:
				dn.position = pos3
		_update_hit_spark(d, hit, age, T, 0.0, B - dir * float(p.rb) * 0.3)
		return

	if AttackFx.is_shot(kind):
		var end2 := B - dir * float(p.rb) * 0.75
		var dur := T
		if p.how == "miss":
			end2 = B + side * (float(p.rb) + 0.45) + dir * 1.3
			dur = T * 1.3
		elif p.how == "save":
			end2 = B + dir * 1.5
			dur = T * 1.3

		if look in ["crackle", "ray"]:
			if p.how == "miss":
				end2 = B + side * (float(p.rb) + 0.45)
			var bentry: Dictionary = d.darts[0]
			var bmi: MeshInstance3D = bentry.beam
			var fade_b := 1.0 - clampf((age - dur) / AttackFx.AFTER, 0.0, 1.0) if age > dur else 1.0
			bmi.visible = fade_b > 0.02
			if bmi.visible:
				bmi.mesh = _build_beam_mesh_3d(start2, end2, look == "crackle", age, float(p.seed))
				(bentry.mat as StandardMaterial3D).albedo_color.a = fade_b * 0.92
			if kind == "spell" and hit and age >= dur * 0.5 and is_instance_valid(d.burst_mi):
				d.burst_mi.visible = true
				(d.burst_mat as ShaderMaterial).set_shader_parameter("age", maxf(0.0, age - dur * 0.5) * 3.2)
			return

		var sentry: Dictionary = d.darts[0]
		var head: Node3D = sentry.node
		var strl: Trail3D = sentry.trail
		var u2 := clampf(age / maxf(0.01, dur), 0.0, 1.0)
		var bend2 := A.distance_to(B) * (0.12 if kind == "stone" else (0.0 if kind == "spell" else 0.06)) * (-1.0 if float(p.seed) < 0.5 else 1.0)
		var nrm2 := Vector2(-dir.y, dir.x)
		var p_now := start2.lerp(end2, u2) + nrm2 * sin(u2 * PI) * bend2
		var arc_y := 0.62 + sin(u2 * PI) * clampf(A.distance_to(B) * 0.08, 0.12, 0.75)
		var u_nxt := minf(1.0, u2 + 0.04)
		var p_nxt := start2.lerp(end2, u_nxt) + nrm2 * sin(u_nxt * PI) * bend2
		var pos_now := Vector3(p_now.x, arc_y, p_now.y)
		var pos_nxt := Vector3(p_nxt.x, arc_y, p_nxt.y)
		head.visible = age <= dur
		strl.emitting = age <= dur
		if pos_now.distance_to(pos_nxt) > 0.005:
			head.look_at_from_position(pos_now, pos_nxt, Vector3.UP)
		else:
			head.position = pos_now
		if kind.begins_with("throw_"):
			head.rotate_object_local(Vector3.RIGHT, age * 18.0)

		if kind == "spell" and hit and age >= dur and is_instance_valid(d.burst_mi):
			d.burst_mi.visible = true
			(d.burst_mat as ShaderMaterial).set_shader_parameter("age", (age - dur) * (SpellFx.LIFE / AttackFx.BURST))
		_update_hit_spark(d, hit, age, dur, 0.0, end2)
		return

	# Melee swing / thrust / claw / bite!
	var mentry: Dictionary = d.darts[0]
	var tip: Node3D = mentry.node
	var mtrl: Trail3D = mentry.trail
	var arc_mi: MeshInstance3D = mentry.arc
	var u_m := clampf(age / AttackFx.SWING, 0.0, 1.0)
	var fade_m := 1.0 - clampf((age - AttackFx.SWING) / AttackFx.AFTER, 0.0, 1.0) if age > AttackFx.SWING else 1.0
	var strike_mid := B - dir * float(p.rb) * 0.55
	var base_ang := atan2(dir.y, dir.x)
	tip.visible = age <= AttackFx.SWING + 0.08
	mtrl.emitting = age <= AttackFx.SWING
	if kind in ["spear", "rapier", "dagger"]:
		var thrust := start2.lerp(strike_mid + dir * 0.22, sin(u_m * PI))
		var tpos := Vector3(thrust.x, 0.62, thrust.y)
		tip.look_at_from_position(tpos, tpos + Vector3(dir.x, 0.0, dir.y), Vector3.UP)
		arc_mi.mesh = _build_thrust_streak_3d(start2, thrust)
	else:
		var sweep := lerpf(-1.15, 1.15, u_m)
		var rad_s := maxf(0.45, float(p.rb) * 0.95)
		var ang_s := base_ang + sweep
		var spos := strike_mid - Vector2(cos(ang_s), sin(ang_s)) * rad_s * 0.55
		var pos3_s := Vector3(spos.x, 0.64 + sin(u_m * PI) * 0.14, spos.y)
		tip.look_at_from_position(pos3_s, Vector3(B.x, 0.62, B.y), Vector3.UP)
		arc_mi.mesh = _build_slash_arc_3d(strike_mid, base_ang - 1.1, base_ang + lerpf(-1.05, 1.1, u_m), rad_s * 0.72)
	(mentry.mat as StandardMaterial3D).albedo_color.a = fade_m * 0.75
	_update_hit_spark(d, hit, age, T, 0.0, strike_mid)

func _update_hit_spark(d: Dictionary, hit: bool, age: float, hit_t: float, _pad: float, at2: Vector2) -> void:
	var sp: MeshInstance3D = d.spark
	if not hit or age < hit_t or age > hit_t + 0.24:
		sp.visible = false
		return
	var f := 1.0 - (age - hit_t) / 0.24
	sp.visible = true
	sp.position = Vector3(at2.x, 0.62, at2.y)
	sp.scale = Vector3.ONE * (0.6 + (1.0 - f) * 1.6)
	(d.spark_mat as StandardMaterial3D).albedo_color.a = f * 0.88

static func _build_beam_mesh_3d(a: Vector2, b: Vector2, crackle: bool, age: float, seed_v: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	var d := (b - a).normalized()
	var nrm := Vector2(-d.y, d.x)
	var segs := 18 if crackle else 4
	var step_t := floorf(age * 18.0) + seed_v * 13.0
	for i in segs + 1:
		var u := float(i) / float(segs)
		var jit := 0.0
		if crackle and i > 0 and i < segs:
			jit = sin(float(i) * 3.7 + step_t * 2.3) * 0.16
		var p2 := a.lerp(b, u) + nrm * jit
		var c := Vector3(p2.x, 0.64, p2.y)
		var hw := 0.075 if crackle else 0.095
		st.add_vertex(c + Vector3(0.0, hw, 0.0))
		st.add_vertex(c - Vector3(0.0, hw, 0.0))
	return st.commit()

static func _build_slash_arc_3d(center: Vector2, a0: float, a1: float, rad: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	var segs := 14
	for i in segs + 1:
		var u := float(i) / float(segs)
		var ang := lerpf(a0, a1, u)
		var dir := Vector2(cos(ang), sin(ang))
		var p_in := center - dir * (rad * 0.65)
		var p_out := center - dir * (rad * 1.12)
		var y := 0.62 + sin(u * PI) * 0.12
		st.add_vertex(Vector3(p_in.x, y, p_in.y))
		st.add_vertex(Vector3(p_out.x, y, p_out.y))
	return st.commit()

static func _build_thrust_streak_3d(a: Vector2, b: Vector2) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var d := (b - a).normalized() if a.distance_to(b) > 0.01 else Vector2.RIGHT
	var s := Vector2(-d.y, d.x) * 0.08
	var p0 := Vector3(a.x + s.x, 0.62, a.y + s.y)
	var p1 := Vector3(a.x - s.x, 0.62, a.y - s.y)
	var tip := Vector3(b.x, 0.62, b.y)
	st.add_vertex(p0)
	st.add_vertex(p1)
	st.add_vertex(tip)
	return st.commit()

# ---------- 2D HUD Overlay (De-Overlapped Monster NameTags, Turn Numbers, Labels, Fog Pills) ----------

func _build_hud() -> void:
	_hud = Control.new()
	K.full(_hud)
	_hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.draw.connect(_draw_hud)
	add_child(_hud)
	_rebuild_overlays()

# Approximate projected pixel size of 1 grid square around focus for readable badge sizing.
func _sq_px_3d() -> float:
	var p_c := world_to_screen(cam_focus)
	var p_r := world_to_screen(cam_focus + Vector3(cos(cam_yaw), 0.0, -sin(cam_yaw)))
	return clampf(p_c.distance_to(p_r), 14.0 * K.S, 96.0 * K.S)

# The tokens the DM hid by hand, where they stand on this screen (as mv._eye_mids): the DM's own view.
func _eye_mids(sq_px: float) -> Array:
	var out := []
	for m in mv._eye_mids():
		var tk: Dictionary = mv._tokens()[m[0]]
		var up := _mid_up(m[0])
		if not _cam.is_position_behind(up):
			out.append([m[0], world_to_screen(up), clampf(sq_px * 0.36 * float(mv._span(tk)), 10.0 * K.S, 54.0 * K.S)])
	return out

# A token's middle, as high as it's drawn.
func _mid_up(i: int) -> Vector3:
	var tk: Dictionary = mv._tokens()[i]
	var sp: int = mv._span(tk)
	var sq_pos := _drag_to if i == _drag_token else Vector2i(int(tk.get("c", 0)), int(tk.get("r", 0)))
	var at := Vector2(sq_pos) + Vector2(sp, sp) * 0.5
	return Vector3(at.x, (0.62 * float(sp)) if token_style != "pucks" else 0.2, at.y)

# The eye under p on this screen: that token's index, -1 for none (as mv._eye_at).
func _eye_at(p: Vector2) -> int:
	var mids := _eye_mids(_sq_px_3d())
	if mids.is_empty():
		return -1
	var bench: Dictionary = mv._bench()
	return MapEye.under(p, mids, range(mv._tokens().size()).filter(func(i): return not bench.has(i) and not mv._fog_hides(i) and not _cam.is_position_behind(_mid_up(i))).map(func(i): return world_to_screen(_mid_up(i))))

func _draw_hud() -> void:
	if mv == null or mv._tex == null or not is_instance_valid(_cam):
		return
	var rec: Dictionary = mv.current()
	var toks: Array = mv._tokens()
	var bench: Dictionary = mv._bench()
	var net = TableNet.running(get_tree()) if is_inside_tree() else null
	var in_fight: bool = net != null and net.in_fight()
	var cur_id := str(net.fight.get("cur", "")) if in_fight else ""
	var f_bold: Font = mv.t.fb
	var f_num: Font = mv.t.fn

	var sq_px := _sq_px_3d()
	var fs := clampf(sq_px * 0.24, 9.0 * K.S, 14.0 * K.S)
	var fps_hide := _fps_eye_token_index() if view_mode == "fps" else -1

	# 1. De-overlapped Monster NameTags (using ui/name_tags.gd just like 2D!).
	var tag_list := []  # [down, screen_pos, r_px, name]
	var others := []
	for i in toks.size():
		if i == fps_hide or bench.has(i) or mv._fog_hides(i):
			continue
		var tk: Dictionary = toks[i]
		var sp: int = mv._span(tk)
		var sq_pos := _drag_to if i == _drag_token else Vector2i(int(tk.get("c", 0)), int(tk.get("r", 0)))
		var mid := Vector2(sq_pos) + Vector2(sp, sp) * 0.5
		var base_scr := world_to_screen(Vector3(mid.x, 0.06, mid.y))
		if base_scr.x < -200 or base_scr.x > size.x + 200 or base_scr.y < -200 or base_scr.y > size.y + 200:
			continue
		var r_px := clampf(sq_px * 0.36 * float(sp), 10.0 * K.S, 54.0 * K.S)
		var nm := MonsterNames.short(str(tk.get("name", "")))
		if not mv._is_monster(tk) or tk.has("of") or nm == "":
			others.append(Rect2(base_scr - Vector2(r_px, r_px), Vector2(r_px, r_px) * 2.0))
			continue
		if mv._body(i) == "bag":
			continue
		var down := tk.has("hp") and int(tk.hp) <= 0
		if in_fight and not down and mv._opp_reacted(net, tk):
			nm += " · reaction used"
		tag_list.append([down, base_scr, r_px, nm])

	if not tag_list.is_empty():
		tag_list.sort_custom(func(a, b): return (not a[0] and b[0]) or (a[0] == b[0] and a[1].y < b[1].y))
		var th := fs * 1.5
		var q_px: int = mv._font_px(fs)
		var pad := 12.0 * K.S
		var spots := NameTags.place(tag_list.map(func(x): return [x[1], x[2], maxf(th, f_bold.get_string_size(str(x[3]), HORIZONTAL_ALIGNMENT_LEFT, -1, q_px).x * fs / q_px + pad)]), th, true, others)
		if _hud_tag_sb == null:
			_hud_tag_sb = StyleBoxFlat.new()
		_hud_tag_sb.set_corner_radius_all(int(6 * K.S))
		_hud_tag_sb.set_border_width_all(maxi(1, int(1.0 * K.S)))
		for k in tag_list.size():
			var x: Array = tag_list[k]
			var box: Rect2 = spots[k][0]
			var a_tag := 0.55 if x[0] else 1.0
			if spots[k][1]:
				var ends := NameTags.line_ends(box, x[1], x[2])
				_hud.draw_line(ends[0], ends[1], Color(MONSTER_AREA, 0.85 * a_tag), 1.5 * K.S, true)
			_hud_tag_sb.bg_color = Color(0.08, 0.08, 0.10, 0.88 * a_tag)
			_hud_tag_sb.border_color = Color(MONSTER_AREA, 0.85 * a_tag)
			_hud.draw_style_box(_hud_tag_sb, box)
			mv._text_mid(_hud, f_bold, Vector2(box.get_center().x, box.position.y + th * 0.7), str(x[3]), fs, Color(MONSTER_INK, a_tag))

	for m in _eye_mids(sq_px):  # the DM's hidden ones: the eye that shows them (ui/map_eye.gd)
		MapEye.draw(_hud, mv.t, m[1], m[2], false)
	for i in mv._tokens().size():  # hidden players: the eye with their Stealth total
		var hn: int = mv._hid_n(mv._tokens()[i])
		if hn > 0 and not mv._bench().has(i) and not _cam.is_position_behind(_mid_up(i)):
			MapEye.draw_hid(_hud, mv.t, world_to_screen(_mid_up(i)), clampf(sq_px * 0.36 * float(mv._span(mv._tokens()[i])), 10.0 * K.S, 54.0 * K.S), hn)

	# 2. Turn-order badges (1, 2, 3...) above tokens in a fight.
	if in_fight:
		for i in toks.size():
			if i == fps_hide or bench.has(i) or mv._fog_hides(i) or mv._body(i) == "bag":
				continue
			var tk: Dictionary = toks[i]
			var id := str(tk.get("id", ""))
			var place: int = Fight.place(net.fight, id)
			if place <= 0:
				continue
			var sp: int = mv._span(tk)
			var sq_pos := _drag_to if i == _drag_token else Vector2i(int(tk.get("c", 0)), int(tk.get("r", 0)))
			var mid := Vector2(sq_pos) + Vector2(sp, sp) * 0.5
			var top_y := (1.18 * float(sp)) if token_style != "pucks" else 0.34
			var badge_y := top_y + _token_fly_lift(tk, net)
			if view_mode == "fps" and wall_style != "off":
				badge_y = _fps_adjust_badge_y(rec, mid, badge_y)
				if badge_y < 0.0:
					continue
			var head_scr := world_to_screen(Vector3(mid.x, badge_y, mid.y))
			if head_scr.x < -50 or head_scr.x > size.x + 50 or head_scr.y < -50 or head_scr.y > size.y + 50:
				continue
			var br := clampf(sq_px * 0.18, 8.5 * K.S, 13.0 * K.S)
			var bc := head_scr + Vector2(-sq_px * 0.28, 0.0)
			_hud.draw_circle(bc, br, Color(0.08, 0.08, 0.11, 0.95))
			_hud.draw_arc(bc, br, 0, TAU, 24, mv.t.accent if id == cur_id else Color(1, 1, 1, 0.75), 1.4 * K.S, true)
			mv._text_mid(_hud, f_num, bc + Vector2(0, br * 0.44), str(place), br * 1.22, mv.t.accent if id == cur_id else Color.WHITE)

	# The room picker's ticks: who's in the fight (ui/fight_pick.gd), beside the head as on the 2D map.
	var pick = _pick_look()
	for id in (pick.ticks if pick != null else []):
		var i: int = mv._token_index(str(id))
		if i < 0 or i == fps_hide or bench.has(i):
			continue
		var sp: int = mv._span(toks[i])
		var mid := Vector2(float(toks[i].get("c", 0)), float(toks[i].get("r", 0))) + Vector2(sp, sp) * 0.5
		var top := world_to_screen(Vector3(mid.x, (1.0 * sp) if token_style != "pucks" else 0.2, mid.y))
		var rad := clampf(sq_px * 0.17, 8.0 * K.S, 13.0 * K.S)
		mv.area_place.draw_tick(_hud, top + Vector2(sq_px * 0.3, 0.0), rad)

	# What the wizard's plan would put down (core/dm_do.gd ghosts; the 2D map drags them).
	for g in mv._ghosts():
		var gs: int = mv._span(g)
		var gm := Vector2(float(g.c), float(g.r)) + Vector2(gs, gs) * 0.5
		var gp := world_to_screen(Vector3(gm.x, 0.1, gm.y))
		if gp.x > -200 and gp.y > -200:
			mv.ghost_mark(_hud, g, gp, clampf(sq_px * 0.36 * gs, 10.0 * K.S, 54.0 * K.S))

	for q in _last_reach_info.get("shut", []):  # the enemies whose space is closed to you, as on the flat map
		var sp3 := world_to_screen(Vector3(q.x + 0.5, 0.1, q.y + 0.5))
		if sp3.x > 0 and sp3.y > 0:
			mv.shut_sign(_hud, sp3 + Vector2(sq_px, -sq_px) * 0.36, clampf(sq_px * 0.13, 4 * K.S, 9 * K.S))

	ClashTags.paint(_hud, mv, _on_floor, true)  # two spells that clash, the DM's to settle

	# 3. Reach / Teleport / Monster speed counter pill.
	var rlabel := str(_last_reach_info.get("label", ""))
	if rlabel != "" and _last_reach_info.has("at"):
		var rat: Vector2i = _last_reach_info.at
		var rscr := world_to_screen(Vector3(float(rat.x) + 0.5, 1.35, float(rat.y) + 0.5))
		if rscr.x > 0 and rscr.y > 0:
			_draw_pill_hud(rlabel, rscr, _last_reach_info.get("edge", mv.t.accent), _last_reach_info.get("ink", Color.WHITE))

	# 4. Live drag distance pill ("20 ft") while moving a token!
	if _drag_token >= 0 and _drag_token < toks.size() and _drag_path.size() >= 2:
		var ft_txt := "%d ft" % _drag_ft
		var sp_d: int = mv._span(toks[_drag_token])
		var dmid := Vector2(_drag_to) + Vector2(sp_d, sp_d) * 0.5
		var dscr := world_to_screen(Vector3(dmid.x, 1.35, dmid.y))
		if dscr.x > 0:
			_draw_pill_hud(ft_txt, dscr, mv.t.accent, Color.WHITE)

	# 5. Ruler distance pill ("30 ft").
	if mv._ruler_on and mv._ruler.size() == 2:
		var n_sq := Fight.squares_between(mv._ruler[0], mv._ruler[1])
		if mv._ruler_tok != "":
			for tk in toks:
				if str(tk.get("id", "")) == mv._ruler_tok:
					var at_r := Vector2i(int(tk.c), int(tk.r))
					var sp_r: int = mv._span(tk)
					n_sq = 9999
					for dx in sp_r:
						for dy in sp_r:
							n_sq = mini(n_sq, Fight.squares_between(at_r + Vector2i(dx, dy), mv._ruler[1]))
					break
		var end_r := Vector2(mv._ruler[1]) + Vector2(0.5, 0.5)
		var r_end_scr := world_to_screen(Vector3(end_r.x, 0.25, end_r.y))
		if r_end_scr.x > 0:
			_draw_pill_hud("%d ft" % (n_sq * MP.feet(rec)), r_end_scr + Vector2(0, -18 * K.S), Color(1, 0.85, 0.3), Color(1, 0.88, 0.4))

	# 6. "Point here" player name labels.
	for pt in mv._points:
		var who := str(pt.get("who", ""))
		if who != "":
			var psq := Vector2(pt.sq) + Vector2(0.5, 0.5)
			var pscr := world_to_screen(Vector3(psq.x, 0.45, psq.y))
			if pscr.x > 0:
				_draw_pill_hud(who, pscr, mv.t.accent, mv.t.text)

	# 7. DM Fog tool "Reveal" / "Hide" room pills projected in 3D so the DM can reveal rooms right in 3D!
	_fog_pill_rects.clear()
	if mv._drawing() and mv.walls_edit.tool == "fog":
		var span_x: Vector2 = mv.free_span()
		var pill_x0 := maxf(10.0 * K.S, span_x.x + 8.0 * K.S)
		var pill_x1 := minf(size.x - 10.0 * K.S, span_x.y - 8.0 * K.S)
		if is_instance_valid(mv.walls_edit) and is_instance_valid(mv.walls_edit._strip):
			var sr: Rect2 = (mv.walls_edit._strip as Control).get_global_rect()
			var sx0 := sr.position.x - global_position.x
			var sx1 := sx0 + sr.size.x
			if sx0 < size.x * 0.5:
				pill_x0 = maxf(pill_x0, sx1 + 10.0 * K.S)
			else:
				pill_x1 = minf(pill_x1, sx0 - 10.0 * K.S)
		# The buttons are the strip's (ui/dm_strip.gd): a room's in its middle, none in Explore, a fog area's ✕.
		var px := func(q: Vector2) -> Vector2: return world_to_screen(Vector3(q.x, 0.35, q.y))
		var pills := []  # [text, its box, the ground, the rim, the ink, the tap]
		var pfs := int(14 * K.S)
		for ap in mv.walls_edit.area_pills(px):
			pills.append([mv.walls_edit.AREA_PILL, mv.walls_edit.area_pill_rect(ap), Color(mv.t.bg.fill2, 0.94), Color(mv.AREA_INK, 0.9), mv.t.text, mv.walls_edit._area_remove.bind(ap[0]), ap[1]])
		for pl in mv.walls_edit.fog_pills(px):
			var txt := "Hide" if pl[2] else "Reveal"
			var sz := Vector2(f_bold.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, pfs).x + 28 * K.S, pfs * 1.8)
			pills.append([txt, Rect2(Vector2(pl[1].x - sz.x * 0.5, pl[1].y - pfs * 0.9), sz), Color(mv.t.bg.fill2, 0.94) if pl[2] else Color(mv.t.accent, 0.96), Color(0, 0, 0, 0.75),
				mv.t.text if pl[2] else mv.t.bg.fill2, mv.walls_edit.fog_flip.bind(pl), pl[1]])
		for x in pills:
			var at: Vector2 = x[6]
			if at.x < 10 or at.x > size.x - 10 or at.y < 40 or at.y > size.y - 20:
				continue
			var pr: Rect2 = x[1]
			pr.position.x = clampf(pr.position.x, pill_x0, maxf(pill_x0, pill_x1 - pr.size.x))
			if _hud_fog_sb == null:
				_hud_fog_sb = StyleBoxFlat.new()
			_hud_fog_sb.bg_color = x[2]
			_hud_fog_sb.set_corner_radius_all(int(pr.size.y * 0.5))
			_hud_fog_sb.border_color = x[3]
			_hud_fog_sb.set_border_width_all(maxi(1, int(1.5 * K.S)))
			_hud.draw_style_box(_hud_fog_sb, pr)
			var tw := f_bold.get_string_size(x[0], HORIZONTAL_ALIGNMENT_LEFT, -1, pfs).x
			_hud.draw_string(f_bold, Vector2(pr.get_center().x - tw * 0.5, pr.get_center().y + pfs * 0.35), x[0], HORIZONTAL_ALIGNMENT_LEFT, -1, pfs, x[4])
			_fog_pill_rects.append([pr, x[5]])

func _draw_pill_hud(txt: String, center_top: Vector2, border_col: Color, ink_col: Color) -> void:
	var f: Font = mv.t.fb
	var fs := int(14 * K.S)
	var w := f.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var box := Rect2(Vector2(clampf(center_top.x - w * 0.5 - 10 * K.S, 8 * K.S, maxf(8 * K.S, size.x - w - 28 * K.S)),
		clampf(center_top.y - fs * 1.6, 52 * K.S, maxf(52 * K.S, size.y - fs * 2.0))), Vector2(w + 20 * K.S, fs * 1.6))
	if _hud_pill_sb == null:
		_hud_pill_sb = StyleBoxFlat.new()
		_hud_pill_sb.bg_color = Color(0.08, 0.08, 0.11, 0.92)
	_hud_pill_sb.set_corner_radius_all(int(8 * K.S))
	_hud_pill_sb.border_color = border_col
	_hud_pill_sb.set_border_width_all(maxi(1, int(1.5 * K.S)))
	_hud.draw_style_box(_hud_pill_sb, box)
	_hud.draw_string(f, Vector2(box.position.x + 10 * K.S, box.position.y + fs * 1.12), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, ink_col)

# In 1st-person view, checks whether the 3D ray from the camera eye to a creature's overhead turn
# badge hits an intervening wall or door lintel: hides badges behind solid walls/closed doors (-1.0)
# and lowers badges cleanly under open doorway lintels so they never float on opaque stonework!
func _fps_adjust_badge_y(rec: Dictionary, target_xz: Vector2, raw_y: float) -> float:
	if not is_instance_valid(_cam):
		return raw_y
	var eye3 := _cam.global_position
	var eye2 := Vector2(eye3.x, eye3.z)
	var dist := eye2.distance_to(target_xz)
	if dist < 0.25:
		return raw_y
	var out_y := raw_y
	var door_open_h := minf(WALL_H_FPS * 0.90, 1.74)
	var def_dt := Walls.door_tex(rec)
	for seg in Walls.of(rec):
		if not (seg is Dictionary):
			continue
		var hit = Geometry2D.segment_intersects_segment(eye2, target_xz, Walls.a_of(seg), Walls.b_of(seg))
		if hit == null:
			continue
		var frac := clampf(eye2.distance_to(hit as Vector2) / dist, 0.01, 0.99)
		var sk := str(seg.get("k", "wall"))
		if sk == "door" and (seg.get("open", false) == true or Walls.is_grate_door(seg, def_dt)):
			var ray_y := lerpf(eye3.y, out_y, frac)
			if ray_y > door_open_h - 0.14:
				# Solve for max target badge height whose ray clears under door_open_h - 0.14!
				out_y = minf(out_y, eye3.y + ((door_open_h - 0.14) - eye3.y) / frac)
		elif sk == "window":
			var ray_yw := lerpf(eye3.y, out_y, frac)
			var win_top := WALL_H_FPS * 0.78
			if ray_yw > win_top - 0.10:
				out_y = minf(out_y, eye3.y + ((win_top - 0.10) - eye3.y) / frac)
		else:
			# Solid wall or closed door blocks line-of-sight below WALL_H_FPS!
			var ray_ys := lerpf(eye3.y, out_y, frac)
			if ray_ys < WALL_H_FPS:
				return -1.0
	return maxf(0.45, out_y)

# ---------- Themed On-Screen Camera Pad & First-Person Mini Room-Compass ----------

func _ensure_overlays() -> void:
	if mv == null:
		return
	var sig := [view_mode, mv.t.get("id", "")]
	if sig != _pad_sig:
		_pad_sig = sig
		_rebuild_overlays()
	_place_overlays()

func _rebuild_overlays() -> void:
	if is_instance_valid(_cam_pad):
		_cam_pad.queue_free()
		_cam_pad = null
	if is_instance_valid(_compass_card):
		_compass_card.queue_free()
		_compass_card = null
		_compass_draw = null
	if mv == null:
		return
	var t: Dictionary = mv.t

	if view_mode == "fps":
		var btns := [
			_pad_btn("2D", "Switch back to 2D map", func(): mv.set_view_mode("2d")),
			_pad_btn("Iso", "Switch to angled 3D view", func(): mv.set_view_mode("iso")),
			_pad_btn("↶", "Turn left 45°", func(): rotate_by(45.0)),
			_pad_btn("▲ Step", "Step forward one square", func(): _fps_step(1), true),
			_pad_btn("↷", "Turn right 45°", func(): rotate_by(-45.0)),
			_pad_btn("▼", "Step back one square", func(): _fps_step(-1)),
		]
		_cam_pad = K.P({"fill": Color(t.bg.fill, 0.93), "radius": 14, "border": Color(t.accent, 0.45), "bw": 1.0, "shadow": true},
			K.HB(6, btns), [8, 6, 8, 6])
		_cam_pad.name = "CamPad3D"
		_cam_pad.mouse_filter = Control.MOUSE_FILTER_STOP
		add_child(_cam_pad)

		# Mini 2D room-compass card (bottom-left) so players stay oriented in 1st-person!
		_compass_draw = K.drawn(Vector2(116, 116), _draw_room_compass)
		_compass_draw.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_compass_card = K.P({"fill": Color(t.bg.fill, 0.92), "radius": 14, "border": Color(t.accent, 0.45), "bw": 1.0, "shadow": true},
			_compass_draw, [6, 6, 6, 6])
		_compass_card.name = "RoomCompass3D"
		K.on_tap(_compass_card, func(): _snap_fps_to_my_token(false); _apply_camera(); mark_dirty())
		_compass_card.mouse_filter = Control.MOUSE_FILTER_STOP
		_compass_card.tooltip_text = "Room compass — tap to re-center on your token"
		add_child(_compass_card)
	else:
		var btns2 := [
			_pad_btn("2D", "Switch back to 2D map", func(): mv.set_view_mode("2d")),
			_pad_btn("↺", "Turn camera 45° left", func(): rotate_by(-45.0)),
			_pad_btn("↻", "Turn camera 45° right", func(): rotate_by(45.0)),
			_pad_btn("Tilt", "Cycle high, medium and low angle", func(): tilt_step(0.0)),
			_pad_btn("−", "Zoom out", func(): zoom_by(1.0 / 1.22)),
			_pad_btn("+", "Zoom in", func(): zoom_by(1.22)),
		]
		_cam_pad = K.P({"fill": Color(t.bg.fill, 0.93), "radius": 14, "border": Color(t.accent, 0.45), "bw": 1.0, "shadow": true},
			K.HB(6, btns2), [8, 6, 8, 6])
		_cam_pad.name = "CamPad3D"
		_cam_pad.mouse_filter = Control.MOUSE_FILTER_STOP
		add_child(_cam_pad)

	_place_overlays.call_deferred()

func _pad_btn(txt: String, tip: String, fn: Callable, primary := false) -> Control:
	var t: Dictionary = mv.t
	var b := K.P({"fill": Color(t.accent, 0.92) if primary else Color(t.bg.fill2, 0.92), "radius": 10,
		"border": Color(t.accent, 0.55 if primary else 0.32), "bw": 1.0},
		K.L(txt, t.fb, 13, t.bg.fill2 if primary else t.text, HORIZONTAL_ALIGNMENT_CENTER), [10, 5, 10, 5])
	b.tooltip_text = tip
	K.on_tap(b, fn)
	b.mouse_filter = Control.MOUSE_FILTER_STOP
	return b

# How low something may reach across from..to (this map's x): above the fight's strip where it's over it, not where the strip,
# or the DM's turn order down the side, is beside it (2026-12-29: the buttons jumped to the middle of the map in every fight).
func _foot(from: float, to: float) -> float:
	var foot := size.y - 12 * K.S
	if is_inside_tree():
		for tu in get_tree().get_nodes_in_group("cc_turn_ui"):
			if tu is Control and tu.is_visible_in_tree():
				for strip in tu.find_children("*", "PanelContainer", true, false):
					var sr: Rect2 = (strip as Control).get_global_rect()
					sr.position -= global_position
					if sr.position.y > size.y * 0.55 and sr.position.x < to and sr.end.x > from:
						foot = minf(foot, sr.position.y - 8 * K.S)
	return foot

func _place_overlays() -> void:
	if mv == null or size.x < 10:
		return
	var span: Vector2 = mv.free_span()
	if is_instance_valid(_cam_pad):
		_cam_pad.reset_size()
		var ps := _cam_pad.get_combined_minimum_size()
		_cam_pad.size = ps
		var pad_x := maxf(span.x + 8 * K.S, span.y - ps.x - 12 * K.S)
		_cam_pad.position = Vector2(pad_x, maxf(54 * K.S, _foot(pad_x, pad_x + ps.x) - ps.y))
		if is_instance_valid(mv.walls_edit):
			mv.walls_edit._place_fog_bar()  # the DM tool's bar makes room for it
	if is_instance_valid(_compass_card):
		_compass_card.reset_size()
		var cs := _compass_card.get_combined_minimum_size()
		_compass_card.size = cs
		var left_x := maxf(span.x + 12 * K.S, (86 * K.S) if mv.phone else (12 * K.S))
		_compass_card.position = Vector2(left_x, maxf(54 * K.S, _foot(left_x, left_x + cs.x) - cs.y))

func _draw_room_compass(c: Control) -> void:
	if mv == null:
		return
	var t: Dictionary = mv.t
	var rec: Dictionary = mv.current()
	var mid_px := c.size * 0.5
	var rad := minf(c.size.x, c.size.y) * 0.46
	c.draw_circle(mid_px, rad, Color(t.bg.fill2, 0.92))
	var sc := rad / 6.5  # +-6.5 squares around focus

	# Viewing cone wedge (in 3D: +X is right/east, +Z is down/south; fwd = (sin(fps_yaw), cos(fps_yaw))).
	var fwd2 := Vector2(sin(fps_yaw), cos(fps_yaw))
	var cone := PackedVector2Array([mid_px])
	var base_a := atan2(fwd2.y, fwd2.x)
	for k in 13:
		var ang := base_a + lerpf(-0.58, 0.58, float(k) / 12.0)
		cone.append(mid_px + Vector2(cos(ang), sin(ang)) * rad * 0.90)
	c.draw_colored_polygon(cone, Color(t.accent, 0.20))

	var focus2 := Vector2(cam_focus.x, cam_focus.z)
	# Only the walls that reach the circle are asked whether they're seen (a wall outside it was
	# clipped away anyway): asking every wall of the map, up to 7 points each, on every frame the
	# camera turned, held a tablet's 1st person at 28 fps on a 100-room map (Christmas, 2026-12-19).
	var reach := (rad - 2.0 * K.S) / sc + 0.01
	compass_checked = 0
	var dm: bool = mv._dm_here()
	for w in Walls.of(rec):
		if not (w is Dictionary):
			continue
		var wa := Walls.a_of(w)
		var wb := Walls.b_of(w)
		if Geometry2D.get_closest_point_to_segment(focus2, wa, wb).distance_to(focus2) > reach:
			continue
		compass_checked += 1
		if _segment_visibility(rec, w) <= 0.01:
			continue
		var a := (wa - focus2) * sc + mid_px
		var b := (wb - focus2) * sc + mid_px
		var clipped := _clip_seg_to_circle(a, b, mid_px, rad - 2.0 * K.S)
		if clipped.size() < 2:
			continue
		var wcol := Color(0.45, 0.78, 1.0, 0.9) if str(w.get("k", "")) == "door" and (dm or not Walls.secret_shut(w, Walls.door_tex(rec))) else Color(t.text2, 0.75)
		c.draw_line(clipped[0], clipped[1], wcol, 2.0 * K.S, true)

	var toks: Array = mv._tokens()
	var bench: Dictionary = mv._bench()
	for i in toks.size():
		var tk: Dictionary = toks[i]
		var sp: int = mv._span(tk)
		var tmid := Vector2(float(tk.get("c", 0)), float(tk.get("r", 0))) + Vector2(sp, sp) * 0.5
		var tp := (tmid - focus2) * sc + mid_px
		# In the circle first, then whether it's seen (the same tokens, fewer questions).
		if tp.distance_to(mid_px) > rad - 4 * K.S or bench.has(i) or mv._fog_hides(i):
			continue
		var tcol: Color = MONSTER_AREA if mv._is_monster(tk) else (t.accent if tk.get("me", false) else Color(0.45, 0.78, 1.0))
		c.draw_circle(tp, (4.2 if tk.get("me", false) else 3.2) * K.S, tcol)
	c.draw_arc(mid_px, rad, 0, TAU, 36, Color(t.accent, 0.55), 1.5 * K.S, true)

static func _clip_seg_to_circle(a: Vector2, b: Vector2, center: Vector2, r: float) -> Array:
	var d := b - a
	var f := a - center
	var qa := d.dot(d)
	if qa < 0.0001:
		return [a, b] if f.length_squared() <= r * r else []
	var qb := 2.0 * f.dot(d)
	var qc := f.dot(f) - r * r
	var disc := qb * qb - 4.0 * qa * qc
	if disc < 0.0:
		return []
	var sq := sqrt(disc)
	var t0 := clampf((-qb - sq) / (2.0 * qa), 0.0, 1.0)
	var t1 := clampf((-qb + sq) / (2.0 * qa), 0.0, 1.0)
	if t1 - t0 <= 0.001:
		return []
	return [a + d * t0, a + d * t1]

# Steps 1 square forward (+1) or backward (-1) in First-Person mode through MapView's legal move rules!
func _fps_step(dir_sign: int) -> void:
	if mv == null:
		return
	var fwd := Vector2(sin(fps_yaw), cos(fps_yaw)) * float(dir_sign)
	var step := Vector2i(roundi(fwd.x), roundi(fwd.y))
	if step == Vector2i.ZERO:
		step = Vector2i(1 if fwd.x >= 0 else -1, 0)
	var idx := _fps_eye_token_index()
	var toks: Array = mv._tokens()
	var net = TableNet.running(get_tree()) if is_inside_tree() else null
	if idx >= 0 and idx < toks.size() and (net == null or net.may_move(toks[idx], mv.current())):
		var tk: Dictionary = toks[idx]
		var was := Vector2i(int(tk.get("c", 0)), int(tk.get("r", 0)))
		var to := was + step
		if not _fps_walk_ok(tk, was, to):
			_fps_blocked_note()
			return
		_commit_token_move(idx, to)
	else:
		# Free camera step when observing with no movable token of your own: stopped by walls too.
		var b := _map_bounds_sq()
		var from_sq := Vector2i(floori(cam_focus.x), floori(cam_focus.z))
		if Walls.blocks(Walls.of(mv.current()), from_sq, from_sq + step):
			_fps_blocked_note()
			return
		cam_focus.x = clampf(cam_focus.x + float(step.x), b.position.x, b.end.x)
		cam_focus.z = clampf(cam_focus.z + float(step.y), b.position.y, b.end.y)
		_apply_camera()
		mark_dirty()

# First person is walking, not placing (the user's tablet test, 2026-12-18: walked through walls
# and closed doors, as the DM and as a player). The 2D drag's check (MapView._walk) allows any
# square reachable by a route round the walls, so here a move must go straight there: no wall or
# shut door on the line, and the walk no longer than the straight count. The DM is held to it too.
func _fps_walk_ok(tk: Dictionary, was: Vector2i, to: Vector2i) -> bool:
	var walls: Array = Walls.of(mv.current())
	if walls.is_empty() or was == to:
		return true
	var n: int = mv._span(tk)
	if Walls.blocks(walls, was, to, n):
		return false
	var straight := maxi(absi(to.x - was.x), absi(to.y - was.y))
	var steps: int = mv._walk(tk, was, to)
	return steps >= 0 and steps <= straight

func _fps_blocked_note() -> void:
	mv.map_note("A wall or a closed door is in the way.", Callable(), 3.0)
	mark_dirty()

# ---------- 3D Picking (Tokens, Doors, Floor Squares) ----------

# The debug log (core/trail.gd where): the floor square under a point of the window, and the token there.
func trail_where(p: Vector2) -> String:
	if mv == null or not is_instance_valid(_cam):
		return ""
	var at: Vector2 = get_global_transform_with_canvas().affine_inverse() * p
	return mv.trail_square(Vector2i(screen_to_floor(at).floor()), pick_token_at(at))

# Picks the visible token under screen_pos: checks both 3D floor base AND upright standee/puck silhouette!
# skip: one to look under (map_view.gd mine_under).
func pick_token_at(screen_pos: Vector2, skip := -1) -> int:
	if mv == null or not is_instance_valid(_cam):
		return -1
	var toks: Array = mv._tokens()
	var bench: Dictionary = mv._bench()
	var fps_hide := _fps_eye_token_index() if view_mode == "fps" else -1
	var vp_pos := screen_pos * (Vector2(_vp.size) / size)
	var ray_o := _cam.project_ray_origin(vp_pos)
	var ray_d := _cam.project_ray_normal(vp_pos)
	var net = TableNet.running(get_tree()) if is_inside_tree() else null

	var best := -1
	var best_t := INF
	var bag := -1  # a loot bag gives way to whoever stands on it
	var hits := []
	for i in range(toks.size() - 1, -1, -1):
		if i == fps_hide or i == skip or bench.has(i) or mv._fog_hides(i):
			continue
		var tk: Dictionary = toks[i]
		var sp: int = mv._span(tk)
		var rad := (0.35 if Monsters.token_size(tk).begins_with("T") else 0.46) if sp == 1 else (float(sp) * 0.48)
		var mid := Vector2(float(tk.get("c", 0)), float(tk.get("r", 0))) + Vector2(sp, sp) * 0.5
		var lift := _token_fly_lift(tk, net)
		var h_max := lift + ((rad * 2.45) if token_style != "pucks" else 0.30)

		if mv._body(i) == "bag":
			if bag < 0 and _ray_cylinder_y(ray_o, ray_d, mid, 0.36, 0.0, 0.42) > 0.0:
				bag = i
			continue
		# Ray-cylinder / standee capsule intersection around (mid.x, lift..h_max, mid.y).
		var hit_t := _ray_cylinder_y(ray_o, ray_d, Vector2(mid.x, mid.y), rad * 1.08, 0.0, h_max)
		if hit_t > 0.0:
			hits.append(i)
		if hit_t > 0.0 and hit_t < best_t:
			best_t = hit_t
			best = i
	# A steed's figure is bigger than its rider's: the finger on both is on the rider, as on the flat map.
	if best >= 0 and toks[best].get("steed", false) == true:
		var n: int = mv._span(toks[best])
		var its := Rect2i(int(toks[best].get("c", 0)), int(toks[best].get("r", 0)), n, n)
		for i in hits:
			if toks[i].get("steed", false) != true and its.has_point(Vector2i(int(toks[i].get("c", 0)), int(toks[i].get("r", 0)))):
				return i
	return best if best >= 0 else bag

static func _ray_cylinder_y(ro: Vector3, rd: Vector3, center_xz: Vector2, rad: float, y0: float, y1: float) -> float:
	# Check top/bottom disc caps and vertical cylinder wall!
	var best := INF
	if absf(rd.y) > 0.0001:
		for cap_y in [y0, y1]:
			var tc := (float(cap_y) - ro.y) / rd.y
			if tc > 0.05:
				var p := ro + rd * tc
				if Vector2(p.x, p.z).distance_to(center_xz) <= rad:
					best = minf(best, tc)
	var ox := ro.x - center_xz.x
	var oz := ro.z - center_xz.y
	var a := rd.x * rd.x + rd.z * rd.z
	if a > 0.00001:
		var b := 2.0 * (ox * rd.x + oz * rd.z)
		var c := ox * ox + oz * oz - rad * rad
		var disc := b * b - 4.0 * a * c
		if disc >= 0.0:
			var sq := sqrt(disc)
			for sgn in [-1.0, 1.0]:
				var tw := (-b + float(sgn) * sq) / (2.0 * a)
				if tw > 0.05:
					var py := ro.y + rd.y * tw
					if py >= y0 and py <= y1:
						best = minf(best, tw)
	return best if best < INF else -1.0

func pick_door_at(screen_pos: Vector2) -> int:
	if mv == null or _door_boxes.is_empty() or not is_instance_valid(_cam):
		return -1
	var vp_pos := screen_pos * (Vector2(_vp.size) / size)
	var ro := _cam.project_ray_origin(vp_pos)
	var rd := _cam.project_ray_normal(vp_pos)
	var dm: bool = mv._dm_here()
	var walls: Array = Walls.of(mv.current())

	var best := -1
	var best_t := INF
	for d in _door_boxes:
		var k: int = d.idx
		if k < 0 or k >= walls.size():
			continue
		if not dm and not DoorCard.seen(mv, walls[k]):
			continue
		var mid: Vector2 = d.mid
		var len_d := (d.a as Vector2).distance_to(d.b)
		var ht := _ray_cylinder_y(ro, rd, mid, maxf(0.30, len_d * 0.48), 0.0, float(d.h))
		if ht > 0.0 and ht < best_t:
			best_t = ht
			best = k
	return best

func _ray_wall_slab(ro: Vector3, rd: Vector3, a: Vector2, b: Vector2, half_thick: float, h_max: float) -> float:
	var d := b - a
	var len_sq := d.length()
	if len_sq < 0.05 or h_max <= 0.05:
		return -1.0
	var ux := d / len_sq
	var uz := ux.orthogonal()
	var mid := (a + b) * 0.5
	var rel := Vector2(ro.x - mid.x, ro.z - mid.y)
	var lo := Vector3(rel.dot(ux), ro.y, rel.dot(uz))
	var ld := Vector3(Vector2(rd.x, rd.z).dot(ux), rd.y, Vector2(rd.x, rd.z).dot(uz))
	var bmin := Vector3(-len_sq * 0.5 - 0.06, 0.0, -half_thick)
	var bmax := Vector3(len_sq * 0.5 + 0.06, h_max, half_thick)
	var tmin := 0.001
	var tmax := INF
	for ax in 3:
		var o_v := lo[ax]
		var d_v := ld[ax]
		if absf(d_v) < 1e-6:
			if o_v < bmin[ax] or o_v > bmax[ax]:
				return -1.0
		else:
			var t1 := (bmin[ax] - o_v) / d_v
			var t2 := (bmax[ax] - o_v) / d_v
			if t1 > t2:
				var tmp := t1
				t1 = t2
				t2 = tmp
			tmin = maxf(tmin, t1)
			tmax = minf(tmax, t2)
			if tmin > tmax:
				return -1.0
	return tmin

func pick_wall_at(screen_pos: Vector2) -> int:
	if mv == null or not mv._dm_here() or _wall_entries.is_empty() or not is_instance_valid(_cam):
		return -1
	var vp_pos := screen_pos * (Vector2(_vp.size) / size)
	var ro := _cam.project_ray_origin(vp_pos)
	var rd := _cam.project_ray_normal(vp_pos)
	var walls: Array = Walls.of(mv.current())
	var best := -1
	var best_t := INF
	for entry in _wall_entries:
		if str(entry.get("kind", "")) == "door":
			continue
		var k: int = int(entry.get("idx", -1))
		if k < 0 or k >= walls.size():
			continue
		var h_now := float(entry.get("cur_h", entry.get("full_h", 1.0)))
		var ht := _ray_wall_slab(ro, rd, entry.a, entry.b, 0.22, h_now)
		if ht > 0.0 and ht < best_t:
			best_t = ht
			best = k
	return best

# ---------- Full Touch & Mouse Input Handling ----------

func _unhandled_input(ev: InputEvent) -> void:
	if not _active or not is_visible_in_tree() or mv == null:
		return
	if view_mode == "fps" and ev is InputEventKey and ev.pressed and not ev.echo:
		if get_viewport().gui_get_focus_owner() != null:
			return
		match ev.keycode:
			KEY_LEFT, KEY_A:
				rotate_by(45.0)
				get_viewport().set_input_as_handled()
			KEY_RIGHT, KEY_D:
				rotate_by(-45.0)
				get_viewport().set_input_as_handled()
			KEY_UP, KEY_W:
				_fps_step(1)
				get_viewport().set_input_as_handled()
			KEY_DOWN, KEY_S:
				_fps_step(-1)
				get_viewport().set_input_as_handled()

func _on_gui_input(ev: InputEvent) -> void:
	if mv == null:
		return
	if ev is InputEventMouse and ev.device == InputEvent.DEVICE_ID_EMULATION:
		return
	if not (ev is InputEventMouseMotion and ev.button_mask == 0):
		_last_touch_ms = Time.get_ticks_msec()
		if is_instance_valid(mv._shade):
			mv._shade.touched = _last_touch_ms
		if _has_ambient_fx():
			set_process(true)

	if ev is InputEventScreenTouch:
		if ev.pressed:
			_touches[ev.index] = ev.position
			if _touches.size() == 1 and ev.double_tap and mv._ruler_on:
				mv._ruler_double()
				mark_dirty()
			elif _touches.size() == 1:
				_pointer_down(ev.position)
			else:
				# Two fingers: pinch zoom + twist rotate + vertical tilt!
				var had_drag := (_drag_token >= 0)
				_drag_token = -1
				_drag_path.clear()
				_moved = true
				if mv._drag_thing:
					mv._drag_thing = false
					if Furnish.of(mv) != null:
						Furnish.of(mv).cancel()
				mv.guards.cancel()
				if mv.area_place != null and is_instance_valid(mv.area_place) and mv.area_place.has_method("two_fingers"):
					mv.area_place.two_fingers()  # as the flat map's
				_stop_hold()
				_pinch_dist = _touch_spread()
				_pinch_ang = _touch_angle()
				_pinch_mid = _touch_mid()
				if had_drag:
					mark_dirty()
				else:
					mark_cam_dirty()
		else:
			_touches.erase(ev.index)
			if _touches.is_empty():
				_pointer_up(ev.position)
			else:
				_pinch_dist = _touch_spread()
				_pinch_ang = _touch_angle()
				_pinch_mid = _touch_mid()
	elif ev is InputEventScreenDrag:
		_touches[ev.index] = ev.position
		if _touches.size() >= 2:
			var sp := _touch_spread()
			var ang := _touch_angle()
			var mid := _touch_mid()
			if _pinch_dist > 8.0 and sp > 8.0:
				zoom_by(sp / _pinch_dist)
			var dang := wrapf(ang - _pinch_ang, -PI, PI)
			# The map turns with the fingers: a bigger yaw swings the camera anticlockwise round the
			# middle (seen from above), so the map turns clockwise on the screen, as dang > 0 does.
			if absf(dang) > 0.004 and view_mode != "fps":
				cam_yaw = wrapf(cam_yaw + dang, -PI, PI)
			var dmid := mid - _pinch_mid
			if absf(dmid.y) > 0.5 and absf(dang) < 0.03 and absf(sp - _pinch_dist) < 4.0 and view_mode != "fps":
				cam_pitch = clampf(cam_pitch + dmid.y * 0.005, deg_to_rad(22.0), deg_to_rad(78.0))
			_pinch_dist = sp
			_pinch_ang = ang
			_pinch_mid = mid
			_apply_camera()
			_update_cutaway_walls()
			mark_cam_dirty()
		else:
			_pointer_move(ev.position, ev.relative)
	elif ev is InputEventMouseButton:
		match ev.button_index:
			MOUSE_BUTTON_LEFT:
				if ev.pressed and ev.double_click and mv._ruler_on:
					mv._ruler_double()
					mark_dirty()
				elif ev.pressed:
					_press_btn = MOUSE_BUTTON_LEFT
					_pointer_down(ev.position)
				else:
					if _press_btn == MOUSE_BUTTON_LEFT:
						_pointer_up(ev.position)
					_press_btn = 0
			MOUSE_BUTTON_RIGHT:
				if ev.pressed:
					_press_btn = MOUSE_BUTTON_RIGHT
					_press_at = ev.position
					_right_moved = false
					_stop_hold()
				else:
					if not _right_moved:
						if mv._ruler_on:
							mv.stop_ruler()
							mark_dirty()
						elif mv.area_place == null:
							_open_menu_at_3d(ev.position)
					_press_btn = 0
			MOUSE_BUTTON_WHEEL_UP:
				if ev.pressed:
					zoom_by(1.14)
			MOUSE_BUTTON_WHEEL_DOWN:
				if ev.pressed:
					zoom_by(1.0 / 1.14)
	elif ev is InputEventMouseMotion:
		if ev.button_mask & MOUSE_BUTTON_MASK_LEFT:
			_pointer_move(ev.position, ev.relative)
		elif (ev.button_mask & MOUSE_BUTTON_MASK_RIGHT) or (ev.button_mask & MOUSE_BUTTON_MASK_MIDDLE):
			if ev.position.distance_to(_press_at) >= 6.0 * K.S:
				_right_moved = true
			_orbit_drag(ev.relative)
	elif ev is InputEventMagnifyGesture:
		zoom_by(ev.factor)
	elif ev is InputEventPanGesture:
		_orbit_drag(-ev.delta * 6.0 * K.S)

func _touch_spread() -> float:
	var ps: Array = _touches.values()
	return (ps[0] as Vector2).distance_to(ps[1]) if ps.size() >= 2 else 0.0

func _touch_angle() -> float:
	var ps: Array = _touches.values()
	if ps.size() < 2:
		return 0.0
	var d: Vector2 = (ps[1] as Vector2) - (ps[0] as Vector2)
	return atan2(d.y, d.x)

func _touch_mid() -> Vector2:
	var ps: Array = _touches.values()
	if ps.is_empty():
		return Vector2.ZERO
	var m := Vector2.ZERO
	for p in ps:
		m += p as Vector2
	return m / float(ps.size())

func _orbit_drag(rel: Vector2) -> void:
	if view_mode == "fps":
		fps_yaw = wrapf(fps_yaw - rel.x * 0.0055, -PI, PI)
		fps_pitch = clampf(fps_pitch - rel.y * 0.0045, deg_to_rad(-36.0), deg_to_rad(32.0))
		_fps_look()
	else:
		cam_yaw = wrapf(cam_yaw - rel.x * 0.0065, -PI, PI)
		cam_pitch = clampf(cam_pitch + rel.y * 0.005, deg_to_rad(22.0), deg_to_rad(78.0))
	_apply_camera()
	_update_cutaway_walls()
	mark_cam_dirty()

func _start_hold() -> void:
	_held = false
	if is_instance_valid(_hold_timer):
		_hold_timer.start()

func _stop_hold() -> void:
	if is_instance_valid(_hold_timer):
		_hold_timer.stop()

func _on_hold_timeout() -> void:
	if _moved or _touches.size() > 1 or mv == null or mv.area_place != null:
		return
	_held = true
	_drag_token = -1
	_drag_path.clear()
	_open_menu_at_3d(_press_at)

func _pointer_down(p: Vector2) -> void:
	_press_at = p
	_moved = false
	_held = false
	_drag_path.clear()

	# 1. Area spell placement takes priority when active!
	if mv.area_place != null and is_instance_valid(mv.area_place):
		var sq_f := screen_to_floor(p)
		mv.area_place.press(mv._sq_px(sq_f))
		_drag_token = -1
		mark_dirty()
		return

	# 2. DM Fog Reveal/Hide pills in 3D.
	if mv._drawing() and mv.walls_edit.tool == "fog":
		for pr in _fog_pill_rects:
			if (pr[0] as Rect2).has_point(p):
				_drag_token = -1
				return

	_start_hold()

	# 3. Ruler measuring on the 3D floor!
	if mv._ruler_on:
		var rsq := Vector2i(screen_to_floor(p).floor())
		mv._ruler = [mv._ruler[0], rsq] if mv._ruler_fixed and mv._ruler.size() == 2 else [rsq, rsq]
		_drag_token = -1
		mark_dirty()
		return

	# 4. In First-Person mode, dragging looks around 360°; tapping walks or interacts!
	if view_mode == "fps":
		_drag_token = -1
		return

	# 5. Door knob press on DM map doesn't start dragging a token standing in the doorway.
	if mv._dm_here() and pick_door_at(p) >= 0:
		_drag_token = -1
		return

	# …a guard's arrow: a drag turns it.
	if _press_guard(p):
		_drag_token = -1
		_stop_hold()
		return

	# 6. Token pick & drag!
	_drag_token = pick_token_at(p)
	# …or the DM's tapped piece of furniture (ui/map_furnish.gd): a drag moves it.
	mv._drag_thing = _drag_token < 0 and Furnish.press_piece(mv, pick_thing_at(p), screen_to_floor(p))
	if mv._drag_thing:
		_stop_hold()
		return
	var net = TableNet.running(get_tree())
	var held := _drag_token
	if _drag_token >= 0 and net != null and not net.may_move(mv._tokens()[_drag_token], mv.current()):
		_drag_token = mv.mine_under(held, pick_token_at(p, held))
	if _drag_token >= 0:
		var tk: Dictionary = mv._tokens()[_drag_token]
		_drag_to = Vector2i(int(tk.get("c", 0)), int(tk.get("r", 0)))
		var n: int = mv._span(mv._tokens()[held])
		var fsq := Vector2i(screen_to_floor(p).floor())
		_grab = (fsq - _drag_to).clamp(Vector2i.ZERO, Vector2i(n - 1, n - 1))
		_drag_path = [_drag_to]

func _pointer_move(p: Vector2, rel: Vector2) -> void:
	if _held:
		if p.distance_to(_press_at) < 24.0 * K.S:
			return
		mv._close_pop()
		_pointer_down(_press_at)
		_stop_hold()
	if not _moved and p.distance_to(_press_at) < 10.0 * K.S:
		return
	_moved = true
	_stop_hold()

	if mv.area_place != null and is_instance_valid(mv.area_place):
		var sq_f := screen_to_floor(p)
		if mv.area_place.drag(mv._sq_px(sq_f)):
			mark_dirty()
			return

	if mv._ruler_on and mv._ruler.size() == 2:
		mv._ruler[1] = Vector2i(screen_to_floor(p).floor())
		mark_dirty()
		return

	if view_mode == "fps":
		_orbit_drag(rel)
		return

	if mv._drag_thing:
		if Furnish.of(mv) != null:
			Furnish.of(mv).drag(p, screen_to_floor(p))
		return
	if mv.guards.turning():
		mv.guards.drag(screen_to_floor(p))
		return

	if _drag_token >= 0 and _drag_token < mv._tokens().size():
		var tk: Dictionary = mv._tokens()[_drag_token]
		var next_to := Vector2i(screen_to_floor(p).floor()) - _grab
		var gd: Dictionary = mv.current().get("grid", {}) if mv.current().get("grid") is Dictionary else {}
		if int(gd.get("across", 0)) > 0 and int(gd.get("down", 0)) > 0:
			var sp: int = mv._span(tk)
			next_to = Vector2i(clampi(next_to.x, 0, maxi(0, int(gd.across) - sp)), clampi(next_to.y, 0, maxi(0, int(gd.down) - sp)))
		if next_to != _drag_to:
			_drag_to = next_to
			_drag_along(tk, _drag_to)
			mark_dirty()
		return

	# Panning across the 3D tabletop floor: the table follows the finger or mouse (the user's
	# tablet test, 2026-12-18: up and down were flipped). fwd is the way the camera looks, so a
	# drag up (rel.y < 0) pulls the camera back and the table slides up with the finger.
	var right := Vector3(cos(cam_yaw), 0.0, -sin(cam_yaw))
	var fwd := Vector3(-sin(cam_yaw), 0.0, -cos(cam_yaw))
	var speed := cam_dist * 1.05 / maxf(240.0, size.y)
	cam_focus -= (right * rel.x - fwd * (rel.y / maxf(0.35, sin(cam_pitch)))) * speed
	var b := _map_bounds_sq().grow(2.0)
	cam_focus.x = clampf(cam_focus.x, b.position.x, b.end.x)
	cam_focus.z = clampf(cam_focus.z, b.position.y, b.end.y)
	_apply_camera()
	_update_cutaway_walls()
	mark_cam_dirty()

func _pointer_up(p: Vector2) -> void:
	_stop_hold()
	if mv._drag_thing:
		mv._drag_thing = false
		if Furnish.of(mv) != null:
			Furnish.of(mv).let_go()
		return
	if mv.guards.turning():
		# (a tap on a door their arrow lies before: the door's, as on the flat map)
		var dk := pick_door_at(p) if not _moved and not mv._dm_here() and pick_token_at(p) < 0 else -1
		if dk < 0:
			mv.guards.let_go(_moved)
		else:
			mv.guards.cancel()
			DoorCard.open(mv, dk)
			_place_pop_near_3d(p)
		return
	if _held:
		_held = false
		_drag_token = -1
		_drag_path.clear()
		return

	if mv.area_place != null and is_instance_valid(mv.area_place):
		# The room picker: a tap on a standing figure is a tap on its token, not on the floor behind it.
		var on := pick_token_at(p) if not _moved and _pick_look() != null else -1
		if on >= 0:
			mv.area_place.release(mv._token_pos(on, mv._tokens()[on], mv._bench()))
		elif not _moved or mv.area_place._grab:
			mv.area_place.release(mv._sq_px(screen_to_floor(p)))
		mark_dirty()
		return

	if not _moved and mv._drawing() and mv.walls_edit.tool == "fog":
		for pr in _fog_pill_rects:
			if (pr[0] as Rect2).has_point(p):
				(pr[1] as Callable).call()
				return

	if mv._ruler_on:
		if not _moved and not mv._ruler_fixed:
			mv._ruler = []
		mark_dirty()
		return

	# A play test: Move on her card, then a tap on the square (core/play_test.gd).
	var pt = TableNet.play_test(get_tree()) if not _moved else null
	if pt != null and pt.tap(Vector2i(screen_to_floor(p).floor())):
		_drag_token = -1
		mark_dirty()
		return

	if _drag_token >= 0 and _moved:
		var idx := _drag_token
		var to := _drag_to
		_drag_token = -1
		_drag_path.clear()
		_commit_token_move(idx, to)
		mv._sel = idx if mv._sel == idx else -1
		mv._show_token_bar()
		mark_dirty()
		return

	_drag_token = -1
	_drag_path.clear()
	if _moved:
		mark_dirty()
		return

	var two: Dictionary = ClashTags.at(mv, p, _on_floor, pick_token_at(p) < 0)
	if not two.is_empty():
		mv._sel = -1
		ClashTags.open(mv, two, p)
		mv._show_token_bar()
		mark_dirty()
		return
	var eye := _eye_at(p)
	if eye >= 0:
		mv._sel = -1
		MapEye.show(mv, mv._tokens()[eye])
		mv._show_token_bar()
		mark_dirty()
		return
	# Deliberate tap (no drag): check 3D doors & 3D tokens, or tap-to-walk in First-Person!
	var door_k := pick_door_at(p)
	var tok_i := pick_token_at(p)

	if mv._dm_here() and door_k >= 0 and tok_i < 0:
		_toggle_dm_door(door_k)
		return
	if not mv._dm_here() and door_k >= 0 and tok_i < 0:
		DoorCard.open(mv, door_k)
		_place_pop_near_3d(p)
		return
	if tok_i >= 0:
		mv._sel = tok_i
		mv.tapped.emit(mv._tokens()[tok_i])
		mv._show_token_bar()
		mark_dirty()
		return

	# Empty floor square tapped!
	if view_mode == "fps":
		var fsq := Vector2i(screen_to_floor(p).floor())
		var shade = mv._shade if is_instance_valid(mv._shade) and mv._shade.visible else null
		if shade == null or mv._dm_here() or shade.knows(Vector2(fsq) + Vector2(0.5, 0.5)):
			var my_i := _fps_eye_token_index()
			var net = TableNet.running(get_tree())
			if my_i >= 0 and my_i < mv._tokens().size() and (net == null or net.may_move(mv._tokens()[my_i], mv.current())):
				var me_tk: Dictionary = mv._tokens()[my_i]
				if not _fps_walk_ok(me_tk, Vector2i(int(me_tk.get("c", 0)), int(me_tk.get("r", 0))), fsq):
					_fps_blocked_note()
					return
				_commit_token_move(my_i, fsq)
				return

	# The DM: a piece of furniture's card (with a token's open, a tap there only closes that).
	if view_mode != "fps" and mv._sel < 0 and Furnish.tap_piece(mv, pick_thing_at(p)):
		return
	Furnish.close(mv)
	mv._sel = -1
	mv.tapped.emit({})
	mv._show_token_bar()
	mark_dirty()

func _commit_token_move(idx: int, to: Vector2i) -> void:
	if mv == null or idx < 0 or idx >= mv._tokens().size():
		return
	var tk: Dictionary = mv._tokens()[idx]
	if Vector2i(int(tk.get("c", 0)), int(tk.get("r", 0))) == to:
		return
	var netm = TableNet.running(get_tree())
	if tk.get("me", false) and netm != null and netm.move_why(Vector2i(int(tk.get("c", 0)), int(tk.get("r", 0))), to, MP.feet(mv.current())) != "":
		netm.say("turn", netm.act_block("move"), 3.0)
	else:
		mv._drop(tk, to)
	if view_mode == "fps":
		_follow_fps_token_if_moved()
		_apply_camera()
	mark_dirty()

func _toggle_dm_door(door_k: int) -> void:
	var walls: Array = Walls.of(mv.current())
	if door_k < 0 or door_k >= walls.size():
		return
	var w: Dictionary = walls[door_k]
	w["open"] = w.get("open", false) != true
	if w.open:
		w.erase("locked")
		w.erase("lock_side")
	mv.walls_saved()
	mark_dirty()

func _open_menu_at_3d(screen_pos: Vector2) -> void:
	if mv == null:
		return
	mv._menu_wall = -1
	var door_k := pick_door_at(screen_pos)
	var tok_i := pick_token_at(screen_pos)
	var wall_k := pick_wall_at(screen_pos) if (door_k < 0 and tok_i < 0) else -1
	var p_2d: Vector2
	if mv._dm_here() and door_k >= 0:
		var w: Dictionary = Walls.of(mv.current())[door_k]
		p_2d = (mv._sq_px(Walls.a_of(w)) + mv._sq_px(Walls.b_of(w))) * 0.5
	elif tok_i >= 0:
		p_2d = mv._token_pos(tok_i, mv._tokens()[tok_i], {})
	elif mv._dm_here() and wall_k >= 0:
		mv._menu_wall = wall_k
		var ww: Dictionary = Walls.of(mv.current())[wall_k]
		p_2d = (mv._sq_px(Walls.a_of(ww)) + mv._sq_px(Walls.b_of(ww))) * 0.5
	else:
		var th := pick_thing_at(screen_pos) if mv._dm_here() else -1  # held on a tree's top: the tree
		p_2d = mv._sq_px(screen_to_floor(screen_pos) if th < 0 else Things.at_of(Things.of(mv.current())[th]))
	MapMenu.open(mv, p_2d)
	mv._menu_wall = -1
	_place_pop_near_3d(screen_pos)

func _place_pop_near_3d(screen_pos: Vector2) -> void:
	if mv == null or not is_instance_valid(mv._pop_node) or mv._pop_node.get_child_count() == 0:
		return
	var card := mv._pop_node.get_child(0) as Control
	if card == null:
		return
	var w := 324.0 * K.S
	var at := Vector2(screen_pos.x + 18.0 * K.S, clampf(screen_pos.y - 30.0 * K.S, 52.0 * K.S, maxf(52.0 * K.S, size.y - 240.0 * K.S)))
	var av: Rect2 = mv.avoid
	if at.x + w > size.x or (av.size.x > 0 and Rect2(at, Vector2(w, 260.0 * K.S)).intersects(av)):
		at.x = maxf(8.0 * K.S, screen_pos.x - 18.0 * K.S - w)
	card.position = at
	# All of it on the screen, once it's as tall as what's in it (the DM's "Put here" ran off the bottom, 2026-12-27).
	var wc: WeakRef = weakref(card)
	(func():
		var c = wc.get_ref()
		if c != null:
			c.position.y = maxf(8.0 * K.S, minf(c.position.y, size.y - c.size.y - 8.0 * K.S))).call_deferred()
