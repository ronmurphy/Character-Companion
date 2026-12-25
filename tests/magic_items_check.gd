# Magic items: the list, each year's own (core/srd_items.gd), and what they do in play (core/item_rules.gd,
# item_play.gd, item_spells.gd, ui/sheet.gd, core/table_net.gd): what the SRD read of section 13 found wrong
# (docs/srd/13-magic-items.md, 2026-12-25).
# With tests/mastery_check.gd's table and helpers. Through tests/all.sh (magic_items): its own settings. -- OUT_DIR
extends "res://tests/mastery_check.gd"

const Play := preload("res://core/play.gd")
const SRD := preload("res://core/srd_items.gd")
const ItemRules := preload("res://core/item_rules.gd")
const ItemPlay := preload("res://core/item_play.gd")
const ItemSpells := preload("res://core/item_spells.gd")
const GearUse := preload("res://core/gear_use.gd")
const HealTo := preload("res://core/heal_to.gd")
const Effects := preload("res://core/effects.gd")
const U := preload("res://core/util.gd")
const ALL_OF_THEM := 60

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	out = args[0] if args.size() else "/tmp"
	_rules()
	_list()
	_new_ones()
	_texts()
	if ran != ALL_OF_THEM:
		print("FAIL %d checks ran, not %d: one crashed on the way (or ALL_OF_THEM is old)" % [ran, ALL_OF_THEM])
		failed += 1
	print("magic_items: %d failed" % failed)
	quit(1 if failed else 0)

# A free rules item as Add an item adds it, worn and attuned. Its id.
func add(ch: Dictionary, n: String, wear := true) -> String:
	var d: Dictionary = SRD.find(n, str(ch.meta.rules))
	if d.is_empty():
		ok("%s: %s is in the free rules" % [ch.meta.rules, n], false)
		return ""
	d["equipped"] = wear
	var id := Play.add_item(ch, d)
	if wear and d.get("requiresAttunement", false):
		Play.set_attuned(ch, id, true)
	return id

func opt(ch: Dictionary, spell: String) -> Dictionary:
	for o in ItemSpells.options(ch):
		if str(o.spell) == spell:
			return o
	return {}

# ---------- the rules ----------

func _rules() -> void:
	for y in ["2014", "2024"]:
		var c := hero("Fighter", 5, [], y)
		add(c, "Ring of Protection")
		var two := add(c, "Ring of Protection")
		ok(y + ": a second copy of an item can't be attuned", Play.attuned_count(c) == 1 and not Play.set_attuned(c, two, true) and Play.copy_attuned(c, two))
		ok("…another item can", Play.set_attuned(c, add(c, "Cloak of Protection"), true) and Play.attuned_count(c) == 2)
		Play.set_attuned(c, str(c.items[0].id), false)
		ok("…and the copy once the first one's ended", Play.set_attuned(c, two, true))
		# A fighter's necklace of prayer beads: DC 8 + the proficiency bonus (3), not Charisma's.
		var f := hero("Fighter", 5, [], y, {"abilities": {"str": {"base": 16}, "cha": {"base": 18}}})
		add(f, "Necklace of Prayer Beads")
		for sp in ["Bless", "Cure Wounds"]:
			f.spells.append(ItemSpells.spell_entry(f, opt(f, sp), 0))
		var cw: Dictionary = Rules.compute(f).spells[1]
		ok(y + ": an item's spell with no spellcasting ability: DC 8 + 3, +0 to what it heals", int(cw.computed.dc) == 11 and not HealTo.spell_expr(f, cw, 2).contains("+"), [cw.computed, HealTo.spell_expr(f, cw, 2)])
		var w := hero("Cleric", 5, [], y, {"abilities": {"wis": {"base": 16}}})
		w.classes[0]["spellcasting"] = {"ability": "wis"}
		add(w, "Necklace of Prayer Beads")
		w.spells.append(ItemSpells.spell_entry(w, opt(w, "Cure Wounds"), 0))
		ok("…a cleric's own", int(Rules.compute(w).spells[0].computed.dc) == 14)
		var at := ["Healing Word", "Shield", "Fireball"].map(func(x): return GearUse.turn_of(c, {"id": "x", "name": "Spell Scroll (%s)" % x, "type": "Scroll"}))
		ok(y + ": Use one on a scroll takes its spell's casting time", at == ["bonus", "reaction", "action"], at)

