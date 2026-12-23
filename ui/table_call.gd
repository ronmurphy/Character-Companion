# The table finds you (game night, 2026-12-18: "everyone completely forgot how to join a table"; the user's
# pick A with B's big buttons and C's bar, 2026-12-23: mockups/shots/app/join-options-phone.jpg and -tablet.jpg).
# While a player's sheet is open the app looks for a table on the Wi-Fi by itself (core/table_net.gd watch):
#   · A phone held upright: a card comes up over the sheet, "Gabe's table is open · Join as Holt". Not now
#     leaves a gold bar above Ask. Let in, the map opens by itself.
#   · The wide layout (ui/table.gd: tablets, laptops, a phone on its side): the same in the map's place, which
#     stays covered until the table's own map is here ("a map needs to be blanked out or hidden from before a
#     player joins a table, the map may change after the table sync and join"). A map of the player's own (no
#     table's) isn't covered. An old one can still be looked at, with a strip that says it's old.
# While they wait to be let in, once on each device: who rolls the dice, the app or they.
# Never over the host's map or the DM's. main.gd puts it on (on(), below), not the sheet itself.
extends Control

const K := preload("res://ui/kit.gd")
const U := preload("res://core/util.gd")
const TableNet := preload("res://core/table_net.gd")
const TablePanel := preload("res://ui/table_panel.gd")
const TableMap := preload("res://ui/table_map.gd")
const BackRule := preload("res://ui/back_rule.gd")
const RollPad := preload("res://ui/roll_pad.gd")
const MP := preload("res://core/map_photo.gd")
const Tour := preload("res://ui/tour.gd")

