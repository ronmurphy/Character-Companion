# Writing a note for a familiar to carry (the user's design, 2026-12-08 and 12-09; the bottom row of
# mockups/shots/app/familiar-notes-options.png): who it's for (everyone, the DM, a player), what it
# says, and who carries it: the sender's own familiar when their sheet has Find Familiar or Pact of
# the Chain (the form they pick, kept), else one at random. Opened by the envelope beside Join and
# Rest, Reply on a note, the DM's Notes list, or typed in Ask: /msg <name> <text>, /all <text>.
extends Control

const K := preload("res://ui/kit.gd")
const U := preload("res://core/util.gd")
const Themes := preload("res://ui/themes.gd")
const Fam := preload("res://ui/familiars.gd")
const TableNet := preload("res://core/table_net.gd")

var net
var t: Dictionary
var to := ""
var fam := ""
var field: TextEdit
var _chips: Control
var _send_l: Label
var _fam_l: Label

static func open(tree: SceneTree, table, who := "") -> Control:
	var cl: CanvasLayer = tree.root.get_node_or_null("NoteWrite")
	if cl == null:
		cl = CanvasLayer.new()
		cl.name = "NoteWrite"
		cl.layer = 71
		tree.root.add_child(cl)
	for old in cl.get_children():
		old.queue_free()
	var v = load("res://ui/note_write.gd").new()
	v.net = table
	v.to = who
	cl.add_child(v)
	return v

# Whether this device is at a table (the envelope shows, /msg works).
static func at_table(table) -> bool:
	return table != null and str(table.role) != "" and (table.role == "host" or str(table.status).begins_with("At "))

# The sender's own familiar, when their sheet has one ("" when it hasn't): the form they picked.
static func own_familiar(c: Dictionary) -> String:
	var s := JSON.stringify(c.get("spells", [])) + JSON.stringify(c.get("features", [])) + JSON.stringify(c.get("classes", []))
	if not ("Find Familiar" in s or "Pact of the Chain" in s):
		return ""
	var pick := str(U.dg(c, "display").get("familiar", ""))
	return pick if pick in TableNet.FAMILIARS else "owl"

func _ready() -> void:
	K.full(self)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var c: Dictionary = net.ch if net != null and net.ch is Dictionary else {}
	t = Themes.get_theme(str(U.dg(c, "display").get("theme", "obsidian")))
	fam = own_familiar(c)
	if fam == "":
		fam = TableNet.FAMILIARS[randi() % TableNet.FAMILIARS.size()]
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.03, 0.05, 0.55)
	K.full(dim)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	K.on_tap(dim, queue_free)
	load("res://ui/back_rule.gd").claim(self, queue_free)  # the phone's Back too
	add_child(dim)
	var v := K.VB(10)
	v.add_child(K.L("Send a note", t.fh, 22, t.accent))
	v.add_child(K.L("TO", t.fb, 11, t.text2))
	_chips = HFlowContainer.new()
	_chips.add_theme_constant_override("h_separation", int(8 * K.S))
	_chips.add_theme_constant_override("v_separation", int(8 * K.S))
	v.add_child(_chips)
	field = TextEdit.new()
	field.name = "Text"
	field.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	field.custom_minimum_size.y = 110 * K.S
	field.placeholder_text = "What does it say?"
	_style(field)
	field.text_changed.connect(_refresh)
	v.add_child(field)
	_fam_l = K.L("", t.fb, 13, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})
	if own_familiar(c) != "":
		K.on_tap(_fam_l, _next_familiar)
		_fam_l.tooltip_text = "Tap for another form"
	v.add_child(_fam_l)
	_send_l = K.L("", t.fb, 16, t.bg.fill2, HORIZONTAL_ALIGNMENT_CENTER)
	var send := K.P({"fill": t.accent, "radius": 20}, _send_l, [18, 8, 18, 8])
	send.name = "Send"
	K.on_tap(send, _send)
	send.mouse_filter = Control.MOUSE_FILTER_STOP
	var cancel := K.P({"radius": 20, "border": t.text2, "bw": 1.5, "fill": Color(0, 0, 0, 0)}, K.L("Cancel", t.fb, 16, t.text2, HORIZONTAL_ALIGNMENT_CENTER), [18, 8, 18, 8])
	K.on_tap(cancel, queue_free)
	cancel.mouse_filter = Control.MOUSE_FILTER_STOP
	v.add_child(K.HB(10, [send, cancel]))
	var card := K.P(t.sheet, v, [20, 16, 20, 20])
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	var holder := MarginContainer.new()
	holder.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)  # at the top: the keyboard comes up from the bottom
	var side := K.sheet_side(get_viewport_rect().size.x)
	holder.add_theme_constant_override("margin_left", side)
	holder.add_theme_constant_override("margin_right", side)
	holder.add_theme_constant_override("margin_top", int(40 * K.S))
	holder.add_child(card)
	add_child(holder)
	_refresh()
	field.grab_focus.call_deferred()

