# The review of the wizard's spells (2026-12-26): each mix of fields core/fill_in.gd takes, CAST at a table, and what goes
# to the DM then and on a later turn; what the DM's card says of it; what's turned down. Invented spells only.
# With tests/wizard_spells_check.gd's helpers. Through tests/all.sh (wizard_casts): its own settings.
extends "res://tests/wizard_spells_check.gd"

const FillCard := preload("res://ui/fill_card.gd")
const CASTS := 111

func _run() -> void:
	_forgiven()
	_told_why()
	_the_card()
	_the_file()
	_the_form()
	for y in ["2014", "2024"]:
		await _after_the_hit(y)
		await _later(y)
		await _picked(y)
		await _closed(y)
		await _more(y)
	await _smites()
	await _numbers()
	_dm_card()
	if ran != CASTS:
		print("FAIL %d checks ran, not %d: one crashed on the way (or CASTS is old)" % [ran, CASTS])
		failed += 1
	print("wizard_casts: %d failed" % failed)
	quit(1 if failed else 0)

func turned(more: Dictionary, has: String) -> bool:
	var b := FillIn.build({}, op("X", more), {}, false)
	var good: bool = b.get("error") == "bad_spell" and str(b.get("why", "")).contains(has)
	if not good:
		print("  ", b)
	return good

const HIT := {"dice": "2d6", "type": "poison"}

# ---------- what an AI writes ----------

func _forgiven() -> void:
	var s := made("X", {"save": "con", "damage": HIT, "on_save": "half", "add_modifier": "true", "ritual": 1, "teleport": 30,
		"on_fail": {"conditions": "prone", "repeats": "true", "turns": "3"}})
	ok("yes and numbers as words: every field is kept", s.get("addMod") == true and s.ritual == true and int(s.jump) == 30 and s.sc.cond == ["Prone"] and s.sc.resave == true and int(s.sc.turns) == 3, s)
	ok("pick_one as a word", made("X", {"save": "con", "on_fail": {"conditions": ["Blinded", "Deafened"], "pick_one": "yes"}}).sc.get("choose") == ["Blinded", "Deafened"])
	ok("\"false\" is no", not made("X", {"save": "con", "on_fail": {"conditions": ["Prone"], "repeats": "false"}, "add_modifier": "false", "damage": HIT}).has("addMod")
		and made("X", {"teleport": {"feet": 30, "seen": "false"}}).jumpTo == "in range, seen or not")
	s = made("X", {"save": "con", "damage": HIT.merged({"when": null, "takes": null, "per_slot": null}), "on_save": null, "healing_per_slot": null, "on_fail": null, "teleport": null, "attack": null, "area": null, "school": null})
	ok("null is nothing said", not s.is_empty() and not ["onSave", "damageWhen", "sc", "jump", "healUp"].any(func(k): return s.has(k)) and s.attack == null and s.school == null, s)
	s = made("X", {"save": "wis", "duration": "Concentration, up to 1 minute", "on_fail": {"conditions": ["Frightened"]}})
	ok("concentration by its duration: no turns of its own", s.concentration == true and not s.sc.has("turns"), s)
	var pdf := {"classes": [], "spells": [{"name": "X", "srd": "", "description": "<p>%s</p>" % SrdSpells.NOT_FREE}, {"name": "Y", "srd": "5.1", "description": "<p>Its own text.</p>"}]}
	ok("one the free rules haven't got, from a PDF: it can be filled in", FillIn.build(pdf, op("X", {}), {}, false).ok == true)
	ok("…one with its text, still not", FillIn.build(pdf, op("Y", {}), {}, false).get("error") == "has_text")

