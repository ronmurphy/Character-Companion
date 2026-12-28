# A rogue's Sneak Attack and a 2024 sorcerer's Innate Sorcery, both years' free rules (SRD 5.1, 5.2):
#   Sneak Attack (core/play.gd sneak_*, ui/target_pick.gd ally_by, ui/sheet.gd _sneak_roll): its dice by
#     level, the weapons it works with, advantage or an ally beside the target, once a turn (anyone's),
#     given back when the DM's device says that attack missed.
#   Innate Sorcery (core/effects.gd): +1 to the DC of Sorcerer spells only and advantage on their
#     attack rolls, two uses, Sorcery Incarnate's 2 points at level 7, ten rounds in a fight.
# Through tests/all.sh (sneak_innate): it needs its own settings.
extends SceneTree
const Maker := preload("res://core/maker.gd")
const Rules := preload("res://core/engine.gd")
const Play := preload("res://core/play.gd")
const Effects := preload("res://core/effects.gd")
const Bonus := preload("res://core/bonus.gd")

const CHECKS := 60  # all of them: a crash half way isn't "0 failed"

var fails := 0
var ran := 0
var sh
var net

func ok(what: String, good: bool, got = null) -> void:
	ran += 1
	print(("PASS " if good else "FAIL ") + what + ("" if good else "  got: " + str(got)))
	if not good:
		fails += 1

func _initialize() -> void:
	load("res://tests/roll_tap.gd").on(self)  # the roll box's Roll, pressed
	_run.call_deferred()

func _frames(n := 4) -> void:
	for i in n:
		await process_frame

func made(o: Dictionary) -> Dictionary:
	return JSON.parse_string(JSON.stringify(Maker.make(o)))

func use(ch: Dictionary, name: String) -> Dictionary:
	for r in ch.resources:
		if str(r.name) == name:
			return r
	return {}

func line(rr: Dictionary) -> String:
	for l in rr.lines:
		if str(l[0]).contains("Sneak Attack"):
			return str(l[0])
	return ""

func _run() -> void:
	_sneak_rules()
	await _sneak_table()
	_innate_rules()
	await _innate_table()
	if ran != CHECKS:
		print("FAIL %d checks ran, not %d: one crashed on the way (or CHECKS is old)" % [ran, CHECKS])
		fails += 1
	print("%d failed" % fails)
	quit(1 if fails else 0)

# ---------- Sneak Attack ----------

func _sneak_rules() -> void:
	# The Sneak Attack column of the Rogue table, the same in both years.
	var col := [1, 1, 2, 2, 3, 3, 4, 4, 5, 5, 6, 6, 7, 7, 8, 8, 9, 9, 10, 10]
	for lv in range(1, 21):
		var n := Play.sneak_dice({"classes": [{"name": "Rogue", "level": lv}]})
		if n != col[lv - 1]:
			ok("Rogue %d: %dd6" % [lv, col[lv - 1]], false, n)
	ok("Sneak Attack's dice at levels 1 to 20", true)
	ok("by Rogue levels only: Fighter 5 / Rogue 3 has 2d6, a Fighter none", Play.sneak_dice({"classes": [{"name": "Fighter", "level": 5}, {"name": "Rogue", "level": 3}]}) == 2
		and Play.sneak_dice({"classes": [{"name": "Fighter", "level": 5}]}) == 0)
	for y in ["2014", "2024"]:
		var ch := made({"year": y, "class": "Rogue", "species": "Halfling", "level": 5})
		var by := {}
		for a in Rules.compute(ch).attacks:
			by[str(a.name)] = Play.sneak_weapon(a)
		ok("%s: a made rogue's own weapons work with it, bare hands don't" % y, by.values().count(true) >= 2 and by.get("Unarmed Strike") == false, by)
	ok("a Longsword doesn't, a Longbow does, a Fire Bolt doesn't", not Play.sneak_weapon({"kind": "weapon", "notes": "Martial, Versatile (1d10)"})
		and Play.sneak_weapon({"kind": "weapon", "ranged": true, "notes": "Martial, Heavy"}) and not Play.sneak_weapon({"kind": "spell", "ranged": true}))
	var go := func(mode: String, near, used := "") -> String: return str(Play.sneak_now(mode, near, used).go)
	ok("advantage: yes, whoever is near or not", go.call("adv", "") == "yes" and go.call("adv", null) == "yes")
	ok("one d20: yes with an ally beside it, no without, \"if\" when it can't be known", go.call("", "Holt") == "yes" and go.call("", "") == "" and go.call("", null) == "if")
	ok("disadvantage: no, an ally beside it or not", go.call("dis", "Holt") == "" and go.call("dis", null) == "")
	ok("the to-hit not rolled in the app: yes beside an ally, else \"if you had advantage\"", go.call("?", "Holt") == "yes" and go.call("?", "") == "if" and str(Play.sneak_now("?", "", "").why) == "you had advantage")
	ok("used this turn: no; the hit before not settled: \"if it missed\"", go.call("adv", "Holt", "yes") == "" and go.call("adv", "Holt", "ask") == "if"
		and str(Play.sneak_now("adv", "", "ask").why).contains("missed"))

