# The door card (ui/door_card.gd) on a phone held upright (the user's test, 2026-12-21: "can't tap to
# open a door on phone upright map mode?"). The Map screen's picture (ui/map_still.gd) drew the doors
# but a tap on one did nothing; now it opens the same card as the map sideways: open, shut, lock,
# pick or force it, beside the door only, on your turn in a fight. The card asks its map for a few
# things (the record, squares, tokens, a place to show itself); this answers them for the picture.
#   var host = DoorHost.make(screen, pic, theme, character)
#   var k: int = DoorCard.door_near(host, pic.last_tap)   # then DoorCard.open(host, k)
extends RefCounted

const K := preload("res://ui/kit.gd")
const TableNet := preload("res://core/table_net.gd")

var screen: Control  # the Map screen (ui/table_map.gd): its pops() layer holds the card
var pic: Control  # its picture (ui/map_still.gd)
var t: Dictionary
var ch: Dictionary
var _shade: Control  # the picture's fog and dark: only a door the player sees is tapped
var _pop_node: Control

var _scale: float:
	get:
		return pic._scale
var size: Vector2:
	get:
		return pic.size

static func make(screen_: Control, pic_: Control, theme: Dictionary, character: Dictionary):
	var h = load("res://ui/door_host.gd").new()
	h.screen = screen_
	h.pic = pic_
	h.t = theme
	h.ch = character
	h._shade = pic_._shade
	return h

func get_tree() -> SceneTree:
	return screen.get_tree() if is_instance_valid(screen) else null

func is_inside_tree() -> bool:
	return is_instance_valid(screen) and screen.is_inside_tree() and is_instance_valid(pic)

func _net():
	return TableNet.running(get_tree()) if is_inside_tree() else null

func current() -> Dictionary:
	var net = _net()
	return net.host_rec() if net != null else {}

# A point on the picture, in squares (fractions kept: how near a door's line it is).
func squares_at(p: Vector2) -> Vector2:
	return ((p - pic._off) / pic._scale - pic.g0) / pic.sq

func _sq_px(q: Vector2) -> Vector2:
	return pic._off + (pic.g0 + q * pic.sq) * pic._scale

func _grid() -> Array:
	return [pic.g0, pic.sq]

func _tokens() -> Array:
	var net = _net()
	return net.table_tokens() if net != null else []

func _my_token() -> int:
	var net = _net()
	var toks := _tokens()
	for i in toks.size():
		var tk = toks[i]
		if tk is Dictionary and (tk.get("me", false) or (net != null and str(tk.get("owner", "")) != "" and str(tk.owner) == net.device_id())):
			return i
	return -1

func _span(tk: Dictionary) -> int:
	return pic._span(tk)

# The door changed here (the host hears it from door_card, TableNet.door_do): the picture again.
func walls_saved() -> void:
	var net = _net()
	if net != null and is_instance_valid(pic):
		pic.renew(net)

func map_note(text: String, _undo := Callable(), secs := 3.0, _label := "") -> void:
	var net = _net()
	if net != null:
		net.say("door", text, secs)

# The card beside the door (door_card _at, in the picture's units), kept on the screen; a tap
# outside it or the phone's Back closes it.
func _pop(content: Control, at: Vector2, _tall := 420.0, _over := false) -> void:
	_close_pop()
	if not is_inside_tree():
		return
	var layer: Control = screen.pops()
	var dim := Control.new()
	dim.name = "DoorPop"
	K.full(dim)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var card := K.P(t.sheet, content, [12, 10, 12, 10])
	var w: float = minf(324 * K.S, maxf(200 * K.S, layer.size.x - 16 * K.S))
	card.custom_minimum_size.x = w
	dim.add_child(card)
	layer.add_child(dim)
	var p: Vector2 = pic.global_position - layer.global_position + at * K.S
	card.position = Vector2(clampf(p.x, 8 * K.S, maxf(8 * K.S, layer.size.x - w - 8 * K.S)),
		clampf(p.y, 8 * K.S, maxf(8 * K.S, layer.size.y - 280 * K.S)))
	var wcard: WeakRef = weakref(card)
	dim.gui_input.connect(func(ev):
		var c = wcard.get_ref()
		if ev is InputEventMouseButton and ev.pressed and (c == null or not c.get_global_rect().has_point(ev.global_position)):
			_close_pop())
	_pop_node = dim
	load("res://ui/back_rule.gd").claim(dim, _close_pop)
	_fit.call_deferred(wcard, weakref(layer))

# No taller than what's in it, measured once it's in (a wrapping line is tall before it has its
# width: the card reached the bottom of the phone, the user's test, 2026-12-21), then kept on the
# screen and clear of the turn order (ui/turn_ui.gd avoid), as on the map sideways (map_view _pop).
func _fit(wcard: WeakRef, wlayer: WeakRef) -> void:
	var card = wcard.get_ref()
	var layer = wlayer.get_ref()
	if card == null or layer == null or not card.is_inside_tree():
		return
	card.size = Vector2(card.size.x, 0)
	var bottom: float = layer.size.y - 8 * K.S
	if card.position.y + card.size.y > bottom:
		card.position.y = maxf(8 * K.S, bottom - card.size.y)
	var want := Rect2(card.global_position, card.size)
	var moved: Rect2 = load("res://ui/turn_ui.gd").avoid(card.get_tree(), want)
	var at: Vector2 = moved.position
	if moved.size.y < want.size.y:  # the strip at the bottom cuts it short: up above it instead
		at.y = maxf(layer.global_position.y + 8 * K.S, at.y - (want.size.y - moved.size.y))
	if at != want.position:
		card.global_position = at

func _close_pop() -> void:
	if is_instance_valid(_pop_node):
		_pop_node.queue_free()
	_pop_node = null
