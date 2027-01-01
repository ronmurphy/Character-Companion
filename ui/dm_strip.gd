# The DM's tools in a thin strip over the map (the user's pick A, 2026-12-10: mockups/shots/app/
# dm-strip-options.jpg, "a thin toolbar, like a floating strip that can be moved"): icons only;
# drag its dots to move it anywhere, dropped near an edge it docks there; remembered. Only the DM
# has it (the top bar's Tools chip). The tools (mockups/shots/app/walls-ways.jpg: the user's mix
# of B and D, and "not all rooms are squares"):
#   Box: drag corner to corner: four walls and a room.
#   Shape: tap corner after corner; back to the first corner closes a room of any shape; ✓ (or
#     the same corner again) ends a wall that isn't a room.
#   Round: drag from the middle out: a round room (a tower).
#   Door, Window: drag along a wall over the doorway, and the wall splits at the door frame (the
#     user's idea); a tap makes one a square wide, a tap on one turns it back into wall.
#   Erase: a wall, door or window tapped; a tap inside a room, away from its walls, takes the room.
#   Undo.
#   Furniture (the user's pick, 2026-12-27): its pictures along the bottom, a tap puts one down: ui/map_furnish.gd.
#   The wand, Walls from a colour copy (Ann's idea, 2026-12-21): ui/wall_copy.gd.
#   Fog (the user, 2026-12-10: "a simple reveal room button the dm can click on, I like how it is in
#     your mock up, middle of the defined room"; mockups/shots/app/fog-options.jpg A): Reveal in each
#     hidden room's middle, Hide in a revealed one's; a bar along the bottom: Fog on this map, Reveal
#     all, Hide all. Light: greyed until it's built.
# No tool picked, the map works as ever (tokens, door knobs). A tool picked, one finger draws and
# two fingers (or the mouse's wheel button) move the map; Shape and Erase take taps, so with them
# one finger still moves the map.
extends Control

const K := preload("res://ui/kit.gd")
const Walls := preload("res://core/walls.gd")
const Things := preload("res://core/things.gd")
const StartArea := preload("res://core/start_area.gd")
const Many := preload("res://ui/map_many.gd")
const MapNotes := preload("res://ui/map_notes.gd")
const MPhoto := preload("res://core/map_photo.gd")
const Veils := preload("res://core/veils.gd")
const Lying := preload("res://core/lying.gd")
const Shine := preload("res://core/shine.gd")
const SpellWalls := preload("res://core/spell_walls.gd")
const WallCopy := preload("res://ui/wall_copy.gd")
const Furnish := preload("res://ui/map_furnish.gd")
const PREFS := "user://app.cfg"
const NONE := Vector2(-99999, -99999)
const BTN := 42.0  # a button, in units: about a finger
const GAP := 7.0  # the line between two groups of tools: small, so one column still fits a laptop's window (tests/walls_check.gd)
# Docked, this far in from the screen's side: Android takes a drag that starts at the very edge for
# its own swipe (the user, 2026-12-10: "android reads it as, swipe right to hide").
const EDGE := 40.0
const TOOLS := ["box", "shape", "round", "merge", "", "door", "window", "", "handles", "erase", "undo", "", "snap", "", "light", "things", "fog", "nogo", "note", "", "copy"]
const SOON := []
const NAMES := {"box": "Box room", "shape": "Shape room", "round": "Round room", "merge": "Merge rooms", "door": "Door", "window": "Window",
	"handles": "Handles", "snap": "Snap to grid", "erase": "Erase", "undo": "Undo", "light": "Light", "things": "Furniture", "fog": "Fog", "nogo": "Map marks: no-go, rough ground, start area", "note": "Note", "copy": "Walls from a colour copy"}
const HOW := {
	"box": "Drag from corner to corner: four walls and a room.",
	"shape": "Tap corner after corner. Back to the first corner closes the room; End the wall (by the last corner) leaves it a wall.",
	"round": "Drag from the middle out: a round room, or a tower.",
	"merge": "Tap where two rooms overlap, or on the wall between two rooms side by side: they become one room.",
	"door": "Drag along a wall over the doorway: the wall splits there. A tap: a door a square wide; a tap on a door: wall again.",
	"window": "Drag along a wall: the wall splits there. A window stops a walk.",
	"handles": "Drag a wall's end (a square handle): the walls there follow. Let go near another end or on a wall: they join there.",
	"erase": "Tap a wall, door, window or piece of furniture. Tap inside a room, away from its walls, to take the room away.",
	"things": "Pick a piece below, then tap the map: it goes there. Drag a piece to move it, or its round handle to turn it; tap it for more. Paint and Fill an area put down many: a wood in one go.",
	"fog": "Rooms: tap Reveal in a room's middle, the players see that room; Hide covers it again. Explore: the fog lifts by itself wherever the players' tokens see. In Explore, Fog area (Box, Shape, Round or a loop below) fogs only what you draw, a grove in the woods: inside it the players see only as far as SEE says.",
	"light": "Tap a token: it carries the light picked below (again: out). Tap the floor: the light stays there; tap it to put it out, drag it to move it. Tap a campfire or a fireplace: out, or lit again.",
	"note": "Tap the map: a note there that only you see (never on the players' maps). Drag a note to move it; tap it to change it, delete it or hide them all.",
	"copy": "The walls an AI's colour copy shows. Nothing is kept until Use these.",
	"nogo": "Pick what to paint below. No-go (a river, a pit): monsters go round it, and only you see the red. Rough ground (rubble, thorns): each square costs everyone double. Start area: the players' tokens start on it, and only you see the green.",
}
# The Light tool (the user, 2026-12-10: "walls, doors, light sources"; mockups/shots/app/light-options.jpg).
const LIGHT_KINDS := ["torch", "lantern", "candle", "brazier"]
const PLACE_NAMES := {"day": "Daylight", "dim": "Dim", "dark": "Dark"}

# Pinned to the DM's column (the user's pick A, 2026-12-30: mockups/shots/app/dm-quick-tools-options.jpg): hold a tool here,
# and it stands in the column (ui/dm_rail.gd "Pin"), one tap in Play and in a fight, Tools opening with it; the same tap
# puts both away. Held there, it's off again. Not Undo and Snap: they do nothing with Tools closed.
const PIN_NAMES := {"box": "Box room", "shape": "Shape room", "round": "Round room", "merge": "Merge rooms", "door": "Doors", "window": "Windows",
	"handles": "Handles", "erase": "Erase", "light": "Light", "things": "Furniture", "fog": "Fog", "nogo": "Map marks", "note": "Map note", "copy": "Copy walls"}
const MOST_PINS := 4

var by_pin := false  # a pinned tool opened Tools: its next tap closes them
var mv
var for_map := ""  # the map it came out on
var tool := ""
var run: Array = []  # Shape: the corners so far (Vector2: grid corners, or anywhere with snap off)
var _run_walls: Array = []  # the walls this run drew (the room's, when it closes)
var hover := Vector2(-1, -1)  # the mouse on the map (screen), for Shape's line to it
var press := NONE  # a drawing drag: where it started (squares)
var now := NONE  # and where the finger is
var path := PackedVector2Array()  # Door, Window: the finger's way (squares)
var dock := "right"  # "left", "right", or "" (floating at pos)
var pos := Vector2(-1, -1)  # the strip's top-left when floating; its y when docked (units)
var _undo := []
var _strip: Control
var _tip: Control
var _end: Control
var _tip_tw: Tween
var _grab := false
var _grab_from := Vector2.ZERO
var _grab_at := Vector2.ZERO
var _two := false  # two columns: a short screen (a phone on its side)
# Snap to grid (the user, 2026-12-10, S1: "far more of a PC or laptop tool"): off, points go where
# they're put (to 1/20 of a square). On or off, a point near a wall's end lands on it.
var snap := true
var _grabbed: Array = []  # Handles: the wall ends being dragged, [wall, "a" | "b"]
var _grab_corners: Array = []  # and the room corners there, [room, index]
var _grab_moved := false
var _loose: Array = []  # the loose ends, worked out again when the walls change
var _loose_for = null
var _loose_n := -1
var _fog_bar: Control  # the Fog tool's bar along the bottom, or the Light tool's
var light_kind := "torch"  # the Light tool's light, for the next tap
var thing := "bed"  # the Furniture tool's piece, for the next tap
var many: Control  # its Paint and Fill (ui/map_many.gd)
var _light_grab := -1  # a light put down, being dragged (its index in rec.lights)
var _light_moved := false
var _pills_for := []  # the rooms' hash the Reveal buttons were worked out for
var _pills := []  # [room index, where (squares), shown]
# No-go (the user's pick A, 2026-12-10: mockups/shots/app/nogo-options.jpg, "paint the no-go squares";
# "it's blocks only" so nobody nit-picks pixels; monsters only: "we let them make their own
# mistakes"): drag over squares to paint them, or to take them off with Erase; 1 square or 3 × 3.
var nogo_erase := false
var nogo_brush := 1
# What the brush paints: "nogo", or "rough" (the user's pick A, 2026-12-25: mockups/shots/app/srd-batch2-options-ground.jpg;
# core/footing.gd: every square of it costs double), or "start" (the user's pick A, 2026-12-29: mockups/shots/app/start-area-options.jpg;
# core/start_area.gd: where the players' tokens start). Each is its key on the map's record.
var ground := "nogo"
# Fog areas (Gabe's grove; the user's pick A, 2026-12-15, mockups/shots/app/fog-area-options.jpg):
# in Explore, the Fog tool draws one with Box, Shape or Round (no walls), picked on its bar.
var fog_draw := ""
var copy: Control  # Walls from a colour copy: its steps, and the check on the map
var _nogo_painted := false  # this drag painted something (Undo saved once, the table told on release)
var _nogo_stroke := {}  # {square: true}, what it painted or took off so far

static func toggle(map_view) -> void:
	var have = map_view.get_node_or_null("DmStrip")
	if have != null:
		have.name = "DmStripClosing"
		have.queue_free()
		map_view.walls_edit = null
		map_view._canvas.queue_redraw()
		_pref_set("dm_strip_open", "")
		return
	var s: Control = load("res://ui/dm_strip.gd").new()
	s.name = "DmStrip"
	s.mv = map_view
	map_view.walls_edit = s
	map_view.add_child(s)
	s._build()
	_pref_set("dm_strip_open", "1")

static func pins() -> Array:
	return Array(_pref("dm_pins", "").split(",", false)).filter(func(k): return PIN_NAMES.has(k)).slice(0, MOST_PINS)

static func pin_set(map_view, k: String, on: bool) -> void:
	var l := pins().filter(func(x): return x != k)
	_pref_set("dm_pins", ",".join(l + ([k] if on else [])))
	if is_instance_valid(map_view.walls_edit):
		map_view.walls_edit.fill()
	map_view._rebuild_bar()

# A pinned tool's tap, in the column.
static func pin_tap(map_view, k: String) -> void:
	var s = map_view.walls_edit
	if is_instance_valid(s) and s.tool == k and s.by_pin:
		toggle(map_view)
	else:
		if not is_instance_valid(s):
			toggle(map_view)
			s = map_view.walls_edit
			s.by_pin = true
		s.pick(k)
	map_view._rebuild_bar()

# ...and its hold there.
static func pin_off(map_view, k: String) -> void:
	pin_set(map_view, k, false)
	map_view.map_note("%s is off the column. To pin it again, hold it in Tools." % PIN_NAMES[k], pin_set.bind(map_view, k, true), 6.0)

# Held in Tools.
func _pin_held(k: String) -> void:
	var on := not pins().has(k)
	if on and pins().size() >= MOST_PINS:
		_show_tip("%d tools are pinned, the most there's room for. Hold one of those with a gold dot to take it off." % MOST_PINS)
		return
	pin_set(mv, k, on)
	_show_tip(("%s is pinned: one tap %s, with Tools closed too. Hold it again to take it off." % [PIN_NAMES[k], "in the column on the left" if mv.rail_rect().size.x > 0 else "in •••"]) if on else "%s isn't pinned any more." % PIN_NAMES[k])

