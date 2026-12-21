# The party's order, set by the DM (the user, 2026-12-21: "think 3 tokens in a row, Bee, Kheldar, Eri.
# then under it 3 numbers, 1, 2, 3. the dm can click Bee, then 1, this makes Bee first in the party
# order ... if the players roll their in game app dice, he can see what they rolled"; their pick B of
# mockups/shots/app/party-order-options.jpg): the players' faces in a row with their place on each,
# the numbers under them; tap a player, then a number (the one who had it takes the player's old
# place). Under each face, their last d20 from the app in the last 5 minutes; By their rolls orders
# them by those. Done sets it (core/table_net.gd set_party_order): Turns go by it, and the fight's
# turns with the house rule init "order".
# From the DM's "Moves outside a fight" card (ui/map_view.gd _moves_pop) and the DM's walking bar.
extends Control

const K := preload("res://ui/kit.gd")

var t: Dictionary
var net
var _devs: Array = []  # the players, in the order they're shown (the table's order when it opened)
var _place := {}  # device → its number (1..n)
var _sel := ""  # the player tapped, waiting for a number
var _names := {}
var _rolls := {}  # device → {total, what}
var _faces: HFlowContainer
var _nums: HFlowContainer
var _hint: Label

static func open(tree: SceneTree, theme: Dictionary, table) -> Control:
	var old := tree.root.get_node_or_null("PartyOrder")
	if old != null:
		old.name = "PartyOrderGone"
		old.queue_free()
	var v = load("res://ui/party_order.gd").new()
	v.t = theme
	v.net = table
	v.name = "PartyOrder"
	tree.root.add_child(v)
	return v

func _ready() -> void:
	K.full(self)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.03, 0.05, 0.5)
	K.full(dim)
	add_child(dim)
	K.on_tap(dim, close)
	load("res://ui/back_rule.gd").claim(self, close)  # the phone's Back too
	_devs = net.party_list()
	for pl in net.players():
		_names[str(pl.get("id", ""))] = str(pl.get("name", "?"))
	for i in _devs.size():
		_place[_devs[i]] = i + 1
		var r: Dictionary = net.last_roll(_devs[i])
		if not r.is_empty():
			_rolls[_devs[i]] = r
	var v := K.VB(10)
	v.add_child(K.L("The party's order", t.fh, 21, t.accent))
	_hint = K.L("", t.fb, 13, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})
	v.add_child(_hint)
	_faces = HFlowContainer.new()
	_faces.add_theme_constant_override("h_separation", int(10 * K.S))
	_faces.add_theme_constant_override("v_separation", int(8 * K.S))
	_faces.alignment = FlowContainer.ALIGNMENT_CENTER
	v.add_child(_faces)
	_nums = HFlowContainer.new()
	_nums.add_theme_constant_override("h_separation", int(10 * K.S))
	_nums.add_theme_constant_override("v_separation", int(8 * K.S))
	_nums.alignment = FlowContainer.ALIGNMENT_CENTER
	v.add_child(_nums)
	var foot := K.HB(8)
	if not _rolls.is_empty():
		var by := _button("By their rolls", false, _by_rolls)
		by.name = "ByRolls"
		by.tooltip_text = "Highest roll first; who hasn't rolled keeps their place after them"
		foot.add_child(by)
	foot.add_child(K.expand(K.gap(0)))
	var done := _button("Done", true, _done)
	done.name = "OrderDone"
	foot.add_child(done)
	v.add_child(foot)
	if _devs.is_empty():
		_hint.text = "No players at the table yet."
	_fill()
	var card := K.P({"fill": Color(t.sheet.fill, 0.98), "radius": 18, "border": t.accent, "bw": 1.5, "shadow": true}, v, [20, 16, 20, 16])
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	card.custom_minimum_size.x = minf(get_viewport_rect().size.x - 24 * K.S, 460 * K.S)
	var center := CenterContainer.new()
	K.full(center)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(card)
	add_child(center)

func _button(text: String, gold: bool, fn: Callable) -> Control:
	var b := K.P({"fill": t.accent if gold else Color(t.text, 0.06), "radius": 12, "border": t.accent, "bw": 1.0},
		K.L(text, t.fb, 15, t.bg.fill2 if gold else t.text, HORIZONTAL_ALIGNMENT_CENTER), [14, 7, 14, 7])
	K.on_tap(b, fn)
	b.mouse_filter = Control.MOUSE_FILTER_STOP
	return b

