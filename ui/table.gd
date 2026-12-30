# The table view, for tablets in landscape and wide windows (laptops, Chromebooks):
# the big area is the battle map, and the character sheet sits in a panel over it. The user's
# call (2026-12-05): floating by default, so it can be dragged anywhere; or docked left or right;
# and when docked it can fold to a rail (portrait, HP, AC and a button per tab; a tab slides out
# beside the rail). The choice is remembered.
# Docked, the area was a sheet of its own with tabs along its top (Map, Spells, Skills…), five of
# them the panel's own: since the UI audit's #21, pick C (2026-12-20: mockups/shots/app/
# ui-audit-21-tablet-tabs.jpg), it's always the map, as floating and folded; the panel keeps its
# tabs. The area's sheet (sheet.gd's area mode) is still made, hidden, and never on its Map tab.
extends Control

signal back_requested
signal refresh_requested(ch: Dictionary)

const K := preload("res://ui/kit.gd")
const Sheet := preload("res://ui/sheet.gd")
const Themes := preload("res://ui/themes.gd")
const Rules := preload("res://core/engine.gd")
const Portraits := preload("res://core/portraits.gd")
const U := preload("res://core/util.gd")
const Play := preload("res://core/play.gd")
const TextSize := preload("res://core/text_size.gd")

const PREFS := "user://app.cfg"
const PANEL_W := 400.0
# The sheet's narrowest, docked or floating (the user's pick B, 2026-12-21, mockups/shots/app/panel-min-*.jpg):
# at 340 the rows of six and the HP buttons were cut off on Christmas; every tab fits 400 (Skills needs 360).
# A width saved narrower opens at this.
const PANEL_MIN := 400.0
const RAIL_W := 150.0  # quick actions on it (the user, 2026-12-05: try 150, else 170)
const STRIP_H := 30.0

var ch: Dictionary
var storage
var t: Dictionary
var area_sheet  # Sheet in area mode
var panel_sheet  # the character sheet in the panel
var panel: Control  # frame: strip + sheet
var rail: Control
var mode := "float"  # "float", "left" or "right"
var folded := false  # docked and folded to the rail
# A phone on its side (the user's pick D, 2026-12-06: mockups/shots/app/phone-map-options.png):
# always folded on the left over the map; the rail tucks into a portrait in the corner, comes
# out from it or from a tap on your own token, and goes back on a tap on the map unless pinned.
var phone := false
var rail_open := true
var _phone_pic: Control
var slid := false  # folded, with a tab slid out beside the rail
var float_rect := Rect2()  # in units (K.S = 1)
var _float_view := Vector2.ZERO  # the screen (units) float_rect was last kept on
var panel_w := PANEL_W  # the docked panel's width; the player drags its inner edge
var _edge: Control  # that drag handle
var _area_w := -1.0  # the area width its sheet was last laid out for
var toast_layer: Control  # folded: roll messages show over the map, not in the hidden sheet
var map_view: Control  # floating: the battle map fills the screen behind the sheet (ui/map_view.gd)
var map_covered := false  # ui/table_call.gd is in its place: no table yet, or its map isn't here

func setup(character: Dictionary, store = null) -> Control:
	ch = character
	storage = store
	return self

