# A handout on the player's screen (core/handouts.gd; the user's picks, 2026-12-25, of
# mockups/shots/app/handout-player-options.jpg): a letter comes by raven and opens on its parchment
# (A, ui/familiar_note.gd); a picture fills the screen, closer with a pinch, the wheel or a double
# tap, moved with a drag (B); in a fight a small card at the bottom says one came, and a tap opens it
# (C), so it never covers a turn. All of them stay in the list on the Notes tab (ui/handout_list.gd),
# which opens them again from here. No Keep button, unlike the mock-up: nothing is lost by Close.
extends Control

const K := preload("res://ui/kit.gd")
const U := preload("res://core/util.gd")
const Themes := preload("res://ui/themes.gd")
const Handouts := preload("res://core/handouts.gd")

var h: Dictionary
var opts := {}
var t: Dictionary

# ---------- one came in ----------

static func came(tree: SceneTree, handout: Dictionary, net) -> void:
	if net.in_fight():
		_card(tree, handout, net)
	else:
		open(tree, handout, net.ch, {"net": net, "came": true})

static func _layer(tree: SceneTree) -> CanvasLayer:
	var cl: CanvasLayer = tree.root.get_node_or_null("Handouts")
	if cl == null:
		cl = CanvasLayer.new()
		cl.name = "Handouts"
		cl.layer = 57  # over the sheet and the map; a hit, a save to roll and the dice (58 up) come over it
		tree.root.add_child(cl)
	return cl

# The picture on screen, or null.
static func showing(tree: SceneTree) -> Control:
	return _there(tree, "Picture")

# The fight's small card, or null.
static func card(tree: SceneTree) -> Control:
	return _there(tree, "HandoutCard")

static func _there(tree: SceneTree, what: String) -> Control:
	var cl: Node = tree.root.get_node_or_null("Handouts")
	var v: Node = cl.get_node_or_null(what) if cl != null else null
	return v if v != null and not v.is_queued_for_deletion() else null

static func _drop(v: Control) -> void:
	if v != null:
		v.name = "Gone"
		v.queue_free()

# Opens one, for whoever `c` is. opts: net (the table, or null), came (just now: a letter flies in),
# preview (the DM looking at their own: nobody "opened" it), saved (called when it's marked opened
# with no table running), remove (called by Remove; no button without it).
static func open(tree: SceneTree, handout: Dictionary, c: Dictionary, o := {}) -> void:
	_drop(card(tree))
	if str(handout.get("kind", "")) == "letter":
		var note := {"id": str(handout.get("id", "")), "from": str(handout.get("from", "")), "to": "", "fam": "raven", "at": float(handout.get("at", 0)),
			"text": str(handout.get("text", "")), "handout": handout, "opts": o, "look": c}
		# With the table that runs, even for a preview: the next note in line takes it over.
		load("res://ui/familiar_note.gd").came(tree, note, tree.root.get_node_or_null("TableNet"))
		return
	_drop(showing(tree))  # the newest is the one to look at; the other is in the list
	var v = load("res://ui/handout_view.gd").new()
	v.h = handout
	v.opts = o
	v.t = Themes.get_theme(str(U.dg(c, "display").get("theme", "obsidian")))
	v.name = "Picture"
	_layer(tree).add_child(v)

# It's open in front of them: marked, and the DM told (at a table).
static func opened(handout: Dictionary, o: Dictionary) -> void:
	if o.get("preview", false):
		return
	var net = o.get("net")
	if net != null and is_instance_valid(net):
		net.handout_opened(handout)
	elif handout.get("seen", false) != true:
		handout["seen"] = true
		var fn = o.get("saved", Callable())
		if fn is Callable and fn.is_valid():
			fn.call()

# Under it: where to find it again.
static func foot(o: Dictionary) -> String:
	return "As the players see it" if o.get("preview", false) else "Kept in your Notes, under Handouts"

