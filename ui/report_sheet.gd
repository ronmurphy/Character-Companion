# "Report a problem" (core/report.gd; the user's pick A, mockups/shots/app/report-options.png):
# a note, what goes in, and Send to the host (at a table) or Save as a file. Over any screen:
# the character list's gear opens it, and so does the question after a crash.
extends Control

const K := preload("res://ui/kit.gd")
const Themes := preload("res://ui/themes.gd")
const Report := preload("res://core/report.gd")
const TableNet := preload("res://core/table_net.gd")

var t: Dictionary
var sheets: Array = []  # the characters to put in
var who := ""
var _note: TextEdit
var _with_log := true
var _with_sheets := true
var _status: Label
var _lift: MarginContainer

func setup(theme: Dictionary, characters: Array, intro := "") -> Control:
	t = theme if not theme.is_empty() else Themes.get_theme("obsidian")
	sheets = characters.filter(func(c): return c is Dictionary)
	var names := sheets.map(func(c): return TableNet.char_name(c))
	who = names[0] if names.size() == 1 else ("A player" if names.is_empty() else str(names[0]))
	# At a table, the report is named for the character playing there (the phone with Sela and
	# Snag sent "sela" while playing Snag, 2026-12-07).
	var net = Engine.get_main_loop().root.get_node_or_null("TableNet")
	if net != null and net.role != "" and net.ch is Dictionary and not net.ch.is_empty():
		who = TableNet.char_name(net.ch)
	K.full(self)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.03, 0.05, 0.6)
	K.full(dim)
	add_child(dim)
	K.on_tap(dim, queue_free)
	load("res://ui/back_rule.gd").claim(self, queue_free)  # the phone's Back too
	var v := K.VB(10)
	v.add_child(K.L("Report a problem", t.fh, 22, t.text))
	if intro != "":
		v.add_child(K.L(intro, t.fb, 13, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	v.add_child(K.L("What happened? (optional)", t.fb, 13, t.text2))
	_note = TextEdit.new()
	_note.placeholder_text = "I tapped Send and the goblin didn't lose HP"
	_note.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	_note.custom_minimum_size = Vector2(0, 84) * K.S
	_style_text(_note)
	v.add_child(_note)
	v.add_child(_tick("The app's log (this run and the last)", func(): return _with_log, func(): _with_log = not _with_log))
	if not sheets.is_empty():
		var label := "%s's sheet" % names[0] if names.size() == 1 else "The characters' sheets (%d)" % names.size()
		v.add_child(_tick(label, func(): return _with_sheets, func(): _with_sheets = not _with_sheets))
	if net != null and net.role == "guest" and str(net.status).begins_with("At "):
		v.add_child(_button("Send to %s" % net.table_name, true, _send))
	v.add_child(_button("Save as a file (to email it)", false, _save))
	_status = K.L("", t.fb, 13, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})
	_status.visible = false
	v.add_child(_status)
	var card := K.P(t.sheet, v, [20, 18, 20, 22])
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	_lift = MarginContainer.new()
	_lift.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_lift.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_lift.add_theme_constant_override("margin_bottom", int(8 * K.S))
	_lift.add_child(card)
	add_child(_lift)
	resized.connect(func():
		for side in ["left", "right"]:
			_lift.add_theme_constant_override("margin_" + side, K.sheet_side(size.x)))
	return self

func _text() -> String:
	return Report.build(_note.text, sheets if _with_sheets else [], _with_log)

func _send() -> void:
	var net = TableNet.running(get_tree())
	if net != null and net.send_report(_text(), who):
		_done("Sending your report to %s…" % net.table_name)
	else:
		_say("Not at a table any more: use Save as a file.")

func _save() -> void:
	var p := Report.save(_text(), who)
	if p == "":
		_say("It couldn't be saved on this device.")
		return
	Report.logs_reported()
	_done("Report saved in %s:\n%s\nEmail or message it from the Files app." % [p.get_base_dir().get_file(), p.get_file()])

# Both buttons close the box (the user, 2026-12-07: Save left it open), and a note says what
# happened for a few seconds, over whatever is under it.
func _done(msg: String) -> void:
	var host := get_parent()
	queue_free()
	var note := K.P({"fill": Color(t.bg.fill2, 0.96), "radius": 12, "border": Color(t.accent, 0.5), "bw": 1.0},
		K.L(msg, t.fb, 14, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}), [16, 12, 16, 12])
	note.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var m := MarginContainer.new()
	m.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	m.grow_vertical = Control.GROW_DIRECTION_BEGIN
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side in ["left", "right"]:
		m.add_theme_constant_override("margin_" + side, K.sheet_side(host.size.x) if host is Control else int(16 * K.S))
	m.add_theme_constant_override("margin_bottom", int(24 * K.S))
	m.add_child(note)
	host.add_child(m)
	host.get_tree().create_timer(6.0).timeout.connect(m.queue_free)

