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
const Clock := preload("res://core/clock.gd")
const Bonus := preload("res://core/bonus.gd")
const HealTo := preload("res://core/heal_to.gd")
const Effects := preload("res://core/effects.gd")
const U := preload("res://core/util.gd")
const ALL_OF_THEM := 260

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	out = args[0] if args.size() else "/tmp"
	_rules()
	_list()
	_new_ones()
	_texts()
	_curse()
	_twenty()
	_uses()
	_time()
	_worn()
	_review()
	_small_ones()
	_time_in_all()
	await _table()
	await _review_table()
	await _small_ones_table()
	await _time_in_all_table()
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

# ---------- in play ----------

func _curse() -> void:
	for y in ["2014", "2024"]:
		var c := hero("Fighter", 5, [], y)
		var id := add(c, "Armor of Vulnerability" + (" (Plate Armor)" if y == "2024" else ""))
		var it = Play.item(c, id)
		it["pick"] = "Slashing"
		var d := func(ty: String) -> int: return int(Play.after_defenses(c, 20, ty)[0])
		ok(y + " Armor of Vulnerability on: half of its own, double of the other two", [d.call("slashing"), d.call("piercing"), d.call("bludgeoning")] == [10, 40, 40], Rules.compute(c).defenses)
		Play.set_equipped(c, id, false)
		ok("…taken off: the curse stays, the resistance goes", [d.call("slashing"), d.call("piercing"), d.call("bludgeoning")] == [20, 40, 40], Rules.compute(c).defenses)
		Play.set_attuned(c, id, false)
		ok("…its attunement ended: still", d.call("piercing") == 40)
		Play.lift_curse(c, id)
		ok("…lifted: over", d.call("piercing") == 20 and not U.truthy(it.get("attuned")))
		it["attuned"] = true  # (attuned in an older app: no mark on it)
		it["equipped"] = true
		ok("…one attuned before this: cursed as it was", d.call("piercing") == 40)
		Play.set_attuned(c, id, false)
		ok("…and stays so", d.call("piercing") == 40)

func _twenty() -> void:
	var go := func(y: String, n: String, nat: bool, ctype := "beast") -> Array:
		var it: Dictionary = SRD.find(n, y)
		it["attuned"] = true
		return ItemRules.riders(it, y).filter(func(r): return r.get("crit", false)).map(func(r): return str(ItemRules.rider_now(r, true, ctype, nat).go) != "")
	for n in ["Vicious Weapon (Longsword)", "Sword of Life Stealing (Longsword)", "Sword of Sharpness (Longsword)", "Vorpal Sword (Longsword)", "Mace of Smiting"]:
		ok("2014 %s: on a 20, not on a critical hit by a 19 or a paralyzed target" % n, not (true in go.call("2014", n, false)) and true in go.call("2014", n, true), go.call("2014", n, false))
	ok("2014 Nine Lives Stealer: \"a critical hit\", so on any", go.call("2014", "Nine Lives Stealer (Longsword)", false) == [true])
	ok("2024's: on a 20 only", go.call("2024", "Nine Lives Stealer (Longsword)", false) == [false] and go.call("2024", "Nine Lives Stealer (Longsword)", true) == [true])

func _uses() -> void:
	for y in ["2014", "2024"]:
		var c := hero("Cleric", 5, [], y)
		add(c, "Necklace of Prayer Beads")
		add(c, "Ring of Jumping")
		ok(y + " prayer beads and the Ring of Jumping: a bonus action", ["Bless", "Greater Restoration", "Jump"].all(func(sp): return str(opt(c, sp).sp.castingTime) == "1 bonus action")
			and str(ItemSpells.spell_entry(c, opt(c, "Bless"), 0).castingTime) == "1 bonus action", opt(c, "Bless").get("sp"))
		# The helm's gems: rolled once, one fewer a cast.
		var h := hero("Wizard", 5, [], y)
		var hid := add(h, "Helm of Brilliance")
		var it = Play.item(h, hid)
		var g := ItemSpells.gems(it)
		ok(y + " Helm of Brilliance: 1d10 diamonds, 2d10 rubies, 3d10 fire opals, 4d10 opals", int(g.diamond) in range(1, 11) and int(g.ruby) in range(2, 21) and int(g["fire opal"]) in range(3, 31) and int(g.opal) in range(4, 41) and g == ItemSpells.gems(it), g)
		it["gems"] = {"diamond": 3, "ruby": 1, "fire opal": 2, "opal": 0}
		var isp: Dictionary = ItemSpells.spell_entry(h, opt(h, "Wall of Fire"), 0).item
		ok("…a Wall of Fire takes its ruby", ItemSpells.why_not(h, opt(h, "Wall of Fire")) == "" and ItemSpells.can(h, isp) and ItemSpells.spend(h, isp) and int(it.gems.ruby) == 0 and not ItemSpells.can(h, isp) and not ItemSpells.spend(h, isp), it.gems)
		ok("…then no more, nor with no opal", ItemSpells.why_not(h, opt(h, "Wall of Fire")) != "" and ItemSpells.why_not(h, opt(h, "Daylight")) != "" and ItemSpells.why_not(h, opt(h, "Fireball")) == "")
		ItemSpells.unspend(h, isp)
		ok("…a cast taken back gives it back; its line counts them", int(it.gems.ruby) == 1 and ItemSpells.line(opt(h, "Wall of Fire")).contains("1 ruby left") and ItemSpells.line(opt(h, "Fireball")).contains("2 fire opals left"), ItemSpells.line(opt(h, "Fireball")))
		# The Luck Blade's Wishes: rolled once, never back.
		var most := []
		for k in 40:
			var x := {"id": "lb%d" % k, "name": "Luck Blade (Longsword)", "quantity": 1}
			ItemSpells.options({"meta": {"rules": y}, "items": [x], "state": {}})
			if not (int(x.charges.max) in most):
				most.append(int(x.charges.max))
		most.sort()
		ok(y + " Luck Blade: %s Wishes, by itself" % ("1d4 - 1" if y == "2014" else "1d3"), most == ([0, 1, 2, 3] if y == "2014" else [1, 2, 3]), most)
		var lb := hero("Fighter", 5, [], y)
		var saves := int(Rules.compute(lb).saves.wis.total)
		var lid := add(lb, "Luck Blade (Longsword)")
		var blade = Play.item(lb, lid)
		blade["charges"] = {"max": 2, "used": 2, "reset": "dawn", "resetText": "1d4"}
		Play.recharge_items(lb, true)
		ok("…none back at dawn", int(blade.charges.used) == 2)
		Play.set_equipped(lb, lid, false)
		ok("…+1 to saves while it's carried", int(Rules.compute(lb).saves.wis.total) == saves + 1)
		Play.set_attuned(lb, lid, false)
		ok("…attuned", int(Rules.compute(lb).saves.wis.total) == saves)
		# The Wind Fan, again before dawn.
		var w := hero("Wizard", 5, [], y)
		add(w, "Wind Fan")
		var fan: Dictionary = ItemSpells.spell_entry(w, opt(w, "Gust of Wind"), 0).item
		ok(y + " Wind Fan: the first use without a risk", int(opt(w, "Gust of Wind").more.torn) == 0 and ItemSpells.spend(w, fan))
		ok("…the next 20% that it tears, then 40%", int(opt(w, "Gust of Wind").more.torn) == 20 and ItemSpells.why_not(w, opt(w, "Gust of Wind")) == "" and ItemSpells.spend(w, fan) and int(opt(w, "Gust of Wind").more.torn) == 40, opt(w, "Gust of Wind").more)
		ItemSpells.rest(w)
		ok("…none after a long rest", int(opt(w, "Gust of Wind").more.torn) == 0)

