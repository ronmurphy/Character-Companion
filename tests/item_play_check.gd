# Items in play (core/item_play.gd; the user's picks, 2026-12-13): magic items switched on, potions
# that last, by the 2014 and 2024 rules. Hand-made characters, one of each year; items added from
# the free rules as Add an item adds them. Checks the sheet's numbers, the rolls' advantage, the
# conditions, rests and the fight's end, and the Bonus list's rows. Run through tests/all.sh
# (item_play).
extends SceneTree

const Rules := preload("res://core/engine.gd")
const Play := preload("res://core/play.gd")
const SRD := preload("res://core/srd_items.gd")
const ItemRules := preload("res://core/item_rules.gd")
const ItemPlay := preload("res://core/item_play.gd")
const Bonus := preload("res://core/bonus.gd")
const ItemSpells := preload("res://core/item_spells.gd")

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

# A level 5 fighter (STR 14), proficient with martial weapons.
func hero(year: String) -> Dictionary:
	return {"id": "h" + year, "meta": {"rules": year}, "identity": {"name": "Tess"},
		"classes": [{"name": "Fighter", "level": 5, "hitDie": 10, "hitDiceUsed": 0}],
		"abilities": _abil([14, 14, 16, 10, 12, 8]), "hp": {"base": 44, "bonus": 0, "override": null},
		"modifiers": [{"type": "proficiency", "subType": "martial-weapons"}, {"type": "proficiency", "subType": "simple-weapons"}],
		"speeds": {"walk": 30}, "features": [], "resources": [], "spells": [], "items": [], "state": {"damage": 0}}

# A free-rules item as the Gear tab adds it, equipped unless said, and attuned (the others' attunement
# ended: three slots). Its id.
# Two items made in the same second are two (their ids shared 100,000 numbers: now and then a potion was another item).
func _ids() -> void:
	var ch := {"meta": {"rules": "2014"}, "items": []}
	var seen := {}
	for i in 1500:
		seen[Play.add_item(ch, {"name": "Torch"})] = true
	ok("1500 items made at once: 1500 ids", seen.size() == 1500, seen.size())

func add(ch: Dictionary, name: String, wear := true) -> String:
	var d: Dictionary = SRD.find(name, str(ch.meta.rules))
	ok("%s %s is in the free rules" % [ch.meta.rules, name], not d.is_empty(), name)
	if d.is_empty():
		d = {"name": name, "type": "Potion"}
	d["equipped"] = wear
	if d.get("charges") is int:
		d["charges"] = int(d.charges)
	var id := Play.add_item(ch, d)
	if d.get("requiresAttunement", false):
		for it in ch.items:  # three attunement slots: the newest item gets one
			if it.get("attuned", false):
				Play.set_attuned(ch, str(it.id), false)
		Play.set_attuned(ch, id, true)
	return id

func speed(c: Dictionary, k: String) -> int:
	for s in c.speeds:
		if s.type == k:
			return int(s.value)
	return 0

func row(ch: Dictionary, name: String) -> Dictionary:
	for e in Bonus.options(ch, Rules.compute(ch)):
		if str(e.name).begins_with(name):
			return e
	return {}

# Spells cast from items (core/item_spells.gd; the user's picks A and C, 2026-12-13): a wizard with a
# Wand of Fireballs and two scrolls; cast through the sheet as the turn strip does.
func item_spells(y: String) -> void:
	var ch := hero(y)
	ch.classes = [{"name": "Wizard", "level": 5, "hitDie": 6, "hitDiceUsed": 0, "spellcasting": {"ability": "int"}}]
	ch["spellSlots"] = {"standard": [{"level": 1, "max": 4, "used": 0}, {"level": 2, "max": 3, "used": 0}, {"level": 3, "max": 2, "used": 0}]}
	var wf := add(ch, "Wand of Fireballs", false)
	var wi: Dictionary = Play.item(ch, wf)
	var os := ItemSpells.options(ch).filter(func(o): return str(o.id) == wf)
	ok(y + " the wand casts Fireball, DC 15", os.size() == 1 and str(os[0].spell) == "Fireball" and int(os[0].dc) == 15, os)
	if os.is_empty():
		return
	var o: Dictionary = os[0]
	ok(y + " 7 charges", int(o.max) == 7 and int(o.left) == 7, [o.left, o.max])
	# 2014: as many charges as it has (7: a level 9 Fireball); 2024: no more than 3.
	ok(y + " 1 charge: level 3; 3 charges: level 5; at most %d" % (7 if y == "2014" else 3), ItemSpells.level_for(o, 1) == 3 and ItemSpells.level_for(o, 3) == 5 and ItemSpells.most(o) == (7 if y == "2014" else 3),
		[ItemSpells.level_for(o, 3), ItemSpells.most(o)])
	ok(y + " its line", ItemSpells.line(o) == "Wand of Fireballs · DEX DC 15 · 7 of 7 charges", ItemSpells.line(o))
	# The spell as the sheet sees it: the wand's DC, not the wizard's.
	var e := ItemSpells.spell_entry(ch, o, 2)
	ch.spells.append(e)
	var c := Rules.compute(ch)
	ok(y + " cast from the wand: DC 15 (the wizard's is 11)", int(c.spells[-1].computed.dc) == 15 and int(c.casting[0].dc) == 11, [c.spells[-1].computed.dc, c.casting[0].dc])
	ok(y + " Play.cast: level 4, 2 charges spent, no slot", Play.cast(ch, ch.spells.size() - 1) == 4 and int(wi.charges.used) == 2 and int(ch.spellSlots.standard[2].used) == 0, [wi.charges, ch.spellSlots])
	ch.spells.pop_back()
	# Through the sheet (no table: nothing to place or aim): rolled, charges spent, gone from the spells.
	var Sheet = load("res://ui/sheet.gd")
	var sh = Sheet.new()
	sh.setup(ch)
	root.add_child(sh)
	await process_frame
	o = ItemSpells.options(ch).filter(func(x): return str(x.id) == wf)[0]
	await sh.cast_from_item(o, 1)
	ok(y + " the sheet cast it: one more charge, not left among the spells", int(wi.charges.used) == 3 and not ch.spells.any(func(sp): return sp.get("item") is Dictionary), [wi.charges, ch.spells.size()])
	wi.charges["used"] = 7
	o = ItemSpells.options(ch).filter(func(x): return str(x.id) == wf)[0]
	ok(y + " no charges: says so", ItemSpells.why_not(ch, o) == "No charges left.", ItemSpells.why_not(ch, o))
	# A spell from an item that lasts is held while it does (its Damage on the concentration line).
	ch.spells.append(ItemSpells.spell_entry(ch, o, 1))
	ch.state["concentration"] = "Fireball"
	ItemSpells.clean(ch)
	ok(y + " held while concentrated on", ch.spells.any(func(sp): return sp.get("item") is Dictionary))
	ch.state["concentration"] = ""
	ItemSpells.clean(ch)
	ok(y + " let go after", not ch.spells.any(func(sp): return sp.get("item") is Dictionary))
	# Scrolls: the spell in the name, the DC by its level, used up.
	ch.items.append({"id": "sc1", "name": "Spell Scroll (Magic Missile)", "quantity": 1, "type": "Scroll"})
	ch.items.append({"id": "sc2", "name": "Spell Scroll (1st Level)", "quantity": 1, "type": "Scroll"})
	ch.items.append({"id": "sc3", "name": "Spell Scroll of Lightning Bolt", "quantity": 1, "type": "Scroll"})
	var sc := ItemSpells.options(ch).filter(func(x): return x.scroll)
	ok(y + " three scrolls", sc.size() == 3, sc.map(func(x): return x.spell))
	if sc.size() == 3:
		ok(y + " Magic Missile: DC 13, +5", str(sc[0].spell) == "Magic Missile" and int(sc[0].dc) == 13 and int(sc[0].atk) == 5)
		ok(y + " no spell named: says how", str(sc[1].spell) == "" and ItemSpells.why_not(ch, sc[1]).contains("Spell Scroll (Fireball)"))
		ok(y + " Lightning Bolt (3rd): DC 15, +7", str(sc[2].spell) == "Lightning Bolt" and int(sc[2].dc) == 15 and int(sc[2].atk) == 7, sc[2])
		await sh.cast_from_item(sc[0], 0)
		ok(y + " the scroll is used up", int(Play.item(ch, "sc1").quantity) == 0, Play.item(ch, "sc1"))
	# Once a dawn: used, then back after a long rest.
	var once := {"key": "x:Dimension Door", "id": wf, "item": "Cape", "spell": "Dimension Door", "sp": {"level": 4}, "cost": 0, "more": {"dawn": true}, "scroll": false, "left": 0, "max": 0}
	ItemSpells.spend(ch, {"id": wf, "key": "x:Dimension Door", "dawn": true})
	ok(y + " once a dawn: used", ItemSpells.why_not(ch, once).begins_with("Used"))
	Play.long_rest(ch)
	ok(y + " a long rest: back", ItemSpells.why_not(ch, once) == "")
	# A warlock's scroll of a level only their Mystic Arcanum reaches: no check (the user's ruling, 2026-12-29).
	ch["spellSlots"] = {"pact": {"max": 4, "used": 0, "level": 5}}
	var asks := func(cls: Array, spell: String) -> bool:
		ch["classes"] = cls
		var sp: Dictionary = load("res://core/srd_spells.gd").find(spell, y)
		return sh._scroll_check({"scroll": true, "spell": spell, "sp": sp})
	var lock := func(lv: int) -> Array: return [{"name": "Warlock", "level": lv}]
	ok(y + " warlock 17, a 9th-level warlock scroll: no check", not asks.call(lock.call(17), "Foresight"))
	ok(y + " …warlock 16: 8th without, 9th with", not asks.call(lock.call(16), "Glibness") and asks.call(lock.call(16), "Foresight"))
	ok(y + " …warlock 10: 5th without, 6th with", not asks.call(lock.call(10), "Hold Monster") and asks.call(lock.call(10), "Circle of Death"))
	ok(y + " …and a wizard's level beside it: a scroll no warlock can read still asks", asks.call([{"name": "Wizard", "level": 1}] + lock.call(17), "Wish") and not asks.call([{"name": "Wizard", "level": 1}] + lock.call(17), "Foresight"))
	sh.queue_free()
	await process_frame

