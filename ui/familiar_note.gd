# A note carried by a familiar (the user's pick, 2026-12-09: option A of
# mockups/shots/app/familiar-notes-options.png). Over whatever screen is open: the familiar crosses
# (ui/familiars.gd), drops the note, and it opens as parchment with a wax seal, signed by the sender,
# with Reply, Keep (onto the sheet's Notes, My notes) and Close. One at a time, the rest in line; the
# DM's note to everyone opens at once, ahead of any other. A tap while it flies opens it at once.
# A letter the DM hands out (core/handouts.gd) comes the same way: n.handout is it, n.opts how it was
# opened (ui/handout_view.gd open). It has a title of its own and only Close: it's in the Notes tab's
# list already. Looked at again from there, or by the DM beforehand, it opens with no flight.
extends Control

const K := preload("res://ui/kit.gd")
const U := preload("res://core/util.gd")
const Themes := preload("res://ui/themes.gd")
const Fam := preload("res://ui/familiars.gd")
const HandoutView := preload("res://ui/handout_view.gd")
const Handouts := preload("res://core/handouts.gd")

const INK := Color(0.243, 0.165, 0.094)
const INK2 := Color(0.47, 0.35, 0.22)
const PARCH := Color(0.925, 0.87, 0.737)
const PARCH_D := Color(0.79, 0.69, 0.5)
const SEAL := Color(0.57, 0.13, 0.12)
const FLY := 2.4  # seconds to cross the screen
const FALL := 0.45  # the note's fall, from the familiar to the middle

var n: Dictionary
var net
var t: Dictionary
var _time := 0.0
var _dim: ColorRect
var _sky: Control
var _card: Control
var _open := false
var _closing := false

# ---------- the line of notes ----------

static func came(tree: SceneTree, note: Dictionary, table) -> void:
	var cl: CanvasLayer = tree.root.get_node_or_null("FamiliarNotes")
	if cl == null:
		cl = CanvasLayer.new()
		cl.name = "FamiliarNotes"
		cl.layer = 70  # over the fight's cards
		cl.set_meta("queue", [])
		tree.root.add_child(cl)
	var q: Array = cl.get_meta("queue")
	var cur = showing(tree)
	if cur == null:
		_show(cl, note, table)
	elif note.get("dm", false) == true and str(note.get("to", "")) == "all":
		q.push_front(cur.n)  # the DM's to everyone first; this one comes back after it
		cur.name = "NoteGone"
		cur.queue_free()
		_show(cl, note, table)
	else:
		q.append(note)

# The note on screen, or null.
static func showing(tree: SceneTree) -> Control:
	var cl: Node = tree.root.get_node_or_null("FamiliarNotes")
	var v: Node = cl.get_node_or_null("Note") if cl != null else null
	return v if v != null and not v.is_queued_for_deletion() else null

static func _show(cl: CanvasLayer, note: Dictionary, table) -> void:
	var v = load("res://ui/familiar_note.gd").new()
	v.n = note
	v.net = table
	v.name = "Note"
	cl.add_child(v)

# ---------- one note ----------

func _ready() -> void:
	K.full(self)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var c: Dictionary = net.ch if net != null and net.ch is Dictionary else {}
	if n.get("look") is Dictionary:
		c = n.look
	t = Themes.get_theme(str(U.dg(c, "display").get("theme", "obsidian")))
	if n.has("handout"):
		load("res://ui/back_rule.gd").claim(self, close)
		if not n.opts.get("came", false):
			_time = FLY + 1.0
	_dim = ColorRect.new()
	_dim.color = Color(0.03, 0.02, 0.01, 0.0)
	K.full(_dim)
	_dim.mouse_filter = Control.MOUSE_FILTER_STOP
	_dim.gui_input.connect(func(ev: InputEvent):
		if ev is InputEventMouseButton and ev.pressed and not _open:
			_time = maxf(_time, FLY * 0.5 + FALL))  # a tap while it flies: open it now
	add_child(_dim)
	_sky = Control.new()
	K.full(_sky)
	_sky.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sky.draw.connect(_draw_sky)
	add_child(_sky)
	var center := CenterContainer.new()
	K.full(center)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card = _build_card()
	_card.modulate.a = 0.0
	_hush(true)  # unseen while the familiar flies: a tap goes to _dim (open it now), not a hidden button
	center.add_child(_card)
	add_child(center)
	resized.connect(func(): _card.custom_minimum_size.x = _wide())  # the phone turned
	create_tween().tween_property(_dim, "color:a", 0.6, 0.3)

