# The DM's wizard (the user's design, 2026-12-08, from mockups/shots/app/dm-wizard-options.jpg:
# B, with C's floating face): Ask in the DM map's top bar turns the wizard on: its chat opens as a
# drawer from the right edge, where History opens, and its hat floats on the map. A tap on the hat
# opens or closes the chat (easier on a tablet than reaching for the bar); a long press on it, or
# Ask in the bar again, puts the wizard away. On the DM screen, "Ask the wizard" opens the same chat
# on a page of its own. The chat is ui/ask_chat.gd; the DM's tools are in core/agent_tools.gd.
# Lies over the DM screen (ui/dm_home.gd), beside the map rather than in it, so the map's redraws
# leave it be.
extends Control

const K := preload("res://ui/kit.gd")
const U := preload("res://core/util.gd")
const AskChat := preload("res://ui/ask_chat.gd")
const AgentDesk := preload("res://core/agent_desk.gd")
const AgentLink := preload("res://core/agent_link.gd")
const DmTools := preload("res://core/dm_tools.gd")
const DmDo := preload("res://core/dm_do.gd")
const MP := preload("res://core/map_photo.gd")

const HAT := 58.0  # the hat's size (units)
const HINT := "Ask about a monster, a rule, the party or the fight. The wizard reads the map, the turn order and the players' sheets, and rolls dice only you see. Tell it what to do, like \"four goblins by the door, then start the fight\", and it shows you a plan to tick."

var home: Control  # ui/dm_home.gd: its profile, theme and saving
var mv: Control  # the DM's map (ui/map_view.gd), or null: the DM screen's page
var t: Dictionary
var dm: Dictionary
var chat: Control
var _card: Control
var _hat: Control
var _badge: Control
var _unread := false
var _kb_was := -1.0
var _kb_fake := -1.0  # tests: a pretend keyboard height

func setup(h: Control, map_view: Control = null) -> Control:
	home = h
	mv = map_view
	t = h.t
	dm = h.dm
	return self

func _ready() -> void:
	name = "DmAsk"
	K.full(self)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	desk().changed.connect(_desk_changed)
	if mv == null:
		_page()
		return
	DmDo.set_map(mv)  # what the wizard does, it does here (core/dm_do.gd)
	mv.ghost_list = _ghosts  # methods, not lambdas: is_valid() is false once this is gone, and the map may stay
	mv.ask_switch = _asks
	mv.on_ask = toggle_on
	mv.ask_bar = bar_face
	mv.ask_tap = toggle_chat
	mv.on_history = close_chat
	mv.ask_on = is_on()
	mv._rebuild_bar()
	if is_on():
		_show_hat()
	resized.connect(_place)

func desk() -> RefCounted:
	return AgentDesk.for_character(dm)

func _ghosts() -> Array:
	return DmDo.ghosts(desk())

# "Wizard asks before doing" in the map's •••: is it on; (true / false) sets it.
func _asks(on = null) -> bool:
	if on != null:
		DmDo.set_asks(dm, on)
		home._save()
	return DmDo.asks(dm)

func is_on() -> bool:
	return bool(U.dg(dm, "display").get("ask_hat", false))

func _set_on(on: bool) -> void:
	if not (dm.get("display") is Dictionary):
		dm["display"] = {}
	dm.display["ask_hat"] = on
	home._save()
	if is_instance_valid(mv):
		mv.ask_on = on
		mv._rebuild_bar()

# Ask in the bar: the wizard on (chat open, hat on the map), or put away (both go).
func toggle_on() -> void:
	if is_on():
		put_away()
	else:
		_set_on(true)
		_show_hat()
		open_chat()

func put_away() -> void:
	_set_on(false)
	close_chat()
	if is_instance_valid(_hat):
		_hat.queue_free()
	_hat = null

func is_open() -> bool:
	return is_instance_valid(_card) and not _card.is_queued_for_deletion()

func toggle_chat() -> void:
	if is_open():
		close_chat()
	else:
		open_chat()

# ---------- the drawer ----------