# The table of item spells (core/item_spells.gd SPELLS): every spell in that year's free rules, and
# the rules that need code (per level, a plane, charges the entry hadn't got, only on you).
func spell_table(y: String) -> void:
	var SrdSpells = load("res://core/srd_spells.gd")
	var missing := []
	for fam in ItemSpells.SPELLS:
		for row in ItemSpells.entry(fam, y).get("spells", []):
			var sp: Dictionary = SrdSpells.find(str(row[0]), y)
			if (sp.is_empty() or str(sp.get("edition", "")) != y) and ItemSpells.power_of(str(row[0]), y).is_empty():  # (or a power of its own)
				missing.append("%s: %s" % [fam, row[0]])
	ok(y + " every item spell is in that year's free rules", missing.is_empty(), missing)
	ok(y + " Crystal Ball of Mind Reading is its own family", ItemSpells.family("Crystal Ball of Mind Reading") == "Crystal Ball of Mind Reading")
	var ch := hero(y)
	ch.classes = [{"name": "Cleric", "level": 7, "hitDie": 8, "hitDiceUsed": 0, "spellcasting": {"ability": "wis"}}]
	var sh_id := add(ch, "Staff of Healing", false)
	var cw: Array = ItemSpells.options(ch).filter(func(o): return str(o.id) == sh_id and str(o.spell) == "Cure Wounds")
	ok(y + " Staff of Healing: Cure Wounds, 1 to 4 charges, the charges are its level", cw.size() == 1 and ItemSpells.least(cw[0]) == 1 and ItemSpells.most(cw[0]) == 4 and ItemSpells.level_for(cw[0], 3) == 3,
		[ItemSpells.least(cw[0]), ItemSpells.most(cw[0])] if cw.size() else cw)
	var rid := add(ch, "Ring of Elemental Command", false)
	var no_plane := ItemSpells.options(ch).filter(func(o): return str(o.id) == rid).map(func(o): return str(o.spell))
	ok(y + " Elemental Command with no plane: only what every ring has", no_plane == (["Dominate Monster"] if y == "2014" else ["Elemental Compulsion"]), no_plane)
	ok(y + " its plane is the DM's pick", load("res://core/item_rules.gd").choices("Ring of Elemental Command") == ["Air", "Earth", "Fire", "Water"])
	Play.item(ch, rid)["name"] = "Ring of Elemental Command (Fire)"
	var fire := ItemSpells.options(ch).filter(func(o): return str(o.id) == rid).map(func(o): return str(o.spell))
	ok(y + " the Fire ring: its own spells only", fire.has("Fireball") and fire.has("Burning Hands") and not fire.has("Ice Storm") and not fire.has("Gust of Wind"), fire)
	var bl := add(ch, "Boots of Levitation", false)
	var lev: Array = ItemSpells.options(ch).filter(func(o): return str(o.id) == bl)
	ok(y + " Boots of Levitation: Levitate on you, at will", lev.size() == 1 and str(ItemSpells.spell_entry(ch, lev[0], 0).range.origin) == "Self" and ItemSpells.line(lev[0]).ends_with("at will"), lev)
	if y == "2014":
		var sc := add(ch, "Staff of Charming", false)
		var o: Array = ItemSpells.options(ch).filter(func(x): return str(x.id) == sc)
		ok("2014 Staff of Charming: its 10 charges put on it", o.size() == 3 and int(o[0].max) == 10 and Play.item(ch, sc).charges is Dictionary, o.map(func(x): return [x.spell, x.max]))

