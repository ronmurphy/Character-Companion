# The DM's card for a check they called (core/check_call.gd; the user's pick, 2026-12-25: A in
# mockups/shots/app/srd-batch2-options-check.jpg): "Stealth, together · DC 13", a row for each player asked, with
# their roll as it comes in ("12 + 5", 17, made it), "Type the number" for one said out loud, and for a group
# "2 of 3 made it: the group does it". It reads only the call's lines in the history, so History opens it again.
extends RefCounted

const K := preload("res://ui/kit.gd")
const Call := preload("res://core/check_call.gd")
const HitCard := preload("res://ui/hit_card.gd")
const RollPad := preload("res://ui/roll_pad.gd")
const Play := preload("res://core/play.gd")
const Monsters := preload("res://core/monsters.gd")

static func open(tree: SceneTree, t: Dictionary, net, group: String) -> Control:
	var box := HitCard._layer(tree)
	for c in box.get_children():
		if str(c.get_meta("check", "")) == group and not c.is_queued_for_deletion():
			return c
	var holder := K.VB(0)
	holder.name = "CheckCard"
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.set_meta("check", group)
	box.add_child(holder)
	var again := func(): _draw(tree, t, net, group, holder)
	net.combat_changed.connect(again)
	net.changed.connect(again)  # someone's phone went to sleep, or woke
	holder.tree_exiting.connect(func():
		for s in [net.combat_changed, net.changed]:
			if s.is_connected(again):
				s.disconnect(again))
	_draw(tree, t, net, group, holder)
	return holder

# A player Influences someone (2024): how that creature feels about them, the DM's pick, sends the check. Friendly:
# advantage, Hostile: disadvantage. The DC is 15 or its Intelligence, the higher, so only one past 15 is listed; the
# player's target is picked already, with its mood when it's an NPC of the map.
static func influence(tree: SceneTree, t: Dictionary, net, id: String) -> Control:
	var e: Dictionary = net.log_entry(id)
	var box := HitCard._layer(tree)
	for c in box.get_children():
		if str(c.get_meta("check", "")) == id and not c.is_queued_for_deletion():
			return c
	if not net.influence_waits(e):
		return null
	var at := ""
	for tk in net.table_tokens():
		if str(tk.get("owner", "")) == str(e.dev):
			at = str(tk.get("target", ""))
	var mood := str(load("res://core/map_prep.gd").npc(net.host_rec(), str(net.table_token(at).get("npc", "-"))).get("mood", ""))
	var dcs := [[15, ""]]
	for tk in net.table_tokens():
		var wits: Array = Monsters.of(tk).get("abilities", [])
		if wits.size() > 3 and int(wits[3]) > 15 and int(tk.get("hp", 1)) > 0:
			dcs.append([int(wits[3]), str(tk.get("name", "It"))])
			if str(tk.get("id", "")) == at:
				dcs.push_front(dcs.pop_back())
	var pick := {"dc": int(dcs[0][0])}
	var holder := K.VB(0)
	holder.name = "InfluenceCard"
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.set_meta("check", id)
	box.add_child(holder)
	var over := func():  # rolled without the DM, or taken back
		if not net.influence_waits(net.log_entry(id)):
			holder.queue_free()
	net.combat_changed.connect(over)
	holder.tree_exiting.connect(func():
		if net.combat_changed.is_connected(over):
			net.combat_changed.disconnect(over))
	var v := K.VB(8, [K.HB(10, [K.center_v(HitCard._player_face(net, str(e.who), t, 32)), K.expand(K.L("%s: %s" % [str(e.who), str(e.what)], t.fh, 18, t.accent, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))]),
		K.L("How does it feel about them? Your tap asks for the roll.", t.fb, 13, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})])
	if dcs.size() > 1:
		var row := K.flow(6, 6)
		var fill := func(again_fill: Callable):
			for c in row.get_children():
				row.remove_child(c)
				c.queue_free()
			for d in dcs:
				var on: bool = pick.dc == int(d[0])
				var chip := HitCard._chip(t, "DC %d%s" % [int(d[0]), " · " + str(d[1]) if str(d[1]) != "" else ""], t.accent if on else t.text2, func():
					pick.dc = int(d[0])
					again_fill.call(again_fill))
				chip.name = "Dc_%d" % int(d[0])
				row.add_child(chip)
		fill.call(fill)
		v.add_child(row)
	var fl := K.flow(6, 6)
	for m in [["friendly", "Friendly · advantage", "adv", t.success], ["indifferent", "Indifferent", "", t.text], ["hostile", "Hostile · disadvantage", "dis", t.danger]]:
		var b := HitCard._chip(t, str(m[1]) + (" ✓" if mood == m[0] else ""), m[3], func():
			holder.queue_free()
			var group: String = net.influence_call(id, str(m[2]), int(pick.dc))
			if group != "":
				open(tree, t, net, group))
		b.name = "Mood_" + str(m[0])
		fl.add_child(b)
	var none := HitCard._chip(t, "No roll needed", t.text2, func():
		holder.queue_free()
		net.influence_none(id))
	none.name = "NoRoll"
	fl.add_child(none)
	v.add_child(fl)
	var card := K.P({"fill": Color(t.sheet.fill, 0.97), "radius": 16, "border": t.accent, "bw": 2.0, "shadow": true}, v, [16, 12, 16, 12])
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	holder.add_child(card)
	return holder

