# The agent chat (Ask): the header (the agent's picture and name, voice, journal, settings, ×),
# the agent's status, the messages, and the box to type in. Moved out of ui/sheet.gd
# (2026-12-08) so the DM's map can hold it too: the sheet shows it as a card from the bottom,
# the DM's map as a drawer from the right edge (ui/dm_ask.gd).
#
# The agent can only ask to change the character: its change shows with "Should I make that
# change for you?" and Yes / No, and only the player's answer applies it (core/agent_desk.gd).
#
# The host gives (duck-typed): ask_present(content) -> Control (a card over everything, for the
# journal, the settings, the picture; freed to close), ask_max_h() -> float (units: the most the
# messages may take), ask_close() (the ×), ask_applied() (a Yes changed the character), and
# optionally ask_status_used(), ask_display(key, value) (the agent's picture and frame, kept in
# display) and desk().
extends VBoxContainer

const K := preload("res://ui/kit.gd")
const U := preload("res://core/util.gd")
const Portraits := preload("res://core/portraits.gd")
const AgentDesk := preload("res://core/agent_desk.gd")
const Voice := preload("res://core/agent_voice.gd")
const AgentLink := preload("res://core/agent_link.gd")
const AgentMemory := preload("res://core/agent_memory.gd")
const AgentJournal := preload("res://core/agent_journal.gd")
const AgentSetup := preload("res://ui/agent_setup.gd")
const FreeWizard := preload("res://ui/free_wizard.gd")
const Markdown := preload("res://ui/markdown.gd")

signal line_tapped  # the one line after a Yes: back to the whole chat

var ch: Dictionary
var t: Dictionary
var host: Control
# The first-time hint, and what the box says before anything is typed.
var hint := "Ask about this character, a rule, a spell or an item. The agent can read the sheet and roll dice. When it wants to change something, it asks you first, and only your Yes changes it."
var placeholder := ""
var free_outro := ""  # under the free ways while no wizard is set up ("" = about this character)
var fill := false  # the messages take all the room the host gives (the DM screen's page), not just what they need

var list: VBoxContainer
var scroll: ScrollContainer
var field: LineEdit
var full: Array = []  # the chat's parts hidden while it's one line
var line: Control  # the one line
var line_text: Label
var status: Label
var title: Label
var keys: Array = []  # what the last answered change changes (the sheet lights them up)

# The agent's picture in the header: the wizard pack's picture for each name the app picks
# (core/agent_prefs.gd wizard_pic; one picture without the pack), none for a name the player
# typed. FACE: "lead" (before the title, the user's pick, 2026-12-05), "gap" or "circle"
# (between the title and the buttons, not used).
var FACE := "lead"
var _face_box: Control
const FACE_SIZE := 46.0

var _send_lbl: Label
var _rows: Array = []    # one {key, node} per chat message, so a redraw remakes only what changed
var _tail: Control       # after the messages: the first-time hint, or "…" while answering
var _follow := true      # keep the newest in view (off once the player scrolls up)
var _auto := false       # the app is scrolling, not the player
var _latest: Control     # "↓ Latest", shown when something new came while scrolled up
var _queued := false
var _desk: RefCounted
var _status_row: Control
var _speed_box: Control  # the model chooser, open under the status line

func setup(c: Dictionary, theme: Dictionary, h: Control) -> VBoxContainer:
	ch = c
	t = theme
	host = h
	return self

func desk() -> RefCounted:
	if _desk == null:
		_desk = host.desk() if host != null and host.has_method("desk") else AgentDesk.for_character(ch)
	return _desk

func _ready() -> void:
	add_theme_constant_override("separation", int(10 * K.S))
	_build()
	var d = desk()
	d.changed.connect(queue_refresh)
	d.applied.connect(_applied)
	d.status_used.connect(_status_used)
	if host != null and host.has_method("ask_rolled"):
		d.roller = host.ask_rolled  # the agent's rolls in 3D dice, over the sheet
	tree_exiting.connect(func():
		if host != null and host.has_method("ask_rolled") and d.roller == host.ask_rolled:
			d.roller = Callable()
		for pair in [[d.changed, queue_refresh], [d.applied, _applied], [d.status_used, _status_used]]:
			if pair[0].is_connected(pair[1]):
				pair[0].disconnect(pair[1]))
	refresh()

func _applied() -> void:
	if host != null and host.has_method("ask_applied"):
		host.ask_applied()

func _status_used() -> void:
	if host != null and host.has_method("ask_status_used"):
		host.ask_status_used()

func _present(content: Control) -> Control:
	return host.ask_present(content)

func _max_h() -> float:
	return host.ask_max_h() if host != null and host.has_method("ask_max_h") else 400.0

