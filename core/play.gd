# Play-time changes to a character: hit points, uses of limited resources, rests.
# Each takes the character dictionary (our format) and changes it in place; the caller saves.
# The same functions will back the agent proposals later ("cast Misty Step", "take 7 damage").
extends RefCounted

const U := preload("res://core/util.gd")
const Edition := preload("res://core/edition.gd")
const Effects := preload("res://core/effects.gd")
const Rules := preload("res://core/engine.gd")
const ImportDDB := preload("res://core/import_ddb.gd")
const SRDItems := preload("res://core/srd_items.gd")
const ItemRules := preload("res://core/item_rules.gd")
const ItemPlay := preload("res://core/item_play.gd")
const ItemSpells := preload("res://core/item_spells.gd")
const Materials := preload("res://core/materials.gd")
const Clock := preload("res://core/clock.gd")
const ClassPlay := preload("res://core/class_play.gd")
const Metamagic := preload("res://core/metamagic.gd")
const Lasting := preload("res://core/lasting.gd")

# Damage: temporary HP soaks it first; current HP stops at 0. Down at 0 HP, damage is a failed
# death save (a critical hit two); damage of your hit point maximum or more, left over once you're
# at 0, kills outright (both editions). crit: the hit was a critical one.
static func damage(ch: Dictionary, amount: int, crit := false) -> void:
	var st := _state(ch)
	if amount > 0:
		Effects.rage_kept(ch, "hurt", false)  # 2014: damage taken keeps a Rage going
	var temp := int(U.num(st.get("tempHp")))
	var soak := mini(temp, amount)
	st["tempHp"] = temp - soak
	# 2014 Wild Shape: the beast's hit points (kept as temporary HP) run out, and you're yourself
	# again; what's left over carries on to yours, below.
	var shp = st.get("shape")
	if shp is Dictionary and shape_rules(ch) != "2024" and int(shp.get("temp", 0)) > 0 and temp > 0 and int(st.tempHp) == 0:
		st.erase("shape")
		st["shapeDropped"] = str(shp.get("name", ""))
	var mx: int = Rules.compute(ch).hitPoints.max
	var dmg0 := int(U.num(st.get("damage")))
	var hp0 := maxi(0, mx - dmg0)
	var through := amount - soak
	st["damage"] = mini(mx, dmg0 + through)
	# At 0 HP any damage is a failed death save, even all of it taken by temporary HP ("If you take any
	# damage while you have 0 Hit Points"; SRD 5.1 and 5.2; Codex's SRD check, 2026-12-17).
	if mx <= 0 or amount <= 0 or (through <= 0 and hp0 > 0):
		return
	var ds := death_saves(ch)
	if through - hp0 >= mx:
		set_death_saves(ch, ds.success if hp0 <= 0 else 0, 3)
	elif hp0 <= 0:
		# Stable (three successes) and hit: the saves start again, with this failure.
		var was_stable := int(ds.success) >= 3
		set_death_saves(ch, 0 if was_stable else ds.success, (0 if was_stable else ds.fail) + (2 if crit else 1))
	elif through >= hp0:
		set_death_saves(ch, 0, 0)  # just went down: the saves start again
	if int(st.damage) >= mx and through - hp0 < mx:
		_go_down(ch)  # at 0 HP (not killed outright): Unconscious and Prone

# Down at 0 HP, both years: Unconscious, and Prone with it (the SRD audit, 2026-12-14: 0 HP set
# neither). Not through set_condition: the sheet tells the player their concentration ended at 0 HP
# (ui/sheet.gd _conc_ask), so it's left for that. Kept in downConds, so a heal ends this
# Unconscious (a Sleep spell's stays) and Relentless Endurance's "1 HP instead" takes both back.
static func _go_down(ch: Dictionary) -> void:
	var st := _state(ch)
	var have := conditions(ch)
	var list: Array = U.ag(st, "conditions").duplicate()
	var mine: Array = (st.get("downConds") as Array).duplicate() if st.get("downConds") is Array else []
	for n in ["Unconscious", "Prone"]:
		if not (n in have):
			list.append({"name": n, "level": null})
			if not (n in mine):
				mine.append(n)
	st["conditions"] = list
	if not mine.is_empty():
		st["downConds"] = mine
	# Rage ends when you're knocked unconscious (2014) or Incapacitated (2024, which Unconscious
	# includes) (Duet's classes check, 2026-12-17). Marked as this drop's, so never_down (Relentless
	# Endurance) can put it back.
	if Effects.is_on(ch, "Rage"):
		Effects.set_on(ch, "Rage", false)
		st["downRage"] = true
	else:
		st.erase("downRage")
	Effects.set_on(ch, "Draconic Flight", false)  # a 2024 dragonborn's wings, with Incapacitated
	Effects.set_on(ch, "Superior Defense", false)  # a 2024 monk's, the same
	st["downFx"] = ItemPlay.cloud_falls(ch) + ItemPlay.cond_ends(ch, "Unconscious", true)  # Gaseous Form, a paladin's Sacred Weapon (2014), Divine Sense (2024)
	if st.downFx.is_empty():
		st.erase("downFx")
	# Wild Shape ends too (2014 "drop to 0 hit points", 2024 Unconscious: _shape_ends), kept as this
	# drop's for never_down, as Rage is.
	var sh := _shape_ends(ch, "Unconscious")
	if sh.is_empty():
		st.erase("downShape")
	else:
		st["downShape"] = sh

# The hit that dropped them ended the spell that had them asleep (core/table_net.gd wake_me): Unconscious is
# the drop's now, so a heal ends it and that spell's end doesn't (the review, 2026-12-24).
static func drop_takes(ch: Dictionary, name: String) -> void:
	var st := _state(ch)
	var mine: Array = (st.get("downConds") as Array).duplicate() if st.get("downConds") is Array else []
	if not (name in mine):
		mine.append(name)
	st["downConds"] = mine
	if st.get("heldConds") is Dictionary:
		st.heldConds.erase(name)
		if st.heldConds.is_empty():
			st.erase("heldConds")

# Relentless Endurance and the like: dropped to 0 HP, not killed outright, "you drop to 1 HP
# instead", so the drop never happened: not Unconscious nor Prone, and a Rage the drop ended goes on,
# with no use spent (Duet's night list, 2026-12-18: it stayed off). Then 1 HP.
# hp: 2024's Relentless Rage gives more than 1.
static func never_down(ch: Dictionary, hp := 1) -> void:
	_undrop(ch)
	heal(ch, maxi(1, hp))

# What that drop ended, back (state's down… marks).
static func _undrop(ch: Dictionary) -> void:
	var st := _state(ch)
	undo_down(ch)
	if st.get("downRage", false) == true:
		var on := Effects.active(ch)
		if not ("Rage" in on):
			on.append("Rage")
		st["effects"] = on
		rage_mind(ch, true)
	st.erase("downRage")
	if st.get("downShape") is Dictionary and shape(ch).is_empty():
		st["shape"] = st.downShape  # still a wolf, at 1 HP
		st.erase("shapeEnded")
	st.erase("downShape")
	if st.get("downFx") is Array:
		ItemPlay.undo_end(ch, st.downFx)
	st.erase("downFx")

# Dropped to 0 HP by damage and not killed outright: what catches them, done here (the DM's hits, core/table_net.gd
# take_hit, and the sheet's own damage). {fired: its name, for the DM's Undo (core/effects.gd unfire), "" none;
# said: in words, up: they're not down}. A barbarian 11's Relentless Rage first: "If you drop to 0 hit points
# while you're raging and don't die outright, you can make a DC 10 Constitution saving throw. If you succeed, you
# drop to 1 hit point instead. Each time you use this feature after the first, the DC increases by 5" (SRD 5.1);
# 2024: "your Hit Points instead change to a number equal to twice your Barbarian level". The app rolls it. Then
# Relentless Endurance, once a long rest.
# Death Ward before them all: "The first time the target would drop to 0 hit points … the target instead drops to 1
# hit point, and the spell ends" (both years), so nothing else sees a drop.
static func zero_hp(ch: Dictionary) -> Dictionary:
	var out := {"fired": "", "said": "", "up": false}
	var st := _state(ch)
	if ItemPlay.ward(ch) != "":
		out.fired = "Death Ward"
		ItemPlay.ward_off(ch)
		never_down(ch)
		out.said = "Death Ward: 1 HP instead of 0, and the spell is over"
		out.up = true
		return out
	if st.get("downRage", false) == true and Effects.has_feature(ch, "Relentless Rage"):
		var dc := 10 + 5 * int(U.num(st.get("relentless")))
		st["relentless"] = int(U.num(st.get("relentless"))) + 1
		var s := own_save(ch, "con", dc)
		out.fired = "Relentless Rage"
		out.said = "Relentless Rage: " + s.said
		if s.ok:
			var hp := 2 * Effects.class_level(ch, "Barbarian") if _rules(ch) == "2024" else 1
			never_down(ch, hp)
			out.said += ": %d HP instead of 0" % int(Rules.compute(ch).hitPoints.current)
			out.up = true
			return out
		out.said += ": failed"
	var saved := Effects.fire(ch, "zero_hp")
	if saved != "":
		never_down(ch)  # not Unconscious nor Prone, still raging; 1 HP
		out.fired = saved if out.fired == "" else "%s and %s" % [out.fired, saved]
		out.said = ("%s; " % out.said if out.said != "" else "") + saved + ": 1 HP instead of 0"
		out.up = true
	return out

# A save of their own the app rolls by itself: {ok, said: "CON save 12 (8 + 4) vs DC 15"}.
static func own_save(ch: Dictionary, ab: String, dc: int) -> Dictionary:
	var r := roll_d20(ch, "save", ab)
	var b := int(Rules.compute(ch).saves[ab].total) - int(r.minus)
	var b4 := randi_range(1, 4) if ItemPlay.bless(ch) != "" else 0
	var total := int(r.d) + b + b4
	return {"ok": total >= dc, "said": "%s save %d (%d %s %d%s) vs DC %d" % [ab.to_upper(), total, int(r.d), "+" if b >= 0 else "−", absi(b), " + %d Bless" % b4 if b4 > 0 else "", dc]}

# ---------- a hit, and the same one worked out again ----------
# rec is the table's record of a hit on them (core/table_net.gd _hits): dmg (what got through), crit, lost (hit points
# lost, no damage), raw, halved and fix (hit_left). hit_lands adds was and now (hit_state before and after), fired (what
# caught them at 0 HP, or tried to: tried) and up (the hit points that left them), shape and drop (the shape and the
# effects it ended), rage (whether they raged) and rests (state's count, so a drop from before a rest stays as it is).

static func hit_state(ch: Dictionary) -> Dictionary:
	var st := _state(ch)
	var ds := death_saves(ch)
	var mx := int(Rules.compute(ch).hitPoints.max)
	return {"hp": maxi(0, mx - int(U.num(st.get("damage")))), "max": mx, "temp": int(U.num(st.get("tempHp"))), "from": str(st.get("tempFrom", "")), "success": int(ds.success), "fail": int(ds.fail)}

# What gets through of a hit: raw is each type's part as it came and what became of it (after_defenses' how), fix what
# was given back: {cut: off its roll, off: off what they took, half, guard}. [in all, {type: n}]. A cut of a hit of two
# types comes off its first one first.
static func hit_left(raw: Array, halved: Array, fix: Dictionary) -> Array:
	var each := {}
	var cut := int(fix.get("cut", 0))
	for p in raw:
		var n := 0
		if p.get("none", false) != true:
			var off := mini(cut, int(p.n))
			cut -= off
			n = maxi(0, int(p.n) - off - int(p.get("less", 0))) / (2 if p.get("half", false) else 1) * (2 if p.get("twice", false) else 1)
		each[p.type] = int(each.get(p.type, 0)) + n
	for k in each if fix.get("guard", false) else {}:  # Superior Hunter's Defense: resistance, which counts once
		if not k in halved:
			each[k] = int(each[k]) / 2
	var sum: int = each.values().reduce(func(a, b): return a + b, 0)
	return [maxi(0, (sum / 2 if fix.get("half", false) else sum) - int(fix.get("off", 0))), each]

# The hit's damage, and what catches them at 0 HP (zero_hp). In words, "" for nothing. A record that has landed before
# goes as it went then, with no second roll, unless something caught them earlier that's theirs again (freed).
static func hit_lands(ch: Dictionary, rec: Dictionary, freed := false) -> String:
	var st := _state(ch)
	var was := hit_state(ch)
	if rec.has("heal"):  # healing that goes with a hit of theirs (core/table_net.gd drained), in its place among these
		rec.merge({"was": was, "rage": true, "shape": {}, "drop": {}}, true)
		if int(rec.heal) > 0:
			heal(ch, int(rec.heal))
		rec["now"] = hit_state(ch)
		return ""
	var on := Effects.active(ch)
	var at := U.dg(st, "fxAt").duplicate(true)
	var sh := shape(ch).duplicate()
	var n := 0 if rec.get("lost", false) == true and int(was.hp) <= 0 else int(rec.dmg)
	if int(rec.get("least", 0)) > 0 and int(was.hp) > 0:  # 2014's Harm: never under 1 hit point
		n = mini(n, maxi(0, int(was.hp) + int(was.temp) - int(rec.least)))
	rec.merge({"was": was, "rage": "Rage" in on, "rests": int(U.num(st.get("rests"))), "shape": {}, "drop": {}}, true)
	damage(ch, n, rec.get("crit", false) == true)
	var fell: bool = int(was.hp) > 0 and int(hit_state(ch).hp) <= 0
	# Not killed outright, by what got past the temporary HP, as damage counts it (a review, 2026-12-22).
	var caught: bool = fell and n - int(was.temp) - int(was.hp) < int(was.max)
	var said := ""
	if caught and (int(rec.get("up", 0)) > 0 or (rec.get("tried", false) == true and not freed)):
		if int(rec.get("up", 0)) > 0:
			never_down(ch, int(rec.up))
	else:
		if str(rec.get("fired", "")) != "":
			Effects.unfire(ch, str(rec.fired))
		rec.merge({"fired": "", "up": 0, "tried": caught}, true)
		if caught:
			var z := zero_hp(ch)
			rec.fired = str(z.fired)
			rec.up = int(hit_state(ch).hp) if z.up else 0
			said = str(z.said)
	if fell and rec.has("zero") and death_state(ch) == "down":
		set_death_saves(ch, 3, 0)  # a spider's poison: stable (core/monster_saves.gd zero)
	if fell:
		rec.drop = {"on": on.filter(func(x): return not Effects.is_on(ch, x)), "at": at, "fx": U.ag(st, "downFx").duplicate(true)}
	if sh.size() and shape(ch).is_empty():
		rec.shape = sh
	rec["now"] = hit_state(ch)
	return said

# The DM took back some of a hit, or all of it: recs is that one (its dmg what's left) and every hit after it, each
# again from where the one before leaves them. 15 and 20 on 20 HP, half the first off: 13, then 0. What came in between
# stays: healing, new temporary hit points, death saves (_since). In words, what's different.
# What nobody can know stays as it was: a critical hit that was one only because they lay there, a turn they'd have had.
static func hits_again(ch: Dictionary, recs: Array) -> Array:
	var st := _state(ch)
	var end := hit_state(ch)
	var before := {"on": Effects.active(ch), "at": U.dg(st, "fxAt").duplicate(true), "fx": ItemPlay.all_on(ch).duplicate(), "shape": shape(ch).duplicate(), "prone": has_condition(ch, "Prone"), "said": [st.get("shapeDropped"), st.get("shapeEnded")]}
	var olds := recs.map(func(r): return [r.was, r.now])
	var ids := recs.map(func(r): return str(r.get("id", "")))
	var cuts := hp_cuts(ch).filter(func(x): return str(x.get("id", "")) in ids)  # a maximum they lowered: again with its hit
	if cuts.size():
		_cuts_put(ch, hp_cuts(ch).filter(func(x): return not x in cuts))
	# As before the first of them. (After a rest what a drop ended stays ended.)
	for r in recs:
		if int(r.get("rests", 0)) != int(U.num(st.get("rests"))):
			continue
		if not U.dg(r, "drop").is_empty():
			st["downRage"] = "Rage" in r.drop.on
			st["downFx"] = U.ag(r.drop, "fx")
			st.erase("downShape")
			_undrop(ch)
			_fx_back(ch, r.drop.on, r.drop.at)
		if not U.dg(r, "shape").is_empty() and shape(ch).is_empty():
			st["shape"] = (r.shape as Dictionary).duplicate()
	var w: Dictionary = olds[0][0]
	st["damage"] = int(hit_state(ch).max) - int(w.hp)  # (below 0 when the maximum has gone down since: put right at the end)
	st["tempHp"] = int(w.temp)
	st["tempFrom"] = str(w.from)
	st["deathSaves"] = {"success": int(w.success), "fail": int(w.fail)}
	var said := []
	var freed := false
	for k in recs.size():
		var rec: Dictionary = recs[k]
		if k > 0:
			_since(ch, olds[k - 1][1], olds[k][0])
			# Raging still, as the drop before it never happened: this one is resisted.
			if Effects.is_on(ch, "Rage") and rec.get("rage", true) != true:
				for p in U.ag(rec, "raw"):
					if str(p.type) in Effects.resists(ch):
						p["half"] = true
				rec.dmg = mini(int(rec.dmg), int(hit_left(U.ag(rec, "raw"), U.ag(rec, "halved"), U.dg(rec, "fix"))[0]))
		var had := str(rec.get("fired", ""))
		var z := hit_lands(ch, rec, freed)
		if z != "":
			said.append(z)
		elif had != "" and str(rec.fired) == "":
			said.append("%s is yours again" % had)
			freed = true
		for x in cuts:
			if str(x.id) == str(rec.get("id", "")):
				hp_cut(ch, str(x.id), int(x.n), str(x.get("by", "")), x.get("stay", false) == true)
				rec.now = hit_state(ch)
	_since(ch, olds[-1][1], end)
	st["damage"] = clampi(int(st.damage), 0, int(hit_state(ch).max))
	if str(st.get("tempFrom", "")) == "" or int(st.tempHp) <= 0:
		st.erase("tempFrom")
	if int(hit_state(ch).hp) <= 0:
		if not has_condition(ch, "Unconscious"):
			back_down(ch)
	else:
		undo_down(ch, false)
		if int(end.hp) > 0:  # up before this and up now: what they had, they have
			if not before.prone:
				undo_down(ch)
			_fx_back(ch, before.on, before.at)
			ItemPlay.undo_end(ch, before.fx.filter(func(r): return not r in ItemPlay.all_on(ch)))
			if shape(ch).is_empty() and before.shape.size():
				st["shape"] = before.shape
	for k in 2:  # said once: not again for a shape that was over already, nor for one that isn't over
		var key: String = ["shapeDropped", "shapeEnded"][k]
		if shape(ch).size() or before.shape.is_empty():
			if before.said[k] == null or shape(ch).size():
				st.erase(key)
			else:
				st[key] = before.said[k]
	return said

static func _fx_back(ch: Dictionary, on: Array, at: Dictionary) -> void:
	var now := Effects.active(ch)
	var raging := "Rage" in now
	for n in on:
		if not n in now:
			now.append(n)
			if at.has(n):
				_state(ch)["fxAt"] = U.dg(_state(ch), "fxAt").merged({n: at[n]}, true)
	_state(ch)["effects"] = now
	if "Rage" in now and not raging:
		rage_mind(ch, true)

# What came between two hits (a: after the first, b: before the next), for where they stand now.
static func _since(ch: Dictionary, a: Dictionary, b: Dictionary) -> void:
	var st := _state(ch)
	var now := hit_state(ch)
	var hp := int(now.hp)
	var d := int(b.hp) - int(a.hp)
	if d != 0:
		hp = maxi(0, hp + d) if d < 0 else mini(hp + d, maxi(hp, int(b.max)))
		st["damage"] = int(now.max) - hp
		if hp > 0 and int(now.hp) <= 0:
			st["deathSaves"] = {"success": 0, "fail": 0}
			undo_down(ch, false)
	elif hp <= 0 and int(b.hp) <= 0:  # death saves rolled
		set_death_saves(ch, int(now.success) + int(b.success) - int(a.success), int(now.fail) + int(b.fail) - int(a.fail))
	var temp := int(now.temp)
	if int(b.temp) > int(a.temp):  # new ones: they don't add up
		if int(b.temp) > temp:
			st["tempHp"] = int(b.temp)
			st["tempFrom"] = str(b.from)
	elif int(b.temp) < int(a.temp):  # over, or lowered by hand
		st["tempHp"] = maxi(0, temp + int(b.temp) - int(a.temp)) if int(b.temp) > 0 else 0

# Mindless Rage (Berserker 6) as a Rage starts or ends, a condition already there: "If you are charmed or
# frightened when you enter your rage, the effect is suspended for the duration of the rage" (SRD 5.1), so it's
# kept (state.rageMind) and comes back; 2024: "the condition ends on you" (SRD 5.2). In words, or "".
static func rage_mind(ch: Dictionary, on: bool) -> String:
	var st := _state(ch)
	if not on:
		var kept: Array = st.get("rageMind") if st.get("rageMind") is Array else []
		st.erase("rageMind")
		mind_on(ch, kept)
		return "%s again: Mindless Rage only held it off." % " and ".join(kept.map(func(e): return str(e.n))) if kept.size() else ""
	if not Effects.has_feature(ch, "Mindless Rage"):
		return ""
	var off := mind_conds(ch)
	if off.is_empty():
		return ""
	for e in off:
		set_condition(ch, str(e.n), false)
	var names := " and ".join(off.map(func(e): return str(e.n).to_lower()))
	if _rules(ch) == "2024":
		return "Mindless Rage: you're not %s any more." % names
	st["rageMind"] = off
	return "Mindless Rage: you're not %s while you rage." % names

# The conditions Mindless Rage is about, as they are on this character now: {n, held: the spell that holds it}.
static func mind_conds(ch: Dictionary) -> Array:
	var st := _state(ch)
	var out := []
	for n in ["Charmed", "Frightened"]:
		if has_condition(ch, n):
			var held = st.heldConds.get(n) if st.get("heldConds") is Dictionary else null
			out.append({"n": n, "held": (held as Dictionary).duplicate() if held is Dictionary else null})
	return out

# Those on again, still that spell's. In a fight, with the rounds they had (left, round, fight:
# core/table_net.gd _mind_rounds, which takes state.rageLeft from here to the turn order).
static func mind_on(ch: Dictionary, list: Array) -> void:
	for e in list:
		var n := str(e.get("n", ""))
		if n == "" or has_condition(ch, n):
			continue
		set_condition(ch, n, true)
		if not has_condition(ch, n):
			continue
		if e.get("held") is Dictionary:
			hold_cond(ch, n, str(e.held.get("spell", "")), str(e.held.get("from", "")))
		if e.has("round"):
			var st := _state(ch)
			if not (st.get("rageLeft") is Dictionary):
				st["rageLeft"] = {}
			st.rageLeft[n] = {"left": int(U.num(e.get("left"))), "round": int(U.num(e.round)), "fight": str(e.get("fight", ""))}

# A Rage that ends with the fight or by the clock (already off state.effects): what Mindless Rage held off
# is back, but not a condition that ends with the fight anyway (over). undo: rage_kept_back's. In words, or "".
static func _rage_over(ch: Dictionary, undo: Dictionary, over: bool) -> String:
	var kept = _state(ch).get("rageMind")
	if not (kept is Array) or (kept as Array).is_empty():
		return ""
	undo["rageMind"] = (kept as Array).duplicate(true)
	if over:
		_state(ch)["rageMind"] = (kept as Array).filter(func(e): return not (str(e.n) in FIGHT_CONDITIONS))
	return rage_mind(ch, false)

# That Rage is on again (Undo): held off again, but for one the player took off meanwhile.
static func _rage_kept_back(ch: Dictionary, undo: Dictionary) -> void:
	if not (undo.get("rageMind") is Array) or not Effects.is_on(ch, "Rage"):
		return
	var again: Array = (undo.rageMind as Array).filter(func(e): return has_condition(ch, str(e.n)) or str(e.n) in FIGHT_CONDITIONS)
	for e in again:
		set_condition(ch, str(e.n), false)
	if again.size():
		_state(ch)["rageMind"] = again.duplicate(true)
	_state(ch).erase("rageLeft")

# This player rolled initiative (core/table_net.gd _init_turns: once a fight). 2014's Superior Inspiration (Bard
# 20): "when you roll initiative and have no uses of Bardic Inspiration left, you regain one use"; 2024's (18):
# "you regain expended uses of Bardic Inspiration until you have two if you have fewer than that". 2024's
# Persistent Rage (Barbarian 15): "you can regain all expended uses of Rage", once a long rest: done when none is
# left, so it isn't spent on one. What came back, in words.
static func at_initiative(ch: Dictionary) -> Array:
	var said := []
	var y24 := _rules(ch) == "2024"
	for tr in trackers(ch):
		var left := int(tr.max) - int(tr.used)
		if str(tr.name) == "Bardic Inspiration" and Effects.has_feature(ch, "Superior Inspiration"):
			var want := mini(int(tr.max), 2 if y24 else 1)
			if left < want:
				set_used(ch, str(tr.key), int(tr.max) - want)
				said.append("Superior Inspiration: %s" % ("two uses of Bardic Inspiration ready" if want == 2 else "one use of Bardic Inspiration back"))
		elif str(tr.name) == "Rage" and y24 and Effects.persistent(ch) and left <= 0 and int(tr.max) > 0 and _state(ch).get("rageBack", false) != true:
			set_used(ch, str(tr.key), 0)
			_state(ch)["rageBack"] = true
			said.append("Persistent Rage: all your Rages are back (once a long rest)")
		# The monk's and the druid's (SRD section 4, 2026-12-24). 2014's Perfect Self (20): "when you roll for
		# initiative and have no ki points remaining, you regain 4 ki points". 2024's Perfect Focus (15): "you
		# regain expended Focus Points until you have 4 if you have 3 or fewer". 2024's Archdruid (20), Evergreen
		# Wild Shape: with "no uses of Wild Shape left, you regain one".
		elif _is_ki(str(tr.name)) and int(tr.max) > 0 and ((not y24 and left <= 0 and Effects.has_feature(ch, "Perfect Self")) or (y24 and left <= 3 and Effects.has_feature(ch, "Perfect Focus"))):
			set_used(ch, str(tr.key), maxi(0, int(tr.max) - 4))
			said.append("%s: %d %s ready" % ["Perfect Focus" if y24 else "Perfect Self", mini(4, int(tr.max)), "focus points" if y24 else "ki points"])
		elif str(tr.name).begins_with("Wild Shape") and y24 and left <= 0 and int(tr.max) > 0 and Effects.has_feature(ch, "Archdruid"):
			set_used(ch, str(tr.key), int(tr.max) - 1)
			said.append("Archdruid: one use of Wild Shape back")
	return said

