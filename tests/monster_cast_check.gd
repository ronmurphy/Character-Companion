# A monster casts from the DM's card (the user's pick A, 2026-12-28: core/monster_cast.gd, ui/dm_cast.gd): its levels, a spell's
# button, the slot or the use spent, its roll or its save, its concentration, and taken back.
# With tests/monster_magic_check.gd's table and helpers. Through tests/all.sh (monster_cast): its own settings. -- OUT_DIR
extends "res://tests/monster_magic_check.gd"

const Cast := preload("res://core/monster_cast.gd")
const DmCast := preload("res://ui/dm_cast.gd")
const CASTS := 101
const Lasting := preload("res://core/lasting.gd")

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	out = args[0] if args.size() else "/tmp"
	_words()
	_actions()
	await _table()
	await _levels()
	await _casting()
	await _saves()
	await _back()
	await _by_day()
	await _turn()
	await _leaves()
	await _by_hp()
	mv.queue_free()
	await _frames()
	net.fight = {}
	net.role = ""
	await _frames()
	await _mocked()
	if ran != CASTS:
		print("FAIL %d checks ran, not %d: one crashed on the way (or CASTS is old)" % [ran, CASTS])
		failed += 1
	print("monster_cast: %d failed" % failed)
	quit(1 if failed else 0)

func groups(key: String, y: String) -> Dictionary:
	var out_ := {}
	for g in Cast.of(Monsters.stats(key, y)):
		out_[g.label] = g
	return out_

func names(g: Dictionary) -> Array:
	return g.get("spells", []).map(func(x): return x.name)

func one(key: String, y: String, n: String, slot := 0) -> Dictionary:
	for g in Cast.of(Monsters.stats(key, y)):
		for x in g.spells:
			if x.name == n:
				return Cast.action(x, y, slot if slot > 0 else int(g.level))
	return {}

# ---------- the stat block's words ----------

func _words() -> void:
	# Every caster of both years is read, and each spell is one the free rules have; a spell so many times a day has its count.
	var bad := []
	var blocks := {"2014": 0, "2024": 0}
	for y in blocks:
		for key in Monsters.all(y):
			var st := Monsters.stats(str(key), y)
			if not ["traits", "actions", "bonus"].any(func(p): return (st.get(p, []) if st.get(p) is Array else []).any(func(a): return str(a.get("name", "")).to_lower().contains("spellcasting"))):
				continue
			blocks[y] += 1
			var gs := Cast.of(st)
			var uses := Monsters.day_uses(st).map(func(u): return u.name)
			if gs.is_empty():
				bad.append("%s %s" % [y, key])
			for g in gs:
				for x in g.spells:
					var srd: Dictionary = load("res://core/srd_spells.gd").find(x.name, y)
					if srd.is_empty() or (g.kind == "day" and not x.use in uses) or (srd.get("attack") != null and int(x.hit) <= 0) or (srd.get("save") != null and int(x.dc) <= 0 and Cast.action(x, y, g.level).has("dc")):
						bad.append("%s %s: %s" % [y, key, x.name])
	ok("all 36 casters of 2014 and 49 of 2024", blocks == {"2014": 36, "2024": 49}, blocks)
	ok("…every one read, every spell known", bad.is_empty(), bad)
	var m := groups("mage", "2014")
	ok("a mage: cantrips, then its five levels", m.keys() == ["Cantrips", "1st", "2nd", "3rd", "4th", "5th"], m.keys())
	ok("…its 3rd", names(m["3rd"]) == ["Counterspell", "Fireball", "Fly"] and m["3rd"].n == 3, names(m["3rd"]))
	var am := groups("archmage", "2014")
	ok("an archmage's two at will", names(am["At will"]) == ["Disguise Self", "Invisibility"], names(am.get("At will", {})))
	ok("…its Mage Armor is cast before the fight", am["1st"].spells.any(func(x): return x.name == "Mage Armor" and x.before) and not am["1st"].spells.any(func(x): return x.name == "Identify" and x.before))
	var dj := groups("djinni", "2014")
	ok("an innate caster: at will, 3/day, 1/day", dj.keys() == ["At will", "3/day", "1/day"] and "Create Food and Water" in names(dj["3/day"]), dj.keys())
	ok("an ice mephit's one Fog Cloud a day", names(groups("ice-mephit", "2014")["1/day"]) == ["Fog Cloud"])
	var a24 := groups("archmage", "2024")
	ok("2024's: at will, 2/day, 1/day, then the spells with an entry of their own", a24.keys() == ["At will", "2/day", "1/day", "Misty Step", "Protective Magic"], a24.keys())
	ok("…Lightning Bolt, \"level 7 version\"", Cast.said(a24["2/day"].spells[1], "2024") == "Lightning Bolt, level 7", a24["2/day"].spells)
	ok("2024's pit fiend: its three, at their levels", groups("pit-fiend", "2024")["Recharge 4–6"].spells.map(func(x): return Cast.said(x, "2024")) == ["Fireball, level 5", "Hold Monster, level 7", "Wall of Fire, level 4"], groups("pit-fiend", "2024"))
	ok("a goblin has none", Cast.of(Monsters.stats("goblin", "2014")).is_empty() and DmCast.counted(Monsters.stats("goblin", "2014")).is_empty())