# Who it can go to: everyone, the DM (not themself), each other player at the table.
func choices() -> Array:
	var out := [["all", "Everyone"]]
	var me := TableNet.device_id()
	var dm: String = net.dm_device() if net != null else ""
	if dm != "" and dm != me:
		# With the DM's name (the user, 2026-12-11: players couldn't find how to write to the DM).
		var dm_name := ""
		for pl in net.players():
			if str(pl.get("id", "")) == dm:
				dm_name = str(pl.get("name", "")).strip_edges()
		out.append(["dm", "The DM" + ((" (%s)" % dm_name) if dm_name not in ["", "Dungeon Master", "The DM", "A player"] else "")])
	if net != null:
		for pl in net.players():
			var id := str(pl.get("id", ""))
			if id != me and id != dm:
				out.append([id, str(pl.get("name", "?")) + (" (away)" if pl.get("away", false) else "")])
	return out

func _refresh() -> void:
	for ch in _chips.get_children():
		ch.queue_free()
	var opts := choices()
	if net != null and to != "" and to == net.dm_device():
		to = "dm"  # a reply to the DM
	if not opts.any(func(o): return o[0] == to):
		to = opts[1][0] if opts.size() > 1 else "all"  # one person, never everyone by chance
	for o in opts:
		var on: bool = o[0] == to
		var chip := K.P({"fill": t.accent if on else Color(0, 0, 0, 0), "radius": 16, "border": t.accent if on else t.text2, "bw": 1.5},
			K.L(o[1], t.fb, 15, t.bg.fill2 if on else t.text2, HORIZONTAL_ALIGNMENT_CENTER), [14, 6, 14, 6])
		chip.name = "To " + str(o[1])
		var key: String = o[0]
		K.on_tap(chip, func():
			to = key
			_refresh())
		chip.mouse_filter = Control.MOUSE_FILTER_STOP
		_chips.add_child(chip)
	var own := own_familiar(net.ch if net != null and net.ch is Dictionary else {}) != ""
	_fam_l.text = ("Your familiar carries it: %s  ›" % Fam.a(fam)) if own else "Carried by %s (one at random; yours when your sheet has Find Familiar)." % Fam.a(fam)
	_send_l.text = "Send by %s  ›" % fam

func _next_familiar() -> void:
	var list: Array = TableNet.FAMILIARS
	fam = list[(list.find(fam) + 1) % list.size()]
	var c: Dictionary = net.ch
	if not (c.get("display") is Dictionary):
		c["display"] = {}
	c.display["familiar"] = fam
	net._saved()
	_refresh()

func _send() -> void:
	var text := field.text.strip_edges()
	if text == "" or net == null:
		field.grab_focus()
		return
	if net.send_note(to, text, fam) != "":
		net.say("note", "Sent to %s by %s." % [net.note_to_name(to), Fam.a(fam)], 3)
	queue_free()

func _style(te: TextEdit) -> void:
	style_box(te, t)

static func style_box(te: TextEdit, t: Dictionary) -> void:  # a handout's too (ui/handout_edit.gd)
	var f: Dictionary = t.get("field", {"fill": Color(0, 0, 0, 0.3), "border": Color(1, 1, 1, 0.2), "bw": 1.0, "radius": 10})
	var sb := StyleBoxFlat.new()
	sb.bg_color = f.fill
	sb.border_color = f.border
	sb.set_border_width_all(int(maxf(1, float(f.get("bw", 1.0)) * K.S)))
	sb.set_corner_radius_all(int(float(f.get("radius", 10)) * K.S))
	sb.set_content_margin_all(10 * K.S)
	var focus := sb.duplicate()
	focus.border_color = t.accent
	te.add_theme_stylebox_override("normal", sb)
	te.add_theme_stylebox_override("read_only", sb)
	te.add_theme_stylebox_override("focus", focus)
	te.add_theme_font_override("font", t.fb)
	te.add_theme_font_size_override("font_size", int(16 * K.S))
	te.add_theme_color_override("font_color", t.text)
	te.add_theme_color_override("font_placeholder_color", Color(t.text2, 0.7))

