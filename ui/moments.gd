# A heart on a moment worth remembering (the user's picks, 2026-12-24: hearts in the History and
# "a simple heart button" on the player's bar that "will flag the action, either previous or current,
# as worth a note, then show a text input box for a simple description"): for the group's weekly comic
# and the recap. A tap opens this card: which action (the latest three, the newest picked; or none of
# them: a joke has no roll), and a few words.
# A mark is a line of the combat history (core/table_net.gd log_put), so everyone gets it and it's in
# everyone's file (core/play_history.gd): {id, k: "mark", by: the player's name, dev, of: the marked
# line's id ("" for none), about: that line in words, text, at, late: the seconds it took to type}.
# One a player and line: a second tap changes it, or takes it off (undone).
extends Control

const K := preload("res://ui/kit.gd")
const COL := Color("#e8506e")
const TEXT_MAX := 160
const LATEST := 3

var t: Dictionary
var net
var _only := ""  # the one line it's about (a heart in the History), "" to choose
var _edit := ""  # this device's own heart being changed, one with no line to it
var _lines: Array = []  # [{id, title, sub}] to choose from, the newest first
var _of := ""
var _at := 0.0
var _text: LineEdit
var _typed := false
var _title: Control
var _scroll: ScrollContainer
var _pick: VBoxContainer
var _who: Label
var _go: HBoxContainer
var _center: CenterContainer
var _card: Control

# The lines to choose from, newest first: what somebody did, as this device's History shows it.
static func latest(table, n := LATEST) -> Array:
	var CL = load("res://ui/combat_log.gd")
	var out := []
	for i in range(table.combat_log.size() - 1, -1, -1):
		var e = table.combat_log[i]
		if e is Dictionary and CL.shown(e, table.is_dm()) and str(e.get("k", "")) != "mark" and e.get("undone", false) != true \
				and (str(e.get("k", "")) != "fight" or e.get("stab", false) or e.get("revive", false)):  # a turn's or a round's own line isn't an action
			out.append(e)
			if out.size() >= n:
				break
	return out

# A line's hearts, the oldest first.
static func marks(table, id: String) -> Array:
	return table.combat_log.filter(func(e): return e is Dictionary and str(e.get("k", "")) == "mark" and str(e.get("of", "")) == id and e.get("undone", false) != true) if id != "" else []

# This device's own heart on a line, or {}.
static func mine(table, id: String) -> Dictionary:
	for e in marks(table, id):
		if str(e.get("dev", "")) == table.my_id():
			return e
	return {}

static func my_name(table) -> String:
	for p in table.players():
		if str(p.get("id", "")) == table.my_id():
			return str(p.get("name", "?"))
	return "?"

# Put a heart on a line ("" for none), or change the words of this device's own there (or of the one
# given: one with no line). secs: how long ago the tap was.
static func put(table, of: String, text: String, secs := 0.0, own := "") -> String:
	var said := " ".join(text.split("\n")).strip_edges().left(TEXT_MAX)
	var have: Dictionary = mine(table, of) if own == "" else table.log_entry(own)
	if not have.is_empty():
		table.log_put({"id": str(have.id), "text": said})
		return str(have.id)
	var now := Time.get_unix_time_from_system()
	var m := {"id": table.new_id(), "k": "mark", "by": my_name(table), "dev": table.my_id(), "of": of, "text": said, "at": now - secs, "late": int(secs)}
	var e: Dictionary = table.log_entry(of) if of != "" else {}
	if not e.is_empty():
		# As a player's History says it: the DM's own words can have a creature's hit points.
		m["about"] = str(load("res://ui/combat_log.gd").words(e, load("res://ui/themes.gd").get_theme("obsidian"), false)[0])
		if e.get("dm_only", false) == true:
			m["dm_only"] = true
	table.log_put(m)
	return str(m.id)

static func take_off(table, id: String) -> void:
	if table.log_entry(id).is_empty():
		return  # the DM cleared the History meanwhile: nothing to take off, and no empty line in it
	table.log_put({"id": id, "undone": true})