func _build() -> void:
	var d = desk()
	var close := K.P({"fill": Color(0, 0, 0, 0)}, K.icon("close", t.text2, 14), [8, 6, 2, 6])
	K.on_tap(close, func():
		if host != null and host.has_method("ask_close"):
			host.ask_close())
	var gear := K.P({"fill": Color(0, 0, 0, 0)}, K.icon("gear", t.text2, 16), [8, 4, 4, 4])
	K.on_tap(gear, show_agent_setup)
	var book := K.P({"fill": Color(0, 0, 0, 0)}, K.icon("book", t.text2, 18), [8, 4, 4, 4])
	K.on_tap(book, journal_menu)
	var voice := _voice_button(d)
	# "Ask Wizard": the agent's name in the title (the user, 2026-12-05), "Ask" before one is set up.
	title = K.L(_title_text(), t.fh, 20, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"clip": true})
	var face := _face()
	match FACE if face != null else "":
		"lead":
			_face_box = K.HB(0, [face])
			add_child(K.HB(10, [K.center_v(_face_box), K.expand(title), K.center_v(voice), K.center_v(book), K.center_v(gear), K.center_v(close)]))
		"gap", "circle":
			title.clip_text = false  # the name in full; the picture follows it
			title.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
			add_child(K.HB(8, [title, K.gap(6), K.center_v(face), K.expand(K.gap(0)), K.center_v(voice), K.center_v(book), K.center_v(gear), K.center_v(close)]))
		_:
			add_child(K.HB(8, [K.expand(title), K.center_v(voice), K.center_v(book), K.center_v(gear), K.center_v(close)]))
	status = K.L(str(d.status_text), t.fb, 12, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})
	status.size_flags_horizontal = Control.SIZE_EXPAND_FILL  # wraps instead of widening the card
	var sdot := K.drawn(Vector2(8, 8), func(c: Control): c.draw_circle(c.size / 2, 4 * K.S, agent_dot()))
	d.changed.connect(sdot.queue_redraw)  # let go of by itself when the dot is freed
	var status_row := K.HB(6, [K.center_v(sdot), status])
	add_child(status_row)
	_status_row = status_row
	K.on_tap(status_row, _speed_menu)
	var rule := K.line(Color(t.accent, 0.35))
	add_child(rule)
	scroll = ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true  # a field in the chat (the free ways' key) stays in view while typing
	K.slim_scrollbar(scroll, t)
	list = K.VB(12)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	_rows = []
	_tail = null
	_follow = true
	scroll.get_v_scroll_bar().value_changed.connect(_scrolled)
	add_child(scroll)
	_latest = K.P({"fill": t.sheet.fill, "radius": 14, "border": Color(t.accent, 0.6), "bw": 1.0},
		K.HB(6, [K.center_v(K.icon("chevron_down", t.accent, 12)), K.center_v(K.L("Latest", t.fb, 13, t.accent))]), [12, 4, 12, 4])
	K.on_tap(_latest, func():
		_follow = true
		_latest.visible = false
		fit())
	_latest.visible = false
	add_child(K.HB(0, [K.expand(K.gap(0)), _latest, K.expand(K.gap(0))]))
	field = _field("", placeholder if placeholder != "" else "Ask about %s, a rule, a spell…" % str(U.dg(ch, "identity").get("name", "your character")).split(" ")[0])
	field.text_submitted.connect(func(_x: String): send())
	# Connect once the player starts typing, so the first answer doesn't wait for it (and just
	# opening Ask doesn't open a chat on the computer).
	field.text_changed.connect(func(txt: String):
		if txt.strip_edges() != "" and AgentLink.set_up() and AgentLink.running(desk(), get_tree()) == null:
			AgentLink.for_desk(desk(), get_tree()).start())
	_send_lbl = K.L("↑", t.fn, 18, t.bg.fill2, HORIZONTAL_ALIGNMENT_CENTER)
	var send_b := K.P({"fill": t.accent, "radius": 19}, K.center(_send_lbl), [0, 6, 0, 6])
	send_b.custom_minimum_size = Vector2(42, 0) * K.S
	K.on_tap(send_b, send)
	var input := K.HB(8, [field, send_b])
	add_child(input)
	# The one-line form, shown for a few seconds after a Yes.
	line_text = K.L("", t.fb, 14, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"clip": true})
	line = K.HB(8, [K.center_v(K.L("✓", t.fb, 15, t.success)), K.expand(line_text), K.center_v(K.icon("chevron", t.accent, 12))])
	line.visible = false
	K.on_tap(line, func(): line_tapped.emit())
	add_child(line)
	full = [get_child(0), status_row, rule, scroll, input]

func _field(text: String, ph := "") -> LineEdit:
	var le := LineEdit.new()
	le.text = text
	le.placeholder_text = ph
	var sb := StyleBoxFlat.new()
	sb.bg_color = t.field.fill
	sb.border_color = t.field.border
	sb.set_border_width_all(int(maxf(1, t.field.bw * K.S)))
	sb.set_corner_radius_all(int(t.field.radius * K.S))
	sb.set_content_margin_all(9 * K.S)
	for st in ["normal", "focus", "read_only"]:
		le.add_theme_stylebox_override(st, sb)
	le.add_theme_font_override("font", t.fb)
	le.add_theme_font_size_override("font_size", int(16 * K.S))
	le.add_theme_color_override("font_color", t.text)
	le.add_theme_color_override("font_placeholder_color", Color(t.text2, 0.7))
	le.add_theme_color_override("caret_color", t.accent)
	le.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return le

func _small_btn(text: String, fn: Callable, col = null) -> Control:
	var b := K.P(t.roll_btn, K.L(text, t.fb, 15, t.accent if col == null else col, HORIZONTAL_ALIGNMENT_CENTER), [14, 8, 14, 8])
	K.on_tap(b, fn)
	return b

# ---------- the agent's picture and name ----------

# The agent's picture: the one the player chose (display.agent_pic), else the one for its name,
# else its initials (a typed name). A tap opens the picker: picture and frame.
func agent_pic() -> String:
	return pic_for(ch)

func agent_frame() -> String:
	return frame_for(ch)

static func pic_for(c: Dictionary) -> String:
	var chosen := str(U.dg(c, "display").get("agent_pic", ""))
	if chosen != "":
		return AgentLink.Prefs.wizard_pic(chosen)
	var me := AgentMemory.name_of(c)
	# One of the pool's names: its picture; a name the player typed: its initials.
	return AgentLink.Prefs.wizard_pic(me) if me in AgentLink.Prefs.wizards() else ""

static func frame_for(c: Dictionary) -> String:
	var f := str(U.dg(c, "display").get("agent_frame", "circle"))
	return f if f in K.FRAMES else "circle"

# The agent's face at a size (the header's, the DM map's floating hat), or its initials.
static func face_for(c: Dictionary, th: Dictionary, size_pt: float) -> Control:
	var p := pic_for(c)
	return K.framed(load(p), size_pt, frame_for(c), th) if p != "" else K.monogram(AgentMemory.name_of(c), size_pt, th)

func face_at(size_pt: float) -> Control:
	return face_for(ch, t, size_pt)

func _face() -> Control:
	if not AgentLink.set_up():
		return null
	var face := face_at(FACE_SIZE)
	face.mouse_filter = Control.MOUSE_FILTER_STOP
	face.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	K.on_tap(face, _face_menu)
	return face

func _display(key: String, val) -> void:
	if host != null and host.has_method("ask_display"):
		host.ask_display(key, val)
		return
	if not (ch.get("display") is Dictionary):
		ch["display"] = {}
	ch.display[key] = val

