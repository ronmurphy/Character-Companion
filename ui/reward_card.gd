# A player's rewards from the DM (the user's pick, 2026-12-09: the player's card in
# mockups/shots/app/rewards-options.png): "Spoils of the fight", the XP with the way to the next
# level, their share of the coins and the items. They're already on the sheet when it shows
# (core/table_net.gd _reward_in); the button only closes it. One at a time, the rest in line.
# The loot claim (the user's pick, 2026-12-12: D of mockups/shots/app/loot-claim-D.png) is under
# them: what's left, Claim on your own turn, Pass (not this round). Closed, it waits in a strip
# (ui/loot_strip.gd) and comes back by itself on your turn ({claim_only: true}: no XP part then).
extends Control

const K := preload("res://ui/kit.gd")
const U := preload("res://core/util.gd")
const Themes := preload("res://ui/themes.gd")
const Rewards := preload("res://core/rewards.gd")
const Loot := preload("res://core/loot.gd")
const SRD := preload("res://core/srd_items.gd")
const Edition := preload("res://core/edition.gd")
const Rules := preload("res://core/engine.gd")

var r: Dictionary
var net
var t: Dictionary
var _claim_box: VBoxContainer
var _buttons: Control
var _scroll: ScrollContainer
var _inner: Control
var _profs := {}
var _sent_at := -100000  # a Claim or Pass just sent: no second one until the host answers
var _scrolled_for := ""

static func came(tree: SceneTree, reward: Dictionary, table) -> void:
	var cl: CanvasLayer = tree.root.get_node_or_null("RewardCards")
	if cl == null:
		cl = CanvasLayer.new()
		cl.name = "RewardCards"
		cl.layer = 72  # over notes
		cl.set_meta("queue", [])
		tree.root.add_child(cl)
	if showing(tree) == null:
		_show(cl, reward, table)
	else:
		cl.get_meta("queue").append(reward)

static func showing(tree: SceneTree) -> Control:
	var cl: Node = tree.root.get_node_or_null("RewardCards")
	var v: Node = cl.get_node_or_null("Reward") if cl != null else null
	return v if v != null and not v.is_queued_for_deletion() else null

static func _show(cl: CanvasLayer, reward: Dictionary, table) -> void:
	var v = load("res://ui/reward_card.gd").new()
	v.r = reward
	v.net = table
	v.name = "Reward"
	cl.add_child(v)

func close() -> void:
	name = "RewardGone"
	var cl := get_parent()
	queue_free()
	var q: Array = cl.get_meta("queue") if cl != null and cl.has_meta("queue") else []
	# A claim-only card waiting in line is dropped when its turn has gone by.
	while q.size() and q[0].get("claim_only", false) and (not (net is Object) or Loot.cur(net.claim) != net.device_id()):
		q.pop_front()
	if q.size():
		_show(cl, q.pop_front(), net)

# A wide screen gets a bigger card (as notes do); a phone keeps 1.
func _z() -> float:
	var vs := get_viewport_rect().size
	return clampf(minf(vs.x / 560.0, vs.y / 640.0), 1.0, 1.4)

func _ready() -> void:
	K.full(self)
	var c: Dictionary = net.ch if net != null and net.ch is Dictionary else {}
	t = Themes.get_theme(str(U.dg(c, "display").get("theme", "obsidian")))
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.02, 0.03, 0.62)
	K.full(dim)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)
	var center := CenterContainer.new()
	K.full(center)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(_card(c))
	add_child(center)
	modulate.a = 0.0
	create_tween().tween_property(self, "modulate:a", 1.0, 0.25)
	if net is Object and net.has_signal("claim_changed"):
		net.claim_changed.connect(_claim_redraw)
		tree_exiting.connect(func():
			if is_instance_valid(net) and net.claim_changed.is_connected(_claim_redraw):
				net.claim_changed.disconnect(_claim_redraw))
	get_viewport().size_changed.connect(_fit)

