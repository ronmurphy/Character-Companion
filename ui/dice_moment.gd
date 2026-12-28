# A dice skin earned (core/dice_feats.gd): the moment. The player's own rolls at a table are counted
# here, and when one earns a skin, a card comes as the dice lie still, "New skin: Dragon scale", Wear
# it or Later; History gets a line; and the others' maps show it for 3 seconds, once that turn is over
# (the user's picks, 2026-12-21: D of mockups/shots/app/dice-rewards-options.jpg). The app's dice and
# typed real ones count; monsters', the agent's and the tour's practice don't. So does treasure: the
# DM's rewards, a thing claimed, and coins the player takes in with Receive.
extends RefCounted

const K := preload("res://ui/kit.gd")
const Feats := preload("res://core/dice_feats.gd")
const Looks := preload("res://core/dice_looks.gd")
const DicePic := preload("res://ui/dice_pic.gd")
const Themes := preload("res://ui/themes.gd")
const TableNet := preload("res://core/table_net.gd")

const BANNER_S := 3.0
const SAVE_S := 8.0  # the counts go to the disk this long after a roll: writing a character stops an old tablet
const HOLD_S := 180.0  # a turn longer than this doesn't hold the banner back any more

# ---------- what counts ----------

# The table this character is rolling at, or null: its rolls don't count (no table, the tour's
# practice, another character's sheet open).
static func table(tree: SceneTree, ch: Dictionary) -> Node:
	var net = TableNet.running(tree) if tree != null else null
	if net == null or net.role == "" or TableNet.is_dm_profile(ch) or not (net.ch is Dictionary) or str(net.ch.get("id", "")) != str(ch.get("id", "?")):
		return null
	return net if load("res://ui/tour.gd").running(tree) == null else null

# hand: whose dice are on their way (ui/dice_hand.gd): the card waits for them; null: it doesn't.
static func d20(tree: SceneTree, ch: Dictionary, hand, d: int, kind: String, spell := false) -> void:
	var net = table(tree, ch)
	if net != null and d >= 1 and d <= 20:
		_counted(tree, ch, hand, Feats.d20(ch, d, kind, spell, str(net.fight.get("id", "")) if net.in_fight() else ""))

static func damage(tree: SceneTree, ch: Dictionary, hand, dice: Array, weapon := 0) -> void:
	if table(tree, ch) != null:
		_counted(tree, ch, hand, Feats.damage(ch, dice, weapon))

# Coins and things that came at a table (by -1: the DM took them back). True when they were counted.
static func loot(tree: SceneTree, ch: Dictionary, coins: Dictionary, things := 0, by := 1) -> bool:
	if (coins.is_empty() and things == 0) or table(tree, ch) == null:
		return false
	_counted(tree, ch, null, Feats.loot(ch, coins, things, by))
	return true

static var _kills := {}  # the hits counted as a last blow, by the line's id

# A line of the history, new or changed: a monster this player's hit brought to 0, or didn't after all
# (the DM's Undo).
static func line(net, e: Dictionary) -> void:
	if str(e.get("k", "")) != "hit" or e.get("monster", false) != true or str(e.get("by_dev", "")) != net.device_id() or not net.is_inside_tree() or net.line_age(e) > 900.0:
		return
	if table(net.get_tree(), net.ch) == null:
		return
	var id := str(e.get("id", ""))
	var down: bool = e.get("down", false) == true and e.get("undone", false) != true
	if down == _kills.has(id):
		return
	if down:
		_kills[id] = true
	else:
		_kills.erase(id)
	_counted(net.get_tree(), net.ch, null, Feats.kill(net.ch, 1 if down else -1))

static func _counted(tree: SceneTree, ch: Dictionary, hand, won: Array) -> void:
	_save_soon(tree, ch)
	# One another character here earned before: this one's too now, with no fuss.
	var before := Feats.here()
	var fresh := won.filter(func(i): return not (i in before))
	Feats.share(won)
	if fresh.is_empty():
		return
	(func():  # the dice are thrown at the end of this frame
		if hand != null:
			hand.then(_won.bind(tree, ch, fresh, true))
		else:
			_won(tree, ch, fresh)).call_deferred()

static var _due := {}  # characters with counts not on the disk yet: id → when

static func _save_soon(tree: SceneTree, ch: Dictionary) -> void:
	var id := str(ch.get("id", ""))
	var first := not _due.has(id)
	_due[id] = Time.get_ticks_msec()
	if first:
		_save_when_quiet(tree, ch, id)

static func _save_when_quiet(tree: SceneTree, ch: Dictionary, id: String) -> void:
	while _due.has(id) and Time.get_ticks_msec() - int(_due[id]) < SAVE_S * 1000:
		await tree.create_timer(1.0).timeout
	if _due.has(id):
		save(tree, ch)

