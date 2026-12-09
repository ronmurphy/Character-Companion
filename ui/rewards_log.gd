# The DM's Rewards drawer (the user's pick, 2026-12-09: A of mockups/shots/app/rewards-options.png).
# It opens by itself when a fight ends (core/table_net.gd rewards_ready), down the right edge where
# History and Notes open (one at a time). For each fight not given out yet: what was beaten (ticked
# when down, with who did the most damage), XP for something else, who gets it (the players in the
# fight), the way to share the XP, the loot and who gets it; Give out, or Later (it stays here).
extends RefCounted

const K := preload("res://ui/kit.gd")
const TableNet := preload("res://core/table_net.gd")
const Rewards := preload("res://core/rewards.gd")

static func is_open(mv) -> bool:
	return mv.get_node_or_null("RewardsLog") != null

# open_only: open it if it's shut, leave it if it's open (a fight just ended).
static func toggle(mv, open_only := false) -> void:
	var have = mv.get_node_or_null("RewardsLog")
	if have != null:
		if open_only:
			return
		have.name = "RewardsLogClosing"
		have.queue_free()
		return
	var net = TableNet.running(mv.get_tree())
	if net == null:
		return
	for other in [["NotesLog", "res://ui/notes_log.gd"], ["CombatLog", "res://ui/combat_log.gd"]]:
		if mv.get_node_or_null(other[0]) != null:
			load(other[1]).toggle(mv)  # one drawer at a time
	var t: Dictionary = mv.t
	var dim := Control.new()
	dim.name = "RewardsLog"
	K.full(dim)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var w := minf(380 * K.S, maxf(290 * K.S, mv.size.x * 0.45))
	var top := 52.0 * K.S
	var inner := K.VB(6)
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
	var fill := func():
		if is_instance_valid(inner):
			_fill(mv, inner, net)
	fill.call()
	net.rewards_changed.connect(fill)
	mv.resized.connect(place)
	dim.tree_exiting.connect(func():
		if is_instance_valid(net) and net.rewards_changed.is_connected(fill):
			net.rewards_changed.disconnect(fill)
		if mv.resized.is_connected(place):
			mv.resized.disconnect(place))

