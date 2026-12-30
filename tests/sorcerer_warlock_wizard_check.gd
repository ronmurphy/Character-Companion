# What the Sorcerer's, Warlock's and Wizard's features do in play (core/class_play.gd, core/engine.gd, core/effects.gd,
# core/spell_list.gd, core/maker.gd; SRD section 6, docs/srd/06-sorcerer-warlock-wizard.md).
# With tests/mastery_check.gd's table and helpers. Through tests/all.sh (sorcerer_warlock_wizard): its own settings. -- OUT_DIR
extends "res://tests/mastery_check.gd"

const ClassPlay := preload("res://core/class_play.gd")
const Effects := preload("res://core/effects.gd")
const Play := preload("res://core/play.gd")
const Bonus := preload("res://core/bonus.gd")
const SrdSpells := preload("res://core/srd_spells.gd")
const SpellList := preload("res://core/spell_list.gd")
const BuildPlan := preload("res://core/build_plan.gd")
const LevelUp := preload("res://core/level_up.gd")
const U := preload("res://core/util.gd")
const ALL_OF_THEM := 94

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	out = args[0] if args.size() else "/tmp"
	_once()
	_potent()
	_pact()
	_points()
	_slots()
	_made()
	_older()
	_lists()
	await _casts()
	await _blade()
	await _blessing()
	if ran != ALL_OF_THEM:
		print("FAIL %d checks ran, not %d: one crashed on the way (or ALL_OF_THEM is old)" % [ran, ALL_OF_THEM])
		failed += 1
	print("sorcerer_warlock_wizard: %d failed" % failed)
	quit(1 if failed else 0)

static func feats(names: Array) -> Array:
	return names.map(func(n): return {"name": n, "kind": "class"})

# A free-rules spell on the sheet, of a class.
static func spell(n: String, y: String, cn: String, ab := "cha", more := {}) -> Dictionary:
	var e: Dictionary = SrdSpells.find(n, y).duplicate(true)
	e.merge({"source": cn, "ability": ab, "prepared": true, "alwaysPrepared": false, "usesSlot": int(e.level) > 0, "uses": null}, true)
	return e

const HIGH := {"str": {"base": 8}, "dex": {"base": 14}, "con": {"base": 12}, "int": {"base": 18}, "wis": {"base": 10}, "cha": {"base": 18}}

static func caster(cls: String, lv: int, y: String, names: Array, spells: Array, more := {}) -> Dictionary:
	return hero(cls, lv, [], y, {"abilities": HIGH.duplicate(true), "features": feats(names), "spells": spells, "spellSlots": {"standard": [{"level": 1, "max": 4, "used": 0}, {"level": 2, "max": 3, "used": 0}, {"level": 3, "max": 3, "used": 0}]}}.merged(more, true))

func _dmg(c: Dictionary, k := 0) -> Dictionary:
	return Rules.compute(c).spells[k].computed.damage

func _once() -> void:
	var red := {"modifiers": [{"type": "resistance", "subType": "fire", "source": "Elemental Affinity"}]}
	var c := caster("Sorcerer", 6, "2024", ["Elemental Affinity"], [spell("Fireball", "2024", "Sorcerer"), spell("Ray of Frost", "2024", "Sorcerer")], red)
	ok("2024's Elemental Affinity: CHA on a fire spell", int(_dmg(c).get("once", 0)) == 4 and str(_dmg(c).text).begins_with("8d6+4"), _dmg(c))
	ok("…not on a cold one", not _dmg(c, 1).has("once"), _dmg(c, 1))
	c.modifiers = [{"type": "resistance", "subType": "fire", "source": "Class", "from": "Elemental Affinity"}]
	ok("…one from D&D Beyond says so in another place", ClassPlay.affinity(c) == "fire" and int(_dmg(c).get("once", 0)) == 4, _dmg(c))
	for how in [["Dragon Ancestor: Red", "class"], ["Red - Fire Damage", "Dragon Ancestor"]]:
		var d := caster("Sorcerer", 6, "2014", ["Elemental Affinity"], [spell("Fireball", "2014", "Sorcerer")])
		d.features.append({"name": how[0], "kind": "option", "source": how[1]})
		ok("2014's, from the dragon picked (%s)" % how[0], ClassPlay.affinity(d) == "fire" and int(_dmg(d).get("once", 0)) == 4, _dmg(d))
	var born := caster("Sorcerer", 6, "2014", ["Elemental Affinity"], [spell("Fireball", "2014", "Sorcerer")])
	born.features.append({"name": "Draconic Ancestry: Red", "kind": "species", "source": "Dragonborn"})
	ok("…a dragonborn's own ancestry isn't it", ClassPlay.affinity(born) == "")
	for y in ["2014", "2024"]:
		var w := caster("Wizard", 10, y, ["Empowered Evocation"], [spell("Fireball", y, "Wizard", "int"), spell("Fireball", y, "Sorcerer"), spell("Vampiric Touch", y, "Wizard", "int")])
		ok(y + "'s Empowered Evocation: INT on a wizard's evocation spell", int(_dmg(w).get("once", 0)) == 4 and str(_dmg(w).onceWhy) == "Empowered Evocation", _dmg(w))
		ok("…not a sorcerer's, nor another school's", not _dmg(w, 1).has("once") and not _dmg(w, 2).has("once"))
		w.spells[0]["item"] = {"key": "x"}
		ok("…a wand's too, of a spell on the wizard's list (the user's ruling, 2026-12-30)", int(_dmg(w).get("once", 0)) == 4, _dmg(w))

