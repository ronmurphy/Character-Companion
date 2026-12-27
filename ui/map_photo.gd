# A battle map from a photo of the table's map: take a photo (or pick one in the mini browser),
# straighten it by lining up the map's four edges, fit the grid, save. The maths and files are
# in core/map_photo.gd. The user picked (2026-12-05, mockups/shots/app/map-straighten-options.png):
# the agent finds the border first, then the player lines up the edges (hidden corners are where
# the edges meet), then fits the grid.
# A full-screen overlay over the sheet or table: setup(ch, theme), then `saved(record)` or `closed`.
extends Control

const K := preload("res://ui/kit.gd")
const U := preload("res://core/util.gd")
const MP := preload("res://core/map_photo.gd")
const MapView := preload("res://ui/map_view.gd")

signal saved(rec: Dictionary)
signal closed

# The camera's picture arrives as two planes (Y, then CbCr) on Android; on computers often RGB.
const CAM_SHADER := """shader_type canvas_item;
uniform sampler2D y_t : filter_linear;
uniform sampler2D c_t : filter_linear;
uniform int rot = 0;
uniform bool ycbcr = true;
void fragment() {
	vec2 uv = UV;
	if (rot == 1) { uv = vec2(UV.y, 1.0 - UV.x); }
	else if (rot == 2) { uv = vec2(1.0 - UV.y, UV.x); }
	if (ycbcr) {
		float Y = texture(y_t, uv).r;
		vec2 C = texture(c_t, uv).rg - vec2(0.5);
		COLOR = vec4(Y + 1.402 * C.y, Y - 0.344 * C.x - 0.714 * C.y, Y + 1.772 * C.x, 1.0);
	} else {
		COLOR = vec4(texture(y_t, uv).rgb, 1.0);
	}
}"""

var ch: Dictionary
var t: Dictionary
var ask_border: Callable  # set by the sheet when an agent can look at the photo: (image, done(text, err))
var ask_count: Callable   # the same, to count the squares on the straightened map
var agent_name := ""
var _agent_note: Label
var _body: VBoxContainer
var _title: Label
var _back: Callable

# the camera
var _feed: CameraFeed
var _small := -1
var _big := -1
var _frames := 0
var _cam_mat: ShaderMaterial
var _cam_rect: ColorRect
var _cam_aspect := 0.75  # width : height on screen
var _sharp := false
var _busy := false

# the photo being straightened
var _photo: Image
var _photo_tex: ImageTexture
var _photo_path := ""
var _edges := []      # four edges (top, right, bottom, left), each two points in photo pixels
var _drag := -1       # the handle being dragged (edge * 2 + end), -1 none
var _view: Control    # the photo with the edges drawn on it
var _below: Control   # under the photo: the straightened preview, or the magnifier while dragging
var _preview: ColorRect
var _straight: Image  # the straightened map
var _sq := {}         # the grid's square (core/map_photo.gd)
# What the agent found besides the border (core/map_photo.gd parse_grid, parse_figures).
var _agent_grid := Vector2i.ZERO
var _agent_grid_used := false
var _figures := []    # photo pixels
var _erase := true    # erase the figures and make them tokens
var _show_after := true
var _clean: Image     # the map with the figures erased, for _clean_for
var _clean_tex: ImageTexture
var _clean_for := ""
var _grid_checked := false
var _feet := 5  # one square, in feet
var _cleaning := 0  # erasings running

func setup(character: Dictionary, theme: Dictionary) -> Control:
	ch = character
	t = theme
	return self

func _ready() -> void:
	K.full(self)
	mouse_filter = Control.MOUSE_FILTER_STOP
	load("res://ui/back_rule.gd").claim(self, func(): _back.call())  # the phone's Back is its own ‹: a step back, not the sheet under it
	add_child(K.background(t))
	var m := MarginContainer.new()
	K.full(m)
	for side in ["left", "right"]:
		m.add_theme_constant_override("margin_" + side, int(16 * K.S))
	m.add_theme_constant_override("margin_top", int(34 * K.S))
	m.add_theme_constant_override("margin_bottom", int(18 * K.S))
	add_child(m)
	var v := K.VB(12)
	m.add_child(v)
	var back := K.drawn(Vector2(20, 20), func(c: Control):
		var w := c.size.x
		c.draw_polyline(PackedVector2Array([Vector2(w * 0.65, w * 0.15), Vector2(w * 0.3, w * 0.5), Vector2(w * 0.65, w * 0.85)]), t.accent, 2.5 * K.S, true))
	var bk := K.P({}, back, [4, 6, 10, 6])
	K.on_tap(bk, func(): _back.call())
	_title = K.L("", t.fh, 22, t.text)
	v.add_child(K.HB(6, [K.center_v(bk), K.expand(_title)]))
	_body = K.VB(12)
	_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(_body)
	_show_camera()

func _exit_tree() -> void:
	_stop_camera()

func _clear(title: String, back: Callable) -> void:
	_title.text = title
	_back = back
	for c in _body.get_children():
		c.queue_free()

func _close() -> void:
	_stop_camera()
	closed.emit()
	queue_free()

func _note(text: String) -> Label:
	return K.L(text, t.fb, 14, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})

func _btn(text: String, fn: Callable, primary := true) -> Control:
	var st := {"fill": t.accent if primary else Color(t.accent, 0.08), "radius": 22, "border": Color(t.accent, 0.7), "bw": 1.2}
	var b := K.P(st, K.L(text, t.fb, 17, t.sheet.fill if primary else t.text, HORIZONTAL_ALIGNMENT_CENTER), [16, 12, 16, 12])
	K.on_tap(b, fn)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return b

func _char_name() -> String:
	return str(U.dg(ch, "identity").get("name", "Map"))

# ---------- 1. the camera ----------

func _show_camera() -> void:
	_clear("Photo of the map", _close)
	var asp := AspectRatioContainer.new()
	asp.size_flags_vertical = Control.SIZE_EXPAND_FILL
	asp.ratio = _cam_aspect
	_cam_rect = ColorRect.new()
	_cam_rect.color = Color(0, 0, 0, 1)
	asp.add_child(_cam_rect)
	_body.add_child(asp)
	var status := _note("Starting the camera…")
	status.name = "Status"
	_body.add_child(status)
	# The shutter, with the Sharp switch and the browser beside it.
	var shutter := K.drawn(Vector2(72, 72), func(c: Control):
		var r := c.size.x / 2
		c.draw_circle(c.size / 2, r - 2 * K.S, Color(t.text, 0.95))
		c.draw_arc(c.size / 2, r - 1 * K.S, 0, TAU, 48, t.accent, 3 * K.S, true)
		c.draw_circle(c.size / 2, r - 10 * K.S, Color(t.accent, 0.25) if _busy else Color(1, 1, 1, 1)))
	K.on_tap(shutter, _take)
	var sharp := K.HB(8, [_switch(), K.VB(0, [K.L("Sharp", t.fb, 15, t.text), K.L("12 MP, slower", t.fb, 11, t.text2)])])
	K.on_tap(sharp, func():
		_sharp = not _sharp
		sharp.get_child(0).queue_redraw())
	var pick := K.VB(2, [K.center(K.icon("file", t.accent, 24)), K.L("Choose a photo", t.fb, 12, t.text, HORIZONTAL_ALIGNMENT_CENTER)])
	K.on_tap(pick, _show_browser)
	_body.add_child(K.HB(10, [K.expand(K.center_v(sharp)), K.center(shutter), K.expand(K.center_v(pick))]))
	_start_camera()

