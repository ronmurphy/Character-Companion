# "Add a spell" (core/spell_list.gd, ui/spell_add.gd; the user, 2026-12-13): the class lists in
# the data, each class's kind and room, the choices, adding (free and copied), the note's counts,
# a Refresh keeping them, Remove, and the Spells tab's note, empty slot levels and the list sheet.
# godot --headless --path app -s res://tests/spell_add_check.gd
extends SceneTree

const Rules := preload("res://core/engine.gd")
const SpellList := preload("res://core/spell_list.gd")
const SrdSpells := preload("res://core/srd_spells.gd")
const Refresh := preload("res://core/refresh.gd")

var fails := 0

func ok(what: String, cond: bool, got = null) -> void:
	if cond:
		print("PASS ", what)
	else:
		fails += 1
		print("FAIL ", what, "  got: ", got)

func _abil(s: Array) -> Dictionary:
	var out := {}
	for i in 6:
		out[Rules.ABILS[i]] = {"base": s[i], "bonus": 0, "override": null}
	return out

# A caster of class `cls` at level `lv` (scores STR..CHA 8 14 14 16 16 16: every casting modifier +3).
func caster(year: String, cls: String, lv: int, slots: Array = []) -> Dictionary:
	var std := []
	for j in slots.size():
		std.append({"level": j + 1, "max": slots[j], "used": 0})
	return {"id": "c" + year + cls, "meta": {"rules": year}, "identity": {"name": "Ria"},
		"classes": [{"name": cls, "level": lv, "hitDie": 8, "hitDiceUsed": 0, "spellcasting": {"ability": SpellList.ABILITY[cls], "pact": cls == "Warlock"}}],
		"abilities": _abil([8, 14, 14, 16, 16, 16]), "hp": {"base": 30, "bonus": 0, "override": null}, "modifiers": [],
		"speeds": {"walk": 30}, "features": [], "resources": [], "spells": [], "items": [], "state": {"damage": 0},
		"spellSlots": {"pact": null, "standard": std}, "currency": {"cp": 0, "sp": 0, "ep": 0, "gp": 200, "pp": 0}}