func open_chat() -> void:
	if is_open():
		return
	# History and Ask open from the same edge: one at a time.
	if is_instance_valid(mv) and mv.get_node_or_null("CombatLog") != null:
		load("res://ui/combat_log.gd").toggle(mv)
		mv._rebuild_bar()
	if is_instance_valid(mv) and mv.get_node_or_null("NotesLog") != null:
		load("res://ui/notes_log.gd").toggle(mv)  # the DM's notes too: one drawer at a time
		mv._rebuild_bar()
	if is_instance_valid(mv) and mv.get_node_or_null("RewardsLog") != null:
		load("res://ui/rewards_log.gd").toggle(mv)  # and the rewards
		mv._rebuild_bar()
	if is_instance_valid(mv) and mv.get_node_or_null("LootPage") != null:
		load("res://ui/loot_page.gd").toggle(mv)  # and the loot tables
		mv._rebuild_bar()
	if is_instance_valid(mv) and mv.get_node_or_null("DisplayPage") != null:
		load("res://ui/display_page.gd").toggle(mv)  # and the table display
		mv._rebuild_bar()
	if is_instance_valid(mv) and mv.get_node_or_null("NpcPage") != null:
		load("res://ui/npc_page.gd").toggle(mv)  # and the NPCs
		mv._rebuild_bar()
	_unread = false
	_badge_show()
	chat = _new_chat()
	var inner: Control = chat
	if is_instance_valid(mv):
		# Said at the chat's foot (the UI audit's odd controls, 2026-12-20): only a tooltip told of
		# the hold, and a tablet shows none. The hold stays too.
		var away := K.P({"fill": Color(0, 0, 0, 0), "radius": 12, "border": Color(t.accent, 0.6), "bw": 1.2},
			K.L("Put the wizard away", t.fb, 13, t.accent, HORIZONTAL_ALIGNMENT_CENTER), [12, 4, 12, 4])
		away.name = "PutAway"
		away.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		away.mouse_filter = Control.MOUSE_FILTER_STOP
		away.tooltip_text = "Its hat and its chat go; Ask brings it back"
		K.on_tap(away, put_away)
		inner = K.VB(8, [chat, away])
	_card = K.P(t.sheet, inner, [16, 12, 16, 14])
	_card.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_card)
	_place()
	_see_ghosts.call_deferred()

# A waiting plan's new monsters, brought out from under the chat.
func _see_ghosts() -> void:
	if is_instance_valid(mv) and mv.is_inside_tree():
		mv.bring_in(_ghosts(), _card.get_global_rect() if is_open() else Rect2())

# And the monsters it just put down (with the DM's switch off there were no ghosts first).
func _see_new(p: Dictionary) -> void:
	if not is_instance_valid(mv) or not mv.is_inside_tree():
		return
	var ids := []
	for i in p.steps.size():
		if p.on[i]:
			ids.append_array((p.steps[i].get("toks", []) as Array).map(func(tk): return str(tk.get("id", ""))))
	mv.bring_in(mv._tokens().filter(func(tk): return str(tk.get("id", "")) != "" and str(tk.id) in ids), _card.get_global_rect() if is_open() else Rect2())

func close_chat() -> void:
	if is_open():
		_card.queue_free()
	_card = null
	chat = null

func _new_chat() -> Control:
	var c: Control = AskChat.new().setup(dm, t, self)
	c.hint = HINT
	c.placeholder = "Ask about a monster, a rule, the party…"
	c.free_outro = "Then ask about a monster, a rule or the fight, right here."
	return c

func _drawer_w() -> float:
	var w := size.x - 16 * K.S if size.x < 640 * K.S else minf(400 * K.S, maxf(320 * K.S, size.x * 0.42))
	return minf(w, _right() - _left())

# The drawer's left limit: right of the DM's rail (ui/dm_rail.gd), else the screen's edge.
func _left() -> float:
	var r := _rail()
	return r.end.x + 8 * K.S if r.size.x > 0 else 8 * K.S