# Spells on you (data/in_app.json "buff", core/item_play.gd add_spell; the user, 2026-12-13): the
# numbers they change, by the character's year; ending with the caster's concentration.
func spell_buffs(y: String) -> void:
	var ch := hero(y)
	var c0 := Rules.compute(ch)
	var ac0 := int(c0.armorClass.total)
	var sp := func(name: String, more := {}) -> Dictionary:
		var r := {"name": name, "level": 1, "by": "Sela", "from": "dev-sela", "conc": "", "rounds": 0, "hours": 1.0}
		r.merge(more, true)
		return r
	ItemPlay.add_spell(ch, sp.call("Bless", {"conc": "Bless", "rounds": 10}))
	ok(y + " Bless on you: its d4", ItemPlay.bless(ch) == "Bless")
	ItemPlay.add_spell(ch, sp.call("Shield of Faith", {"conc": "Shield of Faith"}))
	ok(y + " Shield of Faith: +2 AC", int(Rules.compute(ch).armorClass.total) == ac0 + 2, Rules.compute(ch).armorClass)
	ItemPlay.add_spell(ch, sp.call("Longstrider"))
	ok(y + " Longstrider: walk 40", speed(Rules.compute(ch), "walk") == 40)
	ItemPlay.add_spell(ch, sp.call("Aid", {"hp": 10, "level": 3, "hours": 8.0}))
	ok(y + " Aid at level 3: 10 more hit points", int(Rules.compute(ch).hitPoints.max) == int(c0.hitPoints.max) + 10, [Rules.compute(ch).hitPoints.max, c0.hitPoints.max])
	ItemPlay.add_spell(ch, sp.call("Protection from Energy", {"pick": "Fire", "conc": "Protection from Energy"}))
	ok(y + " Protection from Energy (Fire): resistance to fire", "Fire" in Rules.compute(ch).defenses.resistances)
	# Sela's concentration moves on: hers end; this character's own (none here) stay.
	ok(y + " the caster's concentration ends: Bless goes, from her device only", ItemPlay.end_spell(ch, "Bless", "dev-other").is_empty() and ItemPlay.end_spell(ch, "Bless", "dev-sela") == ["Bless"] and ItemPlay.bless(ch) == "")
	# Barkskin by year: 2014 at least 16, 2024 at least 17 (AC 12 here: DEX 14, no armour).
	ItemPlay.end_spell(ch, "Shield of Faith", "dev-sela")
	ItemPlay.add_spell(ch, sp.call("Barkskin", {"conc": "Barkskin" if y == "2014" else ""}))
	ok(y + " Barkskin: AC %d" % (16 if y == "2014" else 17), int(Rules.compute(ch).armorClass.total) == (16 if y == "2014" else 17), Rules.compute(ch).armorClass)
	Play.long_rest(ch)
	ok(y + " a long rest ends them all", ItemPlay.records(ch).filter(func(r): return str(r.kind) == "spell").is_empty() and speed(Rules.compute(ch), "walk") == 30)
	# Mage Armor (no armour): 13 + DEX.
	ItemPlay.add_spell(ch, sp.call("Mage Armor", {"hours": 8.0}))
	ok(y + " Mage Armor: 13 + DEX (15)", int(Rules.compute(ch).armorClass.total) == 15, Rules.compute(ch).armorClass)
	# Stoneskin: 2014 halves only nonmagical blows; 2024 any.
	ItemPlay.add_spell(ch, sp.call("Stoneskin", {"conc": "Stoneskin"}))
	ok(y + " Stoneskin: a mundane club's 10 halved", int(Play.after_defenses(ch, 10, "bludgeoning", false)[0]) == 5)
	ok(y + " Stoneskin: a magic club's 10 %s" % ("not halved (2014: nonmagical only)" if y == "2014" else "halved too"), int(Play.after_defenses(ch, 10, "bludgeoning", true)[0]) == (10 if y == "2014" else 5))
	# Heroism: temporary hit points of the caster's modifier at your turn's start.
	ItemPlay.add_spell(ch, sp.call("Heroism", {"mod": 3, "conc": "Heroism", "rounds": 10}))
	ok(y + " Heroism: 3 temp HP a turn, immune to Frightened", ItemPlay.turn_temp(ch) == 3 and Play.immune_to(ch, "Frightened") != "", [ItemPlay.turn_temp(ch), Play.immune_to(ch, "Frightened")])
	# Your own concentration: what it held on you ends when it moves on.
	ItemPlay.add_spell(ch, {"name": "Haste", "level": 3, "from": "", "conc": "Haste", "rounds": 10})
	ok(y + " your own Haste on you", ItemPlay.haste(ch) == "Haste")
	ok(y + " your concentration moved to Bless: Haste ends", ItemPlay.conc_check(ch, "Bless") == ["Haste"] and ItemPlay.haste(ch) == "")
	# Cast through the sheet (Blur: on you only, nothing asked): on the Status card's list.
	ch.spells = [load("res://core/srd_spells.gd").find("Blur", y)]
	ch.spells[0]["prepared"] = true
	var sh = load("res://ui/sheet.gd").new()
	sh.setup(ch)
	root.add_child(sh)
	await process_frame
	var lines: Array = await sh._buff_cast(0, sh.s.spells[0], 2)
	ok(y + " Blur cast: on you, attacks against you at disadvantage", lines.size() == 1 and str(lines[0][0]).begins_with("On you:") and ItemPlay.against(ch) == ["Blur"], lines)
	sh.queue_free()
	await process_frame