func _potent() -> void:
	var c14 := caster("Wizard", 6, "2014", ["Potent Cantrip"], [])
	var c24 := caster("Wizard", 3, "2024", ["Potent Cantrip"], [])
	var fb := spell("Fire Bolt", "2024", "Wizard", "int")
	ok("Potent Cantrip: a save made, both years", ClassPlay.potent_cantrip(c14, fb, "save") and ClassPlay.potent_cantrip(c24, fb, "save"))
	ok("…a miss, 2024 only", not ClassPlay.potent_cantrip(c14, fb, "miss") and ClassPlay.potent_cantrip(c24, fb, "miss"))
	ok("…only a cantrip, only an evoker's", not ClassPlay.potent_cantrip(c24, spell("Fireball", "2024", "Wizard"), "miss") and not ClassPlay.potent_cantrip(caster("Wizard", 3, "2024", [], []), fb, "miss"))

func _blade_hero(y: String, names: Array, more := {}) -> Dictionary:
	var c := caster("Warlock", 12, y, ["Pact of the Blade"] + names, [], {"spellSlots": {"pact": {"max": 3, "used": 0, "level": 5}}, "modifiers": []}.merged(more, true))
	c.items = [weapon("Longbow", "1d8", "Piercing", ["Two-Handed"], {"attack": "ranged"}), weapon("Longsword", "1d8", "Slashing"), weapon("Mace", "1d6", "Bludgeoning")]
	return c

func _pact() -> void:
	var c := _blade_hero("2024", ["Lifedrinker", "Eldritch Smite"])
	var a := atk(c, "Longsword")
	ok("2024's pact weapon: proficient, CHA to hit and damage", a.get("pact", false) and int(a.toHit) == 4 + 4 and str(a.damage).begins_with("1d8+4") and str(a.ab) == "cha", a)
	ok("…the first melee weapon only", not atk(c, "Longbow").has("pact") and not atk(c, "Mace").has("pact"), atk(c, "Mace"))
	var o := atk(_blade_hero("2014", []), "Longsword")
	ok("2014's: proficient, STR all the same", o.get("pact", false) and int(o.toHit) == -1 + 4 and str(o.ab) == "str", o)
	ok("without Pact of the Blade nothing", not atk(caster("Warlock", 5, "2024", [], [], {"items": [weapon("Longsword", "1d8", "Slashing")]}), "Longsword").has("pact"))
	ok("Lifedrinker: 2024 1d6 of a type picked, 2014 CHA necrotic", ClassPlay.lifedrinker(c, a).dice == "1d6" and ClassPlay.lifedrinker(_blade_hero("2014", ["Lifedrinker"]), o) == {"n": 4, "type": "necrotic"})
	ok("…only the pact weapon", ClassPlay.lifedrinker(c, atk(c, "Mace")) == {})
	ok("Eldritch Smite: 1d8 and 1d8 a slot level, 2024 only", str(ClassPlay.eldritch_smite(c, a).get("dice", "")) == "6d8" and ClassPlay.eldritch_smite(_blade_hero("2014", ["Eldritch Smite"]), o) == {})
	c.spellSlots.pact.used = 3
	ok("…not without a slot", ClassPlay.eldritch_smite(c, a) == {})

