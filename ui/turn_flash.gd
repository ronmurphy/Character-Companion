# A reminder that comes as a turn starts and goes by itself (core/reminders.gd has the words): a ring in
# the condition's colour pulsing round a token on the map, or a glow round a player's name on the sheet,
# with a few words under it, for 5 seconds. Nothing stays on the map (the user, 2026-12-16: "the map can
# get kind of overloaded"); the turn order and the turn strip keep the line. With buttons (a creature
# dragged off: "Bring along ›") the words stay while stay() says so, the ring still 5 seconds.
extends Control

const K := preload("res://ui/kit.gd")
const SECS := 5.0

var where: Callable  # {at, r} (a token) or {rect} (the name), in the parent's own coordinates; {}: out of sight
var stay := Callable()
var id := ""  # whose token
var _t: Dictionary
var _col := Color.WHITE
var _born := 0
var _words: Control

# rs: [{key, short, col}], the first one's colour is the ring's. btns: [[text, what it does, main]].
static func put(parent: Control, t: Dictionary, on_what: Callable, rs: Array, btns := [], keep := Callable()) -> Control:
	var f: Control = load("res://ui/turn_flash.gd").new()
	f.set_meta("reminder", "drag" if keep.is_valid() else "turn")  # (not by name: a new one beside the one going away gets another)
	f.where = on_what
	f.stay = keep
	f._t = t
	f._col = rs[0].col
	f._born = Time.get_ticks_msec()
	f.mouse_filter = Control.MOUSE_FILTER_IGNORE
	f.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var v := K.VB(4)
	for r in rs:
		var said: Label = K.L(str(r.short), t.fb, 14, t.text)
		var most := parent.size.x - 60 * K.S  # (its icon, its edges, and 8 on each side of the screen)
		if btns.is_empty() and most > 100 * K.S and said.get_minimum_size().x > most:  # Slow's words on a small phone
			said.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			said.custom_minimum_size.x = most
		var row := K.HB(6, [K.center_v(K.glyph(str(r.key), r.col, 17, 0.85)), K.center_v(said)])
		if r == rs[-1]:
			for b in btns:
				var bt := K.P({"fill": t.accent if b[2] else Color(t.accent, 0.14), "radius": 9}, K.L(str(b[0]), t.fb, 13, t.bg.fill2 if b[2] else t.accent), [10, 5, 10, 5])
				bt.name = str(b[0]).replace(" ›", "").replace(" ", "")
				K.on_tap(bt, b[1])
				bt.mouse_filter = Control.MOUSE_FILTER_STOP
				bt.set_meta("btn", true)
				row.add_child(K.center_v(bt))
		var p := K.P({"fill": Color(t.bg.fill2, 0.96), "radius": 11, "border": r.col, "bw": 1.5}, row, [9, 5, 10, 5])
		p.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		v.add_child(p)
	f._words = v
	f.add_child(v)
	f._no_mouse(v)
	parent.add_child(f)
	f._place()
	return f

# The words let taps through to the map; the buttons keep theirs.
func _no_mouse(c: Control) -> void:
	if c.has_meta("btn"):
		return
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for k in c.get_children():
		if k is Control:
			_no_mouse(k)

func age() -> float:
	return (Time.get_ticks_msec() - _born) / 1000.0

func _process(_d: float) -> void:
	if (not stay.call()) if stay.is_valid() else age() > SECS:
		queue_free()
		return
	modulate.a = 1.0 if stay.is_valid() else clampf((SECS - age()) / 0.5, 0.0, 1.0)
	_place()
	queue_redraw()

# The words under the token (over it, when there's no room), or under the name.
func _place() -> void:
	var w: Dictionary = where.call() if where.is_valid() else {}
	_words.visible = not w.is_empty()
	if w.is_empty():
		return
	_words.reset_size()
	var sz := _words.size
	var room := size if size.x > 1 else (get_parent() as Control).size
	var at: Vector2
	if w.has("rect"):
		at = Vector2(w.rect.position.x, w.rect.end.y + 8 * K.S)
	else:
		at = Vector2(w.at.x - sz.x / 2.0, w.at.y + w.r * 1.7 + 6 * K.S)
		if at.y + sz.y > room.y - 8 * K.S:
			at.y = w.at.y - w.r * 1.7 - 6 * K.S - sz.y
	at.x = clampf(at.x, 8 * K.S, maxf(8 * K.S, room.x - sz.x - 8 * K.S))
	at.y = clampf(at.y, 8 * K.S, maxf(8 * K.S, room.y - sz.y - 8 * K.S))
	if is_inside_tree() and not w.has("rect"):
		# Clear of the turn order's list and the strip.
		var g := Rect2(global_position + at, sz)
		at += load("res://ui/turn_ui.gd").avoid(get_tree(), g).position - g.position
	_words.position = at

func _draw() -> void:
	var a := age()
	var w: Dictionary = where.call() if where.is_valid() else {}
	if w.is_empty() or a > SECS:
		return
	# One slow pulse a second: a ring that grows and fades, over a steady one.
	var f := fmod(a, 1.0)
	if w.has("rect"):
		var g: Rect2 = w.rect.grow(5 * K.S)
		for k in [[0.0, 0.95], [f * 9.0, 0.6 * (1.0 - f)]]:
			var sb := StyleBoxFlat.new()
			sb.bg_color = Color(_col, 0.10 if k[0] == 0.0 else 0.0)
			sb.set_corner_radius_all(int((12 + k[0]) * K.S))
			sb.border_color = Color(_col, k[1])
			sb.set_border_width_all(maxi(1, int(2 * K.S)))
			draw_style_box(sb, g.grow(k[0] * K.S))
		return
	draw_circle(w.at, w.r * 1.35, Color(_col, 0.10))
	draw_arc(w.at, w.r * 1.18, 0, TAU, 64, Color(_col, 0.95), 3.0 * K.S, true)
	for lag in [0.0, 0.5]:
		var g := fmod(a + lag, 1.0)
		draw_arc(w.at, w.r * (1.18 + 0.75 * g), 0, TAU, 64, Color(_col, 0.75 * (1.0 - g)), 2.5 * K.S, true)
