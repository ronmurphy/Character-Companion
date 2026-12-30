# A monster's power that is only a save (a dragon's Frightful Presence, a medusa's gaze) on its card and in its turn:
# who it reaches is ticked, "Ask 3 players", then each answer (the user's pick A, 2026-12-25: mockups/shots/app/
# srd-7-14-options-monster-saves.jpg, "A power that's only a save"). ui/dm_card.gd _roll makes its send: {only_save,
# rec: the save (core/monster_saves.gd read), where: who it reaches (its where), picks: {device: ticked by the DM}}.
extends RefCounted

const K := preload("res://ui/kit.gd")
const MonsterSaves := preload("res://core/monster_saves.gd")
const Area := preload("res://core/area.gd")
const Cover := preload("res://core/cover.gd")
const Walls := preload("res://core/walls.gd")
const MP := preload("res://core/map_photo.gd")
const TargetPick := preload("res://ui/target_pick.gd")
const Play := preload("res://core/play.gd")
const Rules := preload("res://core/engine.gd")
const RollPad := preload("res://ui/roll_pad.gd")
const Monsters := preload("res://core/monsters.gd")
const Reminders := preload("res://core/reminders.gd")
const Fight := preload("res://core/fight.gd")
const U := preload("res://core/util.gd")

static func _card():
	return load("res://ui/dm_card.gd")

# A Swallow, a Pummel: the token it's grappling, the one it's going for if it holds more ("" none, by the app).
static func prey_of(net, tk: Dictionary) -> String:
	if net == null or not net.in_fight():
		return ""
	var grip: Array = Reminders.holds(net, Fight.entry(net.fight, str(tk.get("id", "")))).map(func(h): return str(h.id))
	return str(tk.target) if str(tk.get("target", "")) in grip else str((grip + [""])[0])

# Every player, those it reaches first: [{dev, name, id (their token), on: ticked by the words and the map, why: what
# to say beside the name ("135 ft", "behind a wall", "an elf"), far}].
static func who(mv, tk: Dictionary, send: Dictionary, net) -> Array:
	var w: Dictionary = send.get("where", {})
	var kind := str(w.get("kind", ""))
	var feet := int(w.get("feet", -1))
	var sq: int = maxi(1, MP.feet(mv.current()))
	var walls: Array = Walls.sight_walls(mv.current(), "aim")
	var there := {}
	for r in _card().targets_for(mv, tk):
		there[str(r.tk.get("id", ""))] = r
	var aim: Dictionary = there.get(str(tk.get("target", "")), {})
	var prey := prey_of(net, tk) if w.get("held", false) == true else ""
	var inside := {}
	if kind in ["cone", "line"] and not aim.is_empty() and not aim.out:
		inside = _in_front(mv, tk, aim.tk, w, sq, walls)
	var out := []
	for pl in net.players():
		if pl.get("dm", false):
			continue
		var dev := str(pl.get("id", ""))
		var id: String = _card()._token_of(mv, dev)
		var r: Dictionary = there.get(id, {}) if id != "" else {}
		var x := {"dev": dev, "name": str(pl.get("name", "")), "id": id, "on": false, "why": "", "far": 9999}
		out.append(x)
		if r.is_empty() or r.out:
			x.why = "not in this fight" if id != "" and r.is_empty() else "not on the map"
			continue
		x.far = int(r.far) * sq
		var aimed: bool = not aim.is_empty() and str(aim.tk.get("id", "")) == id
		match kind:
			"near":
				x.on = x.far <= feet
			"cone", "line":
				x.on = inside.has(id)
			"burst":
				x.on = aimed or (not aim.is_empty() and not aim.out and _card().gap(aim.tk, r.tk, mv) * sq <= feet)
			_:  # one creature, or words that don't say: who it's going for
				x.on = (aimed and (feet < 0 or x.far <= feet)) if prey == "" else id == prey
				if prey != "" and not x.on:
					x.why = "not in its grip"
		if not x.on and kind != "burst" and feet >= 0 and x.far > feet:
			x.why = "%d ft" % x.far
		var spared := MonsterSaves.spared(send.get("rec", {}), net.sheet_for(dev))
		if kind != "burst" and TargetPick.walled(walls, tk, r.tk, true):
			x.on = false
			x.why = "behind a wall"
		elif spared != "":
			x.on = false
			x.why = spared
		elif safe_from(net, tk, send, dev):
			x.on = false
			x.why = "safe from it"
		elif x.on:
			var cov := int(_card().save_cover(mv, tk, {}, send, id).n)
			if cov > 0:
				x.why = str(Cover.SHORT[cov])
	out.sort_custom(func(a, b): return a.far < b.far if a.far != b.far else a.name < b.name)
	return out

