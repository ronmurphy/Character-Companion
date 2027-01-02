# The free rules' traps to pick from (core/traps.gd), from "A trap ›" on Call a save and on Hurt / heal: each with
# what it takes to find and stop it, and a button a step. A tap fills in the card for it, and the DM still sends it.
# The table's year; the levels start at the party's.   TrapPick.open(tree, theme, net, who)   who: device → ticked
extends Control

const K := preload("res://ui/kit.gd")
const U := preload("res://core/util.gd")
const Traps := preload("res://core/traps.gd")

var t: Dictionary
var net
var who := {}
var _at := 0  # Traps.TIERS
var _year := "2014"
var _levels: Control
var _rows: VBoxContainer
var _sc: ScrollContainer
var _from: Control  # the card it was opened from: it stays under this one, and goes once a trap is picked

static func open(tree: SceneTree, theme: Dictionary, table, ticked: Dictionary, from: Control) -> Control:
	var v = load("res://ui/trap_pick.gd").new()
	v.t = theme
	v.net = table
	v.who = ticked.duplicate()
	v._from = from
	v.name = "TrapPick"
	tree.root.add_child(v)
	return v

# The party's level: the players' at the table, on average; 1 with none.
static func party_level(table) -> int:
	var all := []
	for pl in table.players():
		var sh: Dictionary = table.sheet_for(str(pl.get("id", ""))) if not pl.get("dm", false) else {}
		var n := 0
		for c in U.ag(sh, "classes"):
			n += int(U.num(c.get("level")))
		if n > 0:
			all.append(n)
	return maxi(1, roundi(float(all.reduce(func(a, b): return a + b, 0)) / all.size())) if all.size() else 1

func _ready() -> void:
	K.full(self)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_year = load("res://core/monsters.gd").table_year()
	_at = Traps.tier(party_level(net))
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.03, 0.05, 0.5)
	K.full(dim)
	add_child(dim)
	K.on_tap(dim, close)
	load("res://ui/back_rule.gd").claim(self, close)  # the phone's Back too
	_levels = K.flow()
	_rows = K.VB(8)
	_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sc = ScrollContainer.new()
	_sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	K.slim_scrollbar(_sc, t)
	_sc.add_child(_rows)
	var fit := func():
		_sc.custom_minimum_size.y = minf(_rows.get_combined_minimum_size().y, size.y - K.top_bar - 210 * K.S)
	_rows.minimum_size_changed.connect(fit)
	resized.connect(fit)
	fit.call_deferred()
	var v := K.VB(10, [K.L("A trap", t.fh, 21, t.accent),
		K.L("The free rules' own (%s). Tap what happens: it's filled in, and you send it." % _year, t.fb, 13, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}),
		_levels, _sc, K.HB(8, [_chip("Back", false, close, "TrapsBack"), K.expand(K.gap(0))])])
	var card := K.P({"fill": Color(t.sheet.fill, 0.98), "radius": 18, "border": t.accent, "bw": 1.5, "shadow": true}, v, [20, 16, 20, 16])
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	card.custom_minimum_size.x = minf(get_viewport_rect().size.x - 24 * K.S, 460 * K.S)
	var center := CenterContainer.new()
	K.full_room(center)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(card)
	add_child(center)
	_fill()

func _chip(text: String, on: bool, fn: Callable, nm := "") -> Control:
	var p := K.P({"fill": Color(t.accent, 0.9) if on else Color(t.text, 0.05), "radius": 12, "border": Color(t.accent, 0.55), "bw": 1.0},
		K.L(text, t.fb, 13, t.bg.fill2 if on else t.text, HORIZONTAL_ALIGNMENT_CENTER), [10, 5, 10, 5])
	if nm != "":
		p.name = nm
	K.on_tap(p, fn)
	return p

func _fill() -> void:
	for box in [_levels, _rows]:
		for c in box.get_children():
			c.name = "Gone%d" % c.get_instance_id()
			c.queue_free()
	_levels.add_child(K.center_v(K.L("LEVEL", t.fb, 11, t.accent)))
	for i in Traps.TIERS.size():
		_levels.add_child(_chip(Traps.TIERS[i], i == _at, func():
			_at = i
			_fill(), "Tier%d" % i))
	var own := Traps.own(_year, _at)  # (2014's: only these go by the level, so they're under it)
	if own.size():
		_rows.add_child(K.L("YOUR OWN, BY HOW BAD IT IS", t.fb, 11, t.accent))
		for tr in own:
			_rows.add_child(_row(tr))
		_rows.add_child(K.L("READY-MADE, THE SAME AT ANY LEVEL", t.fb, 11, t.accent))
	for tr in Traps.list(_year, _at):
		_rows.add_child(_row(tr))

func _row(tr: Dictionary) -> Control:
	var steps := K.flow()
	for i in tr.steps.size():
		var st: Dictionary = tr.steps[i]
		steps.add_child(_chip(Traps.words(st) + " ›", false, _take.bind(tr, st), "Trap_%s_%d" % [U.slug(tr.name), i]))
	return K.P({"fill": Color(t.text, 0.04), "radius": 12, "border": Color(t.text, 0.12), "bw": 1.0},
		K.VB(5, [K.L(tr.name, t.fb, 16, t.text), K.L(tr.spot, t.fb, 12, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}), steps]), [12, 9, 12, 9])

# The card a step needs, filled in, with who was ticked on the one before.
func _take(tr: Dictionary, step: Dictionary) -> void:
	var st := Traps.rolled(step)
	var on: Control = load("res://ui/save_call.gd" if st.card == "save" else "res://ui/hurt_heal.gd").open(get_tree(), t, net)
	on.fill_trap("" if tr.get("own", false) else str(tr.name), st, who)
	if is_instance_valid(_from) and not _from.is_queued_for_deletion():
		_from.close()
	close()

func close() -> void:
	name = "TrapPickGone"
	queue_free()
