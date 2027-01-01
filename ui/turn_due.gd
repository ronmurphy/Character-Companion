# What happens as a turn starts or ends, a line each with its number and one button (the user's pick, 2026-12-25: A of
# mockups/shots/app/srd-7-14-options-turn-start.jpg): Burning, a fire aura, Regeneration, being swallowed. What's due and
# whose it is: core/turn_due.gd. Here the lines (in the turn order and on the player's turn bar, over the reminders)
# and the buttons' work. A player rolls their own dice; the DM the monsters', and a player's whose phone is away.
extends RefCounted

const K := preload("res://ui/kit.gd")
const Fight := preload("res://core/fight.gd")
const TurnDue := preload("res://core/turn_due.gd")
const TurnHarm := preload("res://core/turn_harm.gd")
const Monsters := preload("res://core/monsters.gd")
const Play := preload("res://core/play.gd")
const DiceHand := preload("res://ui/dice_hand.gd")
const RollPad := preload("res://ui/roll_pad.gd")
const CombatLog := preload("res://ui/combat_log.gd")
const SaveEdge := preload("res://core/save_edge.gd")
const HitBack := preload("res://core/hit_back.gd")
const Don := preload("res://core/don.gd")
const MonsterSaves := preload("res://core/monster_saves.gd")
const U := preload("res://core/util.gd")

# The lines, or null. tu: the turn order (ui/turn_ui.gd), with its theme, its table and its map.
static func lines(tu, rows: Array) -> Control:
	if rows.is_empty():
		return null
	var v := K.VB(5)
	v.name = "TurnDue"
	for r in rows:
		v.add_child(_line(tu, r))
	return v

static func _flow() -> HFlowContainer:
	var fl := K.flow()
	fl.name = "Buttons"
	return fl

