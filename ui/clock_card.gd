# The game clock's window (the user's pick A, 2026-12-16: mockups/shots/app/clock-options.jpg; their
# +12 hours, +1 day and the time passed), from its chip on the map's bar (ui/map_view.gd _clock_chip).
# The DM moves it (core/table_net.gd clock_op): a step, with Undo and an offer of a rest to every
# player when it was long enough for one; Set the day and time (only the calendar: nothing runs out);
# Start over. A player sees the time, what's running on them with the time left, and when a long rest
# is due again.
extends Control

const K := preload("res://ui/kit.gd")
const Clock := preload("res://core/clock.gd")
const STEPS := [[60, "+1 min"], [600, "+10 min"], [3600, "+1 hour"], [28800, "+8 hours"], [43200, "+12 hours"], [86400, "+1 day"]]
const TIMES := [[6, "Dawn"], [9, "Morning"], [12, "Noon"], [15, "Afternoon"], [18, "Evening"], [21, "Night"], [0, "Midnight"]]

var t: Dictionary
var net
var _box: VBoxContainer
var _scroll: ScrollContainer
var _card: Control
var _set := {}  # {day, min}: Set the day and time is open
var _offered := ""  # the rest offered since the last step, "" none

static func open(tree: SceneTree, theme: Dictionary, table) -> Control:
	var old := tree.root.get_node_or_null("ClockCard")
	if old != null:
		old.name = "ClockCardGone"
		old.queue_free()
	var v = load("res://ui/clock_card.gd").new()
	v.t = theme
	v.net = table
	v.name = "ClockCard"
	tree.root.add_child(v)
	return v

func close() -> void:
	queue_free()

func _ready() -> void:
	K.full(self)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.03, 0.05, 0.5)
	K.full(dim)
	add_child(dim)
	K.on_tap(dim, close)
	load("res://ui/back_rule.gd").claim(self, close)  # the phone's Back too
	_box = K.VB(10)
	_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.add_child(_box)
	K.slim_scrollbar(_scroll, t)
	var shut := _chip("Close", true, close, "ClockClose")
	var foot := K.L("6 seconds a round in a fight. Every phone has it." if net.is_dm() else "The DM moves the clock. A fight's round is 6 seconds.", t.fb, 12, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})
	_card = K.P({"fill": Color(t.sheet.fill, 0.98), "radius": 18, "border": t.accent, "bw": 1.5, "shadow": true},
		K.VB(10, [K.L("Game clock", t.fh, 21, t.accent), _scroll, K.HB(8, [K.expand(foot), K.center_v(shut)])]), [20, 16, 20, 16])
	_card.mouse_filter = Control.MOUSE_FILTER_STOP
	var center := CenterContainer.new()
	K.full(center)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(_card)
	add_child(center)
	net.clock_changed.connect(_fill)
	net.fight_changed.connect(_fill)
	resized.connect(_fit)
	_box.minimum_size_changed.connect(func(): _measure.call_deferred())  # its lines wrap once it has its width
	_fill()
	_fit()

# As wide as a phone allows, and as tall as its lines, or scrolled (a phone on its side).
func _fit() -> void:
	_card.custom_minimum_size.x = minf(get_viewport_rect().size.x - 24 * K.S, 440 * K.S)
	_measure.call_deferred()

func _measure() -> void:
	if is_inside_tree():
		_scroll.custom_minimum_size.y = minf(_box.get_combined_minimum_size().y, maxf(120 * K.S, get_viewport_rect().size.y - 150 * K.S))

func _chip(text: String, on: bool, fn: Callable, nm := "") -> Control:
	var p := K.P({"fill": Color(t.accent, 0.9) if on else Color(t.text, 0.05), "radius": 12, "border": Color(t.accent, 0.55), "bw": 1.0},
		K.L(text, t.fb, 14, t.bg.fill2 if on else t.text, HORIZONTAL_ALIGNMENT_CENTER), [12, 7, 12, 7])
	if nm != "":
		p.name = nm
	K.on_tap(p, fn)
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	return p

func _flow(kids: Array) -> Control:
	var f := HFlowContainer.new()
	f.add_theme_constant_override("h_separation", int(6 * K.S))
	f.add_theme_constant_override("v_separation", int(6 * K.S))
	for k in kids:
		f.add_child(k)
	return f

func _small(text: String) -> Control:
	return K.L(text, t.fb, 12, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})

func _fill() -> void:
	if not is_instance_valid(net) or str(net.role) == "" or net.the_clock().is_empty():
		close()  # the table is over
		return
	for c in _box.get_children():
		_box.remove_child(c)
		c.queue_free()
	var c: Dictionary = net.the_clock()
	var now := K.L(Clock.words(c), t.fn, 24, t.text)
	now.name = "ClockNow"
	_box.add_child(K.HB(10, [K.center_v(K.glyph(Clock.icon(c), t.accent, 26)), K.center_v(now)]))
	var sub := Clock.part(c).capitalize()
	if int(c.e) >= 60:
		sub += " · %s since the start" % Clock.passed(int(c.e))
	if net.in_fight() and int(net.fight.get("round", 0)) > 0:
		sub += "\nRound %d: %s into this fight" % [int(net.fight.round), fight_time(net.fight)]
	var subl := K.L(sub, t.fb, 13, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})
	subl.name = "ClockSub"
	_box.add_child(subl)
	if net.is_dm():
		_fill_dm(c)
	else:
		_fill_player(c)