func _switch() -> Control:
	return K.drawn(Vector2(40, 22), func(c: Control):
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(t.accent, 0.8) if _sharp else Color(t.text2, 0.3)
		sb.set_corner_radius_all(int(11 * K.S))
		c.draw_style_box(sb, Rect2(Vector2.ZERO, c.size))
		var r := c.size.y / 2 - 3 * K.S
		c.draw_circle(Vector2(c.size.x - c.size.y / 2 if _sharp else c.size.y / 2, c.size.y / 2), r, Color.WHITE))

func _say(text: String) -> void:
	var l := _body.get_node_or_null("Status") as Label
	if l:
		l.text = text

func _start_camera() -> void:
	# A check or a render never opens this computer's own camera (its first picture, cut short, was an
	# error in a check's log now and then: 2026-12-23 and 24).
	if load("res://core/play_history.gd").testing():
		_say("No camera here. Choose a photo you already have.")
		return
	if OS.get_name() == "Android" and not OS.request_permission("android.permission.CAMERA"):
		_say("Allow the camera to take a photo of the map, or choose a photo you already have.")
		if not get_tree().on_request_permissions_result.is_connected(_on_permission):
			get_tree().on_request_permissions_result.connect(_on_permission)
		return
	CameraServer.monitoring_feeds = true
	# The feeds appear a moment after monitoring starts.
	for i in 30:
		if CameraServer.get_feed_count() > 0 or not is_inside_tree():
			break
		await get_tree().create_timer(0.1).timeout
	if not is_inside_tree() or _title.text != "Photo of the map":
		return
	_feed = null
	for f in CameraServer.feeds():
		if _feed == null or f.get_position() == CameraFeed.FEED_BACK:
			_feed = f
	if _feed == null:
		_say("No camera here. Choose a photo you already have.")
		return
	_pick_formats()
	if _small >= 0:
		_feed.set_format(_small, {})
	if not _feed.frame_changed.is_connected(_on_frame):
		_feed.frame_changed.connect(_on_frame)
	_feed.feed_is_active = true
	var n := _frames
	for i in 50:
		if _frames > n or not is_inside_tree():
			break
		await get_tree().create_timer(0.1).timeout
	if not is_inside_tree() or _feed == null:
		return
	if _frames == n:
		_say("The camera didn't start. Choose a photo instead.")
		return
	_show_feed()
	_say("Get the whole map in, from any angle: you'll line up its edges next.")

func _on_permission(perm: String, granted: bool) -> void:
	if perm.ends_with("CAMERA") and granted and is_inside_tree() and _title.text == "Photo of the map":
		_start_camera()
	elif perm.ends_with("READ_MEDIA_IMAGES") or perm.ends_with("READ_EXTERNAL_STORAGE"):
		if granted and is_inside_tree() and _title.text == "Choose a photo":
			_show_browser()

func _on_frame() -> void:
	_frames += 1

# 4:3 formats: the smallest at least 1900 wide for the preview and Quick photos, the largest for Sharp.
func _pick_formats() -> void:
	_small = -1
	_big = -1
	var fm: Array = _feed.get_formats()
	var best_small := 1 << 40
	var best_big := 0
	for i in fm.size():
		var w := int(fm[i].get("width", 0))
		var h := int(fm[i].get("height", 0))
		if w <= 0 or h <= 0 or w * 3 != h * 4:
			continue
		if w >= 1900 and w * h < best_small:
			best_small = w * h
			_small = i
		if w * h > best_big:
			best_big = w * h
			_big = i
	if _small < 0:
		_small = _big

func _show_feed() -> void:
	var rot := 0
	var tr := _feed.feed_transform
	if absf(tr.x.y) > 0.5:
		rot = 1 if tr.x.y > 0 else 2
	var ycbcr := _feed.get_datatype() == CameraFeed.FEED_YCBCR_SEP
	var sh := Shader.new()
	sh.code = CAM_SHADER  # set before the material gets it, or the picture stays white
	_cam_mat = ShaderMaterial.new()
	_cam_mat.shader = sh
	var y := CameraTexture.new()
	y.camera_feed_id = _feed.get_id()
	y.which_feed = CameraServer.FEED_Y_IMAGE if ycbcr else CameraServer.FEED_RGBA_IMAGE
	_cam_mat.set_shader_parameter("y_t", y)
	if ycbcr:
		var c := CameraTexture.new()
		c.camera_feed_id = _feed.get_id()
		c.which_feed = CameraServer.FEED_CBCR_IMAGE
		_cam_mat.set_shader_parameter("c_t", c)
	_cam_mat.set_shader_parameter("rot", rot)
	_cam_mat.set_shader_parameter("ycbcr", ycbcr)
	var fm: Dictionary = _feed.get_formats()[_small] if _small >= 0 else {}
	var w := float(fm.get("width", 4))
	var h := float(fm.get("height", 3))
	_cam_aspect = h / w if rot != 0 else w / h
	if is_instance_valid(_cam_rect):
		_cam_rect.material = _cam_mat
		(_cam_rect.get_parent() as AspectRatioContainer).ratio = _cam_aspect

func _stop_camera() -> void:
	if _feed != null and _feed.feed_is_active:
		_feed.feed_is_active = false
	_feed = null