# Find Steed (core/steed.gd; the user, 2026-12-13: "the paladin in the group uses that spell"):
# 2014 the form's stat block; 2024 the Otherworldly Steed by the spell's level; riding it gives you
# its speed.
func steed(y: String) -> void:
	var Steed = load("res://core/steed.gd")
	var ch := hero(y)
	ok(y + " Find Steed's forms", Steed.choices(ch).forms == (["warhorse", "pony", "camel", "elk", "mastiff"] if y == "2014" else ["warhorse", "riding-horse", "elk", "camel", "dire-wolf"]), Steed.choices(ch))
	var sd: Dictionary = Steed.make(ch, "warhorse", "Celestial", 2, 5)
	if y == "2014":
		ok("2014 a warhorse: AC 11, 19 HP, 60 ft, Hooves +6 2d6+4", int(sd.ac) == 11 and int(sd.hp_max) == 19 and int(sd.speed) == 60
			and sd.attacks.size() == 1 and str(sd.attacks[0].name) == "Hooves" and int(sd.attacks[0].hit) == 6 and str(sd.attacks[0].dice) == "2d6+4", sd)
	else:
		ok("2024 level 2: AC 12, 25 HP, 60 ft, no fly; Otherworldly Slam at your spell attack, 1d8+2 radiant", int(sd.ac) == 12 and int(sd.hp_max) == 25 and int(sd.speed) == 60 and int(sd.fly) == 0
			and str(sd.attacks[0].name) == "Otherworldly Slam" and int(sd.attacks[0].hit) == 5 and str(sd.attacks[0].dice) == "1d8+2" and str(sd.attacks[0].type) == "radiant", sd)
		var s4: Dictionary = Steed.make(ch, "dire-wolf", "Fiend", 4, 7)
		ok("2024 level 4, a fiend: fly 60, necrotic, 45 HP", int(s4.fly) == 60 and str(s4.attacks[0].type) == "necrotic" and int(s4.hp_max) == 45, s4)
	Steed.start(ch, sd, "st1")
	ok(y + " not ridden: walk 30", speed(Rules.compute(ch), "walk") == 30 and not Steed.riding(ch))
	Steed.ride(ch, true)
	ok(y + " ridden: its speed (60) is yours", speed(Rules.compute(ch), "walk") == 60 and Steed.riding(ch), Rules.compute(ch).speeds)
	Play.long_rest(ch)
	ok(y + " a long rest: off it, the steed still yours", not Steed.riding(ch) and str(Steed.of(ch).get("id", "")) == "st1" and speed(Rules.compute(ch), "walk") == 30)
	ok(y + " dismissed: gone", Steed.end(ch) == "st1" and Steed.of(ch).is_empty())

# The Gear tab's rows (core/item_look.gd; the user's idea, 2026-12-13): a picture for each item that
# has one near its name, what it is, and what it does in play.
func looks(y: String) -> void:
	var IL = load("res://core/item_look.gd")
	ok(y + " pictures: Flame Tongue Longsword, Potion of Healing (Superior), Studded Leather +1, a Vicious Shortbow",
		[IL.art({"name": "Flame Tongue Longsword"}), IL.art({"name": "Potion of Healing (Superior)"}), IL.art({"name": "Studded Leather, +1"}), IL.art({"name": "Vicious Shortbow"})]
		== ["longsword", "potion-of-healing", "studded-leather-armor", "shortbow"], [IL.art({"name": "Flame Tongue Longsword"}), IL.art({"name": "Studded Leather, +1"})])
	ok(y + " a ring with no picture of its own: a ring's", IL.art({"name": "Ring of Protection", "type": "Ring"}) == "ring-of-jumping")
	var ft: Dictionary = SRD.find("Flame Tongue (Longsword)" if y == "2014" else "Flame Tongue Longsword", y)
	var tg: Array = IL.tags(ft, y, 3)
	ok(y + " Flame Tongue's tags: lit with a bonus action, +2d6 fire when lit", "Bonus action: Light" in tg and tg.any(func(x): return str(x) == "+2d6 fire when lit"), tg)
	ok(y + " Wand of Fireballs: Casts Fireball", IL.tags(SRD.find("Wand of Fireballs", y), y)[0] == "Casts Fireball")
	var cp: Dictionary = SRD.find("Cloak of Protection", y)
	cp["own"] = true
	ok(y + " Cloak of Protection: +1 AC, +1 saves", IL.tags(cp, y) == ["+1 AC", "+1 saves"], IL.tags(cp, y))
	ok(y + " a longsword's line", IL.line(SRD.find("Longsword", y)) == "Martial Melee · 1d8 slashing", IL.line(SRD.find("Longsword", y)))

# The Gear tab's Grid view (the user's idea, 2026-12-13): a card for each item; its badge equips.
func gear_grid(y: String) -> void:
	var ch := hero(y)
	var lid := add(ch, "Longsword", true)
	add(ch, "Potion of Healing", false)
	ch["display"] = {"gearView": "grid"}
	ch.classes[0]["subclass"] = "Champion"
	ch.identity["species"] = "Kobold (2021 UA)"
	var sh = load("res://ui/sheet.gd").new()
	sh.setup(ch)
	sh.tab = "Gear"
	root.add_child(sh)
	sh.size = Vector2(412, 915)
	sh.rebuild()
	await process_frame
	# The header's line, short (the user's pick D): no subclass, no species brackets; a tap: all of it.
	var wl: Label = sh.find_child("WhoLine", true, false)
	ok(y + " header: the short line", wl != null and wl.text == "%s · Kobold · Fighter 5  ›" % y, wl.text if wl != null else null)
	sh._who_card()
	await process_frame
	var said: Array = sh.find_children("*", "Label", true, false).map(func(l): return str(l.text))
	ok(y + " header tapped: the subclass and species in full", said.any(func(x): return x.contains("Fighter 5: Champion") and x.contains("Kobold (2021 UA)")), said.filter(func(x): return x.contains("Fighter")))
	var badges: Array = sh.find_children("EquipBadge", "", true, false)
	ok(y + " Grid: a card for each item", badges.size() == 2, badges.size())
	ok(y + " Grid: List and Grid switch there", sh.find_child("GearView_list", true, false) != null)
	# A long tag (Boots of Speed's "Bonus action: Click the heels") on a 360-wide phone: both columns on screen.
	add(ch, "Boots of Speed", true)
	add(ch, "Sun Blade" if y == "2014" else "Flame Tongue Longsword", true)
	sh.size = Vector2(360, 800)
	sh.rebuild()
	for k in 4:
		await process_frame
	var right := 0.0
	for b in sh.find_children("EquipBadge", "", true, false):
		right = maxf(right, (b as Control).get_global_rect().end.x)
	ok(y + " Grid on a 360-wide phone: no card past the right edge", right > 0.0 and right <= 360.0, right)
	sh._toggle_equip(lid)
	ok(y + " Grid: unequipped from its badge's call", not Play.item(ch, lid).get("equipped", false))
	# Simple (the user, 2026-12-13: "yes let's add in Simple"): the plain rows, each with its equip
	# box, no pictures and no cards; the three-way switch whole on a 360-wide phone.
	ok(y + " Simple: in the switch", sh.find_child("GearView_simple", true, false) != null)
	ch.display["gearView"] = "simple"
	sh.rebuild()
	for k in 4:
		await process_frame
	var rows: Array = sh.find_children("*", "Control", true, false).filter(func(c): return c.has_meta("plain_row"))
	ok(y + " Simple: a plain row for each item", rows.size() == ch.items.size(), [rows.size(), ch.items.size()])
	ok(y + " Simple: each row with its equip box", rows.all(func(r): return r.find_child("EquipBox", true, false) != null))
	ok(y + " Simple: no cards", sh.find_children("EquipBadge", "", true, false).is_empty())
	var sw_end: float = (sh.find_child("GearView_simple", true, false) as Control).get_global_rect().end.x
	ok(y + " Simple: the switch whole on a 360-wide phone", sw_end > 0.0 and sw_end <= 360.0, sw_end)
	ch.display["gearView"] = "list"
	sh.rebuild()
	for k in 4:
		await process_frame
	sw_end = (sh.find_child("GearView_simple", true, false) as Control).get_global_rect().end.x
	var box_end := 0.0
	for b in sh.find_children("EquipBox", "", true, false):
		box_end = maxf(box_end, (b as Control).get_global_rect().end.x)
	ok(y + " List: no plain rows", not sh.find_children("*", "Control", true, false).any(func(c): return c.has_meta("plain_row")))
	# (A long tag, the 2014 Sun Blade's "Bonus action: Bring out the blade", ends in "…".)
	ok(y + " List on a 360-wide phone: the switch and every row's equip box on the screen", sw_end > 0.0 and sw_end <= 360.0 and box_end > 0.0 and box_end <= 360.0, [sw_end, box_end])
	ch.display["gearView"] = "nonsense"
	sh.rebuild()
	await process_frame
	ok(y + " an unknown view: the List", not sh.find_children("*", "Control", true, false).any(func(c): return c.has_meta("plain_row")) and sh.find_children("EquipBadge", "", true, false).is_empty() and sh.find_child("EquipBox", true, false) != null)
	sh.queue_free()
	await process_frame