func _process(d: float) -> void:
	_time += d
	if not _open and _time >= FLY * 0.5 + FALL:
		_unfold()
	_sky.visible = _time < FLY + 0.3
	if _sky.visible:
		_sky.queue_redraw()

func _size_s() -> float:
	return clampf(minf(size.x, size.y) * 0.15, 40 * K.S, 90 * K.S)

# Where the familiar is at u (0 off the left edge, 1 off the right).
func _path(u: float) -> Vector2:
	var s := _size_s()
	var kind := str(n.get("fam", "raven"))
	if Fam.flies(kind):
		var p0 := Vector2(-2 * s, size.y * 0.34)
		var p1 := Vector2(size.x * 0.5, size.y * 0.06)
		var p2 := Vector2(size.x + 2 * s, size.y * 0.2)
		return p0 * (1 - u) * (1 - u) + p1 * 2 * (1 - u) * u + p2 * u * u
	return Vector2(-2 * s + (size.x + 4 * s) * u, size.y * 0.66)

func _draw_sky() -> void:
	var s := _size_s()
	var kind := str(n.get("fam", "raven"))
	var u := clampf(_time / FLY, 0.0, 1.0)
	var holding := _time < FLY * 0.5
	Fam.draw(_sky, kind, _path(u), s, _time, false, holding)
	if not holding and not _open:
		# The note falls from where it was dropped to the middle, turning, growing.
		var k := clampf((_time - FLY * 0.5) / FALL, 0.0, 1.0)
		var from := _path(0.5) + Fam.carry_point(kind) * s
		var to := size / 2.0
		var at := from.lerp(to, k * k) + Vector2(0, -40 * K.S * sin(PI * k))
		Fam.folded_note(_sky, at, s * lerpf(0.26, 1.0, k), lerpf(-0.25, 0.6, k) + sin(k * 9.0) * 0.15)

func _unfold() -> void:
	_open = true
	_card.pivot_offset = _card.size / 2.0
	_card.scale = Vector2(0.55, 0.08)
	_hush(false)
	_card.mouse_filter = Control.MOUSE_FILTER_STOP
	if n.has("handout"):
		HandoutView.opened(n.handout, n.opts)
	var tw := create_tween().set_parallel(true)
	tw.tween_property(_card, "modulate:a", 1.0, 0.18)
	tw.tween_property(_card, "scale", Vector2.ONE, 0.32).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

# The card and all in it let presses through (on), or take them as built (off) (Antigravity, batch 7:
# its Reply, Keep and Close took taps while it was still unseen).
var _built_filters := {}

func _hush(on: bool) -> void:
	for x in [_card] + _card.find_children("*", "Control", true, false):
		if on:
			_built_filters[x] = x.mouse_filter
			x.mouse_filter = Control.MOUSE_FILTER_IGNORE
		elif _built_filters.has(x):
			x.mouse_filter = _built_filters[x]
	if not on:
		_built_filters.clear()

func close() -> void:
	if _closing:
		return
	_closing = true
	var tw := create_tween().set_parallel(true)
	tw.tween_property(self, "modulate:a", 0.0, 0.15)
	tw.chain().tween_callback(func():
		var cl := get_parent()
		name = "NoteGone"
		queue_free()
		var q: Array = cl.get_meta("queue", []) if cl != null else []
		if q.size():
			_show(cl, q.pop_front(), net))

# ---------- the parchment ----------

static func clock(at: float) -> String:
	var d := Time.get_datetime_dict_from_unix_time(int(at) + int(Time.get_time_zone_from_system().get("bias", 0)) * 60)
	return "%02d:%02d" % [int(d.hour), int(d.minute)]

