# Play together on the sheet, above Rest, for a phone held upright (the user's pick B, 2026-12-08,
# mockups/shots/app/portrait-join-map-options.png: before, joining needed the phone turned
# sideways). One button: "Play together" until this device is at a table (the map's bar and the DM's
# home say it too, the UI audit's #13 C, 2026-12-20), then "● Map": the dot green when you're in,
# gold while asking to join (or the host paused), red when the table was lost; the host sees how
# many wait to come in. Play together opens the tables on this Wi-Fi (ui/table_panel.gd), the same
# list as the map's; Map opens the table's map full screen (ui/table_map.gd), whose title opens the
# table's card with Leave the table. A hold on Map opens that card too (the user's test, 2026-12-21:
# "the long press on the map still showed the map, [not] the disconnect options": #13 had taken the
# hold away, as only the tour told of it; it's back beside the title, not instead of it).
extends MarginContainer

const K := preload("res://ui/kit.gd")
const TableNet := preload("res://core/table_net.gd")
const TablePanel := preload("res://ui/table_panel.gd")
const Nights := preload("res://ui/nights.gd")
const TableMap := preload("res://ui/table_map.gd")

var t: Dictionary
var ch: Dictionary
var sheet: Control  # the sheet it's on: the Map screen opens beside it
var save: Callable  # saves the character after a change from the table
var card: Callable  # opens a card over the sheet: card.call(content) → its holder (queue_free closes it)
var hit_h := 30.0  # the tap area's height (half the header's), more than the button drawn
var _state := "-"
var _join: Control  # the Join card's holder, while it's open
var _join_box: VBoxContainer
var _join_key := ""

func setup(theme: Dictionary, character: Dictionary, on: Control, save_fn: Callable, card_fn: Callable) -> Control:
	t = theme
	ch = character
	sheet = on
	save = save_fn
	card = card_fn
	return self

func _ready() -> void:
	add_theme_constant_override("margin_left", int(10 * K.S))  # a little wider than it looks
	custom_minimum_size.y = hit_h * K.S
	K.on_tap(self, _tap)
	K.on_hold(self, _hold)
	_process(0.0)

# Checked every frame (a few string compares): the button changes as soon as the table does.
func _process(_d: float) -> void:
	var s := state(get_tree())
	if s != _state:
		# Hosting, someone new asks to come in: the Map screen opens with Let in, as the map's
		# table menu does sideways.
		var was := int(_state.substr(5)) if _state.begins_with("host:") else 0
		if s.begins_with("host:") and int(s.substr(5)) > was and _state != "-" and TableMap.open_by(sheet) == null and is_instance_valid(sheet):
			TableMap.open(sheet, t)
		_state = s
		_build()
	if is_instance_valid(_join):
		_fill_join()

# "" off a table; "in" at one (or hosting); "wait" asking to join or the host paused; "lost";
# "host:N" hosting with N asking to come in.
static func state(tree: SceneTree) -> String:
	var net = TableNet.running(tree)
	if net == null or net.role == "":
		return ""
	if net.role == "host":
		var w: int = net.waiting().size()
		return "host:%d" % w if w else "in"
	if str(net.status).begins_with("Lost"):
		return "lost"
	if str(net.status).begins_with("At ") and str(net.alert.get("kind", "")) != "hostaway":
		return "in"
	return "wait"

