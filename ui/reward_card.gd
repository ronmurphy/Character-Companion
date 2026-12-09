# A player's rewards from the DM (the user's pick, 2026-12-09: the player's card in
# mockups/shots/app/rewards-options.png): "Spoils of the fight", the XP with the way to the next
# level, their share of the coins and the items. They're already on the sheet when it shows
# (core/table_net.gd _reward_in); the button only closes it. One at a time, the rest in line.
extends Control

const K := preload("res://ui/kit.gd")
const U := preload("res://core/util.gd")
const Themes := preload("res://ui/themes.gd")
const Rewards := preload("res://core/rewards.gd")

var r: Dictionary
var net
var t: Dictionary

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

func _card(c: Dictionary) -> Control:
	var z := _z()
	var vb := K.VB(10)
	vb.add_child(K.center(_chest(z)))
	var at := Time.get_datetime_dict_from_unix_time(int(float(r.get("at", 0))) + int(Time.get_time_zone_from_system().get("bias", 0)) * 60)
	vb.add_child(K.L("Spoils of the fight", t.fh, 26 * z, t.accent, HORIZONTAL_ALIGNMENT_CENTER))
	vb.add_child(K.L("from %s · %02d:%02d" % [str(r.get("from", "the DM")), int(at.hour), int(at.minute)], t.fb, 14 * z, t.text2, HORIZONTAL_ALIGNMENT_CENTER))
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
	var ok: Control = K.P({"fill": t.accent, "radius": 22}, K.L("On my sheet", t.fb, 16 * z, t.bg.fill2, HORIZONTAL_ALIGNMENT_CENTER), [26 * z, 10 * z, 26 * z, 10 * z])
	ok.name = "OnMySheet"
	K.on_tap(ok, close)
	ok.mouse_filter = Control.MOUSE_FILTER_STOP
	vb.add_child(K.gap(4))
	vb.add_child(K.center(ok))
	var card := K.P({"fill": t.bg.fill2, "radius": 20, "border": t.accent, "bw": 1.5}, vb, [26 * z, 20 * z, 26 * z, 22 * z])
	card.custom_minimum_size.x = minf(get_viewport_rect().size.x - 32 * K.S, 460 * z * K.S)
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	return card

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

# A small chest with coins heaped on it, drawn (no picture to load).
func _chest(z: float) -> Control:
	return K.drawn(Vector2(120, 78) * z, func(c: Control):
		var s := c.size
		var wood := Color(0.47, 0.29, 0.14)
		var dark := Color(0.24, 0.14, 0.06)
		var gold := Color(0.91, 0.75, 0.35)
		var body := Rect2(s.x * 0.1, s.y * 0.45, s.x * 0.8, s.y * 0.5)
		for i in 5:
			var p := Vector2(s.x * (0.3 + 0.1 * i), s.y * (0.3 - 0.08 * sin(i * 1.3)))
			c.draw_circle(p, s.y * 0.1, gold)
			c.draw_arc(p, s.y * 0.1, 0, TAU, 16, Color(0.6, 0.45, 0.15), 1.5 * K.S, true)
		c.draw_rect(body, wood)
		c.draw_rect(body, dark, false, 2.0 * K.S)
		var lid := PackedVector2Array()
		for i in 13:
			var a := PI + PI * i / 12.0
			lid.append(Vector2(s.x * 0.5 + cos(a) * s.x * 0.4, s.y * 0.47 + sin(a) * s.y * 0.2))
		c.draw_colored_polygon(lid, Color(0.55, 0.34, 0.17))
		c.draw_polyline(lid, dark, 2.0 * K.S, true)
		c.draw_rect(Rect2(body.position.x, body.position.y - 2 * K.S, body.size.x, 5 * K.S), gold)
		c.draw_rect(Rect2(s.x * 0.45, s.y * 0.5, s.x * 0.1, s.y * 0.18), gold))
