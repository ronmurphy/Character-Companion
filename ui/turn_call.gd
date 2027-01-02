# "Your turn" for a device with its sound off (the user, 2026-12-27: Gabe "plays on his laptop with the
# sound muted … make something flash on screen"; 2026-12-28, option D of mockups/shots/app/turn-flash-options.jpg):
# the window's edges glow, slowly in and out, and "Your turn" crosses the middle with whose turn it is. The
# words go after 3 seconds; the glow stays until the mouse moves, a key or a touch, or the turn passes. With
# another window in front, the app's button in the taskbar asks for attention too. It never takes a tap.
# "Your move" the same way, outside a fight (core/table_net.gd _walk_call). On every device, phones and tablets too
# (the user, 2027-01-01: a big banner for everybody); a switch in Settings, kept on the device, turns it off.
extends CanvasLayer

const K := preload("res://ui/kit.gd")
const PREFS := "user://app.cfg"
const WORDS := 3.0  # seconds the words stay
const DEAF := 1.0  # what's moved in the first second was moving already: it doesn't end it
const BREATH := 2.4  # seconds for the glow to go in and out once (far slower than 3 flashes a second)
const FADE := 0.4

var stay := Callable()  # false once the turn has passed
var _t: Dictionary
var _age := 0.0
var _seen := -1.0  # when they moved, touched or typed
var _glow: Control
var _words: Control

static func on() -> bool:
	var cf := ConfigFile.new()
	cf.load(PREFS)
	return str(cf.get_value("app", "turn_screen", "on")) != "off"

static func set_on(yes: bool) -> void:
	var cf := ConfigFile.new()
	cf.load(PREFS)
	cf.set_value("app", "turn_screen", "on" if yes else "off")
	cf.save(PREFS)

static func showing(tree: SceneTree) -> CanvasLayer:
	for c in tree.root.get_children():
		if c.has_meta("turn_call") and not c.is_queued_for_deletion():
			return c
	return null

# line: whose turn, under the big words. tex: their picture, or null (their initials). says: the big words.
static func call_out(tree: SceneTree, t: Dictionary, name: String, line: String, tex: Texture2D, still := Callable(), says := "Your turn") -> CanvasLayer:
	if tree == null or not on():
		return null
	var was := showing(tree)
	if was != null:
		was.queue_free()
	var c: CanvasLayer = load("res://ui/turn_call.gd").new()
	c.set_meta("turn_call", true)
	c.layer = 79  # the glow: over every card, under the tour (80)
	c._t = t
	c.stay = still
	c._make(name, line, tex, says, tree.root.get_visible_rect().size.x / K.S)
	tree.root.add_child(c)
	if DisplayServer.get_name() != "headless" and not tree.root.has_focus():
		tree.root.request_attention()
	return c

# wide: the screen's width in dp. A phone held upright gets smaller words, and a long name wraps.
func _make(name: String, line: String, tex: Texture2D, says: String, wide: float) -> void:
	_glow = Control.new()
	_glow.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_glow.draw.connect(_draw_glow)
	add_child(_glow)
	var under := CanvasLayer.new()
	under.layer = 57  # the words: over the map and the sheet, under a hit, a save to roll and the dice
	add_child(under)
	var big := wide >= 700.0
	var face := 96.0 if big else 56.0
	var who: Label = K.L(line, _t.fb, 22 if big else 16, _t.text)
	var room := (wide - face - 76.0) * K.S  # beside the face, clear of the glow
	if who.get_minimum_size().x > room:
		who.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		who.custom_minimum_size.x = room
	var mid := K.HB(18 if big else 12, [K.center_v(K.portrait(name, face, _t, tex, "circle")), K.center_v(K.VB(0, [
		K.L(says, _t.fh, 58 if big else 36, _t.accent), who]))])
	mid.alignment = BoxContainer.ALIGNMENT_CENTER
	_words = K.P({"fill": Color(_t.bg.fill2, 0.93), "radius": 0, "border": _t.accent, "bw": 2}, mid, [14, 14, 14, 14])
	_words.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_words.name = "TurnWords"
	_quiet(_words)
	under.add_child(_words)

func _quiet(c: Control) -> void:
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for k in c.get_children():
		if k is Control:
			_quiet(k)

func _input(ev: InputEvent) -> void:
	if _seen < 0.0 and _age >= DEAF and (ev is InputEventMouse or ev is InputEventScreenTouch or ev is InputEventScreenDrag or ev is InputEventKey):
		_seen = _age

func _process(d: float) -> void:
	_age += d
	if _seen < 0.0 and stay.is_valid() and not stay.call():
		_seen = _age
	if _seen >= 0.0 and _age - _seen >= FADE:
		queue_free()
		return
	var size := _glow.get_viewport_rect().size
	var h := _words.get_combined_minimum_size().y
	_words.position = Vector2(-4 * K.S, (size.y - h) * 0.36)
	_words.size = Vector2(size.x + 8 * K.S, h)
	var left := clampf((WORDS + FADE - _age) / FADE, 0.0, 1.0)
	_words.modulate.a = minf(clampf(_age / 0.25, 0.0, 1.0), minf(left, _going()))
	_words.visible = _words.modulate.a > 0.0
	_glow.queue_redraw()

func _going() -> float:
	return 1.0 if _seen < 0.0 else clampf(1.0 - (_age - _seen) / FADE, 0.0, 1.0)

# How bright the glow is now: 0.45 at its lowest, so it never goes out.
func bright() -> float:
	return (0.725 - 0.275 * cos(TAU * _age / BREATH)) * _going()

func _draw_glow() -> void:
	var s := _glow.size
	var w := 30.0 * K.S
	var a := bright()
	var c := Color(_t.accent, 0.85 * a)
	var o := Color(_t.accent, 0.0)
	var cs := PackedColorArray([c, c, o, o])
	var p := [Vector2.ZERO, Vector2(s.x, 0), s, Vector2(0, s.y)]
	var q := [Vector2(w, w), Vector2(s.x - w, w), s - Vector2(w, w), Vector2(w, s.y - w)]
	for i in 4:
		var n := (i + 1) % 4
		_glow.draw_polygon(PackedVector2Array([p[i], p[n], q[n], q[i]]), cs)
	_glow.draw_rect(Rect2(Vector2.ZERO, s).grow(-1.5 * K.S), Color(_t.accent, a), false, 3.0 * K.S)
