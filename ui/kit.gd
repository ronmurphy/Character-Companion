# UI building blocks shared by every screen, ported from mockups/godot/render.gd.
# Everything is built in code: StyleBoxFlat for shadows, one panel shader for fills,
# grain, bevels, borders and stitches; labels with free OFL fonts (app/fonts).
# Sizes are in dp. S is 1 in the app (the window's stretch does the scaling) and 2 when a
# test script renders pictures at phone resolution.
extends RefCounted

static var S := 1.0
static var _shader: Shader
static var _fonts := {}
static var _bases := {}
static var rng := RandomNumberGenerator.new()

# ---------- fonts and labels ----------

static func tag(s: String) -> int:
	return TextServerManager.get_primary_interface().name_to_tag(s)

# A font at a weight. `nums` turns on tabular lining figures (for numbers only: on
# headings it makes letter spacing uneven).
static func font(name: String, wght := 400, nums := false) -> Font:
	var key := "%s:%d:%s" % [name, wght, nums]
	if _fonts.has(key):
		return _fonts[key]
	if not _bases.has(name):
		var path := "res://fonts/%s.ttf" % name
		var base: Font = load(path) if ResourceLoader.exists(path) else null
		if base == null:  # not imported yet (a fresh checkout run from the command line)
			var ff := FontFile.new()
			ff.load_dynamic_font(ProjectSettings.globalize_path(path))
			base = ff
		_bases[name] = base
	var fv := FontVariation.new()
	fv.base_font = _bases[name]
	fv.variation_opentype = {tag("wght"): wght}
	if nums:
		fv.opentype_features = {tag("tnum"): 1, tag("lnum"): 1}
	_fonts[key] = fv
	return fv

static func L(text: String, f: Font, size: float, col: Color, align := HORIZONTAL_ALIGNMENT_LEFT, extra := {}) -> Label:
	var l := Label.new()
	l.text = text
	var ls := LabelSettings.new()
	ls.font = f
	ls.font_size = int(size * S)
	ls.font_color = col
	if extra.has("shadow"):
		ls.shadow_color = extra.shadow
		ls.shadow_size = int(2 * S)
		ls.shadow_offset = Vector2(0, 1.5 * S)
	if extra.has("spacing"):
		ls.line_spacing = extra.spacing * S
	l.label_settings = ls
	l.horizontal_alignment = align
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_PASS
	if extra.has("wrap"):
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if extra.has("clip"):
		l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		l.clip_text = true
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l

# A button's words as wide as they are, or wrapped at `most`: "Protection from Evil and Good, level 1" leaves
# room for the row beside it.
static func wrap_at(l: Label, most: float) -> Label:
	var w := 0.0
	for line in l.text.split("\n"):
		w = maxf(w, l.label_settings.font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, l.label_settings.font_size).x)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = minf(ceilf(w) + 2.0, most * S)
	return l

# ---------- panels ----------

static func mat(p: Dictionary) -> ShaderMaterial:
	if _shader == null:
		_shader = load("res://ui/panel.gdshader")
	var m := ShaderMaterial.new()
	m.shader = _shader
	m.set_shader_parameter("px", S)
	m.set_shader_parameter("radius", p.get("radius", 0.0) * S)
	var fill: Color = p.get("fill", Color(0, 0, 0, 0))
	m.set_shader_parameter("fill", fill)
	m.set_shader_parameter("fill2", p.get("fill2", fill))
	m.set_shader_parameter("border", p.get("border", Color(0, 0, 0, 0)))
	m.set_shader_parameter("bw", p.get("bw", 0.0) * S)
	m.set_shader_parameter("bevel", p.get("bevel", 0.0) * S)
	m.set_shader_parameter("bevel_k", p.get("bevel_k", 0.0))
	m.set_shader_parameter("noise_amt", p.get("noise", 0.0))
	m.set_shader_parameter("grain", p.get("grain", 0))
	m.set_shader_parameter("stitch", p.get("stitch", Color(0, 0, 0, 0)))
	m.set_shader_parameter("stitch_inset", p.get("stitch_inset", 6.0) * S)
	m.set_shader_parameter("dash", p.get("dash", 7.0) * S)
	m.set_shader_parameter("top_hi", p.get("top_hi", Color(0, 0, 0, 0)))
	m.set_shader_parameter("seed", rng.randf() * 100.0)
	m.set_shader_parameter("fill_frac", p.get("fill_frac", 1.0))
	m.set_shader_parameter("frac_col", p.get("frac_col", Color(0, 0, 0, 0)))
	return m

static func shader_rect(p: Dictionary) -> ColorRect:
	var cr := ColorRect.new()
	cr.material = mat(p)
	cr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cr.resized.connect(func(): cr.material.set_shader_parameter("size", cr.size))
	return cr

# A panel: shadow (StyleBoxFlat) + shader fill + padded content.
static func P(p: Dictionary, content: Control = null, pad = 10.0) -> PanelContainer:
	var pc := PanelContainer.new()
	pc.mouse_filter = Control.MOUSE_FILTER_PASS
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0, 0, 0, 0)
	sb.draw_center = false
	sb.set_corner_radius_all(int(p.get("radius", 0.0) * S))
	if p.get("shadow", false):
		sb.shadow_color = Color(0, 0, 0, p.get("shadow_a", 0.45))
		sb.shadow_size = int(p.get("shadow_size", 7.0) * S)
		sb.shadow_offset = Vector2(0, 3 * S)
	pc.add_theme_stylebox_override("panel", sb)
	pc.add_child(shader_rect(p))
	var m := MarginContainer.new()
	m.mouse_filter = Control.MOUSE_FILTER_PASS
	var pads: Array = pad if pad is Array else [pad, pad, pad, pad]
	m.add_theme_constant_override("margin_left", int(pads[0] * S))
	m.add_theme_constant_override("margin_top", int(pads[1] * S))
	m.add_theme_constant_override("margin_right", int(pads[2] * S))
	m.add_theme_constant_override("margin_bottom", int(pads[3] * S))
	pc.add_child(m)
	if content:
		m.add_child(content)
	pc.set_meta("inner", m)
	return pc

# ---------- layout ----------

static func VB(sep := 0.0, kids := []) -> VBoxContainer:
	var b := VBoxContainer.new()
	b.mouse_filter = Control.MOUSE_FILTER_PASS
	b.add_theme_constant_override("separation", int(sep * S))
	for k in kids:
		b.add_child(k)
	return b

static func HB(sep := 0.0, kids := []) -> HBoxContainer:
	var b := HBoxContainer.new()
	b.mouse_filter = Control.MOUSE_FILTER_PASS
	b.add_theme_constant_override("separation", int(sep * S))
	for k in kids:
		b.add_child(k)
	return b

# A row that wraps: buttons, chips. v: between its lines (as h when it isn't given).
static func flow(h := 6.0, v := -1.0) -> HFlowContainer:
	var b := HFlowContainer.new()
	b.add_theme_constant_override("h_separation", int(h * S))
	b.add_theme_constant_override("v_separation", int((v if v >= 0.0 else h) * S))
	return b

static func gap(h: float, w := 0.0) -> Control:
	var c := Control.new()
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.custom_minimum_size = Vector2(w, h) * S
	return c