func _sneak_table() -> void:
	var ch := made({"year": "2014", "class": "Rogue", "species": "Halfling", "level": 5, "name": "Wren", "id": "made-wren"})
	net = load("res://core/table_net.gd").get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	var Sub := GDScript.new()
	Sub.source_code = "extends \"res://ui/sheet.gd\"\nvar fake := []\nfunc _hit_roll(bonus: int, title := \"Attack\", a := {}) -> Array:\n\treturn fake.pop_front() if fake.size() else await super(bonus, title, a)\n"
	Sub.reload()
	sh = Sub.new().setup(ch)
	root.add_child(sh)
	await _frames()
	var bow := {"name": "Shortbow", "kind": "weapon", "ranged": true, "toHit": 7, "damage": "1d6+4 Piercing", "notes": "Simple, Ammunition, Two-Handed, Range (80/320)"}
	# No table: with advantage it counts, with one d20 it says when.
	var rr: Dictionary = await sh._rider_roll(bow, false, "adv")
	ok("at home, with advantage: 3d6 piercing, added", line(rr).begins_with("Sneak Attack: 3d6") and line(rr).contains("piercing (advantage)") and int(rr.add) >= 3, rr)
	rr = await sh._rider_roll(bow, true, "adv")
	ok("a critical hit: 6d6", line(rr).begins_with("Sneak Attack: 6d6"), rr)
	rr = await sh._rider_roll(bow, false, "")
	ok("one d20: \"if an ally is within 5 ft of it\", not added", line(rr).ends_with("if an ally is within 5 ft of it") and int(rr.add) == 0 and int(rr.maybe) >= 3, rr)
	ok("a natural 1: nothing", line(await sh._rider_roll(bow, false, "miss")) == "")
	ok("a Longsword: nothing", line(await sh._rider_roll({"name": "Longsword", "kind": "weapon", "damage": "1d8 Slashing", "notes": "Martial"}, false, "adv")) == "")
	# The real roll tells it: the one-roll advantage set in Status.
	Play.set_next_roll(ch, "adv")
	var h: Array = await sh._hit_roll(7, "Shortbow", bow)
	ok("the to-hit says it had advantage", h.size() == 7 and str(h[4]) == "adv" and h[5] == false and h[6].size() == 2 and h[2] == h[6].max(), h)
	Play.set_next_roll(ch, "dis")
	h = await sh._hit_roll(7, "Shortbow", bow)
	ok("…or disadvantage", str(h[4]) == "dis", h)
	# At a table, in a fight, on Wren's turn: Holt beside the goblin, then not.
	net.role = "guest"
	net._dm = "dmdev"
	net.ch = ch
	net.shared_file = "t.jpg"
	var toks := [{"id": "me1", "name": "Wren", "me": true, "c": 1, "r": 1, "target": "g1"}, {"id": "g1", "name": "Goblin", "art": "goblin", "c": 6, "r": 1, "hp": 30, "hp_max": 30},
		{"id": "p2", "name": "Holt", "owner": "dev2", "c": 7, "r": 2}, {"id": "g2", "name": "Goblin 2", "art": "goblin", "c": 6, "r": 2, "hp": 7}]
	ch["maps"] = [{"map": "user://t.jpg", "table": true, "tokens": toks}]
	toks = ch.maps[0].tokens
	net.fight = {"on": true, "id": "f1", "round": 1, "cur": "me1", "list": [{"id": "me1", "name": "Wren", "dev": net.device_id(), "conds": []}, {"id": "g1", "name": "Goblin", "conds": []},
		{"id": "p2", "name": "Holt", "dev": "dev2", "conds": []}, {"id": "g2", "name": "Goblin 2", "conds": []}]}
	var Pick = load("res://ui/target_pick.gd")
	ok("Holt is beside the Goblin", str(Pick.ally_by(self, "g1")) == "Holt", Pick.ally_by(self, "g1"))
	net.fight.list[2].conds = [{"n": "Stunned", "left": 1}]
	ok("…Stunned, he doesn't count, nor does the other goblin", Pick.ally_by(self, "g1") == "", Pick.ally_by(self, "g1"))
	net.fight.list[2].conds = []
	toks[2].c = 9
	ok("10 ft and more from it: nobody", Pick.ally_by(self, "g1") == "", Pick.ally_by(self, "g1"))
	toks.append({"id": "s1", "name": "Spiritual Weapon", "of": "dev2", "c": 7, "r": 1})
	ok("a summoned weapon isn't a creature", Pick.ally_by(self, "g1") == "", Pick.ally_by(self, "g1"))
	toks[4].merge({"name": "Warhorse", "steed": true, "hp": 19}, true)
	ok("a steed is", str(Pick.ally_by(self, "g1")) == "Warhorse", Pick.ally_by(self, "g1"))
	toks.pop_back()
	rr = await sh._rider_roll(bow, false, "")
	ok("nobody near, one d20: a line says what it needs", line(rr).begins_with("No Sneak Attack: it needs advantage") and int(rr.add) == 0, rr)
	toks[2].c = 7
	# The whole attack: rolled once, sent with the damage.
	net._out.clear()
	sh.fake = [["To hit: 15", 15, 8, [], ""]]
	await sh.rail_attack(bow)
	await _frames(8)
	var sent := _sent()
	ok("Shortbow with Holt beside the Goblin: its 3d6 go to the DM with the 1d6+4", sent.size() == 1 and int(sent[0].dmg) >= 8 and JSON.stringify(sent[0].rolls).contains("Sneak Attack: 3d6")
		and JSON.stringify(sent[0].rolls).contains("Holt is beside it"), sent)
	rr = await sh._rider_roll(bow, false, "adv")
	ok("again before the DM's device answers: \"if your hit before this one missed\"", line(rr).contains("if your hit before this one missed") and int(rr.add) == 0, rr)
	var hit := {"id": "h1", "k": "hit", "from": "Shortbow (Wren)", "by_dev": net.device_id(), "miss": false}
	net.combat_log.append(hit)
	rr = await sh._rider_roll(bow, false, "adv")
	ok("it hit: used this turn", line(rr) == "No Sneak Attack: used this turn already", rr)
	hit.miss = true
	rr = await sh._rider_roll(bow, false, "adv")
	ok("the DM says it missed: it's back", line(rr).begins_with("Sneak Attack: 3d6") and int(rr.add) >= 3, rr)
	net.combat_log.append({"id": "h2", "k": "hit", "from": "Shortbow (Wren)", "by_dev": net.device_id(), "miss": false})
	ok("used again by the second", line(await sh._rider_roll(bow, false, "adv")).contains("used this turn"))
	net.fight.cur = "g1"
	ok("on the Goblin's turn (an opportunity attack): one more", line(await sh._rider_roll(bow, false, "adv")).begins_with("Sneak Attack: 3d6"))
	net.fight.cur = "me1"
	net.fight.round = 2
	ok("next round: one more", line(await sh._rider_roll(bow, false, "adv")).begins_with("Sneak Attack: 3d6"))
	sh.queue_free()
	net.fight = {}
	net.role = ""
	net.combat_log.clear()
	await _frames()

