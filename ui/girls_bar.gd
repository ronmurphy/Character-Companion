# The play test's cards along the bottom of the DM's map (the user's pick A of mockups/shots/app/
# girls-cards-options.jpg, 2026-12-22: "i like A, maybe with an option to show D"): each of the test party's
# face, hit points, and Auto or Me. On her turn on Me hers grows and shows what she can do. A strip over them
# says what's happening now, with Fight!, Pause, how fast, the monsters' Auto or Me, and End test. A tap on
# a face opens her real sheet (D, ui/girls_sheet.gd). On a phone the cards are one row to swipe, whoever's turn
# it is first. What they show and do is core/play_test.gd's.
extends Control

const K := preload("res://ui/kit.gd")
const Play := preload("res://core/play.gd")
const PT := preload("res://core/play_test.gd")

const CARD_W := 178.0
const BIG_W := 306.0
const MOST_W := 940.0  # no wider than this on a big screen
const LOW_W := 640.0  # her card on a short screen (a phone on its side): wide and low, the strip beside it
const SIDE_W := 340.0
const SHORT := 520.0
const LOW := 0.4  # the share of her hit points where the cleric heals: red from here down

var mv
var pt
var t: Dictionary
var folded := false  # only the strip: the map's bottom free

var _box: BoxContainer
var _side: VBoxContainer  # the question and the strip
var _col: VBoxContainer  # the cards and their dots
var _ask: VBoxContainer
var _strip: VBoxContainer
var _scroll: ScrollContainer
var _row: HBoxContainer
var _dots: HBoxContainer
var _cards := {}  # key → [what it shows, its card]
var _strip_shows := ""
var _ask_shows := ""
var _dirty := true
var _laid := []
var _was_up := ""
var _sure := 0  # End test tapped once: when

static func put(map, play) -> Control:
	var v = load("res://ui/girls_bar.gd").new()
	v.mv = map
	v.pt = play
	v.t = map.t
	v.name = "GirlsBar"
	v.set_meta("cc_stay", true)  # a refresh of the map leaves them (ui/map_view.gd _refresh_body)
	map.add_child(v)
	if is_instance_valid(map._bar):
		map.move_child(v, map._bar.get_index())  # under the map's bar, its pop-ups and cards
	return v

func _ready() -> void:
	K.full(self)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_box = BoxContainer.new()
	_box.vertical = true
	_box.add_theme_constant_override("separation", int(6 * K.S))
	_box.name = "Box"
	_side = K.VB(6)
	_side.size_flags_vertical = Control.SIZE_SHRINK_END
	_col = K.VB(6)
	_col.size_flags_vertical = Control.SIZE_SHRINK_END
	for c in [_side, _col]:
		_box.add_child(c)
	_ask = K.VB(6)
	_strip = K.VB(0)
	_row = K.HB(8)
	_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll = ScrollContainer.new()
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	_scroll.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_scroll.add_child(_row)
	_dots = K.HB(6)
	_dots.alignment = BoxContainer.ALIGNMENT_CENTER
	_side.add_child(_ask)
	_side.add_child(_strip)
	_col.add_child(_scroll)
	_col.add_child(_dots)
	for c in [_box, _side, _col, _ask, _strip, _dots]:
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_box)
	_scroll.get_h_scroll_bar().value_changed.connect(func(_v): _light_dots())
	pt.changed.connect(func(): _dirty = true)
	for sig in [pt.reported, pt.explored]:
		sig.connect(func(r): load("res://ui/play_test.gd").report(get_tree(), t, pt, r))
	resized.connect(func(): _dirty = true)
	refresh()

func _process(_dt: float) -> void:
	if not is_instance_valid(pt) or pt.is_queued_for_deletion():
		return
	if _sure > 0 and Time.get_ticks_msec() - _sure > 3500:
		_sure = 0
		_dirty = true
	if _dirty:
		_dirty = false
		refresh()
	elif _place_key() != _laid:
		refresh()  # her sheet opened beside them, the column, the window: the words fit again
	if _dots.visible:
		_light_dots()

# ---------- what they show ----------