static func kept_open() -> bool:
	return _pref("dm_strip_open", "") == "1"

static func _pref(key: String, def: String) -> String:
	var cf := ConfigFile.new()
	cf.load(PREFS)
	return str(cf.get_value("app", key, def))

static func _pref_set(key: String, val: String) -> void:
	var cf := ConfigFile.new()
	cf.load(PREFS)
	cf.set_value("app", key, val)
	cf.save(PREFS)

# The map was drawn again (a move, a player who joined): the strip stays, with the tool, what was
# begun and the Undo, while it's the same map and this is still its DM.
func stays(rec: Dictionary) -> bool:
	return not rec.is_empty() and MPhoto.map_file(rec) == for_map and mv._dm_here()

func map_refreshed() -> void:
	_place()
	if tool == "fog":
		_fog_bar_show()  # how much has been seen

func _build() -> void:
	for_map = MPhoto.map_file(mv.current())
	K.full(self)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	many = Many.new().setup(self)
	add_child(many)
	var p := _pref("dm_strip", "right,-1").split(",")
	dock = p[0] if p[0] in ["left", "right"] else ""
	snap = _pref("dm_snap", "1") != "0"
	pos = Vector2(p[1].to_float() if p.size() > 2 else -1.0, p[p.size() - 1].to_float())
	fill()
	var place := func():
		if is_instance_valid(_strip):
			if _two_cols() != _two:
				fill()
			else:
				_place()
	mv.resized.connect(place)
	tree_exiting.connect(func():
		if mv.resized.is_connected(place):
			mv.resized.disconnect(place))

# ---------- the strip ----------

func fill() -> void:
	var t: Dictionary = mv.t
	if is_instance_valid(_strip):
		_strip.queue_free()
	var col := K.VB(0)
	_two = _two_cols()
	var grip := K.drawn(Vector2(BTN, 30), func(c: Control):
		for yy in 2:
			for xx in 3:
				c.draw_circle(Vector2(c.size.x / 2.0 + (xx - 1) * 7 * K.S, c.size.y / 2.0 + (yy - 0.5) * 7 * K.S), 2.1 * K.S, t.text2))
	grip.name = "Grip"
	grip.tooltip_text = "Drag to move; drop it at an edge to dock it there"
	grip.mouse_filter = Control.MOUSE_FILTER_STOP
	grip.mouse_default_cursor_shape = Control.CURSOR_MOVE
	grip.gui_input.connect(_on_grip)
	col.add_child(grip)
	var into: Container = col
	if _two:
		var gr := GridContainer.new()
		gr.columns = 2
		gr.add_theme_constant_override("h_separation", 0)
		gr.add_theme_constant_override("v_separation", 0)
		gr.mouse_filter = Control.MOUSE_FILTER_PASS
		col.add_child(gr)
		into = gr
	for k in TOOLS:
		if k == "":
			if not _two:
				col.add_child(K.drawn(Vector2(BTN, GAP), func(c: Control):
					c.draw_line(Vector2(9 * K.S, c.size.y / 2.0), Vector2(c.size.x - 9 * K.S, c.size.y / 2.0), Color(t.text2, 0.35), 1.0)))
			continue
		into.add_child(_btn(k))
	var st: Dictionary = (t.sheet as Dictionary).duplicate()
	st["radius"] = 14
	_strip = K.P(st, col, [3, 2, 3, 5])
	_strip.name = "Strip"
	_strip.mouse_filter = Control.MOUSE_FILTER_STOP
	_strip.gui_input.connect(_on_grip)  # its edges and gaps move it too, not only the dots
	add_child(_strip)
	_place.call_deferred()
	_show_tip()
	_fog_bar_show()

func _btn(k: String) -> Control:
	var t: Dictionary = mv.t
	var on := tool == k
	var soon := k in SOON
	var pinned := pins().has(k)
	var sb := StyleBoxFlat.new()
	sb.bg_color = t.accent
	sb.set_corner_radius_all(int(10 * K.S))
	var b := K.drawn(Vector2(BTN, BTN - 4), func(c: Control):
		if on:
			c.draw_style_box(sb, Rect2(Vector2(3, 1) * K.S, c.size - Vector2(6, 2) * K.S))
		var ink: Color = t.bg.fill2 if on else (Color(t.text2, 0.45) if soon else t.text)
		if k == "snap":
			ink = t.accent if snap else Color(t.text, 0.7)
			if snap:
				var ring := StyleBoxFlat.new()
				ring.draw_center = false
				ring.border_color = t.accent
				ring.set_border_width_all(int(maxf(1.0, 2 * K.S)))
				ring.set_corner_radius_all(int(10 * K.S))
				c.draw_style_box(ring, Rect2(Vector2(3, 1) * K.S, c.size - Vector2(6, 2) * K.S))
		icon(c, k, c.size / 2.0, 22 * K.S, ink, on)
		if k == "snap" and not snap:
			c.draw_line(c.size / 2.0 + Vector2(-11, 11) * K.S, c.size / 2.0 + Vector2(11, -11) * K.S, ink, 2 * K.S, true)
		if pinned:
			c.draw_circle(Vector2(c.size.x - 8 * K.S, 7 * K.S), 3 * K.S, t.bg.fill2 if on else t.accent))
	b.name = "Tool" + k.capitalize()
	b.tooltip_text = NAMES[k] + (" (coming soon)" if soon else "") + ((": on" if snap else ": off") if k == "snap" else "")
	K.on_tap(b, pick.bind(k))
	if PIN_NAMES.has(k):
		b.tooltip_text += "\nHold it to %s" % ("take it off the column" if pinned else "pin it to the column")
		K.on_hold(b, _pin_held.bind(k))
	b.mouse_filter = Control.MOUSE_FILTER_STOP
	return b

# The tools' little pictures (also the mock-up's).
static func icon(c: Control, k: String, m: Vector2, s: float, ink: Color, on := false) -> void:
	var w := maxf(1.5, s * 0.09)
	match k:
		"box":
			c.draw_rect(Rect2(m - Vector2(s * .4, s * .32), Vector2(s * .8, s * .64)), ink, false, w)
		"shape":
			var pts := PackedVector2Array([m + Vector2(-.1, -.42) * s, m + Vector2(.42, -.12) * s, m + Vector2(.26, .38) * s, m + Vector2(-.3, .3) * s, m + Vector2(-.44, -.06) * s])
			pts.append(pts[0])
			c.draw_polyline(pts, ink, w, true)
		"round":
			c.draw_arc(m, s * .4, 0, TAU, 28, ink, w, true)
		"loop":  # drawn round by hand, its end by its start
			var lp := PackedVector2Array()
			for i in 29:
				var a := deg_to_rad(-60.0 + i * 11.4)
				lp.append(m + Vector2(cos(a) * (.44 + .06 * sin(a * 3.0)), sin(a) * (.36 + .06 * cos(a * 2.0))) * s)
			c.draw_polyline(lp, ink, w, true)
			c.draw_circle(lp[lp.size() - 1], w * 1.3, ink)
		"merge":  # two boxes as one outline, the walls that went inside it faint
			var pts := PackedVector2Array()
			for v in [Vector2(-.42, -.36), Vector2(.12, -.36), Vector2(.12, -.06), Vector2(.42, -.06), Vector2(.42, .36), Vector2(-.12, .36), Vector2(-.12, .06), Vector2(-.42, .06)]:
				pts.append(m + v * s)
			pts.append(pts[0])
			c.draw_polyline(pts, ink, w, true)
			c.draw_polyline(PackedVector2Array([m + Vector2(-.12, .06) * s, m + Vector2(-.12, -.06) * s, m + Vector2(.12, -.06) * s]), Color(ink, 0.45), maxf(1.0, w * .7), true)
		"handles":  # a bent line with square handles
			var hp := [m + Vector2(-.4, .3) * s, m + Vector2(-.05, -.3) * s, m + Vector2(.4, .1) * s]
			c.draw_polyline(PackedVector2Array(hp), ink, w, true)
			for q in hp:
				c.draw_rect(Rect2(q - Vector2(s, s) * .1, Vector2(s, s) * .2), ink)
		"snap":  # a magnet
			c.draw_arc(m + Vector2(0, s * .04), s * .3, 0, PI, 16, ink, w * 1.5, true)
			for x in [-s * .3, s * .3]:
				c.draw_line(m + Vector2(x, s * .04), m + Vector2(x, -s * .34), ink, w * 1.5, true)
				c.draw_line(m + Vector2(x - s * .1, -s * .3), m + Vector2(x + s * .1, -s * .3), ink, w * 1.2, true)
		"door":
			var dc := ink if on else Color(0.4, 0.75, 1.0)
			c.draw_line(m - Vector2(s * .45, 0), m + Vector2(s * .45, 0), dc, w * 1.2, true)
			c.draw_circle(m, s * .15, dc)
		"window":
			var wc := ink if on else Color(0.55, 0.9, 0.95)
			for i in 3:
				var x := -s * .45 + i * s * .33
				c.draw_line(m + Vector2(x, 0), m + Vector2(x + s * .2, 0), wc, w * 1.2, true)
		"erase":
			c.draw_line(m - Vector2(s * .3, s * .3), m + Vector2(s * .3, s * .3), ink, w, true)
			c.draw_line(m + Vector2(-s * .3, s * .3), m + Vector2(s * .3, -s * .3), ink, w, true)
		"undo":
			c.draw_arc(m + Vector2(s * .03, s * .04), s * .33, deg_to_rad(200), deg_to_rad(470), 24, ink, w, true)
			var tip := m + Vector2(-s * .3, -s * .1)
			c.draw_colored_polygon(PackedVector2Array([tip + Vector2(-s * .14, -s * .06), tip + Vector2(s * .14, -s * .06), tip + Vector2(0, s * .18)]), ink)
		"light":
			c.draw_circle(m, s * .15, ink)
			for i in 8:
				var a := i * PI / 4.0
				c.draw_line(m + Vector2(cos(a), sin(a)) * s * .26, m + Vector2(cos(a), sin(a)) * s * .42, ink, w * .8, true)
		"nogo":  # a flag: Map marks (the user's pick A, 2026-12-29: mockups/shots/app/ground-tool-flag-options.jpg; a no-entry sign while it only had No-go)
			c.draw_line(m + Vector2(-.26, -.44) * s, m + Vector2(-.26, .46) * s, ink, w * 1.15, true)
			c.draw_colored_polygon(PackedVector2Array([m + Vector2(-.26, -.44) * s, m + Vector2(.42, -.17) * s, m + Vector2(-.26, .1) * s]), ink)
		"note":  # a card with lines of writing
			c.draw_rect(Rect2(m - Vector2(.32, .26) * s, Vector2(.64, .52) * s), ink, false, w)
			for i in 3:
				c.draw_line(m + Vector2(-.2, -.12 + i * .12) * s, m + Vector2(.2 - (.12 if i == 2 else 0.0), -.12 + i * .12) * s, ink, w * .8, true)
		"copy":  # a wand with sparks
			c.draw_line(m + Vector2(-.36, .4) * s, m + Vector2(.1, -.08) * s, ink, w * 1.7, true)
			for q in [[Vector2(.22, -.24), .17], [Vector2(-.14, -.3), .1], [Vector2(.36, .1), .1]]:
				var at: Vector2 = m + q[0] * s
				c.draw_line(at - Vector2(q[1] * s, 0), at + Vector2(q[1] * s, 0), ink, w * .8, true)
				c.draw_line(at - Vector2(0, q[1] * s), at + Vector2(0, q[1] * s), ink, w * .8, true)
		"things":  # a chair from the side
			for l in [[Vector2(-.24, -.42), Vector2(-.24, .42)], [Vector2(-.24, .06), Vector2(.26, .06)], [Vector2(.26, .06), Vector2(.26, .42)], [Vector2(-.24, -.36), Vector2(-.08, -.36)], [Vector2(-.24, -.18), Vector2(-.08, -.18)], [Vector2(-.08, -.42), Vector2(-.08, .06)]]:
				c.draw_line(m + l[0] * s, m + l[1] * s, ink, w * 1.15, true)
		"fog":
			c.draw_circle(m + Vector2(-.18, .04) * s, s * .17, ink)
			c.draw_circle(m + Vector2(.05, -.07) * s, s * .22, ink)
			c.draw_circle(m + Vector2(.24, .06) * s, s * .15, ink)
			c.draw_rect(Rect2(m + Vector2(-.35, .04) * s, Vector2(.74, .18) * s), ink)

