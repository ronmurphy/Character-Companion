# A heart on a moment worth remembering (the user's picks, 2026-12-24: hearts in the History and
# "a simple heart button" on the player's bar that "will flag the action, either previous or current,
# as worth a note, then show a text input box for a simple description"): for the group's weekly comic
# and the recap. A tap opens this card: which action (the latest three, the newest picked; or none of
# them: a joke has no roll), and a few words.
# A mark is a line of the combat history (core/table_net.gd log_put), so everyone gets it and it's in
# everyone's file (core/play_history.gd): {id, k: "mark", by: the player's name, dev, of: the marked
# line's id ("" for none), about: that line in words, people: who did or said it, by name, way: "did" or "said"
# (ui/moment_people.gd), text, at, late: the seconds it took to type}.
# One a player and line: a second tap changes it, or takes it off (undone).
extends Control

const K := preload("res://ui/kit.gd")
const People := preload("res://ui/moment_people.gd")
const COL := Color("#e8506e")
const GOLD := Color("#e6b34c")  # a natural 20's; on a light theme deeper, its words the most
const GOLD_LIGHT := [Color("#b97c12"), Color("#875a04")]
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
var _all: Array = []  # who can be picked (ui/moment_people.gd everyone)
var _people: Array = []  # …and who is, by name
var _way := "did"
var _chosen := false  # a face or Did / Said was tapped: another line doesn't change them any more
var _mid: BoxContainer  # the lines, and who beside them (a phone held sideways) or under them
var _side: VBoxContainer
var _head: HBoxContainer
var _faces: HFlowContainer
var _faces_sc: ScrollContainer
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
# who: {people: [names], way: "did" or "said"} (ui/moment_people.gd), {}: as it was.
static func put(table, of: String, text: String, secs := 0.0, own := "", who := {}) -> String:
	var said := " ".join(text.split("\n")).strip_edges().left(TEXT_MAX)
	var have: Dictionary = mine(table, of) if own == "" else table.log_entry(own)
	if not have.is_empty():
		table.log_put({"id": str(have.id), "text": said}.merged(who))
		return str(have.id)
	var now := Time.get_unix_time_from_system()
	var m := {"id": table.new_id(), "k": "mark", "by": my_name(table), "dev": table.my_id(), "of": of, "text": said, "at": now - secs, "late": int(secs)}.merged(who)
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

# A player's natural 20 or 1 has a heart by itself (core/naturals.gd): gold, or grey and cracked. Red is for the ones people tap.
static func nat_col(theme: Dictionary, n: int, words := false) -> Color:
	if n != 20:
		return theme.text2
	return GOLD if (theme.text as Color).get_luminance() > 0.5 else GOLD_LIGHT[1 if words else 0]

static func nat_key(n: int) -> String:
	return "hp" if n == 20 else "heart_broken"

# The heart for a bar or a line: filled, or an outline (nobody's yet). nat: 20 or 1, the line's own by itself.
static func heart(theme: Dictionary, fn: Callable, on := true, sz := 20.0, pad := [10, 5, 10, 5], nat := 0) -> Control:
	var col: Color = COL if on else (nat_col(theme, nat) if nat > 0 else theme.text2)
	var lit := on or nat > 0
	var p := K.P({"fill": Color(col, 0.14) if lit else Color(theme.text, 0.04), "radius": 12, "border": Color(col, 0.7) if lit else Color(theme.text2, 0.35), "bw": 1.0},
		K.center_v(K.glyph("hp" if on else (nat_key(nat) if nat > 0 else "heart_o"), col, sz, 0.86)), pad)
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
	_mid = BoxContainer.new()
	_mid.mouse_filter = Control.MOUSE_FILTER_PASS
	_mid.vertical = true
	_mid.add_theme_constant_override("separation", int(GAP * K.S))
	_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_mid.add_child(_scroll)
	_head = K.HB(6)
	_faces = K.flow(2, 4)
	_faces.name = "Faces"
	_faces.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_faces_sc = ScrollContainer.new()
	_faces_sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	K.slim_scrollbar(_faces_sc, t)
	_faces_sc.add_child(_faces)
	_side = K.VB(6, [_head, _faces_sc])
	_side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_side.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_mid.add_child(_side)
	v.add_child(_mid)
	_text = LineEdit.new()
	_text.name = "Words"
	_text.max_length = TEXT_MAX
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
	_center = CenterContainer.new()
	K.full(_center)
	_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_center.add_child(card)
	add_child(_center)
	_card = card
	_all = People.everyone(net)
	var have := _have()
	if have.is_empty():
		_from_line()
	else:
		_people = People.of(have)
		_way = "said" if People.said(have) else "did"
		_chosen = have.has("way")
		if not _chosen:
			_from_line()  # a heart from an older app
	for n in _people:
		_known(str(n))
	_shape()
	_fill()