func _sent() -> Array:
	return net._out.map(func(b): return JSON.parse_string((b as PackedByteArray).get_string_from_utf8()) if b is PackedByteArray else b) \
		.filter(func(m): return m is Dictionary and m.get("m") is Dictionary and str(m.m.get("t", "")) == "attack").map(func(m): return m.m.r)

# ---------- Innate Sorcery ----------

func _dc(ch: Dictionary, src: String) -> Array:
	return Rules.compute(ch).spells.filter(func(x): return str(x.source) == src).map(func(x): return int(x.computed.dc))

func _innate_rules() -> void:
	var ch := made({"year": "2024", "class": "Sorcerer", "species": "Tiefling", "lineage": "Chthonic", "background": "Sage", "level": 1})  # Sage: Magic Initiate (Wizard)
	ok("a 2024 sorcerer has the switch, a 2014 one doesn't", "Innate Sorcery" in Effects.toggles(ch) and not ("Innate Sorcery" in Effects.toggles(made({"year": "2014", "class": "Sorcerer", "species": "Human"}))))
	var was := Rules.compute(ch)
	ok("on: one of its two uses", Effects.set_on(ch, "Innate Sorcery", true) == "" and int(use(ch, "Innate Sorcery").used) == 1, use(ch, "Innate Sorcery"))
	var now := Rules.compute(ch)
	ok("the sheet's spell DC +1, its attack bonus the same", int(now.casting[0].dc) == int(was.casting[0].dc) + 1 and int(now.casting[0].attack) == int(was.casting[0].attack), now.casting)
	var diff := {}
	for i in now.spells.size():
		var k := "Sorcerer" if str(now.spells[i].source) == "Sorcerer" else "others"
		diff[k] = diff.get(k, []) + [int(now.spells[i].computed.dc) - int(was.spells[i].computed.dc)]
	ok("every Sorcerer spell's DC +1; the tiefling's and the Magic Initiate's the same", diff.Sorcerer.all(func(d): return d == 1) and diff.get("others", []).size() >= 2 and diff.others.all(func(d): return d == 0), diff)
	var hits: Array = now.attacks.filter(func(a): return a.kind == "spell")
	for a in hits:
		var src: String = str(now.spells.filter(func(x): return x.name == a.name)[0].source)
		ok("%s (%s): advantage %s" % [a.name, src, "yes" if src == "Sorcerer" else "no"], a.has("advFrom") == (src == "Sorcerer"), a)
	ok("a Sorcerer cantrip that attacks was among them", hits.any(func(a): return a.has("advFrom")), hits)
	Effects.set_on(ch, "Innate Sorcery", false)
	ok("off: the DC as before, no use back", int(Rules.compute(ch).casting[0].dc) == int(was.casting[0].dc) and int(use(ch, "Innate Sorcery").used) == 1)
	Effects.set_on(ch, "Innate Sorcery", true)
	Effects.set_on(ch, "Innate Sorcery", false)
	ok("a third time at level 1: no", Effects.set_on(ch, "Innate Sorcery", true).begins_with("No innate sorcery left") and not Effects.is_on(ch, "Innate Sorcery"))
	ok("…greyed in the bonus actions", _row(ch).ok == false, _row(ch))
	# Level 7, Sorcery Incarnate: 2 sorcery points when no use is left.
	var c7 := made({"year": "2024", "class": "Sorcerer", "species": "Human", "level": 7})
	use(c7, "Innate Sorcery").used = 2
	var pts := Bonus.sorcery(c7)
	ok("level 7, none left: still offered, for 2 sorcery points", _row(c7).ok == true and str(_row(c7).note).contains("2 sorcery points (7 left)"), [_row(c7), pts])
	var said := Effects.set_on(c7, "Innate Sorcery", true)
	ok("…it takes them and says so", said.contains("2 sorcery points") and int(Bonus.sorcery(c7).used) == int(pts.used) + 2 and int(use(c7, "Innate Sorcery").used) == 2 and Effects.is_on(c7, "Innate Sorcery"), said)
	Effects.set_on(c7, "Innate Sorcery", false)
	Play.set_used(c7, str(pts.key), 6)
	ok("…with one point left: no", _row(c7).ok == false and Effects.set_on(c7, "Innate Sorcery", true).begins_with("No "), _row(c7))
	# Whose spell is a Sorcerer's: the class's and its features', not another class's.
	var mc := {"meta": {"rules": "2024"}, "classes": [{"name": "Sorcerer", "level": 3, "subclass": "Draconic Sorcery", "spellcasting": {"ability": "cha"}}, {"name": "Warlock", "level": 2, "spellcasting": {"ability": "cha"}}],
		"features": [{"name": "Draconic Spells", "source": "Draconic Sorcery 3", "kind": "class"}, {"name": "Pact of the Tome", "source": "Eldritch Invocations", "kind": "option"}]}
	var is_s := func(src) -> bool: return Effects.sorcerer_spell(mc, {"name": "x", "source": src})
	ok("Sorcerer and its subclass's Draconic Spells yes; a Warlock's, a pact's, an item's, an unknown one no",
		is_s.call("Sorcerer") and is_s.call("Draconic Spells") and not is_s.call("Warlock") and not is_s.call("Pact of the Tome") and not is_s.call("item") and not is_s.call(null))
	# Its minute: ten rounds in a fight.
	var f := made({"year": "2024", "class": "Sorcerer", "species": "Human", "level": 3})
	Effects.set_on(f, "Innate Sorcery", true, "f1", 2)
	ok("round 11: still on; round 12, your turn: over", Effects.prune(f, "f1", 11, true).is_empty() and Effects.prune(f, "f1", 12).is_empty() and Effects.prune(f, "f1", 12, true) == ["Innate Sorcery"] and not Effects.is_on(f, "Innate Sorcery"))
	Effects.set_on(f, "Innate Sorcery", true)
	ok("on before a fight: nothing ends it, then it counts from the fight's round", Effects.prune(f, "", -1).is_empty() and Effects.prune(f, "f2", 1).is_empty() and Effects.prune(f, "f2", 10, true).is_empty() and Effects.prune(f, "f2", 11, true).size() == 1)
	Play.long_rest(f)
	Effects.set_on(f, "Innate Sorcery", true, "f3", 1)
	var end := Play.end_of_fight(f, "f3")
	ok("the fight's end ends it, and Undo brings it back", "Innate Sorcery" in end.ended and not Effects.is_on(f, "Innate Sorcery"), end)
	Play.undo_end_of_fight(f, end.undo)
	ok("…back on", Effects.is_on(f, "Innate Sorcery"))
	Play.long_rest(f)
	ok("a long rest: off, both uses back", not Effects.is_on(f, "Innate Sorcery") and int(use(f, "Innate Sorcery").used) == 0)

