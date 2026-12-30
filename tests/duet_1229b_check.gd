# Claude Duet's list of 2026-12-29, the second group (numbers as there): 8, a Spiritual Weapon's later attacks; 12, the 2024 pit
# fiend's Hellfire Spellcasting and its Recharge; 14, Heat Metal's damage with no save; 15, Acid Arrow's splash on a miss; 16, a
# hidden creature that casts. (18, 2024's Bardic Inspiration on a miss: tests/again_check.gd.) With tests/monster_cast_check.gd's
# table and helpers. Through tests/all.sh (duet_1229b): it needs its own settings. -- OUT_DIR
extends "res://tests/monster_cast_check.gd"

const Hide := preload("res://core/hide.gd")
const Reactions := preload("res://core/reactions.gd")
const OF_THESE := 43

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	out = args[0] if args.size() else "/tmp"
	_read()
	await _table()
	await _keeps()
	await _hellfire()
	await _metal()
	await _arrow()
	await _heard()
	mv.queue_free()
	await _frames()
	net.fight = {}
	net.role = ""
	await _frames()
	if ran != OF_THESE:
		print("FAIL %d checks ran, not %d: one crashed on the way (or OF_THESE is old)" % [ran, OF_THESE])
		failed += 1
	print("duet_1229b: %d failed" % failed)
	quit(1 if failed else 0)

func said() -> Array:
	return state().lines.map(func(l): return str(l[0]))

func row(n: String) -> Array:
	var b := box()
	var got := words(b.find_child(n, true, false)) if b != null else []
	b.free()
	return got

# Its next turn, a round on.
func later(rounds := 1) -> void:
	net.fight.round = int(net.fight.round) + rounds
	state().lines = []

func _read() -> void:
	var g: Dictionary = groups("pit-fiend", "2024").get("Recharge 4–6", {})
	ok("12: a 2024 pit fiend: two spells a use, back on a 4", g.get("kind") == "recharge" and int(g.get("rc", 0)) == 4 and int(g.get("n", 0)) == 2 and g.get("main") == "Fireball" and g.get("of") == "Hellfire Spellcasting", g)
	ok("…each at its level", g.spells.map(func(x): return [x.name, Cast.level(x, "2024")]) == [["Fireball", 5], ["Hold Monster", 7], ["Wall of Fire", 4]], g.spells)
	var others := []
	for y in ["2014", "2024"]:
		for k in Monsters.all(y):
			if Cast.of(Monsters.stats(str(k), y)).any(func(x): return x.kind == "recharge" and not x.has("own")) and str(k) != "pit-fiend":
				others.append(k)
	ok("…the only one that casts so", others.is_empty(), others)
	ok("…no row of its own among its attacks", not DmCard._acts(Monsters.stats("pit-fiend", "2024")).any(func(a): return str(a.name).contains("Spellcasting")))
	ok("…2014's keeps all it has", DmCard._acts(Monsters.stats("pit-fiend", "2014")).size() == (Monsters.stats("pit-fiend", "2014").actions as Array).size())
	var hm := one("magma-mephit", "2014", "Heat Metal")
	ok("14: a magma mephit's Heat Metal: 2d8, no save against the damage", hm.dmg == [{"dice": "2d8", "type": "fire"}] and not hm.has("dc") and not hm.has("rec") and hm.goes.ab == "con" and int(hm.goes.dc) == 10, hm)
	ok("15: a lich's Acid Arrow and a 2024 black dragon's splash", one("lich", "2014", "Acid Arrow", 2).get("splash") == true and one("adult-black-dragon", "2024", "Acid Arrow").get("splash") == true)
	ok("…a Fire Bolt doesn't", not one("mage", "2014", "Fire Bolt").has("splash"))
	ok("16: a unicorn casts with no words, a mage with them", ["2014", "2024"].all(func(y): return Cast.of(Monsters.stats("unicorn", y))[0].spells[0].mute) and Cast.of(Monsters.stats("mage", "2014"))[0].spells[0].mute == false and Cast.of(Monsters.stats("unicorn", "2014"))[0].key == "will")

# ---------- 8 ----------