func _sorc(y: String, lv: int, names: Array, used: int, more := []) -> Dictionary:
	return caster("Sorcerer", lv, y, names, [], {"speeds": {"walk": 30}, "resources": [{"name": "Sorcery Points", "max": lv, "used": used, "reset": "long"}] + more})

func _left(c: Dictionary, n: String) -> int:
	for r in c.resources:
		if r.name == n:
			return int(r.max) - int(r.used)
	return -1

func _points() -> void:
	var once := func() -> Array: return [{"name": "Sorcerous Restoration", "max": 1, "used": 0, "reset": "long"}]
	var c := _sorc("2024", 10, ["Sorcerous Restoration"], 7, once.call())
	var got: Array = Play.short_rest(c)
	ok("2024's Sorcerous Restoration: half the level back on a short rest", _left(c, "Sorcery Points") == 8 and got == ["Sorcerous Restoration: 5 sorcery points back"], got)
	Play.set_used(c, str(Play.trackers(c).filter(func(t): return t.name == "Sorcery Points")[0].key), 9)
	Play.short_rest(c)
	ok("…once a long rest", _left(c, "Sorcery Points") == 1)
	var few := _sorc("2024", 10, ["Sorcerous Restoration"], 4, once.call())
	Play.short_rest(few)
	ok("…kept while less than that is spent", _left(few, "Sorcery Points") == 6 and _left(few, "Sorcerous Restoration") == 1)
	var old := _sorc("2014", 20, ["Sorcerous Restoration"], 9)
	Play.short_rest(old)
	Play.short_rest(old)
	ok("2014's: 4 each short rest", _left(old, "Sorcery Points") == 19, old.resources)
	# Dragon Wings.
	var w := _sorc("2024", 14, ["Dragon Wings"], 0, [{"name": "Dragon Wings", "max": 1, "used": 0, "reset": "long"}])
	var fly := func(ch: Dictionary) -> int:
		for sp in Rules.compute(ch).speeds:
			if sp.type == "fly":
				return int(sp.value)
		return 0
	ok("Dragon Wings: no wings, no flying", fly.call(w) == 0)
	Effects.set_on(w, "Dragon Wings", true)
	ok("…2024: 60 ft, its use spent", fly.call(w) == 60 and _left(w, "Dragon Wings") == 0, [fly.call(w), w.resources])
	Effects.set_on(w, "Dragon Wings", false)
	var row := {}
	for e in Bonus.options(w, Rules.compute(w)):
		if e.name == "Dragon Wings":
			row = e
	ok("…again for 3 sorcery points", row.get("ok", false) and str(row.note).contains("3 sorcery points"), row)
	Effects.set_on(w, "Dragon Wings", true)
	ok("…spent", _left(w, "Sorcery Points") == 11 and Effects.is_on(w, "Dragon Wings"), w.resources)
	var w14 := _sorc("2014", 14, ["Dragon Wings"], 0)
	Effects.set_on(w14, "Dragon Wings", true)
	ok("2014's: as fast as they walk, no uses, no points", fly.call(w14) == 30 and _left(w14, "Sorcery Points") == 14, fly.call(w14))
	Effects.set_on(w14, "Dragon Wings", true, "f", 1)
	Effects.prune(w14, "f", 5000)
	ok("…until they put them away", Effects.is_on(w14, "Dragon Wings"))