func _card(c: Dictionary) -> Control:
	var z := _z()
	var vb := K.VB(10)
	vb.add_child(K.center(_chest(z)))
	var at := Time.get_datetime_dict_from_unix_time(int(float(r.get("at", 0))) + int(Time.get_time_zone_from_system().get("bias", 0)) * 60)
	vb.add_child(K.L("Spoils of the fight", t.fh, 26 * z, t.accent, HORIZONTAL_ALIGNMENT_CENTER))
	if not r.get("claim_only", false):
		vb.add_child(K.L("from %s · %02d:%02d" % [str(r.get("from", "the DM")), int(at.hour), int(at.minute)], t.fb, 14 * z, t.text2, HORIZONTAL_ALIGNMENT_CENTER))
		_rewards_part(vb, c, z)
	_claim_box = K.VB(8)
	_claim_box.name = "Claim"
	vb.add_child(_claim_box)
	_buttons = K.VB(0)
	_claim_fill()
	vb.add_child(K.gap(4))
	vb.add_child(_buttons)
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	K.slim_scrollbar(_scroll, t)
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var room := MarginContainer.new()  # clear of the scrollbar
	room.add_theme_constant_override("margin_right", int(12 * K.S))
	room.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	room.add_child(vb)
	_inner = room
	_scroll.add_child(room)
	var card := K.P({"fill": t.bg.fill2, "radius": 20, "border": t.accent, "bw": 1.5}, _scroll, [26 * z, 20 * z, 26 * z, 22 * z])
	card.custom_minimum_size.x = minf(get_viewport_rect().size.x - 32 * K.S, 460 * z * K.S)
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	_fit.call_deferred()
	return card

# As tall as what's in it, up to the screen less a margin: then it scrolls.
func _fit() -> void:
	if not is_instance_valid(_scroll) or not is_instance_valid(_inner):
		return
	_scroll.custom_minimum_size.y = minf(_inner.get_combined_minimum_size().y, get_viewport_rect().size.y - 110 * K.S)