func _take() -> void:
	if _busy or _feed == null or _cam_mat == null:
		return
	_busy = true
	_say("Hold still…")
	var fmt := _small
	if _sharp and _big >= 0 and _big != _small:
		fmt = _big
		_feed.feed_is_active = false
		_feed.set_format(_big, {})
		_feed.feed_is_active = true
		# Let focus and exposure settle at the new size (the first try was dark and soft).
		var n := _frames
		var t0 := Time.get_ticks_msec()
		while (_frames < n + 15 or Time.get_ticks_msec() - t0 < 700) and Time.get_ticks_msec() - t0 < 8000:
			await get_tree().process_frame
	var fm: Dictionary = _feed.get_formats()[fmt]
	var w := int(fm.get("width", 1920))
	var h := int(fm.get("height", 1440))
	var size_px := Vector2i(h, w) if int(_cam_mat.get_shader_parameter("rot")) != 0 else Vector2i(w, h)
	var vp := SubViewport.new()
	vp.size = size_px
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	var r := ColorRect.new()
	r.size = Vector2(size_px)
	r.material = _cam_mat
	vp.add_child(r)
	add_child(vp)
	# The app draws only when something changes (low processor mode): draw this frame for sure.
	var low := OS.low_processor_usage_mode
	OS.low_processor_usage_mode = false
	await RenderingServer.frame_post_draw
	OS.low_processor_usage_mode = low
	var img := vp.get_texture().get_image()
	vp.queue_free()
	if fmt != _small and _feed != null:
		_feed.feed_is_active = false
		_feed.set_format(_small, {})
		_feed.feed_is_active = true
	_busy = false
	if img == null or img.is_empty():
		_say("Couldn't take the photo. Try again.")
		return
	img.convert(Image.FORMAT_RGB8)
	_say("Saving…")
	var path := await _save_jpg(img, "")
	_stop_camera()
	_start_straighten(img, path)

# Saves on a thread (a 12 MP JPEG takes about half a second on a phone).
func _save_jpg(img: Image, suffix: String) -> String:
	var name := _char_name()
	var th := Thread.new()
	th.start(func(): return MP.save_photo(img, name, suffix))
	while th.is_alive():
		await get_tree().process_frame
	return str(th.wait_to_finish())

# ---------- 2. the mini browser ----------

var _thumb_queue := []
var _thumb_busy := false
var _camera_shown := 30

func _show_browser() -> void:
	_stop_camera()
	_clear("Choose a photo", _show_camera)
	if OS.get_name() == "Android":
		if not get_tree().on_request_permissions_result.is_connected(_on_permission):
			get_tree().on_request_permissions_result.connect(_on_permission)
		OS.request_permission("android.permission.READ_MEDIA_IMAGES")
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	K.slim_scrollbar(sc, t)
	var v := K.VB(10)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(v)
	_body.add_child(sc)
	_thumb_queue.clear()
	var mine := MP.list_photos(MP.maps_dir())
	v.add_child(K.L("Map photos", t.fh, 19, t.text))
	if mine.is_empty():
		v.add_child(_note("None yet: photos you take here are kept in Documents/CharacterCompanion/Maps."))
	else:
		v.add_child(_grid(mine))
	v.add_child(K.gap(4))
	var cam := MP.list_photos(MP.camera_dir())
	v.add_child(K.L("Camera", t.fh, 19, t.text))
	if cam.is_empty():
		v.add_child(_note("No camera photos found (or the app may not look at them: allow photos when Android asks)."))
	else:
		v.add_child(_grid(cam.slice(0, _camera_shown)))
		if cam.size() > _camera_shown:
			var more := _btn("Show more (%d)" % (cam.size() - _camera_shown), func():
				_camera_shown += 30
				_show_browser(), false)
			v.add_child(more)
	v.add_child(K.gap(4))
	v.add_child(_btn("Another file…", _native_pick, false))
	_next_thumb()

func _grid(items: Array) -> GridContainer:
	var g := GridContainer.new()
	g.columns = 3
	g.add_theme_constant_override("h_separation", int(6 * K.S))
	g.add_theme_constant_override("v_separation", int(6 * K.S))
	for it in items:
		var tr := TextureRect.new()
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		tr.custom_minimum_size = Vector2(0, 110 * K.S)
		tr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var cell := K.P({"fill": Color(t.text2, 0.12), "radius": 8}, tr, 0)
		cell.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		K.on_tap(cell, _open_photo.bind(str(it.path)))
		g.add_child(cell)
		_thumb_queue.append([tr, str(it.path)])
	return g

# Thumbnails one at a time on a worker thread, so the list scrolls while they come in.
func _next_thumb() -> void:
	if _thumb_busy or _thumb_queue.is_empty() or not is_inside_tree():
		return
	var job: Array = _thumb_queue.pop_front()
	if not is_instance_valid(job[0]):
		_next_thumb()
		return
	_thumb_busy = true
	var th := Thread.new()
	th.start(func(): return MP.thumbnail(job[1], 240))
	while th.is_alive():
		await get_tree().process_frame
	var img = th.wait_to_finish()
	_thumb_busy = false
	if img is Image and is_instance_valid(job[0]):
		(job[0] as TextureRect).texture = ImageTexture.create_from_image(img)
	_next_thumb()

func _native_pick() -> void:
	var fd := FileDialog.new()
	fd.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	fd.access = FileDialog.ACCESS_FILESYSTEM
	fd.use_native_dialog = true
	fd.filters = PackedStringArray(["*.jpg, *.jpeg, *.png, *.webp ; Pictures"])
	fd.title = "Choose a photo of the map"
	add_child(fd)
	fd.file_selected.connect(func(p: String):
		fd.queue_free()
		_open_photo(p))
	fd.canceled.connect(fd.queue_free)
	fd.popup_centered_ratio(0.9)

func _open_photo(path: String) -> void:
	_thumb_queue.clear()
	_clear("Choose a photo", _show_browser)
	_body.add_child(_note("Opening the photo…"))
	var th := Thread.new()
	th.start(func(): return MP.Portraits.image_from_bytes(FileAccess.get_file_as_bytes(path)))
	while th.is_alive():
		await get_tree().process_frame
	var img = th.wait_to_finish()
	if not (img is Image) or img.is_empty():
		_show_browser()
		return
	# Very big photos are cut down to 4096 on the long side (the phone's own camera makes 12–50 MP).
	var k := 4096.0 / maxf(img.get_width(), img.get_height())
	if k < 1.0:
		img.resize(int(img.get_width() * k), int(img.get_height() * k), Image.INTERPOLATE_LANCZOS)
	img.convert(Image.FORMAT_RGB8)
	# A photo from elsewhere is kept as it was; one already in the maps folder is used in place.
	_start_straighten(img, path)

# ---------- 3. straighten: line up the four edges ----------

func _start_straighten(img: Image, path: String) -> void:
	_photo = img
	_photo_path = path
	_photo_tex = ImageTexture.create_from_image(img)
	var cs := MP.default_corners(img.get_width(), img.get_height())
	_set_edges_from(cs)
	_show_straighten()