func _keeps() -> void:
	fresh("cult-fanatic")
	level_tap("2nd level")
	await press("Spiritual Weapon, level 2")
	ok("8: Spiritual Weapon, the turn it's cast: no second attack", used("2nd level") == 1 and not shown("Keeps"))
	later()
	ok("…its next turn: again, with no slot", shown("CastAgain") and has_word(row("Keeps"), "bonus action, no slot"), row("Keeps"))
	await child_tap("CastAgain")
	ok("…rolled, and no slot spent", used("2nd level") == 1 and has_word(said(), "Spiritual Weapon") and has_word(said(), "Hit:"), [gob.day, said()])
	ok("…with another spell's level open, or none", (func(): level_tap("2nd level"); return shown("CastAgain")).call())
	var b := box()
	ok("…no wider than a phone's card", b.get_combined_minimum_size().x <= 300 * K.S, b.get_combined_minimum_size().x / K.S)
	b.free()
	later(8)
	ok("…nine rounds on, still", shown("CastAgain"))
	later()
	ok("…a minute on: over", not shown("CastAgain"))
	fresh("cult-fanatic")
	level_tap("2nd level")
	await press("Spiritual Weapon, level 2")
	await child_tap("TakeBack")
	later()
	ok("…taken back: nothing to come again", used("2nd level") == 0 and not shown("CastAgain"))
	level_tap("2nd level")
	level_tap("2nd level")
	await press("Spiritual Weapon, level 2")
	later()
	await child_tap("KeepsOver")
	ok("…over by the DM's word", not shown("CastAgain"))

# ---------- 12 ----------

func _hellfire() -> void:
	fresh("pit-fiend", "2024")
	level_tap("its")
	ok("12: ready: its three, and what a use is", buttons() == ["Fireball, level 5", "Hold Monster, level 7", "Wall of Fire, level 4"] and has_word(row("RechargeRow"), "Fireball twice"), [buttons(), row("RechargeRow")])
	await press("Hold Monster, level 7")
	var e: Dictionary = Fight.entry(net.fight, "g1")
	ok("…a Hold Monster: the use is spent, and one Fireball is left", e.get("spent", {}).has("Hellfire Spellcasting") and buttons() == ["Fireball, level 5"] and has_word(row("RechargeRow"), "1 more this use"), [e.get("spent"), buttons(), row("RechargeRow")])
	await press("Fireball, level 5")
	ok("…both cast: none till its d6", buttons().is_empty() and has_word(row("RechargeRow"), "Used · 4–6"), [buttons(), row("RechargeRow")])
	await child_tap("TakeBack")
	ok("…the Fireball taken back: that one again", buttons() == ["Fireball, level 5"] and e.spent.has("Hellfire Spellcasting"), buttons())
	later()
	ok("…next turn, not back: none, the one it didn't cast is lost", buttons().is_empty() and shown("Used"), buttons())
	await child_tap("Used")
	ok("…back by the DM's hand", buttons().size() == 3 and not e.has("spent"), [buttons(), e.get("spent")])
	await press("Fireball, level 5")
	ok("…a Fireball first: any of the three after it", buttons().size() == 3 and e.spent.has("Hellfire Spellcasting"), buttons())
	await child_tap("TakeBack")
	ok("…a slip taken back: not spent", buttons().size() == 3 and not e.has("spent") and has_word(row("RechargeRow"), "Fireball twice"), [buttons(), e.get("spent")])
	var f := net.fight as Dictionary
	net.fight = {}
	ok("…with no fight on, it's just its spells", buttons().size() == 3)
	net.fight = f

# ---------- 14 ----------

func _metal() -> void:
	fresh("magma-mephit")
	level_tap("day1")
	await press("Heat Metal, level 2")
	var s: Dictionary = state().get("send", {})
	ok("14: cast at Eri: the damage goes whole, then the save", int(s.get("dmg", 0)) >= 2 and s.get("dc") == false and s.get("goes", {}).get("rec", {}).get("ab") == "con" and s.get("no_attack") == true, s)
	ok("…the DM reads what it's for", has_word(said(), "Then a CON save, DC 10, or the hot metal is dropped"), said())
	net.combat_log = []
	var r: Control = DmCard._send_row(mv, gob, state())
	ok("…Send and ask, no Failed or Saved", has_word(words(r), "Send %d to Eri and ask" % int(s.dmg)) and not has_word(words(r), "Saved"), words(r))
	tap(_chip_of(r, "Send "))
	await _frames()
	r.free()
	ok("…Eri has the damage, and a CON save", net.combat_log.any(func(e): return e.get("attack") == "Heat Metal" and int(e.get("dmg", 0)) == int(s.dmg)) and net.combat_log.any(func(e): return str(e.get("save_ab", "")) == "con" and int(e.get("dc", 0)) == 10), net.combat_log)
	ok("…it concentrates on it", net.conc_of("g1") == "Heat Metal")
	later()
	ok("…its next turn: that damage again, no use spent", shown("CastAgain") and used("Innate Spellcasting") == 1, gob.day)
	net.conc_put("g1", "")
	ok("…its concentration gone: no more", not shown("CastAgain"))

