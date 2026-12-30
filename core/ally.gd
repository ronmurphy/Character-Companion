# A party ally's own dice: a character played with no sheet open (the test party, core/play_test.gd; a
# friendly NPC with a sheet could use it too). What the sheet does on a tap (ui/sheet.gd rail_attack, _cast,
# _target_fx), with the same rules from the same places and nothing asked: the app's dice, the first
# choice. seat: her core/table_net.gd node (as_dev), ch on it; me / foe: their tokens on the table's map.
extends RefCounted

const U := preload("res://core/util.gd")
const Play := preload("res://core/play.gd")
const Rules := preload("res://core/engine.gd")
const Fight := preload("res://core/fight.gd")
const Bonus := preload("res://core/bonus.gd")
const Mastery := preload("res://core/mastery.gd")
const Brain := preload("res://core/brain.gd")
const Area := preload("res://core/area.gd")
const Cover := preload("res://core/cover.gd")
const HealTo := preload("res://core/heal_to.gd")
const ItemPlay := preload("res://core/item_play.gd")

static func name_of(ch: Dictionary) -> String:
	return str(U.dg(ch, "identity").get("name", "?"))

# ---------- what she has ----------

# Her attack rolls: [{a (core/engine.gd's), melee, ranged, reach, range (feet, the normal one), avg}]. A
# thrown weapon is both.
static func attacks(s: Dictionary) -> Array:
	var TP = load("res://ui/target_pick.gd")
	var out := []
	for a in s.get("attacks", []):
		if not (a is Dictionary) or a.has("off") or not (str(a.get("kind", "")) in ["weapon", "spell", "unarmed"]):
			continue
		var notes := str(a.get("notes", ""))
		var far: bool = a.get("ranged", false) == true or (str(a.kind) == "spell" and TP.attack_reach(a) > 10)
		var thrown: bool = notes.contains("Thrown") and notes.contains("Range (")
		out.append({"a": a, "melee": not far, "ranged": far or thrown, "reach": 10 if notes.contains("Reach") else 5,
			"range": TP.attack_reach(a) if far or thrown else 0, "avg": Brain.average([{"dice": str(a.get("damage", "0"))}])})
	return out

# The best of them: of a kind ("melee" or "ranged"), by its damage. {} without one.
static func best(list: Array, kind: String, ok := Callable()) -> Dictionary:
	var out := {}
	for x in list:
		if x[kind] and (not ok.is_valid() or ok.call(x)) and (out.is_empty() or float(x.avg) > float(out.avg)):
			out = x
	return out

# Her prepared spell by name: its place in ch.spells, or -1.
static func spell(ch: Dictionary, n: String) -> int:
	var l: Array = U.ag(ch, "spells")
	for i in l.size():
		if l[i] is Dictionary and str(l[i].get("name", "")) == n and (l[i].get("prepared", false) or l[i].get("alwaysPrepared", false) or int(U.num(l[i].get("level"))) == 0):
			return i
	return -1

# Her best burst: a prepared spell with a slot left whose damage lands in a ball somewhere she picks, with a
# save (Fireball, Shatter). {i, sp (computed), area} or {}.
static func burst(ch: Dictionary, s: Dictionary) -> Dictionary:
	var out := {}
	var top := 0.0
	var l: Array = s.get("spells", [])
	for i in l.size():
		var sp: Dictionary = l[i]
		if int(U.num(sp.get("level"))) <= 0 or not (sp.get("prepared", false) or sp.get("alwaysPrepared", false)) or sp.get("concentration", false) == true:
			continue
		if str(U.orv(sp.get("save"), "")) == "" or not (U.dg(sp, "computed").get("damage") is Dictionary) or not str(sp.get("castingTime", "")).to_lower().contains("action"):
			continue
		if str(sp.get("duration", "")) != "Instantaneous" or str(sp.get("castingTime", "")).to_lower().contains("bonus"):
			continue
		var ar: Dictionary = Area.of_spell(sp)
		if str(ar.get("shape", "")) != "sphere" or ar.get("from_self", false) or int(ar.get("range", 0)) < 30 or Play.quick_level(ch, i) <= 0:
			continue
		var avg: float = Brain.average([{"dice": str(sp.computed.damage.get("dice", ""))}])
		if avg > top:
			top = avg
			out = {"i": i, "sp": sp, "area": ar}
	return out

# ---------- an attack ----------

