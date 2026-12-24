# Duet's SRD night list of 2026-12-24, its 16 findings: 2024's Grappled, Unconscious and Prone, a monster's
# side of a grapple, what ends a grapple, stone creatures, death saves, Beacon of Hope, 2014's Sleep and Color
# Spray, rests at 0 hit points, coming back from the dead, a long rest's Hit Dice, Chain Lightning, Primal
# Knowledge, class immunities and languages, 2014's passive scores.
# Each fails without its fix. No character file needed: each sheet is built here.
# Run through tests/all.sh (srd_duet_1224), in its own HOME.
extends SceneTree

const Play := preload("res://core/play.gd")
const Rules := preload("res://core/engine.gd")
const Fight := preload("res://core/fight.gd")
const Monsters := preload("res://core/monsters.gd")
const Grapple := preload("res://core/grapple.gd")
const AttackMode := preload("res://core/attack_mode.gd")
const Maker := preload("res://core/maker.gd")
const LevelUp := preload("res://core/level_up.gd")
const SRD := preload("res://core/srd_items.gd")
const U := preload("res://core/util.gd")

const YEARS := ["2014", "2024"]
var fails := 0

func ok(what: String, good: bool, got = "") -> void:
	print(("PASS " if good else "FAIL ") + what + ("" if good else "  got: " + str(got)))
	if not good:
		fails += 1

func eq(what: String, got, want) -> void:
	ok(what, str(got) == str(want), "%s, want %s" % [got, want])

func _initialize() -> void:
	_run.call_deferred()

static func _pc(year: String, cls := "Fighter", level := 8, more := {}) -> Dictionary:
	var ch := {"id": "pc" + year + cls, "meta": {"rules": year}, "identity": {"name": "Wren", "size": "Medium"}, "classes": [{"name": cls, "level": level, "hitDie": 10, "hitDiceUsed": 0}],
		"abilities": {"str": {"base": 14}, "dex": {"base": 12}, "con": {"base": 14}, "int": {"base": 10}, "wis": {"base": 14}, "cha": {"base": 10}},
		"items": [], "spells": [], "features": [], "modifiers": [], "resources": [], "hp": {"base": 60}, "speeds": {"walk": 30}, "state": {}}
	ch.merge(more, true)
	return ch

static func _worn(year: String, id: String, name: String) -> Dictionary:
	return SRD.find(name, year).merged({"id": id, "own": true, "quantity": 1, "equipped": true, "attuned": true, "requiresAttunement": true}, true)

func _run() -> void:
	_grappled()
	_faint()
	_stone()
	_saves_at_zero()
	_rests()
	_back()
	_beacon()
	_beacon_token()
	_primal()
	_classes()
	await _table()
	await _sleep()
	print("srd_duet_1224: %s" % ("all passed" if fails == 0 else "%d failed" % fails))
	quit(1 if fails else 0)

# 1. "You have Disadvantage on attack rolls against any target other than the grappler" (SRD 5.2).
func _grappled() -> void:
	for y in YEARS:
		var ch := _pc(y)
		Play.set_condition(ch, "Grappled", true)
		eq("%s Grappled, an attack: %s" % [y, "disadvantage" if y == "2024" else "nothing"], Play.d20_effects(ch, "attack", "str").dis, ["Grappled"] if y == "2024" else [])
		eq("%s …a check or a save: nothing" % y, Play.d20_effects(ch, "check", "str").dis + Play.d20_effects(ch, "save", "dex").dis, [])
		eq("%s …its words say so" % y, Play.condition_rule(ch, "Grappled").contains("disadvantage"), y == "2024")
		eq("%s a grappled creature attacks another" % y, AttackMode.mode(["Grappled"], [], 1, false, "Kip", {"rules": y, "grappler": "Eri"}).mode, -1 if y == "2024" else 0)
	Play.skip_once(_pc("2024"), "Grappled")
	var ch := _pc("2024")
	Play.set_condition(ch, "Grappled", true)
	Play.skip_once(ch, "Grappled")
	eq("2024 \"Not this time\" (attacking the grappler) leaves it out", Play.d20_effects(ch, "attack", "str").dis, [])
	eq("2024 …a creature attacking its grappler: nothing", AttackMode.mode(["Grappled"], [], 1, false, "Eri", {"rules": "2024", "grappler": "Eri", "by_target": true}).mode, 0)

# 2. Unconscious: "falls prone" (2014), "You have the Incapacitated and Prone conditions … When this condition
# ends, you remain Prone" (2024).
func _faint() -> void:
	for y in YEARS:
		var ch := _pc(y)
		Play.set_condition(ch, "Unconscious", true)
		eq("%s Unconscious: Prone too" % y, [Play.has_condition(ch, "Unconscious"), Play.has_condition(ch, "Prone")], [true, true])
		Play.set_condition(ch, "Unconscious", false)
		eq("%s …awake: still Prone" % y, Play.conditions(ch), ["Prone"])
		ch = _pc(y)
		Play.set_condition(ch, "Unconscious", true)
		Play.set_condition(ch, "Unconscious", false, true)
		eq("%s …taken back (an Undo): neither" % y, Play.conditions(ch), [])
		ch = _pc(y)
		Play.set_condition(ch, "Prone", true)
		Play.set_condition(ch, "Unconscious", true)
		Play.set_condition(ch, "Unconscious", false, true)
		eq("%s …one who was Prone already stays so" % y, Play.conditions(ch), ["Prone"])
	var f := {"list": [{"id": "g", "conds": []}, {"id": "b", "conds": []}]}
	Fight.set_cond(f, "g", "Unconscious", true, 10)
	eq("a creature in the fight: Prone too, with no end of its own", f.list[0].conds.map(func(c): return [c.n, c.left]), [["Prone", -1], ["Unconscious", 10]])
	Fight.set_cond(f, "g", "Unconscious", false)
	eq("…awake: still Prone", f.list[0].conds.map(func(c): return c.n), ["Prone"])
	Fight.set_cond(f, "b", "Unconscious", true, -1, false)
	eq("…one that can't be Prone isn't", f.list[1].conds.map(func(c): return c.n), ["Unconscious"])