func refresh() -> void:
	var up: String = pt.up()
	_beside = mv.size.y < SHORT * K.S and up != "" and not pt.auto.get(up, true) and not folded and _wide() > (SIDE_W + 330) * K.S
	_fill_ask()
	_fill_strip(up)
	_row.visible = not folded
	_scroll.visible = not folded
	for i in PT.GIRLS.size():
		var g: Dictionary = PT.GIRLS[i]
		var k := str(g.key)
		if not pt.seats.has(k):
			continue
		var s := _shows(k, up)
		var key := JSON.stringify([s, K.S, _beside, int(_wide()) if _beside else 0])
		if _cards.has(k) and _cards[k][0] == key:
			continue
		var c := _card(g, s)
		if _cards.has(k):
			var old: Control = _cards[k][1]
			var at := old.get_index()
			_row.remove_child(old)
			old.queue_free()
			_row.add_child(c)
			_row.move_child(c, at)
		else:
			_row.add_child(c)
		_cards[k] = [key, c]
	if up != _was_up:
		_was_up = up
		_front.call_deferred()
	_place()

func _shows(k: String, up: String) -> Dictionary:
	var h: Dictionary = pt.hp(k)
	var ch: Dictionary = pt.seats[k].ch
	var ac = pt.sheet(k).get("armorClass")
	var s := {"hp": h, "ac": int(ac.total) if ac is Dictionary else 0, "auto": pt.auto.get(k, true), "up": up == k, "conds": Play.conditions(ch), "lv": pt.level}
	if h.state != "":
		s["ds"] = Play.death_saves(ch)
	if s.up and not s.auto:
		s["moves"] = pt.moves(k).map(func(m): return {"id": m.id, "text": m.text, "sub": m.get("sub", ""), "off": str(m.why) != "", "why": str(m.why), "lead": m.get("lead", false), "lit": m.get("lit", false), "main": m.get("main", false)})
		s["feet"] = pt.feet_left(k)
		s["busy"] = pt._busy or pt.paused
		s["last"] = str(pt.last.get(k, ""))
		var tg: Dictionary = pt.target(k)
		s["at"] = "%s · %d ft" % [str(tg.get("name", "?")), pt.feet_to(k, tg)] if not tg.is_empty() else ""
	return s

func _card(g: Dictionary, s: Dictionary) -> Control:
	var k := str(g.key)
	var big: bool = s.has("moves")
	var h: Dictionary = s.hp
	var share := float(h.now) / maxf(1.0, float(h.max))
	var col: Color = t.success if share > LOW else t.danger
	var face := circle(t, g, 36)
	face.name = "Face"
	face.tooltip_text = "Her sheet"
	K.on_tap(face, func(): load("res://ui/girls_sheet.gd").open(mv, pt, k))
	face.mouse_filter = Control.MOUSE_FILTER_STOP
	var hp_text := "%d / %d%s" % [int(h.now), int(h.max), " +%d" % int(h.temp) if int(h.temp) > 0 else ""]
	var line := "%s %d · AC %d" % [str(g["class"]), int(s.lv), int(s.ac)] + (" · leads" if pt.leader == str(g.key) else "")
	var line_col: Color = t.text2
	if h.state != "":
		line = {"down": "Down · %d saved, %d failed" % [int(s.ds.success), int(s.ds.fail)], "stable": "Down, stable", "dead": "Dead"}.get(h.state, "Down")
		line_col = t.danger
	elif s.conds.size():
		line = ", ".join(s.conds)
		line_col = t.accent
	if big:
		line += " · " + hp_text
	var nm := K.L(str(g.name), t.fb, 15, t.text)
	var sub := K.L(line, t.fb, 11.5, line_col)
	for l in [nm, sub]:
		l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		l.clip_text = true
	var sw := auto_me(t, not s.auto, func(): pt.set_auto(k, not pt.auto.get(k, true)))
	sw.name = "AutoMe"
	var head := K.HB(8, [K.center_v(face), K.expand(K.VB(0, [nm, sub]))])
	var bar := K.bar(share, Color(t.text2, 0.25), col, 6)
	var rows: Array = [head, bar]
	if big:
		if _beside and s.at != "":
			head.add_child(K.expand(K.center_v(_target(k, s))))
		head.add_child(K.center_v(sw))
		rows.append_array(_big(k, s))
	else:
		var hl := K.L(hp_text, t.fn, 13, t.text if share > LOW else t.danger)
		rows.append(K.HB(4, [K.expand(hl), K.center_v(sw)]))
	var p := K.P({"fill": Color(t.sheet.fill, 0.96), "radius": 12, "border": t.accent if s.up else Color(t.accent, 0.3), "bw": 2.0 if s.up else 1.0, "shadow": true}, K.VB(6, rows), [10, 8, 10, 8])
	p.name = "Card_" + k
	p.set_meta("big", big)
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	p.size_flags_vertical = Control.SIZE_SHRINK_END
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p.size_flags_stretch_ratio = BIG_W / CARD_W if big else 1.0
	p.custom_minimum_size.x = (minf(LOW_W * K.S, _wide() - (SIDE_W + 8) * K.S) if _beside else BIG_W * K.S) if big else CARD_W * K.S
	if h.state == "dead":
		p.modulate.a = 0.6
	return p