# A monk's points by the counter's name: "Ki Points", "Ki", "Focus Points", "Monk's Focus" (as core/bonus.gd _ki).
static func _is_ki(n: String) -> bool:
	var l := n.to_lower().replace("’", "'")
	return l == "ki" or l.begins_with("ki ") or l.contains("focus point") or l.begins_with("monk's focus")

# Up from 0 HP: the Unconscious the drop gave goes; Prone stays (both years: you get up on your
# turn, with half your movement), still marked as the drop's, so a long rest or an Undo of the
# hit takes it too. all: both go (Relentless Endurance's "1 HP instead of 0", a long rest, an Undo).
static func undo_down(ch: Dictionary, all := true) -> void:
	var st := _state(ch)
	if not (st.get("downConds") is Array):
		return
	var mine: Array = st.downConds
	var gone: Array = mine if all else mine.filter(func(n): return n == "Unconscious")
	st["conditions"] = U.ag(st, "conditions").filter(func(c): return not (str(c.get("name")) in gone))
	var left := mine.filter(func(n): return not (n in gone))
	if left.is_empty():
		st.erase("downConds")
	else:
		st["downConds"] = left
	if "Prone" in gone and st.has("unseated"):
		load("res://core/steed.gd").reseat(ch)  # in the saddle again: that fall never happened

# ---------- a lowered hit point maximum (a wight's Life Drain, a vampire's bite: core/monster_saves.gd drain_of) ----------
# state.hpCuts: [{id: the hit that did it, n, by: "Wight", stay: true for 2014's clay golem, whose cut only Greater
# Restoration takes off}]. A long rest gives the others back, both years. The hit points you have stay, up to the new
# maximum; at a maximum of 0 you die (both years). The sheet never shows one under 1 (core/engine.gd).
static func hp_cuts(ch: Dictionary) -> Array:
	return U.ag(U.dg(ch, "state"), "hpCuts").filter(func(x): return x is Dictionary and int(U.num(x.get("n"))) > 0)

static func hp_cut_all(ch: Dictionary) -> int:
	return hp_cuts(ch).reduce(func(n, x): return n + int(U.num(x.n)), 0)

# The list as it's to be, the hit points kept.
static func _cuts_put(ch: Dictionary, l: Array) -> void:
	var hp0: Dictionary = Rules.compute(ch).hitPoints
	if l.is_empty():
		_state(ch).erase("hpCuts")
	else:
		_state(ch)["hpCuts"] = l
	var mx := int(Rules.compute(ch).hitPoints.max)
	if int(hp0.max) > 0 and mx != int(hp0.max):
		_state(ch)["damage"] = maxi(0, mx - mini(int(hp0.current), mx))

# Lowered by n. True: that was all of it, and they're dead.
static func hp_cut(ch: Dictionary, id: String, n: int, by: String, stay := false) -> bool:
	var was := int(Rules.compute(ch).hitPoints.max)
	if n <= 0 or was <= 0:
		return false
	_cuts_put(ch, hp_cuts(ch) + [{"id": id, "n": n, "by": by.strip_edges().substr(0, 40)}.merged({"stay": true} if stay else {})])
	if n < was:
		return false
	_state(ch)["damage"] = int(Rules.compute(ch).hitPoints.max)
	set_death_saves(ch, 0, 3)
	return true

# Those of these hits off again, or down to `left` of the first (the DM gave part of the hit back). What came back.
static func hp_uncut(ch: Dictionary, ids: Array, left := 0) -> int:
	var was := hp_cut_all(ch)
	var l := []
	for x in hp_cuts(ch):
		if not str(x.get("id", "")) in ids:
			l.append(x)
		elif left > 0:
			l.append((x as Dictionary).merged({"n": mini(left, int(U.num(x.n)))}, true))
			left = 0
	var back: int = was - l.reduce(func(n, x): return n + int(U.num(x.n)), 0)
	if back > 0:
		_cuts_put(ch, l)
	return back

# Greater Restoration: all of it back, kept for its Undo (hp_recut).
static func hp_uncut_all(ch: Dictionary) -> bool:
	var l := hp_cuts(ch)
	if l.is_empty():
		return false
	_cuts_put(ch, [])
	_state(ch)["hpCutsOff"] = l
	return true

static func hp_recut(ch: Dictionary) -> void:
	_cuts_put(ch, hp_cuts(ch) + U.ag(_state(ch), "hpCutsOff"))
	_state(ch).erase("hpCutsOff")

# Back to 0 HP by an Undo of a heal (core/table_net.gd _heal_fix_in, ui/turn_ui.gd): Unconscious
# again (Prone stayed), as the drop gave it (the review, 2026-12-15: they were at 0 HP, awake).
static func back_down(ch: Dictionary) -> void:
	var mx: int = Rules.compute(ch).hitPoints.max
	if mx > 0 and int(U.num(_state(ch).get("damage"))) >= mx and death_saves(ch).fail < 3:
		_go_down(ch)

# What stops this character moving: Grappled, Restrained, Paralyzed, Petrified, Unconscious (speed
# 0, both years), and Stunned by the 2014 rules (2024's Stunned is Incapacitated only: it can
# move). Incapacitated alone doesn't. Haste's lethargy does. The condition's name, or "".
const SPEED_ZERO := ["Grappled", "Restrained", "Paralyzed", "Petrified", "Unconscious"]

static func speed_zero(ch: Dictionary) -> String:
	var have := conditions(ch)
	for n in SPEED_ZERO + ([] if _rules(ch) == "2024" else ["Stunned"]):
		if n in have:
			return n
	# 2014 Exhaustion 5: "Speed reduced to 0" (2024's takes 5 ft. a level instead; the review, 2026-12-15).
	if _rules(ch) != "2024" and exhaustion(ch) >= 5:
		return "Exhaustion %d" % exhaustion(ch)
	# Haste's end, both years: "can't move" (SRD 5.1), "a Speed of 0" (SRD 5.2) until its next turn is
	# over (core/item_play.gd lethargy; Duet's SRD gaps, 2026-12-20, #21).
	return ItemPlay.lethargy(ch)

# How far they jump, in feet: {long, high (after 10 feet on foot), long0, high0 (standing), why: [[what changes it, by how
# much]…], leap: what gives 2024's 30 ft for 10}. Both years (SRD 5.1 p. 85, 5.2 p. 183-184): a long jump the Strength score,
# a high one 3 + its modifier, standing half of either. c: core/engine.gd compute's, a beast's Strength in its shape.
static func jumps(ch: Dictionary, c: Dictionary) -> Dictionary:
	var y24 := _rules(ch) == "2024"
	var st: Dictionary = c.abilities.str
	var dex: Dictionary = c.abilities.dex
	var why := []
	var thief: bool = Effects.has_feature(ch, "Second-Story Work")
	if thief and y24 and int(dex.score) > int(st.score):  # "using your Dexterity rather than your Strength"
		st = dex
		why.append(["Second-Story Work", "by Dexterity"])
	var out := {"long": int(st.score), "high": maxi(0, 3 + int(st.mod)), "long0": int(st.score) / 2, "high0": maxi(0, 3 + int(st.mod)) / 2, "why": why, "leap": ""}
	var shp = _state(ch).get("shape")
	if shp is Dictionary and str(shp.get("key", "")) != "":  # a frog's Standing Leap, a lion's Running Leap
		var words := JSON.stringify(load("res://core/monsters.gd").stats(str(shp.key), shape_rules(ch)).get("traits", []))
		var m := RegEx.create_from_string("(?i)long jump is up to (\\d+)[^\"]*?high jump is up to (\\d+)").search(words)
		if m != null:
			out.merge({"long": int(m.get_string(1)), "long0": int(m.get_string(1)), "high": int(m.get_string(2)), "high0": int(m.get_string(2))}, true)
		m = RegEx.create_from_string("(?i)can long jump up to (\\d+)").search(words)
		if m != null:
			out.long = int(m.get_string(1))
	var far := "Jump" if ItemPlay.has_spell(ch, "Jump") else ("Boots of Striding and Springing" if not ItemRules.wearing(ch, "Boots of Striding and Springing").is_empty() else "")
	if y24:
		out.leap = far
		return out
	# 2014: a running long jump gets longer by a modifier (Champion 7, Thief 3), and then three times as far.
	for x in [["Remarkable Athlete", int(c.abilities.str.mod)], ["Second-Story Work", int(dex.mod)]]:
		if int(x[1]) > 0 and Effects.has_feature(ch, x[0]):
			out.long += int(x[1])
			why.append([x[0], "+%d ft. running" % int(x[1])])
	if far != "":
		for k in ["long", "high", "long0", "high0"]:
			out[k] = int(out[k]) * 3
		why.append([far, "× 3"])
	return out

# No actions, bonus actions or reactions: Incapacitated, or a condition that includes it (both
# years). The condition's name, or "".
static func cant_act(ch: Dictionary) -> String:
	return cant_act_of(conditions(ch))

static func cant_act_of(conds: Array) -> String:
	for n in INCAPACITATING:
		if n in conds:
			return n
	return ""

# Any healing brings a character at 0 HP back up: the death saves are cleared.
static func heal(ch: Dictionary, amount: int) -> void:
	var st := _state(ch)
	# 2014 Wild Shape: you have the beast's hit points (kept as temporary HP, take_shape), so they
	# are what heals, up to the beast's own (the review, 2026-12-09: heals went to the druid's).
	if in_beast(ch):
		st["tempHp"] = mini(int(shape(ch).temp), int(U.num(st.get("tempHp"))) + amount)
		return
	var dmg0 := int(U.num(st.get("damage")))
	st["damage"] = maxi(0, dmg0 - amount)
	if int(st.damage) < dmg0 and st.get("deathSaves") is Dictionary:
		st["deathSaves"] = {"success": 0, "fail": 0}
	if int(st.damage) < dmg0:
		undo_down(ch, false)  # up from 0 HP: no longer Unconscious (still Prone)

# ---------- death saves (the user's pick, 2026-12-07: mockups/shots/app/death-saves-options.png) ----------
# At 0 HP, a d20 at the start of each of your turns, with no bonus: 10 or more is a success, 9 or
# less a failure; a 1 is two failures, a 20 brings you back with 1 HP. Three successes: stable (no
# more saves, still at 0 HP until healed; kept as 3 successes, 0 failures). Three failures: dead.
# Damage while stable starts the saves again.

static func death_saves(ch: Dictionary) -> Dictionary:
	var ds = _state(ch).get("deathSaves")
	if not (ds is Dictionary):
		return {"success": 0, "fail": 0}
	return {"success": clampi(int(U.num(ds.get("success"))), 0, 3), "fail": clampi(int(U.num(ds.get("fail"))), 0, 3)}

static func set_death_saves(ch: Dictionary, success: int, fail: int) -> void:
	if success >= 3 and int(death_saves(ch).success) < 3:
		_state(ch)["stableH"] = randi_range(1, 4)  # both years: not healed, 1 hit point after 1d4 hours (core/clock.gd)
	_state(ch)["deathSaves"] = {"success": clampi(success, 0, 3), "fail": clampi(fail, 0, 3)}

# Healing does nothing for the dead (both editions: "A creature that has died can't regain hit
# points until magic such as the revivify spell has restored it to life"; the user, 2026-12-16: a
# heal brought a dead player back). The reason, or "" when healing works.
const DEAD_NO_HEAL := "Dead: healing can't help. Revivify (within a minute of dying) or another spell that brings you back comes first."
static func heal_blocked(ch: Dictionary) -> String:
	return DEAD_NO_HEAL if death_state(ch) == "dead" else ""

# ---------- back from the dead (the user, 2026-12-16; my pick A with D of
# mockups/shots/app/revive-options.jpg) ----------
# The spells that bring the dead back (both editions' free rules): their hit points (1, or -1: all),
# the penalty on d20 tests they leave (one less each long rest), and how soon after dying they
# must come, in rounds (Revivify: within a minute; the others in days or years: the DM's call).
const REVIVE := {
	"Revivify": {"hp": 1, "minus": 0, "rounds": 10, "cost": "a diamond worth 300+ gp"},
	"Raise Dead": {"hp": 1, "minus": 4, "cost": "a diamond worth 500+ gp"},
	"Resurrection": {"hp": -1, "minus": 4, "cost": "a diamond worth 1,000+ gp"},
	"True Resurrection": {"hp": -1, "minus": 0, "cost": "diamonds worth 25,000+ gp"},
}

# A spell's entry in REVIVE by its name (any case), {} for one that doesn't bring the dead back.
static func revive_spell(name: String) -> Dictionary:
	for k in REVIVE:
		if str(k).to_lower() == name.strip_edges().to_lower():
			var r: Dictionary = REVIVE[k].duplicate()
			r["name"] = k
			return r
	return {}

# Back to life by `spell` (a REVIVE name; another: 1 HP): awake, still lying where they fell (Prone),
# death saves cleared, the spell's penalty on d20 tests. {} when the character isn't dead; else
# {was: [damage, successes, fails, penalty, died, exhaustion, attuned ids] (the DM's Undo, unrevive), hp, minus,
# loose: the items that lost their attunement}.
# Exhaustion: 2024, "it returns with 1 fewer level" (SRD 5.2, Dead). 2014 says nothing of it, but level 6 is
# death, and the spell "returns to life": from 6 to 5, else as it was. Attunement ends when its creature dies,
# both years (SRD 5.1, Attunement; SRD 5.2, Dead). Duet's night list, 2026-12-24.
static func revive(ch: Dictionary, spell: String) -> Dictionary:
	if death_state(ch) != "dead":
		return {}
	var r := revive_spell(spell)
	var st := _state(ch)
	var ds := death_saves(ch)
	var bound: Array = U.ag(ch, "items").filter(func(i): return i is Dictionary and U.truthy(i.get("attuned")))
	var tired := exhaustion(ch)
	var was := [int(U.num(st.get("damage"))), int(ds.success), int(ds.fail), int(U.num(st.get("backMinus"))),
		(st.get("died") as Dictionary).duplicate() if st.get("died") is Dictionary else {}, tired, bound.map(func(i): return str(i.get("id", "")))]
	for i in bound:
		i["attuned"] = false
	if tired > 0 and (_rules(ch) == "2024" or tired >= 6):
		set_exhaustion(ch, tired - 1, false)
	var mx := int(Rules.compute(ch).hitPoints.max)
	st["damage"] = 0 if int(r.get("hp", 1)) < 0 else maxi(0, mx - 1)
	st["deathSaves"] = {"success": 0, "fail": 0}
	st["tempHp"] = 0
	undo_down(ch, false)  # awake; still Prone
	st.erase("died")
	if int(r.get("minus", 0)) > 0:
		st["backMinus"] = maxi(int(U.num(st.get("backMinus"))), int(r.minus))
	return {"was": was, "hp": int(Rules.compute(ch).hitPoints.current), "minus": int(r.get("minus", 0)),
		"loose": bound.map(func(i): return str(i.get("name", "")))}

# The DM took it back: dead again, as before (was: revive's), when they died too (Revivify's minute
# doesn't start again; Codex's review, 2026-12-16). Hit points or a heal since are gone with it: the
# dead have none.
static func unrevive(ch: Dictionary, was: Array) -> void:
	if was.size() < 4:
		return
	var st := _state(ch)
	if was.size() > 6 and was[6] is Array:
		set_exhaustion(ch, int(was[5]), false)
		for id in was[6]:
			var it = item(ch, str(id))
			if it is Dictionary:
				it["attuned"] = true
	if was.size() > 4 and was[4] is Dictionary and not (was[4] as Dictionary).is_empty():
		st["died"] = (was[4] as Dictionary).duplicate()
	st["damage"] = int(was[0])
	st["deathSaves"] = {"success": clampi(int(was[1]), 0, 3), "fail": clampi(int(was[2]), 0, 3)}
	if int(was[3]) > 0:
		st["backMinus"] = int(was[3])
	else:
		st.erase("backMinus")
	var mx: int = Rules.compute(ch).hitPoints.max
	if mx > 0 and int(was[0]) >= mx:
		_go_down(ch)  # Unconscious again (and Prone, which stayed)

# Back from the dead by Raise Dead or Resurrection: the penalty on attack rolls, saving throws and
# ability checks (2024: D20 Tests) left, 0 when none.
static func back_minus(ch: Dictionary) -> int:
	return int(U.num(_state(ch).get("backMinus")))

# ---------- Divine Smite (the paladin; both years' free rules; the user, 2026-12-16: "charlie likes
# to use it with his paladin on friday nights") ----------
# 2014 (SRD 5.1, Paladin 2nd level): on a hit with a melee weapon attack, spend a spell slot: 2d8
# radiant, +1d8 for each slot level above 1st, at most 5d8; +1d8 against an undead or a fiend; no
# action. 2024 (SRD 5.2): the Divine Smite spell, a bonus action taken right after hitting with a
# melee weapon or an Unarmed Strike: 2d8, +1d8 for each slot level above 1, +1d8 against a fiend
# or an undead; Paladin's Smite (Paladin 2nd level) keeps it prepared and casts it once a long rest
# without a slot. The dice double on a critical hit. "" (can't), "2014" or "2024".
static func smite_rules(ch: Dictionary) -> String:
	if ch.is_empty():
		return ""
	var has := Effects.class_level(ch, "Paladin") >= 2
	for f in U.ag(ch, "features"):
		if f is Dictionary and str(f.get("name", "")).strip_edges().to_lower().replace("’", "'") in ["divine smite", "paladin's smite"]:
			has = true
	for sp in U.ag(ch, "spells"):
		if sp is Dictionary and str(sp.get("name", "")).strip_edges().to_lower() == "divine smite":
			has = true
	return _rules(ch) if has else ""

# Paladin 11's d8 on a hit, by the year's rules: its name for this attack, or "" (ui/sheet.gd _rider_roll
# rolls it, doubled on a critical hit). 2014 Improved Divine Smite: "Whenever you hit a creature with a
# melee weapon, the creature takes an extra 1d8 radiant damage" (SRD 5.1); 2024 Radiant Strikes: "When
# you hit a target with an attack roll using a Melee weapon or an Unarmed Strike" (SRD 5.2). Both say the
# weapon, not a melee attack, so a thrown one counts. A review, 2026-12-22: neither was rolled.
static func radiant_strikes(ch: Dictionary, a: Dictionary) -> String:
	var kind := str(a.get("kind", ""))
	var y24 := _rules(ch) == "2024"
	var nm := "Radiant Strikes" if y24 else "Improved Divine Smite"
	if ch.is_empty() or not (Effects.class_level(ch, "Paladin") >= 11 or Effects.has_feature(ch, nm)):
		return ""
	return nm if (kind == "weapon" and a.get("ranged", false) != true) or (y24 and kind == "unarmed") else ""

# The lowest d20 that's a critical hit with this attack, and what makes it so: {min, why}. A Champion's
# Improved Critical (Fighter 3: 19-20) and Superior Critical (Fighter 15: 18-20), both years: 2014 "your
# weapon attacks" (an unarmed strike is a melee weapon attack, SRD 5.1), 2024 "attack rolls with weapons
# and Unarmed Strikes". Not a spell attack. Below 20 it's a critical only if it hits: the DM's card still
# compares it with the AC, as a paralyzed target's (ui/sheet.gd rail_attack). A review, 2026-12-22.
static func crit_range(ch: Dictionary, a: Dictionary) -> Dictionary:
	if not (str(a.get("kind", "")) in ["weapon", "unarmed"]):
		return {"min": 20, "why": ""}
	var champ := 0
	for c in U.ag(ch, "classes"):
		if str(c.get("name", "")) == "Fighter" and str(c.get("subclass", "")) == "Champion":
			champ = int(U.num(c.get("level")))
	if Effects.has_feature(ch, "Superior Critical") or champ >= 15:
		return {"min": 18, "why": "Superior Critical"}
	if Effects.has_feature(ch, "Improved Critical") or champ >= 3:
		return {"min": 19, "why": "Improved Critical"}
	return {"min": 20, "why": ""}

# More weapon dice on a critical hit in melee, 2014 only (SRD 5.1): a Barbarian's Brutal Critical (9th
# level: "you can roll one additional weapon damage die when determining the extra damage for a critical
# hit with a melee attack. This increases to two additional dice at 13th level and three additional dice
# at 17th level") and a half-orc's Savage Attacks ("When you score a critical hit with a melee weapon
# attack, you can roll one of the weapon's damage dice one additional time and add it to the extra damage
# of the critical hit"). melee: not a ranged weapon, nor one thrown at range. A weapon's only (an unarmed
# strike's damage has no weapon die). 2024 has neither (its Brutal Strike is another thing). {n, why}.
# MUST_KNOW's "Not there yet" had Brutal Critical (2026-12-22).
static func crit_more(ch: Dictionary, a: Dictionary, melee: bool) -> Dictionary:
	if ch.is_empty() or _rules(ch) == "2024" or not melee or str(a.get("kind", "")) != "weapon" or a.get("ranged", false) == true:
		return {"n": 0, "why": ""}
	var bl := Effects.class_level(ch, "Barbarian")
	var brutal := 3 if bl >= 17 else (2 if bl >= 13 else (1 if bl >= 9 else 0))
	if brutal == 0:
		for f in U.ag(ch, "features"):  # a sheet with the feature and no class levels ("Brutal Critical (2 dice)")
			var n := str(f.get("name", "")) if f is Dictionary else ""
			if n.begins_with("Brutal Critical"):
				var m := RegEx.create_from_string("\\((\\d)").search(n)
				brutal = maxi(brutal, int(m.get_string(1)) if m != null else 1)
	var out := {"n": brutal, "why": "Brutal Critical" if brutal > 0 else ""}
	if Effects.has_feature(ch, "Savage Attacks"):
		out.n = int(out.n) + 1
		out.why = " and ".join([str(out.why), "Savage Attacks"].filter(func(x): return x != ""))
	return out

# The slots a smite can spend now (1st level up, one left): [{level, left, key, pact}], lowest first.
static func smite_slots(ch: Dictionary) -> Array:
	var out := []
	var slots := U.dg(ch, "spellSlots")
	for sl in std_slots(ch):
		if int(sl.level) >= 1 and int(sl.max) > int(sl.used):
			out.append({"level": int(sl.level), "left": int(sl.max) - int(sl.used), "key": "slot:%d" % int(sl.level), "pact": false})
	var pact = slots.get("pact")
	if pact is Dictionary and int(U.num(pact.get("max"))) - int(U.num(pact.get("used"))) > 0 and int(U.num(pact.get("level"))) >= 1:
		out.append({"level": int(U.num(pact.level)), "left": int(U.num(pact.max)) - int(U.num(pact.get("used"))), "key": "pact", "pact": true})
	out.sort_custom(func(a, b): return a.level < b.level or (a.level == b.level and not a.pact))
	return out

# 2024's Paladin's Smite: the one cast a long rest without a slot, still there. D&D Beyond's import
# has it as a "Divine Smite" spell with a use of its own (1 a long rest, cast from the bonus actions:
# the user's test, 2026-12-16); that use is the one counted, so the spell and the question after a
# hit share it. Without one, the character's state keeps it (smiteFree).
static func smite_free(ch: Dictionary) -> bool:
	if smite_rules(ch) != "2024" or Effects.class_level(ch, "Paladin") < 2:
		return false
	var fs := _smite_free_spell(ch)
	if not fs.is_empty():
		return int(U.num(fs.uses.get("used"))) < int(U.num(fs.uses.max))
	return not _state(ch).get("smiteFree", false)

static func _smite_free_spell(ch: Dictionary) -> Dictionary:
	for sp in U.ag(ch, "spells"):
		if sp is Dictionary and str(sp.get("name", "")).strip_edges().to_lower() == "divine smite" and sp.get("uses") is Dictionary and U.num(sp.uses.get("max")) > 0:
			return sp
	return {}

# How many d8 a smite with a slot of `level` rolls (before a critical hit doubles them).
static func smite_d8(ch: Dictionary, level: int, undead_or_fiend: bool) -> int:
	var n := 1 + maxi(1, level)
	if _rules(ch) != "2024":
		n = mini(n, 5)
	return n + (1 if undead_or_fiend else 0)

# Spends what a smite used: a slot's key (smite_slots) or "free" (2024's once a long rest). False
# when it's gone.
static func smite_spend(ch: Dictionary, key: String) -> bool:
	if key == "free":
		if not smite_free(ch):
			return false
		var fs := _smite_free_spell(ch)
		if fs.is_empty():
			_state(ch)["smiteFree"] = true
		else:
			fs.uses["used"] = int(U.num(fs.uses.get("used"))) + 1
		return true
	for o in smite_slots(ch):
		if str(o.key) == key:
			set_used(ch, key, int(U.num(_target(ch, key).get("used"))) + 1)
			return true
	return false

# What a smite just spent, in words, for its result (game night, 2027-01-01: "he didnt think that it was using his spell
# slot per smite"; and "how he got 2 bonus actions": 2014's takes none, "when you hit a creature", SRD 5.1 page 31).
static func smite_spent(ch: Dictionary, key: String, level: int) -> String:
	if key == "free":
		return "No slot: your free one, back after a long rest"
	var left := 0
	for o in smite_slots(ch):
		if str(o.key) == key:
			left = int(o.left)
	return "%s slot spent, %s left%s" % ["Pact" if key == "pact" else _nth_level(level), str(left) if left > 0 else "none", " · takes no action" if smite_rules(ch) == "2014" else ""]

# ---------- Sneak Attack (the rogue; both years' free rules) ----------
# SRD 5.1 and 5.2: once per turn (anyone's: an opportunity attack on another's turn counts anew), extra
# damage on a hit with a Finesse or a ranged weapon, of the weapon's type, with advantage on the roll,
# or with another enemy of the target (2024: an ally of yours) within 5 ft of it, not incapacitated,
# and no disadvantage on the roll. ui/sheet.gd _sneak_roll adds it to a hit.
# How many d6: one at Rogue 1, one more at each odd level (10d6 at 19). 0: not a rogue.
static func sneak_dice(ch: Dictionary) -> int:
	return (Effects.class_level(ch, "Rogue") + 1) / 2

# A weapon it works with (an attack of core/engine.gd's).
static func sneak_weapon(a: Dictionary) -> bool:
	return str(a.get("kind", "")) == "weapon" and (a.get("ranged", false) == true or str(a.get("notes", "")).contains("Finesse"))

