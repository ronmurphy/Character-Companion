# The roll box (the user's pick A, 2026-12-28: mockups/shots/app/roll-box-options.jpg): before a player's roll, a card
# at the bottom says what it's for ("Longsword, to hit", "At the Bandit · d20 + 5"), and the player taps Roll.
#   if await RollBox.ask(get_tree(), t, {"title": "Longsword, to hit", "sub": "At the Bandit · d20 + 5"}): …
# more: btn (the button's words, "Roll" without it), was (the roll before it, on the same card: "14 + 5 = 19"),
#   was_for (what that was: "Longsword, to hit"), note (a line in the accent: "Advantage: two d20s, the higher counts"),
#   die (its faces, 20 without it).
#   cancel (true: a Cancel beside Roll, for a roll that can still be taken back; the user, 2026-12-28: "no, wait, I
#   don't want to do that").
#   save (a saving throw's ability, "wis"): the DM's own ask for that save takes its place (drop_save).
# True: Roll was tapped. False: closed (a tap outside, Back, Escape): the asker says what that means.
# With their own dice the number pad (ui/roll_pad.gd) comes after Roll. The DM's rolls have no box, nor one that a card
# asks for already (ui/save_ask.gd, check_ask.gd, death_saves.gd).
extends Control

const K := preload("res://ui/kit.gd")
const Themes := preload("res://ui/themes.gd")

signal answered(go: bool)

var t: Dictionary
var _sent := false
var _went := false
var _lift: MarginContainer

static func ask(tree: SceneTree, theme: Dictionary, more: Dictionary) -> bool:
	var b = load("res://ui/roll_box.gd").new()
	b.setup(theme, more)
	tree.root.add_child(b)
	if b._sent:
		return b._went
	return await b.answered

