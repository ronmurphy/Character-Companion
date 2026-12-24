# Our own character creator without a screen (core/maker.gd): every class with every species, both years,
# makes a whole character; the numbers of some against the free rules, worked out by hand; the four
# example characters; levels up and back down. godot --headless --path . -s res://tests/maker_check.gd
# All of it takes minutes, so tests/all.sh runs it as eight parts side by side: "-- K N" does every Nth of
# the long lists, from the Kth; the first also does what is only there once. With no numbers: everything.
extends SceneTree
const U := preload("res://core/util.gd")
const Maker := preload("res://core/maker.gd")
const Rules := preload("res://core/engine.gd")
const LevelUp := preload("res://core/level_up.gd")
const SpellList := preload("res://core/spell_list.gd")
const Items := preload("res://core/srd_items.gd")
const Bonus := preload("res://core/bonus.gd")
const Play := preload("res://core/play.gd")

var fails := 0
var part := 0
var parts := 1
var _nth := 0  # how far down the long list being done

# The next of a long list: whether it's this part's.
func _mine() -> bool:
	_nth += 1
	return (_nth - 1) % parts == part

func ok(what: String, good: bool, got = null) -> void:
	if not good:
		fails += 1
		print("FAIL ", what, "  got: ", got)

func _skill(s: Dictionary, id: String) -> int:
	for x in s.skills:
		if x.id == id:
			return int(x.total)
	return -99

func _atk(s: Dictionary, name: String) -> Dictionary:
	for a in s.attacks:
		if a.name == name:
			return a
	return {}

func _names(list: Array) -> Array:
	return list.map(func(x): return str(x.name))

# The same character in this armor (and shield) alone, with this Strength.
func _wearing(ch: Dictionary, armor: String, shield: bool, strength: int) -> Dictionary:
	for it in ch["items"]:
		it.equipped = false
	for nm in [armor, "Shield" if shield else ""]:
		if nm != "":
			var e := Items.find(nm, str(ch.meta.rules))
			ok(nm + " is an item the app has", not e.is_empty())
			e["equipped"] = true
			ch["items"].append(e)
	ch.abilities.str = {"base": strength, "bonus": 0, "override": strength}
	return ch

func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	if a.size() == 2:
		part = int(a[0])
		parts = int(a[1])
	ok("a part there is", part >= 0 and part < parts, a)
	var every := "for k in %s; do CMD[maker_$k]=" % " ".join(range(parts).map(func(i): return str(i)))
	ok("tests/all.sh runs every part", parts == 1 or FileAccess.get_file_as_string("res://tests/all.sh").contains(every), every)
	_everyone()
	if part == 0:
		_by_hand()
		_choices()
	_every_level()
	_back_down()
	print("maker: ", "all passed" if fails == 0 else "%d failed" % fails)
	quit(1 if fails else 0)

# How many of `all` things are this part's.
func _share(all: int) -> int:
	return range(all).filter(func(i): return i % parts == part).size()

# --- everyone with everything: whole, nothing unknown, no place left open at level 1 ---
func _everyone() -> void:
	_nth = 0
	var n := 0
	for y in ["2014", "2024"]:
		ok(y + ": 12 classes, 9 species", Maker.classes(y).size() == 12 and Maker.species(y).size() == 9)
		for cn in Maker.classes(y):
			for kit in Maker.classes(y)[cn].kits:
				for it in kit["items"]:
					var nm: String = it[0] if it is Array else it
					ok("%s %s: %s is an item the app has" % [y, cn, nm], not Items.find(nm, y).is_empty())
			for sp in Maker.species(y):
				if not _mine():
					continue
				var ch: Dictionary = JSON.parse_string(JSON.stringify(Maker.make({"year": y, "class": cn, "species": sp.name})))
				var s := Rules.compute(ch)
				var who := "%s %s %s" % [y, sp.name, cn]
				n += 1
				ok(who + ": level 1, whole", s.level == 1 and ch.format == "dndv-character" and str(ch.identity.name) != "")
				ok(who + ": hit points", int(s.hitPoints.max) >= int(ch.classes[0].hitDie) - 1 and s.hitPoints.current == s.hitPoints.max, s.hitPoints.max)
				ok(who + ": an attack it's trained with", s.attacks.filter(func(a): return a.kind != "unarmed").all(func(a): return a.proficient), s.attacks.filter(func(a): return not a.proficient).map(func(a): return a.name))
				ok(who + ": armor it's trained in", not s.defenses.has("untrained"), s.defenses.get("untrained"))
				var prof: int = s.skills.filter(func(x): return x.prof >= 1).size()
				var want: int = int(Maker.classes(y)[cn].skills.n) + 2
				ok(who + ": %d skills at least" % want, prof >= want, prof)
				var o := SpellList.open(ch, s)
				ok(who + ": no spell place left open", o.is_empty(), o)
				var dup := {}
				for x in ch.spells:
					ok(who + ": %s once" % x.name, not dup.has(x.name))
					dup[x.name] = true
				var langs: Array = s.proficiencies.languages
				ok(who + ": languages", langs.size() >= 2 and "Common" in langs, langs)
				ok(who + ": every feature has its words", ch.features.all(func(f): return str(f.description).strip_edges() != ""), ch.features.filter(func(f): return str(f.description).strip_edges() == "").map(func(f): return f.name))
	ok("216 characters made, over all the parts", _nth == 216 and n == _share(216), [_nth, n])