static func from_line(handout: Dictionary, o: Dictionary) -> String:
	return "" if o.get("preview", false) else "from %s · %s" % [str(handout.get("from", "the DM")), Handouts.day(float(handout.get("at", 0)))]

# ---------- the picture, over the whole screen ----------

func _ready() -> void:
	K.full(self)
	mouse_filter = Control.MOUSE_FILTER_STOP
	load("res://ui/back_rule.gd").claim(self, close)
	var bg := ColorRect.new()
	bg.color = Color(0.02, 0.02, 0.03, 0.97)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	K.full(bg)
	add_child(bg)
	var light := Color(0.93, 0.91, 0.87)  # on the dark whatever the theme: Vellum's own ink wouldn't show
	var dim := Color(light, 0.65)
	var shut := K.L("✕", t.fb, 22, light)
	shut.name = "Shut"
	shut.custom_minimum_size = Vector2(44, 44) * K.S
	shut.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	shut.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	K.on_tap(shut, close)
	shut.mouse_filter = Control.MOUSE_FILTER_STOP
	var title := K.L(Handouts.name_of(h), t.fh, 20, light, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})
	title.name = "Title"
	var head := K.VB(1, [title])
	var line := from_line(h, opts)
	if line != "":
		head.add_child(K.L(line, t.fb, 13, dim))
	var v := K.VB(10, [K.HB(8, [K.expand(K.center_v(head)), shut])])
	var tex := Handouts.texture(h)
	if tex != null:
		var pic := Pic.new()
		pic.name = "Pic"
		pic.tex = tex
		v.add_child(K.expand(pic, true))
	else:
		v.add_child(K.expand(K.center_v(K.L("The picture isn't on this device any more. The DM can show it again.", t.fb, 16, light, HORIZONTAL_ALIGNMENT_CENTER, {"wrap": true})), true))
	var text := str(h.get("text", ""))
	if text != "":
		# A long one scrolls: the picture keeps the room.
		var cap := K.L(text, load("res://fonts/Lora.ttf"), 16, light, HORIZONTAL_ALIGNMENT_CENTER, {"wrap": true})
		cap.name = "Text"
		v.add_child(scrolled(cap, func(): return size.y * 0.22, t))
	var closer := "Pinch or double-tap to look closer" if OS.has_feature("mobile") else "Scroll or double-click to look closer"
	if tex == null:
		closer = ""
	# On its side a phone is low: the two lines go left and right of the buttons, for a bigger picture.
	var left := K.L(foot(opts), t.fb, 12, dim)
	var right := K.L(closer, t.fb, 12, dim, HORIZONTAL_ALIGNMENT_RIGHT)
	var row := K.HB(10, [K.expand(K.gap(0)), K.expand(K.center_v(left)), _btn("Close", close, light)])
	if opts.get("remove", Callable()) is Callable and (opts.get("remove", Callable()) as Callable).is_valid():
		row.add_child(_btn("Remove", _remove, light))
	row.add_child(K.expand(K.center_v(right)))
	row.add_child(K.expand(K.gap(0)))
	v.add_child(row)
	var under := K.VB(1, [K.L(foot(opts), t.fb, 12, dim, HORIZONTAL_ALIGNMENT_CENTER, {"wrap": true})])
	if tex != null:
		under.add_child(K.L(closer, t.fb, 12, dim, HORIZONTAL_ALIGNMENT_CENTER, {"wrap": true}))
	v.add_child(under)
	var low := func():
		var on: bool = size.y < 480 * K.S and size.x > 640 * K.S
		under.visible = not on
		left.visible = on
		right.visible = on
		row.get_child(0).visible = not on
		row.get_child(-1).visible = not on
	resized.connect(low)
	low.call()
	var m := MarginContainer.new()
	K.full(m)
	for s in ["left", "right"]:
		m.add_theme_constant_override("margin_" + s, int(14 * K.S))
	m.add_theme_constant_override("margin_top", int(maxf(10 * K.S, K.safe_top(get_viewport()) + 4 * K.S)))
	m.add_theme_constant_override("margin_bottom", int(14 * K.S))
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m.add_child(v)
	add_child(m)
	modulate.a = 0.0
	create_tween().tween_property(self, "modulate:a", 1.0, 0.2)
	# Opened once it has been on screen for a moment: of three that waited for a sleeping phone, only
	# the last is seen, and the others stay New in the list (the review, 2026-12-25).
	create_tween().tween_callback(_mark).set_delay(0.5)
	# A fight that starts while it's up: the small card in its place, so it never covers a turn.
	var net = opts.get("net")
	if net != null and is_instance_valid(net) and not net.in_fight():
		net.fight_changed.connect(_fight_on)

