# What else a hit can do (core/after_hit.gd has the rules; the user's pick A, 2026-12-25:
# mockups/shots/app/srd-4-6-options-after-a-hit.jpg), three parts:
#   card         the player's: a line a group, toggles, what they do in a sentence, Send and Only the damage;
#   apply, rows  the DM's device: the saves rolled one after the other, what they did put on the creature, and a line
#                each on that hit's own card with the result as a button (ui/hit_card.gd _mast_apply, _dm_card, _dm_row);
#   throw_row    a deflected attack thrown back, on the player's hit card (ui/hit_card.gd _react_card).
extends RefCounted

const K := preload("res://ui/kit.gd")
const U := preload("res://core/util.gd")
const AfterHit := preload("res://core/after_hit.gd")
const ItemHit := preload("res://core/item_hit.gd")
const Monsters := preload("res://core/monsters.gd")
const SaveEdge := preload("res://core/save_edge.gd")
const Fight := preload("res://core/fight.gd")
const CombatLog := preload("res://ui/combat_log.gd")
const DiceHand := preload("res://ui/dice_hand.gd")
const TargetPick := preload("res://ui/target_pick.gd")
const CANT := {"Stunned": "stunned", "Prone": "knocked prone", "Unconscious": "knocked out", "Poisoned": "poisoned", "Blinded": "blinded"}

# ---------- the player's card ----------

# right: its damage, small beside the title. to: who was hit. last: the free one picked last time, on from the start
# (nothing that costs a point is). done(the options picked), [] for only the damage.
static func card(t: Dictionary, title: String, right: String, groups: Array, to: String, last: String, done: Callable) -> Control:
	var on := {}  # {a group's key: [its options picked]}
	for g in groups:
		on[g.key] = (g.opts as Array).filter(func(o): return g.key == "hand" and last != "" and o.p == last).slice(0, 1)
	var v := K.VB(10)
	v.name = "AfterHit"
	_fill(t, v, title, right, groups, to, on, done)
	return v

static func _fill(t: Dictionary, v: Control, title: String, right: String, groups: Array, to: String, on: Dictionary, done: Callable) -> void:
	for c in v.get_children():
		v.remove_child(c)
		c.queue_free()
	var head := K.HB(10, [K.expand(K.L(title, t.fh, 20, t.accent, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))])
	if right != "":
		head.add_child(K.center_v(K.L(right, t.fb, 13, t.text2)))
	v.add_child(head)
	var picks := []
	for g in groups:
		picks.append_array(on[g.key])
		v.add_child(K.L(str(g.head).to_upper(), t.fb, 11, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
		var row := _flow()
		if g.get("none", false):
			var none := _pill(t, "None", t.accent, (on[g.key] as Array).is_empty(), func():
				on[g.key] = []
				_fill(t, v, title, right, groups, to, on, done))
			none.name = "DoNone"
			row.add_child(none)
		for o in g.opts:
			var up: bool = on[g.key].any(func(x): return is_same(x, o))
			var b := _pill(t, str(o.t), t.accent, up, func():
				if up:
					on[g.key] = on[g.key].filter(func(x): return not is_same(x, o))
				elif o.get("alone", false):
					on[g.key] = [o]
				else:
					on[g.key] = ((on[g.key] as Array).filter(func(x): return not x.get("alone", false)) + [o]).slice(-int(g.most))
				_fill(t, v, title, right, groups, to, on, done))
			b.name = "Do_" + str(o.p) if not ItemHit.is_ours(o) else "Item_%s%s" % [o.k, str(o.n) if int(o.n) > 0 else ""]
			row.add_child(b)
		v.add_child(row)
	var said := K.L(AfterHit.sentence(to, picks) if picks.size() else "Tap what this hit does too. Nothing is spent unless you pick it.", t.fb, 13, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})
	said.name = "Said"
	v.add_child(said)
	var foot := _flow()
	if picks.size():
		var dice := picks.filter(func(o): return str(o.get("dice", "")) != "").map(func(o): return str(o.dice))
		var send := _pill(t, "Roll %s and send" % " and ".join(dice) if dice.size() else "Send", t.accent, true, func(): done.call(picks))
		send.name = "Send"
		foot.add_child(send)
	var no := _pill(t, "Only the damage", t.text, false, func(): done.call([]))
	no.name = "OnlyDamage"
	foot.add_child(no)
	v.add_child(foot)

# An item's last charge is spent (core/item_hit.gd last): the d20 its words ask for. done("app" or "own"): who rolls it.
static func last_card(t: Dictionary, l: Dictionary, own: bool, done: Callable) -> Control:
	var says := "Roll a d20."
	if str(l.one) != "":
		says += " On a 1, %s." % str(l.one)
	if str(l.back) != "":
		says += " On a 20, it gets %s charges back." % str(l.back).replace("+", " + ")
	var row := _flow()
	for p in [["Roll the d20", "app"], ["I rolled", "own"]]:
		var b := _pill(t, p[0], t.accent if own == (p[1] == "own") else t.text, own == (p[1] == "own"), func(): done.call(p[1]))
		b.name = "Last_" + p[1]
		row.add_child(b)
	var v := K.VB(10, [K.L("That was the last charge", t.fh, 20, t.accent, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}),
		K.L(str(l.item), t.fb, 13, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}), K.L(says, t.fb, 15, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}), row])
	v.name = "LastCharge"
	return v