func setup(theme: Dictionary, more: Dictionary) -> Control:
	t = theme if not theme.is_empty() else Themes.get_theme("obsidian")
	name = "RollBox"
	set_meta("save", str(more.get("save", "")))
	add_to_group("cc_popup")  # the intro tour (ui/tour.gd) waits while it's open
	K.full(self)
	load("res://ui/hold_turn.gd").by(self)
	add_to_group("cc_rolling")  # (ui/dice_moment.gd waits for it)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.03, 0.05, 0.5)
	K.full(dim)
	add_child(dim)
	load("res://ui/back_rule.gd").claim(self, _answer.bind(false))
	K.on_tap(dim, _answer.bind(false))
	var was := str(more.get("was", ""))
	var v := K.VB(6)
	if was != "":
		v.add_child(K.L(str(more.get("was_for", "")), t.fb, 14, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
		var wl := K.L(was, t.fn, 26, t.accent, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})
		wl.name = "RollBoxWas"
		v.add_child(wl)
	else:
		var tl := K.L(str(more.get("title", "Roll")), t.fh, 21, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})
		tl.name = "RollBoxTitle"
		v.add_child(tl)
	if str(more.get("sub", "")) != "":
		var sl := K.L(str(more.sub), t.fb, 15, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})
		sl.name = "RollBoxSub"
		v.add_child(sl)
	if str(more.get("note", "")) != "":
		v.add_child(K.L(str(more.note), t.fb, 14, t.accent, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	var go := K.P({"fill": t.accent, "radius": 22}, K.L(str(more.get("btn", "Roll")), t.fb, 17, t.bg.fill2, HORIZONTAL_ALIGNMENT_CENTER, {"wrap": true}), [20, 11, 20, 11])
	go.name = "RollBoxGo"
	go.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	K.on_tap(go, _answer.bind(true))
	go.mouse_filter = Control.MOUSE_FILTER_STOP
	if more.get("cancel", false) == true:
		var no := K.P({"fill": Color(t.text, 0.06), "radius": 22, "border": t.text2, "bw": 1.4}, K.L("Cancel", t.fb, 17, t.text, HORIZONTAL_ALIGNMENT_CENTER), [20, 11, 20, 11])
		no.name = "RollBoxNo"
		no.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		no.size_flags_stretch_ratio = 0.7
		K.on_tap(no, _answer.bind(false))
		no.mouse_filter = Control.MOUSE_FILTER_STOP
		var both := K.HB(12, [no, go])
		both.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		v.add_child(both)
	else:
		v.add_child(go)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var die := Die.new()
	die.faces = int(more.get("die", 20))
	die.t = t
	die.custom_minimum_size = Vector2(84, 92) * K.S
	die.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var card := K.P({"fill": Color(t.sheet.fill, 0.98), "radius": 18, "border": t.accent, "bw": 2.0, "shadow": true}, K.HB(16, [K.center_v(die), v]), [18, 16, 18, 16])
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	_lift = MarginContainer.new()
	_lift.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_lift.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_lift.add_theme_constant_override("margin_bottom", int(8 * K.S))
	_lift.add_child(card)
	add_child(_lift)
	resized.connect(func():
		var side := maxf(K.sheet_side(size.x), (size.x - 520 * K.S) / 2.0)
		for s in ["left", "right"]:
			_lift.add_theme_constant_override("margin_" + s, int(side)))
	return self

# A keyboard works too (laptops): Enter or Space rolls, Escape closes.
func _unhandled_input(ev: InputEvent) -> void:
	if not (ev is InputEventKey) or not ev.pressed or ev.echo:
		return
	if ev.keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]:
		_answer(true)
	elif ev.keycode == KEY_ESCAPE:
		_answer(false)
	else:
		return
	get_viewport().set_input_as_handled()

# The DM asks for the save this player has a box up for (they heard it said, and were quicker): one save, so the box goes.
# It was left open under the DM's card, inviting a second roll (walkthrough, 2027-01-02).
static func drop_save(tree: SceneTree, ab: String) -> void:
	for b in tree.root.get_children():
		if b.get_script() == load("res://ui/roll_box.gd") and not b.is_queued_for_deletion() and str(b.get_meta("save", "")) == ab:
			b._answer(false)

func _answer(go: bool) -> void:
	if _sent:
		return
	_sent = true
	_went = go
	queue_free()
	answered.emit(go)

# The die to roll, drawn: its outline by its faces, with the most it can show.
class Die extends Control:
	var faces := 20
	var t: Dictionary

	func _draw() -> void:
		var c := size / 2.0
		var r := minf(size.x, size.y) / 2.0 - 2.0
		var sides: int = {4: 3, 6: 4, 8: 4, 10: 4, 100: 4, 12: 5}.get(faces, 6)
		var turn := -PI / 2.0 + (PI / 4.0 if faces == 6 else 0.0)
		var pts := PackedVector2Array()
		for i in sides:
			pts.append(c + Vector2.from_angle(turn + TAU * i / sides) * r)
		draw_colored_polygon(pts, Color(t.accent, 0.16))
		var w := maxf(1.5, 2.0 * K.S)
		draw_polyline(pts + PackedVector2Array([pts[0]]), t.accent, w, true)
		if faces == 20:  # its front face, and the edges to the corners
			var f := PackedVector2Array()
			for i in 3:
				f.append(c + Vector2.from_angle(-PI / 2.0 + TAU * i / 3.0) * r * 0.62)
			draw_polyline(f + PackedVector2Array([f[0]]), t.accent, w * 0.7, true)
			for i in 6:
				draw_line(pts[i], f[(i / 2) % 3], t.accent, w * 0.7, true)
				if i % 2 == 1:
					draw_line(pts[i], f[((i + 1) / 2) % 3], t.accent, w * 0.7, true)
		var fs := int((22 if faces < 100 else 18) * K.S)
		var said := str(faces)
		var sz: Vector2 = t.fn.get_string_size(said, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
		draw_string(t.fn, c + Vector2(-sz.x / 2.0, fs * 0.36), said, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, t.text)