static func spacer() -> Control:
	var c := Control.new()
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.size_flags_vertical = Control.SIZE_EXPAND_FILL
	return c

static func expand(c: Control, v := false) -> Control:
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if v:
		c.size_flags_vertical = Control.SIZE_EXPAND_FILL
	return c

static func center(c: Control) -> Control:
	c.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	return c

static func center_v(c: Control) -> Control:
	c.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return c

# What a step of the intro tour lights (ui/tour.gd), found again on every frame: screens rebuild.
static func tour(c: Control, mark: String) -> Control:
	c.set_meta("tour", mark)
	c.add_to_group("cc_tour")
	return c

static func full(c: Control) -> Control:
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return c

# How much of the top of the app's window a phone's status bar (or camera hole) covers, in the
# viewport's units: 0 when the window starts below it (the user's phone), and on a computer.
static var top_bar := 0.0  # the "Update needed" bar's height (ui/update_bar.gd), 0 when there's none

# The window's size under that bar: for what stands in the app's own screen (main.gd moves it down), by its own top.
static func room(c: CanvasItem) -> Vector2:
	return c.get_viewport_rect().size - Vector2(0, top_bar)

# The top of the window that's free, for what stands over the whole window (a pop-up on the tree's root).
static func top_room(vp: Viewport) -> float:
	return maxf(safe_top(vp), top_bar)

# For the middle of a pop-up over the whole window: all of it under that bar, also one that comes or goes while the
# pop-up is open (ui/update_bar.gd _room). Its height: room().
static func full_room(c: Control) -> Control:
	full(c)
	c.offset_top = top_bar
	c.add_to_group("cc_under_bar")
	return c

static func safe_top(vp: Viewport) -> float:
	if not OS.has_feature("mobile") or vp == null:
		return 0.0
	var win := DisplayServer.window_get_size()
	var safe := DisplayServer.get_display_safe_area()
	if win.y <= 0:
		return 0.0
	var px := float(safe.position.y - DisplayServer.window_get_position().y)
	return maxf(0.0, px * vp.get_visible_rect().size.y / float(win.y))

# How much of the bottom of the app's window the on-screen keyboard covers, in the viewport's units; 0
# while it's down, and on a computer. Only for a text box of ours: coming back from another app with its
# keyboard up, Godot 4.8 keeps that keyboard's height until ours next moves, and every pop-up stood half
# a screen up (the user's phone, 2026-12-22: "the screen in phone mode starts off at half height").
static var keyboard_fake := -1.0  # tests: a pretend height, in the viewport's units
static var _typed_at := -1000  # when a text box last had the keyboard (ticks ms)
const KEYBOARD_SLIDE := 400  # ms: a box just left, and the keyboard is on its way down

static func keyboard(c: CanvasItem) -> float:
	if c == null or not c.is_inside_tree():
		return 0.0
	var f := c.get_viewport().gui_get_focus_owner()
	if f is LineEdit or f is TextEdit:
		_typed_at = Time.get_ticks_msec()
	elif Time.get_ticks_msec() - _typed_at > KEYBOARD_SLIDE:
		return 0.0
	if keyboard_fake >= 0.0:
		return keyboard_fake
	var px := DisplayServer.virtual_keyboard_get_height() if DisplayServer.has_feature(DisplayServer.FEATURE_VIRTUAL_KEYBOARD) else 0
	return px * c.get_viewport_rect().size.y / maxf(1.0, DisplayServer.window_get_size().y)

static func line(col: Color, h := 1.0) -> Control:
	var r := ColorRect.new()
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.color = col
	r.custom_minimum_size = Vector2(0, h * S)
	return r

static func drawn(minsize: Vector2, fn: Callable) -> Control:
	var c := Control.new()
	c.custom_minimum_size = minsize * S
	c.mouse_filter = Control.MOUSE_FILTER_PASS
	c.draw.connect(func(): fn.call(c))
	return c

# A thin scrollbar in the theme's colour (the default one is wide and grey).
static func slim_scrollbar(sc: ScrollContainer, t: Dictionary) -> void:
	var bar := sc.get_v_scroll_bar()
	var grab := StyleBoxFlat.new()
	grab.bg_color = Color(t.accent, 0.35)
	grab.set_corner_radius_all(int(2 * S))
	grab.content_margin_left = 2 * S
	grab.content_margin_right = 2 * S
	var none := StyleBoxEmpty.new()
	none.content_margin_left = 2 * S
	none.content_margin_right = 2 * S
	for st in ["grabber", "grabber_highlight", "grabber_pressed"]:
		bar.add_theme_stylebox_override(st, grab)
	bar.add_theme_stylebox_override("scroll", none)
	bar.add_theme_stylebox_override("scroll_focus", none)
	bar.custom_minimum_size.x = 4 * S

# ---------- taps ----------

# Calls `fn` on a tap (press and release without moving far), so a drag still scrolls
# the ScrollContainer underneath.
static func on_tap(c: Control, fn: Callable) -> Control:
	c.mouse_filter = Control.MOUSE_FILTER_PASS
	c.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	c.gui_input.connect(func(ev: InputEvent):
		if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT:
			if ev.pressed:
				c.set_meta("down_at", ev.global_position)
				c.set_meta("down_ms", Time.get_ticks_msec())
			elif c.has_meta("down_at") and ev.global_position.distance_to(c.get_meta("down_at")) < 12 * S:
				c.remove_meta("down_at")
				# A long press during this touch (on this control or one around it) isn't a tap.
				if _last_hold_ms < int(c.get_meta("down_ms", 0)):
					fn.call())
	return c

static var _last_hold_ms := -1  # when the last long press fired (ticks ms)

# Calls `fn` when the control is held down for half a second without moving (a long press),
# or right-clicked with a mouse (laptops and Chromebooks).
static func on_hold(c: Control, fn: Callable) -> Control:
	c.mouse_filter = Control.MOUSE_FILTER_PASS
	var timer := Timer.new()
	timer.one_shot = true
	timer.wait_time = 0.5
	c.add_child(timer)
	timer.timeout.connect(func():
		_last_hold_ms = Time.get_ticks_msec()
		fn.call())
	c.gui_input.connect(func(ev: InputEvent):
		if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_RIGHT and ev.pressed:
			_last_hold_ms = Time.get_ticks_msec()
			c.accept_event()
			fn.call()
			return
		if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT:
			if ev.pressed:
				c.set_meta("hold_at", ev.global_position)
				timer.start()
			else:
				timer.stop()
		elif ev is InputEventMouseMotion and not timer.is_stopped() and c.has_meta("hold_at"):
			if ev.global_position.distance_to(c.get_meta("hold_at")) > 12 * S:
				timer.stop())
	return c

# ---------- a card dragged by its top, kept where it was put ----------
# The user, 2026-12-10: the target picker "needs to be able to be dragged and then remember where it
# was put at". The handle is the card's top (its grip and title): its rows stay taps and its list
# still scrolls. Kept on this device (user://app.cfg [places] key): across, the share of the room
# left beside it; down, its top as a share of the screen's height, so it stays put through a turn
# of the tablet and a longer list doesn't move its top.