const SETTLE := 1.6  # seconds: the opening screen (ui/splash.gd) first
const DAYS := ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"]
const MONTHS := ["", "Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]

var screen: Control  # ui/sheet.gd, or ui/table.gd when wide
var wide := false
var ch: Dictionary
var save: Callable
var _card: Control  # the upright card (its dim), or null
var _bar: Control  # the bar after Not now; on a wide screen, the strip over an old map or one's own
var _cover: Control  # wide: what's in the map's place
var _body: Control  # its middle, beside the floating sheet
var _words: Control  # …and what's in it, as wide as there's room for
var _holder: MarginContainer  # the card's place, above the fight's strip
var _who := {}  # a table's id → the label with who's there: kept up to date without building the card again
var _typed := ""  # the address as last typed: a slip is put right, not typed again
var _key := ""
var _age := 0.0
var _tried := false  # Join was tapped here: a No, or no answer, is said here
var _typing := false  # the host's address is being typed

static var _buzzed := {}  # a table's id → when its card buzzed: once, not for each player who comes in
static var looking_back := false  # an old map on purpose: kept while the phone or the window turns

static func on(sc: Control, character: Dictionary, is_wide: bool) -> Control:
	var c = load("res://ui/table_call.gd").new()
	c.name = "TableCall"
	c.screen = sc
	c.wide = is_wide
	c.ch = character
	c.save = sc.map_view._save_for_net if is_wide else sc._map_saved
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if is_wide:
		sc.add_child(c)
		sc.move_child(c, sc.map_view.get_index() + 1)  # under the sheet, the rail and the messages
	else:
		sc.get_parent().add_child(c)
		sc.get_parent().move_child(c, sc.get_index() + 1)
		sc.tree_exiting.connect(c.queue_free, CONNECT_ONE_SHOT)
	return c

func _ready() -> void:
	K.full(self)
	var net = TableNet.get_net(get_tree())
	net.watch(ch, save, self)
	if wide:
		screen.map_view._net_hook(net)
		looking_back = looking_back and net.role == ""
	_process(0.0)

func _exit_tree() -> void:
	var net = TableNet.running(get_tree())
	if net != null:
		net.unwatch(self)

func _t() -> Dictionary:
	return screen.t

# ---------- what's to be said now ----------

# {k: "" | "open" | "joining" | "dice" | "in" | "none" | "said" | "bar" | "old"} and what it needs.
func look() -> Dictionary:
	var net = TableNet.running(get_tree())
	if net == null or net.role == "host":
		return {"k": ""}
	if net.role == "guest":
		return _at(net)
	var said := str(net.status) if _tried else ""
	if not wide:
		if said != "":
			return {"k": "said", "said": said}
		if net.calls().size():
			return {"k": "open", "tables": net.calls()}
		return {"k": "bar", "tables": net.passed_calls()} if net.passed_calls().size() else {"k": ""}
	var all: Array = net.calls() + net.passed_calls()
	var rec: Dictionary = screen.map_view.current()
	var own: bool = not rec.is_empty() and str(rec.get("table", "")) == ""  # a map of their own: never last week's table
	if looking_back:
		return {"k": "old", "tables": all, "rec": rec}
	if own and net.calls().is_empty() and said == "":
		return {"k": "bar", "tables": all} if all.size() else {"k": ""}
	var trying: Array = net.found.values().filter(func(tb): return tb.get("test", false))
	return {"k": "open" if all.size() else "none", "tables": all, "rec": rec, "said": said, "own": own, "trying": str(trying[0].name) if trying.size() else ""}

func _at(net) -> Dictionary:
	if net.is_dm():
		return {"k": ""}
	var inside: bool = str(net.status).begins_with("At ")
	var ask: bool = net.greet and not RollPad.chosen()
	if inside and (not wide or net.map_in):
		return {"k": "dice"} if ask else {"k": ""}
	if inside:
		return {"k": "in", "ask": ask, "map": net.map_there}
	if wide:
		return {"k": ""} if net.map_in else {"k": "joining", "ask": ask}  # a short loss keeps the map up
	return {"k": "joining", "ask": ask} if net.greet else {"k": ""}  # back by itself: the ● Map button says so

func _process(d: float) -> void:
	_age += d
	if not is_instance_valid(screen):
		return
	var net = TableNet.running(get_tree())
	if net != null and net.role != "":
		looking_back = false  # joined: the table's own map
		_typing = false
		if str(net.status).begins_with("At "):
			_tried = false
	var s := look()
	if net != null and net.greet and s.k == "" and net.role == "guest" and str(net.status).begins_with("At "):
		_come_in(net)
	if wide:
		_wide_now(s)
	else:
		_upright_now(s)
	for tb in s.get("tables", []):
		var l = _who.get(TableNet._pass_key(tb))
		if is_instance_valid(l) and l.text != _who_line(tb):
			l.text = _who_line(tb)

# Let in: the map comes up on an upright phone, as the user asked ("they should see a larger Join table").
func _come_in(net) -> void:
	net.greet = false
	_tried = false
	if not wide and screen.is_visible_in_tree() and TableMap.open_by(screen) == null:
		TableMap.open(screen, _t())

func _sig(s: Dictionary) -> String:
	var net = TableNet.running(get_tree())
	var tb: Array = s.get("tables", []).map(func(x): return "%s/%s" % [x.name, TableNet._pass_key(x)])
	return "|".join([s.k, str(s.get("ask", "")), str(s.get("said", "")), str(s.get("map", "")), str(s.get("own", "")), str(s.get("trying", "")), "%s" % [tb], str(_t().get("id", "")), str(_typing),
		("%s/%s/%s" % [net.status, net.table_name, TablePanel.players_line(net)]) if net != null and net.role == "guest" else "", MP.map_file(s.rec) if not (s.get("rec", {}) as Dictionary).is_empty() else ""])

# ---------- a phone held upright ----------

func _upright_now(s: Dictionary) -> void:
	var clear := _clear()
	var bar: bool = s.k == "bar" and clear and not is_instance_valid(screen._toast_node) and K.keyboard(self) <= 0.0
	var card: bool = s.k in ["open", "joining", "dice", "said"] and clear
	var key := _sig(s) if bar or card else ""
	if key != _key:
		_key = key
		if is_instance_valid(_card):
			_card.queue_free()
		_card = null
		if is_instance_valid(_bar):
			_bar.queue_free()
		_bar = null
		if card:
			_card_up(s)
		elif bar:
			_bar = _bar_of(s.tables)
			add_child(_bar)
	if is_instance_valid(_card):
		_holder.add_theme_constant_override("margin_bottom", int(_strip_h() + 8 * K.S))
	if is_instance_valid(_bar):
		# Above Ask, wherever it is now (it goes down over the tab row while the page scrolls).
		var top: float = size.y - 104 * K.S
		if is_instance_valid(screen._pill):
			top = minf(top, screen._pill_rest().y)
		_bar.size = Vector2(minf(size.x - 16 * K.S, 520 * K.S), 0)
		_bar.position = Vector2((size.x - _bar.size.x) / 2.0, top - _bar.size.y - 8 * K.S)

# How much of the bottom the fight's strip has (joined mid-fight: it was over the dice question; the review, 2026-12-23).
func _strip_h() -> float:
	var area := get_global_rect()
	var top := area.end.y
	for tu in get_tree().get_nodes_in_group("cc_turn_ui"):
		if tu.has_method("covered_top") and tu.is_visible_in_tree():
			top = minf(top, tu.covered_top(area))
	return area.end.y - top

# Nothing else over the sheet: no window, question, tour or opening screen, and nobody's typing.
func _clear() -> bool:
	var tree := get_tree()
	if _age < SETTLE or not screen.is_visible_in_tree() or Tour.running(tree) != null:
		return false
	if not tree.get_nodes_in_group("cc_back_self").is_empty() or BackRule.modal_up(tree):
		return false
	var f := get_viewport().gui_get_focus_owner()
	if (f is LineEdit or f is TextEdit) and not (is_instance_valid(_card) and _card.is_ancestor_of(f)):
		return false
	for n in tree.get_nodes_in_group("cc_back") + tree.get_nodes_in_group("cc_popup"):
		if n != _card and not n.is_queued_for_deletion() and (not n is CanvasItem or n.is_visible_in_tree()):
			return false
	return true

func _card_up(s: Dictionary) -> void:
	var t := _t()
	var dim := ColorRect.new()
	dim.name = "TableCard"
	dim.color = Color(0.02, 0.03, 0.05, 0.55)
	K.full(dim)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	var card := K.P(t.sheet, _said(s, HORIZONTAL_ALIGNMENT_LEFT), [20, 16, 20, 18])
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	var holder := MarginContainer.new()
	holder.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	holder.grow_vertical = Control.GROW_DIRECTION_BEGIN
	holder.add_theme_constant_override("margin_left", K.sheet_side(size.x))
	holder.add_theme_constant_override("margin_right", K.sheet_side(size.x))
	holder.add_child(card)
	_holder = holder
	dim.add_child(holder)
	add_child(dim)
	_card = dim
	match str(s.k):
		"open":
			K.on_tap(dim, _not_now)
			BackRule.claim(dim, _not_now)
		"said":
			K.on_tap(dim, _heard)
			BackRule.claim(dim, _heard)
		_:
			BackRule.hold(dim)  # asked, or a question: Cancel and the answers are on it
	if s.k == "open":
		var now := Time.get_unix_time_from_system()
		if s.tables.any(func(tb): return now - float(_buzzed.get(TableNet._pass_key(tb), 0.0)) > 1800.0):
			load("res://core/buzz.gd").buzz(get_tree(), "next")
		for tb in s.tables:
			_buzzed[TableNet._pass_key(tb)] = now

# ---------- the wide layout: the map's place ----------

func _wide_now(s: Dictionary) -> void:
	var covers: bool = s.k in ["open", "joining", "dice", "in", "none"]
	if covers != screen.map_covered:
		screen.map_covered = covers
		screen.map_view.visible = not covers
		if not covers:
			screen.map_view.refresh()
	var key := _sig(s)
	var f := get_viewport().gui_get_focus_owner()
	var typing: bool = is_instance_valid(_cover) and f is LineEdit and _cover.is_ancestor_of(f) and _typing
	if key != _key and not (typing and s.k in ["none", "open"]):
		_key = key
		for c in [_cover, _bar]:
			if is_instance_valid(c):
				c.queue_free()
		_cover = null
		_bar = null
		if covers:
			_cover_up(s)
		elif s.k == "old" or s.k == "bar":
			_bar = _old_strip(s) if s.k == "old" else _bar_of(s.tables)
			add_child(_bar)
	var mv: Control = screen.map_view
	var span: Vector2 = mv.free_span()
	if span.y - span.x < 300 * K.S:
		span = Vector2(0, mv.size.x)
	if is_instance_valid(_cover):
		_cover.position = mv.position
		_cover.size = mv.size
		_body.position = Vector2(span.x + 16 * K.S, 0)
		_body.size = Vector2(span.y - span.x - 32 * K.S, mv.size.y - K.keyboard(self))
		# Each frame: as the screen opens, the map has no size yet (the review, 2026-12-23: a column a letter wide).
		_words.custom_minimum_size.x = clampf(_body.size.x, 0.0, 400.0 * K.S)
	if is_instance_valid(_bar):
		_bar.size = Vector2(minf(span.y - span.x - 24 * K.S, 460 * K.S), 0)
		var top := 50 * K.S
		if is_instance_valid(mv._note_node) and mv._note_node.is_visible_in_tree() and not mv._note_node.is_queued_for_deletion():
			top = maxf(top, mv._note_node.position.y + mv._note_node.size.y + 6 * K.S)  # under the map's own note
		_bar.position = mv.position + Vector2((span.x + span.y - _bar.size.x) / 2.0, top)

func _cover_up(s: Dictionary) -> void:
	_cover = Control.new()
	_cover.name = "MapCover"
	_cover.mouse_filter = Control.MOUSE_FILTER_STOP
	_cover.clip_contents = true
	_cover.add_child(K.background(_t()))
	if screen.phone:
		K.on_tap(_cover, func(): screen._map_tapped({}))  # as a tap on the map: the rail goes back in
	_body = CenterContainer.new()
	_body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var v := _said(s, HORIZONTAL_ALIGNMENT_CENTER)
	_words = v
	_body.add_child(v)
	_cover.add_child(_body)
	add_child(_cover)

# ---------- the words and the buttons, for both ----------

func _said(s: Dictionary, al: HorizontalAlignment) -> VBoxContainer:
	var t := _t()
	var net = TableNet.running(get_tree())
	var v := K.VB(10)
	match str(s.k):
		"open":
			var tbs: Array = s.tables
			var one: Dictionary = tbs[0]
			v.add_child(_head(str(one.name) + " is open" if tbs.size() == 1 else "%d tables are open" % tbs.size(), TableMap.GREEN, al))
			if str(s.get("said", "")) != "":
				v.add_child(_line(str(s.said), t.danger, al))
			if tbs.size() == 1:
				var there := _line(_who_line(one), t.text2, al)
				_who[TableNet._pass_key(one)] = there
				v.add_child(there)
				v.add_child(_big("Join as %s" % TableNet.char_name(ch), "", true, _join.bind(one), "JoinTable"))
			else:
				for i in mini(4, tbs.size()):
					var b := _big("Join %s" % tbs[i].name, _who_line(tbs[i]), true, _join.bind(tbs[i]), "JoinTable%d" % (i + 1))
					_who[TableNet._pass_key(tbs[i])] = b.get_meta("sub")
					v.add_child(b)
			if not wide or s.get("own", false):
				v.add_child(_big("Not now", "", false, _not_now, "NotNow"))
			elif not (s.rec as Dictionary).is_empty():
				v.add_child(_big("Look at an old map", _old_line(s.rec), false, _look_back, "OldMap"))
			if wide:
				K.tour(v, "together")
		"none" when _typing:  # short: a phone on its side has the keyboard over its lower half
			v.add_child(_head("The host's address", null, al))
			if str(s.said) != "":
				v.add_child(_line(str(s.said), t.danger, al))
			v.add_child(_address(al))
			v.add_child(_big("Back", "", false, func(): _typing = false, "BackFromAddress"))
		"none":
			v.add_child(_head("No table open yet", null, al))
			if str(s.said) != "":
				v.add_child(_line(str(s.said), t.danger, al))
			v.add_child(_line("%s is trying an adventure out. It shows here when that's done." % s.trying if str(s.get("trying", "")) != "" else "When your DM opens one on this Wi-Fi, it shows here by itself.", t.text2, al))
			if OS.has_feature("windows") and not _met():
				v.add_child(_line("If Windows asks whether this app may use the network, choose Allow, or it can't find one.", t.text2, al))
			v.add_child(K.gap(2))
			v.add_child(_big("Host a table", "Everyone joins this device", false, _host, "HostTable"))
			if (s.rec as Dictionary).is_empty():
				v.add_child(_big("A map of your own", "From a photo, or your computer", false, _look_back, "OldMap"))
			else:
				v.add_child(_big("Look at an old map", _old_line(s.rec), false, _look_back, "OldMap"))
			v.add_child(_address(al))
			K.tour(v, "together")
		"joining", "in", "dice":
			_waiting(v, s, net, al)
		"said":
			v.add_child(_head(str(s.said), t.danger, al))
			v.add_child(_big("OK", "", true, _heard, "Heard"))
	return v

func _waiting(v: VBoxContainer, s: Dictionary, net, al: HorizontalAlignment) -> void:
	var t := _t()
	var name := str(net.table_name) if str(net.table_name) != "" else "the table"
	var st := str(net.status)
	match str(s.k):
		"in":
			v.add_child(_head("You're at %s" % name, TableMap.GREEN, al))
			v.add_child(_line({true: "Its map is on the way.", false: "No map yet. It shows here when the DM puts one up."}.get(s.map, "Its map shows here when it comes."), t.text2, al))
			var who := TablePanel.players_line(net)
			if who != "":
				v.add_child(_line(who, t.text, al))
		"dice":
			v.add_child(_head("You're in!", TableMap.GREEN, al))
		_:
			var back := st.begins_with("Getting back") or st.begins_with("Lost")
			v.add_child(_head("Getting back to %s…" % name if back else "Joining %s…" % name, t.accent, al))
			var host := name.trim_suffix("'s table") if name.ends_with("'s table") else "The host"
			v.add_child(_line("Looking for it on the Wi-Fi." if back else ("%s lets you in, then the map opens by itself." % host if st.begins_with("Waiting") else "Asking to come in."), t.text2, al))
	if s.get("ask", false) or s.k == "dice":
		v.add_child(K.gap(2))
		v.add_child(_line("Your dice tonight?" if s.k == "dice" else "While you wait: your dice tonight?", t.text, al, 15))
		v.add_child(K.HB(8, [K.expand(_big("The app rolls", "", true, _dice.bind(false), "AppRolls")), K.expand(_big("I roll my own", "", false, _dice.bind(true), "OwnDice"))]))
		v.add_child(_line("Asked once. Change it any time in Settings.", t.text2, al, 12))
	if s.k == "joining":
		v.add_child(_big("Cancel", "", false, _cancel, "CancelJoin"))
	elif s.k == "in":
		v.add_child(_big("Leave the table", "", false, _cancel, "CancelJoin"))

func _head(words: String, dot, al: HorizontalAlignment) -> Control:
	var t := _t()
	var l := K.L(words, t.fh, 22, t.text, al, {"wrap": true})
	if dot == null:
		return l
	if al == HORIZONTAL_ALIGNMENT_CENTER:
		# The dot and the words together in the middle; a long name wraps under itself.
		var fs: LabelSettings = l.label_settings
		var w: float = fs.font.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, fs.font_size).x + 4 * K.S
		l.custom_minimum_size.x = minf(w, 340 * K.S)
	else:
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var d := K.drawn(Vector2(11, 11), func(c: Control): c.draw_circle(c.size / 2, c.size.x / 2, dot))
	var row := K.HB(9, [K.center_v(d), l])
	return K.center(row) if al == HORIZONTAL_ALIGNMENT_CENTER else row