func _slots() -> void:
	var lock := func(y: String, lv: int, names: Array, res: String, most: int, used: int) -> Dictionary:
		return caster("Warlock", lv, y, names, [], {"spellSlots": {"pact": {"max": most, "used": used, "level": 5}}, "resources": [{"name": res, "max": 1, "used": 0, "reset": "long"}]})
	var c: Dictionary = lock.call("2024", 11, ["Magical Cunning"], "Magical Cunning", 3, 3)
	var said := ClassPlay.cunning_go(c)
	ok("Magical Cunning: half the pact slots, rounded up", int(c.spellSlots.pact.used) == 1 and said.begins_with("2 pact slots back"), [c.spellSlots, said])
	ok("…once a long rest", ClassPlay.cunning(c) == {})
	c = lock.call("2024", 20, ["Magical Cunning", "Eldritch Master"], "Magical Cunning", 4, 4)
	ClassPlay.cunning_go(c)
	ok("2024's Eldritch Master: all of them", int(c.spellSlots.pact.used) == 0)
	c = lock.call("2014", 20, ["Eldritch Master"], "Eldritch Master", 4, 3)
	ClassPlay.cunning_go(c)
	ok("2014's: all of them", int(c.spellSlots.pact.used) == 0 and _left(c, "Eldritch Master") == 0)
	ok("nothing spent: not offered", ClassPlay.cunning(lock.call("2024", 5, [], "Magical Cunning", 2, 0)) == {})
	# Fiendish Resilience.
	for y in ["2014", "2024"]:
		var f := caster("Warlock", 10, y, ["Fiendish Resilience"], [])
		var none: Array = Rules.compute(f).defenses.resistances
		f.state["resilience"] = "cold"
		ok(y + "'s Fiendish Resilience: resists the type picked", none == [] and Rules.compute(f).defenses.resistances == ["Cold"] and int(Play.after_defenses(f, 11, "cold")[0]) == 5, Rules.compute(f).defenses.resistances)

func _up_to(y: String, cn: String, sub: String, to: int, picks := {}) -> Dictionary:
	var c: Dictionary = Maker.make({"year": y, "class": cn, "picks": picks.get(1, {})})
	for i in to - 1:
		Maker.level(c, {"class": cn, "sub": sub, "picks": picks.get(i + 2, {})})
	return c

func _made() -> void:
	var res := func(c: Dictionary, n: String) -> Dictionary:
		for t in Play.trackers(c):
			if t.name == n:
				return t
		return {}
	var s14 := _up_to("2014", "Sorcerer", "Draconic", 6, {1: {"dragon": ["Blue"]}})
	ok("a 2014 draconic sorcerer picks a dragon at 1", s14.features.any(func(f): return f.name == "Dragon Ancestor: Blue") and ClassPlay.affinity(s14) == "lightning", s14.features.map(func(f): return f.name))
	ok("…asked: ten of them, by name and damage", Maker.hunter_due(s14) == [] and Maker._dragons().size() == 10 and str(Maker._dragons()[1].name) == "Blue (lightning)")
	ok("…a build's own words find it", BuildPlan._pick("2014", "Sorcerer", "dragon", "a gold dragon") == "Gold" and BuildPlan._pick("2014", "Sorcerer", "dragon", "purple") == "")
	var s24 := _up_to("2024", "Sorcerer", "Draconic Sorcery", 14)
	ok("2024's sorcerer 14: Sorcerous Restoration and Dragon Wings counted", int(res.call(s24, "Sorcerous Restoration").get("max", 0)) == 1 and int(res.call(s24, "Dragon Wings").get("max", 0)) == 1)
	ok("…its affinity from the resistance picked at 6", ClassPlay.affinity(s24) != "" and ClassPlay.affinity(s24).capitalize() in Rules.compute(s24).defenses.resistances)
	var w14 := _up_to("2014", "Warlock", "Fiend", 20)
	var w24 := _up_to("2024", "Warlock", "Fiend Patron", 14)
	var cha := maxi(1, int(Rules.compute(w24).abilities.cha.mod))
	ok("Dark One's Own Luck: 2014 once a short rest, 2024 CHA times", int(res.call(w14, "Dark One's Own Luck").get("max", 0)) == 1 and int(res.call(w24, "Dark One's Own Luck").get("max", 0)) == cha, res.call(w24, "Dark One's Own Luck"))
	ok("Hurl Through Hell and 2014's Eldritch Master counted", [res.call(w14, "Hurl Through Hell"), res.call(w24, "Hurl Through Hell"), res.call(w14, "Eldritch Master")].all(func(t): return int(t.get("max", 0)) == 1))

