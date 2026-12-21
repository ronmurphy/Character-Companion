# The DM's column (the user's pick, 2026-12-09: mockups/shots/app/dm-dock-plan.png and
# dm-turn-card.png). On a tablet or a computer (not phone mode, and at least MIN_H units tall) the
# turn order and the card share a column down one side of the map, docked left or right as one
# piece; the turn order takes the room its rows need, up to half, and the card the rest. Either part
# pops out to float where the DM drags it by its strip. On a phone, or a window too short for the
# column, the card floats (no dock controls). Saved on the device, like the player's sheet (ui/table.gd).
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

# "left" or "right" puts the part in the column on that side (the column is one piece: the other
# docked part goes too); "float" pops it out.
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
# docked), its title, and the dock controls in words (none on a phone: no column there). The UI
# audit #11 (the user's pick D, 2026-12-20: each strip had three icons, Dock left · Pop out · Dock
# right, six in a fight, their words only in tooltips a tablet never shows): the column's first
# strip has one "Dock ▾" (on_menu(chip): the map's menu, ui/map_view.gd dock_menu); the other
# docked strip none; a part popped out "Dock it" (on_mode(the column's side)).
# on_drag(event) for a press or move on the strip while floating.
static func strip(t: Dictionary, title: String, mode: String, on_mode: Callable, on_drag: Callable, buttons := true, on_menu := Callable()) -> Control:
	var kids := []
	var floating := mode == "float" or not buttons
	if floating:
		kids.append(K.center_v(K.drawn(Vector2(12, 16), func(c: Control):
			for yy in 3:
				for xx in 2:
					c.draw_circle(Vector2((3 + xx * 6) * K.S, (3 + yy * 5) * K.S), 1.5 * K.S, t.text2))))
	kids.append(K.expand(K.L(title, t.fb, 12, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"clip": true})))
	if buttons and mode == "float":
		var back := _button(t, "Dock it", func(): on_mode.call(side()))
		back.name = "DockIt"
		back.tooltip_text = "Back into the column"
		kids.append(K.center_v(back))
	elif buttons and on_menu.is_valid():
		# The button reaches its own tap through an array: a lambda keeps a local's value from when
		# it was made, so `menu` was still null in it, and the menu opened at the map's top left, far
		# from the chip (the user's test, 2026-12-20: "when the dock is on the right, the menu stays
		# on the left").
		var held := []
		var menu := _button(t, "Dock ▾", func(): on_menu.call(held[0]))
		held.append(menu)
		menu.name = "DockMenu"
		menu.tooltip_text = "The column's side, or a part popped out"
		kids.append(K.center_v(menu))
	var bar := K.P({"fill": Color(t.bg.fill2, 0.95), "radius": 10, "top_hi": Color(t.accent, 0.3)}, K.HB(6, kids), [10, 2, 6, 2])
	bar.custom_minimum_size.y = STRIP_H * K.S
	bar.mouse_filter = Control.MOUSE_FILTER_STOP
	if floating:
		bar.mouse_default_cursor_shape = Control.CURSOR_MOVE
		bar.gui_input.connect(on_drag)
	return bar

# A word button for the strip, big enough for a finger at the table (24 units tall).
static func _button(t: Dictionary, text: String, fn: Callable) -> Control:
	var b := K.P({"fill": Color(t.bg.fill, 0.6), "radius": 8, "border": Color(t.accent, 0.45), "bw": 1.0},
		K.L(text, t.fb, 12, t.accent, HORIZONTAL_ALIGNMENT_CENTER), [9, 3, 9, 3])
	b.custom_minimum_size.y = 24 * K.S
	K.on_tap(b, fn)
	b.mouse_filter = Control.MOUSE_FILTER_STOP
	return b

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
