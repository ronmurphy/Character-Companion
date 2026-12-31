# The DM's Rewards drawer (the user's pick, 2026-12-09: A of mockups/shots/app/rewards-options.png).
# It opens by itself when a fight ends (core/table_net.gd rewards_ready), down the right edge where
# History and Notes open (one at a time). For each fight not given out yet: what was beaten (ticked
# when down, with who did the most damage), XP for something else, who gets it (the players in the
# fight), the way to share the XP, the loot and who gets it; Give out, or Later (it stays here).
extends RefCounted

const K := preload("res://ui/kit.gd")
const TableNet := preload("res://core/table_net.gd")
const Rewards := preload("res://core/rewards.gd")
const Loot := preload("res://core/loot.gd")
const Bodies := preload("res://core/bodies.gd")
const ItemRules := preload("res://core/item_rules.gd")
const Edition := preload("res://core/edition.gd")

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
	for other in [["DisplayPage", "res://ui/display_page.gd"], ["NotesLog", "res://ui/notes_log.gd"], ["CombatLog", "res://ui/combat_log.gd"], ["LootPage", "res://ui/loot_page.gd"], ["NpcPage", "res://ui/npc_page.gd"]]:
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
		card.size = Vector2(w, mv.drawer_foot(right - w, right) - top)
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
	mv.strip_moved.connect(place)
	dim.tree_exiting.connect(func():
		if is_instance_valid(net) and net.rewards_changed.is_connected(fill):
			net.rewards_changed.disconnect(fill)
		for sig in [mv.resized, mv.strip_moved]:
			if sig.is_connected(place):
				sig.disconnect(place))