func _told_why() -> void:
	for x in [["on_fail as a list", {"save": "con", "on_fail": ["Prone"]}, "on_fail"], ["on_fail as a word", {"save": "con", "on_fail": "Prone"}, "on_fail"], ["damage as words", {"damage": "2d6 fire"}, "damage"],
			["a condition list that isn't", {"save": "con", "on_fail": {"conditions": 3, "words": "x"}}, "a list"], ["a teleport in words", {"teleport": "far"}, "teleport"],
			["a slot's dice of another kind", {"damage": HIT.merged({"per_slot": "1d8"})}, "same kind"], ["half of a hit", {"attack": "ranged", "save": "con", "damage": HIT, "on_save": "half"}, "with an attack"],
			["a later attack that takes nothing said", {"attack": "melee", "damage": HIT.merged({"when": "later"})}, "damage.takes"],
			["an attack with an area and a condition", {"attack": "ranged", "area": {"shape": "sphere", "size": 10}, "on_fail": {"conditions": ["Prone"]}}, "area"],
			["all of it, over an area", {"save": "con", "area": {"shape": "sphere", "size": 10}, "damage": HIT, "on_save": "all"}, "area"],
			["one more a slot, with an area", {"save": "con", "area": {"shape": "sphere", "size": 10}, "on_fail": {"conditions": ["Prone"], "more_per_slot": 1}}, "more_per_slot"],
			["one more a slot, all of the damage", {"save": "con", "damage": HIT, "on_save": "all", "on_fail": {"conditions": ["Prone"], "more_per_slot": 1}}, "more_per_slot"]]:
		ok("turned down, with why: " + x[0], turned(x[1], x[2]))

# ---------- the card ----------

func _the_card() -> void:
	var c := FillIn.spell_chips(made("X", {"attack": "ranged", "save": "con", "damage": HIT, "on_fail": {"conditions": ["Poisoned", "Prone", "Blinded"], "turns": 1, "repeats": true}}))
	ok("an attack and a save: the card says whose save it is", ["Then a CON save", "The DM does that save", "Failed save: Poisoned, Prone and Blinded"].all(func(w): return w in c) and not ["CON save", "Lasts 1 turn", "Saves again each turn"].any(func(w): return w in c), c)
	c = FillIn.spell_chips(made("X", {"save": "con", "damage": HIT, "on_save": "none", "on_fail": {"conditions": ["Prone"], "more_per_slot": 1}}))
	ok("no damage on a made save, one more a slot: said", "CON save, no damage on a made one" in c and "+1 creature a slot" in c, c)
	c = FillIn.spell_chips(made("X", {"save": "con", "damage": HIT.merged({"when": "later"}), "on_fail": {"conditions": ["Prone"], "when": "cast"}}))
	ok("a condition at the cast, damage later: said", "At the cast, failed save: Prone" in c, c)
	var t: Dictionary = load("res://ui/themes.gd").get_theme("obsidian")
	var chip: Control = FillCard.chip(t, "Failed save: " + "pushed far away wwwwwwwwwwwwwwwwwwwwwwww".left(40))
	root.add_child(chip)
	var K = load("res://ui/kit.gd")
	ok("forty letters fit a small phone's card", chip.get_combined_minimum_size().x <= 290 * K.S, [chip.get_combined_minimum_size(), K.S])
	chip.free()

# ---------- this device's file of spells ----------

func _the_file() -> void:
	var a := {"meta": {"rules": "2014"}, "spells": [made("Tar Splash", {"save": "dex", "damage": HIT})]}
	SrdSpells.fill(a)
	var s2 := made("Tar Splash", SPLASH)
	s2.fill["t"] = int(a.spells[0].fill.t) + 5
	a["spells"] = [s2]
	SrdSpells.fill(a)
	var b := {"meta": {"rules": "2014"}, "spells": [{"name": "Tar Splash", "level": 2, "srd": ""}]}
	SrdSpells.fill(b)
	ok("filled in again: the file has the new one, for the device's others", U.dg(b.spells[0], "sc").get("cond") == ["Blinded"] and str(U.dg(b.spells[0], "damage").get("dice")) == "4d6", b.spells[0])
	a["spells"] = [made("Tar Splash", {"save": "dex", "damage": HIT})]
	a.spells[0].fill["t"] = int(s2.fill.t) - 5
	SrdSpells.fill(a)
	ok("…an older one doesn't put it back", str(SrdSpells.mine()["tar splash"].dice) == "4d6", SrdSpells.mine())