# Made before 2026-12-25.
func _older() -> void:
	var c := _up_to("2014", "Warlock", "Fiend", 14)
	var gone := ["Dark One's Own Luck", "Hurl Through Hell"]
	c.resources = c.resources.filter(func(r): return not r.name in gone)
	for r in c.levelUps:
		r["new_res"] = U.ag(r, "new_res").filter(func(f): return not f.name in gone)
	ok("an older Fiend's counters come, once", Maker.catch_up(c) == 2 and Maker.catch_up(c) == 0 and gone.all(func(n): return _left(c, n) == 1), c.resources)
	var s := _up_to("2014", "Sorcerer", "Draconic", 6)
	s.features = s.features.filter(func(f): return not f.name.begins_with("Dragon Ancestor: "))
	var due: Array = Maker.hunter_due(s)
	ok("an older draconic sorcerer is asked their dragon", due.size() == 1 and str(due[0].name) == "Dragon Ancestor" and due[0].from.size() == 10, due)
	Maker.hunter_take(s, due[0], "White")
	ok("…and it's in play", ClassPlay.affinity(s) == "cold" and Maker.hunter_due(s) == [])

func _lists() -> void:
	var fiend := caster("Warlock", 5, "2014", [], [], {"classes": [{"name": "Warlock", "level": 5, "hitDie": 8, "subclass": "The Fiend"}]})
	var names := func(ch: Dictionary, cn: String) -> Array: return SpellList.choices(ch, cn).map(func(e): return e.name)
	ok("2014's Fiend: Fireball on the warlock's list, not marked another class's", SpellList.choices(fiend, "Warlock").any(func(e): return e.name == "Fireball" and not e.secret))
	ok("…learned as any other", SpellList.add(fiend, "Warlock", "Fireball").ok and not U.dg(fiend.spells[0], "added").has("secret"), fiend.spells)
	ok("…another patron's hasn't it", not "Fireball" in names.call(caster("Warlock", 5, "2014", [], []), "Warlock"))
	var wiz := func(sub: String, lv: int, y := "2024") -> int:
		return int(SpellList.caster(caster("Wizard", lv, y, [], [], {"classes": [{"name": "Wizard", "level": lv, "hitDie": 6, "subclass": sub}]}), "Wizard").spells[1])
	ok("2024's Evocation Savant: two more in the book at 3, one more at 5, 7, …", [3, 4, 5, 7, 17].map(func(l): return wiz.call("Evoker", l) - wiz.call("", l)) == [2, 2, 3, 4, 9], [3, 4, 5, 7, 17].map(func(l): return wiz.call("Evoker", l) - wiz.call("", l)))
	ok("…not 2014's", wiz.call("School of Evocation", 5, "2014") == wiz.call("", 5, "2014"))
	var made := _up_to("2024", "Wizard", "Evoker", 7)
	var evo: int = made.spells.filter(func(x): return x.source == "Wizard" and int(x.level) > 0 and str(x.school).to_lower() == "evocation").size()
	ok("…a made one's are evocation spells", evo >= 4 and int(SpellList.caster(made, "Wizard").spells[0]) == 6 + 2 * 6 + 4, [evo, SpellList.caster(made, "Wizard").spells])
	var bookish := caster("Wizard", 3, "2024", [], [], {"classes": [{"name": "Wizard", "level": 3, "hitDie": 6, "subclass": "Evoker"}],
		"made": {"spells": ["Alarm", "Charm Person", "Detect Magic", "Feather Fall", "Find Familiar", "Fog Cloud", "Grease", "Jump", "Longstrider", "Mage Armor", "Shield", "Sleep", "Unseen Servant", "Invisibility", "Misty Step", "Web"]}})
	Maker.fill_spells(bookish)
	ok("…two of them, whatever else the player wants", bookish.spells.filter(func(x): return int(x.level) > 0 and str(x.school).to_lower() == "evocation").size() == 2 and int(SpellList.caster(bookish, "Wizard").spells[0]) == 12, bookish.spells.map(func(x): return x.name))
	var ev := caster("Wizard", 5, "2014", ["Evocation Savant"], [], {"currency": {"gp": 100}})
	ok("2014's: an evocation spell copied for half", SpellList.add(ev, "Wizard", "Fireball", "copied").ok and int(ev.currency.gp) == 25, ev.currency)
	ok("…another school's in full", not SpellList.copy_half(ev, "Haste") and SpellList.copy_cost(3) == {"gp": 150, "hours": 6} and SpellList.copy_cost(3, true) == {"gp": 75, "hours": 3})

