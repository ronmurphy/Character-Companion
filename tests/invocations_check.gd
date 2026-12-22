# The warlock's Eldritch Invocations and Pact Boon, the sorcerer's Metamagic, and 2024's Blessed and Druidic
# Warrior (core/invocations.gd, core/maker.gd asks): every one the SRD has, what each asks for, the choices
# inside a choice, and what the app runs of them.
#   godot --headless --path app -s res://tests/invocations_check.gd
extends SceneTree

const Maker := preload("res://core/maker.gd")
const Invoke := preload("res://core/invocations.gd")
const LevelUp := preload("res://core/level_up.gd")
const SpellList := preload("res://core/spell_list.gd")
const SrdSpells := preload("res://core/srd_spells.gd")
const Rules := preload("res://core/engine.gd")
const Play := preload("res://core/play.gd")
const Fight := preload("res://core/fight.gd")
const Multi := preload("res://core/multiclass.gd")
const Build := preload("res://core/build_plan.gd")
const U := preload("res://core/util.gd")
const W := preload("res://ui/level_up.gd")

var fails := 0
var n_checks := 0

func ok(what: String, cond: bool, got = null) -> void:
	n_checks += 1
	if not cond:
		fails += 1
		print("FAIL ", what, "  got: ", got)

func _initialize() -> void:
	_run.call_deferred()

# A warlock of this level: picks is {level: {key: [ids]}}.
func _lock(y: String, lv: int, picks := {}, more := {}) -> Dictionary:
	var c := {"year": y, "class": "Warlock", "species": "Human", "id": "inv", "picks": picks.get(1, {})}
	c.merge(more, true)
	var ch := Maker.make(c)
	for l in range(2, lv + 1):
		Maker.level(ch, {"class": "Warlock", "picks": picks.get(l, {})})
	return ch

func _names(ch: Dictionary, source := "Eldritch Invocations") -> Array:
	return ch.features.filter(func(f): return f.source == source).map(func(f): return f.name)

func _spells(ch: Dictionary, source: String) -> Array:
	return ch.spells.filter(func(x): return x.source == source)

func _at(ch: Dictionary, name: String, source: String) -> int:
	for i in ch.spells.size():
		if ch.spells[i].name == name and ch.spells[i].source == source:
			return i
	return -1

func _ask(asks: Array, key: String) -> Dictionary:
	for a in asks:
		if a.key == key:
			return a
	return {}

func _ids(a: Dictionary) -> Array:
	return a.get("from", []).map(func(e): return e.id)

func _next(ch: Dictionary, picks := {}) -> Array:
	return Maker.asks(ch, 0, int(ch.classes[0].level) + 1, "", {"mods": [], "picks": picks})

