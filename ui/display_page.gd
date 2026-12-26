# The DM's Display drawer (the user's pick A, 2026-12-25: mockups/shots/app/display-options.jpg): a small copy of
# what the screen on the table shows, the turns, a message or the clock, the DM's own words or a ready
# message in one tap, and the moments it shows by itself. The screen: core/table_display.gd.
# Down the right edge like Notes and History, one of them at a time.
extends RefCounted

const K := preload("res://ui/kit.gd")
const TableNet := preload("res://core/table_net.gd")
const Display := preload("res://core/table_display.gd")
const STAYS := [[1, "1 min"], [5, "5 min"], [20, "20 min"], [0, "Till I change it"]]

static func toggle(mv) -> void:
	var have = mv.get_node_or_null("DisplayPage")
	if have != null:
		have.name = "DisplayPageClosing"
		have.queue_free()
		return
	for other in [["NotesLog", "res://ui/notes_log.gd"], ["CombatLog", "res://ui/combat_log.gd"], ["RewardsLog", "res://ui/rewards_log.gd"], ["LootPage", "res://ui/loot_page.gd"], ["NpcPage", "res://ui/npc_page.gd"]]:
		if mv.get_node_or_null(other[0]) != null:
			load(other[1]).toggle(mv)  # one drawer at a time
	var d: Node = Display.get_it(TableNet.get_net(mv.get_tree()))
	d.from_map(mv)
	var t: Dictionary = mv.t
	var dim := Control.new()
	dim.name = "DisplayPage"
	K.full(dim)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var w := minf(380 * K.S, maxf(280 * K.S, mv.size.x * 0.45))
	var top := 52.0 * K.S
	var inner := K.VB(9)
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	K.slim_scrollbar(sc, t)
	inner.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(inner)
	var card := K.P(t.sheet, sc, [14, 10, 10, 10])
	var place := func():
		var col: Rect2 = mv.column_rect() if mv.has_method("column_rect") else Rect2()
		var right: float = col.position.x - 8 * K.S if col.size.x > 0 and col.position.x > mv.size.x / 2.0 else mv.size.x
		card.position = Vector2(right - w, top)
		card.size = Vector2(w, mv.size.y - top)
	place.call()
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	dim.add_child(card)
	mv.add_child(dim)
	# What changes by itself (the copy, the state) is built again on its own: the words being typed stay.
	var now := K.VB(9)
	var ask := K.VB(8)
	var rest := K.VB(8)
	var close := K.L("✕", t.fb, 16, t.text2)
	K.on_tap(close, func():
		toggle(mv)
		mv._rebuild_bar())
	close.mouse_filter = Control.MOUSE_FILTER_STOP
	inner.add_child(K.HB(8, [K.expand(K.L("Display", t.fh, 19, t.accent)), close]))
	inner.add_child(now)
	inner.add_child(ask)
	inner.add_child(rest)
	d.eager = true
	d.turn_on()
	_ask(mv, ask, d)
	_rest(mv, rest, d)
	var fill := func():
		if not d.allowed():  # the DM's alone: someone else is the DM now
			if is_instance_valid(mv) and mv.get_node_or_null("DisplayPage") == dim:
				toggle(mv)
				mv._rebuild_bar.call_deferred()
		elif is_instance_valid(now):
			_now(mv, now, d)
			ask.visible = d.on and d.state != "on"
	fill.call()
	d.changed.connect(fill)
	mv.resized.connect(place)
	dim.tree_exiting.connect(func():
		if is_instance_valid(d):
			d.eager = false
			if d.changed.is_connected(fill):
				d.changed.disconnect(fill)
			if d.state != "on" and Display.DmDock.pref("display_on", "") != "1":
				d.turn_off()  # none here, and none before: no more asking once the drawer shuts
		if mv.resized.is_connected(place):
			mv.resized.disconnect(place))

static func _flow(list: Array) -> HFlowContainer:
	var h := HFlowContainer.new()
	h.add_theme_constant_override("h_separation", int(6 * K.S))
	h.add_theme_constant_override("v_separation", int(6 * K.S))
	for c in list:
		h.add_child(c)
	return h

static func _btn(mv, word: String, fn: Callable, lit := false, nm := "") -> Control:
	var t: Dictionary = mv.t
	var c: Control = mv._chip(K.L(word, t.fb, 13, t.bg.fill2 if lit else t.text, HORIZONTAL_ALIGNMENT_CENTER), fn, lit)
	if nm != "":
		c.name = nm
	return c