# "Change what it does" on one the wizard filled in.
func _the_form() -> void:
	var s := made("Tar Splash", SPLASH.merged({"healing": "1d8", "healing_per_slot": "1d8", "add_modifier": true}))
	var same := {"name": "Tar Splash", "dice": "4d6", "type": "acid", "save": "dex", "attack": null, "healing": "1d8", "rider": false}
	ok("the form saved as it was: nothing of the wizard's is lost", SrdSpells.still_own(s, same) == SrdSpells.entry_of(s).own, SrdSpells.still_own(s, same))
	var e := same.merged({"save": null, "healing": ""}, true)
	e["own"] = SrdSpells.still_own(s, e)
	SrdSpells.apply_mine(s, e)
	ok("its save taken off: its condition goes along", not s.has("sc") and not s.has("onSave") and not s.has("healUp") and s.addMod == true and InApp.save_cond_in(s, "2014").is_empty(), s)
	var h := made("X", {"healing": "1d8+2", "healing_per_slot": "1d8", "damage": {"dice": "1d8+2", "type": "cold", "per_slot": "1d8"}})
	ok("dice with a number: their slot's dice stay", SrdSpells.still_own(h, {"dice": "1d8+2", "healing": "2d8+1"}).get("healUp") == "1d8" and str(h.damage.scaling) == "slot-level", h)
	var l := made("X", {"damage": HIT.merged({"when": "later"})})
	ok("made an attack: a later one takes your action", SrdSpells.still_own(l, {"dice": "2d6", "save": null, "attack": "melee", "healing": ""}).againCost == "action")

# ---------- cast at a table ----------

# Of a caster whose spells go by INT (18), as spell() has the free rules' ones.
func inted(name: String, more: Dictionary) -> Dictionary:
	return made(name, more).merged({"ability": "int"}, true)

func rows_later(n: String, taps := []) -> Array:
	Net.get_net(self)._out.clear()
	sh.roll_later(at(n))
	await _frames(6)
	var p := pick_list()
	if p != null:
		p._finish({"to": [{"kind": "token", "id": "g1", "name": "Goblin"}]})
	return await answered(taps)

func _after_the_hit(y: String) -> void:
	await at_table(y, [], {"spells": [inted("Venom Dart", {"attack": "ranged", "save": "con", "damage": HIT, "on_fail": {"conditions": ["Poisoned"], "turns": 1}}),
		inted("Numb Bolt", {"attack": "ranged", "save": "con", "on_fail": {"conditions": ["Stunned"]}}), inted("Heavy Air", {"save": "str", "damage": HIT, "on_save": "all", "on_fail": {"conditions": ["Prone"]}})]})
	seed(5)
	var l := await cast("Venom Dart")
	ok("%s an attack, then a save: no condition by itself on the hit" % y, l.size() == 1 and int(l[0].get("roll", 0)) > 0 and int(l[0].dmg) > 0 and not l[0].has("cond") and l[0].save == false, l)
	ok("…the save in words on the DM's card, and told to the caster", l.size() == 1 and str(l[0].get("then", "")) == "CON save, DC 16, or poisoned (1 turn)" and _label_with("If it hits: CON save, DC 16, or poisoned (1 turn) (the DM does that save)") != null, l)
	seed(5)
	Net.get_net(self)._out.clear()
	sh._twin_attack(sh.s.spells[at("Venom Dart")], {"id": "g2", "name": "Grik"}, 2, {}, false)
	l = await answered([])
	ok("%s …a twinned one's second hit too" % y, l.size() == 1 and str(l[0].to_id) == "g2" and str(l[0].get("then", "")) == "CON save, DC 16, or poisoned (1 turn)" and not l[0].has("cond"), l)
	next_turn()
	seed(5)
	l = await cast("Numb Bolt")
	ok("%s …with no damage: the hit goes, with its save in words" % y, l.size() == 1 and int(l[0].get("roll", 0)) > 0 and str(l[0].get("then", "")).contains("or stunned") and not l[0].has("cond"), l)
	next_turn()
	l = await cast("Heavy Air")
	ok("%s the damage either way: no save against it" % y, l.size() == 1 and l[0].save == false and int(l[0].dmg) > 0 and str(l[0].get("then", "")) == "STR save, DC 16, or prone", l)