static func _fill(mv, v: VBoxContainer, net) -> void:
	var t: Dictionary = mv.t
	for c in v.get_children():
		v.remove_child(c)  # out at once, so the new rows keep their names
		c.queue_free()
	var close := K.L("✕", t.fb, 16, t.text2)
	K.on_tap(close, func():
		toggle(mv)
		mv._rebuild_bar())
	close.mouse_filter = Control.MOUSE_FILTER_STOP
	v.add_child(K.HB(8, [K.expand(K.L("Rewards", t.fh, 19, t.accent)), close]))
	var list: Array = net.rewards_open()
	var given: Array = net.rewards_given()
	var live: bool = net.claim is Dictionary and not net.claim.is_empty() and (net.claim.get("on", false) or not net.reward(str(net.claim.get("rid", ""))).is_empty())
	if live:
		_live(mv, v, net, net.claim)
		v.add_child(K.gap(10))
	if list.is_empty():
		v.add_child(K.L("Nothing waiting to give out." if given.size() or live else "Nothing waiting. When you end a fight, its rewards come here: what was beaten, the XP and the loot, for the players who were in it.",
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
	var cl: Dictionary = r.get("claim", {}) if r.get("claim") is Dictionary else {}
	for tk in cl.get("taken", []):
		items.append("%s (%s)" % [str(tk.get("item", "")), _name_of(r, str(tk.get("dev", "")))])
	if not cl.is_empty() and not cl.get("on", false):
		var rest := Loot.left(cl).map(func(x): return str(x.name) if int(x.qty) <= 1 else "%d × %s" % [int(x.qty), str(x.name)])
		if rest.size():
			items.append("left unclaimed: " + ", ".join(rest))
	return " · ".join(bits + items)

static func _given(mv, net, r: Dictionary) -> Control:
	var t: Dictionary = mv.t
	var id := str(r.id)
	var v := K.VB(6)
	var asking: bool = str(mv.get_meta("rw_ask", "")) == id
	if not asking:
		var head := K.VB(2, [K.L("%s · given out" % str(r.get("title", "A fight")), t.fb, 14, t.text), K.L(given_text(r), t.fb, 12, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})])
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
		net.reward_drop(r)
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
		if fo.get("up", false):
			# Still standing at the end: Fled, Surrendered or Still fighting, as End fight asked it.
			v.add_child(_stood(mv, r, fo, face, xp, changed))
			continue
		var row := _row(t, [K.center_v(face), K.expand(K.VB(0, [K.L(str(fo.name), t.fb, 14, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"clip": true}),
			K.L(sub, t.fb, 11, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})])), K.center_v(xp), K.center_v(_tick(t, fo.get("on", false)))])
		row.name = "Foe_" + str(fo.id)
		K.on_tap(row, func():
			fo["on"] = not fo.get("on", false)
			r["pool"] = Loot.refresh(r)  # what's in the claim follows what was beaten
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
		if not coins:
			var tp = _type_pick(mv, str(l.get("what", "")), func(nm: String):
				l["what"] = nm
				changed.call())
			if tp != null:
				v.add_child(tp)
	v.add_child(_adder(mv, r, "loot", "12 gp, Greataxe, 2 Potion of Healing", func(text: String, _n: int):
		for l in Rewards.parse_loot(text):
			r.loot.append(l)
		changed.call()))
	_pool(mv, v, net, r, devs)
	# Give out, or keep it for later (a rest, the end of the night). With loot in the claim, the
	# claim starts as it goes out, and the drawer stays open on it.
	var claiming: bool = not Loot.in_claim(r.get("pool", [])).is_empty() and devs.size() > 0
	var give_out := func():
		if net.give_reward(str(r.id)):
			var started: bool = claiming and net.claim_start(str(r.id))
			net.say("rewards", "Given out: XP and loot are on the players' sheets." + (" The loot claim has started." if started else ""), 15, {"reward": str(r.id)})
			if net.rewards_open().is_empty() and not started:
				toggle(mv)
			mv._rebuild_bar()
	var give: Control = mv._chip(K.L("Give out, then start the claim" if claiming else "Give out", t.fb, 15, t.bg.fill2, HORIZONTAL_ALIGNMENT_CENTER), give_out, true)
	give.name = "GiveOut"
	give.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var later: Control = mv._chip(K.L("Later", t.fb, 14, t.accent, HORIZONTAL_ALIGNMENT_CENTER), func():
		toggle(mv)
		mv._rebuild_bar())
	later.name = "Later"
	v.add_child(K.gap(4))
	v.add_child(_flow([give, later]))  # two lines on a phone: side by side they pushed the drawer off the screen (2026-12-24)
	if devs.is_empty():
		v.add_child(K.L("Nobody is ticked to get it.", t.fb, 12, t.danger))

# Chips that wrap onto more lines.
static func _flow(kids: Array) -> Control:
	var f := K.flow()
	for k in kids:
		f.add_child(k)
	return f

# "+ XP for something else" and "+ Add loot": a chip that opens a line to type in.
static func _adder(mv, r: Dictionary, kind: String, hint: String, done: Callable) -> Control:
	var t: Dictionary = mv.t
	var box := K.VB(6)
	var le := K.field(LineEdit.new(), t, 14, 8)
	le.placeholder_text = hint
	le.name = {"loot": "LootField", "claim": "ClaimField"}.get(kind, "XpWhat")
	var n: LineEdit = null  # the XP's box; loot has none
	if kind == "xp":
		n = K.field(LineEdit.new(), t, 14, 8)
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
	ok.name = {"loot": "LootAdd", "claim": "ClaimAdd"}.get(kind, "XpAdd")
	le.text_submitted.connect(func(_s): add.call())
	if n != null:
		n.text_submitted.connect(func(_s): add.call())
	var line := K.HB(6, [K.expand(le)] + ([n] if kind == "xp" else []) + [ok])
	line.visible = false
	var open: Control = mv._chip(K.L({"xp": "+ XP for something else", "claim": "+ Add to the claim"}.get(kind, "+ Add loot"), t.fb, 12, t.accent), func():
		line.visible = not line.visible
		if line.visible:
			le.grab_focus())
	open.name = {"xp": "AddXp", "claim": "AddClaim"}.get(kind, "AddLoot")
	box.add_child(K.HB(0, [open, K.expand(K.gap(0))]))
	box.add_child(line)
	return box

# ---------- the loot claim (core/loot.gd; the user's pick, 2026-12-12: mockups/shots/app/loot-claim-dm.png) ----------

static func _item_pic(t: Dictionary, art: String, sz: float, dim := false, nm := "") -> Control:
	var p := Loot.pic(art)
	if p == null:
		if nm == "":
			return K.gap(sz, sz)
		var no: Control = load("res://ui/loot_page.gd")._no_pic(t, nm, sz)  # its letter (the user's yes, 2026-12-14)
		if dim:
			no.modulate.a = 0.4
		return no
	var tr := TextureRect.new()
	tr.texture = p
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.custom_minimum_size = Vector2(sz, sz) * K.S
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if dim:
		tr.modulate.a = 0.4
	return tr

# One that was still standing when the fight ended (core/bodies.gd FATES): the DM can change their mind.
static func _stood(mv, r: Dictionary, fo: Dictionary, face: Control, xp: Control, changed: Callable) -> Control:
	var t: Dictionary = mv.t
	var fate := str(fo.get("fate", ""))
	var says: String = {"fled": "got away: XP, its loot went with it", "surrendered": "XP and its loot"}.get(fate, "nothing for it")
	var chips := K.HB(5)
	var net = TableNet.running(mv.get_tree())
	for x in Bodies.FATES:
		var k: String = x[0]
		var c: Control = mv._pick_chip(str(x[1]), fate == k, func():
			Rewards.set_fate(fo, k)
			# Fled: off the map. Not fled after all: back where it stood.
			if k == "fled":
				net.fled_keep(net.tokens_off([str(fo.id)]))
			else:
				net.fled_back(fo)
			r["pool"] = Loot.refresh(r)
			changed.call())
		c.name = "Fate_%s_%s" % [str(fo.id), k if k != "" else "fighting"]
		c.mouse_filter = Control.MOUSE_FILTER_STOP
		chips.add_child(c)
	var box := _row(t, [K.expand(K.VB(5, [K.HB(8, [K.center_v(face), K.expand(K.VB(0, [K.L(str(fo.name), t.fb, 14, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"clip": true}),
		K.L(says, t.fb, 11, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})])), K.center_v(xp)]), chips]))])
	if fate == "fled" and net.fled_here(fo):
		var back := K.L("Put it back on the map", t.fb, 12, t.accent)
		back.name = "FledBack_" + str(fo.id)
		back.mouse_filter = Control.MOUSE_FILTER_STOP
		K.on_tap(back, func():
			net.fled_back(fo)
			changed.call())
		chips.get_parent().add_child(back)
	box.name = "Foe_" + str(fo.id)
	return box