# 5. Petrified: "resistance to all damage", both years; 2014 "immune to poison", 2024 "Immunity to the Poisoned
# condition".
func _stone() -> void:
	var st := {"name": "Ogre", "immune": "cold", "resist": "fire", "vulnerable": "thunder"}
	for y in YEARS:
		var s := st.duplicate()
		s["stone"] = y
		var got := ["slashing", "force", "cold", "fire", "thunder", "poison", ""].map(func(ty): return Monsters.after_defences(s, 21, ty)[0])
		eq("%s a petrified creature: all halved, immune still 0, resistance once" % y, got, [10, 10, 0, 10, 20, 0 if y == "2014" else 10, 10])
		var ch := _pc(y)
		Play.set_condition(ch, "Petrified", true)
		eq("%s …a character: half, and poison %s" % [y, "not at all" if y == "2014" else "half"], [Play.after_defenses(ch, 20, "slashing")[0], Play.after_defenses(ch, 20, "poison")[0]], [10, 0 if y == "2014" else 10])
		Play.set_condition(ch, "Poisoned", true)
		eq("%s …and never Poisoned" % y, Play.has_condition(ch, "Poisoned"), false)
	eq("…not petrified: as before", Monsters.after_defences(st, 21, "slashing")[0], 21)

# 6. A death save is a saving throw: what helps every save helps it.
func _saves_at_zero() -> void:
	for y in YEARS:
		var ch := _pc(y, "Fighter", 8, {"items": [_worn(y, "c", "Cloak of Protection"), _worn(y, "s", "Stone of Good Luck (Luckstone)")]})
		eq("%s Cloak of Protection and a Luckstone: +2 on a death save" % y, Play.death_plus(ch).n, 2)
		eq("%s …with Bless's 3: +5, and why" % y, [Play.death_plus(ch, 3).n, str(Play.death_plus(ch, 3).why).begins_with("Bless, ")], [5, true])
		eq("%s nothing worn: +0" % y, Play.death_plus(_pc(y)).n, 0)
		eq("%s Monk 14, proficient in all saves: +5; Monk 13: 0" % y, [Play.death_plus(_pc(y, "Monk", 14)).n, Play.death_plus(_pc(y, "Monk", 13)).n], [5, 0])
		ch.state["damage"] = 999
		var r := Play.death_save(ch, 8, 0, "", int(Play.death_plus(ch).n), str(Play.death_plus(ch).why))
		eq("%s …so an 8 is a success" % y, r.success, 1)
		ch = _pc(y)
		ch.state["aura"] = {"n": 3, "by": "Holt"}
		eq("%s a paladin's aura, once" % y, Play.death_plus(ch).n, 3)

# 9. 2024: "To start a Short Rest, you must have at least 1 Hit Point"; 2014 only for the long one. The dead don't
# rest. 11. A 2024 long rest gives back all the Hit Dice.
func _rests() -> void:
	for y in YEARS:
		var ch := _pc(y)
		eq("%s standing: any rest" % y, [Play.rest_blocked(ch, false), Play.rest_blocked(ch, true)], ["", ""])
		ch.state["damage"] = 999
		eq("%s at 0 HP: a short rest %s, a long one no" % [y, "no" if y == "2024" else "yes"], [Play.rest_blocked(ch, false) == "", Play.rest_blocked(ch, true) == ""], [y == "2014", false])
		Play.set_death_saves(ch, 0, 3)
		eq("%s dead: neither" % y, [Play.rest_blocked(ch, false), Play.rest_blocked(ch, true)], [Play.DEAD_NO_REST, Play.DEAD_NO_REST])
		ch = _pc(y)
		Play.set_exhaustion(ch, 6)
		eq("%s dead of Exhaustion 6 with hit points left: neither" % y, [Play.rest_blocked(ch, false), Play.rest_blocked(ch, true)], [Play.DEAD_NO_REST, Play.DEAD_NO_REST])
		var desk = load("res://core/agent_desk.gd")
		var c2 := _pc(y)
		c2.state["damage"] = 999
		var said: String = str(desk._apply_op(c2, {"op": "rest", "kind": "short"})) if desk.has_method("_apply_op") else ""
		if said != "":
			eq("%s the agent's short rest at 0 HP" % y, said.begins_with("at_zero_hp"), y == "2024")

