# Claude Duet's list of 2026-12-29 (numbers as there): 30, a plan's feat and its +1; 31, what a rest ends of an item that's on;
# 34, gear merged into a beast's shape; 35, 37, 38, 40, what a magic item is worth, weighs, and the classes' words; 36, a 2014
# bard's secret cantrip; 39, a 2024 steed whose rider dies. With tests/charge_check.gd's helpers. Through tests/all.sh
# (duet_1229d): its own settings. -- OUT_DIR
extends "res://tests/charge_check.gd"

const ItemPlay := preload("res://core/item_play.gd")
const ItemRules := preload("res://core/item_rules.gd")
const Spells := preload("res://core/srd_spells.gd")
const Steed := preload("res://core/steed.gd")
const Build := preload("res://core/build_plan.gd")
const SpellList := preload("res://core/spell_list.gd")
const SRD := preload("res://core/srd_items.gd")
const LevelUp := preload("res://core/level_up.gd")
const OF_THESE := 41

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	out = args[0] if args.size() else "/tmp"
	_feat()
	_rests()
	_merged()
	_worth()
	_words24()
	_secret()
	await _table()
	await _died()
	mv.queue_free()
	await _frames()
	net.fight = {}
	net.role = ""
	await _frames()
	if ran != OF_THESE:
		print("FAIL %d checks ran, not %d: one crashed on the way (or OF_THESE is old)" % [ran, OF_THESE])
		failed += 1
	print("duet_1229d: %d failed" % failed)
	quit(1 if failed else 0)

# ---------- 30 ----------

func planned(cls: String, feat: String, up := {}, year := "2024") -> Dictionary:
	var at := {"class": cls, "feat": feat}
	if up.size():
		at["up"] = up
	var raw := {"species": "Human", "year": year, "scores": {"str": 15, "dex": 14, "con": 13, "int": 8, "wis": 12, "cha": 10}, "levels": [cls, cls, cls, at]}
	return Maker.make(Build.choices(Build.clean(raw).build, {"name": "Oren", "id": "f", "level": 4}))

func _feat() -> void:
	var score := func(c: Dictionary, a: String) -> int: return int(Rules.compute(c).abilities[a].score)
	var none := planned("Fighter", "Alert")
	var c := planned("Fighter", "Grappler")
	ok("30: the plan's Grappler is on the sheet", c.features.any(func(f): return str(f.name).begins_with("Grappler")), c.features.map(func(f): return f.name))
	ok("…its +1 on Strength, which a Fighter uses most", score.call(c, "str") == score.call(none, "str") + 1 and score.call(c, "dex") == score.call(none, "dex"), [score.call(c, "str"), score.call(none, "str")])
	var d := planned("Fighter", "Grappler", {"dex": 1})
	ok("…where the plan says, when it says", score.call(d, "dex") == score.call(none, "dex") + 1 and score.call(d, "str") == score.call(none, "str"), [score.call(d, "dex"), score.call(d, "str")])
	var w := planned("Wizard", "Grappler")
	ok("…a Wizard's: only Strength or Dexterity, as the feat says", score.call(w, "int") == score.call(planned("Wizard", "Alert"), "int"), score.call(w, "int"))

# ---------- 31 ----------

func _rests() -> void:
	for y in ["2014", "2024"]:
		var bow := {"id": "ob", "name": "Oathbow", "equipped": true, "attuned": true, "requiresAttunement": true, "quantity": 1}
		var rod := {"id": "rd", "name": "Rod of Lordly Might", "equipped": true, "attuned": true, "requiresAttunement": true, "quantity": 1}
		var c := hero("Fighter", 9, [bow, rod], y)
		ItemPlay.set_switch(c, bow, true)
		ItemPlay.set_switch(c, rod, true)
		var on := func(n: String) -> bool: return ItemPlay.all_on(c).any(func(r): return str(r.name) == n)
		ok("31: %s: an enemy sworn, the rod an axe" % y, on.call("Oathbow") and on.call("Rod of Lordly Might"), ItemPlay.all_on(c))
		ItemPlay.rest(c, false)
		ItemPlay.rest(c, true)
		ok("…%s: the rod stays so through a short and a long rest" % y, on.call("Rod of Lordly Might"))
		for i in 6:
			ItemPlay.rest(c, true)
		ok("…%s: seven nights on, the enemy's still sworn" % y, on.call("Oathbow"))
		ItemPlay.rest(c, true)
		ok("…%s: the eighth ends it, not the rod's" % y, not on.call("Oathbow") and on.call("Rod of Lordly Might"), ItemPlay.all_on(c))
	var b := hero("Fighter", 9, [], "2024")
	ItemPlay.drink(b, {"id": "wb", "name": "Potion of Water Breathing", "quantity": 1})
	ItemPlay.rest(b, true)
	var after_one := ItemPlay.all_on(b).size()
	ItemPlay.rest(b, true)
	ok("…24 hours of Water Breathing: past one night, not two", after_one == 1 and ItemPlay.all_on(b).is_empty(), after_one)

