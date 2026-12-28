# What the free rules' items do in play (core/item_rules.gd; the user, 2026-12-12: "wire up all of
# the new items in to the gameplay ... by the 2014 and 2024 rules"). Hand-made characters, one of
# each year; each item added from the free rules as Add an item adds it, then worn (and attuned).
# Checks the sheet's numbers, the rolls' advantage and disadvantage, the hits taken, death saves
# and Hit Dice. Run through tests/all.sh (item_rules).
extends SceneTree

const Rules := preload("res://core/engine.gd")
const Play := preload("res://core/play.gd")
const SRD := preload("res://core/srd_items.gd")
const ItemRules := preload("res://core/item_rules.gd")
const Loot := preload("res://core/loot.gd")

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

# A level 5 fighter (STR 14, DEX 14, CON 19), trained with light and medium armour and shields, not heavy.
func hero(year: String) -> Dictionary:
	return {"id": "h" + year, "meta": {"rules": year}, "identity": {"name": "Tess"},
		"classes": [{"name": "Fighter", "level": 5, "hitDie": 10, "hitDiceUsed": 0}],
		"abilities": _abil([14, 14, 19, 10, 12, 8]), "hp": {"base": 44, "bonus": 0, "override": null},
		"modifiers": [{"type": "proficiency", "subType": "light-armor"}, {"type": "proficiency", "subType": "medium-armor"},
			{"type": "proficiency", "subType": "shields"}, {"type": "proficiency", "subType": "simple-weapons"},
			{"type": "proficiency", "subType": "martial-weapons"}, {"type": "proficiency", "subType": "stealth"}],
		"speeds": {"walk": 30}, "features": [], "resources": [], "spells": [], "items": [], "state": {"damage": 0}}

# Add a free-rules item as the Gear tab does, worn and (if it needs it) attuned. Its id.
func wear(ch: Dictionary, name: String, attune := true) -> String:
	var d: Dictionary = SRD.find(name, str(ch.meta.rules))
	ok("%s %s is in the free rules" % [ch.meta.rules, name], not d.is_empty(), name)
	d["equipped"] = true
	var id := Play.add_item(ch, d)
	if attune and U_truthy(d.get("requiresAttunement")):
		Play.set_attuned(ch, id, true)
	return id

func U_truthy(v) -> bool:
	return v == true or (v is String and v != "" and v != "false")

func skill(c: Dictionary, id: String) -> Dictionary:
	for s in c.skills:
		if s.id == id:
			return s
	return {}

func speed(c: Dictionary, k: String) -> int:
	for s in c.speeds:
		if s.type == k:
			return int(s.value)
	return 0

func sense(c: Dictionary, n: String) -> int:
	for s in c.senses:
		if s.name == n:
			return int(s.value)
	return 0

# The DM's pick (the user, 2026-12-13: "that's DMs choice"): what each item asks, the name it gets,
# and that the sheet then counts it.
func dm_picks() -> void:
	ok("Ring of Resistance: the 10 types", ItemRules.choices("Ring of Resistance") == ItemRules.PICK_TYPES)
	ok("Ring of Resistance (Fire): nothing to pick", ItemRules.choices("Ring of Resistance (Fire)").is_empty())
	ok("Armor of Resistance (Chain Mail): the 10 types", ItemRules.choices("Armor of Resistance (Chain Mail)") == ItemRules.PICK_TYPES)
	ok("Armor of Vulnerability (Plate Armor): bludgeoning, piercing or slashing", ItemRules.choices("Armor of Vulnerability (Plate Armor)") == ["Bludgeoning", "Piercing", "Slashing"])
	ok("Red Dragon Scale Mail: its dragon says", ItemRules.choices("Red Dragon Scale Mail").is_empty())
	ok("2024 Potion of Giant Strength: which giant", ItemRules.choices("Potion of Giant Strength") == ItemRules.GIANT_PICKS)
	ok("Potion of Hill Giant Strength: nothing", ItemRules.choices("Potion of Hill Giant Strength").is_empty())
	ok("Mantle of Spell Resistance: nothing", ItemRules.choices("Mantle of Spell Resistance").is_empty())
	var nm := ItemRules.with_pick("Armor of Resistance (Chain Mail)", "Lightning")
	ok("the pick in the name", nm == "Armor of Resistance (Chain Mail) (Lightning)" and ItemRules.picked({"name": nm}) == "Lightning" and ItemRules.family(nm) == "Armor of Resistance", [nm, ItemRules.family(nm)])
	var ch := hero("2024")
	var d: Dictionary = SRD.find("Armor of Resistance (Chain Mail)", "2024")
	d["name"] = nm
	d["equipped"] = true
	var id := Play.add_item(ch, d)
	Play.set_attuned(ch, id, true)
	ok("worn: resistance to lightning", "Lightning" in Rules.compute(ch).defenses.resistances, Rules.compute(ch).defenses.resistances)