func _time() -> void:
	for y in ["2014", "2024"]:
		var c := hero("Fighter", 5, [], y)
		ItemPlay.drink(c, SRD.find("Potion of Climbing", y))
		var ath: Dictionary = Rules.compute(c).skills.filter(func(k): return str(k.id) == "athletics")[0]
		ok(y + " Potion of Climbing: Athletics with advantage, not a grapple's or a shove's", ath.advantage and str(load("res://core/grapple.gd").athletics(Rules.compute(c)).mode) == "", ath)
		var r: Dictionary = ItemPlay.drink(c, SRD.find("Potion of Heroism", y))
		Play.give_temp(c, int(r.temp), str(r.rec.key))
		Play.damage(c, 4)
		ItemPlay.end(c, str(r.rec.key))
		ok(y + " Potion of Heroism: what's left of its temporary hit points goes with it", int(c.state.tempHp) == 0, c.state.tempHp)
		r = ItemPlay.drink(c, SRD.find("Potion of Heroism", y))
		Play.give_temp(c, int(r.temp), str(r.rec.key))
		Play.give_temp(c, 15)
		ItemPlay.end(c, str(r.rec.key))
		ok("…others since stay", int(c.state.tempHp) == 15)
		ItemPlay.drink(c, SRD.find("Potion of Water Breathing", y))
		ItemPlay.drink(c, SRD.find("Oil of Slipperiness", y))
		ItemPlay.rest(c, true)
		var left := ItemPlay.records(c).map(func(x): return str(x.fam))
		ok(y + " Water Breathing: " + ("24 hours, over a long rest" if y == "2024" else "an hour"), left == (["Potion of Water Breathing"] if y == "2024" else []), left)
		ItemPlay.rest(c, true)
		ok("…not over two", ItemPlay.records(c).is_empty())
		# The robe, switched on in a turn of yours: to the end of the next one.
		var w := hero("Wizard", 5, [], y)
		var rid := add(w, "Robe of Scintillating Colors")
		ItemPlay.my_turn = "f/1/me"
		ItemPlay.set_switch(w, Play.item(w, rid), true, "f", 1)
		ItemPlay.my_turn = ""
		ItemPlay.lethargy_turn_start(w, "f/1/me")  # (the app opened again in that turn)
		var on := func() -> bool: return ItemPlay.against(w).size() == 1
		ok(y + " Robe of Scintillating Colors: on past the turn it began in", ItemPlay.lethargy_turn_end(w, "f/1/me").is_empty() and on.call())
		ItemPlay.prune(w, "f", 2)
		ok("…and past the top of the next round", on.call() and ItemPlay.time_line(w, ItemPlay.records(w)[0], "f", 2) == "until the end of your next turn", ItemPlay.records(w))
		ItemPlay.lethargy_turn_start(w, "f/2/me")
		ok("…through your next turn", on.call())
		ok("…over at its end", ItemPlay.lethargy_turn_end(w, "f/2/me").size() == 1 and not on.call())

func _worn() -> void:
	var c := hero("Fighter", 5, [], "2014")
	add(c, "Hammer of Thunderbolts")
	Play.set_attuned(c, str(c.items[0].id), false)
	ok("2014 Hammer of Thunderbolts: +1 without attunement", int(atk(c, "Hammer of Thunderbolts").toHit) == 7, atk(c, "Hammer of Thunderbolts"))
	var f := hero("Fighter", 5, [], "2014")
	add(f, "Frost Brand (Longsword)")
	add(f, "Vorpal Sword (Longsword)")
	Play.set_attuned(f, str(f.items[1].id), false)
	ok("…another's isn't: a Vorpal Sword's +3", int(atk(f, "Vorpal Sword (Longsword)").toHit) == 6)
	for y in ["2014", "2024"]:
		var s := hero("Fighter", 5, [], y)
		add(s, "Spellguard Shield")
		ok(y + " Spellguard Shield: a spell attack at disadvantage, no other", ItemRules.against_you(s, true, [], "Eri", true).dis == ["Eri's Spellguard Shield"] and ItemRules.against_you(s, true, [], "Eri").dis.is_empty())