# Whether this hit gets it: {go: "yes", "if" (rolled, shown with its condition, not sent) or "" (no),
# why: what gives it, the condition, or why not}.
#   mode: the attack roll's "adv", "dis", "" (one d20: neither, or both, which cancel out) or "?" (not
#     rolled in the app); near: an ally beside the target ("" none), null: can't be known (no table,
#     nobody aimed at); used: "" (not yet this turn), "yes", or "ask" (the hit before isn't settled).
static func sneak_now(mode: String, near, used: String) -> Dictionary:
	if used == "yes":
		return {"go": "", "why": "used this turn already"}
	if mode == "dis":
		return {"go": "", "why": "you had disadvantage"}
	var out := {"go": "yes", "why": "advantage"}
	if mode != "adv":
		var ifs := ["you had advantage"] if mode == "?" else []
		if near == null:
			out = {"go": "if", "why": " or ".join(ifs + ["an ally is within 5 ft of it"])}
		elif str(near) != "":
			out.why = "%s is beside it" % near
		elif ifs.size():
			out = {"go": "if", "why": ifs[0]}
		else:
			return {"go": "", "why": "it needs advantage, or an ally within 5 ft of your target"}
	if used == "ask":
		out = {"go": "if", "why": "your hit before this one missed" + ("" if out.go == "yes" else ", and " + str(out.why))}
	return out

# "" (above 0 HP), "down" (rolling death saves), "stable" or "dead". Exhaustion 6 is death too,
# whatever the hit points (SRD 5.1: level 6 "Death"; SRD 5.2: "You die if your Exhaustion level is
# 6"; a review, 2026-12-22).
static func death_state(ch: Dictionary) -> String:
	if not ch.is_empty() and exhaustion(ch) >= 6:
		return "dead"
	if ch.is_empty() or int(Rules.compute(ch).hitPoints.current) > 0:
		return ""
	var ds := death_saves(ch)
	if int(ds.fail) >= 3:
		return "dead"
	if int(ds.success) >= 3:
		return "stable"
	return "down"

# A death save rolled (d: the d20 kept). Returns {d, said ("a success", "two fails", "up with 1 HP"…),
# success, fail, state}. minus: off the roll (d20_effects: 2024's Exhaustion, −2 a level; Raise Dead's
# −4; Duet's SRD check, 2026-12-17): 10 or more after it succeeds, the 1 and the 20 are the die's own.
# plus: Bless's d4 (a death save is a saving throw, both years; Duet's six-area check, 2026-12-17).
static func death_save(ch: Dictionary, d: int, minus := 0, minus_why := "", plus := 0, plus_why := "Bless") -> Dictionary:
	var ds := death_saves(ch)
	var said := ""
	# Periapt of Wound Closure: 2014, you stabilize at the start of your turn; 2024, a roll of 9 or
	# lower becomes a 10.
	var periapt := not ItemRules.wearing(ch, "Periapt of Wound Closure").is_empty()
	if periapt and _rules(ch) != "2024":
		set_death_saves(ch, 3, 0)
		return {"d": d, "said": "stable (Periapt of Wound Closure)", "success": 3, "fail": 0, "state": death_state(ch)}
	var pre := ""
	var tot := d - maxi(0, minus) + maxi(0, plus)
	if (minus > 0 or plus > 0) and d > 1 and d < 20:
		pre = "%d%s%s = %d: " % [d, (" − %d %s" % [minus, minus_why if minus_why != "" else "exhaustion"]) if minus > 0 else "",
			(" + %d %s" % [plus, plus_why]) if plus > 0 else "", tot]
	if periapt and tot <= 9 and d < 20:
		pre = "%d made a 10 by the Periapt of Wound Closure: " % tot
		d = 10
		tot = 10
	if d >= 18 and d < 20 and defies_death(ch):
		heal(ch, 1)
		pre = ""
		said = "up with 1 HP (Defy Death: %d counts as 20)" % d
	elif d >= 20:
		heal(ch, 1)
		said = "up with 1 HP"
	elif d <= 1:
		set_death_saves(ch, ds.success, ds.fail + 2)
		said = "two fails"
	elif tot >= 10:
		# The third success: stable, and the failures are cleared (both editions).
		set_death_saves(ch, ds.success + 1, ds.fail if ds.success + 1 < 3 else 0)
		said = "a success"
	else:
		set_death_saves(ch, ds.success, ds.fail + 1)
		said = "a fail"
	var now := death_saves(ch)
	var st := death_state(ch)
	if st == "stable":
		said += ": stable"
	elif st == "dead":
		said += ": dead"
	said = pre + said
	return {"d": d, "said": said, "success": now.success, "fail": now.fail, "state": st}

# 2024's Champion 18, Survivor (SRD 5.2): "Defy Death. You have Advantage on Death Saving Throws. Moreover, when
# you roll 18-20 on a Death Saving Throw, you gain the benefit of rolling a 20 on it" (the advantage: d20_effects).
static func defies_death(ch: Dictionary) -> bool:
	return _rules(ch) == "2024" and Effects.has_feature(ch, "Survivor")

# What a death save adds: the character's bonuses to every saving throw (core/engine.gd all_saves: a Cloak or
# Ring of Protection, a Stone of Good Luck, an Aura of Protection, a Monk 14's proficiency) and Bless's d4
# (b4, rolled; 0: not blessed). It's a saving throw "aided only by spells and features that improve your
# chances of succeeding on a saving throw" (SRD 5.1; Duet's night list, 2026-12-24). {n, why}
static func death_plus(ch: Dictionary, b4 := 0) -> Dictionary:
	var n := b4
	var why := ["Bless"] if b4 > 0 else []
	for p in Rules.all_saves(ch):
		n += int(p.value)
		why.append(str(p.label))
	return {"n": n, "why": " and ".join(why) if why.size() < 3 else ", ".join(why.slice(0, -1)) + " and " + str(why[-1])}

# "2 successes, 1 fail", for the history and the DM.
static func death_count(success: int, fail: int) -> String:
	return "%d success%s, %d fail%s" % [success, "" if success == 1 else "es", fail, "" if fail == 1 else "s"]

static func set_temp(ch: Dictionary, amount: int) -> void:
	_state(ch)["tempHp"] = maxi(0, amount)
	_state(ch).erase("tempFrom")

# Temporary hit points don't add up: the higher of the two stays (both editions). True when they
# went up. from: what they end with (a Potion of Heroism's hour: its record's key, core/item_play.gd _conds_after).
static func give_temp(ch: Dictionary, amount: int, from := "") -> bool:
	var st := _state(ch)
	if amount <= int(U.num(st.get("tempHp"))):
		return false
	st["tempHp"] = amount
	st.erase("tempFrom")
	if from != "":
		st["tempFrom"] = from
	return true

# Damage of a type after this character's immunities, resistances and vulnerabilities, as a hit
# from the DM works it out (core/table_net.gd take_hit): [n, note], the note "resistant to fire"
# or "".
# magic: the hit is magical (a spell, a monster's Magic Weapons); 2014's Armor of Invulnerability
# halves only damage that isn't ("Nonmagical Damage" among the resistances).
# shot: resistant to this attack's damage, whatever its type. how: filled in with what was done to it (none, less, half,
# twice), to do it again to another number (core/table_net.gd _fix_part). how.unsure going in: nobody said whether it's
# magical (a number typed by hand), so an immunity to nonmagical damage only halves it, and says so.
static func after_defenses(ch: Dictionary, n: int, type: String, magic := false, shot := false, how := {}) -> Array:
	var ty := type.strip_edges().capitalize()
	var all: String = "Petrified" if has_condition(ch, "Petrified") else ItemPlay.resist_all(ch)
	if ty == "":
		how["half"] = all != ""
		return [n / 2, "resistant to all damage (%s)" % all] if all != "" else [n, ""]
	var def: Dictionary = Rules.compute(ch).get("defenses", {})
	var proof: bool = not magic and "Nonmagical Damage" in def.get("immunities", [])  # 2014's Armor of Invulnerability, its 10 minutes
	if proof and how.get("unsure", false) != true:
		how["none"] = true
		return [0, "immune to nonmagical damage"]
	if ty in def.get("immunities", []) or (ty == "Poison" and _rules(ch) != "2024" and has_condition(ch, "Petrified")):  # 2014's stone: "immune to poison"
		how["none"] = true
		return [0, "immune to " + ty.to_lower()]
	if ty == "Thunder" and _state(ch).get("hushed", false):  # "Any creature … entirely inside the sphere is immune to thunder damage"
		how["none"] = true
		return [0, "immune to thunder: inside a Silence"]
	# Damage cut by a roll first (2024's Ring of Warmth: cold 2d8 less), then resistance (the rules' order).
	var cut := ""
	for r in def.get("reduce", []):
		if str(r.get("type", "")) == ty and str(r.get("dice", "")) != "":
			var rr := roll(str(r.dice))
			n = maxi(0, n - int(rr.total))
			how["less"] = int(how.get("less", 0)) + int(rr.total)
			cut = "%s: %s less" % [str(r.get("from", "")), rr.text]
	# Resistance, then vulnerability: both count when both are there (SRD 5.1 and 5.2: "Resistance and
	# then vulnerability are applied after all other modifiers"; Codex's SRD check, 2026-12-17: a
	# resistance stopped the vulnerability). Each counts once, however many give it.
	var said := [cut] if cut != "" else []
	if ty in def.get("resistances", []) or all != "" or shot:
		n = n / 2
		said.append("resistant to " + ty.to_lower())
	elif not magic and "Nonmagical Damage" in def.get("resistances", []):
		n = n / 2
		said.append("resistant to nonmagical damage" + (": none at all if it isn't magical" if proof else ""))
	elif not magic and ("Nonmagical " + ty) in def.get("resistances", []):  # 2014's Stoneskin: nonmagical bludgeoning…
		n = n / 2
		said.append("resistant to nonmagical " + ty.to_lower())
	how["half"] = said.any(func(x): return str(x).begins_with("resistant"))
	if ty in def.get("vulnerabilities", []):
		n = n * 2
		how["twice"] = true
		said.append("vulnerable to " + ty.to_lower())
	return [n, "; ".join(said)]

# 2024's Resistance on them: what it takes off damage of its type, rolled, "only once per turn" (in a fight; net is
# the table). 0: nothing. Before resistance halves it, as every other cut. Not in after_defenses: the HP pad asks
# that one while a number is typed.
static func resisted(ch: Dictionary, n: int, type: String, net = null) -> int:
	var r: Dictionary = ItemPlay.chosen(ch, "Resistance", type) if n > 0 and type != "" else {}
	if r.is_empty():
		return 0
	if net != null and not net.fight.is_empty():
		var now := "%s:%d:%s" % [str(net.fight.get("id", "")), int(net.fight.get("round", 0)), str(net.fight.get("cur", ""))]
		if str(r.get("cut", "")) == now:
			return 0
		r["cut"] = now
	return mini(n, int(roll("1d4").total))

# What an attack of this character's is made of, sent with it (r.wm; core/monsters.gd after_defences): "spell",
# "magic", "silvered", "adamantine", "plain", or "" when the app can't tell.
static func weapon_stuff(ch: Dictionary, a: Dictionary) -> String:
	if str(a.get("kind", "")) == "spell":
		return "spell"
	# (Magic Weapon: the one it's on says so itself, core/engine.gd; every one when the app doesn't know which.)
	if str(a.get("kind", "")) == "weapon" and not a.has("beast") and (concentration(ch) == "Elemental Weapon" or (concentration(ch) == "Magic Weapon" and not ItemPlay.placed(ch, "Magic Weapon"))):
		return "magic"
	return str(a.get("stuff", ""))

# Evasion (2014: Monk 7, Rogue 7, a Hunter's Superior Hunter's Defense; 2024: Monk 7, Rogue 7), on a save
# of ab for half damage (half: its damage is halved on a success): "When you are subjected to an effect
# that allows you to make a Dexterity saving throw to take only half damage, you instead take no damage
# if you succeed on the saving throw, and only half damage if you fail" (SRD 5.1 and 5.2); 2024: not
# while Incapacitated. "Evasion" when it counts, else "". A review, 2026-12-22: a made save took half.
static func evasion(ch: Dictionary, ab: String, half: bool) -> String:
	if ab != "dex" or not half or not Effects.has_feature(ch, "Evasion"):
		return ""
	if _rules(ch) == "2024" and cant_act(ch) != "":
		return ""
	return "Evasion"

# A hit's parts of their own damage type (ui/sheet.gd _rider_add): [{n, type}], of its dmg, each n over 0,
# at most one a damage type; [] for a hit without them (an older device's, which reads as before). The
# DM's card (ui/hit_card.gd _defended) and core/table_net.gd take_hit put each through the defences
# on its own.
static func hit_parts(h: Dictionary) -> Array:
	var out := []
	if not (h.get("parts") is Array):
		return out
	var room := int(h.get("dmg", 0))  # never more than the damage they're part of
	for p in h.parts:
		if p is Dictionary and int(p.get("n", 0)) > 0 and int(p.n) <= room and str(p.get("type", "")).strip_edges() != "" and out.size() < DAMAGE_TYPES.size():
			out.append({"n": int(p.n), "type": str(p.type).strip_edges().to_lower().substr(0, 16)})
			room -= int(p.n)
	return out

# The type of what's left of a hit beside its parts: a monster's "piercing and fire" with fire among them is
# "piercing" (ui/dm_card.gd hit_dmg; an older device's hit has no parts, and keeps both words).
static func own_type(h: Dictionary, parts: Array) -> String:
	var ty := str(h.get("type", "")).strip_edges()
	if parts.is_empty() or not ty.contains(" and "):
		return ty
	return " and ".join(Array(ty.split(" and ")).filter(func(w): return not parts.any(func(p): return str(p.type) == str(w).strip_edges().to_lower())))

static func parts_sum(parts: Array) -> int:
	var n := 0
	for p in parts:
		n += int(p.n)
	return n

# The damage types a hit can have, for the pickers (the HP pad, the DM's Hurt or heal).
const DAMAGE_TYPES := ["Acid", "Bludgeoning", "Cold", "Fire", "Force", "Lightning", "Necrotic", "Piercing", "Poison", "Psychic", "Radiant", "Slashing", "Thunder"]

# ---------- Hit Dice (a short rest) ----------
# A class's hit die: the file's, or the free rules' for its class when the file has none (the laptop's
# Kheldar, 2026-12-21: a Barbarian with no hit die in the file showed "3 of 3 d0", and a short rest
# offered no d12s). The same dice in 2014 and 2024. 0: a class the free rules don't have, with none.
const CLASS_DIE := {"barbarian": 12, "fighter": 10, "paladin": 10, "ranger": 10, "bard": 8, "cleric": 8, "druid": 8,
	"monk": 8, "rogue": 8, "warlock": 8, "sorcerer": 6, "wizard": 6}

static func class_die(c: Dictionary) -> int:
	var d := int(U.num(c.get("hitDie")))
	if d > 0:
		return d
	return int(CLASS_DIE.get(str(U.orv(c.get("name"), "")).strip_edges().to_lower(), 0))

# The Hit Dice left by die size, largest first: [{die, left, total}].
static func hit_dice(ch: Dictionary) -> Array:
	var by := {}
	for c in U.ag(ch, "classes"):
		var d := class_die(c)
		if d <= 0:
			continue
		var e: Array = by.get(d, [0, 0])
		by[d] = [e[0] + maxi(0, int(U.num(c.get("level"))) - int(U.num(c.get("hitDiceUsed")))), e[1] + int(U.num(c.get("level")))]
	var out := []
	for d in by:
		out.append({"die": d, "left": by[d][0], "total": by[d][1]})
	out.sort_custom(func(a, b): return a.die > b.die)
	return out

# Marks n Hit Dice of a size spent (n < 0 gives them back: an Undo). Returns how many it marked.
static func spend_hit_dice(ch: Dictionary, die: int, n: int) -> int:
	var done := 0
	for c in U.ag(ch, "classes"):
		if class_die(c) != die:
			continue
		var used := int(U.num(c.get("hitDiceUsed")))
		var lv := int(U.num(c.get("level")))
		var k := mini(n - done, lv - used) if n > 0 else -mini(-n - done, used)
		c["hitDiceUsed"] = used + k
		done += absi(k)
		if done >= absi(n):
			break
	return done

# What one Hit Die gives back: the die plus the Constitution modifier. 2024 at least 1 (SRD 5.2:
# "You regain Hit Points equal to the total (minimum of 1 Hit Point)"; Duet's SRD night list,
# 2026-12-21, #2: a 1 with CON -1 gave 0); 2014 at least 0 (SRD 5.1 names no minimum: never a loss).
static func hit_die_hp(ch: Dictionary, rolled: int, die := 0) -> int:
	return hit_dice_hp(ch, rolled, 1, die)

# Hit Dice rolled with real dice (ui/sheet.gd "I rolled"): their total for n dice. 2024's minimum is
# per die, so at least n: exact for one die, or with CON 0 and up (every die gives 1 or more then).
# The Periapt of Wound Closure doubles it too (it was left out of real dice). die: its size: 2024's Potion of
# Vitality gives the most it can roll.
static func hit_dice_hp(ch: Dictionary, total: int, n: int, die := 0) -> int:
	if die > 0 and ItemPlay.full_dice(ch):
		total = n * die
	var con := int(Rules.compute(ch).abilities.get("con", {}).get("mod", 0))
	var hp := maxi(n if Edition.is_2024(ch) else 0, total + n * con)
	if not ItemRules.wearing(ch, "Periapt of Wound Closure").is_empty():
		hp *= 2  # both years: "double the number of hit points it restores"
	return hp

# ---------- Wild Shape (a druid) ----------
# The druid's level (0: not a druid) and whether they're of the Circle of the Moon.
static func druid_level(ch: Dictionary) -> int:
	for c in U.ag(ch, "classes"):
		if str(c.get("name", "")) == "Druid":
			return int(U.num(c.get("level")))
	return 0

static func moon_druid(ch: Dictionary) -> bool:
	for c in U.ag(ch, "classes"):
		if str(c.get("name", "")) == "Druid" and c.get("subclass") != null and "Moon" in str(c.subclass):
			return true
	return false

# The highest challenge rating a druid may take and what speeds the beast may not have:
# {cr, no_fly, no_swim}. 2014: level 2 CR 1/4 (no flying or swimming), 4 CR 1/2 (no flying), 8 CR 1;
# the Moon's Combat Wild Shape CR 1 from level 2, then level / 3 from 6. 2024: the same steps, but
# swimming is fine from level 2; the Moon's Circle Forms CR level / 3 from 3.
static func wild_limits(ch: Dictionary) -> Dictionary:
	var lv := druid_level(ch)
	var r2024 := _rules(ch) == "2024"
	var cr := 0.25 if lv >= 2 else 0.0
	if lv >= 4:
		cr = 0.5
	if lv >= 8:
		cr = 1.0
	if moon_druid(ch):
		if r2024 and lv >= 3:
			cr = maxf(cr, float(lv / 3))
		elif not r2024 and lv >= 2:
			cr = maxf(1.0, float(lv / 3) if lv >= 6 else 1.0)
	return {"cr": cr, "no_fly": lv < 8, "no_swim": lv < 4 and not r2024}

# The free rules' beasts this druid may become, the most hit points first: [{key, name, cr, hp}].
static func wild_beasts(ch: Dictionary) -> Array:
	var lim := wild_limits(ch)
	var out := []
	var all: Dictionary = load("res://core/monsters.gd").all(_rules(ch))  # the sheet's year's beasts only
	for k in all:
		var m = all[k]
		# Beasts, not swarms of them ("swarm of Tiny beasts": not a form Wild Shape takes).
		if not (m is Dictionary) or str(m.get("type", "")).to_lower() != "beast":
			continue
		if float(m.get("cr", 99)) > float(lim.cr):
			continue
		var sp := str(m.get("speed", "")).to_lower()
		if (lim.no_fly and "fly" in sp) or (lim.no_swim and "swim" in sp):
			continue
		var sw := beast_speeds(m)
		# A water beast (the Land / Water chips, ui/wild_shape.gd): it swims faster than it walks.
		out.append({"key": str(k), "name": str(m.get("name", k)), "cr": float(m.get("cr", 0)), "hp": int(m.get("hp", 1)),
			"water": int(sw.get("swim", 0)) > int(sw.get("walk", 0))})
	out.sort_custom(func(a, b): return a.hp > b.hp or (a.hp == b.hp and a.name < b.name))
	return out

# 2024: how many Beast forms a druid knows (SRD 5.2, page 42: 4, from level 4 it's 6, from 8 it's 8). 0: the rules don't
# count them (2014: any beast you've seen).
static func forms_known(ch: Dictionary) -> int:
	var lv := druid_level(ch)
	return 0 if _rules(ch) != "2024" or lv < 2 else (4 if lv < 4 else (6 if lv < 8 else 8))

const FORMS_GOOD := ["rat", "riding-horse", "spider", "wolf"]  # "are recommended", the same page

# The forms they picked (ui/wild_shape.gd), as wild_beasts has them. None picked yet: [], and every beast allowed shows.
static func forms(ch: Dictionary) -> Array:
	if forms_known(ch) == 0:
		return []
	var mine := U.ag(U.dg(ch, "state"), "forms")
	return wild_beasts(ch).filter(func(b): return b.key in mine)

# One more, or one less. False: they know as many as they can already.
static func set_form(ch: Dictionary, key: String, on: bool) -> bool:
	var mine := forms(ch).map(func(b): return b.key).filter(func(k): return k != key)
	if on and mine.size() >= forms_known(ch):
		return false
	_state(ch)["forms"] = mine + ([key] if on else [])
	return true

# A stat block's speeds: "40 ft., climb 30 ft." → {walk: 40, climb: 30}.
static func beast_speeds(m: Dictionary) -> Dictionary:
	var out := {}
	var sp := str(m.get("speed", "")).to_lower()
	var w := RegEx.create_from_string("^\\s*(\\d+)").search(sp)
	out["walk"] = int(w.get_string(1)) if w != null else 0
	for r in RegEx.create_from_string("(fly|swim|climb|burrow)\\s+(\\d+)").search_all(sp):
		out[r.get_string(1)] = int(r.get_string(2))
	return out

# What taking the shape gives: 2024, temporary HP of the druid's level (three times it for the
# Moon); 2014, the beast's own hit points, which the app keeps as temporary HP: damage takes them
# first and what's left over carries on to yours, as the 2014 rule has it.
static func wild_temp(ch: Dictionary, beast_hp: int) -> int:
	if _rules(ch) == "2024":
		return druid_level(ch) * (3 if moon_druid(ch) else 1)
	return beast_hp

# The Wild Shape use (the sheet's resource): its tracker key, or "".
static func wild_key(ch: Dictionary) -> String:
	for tr in trackers(ch):
		if str(tr.name).begins_with("Wild Shape"):
			return str(tr.key)
	return ""

# The shape you're in ({} when none): {key, name, temp: what it gave}.
# In a 2014 beast shape with its hit points still standing: heals go to the beast's (heal).
static func in_beast(ch: Dictionary) -> bool:
	var sh := shape(ch)
	return not sh.is_empty() and int(sh.get("temp", 0)) > 0 and shape_rules(ch) != "2024" and int(U.num(_state(ch).get("tempHp"))) > 0

# The edition the shape you're in was taken under (the DM may change the table's mid-shape: its
# hit points keep their own rules), else the sheet's now.
static func shape_rules(ch: Dictionary) -> String:
	return str(shape(ch).get("rules", _rules(ch)))

# The hit points a heal can raise: yours, plus the beast's in a 2014 beast shape (for "+N HP" lines).
static func heal_pool(ch: Dictionary) -> int:
	var hp: Dictionary = Rules.compute(ch).hitPoints
	return int(hp.current) + (int(hp.temp) if in_beast(ch) else 0)

static func shape(ch: Dictionary) -> Dictionary:
	var s = _state(ch).get("shape")
	return s if s is Dictionary else {}

# The Wild Shape uses left, or -1 when they aren't counted: a sheet with no counter (typed in by
# hand, or one with no maximum), or a 2014 druid 20 ("Archdruid: you can use your Wild Shape an
# unlimited number of times", SRD 5.1; 2024's Archdruid only gives one back at initiative, SRD 5.2).
static func wild_left(ch: Dictionary) -> int:
	if druid_level(ch) >= 20 and _rules(ch) != "2024":
		return -1
	var k := wild_key(ch)
	for tr in trackers(ch):
		if k != "" and str(tr.key) == k and int(tr.max) > 0:
			return maxi(0, int(tr.max) - int(tr.used))
	return -1

# Take a beast's shape: one Wild Shape use (when the sheet has them) and its temporary HP.
# Returns the temporary HP it gave (0: you had as many or more already), or -1 with none left: no
# shape (both years: twice, back on a rest; Duet's SRD gaps, 2026-12-20, #10: it was taken anyway,
# the counter at its max, a free bear's worth of HP).
# counted: refuse with none left (in a fight). Outside one the app counts and never stops anyone
# (MUST_KNOW §3: a used-up feature shows greyed but stays tappable): false takes it, nothing spent.
static func take_shape(ch: Dictionary, key: String, name: String, beast_hp: int, counted := true) -> int:
	if wild_left(ch) == 0 and counted:
		return -1
	var k := wild_key(ch)
	if k != "":
		for tr in trackers(ch):
			if str(tr.key) == k:
				set_used(ch, k, int(tr.used) + 1)
	var n := wild_temp(ch, beast_hp)
	var gave := n if give_temp(ch, n) else 0
	# The edition it was taken under goes with it: the DM may change the table's mid-shape
	# (core/table_net.gd _sync_edition), and the HP it gave follow the rules they came by.
	_state(ch)["shape"] = {"key": key, "name": name, "temp": gave, "rules": _rules(ch)}
	return gave

# Back to your own shape. 2014: the beast's hit points still left go with it; 2024: the temporary
# HP stay (the edition the shape was taken under). Returns how many went.
static func leave_shape(ch: Dictionary) -> int:
	var sh := shape(ch)
	_state(ch).erase("shape")
	if sh.is_empty() or str(sh.get("rules", _rules(ch))) == "2024":  # shape_rules, read before it went
		return 0
	var st := _state(ch)
	var temp := int(U.num(st.get("tempHp")))
	var gone := mini(temp, int(sh.get("temp", 0)))
	st["tempHp"] = temp - gone
	return gone

