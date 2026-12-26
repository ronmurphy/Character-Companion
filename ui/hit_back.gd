# What a monster does as it's hit, or drops (the user's pick, 2026-12-25: A of mockups/shots/app/
# srd-7-14-options-hit-or-drops.jpg). core/hit_back.gd reads the words. Here, on the DM's hit card (ui/hit_card.gd):
#   offer, parry, settle  a Parry (2024's Riposte) as a button, only when it would make that hit a miss;
#   tough                 a boar's Relentless: it stays up at 1, and a button for the other call;
#   heat                  a Heated Body: whoever hit it up close has it to roll (core/turn_due.gd's "now" lines);
# and on the player's phone the card that asks them (watch). A burst's line: ui/turn_due.gd.
extends RefCounted

const K := preload("res://ui/kit.gd")
const HitBack := preload("res://core/hit_back.gd")
const Monsters := preload("res://core/monsters.gd")
const Fight := preload("res://core/fight.gd")
const Play := preload("res://core/play.gd")
const TurnDue := preload("res://core/turn_due.gd")
const TurnHarm := preload("res://core/turn_harm.gd")

static func _hc():
	return load("res://ui/hit_card.gd")

# ---------- Parry ----------

# What it could add to its AC against this hit now, {} when it wouldn't help or it can't: {name, n, then, ac}. (A
# natural 20 hits whatever its AC; its reaction may be spent, or it may be stunned.)
static func offer(net, s: Dictionary) -> Dictionary:
	if s.get("melee", false) != true or str(s.kind) != "roll" or s.missing or s.has("sheet_hp") or s.has("parry") or s.options[s.pick].get("on", false) != true or int(s.get("was", 1)) <= 0:
		return {}
	var c: Dictionary = s.cov if s.get("cov") is Dictionary else {}
	if not c.has("roll") or c.get("off", false) or c.crit or c.get("sure", false):
		return {}
	var tk: Dictionary = net.table_token(str(s.id))
	var p := HitBack.parry(Monsters.of(tk)) if str(tk.get("owner", "")) == "" else {}
	if p.is_empty() or int(c.roll) >= int(c.ac) + int(c.n) + int(p.n):
		return {}
	if net.in_fight():
		var e := Fight.entry(net.fight, str(s.id))
		if e.get("reacted", false) == true or Fight.cant_yet(e) or Fight.mast_by(e, "NoReact").size() or load("res://core/lasting.gd").no_react(e.get("conds", [])) != "" or Play.cant_act_of(load("res://ui/dm_card.gd")._fight_conds(net, str(s.id))) != "":
			return {}
	return p.merged({"ac": int(c.ac) + int(c.n) + int(p.n)})

# The card's button for it. short: on a joined card's row.
static func word(net, s: Dictionary, short := false) -> String:
	var p := offer(net, s)
	return "" if p.is_empty() else ("%s: AC %d" if short else "%s: AC %d, it misses") % [str(p.name), int(p.ac)]

static func parry(tree: SceneTree, t: Dictionary, net, s: Dictionary, holder: Control) -> void:
	var p := offer(net, s)
	var miss: int = (s.options as Array).find_custom(func(o): return o.get("on", false) != true and o.get("undo", false) != true)
	if p.is_empty() or miss < 0:
		return
	s["parry"] = p
	s.cov["parry"] = int(p.n)
	s.cov["parry_name"] = str(p.name)
	if net.in_fight() and not Fight.entry(net.fight, str(s.id)).is_empty():
		p["spent"] = true
		net.fight_op({"op": "reacted", "id": str(s.id)})
	_hc()._cover_put(s, int(s.cov.n))
	_hc()._dm_apply(tree, t, net, s, holder, miss)
	for x in _riders(s, holder):
		x["parried"] = int(x.pick)
		_hc()._dm_apply(tree, t, net, x, holder, _nothing(x))