func _rewards_part(vb: VBoxContainer, c: Dictionary, z: float) -> void:
	var foes: Array = r.get("foes", []) if r.get("foes") is Array else []
	if foes.size():
		vb.add_child(K.L("Beaten: " + ", ".join(foes.slice(0, 8)) + ("…" if foes.size() > 8 else ""), t.fb, 13 * z, t.text2, HORIZONTAL_ALIGNMENT_CENTER, {"wrap": true}))
	vb.add_child(K.gap(4))
	var xp := int(r.get("xp", 0))
	if str(r.get("way", "")) == "milestone":
		vb.add_child(K.L("Milestone: no XP. Your DM says when you level up.", t.fb, 15 * z, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	elif xp > 0:
		var now: int = Rewards.xp_of(c)
		var lv: int = Rewards.level_of(c)
		var big := K.L("+%d XP" % xp, t.fh, 30 * z, t.text)
		big.name = "Xp"
		vb.add_child(K.HB(8, [K.expand(big), K.center_v(K.L("Level %d" % lv, t.fb, 15 * z, t.text2))]))
		var nxt: int = Rewards.next_xp(lv)
		var from_: int = Rewards.XP_AT[lv - 1]
		var f := clampf(float(now - from_) / float(maxi(1, nxt - from_)), 0.0, 1.0) if nxt > 0 else 1.0
		var bar := K.drawn(Vector2(0, 12 * z), func(cv: Control):
			var rr := Rect2(Vector2.ZERO, cv.size)
			cv.draw_rect(rr, Color(t.text, 0.1))
			cv.draw_rect(Rect2(rr.position, Vector2(rr.size.x * f, rr.size.y)), t.accent))
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		vb.add_child(bar)
		var line := ""
		if Rewards.level_for(now) > lv:
			var dndb := str(U.dg(c, "meta").get("source", "")) == "dndbeyond"
			line = "Level %d reached! %s" % [Rewards.level_for(now), "Level up in D&D Beyond, then Refresh your sheet." if dndb else "Level up when your DM says."]
		elif nxt > 0:
			line = "%s of %s XP to level %d" % [_n(now), _n(nxt), lv + 1]
		else:
			line = "%s XP" % _n(now)
		var ll := K.L(line, t.fb, 14 * z, t.accent if Rewards.level_for(now) > lv else t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})
		ll.name = "XpLine"
		vb.add_child(ll)
	var coins: Dictionary = r.get("coins", {}) if r.get("coins") is Dictionary else {}
	if Rewards.coins_text(coins) != "":
		var all_ := str(r.get("loot_coins", ""))
		var mine: String = Rewards.coins_text(coins)
		vb.add_child(_row(mine, ("your share of " + all_) if all_ != "" and all_ != mine else "into your purse", z))
	for it in (r.get("items", []) if r.get("items") is Array else []):
		var q := int(it.get("qty", 1))
		vb.add_child(_row(("%d × %s" % [q, str(it.name)]) if q > 1 else str(it.get("name", "")), "into your gear", z))

# ---------- the loot claim ----------

# The claim this card is about: this reward's fight's, with this device in it; else {}.
func _claim() -> Dictionary:
	if not (net is Object) or not (net.claim is Dictionary) or net.claim.is_empty():
		return {}
	var c: Dictionary = net.claim
	var rid := str(c.get("rid", ""))
	var mine: bool = rid != "" and (str(r.get("rid", "")) == rid if r.get("claim_only", false) else str(r.get("id", "")).begins_with(rid + ":"))
	return c if mine and net.device_id() in c.get("order", []) else {}

func _claim_redraw() -> void:
	_sent_at = -100000
	if is_instance_valid(_claim_box):
		_claim_fill()
		_fit.call_deferred()

func _claim_fill() -> void:
	for x in _claim_box.get_children():
		x.queue_free()
	for x in _buttons.get_children():
		x.queue_free()
	var z := _z()
	var c := _claim()
	var me: String = net.device_id() if net is Object else ""
	if c.is_empty():
		_buttons.add_child(K.center(_button("On my sheet", true, z, close, "OnMySheet")))
		return
	var mine := Loot.cur(c) == me
	var head := K.HB(8, [K.expand(K.L("LOOT CLAIM", t.fb, 12 * z, t.text2)), K.L("round %d" % int(c.get("round", 1)) if c.get("on", false) else "over", t.fb, 12 * z, t.text2)])
	_claim_box.add_child(K.gap(4))
	_claim_box.add_child(head)
	_claim_box.add_child(K.L("1 claim each, on your own turn only.", t.fb, 13 * z, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	var took: Array = Loot.took(c, me)
	if not c.get("on", false):
		var over := "The claim is over. " + ("You took %s: in your Gear." % _and(took) if took.size() else "You took nothing this time.")
		_claim_box.add_child(K.P({"fill": Color(t.text, 0.06), "radius": 12}, K.L(over, t.fb, 15 * z, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}), [14 * z, 10 * z, 14 * z, 10 * z]))
		var gone := _taken_line(c, z)
		if gone != null:
			_claim_box.add_child(gone)
		_buttons.add_child(K.center(_button("On my sheet", true, z, close, "OnMySheet")))
		return
	var banner := _banner(c, mine, z)
	_claim_box.add_child(banner)
	# Your turn on a phone: the card scrolls down to it once (the XP is above).
	var key := "%s/%d/%d" % [str(c.get("cid", "")), int(c.get("round", 0)), int(c.get("at", 0))]
	if mine and key != _scrolled_for:
		_scrolled_for = key
		(func():
			await get_tree().process_frame
			await get_tree().process_frame
			if is_instance_valid(banner) and is_instance_valid(_scroll):
				_scroll.scroll_vertical = int(maxf(0.0, banner.get_global_rect().position.y - _inner.get_global_rect().position.y - 40 * K.S))).call()
	var year: String = Edition.of(net.ch) if net.ch is Dictionary else "2014"
	for x in Loot.left(c):
		_claim_box.add_child(_item_row(x, year, mine, z))
	var tl := _taken_line(c, z)
	if tl != null:
		_claim_box.add_child(tl)
	if mine:
		_buttons.add_child(K.center(_button("Pass (not this round)", false, z, func():
			if Time.get_ticks_msec() - _sent_at < 3000:
				return
			_sent_at = Time.get_ticks_msec()
			net.claim_op({"op": "pass"}), "Pass")))
		# A look at the sheet first: it waits in the strip (a tap brings it back).
		var later := K.L("Close for now: tap the strip to choose", t.fb, 13 * z, t.text2, HORIZONTAL_ALIGNMENT_CENTER)
		later.name = "OnMySheet"
		later.mouse_filter = Control.MOUSE_FILTER_STOP
		K.on_tap(later, close)
		_buttons.add_child(K.gap(8))
		_buttons.add_child(later)
	else:
		_buttons.add_child(K.center(_button("Close: it comes back on your turn", false, z, close, "OnMySheet")))

func _banner(c: Dictionary, mine: bool, z: float) -> Control:
	if mine:
		var say := "Your turn again: you went last, so you go first this round." if Loot.again(c) else "Your turn: claim 1 item, or pass."
		var l := K.L(say, t.fb, 16 * z, t.bg.fill2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})
		var b := K.P({"fill": t.accent, "radius": 12}, l, [14 * z, 10 * z, 14 * z, 10 * z])
		b.name = "YourTurn"
		return b
	var who := str(c.names.get(Loot.cur(c), "?"))
	var next_me: bool = Loot.next_up(c) == net.device_id()
	var l2 := K.L("%s's turn to claim.%s" % [who, " You're next." if next_me else ""], t.fb, 15 * z, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})
	var b2 := K.P({"fill": Color(t.accent, 0.1), "radius": 12, "border": Color(t.accent, 0.45), "bw": 1.2}, l2, [14 * z, 10 * z, 14 * z, 10 * z])
	b2.name = "Waiting"
	return b2