# The heart for a bar or a line: filled, or an outline (nobody's yet).
static func heart(theme: Dictionary, fn: Callable, on := true, sz := 20.0, pad := [10, 5, 10, 5]) -> Control:
	var p := K.P({"fill": Color(COL, 0.14) if on else Color(theme.text, 0.04), "radius": 12, "border": Color(COL, 0.7) if on else Color(theme.text2, 0.35), "bw": 1.0},
		K.center_v(K.glyph("hp" if on else "heart_o", COL if on else theme.text2, sz, 0.86)), pad)
	p.name = "Heart"
	K.on_tap(p, fn)
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	return p

# "Mark this moment", a row of the table's card (ui/map_view.gd, ui/table_map.gd): with no fight on there's
# no bar to have the heart.
static func row(theme: Dictionary, fn: Callable) -> Control:
	var p := K.P({"fill": Color(theme.accent, 0.05), "radius": 10, "border": Color(theme.accent, 0.25), "bw": 1.0},
		K.HB(8, [K.center_v(K.glyph("hp", COL, 18, 0.86)), K.expand(K.VB(0, [K.L("Mark this moment", theme.fb, 15, theme.text), K.L("A few words to remember it by", theme.fb, 12, theme.text2)]))]), [10, 8, 10, 8])
	p.name = "MomentRow"
	K.on_tap(p, fn)
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	return p

# of: a line's id (a heart in the History), "?" to choose; own: this device's own heart, to change.
static func open(tree: SceneTree, theme: Dictionary, table, of := "?", own := "") -> Control:
	var old := tree.root.get_node_or_null("MomentCard")
	if old != null:
		old.name = "MomentCardGone"
		old.queue_free()
	var c = load("res://ui/moments.gd").new()
	c.t = theme
	c.net = table
	c.name = "MomentCard"
	c._only = "" if of == "?" else of
	c._edit = own
	var CL = load("res://ui/combat_log.gd")
	var list: Array = [] if own != "" else (latest(table) if of == "?" else [table.log_entry(of)])
	for e in list:
		var w: Array = CL.words(e, theme, table.is_dm(), load("res://core/hurt.gd").on(table))
		c._lines.append({"id": str(e.get("id", "")), "title": str(w[0]), "sub": str(w[1])})
	c._of = str(c._lines[0].id) if c._lines.size() else ""
	tree.root.add_child(c)
	return c

func _ready() -> void:
	K.full(self)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_at = Time.get_unix_time_from_system()
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.03, 0.05, 0.5)
	K.full(dim)
	add_child(dim)
	K.on_tap(dim, close)
	load("res://ui/back_rule.gd").claim(self, close)  # the phone's Back too
	var v := K.VB(10)
	_title = K.HB(8, [K.center_v(K.glyph("hp", COL, 22, 0.86)), K.expand(K.center_v(K.L("A moment to remember", t.fh, 20, t.accent)))])
	v.add_child(_title)
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	K.slim_scrollbar(_scroll, t)
	_pick = K.VB(6)
	_pick.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(_pick)
	v.add_child(_scroll)
	_text = LineEdit.new()
	_text.name = "Words"
	_text.max_length = TEXT_MAX
	_text.placeholder_text = "What happened? A few words, or none"
	K.field(_text, t, 15)
	_text.text_changed.connect(func(_s): _typed = true)
	_text.text_submitted.connect(func(_s): _save())
	v.add_child(_text)
	_who = K.L("", t.fb, 12, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})
	v.add_child(_who)
	_go = K.HB(8)
	v.add_child(_go)
	var card := K.P({"fill": Color(t.sheet.fill, 0.98), "radius": 18, "border": t.accent, "bw": 1.5, "shadow": true}, v, [18, 14, 18, 16])
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	card.custom_minimum_size.x = minf(get_viewport_rect().size.x - 24 * K.S, 440 * K.S)
	_center = CenterContainer.new()
	K.full(_center)
	_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_center.add_child(card)
	add_child(_center)
	_card = card
	_fill()

func _process(_d: float) -> void:
	if _center != null:
		_center.offset_bottom = -K.keyboard(self)  # over the phone's keyboard
		_fit()