# The DM's rail, in this layer's own place (empty when there's none).
func _rail() -> Rect2:
	if not is_instance_valid(mv) or not mv.has_method("rail_rect"):
		return Rect2()
	var r: Rect2 = mv.rail_rect()
	return Rect2(mv.global_position + r.position - global_position, r.size) if r.size.x > 0 else Rect2()

# The drawer's right edge: the screen's, or beside the DM's column when it's down the right (the
# user, 2026-12-09: the chat slides out beside it, not over the card).
func _right() -> float:
	if _col_right():
		return _column().position.x - global_position.x - 8 * K.S
	return size.x - 8 * K.S

func _col_right() -> bool:
	var col := _column()
	return col.size.x > 0 and col.position.x - global_position.x > size.x / 2.0

# The wizard in the bar's Ask button instead of on the map (the user's pick, 2026-12-09: option B of
# mockups/shots/app/dm-wizard-bubble-options.png): while the DM's column is down the right, the hat
# leaves the map; Ask shows its face and dot, a tap opens the chat, a hold puts the wizard away.
# Back on the map when the column goes left or the card pops out.
func in_bar() -> bool:
	return is_on() and _col_right()

var _bar_dot: Control

# Ask's content in the bar (map_view calls it): the face, "Ask", the dot; null when the hat is on the map.
func bar_face() -> Control:
	if not in_bar():
		return null
	var face: Control = AskChat.face_for(dm, t, 20)
	face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bar_dot = K.drawn(Vector2(12, 12), func(c: Control):
		var r := 4.5 * K.S
		c.draw_circle(c.size / 2.0, r + 1.5 * K.S, t.sheet.fill)
		c.draw_circle(c.size / 2.0, r, t.accent if _unread else AskChat.dot_for(desk(), get_tree(), t)))
	_bar_dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var hb := K.HB(6, [K.center_v(face), K.center_v(K.L("Ask", t.fb, 13, t.bg.fill2)), K.center_v(_bar_dot)])
	hb.name = "AskInBar"
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return hb

# Where the drawer's top edge goes: under the map's top bar, and under a turn bar across the top.
func _top() -> float:
	var top := 52.0 * K.S
	if is_instance_valid(mv) and is_instance_valid(mv._bar):
		top = maxf(top, mv._bar.get_global_rect().end.y - global_position.y + 6 * K.S)
	var w := _drawer_w()
	var over := Rect2(global_position + Vector2(_right() - w, 0), Vector2(w, size.y))
	for tu in get_tree().get_nodes_in_group("cc_turn_ui"):
		var low: float = tu.covered_bottom(over)
		if low > -INF:
			top = maxf(top, low - global_position.y + 6 * K.S)
	return top

# The lowest the drawer may reach: above the hat, the keyboard and a strip along the bottom.
func _bottom() -> float:
	var b := size.y - 8 * K.S
	if is_instance_valid(_hat) and _hat.visible and _hat.position.x + _hat.size.x > _right() - _drawer_w() and _hat.position.y > size.y * 0.4:
		b = minf(b, _hat.position.y - 8 * K.S)  # the hat is under the drawer: it stops above it
	b = minf(b, size.y - _kb_h() - 8 * K.S)
	return b

var _bar_was := false

func _place() -> void:
	var bar := in_bar()
	if bar != _bar_was:
		_bar_was = bar
		if is_instance_valid(mv):
			mv._rebuild_bar()
	if is_instance_valid(_hat):
		_hat.visible = not bar
	if is_instance_valid(_hat) and not _drag:
		_hat.position = _hat_at()
	if not is_open():
		return
	var w := _drawer_w()
	_card.custom_minimum_size.x = w
	_card.position = Vector2(_right() - w, _top())
	_card.size = Vector2(w, 0)
	if is_instance_valid(chat):
		chat.fit()

# The chat's host (ui/ask_chat.gd).
func ask_max_h() -> float:
	var top := _top() if mv != null else 30.0 * K.S
	# Less the header, the status and the box: as drawn (an estimate before the first draw).
	var chrome := 240.0
	if is_open() and is_instance_valid(chat) and is_instance_valid(chat.scroll):
		chrome = (_card.get_combined_minimum_size().y - chat.scroll.custom_minimum_size.y) / K.S + 4.0
	return clampf((_bottom() - top) / K.S - chrome, 80.0, 900.0)