func _ready() -> void:
	K.full(self)
	mode = _pref("table_mode", "float")
	folded = _pref("table_folded", "") == "1"
	if phone:
		mode = "left"
		folded = true
		rail_open = _pref("phone_rail_pin", "") == "1"
	var r = _pref("table_float", "")
	if r != "":
		var p: PackedStringArray = r.split(",")
		if p.size() >= 4:
			float_rect = Rect2(p[0].to_float(), p[1].to_float(), maxf(PANEL_MIN, p[2].to_float()), p[3].to_float())
		if p.size() == 6:  # the screen it was put on: a smaller one now (a bigger text size) moves it in
			_float_view = Vector2(p[4].to_float(), p[5].to_float())
	t = Themes.get_theme(str(U.dg(ch, "display").get("theme", "obsidian")))
	area_sheet = Sheet.new().setup(ch, storage)
	area_sheet.area = true
	area_sheet.top_margin = 14.0
	area_sheet.tab = _pref("table_area_tab", "Spells")
	if not (area_sheet.tab in Sheet.AREA_TABS) or area_sheet.tab == "Map":
		area_sheet.tab = "Spells"  # never on Map: no second map, hidden, in it (#21)
	add_child(area_sheet)
	panel_sheet = Sheet.new().setup(ch, storage)
	map_view = panel_sheet.map_view()
	map_view.visible = false
	map_view.tapped.connect(_map_tapped)
	panel_sheet.reveal = func():
		var change := false
		# A phone on its side: the sheet tucked in the corner's portrait comes out too, or its
		# pop-up stays hidden under the map (2026-12-13, Jenna's Bonus action > Shield of Faith >
		# Cast: "Cast it with a higher slot?" was waiting on the upright sheet, nothing cast).
		if phone and not rail_open:
			rail_open = true
			change = true
		if folded and mode != "float" and not slid:
			slid = true
			change = true
		if change:
			_layout()
	map_view.start_on_me = phone  # a phone opens the map on your own token
	map_view.phone = phone
	add_child(map_view)
	panel_sheet.top_margin = 12.0
	panel_sheet.table_button = false  # the map beside it has Play together
	panel_sheet.hide_nav = _no_nav()  # before it's built: a change rebuilds it (_layout)
	panel = _frame(panel_sheet)
	add_child(panel)
	rail = Control.new()
	add_child(rail)
	toast_layer = Control.new()
	toast_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(toast_layer)
	panel_sheet.toast_host = toast_layer
	for sh in [area_sheet, panel_sheet]:
		sh.back_requested.connect(func(): back_requested.emit())
		sh.refresh_requested.connect(func(c): refresh_requested.emit(c))
	area_sheet.play_changed.connect(_other_changed.bind(panel_sheet))
	panel_sheet.play_changed.connect(_other_changed.bind(area_sheet))
	panel_sheet.tab_swiped.connect(func(_n: String): _build_rail())  # the rail shows which tab is out
	panel_w = clampf(_pref("table_width", str(PANEL_W)).to_float(), PANEL_MIN, 900.0)
	_edge = K.drawn(Vector2(14, 0), func(c: Control):
		var mid := c.size / 2
		c.draw_line(Vector2(mid.x, 0), Vector2(mid.x, c.size.y), Color(t.accent, 0.45), 1.0 * K.S)
		for i in 3:
			c.draw_circle(mid + Vector2(0, (i - 1) * 7 * K.S), 2.0 * K.S, t.accent))
	_edge.mouse_filter = Control.MOUSE_FILTER_STOP
	_edge.mouse_default_cursor_shape = Control.CURSOR_HSIZE
	_edge.tooltip_text = "Drag to make the sheet wider or narrower"
	_edge.gui_input.connect(_on_edge)
	add_child(_edge)
	resized.connect(_layout)
	_layout.call_deferred()

# One half saved a change: the other half (and the rail) show it.
func _other_changed(other) -> void:
	# Not the area's sheet while it's hidden, which it always is since the UI audit's #21 (a whole
	# second sheet made again on every change, for nothing: a downside, 2026-12-20).
	if is_instance_valid(other) and other.is_inside_tree() and other.visible:
		other.rebuild()
	t = Themes.get_theme(str(U.dg(ch, "display").get("theme", "obsidian")))
	if is_instance_valid(map_view) and map_view.t.get("id", "") != t.get("id", ""):
		map_view.t = t  # a new theme: the map's bar, cards and pop-ups in it too
		map_view.refresh()
	elif is_instance_valid(map_view) and map_view.visible:
		map_view.refresh_if_changed()
	_build_rail()
	_pref_set("table_area_tab", str(area_sheet.tab))

func _pref(key: String, def: String) -> String:
	var cf := ConfigFile.new()
	cf.load(PREFS)
	return str(cf.get_value("app", key, def))

func _pref_set(key: String, val: String) -> void:
	var cf := ConfigFile.new()
	cf.load(PREFS)
	cf.set_value("app", key, val)
	cf.save(PREFS)

# ---------- the panel's frame: a strip on top (grip, dock buttons) and the sheet ----------

var _strip: Control
var _corner: Control