# Who's in its cone or line, pointed at the one it's going for: {token id: true}.
static func _in_front(mv, tk: Dictionary, at: Dictionary, w: Dictionary, sq: int, walls: Array) -> Dictionary:
	var half: float = mv._span(tk) * 0.5
	var mid := Vector2(float(tk.c), float(tk.r)) + Vector2.ONE * half
	var to: Vector2 = Vector2(float(at.c), float(at.r)) + Vector2.ONE * mv._span(at) * 0.5
	var dir: Vector2 = (to - mid).normalized() if to.distance_to(mid) > 0.01 else Vector2.RIGHT
	var a := {"shape": str(w.kind), "size": int(w.feet), "width": int(w.get("width", 5)), "at": mid + dir * half, "dir": dir}
	var toks: Array = mv._tokens()
	var got := {}
	for i in Area.in_area(toks, Area.walled(a, walls, sq, mid, true), sq, func(x): return mv._span(x), mv._token_index(str(tk.get("id", "")))):
		got[str(toks[i].get("id", ""))] = true
	return got

# "A creature that saves is immune to the dragon's Frightful Presence for the next 24 hours" (both years): from the
# history, so a card closed or a fight over doesn't forget. The clock is the real one; a tap asks them anyway.
static func safe_from(net, tk: Dictionary, send: Dictionary, dev: String) -> bool:
	if send.get("rec", {}).get("safe", false) != true:
		return false
	var now := Time.get_unix_time_from_system()
	# "… or the effect ends for it" (2014): one who failed, and has it no more.
	var rec: Dictionary = send.rec
	var on: Array = Play.conditions(net.sheet_for(dev)) + net.fight.get("list", []).filter(func(x): return str(x.get("dev", "")) == dev).reduce(func(l, x): return l + x.get("conds", []).map(func(c): return str(c.n)), [])
	var over: bool = rec.get("over", false) == true and not (rec.get("conds", []) as Array).any(func(c): return c in on)
	for e in net.combat_log:
		if str(e.get("k", "")) == "hit" and (e.get("saved", false) == true or (over and e.get("saved", true) == false)) and e.get("undone", false) != true and str(e.get("to_dev", "")) == dev \
				and (str(e.get("from_id", "")) == str(tk.get("id", "")) or _kin(net, e, tk, str(send.attack))) and str(e.get("attack", "")) == str(send.attack) and now - float(e.get("at", 0)) < 86400.0:
			return true
	return false

# Saved against another one's that says "of all mummies" (2014): safe from this mummy's too.
static func _kin(net, e: Dictionary, tk: Dictionary, attack: String) -> bool:
	if str(e.get("attack", "")) != attack:
		return false
	var by: Dictionary = net.table_token(str(e.get("from_id", "")))
	var st: Dictionary = Monsters.of(by if not by.is_empty() else {"art": str(e.get("art", "")), "ed": str(tk.get("ed", ""))})
	for a in U.ag(st, "actions").filter(func(x): return str(x.get("name", "")) == attack):
		return str(Monsters.of(tk).get("name", "")).to_lower() in U.ag(MonsterSaves.read(a), "safe_all")
	return false

static func ticked(send: Dictionary, x: Dictionary) -> bool:
	var picks: Dictionary = send.get("picks", {})
	if str(send.get("where", {}).get("kind", "")) == "one" and picks.size():
		return picks.get(x.dev, false) == true  # only one: the DM's tap moves it
	return picks.get(x.dev, x.on) == true

# "Who, within 120 ft", "Who, in a 60 ft cone at Holt".
static func head_words(send: Dictionary, aimed: String) -> String:
	var w: Dictionary = send.get("where", {})
	match str(w.get("kind", "")):
		"near":
			return "Who, within %d ft (tap to change)" % int(w.feet) if int(w.feet) > 0 else "Who, in its space (tap to change)"
		"cone", "line":
			return ("Who, in its %d ft %s at %s (tap to change)" % [int(w.feet), str(w.kind), aimed]) if aimed != "" else "Tap who's in its %d ft %s" % [int(w.feet), str(w.kind)]
		"burst":
			return ("Who, within %d ft of %s (tap to change)" % [int(w.feet), aimed]) if aimed != "" else "Tap who's within %d ft of where it lands" % int(w.feet)
		"pick":
			return "Who, within %d ft: tap each one" % int(w.feet)
		"one":
			return "Who: one creature" + (" within %d ft" % int(w.feet) if int(w.get("feet", -1)) >= 0 else "")
	return "Who (tap to change)"

