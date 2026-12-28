extends RefCounted
# The question after a d20 that failed, or may have (core/again.gd has the rules): everything this character
# can still do about it in one row on the roll's own card, with what it costs (the user's pick A, 2026-12-25,
# mockups/shots/app/srd-4-6-options-roll-again.jpg). The save card (ui/save_ask.gd), the sheet's rolls
# (ui/sheet.gd _d20; initiative too), a door's check (ui/door_card.gd) and a death save (ui/death_saves.gd) use it.
# A DC the app knows: asked only on a fail that can still be turned. One it doesn't: "Did it fail?".

const K := preload("res://ui/kit.gd")
const Again := preload("res://core/again.gd")
const Play := preload("res://core/play.gd")
const RollPad := preload("res://ui/roll_pad.gd")

# Asks about the roll q (core/again.gd), rolls what's picked and spends it; q is changed: d, dice, plus, notes
# ([String], what happened, for the roll's message and History). q also has title ("WIS save"), what ("Hold
# Person"), mode and dice (advantage), real (the player's own dice), hidden (a DC not to be told: a door's too,
# which the app knows and only the DM sees).
# up(box) puts the card's words on screen and down() takes them off; the box gone any other way is Keep.
# hand, fly: the 3D dice and what throws them and waits (none: only numbers).
# q.host: the screen it's for (a door's map); gone meanwhile, the question goes too and nothing more is spent.
# q.held: a Callable, the uses another roll has on it and may still spend ({counter: n}, core/again.gd).
static func offer(tree: SceneTree, t: Dictionary, ch: Dictionary, q: Dictionary, up := Callable(), down := Callable(), hand = null, fly := Callable()) -> void:
	q["used"] = q.get("used", [])
	q["notes"] = q.get("notes", [])
	q["plus"] = q.get("plus", [])
	var owed := []  # used and not spent yet: "if it still fails, it isn't expended"
	while true:
		var net = load("res://core/table_net.gd").at(tree)
		var spent: bool = net != null and net.in_fight() and net.reaction_used
		var opts: Array = Again.options(ch, q).filter(func(o): return not (o.has("item") and spent))  # (an item's takes the reaction)
		if opts.is_empty():
			break
		var i: int = await _ask(tree, func(pick: Callable): return card(t, q, opts, pick), up, down, q)
		if i < 0:
			break
		var o: Dictionary = opts[i]
		if not Again.options(ch, q).any(func(x): return x.id == o.id):  # another roll's question had its last one meanwhile
			q.notes.append("%s: used on another roll already" % o.name)
			continue
		if not await _take(tree, t, ch, q, o, hand):
			break  # the roll pad closed: not used
		if q.has("host") and not _there(q):
			break
		(q.used as Array).append(o.id)
		if o.get("keeps", false):
			owed.append(o)
		else:
			Again.spend(ch, o)  # (before its dice fly: another question may be up)
			if o.has("item") and net != null:
				net.use_reaction(true)
			if o.id == "charm" and net != null:
				net.charm_used(str(o.dev), str(q.title))
		if fly.is_valid():
			await fly.call()
		if owed.size() and q.get("missed", false):
			q["owed"] = owed  # the DM's device says whether it made it, and only then it's spent (ui/sheet.gd _turn_verdict)
			return
		if owed.size() and int(q.get("dc", 0)) <= 0:
			q["still"] = false
			if await _ask(tree, func(pick: Callable): return made_card(t, q, owed, pick), up, down, q) == 1:
				continue  # still failed: what's left may help
			break
	for o in owed:
		if q.get("still", false) or (int(q.get("dc", 0)) > 0 and Again.total(q) < int(q.dc)):
			q.notes.append("%s: it still fails, so the use isn't spent" % o.name)
		else:
			Again.spend(ch, o)

static func _there(q: Dictionary) -> bool:
	return is_instance_valid(q.host) and q.host.is_inside_tree() and not q.host.is_queued_for_deletion()

# The number the card was answered with; -1 when it went another way (tapped away).
static func _ask(tree: SceneTree, make: Callable, up: Callable, down: Callable, q := {}) -> int:
	if q.has("host") and not _there(q):
		return -1
	var got := {"i": -1}
	var host := {}
	var box: Control = make.call(func(i: int):
		got.i = i
		if down.is_valid():
			down.call()
		elif is_instance_valid(host.get("n")):
			host.n.queue_free())
	if up.is_valid():
		up.call(box)
	else:
		host["n"] = _float(tree, box)
		if q.has("host"):
			q.host.tree_exiting.connect(host.n.queue_free)
	if box.is_inside_tree():
		await box.tree_exited
	return got.i

