# D of the play test's cards (the user, 2026-12-22: "i like A, maybe with an option to show D"): a tap on her
# face opens her real sheet beside the map (a phone: over it), the one a player has, with the four names along
# its top. What the DM rolls on it goes to the table from her own seat (core/table_net.gd at), like a player's.
extends Control

const K := preload("res://ui/kit.gd")
const PT := preload("res://core/play_test.gd")
const TableNet := preload("res://core/table_net.gd")
const Bar := preload("res://ui/girls_bar.gd")
const W := 420.0

var mv
var pt
var key := ""
var t: Dictionary
var _panel: Control
var _tabs: HBoxContainer
var _body: Control
var _sheet: Control
var _seen := 0  # her sheet as last drawn
var _tick := 0.0
var _laid := []

static func open(map, play, who: String) -> Control:
	var old = map.get_tree().get_first_node_in_group("cc_girls_sheet")
	if old != null and not old.is_queued_for_deletion():
		if old.key == who:
			old.close()  # a second tap on her face puts it away
			return null
		old.show_girl(who)
		return old
	var v = load("res://ui/girls_sheet.gd").new()
	v.mv = map
	v.pt = play
	v.t = map.t
	v.key = who
	v.name = "GirlsSheet"
	v.set_meta("cc_stay", true)  # a refresh of the map leaves it (ui/map_view.gd _refresh_body)
	v.add_to_group("cc_girls_sheet")
	if full(map):
		map.get_tree().root.add_child(v)  # over everything, the turn order's bar too (ui/turn_ui.gd)
	else:
		map.add_child(v)
	return v

# Whether there's no room for it beside the map (a phone).
static func full(map) -> bool:
	map.avoid = Rect2()
	var span: Vector2 = map.free_span(Vector2(map.size.y - 100 * K.S, map.size.y))
	return span.y - span.x < (W + 260) * K.S or map.size.y < 560 * K.S

func _ready() -> void:
	K.full(self)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tabs = K.HB(4)
	_body = Control.new()
	_body.clip_contents = true
	_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_panel = K.P({"fill": t.bg.fill2, "radius": 14, "border": t.accent, "bw": 1.5, "shadow": true}, K.VB(4, [_tabs, _body]), [6, 6, 6, 6])
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_panel.clip_contents = true
	add_child(_panel)
	load("res://ui/back_rule.gd").claim(self, close)
	pt.changed.connect(_fill_tabs)
	show_girl(key)
	_place()

func show_girl(who: String) -> void:
	key = who
	var seat = pt.seats[key]
	TableNet.acting = seat
	if is_instance_valid(_sheet):
		_body.remove_child(_sheet)
		_sheet.queue_free()
	_sheet = load("res://ui/sheet.gd").new().setup(seat.ch, null)
	_sheet.table_button = false
	_sheet.back_requested.connect(close)
	_sheet.play_changed.connect(func(): _seen = _now())
	_body.add_child(_sheet)
	_seen = _now()
	_fill_tabs()

func _now() -> int:
	var c: Dictionary = pt.seats[key].ch
	return hash([c.get("state"), c.get("resources"), c.get("spellSlots"), c.get("items")])

func _fill_tabs() -> void:
	if not is_inside_tree() or not is_instance_valid(pt) or not pt.seats.has(key):
		return
	var up: String = pt.up()
	var shows := [key, up, pt.auto.get(key, true)]
	if _tabs.has_meta("shows") and _tabs.get_meta("shows") == shows:
		return
	_tabs.set_meta("shows", shows)
	for c in _tabs.get_children():
		_tabs.remove_child(c)
		c.queue_free()
	for g in PT.GIRLS:
		var k := str(g.key)
		var on := k == key
		var p := K.P({"fill": t.accent if on else Color(t.text2, 0.1), "radius": 10, "border": t.accent if k == up else Color(t.accent, 0.3), "bw": 1.5 if k == up else 1.0},
			K.L(str(g.name), t.fb, 12.5, t.bg.fill2 if on else t.text, HORIZONTAL_ALIGNMENT_CENTER), [6, 6, 6, 6])
		p.name = "Tab_" + k
		p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		K.on_tap(p, func(): show_girl(k))
		p.mouse_filter = Control.MOUSE_FILTER_STOP
		_tabs.add_child(p)
	if up == key and not pt.auto.get(key, true):
		var e := K.P({"fill": Color(t.accent, 0.2), "radius": 10, "border": t.accent, "bw": 1.0}, K.L("End turn", t.fb, 12.5, t.text), [8, 6, 8, 6])
		e.name = "EndTurn"
		K.on_tap(e, func(): pt.act(key, "end"))
		e.mouse_filter = Control.MOUSE_FILTER_STOP
		_tabs.add_child(e)
	var x := K.P({"fill": Color(t.text2, 0.1), "radius": 10}, K.center_v(K.icon("close", t.text, 14)), [9, 7, 9, 7])
	x.name = "Close"
	K.on_tap(x, close)
	x.mouse_filter = Control.MOUSE_FILTER_STOP
	_tabs.add_child(x)

# Down the right of what's free (the turn order's column stays in sight), the map beside it; a screen too
# narrow for both: over all of it.
func _place() -> void:
	var all := full(mv)
	if all != (get_parent() != mv):
		var k := key  # turned, or the window: there again the other way
		remove_from_group("cc_girls_sheet")
		close()
		open(mv, pt, k)
		return
	var span: Vector2 = mv.free_span(Vector2(mv.size.y - 100 * K.S, mv.size.y))
	var top: float = mv._dock_top()
	var w := W * K.S
	if all:
		var vs := get_viewport_rect().size
		_panel.position = Vector2(2, 2) * K.S + Vector2(0, K.top_bar)  # (her tabs and Close under the "Update needed" bar)
		_panel.size = vs - Vector2(4, 4) * K.S - Vector2(0, K.top_bar)
	else:
		_panel.position = Vector2(span.y - w - 8 * K.S, top)
		_panel.size = Vector2(w, mv.size.y - top - 8 * K.S)
		mv.avoid = Rect2(_panel.position, _panel.size)
	_laid = [mv.size, mv.rail_rect(), mv.column_rect(), top, K.top_bar]

func _process(dt: float) -> void:
	if is_queued_for_deletion():
		return
	if not is_instance_valid(pt) or pt.is_queued_for_deletion() or not pt.seats.has(key) or not is_instance_valid(mv) or not mv.is_visible_in_tree():
		close()
		return
	if [mv.size, mv.rail_rect(), mv.column_rect(), mv._dock_top(), K.top_bar] != _laid:
		_place()
	_tick -= dt
	if _tick > 0.0:
		return
	_tick = 0.3
	if _now() != _seen and is_instance_valid(_sheet):
		_seen = _now()  # a hit, a heal, a slot her card spent
		_sheet.rebuild()

func close() -> void:
	queue_free()

func _exit_tree() -> void:
	var next = get_tree().get_first_node_in_group("cc_girls_sheet") if get_tree() != null else null
	if next != null and next != self:
		return  # opened again the other way (_place)
	TableNet.acting = null
	if mv != null and is_instance_valid(mv):
		mv.avoid = Rect2()