# Antigravity's review (2026-12-13): the findings fixed, so they stay fixed.
func review_fixes(y: String) -> void:
	var ch := hero(y)
	var mx := int(Rules.compute(ch).hitPoints.max)
	ItemPlay.add_spell(ch, {"name": "Aid", "level": 2, "hp": 5, "from": "dev-x", "hours": 8.0})
	ch.state["damage"] = mx + 1  # 4 hit points left of mx + 5
	var cur := int(Rules.compute(ch).hitPoints.current)
	ItemPlay.end_spell(ch, "Aid", "dev-x")  # (Aid isn't concentration: End does it)
	ItemPlay.end(ch, str(ItemPlay.records(ch).filter(func(r): return str(r.name) == "Aid")[0].key) if ItemPlay.records(ch).any(func(r): return str(r.name) == "Aid") else "")
	ok(y + " Aid ends: the hit points you had stay (4), the most comes down", int(Rules.compute(ch).hitPoints.current) == cur and int(Rules.compute(ch).hitPoints.max) == mx, [cur, Rules.compute(ch).hitPoints])
	# A minute's record from fight A: gone once fight B is on.
	ch.state["damage"] = 0
	ItemPlay.add_spell(ch, {"name": "Bless", "level": 1, "from": "dev-x", "conc": "Bless", "rounds": 10, "fight": "A", "round": 1})
	ok(y + " Bless from fight A: gone when fight B is on", ItemPlay.prune(ch, "B", 1) == ["Bless"])
	# A switch on an item put away: off.
	var bs := add(ch, "Boots of Speed")
	ItemPlay.set_switch(ch, Play.item(ch, bs), true)
	Play.set_equipped(ch, bs, false)
	ok(y + " Boots of Speed put in the pack: their speed goes at once, and the switch with the next prune", speed(Rules.compute(ch), "walk") == 30 and ItemPlay.prune(ch, "", -1).has("Boots of Speed"))
	# A Luck Blade's Wish: once a dawn and a charge.
	var lb := {"id": "lb1", "name": "Luck Blade (Longsword)", "quantity": 1, "requiresAttunement": true, "attuned": true, "charges": {"max": 2, "used": 0}}
	ch.items.append(lb)
	var w: Array = ItemSpells.options(ch).filter(func(o): return str(o.id) == "lb1")
	if w.size():
		var e := ItemSpells.spell_entry(ch, w[0], 1)
		ok(y + " Luck Blade: Wish spends its charge", ItemSpells.spend(ch, e.item) and int(lb.charges.used) == 1, lb.charges)
		ok(y + " Luck Blade: not twice a dawn", not ItemSpells.can(ch, e.item) and not ItemSpells.spend(ch, e.item), lb.charges)
	else:
		ok(y + " Luck Blade in the item spells", false, ItemSpells.options(ch))

