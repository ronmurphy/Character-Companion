# Death saves on screen (the user's pick, 2026-12-07: mockups/shots/app/death-saves-options.png,
# A with C's Hit Points card, and the circles top centre of the map as a reminder; the DM sees
# every pass or fail). The rules are core/play.gd's (death_save, death_state).
extends RefCounted

const K := preload("res://ui/kit.gd")
const Play := preload("res://core/play.gd")
const RollPad := preload("res://ui/roll_pad.gd")
const DiceHand := preload("res://ui/dice_hand.gd")

# Three success circles (green, ticked when made) and three failure circles (red, crossed).
# tap: called with ("success" or "fail", circle 0–2) when one is tapped (the sheet's card, to fix
# a mistake); an empty Callable: not tappable. labels: "Saves" and "Fails" before them.
static func pips(t: Dictionary, success: int, fail: int, px := 18.0, tap := Callable(), labels := false) -> Control:
	var row := K.HB(px * 0.3)
	if labels:
		row.add_child(K.center_v(K.L("Saves", t.fb, px * 0.72, t.text2)))
	for i in 3:
		row.add_child(_pip(t.success, i < success, true, px, tap, "success", i))
	row.add_child(K.drawn(Vector2(px * 0.5, 1), func(_c): pass))
	if labels:
		row.add_child(K.center_v(K.L("Fails", t.fb, px * 0.72, t.text2)))
	for i in 3:
		row.add_child(_pip(t.danger, i < fail, false, px, tap, "fail", i))
	return row

# An empty one's ring: thinner on a small one. On the turn order's faces (7 across) the old 2 left no hole, so a phone showed
# three saves and three fails before the first roll (walkthrough, 2027-01-02).
static func ring_w(r: float) -> float:
	return clampf(r * 0.28, 1.0, 2.0 * K.S)

static func _pip(col: Color, on: bool, tick: bool, px: float, tap: Callable, kind: String, i: int) -> Control:
	var c := K.drawn(Vector2(px, px), func(c: Control):
		var ctr := c.size / 2.0
		var r := c.size.x / 2.0 - 1.0
		if on:
			c.draw_circle(ctr, r, col)
			var ink := Color(0.08, 0.08, 0.1) if col.get_luminance() > 0.4 else Color(1, 1, 1, 0.95)  # dark on a light pip, light on a dark one (Vellum's)
			var w := maxf(2.0, r * 0.28)
			if tick:
				c.draw_polyline(PackedVector2Array([ctr + Vector2(-r * 0.45, 0), ctr + Vector2(-r * 0.1, r * 0.38), ctr + Vector2(r * 0.5, -r * 0.4)]), ink, w, true)
			else:
				var q := r * 0.4
				c.draw_line(ctr + Vector2(-q, -q), ctr + Vector2(q, q), ink, w, true)
				c.draw_line(ctr + Vector2(-q, q), ctr + Vector2(q, -q), ink, w, true)
		else:
			c.draw_arc(ctr, r - 1.0, 0.0, TAU, 32, col, ring_w(r), true))
	c.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if tap.is_valid():
		K.on_tap(c, tap.bind(kind, i))
		c.mouse_filter = Control.MOUSE_FILTER_STOP  # after on_tap (it sets PASS): not the card's tap too
	return c

# What the state means, in a few words: "Down: death saves", "Stable", "Dead".
static func state_text(state: String) -> String:
	match state:
		"stable":
			return "Stable: no more death saves"
		"dead":
			return "Dead"
	return "Down at 0 HP"

# What it means now, by the rules (both editions): a success doesn't bring you up, only a 20 does.
static func after_text(state: String) -> String:
	match state:
		"down":
			return "Still at 0 HP and unconscious. Three successes: stable · three fails: dead · a 20: up with 1 HP."
		"stable":
			return "Unconscious at 0 HP until someone heals you, or up with 1 HP after 1d4 hours."
		"dead":
			return "Healing can't help now. Revivify within a minute (10 rounds), or Raise Dead and the like later: the caster picks you from their spells, or the DM brings you back."
	return ""

# Roll a death save: the app's d20, or the player's own die (real: the roll pad). The result goes
# on the sheet, in the table's history and to the DM (core/table_net.gd death_saved). Returns the
# result ({d, said, success, fail, state}), or {} when the roll pad was closed.
static var _rolling := false  # its die is in the air: a second tap isn't a second save