static func _flow() -> HFlowContainer:
	var f := HFlowContainer.new()
	f.add_theme_constant_override("h_separation", int(8 * K.S))
	f.add_theme_constant_override("v_separation", int(8 * K.S))
	return f

static func _pill(t: Dictionary, text: String, col: Color, full: bool, fn: Callable) -> Control:
	var b := K.P({"fill": col if full else Color(col, 0.08), "radius": 14, "border": col if full else Color(col, 0.45), "bw": 1.5},
		K.L(text, t.fb, 16, _ink(col) if full else t.text), [16, 9, 16, 9])
	K.on_tap(b, fn)
	b.mouse_filter = Control.MOUSE_FILTER_STOP
	return b

# Words on a filled button: dark on a light colour, light on a dark one, in every theme.
static func _ink(col: Color) -> Color:
	return Color(0.07, 0.08, 0.1) if col.get_luminance() > 0.4 else Color(1, 1, 1)

# ---------- the DM's device ----------

# The hits settled lately, by their History line: what their player picks goes on that hit's own card.
static var _lately := {}

static func keep(s: Dictionary) -> void:
	_lately.erase(str(s.log_id))
	_lately[str(s.log_id)] = s
	if _lately.size() > 20:
		_lately.erase(_lately.keys()[0])

static func lately(log_id: String) -> Dictionary:
	return _lately.get(log_id, {})

# A player's picks for a hit of theirs (r.after), onto it and its card, up still or put up again. False when that hit
# isn't known here (the DM's app started since): then it's a card of its own (ui/hit_card.gd player_attack).
static func came(tree: SceneTree, t: Dictionary, r: Dictionary, net) -> bool:
	var af := AfterHit.clean(r.get("after"))
	var s: Dictionary = _lately.get(str(af.get("on", "-")), {})
	if s.is_empty() or s.has("after") or str(s.get("dev", "")) != str(r.get("dev", "")) or str(s.id) != str(r.get("to_id", "")):
		return false
	var HC = load("res://ui/hit_card.gd")
	s["after"] = af
	s["by_id"] = HC._from_id(net, r)
	var holder: Control = HC._dm_holder(tree, s)
	var hits: Array = holder.get_meta("hits")
	if not hits.any(func(x): return is_same(x, s)):
		hits.append(s)
	holder.set_meta("s", s)
	HC._mast_again(tree, t, net, s, holder)
	return true