# ---------- 34 ----------

func _merged() -> void:
	for y in ["2014", "2024"]:
		var plate := {"id": "pl", "name": "Plate", "equipped": true, "quantity": 1, "armor": {"type": "heavy", "ac": 18, "strength": 15, "stealthDisadvantage": true}}
		var cloak := {"id": "ck", "name": "Cloak of Protection", "modifiers": [{"type": "bonus", "subType": "saving-throws", "value": 1}, {"type": "bonus", "subType": "armor-class", "value": 1}], "equipped": true, "attuned": true, "requiresAttunement": true, "quantity": 1}
		var c := hero("Druid", 8, [plate, cloak], y)
		var sneak := func() -> Dictionary: return Rules.compute(c).skills.filter(func(x): return x.id == "stealth")[0]
		var will := func() -> int: return int(Rules.compute(c).saves.wis.total)
		var was: int = will.call()
		ok("34: %s: in plate, on two feet: loud, and not trained" % y, sneak.call().disFrom.size() == 2 and ItemRules.untrained(c, [], true) != "", sneak.call().disFrom)
		Play.take_shape(c, "wolf", "Wolf", 11)
		ok("…%s: as a wolf: neither" % y, sneak.call().disFrom.is_empty() and ItemRules.untrained(c, [], true) == "", sneak.call().disFrom)
		c.items.append({"id": "cd", "name": "Cloak of Displacement", "equipped": true, "attuned": true, "requiresAttunement": true, "quantity": 1})
		ok("…%s: nor is a Cloak of Displacement worn" % y, ItemRules.wearing(c, "Cloak of Displacement").is_empty())
		ok("…%s: the cloak's +1 is off its saves, as off its AC" % y, will.call() == was - 1, [was, will.call()])
		Play.leave_shape(c)
		ok("…%s: back again, all of it" % y, will.call() == was and sneak.call().disFrom.size() == 2)
	var a := hero("Druid", 8, [{"id": "am", "name": "Amulet of Health", "modifiers": [{"type": "set", "subType": "constitution-score", "value": 19}], "equipped": true, "attuned": true, "requiresAttunement": true, "quantity": 1}], "2024")
	var hp := int(Rules.compute(a).hitPoints.max)
	a.items[0].equipped = false
	var bare := int(Rules.compute(a).hitPoints.max)
	a.items[0].equipped = true
	Play.take_shape(a, "wolf", "Wolf", 0)
	ok("…an Amulet of Health's hit points stay", hp > bare and int(Rules.compute(a).hitPoints.max) == hp, [hp, Rules.compute(a).hitPoints.max])

# ---------- 35, 37, 38, 40 ----------