# What gives this attack advantage or disadvantage, and a critical hit on a hit (ui/sheet.gd _target_fx).
# foes: the living monsters' tokens. {adv, dis, crit, help, vex, far (thrown or shot)}
static func fx(seat, x: Dictionary, me: Dictionary, foe: Dictionary, foes: Array, walls: Array) -> Dictionary:
	var TP = load("res://ui/target_pick.gd")
	var a: Dictionary = x.a
	var id := str(foe.get("id", ""))
	var fe: Dictionary = Fight.entry(seat.fight, id) if seat.fight is Dictionary else {}
	var gap: int = TP.gap(me, foe)
	var sq := maxi(1, int(seat.grid_feet()))
	# Who sees whom in the map's light (core/sight.gd).
	var Sight = load("res://core/sight.gd")
	var Monsters = load("res://core/monsters.gd")
	var by_light: bool = Sight.on(seat)
	var lit: Dictionary = seat.host_rec() if by_light else {}
	var ex := {}
	if by_light:
		var sees: Dictionary = Sight.between(lit, seat.table_tokens(), me, foe, Sight.of_sheet(seat.ch, Rules.compute(seat.ch)), Sight.of_tok(seat, foe), gap * sq, seat.fight)
		if sees.no_see != "":
			ex["no_see"] = "she can't see %s %s" % [str(foe.get("name", "it")), Sight.Veils.said(sees.no_see)]
		if sees.not_seen != "":
			ex["not_seen"] = "%s can't see her %s" % [str(foe.get("name", "it")), Sight.Veils.said(sees.not_seen)]
	var conds: Array = fe.get("conds", [])
	if Sight.sees_unseen(Sight.of_sheet(seat.ch, Rules.compute(seat.ch)), gap * sq):
		conds = conds.filter(func(c): return str(c.get("n", "")) != "Invisible")
	var r: Dictionary = load("res://core/attack_mode.gd").mode([], conds, gap, false, str(foe.get("name", "the target")), ex)
	var adv: Array = (r.adv as Array).duplicate()
	var dis: Array = (a.get("disFrom", []) if a.get("disFrom") is Array else []) + r.dis
	if a.get("advFrom") is Array:
		adv.append_array(a.advFrom)
	var out := {}
	var mine := str(seat.my_entry().get("id", ""))
	var h: Dictionary = Fight.help_got(Fight.help_all(fe, mine), id, "attack") if not fe.is_empty() else {}
	if not h.is_empty():
		adv.append(str(h.name))
		out["help"] = h
	var once: Dictionary = Fight.next_adv(fe, mine, "Vex, from her last hit on it", not ex.has("no_see") and not "Blinded" in Play.conditions(seat.ch))
	if not once.is_empty():
		adv.append_array(once.why)
		out["vex"] = {"id": id, "uses": once.uses}
	var far: bool = x.ranged and (not x.melee or gap * sq > int(x.reach))
	if far:
		if str(a.get("kind", "")) == "weapon" and gap * sq > int(x.range):
			dis.append("%s is past the normal range (%d ft)" % [str(foe.get("name", "it")), int(x.range)])
		for tk in foes:
			if TP.gap(me, tk) > 1 or TP.walled(walls, me, tk) or _stopped(seat, tk) or (by_light and Sight.between(lit, seat.table_tokens(), me, tk, {}, Sight.of_tok(seat, tk), sq).not_seen != ""):
				continue
			dis.append("%s is within 5 ft (a ranged attack)" % str(tk.get("name", "an enemy")))
			break
	var load_dis: String = Play.heavy_load(seat.ch) if str(a.get("ab", "")) in ["str", "dex"] else ""
	if load_dis != "":
		dis.append(load_dis)
	out.merge({"seen": Sight.sees_unseen(Sight.of_tok(seat, foe), gap * sq), "adv": adv, "dis": dis, "crit": r.crit and gap * sq <= 5, "far": far})
	return out

# Incapacitated in the fight: no threat, and no friend to flank with.
static func _stopped(seat, tk: Dictionary) -> bool:
	for c in Fight.entry(seat.fight, str(tk.get("id", ""))).get("conds", []):
		if (str(c.get("n", "")) if c is Dictionary else str(c)) in Play.INCAPACITATING:
			return true
	return false