# Kept: by its sheet, or the table when no sheet is open.
static func save(tree: SceneTree, ch: Dictionary) -> void:
	_due.erase(str(ch.get("id", "")))
	for sh in tree.get_nodes_in_group("cc_sheets"):
		if is_same(sh.ch, ch) and sh.storage != null:
			sh._changed_quiet()
			return
	var net = TableNet.running(tree)
	if net != null and is_same(net.ch, ch):
		net._saved()

# ---------- the moment, on the player's own screen ----------

static var _next := []  # [[ch, id], …]: two at once come one after the other
static var _waits := false  # the next one is waiting: for the DM's spoils card to close, or a roll to be over

static func _won(tree: SceneTree, ch: Dictionary, ids: Array, thrown := false) -> void:
	save(tree, ch)
	var net = table(tree, ch)
	for id in ids:
		_next.append([ch, id])
		if net != null:
			net.log_put({"k": "feat", "who": str(ch.get("identity", {}).get("name", "Someone")) if ch.get("identity") is Dictionary else "Someone", "look": id,
				"what": Looks.name_of(id), "how": str(Feats.FEATS[id].how), "dev": net.device_id(), "at": Time.get_unix_time_from_system()})
	_card(tree, thrown)

# A roll box or the number pad is up, or a sheet's dice are in the air: the attack goes on first.
static func _mid_roll(tree: SceneTree) -> bool:
	return tree.get_nodes_in_group("cc_rolling").any(func(n): return not n.is_queued_for_deletion()) \
		or tree.get_nodes_in_group("cc_sheets").any(func(sh): return sh.get("_hand") != null and sh._hand.rolling())

# The spoils are read first, and a roll is finished.
static func _busy(tree: SceneTree) -> bool:
	return load("res://ui/reward_card.gd").showing(tree) != null or _mid_roll(tree)