# One column is taller than the map's height under the top bar: two.
func _two_cols() -> bool:
	var n := TOOLS.size() - TOOLS.count("")
	var one := (30.0 + n * (BTN - 4) + TOOLS.count("") * GAP + 7) * K.S
	return mv.size.y > 0 and one > mv.size.y - 64 * K.S

# Where the strip sits: docked at an edge (under the top bar, beside the DM's docked column), or
# where it was dropped; always on the screen.
func _place() -> void:
	if not is_instance_valid(_strip):
		return
	var sz := _strip.get_combined_minimum_size()
	_strip.size = sz
	var col: Rect2 = mv.column_rect() if mv.has_method("column_rect") else Rect2()
	var top := 52.0 * K.S
	var x := pos.x * K.S
	match dock:
		"left":
			x = EDGE * K.S
			var rail: Rect2 = mv.rail_rect() if mv.has_method("rail_rect") else Rect2()
			if rail.size.x > 0:
				x = maxf(x, rail.end.x + 8 * K.S)  # right of the DM's rail (ui/dm_rail.gd)
			if col.size.x > 0 and col.position.x < mv.size.x / 2.0:
				x = col.end.x + 8 * K.S
		"right":
			x = mv.size.x - sz.x - EDGE * K.S
			if col.size.x > 0 and col.position.x > mv.size.x / 2.0:
				x = col.position.x - sz.x - 8 * K.S
	var y := pos.y * K.S if pos.y >= 0 else top
	_strip.position = Vector2(clampf(x, 4 * K.S, maxf(4 * K.S, mv.size.x - sz.x - 4 * K.S)), clampf(y, 4 * K.S, maxf(4 * K.S, mv.size.y - sz.y - 4 * K.S)))
	_place_tip()
	_place_fog_bar()

func _on_grip(ev: InputEvent) -> void:
	if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT:
		_grab = ev.pressed
		_grab_from = ev.global_position
		_grab_at = _strip.position
		if not ev.pressed:
			drop()
		accept_event()
	elif ev is InputEventMouseMotion and _grab:
		var sz := _strip.size
		var to: Vector2 = _grab_at + ev.global_position - _grab_from
		_strip.position = Vector2(clampf(to.x, 0, maxf(0, mv.size.x - sz.x)), clampf(to.y, 0, maxf(0, mv.size.y - sz.y)))
		_place_tip()
		_place_fog_bar()
		accept_event()

# Let go: near an edge it docks there, else it floats where it is. Remembered on this device.
func drop() -> void:
	var x := _strip.position.x
	dock = "left" if x < (EDGE + 30) * K.S else ("right" if x + _strip.size.x > mv.size.x - (EDGE + 30) * K.S else "")
	pos = _strip.position / K.S
	_pref_set("dm_strip", "%s,%d,%d" % [dock, int(pos.x), int(pos.y)])
	_place()

# ---------- the bubble beside it: what the tool does ----------

func _hide_tip() -> void:
	if is_instance_valid(_tip):
		_tip.queue_free()
	_tip = null
	if _tip_tw != null and _tip_tw.is_valid():
		_tip_tw.kill()