func _initialize() -> void:
	for y in ["2014", "2024"]:
		worn_items(y)
		armour(y)
		rolls(y)
		periapts(y)
		hit_dice(y)
		weapon_riders(y)
	loot_drops()
	data_fixes()
	dm_picks()
	await process_frame
	dm_hits()
	print("item_rules: %s" % ("all passed" if fails == 0 else "%d FAILED" % fails))
	quit(1 if fails else 0)

func worn_items(y: String) -> void:
	var ch := hero(y)
	var base: Dictionary = Rules.compute(ch)
	ok(y + " plain: no stealth advantage", not skill(base, "stealth").advantage)
	wear(ch, "Cloak of Elvenkind")
	wear(ch, "Goggles of Night")
	wear(ch, "Stone of Good Luck (Luckstone)")
	wear(ch, "Ring of Swimming")
	wear(ch, "Brooch of Shielding")
	ok(y + " three attuned: a fourth can't be", not Play.set_attuned(ch, wear(ch, "Slippers of Spider Climbing", false), true))
	var sl := hero(y)
	wear(sl, "Slippers of Spider Climbing")
	var rst := hero(y)
	wear(rst, "Ring of Spell Turning")
	var adv: String = str(Rules.compute(rst).defenses.advantages)
	ok(y + " Ring of Spell Turning: advantage on saves against spells%s" % (" that target only you" if y == "2014" else ""), adv.contains("Ring of Spell Turning")
		and adv.contains("targets only you") == (y == "2014"), adv)
	var c: Dictionary = Rules.compute(ch)
	var st := skill(c, "stealth")
	ok(y + " Cloak of Elvenkind: advantage on Stealth, from the cloak", st.advantage and "Cloak of Elvenkind" in st.advFrom, st)
	ok(y + " Luckstone: +1 to skills", int(st.total) == int(skill(base, "stealth").total) + 1, [st.total, skill(base, "stealth").total])
	ok(y + " Luckstone: +1 to saves", int(c.saves.wis.total) == int(base.saves.wis.total) + 1)
	ok(y + " Luckstone: +1 to initiative (a DEX check)", int(c.initiative.total) == int(base.initiative.total) + 1, c.initiative)
	ok(y + " Goggles of Night: darkvision 60", sense(c, "Darkvision") == 60, c.senses)
	ch.modifiers.append({"type": "sense", "subType": "darkvision", "value": 60})  # a dwarf's own
	ok(y + " Goggles of Night with darkvision: 120", sense(Rules.compute(ch), "Darkvision") == 120, Rules.compute(ch).senses)
	ok(y + " Ring of Swimming: swim 40", speed(c, "swim") == 40)
	ok(y + " Slippers of Spider Climbing: climb = walk 30", speed(Rules.compute(sl), "climb") == 30)
	ok(y + " Brooch of Shielding: resistance to force", "Force" in c.defenses.resistances, c.defenses)
	ok(y + " a hit of force is halved", int(Play.after_defenses(ch, 10, "force")[0]) == 5)
	# Not attuned: nothing (the cloak needs attunement).
	for it in ch.items:
		if it.name == "Cloak of Elvenkind":
			it.attuned = false
	ok(y + " the cloak unattuned: no advantage", not skill(Rules.compute(ch), "stealth").advantage)
	# Gloves of Swimming and Climbing: 2024 climb and swim = speed; 2014 only a note (no extra cost).
	var g := hero(y)
	wear(g, "Gloves of Swimming and Climbing")
	var gc: Dictionary = Rules.compute(g)
	ok(y + " Gloves of Swimming and Climbing: " + ("climb/swim 30" if y == "2024" else "no speeds (2014)"),
		(speed(gc, "climb") == 30 and speed(gc, "swim") == 30) if y == "2024" else (speed(gc, "climb") == 0), gc.speeds)
	# Boots of Striding and Springing: walk at least 30, even slowed.
	var b := hero(y)
	b.speeds.walk = 25
	wear(b, "Boots of Striding and Springing")
	ok(y + " Boots of Striding: walk 25 → 30", speed(Rules.compute(b), "walk") == 30)
	# Belt of Dwarvenkind: CON 19 + 2 stops at 20; darkvision; poison resistance; the save reminder.
	var d := hero(y)
	wear(d, "Belt of Dwarvenkind")
	var dc: Dictionary = Rules.compute(d)
	ok(y + " Belt of Dwarvenkind: CON 19 +2 stops at 20", int(dc.abilities.con.score) == 20, dc.abilities.con)
	ok(y + " Belt of Dwarvenkind: darkvision and poison resistance", sense(dc, "Darkvision") == 60 and "Poison" in dc.defenses.resistances)
	ok(y + " Belt of Dwarvenkind: a save reminder", dc.defenses.advantages.any(func(a): return str(a).begins_with("Advantage on Saving Throws " + ("against poison" if y == "2014" else "to avoid or end Poisoned"))), dc.defenses.advantages)
	# Bracers of Archery: proficient, +2 damage with a longbow; Bracers of Defense: +2 AC, not with a shield.
	var a := hero(y)
	wear(a, "Bracers of Archery")
	wear(a, "Longbow")
	var ac: Dictionary = Rules.compute(a)
	var bow: Dictionary = ac.attacks.filter(func(x): return x.name == "Longbow")[0]
	ok(y + " Bracers of Archery: longbow damage 1d8+4 (DEX 2 + 2)", str(bow.damage).begins_with("1d8+4"), bow.damage)
	var bd := hero(y)
	wear(bd, "Bracers of Defense")
	ok(y + " Bracers of Defense: AC 10 + 2 DEX + 2 = 14", int(Rules.compute(bd).armorClass.total) == 14, Rules.compute(bd).armorClass)
	wear(bd, "Shield")
	ok(y + " Bracers of Defense with a shield: 12 + 2 (shield), no +2", int(Rules.compute(bd).armorClass.total) == 14, Rules.compute(bd).armorClass)
	# Ring of Warmth: 2014 resistance to cold; 2024 cold damage cut by 2d8.
	var w := hero(y)
	wear(w, "Ring of Warmth")
	var r: Array = Play.after_defenses(w, 30, "cold")
	if y == "2014":
		ok("2014 Ring of Warmth: cold halved", int(r[0]) == 15, r)
	else:
		ok("2024 Ring of Warmth: cold cut by 2d8 (14 to 28)", int(r[0]) >= 14 and int(r[0]) <= 28 and str(r[1]).contains("2d8"), r)
	# Ring of Resistance: the type from its name, or picked.
	var rr := hero(y)
	var rid := wear(rr, "Ring of Resistance")
	ok(y + " Ring of Resistance, nothing picked: no resistance yet", Rules.compute(rr).defenses.resistances.is_empty())
	Play.item(rr, rid)["pick"] = "Fire"
	ok(y + " Ring of Resistance (Fire): fire halved", int(Play.after_defenses(rr, 12, "fire")[0]) == 6)
	# D&D Beyond's items keep D&D Beyond's own modifiers: nothing added.
	var ddb := hero(y)
	ddb.items.append({"id": "1", "name": "Cloak of Elvenkind", "equipped": true, "attuned": true, "requiresAttunement": true, "modifiers": []})
	ok(y + " a D&D Beyond cloak gets nothing from the app's rules", not skill(Rules.compute(ddb), "stealth").advantage)