static func _small(t: Dictionary, s: String, col = null) -> Label:
	return K.L(s, t.fb, 12, t.text2 if col == null else col, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})

static func _now(mv, v: VBoxContainer, d: Node) -> void:
	var t: Dictionary = mv.t
	for c in v.get_children():
		v.remove_child(c)
		c.queue_free()
	var said := K.VB(7)
	var here: bool = d.state == "on"
	var line := K.L("●  " + (d.display_name if here else ("Looking for it…" if d.on else "Off")), t.fb, 13, t.success if here else t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})
	line.name = "State"
	said.add_child(line)
	if d.on:
		said.add_child(K.L("SHOWS NOW" if here else "IT WILL SHOW", t.fb, 11, t.text2))
		var m: String = d.mode()
		said.add_child(_btn(mv, "The turns", func(): d.show_base("turns"), m == "turns", "ShowTurns"))
		said.add_child(_btn(mv, "A message", func():
			var f: LineEdit = mv.get_node("DisplayPage").find_child("Words", true, false)
			d.show_message(f.text if f.text.strip_edges() != "" else d.last_text)
			if d.message.is_empty():
				f.grab_focus(), m == "message", "ShowMessage"))
		said.add_child(_btn(mv, "The clock", func(): d.show_base("clock"), m == "clock", "ShowClock"))
		if d.can_roll():
			said.add_child(_btn(mv, "A d20 to roll", d.ask_roll, m == "roll", "ShowRoll"))
	else:
		said.add_child(_btn(mv, "Look for it", d.turn_on, true, "TurnOn"))
	v.add_child(K.HB(12, [copy(t, d, 118), K.expand(said)]))
	if here and not d.can_roll():
		v.add_child(_small(t, "For a d20 the players can tap, copy the new display.py onto it."))
	elif d.on and not d.roll.is_empty() and int(d.roll.n) == 0:
		v.add_child(K.HB(8, [K.expand(K.center_v(_small(t, "The die waits on the display for a tap."))), K.center_v(_btn(mv, "Take it back", d.take_roll_back, false, "RollBack"))]))
	elif d.on and not d.last_roll.is_empty():
		var n := K.L(str(d.last_roll.n), t.fh, 30, t.danger if int(d.last_roll.n) == 1 else t.accent)
		n.name = "Rolled"
		v.add_child(K.HB(10, [n, K.expand(K.center_v(_small(t, "rolled on the display at " + str(d.last_roll.at))))] + ([K.center_v(_btn(mv, "Roll again", d.ask_roll, false, "RollAgain"))] if here else [])))
	if d.on and d.mode() == "turns" and str(d.shown.get("show", "")) == "clock":
		v.add_child(_small(t, "No turns yet: the clock, till a fight's first turn."))

# The address, while it isn't found. Built once: each try that fails draws the rest again, not the field being typed in.
static func _ask(mv, v: VBoxContainer, d: Node) -> void:
	var t: Dictionary = mv.t
	var l := _small(t, "")
	l.name = "AddressSays"
	var says := func(good: bool):
		l.text = "That isn't an address: it's four numbers with dots, on the display's screen." if not good \
			else ("Is it on, and on the same Wi-Fi? If it still isn't found, type the address on its screen:" if d.address == "" else "Trying this address (empty it to look by itself again):")
	says.call(true)
	var a := K.field(LineEdit.new(), t, 14, 8)
	a.name = "Address"
	a.text = d.address
	a.placeholder_text = "192.168.1.50"
	a.max_length = 40
	a.text_submitted.connect(func(s): says.call(d.set_address(s)))
	v.add_child(l)
	v.add_child(K.HB(8, [K.expand(a), K.center_v(_btn(mv, "Use it", func(): says.call(d.set_address(a.text)), false, "UseAddress"))]))