# Before Give out: what's in the claim. Ticks; how many of a stack; another random drop; more.
static func _pool(mv, v: VBoxContainer, net, r: Dictionary, devs: Array) -> void:
	var t: Dictionary = mv.t
	var changed := func(): net.reward_changed()
	if not (r.get("pool") is Array):
		r["pool"] = Loot.build(r)  # a record from before the claim
	var pool: Array = r.pool
	v.add_child(K.HB(4, [K.L("LOOT CLAIM", t.fb, 11, t.accent), K.L("· players take turns", t.fb, 11, t.text2)]))
	var dr := Loot.drops_for(Loot.beaten_n(r))
	var what := "What they carried" + (", and %s" % _and_drops(dr) if int(dr.common) + int(dr.uncommon) > 0 else "") + ". Untick what isn't there."
	if pool.is_empty():
		what = "Nothing carried that the rules name (beasts carry nothing; 1 random common drop comes for every 3 beaten). Add some if you like."
	v.add_child(K.L(what, t.fb, 11, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	for e in pool:
		var on: bool = e.get("on", false)
		var n := int(e.get("qty", 1))
		var nm := K.L(("%d × %s" % [n, str(e.name)]) if n > 1 else str(e.name), t.fb, 14, t.text if on else t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"clip": true})
		var words := K.expand(K.VB(0, [nm, K.L(str(e.get("src", "")), t.fb, 11, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"clip": true})]))
		var tick := _tick(t, on)
		tick.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var kids: Array = [K.center_v(tick), K.center_v(_item_pic(t, str(e.get("art", "")), 30, not on, str(e.name))), words]
		if on and str(e.get("kind", "")) == "drop":
			var k := str(e.k)
			var again: Control = mv._chip(K.L("Roll another", t.fb, 12, t.text), func():
				Loot.reroll(pool, k)
				changed.call())
			again.name = "Reroll_" + k
			kids.append(K.center_v(again))
		elif on and int(e.get("of", 1)) > 1:
			var less := K.L("−", t.fb, 16, t.accent)
			var more := K.L("+", t.fb, 16, t.accent)
			for b in [[less, -1], [more, 1]]:
				var d: int = b[1]
				b[0].mouse_filter = Control.MOUSE_FILTER_STOP
				K.on_tap(b[0], func():
					e["qty"] = clampi(int(e.qty) + d, 1, int(e.of))
					changed.call())
			less.name = "Less_" + str(e.k)
			more.name = "More_" + str(e.k)
			kids.append(K.center_v(K.P({"fill": t.bg.fill2, "radius": 12, "border": Color(t.text, 0.15), "bw": 1.0},
				K.HB(8, [less, K.center_v(K.L("%d of %d" % [n, int(e.of)], t.fb, 12, t.text)), more]), [8, 2, 8, 2])))
		var row := _row(t, kids)
		row.name = "Pool_" + str(e.k)
		row.mouse_filter = Control.MOUSE_FILTER_STOP
		K.on_tap(row, func():
			e["on"] = not e.get("on", false)
			changed.call())
		v.add_child(row)
		if on:
			var tp = _type_pick(mv, str(e.name), func(nm: String):
				e["name"] = nm
				changed.call())
			if tp != null:
				v.add_child(tp)
	v.add_child(_adder(mv, r, "claim", "Longsword, 2 Potion of Healing", func(text: String, _n: int):
		Loot.add(pool, text)
		changed.call()))
	# This map's loot tables (ui/loot_page.gd): a roll of one into the claim (its coins to the loot).
	var MapPrep = load("res://core/map_prep.gd")
	var tables: Array = MapPrep.loot_tables(mv.current()) if mv.has_method("current") else []
	if tables.size():
		var kids: Array = [K.center_v(K.L("Roll a table:", t.fb, 12, t.text2))]
		for lt in tables:
			var c: Control = mv._chip(K.L(str(lt.name), t.fb, 12, t.accent), func():
				var said: String = Loot.add_roll(r, MapPrep.roll_loot(lt, null, Edition.of(mv.ch) if mv.ch is Dictionary else ""), str(lt.name))
				mv.map_note("%s: %s." % [str(lt.name), said], Callable(), 5.0)
				changed.call())
			c.name = "RollTable_" + str(lt.id)
			kids.append(c)
		v.add_child(_flow(kids))
	if devs.size() and not Loot.in_claim(pool).is_empty():
		var names := devs.map(func(d): return _name_of(r, d))
		v.add_child(K.L("Order: %s (initiative), turning round each round." % " › ".join(names), t.fb, 11, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))