# thrown: dice have just landed; the damage's box may come up a frame or two after the to-hit's.
static func _card(tree: SceneTree, thrown := false) -> void:
	if tree.root.has_node("DiceMoment") or _next.is_empty() or _waits:
		return
	_waits = true
	while thrown or _busy(tree):
		thrown = _busy(tree)
		if thrown:
			await tree.create_timer(0.3).timeout
		else:
			for i in 3:
				await tree.process_frame
	_waits = false
	var ch: Dictionary = _next[0][0]
	var id: String = _next[0][1]
	_next.pop_front()
	var win := tree.root.get_visible_rect()
	var t: Dictionary = Themes.get_theme(str(ch.get("display", {}).get("theme", "obsidian")) if ch.get("display") is Dictionary else "obsidian")
	var at := win.get_center()
	for sh in tree.get_nodes_in_group("cc_sheets"):
		if sh.is_visible_in_tree() and is_same(sh.ch, ch):
			at = sh.get_global_rect().get_center()
	var l := CanvasLayer.new()
	l.name = "DiceMoment"
	l.layer = 59  # over the dice, under the hit cards
	var bye := func():
		l.name = "DiceMomentGone"
		l.queue_free()
		_card(tree)
	var glow := K.drawn(Vector2(150, 118), func(c: Control):
		for i in 12:
			var a := TAU * i / 12.0
			c.draw_line(c.size / 2.0 + Vector2.from_angle(a) * 50 * K.S, c.size / 2.0 + Vector2.from_angle(a) * (62 if i % 2 else 72) * K.S, Color("#f0c060", 0.55), 1.6 * K.S, true)
		for i in 5:
			c.draw_circle(c.size / 2.0, (70 - i * 7) * K.S, Color("#f0c060", 0.05)))
	var pic: Control = DicePic.of(id, 100)
	pic.position = (Vector2(150, 118) - Vector2(100, 100)) * K.S / 2.0
	glow.add_child(pic)
	glow.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var wear := _button(t, "Wear it", true, func():
		wear_it(tree, ch, id)
		bye.call())
	wear.name = "WearIt"
	var later := _button(t, "Later", false, bye)
	later.name = "Later"
	var v := K.VB(6, [glow, K.L("New skin: %s" % Looks.name_of(id), t.fh, 21, t.accent, HORIZONTAL_ALIGNMENT_CENTER, {"wrap": true}),
		K.L(str(Feats.FEATS[id].won), t.fb, 14, t.text2, HORIZONTAL_ALIGNMENT_CENTER, {"wrap": true}), K.gap(4), K.HB(10, [K.expand(wear), K.expand(later)])])
	var p: Control = K.P({"fill": Color(t.sheet.fill, 1.0), "radius": 18, "border": t.accent, "bw": 2.0, "shadow": true}, v, [16, 8, 16, 14])
	p.name = "Card"
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	p.custom_minimum_size.x = minf(win.size.x - 32 * K.S, 310 * K.S)
	l.add_child(p)
	tree.root.add_child(l)
	load("res://ui/back_rule.gd").claim(l, bye)
	if not await _laid_out(tree, p):
		return
	p.position = (at - p.size / 2.0).clamp(Vector2.ONE * 8 * K.S, (win.size - p.size - Vector2.ONE * 8 * K.S).max(Vector2.ONE * 8 * K.S))
	p.pivot_offset = p.size / 2.0
	p.scale = Vector2.ONE * 0.85
	p.create_tween().tween_property(p, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

# Wrapped words know their height once they have a width, a frame later: unseen till then. False: gone.
static func _laid_out(tree: SceneTree, p: Control) -> bool:
	p.modulate.a = 0.0
	p.size.x = p.custom_minimum_size.x
	for i in 2:
		await tree.process_frame
		if not is_instance_valid(p):
			return false
	p.reset_size()
	p.modulate.a = 1.0
	return true

static func _button(t: Dictionary, text: String, main: bool, fn: Callable) -> Control:
	var b := K.P({"fill": t.accent, "radius": 10} if main else {"fill": Color(t.text, 0.05), "radius": 10, "border": Color(t.accent, 0.6), "bw": 1.2},
		K.L(text, t.fb, 15, t.bg.fill if main else t.text, HORIZONTAL_ALIGNMENT_CENTER), [10, 9, 10, 9])
	K.on_tap(b, fn)
	b.mouse_filter = Control.MOUSE_FILTER_STOP
	return b

# Worn by this character from now on, with a throw to see them.
static func wear_it(tree: SceneTree, ch: Dictionary, id: String) -> void:
	if not (ch.get("dice") is Dictionary):
		ch["dice"] = {}
	ch.dice["look"] = id
	save(tree, ch)
	if load("res://ui/dice_hand.gd").on():
		load("res://ui/dice_tray.gd").throw(tree, {"dice": load("res://ui/dice_hand.gd").some_of(id), "look": id, "hold": 0.9, "skip": true})

# ---------- on everyone else's ----------

# "Bee earned Dragon scale" came (core/table_net.gd _log_merge): said over the map for 3 seconds, once
# the turn it happened in is over; one line at the top with no map up (a phone held upright).
static func came(net, e: Dictionary) -> void:
	if str(e.get("dev", "")) == net.device_id() or net.line_age(e) > 120.0 or not net.is_inside_tree() or not Feats.FEATS.has(str(e.get("look", ""))):
		return
	var tree: SceneTree = net.get_tree()
	var turn := str(net.fight.get("cur", ""))
	var t0 := Time.get_ticks_msec()
	while net.in_fight() and str(net.fight.get("cur", "")) == turn and turn != "" and Time.get_ticks_msec() - t0 < HOLD_S * 1000:
		await tree.create_timer(0.4).timeout
	while tree.root.has_node("DiceBanner"):  # one at a time
		await tree.create_timer(0.4).timeout
	banner(tree, e)

static func said(e: Dictionary) -> String:
	return "%s earned %s" % [str(e.get("who", "Someone")).left(40), Looks.name_of(str(e.get("look", "")))]

static func banner(tree: SceneTree, e: Dictionary) -> void:
	var map = null
	for mv in tree.get_nodes_in_group("cc_maps"):
		if mv.is_visible_in_tree():
			map = mv
			break
	if map == null:
		load("res://ui/dice_hand.gd").line(tree, said(e), true)
		return
	var t: Dictionary = map.t
	var l := CanvasLayer.new()
	l.name = "DiceBanner"
	l.layer = 58
	var words := K.VB(0, [K.L(said(e), t.fh, 18, t.accent, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}), K.L(str(Feats.FEATS[str(e.look)].how), t.fb, 13, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})])
	var p: Control = K.P({"fill": Color(t.sheet.fill, 0.95), "radius": 14, "border": t.accent, "bw": 1.6, "shadow": true},
		K.HB(12, [K.center_v(DicePic.of(str(e.look), 44)), K.expand(K.center_v(words))]), [12, 8, 16, 8])
	p.name = "Banner"
	var area: Rect2 = map.get_global_rect()
	p.custom_minimum_size.x = minf(area.size.x - 24 * K.S, 430 * K.S)
	l.add_child(p)
	tree.root.add_child(l)
	for c in [p] + p.find_children("*", "Control", true, false):
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE  # the map under it takes the taps
	if not await _laid_out(tree, p):
		return
	p.position = Vector2(area.get_center().x - p.size.x / 2.0, area.position.y + 56 * K.S)
	var below: float = load("res://ui/turn_ui.gd").top_clear(tree, Rect2(p.position, p.size))
	if below > -INF:
		p.position.y = maxf(p.position.y, below + 8 * K.S)
	p.modulate.a = 0.0
	var tw := l.create_tween()
	tw.tween_property(p, "modulate:a", 1.0, 0.2)
	tw.tween_interval(BANNER_S)
	tw.tween_property(p, "modulate:a", 0.0, 0.35)
	tw.tween_callback(l.queue_free)