# The button (its panel) with these words.
func _chip_of(r: Node, w: String) -> Control:
	var l: Node = r.find_children("*", "Label", true, false).filter(func(x): return str(x.text).contains(w))[0]
	while l != null and not (l is Control and l.gui_input.get_connections().size()):
		l = l.get_parent()
	return l

# ---------- 15 ----------

func _arrow() -> void:
	fresh("lich")
	level_tap("2nd level")
	var got := false
	for i in 200:
		gob["day"] = {}
		seed(i)
		await press("Acid Arrow, level 2")
		if state().get("send", {}).get("miss", false):
			got = true
			break
	var s: Dictionary = state().get("send", {})
	ok("15: a lich's Acid Arrow that misses: it says what splashes", got and s.get("splash") == true and has_word(said(), "A miss splashes for half of it: %d" % (int(s.dmg) / 2)), said())
	var r: Control = DmCard._send_row(mv, gob, state())
	ok("…and sends that", has_word(words(r), "Send %d to Eri, the splash" % (int(s.dmg) / 2)), words(r))
	var id := str(state().get("log_id", ""))
	var h: Dictionary = DmCard._splash_hit(mv, gob, state(), s, "Eri", "eri").merged({"taken": 5, "hp": 20, "hp_was": 25})
	var wiz := hero("Wizard", 5, [], "2014", {"spells": [Cast.SrdSpells.find("Shield", "2014").duplicate(true).merged({"prepared": true})], "spellSlots": {"standard": [{"level": 1, "max": 4, "used": 0}], "pact": null}})
	ok("…no Shield against it: it missed already (a hit has one)", Reactions.for_hit(wiz, "acid", h).is_empty() and Reactions.for_hit(wiz, "acid", h.merged({"no_attack": false, "roll": 14, "ac": 12}, true)).size() == 1, [h, Reactions.for_hit(wiz, "acid", h)])
	tap(r.find_child("Splash", true, false))
	await _frames()
	r.free()
	var e: Dictionary = net.log_entry(id)
	ok("…half of the 4d4, on the miss's own line", id != "" and int(e.get("dmg", 0)) == int(s.dmg) / 2 and str(e.get("attack", "")) == "Acid Arrow (a miss, its splash)" and e.get("miss", false) != true, e)

# ---------- 16 ----------

func hidden() -> int:
	return Hide.creature(DmCard._fight_conds(net, "g1"))

func hides(n := 17) -> void:
	DmCard._hidden_op(net, "g1", n, true)

func _heard() -> void:
	fresh("mage")
	hides()
	level_tap("3rd level")
	var was := hidden()
	await press("Fly, level 3")
	ok("16: a hidden mage that casts Fly is hidden no more", was == 17 and hidden() == 0 and has_word(said(), "spoken words give it away"), [was, hidden(), said()])
	await child_tap("TakeBack")
	ok("…taken back: hidden as it was", hidden() == 17, hidden())
	eri["c"] = 5  # (nobody at its side: no disadvantage for that)
	ok("…unseen, an attack of its own has advantage", int(DmCard.adv_for(mv, gob, Monsters.of(gob), one("mage", "2014", "Fire Bolt"), state()).mode) == 1)
	level_tap("cantrips")
	await press("Fire Bolt")
	ok("…a Fire Bolt: its words come before its roll, so no advantage for hiding", hidden() == 0 and int(state().mode) == 0, said())
	eri["c"] = 10
	fresh("unicorn")
	hides()
	level_tap("will")
	await press("Druidcraft")
	ok("…a unicorn's Druidcraft has no words: still hidden", hidden() == 17 and not has_word(said(), "spoken words"), [hidden(), said()])
	DmCard._hidden_op(net, "g1", 17, false)