func _line(words: String, col: Color, al: HorizontalAlignment, sz := 14) -> Label:
	return K.L(words, _t().fb, sz, col, al, {"wrap": true})

func _big(words: String, sub: String, main: bool, fn: Callable, nm: String) -> Control:
	var t := _t()
	var col: Color = t.bg.fill2 if main else t.text
	var v := K.VB(1, [K.L(words, t.fb, 18 if main else 16, col, HORIZONTAL_ALIGNMENT_CENTER, {"clip": true})])
	var under: Label = null
	if sub != "":
		under = K.L(sub, t.fb, 13, Color(col, 0.8), HORIZONTAL_ALIGNMENT_CENTER, {"clip": true})
		v.add_child(under)
	var p := K.P({"fill": t.accent if main else Color(t.accent, 0.07), "radius": 14, "border": t.accent if main else Color(t.accent, 0.45), "bw": 1.5}, v, [14, 11, 14, 11])
	p.name = nm
	p.set_meta("sub", under)
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	p.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	K.on_tap(p, fn)
	return p

# "Sela, Tamsin and Gabe (DM) are there."; an older app says only how many.
static func _who_line(tb: Dictionary) -> String:
	var who: Array = tb.get("who", [])
	if who.is_empty():
		return "%s · %d player%s" % [tb.device, tb.players, "" if int(tb.players) == 1 else "s"]
	var more := int(tb.players) - who.size()
	var names: Array = who.duplicate()
	if more > 0:
		names.append("%d more" % more)
	return "%s is there." % names[0] if names.size() == 1 else "%s and %s are there." % [", ".join(names.slice(0, -1)), names[-1]]