func _table() -> void:
	var net = Net.get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	for y in ["2014", "2024"]:
		var c := hero("Fighter", 5, [], y)
		add(c, "Brooch of Shielding")
		table_of(net, c)
		net.lock_off = true
		net.take_hit({"id": "mm" + y, "from": "Mage", "attack": "Magic Missile", "dmg": 14, "type": "force", "sure": true, "magic": true})
		var mm := int(U.num(c.state.get("damage")))
		net.take_hit({"id": "ot" + y, "from": "Mage", "attack": "Eldritch Blast", "dmg": 14, "type": "force", "magic": true, "roll": 30})
		ok(y + " Brooch of Shielding: no damage from Magic Missile, half of other force", [mm, int(U.num(c.state.get("damage")))] == [0, 7], [mm, c.state])
	# The item card: Use for a power that isn't a spell, the curse, and a second copy.
	var me := hero("Wizard", 5, [], "2014")
	var ring := add(me, "Ring of Shooting Stars")
	var fear := add(me, "Wand of Fear")
	var fire := add(me, "Wand of Fireballs")
	table_of(net, me)
	net.fight = {}
	var sh = load("res://ui/sheet.gd").new().setup(me)
	root.add_child(sh)
	await _frames()
	sh._item_pop(ring)
	await _frames()
	ok("Ring of Shooting Stars: Use 1, and a − and + for up to 3", _label("Use 1") != null and _label("1 charge") != null)
	sh._item_spend = 9
	sh._pop_redraw()
	await _frames()
	ok("…no more than 3", _label("Use 3") != null)
	sh._use_item(false)
	await _frames()
	ok("…its charges go", int(Play.item(me, ring).charges.used) == 3, Play.item(me, ring).charges)
	sh._item_pop(fear)
	await _frames()
	ok("2014 Wand of Fear: its cone's 2 charges, a row of its own", _label("Cone of Fear · 2 charges") != null)
	sh._close_pop()
	await _frames()
	sh._item_pop(fire)
	await _frames()
	ok("a Wand of Fireballs: only its spell's button, no Use", not _shown("Use 1") and _label("Fireball, level 3") != null)
	sh._close_pop()
	Play.set_attuned(me, fire, false)
	sh._item_pop(add(me, "Armor of Vulnerability"))
	await _frames()
	ok("Armor of Vulnerability: Curse lifted on its card", _label("Curse lifted") != null)
	sh._close_pop()
	ok("what the powers take: an action, 2014 Binding's reaction, Power's part of the hit", [ring, fear].map(func(i): return GearUse.turn_of(me, Play.item(me, i))) == ["action", "action"]
		and GearUse.turn_of(me, SRD.find("Wand of Binding", "2014")) == "reaction" and GearUse.turn_of(me, SRD.find("Staff of Power", "2014")) == "hit")
	# A fan used five times before dawn tears for sure.
	add(me, "Wind Fan")
	me.state["itemDawn"] = {opt(me, "Gust of Wind").key: 5}
	await sh.cast_from_item(opt(me, "Gust of Wind"), 0)
	ok("Wind Fan torn: gone, the spell not cast", me.items[-1].name == "Wind Fan" and int(me.items[-1].quantity) == 0 and opt(me, "Gust of Wind").is_empty() and U.ag(me, "spells").is_empty(), me.items[-1])
	sh.queue_free()
	await _frames()
	# A Champion's 19 with a Vicious Weapon: a critical hit, without its 2d6; a 20 has them.
	var ch := hero("Fighter", 5, [], "2014", {"features": [{"name": "Improved Critical"}]})
	ch.classes[0]["subclass"] = "Champion"
	add(ch, "Vicious Weapon (Longsword)")
	table_of(net, ch)
	net.lock_off = true
	var cs = load("res://ui/sheet.gd").new().setup(ch)
	root.add_child(cs)
	await _frames()
	var vic := atk(ch, "Vicious Weapon (Longsword)")
	var got := {}
	for i in 400:
		seed(i)
		await cs.rail_attack(vic)
		for r in attacks_in(sent(net)):
			if r.get("critical", false):
				got["20" if r.get("crit", false) else "19"] = str(r.get("rolls", "")).contains("Vicious:")
		if got.size() == 2:
			break
	ok("a Vicious Weapon's 2d6: on a 20, not on a Champion's 19", got == {"20": true, "19": false}, got)
	for nat in [true, false]:
		cs._last_hit = {"name": str(vic.name), "roll": 26, "crit": nat, "auto": not nat, "miss": false, "ms": Time.get_ticks_msec(), "turn": "", "mode": "?", "rolls": [], "brutal": false}
		await cs._roll_damage(vic)
		got[str(nat)] = str(attacks_in(sent(net))).contains("Vicious:")
	ok("…with the damage tapped on its own too", got["true"] and not got["false"], got)
	cs.queue_free()
	await _frames()
	# The robe through the table's own turns: on in Eri's, over at the end of her next one.
	var w := hero("Wizard", 5)
	var rid := add(w, "Robe of Scintillating Colors")
	table_of(net, w)
	net._leth_turns()
	ItemPlay.set_switch(w, Play.item(w, rid), true, str(net.fight.get("id", "")), int(net.fight.round))
	var on := []
	for k in 11:
		Fight.next(net.fight)
		net._leth_turns()
		ItemPlay.prune(w, str(net.fight.get("id", "")), int(net.fight.round))
		on.append([str(net.fight.cur), ItemPlay.against(w).size() == 1])
	var mine := on.map(func(x): return x[0]).find("eri")
	ok("the robe at the table: until the end of Eri's next turn", mine > 0 and on.slice(0, mine + 1).all(func(x): return x[1]) and not on[mine + 1][1], on)
	net.role = ""
	net.fight = {}
	ItemPlay.my_turn = ""

