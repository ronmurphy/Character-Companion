# The DM's walls and doors (core/walls.gd; the user's pick, 2026-12-10: mockups/shots/app/
# dm-tools.jpg 1): a drawer beside the map, like Notes and History. While it's open, a tap on the
# map snaps to the nearest grid corner: Wall draws corner after corner (the same corner again ends
# the run); Door and Window draw one piece, or turn a wall tapped in its middle into one; Erase
# takes the one tapped. A drag still moves the map. Saved with the map and sent to every screen.
extends Control

const K := preload("res://ui/kit.gd")
const Walls := preload("res://core/walls.gd")
const NONE := Vector2i(-99999, -99999)
const TOOLS := [["wall", "Wall"], ["door", "Door"], ["window", "Window"], ["erase", "Erase"]]

var mv
var tool := "wall"
var run_from := NONE  # the corner the next piece starts from
var hover := Vector2(-1, -1)  # the pointer on the map (a mouse), for the line to it
var _undo := []  # the list before each change
var _inner: VBoxContainer

static func toggle(map_view) -> void:
	var have = map_view.get_node_or_null("WallsPanel")
	if have != null:
		have.name = "WallsPanelClosing"
		have.queue_free()
		map_view.walls_edit = null
		map_view._canvas.queue_redraw()
		return
	if map_view.get_node_or_null("NotesLog") != null:
		load("res://ui/notes_log.gd").toggle(map_view)  # one drawer at a time
	if map_view.get_node_or_null("RewardsLog") != null:
		load("res://ui/rewards_log.gd").toggle(map_view)
	if map_view.get_node_or_null("CombatLog") != null:
		load("res://ui/combat_log.gd").toggle(map_view)
	var p: Control = load("res://ui/walls_panel.gd").new()
	p.name = "WallsPanel"
	p.mv = map_view
	map_view.walls_edit = p
	map_view.add_child(p)
	p._build()

func _build() -> void:
	K.full(self)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var t: Dictionary = mv.t
	var w := minf(340 * K.S, maxf(260 * K.S, mv.size.x * 0.4))
	var top := 52.0 * K.S
	_inner = K.VB(8)
	_inner.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var card := K.P(t.sheet, _inner, [14, 10, 12, 12])
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(card)
	var place := func():
		if not is_instance_valid(card):
			return
		var col: Rect2 = mv.column_rect() if mv.has_method("column_rect") else Rect2()
		var right: float = col.position.x - 8 * K.S if col.size.x > 0 and col.position.x > mv.size.x / 2.0 else mv.size.x
		card.position = Vector2(right - w, top)
		card.size = Vector2(w, 0)
	place.call()
	mv.resized.connect(place)
	tree_exiting.connect(func():
		if mv.resized.is_connected(place):
			mv.resized.disconnect(place))
	fill()

func fill() -> void:
	if not is_instance_valid(_inner):
		return
	var t: Dictionary = mv.t
	for c in _inner.get_children():
		c.queue_free()
	var close := K.L("✕", t.fb, 16, t.text2)
	K.on_tap(close, func():
		toggle(mv)
		mv._rebuild_bar())
	close.mouse_filter = Control.MOUSE_FILTER_STOP
	_inner.add_child(K.HB(8, [K.expand(K.L("Walls & doors", t.fh, 19, t.accent)), close]))
	var row := HFlowContainer.new()
	row.add_theme_constant_override("h_separation", int(6 * K.S))
	row.add_theme_constant_override("v_separation", int(6 * K.S))
	for x in TOOLS:
		var on: bool = tool == x[0]
		var chip: Control = mv._chip(K.L(x[1], t.fb, 13, t.bg.fill2 if on else t.text), pick.bind(str(x[0])), on)
		chip.name = "Tool" + str(x[1])
		row.add_child(chip)
	var und: Control = mv._chip(K.L("Undo", t.fb, 13, t.text if _undo.size() else t.text2), undo)
	und.name = "WallsUndo"
	row.add_child(und)
	if run_from != NONE:
		var end: Control = mv._chip(K.L("End the wall", t.fb, 13, t.text), end_run)
		end.name = "EndRun"
		row.add_child(end)
	_inner.add_child(row)
	_inner.add_child(K.L("THIS MAP", t.fb, 11, t.text2))
	_inner.add_child(K.L(Walls.summary(_list()), t.fb, 14, t.text))
	var how := {
		"wall": "Tap corner after corner along the picture's walls; the same corner again ends the wall. Drag to move the map.",
		"door": "Tap a wall in its middle to make it a door, or two corners for a new one. Out of this panel, tap a door's knob to open or close it.",
		"window": "Tap a wall in its middle to make it a window, or two corners for a new one. A window stops a walk.",
		"erase": "Tap a wall, door or window to take it away.",
	}
	_inner.add_child(K.L(str(how.get(tool, "")), t.fb, 12, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	_inner.add_child(K.L("Only you see them. A wall or a closed door stops a walk: the players' blue squares and the monsters' paths go round.", t.fb, 12, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))

func pick(which: String) -> void:
	tool = which
	run_from = NONE
	fill()
	mv._canvas.queue_redraw()

func end_run() -> void:
	run_from = NONE
	fill()
	mv._canvas.queue_redraw()

func undo() -> void:
	if _undo.is_empty():
		return
	mv.current()["walls"] = _undo.pop_back()
	run_from = NONE
	_saved()

func _list() -> Array:
	var rec: Dictionary = mv.current()
	if not (rec.get("walls") is Array):
		rec["walls"] = []
	return rec.walls

func _push() -> void:
	_undo.append(_list().duplicate(true))
	if _undo.size() > 60:
		_undo.pop_front()

func _saved() -> void:
	mv.walls_saved()
	fill()

# A tap on the map (a screen point; not a drag).
func tap(p: Vector2) -> void:
	var sq: Vector2 = mv.squares_at(p)
	var walls := _list()
	var cn := Walls.corner(sq)
	if tool == "erase":
		var i := Walls.at_point(walls, sq)
		if i >= 0:
			_push()
			walls.remove_at(i)
			_saved()
		return
	# Door or window: a wall tapped in its middle (away from its corners) becomes one, or back.
	if tool != "wall" and run_from == NONE and sq.distance_to(Vector2(cn)) > 0.3:
		var j := Walls.at_point(walls, sq, 0.25)
		if j >= 0:
			_push()
			walls[j].k = "wall" if str(walls[j].k) == tool else tool
			walls[j].open = false
			_saved()
			return
	if run_from == NONE:
		run_from = cn
	elif cn == run_from:
		run_from = NONE  # the same corner again: the wall ends
	else:
		_push()
		walls.append(Walls.make(run_from, cn, tool))
		run_from = cn if tool == "wall" else NONE  # a door or a window is one piece
		_saved()
		return
	fill()
	mv._canvas.queue_redraw()
