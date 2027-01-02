# The cards a fight brings up, over whatever screen is open (the sheet, the map, the table view):
# - a player hit by the DM: the red card for 4 seconds (the damage is already taken), with a gold
#   "You could react" card under it and 8 seconds when the sheet has a reaction that fits (the
#   user's pick, 2026-12-07: mockups/shots/app/reaction-card-options.png, C);
# - the DM: a player's reaction to resolve (Failed / Saved, Undo the damage, Give back half);
# - a short note ("The DM gave back 5 HP").
# Hits close together join one card. Tap the red card to close it.
extends RefCounted

const K := preload("res://ui/kit.gd")
const CombatLog := preload("res://ui/combat_log.gd")
const Cover := preload("res://core/cover.gd")
const U := preload("res://core/util.gd")
const Themes := preload("res://ui/themes.gd")
const Reactions := preload("res://core/reactions.gd")
const TableNet := preload("res://core/table_net.gd")
const Play := preload("res://core/play.gd")
const DeathSaves := preload("res://ui/death_saves.gd")
const RollPad := preload("res://ui/roll_pad.gd")
const DiceHand := preload("res://ui/dice_hand.gd")
const Mastery := preload("res://core/mastery.gd")
const MonsterSaves := preload("res://core/monster_saves.gd")
const Monsters := preload("res://core/monsters.gd")
const SrdSpells := preload("res://core/srd_spells.gd")
const Fight := preload("res://core/fight.gd")
const Lasting := preload("res://core/lasting.gd")
const SaveEdge := preload("res://core/save_edge.gd")
const HpPool := preload("res://core/hp_pool.gd")
const Channel := preload("res://core/channel.gd")
const AfterHit := preload("res://core/after_hit.gd")
const Ammo := preload("res://core/ammo.gd")
const TurnHarm := preload("res://core/turn_harm.gd")
const TurnDue := preload("res://core/turn_due.gd")
const AfterUi := preload("res://ui/after_hit.gd")
const HitBackUi := preload("res://ui/hit_back.gd")

const SHOW_S := 4.0
const REACT_S := 8.0

static func _layer(tree: SceneTree) -> Control:
	var cl: CanvasLayer = tree.root.get_node_or_null("HitCards")
	if cl == null:
		cl = CanvasLayer.new()
		cl.name = "HitCards"
		cl.layer = 60
		tree.root.add_child(cl)
		var box := VBoxContainer.new()
		box.name = "Box"
		box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_theme_constant_override("separation", int(10 * K.S))
		cl.add_child(box)
	var b: VBoxContainer = cl.get_node("Box")
	# Upright (a phone's sheet): under the Hit Points box (it lands below its last line); on its side or wide: near the top, centred.
	var vs := tree.root.get_visible_rect().size
	var w := minf(vs.x - 24 * K.S, 520 * K.S)
	b.position = Vector2((vs.x - w) / 2, vs.y * (0.29 if vs.y > vs.x else 0.08))
	# Below the turn bar when it's across the top (it holds Next: the DM needs it while a card is up).
	var below: float = load("res://ui/turn_ui.gd").top_clear(tree, Rect2(b.position, Vector2(w, 400 * K.S)))
	if below > -INF:
		b.position.y = maxf(b.position.y, below + 10 * K.S)
	b.size = Vector2(w, 0)
	b.custom_minimum_size = Vector2(w, 0)
	return b

static func _theme(ch: Dictionary) -> Dictionary:
	return Themes.get_theme(str(U.dg(ch, "display").get("theme", "obsidian")))

static func _face(h: Dictionary, t: Dictionary, size: float) -> Control:
	var tex: Texture2D = load("res://ui/map_view.gd").monster_pic(str(h.get("art", "")))
	return K.portrait(str(h.get("from", "?")), size, t, tex)

# A thin bar that empties over `secs`, then the holder goes.
static func _timer(holder: Control, t: Dictionary, col: Color, secs: float) -> Control:
	var bar := K.drawn(Vector2(0, 5), func(c: Control):
		var f: float = c.get_meta("frac", 1.0)
		c.draw_rect(Rect2(Vector2.ZERO, c.size), Color(t.text2, 0.22))
		c.draw_rect(Rect2(Vector2.ZERO, Vector2(c.size.x * f, c.size.y)), col))
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tw := holder.create_tween()
	tw.tween_method(func(f: float):
		if is_instance_valid(bar):
			bar.set_meta("frac", f)
			bar.queue_redraw(), 1.0, 0.0, secs)
	tw.tween_property(holder, "modulate:a", 0.0, 0.35)
	tw.tween_callback(holder.queue_free)
	holder.set_meta("tween", tw)
	return bar

# tick: what the app rolled, a green check before it (the user, 2026-12-09: the buttons are for the
# DM to agree with the roll or overrule it).
static func _button(t: Dictionary, title: String, sub: String, col: Color, fn: Callable, tick := false) -> Control:
	var v := K.VB(0, [K.L(title, t.fb, 15, col)])
	if sub != "":
		v.add_child(K.L(sub, t.fb, 11, t.text2))
	var inner: Control = v
	if tick:
		var g := K.glyph("check", t.success, 18)
		g.name = "Rolled"
		inner = K.HB(6, [K.center_v(g), K.expand(v)])
	var b := K.P({"fill": Color(col, 0.16), "radius": 12, "border": t.success if tick else col, "bw": 2.5 if tick else 1.5}, inner, [12, 6, 12, 6])
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	K.on_tap(b, fn)
	b.mouse_filter = Control.MOUSE_FILTER_STOP
	return b

# ---------- the player: a hit ----------

static var _open: Control  # the red card up now (hits close together join it)
static var _open_hits: Array = []

# What they could react with to this hit now, and whether it's only too soon for it (surprised).
static func reacts_now(tree: SceneTree, ch: Dictionary, h: Dictionary) -> Array:
	var reacts := Reactions.for_hit(ch, str(h.get("type", "")), h)
	# Your reaction spent this round already (Shield on the first of a monster's two hits): none
	# offered on the next (the review, 2026-12-17: a second slot went).
	var netr = tree.root.get_node_or_null("TableNet")
	var too_soon: bool = netr != null and netr.surprised() and reacts.size() > 0  # 2014: no reaction before your first turn is over
	if netr != null and (netr.reaction_spent() or netr.surprised()):
		reacts = []
	elif netr != null and not netr.lock_off:  # on your own turn, the one-spell rules
		reacts = reacts.filter(func(r): return str(r.kind) != "spell" or netr.spell_why({"spell": ch.spells[int(r.i)]}) == "")
	return [reacts, too_soon]

# Whether that hit's red card is still up (its save waits for it: core/table_net.gd _with_hit).
static func up_for(id: String) -> bool:
	return is_instance_valid(_open) and not _open.is_queued_for_deletion() and _open.is_inside_tree() and _open_hits.any(func(x): return str(x.get("id", "")) == id)