# A card of its own at the bottom of the screen, as the save card's.
static func _float(tree: SceneTree, box: Control) -> Control:
	var t: Dictionary = box.get_meta("t")
	var dim := ColorRect.new()
	dim.name = "AgainAsk"
	load("res://ui/hold_turn.gd").by(dim)
	dim.color = Color(0.02, 0.03, 0.05, 0.5)
	K.full(dim)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	load("res://ui/back_rule.gd").hold(dim)
	var card_p := K.P({"fill": Color(t.sheet.fill, 0.98), "radius": 18, "border": t.accent, "bw": 2.0, "shadow": true}, box, [20, 16, 20, 16])
	card_p.mouse_filter = Control.MOUSE_FILTER_STOP
	var lift := MarginContainer.new()
	lift.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	lift.grow_vertical = Control.GROW_DIRECTION_BEGIN
	lift.add_theme_constant_override("margin_bottom", int(8 * K.S))
	lift.add_child(card_p)
	dim.add_child(lift)
	var sides := func():
		var side := maxf(K.sheet_side(dim.size.x), (dim.size.x - 520 * K.S) / 2.0)
		for s in ["left", "right"]:
			lift.add_theme_constant_override("margin_" + s, int(side))
	dim.resized.connect(sides)
	tree.root.add_child(dim)
	sides.call()
	return dim

# ---------- the words ----------

static func _head(t: Dictionary, title: String, right: String) -> Control:
	var tl := K.L(title, t.fh, 22, t.accent, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})
	var row := K.HB(10, [K.expand(tl)])
	if right != "":
		row.add_child(K.center_v(K.L(right, t.fb, 15, t.text2)))
	return row