func _init() -> void:
	# The data: every spell is on some class list; the lists are the classes' own.
	for y in ["2014", "2024"]:
		var book: Dictionary = SrdSpells.data().get(y, {})
		ok(y + " every spell has its classes", book.values().all(func(e): return (e.get("classes", []) as Array).size() > 0), book.size())
	ok("2014 Fireball: sorcerer and wizard", SrdSpells.data()["2014"]["fireball"].classes == ["Sorcerer", "Wizard"], SrdSpells.data()["2014"]["fireball"].classes)
	ok("2014 Acid Arrow: wizard only (not the Circle of the Land's)", SrdSpells.data()["2014"]["acid arrow"].classes == ["Wizard"], SrdSpells.data()["2014"]["acid arrow"].classes)
	ok("2024 Bless: cleric and paladin", SrdSpells.data()["2024"]["bless"].classes == ["Cleric", "Paladin"], SrdSpells.data()["2024"]["bless"].classes)

	# The kinds and the room.
	var wiz := caster("2014", "Wizard", 5, [4, 3, 2])
	var w := SpellList.caster(wiz, "Wizard", Rules.compute(wiz))
	ok("2014 Wizard 5: a book, up to level 3, 4 cantrips, 14 book spells", w.kind == "book" and w.max_level == 3 and w.cantrips == [0, 4] and w.spells == [0, 14], w)
	var cle := caster("2014", "Cleric", 3, [4, 2])
	var c := SpellList.caster(cle, "Cleric", Rules.compute(cle))
	ok("2014 Cleric 3: prepares level + WIS (6), up to level 2, 3 cantrips", c.kind == "prepares" and c.max_level == 2 and c.spells == [0, 6] and c.cantrips == [0, 3], c)
	var brd := caster("2014", "Bard", 4, [4, 3])
	ok("2014 Bard 4: knows 7", SpellList.caster(brd, "Bard").kind == "knows" and SpellList.caster(brd, "Bard").spells == [0, 7], SpellList.caster(brd, "Bard"))
	var wl := caster("2014", "Warlock", 4)
	var wc := SpellList.caster(wl, "Warlock")
	ok("2014 Warlock 4: knows 5, pact slots at level 2", wc.kind == "knows" and wc.max_level == 2 and wc.spells == [0, 5] and wc.cantrips == [0, 3], wc)
	ok("2014 Paladin 1: no spells yet", SpellList.caster(caster("2014", "Paladin", 1), "Paladin").is_empty())
	var pal := caster("2014", "Paladin", 2, [2])
	var pc := SpellList.caster(pal, "Paladin", Rules.compute(pal))
	ok("2014 Paladin 2: prepares half level + CHA (4), level 1, no cantrips", pc.kind == "prepares" and pc.max_level == 1 and pc.spells == [0, 4] and pc.cantrips == [0, 0], pc)
	var b24 := caster("2024", "Bard", 4, [4, 3])
	ok("2024 Bard 4: prepares from the table (7)", SpellList.caster(b24, "Bard").kind == "prepares" and SpellList.caster(b24, "Bard").spells == [0, 7], SpellList.caster(b24, "Bard"))
	ok("2024 Paladin 1: level 1 spells already", SpellList.caster(caster("2024", "Paladin", 1, [2]), "Paladin").max_level == 1)

	# The choices: the class's own list, up to its level.
	var lv3: Array = SpellList.choices(wiz, "Wizard", 3).map(func(r): return r.name)
	ok("Wizard level 3 list: Fireball, no Cure Wounds or level 4", "Fireball" in lv3 and not ("Cure Wounds" in lv3) and SpellList.choices(wiz, "Wizard", 4).is_empty(), lv3.size())
	ok("Paladin: no cantrips offered", SpellList.choices(pal, "Paladin", 0).is_empty())
	ok("search: \"fire\" finds Fireball and Fire Bolt", SpellList.choices(wiz, "Wizard", -1, "fire").map(func(r): return r.name).has("Fire Bolt"))

	# Adding: free, with the class's ability and the free rules' text and tags; prepared when there's room.
	var r := SpellList.add(wiz, "Wizard", "Fireball", "free", Rules.compute(wiz))
	var fb: Dictionary = wiz.spells[r.index]
	ok("Fireball added: Wizard's, INT, its text, marked as added here", r.ok and fb.source == "Wizard" and fb.ability == "int" and str(fb.description).contains("explosion") and fb.added.how == "free", fb.get("added"))
	ok("a wizard's new spell is prepared while there's room", fb.prepared == true)
	ok("the same spell twice: no", SpellList.add(wiz, "Wizard", "Fireball").error == "have")
	ok("Fireball now shows as in the book", SpellList.choices(wiz, "Wizard", 3).filter(func(x): return x.name == "Fireball")[0].have)
	var cp := SpellList.add(wiz, "Wizard", "Fly", "copied", Rules.compute(wiz))
	ok("copied Fly: 150 gp off the coins", cp.ok and int(wiz.currency.gp) == 50, wiz.currency)
	ok("copying Haste with 50 gp: not enough gold, nothing added", SpellList.add(wiz, "Wizard", "Haste", "copied").error == "gold" and not SpellList.have(wiz, "Wizard").has("haste"))
	ok("a copied spell isn't one of the free picks", SpellList.caster(wiz, "Wizard").spells == [1, 14], SpellList.caster(wiz, "Wizard").spells)
	SpellList.add(cle, "Cleric", "Bless")
	ok("a cleric's new spell is prepared", cle.spells[0].prepared and SpellList.caster(cle, "Cleric", Rules.compute(cle)).spells == [1, 6])
	var ad := SpellList.add(wl, "Warlock", "Hex")
	ok("Hex for the warlock: a known spell, cast with a slot", ad.ok and wl.spells[0].prepared and wl.spells[0].usesSlot, wl.spells)

	var wl11 := caster("2014", "Warlock", 11)
	ok("Warlock 11: Mystic Arcanum level 6 offered, not 7", SpellList.choices(wl11, "Warlock", 6).size() > 0 and SpellList.choices(wl11, "Warlock", 7).is_empty())
	var arc := SpellList.add(wl11, "Warlock", "Circle of Death")
	ok("an Arcanum spell: once a long rest, no slot, not one of the known", arc.ok and wl11.spells[0].uses.max == 1 and not wl11.spells[0].usesSlot and SpellList.caster(wl11, "Warlock").spells[0] == 0, wl11.spells[0].get("uses"))
	var bd10 := caster("2014", "Bard", 10, [4, 3, 3, 3, 2])
	var sec: Array = SpellList.choices(bd10, "Bard", 3, "fireball", true)
	ok("Bard 10 (2014): Magical Secrets offers Fireball, marked as another class's", sec.size() == 1 and sec[0].secret, sec.map(func(x): return x.name))
	ok("Bard 10: without the Secrets chip, only the bard list", SpellList.choices(bd10, "Bard", 3, "fireball").is_empty())
	ok("Bard 4: no Magical Secrets yet", SpellList.choices(brd, "Bard", 2, "", true).all(func(x): return not x.secret))
	var b24s := caster("2024", "Bard", 10, [4, 3, 3, 3, 2])
	var s24: Array = SpellList.choices(b24s, "Bard", 3, "", true).filter(func(x): return x.secret).map(func(x): return x.name)
	ok("Bard 10 (2024): Cleric, Druid and Wizard lists (Fireball), not the Sorcerer-only ones", "Fireball" in s24 and "Spirit Guardians" in s24, s24.size())
	ok("1 mile, not 5280 ft.", Rules.range_text(SrdSpells.find("Clairvoyance", "2014").range, false) == "1 mile", Rules.range_text(SrdSpells.find("Clairvoyance", "2014").range, false))

	# The note's counts.
	var op := SpellList.open(cle, Rules.compute(cle))
	ok("Cleric 3 with Bless: 5 more to prepare and 3 cantrips", op.size() == 1 and SpellList.open_text(op[0]) == "5 more spells to prepare and 3 cantrips", op)
	ok("a wizard's note: spells for the book", SpellList.open_text(SpellList.open(wiz, Rules.compute(wiz))[0]).begins_with("13 spells for your book"), SpellList.open(wiz, Rules.compute(wiz)))

	# A Refresh from D&D Beyond keeps what was added here, once.
	var old := wiz.duplicate(true)
	var new := wiz.duplicate(true)
	new.spells = []
	SpellList.carry(old, new)
	ok("Refresh: the spells added here come along", new.spells.size() == 2, new.spells.size())
	var again := wiz.duplicate(true)
	SpellList.carry(old, again)
	ok("Refresh: one D&D Beyond has too isn't doubled", again.spells.size() == 2, again.spells.size())

	# Remove.
	ok("Fireball can be removed", SpellList.removable(wiz, 0))
	wiz.spells[0]["alwaysPrepared"] = true
	ok("a subclass's always-prepared spell can't", not SpellList.removable(wiz, 0))
	wiz.spells[0]["alwaysPrepared"] = false
	SpellList.remove(wiz, 0)
	ok("removed", not SpellList.have(wiz, "Wizard").has("fireball"))

	await spells_tab()
	print("spell_add: ", "all passed" if fails == 0 else "%d failed" % fails)
	quit(1 if fails else 0)

