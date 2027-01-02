# Drawing a wall spell's wall (core/spell_walls.gd) on a still picture of the table's map, the same on every screen: tap
# where it starts, then where it ends; one of panels or of wind goes on from there. Or a ring, where the spell makes one.
# A Wall of Fire's hot side is away from its caster, till they say the other.
#   var r := await WallPlace.ask(tree, theme, ch, "Wall of Fire", 120, my token)  # {wall: [Vector2i, …], hot: the same}, {cancel}, {skip}: no map here
extends Control

signal done(r: Dictionary)

const K := preload("res://ui/kit.gd")
const Area := preload("res://core/area.gd")
const Lying := preload("res://core/lying.gd")
const MapStill := preload("res://ui/map_still.gd")
const SpellWalls := preload("res://core/spell_walls.gd")
const SrdSpells := preload("res://core/srd_spells.gd")

var t: Dictionary
var spell := ""
var its := {}
var reach := 0  # the spell's range, feet; 0: any
var from := {}  # its caster's token, {}: nobody's
var ring := false
var corners := []  # Vector2i: the squares tapped
var mid = null  # a ring's middle, a crossing
var turned := false  # the hot side is the other one
var _pic: Control
var _said: Label
var _go: Control
var _ways: Control
var _over := false
var _quit_back := true

static func ask(tree: SceneTree, theme: Dictionary, ch: Dictionary, spell_: String, range_ft: int, caster: Dictionary) -> Dictionary:
	var net = load("res://core/table_net.gd").running(tree)
	if net == null or not net.map_here() or SpellWalls.kind(spell_).is_empty():
		return {"skip": true}
	var p = load("res://ui/wall_place.gd").new()
	p._pic = MapStill.make(net, ch, theme)
	if p._pic == null:
		p.free()
		return {"skip": true}
	p.t = theme
	p.spell = spell_
	p.its = SpellWalls.kind(spell_)
	p.reach = range_ft
	p.from = caster
	tree.root.add_child(p)
	return await p.done

func _enter_tree() -> void:
	add_to_group("cc_modal")
	_quit_back = get_tree().quit_on_go_back
	get_tree().quit_on_go_back = false

func _exit_tree() -> void:
	get_tree().quit_on_go_back = _quit_back
	if not _over:
		_over = true
		done.emit({"cancel": true})

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and load("res://ui/back_rule.gd").once(self):
		_finish({"cancel": true})

func _unhandled_key_input(ev: InputEvent) -> void:
	if ev.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_finish({"cancel": true})

func _finish(r: Dictionary) -> void:
	if not _over:
		_over = true
		done.emit(r)
		queue_free()

func _ready() -> void:
	name = "WallPlace"
	K.full(self)
	mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(K.background(t))
	var m := MarginContainer.new()
	K.full(m)
	for s in ["left", "right", "bottom"]:
		m.add_theme_constant_override("margin_" + s, int(12 * K.S))
	m.add_theme_constant_override("margin_top", int((30 if get_viewport_rect().size.y > get_viewport_rect().size.x else 10) * K.S + K.top_bar))
	add_child(m)
	_pic.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_pic.lit_col = Lying.SPELLS[SrdSpells.called(spell)].ink
	_pic.tapped.connect(func(at: Vector2i, _tk): tap(at, _pic.squares_at(_pic.last_tap)))
	var frame := K.P({"fill": Color(0, 0, 0, 0), "radius": 10, "border": Color(t.text2, 0.4), "bw": 1.5}, _pic, [0, 0, 0, 0])
	frame.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_said = K.L("", t.fb, 13, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})
	_ways = K.flow(8, 8)
	_go = K.HB(8, [])
	m.add_child(K.VB(8, [K.L(spell + " · where does it stand?", t.fh, 19, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}), _said, frame, K.HB(8, [K.expand(_ways), K.center_v(_go)])]))
	_show()

func _feet() -> int:
	return _pic.sq_feet

# at: the square; p: the very point, in squares.
func tap(at: Vector2i, p: Vector2) -> void:
	if ring:
		mid = p.round()
	else:
		var way := SpellWalls.path(corners, int(its.ft) / _feet())
		if corners.size() >= (99 if its.has("bend") else 2) or int(way.used) >= int(its.ft) / _feet():
			corners = []  # all of it stands: this tap starts it again
		if corners.is_empty() or corners[-1] != at:
			corners.append(at)
	_show()