# ---------- what a spell rolls ----------

func _actions() -> void:
	var f := one("mage", "2014", "Fireball")
	ok("a mage's Fireball: DC 14 DEX, 8d6 fire, half", f.dc == {"n": 14, "ab": "DEX"} and f.dmg == [{"dice": "8d6", "type": "fire"}] and f.rec.half and DmCard.saves_half(f), f)
	ok("…within 20 ft of a point: no cover from the mage", f.where == {"kind": "burst", "feet": 20} and not DmCard._from_it(f), f.where)
	ok("…with a 5th-level slot, 10d6", one("mage", "2014", "Fireball", 5).dmg[0].dice == "10d6")
	ok("its Fire Bolt: +6, 2d10 (a 9th-level caster)", one("mage", "2014", "Fire Bolt").hit == 6 and one("mage", "2014", "Fire Bolt").dmg[0].dice == "2d10", one("mage", "2014", "Fire Bolt"))
	ok("…a ranged spell attack", DmCard.attack_kind(one("mage", "2014", "Fire Bolt")) == "ranged" and DmCard.spell_hit(one("mage", "2014", "Fire Bolt"), {"fire": 1}))
	ok("an archmage's Shocking Grasp: melee, 4d8", DmCard.attack_kind(one("archmage", "2014", "Shocking Grasp")) == "melee" and one("archmage", "2014", "Shocking Grasp").dmg[0].dice == "4d8")
	ok("Magic Missile: three darts, four with a 2nd-level slot", one("mage", "2014", "Magic Missile").dmg[0].dice == "3d4+3" and one("mage", "2014", "Magic Missile", 2).dmg[0].dice == "4d4+4")
	ok("Ice Storm: both kinds", one("mage", "2014", "Ice Storm").dmg == [{"dice": "2d8", "type": "bludgeoning"}, {"dice": "4d6", "type": "cold"}], one("mage", "2014", "Ice Storm").dmg)
	ok("Cone of Cold: a 60 ft cone, from it", one("mage", "2014", "Cone of Cold").where == {"kind": "cone", "feet": 60} and DmCard._from_it(one("mage", "2014", "Cone of Cold")))
	var h := one("cult-fanatic", "2014", "Hold Person")
	ok("Hold Person: DC 11 WIS, Paralyzed, one creature", h.dc == {"n": 11, "ab": "WIS"} and h.rec.conds == ["Paralyzed"] and h.rec.again and h.where.kind == "one" and not h.has("dmg"), h)
	ok("Sacred Flame: nothing on a save", not one("acolyte", "2014", "Sacred Flame").rec.half and not DmCard.saves_half(one("acolyte", "2014", "Sacred Flame")), one("acolyte", "2014", "Sacred Flame"))
	ok("Spirit Guardians: no save as it's cast", not one("priest", "2014", "Spirit Guardians").has("dc") and not one("priest", "2014", "Spirit Guardians").has("dmg"))
	ok("Light asks nobody", not one("mage", "2014", "Light").has("dc"))
	ok("Cure Wounds: 1d8+3, 2d8+3 with a 2nd-level slot", one("priest", "2014", "Cure Wounds").heal == "1d8+3" and one("priest", "2014", "Cure Wounds", 2).heal == "2d8+3", one("priest", "2014", "Cure Wounds"))
	ok("a cult fanatic's Spiritual Weapon: 1d8 and its Wisdom", one("cult-fanatic", "2014", "Spiritual Weapon").dmg[0].dice == "1d8+1", one("cult-fanatic", "2014", "Spiritual Weapon"))
	ok("Scorching Ray: three rays, each its own roll", one("adult-brass-dragon", "2024", "Scorching Ray").times == 3)
	ok("a lich's 2024 Fireball, level 5: 10d6", one("lich", "2024", "Fireball").dmg[0].dice == "10d6")
	ok("Charm Person, 1 hour: Charmed", one("lamia", "2014", "Charm Person").rec.conds == ["Charmed"] and int(one("lamia", "2014", "Charm Person").rec.get("secs", 0)) == 3600, one("lamia", "2014", "Charm Person").rec)