# Tapping the agent's picture: choose its picture (any of the wizards, whatever its name) and its
# frame. Closing it redraws the header.
func _face_menu() -> void:
	var v := K.VB(10)
	var holder := [null]
	var me := AgentMemory.name_of(ch)
	v.add_child(K.L("%s's picture" % me, t.fh, 20, t.text))
	var cur := agent_pic().get_file().get_basename()
	var grid := GridContainer.new()
	grid.columns = 5
	grid.add_theme_constant_override("h_separation", int(8 * K.S))
	grid.add_theme_constant_override("v_separation", int(8 * K.S))
	for w in AgentLink.Prefs.wizards():
		var id := str(w).to_lower()
		var on := id == cur
		var pic := K.framed(load(AgentLink.Prefs.wizard_pic(id)), 50, agent_frame(), t)
		var cell := K.P({"fill": Color(t.accent, 0.14 if on else 0.0), "radius": 10, "border": Color(t.accent, 0.7 if on else 0.0), "bw": 1.5}, K.center(pic), [3, 3, 3, 3])
		cell.tooltip_text = str(w)
		K.on_tap(cell, func():
			_display("agent_pic", id)
			holder[0].queue_free()
			_face_menu())
		grid.add_child(cell)
	v.add_child(K.center(grid))
	v.add_child(K.L("Frame", t.fh, 18, t.text))
	var p := agent_pic()
	v.add_child(K.frame_grid(t, func(shape): return K.framed(load(p), 46, shape, t) if p != "" else K.monogram(me, 46, t), agent_frame(), func(shape):
		_display("agent_frame", shape)
		holder[0].queue_free()
		_face_menu()))
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	K.slim_scrollbar(sc, t)
	sc.add_child(v)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var room: float = host.size.y if host != null else 800.0
	sc.custom_minimum_size.y = minf(v.get_combined_minimum_size().y, room * 0.8)
	holder[0] = _present(sc)
	holder[0].tree_exited.connect(_face_refresh)

func _face_refresh() -> void:
	if not is_instance_valid(_face_box):
		return
	for c in _face_box.get_children():
		c.queue_free()
	var f := _face()
	if f != null:
		_face_box.add_child(f)

func _title_text() -> String:
	return "Ask " + AgentMemory.name_of(ch) if AgentLink.set_up() else "Ask"

# The agent's dot (the Ask pill, the chat, the DM's hat): grey when none is set up, amber while
# connecting, red when it couldn't connect, green otherwise (set up, or connected).
func agent_dot() -> Color:
	return dot_for(desk(), get_tree(), t)

static func dot_for(d, tree: SceneTree, th: Dictionary) -> Color:
	if not AgentLink.set_up():
		return Color(th.text2, 0.7)
	var n = AgentLink.running(d, tree) if tree != null else null
	if n != null:
		match str(n.state):
			"connecting", "starting": return Color("#e0a030")
			"failed": return th.danger
	return th.success

# ---------- the messages ----------

# The answer being read aloud: a light band behind it and a gold bar on its left. While voice
# is on every answer keeps that room on the left, so the words don't move as one lights up.
func _lit(c: Control, lit: bool) -> Control:
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(t.accent, 0.08) if lit else Color(0, 0, 0, 0)
	sb.border_color = Color(t.accent, 0.85)
	sb.border_width_left = int(3 * K.S) if lit else 0
	sb.set_corner_radius_all(int(6 * K.S))
	sb.content_margin_left = 12 * K.S
	sb.content_margin_right = 6 * K.S
	sb.content_margin_top = 4 * K.S
	sb.content_margin_bottom = 4 * K.S
	p.add_theme_stylebox_override("panel", sb)
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p.add_child(c)
	return p

# The speaker in the header (the user, 2026-12-06): on, every answer is read aloud as it
# arrives; off stops it, mid-sentence too. The agent's voice tool flips the same switch.
func _voice_button(d) -> Control:
	var b := K.drawn(Vector2(34, 30), func(c: Control):
		var lit := Voice.on()
		if lit:
			var sb := StyleBoxFlat.new()
			sb.bg_color = Color(t.accent, 0.16)
			sb.border_color = t.accent
			sb.set_border_width_all(maxi(1, int(1.2 * K.S)))
			sb.set_corner_radius_all(int(9 * K.S))
			c.draw_style_box(sb, Rect2(Vector2.ZERO, c.size))
		K.draw_glyph(c, "voice_on" if lit else "voice_off", t.accent if lit else t.text2, 18))
	b.mouse_filter = Control.MOUSE_FILTER_STOP
	b.tooltip_text = "Read answers aloud"
	d.changed.connect(b.queue_redraw)  # the voice tool changed it
	K.on_tap(b, func():
		if not Voice.on() and not Voice.available():
			d.say("note", "This device has no text-to-speech voice to read aloud with. On a phone: Android's settings, Text-to-speech output, then pick or install a voice.")
			return
		Voice.set_on(not Voice.on())
		b.queue_redraw()
		d.changed.emit())  # the answers make room for the reading mark, or give it back
	return b

# The desk changed (often: every bit of a streamed answer). Redraw at most every 60 ms.
func queue_refresh() -> void:
	if _queued or not is_inside_tree():
		return
	_queued = true
	get_tree().create_timer(0.06).timeout.connect(func():
		_queued = false
		if is_instance_valid(self):
			refresh())

# Redraws only the messages that changed (while the agent writes, just its last message), so a
# long chat stays quick. The words are never folded; what's around them is (finished changes,
# rolls, the app's own lines), and a tap opens them.
func refresh() -> void:
	if not is_instance_valid(list):
		return
	var d = desk()
	if is_instance_valid(status):
		var use: String = d.usage_text()
		var st := str(d.status_text)
		status.text = st + ("   ·   " + use if use != "" else "")
	if is_instance_valid(title):
		title.text = _title_text()
		status.get_parent().get_child(0).queue_redraw()
	if is_instance_valid(_send_lbl):
		_send_lbl.text = "■" if d.busy else "↑"
	_clock24 = bool(AgentLink.Prefs.value("clock24", false))
	var grew := false
	for i in d.messages.size():
		var m: Dictionary = d.messages[i]
		m["_div"] = _divider(d.messages[i - 1] if i > 0 else {}, m)
		var key := _key(m)
		if i < _rows.size():
			if _rows[i].key == key:
				continue
			var old: Control = _rows[i].node
			var node := _row_timed(m)
			list.add_child(node)
			list.move_child(node, old.get_index())
			list.remove_child(old)
			old.queue_free()
			_rows[i] = {"key": key, "node": node}
		else:
			var node := _row_timed(m)
			list.add_child(node)
			_rows.append({"key": key, "node": node})
		grew = true
	while _rows.size() > d.messages.size():
		var r: Dictionary = _rows.pop_back()
		list.remove_child(r.node)
		r.node.queue_free()
		grew = true
	# No wizard yet: the two free ways, right here (the user's pick C, 2026-12-08).
	var tail := "busy" if d.busy else ("free" if not AgentLink.set_up() else ("hint" if d.messages.is_empty() else ""))
	if not is_instance_valid(_tail) and tail != "" or is_instance_valid(_tail) and str(_tail.get_meta("kind", "")) != tail:
		if is_instance_valid(_tail):
			list.remove_child(_tail)
			_tail.queue_free()
		_tail = null
		if tail == "hint":
			_tail = K.L(hint, t.fb, 14, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})
		elif tail == "busy":
			_tail = K.L("…", t.fn, 20, t.accent)
		elif tail == "free":
			_tail = _free_card()
		if _tail != null:
			_tail.set_meta("kind", tail)
			list.add_child(_tail)
		grew = true
	elif is_instance_valid(_tail):
		list.move_child(_tail, -1)
	if grew:
		if not _follow and is_instance_valid(_latest):
			_latest.visible = true
		fit.call_deferred()