# 10. 2024: "If the creature died with any Exhaustion levels, it returns with 1 fewer level … it is no longer
# attuned" (2014: "a creature's attunement to an item ends … if the creature dies"). 16. 2014's passive scores.
func _back() -> void:
	for y in YEARS:
		var ch := _pc(y, "Fighter", 8, {"items": [_worn(y, "c", "Cloak of Protection")]})
		Play.set_exhaustion(ch, 3)
		ch.state["damage"] = 999
		Play.set_death_saves(ch, 0, 3)
		var r := Play.revive(ch, "Raise Dead")
		eq("%s Raise Dead with Exhaustion 3: %d" % [y, 2 if y == "2024" else 3], Play.exhaustion(ch), 2 if y == "2024" else 3)
		eq("%s …1 HP, alive, no longer attuned" % y, [int(Rules.compute(ch).hitPoints.current), Play.death_state(ch), ch.items[0].attuned, r.loose], [1, "", false, ["Cloak of Protection"]])
		var pp := func(c: Dictionary) -> int: return int(Rules.compute(c).passives[0].total)
		Play.set_exhaustion(ch, 0)
		eq("%s …passive Perception %s" % [y, "4 less" if y == "2014" else "as it was"], pp.call(ch) - pp.call(_pc(y)), -4 if y == "2014" else 0)
		Play.unrevive(ch, r.was)
		eq("%s …taken back: dead, tired and attuned as before" % y, [Play.death_state(ch), Play.exhaustion(ch), ch.items[0].attuned], ["dead", 3, true])
		ch = _pc(y)
		Play.set_exhaustion(ch, 6)
		Play.revive(ch, "Revivify")
		eq("%s dead of Exhaustion 6: Revivify works, 5 left" % y, [Play.death_state(ch), Play.exhaustion(ch), int(Rules.compute(ch).hitPoints.current)], ["", 5, 1])

# 7. Beacon of Hope (both years): "advantage on Wisdom saving throws and death saving throws, and regains the
# maximum number of hit points possible from any healing".
func _beacon() -> void:
	var HealTo = load("res://core/heal_to.gd")
	var ItemPlay = load("res://core/item_play.gd")
	eq("7 the most a heal's dice could give", [HealTo.most("2d8 (3, 1) + 4 = 8", 8), HealTo.most("2d8 (yours: 5) + 4 = 9", 9), HealTo.most("7", 7)], [20, 20, 7])
	for y in YEARS:
		var ch := _pc(y)
		eq("%s without it: nothing" % y, [Play.d20_effects(ch, "save", "wis").adv, ItemPlay.max_heal(ch)], [[], ""])
		ItemPlay.add_spell(ch, {"name": "Beacon of Hope", "level": 3, "by": "Holt", "from": "h", "pick": "", "choose": "", "mod": 3, "conc": "Beacon of Hope", "at": int(Time.get_unix_time_from_system()), "fight": "", "round": 0, "rounds": 10, "hours": 0.0})
		eq("%s Beacon of Hope: advantage on a Wisdom save and a death save, not on a Dexterity save" % y,
			[Play.d20_effects(ch, "save", "wis").adv.size(), Play.d20_effects(ch, "save", "").adv.size(), Play.d20_effects(ch, "save", "dex").adv.size()], [1, 1, 0])
		ch.state["damage"] = 40
		var hp := int(Rules.compute(ch).hitPoints.current)
		HealTo.give(null, ch, {"kind": "me", "name": "You"}, 8, "Cure Wounds", "2d8 (3, 1) + 4 = 8")
		eq("%s …a heal of 2d8 + 4 gives 20" % y, int(Rules.compute(ch).hitPoints.current) - hp, 20)
		var net = load("res://core/table_net.gd").get_net(self)
		net.ch = ch
		hp = int(Rules.compute(ch).hitPoints.current)
		net._heal_in({"id": "bh" + y, "from": "Holt", "what": "Cure Wounds", "n": 8, "most": 20})
		eq("%s …another player's heal too" % y, int(Rules.compute(ch).hitPoints.current) - hp, 20)

# …on a creature too ("any number of creatures"): an NPC's token, through the DM's device.
func _beacon_token() -> void:
	var HealTo = load("res://core/heal_to.gd")
	var SaveEdge = load("res://core/save_edge.gd")
	var net = load("res://core/table_net.gd").get_net(self)
	net.role = ""
	net.shared_file = "s.jpg"
	net.ch = {"maps": [{"map": "user://s.jpg", "table": true, "tokens": [{"id": "og", "name": "Ogre", "art": "ogre", "c": 3, "r": 3, "hp": 5, "hp_max": 59}]}]}
	var tk := func() -> Dictionary: return net.table_token("og")
	var heal := func() -> int:
		var was := int(tk.call().hp)
		net._heal_tok_in({"id": "bt%d" % was, "tok": "og", "from": "Holt", "what": "Cure Wounds", "n": 8, "most": HealTo.most("2d8 (3, 1) + 4 = 8", 8)})
		return int(tk.call().hp) - was
	net.fight = {}
	eq("no fight running: nothing keeps it, the DM counts it", net.send_buff_token("og", "Beacon of Hope", 10), false)
	net.fight = Fight.start(net.ch.maps[0].tokens, net.device_id())
	net.fight.round = 1
	net.fight.cur = "og"
	eq("a creature without it: the roll", [heal.call(), SaveEdge.at(net, tk.call(), "wis").adv], [8, []])
	eq("Beacon of Hope on a creature: kept in the fight for its minute", [net.send_buff_token("og", "Beacon of Hope", 10), Fight._cond_of(Fight.entry(net.fight, "og"), "Beacon of Hope").get("left")], [true, 10])
	eq("…the most the dice could give", heal.call(), 20)
	eq("…advantage on its Wisdom saves, not its Constitution ones", [SaveEdge.at(net, tk.call(), "wis").adv, SaveEdge.at(net, tk.call(), "con").adv], [["Beacon of Hope"], []])
	net._buff_tok_in({"tok": "og", "spell": "Bless", "left": 10}, "x")
	eq("…only a spell like it is kept there", Fight._cond_of(Fight.entry(net.fight, "og"), "Bless").is_empty(), true)
	net.fight_op({"op": "spell_end", "spell": "Beacon of Hope"})
	eq("…off with the caster's concentration: the roll again", [heal.call(), SaveEdge.at(net, tk.call(), "wis").adv], [8, []])
	net.fight = {}