func armour(y: String) -> void:
	# Plate: Stealth disadvantage; STR 14 < 15: 10 ft slower; not trained with heavy: disadvantage, no casting.
	var ch := hero(y)
	wear(ch, "Plate Armor")
	var c: Dictionary = Rules.compute(ch)
	ok(y + " plate: Stealth disadvantage from the plate", skill(c, "stealth").disadvantage and "Plate Armor" in skill(c, "stealth").disFrom, skill(c, "stealth"))
	ok(y + " plate with STR 14: walk 20", speed(c, "walk") == 20, c.speeds)
	ok(y + " plate untrained: named in Defenses", str(c.defenses.get("untrained", "")) == "Plate Armor")
	var fx: Dictionary = Play.d20_effects(ch, "attack")
	ok(y + " plate untrained: attacks at disadvantage", fx.dis.has("Plate Armor (not trained)"), fx)
	ok(y + " plate untrained: a WIS save is plain", Play.d20_effects(ch, "save", "wis").dis.is_empty())
	ok(y + " plate untrained: an Athletics check at disadvantage", skill(c, "athletics").disFrom.has("Plate Armor (not trained)"))
	ch.modifiers.append({"type": "proficiency", "subType": "heavy-armor"})
	ok(y + " trained with heavy armour: no disadvantage", Play.d20_effects(ch, "attack").dis.is_empty())
	ch.abilities.str.base = 15
	ok(y + " STR 15: full speed", speed(Rules.compute(ch), "walk") == 30)
	# Boots of Striding: not slowed by heavy armour.
	var bs := hero(y)
	bs.modifiers.append({"type": "proficiency", "subType": "heavy-armor"})
	wear(bs, "Plate Armor")
	wear(bs, "Boots of Striding and Springing")
	ok(y + " plate + Boots of Striding: walk 30", speed(Rules.compute(bs), "walk") == 30)
	# Mithral: no Stealth disadvantage, no STR need.
	var m := hero(y)
	m.modifiers.append({"type": "proficiency", "subType": "heavy-armor"})
	wear(m, "Mithral Armor (Plate)")
	var mc: Dictionary = Rules.compute(m)
	ok(y + " mithral plate: no Stealth disadvantage, walk 30", not skill(mc, "stealth").disadvantage and speed(mc, "walk") == 30, [skill(mc, "stealth").disFrom, mc.speeds])
	# Elven chain: worn as if trained.
	var e := hero(y)
	e.modifiers = e.modifiers.filter(func(x): return x.subType != "medium-armor")
	wear(e, "Elven Chain" if y == "2014" else "Elven Chain Shirt")
	ok(y + " elven chain untrained: still fine", str(Rules.compute(e).defenses.get("untrained", "")) == "")
	# A shield untrained: 2024 no AC from it; 2014 its AC stays (and the disadvantage).
	var s := hero(y)
	s.modifiers = s.modifiers.filter(func(x): return x.subType != "shields")
	wear(s, "Shield")
	ok(y + " shield untrained: AC %s" % ("12 (no shield)" if y == "2024" else "14"), int(Rules.compute(s).armorClass.total) == (12 if y == "2024" else 14), Rules.compute(s).armorClass)
	# A character with no proficiencies on the sheet at all (an import without them): no guessing.
	var n := hero(y)
	n.modifiers = []
	wear(n, "Plate Armor")
	ok(y + " no proficiencies listed: no untrained disadvantage", Play.d20_effects(n, "attack").dis.is_empty())