# An item whose damage type (or giant) is the DM's to pick (core/item_rules.gd choices): a row of
# chips under it, and Roll d10 for the rules' damage type table; the pick goes in its name
# ("Ring of Resistance (Fire)"), which the player's sheet reads. null when there's nothing to pick.
static func _type_pick(mv, name: String, done: Callable):
	var picks: Array = ItemRules.choices(name)
	if picks.is_empty():
		return null
	var t: Dictionary = mv.t
	var kids: Array = [K.center_v(K.L("Its type, your pick:" if picks.size() == 10 else ("Which giant?" if picks == ItemRules.GIANT_PICKS else "Its type:"), t.fb, 12, t.accent))]
	for p in picks:
		var c: Control = mv._chip(K.L(str(p), t.fb, 12, t.text), done.bind(ItemRules.with_pick(name, str(p))))
		c.name = "Type_" + str(p)
		kids.append(c)
	if picks.size() == 10:  # the rules' d10 table, in PICK_TYPES' order
		var roll: Control = mv._chip(K.L("Roll d10", t.fb, 12, t.accent), func():
			done.call(ItemRules.with_pick(name, str(picks[randi_range(0, 9)]))))
		roll.name = "TypeRoll"
		kids.append(roll)
	return _flow(kids)

static func _and_drops(dr: Dictionary) -> String:
	var bits := []
	if int(dr.common) > 0:
		bits.append("%d random common drop%s (1 per 3 beaten)" % [int(dr.common), "" if int(dr.common) == 1 else "s"])
	if int(dr.uncommon) > 0:
		bits.append("%d uncommon (1 per 6)" % int(dr.uncommon))
	return " and ".join(bits)