static func _fill(mv, v: VBoxContainer, net) -> void:
	var t: Dictionary = mv.t
	for c in v.get_children():
		c.queue_free()
	var close := K.L("✕", t.fb, 16, t.text2)
	K.on_tap(close, func():
		toggle(mv)
		mv._rebuild_bar())
	close.mouse_filter = Control.MOUSE_FILTER_STOP
	v.add_child(K.HB(8, [K.expand(K.L("Rewards", t.fh, 19, t.accent)), close]))
	var list: Array = net.rewards_open()
	var given: Array = net.rewards_given()
	if list.is_empty():
		v.add_child(K.L("Nothing waiting to give out." if given.size() else "Nothing waiting. When you end a fight, its rewards come here: what was beaten, the XP and the loot, for the players who were in it.",
			t.fb, 13, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	list.reverse()
	for i in list.size():
		if i > 0:
			v.add_child(K.gap(10))
		_one(mv, v, net, list[i])
	# Given out tonight: Take back, with a question first (D of mockups/shots/app/rewards-undo-options.png).
	if given.size():
		v.add_child(K.gap(12))
		v.add_child(_label(t, "GIVEN OUT TONIGHT"))
		for r in given.slice(0, 6):
			v.add_child(_given(mv, net, r))

# What a record gave: "Cuprum 250 XP · Eri 250 XP · 12 gp · Potion of Healing".
static func given_text(r: Dictionary) -> String:
	var bits := []
	var coins := {}
	var items := []
	for dev in r.get("sent", {}):
		var p: Dictionary = r.sent[dev]
		bits.append("%s %d XP" % [_name_of(r, str(dev)), int(p.get("xp", 0))] if str(r.get("way", "")) != "milestone" else _name_of(r, str(dev)))
		if p.get("coins") is Dictionary:
			Rewards.add_coins(coins, p.coins)
		for it in p.get("items", []):
			items.append(str(it.get("name", "")) if int(it.get("qty", 1)) <= 1 else "%d × %s" % [int(it.qty), str(it.name)])
	if not coins.is_empty():
		bits.append(Rewards.coins_text(coins))
	return " · ".join(bits + items)

static func _given(mv, net, r: Dictionary) -> Control:
	var t: Dictionary = mv.t
	var id := str(r.id)
	var v := K.VB(6)
	var asking: bool = str(mv.get_meta("rw_ask", "")) == id
	var head := K.VB(2, [K.L("%s · given out" % str(r.get("title", "A fight")), t.fb, 14, t.text), K.L(given_text(r), t.fb, 12, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})])
	if not asking:
		var tb: Control = mv._chip(K.L("Take back", t.fb, 13, t.text), func():
			mv.set_meta("rw_ask", id)
			net.rewards_changed.emit())
		tb.name = "TakeBack"
		v.add_child(K.HB(8, [K.expand(head), K.center_v(tb)]))
		return _row_box(t, v, false)
	v.add_child(K.L("Take back the %s spoils?" % str(r.get("title", "")).replace("Fight · ", ""), t.fh, 16, t.text))
	var names: Array = (r.get("sent", {}) as Dictionary).keys().map(func(d): return _name_of(r, str(d)))
	v.add_child(K.L("%s. It comes off %s; then you can fix it and give it out again." % [given_text(r), "their sheet" if names.size() == 1 else "their sheets"],
		t.fb, 13, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	var no: Control = mv._chip(K.L("Not yet", t.fb, 13, t.text), func():
		mv.remove_meta("rw_ask")
		net.rewards_changed.emit())
	var yes := K.P({"fill": t.danger, "radius": 14}, K.L("Take back", t.fb, 13, t.bg.fill2), [12, 5, 12, 5])
	yes.name = "TakeBackYes"
	yes.mouse_filter = Control.MOUSE_FILTER_STOP
	K.on_tap(yes, func():
		mv.remove_meta("rw_ask")
		net.take_back_reward(id)
		mv._rebuild_bar())
	v.add_child(K.HB(8, [no, yes]))
	return _row_box(t, v, true)

static func _row_box(t: Dictionary, inner: Control, warn: bool) -> Control:
	return K.P({"fill": Color(t.text, 0.05), "radius": 8, "border": Color(t.danger, 0.8) if warn else Color(0, 0, 0, 0), "bw": 1.5 if warn else 0.0}, inner, [10, 8, 10, 8])

static func _label(t: Dictionary, s: String) -> Control:
	return K.L(s, t.fb, 11, t.text2)

static func _name_of(r: Dictionary, dev: String) -> String:
	for w in r.get("who", []):
		if str(w.dev) == dev:
			return str(w.name)
	return "?"

static func _tick(t: Dictionary, on: bool) -> Control:
	return K.drawn(Vector2(18, 18), func(c: Control):
		var rr := Rect2(Vector2(1, 1) * K.S, c.size - Vector2(2, 2) * K.S)
		if on:
			c.draw_rect(rr, t.accent)
			c.draw_polyline(PackedVector2Array([rr.position + rr.size * Vector2(0.22, 0.52), rr.position + rr.size * Vector2(0.42, 0.72),
				rr.position + rr.size * Vector2(0.78, 0.28)]), t.bg.fill2, 2.4 * K.S, true)
		else:
			c.draw_rect(rr, t.accent, false, 1.6 * K.S))

static func _row(t: Dictionary, kids: Array) -> PanelContainer:
	return K.P({"fill": Color(t.text, 0.05), "radius": 8}, K.HB(8, kids), [8, 6, 8, 6])

static func _one(mv, v: VBoxContainer, net, r: Dictionary) -> void:
	var t: Dictionary = mv.t
	var changed := func(): net.reward_changed()
	var away := K.L("Throw away", t.fb, 12, t.text2)
	away.mouse_filter = Control.MOUSE_FILTER_STOP
	K.on_tap(away, func():
		net.rewards().erase(r)
		net.reward_changed()
		mv._rebuild_bar())
	v.add_child(K.HB(8, [K.expand(K.L(str(r.get("title", "A fight")), t.fh, 16, t.text)), K.center_v(away)]))
	var devs: Array = r.who.filter(func(w): return w.get("on", true)).map(func(w): return str(w.dev))
	# What was beaten: ticked when down; a tap ticks or unticks (it fled, it surrendered).
	v.add_child(_label(t, "BEATEN"))
	for fo in r.get("foes", []):
		var dmg: Dictionary = fo.get("dmg", {})
		var total := 0
		for k in dmg:
			total += int(dmg[k])
		var tops: Array = Rewards.top(fo, devs)
		var sub := "no damage from the players on record"
		if not tops.is_empty():
			sub = "most damage: %s (%d of %d)" % [" & ".join(tops.map(func(d): return _name_of(r, d))), int(dmg[tops[0]]), total]
		var pic: Texture2D = mv.monster_pic(str(fo.get("art", "")))
		var face: Control = K.framed(pic, 32, "circle", t) if pic != null else K.portrait(str(fo.name), 32, t, null, "")
		var xp := K.L("%d XP" % int(fo.get("xp", 0)), t.fb, 13, t.text if fo.get("on", false) else t.text2)
		var row := _row(t, [K.center_v(face), K.expand(K.VB(0, [K.L(str(fo.name), t.fb, 14, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"clip": true}),
			K.L(sub, t.fb, 11, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})])), K.center_v(xp), K.center_v(_tick(t, fo.get("on", false)))])
		row.name = "Foe_" + str(fo.id)
		K.on_tap(row, func():
			fo["on"] = not fo.get("on", false)
			changed.call())
		row.mouse_filter = Control.MOUSE_FILTER_STOP
		v.add_child(row)
	for x in r.get("extra", []):
		var del := K.L("✕", t.fb, 13, t.text2)
		del.mouse_filter = Control.MOUSE_FILTER_STOP
		K.on_tap(del, func():
			r.extra.erase(x)
			changed.call())
		v.add_child(_row(t, [K.expand(K.L(str(x.what), t.fb, 14, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})),
			K.center_v(K.L("%d XP" % int(x.xp), t.fb, 13, t.text)), K.center_v(del)]))
	v.add_child(_adder(mv, r, "xp", "What for (a quest, talked down, a clever plan)", func(text: String, n: int):
		r.extra.append({"what": text if text != "" else "Something else", "xp": n})
		changed.call()))
	# Who gets it: the players in the fight; a tap leaves one out (gone home early).
	v.add_child(_label(t, "WHO GETS IT"))
	var whos := []
	for w in r.get("who", []):
		var on: bool = w.get("on", true)
		var flip := func():
			w["on"] = not w.get("on", true)
			changed.call()
		var c: Control = mv._chip(K.L(str(w.name), t.fb, 12, t.bg.fill2 if on else t.text2), flip, on)
		c.name = "Who_" + str(w.dev)
		whos.append(c)
	v.add_child(_flow(whos))
	# The XP: the way it's shared, and what each one gets.
	var way := str(r.get("way", "split"))
	v.add_child(_label(t, "XP · %d" % Rewards.total_xp(r)))
	var ways := []
	for wy in Rewards.WAYS:
		var on: bool = way == wy[0]
		var pick_way := func():
			r["way"] = wy[0]
			changed.call()
		var c: Control = mv._chip(K.L(wy[1], t.fb, 12, t.bg.fill2 if on else t.text), pick_way, on)
		c.name = "Way_" + str(wy[0])
		ways.append(c)
	v.add_child(_flow(ways))
	var share: Dictionary = Rewards.shares(r)
	if way == "milestone":
		v.add_child(K.L("No XP: you say when everyone levels up.", t.fb, 12, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	else:
		var most := 1
		for d in share:
			most = maxi(most, int(share[d]))
		for d in devs:
			var n := int(share.get(d, 0))
			var bar := K.drawn(Vector2(0, 8), func(c: Control):
				c.draw_rect(Rect2(Vector2.ZERO, c.size), Color(t.text, 0.08))
				c.draw_rect(Rect2(Vector2.ZERO, Vector2(c.size.x * n / most, c.size.y)), t.accent))
			bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			var nm := K.L(_name_of(r, d), t.fb, 13, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"clip": true})
			nm.custom_minimum_size.x = 80 * K.S
			var xl := K.L("%d XP" % n, t.fb, 13, t.text, HORIZONTAL_ALIGNMENT_RIGHT)
			xl.custom_minimum_size.x = 64 * K.S
			v.add_child(K.HB(8, [nm, K.center_v(bar), xl]))
	# The loot: coins split between the party (or to one), an item to one player.
	v.add_child(_label(t, "LOOT"))
	for l in r.get("loot", []):
		var coins: bool = l.get("coins") is Dictionary and not l.coins.is_empty()
		var to := str(l.get("to", ""))
		if not coins and not (to in devs) and devs.size():
			l["to"] = devs[0]
			to = devs[0]
		var who_s := "The party (split)" if coins and to == "party" else _name_of(r, to)
		var pick: Control = mv._chip(K.L(who_s + " ▾", t.fb, 12, t.text), func():
			# The next one: the party (coins), then each player in turn.
			var order: Array = (["party"] if coins else []) + devs
			var at := order.find(str(l.get("to", "")))
			l["to"] = order[(at + 1) % order.size()] if order.size() else ""
			changed.call())
		pick.name = "LootTo"
		var del := K.L("✕", t.fb, 13, t.text2)
		del.mouse_filter = Control.MOUSE_FILTER_STOP
		K.on_tap(del, func():
			r.loot.erase(l)
			changed.call())
		var what := str(l.get("what", "")) if coins or int(l.get("qty", 1)) <= 1 else "%d × %s" % [int(l.qty), str(l.what)]
		v.add_child(_row(t, [K.expand(K.L(what, t.fb, 14, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})), K.center_v(pick), K.center_v(del)]))
	v.add_child(_adder(mv, r, "loot", "12 gp, Greataxe, 2 Potion of Healing", func(text: String, _n: int):
		for l in Rewards.parse_loot(text):
			r.loot.append(l)
		changed.call()))
	# Give out, or keep it for later (a rest, the end of the night).
	var give_out := func():
		if net.give_reward(str(r.id)):
			net.say("rewards", "Given out: XP and loot are on the players' sheets.", 15, {"reward": str(r.id)})
			if net.rewards_open().is_empty():
				toggle(mv)
			mv._rebuild_bar()
	var give: Control = mv._chip(K.L("Give out", t.fb, 15, t.bg.fill2, HORIZONTAL_ALIGNMENT_CENTER), give_out, true)
	give.name = "GiveOut"
	give.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var later: Control = mv._chip(K.L("Later", t.fb, 14, t.accent, HORIZONTAL_ALIGNMENT_CENTER), func():
		toggle(mv)
		mv._rebuild_bar())
	later.name = "Later"
	v.add_child(K.gap(4))
	v.add_child(K.HB(8, [give, later]))
	if devs.is_empty():
		v.add_child(K.L("Nobody is ticked to get it.", t.fb, 12, t.danger))

