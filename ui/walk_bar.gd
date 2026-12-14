# Turns outside a fight (core/table_net.gd walk; the user as a DM, 2026-12-13: "players can always only
# move on their turn, even in free play"; their pick: "a combo of A and C. the players take turns, and
# the dm is allowed to move without needing to take their speed or movement in to account"): who's
# taking turns, whose move it is, and Done. On the map (ui/map_view.gd) it floats at the bottom, over
# the turn strip; on the upright phone's Map screen (ui/table_map.gd) it's a line under the top. The
# DM taps a name to give them the move, and Next passes it on.
extends Control

const K := preload("res://ui/kit.gd")
const TableNet := preload("res://core/table_net.gd")

var mv
var _panel: Control

# The map's bar, made again (or taken away: Turns off, or this player in the fight).
static func put(map) -> void:
	for c in map.get_children():
		if c.has_meta("cc_walk"):
			c.queue_free()
	var net = TableNet.running(map.get_tree()) if map.is_inside_tree() else null
	if not shows(net) or not map._table_map(map.current()):
		return
	var w = load("res://ui/walk_bar.gd").new()
	w.set_meta("cc_walk", true)
	w.name = "WalkBar"
	w.mv = map
	map.add_child(w)
	w._build()

# Whether this device sees it: Turns on, and the DM, or a player taking turns.
static func shows(net) -> bool:
	if net == null or net.role == "" or not net.walk_on():
		return false
	return net.is_dm() or net.device_id() in net.walk_order()

# The line itself: the names (the one moving in gold), "Your move" or whose, Done or Next.
static func row(net, t: Dictionary, narrow := false) -> Control:
	var dm: bool = net.is_dm()
	var me: String = net.device_id()
	var now: String = net.walk_mover()
	var names := HFlowContainer.new()
	names.add_theme_constant_override("h_separation", int(6 * K.S))
	names.add_theme_constant_override("v_separation", int(4 * K.S))
	for d in net.walk_order():
		var on: bool = d == now
		var c := K.P({"fill": t.accent if on else Color(0, 0, 0, 0), "radius": 12, "border": t.accent if on else Color(t.text2, 0.5), "bw": 1.0},
			K.L(net.walk_name(d), t.fb, 12, t.bg.fill2 if on else t.text2), [9, 2, 9, 2])
		c.name = "Walk_" + d.left(12)
		if dm and not on:
			c.mouse_filter = Control.MOUSE_FILTER_STOP
			c.tooltip_text = "Give %s the move" % net.walk_name(d)
			K.on_tap(c, func(): net.walk_op("give", d))
		names.add_child(c)
	var said := "Nobody to take turns" if now == "" else ("Your move" if now == me else "%s's move" % net.walk_name(now))
	var sub := "Tap Done when you're there." if now == me else ("Tap a name to give them the move." if dm else "Moves wait for your turn.")
	var words := K.VB(1, [K.L(said, t.fh, 16, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"clip": true})])
	if not narrow:
		words.add_child(K.L(sub, t.fb, 12, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	var out := K.HB(10, [K.expand(K.VB(4, [words, names]))])
	if now != "" and (now == me or dm):
		var b := K.P({"fill": t.accent, "radius": 10}, K.L("Done" if now == me else "Next", t.fb, 14, t.bg.fill2, HORIZONTAL_ALIGNMENT_CENTER), [14, 6, 14, 6])
		b.name = "WalkDone"
		b.mouse_filter = Control.MOUSE_FILTER_STOP
		b.tooltip_text = "Done moving: the next one's move" if now == me else "The next one's move"
		K.on_tap(b, func(): net.walk_op("done"))
		out.add_child(K.center_v(b))
	return out

func _build() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var net = TableNet.running(get_tree())
	var t: Dictionary = mv.t
	var narrow: bool = mv.size.y < 560 * K.S
	_panel = K.P({"fill": Color(t.sheet.fill, 0.96), "radius": 14, "border": t.accent, "bw": 1.5, "shadow": true}, row(net, t, narrow), [12, 6, 12, 6])
	_panel.name = "WalkPanel"
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_panel)
	_place()

# At the bottom of the map, over the turn strip and the tracker, clear of a floating sheet.
func _place() -> void:
	if not is_instance_valid(_panel) or not is_instance_valid(mv):
		return
	var left := 0.0
	var right: float = mv.size.x
	var av: Rect2 = mv.avoid
	if av.size.x > 0:
		if av.position.x > mv.size.x / 2.0:
			right = minf(right, av.position.x)
		else:
			left = maxf(left, av.end.x)
	var w := minf(right - left - 24 * K.S, 520.0 * K.S)
	_panel.custom_minimum_size.x = w
	_panel.reset_size()
	_panel.position = Vector2(left + (right - left - w) / 2.0, _bottom() - _panel.get_combined_minimum_size().y)

func _bottom() -> float:
	var bottom: float = mv.size.y - 12 * K.S
	for tu in get_tree().get_nodes_in_group("cc_turn_ui"):
		if tu.has_method("covered_top") and tu.is_visible_in_tree():
			bottom = minf(bottom, tu.covered_top(mv.get_global_rect()) - mv.global_position.y - 8 * K.S)
	return bottom

var _was := []
func _process(_d: float) -> void:
	if not is_instance_valid(mv) or not is_instance_valid(_panel):
		return
	var now := [mv.size, mv.avoid, _panel.get_combined_minimum_size(), _bottom()]
	if now != _was:
		_was = now
		_place()
