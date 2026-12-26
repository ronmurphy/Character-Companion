# 2024's Weapon Mastery, for the player (core/mastery.gd has the rules): what a weapon's property does, a
# level 9 Fighter's swap for it, Push and Topple left off, and which kinds of weapon they've picked.
# Opened by the tag on a weapon's line (ui/sheet.gd _mast_tag). A tap changes the sheet at once.
#   if await load("res://ui/mastery.gd").ask(get_tree(), t, ch, "Longsword"): it changed
extends Control

const K := preload("res://ui/kit.gd")
const HoldTurn := preload("res://ui/hold_turn.gd")
const Themes := preload("res://ui/themes.gd")
const Mastery := preload("res://core/mastery.gd")

signal done(changed: bool)

var t: Dictionary
var _ch: Dictionary
var _kind := ""
var _all := false  # the weapons they don't carry too
var _full := false  # tapped one more than they may pick
var _changed := false
var _sent := false
var _card: Control
var _count: Label
var _list: VBoxContainer
var _foot: VBoxContainer  # Done, under the list: in sight on a phone held sideways too
var _sc: ScrollContainer
var _w := 0.0
var _quit_back := true

# The phone's Back is "not now", not closing the app.
func _enter_tree() -> void:
	add_to_group("cc_modal")
	HoldTurn.by(self)  # its answer goes back to the sheet: a turned phone waits for it
	_quit_back = get_tree().quit_on_go_back
	get_tree().quit_on_go_back = false

func _exit_tree() -> void:
	get_tree().quit_on_go_back = _quit_back

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and load("res://ui/back_rule.gd").once(self):  # Android 16 sends it twice
		_finish()

func _unhandled_input(ev: InputEvent) -> void:
	if ev is InputEventKey and ev.pressed and ev.keycode == KEY_ESCAPE:
		_finish()

static func ask(tree: SceneTree, theme: Dictionary, ch: Dictionary, kind := "") -> bool:
	var p = load("res://ui/mastery.gd").new()
	p.name = "MasteryPick"
	p.setup(tree, theme, ch, kind)
	tree.root.add_child(p)
	return await p.done

func _finish() -> void:
	if _sent:
		return
	_sent = true
	done.emit(_changed)
	queue_free()

func setup(tree: SceneTree, theme: Dictionary, ch: Dictionary, kind: String) -> void:
	t = theme if not theme.is_empty() else Themes.get_theme("obsidian")
	_ch = ch
	_kind = kind
	K.full(self)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.03, 0.05, 0.45)
	K.full(dim)
	add_child(dim)
	K.on_tap(dim, _finish)
	_count = K.L("", t.fn, 13, t.text2)
	var head := K.VB(4, [K.grip(t), K.HB(8, [K.expand(K.L("Weapon Mastery", t.fh, 20, t.accent)), K.center_v(_count)])])
	head.name = "Grip"
	_list = K.VB(9)
	_foot = K.VB(0)
	_fill()
	_sc = ScrollContainer.new()
	_sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	K.slim_scrollbar(_sc, t)
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sc.add_child(_list)
	_card = K.P(t.sheet, K.VB(8, [head, _sc, _foot]), [16, 12, 16, 14])
	_card.name = "Card"
	_card.mouse_filter = Control.MOUSE_FILTER_STOP
	_w = K.pick_width(tree.root.get_visible_rect().size)
	_card.custom_minimum_size.x = _w
	add_child(_card)
	K.drag_keep(_card, head, "mastery")
	_place.call_deferred()
	tree.process_frame.connect(_place, CONNECT_ONE_SHOT)

func _place() -> void:
	if is_instance_valid(_card) and is_inside_tree():
		_w = K.pick_width(get_viewport_rect().size)
		_card.custom_minimum_size.x = _w
		K.place_card(self, _card, _sc, _list, _w, "mastery")