const PLACES := "user://app.cfg"

# The short bar at the top of a card that drags.
static func grip(t: Dictionary) -> Control:
	var g := drawn(Vector2(40, 10), func(c: Control):
		var w := 34 * S
		var y := 4 * S
		var col := Color(t.text2, 0.55)
		c.draw_rect(Rect2(Vector2((c.size.x - w) / 2.0, y - 2 * S), Vector2(w, 4 * S)), col)
		c.draw_circle(Vector2((c.size.x - w) / 2.0, y), 2 * S, col)  # round ends
		c.draw_circle(Vector2((c.size.x + w) / 2.0, y), 2 * S, col))
	g.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return g

static func drag_keep(card: Control, handle: Control, key: String) -> void:
	handle.mouse_filter = Control.MOUSE_FILTER_STOP
	handle.mouse_default_cursor_shape = Control.CURSOR_MOVE
	var st := {"down": Vector2.INF, "grab": Vector2.ZERO, "drag": false}
	handle.gui_input.connect(func(ev: InputEvent):
		if not is_instance_valid(card):
			return
		if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT:
			handle.accept_event()
			if ev.pressed:
				st.down = ev.global_position
				st.grab = ev.global_position - card.global_position
				st.drag = false
				return
			if st.drag:
				var vs := card.get_viewport_rect().size
				var cs := card.size
				var cf := ConfigFile.new()
				cf.load(PLACES)
				cf.set_value("places", key, [snappedf(card.global_position.x / maxf(1.0, vs.x - cs.x), 0.001), snappedf(card.global_position.y / maxf(1.0, vs.y), 0.001)])
				cf.save(PLACES)
			st.down = Vector2.INF
			st.drag = false
		elif ev is InputEventMouseMotion and st.down != Vector2.INF:
			handle.accept_event()
			if not st.drag and ev.global_position.distance_to(st.down) >= 8 * S:
				st.drag = true
			if st.drag:
				var vs := card.get_viewport_rect().size
				card.global_position = (ev.global_position - st.grab).clamp(Vector2(0, top_bar), (vs - card.size).max(Vector2(0, top_bar))))  # (its handle never under the bar)

# A picker card's width: 380 at most; on a phone held upright, four fifths of the screen (290 at
# least), so there's room to drag it aside (the user, 2026-12-10).
static func pick_width(vs: Vector2) -> float:
	var w := minf(380 * S, vs.x - 24 * S)
	if vs.x < vs.y and vs.x < 600 * S:
		w = minf(w, maxf(290 * S, vs.x * 0.8))
	return w

# Where a card of this size was last put on this screen (on it whole), or Vector2.INF.
static func kept_place(key: String, cs: Vector2, vs: Vector2) -> Vector2:
	var cf := ConfigFile.new()
	cf.load(PLACES)
	var k = cf.get_value("places", key) if cf.has_section_key("places", key) else null
	if not (k is Array) or (k as Array).size() != 2:
		return Vector2.INF
	var at := Vector2(clampf(float(k[0]), 0.0, 1.0) * maxf(0.0, vs.x - cs.x), clampf(float(k[1]), 0.0, 1.0) * vs.y)
	return at.clamp(Vector2(0, 8 * S + top_bar).min(vs), (vs - cs - Vector2(0, 8 * S)).max(Vector2.ZERO))

# A picker's card (ui/target_pick.gd, ui/heal_pick.gd) on a full-screen host: its list `sc` as tall
# as fits, then where the player last dragged it (kept under `key`), else in the middle, below the
# round counter when that's across the top (the user, 2026-12-07: they overlapped).
static func place_card(host: Control, card: Control, sc: Control, list: Control, w: float, key: String) -> void:
	if not is_instance_valid(card) or not host.is_inside_tree():
		return
	var s := host.get_viewport_rect().size
	var top := maxf(12 * S + top_bar, load("res://ui/turn_ui.gd").top_clear(host.get_tree(), Rect2(Vector2((s.x - w) / 2.0, 0), Vector2(w, s.y))) + 10 * S)
	if top > s.y * 0.35:
		top = 12 * S + top_bar  # a phone on its side, the turn order near the middle: over it, or a row was all that showed
	sc.custom_minimum_size.y = 0
	var rest := card.get_combined_minimum_size().y
	sc.custom_minimum_size.y = clampf(list.get_combined_minimum_size().y + 4 * S, 60 * S, maxf(60 * S, minf(s.y * 0.6, s.y - top - 12 * S - rest)))
	card.size = Vector2(w, 0)
	var cs := Vector2(w, card.get_combined_minimum_size().y)
	var kept := kept_place(key, cs, s)
	card.position = kept if kept != Vector2.INF else Vector2((s.x - w) / 2.0, maxf(top, (s.y - cs.y) / 2.0))

# ---------- small drawings ----------

static func pips(total: int, filled: int, on: Color, off: Color, r := 6.0, kind := "circle", gap := 6.0) -> Control:
	var c := drawn(Vector2(total * (r * 2 + gap), r * 2 + 2), _draw_pips.bind(total, filled, on, off, r, kind, gap))
	c.set_meta("pips", kind)  # what it draws, for the checks (one shape per kind: the UI audit's #22)
	c.set_meta("filled", filled)  # how many are full, for the checks (the turn strip's Action dots)
	return c

static func _draw_pips(c: Control, total: int, filled: int, on: Color, off: Color, r: float, kind: String, gap := 6.0) -> void:
	for i in total:
		var ctr := Vector2((i * (r * 2 + gap) + r + 1) * S, (r + 1) * S)
		if kind == "diamond":
			var pts := PackedVector2Array([ctr + Vector2(0, -r * S), ctr + Vector2(r * S, 0), ctr + Vector2(0, r * S), ctr + Vector2(-r * S, 0)])
			if i < filled:
				c.draw_colored_polygon(pts, on)
			else:
				pts.append(pts[0])
				c.draw_polyline(pts, off, 1.5 * S, true)
		elif i < filled:
			c.draw_circle(ctr, r * S, on)
		else:
			c.draw_arc(ctr, (r - 0.75) * S, 0, TAU, 32, off, 1.5 * S, true)

static func bar(frac: float, bgc: Color, fgc: Color, h := 8.0) -> Control:
	var c := drawn(Vector2(0, h), _draw_bar.bind(clampf(frac, 0.0, 1.0), bgc, fgc, h))
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return c

static func _draw_bar(c: Control, frac: float, bgc: Color, fgc: Color, h: float) -> void:
	var a := StyleBoxFlat.new()
	a.bg_color = bgc
	a.set_corner_radius_all(int(h * S / 2))
	c.draw_style_box(a, Rect2(Vector2.ZERO, c.size))
	if frac > 0.0:
		var b := StyleBoxFlat.new()
		b.bg_color = fgc
		b.set_corner_radius_all(int(h * S / 2))
		c.draw_style_box(b, Rect2(Vector2.ZERO, Vector2(maxf(c.size.x * frac, h * S), c.size.y)))

static func corner_dot(col: Color) -> Control:
	var c := Control.new()
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.draw.connect(func(): c.draw_circle(Vector2(c.size.x - 7 * S, 7 * S), 2.2 * S, col))
	return c