# What she can do on her turn: who she's aimed at, her attacks and spells, then Move, Dodge, Dash, End turn.
func _big(k: String, s: Dictionary) -> Array:
	var out := []
	if s.at != "" and not _beside:
		out.append(_target(k, s))
	var grid := GridContainer.new()
	grid.columns = 4 if _beside else 2
	for c in ["h_separation", "v_separation"]:
		grid.add_theme_constant_override(c, int(6 * K.S))
	var low := K.HB(6)
	for m in s.moves:
		var small: bool = str(m.id) in ["move", "dodge", "dash", "end", "dsave"]
		(low if small else grid).add_child(_move(k, m, small, s.busy))
	if grid.get_child_count():
		out.append(grid)
	else:
		grid.free()
	out.append(low)
	if s.last != "" and not _beside:
		var l := K.L(str(s.last).left(1).to_upper() + str(s.last).substr(1), t.fb, 11.5, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})
		l.max_lines_visible = 2
		l.name = "Last"
		out.append(l)
	return out

# Who she's aimed at: a tap goes on to the next enemy.
func _target(k: String, s: Dictionary) -> Control:
	var nm := K.L("At " + str(s.at), t.fb, 12.5, t.text)
	nm.clip_text = true
	nm.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	var at := K.P({"fill": Color(t.danger, 0.12), "radius": 9, "border": Color(t.danger, 0.5), "bw": 1.0}, K.HB(6, [K.expand(nm), K.L("next ›", t.fb, 11.5, t.text2)]), [9, 5, 9, 5])
	at.name = "Target"
	at.tooltip_text = "Tap: the next enemy, nearest first"
	K.on_tap(at, func(): pt.next_target(k))
	at.mouse_filter = Control.MOUSE_FILTER_STOP
	return at

func _move(k: String, m: Dictionary, small: bool, busy: bool) -> Control:
	var hot: bool = (m.lead and not m.off) or m.lit or (str(m.id) == "end" and s_done(k)) or str(m.id) == "dsave" and not m.off
	var ink: Color = t.bg.fill2 if hot else t.text
	var kids: Array = [K.L(str(m.text), t.fb, 13, ink, HORIZONTAL_ALIGNMENT_CENTER if small else HORIZONTAL_ALIGNMENT_LEFT)]
	if str(m.sub) != "":
		kids.append(K.L(str(m.sub), t.fb, 10.5, Color(ink, 0.75), HORIZONTAL_ALIGNMENT_CENTER if small else HORIZONTAL_ALIGNMENT_LEFT))
	for l in kids:
		l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		l.clip_text = true
	var words_ := K.VB(0, kids)
	words_.alignment = BoxContainer.ALIGNMENT_CENTER
	var p := K.P({"fill": t.accent if hot else Color(t.text2, 0.1), "radius": 9, "border": Color(t.accent, 0.35), "bw": 1.0}, words_, [4, 4, 4, 4] if small else [9, 5, 9, 5])
	p.name = "Do_" + str(m.id).validate_node_name().replace(" ", "")
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p.custom_minimum_size.y = 38 * K.S
	p.tooltip_text = str(m.why)
	p.modulate.a = 0.45 if m.off else (0.7 if busy else 1.0)
	K.on_tap(p, func(): pt.act(k, str(m.id)))  # greyed: it says why
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	return p