# ---------- the card ----------

func state() -> Dictionary:
	return DmCard._state(mv, gob)

func box() -> Control:
	return DmCast.box(mv, gob, Monsters.of(gob), state())

func buttons() -> Array:
	var b := box()
	var got := b.find_children("*", "Control", true, false).filter(func(c): return c.has_meta("cast")).map(func(c): return str(c.get_meta("cast")))
	b.free()
	return got

func level_tap(key: String) -> void:
	var b := box()
	tap(b.find_children("*", "Control", true, false).filter(func(c): return str(c.get_meta("level", "")) == key)[0])
	b.free()

func press(said: String) -> void:
	var b := box()
	tap(b.find_children("*", "Control", true, false).filter(func(c): return str(c.get_meta("cast", "")) == said)[0])
	await _frames()
	b.free()

func child_tap(n: String) -> void:
	var b := box()
	tap(b.find_child(n, true, false))
	await _frames()
	b.free()

func shown(n: String) -> bool:
	var b := box()
	var got: bool = b.find_child(n, true, false) != null
	b.free()
	return got

func used(n: String) -> int:
	return DmCard._day_used(gob, n)

func fresh(art: String, y := "2014") -> void:
	be(art, y)
	gob["day"] = {}
	mv.card_state.erase("g1")
	net.conc_put("g1", "")
	net._mconc_off.erase("g1")
	net.combat_log = []

func _levels() -> void:
	fresh("mage")
	ok("closed at first: the levels alone", buttons().is_empty() and shown("SpellLevels"))
	level_tap("3rd level")
	ok("a tap opens it: its spells, each with its level", buttons() == ["Fireball, level 3", "Counterspell, level 3", "Fly, level 3"], buttons())
	ok("…and it stays open", state().cast_open == "3rd level")
	var b := box()
	ok("…what each does", has_word(words(b), "DC 14 DEX · 8d6 fire · half on a save") and has_word(words(b), "reaction") and has_word(words(b), "concentration"), words(b))
	ok("…no wider than a phone's card", b.get_combined_minimum_size().x <= 300 * K.S, b.get_combined_minimum_size().x / K.S)
	b.free()
	level_tap("5th level")
	ok("another level: that one instead", buttons() == ["Cone of Cold, level 5"], buttons())
	await child_tap("CastUp")
	ok("its slot for lower spells: only those it gives more", "Fireball, level 5" in buttons() and "Magic Missile, level 5" in buttons() and not "Shield, level 5" in buttons() and not "Misty Step, level 5" in buttons(), buttons())
	level_tap("cantrips")
	ok("its cantrips: no level said", buttons() == ["Fire Bolt", "Light", "Mage Hand", "Prestidigitation"], buttons())
	level_tap("cantrips")
	ok("…a tap again closes them", buttons().is_empty())
	var card: Control = DmCard.build(mv, gob, LineEdit.new(), Control.new(), Control.new())
	ok("on its card", card.find_child("SpellLevels", true, false) != null)
	card.free()