func _later(y: String) -> void:
	var slow := {"save": "con", "on_save": "half", "on_fail": {"conditions": ["Restrained"]}}
	await at_table(y, [], {"spells": [inted("Creeping Frost", slow.merged({"damage": HIT.merged({"when": "later"}), "on_fail": {"conditions": ["Restrained", "Prone"], "pick_one": true}}, true)), inted("Dread Tide", slow.merged({"damage": HIT.merged({"when": "later"}), "on_fail": {"conditions": ["Frightened"], "when": "cast"}}, true)),
		inted("Dawn Lash", slow.merged({"damage": HIT.merged({"when": "again", "takes": "bonus action"}), "duration": "1 minute"})),
		inted("Whip of Sparks", {"attack": "melee", "damage": HIT.merged({"when": "again", "takes": "action"}), "on_fail": {"conditions": ["Prone", "Blinded"], "pick_one": true}})]})
	var net = Net.get_net(self)
	var l := await cast("Creeping Frost")
	ok("%s damage later: no save at the cast" % y, l.is_empty() and "Creeping Frost" in SrdSpells.later_on(net.ch), l)
	l = await rows_later("Creeping Frost", ["Restrained"])
	ok("…its condition comes with its damage", l.size() == 1 and int(l[0].dmg) > 0 and l[0].get("cond") == ["Restrained"] and str(l[0].save_ab) == "con" and l[0].half == true, l)
	next_turn()
	l = await cast("Dread Tide")
	ok("%s …or at the cast, when it says so" % y, l.size() == 1 and int(l[0].dmg) == 0 and l[0].get("cond") == ["Frightened"] and l[0].save == true, l)
	l = await rows_later("Dread Tide")
	ok("…and not with the damage then", l.size() == 1 and int(l[0].dmg) > 0 and not l[0].has("cond"), l)
	next_turn()
	l = await cast("Dawn Lash")
	ok("%s again on later turns, no concentration: on the status row, and it says so" % y, l.size() == 1 and l[0].get("cond") == ["Restrained"] and "Dawn Lash" in SrdSpells.later_on(net.ch) and _label_with("Damage on the status row (your bonus action)") != null, [l, net.ch.state])
	var box: Control = sh._spell_open(at("Dawn Lash"))
	ok("…with its Damage on the opened spell", _labels(box).any(func(x): return str(x.text) == "Damage"))
	box.free()
	ok("…not the turn it was cast on", (await rows_later("Dawn Lash")).is_empty())
	next_turn()
	l = await rows_later("Dawn Lash")
	ok("…the next: its damage and its condition, for the bonus action", l.size() == 1 and int(l[0].dmg) > 0 and l[0].get("cond") == ["Restrained"] and turn_of().bonus == true, [l, turn_of()])
	next_turn()
	seed(5)
	await cast("Whip of Sparks", 2, ["Blinded"])
	next_turn()
	seed(5)
	l = await rows_later("Whip of Sparks", ["Prone"])
	ok("%s an attack again: a roll to hit, and its condition on the hit" % y, l.size() == 1 and int(l[0].get("roll", 0)) > 0 and l[0].get("cond") == ["Prone"] and not l[0].has("save_ab"), l)

func _picked(y: String) -> void:
	var one := {"on_fail": {"conditions": ["Blinded", "Deafened"], "pick_one": true}}
	await at_table(y, [], {"spells": [inted("Dust Slap", {"save": "con", "damage": HIT}.merged(one)), inted("Bell Shot", {"attack": "ranged", "damage": HIT}.merged(one)),
		inted("Shove Wave", {"save": "str", "damage": HIT, "on_fail": {"conditions": ["Prone"], "words": "pushed 10 ft away"}})]})
	var l := await cast("Dust Slap", 2, ["Deafened"])
	ok("%s the caster picks one, with damage: asked, and sent" % y, l.size() == 1 and l[0].get("cond") == ["Deafened"] and int(l[0].dmg) > 0 and l[0].save == true and _label_with("On a failed CON save, also: deafened") != null, l)
	next_turn()
	l = await cast("Dust Slap", 2, ["Blinded"])
	ok("…asked again the next time, the other one", l.size() == 1 and l[0].get("cond") == ["Blinded"], l)
	next_turn()
	seed(5)
	l = await cast("Bell Shot", 2, ["Deafened"])
	ok("%s …on a hit" % y, l.size() == 1 and int(l[0].get("roll", 0)) > 0 and l[0].get("cond") == ["Deafened"], l)
	next_turn()
	l = await cast("Shove Wave")
	ok("%s a condition and words: both go" % y, l.size() == 1 and l[0].get("cond") == ["Prone"] and str(l[0].get("fail", "")) == "pushed 10 ft away" and _label_with("also: prone, pushed 10 ft away") != null, l)