func _init() -> void:
	load("res://tests/roll_tap.gd").on(self)  # the roll box's Roll, pressed
	_ids()
	for y in ["2014", "2024"]:
		var ch := hero(y)
		var c := Rules.compute(ch)
		var walk0 := speed(c, "walk")
		ok(y + " walks 30", walk0 == 30, walk0)

		# Flame Tongue: its fire is "if it's ablaze" until it's lit, then sent with the damage.
		var ft := add(ch, "Flame Tongue (Longsword)" if y == "2014" else "Flame Tongue Longsword")
		var atk: Dictionary = Rules.compute(ch).attacks.filter(func(a): return str(a.name).begins_with("Flame Tongue"))[0]
		ok(y + " Flame Tongue out: its fire is an if", str(atk.riders[0].get("if", "")).contains("ablaze"), atk.riders)
		var br := row(ch, "Flame Tongue")
		ok(y + " Bonus list: Light the Flame Tongue", br.get("btns", []) == ["Light"] and br.kind == "item_on" and br.on == true, br)
		ItemPlay.set_switch(ch, Play.item(ch, ft), true)
		atk = Rules.compute(ch).attacks.filter(func(a): return str(a.name).begins_with("Flame Tongue"))[0]
		ok(y + " Flame Tongue lit: its fire counts", not atk.riders[0].has("if") and ItemRules.rider_now(atk.riders[0], false, "").go == "yes", atk.riders)
		ok(y + " Bonus list: Put out", row(ch, "Flame Tongue").get("btns", []) == ["Put out"], row(ch, "Flame Tongue"))
		ItemPlay.set_switch(ch, Play.item(ch, ft), false)
		ok(y + " put out: off", not ItemPlay.is_on(ch, ft))

		# A Sun Blade: only a hilt until the blade is out.
		var sb := add(ch, "Sun Blade")
		var sba: Array = Rules.compute(ch).attacks.filter(func(a): return str(a.name) == "Sun Blade")
		ok(y + " Sun Blade, no blade out: its attack says so", sba.size() == 1 and sba[0].has("off"), sba)
		ItemPlay.set_switch(ch, Play.item(ch, sb), true)
		sba = Rules.compute(ch).attacks.filter(func(a): return str(a.name) == "Sun Blade")
		ok(y + " the blade out: it attacks", sba.size() == 1 and not sba[0].has("off"), sba)
		ItemPlay.set_switch(ch, Play.item(ch, sb), false)

		# Boots of Speed: walking speed doubled while on; opportunity attacks with disadvantage.
		var bs := add(ch, "Boots of Speed")
		ItemPlay.set_switch(ch, Play.item(ch, bs), true)
		ok(y + " Boots of Speed: walk 60", speed(Rules.compute(ch), "walk") == 60, speed(Rules.compute(ch), "walk"))
		ok(y + " Boots of Speed: opportunity attacks at disadvantage", ItemPlay.opp_dis(ch) == "Boots of Speed")
		ok(y + " Status lists it", ItemPlay.switches(ch).any(func(w): return str(w.id) == bs and w.on))

		# Not worn: not listed; not attuned: not listed.
		Play.set_equipped(ch, bs, false)
		ok(y + " boots in the pack: not a switch", not ItemPlay.switches(ch).any(func(w): return str(w.id) == bs))
		Play.set_equipped(ch, bs, true)

		# A short rest ends the switches.
		Play.short_rest(ch)
		ok(y + " a short rest: the boots are off, walk 30", not ItemPlay.is_on(ch, bs) and speed(Rules.compute(ch), "walk") == 30)

		# Wings of Flying: an action (2024 a Magic action), so not the Bonus list; fly 60.
		var wg := add(ch, "Wings of Flying")
		ok(y + " wings: not in the Bonus list", row(ch, "Wings of Flying").is_empty())
		ItemPlay.set_switch(ch, Play.item(ch, wg), true)
		ok(y + " wings: fly 60", speed(Rules.compute(ch), "fly") == 60, Rules.compute(ch).speeds)
		Play.long_rest(ch)
		ok(y + " a long rest: no wings", speed(Rules.compute(ch), "fly") == 0)

		# Ring of Invisibility: Invisible while on; becoming visible is a bonus action (both years);
		# 2014's ends when you attack, 2024's doesn't.
		var ri := add(ch, "Ring of Invisibility")
		ItemPlay.set_switch(ch, Play.item(ch, ri), true)
		ok(y + " ring: Invisible", "Invisible" in Play.conditions(ch), Play.conditions(ch))
		ok(y + " ring: Become visible is a bonus action", row(ch, "Ring of Invisibility").get("btns", []) == ["Become visible"], row(ch, "Ring of Invisibility"))
		var broke := ItemPlay.broken_by(ch, "attack")
		if y == "2014":
			ok("2014 ring: attacking ends it", broke == ["Ring of Invisibility"] and not ("Invisible" in Play.conditions(ch)), [broke, Play.conditions(ch)])
		else:
			ok("2024 ring: attacking doesn't end it", broke.is_empty() and "Invisible" in Play.conditions(ch), [broke, Play.conditions(ch)])
			ItemPlay.set_switch(ch, Play.item(ch, ri), false)
			ok("2024 ring off: visible", not ("Invisible" in Play.conditions(ch)))

		# Gem of Seeing: one charge for truesight 120; none left, nothing.
		var gm := add(ch, "Gem of Seeing", false)
		var gi: Dictionary = Play.item(ch, gm)
		ok(y + " gem: charges 3", gi.get("charges") is Dictionary and int(gi.charges.max) == 3, gi.get("charges"))
		ItemPlay.set_switch(ch, gi, true)
		var ts: Array = Rules.compute(ch).senses.filter(func(x): return x.name == "Truesight")
		ok(y + " gem (carried, attuned): truesight 120, a charge spent", ts.size() == 1 and int(ts[0].value) == 120 and int(gi.charges.used) == 1, [ts, gi.charges])
		ItemPlay.set_switch(ch, gi, false)
		gi.charges["used"] = 3
		ok(y + " gem: no charges left", ItemPlay.set_switch(ch, gi, true).begins_with("No charges") and not ItemPlay.is_on(ch, gm))

		# Robe of Scintillating Colors: attacks against you at disadvantage (the DM's card).
		var rb := add(ch, "Robe of Scintillating Colors")
		ItemPlay.set_switch(ch, Play.item(ch, rb), true)
		ok(y + " robe: disadvantage against you", ItemRules.against_you(ch, false, [], "Tess").dis.has("Tess's Robe of Scintillating Colors"), ItemRules.against_you(ch, false, [], "Tess"))
		ok(y + " robe: until the end of your next turn (1 round)", ItemPlay.prune(ch, "f1", 0).is_empty())
		Play.long_rest(ch)

		# Potions that last.
		ch.state["damage"] = 0
		var gs := add(ch, "Potion of Hill Giant Strength" if y == "2014" else "Potion of Giant Strength", false)
		var r: Dictionary = ItemPlay.drink(ch, Play.item(ch, gs))
		ok(y + " Giant Strength: STR 21", int(Rules.compute(ch).abilities.str.score) == 21, Rules.compute(ch).abilities.str)
		ok(y + " in play with its time", ItemPlay.time_line(ch, r.rec).begins_with("1 hour · since "), ItemPlay.time_line(ch, r.rec))
		if y == "2024":
			ok("2024 Giant Strength with no giant named: says so", ItemPlay.text_of(ch, r.rec).contains("doesn't say which giant"), ItemPlay.text_of(ch, r.rec))
			var fire := {"name": "Potion of Giant Strength (Fire)", "id": "x"}
			ok("2024 Giant Strength (Fire): 25", ItemPlay.giant_score(fire.name) == 25)
		Play.short_rest(ch)
		ok(y + " a short rest (an hour) ends it", int(Rules.compute(ch).abilities.str.score) == 14)

		var pr := {"name": "Potion of Resistance (Fire)", "id": "pr", "type": "Potion", "quantity": 1}
		ItemPlay.drink(ch, pr)
		ok(y + " Resistance (Fire): resistance to fire", "Fire" in Rules.compute(ch).defenses.resistances, Rules.compute(ch).defenses.resistances)
		var pr2 := {"name": "Potion of Resistance", "id": "pr2", "type": "Potion", "quantity": 1}
		ItemPlay.drink(ch, pr2, "Cold")
		ok(y + " Resistance, the DM's pick (Cold): beside the fire's (Duet's list, 2026-12-27, #25)", "Cold" in Rules.compute(ch).defenses.resistances and "Fire" in Rules.compute(ch).defenses.resistances, Rules.compute(ch).defenses.resistances)
		Play.long_rest(ch)

		var ac0 := int(Rules.compute(ch).armorClass.total)
		var sp := add(ch, "Potion of Speed", false)
		ItemPlay.drink(ch, Play.item(ch, sp), "", "fight1", 2)
		var c2 := Rules.compute(ch)
		ok(y + " Speed: +2 AC, walk 60", int(c2.armorClass.total) == ac0 + 2 and speed(c2, "walk") == 60, [c2.armorClass.total, speed(c2, "walk")])
		ok(y + " Speed: advantage on DEX saves", Play.d20_effects(ch, "save", "dex").adv.has("Potion of Speed"), Play.d20_effects(ch, "save", "dex"))
		ok(y + " Speed: Haste's extra action", ItemPlay.haste(ch) == "Potion of Speed")
		ok(y + " Speed: 8 rounds left in round 4", ItemPlay.time_line(ch, ItemPlay.records(ch)[0], "fight1", 4) == "8 rounds left", ItemPlay.time_line(ch, ItemPlay.records(ch)[0], "fight1", 4))
		var end: Dictionary = Play.end_of_fight(ch, "fight1")
		ok(y + " the fight's end ends it", "Potion of Speed" in end.ended and ItemPlay.haste(ch) == "", end.ended)
		Play.undo_end_of_fight(ch, end.undo)
		ok(y + " Keep them: back on", ItemPlay.haste(ch) == "Potion of Speed")
		ok(y + " 10 rounds in, before your turn: still on", ItemPlay.prune(ch, "fight1", 12).is_empty() and ItemPlay.haste(ch) == "Potion of Speed")
		ItemPlay.my_turn = "fight1/12/me"
		ok(y + " …your turn: gone", ItemPlay.prune(ch, "fight1", 12) == ["Potion of Speed"] and ItemPlay.haste(ch) == "")
		ItemPlay.my_turn = ""

		var he := add(ch, "Potion of Heroism", false)
		r = ItemPlay.drink(ch, Play.item(ch, he))
		ok(y + " Heroism: 10 temp HP to give, Bless on", int(r.temp) == 10 and ItemPlay.bless(ch) == "Potion of Heroism")
		Play.long_rest(ch)

		var gr := add(ch, "Potion of Growth", false)
		r = ItemPlay.drink(ch, Play.item(ch, gr))
		ok(y + " Growth: advantage on Strength checks and saves", Play.d20_effects(ch, "check", "str").adv.has("Potion of Growth") and Play.d20_effects(ch, "save", "str").adv.has("Potion of Growth"))
		ok(y + " Growth: +1d4 with weapons", ItemPlay.weapon_dice(ch) == [{"name": "Potion of Growth", "dice": "1d4"}], ItemPlay.weapon_dice(ch))
		if y == "2014":
			ok("2014 Growth: 1d4 hours, rolled", float(r.hours) >= 1.0 and float(r.hours) <= 4.0 and ItemPlay.text_of(ch, r.rec).begins_with("Enlarged for "), [r.hours, ItemPlay.text_of(ch, r.rec)])
		else:
			ok("2024 Growth: 10 minutes", ItemPlay.text_of(ch, r.rec).begins_with("Enlarged for 10 minutes"), ItemPlay.text_of(ch, r.rec))
		Play.long_rest(ch)

		var iv := add(ch, "Potion of Invisibility", false)
		ItemPlay.drink(ch, Play.item(ch, iv))
		ok(y + " Invisibility: Invisible", "Invisible" in Play.conditions(ch))
		ok(y + " casting ends it", ItemPlay.broken_by(ch, "cast") == ["Potion of Invisibility"] and not ("Invisible" in Play.conditions(ch)))

		# The Bonus list: a potion that lasts is the bonus action in 2024, the Action in 2014.
		var pot := row(ch, "Potion of Invisibility")
		ok(y + " Bonus list: the potion, Drink", pot.get("btns", []) == ["Drink"] and pot.get("lasting", false), pot)
		ok(y + " its turn: %s" % ("the Action" if y == "2014" else "a bonus action"), str(pot.get("turn", "")) == ("action" if y == "2014" else "bonus"), pot.get("turn"))
		var dm := add(ch, "Potion of Diminution", false)
		ItemPlay.drink(ch, Play.item(ch, dm))
		ok(y + " Diminution: disadvantage on Strength saves", Play.d20_effects(ch, "save", "str").dis.has("Potion of Diminution"))
		ok(y + " the Diminution line says 1d4 hours", row(ch, "Potion of Diminution").get("line", "").contains("1d4 hours"), row(ch, "Potion of Diminution").get("line"))
		Play.long_rest(ch)
		ok(y + " a long rest: nothing in play", ItemPlay.records(ch).is_empty())

	# Every switch and potion has its text in both years (a 2024 item, the Cloak of Invisibility, in its own).
	for y in ["2014", "2024"]:
		for k in ItemPlay.SWITCHES:
			if k in ["Cloak of Invisibility"] and y == "2014":
				continue
			var e := ItemPlay.switch_entry(k, y)
			ok("%s %s: text and turns" % [y, k], str(e.get("text", "")) != "" and str(e.get("on", "")) in ["bonus", "action", "free"] and str(e.get("off", "")) in ["bonus", "action", "free"], e)
		for k in ItemPlay.POTIONS:
			if k in ["Potion of Invulnerability", "Elixir of Health", "Potion of Vitality"] and y == "2014":
				continue
			ok("%s %s: text" % [y, k], str(ItemPlay.potion_entry(k, y).get("text", "")) != "")

	for y in ["2014", "2024"]:
		await item_spells(y)
		spell_table(y)
		await spell_buffs(y)
		steed(y)
		looks(y)
		await gear_grid(y)
		review_fixes(y)
		await second_read(y)
		await buff_looks(y)

	print("item_play: ", "all passed" if fails == 0 else "%d failed" % fails)
	quit(1 if fails else 0)