# What the review of these fixes found (2026-12-25).
func _review() -> void:
	# The other year's potion or cloak, from D&D Beyond: no Drink or switch that does nothing.
	var pot: Dictionary = SRD.find("Potion of Invulnerability", "2024")
	ok("2024's Potion of Invulnerability lasts in 2024 only", ItemPlay.lasts(pot, "2024") and not ItemPlay.lasts(pot, "2014"))
	for y in ["2014", "2024"]:
		var c := hero("Fighter", 5, [], y)
		var d: Dictionary = SRD.find("Cloak of Invisibility", "2024")
		d["equipped"] = true
		var id := Play.add_item(c, d)
		ok(y + ": a cloak not attuned yet %s" % ("waits" if y == "2024" else "is nothing to switch"), ItemPlay.switch_waits(c).size() == (1 if y == "2024" else 0))
		Play.set_attuned(c, id, true)
		ok("…attuned: %s" % ("a switch" if y == "2024" else "none"), ItemPlay.switches(c).size() == (1 if y == "2024" else 0))
	# Defender and Dancing Sword: "any sword".
	for n in ["Defender (Scimitar)", "Dancing Sword (Scimitar)", "Defender (Shortsword)"]:
		ok("2014 %s" % n, str(SRD.find(n, "2014").get("weapon", {}).get("damageType", "")) != "", SRD.find(n, "2014"))
	# Off the list, but an old loot row still finds it.
	for x in [["Vorpal Sword (Shortsword)", "2014"], ["Dragon Slayer", "2024"], ["Flame Tongue Dart", "2024"], ["Figurine of Wondrous Power (Obsidian Stead)", "2024"]]:
		var listed := SRD.all(x[1]).any(func(e): return str(e.name) == x[0])
		ok("%s %s: not on the list, found by name with its text" % [x[1], x[0]], not listed and str(SRD.find(x[0], x[1]).get("description", "")).length() > 40, SRD.find(x[0], x[1]))
	# Ending an attunement that never was: no curse.
	var a := hero("Fighter", 5, [], "2014")
	var av := add(a, "Armor of Vulnerability", false)
	Play.set_attuned(a, av, false)
	ok("Armor of Vulnerability never attuned: no curse", not Play.item(a, av).has("cursed"))
	Play.set_attuned(a, av, true)
	Play.set_attuned(a, av, false)
	ok("…attuned once: cursed", Play.item(a, av).get("cursed", false) == true)
	Play.lift_curse(a, av)
	ok("…lifted: no curse", not Play.item(a, av).has("cursed"))
	Play.set_attuned(a, av, true)
	Play.lift_curse(a, av)
	ok("…lifted while attuned: that ends too", not Play.item(a, av).attuned)
	# A refresh from D&D Beyond keeps what only the app knows.
	var Refresh = load("res://core/refresh.gd")
	var Imp = load("res://core/import_ddb.gd")
	var o := hero("Wizard", 5, [], "2024")
	for n in ["Luck Blade (Longsword)", "Helm of Brilliance", "Armor of Vulnerability"]:
		var it: Dictionary = SRD.find(n, "2024")
		if it.is_empty():
			it = SRD.all("2024").filter(func(e): return str(e.name).begins_with(n.get_slice(" (", 0)))[0].duplicate(true)
		it.merge({"id": "d%d" % o.items.size(), "equipped": true, "attuned": true, "quantity": 1}, true)
		o.items.append(it)
	var base := {}
	for it in o.items:
		base[str(it.id)] = Imp.item_base(it)
	o["ddbBase"] = {"items": base, "currency": {}}
	var fresh: Dictionary = o.duplicate(true)
	ItemSpells.options(o)
	o.items[0].charges["used"] = 1
	var gem: Dictionary = ItemSpells.gems(o.items[1]).duplicate()
	gem.opal = int(gem.opal) - 2
	o.items[1]["gems"] = gem
	o.items[2]["cursed"] = true
	Refresh._merge_gear(o, fresh)
	ok("a refresh keeps a Luck Blade's spent Wish", fresh.items[0].get("charges") is Dictionary and int(fresh.items[0].charges.used) == 1, fresh.items[0].get("charges"))
	ok("…a helm's gems", ItemSpells.gems(fresh.items[1]) == gem, [ItemSpells.gems(fresh.items[1]), gem])
	ok("…a curse", fresh.items[2].get("cursed", false) == true)
	# Heroism again while all ten are left: they end with the second one.
	for y in ["2014", "2024"]:
		var c := hero("Fighter", 5, [], y)
		var one: Dictionary = ItemPlay.drink(c, SRD.find("Potion of Heroism", y))
		Play.give_temp(c, int(one.temp), str(one.rec.key))
		var two: Dictionary = ItemPlay.drink(c, SRD.find("Potion of Heroism", y))
		Play.give_temp(c, int(two.temp), str(two.rec.key))
		ItemPlay.end(c, str(two.rec.key))
		ok(y + " a second Potion of Heroism: its hit points end with it", int(c.state.tempHp) == 0, c.state)

func _review_table() -> void:
	var net = Net.get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	for y in ["2014", "2024"]:
		var c := hero("Fighter", 5, [], y)
		add(c, "Brooch of Shielding")
		table_of(net, c)
		net.lock_off = true
		var h := {"id": "mb" + y, "from": "Mage", "attack": "Magic Missile", "dmg": 14, "type": "force", "sure": true, "magic": true}
		net.take_hit(h)
		ok(y + " Brooch of Shielding: it says why", str(h.get("note", "")).contains("no damage from Magic Missile"), h.get("note"))
		# The DM undoes a hit on a Potion of Heroism's ten: they still end with it.
		var r: Dictionary = ItemPlay.drink(c, SRD.find("Potion of Heroism", y))
		Play.give_temp(c, int(r.temp), str(r.rec.key))
		net.take_hit({"id": "hb" + y, "from": "Orc", "attack": "Axe", "dmg": 5, "type": "slashing", "roll": 30})
		var after := int(c.state.tempHp)
		net._fix_hp("hb" + y, -1, "Undo")
		ok(y + " a hit on Heroism's temporary hit points, undone", [after, int(c.state.tempHp)] == [5, 10], [after, c.state.tempHp])
		ItemPlay.end(c, str(r.rec.key))
		ok("…and they end with the potion", int(c.state.tempHp) == 0, c.state.tempHp)
	var me := hero("Wizard", 5, [], "2014")
	var staff := add(me, "Staff of Power")
	var fear := add(me, "Wand of Fear")
	var d: Dictionary = SRD.find("Potion of Invulnerability", "2024")
	d["quantity"] = 2
	var pot := Play.add_item(me, d)
	table_of(net, me)
	net.turn = {"obj": "a door", "action": true}
	var sh = load("res://ui/sheet.gd").new().setup(me)
	root.add_child(sh)
	await _frames()
	var strip = load("res://ui/turn_ui.gd").new()
	root.add_child(strip)
	strip.set_character(me, "obsidian")
	strip.active = true
	strip.net = net
	await _frames()
	ok("a Staff of Power's Power: part of the hit, whatever the turn has spent", not strip._gear_used(staff) and net.combat_log.is_empty(), net.combat_log)
	net.lock_off = false
	var cur = net.fight.get("cur")
	net.fight["cur"] = "g1"
	ok("…on an opportunity attack too, on the goblin's turn", not net.is_my_turn() and net.act_block("action") != "" and not strip._gear_used(staff), net.act_block("action"))
	net.fight["cur"] = cur
	net.lock_off = true
	strip.queue_free()
	ok("a 2014 sheet can't lose 2024's potion to a Drink that does nothing", not await sh.drink_item(pot) and int(Play.item(me, pot).quantity) == 2)
	var hero_p := Play.add_item(me, SRD.find("Potion of Heroism", "2014"))
	var drunk: bool = await sh.drink_item(hero_p)
	ok("Gear's Drink, a Potion of Heroism: its ten are the potion's, and end with it", drunk and int(me.state.tempHp) == 10 and ItemPlay.all_on(me).any(func(x): return str(x.key) == str(me.state.get("tempFrom", ""))), me.state.get("tempFrom"))
	Play.set_charges_used(me, fear, 6)
	sh._item_pop(fear)
	await _frames()
	ok("2014 Wand of Fear with 1 charge: not enough, not none", _label("Not enough charges (1 left).") != null and _label("No charges left") == null)
	sh._close_pop()
	sh.queue_free()
	await _frames()
	net.role = ""
	net.fight = {}