# The Spells tab: the note, a level with slots but no spells, the button and the list sheet.
func spells_tab() -> void:
	var ch := caster("2014", "Wizard", 5, [4, 3, 2])
	SpellList.add(ch, "Wizard", "Magic Missile")
	var sh = load("res://ui/sheet.gd").new()
	sh.setup(ch)
	sh.tab = "Spells"
	root.add_child(sh)
	sh.size = Vector2(412, 915)
	sh.rebuild()
	await process_frame
	var said: Array = sh.find_children("*", "Label", true, false).map(func(l): return str(l.text))
	ok("Spells tab: the note says what's left to pick", said.has("13 spells for your book and 4 cantrips"), said.filter(func(x): return x.contains("book")))
	ok("Spells tab: level 3's slots show with no spells in it", said.has("Level 3") and said.has("No level 3 spells prepared."), said.filter(func(x): return x.begins_with("Level") or x.begins_with("No level")))
	ok("Spells tab: Add a spell", said.has("Add a spell"))
	sh.SpellAdd.open(sh, "Wizard")
	await process_frame
	said = sh.find_children("*", "Label", true, false).map(func(l): return str(l.text))
	ok("the list: its title and the free picks", said.has("Add a Wizard spell") and said.any(func(x): return x.contains("13 free picks left (Wizard 5)")), said.filter(func(x): return x.contains("Wizard")))
	ok("the list opens at the newest level: Fireball, Add", said.has("Fireball") and said.has("Add"), said.size())
	var a = null
	for n in sh.overlay.get_children():
		for m in n.get_children():
			if m.has_meta("spell_add"):
				a = m.get_meta("spell_add")
		if n.has_meta("spell_add"):
			a = n.get_meta("spell_add")
	ok("the list sheet is up", a != null)
	if a != null:
		var tall: float = a.list_sc.custom_minimum_size.y
		sh._kb_fake = 915 * 0.4
		a._fit(a.list_sc.get_parent())
		ok("the phone's keyboard up: the list gets shorter", a.list_sc.custom_minimum_size.y < tall - 100, [tall, a.list_sc.custom_minimum_size.y])
		sh._kb_fake = -1.0
		a._add("Fireball", 3)
		ok("Add: Fireball is in the book, and saved in the character", SpellList.have(ch, "Wizard").has("fireball"))
		a._undo("Fireball")
		ok("Undo: it's gone again", not SpellList.have(ch, "Wizard").has("fireball"))
	sh.queue_free()