# Antigravity's second read (2026-12-13): the Gear tab's words and a switch put away on the Gear tab.
func second_read(y: String) -> void:
	var IL = load("res://core/item_look.gd")
	ok(y + " plain gear: no \"<null>\" for a rarity it hasn't got", not IL.line({"name": "Backpack", "type": "Gear", "rarity": null}).contains("null"), IL.line({"name": "Backpack", "type": "Gear", "rarity": null}))
	var fire: Array = IL.tags({"name": "Ring of Elemental Command (Fire)", "requiresAttunement": true}, y)
	ok(y + " Ring of Elemental Command (Fire): its own plane's spells, not Air's", fire.size() and str(fire[0]).begins_with("Casts") and not str(fire).contains("Chain Lightning") and int(str(fire[0]).get_slice("+", 1)) < 6, fire)
	ok(y + " a save advantage against poison only says so", IL._mod_tag({"type": "advantage", "subType": "saving-throws", "restriction": "against poison"}) == "Advantage on saves vs poison",
		IL._mod_tag({"type": "advantage", "subType": "saving-throws", "restriction": "against poison"}))
	var ha: Array = IL.tags({"name": "Holy Avenger", "requiresAttunement": true}, y)
	ok(y + " Holy Avenger: vs fiend or undead", ha.any(func(x): return str(x).contains("vs fiend or undead")), ha)
	var ob: Array = IL.tags({"name": "Oathbow", "requiresAttunement": true}, y)
	ok(y + " Oathbow: only vs your sworn enemy", ob.any(func(x): return str(x).contains("sworn enemy")), ob)
	var dt: Array = IL.tags({"name": "Dwarven Thrower", "requiresAttunement": true}, y)
	ok(y + " Dwarven Thrower: when thrown, 2d8 vs a giant", dt.any(func(x): return str(x).contains("when thrown") and str(x).contains("2d8")), dt)
	ok(y + " two items of one name, other kinds: each its own kind's picture", [IL.art({"name": "Odd Thing", "type": "Wand"}), IL.art({"name": "Odd Thing", "type": "Ring"})] == ["wand", "ring-of-jumping"],
		[IL.art({"name": "Odd Thing", "type": "Wand"}), IL.art({"name": "Odd Thing", "type": "Ring"})])
	# The user's test (2026-12-13): a Flame Tongue added, not attuned: the Bonus list says why.
	var c2 := hero(y)
	var ftn := "Flame Tongue (Longsword)" if y == "2014" else "Flame Tongue Longsword"
	var d2: Dictionary = SRD.find(ftn, y)
	d2["equipped"] = true
	var fid := Play.add_item(c2, d2)
	var wait := Bonus.options(c2, Rules.compute(c2)).filter(func(x): return str(x.get("kind", "")) == "item_ready")
	ok(y + " a Flame Tongue not attuned: the Bonus list says to attune it", wait.size() == 1 and str(wait[0].line).contains("attune") and str(wait[0].item) == fid, wait)
	Play.set_attuned(c2, fid, true)
	ok(y + " attuned: its switch instead", Bonus.options(c2, Rules.compute(c2)).any(func(x): return str(x.get("kind", "")) == "item_on") and not Bonus.options(c2, Rules.compute(c2)).any(func(x): return str(x.get("kind", "")) == "item_ready"))
	# A Ring of Invisibility on, then taken off on the Gear tab: visible at once.
	var ch := hero(y)
	var ri := add(ch, "Ring of Invisibility")
	ItemPlay.set_switch(ch, Play.item(ch, ri), true)
	ok(y + " the ring on: Invisible", str(ch.state.get("conditions", [])).contains("Invisible"), ch.state.get("conditions"))
	var sh = load("res://ui/sheet.gd").new()
	sh.setup(ch)
	sh.tab = "Gear"
	root.add_child(sh)
	sh.size = Vector2(412, 915)
	sh.rebuild()
	await process_frame
	sh._toggle_equip(ri)
	ok(y + " the ring taken off on the Gear tab: visible again at once", not str(ch.state.get("conditions", [])).contains("Invisible") and ItemPlay.records(ch).is_empty(), [ch.state.get("conditions"), ItemPlay.records(ch)])
	# Damage dealt away from a table: 2024's Potion of Invisibility ends (2014's doesn't); a steed's doesn't end yours.
	ItemPlay.drink(ch, {"id": "pi1", "name": "Potion of Invisibility", "quantity": 2, "type": "Potion"})
	sh._send_attack("Your steed's Hooves", 15, false, 7, "bludgeoning", false, {"steed": true})
	ok(y + " your steed's damage: your invisibility stays", ItemPlay.records(ch).size() == 1, ItemPlay.records(ch))
	sh._send_attack("Longsword", 15, false, 7, "slashing", false)
	ok(y + " damage you deal off a table: " + ("invisible no more" if y == "2024" else "still invisible (2014)"), ItemPlay.records(ch).is_empty() == (y == "2024"), ItemPlay.records(ch))
	sh.queue_free()
	await process_frame

