# The HP pad (the user's pick A, 2026-12-09: mockups/shots/app/batch-hp-options.png): a tap on the
# hit points opens a number pad with Damage, Heal and Temp HP. Type a number, or dice ("4d6",
# the d key) that the app rolls. Damage has a type: resistances and the like count as for the DM's
# hits (Play.after_defenses). The sheet applies what comes back (ui/sheet.gd _hp_pad_done):
#   HpPad.open(tree, theme, ch, func(r): ...)   r = {mode: damage|heal|temp, n, type, text, dice}
# n is the number typed or rolled (before resistances); text says the roll ("4d6 (3, 5, 2, 6)").
extends Control

const K := preload("res://ui/kit.gd")
const HoldTurn := preload("res://ui/hold_turn.gd")
const Themes := preload("res://ui/themes.gd")
const Play := preload("res://core/play.gd")
const Rules := preload("res://core/engine.gd")

var t: Dictionary
var ch: Dictionary
var mode := "damage"
var type := ""
var _typed := ""
var _cb: Callable
var _shown: Label
var _type_l: Label
var _types: HFlowContainer
var _modes: HBoxContainer
var _go: Control
var _go_l: Label
var _lift: MarginContainer
var _mid: BoxContainer
var _hint: Label
var _sent := false
var _quit_back := true

static func open(tree: SceneTree, theme: Dictionary, character: Dictionary, done: Callable, start_mode := "damage") -> Control:
	var p = load("res://ui/hp_pad.gd").new()
	p.name = "HpPad"
	p.setup(theme, character, done, start_mode)
	tree.root.add_child(p)
	return p

# The phone's Back closes it (nothing changes), not the app.
func _enter_tree() -> void:
	add_to_group("cc_modal")
	HoldTurn.by(self)  # its answer goes back to the sheet: a turned phone waits for it
	_quit_back = get_tree().quit_on_go_back
	get_tree().quit_on_go_back = false

func _exit_tree() -> void:
	get_tree().quit_on_go_back = _quit_back

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and load("res://ui/back_rule.gd").once(self):  # Android 16 sends it twice
		close()

func setup(theme: Dictionary, character: Dictionary, done: Callable, start_mode := "damage") -> Control:
	t = theme if not theme.is_empty() else Themes.get_theme("obsidian")
	ch = character
	_cb = done
	mode = start_mode
	K.full(self)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.03, 0.05, 0.55)
	K.full(dim)
	add_child(dim)
	K.on_tap(dim, close)
	var hp: Dictionary = Rules.compute(ch).hitPoints
	var all := K.VB(10)
	_mid = BoxContainer.new()
	_mid.add_theme_constant_override("separation", int(10 * K.S))
	all.add_child(_mid)
	var v := K.VB(10)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_mid.add_child(v)
	var nm := str((ch.get("identity", {}) as Dictionary).get("name", "")) if ch.get("identity") is Dictionary else ""
	v.add_child(K.L("%sHP %d / %d%s" % [(nm + " · ") if nm != "" else "", int(hp.current), int(hp.max), ("  ·  +%d temp" % int(hp.temp)) if int(hp.temp) > 0 else ""],
		t.fb, 15, t.text))
	_modes = K.HB(6)
	v.add_child(_modes)
	_shown = K.L("", t.fn, 30, t.text, HORIZONTAL_ALIGNMENT_CENTER)
	_shown.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_type_l = K.L("", t.fb, 14, t.accent, HORIZONTAL_ALIGNMENT_RIGHT)
	_type_l.mouse_filter = Control.MOUSE_FILTER_STOP
	_type_l.name = "TypeLabel"
	K.on_tap(_type_l, func():
		_types.visible = not _types.visible)
	var box := K.P({"fill": Color(t.bg.fill, 0.9), "radius": 10, "border": t.accent, "bw": 2.0}, K.HB(8, [_shown, K.center_v(_type_l)]), [14, 6, 14, 6])
	v.add_child(box)
	_types = K.flow()
	_types.visible = false
	v.add_child(_types)
	var grid := GridContainer.new()
	grid.columns = 3
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", int(8 * K.S))
	grid.add_theme_constant_override("v_separation", int(8 * K.S))
	for k in ["1", "2", "3", "4", "5", "6", "7", "8", "9", "⌫", "0", "d"]:
		grid.add_child(_key(k))
	_mid.add_child(grid)
	_go_l = K.L("", t.fb, 17, t.bg.fill2, HORIZONTAL_ALIGNMENT_CENTER)
	_go = K.P({"fill": t.accent, "radius": 24}, _go_l, [16, 12, 16, 12])
	_go.name = "PadGo"
	_go.mouse_filter = Control.MOUSE_FILTER_STOP
	K.on_tap(_go, _apply)
	all.add_child(_go)
	_hint = K.L("Or dice with the d key: 4d6 is rolled for you.", t.fb, 12, t.text2, HORIZONTAL_ALIGNMENT_CENTER)
	all.add_child(_hint)
	var card := K.P(t.sheet, all, [20, 16, 20, 14])
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	_lift = MarginContainer.new()
	_lift.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_lift.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_lift.add_theme_constant_override("margin_bottom", int(8 * K.S))
	_lift.add_child(card)
	add_child(_lift)
	resized.connect(_shape)
	_types.visibility_changed.connect(_shape)
	_shape()
	_fill()
	return self