func _build() -> void:
	for c in get_children():
		if not (c is Timer):  # the hold's timer (K.on_hold) stays
			c.queue_free()
	var row := K.HB(6)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	if _state == "":
		# On two lines: on one it took the name's room on a 360 dp phone (2026-12-20).
		row.add_child(K.L("Play\ntogether", t.fb, 14, t.accent, HORIZONTAL_ALIGNMENT_CENTER))
		tooltip_text = "Join a table on this Wi-Fi, or host one"
	else:
		var col: Color = TableMap.GREEN
		if _state == "lost":
			col = t.danger
		elif _state != "in":
			col = t.accent
		row.add_child(K.center_v(K.drawn(Vector2(9, 9), func(c: Control): c.draw_circle(c.size / 2, c.size.x / 2, col))))
		row.add_child(K.L("Map", t.fb, 14, t.accent))
		if _state.begins_with("host:"):
			var n := _state.substr(5)
			var badge := K.P({"fill": t.accent, "radius": 9}, K.L(n, t.fb, 11, t.bg.fill2, HORIZONTAL_ALIGNMENT_CENTER), [5, 0, 5, 0])
			row.add_child(K.center_v(badge))
		tooltip_text = "The table's map. Hold it, or tap its title, for Leave the table."
	var p := K.P(t.chip, row, [12, 4, 12, 4])
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE  # the button itself takes the taps
	add_child(p)

func _tap() -> void:
	if _state == "":
		_open_join()
	elif is_instance_valid(sheet) and TableMap.open_by(sheet) == null:
		TableMap.open(sheet, t)

# A hold at a table: the Map screen with the table's card up (who's there, Leave the table or Stop
# hosting), as a tap on its title gives. Off a table it's a tap (Play together).
func _hold() -> void:
	if _state == "":
		_open_join()
		return
	if not is_instance_valid(sheet):
		return
	var m = TableMap.open_by(sheet)
	if m == null:
		m = TableMap.open(sheet, t)
	m.table_card.call_deferred()  # once its screen is built

# ---------- Join: the tables on this Wi-Fi ----------

func _open_join() -> void:
	var net = TableNet.get_net(get_tree())
	_join_box = K.VB(8)
	_join_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_join_key = ""
	if net.status != "" and net.role == "":
		net.status = ""  # an old "Couldn't reach" isn't news now
	_join = card.call(_join_box)
	_fill_join()
	_join.tree_exiting.connect(_join_closed.bind(_join))

# The card closed (a tap outside, let in, the sheet drawn again). A method, not a lambda: if this
# button goes first, the link goes with it.
func _join_closed(holder: Control) -> void:
	var n = TableNet.running(get_tree()) if is_inside_tree() else null
	if n != null:
		n.stop_looking()  # closed without joining: stop asking the Wi-Fi
	if _join == holder:
		_join = null

# The card follows the table: tables found or gone, asking to join, let in (the card closes:
# the button turns to ● Map).
func _fill_join() -> void:
	var net = TableNet.running(get_tree())
	if net == null:
		return
	if net.role == "host" or (net.role == "guest" and _state == "in"):
		_join.queue_free()
		_join = null
		return
	var key := "%s|%s|%s" % [net.role, net.status, ",".join(net.found.keys().map(func(k): return "%s:%s:%s" % [k, net.found[k].name, net.found[k].players]))]
	if key == _join_key:
		return
	var typing := _find_edit(_join_box)
	if typing != null and typing.has_focus():
		return  # not while an address is being typed (the keyboard would go): when it's done
	_join_key = key
	var typed := ""
	for c in _join_box.get_children():
		var le := _find_edit(c)
		if le != null:
			typed = le.text
		c.queue_free()
	if net.role == "guest":
		_join_box.add_child(K.L("Play together", t.fh, 19, t.text))
		_join_box.add_child(K.L(str(net.status), t.fb, 14, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
		_join_box.add_child(K.HB(8, [TablePanel.chip(t, "Cancel", func(): net.stop(), false), K.expand(K.gap(0))]))
		return
	var list := TablePanel.join_list(net, ch, t, save, func(): pass)
	list.add_child(Nights.row(t, net, ch, func():
		if is_instance_valid(_join):
			_join.queue_free()
		Nights.open(get_tree(), t, net, ch)))
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_join_box.add_child(list)
	if typed != "":
		var le := _find_edit(list)
		if le != null:
			le.text = typed

static func _find_edit(n: Node) -> LineEdit:
	if n is LineEdit:
		return n
	for c in n.get_children():
		var f := _find_edit(c)
		if f != null:
			return f
	return null