func _show_tip(text := "") -> void:
	_hide_tip()
	if text == "" and (tool == "" or (tool == "copy" and not copy_check())):  # the wand's steps say it all
		return
	var t: Dictionary = mv.t
	var box := K.VB(3)
	if text != "":
		box.add_child(K.L(text, t.fb, 13, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	else:
		box.add_child(K.L(NAMES[tool], t.fb, 14, t.accent))
		box.add_child(K.L(many.says() if tool == "things" and many.how != "one" else HOW.get(tool, ""), t.fb, 12, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
		var moves := "Two fingers move the map." if drags() else "Drag to move the map."
		if pins().is_empty() and PIN_NAMES.has(tool):  # till they've done it once
			moves += " Hold this tool's button to pin it, one tap away in Play."
		box.add_child(K.L(moves, t.fb, 12, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
		if tool == "things":
			var n := Things.good(mv.current()).size()
			box.add_child(K.L("%d piece%s on this map." % [n, "" if n == 1 else "s"], t.fb, 12, t.text2))
		elif not (tool in ["nogo", "note", "copy"]):
			box.add_child(K.L(_fog_line() if tool == "fog" else Walls.summary(_list(), _rooms()), t.fb, 12, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	var st: Dictionary = (t.sheet as Dictionary).duplicate()
	st["radius"] = 10
	_tip = K.P(st, box, [10, 7, 10, 8])
	_tip.name = "Tip"
	_tip.custom_minimum_size.x = 230 * K.S
	_ignore(_tip)  # the map under it still takes the taps
	add_child(_tip)
	_place_tip.call_deferred()
	# It fades after a while, so it doesn't sit over the map; picking the tool again brings it back.
	_tip_tw = create_tween()
	_tip_tw.tween_interval(7.0 if text == "" else 3.0)
	_tip_tw.tween_property(_tip, "modulate:a", 0.0, 0.6)

static func _ignore(c: Node) -> void:
	if c is Control:
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for k in c.get_children():
		_ignore(k)

func _place_tip() -> void:
	if not is_instance_valid(_tip) or not is_instance_valid(_strip):
		return
	_tip.size = Vector2(_tip.custom_minimum_size.x, 0)
	var sz := _tip.get_combined_minimum_size()
	_tip.size = sz
	var y := _strip.position.y + 20 * K.S
	var b = _strip.find_child("Tool" + tool.capitalize(), true, false) if tool != "" else null
	if b != null:
		y = b.get_global_rect().position.y - get_global_rect().position.y
	if is_instance_valid(_fog_bar):
		# Above the tool's bar along the bottom (Fog, Light, No-go), not over its buttons.
		y = minf(y, mv.size.y - _fog_bar.get_combined_minimum_size().y - 12 * K.S - sz.y - 8 * K.S)
	var right_side: bool = _strip.position.x + _strip.size.x / 2.0 > mv.size.x / 2.0
	var x: float = _strip.position.x - sz.x - 8 * K.S if right_side else _strip.position.x + _strip.size.x + 8 * K.S
	_tip.position = Vector2(clampf(x, 4 * K.S, maxf(4 * K.S, mv.size.x - sz.x - 4 * K.S)), clampf(y, 4 * K.S, maxf(4 * K.S, mv.size.y - sz.y - 4 * K.S)))

# ---------- the tools ----------

func pick(k: String) -> void:
	if k == "undo":
		undo()
		return
	if k in SOON:
		_show_tip("%s: coming soon." % NAMES[k])
		return
	if k == "snap":
		snap = not snap
		_pref_set("dm_snap", "1" if snap else "0")
		fill()
		_show_tip("Snap to grid: on. Corners go on the grid." if snap else "Snap to grid: off. Points go where you put them; one near a wall's end lands on it.")
		return
	tool = "" if tool == k else k
	fog_draw = ""
	if tool != "" and tool != "fog" and mv != null and mv.has_method("is_3d") and mv.is_3d():
		mv.set_view_mode("2d")
		mv.map_note("Switched to 2D for drawing — tap View when done", Callable(), 4.0)
	if tool == "note" and MapNotes.hidden():
		MapNotes.set_hidden(false)  # the Note tool shows the DM's notes again
		mv._canvas.queue_redraw()
	_stop_run()
	cancel()
	many.close_card()
	Furnish.close(mv)
	fill()
	if pins().size() and mv != null and mv.has_method("_rebuild_bar"):
		mv._rebuild_bar.call_deferred()  # which pinned one is on

# Whether the map's taps and drags come here (a tool is picked), and whether a one-finger drag
# draws (else it moves the map).
func drawing() -> bool:
	return tool in ["box", "shape", "round", "merge", "door", "window", "handles", "erase", "fog", "light", "things", "nogo", "note", "copy"]

# Whether the colour copy's walls are up for the check (ui/map_view.gd draws those, not the map's own).
func copy_check() -> bool:
	return tool == "copy" and is_instance_valid(copy) and copy.checking()

# Whether a one-finger drag draws (else it moves the map): Handles only from a handle.
func drags() -> bool:
	return tool in ["box", "round", "door", "window", "nogo"] or (tool == "handles" and not _grabbed.is_empty()) or (tool == "light" and _light_grab >= 0) or area_way() in ["box", "round", "loop"] or painting()

# The Furniture tool's brush (ui/map_many.gd).
func painting() -> bool:
	return tool == "things" and many.how == "paint"

# How the Fog tool or the Furniture tool's Fill draws its area: "box", "shape", "round", "loop", or "".
func area_way() -> String:
	if tool == "things":
		return many.way if many.how == "fill" else ""
	return fog_draw if tool == "fog" else ""

func press_at(p: Vector2) -> void:
	press = mv.squares_at(p)
	now = press
	path = PackedVector2Array([press])
	if tool == "handles":
		_grab_end(press)
	if tool == "light":
		_light_grab = _light_near(press)
		if _light_grab >= 0 and Shine.cast_one(Walls.lights_of(mv.current())[_light_grab]):
			_light_grab = -1  # a player's spell stays where they cast it
		_light_moved = false
	if tool == "things":
		Furnish.close(mv)
		many.begin()
	_nogo_painted = false
	_nogo_stroke = {}

# A point as it lands: on a wall's end near it, else on the grid's corner (snap on) or where it
# is (to 1/20 of a square).
func pt(sq: Vector2, skip := []) -> Vector2:
	var e := Walls.end_near(_list(), sq, _near(), skip)
	if not is_nan(e.x):
		return e
	return Vector2(Walls.corner(sq)) if snap else sq.snapped(Vector2(0.05, 0.05))

# About 14 dots on the screen, in squares: how near "near" is.
func _near() -> float:
	var one: float = (mv._sq_px(Vector2(1, 0)) - mv._sq_px(Vector2.ZERO)).length()
	return clampf(14.0 * K.S / maxf(one, 1.0), 0.1, 0.45)

# Round: its middle and size from a drag (half squares with snap on).
func ring_of(a: Vector2, b: Vector2) -> Array:
	if snap:
		var o := (a * 2.0).round() / 2.0  # a corner or a square's middle
		return [o, snappedf(o.distance_to(b), 0.5)]
	var o2 := a.snapped(Vector2(0.05, 0.05))
	return [o2, snappedf(o2.distance_to(b), 0.05)]

func drag(p: Vector2) -> void:
	if press == NONE:
		return
	now = mv.squares_at(p)
	if not _grabbed.is_empty():
		if not _grab_moved:
			_push(["walls", "rooms"])
			_grab_moved = true
		_set_grab(pt(now, _grab_walls()))
	if _light_grab >= 0 and _light_grab < Walls.lights_of(mv.current()).size():
		if not _light_moved:
			_push(["lights"])
			_light_moved = true
		Walls.lights_of(mv.current())[_light_grab]["at"] = _light_spot(now)
	if tool == "nogo":
		# The squares between the last point and this one too (a quick drag skips squares).
		var last: Vector2 = path[path.size() - 1] if not path.is_empty() else now
		var n := maxi(1, ceili(last.distance_to(now) / 0.4))
		for k in range(1, n + 1):
			_nogo_paint(last.lerp(now, float(k) / n))
	if painting():
		many.paint(path[path.size() - 1] if not path.is_empty() else now, now)
	if path.is_empty() or path[path.size() - 1].distance_to(now) > 0.08:
		path.append(now)
	if press.distance_to(now) > 0.3:
		many.dim(true)
	mv._canvas.queue_redraw()

# A second finger came (the map moves, it isn't a drawing).
func cancel() -> void:
	if _grab_moved and not _grabbed.is_empty():
		_grabbed = []
		_grab_moved = false
		undo()  # a handle half-dragged goes back
	_grabbed = []
	_grab_corners = []
	_grab_moved = false
	_light_grab = -1
	_light_moved = false
	if _nogo_painted:
		_nogo_again()
		_nogo_painted = false
		_saved()  # a second finger mid-paint: what was painted stays (Undo takes it off)
	if is_instance_valid(many):
		many.end()
		many.dim(false)
	press = NONE
	now = NONE
	path = PackedVector2Array()
	if mv != null:
		mv._canvas.queue_redraw()

func release(p: Vector2) -> void:
	if press == NONE:
		return
	drag(p)
	if area_way() != "":
		_area_release()
	match tool:
		"box":
			var pts := Walls.box_pts(pt(press), pt(now))
			if pts.size():
				_room(pts)
		"round":
			var ro := ring_of(press, now)
			var pts := Walls.ring_pts(ro[0], ro[1])
			if pts.size():
				_room(pts)
		"door", "window":
			_push()
			if Walls.put_door(_list(), path, tool, snap):
				_saved()
			else:
				_undo.pop_back()
				_show_tip("Drag along a wall: the door goes in it.")
		"handles":
			_drop_grab(now)
		"light":
			if _light_moved:
				_saved()
		"nogo":
			if _nogo_painted:
				_nogo_again()
				_nogo_painted = false
				_saved()
				_fog_bar_show()
	cancel()

func _room(pts: PackedVector2Array) -> void:
	_push()
	var r := Walls.new_room(pts, _rooms())
	Walls.outline(_list(), pts, str(r.id))
	_rooms().append(r)
	_saved()

# A tap on the map (a screen point; not a drag).
func tap(p: Vector2) -> void:
	var sq: Vector2 = mv.squares_at(p)
	match tool:
		"note":
			MapNotes.edit(mv, "", sq)  # a new note there (a tap on a note opens that one: ui/map_notes.gd)
		"copy":
			if copy_check():
				copy.tap(p)
		"shape":
			_shape_tap(pt(sq))
		"handles":
			_show_tip(HOW.handles)
		"erase":
			var walls := _list()
			var i := Walls.at_point(walls, sq)
			if i >= 0:
				_push()
				walls.remove_at(i)
				Walls.drop_open_rooms(mv.current())  # a room mostly without walls now: no tint left
				_saved()
				return
			var th := Things.under(mv.current(), sq)
			if th >= 0:  # before the room it stands in
				_push(["things"])
				Things.of(mv.current()).remove_at(th)
				_saved()
				return
			var r := Walls.room_at(_rooms(), sq)
			var fa := Walls.fog_area_at(mv.current(), sq)
			if fa >= 0 and (r < 0 or absf(Walls._area(Walls.pts_of(Walls.fog_areas_of(mv.current())[fa]))) <= absf(Walls._area(Walls.pts_of(_rooms()[r])))):
				_area_remove(fa)  # a fog area (in a room: the smaller one goes)
				return
			if r >= 0:
				_push()
				Walls.remove_room(mv.current(), r)
				_saved()
				return
			# An area closed in by walls drawn bit by bit (not one room): the walls round it go.
			var g: Dictionary = mv.current().get("grid", {}) if mv.current().get("grid") is Dictionary else {}
			var area := Walls.region(walls, Vector2i(sq.floor()), int(g.get("across", 0)), int(g.get("down", 0)))
			if area.size():
				var gone := Walls.around(walls, area)
				if gone.size():
					_push()
					for w in gone:
						walls.erase(w)
					Walls.drop_open_rooms(mv.current())
					_saved()
					return
			_show_tip("Tap a wall, a piece of furniture, or inside a closed room.")
		"merge":
			var ids := Walls.merge_at(_rooms(), sq)
			if ids.size() < 2:
				if Walls.room_at(_rooms(), sq) < 0:
					# Walls with no room (drawn bit by bit): the closed-in area tapped joins the ones beside it.
					var g: Dictionary = mv.current().get("grid", {}) if mv.current().get("grid") is Dictionary else {}
					_push()
					if Walls.merge_area(_list(), Vector2i(sq.floor()), int(g.get("across", 0)), int(g.get("down", 0))) > 0:
						_saved()
						return
					_undo.pop_back()
				_show_tip("Tap where two rooms overlap, or on the wall between two rooms. A room inside a room stays its own.")
				return
			_push()
			var why := Walls.merge(mv.current(), ids)
			if why != "":
				_undo.pop_back()
				_show_tip(why)
				return
			_saved()
			var big := 0
			for r in _rooms():
				if r is Dictionary and str(r.get("id", "")) == ids[0]:
					big = (r.pts as Array).size()
			if big > Walls.MANY_PTS:
				_show_tip("Merged: a room of %d corners. A room can have %d; round rooms add many." % [big, Walls.MOST_PTS])
		"door", "window":
			_push()
			if Walls.put_door(_list(), PackedVector2Array([sq]), tool, snap):
				_saved()
			else:
				_undo.pop_back()
		"box", "round":
			_show_tip(HOW[tool])
		"fog":
			for ap in area_pills():
				if run.is_empty() and area_pill_rect(ap).grow(4 * K.S).has_point(p):
					_area_remove(ap[0])
					return
			if fog_draw == "shape":
				_area_tap(pt(sq))
				return
			if fog_draw != "":
				_show_tip({"box": "Drag from corner to corner: a fog area.", "round": "Drag from the middle out: a round fog area.", "loop": "Draw round it with your finger: a fog area."}[fog_draw])
				return
			if Walls.explore_on(mv.current()):
				_show_tip("Pick Box, Shape, Round or the loop by FOG AREA below, then draw: only the fog areas are fogged." if Walls.fog_areas_of(mv.current()).is_empty() else "The fog lifts by itself as the players see. Draw another fog area with Box, Shape, Round or the loop below.")
				return
			for pl in fog_pills():
				if pill_rect(pl).grow(4 * K.S).has_point(p):
					fog_flip(pl)
					return
			_show_tip("Draw rooms first (Box, Shape or Round): the fog reveals room by room." if _rooms().is_empty() else "Tap Reveal or Hide in a room's middle.")
		"light":
			_light_tap(p, sq)
		"things":
			if area_way() == "shape":
				many.close_card()
				_area_tap(pt(sq))
			elif painting():
				many.dab(sq)
			elif area_way() != "":
				_show_tip(many.says())
			else:
				Furnish.put(mv, thing, sq)  # (a tap on a piece never comes here: Furnish.press)
		"nogo":
			_nogo_painted = false
			_nogo_paint(sq)
			if _nogo_painted:
				_saved()
				_fog_bar_show()

func _shape_tap(cn: Vector2) -> void:
	if run.is_empty():
		run = [cn]
		_run_walls = []
	elif cn.distance_to(run[run.size() - 1]) < 0.01:
		end_run()  # the same corner again: the wall ends
		return
	elif cn.distance_to(run[0]) < 0.01 and run.size() >= 3:
		# Back to the first corner: the room closes.
		_push()
		_run_walls.append_array(Walls.add(_list(), Vector2(run[run.size() - 1]), Vector2(cn), "wall", ""))
		var pts := PackedVector2Array()
		for c in run:
			pts.append(Vector2(c))
		var r := Walls.new_room(pts, _rooms())
		for w in _run_walls:
			w["room"] = r.id
		_rooms().append(r)
		_stop_run()
		_saved()
		return
	else:
		_push()
		_run_walls.append_array(Walls.add(_list(), Vector2(run[run.size() - 1]), Vector2(cn), "wall", ""))
		run.append(cn)
		_saved()
	_end_chip()
	mv._canvas.queue_redraw()

func end_run() -> void:
	_stop_run()
	mv._canvas.queue_redraw()

func _stop_run() -> void:
	run = []
	_run_walls = []
	_end_chip()

# "End the wall" (with a tick), beside the run's last corner (it follows the map as it moves).
# An area's Shape (Fog, or furniture's Fill) has "Close it" there instead, from its third corner.
func _end_chip() -> void:
	var area := area_way() == "shape"
	var want := "" if run.size() < (3 if area else 2) else ("CloseArea" if area else "EndRun")
	if is_instance_valid(_end) and str(_end.name) != want:
		_end.queue_free()
		_end = null
	if want == "":
		return
	if not is_instance_valid(_end):
		var t: Dictionary = mv.t
		_end = mv._chip(K.HB(5, [K.center_v(K.icon("check", t.bg.fill2, 13)), K.L("Close it" if area else "End the wall", t.fb, 13, t.bg.fill2)]), _area_close if area else end_run, true)
		_end.name = want
		_end.mouse_filter = Control.MOUSE_FILTER_STOP
		add_child(_end)
	_place_end()

func _place_end() -> void:
	if not is_instance_valid(_end) or run.is_empty():
		return
	var at: Vector2 = mv._sq_px(Vector2(run[run.size() - 1]))
	var sz := _end.get_combined_minimum_size()
	_end.size = sz
	_end.position = Vector2(clampf(at.x + 14 * K.S, 4, maxf(4, mv.size.x - sz.x - 4)), clampf(at.y - sz.y - 14 * K.S, 4, maxf(4, mv.size.y - sz.y - 4)))

func _process(_dt: float) -> void:
	if is_instance_valid(_end):
		_place_end()
	if is_instance_valid(many):
		many.place()

# ---------- Fog: Reveal and Hide in each room's middle, and the bar along the bottom ----------

# The Fog tool's buttons: [room index, where (on the screen), shown, the rooms it reveals], one in
# each room's middle (a room inside a room has its own; the outer one's sits outside it). Rooms
# that are almost one (drawn again, or walls moved a little) share one (Walls.room_groups).
# px: a point in squares → on the screen, the 3D map's (its own older buttons had none of this: 2026-12-26); else this map's.
func fog_pills(px := Callable()) -> Array:
	if Walls.explore_on(mv.current()):
		return []  # Explore lifts by itself: no Reveal by hand
	var rooms := _rooms()
	var key := [rooms.hash()]
	if key != _pills_for:
		_pills_for = key
		_pills = []
		for g in Walls.room_groups(rooms):
			var i: int = g[0]
			var own := Walls.pts_of(rooms[i])
			var holes: Array = Walls.holes_of(rooms[i])
			for j in Walls.inner_rooms(rooms, i):
				if not (j in g):
					holes.append(Walls.pts_of(rooms[j]))
			_pills.append([i, Walls.middle(own, holes), rooms[i].get("shown", false) == true, g])
	return _pills.map(func(pl): return [pl[0], px.call(pl[1]) if px.is_valid() else mv._sq_px(pl[1]), pl[2], pl[3]])

# A tap on one of them: its room (and the same one drawn again) revealed, or hidden.
func fog_flip(pl: Array) -> void:
	_push()
	for ri in pl[3]:
		Walls.reveal(mv.current(), ri, not pl[2])
	_saved()
	if not pl[2] and not Walls.fog_on(mv.current()):
		_show_tip("Revealed. The fog is off on this map, so the players see it all: switch it on below.")

const PILL_PX := 13.0

# The fog areas' buttons, in Explore: [area index, where (on the screen)], one in each area's
# middle; a tap takes the area away (Undo puts it back).
const AREA_PILL := "Fog area  ✕"

func area_pills(px := Callable()) -> Array:  # px: as fog_pills
	if not Walls.explore_on(mv.current()):
		return []
	var out := []
	var areas := Walls.fog_areas_of(mv.current())
	for i in areas.size():
		if areas[i] is Dictionary:
			var pts := Walls.pts_of(areas[i])
			if pts.size() >= 3:
				out.append([i, px.call(area_top(pts)) if px.is_valid() else mv._sq_px(area_top(pts))])
	return out

# Where an area's button goes: the middle of its outline's top, so it covers no token inside
# (in its middle it hid a token's name in the grove).
static func area_top(pts: PackedVector2Array) -> Vector2:
	var top := INF
	for v in pts:
		top = minf(top, v.y)
	var xs := 0.0
	var n := 0
	for v in pts:
		if v.y - top < 0.01:
			xs += v.x
			n += 1
	return Vector2(xs / maxf(n, 1), top)

# Just above the outline's top; below it when that would be off the screen's top.
func area_pill_rect(ap: Array) -> Rect2:
	var tw := (mv.t.fb as Font).get_string_size(AREA_PILL, HORIZONTAL_ALIGNMENT_LEFT, -1, int(PILL_PX * K.S)).x
	var sz := Vector2(tw + 26 * K.S, 30 * K.S)
	var at := Vector2(ap[1])
	var y: float = at.y - sz.y - 3 * K.S
	if y < 4 * K.S:
		y = at.y + 3 * K.S
	return Rect2(Vector2(at.x - sz.x / 2.0, y), sz)

# ---------- An area drawn: Box, Shape, Round, or a loop round it with the finger ----------

# The Fog tool's areas and the Furniture tool's Fill both draw one here (the user, 2026-12-27: "you can use that code ... and it
# could apply kind of back to the fog tool").
const WAYS := ["box", "shape", "round", "loop"]

# Their four pictures to pick from. on: the one picked.
func area_chips(on: String, fn: Callable, nm: String) -> Array:
	var t: Dictionary = mv.t
	return WAYS.map(func(k):
		var ink: Color = t.bg.fill2 if on == k else t.text
		var ic := K.drawn(Vector2(22, 18), func(c: Control): icon(c, k, c.size / 2.0, c.size.y, ink))
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var kc: Control = mv._chip(ic, fn.bind(k), on == k)
		kc.name = nm + k
		kc.tooltip_text = {"box": "A box: drag corner to corner", "shape": "A shape: tap its corners", "round": "A round one: drag from the middle", "loop": "Any shape: draw round it with your finger"}[k]
		return kc)

# The finger's up after a drag.
func _area_release() -> void:
	var pts := PackedVector2Array()
	match area_way():
		"box":
			pts = Walls.box_pts(pt(press), pt(now))
		"round":
			var ro := ring_of(press, now)
			pts = Walls.ring_pts(ro[0], ro[1])
		"loop":
			pts = Walls.loop_pts(path)
			if pts.is_empty():
				_show_tip("Draw all the way round the area: its end joins its start.")
	if pts.size():
		_area_done(pts)

func _area_done(pts: PackedVector2Array) -> void:
	if tool == "fog":
		_fog_area(pts)
	else:
		many.area(pts)

# A fog area drawn: it fogs only inside it, with no walls.
func _fog_area(pts: PackedVector2Array) -> void:
	var rec: Dictionary = mv.current()
	if Walls.fog_areas_of(rec).size() >= Walls.FOG_AREAS_MOST:
		_show_tip("That's %d fog areas, the most a map can have." % Walls.FOG_AREAS_MOST)
		return
	var first := Walls.fog_areas_of(rec).is_empty()
	_push()
	if not (rec.get("fog_areas") is Array):
		rec["fog_areas"] = []
	rec.fog_areas.append(Walls.new_fog_area(pts))
	_saved()
	_fog_bar_show()
	_show_tip(("A fog area: now only the fog areas are fogged, the rest of the map shows. Inside one the players see %d ft (SEE below); it lifts as they see." if first else "Another fog area: the players see %d ft inside it.") % Walls.fog_see(rec))

# Shape for an area: tap corner after corner; Close it, the first one again or the last one
# again closes it (no walls).
func _area_tap(cn: Vector2) -> void:
	if run.is_empty():
		run = [cn]
		many.close_card()  # a new area is begun
	elif run.size() >= 3 and (cn.distance_to(run[0]) < 0.01 or cn.distance_to(run[run.size() - 1]) < 0.01):
		_area_close()
		return
	elif cn.distance_to(run[run.size() - 1]) >= 0.01:
		run.append(cn)
	_end_chip()
	mv._canvas.queue_redraw()

func _area_close() -> void:
	if run.size() < 3:
		return
	var pts := PackedVector2Array()
	for c in run:
		pts.append(Vector2(c))
	_stop_run()
	_area_done(pts)
	mv._canvas.queue_redraw()

func _area_remove(i: int) -> void:
	var areas := Walls.fog_areas_of(mv.current())
	if i < 0 or i >= areas.size():
		return
	_push()
	areas.remove_at(i)
	_saved()
	_fog_bar_show()
	_show_tip("Fog area taken away. Undo puts it back." if not areas.is_empty() else "The last fog area is gone: Explore fogs all of the map again. Undo puts it back.")

func _fog_draw_pick(k: String) -> void:
	fog_draw = "" if fog_draw == k else k
	if fog_draw != "" and mv != null and mv.has_method("is_3d") and mv.is_3d():
		mv.set_view_mode("2d")
		mv.map_note("Switched to 2D for drawing fog area — tap View when done", Callable(), 4.0)
	_stop_run()
	_fog_bar_show()
	mv._canvas.queue_redraw()
	if fog_draw != "":
		_show_tip({"box": "Fog area, Box: drag from corner to corner.", "shape": "Fog area, Shape: tap corner after corner, then Close it (or tap the first corner again).", "round": "Fog area, Round: drag from the middle out.", "loop": "Fog area: draw round it with your finger."}[fog_draw])

func _fog_see_set(f: int) -> void:
	_push()
	mv.current()["fog_see"] = f
	_saved()
	_fog_bar_show()
	_show_tip("In a fog area the players see %d ft." % f)

func pill_rect(pl: Array) -> Rect2:
	var f: Font = mv.t.fb
	var tw := f.get_string_size("Hide" if pl[2] else "Reveal", HORIZONTAL_ALIGNMENT_LEFT, -1, int(PILL_PX * K.S)).x
	var sz := Vector2(tw + 26 * K.S, 30 * K.S)
	return Rect2(Vector2(pl[1]) - sz / 2.0, sz)

func _fog_line() -> String:
	var n := 0
	for r in _rooms():
		if r is Dictionary and r.get("shown", false) == true:
			n += 1
	if Walls.areas_on(mv.current()):
		return "Fog areas: %d%% seen. Inside one the players see %d ft; it lifts as they see." % [roundi(Walls.seen_share(mv.current()) * 100.0), Walls.fog_see(mv.current())]
	if Walls.explore_on(mv.current()):
		return "Explore: %d%% of the map seen. It lifts as the players see." % roundi(Walls.seen_share(mv.current()) * 100.0)
	return "%d of %d rooms revealed. Fog is %s on this map." % [n, _rooms().size(), "on" if Walls.fog_on(mv.current()) else "off"]

# How wide a row will be: asked on the screen, since off it Godot leaves out its margins and gaps (a phone's rows ran off its side).
func wide(row: Control) -> float:
	add_child(row)
	var w := row.get_combined_minimum_size().x
	remove_child(row)
	return w

func _fog_bar_show() -> void:
	if is_instance_valid(_fog_bar):
		_fog_bar.queue_free()
	_fog_bar = null
	if tool == "copy":
		if not is_instance_valid(copy):
			copy = WallCopy.new().setup(self)
			add_child(copy)
		copy.open()
		return
	if is_instance_valid(copy):
		copy.close()
	if tool == "light":
		_light_bar_show()
		return
	if tool == "nogo":
		_nogo_bar_show()
		return
	if tool == "things":
		_things_bar_show()
		return
	# No 3D look chip while drawing (the UI audit's #15, pick B, 2026-12-20: it was one of four places
	# for a wall's look, and Tools draws in 2D, where no look shows): the map's look is View's, a
	# room's or a wall's its hold menu's (ui/map_menu.gd).
	if tool != "fog":
		return
	var t: Dictionary = mv.t
	var switch := func(on: bool) -> Control:
		var sw := K.drawn(Vector2(34, 20), func(c: Control):
			var sb := StyleBoxFlat.new()
			sb.bg_color = t.accent if on else Color(t.text2, 0.45)
			sb.set_corner_radius_all(int(c.size.y / 2.0))
			c.draw_style_box(sb, Rect2(Vector2.ZERO, c.size))
			var kr := c.size.y / 2.0 - 2.5 * K.S
			c.draw_circle(Vector2(c.size.x - c.size.y / 2.0 if on else c.size.y / 2.0, c.size.y / 2.0), kr, t.bg.fill2 if on else Color.WHITE))
		sw.mouse_filter = Control.MOUSE_FILTER_IGNORE
		return sw
	# FOG: Off · Rooms · Explore (Gabe's fog that lifts as the players see; the user's pick A,
	# 2026-12-14, mockups/shots/app/explore-fog-options.jpg). Rooms: Reveal all, Hide all,
	# Auto-reveal; Explore: how much is lifted, and Cover it all again.
	var rec: Dictionary = mv.current()
	var mode := "off" if not Walls.fog_on(rec) else ("explore" if Walls.explore_on(rec) else "rooms")
	var modes := K.HB(6, [K.center_v(K.L("FOG", t.fb, 11, t.text2))])
	modes.name = "FogSwitch"
	for m in [["off", "Off"], ["rooms", "Rooms"], ["explore", "Explore"]]:
		var mc: Control = mv._chip(K.L(m[1], t.fb, 13, t.bg.fill2 if mode == m[0] else t.text), _fog_mode.bind(m[0]), mode == m[0])
		mc.name = "Fog_" + m[0]
		modes.add_child(mc)
	modes.get_child(3).tooltip_text = "The whole map in fog; it lifts wherever the players' tokens see, and stays lifted"
	var chips := [modes]
	if mode == "rooms":
		chips.append_array([
			mv._chip(K.L("Reveal all", t.fb, 13, t.text), _fog_all.bind(true)),
			mv._chip(K.L("Hide all", t.fb, 13, t.text), _fog_all.bind(false)),
			mv._chip(K.HB(8, [K.center_v(K.L("Auto-reveal", t.fb, 13, t.text)), K.center_v(switch.call(mv.auto_reveal()))]), _auto_switch)])
		chips[1].name = "RevealAll"
		chips[2].name = "HideAll"
		chips[3].name = "AutoReveal"
		chips[3].tooltip_text = "A player walking into a hidden room reveals it for everyone"
	var chips2 := []  # Explore: the fog areas' row
	if mode == "explore":
		var cover: Control = mv._chip(K.L("Cover it all again", t.fb, 13, t.text), _cover_all)
		cover.name = "CoverAll"
		var seen := K.L(("%d%% of the fog seen" if Walls.areas_on(rec) else "%d%% seen") % roundi(Walls.seen_share(rec) * 100.0), t.fb, 12, t.text2)
		seen.name = "SeenShare"
		chips.append_array([K.center_v(seen), cover])
		# FOG AREA: Box, Shape, Round (Gabe's grove) and the loop, and how far the players see in one.
		var shapes := K.HB(6, [K.center_v(K.L("FOG AREA", t.fb, 11, t.text2))])
		shapes.name = "FogAreaDraw"
		for kc in area_chips(fog_draw, _fog_draw_pick, "FogArea_"):
			shapes.add_child(kc)
		chips2.append(shapes)
		if Walls.areas_on(rec):
			var see := K.HB(6, [K.center_v(K.L("SEE", t.fb, 11, t.text2))])
			see.name = "FogSee"
			for f in Walls.FOG_SEES:
				var on: bool = Walls.fog_see(rec) == f
				var fc: Control = mv._chip(K.L("%d ft" % f, t.fb, 13, t.bg.fill2 if on else t.text), _fog_see_set.bind(f), on)
				fc.name = "FogSee_%d" % f
				see.add_child(fc)
			see.tooltip_text = "How far the players see inside a fog area"
			chips2.append(see)
	var room: float = mv.size.x - (_strip.size.x if is_instance_valid(_strip) else 0.0) - mv.rail_rect().size.x - 60 * K.S
	var lines := []  # each row as wide as it fits, else its chips one above the other (a phone)
	for list in [chips, chips2]:
		if list.is_empty():
			continue
		var hb: Control = K.HB(8, list)
		if wide(hb) > room:
			for ch in list:
				hb.remove_child(ch)
			hb.queue_free()
			lines.append_array(list)
		else:
			lines.append(hb)
	var row: Control = lines[0] if lines.size() == 1 else K.VB(6, lines)
	row.name = "FogBar"
	_fog_bar = row
	add_child(row)
	_place_fog_bar.call_deferred()

# Along the map's bottom edge, beside the strip.
func _place_fog_bar() -> void:
	if is_instance_valid(copy):
		copy.place()  # the wand's steps card goes with the strip
	if not is_instance_valid(_fog_bar) or not is_instance_valid(_strip):
		return
	_fog_bar.size = Vector2.ZERO
	var sz := _fog_bar.get_combined_minimum_size()
	_fog_bar.size = sz
	var right_side: bool = _strip.position.x + _strip.size.x / 2.0 > mv.size.x / 2.0
	var x: float = _strip.position.x - sz.x - 10 * K.S if right_side else _strip.position.x + _strip.size.x + 10 * K.S
	var y := maxf(4 * K.S, mv.size.y - sz.y - 12 * K.S)
	# Right of the DM's rail when it reaches down this far.
	var rr: Rect2 = mv.rail_rect()
	var lo: float = rr.end.x + 8 * K.S if rr.size.x > 0 and rr.end.y > y else 4 * K.S
	x = clampf(x, lo, maxf(lo, mv.size.x - sz.x - 4 * K.S))
	# Not over the 3D view's own buttons (2D, turn, tilt, zoom): left of them, or above where there's no room (the user's
	# Christmas, 2026-12-27: it lay on "2D", the way back to painting).
	var pad: Rect2 = mv.cam_pad_rect()
	if pad.size.x > 0 and pad.grow(8 * K.S).intersects(Rect2(x, y, sz.x, sz.y)):
		if pad.position.x - 10 * K.S - sz.x >= lo:
			x = pad.position.x - 10 * K.S - sz.x
		else:
			y = maxf(4 * K.S, pad.position.y - 8 * K.S - sz.y)
			lo = rr.end.x + 8 * K.S if rr.size.x > 0 and rr.end.y > y else 4 * K.S
			x = clampf(x, lo, maxf(lo, mv.size.x - sz.x - 4 * K.S))
	_fog_bar.position = Vector2(x, y)

func _fog_switch() -> void:
	var rec: Dictionary = mv.current()
	_push()
	rec["fog"] = not Walls.fog_on(rec)
	_saved()
	_fog_bar_show()
	_show_tip("Fog on: the players see only the rooms you reveal." if rec.fog else "Fog off: the players see the whole map.")

# Off · Rooms · Explore.
func _fog_mode(m: String) -> void:
	var rec: Dictionary = mv.current()
	if m != "explore":
		fog_draw = ""
		_stop_run()
	_push()
	rec["fog"] = m != "off"
	rec["explore"] = m == "explore"
	_saved()
	_fog_bar_show()
	_show_tip({"off": "Fog off: the players see the whole map.",
		"rooms": "Fog by rooms: the players see only the rooms you reveal.",
		"explore": "Explore: the whole map starts in fog. It lifts wherever the players' tokens see (their light, darkvision, or line of sight in daylight) and stays lifted."}[m])

# Explore's fog back over the whole map; it lifts again round the tokens as the players see.
func _cover_all() -> void:
	_push()
	Walls.cover_all(mv.current())
	_saved()
	_fog_bar_show()
	_show_tip("Covered again: the fog lifts as the players see.")

# Auto-reveal (map_view auto_reveal): the DM's own setting, on this device.
func _auto_switch() -> void:
	var on: bool = not mv.auto_reveal()
	mv.set_auto_reveal(on)
	mv._auto_key = []
	_fog_bar_show()
	mv._canvas.queue_redraw()
	_show_tip("Auto-reveal on: a player walking into a hidden room reveals it for everyone (Undo on its note hides it again)." if on else "Auto-reveal off: you reveal the rooms yourself.")

func _fog_all(on: bool) -> void:
	if _rooms().is_empty():
		_show_tip("Draw rooms first (Box, Shape or Round): the fog reveals room by room.")
		return
	_push()
	Walls.reveal_all(mv.current(), on)
	_saved()

# ---------- the Light tool ----------

# THE PLACE: Daylight · Dim · Dark; A LIGHT: Torch 20/40 · Lantern 30/60 · Candle 5/10 · Brazier 10/20;
# DARKVISION: Rules · 10 ft (core/walls.gd dv_mode; the user, 2026-12-10, mockups/shots/app/
# darkvision-options.jpg: D by default, C the DM's switch).
func _light_bar_show() -> void:
	var t: Dictionary = mv.t
	var rec: Dictionary = mv.current()
	var place := Walls.place(rec)
	var chip := func(text: String, on: bool, fn: Callable, nm: String) -> Control:
		var c: Control = mv._chip(K.L(text, t.fb, 13, t.bg.fill2 if on else t.text), fn, on)
		c.name = nm
		return c
	var places := [K.center_v(K.L("THE PLACE", t.fb, 10, t.text2))]
	for k in Walls.PLACES:
		places.append(chip.call(PLACE_NAMES[k], place == k, _set_place.bind(k), "Place" + PLACE_NAMES[k]))
	var kinds := [K.center_v(K.L("A LIGHT", t.fb, 10, t.text2))]
	for k in LIGHT_KINDS:
		var sz: Array = Walls.LIGHTS[k]
		kinds.append(chip.call("%s %d/%d" % [k.capitalize(), sz[0], sz[1]], light_kind == k, _set_kind.bind(k), "Light" + k.capitalize()))
	var dv := Walls.dv_mode(rec)
	var dvs := [K.center_v(K.L("DARKVISION", t.fb, 10, t.text2)), chip.call("Rules", dv == "rules", _set_dv.bind("rules"), "DvRules"),
		chip.call("10 ft", dv == "short", _set_dv.bind("short"), "DvShort")]
	var rows := [K.HB(6, places), K.HB(6, kinds)]
	var room: float = mv.size.x - (_strip.size.x if is_instance_valid(_strip) else 0.0) - mv.rail_rect().size.x - 60 * K.S
	if wide(rows[1]) > room:
		# A phone: the lights two by two.
		var two := K.VB(6, [])
		var l1: Array = kinds.slice(0, 3)
		var l2: Array = [K.L("", t.fb, 10, t.text2)] + kinds.slice(3)
		for r in [l1, l2]:
			for c in r:
				if c.get_parent() != null:
					c.get_parent().remove_child(c)
			two.add_child(K.HB(6, r))
		rows[1].queue_free()
		rows[1] = two
	rows.append(K.HB(6, dvs))
	rows.append_array(_veil_rows(chip, room))
	var col := K.VB(6, rows)
	var st: Dictionary = (t.sheet as Dictionary).duplicate()
	st["radius"] = 12
	var bar: Control = K.P(st, col, [10, 8, 10, 8])
	bar.name = "LightBar"
	bar.mouse_filter = Control.MOUSE_FILTER_STOP
	_fog_bar = bar
	add_child(bar)
	_place_fog_bar.call_deferred()

# A SPELL: Darkness · Fog Cloud · Silence, put on the table's map by the DM's hand (an item's, a trap's, a creature with no
# stat block); ON THE MAP: whoever cast them, a tap takes one off (its caster left, a wind blew the fog away).
func _veil_rows(chip: Callable, room: float) -> Array:
	var t: Dictionary = mv.t
	var net = load("res://core/table_net.gd").running(mv.get_tree()) if mv.is_inside_tree() else null
	if net == null or net.role == "" or not net.map_here() or not net.is_dm() or MPhoto.map_file(mv.current()) != net.shared_file:
		return []
	var row := K.flow(6, 6)
	row.custom_minimum_size.x = minf(room, 420 * K.S)
	row.add_child(K.center_v(K.L("A SPELL", t.fb, 10, t.text2)))
	for n in Veils.SPELLS:
		row.add_child(chip.call(n, false, _veil_put.bind(n), "Veil" + str(n).replace(" ", "")))
	row.add_child(chip.call("A wall…", _walls_out, func():
		_walls_out = not _walls_out
		_fill_bar_again(), "VeilWalls"))
	var out := [row]
	if _walls_out:
		var wr := K.flow(6, 6)
		wr.custom_minimum_size.x = row.custom_minimum_size.x
		wr.add_child(K.center_v(K.L("A WALL", t.fb, 10, t.text2)))
		for n in SpellWalls.KINDS:
			wr.add_child(chip.call(n, false, _wall_put.bind(n), "Wall" + str(n).replace(" ", "")))
		out.append(wr)
	var on: Array = Veils.of(mv.current())
	var lie: Array = Lying.lines(load("res://core/table_net.gd").running(mv.get_tree())) if mv.is_inside_tree() and load("res://core/table_net.gd").running(mv.get_tree()) != null else []
	if on.size() + lie.size():
		var up := K.flow(6, 6)
		up.custom_minimum_size.x = row.custom_minimum_size.x
		up.add_child(K.center_v(K.L("ON THE MAP", t.fb, 10, t.text2)))
		for v in on:
			up.add_child(chip.call(Veils.title(v, mv._tokens()) + "  ✕", false, _veil_off.bind(str(v.id), Veils.title(v, mv._tokens())), "VeilOff"))
		for e in lie:  # a player's Web, Cloudkill… (core/lying.gd): a monster's ends on its card
			var said := "%s · %s" % [str(e.name), str(e.get("who", ""))]
			up.add_child(chip.call(said + "  ✕", false, _veil_off.bind(str(e.id), said), "LyingOff"))
		out.append(up)
	return out

var _walls_out := false  # the walls' own row in the Light tool

func _fill_bar_again() -> void:
	_veils_again()

func _wall_put(n: String) -> void:
	load("res://ui/dm_cast.gd").by_hand(mv, n)

func _veil_put(n: String) -> void:
	load("res://ui/dm_cast.gd").by_hand(mv, n)

# One of the DM's own is up (ui/dm_cast.gd by_hand): how to take it off, and the bar's list again.
func put_up(said: String) -> void:
	_walls_out = false
	if said != "":
		_show_tip(said + " Tap its name below to take it off.")
	_veils_again()

func _veil_off(id: String, said: String) -> void:
	load("res://core/table_net.gd").running(mv.get_tree()).veil_off(id)
	_show_tip("%s: off the map." % said)
	_veils_again()

# The Light bar's list again: now, and once the host has answered (a DM who joined as a guest), then only if it changed,
# so a finger on the bar keeps its button.
func _veils_again() -> void:
	if not is_inside_tree():
		return
	if tool == "light":
		_fog_bar_show()
	var was := [str(Veils.of(mv.current()))]
	for wait in [0.3, 1.0]:
		get_tree().create_timer(wait).timeout.connect(func():
			if not is_instance_valid(self) or tool != "light":
				return
			var now := str(Veils.of(mv.current()))
			if now != was[0]:
				was[0] = now
				_fog_bar_show())

# ---------- the Furniture tool ----------

# Its pictures (core/things.gd GROUPS): a row each for Indoors, Outdoors and Fires; a phone held upright, as many in a row
# as fit; one held sideways, a single row that scrolls, so the map stays in sight.
func _things_bar_show() -> void:
	var t: Dictionary = mv.t
	var room: float = mv.size.x - (_strip.size.x if is_instance_valid(_strip) else 0.0) - mv.rail_rect().size.x - 60 * K.S
	var one := 48.0 * K.S  # a picture and its gap
	var pic := func(k: String) -> Control: return Furnish.cell(mv, k, _thing_pick, false, many.ticked().has(k))
	var body: Control
	var low: bool = mv.size.y < 520 * K.S
	var tops: Array = many.rows(room - 20 * K.S, low)
	if low:
		tops = [_side_row(tops[0], room, "HowScroll")]
		var row := K.HB(4)
		for g in Things.GROUPS:
			for k in g[1]:
				row.add_child(pic.call(k))
		body = _side_row(row, room, "PieceScroll")
	elif room < one * int(Things.GROUPS.map(func(g): return g[1].size()).max()) + 100 * K.S:
		var gr := GridContainer.new()
		gr.columns = clampi(int((room - 20 * K.S) / one), 3, 15)
		gr.add_theme_constant_override("h_separation", int(4 * K.S))
		gr.add_theme_constant_override("v_separation", int(4 * K.S))
		for g in Things.GROUPS:
			for k in g[1]:
				gr.add_child(pic.call(k))
		body = gr
	else:
		var rows := K.VB(5)
		for g in Things.GROUPS:
			var head := K.L(str(g[0]).to_upper(), t.fb, 11, t.text2)
			head.custom_minimum_size.x = 76 * K.S
			var row := K.HB(4, [K.center_v(head)])
			for k in g[1]:
				row.add_child(pic.call(k))
			rows.add_child(row)
		body = rows
	var st: Dictionary = (t.sheet as Dictionary).duplicate()
	st["radius"] = 12
	var bar: Control = K.P(st, K.VB(6, tops + [body]), [10, 8, 10, 8])
	bar.name = "ThingsBar"
	bar.mouse_filter = Control.MOUSE_FILTER_STOP
	_fog_bar = bar
	add_child(bar)
	_place_fog_bar.call_deferred()

var _side := {}  # where each row that scrolls sideways was

# A row that scrolls sideways where it's wider than the room (a phone held sideways).
func _side_row(row: Control, room: float, nm: String) -> Control:
	var w := wide(row)
	var sc := ScrollContainer.new()
	sc.name = nm
	sc.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	sc.add_child(row)
	sc.custom_minimum_size = Vector2(minf(w, maxf(144 * K.S, room - 20 * K.S)), row.get_combined_minimum_size().y)
	var at := int(_side.get(nm, 0))
	sc.ready.connect(func(): sc.set_deferred("scroll_horizontal", at))
	sc.get_h_scroll_bar().value_changed.connect(func(v): _side[nm] = int(v))
	return sc

func _thing_pick(k: String) -> void:
	if many.how != "one":
		many.tick(k)
		return
	thing = k
	Furnish.close(mv)
	_fog_bar_show()
	_show_tip("%s: tap the map to put one down." % Things.ALL[k].name)

# ---------- No-go squares ----------

# The brush at a point (squares): its square (3 × 3 round it) painted, or taken off with Erase. The
# first change of a stroke saves Undo.
func _nogo_paint(sq: Vector2) -> void:
	var rec: Dictionary = mv.current()
	var g: Dictionary = rec.get("grid", {}) if rec.get("grid") is Dictionary else {}
	var across := int(g.get("across", 0))
	var down := int(g.get("down", 0))
	var at := Vector2i(sq.floor())
	if _nogo_painted:
		_nogo_again()
	else:
		_nogo_stroke = {}  # a new stroke: the last one's squares aren't its own
	var set := _ground_set()
	var r := (nogo_brush - 1) / 2
	var changed := false
	for dx in range(-r, r + 1):
		for dy in range(-r, r + 1):
			var q := at + Vector2i(dx, dy)
			if q.x < 0 or q.y < 0 or (across > 0 and q.x >= across) or (down > 0 and q.y >= down):
				continue
			if nogo_erase == set.has(q):
				if not changed and not _nogo_painted:
					_push([ground])
				changed = true
				_nogo_stroke[q] = true
				if nogo_erase:
					set.erase(q)
				else:
					set[q] = true
	if not changed:
		return
	_nogo_painted = true
	_nogo_put(set)

func _nogo_put(set: Dictionary) -> void:
	var list := []
	for q in set:
		list.append([q.x, q.y])
	if list.size() > Walls.NOGO_MOST:
		list.resize(Walls.NOGO_MOST)
	mv.current()[ground] = list
	mv._canvas.queue_redraw()

# The map came anew from the table in the middle of a stroke (ui/map_many.gd _again): the stroke so far is painted on it too.
func _nogo_again() -> void:
	var set := _ground_set()
	var lost := _nogo_stroke.keys().filter(func(q): return set.has(q) == nogo_erase)
	if lost.is_empty() or set.size() >= Walls.NOGO_MOST:
		return
	for q in lost:
		if nogo_erase:
			set.erase(q)
		else:
			set[q] = true
	_nogo_put(set)

func _ground_set() -> Dictionary:
	return Walls.nogo_of({"nogo": mv.current().get(ground)})

# How many players the start area is for: those at the table, else the party the DM last had (core/enc_budget.gd); 0: nobody knows.
func _party_n() -> int:
	var net = mv.TableNet.running(mv.get_tree())
	if net != null and str(net.role) != "" and net.is_dm():
		var n: int = net.party_list(true).filter(func(d): return not net.is_tester(str(d))).size()
		if n > 0:
			return n
	var p: Dictionary = load("res://core/enc_budget.gd").party(null)
	return int(p.players) if str(p.from) != "" else 0

# The players' tokens on this map that aren't in its start area, while it's the table's and no fight is on.
func _strays() -> int:
	var net = mv.TableNet.running(mv.get_tree())
	if net == null or str(net.role) == "" or not net.is_dm() or net.in_fight() or not mv._table_map(mv.current()):
		return 0
	return net._start_old(mv.current()).filter(func(tk): return net.role == "guest" or net.present(tk)).size()

func _bring_here() -> void:
	var net = mv.TableNet.running(mv.get_tree())
	if net != null:
		net.start_answer("yes")
		_fog_bar_show.call_deferred()

func _nogo_bar_show() -> void:
	var t: Dictionary = mv.t
	var chip := func(text: String, on: bool, fn: Callable, nm: String) -> Control:
		var c: Control = mv._chip(K.L(text, t.fb, 13, t.bg.fill2 if on else t.text), fn, on)
		c.name = nm
		return c
	var n: int = _ground_set().size()
	var chips := [chip.call("Paint", not nogo_erase, _nogo_mode.bind(false), "NogoPaint"), chip.call("Erase", nogo_erase, _nogo_mode.bind(true), "NogoErase"),
		chip.call("1 square", nogo_brush == 1, _nogo_size.bind(1), "NogoOne"), chip.call("3 × 3", nogo_brush == 3, _nogo_size.bind(3), "NogoThree"),
		chip.call("Clear all", false, _nogo_clear, "NogoClear")]
	var row: Control = K.HB(8, chips)
	var room: float = mv.size.x - (_strip.size.x if is_instance_valid(_strip) else 0.0) - mv.rail_rect().size.x - 60 * K.S
	var bar: Control
	if row.get_combined_minimum_size().x > room:
		# A phone: two rows.
		for c in chips:
			row.remove_child(c)
		row.queue_free()
		bar = K.VB(6, [K.HB(8, chips.slice(0, 2)), K.HB(8, chips.slice(2))])
	else:
		bar = row
	var says := "%d square%s" % [n, "" if n == 1 else "s"]
	var ink: Color = t.text2
	if ground == "start":
		# One square a player (the user, 2026-12-29: "large enough for all player tokens to fit 1 per square"): in red till it is.
		var has := StartArea.room(mv.current(), _party_n())
		says = has.text
		if has.short > 0:
			ink = t.danger
	var cnt := K.L(says, t.fb, 13, ink)
	cnt.name = "NogoCount"
	var says_on := K.P({"fill": Color(t.bg.fill2, 0.9), "radius": 10}, cnt, [8, 3, 8, 3])  # readable on any map
	says_on.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var kinds := [chip.call("No-go", ground == "nogo", _ground_pick.bind("nogo"), "GroundNogo"),
		chip.call("Rough ground", ground == "rough", _ground_pick.bind("rough"), "GroundRough"),
		chip.call("Start area", ground == "start", _ground_pick.bind("start"), "GroundStart")]
	var top: Control = K.HB(8, kinds + [K.center_v(says_on)])
	var rows := [top, bar]
	if top.get_combined_minimum_size().x > room:
		top.remove_child(says_on)  # a phone, or a long count: over the brushes
		rows = [says_on, top, bar]
	if ground == "start" and n > 0 and _strays() > 0:
		rows.append(K.HB(8, [chip.call("Move the players here", false, _bring_here, "StartBring")]))
	var all := K.VB(6, rows)
	all.name = "FogBar"
	_fog_bar = all
	add_child(all)
	_place_fog_bar.call_deferred()

func _ground_pick(k: String) -> void:
	ground = k
	_fog_bar_show()
	mv._canvas.queue_redraw()
	_show_tip({"rough": "Rough ground: every square costs double, for the players and the monsters. Everyone sees it.",
		"start": "Start area: the players' tokens start on the green squares, one on each. Only you see them."}.get(k, "No-go: monsters go round these. Players can still walk there, and never see the red."))

func _nogo_mode(erase: bool) -> void:
	nogo_erase = erase
	_fog_bar_show()
	if ground == "rough":
		_show_tip("Erase: drag over rough ground to clear it." if erase else "Paint: drag over the rough ground.")
	elif ground == "start":
		_show_tip("Erase: drag over green squares to take them off." if erase else "Paint: drag over the squares the players start on.")
	else:
		_show_tip("Erase: drag over red squares to take them off." if erase else "Paint: drag over squares monsters must go round.")

func _nogo_size(n: int) -> void:
	nogo_brush = n
	_fog_bar_show()

func _nogo_clear() -> void:
	if _ground_set().is_empty():
		_show_tip({"rough": "No rough ground on this map.", "start": "No start area on this map."}.get(ground, "No no-go squares on this map."))
		return
	_push()
	mv.current()[ground] = []
	_saved()
	_fog_bar_show()
	_show_tip("%s gone (Undo brings it back)." % {"rough": "All the rough ground is", "start": "The start area is"}.get(ground, "All the no-go paint is"))

func _set_place(k: String) -> void:
	var rec: Dictionary = mv.current()
	if Walls.place(rec) == k:
		return
	_push()
	rec["light"] = k
	_saved()
	_fog_bar_show()
	_show_tip({"day": "Daylight: the whole map is lit; lights don't show.", "dim": "Dim: the map is dim; lights brighten it. Monsters in dim light still show.",
		"dark": "Dark: only the lights light the map. Monsters in the dark don't show to the players (darkvision sees them, in grey, on that player's own screen)."}[k])

func _set_dv(k: String) -> void:
	var rec: Dictionary = mv.current()
	if Walls.dv_mode(rec) == k:
		return
	_push()
	rec["dv"] = k
	_saved()
	_fog_bar_show()
	_show_tip({"rules": "Darkvision by the rules: each player sees their sheet's range (60 ft for most) in grey, fading with distance.",
		"short": "Darkvision 10 ft: each player sees 10 ft round them in grey, and 10 ft past every light."}[k])

func _set_kind(k: String) -> void:
	light_kind = k
	_fog_bar_show()
	var sz: Array = Walls.LIGHTS[k]
	_show_tip("%s: %d ft bright, %d ft more dim. Tap a token to give it one, or the floor." % [k.capitalize(), sz[0], sz[1] - sz[0]])

# A light put down near a point (squares): its index, or -1.
func _light_near(at: Vector2) -> int:
	var best := -1
	var bd := 0.6
	var ls := Walls.lights_of(mv.current())
	for i in ls.size():
		var l = ls[i]
		if l is Dictionary and l.get("at") is Array and str(l.get("on", "")) == "":
			var d := at.distance_to(Vector2(float(l.at[0]), float(l.at[1])))
			if d < bd:
				bd = d
				best = i
	return best

# Where a light goes for a point: a square's middle with snap on, else the point.
func _light_spot(at: Vector2) -> Array:
	var q := (at.floor() + Vector2(0.5, 0.5)) if snap else at
	var v := [snappedf(q.x, 0.01), snappedf(q.y, 0.01)]
	return v

func _light_tap(p: Vector2, sq: Vector2) -> void:
	var rec: Dictionary = mv.current()
	var near := _light_near(sq)
	if near >= 0 and _cast_out(near):
		return
	if near >= 0:
		_push()
		var k := str(Walls.lights_of(rec)[near].get("k", ""))
		Walls.lights_of(rec).remove_at(near)
		_saved()
		_show_tip("%s out. Undo brings it back." % k.capitalize())
		return
	var ti: int = mv._token_at(p)
	if ti >= 0:
		var tk: Dictionary = mv._tokens()[ti]
		if Walls.light_on_it(rec, tk) != "":
			var ls := Walls.lights_of(rec)
			_cast_out(ls.find(ls.filter(func(l): return str(l.get("on", "")) == str(tk.get("id", "")))[0]))
			return
		var had := Walls.token_light(tk)
		if had != "" and str(tk.get("owner", "")) != "" and (had == light_kind or Shine.NAMES.has(had)):  # a player's (their Light spell: whichever kind is picked)
			_push(["out"])
			_undo.back()["out"] = {"tk": str(tk.get("id", "")), "k": had}
			tk["light"] = ""
			mv._changed()
			_out_said("%s's %s is out." % [str(tk.get("name", "")), Shine.NAMES.get(had, had)])
			return
		_push()
		tk["light"] = "" if had == light_kind or Shine.NAMES.has(had) else light_kind
		had = str(Shine.NAMES.get(had, had))
		mv._changed()
		_saved()
		_show_tip(("%s puts out the %s." % [str(tk.get("name", "")), had]) if tk.light == "" else ("%s carries a %s." % [str(tk.get("name", "")), light_kind]))
		return
	# A campfire or a fireplace: out, or lit again (the user looked for it here, 2026-12-27).
	var th := Things.under(rec, sq)
	if th >= 0 and Things.ALL[rec.things[th].k].has("fire"):
		var x: Dictionary = rec.things[th]
		Furnish.do_light(mv, str(x.id))
		_show_tip("The %s %s." % [Things.name_of(x).to_lower(), "burns again" if Things.burns(x) else "is out. Tap it again to light it"])
		return
	_push()
	if not (rec.get("lights") is Array):
		rec["lights"] = []
	rec.lights.append({"at": _light_spot(sq), "k": light_kind})
	_saved()
	if Walls.place(rec) == "day":
		_show_tip("A %s here. It's Daylight: pick Dim or Dark below to see it light the map." % light_kind)
	else:
		_show_tip("A %s here. Tap it to put it out; drag it to move it." % light_kind)

# A Light or a Continual Flame a player cast there: out, and their sheet hears of it (core/shine.gd). False for the DM's own.
func _cast_out(i: int) -> bool:
	var rec: Dictionary = mv.current()
	var l: Dictionary = Walls.lights_of(rec)[i]
	if not Shine.cast_one(l):
		return false
	_push(["out"])
	_undo.back()["out"] = {"l": l.duplicate(true)}
	Walls.lights_of(rec).remove_at(i)
	_out_said("%s's %s is out." % [str(l.get("who", "")) if str(l.get("who", "")) != "" else "A player", Shine.NAMES[str(l.k)]])
	return true

# A player's light is out: said with "Put it back" (the user, 2026-12-30), which Undo does too, and which still works with
# Tools closed.
func _out_said(words: String) -> void:
	_saved()
	_hide_tip()
	mv.map_note(words, put_back.bind(mv, _undo.back()), 10.0, "Put it back")

# From the note: only that light, whatever the DM did since. It's off the Undo list with it.
static func put_back(map_view, step: Dictionary) -> void:
	var st = map_view.walls_edit
	if is_instance_valid(st):
		st._undo = st._undo.filter(func(x): return not is_same(x, step))
	var why := _relight(map_view, step.out)
	map_view.walls_saved()
	if why != "":
		map_view.map_note(why, Callable(), 6.0)

# "" when it shines again, else why not.
static func _relight(map_view, out: Dictionary) -> String:
	var rec: Dictionary = map_view.current()
	var why := Shine.cant_back(rec, map_view._tokens(), out)
	if why != "":
		return why
	if out.has("l"):
		if not Walls.lights_of(rec).any(func(l): return l is Dictionary and str(l.get("id", "")) == str(out.l.id)):
			rec["lights"] = Walls.lights_of(rec) + [out.l.duplicate(true)]
		return ""
	for tk in map_view._tokens():
		if tk is Dictionary and str(tk.get("id", "")) == str(out.tk):
			tk["light"] = str(out.k)
	map_view._changed()
	return ""

# ---------- Handles: a wall's end dragged ----------

func _grab_end(at: Vector2) -> void:
	_grabbed = []
	_grab_corners = []
	_grab_moved = false
	var e := Walls.end_near(_list(), at, _near())
	if is_nan(e.x):
		return  # not on a handle: the drag moves the map
	for w in _list():
		if w is Dictionary:
			if Walls.a_of(w).distance_to(e) < 0.02:
				_grabbed.append([w, "a"])
			if Walls.b_of(w).distance_to(e) < 0.02:
				_grabbed.append([w, "b"])
	for r in _rooms():
		if r is Dictionary and r.get("pts") is Array:
			for i in (r.pts as Array).size():
				var q = r.pts[i]
				if q is Array and q.size() == 2 and Vector2(float(q[0]), float(q[1])).distance_to(e) < 0.02:
					_grab_corners.append([r, i])

func _grab_walls() -> Array:
	return _grabbed.map(func(g): return g[0])

func _set_grab(p: Vector2) -> void:
	var at := [Walls._n(p.x), Walls._n(p.y)]
	for g in _grabbed:
		g[0][g[1]] = at.duplicate()
	for g in _grab_corners:
		g[0].pts[g[1]] = at.duplicate()
	_loose_for = null
	mv._canvas.queue_redraw()

# Let go: on another wall's end, else on a wall (a T), else the grid or where it is.
func _drop_grab(at: Vector2) -> void:
	if _grabbed.is_empty():
		return
	if not _grab_moved:
		_grabbed = []
		_grab_corners = []
		return
	var skip := _grab_walls()
	var p := Walls.end_near(_list(), at, _near(), skip)
	if is_nan(p.x):
		p = pt(at, skip)
		var best := _near()
		for w in _list():
			if w is Dictionary and not skip.any(func(x): return is_same(x, w)):
				var q := Geometry2D.get_closest_point_to_segment(at, Walls.a_of(w), Walls.b_of(w))
				if q.distance_to(at) < best:
					best = q.distance_to(at)
					p = q
	_set_grab(p)
	var walls := _list()
	for j in range(walls.size() - 1, -1, -1):
		if walls[j] is Dictionary and walls[j].a == walls[j].b:
			walls.remove_at(j)  # a wall dragged onto its own other end
	for r in _rooms():
		if r is Dictionary and r.get("pts") is Array:
			var keep := []
			for q in r.pts:
				if keep.is_empty() or q != keep[keep.size() - 1]:
					keep.append(q)
			if keep.size() > 1 and keep[0] == keep[keep.size() - 1]:
				keep.pop_back()
			r.pts = keep
	_grabbed = []
	_grab_corners = []
	_grab_moved = false
	_saved()

# The loose ends (red on the map): worked out again only when the walls change.
func loose_ends() -> Array:
	var walls := _list()
	if not is_same(_loose_for, walls) or _loose_n != walls.size():
		_loose = Walls.loose(walls)
		_loose_for = walls
		_loose_n = walls.size()
	return _loose

func undo() -> void:
	if _undo.is_empty():
		_show_tip("Nothing to undo.")
		return
	var was: Dictionary = _undo.pop_back()
	many.close_card()
	var rec: Dictionary = mv.current()
	var why := ""
	# Only what that step changed: a door a player opened since stays open, and what Explore has lifted since stays lifted.
	for k in was.get("did", KEPT):
		match k:
			"walls":
				_as_since(was, "doors", was.walls.filter(func(w): return w is Dictionary and str(w.get("k", "")) == "door"), DOOR_KEYS)
				rec["walls"] = was.walls
			"rooms":
				_as_since(was, "shown", was.rooms.filter(func(r): return r is Dictionary), ["shown"])
				rec["rooms"] = was.rooms
			"seen":
				if was.get("seen") is Dictionary:
					rec["seen"] = was.seen
				else:
					rec.erase("seen")
			"carried":
				var toks_back := false
				for tk in mv._tokens():
					if not (tk is Dictionary):
						continue
					var id := str(tk.get("id", ""))
					var left := str(was.get("lit", {}).get(id, ""))
					# Only the light that step changed, and not changed since: a player lit one meanwhile (a check, 2026-12-30).
					if Walls.token_light(tk) == left and left != str(was.carried.get(id, "")):
						tk["light"] = str(was.carried.get(id, ""))
						toks_back = true
				if toks_back:
					mv._changed()
			"lights":
				rec["lights"] = Shine.undone(Walls.lights_of(rec), was.lights)
			"out":
				why = _relight(mv, was.out)
			_:
				rec[k] = was[k]
	_stop_run()
	_saved()
	_fog_bar_show()
	if why != "":
		_show_tip(why)

func _list() -> Array:
	var rec: Dictionary = mv.current()
	if not (rec.get("walls") is Array):
		rec["walls"] = []
	return rec.walls

func _rooms() -> Array:
	var rec: Dictionary = mv.current()
	if not (rec.get("rooms") is Array):
		rec["rooms"] = []
	return rec.rooms

# What an Undo can bring back.
const KEPT := ["walls", "rooms", "fog", "explore", "seen", "light", "lights", "things", "dv", "nogo", "rough", "start", "fog_areas", "fog_see", "carried"]
const DOOR_KEYS := ["open", "locked", "lock_side", "found"]

# Before a change: the map as it is, for its Undo. only: the KEPT ones it's about, when that's known; else did() looks what changed.
func _push(only := []) -> void:
	var was := _kept()
	if only.size():
		was["did"] = only
	_undo.append(was)
	if _undo.size() > 60:
		_undo.pop_front()

func _kept() -> Dictionary:
	var rec: Dictionary = mv.current()
	var carried := {}
	for tk in mv._tokens():
		if tk is Dictionary and Walls.token_light(tk) != "":
			carried[str(tk.get("id", ""))] = Walls.token_light(tk)
	return {"walls": _list().duplicate(true), "rooms": _rooms().duplicate(true), "fog": Walls.fog_on(rec),
		"light": Walls.place(rec), "lights": Walls.lights_of(rec).duplicate(true), "things": Things.of(rec).duplicate(true), "carried": carried, "dv": Walls.dv_mode(rec),
		"nogo": Walls.clean_nogo(rec.get("nogo", [])), "rough": Walls.clean_nogo(rec.get("rough", [])), "start": Walls.clean_nogo(rec.get("start", [])), "explore": rec.get("explore", false) == true, "seen": rec.get("seen"),
		"fog_areas": Walls.fog_areas_of(rec).duplicate(true), "fog_see": Walls.fog_see(rec)}

# The change is made (ui/map_view.gd walls_saved): what it was, and how the doors and the rooms' fog are now, so that Undo can tell
# what happened to them since.
func did() -> void:
	if _undo.is_empty() or _undo.back().has("doors"):
		return
	var was: Dictionary = _undo.back()
	if not was.has("did"):
		var is_now := _kept()
		was["did"] = KEPT.filter(func(k): return is_now[k] != was[k])
		was["lit"] = is_now.carried
	was["doors"] = _states(_list().filter(func(w): return w is Dictionary and str(w.get("k", "")) == "door"), DOOR_KEYS)
	was["shown"] = _states(_rooms().filter(func(r): return r is Dictionary), ["shown"])

# {which door or room: these of its keys}
static func _states(list: Array, keys: Array) -> Dictionary:
	var out := {}
	for x in list:
		out[_which(x)] = keys.map(func(k): return x.get(k))
	return out

static func _which(x: Dictionary) -> String:
	return "%.2f %.2f %.2f %.2f" % [float(x.a[0]), float(x.a[1]), float(x.b[0]), float(x.b[1])] if x.has("a") else str(x.get("id", ""))

# The doors (or rooms) an Undo brings back: one that changed after that step (a player opened it) is as it is now.
func _as_since(was: Dictionary, what: String, list: Array, keys: Array) -> void:
	if not was.has(what):
		return
	var is_now := _states((_list() if what == "doors" else _rooms()).filter(func(x): return x is Dictionary and (what != "doors" or str(x.get("k", "")) == "door")), keys)
	for x in list:
		var w := _which(x)
		if not is_now.has(w) or not was[what].has(w) or is_now[w] == was[what][w]:
			continue
		for i in keys.size():
			if is_now[w][i] == null:
				x.erase(keys[i])
			else:
				x[keys[i]] = is_now[w][i]

func _saved() -> void:
	_loose_for = null
	mv.walls_saved()
	if is_instance_valid(_tip) and _tip.modulate.a > 0.5:
		_show_tip()