# The question closed with nothing picked: nothing cast (the slot was gone and nothing went, 2026-12-26).
func _closed(y: String) -> void:
	var one := {"on_fail": {"conditions": ["Blinded", "Deafened"], "pick_one": true}}
	await at_table(y, ["Contagion"] if y == "2014" else [], {"spells": ([spell("Contagion", y)] if y == "2014" else []) + [inted("Dim Whisper", {"save": "con", "concentration": true}.merged(one)), inted("Dust Slap", {"save": "con", "damage": HIT}.merged(one)),
		inted("Bell Shot", {"attack": "ranged", "damage": HIT}.merged(one)), inted("Creeping Frost", {"save": "con", "on_save": "half", "damage": HIT.merged({"when": "later"})}.merged(one)),
		inted("Whip of Sparks", {"attack": "melee", "damage": HIT.merged({"when": "again", "takes": "action"})}.merged(one))]})
	var ch: Dictionary = Net.get_net(self).ch
	var used := func() -> int: return ch.spellSlots.standard.reduce(func(n, s): return n + int(s.used), 0)
	for n in ["Dim Whisper", "Dust Slap", "Bell Shot"] + (["Contagion"] if y == "2014" else []):
		next_turn()
		var l := await cast(n, 5 if n == "Contagion" else 2)
		var asked := await _shut(n)
		l += await answered([])
		ok("%s %s: the question closed casts nothing: slot, action and concentration kept" % [y, n], asked and l.is_empty() and used.call() == 0 and turn_of().get("action", false) != true and Play.concentration(ch) == "", [asked, l, used.call(), turn_of()])
	next_turn()
	var l := await cast("Dim Whisper", 2, ["Deafened"])
	ok("…answered, it goes", l.size() == 1 and l[0].get("cond") == ["Deafened"] and used.call() == 1, [l, used.call()])
	next_turn()
	await cast("Creeping Frost")
	l = await rows_later("Creeping Frost")
	var asked := await _shut("Creeping Frost")
	l += await answered([])
	ok("…with its damage later: closed, nothing rolled", asked and l.is_empty(), [asked, l])
	next_turn()
	await cast("Whip of Sparks", 2, ["Blinded"])
	next_turn()
	l = await rows_later("Whip of Sparks")
	asked = await _shut("Whip of Sparks")
	l += await answered([])
	ok("…with its attack again: closed, no action used", asked and l.is_empty() and turn_of().get("action", false) != true, [asked, l, turn_of()])

# Closes the question for that spell. Whether it was up.
func _shut(n: String) -> bool:
	var up := get_nodes_in_group("cc_popup").filter(func(d): return not d.is_queued_for_deletion() and _labels(d).any(func(x): return str(x.text).begins_with(n + " · which")))
	for d in up:
		d.queue_free()
	await _frames(6)
	return up.size() == 1

func _more(y: String) -> void:
	await at_table(y, [], {"spells": [inted("Mind Pinch", {"save": "int", "damage": HIT, "on_save": "half", "on_fail": {"words": "no reactions", "more_per_slot": 1}})]})
	var l := await cast("Mind Pinch", 2)
	ok("%s one more a slot, with damage: one at its own level" % y, l.map(func(r): return str(r.to_id)) == ["g1"], l)
	next_turn()
	l = await cast("Mind Pinch", 4, ["Grik", "Far one"])
	ok("…three with a slot two levels up, the same damage, a save each", l.map(func(r): return str(r.to_id)) == ["g1", "g2", "g3"] and l.all(func(r): return int(r.dmg) == int(l[0].dmg) and r.save == true and str(r.get("fail")) == "no reactions"), l)