# Wild Shape ends when you can't keep it (Duet's SRD gaps, 2026-12-20, #26: a druid put to Sleep stayed
# a bear, its hit points standing): 2014, "you automatically revert if you fall unconscious, drop to 0
# hit points, or die" (SRD 5.1); 2024, you stay in the form until you "have the Incapacitated
# condition, or die" (SRD 5.2; Paralyzed, Petrified, Stunned and Unconscious include it). by: the
# condition just put on. Back in your own shape as Leave puts you (leave_shape), marked shapeEnded for
# the sheet to say once (ui/sheet.gd _shape_ended_line; shapeDropped says the beast's hit points ran
# out). Returns the shape that ended ({}: none).
static func _shape_ends(ch: Dictionary, by: String) -> Dictionary:
	var sh := shape(ch)
	if sh.is_empty() or not (by == "Unconscious" or (shape_rules(ch) == "2024" and by in INCAPACITATING)):
		return {}
	leave_shape(ch)
	_state(ch)["shapeEnded"] = {"name": str(sh.get("name", "")), "by": by}
	return sh

# The ordinary spell slots by level, with the ones made on top of a full level (core/slots_back.gd: a sorcerer's
# points, a 2024 druid's Wild Shapes; state.slotsMade {"3": 1}), gone after a long rest. ch.spellSlots keeps the
# character's own numbers, so a level-up and a refresh never count them. [{level, max, used, made}], those with any.
static func std_slots(ch: Dictionary) -> Array:
	var made := U.dg(U.dg(ch, "state"), "slotsMade")
	var by := {}
	for s in U.ag(U.dg(ch, "spellSlots"), "standard"):
		by[int(U.num(s.get("level")))] = [int(U.num(s.get("max"))), int(U.num(s.get("used")))]
	for k in made:
		if not by.has(int(str(k))):
			by[int(str(k))] = [0, 0]
	var out := []
	for lv in by:
		var more := int(U.num(made.get(str(lv))))
		if int(by[lv][0]) + more > 0:
			out.append({"level": lv, "max": int(by[lv][0]) + more, "used": int(by[lv][1]), "made": more})
	out.sort_custom(func(a, b): return int(a.level) < int(b.level))
	return out

# New slot numbers (a refresh from D&D Beyond, a level-up): what was spent of the old ones (spellSlots.standard)
# stays spent, up to the new maximum and the slots made on top; so does a made slot of a level with none of its own.
# (The review, 2026-12-25: a made slot already cast came back.)
static func keep_spent(ch: Dictionary, old: Array) -> void:
	var made := U.dg(U.dg(ch, "state"), "slotsMade")
	for o in old:
		var lv := int(U.num(o.get("level")))
		var more := int(U.num(made.get(str(lv))))
		var s = null
		for x in U.ag(U.dg(ch, "spellSlots"), "standard"):
			if int(U.num(x.get("level"))) == lv:
				s = x
		if s == null and more > 0:
			s = _target(ch, "slot:%d" % lv)
		if s != null:
			s["used"] = mini(int(U.num(o.get("used"))), int(U.num(s.get("max"))) + more)

# Every tracker with uses, in the order the sheet shows them. Each entry:
# {key, name, sub, max, used, reset, kind}. `key` finds it again for set_used().
static func trackers(ch: Dictionary) -> Array:
	var out := []
	var slots := U.dg(ch, "spellSlots")
	var pact = slots.get("pact")
	if pact is Dictionary and U.num(pact.get("max")) > 0:
		out.append({"key": "pact", "name": "Pact slots · lv %d" % int(U.num(pact.level)), "max": int(U.num(pact.max)),
			"used": int(U.num(pact.get("used"))), "reset": "short", "kind": "slot"})
	for s in std_slots(ch):
		out.append({"key": "slot:%d" % int(s.level), "name": "Level %d slots" % int(s.level), "max": int(s.max), "used": int(s.used), "reset": "long", "kind": "slot"})
	var res := U.ag(ch, "resources")
	var abil = null  # worked out once, for a counter that follows an ability (the wizard's fill-ins)
	for i in res.size():
		var r: Dictionary = res[i]
		var mx := int(U.num(r.get("max")))
		var from := str(r.get("maxFrom", ""))
		# 2014's Divine Sense: "1 + your Charisma modifier". By its name: its number was written down as the level was taken, and
		# stayed when Charisma changed.
		var plus := 0
		if from == "" and str(r.get("name")) == "Divine Sense":
			from = "cha"
			plus = 1
		if from == "prof":
			var lv := 0
			for c in U.ag(ch, "classes"):
				lv += int(U.num(c.get("level")))
			mx = U.prof_bonus(lv)
		elif from in Rules.ABILS:
			if abil == null:
				abil = Rules.compute(ch).abilities
			mx = maxi(1, plus + int(abil[from].mod))
		out.append({"key": "res:%d" % i, "name": str(r.get("name")), "max": mx, "used": mini(int(U.num(r.get("used"))), mx),
			"reset": str(r.get("reset", "long")), "kind": "resource"})
	var spells := U.ag(ch, "spells")
	for i in spells.size():
		var u = spells[i].get("uses")
		if u is Dictionary and U.num(u.get("max")) > 0:
			out.append({"key": "spell:%d" % i, "name": str(spells[i].get("name")), "sub": str(spells[i].get("source", "")),
				"max": int(U.num(u.max)), "used": int(U.num(u.get("used"))), "reset": str(u.get("reset", "long")), "kind": "spell"})
	return out

static func _target(ch: Dictionary, key: String):
	var parts := key.split(":")
	match parts[0]:
		"pact":
			return U.dg(ch, "spellSlots").get("pact")
		"slot":
			for s in U.ag(U.dg(ch, "spellSlots"), "standard"):
				if int(U.num(s.level)) == int(parts[1]):
					return s
			if int(U.num(U.dg(U.dg(ch, "state"), "slotsMade").get(parts[1]))) > 0:  # a level with none of its own: a slot made
				if not (ch.get("spellSlots") is Dictionary):
					ch["spellSlots"] = {"pact": null, "standard": []}
				ch.spellSlots.get_or_add("standard", []).append({"level": int(parts[1]), "max": 0, "used": 0})
				return ch.spellSlots.standard.back()
		"res":
			return U.ag(ch, "resources")[int(parts[1])]
		"spell":
			return U.ag(ch, "spells")[int(parts[1])].get("uses")
	return null

static func set_used(ch: Dictionary, key: String, used: int) -> void:
	var t = _target(ch, key)
	if t is Dictionary:
		var made := int(U.num(U.dg(U.dg(ch, "state"), "slotsMade").get(key.trim_prefix("slot:")))) if key.begins_with("slot:") else 0
		t["used"] = clampi(used, 0, int(U.num(t.get("max"))) + made)

# No rest in a fight (SRD 5.1 and 5.2: a short rest is an hour of downtime, a long rest 8 hours,
# and fighting interrupts them; the user, 2026-12-13: "a player can not long rest or short rest
# during combat"). The sheet's Rest (ui/sheet.gd _no_rest) and the agent's (core/agent_desk.gd) say it.
# Why this character can't start a rest now, or "" (a fight is NO_REST's). Both years: the dead don't rest (one
# dead of Exhaustion 6 with hit points left got up after a long rest), and a long rest needs at least 1 hit point.
# 2024: "To start a Short Rest, you must have at least 1 Hit Point". 2014 asks it only of the long one, so there a
# character at 0 can spend Hit Dice (the user, 2026-12-24; docs/srd-rulings.md).
const NO_LONG_REST := "At 0 hit points there's no long rest: you need at least 1 hit point to start one. Be stabilized and healed first (a stable character at 0 HP gets 1 HP back after 1d4 hours: the DM can give it)."
const NO_SHORT_REST := "At 0 hit points there's no short rest: you need at least 1 hit point to start one. Be stabilized and healed first (a stable character at 0 HP gets 1 HP back after 1d4 hours: the DM can give it)."
const DEAD_NO_REST := "Dead: a rest can't help. Revivify (within a minute of dying) or another spell that brings you back comes first."

static func rest_blocked(ch: Dictionary, long: bool) -> String:
	if death_state(ch) == "dead":
		return DEAD_NO_REST
	var hp: Dictionary = Rules.compute(ch).hitPoints
	if int(hp.max) <= 0 or int(hp.current) > 0:  # no hit points set up yet (max 0) isn't "at 0"
		return ""
	if long:
		return NO_LONG_REST
	return NO_SHORT_REST if _rules(ch) == "2024" else ""

const NO_REST := "Not during a fight. A short rest takes an hour and a long rest 8 hours, with no fighting: rest when the fight is over."

# 2024's uses that come back one at a time on a short rest, all on a long rest (SRD 5.2: "You regain
# one of its expended uses when you finish a Short Rest": the Cleric's and Paladin's Channel
# Divinity, Wild Shape, Second Wind, Rage; Duet's paladin and classes checks, 2026-12-17).
const ONE_ON_SHORT_2024 := ["Channel Divinity", "Wild Shape", "Second Wind", "Rage"]

# Help on a check, given or got outside a fight (core/help_out.gd): that task is long over.
static func _help_rest(ch: Dictionary) -> void:
	_state(ch).erase("helped")
	_state(ch).erase("helping")

# Short rest: pact slots and short-rest uses come back. Returns what items regained, and Sorcerous Restoration's words.
static func short_rest(ch: Dictionary) -> Array:
	_state(ch).erase("healSpent")  # a DM's Undo of a heal from before gives nothing back (core/table_net.gd heal_spent)
	_state(ch).erase("drained")  # …nor takes any
	drop_inspired(ch)  # a bard's die lasts 10 minutes (2014) or an hour (2024): a rest is longer
	_help_rest(ch)
	Effects.rest(ch, false)
	ItemPlay.rest(ch, false)  # what lasts an hour or less, and the switches
	_rest_conc(ch, false)
	var reg := [] if Clock.used(ch) else regen_for(ch, 3600).map(func(h):
		return "%s: +%d HP%s" % [h.name, int(h.got), " (%s)" % str(h.dice).get_slice(" =", 0) if str(h.get("dice", "")) != "" else ""])
	return reg + short_benefits(ch)

# Worn and attuned items that regenerate hit points over time while you have at least 1 hit point
# (SRD 5.1 pages 227, 237; SRD 5.2.1 pages 228, 238): Ring of Regeneration (1d6 every 10 minutes) and
# Ioun Stone of Regeneration (15 at the end of each hour). Off while merged into a Wild Shape beast.
static func regen_items(ch: Dictionary) -> Array:
	if ItemRules.merged(ch):
		return []
	var seen := {}
	var out := []
	for it in U.ag(ch, "items"):
		if not (it is Dictionary) or int(U.num(it.get("quantity", 1))) <= 0 or not U.truthy(it.get("equipped")):
			continue
		if U.truthy(it.get("requiresAttunement")) and not U.truthy(it.get("attuned")):
			continue
		var n := str(it.get("name", "")).strip_edges().to_lower()
		if n == "ring of regeneration" and not seen.has("ring"):
			seen["ring"] = true
			out.append({"key": "ring", "name": str(it.name), "secs": 600, "dice": 6, "flat": 0})
		elif n.begins_with("ioun stone") and n.contains("regeneration") and not seen.has("ioun"):
			seen["ioun"] = true
			out.append({"key": "ioun", "name": str(it.name), "secs": 3600, "dice": 0, "flat": 15})
	return out

# Heal `ticks` elapsed intervals of one regeneration item `r`, if alive with at least 1 HP and hurt.
static func regen_step(ch: Dictionary, r: Dictionary, ticks: int) -> Dictionary:
	if ticks <= 0 or heal_blocked(ch) != "":
		return {}
	var hp0: Dictionary = Rules.compute(ch).hitPoints
	var dmg0 := int(U.num(_state(ch).get("damage")))
	if int(hp0.current) < 1 or dmg0 <= 0:
		return {}
	var rolled := 0
	var dice := ""
	if int(r.flat) > 0:
		var used := mini(ticks, ceili(float(dmg0) / float(r.flat)))
		rolled = used * int(r.flat)
	elif int(r.dice) > 0:
		var maxed := ItemPlay.max_heal(ch) != ""
		var rolls := []
		for i in ticks:
			if rolled >= dmg0:
				break
			var d := int(r.dice) if maxed else randi_range(1, int(r.dice))
			rolls.append(d)
			rolled += d
		dice = "%dd%d (%s) = %d%s" % [rolls.size(), int(r.dice), ", ".join(rolls.map(func(v): return str(v))), rolled, "; Beacon of Hope: the most" if maxed else ""]
	if rolled <= 0:
		return {}
	heal(ch, rolled)
	var hp: Dictionary = Rules.compute(ch).hitPoints
	var got := dmg0 - int(U.num(_state(ch).get("damage")))
	return {"name": str(r.name), "got": got, "rolled": rolled, "dice": dice, "hp": int(hp.current), "hp_max": int(hp.max)} if got > 0 else {}

static func regen_for(ch: Dictionary, secs: int) -> Array:
	var out := []
	for r in regen_items(ch):
		var h := regen_step(ch, r, secs / int(r.secs))
		if not h.is_empty():
			out.append(h)
	return out

# 2024's Prayer of Healing on this character: "the benefits of a Short Rest", once until a Long Rest (its Hit Dice
# are asked on the sheet: ui/sheet.gd hit_dice_now). False: had already, so it does nothing.
static func prayed(ch: Dictionary) -> bool:
	if _state(ch).get("prayed", false) == true:
		return false
	_state(ch)["prayed"] = true
	short_benefits(ch)
	return true

# What a short rest brings back, without its hour.
static func short_benefits(ch: Dictionary) -> Array:
	var y24 := _rules(ch) == "2024"
	# A 2024 ranger 10's Tireless: "Whenever you finish a Short Rest, your Exhaustion level, if any, decreases by 1."
	if y24 and Effects.has_feature(ch, "Tireless") and exhaustion(ch) > 0:
		set_exhaustion(ch, exhaustion(ch) - 1)
	for t in trackers(ch):
		var one: bool = y24 and t.kind == "resource" and ONE_ON_SHORT_2024.any(func(n): return str(t.name).contains(n))
		if t.reset == "short" or t.key == "pact":
			set_used(ch, t.key, int(t.used) - 1 if one else 0)
		elif one and int(t.used) > 0:
			# Marked a long-rest use (a PDF's Rage: "Long Rest"), still one back on a short rest in 2024
			# (Duet's night list, 2026-12-19).
			set_used(ch, t.key, int(t.used) - 1)
	# A sorcerer's Sorcerous Restoration (its words come back with the items').
	var points: String = ClassPlay.restoration(ch)
	return recharge_items(ch, false) + ([points] if points != "" else [])

# Long rest: all hit points, every slot and use (dawn ones too), and half the hit dice
# (at least one), largest dice first. Temporary HP and death saves are cleared.
static func long_rest(ch: Dictionary) -> Array:
	_state(ch).erase("healSpent")
	_state(ch).erase("drained")
	_state(ch).erase("clkRegen")  # (core/clock.gd regen_back)
	drop_inspired(ch)  # a bard's die (inspired)
	_help_rest(ch)
	Effects.rest(ch, true)
	ItemPlay.rest(ch, true)
	ItemSpells.rest(ch)  # once a dawn: back
	_rest_conc(ch, true)
	for t in trackers(ch):
		set_used(ch, t.key, 0)
	_state(ch).erase("slotsMade")  # slots made with points or Wild Shapes: gone (core/slots_back.gd)
	load("res://core/class_play.gd").intervened_rest(ch)
	_state(ch).erase("slotsOnce")
	var regained := recharge_items(ch, true)
	var st := _state(ch)
	_cuts_put(ch, hp_cuts(ch).filter(func(x): return U.truthy(x.get("stay"))))  # a lowered maximum: back, but for 2014's clay golem's
	st.erase("hpCutsOff")
	st["damage"] = 0
	st.erase("unseated")
	undo_down(ch)  # a long rest: up, and on their feet
	st["tempHp"] = 0
	st.erase("shape")  # Wild Shape: back in your own shape
	if st.has("otherPlane"):  # 2024's Contact Other Plane: Incapacitated "until you finish a Long Rest"
		st.erase("otherPlane")
		set_condition(ch, "Incapacitated", false)
	load("res://core/srd_spells.gd").later_rest(ch)  # Fire Shield: over by now; Geas stays for its days
	st.erase("summons")  # Spiritual Weapon: gone (its token too: core/table_net.gd _summon_tick)
	st.erase("prayed")  # 2024's Prayer of Healing can help again
	st.erase("smiteFree")  # 2024's Paladin's Smite: its free Divine Smite back
	st["deathSaves"] = {"success": 0, "fail": 0}
	# A long rest removes one level of exhaustion (both editions).
	if exhaustion(ch) > 0:
		set_exhaustion(ch, exhaustion(ch) - 1, false)
	# Back from the dead: the penalty one less (Raise Dead, Resurrection).
	if back_minus(ch) > 1:
		st["backMinus"] = back_minus(ch) - 1
	else:
		st.erase("backMinus")
	# A 2024 human's Resourceful: "You gain Heroic Inspiration whenever you finish a Long Rest" (SRD 5.2, page 86).
	if Effects.has_feature(ch, "Resourceful"):
		set_inspiration(ch, true)
	var classes := U.ag(ch, "classes").duplicate()
	var total := 0
	for c in classes:
		total += int(U.num(c.get("level")))
	# 2014: half the hit dice back (at least 1); 2024: "all spent Hit Point Dice" (SRD 5.2; Duet's SRD check, 2026-12-17).
	var back := total if _rules(ch) == "2024" else maxi(1, total / 2)
	classes.sort_custom(func(a, b): return class_die(a) > class_die(b))
	for c in classes:
		var used := int(U.num(c.get("hitDiceUsed")))
		var n := mini(used, back)
		c["hitDiceUsed"] = used - n
		back -= n
	return regained

# How long a spell lasts, in rounds, cast with a slot of `level` (0: not known): its duration, or
# longer from its higher-level text, the sheet's own first, else the SRD's of the character's year
# (a 2014 Hex isn't in SRD 5.1: 2024's "level 2 (up to 4 hours)" isn't its rule). "Until dispelled"
# and the like, with no number: 10 (srd_spells.gd rounds_of).
static func spell_rounds(ch: Dictionary, spell: String, level := 0) -> int:
	return int(_spell_time(ch, spell, level)[0])

# The same in seconds for the game clock (core/clock.gd): 0 when its duration has no number (until
# dispelled, or a spell nobody knows the text of): the clock leaves those alone.
static func spell_secs(ch: Dictionary, spell: String, level := 0) -> int:
	var r := _spell_time(ch, spell, level)
	return int(r[0]) * 6 if r[1] else 0

# [rounds, whether its words gave a number]
static func _spell_time(ch: Dictionary, spell: String, level: int) -> Array:
	var SS = load("res://core/srd_spells.gd")
	var dur := ""
	var texts := []
	for sp in U.ag(ch, "spells"):
		if sp is Dictionary and str(sp.get("name", "")) == spell:
			dur = str(U.orv(sp.get("duration"), ""))
			texts.append(str(U.orv(sp.get("description"), "")))
			break
	var srd: Dictionary = SS.find(spell, _rules(ch))
	if dur == "":
		dur = str(srd.get("duration", ""))
	if not srd.is_empty() and (SS.data().get(_rules(ch), {}) as Dictionary).has(str(srd.get("name", "")).to_lower().replace("’", "'")):
		texts.append(str(srd.get("description", "")))
	# (days too: Geas and the like; rounds_of reads rounds, minutes and hours)
	var days := RegEx.create_from_string("(\\d+)\\s*day").search(dur.to_lower())
	var n: int = int(days.get_string(1)) * 14400 if days != null else SS.rounds_of(dur)
	var known := days != null or RegEx.create_from_string("\\d+\\s*(round|minute|hour)").search(dur.to_lower()) != null
	for tx in texts:
		var more := longer_at(str(tx), level)
		if more > 0:
			n = maxi(n, more)
			known = true
			break
	if Metamagic.extended(ch, spell):  # Extended Spell: twice as long, a day at most
		n = maxi(n, mini(n * 2, Metamagic.DAY))
	if spell == "True Strike" and n == 1:
		n = 2  # 2014's "up to 1 round" is for an attack on your next turn: it lasts into it (core/table_net.gd _grow_turns ends it)
	return [n, known]

# The longest a spell's concentration lasts with a slot of `level`, in rounds, from its higher-level
# text (0: it says nothing). 2024: "a spell slot of level 2 (up to 4 hours), 3–4 (up to 8 hours), or
# 5+ (24 hours)", "a level 9 spell slot (up to 8 hours)". 2014: "a spell slot of 3rd or 4th level,
# you can maintain your concentration on the spell for up to 8 hours", "a 5th-level spell slot, the
# duration is concentration, up to 10 minutes". Bestow Curse from 5th level needs no concentration, and
# lasts its own time: "the duration is 8 hours", 2024's "becomes 8 hours (level 5–6 slot)".
static func longer_at(text: String, level: int) -> int:
	if level <= 0 or text == "":
		return 0
	var tx := RegEx.create_from_string("<[^>]+>").sub(text.replace("\u00ad", "").replace("–", "-"), " ", true).to_lower()
	var unit := {"round": 1, "minute": 10, "hour": 600}
	var best := 0
	for sent in tx.split("."):
		for m in RegEx.create_from_string("(\\d+) (round|minute|hour)s? \\(level (\\d)(?:-\\d)? slot").search_all(sent):
			if level >= int(m.get_string(3)):
				best = maxi(best, int(m.get_string(1)) * int(unit[m.get_string(2)]))
		var own := RegEx.create_from_string("(\\d)(?:st|nd|rd|th)\\b.*the duration is (\\d+) (round|minute|hour)").search(sent)
		if own != null and level >= int(own.get_string(1)):
			best = maxi(best, int(own.get_string(2)) * int(unit[own.get_string(3)]))
		if not sent.contains("concentration"):
			continue
		if sent.contains("can last longer"):
			for m in RegEx.create_from_string("(\\d)(?:-\\d)?\\+?(?: spell slot)? \\((?:up to )?(\\d+) (round|minute|hour)").search_all(sent):
				if level >= int(m.get_string(1)):
					best = maxi(best, int(m.get_string(2)) * int(unit[m.get_string(3)]))
		else:
			var lv := RegEx.create_from_string("(?:\\blevel )?(\\d)(?:st|nd|rd|th| spell slot)\\b").search(sent)
			var up := RegEx.create_from_string("up to (\\d+) (round|minute|hour)").search(sent)
			if lv != null and up != null and level >= int(lv.get_string(1)):
				best = maxi(best, int(up.get_string(1)) * int(unit[up.get_string(2)]))
	return best

# A rest ends the spell you concentrate on: a long one (8 hours) any, a short one (1 hour) one that
# lasts an hour or less; its mark (Hunter's Mark, Hex) goes with it (Duet, 2026-12-17: Divine
# Favor's +1d4 still on every hit the next day).
static func _rest_conc(ch: Dictionary, long: bool) -> void:
	var conc := concentration(ch)
	if conc != "" and not long:
		# At the slot it was cast with: Hunter's Mark or Hex with a 3rd-level slot lasts 8 hours (Duet's
		# SRD gaps, 2026-12-20, #14: it ended on a short rest).
		if spell_rounds(ch, conc, int(_state(ch).get("concLevel", 0))) > 600:
			return
	if conc != "":
		end_concentration(ch)
	var m = _state(ch).get("mark")
	if m is Dictionary and (long or str(m.get("spell", "")) == conc):
		_state(ch).erase("mark")

# ---------- free casts (Duet's SRD gaps, 2026-12-20, #23; the owner's design) ----------
# 2024's Favored Enemy (SRD 5.2, Ranger): "You always have the Hunter's Mark spell prepared. You can
# cast it twice without expending a spell slot" (more at higher levels, the Ranger table's Favored
# Enemy column). The free cast goes first, by itself, with no question; once they're all spent the
# spell is cast with a slot as any prepared spell (slots_after_free). The player saw "No uses left"
# with slots still left.

# A spell's free casts: its own uses (D&D Beyond sends Favored Enemy's Hunter's Mark with them, and a
# feat's or species' spell), else for 2024's Hunter's Mark with none of its own a counter named Favored
# Enemy. {key ("own", or the counter's tracker key "res:N"), name (whose: the feature's, "" when
# unknown), left, max}, or {} when it has none. An item's spell has charges, not free casts.
static func free_cast(ch: Dictionary, sp: Dictionary) -> Dictionary:
	if sp.get("item") is Dictionary:
		return {}
	var u = sp.get("uses")
	if u is Dictionary and u.has("with"):  # each use takes a slot: never free
		return {}
	if u is Dictionary and U.num(u.get("max")) > 0:
		var mx := int(U.num(u.max))
		return {"key": "own", "name": _free_name(ch, sp), "left": maxi(0, mx - int(U.num(u.get("used")))), "max": mx, "item": _ddb_item(ch, sp)}
	if _rules(ch) == "2024" and _hunters_mark(sp):
		for tr in trackers(ch):
			if tr.kind == "resource" and str(tr.name).to_lower().begins_with("favored enemy") and int(tr.max) > 0:
				return {"key": str(tr.key), "name": str(tr.name), "left": maxi(0, int(tr.max) - int(tr.used)), "max": int(tr.max)}
	return {}

static func _hunters_mark(sp: Dictionary) -> bool:
	return str(sp.get("name", "")).replace("’", "'") == "Hunter's Mark"

# Whose free cast it is, for the cast's message: the spell's source when it's a feature, a feat or a
# species (Favored Enemy, Magic Initiate), not a class's name; 2024's Hunter's Mark is Favored Enemy's.
static func _free_name(ch: Dictionary, sp: Dictionary) -> String:
	var src := str(sp.get("source", "")).strip_edges()
	var classes := U.ag(ch, "classes").map(func(c): return str(c.get("name", "")) if c is Dictionary else "")
	if src != "" and src.to_lower() != "class" and not (src in classes):
		return src
	return "Favored Enemy" if _rules(ch) == "2024" and _hunters_mark(sp) else ""

# 2024's Natural Recovery (a Land druid's, 6): "You can cast one of the level 1+ spells that you have prepared from your Circle
# Spells feature without expending a spell slot", once a long rest. One cast for all of them, so never by itself: asked for
# with at_level 0 (the opened spell's Free, ui/sheet.gd _spell_open). Spent: in state.slotsOnce, which a long rest clears.
const CIRCLE := "Circle Spells"
static func circle_free(ch: Dictionary, sp: Dictionary) -> bool:
	if _rules(ch) != "2024" or int(U.num(sp.get("level"))) <= 0 or not U.truthy(sp.get("alwaysPrepared")) or sp.get("uses") != null \
			or not ["druid", "circle", "class"].any(func(w): return str(sp.get("source", "")).to_lower().begins_with(w)) or U.dg(U.dg(ch, "state"), "slotsOnce").has(CIRCLE) \
			or Effects.class_level(ch, "Druid") < 6 or not Effects.has_feature(ch, "Natural Recovery"):
		return false
	return load("res://core/maker.gd").LANDS["2024"].values().any(func(l): return l.any(func(names): return str(sp.get("name", "")) in names))