static func card(t: Dictionary, q: Dictionary, opts: Array, pick: Callable) -> Control:
	var dc := int(q.get("dc", 0))
	var n := Again.total(q)
	var v := K.VB(8)
	v.name = "AgainCard"
	v.set_meta("t", t)
	var missed: bool = q.get("missed", false)
	var known: bool = dc > 0 or missed or q.get("still", false)  # that it failed
	var failed: bool = opts.any(func(o): return o.failed)
	v.add_child(_head(t, "%s: %s" % [str(q.title), "failed" if dc > 0 else ("missed" if missed else str(n))], "DC hidden" if q.get("hidden", false) else (("DC %d" % dc) if dc > 0 else "")))
	v.add_child(K.L(Again.said(q) + (" = %d" % n if dc > 0 or missed else "") + (" · " + str(q.what) if str(q.get("what", "")) != "" else ""), t.fb, 17, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	v.add_child(K.L("YOU CAN STILL" if known else ("DID IT FAIL?" if failed else "YOU CAN ADD"), t.fb, 12, t.text2))
	var row := _flow()
	for i in opts.size():
		var b := _btn(t, str(opts[i].btn), "main" if i == 0 and not opts[i].get("bard", false) else ("bard" if opts[i].get("bard", false) else ""), pick.bind(i))
		b.name = "Again_" + str(opts[i].id)
		row.add_child(b)
	v.add_child(row)
	v.add_child(K.L(" ".join(opts.map(func(o): return str(o.note))), t.fb, 14, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	var keep := _btn(t, "Keep the miss" if missed else ("Keep the %d" % n if known or not failed else "No, keep it"), "keep", pick.bind(-1))
	keep.name = "AgainKeep"
	var kr := _flow()
	kr.add_child(keep)
	v.add_child(kr)
	return v

# After Tactical Mind's d10 (or 2024's Peerless Skill) on a DC the app doesn't know: the use is only spent if it made it.
static func made_card(t: Dictionary, q: Dictionary, owed: Array, pick: Callable) -> Control:
	var v := K.VB(8)
	v.name = "AgainMade"
	v.set_meta("t", t)
	v.add_child(_head(t, "%s: %d" % [str(q.title), Again.total(q)], ""))
	v.add_child(K.L(Again.said(q), t.fb, 17, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	v.add_child(K.L("DID IT MAKE IT?", t.fb, 12, t.text2))
	var row := _flow()
	var yes := _btn(t, "Yes", "main", pick.bind(0))
	yes.name = "AgainYes"
	var no := _btn(t, "It still failed", "keep", func():
		q["still"] = true
		pick.call(1))
	no.name = "AgainStill"
	row.add_child(yes)
	row.add_child(no)
	v.add_child(row)
	v.add_child(K.L("%s is spent only if it made it." % " and ".join(owed.map(func(o): return str(o.name) + "'s use")), t.fb, 14, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	return v

static func _flow() -> HFlowContainer:
	return K.flow(8)

static func _btn(t: Dictionary, text: String, look: String, fn: Callable) -> Control:
	var edge: Color = {"main": t.accent, "bard": t.success, "keep": Color(t.text, 0.25)}.get(look, t.accent)
	var fill: Color = {"main": t.accent, "bard": Color(t.success, 0.12)}.get(look, Color(0, 0, 0, 0))
	var ink: Color = {"main": t.bg.fill2, "bard": t.success, "keep": t.text}.get(look, t.accent)
	var p := K.P({"fill": fill, "radius": 16, "border": edge, "bw": 1.5}, K.L(text, t.fb, 16, ink, HORIZONTAL_ALIGNMENT_CENTER), [16, 10, 16, 10])
	K.on_tap(p, fn)
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	return p

# ---------- the dice ----------

# What was picked goes on the roll. False: the player closed the roll pad, so it isn't used.
static func _take(tree: SceneTree, t: Dictionary, ch: Dictionary, q: Dictionary, o: Dictionary, hand) -> bool:
	var was := int(q.d)
	var title := "%s · %s" % [str(o.name), str(q.title)]
	match str(o.how):
		"twenty":
			q.d = 20
			q["dice"] = [20]
			q.notes.append("%s: the %d counts as a 20" % [o.name, was])
			return true
		"hit":
			q["sure"] = true
			q.notes.append("%s: the miss is a hit" % o.name)
			return true
		"made":
			q["made"] = true
			q.notes.append("%s: the failed save succeeds" % o.name)
			return true
		"add":
			var die := int(o.die)
			var n := die if o.get("flat", false) else 0  # (Stonecunning: no dice)
			if n == 0 and q.get("real", false):
				var got: Dictionary = await RollPad.ask(tree, t, title, "d%d" % die, 0)
				if got.has("n"):
					n = clampi(int(got.n), 1, die)
				elif not got.get("app", false):
					return false
			if n <= 0:
				n = randi_range(1, die)
				if hand != null:
					hand.add(die, n)
			q.plus.append([n, str(o.name)])
			return true
		"higher":  # Favored Enemy: advantage, asked after the roll: a second d20 (with disadvantage they cancel: the first counts)
			if str(q.get("mode", "")) == "dis":
				q.d = int(q.dice[0])
				q["dice"] = [int(q.d)]
				q["mode"] = ""
				q.notes.append("%s: advantage and disadvantage cancel, so the first d20 counts" % o.name)
				return true
			var sum := Again.total(q.merged({"d": 0, "might": 0}, true))
			var second := 0
			if q.get("real", false):
				var got: Dictionary = await RollPad.ask(tree, t, title, "d20", sum, "Roll a second d20: the higher of the two counts.")
				got = await RollPad.lucky_again(tree, t, title, sum, got, Play.lucky(ch), "")
				if got.has("n"):
					second = clampi(int(got.n), 1, 20)
				elif not got.get("app", false):
					return false
			if second <= 0:
				second = randi_range(1, 20)
				var lk := Play.luck_dice(ch, str(q.get("kind", "check")), [second], "")
				if not lk.is_empty():
					second = int(lk.dice[0])
				if hand != null:
					hand.add_d20({"d": second, "dice": [second]})
			q.d = maxi(was, second)
			q["dice"] = [was, second]
			q["mode"] = "adv"
			q.notes.append("%s: advantage, %d and %d" % [o.name, was, second])
			return true
		"fresh":  # Countercharm: a new roll with advantage (a disadvantage it had takes that away: one d20)
			var both: String = "" if str(q.get("mode", "")) == "dis" else "adv"
			var add := Again.total(q.merged({"d": 0, "might": 0}, true))
			var fell := []
			if q.get("real", false):
				var got: Dictionary = await RollPad.ask(tree, t, title, "d20", add, "Roll two new d20s and keep the higher." if both == "adv" else "Roll a new d20.")
				got = await RollPad.lucky_again(tree, t, title, add, got, Play.lucky(ch), both)
				if got.has("n"):
					fell = [int(got.n)]
				elif not got.get("app", false):
					return false
			if fell.is_empty():
				fell = [randi_range(1, 20)] + ([randi_range(1, 20)] if both == "adv" else [])
				var lk := Play.luck_dice(ch, str(q.get("kind", "save")), fell, both)
				if not lk.is_empty():
					fell = lk.dice
				if hand != null:
					hand.add_d20({"d": Again.counts(fell, both), "dice": fell})
			q.d = Again.counts(fell, both)
			q["dice"] = fell
			q["mode"] = both
			q.notes.append("%s: a new roll%s, %s" % [o.name, " with advantage" if both == "adv" else "", " and ".join(fell.map(func(x): return str(x)))])
			return true
	var two: Array = q.get("dice", [])
	var low := "the %d" % (was if two.size() < 2 else mini(int(two[0]), int(two[1])))
	if two.size() < 2 and str(q.get("mode", "")) == "adv":
		low = "the lower d20"  # (only the one kept was typed)
	var got := await one_again(tree, t, ch, q, title, Again.total(q.merged({"d": 0, "might": 0}, true)) + int(o.plus))
	if got.is_empty():
		return false
	if hand != null and not got.typed:
		hand.add_d20({"d": int(got.fell), "dice": [int(got.fell)]})
	q.d = int(got.d)
	q["dice"] = got.dice
	q.erase("was")  # (a missed attack's words, from before)
	if int(o.plus) > 0:
		q.plus.append([int(o.plus), str(o.name)])
	var now := str(got.fell)
	if int(got.fell) <= 0:
		low = "the lower d20"
		now = "you kept %d" % int(got.d)
	elif (got.dice as Array).size() > 1:
		now += " beside the %d" % int(got.dice[1])
	q.notes.append("%s: %s rolled again, %s%s" % [o.name, low, now, " (%s)" % got.luck if got.luck != "" else ""])
	return true

# One d20 of the roll q again: with advantage or disadvantage the lower of the two (core/again.gd stays). By the app, or
# (q.real) their own die on the roll pad, add its bonus there. {} when a pad was closed: not used. {d, the d20 that counts
# now; dice, the new one first; fell, the new one, 0 when they typed the one they kept; luck, a halfling's 1; typed}.
# Heroic Inspiration (ui/sheet.gd _heroic_reroll) asks here too.
static func one_again(tree: SceneTree, t: Dictionary, ch: Dictionary, q: Dictionary, title: String, add: int) -> Dictionary:
	var mode := str(q.get("mode", ""))
	var stays: int = Again.stays(q)
	if q.get("real", false):
		var kept: bool = mode != "" and (q.get("dice", []) as Array).size() < 2  # only the one that counted was typed
		var note := "Roll the d20 again: the new roll counts."
		if kept:
			note = "Roll your lower d20 again, then enter the %s of the two." % ("higher" if mode == "adv" else "lower")
		elif mode != "":
			note = "Roll one d20 again. The %d stays, and the %s counts." % [stays, "higher" if mode == "adv" else "lower"]
		var got: Dictionary = await RollPad.ask(tree, t, title, "d20", add, note)
		got = await RollPad.lucky_again(tree, t, title, add, got, Play.lucky(ch), mode if kept else "")
		if got.has("n"):
			var n := int(got.n)
			var both := [n] if kept or stays <= 0 else [n, stays]
			return {"d": Again.counts(both, mode), "dice": both, "fell": 0 if kept else n, "luck": str(got.get("luck", "")), "typed": true}
		if not got.get("app", false):
			return {}
		if kept and stays <= 0:  # the app rolls one: the other is on their table
			got = await RollPad.ask(tree, t, title, "d20", 0, "The app rolls your lower d20 again. What does your other d20 show, the one that stays?")
			if not got.has("n") and not got.get("app", false):
				return {}
			stays = maxi(int(got.get("n", randi_range(int(q.d), 20))), int(q.d))
	var dice := [randi_range(1, 20)] + ([stays] if stays > 0 else [])
	var luck := ""
	var lk := Play.luck_dice(ch, str(q.get("kind", "save")), dice, mode if stays > 0 else "")
	if not lk.is_empty():
		dice = lk.dice
		luck = str(lk.said)
	return {"d": Again.counts(dice, mode), "dice": dice, "fell": int(dice[0]), "luck": luck, "typed": false}