# "Friday, Dec 18", from the map's own time ("2026-12-18 22:41:00").
static func day_of(rec: Dictionary) -> String:
	var at := str(rec.get("at", ""))
	if at.length() < 10:
		return ""
	var d := Time.get_datetime_dict_from_datetime_string(at.substr(0, 10) + "T12:00:00", true)
	return "%s, %s %d" % [DAYS[int(d.weekday)], MONTHS[clampi(int(d.month), 0, 12)], int(d.day)] if not d.is_empty() else ""

static func _old_line(rec: Dictionary) -> String:
	return "The last one: %s" % day_of(rec) if day_of(rec) != "" else ""

# ---------- the bars ----------

# C's gold bar: a table is open, after Not now. A tap on it joins; with several, it asks which.
func _bar_of(tables: Array) -> Control:
	var t := _t()
	var ink: Color = t.bg.fill2
	var many := tables.size() > 1
	var dot := K.center_v(K.drawn(Vector2(10, 10), func(c: Control): c.draw_circle(c.size / 2, c.size.x / 2, Color("#1f7a2c"))))
	var words := K.expand(K.center_v(K.L("%d tables are open" % tables.size() if many else "%s is open" % tables[0].name, t.fb, 15, ink, HORIZONTAL_ALIGNMENT_LEFT, {"clip": true})))
	var go := K.P({"fill": ink, "radius": 14}, K.L("Which one?" if many else "Join", t.fb, 14, t.accent), [14, 5, 14, 5])
	go.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var p := K.P({"fill": t.accent, "radius": 14, "shadow": true, "shadow_a": 0.5, "shadow_size": 10}, K.HB(9, [dot, words, K.center_v(go)]), [14, 7, 8, 7])
	p.name = "TableBar"
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	K.on_tap(p, func():
		if many:
			TableNet.get_net(get_tree()).passed.clear()  # the card again
		else:
			_join(tables[0]))
	return p