# --- the numbers, by hand ---
func _by_hand() -> void:
	# 2014 Half-Orc Barbarian: 15+2 STR, 13 DEX, 14+1 CON (the standard array where SRD 5.2 puts it).
	var ch := Maker.make({"class": "Barbarian", "species": "Half-Orc", "name": "Brakka"})
	var s := Rules.compute(ch)
	ok("Brakka: STR 17, CON 15", s.abilities.str.score == 17 and s.abilities.con.score == 15, [s.abilities.str.score, s.abilities.con.score])
	ok("Brakka: 14 HP (12 + 2)", s.hitPoints.max == 14, s.hitPoints.max)
	ok("Brakka: AC 13 (10 + DEX 1 + CON 2)", s.armorClass.total == 13, s.armorClass)
	ok("Brakka: greataxe +5, 1d12+3", _atk(s, "Greataxe").toHit == 5 and str(_atk(s, "Greataxe").damage).begins_with("1d12+3"), _atk(s, "Greataxe"))
	ok("Brakka: Rage, 2 a long rest, in the bonus list", Bonus.options(ch, s).any(func(e): return e.name == "Rage" and e.uses.max == 2), _names(Bonus.options(ch, s)))
	ok("Brakka: Intimidation from the species", _skill(s, "intimidation") == 1, _skill(s, "intimidation"))
	ok("Brakka: Common and Orc, two more", "Orc" in s.proficiencies.languages and s.proficiencies.languages.size() == 4, s.proficiencies.languages)
	# 2014 Hill Dwarf Cleric (Life at 1): 14 STR, 8 DEX, 13+2 CON, 15+1 WIS. Scale mail 14 - 1 + shield 2 = 15.
	ch = Maker.make({"class": "Cleric", "species": "Dwarf"})
	s = Rules.compute(ch)
	ok("dwarf cleric: 11 HP (8 + 2 + 1 tough)", s.hitPoints.max == 11, s.hitPoints)
	ok("dwarf cleric: AC 15", s.armorClass.total == 15, s.armorClass)
	ok("dwarf cleric: Life, heavy armor, 25 ft", ch.classes[0].subclass == "Life" and "Heavy Armor" in s.proficiencies.armor and s.speeds[0].value == 25, [ch.classes[0].subclass, s.proficiencies.armor])
	ok("dwarf cleric: Bless and Cure Wounds always ready", ch.spells.filter(func(x): return x.alwaysPrepared).map(func(x): return x.name) == ["Bless", "Cure Wounds"], ch.spells.map(func(x): return [x.name, x.alwaysPrepared]))
	ok("dwarf cleric: 4 more prepared (1 + WIS 3)", ch.spells.filter(func(x): return int(x.level) == 1 and not x.alwaysPrepared).size() == 4)
	ok("dwarf cleric: two level 1 slots", ch.spellSlots.standard == [{"level": 1, "max": 2, "used": 0}], ch.spellSlots)
	ok("dwarf cleric: poison halved", "Poison" in s.defenses.resistances, s.defenses.resistances)
	# 2014 Half-Elf Bard: CHA 15+2, and +1 on DEX (14) and CON (12) or INT (13): the best two.
	ch = Maker.make({"class": "Bard", "species": "Half-Elf"})
	s = Rules.compute(ch)
	ok("half-elf bard: CHA 17, two others +1", s.abilities.cha.score == 17 and ch.made.up.size() == 3, ch.made.up)
	ok("half-elf bard: 7 skills", s.skills.filter(func(x): return x.prof == 1).size() == 7, s.skills.filter(func(x): return x.prof == 1).size())
	ok("half-elf bard: 4 spells and 2 cantrips known, Faerie Fire", ch.spells.size() == 6 and ch.spells.any(func(x): return x.name == "Faerie Fire"), ch.spells.map(func(x): return x.name))
	# 2014 Human Fighter: every score +1. Chain mail 16 + shield 2 + Defense 1 = 19.
	ch = Maker.make({"class": "Fighter", "species": "Human"})
	s = Rules.compute(ch)
	ok("human fighter: AC 19", s.armorClass.total == 19, s.armorClass)
	ok("human fighter: every score one up", Maker.ABILS.all(func(a): return s.abilities[a].score == int(ch.made.scores[a]) + 1))
	ch = Maker.make({"class": "Fighter", "species": "Human", "kit": 1, "style": "Great Weapon Fighting"})
	s = Rules.compute(ch)
	ok("the big sword: 2d6, no shield up, AC 16", _atk(s, "Greatsword").gwf == "2014" and s.armorClass.total == 16, [_atk(s, "Greatsword"), s.armorClass.total])
	ch = Maker.make({"class": "Fighter", "species": "Human", "kit": 2, "style": "Archery"})
	s = Rules.compute(ch)
	ok("the bow: +2 to hit from Archery (2 + 2 + DEX 2)", _atk(s, "Longbow").toHit == 6, _atk(s, "Longbow"))
	# 2024 Orc Barbarian, Soldier: +1 STR (16) and +2 CON (16): 12 + 3 HP; AC 10 + 1 + 3.
	ch = Maker.make({"year": "2024", "class": "Barbarian"})
	s = Rules.compute(ch)
	ok("2024 orc barbarian: STR 16, CON 16, 15 HP, AC 14", [s.abilities.str.score, s.abilities.con.score, s.hitPoints.max, s.armorClass.total] == [16, 16, 15, 14], [ch.made.up, s.hitPoints.max, s.armorClass.total])
	ch = Maker.make({"year": "2024", "class": "Barbarian", "up": {"str": 2, "dex": 1}})
	ok("2024: the player's own +2 and +1 are kept", ch.made.up == {"str": 2, "dex": 1}, ch.made.up)
	ok("2024: the Soldier's feat, 29 gp", ch.features.any(func(f): return f.name == "Savage Attacker") and ch.currency.gp == 29, ch.currency.gp)
	ok("2024: the weapon's mastery shows", str(_atk(s, "Greataxe").notes).contains("Mastery"), _atk(s, "Greataxe").notes)
	ok("2024: Common and two more", s.proficiencies.languages.size() == 3, s.proficiencies.languages)
	# 2024 Criminal Rogue: Alert adds the proficiency bonus to initiative. DEX 15+2 = 17.
	ch = Maker.make({"year": "2024", "class": "Rogue"})
	s = Rules.compute(ch)
	ok("2024 rogue: initiative +5 (DEX 3, Alert 2)", s.initiative.total == 5, s.initiative)
	ok("2024 rogue: Stealth doubled (+7)", _skill(s, "stealth") == 7, _skill(s, "stealth"))
	ch = Maker.make({"class": "Monk", "species": "Elf"})
	s = Rules.compute(ch)
	ok("2014 elf monk: AC 15 (DEX 3, WIS 2), fists +5 1d4+3", s.armorClass.total == 15 and _atk(s, "Unarmed Strike").toHit == 5 and str(_atk(s, "Unarmed Strike").damage) == "1d4+3 Bludgeoning", [s.armorClass.total, _atk(s, "Unarmed Strike")])
	# 2024 species with a lineage.
	ch = Maker.make({"year": "2024", "class": "Druid", "species": "Elf"})
	s = Rules.compute(ch)
	ok("2024 wood elf: 35 ft, Druidcraft", s.speeds[0].value == 35 and ch.identity.species == "Wood Elf" and ch.spells.any(func(x): return x.name == "Druidcraft"), [s.speeds, ch.identity.species])
	ch = Maker.make({"year": "2024", "class": "Wizard", "species": "Elf", "lineage": "Drow"})
	ok("2024 drow: sees 120 ft", Rules.compute(ch).senses[0].value == 120, Rules.compute(ch).senses)
	ch = Maker.make({"class": "Paladin", "species": "Dragonborn", "dragon": "Blue"})
	ok("blue dragonborn: lightning halved", "Lightning" in Rules.compute(ch).defenses.resistances and ch.resources.any(func(r): return r.name == "Breath Weapon"))
	# The player's own picks are kept, the ones the rules don't allow aren't.
	ch = Maker.make({"class": "Fighter", "species": "Human", "skills": ["history", "arcana", "survival"], "background": "Acolyte"})
	ok("a fighter's own skills: History and Survival, not Arcana", ch.made.skills == ["history", "survival"], ch.made.skills)
	ok("an acolyte's Insight and Religion", _skill(Rules.compute(ch), "religion") == 2 - 1 + 0 or _skill(Rules.compute(ch), "religion") >= 1, _skill(Rules.compute(ch), "religion"))

	# --- the four examples (level 5, 2014) ---
	for e in [["Aldous", "Wizard", "Human", "Evocation"], ["Brakka", "Barbarian", "Half-Orc", "Berserker"], ["Vesper", "Warlock", "Tiefling", "Fiend"], ["Wren", "Rogue", "Halfling", "Thief"]]:
		ch = Maker.make({"name": e[0], "class": e[1], "species": e[2], "level": 5})
		s = Rules.compute(ch)
		print("%s, %s %s 5 (%s): %d HP, AC %d, %s" % [e[0], ch.identity.species, e[1], ch.classes[0].subclass, s.hitPoints.max, s.armorClass.total,
			", ".join(s.attacks.filter(func(a): return a.kind != "unarmed").map(func(a): return "%s +%d %s" % [a.name, a.toHit, a.damage]))])
		print("   ", ", ".join(ch.resources.map(func(r): return "%s %s" % [r.name, r.get("maxFrom", U.ns(r.max))])), " | ", LevelUp.slots_text(ch.spellSlots), " | ", ", ".join(_names(ch.spells)))
		ok(e[0] + ": level 5, the subclass", s.level == 5 and ch.classes[0].subclass == e[3], [s.level, ch.classes[0].subclass])
		ok(e[0] + ": no XP level waiting", LevelUp.due(ch) == 0)
	ok("Wren: DEX 18 and CON 14 at 5 (17 + 1, 13 + 1), 38 HP", [s.abilities.dex.score, s.abilities.con.score, s.hitPoints.max] == [18, 14, 38], [s.abilities.dex.score, s.abilities.con.score, s.hitPoints.max])
	# A spell the class picked that a species or subclass then gives: one row, always ready, its place free.
	ch = Maker.make({"class": "Warlock", "species": "Tiefling", "level": 5})
	for sn in ["Hellish Rebuke", "Darkness"]:
		var rows: Array = ch.spells.filter(func(x): return x.name == sn)
		ok("tiefling warlock: %s once, free once a long rest" % sn, rows.size() == 1 and rows[0].alwaysPrepared and rows[0].uses is Dictionary and rows[0].uses.max == 1, rows)
	ok("tiefling warlock: 6 spells known beside those two", SpellList.caster(ch, "Warlock").spells == [6, 6], SpellList.caster(ch, "Warlock").spells)
	ch = Maker.make({"year": "2024", "class": "Cleric", "level": 3})
	ok("2024 life cleric 3: Bless and Cure Wounds always ready, places filled again", ["Bless", "Cure Wounds"].all(func(sn): return ch.spells.any(func(x): return x.name == sn and x.alwaysPrepared)) and SpellList.open(ch, Rules.compute(ch)).is_empty(), SpellList.open(ch, Rules.compute(ch)))