# 13. Primal Knowledge (SRD 5.2, Barbarian 3): one more skill from the class's list, and Strength for five skills
# while raging.
func _primal() -> void:
	var skills := func(ch: Dictionary) -> int: return ch.modifiers.filter(func(m): return m.type == "proficiency" and str(m.get("from", "")) == "Primal Knowledge").size()
	for y in YEARS:
		var b := Maker.make({"class": "Barbarian", "year": y, "level": 3})
		eq("13 a %s Barbarian 3: %d more skill" % [y, 1 if y == "2024" else 0], skills.call(b), 1 if y == "2024" else 0)
		var pick: Array = Maker.asks(Maker.make({"class": "Barbarian", "year": y, "level": 2}), 0, 3).filter(func(a): return a.key == "skills")
		eq("%s …asked at the level-up%s" % [y, ", from the Barbarian's own list" if y == "2024" else ": nothing"], pick.map(func(a): return [a.n, a.from.all(func(e): return e.id in ["animal-handling", "athletics", "intimidation", "nature", "perception", "survival"])]), [[1, true]] if y == "2024" else [])
		var sk := func(id: String) -> Dictionary: return Rules.compute(b).skills.filter(func(s): return s.id == id)[0]
		var pp := int(Rules.compute(b).passives[0].total)
		var was: Dictionary = sk.call("stealth")
		load("res://core/effects.gd").set_on(b, "Rage", true)
		var now: Dictionary = sk.call("stealth")
		eq("%s raging, Stealth: %s" % [y, "a Strength check" if y == "2024" else "as ever"], [now.ability, int(now.total) - int(was.total)], ["str", int(Rules.compute(b).abilities.str.mod) - int(Rules.compute(b).abilities.dex.mod)] if y == "2024" else ["dex", 0])
		eq("%s …Nature isn't one of the five" % y, sk.call("nature").ability, "int")
		eq("%s …with a Rage's advantage, rolled by the DM's call too" % y, load("res://core/checks.gd").roll_player(b, {"ability": "dex", "skill": "stealth"}, 10).mode, "adv" if y == "2024" else "")
		eq("%s …the passive score stays" % y, int(Rules.compute(b).passives[0].total), pp)