# Low and wide (a phone held sideways): who's beside the lines, not under them.
func _shape() -> void:
	var at := get_viewport_rect().size
	_mid.vertical = not (at.x >= 640 * K.S and at.y < 520 * K.S)
	_card.custom_minimum_size.x = minf(at.x - 24 * K.S, (440 if _mid.vertical else 820) * K.S)

# Who did what the line says, picked already; something else was said, by nobody yet.
func _from_line() -> void:
	_people = []
	_way = "said" if _of == "" else "did"
	for l in _lines:
		if str(l.id) == _of and _of != "":
			var n := People.doer(str(l.title), _all.map(func(p): return str(p.n)))
			if n != "":
				_people = [n]

# A name on a heart from before whose face isn't here now (gone home, off the map): it has one, so it can be taken off.
func _known(n: String) -> void:
	if not _all.any(func(p): return str(p.n) == n):
		_all.append({"n": n, "dev": "", "art": "", "color": ""})

func _process(_d: float) -> void:
	if _center != null:
		_center.offset_bottom = -K.keyboard(self)  # over the phone's keyboard
		_shape()
		_fit()

# In the room there is: a phone held sideways has less than half of its height left over its keyboard
# (the review, 2026-12-24: the words were typed blind under it). The words and Save always stay. The lines and the
# faces scroll in what's left; with no room for a line and the faces the title and the note go first, then who
# (it's back once the keyboard is), then the lines.
const GAP := 10.0

func _fit() -> void:
	if (_pick.get_children() + _faces.get_children() + _head.get_children()).any(func(c): return c.is_queued_for_deletion()):
		return  # just filled again: the old rows are still in it until this frame ends
	var gap := GAP * K.S
	var top := 0.0  # what the title and the note take
	for c in [_title, _who]:
		top += c.get_combined_minimum_size().y + gap
	var all := _pick.get_combined_minimum_size().y
	var one := minf(all, (_pick.get_child(0) as Control).get_combined_minimum_size().y) if _pick.get_child_count() else 0.0
	var heads := _head.get_combined_minimum_size().y + 6 * K.S
	var faces := _faces.get_combined_minimum_size().y
	var row := (_faces.get_child(0) as Control).get_combined_minimum_size().y if _faces.get_child_count() else 0.0
	var rest := _card.get_combined_minimum_size().y - _mid.get_combined_minimum_size().y - (top if _title.visible else 0.0)
	var room := get_viewport_rect().size.y + _center.offset_bottom - 12 * K.S - rest  # with no title
	var need := func(f: float) -> float: return heads + f + (one + gap if one > 0.0 else 0.0) if _mid.vertical else maxf(one, heads + f)
	var both: float = need.call(row)
	var every: float = need.call(faces)
	var who := room >= both
	var bare: bool = room - top < (both if who else one) or (room >= every and room - top < every)  # (so every face shows)
	if bare == _title.visible or who != _side.visible or (all > 0.0) != _scroll.visible:
		_title.visible = not bare
		_who.visible = not bare
		_side.visible = who
		for c in _go.get_children():
			if c is Label:
				c.visible = _people.size() > 0 and not who
		_scroll.visible = all > 0.0
		return  # its new height on the next frame
	var h := room if bare else room - top
	var fh := 0.0
	if who and _mid.vertical:
		var lines := minf(all, one * 2.4) if one > 0.0 else 0.0  # two lines and a bit of the next, while the faces scroll
		var left := h - heads - (gap if one > 0.0 else 0.0)
		fh = clampf(left - (all if left - all >= faces else lines), row, faces)
		h = clampf(left - fh, 0.0, all)
	else:
		fh = clampf(h - heads, 0.0, faces)
		h = clampf(h, 0.0, all)
		if h < one * 0.8:
			h = 0.0  # no room for one line: not a sliver of it
	if absf(h - _scroll.custom_minimum_size.y) > 0.5 or absf(fh - _faces_sc.custom_minimum_size.y) > 0.5:
		_scroll.custom_minimum_size.y = h
		_faces_sc.custom_minimum_size.y = fh
		_show = 2
	elif _show > 0:
		_show -= 1  # the lists have their new height from the next frame on
		if _show == 0:
			_show_picked()