# Everything picked for this hit, done as far as it's known: up is false for a miss, an Undo or a creature that's down, and
# then what was put on comes off again. With the monsters' 3D dice it's called once more as each one lies still.
# x: {p, dc, y24, d, d2 (its save's), edge, dm (the DM's own word: the save failed), now (what's on), from, n (a push)}
# and for the card: line, res (the button), bad (the save failed), fixed (nothing to change).
static func apply(tree: SceneTree, t: Dictionary, net, s: Dictionary, holder: Control, up: bool) -> void:
	var HC = load("res://ui/hit_card.gd")
	var af: Dictionary = s.after
	var tk: Dictionary = net.table_token(str(s.id))
	var st: Dictionary = Monsters.of(tk)
	var cant: Array = HC._immune_to(st)
	var todo: Array = af["do"]
	if up:  # what counts for each save, before the first of them changes anything
		for x in todo:
			var ab := str(AfterHit.SAVE[x.p])
			if ab != "" and not x.has("edge"):
				x["edge"] = SaveEdge.at(net, tk, ab, {"cond": [AfterHit.COND[x.p]] if AfterHit.COND.has(x.p) else [], "year": "2024" if x.y24 else "2014", "magic": x.get("magic", false)})
	var stunned := ""  # what this same hit left it as, if it can't save against the rest: "stunned", "out cold"
	var waits := false  # Stunning Strike's own save is still rolling, or Knock Out's
	var big: bool = not tk.is_empty() and Monsters.squares(Monsters.token_size(tk)) > 2
	var said := []
	for x in todo:
		var ab := str(AfterHit.SAVE[x.p])
		for k in ["line", "res"]:
			x[k] = ""
		x["bad"] = true
		x["fixed"] = ab == ""
		var proof: bool = str(AfterHit.COND.get(x.p, "")) in cant
		var name := str(x.get("name", AfterHit.WORDS[x.p]))
		if not up:
			_turn(net, s, x, "", tk)
			continue
		if ab == "":
			_turn(net, s, x, x.p, tk)
			x.line = "%s: no %s %s" % [name if x.p == "Addle" else "Open Hand", "opportunity attacks" if x.p == "Addle" else "reactions", _till(x, str(s.who))]
			said.append(x.line.get_slice(": ", 1))
			continue
		if (proof and not (x.p == "Stun" and x.y24)) or (big and x.p == "Trip"):  # (2024's halves its Speed when it saves)
			x.line = "%s: it's too big (Large or smaller)" % name if big and x.p == "Trip" else "%s: it can't be %s" % [name, CANT[AfterHit.COND[x.p]]]
			x.fixed = true
			said.append(x.line.get_slice(": ", 1))
			continue
		# Stunned or Unconscious by this same hit: "automatically fails Strength and Dexterity saving throws".
		var auto: bool = ab in ["str", "dex"] and stunned != ""
		var sure := -1 if auto else int(x.edge.sure)
		if ab in ["str", "dex"] and waits:
			x.line = "%s: after the CON save" % name
			x.fixed = true
			continue
		if sure == 0 and not x.has("d"):
			var two: bool = int(x.edge.mode) != 0
			if DiceHand.monsters():
				if not x.get("asked", false):
					x["asked"] = true
					HC._monster_d20(tree, tk, "%s save" % ab.to_upper(), func(d: int, d2 := 0):
						x["d2"] = d2
						x["d"] = d
						_used(net, s, todo, x)
						HC._mast_again(tree, t, net, s, holder), two)
				x.line = "%s: its %s save…" % [name, ab.to_upper()]
				x.fixed = true
				waits = waits or x.p in ["Stun", "Knock"]
				continue
			x["d2"] = randi_range(1, 20) if two else 0
			x["d"] = randi_range(1, 20)
			_used(net, s, todo, x)
		var b: int = Monsters.save_bonus(st, ab)
		var tot: int = SaveEdge.best(x.edge, int(x.get("d", 0)), int(x.get("d2", 0))) + b - SaveEdge.less(x.edge)
		var fails: bool = tot < int(x.dc) if sure == 0 else sure < 0
		if sure == 0 and not x.get("logged", false):
			x["logged"] = true
			s.rolls.append(CombatLog.roll("%s save" % ab.to_upper(), "%s %s%s = %d" % [SaveEdge.dice(int(x.d), int(x.d2)), ("+ %d" % b) if b >= 0 else ("− %d" % -b), SaveEdge.less_said(SaveEdge.less(x.edge), int(x.edge.get("tired", 0)), int(x.edge.get("slow", 0))), tot], "DC %d" % int(x.dc), false, true))
		if x.has("dm"):
			fails = x.dm
		x["bad"] = fails
		x.line = "%s: %s save, %s" % [name, ab.to_upper(), "%d vs DC %d" % [tot, int(x.dc)] if sure == 0 else ("it fails: %s" % (stunned if auto else str(x.edge.why)) if sure < 0 else "it succeeds: %s" % str(x.edge.why))]
		if sure == 0 and SaveEdge.said(x.edge) != "":
			x.line += " (%s)" % SaveEdge.said(x.edge)
		if sure == 0 and SaveEdge.less(x.edge) > 0:
			x.line += " (%s)" % SaveEdge.off_said(SaveEdge.less(x.edge), int(x.edge.get("tired", 0)), int(x.edge.get("slow", 0)))
		if x.has("dm"):
			x.line += " (your call)"
		match str(x.p):
			"Stun":
				stunned = "stunned" if fails and not proof else ""
				_turn(net, s, x, "Stun" if stunned != "" else ("Daze" if x.y24 and not fails else ""), tk)
				x.res = "Can't be stunned" if fails and proof else ("Stunned" if fails else ("Half speed" if x.y24 else "Not stunned"))
				said.append(("Stunned " + _till(x, str(s.who))) if stunned != "" else ("it can't be stunned" if fails else ("half its Speed %s, and the next attack on it has advantage" % _till(x, str(s.who)) if x.y24 else "it isn't stunned")))
			"Knock":
				stunned = "out cold" if fails else ""
				_turn(net, s, x, "Knock" if fails else "", tk)
				x.res = "Unconscious" if fails else "Awake"
				said.append("knocked out for a minute, or until it's hurt" if fails else "it isn't knocked out")
			"Poison":
				_turn(net, s, x, "Poison" if fails else "", tk)
				x.res = "Poisoned" if fails else "Not poisoned"
				said.append("poisoned for a minute" if fails else "it isn't poisoned")
			"Dazed":
				_turn(net, s, x, "Dazed" if fails else "", tk)
				x.res = "Dazed" if fails else "Not dazed"
				said.append("dazed: on its next turn it moves, or takes an action, or a bonus action" if fails else "it isn't dazed")
			"Obscure":
				_turn(net, s, x, "Obscure" if fails else "", tk)
				x.res = "Blinded" if fails else "Not blinded"
				said.append("blinded until its next turn ends" if fails else "it isn't blinded")
			"Wither":
				_turn(net, s, x, "Wither" if fails else "", tk)
				x.res = "Withered" if fails else "Not withered"
				said.append("withered: disadvantage on its STR and CON checks and saves for an hour" if fails else "it isn't withered")
			"Topple", "Trip":
				_turn(net, s, x, str(x.p) if fails else "", tk)
				x.res = "Prone" if fails else "Stays up"
				said.append("it falls prone" if fails else "it stays up")
			"Push":
				_turn(net, s, x, "Push" if fails else "", tk)
				var ft := maxi(1, int(net.grid_feet())) * int(x.get("n", 0))
				x.res = ("Pushed %d ft" % ft if ft > 0 else "No room behind it") if fails else "Not pushed"
				said.append(("it's pushed %d ft" % ft if ft > 0 else "no room to push it") if fails else "it isn't pushed")
	s["after_wait"] = up and todo.any(func(x): return str(x.line).ends_with("save…") or str(x.line).ends_with("the CON save"))
	var back := todo.filter(func(x): return x.p in AfterHit.AGAIN and x.bad and not x.fixed) if up else []
	s["after_again"] = "It saves again as each of its turns ends: CON, DC %d. When it makes it, take %s off." % [int(back[0].dc), " or ".join(back.map(func(x): return AfterHit.COND[x.p]))] if back.size() else ""
	s["after_said"] = " · ".join(said)