# ---------- the envelope beside Join and Rest ----------

static func envelope_icon(th: Dictionary) -> Control:
	return K.drawn(Vector2(22, 15), func(c: Control):
		var r := Rect2(Vector2(1, 1) * K.S, c.size - Vector2(2, 2) * K.S)
		c.draw_rect(r, th.accent, false, 1.8 * K.S)
		c.draw_polyline(PackedVector2Array([r.position, Vector2(r.get_center().x, r.position.y + r.size.y * 0.6), Vector2(r.end.x, r.position.y)]), th.accent, 1.8 * K.S, true))

static func envelope(th: Dictionary, host: Control) -> Control:
	var chip := K.P(th.chip, K.center(envelope_icon(th)), [10, 6, 10, 6])
	chip.name = "Envelope"
	chip.tooltip_text = "Send a note (a familiar carries it)"
	chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	K.on_tap(chip, func():
		var table = TableNet.running(host.get_tree())
		if at_table(table):
			open(host.get_tree(), table))
	# Only at a table; looked at twice a second (joining and leaving don't rebuild the header).
	var tm := Timer.new()
	tm.wait_time = 0.5
	tm.autostart = true
	chip.add_child(tm)
	chip.visible = false
	tm.timeout.connect(func():
		if host.is_inside_tree():
			chip.visible = at_table(TableNet.running(host.get_tree())))
	return chip

# ---------- /msg and /all in Ask ----------

# "/msg <name> <text>" or "/all <text>" typed in Ask: sent, and what to say back. "" when it isn't one.
static func command(tree: SceneTree, text: String) -> String:
	var low := text.strip_edges().to_lower()
	if not (low.begins_with("/msg") or low.begins_with("/all")):
		return ""
	var table = TableNet.running(tree)
	if not at_table(table):
		return "Notes go by familiar to the people at your table: join one first (Play together)."
	var rest := text.strip_edges().substr(4).strip_edges()
	var who := "all"
	if low.begins_with("/msg"):
		var best := ""
		var best_len := 0
		var me := TableNet.device_id()
		var names := [["dm", "the dm"], ["dm", "dm"]]
		for pl in table.players():
			if str(pl.get("id", "")) == me:
				continue
			var nm := str(pl.get("name", "")).to_lower()
			names.append([str(pl.id), nm])
			names.append([str(pl.id), nm.split(" ")[0]])
		for kv in names:
			var nm: String = kv[1]
			if nm != "" and rest.to_lower().begins_with(nm) and (rest.length() == nm.length() or rest.substr(nm.length(), 1) in [" ", ",", ":"]) and nm.length() > best_len:
				best = kv[0]
				best_len = nm.length()
		if best == "" or (best == "dm" and table.dm_device() == ""):
			var list: Array = table.players().filter(func(p): return str(p.get("id", "")) != me).map(func(p): return str(p.get("name", "?")))
			return "Who's it for? Start with their name: /msg Gwark meet me by the stables. At the table: %s." % (", ".join(list) if list.size() else "nobody else yet")
		who = best
		rest = rest.substr(best_len).strip_edges().trim_prefix(":").trim_prefix(",").strip_edges()
	if rest.length() >= 2 and rest.begins_with("\"") and rest.ends_with("\""):
		rest = rest.substr(1, rest.length() - 2)
	if rest == "":
		return "What does it say? /msg Gwark meet me by the stables, or /all to everyone."
	var c: Dictionary = table.ch if table.ch is Dictionary else {}
	var f := own_familiar(c)
	var id: String = table.send_note(who, rest, f)
	var sent := ""
	for x in table.notes:
		if str(x.get("id", "")) == id:
			sent = str(x.get("fam", ""))
	return "Sent to %s by %s: \"%s\"" % [table.note_to_name(who), Fam.a(sent if sent != "" else "raven"), rest] if id != "" else "It couldn't be sent."