# Over an old map looked at on purpose: whose it is and from when, and the way back; Join when a table's open.
func _old_strip(s: Dictionary) -> Control:
	var t := _t()
	var rec: Dictionary = s.rec
	var words := "Your maps"
	if not rec.is_empty() and str(rec.get("table", "")) != "":
		words = "An old map: %s%s" % [rec.table, (", " + day_of(rec)) if day_of(rec) != "" else ""]
	elif not rec.is_empty():
		words = "A map of your own"
	var row := K.HB(8, [K.expand(K.center_v(K.L(words, t.fb, 14, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})))])
	var tables: Array = s.tables
	if tables.size() == 1:
		var j := TablePanel.chip(t, "Join %s" % tables[0].name, _join.bind(tables[0]))
		j.name = "JoinTable"
		row.add_child(K.center_v(j))
	var c := TablePanel.chip(t, "Close" if tables.size() < 2 else "%d tables are open" % tables.size(), func(): looking_back = false, tables.size() != 1)
	c.name = "CloseOld"
	row.add_child(K.center_v(c))
	var p := K.P({"fill": Color(t.sheet.fill, 0.97), "radius": 14, "border": t.accent, "bw": 1.5, "shadow": true, "shadow_a": 0.5, "shadow_size": 10}, row, [14, 7, 8, 7])
	p.name = "OldMapStrip"
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	return p