# One attack roll with its damage, for the DM's device to settle (ui/hit_card.gd player_attack): {r (for
# seat.send_attack), nat1, text (for the cards: "19 to hit, 9 piercing"), sneak: true when it's in}.
# beside: a friend of hers within 5 ft of it (Sneak Attack); sneaked: this turn's is used.
static func roll(seat, x: Dictionary, me: Dictionary, foe: Dictionary, foes: Array, walls: Array, beside := false, sneaked := false) -> Dictionary:
	var ch: Dictionary = seat.ch
	var a: Dictionary = x.a
	var CL = load("res://ui/combat_log.gd")
	var f := fx(seat, x, me, foe, foes, walls)
	# Used by this roll: gone here at once too, before the host's copy comes back (Extra Attack's second).
	if f.has("vex"):
		for u in f.vex.uses:
			Fight.mast_use(seat.fight, str(f.vex.id), str(u.p), str(u.by))
			seat.fight_op({"op": "mastery_used", "id": str(f.vex.id), "p": str(u.p), "by": str(u.by)})
	if f.has("help"):
		for by in f.help.bys:
			Fight.help_use(seat.fight, str(f.help.id), "help", str(by))
			seat.fight_op({"op": "help_used", "id": str(f.help.id), "kind": str(f.help.kind), "by": str(by)})
	var d := Play.roll_d20(ch, "attack", "", "", {"adv": f.adv, "dis": f.dis, "seen": f.seen})
	var bonus := int(a.get("toHit", 0))
	var total := int(d.d) + bonus - int(d.minus)
	var said := "d20 (%s) %s %d" % [str(d.d) if d.dice.size() == 1 else "%d, %d" % [d.dice[0], d.dice[1]], "+" if bonus >= 0 else "−", absi(bonus)]
	if int(d.minus) > 0:
		said += " − %d %s" % [int(d.minus), str(d.get("minus_why", "exhaustion"))]
	if ItemPlay.bless(ch) != "":
		var b4 := randi_range(1, 4)
		total += b4
		said += " + %d Bless" % b4
	said += " = %d" % total
	ItemPlay.broken_by(ch, "attack")
	var rolls := []
	if str(d.line) != "":
		rolls.append(CL.roll("", str(d.line)))
	rolls.append(CL.roll("to hit", "To hit: " + said))
	var mast := Mastery.sent(ch, a)
	var type := _type(a)
	var r := {"who": name_of(ch), "attack": str(a.name), "to": str(foe.get("name", "")), "to_id": str(foe.get("id", "")), "type": type,
		"crit": int(d.d) == 20, "save": false, "spell": str(a.get("kind", "")) == "spell", "roll": total, "rolls": rolls, "dmg": 0}
	r["wm"] = Play.weapon_stuff(ch, a)
	if x.melee and not f.far:
		r["melee"] = true
	if not mast.is_empty():
		r["mastery"] = mast
	var nc: int = Cover.ignores(ch, "spell" if r.spell else ("ranged" if f.far else "melee"))
	if nc > 0:
		r["no_cover"] = nc
	if int(d.d) == 1:
		r["nat1"] = true
		return {"r": r, "nat1": true, "text": "a natural 1", "sneak": false}
	var cr := Play.crit_range(ch, a)
	var crit: bool = int(d.d) == 20 or int(d.d) >= int(cr.min) or f.crit
	r["critical"] = crit  # if it hits: a zombie gets no Undead Fortitude (core/monsters.gd fort_rolls)
	var dm := damage(ch, a, crit, f.far and x.melee)
	r.dmg = int(dm[1])
	rolls.append(CL.roll("damage", str(dm[0])))
	var got_sneak := false
	var n := Play.sneak_dice(ch)
	if n > 0 and Play.sneak_weapon(a):
		var now: Dictionary = Play.sneak_now(str(d.mode), "a friend" if beside else "", "yes" if sneaked else "")
		if now.go == "yes":
			var sr := Play.roll("%dd6" % (n * (2 if crit else 1)))
			r.dmg += int(sr.total)
			rolls.append(CL.roll("", "Sneak Attack: %s = %d %s (%s)" % [str(sr.text), int(sr.total), type, str(now.why)]))
			got_sneak = true
	return {"r": r, "nat1": false, "text": "%d to hit, %d %s" % [total, int(r.dmg), type], "sneak": got_sneak}

static func _type(a: Dictionary) -> String:
	var d := str(a.get("damage", ""))
	return d.get_slice(" ", 1).to_lower() if d.contains(" ") else ""