func ask_present(content: Control) -> Control:
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.03, 0.05, 0.55)
	K.full(dim)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	var card := K.P(t.sheet, content, [20, 16, 20, 22])
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	var holder := MarginContainer.new()
	holder.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)  # at the top: the keyboard comes up from the bottom
	holder.add_theme_constant_override("margin_left", K.sheet_side(size.x))
	holder.add_theme_constant_override("margin_right", K.sheet_side(size.x))
	holder.add_theme_constant_override("margin_top", int(40 * K.S))
	holder.add_child(card)
	dim.add_child(holder)
	K.on_tap(dim, dim.queue_free)
	load("res://ui/back_rule.gd").claim(dim, dim.queue_free)  # the phone's Back too
	add_child(dim)
	return dim

func ask_close() -> void:
	if mv == null:
		home._home()
	else:
		close_chat()

func ask_applied() -> void:
	home._save()

func ask_display(key: String, val) -> void:
	if not (dm.get("display") is Dictionary):
		dm["display"] = {}
	dm.display[key] = val
	home._save()
	if is_instance_valid(_hat):  # a new picture: the hat too
		var keep := _hat.position
		_hat.queue_free()
		_hat = null
		_show_hat()
		_hat.position = keep

# ---------- the hat ----------

# Where the hat goes: where the DM dragged it (kept as its distance from the right and bottom
# edges, so it stays put through a turn of the tablet), else the bottom right corner; clear of the
# turn strip along the bottom and of History's drawer.
func _hat_at() -> Vector2:
	var s := HAT * K.S
	var gap := Vector2(16, 16)
	var kept = U.dg(dm, "display").get("ask_hat_at")
	if kept is Array and kept.size() == 2:
		gap = Vector2(float(kept[0]), float(kept[1]))
	var at := Vector2(size.x - s - gap.x * K.S, size.y - s - gap.y * K.S)
	at = at.clamp(Vector2(4, 4) * K.S, (size - Vector2(s, s) - Vector2(4, 4) * K.S).max(Vector2.ZERO))
	var area := Rect2(global_position + Vector2(at.x, 0), Vector2(s, size.y))
	for tu in get_tree().get_nodes_in_group("cc_turn_ui"):
		var top: float = tu.covered_top(area)
		if top < INF and at.y + s > top - global_position.y:
			at.y = top - global_position.y - s - 10 * K.S
	# The DM's rail down the left: the hat waits right of it (it would cover the rail's buttons). First,
	# so the column's check below sees where that put it (the column down the left is right of the rail).
	var rail := _rail()
	if rail.size.x > 0 and Rect2(at, Vector2(s, s)).intersects(rail.grow(4 * K.S)):
		at.x = rail.end.x + 12 * K.S
	# The DM's column (ui/dm_dock.gd): the hat waits beside it, off the card: left of it down the
	# right, right of it down the left (left of it there is the rail).
	var col := _column()
	if col.size.x > 0 and at.x + s > col.position.x - global_position.x and at.x < col.end.x - global_position.x:
		if col.position.x - global_position.x > size.x / 2.0:
			at.x = col.position.x - global_position.x - s - 12 * K.S
		else:
			at.x = col.end.x - global_position.x + 12 * K.S
	# History open (its drawer runs down the right edge): the hat waits beside it.
	var log_card := _log_card()
	if log_card != null and at.x + s > log_card.global_position.x - global_position.x:
		at.x = log_card.global_position.x - global_position.x - s - 12 * K.S
	return at

# The DM's column, global (empty when there's none).
func _column() -> Rect2:
	if not is_instance_valid(mv) or not mv.has_method("column_rect"):
		return Rect2()
	var c: Rect2 = mv.column_rect()
	return Rect2(mv.global_position + c.position, c.size) if c.size.x > 0 else Rect2()