# A fight's time by its rounds: "0:24" in round 4 (this round counted, as the clock does).
static func fight_time(f: Dictionary) -> String:
	var s: int = int(f.get("round", 0)) * load("res://core/fight.gd").ROUND_SECS
	return "%d:%02d" % [s / 60, s % 60]

func _fill_dm(c: Dictionary) -> void:
	if not _set.is_empty():
		_fill_set()
		return
	_box.add_child(_flow(STEPS.map(func(x): return _chip(x[1], false, _step.bind(int(x[0])), "Step_%d" % int(x[0])))))
	if int(c.get("undo", 0)) > 0:
		var u := int(c.get("u", 0))
		var row := [_chip("‹ Undo", false, _undo, "ClockUndo")]
		var rest := "long" if u >= Clock.REST else ("short" if u >= 3600 else "")
		if rest != "" and _offered == "" and not net.in_fight():
			row.append(_chip("Offer everyone a %s rest" % rest, true, func():
				_offered = rest
				net.offer_rest(rest == "long")
				_fill(), "OfferRest"))
		if u > 0:
			_box.add_child(K.L("%s passed." % Clock.long(u) if _offered == "" else "The %s rest is offered on every phone." % _offered, t.fb, 13, t.text))
		_box.add_child(_flow(row))
	_box.add_child(_flow([_chip("Set the day and time…", false, _set_open, "ClockSet"), _chip("Start over", false, _start_over, "ClockNew")]))
	_box.add_child(_small("Spells and other effects end on time by it, on the player's own phone." if c.on
		else "Not used yet: the players don't see it. Once you move it they do, and their spells end on time by it."))

func _step(s: int) -> void:
	_offered = ""
	net.clock_op({"op": "add", "s": s})

func _undo() -> void:
	_offered = ""
	_set = {}
	net.clock_op({"op": "undo"})

func _start_over() -> void:
	_offered = ""
	net.clock_op({"op": "new"})

func _set_open() -> void:
	var c: Dictionary = net.the_clock()
	_set = {"day": Clock.day(c), "min": Clock.secs(c) % Clock.DAY / 60}
	_fill()

func _fill_set() -> void:
	var set_c := {"off": (int(_set.day) - 1) * Clock.DAY + int(_set.min) * 60, "e": 0}
	_box.add_child(K.L("SET THE DAY AND TIME", t.fb, 11, t.accent))
	_box.add_child(_stepper("Day %d" % int(_set.day), func(d): _set.day = clampi(int(_set.day) + d, 1, 99999), "Day"))
	_box.add_child(_stepper(Clock.time(set_c), func(d): _set.min = posmod(int(_set.min) + d * 30, 1440), "Time"))
	_box.add_child(_flow(TIMES.map(func(x): return _chip(x[1], int(_set.min) == int(x[0]) * 60, func():
		_set.min = int(x[0]) * 60
		_fill(), "At_%d" % int(x[0])))))
	_box.add_child(_flow([_chip("Set it: " + Clock.words(set_c), true, func():
		var to: int = int(set_c.off)
		_set = {}
		_offered = ""
		net.clock_op({"op": "set", "to": to}), "SetIt"), _chip("Cancel", false, func():
		_set = {}
		_fill(), "SetNo")]))
	_box.add_child(_small("This only changes what the clock says: no time passes, so no spell runs out."))

func _stepper(text: String, by: Callable, nm: String) -> Control:
	var go := func(d: int):
		by.call(d)
		_fill()
	var l := K.L(text, t.fn, 18, t.text, HORIZONTAL_ALIGNMENT_CENTER)
	l.custom_minimum_size.x = 120 * K.S
	return K.HB(8, [_chip("−", false, go.bind(-1), nm + "Minus"), K.center_v(l), _chip("+", false, go.bind(1), nm + "Plus")])

func _fill_player(c: Dictionary) -> void:
	var run: Array = Clock.left(net.ch, net.in_fight() and not net.my_any_entry().is_empty())
	_box.add_child(K.L("RUNNING ON YOU", t.fb, 11, t.accent))
	if run.is_empty():
		_box.add_child(_small("Nothing with a time on it."))
	for r in run:
		_box.add_child(K.HB(8, [K.expand(K.L(str(r.name), t.fb, 15, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})), K.L(Clock.left_words(int(r.left)) + " left", t.fn, 14, t.text2)]))
	var ago := Clock.rest_soon(net.ch, c)
	var due := Clock.REST_GAP / 3600 - ago
	_box.add_child(_small("Your next long rest: in %d hour%s (one a day)." % [due, "" if due == 1 else "s"] if ago >= 0 else "You can take a long rest."))