func _shown(net, c: Dictionary) -> Control:
	table_of(net, c)
	net.lock_off = true
	var sh = load("res://ui/sheet.gd").new().setup(c)
	root.add_child(sh)
	await _frames()
	return sh

func _casts() -> void:
	var net = load("res://core/table_net.gd").get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	# Scorching Ray: the modifier once, however many rays.
	var red := {"modifiers": [{"type": "resistance", "subType": "fire", "source": "Elemental Affinity"}]}
	var c := caster("Sorcerer", 6, "2024", ["Elemental Affinity"], [spell("Scorching Ray", "2024", "Sorcerer")], red)
	var sh = await _shown(net, c)
	for k in [2, 3]:
		net.ch.maps[0].tokens[k].hp = 0  # one foe up, so nobody's asked where each ray goes (spells_two has that)
	var worst := 0
	var four := 0
	for i in 12:
		seed(i)
		c.spellSlots.standard[1].used = 0
		net.turn = {}
		net._out.clear()
		await sh._cast(0, 2)
		await _frames(2)
		var l: Array = attacks_in(sent(net))
		var with: int = l.filter(func(r): return str(r.get("rolls", "")).contains("Elemental Affinity")).size()
		worst = maxi(worst, with)
		if l.size() and with == 1:
			four += 1
	ok("Scorching Ray: Elemental Affinity on one ray of each casting", worst == 1 and four >= 10, [worst, four])
	sh.queue_free()
	await _frames()
	# A 2024 evoker's Fire Bolt that misses.
	var w := caster("Wizard", 3, "2024", ["Potent Cantrip"], [spell("Fire Bolt", "2024", "Wizard", "int")])
	sh = await _shown(net, w)
	for how in ["rail", "cast"]:
		var one := {}
		var other := {}
		for i in 200:
			if not one.is_empty() and not other.is_empty():
				break
			seed(i)
			net.turn = {}
			net._out.clear()
			if how == "rail":
				await sh.rail_attack(atk(w, "Fire Bolt"))
			else:
				await sh._cast(0, -1)
			for r in attacks_in(sent(net)):
				if r.get("nat1", false):
					one = r
				else:
					other = r
		ok("Potent Cantrip (%s): a natural 1 goes to the DM too, for half" % how, one.get("miss_half", false) == true and int(one.get("dmg", 0)) >= 1, one)
		ok("…and any roll says a miss is half", other.get("miss_half", false) == true, other)
	# (With no table it's half too, on the toast.)
	net.role = ""
	net.fight = {}
	var half_said := false
	for i in 200:
		seed(i)
		await sh.rail_attack(atk(w, "Fire Bolt"))
		if int(sh._last_d20.get("d", 0)) == 1:
			await _frames(2)
			half_said = _label_with("deals half of it (Potent Cantrip)") != null
			break
	ok("…a natural 1 away from a table too", half_said)
	sh.queue_free()
	await _frames()
	# The type picked at the cast goes with the damage that comes later (the review, 2026-12-25).
	c = caster("Sorcerer", 9, "2024", ["Elemental Affinity"], [spell("Dragon's Breath", "2024", "Sorcerer"), spell("Fire Shield", "2024", "Sorcerer"), spell("Sorcerous Burst", "2024", "Sorcerer"), spell("Acid Splash", "2024", "Sorcerer")], red)
	sh = await _shown(net, c)
	c.spells[0]["lastType"] = "fire"
	c.spells[1]["lastType"] = "cold"
	ok("Dragon's Breath cast with fire: its later damage has CHA, with acid it hasn't", int(sh._as_cast(0).computed.damage.get("once", 0)) == 4, sh._as_cast(0).computed.damage)
	ok("…Fire Shield cast with cold: not", int(sh._as_cast(1).computed.damage.get("once", 0)) == 0, sh._as_cast(1).computed.damage)
	ok("…and the sheet's own numbers stay as they are", not is_same(sh._as_cast(0), sh.s.spells[0]))
	# Sorcerous Burst from the Attacks list asks its type, as its cast does.
	for typ in ["Fire", "Cold"]:
		var burst := {}
		for i in 40:
			seed(i)
			net.turn = {}
			net._out.clear()
			sh.rail_attack(atk(c, "Sorcerous Burst"))
			await _frames(4)
			tap(_up(_label_with(typ)))
			await _frames(8)
			var sent_: Array = attacks_in(sent(net))
			if sent_.size() and not sent_[0].get("nat1", false):
				burst = sent_[0]
				break
		ok("Sorcerous Burst on the rail asks: %s" % typ, str(burst.get("type", "")).to_lower() == typ.to_lower() and (str(burst.get("rolls", "")).contains("+ 4") or str(burst.get("rolls", "")).contains("+4")) == (typ == "Fire"), burst)
	sh.queue_free()
	await _frames()
	var ev := caster("Wizard", 6, "2024", ["Potent Cantrip"], [spell("Acid Splash", "2024", "Wizard", "int")])
	sh = await _shown(net, ev)
	ok("an evoker's Acid Splash on the map: half on a save, said", sh._area_title(sh.s.spells[0]).contains("half on a save"), sh._area_title(sh.s.spells[0]))
	ev.features = []
	ok("…another wizard's not", not sh._area_title(Rules.compute(ev).spells[0]).contains("half on a save"))
	sh.queue_free()
	await _frames()