static func panel(mv, tk: Dictionary, state: Dictionary, net) -> Control:
	if state.has("asked"):
		return answers(mv, tk, state, net)
	var t: Dictionary = mv.t
	var send: Dictionary = state.send
	var rows := who(mv, tk, send, net)
	var col := K.VB(6)
	col.name = "PowerAsk"
	if rows.is_empty():
		col.add_child(K.L("No players at the table to ask.", t.fb, 12, t.text2))
		return col
	col.add_child(K.L(head_words(send, str(state.get("target", ""))), t.fb, 12, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	var flow := _flow()
	var asked := []
	for x in rows:
		var on := ticked(send, x)
		if on:
			asked.append(x)
		var chip: Control = mv._chip(K.L(x.name + (" · " + x.why if x.why != "" else ""), t.fb, 13, t.bg.fill2 if on else (t.text2 if x.why != "" else t.text)), func():
			if not send.has("picks") or str(send.get("where", {}).get("kind", "")) == "one":
				send["picks"] = {}
			send.picks[x.dev] = not on
			mv._show_token_bar(), on)
		chip.name = "Who_" + str(x.dev).validate_node_name()
		chip.set_meta("on", on)
		flow.add_child(chip)
	col.add_child(flow)
	if asked.is_empty():
		col.add_child(K.L("Nobody's ticked: tap who has to save.", t.fb, 12, t.accent, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
		return col
	var go: Control = mv._chip(K.L("Ask %s ›" % (asked[0].name if asked.size() == 1 else "%d players" % asked.size()), t.fb, 13, t.bg.fill2), func():
		for x in asked:
			ask(mv, tk, state, net, x)
		mv._show_token_bar(), true)
	go.name = "AskPlayers"
	go.tooltip_text = "Their phones ask them to roll the save"
	col.add_child(K.HB(0, [go, K.expand(K.gap(0))]))
	return col

static func _flow() -> HFlowContainer:
	return K.flow()

# One player asked: their phone's card says what a failure does and puts it on (core/table_net.gd take_hit).
static func ask(mv, tk: Dictionary, state: Dictionary, net, x: Dictionary) -> void:
	var send: Dictionary = state.send
	var rec := MonsterSaves.fit(send.rec, net.sheet_for(str(x.dev)))
	var cov := int(_card().save_cover(mv, tk, state, send, str(x.id)).n)
	var ab := MonsterSaves.ab_for(rec, net.sheet_for(str(x.dev)))
	var by := str(tk.get("id", ""))
	if rec.has("spell") and not state.has("asked"):  # 2024's stone golem casts Slow: cast anew, whoever the last one held is free
		net.conc_put(by, "")
		net._mconc_off.erase(by)
		net.conc_put(by, str(rec.spell))
	var ids: Array = net.call_save([x.dev], {"from": str(tk.get("name", "")), "from_id": str(tk.get("id", "")), "art": str(tk.get("art", "")),
		"what": str(send.attack), "ab": ab, "dc": int(rec.dc), "dmg": 0, "type": "", "half": false, "cover": cov,
		"hide_dc": load("res://ui/save_call.gd").hides_dc(), "from_card": true, "fail": str(MonsterSaves.fail_words(rec)[0])}.merged(MonsterSaves.wire(rec)).merged(load("res://ui/dm_cast.gd").also(net, send)))
	load("res://ui/dm_cast.gd").held(net, send, ids, by)
	if rec.has("spell"):
		net.conc_asked(ids, by, rec.get("marks", []))
	if not state.has("asked"):
		state["asked"] = []
	state.asked.append({"id": str(ids[0]) if ids.size() else "", "dev": str(x.dev), "to": str(x.name), "cover": cov, "ab": ab})

# What an answer says on its pill: ["Saved", made], ["Frightened", failed].
static func answer(e: Dictionary, rec: Dictionary) -> String:
	if e.get("saved", false) == true:
		return "Saved"
	var note := str(e.get("note", ""))
	var on := []
	for c in MonsterSaves.CONDS + rec.get("marks", []):
		if note.contains("(now %s" % c.to_lower()) or (c in rec.get("conds", []) + rec.get("marks", []) and not note.contains("immune to %s" % c.to_lower())):
			on.append(c)
	if on.size():
		return " and ".join(on)
	return "Immune" if note.contains("(immune to ") else "Failed"

static func answers(mv, tk: Dictionary, state: Dictionary, net) -> Control:
	var t: Dictionary = mv.t
	var send: Dictionary = state.send
	var rec: Dictionary = send.rec
	var ab := str(rec.ab).to_upper()
	var col := K.VB(6)
	col.name = "PowerAnswers"
	var had := {}
	var saved := false
	for x in state.asked:
		var id := str(x.id)
		var e: Dictionary = net.log_entry(id)
		var undone: bool = e.get("undone", false) == true
		if undone:
			had.erase(str(x.dev))  # skipped, or undone: "Also ask" has them again
		else:
			had[str(x.dev)] = true
		var done: bool = e.has("taken") and not undone
		var under := "still rolling…"
		if undone:
			under = "skipped" if e.get("skipped", false) == true else "undone"
		elif done:
			var said := str(e.get("note", "")).split(";")[0]
			var n := RegEx.create_from_string("= (\\d+)").search(said)
			under = ("rolled %s" % n.get_string(1)) if n != null else (said.substr(said.find(":") + 2) if said.find(":") >= 0 else said)
		elif x.has("typed"):
			under = "%d sent to their phone…" % int(x.typed)
		var flow := _flow()
		flow.alignment = FlowContainer.ALIGNMENT_END
		if done:
			var made: bool = e.get("saved", false) == true
			saved = saved or made
			var c: Color = t.success if made else t.danger
			var pill := K.P({"fill": Color(c, 0.15), "radius": 10, "border": c, "bw": 1.0}, K.L(answer(e, rec), t.fb, 13, c), [10, 4, 10, 4])
			pill.name = "Answer_" + str(x.dev).validate_node_name()
			flow.add_child(pill)
			flow.add_child(mv._chip(K.L("Undo", t.fb, 12, t.text), func():
				net.fix_hit(id, -1, "Undo")
				mv._show_token_bar()))
		elif not undone and not x.has("typed"):
			for b in _waiting(mv, net, x, rec):
				flow.add_child(b)
		var nm := K.VB(0, [K.L(str(x.to), t.fb, 14, t.text2 if undone else t.text), K.L(under, t.fb, 11, t.text2)])
		nm.custom_minimum_size.x = 84 * K.S
		flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		col.add_child(K.HB(6, [nm, flow]))
	var foot := []
	if saved and rec.get("safe", false) == true:
		foot.append("Saved: safe from it for 24 hours.")
	if rec.get("next", false) == true:
		foot.append("On a fail, their phone asks again as their next turn ends.")
	elif rec.get("again", false) == true:
		foot.append("On a fail, their phone asks again as each of their turns ends.")
	if foot.size():
		col.add_child(K.L(" ".join(foot), t.fb, 12, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	var others := who(mv, tk, send, net).filter(func(x): return not had.has(x.dev))
	if others.size() and str(send.get("where", {}).get("kind", "")) != "one":
		var also := _flow()
		also.add_child(K.center_v(K.L("Also ask:", t.fb, 12, t.text2)))
		for x in others:
			var chip: Control = mv._chip(K.L(x.name + (" · " + x.why if x.why != "" else ""), t.fb, 13, t.accent), func():
				ask(mv, tk, state, net, x)
				mv._show_token_bar())
			chip.name = "AlsoAsk_" + str(x.dev).validate_node_name()
			if x.why != "" and not x.on:
				chip.modulate.a = 0.5
			also.add_child(chip)
		col.add_child(also)
	return col

# While they roll: the DM's own ways, as a hit's save has them (ui/dm_card.gd _goes_row).
static func _waiting(mv, net, x: Dictionary, rec: Dictionary) -> Array:
	var t: Dictionary = mv.t
	var id := str(x.id)
	var dev := str(x.dev)
	var put_n := func(n: int):
		if n > 0 and not net.log_entry(id).has("taken"):
			x["typed"] = n
			net.send_save_num(dev, id, n)
			mv._show_token_bar()
	var here: Control = mv._chip(K.L("Roll here", t.fb, 12, t.text), func(): put_n.call(randi_range(1, 20)))
	here.name = "RollHere"
	here.tooltip_text = "The app rolls the d20 for them, with their own bonus"
	var ty: Control = mv._chip(K.L("Type it", t.fb, 12, t.text), func():
		var sh: Dictionary = net.sheet_for(dev)
		var b := (int(Rules.compute(sh).get("saves", {}).get(str(x.ab), {}).get("total", 0)) if not sh.is_empty() else 0) + int(x.get("cover", 0))
		var luck: String = Play.lucky(sh) if not sh.is_empty() else ""
		var said := "%s's %s save" % [str(x.to), str(x.ab).to_upper()]
		var rr: Dictionary = await RollPad.ask(mv.get_tree(), t, said, "d20", b, load("res://ui/hit_card.gd").save_pad_note(int(rec.dc), true, false, "", luck), str(x.to))
		rr = await RollPad.lucky_again(mv.get_tree(), t, said, b, rr, luck, "", str(x.to))
		if rr.has("n"):
			put_n.call(int(rr.n)))
	ty.name = "TypeIt"
	ty.tooltip_text = "They said their roll out loud: type it"
	var skip: Control = mv._chip(K.L("Skip", t.fb, 12, t.text), func():
		net.fix_hit(id, -1, "Skipped")
		mv._show_token_bar())
	skip.name = "SkipIt"
	return [here, ty, skip]