func _casting() -> void:
	fresh("mage")
	level_tap("cantrips")
	await press("Fire Bolt")
	ok("a cantrip: rolled, no slot spent", gob.day.is_empty() and has_word(state().lines.map(func(l): return l[0]), "Fire Bolt"), [gob.day, state().lines])
	level_tap("1st level")
	await press("Magic Missile, level 1")
	ok("Magic Missile: its slot, and its damage to send", used("1st level") == 1 and int(state().send.dmg) >= 6 and state().send.type == "force" and state().send.magic == true, state().get("send"))
	ok("History says so", net.combat_log.any(func(e): return str(e.get("text", "")) == "Vex casts Magic Missile, level 1"), net.combat_log)
	level_tap("5th level")
	await child_tap("CastUp")
	await press("Fireball, level 5")
	ok("Fireball with a 5th-level slot: that slot, not a 3rd", used("5th level") == 1 and used("3rd level") == 0, gob.day)
	ok("…DC 14 DEX, half, for who's in it", state().send.dc_n == 14 and state().send.dc_ab == "DEX" and state().send.half == true and int(state().send.dmg) >= 10, state().send)
	ok("none left: no button for it", buttons().is_empty() and shown("NoneLeft"), buttons())
	level_tap("4th level")
	await press("Greater Invisibility, level 4")
	ok("a spell that only does something: spent, its words said", used("4th level") == 1 and not state().has("send") and has_word(state().lines.map(func(l): return l[0]), "invisible"), state().lines)
	ok("…and it concentrates on it", net.conc_of("g1") == "Greater Invisibility", net.conc_of("g1"))
	gob["hide"] = true
	net.combat_log = []
	level_tap("1st level")
	await press("Shield, level 1")
	ok("a hidden one's casting isn't in History", used("1st level") == 2 and not net.combat_log.any(func(e): return str(e.get("text", "")).contains("Shield")), net.combat_log)
	gob.erase("hide")
	level_tap("cantrips")
	await child_tap("CastTyped")
	var r: Control = DmCard._result(mv, gob, Monsters.of(gob), DmCard._acts(Monsters.of(gob)), state())
	ok("I rolled: boxes for the DM's dice", r != null and r.find_children("*", "LineEdit", true, false).size() >= 2 and has_word(words(r), "2d10"), words(r))
	if r != null:
		r.free()

func _nobody() -> void:
	fresh("mage")
	gob["target"] = ""
	level_tap("3rd level")
	await press("Fireball, level 3")
	ok("a Fireball at nobody yet: it asks who, no slot spent", used("3rd level") == 0 and not state().has("send"), [gob.day, state().get("send")])
	await press("Fly, level 3")
	ok("…a Fly needs nobody", used("3rd level") == 1, gob.day)
	gob["target"] = "eri"

func _saves() -> void:
	await _nobody()
	fresh("cult-fanatic")
	level_tap("2nd level")
	await press("Hold Person, level 2")
	ok("Hold Person: its slot, a save to ask for", used("2nd level") == 1 and state().send.get("only_save") == true and net.conc_of("g1") == "Hold Person", state().send)
	net.combat_log = []
	load("res://ui/dm_power.gd").ask(mv, gob, state(), net, {"dev": "dev1", "name": "Eri", "id": "eri"})
	var e: Dictionary = net.log_entry(str(state().asked[0].id))
	ok("Eri is asked: WIS, DC 11", str(e.get("to_dev", "")) == "dev1" and int(e.get("dc", 0)) == 11 and str(e.get("save_ab", "")) == "wis", e)
	ok("…a spell of 2014's, that she's fighting", str(e.get("ed", "")) == "2014", e)
	ok("…what it puts on is held by its concentration", net._mconc_ask.has(str(state().asked[0].id)) and net._mconc_ask[str(state().asked[0].id)].conds == ["Paralyzed"], net._mconc_ask)