# An attack's damage: ["1d8 (6) + 3 = 9 piercing", 9] (ui/sheet.gd _damage_roll, with the app's dice).
static func damage(ch: Dictionary, a: Dictionary, crit: bool, thrown := false) -> Array:
	if a.has("thrownDamage"):
		a = load("res://ui/sheet.gd").throw_line(a, thrown)
	var type := _type(a)
	var m := RegEx.create_from_string("(\\d+)d(\\d+)\\s*([+-]\\s*\\d+)?").search(str(a.get("damage", "")))
	if m == null:
		var f := RegEx.create_from_string("^\\s*(\\d+)\\s*([+-]\\s*\\d+)?").search(str(a.get("damage", "")))
		var flat := maxi(0, int(f.get_string(1)) + int(f.get_string(2).replace(" ", ""))) if f != null else 0
		return ["%d %s" % [flat, type], flat]
	var die := int(m.get_string(2))
	var n := int(m.get_string(1)) * (2 if crit else 1) + (int(Play.crit_more(ch, a, not thrown).n) if crit else 0)
	var bonus := int(m.get_string(3).replace(" ", ""))
	var sum := bonus
	var shown := []
	for i in n:
		var g: Array = Play.gwf_die(randi_range(1, die), die, str(a.get("gwf", "")))
		shown.append(str(g[1]))
		sum += int(g[0])
	var txt := "%dd%d (%s)" % [n, die, ", ".join(shown)]
	if bonus != 0:
		txt += " %s %d" % ["+" if bonus > 0 else "−", absi(bonus)]
	return ["%s = %d %s%s" % [txt, maxi(0, sum), type, "  critical!" if crit else ""], maxi(0, sum)]

# Sends it: the hit card's way for a hit or a miss; a natural 1 is only a line in the history and the swing
# on the map, unless Graze still hurts it (ui/sheet.gd _nat1_said, _miss_fx).
static func send(seat, got: Dictionary, foe: Dictionary) -> void:
	var r: Dictionary = got.r
	if not got.nat1 or Mastery.graze(r.get("mastery", {})) > 0:
		seat.send_attack(r)
		return
	seat.log_put({"k": "hit", "from": "%s (%s)" % [str(r.attack), str(r.who)], "to": str(r.to), "art": str(foe.get("art", "")),
		"monster": true, "miss": true, "undone": false, "rolls": r.rolls, "at": Time.get_unix_time_from_system()})
	load("res://ui/hit_card.gd").attack_fx_line(seat, {"attack": str(r.attack), "type": str(r.type), "dev": seat.my_id(), "spell": r.spell, "nat1": true}, str(r.to_id), "miss")

# The turn's count for an attack roll made: a cantrip is the whole action (ui/sheet.gd _turn_used).
static func used(seat, a: Dictionary) -> void:
	if str(a.get("kind", "")) == "spell":
		seat.cantrip_used(a, 0)
	else:
		seat.swung(a)
		seat.turn_use("attack")
	load("res://core/effects.gd").rage_kept(seat.ch, "attack", seat.is_my_turn())

# ---------- spells ----------

# Casts spell i (slot: that level, -1: the lowest left): the slot goes, and the turn has it. The level it's
# cast at (0: a cantrip), or -1 when it can't be.
static func cast(seat, i: int, slot := -1) -> int:
	var ch: Dictionary = seat.ch
	var sp: Dictionary = ch.spells[i]
	var info: Dictionary = Fight.spell_info(sp, ch)
	var got: int = Play.cast(ch, i, slot)
	if got < 0:
		return -1
	info["slot"] = str(Play.last_spent.get("key", "")) != ""
	ItemPlay.broken_by(ch, "cast")
	if str(info.ct) == "bonus":
		seat.turn_use("bonus", "Bonus: " + str(sp.name))
	else:
		seat.turn_use("action", str(sp.name))
	seat.spell_cast(info)
	return got