func _blade() -> void:
	var net = load("res://core/table_net.gd").get_net(self)
	var c := _blade_hero("2014", ["Lifedrinker"])
	var sh = await _shown(net, c)
	var out1: Dictionary = await sh._rider_roll(atk(c, "Longsword"), true, "")
	ok("2014's Lifedrinker: 4 necrotic, not doubled, every hit", int(out1.add) == 4 and out1.parts == [{"n": 4, "type": "necrotic"}], out1)
	sh.queue_free()
	c = _blade_hero("2024", ["Lifedrinker", "Eldritch Smite"])
	sh = await _shown(net, c)
	await sh._rider_roll(atk(c, "Longsword"), false, "")
	ok("2024's: both wait for the DM's word on the hit", sh._strike_wait.map(func(w): return w.strike) == ["Lifedrinker", "Eldritch Smite"], sh._strike_wait)
	net.fight.cur = "g1"  # someone else's turn: an opportunity attack
	sh._strike_wait.clear()
	await sh._rider_roll(atk(c, "Longsword"), false, "")
	ok("…on another's turn too", sh._strike_wait.size() == 2, sh._strike_wait)
	net.fight.cur = "eri"
	sh._strike_wait.clear()
	net._out.clear()
	sh._strike_ask({"strike": "Eldritch Smite", "name": "Longsword", "d": ClassPlay.eldritch_smite(c, atk(c, "Longsword")), "crit": false, "turn": "", "ms": 0, "seen": [], "tg": net.my_target().duplicate()})
	await _frames(6)
	var yes := _label_with("Spend a pact slot")
	ok("Eldritch Smite asks: a pact slot, 6d8 force", yes != null and str(yes.text).contains("6d8 force"), _labels(root).map(func(l): return l.text).slice(-12))
	ok("…nothing spent yet", int(c.spellSlots.pact.used) == 0)
	if yes != null:
		tap(_up(yes))
	await _frames(12)
	var l: Array = attacks_in(sent(net))
	ok("…yes: the slot spent, its force sent, and Prone said", int(c.spellSlots.pact.used) == 1 and l.size() == 1 and str(l[0].type) == "force" and int(l[0].dmg) >= 6 and str(l[0].get("then", "")).contains("Prone"), l)
	# Someone else drops it while the question is up: nothing is spent.
	sh._strike_ask({"strike": "Eldritch Smite", "name": "Longsword", "d": ClassPlay.eldritch_smite(c, atk(c, "Longsword")), "crit": false, "turn": "", "ms": 0, "seen": [], "tg": net.my_target().duplicate()})
	await _frames(6)
	yes = _label_with("Spend a pact slot")
	var asked := yes != null
	c.maps[0].tokens[1].hp = 0
	tap(_up(yes))
	await _frames(12)
	ok("…it fell meanwhile: no slot spent, nothing sent", asked and int(c.spellSlots.pact.used) == 1 and attacks_in(sent(net)).is_empty(), c.spellSlots)
	c.maps[0].tokens[1].hp = 7
	# 2024's Lifedrinker: a Hit Die to heal, with its damage.
	c.state["damage"] = 20
	var had := int(Rules.compute(c).hitPoints.current)
	sh._drink_heals()
	await _frames(6)
	yes = _label_with("Spend a d10")
	ok("Lifedrinker asks for a Hit Die while they're hurt", yes != null, _labels(root).map(func(q): return q.text).slice(-8))
	tap(_up(yes))
	await _frames(12)
	var now := int(Rules.compute(c).hitPoints.current)
	ok("…it heals the die and CON, and is spent", now - had >= 2 and now - had <= 11 and int(Play.hit_dice(c)[0].left) == 11, [had, now, Play.hit_dice(c)])
	sh.queue_free()
	await _frames()