func _wide() -> float:
	return minf((size.x if size.x > 0 else get_viewport_rect().size.x) - 32 * K.S, 520 * _z() * K.S)

func _build_card() -> Control:
	var who := str(n.get("from", "Someone"))
	var kind := str(n.get("fam", "raven"))
	var z := _z()
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	card.custom_minimum_size.x = _wide()
	var seed_ := hash(str(n.get("id", "")))
	var bg := K.drawn(Vector2.ZERO, func(c: Control): _parchment(c, seed_))
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(bg)
	var v := K.VB(10)
	var seal := K.drawn(Vector2(52, 52) * z, func(c: Control): _seal(c, who.substr(0, 1).to_upper()))
	var hand: bool = n.has("handout")
	var title := K.L("A note from %s" % who if not hand else (Handouts.name_of(n.handout) if str(n.handout.get("title", "")) != "" else "A letter"), t.fh, 22 * z, INK, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})
	var to := str(n.get("to", ""))
	var sub := "%sbrought by %s · %s" % ["to everyone · " if to == "all" else "", Fam.a(kind), clock(float(n.get("at", 0)))]
	if hand:
		sub = HandoutView.from_line(n.handout, n.opts)
	v.add_child(K.HB(12, [K.center_v(seal), K.expand(K.center_v(K.VB(2, [title, K.L(sub, t.fb, 13 * z, INK2)] if sub != "" else [title])))]))
	var rule := K.drawn(Vector2(0, 2), func(c: Control): c.draw_rect(Rect2(Vector2.ZERO, c.size), Color(PARCH_D, 0.9)))
	v.add_child(rule)
	var lora: Font = load("res://fonts/Lora.ttf")
	var msg := K.L(str(n.get("text", "")), lora, 19 * z, INK, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})
	msg.name = "Text"
	if hand:
		# Longer than a note can be: it scrolls when it doesn't fit, and Close stays in sight.
		v.add_child(HandoutView.scrolled(msg, func(): return maxf(60 * K.S, get_viewport_rect().size.y - 230 * z * K.S), t))
		var row := K.HB(10, [_btn("Close", true, close, z)])
		var rm = n.opts.get("remove", Callable())
		if rm is Callable and rm.is_valid():
			row.add_child(_btn("Remove", false, _remove, z))
		v.add_child(row)
		v.add_child(K.L(HandoutView.foot(n.opts), t.fb, 12 * z, INK2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
		return _on_parchment(card, v, z)
	v.add_child(msg)
	v.add_child(K.L("— %s" % who, lora, 18 * z, INK, HORIZONTAL_ALIGNMENT_RIGHT))
	var reply := _btn("Reply", true, _reply, z)
	var keep := _btn("Keep", false, _keep, z)
	keep.tooltip_text = "Onto your sheet's Notes (My notes)"
	var shut := _btn("Close", false, close, z)
	v.add_child(K.HB(10, [reply, keep, shut]))
	return _on_parchment(card, v, z)

func _on_parchment(card: Control, v: Control, z: float) -> Control:
	var m := MarginContainer.new()
	for side in ["left", "right"]:
		m.add_theme_constant_override("margin_" + side, int(26 * z * K.S))
	m.add_theme_constant_override("margin_top", int(22 * z * K.S))
	m.add_theme_constant_override("margin_bottom", int(22 * z * K.S))
	m.add_child(v)
	card.add_child(m)
	return card

# A wide screen (the DM's laptop, a tablet) gets a bigger note, for more text (the user, 2026-12-09);
# a phone, upright or sideways, keeps 1.
func _z() -> float:
	var vs := get_viewport_rect().size
	return clampf(minf(vs.x / 560.0, vs.y / 640.0), 1.0, 1.45)

func _btn(text: String, filled: bool, fn: Callable, z := 1.0) -> Control:
	var p := K.P({"fill": Color(0.43, 0.27, 0.13) if filled else Color(0, 0, 0, 0), "radius": 18, "border": Color(0.43, 0.27, 0.13) if filled else INK2, "bw": 1.5},
		K.L(text, t.fb, 15 * z, PARCH if filled else INK2, HORIZONTAL_ALIGNMENT_CENTER), [18 * z, 7 * z, 18 * z, 7 * z])
	p.name = text
	K.on_tap(p, fn)
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	return p

func _parchment(c: Control, seed_: int) -> void:
	var rnd := RandomNumberGenerator.new()
	rnd.seed = seed_
	var sz := c.size
	var pts := PackedVector2Array()
	var e := 4.0 * K.S
	var steps := 24
	for i in steps:
		pts.append(Vector2(sz.x * i / steps, rnd.randf_range(-e, e * 0.6)))
	for i in steps:
		pts.append(Vector2(sz.x + rnd.randf_range(-e * 0.6, e), sz.y * i / steps))
	for i in steps:
		pts.append(Vector2(sz.x - sz.x * i / steps, sz.y + rnd.randf_range(-e * 0.6, e)))
	for i in steps:
		pts.append(Vector2(rnd.randf_range(-e, e * 0.6), sz.y - sz.y * i / steps))
	var shadow := PackedVector2Array()
	for p in pts:
		shadow.append(p + Vector2(5, 9) * K.S)
	c.draw_colored_polygon(shadow, Color(0, 0, 0, 0.45))
	c.draw_colored_polygon(pts, PARCH)
	for k in 5:
		var inset := (3 + k * 3) * K.S
		var r := Rect2(Vector2(inset, inset), sz - Vector2(inset, inset) * 2)
		c.draw_rect(r, Color(PARCH_D, 0.16 - k * 0.03), false, 3.0 * K.S)
	for i in 10:
		var at := Vector2(rnd.randf_range(20, sz.x - 40), rnd.randf_range(20, sz.y - 40))
		c.draw_circle(at, rnd.randf_range(6, 16) * K.S, Color(PARCH_D, 0.08))
	var edge := pts.duplicate()
	edge.append(pts[0])
	c.draw_polyline(edge, PARCH_D, 1.5 * K.S, true)

func _seal(c: Control, letter: String) -> void:
	var at := c.size / 2.0
	var r := c.size.x * 0.42
	var pts := PackedVector2Array()
	for i in 18:
		var rr := r + (3.5 * K.S if i % 2 else 0.0)
		pts.append(at + Vector2(cos(i * PI / 9), sin(i * PI / 9)) * rr)
	c.draw_colored_polygon(pts, SEAL)
	c.draw_arc(at, r * 0.78, 0, TAU, 32, Color(0.43, 0.09, 0.08), 2.5 * K.S, true)
	var f: Font = t.fh
	var fs := int(r * 1.05)
	var tw := f.get_string_size(letter, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
	c.draw_string(f, at + Vector2(-tw.x / 2, fs * 0.36), letter, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0.95, 0.8, 0.68))

# ---------- the buttons ----------

# A handout off the player's list: asked once more on the button itself.
var _sure := false

func _remove() -> void:
	if not _sure:
		_sure = true
		(find_child("Remove", true, false).find_children("*", "Label", true, false)[0] as Label).text = "Tap again to remove it"
		return
	(n.opts.remove as Callable).call()
	close()

func _reply() -> void:
	var back := str(n.get("from_dev", ""))
	close()
	if back != "" and net != null:
		load("res://ui/note_write.gd").open(get_tree(), net, back)

# Onto the sheet's Notes (My notes), dated, then gone.
func _keep() -> void:
	var c: Dictionary = net.ch if net != null and net.ch is Dictionary else {}
	if not c.is_empty():
		if not (c.get("state") is Dictionary):
			c["state"] = {}
		if not (c.state.get("notes") is Dictionary):
			c.state["notes"] = {}
		var Desk = load("res://core/agent_desk.gd")
		var was: String = Desk.note_text(c, "mine")
		var d := Time.get_date_dict_from_unix_time(int(n.get("at", 0)))
		var line := "A note from %s (%d-%02d-%02d %s): %s" % [str(n.get("from", "?")), int(d.year), int(d.month), int(d.day), clock(float(n.get("at", 0))), str(n.get("text", ""))]
		c.state.notes["mine"] = (was + "\n\n" if was != "" else "") + line
		n["kept"] = true
		net._saved()
	close()