func _frame(sh: Control) -> Control:
	var outer := Control.new()
	outer.clip_contents = true
	var bg := K.P({"fill": t.card.fill, "radius": 0, "border": Color(t.accent, 0.55), "bw": 1.0, "shadow": true, "shadow_a": 0.6, "shadow_size": 16}, null, 0)
	bg.name = "bg"
	K.full(bg)
	outer.add_child(bg)
	var holder := Control.new()
	holder.name = "holder"
	holder.clip_contents = true
	outer.add_child(holder)
	holder.add_child(sh)
	_strip = Control.new()
	outer.add_child(_strip)
	_corner = K.drawn(Vector2(22, 22), func(c: Control):
		for i in 3:
			c.draw_line(Vector2(c.size.x - 3 * K.S, (6 + i * 5) * K.S), Vector2((6 + i * 5) * K.S, c.size.y - 3 * K.S), t.accent, 1.5 * K.S))
	_corner.mouse_filter = Control.MOUSE_FILTER_STOP
	_corner.mouse_default_cursor_shape = Control.CURSOR_FDIAGSIZE
	_corner.gui_input.connect(_on_corner)
	outer.add_child(_corner)
	return outer

func _build_strip() -> void:
	for c in _strip.get_children():
		c.queue_free()
	var kids := []
	if mode == "float":
		kids.append(K.center_v(K.drawn(Vector2(12, 16), func(c: Control):
			for yy in 3:
				for xx in 2:
					c.draw_circle(Vector2((3 + xx * 6) * K.S, (3 + yy * 5) * K.S), 1.5 * K.S, t.text2))))
	kids.append(K.expand(K.L("Drag to move" if mode == "float" else "Character", t.fb, 12, t.text2)))
	kids.append(_dock_btn("left", mode == "left", "Dock left"))
	kids.append(_dock_btn("float", mode == "float", "Float"))
	kids.append(_dock_btn("right", mode == "right", "Dock right"))
	if mode != "float":
		kids.append(K.gap(0, 6))
		kids.append(_dock_btn("fold", false, "Fold to a rail"))
	var bar := K.P({"fill": Color(t.bg.fill2, 0.95), "top_hi": Color(t.accent, 0.3)}, K.HB(6, kids), [10, 3, 8, 3])
	K.full(bar)
	bar.mouse_filter = Control.MOUSE_FILTER_STOP
	bar.mouse_default_cursor_shape = Control.CURSOR_MOVE if mode == "float" else Control.CURSOR_ARROW
	bar.gui_input.connect(_on_strip)
	_strip.add_child(bar)

func _dock_btn(kind: String, on: bool, tip: String) -> Control:
	var col: Color = t.accent if on else t.text2
	var d := K.drawn(Vector2(20, 15), func(c: Control):
		var r := Rect2(Vector2(1, 1) * K.S, c.size - Vector2(2, 2) * K.S)
		match kind:
			"left": c.draw_rect(Rect2(r.position, Vector2(r.size.x * 0.4, r.size.y)), col)
			"right": c.draw_rect(Rect2(r.position + Vector2(r.size.x * 0.6, 0), Vector2(r.size.x * 0.4, r.size.y)), col)
			"float": c.draw_rect(Rect2(r.position + r.size * Vector2(0.28, 0.25), r.size * Vector2(0.45, 0.5)), col)
			"fold", "unfold": c.draw_rect(Rect2(r.position, Vector2(r.size.x * 0.16, r.size.y)) if mode != "right" else Rect2(r.position + Vector2(r.size.x * 0.84, 0), Vector2(r.size.x * 0.16, r.size.y)), col)
		c.draw_rect(r, col, false, 1.2 * K.S))
	var b := K.P({"fill": Color(t.accent, 0.16) if on else Color(0, 0, 0, 0), "radius": 5}, d, [5, 4, 5, 4])
	b.tooltip_text = tip
	K.on_tap(b, _set_mode.bind(kind))
	b.mouse_filter = Control.MOUSE_FILTER_STOP
	return K.center_v(b)

func _set_mode(kind: String) -> void:
	match kind:
		"fold":
			folded = true
			slid = false
		"unfold":
			folded = false
			slid = false
		_:
			mode = kind
			folded = false
			slid = false
	_pref_set("table_mode", mode)
	_pref_set("table_folded", "1" if folded else "")
	_layout()

# ---------- dragging and resizing (floating) ----------