# --- no spell place left open at any level (2026-12-22: the picks stopped at 3rd-level spells, so a
# 2014 cleric was a spell short from level 2 and a wizard 27 short at 20) ---
func _every_level() -> void:
	_nth = 0
	var n := 0
	for y in ["2014", "2024"]:
		for cn in Maker.classes(y):
			for lv in range(1, 21):
				if not _mine():
					continue
				n += 1
				var h := Maker.make({"year": y, "class": cn, "level": lv})
				var left := SpellList.open(h, Rules.compute(h))
				ok("%s %s %d: every spell place filled" % [y, cn, lv], left.is_empty(), left)
				var once := {}
				for x in h.spells:
					ok("%s %s %d: %s once" % [y, cn, lv, x.name], not once.has(x.name))
					once[x.name] = true
	ok("480 characters, over all the parts", _nth == 480 and n == _share(480), [_nth, n])

# --- what comes with the levels, some worked out by hand ---
func _choices() -> void:
	var s: Dictionary
	# A feat's Magic Missile isn't picked again: a Sage sorcerer still gets its 10 at level 6.
	var ch := Maker.make({"year": "2024", "class": "Sorcerer", "species": "Tiefling", "background": "Sage", "level": 6})
	ok("2024 Sage sorcerer 6: 10 prepared", SpellList.caster(ch, "Sorcerer").spells == [10, 10], SpellList.caster(ch, "Sorcerer").spells)

	# --- the spells a class gives by itself (SRD 5.2), always ready ---
	for w in [["Paladin", 1, "Divine Smite", -1], ["Paladin", 2, "Divine Smite", 1], ["Paladin", 5, "Find Steed", 1], ["Ranger", 1, "Hunter's Mark", 0], ["Druid", 1, "Speak with Animals", 0],
			["Warlock", 8, "Contact Other Plane", -1], ["Warlock", 9, "Contact Other Plane", 1], ["Bard", 20, "Power Word Heal", 0], ["Bard", 20, "Power Word Kill", 0]]:
		var h := Maker.make({"year": "2024", "class": w[0], "level": w[1]})
		var got: Array = h.spells.filter(func(x): return x.name == w[2] and x.alwaysPrepared)
		var free := -1 if got.is_empty() else (int(got[0].uses.max) if got[0].uses is Dictionary else 0)
		ok("2024 %s %d: %s, free casts %d (-1: hasn't got it)" % w.slice(0, 4), free == int(w[3]), free)
		if free >= 0:
			ok("2024 %s: %s takes a slot too" % [w[0], w[2]], got[0].usesSlot)
	# A ranger's two free Hunter's Marks are the Favored Enemy counter's.
	ch = Maker.make({"year": "2024", "class": "Ranger"})
	for i in ch.spells.size():
		if ch.spells[i].name == "Hunter's Mark":
			Play.cast(ch, i)
	ok("2024 ranger: Hunter's Mark spends Favored Enemy first, no slot", ch.resources.any(func(r): return r.name == "Favored Enemy" and int(r.used) == 1) and int(ch.spellSlots.standard[0].used) == 0, [ch.resources.map(func(r): return [r.name, r.used]), ch.spellSlots])
	# Mystic Arcanum, both years: one of each level, once a long rest, no slot; − takes it back.
	for y in ["2014", "2024"]:
		ch = Maker.make({"year": y, "class": "Warlock", "level": 17})
		var arc: Array = ch.spells.filter(func(x): return int(x.level) > 5)
		ok(y + " warlock 17: four Mystic Arcanum spells, 6 to 9", arc.map(func(x): return int(x.level)) == [6, 7, 8, 9] and arc.all(func(x): return not x.usesSlot and int(x.uses.max) == 1), arc.map(func(x): return [x.name, x.level, x.usesSlot, x.uses]))
		LevelUp.undo(ch, 0)
		ok(y + " warlock back at 16: three", ch.spells.filter(func(x): return int(x.level) > 5).size() == 3)

	# --- speed and what you wear (Duet's night list, 2026-12-22) ---
	for w in [["2014", "Fighter", "Dwarf", 1, "Plate Armor", false, 25, "a 2014 dwarf isn't slowed by heavy armor"], ["2014", "Fighter", "Human", 1, "Plate Armor", false, 20, "a human is, by 10 ft, under its Strength"],
			["2024", "Fighter", "Dwarf", 1, "Plate Armor", false, 20, "a 2024 dwarf is too"],
			["2014", "Monk", "Human", 2, "", false, 40, "Unarmored Movement"], ["2014", "Monk", "Human", 2, "", true, 30, "not with a shield"], ["2024", "Monk", "Human", 6, "Leather Armor", false, 30, "not in armor"], ["2024", "Monk", "Human", 6, "", false, 45, "+15 at 6"],
			["2014", "Barbarian", "Human", 5, "Half Plate Armor", false, 40, "Fast Movement in medium armor"], ["2014", "Barbarian", "Human", 5, "Plate Armor", false, 30, "not in heavy armor"], ["2024", "Barbarian", "Human", 5, "Plate Armor", false, 30, "not in heavy armor"],
			["2024", "Ranger", "Human", 6, "Studded Leather Armor", false, 40, "Roving"], ["2024", "Ranger", "Human", 6, "Plate Armor", false, 30, "Roving, not in heavy armor"]]:
		ch = _wearing(Maker.make({"year": w[0], "class": w[1], "species": w[2], "level": w[3]}), w[4], w[5], 13 if w[1] == "Fighter" else 15)
		s = Rules.compute(ch)
		ok("%s %s %s %d in %s%s: %d ft (%s)" % [w[0], w[2], w[1], w[3], "nothing" if w[4] == "" else w[4], " and a shield" if w[5] else "", w[6], w[7]], int(s.speeds[0].value) == int(w[6]), s.speeds)
	ch = _wearing(Maker.make({"class": "Fighter", "species": "Dwarf"}), "Plate Armor", false, 13)
	ch.erase("made")
	ch.identity.species = "Mountain Dwarf"  # as D&D Beyond names one
	ok("an imported 2014 dwarf isn't slowed either", int(Rules.compute(ch).speeds[0].value) == 25, Rules.compute(ch).speeds)

	# --- the choices that go on coming with levels (SRD 5.1 and 5.2), and − takes them back ---
	for w in [["2014", "Sorcerer", "metamagic", {1: 0, 3: 2, 10: 3, 17: 4}], ["2024", "Sorcerer", "metamagic", {1: 0, 2: 2, 10: 4, 17: 6}],
			["2014", "Warlock", "invocations", {1: 0, 2: 2, 5: 3, 7: 4, 9: 5, 12: 6, 15: 7, 18: 8}], ["2024", "Warlock", "invocations", {1: 1, 2: 3, 5: 5, 7: 6, 9: 7, 12: 8, 15: 9, 18: 10}]]:
		var texts: Dictionary = Maker.data(w[0])[w[2]]
		var picks := func(h): return _names(h.features).filter(func(k): return texts.has(k))
		var up := Maker.make({"year": w[0], "class": w[1], "level": 20})
		for lv in range(20, 0, -1):
			var want := 0
			for at in w[3]:
				if lv >= int(at):
					want = int(w[3][at])
			var got: Array = picks.call(up)
			ok("%s %s back at %d: %d %s" % [w[0], w[1], lv, want, w[2]], got.size() == want, got)
			if w[3].has(lv):
				var fresh: Array = picks.call(Maker.make({"year": w[0], "class": w[1], "level": lv}))
				ok("%s %s made at %d: the same %d" % [w[0], w[1], lv, want], fresh == got, [fresh, got])
			for k in got:
				var need := RegEx.create_from_string("Level (\\d+)\\+ Warlock|(\\d+)th level").search(str(texts[k]))
				ok("%s %s %d: may have %s" % [w[0], w[1], lv, k], need == null or lv >= (need.get_string(1) + need.get_string(2)).to_int(), texts[k])
			LevelUp.undo(up, 0)
	# One made before this, short of its options, gets them with its next level.
	ch = Maker.make({"class": "Sorcerer", "level": 10})
	ch.features = ch.features.filter(func(f): return f.name != "Twinned Spell")
	LevelUp.apply(ch, 0, {"die": 4, "how": "avg", "text": ""})
	ok("a sorcerer short of an option gets it at the next level", "Twinned Spell" in _names(ch.features), _names(ch.features))
	# A Champion's second Fighting Style.
	for w in [["2014", 10], ["2024", 7]]:
		for st in ["Defense", "Great Weapon Fighting"]:
			var styled := func(lv): return Maker.make({"year": w[0], "class": "Fighter", "style": st, "level": lv}).features.filter(func(f): return f.source == "Fighting Style").map(func(f): return f.name)
			ok("%s fighter: one style before %d" % w, styled.call(w[1] - 1) == [st], styled.call(w[1] - 1))
			ok("%s fighter: another from %d" % w, styled.call(w[1]).size() == 2 and styled.call(w[1])[1] != st, styled.call(w[1]))
	# Free casts as many as the proficiency bonus grow with it.
	ch = Maker.make({"year": "2024", "class": "Fighter", "species": "Gnome", "lineage": "Forest Gnome", "level": 17})
	var beasts: Dictionary = ch.spells.filter(func(x): return x.name == "Speak with Animals")[0]
	for w in [[17, 6], [13, 5], [9, 4], [5, 3], [4, 2], [1, 2]]:
		while int(ch.classes[0].level) > int(w[0]):
			LevelUp.undo(ch, 0)
		ok("2024 forest gnome %d: Speak with Animals %d times" % w, int(beasts.uses.max) == int(w[1]), beasts.uses)
	# The level tables' numbers under 1, and the 2014 sorcerer's fourth option at 17.
	var t14: Dictionary = LevelUp.data("2014").classes
	ok("2014 druid: beasts to CR 1/4, 1/2 at 4, 1 at 8", [2, 3, 4, 7, 8, 20].map(func(l): return t14.Druid.levels[l].extra["Wild Shape (highest CR)"]) == ["1/4", "1/4", "1/2", "1/2", "1", "1"])
	ok("2014 cleric: Destroy Undead CR 1/2 at 5, 1 at 8", [5, 7, 8, 11].map(func(l): return t14.Cleric.levels[l].extra["Destroy Undead (CR)"]) == ["1/2", "1/2", "1", "2"])
	ok("2014 sorcerer: Metamagic 3 at 16, 4 at 17", [16, 17].map(func(l): return t14.Sorcerer.levels[l].extra["Metamagic options"]) == ["3", "4"])

	# --- the words: no ** marks, no words the PDF broke in two, tools with their apostrophe ---
	var raw := FileAccess.get_file_as_string("res://data/srd_classes.json") + FileAccess.get_file_as_string("res://data/srd_origins.json")
	ok("no ** in the rules' texts", not raw.contains("**"))
	var broken := RegEx.create_from_string("[a-z]- [a-z]+").search(raw)
	ok("no word broken in two", broken == null, broken.get_string() if broken != null else "")
	s = Rules.compute(Maker.make({"year": "2024", "class": "Sorcerer", "background": "Sage"}))
	ok("Calligrapher's Supplies, with its apostrophe", s.proficiencies.tools == ["Calligrapher's Supplies"], s.proficiencies.tools)
	s = Rules.compute(Maker.make({"year": "2024", "class": "Rogue"}))
	ok("Thieves' Tools, with its apostrophe", "Thieves' Tools" in s.proficiencies.tools, s.proficiencies.tools)