func _fill() -> void:
	for box in [_list, _foot]:
		for c in box.get_children():
			box.remove_child(c)
			c.queue_free()
	var mine := Mastery.kinds(_ch)
	var most := Mastery.count(_ch)
	_count.text = "%d of %d kinds" % [mine.size(), most]
	if _kind != "":
		var sw := Mastery.swap_of(_ch, _kind)
		var p := sw if sw != "" else Mastery.own(_kind)
		_list.add_child(_head("%s: %s" % [_kind.to_upper(), p.to_upper()]))
		_list.add_child(_small(str(Mastery.WORDS.get(p, "")), t.text))
		if Mastery.tactical(_ch):
			var f := _flow()
			for q in [Mastery.own(_kind)] + Mastery.SWAPS.filter(func(x): return x != Mastery.own(_kind)):
				f.add_child(_chip(q + (" (its own)" if q == Mastery.own(_kind) else ""), q == p, func():
					Mastery.set_swap(_ch, _kind, q)
					_touched(), "Swap_" + q))
			_list.add_child(_small("Tactical Master: attack with this one instead."))
			_list.add_child(f)
		if p in Mastery.MAY:
			var off := Mastery.is_off(_ch, p)
			var f2 := _flow()
			f2.add_child(_chip("%s on every hit" % p, not off, _set_off.bind(p, false), "MayOn"))
			f2.add_child(_chip("Leave it off", off, _set_off.bind(p, true), "MayOff"))
			_list.add_child(f2)
	_list.add_child(_head("YOUR WEAPONS (%d KINDS)" % most))
	var have := Mastery.carried(_ch)
	var shown := mine + have.filter(func(k): return not (k in mine))
	var rest: Array = load("res://core/srd_items.gd").MASTERY.keys().filter(func(k): return not (k in shown) and Mastery.may_pick(_ch, k))
	rest.sort()
	var fl := _flow()
	for k in shown + (rest if _all else []):
		if Mastery.may_pick(_ch, k):
			fl.add_child(_chip("%s · %s" % [k, Mastery.own(k)], k in mine, _toggle.bind(k), "Kind_" + str(k).replace(" ", "_")))
	if not _all and rest.size():
		fl.add_child(_chip("More weapons ›", false, func():
			_all = true
			_fill(), "More"))
	_list.add_child(fl)
	var said := "That's all %d: take one off first." % most if _full else ("After a long rest you may change one of them." if Mastery.picked(_ch)
		else "The app took the first ones you carry. Tap to pick your own.")
	_list.add_child(_small(said, t.accent if _full else null))
	var fb := _flow()
	fb.add_child(_chip("Done", true, _finish, "Done"))
	_foot.add_child(fb)
	_place.call_deferred()

func _touched() -> void:
	_changed = true
	_fill()

func _set_off(p: String, off: bool) -> void:
	Mastery.set_off(_ch, p, off)
	_touched()

func _toggle(k: String) -> void:
	var l := Mastery.kinds(_ch)
	_full = false
	if k in l:
		l.erase(k)
	elif l.size() < Mastery.count(_ch):
		l.append(k)
	else:
		_full = true
		_fill()
		return
	Mastery.set_kinds(_ch, l)
	_touched()

func _flow() -> HFlowContainer:
	var f := HFlowContainer.new()
	f.add_theme_constant_override("h_separation", int(7 * K.S))
	f.add_theme_constant_override("v_separation", int(7 * K.S))
	return f

func _head(s: String) -> Control:
	return K.L(s, t.fb, 11, t.text2)

func _small(s: String, col = null) -> Control:
	return K.L(s, t.fb, 13, t.text2 if col == null else col, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})

func _chip(text: String, on: bool, fn: Callable, nm: String) -> Control:
	var p := K.P({"fill": Color(t.accent, 0.92) if on else Color(t.bg.fill2, 0.95), "radius": 14, "border": Color(t.accent, 0.9 if on else 0.4), "bw": 1.0},
		K.L(text, t.fb, 15, t.bg.fill2 if on else t.text, HORIZONTAL_ALIGNMENT_CENTER), [13, 7, 13, 7])
	p.name = nm
	K.on_tap(p, fn)
	p.mouse_filter = Control.MOUSE_FILTER_STOP  # after on_tap
	return p