# Nothing left but her End turn: it's the gold one.
func s_done(k: String) -> bool:
	return pt.moves(k).size() > 1 and pt.moves(k).all(func(m): return str(m.id) in ["end", "move"] or str(m.why) != "")

# Her face, as her token: her picture in a ring of her colour; without one, her colour, her initials, a pale ring.
static func circle(th: Dictionary, g: Dictionary, sz: float) -> Control:
	var c := Color(str(g.color))
	var pic: Texture2D = load("res://core/play_test.gd").face(str(g.key))
	if pic != null:
		var ringed := th.duplicate()
		ringed["ring"] = {"border": c, "bw": 2.0}
		return K.portrait(str(g.name), sz, ringed, pic, "circle")
	var l := K.L(str(g.name).left(2), th.fb, sz * 0.38, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER)
	var p := K.P({"fill": c, "radius": sz / 2.0, "border": Color(1, 1, 1, 0.85), "bw": 2.0}, l, 0)
	p.custom_minimum_size = Vector2(sz, sz) * K.S
	return p

# Auto | Me: the one that's on in gold; a tap swaps them.
static func auto_me(th: Dictionary, me: bool, fn: Callable) -> Control:
	var seg := func(text: String, lit: bool) -> Control:
		return K.P({"fill": th.accent if lit else Color(0, 0, 0, 0), "radius": 10}, K.L(text, th.fb, 12, th.bg.fill2 if lit else th.text2), [8, 3, 8, 3])
	var p := K.P({"fill": Color(th.bg.fill2, 0.92), "radius": 13, "border": Color(th.accent, 0.4), "bw": 1.0}, K.HB(0, [seg.call("Auto", not me), seg.call("Me", me)]), [2, 2, 2, 2])
	p.set_meta("me", me)
	K.on_tap(p, fn)
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	return p

# ---------- the strip: what's happening, and the test's own buttons ----------

func words(up: String) -> String:
	var n = pt.net
	if pt.paused:
		return "Paused."
	if not n.in_fight():
		if pt.exploring():
			return pt.adv.said + ("" if pt.adv.goal.is_empty() else ", to kill %s" % str(pt.adv.goal.name))
		if pt.note != "":
			return pt.note
		return "Play test, level %d, %s rules. Put them where the party would stand, then Explore, or Fight!" % [pt.level, pt.year] if pt.reports.is_empty() else "The fight's over. Walk them on, rest, or play the same fight again."
	if int(n.fight.get("round", 0)) <= 0:
		return pt.doing if pt.doing != "" else "Initiative. Tap Begin in the turn order when everyone's is in."
	if pt.doing != "":
		return pt.doing
	if up != "":
		return "%s's turn" % str(PT.girl(up).name) + ("" if pt.auto.get(up, true) else ": yours, on her card")
	var e: Dictionary = pt.Fight.entry(n.fight, str(n.fight.get("cur", "")))
	return "%s's turn" % str(e.get("name", "?")) + ("" if pt.foes_auto or str(e.get("dev", "")) != "" else ": yours")