func rolls(y: String) -> void:
	var ch := hero(y)
	wear(ch, "Rod of Alertness")
	var c: Dictionary = Rules.compute(ch)
	ok(y + " Rod of Alertness: advantage on initiative, from the rod", c.initiative.advantage and "Rod of Alertness" in c.initiative.advFrom, c.initiative)
	var r: Dictionary = Play.roll_d20(ch, "init", "dex", "", {"adv": c.initiative.advFrom})
	ok(y + " the initiative roll takes two d20s", r.mode == "adv" and r.dice.size() == 2, r)
	wear(ch, "Cloak of Elvenkind")
	var sk := skill(Rules.compute(ch), "stealth")
	r = Play.roll_d20(ch, "check", "dex", "", {"adv": sk.advFrom, "dis": sk.disFrom})
	ok(y + " the Stealth roll takes two d20s (the cloak)", r.mode == "adv" and str(r.why).contains("Cloak of Elvenkind"), r)

# A Hit Die's healing (Duet's SRD night list, 2026-12-21, #2): 2024 at least 1 a die (SRD 5.2:
# "minimum of 1 Hit Point"), 2014 at least 0 (SRD 5.1 names none). CON 6 (−2). Real dice ("I
# rolled": a total) the same, and the Periapt of Wound Closure doubles them too.
func hit_dice(y: String) -> void:
	var ch := hero(y)
	ch.abilities = _abil([14, 14, 6, 10, 12, 8])
	var one := 1 if y == "2024" else 0
	ok(y + " a Hit Die's 1, CON -2: %d HP" % one, Play.hit_die_hp(ch, 1) == one, Play.hit_die_hp(ch, 1))
	ok(y + " a Hit Die's 5, CON -2: 3 HP", Play.hit_die_hp(ch, 5) == 3, Play.hit_die_hp(ch, 5))
	ok(y + " real dice, 2 dice for 3, CON -2: %d HP" % (2 * one), Play.hit_dice_hp(ch, 3, 2) == 2 * one, Play.hit_dice_hp(ch, 3, 2))
	wear(ch, "Periapt of Wound Closure")
	ok(y + " real dice with the Periapt: one die's 6, CON -2, doubled = 8", Play.hit_dice_hp(ch, 6, 1) == 8, Play.hit_dice_hp(ch, 6, 1))