# "Playing from another place?": the host's address, behind a line of its own (Tailscale from another city).
func _address(al: HorizontalAlignment) -> Control:
	var t := _t()
	if not _typing:
		var l := K.L("Playing from another place? Type the host's address ›", t.fb, 13, t.accent, al, {"wrap": true})
		l.name = "TypeAddress"
		l.custom_minimum_size.y = 34 * K.S
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		l.mouse_filter = Control.MOUSE_FILTER_STOP
		K.on_tap(l, func(): _typing = true)
		return l
	var addr := K.field(LineEdit.new(), t, 14, 10)
	addr.name = "Address"
	addr.placeholder_text = "The host's address or name, e.g. boston"
	addr.text = _typed
	addr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var go := func(_x := ""):
		var a := addr.text.strip_edges()
		if a != "":
			_tried = true
			_typed = a
			addr.release_focus()  # what it says if that fails goes over the box, which waits for this
			var net = TableNet.get_net(get_tree())
			_mine(net)
			net.table_name = ""
			net.join(a)
	addr.text_submitted.connect(go)
	addr.ready.connect(func(): addr.grab_focus.call_deferred())
	return K.HB(6, [addr, K.center_v(TablePanel.chip(t, "Join", go))])

# ---------- what the buttons do ----------

# Whose sheet it is. Not net.look(), a list on screen: a join that failed at once left it asking every second.
func _mine(net) -> void:
	net.ch = ch
	net.save_cb = save