func _log_card() -> Control:
	var lg: Node = mv.get_node_or_null("CombatLog") if is_instance_valid(mv) else null
	if lg == null and is_instance_valid(mv):
		lg = mv.get_node_or_null("NotesLog")  # the DM's notes open on the same edge
	if lg == null and is_instance_valid(mv):
		lg = mv.get_node_or_null("RewardsLog")  # and the rewards
	if lg == null and is_instance_valid(mv):
		lg = mv.get_node_or_null("DisplayPage")  # and the table display
	if lg == null or lg.is_queued_for_deletion() or lg.get_child_count() == 0:
		return null
	return lg.get_child(0) as Control

func _show_hat() -> void:
	if is_instance_valid(_hat):
		return
	var face: Control = AskChat.face_for(dm, t, HAT - 8)
	face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ring := K.P({"fill": t.sheet.fill, "radius": HAT / 2, "border": Color(t.accent, 0.85), "bw": 2.0, "shadow": true, "shadow_a": 0.55, "shadow_size": 10}, K.center(face), [2, 2, 2, 2])
	ring.custom_minimum_size = Vector2(HAT, HAT) * K.S
	ring.size = ring.custom_minimum_size
	ring.mouse_filter = Control.MOUSE_FILTER_STOP
	ring.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	ring.tooltip_text = "Tap: the wizard's chat · hold: put the wizard away"
	# The agent's dot (green, amber while connecting, red when it couldn't), and a gold one when an
	# answer came while the chat was shut.
	var dot := K.drawn(Vector2(HAT, HAT), func(c: Control):
		var r := 6.0 * K.S
		var at := Vector2(c.size.x - r - 2 * K.S, r + 2 * K.S)
		c.draw_circle(at, r + 1.5 * K.S, t.sheet.fill)
		c.draw_circle(at, r, AskChat.dot_for(desk(), get_tree(), t)))
	dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dot.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_badge = K.drawn(Vector2(HAT, HAT), func(c: Control):
		var r := 7.0 * K.S
		var at := Vector2(r + 2 * K.S, r + 2 * K.S)
		c.draw_circle(at, r + 1.5 * K.S, t.sheet.fill)
		c.draw_circle(at, r, t.accent))
	_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_badge.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var stack := Control.new()
	stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stack.custom_minimum_size = ring.custom_minimum_size
	stack.size = ring.custom_minimum_size
	stack.add_child(ring)
	stack.add_child(dot)
	stack.add_child(_badge)
	ring.gui_input.connect(_hat_input.bind(ring))
	_hold = Timer.new()
	_hold.one_shot = true
	_hold.wait_time = 0.5
	_hold.timeout.connect(put_away)
	ring.add_child(_hold)
	_hat = stack
	add_child(_hat)
	_hat.position = _hat_at()
	_hat.visible = not in_bar()
	_badge_show()

# The hat under a finger: a tap opens or shuts the chat, a drag moves it (kept), a long press (or a
# right click) puts the wizard away.
var _hold: Timer
var _down := Vector2.INF
var _drag := false
var _grab := Vector2.ZERO

func _hat_input(ev: InputEvent, ring: Control) -> void:
	if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_RIGHT and ev.pressed:
		ring.accept_event()
		put_away()
	elif ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT:
		ring.accept_event()
		if ev.pressed:
			_down = ev.global_position
			_drag = false
			_grab = ev.global_position - _hat.global_position
			_hold.start()
			return
		_hold.stop()
		if _drag:
			_drag = false
			var s := HAT * K.S
			if not (dm.get("display") is Dictionary):
				dm["display"] = {}
			dm.display["ask_hat_at"] = [snappedf((size.x - s - _hat.position.x) / K.S, 1.0), snappedf((size.y - s - _hat.position.y) / K.S, 1.0)]
			home._save()
			_place()
		elif _down != Vector2.INF:
			toggle_chat()
		_down = Vector2.INF
	elif ev is InputEventMouseMotion and _down != Vector2.INF:
		ring.accept_event()
		if not _drag and ev.global_position.distance_to(_down) >= 12 * K.S:
			_drag = true
			_hold.stop()
		if _drag:
			var s := HAT * K.S
			_hat.position = (ev.global_position - global_position - _grab).clamp(Vector2.ZERO, (size - Vector2(s, s)).max(Vector2.ZERO))