func _fight_on() -> void:
	var net = opts.net
	if net.in_fight() and not is_queued_for_deletion():
		_drop(self)
		_card(get_tree(), h, net)

var _marked := false

func _mark() -> void:
	if not _marked:
		_marked = true
		opened(h, opts)

func close() -> void:
	_mark()
	_drop(self)

var _sure := false

func _remove() -> void:
	if not _sure:
		_sure = true
		var l: Label = find_child("RemoveL", true, false)
		l.text = "Tap again to remove it"
		return
	(opts.remove as Callable).call()
	close()

func _btn(text: String, fn: Callable, col: Color) -> Control:
	var l := K.L(text, t.fb, 15, col, HORIZONTAL_ALIGNMENT_CENTER)
	l.name = text + "L"
	var p := K.P({"fill": Color(col, 0.1), "radius": 18, "border": Color(col, 0.55), "bw": 1.2}, l, [20, 8, 20, 8])
	p.name = text
	K.on_tap(p, fn)
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	return p

# A label in a scroll no taller than `most` gives, and no taller than it needs.
static func scrolled(l: Label, most: Callable, th: Dictionary) -> ScrollContainer:
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	K.slim_scrollbar(sc, th)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.mouse_filter = Control.MOUSE_FILTER_PASS
	sc.add_child(l)
	var fit := func():
		if is_instance_valid(sc) and is_instance_valid(l):
			sc.custom_minimum_size.y = minf(l.get_combined_minimum_size().y, most.call())
	l.resized.connect(fit)
	sc.ready.connect(func():
		fit.call()
		var vp := sc.get_viewport()
		vp.size_changed.connect(fit)  # the phone turned
		sc.tree_exiting.connect(func():
			if vp.size_changed.is_connected(fit):
				vp.size_changed.disconnect(fit)))
	return sc