func _join(tb: Dictionary) -> void:
	var net = TableNet.get_net(get_tree())
	_tried = true
	_met(true)
	_mine(net)
	net.join(str(tb.ip), int(tb.port))

func _not_now() -> void:
	var net = TableNet.running(get_tree())
	if net != null:
		net.status = ""
		for tb in net.calls():
			net.pass_over(tb)
	_tried = false

# A table has been found on this device before: Windows has had its question.
static func _met(now := false) -> bool:
	var cf := ConfigFile.new()
	cf.load(RollPad.PREFS)
	if now and not cf.has_section_key("app", "table_met"):
		cf.set_value("app", "table_met", true)
		cf.save(RollPad.PREFS)
	return cf.has_section_key("app", "table_met")

func _heard() -> void:
	var net = TableNet.running(get_tree())
	if net != null:
		net.status = ""
	_tried = false

func _cancel() -> void:
	_tried = false
	var net = TableNet.running(get_tree())
	if net != null:
		net.stop()
	if wide:
		screen.map_view.refresh()

func _dice(real: bool) -> void:
	RollPad.set_real_dice(real)

func _look_back() -> void:
	looking_back = true

func _host() -> void:
	var net = TableNet.get_net(get_tree())
	var err: String = net.host(ch, save)
	if err != "":
		net.status = err
		_tried = true
		return
	screen.map_covered = false
	screen.map_view.visible = true
	screen.map_view.refresh()
	screen.map_view._table_menu()