static func roll(tree: SceneTree, t: Dictionary, ch: Dictionary, real: bool, save: Callable) -> Dictionary:
	if _rolling:
		return {}
	var d := 0
	var own := false
	var luck := ""  # a halfling's 1 typed and rolled again: what to say
	# A death save is a saving throw (both years): 2024's Exhaustion and Raise Dead's −4 come off it,
	# 2014's Exhaustion 3 gives disadvantage (core/play.gd d20_effects; Duet's SRD check, 2026-12-17).
	var dr: Dictionary = Play.roll_d20(ch, "save", "")
	if real:
		var note := "No bonus: 10 or more is a success. A 1 is two fails; a 20 brings you up with 1 HP."
		if str(dr.mode) != "":
			note = "%s: roll two d20s and keep the %s. (%s) " % ["Advantage" if dr.mode == "adv" else "Disadvantage", "higher" if dr.mode == "adv" else "lower", dr.why] + note
		if int(dr.minus) > 0:
			note += " −%d for %s, taken off already." % [int(dr.minus), str(dr.minus_why)]
		if load("res://core/item_play.gd").bless(ch) != "":
			note += " Blessed: the app adds a d4."
		var au0 = ch.get("state", {}).get("aura") if ch.get("state") is Dictionary else null
		if au0 is Dictionary and int(au0.get("n", 0)) > 0:
			note += " In %s's Aura of Protection: the app adds %d." % [str(au0.get("by", "a paladin")), int(au0.n)]
		var r: Dictionary = await RollPad.ask(tree, t, "Death save", "d20", -int(dr.minus), note)
		# A halfling's 1: rolled again, and the new roll counts (core/play.gd lucky; a death save is a save).
		r = await RollPad.lucky_again(tree, t, "Death save", -int(dr.minus), r, Play.lucky(ch), str(dr.mode))
		luck = str(r.get("luck", ""))
		if r.has("n"):
			d = int(r.n)
			own = true
		elif not r.has("app"):
			Play.unroll(ch, dr)  # not used after all: the one-roll mode and "not this time" come back
			return {}
		if Play.death_state(ch) == "":
			Play.unroll(ch, dr)  # healed while the pad was up (a friend's Healing Word): no save to make (the review, 2026-12-17)
			return {}
	if d <= 0:
		d = int(dr.d)
		# The 3D die first: the circle would tell. Healed meanwhile (a friend's Healing Word): no save.
		var hand := DiceHand.new()
		hand.add_d20(dr)
		if DiceHand.on():
			_rolling = true
			hand.fly(tree, ch, {"n": d - int(dr.minus), "what": ": a death save"})
			await hand.wait()
			_rolling = false
			if Play.death_state(ch) == "":
				Play.unroll(ch, dr)
				return {}
	load("res://ui/dice_moment.gd").d20(tree, ch, null, d, "death")
	# Bless: +1d4 (the app's die, for real dice too: the note says so).
	var b4 := randi_range(1, 4) if load("res://core/item_play.gd").bless(ch) != "" else 0
	# And what helps every save: a Cloak of Protection, a paladin's Aura (core/play.gd death_plus).
	var more := Play.death_plus(ch, b4)
	# What can still help a failed one (core/again.gd): Indomitable, a monk's point, a bard's die, Stroke of Luck.
	var q := {"kind": "save", "title": "Death save", "d": d, "dice": [] if own else dr.dice, "bonus": 0, "minus": int(dr.minus), "minus_why": str(dr.minus_why), "mode": str(dr.mode),
		"plus": [[int(more.n), str(more.why)]] if int(more.n) != 0 else [], "dc": 10, "nat": true, "real": own}
	var n0: int = q.plus.size()
	if load("res://core/item_rules.gd").wearing(ch, "Periapt of Wound Closure").is_empty():  # (it makes the save by itself)
		_rolling = true
		await load("res://ui/again.gd").offer(tree, t, ch, q)
		_rolling = false
	if Play.death_state(ch) == "":
		return {}  # healed while the question was up
	d = int(q.d)
	for p in (q.plus as Array).slice(n0):
		more = {"n": int(more.n) + int(p[0]), "why": (str(more.why) + " and " if str(more.why) != "" else "") + str(p[1])}
	var out := Play.death_save(ch, d, int(dr.minus), str(dr.minus_why), int(more.n), str(more.why))
	if (q.get("notes", []) as Array).size():
		out["said"] = ". ".join(q.notes) + ". " + str(out.said)
	if str(dr.line) != "" and not own:
		out["said"] = str(dr.line) + ". " + str(out.said)
	elif luck != "" and own:
		out["said"] = luck + ". " + str(out.said)
	out["real"] = own
	if save.is_valid():
		save.call()
	var net = load("res://core/table_net.gd").at(tree)
	if net != null and net.role != "":
		net.death_saved(out)
	tree.call_group("cc_sheets", "outside_hit", 0)
	return out