func _blessing() -> void:
	var net = load("res://core/table_net.gd").get_net(self)
	var temp := func(c: Dictionary) -> int: return int(U.num(c.state.get("tempHp", 0)))
	for y in ["2014", "2024"]:
		var c := caster("Warlock", 6, y, ["Dark One's Blessing"], [])
		table_of(net, c)
		net._log_merge({"id": y + "a:down", "k": "down", "who": "Goblin", "tid": "g3", "undone": false})
		ok(y + "'s Dark One's Blessing: someone else's, 10 ft away%s" % (": too" if y == "2024" else ": nothing"), temp.call(c) == (10 if y == "2024" else 0), c.state)
		c.state["tempHp"] = 0
		net._log_merge({"id": y + "b:down", "k": "down", "who": "Goblin", "tid": "", "undone": false})
		ok("…the fall alone doesn't say who did it", temp.call(c) == 0)
		net._log_merge({"id": y + "b", "k": "hit", "from": "Eldritch Blast (Eri)", "to": "Goblin", "monster": true, "by_dev": net.device_id(), "taken": 9})
		ok("…their own: CHA + level", temp.call(c) == 10, c.state)
		c.state["tempHp"] = 3
		net._log_merge({"id": y + "b", "taken": 8})
		ok("…once for each fall", temp.call(c) == 3, c.state)
	var far := caster("Warlock", 6, "2024", ["Dark One's Blessing"], [])
	table_of(net, far)
	far.maps[0].tokens[3].c = 20
	net._log_merge({"id": "f:down", "k": "down", "who": "Far one", "tid": "g3", "undone": false})
	ok("2024's: not from 70 ft away", temp.call(far) == 0, far.state)
	far.state["tempHp"] = 15
	ok("more temporary hit points than it gives: they stay", ClassPlay.blessing(far, true, false) == 0 and temp.call(far) == 15)
	# A monster dropped by a reaction (Hellish Rebuke) names who did it; a friendly NPC is no enemy.
	var dm := {"id": "dm", "maps": []}
	table_of(net, dm)
	net.role = "host"
	var rec: Dictionary = net.host_rec()
	rec["npcs"] = [{"id": "np1", "name": "Innkeeper", "mood": "friendly"}]
	rec.tokens.append({"id": "n1", "name": "Innkeeper", "npc": "np1", "c": 9, "r": 9, "hp": 4, "hp_max": 4})
	net.combat_log = []
	net.hurt_token("g1", 20, "Hellish Rebuke (Eri)", "fire", "", false, "dev1")
	net.hurt_token("n1", 20, "a bolt", "piercing")
	var fell: Array = net.combat_log.filter(func(e): return e.get("k", "") == "down")
	var hits: Array = net.combat_log.filter(func(e): return e.get("k", "") == "hit")
	ok("Hellish Rebuke's line says whose it is, and the fall is that line's", str(hits[0].get("by_dev", "")) == "dev1" and str(fell[0].id) == str(hits[0].id) + ":down", [hits, fell])
	ok("…a friendly NPC's fall is marked", fell.size() == 2 and fell[1].get("friend", false) == true and not fell[0].has("friend"), fell)
	var kind := caster("Warlock", 6, "2024", ["Dark One's Blessing"], [])
	table_of(net, kind)
	net._log_merge({"id": "z:down", "k": "down", "who": "Innkeeper", "tid": "g3", "friend": true, "undone": false})
	ok("…and gives a warlock nothing", temp.call(kind) == 0, kind.state)
	net.lock_off = false
	net.fight = {}
	net.role = ""
	net.combat_log = []
	await _frames()