func _shown(text: String) -> bool:
	var l := _label(text)
	return l != null and l.is_visible_in_tree()

# ---------- the small ones of 2026-12-28: worn to cast, the gloves, a jar's doses, a spell from a scroll ----------

func _small_ones() -> void:
	var Again = load("res://core/again.gd")
	for y in ["2014", "2024"]:
		# Each item's own words say whether it casts only while worn.
		var wrong := []
		for fam in ItemSpells.SPELLS:
			var d: Dictionary = SRD.find(str(fam), y)
			if d.is_empty() or ItemSpells.entry(str(fam), y).is_empty():
				continue
			# (A talisman is "wearing or holding"; a ring is worn on a finger by the rules for them all.)
			var said: bool = str(fam).begins_with("Ring ") or RegEx.create_from_string("(?i)(while (you('re| are) )?|must be )wearing(?! or holding)|while you wear(?! or hold)").search(str(d.get("description", "")).replace("’", "'")) != null
			if said != ItemSpells.unworn({"name": str(fam), "equipped": false}):
				wrong.append("%s (%s)" % [fam, "worn" if said else "not said"])
		ok(y + " what casts only while worn, as each item's text has it", wrong.is_empty(), wrong)
		var c := hero("Wizard", 5, [], y)
		var circ := add(c, "Circlet of Blasting", false)
		ok(y + " a Circlet of Blasting in the pack: says to put it on", ItemSpells.why_not(c, opt(c, "Scorching Ray")).begins_with("Not worn"), ItemSpells.why_not(c, opt(c, "Scorching Ray")))
		Play.set_equipped(c, circ, true)
		ok(y + " …worn, it casts", ItemSpells.why_not(c, opt(c, "Scorching Ray")) == "", ItemSpells.why_not(c, opt(c, "Scorching Ray")))
		var w := add(c, "Wand of Magic Missiles", false)
		ok(y + " a wand is drawn as you cast", w != "" and ItemSpells.why_not(c, opt(c, "Magic Missile")) == "", ItemSpells.why_not(c, opt(c, "Magic Missile")))
		# The gloves: 5 on Athletics, the player's say; not on another check, not in a grapple, not from the pack.
		var q := {"kind": "check", "title": "Athletics", "d": 9, "ab": "str"}
		var g := hero("Fighter", 5, [], y)
		var gl := add(g, "Gloves of Swimming and Climbing")
		var got: Array = Again.options(g, q).filter(func(o): return str(o.id) == Again.GLOVES)
		ok(y + " Gloves of Swimming and Climbing: + 5 offered on Athletics, to climb or swim", got.size() == 1 and int(got[0].die) == 5 and got[0].get("flat", false) and str(got[0].note).contains("climb or swim"), got)
		ok(y + " …not on Acrobatics, nor against a grapple", Again.options(g, q.merged({"title": "Acrobatics"}, true)).is_empty() and Again.options(g, q.merged({"contest": true})).is_empty())
		Play.set_equipped(g, gl, false)
		ok(y + " …nor from the pack", Again.options(g, q).is_empty())
	# A jar of Restorative Ointment (2014): 1d4 + 1 doses, and each ends Poisoned.
	var least := 99
	var most := 0
	for i in 60:
		var it: Dictionary = SRD.find("Restorative Ointment", "2014").duplicate(true)
		it["quantity"] = 1
		var n := 0
		while int(it.quantity) > 0 and n < 20:
			Play.take_one(it)
			n += 1
		least = mini(least, n)
		most = maxi(most, n)
	ok("Restorative Ointment: 2 to 5 doses a jar", [least, most] == [2, 5], [least, most])
	var jar: Dictionary = SRD.find("Restorative Ointment", "2014").duplicate(true)
	jar["quantity"] = 2
	jar["doses"] = 1
	Play.take_one(jar)
	ok("…its last dose: one jar less", int(jar.quantity) == 1 and not jar.has("doses"), jar.get("doses"))
	Play.back_one(jar)
	ok("…taken back: that jar again, with its dose", int(jar.quantity) == 2 and int(jar.doses) == 1, [jar.quantity, jar.get("doses")])
	jar["doses"] = 3
	Play.take_one(jar)
	Play.back_one(jar)
	ok("…a dose in the middle, taken back", int(jar.quantity) == 2 and int(jar.doses) == 3, [jar.quantity, jar.get("doses")])
	var pt := {"name": "Potion of Healing", "quantity": 2}
	Play.take_one(pt)
	ok("a potion is still one at a time", int(pt.quantity) == 1 and not pt.has("doses"), pt)
	var hurt := hero("Fighter", 5, [], "2014", {"state": {"damage": 30}})
	var oi := Play.add_item(hurt, SRD.find("Restorative Ointment", "2014"))
	Play.set_condition(hurt, "Poisoned", true)
	var used := Play.use_item(hurt, oi, 1, true)
	ok("Gear's Use: healed, and Poisoned ends", used.ok and not Play.has_condition(hurt, "Poisoned") and str(used.text).contains("Poisoned ends") and int(hurt.state.damage) < 30, used)