func periapts(y: String) -> void:
	var ch := hero(y)
	wear(ch, "Periapt of Wound Closure")
	ok(y + " Periapt of Wound Closure: a Hit Die (6) + CON 4, doubled = 20", Play.hit_die_hp(ch, 6) == 20, Play.hit_die_hp(ch, 6))
	ch.state.damage = 999
	var d: Dictionary = Play.death_save(ch, 4)
	if y == "2014":
		ok("2014 Periapt of Wound Closure: stable at once", d.state == "stable", d)
	else:
		ok("2024 Periapt of Wound Closure: a 4 counts as a 10 (a success)", int(d.success) == 1 and int(d.fail) == 0, d)
	var h := hero(y)
	var id := wear(h, "Periapt of Health")
	var it: Dictionary = Play.item(h, id)
	if y == "2014":
		ok("2014 Periapt of Health: no charges, nothing to use", it.get("charges") == null and SRD.use_of(it).is_empty())
	else:
		ok("2024 Periapt of Health: 1 charge that heals 2d4+2", it.charges is Dictionary and int(it.charges.max) == 1 and SRD.use_of(it).get("roll", "") == "2d4+2")
		h.state.damage = 20
		var u: Dictionary = Play.use_item(h, id, 1, true)
		ok("2024 Periapt of Health: used, healed 4 to 10", u.ok and int(Rules.compute(h).hitPoints.current) >= 44 - 20 + 4, u)
	# Proof against Poison: immune to poison damage and to the Poisoned condition (it doesn't take hold).
	var pp := hero(y)
	wear(pp, "Periapt of Proof against Poison")
	Play.set_condition(pp, "Poisoned", true)
	Play.set_condition(pp, "Prone", true)
	ok(y + " Periapt of Proof against Poison: Poisoned doesn't take hold, Prone does", not Play.has_condition(pp, "Poisoned") and Play.has_condition(pp, "Prone")
		and Play.immune_to(pp, "Poisoned") == "Periapt of Proof against Poison", Play.conditions(pp))
	ok(y + " Periapt of Proof against Poison: no poison damage", int(Play.after_defenses(pp, 9, "poison")[0]) == 0, Play.after_defenses(pp, 9, "poison"))

# The DM's hits as this device takes them (core/table_net.gd take_hit, through Play.after_defenses):
# 2024's Ring of Warmth cuts cold by 2d8; 2014's Armor of Invulnerability halves what isn't magic,
# any type; a hit stops a Cloak of Displacement until the next turn.
func dm_hits() -> void:
	var net = load("res://core/table_net.gd").get_net(self)
	var w := hero("2024")
	wear(w, "Ring of Warmth")
	net.ch = w
	var hp := func(c): return int(Rules.compute(c).hitPoints.current)
	var h0: int = hp.call(w)
	net.take_hit({"id": "w1", "from": "Ice mephit", "dmg": 20, "type": "cold"})
	ok("2024 Ring of Warmth: a DM's 20 cold, 2d8 less", h0 - hp.call(w) >= 4 and h0 - hp.call(w) <= 18 and str(net.log_entry("w1").get("note", "")).contains("Ring of Warmth"),
		[h0 - hp.call(w), net.log_entry("w1")])
	var v := hero("2014")
	wear(v, "Armor of Invulnerability")
	wear(v, "Cloak of Displacement")
	net.ch = v
	h0 = hp.call(v)
	net.take_hit({"id": "v1", "from": "Fire beetle", "dmg": 10, "type": "fire"})
	ok("2014 Armor of Invulnerability: 10 fire, not magic → 5", h0 - hp.call(v) == 5, [h0 - hp.call(v), net.log_entry("v1")])
	ok("a hit: the Cloak of Displacement stops until the next turn", v.state.get("displacedOff", false) == true)
	h0 = hp.call(v)
	net.take_hit({"id": "v2", "from": "Balor", "dmg": 10, "type": "slashing", "magic": true})
	ok("2014 Armor of Invulnerability: 10 magic slashing → 10", h0 - hp.call(v) == 10, h0 - hp.call(v))
	var v24 := hero("2024")
	wear(v24, "Armor of Invulnerability")
	ok("2024 Armor of Invulnerability: slashing halved, fire not", int(Play.after_defenses(v24, 10, "slashing", true)[0]) == 5 and int(Play.after_defenses(v24, 10, "fire")[0]) == 10)
	net.ch = {}