var _drag_from := Vector2.ZERO
var _drag_rect := Rect2()
var _dragging := false

func _on_strip(ev: InputEvent) -> void:
	if mode != "float":
		return
	if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT:
		_dragging = ev.pressed
		_drag_from = ev.global_position
		_drag_rect = float_rect
		if not ev.pressed:
			_save_float()
			_layout()  # the map fits beside the sheet where it was dropped
	elif ev is InputEventMouseMotion and _dragging:
		float_rect.position = _drag_rect.position + (ev.global_position - _drag_from) / K.S
		_clamp_float()
		_place_panel()

func _on_corner(ev: InputEvent) -> void:
	if mode != "float":
		return
	if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT:
		_dragging = ev.pressed
		_drag_from = ev.global_position
		_drag_rect = float_rect
		if not ev.pressed:
			_save_float()
			_layout()  # the map fits beside the sheet where it was dropped
	elif ev is InputEventMouseMotion and _dragging:
		var d: Vector2 = (ev.global_position - _drag_from) / K.S
		float_rect.size = Vector2(maxf(PANEL_MIN, _drag_rect.size.x + d.x), maxf(360, _drag_rect.size.y + d.y))
		_clamp_float()
		_place_panel()

# Dragging the docked panel's inner edge sets its width (PANEL_MIN to half the screen).
func _on_edge(ev: InputEvent) -> void:
	if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT:
		_dragging = ev.pressed
		_drag_from = ev.global_position
		_drag_rect = Rect2(0, 0, panel_w, 0)
		if not ev.pressed:
			_pref_set("table_width", str(int(panel_w)))
			_layout()
	elif ev is InputEventMouseMotion and _dragging:
		var d: float = (ev.global_position.x - _drag_from.x) / K.S
		panel_w = clampf(_drag_rect.size.x + (d if mode == "left" else -d), PANEL_MIN, maxf(PANEL_MIN, size.x / K.S * 0.5))
		_layout()

func _clamp_float() -> void:
	var view := size / K.S
	# The screen got smaller under it (a bigger text size, core/text_size.gd, or a narrower window):
	# a floating sheet that was all on screen stays all on screen, moved in from the edge it passed
	# (the render, 2026-12-20: at Larger the laptop's floating sheet ran off the right edge). One
	# tucked half off on purpose is left as it was put.
	if _float_view == Vector2.ZERO and is_inside_tree():
		_float_view = TextSize.unzoomed(get_window()) / K.S  # a place saved without its screen: the screen before any zoom
	if _float_view != Vector2.ZERO and view != _float_view:
		var was := Rect2(Vector2.ZERO, _float_view).grow(1.0)
		if was.encloses(float_rect):
			float_rect.size = float_rect.size.min(view - Vector2(16, 16))
			float_rect.position = float_rect.position.clamp(Vector2(8, 8), (view - float_rect.size - Vector2(8, 8)).max(Vector2(8, 8)))
	_float_view = view
	float_rect.size.x = minf(float_rect.size.x, view.x - 16)
	float_rect.size.y = minf(float_rect.size.y, view.y - 16)
	# At least the strip stays on screen, so it can always be dragged back.
	float_rect.position.x = clampf(float_rect.position.x, 8 - float_rect.size.x + 120, view.x - 120)
	float_rect.position.y = clampf(float_rect.position.y, 8, view.y - STRIP_H - 8)

func _save_float() -> void:
	_pref_set("table_float", "%d,%d,%d,%d,%d,%d" % [float_rect.position.x, float_rect.position.y, float_rect.size.x, float_rect.size.y, _float_view.x, _float_view.y])

# ---------- layout ----------