func _small_ones_table() -> void:
	var net = Net.get_net(self)
	var me := hero("Wizard", 5, [], "2014", {"state": {"damage": 20}, "currency": {"cp": 0, "sp": 0, "ep": 0, "gp": 1000, "pp": 0},
		"abilities": {"int": {"base": 16}}, "spellSlots": {"pact": null, "standard": [{"level": 1, "max": 4, "used": 0}, {"level": 2, "max": 3, "used": 0}, {"level": 3, "max": 2, "used": 0}]}})
	me.classes[0]["spellcasting"] = {"ability": "int", "pact": false}
	var circ := add(me, "Circlet of Blasting", false)
	var oi := Play.add_item(me, SRD.find("Restorative Ointment", "2014"))
	Play.item(me, oi)["doses"] = 3
	Play.set_condition(me, "Poisoned", true)
	table_of(net, me)
	net.lock_off = true
	var sh = load("res://ui/sheet.gd").new().setup(me)
	root.add_child(sh)
	await _frames()
	var strip = load("res://ui/turn_ui.gd").new()
	root.add_child(strip)
	strip.set_character(me, "obsidian")
	strip.active = true
	strip.net = net
	await _frames()
	# The turn's row: Equip in place of Cast, and Cast once it's on.
	var row: Control = strip._item_spell_row(opt(me, "Scorching Ray"))
	root.add_child(row)
	await _frames()
	ok("a circlet in the pack: Equip in place of its spell's button", _label("Equip") != null and _label("Scorching Ray, level 2") == null and _label_with("Not worn") != null)
	tap(_up(_label("Equip")))
	await _frames()
	ok("…it asks to put it on", _label("Put it on to use it.") != null)
	row.queue_free()
	await _frames()
	tap(_up(_label("Equip")))
	await _frames()
	ok("…and it's worn", U.truthy(Play.item(me, circ).get("equipped")) and ItemSpells.why_not(me, opt(me, "Scorching Ray")) == "")
	# The ointment on the turn: its line, what it ends, and the undo.
	var e: Array = load("res://core/bonus.gd").options(me, Rules.compute(me)).filter(func(x): return str(x.get("item", "")) == oi)
	ok("the ointment's line: ends Poisoned, 3 doses left", e.size() == 1 and str(e[0].line).contains("ends Poisoned") and str(e[0].line).contains("3 doses left"), e)
	var dmg := int(me.state.damage)
	var g: Dictionary = HealTo.give(net, me, {"kind": "me"}, 5, "Restorative Ointment", "2d8+2", e[0].cure)
	ok("…given: 5 HP, Poisoned off, both to take back", int(me.state.damage) == dmg - 5 and not Play.has_condition(me, "Poisoned") and g.get("cured", []) == ["Poisoned"], g)
	# A spell copied from a scroll: the check, and the scroll gone either way.
	var names := {true: "", false: ""}
	sh.SpellAdd.open(sh, "Wizard")
	await _frames()
	var a = null
	for n in sh.overlay.get_children():
		for m in [n] + n.get_children():
			if m.has_meta("spell_add"):
				a = m.get_meta("spell_add")
	ok("the spell list is up", a != null)
	if a != null:
		var sid := Play.add_item(me, {"name": "Spell Scroll (Fireball)", "type": "Scroll", "quantity": 9, "magic": true})
		a._ask_copy("Haste", 3)
		await _frames()
		ok("no scroll of Haste: only a book's copy", _label_with("From your scroll") == null and _label_with("Copy it · ") != null)
		sh._close_pop()
		await _frames()
		a._ask_copy("Fireball", 3)
		await _frames()
		ok("a scroll of Fireball: offered with its DC, 13, and the gold", _label("From your scroll · DC 13, 150 gp") != null and _label_with("used up either way") != null, _labels(root).map(func(l): return str(l.text)).filter(func(x): return x.contains("scroll")))
		sh._close_pop()
		for i in 40:
			var had := int(Play.item(me, sid).quantity)
			if had <= 1 or (names[true] != "" and names[false] != ""):
				break
			seed(i)
			await a._copy_scroll("Fireball", 3, sid)
			var won: bool = load("res://core/spell_list.gd").have(me, "Wizard").has("fireball")
			names[won] = "scrolls %d, gold %d" % [had - int(Play.item(me, sid).quantity), 1000 - int(me.currency.gp)]
			if won:
				a._undo("Fireball")
				ok("…undone: the gold and the scroll are back", int(me.currency.gp) == 1000 and int(Play.item(me, sid).quantity) == had, [me.currency, Play.item(me, sid).quantity])
		ok("copied: a scroll and 150 gp", names[true] == "scrolls 1, gold 150", names)
		ok("failed: the scroll is gone all the same, the gold isn't", names[false] == "scrolls 1, gold 0", names)
	strip.queue_free()
	sh.queue_free()
	await _frames()
	net.role = ""
	net.fight = {}

# ---------- a switch's time in all, its wait, a second use (2026-12-28) ----------

# The clock at e (on: the DM uses it), as a device's look at it does (core/table_net.gd _clock_tick).
func _at(ch: Dictionary, e: int, on := true, fighting := false) -> Array:
	var c := {"id": "k", "e": e, "off": 0, "on": on, "u": 0}
	Clock.time_back(ch, c)
	return Clock.run_out(ch, c, fighting).map(func(r): return str(r.name))