# During the claim (and after it): whose turn, Skip, what's left, what happened, End looting.
static func _live(mv, v: VBoxContainer, net, c: Dictionary) -> void:
	var t: Dictionary = mv.t
	var r: Dictionary = net.reward(str(c.get("rid", "")))
	var on: bool = c.get("on", false)
	v.add_child(K.HB(8, [K.expand(K.L("LOOT CLAIM · %s" % str(r.get("title", "this fight")), t.fb, 11, t.accent)),
		K.L("round %d" % int(c.get("round", 1)) if on else "over", t.fb, 11, t.text2)]))
	v.add_child(K.L("1 claim each, on their own turn only.", t.fb, 11, t.text2))
	var here := {}
	for pl in net.players():
		if not pl.get("away", false):
			here[str(pl.get("id", ""))] = true
	if on:
		var order := Loot.round_order(c)
		for i in order.size():
			var dev := str(order[i])
			var now := i == int(c.at)
			var state := "waiting"
			if i < int(c.at):
				var got := (c.get("taken", []) as Array).filter(func(tk): return str(tk.dev) == dev and int(tk.round) == int(c.round))
				state = ("took " + str(got[-1].item)) if got.size() else "passed"
			elif now:
				state = "choosing now…"
			elif i == int(c.at) + 1:
				state = "next"
			if not here.has(dev):
				state += " · away"
				if now and str(c.get("away_turn", "")) == Loot.turn_key(c) and c.has("away_at"):
					var tm := Time.get_datetime_dict_from_unix_time(int(float(c.away_at) + float(c.get("away_s", 60))) + int(Time.get_time_zone_from_system().get("bias", 0)) * 60)
					state += ": skipped at %02d:%02d if not back" % [int(tm.hour), int(tm.minute)]
			var kids: Array = [K.expand(K.VB(0, [K.L(str(c.names.get(dev, "?")), t.fb, 14, t.text), K.L(state, t.fb, 11, t.accent if now else t.text2)]))]
			if now:
				var skip: Control = mv._chip(K.L("Skip", t.fb, 13, t.text), func(): net.claim_op({"op": "skip"}))
				skip.name = "ClaimSkip"
				kids.append(K.center_v(skip))
			var row := K.P({"fill": Color(t.accent, 0.12) if now else Color(t.text, 0.05), "radius": 8, "border": t.accent if now else Color(0, 0, 0, 0), "bw": 1.2 if now else 0.0},
				K.HB(8, kids), [8, 6, 8, 6])
			v.add_child(row)
		v.add_child(K.L("Skip passes their turn (not paying attention, or fallen in the fight). Someone whose phone drops off is skipped after a minute; with the screen off, after 3.", t.fb, 11, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
		var nxt: Array = (c.order as Array).duplicate()
		if int(c.round) % 2 == 1:
			nxt.reverse()
		v.add_child(K.L("Round %d turns round: %s" % [int(c.round) + 1, " › ".join(nxt.map(func(d): return str(c.names.get(d, "?"))))], t.fb, 11, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	var rest := Loot.left(c)
	v.add_child(_label(t, ("LEFT · %d" % Loot.left_count(c)) if on else ("LEFT UNCLAIMED · %d" % Loot.left_count(c))))
	if rest.size():
		var pics := []
		for x in rest:
			var q := int(x.qty)
			var tile := K.VB(0, [K.center(_item_pic(t, str(x.get("art", "")), 34, false, str(x.name))), K.L(("%d × %s" % [q, str(x.name)]) if q > 1 else str(x.name), t.fb, 10, t.text2, HORIZONTAL_ALIGNMENT_CENTER, {"wrap": true})])
			tile.custom_minimum_size.x = 62 * K.S
			pics.append(tile)
		v.add_child(_flow(pics))
	else:
		v.add_child(K.L("Nothing: it was all claimed.", t.fb, 12, t.text2))
	v.add_child(_label(t, "WHAT HAPPENED"))
	for x in (c.get("log", []) as Array).slice(-8):
		var tm := Time.get_datetime_dict_from_unix_time(int(float(x.get("at", 0))) + int(Time.get_time_zone_from_system().get("bias", 0)) * 60)
		v.add_child(K.L("%02d:%02d  %s" % [int(tm.hour), int(tm.minute), str(x.get("text", ""))], t.fb, 11, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	if on:
		var stop := K.P({"fill": Color(0, 0, 0, 0), "radius": 14, "border": t.danger, "bw": 1.5}, K.L("End looting", t.fb, 14, t.danger, HORIZONTAL_ALIGNMENT_CENTER), [12, 6, 12, 6])
		stop.name = "EndLooting"
		stop.mouse_filter = Control.MOUSE_FILTER_STOP
		K.on_tap(stop, func(): net.claim_op({"op": "end"}))
		v.add_child(K.gap(2))
		v.add_child(stop)
		v.add_child(K.L("It also ends by itself after a full round where everyone passes. What's left shows under Given out tonight.", t.fb, 11, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