# A spell with a save at one creature (Sacred Flame): {r, text}.
static func save_spell(seat, sp: Dictionary, foe: Dictionary) -> Dictionary:
	var dmg: Dictionary = sp.computed.damage
	var got := Play.roll(str(dmg.dice) + (U.signed(int(U.num(dmg.get("bonus")))) if int(U.num(dmg.get("bonus"))) != 0 else ""))
	var r := {"who": name_of(seat.ch), "attack": str(sp.name), "to": str(foe.get("name", "")), "to_id": str(foe.get("id", "")), "dmg": int(got.total),
		"type": str(dmg.get("type", "")).to_lower(), "crit": false, "save": true, "spell": true, "ed": load("res://core/edition.gd").of(seat.ch), "save_ab": str(sp.save), "dc": int(U.num(sp.computed.get("dc"))),
		"half": load("res://core/srd_spells.gd").half(sp) or (int(U.num(sp.get("level"))) > 0),
		"rolls": [load("res://ui/combat_log.gd").roll("damage", "%s = %d %s" % [str(got.text), int(got.total), str(dmg.get("type", "")).to_lower()])]}
	var nc: int = Cover.spell_ignores(sp)
	if nc > 0:
		r["no_cover"] = nc
	return {"r": r, "text": "%d %s, %s save DC %d" % [int(got.total), str(r.type), str(sp.save).substr(0, 3).to_upper(), int(r.dc)]}

# A ball of fire (Brain.burst's place) on these monsters: one damage roll for them all, a save each
# (ui/sheet.gd _send_area). lv: the slot it's cast with. What it did, in words.
static func send_burst(seat, sp: Dictionary, area: Dictionary, at: Vector2, on: Array, me: Dictionary, lv: int) -> String:
	var SpellFx = load("res://ui/fx/spell_fx.gd")
	var type := str(sp.computed.damage.get("type", "")).to_lower()
	var got := Play.roll(slot_dice(sp, lv))
	var rolls := [load("res://ui/combat_log.gd").roll("damage", "%s = %d %s" % [str(got.text), int(got.total), type])]
	var hits := []
	for tk in on:
		var r: Dictionary = save_spell(seat, sp, tk).r
		r.merge({"dmg": int(got.total), "rolls": rolls.duplicate(true), "nofx": true, "origin": [at.x, at.y]}, true)
		hits.append(r)
	var place := {"shape": "sphere", "size": int(area.size), "at": at}
	var fxn: String = SpellFx.pick(str(sp.name), type, "sphere")
	var e := {"k": "area", "who": name_of(seat.ch), "name": str(sp.name), "in": on.map(func(tk): return str(tk.get("name", ""))), "in_ids": on.map(func(tk): return str(tk.get("id", ""))), "safe": [], "fx": fxn, "dt": type,
		"at": Time.get_unix_time_from_system(), "dev": seat.my_id(), "rolls": rolls, "mx": at.x, "my": at.y, "fc": int(me.get("c", 0)) + 0.5, "fr": int(me.get("r", 0)) + 0.5}
	e.merge(Area.to_entry(place))
	seat.log_put(e)
	seat.area_after(SpellFx.delay(fxn, true), hits, [])
	return "%s: %d %s on %d of them" % [str(sp.name), int(got.total), type, on.size()]

# A spell's dice cast with a slot of lv: "8d6", one step more for each level above its own ("scaling":
# "slot-level", data/srd_spells.json).
static func slot_dice(sp: Dictionary, lv: int) -> String:
	var dm: Dictionary = U.dg(sp, "damage")
	var dice := str(sp.computed.damage.get("dice", dm.get("dice", "")))
	var up := lv - int(U.num(sp.get("level")))
	var steps: Array = U.ag(dm, "steps")
	if up <= 0 or str(U.orv(dm.get("scaling"), "")) != "slot-level" or steps.is_empty():
		return dice
	var b := RegEx.create_from_string("^(\\d+)d(\\d+)").search(dice)
	var s := RegEx.create_from_string("^(\\d+)d(\\d+)").search(str(steps[0].get("dice", "")))
	if b == null or s == null or b.get_string(2) != s.get_string(2):
		return dice
	return "%dd%s" % [int(b.get_string(1)) + up * int(s.get_string(1)), b.get_string(2)] + dice.substr(b.get_end())