# Low and wide (a phone on its side): the keys beside the rest, not under it. One over the other is taller than that
# screen: the name was cut off, and Damage, Heal and Temp HP were under the "Update needed" bar.
func _shape() -> void:
	var room := size.y - K.top_bar
	var low := size.x > size.y and size.x >= 560 * K.S and room < 500 * K.S
	_mid.vertical = not low
	_hint.visible = not low or (room >= 350 * K.S and not _types.visible)
	for s in ["left", "right"]:
		_lift.add_theme_constant_override("margin_" + s, K.sheet_side(size.x, 720.0 if low else 440.0))

func _chip(text: String, on: bool, fn: Callable, nm := "") -> Control:
	var p := K.P({"fill": Color(t.accent, 0.9) if on else Color(t.text, 0.05), "radius": 14, "border": Color(t.accent, 0.55), "bw": 1.0},
		K.L(text, t.fb, 14, t.bg.fill2 if on else t.text, HORIZONTAL_ALIGNMENT_CENTER), [12, 5, 12, 5])
	if nm != "":
		p.name = nm
	K.on_tap(p, fn)
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	return p

func _key(k: String) -> Control:
	var l := K.L(k, t.fn if k != "⌫" else t.fb, 22, t.text, HORIZONTAL_ALIGNMENT_CENTER)
	var p := K.P({"fill": Color(t.text, 0.1), "radius": 10, "border": Color(t.text, 0.15), "bw": 1.0}, l, [0, 9, 0, 9])
	p.custom_minimum_size = Vector2(100, 46) * K.S
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p.name = "Key_" + ("back" if k == "⌫" else k)
	K.on_tap(p, press.bind(k))
	return p

# The modes, the types and the button, as things stand.
func _fill() -> void:
	for box in [_modes, _types]:
		for c in box.get_children():
			c.name = "Gone%d" % c.get_instance_id()
			c.queue_free()
	for m in [["damage", "Damage"], ["heal", "Heal"], ["temp", "Temp HP"]]:
		var mm: String = m[0]
		_modes.add_child(_chip(m[1], mode == mm, func():
			mode = mm
			_fill(), "Mode_" + mm))
	for ty in [""] + Play.DAMAGE_TYPES:
		var y: String = ty
		_types.add_child(_chip(y if y != "" else "No type", type == y.to_lower(), func():
			type = y.to_lower()
			_types.visible = false
			_fill(), "Type_" + (y if y != "" else "none")))
	_type_l.visible = mode == "damage"
	_type_l.text = (type + " ▾") if type != "" else "type ▾"
	if mode != "damage":
		_types.visible = false
	_shown.text = _typed if _typed != "" else "–"
	_go_l.text = _button_text()
	_go.modulate.a = 1.0 if _ok() else 0.45