func _worth() -> void:
	var w := func(n: String) -> int: return SRD.worth(SRD.find(n, "2024").merged({"name": n}, true), "2024")
	ok("35: ten +1 arrows are worth an uncommon potion: 20 gp each", w.call("Ammunition, +1") == 20 and w.call("Ammunition, +2") == 200 and w.call("Ammunition of Dragon Slaying") == 2000,
		[w.call("Ammunition, +1"), w.call("Ammunition, +2"), w.call("Ammunition of Dragon Slaying")])
	ok("…an uncommon potion 200, an Arrow-Catching Shield no arrow", w.call("Potion of Healing (Greater)") == 200 and w.call("Arrow-Catching Shield") >= 4000, [w.call("Potion of Healing (Greater)"), w.call("Arrow-Catching Shield")])
	ok("37: Adamantine Armor (Plate): 400 and the plate's 1,500", w.call("Adamantine Armor (Plate)") == 1900, w.call("Adamantine Armor (Plate)"))
	ok("…(Half Plate) its own 750, (Breastplate) 400, (Studded Leather) 45", w.call("Adamantine Armor (Half Plate)") == 1150 and w.call("Adamantine Armor (Breastplate)") == 800 and w.call("Armor of Resistance (Studded Leather)") == 4045,
		[w.call("Adamantine Armor (Half Plate)"), w.call("Adamantine Armor (Breastplate)"), w.call("Armor of Resistance (Studded Leather)")])
	var darts: Array = SRD.all("2024").filter(func(e): return str(e.name).contains("Dart"))
	ok("38: 2024's magic Darts weigh a quarter pound", darts.size() >= 5 and darts.all(func(e): return float(e.get("weight", 0.25)) == 0.25), darts.map(func(e): return [e.name, e.get("weight")]))
	ok("40: a Potion of Giant Strength's rarity is its giant's", SRD.rarity_of({"name": "Potion of Giant Strength (Hill)"}, "2024") == "uncommon" and SRD.rarity_of({"name": "Potion of Giant Strength (Storm)"}, "2024") == "legendary"
		and SRD.rarity_of({"name": "Potion of Giant Strength"}, "2024") == "varies" and w.call("Potion of Giant Strength (Cloud)") == 20000, w.call("Potion of Giant Strength (Cloud)"))

func _words24() -> void:
	var d: Dictionary = LevelUp.data("2024").classes
	var land := str(d.Druid.subclasses["Circle of the Land"]["3"][0].text)
	ok("40: the Land's own cantrips, and Sleep", land.contains("Fog Cloud, Hold Person, Ray of Frost") and land.contains("Misty Step, Shocking Grasp, Sleep"), land)
	ok("…a Wizard's cantrips at 4 and 10", JSON.stringify(d.Wizard.levels[1]).contains("When you reach Wizard levels 4 and 10, you learn another Wizard cantrip"))
	ok("…Shield of Faith", JSON.stringify(d.Paladin.subclasses["Oath of Devotion"]).contains("Shield of Faith"))

# ---------- 36 ----------

func _secret() -> void:
	var mine := func(n: String, secret: bool) -> Dictionary:
		var x: Dictionary = Spells.find(n, "2014").duplicate(true).merged({"prepared": true, "source": "Bard", "ability": "cha", "uses": null}, true)
		x["added"] = {"how": "free", "secret": true} if secret else {"how": "free"}
		return x
	var c := hero("Bard", 10, [], "2014", {"spells": [mine.call("Vicious Mockery", false), mine.call("Fire Bolt", true), mine.call("Fireball", true)]})
	var got: Dictionary = SpellList.caster(c, "Bard")
	ok("36: Fire Bolt by Magical Secrets: one of the Spells Known, not of the cantrips", int(got.cantrips[0]) == 1 and int(got.spells[0]) == 2, [got.cantrips, got.spells])
	c.classes[0]["subclass"] = "College of Lore"
	got = SpellList.caster(c, "Bard")
	ok("…a Lore bard's first two aren't counted at all", int(got.cantrips[0]) == 1 and int(got.spells[0]) == 0 and int(got.free[0]) == 2, [got.cantrips, got.spells, got.free])

# ---------- 39 ----------

func _died() -> void:
	for y in ["2014", "2024"]:
		var me := hero("Paladin", 7, [], y)
		table_of(net, me)
		Steed.start(me, Steed.make(me, "warhorse", "Celestial", 4 if y == "2024" else 2, 6), "st1")
		var tick := func() -> bool:
			net._summon_at = -1000
			net._summon_tick()
			return Steed.of(me).is_empty()
		ok("39: %s: a steed beside its paladin" % y, not tick.call())
		me.state["damage"] = 999
		ok("…%s: down, not dead: it stays" % y, not tick.call())
		Play.set_death_saves(me, 0, 3)
		ok("…%s: dead: it %s" % [y, "stays" if y == "2014" else "goes too"], tick.call() == (y == "2024"), Steed.of(me))
		await _frames()