# A stand-in for the table (core/table_net.gd): its tokens, and the lines the sheet sends.
class FakeNet:
	var role := "guest"
	var put: Array = []
	var toks: Array = []
	func table_tokens() -> Array:
		return toks
	func device_id() -> String:
		return "dev-me"
	func my_id() -> String:
		return device_id()
	func log_put(e: Dictionary) -> void:
		put.append(e)

# A spell on friends shows on the map (the user, 2026-12-13, Jenna's Shield of Faith: "i thought that
# shield of faith was supposed to have a shield shader"): its look on each target's token, as an
# "fx" line every screen plays; every spell in data/in_app.json "buff" has one.
func buff_looks(y: String) -> void:
	const SpellFx := preload("res://ui/fx/spell_fx.gd")
	var ch := hero(y)
	var sh = load("res://ui/sheet.gd").new()
	sh.setup(ch)
	root.add_child(sh)
	await process_frame
	var net := FakeNet.new()
	net.toks = [{"id": "t-me", "owner": "dev-me", "c": 3, "r": 4}, {"id": "t-eri", "owner": "dev-eri", "c": 5, "r": 4}]
	sh._buff_fx(net, "Shield of Faith", [{"kind": "me", "name": "You", "tk": {}}, {"kind": "player", "id": "dev-eri", "tk": net.toks[1]},
		{"kind": "other", "name": "Someone else", "tk": {}}])
	ok(y + " Shield of Faith on you and Eri: a ring of runes on both tokens, none for someone off the map",
		net.put.size() == 2 and net.put.all(func(e): return e.k == "fx" and e.fx == "divine_sigil") and net.put.map(func(e): return e.tid) == ["t-me", "t-eri"], net.put)
	var seen: Array = SpellFx.token_effects(net.put[1], net.toks, "dev-other") if net.put.size() > 1 else []
	ok(y + " the map plays it on Eri's token (5, 4)", seen.size() == 1 and seen[0].fx == "divine_sigil" and seen[0].sq == Vector2(5, 4) and seen[0].tk.get("id") == "t-eri", seen)
	net.put = []
	sh._buff_fx(net, "Mage Armor", [{"kind": "me", "name": "You"}])
	ok(y + " Mage Armor on you alone: on your own token", net.put.size() == 1 and net.put[0].fx == "force_pulse" and net.put[0].tid == "t-me", net.put)
	net.put = []
	net.role = ""
	sh._buff_fx(net, "Bless", [{"kind": "me", "name": "You"}])
	ok(y + " not at a table: no line", net.put.is_empty(), net.put)
	var none := []
	for n in ["Bless", "Shield of Faith", "Mage Armor", "Barkskin", "Longstrider", "Haste", "Aid", "Heroism", "Fly", "Spider Climb", "Darkvision", "Blur",
			"Protection from Energy", "Stoneskin", "Pass without Trace", "Invisibility", "Greater Invisibility", "Enlarge/Reduce", "See Invisibility",
			"Death Ward", "Freedom of Movement", "Protection from Evil and Good"]:
		if load("res://core/in_app.gd").buff_of(n, y).is_empty():
			continue
		if SpellFx.shader(SpellFx.pick(n, "")) == null:
			none.append(n)
	ok(y + " every spell on friends has a look", none.is_empty(), none)
	# Pass without Trace is range Self (the SRD), yet for everyone within 30 feet: who's it for asks
	# (Antigravity's review, 2026-12-13: it only ever went on the caster).
	var pwt := {"name": "Pass without Trace", "computed": {"range": {"origin": "Self", "feet": 0}}}
	var bless := {"name": "Bless", "computed": {"range": {"origin": "Ranged", "feet": 30}}}
	var InApp = load("res://core/in_app.gd")
	ok(y + " Pass without Trace reaches 30 feet, Bless its range", sh.buff_reach(InApp.buff_of("Pass without Trace", y), pwt) == 30 and sh.buff_reach(InApp.buff_of("Bless", y), bless) == 30,
		[sh.buff_reach(InApp.buff_of("Pass without Trace", y), pwt), sh.buff_reach(InApp.buff_of("Bless", y), bless)])
	sh.queue_free()
	await process_frame