# Chips that wrap onto more lines.
static func _flow(kids: Array) -> Control:
	var f := HFlowContainer.new()
	f.add_theme_constant_override("h_separation", int(6 * K.S))
	f.add_theme_constant_override("v_separation", int(6 * K.S))
	for k in kids:
		f.add_child(k)
	return f

# "+ XP for something else" and "+ Add loot": a chip that opens a line to type in.
static func _adder(mv, r: Dictionary, kind: String, hint: String, done: Callable) -> Control:
	var t: Dictionary = mv.t
	var box := K.VB(6)
	var le := K.field(LineEdit.new(), t, 14, 8)
	le.placeholder_text = hint
	le.name = "LootField" if kind == "loot" else "XpWhat"
	var n := K.field(LineEdit.new(), t, 14, 8)
	n.placeholder_text = "XP"
	n.name = "XpN"
	n.custom_minimum_size.x = 70 * K.S
	var add := func():
		if kind == "xp":
			var x := int(n.text.strip_edges()) if n.text.strip_edges().is_valid_int() else 0
			if x <= 0:
				return
			done.call(le.text.strip_edges().substr(0, 80), x)
		elif le.text.strip_edges() != "":
			done.call(le.text.strip_edges().substr(0, 300), 0)
	var ok: Control = mv._chip(K.L("Add", t.fb, 13, t.bg.fill2), add, true)
	ok.name = "LootAdd" if kind == "loot" else "XpAdd"
	le.text_submitted.connect(func(_s): add.call())
	n.text_submitted.connect(func(_s): add.call())
	var line := K.HB(6, [K.expand(le)] + ([n] if kind == "xp" else []) + [ok])
	line.visible = false
	var open: Control = mv._chip(K.L("+ XP for something else" if kind == "xp" else "+ Add loot", t.fb, 12, t.accent), func():
		line.visible = not line.visible
		if line.visible:
			le.grab_focus())
	open.name = "AddXp" if kind == "xp" else "AddLoot"
	box.add_child(K.HB(0, [open, K.expand(K.gap(0))]))
	box.add_child(line)
	return box