# Each edge gets two handles a quarter of the way in from its corners.
func _set_edges_from(cs: Array) -> void:
	_edges = []
	for e in MP.edges_from_corners(cs):
		_edges.append([e[0].lerp(e[1], 0.25), e[0].lerp(e[1], 0.75)])

func _corners() -> Array:
	return MP.corners_from_edges(_edges)

func _show_straighten() -> void:
	_clear("Straighten the map", _show_camera)
	_view = Control.new()
	_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_view.custom_minimum_size = Vector2(0, 220 * K.S)
	_view.mouse_filter = Control.MOUSE_FILTER_STOP
	_view.clip_contents = true
	var view := _view
	view.draw.connect(func(): if view == _view: _draw_view())  # only the current one (see _show_grid)
	_view.gui_input.connect(_view_input)
	_body.add_child(_view)
	_below = Control.new()
	_below.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_below.custom_minimum_size = Vector2(0, 160 * K.S)
	_below.clip_contents = true
	var below := _below
	below.draw.connect(func(): if below == _below: _draw_below())
	_preview = ColorRect.new()
	K.full(_preview)
	_preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_below.add_child(_preview)
	_body.add_child(_below)
	_agent_note = _note("Drag the gold handles onto the map's border, two on each edge, anywhere along it. A covered corner is fine: it's where the edges meet.")
	_body.add_child(_agent_note)
	if ask_border.is_valid():
		_body.add_child(K.HB(10, [_btn("Ask %s to find it" % agent_name, _ask_agent, false), _btn("Next: fit the grid", _to_grid)]))
	else:
		_body.add_child(_btn("Next: fit the grid", _to_grid))
	_update_preview()

func _ask_agent() -> void:
	if _busy:
		return
	_busy = true
	_agent_note.text = "%s is looking at the photo on your computer…" % agent_name
	ask_border.call(_photo, func(text: String, err: String):
		_busy = false
		if not is_inside_tree() or not is_instance_valid(_agent_note):
			return
		if err != "":
			_agent_note.text = err
			return
		var cs := MP.parse_border(text, Vector2(_photo.get_size()))
		if cs.is_empty():
			_agent_note.text = "%s couldn't find the border. Line up the edges yourself: drag the gold handles." % agent_name
			return
		_set_edges_from(cs)
		_agent_grid = MP.parse_grid(text)
		_grid_guess = MP.grid_is_guess(text)
		_agent_grid_used = false
		_figures = MP.parse_figures(text, Vector2(_photo.get_size()))
		_clean_for = ""
		_view.queue_redraw()
		_update_preview()
		var said := MP.border_note(text)
		_agent_note.text = "%s: %s Drag any handle that's off." % [agent_name, said if said != "" else "found the border."])

# The photo fitted into the view: its rect on screen and the scale from photo pixels.
func _fit() -> Array:
	var ps := Vector2(_photo.get_size())
	var k := minf(_view.size.x / ps.x, _view.size.y / ps.y)
	var sz := ps * k
	return [Rect2((_view.size - sz) / 2, sz), k]

func _to_view(p: Vector2) -> Vector2:
	var f := _fit()
	return f[0].position + p * f[1]

func _from_view(p: Vector2) -> Vector2:
	var f := _fit()
	return (p - f[0].position) / f[1]

func _draw_view() -> void:
	if _photo_tex == null:
		return
	var f := _fit()
	_view.draw_texture_rect(_photo_tex, f[0], false)
	var cs := _corners()
	var ok := cs.size() == 4 and MP.is_convex(cs)
	var col: Color = t.accent if ok else t.danger
	# Each edge drawn long, through its two handles, so a hidden corner still shows where it is.
	for e in _edges:
		var a := _to_view(e[0])
		var b := _to_view(e[1])
		var d := (b - a).normalized() * (_view.size.length())
		var seg := _clip(a - d, b + d, f[0])
		if seg.size() == 2:
			_view.draw_line(seg[0], seg[1], Color(col, 0.35), 1.5 * K.S, true)
	if ok:
		var pts := PackedVector2Array()
		for c in cs:
			pts.append(_to_view(c))
		pts.append(pts[0])
		_view.draw_polyline(pts, col, 2.5 * K.S, true)
	for i in 8:
		var p := _to_view(_edges[i / 2][i % 2])
		var e: Array = _edges[i / 2]
		var dir := (_to_view(e[1]) - _to_view(e[0])).normalized()
		_draw_pill(_view, p, dir, i == _drag)

# The part of the line a–b inside rect r (Liang–Barsky); [] when it misses.
static func _clip(a: Vector2, b: Vector2, r: Rect2) -> Array:
	var t0 := 0.0
	var t1 := 1.0
	var d := b - a
	for k in [[-d.x, a.x - r.position.x], [d.x, r.end.x - a.x], [-d.y, a.y - r.position.y], [d.y, r.end.y - a.y]]:
		var p: float = k[0]
		var q: float = k[1]
		if absf(p) < 1e-9:
			if q < 0:
				return []
		else:
			var u := q / p
			if p < 0:
				t0 = maxf(t0, u)
			else:
				t1 = minf(t1, u)
	return [a + d * t0, a + d * t1] if t0 <= t1 else []

func _draw_pill(c: Control, p: Vector2, dir: Vector2, on: bool) -> void:
	var half := dir * 11 * K.S
	c.draw_line(p - half, p + half, Color(0, 0, 0, 0.6), 12 * K.S, true)
	c.draw_line(p - half, p + half, t.text if on else t.accent, 8 * K.S, true)

func _view_input(ev: InputEvent) -> void:
	if _photo == null:
		return
	var pos := Vector2.ZERO
	if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT:
		pos = ev.position
		if ev.pressed:
			_drag = -1
			var best := 34.0 * K.S
			for i in 8:
				var d := _to_view(_edges[i / 2][i % 2]).distance_to(pos)
				if d < best:
					best = d
					_drag = i
			if _drag >= 0:
				set_meta("grab", pos - _to_view(_edges[_drag / 2][_drag % 2]))
				if is_instance_valid(_preview):
					_preview.visible = false  # the magnifier shows in its place while dragging
		else:
			_drag = -1
			_update_preview()
		_view.queue_redraw()
		_below.queue_redraw()
		_view.accept_event()
	elif ev is InputEventMouseMotion and _drag >= 0:
		var p: Vector2 = ev.position - get_meta("grab", Vector2.ZERO)
		var f := _fit()
		var r: Rect2 = f[0]
		p = p.clamp(r.position, r.end)
		_edges[_drag / 2][_drag % 2] = _from_view(p)
		_view.queue_redraw()
		_below.queue_redraw()
		_view.accept_event()