func _run() -> void:
	# --- the lists, whole, and what each asks for (counted by hand from SRD 5.1 pages 48-50 and SRD 5.2.1 pages 66-75)
	for w in [["2014", "invocations", 32], ["2024", "invocations", 28], ["2014", "metamagic", 8], ["2024", "metamagic", 10], ["2014", "pacts", 3]]:
		ok("%s: %d %s" % [w[0], w[2], w[1]], Maker.data(w[0])[w[1]].size() == w[2], Maker.data(w[0])[w[1]].keys())
	var lv14 := {5: ["Mire the Mind", "One with Shadows", "Sign of Ill Omen", "Thirsting Blade"], 7: ["Bewitching Whispers", "Dreadful Word", "Sculptor of Flesh"],
		9: ["Ascendant Step", "Minions of Chaos", "Otherworldly Leap", "Whispers of the Grave"], 12: ["Lifedrinker"], 15: ["Chains of Carceri", "Master of Myriad Forms", "Visions of Distant Realms", "Witch Sight"]}
	var lv24 := {2: ["Agonizing Blast", "Devil's Sight", "Eldritch Spear", "Fiendish Vigor", "Lessons of the First Ones", "Mask of Many Faces", "Misty Visions", "Otherworldly Leap", "Repelling Blast"],
		5: ["Ascendant Step", "Eldritch Smite", "Gaze of Two Minds", "Gift of the Depths", "Investment of the Chain Master", "Master of Myriad Forms", "One with Shadows", "Thirsting Blade"],
		7: ["Whispers of the Grave"], 9: ["Gift of the Protectors", "Lifedrinker", "Visions of Distant Realms"], 12: ["Devouring Blade"], 15: ["Witch Sight"]}
	var after := {"2014": {"Book of Ancient Secrets": "Pact of the Tome", "Chains of Carceri": "Pact of the Chain", "Lifedrinker": "Pact of the Blade", "Thirsting Blade": "Pact of the Blade", "Voice of the Chain Master": "Pact of the Chain"},
		"2024": {"Devouring Blade": "Thirsting Blade", "Eldritch Smite": "Pact of the Blade", "Gift of the Protectors": "Pact of the Tome", "Investment of the Chain Master": "Pact of the Chain", "Lifedrinker": "Pact of the Blade", "Thirsting Blade": "Pact of the Blade"}}
	for y in ["2014", "2024"]:
		var by: Dictionary = lv14 if y == "2014" else lv24
		for id in Maker.data(y).invocations:
			var need := Invoke.needs(Maker.data(y).invocations[id])
			var lv := 0
			for l in by:
				if id in by[l]:
					lv = l
			ok("%s %s: from level %d" % [y, id, lv], int(need.level) == lv, need)
			ok("%s %s: after %s" % [y, id, after[y].get(id, "nothing")], need.after == ([after[y][id]] if after[y].has(id) else []), need)
			ok("%s %s: for a cantrip or not" % [y, id], (need.cantrip != "") == Invoke.FOR_A_CANTRIP.has(id), need)
			var b := Invoke.brings(y, id, "Eldritch Blast")
			if b.has("spell"):
				ok("%s %s: %s is in the free rules" % [y, id, b.spell[0]], not SrdSpells.find(b.spell[0], y).is_empty())
				ok("%s %s: its words name %s" % [y, id, b.spell[0]], str(Maker.data(y).invocations[id]).to_lower().contains(str(b.spell[0]).to_lower()))
				ok("%s %s: at will, or once with a slot, as its words say" % [y, id], (b.spell[1] == "slot") == str(Maker.data(y).invocations[id]).contains("using a warlock spell slot"), b.spell)

	# --- 2014's Pact Boon at 3, and the choices inside it
	var ch := _lock("2014", 2)
	var asks := _next(ch)
	ok("2014 warlock 3: a pact boon of three, the app's Tome, and its three cantrips", _ids(_ask(asks, "pact")) == ["Pact of the Blade", "Pact of the Chain", "Pact of the Tome"] and _ask(asks, "pact").pick == ["Pact of the Tome"] and _ask(asks, "tome").n == 3, asks.map(func(a): return a.key))
	ok("…of any class, none it has already", "Guidance" in _ids(_ask(asks, "tome")) and "Vicious Mockery" in _ids(_ask(asks, "tome")) and not "Eldritch Blast" in _ids(_ask(asks, "tome")), _ids(_ask(asks, "tome")))
	ok("another pact picked: no book", _ask(_next(ch, {"pact": ["Pact of the Chain"]}), "tome").is_empty())
	Maker.level(ch, {"class": "Warlock", "picks": {"tome": ["Vicious Mockery", "Druidcraft"]}})
	ok("the pact and its cantrips on the sheet: two as picked, one the app's", _names(ch, "Pact Boon") == ["Pact of the Tome"] and ["Vicious Mockery", "Druidcraft", "Guidance"].all(func(n): return _at(ch, n, "Warlock") >= 0), ch.spells.map(func(x): return x.name))
	ok("…they're warlock spells, not counted as known", SpellList.open(ch).is_empty() and SpellList.caster(ch, "Warlock").cantrips == [2, 2] and ch.spells[_at(ch, "Vicious Mockery", "Warlock")].ability == "cha", SpellList.caster(ch, "Warlock"))
	ok("5: the Tome's own, not the Blade's or the Chain's", "Book of Ancient Secrets" in _ids(_ask(_next(_up(ch.duplicate(true), 4)), "invocations")) and not ["Thirsting Blade", "Voice of the Chain Master"].any(func(n): return n in _ids(_ask(_next(_up(ch.duplicate(true), 4)), "invocations"))))
	LevelUp.undo(ch, 0)
	ok("taken back: no pact, no cantrips of it", _names(ch, "Pact Boon").is_empty() and ["Vicious Mockery", "Druidcraft", "Guidance"].all(func(n): return _at(ch, n, "Warlock") < 0), ch.spells.map(func(x): return x.name))
	ch = _lock("2014", 5, {3: {"pact": ["Pact of the Blade"]}, 5: {"invocations": ["Thirsting Blade"]}})
	ok("Pact of the Blade, then Thirsting Blade at 5", "Thirsting Blade" in _names(ch), _names(ch))
	ch = _lock("2014", 3, {3: {"pact": ["Pact of the Chain"]}})
	var i := _at(ch, "Find Familiar", "Pact of the Chain")
	ok("Pact of the Chain: Find Familiar, as a ritual too", i >= 0 and Play.can_ritual(ch, i), ch.spells.map(func(x): return x.name))
	ch = _lock("2014", 5, {5: {"invocations": ["Book of Ancient Secrets"], "tome_rituals": ["Identify", "Alarm"]}})
	var rit := _spells(ch, "Book of Ancient Secrets")
	ok("Book of Ancient Secrets: two rituals, only as rituals", rit.map(func(x): return x.name) == ["Identify", "Alarm"] and rit.all(func(x): return not x.usesSlot and x.castingTime.ends_with("+ 10 minutes")), rit)
	ok("…a turn can't hold one", Fight.spell_info(rit[0], ch).ct == "other", Fight.spell_info(rit[0], ch))

	# --- no Eldritch Blast: nothing that's for it
	ch = _lock("2014", 1, {}, {"cantrips": ["Chill Touch", "Mage Hand"]})
	ch.spells = ch.spells.filter(func(x): return x.name != "Eldritch Blast")
	ok("2014 without Eldritch Blast: no Agonizing Blast, Eldritch Spear or Repelling Blast", ["Agonizing Blast", "Eldritch Spear", "Repelling Blast"].all(func(n): return not n in _ids(_ask(_next(ch), "invocations"))) and "Beast Speech" in _ids(_ask(_next(ch), "invocations")), _ids(_ask(_next(ch), "invocations")))

	# --- spells at will, and once with a slot
	ch = _lock("2014", 7, {2: {"invocations": ["Armor of Shadows", "Thief of Five Fates"]}, 5: {"invocations": ["Beguiling Influence"]}, 7: {"invocations": ["Sculptor of Flesh"]}})
	i = _at(ch, "Mage Armor", "Armor of Shadows")
	ok("Armor of Shadows: Mage Armor, on yourself", i >= 0 and ch.spells[i].range.origin == "Self" and ch.spells[i].description.begins_with("Armor of Shadows: at will, without a slot, on yourself."), ch.spells[i] if i >= 0 else null)
	ok("…cast again and again, no slot", range(5).all(func(_k): return Play.can_cast(ch, i) and Play.cast(ch, i) == 0) and int(ch.spellSlots.pact.used) == 0 and not Fight.spell_info(ch.spells[i], ch).slot, ch.spellSlots)
	i = _at(ch, "Polymorph", "Sculptor of Flesh")
	ok("Sculptor of Flesh: Polymorph with a pact slot", i >= 0 and Play.spends_slot(ch, ch.spells[i]) and Fight.spell_info(ch.spells[i]).slot and Play.quick_level(ch, i) == 4 and Play.free_cast(ch, ch.spells[i]).is_empty())
	ok("…cast: the slot and its one use", Play.cast(ch, i) == 4 and int(ch.spellSlots.pact.used) == 1 and int(ch.spells[i].uses.used) == 1, ch.spells[i].uses)
	var spent: Dictionary = Play.last_spent.duplicate()
	ok("…not again, with a slot left", not Play.can_cast(ch, i) and Play.cast(ch, i) == -1 and Play.quick_level(ch, i) == -1 and int(ch.spellSlots.pact.used) == 1, ch.spellSlots)
	Play.unspend(ch, spent)
	ok("…the DM takes it back: both come back", int(ch.spellSlots.pact.used) == 0 and int(ch.spells[i].uses.used) == 0 and Play.can_cast(ch, i), ch.spells[i].uses)
	Play.cast(ch, i)
	Play.short_rest(ch)
	ok("…a short rest gives the slot, not the use", int(ch.spellSlots.pact.used) == 0 and not Play.can_cast(ch, i), [ch.spellSlots, ch.spells[i].uses])
	Play.long_rest(ch)
	ok("…a long rest does", Play.can_cast(ch, i), ch.spells[i].uses)
	ch.spellSlots.pact.used = 2
	ok("…and with no slots left it can't be cast", not Play.can_cast(ch, i) and Play.cast(ch, i) == -1 and int(ch.spells[i].uses.used) == 0)
	ch.spellSlots.standard = [{"level": 4, "max": 1, "used": 0}]
	ok("…nor with another class's slot", not Play.can_cast(ch, i))
	var sk: Array = Rules.compute(ch).skills.filter(func(x): return x.id in ["deception", "persuasion"])
	ok("Beguiling Influence: trained in Deception and Persuasion", sk.size() == 2 and sk.all(func(x): return float(x.prof) >= 1.0), sk)

	# --- Eldritch Spear
	var feet := func(c: Dictionary, n: String) -> int: return int(Rules.compute(c).spells.filter(func(x): return x.name == n)[0].computed.range.feet)
	ch = _lock("2014", 2, {2: {"invocations": ["Eldritch Spear", "Agonizing Blast"]}})
	ok("2014 Eldritch Spear: 300 feet", feet.call(ch, "Eldritch Blast") == 300, feet.call(ch, "Eldritch Blast"))
	ch = _lock("2024", 2, {2: {"invocations": ["Eldritch Spear", "Agonizing Blast"], "for_agonizing": ["Chill Touch"]}}, {"cantrips": ["Eldritch Blast", "Chill Touch"]})
	ok("2024: 30 more for each warlock level (2: 180)", feet.call(ch, "Eldritch Blast") == 180, feet.call(ch, "Eldritch Blast"))
	_up(ch, 5)
	ok("…5: 270", feet.call(ch, "Eldritch Blast") == 270, feet.call(ch, "Eldritch Blast"))

	# --- 2024: for a cantrip you pick, and again for another
	var dmg := func(c: Dictionary, n: String) -> int: return int(Rules.compute(c).spells.filter(func(x): return x.name == n)[0].computed.damage.bonus)
	var cha := int(Rules.compute(ch).abilities.cha.mod)
	ok("Agonizing Blast for Chill Touch: its damage only", cha > 0 and dmg.call(ch, "Chill Touch") == cha and dmg.call(ch, "Eldritch Blast") == 0, [dmg.call(ch, "Chill Touch"), dmg.call(ch, "Eldritch Blast")])
	ch = _lock("2024", 2, {}, {"cantrips": ["Eldritch Blast", "Chill Touch"]})
	ok("the app's own: Tome, then Agonizing Blast for Eldritch Blast and Eldritch Mind", _names(ch) == ["Pact of the Tome", "Agonizing Blast", "Eldritch Mind"] and dmg.call(ch, "Eldritch Blast") == int(Rules.compute(ch).abilities.cha.mod), _names(ch))
	_up(ch, 4)
	ok("5: Agonizing Blast again, for the cantrip that's left", "Agonizing Blast" in _ids(_ask(_next(ch), "invocations")) and not "Eldritch Mind" in _ids(_ask(_next(ch), "invocations")))
	Maker.level(ch, {"class": "Warlock", "picks": {"invocations": ["Agonizing Blast", "Gift of the Depths"]}})
	ok("…on the sheet twice", "Agonizing Blast (Chill Touch)" in _names(ch) and _names(ch).size() == 5 and dmg.call(ch, "Chill Touch") > 0 and dmg.call(ch, "Eldritch Blast") > 0, _names(ch))
	var none := _ids(_ask(_next(_up(ch.duplicate(true), 6)), "invocations"))
	ok("…and a third time only when there's a cantrip for it", ("Agonizing Blast" in none) == (Maker._for_cantrips(ch, "2024", "Agonizing Blast").size() > 0), [none, Maker._for_cantrips(ch, "2024", "Agonizing Blast")])
	var sw: Array = Rules.compute(ch).speeds.filter(func(x): return x.type == "swim")
	ok("Gift of the Depths: a swim speed equal to yours", sw.size() == 1 and int(sw[0].value) == int(Rules.compute(ch).speeds[0].value), Rules.compute(ch).speeds)
	i = _at(ch, "Water Breathing", "Gift of the Depths")
	ok("…Water Breathing once, without a slot", Play.cast(ch, i) == 3 and int(ch.spellSlots.pact.used) == 0 and not Play.can_cast(ch, i), ch.spells[i])
	Play.long_rest(ch)
	ok("…and again after a long rest", Play.can_cast(ch, i))

	# --- 2024's pacts are invocations: Tome with its rituals, Chain, Blade and what follows it
	var first := Maker.first_asks({"year": "2024", "class": "Warlock"})
	ok("2024 warlock 1: one of five, none that asks for level 2", _ask(first, "invocations").n == 1 and _ids(_ask(first, "invocations")) == ["Armor of Shadows", "Eldritch Mind", "Pact of the Blade", "Pact of the Chain", "Pact of the Tome"], _ids(_ask(first, "invocations")))
	ok("…the app's Tome: three cantrips and two rituals", _ask(first, "tome").n == 3 and _ask(first, "tome_rituals").n == 2, first.map(func(a): return a.key))
	ch = _lock("2024", 1)
	ok("on the sheet, not counted as prepared", _at(ch, "Find Familiar", "Warlock") >= 0 and ch.spells[_at(ch, "Find Familiar", "Warlock")].alwaysPrepared and SpellList.caster(ch, "Warlock").spells == [2, 2] and SpellList.caster(ch, "Warlock").cantrips == [2, 2], SpellList.caster(ch, "Warlock"))
	ok("…a ritual of the book's as a ritual", Play.can_ritual(ch, _at(ch, "Find Familiar", "Warlock")))
	ch = _lock("2024", 1, {1: {"invocations": ["Pact of the Chain"]}})
	i = _at(ch, "Find Familiar", "Pact of the Chain")
	ok("Pact of the Chain: Find Familiar as an action, no slot", i >= 0 and Play.cast(ch, i) == 0 and Fight.spell_info(ch.spells[i], ch).ct == "action", ch.spells.map(func(x): return x.name))
	ch = _lock("2024", 4, {1: {"invocations": ["Pact of the Blade"]}})
	ok("5: Thirsting Blade and Eldritch Smite after Pact of the Blade; Devouring Blade not yet", ["Thirsting Blade", "Eldritch Smite"].all(func(n): return n in _ids(_ask(_next(ch), "invocations"))) and not "Devouring Blade" in _ids(_ask(_next(ch), "invocations")) and not "Gift of the Protectors" in _ids(_ask(_next(ch), "invocations")))
	ch = _lock("2024", 4)
	ok("…not without it, but beside it", not "Thirsting Blade" in _ids(_ask(_next(ch), "invocations")) and "Thirsting Blade" in _ids(_ask(_next(ch, {"invocations": ["Pact of the Blade"]}), "invocations")))
	ch = _lock("2024", 12, {1: {"invocations": ["Pact of the Blade"]}, 5: {"invocations": ["Thirsting Blade"]}, 12: {"invocations": ["Devouring Blade"]}})
	ok("Devouring Blade at 12, after Thirsting Blade", "Devouring Blade" in _names(ch), _names(ch))

	# --- One with Shadows beside Invisibility as a spell of its own
	ch = _lock("2024", 4, {}, {"spells": ["Invisibility", "Hex"]})
	ok("(Invisibility is one it prepared)", _at(ch, "Invisibility", "Warlock") >= 0, ch.spells.map(func(x): return x.name))
	Maker.level(ch, {"class": "Warlock", "picks": {"invocations": ["One with Shadows", "Devil's Sight"]}})
	i = _at(ch, "Invisibility", "Warlock")
	var own := _at(ch, "Invisibility", "One with Shadows")
	ok("One with Shadows: a row of its own, on yourself, at will; the other still with a slot", own >= 0 and Play.cast(ch, own) == 0 and Play.cast(ch, i) == 3 and ch.spells[i].range.origin == "Touch" and ch.spells[own].range.origin == "Self", [ch.spells[i], ch.spells[own] if own >= 0 else null])
	LevelUp.undo(ch, 0)
	ok("…taken back: only its own row goes", _at(ch, "Invisibility", "Warlock") >= 0 and _at(ch, "Invisibility", "One with Shadows") < 0)

	# --- Eldritch Mind, Witch Sight
	ch = _lock("2024", 1, {1: {"invocations": ["Eldritch Mind"]}})
	ok("Eldritch Mind: advantage on the Concentration save, not on every CON save", Play.concentration_adv(ch) == ["Eldritch Mind"] and Play.roll_d20(ch, "save", "con").mode == "" and Play.roll_d20(ch, "save", "con", "", {"adv": Play.concentration_adv(ch)}).mode == "adv", Play.concentration_adv(ch))
	ok("…nobody else has it", Play.concentration_adv(_lock("2024", 1)).is_empty())
	ch = _lock("2024", 15, {15: {"invocations": ["Witch Sight"]}})
	ok("Witch Sight: truesight 30", Rules.compute(ch).senses.any(func(x): return x.name == "Truesight" and int(x.value) == 30), Rules.compute(ch).senses)

	# --- Lessons of the First Ones: an origin feat, and it goes back with its level
	ch = _lock("2024", 1)
	var pf := func(c: Dictionary) -> int: return Rules.compute(c).skills.filter(func(x): return float(x.prof) >= 1.0).size()
	var was: int = pf.call(ch)
	var n_spells: int = ch.spells.size()
	asks = _next(ch, {"invocations": ["Lessons of the First Ones"], "lessons": ["Skilled"]})
	ok("Lessons: an origin feat, and Skilled's three", _ask(asks, "lessons").n == 1 and "Magic Initiate (Druid)" in _ids(_ask(asks, "lessons")) and _ask(asks, "lesson_skills").n == 3, asks.map(func(a): return a.key))
	Maker.level(ch, {"class": "Warlock", "picks": {"invocations": ["Lessons of the First Ones"], "lessons": ["Skilled"], "lesson_skills": ["stealth", "survival"]}}, false)
	ok("…three more skills, on the sheet", pf.call(ch) == was + 3 and _names(ch, "Lessons of the First Ones") == ["Skilled"], [was, pf.call(ch)])
	LevelUp.undo(ch, 0)
	ok("…taken back", pf.call(ch) == was and _names(ch, "Lessons of the First Ones").is_empty())
	Maker.level(ch, {"class": "Warlock", "picks": {"invocations": ["Lessons of the First Ones"], "lessons": ["Magic Initiate (Druid)"]}}, false)
	ok("…Magic Initiate: two cantrips and a spell", _spells(ch, "Magic Initiate (Druid)").size() == 3, _spells(ch, "Magic Initiate (Druid)").map(func(x): return x.name))
	LevelUp.undo(ch, 0)
	ok("…taken back too", ch.spells.size() == n_spells and _names(ch, "Lessons of the First Ones").is_empty(), ch.spells.map(func(x): return x.name))

	# --- 2024's Blessed and Druidic Warrior
	for w in [["Paladin", "Blessed Warrior", "Cleric", ["Guidance", "Sacred Flame"], "cha"], ["Ranger", "Druidic Warrior", "Druid", ["Guidance", "Starry Wisp"], "wis"]]:
		ch = Maker.make({"year": "2024", "class": w[0]})
		asks = _next(ch, {"style": [w[1]]})
		ok("%s 2: %s in place of a style, two %s cantrips" % [w[0], w[1], w[2]], w[1] in _ids(_ask(asks, "style")) and _ask(asks, "warrior").n == 2 and _ask(asks, "warrior").pick == w[3] and _ids(_ask(asks, "warrior")).all(func(n): return w[2] in SrdSpells.find(n, "2024").classes), _ask(asks, "warrior").get("pick"))
		ok("…not with another style", _ask(_next(ch, {"style": ["Defense"]}), "warrior").is_empty())
		Maker.level(ch, {"class": w[0], "picks": {"style": [w[1]]}})
		ok("…on the sheet, with its own ability", _names(ch, "Fighting Style") == [w[1]] and w[3].all(func(n): return _at(ch, n, w[0]) >= 0 and ch.spells[_at(ch, n, w[0])].ability == w[4]) and str(ch.features.filter(func(f): return f.name == w[1])[0].description).begins_with("You learn two"), ch.spells.map(func(x): return x.name))
		LevelUp.undo(ch, 0)
		ok("…taken back", _at(ch, w[3][0], w[0]) < 0 and _names(ch, "Fighting Style").is_empty())
	ok("a 2024 fighter and a 2014 paladin have neither", not "Blessed Warrior" in Maker.styles_for("2024", "Fighter") and not "Blessed Warrior" in Maker.styles_for("2014", "Paladin") and not "Druidic Warrior" in Maker.styles_for("2024", "Paladin"))

	# --- a build's words, and the plan's levels (which have no spells on them)
	var b: Dictionary = Build.clean({"name": "x", "year": "2014", "species": "Human", "levels": [{"class": "Warlock"}, {"class": "Warlock", "picks": {"invocations": ["agonizing blast", "Eldritch Spear"]}}, {"class": "Warlock", "picks": {"pact": ["pact of the blade"]}},
		{"class": "Warlock"}, {"class": "Warlock", "picks": {"invocations": ["Thirsting Blade"]}}]}).build
	ok("a build's Pact Boon, as the rules write it", b.levels[2].picks == {"pact": ["Pact of the Blade"]}, b.levels[2])
	var rows := Build.walk(b, [], 20)
	ok("its rows: the picks allowed", Build.picked(b.levels[1], _ask(rows[1].asks, "invocations")).size() == 2 and Build.picked(b.levels[4], _ask(rows[4].asks, "invocations")) == ["Thirsting Blade"] and "Pact of the Blade" in Build.brings("2014", "Warlock", 3, b.levels[2]), rows.map(func(r): return r.asks.map(func(a): return a.key)))
	ok("nothing of it missing from the free rules", Build.missing(b).filter(func(x): return x.contains("Blade") or x.contains("Spear")).is_empty(), Build.missing(b))

	# --- the level-up window: a choice inside a choice comes and goes
	ch = _lock("2014", 2)
	ch.identity["levelling"] = "milestone"
	var sh = load("res://ui/sheet.gd").new().setup(ch)
	root.add_child(sh)
	sh.size = Vector2(412, 915)
	for k in 4:
		await process_frame
	W.open_level(sh, -1)
	for k in 2:
		await process_frame
	ok("the window: the pact, and the book's cantrips", "YOUR PACT BOON" in _labels() and "YOUR BOOK OF SHADOWS: THREE CANTRIPS OF ANY CLASS: PICK 3" in _labels(), _labels())
	await _press("Pick_ViciousMockery")
	await _press("Pick_PactoftheChain")
	ok("…another pact: its words, and the book's choice is gone", _labels().any(func(x): return x.begins_with("Pact of the Chain: You learn")) and not _labels().any(func(x): return x.begins_with("YOUR BOOK OF SHADOWS")), _labels())
	await _press("Pick_PactoftheTome")
	await _press("HpAvg")
	await _press("LevelUpDo")
	ok("…back to the Tome and up: Vicious Mockery is on the sheet", _names(ch, "Pact Boon") == ["Pact of the Tome"] and _at(ch, "Vicious Mockery", "Warlock") >= 0, ch.spells.map(func(x): return x.name))
	var mine := Rules.compute(_lock("2024", 5, {2: {"invocations": ["Armor of Shadows", "Agonizing Blast"]}}))
	ok("the Spells tab says at will", mine.spells.filter(func(x): return x.source == "Armor of Shadows").all(func(x): return sh._spell_meta(x).begins_with("at will · 1 action")) and not sh._spell_meta(mine.spells.filter(func(x): return x.name == "Eldritch Blast")[0]).contains("at will"))
	print("%d checks, %d failed" % [n_checks, fails])
	quit(1 if fails else 0)

func _up(ch: Dictionary, lv: int) -> Dictionary:
	while int(ch.classes[0].level) < lv:
		Maker.level(ch, {"class": "Warlock"})
	return ch

func _labels() -> Array:
	return root.find_children("*", "Label", true, false).filter(func(l): return l.is_visible_in_tree() and not l.is_queued_for_deletion()).map(func(l): return l.text)

func _press(name_: String) -> void:
	var hit: Control = null
	for x in root.find_children(name_, "Control", true, false):
		if x.is_visible_in_tree() and not x.is_queued_for_deletion():
			hit = x
	ok("there's a " + name_, hit != null)
	if hit == null:
		return
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = down
		e.position = hit.size / 2.0
		e.global_position = hit.global_position + hit.size / 2.0
		hit.gui_input.emit(e)
	for k in 3:
		await process_frame