# The cast's message line: "Free cast (Favored Enemy): 1 left", or "Free cast: 1 left"; an item's
# uses (D&D Beyond's) "From Wand of Webs: 1 left".
static func free_words(fc: Dictionary) -> String:
	var n := str(fc.get("name", ""))
	if fc.get("item", false) and n != "":
		return "From %s: %d left" % [n, int(fc.get("left", 0))]
	return "Free cast%s: %d left" % [(" (%s)" % n) if n != "" else "", int(fc.get("left", 0))]

# 2024: once its free casts are spent, the spell is cast with a slot as any prepared spell is (SRD
# 5.2: Favored Enemy's Hunter's Mark is always prepared; Magic Initiate, data/srd_classes.json: "You
# can also cast the spell using any spell slots you have"; the species' spells say the same). 2014
# keeps to its uses (SRD 5.1 says nothing of slots for them), but for one their class knows as well: a tiefling
# warlock's own Hellish Rebuke, the free cast put on its row (core/maker.gd _give_spell); or whose own words say slots do too
# (uses.slots: a PDF's feat, core/import_pdf.gd _often). Never an item's spell: one of the app's
# (item) or D&D Beyond's (its source is the item's name).
static func slots_after_free(ch: Dictionary, sp: Dictionary) -> bool:
	var known: bool = U.truthy(sp.get("usesSlot")) and (sp.get("readyBy") is Dictionary or sp.get("usesBy") is Dictionary)
	return (known or U.dg(sp, "uses").get("slots", false) == true or _rules(ch) == "2024") and int(U.num(sp.get("level"))) > 0 and not (sp.get("item") is Dictionary) and not _ddb_item(ch, sp)

# The level a free cast of its own is at: the spell's, but a 2014 tiefling's Hellish Rebuke, "as a 2nd-level spell"
# (Infernal Legacy), whoever's row it's on and wherever the sheet came from.
static func free_level(ch: Dictionary, sp: Dictionary, fc: Dictionary) -> int:
	if str(fc.key) == "own" and str(sp.get("name", "")) == "Hellish Rebuke" and _rules(ch) != "2024" and not fc.get("item", false):
		return 2
	return int(U.num(sp.get("level")))

# A spell D&D Beyond sends from an item (core/import_ddb.gd: its source is the item's name).
static func _ddb_item(ch: Dictionary, sp: Dictionary) -> bool:
	var src := str(sp.get("source", ""))
	if src.to_lower() == "item":
		return true
	return src != "" and U.ag(ch, "items").any(func(it): return it is Dictionary and str(it.get("name", "")) == src)

# A spell with its own uses whose slots count now: all its free casts spent, in 2024 (slots_after_free).
# "Once using a warlock spell slot … until you finish a long rest" (SRD 5.1's Sculptor of Flesh and six more
# invocations, core/invocations.gd "slot"): `with` is the slot each of its uses takes, so a slot while it has
# one left. `only`: its uses and no more (2024's Gift of the Depths).
static func _slots_now(ch: Dictionary, sp: Dictionary) -> bool:
	var u = sp.get("uses")
	if u is Dictionary and u.has("with"):
		return int(U.num(u.get("used"))) < int(U.num(u.get("max")))
	if u is Dictionary and u.get("only", false):
		return false
	return u is Dictionary and U.num(u.get("max")) > 0 and int(U.num(u.get("used"))) >= int(U.num(u.max)) and slots_after_free(ch, sp)

# A free cast to spend for a cast at at_level: its own uses at any level asked (they have no slot
# buttons while they last), a Favored Enemy counter at the spell's own level (a higher slot picked on
# purpose is a slot: the free cast is at the lowest level). {} when it's a slot's (or nothing's).
static func _free_now(ch: Dictionary, sp: Dictionary, at_level: int) -> Dictionary:
	if at_level == 0 and circle_free(ch, sp):
		return {"key": "circle", "name": "Natural Recovery", "left": 1, "max": 1}
	var fc := free_cast(ch, sp)
	if fc.is_empty() or int(fc.left) <= 0 or (str(fc.key) != "own" and at_level > int(U.num(sp.get("level")))):
		return {}
	return fc

# Whether casting it now spends a slot (core/fight.gd spell_info, for 2024's one slot a turn): not a
# cantrip, an item's spell or a free cast; a spell with its own uses only once 2024 lets slots in.
static func spends_slot(ch: Dictionary, sp: Dictionary) -> bool:
	if str(U.dg(sp, "item").get("res", "")).begins_with("slot"):
		return true  # Wild Companion's
	if int(U.num(sp.get("level"))) <= 0 or sp.get("item") is Dictionary or not _free_now(ch, sp, -1).is_empty():
		return false
	if (sp.get("uses") is Dictionary and U.num(sp.uses.get("max")) > 0) or sp.get("usesSlot") == false:
		return _slots_now(ch, sp)
	return true

# The slots a spell can be cast with, lowest first: [{level, left, key}]. A pact slot
# casts at the pact level. Empty for cantrips and for spells with their own uses (2024: until
# those are all spent, _slots_now).
static func cast_options(ch: Dictionary, i: int) -> Array:
	var sp: Dictionary = U.ag(ch, "spells")[i]
	var lv := int(U.num(sp.get("level")))
	if lv == 0 or ((sp.get("uses") is Dictionary or sp.get("usesSlot") == false) and not _slots_now(ch, sp)):
		return []
	var out := []
	var slots := U.dg(ch, "spellSlots")
	for sl in std_slots(ch) if U.dg(sp, "uses").get("with", "") != "pact" else []:
		if int(sl.level) >= lv:
			out.append({"level": int(sl.level), "left": int(sl.max) - int(sl.used), "key": "slot:%d" % int(sl.level), "pact": false})
	var pact = slots.get("pact")
	if pact is Dictionary and U.num(pact.get("max")) > 0 and int(U.num(pact.level)) >= lv:
		out.append({"level": int(U.num(pact.level)), "left": int(U.num(pact.max)) - int(U.num(pact.get("used"))), "key": "pact", "pact": true})
	out.sort_custom(func(a, b): return a.level < b.level or (a.level == b.level and not a.pact))
	return out

# Cast spell i: spends a free cast (one of its own uses, Favored Enemy's), or a slot. at_level = -1
# takes the lowest slot with one left; otherwise a slot of exactly that level. Returns the level
# cast at, 0 for a cantrip, or -1 when nothing is left.
# What the spell uses up of the gear goes too, when the table asks for it (core/materials.gd); many: for
# how many creatures (Astral Projection's jacinth and silver bar each). pact: the player tapped the Pact Magic
# slot, where an ordinary one has the same level (both years let a multiclass spend either).
static func cast(ch: Dictionary, i: int, at_level := -1, many := 1, pact := false) -> int:
	var sp: Dictionary = U.ag(ch, "spells")[i]
	if held_out(ch, sp):
		last_spent = {}
		return int(U.num(_state(ch).get("concLevel", 0)))
	var got := _cast_spend(ch, i, at_level, pact)
	var took: Array = Materials.take(ch, sp, many) if got >= 0 else []
	if took.size():
		last_spent["mats"] = took
	return got

static func _cast_spend(ch: Dictionary, i: int, at_level: int, pact := false) -> int:
	last_spent = {}
	var sp: Dictionary = U.ag(ch, "spells")[i]
	var lv := int(U.num(sp.get("level")))
	if sp.get("item") is Dictionary:  # from an item (core/item_spells.gd): its charges, the scroll
		if not ItemSpells.spend(ch, sp.item):
			return -1
		last_spent = {"item": (sp.item as Dictionary).duplicate()}  # unspend gives it back
		return int(sp.item.get("level", lv))
	var fc := _free_now(ch, sp, at_level)  # a free cast first, by itself (#23)
	if str(fc.get("key", "")) == "own":
		sp.uses["used"] = int(U.num(sp.uses.get("used"))) + 1
		last_spent = {"uses": str(sp.get("name", ""))}
		return free_level(ch, sp, fc)
	if str(fc.get("key", "")) == "circle":
		_state(ch)["slotsOnce"] = U.dg(_state(ch), "slotsOnce").merged({CIRCLE: true})
		last_spent = {"once": CIRCLE, "name": str(fc.name)}
		return lv
	if not fc.is_empty():
		set_used(ch, str(fc.key), int(U.num(_target(ch, str(fc.key)).get("used"))) + 1)
		last_spent = {"free": str(fc.key), "name": str(fc.name)}
		return lv
	var u = sp.get("uses")
	if u is Dictionary and U.num(u.get("max")) > 0 and not _slots_now(ch, sp):
		return -1  # its uses are spent (2014, or an item's spell): no slot
	if lv == 0 or (sp.get("usesSlot") == false and not _slots_now(ch, sp)):
		return 0
	for o in cast_options(ch, i):
		if o.left > 0 and (at_level < 0 or o.level == at_level) and (not pact or o.pact):
			set_used(ch, o.key, int(U.num(_target(ch, o.key).get("used"))) + 1)
			last_spent = {"key": str(o.key), "level": int(o.level)}
			if u is Dictionary and u.has("with"):
				u["used"] = int(U.num(u.get("used"))) + 1
				last_spent["with"] = str(sp.get("name", ""))
			return o.level
	return -1

# What the last cast() spent, to give it back when the DM takes the spell back (core/table_net.gd
# heal_back): {key: "slot:N" / "pact", level} for a slot, {uses: the spell's name} for its own
# uses, {free: the counter's key, name} for a Favored Enemy counter's, {once, name} for Natural Recovery's, {item} for an item's charges,
# {} for a cantrip; mats: the materials it used up (core/materials.gd take).
static var last_spent := {}

# Gives back what a cast() spent (last_spent's record): the slot, or one of the spell's own uses,
# and Metamagic's sorcery points (quick, meta: {key, n}, put in by ui/sheet.gd _cast; #15). The words
# for it ("your 1st-level slot and 2 sorcery points"), or "" when there was nothing to give back.
static func unspend(ch: Dictionary, spent: Dictionary) -> String:
	var said := _unspend_one(ch, spent)
	var back := 0
	for q in [spent.get("quick"), spent.get("meta")]:  # Quickened's, and the other Metamagic's
		var tg = _target(ch, str(q.key)) if q is Dictionary and str(q.get("key", "")) != "" else null
		var n := mini(int(q.get("n", 0)), int(U.num(tg.get("used")))) if tg is Dictionary else 0
		if n > 0:
			set_used(ch, str(q.key), int(U.num(tg.used)) - n)
			back += n
	if back > 0:
		var pts := Metamagic.points_said(back)
		said = pts if said == "" else said + " and " + pts
	if spent.get("mats") is Array and (spent.mats as Array).size():
		Materials.give_back(ch, spent.mats)
		var gems := Materials.yours(spent.mats)
		said = gems if said == "" else said + " and " + gems
	return said

static func _unspend_one(ch: Dictionary, spent: Dictionary) -> String:
	if str(spent.get("pool", "")) != "":  # Lay on Hands (core/lay_hands.gd): its points
		var pt = _target(ch, str(spent.pool))
		var pn := mini(int(spent.get("n", 0)), int(U.num(pt.get("used")))) if pt is Dictionary else 0
		if pn <= 0:
			return ""
		set_used(ch, str(spent.pool), int(U.num(pt.used)) - pn)
		return "%d point%s of %s" % [pn, "" if pn == 1 else "s", str(pt.get("name", "your pool"))]
	if spent.get("item") is Dictionary:
		return ItemSpells.unspend(ch, spent.item)
	if str(spent.get("key", "")) != "":
		var tg = _target(ch, str(spent.key))
		if not (tg is Dictionary) or int(U.num(tg.get("used"))) <= 0:
			return ""
		set_used(ch, str(spent.key), int(U.num(tg.get("used"))) - 1)
		for sp in U.ag(ch, "spells"):  # an invocation's once a long rest comes back with its slot
			if spent.has("with") and sp is Dictionary and str(sp.get("name", "")) == str(spent["with"]) and U.dg(sp, "uses").has("with"):
				sp.uses["used"] = maxi(0, int(U.num(sp.uses.get("used"))) - 1)
		return "your %s slot" % ("Pact Magic" if str(spent.key) == "pact" else _nth_level(int(spent.get("level", 1))))
	if str(spent.get("uses", "")) != "":
		for sp in U.ag(ch, "spells"):
			if sp is Dictionary and str(sp.get("name", "")) == str(spent.uses) and sp.get("uses") is Dictionary and int(U.num(sp.uses.get("used"))) > 0:
				sp.uses["used"] = int(U.num(sp.uses.used)) - 1
				return "a use of %s" % str(spent.uses)
	if U.dg(_state(ch), "slotsOnce").has(spent.get("once", "")):
		ch.state.slotsOnce.erase(spent.once)
		return "%s's free cast" % str(spent.get("name", ""))
	if str(spent.get("free", "")) != "":  # a Favored Enemy counter's free cast (#23)
		var fe = _target(ch, str(spent.free))
		if fe is Dictionary and int(U.num(fe.get("used"))) > 0:
			set_used(ch, str(spent.free), int(U.num(fe.used)) - 1)
			return "a use of %s" % str(spent.get("name", "Favored Enemy"))
	return ""

static func _nth_level(n: int) -> String:
	var suf := "th"
	if n % 100 < 11 or n % 100 > 13:
		suf = {1: "st", 2: "nd", 3: "rd"}.get(n % 10, "th")
	return "%d%s-level" % [n, suf]

# Whether cast(ch, i, at_level) would work, spending nothing (the target is asked first).
static func can_cast(ch: Dictionary, i: int, at_level := -1) -> bool:
	var sp: Dictionary = U.ag(ch, "spells")[i]
	if sp.get("item") is Dictionary:
		return ItemSpells.can(ch, sp.item)
	if held_out(ch, sp):
		return true
	if Materials.why_not(ch, sp) != "":
		return false
	if not _free_now(ch, sp, at_level).is_empty():
		return true
	var u = sp.get("uses")
	if u is Dictionary and U.num(u.get("max")) > 0 and not _slots_now(ch, sp):
		return false
	if int(U.num(sp.get("level"))) == 0 or (sp.get("usesSlot") == false and not _slots_now(ch, sp)):
		return true
	return cast_options(ch, i).any(func(o): return o.left > 0 and (at_level < 0 or o.level == at_level))

# What the button that casts it says: "Fireball, level 3"; a cantrip's only its name (the user, 2026-12-28: "the
# button should show like (fireball, l5) so fireball, level … for players and monsters both").
static func cast_words(spell: String, lv: int) -> String:
	return spell + (", level %d" % lv if lv > 0 else "")

# The level the plain Cast says and uses: its own, or the pact slots' level.
static func plain_level(ch: Dictionary, i: int) -> int:
	var sp: Dictionary = U.ag(ch, "spells")[i]
	var lv := quick_level(ch, i)
	if lv <= 0:
		var opts := cast_options(ch, i)
		lv = int(opts[0].level) if lv < 0 and opts.size() else int(U.num(sp.get("level")))
	return lv

# The slot level a plain "Cast" uses: the lowest level the spell can be cast at, never a
# higher one without asking. -1 when that level's slots are all spent (pick a higher slot
# by hand), 0 when the spell needs no slot. A free cast left: its level (free_level; #23).
static func quick_level(ch: Dictionary, i: int) -> int:
	var sp: Dictionary = U.ag(ch, "spells")[i]
	var fc := _free_now(ch, sp, -1)
	if not fc.is_empty():
		return free_level(ch, sp, fc)
	var own: bool = sp.get("uses") is Dictionary and U.num(sp.uses.get("max")) > 0
	if own and not _slots_now(ch, sp):
		return -1
	var opts := cast_options(ch, i)
	if opts.is_empty():
		return -1 if own else 0  # (2024, its free casts spent and no slots at all)
	for o in opts:
		if o.level == opts[0].level and o.left > 0:
			return o.level
	return -1

# Can spell i be cast as a ritual (no slot, 10 minutes longer)? A wizard can from the
# spellbook even when it isn't prepared; other classes need it prepared. 2014: only the classes
# with Ritual Casting (Bard, Cleric, Druid, Wizard; SRD 5.1), so not a sorcerer's, paladin's, ranger's
# or warlock's, nor what a fighter's or rogue's subclass knows; 2024: any spell with the Ritual tag you have prepared
# (SRD 5.2). (Duet's SRD check, 2026-12-17.) A 2014 warlock with the Book of Ancient Secrets: "You can also cast a warlock
# spell you know as a ritual if it has the ritual tag".
const NO_RITUALS_2014 := ["Sorcerer", "Paladin", "Ranger", "Warlock", "Fighter", "Rogue"]
static func can_ritual(ch: Dictionary, i: int) -> bool:
	var sp: Dictionary = U.ag(ch, "spells")[i]
	if not sp.get("ritual") or int(U.num(sp.get("level"))) == 0:
		return false
	var src := str(sp.get("source", ""))
	if _rules(ch) != "2024" and src in NO_RITUALS_2014 and not (src == "Warlock" and Effects.has_feature(ch, "Book of Ancient Secrets")):
		return false
	return sp.get("prepared", false) or str(sp.get("source", "")) == "Wizard"

# How many spells each preparing class may have prepared: [{className, count, max}].
# 2014: wizard, cleric and druid level + modifier; paladin half level (down), artificer half
# level (up) + modifier; at least 1. 2024: every class's Prepared Spells column, read from the class
# tables (data/srd_classes.json; a review, 2026-12-22: a table of five left out the Bard, Sorcerer
# and Warlock).
static func _prep_2024(name: String, lv: int) -> int:
	var cl: Dictionary = load("res://core/level_up.gd").data("2024").get("classes", {})
	for k in cl:
		if str(k).to_lower() == name.to_lower():
			var levels: Array = cl[k].get("levels", [])
			var row = levels[clampi(lv, 1, 20)] if clampi(lv, 1, 20) < levels.size() else null
			if row is Dictionary and row.get("prepared") != null:
				return int(row.prepared)
	return -1

static func prepare_limits(ch: Dictionary, computed: Dictionary) -> Array:
	var out := []
	var r2024: bool = Edition.is_2024(ch)
	for c in U.ag(ch, "classes"):
		if not (c.get("spellcasting") is Dictionary):
			continue
		var name := str(c.get("name", ""))
		var lv := int(U.num(c.get("level")))
		var ab := str(c.spellcasting.get("ability", ""))
		var mod: int = computed.abilities[ab].mod if computed.abilities.has(ab) else 0
		var mx := -1
		if r2024:
			mx = _prep_2024(name, lv)
		else:
			match name:
				"Wizard", "Cleric", "Druid": mx = maxi(1, lv + mod)
				"Paladin": mx = maxi(1, lv / 2 + mod)
				"Artificer": mx = maxi(1, (lv + 1) / 2 + mod)
		if mx < 0:
			continue
		var n := 0
		for sp in U.ag(ch, "spells"):
			# Not one with uses of its own (a warlock's Mystic Arcanum, apart from the prepared ones).
			if str(sp.get("source", "")) == name and int(U.num(sp.get("level"))) > 0 and sp.get("prepared") and not sp.get("alwaysPrepared", false) and not (sp.get("uses") is Dictionary):
				n += 1
		# A Lore bard's two Magical Discoveries (2024) aren't counted, in characters made before they were kept
		# as always prepared too (core/spell_list.gd casters).
		if r2024 and name == "Bard":
			n = int(load("res://core/spell_list.gd").caster(ch, name, computed).get("spells", [n])[0])
		out.append({"className": name, "count": n, "max": mx})
	return out

static func set_prepared(ch: Dictionary, i: int, on: bool) -> void:
	var sp: Dictionary = U.ag(ch, "spells")[i]
	if not sp.get("alwaysPrepared", false) and int(U.num(sp.get("level"))) > 0:
		sp["prepared"] = on

# "4 of 4 d8" style summary of hit dice left, per die size.
static func hit_dice_text(ch: Dictionary) -> String:
	var by := {}
	for c in U.ag(ch, "classes"):
		var d := class_die(c)
		if d <= 0:
			continue  # a class the free rules don't know, with no die in the file: no "d0"
		var e: Array = by.get(d, [0, 0])
		by[d] = [e[0] + int(U.num(c.get("level"))) - int(U.num(c.get("hitDiceUsed"))), e[1] + int(U.num(c.get("level")))]
	var out := []
	for d in by:
		out.append("%d of %d d%d" % [by[d][0], by[d][1], d])
	return ", ".join(out)

static func _state(ch: Dictionary) -> Dictionary:
	if not (ch.get("state") is Dictionary):
		ch["state"] = {}
	return ch.state

# ---------- gear ----------

# Characters downloaded before the Gear tab could change things have no ddbBase (what D&D
# Beyond said). Their gear is still exactly D&D Beyond's, so record it now. True if added.
static func ensure_ddb_base(ch: Dictionary) -> bool:
	if ch.get("ddbBase") is Dictionary or U.dg(ch, "meta").get("source") != "dndbeyond":
		return false
	var items := {}
	for it in U.ag(ch, "items"):
		items[str(it.get("id"))] = ImportDDB.item_base(it)
	ch["ddbBase"] = {"items": items, "currency": U.dg(ch, "currency").duplicate()}
	return true
# Items are found by id (ids stay put when the list is sorted or an item is removed).

static func item(ch: Dictionary, id: String):
	for it in U.ag(ch, "items"):
		if str(it.get("id")) == id:
			return it
	return null

const ATTUNE_MAX := 3

# How many items this character can attune to: 3, both years; 4 for a 2024 Thief 13's Use Magic Device ("You can
# attune to up to four magic items at once", SRD 5.2).
static func attune_max(ch: Dictionary) -> int:
	return 4 if _rules(ch) == "2024" and Effects.has_feature(ch, "Use Magic Device") else ATTUNE_MAX

static func attuned_count(ch: Dictionary) -> int:
	return U.ag(ch, "items").filter(func(i): return U.truthy(i.get("attuned"))).size()

# Armour and shields: one suit and one shield at a time, so putting one on takes the other of
# its kind off (Duet, 2026-12-17: Plate +1 from loot over Chain Mail gave AC 17). Worn, it's out
# of its bag too. Returns the names taken off.
static func set_equipped(ch: Dictionary, id: String, on: bool) -> Array:
	var it = item(ch, id)
	if not (it is Dictionary) or stuck(ch, id, on) != "":
		return []
	it["equipped"] = on
	if on and ItemRules.family(str(it.get("name", ""))) == "Demon Armor":
		it["cursed"] = true
	var off := []
	if on and it.get("armor") is Dictionary:
		var sh: bool = str(it.armor.get("type", "")) == "shield"
		it["containerId"] = null
		for o in U.ag(ch, "items"):
			if o is Dictionary and not is_same(o, it) and U.truthy(o.get("equipped")) and o.get("armor") is Dictionary \
					and (str(o.armor.get("type", "")) == "shield") == sh:
				o["equipped"] = false
				off.append(str(o.get("name", "")))
		if not sh:  # "ends if the target dons armor" (both years), for good
			var mage := ItemPlay.all_on(ch).filter(func(r): return str(r.get("kind", "")) == "spell" and str(r.get("name", "")) == "Mage Armor")
			if mage.size():
				ItemPlay.end_these(ch, mage)
	worn_sync(ch)
	return off

# Demon Armor, both years: "Once you don this cursed armor, you can't doff it" until its curse is lifted. The name of
# the one that would have to come off (itself, or for another suit), "" when nothing's in the way.
static func stuck(ch: Dictionary, id: String, on: bool) -> String:
	var it = item(ch, id)
	for o in U.ag(ch, "items"):
		if it is Dictionary and o is Dictionary and U.truthy(o.get("equipped")) and (U.truthy(o.get("cursed")) or U.truthy(o.get("attuned"))) and ItemRules.family(str(o.get("name", ""))) == "Demon Armor" \
				and (not on if is_same(o, it) else on and it.get("armor") is Dictionary and str(it.armor.get("type", "")) != "shield"):
			return str(o.get("name", ""))
	return ""

# Attuned to another copy of this item already (the same name, "+1" and the like included)? Both years: "you
# can't attune to more than one copy of an item" (two Rings of Protection).
static func copy_attuned(ch: Dictionary, id: String) -> bool:
	var it = item(ch, id)
	return it is Dictionary and U.ag(ch, "items").any(func(o): return o is Dictionary and U.truthy(o.get("attuned")) and str(o.get("id", "")) != id \
			and str(o.get("name", "")).strip_edges().to_lower() == str(it.get("name", "")).strip_edges().to_lower())

# Attune or end attunement. False when all three slots are taken, on a second copy, or for ending it with a cursed item
# ("can't be ended voluntarily", both years): nothing changes.
static func set_attuned(ch: Dictionary, id: String, on: bool) -> bool:
	var it = item(ch, id)
	if not (it is Dictionary):
		return false
	if on and not U.truthy(it.get("attuned")) and copy_attuned(ch, id):
		return false
	var worn: bool = worn_rule(ch) and U.truthy(it.get("equipped"))
	if on and not worn and not U.truthy(it.get("attuned")) and U.ag(ch, "items").filter(func(i): return U.truthy(i.get("attuned")) and i.get("byWear", false) != true).size() >= attune_max(ch):
		return false
	var was: bool = U.truthy(it.get("attuned"))
	if was and not on and ItemRules.curses(it):
		return false
	it["attuned"] = on
	it.erase("byWear")
	if on and worn and not was and not ItemRules.curses(it):
		it["byWear"] = true  # (over the three, on the DM's word: it ends as the rule's own do)
	if on and ItemRules.curses(it):
		it["cursed"] = true  # it stays when the armor's off or the attunement ends (lift_curse)
	return true

# Remove Curse or the like on a cursed item: the curse is over, and with it the attunement (that spell's words).
static func lift_curse(ch: Dictionary, id: String) -> void:
	var it = item(ch, id)
	if it is Dictionary:
		it.erase("cursed")
		it["attuned"] = false
		if worn_rule(ch) and U.truthy(it.get("equipped")):
			it["lifted"] = true  # still on: it doesn't take hold again until it's been off

