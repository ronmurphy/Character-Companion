# The DM's column (the user's pick, 2026-12-09: mockups/shots/app/dm-dock-plan.png and
# dm-turn-card.png). On a tablet or a computer (not phone mode, and at least MIN_H units tall) the
# turn order and the card share a column down one side of the map, docked left or right as one
# piece; the turn order takes the room its rows need, up to half, and the card the rest. Either part
# pops out to float where the DM drags it by its strip. On a phone, or a window too short for the
# column, the card floats (no dock buttons). Saved on the device, like the player's sheet (ui/table.gd).
extends RefCounted

const K := preload("res://ui/kit.gd")
static var PREFS := "user://app.cfg"  # tests point it at a file of their own
const W := 330.0  # the column's width, in units
const MIN_H := 700.0  # the window's height (units) the column needs
const STRIP_H := 30.0

# Read on every draw of the map (the bench beside the column), so kept in memory once read: only
# this file writes these keys. Writing loads the file again, so others' keys in it are kept.
static var _memo := {}

static func pref(key: String, def: String) -> String:
	var k := PREFS + "|" + key
	if not _memo.has(k):
		var cf := ConfigFile.new()
		cf.load(PREFS)
		_memo[k] = cf.get_value("app", key) if cf.has_section_key("app", key) else null
	return def if _memo[k] == null else str(_memo[k])

static func set_pref(key: String, v: String) -> void:
	var cf := ConfigFile.new()
	cf.load(PREFS)
	cf.set_value("app", key, v)
	cf.save(PREFS)
	_memo[PREFS + "|" + key] = v

static func side() -> String:
	return "right" if pref("dm_side", "left") == "right" else "left"

# "turn" or "card": popped out of the column.
static func floats(part: String) -> bool:
	return pref("dm_float_" + part, "") == "1"

# Where a floating part was put (units, its top-left), or (-1, -1) when it hasn't been yet.
static func float_at(part: String) -> Vector2:
	var p := pref("dm_float_at_" + part, "").split(",")
	return Vector2(p[0].to_float(), p[1].to_float()) if p.size() == 2 else Vector2(-1, -1)

static func set_float_at(part: String, at: Vector2) -> void:
	set_pref("dm_float_at_" + part, "%d,%d" % [int(at.x), int(at.y)])

# A dock button: "left" or "right" puts the part in the column on that side (the column is one
# piece: the other docked part goes too); "float" pops it out.
static func set_mode(part: String, mode: String) -> void:
	if mode == "float":
		set_pref("dm_float_" + part, "1")
	else:
		set_pref("dm_float_" + part, "")
		set_pref("dm_side", mode)

# Kept on screen: at least its strip, so it can always be dragged back (units).
static func clamp_at(at: Vector2, w: float, view: Vector2, top: float) -> Vector2:
	return Vector2(clampf(at.x, 8 - w + 120, view.x - 120), clampf(at.y, top, view.y - STRIP_H - 8))

# The strip along a part's top: its grip (floating only: nothing to drag by accident while
# docked), its title, and the three dock buttons (none on a phone: no column there).
# on_mode(mode) for a button; on_drag(event) for a press or move on the strip while floating.
static func strip(t: Dictionary, title: String, mode: String, on_mode: Callable, on_drag: Callable, buttons := true) -> Control:
	var kids := []
	var floating := mode == "float" or not buttons
	if floating:
		kids.append(K.center_v(K.drawn(Vector2(12, 16), func(c: Control):
			for yy in 3:
				for xx in 2:
					c.draw_circle(Vector2((3 + xx * 6) * K.S, (3 + yy * 5) * K.S), 1.5 * K.S, t.text2))))
	kids.append(K.expand(K.L(title, t.fb, 12, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"clip": true})))
	if buttons:
		for k in [["left", "Dock left"], ["float", "Pop out"], ["right", "Dock right"]]:
			kids.append(_button(t, k[0], k[0] == mode, k[1], on_mode))
	var bar := K.P({"fill": Color(t.bg.fill2, 0.95), "radius": 10, "top_hi": Color(t.accent, 0.3)}, K.HB(6, kids), [10, 2, 6, 2])
	bar.custom_minimum_size.y = STRIP_H * K.S
	bar.mouse_filter = Control.MOUSE_FILTER_STOP
	if floating:
		bar.mouse_default_cursor_shape = Control.CURSOR_MOVE
		bar.gui_input.connect(on_drag)
	return bar

# Bigger than the player's sheet's (a finger at the table): 34 × 24 units.
static func _button(t: Dictionary, kind: String, on: bool, tip: String, on_mode: Callable) -> Control:
	var col: Color = t.accent if on else t.text2
	var d := K.drawn(Vector2(20, 15), func(c: Control):
		var r := Rect2(Vector2(1, 1) * K.S, c.size - Vector2(2, 2) * K.S)
		match kind:
			"left": c.draw_rect(Rect2(r.position, Vector2(r.size.x * 0.4, r.size.y)), col)
			"right": c.draw_rect(Rect2(r.position + Vector2(r.size.x * 0.6, 0), Vector2(r.size.x * 0.4, r.size.y)), col)
			"float": c.draw_rect(Rect2(r.position + r.size * Vector2(0.28, 0.25), r.size * Vector2(0.45, 0.5)), col)
		c.draw_rect(r, col, false, 1.2 * K.S))
	var b := K.P({"fill": Color(t.accent, 0.18) if on else Color(t.bg.fill, 0.6), "radius": 6, "border": Color(t.accent, 0.35), "bw": 1.0}, K.center(d), [7, 4, 7, 4])
	b.custom_minimum_size = Vector2(34, 24) * K.S
	b.tooltip_text = tip
	K.on_tap(b, on_mode.bind(kind))
	b.mouse_filter = Control.MOUSE_FILTER_STOP
	return K.center_v(b)

# A drag on a floating part's strip: moves `node` (a Control in `host`), then saves where it was
# dropped. state: {} kept by the caller between events.
static func drag(ev: InputEvent, node: Control, host: Control, part: String, state: Dictionary, top: float) -> void:
	if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT:
		state["on"] = ev.pressed
		state["from"] = ev.global_position
		state["at"] = node.position
		if not ev.pressed:
			set_float_at(part, node.position / K.S)
	elif ev is InputEventMouseMotion and state.get("on", false):
		var at: Vector2 = state.at + ev.global_position - state.from
		node.position = clamp_at(at / K.S, node.size.x / K.S, host.size / K.S, top / K.S) * K.S