# What a message looks like, in short: when it changes, its row is made again.
func _key(m: Dictionary) -> String:
	var k := "%s|%d|%d|%s|%s|%d|%s" % [m.who, str(m.get("text", "")).length(), str(m.get("text", "")).hash(), m.get("open", false), m.get("shown", false), str(m.get("detail", "")).length(), m.get("_div", "")]
	if m.has("proposal"):
		var pk: Dictionary = desk().proposals[m.proposal]
		k += "|" + str(pk.status)
		if pk.get("plan", false):
			k += "|%s|%s" % [str(pk.on), str(desk().last_plan == str(pk.id))]
	if m.has("sources"):
		k += "|%d" % m.sources.size()
	if m.has("answer"):  # the consent card, once answered
		k += "|answered:%s" % m.answer
	if m.who == "agent" and (Voice.on() or Voice.reading(m)):
		k += "|reading" if Voice.reading(m) else "|voice"
	if m.who == "agent" and _long(m):
		k += "|latest" if is_same(m, _last_agent()) else "|older"
	return k

# A long answer (the user, 2026-12-05: "many people will see the long text and think they need
# to clear and restart", which skips the journal): older ones show their first lines and
# "Show all"; the newest answer always stays open.
const LONG_LINES := 12  # longer than this folds (the preview shows about five)

func _long(m: Dictionary) -> bool:
	return _lines(str(m.get("text", ""))) > LONG_LINES

# How many lines the words take at the chat's real width (the tablet's is wider): each
# paragraph measured with the answer's font, blank lines counted.
func _lines(tx: String) -> int:
	var n := 0
	var cpl := _cpl()
	for para in tx.split("\n"):
		n += maxi(1, ceili(para.replace("**", "").length() / cpl))
	return n

# Characters a line, from the chat's width and the font's average letter.
var _cpl_cache := Vector2(-1, 45)
func _cpl() -> float:
	var hw: float = host.size.x if host != null else 400.0 * K.S
	var w := list.size.x if is_instance_valid(list) and list.size.x > 50 else hw - 2 * (K.sheet_side(hw) + 40 * K.S)
	if w != _cpl_cache.x:
		var sample := "the quick brown fox jumps over the lazy dog, Counterspell 17 "
		var avg: float = t.fb.get_string_size(sample, HORIZONTAL_ALIGNMENT_LEFT, -1, int(15 * K.S)).x / sample.length()
		_cpl_cache = Vector2(w, maxf(20.0, floorf(w / maxf(1.0, avg) * 0.95)))
	return _cpl_cache.y

func _last_agent():
	var ms: Array = desk().messages
	for i in range(ms.size() - 1, -1, -1):
		if str(ms[i].who) == "agent":
			return ms[i]
	return null

# ---------- times in the chat ----------
# The log keeps when each message came ("at", local time). The chat shows a divider with the
# time when 20 minutes or more passed, or a new day began (the user's pick, 2026-12-05, of four:
# mockups/shots/app/ask-times-options.png).
const GAP := 20 * 60

static func _unix(at: String) -> int:
	return Time.get_unix_time_from_datetime_string(at.replace(" ", "T")) if at.length() >= 16 else 0

static var _clock24 := false  # the player's setting (agent settings), read at each refresh

static func _clock(at: String) -> String:
	if at.length() < 16:
		return ""
	if _clock24:
		return at.substr(11, 5)
	var h := int(at.substr(11, 2))
	return "%d:%s %s" % [(h + 11) % 12 + 1, at.substr(14, 2), "AM" if h < 12 else "PM"]

# "7:15 PM" today, "Yesterday, 9:30 PM", or "Dec 3, 9:30 PM".
static func _when(at: String) -> String:
	var today := Time.get_date_string_from_system()
	var day := at.substr(0, 10)
	if day == today:
		return _clock(at)
	var yest := Time.get_date_string_from_unix_time(Time.get_unix_time_from_datetime_string(today + "T12:00:00") - 86400)
	if day == yest:
		return "Yesterday, " + _clock(at)
	var months := ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
	return "%s %d, %s" % [months[clampi(int(at.substr(5, 2)) - 1, 0, 11)], int(at.substr(8, 2)), _clock(at)]

func _divider(prev: Dictionary, m: Dictionary) -> String:
	var at := str(m.get("at", ""))
	if at == "":
		return ""
	var pat := str(prev.get("at", ""))
	if pat == "" or pat.substr(0, 10) != at.substr(0, 10) or _unix(at) - _unix(pat) >= GAP:
		return _when(at)
	return ""

func _row_timed(m: Dictionary) -> Control:
	var row := _row(m)
	if str(m.get("_div", "")) == "":
		return row
	var div := K.HB(10, [K.expand(K.center_v(K.line(Color(t.text2, 0.25)))), K.L(str(m._div), t.fb, 12, t.text2), K.expand(K.center_v(K.line(Color(t.text2, 0.25))))])
	return K.VB(10, [div, row])