# "until Eri's next turn starts": when it ends, for the DM and for everyone.
static func _till(x: Dictionary, who: String) -> String:
	return AfterHit.till(str(x.p), x.y24).replace("your", who + "'s")

# A save rolled: Staggering Blow's disadvantage was for this one only.
static func _used(net, s: Dictionary, todo: Array, x: Dictionary) -> void:
	SaveEdge.stagger_used(net, str(s.id), x.edge)
	for o in todo:
		if not is_same(o, x) and o.has("edge") and not o.has("d"):
			var e: Dictionary = o.edge
			e.dis = (e.dis as Array).filter(func(w): return not str(w).ends_with("Staggering Blow"))
			e.mode = 1 if e.adv.size() and e.dis.is_empty() else (-1 if e.dis.size() and e.adv.is_empty() else 0)

# x's part of it from what's on now to what (a p of core/mastery.gd KEPT or of AfterHit.COND, "Push", or "" for nothing).
static func _turn(net, s: Dictionary, x: Dictionary, what: String, tk: Dictionary) -> void:
	var was := str(x.get("now", ""))
	if was == what:
		return
	x["now"] = what
	for step in [[was, false], [what, true]]:
		var p: String = step[0]
		var on: bool = step[1]
		if p == "":
			continue
		var uid: String = str(s.log_id) + {"Stun": "s", "Daze": "d", "Topple": "f", "Addle": "a", "NoReact": "n", "Knock": "k", "Poison": "o", "Dazed": "z", "Trip": "t", "Obscure": "b", "Wither": "w"}.get(p, "")
		if p == "Push":
			_push(net, s, x, on, tk)
			continue
		if not net.in_fight():
			continue
		if AfterHit.COND.has(p):
			var op := {"op": "cond", "id": str(s.id), "n": AfterHit.COND[p], "on": on, "left": -1, "undo": not on, "uid": uid}
			if on and p in AfterHit.AGAIN:
				op.merge({"left": 10, "again": "CON save, DC %d" % int(x.dc)}, true)  # a minute
			if on and p == "Knock":
				op["wake"] = true  # any damage ends it
			if on and p == "Obscure":
				op["left"] = 2 if str(net.fight.get("cur", "")) == str(s.id) else 1  # the end of its next turn, not of this one
			if s.get("unseen", false) == true:
				op["secret"] = true
				op["seen"] = s.get("seen", false) == true
			net.fight_op(op)
		if p == "Stun" or not AfterHit.COND.has(p):
			net.fight_op({"op": "mastery", "id": str(s.id), "p": p, "by": str(s.get("by_id", "")), "name": str(s.who), "uid": uid, "on": on, "till": AfterHit.ends(p, x.y24)})