# ---------- the list ----------

func _names(y: String, starts: String) -> Array:
	return SRD.all(y).map(func(e): return str(e.name)).filter(func(n): return n.begins_with(starts))

func _list() -> void:
	var rare := func(y: String, n: String) -> String: return str(SRD.find(n, y).get("rarity", ""))
	ok("2024 armor +1, +2, +3: rare, very rare, legendary; a shield uncommon, rare, very rare",
		[1, 2, 3].map(func(k): return rare.call("2024", "Plate Armor, +%d" % k)) == ["rare", "very rare", "legendary"]
		and [1, 2, 3].map(func(k): return rare.call("2024", "Shield, +%d" % k)) == ["uncommon", "rare", "very rare"])
	ok("…2014's list as it was", rare.call("2014", "Longsword, +1") == "uncommon")
	ok("2014: the stone of Agility very rare, Swarming Insects rare, the Python uncommon",
		[rare.call("2014", "Ioun Stone (Agility)"), rare.call("2014", "Staff of Swarming Insects"), rare.call("2014", "Staff of the Python")] == ["very rare", "rare", "uncommon"])
	ok("2024's Potion of Healing: common", rare.call("2024", "Potion of Healing") == "common")
	var ds: Dictionary = SRD.find("Dragon Slayer (Longbow)", "2024")
	ok("2024 Dragon Slayer: any simple or martial weapon", _names("2024", "Dragon Slayer").size() == 38 and str(ds.weapon.baseType) == "Longbow", _names("2024", "Dragon Slayer"))
	var c := hero("Fighter", 5)
	add(c, "Dragon Slayer (Longsword)")
	ok("…+1 to hit and damage (STR 3, proficiency 3)", int(atk(c, "Dragon Slayer (Longsword)").toHit) == 7 and str(atk(c, "Dragon Slayer (Longsword)").damage).begins_with("1d10+4"), atk(c, "Dragon Slayer (Longsword)"))
	ok("…and 3d6 more on a dragon", ItemRules.riders(c.items[0], "2024").size() == 1)
	var ranged := (_names("2024", "Defender (") + _names("2024", "Flame Tongue ")).filter(func(n): return str(SRD.find(n, "2024").weapon.attack) == "ranged")
	ok("2024 Defender and Flame Tongue: melee weapons only", ranged.is_empty() and not SRD.find("Defender (Maul)", "2024").is_empty() and not SRD.find("Flame Tongue Whip", "2024").is_empty(), ranged)
	for n in ["Flame Tongue", "Frost Brand", "Holy Avenger", "Luck Blade", "Nine Lives Stealer", "Giant Slayer", "Sword of Life Stealing", "Sword of Wounding", "Dragon Slayer", "Sword of Sharpness", "Vorpal Sword"]:
		var e: Dictionary = SRD.find(n + " (Scimitar)", "2014")
		ok("2014 %s: a scimitar, once" % n, _names("2014", n + " (Scimitar)").size() == 1 and str(e.weapon.damage) == "1d6" and str(e.weapon.damageType) == "Slashing", e)
	ok("2014 Sharpness and Vorpal: a sword that slashes", _names("2014", "Sword of Sharpness (Short").is_empty() and _names("2014", "Vorpal Sword (Short").is_empty() and _names("2014", "Flame Tongue (Short").size() == 1)
	var needs := func(y: String, n: String) -> bool: return bool(SRD.find(n, y).get("requiresAttunement", true))
	ok("no attunement: 2024's Ring of Resistance, 2014's ebony fly and silver horn", not needs.call("2024", "Ring of Resistance") and not needs.call("2014", "Figurine of Wondrous Power (Ebony Fly)")
		and not needs.call("2014", "Horn of Valhalla (silver)") and needs.call("2014", "Ring of Resistance"))