func _fill_strip(up: String) -> void:
	var on: bool = pt.net.in_fight()
	var narrow := _narrow()
	var say := words(up)
	var shows := JSON.stringify([on, say, pt.paused, pt.speed, pt.foes_auto, folded, narrow, int(_wide()), _sure > 0, pt.can_again() and pt.reports.size() > 0, pt.exploring(), pt.changed_map(), K.S])
	if shows == _strip_shows:
		return
	_strip_shows = shows
	for c in _strip.get_children():
		_strip.remove_child(c)
		c.queue_free()
	var l := K.L(say, t.fb, 12, t.text)
	l.clip_text = true
	l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	l.tooltip_text = say
	l.name = "Words"
	var b := []
	if on:
		b.append(_btn("Pause", "Go on" if pt.paused else "Pause", func(): pt.set_paused(not pt.paused), pt.paused))
		if pt.paused:
			b.append(_btn("Reset", "Reset map", pt.reset_map))
	elif pt.exploring():
		b.append(_btn("Pause", "Go on" if pt.paused else "Pause", func(): pt.set_paused(not pt.paused), pt.paused))
		b.append(_btn("Stop", "Stop", pt.stop_exploring))
	else:
		b.append(_btn("Explore", "Explore", func(): load("res://ui/play_test.gd").explore(mv, pt), true))
		b.append(_btn("Fight", "Fight!", mv._fight_pick))
		if pt.changed_map():
			b.append(_btn("Reset", "Reset map", pt.reset_map))
		if pt.reports.size() > 0:
			if pt.can_again():
				b.append(_btn("Again", "Again", pt.again))
			b.append(_btn("Rest", "Rest", func():
				pt.rest(true)
				pt.note = "Everyone's rested: hit points, spell slots and uses are back."
				_dirty = true))
	var sp := _btn("Speed", "%d×" % int(pt.speed), func():
		pt.speed = 1.0 if pt.speed >= 4.0 else pt.speed * 2.0
		_dirty = true)
	sp.tooltip_text = "How fast Auto plays"
	b.append(sp)
	var foes := K.HB(4, [K.center_v(K.L("Monsters", t.fb, 11.5, t.text2)), K.center_v(auto_me(t, not pt.foes_auto, func(): pt.set_foes(not pt.foes_auto)))])
	foes.name = "Foes"
	b.append(foes)
	b.append(_btn("End", "Sure?" if _sure > 0 else ("End" if narrow else "End test"), _end, false, _sure > 0))
	b.append(_btn("Fold", "Show" if folded else "Hide", func():
		folded = not folded
		_dirty = true))
	# One slim line, no wider than it needs (the user, 2026-12-22: "that middle strip needs to be sized for less
	# space"): the buttons first, so they stay put while the words change. A narrow screen has the words over them.
	var body: Control
	if narrow:
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var f := HFlowContainer.new()
		for c in ["h_separation", "v_separation"]:
			f.add_theme_constant_override(c, int(4 * K.S))
		for c in b:
			f.add_child(c)
		body = K.VB(3, [l, f])
	else:
		var f: Font = t.fb
		l.custom_minimum_size.x = minf(f.get_string_size(say, HORIZONTAL_ALIGNMENT_LEFT, -1, int(12 * K.S)).x + 4 * K.S, maxf(90 * K.S, _wide() - b.reduce(func(n, c): return n + c.get_combined_minimum_size().x + 5 * K.S, 0.0) - 24 * K.S))
		body = K.HB(5, b + [K.gap(0, 2), K.center_v(l)])
	var p := K.P({"fill": Color(t.sheet.fill, 0.94), "radius": 11, "border": Color(t.accent, 0.4), "bw": 1.0, "shadow": true}, body, [6, 3, 8, 3] if not narrow else [8, 4, 8, 4])
	p.name = "Strip"
	p.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN if not narrow else Control.SIZE_EXPAND_FILL
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	_strip.add_child(p)

func _btn(nm: String, text: String, fn: Callable, hot := false, warn := false) -> Control:
	var p := K.P({"fill": t.accent if hot else (Color(t.danger, 0.25) if warn else Color(t.bg.fill2, 0.92)), "radius": 13, "border": t.danger if warn else Color(t.accent, 0.5), "bw": 1.0},
		K.L(text, t.fb, 12, t.bg.fill2 if hot else t.text), [8, 4, 8, 4])
	p.name = nm
	K.on_tap(p, fn)
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	return K.center_v(p)

# End test: a second tap within a few seconds, since a fight may be on.
func _end() -> void:
	if _sure <= 0:
		_sure = Time.get_ticks_msec()
		_dirty = true
		return
	pt.stop()

# A monster leaves the reach of one the DM plays: her opportunity attack, or let it go.
func _fill_ask() -> void:
	var shows := JSON.stringify([pt.asks, K.S])
	if shows == _ask_shows:
		return
	_ask_shows = shows
	for c in _ask.get_children():
		_ask.remove_child(c)
		c.queue_free()
	for k in pt.asks:
		var q: Dictionary = pt.asks[k]
		var l := K.L("%s leaves %s's reach. Her opportunity attack?" % [str(q.get("mover", "It")), str(PT.girl(k).name)], t.fb, 13.5, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})
		var p := K.P({"fill": Color(t.sheet.fill, 0.98), "radius": 12, "border": t.accent, "bw": 2.0, "shadow": true},
			K.HB(8, [K.center_v(K.expand(l)), _btn("Swing", "Attack", func(): pt.opp_reply(k, true), true), _btn("LetGo", "Let it go", func(): pt.opp_reply(k, false))]), [12, 8, 8, 8])
		p.name = "Ask_" + k
		p.mouse_filter = Control.MOUSE_FILTER_STOP
		_ask.add_child(p)
	_ask.visible = pt.asks.size() > 0