var _show := 0

func _show_picked() -> void:
	for r in _pick.get_children():
		if r.get_meta("on", false):
			_scroll.ensure_control_visible(r)
	for c in _faces.get_children():
		if c.get_meta("on", false):
			_faces_sc.ensure_control_visible(c)
			break

func _fill() -> void:
	for box in [_pick, _go, _head, _faces]:
		for c in box.get_children():
			c.name = "Gone%d" % c.get_instance_id()  # the new ones take the names (Godot renames a clash)
			c.queue_free()
	for k in _lines.size():
		_pick.add_child(_row("Line%d" % k, str(_lines[k].id), str(_lines[k].title), str(_lines[k].sub)))
	if _only == "" and _edit == "" and _lines.size():
		_pick.add_child(_row("LineNone", "", "Something else", "a joke, a plan, a door kicked in"))
	_fill_who()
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
	# Who, in words, while there's no room for the faces (a phone held sideways, its keyboard up).
	var small := K.L(_who_words(), t.fb, 13, t.text2, HORIZONTAL_ALIGNMENT_RIGHT, {"clip": true})
	small.name = "WhoSmall"
	small.visible = _people.size() > 0 and not _side.visible
	_go.add_child(K.expand(K.center_v(small)))

func _who_words() -> String:
	return "%s %s it" % [People.joined(_people), _way]

# "Eri did it", Did | Said, and the faces.
func _fill_who() -> void:
	var said := _way == "said"
	_text.placeholder_text = "What did they say? A few words, or none" if said else "What happened? A few words, or none"
	var line := K.L(_who_words() if _people.size() else ("Who said it?" if said else "Who did it?"), t.fb, 14, t.text if _people.size() else t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"clip": true})
	line.name = "WhoLine"
	_head.add_child(K.expand(K.center_v(line)))
	for w in ["did", "said"]:
		var on: bool = w == _way
		var b := K.P({"fill": Color(COL, 0.2) if on else Color(t.text, 0.04), "radius": 13, "border": Color(COL, 0.8) if on else Color(t.text2, 0.35), "bw": 1.0},
			K.L(w.capitalize(), t.fb, 13, t.text if on else t.text2, HORIZONTAL_ALIGNMENT_CENTER), [14, 6, 14, 6])
		b.name = "Way_" + w
		b.set_meta("on", on)
		K.on_tap(b, func():
			_way = w
			_chosen = true
			_fill())
		_head.add_child(b)
	for i in _all.size():
		var n := str(_all[i].n)
		var c := People.cell(net, t, _all[i], n in _people, COL, func():
			if n in _people:
				_people.erase(n)
			elif _people.size() < People.MOST:
				_people.append(n)
			_chosen = true
			_fill())
		c.name = "Face%d" % i
		_faces.add_child(c)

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
			if not _chosen:
				_from_line()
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
	put(net, _of, _text.text, Time.get_unix_time_from_system() - _at, _edit, {"people": _people.duplicate(), "way": _way})
	net.say("mark", "Saved with a heart.", 2.5)
	close()

func close() -> void:
	name = "MomentCardGone"
	queue_free()