func _badge_show() -> void:
	if is_instance_valid(_badge):
		_badge.visible = _unread
	if is_instance_valid(_hat):
		for c in _hat.get_children():
			if c is Control:
				c.queue_redraw()
	if is_instance_valid(_bar_dot):
		_bar_dot.queue_redraw()

# An answer finished while the chat was shut: the gold dot on the hat.
# A plan waiting for the DM too; and one just done says so on the map, with its Undo.
var _said_plan := ""
var _seen_plan := ""  # the waiting one whose ghosts were brought into view

func _desk_changed() -> void:
	var d = desk()
	if is_instance_valid(mv):
		mv._canvas.queue_redraw()  # the plan's ghosts come, move and go
		mv.mark_3d_dirty()
		var waits := str(d.pending()[-1]) if d.pending().size() else ""
		if waits != _seen_plan:
			_seen_plan = waits
			if waits != "":
				_see_ghosts.call_deferred()
		if d.last_plan != "" and d.last_plan != _said_plan:
			var done: Dictionary = d.proposals[d.last_plan]
			# Once the fight's list has come and moved the map itself (map_view _follow_column).
			get_tree().create_timer(0.35).timeout.connect(func():
				if is_instance_valid(self):
					_see_new(done))
		if d.last_plan != "" and d.last_plan != _said_plan and not is_open():  # in the open chat, its card says it
			var id: String = d.last_plan
			var p: Dictionary = d.proposals[id]
			var undo := (func():
				var why: String = desk().undo_plan(id)
				if why != "":
					mv.map_note(why, Callable(), 4.0)) if (p.undo as Array).size() else Callable()
			mv.map_note("%s: done" % str(p.title), undo, 8.0)
		_said_plan = d.last_plan
	if not is_open() and d.pending().size():
		_unread = true
	if not is_open() and not d.busy and d.messages.size() and str(d.messages[-1].get("who", "")) == "agent":
		_unread = true
	_badge_show()

# ---------- the DM screen's page ----------

func _page() -> void:
	var m := MarginContainer.new()
	K.full(m)
	for side in ["left", "right"]:
		m.add_theme_constant_override("margin_" + side, int(K.sheet_side(size.x) if size.x > 0 else 12 * K.S))
	m.add_theme_constant_override("margin_top", int(30 * K.S))
	m.add_theme_constant_override("margin_bottom", int(12 * K.S))
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(m)
	chat = _new_chat()
	chat.fill = true
	_card = K.P(t.sheet, chat, [16, 12, 16, 14])
	_card.mouse_filter = Control.MOUSE_FILTER_STOP
	_card.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	m.add_child(_card)

# ---------- the keyboard ----------

var _log_was := false
var _col_was := Rect2()
var _rail_was := Rect2()

func _process(_d: float) -> void:
	var kb := _kb_h()
	if kb != _kb_was:
		_kb_was = kb
		if is_instance_valid(chat):
			chat.fit()
	# The drawer as tall as its chat: it grows by itself, but shrinks (the keyboard came up) only when told.
	if is_open() and mv != null and _card.size.y > _card.get_combined_minimum_size().y + 0.5:
		_card.size = Vector2(_card.size.x, 0)
	if is_instance_valid(mv):
		var f := MP.map_file(mv.current())
		if f != DmTools.map_file:
			DmTools.map_file = f  # the table tool reads this map off a table
	var log_now := _log_card() != null
	var col_now := _column()
	var rail_now := _rail()  # the rail grows (Prep to Play), comes or goes: the hat and the drawer clear of it
	if log_now != _log_was or col_now != _col_was or rail_now != _rail_was:
		_log_was = log_now
		_col_was = col_now
		_rail_was = rail_now
		_place()

# The on-screen keyboard's height in this view's pixels (0 when it's down).
func _kb_h() -> float:
	if _kb_fake >= 0.0:
		return _kb_fake
	return K.keyboard(self)