# A text box in the theme's own field style (t.field): fill, edge, corners, text and caret (the
# theme audit, 2026-12-08: boxes made since showed Godot's grey, or a home-made style on Vellum).
static func field(le: LineEdit, t: Dictionary, size := 15.0, pad := 12.0) -> LineEdit:
	var f: Dictionary = t.get("field", {"fill": Color(0, 0, 0, 0.3), "border": Color(1, 1, 1, 0.2), "bw": 1.0, "radius": 10})
	var sb := StyleBoxFlat.new()
	sb.bg_color = f.fill
	sb.border_color = f.border
	sb.set_border_width_all(int(maxf(1, float(f.get("bw", 1.0)) * S)))
	sb.set_corner_radius_all(int(float(f.get("radius", 10)) * S))
	sb.set_content_margin_all(pad * S)
	var focus := sb.duplicate()
	focus.border_color = t.accent
	for st in ["normal", "read_only"]:
		le.add_theme_stylebox_override(st, sb)
	le.add_theme_stylebox_override("focus", focus)
	le.add_theme_font_override("font", t.fb)
	le.add_theme_font_size_override("font_size", int(size * S))
	le.add_theme_color_override("font_color", t.text)
	le.add_theme_color_override("font_placeholder_color", Color(t.text2, 0.7))
	le.add_theme_color_override("caret_color", t.accent)
	return le

static func icon(kind: String, col: Color, sz := 18.0) -> Control:
	var c := drawn(Vector2(sz, sz), _draw_icon.bind(kind, col, sz))
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.set_meta("icon", kind)  # the debug log's trail names a tap on it (core/trail.gd: "icon gear")
	return c

static func _draw_icon(c: Control, kind: String, col: Color, sz: float) -> void:
	var s := sz * S
	match kind:
		"heart":
			c.draw_circle(Vector2(s * 0.3, s * 0.35), s * 0.24, col)
			c.draw_circle(Vector2(s * 0.7, s * 0.35), s * 0.24, col)
			c.draw_colored_polygon(PackedVector2Array([Vector2(s * 0.08, s * 0.45), Vector2(s * 0.92, s * 0.45), Vector2(s * 0.5, s * 0.92)]), col)
		"shield":
			c.draw_colored_polygon(PackedVector2Array([Vector2(s * 0.5, s * 0.05), Vector2(s * 0.92, s * 0.2), Vector2(s * 0.85, s * 0.6), Vector2(s * 0.5, s * 0.95), Vector2(s * 0.15, s * 0.6), Vector2(s * 0.08, s * 0.2)]), col)
		"star", "burst":
			var pts := PackedVector2Array()
			var n := 5 if kind == "star" else 8
			for i in n * 2:
				var ang := -PI / 2 + i * PI / n
				var rr := s * (0.48 if i % 2 == 0 else (0.2 if kind == "star" else 0.26))
				pts.append(Vector2(s / 2, s / 2) + Vector2(cos(ang), sin(ang)) * rr)
			c.draw_colored_polygon(pts, col)
		"d20":
			var hx := PackedVector2Array()
			for i in 6:
				var ang := -PI / 2 + i * TAU / 6
				hx.append(Vector2(s / 2, s / 2) + Vector2(cos(ang), sin(ang)) * s * 0.47)
			var closed := hx.duplicate()
			closed.append(hx[0])
			# Big d20s (the icon, the splash) keep the icon's stroke weight, about 1/27 of the size.
			var w := maxf(1.0 * S, s * 0.027)
			c.draw_polyline(closed, col, maxf(1.4 * S, w * 1.4), true)
			var tri := PackedVector2Array([Vector2(s * 0.5, s * 0.22), Vector2(s * 0.8, s * 0.68), Vector2(s * 0.2, s * 0.68), Vector2(s * 0.5, s * 0.22)])
			c.draw_polyline(tri, col, maxf(1.2 * S, w * 1.2), true)
			for i in [0, 2, 4]:
				c.draw_line(hx[i], tri[[0, 1, 2][i / 2]], col, w, true)
		"lock":
			var b := StyleBoxFlat.new()
			b.bg_color = col
			b.set_corner_radius_all(int(2 * S))
			c.draw_style_box(b, Rect2(s * 0.18, s * 0.45, s * 0.64, s * 0.5))
			c.draw_arc(Vector2(s * 0.5, s * 0.45), s * 0.22, PI, TAU, 16, col, 1.6 * S, true)
		"plus":
			c.draw_line(Vector2(s * 0.5, s * 0.15), Vector2(s * 0.5, s * 0.85), col, 2.0 * S, true)
			c.draw_line(Vector2(s * 0.15, s * 0.5), Vector2(s * 0.85, s * 0.5), col, 2.0 * S, true)
		"link":
			c.draw_arc(Vector2(s * 0.35, s * 0.62), s * 0.2, 0, TAU, 24, col, 1.6 * S, true)
			c.draw_arc(Vector2(s * 0.65, s * 0.38), s * 0.2, 0, TAU, 24, col, 1.6 * S, true)
		"file":
			c.draw_polyline(PackedVector2Array([Vector2(s * 0.62, s * 0.08), Vector2(s * 0.2, s * 0.08), Vector2(s * 0.2, s * 0.92), Vector2(s * 0.8, s * 0.92), Vector2(s * 0.8, s * 0.28), Vector2(s * 0.62, s * 0.08), Vector2(s * 0.62, s * 0.28), Vector2(s * 0.8, s * 0.28)]), col, 1.5 * S, true)
		"chevron":
			c.draw_polyline(PackedVector2Array([Vector2(s * 0.35, s * 0.2), Vector2(s * 0.68, s * 0.5), Vector2(s * 0.35, s * 0.8)]), col, 2.0 * S, true)
		"chevron_down":
			c.draw_polyline(PackedVector2Array([Vector2(s * 0.2, s * 0.36), Vector2(s * 0.5, s * 0.68), Vector2(s * 0.8, s * 0.36)]), col, 2.0 * S, true)
		"book":  # an open book: two pages from the spine
			for side in [-1.0, 1.0]:
				var x0: float = s * 0.5
				var x1: float = s * 0.5 + side * s * 0.42
				c.draw_polyline(PackedVector2Array([Vector2(x0, s * 0.3), Vector2(x0 + side * s * 0.14, s * 0.2), Vector2(x1, s * 0.22), Vector2(x1, s * 0.8), Vector2(x0 + side * s * 0.14, s * 0.78), Vector2(x0, s * 0.86)]), col, 1.5 * S, true)
				for k in [0.4, 0.55]:
					c.draw_line(Vector2(x0 + side * s * 0.1, s * k), Vector2(x1 - side * s * 0.08, s * (k - 0.02)), Color(col, 0.6), 1.0 * S, true)
			c.draw_line(Vector2(s * 0.5, s * 0.3), Vector2(s * 0.5, s * 0.86), col, 1.5 * S, true)
		"check":
			c.draw_polyline(PackedVector2Array([Vector2(s * 0.15, s * 0.52), Vector2(s * 0.4, s * 0.78), Vector2(s * 0.88, s * 0.22)]), col, 2.2 * S, true)
		"send":  # a messenger's Send: a paper plane pointing right
			c.draw_colored_polygon(PackedVector2Array([Vector2(s * 0.1, s * 0.12), Vector2(s * 0.92, s * 0.5), Vector2(s * 0.1, s * 0.88), Vector2(s * 0.22, s * 0.56), Vector2(s * 0.58, s * 0.5), Vector2(s * 0.22, s * 0.44)]), col)
		"dot":
			c.draw_circle(Vector2(s / 2, s / 2), s * 0.4, col)
		"dots":  # ••• (more)
			for k in 3:
				c.draw_circle(Vector2(s * (0.18 + 0.32 * k), s / 2), s * 0.11, col)
		"pencil":
			c.draw_line(Vector2(s * 0.25, s * 0.75), Vector2(s * 0.75, s * 0.25), col, 3.0 * S, true)
			c.draw_colored_polygon(PackedVector2Array([Vector2(s * 0.14, s * 0.86), Vector2(s * 0.2, s * 0.64), Vector2(s * 0.36, s * 0.8)]), col)
		"close":
			c.draw_line(Vector2(s * 0.2, s * 0.2), Vector2(s * 0.8, s * 0.8), col, 2.0 * S, true)
			c.draw_line(Vector2(s * 0.8, s * 0.2), Vector2(s * 0.2, s * 0.8), col, 2.0 * S, true)
		"gear":  # eight teeth round a ring
			var ctr := Vector2(s / 2, s / 2)
			for i in 8:
				var ang := i * TAU / 8
				var d := Vector2(cos(ang), sin(ang))
				var tg := Vector2(-d.y, d.x)
				c.draw_colored_polygon(PackedVector2Array([ctr + d * s * 0.3 + tg * s * 0.09, ctr + d * s * 0.48 + tg * s * 0.07, ctr + d * s * 0.48 - tg * s * 0.07, ctr + d * s * 0.3 - tg * s * 0.09]), col)
			c.draw_arc(ctr, s * 0.26, 0, TAU, 32, col, s * 0.12, true)
		"buzz":  # a phone with a shake mark either side (Settings: the buzz, core/buzz.gd)
			c.draw_rect(Rect2(s * 0.34, s * 0.12, s * 0.32, s * 0.76), col, false, 1.5 * S, true)
			c.draw_line(Vector2(s * 0.45, s * 0.78), Vector2(s * 0.55, s * 0.78), col, 1.5 * S, true)
			for side in [-1.0, 1.0]:
				var x: float = s * 0.5 + side * s * 0.3
				c.draw_polyline(PackedVector2Array([Vector2(x, s * 0.3), Vector2(x + side * s * 0.07, s * 0.4), Vector2(x, s * 0.5), Vector2(x + side * s * 0.07, s * 0.6), Vector2(x, s * 0.7)]), col, 1.5 * S, true)
		"sound":  # a speaker with two waves (Settings: the sounds, core/sfx.gd)
			c.draw_colored_polygon(PackedVector2Array([Vector2(s * 0.14, s * 0.38), Vector2(s * 0.3, s * 0.38), Vector2(s * 0.5, s * 0.2), Vector2(s * 0.5, s * 0.8), Vector2(s * 0.3, s * 0.62), Vector2(s * 0.14, s * 0.62)]), col)
			for rr in [0.16, 0.3]:
				c.draw_arc(Vector2(s * 0.5, s * 0.5), s * rr, -0.85, 0.85, 12, col, 1.5 * S, true)
		"refresh":  # a circular arrow, gap at the top, head at the end of the turn
			var ctr := Vector2(s / 2, s / 2)
			var rr := s * 0.3
			var a1 := PI * 1.3
			c.draw_arc(ctr, rr, -PI * 0.3, a1, 24, col, 2.0 * S, true)
			var p := ctr + Vector2(cos(a1), sin(a1)) * rr
			var tg := Vector2(-sin(a1), cos(a1))
			var nm := Vector2(cos(a1), sin(a1))
			c.draw_colored_polygon(PackedVector2Array([p + tg * s * 0.2, p + nm * s * 0.15 - tg * s * 0.04, p - nm * s * 0.15 - tg * s * 0.04]), col)