# The table's "Worn counts as attuned" (a house rule; the user, 2026-12-30: "wearing it means it's attuned, or having
# it equipped"; core/table_net.gd _sync_attune): what needs attunement is attuned while it's worn or in hand, with no
# limit of three. Kept on the character, so the sheet stays as it was away from the table. The item is really attuned,
# marked byWear, so everything that asks for attunement goes by it, on a device with an older app too.
static func worn_rule(ch: Dictionary) -> bool:
	return U.dg(ch, "state").get("wornAttunes", false) == true

# Does wearing this item attune it here? Not one the rules keep for another class (a tap on Attune, on the DM's word),
# a second copy of one attuned already, or one whose curse was lifted while it's still on.
static func wear_attunes(ch: Dictionary, it: Dictionary) -> bool:
	return worn_rule(ch) and U.truthy(it.get("requiresAttunement")) and it.get("lifted", false) != true and int(U.num(it.get("quantity", 1))) > 0 \
			and not copy_attuned(ch, str(it.get("id", ""))) and load("res://core/attune.gd").why_not(ch, it) == ""

# On or off for this character. The names of what became attuned with it, or stopped being.
static func set_worn_rule(ch: Dictionary, on: bool) -> Array:
	var had: Array = U.ag(ch, "items").filter(func(i): return i is Dictionary and U.truthy(i.get("attuned")))
	if on:
		_state(ch)["wornAttunes"] = true
	else:
		_state(ch).erase("wornAttunes")
	worn_sync(ch)
	return U.ag(ch, "items").filter(func(i): return i is Dictionary and U.truthy(i.get("attuned")) != had.any(func(h): return is_same(h, i))).map(func(i): return str(i.get("name", "")))

# What's worn is attuned, and what came off isn't any more: after every change to the gear (set_equipped, and
# core/storage.gd save for loot, a refresh, armor put on in a fight). Cursed once worn, it stays attuned (set_attuned).
static func worn_sync(ch: Dictionary) -> void:
	var on := worn_rule(ch)
	var items: Array = U.ag(ch, "items").filter(func(i): return i is Dictionary)
	for it in items:
		if not U.truthy(it.get("equipped")):
			it.erase("lifted")
		if it.get("byWear", false) == true and not (on and U.truthy(it.get("equipped")) and U.truthy(it.get("attuned"))):
			it["attuned"] = false
			it.erase("byWear")
	for it in items if on else []:  # (once the others have ended: a second Ring of Protection takes over from the first)
		if U.truthy(it.get("equipped")) and not U.truthy(it.get("attuned")) and wear_attunes(ch, it):
			it["attuned"] = true
			if ItemRules.curses(it):
				it["cursed"] = true
			else:
				it["byWear"] = true

static func set_charges_used(ch: Dictionary, id: String, used: int) -> void:
	var it = item(ch, id)
	if it is Dictionary and it.get("charges") is Dictionary:
		it.charges["used"] = clampi(used, 0, int(U.num(it.charges.get("max"))))

static func set_quantity(ch: Dictionary, id: String, q: int) -> void:
	var it = item(ch, id)
	if it is Dictionary:
		it["quantity"] = maxi(0, q)

# Put an item in a container (its id), or on the character (null). Not into itself or
# into something inside it.
static func move_item(ch: Dictionary, id: String, container) -> bool:
	var it = item(ch, id)
	if not (it is Dictionary):
		return false
	var c = container
	var seen := 0
	while c != null and seen < 8:
		if str(c) == id:
			return false
		var box = item(ch, str(c))
		c = box.get("containerId") if box is Dictionary else null
		seen += 1
	it["containerId"] = container
	return true

# Remove an item (and empty a container onto the character). A D&D Beyond item is
# remembered as removed, so a refresh doesn't bring it back unless D&D Beyond changes it.
static func remove_item(ch: Dictionary, id: String) -> void:
	var items := U.ag(ch, "items")
	for it in items:
		if str(it.get("containerId")) == id:
			it["containerId"] = null
	for i in items.size():
		if str(items[i].get("id")) == id:
			items.remove_at(i)
			break
	if not id.begins_with("own-"):
		var st := _state(ch)
		var gone: Array = st.get("gearRemoved", [])
		if not gone.has(id):
			gone.append(id)
		st["gearRemoved"] = gone

# Add the player's own item: {name, quantity, weight, containerId, magic, requiresAttunement,
# charges (max, 0 for none), description, equipped}. Returns its id.
static func add_item(ch: Dictionary, d: Dictionary) -> String:
	var inside := SRDItems.pack_items(d, _rules(ch))
	if inside.size():
		return add_pack(ch, d, inside)
	var id := "own-%d-%d" % [Time.get_unix_time_from_system(), randi()]  # (of 100,000, two made in one second were now and then the same)
	var mx := int(U.num(d.get("charges")))
	var it := {"id": id, "name": str(d.get("name", "Item")), "quantity": maxi(1, int(U.num(U.orv(d.get("quantity"), 1)))),
		"weight": maxf(0.0, U.num(d.get("weight"))), "equipped": U.truthy(d.get("equipped")), "attuned": false,
		"requiresAttunement": U.truthy(d.get("requiresAttunement")), "magic": U.truthy(d.get("magic")), "rarity": d.get("rarity"),
		"containerId": d.get("containerId"), "isContainer": U.truthy(d.get("isContainer")), "contentsWeight": U.num(d.get("contentsWeight", 1.0)),
		"type": str(U.orv(d.get("type"), "Own")), "description": str(U.orv(d.get("description"), "")), "modifiers": d.get("modifiers", []).duplicate(true),
		"charges": {"max": mx, "used": 0, "reset": str(U.orv(d.get("reset"), "dawn")), "resetText": str(U.orv(d.get("resetText"), ""))} if mx > 0 else null, "own": true}
	if d.get("weapon") is Dictionary:
		it["weapon"] = d.weapon
	if d.get("armor") is Dictionary:
		it["armor"] = d.armor
	U.ag(ch, "items").append(it)
	if not ch.get("items") is Array:
		ch["items"] = [it]
	return id

# An equipment pack (d) as what's in it (core/srd_items.gd pack_items), so its torches light and its oil can be
# thrown: the container, then each thing in there, a row of its own. In all they weigh what the pack did.
static func add_pack(ch: Dictionary, d: Dictionary, inside: Array) -> String:
	var lb := U.num(d.get("weight"))
	var rest := 0.0
	for e in inside.slice(1):
		rest += float(e.weight) * int(e.quantity)
	var box := ""
	for e in inside:
		e["containerId"] = d.get("containerId") if box == "" else box
		e["equipped"] = box == "" and U.truthy(d.get("equipped"))
		e["weight"] = maxf(0.0, lb - rest) if box == "" else float(e.weight) * minf(1.0, lb / rest)
		e["quantity"] = int(e.quantity) * maxi(1, int(U.num(U.orv(d.get("quantity"), 1))))
		var id := "%s-%d" % [add_item(ch, e), ch["items"].size()]  # (made in one second: the row's number keeps them apart)
		ch["items"][-1]["id"] = id
		if box == "":
			box = id
			ch["items"][-1]["pack"] = SRDItems.pack_of(d)  # for a take back (take_pack)
	return box

# A pack that's one item on the sheet (from before, or D&D Beyond's), unpacked. False when it isn't one.
static func unpack(ch: Dictionary, id: String) -> bool:
	var it = item(ch, id)
	var inside: Array = SRDItems.pack_items(it, _rules(ch)) if it is Dictionary and int(U.num(it.get("quantity", 1))) > 0 else []
	if inside.is_empty():
		return false
	add_pack(ch, it, inside)
	remove_item(ch, id)
	return true

# Finish studying one of the six manuals or tomes (48 hours in 6 days or fewer): +2 to that ability
# score (up to 30; in 2014 its own maximum rises by 2 as well, SRD 5.1 pages 229-230, 247; SRD 5.2.1
# pages 229-230, 249-250), and the book loses its magic for a century.
static func read_book(ch: Dictionary, id: String) -> Dictionary:
	var it = item(ch, id)
	var ab := ItemRules.score_book(it) if it is Dictionary and int(U.num(it.get("quantity", 1))) > 0 else ""
	if ab == "":
		return {"ok": false}
	var own_was := int(Rules.own_scores(ch).get(ab, 10))
	if own_was >= 30:
		return {"ok": false, "why": "already 30"}
	var nm := str(it.get("name", "")).strip_edges()
	var y24 := Edition.is_2024(ch)
	var was := int(Rules.compute(ch).abilities[ab].score)
	if not (ch.get("modifiers") is Array):
		ch["modifiers"] = []
	var m := {"type": "bonus", "subType": Rules.FULL[ab] + "-score", "value": 2, "max": 30, "source": nm, "from": nm, "book": true}
	if not y24:
		m["capUp"] = 2
	ch.modifiers.append(m)
	var before: Dictionary = it.duplicate(true)
	var copy := ""
	var spent := func(b: Dictionary) -> void:
		b.merge({"name": "%s (read)" % nm, "magic": false, "rarity": null, "read": true,
			"description": "Once a %s. Its magic is gone for a century." % nm}, true)
	if int(U.num(it.get("quantity", 1))) > 1:
		it["quantity"] = int(U.num(it.quantity)) - 1
		copy = add_item(ch, it.duplicate(true).merged({"quantity": 1}, true))
		spent.call(item(ch, copy))
	else:
		spent.call(it)
	var now := int(Rules.compute(ch).abilities[ab].score)
	return {"ok": true, "name": nm, "ab": ab, "was": was, "now": now, "own_was": own_was, "own": int(Rules.own_scores(ch)[ab]), "cap": Rules.score_cap(ch, ab), "y24": y24,
		"id": id, "before": before, "copy": copy, "mod": m}

# A tap by mistake: r is what read_book gave. The score goes back, and the book has its magic again.
static func unread_book(ch: Dictionary, r: Dictionary) -> bool:
	var it = item(ch, str(r.get("id", "")))
	var at := U.ag(ch, "modifiers").rfind(r.get("mod"))
	if at < 0 or (str(r.copy) == "" and not it is Dictionary):
		return false
	ch.modifiers.remove_at(at)
	if str(r.copy) != "":
		remove_item(ch, str(r.copy))
		if it is Dictionary:
			it["quantity"] = int(U.num(it.get("quantity"))) + 1
		else:  # the other one is gone since
			ch.items.append((r.before as Dictionary).duplicate(true).merged({"quantity": 1}, true))
		return true
	for k in ["name", "magic", "rarity", "description"]:
		if r.before.has(k):
			it[k] = r.before[k]
		else:
			it.erase(k)
	it.erase("read")
	return true

# q of a pack that came as its things, taken back by the DM: what was gone already, or null when there's none.
static func take_pack(ch: Dictionary, name: String, q: int):
	var boxes := U.ag(ch, "items").filter(func(x): return str(x.get("pack", "")).to_lower() == name.to_lower() and name != "")
	if boxes.is_empty():
		return null
	var box: Dictionary = boxes[-1]
	var gone := []
	var inside := SRDItems.pack_items({"name": name}, _rules(ch))
	inside.reverse()  # the container last: what else is in it stays with the character
	for e in inside:
		var n := int(e.quantity) * q
		var had := U.ag(ch, "items").filter(func(x): return is_same(x, box) if is_same(e, inside[-1]) else (str(x.get("containerId")) == str(box.id) and str(x.name) == str(e.name)))
		var left := (int(U.num(had[0].get("quantity", 1))) if had.size() else 0) - n
		if left < 0:
			gone.append("%d %s" % [-left, str(e.name)])
		if had.size() and left > 0:
			set_quantity(ch, str(had[0].id), left)
		elif had.size():
			remove_item(ch, str(had[0].id))
	return gone

# Item charges back on a rest: short-rest ones on any rest; long-rest and dawn ones on a long
# rest. A dawn item whose text says how many ("regains 1d6 + 1") rolls that; else all of them.
# Returns ["Wand of Magic Missiles: +5 (1d6 + 1)", …].
static func recharge_items(ch: Dictionary, long: bool) -> Array:
	var out := []
	for it in U.ag(ch, "items"):
		var c = it.get("charges")
		if not (c is Dictionary) or int(U.num(c.get("used"))) == 0 or ItemSpells.family(str(it.get("name", ""))) == "Luck Blade":
			continue  # (a Luck Blade's Wishes never come back)
		var r := str(c.get("reset", "other"))
		if not (r == "short" or (long and (r == "long" or r == "dawn"))):
			continue
		var used := int(U.num(c.used))
		var back := used
		var how := ""
		if r == "dawn":
			var m := RegEx.create_from_string("(\\d+)d(\\d+)(?:\\s*\\+\\s*(\\d+))?").search(str(c.get("resetText", "")) + " " + str(it.get("description", "")))
			if str(c.get("resetText", "")).contains("regains 1 expended charge"):
				back = 1  # 2024's Rod of Resurrection (the d20 in its words is for the last charge)
			elif m != null:
				back = int(m.get_string(3)) if m.get_string(3) != "" else 0
				for k in int(m.get_string(1)):
					back += randi_range(1, int(m.get_string(2)))
				how = " (%s)" % m.get_string(0)
		back = mini(back, used)
		c["used"] = used - back
		out.append("%s: +%d%s" % [it.get("name"), back, how])
	return out

# ---------- coins ----------

const COINS := ["pp", "gp", "ep", "sp", "cp"]
const COIN_CP := {"pp": 1000, "gp": 100, "ep": 50, "sp": 10, "cp": 1}

static func coins_cp(ch: Dictionary) -> int:
	var n := 0
	for k in COINS:
		n += int(U.num(U.dg(ch, "currency").get(k))) * COIN_CP[k]
	return n

static func coins_count(ch: Dictionary) -> int:
	var n := 0
	for k in COINS:
		n += int(U.num(U.dg(ch, "currency").get(k)))
	return n

static func set_coin(ch: Dictionary, k: String, n: int) -> void:
	if not (ch.get("currency") is Dictionary):
		ch["currency"] = {}
	ch.currency[k] = maxi(0, n)

static func receive(ch: Dictionary, n: int, k: String) -> void:
	set_coin(ch, k, int(U.num(U.dg(ch, "currency").get(k))) + maxi(0, n))

# "7 gp 5 sp" of so many cp, and as coins: [[7, "gp"], [5, "sp"]].
static func coins_of(cp: int) -> Array:
	return [[cp / 100, "gp"], [cp % 100 / 10, "sp"], [cp % 10, "cp"]].filter(func(x): return x[0] > 0)

# One sold for half its price (core/srd_items.gd sells_for): the coins it brought, [] when nobody pays for it.
static func sell_one(ch: Dictionary, id: String) -> Array:
	var it = item(ch, id)
	var got: Array = coins_of(SRDItems.sells_for(it, _rules(ch))) if it is Dictionary and int(U.num(it.get("quantity", 1))) > 0 else []
	if got.is_empty():
		return []
	for x in got:
		receive(ch, int(x[0]), str(x[1]))
	if int(U.num(it.get("quantity", 1))) > 1:
		set_quantity(ch, id, int(U.num(it.quantity)) - 1)
	else:
		remove_item(ch, id)
	return got

# Pay n coins of kind k. Two ways, as players like:
# "exact": only coins of that kind (false if there aren't enough of them);
# "change": that kind first, then the smallest larger coin that covers the rest (change comes
# back in gp, sp and cp), and only then smaller coins. False when there isn't enough money.
# Nothing changes when it returns false.
static func pay(ch: Dictionary, n: int, k: String, mode := "change") -> bool:
	var cur := U.dg(ch, "currency")
	var have := {}
	for c in COINS:
		have[c] = int(U.num(cur.get(c)))
	n = maxi(0, n)
	if mode == "exact":
		if have[k] < n:
			return false
		set_coin(ch, k, have[k] - n)
		return true
	var need := n * int(COIN_CP[k])
	if need > coins_cp(ch):
		return false
	var take: int = mini(have[k], n)
	have[k] -= take
	need -= take * int(COIN_CP[k])
	for c in ["cp", "sp", "ep", "gp", "pp"]:  # break larger coins, smallest kind first
		if need <= 0:
			break
		if COIN_CP[c] <= COIN_CP[k]:
			continue
		var use := mini(have[c], ceili(float(need) / COIN_CP[c]))
		have[c] -= use
		need -= use * int(COIN_CP[c])
	for c in ["pp", "gp", "ep", "sp", "cp"]:  # then smaller coins, largest first
		if need <= 0:
			break
		if COIN_CP[c] >= COIN_CP[k]:
			continue
		var use := mini(have[c], ceili(float(need) / COIN_CP[c]))
		have[c] -= use
		need -= use * int(COIN_CP[c])
	var change := -need
	for c in ["gp", "sp", "cp"]:
		have[c] += change / int(COIN_CP[c])
		change %= int(COIN_CP[c])
	for c in COINS:
		set_coin(ch, c, have[c])
	return true

# One damage die with Great Weapon Fighting (year: the attack's "gwf", "" without it): [what it
# counts for, its text]. 2014: a 1 or 2 is rolled again, once, and the new roll stands ("2→5");
# 2024: a 1 or 2 counts as a 3 ("1→3"). Duet's night list, 2026-12-19.
static func gwf_die(r: int, die: int, year: String) -> Array:
	if r > 2 or year == "":
		return [r, str(r)]
	var nr := 3 if year == "2024" else randi_range(1, die)
	return [nr, "%d→%d" % [r, nr]]

# Roll a dice expression like "2d4+2" or "1d4 + 1": {total, text "2d4+2 (3, 1) + 2"}.
static var last_dice := []  # each die roll() rolled, [sides, what it showed]: for the 3D dice (take_dice)

# The dice rolled since the last call, and a clean slate (called before a roll too, for that).
static func take_dice() -> Array:
	var out := last_dice
	last_dice = []
	return out

static func roll(expr: String) -> Dictionary:
	var m := RegEx.create_from_string("(\\d+)d(\\d+)\\s*([+-]\\s*\\d+)?").search(expr)
	if m == null:
		return {"total": expr.to_int(), "text": expr}
	var n := int(m.get_string(1))
	var die := int(m.get_string(2))
	var bonus := int(m.get_string(3).replace(" ", "")) if m.get_string(3) != "" else 0
	var rolls := []
	var sum := bonus
	for i in n:
		var r := randi_range(1, die)
		rolls.append(str(r))
		sum += r
		last_dice.append([die, r])
	if last_dice.size() > 60:
		last_dice = last_dice.slice(-60)
	var txt := "%dd%d (%s)" % [n, die, ", ".join(rolls)]
	if bonus != 0:
		txt += " %s %d" % ["+" if bonus > 0 else "−", absi(bonus)]
	return {"total": sum, "text": txt}

# Use an item: spends `charges` charges (items with charges) or one of it (consumables), and
# rolls what it does. heal_me: a healing roll is added to the character's hit points.
# Returns {ok, title, text, total} for the roll message; ok false when nothing was left.
# One of a Healer's Kit's ten uses (one that came without a count gets it). Two in one row: when the one in hand is
# empty, the next, whole. The uses left in the one in hand; -1 with none left at all.
static func kit_spend(it: Dictionary, n := 1) -> int:
	if not (it.get("charges") is Dictionary) or int(U.num(it.charges.get("max"))) <= 0:
		it["charges"] = {"max": SRDItems.KIT_USES, "used": 0, "reset": "other"}
	var c: Dictionary = it.charges
	var most := int(U.num(c.max))
	var used := int(U.num(c.get("used")))
	var more := int(U.num(it.get("quantity", 1))) - 1
	if used >= most:
		if more < 1:
			return -1
		used = 0
		more -= 1
	used = mini(most, used + n)
	if used >= most and more > 0:
		used = 0
		more -= 1
	c["used"] = used
	it["quantity"] = more + 1
	return most - used

static func is_kit(it: Dictionary) -> bool:
	return str(it.get("name", "")).strip_edges().to_lower().begins_with("healer's kit")

# A jar of Restorative Ointment "contains 1d4 + 1 doses" (SRD 5.1 page 235): rolled as it's opened, and kept on it (doses).
static func is_jar(it: Dictionary) -> bool:
	return str(it.get("name", "")).strip_edges().to_lower().begins_with("restorative ointment")

# One of it used up: a dose of an open jar, else one of its number. back_one: an Undo's, the same way back.
static func take_one(it: Dictionary) -> void:
	if is_jar(it):
		var left := int(U.num(it.get("doses")))
		left = (left if left > 0 else randi_range(1, 4) + 1) - 1
		if left > 0:
			it["doses"] = left
			return
		it.erase("doses")
	it["quantity"] = int(U.num(it.get("quantity", 1))) - 1

static func back_one(it: Dictionary) -> void:
	if is_jar(it):
		it["doses"] = int(U.num(it.get("doses"))) + 1
		if int(it.doses) > 1:
			return
	it["quantity"] = int(U.num(it.get("quantity"))) + 1

static func use_item(ch: Dictionary, id: String, charges := 1, heal_me := false) -> Dictionary:
	var it = item(ch, id)
	if not (it is Dictionary):
		return {"ok": false}
	var c = it.get("charges")
	var nm := str(it.get("name", "Item"))
	# Dead: a healing potion doesn't bring you back, and isn't used up (Duet's code check, 2026-12-17).
	if heal_me and heal_blocked(ch) != "" and str(SRDItems.use_of(it).get("kind", "")) == "heal":
		return {"ok": false, "title": nm, "text": heal_blocked(ch)}
	if c is Dictionary and U.num(c.get("max")) > 0:
		var left := int(U.num(c.max)) - int(U.num(c.get("used")))
		if left <= 0 and not (is_kit(it) and int(U.num(it.get("quantity", 1))) > 1):
			return {"ok": false, "title": nm, "text": "No charges left."}
		charges = clampi(charges, 1, maxi(1, left))
		if is_kit(it):
			kit_spend(it, charges)
		else:
			c["used"] = int(U.num(c.get("used"))) + charges
	else:
		if int(U.num(it.get("quantity"))) <= 0:
			return {"ok": false, "title": nm, "text": "None left."}
		take_one(it)
		charges = 1
	var u: Dictionary = SRDItems.use_of(it, _rules(ch))
	var title := nm + (" · %d charge%s" % [charges, "s" if charges > 1 else ""] if c is Dictionary else "")
	if u.is_empty():
		var rest := "%d charges left" % (int(U.num(c.max)) - int(U.num(c.used))) if c is Dictionary else "%d left" % int(U.num(it.quantity))
		return {"ok": true, "title": title, "text": "Used. " + rest + ".", "total": "", "extra": charges - 1}
	var parts := []
	var total := 0
	var count := int(u.get("count", 1)) + (charges - 1 if u.has("each") else 0)
	for i in count:
		var r := roll(str(u.roll))
		total += int(r.total)
		parts.append(r.text if count == 1 else "%s = %d" % [r.text, r.total])
	var text := ""
	if count > 1:
		text = "%d %ss, %s each:\n%s" % [count, u.each, u.roll, "\n".join(parts)]
	else:
		text = parts[0]
	if u.kind == "heal":
		if heal_me:
			heal(ch, total)
			var hp: Dictionary = Rules.compute(ch).hitPoints
			text += "\nHealed %d: now %d / %d HP" % [total, hp.current, hp.max]
			for x in load("res://core/lay_hands.gd").end_on(ch, U.ag(u, "cure")):
				text += "\n%s ends" % x
		else:
			text += " hit points"
	else:
		text += " %s damage" % u.get("type", "")
		if u.has("note"):
			text += " (%s)" % u.note
	# How much more than one plain use this was (extra darts, extra charges), for how long
	# the roll message stays up.
	var extra := count - int(u.get("count", 1)) if u.has("each") else charges - 1
	return {"ok": true, "title": title, "text": text, "total": total, "extra": maxi(0, extra), "kind": str(u.kind)}

# ---------- the rail's quick actions (tablet, sheet folded) ----------
# Keys: "a:<attack name>" for a weapon or unarmed attack, "s:<spell name>" for a spell.
# state.railUses counts taps (rail and sheet); state.railPins are the player's own picks.

const RAIL_ATTACKS := 2
const RAIL_SPELLS := 3

static func count_use(ch: Dictionary, key: String) -> void:
	var st := _state(ch)
	if not (st.get("railUses") is Dictionary):
		st["railUses"] = {}
	st.railUses[key] = int(U.num(st.railUses.get(key))) + 1

static func rail_pins(ch: Dictionary) -> Array:
	var p = _state(ch).get("railPins")
	return p if p is Array else []

static func is_pinned(ch: Dictionary, key: String) -> bool:
	return key in rail_pins(ch)

static func set_pin(ch: Dictionary, key: String, on: bool) -> void:
	var pins := rail_pins(ch).duplicate()
	pins.erase(key)
	if on:
		pins.append(key)
	_state(ch)["railPins"] = pins

# The average of "2d6+3" (a guess at what hits hardest before anything was tapped).
static func avg_dice(expr: String) -> float:
	var m := RegEx.create_from_string("(\\d+)d(\\d+)\\s*([+-]\\s*\\d+)?").search(expr)
	if m == null:
		return float(expr.to_int())
	return int(m.get_string(1)) * (int(m.get_string(2)) + 1) / 2.0 + (int(m.get_string(3).replace(" ", "")) if m.get_string(3) != "" else 0)

static func _spell_avg(sp: Dictionary) -> float:
	var dm = sp.get("computed", {}).get("damage")
	if dm is Dictionary:
		return avg_dice(str(dm.get("dice", ""))) + U.num(dm.get("bonus"))
	if sp.get("healing") != null:
		return avg_dice(str(sp.healing)) * 0.8
	return 0.0

# What the rail shows: pinned ones first, then the most tapped, then the hardest hitting,
# up to 2 attacks and 3 spells (more when more are pinned).
# [{kind: "attack", key, a: attack} | {kind: "spell", key, i: index into s.spells}]
static func rail_picks(ch: Dictionary, s: Dictionary) -> Array:
	var uses = _state(ch).get("railUses")
	if not (uses is Dictionary):
		uses = {}
	var pins := rail_pins(ch)
	var atk := []
	for a in U.ag(s, "attacks"):
		if a.get("kind") != "spell":
			atk.append({"kind": "attack", "key": "a:" + str(a.name), "a": a, "avg": avg_dice(str(a.get("damage", ""))) - (5.0 if a.get("kind") == "unarmed" else 0.0)})
	var spl := []
	var spells := U.ag(s, "spells")
	for i in spells.size():
		var sp: Dictionary = spells[i]
		var key := "s:" + str(sp.name)
		var avg := _spell_avg(sp)
		var castable: bool = int(U.num(sp.get("level"))) == 0 or sp.get("prepared", false)
		if key in pins or (castable and (avg > 0 or int(U.num(uses.get(key))) > 0)):
			spl.append({"kind": "spell", "key": key, "i": i, "avg": avg + (0.0 if int(U.num(sp.get("level"))) == 0 else 0.5)})
	var order := func(list: Array, n: int) -> Array:
		list.sort_custom(func(x, y):
			var px: int = pins.find(x.key)
			var py: int = pins.find(y.key)
			if (px >= 0) != (py >= 0):
				return px >= 0
			if px >= 0:
				return px < py
			var ux := int(U.num(uses.get(x.key)))
			var uy := int(U.num(uses.get(y.key)))
			if ux != uy:
				return ux > uy
			return x.avg > y.avg)
		var pinned := list.filter(func(x): return x.key in pins).size()
		return list.slice(0, maxi(n, pinned))
	return order.call(atk, RAIL_ATTACKS) + order.call(spl, RAIL_SPELLS)