func _layout() -> void:
	if size.x <= 0:
		return
	var view := size / K.S
	if float_rect.size == Vector2.ZERO:
		float_rect = Rect2(view.x - PANEL_W - 32, 24, PANEL_W, minf(760, view.y - 48))
	_clamp_float()
	_build_strip()
	var bg: Control = panel.get_node("bg")
	bg.visible = mode == "float" or folded
	_corner.visible = mode == "float"
	rail.visible = folded and mode != "float"
	var ax := 0.0
	var aw := view.x
	if mode != "float":
		var side := _rail_w() if folded else panel_w
		aw = view.x - side
		ax = side if mode == "left" else 0.0
	_place(area_sheet, Vector2(ax, 0), Vector2(aw, view.y))
	# Floating: the map fills the screen; the sheet's own tabs (along its bottom) reach the rest.
	# Folded to the rail: the map fills the area beside the rail, whose tabs slide the sheet out.
	# Docked: the map fills the area beside the panel (#21, pick C; it was the area's own tabs).
	area_sheet.visible = false
	map_view.visible = not map_covered
	# Folded on a tablet, the rail's tabs are the sheet's: the slid-out sheet hides its own (#21).
	if panel_sheet.hide_nav != _no_nav():
		panel_sheet.hide_nav = _no_nav()
		panel_sheet.rebuild()
	if mode != "float":
		_place(map_view, Vector2(ax, 0), Vector2(aw, view.y))
		map_view.refresh_if_changed()
		map_view.set_fit_area(Rect2())
		map_view.avoid = Rect2()
	else:
		# Floating: the map fills the whole screen, under the sheet (the user, 2026-12-05).
		_place(map_view, Vector2.ZERO, view)
		map_view.refresh_if_changed()
		map_view.set_fit_area(Rect2())
		map_view.avoid = Rect2(float_rect.position * K.S, float_rect.size * K.S) if not folded else Rect2()
	toast_layer.visible = folded and mode != "float"
	if toast_layer.visible:
		_place(toast_layer, Vector2(ax, 0), Vector2(aw, view.y))
		move_child(toast_layer, -1)
	# Its content width follows the area's: re-laid out when the width settles (not on every
	# step of a drag).
	if area_sheet.visible and not _dragging and absf(_area_w - area_sheet.size.x) > 1.0 and area_sheet.is_inside_tree():
		_area_w = area_sheet.size.x
		area_sheet.rebuild()
	if folded and mode != "float":
		_build_rail()
		_place(rail, Vector2(0 if mode == "left" else view.x - RAIL_W, 0), Vector2(RAIL_W, view.y))
		rail.visible = _rail_w() > 0
		panel.visible = slid and rail.visible
	else:
		panel.visible = true
	_place_panel()
	if phone:
		_phone_corner(view)

# An area spell is being placed (ui/sheet.gd _bring_map): the map comes into view. Floating or
# docked, it's already there (#21); folded, the slid-out sheet goes back in.
func show_map_for_area() -> void:
	if folded and mode != "float" and slid:
		slid = false
		_layout()

# Folded to the rail on a tablet: the rail's tab grid is the slid-out sheet's tabs, so it shows
# none of its own (#21, pick C). A phone on its side keeps them: its rail has only "Sheet ›".
func _no_nav() -> bool:
	return folded and mode != "float" and not phone

func _rail_w() -> float:
	return 0.0 if phone and not rail_open else RAIL_W

# The portrait in the corner while the rail is tucked away, with the hit points under it.
func _phone_corner(view: Vector2) -> void:
	if is_instance_valid(_phone_pic):
		_phone_pic.queue_free()
	if rail_open:
		return
	var s := Rules.compute(ch)
	var hp: Dictionary = s.hitPoints
	var name := str(U.dg(ch, "identity").get("name", "?"))
	var pic := K.portrait(name, 52, t, Portraits.texture(str(ch.get("id", ""))), str(ch.get("display", {}).get("frame", "")) if ch.get("display") is Dictionary else "")
	var box := Control.new()
	box.custom_minimum_size = Vector2(52, 52) * K.S
	box.add_child(pic)
	if is_instance_valid(panel_sheet):
		box.add_child(panel_sheet.adv_ring(52))
	var hp_l := K.P({"fill": Color(t.bg.fill2, 0.92), "radius": 9}, K.L("%d/%d" % [hp.current, hp.max], t.fn, 13, t.danger if hp.current <= hp.max / 4 else t.text, HORIZONTAL_ALIGNMENT_CENTER), [6, 1, 6, 1])
	_phone_pic = K.VB(2, [K.center(box), hp_l])
	_ignore_mouse(_phone_pic)  # the boxes inside would keep the tap for themselves
	K.on_tap(_phone_pic, func(): set_rail(true))
	K.tour(_phone_pic, "me")  # the intro tour (ui/tour.gd): where the sheet is on a phone on its side
	_phone_pic.mouse_filter = Control.MOUSE_FILTER_STOP  # not on to the map under it
	add_child(_phone_pic)
	_place(_phone_pic, Vector2(10, view.y - 92), Vector2(64, 84))