func _is_dice() -> bool:
	return _typed.contains("d")

# A whole number, or dice: "4d6", "2d8+3", "d10".
func _ok() -> bool:
	if _typed == "":
		return false
	if _is_dice():
		var m := RegEx.create_from_string("^(\\d*)d(\\d+)(\\+\\d+)?$").search(_typed)
		return m != null and int(m.get_string(2)) >= 2 and (m.get_string(1) == "" or int(m.get_string(1)) in range(1, 100))
	return int(_typed) > 0

func _button_text() -> String:
	if _typed == "":
		return {"damage": "Type the damage", "heal": "Type the healing", "temp": "Type the temp HP"}[mode]
	if not _ok():
		return "Dice like 4d6 or 2d8+3"
	var ty := (" " + type) if type != "" else ""
	if _is_dice():
		return {"damage": "Roll %s%s and take it", "heal": "Roll %s and heal", "temp": "Roll %s temp HP"}[mode] % ([_typed, ty] if mode == "damage" else [_typed])
	var n := int(_typed)
	match mode:
		"damage":
			var a: Array = Play.after_defenses(ch, n, type, false, false, {"unsure": true})
			if int(a[0]) != n:
				return "Take %d  (%d%s, %s)" % [int(a[0]), n, ty, str(a[1]).split(" to ")[0]]
			return "Take %d%s" % [n, ty]
		"heal":
			var hp: Dictionary = Rules.compute(ch).hitPoints
			return "Heal %d  (to %d / %d)" % [n, mini(int(hp.max), maxi(0, int(hp.current)) + n), int(hp.max)]
		_:
			var have := int(Rules.compute(ch).hitPoints.temp)
			return ("%d temp HP" % n) if n > have else "You have %d temp HP: the higher stays" % have

func press(k: String) -> void:
	match k:
		"⌫":
			_typed = _typed.substr(0, maxi(0, _typed.length() - 1))
		"d":
			if not _is_dice() and _typed.length() < 3:
				_typed += "d"
		"+":
			if _is_dice() and not _typed.contains("+") and not _typed.ends_with("d"):
				_typed += "+"
		_:
			if _typed.length() < 9:
				_typed = (_typed + k) if (_typed != "" or k != "0") else ""
	_fill()

func _apply() -> void:
	if not _ok() or _sent:
		return
	var n := int(_typed)
	var text := ""
	var dice := []
	if _is_dice():
		var expr := ("1" + _typed) if _typed.begins_with("d") else _typed
		Play.take_dice()
		var r: Dictionary = Play.roll(expr)
		dice = Play.take_dice()
		n = int(r.total)
		text = str(r.text)
	if mode == "temp" and not _is_dice() and n <= int(Rules.compute(ch).hitPoints.temp):
		return
	_sent = true
	var r := {"mode": mode, "n": n, "type": type, "text": text, "dice": dice}
	close()
	_cb.call(r)

# A keyboard works too (laptops): digits, d, +, Backspace, Enter, Escape.
func _unhandled_input(ev: InputEvent) -> void:
	if not (ev is InputEventKey) or not ev.pressed:
		return
	var kc: int = ev.keycode
	if kc >= KEY_0 and kc <= KEY_9:
		press(str(kc - KEY_0))
	elif kc >= KEY_KP_0 and kc <= KEY_KP_9:
		press(str(kc - KEY_KP_0))
	elif kc == KEY_D:
		press("d")
	elif kc == KEY_PLUS or kc == KEY_KP_ADD or (kc == KEY_EQUAL and ev.shift_pressed):
		press("+")
	elif kc == KEY_BACKSPACE:
		press("⌫")
	elif kc == KEY_ENTER or kc == KEY_KP_ENTER:
		_apply()
	elif kc == KEY_ESCAPE:
		close()
	else:
		return
	get_viewport().set_input_as_handled()

func close() -> void:
	name = "HpPadGone"
	queue_free()