func squares() -> Array:
	if ring:
		return SpellWalls.ring(mid, int(its.ring), _feet()) if mid != null else []
	return SpellWalls.path(corners, int(its.ft) / _feet()).sqs

# The squares its hot side burns (a Wall of Fire), [] for the others.
func hot(sqs: Array) -> Array:
	if not its.has("hot") or sqs.is_empty():
		return []
	var a: Vector2i = sqs[0]
	var b: Vector2i = sqs[-1]
	var far := true  # the outside of a ring, one side of a line
	if from.has("c"):
		var me := Vector2i(int(from.c), int(from.r))
		if ring:
			far = (Vector2(me) + Vector2.ONE * 0.5).distance_to(mid) * _feet() < int(its.ring) * 0.5  # (in it: it burns outward)
		else:
			far = (Vector2(b - a) if a != b else Vector2.DOWN).cross(Vector2(me - a)) >= 0.0
	elif ring:
		far = false
	return SpellWalls.hot_of(sqs, a, b, mid if ring else null, far != turned, spell, _feet())

# How far its nearest square is from who casts it, in feet.
func _far(sqs: Array) -> int:
	if from.is_empty() or not from.has("c") or sqs.is_empty():
		return 0
	return sqs.map(func(q): return maxi(absi(q.x - int(from.c)), absi(q.y - int(from.r)))).min() * _feet()

func _show() -> void:
	var sqs := squares()
	var lit := {}
	for q in sqs:
		lit[q] = true
	_pic.lit = lit
	var heat := hot(sqs)
	_pic.lit2 = heat
	_pic.queue_redraw()
	var far := reach > 0 and _far(sqs) > reach
	var used := int(SpellWalls.path(corners, int(its.ft) / _feet()).used) * _feet()
	if far:
		_said.text = "Out of range: %d ft away (%d ft)." % [_far(sqs), reach]
	elif ring:
		_said.text = "Tap the middle of the ring: %d ft across." % int(its.ring) if sqs.is_empty() else "A ring %d ft across. Tap elsewhere to move it." % int(its.ring)
	elif corners.is_empty():
		_said.text = "Tap where it starts: up to %d ft long." % int(its.ft)
	elif corners.size() == 1:
		_said.text = "Now tap where it ends."
	else:
		_said.text = "%d of %d ft. %s" % [used, int(its.ft), "Tap to go on from its end." if its.has("bend") and used < int(its.ft) else "A tap starts it again."]
	_said.label_settings.font_color = t.danger if far else t.text2
	for c in _ways.get_children() + _go.get_children():
		c.queue_free()
	if int(its.ring) > 0:
		for w in [["A line", false], ["A ring", true]]:
			_ways.add_child(_btn(w[0], ring == w[1], func():
				ring = w[1]
				_show(), "Wall" + ("Ring" if w[1] else "Line")))
	if heat.size():
		_said.text += " It burns the shaded side: 10 ft."
		_ways.add_child(_btn("Burn the other side", false, func():
			turned = not turned
			_show(), "WallSide"))
	if corners.size() and not ring:
		_ways.add_child(_btn("Start again", false, func():
			corners = []
			_show(), "WallAgain"))
	_go.add_child(_btn("Cancel", false, _finish.bind({"cancel": true}), "WallCancel"))
	var ok := sqs.size() > 0 and not far
	var b := _btn("Put it here", ok, func():
		if ok:
			_finish({"wall": sqs, "hot": hot(sqs)}), "WallPut")
	b.modulate.a = 1.0 if ok else 0.45
	_go.add_child(b)

func _btn(text: String, main: bool, fn: Callable, nm: String) -> Control:
	var b := K.P({"fill": t.accent if main else Color(0, 0, 0, 0), "radius": 10, "border": t.accent if main else t.text2, "bw": 1.5},
		K.L(text, t.fb, 15, t.bg.fill2 if main else t.text, HORIZONTAL_ALIGNMENT_CENTER), [14, 7, 14, 7])
	b.name = nm
	K.on_tap(b, fn)
	b.mouse_filter = Control.MOUSE_FILTER_STOP
	return b