# --- every class to 20 and back to 1 ---
func _back_down() -> void:
	_nth = 0
	var n := 0
	for y in ["2014", "2024"]:
		for cn in Maker.classes(y):
			if not _mine():
				continue
			n += 1
			var one := Maker.make({"year": y, "class": cn, "id": "x"})
			var top := Maker.make({"year": y, "class": cn, "level": 20, "id": "x"})
			var ts := Rules.compute(top)
			ok("%s %s 20: its best ability at 20" % [y, cn], ts.abilities[Maker.by_use(Maker.classes(y)[cn])[0]].score >= 20, ts.abilities[Maker.by_use(Maker.classes(y)[cn])[0]].score)
			for r in Maker.class_uses(y, cn, 20):
				if r.has("max") and int(r.max) < 9999:
					var have: Array = top.resources.filter(func(x): return x.name == r.name)
					ok("%s %s 20: %s %d" % [y, cn, r.name, r.max], have.size() == 1 and int(have[0].max) == int(r.max), have)
			for i in 19:
				ok("%s %s: back from %d" % [y, cn, 20 - i], LevelUp.undo(top, 0))
			var a := Rules.compute(one)
			var b := Rules.compute(top)
			ok("%s %s: back at 1, the same numbers" % [y, cn], [a.hitPoints.max, a.armorClass.total, a.speeds, a.abilities.str.score, a.initiative.total] == [b.hitPoints.max, b.armorClass.total, b.speeds, b.abilities.str.score, b.initiative.total],
				[a.hitPoints.max, b.hitPoints.max, a.armorClass.total, b.armorClass.total, a.speeds, b.speeds])
			ok("%s %s: back at 1, the same uses and features" % [y, cn], _names(one.resources) == _names(top.resources) and one.resources.map(func(r): return [int(r.max), r.reset]) == top.resources.map(func(r): return [int(r.max), r.reset]) and _names(one.features) == _names(top.features),
				[one.resources.map(func(r): return [r.name, r.max, r.reset]), top.resources.map(func(r): return [r.name, r.max, r.reset])])
	ok("24 classes, over all the parts", _nth == 24 and n == _share(24), [_nth, n])