func _row(ch: Dictionary) -> Dictionary:
	for e in Bonus.options(ch, Rules.compute(ch)):
		if str(e.name) == "Innate Sorcery":
			return e
	return {}

func _innate_table() -> void:
	var ch := made({"year": "2024", "class": "Sorcerer", "species": "Human", "level": 7, "name": "Hale", "id": "made-hale"})
	sh = load("res://ui/sheet.gd").new().setup(ch)
	root.add_child(sh)
	await _frames()
	# From the Status card with no fight: the sheet's own numbers follow at once.
	var dc: int = int(sh.s.casting[0].dc)
	sh._status_set("fx:Innate Sorcery", true)
	await _frames()
	ok("switched on in Status: the sheet's DC is one more at once", int(sh.s.casting[0].dc) == dc + 1, [dc, sh.s.casting])
	var bolt := {}
	for x in sh.s.spells:
		if x.get("attack") != null and x.computed.has("advFrom"):
			bolt = x
	ok("a Sorcerer spell with an attack roll", not bolt.is_empty())
	var h: Array = await sh._hit_roll(int(bolt.computed.toHit), str(bolt.name), sh._spell_aim(bolt))
	ok("its to-hit rolls with advantage and says from what", str(h[4]) == "adv" and JSON.stringify(h[3]).contains("Innate Sorcery"), h)
	h = await sh._hit_roll(3, "Dagger", {"kind": "weapon", "name": "Dagger", "ab": "dex"})
	ok("a dagger's doesn't", str(h[4]) == "", h)
	sh._status_set("fx:Innate Sorcery", false)
	# Rage from Status outside a fight had the same fault: the attacks kept their old damage.
	var ba := made({"year": "2014", "class": "Barbarian", "species": "Half-Orc", "level": 1})
	var bs = load("res://ui/sheet.gd").new().setup(ba)
	root.add_child(bs)
	await _frames()
	var dmg := func() -> String: return str(bs.s.attacks.filter(func(a): return a.kind == "weapon" and a.get("ab", "") == "str")[0].damage)
	var plain: String = dmg.call()
	bs._status_set("fx:Rage", true)
	await _frames()
	ok("Rage from Status: the axe's damage goes up at once", dmg.call() != plain, [plain, dmg.call()])
	bs.queue_free()
	# In a fight, from the turn strip: the bonus action, a use, and "Not used after all".
	Play.long_rest(ch)
	net.role = "guest"
	net._dm = "dmdev"
	net.ch = ch
	net.shared_file = "t.jpg"
	ch["maps"] = [{"map": "user://t.jpg", "table": true, "tokens": [{"id": "me1", "name": "Hale", "me": true, "c": 1, "r": 1}]}]
	net.fight = {"on": true, "id": "f5", "round": 1, "cur": "me1", "list": [{"id": "me1", "name": "Hale", "dev": net.device_id(), "conds": []}, {"id": "g1", "name": "Goblin", "conds": []}]}
	var ui = load("res://ui/turn_ui.gd").new()
	root.add_child(ui)
	ui.set_character(ch, "obsidian")
	ui.active = true
	ui.net = net
	await _frames()
	await ui._bonus_do(_row(ch), "Start")
	await _frames()
	ok("Start on your turn: on, one use, the bonus action used", Effects.is_on(ch, "Innate Sorcery") and int(use(ch, "Innate Sorcery").used) == 1 and net.my_turn().get("bonus", false) == true, [ch.state, net.my_turn()])
	ui._bonus_undo()
	ok("Not used after all: off, the use back", not Effects.is_on(ch, "Innate Sorcery") and int(use(ch, "Innate Sorcery").used) == 0, ch.state)
	use(ch, "Innate Sorcery").used = 2
	await ui._bonus_do(_row(ch), "Start")
	await _frames()
	var left := int(Bonus.sorcery(ch).max) - int(Bonus.sorcery(ch).used)
	ui._bonus_undo()
	ok("with 2 sorcery points: taken, and given back by the undo", left == 5 and int(Bonus.sorcery(ch).used) == 0 and int(use(ch, "Innate Sorcery").used) == 2, [left, Bonus.sorcery(ch)])
	# Its minute runs out at the start of your turn, and you're told.
	Effects.set_on(ch, "Innate Sorcery", true, "f5", 1)
	Effects._state(ch)["effects"] = ["Innate Sorcery"]
	Effects._state(ch)["fxAt"] = {"Innate Sorcery": {"fight": "f5", "round": 1}}
	net.fight.round = 11
	net._buzz_turn()
	ok("round 11, your turn: it ends", not Effects.is_on(ch, "Innate Sorcery"), ch.state)
	net.fight = {}
	net.role = ""