# The picture itself: whole at first, up to 6 times that; never dragged out of sight.
class Pic extends Control:
	var tex: Texture2D
	var zoom := 1.0
	var off := Vector2.ZERO  # its middle from the control's middle
	var _touch := {}
	var _spread := 0.0
	var _drag := false

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP
		clip_contents = true
		texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		resized.connect(_keep)

	func whole() -> float:
		return minf(size.x / tex.get_width(), size.y / tex.get_height())

	func rect() -> Rect2:
		var sz := tex.get_size() * whole() * zoom
		return Rect2(size / 2.0 + off - sz / 2.0, sz)

	func _draw() -> void:
		if tex != null and size.x > 0 and size.y > 0:
			draw_texture_rect(tex, rect(), false)

	func _keep() -> void:
		var room := (tex.get_size() * whole() * zoom - size) / 2.0
		off = Vector2(clampf(off.x, -maxf(0, room.x), maxf(0, room.x)), clampf(off.y, -maxf(0, room.y), maxf(0, room.y)))
		queue_redraw()

	func closer(k: float, at: Vector2) -> void:
		var z := clampf(zoom * k, 1.0, 6.0)
		off = (at - size / 2.0) - ((at - size / 2.0) - off) * (z / zoom)  # what's under the fingers stays there
		zoom = z
		_keep()

	func _twice(at: Vector2) -> void:
		closer(1.0 / zoom if zoom > 1.05 else 2.5, at)

	func _gui_input(ev: InputEvent) -> void:
		if ev is InputEventScreenTouch:
			if ev.pressed:
				_touch[ev.index] = ev.position
				if ev.double_tap and _touch.size() == 1:
					_twice(ev.position)
			else:
				_touch.erase(ev.index)
			_spread = 0.0
		elif ev is InputEventScreenDrag:
			var was := _mid()
			_touch[ev.index] = ev.position
			if _touch.size() >= 2:
				var ps: Array = _touch.values()
				var d: float = (ps[0] as Vector2).distance_to(ps[1])
				if _spread > 0.0 and d > 0.0:
					closer(d / _spread, _mid())
				_spread = d
			off += _mid() - was
			_keep()
		elif ev is InputEventMagnifyGesture:
			closer(ev.factor, ev.position)
		elif ev is InputEventMouse and ev.device == InputEvent.DEVICE_ID_EMULATION:
			return  # the mouse Android makes up from a finger: the touch itself is above
		elif ev is InputEventMouseButton:
			if ev.button_index == MOUSE_BUTTON_WHEEL_UP and ev.pressed:
				closer(1.15, ev.position)
			elif ev.button_index == MOUSE_BUTTON_WHEEL_DOWN and ev.pressed:
				closer(1.0 / 1.15, ev.position)
			elif ev.button_index == MOUSE_BUTTON_LEFT:
				_drag = ev.pressed
				if ev.pressed and ev.double_click:
					_twice(ev.position)
			else:
				return
		elif ev is InputEventMouseMotion and _drag:
			off += ev.relative
			_keep()
		else:
			return
		accept_event()

	func _mid() -> Vector2:
		var at := Vector2.ZERO
		for p in _touch.values():
			at += p
		return at / maxi(1, _touch.size())

# ---------- the small card in a fight ----------

static func _card(tree: SceneTree, handout: Dictionary, net) -> void:
	_drop(card(tree))
	var th: Dictionary = Themes.get_theme(str(U.dg(net.ch, "display").get("theme", "obsidian")))
	var shut := K.L("✕", th.fb, 18, th.text2)
	shut.name = "CardShut"
	shut.custom_minimum_size = Vector2(40, 44) * K.S
	shut.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	shut.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var words := K.VB(2, [K.L("%s shows you" % str(handout.get("from", "The DM")), th.fb, 13, th.text2),
		K.L(Handouts.name_of(handout), th.fh, 18, th.accent, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}), K.L("Tap to look. It's in your Notes too.", th.fb, 13, th.text)])
	var c := K.P(th.sheet, K.HB(12, [load("res://ui/handout_list.gd").thumb(handout, Vector2(50, 60)), K.expand(K.center_v(words)), K.center_v(shut)]), [12, 10, 8, 10])
	c.name = "Card"
	c.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	c.size_flags_vertical = Control.SIZE_SHRINK_END
	K.on_tap(c, func(): open(tree, handout, net.ch, {"net": net}))
	c.mouse_filter = Control.MOUSE_FILTER_STOP
	# Low on the screen, over the tabs and the turn's buttons; the rest of the screen stays theirs.
	var at := MarginContainer.new()
	at.name = "HandoutCard"
	K.full(at)
	at.mouse_filter = Control.MOUSE_FILTER_IGNORE
	at.add_child(c)
	K.on_tap(shut, func(): _drop(at))
	shut.mouse_filter = Control.MOUSE_FILTER_STOP
	var place := func():
		c.custom_minimum_size.x = minf(at.size.x - 20 * K.S, 400 * K.S)
		at.add_theme_constant_override("margin_bottom", int(minf(84 * K.S, at.size.y * 0.16)))
	at.resized.connect(place)
	_layer(tree).add_child(at)
	place.call()
