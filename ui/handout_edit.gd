# The DM makes a handout ready, or shows it (ui/handout_list.gd's rows; core/handouts.gd). One window
# for each: what it's called and what it says, with See it (as the players will) and Delete; and who
# it's shown to, everyone or one player.
extends Control

const K := preload("res://ui/kit.gd")
const Handouts := preload("res://core/handouts.gd")
const List := preload("res://ui/handout_list.gd")
const View := preload("res://ui/handout_view.gd")

var ch: Dictionary  # the DM's own: the map this opened from can be gone before Save
var net
var t: Dictionary
var h: Dictionary  # {} for a new one
var kind := "letter"
var done: Callable
var bytes := PackedByteArray()  # a new picture, made smaller, until Save
var title: LineEdit
var field: TextEdit
var to := "all"
var _body: VBoxContainer
var _busy := false  # the picture is still being made ready
var _sure := false

static func _open(mv_, net_, h_: Dictionary, done_: Callable) -> Control:
	var tree: SceneTree = mv_.get_tree()
	var cl: CanvasLayer = tree.root.get_node_or_null("HandoutEdit")
	if cl == null:
		cl = CanvasLayer.new()
		cl.name = "HandoutEdit"
		cl.layer = 56  # under the letter and the picture See it opens
		tree.root.add_child(cl)
	for old in cl.get_children():
		old.queue_free()
	var v = load("res://ui/handout_edit.gd").new()
	v.ch = mv_.ch
	v.net = net_
	v.t = mv_.t
	v.h = h_
	v.done = done_
	cl.add_child(v)
	return v

# A new one (h {}), or one to change.
static func open(mv_, net_, h_: Dictionary, kind_: String, done_: Callable) -> Control:
	var v := _open(mv_, net_, h_, done_)
	v.kind = kind_
	v._edit()
	return v

static func show_to(mv_, net_, h_: Dictionary, done_: Callable) -> Control:
	var v := _open(mv_, net_, h_, done_)
	v._show()
	return v

# + Picture: the device's own file window, then the new handout.
static func pick(mv_, net_, done_: Callable) -> void:
	var fd := FileDialog.new()
	fd.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	fd.access = FileDialog.ACCESS_FILESYSTEM
	fd.use_native_dialog = true
	fd.filters = PackedStringArray(["*.png, *.jpg, *.jpeg, *.webp ; Pictures"])
	fd.title = "Choose a picture to show the players"
	mv_.add_child(fd)
	fd.file_selected.connect(func(path: String):
		fd.queue_free()
		picked(mv_, net_, FileAccess.get_file_as_bytes(path), done_))
	fd.canceled.connect(fd.queue_free)
	fd.popup_centered_ratio(0.9)

static func picked(mv_, net_, b: PackedByteArray, done_: Callable) -> Control:
	var v := open(mv_, net_, {}, "picture", done_)
	v._ready_picture(b)
	return v

func _ready() -> void:
	K.full(self)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	load("res://ui/back_rule.gd").claim(self, _shut)
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.03, 0.05, 0.55)
	K.full(dim)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)  # a tap beside it does nothing: what's typed isn't lost by a slip
	_body = K.VB(10)
	var card := K.P(t.sheet, _body, [18, 14, 18, 16])
	card.name = "Card"
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	var holder := MarginContainer.new()
	holder.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)  # at the top: the keyboard comes up from the bottom
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var side := func():
		var s := K.sheet_side(get_viewport_rect().size.x)
		holder.add_theme_constant_override("margin_left", s)
		holder.add_theme_constant_override("margin_right", s)
	side.call()
	resized.connect(side)
	holder.add_theme_constant_override("margin_top", int(maxf(24 * K.S, K.safe_top(get_viewport()) + 8 * K.S)))
	holder.add_child(card)
	add_child(holder)

func _shut() -> void:
	queue_free()

func _btn(text: String, fn: Callable, filled := false, col = null) -> Control:
	var c: Color = t.accent if col == null else col
	var l := K.L(text, t.fb, 15, t.bg.fill2 if filled else c, HORIZONTAL_ALIGNMENT_CENTER)
	var p := K.P({"fill": c if filled else Color(0, 0, 0, 0), "radius": 19, "border": c, "bw": 1.5}, l, [16, 8, 16, 8])
	p.name = text.replace(" ", "").replace("›", "")
	K.on_tap(p, fn)
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	return p