# ---------- status: conditions, exhaustion, concentration, inspiration, the next roll ----------
# state.conditions [{name, level}] (as D&D Beyond's; Exhaustion has a level), state.inspiration,
# state.concentration (a spell's name, "" when none), state.nextRoll ("adv", "dis" or "").

const CONDITIONS := ["Blinded", "Charmed", "Deafened", "Frightened", "Grappled", "Incapacitated", "Invisible",
	"Paralyzed", "Petrified", "Poisoned", "Prone", "Restrained", "Stunned", "Unconscious"]
# These end concentration (each is or includes Incapacitated).
const INCAPACITATING := ["Incapacitated", "Paralyzed", "Petrified", "Stunned", "Unconscious"]
# One line each, from the SRD's conditions (both editions agree on these parts).
const CONDITION_RULES := {
	"Blinded": "Can't see. Your attacks have disadvantage; attacks against you have advantage.",
	"Charmed": "Can't attack the charmer. The charmer has advantage on social checks with you.",
	"Deafened": "Can't hear; fails any check that needs hearing.",
	"Frightened": "Disadvantage on checks and attacks while the source of your fear is in sight. Can't move closer to it.",
	"Grappled": "Speed 0.",
	"Incapacitated": "No actions or reactions. Concentration ends.",
	"Invisible": "Your attacks have advantage; attacks against you have disadvantage.",
	"Paralyzed": "Incapacitated, can't move or speak. Fails STR and DEX saves. Hits within 5 ft are critical.",
	"Petrified": "Turned to stone, incapacitated. Fails STR and DEX saves. Resistance to all damage.",
	"Poisoned": "Disadvantage on attack rolls and ability checks.",
	"Prone": "Your attacks have disadvantage. Crawl, or stand up for half your speed.",
	"Restrained": "Speed 0. Your attacks and DEX saves have disadvantage; attacks against you have advantage.",
	"Stunned": "Incapacitated. Fails STR and DEX saves. Attacks against you have advantage.",
	"Unconscious": "Incapacitated, prone, drops what it holds. Fails STR and DEX saves. Hits within 5 ft are critical.",
}

static func conditions(ch: Dictionary) -> Array:
	var out := U.ag(_state(ch), "conditions").filter(func(c): return str(c.get("name")) != "Exhaustion").map(func(c): return str(c.get("name")))
	if _state(ch).get("hushed", false) and not "Deafened" in out:
		out.append("Deafened")  # inside a Silence on the map (core/table_net.gd _hush_tick)
	return out

# On the sheet itself, not only while they're inside a Silence: what a cure can end, and its Undo put back.
static func on_sheet(ch: Dictionary, name: String) -> bool:
	return U.ag(_state(ch), "conditions").any(func(c): return c is Dictionary and str(c.get("name", "")) == name)

static func has_condition(ch: Dictionary, name: String) -> bool:
	return name in conditions(ch)

# Add or end a condition. Returns the spell whose concentration it ended ("" if none).
# Unconscious brings Prone, both years ("falls prone"; "You have the Incapacitated and Prone conditions"), which
# stays when it ends (Duet's night list, 2026-12-24: only the drop to 0 HP did, _go_down). undo: it's taken
# back (the DM's Undo of the hit), so the Prone it brought goes too (state.fell).
static func set_condition(ch: Dictionary, name: String, on: bool, undo := false) -> String:
	if on and immune_to(ch, name) != "":
		return ""  # immune (a Periapt of Proof against Poison): it doesn't take hold
	var st := _state(ch)
	if name == "Unconscious":
		if on and not has_condition(ch, "Unconscious") and not has_condition(ch, "Prone"):
			set_condition(ch, "Prone", true)
			if has_condition(ch, "Prone"):
				st["fell"] = true
		elif not on and st.get("fell", false) == true:
			st.erase("fell")
			var seat = st.get("unseated")
			st.erase("unseated")
			if undo:
				set_condition(ch, "Prone", false)
				if seat != null:
					st["unseated"] = seat
					load("res://core/steed.gd").reseat(ch)
	elif name == "Prone":
		st.erase("fell")  # stood up, or put on by hand: not the faint's any more
		st.erase("unseated")
	if not on and not ItemPlay.cond_time(ch, name).is_empty():
		ItemPlay._put(ch, ItemPlay.all_on(ch).filter(func(r): return not (str(r.get("kind", "")) == "cond" and str(r.get("fam", "")) == name)))
	var list: Array = U.ag(st, "conditions").filter(func(c): return str(c.get("name")) != name)
	if on:
		list.append({"name": name, "level": null})
	st["conditions"] = list
	if st.get("heldConds") is Dictionary:
		st.heldConds.erase(name)  # (hold_cond puts it back, when a spell holds this one)
		if st.heldConds.is_empty():
			st.erase("heldConds")
	if st.get("downConds") is Array:
		# Set or taken off by hand (stood up): no longer the drop's to take back.
		var left: Array = (st.downConds as Array).filter(func(n): return n != name)
		if left.is_empty():
			st.erase("downConds")
		else:
			st["downConds"] = left
	if name == "Poisoned" and not on and ItemPlay.cond_time(ch, "Paralyzed").get("while", "") == name and not U.dg(st, "heldConds").has("Paralyzed"):
		set_condition(ch, "Paralyzed", false, undo)  # "paralyzed while poisoned in this way" (core/table_net.gd _zero_on)
	if name == "Invisible" and not on:
		load("res://core/hide.gd").stop(ch)  # (2024's Hide gave it: no longer hidden either)
	if on and name == "Unconscious" and st.get("heldConds") is Dictionary and st.heldConds.get("Incapacitated") is Dictionary and str(st.heldConds.Incapacitated.get("spell", "")) == "Sleep":
		st.heldConds["Unconscious"] = (st.heldConds.Incapacitated as Dictionary).duplicate()  # 2024's second failed save
	if on:
		Effects.rage_cond(ch, name, name in INCAPACITATING)  # 2014 Unconscious, 2024 Incapacitated: Rage ends
		_shape_ends(ch, name)  # and Wild Shape, by the same steps
		if name in INCAPACITATING:
			Effects.set_on(ch, "Draconic Flight", false)  # "or have the Incapacitated condition" (SRD 5.2)
			Effects.set_on(ch, "Superior Defense", false)  # "until you have the Incapacitated condition"
			ItemPlay.cond_ends(ch, name, true)  # a paladin's Divine Sense too; 2014's Sacred Weapon with Unconscious
	if on and name in INCAPACITATING:
		return end_concentration(ch)
	return ""

# The same for this character's year (or y: core/turn_due.gd year): 2024's Grappled does more.
static func condition_rule(ch: Dictionary, c: String, y := "") -> String:
	if Lasting.is_one(c):
		return Lasting.rule(c, (y if y != "" else _rules(ch)) == "2024")
	return str(CONDITION_RULES.get(c, "")) + (" Your attacks have disadvantage against anyone but the one holding you." if c == "Grappled" and _rules(ch) == "2024" else "")

# A condition another's spell holds on this character by their concentration (Entangle, Fear: a failed save
# in core/table_net.gd take_hit): state.heldConds {condition: {spell, from: their device}}. free_held: the
# spell ended, so those come off (the names); one taken off by hand meanwhile isn't its any more.
static func hold_cond(ch: Dictionary, name: String, spell: String, from: String) -> void:
	var st := _state(ch)
	if not (st.get("heldConds") is Dictionary):
		st["heldConds"] = {}
	st.heldConds[name] = {"spell": spell, "from": from}

# It has that condition already, and a second effect puts it on (SRD 5.1: "each instance of the condition has its
# own duration"): a second spell waits behind the first, so either's end leaves the other's; an effect with no
# spell to end (spell "") keeps it on whatever the spells do. A timed one runs by its own rounds: as before.
static func hold_also(ch: Dictionary, name: String, spell: String, from: String) -> void:
	var st := _state(ch)
	if not (st.get("heldConds") is Dictionary) or not (st.heldConds.get(name) is Dictionary):
		return  # nobody's spell: on until it's taken off
	if spell == "":
		st.heldConds.erase(name)
		if st.heldConds.is_empty():
			st.erase("heldConds")
		return
	var h: Dictionary = st.heldConds[name]
	var l: Array = [h] + (h.get("more", []) if h.get("more") is Array else [])
	if not l.any(func(x): return str(x.get("spell", "")) == spell and str(x.get("from", "")) == from):
		h["more"] = (l.slice(1) + [{"spell": spell, "from": from}]).slice(0, 8)

# What holds a condition this character has: [{spell, from}], spell "" when no spell does.
static func holds(ch: Dictionary, name: String) -> Array:
	var held = _state(ch).get("heldConds")
	if not (held is Dictionary) or not (held.get(name) is Dictionary):
		return [{"spell": "", "from": ""}]
	var h: Dictionary = held[name]
	return [{"spell": h.get("spell", ""), "from": h.get("from", "")}] + (h.more if h.get("more") is Array else [])

# These hold it now (an Undo took one away: core/table_net.gd _cond_less): one with no spell keeps it on
# whatever the spells do.
static func holds_put(ch: Dictionary, name: String, l: Array) -> void:
	var st := _state(ch)
	if st.get("heldConds") is Dictionary:
		st.heldConds.erase(name)
		if st.heldConds.is_empty():
			st.erase("heldConds")
	if l.is_empty() or l.any(func(x): return str(x.spell) == ""):
		return
	hold_cond(ch, name, str(l[0].spell), str(l[0].from))
	for x in l.slice(1):
		hold_also(ch, name, str(x.spell), str(x.from))

static func free_held(ch: Dictionary, spell: String, from: String) -> Array:
	var held = _state(ch).get("heldConds")
	if not (held is Dictionary):
		held = {}
	var kept = _state(ch).get("rageMind")
	if kept is Array:  # held off by Mindless Rage: it won't come back
		_state(ch)["rageMind"] = (kept as Array).filter(func(e): return not (e.get("held") is Dictionary and str(e.held.get("spell", "")) == spell and str(e.held.get("from", "")) == from))
	var its := func(h) -> bool: return h is Dictionary and str(h.get("spell", "")) == spell and str(h.get("from", "")) == from
	for n in (held as Dictionary).keys():
		if held[n] is Dictionary and held[n].get("more") is Array:  # two spells hold it (hold_also): the other stays
			var stay: Array = ([{"spell": held[n].get("spell"), "from": held[n].get("from")}] + (held[n].more as Array)).filter(func(h): return not its.call(h))
			held[n] = (stay[0] as Dictionary).merged({"more": stay.slice(1)} if stay.size() > 1 else {})
	var gone: Array = (held as Dictionary).keys().filter(func(n): return its.call(held[n]))
	for n in gone:
		set_condition(ch, str(n), false)
	return gone

# What makes this character immune to a condition (both years: "immunity" modifiers, an item's or a
# feature's, D&D Beyond's alike), its source's name, or "".
static func immune_to(ch: Dictionary, name: String) -> String:
	var sub := name.to_lower()
	if sub == "poisoned" and has_condition(ch, "Petrified"):
		return "Petrified"  # both years
	if sub in ["charmed", "frightened"] and Effects.is_on(ch, "Rage") and Effects.has_feature(ch, "Mindless Rage"):
		return "Mindless Rage"  # both years: "can't be charmed or frightened while raging"
	var au := aura_no(ch, name)
	if au != "":
		return au
	for m in Rules.active_modifiers(ch):
		if str(m.get("type", "")) == "immunity" and str(m.get("subType", "")) == sub:
			return str(U.orv(m.get("from"), U.orv(m.get("source"), "")))
	return ""

# In a paladin's Aura of Courage (Frightened) or Aura of Devotion (Charmed), an ally's as the table last saw
# (core/table_net.gd _aura_check): whose it is, "" when not. Both years: "you and friendly creatures within 10 feet
# of you can't be frightened while you are conscious" (SRD 5.1); "You and your allies have Immunity to the
# Frightened condition while in your Aura of Protection. If a Frightened ally enters the aura, that condition has
# no effect on that ally while there" (SRD 5.2): so one that's on stays on the sheet and does nothing (d20_effects).
static func aura_no(ch: Dictionary, name: String) -> String:
	var au = _state(ch).get("aura")
	return "%s's aura" % str(au.get("no_by", "a paladin")) if au is Dictionary and name in U.ag(au, "no") else ""

static func exhaustion(ch: Dictionary) -> int:
	for c in U.ag(_state(ch), "conditions"):
		if str(c.get("name")) == "Exhaustion":
			return int(U.num(c.get("level")))
	return 0

# keep_hp: the hit points stay as they were, within the maximum, when 2014's level 4 halves it or
# gives it back (core/engine.gd): down to the new maximum at most, and no heal on the way back up. A
# long rest heals in full, so it doesn't keep them.
static func set_exhaustion(ch: Dictionary, level: int, keep_hp := true) -> void:
	var hp0: Dictionary = Rules.compute(ch).hitPoints if keep_hp else {}
	var st := _state(ch)
	var list: Array = U.ag(st, "conditions").filter(func(c): return str(c.get("name")) != "Exhaustion")
	if level > 0:
		list.append({"name": "Exhaustion", "level": clampi(level, 1, 6)})
	st["conditions"] = list
	if keep_hp and int(hp0.max) > 0:
		var mx := int(Rules.compute(ch).hitPoints.max)
		if mx != int(hp0.max):
			st["damage"] = maxi(0, mx - mini(int(hp0.current), mx))

static func exhaustion_rule(ch: Dictionary, level: int) -> String:
	if level <= 0:
		return "No exhaustion."
	if _rules(ch) == "2024":
		return "Level %d: −%d on every d20 test, speed −%d ft.%s A long rest removes a level." % [level, 2 * level, 5 * level, " Level 6 is death." if level >= 6 else ""]
	var parts := ["disadvantage on ability checks", "speed halved", "disadvantage on attacks and saves", "hit point maximum halved", "speed 0", "death"]
	return "Level %d: %s. A long rest removes a level." % [level, ", ".join(parts.slice(0, level))]

static func inspiration(ch: Dictionary) -> bool:
	return U.truthy(_state(ch).get("inspiration"))

static func set_inspiration(ch: Dictionary, on: bool) -> void:
	_state(ch)["inspiration"] = on

# A bard's Bardic Inspiration die, held on this sheet (Duet's SRD gaps, 2026-12-20, #8; the owner's
# design): state.inspired = {die, from (the bard's name), rules (the bard's year), at (when it came,
# by this device's clock)}. The bard's device sends it (ui/turn_ui.gd _bonus_go), this one keeps it
# (core/table_net.gd _heal_in) and offers it after a d20 roll (core/again.gd: ui/sheet.gd _again,
# ui/save_ask.gd). Both years: "A creature can have only one Bardic Inspiration die at a time", so
# a new one replaces the old. SRD 5.1: once within the next 10 minutes; SRD 5.2: once within the
# next hour. By this world's clock, unless the DM uses the game clock (core/clock.gd: then only its
# time counts); a rest ends it (an hour at least, longer than both).
const INSPIRED_FOR := {"2014": 600, "2024": 3600}

# The die held, {} when none or its time is up.
static func inspired(ch: Dictionary, now := -1.0) -> Dictionary:
	var x = _state(ch).get("inspired")
	if not (x is Dictionary) or int(x.get("die", 0)) <= 0:
		return {}
	if now < 0:
		if Clock.holds(ch, "bard:%d" % int(U.num(x.get("at", 0)))):
			return x  # the game clock ends it
		now = Time.get_unix_time_from_system()
	return x if now - float(x.get("at", 0)) < inspired_for(x) else {}

static func inspired_raw(ch: Dictionary) -> Dictionary:
	var x = _state(ch).get("inspired")
	return x if x is Dictionary else {}

# How long a held die lasts, in seconds, by the bard's year.
static func inspired_for(x: Dictionary) -> int:
	return int(INSPIRED_FOR.get("2024" if str(x.get("rules", "")) == "2024" else "2014"))

# Minutes left on the held die (at least 1 while it lasts), 0 when none.
static func inspired_left(ch: Dictionary) -> int:
	var x := inspired(ch)
	if x.is_empty():
		return 0
	var k := "bard:%d" % int(U.num(x.get("at", 0)))
	if Clock.holds(ch, k):
		return maxi(1, ceili(Clock.left_of(ch, k, inspired_for(x)) / 60.0))
	return maxi(1, ceili((float(x.at) + inspired_for(x) - Time.get_unix_time_from_system()) / 60.0))

static func set_inspired(ch: Dictionary, die: int, from: String, rules: String) -> void:
	_state(ch)["inspired"] = {"die": die, "from": from, "rules": "2024" if rules == "2024" else "2014", "at": Time.get_unix_time_from_system()}

static func drop_inspired(ch: Dictionary) -> void:
	_state(ch).erase("inspired")

static func concentration(ch: Dictionary) -> String:
	return str(U.orv(_state(ch).get("concentration"), ""))

# Start concentrating on a spell. Returns the spell it replaces ("" if none or the same).
# fight_id: the fight it's cast in ("" out of one), so the fight's end can end it (end_of_fight).
# level: the slot it was cast with (0: not known), for how long it lasts (spell_rounds).
static func concentrate(ch: Dictionary, spell: String, fight_id := "", level := 0) -> String:
	var was := concentration(ch)
	_goes_off(ch, was)
	load("res://core/srd_spells.gd").end_later(ch, spell)  # (one that went off, cast or taken up again)
	_state(ch).erase("grown")
	_state(ch).erase("concDue")
	_state(ch)["concentration"] = spell
	_state(ch)["concFight"] = fight_id
	_state(ch)["concAt"] = int(Time.get_unix_time_from_system())  # this casting, for the game clock (core/clock.gd)
	_state(ch).erase("heldOut")
	if level > 0:
		_state(ch)["concLevel"] = level
	else:
		_state(ch).erase("concLevel")
	return was if was != spell else ""

# A readied spell, both years: "you cast it as normal but hold its energy", and "holding onto the spell's magic
# requires concentration": its slot is spent as it's readied (ui/sheet.gd ready_spell), and what's concentrated on is
# "Fireball, readied" until it goes off, the concentration breaks or the next turn starts (core/table_net.gd my_turn).
const HELD := ", readied"

static func held_spell(ch: Dictionary) -> String:
	var c := concentration(ch)
	return c.trim_suffix(HELD) if c.ends_with(HELD) else ""

# It's going off (ui/sheet.gd _ready_out): cast now with the slot spent already.
static func held_out(ch: Dictionary, sp: Dictionary) -> bool:
	return _state(ch).get("heldOut", false) == true and held_spell(ch) == str(sp.get("name", "")) and not (sp.get("item") is Dictionary)

# A casting of a minute or more, a ritual's too (10 minutes longer), takes concentration all the while (SRD
# 5.1 and 5.2, "Longer Casting Times"), so it ends the spell held, one that needs none itself too. "1 action
# or 8 hours" (Plant Growth) is the action.
static func long_cast(sp: Dictionary, ritual := false) -> bool:
	return ritual or RegEx.create_from_string("(?i)(^|\\+)\\s*\\d+\\s*(minute|hour|day)").search(str(U.orv(sp.get("castingTime"), ""))) != null

# The hits whose concentration save isn't made yet, each its damage (state.concDue). Kept with the
# character until it's answered: the question was only a pop-up on the sheet, and anything from the
# table that redrew the sheet closed it for good (game night 2026-12-18: Charlie failed the save and
# Shield of Faith's +2 AC stayed).
static func conc_due(ch: Dictionary) -> Array:
	var d = _state(ch).get("concDue")
	return d.map(func(n): return int(n)) if d is Array and concentration(ch) != "" else []

static func conc_due_set(ch: Dictionary, hits: Array) -> void:
	if hits.is_empty() or concentration(ch) == "" or conc_proof(ch) != "":
		_state(ch).erase("concDue")
	else:
		_state(ch)["concDue"] = hits

# What keeps damage from ending the concentration on now, so there's no save to make: a 2024 ranger 13's Relentless
# Hunter, "Taking damage can't break your Concentration on Hunter's Mark" (SRD 5.2). "" with nothing.
static func conc_proof(ch: Dictionary) -> String:
	return "Relentless Hunter" if _rules(ch) == "2024" and Effects.has_feature(ch, "Relentless Hunter") and _hunters_mark({"name": concentration(ch)}) else ""

# The DM changed or undid a hit whose save isn't made yet: its damage now (0: no save).
static func conc_due_change(ch: Dictionary, was: int, now: int) -> void:
	var hits := conc_due(ch)
	var i := hits.find(was)
	if i < 0 or was == now:
		return
	if now > 0:
		hits[i] = now
	else:
		hits.remove_at(i)
	conc_due_set(ch, hits)

# Delayed Blast Fireball goes off when its concentration ends, however it ends: its Damage waits on the
# status row, with the turns it grew (core/srd_spells.gd GROWS), until it's rolled or let go.
static func _goes_off(ch: Dictionary, was: String) -> void:
	var SrdSpells = load("res://core/srd_spells.gd")
	if SrdSpells.GROWS.has(was):
		SrdSpells.start_later(ch, was)
		_state(ch).later[was]["grown"] = SrdSpells.grown(ch)

static func end_concentration(ch: Dictionary) -> String:
	var was := concentration(ch)
	_goes_off(ch, was)
	_state(ch).erase("grown")
	_state(ch).erase("concDue")
	_state(ch).erase("heldOut")
	_state(ch)["concentration"] = ""
	_state(ch).erase("concFight")
	_state(ch).erase("concLevel")
	_state(ch).erase("concAt")
	return was

# What the game clock says has run out ends (core/clock.gd run_out; due: its rows). Returns what
# time_up_back puts back: as end_of_fight's undo, and the bard's die, a spell waiting to go off, the
# Wild Shape.
static func time_up(ch: Dictionary, due: Array) -> Dictionary:
	var st := _state(ch)
	var undo := {}
	var items := []
	for r in due:
		match str(r.what):
			"conc":
				var conc := concentration(ch)
				undo.merge({"conc": conc, "concFight": str(st.get("concFight", "")), "concLevel": int(U.num(st.get("concLevel", 0))), "concAt": int(U.num(st.get("concAt", 0)))})
				if st.get("grown") is Dictionary:
					undo["grown"] = (st.grown as Dictionary).duplicate()
				if st.get("mark") is Dictionary and str(st.mark.get("spell", "")) == conc:
					undo["mark"] = (st.mark as Dictionary).duplicate()
					st.erase("mark")
				if st.get("summons") is Dictionary and st.summons.get(conc) is Dictionary:
					undo["summons"] = {conc: (st.summons[conc] as Dictionary).duplicate()}
					st.summons.erase(conc)
				items.append_array(ItemPlay.all_on(ch).filter(func(x): return str(x.get("conc", "")) == conc and str(x.get("from", "")) == "" and not (x in items)))
				end_concentration(ch)
			"item":
				items.append_array(ItemPlay.all_on(ch).filter(func(x): return str(x.get("key", "")) == str(r.key) and not (x in items)))
			"bard":
				undo["bard"] = (st.inspired as Dictionary).duplicate()
				drop_inspired(ch)
			"later":
				if not undo.has("later"):
					undo["later"] = {}
				undo.later[r.key] = st.later[r.key]
				load("res://core/srd_spells.gd").end_later(ch, str(r.key))
			"fx":
				undo["effects"] = undo.get("effects", []) + [r.key]
				st["effects"] = U.ag(st, "effects").filter(func(x): return str(x) != str(r.key))
				var its := str(Effects.TOGGLES.get(str(r.key), {}).get("cond", ""))  # Empty Body's Invisible
				if its != "" and has_condition(ch, its):
					set_condition(ch, its, false)
					undo["conds"] = undo.get("conds", []) + [its]
				if str(r.key) == "Rage":
					_rage_over(ch, undo, false)
			"stable":
				undo["stable"] = int(U.num(st.get("damage")))
				heal(ch, 1)
			"shape":
				undo["shape"] = shape(ch).duplicate()
				undo["shapeTemp"] = leave_shape(ch)
	for x in items.filter(func(i): return str(i.get("kind", "")) == "light"):
		load("res://core/gear_use.gd").burnt_out(ch, x)
	if items.size():
		ItemPlay.end_these(ch, items)
		undo["items"] = items.map(func(x): return (x as Dictionary).duplicate())
	return undo

static func time_up_back(ch: Dictionary, undo: Dictionary) -> void:
	for x in U.ag(undo, "items").filter(func(i): return str(i.get("kind", "")) == "light"):
		load("res://core/gear_use.gd").burnt_out(ch, x, true)
	for x in U.ag(undo, "items").filter(func(i): return str(i.get("kind", "")) == "glow"):
		x["up"] = false  # on the map again (core/shine.gd tick)
	undo_end_of_fight(ch, undo)
	var st := _state(ch)
	if undo.get("bard") is Dictionary and inspired_raw(ch).is_empty():
		st["inspired"] = (undo.bard as Dictionary).duplicate()
	if undo.get("later") is Dictionary:
		if not (st.get("later") is Dictionary):
			st["later"] = {}
		st.later.merge(undo.later)
	if undo.has("stable") and int(U.num(st.get("damage"))) == int(undo.stable) - 1:  # (not healed or hurt since)
		st["damage"] = int(undo.stable)
		st["deathSaves"] = {"success": 3, "fail": 0}
		back_down(ch)
	if undo.get("shape") is Dictionary and shape(ch).is_empty():
		st["shape"] = (undo.shape as Dictionary).duplicate()
		st["tempHp"] = int(U.num(st.get("tempHp"))) + int(undo.get("shapeTemp", 0))