static func hit(tree: SceneTree, ch: Dictionary, h: Dictionary) -> void:
	if ch.get("tester", false) == true:
		return  # a test player on the DM's device (core/play_test.gd): its card on the DM's screen shows it
	var t := _theme(ch)
	var box := _layer(tree)
	var can := reacts_now(tree, ch, h)
	var reacts: Array = can[0]
	var too_soon: bool = can[1]
	if is_instance_valid(_open) and _open.get_parent() == box:
		_open_hits.append(h)
		_open.queue_free()
	else:
		_open_hits = [h]
	var holder := K.VB(8)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.set_meta("kind", "hit")
	holder.set_meta("hit", str(h.get("id", "")))
	box.add_child(holder)
	_open = holder
	var red := K.VB(6)
	var fell := int(h.get("fall", 0))  # feet (ui/hurt_heal.gd)
	var head := K.VB(0, [K.L("%s hits you" % str(h.get("from", "Something")) if fell <= 0 else "You fell %d ft" % fell, t.fh, 20, t.text)])
	var sub := []
	if str(h.get("attack", "")) != "":
		sub.append(str(h.attack))
	if too_soon:
		sub.append("surprised: no reaction yet")
	if int(h.get("roll", 0)) > 0:
		sub.append(("%d vs your AC %d%s" % [int(h.roll), int(h.ac), (" (%s)" % Cover.SHORT[int(h.cover)]) if int(h.get("cover", 0)) in [2, 5] else ""]) if int(h.get("ac", 0)) > 0 else "rolled %d" % int(h.roll))
		# Under your AC and still a hit: the DM overruled the miss (the gauntlet, 2026-12-15: "14 vs
		# your AC 21 · hits you" read like a mistake).
		if int(h.get("ac", 0)) > 0 and int(h.roll) < int(h.ac) and not h.get("crit", false):
			sub.append("the DM's call")
	if h.get("crit", false):
		sub.append("critical!")
	if sub.size():
		head.add_child(K.L(" · ".join(sub), t.fb, 13, t.text2))
	red.add_child(K.HB(12, ([_face(h, t, 46)] if fell <= 0 else []) + [K.expand(K.center_v(head))]))
	var hps := Play.hit_parts(h)
	var tys := [Play.own_type(h, hps)] + hps.map(func(p): return str(p.type))  # a rider's own type too (take_hit)
	if int(h.get("dmg2", 0)) > 0 and str(h.get("type2", "")) != "":
		tys.append(str(h.type2))
	var dmg_txt := "%d %s" % [int(h.get("taken", 0)), " and ".join(tys.filter(func(x): return x != ""))]
	red.add_child(K.HB(14, [K.L(dmg_txt.strip_edges(), t.fh, 28, t.danger), K.center_v(K.L("HP %d → %d" % [int(h.get("hp_was", 0)), int(h.get("hp", 0))], t.fb, 15, t.text))]))
	# A save with damage: made it or not, and a condition it put on, in words you can't miss (found
	# 2026-12-09 on the tablet: "now prone" was only in the small line under it).
	if h.has("save_made"):
		var cp := str(h.get("cond_put", ""))
		var said := ("Saved: %s" % ("half damage" if h.get("half", true) else "no damage")) if h.save_made == true else "Failed the save"
		if h.get("evasion", false) == true:  # core/table_net.gd take_hit
			said = "Saved: no damage (Evasion)" if h.save_made == true else "Failed the save: half damage (Evasion)"
		if cp != "":
			said += ": you're %s now (it's on your sheet)" % cp.to_lower().replace(", ", " and ")
		if h.save_made != true and h.get("does") is Array and (h.does as Array).size():
			said += ": " + "; ".join(h.does)  # a monster's hit (core/monster_saves.gd): pushed, its Speed halved
		var sl := K.L(said + ".", t.fb, 15, t.success if h.save_made == true else t.accent, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})
		sl.name = "HitSave"
		red.add_child(sl)
	elif fell > 0 and str(h.get("cond_put", "")) != "":
		var pl := K.L("You're prone now (it's on your sheet).", t.fb, 15, t.accent, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})
		pl.name = "FellProne"
		red.add_child(pl)
	if str(h.get("note", "")) != "":
		red.add_child(K.L("%d sent · %s" % [int(h.get("dmg", 0)), h.note], t.fb, 13, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	if _open_hits.size() > 1:
		var all := 0
		for x in _open_hits:
			all += int(x.get("taken", 0))
		for x in _open_hits.slice(0, _open_hits.size() - 1):
			red.add_child(K.L("%s · %d %s" % [str(x.get("from", "")), int(x.get("taken", 0)), str(x.get("type", ""))], t.fb, 13, t.text2))
		red.add_child(K.L("%d in all" % all, t.fb, 13, t.text))
	if int(h.get("hp", 1)) <= 0:
		var down := "You're down: death saves on your turn."
		var sv: Dictionary = h.get("saves", {}) if h.get("saves") is Dictionary else {}
		if str(h.get("death", "")) == "dead":
			down = "That kills you: three failed death saves." if int(h.get("hp_was", 0)) <= 0 else "That kills you outright: the damage left over was your hit point maximum or more."
		elif str(h.get("death", "")) == "stable":
			down = "You're at 0 HP, but stable: no death saves."
		elif int(h.get("fails", 0)) > 0:
			down = "Hit while down: %s. %s." % ["two failed death saves (a critical hit)" if int(h.fails) >= 2 else "a failed death save", Play.death_count(int(sv.get("success", 0)), int(sv.get("fail", 0)))]
		red.add_child(K.L(down, t.fb, 14, t.danger, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
		if not sv.is_empty() and int(h.get("hp_was", 0)) <= 0:
			red.add_child(DeathSaves.pips(t, int(sv.get("success", 0)), int(sv.get("fail", 0)), 18.0, Callable(), true))
	if h.get("then_save", false) == true and str(h.get("death", "")) != "dead":
		var nx := K.L("A save comes next%s." % (": tap here when you're done" if reacts.size() else ""), t.fb, 13, t.accent, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})
		nx.name = "SaveNext"
		red.add_child(nx)
	var secs := REACT_S if reacts.size() else SHOW_S
	red.add_child(_timer(holder, t, t.danger, secs))
	var card := K.P({"fill": Color(t.sheet.fill, 0.97), "radius": 16, "border": t.danger, "bw": 2.0, "shadow": true}, red, [14, 12, 14, 12])
	K.on_tap(card, holder.queue_free)
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	holder.add_child(card)
	if reacts.size():
		holder.add_child(_react_card(tree, ch, h, reacts, t, holder))

# A creature hit another player, and this one's Cutting Words can help (core/reactions.gd cutting; asked by
# core/table_net.gd _cut_in): what happened, and the same gold card, for as long as a reaction to a hit of your own.
static func ally_hit(tree: SceneTree, ch: Dictionary, e: Dictionary, reacts: Array) -> void:
	var t := _theme(ch)
	var holder := K.VB(8)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.set_meta("kind", "ally")
	holder.set_meta("hit", str(e.id))
	_layer(tree).add_child(holder)
	var sub := "%s%d vs AC %d · %d %s" % [str(e.attack) + " · " if str(e.get("attack", "")) != "" else "", int(e.roll), int(e.get("ac", 0)), int(e.get("taken", 0)), str(e.get("type", ""))]
	var v := K.VB(6, [K.HB(12, [_face(e, t, 40), K.expand(K.center_v(K.VB(0, [K.L("%s hits %s" % [str(e.get("from", "Something")), str(e.get("to", "?"))], t.fh, 18, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}),
		K.L(sub.strip_edges(), t.fb, 13, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})])))]), _timer(holder, t, t.accent, REACT_S)])
	var card := K.P({"fill": Color(t.sheet.fill, 0.97), "radius": 16, "border": Color(t.accent, 0.5), "bw": 1.5, "shadow": true}, v, [14, 10, 14, 10])
	K.on_tap(card, holder.queue_free)
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	holder.add_child(card)
	holder.add_child(_react_card(tree, ch, e, reacts, t, holder))

# Those cards go: that hit was undone (id; one of your own: only what it offers), or the reaction is spent (core/table_net.gd use_reaction: all of them, and
# what a hit of your own offers, but not the card it was spent on: "used").
static func ally_off(tree: SceneTree, id := "") -> void:
	var box := tree.root.get_node_or_null("HitCards/Box")
	for c in box.get_children() if box != null else []:
		if c.get_meta("used", false):
			continue
		if str(c.get_meta("kind", "")) == "ally" and (id == "" or str(c.get_meta("hit", "")) == id):
			c.queue_free()
		elif (id == "" or str(c.get_meta("hit", "")) == id) and c.has_node("ReactCard"):
			c.get_node("ReactCard").queue_free()

# A save the DM called for with nothing to take (a trap that knocks you prone, a spell's effect):
# what it was, the roll, and Made it or Failed (core/table_net.gd take_hit, save_only).
static func save_card(tree: SceneTree, ch: Dictionary, h: Dictionary) -> void:
	if ch.get("tester", false) == true:
		return  # a test player on the DM's device (core/play_test.gd): its card on the DM's screen shows it
	var t := _theme(ch)
	var box := _layer(tree)
	var made: bool = h.get("save_made", false) == true
	var col: Color = t.success if made else t.danger
	var holder := K.VB(8)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.set_meta("kind", "save")
	holder.name = "SaveResult"
	box.add_child(holder)
	var v := K.VB(6)
	var head := K.VB(0, [K.L(str(h.get("attack", "")) if str(h.get("attack", "")) != "" else str(h.get("from", "The DM")), t.fh, 20, t.text)])
	if str(h.get("attack", "")) != "":
		head.add_child(K.L(str(h.get("from", "")), t.fb, 13, t.text2))
	v.add_child(K.HB(12, [_face(h, t, 46), K.expand(K.center_v(head))]))
	var big := K.L("Made it" if made else "Failed", t.fh, 28, col)
	big.name = "SaveSaid"
	v.add_child(big)
	v.add_child(K.L(str(h.get("save_said", "")), t.fb, 13, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	# Saved again as their turn ended (core/table_net.gd _again_turns): over, or still in it. Three of a kind (Flesh to Stone): so far.
	var next := " You save again %s." % str(h.get("cond_next", "as your next turn ends")) if str(h.get("cond_next", "as your next turn ends")) != "" else ""
	if h.has("three_said") and str(h.get("cond_ended", "")) == "" and str(h.get("cond_put", "")) == "":
		v.add_child(K.L("%s.%s" % [str(h.three_said), next], t.fb, 15, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	if made and str(h.get("cond_ended", "")) != "":
		v.add_child(K.L("You're not %s any more." % str(h.cond_ended).to_lower().replace(", ", " or "), t.fb, 15, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	elif str(h.get("does_over" if made else "does_stay", "")) != "":  # Slowing Breath: no condition of its own
		v.add_child(K.L(("%s is over for you." % str(h.get("attack", "It"))) if made else ("It goes on: %s.%s" % [str(h.does_stay), next]), t.fb, 15, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	elif not made and str(h.get("cond_stay", "")) != "" and str(h.get("cond_put", "")) == "":
		v.add_child(K.L("Still %s.%s" % [str(h.cond_stay).to_lower().replace(", ", " and "), next], t.fb, 15, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	elif not made:
		var cp := str(h.get("cond_put", ""))
		# What a spell does besides a condition (Slow, Faerie Fire: data/in_app.json's "fail"), in its own words.
		var does := "; ".join(h.does) if h.get("does") is Array and (h.does as Array).size() else (str(h.get("fail", "")).substr(0, 60) if not h.has("rider") else "")
		var said := "You're %s now: it's on your sheet." % cp.to_lower().replace(", ", " and ") if cp != "" else (does.left(1).to_upper() + does.substr(1) + "." if does != "" else "Your DM says what happens.")
		v.add_child(K.L(said, t.fb, 13, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
		if (cp != "" or does != "") and str(h.get("cond_note", "")) != "":  # a spell's (Entangle: how to get free)
			v.add_child(K.L("The spell: " + str(h.cond_note).substr(0, 300), t.fb, 13, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	v.add_child(_timer(holder, t, col, SHOW_S + 2.0))
	var card := K.P({"fill": Color(t.sheet.fill, 0.97), "radius": 16, "border": col, "bw": 2.0, "shadow": true}, v, [14, 12, 14, 12])
	K.on_tap(card, holder.queue_free)
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	holder.add_child(card)

static func _react_card(tree: SceneTree, ch: Dictionary, h: Dictionary, reacts: Array, t: Dictionary, holder: Control) -> Control:
	var v := K.VB(8, [K.L("You could react", t.fh, 18, t.accent)])
	var row := K.flow(8)
	v.add_child(row)
	var gold := K.P({"fill": Color(t.sheet.fill, 0.97), "radius": 16, "border": t.accent, "bw": 2.0, "shadow": true}, v, [14, 10, 14, 12])
	for r in reacts:
		var b := _button(t, str(r.get("btn", r.name)), str(r.cost), t.accent, func():
			var net = TableNet.running(tree)
			if (net != null and net.reaction_spent()) or (str(r.effect) == "cut" and Reactions.Again._counter(ch, "Bardic Inspiration").is_empty()):
				holder.queue_free()  # spent meanwhile, on something else
				return
			holder.set_meta("used", true)
			Play.take_dice()
			var cast: Dictionary = load("res://core/fight.gd").spell_info(ch.spells[int(r.i)]) if str(r.kind) == "spell" else {}  # before it spends its use
			var msg := Reactions.use(ch, r.merged({"turn_key": net._turn_key() if net != null else ""}), h)
			var hand = load("res://ui/dice_hand.gd").new()  # its dice (Hellish Rebuke's, Deflect Missiles')
			hand.add_all(Play.take_dice())
			hand.fly(tree, ch, {"n": int(msg.get("dmg", msg.get("roll", msg.get("back", 0)))), "what": ": " + str(r.name)})
			if net != null:
				net._saved()
				if not cast.is_empty():  # on your own turn it counts as the turn's spell (core/fight.gd spell_block)
					net.spell_cast(cast.merged({"slot": str(Play.last_spent.get("key", "")) != ""}, true))
				net.send_react(msg)
			tree.call_group("cc_sheets", "outside_hit", 0)
			for c in v.get_children():
				c.queue_free()
			v.add_child(K.L("%s: sent to the DM" % str(r.name), t.fh, 17, t.accent))
			for ln in msg.get("lines", []):
				v.add_child(K.L(str(ln), t.fb, 13, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
			# A moment to read it, then the cards go.
			var tw = holder.get_meta("tween", null)
			if tw is Tween and tw.is_valid():
				tw.kill()
			var gone := func():
				var tw2 := holder.create_tween()
				tw2.tween_interval(3.0)
				tw2.tween_property(holder, "modulate:a", 0.0, 0.35)
				tw2.tween_callback(holder.queue_free)
			# All of it deflected: thrown back, for a point (core/after_hit.gd). The cards wait for the answer.
			var th: Control = AfterUi.throw_row(tree, ch, str(r.name), h, int(msg.get("back", 0)), t, holder.queue_free)
			if th != null:
				v.add_child(th)
			else:
				gone.call())
		b.size_flags_horizontal = Control.SIZE_FILL
		b.custom_minimum_size.x = 150 * K.S
		row.add_child(b)
	gold.mouse_filter = Control.MOUSE_FILTER_STOP
	gold.name = "ReactCard"
	return gold

# A short note on this device ("The DM gave back 5 HP (Shield)").
# took: something taken back off the sheet (a heal, the spoils): gold, not good news's green.
static func note(tree: SceneTree, ch: Dictionary, text: String, big := "", took := false) -> void:
	if ch.get("tester", false) == true:
		return  # a test player on the DM's device (core/play_test.gd): its card on the DM's screen shows it
	if big.length() > 14:
		# big is a short word or number ("+7", "Stable"): a sentence there doesn't wrap and squeezed the
		# text beside it to a letter a line (seen on the Lenovo, 2026-12-15). It joins the text.
		text = "%s %s" % [text, big]
		big = ""
	var t := _theme(ch)
	var col: Color = t.accent if took else t.success
	var holder := K.VB(0)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer(tree).add_child(holder)
	var v := K.HB(12, [K.expand(K.center_v(K.L(text, t.fb, 15, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})))])
	if big != "":
		v.add_child(K.center_v(K.L(big, t.fh, 20, col)))
	var inner := K.VB(6, [v])
	var card := K.P({"fill": Color(t.sheet.fill, 0.97), "radius": 16, "border": col, "bw": 2.0, "shadow": true}, inner, [14, 10, 14, 10])
	inner.add_child(_timer(holder, t, col, SHOW_S))
	K.on_tap(card, holder.queue_free)
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	holder.add_child(card)

# ---------- the DM: a player's death save ----------

const DEATH_S := 6.0

# "Sela · death save 14: a success", with the circles, for 6 seconds (the user, 2026-12-07: "the dm
# should see passes or fails also"). Tap to close. e: the history entry (core/table_net.gd death_saved).
static func death_card(tree: SceneTree, t: Dictionary, e: Dictionary) -> void:
	var box := _layer(tree)
	var holder := K.VB(0)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(holder)
	var said := str(e.get("said", ""))
	var good := said.begins_with("a success") or said.begins_with("up")
	var col: Color = t.success if good else t.danger
	var v := K.VB(6, [K.L("%s · death save%s" % [str(e.get("who", "A player")), " (real dice)" if e.get("real", false) else ""], t.fh, 19, t.text)])
	v.add_child(K.HB(14, [K.L(str(int(e.get("d", 0))), t.fh, 30, col), K.center_v(K.L(said.substr(0, 1).to_upper() + said.substr(1), t.fb, 17, col))]))
	if str(e.get("state", "")) != "":
		v.add_child(DeathSaves.pips(t, int(e.get("success", 0)), int(e.get("fail", 0)), 20.0, Callable(), true))
	v.add_child(_timer(holder, t, col, DEATH_S))
	var card := K.P({"fill": Color(t.sheet.fill, 0.97), "radius": 16, "border": col, "bw": 2.0, "shadow": true}, v, [14, 12, 14, 12])
	K.on_tap(card, holder.queue_free)
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	holder.add_child(card)

# ---------- the DM: a monster's save or grapple in 3D dice, when the DM picked them ----------

static var _breath := {}  # the monsters' d20s about to fly together: {hand, tids, who, what, then}

# The monster's d20, rolled here: fn(d) once it lies still, or at once with the quick message (the
# DM's pick: ui/dice_hand.gd monsters). An area spell's targets come one after the other: those of
# one breath fly as one throw. No 20's or 1's moment: a save has none in the rules.
# two: advantage or disadvantage, fn(d, d2) then.
# (Two saves of one creature's, Stunning Strike's and a push's: one throw too, both named.)
static func _monster_d20(tree: SceneTree, tk: Dictionary, what: String, fn: Callable, two := false) -> void:
	var d := randi_range(1, 20)
	var d2 := randi_range(1, 20)
	var got := fn.bind(d, d2) if two else fn.bind(d)
	if not DiceHand.monsters():
		got.call()
		return
	if _breath.is_empty():
		_breath = {"hand": DiceHand.new(), "tids": [], "who": str(tk.get("name", "It")), "what": what, "then": []}
		tree.create_timer(0.12).timeout.connect(_breath_fly.bind(tree))
	elif not str(_breath.what).contains(what):
		_breath.what = "%s, %s" % [_breath.what, what]
	_breath.hand.add(20, d)
	if two:
		_breath.hand.add(20, d2)
	if not str(tk.get("id", "")) in _breath.tids or str(tk.get("id", "")) == "":
		_breath.tids.append(str(tk.get("id", "")))
	_breath.then.append(got)

static func _breath_fly(tree: SceneTree) -> void:
	var b := _breath
	_breath = {}
	var one: bool = b.tids.size() == 1
	b.hand.fly_monster(tree, str(b.tids[0]) if one else "", "%s · %s" % [b.who if one else "%d monsters" % b.tids.size(), b.what])
	b.hand.then(func():
		for fn in b.then:
			fn.call())

# ---------- the DM: a player's reaction ----------

# Stays up until the DM picks; several stack. Damage goes on the monster's token through
# core/table_net.gd hurt_token, whatever screen is open.
# d20: its save, already rolled (3D dice: _monster_d20).
static func react(tree: SceneTree, t: Dictionary, r: Dictionary, net, d20 := 0, d20b := 0) -> void:
	# What changes its save (core/save_edge.gd): Hellish Rebuke is a spell, Wrath of the Storm isn't.
	var edge := {}
	if str(r.get("effect", "")) == "rebuke" and net != null:
		var is_sp: bool = str(r.get("name", "")) == "Hellish Rebuke"
		edge = SaveEdge.at(net, net.table_token(str(r.get("target_id", ""))), str(r.get("save", "")), {"magic": is_sp, "spell": str(r.get("name", "")) if is_sp else "",
			"half": true, "type": str(r.get("type", ""))})
	if d20 <= 0 and str(r.get("effect", "")) == "rebuke" and int(r.get("dc", 0)) > 0 and net != null and DiceHand.monsters():
		var whose: Dictionary = net.table_token(str(r.get("target_id", "")))
		if not load("res://core/monsters.gd").of(whose).is_empty() and int(edge.sure) == 0:
			var what_d := "%s save" % str(r.get("save", "")).substr(0, 3).to_upper()
			if int(edge.mode) != 0:
				_monster_d20(tree, whose, what_d, func(d: int, d2: int): react(tree, t, r, net, d, d2), true)
			else:
				_monster_d20(tree, whose, what_d, func(d: int): react(tree, t, r, net, d))
			return
	var box := _layer(tree)
	var holder := K.VB(0)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(holder)
	var v := K.VB(6, [K.L("%s reacts: %s" % [str(r.get("who", "A player")), str(r.get("name", ""))], t.fh, 19, t.accent)])
	for ln in r.get("lines", []):
		v.add_child(K.L(str(ln), t.fb, 14, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	var row := K.HB(8)
	v.add_child(row)
	var done := func(result: String):
		if net != null:
			net.log_put({"id": str(r.get("id", "")), "k": "react", "result": result})
		holder.queue_free()
	# 2014's Cutting Words: "The creature is immune if it can't hear you or if it's immune to being charmed" (SRD 5.1
	# p. 13; 5.2 hasn't the words). Only the DM's device knows, so the bard's die is spent.
	if str(r.get("name", "")) == "Cutting Words" and str(r.get("rules", "")) == "2014" and net != null:
		var deaf: bool = net.hushed(str(r.get("from_id", ""))) or _conds_of(net, str(r.get("from_id", ""))).any(func(c): return str(c.get("n", "")) == "Deafened")
		if deaf or "Charmed" in _immune_to(Monsters.now(net, net.table_token(str(r.get("from_id", ""))))):
			v.add_child(K.L("It can't hear it: no effect." if deaf else "It can't be charmed: no effect.", t.fb, 14, t.danger, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
			v.move_child(row, -1)
			row.add_child(_button(t, "No effect", "", t.accent, func(): done.call("No effect on it"), true))
	match str(r.get("effect", "")):
		"rebuke":
			# The app rolls the monster's save from its stat block (d20 + its bonus against the
			# player's DC), as it does for a player's spell: the line says the roll, a green check
			# marks that button, the DM taps it or overrules it with the other (the user,
			# 2026-12-09). Its resistances count. A token with no stat block: the DM's call, as before.
			var M = load("res://core/monsters.gd")
			var tk: Dictionary = net.table_token(str(r.get("target_id", ""))) if net != null else {}
			var st: Dictionary = M.now(net, tk)
			var typ := str(r.get("type", ""))
			var n := int(r.get("dmg", 0))
			var nh := n / 2
			var up := 0  # a golem's Absorption: what it gets back of it, failed or saved
			var uph := 0
			if not st.is_empty():
				up = M.absorbed(st, n, typ)
				uph = M.absorbed(st, nh, typ)
				if up > 0:
					v.add_child(K.L("Absorption: it gets that many HP back", t.fb, 13, t.accent, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
				var full: Array = M.after_defences(st, n, typ)
				n = int(full[0])
				nh = int(M.after_defences(st, nh, typ)[0])
				if edge.get("evade", false):  # an Assassin's Evasion: half on a fail, none on a success
					n = nh
					nh = 0
				if str(full[1]) != "":
					v.add_child(K.L(str(full[1]), t.fb, 13, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
			var saved = null
			var dc := int(r.get("dc", 0))
			var rolled := ""
			if not st.is_empty() and dc > 0:
				var d2 := (d20b if d20b > 0 else randi_range(1, 20)) if int(edge.get("mode", 0)) != 0 else 0
				var got := SaveEdge.roll(edge, st, str(r.get("save", "")), dc, d20, d2)
				SaveEdge.stagger_used(net, str(r.get("target_id", "")), edge)
				saved = got.made
				rolled = "%s's %s save: %s vs DC %d" % [str(r.get("target", "It")), str(r.get("save", "")).substr(0, 3).to_upper(), got.sum, dc]
				if SaveEdge.said(edge) != "":
					rolled += " (%s)" % SaveEdge.said(edge)
				if int(edge.get("sure", 0)) != 0:
					rolled = "%s's %s save (%s)" % [str(r.get("target", "It")), str(r.get("save", "")).substr(0, 3).to_upper(), edge.why]
				var said := K.L("%s: %s" % [rolled, "saved" if saved else "failed"], t.fb, 13, t.success, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})
				said.name = "RebukeRoll"
				v.add_child(said)
			v.move_child(row, -1)
			var why := "%s (%s)" % [str(r.name), str(r.get("who", ""))]
			if dc <= 0 and str(r.get("save", "")) == "":  # no save: a goliath's Storm's Thunder
				row.add_child(_button(t, "It takes %d" % n, "", t.danger, func():
					if net != null:
						net.hurt_token(str(r.get("target_id", "")), n - up, why, typ, "", up > 0, str(r.get("dev", "")))
					done.call("%s takes %d %s" % [str(r.get("target", "")), n, typ])))
				row.add_child(_button(t, "Not this time", "", t.text2, func(): done.call("Not allowed this time")))
				_react_show(t, v, holder)
				return
			var dm_call := func(is_saved: bool) -> String:
				return "" if saved == null or saved == is_saved else " (the DM's call: it rolled %s)" % ("a save" if saved else "a fail")
			row.add_child(_button(t, "Failed: %d" % n, "", t.danger, func():
				if net != null:
					net.hurt_token(str(r.get("target_id", "")), n - up, why, typ, "", up > 0, str(r.get("dev", "")))
				done.call("%s failed the save: %d %s%s" % [str(r.get("target", "")), n, typ, dm_call.call(false)]), saved == false))
			row.add_child(_button(t, "Saved: %d" % nh, "", t.accent, func():
				if net != null:
					net.hurt_token(str(r.get("target_id", "")), nh - uph, why, typ, "", uph > 0, str(r.get("dev", "")))
				done.call("%s saved: %d %s%s" % [str(r.get("target", "")), nh, typ, dm_call.call(true)]), saved == true))
		"shield":
			if r.get("misses", false):
				row.add_child(_button(t, "Undo the damage", "it misses now", t.accent, func():
					if net != null:
						net.fix_hit(str(r.get("hit", "")), -1, str(r.name))
					done.call("The hit misses: damage undone")))
			row.add_child(_button(t, "It still hits" if r.get("misses", false) else "OK", "", t.text2, func(): done.call("It still hits")))
		"halve":
			var back := int(r.get("back", 0))
			var how: Dictionary = r.how if r.get("how") is Dictionary else {}
			# [the button, the line under it, what History says]. Another reaction took some of the same hit already:
			# half is of what's left, which their own device works out (core/table_net.gd _fix_part).
			var w := ["Give back %d" % back, "half the damage", "Half the damage: %d back" % back]
			if how.has("cut"):
				w = ["Take %d off" % int(how.cut), "its damage roll", "%d off its damage roll" % int(how.cut)]
			elif how.has("off"):
				w = ["Take %d off" % int(how.off), "the damage", "%d off the damage" % int(how.off)]
			elif net != null and int(net.log_entry(str(r.get("hit", ""))).get("back", 0)) > 0:
				w = ["Halve it", "what's left of it", "Half the damage"]
			row.add_child(_button(t, w[0], w[1], t.accent, func():
				if net != null:
					net.fix_hit(str(r.get("hit", "")), back, str(r.name), how)
				done.call(w[2])))
			row.add_child(_button(t, "Not this time", "", t.text2, func(): done.call("Not allowed this time")))
		_:
			row.add_child(_button(t, "Got it", "", t.accent, func(): done.call("Seen by the DM")))
	_react_show(t, v, holder)

static func _react_show(t: Dictionary, v: Control, holder: Control) -> void:
	var card := K.P({"fill": Color(t.sheet.fill, 0.97), "radius": 16, "border": t.accent, "bw": 2.0, "shadow": true}, v, [14, 12, 14, 12])
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	holder.add_child(card)

# ---------- the DM: a player's attack on a monster ----------

const DM_S := 8.0  # the user, 2026-12-07: "for 8 seconds always, with option to ignore"

# "Sela hits Bandit": the damage goes on at once, so the monster's bar drops as a player's does
# (the user, 2026-12-07: they watched the bandit's bar after Magic Missile, and it waited for the
# DM's tap). The app decides as the rules do: the roll against the monster's AC; a spell with a
# saving throw rolls the monster's save (d20 + its bonus) against the caster's DC; one with neither
# (Magic Missile) hits; immunity, resistance and vulnerability to the damage type count. The red
# card says so for 8 seconds, with the other outcomes as buttons (it saved after all, it missed,
# undo). It works on any screen: the token is the table's (core/table_net.gd hurt_token).
# The token an attack comes from: the player's (their summoned weapon's, when it attacked: r.from_id).
static func _from_id(net, r: Dictionary) -> String:
	var from_id := str(r.get("from_id", ""))
	if from_id == "":
		var dev := str(r.get("dev", ""))
		for x in net.table_tokens():
			if x is Dictionary and not x.has("of") and dev != "" and (str(x.get("owner", "")) == dev or (x.get("me", false) and dev == net.device_id())):
				from_id = str(x.get("id", ""))
	return from_id

# A player's attack on the map, for every screen (ui/fx/attack_fx.gd): from their token (their
# summoned weapon's, when it attacked: r.from_id) to the target's.
static func attack_fx_line(net, r: Dictionary, to_id: String, how: String) -> void:
	if r.get("nofx", false) == true:
		return
	var from_id := _from_id(net, r)
	if from_id == "" or to_id == "":
		return
	net.log_put({"k": "fx", "fx": "attack", "from_id": from_id, "to_id": to_id, "attack": str(r.get("attack", "")).substr(0, 40),
		"type": str(r.get("type", "")).substr(0, 16), "glow": str(r.get("glow", "")).substr(0, 16), "how": how,
		"crit": r.get("crit", false) == true, "spell": r.get("spell", false) == true, "nat1": r.get("nat1", false) == true, "at": Time.get_unix_time_from_system()})

# Damage after the creature's immunity, resistance and vulnerability: [n, what it said]. Each part on
# its own: a spell's second part of another type (n2, typ2: Ice Storm's cold, Flame Strike's radiant),
# and parts, of n, a rider's own type ([{n, type}]: Hex's necrotic on a sword's hit, ui/sheet.gd
# _rider_add); the rest of n is typ.
static func _defended(st: Dictionary, n: int, typ: String, n2 := 0, typ2 := "", parts: Array = []) -> Array:
	var M = load("res://core/monsters.gd")
	var a: Array = M.after_defences(st, maxi(0, n - Play.parts_sum(parts)), typ)
	var got := int(a[0])
	var said := [str(a[1])]
	var up: int = M.absorbed(st, n - Play.parts_sum(parts), typ) + M.absorbed(st, n2, typ2)
	for p in parts:
		var x: Array = M.after_defences(st, int(p.n), str(p.type))
		got += int(x[0])
		up += M.absorbed(st, int(p.n), str(p.type))
		said.append(str(x[1]))
	if n2 > 0:
		var b: Array = M.after_defences(st, n2, typ2)
		got += int(b[0])
		said.append(str(b[1]))
	return [got, "; ".join(said.filter(func(x): return x != "")), up]

# Oil on a creature (core/gear_use.gd on_hit, "mast" p Oil on its fight entry): "if the target takes Fire damage before
# the oil dries, it takes an extra 5 Fire damage", both years. 5 more in each call that burns it (fire: it's the attack's
# own type, so a miss's or a made save's half is fire too), once: the call that stands uses it up (_oil_burns).
static func _oil_on(net, s: Dictionary, st: Dictionary, id: String, types: Array, fire: bool) -> void:
	if not ("fire" in types) or not net.in_fight():
		return
	var oil: Array = (Fight.entry(net.fight, id).get("mast", []) as Array).filter(func(m): return str(m.get("p", "")) == "Oil") if Fight.entry(net.fight, id).get("mast") is Array else []
	var more := int(Monsters.after_defences(st, 5, "fire")[0])
	if oil.is_empty() or more <= 0:
		return
	s["oil"] = (oil[0] as Dictionary).duplicate()
	for o in s.options:
		if int(o.k) > 0 and (fire or o.on):
			o.k = int(o.k) + more
			o["oil"] = true
	_note_add(s, "%d of it from the oil on it" % more)

static func _oil_burns(net, s: Dictionary, on: bool) -> void:
	if not s.has("oil") or on == (s.get("oil_used", false) == true):
		return
	s["oil_used"] = on
	var m: Dictionary = s.oil
	if on and str(net.role) == "guest":  # here at once too: Scorching Ray's next ray comes before the host's copy does
		Fight.mast_off(net.fight, str(s.id), str(m.uid))
	net.fight_op({"op": "mastery", "id": str(s.id), "p": "Oil", "by": str(m.by), "name": str(m.name), "uid": str(m.uid), "ends": int(m.get("ends", 10)), "on": not on})

# The conditions a creature can't have: "Poisoned, Charmed", or a list.
static func _immune_to(st: Dictionary) -> Array:
	var ci = st.get("cond_immune", "")
	return ((ci as Array) if ci is Array else Array(str(ci).split(",", false))).map(func(c): return str(c).strip_edges().capitalize()) + (["Poisoned"] if st.has("stone") else [])

# 2014's Sleep and Color Spray: a pool of hit points for everyone in the area (r.ids), shared out here, the
# lowest first (core/hp_pool.gd). A row each on one card, with the DM's own call beside it.
static func pool_attack(tree: SceneTree, t: Dictionary, r: Dictionary, net) -> void:
	var ids: Array = (r.get("ids", []) as Array).slice(0, 60) if r.get("ids") is Array else []
	var unmoved: Array = r.get("unmoved", []) if r.get("unmoved") is Array else []
	var them := ids.map(func(id): return HpPool.seen(net, str(id), unmoved, r.get("cond", []) if r.get("cond") is Array else []))
	var one := r.duplicate(true)
	for k in ["pool", "ids", "unmoved", "fx_wait", "marks"]:
		one.erase(k)
	var marks: Dictionary = r.get("marks", {}) if r.get("marks") is Dictionary else {}  # those the caster doesn't see (ui/sheet.gd _unseen_mark)
	for x in HpPool.share(clampi(int(r.get("pool", 0)), 0, 999), them):
		var mark: Dictionary = marks.get(str(x.id), {}) if marks.get(str(x.id)) is Dictionary else {}
		player_attack(tree, t, one.merged({"unseen": mark.get("unseen", false) == true, "seen": mark.get("seen", false) == true, "to_id": str(x.id), "fate": {"hit": x.hit, "how": str(x.how), "hp": int(x.hp), "hp_max": int(x.get("hp_max", 0)), "of": int(r.pool)}}, true), net)

# Turn Undead (core/channel.gd): one message for one use, a row here for each undead, those only the DM knows
# about too.
static func turn_attack(tree: SceneTree, t: Dictionary, r: Dictionary, net) -> void:
	var toks: Array = net.table_tokens()
	var mine: Dictionary = net.table_token(_from_id(net, r))
	var all: Array = Channel.records(r, toks, mine, maxi(1, int(net.grid_feet())))
	if all.is_empty():
		note(tree, net.ch, "%s's %s: no %s within 30 ft of them on the map." % [str(r.get("who", "A cleric")), str(r.get("attack", Channel.TURN)), "fiend or undead" if str(r.get("attack", "")) == Channel.Oath.UNHOLY else "undead"])
	for x in all:
		player_attack(tree, t, x, net)

# The players' attacks that may come once more (r.log: ui/sheet.gd _turn_watch), each as its card has it: {log id: s}.
static var _judged := {}

static func player_attack(tree: SceneTree, t: Dictionary, r: Dictionary, net, d20 := 0, d20b := 0) -> void:
	if net == null:
		return
	# A miss its player turned (Stroke of Luck, 2024's Peerless Skill): the same attack again, on the same line, while
	# the DM's call is still a miss.
	# (Every attack has an id, for what its player's device waits to hear of it: ui/sheet.gd _line_ids.)
	var log_id := str(r.get("log", "")).left(16)
	var line: Dictionary = net.log_entry(log_id) if log_id != "" else {}
	var again: bool = r.get("again", false) == true
	var old: Dictionary = _judged.get(log_id, {}) if again else {}
	if again and (line.is_empty() or not line.get("miss", false) or str(line.get("by_dev", "")) != str(r.get("dev", ""))):
		return
	if r.get("turning") is Dictionary:
		turn_attack(tree, t, r, net)
		return
	if r.has("after") and AfterUi.came(tree, t, r, net):  # what else a hit does, on that hit's own card
		return
	if int(r.get("pool", 0)) > 0:
		pool_attack(tree, t, r, net)
		return
	r = _by_hp(r, net.table_token(str(r.get("to_id", ""))))
	# What changes its save, or a spell on it (core/save_edge.gd): its traits, conditions and kind.
	var edge := SaveEdge.at(net, net.table_token(str(r.get("to_id", ""))), str(r.get("save_ab", "")), SaveEdge.how_of(r))
	# 2014's Phantasmal Killer and Weird: this damage is that of the save it makes as its turn ends, one save for both.
	var nap: Dictionary = TurnDue.again_of(net, str(r.get("to_id", "")), SrdSpells.called(str(r.get("attack", ""))), str(r.get("dev", ""))) if r.get("save", false) and int(r.get("dmg", 0)) > 0 and not r.has("cond") and net.in_fight() else {}
	var napped := U.dg(U.dg(nap, "did"), "nap")
	# A spell with a save, the DM's 3D dice on: the monster's d20 first, then all of this.
	if d20 <= 0 and r.get("save", false) and not r.has("roll") and str(r.get("save_ab", "")) != "" and int(r.get("dc", 0)) > 0 and DiceHand.monsters() and int(edge.sure) == 0 and not edge.none and napped.is_empty():
		var of_it: Dictionary = net.table_token(str(r.get("to_id", "")))
		var what_d := "%s save" % str(r.save_ab).substr(0, 3).to_upper()
		if int(edge.mode) != 0:
			_monster_d20(tree, of_it, what_d, func(d: int, d2: int): player_attack(tree, t, r, net, d, d2), true)
		else:
			_monster_d20(tree, of_it, what_d, func(d: int): player_attack(tree, t, r, net, d))
		return
	var M = load("res://core/monsters.gd")
	var id := str(r.get("to_id", ""))
	var tk: Dictionary = net.table_token(id)
	var st: Dictionary = M.now(net, tk)
	# What the weapon is made of (core/play.gd weapon_stuff); an app older than 2026-12-25 doesn't say.
	var wm := "spell" if r.get("spell", false) == true or r.get("magic", false) == true else str(r.get("wm", ""))
	if wm != "":
		st = st.merged({"wm": wm}, true)
	if str(r.get("past", "")) != "":
		st = st.merged({"past": str(r.past)}, true)
	var ac: int = int(tk.get("ac", st.get("ac", 0))) - Lasting.less(_conds_of(net, id))
	var n := int(r.get("dmg", 0))
	if edge.max and int(r.get("dmg_max", 0)) > n:
		n = int(r.dmg_max)  # 2014 Blight on a plant: "the spell deals maximum damage to it"
	var typ := str(r.get("type", ""))
	# A spell's second part of another type (Ice Storm's cold beside its bludgeoning): through the
	# creature's resistances on its own, and halved on its own on a save (Duet's SRD gaps, 2026-12-20, #7).
	var n2 := int(r.get("dmg2", 0))
	var typ2 := str(r.get("type2", "")) if n2 > 0 else ""
	# A rider of its own type, inside n (Hex's necrotic beside the sword's slashing; the audit, 2026-12-22:
	# a goblin resistant to slashing halved the Hex dice too).
	var parts := Play.hit_parts(r)
	var types := [typ] if typ != "" else []
	for p in parts:
		if not (str(p.type) in types):
			types.append(str(p.type))
	if typ2 != "" and not (typ2 in types):
		types.append(typ2)
	var spell_n: String = SrdSpells.called(str(r.get("attack", ""))) if r.get("spell", false) == true or r.get("magic", false) == true else ""
	var s := {"who": str(r.get("who", "A player")), "to": str(tk.get("name", r.get("to", "it"))), "art": str(tk.get("art", "")),
		"what": str(r.get("attack", "")), "type": " and ".join(types), "id": id, "why": "%s (%s)" % [str(r.get("attack", "")), str(r.get("who", ""))],
		"missing": tk.is_empty(), "applied": 0, "kind": "plain", "how": "", "log_id": log_id if log_id != "" and (again or line.is_empty()) else TableNet.new_id(), "dev": str(r.get("dev", "")),
		"breaks": r.get("breaks", false) == true, "conc_dc": int(r.get("conc_dc", 0)),  # Sleet Storm, on its concentration (_conc)
		"critical": r.get("crit", false) == true or r.get("critical", false) == true}  # critical: by a wider range, or on a paralyzed one, if it hits
	if again:
		s["again"] = true
		s["logged"] = true
	for k in ["was", "lost"]:  # what its miss did (Graze, half a cantrip) is this call's to give back
		if old.has(k):
			s[k] = old[k]
	if log_id != "" and s.log_id == log_id:
		_judged[log_id] = s
		if _judged.size() > 40:
			_judged.erase(_judged.keys()[0])
	var full: Array = _defended(st, n, typ, n2, typ2, parts)
	s["note"] = full[1]
	if r.get("stable", false) == true and str(tk.get("owner", "")) == "" and not tk.get("me", false):
		s["stable"] = true  # a 2014 giant spider's poison (core/beast_hit.gd rider): at 0 it lives, till the DM says it dies
		s["ko"] = true
	if r.get("unseen", false) == true:
		s["unseen"] = true  # the players don't know it's there, or what it is: its lines are the DM's alone
		s["seen"] = r.get("seen", false) == true  # but its chip may show (core/table_net.gd "cond")
	# The dice behind it, for History (ui/combat_log.gd roll_lines): the player's, and here its AC.
	s["rolls"] = CombatLog.clean_rolls(r.get("rolls", []))
	var lands := true
	if r.get("melee", false) == true:  # a Parry, a Heated Body (ui/hit_back.gd)
		s["melee"] = true
		s["by_id"] = _from_id(net, r)
	# 2024's Weapon Mastery (core/mastery.gd): done once it's known whether it hit (_mast_apply).
	var mast := Mastery.clean(r.get("mastery"))
	if str(r.get("attack", "")) == "Frost's Chill":  # sent as a Slow: by its own name, so it adds to the mastery's (core/fight.gd slows)
		mast = Mastery.of_spell("Frost's Chill", "2024")
	if not mast.is_empty():
		s["mast"] = mast
		s["by_id"] = _from_id(net, r)
	var after := AfterHit.clean(r.get("after"))
	if not after.is_empty():
		s["after"] = after
		s["by_id"] = _from_id(net, r)
	elif old.has("after"):  # (a hit called a miss, then turned)
		s["after"] = old.after
		s["by_id"] = old.get("by_id", "")
	# A natural 1 is here only for Graze: a miss whatever the total, with nothing else to decide.
	# (Or for Acid Arrow, half of whose damage lands on a miss: core/srd_spells.gd miss_half; an evoker's
	# cantrips in 2024 too: core/class_play.gd potent_cantrip.)
	var splash: bool = r.get("miss_half", false) == true
	var nat1: bool = r.get("nat1", false) == true and (Mastery.graze(mast) > 0 or splash)
	var gz: Array = _defended(st, Mastery.graze(mast) if not splash else (n - Play.parts_sum(parts)) / 2, typ)
	if r.get("fate") is Dictionary:  # a pool of hit points: no roll of its own (pool_attack)
		s.kind = "pool"
		lands = r.fate.get("hit", false) == true
		s.how = str(r.fate.get("how", ""))
		s["short"] = s.how
		s["pool_of"] = int(r.fate.get("of", 0))
		if str(tk.get("owner", "")) != "" or tk.get("me", false):
			s["sheet_hp"] = [int(r.fate.get("hp", 0)), int(r.fate.get("hp_max", 0))]  # a player's: their sheet's, not the token's
		s["options"] = [{"t": "It takes hold", "k": 0, "on": true}, {"t": "It doesn't", "k": 0, "on": false}]
		_conds_put(r, s, st, "")
	elif nat1:
		s.kind = "roll"
		lands = false
		if old.is_empty():
			sunder_off(net, id, sundered(net, id, _from_id(net, r)))  # an attack roll too, whatever it was
		s.how = "a natural 1"
		s["short"] = s.how
		s["options"] = [{"t": "Graze" if not splash else ("The splash" if str(r.get("attack", "")) == "Acid Arrow" else "Half of it"), "k": gz[0], "up": gz[2], "on": false}, {"t": "Undo", "k": 0, "on": false, "undo": true}]
	elif r.has("roll"):
		s.kind = "roll"
		# 2024's Sundering Blow: the next attack roll on it by another creature than the one who did it: +5.
		var by_id := _from_id(net, r)
		var broke := sundered(net, id, by_id)
		if not old.is_empty():
			broke = [old.sunder] if old.has("sunder") else []  # its +5 was this roll's
		if broke.size():
			s["sunder"] = broke[0]
			r = r.duplicate()
			r["roll"] = int(r.roll) + Mastery.SUNDER
			s.rolls.append(CombatLog.roll("%s's Sundering Blow" % str(broke[0].get("name", "?")), "+5 to hit"))
		if broke.size() and not old.has("sunder"):
			sunder_off(net, id, broke)
		if ac > 0:
			s["cov"] = {"n": 0, "auto": _auto_cover(tree, net, r, id), "ac": ac, "roll": int(r.roll), "crit": r.get("crit", false) == true, "sure": r.get("sure", false) == true}
			var cov0: Dictionary = old.get("cov", {})  # the cover it had, the DM's own call on it too
			if not cov0.is_empty():
				s.cov.auto = cov0.auto
				s.cov["dm"] = cov0.get("dm", false)
			HitBackUi.again(s, old)  # a Parry it had made that a miss
			lands = _cover_put(s, int(cov0.get("n", s.cov.auto.get("n", 0))))
		else:
			s.how = "rolled %d" % int(r.roll)
			s["short"] = s.how
		if broke.size():
			s.how += " · with +5 from %s's Sundering Blow" % str(broke[0].get("name", "?"))
		if edge.miss and lands:
			lands = false
			s.how = "%s · %s: a spell's attack misses it" % [s.how, edge.why]
		s["options"] = [{"t": "It hits", "k": full[0], "up": full[2], "on": true}, {"t": "It misses", "k": gz[0], "up": gz[2], "on": false}]
		_conds_put(r, s, st, "if it hits")
	elif r.get("save", false):
		s.kind = "save"
		var ab := str(r.get("save_ab", ""))
		var dc := int(r.get("dc", 0))
		if nap.size():
			s["nap"] = nap
		if napped.size():
			lands = napped.get("up", false) != true
			s.how = "%s its save as its turn ended" % ("it failed" if lands else "it made")
			s["short"] = s.how
		elif ab != "" and dc > 0:
			var d := d20 if d20 > 0 else randi_range(1, 20)
			var d2 := (d20b if d20b > 0 else randi_range(1, 20)) if int(edge.mode) != 0 else 0
			SaveEdge.stagger_used(net, id, edge)
			var b: int = M.save_bonus(st, ab)
			# Its save: the monster's own dice (its bonus is the DM's to tell).
			s.rolls.append(CombatLog.roll("%s save" % ab.substr(0, 3).to_upper(), "", "DC %d" % dc, false, true))
			s["cov"] = {"n": 0, "auto": _auto_cover(tree, net, r, id, true) if ab.to_lower().begins_with("dex") else {}, "ab": ab.substr(0, 3).to_upper(), "d": SaveEdge.best(edge, d, d2), "dice": SaveEdge.dice(d, d2), "edge": edge, "b": b, "dc": dc}
			lands = _cover_put(s, int(s.cov.auto.get("n", 0)))
		else:
			s.how = "roll its save; tap if it saved"
		var hp := parts.map(func(p): return {"n": int(p.n) / 2 if r.get("half", true) else 0, "type": p.type})
		# (Each type halved and rounded down on its own: the user's pick of the two readings, 2026-12-23.)
		var half: Array = _defended(st, ((n - Play.parts_sum(parts)) / 2 if r.get("half", true) else 0) + Play.parts_sum(hp), typ, n2 / 2 if r.get("half", true) else 0, typ2, hp)
		if spell_n == "Feeblemind":  # "takes 4d6 psychic damage and must make an Intelligence saving throw": the damage either way
			half = full
		if edge.evade:  # an Assassin's Evasion: half on a fail, none on a success
			full = half
			half = [0, "", 0]
			s.how = str(s.how) + " · Evasion"
		if edge.max:
			s.how = str(s.how) + " · a plant: the most it can do"
		if spell_n == "Harm":  # its maximum goes down with the damage of a failed save (_dm_apply)
			s["harm"] = str(r.get("ed", ""))
		if str(r.get("destroy", "")) != "":  # 2014's Destroy Undead: gone, no damage to resist (nor Undead Fortitude)
			full = [maxi(1, int(tk.get("hp", st.get("hp", 1)))), "", 0]
			s["gone"] = true
			s.how = str(s.how) + " · if it fails: destroyed (%s)" % str(r.destroy).left(30)
		s["options"] = [{"t": "It fails the save", "k": full[0], "up": full[2], "on": true}, {"t": "It saved", "k": half[0], "up": half[2], "on": false}]
		if r.get("dies", false) == true:  # Divine Word at 20 hit points or fewer
			_dies(s, full, tk, st)
			s.options[0].k = full[0]
			s.how = str(s.how) + " · if it fails: it dies"
		if not s.has("gone"):
			_conds_put(r, s, st, "if it fails")
		# A legendary monster may succeed instead (the user's pick B, 2026-12-12): one of its Legendary
		# Resistance a day, counted on its token.
		var lr: Array = M.lr_left(st, int(tk.get("lr", 0)), tk.get("lair", false) == true)
		if lr.size() and int(lr[0]) > 0:
			s.options.append({"t": "Legendary Resistance (%d left)" % int(lr[0]), "k": half[0], "up": half[2], "on": false, "lr": true})
		if half[0] > 0 or half[2] > 0:
			s.options.append({"t": "Undo", "k": 0, "on": false, "undo": true})
	else:
		if r.get("dies", false) == true:  # Power Word Kill
			_dies(s, full, tk, st)
			s.how = "it dies"
		s["options"] = [{"t": "It hits", "k": full[0], "up": full[2], "on": true}, {"t": "Undo", "k": 0, "on": false, "undo": true}]
		if r.has("mark"):  # 2024's Shining Smite, on a hit made already
			_conds_put(r, s, st, "")
	# A defence that hangs on the weapon: the other call is a button too.
	var other: Dictionary = M.weapon_call(st, typ) if n > 0 and s.kind in ["roll", "plain"] and not nat1 else {}
	if not other.is_empty():
		var o: Array = _defended(st.merged({"wm": other.wm}, true), n, typ, n2, typ2, parts)
		s.options.append({"t": other.t, "k": o[0], "up": o[2], "on": true, "note": o[1]})
	if str(r.get("then", "")) != "":  # after the damage (Searing Smite's save, which only ends it)
		s.how = " · ".join([str(s.how), str(r.then).substr(0, 160)].filter(func(x): return x != ""))
	_oil_on(net, s, st, id, types, typ == "fire")
	# A Net does nothing to a Huge creature (2024: it saves by itself), 2014's nor to a formless one.
	if lands and str(r.get("attack", "")) == "Net" and not tk.is_empty():
		var huge: bool = M.squares(M.token_size(tk)) > 2
		if huge or (not r.get("save", false) and (st.get("traits", []) as Array).any(func(x): return x is Dictionary and str(x.get("name", "")) == "Amorphous")):
			edge.none = true
			edge["seen"] = true
			edge.why = "it's %s for a net" % ("too big" if huge else "too formless")
	var first := 0 if lands or nat1 else 1
	# Holy water hurts only a fiend or an undead (both years). Said once it lands: a miss or a made save reads as on
	# any creature, and the players only ever see "no effect", never its kind.
	if lands and str(r.get("attack", "")) == "Holy Water" and str(st.get("type", "")) != "" and not SaveEdge._is(st, "fiend") and not SaveEdge._is(st, "undead"):
		edge.none = true
		edge["seen"] = true  # (a made save is what a spell's wrong target reads as, not a flask's)
		edge.why = "Holy Water hurts only fiends and undead"
	# A slaying arrow at a creature of another kind (core/ammo.gd): no save, and nothing more (half on a made one, too).
	var slays := str(r.get("slays", ""))
	if slays in Ammo.FOES and str(st.get("type", "")) != "" and not SaveEdge._is(st, slays):
		edge.none = true
		edge["seen"] = true
		edge.why = "it isn't %s" % Ammo.a_foe(slays)
	if edge.none:  # Hold Monster on a zombie: nothing happens to it; the DM's tap may still say it does
		s.options = s.options.filter(func(o): return not o.get("undo", false))
		first = s.options.size()
		s.erase("nap")
		s.options.append({"t": "No effect", "k": 0, "on": false, "none": true, "seen": edge.get("seen", false) or s.options.any(func(o): return not o.on and int(o.k) > 0)})
		s.how = edge.why
		s["short"] = edge.why
		lands = false
	if (edge.none or edge.miss) and s.get("cov") is Dictionary:
		s.cov["off"] = true
	if str(r.get("rides", "")) != "":  # another hit's own dice (ui/hit_back.gd _riders)
		s["rides"] = str(r.rides).left(40)
		first = HitBackUi.rides_on(s, first)
	s["pick"] = first
	# On every map (ui/fx/attack_fx.gd): it hits, misses, dodges (a DEX save made) or shrugs it off.
	attack_fx_line(net, r, id, "hit" if lands else ("miss" if s.kind == "roll" and not edge.none else ("save" if str(r.get("save_ab", "")).to_lower().begins_with("dex") else "resist")))
	var holder := _dm_holder(tree, s)
	if s.kind == "roll" or s.has("rides"):  # (a poison's dice with a save: core/table_net.gd wake asks whose they are)
		AfterUi.keep(s)
	var hits: Array = holder.get_meta("hits")
	var at := hits.find_custom(func(x): return is_same(x, old)) if not old.is_empty() else -1
	if at >= 0:
		hits[at] = s
	else:
		hits.append(s)
	holder.set_meta("s", s)
	_dm_apply(tree, t, net, s, holder, first)

# 2024's Sundering Blow on it ("the next attack roll made by another creature"): those by another than by_id. Used by that
# roll, and by a natural 1 the DM's device never gets (ui/sheet.gd _nat1_said).
static func sundered(net, id: String, by_id: String) -> Array:
	return U.ag(Fight.entry(net.fight, id), "mast").filter(func(m): return str(m.get("p", "")) == "Sunder" and str(m.get("by", "")) != by_id) if net.in_fight() else []

static func sunder_off(net, id: String, broke: Array) -> void:
	if broke.is_empty():
		return
	if str(net.role) == "guest":  # here at once too: Scorching Ray's next ray comes before the host's copy does
		Fight.mast_use(net.fight, id, "Sunder", str(broke[0].by))
	net.fight_op({"op": "mastery_used", "id": id, "p": "Sunder", "by": str(broke[0].by)})

# What hangs on the hit points the creature has as the spell reaches it (SRD 5.1 and 5.2): the DM's device has them,
# the caster's hasn't, and isn't told. dies: at 0 whatever it has left.
static func _by_hp(r: Dictionary, tk: Dictionary) -> Dictionary:
	if not (r.get("spell", false) == true or r.get("magic", false) == true) or tk.is_empty() or str(tk.get("owner", "")) != "" or tk.get("me", false):
		return r
	var st: Dictionary = Monsters.of(tk)
	var hp := int(tk.get("hp", tk.get("hp_max", st.get("hp", 1))))
	var y14 := str(r.get("ed", "")) != "2024"
	match SrdSpells.called(str(r.get("attack", ""))):
		"Power Word Kill":  # 100 or fewer: it dies; else 2014 nothing, 2024 the 12d12
			if hp <= 100:
				r = r.merged({"dies": true}, true)
				r.erase("fate")
			elif y14:
				r = r.merged({"fate": {"hit": false, "how": "it has no effect"}}, true)
		"Power Word Stun":  # 150 or fewer: Stunned; else 2014 nothing, 2024 "its Speed is 0 until the start of your next turn"
			if hp > 150:
				r = r.merged({"fate": {"hit": not y14, "how": "" if not y14 else "it has no effect"}, "cond": [], "fail": "speed 0 until the caster's next turn", "cond_note": ""}, true)
		"Divine Word":
			var by := {"cond": [], "fail": "no effect", "cond_note": ""}
			if hp <= 20:
				by = {"cond": [], "dies": true}
			elif hp <= 30:
				by = {"cond": ["Blinded", "Deafened", "Stunned"], "cond_note": "For an hour."}
			elif hp <= 40:
				by = {"cond": ["Blinded", "Deafened"], "cond_left": 100, "cond_note": "For 10 minutes."}
			elif hp <= 50:
				by = {"cond": ["Deafened"], "cond_left": 10, "cond_note": "For a minute."}
			if (by.cond as Array).size():
				by["fail"] = ""  # the conditions say it
			if ["celestial", "elemental", "fey", "fiend"].any(func(k): return SaveEdge._is(st, k)):
				by["cond_note"] = (str(by.get("cond_note", "")) + " Back to its own plane, and it can't return for 24 hours.").strip_edges()
				if hp > 50:
					by["fail"] = "back to its own plane"
			r = r.merged(by, true)
	return r

# It dies, with no damage to resist and no Undead Fortitude: the card's k is what it has left.
static func _dies(s: Dictionary, full: Array, tk: Dictionary, st: Dictionary) -> void:
	s["dies"] = true
	s["gone"] = true
	s["said_n"] = int(full[0])  # what History says it took (_dm_log)
	full[0] = maxi(1, int(tk.get("hp", tk.get("hp_max", st.get("hp", 1)))))
	full[1] = ""

# The card this hit goes on. The same player's hits close together (Scorching Ray, Extra Attack, Magic Missile at
# three) join the card still up: one card, a row for each hit (the user's pick, 2026-12-07: A in
# mockups/shots/app/dm-join-cards-options.png).
static func _dm_holder(tree: SceneTree, s: Dictionary) -> Control:
	var box := _layer(tree)
	var holder: Control = null
	for c in box.get_children():
		if str(c.get_meta("kind", "")) == "dm_hit" and str(c.get_meta("who", "")) == s.who and not c.is_queued_for_deletion():
			holder = c
	if holder == null:
		holder = K.VB(0)
		holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
		holder.set_meta("kind", "dm_hit")
		holder.set_meta("who", s.who)
		holder.set_meta("hits", [])
		holder.visible = not TableNet.is_tester(str(s.dev))  # a play test's strip says it: the map stays in sight
		box.add_child(holder)
	return holder

# ---------- cover (core/cover.gd: half +2, three-quarters +5 to AC and DEX saves) ----------

# The map's cover for the creature a player's attack or DEX save is at, from the attacker, or from
# where an area spell lands (r.origin). What pays no heed to it (r.no_cover: Sacred Flame, a Wand of
# the War Mage's half) is taken off here; the DM's tap can still put it on.
static func _auto_cover(tree: SceneTree, net, r: Dictionary, id: String, area := false) -> Dictionary:
	var o = r.get("origin")
	var got: Dictionary = load("res://ui/target_pick.gd").cover_of(tree, _from_id(net, r), id, Vector2(float(o[0]), float(o[1])) if o is Array and o.size() == 2 else null, area)
	return {} if int(got.get("n", 0)) <= int(r.get("no_cover", 0)) else got

# Counts n of cover (0, 2 or 5) in this attack or save: its words (how, short, History's roll) and
# whether it lands now.
static func _cover_put(s: Dictionary, n: int) -> bool:
	var c: Dictionary = s.cov
	var was := str(s.get("how", ""))
	var head := str(c.get("head", ""))
	c.n = n
	var why_ac := ([Cover.SHORT[n]] if n > 0 else []) + ([str(c.parry_name)] if c.has("parry") else [])
	var with := (" (%s)" % ", ".join(why_ac)) if why_ac.size() else ""
	var lands := true
	if c.has("roll"):
		var ac := int(c.ac) + n + int(c.get("parry", 0))
		var sure: bool = c.get("sure", false) and not c.crit  # 2014's Stroke of Luck: the miss is a hit
		lands = c.crit or sure or int(c.roll) >= ac
		c["head"] = "%d%s vs AC %d%s" % [int(c.roll), " (natural 20)" if c.crit else (", Stroke of Luck," if sure else ""), ac, with]
		s["short"] = "%d%s vs AC %d%s" % [int(c.roll), " (20)" if c.crit else (" (Luck)" if sure else ""), ac, with]
		CombatLog.set_vs(s.rolls, "to hit", "AC %d%s" % [ac, with])
	else:
		var b := int(c.b)
		var edge: Dictionary = c.get("edge", {})
		var bane := SaveEdge.less(edge)
		var tot := int(c.d) + b + n - bane  # (c.d: the die that counts already)
		lands = tot < int(c.dc)
		var why := SaveEdge.said(edge)
		var sum := "%s = %d" % [SaveEdge.sum_said(edge, str(c.get("dice", "d20 (%d)" % int(c.d))), b, n), tot]
		c["head"] = "%s save: %s vs DC %d%s" % [c.ab, sum, int(c.dc), (" (%s)" % why) if why != "" else ""]
		s["short"] = "%s save %d vs DC %d%s%s%s" % [c.ab, tot, int(c.dc), with, (", %s" % why) if why != "" else "", (", exhaustion" if int(edge.get("tired", 0)) > 0 else "") + (", Slow" if int(edge.get("slow", 0)) > 0 else "") + (", Bane" if bane + int(edge.get("aura", 0)) > int(edge.get("tired", 0)) + int(edge.get("slow", 0)) else "")]
		if int(edge.get("sure", 0)) != 0:  # paralyzed: no die decides it
			lands = int(edge.sure) < 0
			sum = "%s by itself: %s" % ["fails" if lands else "succeeds", edge.why]
			c["head"] = "%s save %s" % [c.ab, sum]
			s["short"] = c.head
		for x in s.rolls:
			if str(x.get("t", "")).begins_with("%s save" % c.ab):
				x["t"] = "%s save %s" % [c.ab, sum]
	# What the rest of the card wrote after it (" · if it fails: paralyzed") stays.
	s.how = str(c.head) + (was.substr(head.length()) if head != "" and was.begins_with(head) else "")
	return lands

# The DM's tap on the card's cover: counted again, and the roll decides again.
static func _dm_cover(tree: SceneTree, t: Dictionary, net, s: Dictionary, holder: Control, n: int) -> void:
	s.cov["dm"] = true
	if s.options[s.pick].on:
		s["on_pick"] = int(s.pick)  # "A magic weapon" stays picked while it still hits (a review, 2026-12-25)
	_dm_apply(tree, t, net, s, holder, int(s.get("on_pick", 0)) if _cover_put(s, n) else 1)

# Whether a card's cover can matter: an attack roll, or a DEX save. (Not for a spell that does nothing to
# it, or whose attacks miss it: a tap on the cover turned "No effect" into a save; the review, 2026-12-23.)
static func _cover_fits(s: Dictionary) -> bool:
	return s.get("cov") is Dictionary and not s.get("missing", false) and not s.cov.get("off", false) and (s.cov.has("roll") or str(s.cov.get("ab", "")) == "DEX")

# Puts option k on (the HP moves by the difference from what's on now), then redraws the card.
# late: the card may have gone (its CON save's dice landed after a tap on it): the call still counts.
static func _dm_apply(tree: SceneTree, t: Dictionary, net, s: Dictionary, holder: Control, k: int, late := false) -> void:
	if not late and not is_instance_valid(holder):
		return
	HitBackUi.settle(tree, t, net, s, holder, k)
	var want := int(s.options[k].k)
	var tk: Dictionary = {} if s.missing else net.table_token(s.id)
	if s.has("harm") and int(s.get("cut", 0)) > 0 and not tk.is_empty():
		net.token_put(s.id, {"hp_max": int(tk.get("hp_max", 1)) + int(s.cut)})  # counted anew below
		tk = net.table_token(s.id)
		s["cut"] = 0
	if s.has("sheet_hp"):
		s["was"] = int(s.sheet_hp[0])
		s["hp"] = int(s.sheet_hp[0])
		s["hp_max"] = int(s.sheet_hp[1])
	elif not tk.is_empty():
		var mx := int(tk.get("hp_max", load("res://core/monsters.gd").of(tk).get("hp", 1)))
		var now := int(tk.get("hp", mx))
		if not s.has("was"):
			s["was"] = now
		# What it would have without this card (other hits since stay), less this call's damage:
		# a 7 on a goblin at 3 took 3, so "It misses" gives 3 back, not 7.
		var h0 := now + int(s.get("lost", 0))
		if str(s.get("harm", "")) == "2014":
			want = mini(want, maxi(0, h0 - 1))  # "The damage can't reduce the target's hit points below 1"
		var up := int(s.options[k].get("up", 0)) if h0 > 0 else 0  # a golem's Absorption: back, not off
		var to := clampi(h0 - want + up, 0, mx)
		s["healed"] = to - clampi(h0 - want, 0, mx)
		if _fort(tree, t, net, s, holder, k, h0, want, tk):
			to = 1
		var out: bool = s.get("ko", false) == true and h0 > 0 and to <= 0
		if out and not s.has("stable") and ko_year(net, s) == "2024":
			to = 1
		if not s.has("naps"):
			s["naps"] = net.naps(str(s.id))  # asleep before this hit: only then its damage wakes it, now or counted again
		if to != now:
			net.hurt_token(s.id, now - to, s.why, s.type, s.log_id, s.get("unseen", false) == true, "", s.naps)
		if out != (s.get("ko_on", false) == true):
			s["ko_on"] = out
			knocked_put(net, str(s.id), to if out else -1)
			if s.has("stable") and net.in_fight():  # "poisoned for 1 hour, even after regaining hit points, and is paralyzed while poisoned"
				for n in ["Poisoned", "Paralyzed"].filter(func(c): return not c in _immune_to(Monsters.of(tk))):
					net.fight_op({"op": "cond", "id": str(s.id), "n": n, "on": out, "left": -1, "undo": not out, "uid": str(s.log_id)})
		s["lost"] = h0 - to
		if s.has("harm") and s.options[k].get("on", false) == true:  # its maximum lower by as much, never under 1 (both years)
			s["cut"] = mini(want, mx - 1)
			mx -= int(s.cut)
			net.token_put(s.id, {"hp_max": mx})
			tk = net.table_token(s.id)
		s["hp"] = int(tk.get("hp", to))
		s["hp_max"] = mx
	# Legendary Resistance: one used when it's picked, given back when the DM picks another.
	var lr_on: bool = s.options[k].get("lr", false) == true
	if lr_on != (s.get("lr_used", false) == true) and not tk.is_empty():
		net.token_put(s.id, {"lr": maxi(0, int(tk.get("lr", 0)) + (1 if lr_on else -1))})
		s["lr_used"] = lr_on
		if lr_on:
			s.how = str(s.how) + " · Legendary Resistance"
		else:
			s.how = str(s.how).replace(" · Legendary Resistance", "")
	s.applied = want
	s.pick = k
	_oil_burns(net, s, s.options[k].get("oil", false) == true)
	_conc(tree, t, net, s, holder, tk)
	var burns: bool = want > 0 and net.averse_to(Monsters.of(tk), str(s.type))
	if burns != (s.get("averse", false) == true):
		s["averse"] = burns
		net.averse(str(s.id), burns, str(s.log_id))
	var stops: bool = want > 0 and TurnHarm.stops(Monsters.of(tk), str(s.type))  # a troll's Regeneration
	if stops != (s.get("noregen", false) == true):
		s["noregen"] = stops
		net.no_regen(str(s.id), stops, str(s.log_id))
	if s.has("nap") and net.in_fight():
		load("res://ui/turn_due.gd").nap_card(net, s.nap, s.options[k].get("on", false) != true)
	_cond_apply(net, s, s.options[k].get("on", false) == true and (s.kind in ["save", "roll", "pool"] or s.has("mark")) and not s.options[k].get("undo", false))
	HitBackUi.heat(net, s)
	_mast_apply(tree, t, net, s, holder)
	_dm_log(net, s)
	if is_instance_valid(holder):
		_dm_redraw(tree, t, net, s, holder)

# Undead Fortitude (core/monsters.gd fort_rolls): whether a zombie this call would drop stays up at 1 HP.
# Its CON save is rolled once for the hit, on the DM's device; the DM may say otherwise (f.dm). With the
# monsters' 3D dice it stands at 1 until they land. fort_line says it on the card, fort_said for everyone.
static func _fort(tree: SceneTree, t: Dictionary, net, s: Dictionary, holder: Control, k: int, hp: int, dmg: int, tk: Dictionary) -> bool:
	var f: Dictionary = s.get("fort", {})
	s["fort_line"] = ""
	s["fort_said"] = ""
	s.rolls.erase(f.get("roll"))
	f["wait"] = false
	var st: Dictionary = Monsters.of(tk)
	var boar := HitBackUi.tough(net, s, hp, dmg, tk, st)
	if boar != 0:
		return boar > 0
	if s.get("gone", false) == true or not Monsters.fort_rolls(st, hp, dmg, str(s.type), s.get("critical", false) == true):
		return false
	s["fort"] = f
	if not f.has("d"):
		if DiceHand.monsters():
			f["wait"] = true
			s.fort_line = "Undead Fortitude: its CON save…"
			if not f.get("asked", false):
				f["asked"] = true
				var hid := holder.get_instance_id() if is_instance_valid(holder) else 0
				_monster_d20(tree, tk, "CON save", func(d: int):
					var kept := SaveEdge.staggered_d20(net, str(s.id), d)
					f["d"] = kept[0]
					f["why"] = kept[1]
					f["less"] = SaveEdge.bane_d4(net, str(s.id))
					f["tired"] = SaveEdge.tired_at(net, str(s.id))
					if is_instance_valid(net):
						_dm_apply(tree, t, net, s, instance_from_id(hid) as Control if hid != 0 else null, int(s.pick), true))
			return true
		var got_d := SaveEdge.staggered_d20(net, str(s.id), randi_range(1, 20))
		f["d"] = got_d[0]
		f["why"] = got_d[1]
		f["less"] = SaveEdge.bane_d4(net, str(s.id))
		f["tired"] = SaveEdge.tired_at(net, str(s.id))
	var got := Monsters.fort_save(st, dmg, int(f.d), int(f.get("less", 0)), int(f.get("tired", 0)))
	f["up"] = f.dm if f.has("dm") else got.up
	var dis := (", " + str(f.why)) if str(f.get("why", "")) != "" else ""  # Staggering Blow
	var bane := (", " + SaveEdge.off_said(int(got.less), int(got.tired))) if int(got.less) > 0 else ""
	f["roll"] = CombatLog.roll("Undead Fortitude, CON save", str(got.dice) + dis, "DC %d" % int(got.dc), false, true)
	s.rolls.append(f.roll)
	s.fort_line = "Undead Fortitude: CON save %d%s%s vs DC %d: %s%s" % [int(got.tot), dis, bane, int(got.dc), "it stays up at 1 HP" if f.up else "it goes down", " (your call)" if f.has("dm") else ""]
	s.fort_said = "Undead Fortitude: it stays up" if f.up else "Undead Fortitude fails"
	return f.up

# Knocking a creature out (the attacker's choice "the instant the damage is dealt", with a melee attack): 2014 it
# stays at 0, unconscious and stable; 2024 at 1 hit point, Unconscious. Kept as the condition's uid, "ko0" or "ko1":
# the hit points it was left with, and more than those wake it (knocked_watch).
const KO := ["ko0", "ko1"]

static func ko_year(net, s: Dictionary) -> String:
	return net._surprise_year(str(s.get("dev", ""))) if str(s.get("dev", "")) != "" else Monsters.table_year()

static func knocked(net, id: String) -> bool:
	return net != null and net.in_fight() and Fight.holds_of(Fight.entry(net.fight, id), "Unconscious").any(func(h): return str(h.get("uid", "")) in KO)

# hp: what it was left with; -1: it isn't knocked out after all.
static func knocked_put(net, id: String, hp: int) -> void:
	if not net.in_fight() or Fight.entry(net.fight, id).is_empty():
		return  # no fight: no turn order to put the condition in
	if hp >= 0:
		load("res://ui/turn_due.gd").burst_back(net, id)  # not dead: nothing burst
	for uid in KO if hp < 0 else ["ko%d" % clampi(hp, 0, 1)]:
		if hp >= 0 or Fight.holds_of(Fight.entry(net.fight, id), "Unconscious").any(func(h): return str(h.get("uid", "")) == uid):
			net.fight_op({"op": "cond", "id": id, "n": "Unconscious", "on": hp >= 0, "left": -1, "uid": uid, "undo": hp < 0})

# "until it regains any Hit Points" (the DM's device, with grapple_watch). A DC 10 Medicine check or the end of a
# Short Rest: the DM takes it off.
static func knocked_watch(net) -> void:
	for x in net.fight.get("list", []).duplicate():
		for h in Fight.holds_of(x, "Unconscious"):
			var uid := str(h.get("uid", ""))
			if uid in KO and int(net.table_token(str(x.id)).get("hp", 0)) > int(uid.right(1)):
				net.fight_op({"op": "cond", "id": str(x.id), "n": "Unconscious", "on": false, "left": -1, "uid": uid})

# The card's button for it: a melee attack that brought a monster to 0 (within 10 ft, as far as the map knows).
static func _ko_word(net, s: Dictionary) -> String:
	if (s.kind != "roll" and not s.has("stable")) or s.missing or s.has("sheet_hp") or s.get("fort", {}).get("wait", false):
		return ""
	if s.get("ko_on", false) == true:
		return "It dies"
	if int(s.get("hp", 1)) > 0 or int(s.applied) <= 0 or str(net.table_token(str(s.id)).get("owner", "")) != "":
		return ""
	if s.has("stable"):
		return "It lives"
	var by: Dictionary = net.table_token(_from_id(net, {"dev": s.get("dev", "")}))
	return "" if by.has("c") and load("res://ui/target_pick.gd").gap(by, net.table_token(str(s.id))) > 2 else "Knock it out"

static func _dm_ko(tree: SceneTree, t: Dictionary, net, s: Dictionary, holder: Control) -> void:
	s["ko"] = s.get("ko_on", false) != true
	_dm_apply(tree, t, net, s, holder, int(s.pick))

# The DM's own call on it, "" for none, and its button.
static func _fort_word(s: Dictionary) -> String:
	if str(s.get("fort_line", "")) == "" or s.fort.get("wait", false):
		return ""
	return "It goes down" if s.fort.up else "It stays up at 1"

static func _dm_fort(tree: SceneTree, t: Dictionary, net, s: Dictionary, holder: Control) -> void:
	s.fort["dm"] = not s.fort.up
	_dm_apply(tree, t, net, s, holder, int(s.pick))

# A monster that concentrates (core/table_net.gd "conc") and takes this damage: its CON save, one for each hit, rolled
# once and counted again when the DM changes the call. The DM's alone: conc_line on the card, a History line of its own.
static func _conc(tree: SceneTree, t: Dictionary, net, s: Dictionary, holder: Control, tk: Dictionary) -> void:
	var c: Dictionary = s.get("mconc", {})
	s["conc_line"] = ""
	c["wait"] = false
	if not c.has("spell"):
		c["spell"] = net.conc_of(str(s.id))
	if tk.is_empty() or str(c.spell) == "":
		return
	s["mconc"] = c
	var up := true
	if s.get("breaks", false) == true and s.kind == "save" and s.options[s.pick].get("on", false) == true and int(tk.get("hp", 1)) > 0:
		up = c.get("dm", false)
		c["up"] = up
		s.conc_line = "Concentration on %s: %s" % [str(c.spell), "it holds (your call)" if up else "it ends with the failed save"]
	elif (int(s.applied) > 0 and int(s.get("hp", 0)) > 0) or (int(s.get("conc_dc", 0)) > 0 and int(tk.get("hp", 1)) > 0):  # (at 0 it ends without a save: core/table_net.gd _mconc_tick)
		if not c.has("d"):
			var rolled := func(d: int):
				var kept := SaveEdge.staggered_d20(net, str(s.id), d)
				c["d"] = kept[0]
				c["why"] = kept[1]
				c["less"] = SaveEdge.bane_d4(net, str(s.id))
				c["tired"] = SaveEdge.tired_at(net, str(s.id))
			if DiceHand.monsters():
				c["wait"] = true
				s.conc_line = "Concentration on %s: its CON save…" % str(c.spell)
				if not c.get("asked", false):
					c["asked"] = true
					var hid := holder.get_instance_id() if is_instance_valid(holder) else 0
					_monster_d20(tree, tk, "CON save", func(d: int):
						rolled.call(d)
						if is_instance_valid(net):
							_dm_apply(tree, t, net, s, instance_from_id(hid) as Control if hid != 0 else null, int(s.pick), true))
				return
			rolled.call(randi_range(1, 20))
		var got := Monsters.conc_save(Monsters.of(tk), int(s.applied) if int(s.applied) > 0 else -int(s.conc_dc), int(c.d), str(tk.get("ed", Monsters.table_year())), int(c.get("less", 0)), int(c.get("tired", 0)))
		up = c.dm if c.has("dm") else got.up
		c["up"] = up
		s.conc_line = Monsters.conc_said(str(c.spell), got, up, str(c.get("why", ""))) + (" (your call)" if c.has("dm") else "")
	if up == (c.get("ended", false) == true):  # it changed
		if up and net.conc_of(str(s.id)) == "":
			net.conc_put(str(s.id), str(c.spell))
			c["ended"] = false
		elif not up and net.conc_of(str(s.id)) == str(c.spell):
			net.conc_put(str(s.id), "")
			c["ended"] = true
	if s.conc_line != "" or c.has("logged"):
		c["logged"] = true
		net.log_put({"id": str(s.log_id) + ":conc", "k": "fight", "dm_only": true, "at": Time.get_unix_time_from_system(),
			"text": "%s: %s" % [str(tk.get("name", "")), str(s.conc_line) if s.conc_line != "" else "Concentration on %s: no save, that hit did nothing" % str(c.spell)]})

# The DM's own call on it, "" for none, and its button.
static func _conc_word(s: Dictionary) -> String:
	if str(s.get("conc_line", "")) == "" or s.mconc.get("wait", false):
		return ""
	return "It stops concentrating" if s.mconc.up else "It keeps concentrating"

static func _dm_conc(tree: SceneTree, t: Dictionary, net, s: Dictionary, holder: Control) -> void:
	s.mconc["dm"] = not s.mconc.up
	_dm_apply(tree, t, net, s, holder, int(s.pick))

# What a spell puts on the creature beside its damage, or with none, read into the card's state (s). when:
# "if it fails", or "if it hits" for one with an attack.
# What a failed save put on it, as a card says it: Turn Undead's two conditions are one word.
static func _cond_words(s: Dictionary) -> String:
	return "Turned" if s.get("turned", false) == true else " and ".join(s.cond)

static func _conds_put(r: Dictionary, s: Dictionary, st: Dictionary, when: String) -> void:
	# What it leaves on the creature for the rolls after it (Guiding Bolt, Faerie Fire, Bane: core/fight.gd mast_put).
	if str(r.get("mark", "")) in ["Guiding", "Outlined", "Baned"]:
		s["mark"] = str(r.mark)
		s["mark_by"] = {"dev": str(r.get("dev", "")), "spell": str(r.get("attack", "")).left(60) if r.get("conc", false) == true else ""}
	# A condition on a failed save (data/in_app.json "save_cond": Hold Person): on its turn-order entry
	# while "It fails the save" is picked (or "It hits": 2024 Ray of Sickness); held by the caster's
	# concentration (core/table_net.gd spell_end takes it off).
	var conds: Array = (r.get("cond", []) as Array).filter(func(c): return str(c) in load("res://core/play.gd").CONDITIONS or str(c) == Channel.TURNED or Lasting.is_one(str(c))) if r.get("cond") is Array else []
	var immune := _immune_to(st)
	if r.get("cond_all", false) == true and conds.size() and str(conds[0]) in immune:
		conds = [conds[0]]  # Hypnotic Pattern: Incapacitated only while Charmed by it
	var imm_said := conds.filter(func(c): return str(c) in immune)
	conds = conds.filter(func(c): return not (str(c) in immune))
	if imm_said.size() and when != "":
		s.how = str(s.how) + " · immune to %s" % " and ".join(imm_said).to_lower()
	if conds.size():
		s["cond"] = conds.slice(0, 3)
		if r.get("turns", false) == true:
			s["turned"] = true  # (a card's word for it, _cond_words)
		s["cond_dev"] = str(r.get("dev", ""))
		s["cond_by"] = {"dev": str(r.get("dev", "")), "spell": str(r.get("conc_sp", r.get("attack", ""))).substr(0, 60)} if r.get("conc", false) == true or (r.get("turns", false) == true and str(r.get("ed", "")) == "2024") else {}
		# A spell with no concentration to end it (2024 Color Spray): off after its own turns, else it
		# stayed until the DM took it off (Duet's SRD gaps, 2026-12-20, #1).
		s["cond_left"] = clampi(int(r.get("cond_left", -1)), 1, 100) if int(r.get("cond_left", -1)) > 0 else -1
		if str(r.get("till", "")) in ["start", "end"]:
			s["cond_till"] = str(r.till)  # of the caster's next turn (2024 Ray of Sickness)
		if when != "":
			s.how = str(s.how) + " · %s: %s" % [when, " and ".join(s.cond).to_lower()]
			if str(r.get("fail", "")) != "" and Lasting.of(conds).is_empty():  # and what else it does, in words (core/fill_in.gd on_fail.words)
				s.how = str(s.how) + ", " + str(r.fail).substr(0, 60)
		if r.get("cond_wake", false) == true:
			s["cond_wake"] = true  # Sleep: damage ends it (core/table_net.gd wake)
		if str(r.get("cond_again", "")) != "":
			s["cond_again"] = str(r.cond_again).left(40)  # Hold Person, 2024's Sleep: it saves again as its turn ends
		if r.get("cond_three") is Dictionary:  # Flesh to Stone, Contagion: till three are made, or three failed
			s["cond_again"] = Fight.three_said(str(r.cond_three.get("again", "")).left(40), 0, 0)
			s["cond_then"] = {"conds": U.ag(r.cond_three, "then")}
		if s.has("cond_again") or str(r.get("cond_hurt", "")) != "":  # (core/turn_due.gd cause)
			s["of"] = {"n": str(r.get("attack", "")).left(60), "dev": str(r.get("dev", "")), "magic": r.get("spell", false) == true or r.get("magic", false) == true, "ed": str(r.get("ed", "")).left(4)}
			if str(r.get("cond_hurt", "")) != "":
				s.of["hurt"] = str(r.cond_hurt).left(60)  # Dominate Person: a save each time it takes damage
		if r.get("cond_only", false) == true:
			s["cond_only"] = true  # Abjure Foes: one of move, an action, a bonus action
		if r.get("cond_stays") is Array:
			s["cond_stays"] = r.cond_stays
		if str(r.get("cond_note", "")) != "":
			_note_add(s, str(r.cond_note).substr(0, 300))  # after what its resistances did
	elif str(r.get("fail", "")) != "":  # what a failed save does, in words (2024 Phantasmal Force)
		s["fail"] = str(r.fail).substr(0, 60)
		s.how = " · ".join([str(s.how), when + ", " + s.fail if when != "" else s.fail].filter(func(x): return x != ""))
		_note_add(s, str(r.get("cond_note", "")).substr(0, 300))

# More to a card's note, on each option with a note of its own too ("A magic weapon"): theirs hid it.
static func _note_add(s: Dictionary, more: String) -> void:
	for x in [s] + (s.get("options", []) as Array).filter(func(o): return o.has("note")):
		x["note"] = " · ".join([str(x.get("note", "")), more].filter(func(w): return w != ""))

# A save spell's condition (s.cond) on its creature's fight entry, or off again when the DM picks
# "It saved" or Undo. Only in a fight (conditions live in it).
static func _cond_apply(net, s: Dictionary, on: bool) -> void:
	if s.has("mark") and net != null and net.in_fight() and not s.get("missing", false) and (s.get("mark_on", false) == true) != on:
		s["mark_on"] = on
		net.fight_op({"op": "mastery", "id": str(s.id), "p": str(s.mark), "by": _from_id(net, s.mark_by), "name": str(s.who), "uid": str(s.log_id), "on": on,
			"till": "end" if s.mark == "Guiding" else "", "spell": str(s.mark_by.spell), "dev": str(s.mark_by.dev)})
	if not (s.get("cond") is Array) or (s.cond as Array).is_empty() or net == null or s.get("missing", false):
		return
	if (s.get("cond_on", false) == true) == on:
		return
	s["cond_on"] = on  # what the card says, in a fight or not
	if not net.in_fight():
		return  # no fight: no turn order to put it in (the card says so)
	var by: Dictionary = s.get("cond_by", {}) if s.get("cond_by") is Dictionary else {}
	for n in s.cond:
		var op := {"op": "cond", "id": str(s.id), "n": str(n), "on": on, "left": int(s.get("cond_left", -1)) if on else -1, "undo": not on, "why": str(s.get("why", "")), "uid": str(s.log_id)}
		if s.get("unseen", false) == true:
			op["secret"] = true
			op["seen"] = s.get("seen", false) == true
		if on and s.get("cond_wake", false) == true:
			op["wake"] = true
		if on and s.get("cond_only", false) == true:
			op["only"] = true
		if on and s.has("cond_again") and not (s.get("cond_stays") is Array and n in s.cond_stays):
			op["again"] = s.cond_again
			op["then"] = s.get("cond_then", {})
		if on and s.has("of") and not (s.get("cond_stays") is Array and n in s.cond_stays):
			op["of"] = s.of
		# (One that stays when the spell ends, Earthquake's Prone, isn't its concentration's to take off.)
		if on and not by.is_empty() and not (s.get("cond_stays") is Array and n in s.cond_stays):
			op["by"] = str(by.get("dev", ""))
			op["spell"] = str(by.get("spell", ""))
		if on and s.has("cond_till"):
			op.merge({"till": s.cond_till, "till_by": _from_id(net, {"dev": str(s.get("cond_dev", ""))}), "left": maxi(1, int(op.left)) + 1}, true)
		if on and str(s.get("cond_dev", "")) != "":
			op["who"] = load("res://core/reminders.gd").id_of_dev(net, str(s.cond_dev))  # "Charmed by Mira", concentrating or not
		net.fight_op(op)
		# 2024's Sleep and Flesh to Stone, taken back after a later save too (ui/turn_due.gd nap: the same uid).
		for w in ["Unconscious"] + U.ag(U.dg(s, "cond_then"), "conds"):
			if not on and s.has("cond_again") and Fight.holds_of(Fight.entry(net.fight, str(s.id)), w).any(func(h): return str(h.get("uid", "")) == str(s.log_id)):
				net.fight_op(op.merged({"n": w}, true))

# ---------- 2024's Weapon Mastery (core/mastery.gd) ----------

# What the weapon's mastery does with this hit (or Graze's miss), put on now and taken back when the DM
# changes the call: mast_line says it on the card, mast_said for everyone (a monster's save bonus is the
# DM's to tell). m.dm: the DM's own word on Topple (it fell) or Push (pushed).
static func _mast_apply(tree: SceneTree, t: Dictionary, net, s: Dictionary, holder: Control) -> void:
	var m: Dictionary = s.get("mast", {}) if s.get("mast") is Dictionary else {}
	if (m.is_empty() and not s.has("after")) or s.get("missing", false) or net == null:
		return
	var o: Dictionary = s.options[s.pick]
	var hit: bool = o.get("on", false) == true and not o.get("undo", false)
	var up: bool = hit and int(s.get("hp", 1)) > 0 and not s.get("fort", {}).get("wait", false)  # nothing more happens to one that's down
	if s.has("after"):
		AfterUi.apply(tree, t, net, s, holder, up)
	if m.is_empty():
		return
	s["mast_line"] = ""
	s["mast_said"] = ""
	var who := str(s.who)
	match str(m.p):
		"Graze":
			if not hit and not o.get("undo", false) and int(s.applied) > 0:
				s.mast_line = "Graze: a miss still deals %d" % int(s.applied)
				s.mast_said = "Graze"
		"Sap", "Slow", "Vex", "Hamstring", "Stagger", "Sunder", "Oil", "NoReact", "Addle", "NoHeal", "Lit":
			var on: bool = up and (not str(m.p) in ["Slow", "Vex"] or int(s.applied) > 0 or m.has("spell")) and str(s.get("by_id", "")) != "" and net.in_fight()
			if on != (s.get("mast_on", false) == true):
				s["mast_on"] = on
				var op := {"op": "mastery", "id": str(s.id), "p": str(m.p), "by": str(s.by_id), "name": who, "uid": str(s.log_id), "on": on}
				if m.has("spell"):
					op.merge({"till": m.till, "spell": m.spell})
				net.fight_op(op)
				if str(m.p) == "NoHeal" and str(m.ed) == "2014" and SaveEdge._is(Monsters.of(net.table_token(str(s.id))), "undead"):
					net.fight_op(op.merged({"p": "Grave", "uid": str(s.log_id) + "g", "till": "end"}, true))
			if on and m.has("spell"):
				s.mast_line = "%s: %s" % [m.spell, Fight.spell_said(m, who)]
				s.mast_said = s.mast_line
			elif on:
				s.mast_line = {"Sap": "Sap: disadvantage on its next attack, until %s's turn" % who, "Slow": "Slow: 10 ft less speed until %s's turn" % who,
					"Vex": "Vex: %s's next attack on it has advantage" % who, "Hamstring": "Hamstring Blow: 15 ft less speed until %s's turn" % who,
					"Stagger": "Staggering Blow: disadvantage on its next save, no opportunity attacks, until %s's turn" % who,
					"Sunder": "Sundering Blow: +5 on the next attack on it by anyone but %s" % who,
					"Oil": "Covered in oil: 5 more fire if fire hurts it within a minute"}[str(m.p)]
				s.mast_said = s.mast_line
		"Burn":  # Alchemist's Fire (core/gear_use.gd on_hit): on its fight entry, and off with another call
			up = up or (hit and TurnDue.clings(net, str(s.id)))  # a troll at 0 isn't dead yet: that's when the fire is thrown
			if up != (s.get("mast_on", false) == true):
				s["mast_on"] = up
				if up:
					net.harm_put(str(s.id), TurnHarm.burning(str(m.ed)), str(s.log_id))
				else:
					net.harm_off(str(s.id), "", str(s.log_id))
			if up:
				s.mast_line = "Burning: 1d4 fire at the start of each of its turns, until it's put out"
				s.mast_said = "it's burning"
		"Topple", "Beast":
			_topple(tree, t, net, s, holder, m, up)
		"Push", "Forceful":
			_mast_push(net, s, m, up)
		"Tumble":
			_tumble(net, s, m, up)
	if m.has("push"):  # Repelling Blast with Chill Touch and its kin (Mastery.clean): both, each said
		var own := [str(s.mast_line), str(s.mast_said)]
		s["mast_line"] = ""
		s["mast_said"] = ""
		_mast_push(net, s, m.push, up)
		s["mast_line"] = " · ".join([own[0], str(s.mast_line)].filter(func(x): return x != ""))
		s["mast_said"] = " · ".join([own[1], str(s.mast_said)].filter(func(x): return x != ""))

# Topple: the creature's CON save, rolled once for this hit on the DM's device, and Prone on a failed one
# (it's left alone if it was Prone already). What a druid's beast's hit puts on goes the same way (core/beast_hit.gd
# clean: m has conds, and ab and dc when there's a save, size: the biggest it works on).
static func _topple(tree: SceneTree, t: Dictionary, net, s: Dictionary, holder: Control, m: Dictionary, up: bool) -> void:
	var tk: Dictionary = net.table_token(str(s.id))
	var st: Dictionary = Monsters.now(net, tk)
	var beast: bool = str(m.p) == "Beast"
	var ab := str(m.get("ab", "con"))
	var all: Array = m.get("conds", ["Prone"])
	var conds := all.filter(func(c): return not c in _immune_to(st))
	var name := str(m.get("name", "Topple"))
	var immune: bool = not all[0] in conds
	var big: bool = m.has("size") and load("res://core/footing.gd").rank(net, tk) > MonsterSaves.SIZES.find(str(m.size))
	immune = immune or big
	if up and not immune and not m.has("d") and m.has("dc"):
		# A save as any other (core/save_edge.gd): 2024's Staggering Blow counts for it, and is used up by it.
		if not m.has("edge"):
			m["edge"] = SaveEdge.at(net, tk, ab, {"cond": conds, "year": str(m.get("ed", "2024"))})
		var two: bool = int(m.edge.mode) != 0
		if DiceHand.monsters() and int(m.edge.sure) == 0:
			if not m.get("asked", false):
				m["asked"] = true
				_monster_d20(tree, tk, "%s save" % ab.to_upper(), func(d: int, d2 := 0):
					m["d2"] = d2
					m["d"] = d
					_mast_again(tree, t, net, s, holder), two)
			s.mast_line = "%s: its %s save…" % [name, ab.to_upper()]
			return
		m["d"] = randi_range(1, 20)
		m["d2"] = randi_range(1, 20) if two else 0
	var edge: Dictionary = m.get("edge", {})
	var got := SaveEdge.roll(edge, st, ab, int(m.get("dc", 99)), int(m.get("d", 0)), int(m.get("d2", 0)))
	var fails: bool = not got.made or not m.has("dc")
	if m.has("d") and not m.get("logged", false):
		m["logged"] = true
		SaveEdge.stagger_used(net, str(s.id), edge)
		s.rolls.append(CombatLog.roll("%s save" % ab.to_upper(), got.sum, "DC %d" % int(m.dc), false, true))
	var fell: bool = up and not immune and (m.dm if m.has("dm") else fails)
	if fell != (m.get("fell", false) == true):
		m["fell"] = fell
		if net.in_fight() and beast and fell:
			var by: Dictionary = net.table_token(str(s.get("by_id", "")))
			load("res://ui/dm_card.gd")._put_on(net, by if not by.is_empty() else {"id": str(s.get("by_id", ""))}, m.merged({"conds": conds}, true), str(s.id), str(s.log_id) + "p")
		elif net.in_fight():
			for i in range(conds.size() - 1, -1, -1):  # (Restrained first: the end of a grapple takes what came with it)
				net.fight_op({"op": "cond", "id": str(s.id), "n": conds[i], "on": fell, "left": -1, "uid": str(s.log_id) + "p"})
	if not up:
		return
	if immune:
		s.mast_line = "%s: it's too big (%s or smaller)" % [name, m.size] if big else "%s: it can't be %s" % [name, AfterUi.CANT.get(all[0], str(all[0]).to_lower())]
		s.mast_said = s.mast_line
		return
	var said := ("falls prone" if fell else "stays up") if all[0] == "Prone" else (" and ".join(conds) if fell else "not %s" % str(all[0]).to_lower())
	if not m.has("dc"):
		s.mast_said = "%s: %s" % [name, said]
		s.mast_line = s.mast_said + (" (your call)" if m.has("dm") else "") + (_hands_gone(net, s, m) if fell else "")
		return
	s.mast_line = "%s: %s save %d vs DC %d: %s%s%s%s" % [name, ab.to_upper(), got.tot, int(m.dc), said, " (%s)" % SaveEdge.said(edge) if SaveEdge.said(edge) != "" else "", " (%s)" % SaveEdge.off(edge) if SaveEdge.off(edge) != "" else "", " (your call)" if m.has("dm") else ""]
	s.mast_said = "%s: %s" % [name, said]

# A beast's grapple while it holds another already ("can't bite another target"): said to the DM, never stopped, as for a
# monster's own (ui/dm_card.gd _grab_lines).
static func _hands_gone(net, s: Dictionary, m: Dictionary) -> String:
	if int(m.get("most", 0)) <= 0 or not net.in_fight():
		return ""
	var held: Array = load("res://core/reminders.gd").holds(net, Fight.entry(net.fight, str(s.get("by_id", "")))).filter(func(h): return str(h.id) != str(s.id))
	return ". It's holding %s already: it can't hold another till it lets go" % " and ".join(held.map(func(h): return str(h.name))) if held.size() >= int(m.most) else ""

# A goliath's Hill's Tumble (core/gifts.gd): "you can give that target the Prone condition", "a Large or smaller
# creature", no save (SRD 5.2). Off again when the DM undoes it, unless it was Prone already.
static func _tumble(net, s: Dictionary, m: Dictionary, up: bool) -> void:
	var tk: Dictionary = net.table_token(str(s.id))
	var big: bool = not tk.is_empty() and Monsters.squares(Monsters.token_size(tk)) > 2
	var immune: bool = "Prone" in _immune_to(Monsters.of(tk))
	var fell: bool = up and not big and not immune
	if fell != (m.get("fell", false) == true):
		m["fell"] = fell
		if net.in_fight():
			net.fight_op({"op": "cond", "id": str(s.id), "n": "Prone", "on": fell, "left": -1, "uid": str(s.log_id) + "p"})
	if up:
		s.mast_line = "It falls prone" if fell else ("It's too big to knock over (Large or smaller)" if big else "It can't be knocked prone")
		s.mast_said = s.mast_line

# Push: up to 10 ft straight away from the attacker, on every map; back where it stood when the DM
# changes the call. (A warlock's Repelling Blast is a Push too: 2014's any size, m.any.)
static func _mast_push(net, s: Dictionary, m: Dictionary, up: bool) -> void:
	var tk: Dictionary = net.table_token(str(s.id))
	if tk.is_empty():
		return
	var force: bool = str(m.p) == "Forceful"  # Brutal Strike's: 15 ft, and any size
	var name := "Forceful Blow" if force else "Push"
	if not force and not m.get("any", false) and Monsters.squares(Monsters.token_size(tk)) > 2:
		s.mast_line = "Push: it's too big to push" if up else ""
		s.mast_said = s.mast_line
		return
	var on: bool = up and m.get("dm", true) == true
	if not on:
		if m.get("from") is Array:
			_put_token(net, tk, int(m.from[0]), int(m.from[1]))
			m.erase("from")
			m.erase("n")
		if up:
			s.mast_line = "%s: not moved (your call)" % name
			s.mast_said = "not pushed"
		return
	var ft := maxi(1, int(net.grid_feet()))
	var want := (Mastery.FORCE_FT if force else Mastery.PUSH_FT) / ft
	if not m.has("n"):
		var at := [int(tk.get("c", 0)), int(tk.get("r", 0))]
		m["n"] = _shove_away(net, net.table_token(str(s.get("by_id", ""))), tk, want)
		if int(m.n) > 0:
			m["from"] = at
	s.mast_line = "%s: no room behind it" % name if int(m.n) <= 0 else ("%s: %d ft back%s" % [name, int(m.n) * ft, "" if int(m.n) >= want else ", then something's in the way"])
	s.mast_said = s.mast_line

# The DM's own call on the card: it stays up after all, it isn't pushed.
static func _dm_mast(tree: SceneTree, t: Dictionary, net, s: Dictionary, holder: Control) -> void:
	var m: Dictionary = s.mast.get("push", s.mast)
	m["dm"] = not (m.get("fell", false) == true) if str(m.p) in ["Topple", "Beast"] else not (m.get("dm", true) == true)
	_mast_again(tree, t, net, s, holder)

static func _mast_again(tree: SceneTree, t: Dictionary, net, s: Dictionary, holder: Control) -> void:
	_mast_apply(tree, t, net, s, holder)
	_dm_log(net, s)
	if is_instance_valid(holder):
		_dm_redraw(tree, t, net, s, holder)

# That call's button, "" for none.
static func _mast_word(s: Dictionary) -> String:
	var m: Dictionary = s.get("mast", {}) if s.get("mast") is Dictionary else {}
	m = m.get("push", m)
	var o: Dictionary = s.options[s.pick]
	if m.is_empty() or not o.get("on", false) or int(s.get("hp", 1)) <= 0 or str(s.get("mast_line", "")) == "":
		return ""
	if str(m.p) == "Beast" and str(m.conds[0]) != "Prone" and (m.has("dm") or m.get("fell", false)):
		return ("Not %s" if m.get("fell", false) else "It's %s") % str(m.conds[0]).to_lower()
	if str(m.p) in ["Topple", "Beast"] and (m.has("d") or m.has("dm") or m.get("fell", false)):
		return "It stays up" if m.get("fell", false) else "It falls prone"
	if str(m.p) in ["Push", "Forceful"] and (m.has("n") or m.get("dm", true) == false):
		return ("Don't push it" if int(m.get("n", 0)) > 0 else "") if m.get("dm", true) == true else "Push it"
	return ""

static func _dm_redraw(tree: SceneTree, t: Dictionary, net, s: Dictionary, holder: Control) -> void:
	var tw = holder.get_meta("tween") if holder.has_meta("tween") else null
	if tw is Tween and tw.is_valid():
		tw.kill()
	holder.modulate.a = 1.0
	for c in holder.get_children():
		c.queue_free()
	var hits: Array = holder.get_meta("hits", [s])
	holder.add_child(_dm_card(tree, t, net, s, holder) if hits.size() <= 1 and str(s.get("kind", "")) != "wait" else _dm_group(tree, t, net, hits, holder))

# A player caught in another's area spell rolls their own save with real dice (core/table_net.gd
# _hit_in): a row in that spell's card says it's waiting, with "Type the number" for a roll said
# out loud (the user's pick, 2026-12-08: A in mockups/shots/app/dm-save-wait-options.png). Their
# own number, or the DM's, fills the row in and the button goes.
static func save_wait(tree: SceneTree, t: Dictionary, w: Dictionary, net) -> void:
	var box := _layer(tree)
	var who := str(w.get("who", ""))
	var holder: Control = null
	for c in box.get_children():
		if str(c.get_meta("kind", "")) == "dm_hit" and str(c.get_meta("who", "")) == who and not c.is_queued_for_deletion():
			holder = c
	if holder == null:
		holder = K.VB(0)
		holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
		holder.set_meta("kind", "dm_hit")
		holder.set_meta("who", who)
		holder.set_meta("hits", [])
		box.add_child(holder)
	var s := {"kind": "wait", "who": who, "what": str(w.get("what", "")), "to": str(w.get("to", "")), "hid": str(w.get("hid", "")),
		"dev": str(w.get("dev", "")), "ab": str(w.get("ab", "")), "dc": int(w.get("dc", 0)), "bonus": int(w.get("bonus", 0)),
		"half": w.get("half", true), "only": w.get("only", false) == true, "applied": 0, "type": "", "done": false,
		"ev": str(w.get("ev", "")), "luck": str(w.get("luck", ""))}
	# From a device older than these two words: its sheet here says (the DM's copy).
	if not w.has("ev") and net != null and net.has_method("sheet_for"):
		var sh: Dictionary = net.sheet_for(str(s.dev))
		if not sh.is_empty():
			s.ev = Play.evasion(sh, str(s.ab).substr(0, 3).to_lower(), s.half == true)
			s.luck = Play.lucky(sh)
	holder.get_meta("hits").append(s)
	if not holder.has_meta("wait_cb"):
		var cb := func(): _wait_check(tree, t, net, holder)
		holder.set_meta("wait_cb", true)
		net.combat_changed.connect(cb)
		holder.tree_exiting.connect(func():
			if net.combat_changed.is_connected(cb):
				net.combat_changed.disconnect(cb))
	_wait_check(tree, t, net, holder)
	_dm_redraw(tree, t, net, holder.get_meta("s", s), holder)

# A waiting save came in (its line in the history now has what they took): the row says so.
static func _wait_check(tree: SceneTree, t: Dictionary, net, holder: Control) -> void:
	if not is_instance_valid(holder):
		return
	var changed := false
	for x in holder.get_meta("hits", []):
		if str(x.get("kind", "")) == "wait" and not x.done:
			var e: Dictionary = net.log_entry(str(x.hid))
			if e.has("taken"):
				x.done = true
				x.applied = int(e.taken)
				x.type = str(e.get("type", ""))
				x["said"] = str(e.get("note", ""))
				x["made"] = e.get("saved", false) == true
				changed = true
	if changed:
		_dm_redraw(tree, t, net, holder.get_meta("s", holder.get_meta("hits")[0]), holder)

static func _wait_row(tree: SceneTree, t: Dictionary, net, s: Dictionary) -> Control:
	var wait_col: Color = t.accent
	var ab := str(s.ab).substr(0, 3).to_upper()
	var line := ""
	var big := ""
	if s.done:
		# "DEX save: their d20 (9) + 2 = 11 vs DC 14: failed" → shorter
		line = str(s.get("said", "")).split(";")[0].replace(" save: their d20", " save, their d20")
		big = ("%d %s" % [int(s.applied), str(s.type).to_lower()]).strip_edges() if int(s.applied) > 0 else "No damage"
		if s.get("only", false):
			big = "Made it" if s.get("made", false) else "Failed"
	elif s.has("typed"):
		line = "%s save: %d sent to their device…" % [ab, int(s.typed)]
	else:
		line = "Waiting for their %s save (DC %d)…" % [ab, int(s.dc)]
	var words := K.VB(0, [K.L(str(s.to), t.fb, 15, t.text), K.L(line, t.fb, 12, wait_col if not s.done else t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})])
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var row := K.HB(10, [K.center_v(_player_face(net, str(s.to), t, 40)), words])
	if s.done:
		row.add_child(K.center_v(K.L(big, t.fh, 20, t.danger if int(s.applied) > 0 or (s.get("only", false) and not s.get("made", false)) else (t.success if s.get("only", false) else t.text2))))
	elif not s.has("typed"):
		row.add_child(K.center_v(_chip(t, "Type the number", t.accent, func():
			var r: Dictionary = await RollPad.ask(tree, t, "%s's %s save" % [str(s.to), ab], "d20", int(s.bonus),
				save_pad_note(int(s.dc), s.get("only", false) == true, s.half == true, str(s.get("ev", "")), str(s.get("luck", ""))), str(s.to))
			r = await RollPad.lucky_again(tree, t, "%s's %s save" % [str(s.to), ab], int(s.bonus), r, str(s.get("luck", "")), "", str(s.to))
			if r.has("n") and not s.done:
				s["typed"] = int(r.n)
				net.send_save_num(str(s.dev), str(s.hid), int(r.n))
				for c in _layer(tree).get_children():
					if c.get_meta("hits", []).has(s):
						_dm_redraw(tree, t, net, c.get_meta("s", s), c))))
	return row

# The words on the DM's pad for a player's save said out loud: the DC and what a success does, Evasion's
# own on a DEX save for half (core/play.gd evasion: none on a success, half on a fail; the audit,
# 2026-12-22: the pad said half on a success), and a halfling's 1 that they roll again (core/play.gd
# lucky). The DM's card has the same pad (ui/dm_card.gd _asked_rows).
static func save_pad_note(dc: int, only: bool, half: bool, ev: String, luck: String) -> String:
	var said := "The number on their d20. DC %d" % dc
	if not only:
		said += (": no damage on a success, half on a fail (%s)" % ev) if ev != "" else (": %s on a success" % ("half damage" if half else "no damage"))
	said += "."
	if luck != "":
		said += " %s: a 1 is rolled again, so type the new roll." % luck
	return said

# The card's one line in the history, kept up to date as the DM changes the call (a hit, a miss,
# it saved, undone), instead of a line for each change (downside 3, 2026-12-07 21:40).
static func _dm_log(net, s: Dictionary) -> void:
	var o: Dictionary = s.options[s.pick]
	var e := {"id": s.log_id}
	if o.get("undo", false):
		if not s.has("logged"):
			return
		e["undone"] = true  # the rest stays: "undone · was 7 fire"
	else:
		e.merge({"k": "hit", "from": s.why, "to": s.to, "art": s.art, "type": s.type, "monster": true, "undone": false,
			"taken": int(s.applied), "miss": s.kind == "roll" and not o.on and not o.get("none", false), "saved": s.kind == "save" and not o.on and not o.get("seen", false), "none": o.get("none", false) == true or (s.kind == "pool" and not o.on),
			"how": s.how, "note": _note_of(s) if _note_on(s) else "",
			"by_dev": str(s.get("dev", "")), "to_id": str(s.get("id", ""))})  # for the rewards' "most damage"
		if s.get("unseen", false) == true:
			e["dm_only"] = true
		if s.get("dies", false) == true and o.on:  # not what it had left: that's the DM's
			e.merge({"dies": true, "taken": int(s.said_n)}, true)
		if s.has("mast") or s.has("after"):
			e["mast"] = " · ".join([str(s.get("mast_said", "")), str(s.get("after_said", ""))].filter(func(x): return x != ""))
		if s.has("after"):  # which of them took hold (core/turn_due.gd hit_off)
			e["after_on"] = (s.after["do"] as Array).map(func(x): return str(x.get("now", ""))).filter(func(p): return p != "")
		if s.has("after") and not s.get("after_wait", false):
			e["after"] = str(s.get("after_said", ""))  # its player hears it (ui/sheet.gd _after_heard)
		e["parry"] = HitBackUi.parry_said(s)  # its player's phone says so (core/table_net.gd _log_merge)
		if s.has("fort") or s.has("ko"):
			e["fort"] = " · ".join([str(s.get("fort_said", "")), ("stable, not dead: poisoned and paralyzed for 1 hour" if s.has("stable") else "knocked out, not dead") if s.get("ko_on", false) == true else ""].filter(func(x): return x != ""))
		if s.get("rolls", []).size():
			e["rolls"] = s.rolls
		if not s.missing and not (s.has("sheet_hp") and int(s.hp_max) <= 0):  # (a player whose sheet isn't here: not "down")
			e.merge({"hp": int(s.hp), "hp_max": int(s.hp_max), "down": int(s.hp) <= 0})
		if s.has("of"):
			e["of"] = s.of
		if s.has("again"):
			e["again"] = true  # its player waits to hear (ui/sheet.gd _turn_verdict)
		if not s.has("logged"):
			e["at"] = Time.get_unix_time_from_system()
	s["logged"] = true
	net.log_put(e)

# Its note is said when something came of it: damage, a condition put on, or a failed save's words.
static func _note_on(s: Dictionary) -> bool:
	return int(s.applied) > 0 or s.get("cond_on", false) == true or (str(s.get("fail", "")) != "" and s.options[s.pick].get("on", false) == true) or _immune_hit(s)

# A hit that does nothing (a plain sword on a werewolf): not a miss, and its immunity is why. A failed save
# too (a Fireball on an iron golem).
static func _immune_hit(s: Dictionary) -> bool:
	return str(s.kind) in ["roll", "save"] and int(s.applied) <= 0 and s.options[s.pick].get("on", false) == true and _note_of(s).contains("immune to")

# A golem's Absorption (core/monsters.gd absorbed), for the DM's card only: what this call gave it back.
static func _absorbs(s: Dictionary) -> String:
	if int(s.options[s.pick].get("up", 0)) <= 0 or not s.has("healed"):
		return ""
	return "Absorption: it gets %d HP back" % int(s.healed) if int(s.healed) > 0 else "Absorption: it has all its hit points"

# What its defences did: the option's own words when it has some (the DM's other call on the weapon).
static func _note_of(s: Dictionary) -> String:
	return str(s.options[s.pick].get("note", s.get("note", "")))

static func _dm_card(tree: SceneTree, t: Dictionary, net, s: Dictionary, holder: Control) -> Control:
	var o: Dictionary = s.options[s.pick]
	var dmg := int(s.applied)
	var title := ""
	match str(s.kind):
		"save":
			title = ("%s fails the save" if o.on else ("%s saves" if not o.get("undo", false) else "Undone: %s")) % s.to
			if o.get("lr", false):
				title = "%s succeeds instead" % s.to
		"pool":
			title = ("%s takes hold of %s" if o.on else "%s doesn't affect %s") % [s.what, s.to]
		_:
			title = ("%s hits %s" % [s.who, s.to]) if o.on else ("%s misses %s" % [s.who, s.to] if not o.get("undo", false) else "Undone: %s" % s.to)
	if o.get("none", false):
		title = "Nothing happens to %s" % s.to
	var col: Color = t.danger if dmg > 0 else t.text2
	var head := K.VB(0, [K.L(title, t.fh, 20, t.text)])
	# ("Hold Monster has no effect on undead" says the spell itself.)
	head.add_child(K.L(" · ".join([s.what, s.how].filter(func(x): return str(x) != "")) if not str(s.how).begins_with(str(s.what)) else str(s.how), t.fb, 13, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	var v := K.VB(6)
	v.add_child(K.HB(12, [_face({"from": s.to, "art": s.art}, t, 46), K.expand(K.center_v(head))]))
	var big := ("%d %s" % [dmg, s.type]).strip_edges() if dmg > 0 and not s.get("gone", false) else (("It dies" if s.has("dies") else "Destroyed") if dmg > 0 else "Miss" if s.kind == "roll" and not o.get("undo", false) and not _immune_hit(s) else "No damage")
	if s.get("cond") is Array and (s.cond as Array).size() and dmg <= 0:
		# A save spell's condition (Hold Person): what it is now, in words you can't miss.
		big = _cond_words(s) if s.get("cond_on", false) == true else "Not %s" % " or ".join(s.cond).to_lower()
		col = t.accent if s.get("cond_on", false) == true else t.text2
		if s.get("cond_on", false) == true and net != null and not net.in_fight():
			big += " (no fight: not in a turn order)"
	elif str(s.get("fail", "")) != "" and dmg <= 0 and not o.get("undo", false):
		big = ("It hits" if o.on else "Miss") if s.kind == "roll" else "It failed" if o.on else "It saved"  # Phantasmal Force: no damage yet, no condition of the rules; 2014 Contagion, on its hit
		col = t.accent if o.on else t.text2
	elif s.get("cond") is Array and (s.cond as Array).size() and s.get("cond_on", false) == true:
		big += " · " + _cond_words(s)  # both (Prismatic Spray's two rays)
	if o.get("none", false):
		big = "No effect"
		col = t.text2
	var hp_txt := ""
	if s.missing:
		hp_txt = "not on the map now"
	elif dmg > 0:
		hp_txt = "HP %d → %d" % [int(s.was), int(s.hp)]
	else:
		hp_txt = "HP %d / %d" % [int(s.hp), int(s.hp_max)] if int(s.hp_max) > 0 else ""
	v.add_child(K.HB(14, [K.L(big, t.fh, 28, col), K.center_v(K.L(hp_txt, t.fb, 15, t.text))]))
	if _note_of(s) != "" and _note_on(s):
		v.add_child(K.L("%s: %s" % [s.to, _note_of(s)], t.fb, 13, t.accent, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	if _absorbs(s) != "":
		var al := K.L(_absorbs(s), t.fb, 14, t.accent, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})
		al.name = "AbsorbLine"
		v.add_child(al)
	if str(s.get("mast_line", "")) != "":
		var ml := K.L(str(s.mast_line), t.fb, 14, t.accent, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})
		ml.name = "MastLine"
		v.add_child(ml)
	var more := AfterUi.rows(tree, t, net, s, holder)
	if more != null:
		v.add_child(more)
	if str(s.get("fort_line", "")) != "":
		var fl := K.L(str(s.fort_line), t.fb, 14, t.accent, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})
		fl.name = "FortLine"
		v.add_child(fl)
	if str(s.get("conc_line", "")) != "":
		var cl := K.L(str(s.conc_line), t.fb, 14, t.accent, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})
		cl.name = "ConcLine"
		v.add_child(cl)
	if s.get("ko_on", false) == true:
		v.add_child(K.L("%s is knocked out%s." % [s.to, ": unconscious and stable" if int(s.hp) <= 0 else ", at 1 hit point"], t.fb, 14, t.accent, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	elif not s.missing and dmg > 0 and int(s.hp) <= 0:
		v.add_child(K.L("%s is down." % s.to, t.fb, 14, t.danger))
	for x in _back_lines(net, s):
		var bk := K.L(x[1], t.fb, 14, t.accent, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})
		bk.name = x[0]
		v.add_child(bk)
	var pw := HitBackUi.word(net, s)
	if pw != "":
		var pb := _button(t, pw, "", t.accent, func(): HitBackUi.parry(tree, t, net, s, holder))
		pb.name = "ParryCall"
		pb.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		v.add_child(K.VB(3, [K.L("ITS REACTION", t.fb, 11, t.text2), pb]))
	var row := K.flow(8)
	for k in s.options.size():
		if k == int(s.pick):
			continue
		var x: Dictionary = s.options[k]
		var label := ("%s: %d" % [x.t, int(x.k)]) if int(x.k) > 0 else str(x.t)
		var kk: int = k
		var b := _button(t, label, "", t.danger if int(x.k) > 0 else t.text2, func(): _dm_apply(tree, t, net, s, holder, kk))
		b.size_flags_horizontal = Control.SIZE_FILL
		row.add_child(b)
	if _mast_word(s) != "":
		var mb := _button(t, _mast_word(s), "", t.accent, func(): _dm_mast(tree, t, net, s, holder))
		mb.name = "MastCall"
		mb.size_flags_horizontal = Control.SIZE_FILL
		row.add_child(mb)
	if _fort_word(s) != "":
		var fb := _button(t, _fort_word(s), "", t.accent, func(): _dm_fort(tree, t, net, s, holder))
		fb.name = "FortCall"
		fb.size_flags_horizontal = Control.SIZE_FILL
		row.add_child(fb)
	if _ko_word(net, s) != "":
		var kb := _button(t, _ko_word(net, s), "", t.accent, func(): _dm_ko(tree, t, net, s, holder))
		kb.name = "KoCall"
		kb.size_flags_horizontal = Control.SIZE_FILL
		row.add_child(kb)
	if _conc_word(s) != "":
		var cb := _button(t, _conc_word(s), "", t.accent, func(): _dm_conc(tree, t, net, s, holder))
		cb.name = "ConcCall"
		cb.size_flags_horizontal = Control.SIZE_FILL
		row.add_child(cb)
	if _cover_fits(s):
		var DmCard = load("res://ui/dm_card.gd")
		var why: String = DmCard.cover_said(int(s.cov.n), s.cov.auto, s.cov.get("dm", false) == true, "AC" if s.cov.has("roll") else "on the save")
		if why != "":
			var wl := K.L(why, t.fb, 13, t.accent, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})
			wl.name = "CoverWhy"
			v.add_child(wl)
		row.add_child(DmCard.cover_chip(t, int(s.cov.n), func(n: int): _dm_cover(tree, t, net, s, holder, n)))
	if not s.missing:
		v.add_child(row)
	v.add_child(_timer(holder, t, col, DM_S))
	var card := K.P({"fill": Color(t.sheet.fill, 0.97), "radius": 16, "border": col, "bw": 2.0, "shadow": true}, v, [14, 12, 14, 12])
	K.on_tap(card, holder.queue_free)
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	return card

# What it did as it was hit, or dropped (ui/hit_back.gd): [[a name, the words]].
static func _back_lines(net, s: Dictionary) -> Array:
	if net == null or s.missing:
		return []
	return [["StableLine", "The poison leaves it stable at 0, not dead: Poisoned and Paralyzed for 1 hour, healed or not" if s.has("stable") and s.get("ko_on", false) == true else ""],
		["ParryLine", HitBackUi.parry_line(s)], ["HeatLine", HitBackUi.heat_line(net, s)], ["BurstLine", HitBackUi.burst_line(net, s) if int(s.applied) > 0 and int(s.hp) <= 0 else ""]].filter(func(x): return x[1] != "")

# Several hits from one player: one card, a row for each (the monster, what the roll said, the
# damage, and its own button to change the call).
static func _dm_group(tree: SceneTree, t: Dictionary, net, hits: Array, holder: Control) -> Control:
	var first: Dictionary = hits[0]
	var same := hits.all(func(x): return str(x.what) == str(first.what))
	var types := {}
	var all := 0
	for x in hits:
		all += int(x.applied)
		if int(x.applied) > 0:
			types[str(x.type)] = true
	var title := ("%s · %s%s" % [first.who, first.what, (" ×%d" % hits.size()) if hits.size() > 1 else ""]) if same and str(first.what) != "" else "%s · %d attacks" % [first.who, hits.size()]
	var due := hits.filter(func(x): return str(x.get("kind", "")) == "wait" and not x.done)  # a save still to come: no damage yet, not none
	var none := "No damage" if due.is_empty() else "%s save, DC %d" % [str(due[0].get("ab", "")).substr(0, 3).to_upper(), int(due[0].get("dc", 0))]
	var total := none if all <= 0 else (("%d %s in all" % [all, types.keys()[0]]).replace("  ", " ") if types.size() == 1 else "%d damage in all" % all)
	if same and str(first.what) == Channel.Oath.ABJURE:
		var scared := hits.filter(func(x): return x.get("cond_on", false) == true).size()
		total = ("%d frightened · each turn, only one of: move, action, bonus action" % scared) if scared else "None frightened"  # (once, not on each row)
	elif same and str(first.what) in [Channel.TURN, Channel.Oath.UNHOLY]:
		var gone := hits.filter(func(x): return x.get("gone", false) == true and int(x.applied) > 0).size()
		var turned := hits.filter(func(x): return x.get("cond_on", false) == true and (int(x.applied) <= 0 or int(x.hp) > 0)).size()
		var fell := hits.filter(func(x): return int(x.applied) > 0 and int(x.hp) <= 0).size() - gone  # to Sear Undead
		var said := (["%d destroyed" % gone] if gone else []) + (["%d down" % fell] if fell > 0 else []) + (["%d turned" % turned] if turned else []) + ([total] if gone == 0 and all > 0 else [])
		total = " · ".join(said) if said.size() else "None turned"
	elif hits.all(func(x): return x.get("only", false)):
		total = "%s save, DC %d" % [str(first.get("ab", "")).to_upper(), int(first.get("dc", 0))]  # the DM's call for a save, nothing to take
	elif same and int(first.get("pool_of", 0)) > 0:
		total = "%d hit points in all, the lowest first" % int(first.pool_of)  # 2014 Sleep, Color Spray
	var head := K.VB(0, [K.L(title, t.fh, 20, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}), K.L(total, t.fb, 13, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})])
	var v := K.VB(6, [K.HB(12, [K.center_v(_player_face(net, str(first.who), t, 46)), K.expand(K.center_v(head))])])
	var waiting := false
	for x in hits:
		v.add_child(K.drawn(Vector2(0, 1), func(c: Control): c.draw_rect(Rect2(Vector2.ZERO, c.size), Color(t.text2, 0.25))))
		if str(x.get("kind", "")) == "wait":
			v.add_child(_wait_row(tree, t, net, x))
			waiting = waiting or not x.done
		else:
			v.add_child(_dm_row(tree, t, net, x, holder, not same))
	var col: Color = t.danger if all > 0 else t.text2
	if not waiting:  # stays up while a save is still to come
		v.add_child(_timer(holder, t, col, DM_S))
	var card := K.P({"fill": Color(t.sheet.fill, 0.97), "radius": 16, "border": col, "bw": 2.0, "shadow": true}, v, [14, 12, 14, 12])
	K.on_tap(card, holder.queue_free)
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	return card

# One hit in the joined card: the monster, what the roll said and its HP, the damage, and the
# other calls as small buttons ("It hits: 7", "Undo").
static func _dm_row(tree: SceneTree, t: Dictionary, net, s: Dictionary, holder: Control, say_what: bool) -> Control:
	var o: Dictionary = s.options[s.pick]
	var dmg := int(s.applied)
	var undo: bool = o.get("undo", false)
	var big := ("%d %s" % [dmg, s.type]).strip_edges() if dmg > 0 and not s.get("gone", false) else (("It dies" if s.has("dies") else "Destroyed") if dmg > 0 else ("Undone" if undo else ("Miss" if s.kind == "roll" and not _immune_hit(s) else (("No effect" if s.kind == "pool" else "Saved") if not o.on else "No damage"))))
	var under := ""  # a condition that came with the damage: under it (beside it they ran off a phone)
	if s.get("cond") is Array and (s.cond as Array).size() and dmg <= 0 and s.get("cond_on", false) == true:
		big = _cond_words(s)  # Hold Person in a joined card: Paralyzed
	elif str(s.get("fail", "")) != "" and dmg <= 0 and not undo:
		big = ("Hit" if o.on else "Miss") if s.kind == "roll" else "Failed" if o.on else "Saved"
	elif s.get("cond") is Array and (s.cond as Array).size() and s.get("cond_on", false) == true:
		under = _cond_words(s)
	if o.get("none", false):
		big = "No effect"
		under = ""
	var bits := []
	if s.get("unseen", false) == true:
		bits.append("The players don't know")
	if say_what and str(s.what) != "":
		bits.append(str(s.what))
	if str(s.get("short", "")) != "" and not undo:
		bits.append(str(s.short))
	var down := false
	if s.missing:
		bits.append("not on the map now")
	elif dmg > 0:
		bits.append("HP %d → %d" % [int(s.was), int(s.hp)])
		down = int(s.hp) <= 0
		if down:
			under = ""
			bits.append("down")
	elif int(s.hp_max) > 0:
		bits.append("HP %d / %d" % [int(s.hp), int(s.hp_max)])
	if _note_of(s) != "" and _note_on(s) and (say_what or not s.get("cond_only", false)):  # (Abjure Foes' is on top)
		bits.append(_note_of(s))
	if _absorbs(s) != "":
		bits.append(_absorbs(s))
	if str(s.get("mast_line", "")) != "":
		bits.append(str(s.mast_line))
	if str(s.get("fort_line", "")) != "":
		bits.append(str(s.fort_line))
	if str(s.get("conc_line", "")) != "":
		bits.append(str(s.conc_line))
	bits.append_array(_back_lines(net, s).map(func(x): return x[1]))
	var words := K.VB(0, [K.L(str(s.to), t.fb, 15, t.text), K.L(" · ".join(bits), t.fb, 12, t.danger if down else t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})])
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var call: Control = K.L(big, t.fh, 20, t.danger if dmg > 0 else t.text2)
	if under != "":
		call = K.VB(0, [call, K.L(under, t.fb, 13, t.text)])
	var row := K.HB(10, [K.center_v(_face({"from": s.to, "art": s.art}, t, 40)), words, K.center_v(call)])
	if not s.missing:
		var btns := K.VB(4)
		for k in s.options.size():
			if k == int(s.pick):
				continue
			var x: Dictionary = s.options[k]
			var label := ("%s: %d" % [x.t, int(x.k)]) if int(x.k) > 0 else str(x.t)
			var kk: int = k
			btns.add_child(_chip(t, label, t.danger if int(x.k) > 0 else t.text2, func(): _dm_apply(tree, t, net, s, holder, kk)))
		var pw := HitBackUi.word(net, s, true)
		if pw != "":
			var pc := _chip(t, pw, t.accent, func(): HitBackUi.parry(tree, t, net, s, holder))
			pc.name = "ParryCall"
			btns.add_child(pc)
			btns.move_child(pc, 0)
		if _mast_word(s) != "":
			btns.add_child(_chip(t, _mast_word(s), t.accent, func(): _dm_mast(tree, t, net, s, holder)))
		if _fort_word(s) != "":
			btns.add_child(_chip(t, _fort_word(s), t.accent, func(): _dm_fort(tree, t, net, s, holder)))
		if _ko_word(net, s) != "":
			btns.add_child(_chip(t, _ko_word(net, s), t.accent, func(): _dm_ko(tree, t, net, s, holder)))
		if _conc_word(s) != "":
			btns.add_child(_chip(t, _conc_word(s), t.accent, func(): _dm_conc(tree, t, net, s, holder)))
		# Its cover: always on an attack's row; on a save's only when there is some (a Fireball's rows are many).
		if _cover_fits(s) and (s.cov.has("roll") or int(s.cov.auto.get("n", 0)) > 0 or int(s.cov.n) > 0):
			btns.add_child(load("res://ui/dm_card.gd").cover_chip(t, int(s.cov.n), func(n: int): _dm_cover(tree, t, net, s, holder, n), true))
		row.add_child(K.center_v(btns))
	var more := AfterUi.rows(tree, t, net, s, holder)
	return row if more == null else K.VB(6, [row, more])

# A row's small button.
static func _chip(t: Dictionary, text: String, col: Color, fn: Callable) -> Control:
	var b := K.P({"fill": Color(col, 0.14), "radius": 10, "border": col, "bw": 1.5}, K.L(text, t.fb, 13, col, HORIZONTAL_ALIGNMENT_CENTER), [10, 4, 10, 4])
	K.on_tap(b, fn)
	b.mouse_filter = Control.MOUSE_FILTER_STOP
	return b

# The player as their token looks on the map (its colour, "Er"), or their initials.
static func _player_face(net, who: String, t: Dictionary, size: float) -> Control:
	var col := Color()
	var found := false
	for tk in net.table_tokens():
		if tk is Dictionary and str(tk.get("name", "")) == who and str(tk.get("art", "")) == "" and str(tk.get("color", "")) != "":
			col = Color(str(tk.color))
			found = true
	if not found:
		return K.portrait(who, size, t, null)
	var c := K.drawn(Vector2(size, size), func(c: Control):
		c.draw_circle(c.size / 2.0, c.size.x / 2.0 - 1.0, col)
		c.draw_arc(c.size / 2.0, c.size.x / 2.0 - 1.5, 0.0, TAU, 48, t.accent, 2.5 * K.S, true))
	var l := K.L(who.left(2), t.fb, size * 0.38, Color(0.08, 0.08, 0.1) if col.get_luminance() > 0.55 else Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	K.full(l)
	c.add_child(l)
	return c

# ---------- the DM: a player's Grapple or Shove ----------

# The target's side, rolled on the DM's device from its stat block (the user, 2026-12-11: "i can't
# roll an athletics, it isnt shown, and there is not prompt for the save"): its better skill (2014)
# or save (2024), who wins, written into the player's history line for everyone, and a win's
# condition put on its token. Once only: {} when the line has its roll already, or the target has
# no stat block (a player, a plain token: rolled out loud).
# d20: its die, already rolled (3D dice: dm_grapple).
static func grapple_roll(net, e: Dictionary, d20 := 0, d20b := 0) -> Dictionary:
	var G = load("res://core/grapple.gd")
	var now := _grapple_open(net, e)
	if now.is_empty():
		return {}
	var tk: Dictionary = net.table_token(str(now.get("to_id", "")))
	var st: Dictionary = load("res://core/monsters.gd").of(tk)
	var side: Dictionary = G.monster_side(st, now, _conds_of(net, str(now.get("to_id", ""))), _staggered(net, str(now.get("to_id", ""))), withered(net, str(now.get("to_id", ""))), baned(net, str(now.get("to_id", ""))))
	var them: Dictionary = G.them(side, d20 if d20 > 0 else randi_range(1, 20), d20b if d20b > 0 else randi_range(1, 20))
	SaveEdge.stagger_used(net, str(now.get("to_id", "")), side)
	var won: bool = int(them.get("sure", 0)) < 0 or G.player_wins(now, int(them.tot))
	var line := {"id": str(now.id), "them": them, "won": won}
	var apart := _grapple_gap(net, now)
	if apart >= 0:
		line["gap"] = maxi(1, apart)  # its reach, for grapple_watch
	net.log_put(line)
	grapple_cond(net, now, won)
	var out: Dictionary = now.duplicate(true)
	out.merge({"them": them, "won": won, "art": str(tk.get("art", ""))}, true)
	return out

# A creature's conditions in the fight.
static func _conds_of(net, id: String) -> Array:
	return load("res://core/fight.gd").entry(net.fight, id).get("conds", []) if net != null and net.fight is Dictionary and not net.fight.is_empty() else []

static func _staggered(net, id: String) -> Array:
	return Fight.staggered(Fight.entry(net.fight, id)) if net != null and net.in_fight() else []

# Whose Staff of Withering is on it (core/item_hit.gd).
static func withered(net, id: String) -> Array:
	return Fight.mast_by(Fight.entry(net.fight, id), "Wither") if net != null and net.in_fight() else []

# Whose Bane is on it.
static func baned(net, id: String) -> Array:
	return Fight.mast_by(Fight.entry(net.fight, id), "Baned") if net != null and net.in_fight() else []

# How far the grappler's token is from the one they hold, in squares (1: side by side), -1 unknown.
static func _grapple_gap(net, e: Dictionary) -> int:
	var dev := str(e.get("dev", ""))
	var by := {}
	var it := {}
	for x in net.table_tokens():
		if not (x is Dictionary) or not x.has("c"):
			continue
		if dev != "" and (str(x.get("owner", "")) == dev or (x.get("me", false) and dev == net.device_id())):
			by = x
		if str(x.get("id", "")) == str(e.get("to_id", "-")):
			it = x
	return load("res://ui/target_pick.gd").gap(by, it) if not by.is_empty() and not it.is_empty() else -1

# What ends a grapple by itself, both years (the DM's device, core/table_net.gd _process): "The condition also
# ends if the grappler has the Incapacitated condition or if the distance ... exceeds the grapple's range"
# (Duet's night list, 2026-12-24: only 0 hit points did). The distance is looked at when a turn ends, not
# during it: a grappler drags the creature along, and the DM moves its token after theirs, often once the
# player has tapped End turn. So it's over when they're still apart a turn later (the review, 2026-12-24).
static var _gr_turn := ""
static var _gr_apart := {}  # a grapple's line → apart as the last turn ended

static func grapple_watch(net) -> void:
	var G = load("res://core/grapple.gd")
	var turn := "%s %d %s" % [str(net.fight.get("id", "")), int(net.fight.get("round", 0)), str(net.fight.get("cur", ""))]
	var over := turn != _gr_turn
	_gr_turn = turn
	for e in net.combat_log.duplicate():
		if not G.holding(e) or str(e.get("dev", "")) == "":
			continue
		var conds := []
		for x in net.fight.get("list", []):
			if str(x.get("dev", "")) == str(e.dev):
				conds = x.get("conds", []).map(func(c): return str(c.get("n", "")))
		var cant: String = Play.cant_act_of(conds)
		var why := ""
		if cant != "":
			why = "%s is %s: let go" % [str(e.get("who", "they")), cant.to_lower()]
		elif over and e.has("gap") and _grapple_gap(net, e) > int(e.gap):
			if _gr_apart.has(str(e.id)):
				why = "out of %s's reach: free" % str(e.get("who", "the grappler"))
			_gr_apart[str(e.id)] = true
		elif over:
			_gr_apart.erase(str(e.id))
		if why != "":
			net.log_put({"id": str(e.id), "ended": why})
			grapple_cond(net, e, false)
	# A hold with no line of its own (a monster's, by the DM's word or a failed save) ends the same ways, and
	# when the monster goes down.
	var Rem = load("res://core/reminders.gd")
	var off: Array = Rem.dragging(net).map(func(d): return "%s<%s" % [str(d.id), str(d.by_id)]) if over else []
	var on := []  # each of its holders, when two have it
	for x in net.fight.get("list", []):
		on.append_array(Rem.grips(net, x).map(func(g): return [x, g]))
	for xg in on:
		var x: Dictionary = xg[0]
		var g: Dictionary = xg[1]
		if str(g.log) != "":
			continue
		var by: Dictionary = Fight.entry(net.fight, str(g.by_id))
		var tk: Dictionary = net.table_token(str(g.by_id))
		var who: String = Rem.short_name(str(by.get("name", "whoever held on")))
		var cant: String = Play.cant_act_of(by.get("conds", []).map(func(c): return str(c.get("n", ""))))
		var key := "%s<%s" % [str(x.id), str(g.by_id)]
		var why := ""
		if by.is_empty():
			why = "%s is gone" % who
		elif str(by.get("dev", "")) == "" and tk.has("hp") and int(tk.hp) <= 0:
			why = "%s is down" % who
		elif cant != "":
			why = "%s is %s" % [who, cant.to_lower()]
		elif over and key in off:
			if _gr_apart.has(key):
				why = "Out of %s's reach" % who
			_gr_apart[key] = true
		elif over:
			_gr_apart.erase(key)
		if why != "":
			_gr_apart.erase(key)
			net.fight_op({"op": "cond", "id": str(x.id), "n": "Grappled", "on": false, "left": -1, "who": str(g.by_id)})
			net.say("cond", "%s: %s is free%s." % [why, Rem.short_name(str(x.get("name", "it"))), " of it" if on.any(func(o): return is_same(o[0], x) and not is_same(o, xg)) else ""], 5)

# The line of a grapple the target's side can still be rolled for, else {}.
static func _grapple_open(net, e: Dictionary) -> Dictionary:
	var now: Dictionary = net.log_entry(str(e.get("id", "")))
	if now.is_empty():
		now = e
	if now.has("them") or now.get("undone", false) or load("res://core/monsters.gd").of(net.table_token(str(now.get("to_id", "")))).is_empty():
		return {}
	return now

# A win's condition (Grappled, Prone) on the target's token in the fight, or taken off again; a
# push moves it (_push).
static func grapple_cond(net, e: Dictionary, on: bool) -> void:
	var n: String = load("res://core/grapple.gd").condition(e)
	if n == "" and str(e.get("what", "")) == "Shove":
		_push(net, e, on)
	elif n != "" and str(e.get("to_id", "")) != "" and not net.fight.is_empty():
		net.fight_op({"op": "cond", "id": str(e.to_id), "n": n, "on": on, "left": -1}.merged({"uid": str(e.get("id", ""))} if n == "Prone" else {}))

# A shove's push (the user, 2026-12-11: "yes to the push doing a shove"): the target one square
# straight away from the player's token, on the host's map and every screen; back where it stood
# when the DM overrules it or the player takes it back. Not into a wall, a shut door, another token
# or off the map: then the line says so and the DM drags it.
static func _push(net, e: Dictionary, on: bool) -> void:
	var rec: Dictionary = net.host_rec()
	var tk: Dictionary = net.table_token(str(e.get("to_id", "")))
	var line: Dictionary = net.log_entry(str(e.get("id", "")))
	if rec.is_empty() or tk.is_empty() or line.is_empty():
		return
	if not on:
		var p = line.get("pushed")
		if not (p is Array):
			return
		net.log_put({"id": str(line.id), "pushed": false})
		_put_token(net, tk, int(p[0]), int(p[1]))
	else:
		if line.get("pushed") is Array:
			return
		var dev := str(e.get("dev", ""))
		var by := {}
		for x in net.table_tokens():
			if x is Dictionary and ((dev != "" and str(x.get("owner", "")) == dev) or (x.get("me", false) and dev == net.device_id())):
				by = x
		var was := [int(tk.get("c", 0)), int(tk.get("r", 0))]
		if by.is_empty() or _shove_away(net, by, tk, 1) <= 0:
			net.log_put({"id": str(line.id), "pushed": "blocked"})
			return
		net.log_put({"id": str(line.id), "pushed": was})

# Straight away from by, up to n squares (the nearest of the eight ways the grid has): how many it went.
# It stops at a wall, a shut door, the map's edge or another creature (one that's down doesn't stop it).
static func _shove_away(net, by: Dictionary, tk: Dictionary, n: int) -> int:
	var rec: Dictionary = net.host_rec()
	if rec.is_empty() or by.is_empty() or tk.is_empty() or n <= 0:
		return 0
	var size := Monsters.squares(Monsters.token_size(tk))
	var half := Vector2.ONE * Monsters.squares(Monsters.token_size(by)) / 2.0
	var way := Vector2(int(tk.get("c", 0)), int(tk.get("r", 0))) + Vector2.ONE * size / 2.0 - Vector2(int(by.get("c", 0)), int(by.get("r", 0))) - half
	if way.length() < 0.1:
		return 0
	var ang := roundf(way.angle() / (PI / 4.0)) * PI / 4.0
	var dc := roundi(cos(ang))
	var dr := roundi(sin(ang))
	var g: Dictionary = rec.get("grid", {}) if rec.get("grid") is Dictionary else {}
	var TP = load("res://ui/target_pick.gd")
	var walls: Array = load("res://core/walls.gd").of(rec)
	var at: Dictionary = tk.duplicate()
	var went := 0
	for i in n:
		var to: Dictionary = at.duplicate()
		to["c"] = int(at.get("c", 0)) + dc
		to["r"] = int(at.get("r", 0)) + dr
		var off: bool = to.c < 0 or to.r < 0 or (int(g.get("across", 0)) > 0 and to.c + size > int(g.across)) or (int(g.get("down", 0)) > 0 and to.r + size > int(g.down))
		var taken: bool = net.table_tokens().any(func(x): return x is Dictionary and str(x.get("id", "")) != str(tk.get("id", "")) and x.has("c") \
			and not (TP._monster(x) and x.has("hp") and int(x.hp) <= 0) and TP._rect(x).intersects(TP._rect(to)))
		if off or taken or TP.walled(walls, at, to):
			break
		at = to
		went += 1
	if went > 0:
		_put_token(net, tk, int(at.c), int(at.r))
	return went

# A token put on a square by the rules, on every map: the host's own, or a DM's at someone else's table.
static func _put_token(net, tk: Dictionary, c: int, r: int) -> void:
	var rec: Dictionary = net.host_rec()
	tk["c"] = c
	tk["r"] = r
	load("res://core/map_photo.gd").touch(rec)
	if net.role == "guest":
		net.dm_tokens(net.shared_file, net.table_tokens())  # a DM at someone else's table: the host moves it
	else:
		net._saved()
		net.tokens_changed(rec)
	net.map_changed.emit()

# The DM overrules the dice: the other result, on the token and in the history line.
static func grapple_flip(net, e: Dictionary) -> void:
	var now: Dictionary = net.log_entry(str(e.get("id", "")))
	if now.is_empty() or not now.has("them") or now.get("undone", false):
		return  # taken back by the player meanwhile ("Not used after all")
	var over: bool = now.get("won", false) == true and str(now.get("ended", "")) != ""  # it ended by itself: this holds it again
	var won: bool = over or not now.get("won", false)
	var line := {"id": str(now.id), "won": won, "call": now.get("call", false) if over else not now.get("call", false)}
	if won and str(now.get("ended", "")) != "":  # from where they are now
		line["ended"] = ""
		_gr_apart.erase(str(now.id))
		if now.has("gap"):
			line["gap"] = maxi(int(now.gap), _grapple_gap(net, now))
	net.log_put(line)
	grapple_cond(net, now, won)

# The grapple holding this token (core/grapple.gd holding), the newest; {} when none.
static func grapple_on(net, id: String) -> Dictionary:
	var out := {}
	if not (net.fight is Dictionary) or net.fight.is_empty():
		return out  # no fight: no condition to escape
	var conds: Array = load("res://core/fight.gd").entry(net.fight, id).get("conds", [])
	if not conds.any(func(c): return str(c.get("n", "")) == "Grappled"):
		return out  # the DM took it off by hand, or a new fight
	for e in net.combat_log:
		if str(e.get("to_id", "")) == id and load("res://core/grapple.gd").holding(e):
			out = e
	if out.is_empty():  # a druid's beast's bite or claw (_topple): no line of its own, and an escape DC in both years
		for g in load("res://core/reminders.gd").grips(net, Fight.entry(net.fight, id)):
			var by: Dictionary = Fight.entry(net.fight, str(g.by_id))
			var key: String = net.shape_of(str(by.get("dev", "")))
			var st: Dictionary = Monsters.stats(key, net._surprise_year(str(by.dev))) if key != "" else {}
			if load("res://core/grapple.gd").hold_words(st) != "":
				out = {"who": str(by.get("name", "?")), "dev": str(by.dev), "by_id": str(g.by_id), "rules": "2024", "dc": load("res://core/grapple.gd").escape_dc(st, "2024")}
	return out

# The grappled monster tries to get free (its action; the user, 2026-12-11: "yes to the grapple
# auto ending"): its better Athletics or Acrobatics against the player's Athletics (2014, a contest:
# a tie holds) or the grapple's escape DC (2024). Free: Grappled off and the line says so.
# Returns the escape's numbers {ab, d, b, tot, vs, free}.
static func grapple_escape(net, id: String, d20 := 0, d20b := 0) -> Dictionary:
	var e := grapple_on(net, id)
	if e.is_empty():
		return {}
	var G = load("res://core/grapple.gd")
	var st: Dictionary = load("res://core/monsters.gd").of(net.table_token(id))
	var side: Dictionary = G.monster_side(st, {"rules": "2014"}, _conds_of(net, id), [], withered(net, id))  # an escape is a check in both rule sets
	var them: Dictionary = G.them(side, d20 if d20 > 0 else randi_range(1, 20), d20b if d20b > 0 else randi_range(1, 20))
	var tot: int = int(them.tot)
	var vs := int(e.get("dc", 0))
	var free := tot >= vs
	if str(e.get("rules", "2014")) != "2024":
		# The grappler's Athletics, rolled here: a halfling's 1 is rolled again (core/play.gd luck_dice).
		# Their own conditions count too (Poisoned: disadvantage; Rage: advantage on Strength checks).
		var by: Dictionary = net.sheet_for(str(e.get("dev", ""))) if net.has_method("sheet_for") else {}
		var fx: Dictionary = Play.d20_effects(by, "check", "str") if not by.is_empty() else {"adv": [], "dis": [], "minus": 0}
		var md := "" if fx.adv.size() > 0 and fx.dis.size() > 0 else ("adv" if fx.adv.size() else ("dis" if fx.dis.size() else ""))
		var v2 := [randi_range(1, 20)] + ([randi_range(1, 20)] if md != "" else [])
		var vd: int = v2.max() if md == "adv" else v2.min()
		var lk: Dictionary = Play.luck_dice(by, "check", v2, md)
		vs = (int(lk.d) if not lk.is_empty() else vd) + int(e.get("ath", 0)) - int(fx.minus)
		free = tot > vs
	var x := them.duplicate()
	x.merge({"vs": vs, "free": free})
	if free and e.has("by_id"):
		net.fight_op({"op": "cond", "id": id, "n": "Grappled", "on": false, "left": -1, "who": str(e.by_id)})
	elif free:
		net.log_put({"id": str(e.id), "escaped": x})
		grapple_cond(net, e, false)
	return x

# A player's try to get free (their line, ui/turn_ui.gd _escape_roll: "free" {id, ab, tot}), settled on the DM's
# device, which has the stat block: the escape DC, or 2014's contest with its Athletics (a tie holds). Free:
# Grappled off, and the Restrained that this same grip brought ("Until this grapple ends, the target is
# restrained"). Nobody noted who holds them, or it's a spell or a player: the DM says.
static func player_escape(net, e: Dictionary) -> void:
	var f: Dictionary = e.free
	var x: Dictionary = Fight.entry(net.fight, str(f.get("id", "")))
	if x.is_empty() or str(x.get("dev", "")) != str(e.get("dev", "-")) or Fight._cond_of(x, "Grappled").is_empty():
		return
	var Rem = load("res://core/reminders.gd")
	var G = load("res://core/grapple.gd")
	var who: String = Rem.short_name(str(x.get("name", "?")))
	var said := "%s tries to get free: %s %d" % [who, str(f.get("ab", "")), int(f.get("tot", 0))]
	var by := str(Rem.grip(net, x).get("by_id", ""))
	var tk: Dictionary = net.table_token(by) if by != "" else {}
	var st: Dictionary = Monsters.of(tk) if not tk.is_empty() else {}
	if str(f.get("slip", "")) != "":  # Freedom of Movement: no check, out of whatever isn't magic
		if by == "":
			net.say("cond", "%s slips free (%s). If no magic holds them, take Grappled off." % [who, str(f.slip)], 12)
			return
		net.log_put({"id": str(e.id), "won": true})
		net.say("cond", "%s slips free (%s)." % [who, str(f.slip)], 6)
		_let_go(net, x, by, st)
		return
	if st.is_empty():
		net.say("cond", said + ". The app doesn't know the escape DC: if it's enough, take Grappled off.", 12)
		return
	var year: String = Rem.year_of(net, Fight.entry(net.fight, by))
	var vs: int = G.escape_dc(st, year)
	var how := "DC %d" % vs
	var won := int(f.get("tot", 0)) >= vs
	if vs <= 0:
		var r: Dictionary = load("res://core/checks.gd").roll_monster(tk, {"skill": "athletics", "ability": "str"}, 0, -1, _conds_of(net, by))
		vs = int(r.total)
		won = int(f.get("tot", 0)) > vs
		how = "its Athletics %d" % vs
	net.log_put({"id": str(e.id), "won": won, "text": "%s: %s." % [said, "free" if won else "still held"]})
	net.say("cond", "%s against %s: %s." % [said, how, "free" if won else "still held"], 6)
	if won:
		_let_go(net, x, by, st)

# Out of by's grip (st its stat block): Grappled off x, and the Restrained that came with it.
static func _let_go(net, x: Dictionary, by: String, st: Dictionary) -> void:
	var G = load("res://core/grapple.gd")
	var src: Dictionary = x.src if x.get("src") is Dictionary else {}
	if src.get("Restrained") is Dictionary and str(src.Restrained.get("id", "")) == by and G.hold_words(st).to_lower().contains("restrained"):
		net.fight_op({"op": "cond", "id": str(x.id), "n": "Restrained", "on": false, "left": -1, "who": by})
	net.fight_op({"op": "cond", "id": str(x.id), "n": "Grappled", "on": false, "left": -1, "who": by})

# Grapples ended by themselves: the player holding them went down (Incapacitated lets go).
static func grapple_end_by(net, dev: String, why: String) -> void:
	for e in net.combat_log.duplicate():
		if str(e.get("dev", "")) == dev and dev != "" and load("res://core/grapple.gd").holding(e):
			net.log_put({"id": str(e.id), "ended": why})
			grapple_cond(net, e, false)

# The DM typed the target's d20: its total and who wins again, in the line (everyone, the player's
# note) and on the token.
static func grapple_typed(net, e: Dictionary, d: int) -> void:
	var now: Dictionary = net.log_entry(str(e.get("id", "")))
	if now.is_empty() or not (now.get("them") is Dictionary) or now.get("undone", false):
		return
	var them: Dictionary = (now.them as Dictionary).duplicate()
	them["d"] = clampi(d, 1, 20)
	them["tot"] = int(them.d) + int(them.get("b", 0)) - int(them.get("less", 0))  # (Bane's d4, as it was rolled, and 2024's Exhaustion)
	them["typed"] = true
	for k in ["d2", "why", "sure"]:
		them.erase(k)
	var won: bool = load("res://core/grapple.gd").player_wins(now, int(them.tot))
	var was: bool = now.get("won", false) == true
	net.log_put({"id": str(now.id), "them": them, "won": won, "call": false})
	if won != was:
		grapple_cond(net, now, won)

# The card on the DM's screen when a Grapple or Shove comes in (as a spell's save does): the
# target's roll, who won, and a button to overrule it. 8 seconds, like the hit cards.
static func dm_grapple(tree: SceneTree, t: Dictionary, e: Dictionary, net) -> void:
	var now := _grapple_open(net, e)
	if now.is_empty():
		return
	var tk: Dictionary = net.table_token(str(now.get("to_id", "")))
	var side: Dictionary = load("res://core/grapple.gd").monster_side(load("res://core/monsters.gd").of(tk), now, _conds_of(net, str(now.get("to_id", ""))), _staggered(net, str(now.get("to_id", ""))), withered(net, str(now.get("to_id", ""))), baned(net, str(now.get("to_id", ""))))
	if int(side.sure) < 0:
		_dm_grapple(tree, t, e, net, 1)  # it fails by itself: no die
		return
	_monster_d20(tree, tk, "%s: its roll" % str(now.get("what", "Grapple")), func(d: int, d2 := 0): _dm_grapple(tree, t, e, net, d, d2), int(side.mode) != 0)

static func _dm_grapple(tree: SceneTree, t: Dictionary, e: Dictionary, net, d20: int, d20b := 0) -> void:
	var s := grapple_roll(net, e, d20, d20b)
	if s.is_empty():
		return  # taken back while its die rolled
	var holder := K.VB(0)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.set_meta("kind", "dm_grapple")
	_layer(tree).add_child(holder)
	_grapple_draw(t, net, str(s.id), str(s.art), holder)

static func _grapple_draw(t: Dictionary, net, id: String, art: String, holder: Control) -> void:
	if not is_instance_valid(holder):
		return
	var tw = holder.get_meta("tween") if holder.has_meta("tween") else null
	if tw is Tween and tw.is_valid():
		tw.kill()
	holder.modulate.a = 1.0
	for c in holder.get_children():
		c.queue_free()
	var G = load("res://core/grapple.gd")
	var e: Dictionary = net.log_entry(id)
	var to := str(e.get("to", "It"))
	var won: bool = e.get("won", false)
	var title := ("%s is %s" % [to, G.won_said(e)]) if won else "%s resists" % to
	var col: Color = t.danger if won else t.text2
	var head := K.VB(0, [K.L(title, t.fh, 20, t.text),
		K.L("%s · %s" % [str(e.get("who", "?")), G.words(e)[0].get_slice(" · ", 1)], t.fb, 13, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})])
	var v := K.VB(6)
	v.add_child(K.HB(12, [_face({"from": to, "art": art}, t, 46), K.expand(K.center_v(head))]))
	v.add_child(K.L(G.them_said(e), t.fb, 15, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	if won and G.condition(e) == "":
		var moved: bool = e.get("pushed") is Array
		v.add_child(K.L(("Moved 5 ft away from %s." if moved else "No room to push it there: drag its token 5 ft away from %s.") % str(e.get("who", "them")),
			t.fb, 13, t.accent, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	var other := "It resists" if won else ("It's %s" % G.won_said(e) if G.condition(e) != "" else "It's pushed 5 ft")
	var th: Dictionary = e.get("them", {}) if e.get("them") is Dictionary else {}
	v.add_child(K.HB(8, [_button(t, other, "your call", t.danger if not won else t.text2, func():
		grapple_flip(net, e)
		_grapple_draw(t, net, id, art, holder)),
		# The DM's own die (the user, 2026-12-11: "dm, i rolled, yes, and then the result is
		# re-calculated and made known"): typed, the sum and who wins again, on the token and to the player.
		_button(t, "I rolled", "type its d20", t.accent, func():
			var tw2 = holder.get_meta("tween") if holder.has_meta("tween") else null
			if tw2 is Tween and tw2.is_valid():
				tw2.kill()  # the card stays while the DM types
			holder.modulate.a = 1.0
			var r: Dictionary = await RollPad.ask(holder.get_tree(), t, "%s · %s" % [to, str(th.get("ab", ""))], "d20", int(th.get("b", 0)),
				"The number on its d20, against %s." % G.them_said(e).get_slice(" vs ", 1), to)
			if r.has("n"):
				grapple_typed(net, e, int(r.n))
			_grapple_draw(t, net, id, art, holder))]))
	v.add_child(_timer(holder, t, col, DM_S))
	var card := K.P({"fill": Color(t.sheet.fill, 0.97), "radius": 16, "border": col, "bw": 2.0, "shadow": true}, v, [14, 12, 14, 12])
	K.on_tap(card, holder.queue_free)
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	holder.add_child(card)