func _taken_line(c: Dictionary, z: float) -> Control:
	var bits := []
	for tk in c.get("taken", []):
		bits.append("%s (%s)" % [str(tk.item), str(c.names.get(str(tk.dev), "?"))])
	if bits.is_empty():
		return null
	return K.L("Taken so far: " + ", ".join(bits), t.fb, 12 * z, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})

func _item_row(x: Dictionary, year: String, mine: bool, z: float) -> Control:
	var name := Loot.name_in(x, year)
	var e: Dictionary = SRD.find(name, year)
	var pic := Loot.pic(str(x.get("art", "")))
	var tile: Control
	if pic != null:
		var tr := TextureRect.new()
		tr.texture = pic
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tr.custom_minimum_size = Vector2(46, 46) * z * K.S
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tile = K.P({"fill": Color(0, 0, 0, 0.25), "radius": 10}, tr, [3 * z, 3 * z, 3 * z, 3 * z])
	else:
		var ini := K.L(name.substr(0, 1).to_upper(), t.fh, 22 * z, t.text2, HORIZONTAL_ALIGNMENT_CENTER)
		ini.custom_minimum_size = Vector2(46, 46) * z * K.S
		ini.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		tile = K.P({"fill": Color(0, 0, 0, 0.25), "radius": 10}, ini, [3 * z, 3 * z, 3 * z, 3 * z])
	var q := int(x.get("qty", 1))
	var words := K.VB(1, [K.L(("%d × %s" % [q, name]) if q > 1 else name, t.fb, 16 * z, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})])
	var line := _line(e)
	if str(x.get("size", "")) != "":
		line += (" · " if line != "" else "") + "%s-sized" % str(x.size)  # a giant's: made for it
	if line != "":
		words.add_child(K.L(line, t.fb, 12 * z, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	if not _trained(e):
		var nt := K.L("You're not trained in it", t.fb, 12 * z, Color(t.danger, 0.9))
		nt.name = "NotTrained"
		words.add_child(nt)
	var kids: Array = [K.center_v(tile), K.expand(K.center_v(words))]
	if mine:
		var k := str(x.k)
		kids.append(K.center_v(_button("Claim", true, z, func():
			if Time.get_ticks_msec() - _sent_at < 3000:
				return
			_sent_at = Time.get_ticks_msec()
			net.claim_op({"op": "claim", "k": k, "as": name}), "Claim_" + k)))
	var row := K.P({"fill": Color(t.text, 0.06), "radius": 12}, K.HB(10, kids), [8 * z, 8 * z, 10 * z, 8 * z])
	row.name = "Item_" + str(x.k)
	return row

# "Martial weapon · 1d8 slashing (1d10 two-handed)": the free rules' line, less weight and price.
static func _line(e: Dictionary) -> String:
	if e.is_empty():
		return ""
	var bits := str(e.get("line", "")).split(" · ")
	var keep := []
	for b in bits:
		if RegEx.create_from_string("^[\\d,.]+ (pp|gp|ep|sp|cp|lb)$").search(b) == null:
			keep.append(b)
	var s := " · ".join(keep)
	return s.substr(0, 1).to_upper() + s.substr(1)

# Trained in it: a weapon or armour the character can use with their training (anything else is).
func _trained(e: Dictionary) -> bool:
	if e.is_empty() or net == null or not (net.ch is Dictionary) or net.ch.is_empty():
		return true
	if _profs.is_empty():
		var p = Rules.compute(net.ch).get("proficiencies", {})
		_profs = {"armor": (p.get("armor", []) as Array).map(func(s): return str(s).to_lower()),
			"weapons": (p.get("weapons", []) as Array).map(func(s): return str(s).to_lower())} if p is Dictionary else {"armor": [], "weapons": []}
	if (_profs.armor as Array).is_empty() and (_profs.weapons as Array).is_empty():
		return true  # a sheet that doesn't say what they're trained in: no guessing
	if e.get("armor") is Dictionary:
		var ty := str(e.armor.get("type", ""))
		return ("shields" if ty == "shield" else ty + " armor") in _profs.armor
	if e.get("weapon") is Dictionary:
		var cat := str(e.weapon.get("category", ""))
		if (cat + " weapons") in _profs.weapons:
			return true
		var base := str(e.weapon.get("baseType", e.get("name", ""))).to_lower()
		return base in _profs.weapons or (base + "s") in _profs.weapons
	return true

func _button(text: String, filled: bool, z: float, fn: Callable, nm: String) -> Control:
	var b: Control
	if filled:
		b = K.P({"fill": t.accent, "radius": 22}, K.L(text, t.fb, 16 * z, t.bg.fill2, HORIZONTAL_ALIGNMENT_CENTER), [22 * z, 9 * z, 22 * z, 9 * z])
	else:
		b = K.P({"fill": Color(0, 0, 0, 0), "radius": 22, "border": t.accent, "bw": 1.5}, K.L(text, t.fb, 15 * z, t.accent, HORIZONTAL_ALIGNMENT_CENTER), [22 * z, 9 * z, 22 * z, 9 * z])
	b.name = nm
	K.on_tap(b, fn)
	b.mouse_filter = Control.MOUSE_FILTER_STOP
	return b

static func _and(names: Array) -> String:
	if names.size() <= 1:
		return "".join(names)
	return ", ".join(names.slice(0, names.size() - 1)) + " and " + str(names[-1])

static func _n(x: int) -> String:
	var s := str(x)
	var out := ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return s + out

func _row(main: String, sub: String, z: float) -> Control:
	return K.P({"fill": Color(t.text, 0.06), "radius": 12}, K.VB(2, [K.L(main, t.fb, 18 * z, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}),
		K.L(sub, t.fb, 13 * z, t.text2)]), [16 * z, 10 * z, 16 * z, 10 * z])

# A painted chest heaped with gold (the user's, 2026-12-12: from Gemini's item sheet, art/items), in
# place of the one drawn in code.
func _chest(z: float) -> Control:
	var pic := TextureRect.new()
	pic.texture = load("res://art/items/treasure-chest.png")
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pic.custom_minimum_size = Vector2(112, 112) * z * K.S
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return pic