func _smites() -> void:
	for y in ["2014", "2024"]:
		await at_table(y, [], {"spells": [inted("Dazing Smite", {"castingTime": "1 bonus action", "range": {"feet": 0, "origin": "Self"}, "save": "con", "concentration": true, "damage": {"dice": "3d8", "type": "radiant"},
			"on_save": "none", "on_fail": {"conditions": ["Blinded"], "repeats": true}})]})
		var l := await cast("Dazing Smite")
		if y == "2014":
			ok("2014 a smite waits for its hit: no save at the cast", l.is_empty(), l)
			l = await rows_later("Dazing Smite")
		ok("%s …its damage whole, then the save in words" % y, l.size() == 1 and l[0].save == false and int(l[0].dmg) >= 3 and str(l[0].get("then", "")) == "CON save, DC 16, or blinded (it saves again each turn)" and not l[0].has("cond"), l)

func _numbers() -> void:
	await at_table("2014", [], {"spells": [inted("Bright Lance", {"save": "dex", "damage": {"dice": "1d8+2", "type": "radiant", "per_slot": "1d8"}, "add_modifier": true}), inted("Warm Balm", {"healing": "1d8+2", "healing_per_slot": "1d8", "add_modifier": true})],
		"modifiers": [{"type": "bonus", "subType": "spell-damage-radiant", "value": 3, "source": "X"}]})
	var sp: Dictionary = sh.s.spells[at("Bright Lance")]
	ok("your modifier on top of a number and another bonus: 1d8 + 2 + 3 + 4", sh._dice_at(sp, 2) == "1d8+9" and sh._dice_at(sp, 4) == "3d8+9", [sh._dice_at(sp, 2), sh._dice_at(sp, 4)])
	var l := await cast("Bright Lance")
	ok("…and in the roll", l.size() == 1 and int(l[0].dmg) in range(10, 18), l)
	var ch: Dictionary = Net.get_net(self).ch
	ok("…healing too", HealTo.spell_expr(ch, sh.s.spells[at("Warm Balm")], 3, sh.s.abilities) == "2d8+6", HealTo.spell_expr(ch, sh.s.spells[at("Warm Balm")], 3, sh.s.abilities))
	ok("dice and numbers put together", [SrdSpells.with_plus("1d8", 4), SrdSpells.with_plus("1d8 - 1", 4), SrdSpells.with_plus("2d6+3", -3), SrdSpells.with_plus("1d8+2", 0)] == ["1d8+4", "1d8+3", "2d6", "1d8+2"])

# The DM's own card: the words beside the condition.
func _dm_card() -> void:
	var net = Net.get_net(self)
	net.role = "host"
	var t: Dictionary = load("res://ui/themes.gd").get_theme("obsidian")
	var how := func(more: Dictionary) -> String:
		HitCard.player_attack(self, t, {"who": "Eri", "dev": "dev1", "to": "Goblin", "to_id": "g1", "attack": "Shove Wave", "dmg": 0, "type": "", "crit": false, "save": true, "save_ab": "str", "dc": 60, "half": false, "spell": true, "nofx": true, "ed": "2014"}.merged(more, true), net)
		var hb: Node = root.get_node("HitCards/Box")
		return str((hb.get_child(hb.get_child_count() - 1).get_meta("hits") as Array)[-1].how)
	var said: String = how.call({"cond": ["Prone"], "fail": "pushed 10 ft away"})
	ok("the DM's card: the condition and the words", said.contains("prone, pushed 10 ft away"), said)
	said = how.call({"save": false, "roll": 25, "dmg": 3, "type": "poison", "then": "CON save, DC 16, or poisoned, blinded and deafened, pushed 10 ft away and it drops what it holds"})
	ok("…a long save after a hit, whole", said.contains("drops what it holds"), said)