# Every loot drop is in the free rules for both years (or says why not).
func attack(c: Dictionary, name: String) -> Dictionary:
	for a in c.attacks:
		if str(a.name) == name:
			return a
	return {}

# Weapons that deal more on a hit (ItemRules.RIDERS; rolled by ui/sheet.gd _rider_roll, checked in
# tests/rider_check.gd): each by that year's name and text, on the right creatures only.
func weapon_riders(y: String) -> void:
	var ch := hero(y)
	var names := {"ha": "Holy Avenger (Longsword)", "ft": "Flame Tongue (Longsword)" if y == "2014" else "Flame Tongue Longsword",
		"sb": "Sun Blade", "vi": "Vicious Weapon (Rapier)" if y == "2014" else "Vicious Rapier",
		"ls": "Sword of Life Stealing (Longsword)" if y == "2014" else "Longsword of Life Stealing", "dt": "Dwarven Thrower"}
	wear(ch, names.ha)
	wear(ch, names.ft, false)
	wear(ch, names.sb)
	var c: Dictionary = Rules.compute(ch)
	var ha: Array = attack(c, names.ha).get("riders", [])
	ok("%s Holy Avenger: 2d10 radiant on fiends and undead" % y, ha.size() == 1 and ha[0].dice == "2d10" and ha[0].type == "radiant", ha)
	if ha.size():
		ok("%s Holy Avenger on an undead: sent with the damage" % y, ItemRules.rider_now(ha[0], false, "undead").go == "yes")
		ok("%s Holy Avenger on a beast: nothing" % y, ItemRules.rider_now(ha[0], false, "beast").go == "")
		var un: Dictionary = ItemRules.rider_now(ha[0], false, "")
		ok("%s Holy Avenger, creature unknown: \"if it's a fiend or an undead\"" % y, un.go == "if" and un.cond == "it's a fiend or an undead", un)
	ok("%s Flame Tongue not attuned: no fire" % y, attack(c, names.ft).has("name") and not attack(c, names.ft).has("riders"), attack(c, names.ft))
	var sb: Dictionary = attack(c, "Sun Blade")
	ok("%s Sun Blade: radiant, Finesse, +1d8 on undead" % y, str(sb.get("damage", "")).ends_with("Radiant") and str(sb.get("notes", "")).contains("Finesse")
		and sb.get("riders", []).size() == 1 and ItemRules.rider_now(sb.riders[0], false, "undead").dice == "1d8", sb)
	var ft: Array = ItemRules.riders(SRD.find(names.ft, y).merged({"attuned": true}), y)
	ok("%s Flame Tongue attuned: 2d6 fire, \"if it's ablaze\"" % y, ft.size() == 1 and ItemRules.rider_now(ft[0], false, "humanoid").go == "if"
		and ItemRules.rider_now(ft[0], false, "humanoid").cond.begins_with("it's ablaze"), ft)
	var vi: Array = ItemRules.riders(SRD.find(names.vi, y), y)
	ok("%s Vicious: 2d6 %s" % [y, "on a natural 20 only" if y == "2014" else "on every hit"], vi.size() == 1 and vi[0].dice == "2d6"
		and ItemRules.rider_now(vi[0], true, "").go == "yes" and ItemRules.rider_now(vi[0], false, "").go == ("" if y == "2014" else "yes"), vi)
	var ls: Array = ItemRules.riders(SRD.find(names.ls, y).merged({"attuned": true}), y)
	ok("%s Life Stealing: %s necrotic on a 20, temporary HP, not on a construct" % [y, "3d6" if y == "2014" else "15"], ls.size() == 1 and ls[0].get("temp", false)
		and ItemRules.rider_now(ls[0], true, "humanoid").dice == ("3d6" if y == "2014" else "15") and ItemRules.rider_now(ls[0], true, "construct").go == ""
		and ItemRules.rider_now(ls[0], false, "humanoid").go == "", ls)
	var dw: Dictionary = SRD.find(names.dt, y).merged({"attuned": true})
	var dr: Array = ItemRules.riders(dw, y)
	ok("%s Dwarven Thrower: Thrown 20/60, 1d8 (2d8 on a giant) if thrown" % y, "Thrown" in ItemRules.weapon_of(dw).properties and int(ItemRules.weapon_of(dw).range) == 20
		and dr.size() == 1 and ItemRules.rider_now(dr[0], false, "giant").dice == "2d8" and ItemRules.rider_now(dr[0], false, "giant").go == "if"
		and dr[0].type == ("" if y == "2014" else "force"), dr)
	ok("%s Mace of Smiting: +2 more to hit on a construct only" % y, ItemRules.hit_vs("Mace of Smiting", "construct") == 2 and ItemRules.hit_vs("Mace of Smiting", "humanoid") == 0
		and ItemRules.hit_vs("Mace of Smiting", "") == 0 and ItemRules.hit_vs("Longsword", "construct") == 0)
	# Heavy: 2014, a Small creature; 2024, a melee one without Strength 13 (Tess has 14: none; at 12: yes).
	var hv := hero(y)
	wear(hv, "Greatsword")
	var g0: Dictionary = attack(Rules.compute(hv), "Greatsword")
	hv.abilities.str.base = 12
	var g1: Dictionary = attack(Rules.compute(hv), "Greatsword")
	hv.identity["size"] = "Small"
	var g2: Dictionary = attack(Rules.compute(hv), "Greatsword")
	if y == "2024":
		ok("2024 Heavy: STR 14 none, STR 12 disadvantage", not g0.has("disFrom") and g1.get("disFrom", []).size() == 1, [g0.get("disFrom"), g1.get("disFrom")])
	else:
		ok("2014 Heavy: Medium none (even STR 12), Small disadvantage", not g1.has("disFrom") and g2.get("disFrom", []) == ["a Heavy weapon, and you're Small"], [g1.get("disFrom"), g2.get("disFrom")])
	# Every magic weapon whose text deals extra damage has its rider (ammunition aside: not an attack).
	var md: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/srd_magic_items.json"))
	var re := RegEx.create_from_string("(?i)extra [^.]*damage")
	var missing := []
	for m in md[y]:
		var txt := str(md.texts.get(str(m.text), ""))
		if str(m.type) in ["Weapon", "Ammunition"] and re.search(txt) != null and not str(m.name).contains("Slaying") \
				and ItemRules.rider_family(str(m.name)) == "":
			missing.append(m.name)
	ok("%s every weapon with extra damage has its rider" % y, missing.is_empty(), missing)