static func _rest(mv, v: VBoxContainer, d: Node, words := "", drop := false) -> void:
	var t: Dictionary = mv.t
	for c in v.get_children():
		v.remove_child(c)
		c.queue_free()
	v.add_child(K.L("Your message", t.fh, 16, t.accent))
	var f := K.field(LineEdit.new(), t, 15, 9)
	f.name = "Words"
	f.max_length = Display.TEXT_MAX
	f.placeholder_text = "Pizza is here! Back in 20 min"
	f.text = words
	f.text_submitted.connect(func(s): d.show_message(s))
	v.add_child(K.HB(8, [K.expand(f), K.center_v(_btn(mv, "Show it", func(): d.show_message(f.text), true, "ShowIt"))]))
	var stay := []
	for s in STAYS:
		stay.append(_btn(mv, s[1], func():
			d.set_minutes(s[0])
			_rest(mv, v, d, f.text, drop), int(s[0]) == d.minutes, "Stay%d" % s[0]))
	v.add_child(_small(t, "A message stays for"))
	v.add_child(_flow(stay))
	v.add_child(_small(t, "Tap one to take it away" if drop else "Ready ones: one tap shows it"))
	var list: Array = Display.ready_ones()
	var chips := []
	for i in list.size():
		var w: String = list[i]
		chips.append(_btn(mv, w + ("  ×" if drop else ""), func():
			if drop:
				var left: Array = Display.ready_ones()
				left.erase(w)
				Display.set_ready_ones(left)
				_rest(mv, v, d, f.text, not left.is_empty())
			else:
				d.show_message(w), false, "Ready%d" % i))
	if drop:
		chips.append(_btn(mv, "Done", func(): _rest(mv, v, d, f.text), true, "ReadyDone"))
	else:
		chips.append(_btn(mv, "+ My words", func():
			var s := f.text.strip_edges()
			var have: Array = Display.ready_ones()
			if s == "":
				f.placeholder_text = "Write them here first"
				f.grab_focus()
			elif not (s in have) and have.size() < Display.READY_MAX:
				Display.set_ready_ones(have + [s])
				_rest(mv, v, d, f.text), false, "ReadyNew"))
		if not list.is_empty():
			chips.append(_btn(mv, "Take away…", func(): _rest(mv, v, d, f.text, true), false, "ReadyDrop"))
	v.add_child(_flow(chips))
	v.add_child(K.L("By itself", t.fh, 16, t.accent))
	for x in [["nat20", "A player's natural 20"], ["down", "A player goes down"]]:
		var yes: bool = Display.by_itself(x[0])
		var row := K.HB(9, [K.center_v(load("res://ui/rewards_log.gd")._tick(t, yes)), K.expand(K.center_v(K.L(x[1], t.fb, 14, t.text)))])
		row.name = "Self_" + str(x[0])
		row.mouse_filter = Control.MOUSE_FILTER_PASS
		K.on_tap(row, func():
			Display.set_by_itself(x[0], not yes)
			_rest(mv, v, d, f.text, drop))
		v.add_child(row)
	v.add_child(_small(t, "For 6 seconds, then what it showed before. A creature the players can't see is a \"?\" on it."))
	v.add_child(K.HB(8, [K.expand(K.gap(0)), _btn(mv, "Turn it off", d.put_away, false, "TurnOff")]))

# A small copy of the screen: the same words and pictures in the same places, in the app's letters.
static func copy(t: Dictionary, d: Node, wide: float) -> Control:
	var c := K.drawn(Vector2(wide, wide * 1.5), func(c: Control): _draw(c, t, d))
	c.name = "Copy"
	var tick := Timer.new()  # its clock
	tick.wait_time = 5
	tick.autostart = true
	tick.timeout.connect(c.queue_redraw)
	c.add_child(tick)
	return c