func _row(m: Dictionary) -> Control:
	var d = desk()
	match str(m.who):
		"me":
			var p := K.P({"fill": Color(t.accent, 0.16), "radius": 14, "border": Color(t.accent, 0.4), "bw": 1.0}, K.L(str(m.text), t.fb, 15, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}), [12, 8, 12, 8])
			p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			return K.HB(0, [K.gap(0, 56), p])
		"agent":
			var md: Control = Markdown.label(str(m.text), t.fb, 15, t.text, t.accent)
			if _long(m) and not is_same(m, _last_agent()):
				md = _preview(m, md)
			if Voice.on() or Voice.reading(m):
				md = _lit(md, Voice.reading(m))
			if not m.has("sources"):
				return md
			var row := K.HB(6)
			for src in m.sources:
				row.add_child(K.P(t.chip, K.HB(6, [K.center_v(K.icon("link", t.accent, 12)), K.L(str(src.get("title", "Source")), t.fb, 12, t.accent)]), [10, 5, 10, 5]))
			row.add_child(K.expand(K.gap(0)))
			return K.VB(8, [md, row])
		"change":
			var pr: Dictionary = d.proposals[m.proposal]
			if pr.status == "pending":
				return _change(pr)
			if pr.get("plan", false) and (desk().last_plan == str(pr.id) or pr.status == "failed"):
				return _plan_card(pr)  # the last one done stays open, with its Undo
			if m.get("open", false):
				return _toggle(m, _change(pr), true)
			var done: bool = pr.status == "applied"
			var ln := ("Done: " if done else ("Undone: " if pr.status == "undone" else ("Not done: " if pr.get("plan", false) else "Not changed: "))) + ", ".join(pr.lines)
			return _folded(m, K.icon("check" if done else "close", t.success if done else t.text2, 13), ln, t.text if done else t.text2)
		"consent":
			# Protocol 34: may the agent on the computer use the app's tools? Asked once (core/plasma_link.gd).
			var v := K.VB(6, [K.L("THE AGENT ON YOUR COMPUTER", t.fb, 10, t.accent),
				K.L(str(m.text), t.fb, 15, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})])
			if m.has("answer"):
				v.add_child(K.L("✓ Yes, it may" if m.answer else "Not allowed", t.fb, 14, t.success if m.answer else t.text2))
			else:
				var pick := func(yes: bool):
					m["answer"] = yes
					d.tools_answer.emit(yes)
					d.changed.emit()
				v.add_child(K.HB(8, [_small_btn("Yes", pick.bind(true)), _small_btn("No", pick.bind(false), t.text2), K.expand(K.gap(0))]))
			var on := not m.has("answer")
			return K.P({"fill": Color(t.accent, 0.07 if on else 0.03), "radius": 12, "border": Color(t.accent, 0.5 if on else 0.2), "bw": 1.2}, v, [12, 10, 12, 10])
		"roll":
			if m.has("short") and not m.get("open", false):
				return _folded(m, K.icon("d20", t.accent, 14), str(m.short), t.accent, t.fn)
			var whole := K.HB(8, [K.center_v(K.icon("d20", t.accent, 14)), K.expand(K.L(str(m.text), t.fn, 14, t.accent, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))])
			return _toggle(m, whole, true) if m.has("short") else whole
		"past":
			# An answered change from before the app restarted (the log's words for it).
			var yes := str(m.text).begins_with("Yes")
			if m.get("open", false):
				return _toggle(m, K.L(str(m.text), t.fb, 14, t.text if yes else t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}), true)
			return _folded(m, K.icon("check" if yes else "close", t.success if yes else t.text2, 13), str(m.text), t.text if yes else t.text2)
		"app":
			# The app's own lines (the journal, a fresh start): small, folded to one line.
			var head := K.HB(6, [K.expand(K.gap(0)), K.center_v(K.icon("book", t.text2, 13)), K.center_v(K.L(str(m.text), t.fb, 13, t.text2))])
			if m.has("detail"):
				head.add_child(K.center_v(K.icon("chevron_down" if m.get("open", false) else "chevron", t.text2, 11)))
			head.add_child(K.expand(K.gap(0)))
			if not m.has("detail"):
				return head
			var v := K.VB(6, [head])
			if m.get("open", false):
				v.add_child(K.P({"fill": Color(t.text2, 0.06), "radius": 10, "border": Color(t.text2, 0.25), "bw": 1.0},
					Markdown.label(str(m.detail), t.fb, 13, t.text2, t.accent), [12, 8, 12, 8]))
			return _toggle(m, v)
	return K.L(str(m.text), t.fb, 13, t.text2, HORIZONTAL_ALIGNMENT_CENTER, {"wrap": true})

# An older long answer: its first lines, and "Show all" (open: "Show less" under it).
func _preview(m: Dictionary, md: Control) -> Control:
	var open: bool = m.get("shown", false)
	# Only "Show all" / "Show less" answers a tap, so reading (or a link) never folds it by accident.
	var more := K.P({"fill": Color(0, 0, 0, 0)}, K.HB(6, [K.center_v(K.L("Show less" if open else "Show all", t.fb, 13, t.accent)), K.center_v(K.icon("chevron_down" if not open else "chevron", t.accent, 11))]), [0, 6, 16, 6])
	more.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	K.on_tap(more, func():
		desk().set_open(m, not open)
		refresh())
	var more_row := K.HB(0, [more, K.expand(K.gap(0))])
	if open:
		return K.VB(2, [md, more_row])
	# Folded: the answer's first lines (about five), whole lines, cut with "…".
	return K.VB(2, [Markdown.label(_preview_text(str(m.text)), t.fb, 15, t.text2, t.accent), more_row])

func _preview_text(tx: String) -> String:
	var out := []
	var lines := 0
	var cpl := _cpl()
	for para in tx.split("\n"):
		var n := maxi(1, ceili(para.replace("**", "").length() / cpl))
		if lines + n <= 5:
			out.append(para)
			lines += n
			continue
		var room := int((5 - lines) * cpl)
		if room >= cpl and para.strip_edges() != "":
			var cut := para.substr(0, room)
			var sp := cut.rfind(" ")
			cut = (cut.substr(0, sp) if sp > room / 2 else cut).rstrip(" ,;:.")
			if cut.count("**") % 2 == 1:
				cut += "**"  # a bold word cut in half stays bold, not "**word"
			out.append(cut + "…")
		else:
			while out.size() and str(out[-1]).strip_edges() == "":
				out.pop_back()
			if out.size():
				out[-1] = str(out[-1]).rstrip(" .") + "…"
		break
	while out.size() and str(out[-1]).strip_edges() == "":
		out.pop_back()
	return "\n".join(out)