static func _ignore_mouse(c: Node) -> void:
	for k in c.get_children():
		if k is Control:
			k.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_ignore_mouse(k)

func set_rail(open: bool) -> void:
	if not phone or open == rail_open:
		return
	rail_open = open
	if not open:
		slid = false
	_layout()

# A tap on the map (ui/map_view.gd): your own token brings the rail out; elsewhere it goes back.
func _map_tapped(tk: Dictionary) -> void:
	if not phone:
		return
	if tk.get("me", false):
		set_rail(true)
	elif rail_open and _pref("phone_rail_pin", "") != "1":
		set_rail(false)

func _place_panel() -> void:
	var view := size / K.S
	var r := float_rect
	if mode != "float":
		if folded:
			r = Rect2(_rail_w() if mode == "left" else view.x - _rail_w() - panel_w, 0, panel_w, view.y)
		else:
			r = Rect2(0 if mode == "left" else view.x - panel_w, 0, panel_w, view.y)
	_place(panel, r.position, r.size)
	var strip_h := STRIP_H if not folded else 0.0
	_strip.visible = not folded
	_place(_strip, Vector2.ZERO, Vector2(r.size.x, STRIP_H))
	var holder: Control = panel.get_node("holder")
	_place(holder, Vector2(0, strip_h), Vector2(r.size.x, r.size.y - strip_h))
	_place(_corner, r.size - Vector2(22, 22), Vector2(22, 22))
	# The width handle sits on the docked panel's inner edge (not when floating or folded).
	_edge.visible = mode != "float" and not folded
	if _edge.visible:
		_place(_edge, Vector2((r.position.x + r.size.x - 7) if mode == "left" else (r.position.x - 7), 0), Vector2(14, view.y))
		move_child(_edge, -1)

func _place(c: Control, pos: Vector2, sz: Vector2) -> void:
	c.set_anchors_preset(Control.PRESET_TOP_LEFT)
	c.position = pos * K.S
	c.size = sz * K.S

# ---------- the rail (docked and folded) ----------