# Up to 15 ft straight away, any size (both years name none), and back where it stood when the DM says otherwise.
static func _push(net, s: Dictionary, x: Dictionary, on: bool, tk: Dictionary) -> void:
	var HC = load("res://ui/hit_card.gd")
	if tk.is_empty():
		return
	if on:
		var at := [int(tk.get("c", 0)), int(tk.get("r", 0))]
		x["n"] = HC._shove_away(net, net.table_token(str(s.get("by_id", ""))), tk, AfterHit.PUSH_FT / maxi(1, int(net.grid_feet())))
		if int(x.n) > 0:
			x["from"] = at
	else:
		if x.get("from") is Array:
			HC._put_token(net, tk, int(x.from[0]), int(x.from[1]))
		x.erase("from")
		x.erase("n")

# Its lines on the DM's card: the save, and what came of it as a button that turns it round. null for none.
static func rows(tree: SceneTree, t: Dictionary, net, s: Dictionary, holder: Control) -> Control:
	if not s.has("after"):
		return null
	var v := K.VB(6)
	v.name = "AfterRows"
	var taps := false
	for x in s.after["do"]:
		if str(x.get("line", "")) == "":
			continue
		var row := K.HB(10, [K.expand(K.center_v(K.L(str(x.line), t.fb, 14, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})))])
		if not x.get("fixed", false):
			taps = true
			var col: Color = t.danger if x.bad else t.success
			var b := K.P({"fill": Color(col, 0.16), "radius": 12, "border": col, "bw": 1.5}, K.L(str(x.res), t.fb, 14, col), [12, 6, 12, 6])
			b.name = "After_" + str(x.p)
			b.mouse_filter = Control.MOUSE_FILTER_STOP
			K.on_tap(b, func():
				x["dm"] = not x.bad
				load("res://ui/hit_card.gd")._mast_again(tree, t, net, s, holder))
			b.mouse_filter = Control.MOUSE_FILTER_STOP
			row.add_child(K.center_v(b))
		v.add_child(row)
	if v.get_child_count() == 0:
		v.free()
		return null
	if str(s.get("after_again", "")) != "":
		v.add_child(K.L(str(s.after_again), t.fb, 12, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	if taps:
		v.add_child(K.L("Tap a result to change it.", t.fb, 12, t.text2))
	return v

# ---------- a deflected attack thrown back ----------

# Who it can go to: [{id, name}], the attacker first when it's near enough. b: core/after_hit.gd throw_back.
# No map up: the attacker, as far as the app can tell.
static func throw_at(tree: SceneTree, b: Dictionary, h: Dictionary) -> Array:
	var from := {"id": str(h.get("from_id", "")), "name": str(h.get("from", "the attacker"))}
	var f := TargetPick.table_toks(tree)
	if f.mine < 0:
		return [from] if from.id != "" else []
	var me: Dictionary = f.toks[f.mine]
	var sq := maxi(1, int(f.net.grid_feet())) if f.net != null else 5
	var walls := TargetPick.walls_of(f)
	var hid: Callable = TargetPick.hides_of(f)
	var out := []
	for x in f.toks:
		if not (x is Dictionary) or not TargetPick._monster(x) or (x.has("hp") and int(x.hp) <= 0) or TargetPick.gap(me, x) * sq > int(b.feet) or TargetPick.walled(walls, me, x) \
				or (hid.is_valid() and hid.call(str(x.get("id", ""))) == true):
			continue
		out.append({"id": str(x.get("id", "")), "name": str(x.get("name", "it")), "gap": TargetPick.gap(me, x)})
	out.sort_custom(func(p, q): return p.id == from.id or (q.id != from.id and int(p.gap) < int(q.gap)))
	return out.slice(0, 5)

# The question under a reaction that took all of the damage off: null when there's nothing to throw, or nobody near.
# done(): it's answered. The rest is sent from here (2024) or by the sheet (2014: an attack roll).
static func throw_row(tree: SceneTree, ch: Dictionary, name: String, h: Dictionary, back: int, t: Dictionary, done: Callable) -> Control:
	var b := AfterHit.throw_back(ch, name, h, back)
	if b.is_empty():
		return null
	var at := throw_at(tree, b, h)
	if at.is_empty() or _sheet_of(tree, ch) == null:
		return null
	var v := K.VB(8)
	v.name = "ThrowBack"
	_throw_fill(tree, ch, v, b, at, 0, t, done)
	return v

# This character's sheet as it is now: a phone turned makes another.
static func _sheet_of(tree: SceneTree, ch: Dictionary):
	var out = null
	for x in tree.get_nodes_in_group("cc_sheets"):
		if is_same(x.ch, ch) and not x.is_queued_for_deletion() and (out == null or not x.area):
			out = x
	return out

static func _throw_fill(tree: SceneTree, ch: Dictionary, v: Control, b: Dictionary, at: Array, k: int, t: Dictionary, done: Callable) -> void:
	for c in v.get_children():
		v.remove_child(c)
		c.queue_free()
	v.add_child(K.HB(10, [K.expand(K.L("Deflected", t.fh, 18, t.accent)), K.center_v(K.L("nothing gets through", t.fb, 13, t.text2))]))
	if at.size() > 1:
		var who := _flow()
		for i in at.size():
			who.add_child(_pill(t, str(at[i].name), t.accent, i == k, func(): _throw_fill(tree, ch, v, b, at, i, t, done)))
		v.add_child(who)
	var row := _flow()
	var go := _pill(t, "Throw it back · 1 %s" % ("point" if b.y24 else "ki"), t.accent, true, func():
		var sheet = _sheet_of(tree, ch)
		if sheet != null and AfterHit.spend(ch):
			sheet.throw_back(b, at[k])
		done.call())
	go.name = "Throw"
	row.add_child(go)
	var no := _pill(t, "Let it go", t.text, false, func(): done.call())
	no.name = "LetGo"
	row.add_child(no)
	v.add_child(row)
	v.add_child(K.L(("At %s. " % str(at[k].name) if at.size() == 1 else "") + AfterHit.throw_note(b), t.fb, 13, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