# Under the photo: the magnifier while a handle is dragged, else the straightened preview.
func _draw_below() -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0, 0, 0, 0.35)
	sb.border_color = Color(t.accent, 0.5)
	sb.set_border_width_all(int(1 * K.S))
	sb.set_corner_radius_all(int(12 * K.S))
	_below.draw_style_box(sb, Rect2(Vector2.ZERO, _below.size))
	if _drag < 0 or _photo_tex == null:
		return
	# The magnifier: the photo around the handle at 4× the view's scale.
	var at: Vector2 = _edges[_drag / 2][_drag % 2]
	var z: float = _fit()[1] * 4.0
	var center := _below.size / 2
	var src_size := _below.size / z
	var src := Rect2(at - src_size / 2, src_size)
	_below.draw_texture_rect_region(_photo_tex, Rect2(Vector2.ZERO, _below.size), src)
	var e: Array = _edges[_drag / 2]
	var a: Vector2 = center + (e[0] - at) * z
	var b: Vector2 = center + (e[1] - at) * z
	var d: Vector2 = (b - a).normalized() * _below.size.length()
	_below.draw_line(a - d, b + d, t.accent, 2 * K.S, true)
	_below.draw_arc(center, 14 * K.S, 0, TAU, 32, t.text, 2 * K.S, true)
	_below.draw_line(center - Vector2(22, 0) * K.S, center + Vector2(22, 0) * K.S, Color(t.text, 0.8), 1 * K.S)
	_below.draw_line(center - Vector2(0, 22) * K.S, center + Vector2(0, 22) * K.S, Color(t.text, 0.8), 1 * K.S)

func _update_preview() -> void:
	if not is_instance_valid(_preview):
		return
	var cs := _corners()
	if cs.size() != 4 or not MP.is_convex(cs):
		_preview.visible = false
		return
	_preview.visible = _drag < 0
	_preview.material = MP.warp_material(_photo_tex, cs)
	# Keep the map's shape: letterbox the preview inside the area below.
	var asp := MP.guess_aspect(cs)
	var area := _below.size if _below.size.x > 0 else Vector2(360, 160) * K.S
	var w := minf(area.x - 8 * K.S, (area.y - 8 * K.S) * asp)
	var h := w / asp
	_preview.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_preview.position = (area - Vector2(w, h)) / 2
	_preview.size = Vector2(w, h)

func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED and is_instance_valid(_preview):
		_update_preview.call_deferred()
	# Turned round on the grid step: laid out again for the new shape.
	if what == NOTIFICATION_RESIZED and is_instance_valid(_map_view) and not _map_view.is_queued_for_deletion() and _beside != _short():
		_beside = _short()
		_show_grid.call_deferred()

# Renders the straightened map at full size (2048 on the long side) on the graphics card.
func _render_straight(cs: Array, aspect: float) -> Image:
	var sz := MP.out_size(aspect)
	var vp := SubViewport.new()
	vp.size = sz
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	var r := ColorRect.new()
	r.size = Vector2(sz)
	r.material = MP.warp_material(_photo_tex, cs)
	vp.add_child(r)
	add_child(vp)
	# The app draws only when something changes (low processor mode): draw this frame for sure.
	var low := OS.low_processor_usage_mode
	OS.low_processor_usage_mode = false
	await RenderingServer.frame_post_draw
	OS.low_processor_usage_mode = low
	var img := vp.get_texture().get_image()
	vp.queue_free()
	if img != null:
		img.convert(Image.FORMAT_RGB8)
	return img

# ---------- 4. fit the grid ----------

var _map_view: Control
var _map_tex: ImageTexture
var _gdrag := ""  # "move" or "size" while the square is dragged
var _flat := false    # a flat picture: its shape is known (MP.is_flat)
var _square := true   # on one, across and down go together and the squares stay square
var _fitted := false  # the gold square was dragged into place (onto a printed one)
var _fields := {}     # true (across) / false (down) → its number's box
var _down_label: Label
var _stretch_note: Label

func _to_grid() -> void:
	var cs := _corners()
	if cs.size() != 4 or not MP.is_convex(cs):
		return
	_clear("Fit the grid", _show_straighten)
	_body.add_child(_note("Straightening…"))
	var asp := MP.guess_aspect(cs)
	_straight = await _render_straight(cs, asp)
	if _straight == null or not is_inside_tree():
		return
	_map_tex = ImageTexture.create_from_image(_straight)
	_flat = MP.is_flat(cs, Vector2(_photo.get_size()))
	if _sq.is_empty():
		_sq = MP.default_grid(asp)
		if _flat:  # the gold square and the figures beside it start in the middle, to be seen
			_sq.x = roundf(0.45 / _sq.w) * _sq.w
			_sq.y = roundf(0.45 / _sq.h) * _sq.h
	elif _flat and _square:
		_sq = MP.square_grid(_sq, MP.grid_counts(_sq).x, true, asp)
	if _agent_grid != Vector2i.ZERO and not _agent_grid_used:
		_agent_grid_used = true
		_sq = MP.grid_with_count(MP.grid_with_count(_sq, _agent_grid.x, true), _agent_grid.y, false)
		_counted()
	_clean_for = ""
	_show_grid()

func _show_grid() -> void:
	_clear("Fit the grid", _show_straighten)
	_map_view = Control.new()
	_map_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_map_view.custom_minimum_size = Vector2(0, 240 * K.S)
	_map_view.mouse_filter = Control.MOUSE_FILTER_STOP
	# Only the current one draws: a step built again (DM agrees) makes a new one while the old one is
	# still there until the frame ends, and its last draw went onto the new one (the laptop's log,
	# 2026-12-21 14:52: 73 "Drawing is only allowed inside this node's _draw()" errors).
	var view := _map_view
	view.draw.connect(func(): if view == _map_view: _draw_map())
	_map_view.gui_input.connect(_map_input)
	# A phone on its side: the map beside the rest, or the numbers and Save were under the screen's edge.
	var to: Container = _body
	var save_in: Container = _body  # Save stays in sight when the rest scrolls
	_beside = _short()
	if _beside:
		var both := K.HB(14)
		both.size_flags_vertical = Control.SIZE_EXPAND_FILL
		_body.add_child(both)
		_map_view.custom_minimum_size = Vector2.ZERO
		_map_view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		both.add_child(_map_view)
		var sc := ScrollContainer.new()
		sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		sc.custom_minimum_size.x = 310 * K.S
		sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
		save_in = K.VB(8, [sc])
		both.add_child(save_in)
		to = K.VB(10)
		to.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sc.add_child(to)
	else:
		_body.add_child(_map_view)
	var say := "Line the gold square up with one printed square; the grid repeats it."
	if _figures.is_empty():
		say = "Drag the gold square onto one printed square, and its corner knob to the same size."
		if _flat:
			say = "Tap beside a door or a bed: each figure stands on one square. Is a grid printed on the picture? Fit the gold square and its corner knob to one of its squares."
	to.add_child(_note(say))
	to.add_child(_count_row())
	_stretch_note = _note("")
	to.add_child(_stretch_note)
	var asks := _dm_line()
	if asks != null:
		to.add_child(asks)
	to.add_child(MapView.feet_row(t, _feet, func(ft: int): _feet = ft))
	if ask_count.is_valid():
		_count_note = _note("")
		_count_note.visible = false
		to.add_child(_count_note)
	if not _figures.is_empty():
		to.add_child(_figures_card())
	var save := _btn("Save the map", _save_map)
	save_in.add_child(save)
	_update_counts()
	if _erase and _show_after and not _figures.is_empty():
		_make_clean()

