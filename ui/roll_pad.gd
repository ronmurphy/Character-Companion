# "Enter a real roll" (the user's idea and pick A, 2026-12-07: mockups/shots/app/dice-entry-options.png):
# one box for every roll a player makes with their own dice. Whatever asks gets the number back:
#   var r: Dictionary = await RollPad.ask(get_tree(), t, "Initiative · Snag", "d20", 2)
#   r = {n: what the dice showed, total: n + bonus} | {app: true} (roll it for me) | {cancel: true}
#   (closed with a number typed in: that number, as OK; closed empty: cancel)
# A number pad (big keys, no phone keyboard over the screen); it shows the bonus and adds it.
# The player's choice, the app's dice or their own, is kept on the device: real_dice().
extends Control

const K := preload("res://ui/kit.gd")
const Themes := preload("res://ui/themes.gd")
const PREFS := "user://app.cfg"

signal done(r: Dictionary)

var t: Dictionary
var what := "d20"
var bonus := 0
var lo := 1
var hi := 20
var _typed := ""
var _shown: Label
var _sum: Label
var _ok: Control
var _lift: MarginContainer
var _body: BoxContainer  # the words, then the keys: under them, or beside them (_lay)
var _words: VBoxContainer
var _link: Label
var _sent := false

# Whether this device rolls real dice (Settings → Dice). Saved.
static func real_dice() -> bool:
	var cf := ConfigFile.new()
	cf.load(PREFS)
	return str(cf.get_value("app", "dice", "app")) == "real"

# Said already which dice, here or in Settings (ui/table_call.gd asks once, while a player waits to be let in).
static func chosen() -> bool:
	var cf := ConfigFile.new()
	cf.load(PREFS)
	return cf.has_section_key("app", "dice")

static func set_real_dice(on: bool) -> void:
	var cf := ConfigFile.new()
	cf.load(PREFS)
	cf.set_value("app", "dice", "real" if on else "app")
	cf.save(PREFS)

# The smallest and largest total of dice like "d20", "1d8", "2d6 + 1d4" (bonuses left out).
static func dice_range(expr: String) -> Vector2i:
	var lo := 0
	var hi := 0
	for m in RegEx.create_from_string("(\\d*)d(\\d+)").search_all(expr):
		var n := int(m.get_string(1)) if m.get_string(1) != "" else 1
		lo += n
		hi += n * int(m.get_string(2))
	return Vector2i(maxi(lo, 1), maxi(hi, 1))

# Ask for a real roll. note: a line under the question (advantage: "Roll two d20s, keep the higher").
# whose: the DM typing a player's number ("What did Eri's d20 show?"); "" is the player's own.
static func ask(tree: SceneTree, theme: Dictionary, title: String, dice: String, add: int, note := "", whose := "") -> Dictionary:
	var p = load("res://ui/roll_pad.gd").new()
	p.setup(theme, title, dice, add, note, whose)
	tree.root.add_child(p)
	var r: Dictionary = await p.done
	return r

# A halfling's 1 on a d20 test, typed from their own dice (core/play.gd lucky: Lucky in 2014, Luck in
# 2024): the trait rolls that die again and the new roll counts, so the pad asks once more (the audit,
# 2026-12-22). got: the first pad's answer; luck: the trait's name ("" leaves got as it is); mode "adv"
# or "dis": two d20s, the one kept was typed. The second pad's answer, {luck: what to say} with its n.
# whose: the DM typed that player's 1 (the user's ok, 2026-12-22); they may have rolled it again already,
# so closing the second pad keeps the 1.
static func lucky_again(tree: SceneTree, theme: Dictionary, title: String, add: int, got: Dictionary, luck: String, mode := "", whose := "") -> Dictionary:
	if luck == "" or not got.has("n") or int(got.n) != 1:
		return got
	var r: Dictionary = await ask(tree, theme, title, "d20", add, luck_note(luck, mode) if whose == "" else
		"%s: %s rolls that 1 again, and the new roll counts. Already done? Close this and the 1 stays." % [luck, whose], whose)
	if whose != "" and not r.has("n"):
		return got
	if r.has("n"):
		r["luck"] = luck_said(luck, int(r.n), mode)
	return r