# One folded line: an icon, the text cut to the width, and a chevron. A tap opens it.
func _folded(m: Dictionary, icon: Control, text: String, col: Color, font: Font = null) -> Control:
	var row := K.HB(8, [K.center_v(icon), K.expand(K.L(text, t.fb if font == null else font, 14, col, HORIZONTAL_ALIGNMENT_LEFT, {"clip": true})), K.center_v(K.icon("chevron", t.text2, 11))])
	return _toggle(m, row)

# A tap opens or folds it again. Open, it shows a small down arrow (tap to fold).
func _toggle(m: Dictionary, c: Control, sign := false) -> Control:
	if sign:
		c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var arrow := K.VB(0, [K.icon("chevron_down", t.text2, 12)])  # at the top right
		c = K.HB(6, [c, arrow])
	var hold := K.P({"fill": Color(0, 0, 0, 0)}, c, [0, 2, 0, 2])
	hold.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	K.on_tap(hold, func():
		desk().set_open(m, not m.get("open", false))
		refresh())
	return hold

# The player scrolled: keep following the newest only while they're at the bottom.
func _scrolled(v: float) -> void:
	if _auto or not is_instance_valid(scroll):
		return
	var bar := scroll.get_v_scroll_bar()
	_follow = v >= bar.max_value - bar.page - 24 * K.S
	if _follow and is_instance_valid(_latest):
		_latest.visible = false

# The chat starts short and grows with the conversation, up to what the host allows; then it
# scrolls, newest at the bottom (unless the player scrolled up to reread).
func fit() -> void:
	if not is_instance_valid(scroll) or not is_inside_tree():
		return
	await get_tree().process_frame
	if not is_instance_valid(scroll):
		return
	var want := list.get_combined_minimum_size().y / K.S
	scroll.custom_minimum_size.y = (maxf(60.0, _max_h()) if fill else clampf(want, 60.0, _max_h())) * K.S
	await get_tree().process_frame
	if is_instance_valid(scroll) and _follow:
		_auto = true
		scroll.scroll_vertical = int(scroll.get_v_scroll_bar().max_value)
		_auto = false

# ---------- the journal ----------

# The journal button in the header.
func journal_menu() -> void:
	var relay := str(AgentLink.Prefs.value("kind", "")) == "relay"
	var v := K.VB(12)
	v.add_child(K.L("Journal", t.fh, 20, t.text))
	var holder := [null]  # the menu's card, closed by a choice
	var item := func(ttl: String, about: String, fn: Callable) -> Control:
		var c := K.P({"fill": Color(t.accent, 0.06), "radius": 12, "border": Color(t.accent, 0.35), "bw": 1.0},
			K.VB(3, [K.L(ttl, t.fb, 15, t.accent), K.L(about, t.fb, 13, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})]), [12, 10, 12, 10])
		K.on_tap(c, func():
			if is_instance_valid(holder[0]):
				holder[0].queue_free()
			fn.call())
		return c
	var n: int = AgentJournal.entries(ch).size()
	v.add_child(item.call("Journal & start fresh", "%s writes down what this chat covered and what's next, then carries on in the same chat, cleared, so it stays short. %s" % [AgentMemory.name_of(ch), "On your computer, Plasma LLM also shortens long chats by itself." if relay else "This also happens by itself when the chat gets long."], func(): AgentJournal.begin(desk(), get_tree())))
	v.add_child(item.call("Reread the journal", "%s reads its latest entries again, then carries on with what's next, or says it's ready." % AgentMemory.name_of(ch), func(): AgentJournal.reread(desk(), get_tree())))
	var see := K.L("See the entries yourself" if n else "No entries yet", t.fb, 13, t.accent if n else t.text2)
	if n:
		K.on_tap(see, func():
			if is_instance_valid(holder[0]):
				holder[0].queue_free()
			_journal_read())
	v.add_child(K.HB(0, [K.expand(K.gap(0)), see]))
	holder[0] = _present(v)

func _journal_read() -> void:
	# Through Plasma LLM (protocol 31): its journal for this character's folder, which also has
	# what the agent saved there by itself; the app's own journal.md otherwise.
	var link = AgentLink.running(desk(), get_tree()) if str(AgentLink.Prefs.value("kind", "")) == "relay" else null
	if link != null and link.has_method("journal"):
		link.journal(50, func(es: Array): _journal_show(es if es.size() else AgentJournal.entries(ch)))
		return
	_journal_show(AgentJournal.entries(ch))