var _beside := false  # the grid step laid out for a phone on its side

func _short() -> bool:
	return size.x > size.y and size.y < 520 * K.S

# "Check with your DM": the count the agent made (or the player's), and Confirmed once the DM agrees.
# The DM's own map: nobody to check with, only an agent to ask.
func _dm_line() -> Control:
	if _is_dm():
		if not ask_count.is_valid():
			return null
		var chip_ := _chip("Ask %s to count" % agent_name, false)
		K.on_tap(chip_, _ask_count)
		return K.HB(8, [chip_, K.spacer()])
	var n := MP.grid_counts(_sq)
	var said := ("%s %s %d × %d squares. " % [agent_name, "guessed about" if _grid_guess else "counted", _agent_grid.x, _agent_grid.y]) if _agent_grid != Vector2i.ZERO and n == _agent_grid else ""
	var words := K.L(said + ("Checked with your DM." if _grid_checked else "Check the count with your DM."), t.fb, 13, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})
	var kids := []
	if ask_count.is_valid() and not _grid_checked:
		var ask := _chip("Ask %s to count" % agent_name, false)
		K.on_tap(ask, _ask_count)
		kids.append(K.center_v(ask))
	var chip := _chip("Confirmed" if _grid_checked else "DM agrees", _grid_checked)
	K.on_tap(chip, func():
		_grid_checked = not _grid_checked
		_show_grid())
	kids.append(K.center_v(chip))
	kids.append(K.expand(K.gap(0)))
	return K.VB(6, [words, K.HB(8, kids)])

func _is_dm() -> bool:
	return str(ch.get("kind", "")) == "dm"

func _chip(text: String, on: bool) -> Control:
	return K.P({"fill": Color(t.accent, 0.85) if on else Color(t.accent, 0.08), "radius": 14, "border": Color(t.accent, 0.7), "bw": 1.0},
		K.L(text, t.fb, 13, t.sheet.fill if on else t.text, HORIZONTAL_ALIGNMENT_CENTER), [10, 5, 10, 5])

var _count_note: Label
var _grid_guess := false

func _ask_count() -> void:
	if _busy or _straight == null:
		return
	_busy = true
	_count_note.visible = true
	_count_note.text = "%s is counting the squares on your computer…" % agent_name
	ask_count.call(_straight, func(text: String, err: String):
		_busy = false
		if not is_inside_tree():
			return
		var said := MP.border_note(text)
		var n := MP.parse_grid(text)
		if err != "" or n == Vector2i.ZERO:
			if is_instance_valid(_count_note):
				_count_note.text = err if err != "" else "%s couldn't count them%s Set the count with your DM." % [agent_name, (": " + said) if said != "" else "."]
			return
		_agent_grid = n
		_grid_guess = MP.grid_is_guess(text)
		_sq = MP.grid_from_count(_sq, n, MP.parse_first(text))
		_counted()
		_clean_for = ""
		_show_grid()
		if said != "" and is_instance_valid(_count_note):
			_count_note.visible = true
			_count_note.text = "%s: %s" % [agent_name, said])

# Option A: what the agent found, as the tokens they'll be, with Before / After to check the erasing.
func _figures_card() -> Control:
	var v := K.VB(6)
	var seg := K.HB(0)
	if _erase:
		for after in [false, true]:
			var on: bool = _show_after == after
			var b := K.P({"fill": Color(t.accent, 0.2) if on else Color(0, 0, 0, 0), "radius": 10}, K.L("After" if after else "Before", t.fb, 13, t.accent if on else t.text2), [10, 3, 10, 3])
			K.on_tap(b, func():
				_show_after = after
				if after:
					_make_clean()
				_show_grid())
			seg.add_child(b)
	v.add_child(K.HB(8, [K.expand(K.L("%s found %d figure%s" % [agent_name, _figures.size(), "" if _figures.size() == 1 else "s"], t.fb, 15, t.text)), K.center_v(seg)]))
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", int(6 * K.S))
	flow.add_theme_constant_override("v_separation", int(4 * K.S))
	for tk in MP.figure_tokens(_figs_on_map(), _sq):
		var col := Color(str(tk.color))
		var dot := K.drawn(Vector2(12, 12), func(c: Control): c.draw_circle(c.size / 2, c.size.x / 2, col))
		flow.add_child(K.P({"fill": Color(t.text2, 0.08), "radius": 10}, K.HB(5, [K.center_v(dot), K.L(str(tk.name), t.fb, 12, t.text)]), [8, 3, 8, 3]))
	v.add_child(flow)
	var sw := K.drawn(Vector2(40, 22), func(c: Control):
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(t.accent, 0.8) if _erase else Color(t.text2, 0.3)
		sb.set_corner_radius_all(int(11 * K.S))
		c.draw_style_box(sb, Rect2(Vector2.ZERO, c.size))
		c.draw_circle(Vector2(c.size.x - c.size.y / 2 if _erase else c.size.y / 2, c.size.y / 2), c.size.y / 2 - 3 * K.S, Color.WHITE))
	var row := K.HB(8, [K.center_v(sw), K.expand(K.L("Erase them from the map and make them tokens" if _erase else "Kept in the picture, no tokens", t.fb, 13, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))])
	K.on_tap(row, func():
		_erase = not _erase
		_show_grid())
	v.add_child(row)
	return K.P({"fill": Color(t.accent, 0.06), "radius": 12, "border": Color(t.accent, 0.3), "bw": 1.0}, v, [10, 8, 10, 8])

func _figs_on_map() -> Array:
	var cs := _corners()
	return _figures.map(func(f): return MP.figure_on_map(f, cs, _sq))