func loot_drops() -> void:
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/loot_drops.json"))
	for tier in ["common", "uncommon"]:
		for e in d[tier]:
			for y in ["2014", "2024"]:
				var n := str(e.get(y, "")) if str(e.get(y, "")) != "" else str(e.name)
				ok("%s loot %s is in the free rules" % [y, n], not SRD.find(n, y).is_empty() or e.get("only", "") not in ["", y], e)

func data_fixes() -> void:
	ok("2014 Ioun Stone (Fortitude): +2 CON", SRD.find("Ioun Stone (Fortitude)", "2014").get("modifiers", []).size() == 1)
	var ab: Dictionary = SRD.find("Ioun Stone (Absorption)", "2014")
	ok("2014 Ioun Stone (Absorption): its own text, no +2 CON", str(ab.get("description", "")).contains("pale lavender") and ab.get("modifiers", []).is_empty(), ab)
	ok("2024 Winged Boots: 4 charges", int(SRD.find("Winged Boots", "2024").get("charges", 0)) == 4)
	var mi: Dictionary = SRD.find("Mithral Armor (Plate)", "2014")
	ok("2014 mithral plate: no STR, no stealth disadvantage", int(mi.armor.strength) == 0 and not mi.armor.stealthDisadvantage, mi.get("armor"))