# 14. What a class makes you immune or resistant to. 15. The languages a class brings.
func _classes() -> void:
	var has := func(ch: Dictionary, type: String) -> Array:
		var out: Array = ch.modifiers.filter(func(m): return m.type == type).map(func(m): return m.subType)
		out.sort()
		return out
	var speaks := func(ch: Dictionary, what: String) -> bool: return what in Rules.compute(ch).proficiencies.languages
	eq("14 2014 Monk 9, then 10: immune to poison and disease", [has.call(Maker.make({"class": "Monk", "year": "2014", "level": 9}), "immunity"), has.call(Maker.make({"class": "Monk", "year": "2014", "level": 10}), "immunity")], [[], ["disease", "poison", "poisoned"]])
	eq("2024's Monk 10 isn't", has.call(Maker.make({"class": "Monk", "year": "2024", "level": 10}), "immunity"), [])
	var monk := Maker.make({"class": "Monk", "year": "2014", "level": 10})
	eq("…it can't be Poisoned, and poison does nothing", [Play.immune_to(monk, "Poisoned"), Play.after_defenses(monk, 12, "Poison", false)[0]], ["Purity of Body", 0])
	eq("2014 Druid of the Land 10: the same", has.call(Maker.make({"class": "Druid", "year": "2014", "level": 10}), "immunity"), ["disease", "poison", "poisoned"])
	var land := Maker.make({"class": "Druid", "year": "2024", "level": 10})
	eq("2024 Circle of the Land 10: immune to Poisoned, resistant by its land", [has.call(land, "immunity"), has.call(land, "resistance")], [["poisoned"], ["lightning"]])
	var sorc := Maker.make({"class": "Sorcerer", "year": "2024", "species": "Dragonborn", "level": 5})
	eq("2024 Draconic Sorcerer 6: a resistance of its choice", [has.call(sorc, "resistance").size(), Maker.asks(sorc, 0, 6).filter(func(a): return a.key == "affinity").map(func(a): return [a.from.size(), a.pick[0] in has.call(sorc, "resistance")])], [1, [[5, false]]])
	var six: Array = has.call(Maker.make({"class": "Sorcerer", "year": "2024", "species": "Dragonborn", "level": 6}), "resistance")
	eq("…taken, not the one a dragonborn has already", [six.size(), six[0] != six[-1]], [2, true])
	# One made before the app knew these: they come as it's opened (ui/sheet.gd setup), once, and go with their level.
	var LevelUp = load("res://core/level_up.gd")
	var old := Maker.make({"class": "Monk", "year": "2014", "level": 9})
	LevelUp.apply(old, 0, {"die": 5})
	eq("a monk levelled up to 10", [int(old.classes[0].level), has.call(old, "immunity").size()], [10, 3])
	for box in [old, old.levelUps[-1]]:
		var k: String = "modifiers" if box == old else "mods"
		box[k] = box[k].filter(func(m): return m.type != "immunity")
	eq("…as an older build made it", has.call(old, "immunity"), [])
	var sheet = load("res://ui/sheet.gd").new().setup(old)
	eq("…opened: immune now", has.call(old, "immunity"), ["disease", "poison", "poisoned"])
	eq("…opened again: once only", [Maker.catch_up(old), has.call(old, "immunity").size()], [0, 3])
	LevelUp.undo(old, 0)
	eq("…the level undone: gone with it", [int(old.classes[0].level), has.call(old, "immunity")], [9, []])
	sheet.free()
	var ddb := _pc("2014", "Monk", 10)
	eq("one from D&D Beyond is left as it is", [Maker.catch_up(ddb), has.call(ddb, "immunity")], [0, []])
	for y in YEARS:
		eq("15 %s Druid: Druidic; Rogue: Thieves' Cant; a Fighter neither" % y, [speaks.call(Maker.make({"class": "Druid", "year": y}), "Druidic"), speaks.call(Maker.make({"class": "Rogue", "year": y}), "Thieves' Cant"),
			speaks.call(Maker.make({"class": "Fighter", "year": y}), "Druidic") or speaks.call(Maker.make({"class": "Fighter", "year": y}), "Thieves' Cant")], [true, true, false])
	eq("2014 Draconic sorcerer: Draconic", speaks.call(Maker.make({"class": "Sorcerer", "year": "2014", "species": "Dwarf"}), "Draconic"), true)
	var n := func(y: String, cls: String, lv: int) -> Array: return Maker.asks(Maker.make({"class": cls, "year": y, "level": lv - 1}), 0, lv).filter(func(a): return a.key == "tongues").map(func(a): return a.n) if lv > 1 \
		else Maker.first_asks({"class": cls, "year": y}).filter(func(a): return a.key == "tongues").map(func(a): return a.n)
	eq("2024 Rogue 1: one more of its choice; Ranger 2: two", [n.call("2024", "Rogue", 1), n.call("2024", "Ranger", 2), n.call("2024", "Ranger", 1)], [[1], [2], []])
	eq("2014 Ranger 1, 6 and 14: one its favored enemies speak; 2014's Rogue none", [n.call("2014", "Ranger", 1), n.call("2014", "Ranger", 6), n.call("2014", "Ranger", 14), n.call("2014", "Ranger", 7), n.call("2014", "Rogue", 1)], [[1], [1], [1], [], []])
	var r0 := Maker.make({"class": "Ranger", "year": "2014", "picks": {"tongues": ["sylvan"]}})
	eq("…the one picked", speaks.call(r0, "Sylvan"), true)
	var r1 := Maker.make({"class": "Ranger", "year": "2014", "picks": {"tongues": ["none"]}})
	eq("…or none, for enemies that speak none", [has.call(r1, "language").size(), has.call(r0, "language").size()], [has.call(r0, "language").size() - 1, has.call(r1, "language").size() + 1])