# What came with that hit as rows of their own on the card: Sneak Attack's dice, a Smite's, Divine Strike, a coat of
# poison, a staff's charges, a slaying arrow. Each says which hit it rides on (rides: ui/sheet.gd _rides), whenever it
# came; an app from before 2026-12-25 doesn't, and the two it could say are looked for after that hit.
static func _riders(s: Dictionary, holder: Control) -> Array:
	var out := []
	var hits: Array = holder.get_meta("hits", []) if is_instance_valid(holder) else []
	var at := hits.find_custom(func(y): return is_same(y, s))
	var next := range(at + 1, hits.size()).filter(func(i): return str(hits[i].get("kind", "")) == "roll")
	for i in hits.size():
		var x: Dictionary = hits[i]
		if i == at or str(x.get("id", "")) != str(s.id) or _nothing(x) < 0:
			continue
		var on: bool = str(x.rides) == str(s.log_id) if x.has("rides") else (i > at and (next.is_empty() or i < int(next[0])) and (str(x.what) == "Sneak Attack" or str(x.what).contains("Smite")))
		if on:
			out.append(x)
	return out

# Its option that takes all of it back: Undo, or "It saved" where that's no damage; -1: none.
static func _nothing(x: Dictionary) -> int:
	var all: Array = x.get("options", [])
	var k := all.find_custom(func(o): return o.get("undo", false) == true)
	return k if k >= 0 else all.find_custom(func(o): return o.get("on", false) != true and int(o.get("k", 0)) == 0 and int(o.get("up", 0)) == 0 and not o.get("lr", false))

# One that comes once its hit was turned aside already (its player was still picking): nothing, from the start. k: what
# it would have done.
static func rides_on(s: Dictionary, k: int) -> int:
	var hit: Dictionary = load("res://ui/after_hit.gd").lately(str(s.rides))
	if not hit.has("parry") or hit.options[hit.pick].get("on", false) == true or _nothing(s) < 0:
		return k
	s["parried"] = k
	return _nothing(s)

# The DM's call goes back to a hit: not parried after all, and its reaction is there again.
static func settle(tree: SceneTree, t: Dictionary, net, s: Dictionary, holder: Control, k: int) -> void:
	if not s.has("parry") or s.options[k].get("on", false) != true:
		return
	if not beaten(s):
		if s.parry.get("spent", false) == true:
			net.fight_op({"op": "reacted", "id": str(s.id), "on": false})
		s.erase("parry")
		s.cov.erase("parry")
		s.cov.erase("parry_name")
		_hc()._cover_put(s, int(s.cov.n))
	for x in _riders(s, holder):
		if x.has("parried"):
			var was := int(x.parried)
			x.erase("parried")
			_hc()._dm_apply(tree, t, net, x, holder, was)

# The same attack, turned by its player after the Parry (2024's Peerless Skill): its new roll is against the AC the Parry
# made, and the reaction stays spent.
static func again(s: Dictionary, old: Dictionary) -> void:
	if old.has("parry") and s.get("cov") is Dictionary and s.cov.has("roll"):
		s["parry"] = (old.parry as Dictionary).merged({"after": true})
		s.cov["parry"] = int(old.parry.n)
		s.cov["parry_name"] = str(old.parry.name)

# …and it's over that AC too.
static func beaten(s: Dictionary) -> bool:
	return s.has("parry") and s.parry.get("after", false) == true and int(s.cov.roll) >= int(s.cov.ac) + int(s.cov.n) + int(s.parry.n)

static func parry_line(s: Dictionary) -> String:
	if not s.has("parry"):
		return ""
	if s.options[s.pick].get("on", false) == true:
		return "%s: AC %d for this hit, and it hits all the same. Its reaction is used." % [str(s.parry.name), int(s.cov.ac) + int(s.cov.n) + int(s.parry.n)]
	return "%s: AC %d for this hit, so it misses. Its reaction is used.%s" % [str(s.parry.name), int(s.parry.ac), (" Now %s at %s, if it's in reach." % [str(s.parry.then), str(s.who)]) if str(s.parry.then) != "" else ""]