# A heal by spell i on someone at the table: dev "" herself. {line, n} or {} when it can't be cast.
static func heal(seat, i: int, dev: String, name: String, slot := -1) -> Dictionary:
	var ch: Dictionary = seat.ch
	var lv := cast(seat, i, slot)
	if lv < 0:
		return {}
	var sp: Dictionary = ch.spells[i]
	for x in Rules.compute(ch).get("spells", []):
		if str(x.get("name", "")) == str(sp.get("name", "")):
			sp = x
	var life := HealTo.life(ch, lv, str(Play.last_spent.get("key", "")) != "")  # Rose's Life domain
	var hx := HealTo.spell_expr(ch, sp, lv)
	var got := Play.roll(hx)
	var r := HealTo.with_life(HealTo.highest(hx) if life.most else ["%s = %d" % [str(got.text), int(got.total)], int(got.total)], int(life.add))
	got.total = int(r[1])
	var tg := {"kind": "me", "id": "", "name": "You"} if dev == "" or dev == seat.my_id() else {"kind": "player", "id": dev, "name": name, "away": false}
	HealTo.give(seat, ch, tg, int(r[1]), str(sp.name), str(r[0]))
	if int(life.back) > 0 and tg.kind != "me":
		HealTo.give(seat, ch, {"kind": "me", "id": "", "name": "You"}, int(life.back), "Blessed Healer")
	seat._saved()
	return {"n": int(got.total), "line": "%s on %s: +%d HP" % [str(sp.name), "herself" if tg.kind == "me" else name, int(got.total)]}

# ---------- the rest of a turn ----------

# Second Wind: "+9 HP", or "" when it's spent, or the bonus action is.
static func second_wind(seat, s: Dictionary) -> String:
	if seat.act_block("bonus") != "":
		return ""
	for e in Bonus.options(seat.ch, s):
		if str(e.name) == "Second Wind" and e.ok and Bonus.spend(seat.ch, e):
			var got := Play.roll(str(e.roll))
			seat.turn_use("bonus", "Bonus: Second Wind")
			HealTo.give(seat, seat.ch, {"kind": "me", "id": "", "name": "You"}, int(got.total), "Second Wind", "%s = %d" % [str(got.text), int(got.total)])
			seat._saved()
			return "+%d HP" % int(got.total)
	return ""

# Action Surge (ui/turn_ui.gd): one more action. Whether it was there to use.
static func surge(seat) -> bool:
	if not seat.is_my_turn() or seat.my_turn().get("surge", false):
		return false
	for tr in Play.trackers(seat.ch):
		if str(tr.name).begins_with("Action Surge") and str(tr.kind) == "resource" and int(tr.used) < int(tr.max):
			Play.set_used(seat.ch, str(tr.key), int(tr.used) + 1)
			seat._saved()
			seat.turn_use("surge", "Action Surge")
			return true
	return false

# Down at 0 HP on her turn: the death save (ui/death_saves.gd). What it was ("a success").
static func death_save(seat) -> String:
	var ch: Dictionary = seat.ch
	var dr := Play.roll_d20(ch, "save", "")
	var b4 := randi_range(1, 4) if ItemPlay.bless(ch) != "" else 0
	var more := Play.death_plus(ch, b4)
	var out := Play.death_save(ch, int(dr.d), int(dr.minus), str(dr.minus_why), int(more.n), str(more.why))
	if str(dr.line) != "":
		out["said"] = str(dr.line) + ". " + str(out.said)
	out["real"] = false
	seat.death_saved(out)
	return str(out.said)

# Her turn ends, with its line for the history (ui/turn_ui.gd _end_turn).
static func end_turn(seat) -> void:
	var tu: Dictionary = seat.my_turn()
	var parts := []
	if int(tu.get("attacks", 0)) > 0:
		parts.append("%d attack%s" % [int(tu.attacks), "" if int(tu.attacks) == 1 else "s"])
	for d in tu.get("did", []):
		parts.append(str(d).trim_prefix("Bonus: "))
	if int(tu.get("moved", 0)) > 0:
		parts.append("moved %d ft" % int(tu.moved))
	if tu.get("dsave") is Dictionary:
		parts.append("death save %d, %s" % [int(tu.dsave.get("d", 0)), str(tu.dsave.get("said", ""))])
	seat.end_my_turn("%s ends her turn%s." % [name_of(seat.ch), (": " + ", ".join(parts)) if parts.size() else ""])

# Slots and uses left, in a few words, for the report: "2 of 4 level 1 slots", "Second Wind used".
static func left(ch: Dictionary) -> Array:
	var out := []
	for sl in Play.std_slots(ch):
		out.append({"k": "slot", "level": int(sl.level), "left": int(sl.max) - int(sl.used), "max": int(sl.max)})
	for tr in Play.trackers(ch):
		if str(tr.kind) == "resource":
			out.append({"k": "use", "name": str(tr.name), "left": int(tr.max) - int(tr.used), "max": int(tr.max)})
	return out