static func _asleep(net) -> Dictionary:
	var out := {}
	for pl in net.players():
		if pl.get("away", false):
			out[str(pl.get("id", ""))] = true
	return out

# Drawn again only when something in it changed: a button isn't taken from under a finger.
static func _draw(tree: SceneTree, t: Dictionary, net, group: String, holder: Control) -> void:
	if not is_instance_valid(holder) or holder.is_queued_for_deletion():
		return
	var list: Array = Call.lines(net.combat_log, group)
	var asleep := _asleep(net)
	var y := Call.tally(list)
	if list.is_empty() or int(y.of) == 0:
		holder.queue_free()  # the history was cleared, or nobody is left in it
		return
	var sig := JSON.stringify([list, list.map(func(e): return asleep.has(str(e.to_dev)))])
	if str(holder.get_meta("sig", "")) == sig:
		return
	holder.set_meta("sig", sig)
	for c in holder.get_children():
		c.queue_free()
	var q: Dictionary = list[0]
	var both: bool = q.get("together", false) == true
	var v := K.VB(8)
	v.add_child(K.HB(8, [K.expand(K.L(Call.title(q) + (", together" if both else ""), t.fh, 20, t.accent, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})),
		K.center_v(K.L("DC %d" % int(q.get("dc", 0)) + (", hidden" if q.get("hide_dc", false) == true else ""), t.fb, 14, t.text2))]))
	if str(q.get("why", "")) != "":
		v.add_child(K.L(str(q.why), t.fb, 13, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	for e in list:
		if e.get("undone", false) != true:
			v.add_child(_row(tree, t, net, e, asleep.has(str(e.to_dev))))
	if both:
		var col: Color = t.text2 if not y.over else (t.success if y.ok else t.danger)
		var end := K.P({"fill": Color(col, 0.12), "radius": 10, "border": Color(col, 0.6), "bw": 1.0}, K.L(Call.group_said(y), t.fb, 15, col, HORIZONTAL_ALIGNMENT_CENTER, {"wrap": true}), [12, 8, 12, 8])
		end.name = "GroupSaid"
		v.add_child(end)
	if not y.over:
		var go := HitCard._chip(t, "Go on without them" if int(y.wait) < int(y.of) else "Never mind", t.text2, func(): net.check_leave(group))
		go.name = "LeaveOut"
		v.add_child(K.HB(0, [go, K.expand(K.gap(0))]))
	else:
		v.add_child(HitCard._timer(holder, t, t.accent, HitCard.DM_S))
	var card := K.P({"fill": Color(t.sheet.fill, 0.97), "radius": 16, "border": t.accent, "bw": 2.0, "shadow": true}, v, [16, 12, 16, 12])
	K.on_tap(card, holder.queue_free)
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	holder.add_child(card)

static func _row(tree: SceneTree, t: Dictionary, net, e: Dictionary, asleep: bool) -> Control:
	var words := K.VB(0, [K.L(str(e.who), t.fb, 15, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})])
	var note := str(e.get("note", "")) if Call.rolled(e) else ("Their phone is asleep: it asks when they're back" if asleep else "Rolling…")
	if note != "":
		words.add_child(K.L(note, t.fb, 12, t.text2 if Call.rolled(e) else t.accent, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	var row := K.HB(10, [K.center_v(HitCard._player_face(net, str(e.who), t, 32)), K.expand(K.center_v(words))])
	if Call.rolled(e):
		var made: bool = e.get("made", false) == true
		row.add_child(K.center_v(K.L(str(e.get("sum", "")), t.fb, 13, t.text2)))
		row.add_child(K.center_v(K.L(str(int(e.total)), t.fn, 20, t.text)))
		row.add_child(K.center_v(K.L("made it" if made else "missed", t.fb, 13, t.success if made else t.danger)))
	elif not net.sheet_for(str(e.to_dev)).is_empty():  # (their bonus is on the DM's copy of their sheet)
		var ty := HitCard._chip(t, "Type the number", t.accent, func(): _type(tree, t, net, e))
		ty.name = "TypeNum"
		row.add_child(K.center_v(ty))
	return K.P({"fill": Color(t.text, 0.04), "radius": 10}, row, [10, 6, 10, 6])

# The number they said out loud: the d20, and the app adds the rest from their sheet.
static func _type(tree: SceneTree, t: Dictionary, net, e: Dictionary) -> void:
	var sh: Dictionary = net.sheet_for(str(e.to_dev))
	if sh.is_empty():
		return
	var w := Call.rolls_with(sh, e)
	var luck := Play.lucky(sh)
	var note := "The number on their d20."
	if w.mode != "":
		note += " They roll two and keep the %s (%s)." % ["higher" if w.mode == "adv" else "lower", str(w.why)]
	if Call.guided(sh, e):
		note += " The app adds Guidance's d4."
	if luck != "":
		note += " %s: a 1 is rolled again, so type the new roll." % luck
	var title := "%s's %s" % [str(e.who), Call.title(e)]
	var add: int = int(w.bonus) - int(w.minus)
	var r: Dictionary = await RollPad.ask(tree, t, title, "d20", add, note, str(e.who))
	r = await RollPad.lucky_again(tree, t, title, add, r, luck, str(w.mode), str(e.who))
	if r.has("n") and is_instance_valid(net):
		net.check_typed(str(e.id), int(r.n))