# The fight is over (the user, 2026-12-09: "if a battle is ended, then conditions should be
# resolved"; Gwark's Hunter's Mark stayed on a dead goblin). What ends with it:
# - concentration on a spell of a minute or less cast in that fight, or on such a mark whose
#   creature is down or gone (mark_gone); a longer one (Hunter's Mark, an hour) goes on, its mark off
#   a creature that's gone; one cast before the fight (Pass without Trace, say) goes on;
# - the conditions a fight puts on you that stop with it (FIGHT_CONDITIONS, and the Slow spell and its kin, a minute at
#   most: core/lasting.gd). Poisoned, Blinded,
#   Charmed and the like can last longer: they stay, for the player or the DM to end;
# - Rage and Reckless Attack.
# Returns {ended: [names, for the message], said: what came back with it, undo: what undo_end_of_fight puts back}.
# A feature that lets a cantrip take the place of one of the Attack action's attacks: the
# Bladesinger's Extra Attack ("cast one of your cantrips in place of one of those attacks"), 2024's
# War Magic ("replace one of the attacks with a casting of one of your Wizard cantrips"). Without
# one, a cantrip takes the whole action (core/table_net.gd act_block).
static func cantrip_swings(c: Dictionary) -> bool:
	for f in c.get("features", []):
		var d := str(f.get("description", "")).to_lower() if f is Dictionary else ""
		if d.contains("cantrip") and (d.contains("in place of one of those attacks") or d.contains("replace one of the attacks")):
			return true
	return false

const FIGHT_CONDITIONS := ["Frightened", "Grappled", "Incapacitated", "Paralyzed", "Prone", "Restrained", "Stunned"]
const FIGHT_EFFECTS := ["Rage", "Reckless Attack", "Innate Sorcery", "Superior Defense", "Empty Body"]

static func end_of_fight(ch: Dictionary, fight_id: String, mark_gone := false) -> Dictionary:
	var st := _state(ch)
	var ended := []
	var undo := {}
	var conc := concentration(ch)
	# Only a spell of a minute or less ends with the fight; Hunter's Mark, Hex or Bless at an hour
	# go on (Duet's SRD gaps, 2026-12-20, #4). A mark on a creature that's down or gone comes off it,
	# its concentration kept: Mark someone moves it (the user, 2026-12-09: Gwark's Hunter's Mark
	# stayed on a dead goblin).
	var short := conc != "" and (held_spell(ch) != "" or spell_rounds(ch, conc, int(st.get("concLevel", 0))) <= 10)
	if conc != "" and ((fight_id != "" and str(st.get("concFight", "")) == fight_id and short) or (mark_gone and short)):
		undo["conc"] = conc
		undo["concFight"] = str(st.get("concFight", ""))
		undo["concLevel"] = int(st.get("concLevel", 0))
		undo["concAt"] = int(U.num(st.get("concAt", 0)))
		if st.get("grown") is Dictionary:
			undo["grown"] = (st.grown as Dictionary).duplicate()
		if st.get("mark") is Dictionary and str(st.mark.get("spell", "")) == conc:
			undo["mark"] = (st.mark as Dictionary).duplicate()
			st.erase("mark")
		end_concentration(ch)
		load("res://core/srd_spells.gd").end_later(ch, conc)  # the fight is over: nothing left to go off at
		ended.append(conc)
	elif conc != "" and mark_gone and st.get("mark") is Dictionary and str(st.mark.get("spell", "")) == conc:
		undo["mark"] = (st.mark as Dictionary).duplicate()
		st.erase("mark")
		ended.append("%s on %s" % [conc, str(undo.mark.get("name", ""))] if str(undo.mark.get("name", "")) != "" else conc + "'s mark")
	# At 0 HP you're unconscious and lying down until healed: Prone stays (the gauntlet, 2026-12-15:
	# Eri, dying, was told "Ended with it: Prone."). Unconscious, which brings Incapacitated with it,
	# isn't a fight's condition; a separate Incapacitated (a spell's) still ends, or healing, which
	# takes only the drop's Unconscious, would leave it behind (Codex, 2026-12-15).
	var hp: Dictionary = Rules.compute(ch).hitPoints
	var out := int(hp.max) > 0 and int(hp.current) <= 0
	var conds: Array = conditions(ch).filter(func(n): return (n in FIGHT_CONDITIONS or Lasting.is_one(n) or (n == "Invisible" and Effects.is_on(ch, "Empty Body"))) and not (out and n == "Prone") \
		and float(ItemPlay.cond_time(ch, n).get("hours", 0)) <= 0)  # (an hour's paralysis, a spider's: the clock ends it)
	for n in conds:
		set_condition(ch, n, false)
		ended.append(n)
	if conds.size():
		undo["conds"] = conds
	st.erase("smiteAura")
	var fx: Array = U.ag(st, "effects").filter(func(x): return str(x) in FIGHT_EFFECTS)
	if fx.size():
		st["effects"] = U.ag(st, "effects").filter(func(x): return not (x in fx))
		undo["effects"] = fx
		ended.append_array(fx.map(func(x): return str(x)))
	var said := _rage_over(ch, undo, true) if "Rage" in fx else ""
	# A summoned weapon cast in this fight (2014's Spiritual Weapon lasts a minute, no concentration),
	# or held by the concentration that just ended: gone (its token too, core/table_net.gd _summon_tick).
	if st.get("summons") is Dictionary:
		var gone := {}
		for n in st.summons.keys():
			var x = st.summons[n]
			if x is Dictionary and ((fight_id != "" and str(x.get("fight", "")) == fight_id) or (x.get("conc", false) and str(n) == str(undo.get("conc", "")))):
				gone[n] = (x as Dictionary).duplicate()
		for n in gone:
			st.summons.erase(n)
			if not (str(n) in ended):
				ended.append(str(n))
		if gone.size():
			undo["summons"] = gone
	# Items in play that last a minute or less (a Potion of Speed, an Animated Shield: core/item_play.gd).
	var items: Array = ItemPlay.end_of_fight(ch, fight_id, str(undo.get("conc", "")))
	if items.size():
		undo["items"] = items
		for r in items:
			if not (str(r.name) in ended):
				ended.append(str(r.name))
	return {"ended": ended, "said": said, "undo": undo}

# Undo on the fight's-end message: all of it back (the conditions first: an incapacitating one
# would end the concentration again).
static func undo_end_of_fight(ch: Dictionary, undo: Dictionary) -> void:
	var st := _state(ch)
	for n in undo.get("conds", []):
		if not has_condition(ch, str(n)):
			set_condition(ch, str(n), true)
	if str(undo.get("conc", "")) != "" and concentration(ch) == "":
		st["concentration"] = str(undo.conc)
		st["concFight"] = str(undo.get("concFight", ""))
		st["concAt"] = int(U.num(undo.get("concAt", 0)))
		if undo.get("grown") is Dictionary:
			st["grown"] = (undo.grown as Dictionary).duplicate()
		if int(undo.get("concLevel", 0)) > 0:
			st["concLevel"] = int(undo.concLevel)
		if undo.get("mark") is Dictionary and not (st.get("mark") is Dictionary):
			st["mark"] = (undo.mark as Dictionary).duplicate()
	elif str(undo.get("conc", "")) == "" and undo.get("mark") is Dictionary and not (st.get("mark") is Dictionary) and concentration(ch) == str(undo.mark.get("spell", "")):
		st["mark"] = (undo.mark as Dictionary).duplicate()  # only the mark came off (its concentration went on)
	var fx: Array = U.ag(st, "effects").duplicate()
	for x in undo.get("effects", []):
		if not (x in fx):
			fx.append(x)
	st["effects"] = fx
	_rage_kept_back(ch, undo)
	if undo.get("summons") is Dictionary and not undo.summons.is_empty():
		if not (st.get("summons") is Dictionary):
			st["summons"] = {}
		for n in undo.summons:
			st.summons[n] = (undo.summons[n] as Dictionary).duplicate()  # its token comes back on its next turn (summon_turn)
	if undo.get("items") is Array and not undo.items.is_empty():
		ItemPlay.undo_end(ch, undo.items)

# The CON save after taking damage while concentrating: DC 10 or half the damage, whichever is
# higher (2024 caps it at 30).
# dmg under 0: no damage, a DC of its own (2014's Sleet Storm: the caster's).
static func concentration_dc(ch: Dictionary, dmg: int) -> int:
	if dmg < 0:
		return -dmg
	var dc := maxi(10, dmg / 2)
	return mini(dc, 30) if _rules(ch) == "2024" else dc

# What gives advantage on that save alone: a bonus "to maintain Concentration" (2024's Eldritch Mind, and
# what D&D Beyond sends with such words).
static func concentration_adv(ch: Dictionary) -> Array:
	var out := []
	for m in Rules.active_modifiers(ch):
		if m is Dictionary and str(m.get("type", "")) == "advantage" and str(m.get("subType", "")) == "constitution-saving-throws" and str(U.orv(m.get("restriction"), "")).to_lower().contains("concentration"):
			var from := str(U.orv(m.get("from"), U.orv(m.get("source"), "")))
			if not from in out:
				out.append(from)
	if _rules(ch) == "2024" and Metamagic.extended(ch, concentration(ch)):  # "you have Advantage on any saving throw you make to maintain that Concentration"
		out.append("Extended Spell")
	return out

static func next_roll(ch: Dictionary) -> String:
	return str(U.orv(_state(ch).get("nextRoll"), ""))

static func set_next_roll(ch: Dictionary, mode: String) -> void:
	_state(ch)["nextRoll"] = mode

static func _rules(ch: Dictionary) -> String:
	return Edition.of(ch)

# 2024's saves with advantage whatever they're against (Duet's list, 2026-12-30, M5: only a reminder, as 2014's rightly are).
# By the feature, so a character made or brought in before counts too. Gnomish Cunning not in a beast's shape: Wild Shape
# keeps "class features; languages; and feats", not a species' traits.
static func _always_adv(ch: Dictionary, ab: String, conds: Array) -> Array:
	var out := []
	if ab == "dex" and _rules(ch) == "2024" and Effects.has_feature(ch, "Danger Sense") and cant_act_of(conds) == "":  # "unless you have the Incapacitated condition"
		out.append("Danger Sense")
	if ab in ["int", "wis", "cha"] and Effects.has_feature(ch, "Gnomish Cunning") and shape(ch).is_empty():
		out.append("Gnomish Cunning")
	return out

# What changes a d20 roll: kind "attack", "check" or "save"; ab the ability ("dex"…, or "").
# {adv: [why…], dis: [why…], minus: n (2024 exhaustion), fail: why (a save that fails on its own)}.
# kind "init" (initiative) counts as a DEX check, and 2024's Invisible gives it advantage.
# Conditions in state.skipOnce ("doesn't apply this time") are left out of the next roll.
# extra: "adv" or "dis" asked for this roll alone (the agent's check mode).
# more: {adv: [why…], dis: [why…]} from outside the sheet (the attack's target, ui/sheet.gd _target_fx).
static func d20_effects(ch: Dictionary, kind: String, ab := "", extra := "", more := {}) -> Dictionary:
	var adv := []
	var dis := []
	var skip: Array = U.ag(_state(ch), "skipOnce")
	var conds := conditions(ch).filter(func(c): return not (c in skip) and immune_to(ch, c) == "")  # (immune since: it stays on the sheet and does nothing, both years)
	if kind == "init":
		kind = "check"
		ab = "dex"
		if "Invisible" in conds and _rules(ch) == "2024":
			adv.append("Invisible")
		# 2024's Incapacitated: "Surprised. If you're Incapacitated when you roll Initiative, you have
		# Disadvantage on the roll" (SRD 5.2), the conditions that include it too (Duet's SRD check, 2026-12-17).
		if _rules(ch) == "2024":
			for c in ["Incapacitated", "Paralyzed", "Petrified", "Stunned", "Unconscious"]:
				if c in conds:
					dis.append(c)
					break
	adv.append_array(Effects.adv_for(ch, kind, ab))  # Rage: STR checks and saves
	adv.append_array(ItemPlay.adv_for(ch, kind, ab))  # items in play: Haste's DEX saves, Growth's Strength
	if kind == "save":
		adv.append_array(_always_adv(ch, ab, conds))
	if kind == "save" and ab == "" and defies_death(ch):  # a death save: the one with no ability
		adv.append("Defy Death")
	dis.append_array(ItemPlay.adv_for(ch, kind, ab, "dis"))  # Diminution's Strength
	for c in conds:
		match c:
			"Blinded", "Prone":
				if kind == "attack": dis.append(c)
			"Poisoned", "Frightened":
				if kind in ["attack", "check"]: dis.append(c)
			"Grappled":  # 2024: against anyone but the one holding you (then "Not this time" leaves it out)
				if kind == "attack" and _rules(ch) == "2024": dis.append(c)
			"Restrained":
				if kind == "attack" or (kind == "save" and ab == "dex"): dis.append(c)
			"Invisible":
				if kind == "attack" and not more.get("seen", false): adv.append(c)  # (seen: ui/sheet.gd _target_fx)
	if kind == "attack" and Lasting.MOCKED in conds:
		dis.append("Vicious Mockery")  # (that one roll: ui/sheet.gd _mocked_spent)
	if ab == "str" and kind in ["attack", "check", "save"] and Lasting.weak(conds) != "":
		dis.append("Weakened")
	if Lasting.TOUCHED in conds and (kind == "check" or (kind == "save" and ab == "wis")):
		dis.append(Lasting.TOUCHED)
	var fail := ""
	if kind == "save" and ab in ["str", "dex"]:
		for c in ["Paralyzed", "Petrified", "Stunned", "Unconscious"]:
			if c in conds:
				fail = c
				break
	var ex := exhaustion(ch) if not ("Exhaustion" in skip) else 0
	var minus := 0
	var minus_why := []
	if ex > 0:
		if _rules(ch) == "2024":
			minus = 2 * ex
			minus_why.append("exhaustion")
		elif kind == "check" or (ex >= 3 and kind in ["attack", "save"]):
			dis.append("Exhaustion %d" % ex)
	# Back from the dead (Raise Dead, Resurrection): −4 on attack rolls, saves and checks, one less
	# each long rest (both editions).
	if back_minus(ch) > 0 and kind in ["attack", "save", "check", "init"]:
		minus += back_minus(ch)
		minus_why.append("back from the dead")
	match next_roll(ch):
		"adv": adv.append("next roll")
		"dis": dis.append("next roll")
	match extra:
		"adv": adv.append("asked for")
		"dis": dis.append("asked for")
	# Heavily encumbered (the variant rule: 2014's, or D&D Beyond's setting): disadvantage on ability
	# checks, attack rolls and saves that use Strength, Dexterity or Constitution (Duet's night list,
	# 2026-12-20: shown on the Gear tab, never applied). An attack's ability comes in ab (Strength) or
	# from the sheet (ui/sheet.gd _hit_roll, a Dexterity one).
	var enc := heavy_load(ch)
	if enc != "" and kind in ["attack", "check", "save"] and ab in ["str", "dex", "con"]:
		dis.append(enc)
	# Armour or a shield worn without its training (core/item_rules.gd): disadvantage on attacks and
	# on STR and DEX checks and saves (2014 and 2024 alike; 2024's shield only loses its AC).
	var untrained := ItemRules.untrained(ch, [], true)
	if untrained != "" and (kind == "attack" or (kind in ["check", "save"] and ab in ["str", "dex"])):
		dis.append(untrained + " (not trained)")
	# 2014, hidden (core/hide.gd): "when a creature can't see you, you have advantage on attack rolls against it"
	# (2024's is Invisible, above). noticed: this target's passive Perception finds them (ui/sheet.gd _hit_roll).
	if kind == "attack" and not more.get("noticed", false) and load("res://core/hide.gd").plain(ch):
		adv.append("Hidden")
	for w in more.get("adv", []):
		if not (w in adv):
			adv.append(w)
	for w in more.get("dis", []):
		if not (w in dis):
			dis.append(w)
	return {"adv": adv, "dis": dis, "minus": minus, "minus_why": " and ".join(minus_why) if minus_why.size() else "exhaustion", "fail": fail, "skipped": skip}

# "Doesn't apply this time": leave a condition (or "Exhaustion") out of the next d20 roll.
static func skip_once(ch: Dictionary, name: String) -> void:
	var st := _state(ch)
	var skip: Array = U.ag(st, "skipOnce").duplicate()
	if not (name in skip):
		skip.append(name)
	st["skipOnce"] = skip

# "Heavily encumbered" when the variant rule's disadvantage is on (over 10 x Strength, or over the
# capacity), else "".
static func heavy_load(ch: Dictionary) -> String:
	var w: Dictionary = Rules.compute(ch).weight
	return "Heavily encumbered" if str(w.rule) == "variant" and str(w.status) in ["heavy", "over"] else ""

# What gives this save advantage because it's against poison (Antitoxin, a dwarf, a Belt of Dwarvenkind): the sheet's
# own words, picked by itself when the save h (core/table_net.gd take_hit's) says poison. "Against poison": its damage
# or Poisoned; 2024's "to avoid or end the Poisoned condition": only that. Another advantage stays the player's tap.
static func poison_adv(ch: Dictionary, ab: String, h: Dictionary) -> Array:
	var cond: bool = str(h.get("cond_fail", "")).contains("Poisoned")
	var dmg: bool = int(h.get("dmg", 0)) > 0 and (str(h.get("type", "")) + str(h.get("type2", "")) + str(h.get("parts", ""))).to_lower().contains("poison")
	var out := []
	for a in (Rules.compute(ch).defenses.advantages if cond or dmg else []):
		var s := str(a).to_lower()
		if s.contains("poison") and (cond or not s.contains("poisoned")) and (s.begins_with("advantage on saving throws") or s.contains(str(Rules.FULL.get(ab, ab)).to_lower() + " saving")):
			var by := RegEx.create_from_string("\\((.*)\\)$").search(str(a))
			out.append(by.get_string(1) if by != null else "against poison")
	return out

# A d20 was rolled somewhere else than roll_d20 (the save the DM calls for: core/table_net.gd take_hit): the
# one-roll advantage or disadvantage and "not this time" are used up. The SRD read, 2026-12-25: they stayed on, so
# every called save had 2014's Inspiration.
static func d20_used(ch: Dictionary) -> void:
	if next_roll(ch) != "":
		set_next_roll(ch, "")
	_state(ch).erase("skipOnce")

# Roll a d20 with what changes it. Spends the one-roll advantage or disadvantage.
# {d (the die that counts), dice [one or two], mode ("adv", "dis", ""), why, minus, fail, line}
# line: "Advantage (Invisible): 14 and 7, keeps 14" when two dice were rolled, else "".
static func roll_d20(ch: Dictionary, kind: String, ab := "", extra := "", more := {}) -> Dictionary:
	var fx := d20_effects(ch, kind, ab, extra, more)
	var next_mode := next_roll(ch)
	if next_roll(ch) != "":
		set_next_roll(ch, "")
	var skip_was: Array = U.ag(_state(ch), "skipOnce").duplicate()
	_state(ch).erase("skipOnce")
	var d1 := randi_range(1, 20)
	var d2 := randi_range(1, 20)
	# more.no_adv: 2024's Brutal Strike gives up any advantage on this roll, which "mustn't have Disadvantage": with
	# one it isn't a Brutal Strike (out.brutal says which) and rolls as it would have.
	var gives_up: bool = str(more.get("no_adv", "")) != "" and fx.dis.is_empty()
	if gives_up:
		fx.adv = []
	var a: bool = fx.adv.size() > 0
	var b: bool = fx.dis.size() > 0
	var out := {"brutal": gives_up, "d": d1, "dice": [d1], "mode": "", "why": "", "minus": fx.minus, "minus_why": fx.minus_why, "fail": fx.fail, "line": "",
		"skipped": ", ".join(fx.skipped), "next_was": next_mode, "skip_was": skip_was}
	if a and b:
		out.why = _why(fx.adv + fx.dis, next_mode)
		out.line = "Advantage and disadvantage cancel out, so one d20. From " + out.why
	elif a or b:
		out.mode = "adv" if a else "dis"
		out.d = maxi(d1, d2) if a else mini(d1, d2)
		out.dice = [d1, d2]
		out.why = _why(fx.adv if a else fx.dis, next_mode)
		out.line = "%s: %d and %d, keeps %d. From %s" % ["Advantage" if a else "Disadvantage", d1, d2, out.d, out.why]
	# A halfling's 1 rolled again (lucky): the die kept, the dice and the line say the new roll.
	var lk := luck_dice(ch, kind, out.dice, out.mode)
	if not lk.is_empty():
		out.d = int(lk.d)
		out.dice = lk.dice
		out["luck"] = str(lk.said)
		if out.mode != "":
			out.line = "%s: %d and %d, keeps %d. From %s" % ["Advantage" if out.mode == "adv" else "Disadvantage", int(lk.dice[0]), int(lk.dice[1]), out.d, out.why]
		out.line = (str(out.line) + ". " if str(out.line) != "" else "") + str(lk.said)
	if kind == "check" and more.get("prof", false) == true:
		reliable(ch, out)
	if kind == "check":
		least(ch, ab, out)
	return out

# Glibness (both years): "When you make a Charisma check, you can replace the number you roll with a 15". r: as reliable's.
static func least(ch: Dictionary, ab: String, r: Dictionary) -> void:
	for x in load("res://core/item_play.gd").records(ch):
		var l = load("res://core/item_play.gd").entry_of(ch, x).get("least")
		if l is Array and str(l[0]) == ab and int(r.d) < int(l[1]):
			r.line = (str(r.line) + ". " if str(r.line) != "" else "") + "%s: the %d counts as %d" % [str(x.name), int(r.d), int(l[1])]
			r.d = int(l[1])

# A rogue's Reliable Talent (2014 from 11, 2024 from 7): "Whenever you make an ability check that lets you add your
# proficiency bonus, you can treat a d20 roll of 9 or lower as a 10" (SRD 5.1); 2024: "that uses one of your
# skill or tool proficiencies". r: a roll_d20's, its die made a 10 and said so (real dice too: ui/sheet.gd _d20).
# The roll is one with proficiency when more.prof says so.
static func reliable(ch: Dictionary, r: Dictionary) -> void:
	if int(r.d) >= 10 or not Effects.has_feature(ch, "Reliable Talent"):
		return
	r.line = (str(r.line) + ". " if str(r.line) != "" else "") + "Reliable Talent: the %d counts as 10" % int(r.d)
	r.d = 10

# A halfling's Lucky (2014, SRD 5.1: "When you roll a 1 on the d20 for an attack roll, ability check,
# or saving throw, you can reroll the die and must use the new roll") or Luck (2024, SRD 5.2: "When you
# roll a 1 on the d20 of a D20 Test, you can reroll the die, and you must use the new roll"; a D20 Test
# is an ability check, a saving throw or an attack roll). The trait's name, else "". A species trait
# only: the feat named Lucky (2024's Luck Points) is another thing. The audit, 2026-12-22: the sheet
# had the words and the dice never heard of them.
static func lucky(ch: Dictionary) -> String:
	for f in U.ag(ch, "features"):
		var n := str(f.get("name", "")).strip_edges()
		if (n == "Lucky" or n == "Luck") and str(f.get("kind", "")) == "species":
			return n
	return ""

# Lucky on dice just rolled: dice (one d20, or two for advantage or disadvantage), mode ("adv", "dis" or
# ""). Rolling again is never worse, so it's done at once, and only when the die kept shows a 1 (a 1
# beside a higher die with advantage changes nothing). With two dice only one 1 is rolled again (the
# trait says "the die"): with disadvantage and two 1s, the other 1 stays. kind "attack", "check", "save"
# or "init" (initiative is a Dexterity check). {d, dice, said} with the new roll; {} when nothing changes.
static func luck_dice(ch: Dictionary, kind: String, dice: Array, mode: String) -> Dictionary:
	if not (kind in ["attack", "check", "save", "init"]) or dice.is_empty():
		return {}
	var kept := int(dice[0]) if dice.size() == 1 or mode == "" else (maxi(int(dice[0]), int(dice[1])) if mode == "adv" else mini(int(dice[0]), int(dice[1])))
	if kept != 1:
		return {}
	var name := lucky(ch)
	if name == "":
		return {}
	var out := dice.map(func(x): return int(x))
	var i := out.find(1)
	var nd := randi_range(1, 20)
	out[i] = nd
	var d := nd if out.size() == 1 or mode == "" else (maxi(int(out[0]), int(out[1])) if mode == "adv" else mini(int(out[0]), int(out[1])))
	if mode == "" and out.size() > 1:
		d = int(out[0])  # advantage and disadvantage cancelled: the one die
	return {"d": d, "dice": out, "said": "%s: the 1 rolled again, %d" % [name, nd]}

# A roll_d20 that wasn't used after all (its roll pad closed): the one-roll advantage or
# disadvantage and the "not this time" it spent come back (Codex's review, 2026-12-17: a closed
# death-save pad used up "Not this time" on Exhaustion).
static func unroll(ch: Dictionary, r: Dictionary) -> void:
	if str(r.get("next_was", "")) != "":
		set_next_roll(ch, str(r.next_was))
	if (r.get("skip_was", []) as Array).size():
		_state(ch)["skipOnce"] = (r.skip_was as Array).duplicate()

# 2024's advantage on a check with a tool, when a skill they know fits it too (ui/sheet.gd _tool_card): this roll's own.
const SKILL_TOO := "a skill you know too"

# Says which causes last and which was used up, so a condition that keeps giving
# disadvantage isn't mistaken for the one-roll one (the user, 2026-12-06).
static func _why(list: Array, mode: String) -> String:
	var parts := []
	# An ally's Help and 2024's Vex count for one roll, as the one-roll mode does (they said "while on").
	var once := list.filter(func(x): return str(x).ends_with("'s Help") or str(x).begins_with("Vex, from"))
	var lasting := list.filter(func(x): return not x in ["next roll", "asked for", SKILL_TOO] and not x in once)
	# One that says itself what it hangs on ("Pack Tactics: Pal is next to the goblin") isn't something that's "on".
	var says := lasting.filter(func(x): return [": ", " is ", " lives, "].any(func(w): return str(x).contains(w)))
	lasting = lasting.filter(func(x): return not x in says)
	if lasting.size():
		parts.append(", ".join(lasting) + " (while on)")
	if says.size():
		parts.append(", ".join(says))
	if once.size():
		parts.append(", ".join(once) + " (used up now)")
	if SKILL_TOO in list:
		parts.append(SKILL_TOO)
	if "asked for" in list:
		parts.append("this roll's own")
	if "next roll" in list:
		parts.append("the one-roll %s (used up now)" % ("advantage" if mode == "adv" else "disadvantage"))
	return " and ".join(parts)