func _build_rail() -> void:
	if not is_instance_valid(rail):
		return
	for c in rail.get_children():
		c.queue_free()
	if not folded:
		return
	var s := Rules.compute(ch)
	var hp: Dictionary = s.hitPoints
	var v := K.VB(8)
	var name := str(U.dg(ch, "identity").get("name", "?"))
	var pic := K.portrait(name, 46, t, Portraits.texture(str(ch.get("id", ""))), str(ch.get("display", {}).get("frame", "")) if ch.get("display") is Dictionary else "")
	var pic_box := Control.new()
	pic_box.custom_minimum_size = Vector2(46, 46) * K.S
	pic_box.add_child(pic)
	if is_instance_valid(panel_sheet):
		pic_box.add_child(panel_sheet.adv_ring(46))
	v.add_child(K.center(pic_box))
	# The status icons under the portrait (4 across); the full name on mouse-over.
	if is_instance_valid(panel_sheet):
		var sts: Array = panel_sheet.status_list()
		if sts.size():
			var fl := K.flow(4)
			fl.alignment = FlowContainer.ALIGNMENT_CENTER
			for st in sts:
				# A tap slides the sheet out with that status's details (the user, 2026-12-06).
				var chip: Control = panel_sheet._status_chip(st, 28, false)
				K.on_tap(chip, panel_sheet.show_from_rail.bind(st.info))
				fl.add_child(chip)
			v.add_child(fl)
	v.add_child(K.L(str(hp.current), t.fn, 22, t.danger if hp.current <= hp.max / 4 else t.text, HORIZONTAL_ALIGNMENT_CENTER))
	v.add_child(K.L("/ %d HP" % hp.max, t.fb, 10, t.text2, HORIZONTAL_ALIGNMENT_CENTER))
	v.add_child(K.bar(float(hp.current) / maxf(1.0, hp.max), Color(t.text2, 0.2), t.danger, 4))
	v.add_child(K.HB(0, [K.expand(K.VB(0, [K.L(str(int(s.armorClass.total)), t.fn, 18, t.text, HORIZONTAL_ALIGNMENT_CENTER), K.L("AC", t.fb, 10, t.text2, HORIZONTAL_ALIGNMENT_CENTER)])),
		K.expand(K.VB(0, [K.L(str(_speed(s)), t.fn, 18, t.text, HORIZONTAL_ALIGNMENT_CENTER), K.L("Fly" if _flies(s) else "Speed", t.fb, 10, t.text2, HORIZONTAL_ALIGNMENT_CENTER)]))]))
	v.add_child(K.line(Color(t.accent, 0.3)))
	# The quick actions: a tap attacks or casts, with one message (to-hit and damage).
	var acts := K.VB(6)
	var head := ""
	for pk in Play.rail_picks(ch, s):
		var h: String = "Attacks" if pk.kind == "attack" else "Spells"
		if h != head:
			head = h
			acts.add_child(K.L(h.to_upper(), t.fb, 10, t.accent))
		acts.add_child(_rail_action(pk, s))
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	acts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(acts)
	v.add_child(K.expand(sc, true))
	v.add_child(K.line(Color(t.accent, 0.3)))
	if phone:
		# One "Sheet ›" and the pin, so more actions fit at phone height (the user, 2026-12-06).
		# The sheet slides out on the tab last used; its own tab bar switches tabs.
		var pinned := _pref("phone_rail_pin", "") == "1"
		var sheet_b := K.P({"fill": Color(t.accent, 0.18) if slid else Color(t.accent, 0.06), "radius": 8, "border": Color(t.accent, 0.5), "bw": 1.0},
			K.L("‹ Sheet" if slid else "Sheet ›", t.fb, 13, t.accent, HORIZONTAL_ALIGNMENT_CENTER), [4, 6, 4, 6])
		sheet_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		K.on_tap(sheet_b, func():
			slid = not slid
			_layout())
		# Keep the rail out (A of the options), or let a tap on the map tuck it away (D).
		var pin := K.P({"fill": Color(t.accent, 0.18) if pinned else Color(0, 0, 0, 0), "radius": 8, "border": Color(t.accent, 0.5), "bw": 1.0},
			K.center(K.glyph("pin" if pinned else "pin_off", t.accent if pinned else t.text2, 16)), [6, 4, 6, 4])
		pin.tooltip_text = "Kept open: a tap on the map leaves it" if pinned else "Keep the rail open"
		K.on_tap(pin, func():
			_pref_set("phone_rail_pin", "" if pinned else "1")
			_build_rail())
		v.add_child(K.HB(6, [sheet_b, pin]))
	else:
		# The tabs, now for looking things up: a small grid, two across so "Features" fits (it said
		# "Feats", a different thing in D&D: #21, pick C).
		var gr := GridContainer.new()
		gr.name = "RailTabs"
		gr.columns = 2
		gr.add_theme_constant_override("h_separation", 0)
		gr.add_theme_constant_override("v_separation", int(2 * K.S))
		for tb in Sheet.TABS:
			var on: bool = slid and panel_sheet.tab == tb
			var b := K.P({"fill": Color(t.accent, 0.18) if on else Color(0, 0, 0, 0), "radius": 8},
				K.L(tb, t.fb, 12, t.accent if on else t.text2, HORIZONTAL_ALIGNMENT_CENTER), [1, 7, 1, 7])
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			K.on_tap(b, _rail_tab.bind(tb))
			gr.add_child(b)
		v.add_child(K.tour(gr, "tabs"))  # the intro tour's tabs step, when the sheet is folded (the panel's own are hidden)
		v.add_child(K.center(_dock_btn("unfold", true, "Unfold the sheet")))
	var p := K.P({"fill": t.bg.fill2, "top_hi": Color(t.accent, 0.3)}, v, [8, 14, 8, 10])
	K.full(p)
	rail.add_child(p)