func _journal_show(es: Array) -> void:
	var v := K.VB(10)
	v.add_child(K.L("Journal", t.fh, 20, t.text))
	var jl := K.VB(14)
	jl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if es.is_empty():
		jl.add_child(K.L("No entries yet. The agent writes one when the chat starts fresh.", t.fb, 14, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	for i in range(es.size() - 1, -1, -1):
		jl.add_child(K.VB(4, [K.L(str(es[i].at), t.fn, 12, t.accent), Markdown.label(str(es[i].text), t.fb, 14, t.text, t.accent)]))
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	K.slim_scrollbar(sc, t)
	sc.add_child(jl)
	sc.custom_minimum_size.y = _max_h() * K.S if es.size() else 60.0 * K.S
	v.add_child(sc)
	_present(v)

# ---------- changes, sending ----------

# A change the agent asks for: what would change, then the question with Yes and No.
# The DM's plan (core/dm_do.gd; the user's pick, 2026-12-22: A of mockups/shots/app/
# dm-wizard-power-options.jpg, "the Plan as a check list is a smart idea"): its steps with a tick
# each, a tap leaves one out, then one button does the rest. Done: what happened, and Undo.
func _plan_card(p: Dictionary) -> Control:
	var d = desk()
	var id := str(p.id)
	var asks: bool = p.status == "pending"
	var v := K.VB(8, [K.L(str(p.title), t.fh, 18, t.accent, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})])
	for i in p.steps.size():
		var s: Dictionary = p.steps[i]
		var on: bool = p.on[i]
		var bad := str(s.get("bad", ""))
		var box := K.P({"fill": t.accent if on and asks else Color(0, 0, 0, 0), "radius": 6, "border": t.accent if on else Color(t.text2, 0.6), "bw": 1.5 if asks else 0.0},
			K.center(K.icon("close" if bad != "" else ("check" if on else "none"), t.bg.fill2 if asks else (t.danger if bad != "" else t.success), 13)), [2, 2, 2, 2])
		box.custom_minimum_size = Vector2(22, 22) * K.S
		var words := K.VB(1, [K.L(str(s.get("said", s.line)) if not asks and on and bad == "" else str(s.line), t.fb, 15, t.text if on else t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})])
		var under: String = ("Didn't work: " + bad) if bad != "" else (("Left out" if not on else "") if not asks else str(s.get("sub", "")))
		if under != "":
			words.add_child(K.L(under, t.fb, 12, t.danger if bad != "" else t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
		var row := K.P({"fill": Color(0, 0, 0, 0)}, K.HB(10, [K.VB(0, [K.gap(1), box]), K.expand(words)]), [0, 3, 0, 3])
		row.name = "PlanStep%d" % i
		if asks and p.steps.size() > 1:
			row.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
			K.on_tap(row, func(): d.plan_tick(id, i))
		v.add_child(row)
	match str(p.status):
		"pending":
			var n: int = p.on.count(true)
			var tips := []
			if p.steps.size() > 1:
				tips.append("Tap a step to leave it out.")
			if p.steps.any(func(s): return (s.get("toks", []) as Array).size() > 0):
				tips.append("Drag a monster to move it.")
			if tips.size():
				v.add_child(K.L(" ".join(tips), t.fb, 12, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
			var go := K.P({"fill": t.accent if n > 0 else Color(t.text2, 0.25), "radius": 12},
				K.L("Do it" if p.steps.size() == 1 else ("Do these %d" % n if n > 0 else "Nothing ticked"), t.fb, 15, t.bg.fill2 if n > 0 else t.text2, HORIZONTAL_ALIGNMENT_CENTER), [16, 9, 16, 9])
			go.name = "PlanGo"
			if n > 0:
				K.on_tap(go, answer.bind(id, true))
			var no := _small_btn("Not now", answer.bind(id, false), t.text2)
			no.name = "PlanNo"
			v.add_child(K.HB(8, [go, no, K.expand(K.gap(0))]))
		"applied", "undone":
			if p.status == "undone":
				v.add_child(K.L("Undone", t.fb, 14, t.text2))
			elif d.last_plan == id:
				if range(p.steps.size()).any(func(i): return p.on[i] and p.steps[i].get("stays", false)):
					v.add_child(K.L("Undo can't take back what the players already have, or a fight's end." if (p.undo as Array).size() else "This can't be undone.", t.fb, 12, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
				if (p.undo as Array).size():
					var un := _small_btn("Undo", func():
						var why: String = d.undo_plan(id)
						if why != "":
							d.say("note", why))
					un.name = "PlanUndo"
					v.add_child(K.HB(8, [un, K.expand(K.gap(0))]))
		"rejected":
			v.add_child(K.L("Not now: nothing was done.", t.fb, 13, t.text2))
		"stale":
			v.add_child(K.L("Not done: another map is open now. Ask again on this one.", t.fb, 13, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
		"closed":
			v.add_child(K.L("Not done: the chat started fresh first.", t.fb, 13, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	return K.P({"fill": Color(t.accent, 0.07 if asks else 0.03), "radius": 12, "border": Color(t.accent, 0.6 if asks else 0.2), "bw": 1.2}, v, [12, 10, 12, 10])

func _change(p: Dictionary) -> Control:
	if p.get("plan", false):
		return _plan_card(p)
	var v := K.VB(6, [K.L("CHANGE", t.fb, 10, t.accent)])
	if str(p.note) != "":
		v.add_child(K.L(str(p.note), t.fb, 13, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	for ln in p.lines:
		v.add_child(K.L(str(ln), t.fn, 15, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	# A fill-in: the card as it goes on the sheet (ui/fill_card.gd).
	for o in p.ops:
		if str(o.get("op", "")) == "fill_in" and o.get("_built") is Dictionary:
			v.add_child(load("res://ui/fill_card.gd").card(t, o._built.view))
		elif str(o.get("op", "")) == "species" and o.get("_built") is Dictionary:
			for part in o._built.parts:
				v.add_child(load("res://ui/fill_card.gd").card(t, part.view))
	# A portrait offer: show the picture itself (it's saved only after Yes).
	for o in p.ops:
		if str(o.get("op", "")) == "portrait" and desk().portrait_offers.has(str(o.get("url", ""))):
			var img: Image = Portraits.image_from_bytes(desk().portrait_offers[str(o.url)])
			if img != null:
				var tr := TextureRect.new()
				tr.texture = ImageTexture.create_from_image(img)
				tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
				tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
				tr.custom_minimum_size = Vector2(120, 120) * K.S
				v.add_child(K.HB(0, [tr, K.expand(K.gap(0))]))
	match str(p.status):
		"pending":
			v.add_child(K.gap(2))
			v.add_child(K.L(AgentDesk.QUESTION, t.fb, 15, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
			v.add_child(K.HB(8, [_small_btn("Yes", answer.bind(str(p.id), true)), _small_btn("No", answer.bind(str(p.id), false), t.text2), K.expand(K.gap(0))]))
		"applied":
			v.add_child(K.L("✓ Done", t.fb, 14, t.success))
		"rejected":
			v.add_child(K.L("Not changed", t.fb, 14, t.text2))
		"closed":
			v.add_child(K.L("Not changed: the chat started fresh before you answered.", t.fb, 13, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
		"stale":
			v.add_child(K.L("Not changed: the character changed since this was asked. The agent will need to ask again.", t.fb, 13, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
		"in_fight":
			v.add_child(K.L("Not changed: a fight began. In a fight armor and shields take time: tap it in Gear." if p.get("don", false) else "Not changed: a fight began, and there's no rest during a fight.", t.fb, 13, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
		_:
			v.add_child(K.L("Not changed (%s)" % str(p.status), t.fb, 13, t.text2))
	var on: bool = p.status == "pending"
	return K.P({"fill": Color(t.accent, 0.07 if on else 0.03), "radius": 12, "border": Color(t.accent, 0.5 if on else 0.2), "bw": 1.2}, v, [12, 10, 12, 10])

func answer(id: String, yes: bool) -> void:
	var p = desk().proposals.get(id)
	keys = p.keys if p != null else []
	desk().answer(id, yes)

func send() -> void:
	if not is_instance_valid(field):
		return
	var text := field.text.strip_edges()
	if text == "" and desk().busy:
		var running = AgentLink.running(desk(), get_tree())
		AgentJournal.cancel(desk())  # a journal being written: no fresh start
		if running != null:
			running.cancel()  # the ■ button stops the answer
		return
	if text == "":
		return
	# /msg and /all: a note by familiar (ui/note_write.gd), not a question for the wizard.
	var sent: String = load("res://ui/note_write.gd").command(get_tree(), text)
	if sent != "":
		field.text = ""
		desk().say("note", sent)
		return
	field.text = ""
	_follow = true
	var d = desk()
	var ans: String = d.typed_answer(text)
	d.say("me", text)
	if ans != "":
		var id: String = d.pending()[0]
		keys = d.proposals[id].keys
		d.answer(id, ans == "yes")
		return
	var link = AgentLink.for_desk(d, get_tree())
	if link != null:
		link.prompt(text)
	else:
		d.say("note", AgentLink.why_not())
		if str(AgentLink.Prefs.value("kind", "none")) != "none":
			show_agent_setup()  # set up, but not for this device: the settings say why

# The free ways to a wizard, in the chat while none is set up: Gemini and OpenRouter, then the
# rest in the agent settings ("Other ways ›").
func _free_card() -> Control:
	var f = FreeWizard.new()
	f.t = t
	f.intro = "Your wizard isn't set up yet. It's free with an account you may already have, and it takes a minute:"
	f.outro = free_outro if free_outro != "" else "Then ask about %s, a rule or a spell, right here." % ("your character" if str(U.dg(ch, "identity").get("name", "")) == "" else str(U.dg(ch, "identity").get("name", "")).split(" ")[0])
	f.other = show_agent_setup
	f.present = _present
	f.done.connect(_free_done)
	return f

func _free_done(provider: String) -> void:
	AgentLink.reset_all(get_tree())
	desk().say("note", "Your wizard is set up: %s, free. Ask away." % AgentLink.Prefs.PROVIDERS.get(provider, {}).get("label", provider))
	refresh()

# The agent settings (the same card as the gear on the character list).
func show_agent_setup() -> void:
	var a = AgentSetup.new()
	a.t = t
	a.ch = ch
	a.present = _present
	var dim := _present(a)
	a.close_me.connect(dim.queue_free)
	a.changed.connect(func(): AgentLink.reset_all(get_tree()))
	dim.tree_exited.connect(func():
		if is_instance_valid(self):
			_sync_ready()  # a model picked there shows at once
			refresh())  # a new name shows in "Ask <name>" at once

func _sync_ready() -> void:
	var d = desk()
	if str(AgentLink.Prefs.value("kind", "none")) == "api" and not d.busy:
		d.ready_text = AgentLink.Api.ready_line()
		d.set_status(d.ready_text)

# ---------- the model chooser (the user's pick D, 2026-12-08) ----------

# A tap on the status line (the model's name, "gemini-3.5-flash-lite · Quickest ▾"): the same
# choices as under the provider in the agent settings, for a switch in the middle of a game.
func _speed_menu() -> void:
	if is_instance_valid(_speed_box):
		_speed_box.queue_free()
		_speed_box = null
		return
	var Prefs = AgentLink.Prefs
	if str(Prefs.value("kind", "none")) != "api":
		return
	var sps: Array = Prefs.speeds(Prefs.api_target().provider)
	if sps.is_empty():
		return
	var now: Dictionary = Prefs.speed_now()
	var v := K.VB(2, [K.L("The wizard's model", t.fb, 12, t.text2)])
	for sp in sps:
		var on: bool = not now.is_empty() and now.model == sp.model
		var row := K.HB(8, [K.L(("⚡ " if sp.label == "Quickest" else "") + str(sp.label), t.fb, 15, t.accent if on else t.text), K.expand(K.gap(0)),
			K.center_v(K.L("%s · %s" % [sp.short, sp.speed], t.fb, 12, t.text2))])
		var p := K.P({"fill": Color(t.accent, 0.15) if on else Color(0, 0, 0, 0), "radius": 8}, row, [10, 8, 10, 8])
		K.on_tap(p, _pick_speed.bind(sp))
		v.add_child(p)
	var more := K.L("Agent settings ›", t.fb, 12, t.accent)
	K.on_tap(more, _speed_settings)
	v.add_child(K.P({"fill": Color(0, 0, 0, 0)}, more, [10, 4, 10, 0]))
	_speed_box = K.P({"fill": t.bg.fill2, "radius": 12, "border": Color(t.accent, 0.7), "bw": 1.2}, v, [8, 8, 8, 8])
	add_child(_speed_box)
	move_child(_speed_box, _status_row.get_index() + 1)

func _pick_speed(sp: Dictionary) -> void:
	if is_instance_valid(_speed_box):
		_speed_box.queue_free()
		_speed_box = null
	if _model_now() == str(sp.model):
		return
	AgentLink.set_model(get_tree(), str(sp.model), desk())
	desk().say("note", "The wizard is on %s now (%s): %s It remembers this chat." % [sp.model, str(sp.label).to_lower(), sp.note])
	refresh()

func _model_now() -> String:
	return str(AgentLink.Prefs.api_target().model)

func _speed_settings() -> void:
	if is_instance_valid(_speed_box):
		_speed_box.queue_free()
		_speed_box = null
	show_agent_setup()

# ---------- one line after a Yes ----------

# The last change applied, as one line, with the rest of the chat hidden (the sheet lights the
# changed numbers meanwhile).
func one_line() -> void:
	var last := ""
	for m in desk().messages:
		if str(m.who) == "change" and desk().proposals[m.proposal].status == "applied":
			last = ", ".join(desk().proposals[m.proposal].lines)
	for c in full:
		if is_instance_valid(c):
			c.visible = false
	if is_instance_valid(_speed_box):
		_speed_box.queue_free()
		_speed_box = null
	line_text.text = "Done: " + last
	line.visible = true

func is_one_line() -> bool:
	return is_instance_valid(line) and line.visible

func full_size() -> void:
	for c in full:
		if is_instance_valid(c):
			c.visible = true
	line.visible = false
	fit()