# 8. 2014's Sleep and Color Spray: hit points of creatures, the lowest first; and what wakes a sleeper.
func _sleep() -> void:
	var HpPool = load("res://core/hp_pool.gd")
	eq("8 the dice with a higher slot", [HpPool.dice("5d8", "2d8", 0), HpPool.dice("5d8", "2d8", 2), HpPool.dice("6d10", "2d10", 1)], ["5d8", "9d8", "8d10"])
	var got: Array = HpPool.share(22, [{"id": "a", "hp": 14}, {"id": "b", "hp": 7}, {"id": "c", "hp": 5, "out": "undead"}, {"id": "d", "hp": 3}, {"id": "e", "hp": 13}])
	eq("22 points: 3 and 7, then 13 is more than the 12 left; the undead one takes nothing", got.map(func(x): return [x.id, x.hit]), [["d", true], ["b", true], ["e", false], ["a", false], ["c", false]])
	eq("exactly what's left still counts", HpPool.share(7, [{"id": "b", "hp": 7}])[0].hit, true)
	var net = load("res://core/table_net.gd").get_net(self)
	net.role = ""
	net.shared_file = "s.jpg"
	var elf := _pc("2014", "Fighter", 1, {"hp": {"base": 1}, "features": [{"name": "Fey Ancestry", "description": "You have advantage on saving throws against being charmed, and magic can’t put you to sleep."}]})
	var man := _pc("2014", "Fighter", 1, {"hp": {"base": 6}})
	net.sheets = {"y": elf, "z": man}
	net.ch = {"maps": [{"map": "user://s.jpg", "table": true, "tokens": [{"id": "g1", "name": "Gob", "art": "goblin", "c": 1, "r": 1, "hp": 5}, {"id": "g2", "name": "Gub", "art": "goblin", "c": 2, "r": 1, "hp": 7},
		{"id": "og", "name": "Ogre", "art": "ogre", "c": 3, "r": 3}, {"id": "zo", "name": "Zed", "art": "zombie", "c": 5, "r": 3, "hp": 2}, {"id": "oo", "name": "Ooze", "art": "gray-ooze", "c": 6, "r": 6, "hp": 2},
		{"id": "pe", "name": "Elf", "owner": "y", "c": 7, "r": 3}, {"id": "pm", "name": "Man", "owner": "z", "c": 9, "r": 9}]}]}
	net.fight = Fight.start(net.ch.maps[0].tokens, net.device_id())
	net.fight.round = 1
	net.fight.cur = "og"
	var conds := func(id: String) -> Array: return Fight.entry(net.fight, id).get("conds", []).map(func(c): return str(c.n))
	var seen := func(id: String, un: Array, cs: Array) -> String: return str(HpPool.seen(net, id, un, cs).out)
	var SLEEP := ["Undead", "Charmed", "sleep"]
	eq("a player's hit points come from their sheet", [HpPool.seen(net, "pm", SLEEP, ["Unconscious"]).hp, seen.call("pm", SLEEP, ["Unconscious"])], [int(Rules.compute(man).hitPoints.current), ""])
	eq("left alone: the undead, the elf", [seen.call("zo", SLEEP, ["Unconscious"]), seen.call("pe", SLEEP, ["Unconscious"])], ["undead", "magic can't put them to sleep"])
	eq("Color Spray leaves alone what can't see, not the elf nor the zombie", [seen.call("oo", ["sight"], ["Blinded"]), seen.call("pe", ["sight"], ["Blinded"]), seen.call("zo", ["sight"], ["Blinded"])], ["it can't see", "", ""])
	var t: Dictionary = load("res://ui/themes.gd").get_theme("obsidian")
	var ids := ["g1", "g2", "og", "zo", "pe", "pm"]
	var hp_man := int(Rules.compute(man).hitPoints.current)
	load("res://ui/hit_card.gd").player_attack(self, t, {"id": "s1", "who": "Wren", "attack": "Sleep", "to_id": "", "dmg": 0, "type": "", "save": false, "magic": true, "ed": "2014", "ids": ids,
		"pool": 12 + hp_man, "unmoved": SLEEP, "cond": ["Unconscious"], "cond_left": 10, "cond_wake": true, "conc": false, "dev": "wrendev"}, net)
	await process_frame
	eq("the DM's device: the two goblins and the man sleep (and fall), not the ogre, the zombie or the elf", ids.map(func(id): return "Unconscious" in conds.call(id)), [true, true, false, false, false, true])
	ok("…the card says how many hit points the spell takes", _words(root).contains("%d hit points in all" % (12 + hp_man)), _words(root))
	eq("…for 10 rounds, Prone with it", [Fight._cond_of(Fight.entry(net.fight, "g1"), "Unconscious").left, "Prone" in conds.call("g1")], [10, true])
	net.hurt_token("g1", 0, "Bow")
	eq("nothing taken: asleep still", "Unconscious" in conds.call("g1"), true)
	net.hurt_token("g1", 2, "Bow", "piercing", "bow1")
	eq("damage wakes it, still lying there", conds.call("g1"), ["Prone"])
	net.hurt_token("g1", -2, "Bow", "piercing", "bow1")
	eq("…the hit taken back: asleep again", "Unconscious" in conds.call("g1"), true)
	eq("…the other one never woke", "Unconscious" in conds.call("g2"), true)
	# A hit made smaller, or one of two taken back, leaves it awake; all of it: asleep, for the rounds left.
	var sleep := func(id: String, more := {}) -> void:
		net.fight_op({"op": "cond", "id": id, "n": "Unconscious", "on": true, "left": 10, "wake": true}.merged(more, true))
	var og := func(): return "Unconscious" in conds.call("og")
	sleep.call("og", {"by": "wrendev", "spell": "Sleep"})
	net.hurt_token("og", 20, "Fireball", "fire", "f1")
	net.hurt_token("og", -10, "Fireball", "fire", "f1")
	eq("it saved after all, 10 of the 20 stay: awake", og.call(), false)
	net.hurt_token("og", 7, "Ray", "fire", "f2")
	net.hurt_token("og", -10, "Fireball", "fire", "f1")
	eq("…one of two hits taken back: awake", og.call(), false)
	net.fight.round = 3
	net.hurt_token("og", -7, "Ray", "fire", "f2")
	var oge: Dictionary = Fight.entry(net.fight, "og")
	eq("…both: asleep, 2 rounds later, still that caster's spell", [og.call(), Fight._cond_of(oge, "Unconscious").get("left"), Fight._cond_of(oge, "Unconscious").get("wake"), oge.by_spell.get("Unconscious")], [true, 8, true, {"dev": "wrendev", "spell": "Sleep"}])
	net._fight_apply("wrendev", {"op": "spell_end", "spell": "Sleep"})
	eq("…its caster stops concentrating: awake", og.call(), false)
	net._fight_apply("wrendev", {"op": "spell_again", "spell": "Sleep"})
	eq("…Keep it: asleep, and damage still ends it", [og.call(), Fight._cond_of(oge, "Unconscious").get("wake")], [true, true])
	var DmCard = load("res://ui/dm_card.gd")
	var stand := GDScript.new()
	stand.source_code = "extends Node\nfunc _is_monster(_tk): return true\nfunc _tokens(): return []\n"
	stand.reload()
	var mv = stand.new()
	root.add_child(mv)
	net.role = "host"  # (a table: ui/dm_card.gd finds it)
	DmCard.set_hp(mv, net.table_token("og"), int(net.table_token("og").hp) + 5)
	eq("the DM's + by hand: asleep", og.call(), true)
	DmCard.set_hp(mv, net.table_token("og"), int(net.table_token("og").hp) - 5)
	eq("…their −: awake", og.call(), false)
	net.role = ""
	mv.free()
	# 2024's: Incapacitated, then Unconscious on the second failed save, put on by the DM.
	net.fight_op({"op": "cond", "id": "og", "n": "Incapacitated", "on": true, "wake": true, "by": "wrendev", "spell": "Sleep"})
	net.fight_op({"op": "cond", "id": "og", "n": "Unconscious", "on": true, "left": -1})
	eq("2024's second save: the spell's too", [Fight._cond_of(oge, "Unconscious").get("wake", false), oge.by_spell.get("Unconscious")], [true, {"dev": "wrendev", "spell": "Sleep"}])
	net.hurt_token("og", 1, "Dart", "piercing", "d1")
	eq("…damage ends both", conds.call("og"), ["Prone"])
	# History: a player whose sheet isn't here has no hit points to show, so they aren't "down".
	net.sheets = {}
	load("res://ui/hit_card.gd").player_attack(self, t, {"id": "s2", "who": "Wren", "attack": "Sleep", "to_id": "", "dmg": 0, "type": "", "save": false, "magic": true, "ed": "2014", "ids": ["pm"],
		"pool": 30, "unmoved": SLEEP, "cond": ["Unconscious"], "cond_left": 10, "cond_wake": true, "conc": false, "dev": "wrendev"}, net)
	await process_frame
	var said: Array = net.combat_log.filter(func(e): return str(e.get("to_id", "")) == "pm" and e.get("k") == "hit")
	eq("no sheet: not down in History", [said.size() > 0, said.any(func(e): return e.get("down", false))], [true, false])
	# A player asleep who is hurt wakes, on their own sheet too.
	net.fight = Fight.start([{"id": "me", "name": "Wren", "me": true, "c": 1, "r": 1}], net.device_id())
	var me := _pc("2014")
	net.ch = me
	net.fight_op({"op": "cond", "id": "me", "n": "Unconscious", "on": true, "left": 10, "wake": true})
	Play.set_condition(me, "Unconscious", true)
	net.take_hit({"id": "th1", "from": "Ogre", "dmg": 5, "type": "bludgeoning"})
	eq("a player asleep takes damage: awake, on the sheet and in the turn order", [Play.has_condition(me, "Unconscious"), "Unconscious" in conds.call("me")], [false, false])
	net._fix("th1", 2, "Shield")
	eq("…3 of the 5 stay: awake", Play.has_condition(me, "Unconscious"), false)
	net._fix("th1", -1, "Undo")
	eq("…the hit undone: asleep again, for the rounds it had, until damage", [Play.has_condition(me, "Unconscious"), Fight._cond_of(net.my_entry(), "Unconscious").get("left"), Fight._cond_of(net.my_entry(), "Unconscious").get("wake")], [true, 10, true])
	net.take_hit({"id": "th2", "from": "Ogre", "dmg": int(Rules.compute(me).hitPoints.max), "type": "bludgeoning"})
	eq("a hit to 0 HP: unconscious, for that now", [int(Rules.compute(me).hitPoints.current), Play.has_condition(me, "Unconscious"), Fight._cond_of(net.my_entry(), "Unconscious").get("wake", false)], [0, true, false])
	Play.heal(me, 8)
	eq("…healed: awake, still lying there", [Play.has_condition(me, "Unconscious"), Play.has_condition(me, "Prone")], [false, true])
	# 2024's on a player: their own failed save, then the second; its caster's end takes both off.
	var me4 := _pc("2024")
	net.ch = me4
	net.fight = Fight.start([{"id": "me", "name": "Wren", "me": true, "c": 1, "r": 1}], net.device_id())
	net.take_hit({"id": "th3", "from": "Moss", "from_dev": "mossdev", "attack": "Sleep", "dmg": 0, "type": "", "save_ab": "wis", "dc": 99, "save_only": true, "cond_fail": "Incapacitated", "cond_wake": true, "conc": true, "save_made": false, "_d": 1})
	eq("2024's Sleep on a player: Incapacitated, until damage", [Play.has_condition(me4, "Incapacitated"), Fight._cond_of(net.my_entry(), "Incapacitated").get("wake", false)], [true, true])
	Play.set_condition(me4, "Unconscious", true)
	Fight.sheet_conds(net.fight, "me", Play.conditions(me4))
	eq("…the second failed save too", [Fight._cond_of(net.my_entry(), "Unconscious").get("wake", false), Play._state(me4).heldConds.keys()], [true, ["Incapacitated", "Unconscious"]])
	eq("…the caster's concentration ends: both off", [Play.free_held(me4, "Sleep", "mossdev").size(), Play.has_condition(me4, "Unconscious")], [2, false])
	net.fight = {}
	await process_frame