static func _line(tu, r: Dictionary) -> Control:
	var t: Dictionary = tu.t
	var net = tu.net
	var dm: bool = net.is_dm()
	var done: bool = r.has("did")
	var col: Color = t.success if done else (tu.tone_col(t, "danger") if r.kind == "regen" and r.dies else tu.tone_col(t, "warn"))
	var said := "%s: %s" % [str(r.lead), str(r.text)] if not done else "%s: %s." % [str(r.lead), str(r.did.t) if r.kind != "save" else TurnDue.asked_said(r)]
	var icon: String = "check" if done else {"harm": "rage" if str(r.get("h", {}).get("type", "")) == "fire" else "effect", "info": "effect", "regen": "hp", "area": "rage" if str(r.get("h", {}).get("type", "")) == "fire" else "effect", "gulp": "effect", "nap": "effect", "save": "effect", "wild": "effect", "ask": "effect", "drift": "effect", "fall": "effect", "don": "", "burst": "rage" if str(r.get("h", {}).get("type", "")) == "fire" else "effect"}[str(r.kind)]
	var v := K.VB(5, [K.P({"fill": Color(col, 0.1 if done else 0.16), "radius": 9, "border": Color(col, 0.5 if done else 0.85), "bw": 1.5},
		K.HB(7, [K.center_v(K.glyph(icon, col, 17, 0.85) if icon != "" else K.icon("shield", col, 15)), K.expand(K.L(said, t.fb, 12, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))]), [8, 4, 8, 5])])
	v.name = "Due_" + str(r.kind)
	v.set_meta("k", str(r.k))
	var fl := _flow()
	if done:
		if dm and r.kind == "nap" and _nap_lr(net, r) > 0:
			fl.add_child(_btn(tu, "Legendary Resistance (%d left)" % _nap_lr(net, r), "DueLR", nap_lr.bind(tu, r)))
		if dm and (r.kind != "nap" or (r.did.has("nap") and (not r.has("l") or r.did.nap.has("l"))) or r.at == "now"):  # (an older host's app doesn't keep what to put back)
			fl.add_child(_btn(tu, "Undo", "DueUndo", undo.bind(tu, r)))
	else:
		match str(r.kind):
			"harm":
				if r.me:
					fl.add_child(_btn(tu, "Roll %s" % _dice_all(r.h), "DueRoll", mine.bind(tu, r, false), true))
					fl.add_child(_btn(tu, "I rolled", "DueTyped", mine.bind(tu, r, true)))
				else:
					var ask: bool = r.h.has("save") and str(r.dev) != ""
					var own: bool = str(r.h.whose) == "own" and str(r.dev) != "" and r.get("late", false) != true
					var b := _btn(tu, "Ask %s to save" % str(r.who) if ask else ("Roll %s for %s" % [_dice_all(r.h), str(r.who)] if str(r.dev) != "" else "Roll %s" % _dice_all(r.h)), "DueRoll", theirs.bind(tu, r), not own)
					if own:
						b.tooltip_text = "Their phone asks them: only if it's away"
					fl.add_child(b)
					if r.at == "now":
						fl.add_child(_btn(tu, "Not this time", "DueSkip", cancel.bind(tu, r)))
					elif str(r.h.tie) == "Inside":  # no-go for another reason: a pit, deep water
						fl.add_child(_btn(tu, "It isn't solid", "DueSkip", skip.bind(tu, r)))
			"regen":
				var dead: bool = int(r.hp) <= 0
				if r.dies:
					fl.add_child(_btn(tu, "It's dead", "DueDead", slain.bind(tu, r), true))
					fl.add_child(_btn(tu, "It heals anyway", "DueHeal", heal.bind(tu, r)))
				elif r.stopped:
					fl.add_child(_btn(tu, "It heals anyway", "DueHeal", heal.bind(tu, r)))
				else:
					fl.add_child(_btn(tu, "+%d HP" % int(r.n), "DueHeal", heal.bind(tu, r), true))
					fl.add_child(_btn(tu, "It's dead" if dead else "Not this turn", "DueDead" if dead else "DueSkip", slain.bind(tu, r) if dead else skip.bind(tu, r)))
			"area", "burst":
				var on := _ticked(tu, r)
				for x in r.list:
					var yes: bool = x in on
					var why := "behind a wall" if x.get("shut", false) == true else ("%d ft" % int(x.far) if int(x.far) > 5 else "")
					var c := _btn(tu, str(x.name) + (" · " + why if why != "" else ""), "DueWho_" + str(x.id).validate_node_name(), func():
						if not tu._due_ticks.has(r.k):
							tu._due_ticks[r.k] = {}
						tu._due_ticks[r.k][x.id] = not yes
						tu.mark_dirty(), yes)
					fl.add_child(c)
				v.add_child(fl)
				fl = _flow()
				fl.name = "Go"
				if r.kind == "burst":
					if on.size():
						fl.add_child(_btn(tu, _ask_words(on), "DueRoll", func(): burst(tu, r), true))
				elif on.size():
					fl.add_child(_btn(tu, "Roll and send to %s" % (str(on[0].name) if on.size() == 1 else str(on.size())), "DueRoll", func(): area(tu, r), true))
					if r.has("zone"):
						fl.add_child(_btn(tu, "I rolled", "DueTyped", func(): area(tu, r, true)))
				fl.add_child(_btn(tu, "Not this turn" if r.kind == "area" else "No burst", "DueSkip", skip.bind(tu, r)))
			"ask":
				fl.add_child(_btn(tu, "Ask %s to save" % str(r.list[0].name) if str(r.list[0].dev) != "" else "Roll its save", "DueRoll", func(): burst(tu, r), true))
				if r.has("zone") and str(r.h.dice) != "":  # its damage from the DM's own dice (the user, 2026-12-30)
					fl.add_child(_btn(tu, "I rolled", "DueTyped", func(): burst(tu, r, true)))
				if r.has("zone"):
					fl.add_child(_btn(tu, "Not this time", "DueSkip", skip.bind(tu, r)))
			"drift":
				fl.add_child(_btn(tu, "Move it 10 ft", "DueDrift", drift.bind(tu, r), true))
				fl.add_child(_btn(tu, "It stays", "DueSkip", skip.bind(tu, r)))
			"don":
				fl.add_child(_btn(tu, ("Put it on" if r.on else "Take it off") + " · action", "DueDon", don.bind(tu, r), true))
				fl.add_child(_btn(tu, "Not now", "DueSkip", don_off.bind(tu)))
			"nap":
				fl.add_child(_btn(tu, "Roll its %s save" % str(r.ab).to_upper(), "DueRoll", nap.bind(tu, r), true))
				if r.at == "now":  # (its hit points were only put right)
					fl.add_child(_btn(tu, "Not this time", "DueSkip", skip.bind(tu, r)))
			"save":
				fl.add_child(_btn(tu, "Ask %s to save" % str(r.who), "DueRoll", ask_save.bind(tu, r), true))
				fl.add_child(_btn(tu, "Not this time", "DueSkip", skip.bind(tu, r)))
			"wild":
				var its: bool = str(r.dev) != "" and not r.me
				var b := _btn(tu, "Roll a d10" + (" for %s" % str(r.who) if its else ""), "DueRoll", wild.bind(tu, r, false), not its)
				if its:
					b.tooltip_text = "Their phone asks them: only if it's away"
				fl.add_child(b)
				if r.me:
					fl.add_child(_btn(tu, "I rolled", "DueTyped", wild.bind(tu, r, true)))
			"fall":
				for ft in [10, 20, 30, 40, 60]:
					fl.add_child(_btn(tu, "%d ft" % ft, "DueFall_%d" % ft, fall.bind(tu, r, ft)))
				fl.add_child(_btn(tu, "Other ›", "DueFall", fall.bind(tu, r, 0)))
				fl.add_child(_btn(tu, "On the ground", "DueSkip", skip.bind(tu, r)))
			"gulp":
				for x in r.list:
					fl.add_child(_btn(tu, "%s is %s" % [str(x.name), str(r.h.tie).to_lower()], "DueGulp_" + str(x.id).validate_node_name(), gulp.bind(tu, r, x)))
	# How it ends, on its own turn: "Put it out · action, Prone".
	if r.kind == "harm" and str(r.h.whose) == "own" and r.get("late", false) != true or (r.kind == "info" and str(r.h.tie) == "Attached"):
		var mon: bool = dm and str(r.get("dev", "")) == ""
		if str(r.h.tie) in ["Burning", "Attached"] and (mon or not dm):
			var how := str(r.h.get("out", ""))
			var act := "its action" if mon else "action"
			var w: String = "Pull it off · " + act if str(r.h.tie) == "Attached" else "Put it out · " + act + {"prone": ", Prone", "dex10": ", a DC 10 DEX check"}.get(how, "")
			fl.add_child(_btn(tu, w, "DueOut", out_now.bind(tu, r, mon)))
		elif str(r.h.tie) == "Infernal Wound":
			v.add_child(K.L(str(r.h.get("out", "")), t.fb, 11, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	if fl.get_child_count():
		v.add_child(fl)
	else:
		fl.free()
	return v

static func _btn(tu, text: String, n: String, fn: Callable, main := false) -> Control:
	var c: Control = tu._chip(text, fn, main, 13)
	c.name = n
	return c

static func _dice_all(h: Dictionary) -> String:
	return " + ".join([str(h.dice)] + (h.get("plus", []) as Array).map(func(p): return str(p.dice)))

static func _ticked(tu, r: Dictionary) -> Array:
	var by: Dictionary = tu._due_ticks.get(r.k, {})
	return (r.list as Array).filter(func(x): return by.get(x.id, x.on) == true)

# The lines whose dice are rolling, by table: kept here, not on the turn order, which is made anew when the phone's
# turned while they roll (the review, 2026-12-25). Two minutes at most.
static var _busy := {}

static func _rolling(net, k: String, on: bool) -> void:
	if on:
		_busy["%d|%s" % [net.get_instance_id(), k]] = Time.get_ticks_msec()
	else:
		_busy.erase("%d|%s" % [net.get_instance_id(), k])

# Whether that line is still to do: a second tap, or the player's phone and the DM at the same moment.
# (bare: one with no fight and so no line: ui/wall_burn.gd's card, gone at its first tap.)
static func _open(net, r: Dictionary) -> bool:
	if r.get("bare", false) == true:
		return net != null and is_instance_valid(net)
	return net != null and is_instance_valid(net) and net.in_fight() and TurnDue.rows(net).any(func(x): return str(x.k) == str(r.k) and not x.has("did")) \
		and Time.get_ticks_msec() - int(_busy.get("%d|%s" % [net.get_instance_id(), str(r.k)], -120000)) >= 120000

static func _did(net, r: Dictionary, did: Dictionary) -> void:
	if r.get("bare", false) != true:
		net.due_did(str(r.k), did)

static func _redraw(tu) -> void:
	if is_instance_valid(tu):
		tu.mark_dirty()

static func _said(n: int, h: Dictionary) -> String:
	return "%d %s" % [n, str(h.type)] if str(h.type) != "" else "%d hit point%s lost" % [n, "" if n == 1 else "s"]

# Its dice, rolled by the app: {n, type, parts: [{n, type}], total, text}. by: whose token they fly at (the DM's screen).
static func _roll(tu, h: Dictionary, by := "", tag := "") -> Dictionary:
	Play.take_dice()
	var a := Play.roll(str(h.dice))
	var out := {"n": int(a.total), "type": str(h.type), "parts": [], "total": int(a.total), "text": str(a.text)}
	for p in h.get("plus", []):
		var b := Play.roll(str(p.dice))
		out.parts.append({"n": int(b.total), "type": str(p.type)})
		out.total += int(b.total)
		out.text += " + " + str(b.text)
	var hand = DiceHand.new()
	hand.add_all(Play.take_dice())
	if tu.net.is_dm():
		hand.fly_monster(tu.get_tree(), by, tag)
	elif DiceHand.on():
		hand.fly(tu.get_tree(), tu.ch, {"n": out.total, "what": " (%s)" % str(h.name)})
	await hand.wait()
	return out

# The same from real dice, on the pad: {} when it was tapped away.
static func _typed(tu, lead: String, h: Dictionary) -> Dictionary:
	var tree: SceneTree = tu.get_tree()
	var t: Dictionary = tu.t
	var got := {"parts": [], "total": 0, "text": "rolled"}
	for p in [{"dice": h.dice, "type": h.type}] + h.get("plus", []):
		var d: Array = load("res://ui/dm_card.gd").split(str(p.dice))
		var a: Dictionary = await RollPad.ask(tree, t, lead, "%dd%d" % [int(d[0]), int(d[1])], int(d[2]))
		if not a.has("n"):
			return {}
		var n := int(a.n) + int(d[2])
		got.total += n
		if p.type != h.type:
			got.parts.append({"n": n, "type": str(p.type)})
	return got

# ---------- the buttons ----------

# The player's own: rolled here, or typed from their real dice. False: tapped away, nothing rolled.
static func mine(tu, r: Dictionary, typed: bool) -> bool:
	if not _open(tu.net, r):
		return true
	var net = tu.net
	_rolling(net, str(r.k), true)
	var got := {}
	if typed:
		got = await _typed(tu, str(r.lead), r.h)
		if got.is_empty():
			if is_instance_valid(net):
				_rolling(net, str(r.k), false)
			return false
	else:
		got = await _roll(tu, r.h)
	if not is_instance_valid(net):
		return true
	_rolling(net, str(r.k), false)
	if not _open(net, r):
		return true  # the DM did it meanwhile
	var did := {"t": _said(int(got.total), r.h) + (", a save for half" if str(r.h.get("ab", "")) != "" else ""), "hits": [net.turn_harm(r.h, int(got.total), got.parts)]}
	_did(net, r, did)
	if r.at == "now" or r.h.get("once", false) == true:  # (once: an Acid Arrow's later acid, "at the end of its next turn")
		net.harm_off(str(r.id), str(r.h.tie) if r.at != "now" else "", str(r.h.get("uid", "")))
	_redraw(tu)
	return true

# The DM's: a monster's own, or a player's (their phone takes it).
static func theirs(tu, r: Dictionary) -> void:
	if not _open(tu.net, r):
		return
	var net = tu.net
	_rolling(net, str(r.k), true)
	var h: Dictionary = r.h
	var got: Dictionary = await _roll(tu, h, str(r.id), str(r.lead))
	if not is_instance_valid(net):
		return
	_rolling(net, str(r.k), false)
	if not _open(net, r):
		return
	var did := {"t": _said(int(got.total), h), "hits": [], "toks": []}
	if str(r.dev) != "" and h.has("save"):
		var ids: Array = net.call_save([str(r.dev)], {"from": str(h.get("from", h.name)), "from_id": str(h.get("from_id", "")), "art": _art(net, h), "what": str(h.name), "ab": str(h.save.ab), "dc": int(h.save.dc),
			"dmg": int(got.total), "type": str(h.type), "half": false, "hide_dc": load("res://ui/save_call.gd").hides_dc()})
		did.hits = ids
		did.t = "%s is asked for a %s save, or %d %s" % [str(r.who), str(h.save.ab).to_upper(), int(got.total), str(h.type)]
	elif str(r.dev) != "":
		did.hits = [_send(net, h, str(r.dev), str(r.who), got)]
	else:
		_token(net, str(r.id), str(h.name), h, got, did, "")
	if h.has("drink"):  # a stirge drinks its fill, then lets go as this turn ends (core/table_net.gd "next")
		var drunk := int(h.get("drunk", 0)) + int(got.total)
		did["drunk"] = int(got.total)
		did.t += ", %d so far" % drunk if drunk < int(h.drink) else ": it has drunk its fill, and lets go as this turn ends"
		_drunk(net, r, drunk)
	net.due_did(str(r.k), did)
	if r.at == "now":
		net.harm_off(str(r.id), "", str(h.get("uid", "")))
	if h.get("once", false) == true:
		net.harm_off(str(r.id), str(h.tie), str(h.get("uid", "")))
	if h.get("once", false) == true and str(h.tie) == "Swallowed":
		# 2024's giant frog: "If that damage doesn't kill it, the frog disgorges it, causing it to exit Prone."
		net.fight_op({"op": "cond", "id": str(r.id), "n": "Prone", "on": true, "left": -1})
	_redraw(tu)

static func _drunk(net, r: Dictionary, n: int) -> void:
	net.harm_put(str(r.id), r.h.merged({"drunk": n}, true), str(r.h.get("uid", "")), {"id": str(r.h.get("from_id", "")), "name": str(r.h.get("from", ""))})

static func _art(net, h: Dictionary) -> String:
	return str(net.table_token(str(h.get("from_id", ""))).get("art", ""))

static func _send(net, h: Dictionary, dev: String, who: String, got: Dictionary) -> String:
	var from := str(h.get("from", ""))
	return net.send_hit(dev, {"from": from if from != "" else str(h.name), "from_id": str(h.get("from_id", "")), "art": _art(net, h), "to": who, "attack": str(h.name) if from != "" else "",
		"dmg": int(got.total), "type": str(h.type), "parts": got.parts, "is_save": true, "lost": str(h.type) == "", "rolls": [CombatLog.roll(str(h.name), "%s = %d" % [str(got.text), int(got.total)], "", false, true)]})

# A creature's hit points, less what it resists. The line's words say what it took.
static func _token(net, id: String, what: String, h: Dictionary, got: Dictionary, did: Dictionary, name_ := "") -> void:
	var st: Dictionary = Monsters.now(net, net.table_token(id))
	if h.has("save"):
		# (A save as any other, core/save_edge.gd: this was a plain d20.)
		var edge := SaveEdge.at(net, net.table_token(id), str(h.save.ab), {"type": str(h.type)})
		var saved := SaveEdge.roll(edge, st, str(h.save.ab), int(h.save.dc))
		SaveEdge.stagger_used(net, id, edge)
		if saved.made:
			did.t = "%s save %d: no damage" % [str(h.save.ab).to_upper(), saved.tot] if int(edge.sure) == 0 else "%s save made (%s): no damage" % [str(h.save.ab).to_upper(), edge.why]
			return
	var n := 0
	var up := 0  # a golem's Absorption: back, not off
	var notes := []
	for p in [{"n": int(got.total) - Play.parts_sum(got.parts), "type": str(h.type)}] + got.parts:
		var a: Array = Monsters.after_defences(st, int(p.n), str(p.type)) if str(p.type) != "" else [int(p.n), ""]  # (hit points lost aren't damage)
		n += int(a[0])
		if int(net.table_token(id).get("hp", 1)) > 0:
			up += Monsters.absorbed(st, int(p.n), str(p.type))
		if str(a[1]) != "":
			notes.append(str(a[1]))
		# Oil on it (core/gear_use.gd): "if the target takes fire damage before the oil dries", 5 more, once.
		var oil: Array = (Fight.entry(net.fight, id).get("mast", []) as Array).filter(func(m): return str(m.get("p", "")) == "Oil") if str(p.type) == "fire" and Fight.entry(net.fight, id).get("mast") is Array else []
		var more := int(Monsters.after_defences(st, 5, "fire")[0]) if oil.size() and int(a[0]) > 0 else 0
		if more > 0:
			n += more
			notes.append("%d of it from the oil" % more)
			did["oil"] = did.get("oil", []) + [[id, str(oil[0].by), str(oil[0].name), str(oil[0].uid), int(oil[0].get("ends", 10))]]
			net.fight_op({"op": "mastery", "id": id, "p": "Oil", "by": str(oil[0].by), "name": str(oil[0].name), "uid": str(oil[0].uid), "on": false})
	if up > 0:
		notes.append("Absorption: it gets %d HP back" % up)
	if name_ == "":
		did.t = _said(n, h) + (" (%s)" % ", ".join(notes) if notes.size() else "")
	n -= up
	if n < 0:
		var back: Dictionary = net.hurt_token(id, n, "Absorption", "", "", true)  # the DM's to see
		did.toks.append([id, int(back.get("was", 0)) - int(back.get("hp", 0))])
	elif n > 0:
		var hurt: Dictionary = net.hurt_token(id, n, what, str(h.type), "", TurnDue.unseen(net, id), "", str(h.type) != "")
		did.toks.append([id, int(hurt.get("was", 0)) - int(hurt.get("hp", 0))])  # (a boar's Relentless keeps it at 1)
		did["fx"] = did.get("fx", []) + [[id, str(hurt.get("fx", ""))]]
		if hurt.get("tough", false) == true:
			did["tough"] = did.get("tough", []) + [id]

# An aura's, a barbed hide's: one roll for all of them.
static func area(tu, r: Dictionary, typed := false) -> void:
	var on := _ticked(tu, r)
	if on.is_empty() or not _open(tu.net, r):
		return
	var net = tu.net
	_rolling(net, str(r.k), true)
	var tk: Dictionary = net.table_token(str(r.id))
	var h: Dictionary = r.h.merged({"from_id": str(r.id), "from": str(tk.get("name", r.get("by_name", "")))})
	var got: Dictionary = await _typed(tu, str(r.lead), h) if typed else await _roll(tu, h, str(r.id), str(h.name))
	if not is_instance_valid(net):
		return
	_rolling(net, str(r.k), false)
	if got.is_empty() or not _open(net, r):
		return
	var did := {"t": "%s to %s" % [_said(int(got.total), h), net._and(on.map(func(x): return str(x.name)))], "hits": [], "toks": []}
	for x in on:
		var uid := str(str(r.k).hash())
		if str(x.dev) != "":
			uid = _send(net, h, str(x.dev), str(x.name), got)
			did.hits.append(uid)
		else:
			_token(net, str(x.id), str(h.name), h, got, did, str(x.name))
		if r.burns:  # 2024's fire elemental: "Creatures and flammable objects in the Emanation start burning"
			net.harm_put(str(x.id), TurnHarm.burning("2024"), uid, tk)
	_did(net, r, did)
	_redraw(tu)

static func skip(tu, r: Dictionary) -> void:
	if _open(tu.net, r):
		tu.net.due_did(str(r.k), {"t": "not this time" if (r.at == "now" and r.kind == "nap") or r.kind == "save" else ("no burst" if r.kind == "burst" else "it was on the ground" if r.kind == "fall" else "not this turn")})

# It fell that far: the DM's Fall rolls it (ui/hurt_heal.gd), and says so on this line. ft 0: that window asks.
static func fall(tu, r: Dictionary, ft: int) -> void:
	if not _open(tu.net, r):
		return
	var v = load("res://ui/hurt_heal.gd").open(tu.get_tree(), tu.t, tu.net, {"id": r.dev if str(r.dev) != "" else r.id, "name": r.lead, "dev": r.dev, "k": r.k})
	if ft > 0:
		v._amt.text = str(ft)
		v._send()
	tu.mark_dirty()

# Confusion's d10, and on a 1 the die for which way: the app's dice, or typed from real ones.
static func wild(tu, r: Dictionary, typed: bool) -> void:
	if not _open(tu.net, r):
		return
	var net = tu.net
	var tree: SceneTree = tu.get_tree()
	var t: Dictionary = tu.t
	var n := []
	_rolling(net, str(r.k), true)
	for d in [10, 4 if r.y24 else 8]:
		if n.size() and n[0] > 1:
			break
		var got := {}
		if typed:
			got = await RollPad.ask(tree, t, str(r.lead) if n.is_empty() else "A 1: which way?", "1d%d" % d, 0)
		else:  # (the turn order is made anew when the phone's turned)
			got = await _roll(tu, {"dice": "1d%d" % d, "type": "", "name": str(r.lead)}, str(r.id), str(r.lead)) if is_instance_valid(tu) else {"n": randi_range(1, d)}
		if not is_instance_valid(net):
			return
		if not got.has("n") and (n.size() or got.get("app", false) == true):
			got = {"n": randi_range(1, d)}  # (the pad closed after a 1: it was rolled, so the app rolls which way)
		if not got.has("n"):
			_rolling(net, str(r.k), false)
			return
		n.append(clampi(int(got.n), 1, d))
	_rolling(net, str(r.k), false)
	if not _open(net, r):
		return  # the DM did it meanwhile
	net.due_did(str(r.k), {"t": TurnDue.wild_said(n[0], n[-1], r.y24)})
	_redraw(tu)

# A shield, on this player's own turn (ui/sheet.gd don_go).
static func don(tu, r: Dictionary) -> void:
	var sh = tu._sheet()
	if sh != null and _open(tu.net, r) and not tu._blocked("action"):
		sh.don_go(str(r.id), r.on)
		tu.mark_dirty()

static func don_off(tu) -> void:
	Don.clear(tu.ch)
	tu.net._saved()
	tu.mark_dirty()

# The DM: whoever hit it up close isn't burned after all.
static func cancel(tu, r: Dictionary) -> void:
	tu.net.due_did(str(r.k), {"t": "not this time"})  # (the hit's own card says so too: ui/hit_back.gd heat_line)
	tu.net.harm_off(str(r.id), "", str(r.h.get("uid", "")))
	tu.mark_dirty()

# "Ask 2 players, roll for 1".
static func _ask_words(on: Array) -> String:
	var them := on.filter(func(x): return str(x.dev) != "")
	var its := on.filter(func(x): return str(x.dev) == "")
	var l := []
	if them.size():
		l.append("ask %s" % (str(them[0].name) if them.size() == 1 else "%d players" % them.size()))
	if its.size():
		l.append("roll for %s" % (str(its[0].name) if its.size() == 1 else str(its.size())))
	var s := ", ".join(l)
	return s.left(1).to_upper() + s.substr(1)

# What's dead bursts: one roll of its dice, a save asked of each player, the creatures' rolled here.
static func burst(tu, r: Dictionary, typed := false) -> void:
	var on := _ticked(tu, r)
	if on.is_empty() or not _open(tu.net, r):
		return
	var net = tu.net
	_rolling(net, str(r.k), true)
	var tk: Dictionary = net.table_token(str(r.id))
	var h: Dictionary = r.h.merged({"from_id": str(r.id), "from": str(tk.get("name", r.get("by_name", "")))})
	var tree: SceneTree = tu.get_tree()
	var got: Dictionary = await _typed(tu, str(r.lead), h) if typed else await _roll(tu, h, str(r.id), str(h.name)) if str(h.dice) != "" else {"total": 0, "parts": [], "text": ""}
	if not is_instance_valid(net):
		return
	_rolling(net, str(r.k), false)
	if got.is_empty() or not _open(net, r):
		return
	var rec: Dictionary = h.rec if h.has("rec") else MonsterSaves.read({"name": h.name, "desc": h.desc})
	var conds: Array = rec.get("conds", [])
	var did := {"t": "", "hits": [], "toks": []}
	var said := []
	var them := on.filter(func(x): return str(x.dev) != "")
	if them.size():
		said.append("%s asked" % net._and(them.map(func(x): return str(x.name))) + (", %s" % _said(int(got.total), h) if int(got.total) > 0 else ""))
	for x in on:
		var cov := int(load("res://ui/target_pick.gd").cover_of(tree, str(r.id), str(x.id), null, true).get("n", 0)) if str(h.ab) == "dex" and r.get("zone", false) != true else 0  # (true: it bursts, and flames are no cover from that; zone: a Web or the like that lies there: no cover from its caster; Duet's list, 2026-12-31, #6)
		if str(x.dev) != "":
			var c := {"from": str(h.from), "from_id": str(r.id), "art": str(tk.get("art", "")), "what": str(h.name), "ab": str(h.ab), "dc": int(h.dc), "dmg": int(got.total), "type": str(h.type) if int(got.total) > 0 else "",
				"parts": got.parts, "half": h.half == true, "cover": cov, "hide_dc": load("res://ui/save_call.gd").hides_dc()}
			if h.get("magic", false) == true:
				c.merge({"ed": str(h.ed), "magic": true})
			if conds.size() or (rec.get("marks", []) as Array).size() or str(rec.get("say", "")) != "" or str(rec.get("move", "")) != "":  # (a mouther's Gibbering: words, no condition)
				c.merge({"fail": str(MonsterSaves.fail_words(rec)[0])})
				c.merge(MonsterSaves.wire(rec))
			var asked: Array = net.call_save([str(x.dev)], c)
			did.hits.append_array(asked)
			if h.has("held"):  # a drider's Web: free as its concentration ends
				net.conc_asked(asked, str(h.held.by), conds)
		else:
			said.append(_burst_on(net, x, h, got, rec, did, cov, str(str(r.k).hash())))
	did.t = "; ".join(said)
	_did(net, r, did)
	if h.get("react", false) == true:
		net.fight_op({"op": "reacted", "id": str(r.id)})
	_redraw(tu)

# A creature beside it: its save, then what's left of the damage through its defences, or the condition.
static func _burst_on(net, x: Dictionary, h: Dictionary, got: Dictionary, rec: Dictionary, did: Dictionary, cov: int, uid: String) -> String:
	var id := str(x.id)
	var tk: Dictionary = net.table_token(id)
	var st: Dictionary = Monsters.now(net, tk)
	var edge := SaveEdge.at(net, tk, str(h.ab), {"half": h.half == true, "type": str(h.type), "cond": rec.get("conds", []),  # (Brave, Fey Ancestry, Magic Resistance)
		"magic": h.get("magic", false) == true or RegEx.create_from_string("(?i)\\bmagic(al|ally)?\\b").search(str(h.get("desc", ""))) != null})
	var saved := SaveEdge.roll(edge, st, str(h.ab), int(h.dc), 0, 0, cov)
	SaveEdge.stagger_used(net, id, edge)
	var tot: int = saved.tot
	var made: bool = saved.made
	var share := func(n: int) -> int:
		return (0 if made else n / 2) if edge.evade else ((n / 2 if h.half else 0) if made else n)
	var parts: Array = (got.parts as Array).map(func(p): return {"n": share.call(int(p.n)), "type": str(p.type)})
	var n: int = share.call(int(got.total) - Play.parts_sum(got.parts)) + Play.parts_sum(parts)
	if n > 0:
		_token(net, id, "%s (%s)" % [str(h.name), str(h.from)], h, {"total": n, "parts": parts}, did, str(x.name))
	var took := 0
	for y in did.toks:
		if str(y[0]) == id:
			took += int(y[1])
	var on := []
	if rec.get("safe", false) == true and (made or rec.get("over", false) == true):  # (2014's hag: once it's over too, and it isn't asked while it lasts)
		net.token_put(id, {"day": HitBack.day_with(net.table_token(id), true, TurnDue.safe_key(str(h.from_id), str(h.name)))})
	if not made:
		# By 5 or more, a medusa's gaze is stone at once; else a second failure, at the end of its next turn, is.
		if int(edge.sure) == 0 and tot + 5 <= int(h.dc) and U.dg(rec, "five").size():
			rec = rec.five
		var back := {"again": "%s save, DC %d" % [str(h.ab).to_upper(), int(h.dc)]} if rec.get("again", false) == true or rec.get("next", false) == true else {}
		if rec.get("next", false) == true:
			back["then"] = U.dg(rec, "then")
		if (rec.get("conds", []) as Array).is_empty() and str(rec.get("say", "")) != "":
			on.append(str(rec.say))
		for c in rec.get("conds", []):
			if not c in load("res://ui/hit_card.gd")._immune_to(st):
				on.append(str(c).to_lower())
				net.fight_op({"op": "cond", "id": id, "n": c, "on": true, "left": int(rec.get("left", -1)), "uid": uid, "secret": TurnDue.unseen(net, id)}.merged(back).merged({"till": "its", "till_by": id} if str(rec.get("till", "")) == "its" else {}) \
					.merged({"by": "m:" + str(h.held.by), "spell": str(h.held.spell), "who": str(h.held.by)} if h.has("held") else {}))
	return "%s %s%s" % [str(x.name), "saves" if made else "fails", (", " + " and ".join((["takes %d" % took] if took > 0 else ["gets %d HP back (Absorption)" % -took] if took < 0 else []) + on)) if took != 0 or on.size() else ""]

# A line done from a monster's card (ui/dm_cast.gd _zone_row), with no turn order at hand.
class FromCard extends RefCounted:
	var mv
	var net
	var t: Dictionary
	var _due_ticks := {}
	func get_tree() -> SceneTree:
		return mv.get_tree()
	func mark_dirty() -> void:
		if is_instance_valid(mv):
			mv._show_token_bar()

static func from_card(mv, net, r: Dictionary) -> void:
	var tu := FromCard.new()
	tu.mv = mv
	tu.net = net
	tu.t = mv.t
	if r.kind == "area":
		await area(tu, r)
	else:
		await burst(tu, r)

# 2014's Cloudkill, moved on: its place is on its caster's token (core/monster_zones.gd).
static func drift(tu, r: Dictionary) -> void:
	if not _open(tu.net, r):
		return
	var keeps: Dictionary = (tu.net.table_token(str(r.id)).keeps as Dictionary).duplicate(true)
	var was: Array = keeps[r.z.n].zone.at
	keeps[r.z.n].zone["at"] = load("res://core/monster_zones.gd").drifted(tu.net, r.z)
	_zone_at(tu, str(r.id), keeps)
	tu.net.due_did(str(r.k), {"t": "moved 10 ft", "was": was})
	tu.mark_dirty()

# (Its card has the same casting in its own state: read from the token anew.)
static func _zone_at(tu, id: String, keeps: Dictionary) -> void:
	tu.net.token_put(id, {"keeps": keeps})
	for m in tu.get_tree().get_nodes_in_group("cc_maps"):
		if m.get("card_state") is Dictionary and m.card_state.has(id):
			m.card_state[id].erase("keeps")

static func heal(tu, r: Dictionary) -> void:
	if not _open(tu.net, r):
		return
	tu.net.hurt_token(str(r.id), -int(r.n), "Regeneration", "", "", true)
	tu.net.due_did(str(r.k), {"t": "%d HP back%s" % [int(r.n), ", and up again" if int(r.hp) <= 0 else ""], "toks": [[str(r.id), -int(r.n)]]})
	tu.mark_dirty()

static func slain(tu, r: Dictionary) -> void:
	if not _open(tu.net, r):
		return
	tu.net.fight_op({"op": "slain", "id": str(r.id), "on": true})
	tu.net.due_did(str(r.k), {"t": "it's dead"})
	tu.mark_dirty()

# A toad has swallowed whom it held: in the dark inside it, and the grapple's over (core/table_net.gd "harm").
static func gulp(tu, r: Dictionary, x: Dictionary) -> void:
	var net = tu.net
	if net.tapped("%s|%s" % [str(r.k), str(x.id)]):
		return
	var tk: Dictionary = net.table_token(str(r.id))
	var uid: String = net.new_id()
	for c in ["Blinded", "Restrained"]:
		net.fight_op({"op": "cond", "id": str(x.id), "n": c, "on": true, "left": -1, "uid": uid, "who": str(r.id)})
	net.harm_put(str(x.id), r.h, uid, tk)
	tu.mark_dirty()

# A save it makes again (core/turn_due.gd _nap, _again): made, it's over; failed, 2024's Sleep makes it Unconscious, a
# gaze turns it to stone, and the rest only go on.
static func nap(tu, r: Dictionary) -> void:
	if not _open(tu.net, r):
		return
	var net = tu.net
	_rolling(net, str(r.k), true)
	var tk: Dictionary = net.table_token(str(r.id))
	var edge := SaveEdge.at(net, tk, str(r.ab), {"magic": true, "spell": "Sleep", "year": "2024", "cond": ["Unconscious"], "heavy": r.heavy} if not r.has("l") \
		else {"magic": r.of.magic, "year": r.of.ed, "cond": (r.l as Array).map(func(h): return h.n), "heavy": r.heavy, "hurt": r.get("hurt", false)})
	load("res://ui/hit_card.gd")._monster_d20(tu.get_tree(), tk, "%s save" % str(r.ab).to_upper(), func(d: int, d2 := 0): _napped(tu, net, r, edge, d, d2), int(edge.mode) != 0)

static func _napped(tu, net, r: Dictionary, edge: Dictionary, d: int, d2: int) -> void:
	if not is_instance_valid(net):
		return
	_rolling(net, str(r.k), false)
	if not _open(net, r):
		return
	SaveEdge.stagger_used(net, str(r.id), edge)
	var st: Dictionary = Monsters.of(net.table_token(str(r.id)))
	var saved := SaveEdge.roll(edge, st, str(r.ab), int(r.dc), d, d2)
	_nap_end(net, r, saved.made, "%s save %s" % [str(r.ab).to_upper(), str(saved.tot) if int(edge.sure) == 0 else str(edge.why)])
	_redraw(tu)

# A player's: their phone asks them, with what the spell gives it (core/table_net.gd _hit_in), and does what comes of it.
static func ask_save(tu, r: Dictionary) -> void:
	if not _open(tu.net, r):
		return
	var net = tu.net
	var c: Dictionary = r.rec
	var by := str(c.get("from_id", ""))
	var h := {"from": str(c.get("from", "")), "from_id": by, "art": str(c.get("art", "")), "what": str(c.get("attack", "")), "ab": str(c.ab), "dc": int(c.dc), "half": false,
		"hide_dc": c.get("hide", false) == true, "again_of": str(c.uid), "for": str(r.for)}
	if str(r.adv) != "":
		h["adv"] = str(r.adv)
	net.due_did(str(r.k), {"t": "%s is asked for a %s save" % [str(r.who), str(c.ab).to_upper()], "hits": net.call_save([str(r.dev)], h)})
	_redraw(tu)

# What comes of it. more: kept with its line (a Legendary Resistance used).
static func _nap_end(net, r: Dictionary, made: bool, said: String, more := {}) -> void:
	var e := Fight.entry(net.fight, str(r.id))
	var no: Array = load("res://ui/hit_card.gd")._immune_to(Monsters.of(net.table_token(str(r.id))))
	var c3 := Fight.three(str(r.l[0].get("again", ""))) if U.ag(r, "l").size() else {}  # Flesh to Stone, Contagion
	if made and int(c3.get("made", 2)) >= 2 and (not r.has("l") or (r.l as Array).any(func(h): return str(h.n) in Play.INCAPACITATING)):
		net.mconc_over(str(r.id), true)
	if r.has("l"):
		var l: Array = (r.l as Array).duplicate()
		var then: Array = [] if made else U.ag(r.then, "conds").filter(func(c): return not str(c) in no)
		if c3.size():
			var n1 := int(c3.made) + int(made)
			var n0 := int(c3.failed) + int(not made)
			if maxi(n1, n0) < 3 or (n0 >= 3 and then.is_empty()):  # one more of them; or the third failure, and it stays for good
				for h in l:
					net.fight_op(_held_op(r, h.merged({"again": Fight.three_said(str(c3.save), n1, n0) if n0 < 3 else "", "then": h.get("then", {}) if n0 < 3 else {}}, true)).merged({"quiet": true}))
				net.due_did(str(r.k), {"t": "%s: %s" % [said, "%d made, %d failed so far" % [n1, n0] if n0 < 3 else "three failed, %s stays" % TurnDue.names_of(l)],
					"nap": {"up": false, "made": made, "l": l, "now": [], "lead": str(r.lead)}.merged(more)})
				return
		if made or then.size():
			# What its concentration holds beside them goes too (2024's Hideous Laughter: Prone, with no save of its own).
			for c in e.get("conds", []).filter(func(x): return not str(x.n) in U.ag(r, "gone")):
				for h in Fight.holds_of(e, str(c.n)):
					if h.has("by") and l.any(func(x): return str(x.get("uid", "-")) == str(h.get("uid", "")) and x.get("by") == h.by) and not l.any(func(x): return x.n == str(c.n) and str(x.get("uid", "")) == str(h.get("uid", ""))):
						l.append(h.merged({"n": str(c.n), "sec": c.get("sec", false) == true, "seen": c.get("seen", false) == true}))
			for h in l:
				net.fight_op({"op": "cond", "id": str(r.id), "n": str(h.n), "on": false, "uid": str(h.get("uid", ""))})
		for c in then:
			net.fight_op(_held_op(r, l[0].merged({"n": str(c), "left": int(r.then.get("left", -1)), "since": net._turn_key(), "wake": r.then.get("wake", false), "again": r.said if r.then.get("again", false) == true else "", "then": {}}, true)))
		net.due_did(str(r.k), {"t": "%s: %s" % [said, "it's over" if made else TurnDue._list(then) if then.size() else "still " + TurnDue.names_of(l)],
			"nap": {"up": made, "l": l, "now": then, "lead": str(r.lead)}.merged(more)})
		return
	var c: Dictionary = r.c
	var dull: bool = "Unconscious" in no
	var op := {"op": "cond", "id": str(r.id), "uid": str(c.get("uid", "")), "secret": c.get("sec", false) == true, "seen": c.get("seen", false) == true}
	net.fight_op(op.merged({"n": "Incapacitated", "on": false} if made or dull else {"n": "Unconscious", "on": true, "left": -1}))  # (the host has it as the spell's: core/fight.gd sleeps_on)
	net.due_did(str(r.k), {"t": "%s: %s" % [said, "it's over" if made else ("it can't be Unconscious: over" if dull else "Unconscious")],
		"nap": {"up": made or dull, "uid": str(c.get("uid", "")), "by": U.dg(c, "by"), "src": U.dg(c, "src"), "again": str(c.get("again", "")), "sec": c.get("sec", false) == true, "seen": c.get("seen", false) == true}.merged(more)})

# That save made on the damage's own card (ui/hit_card.gd, 2014's Phantasmal Killer): the same one, so the DM's call there
# is this line's too.
static func nap_card(net, r: Dictionary, made: bool) -> void:
	var did := U.dg(net.dids(), str(r.k))
	var n := U.dg(did, "nap")
	if did.size() and (n.get("up", false) == true) == made:
		return
	if did.size():
		_nap_back(net, r.merged({"did": did}, true))
		r = r.merged({"l": U.ag(n, "l")}, true)
	_nap_end(net, r, made, "%s save, with its damage" % str(r.ab).to_upper())

# A condition on it as one of its records (core/fight.gd hold, with n, sec, seen) has it.
static func _held_op(r: Dictionary, h: Dictionary) -> Dictionary:
	var by := U.dg(h, "by")
	return {"op": "cond", "id": str(r.id), "n": str(h.n), "on": true, "left": int(h.get("left", -1)), "uid": str(h.get("uid", "")), "again": str(h.get("again", "")), "since": str(h.get("since", "")), "then": U.dg(h, "then"),
		"wake": h.get("wake", false) == true, "only": h.get("only", false) == true, "of": U.dg(h, "of"), "who": str(U.dg(h, "src").get("id", "")), "by": str(by.get("dev", "")), "spell": str(by.get("spell", "")), "secret": h.get("sec", false) == true, "seen": h.get("seen", false) == true}

# How many Legendary Resistances it has left for a save it failed again: "it can choose to succeed instead". None once
# the spell is off it.
static func _nap_lr(net, r: Dictionary) -> int:
	var tk: Dictionary = net.table_token(str(r.id))
	var n: Dictionary = U.dg(r.get("did", {}), "nap")
	var uids: Array = ([n] if n.has("uid") and not r.has("l") else U.ag(n, "l")).map(func(h): return str(h.get("uid", "")))
	var e := Fight.entry(net.fight, str(r.id))
	if not e.get("conds", []).any(func(c): return Fight.holds_of(e, str(c.n)).any(func(h): return str(h.get("uid", "")) in uids)):
		return 0
	var left: Array = Monsters.lr_left(Monsters.of(tk), int(tk.get("lr", 0)), tk.get("lair", false) == true) if n.size() and n.get("up", false) != true and n.get("made", false) != true else []
	return int(left[0]) if left.size() else 0

static func nap_lr(tu, r: Dictionary) -> void:
	var net = tu.net
	if not net.dids().has(str(r.k)) or _nap_lr(net, r) <= 0:
		return  # a second tap
	var n := _nap_back(net, r)
	net.token_put(str(r.id), {"lr": int(net.table_token(str(r.id)).get("lr", 0)) + 1})
	var x := r
	if not r.has("l"):
		x = r.merged({"c": U.dg(r.did, "nap")}, true)
	elif U.ag(n, "l").size():
		x = r.merged({"l": n.l, "gone": U.ag(n, "now")}, true)  # (a guest's screen has what the failure put on till the host answers)
	_nap_end(net, x, true, "Legendary Resistance", {"lr": true})
	_redraw(tu)

# Its Undo: as it was before the save. (Not when its caster has stopped concentrating since.)
# Nor when the DM has called the first save made or the hit a miss, or undone it, on its card. What it went by: that
# save's record, or _less's.
static func _nap_back(net, r: Dictionary) -> Dictionary:
	var n: Dictionary = _less(net, r, U.dg(r.did, "nap"))
	var up: bool = n.get("up", false) == true
	if n.get("lr", false) == true:
		net.token_put(str(r.id), {"lr": maxi(0, int(net.table_token(str(r.id)).get("lr", 0)) - 1)})
	net.mconc_over(str(r.id), false)
	var over := func(uid: String) -> bool: return TurnDue.hit_off(net, uid)
	var held := func(h: Dictionary) -> bool:
		var by := U.dg(h, "by")
		return net._still_on({"fight": str(net.fight.get("id", "")), "round": int(net.fight.get("round", 0)), "conds": [{"left": int(h.get("left", -1)), "by": str(by.get("dev", "")), "spell": str(by.get("spell", ""))}]}).size() > 0
	if r.has("l"):
		var l := U.ag(n, "l")
		for c in U.ag(n, "now"):
			net.fight_op({"op": "cond", "id": str(r.id), "n": str(c), "on": false, "uid": str(l[0].get("uid", "")) if l.size() else "", "undo": true})
		# Three of a kind: only the count goes back, on what's on it still.
		var count: bool = not up and U.ag(n, "now").is_empty() and l.size() > 0 and Fight.three(str(l[0].get("again", ""))).size() > 0
		for h in l if up or count or U.ag(n, "now").size() else []:
			if not over.call(str(h.get("uid", ""))) and held.call(h) and (not count or Fight.holds_of(Fight.entry(net.fight, str(r.id)), str(h.n)).any(func(x): return str(x.get("uid", "")) == str(h.get("uid", "")))):
				net.fight_op(_held_op(r, h).merged({"quiet": count}))
		return n
	if up and over.call(str(n.get("uid", ""))):
		return n
	if not up:
		if not Fight._cond_of(Fight.entry(net.fight, str(r.id)), "Unconscious").is_empty():  # (damage may have woken it since)
			net.fight_op({"op": "cond", "id": str(r.id), "n": "Unconscious", "on": false, "uid": str(n.get("uid", "")), "undo": true})
		return n
	if held.call(n):
		net.fight_op(_held_op(r, n.merged({"n": "Incapacitated", "left": -1, "wake": true, "since": ""}, true)))
	return n

# Three of a kind, undone after later saves (‹ Back over their turns): only its own comes off the count. n: its record;
# back with the count so, and when a later save ended it (the third), as that one's. n itself for any other save.
static func _less(net, r: Dictionary, n: Dictionary) -> Dictionary:
	var l := U.ag(n, "l")
	var c3 := Fight.three(str(l[0].get("again", ""))) if l.size() else {}
	if c3.is_empty() or net._did_here.has(str(r.k)):  # (a guest's screen: the host hasn't counted it yet)
		return n
	var uid := str(l[0].get("uid", ""))
	var out := {}
	for h in Fight.holds_of(Fight.entry(net.fight, str(r.id)), str(l[0].n)).filter(func(x): return str(x.get("uid", "")) == uid):
		c3 = Fight.three(str(h.get("again", "")))
		if c3.size():
			out = n.merged({"now": [], "up": false}, true)
	var made := func(x: Dictionary) -> bool: return x.get("up", false) == true or x.get("made", false) == true
	var dids: Dictionary = net.dids()
	for k in dids.keys().filter(func(x): return str(x).contains("|nap|%s|" % str(r.id))) if out.is_empty() else []:
		var x := U.dg(dids[k], "nap")
		var y := Fight.three(str(x.l[0].get("again", ""))) if U.ag(x, "l").size() and str(x.l[0].get("uid", "")) == uid else {}
		if y.size() and int(y["made" if made.call(x) else "failed"]) == 2:
			out = x
			c3 = y.merged({"made": int(y.made) + int(made.call(x)), "failed": int(y.failed) + int(not made.call(x))}, true)
	if out.is_empty():
		return n
	var said := Fight.three_said(str(c3.save), int(c3.made) - int(made.call(n)), int(c3.failed) - int(not made.call(n)))
	return out.merged({"l": (out.l as Array).map(func(h): return h.merged({"again": said, "then": U.dg(l[0], "then")}, true))}, true)

# Each creature's hit points back, and what their loss set off: a troll heals again, a boar has its Relentless again, "is
# down" and the hit undone.
static func toks_back(net, did: Dictionary, key: String) -> void:
	var fx := {}
	for id in did.get("tough", []):
		net.token_put(str(id), {"day": HitBack.day_with(net.table_token(str(id)), false)})
	for x in did.get("fx", []):
		fx[str(x[0])] = str(x[1])
	for x in did.get("toks", []):
		var id := str(x[0])
		var n := int(x[1])
		var u := str(fx.get(id, ""))
		if n == 0 and u != "":  # (a boar at 1 hit point that stayed up: hurt, for all that)
			net._asleep_again(id, 0, u)
		net.hurt_token(id, -n, "Undo", "", "due:" + key if n < 0 else u)
		if u == "" or n < 0:
			continue
		net.log_put({"id": u, "undone": true})
		var e := Fight.entry(net.fight, id)
		for c in [TurnDue.NO_REGEN, net.AVERSE]:
			if Fight.holds_of(e, c).any(func(h): return str(h.get("uid", "")) == u):
				net.fight_op({"op": "cond", "id": id, "n": c, "on": false, "left": -1, "secret": true, "uid": u})

# The DM's Undo of a line that's done.
static func undo(tu, r: Dictionary) -> void:
	var net = tu.net
	if not net.dids().has(str(r.k)):
		return  # a second tap
	if r.kind == "regen":
		net.fight_op({"op": "slain", "id": str(r.id), "on": false})
	if r.kind == "drift" and r.did.get("was") is Array and U.dg(net.table_token(str(r.id)), "keeps").has(str(r.z.n)):
		var keeps: Dictionary = (net.table_token(str(r.id)).keeps as Dictionary).duplicate(true)
		keeps[r.z.n].zone["at"] = r.did.was
		_zone_at(tu, str(r.id), keeps)
	if r.kind == "nap":
		_nap_back(net, r)
	for id in r.did.get("hits", []):
		if net.log_entry(str(id)).get("undone", false) != true:
			net.fix_hit(str(id), -1, "Undo")
	toks_back(net, r.did, str(str(r.k).hash()))
	if int(r.did.get("drunk", 0)) > 0:
		_drunk(net, r, maxi(0, int(r.h.get("drunk", 0)) - int(r.did.drunk)))
	if r.kind == "area":
		for e in net.fight.get("list", []):
			if TurnHarm.from_hit(e, str(str(r.k).hash())):
				net.harm_off(str(e.id), "", str(str(r.k).hash()))
	if r.kind in ["burst", "ask"]:
		_unburst(net, str(r.k))
	if r.kind == "ask" and not r.has("zone"):
		var id := str(r.list[0].id)
		if str(r.list[0].dev) == "":
			net.token_put(id, {"day": HitBack.day_with(net.table_token(id), false, TurnDue.safe_key(str(r.id), str(r.h.name)))})
		if r.h.react:
			net.fight_op({"op": "reacted", "id": str(r.id), "on": false})
	_oil_back(net, r.did)
	net.due_did(str(r.k), {"t": TurnDue.HURT} if r.kind == "nap" and r.at == "now" else {})
	tu.mark_dirty()

static func _oil_back(net, did: Dictionary) -> void:
	for x in did.get("oil", []):
		net.fight_op({"op": "mastery", "id": str(x[0]), "p": "Oil", "by": str(x[1]), "name": str(x[2]), "uid": str(x[3]), "ends": int(x[4]), "on": true})

# What a burst put on those beside it (Blinded) comes off.
static func _unburst(net, k: String) -> void:
	var uid := str(k.hash())
	for e in net.fight.get("list", []):
		for c in MonsterSaves.CONDS:
			if Fight.holds_of(e, c).any(func(q): return str(q.get("uid", "")) == uid):
				net.fight_op({"op": "cond", "id": str(e.id), "n": c, "on": false, "left": -1, "uid": uid, "undo": true})

# The DM's device: the hit that dropped this one was called a miss, or undone, or only knocked it out (core/table_net.gd
# hurt_token, ui/hit_card.gd knocked_put). What its burst did goes back too, and it bursts again if it drops again.
static func burst_back(net, id: String) -> void:
	var k := "burst|" + id
	var did: Dictionary = net.dids().get(k, {})
	if did.is_empty() or did.get("up", false) == true:
		return
	net.due_did(k, {})  # first: a creature the burst dropped may have burst too
	for h in did.get("hits", []):
		if net.log_entry(str(h)).get("undone", false) != true:
			net.fix_hit(str(h), -1, "Undo")
	toks_back(net, did, str(k.hash()))
	_unburst(net, k)
	_oil_back(net, did)

# Put out, or pulled off: the action, and what the year's rules ask with it.
static func out_now(tu, r: Dictionary, mon: bool) -> void:
	var net = tu.net
	var how := str(r.h.get("out", ""))
	var tie := str(r.h.tie)
	var id: String = str(r.get("id", "")) if mon else str(net.my_entry().get("id", ""))
	var what := "Pull it off" if tie == "Attached" else "Put out the fire"
	var uid := str(r.h.get("uid", "")) if tie == "Attached" else ""  # an action pulls one stirge off, not all of them
	if mon:
		if how == "dex10":
			# (Its conditions count, as in any check of its: Exhaustion, Poisoned.)
			var c: Dictionary = load("res://core/checks.gd").roll_monster(net.table_token(id), {"ability": "dex"}, 10, -1, Fight.entry(net.fight, id).get("conds", []))
			if not c.ok:
				net.say("turn", "DEX check %d: it's still burning." % int(c.total), 4.0)
				net.due_did(str(r.k) + "|out", {"t": "tried"})
				return
		if how == "prone":
			net.fight_op({"op": "cond", "id": id, "n": "Prone", "on": true, "left": -1})
		net.harm_off(id, tie, uid)
		tu.mark_dirty()
		return
	if tu._blocked("action"):
		return
	var free := true
	if how == "dex10":
		var sh = tu._sheet()
		if sh == null:
			return
		var roll: Array = await sh._d20("check", "dex", int(load("res://core/engine.gd").compute(tu.ch).abilities.dex.mod), "Dexterity: put out the fire")
		if roll.is_empty() or not is_instance_valid(sh) or not is_instance_valid(tu):
			return  # tapped away: nothing used
		net.turn["rolls"] = int(net.turn.get("rolls", 0)) + 1
		free = int(roll[1]) >= 10
		sh._toast("Put out the fire (DC 10)", roll[3] + [[roll[0], sh.t.text]], [[str(roll[1]), sh.t.success if free else sh.t.danger]])
	net.turn_use("action", what)
	if free:
		net.harm_off(id, tie, uid)
		if how == "prone" and not Play.has_condition(tu.ch, "Prone"):
			Play.set_condition(tu.ch, "Prone", true)
			net._saved()
			net._tell_sheets(0)
	net.log_put({"k": "fight", "text": "%s %s." % [net.char_name(tu.ch), ("puts out the fire" if tie == "Burning" else "pulls it off") if free else "tries to put out the fire, and is still burning"], "at": Time.get_unix_time_from_system()})
	net.turn_changed.emit()
	tu.mark_dirty()