func _new_ones() -> void:
	var axe := hero("Fighter", 5, [], "2014")
	var hp := int(Rules.compute(axe).hitPoints.max)
	add(axe, "Berserker Axe (Greataxe)")
	ok("2014 Berserker Axe: +1, and a hit point a level", int(atk(axe, "Berserker Axe (Greataxe)").toHit) == 7 and int(Rules.compute(axe).hitPoints.max) == hp + 5, [atk(axe, "Berserker Axe (Greataxe)"), hp])
	ok("…a battleaxe and a handaxe too", _names("2014", "Berserker").size() == 3)
	var texts := []
	for n in ["Bead of Nourishment", "Elixir of Health", "Hat of Many Spells", "Potion of Longevity", "Potion of Vitality"]:
		texts.append(str(SRD.find(n, "2024").get("description", "")).length() > 60 and SRD.find(n, "2014").is_empty())
	ok("2024's own five by their words", texts == [true, true, true, true, true], texts)
	ok("…one use of a bead, an elixir and a potion", ["Bead of Nourishment", "Elixir of Health", "Potion of Vitality"].all(func(n): return SRD.is_consumable(SRD.find(n, "2024"))))
	ok("2024's Ioun Stones: fourteen, all attuned", _names("2024", "Ioun Stone").size() == 14 and _names("2024", "Ioun Stone").all(func(n): return SRD.find(n, "2024").requiresAttunement == true))
	var c := hero("Fighter", 5)
	var dex := int(Rules.compute(c).abilities.dex.score)
	var ac := int(Rules.compute(c).armorClass.total)
	add(c, "Ioun Stone (Agility)")
	add(c, "Ioun Stone (Protection)")
	var s := Rules.compute(c)
	ok("…Agility +2 DEX, Protection +1 AC", int(s.abilities.dex.score) == dex + 2 and int(s.armorClass.total) == ac + 2, [s.abilities.dex, s.armorClass])
	var adv := func(ch: Dictionary, id: String) -> bool: return Rules.compute(ch).skills.any(func(k): return str(k.id) == id and (k.get("advFrom", []) as Array).size() > 0)
	for n in ["Ioun Stone (Awareness)", "Sentinel Shield"]:
		var a := hero("Fighter", 5)
		add(a, n)
		ok("2024 %s: advantage on initiative and Perception" % n, adv.call(a, "perception") and (Rules.compute(a).initiative.get("advFrom", []) as Array).size() > 0, Rules.compute(a).initiative)
		ok("…it doesn't keep you from surprise", Effects.no_surprise(a) == "")
	var a14 := hero("Fighter", 5, [], "2014")
	add(a14, "Ioun Stone (Awareness)")
	ok("…2014's stone does", Effects.no_surprise(a14) != "" and not adv.call(a14, "perception"))
	var g := hero("Rogue", 5)
	var sl := func(ch: Dictionary) -> int: return int(Rules.compute(ch).skills.filter(func(k): return str(k.id) == "sleight-of-hand")[0].total)
	var was: int = sl.call(g)
	add(g, "Gloves of Thievery")
	ok("Gloves of Thievery: +5", sl.call(g) == was + 5)
	var shield := hero("Fighter", 5)
	shield.modifiers.append({"type": "proficiency", "subType": "shields"})
	add(shield, "Shield of the Cavalier")
	ok("Shield of the Cavalier: +2, and 2 more", int(Rules.compute(shield).armorClass.total) == ac + 4, Rules.compute(shield).armorClass)
	var bow := hero("Fighter", 5)
	add(bow, "Energy Bow (Longbow)")
	var ba := atk(bow, "Energy Bow (Longbow)")
	ok("Energy Bow: +1, Force, no arrows", int(ba.toHit) == 6 and str(ba.damage).ends_with("Force") and load("res://core/ammo.gd").player_kind(ba) == "", ba)
	var st := hero("Fighter", 5)
	add(st, "Quarterstaff of the Acrobat")
	var sa := atk(st, "Quarterstaff of the Acrobat")
	ok("Quarterstaff of the Acrobat: +2, thrown 30/120 ft, advantage on Acrobatics", int(sa.toHit) == 8 and str(sa.notes).contains("Thrown") and str(sa.notes).contains("30/120") and adv.call(st, "acrobatics"), sa)
	var gc := hero("Fighter", 5)
	add(gc, "Thunderous Greatclub")
	ok("Thunderous Greatclub: Strength 20, 1d8 thunder more", int(Rules.compute(gc).abilities.str.score) == 20 and str(ItemRules.riders(gc.items[0], "2024")[0].dice) == "1d8")
	var ck := hero("Rogue", 5)
	var cid := add(ck, "Cloak of Invisibility")
	ItemPlay.set_switch(ck, Play.item(ck, cid), true)
	ok("Cloak of Invisibility: a charge, Invisible for an hour", "Invisible" in Play.conditions(ck) and int(Play.item(ck, cid).charges.used) == 1 and ItemPlay.records(ck)[0].hours == 1.0, ItemPlay.records(ck))
	ItemPlay.set_switch(ck, Play.item(ck, cid), false)
	ok("…until the hood's down", not ("Invisible" in Play.conditions(ck)))
	var pi := hero("Fighter", 5)
	ItemPlay.drink(pi, SRD.find("Potion of Invulnerability", "2024"))
	ok("Potion of Invulnerability: half of any damage for a minute", ["fire", "slashing", "force", "psychic"].all(func(ty): return int(Play.after_defenses(pi, 20, ty)[0]) == 10) and ItemPlay.records(pi)[0].rounds == 10)
	var rod := hero("Cleric", 5)
	var rid := add(rod, "Rod of Resurrection")
	ok("Rod of Resurrection: Heal for 1 charge, Resurrection for 5", int(opt(rod, "Heal").get("cost", 0)) == 1 and int(opt(rod, "Resurrection").get("cost", 0)) == 5)
	Play.item(rod, rid).charges["used"] = 5
	Play.recharge_items(rod, true)
	ok("…one charge back at dawn, not all five", int(Play.item(rod, rid).charges.used) == 4, Play.item(rod, rid).charges)
	var ss := hero("Fighter", 5)
	add(ss, "Sending Stones")
	ok("Sending Stones: Sending, once a dawn", opt(ss, "Sending").get("more", {}).get("dawn", false))