func _time_in_all() -> void:
	for y in ["2014", "2024"]:
		# Boots of Speed: 10 minutes in all.
		var c := hero("Fighter", 5, [], y)
		var id := add(c, "Boots of Speed")
		var it = Play.item(c, id)
		var e: Dictionary = ItemPlay.switches(c)[0].e
		var left := func() -> int: return ItemPlay.time_left(c, id, e)
		var row := func() -> Dictionary: return Bonus.options(c, Rules.compute(c)).filter(func(x): return str(x.get("item", "")) == id)[0]
		ok(y + " Boots of Speed: 10 minutes, nothing said before they're used", left.call() == 600 and str(row.call().note) == "" and row.call().ok)
		_at(c, 100, false, true)
		ItemPlay.set_switch(c, it, true, "f", 1)
		_at(c, 100, false, true)
		_at(c, 118, false, true)
		ok("…3 rounds of a fight: 18 seconds, whether or not the DM uses the clock", left.call() == 582 and ItemPlay.time_line(c, ItemPlay.records(c)[0]) == "10m left", [left.call(), ItemPlay.records(c)])
		ItemPlay.set_switch(c, it, false, "f", 4)
		ok("…off: those are used", left.call() == 582 and ItemPlay.records(c).is_empty(), c.state)
		_at(c, 400, false, true)
		ok("…and no more while they're off", left.call() == 582)
		ItemPlay.set_switch(c, it, true, "f", 5)
		ok("…on again: from there", left.call() == 582, left.call())
		_at(c, 400)
		_at(c, 700)
		ok("…5 of the DM's minutes on", left.call() == 282 and str(row.call().note) == "5m left of its 10 minutes.", [left.call(), row.call()])
		Play.set_equipped(c, id, false)
		ItemPlay.prune(c, "")
		Play.set_equipped(c, id, true)
		ok("…in the pack: off, its time used all the same", left.call() == 282 and not ItemPlay.is_on(c, id), c.state)
		ItemPlay.set_switch(c, it, true)
		_at(c, 1000)
		ok("…the clock ends them when their time is up", _at(c, 1282) == ["Boots of Speed"] and left.call() == 0 and not ItemPlay.is_on(c, id), c.state)
		var said := ItemPlay.set_switch(c, it, true)
		ok("…then no more: it says why, and the turn's button is grey", said == "No time left: its 10 minutes are used up. A long rest brings them back." and not ItemPlay.is_on(c, id) and not row.call().ok and str(row.call().note) == said, [said, row.call()])
		_at(c, 1200)
		ok("…the DM takes time back: on, with what they had", ItemPlay.is_on(c, id) and left.call() == 82, [left.call(), c.state])
		_at(c, 1300)
		ok("…and up again", left.call() == 0 and not ItemPlay.is_on(c, id), c.state)
		Play.short_rest(c)
		ok("…not back with a short rest", left.call() == 0)
		Play.long_rest(c)
		ok("…a long rest brings all of it", left.call() == 600 and not c.state.has("itemTime"), c.state)

		# Wings of Flying: once folded, not for 1d12 hours.
		var w := hero("Fighter", 5, [], y)
		var wid := add(w, "Wings of Flying")
		var wings = Play.item(w, wid)
		var hours := {}
		for k in 200:
			ItemPlay.set_switch(w, wings, true, "f", 1)
			ItemPlay.set_switch(w, wings, false, "f", 2)
			hours[int(ItemPlay.waiting(w, wid).hours)] = true
			ItemPlay.end(w, "wait:" + wid)
		var all := hours.keys()
		all.sort()
		ok(y + " Wings of Flying folded: 1d12 hours", all == range(1, 13), all)
		ItemPlay.set_switch(w, wings, true)
		ItemPlay.set_switch(w, wings, false)
		ok("…a slip out of a fight, off again at once: no wait", ItemPlay.waiting(w, wid).is_empty() and ItemPlay.switch_no(w, wid, ItemPlay.switches(w)[0].e) == "")
		ItemPlay.set_switch(w, wings, true, "f", 1)
		ItemPlay.set_switch(w, wings, false, "f", 2)
		ItemPlay.waiting(w, wid)["hours"] = 10.0
		said = ItemPlay.set_switch(w, wings, true, "f", 3)
		ok("…asked for sooner: not yet, and why", said.begins_with("Not yet: it needs 1d12 hours after each use (10 hours") and not ItemPlay.is_on(w, wid), said)
		Play.short_rest(w)
		ok("…a short rest is an hour of it", float(ItemPlay.waiting(w, wid).hours) == 9.0, ItemPlay.waiting(w, wid))
		Play.long_rest(w)
		ok("…a long one 8", float(ItemPlay.waiting(w, wid).hours) == 1.0, ItemPlay.waiting(w, wid))
		Play.short_rest(w)
		ok("…then they spread again", ItemPlay.waiting(w, wid).is_empty() and ItemPlay.set_switch(w, wings, true, "f", 9) == "" and ItemPlay.is_on(w, wid))
		_at(w, 5000)
		_at(w, 5000 + 3600 + 600)  # the DM's step goes 10 minutes past their hour
		var wait: Dictionary = ItemPlay.waiting(w, wid)
		wait["hours"] = 3.0
		ok("…by the DM's clock: their hour up, the wait from then", not ItemPlay.is_on(w, wid) and _at(w, 5000 + 3600 * 4 - 60).is_empty() and _at(w, 5000 + 3600 * 4) == ["Wings of Flying (folded)"], w.state)
		ItemPlay.set_switch(w, wings, true, "f", 9)
		_at(w, 30000)
		_at(w, 30000 + 3600)
		_at(w, 30000 + 600)
		ok("…the DM takes time back: spread, and no wait", ItemPlay.is_on(w, wid) and ItemPlay.waiting(w, wid).is_empty(), w.state)

		# A Ring of X-ray Vision: again before a long rest, a DC 15 CON save or a level of exhaustion.
		var got := {"saved": 0, "tired": 0, "wrong": []}
		for k in 60:
			var x := hero("Fighter", 5, [], y)
			var rid := add(x, "Ring of X-ray Vision")
			var ring = Play.item(x, rid)
			var first := ItemPlay.set_switch(x, ring, true, "f", 1)
			ItemPlay.set_switch(x, ring, false, "f", 2)
			var note := ItemPlay.switch_note(x, rid, ItemPlay.switches(x)[0].e)
			said = ItemPlay.set_switch(x, ring, true, "f", 3)
			var bad: bool = said.contains("failed")
			got["tired" if bad else "saved"] += 1
			if first != "" or not note.contains("DC 15 CON save") or not said.contains("vs DC 15") or Play.exhaustion(x) != (1 if bad else 0) or not ItemPlay.is_on(x, rid):
				got.wrong.append([first, note, said, Play.exhaustion(x)])
			ItemPlay.set_switch(x, ring, false, "f", 3, true)
			if Play.exhaustion(x) != 0 or int(x.state.itemTime[rid]) != 1:
				got.wrong.append(["the Undo", said, x.state])
			Play.long_rest(x)
			if ItemPlay.set_switch(x, ring, true, "f", 1) != "":
				got.wrong.append(["after a long rest", x.state])
		ok(y + " Ring of X-ray Vision: free once, then a DC 15 CON save or exhaustion; the Undo takes it back, a long rest frees it", got.wrong.is_empty() and got.saved > 5 and got.tired > 5, [got.saved, got.tired, got.wrong.slice(0, 2)])

	# 2014's Winged Boots: 4 hours, a minute a flight at least, 2 hours back.
	var b := hero("Fighter", 5, [], "2014")
	var bid := add(b, "Winged Boots")
	var boots = Play.item(b, bid)
	var be: Dictionary = ItemPlay.switches(b)[0].e
	ItemPlay.set_switch(b, boots, true, "f", 1)
	ItemPlay.set_switch(b, boots, false, "f", 1)
	ok("2014 Winged Boots: a short flight takes a minute of the 4 hours", ItemPlay.time_left(b, bid, be) == 4 * 3600 - 60, b.state)
	ItemPlay.set_switch(b, boots, true)
	_at(b, 0)
	_at(b, 3 * 3600)
	ItemPlay.records(b)[0]["at"] = 0
	ItemPlay.set_switch(b, boots, false)
	ok("…3 hours by the DM's clock", ItemPlay.time_left(b, bid, be) == 3600 - 60, b.state)
	Play.long_rest(b)
	ok("…a long rest brings 2 hours back", ItemPlay.time_left(b, bid, be) == 3 * 3600 - 60, b.state)
	Play.long_rest(b)
	ok("…no more than the 4", ItemPlay.time_left(b, bid, be) == 4 * 3600, b.state)
	b.items.clear()
	b.state["itemTime"] = {bid: 50}
	Play.long_rest(b)
	ok("…boots given away: forgotten", not b.state.has("itemTime"))