# The erased map for the grid as it is now (the patches move by whole squares), on a thread.
func _make_clean() -> void:
	var key := str(_sq)
	if _clean_for == key or _straight == null:
		return
	_clean_for = key
	var src: Image = _straight
	var figs := _figs_on_map()
	var sq: Dictionary = _sq.duplicate()
	var th := Thread.new()
	_cleaning += 1
	th.start(func(): return MP.erase_figures(src, figs, sq))
	while th.is_alive():
		await get_tree().process_frame
	var img: Image = th.wait_to_finish()
	_cleaning -= 1
	if _clean_for != key or not is_inside_tree():
		return
	_clean = img
	_clean_tex = ImageTexture.create_from_image(img)
	if is_instance_valid(_map_view):
		_map_view.queue_redraw()

# How many squares (the user's pick A, 2026-12-21, mockups/shots/app/grid-fit-options.jpg: "it should be
# an option for manually changing the numbers, but you can have the numbers go to a logical default …
# based off of aspect ratio"). A flat picture: one number, the other follows ("Square: on"), or both
# by hand. A photo taken at an angle: both by hand, its shape is only a guess.
func _count_row() -> Control:
	_fields = {}
	_down_label = null
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", int(14 * K.S))
	flow.add_theme_constant_override("v_separation", int(8 * K.S))
	var one := _flat and _square
	var kids := [_stepper("Squares across" if one else "across", true)]
	if one:
		_down_label = K.L("", t.fb, 15, t.text2)
		kids.append(_down_label)
	else:
		kids.append(_stepper("down", false))
	if _flat:
		var chip := _chip("Square: on" if _square else "Square: off", _square)
		chip.name = "SquareChip"
		K.on_tap(chip, func():
			_square = not _square
			if _square:
				_sq = MP.square_grid(_sq, MP.grid_counts(_sq).x, true, _aspect())
			_show_grid())
		kids.append(chip)
	for k in kids:
		k.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		flow.add_child(k)
	return flow

func _aspect() -> float:
	return _straight.get_width() / float(maxi(1, _straight.get_height()))

# − [43] +: tapped, held to run, or typed.
func _stepper(label: String, across: bool) -> Control:
	var field := K.field(LineEdit.new(), t, 17, 7)
	field.name = "CountAcross" if across else "CountDown"
	field.custom_minimum_size.x = 58 * K.S
	field.alignment = HORIZONTAL_ALIGNMENT_CENTER
	field.max_length = 3
	field.select_all_on_focus = true
	field.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_NUMBER
	field.text_changed.connect(func(x: String):
		if x.is_valid_int() and int(x) >= 2 and int(x) <= MOST:
			_set_count(across, int(x)))
	field.text_submitted.connect(func(_x): field.release_focus())
	field.focus_exited.connect(_update_counts)  # half a number typed: back to the count as it is
	_fields[across] = field
	var row := K.HB(8, [K.center_v(K.L(label, t.fb, 15, t.text))])
	for d in [-1, 1]:
		var b := K.P({"radius": 18, "border": Color(t.accent, 0.7), "bw": 1.2}, K.L("−" if d < 0 else "+", t.fb, 20, t.accent, HORIZONTAL_ALIGNMENT_CENTER), [14, 2, 14, 2])
		b.name = "%s%s" % ["Less" if d < 0 else "More", "Across" if across else "Down"]
		K.on_tap(b, _step.bind(across, d))
		_run_held(b, _step.bind(across, d))
		row.add_child(K.center_v(b))
		if d < 0:
			row.add_child(K.center_v(field))
	return row

const MOST := 200  # squares a side

# Held down, it goes on by itself, about ten a second, until let go.
func _run_held(c: Control, fn: Callable) -> void:
	var tm := Timer.new()
	c.add_child(tm)
	tm.timeout.connect(func():
		K._last_hold_ms = Time.get_ticks_msec()  # so letting go isn't one tap more
		tm.start(0.09)
		fn.call())
	c.gui_input.connect(func(ev: InputEvent):
		if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT:
			if ev.pressed:
				tm.start(0.45)
			else:
				tm.stop())

func _step(across: bool, d: int) -> void:
	for f in _fields.values():
		if f.has_focus():
			f.release_focus()
	var n := MP.grid_counts(_sq)
	_set_count(across, (n.x if across else n.y) + d)

func _set_count(across: bool, n: int) -> void:
	n = clampi(n, 1, MOST)
	var was := MP.grid_home(_sq)
	_sq = MP.square_grid(_sq, n, across, _aspect()) if _flat and _square else MP.grid_with_count(_sq, n, across)
	# Fitted by hand onto a printed square, the gold square stays there; else the map's first square
	# stays in its corner, and the gold one goes to the square nearest where it was.
	if _flat and not _fitted:
		_sq.x = was.x + roundf((_sq.x - was.x) / _sq.w) * _sq.w
		_sq.y = was.y + roundf((_sq.y - was.y) / _sq.h) * _sq.h
	_update_counts()

# An agent's count is kept as counted: the two go together only if that leaves the squares square.
func _counted() -> void:
	_square = absf(MP.stretch(_sq, _aspect()) - 1.0) < 0.005

func _update_counts() -> void:
	var n := MP.grid_counts(_sq)
	for across in _fields:
		var f: LineEdit = _fields[across]
		if is_instance_valid(f) and not f.has_focus():
			f.text = str(n.x if across else n.y)
	if is_instance_valid(_down_label):
		_down_label.text = "× %d down" % n.y
	if is_instance_valid(_stretch_note):
		var by := MP.stretch(_sq, _aspect())
		_stretch_note.visible = _flat and absf(by - 1.0) > 0.02
		_stretch_note.text = "These squares aren't square on your picture, so the whole map will be saved %d%% %s." % [roundi(absf(by - 1.0) * 100.0), "taller" if by > 1.0 else "flatter"]
	if is_instance_valid(_map_view):
		_map_view.queue_redraw()
	_refresh_clean()

# The grid moved: the erased map again, once the player lets go.
func _refresh_clean() -> void:
	if _erase and _show_after and not _figures.is_empty() and _gdrag == "":
		_make_clean()

func _map_rect() -> Rect2:
	var ms := Vector2(_straight.get_size())
	var k := minf(_map_view.size.x / ms.x, _map_view.size.y / ms.y)
	var sz := ms * k
	return Rect2((_map_view.size - sz) / 2, sz)