func _texts() -> void:
	var t14 := str(SRD.find("Spell Scroll (3rd Level)", "2014").description)
	ok("2014's Spell Scroll: the spell's casting time, an interrupted one isn't lost, and the check once", t14.contains("requires the spell's normal casting time") and t14.contains("the scroll is not lost") and not t14.contains("use an action to read")
		and t14.contains("The DC equals 10 + the spell's level") and t14.count("crumbles to dust") == 1 and t14.contains("9th · Legendary"), t14)
	var t24 := str(SRD.find("Spell Scroll", "2024").description)
	ok("2024's: every level's DC, the check, the copying", t24.contains("9 · Legendary · 19 · +11") and t24.contains("DC equals 10 plus the spell's level") and t24.contains("Copying a Scroll"), t24)
	ok("2024's Obsidian Steed, by its name", not SRD.find("Figurine of Wondrous Power (Obsidian Steed)", "2024").is_empty() and _names("2024", "Figurine of Wondrous Power (Obsidian").size() == 1)
	ok("…the giant fly has 19 hit points", str(SRD.find("Figurine of Wondrous Power (Ebony Fly)", "2024").description).contains("HP 19 (3d10 + 3)"))
	ok("…the Mysterious Deck has its Donjon", str(SRD.find("Mysterious Deck", "2024").description).contains("\n\nDonjon. You disappear"))