static func luck_note(luck: String, mode := "") -> String:
	return "%s: roll the d20 that shows the 1 again. The new roll counts%s." % [luck,
		"" if mode != "dis" else ": keep the lower of it and your other d20"]

static func luck_said(luck: String, n: int, mode := "") -> String:
	return ("%s: the 1 rolled again, %d" if mode != "dis" else "%s: the 1 rolled again, you kept %d") % [luck, n]

func setup(theme: Dictionary, title: String, dice: String, add: int, note := "", whose := "") -> Control:
	t = theme if not theme.is_empty() else Themes.get_theme("obsidian")
	what = dice
	bonus = add
	var rg := dice_range(dice) if dice != "total" else Vector2i(1, 99)  # "total": a number already added up (the DM typing initiative)
	lo = rg.x
	hi = rg.y
	K.full(self)
	load("res://ui/hold_turn.gd").by(self)
	add_to_group("cc_rolling")  # (ui/dice_moment.gd waits for it)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.03, 0.05, 0.55)
	K.full(dim)
	add_child(dim)
	# The phone's Back is Cancel, as Escape is: not the app, nor the window under the pad (the level-up
	# window, a short rest, the Map screen), which the answer goes back to (Antigravity, 2026-12-14).
	load("res://ui/back_rule.gd").claim(self, _close)
	K.on_tap(dim, _close)
	var v := K.VB(10)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_words = v
	v.add_child(K.L(title, t.fb, 14, t.text2))
	v.add_child(K.L("What's the total?" if dice == "total" else ("What did %s %s show?" % ["your" if whose == "" else whose + "'s", dice] if dice.begins_with("d") else "What did the dice show? (%s)" % dice), t.fh, 21, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	if note != "":
		v.add_child(K.L(note, t.fb, 13, t.accent, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	_shown = K.L("", t.fn, 32, t.text, HORIZONTAL_ALIGNMENT_CENTER)
	var box := K.P({"fill": Color(t.bg.fill, 0.9), "radius": 10, "border": t.accent, "bw": 2.0}, _shown, [12, 6, 12, 6])
	box.custom_minimum_size.x = 120 * K.S
	_sum = K.L("", t.fn, 26, t.accent)
	v.add_child(K.HB(14, [box, K.center_v(_sum)]))
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", int(8 * K.S))
	grid.add_theme_constant_override("v_separation", int(8 * K.S))
	for k in ["1", "2", "3", "4", "5", "6", "7", "8", "9", "⌫", "0", "OK"]:
		var key := _key(k)
		grid.add_child(key)
		if k == "OK":
			_ok = key
	_body = BoxContainer.new()
	_body.vertical = true
	_body.add_theme_constant_override("separation", int(10 * K.S))
	_body.add_child(v)
	_body.add_child(grid)
	# The DM typing a player's number (whose), or a total: nothing for the app to roll (the review,
	# 2026-12-17: the link closed the pad and did nothing).
	if whose == "" and dice != "total":
		var link := K.L("Roll it for me instead", t.fb, 15, t.accent, HORIZONTAL_ALIGNMENT_CENTER)
		link.custom_minimum_size.y = 36 * K.S
		K.on_tap(link, _finish.bind({"app": true}))
		_body.add_child(link)
		_link = link
	var card := K.P(t.sheet, _body, [20, 16, 20, 14])
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	_lift = MarginContainer.new()
	_lift.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_lift.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_lift.add_theme_constant_override("margin_bottom", int(8 * K.S))
	_lift.add_child(card)
	add_child(_lift)
	resized.connect(_lay)
	_show()
	return self

# On a phone held sideways the words and the keys don't fit one above the other (the title went off the top, and
# "roll two d20s and keep the higher" with it): the keys beside the words there.
func _lay() -> void:
	var flat: bool = size.y < 520 * K.S and size.x >= 640 * K.S
	if flat == _body.vertical:
		_body.vertical = not flat
		_body.add_theme_constant_override("separation", int((24 if flat else 10) * K.S))
		if _link != null:
			_link.reparent(_words if flat else _body)
	var side := maxf(8 * K.S, (size.x - 720 * K.S) / 2.0) if flat else maxf(K.sheet_side(size.x), (size.x - 440 * K.S) / 2.0)
	for s in ["left", "right"]:
		_lift.add_theme_constant_override("margin_" + s, int(side))

func _key(k: String) -> Control:
	# OK is Send: the messenger's icon and the word (the user's idea and my pick B, 2026-12-17:
	# mockups/shots/app/dice-pad-send-options.png): it sends the number and the pad closes.
	if k == "OK":
		var hb := K.HB(8, [K.center_v(K.icon("send", t.bg.fill2, 20)), K.L("Send", t.fh, 20, t.bg.fill2)])
		hb.alignment = BoxContainer.ALIGNMENT_CENTER
		var pb := K.P({"fill": t.accent, "radius": 10}, hb, [0, 10, 0, 10])
		pb.custom_minimum_size = Vector2(110, 50) * K.S
		pb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		K.on_tap(pb, _press.bind(k))
		return pb
	var l := K.L(k, t.fn if k != "⌫" else t.fb, 22, t.text, HORIZONTAL_ALIGNMENT_CENTER)
	var p := K.P({"fill": Color(t.text, 0.1), "radius": 10, "border": Color(t.text, 0.15), "bw": 1.0}, l, [0, 10, 0, 10])
	p.custom_minimum_size = Vector2(110, 50) * K.S
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	K.on_tap(p, _press.bind(k))
	return p

func _press(k: String) -> void:
	match k:
		"⌫":
			_typed = _typed.substr(0, maxi(0, _typed.length() - 1))
		"OK":
			if _valid():
				_finish({"n": int(_typed), "total": int(_typed) + bonus})
			return
		_:
			if _typed.length() < 3:
				_typed = (_typed + k).lstrip("0")
	_show()

# Closed (a tap outside, the phone's Back, Escape): a number typed in goes, as OK sends it; only an
# empty pad (or a number the dice can't show) is Cancel. The user, 2026-12-17: "most people, when
# they roll, would roll their dice, then expect to open the dice pad, type in the number, send the
# number to the DM, then close the pad, with the number having been sent."
func _close() -> void:
	if _valid():
		_finish({"n": int(_typed), "total": int(_typed) + bonus})
	else:
		_finish({"cancel": true})

func _valid() -> bool:
	return _typed != "" and int(_typed) >= lo and int(_typed) <= hi

func _show() -> void:
	_shown.text = _typed if _typed != "" else "–"
	var b := ("+ %d" % bonus) if bonus >= 0 else ("− %d" % -bonus)
	if _typed == "":
		_sum.text = b if bonus != 0 else ""
		_sum.label_settings.font_color = t.text2
	elif not _valid():
		_sum.text = "%s shows %d to %d" % [what if what.begins_with("d") else "it", lo, hi]
		_sum.label_settings.font_color = t.danger
	else:
		_sum.text = ("%s = %d" % [b, int(_typed) + bonus]) if bonus != 0 else "= %d" % int(_typed)
		_sum.label_settings.font_color = t.accent
	if _ok:
		_ok.modulate.a = 1.0 if _valid() else 0.45

# A keyboard works too (laptops): digits, Backspace, Enter, Escape.
func _unhandled_input(ev: InputEvent) -> void:
	if not (ev is InputEventKey) or not ev.pressed:
		return
	var kc: int = ev.keycode
	if kc >= KEY_0 and kc <= KEY_9:
		_press(str(kc - KEY_0))
	elif kc >= KEY_KP_0 and kc <= KEY_KP_9:
		_press(str(kc - KEY_KP_0))
	elif kc == KEY_BACKSPACE:
		_press("⌫")
	elif kc == KEY_ENTER or kc == KEY_KP_ENTER:
		_press("OK")
	elif kc == KEY_ESCAPE:
		_close()
	else:
		return
	get_viewport().set_input_as_handled()

func _finish(r: Dictionary) -> void:
	if _sent:
		return
	_sent = true
	queue_free()
	done.emit(r)