# The same at the table: the turn's list, its Undo, the Status card, and a fight's rounds.
func _time_in_all_table() -> void:
	var net = Net.get_net(self)
	var me := hero("Fighter", 5, [], "2024")
	var bid := add(me, "Boots of Speed")
	var wid := add(me, "Wings of Flying")
	table_of(net, me)
	net.lock_off = true
	net.clock = {"id": "k", "e": 600, "off": 0, "on": false, "u": 0, "undo": 0, "tag": "", "at": 0}
	net._clock_anchor(net.fight)
	while str(net.fight.cur) != "eri":
		Fight.next(net.fight)
	var sh = load("res://ui/sheet.gd").new().setup(me)
	root.add_child(sh)
	await _frames()
	var strip = load("res://ui/turn_ui.gd").new()
	root.add_child(strip)
	strip.set_character(me, "obsidian")
	strip.active = true
	strip.net = net
	await _frames()
	var boots: Dictionary = ItemPlay.switches(me).filter(func(w): return str(w.id) == bid)[0].e
	strip.through_turn("item", bid, true)
	await _frames()
	ok("the boots on, by the turn's bonus action", ItemPlay.is_on(me, bid) and net.my_turn().get("bonus", false) == true, net.my_turn())
	net._clock_tick()
	var r0 := int(net.fight.round)
	while int(net.fight.round) < r0 + 2 or str(net.fight.cur) != "eri":
		Fight.next(net.fight)
	net._clock_tick()
	ok("…2 rounds later: 12 seconds used", ItemPlay.time_left(me, bid, boots) == 588, [ItemPlay.time_left(me, bid, boots), me.state])
	net.turn = {}
	strip.through_turn("item", wid, true)
	await _frames()
	ok("the wings spread, by the action", ItemPlay.is_on(me, wid) and net.my_turn().get("action", false) == true)
	strip._bonus_undo("act_undo")
	await _frames()
	ok("…\"Not used after all\": folded, and no wait", not ItemPlay.is_on(me, wid) and ItemPlay.waiting(me, wid).is_empty() and not net.my_turn().get("action", false), me.state)
	strip.through_turn("item", wid, true)
	net.turn = {}
	strip.through_turn("item", wid, false)
	await _frames()
	ok("…folded away: the wait begins", not ItemPlay.is_on(me, wid) and not ItemPlay.waiting(me, wid).is_empty())
	strip._bonus_undo("act_undo")
	await _frames()
	ok("…not after all: spread again, no wait", ItemPlay.is_on(me, wid) and ItemPlay.waiting(me, wid).is_empty(), me.state)
	net.turn = {}
	ItemPlay.set_switch(me, Play.item(me, wid), false, str(net.fight.get("id", "")), 1)
	strip.through_turn("item", wid, true)
	await _frames()
	ok("…tapped while they wait: no action used", not ItemPlay.is_on(me, wid) and not net.my_turn().get("action", false), net.my_turn())
	var v := VBoxContainer.new()
	root.add_child(v)
	sh._fill_status_menu(v)
	await _frames()
	ok("the Status card: the boots' time left, and how long the wings wait", _label("Boots of Speed · 10m left") != null and _label_with("Wings of Flying · not for ") != null, _labels(v).map(func(l): return str(l.text)))
	tap(_up(_label_with("Wings of Flying · not for ")))
	await _frames()
	ok("…a tap on the wings says it, with End it", _label("End it") != null and _label_with("can't be used again until this is over") != null)
	tap(_up(_label("End it")))
	await _frames()
	ok("…ended by hand: they can be spread", ItemPlay.waiting(me, wid).is_empty())
	v.queue_free()
	strip.queue_free()
	sh.queue_free()
	await _frames()
	net.role = ""
	net.fight = {}
	net.clock = {}
