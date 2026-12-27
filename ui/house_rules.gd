# The House rules window (the user, 2026-12-22: "a 'House Rules' modal with slide toggles (use house
# rules is the main slide toggle, if this is off, then the game runs by the srd rules always), and the
# grouped init would be one of those"). The rules edition first, the main switch, then a switch for
# each house rule: off is what the free rules say, and its line always says what happens now. With the
# main switch off they're dimmed and kept as they were (core/table_net.gd _house_put). Cover worked out
# from the map isn't a house rule, only who does the sum: it sits under The app helps.
# From the map's Table menu. The DM sets them; the players can open it to read.
extends Control

const K := preload("res://ui/kit.gd")
const House := preload("res://core/house.gd")

var t: Dictionary
var net
var _list: VBoxContainer
var _scroll: ScrollContainer
var _card: Control
var _shown := ""  # what's drawn, so an echo from the host doesn't redraw it
var _hint := ""  # a dimmed rule tapped: why it doesn't move, said under it

static func open(tree: SceneTree, theme: Dictionary, table) -> Control:
	var old := tree.root.get_node_or_null("HouseRules")
	if old != null:
		old.name = "HouseRulesGone"
		old.queue_free()
	var v = load("res://ui/house_rules.gd").new()
	v.t = theme
	v.net = table
	v.name = "HouseRules"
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
	_list = K.VB(8)
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.add_child(_list)
	var done := K.P({"fill": t.accent, "radius": 12}, K.L("Done", t.fb, 15, t.bg.fill2, HORIZONTAL_ALIGNMENT_CENTER), [18, 7, 18, 7])
	done.name = "HouseDone"
	K.on_tap(done, close)
	done.mouse_filter = Control.MOUSE_FILTER_STOP
	var who := K.L("Set by the DM" if not net.is_dm() else "Kept for each DM, for next time", t.fb, 12, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})
	var v := K.VB(10, [K.L("House rules", t.fh, 21, t.accent), _scroll, K.HB(8, [K.expand(who), K.center_v(done)])])
	_card = K.P({"fill": Color(t.sheet.fill, 0.98), "radius": 18, "border": t.accent, "bw": 1.5, "shadow": true}, v, [20, 16, 20, 16])
	_card.mouse_filter = Control.MOUSE_FILTER_STOP
	var center := CenterContainer.new()
	K.full(center)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(_card)
	add_child(center)
	net.changed.connect(_fill)
	resized.connect(_fit)
	_list.minimum_size_changed.connect(func(): _measure.call_deferred())  # its lines wrap once it has its width
	_fill()

# As wide as a phone allows, and as tall as its rules, or scrolled.
func _fit() -> void:
	var vs := get_viewport_rect().size
	_card.custom_minimum_size.x = minf(vs.x - 24 * K.S, 480 * K.S)
	_measure.call_deferred()

func _measure() -> void:
	if is_inside_tree():
		_scroll.custom_minimum_size.y = minf(_list.get_combined_minimum_size().y, maxf(120 * K.S, get_viewport_rect().size.y - 150 * K.S))