# ---------- making one, or changing it ----------

func _edit() -> void:
	var fresh := h.is_empty()
	var picture := kind == "picture"
	_body.add_child(K.L(("New %s" if fresh else "Change the %s") % kind, t.fh, 20, t.accent))
	title = LineEdit.new()
	title.name = "Title"
	title.max_length = Handouts.TITLE_MAX
	title.placeholder_text = "What it's called (the players see this)"
	title.text = str(h.get("title", ""))
	K.field(title, t, 16, 9)
	field = TextEdit.new()
	field.name = "Text"
	field.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	field.custom_minimum_size.y = (64 if picture else 150) * K.S
	field.placeholder_text = "A line under it, if you like" if picture else "What the letter says"
	field.text = str(h.get("text", ""))
	load("res://ui/note_write.gd").style_box(field, t)
	if picture:
		var box := K.HB(12, [_thumb_box(), K.expand(K.center_v(title))])
		box.name = "PicRow"
		_body.add_child(box)
	else:
		_body.add_child(title)
	_body.add_child(field)
	if h.get("shown") is Array and h.shown.size() > 0:
		_body.add_child(K.L("The players keep the one they were shown. Show it again to change theirs.", t.fb, 12, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	_body.add_child(_said())
	var row := HFlowContainer.new()
	row.add_theme_constant_override("h_separation", int(8 * K.S))
	row.add_theme_constant_override("v_separation", int(8 * K.S))
	for b in [_btn("Save", _save, true), _btn("Cancel", _shut, false, t.text2), _btn("See it", _see)]:
		row.add_child(b)
	if not fresh:
		row.add_child(_btn("Delete", _delete, false, t.danger))
	_body.add_child(row)
	if fresh and not OS.has_feature("mobile"):
		(title if picture else field).grab_focus.call_deferred()

func _thumb_box() -> Control:
	var c := List.thumb(h if not h.is_empty() else {"kind": "picture"}, Vector2(72, 84))
	c.name = "Thumb"
	return c

func _said() -> Label:
	var l := K.L("", t.fb, 13, t.danger, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})
	l.name = "Said"
	l.visible = false
	return l

func _tell(text: String, bad := true) -> void:
	var l: Label = _body.find_child("Said", true, false)
	l.text = text
	l.add_theme_color_override("font_color", t.danger if bad else t.text2)
	l.visible = text != ""

# The picture made smaller on a thread of its own (a phone's photo is 12 to 50 million dots).
func _ready_picture(b: PackedByteArray) -> void:
	_busy = true
	_tell("Making the picture ready…", false)
	_shrink(b, weakref(self))

# Static: the thread is seen to its end when the window is shut meanwhile.
static func _shrink(b: PackedByteArray, win: WeakRef) -> void:
	var th := Thread.new()
	th.start(func(): return Handouts.shrink(b))
	while th.is_alive():
		await Engine.get_main_loop().process_frame
	var out: PackedByteArray = th.wait_to_finish()
	var v = win.get_ref()
	if v != null and not v.is_queued_for_deletion():
		v._picture_ready(out)

func _picture_ready(out: PackedByteArray) -> void:
	_busy = false
	bytes = out
	if bytes.is_empty():
		_tell("That file isn't a picture the app can read (PNG, JPEG or WebP).")
		return
	_tell("")
	var img: Image = Handouts.Portraits.image_from_bytes(bytes)
	var tr: TextureRect = _body.find_child("Thumb", true, false).find_children("*", "TextureRect", true, false)[0]
	tr.texture = ImageTexture.create_from_image(img)

# As it is in the window now, or {} with the reason said.
func _now() -> Dictionary:
	if _busy:
		return {}
	var x := h.duplicate()
	x.merge({"kind": kind, "title": title.text.strip_edges(), "text": field.text.strip_edges().left(Handouts.TEXT_MAX)}, true)
	if kind == "letter" and x.text == "":
		_tell("What does the letter say?")
		field.grab_focus()
		return {}
	if kind == "picture" and h.is_empty() and bytes.is_empty():
		_tell("Choose another picture: Cancel, then + Picture.")
		return {}
	return x

func _save() -> void:
	var x := _now()
	if x.is_empty():
		return
	if h.is_empty():
		var file := ""
		if kind == "picture":
			file = Handouts.keep_bytes(bytes, Handouts.ext_of(bytes))
			if file == "":
				_tell("The picture couldn't be saved on this device. Is it full?")
				return
		Handouts.dm_add(ch, kind, x.title, x.text, file)
	else:
		h["title"] = x.title
		h["text"] = x.text
	done.call()
	_shut()

# As the players will see it, over this window.
func _see() -> void:
	var x := _now()
	if x.is_empty():
		return
	x["from"] = net.char_name(ch) if net != null else "The DM"
	if h.is_empty() and kind == "picture":
		x["bytes"] = bytes  # not a file yet
	get_viewport().gui_release_focus()  # the keyboard goes down
	View.open(get_tree(), x, ch, {"preview": true})

func _delete() -> void:
	if not _sure:
		_sure = true
		(_body.find_child("Delete", true, false).find_children("*", "Label", true, false)[0] as Label).text = "Tap again to delete"
		return
	Handouts.dm_remove(ch, str(h.id))
	done.call()
	_shut()

# ---------- showing it ----------

func _choices() -> Array:
	var out := []
	if net == null or net.role == "":
		return out
	var devs: Array = net.handout_devs("all")
	if devs.size() > 1:
		out.append(["all", "Everyone"])
	for pl in net.players():
		if str(pl.get("id", "")) in devs:
			out.append([str(pl.id), str(pl.get("name", "?")) + (" (away)" if pl.get("away", false) else "")])
	return out

func _show() -> void:
	for c in _body.get_children():
		_body.remove_child(c)
		c.queue_free()
	_body.add_child(K.HB(12, [List.thumb(h, Vector2(54, 64)), K.expand(K.center_v(K.VB(2, [K.L("Show to the players", t.fb, 13, t.text2), K.L(Handouts.name_of(h), t.fh, 20, t.accent, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})])))]))
	var opts := _choices()
	if opts.is_empty():
		_body.add_child(K.L("No players are at your table yet. It waits here until they are.", t.fb, 15, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
		_body.add_child(K.HB(10, [_btn("Close", _shut), _btn("See it", _see_shown)]))
		return
	if not opts.any(func(o): return o[0] == to):
		to = opts[0][0]
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", int(8 * K.S))
	flow.add_theme_constant_override("v_separation", int(8 * K.S))
	for o in opts:
		var on: bool = o[0] == to
		var chip := K.P({"fill": t.accent if on else Color(0, 0, 0, 0), "radius": 16, "border": t.accent if on else t.text2, "bw": 1.5},
			K.L(o[1], t.fb, 15, t.bg.fill2 if on else t.text2, HORIZONTAL_ALIGNMENT_CENTER), [14, 6, 14, 6])
		chip.name = "To " + str(o[1])
		K.on_tap(chip, func():
			to = o[0]
			_show())
		chip.mouse_filter = Control.MOUSE_FILTER_STOP
		flow.add_child(chip)
	_body.add_child(flow)
	var how := "In the fight, a small card says it came: they open it when they like." if net.in_fight() else \
		("It fills their screen." if str(h.get("kind", "")) == "picture" else "A raven brings it to their screen.")
	_body.add_child(K.L(how + " It stays in their Notes.", t.fb, 13, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	_body.add_child(_said())
	_body.add_child(K.HB(10, [_btn("Show it", _go, true), _btn("Cancel", _shut, false, t.text2), _btn("See it", _see_shown)]))

func _see_shown() -> void:
	View.open(get_tree(), h.merged({"from": net.char_name(ch) if net != null else "The DM"}), ch, {"preview": true})

func _go() -> void:
	if not net.linked():
		_tell("The table can't be reached just now. Try again when you're back at it.")
		return
	if net.show_handout(h, to) == 0:
		_tell("Its picture isn't on this device any more: delete it, and add it again." if str(h.get("kind", "")) == "picture" and net.handout_devs(to).size() else "They've left the table. Try again when they're back.")
		return
	net.say("handout", "Shown to %s: %s." % [net.note_to_name(to), Handouts.name_of(h)], 3)
	done.call()
	_shut()