# The faces and the numbers again, as they stand.
func _fill() -> void:
	for c in _faces.get_children() + _nums.get_children():
		c.get_parent().remove_child(c)  # now: the new ones keep their names (Face_…, Num_…)
		c.queue_free()
	if _devs.is_empty():
		return
	_hint.text = ("Now tap %s's number." % _names.get(_sel, "?")) if _sel != "" else "Tap a player, then their number."
	for d in _devs:
		var on: bool = d == _sel
		var pic := K.portrait(str(_names.get(d, "?")), 52, t, net.pic_texture(d))
		var badge := K.P({"fill": t.accent, "radius": 10}, K.L(str(_place[d]), t.fb, 12, t.bg.fill2, HORIZONTAL_ALIGNMENT_CENTER), [6, 1, 6, 1])
		badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		badge.name = "Place_" + d.left(12)
		# Its place on the face's top right, as the picture's badge (party-order-options.jpg B).
		var holder := Control.new()
		holder.custom_minimum_size = Vector2(64, 56) * K.S
		holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
		holder.add_child(pic)
		pic.position = Vector2(4, 4) * K.S
		holder.add_child(badge)
		badge.position = Vector2(42, 0) * K.S
		var face := K.VB(2, [K.center(holder)])
		face.add_child(K.L(str(_names.get(d, "?")), t.fb, 13, t.text if on else t.text2, HORIZONTAL_ALIGNMENT_CENTER, {"clip": true}))
		var r: Dictionary = _rolls.get(d, {})
		var rl := K.L(("rolled %d" % int(r.total)) if not r.is_empty() else " ", t.fb, 11, t.success if not r.is_empty() else t.text2, HORIZONTAL_ALIGNMENT_CENTER)
		rl.name = "Rolled_" + d.left(12)
		if not r.is_empty():
			rl.tooltip_text = "%s · %d" % [str(r.what), int(r.total)]
		face.add_child(rl)
		var box := K.P({"fill": Color(t.accent, 0.16) if on else Color(0, 0, 0, 0), "radius": 12, "border": t.accent if on else Color(0, 0, 0, 0), "bw": 2.0}, face, [8, 6, 8, 6])
		box.custom_minimum_size.x = 96 * K.S
		box.name = "Face_" + d.left(12)
		K.on_tap(box, func():
			_sel = "" if _sel == d else d
			_fill())
		box.mouse_filter = Control.MOUSE_FILTER_STOP
		_faces.add_child(box)
	for n in range(1, _devs.size() + 1):
		var mine: bool = _sel != "" and int(_place.get(_sel, 0)) == n
		var b := K.P({"fill": t.accent if mine else Color(t.text, 0.06), "radius": 10, "border": t.accent if _sel != "" else Color(t.text2, 0.4), "bw": 1.0},
			K.L(str(n), t.fn, 20, t.bg.fill2 if mine else (t.text if _sel != "" else t.text2), HORIZONTAL_ALIGNMENT_CENTER), [14, 4, 14, 4])
		b.custom_minimum_size.x = 48 * K.S
		b.name = "Num_%d" % n
		K.on_tap(b, _number.bind(n))
		b.mouse_filter = Control.MOUSE_FILTER_STOP
		_nums.add_child(b)

# A number for the player tapped: theirs now; whoever had it takes their old place.
func _number(n: int) -> void:
	if _sel == "":
		_hint.text = "Tap a player first, then their number."
		return
	var was := int(_place[_sel])
	for d in _devs:
		if int(_place[d]) == n:
			_place[d] = was
	_place[_sel] = n
	_sel = ""
	_fill()

# Highest roll first; those who haven't rolled after them, as they stand.
func _by_rolls() -> void:
	var keyed := []
	for d in _devs:
		var r: Dictionary = _rolls.get(d, {})
		keyed.append([0 if not r.is_empty() else 1, -int(r.get("total", 0)), int(_place[d]), d])
	keyed.sort_custom(func(a, b):
		for k in 3:
			if int(a[k]) != int(b[k]):
				return int(a[k]) < int(b[k])
		return false)
	for i in keyed.size():
		_place[keyed[i][3]] = i + 1
	_sel = ""
	_fill()

# Devices, first to last, as placed now.
func order_now() -> Array:
	var out := _devs.duplicate()
	out.sort_custom(func(a, b): return int(_place[a]) < int(_place[b]))
	return out

func _done() -> void:
	net.set_party_order(order_now())
	close()

func close() -> void:
	name = "PartyOrderGone"
	queue_free()