static func _draw(c: Control, t: Dictionary, d: Node) -> void:
	var k := c.size.x / 320.0
	var f: Dictionary = d.shown if d.on else {}
	var kind := str(f.get("show", ""))
	var look: Dictionary = d.colors()
	var bg := Color(str(look.bg))
	var box := Color(str(look.card))
	var gold := Color(str(look.accent))
	var ink := Color(str(look.text))
	var dim := Color(str(look.dim))
	var clock := Time.get_time_string_from_system().substr(0, 5)
	var line := func(s: String, y: float, font: Font, size: float, col: Color, x := 12.0, wide := 296.0, how := HORIZONTAL_ALIGNMENT_CENTER):
		var fs := int(size * k)
		while fs > 4 and font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > wide * k:
			fs -= 1
		c.draw_string(font, Vector2(x, y) * k, s, how, wide * k, fs, col)
	var glow := func(at: Vector2, r: float, col: Color, far: float):
		for i in 12:
			c.draw_circle(at * k, (r + far - i * far / 12.0) * k, Color(col, 0.03))
	var face := func(w: Dictionary, x: float, y: float, r: float, ring: Color):
		c.draw_circle(Vector2(x, y) * k, (r + (5.0 if r > 40 else 2.0)) * k, ring)
		var tex: Texture2D = d.texture_of(w)
		if tex != null:
			var ts := Vector2(tex.get_size())
			var side := minf(ts.x, ts.y)
			var o := Vector2((ts.x - side) / 2.0, (ts.y - side) * 0.25)
			var pts := K.frame_points("circle", Vector2(x, y) * k, r * k)
			var uvs := PackedVector2Array()
			for q in pts:
				uvs.append((o + (Vector2(0.5, 0.5) + (q - Vector2(x, y) * k) / (2.0 * r * k)) * side) / ts)
			c.draw_circle(Vector2(x, y) * k, r * k, Color8(30, 30, 44))
			c.draw_colored_polygon(pts, Color.WHITE, uvs, tex)
		else:
			c.draw_circle(Vector2(x, y) * k, r * k, Color(str(w.color)))
			var fs := maxi(5, int(r * (0.75 if r > 40 else 1.2) * k))
			c.draw_string(t.fh, Vector2((x - r) * k, y * k + fs * 0.36), str(w.letter), HORIZONTAL_ALIGNMENT_CENTER, 2 * r * k, fs, Color.WHITE)
	var card := func(r: Rect2, round_: float, fill: Color, edge: Color):
		var sb := StyleBoxFlat.new()
		sb.bg_color = fill
		sb.border_color = edge
		sb.set_border_width_all(1)
		sb.set_corner_radius_all(int(round_ * k))
		c.draw_style_box(sb, Rect2(r.position * k, r.size * k))
	var divider := func(y: float, half: float, col: Color):
		c.draw_line(Vector2(160 - half, y) * k, Vector2(150, y) * k, col, 1)
		c.draw_line(Vector2(170, y) * k, Vector2(160 + half, y) * k, col, 1)
		c.draw_colored_polygon(PackedVector2Array([Vector2(154, y) * k, Vector2(160, y - 6) * k, Vector2(166, y) * k, Vector2(160, y + 6) * k]), col)
	var die := func(x: float, y: float, r: float, col: Color):
		var out := []
		var tri := []
		for i in 6:
			out.append(Vector2(x + r * sin(PI * i / 3), y - r * cos(PI * i / 3)) * k)
		for i in 3:
			tri.append(Vector2(x + r * 0.62 * sin(TAU * i / 3), y - r * 0.62 * cos(TAU * i / 3)) * k)
		for i in 6:
			c.draw_line(out[i], out[(i + 1) % 6], col, 1, true)
		for i in 3:
			for to in [tri[(i + 1) % 3], out[i * 2], out[i * 2 - 1], out[(i * 2 + 1) % 6]]:
				c.draw_line(tri[i], to, col, 1, true)
	# The big one, its sides coloured in, as Pi2w/display.py die().
	var solid := func(x: float, y: float, r: float, col: Color):
		var at := func(far: float, i: int, of: int) -> Vector2:
			return Vector2(x + far * sin(TAU * i / of), y - far * cos(TAU * i / of)) * k
		var dark := bg if bg.get_luminance() < 0.5 else ink
		var sides := [[at.call(r * 0.7, 0, 3), at.call(r * 0.7, 1, 3), at.call(r * 0.7, 2, 3), 0.62]]
		var light := [[0.36, 0.46, 0.56], [0.22, 0.17, 0.26], [0.44, 0.40, 0.30]]
		for i in 3:
			var f0: Vector2 = at.call(r * 0.7, i, 3)
			sides.append([f0, at.call(r * 0.7, i + 1, 3), at.call(r, i * 2 + 1, 6), light[i][0]])
			sides.append([f0, at.call(r, i * 2, 6), at.call(r, i * 2 + 1, 6), light[i][1]])
			sides.append([f0, at.call(r, i * 2, 6), at.call(r, i * 2 - 1, 6), light[i][2]])
		for q in sides:
			c.draw_colored_polygon(PackedVector2Array([q[0], q[1], q[2]]), dark.lerp(col, q[3]))
			c.draw_polyline(PackedVector2Array([q[0], q[1], q[2], q[0]]), dark.lerp(col, 0.95), 1, true)
	c.draw_rect(Rect2(Vector2.ZERO, c.size), bg)
	match kind:
		"roll":
			var n := int(f.n)
			var col: Color = Color(str(look.bad)) if n == 1 else gold
			if n in [1, 20]:
				c.draw_rect(Rect2(Vector2.ZERO, c.size), bg.lerp(col, 0.12))
				glow.call(Vector2(160, 232), 120.0, col, 60.0)
			line.call("You rolled" if n > 0 else "The DM asks for a roll", 52.0, t.fh, 26.0, gold)
			solid.call(160.0, 232.0, 148.0, col)
			line.call(str(n) if n > 0 else "20", 280.0 if n > 0 else 257.0, t.fh, 104.0 if n > 0 else 58.0, Color.WHITE)
			if not (n > 1 and n < 20):
				line.call({0: "Tap to roll", 1: "Natural 1", 20: "Natural 20!"}[n], 438.0, t.fh, 34.0, col if n > 0 else ink)
		"turns":
			glow.call(Vector2(160, 138), 83.0, Color(str(f.now.color)), 50.0)
			line.call(clock, 27.0, t.fb, 18.0, dim, 14.0, 292.0, HORIZONTAL_ALIGNMENT_LEFT)
			line.call("Round %d" % int(f.round), 27.0, t.fb, 18.0, gold, 14.0, 292.0, HORIZONTAL_ALIGNMENT_RIGHT)
			face.call(f.now, 160.0, 138.0, 78.0, Color(str(f.now.color)))
			line.call(str(f.now.name), 282.0, t.fh, 40.0, ink)
			line.call("is up", 326.0, t.fb, 18.0, dim)
			for i in f.next.size():
				var y: float = 344 + i * 44
				card.call(Rect2(12, y, 296, 39), 10.0, box, gold if i == 0 else box.lerp(gold, 0.25))
				face.call(f.next[i], 38.0, y + 19, 13.0, box.lerp(ink, 0.8))
				line.call(str(f.next[i].name), y + 27, t.fb, 23.0, ink, 62.0, 175.0 if i == 0 else 235.0, HORIZONTAL_ALIGNMENT_LEFT)
				if i == 0:
					line.call("next", y + 26, t.fb, 18.0, gold, 200.0, 100.0, HORIZONTAL_ALIGNMENT_RIGHT)
		"message":
			card.call(Rect2(8, 8, 304, 464), 18.0, box, gold)
			line.call(str(f.title), 56.0, t.fh, 26.0, gold)
			divider.call(76.0, 70.0, gold)
			var fs := int(58 * k)
			while fs > 6 and t.fh.get_multiline_string_size(str(f.text), HORIZONTAL_ALIGNMENT_CENTER, 264 * k, fs).y > 320 * k:
				fs -= 1
			var h: float = t.fh.get_multiline_string_size(str(f.text), HORIZONTAL_ALIGNMENT_CENTER, 264 * k, fs).y
			c.draw_multiline_string(t.fh, Vector2(28 * k, 252 * k - h / 2.0 + t.fh.get_ascent(fs)), str(f.text), HORIZONTAL_ALIGNMENT_CENTER, 264 * k, fs, -1, ink)
			line.call(clock, 448.0, t.fb, 18.0, dim)
		"moment":
			var down := str(f.what) == "down"
			var col: Color = Color(str(look.bad)) if down else gold
			c.draw_rect(Rect2(Vector2.ZERO, c.size), bg.lerp(col, 0.12))
			glow.call(Vector2(160, 146), 83.0, col, 120.0)
			c.draw_rect(Rect2(Vector2(9, 9) * k, Vector2(302, 462) * k), col, false, 3 * k)
			face.call(f.who, 160.0, 146.0, 78.0, col)
			line.call(str(f.who.name), 300.0, t.fh, 38.0, ink)
			if down:
				divider.call(326.0, 70.0, col)
				line.call("is down!", 404.0, t.fh, 58.0, col)
			else:
				line.call("Natural", 338.0, t.fh, 26.0, col)
				die.call(160.0, 402.0, 56.0, col)
				line.call("20", 411.0, t.fh, 26.0, col)
		"clock":
			line.call(clock, 146.0, t.fh, 104.0, ink)
			divider.call(186.0, 110.0, gold)
			line.call(str(f.title), 226.0, t.fh, 26.0, gold)
			line.call(str(f.under), 254.0, t.fb, 18.0, dim)
			for i in f.who.size():
				var row: int = mini(3, f.who.size() - (i / 3) * 3)
				var x: float = 160 + ((i % 3) - (row - 1) / 2.0) * 96
				face.call(f.who[i], x, 312.0 + (i / 3) * 100, 32.0, bg.lerp(ink, 0.8))
				line.call(str(f.who[i].name), 366.0 + (i / 3) * 100, t.fb, 18.0, ink, x - 46, 92.0)
	c.draw_rect(Rect2(Vector2.ZERO, c.size), t.text2, false, 1.5 * K.S)