func _fill() -> void:
	if not is_instance_valid(net) or net.is_queued_for_deletion():
		return
	var now := JSON.stringify([net.house, net.is_dm(), _hint])
	if now == _shown:
		return
	_shown = now
	for c in _list.get_children():
		_list.remove_child(c)
		c.queue_free()
	var dm: bool = net.is_dm()
	var use: bool = net.house_rule("use") != "off"
	# Which free rules: every sheet's own year, or one for the whole table (the user's idea, 2026-12-11).
	var ed: String = net.house_rule("rules")
	var ed_sub := "Each sheet plays its own rules: 2014 and 2024 players together" if ed == "own" else \
		"Every sheet here plays %s. Each player's own comes back when they leave" % ed
	_list.add_child(_box("EditionRule", K.VB(6, [_words("Rules edition", ed_sub),
		_chips([["own", "Each sheet's own"], ["2014", "2014"], ["2024", "2024"]], ed, dm, func(v): net.set_house("rules", v))])))
	_list.add_child(_row("UseRule", "Use house rules", "The ones switched on below. Everything else goes by the free rules" if use else \
		"The game runs by the free rules, always. Yours are kept for when you switch this on again" if dm else "The game runs by the free rules, always",
		use, func(): net.set_house("use", "off" if use else "on") if dm else null, true))
	for r in House.RULES:
		var k := str(r.k)
		var cur: String = net.house_rule(k)
		var on: bool = House.way(r, cur).size() > 0
		var flip := func():
			if not use:
				_hint = k
				_fill()
			else:
				net.set_house(k, net.HOUSE_SRD[k] if on else str(r.ways[0][0]))
		var kids := []
		if on and r.ways.size() > 1:
			kids.append(_chips(r.ways, cur, dm, func(v): net.set_house(k, v)))
		var row := _row("Rule_" + k, str(r.name), ("" if on else "By the rules. ") + House.does(net, r), on, flip if dm else Callable(), false, kids)
		if not use:
			row.modulate.a = 0.5
		_list.add_child(row)
		if _hint == k and not use:
			var h := K.L("Switch on Use house rules first (at the top).", t.fb, 13, t.accent, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})
			h.name = "HouseHint"
			_list.add_child(h)
	_hint = ""
	_list.add_child(K.L("THE APP HELPS", t.fb, 11, t.accent))
	var cv: bool = net.house_rule("cover") == "map"
	_list.add_child(_row("CoverRule", "Cover from the map", "The app looks at the walls and who stands between, adds the +2 or +5, and says why. A tap on the card changes it" if cv else \
		"Nothing's added until you tap Cover on the card", cv, (func(): net.set_house("cover", "off" if cv else "map")) if dm else Callable()))
	var dk: bool = net.house_rule("dark") == "map"
	_list.add_child(_row("DarkRule", "Fighting in the dark", "On a dark map, whoever can't see their target attacks with disadvantage, and with advantage when the target can't see them. Darkvision and lights count" if dk else \
		"The dark changes no attack. The DM says when it does", dk, (func(): net.set_house("dark", "off" if dk else "map")) if dm else Callable()))
	_fit()

func _words(title: String, sub: String) -> Control:
	return K.VB(0, [K.L(title, t.fb, 15, t.text), K.L(sub, t.fb, 12, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})])

func _box(nm: String, content: Control, main := false) -> Control:
	var p := K.P({"fill": Color(t.accent, 0.14 if main else 0.05), "radius": 10, "border": Color(t.accent, 0.8 if main else 0.25), "bw": 1.0}, content, [12, 8, 12, 8])
	p.name = nm
	return p

# A rule and its slide switch: a tap anywhere on it flips it.
func _row(nm: String, title: String, sub: String, on: bool, flip: Callable, main := false, more := []) -> Control:
	var sw: Control = load("res://ui/combat_log.gd")._switch(t, on)
	sw.name = "Switch"
	sw.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var p := _box(nm, K.VB(6, [K.HB(12, [K.expand(_words(title, sub)), K.center_v(sw)])] + more), main)
	p.set_meta("on", on)
	if flip.is_valid():
		K.on_tap(p, flip)
	return p

func _chips(ways: Array, cur: String, live: bool, pick: Callable) -> Control:
	var fl := K.flow()
	for w in ways:
		var v := str(w[0])
		var on := v == cur
		if not live and not on:
			continue  # a player reads what holds
		var c := K.P({"fill": t.accent if on else Color(t.accent, 0.06), "radius": 14, "border": t.accent, "bw": 1.5}, K.L(str(w[1]), t.fb, 13, t.bg.fill2 if on else t.text), [12, 5, 12, 5])
		c.name = "Way_" + v
		if live:
			K.on_tap(c, pick.bind(v))
			c.mouse_filter = Control.MOUSE_FILTER_STOP
		fl.add_child(c)
	return fl

func close() -> void:
	queue_free()