# In the room there is: a phone held sideways has less than half of its height left over its keyboard
# (the review, 2026-12-24: the words were typed blind under it). The lines to choose from scroll, and
# when that isn't enough the title and the note under the words go too, so the words and Save stay.
func _fit() -> void:
	if _pick.get_children().any(func(c): return c.is_queued_for_deletion()):
		return  # just filled again: the old rows are still in it until this frame ends
	var room := get_viewport_rect().size.y + _center.offset_bottom - 12 * K.S
	var all := _pick.get_combined_minimum_size().y
	var rest := _card.get_combined_minimum_size().y - _scroll.custom_minimum_size.y
	var more := 0.0 if _title.visible else _extra
	var one := (_pick.get_child(0) as Control).get_combined_minimum_size().y if _pick.get_child_count() else 0.0
	var bare := rest + more + minf(all, one) > room
	if bare == _title.visible:
		if bare:
			_extra = 0.0
			for c in [_title, _who]:
				_extra += c.get_combined_minimum_size().y + 10 * K.S
		_title.visible = not bare
		_who.visible = not bare
		return  # its new height on the next frame
	var h := clampf(room - rest, 0.0, all)
	if h < minf(all, one) * 0.8:
		h = 0.0  # no room for one line: not a sliver of it
	if absf(h - _scroll.custom_minimum_size.y) > 0.5:
		_scroll.custom_minimum_size.y = h
		_show = 2
	elif _show > 0:
		_show -= 1  # the list has its new height from the next frame on
		if _show == 0:
			_show_picked()

var _extra := 0.0  # what the title and the note take, while they're away
var _show := 0

func _show_picked() -> void:
	for r in _pick.get_children():
		if r.get_meta("on", false) and is_instance_valid(_scroll):
			_scroll.ensure_control_visible(r)

func _fill() -> void:
	for box in [_pick, _go]:
		for c in box.get_children():
			c.name = "Gone%d" % c.get_instance_id()  # the new ones take the names (Godot renames a clash)
			c.queue_free()
	for k in _lines.size():
		_pick.add_child(_row("Line%d" % k, str(_lines[k].id), str(_lines[k].title), str(_lines[k].sub)))
	if _only == "" and _edit == "" and _lines.size():
		_pick.add_child(_row("LineNone", "", "Something else", "a joke, a plan, a door kicked in"))
	var have := _have()
	_who.text = "Only you see this one." if net.log_entry(_of if _edit == "" else _edit).get("dm_only", false) == true else "Everyone at the table sees it in the History."
	if not _typed:
		_text.text = str(have.get("text", ""))
		_text.caret_column = _text.text.length()
	_go.add_child(_btn("Save" if have.is_empty() else "Change it", true, _save, "SaveMoment"))
	if not have.is_empty():
		_go.add_child(_btn("Take the heart off", false, func():
			take_off(net, str(have.id))
			close(), "HeartOff"))
	_go.add_child(_btn("Cancel", false, close, "CancelMoment"))

func _have() -> Dictionary:
	return net.log_entry(_edit) if _edit != "" else mine(net, _of)

func _row(nm: String, id: String, title: String, sub: String) -> Control:
	var on := id == _of
	var v := K.VB(0, [K.L(title, t.fb, 14, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"clip": true})])
	if sub != "":
		v.add_child(K.L(sub, t.fb, 12, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"clip": true}))
	var row := K.HB(8, [K.center_v(K.glyph("hp" if on else "heart_o", COL if on else t.text2, 17, 0.86)), K.expand(v)])
	var p := K.P({"fill": Color(COL, 0.13) if on else Color(t.text, 0.04), "radius": 11, "border": Color(COL, 0.75) if on else Color(t.accent, 0.25), "bw": 1.0}, row, [10, 6, 10, 6])
	p.name = nm
	p.set_meta("on", on)
	if _only == "":
		K.on_tap(p, func():
			_of = id
			_fill())
	p.mouse_filter = Control.MOUSE_FILTER_PASS  # a drag scrolls the list
	return p

func _btn(text: String, main: bool, fn: Callable, nm: String) -> Control:
	var p := K.P({"fill": Color(t.accent, 0.9) if main else Color(t.text, 0.05), "radius": 12, "border": Color(t.accent, 0.55), "bw": 1.0},
		K.L(text, t.fb, 15, t.bg.fill2 if main else t.text, HORIZONTAL_ALIGNMENT_CENTER), [14, 8, 14, 8])
	p.name = nm
	K.on_tap(p, fn)
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	return p

func _save() -> void:
	put(net, _of, _text.text, Time.get_unix_time_from_system() - _at, _edit)
	net.say("mark", "Saved with a heart.", 2.5)
	close()

func close() -> void:
	name = "MomentCardGone"
	queue_free()