func _back() -> void:
	fresh("mage")
	level_tap("3rd level")
	await press("Fly, level 3")
	ok("cast, with a way back", shown("LastCast") and shown("TakeBack") and used("3rd level") == 1 and net.conc_of("g1") == "Fly")
	await child_tap("TakeBack")
	ok("taken back: the slot, and its concentration", used("3rd level") == 0 and net.conc_of("g1") == "" and not shown("LastCast"), [gob.day, net.conc_of("g1")])
	ok("…History says so, in the same line", net.combat_log.any(func(e): return str(e.get("text", "")).contains("was taken back")) and not net.combat_log.any(func(e): return str(e.get("text", "")).contains("casts Fly")), net.combat_log)
	net.conc_put("g1", "Suggestion")
	await press("Fly, level 3")
	await child_tap("TakeBack")
	ok("…what it kept up before is back", net.conc_of("g1") == "Suggestion", net.conc_of("g1"))
	await press("Fireball, level 3")
	await child_tap("TakeBack")
	ok("a Fireball not sent yet: nothing left to send", not state().has("send") and state().lines.is_empty() and used("3rd level") == 0)
	await child_tap("SlotLess")
	ok("− by hand: 2 of 3", used("3rd level") == 1 and buttons().size() == 3)
	await child_tap("SlotMore")
	ok("+ gives it back", used("3rd level") == 0)
	await press("Fireball, level 3")
	net.fight.round = int(net.fight.round) + 1
	ok("next turn: no way back any more", not shown("LastCast"))

func _by_day() -> void:
	fresh("mage", "2024")
	ok("2024's mage: no spell in the other list", DmCard._day_uses(mv, gob, Monsters.of(gob)) == null or not has_word(words(DmCard._day_uses(mv, gob, Monsters.of(gob))), "Fireball"))
	level_tap("day2")
	ok("2/day: each with its level", buttons() == ["Fireball, level 4", "Invisibility, level 2"], buttons())
	await press("Fireball, level 4")
	ok("one of its two Fireballs", used("Fireball") == 1 and used("Invisibility") == 0 and state().send.dc_ab == "DEX", gob.day)
	var b := box()
	ok("…said on its row", has_word(words(b), "1 of 2 left today") and has_word(words(b), "2 of 2 left today"), words(b))
	b.free()
	await press("Fireball, level 4")
	ok("both gone: Invisibility still there", buttons() == ["Invisibility, level 2"], buttons())
	await child_tap("UseBack")
	ok("…one given back by hand", used("Fireball") == 1 and buttons().size() == 2, gob.day)
	Monsters.rested(gob, true)
	ok("a long rest: both back", buttons().size() == 2)
	fresh("adult-brass-dragon", "2024")
	level_tap("will")
	await press("Scorching Ray, level 2")
	ok("Scorching Ray: two rays more, nothing spent", state().has("cast_more") and int(state().cast_more.left) == 2 and shown("NextRay") and gob.day.is_empty(), state().get("cast_more"))
	await child_tap("NextRay")
	await child_tap("NextRay")
	ok("…three in all, then it can cast again", not shown("NextRay") and "Scorching Ray, level 2" in buttons() and net.combat_log.filter(func(e): return str(e.get("text", "")).contains("casts Scorching Ray")).size() == 1)

func _turn() -> void:
	fresh("mage")
	var p: Control = DmCard.turn_panel(mv, gob)
	ok("in its turn, in the turn order", p.find_child("SpellLevels", true, false) != null)
	p.free()
	fresh("goblin")
	ok("a goblin: no spells there", DmCast.box(mv, gob, Monsters.of(gob), state()) == null)

# ---------- what it does besides its damage ----------

# That spell's hit on Eri, put on as Send does it.
func _hits(key: String, y: String, n: String) -> Dictionary:
	var goes := DmCard.save_with(mv, {}, one(key, y, n))
	for c in Fight.entry(net.fight, "eri").conds.duplicate():
		net.fight_op({"op": "cond", "id": "eri", "n": str(c.n), "on": false})
	Fight.entry(net.fight, "eri").erase("mast")
	DmCard._put_on(net, gob, goes.get("put", {}), "eri", "hit-" + n)
	return goes