# The portrait frame: the character's picture when there is one, else their initials.
# style: "ring" (round, the theme's ring) or "square" (rounded square, the theme's ring colour).
# Frame shapes for pictures (the user, 2026-12-05, kept all six): circle, rounded, hex (shown as
# "d20": a d20's outline, with facet lines), shield, octagon or oval. The character's portrait
# and its agent's picture each have their own (display.frame, display.agent_frame).
const FRAMES := ["circle", "rounded", "hex", "shield", "octagon", "oval"]
const FRAME_NAMES := {"circle": "Circle", "rounded": "Rounded", "hex": "d20", "shield": "Shield", "octagon": "Octagon", "oval": "Oval"}

static func frame_points(shape: String, c: Vector2, r: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	match shape:
		"hex", "octagon":
			var n := 6 if shape == "hex" else 8
			for i in n:
				var a := TAU * i / n - PI / 2 + (PI / 8 if n == 8 else 0.0)
				pts.append(c + Vector2(cos(a), sin(a)) * r)
		"shield":
			# flat top with rounded corners, sides down, curving to a point at the bottom
			var k := r * 0.25
			for i in 7:
				var a := PI + PI / 2 * i / 6.0
				pts.append(c + Vector2(-r + k, -r + k) + Vector2(cos(a), sin(a)) * k)
			for i in 7:
				var a := -PI / 2 + PI / 2 * i / 6.0
				pts.append(c + Vector2(r - k, -r + k) + Vector2(cos(a), sin(a)) * k)
			# right side down, then a curve to the point at the bottom, and back up the left
			var side := []
			for i in 13:
				var u := i / 12.0
				var a := Vector2(r, 0.05 * r)
				var ctl := Vector2(r, 0.65 * r)
				var b := Vector2(0, r)
				side.append(a.lerp(ctl, u).lerp(ctl.lerp(b, u), u))
			for q in side:
				pts.append(c + q)
			for i in range(side.size() - 2, -1, -1):
				pts.append(c + Vector2(-side[i].x, side[i].y))
		"oval":
			for i in 48:
				var a := TAU * i / 48
				pts.append(c + Vector2(cos(a) * r * 0.78, sin(a) * r))
		"rounded":
			var k := r * 0.3
			for q in 4:
				var cc := c + Vector2(r - k if q in [0, 3] else -(r - k), r - k if q < 2 else -(r - k))
				for i in 7:
					var a := PI / 2 * q + PI / 2 * i / 6.0
					pts.append(cc + Vector2(cos(a), sin(a)) * k)
		_:
			for i in 48:
				var a := TAU * i / 48
				pts.append(c + Vector2(cos(a), sin(a)) * r)
	return pts

# The frame shapes as a 3-column grid of pictures, the chosen one marked; a tap calls pick(shape).
# pic(shape) makes each picture (the portrait's, the agent's).
static func frame_grid(t: Dictionary, pic: Callable, cur: String, pick: Callable) -> Control:
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", int(10 * S))
	grid.add_theme_constant_override("v_separation", int(10 * S))
	for shape in FRAMES:
		var on: bool = shape == cur
		var cell := P({"fill": Color(t.accent, 0.12 if on else 0.0), "radius": 10, "border": Color(t.accent, 0.5 if on else 0.15), "bw": 1.0},
			VB(4, [center(pic.call(shape)), L(FRAME_NAMES[shape], t.fb, 12, t.text if on else t.text2, HORIZONTAL_ALIGNMENT_CENTER)]), [8, 8, 8, 6])
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		on_tap(cell, pick.bind(shape))
		grid.add_child(cell)
	return grid

static func framed(tex: Texture2D, size_pt: float, shape: String, th: Dictionary) -> Control:
	var border := Color(th.accent, 0.6)
	return drawn(Vector2(size_pt, size_pt), func(c: Control):
		var r := c.size.x / 2.0
		var mid := c.size / 2.0
		var pts := frame_points(shape, mid, r - 1.0 * S)
		var uvs := PackedVector2Array()
		for q in pts:
			uvs.append(Vector2(0.5, 0.5) + (q - mid) / (2.0 * r))
		c.draw_colored_polygon(pts, Color.WHITE, uvs, tex)
		var ring := pts.duplicate()
		ring.append(pts[0])
		c.draw_polyline(ring, border, 1.4 * S, true)
		if shape == "hex":
			# a d20's facets, only near the rim so the face stays clear
			for q in pts:
				c.draw_line(q, q.lerp(mid, 0.16), Color(th.accent, 0.45), 1.0 * S, true))

static var portrait_style := "ring"
static var portrait_scale := 1.0  # 1.35 = the larger portrait option

static func portrait(name: String, size: float, t: Dictionary, tex: Texture2D, style := "") -> Control:
	if tex == null:
		return monogram(name, size, t)
	var st := style if style != "" else portrait_style
	var c := drawn(Vector2(size, size), _draw_portrait.bind(tex, size, t, st))
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c

static func _draw_portrait(c: Control, tex: Texture2D, size: float, t: Dictionary, st: String) -> void:
	var s := size * S
	var bw: float = float(t.ring.get("bw", 2.0)) * S
	var ctr := Vector2(s / 2, s / 2)
	# The outline: a circle, or a rounded square (corner radius 22% of the size).
	var pts := PackedVector2Array()
	if st in FRAMES and st != "circle":
		pts = frame_points(st, ctr, s / 2.0)
	elif st == "square":
		var r := s * 0.22
		for k in 4:
			var cc: Vector2 = [Vector2(s - r, r), Vector2(s - r, s - r), Vector2(r, s - r), Vector2(r, r)][k]
			for j in 9:
				var a := -PI / 2 + (k + j / 8.0) * PI / 2
				pts.append(cc + Vector2(cos(a), sin(a)) * r)
	else:
		for j in 64:
			var a := TAU * j / 64.0
			pts.append(ctr + Vector2(cos(a), sin(a)) * s / 2)
	# Cover: the centred square of the picture, a little toward the top (faces sit high).
	var w := float(tex.get_width())
	var h := float(tex.get_height())
	var side := minf(w, h)
	var u0 := (w - side) / 2.0 / w
	var v0 := (h - side) * 0.25 / h
	var uvs := PackedVector2Array()
	for p in pts:
		uvs.append(Vector2(u0 + p.x / s * side / w, v0 + p.y / s * side / h))
	c.draw_polygon(pts, PackedColorArray([Color.WHITE]), uvs, tex)
	var ring := pts.duplicate()
	ring.append(pts[0])
	c.draw_polyline(ring, t.ring.border, bw, true)

# A round portrait with no picture: the character's initials on the theme's colours.
static func monogram(name: String, size: float, t: Dictionary) -> Control:
	var holder := Control.new()
	holder.custom_minimum_size = Vector2(size, size) * S
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var rp: Dictionary = t.ring.duplicate()
	rp["radius"] = size / 2.0
	rp["fill"] = t.get("mono_fill", Color(t.accent, 0.16))
	var rr := shader_rect(rp)
	full(rr)
	holder.add_child(rr)
	var initials := ""
	for w in name.split(" ", false).slice(0, 2):
		initials += w.left(1).to_upper()
	var l := L(initials, t.fh, size * 0.36, t.accent, HORIZONTAL_ALIGNMENT_CENTER)
	full(l)
	holder.add_child(l)
	return holder

# ---------- backgrounds ----------

static func background(t: Dictionary) -> Control:
	var c := Control.new()
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	full(c)
	c.add_child(full(shader_rect(t.bg)))
	if t.get("stars", false):
		c.add_child(_constellations(t.accent))
	if t.get("runes", false):
		c.add_child(_edge_runes(t.accent))
	if t.get("ledger", false):
		c.add_child(_ledger(t))
	if t.get("chart", false):
		c.add_child(_chart(t))
	if t.get("corners", false):
		c.add_child(_corners(t))
	for k in ["facets", "scales", "sigil", "inkmap"]:
		if t.get(k, false):
			c.add_child(_drawing(t, k))
	return c

# The players' themes' drawings (2026-12-08), faint behind everything: crystal clusters
# (Amethyst, Lilac), dragon scales at the edges, a spell circle on graph paper, a map's coastline.
static func _drawing(t: Dictionary, kind: String) -> Control:
	var c := Control.new()
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	full(c)
	c.draw.connect(_draw_kind.bind(c, t, kind))
	return c

static func _draw_kind(c: Control, t: Dictionary, kind: String) -> void:
	match kind:
		"facets": _draw_facets(c, t)
		"scales": _draw_scales(c, t)
		"sigil": _draw_sigil(c, t)
		"inkmap": _draw_inkmap(c, t)

static func _draw_facets(c: Control, t: Dictionary) -> void:
	var r := RandomNumberGenerator.new()
	r.seed = 23
	var col: Color = t.accent
	# Clusters: bottom left, bottom right, top right; each crystal a long six-sided prism with a facet line.
	for cl in [[Vector2(0.0, 1.0), -PI * 0.3], [Vector2(1.0, 1.0), -PI * 0.7], [Vector2(1.0, 0.0), PI * 0.72]]:
		var base: Vector2 = (cl[0] as Vector2) * c.size
		for k in 6:
			var a: float = float(cl[1]) + r.randf_range(-0.55, 0.55)
			var d := Vector2(cos(a), sin(a))
			var n := d.orthogonal()
			var L := r.randf_range(70.0, 150.0) * S
			var w := r.randf_range(9.0, 17.0) * S
			var b := base + n * r.randf_range(-40.0, 40.0) * S
			var pts := PackedVector2Array([b - n * w, b + n * w, b + d * L * 0.8 + n * w, b + d * L, b + d * L * 0.8 - n * w])
			c.draw_colored_polygon(pts, Color(col, 0.07 + 0.03 * (k % 2)))
			var edge := pts.duplicate()
			edge.append(pts[0])
			c.draw_polyline(edge, Color(col, 0.22), 1.0 * S, true)
			c.draw_line(b + d * L * 0.8, b + d * L, Color(col, 0.3), 1.0 * S, true)
			c.draw_line(b, b + d * L * 0.8, Color(col, 0.1), 1.0 * S, true)
	# A few sparkles: four-pointed glints.
	for k in 9:
		var p := Vector2(r.randf(), r.randf()) * c.size
		var s := r.randf_range(3.0, 7.0) * S
		var g := Color(col, r.randf_range(0.25, 0.5))
		c.draw_colored_polygon(PackedVector2Array([p + Vector2(0, -s), p + Vector2(s * 0.22, 0), p + Vector2(0, s), p + Vector2(-s * 0.22, 0)]), g)
		c.draw_colored_polygon(PackedVector2Array([p + Vector2(-s, 0), p + Vector2(0, s * 0.22), p + Vector2(s, 0), p + Vector2(0, -s * 0.22)]), g)

static func _draw_scales(c: Control, t: Dictionary) -> void:
	# Overlapping scales, strongest at the left and right edges, gone in the middle.
	var w := 26.0 * S
	var h := 15.0 * S
	var row := 0
	var y := -h
	while y < c.size.y + h:
		var x := -w + (w / 2.0 if row % 2 else 0.0)
		while x < c.size.x + w:
			var edge := minf(x, c.size.x - x) / (c.size.x * 0.3)
			var a := 0.16 * clampf(1.0 - edge, 0.0, 1.0)
			if a > 0.01:
				c.draw_arc(Vector2(x, y), w / 2.0, 0.0, PI, 12, Color(t.accent, a), 1.2 * S, true)
				c.draw_arc(Vector2(x, y + h * 0.35), w / 3.2, 0.1, PI - 0.1, 8, Color(t.text2, a * 0.5), 1.0 * S, true)
			x += w
		y += h
		row += 1

static func _draw_sigil(c: Control, t: Dictionary) -> void:
	# Graph paper, then a spell circle: rings, a seven-pointed star, ticks, small circles at its points.
	var step := 24.0 * S
	var x := 0.0
	while x < c.size.x:
		c.draw_line(Vector2(x, 0), Vector2(x, c.size.y), Color(t.accent, 0.035), 1.0 * S)
		x += step
	var y := 0.0
	while y < c.size.y:
		c.draw_line(Vector2(0, y), Vector2(c.size.x, y), Color(t.accent, 0.035), 1.0 * S)
		y += step
	var ctr := Vector2(c.size.x * 0.55, c.size.y * 0.58)
	var R := minf(c.size.x, c.size.y) * 0.46
	var col: Color = t.accent
	for k in [1.0, 0.93, 0.64]:
		c.draw_arc(ctr, R * k, 0, TAU, 96, Color(col, 0.12), 1.2 * S, true)
	for k in 48:
		var a := TAU * k / 48.0
		var d := Vector2(cos(a), sin(a))
		c.draw_line(ctr + d * R * 0.93, ctr + d * R * (0.97 if k % 4 else 1.0), Color(col, 0.14), 1.0 * S, true)
	var pts := []
	for k in 7:
		var a := TAU * k / 7.0 - PI / 2
		pts.append(ctr + Vector2(cos(a), sin(a)) * R * 0.64)
	for k in 7:
		c.draw_line(pts[k], pts[(k + 3) % 7], Color(col, 0.1), 1.0 * S, true)
		c.draw_arc(pts[k], R * 0.07, 0, TAU, 24, Color(col, 0.14), 1.0 * S, true)
	c.draw_arc(ctr, R * 0.2, 0, TAU, 48, Color(col, 0.12), 1.0 * S, true)

static func _draw_inkmap(c: Control, t: Dictionary) -> void:
	var r := RandomNumberGenerator.new()
	r.seed = 5
	var ink: Color = t.text
	# A coastline down the left and along the bottom, hatched toward the sea.
	var coast := PackedVector2Array()
	var n := 60
	for k in n:
		var f := float(k) / (n - 1)
		var p := Vector2(0.12 + 0.05 * sin(f * 9.0) + r.randf_range(-0.012, 0.012), f * 0.8) if f < 0.75 else Vector2(0.12 + (f - 0.75) * 3.4, 0.62 + 0.25 * (f - 0.75) / 0.25 + 0.03 * sin(f * 20.0))
		coast.append(p * c.size)
	c.draw_polyline(coast, Color(ink, 0.2), 1.6 * S, true)
	for k in range(1, coast.size() - 1, 2):
		var d := (coast[k + 1] - coast[k - 1]).normalized().orthogonal()
		c.draw_line(coast[k] - d * 3 * S, coast[k] - d * 11 * S, Color(ink, 0.09), 1.0 * S, true)
	# A dotted route in red ink, ending at an X.
	var a := Vector2(0.85, 0.12) * c.size
	var b := Vector2(0.32, 0.55) * c.size
	var mid := (a + b) / 2.0 + Vector2(0.18, 0.06) * c.size
	var prev := a
	for k in range(1, 41):
		var f := k / 40.0
		var p := a.lerp(mid, f).lerp(mid.lerp(b, f), f)
		if k % 2 == 0:
			c.draw_line(prev, p, Color(t.danger, 0.32), 1.6 * S, true)
		prev = p
	for s in [Vector2(1, 1), Vector2(1, -1)]:
		c.draw_line(b - s * 7 * S, b + s * 7 * S, Color(t.danger, 0.45), 2.0 * S, true)
	# Ink blots.
	for blot in [Vector2(0.78, 0.82), Vector2(0.9, 0.38), Vector2(0.4, 0.2)]:
		var o: Vector2 = (blot as Vector2) * c.size
		c.draw_circle(o, r.randf_range(9.0, 15.0) * S, Color(ink, 0.08))
		for k in 7:
			var q := o + Vector2(r.randf_range(-1, 1), r.randf_range(-1, 1)).normalized() * r.randf_range(14.0, 30.0) * S
			c.draw_circle(q, r.randf_range(1.5, 4.0) * S, Color(ink, 0.08))

# Crimson Ledger: an account book's ruling, faint, with its red double margin.
static func _ledger(t: Dictionary) -> Control:
	var c := Control.new()
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	full(c)
	c.draw.connect(func():
		var step := 30.0 * S
		var y := 90.0 * S
		while y < c.size.y:
			c.draw_line(Vector2(0, y), Vector2(c.size.x, y), Color(t.text2, 0.07), 1.0 * S)
			y += step
		for x in [34.0 * S, 38.0 * S]:
			c.draw_line(Vector2(x, 0), Vector2(x, c.size.y), Color(t.danger, 0.22), 1.0 * S)
		c.draw_line(Vector2(c.size.x - 70 * S, 0), Vector2(c.size.x - 70 * S, c.size.y), Color(t.accent, 0.08), 1.0 * S))
	return c

# Cartographer's Slate: a sea chart's grid, bearing lines and a compass rose, faint.
static func _chart(t: Dictionary) -> Control:
	var c := Control.new()
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	full(c)
	c.draw.connect(func():
		var step := 56.0 * S
		var x := 0.0
		while x < c.size.x:
			c.draw_line(Vector2(x, 0), Vector2(x, c.size.y), Color(t.text2, 0.05), 1.0 * S)
			x += step
		var y := 0.0
		while y < c.size.y:
			c.draw_line(Vector2(0, y), Vector2(c.size.x, y), Color(t.text2, 0.05), 1.0 * S)
			y += step
		var rose := Vector2(c.size.x - 90 * S, c.size.y - 150 * S)
		var r := 58.0 * S
		for k in 16:
			var a := TAU * k / 16.0
			c.draw_line(rose, rose + Vector2(cos(a), sin(a)) * c.size.length(), Color(t.accent, 0.045), 1.0 * S)
		c.draw_arc(rose, r, 0, TAU, 64, Color(t.accent, 0.22), 1.2 * S, true)
		c.draw_arc(rose, r * 0.82, 0, TAU, 64, Color(t.accent, 0.14), 1.0 * S, true)
		for k in 8:
			var a := TAU * k / 8.0 - PI / 2
			var long: float = r * (1.25 if k % 2 == 0 else 0.8)
			var tip := rose + Vector2(cos(a), sin(a)) * long
			var side := Vector2(cos(a + PI / 2), sin(a + PI / 2)) * r * 0.12
			c.draw_colored_polygon(PackedVector2Array([rose + side, tip, rose - side]), Color(t.accent, 0.2 if k % 2 == 0 else 0.12))
		c.draw_string(font("Lora", 700), rose + Vector2(-5, -r * 1.35) * Vector2(S, 1), "N", HORIZONTAL_ALIGNMENT_LEFT, -1, int(13 * S), Color(t.accent, 0.35)))
	return c

# Archivist's Vellum: ink flourishes in the corners, a scribe's ruled margins.
static func _corners(t: Dictionary) -> Control:
	var c := Control.new()
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	full(c)
	c.draw.connect(func():
		var ink := Color(t.accent, 0.3)
		var faint := Color(t.text2, 0.12)
		c.draw_line(Vector2(22 * S, 0), Vector2(22 * S, c.size.y), faint, 1.0 * S)
		c.draw_line(Vector2(c.size.x - 22 * S, 0), Vector2(c.size.x - 22 * S, c.size.y), faint, 1.0 * S)
		for corner in [Vector2(0, 0), Vector2(1, 0), Vector2(0, 1), Vector2(1, 1)]:
			var o := Vector2(corner.x * c.size.x, corner.y * c.size.y)
			var dir := Vector2(1 - 2 * corner.x, 1 - 2 * corner.y)  # into the screen
			var at := o + dir * Vector2(30, 34) * S
			# A curl: three arcs winding in, a leaf at each end, a dot.
			for k in 3:
				var rr := (26.0 - k * 7.0) * S
				c.draw_arc(at + dir * rr * 0.3, rr, 0, TAU * 0.75, 32, ink, (1.6 - k * 0.3) * S, true)
			for leaf in [Vector2(dir.x * 70, dir.y * 8), Vector2(dir.x * 8, dir.y * 70)]:
				var p: Vector2 = at + (leaf as Vector2) * S
				c.draw_line(at + dir * 18 * S, p, ink, 1.2 * S, true)
				var n: Vector2 = (p - at).normalized().orthogonal() * 4 * S
				c.draw_colored_polygon(PackedVector2Array([p - (p - at).normalized() * 12 * S + n, p, p - (p - at).normalized() * 12 * S - n]), Color(t.accent, 0.25))
			c.draw_circle(at, 2.5 * S, Color(t.accent, 0.4)))
	return c

static func _constellations(col: Color) -> Control:
	var c := Control.new()
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	full(c)
	var r := RandomNumberGenerator.new()
	r.seed = 7
	var groups := []
	for g in 7:
		var base := Vector2(r.randf_range(0.05, 0.95), r.randf_range(0.04, 0.96))
		var pts := [base]
		for k in r.randi_range(3, 5):
			pts.append(pts[-1] + Vector2(r.randf_range(-0.11, 0.11), r.randf_range(-0.04, 0.04)))
		groups.append(pts)
	c.draw.connect(func():
		for pts in groups:
			for i in pts.size() - 1:
				c.draw_line(pts[i] * c.size, pts[i + 1] * c.size, Color(col, 0.13), 1.0 * S, true)
			for p in pts:
				c.draw_circle(p * c.size, 1.6 * S, Color(col, 0.35)))
	return c

static func _edge_runes(col: Color) -> Control:
	var c := Control.new()
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	full(c)
	var runes := "ᚠᚢᚦᚨᚱᚲᚷᚹᚺᚾᛁᛃᛇᛈᛉᛊᛏᛒᛖᛗᛚᛜᛞᛟ"
	var f := font("NotoSansRunic-Regular", 400)
	var r := RandomNumberGenerator.new()
	r.seed = 11
	var left := VB(36)
	var right := VB(36)
	for col_box in [left, right]:
		for i in 16:
			col_box.add_child(L(runes[r.randi_range(0, runes.length() - 1)], f, 14, Color(col, r.randf_range(0.22, 0.45))))
	left.position = Vector2(3, 110) * S
	right.anchor_left = 1.0
	right.anchor_right = 1.0
	right.offset_left = -16 * S
	right.offset_top = 110 * S
	c.add_child(left)
	c.add_child(right)
	return c

# Side margins that keep a bottom sheet (pop-up) at most `max_w` wide, centred, on wide
# screens (tablets in landscape, laptop windows); 8 on a phone.
static func sheet_side(width_px: float, max_w := 560.0) -> int:
	return int(maxf(8.0 * S, (width_px - max_w * S) / 2.0))

# ---------- the app's icon font (fonts/AppIcons.ttf, made from fonts/AppIcons.txt) ----------

const Icons := preload("res://ui/icons.gd")
static var _icon_font: Font

static func icon_font() -> Font:
	if _icon_font == null:
		var path := "res://fonts/AppIcons.ttf"
		_icon_font = load(path) if ResourceLoader.exists(path) else null
		if _icon_font == null:  # not imported yet (a fresh checkout run from the command line)
			var ff := FontFile.new()
			ff.load_dynamic_font(ProjectSettings.globalize_path(path))
			_icon_font = ff
	return _icon_font

# An icon from the font, `sz` units square, centred on its ink (not its advance, which
# leaves most icons off to one side). `fill`: how much of the square the ink takes.
static func glyph(key: String, col: Color, sz := 18.0, fill := 0.78) -> Control:
	var c := drawn(Vector2(sz, sz), draw_glyph.bind(key, col, sz, fill))
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c

# at: the glyph's centre; left out, the control's centre. (Not "x < 0 means left out": a token
# off the map's left edge put its skull in the middle of the map, 2026-12-07.)
static func draw_glyph(c: Control, key: String, col: Color, sz: float, fill := 0.78, at := Vector2.INF) -> void:
	var g: Array = Icons.ICONS.get(key, [])
	if g.is_empty():
		return
	var box := sz * S
	var fs := int(box * fill / maxf(g[2] - g[1], g[4] - g[3]))
	var mid: Vector2 = c.size / 2.0 if at == Vector2.INF else at
	var pos := Vector2(mid.x - (g[1] + g[2]) / 2.0 * fs, mid.y + (g[3] + g[4]) / 2.0 * fs)
	c.draw_string(icon_font(), pos, char(g[0]), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