# For whoever it turned aside (core/table_net.gd _log_merge).
static func parry_said(s: Dictionary) -> String:
	if not s.has("parry") or s.options[s.pick].get("on", false) == true:
		return ""
	var what := str(s.what)
	return "%s turns your %s aside.%s" % [str(s.to), what if what != "" else "attack", " No damage." if int(s.applied) <= 0 else ""]

# ---------- Relentless ----------

# 1: this damage leaves it at 1 hit point; -1: it would, but the DM says it drops; 0: nothing to do with it. Used up
# with this hit, and there again when the DM changes the call.
static func tough(net, s: Dictionary, hp: int, dmg: int, tk: Dictionary, st: Dictionary) -> int:
	if not HitBack.holds(st, hp, dmg) or s.get("gone", false) == true or (HitBack.tough_used(tk) and s.get("tough", false) != true):
		_tough_put(net, s, tk, false)
		return 0
	var f: Dictionary = s.get("fort", {})
	s["fort"] = f
	f["up"] = f.dm if f.has("dm") else true
	_tough_put(net, s, tk, f.up)
	s.fort_line = "Relentless: a hit of %d or less leaves it at 1 HP. Once, until it rests." % HitBack.tough(st) if f.up else "Relentless not used: it goes down (your call)"
	s.fort_said = "Relentless: it stays up" if f.up else ""
	return 1 if f.up else -1

static func _tough_put(net, s: Dictionary, tk: Dictionary, on: bool) -> void:
	if on != (s.get("tough", false) == true):
		s["tough"] = on
		net.token_put(str(s.id), {"day": HitBack.day_with(tk, on)})

# ---------- hot to hit ----------

# Whoever hit it up close has its heat to roll, or not after all (the hit was called a miss): with what it did to them.
static func heat(net, s: Dictionary) -> void:
	var by := str(s.get("by_id", ""))
	if s.get("melee", false) != true or by == "" or not net.in_fight():
		return
	if not s.has("heat"):  # as it hit: a Push may move it away since
		var tk: Dictionary = net.table_token(str(s.id))
		var at: Dictionary = net.table_token(by)
		var h := HitBack.heat(Monsters.of(tk)) if not s.missing and not Fight.entry(net.fight, by).is_empty() else {}
		if h.size() and int(h.feet) > 0 and tk.has("c") and at.has("c") and load("res://ui/target_pick.gd").gap(at, tk) * maxi(1, int(net.grid_feet())) > int(h.feet):
			h = {}
		s["heat"] = h
	var on: bool = (s.heat as Dictionary).size() > 0 and s.options[s.pick].get("on", false) == true
	if on == (s.get("hot", false) == true):
		return
	s["hot"] = on
	var uid := str(s.log_id)
	if on:
		net.harm_put(by, {"name": str(s.heat.name), "dice": str(s.heat.dice), "type": str(s.heat.type), "at": "now", "whose": "own", "tie": ""}, uid, net.table_token(str(s.id)))
		return
	net.harm_off(by, "", uid)
	var k := "hot|%s|%s" % [by, uid]
	var did = net.dids().get(k)
	if did is Dictionary:  # rolled already
		for id in did.get("hits", []):
			net.fix_hit(str(id), -1, "Undo")
		load("res://ui/turn_due.gd").toks_back(net, did, str(k.hash()))
		net.due_did(k, {})

static func heat_line(net, s: Dictionary) -> String:
	if s.get("hot", false) != true:
		return ""
	var d = net.dids().get("hot|%s|%s" % [str(s.by_id), str(s.log_id)])
	if d is Dictionary and (d.get("hits", []) as Array).size() + (d.get("toks", []) as Array).size() == 0:
		return "%s: %s" % [str(s.heat.name), str(d.t)]
	return "%s: %s to %s" % [str(s.heat.name), ("%s %s" % [str(s.heat.dice), str(s.heat.type)]) if not d is Dictionary else str(d.t), str(s.who)]