# A lich's Disintegrate and 2024's Power Word Kill on a player: what their hit points make of it (Duet, 2027-01-02, 14).
func _by_hp() -> void:
	net.fight.cur = "g1"
	for x in [["2014", "Disintegrate"], ["2014", "Power Word Kill"], ["2024", "Power Word Kill"]]:
		for g in Cast.of(Monsters.stats("lich", x[0])):
			for sp in g.spells:
				if str(sp.name) != x[1]:
					continue
				fresh("lich", x[0])
				net.turn = {}
				level_tap(str(g.key))
				await press(Cast.said(sp, x[0], int(g.level)))
				var l: Array = state().lines.map(func(r): return r[0])
				if x[1] == "Disintegrate":
					ok("2014 Disintegrate on a player: dust at 0 hit points, said", has_word(l, "it's dust") and state().has("send"), l)
				else:
					ok("%s Power Word Kill: %s" % [x[0], "100 or fewer, they die, nothing to send" if x[0] == "2024" else "its words say it all"], has_word(l, "100 or fewer, so they die") == (x[0] == "2024"), l)
	net.sheets["dev1"].hp.base = 200
	for g in Cast.of(Monsters.stats("lich", "2024")):
		for sp in g.spells:
			if str(sp.name) == "Power Word Kill":
				fresh("lich", "2024")
				level_tap(str(g.key))
				await press(Cast.said(sp, "2024", int(g.level)))
				ok("…over 100: the damage", has_word(state().lines.map(func(r): return r[0]), "more than 100, so it's the damage"), state().lines)
	net.sheets["dev1"].hp.base = 40

func _leaves() -> void:
	fresh("lich")
	net.fight.cur = "g1"
	var eri_: Callable = func() -> Dictionary: return Fight.entry(net.fight, "eri")
	var g := _hits("lich", "2014", "Ray of Frost")
	ok("a lich's Ray of Frost: Chilled till its next turn starts", has_cond("eri", "Chilled") and Fight.mast_by(eri_.call(), "Held").size() == 1 and DmCard.save_lines(mv.t, g, "Eri", [])[0][0] == "Puts on: Chilled until the start of its next turn", [eri_.call(), DmCard.save_lines(mv.t, g, "Eri", [])])
	net.fight_op({"op": "next"})
	ok("…still there on the next one's turn", has_cond("eri", "Chilled"), net.fight.cur)
	for i in 4:
		if str(net.fight.cur) != "g1":
			net.fight_op({"op": "next"})
	ok("…off as the lich's turn comes", str(net.fight.cur) == "g1" and not has_cond("eri", "Chilled"), [net.fight.cur, eri_.call().conds])
	g = _hits("archmage", "2014", "Shocking Grasp")
	ok("an archmage's Shocking Grasp: Shocked", has_cond("eri", "Shocked") and DmCard.save_lines(mv.t, g, "Eri", [])[0][0] == "Puts on: Shocked until the target's next turn starts", DmCard.save_lines(mv.t, g, "Eri", []))
	for i in 4:
		if str(net.fight.cur) != "eri":
			net.fight_op({"op": "next"})
	ok("…off as Eri's own turn starts", str(net.fight.cur) == "eri" and not has_cond("eri", "Shocked"), [net.fight.cur, eri_.call().conds])
	net.fight.cur = "g1"
	g = _hits("priest", "2014", "Guiding Bolt")
	ok("a priest's Guiding Bolt: the next attack on Eri has advantage", Fight.next_adv(eri_.call(), "").get("why", []) == ["Vex's Guiding Bolt"] and str(DmCard.save_lines(mv.t, g, "Eri", [])[0][0]).contains("the next attack roll on them has advantage"), [eri_.call(), DmCard.save_lines(mv.t, g, "Eri", [])])
	net._hit_conds_off("hit-Guiding Bolt")
	g = _hits("green-hag", "2024", "Ray of Sickness")
	ok("2024's Ray of Sickness: Poisoned till the end of its next turn", has_cond("eri", "Poisoned") and g.put.till == "end", g)
	ok("Plane Shift: a CHA save after the hit", DmCard.save_with(mv, {}, one("lich", "2014", "Plane Shift")).get("rec", {}).get("ab") == "cha" and str(MS_.fail_words(one("lich", "2014", "Plane Shift").goes)[0]) == "sent to another plane", one("lich", "2014", "Plane Shift"))
	ok("…2024's takes only the willing", not one("lich", "2024", "Plane Shift").has("goes"))
	var said := func(key: String, y: String, n: String) -> String: return str(MS_.fail_words(one(key, y, n).get("rec", {}))[0])
	ok("Thunderwave: pushed 10 ft", ["2014", "2024"].all(func(y): return said.call("druid", y, "Thunderwave") == "pushed 10 feet away"), [said.call("druid", "2014", "Thunderwave"), said.call("druid", "2024", "Thunderwave")])
	ok("a green hag's Vicious Mockery: Mocked, till the end of their next turn", one("green-hag", "2014", "Vicious Mockery").rec.marks == ["Mocked"] and int(MS_.wire(one("green-hag", "2014", "Vicious Mockery").rec).rider.left) == 1, one("green-hag", "2014", "Vicious Mockery").get("rec"))
	ok("a drow's Faerie Fire: Outlined", one("drow", "2014", "Faerie Fire").rec.marks == ["Outlined"])
	var h: Dictionary = MS_.wire(one("mummy-lord", "2014", "Harm").rec)
	ok("Harm: the hit point maximum goes down", str(h.rider.drain.type) == "Necrotic" and int(h.rider.get("least", 0)) == 1 and str(h.rider.say).contains("under 1 hit point") and MS_.wire(one("mummy-lord", "2024", "Harm").rec).rider.has("drain"), h)
	net.fight.cur = "g1"
	g = _hits("lich", "2014", "Acid Arrow")
	ok("Acid Arrow: 2d4 more as their next turn ends, 3d4 a level up", one("lich", "2014", "Acid Arrow").puts.harm.dice == "2d4" and one("lich", "2014", "Acid Arrow", 3).puts.harm.dice == "3d4" and str(DmCard.save_lines(mv.t, g, "Eri", [])[0][0]) == "Then 2d4 acid as their next turn ends", DmCard.save_lines(mv.t, g, "Eri", []))
	ok("…it's on Eri, for one turn's end", Fight.entry(net.fight, "eri").get("harm", []).size() == 1 and Fight.entry(net.fight, "eri").harm[0].once == true, Fight.entry(net.fight, "eri"))
	var vs: Dictionary = one("adult-black-dragon", "2024", "Vitriolic Sphere")
	ok("…a dragon's Vitriolic Sphere: 5d4 for who failed", vs.rec.harm.dice == "5d4" and str(MS_.fail_words(vs.rec)[1]).contains("Then you take 5d4 acid damage at the end of your next turn."), vs.get("rec"))
	net.fight_op({"op": "cond", "id": "eri", "n": "Outlined", "on": true})
	ok("whoever attacks one who's Outlined has advantage", "Faerie Fire" in Fight.next_adv(eri_.call(), "").get("why", []) and Fight.next_adv(eri_.call(), "", "", false).is_empty(), eri_.call())
	fresh("mage")

