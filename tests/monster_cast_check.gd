# A monster casts from the DM's card (the user's pick A, 2026-12-28: core/monster_cast.gd, ui/dm_cast.gd): its levels, a spell's
# button, the slot or the use spent, its roll or its save, its concentration, and taken back.
# With tests/monster_magic_check.gd's table and helpers. Through tests/all.sh (monster_cast): its own settings. -- OUT_DIR
extends "res://tests/monster_magic_check.gd"

const Cast := preload("res://core/monster_cast.gd")
const DmCast := preload("res://ui/dm_cast.gd")
const CASTS := 75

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
	mv.queue_free()
	await _frames()
	net.fight = {}
	net.role = ""
	await _frames()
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
	ok("2024's: at will, 2/day, 1/day", a24.keys() == ["At will", "2/day", "1/day"], a24.keys())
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