# ---------- where they go ----------

func _span() -> Vector2:
	var h := _box.get_combined_minimum_size().y if _box != null else 0.0
	return mv.free_span(Vector2(mv.size.y - h - 10 * K.S, mv.size.y))

var _beside := false  # the strip beside her card, not over the cards (a phone on its side)

func _wide() -> float:
	var s := _span()
	return maxf(200 * K.S, s.y - s.x - 16 * K.S)

# The cards' width.
func _room() -> float:
	return _wide() - (SIDE_W + 6) * K.S if _beside else _wide()

func _narrow() -> bool:
	return _beside or _wide() < 640 * K.S

func _place_key() -> Array:
	return [mv.size, mv.avoid, _span(), _box.get_combined_minimum_size(), _row.get_combined_minimum_size(), folded]

# Along the bottom of what's free of the rail, the column and a floating sheet; the cards fill the width, or
# are swiped when they don't fit.
func _place() -> void:
	if not is_inside_tree():
		return
	var s := _span()
	var room := _room()
	_box.vertical = not _beside
	_box.move_child(_side, 1 if _beside else 0)
	_side.custom_minimum_size.x = SIDE_W * K.S if _beside else 0.0
	var need := _row.get_combined_minimum_size().x
	var swipe := need > room + 1.0
	_dots.visible = swipe and not folded
	var w := room if swipe else minf(room, maxf(need, MOST_W * K.S))
	_row.custom_minimum_size.x = 0.0 if swipe else w
	_scroll.custom_minimum_size = Vector2(w, _row.get_combined_minimum_size().y)
	if _beside:
		w += (SIDE_W + 6) * K.S
	_box.custom_minimum_size.x = w
	var h := _box.get_combined_minimum_size().y
	_box.position = Vector2(s.x + 8 * K.S, mv.size.y - h - 10 * K.S)
	_box.size = Vector2(w, h)
	if swipe:
		_fill_dots()
	else:
		_scroll.scroll_horizontal = 0
	_laid = _place_key()
	mv._place_zoom()  # + and − above them

# The top of the cards (the map's y), or its bottom when there's nothing there.
func top() -> float:
	return _box.position.y if _box != null and is_inside_tree() else mv.size.y

func _fill_dots() -> void:
	var n := _row.get_child_count()
	if _dots.get_child_count() != n:
		for c in _dots.get_children():
			_dots.remove_child(c)
			c.queue_free()
		for i in n:
			var d := Panel.new()  # (not K.P: its shader leaves modulate out)
			var sb := StyleBoxFlat.new()
			sb.bg_color = t.accent
			sb.set_corner_radius_all(int(3 * K.S))
			d.add_theme_stylebox_override("panel", sb)
			d.custom_minimum_size = Vector2(6, 6) * K.S
			d.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_dots.add_child(d)
	_light_dots.call_deferred()  # once the cards have their places

func _light_dots() -> void:
	var mid := _scroll.scroll_horizontal + _scroll.size.x * 0.3
	for i in mini(_dots.get_child_count(), _row.get_child_count()):
		var c: Control = _row.get_child(i)
		_dots.get_child(i).modulate.a = 1.0 if mid >= c.position.x and mid < c.position.x + c.size.x + 8 * K.S else 0.3

# Whoever's turn it is, in sight when the row is swiped.
func _front() -> void:
	if not is_inside_tree():
		return
	if _dots.visible:
		await get_tree().process_frame  # laid out first
		if not is_inside_tree() or not _cards.has(_was_up):
			return
		_scroll.scroll_horizontal = int((_cards[_was_up][1] as Control).position.x)
		_light_dots()