# As it drops: what its burst asks, in words when there's no fight whose turn order asks it.
static func burst_line(net, s: Dictionary) -> String:
	var b := HitBack.burst(Monsters.of(net.table_token(str(s.id))))
	if b.is_empty() or s.get("ko_on", false) == true:
		return ""
	if net.in_fight() and not Fight.entry(net.fight, str(s.id)).is_empty():
		return "It bursts: the turn order asks who saves." if TurnDue.bursts(net, true).any(func(r): return str(r.id) == str(s.id)) else ""
	var what := HitBack.dice_words(b)
	return "%s: %s save, DC %d, within %d ft%s." % [str(b.name), str(b.ab).to_upper(), int(b.dc), int(b.feet), (": %s%s" % [what, ", half on a success" if b.half else ""]) if what != "" else ""]

# ---------- the player's card ----------

static var _gone := {}  # {a line's key: rolling, or rolled: the host's word that it's done is still to come}

# Kept in step by the turn order (ui/turn_ui.gd): a card for each hot thing I hit, up until it's rolled or the DM
# takes it back.
static func watch(tu) -> void:
	var net = tu.net
	if net == null or not is_instance_valid(net) or net.is_dm() or not tu.is_inside_tree():
		return
	var want := {}
	for r in TurnDue.rows(net, tu._hidden_now()):
		if str(r.at) == "now" and r.get("me", false) == true:
			want[str(r.k)] = r
	for k in _gone.keys():
		if not want.has(k):
			_gone.erase(k)
	if want.is_empty() and tu.get_tree().root.get_node_or_null("HitCards") == null:
		return
	var box: Control = _hc()._layer(tu.get_tree())
	for c in box.get_children():
		if str(c.get_meta("kind", "")) != "hot" or c.is_queued_for_deletion():
			continue
		if want.has(c.get_meta("k")) and is_instance_valid(instance_from_id(int(c.get_meta("tu")))):
			want.erase(c.get_meta("k"))
		else:
			c.queue_free()
	for k in want:
		if not _gone.has(k):
			box.add_child(_hot_card(tu, want[k]))

static func _hot_card(tu, r: Dictionary) -> Control:
	var t: Dictionary = tu.t
	var from := str(r.from) if str(r.from) != "" else "It"
	var holder := K.VB(0)
	holder.name = "HotCard"
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for m in [["kind", "hot"], ["k", str(r.k)], ["tu", tu.get_instance_id()]]:
		holder.set_meta(m[0], m[1])
	var go := func(typed: bool):
		_gone[str(r.k)] = true
		holder.queue_free()
		if not is_instance_valid(tu):
			_gone.erase(str(r.k))
			return
		if not await load("res://ui/turn_due.gd").mine(tu, r, typed):
			_gone.erase(str(r.k))  # tapped away from the pad: asked again
		if is_instance_valid(tu):
			tu.mark_dirty()
	var roll: Control = _hc()._button(t, "Roll %s" % str(r.h.dice), "", t.accent, go.bind(false))
	roll.name = "HotRoll"
	var typed_: Control = _hc()._button(t, "I rolled", "", t.text, go.bind(true))
	typed_.name = "HotTyped"
	var title: String = {"fire": "%s burns you", "acid": "%s's acid burns you"}.get(str(r.h.type), "%s hurts you") % (from.left(1).to_upper() + from.substr(1))
	var v := K.VB(8, [K.HB(10, [K.expand(K.L(title, t.fh, 20, t.accent, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})), K.center_v(K.L(TurnHarm.dice_words(r.h), t.fb, 14, t.text2))]),
		K.L("You hit it up close (%s)." % str(r.h.name), t.fb, 15, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}), K.HB(8, [roll, typed_]), K.L("The DM can cancel it.", t.fb, 12, t.text2)])
	var card := K.P({"fill": Color(t.sheet.fill, 0.97), "radius": 16, "border": t.accent, "bw": 2.0, "shadow": true}, v, [14, 12, 14, 12])
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	holder.add_child(card)
	return holder