# 3. The creature's side of a grapple: its conditions. 4. What ends a grapple. 2 and 5 at the table.
func _table() -> void:
	var ogre: Dictionary = Monsters.stats("ogre")
	var fast := {"abilities": [10, 18, 10, 10, 10, 10]}
	eq("2024 stunned: it fails", Grapple.monster_side(ogre, {"rules": "2024"}, [{"n": "Stunned"}]).sure, -1)
	eq("2024 restrained: STR, not its better DEX at disadvantage", [Grapple.monster_side(fast, {"rules": "2024"}).ab, Grapple.monster_side(fast, {"rules": "2024"}, ["Restrained"]).ab], ["DEX save", "STR save"])
	for y in YEARS:
		eq("%s poisoned: %s" % [y, "disadvantage on the check" if y == "2014" else "nothing on a save"], Grapple.monster_side(ogre, {"rules": y}, ["Poisoned"]).mode, -1 if y == "2014" else 0)
	var two: Dictionary = Grapple.them(Grapple.monster_side(ogre, {"rules": "2014"}, ["Frightened"]), 15, 6)
	eq("…two dice, the lower counts", [two.d, two.d2, two.tot], [6, 15, 6 + int(two.b)])
	var HitCard = load("res://ui/hit_card.gd")
	var net = load("res://core/table_net.gd").get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.role = ""
	net.shared_file = "g.jpg"
	net.ch = {"maps": [{"map": "user://g.jpg", "table": true, "tokens": [{"id": "og", "name": "Ogre", "art": "ogre", "c": 3, "r": 3},
		{"id": "pc", "name": "Eri", "owner": "y", "c": 5, "r": 3}, {"id": "gn", "name": "Gwark", "owner": "z", "c": 9, "r": 9}]}]}
	net.fight = Fight.start(net.ch.maps[0].tokens, net.device_id())
	net.fight.round = 1
	net.fight.cur = "pc"
	var conds := func(id: String) -> Array: return Fight.entry(net.fight, id).get("conds", []).map(func(c): return str(c.n))
	net.fight_op({"op": "cond", "id": "og", "n": "Stunned", "on": true, "left": -1})
	var grab := func(id: String, dc: int) -> void:
		net.log_put({"id": id, "k": "grapple", "who": "Eri", "to": "Ogre", "to_id": "og", "what": "Grapple", "rules": "2024", "dc": dc, "size": 1, "dev": "y", "at": Time.get_unix_time_from_system()})
	grab.call("g1", 1)
	eq("at the table: stunned, so even DC 1 holds it", [net.log_entry("g1").won, "Grappled" in conds.call("og")], [true, true])
	ok("…and the history says why", str(Grapple.them_said(net.log_entry("g1"))).contains("fails (stunned)"), Grapple.them_said(net.log_entry("g1")))
	HitCard.grapple_watch(net)
	eq("side by side: it holds", Grapple.holding(net.log_entry("g1")), true)
	net.table_token("pc").c = 8
	HitCard.grapple_watch(net)
	eq("the grappler walks on, the same turn: it still holds (the creature is dragged after)", Grapple.holding(net.log_entry("g1")), true)
	net.fight.cur = "gn"
	HitCard.grapple_watch(net)
	eq("the turn ends with them apart: still, the DM may move the creature after", [Grapple.holding(net.log_entry("g1")), "Grappled" in conds.call("og")], [true, true])
	net.fight.cur = "og"
	HitCard.grapple_watch(net)
	eq("…apart a turn later: over", [Grapple.holding(net.log_entry("g1")), "Grappled" in conds.call("og")], [false, false])
	HitCard.grapple_flip(net, net.log_entry("g1"))
	eq("…the DM says it holds: Grappled, and it can try to escape", [Grapple.holding(net.log_entry("g1")), "Grappled" in conds.call("og"), HitCard.grapple_on(net, "og").get("id", "")], [true, true, "g1"])
	for who in ["pc", "gn", "og"]:
		net.fight.cur = who
		HitCard.grapple_watch(net)
	eq("…and goes on, from there", Grapple.holding(net.log_entry("g1")), true)
	net.table_token("pc").c = 5
	HitCard.grapple_watch(net)
	net.fight.cur = "pc"
	net.log_put({"id": "g1", "undone": true})
	grab.call("g2", 1)
	eq("held again", "Grappled" in conds.call("og"), true)
	Fight.set_cond(net.fight, "pc", "Paralyzed", true)
	HitCard.grapple_watch(net)
	eq("the grappler is paralyzed: over", [str(net.log_entry("g2").get("ended", "")), "Grappled" in conds.call("og")], ["Eri is paralyzed: let go", false])
	eq("2 at the table: Unconscious brings Prone", [net.fight_op({"op": "cond", "id": "og", "n": "Unconscious", "on": true, "left": 10}), "Prone" in conds.call("og")][1], true)
	net.fight_op({"op": "cond", "id": "og", "n": "Unconscious", "on": false, "undo": true})
	eq("…an Undo takes both", conds.call("og"), ["Stunned"])
	net.fight_op({"op": "cond", "id": "og", "n": "Petrified", "on": true, "left": -1})
	eq("5 at the table: a petrified ogre takes half", Monsters.after_defences(Monsters.now(net, net.table_token("og")), 21, "slashing")[0], 10)
	net.fight = {}
	await process_frame

static func _words(n: Node) -> String:
	return (n.text + "\n" if n is Label else "") + "".join(n.get_children().map(func(c): return _words(c)))