# One quick action: the name, then the to-hit (hit colour) and the damage (damage colour);
# for spells with a slot, how many of that level are left. Dimmed when it can't be cast.
func _rail_action(pk: Dictionary, s: Dictionary) -> Control:
	var hit_c: Color = panel_sheet.hit_col()
	var dmg_c: Color = panel_sheet.dmg_col()
	var name := ""
	var bits := []  # [text, colour]
	var left := ""
	var can := true
	if pk.kind == "attack":
		name = str(pk.a.name)
		if pk.a.has("ammo"):
			left = "+%d" % int(pk.a.ammo.plus) if int(pk.a.ammo.plus) > 0 else "Slaying"  # the arrow picked (ui/sheet.gd ammo_row)
		bits.append([U.signed(pk.a.toHit) if not pk.a.has("power") else "DC %d" % int(pk.a.power.dc), hit_c])
		bits.append([str(pk.a.damage).get_slice(" ", 0), dmg_c])
	else:
		var sp: Dictionary = s.spells[pk.i]
		name = str(sp.name)
		var cmp: Dictionary = sp.computed
		if sp.get("attack") != null:
			bits.append([U.signed(cmp.toHit), hit_c])
		elif sp.get("save") != null:
			bits.append(["%s %d" % [Rules.SHORT[sp.save], cmp.dc], t.text2])
		if cmp.damage != null:
			bits.append([str(cmp.damage.dice) + (U.signed(cmp.damage.bonus) if cmp.damage.bonus else ""), dmg_c])
		elif sp.get("healing") != null:
			bits.append([str(sp.healing), panel_sheet.heal_col()])
		var ql := Play.quick_level(ch, pk.i)
		can = (int(sp.level) == 0 or sp.prepared) and ql >= 0 and Play.Materials.why_not(ch, sp) == ""
		var u = ch.spells[pk.i].get("uses")
		if u is Dictionary and U.num(u.get("max")) > 0 and Play.cast_options(ch, pk.i).is_empty():
			left = str(int(u.max) - int(U.num(u.get("used"))))  # (2024, its free casts spent: its slots below, #23)
		elif int(sp.level) > 0:
			var n := 0
			var up := 0
			for o in Play.cast_options(ch, pk.i):
				if o.level == int(sp.level):
					n += o.left
				else:
					up += o.left
			left = str(n)
			if n == 0 and up > 0 and sp.prepared:
				left = "0 · %d higher" % up  # still castable, with a bigger slot
				can = true
	var top := K.HB(4, [K.expand(K.L(name, t.fb, 14, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"clip": true}))])
	if left != "":
		top.add_child(K.L(left, t.fn, 12, t.text2))
	var nums := K.HB(8)
	for b in bits:
		nums.add_child(K.L(b[0], t.fn, 14, b[1]))
	var col: Color = hit_c if bits.size() and bits[0][1] == hit_c else dmg_c
	var row := K.P({"fill": Color(t.text, 0.04), "radius": 10, "border": Color(col, 0.4), "bw": 1.0}, K.VB(1, [top, nums]), [8, 5, 6, 5])
	if not can:
		row.modulate.a = 0.45
	if pk.kind == "attack":
		K.on_tap(row, panel_sheet.rail_attack.bind(pk.a))
		panel_sheet._lockable(row, "attack", null, panel_sheet._beams(pk.a), pk.a)  # the turn lock: greyed when it can't
	else:
		K.on_tap(row, panel_sheet.rail_cast.bind(pk.i))
		panel_sheet._lockable(row, panel_sheet._cast_kind(panel_sheet.s.spells[pk.i]), null, 0, {"spell": panel_sheet.s.spells[pk.i]})
	return row

static func _speed(s: Dictionary) -> int:
	var walk: Array = (s.get("speeds", []) as Array).filter(func(x): return x.get("type") == ("fly" if _flies(s) else "walk"))
	return int(walk[0].value) if walk.size() else 0

# Flying is all it can do (Gaseous Form).
static func _flies(s: Dictionary) -> bool:
	var ways := (s.get("speeds", []) as Array).map(func(x): return str(x.get("type", "")))
	return "fly" in ways and not "walk" in ways

# A tab on the rail slides that part of the sheet out beside it; the same tab again (or
# another tap on it) slides it back.
func _rail_tab(tb: String) -> void:
	if slid and panel_sheet.tab == tb:
		slid = false
	else:
		slid = true
		if panel_sheet.tab != tb:
			panel_sheet.tab = tb
			panel_sheet.scroll = null
			panel_sheet.rebuild()
	_layout()