func _say(s: String) -> void:
	_status.text = s
	_status.visible = true

func _tick(text: String, on: Callable, flip: Callable) -> Control:
	var box := K.drawn(Vector2(20, 20), func(c: Control):
		var r := Rect2(Vector2(2, 2) * K.S, Vector2(16, 16) * K.S)
		if on.call():
			c.draw_rect(r, t.accent)
			c.draw_polyline(PackedVector2Array([Vector2(5.5, 10), Vector2(8.5, 13.5), Vector2(14.5, 6.5)].map(func(q): return q * K.S)), t.bg.fill2, 2.2 * K.S, true)
		else:
			c.draw_rect(r, Color(t.text2, 0.8), false, 1.5 * K.S))
	var row := K.HB(10, [K.center_v(box), K.expand(K.L(text, t.fb, 14, t.text2))])
	K.on_tap(row, func():
		flip.call()
		box.queue_redraw())
	return row

func _button(text: String, main: bool, fn: Callable) -> Control:
	var l := K.L(text, t.fb, 16, t.bg.fill2 if main else t.text, HORIZONTAL_ALIGNMENT_CENTER)
	var p := K.P({"fill": t.accent, "fill2": Color(t.accent.darkened(0.12)), "radius": 12, "top_hi": Color(1, 1, 1, 0.2)} if main
		else {"fill": Color(t.text, 0.08), "radius": 12, "border": Color(t.text, 0.18), "bw": 1.0}, l, [0, 12, 0, 12])
	K.on_tap(p, fn)
	return p

func _style_text(te: TextEdit) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(t.field.fill, 0.5)
	sb.border_color = Color(t.field.border, 0.6)
	sb.set_border_width_all(int(maxf(1, t.field.bw * K.S)))
	sb.set_corner_radius_all(int(t.field.radius * K.S))
	sb.set_content_margin_all(10 * K.S)
	for st in ["normal", "focus", "read_only"]:
		te.add_theme_stylebox_override(st, sb)
	te.add_theme_font_override("font", t.fb)
	te.add_theme_font_size_override("font_size", int(15 * K.S))
	te.add_theme_color_override("font_color", t.text)
	te.add_theme_color_override("font_placeholder_color", Color(t.text2, 0.7))
	te.add_theme_color_override("caret_color", t.accent)
	te.add_theme_color_override("background_color", Color(0, 0, 0, 0))

# Above the on-screen keyboard on a phone.
func _process(_d: float) -> void:
	var kb := DisplayServer.virtual_keyboard_get_height() if DisplayServer.has_feature(DisplayServer.FEATURE_VIRTUAL_KEYBOARD) else 0
	var scale := get_viewport_rect().size.y / maxf(1.0, DisplayServer.window_get_size().y)
	var want := int(maxf(8 * K.S, kb * scale + 8 * K.S))
	if _lift.get_theme_constant("margin_bottom") != want:
		_lift.add_theme_constant_override("margin_bottom", want)