func _draw_map() -> void:
	if _map_tex == null:
		return
	var r := _map_rect()
	var after := _erase and _show_after and not _figures.is_empty()
	_map_view.draw_texture_rect(_clean_tex if after and _clean_tex != null and _clean_for == str(_sq) else _map_tex, r, false)
	var w: float = _sq.w * r.size.x
	var h: float = _sq.h * r.size.y
	if w < 2 or h < 2:
		return
	var x0: float = r.position.x + fposmod(_sq.x * r.size.x, w)
	var y0: float = r.position.y + fposmod(_sq.y * r.size.y, h)
	var lc := Color(1, 1, 1, 0.35)
	var x := x0
	while x < r.end.x:
		_map_view.draw_line(Vector2(x, r.position.y), Vector2(x, r.end.y), lc, 1.0)
		x += w
	var y := y0
	while y < r.end.y:
		_map_view.draw_line(Vector2(r.position.x, y), Vector2(r.end.x, y), lc, 1.0)
		y += h
	var sr := Rect2(r.position + Vector2(_sq.x * r.size.x, _sq.y * r.size.y), Vector2(w, h))
	_map_view.draw_rect(sr, t.accent, false, 2.5 * K.S)
	_map_view.draw_circle(sr.end, 8 * K.S, t.accent)
	_map_view.draw_circle(sr.end, 3 * K.S, t.sheet.fill)
	# On a flat picture three figures stand beside the gold square, to judge how big a square is.
	if _flat and _figures.is_empty():
		var side := Vector2(-1.0 if _sq.x + _sq.w * 4.0 > 1.0 else 1.0, -1.0 if _sq.y + _sq.h * 2.0 > 1.0 else 1.0)
		for f in [[Vector2(2, 0), "#c2504d"], [Vector2(3, 0), "#4a7fc1"], [Vector2(2, 1), "#5d9a55"]]:
			var c: Vector2 = sr.position + (f[0] * side + Vector2(0.5, 0.5)) * Vector2(w, h)
			var rad := minf(w, h) * 0.42
			_map_view.draw_circle(c, rad, Color(f[1]))
			_map_view.draw_arc(c, rad, 0, TAU, 24, Color.WHITE, clampf(rad * 0.2, 1.0, 2.0 * K.S), true)
	# The tokens the figures become, on their squares.
	if after:
		for tk in MP.figure_tokens(_figs_on_map(), _sq):
			var c := r.position + (Vector2(_sq.x, _sq.y) + (Vector2(tk.c, tk.r) + Vector2(0.5, 0.5)) * Vector2(_sq.w, _sq.h)) * r.size
			var rad := maxf(4 * K.S, minf(w, h) * 0.42)
			_map_view.draw_circle(c, rad, Color(str(tk.color)))
			_map_view.draw_arc(c, rad, 0, TAU, 24, Color.WHITE, 1.5 * K.S, true)

func _map_input(ev: InputEvent) -> void:
	if _map_tex == null:
		return
	var r := _map_rect()
	if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT:
		if ev.pressed:
			var sr := Rect2(r.position + Vector2(_sq.x * r.size.x, _sq.y * r.size.y), Vector2(_sq.w * r.size.x, _sq.h * r.size.y))
			if ev.position.distance_to(sr.end) < 26 * K.S:
				_gdrag = "size"
			elif sr.grow(14 * K.S).has_point(ev.position):
				_gdrag = "move"
				set_meta("gm", ev.position - sr.position)
			elif _flat:
				# On a flat picture a tap elsewhere brings the figures there and leaves the grid as it is.
				var at: Vector2 = (ev.position - r.position) / r.size
				_sq.x += floorf((at.x - _sq.x) / _sq.w) * _sq.w
				_sq.y += floorf((at.y - _sq.y) / _sq.h) * _sq.h
				_map_view.queue_redraw()
			else:
				# A tap elsewhere moves the square there (it's small on a phone).
				_gdrag = "move"
				set_meta("gm", Vector2(_sq.w * r.size.x, _sq.h * r.size.y) / 2)
				_move_square(ev.position, r)
		else:
			_gdrag = ""
			_refresh_clean()
		_map_view.accept_event()
	elif ev is InputEventMouseMotion and _gdrag != "":
		_fitted = true
		if _gdrag == "move":
			_move_square(ev.position, r)
		else:
			var tl := r.position + Vector2(_sq.x * r.size.x, _sq.y * r.size.y)
			var d: Vector2 = (ev.position - tl).max(Vector2(4, 4) * K.S)
			if _flat and _square:
				d = Vector2.ONE * maxf(d.x, d.y)
			_sq.w = d.x / r.size.x
			_sq.h = d.y / r.size.y
			_update_counts()
		_map_view.queue_redraw()
		_map_view.accept_event()

func _move_square(p: Vector2, r: Rect2) -> void:
	var tl: Vector2 = p - get_meta("gm", Vector2.ZERO)
	_sq.x = clampf((tl.x - r.position.x) / r.size.x, -_sq.w, 1.0)
	_sq.y = clampf((tl.y - r.position.y) / r.size.y, -_sq.h, 1.0)
	_map_view.queue_redraw()

# ---------- 5. save ----------

func _save_map() -> void:
	if _straight == null:
		return
	_sq = MP.grid_home(_sq)
	_clear("Saving the map", func(): pass)
	_body.add_child(_note("Saving…"))
	# The figures erased (when chosen), then squares made square: the height stretched to match.
	var tokens := []
	var img: Image = _straight.duplicate()
	if _erase and not _figures.is_empty():
		_make_clean()
		var waited := 0
		while (_cleaning > 0 or _clean_for != str(_sq) or _clean == null) and waited < 1800:
			waited += 1
			await get_tree().process_frame
			if _cleaning == 0 and _clean_for != str(_sq):
				_make_clean()
		if _clean != null and _clean_for == str(_sq):
			img = _clean.duplicate()
		tokens = MP.figure_tokens(_figs_on_map(), _sq)
	var wpx: float = _sq.w * img.get_width()
	var hpx: float = _sq.h * img.get_height()
	if wpx > 1 and hpx > 1 and absf(wpx / hpx - 1.0) > 0.01:
		img.resize(img.get_width(), maxi(1, int(img.get_height() * wpx / hpx)), Image.INTERPOLATE_LANCZOS)
	var photo := _photo_path
	if photo == "" or not photo.begins_with(MP.maps_dir()):
		# A photo from the camera roll stays where it is; a failed save of our own is retried here.
		if photo == "":
			photo = await _save_jpg(_photo, "")
	var map_path := await _save_jpg(img, " map")
	if map_path == "":
		_clear("Saving the map", _show_grid)
		_body.add_child(_note("Couldn't save the map in Documents/CharacterCompanion/Maps. Is the phone's storage full?"))
		return
	var rec := MP.add_map(ch, photo, map_path, _corners(), Vector2(_photo.get_size()), _sq)
	rec.grid["checked"] = _grid_checked or _is_dm()
	rec.grid["feet"] = _feet
	if not tokens.is_empty():
		rec["tokens"] = tokens
	saved.emit(rec)
	queue_free()