const MS_ := preload("res://core/monster_saves.gd")

# On the player's own sheet.
func _mocked() -> void:
	var me := hero("Fighter", 5, [weapon("Longsword", "1d8", "Slashing", ["Versatile"])], "2014")
	me["state"] = {"conditions": [{"name": "Mocked"}, {"name": "Chilled"}]}
	ok("Chilled: 10 ft less", load("res://core/engine.gd")._exhausted(me, 30.0) == 20.0)
	ok("Shocked: no reactions", Lasting.no_react(["Shocked"]) == "Shocked" and Lasting.no_react(["Chilled"]) == "")
	ok("Mocked: disadvantage on an attack, not a check", "Vicious Mockery" in str(Play.d20_effects(me, "attack", "str")) and not "Vicious Mockery" in str(Play.d20_effects(me, "check", "str")), Play.d20_effects(me, "attack", "str"))
	ok("each says what it does", Lasting.LEFT.all(func(n): return Play.condition_rule(me, n) != "" and Lasting.short(n, false) != ""))
	table_of(net, me)
	net.lock_off = true
	var sh = load("res://ui/sheet.gd").new().setup(me)
	root.add_child(sh)
	await _frames()
	await sh._hit_roll(5, "Longsword", atk(me, "Longsword"))
	ok("…that one roll only: it's gone after it", not Play.has_condition(me, "Mocked") and Play.has_condition(me, "Chilled"), me.state.conditions)
	sh.queue_free()
	await _frames()
	net.role = ""
