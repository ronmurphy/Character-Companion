# Checks and saves, the conditions, and what a fight makes of them (core/play.gd, core/checks.gd, core/attack_mode.gd,
# core/table_net.gd take_hit, ui/sheet.gd, ui/dm_card.gd): what the SRD read of sections 8, 9 and 11 found wrong
# (docs/srd/08-…, 09-…, 11-….md, 2026-12-25).
# With tests/mastery_check.gd's table and helpers. Through tests/all.sh (checks_combat): its own settings. -- OUT_DIR
extends "res://tests/mastery_check.gd"

const Play := preload("res://core/play.gd")
const Checks := preload("res://core/checks.gd")
const AttackMode := preload("res://core/attack_mode.gd")
const MapShade := preload("res://ui/fx/map_shade.gd")
const DmCard := preload("res://ui/dm_card.gd")
const ItemPlay := preload("res://core/item_play.gd")
const U := preload("res://core/util.gd")
const ALL_OF_THEM := 112

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	out = args[0] if args.size() else "/tmp"
	_checks()
	_speeds()
	_senses()
	_modes()
	await _saves()
	await _reroll()
	await _opp()
	await _monster()
	await _weapons()
	_two_effects()
	if ran != ALL_OF_THEM:
		print("FAIL %d checks ran, not %d: one crashed on the way (or ALL_OF_THEM is old)" % [ran, ALL_OF_THEM])
		failed += 1
	print("checks_combat: %d failed" % failed)
	quit(1 if failed else 0)

const LOCK := {"ability": "dex", "skill": "sleight-of-hand", "tool": "Thieves' Tools"}

func _checks() -> void:
	var mods := [{"type": "proficiency", "subType": "sleight-of-hand"}, {"type": "proficiency", "subType": "thieves-tools"}]
	var rogue := func(y: String) -> Dictionary: return hero("Rogue", 5, [], y, {"modifiers": mods.duplicate(true)})
	for y in ["2014", "2024"]:
		var c: Dictionary = rogue.call(y)
		var pb := Checks.player_bonus(c, LOCK)
		ok("%s: a skill and a tool together%s" % [y, ": advantage" if y == "2024" else " give no advantage"], (str(pb.adv) != "") == (y == "2024"), pb)
		var how := Checks.player_mode(c, pb)
		ok("…the pad's words for real dice", how.mode == ("adv" if y == "2024" else ""), how)
		Play.set_condition(c, "Poisoned", true)
		how = Checks.player_mode(c, pb)
		ok("…Poisoned: %s" % ("they cancel, one d20" if y == "2024" else "disadvantage, said"), how.mode == ("" if y == "2024" else "dis") and str(how.why).contains("Poisoned") and str(how.why).contains("cancel") == (y == "2024"), how)
	ok("a Help cancels Poisoned too", Checks.player_mode(_with(rogue.call("2014"), "Poisoned"), Checks.player_bonus(rogue.call("2014"), LOCK), "Holt's Help").mode == "")
	var worse := 0
	for i in 200:
		var r := Checks.roll_monster({"art": "goblin"}, {"ability": "str"}, 10, -1, [{"n": "Poisoned"}])
		worse += 1 if r.dice.size() == 2 and int(r.d) == int(r.dice.min()) else 0
	ok("a poisoned goblin at a door: two d20s, the lower", worse == 200, worse)
	ok("…a stunned one's check: its own words, not disadvantage", Checks.roll_monster({"art": "goblin"}, {"ability": "str"}, 10, -1, ["Restrained"]).dice.size() == 1)
	var stone := _with(hero(), "Petrified")
	ok("Petrified halves damage of no type too", Play.after_defenses(stone, 21, "")[0] == 10 and Play.after_defenses(hero(), 21, "")[0] == 21, Play.after_defenses(stone, 21, ""))

func _with(c: Dictionary, cond: String) -> Dictionary:
	Play.set_condition(c, cond, true)
	return c

static func speed(c: Dictionary, k := "walk") -> int:
	for s in Rules.compute(c).speeds:
		if str(s.type) == k:
			return int(s.value)
	return 0

func _speeds() -> void:
	var plate := {"id": "p", "name": "Plate", "equipped": true, "quantity": 1, "weight": 65, "armor": {"baseType": "Plate", "type": "heavy", "ac": 18, "strength": 15}}
	var c := hero("Fighter", 5, [plate], "2014", {"abilities": {"str": {"base": 14}, "dex": {"base": 10}, "con": {"base": 12}}, "speeds": {"walk": 30}})
	ok("plate at Strength 14: 10 ft slower", speed(c) == 20, Rules.compute(c).speeds)
	c["gearRules"] = {"encumbrance": "variant"}
	if str(Rules.compute(c).weight.rule) != "variant":
		c.meta["encumbrance"] = "variant"
	ok("…not under the variant encumbrance rule (65 lb of 70)", str(Rules.compute(c).weight.rule) == "variant" and speed(c) == 30, [Rules.compute(c).weight, Rules.compute(c).speeds])
	var tired := hero("Fighter", 5, [], "2024", {"speeds": {"walk": 25}})
	Play.set_exhaustion(tired, 5)
	ok("2024: Exhaustion 5 takes 25 ft to 0, and the turn has 0", speed(tired) == 0 and int(Fight.turn_kit(tired, Rules.compute(tired)).walk) == 0, Fight.turn_kit(tired, Rules.compute(tired)))
	ok("…no speed written down at all: 30, as before", int(Fight.turn_kit(hero(), Rules.compute(hero())).walk) == 30)
	for y in ["2014", "2024"]:
		var b := hero("Fighter", 5, [], y, {"speeds": {"walk": 30, "fly": 50, "swim": 30}})
		var was := [speed(b), speed(b, "fly"), speed(b, "swim")]
		ItemPlay.add_spell(b, {"name": "Longstrider"})
		ok("%s: Longstrider's 10 ft%s" % [y, " on every speed" if y == "2024" else " on your walking speed"], was == [30, 50, 30] and [speed(b), speed(b, "fly"), speed(b, "swim")] == ([40, 60, 40] if y == "2024" else [40, 50, 30]), Rules.compute(b).speeds)
	var w := hero("Fighter", 5, [], "2024", {"speeds": {"walk": 30, "fly": 50}})
	ItemPlay.add_spell(w, {"name": "Haste"})
	ok("2024: Haste doubles 30, and flying gains the same 30", speed(w) == 60 and speed(w, "fly") == 80, Rules.compute(w).speeds)

func _senses() -> void:
	var see := func(l: Array) -> Dictionary: return MapShade.dark_of(l.map(func(x): return {"name": x[0], "value": x[1]}))
	ok("in the dark by blindsight", see.call([["Blindsight", 60]]) == {"name": "Blindsight", "ft": 60})
	ok("…by the one that reaches farthest", see.call([["Darkvision", 60], ["Truesight", 120], ["Blindsight", 10]]) == {"name": "Truesight", "ft": 120})
	ok("…darkvision first when they're as far", see.call([["Truesight", 60], ["Darkvision", 60]]).name == "Darkvision")
	ok("…not by tremorsense", see.call([["Tremorsense", 60]]) == {"name": "", "ft": 0})
	var c := hero("Fighter", 5, [], "2024", {"modifiers": [{"type": "sense", "subType": "truesight", "value": 60}]})
	ok("…on the map, from the sheet", MapShade.darkvision(c) == 60 and MapShade.darkvision(hero()) == 0)

func _modes() -> void:
	var m := func(a: Array, t: Array) -> int: return int(AttackMode.mode(a, t, 1, false, "Eri").mode)
	ok("Dodge: disadvantage", m.call([], ["Dodging"]) == -1)
	ok("…not against one the dodger can't see: an invisible attacker, or blinded", m.call(["Invisible"], ["Dodging"]) == 1 and m.call([], ["Dodging", "Blinded"]) == 1, [m.call(["Invisible"], ["Dodging"]), m.call([], ["Dodging", "Blinded"])])

func _me(net, c: Dictionary) -> void:
	table_of(net, c)
	net.fight = fight3()
	net.fight.list[0].dev = net.device_id()
	net.lock_off = true
	for r in root.get_children():
		if r.name.begins_with("HitCards"):
			r.queue_free()

func _saves() -> void:
	var net = Net.get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	var c := hero("Fighter", 5, [], "2014")
	_me(net, c)
	var hit := func(ab: String, more := {}) -> Dictionary:
		var h := {"id": "h%d" % randi(), "from": "Trap", "attack": "Fire", "dmg": 0, "save_only": true, "save_ab": ab, "dc": 12}.merged(more, true)
		net.take_hit(h)
		return h
	Play.set_next_roll(c, "adv")
	Play.skip_once(c, "Poisoned")
	var h1: Dictionary = hit.call("wis")
	ok("a called save uses up the one-roll advantage", str(h1.save_how).begins_with("advantage") and Play.next_roll(c) == "" and U.ag(c.state, "skipOnce").is_empty(), [h1.save_how, c.state])
	ok("…the next one hasn't it", str(hit.call("wis").save_how) == "")
	Play.set_next_roll(c, "adv")
	Play.set_condition(c, "Paralyzed", true)
	hit.call("dex")
	ok("…one that fails by itself rolls nothing, so it's kept", Play.next_roll(c) == "adv")
	Play.set_condition(c, "Paralyzed", false)
	Play.set_next_roll(c, "")
	net.turn = {"key": "%s:%d" % [str(net.fight.get("id", "")), int(net.fight.round)], "did": ["Dodge"]}
	ok("(they Dodged)", net.dodging(), net.turn)
	ok("Dodge: advantage on a DEX save the DM calls for", str(hit.call("dex").save_how).begins_with("advantage"))
	ok("…not on a WIS one", str(hit.call("wis").save_how) == "")
	Play.set_condition(c, "Restrained", true)
	ok("…held: its speed is 0, so no Dodge", str(hit.call("dex").save_how).begins_with("disadvantage"))
	Play.set_condition(c, "Restrained", false)
	var ask = load("res://ui/save_ask.gd").new().setup({}, c, {"dc": 13, "attack": "Fireball"}, "dex", 1, self)
	var why: Node = ask.find_child("SaveWhy", true, false)
	ok("…the save card opens on Advantage and says why", ask._mode == 1 and why != null and str(why.text).contains("Dodge"), ask._mode)
	ask.free()
	var sh = load("res://ui/sheet.gd").new().setup(c)
	root.add_child(sh)
	await _frames()
	var r: Array = await sh._d20("save", "dex", 2, "DEX save")
	ok("…and the sheet's own DEX save", str(r[4]) == "adv", r)
	r = await sh._d20("check", "dex", 2, "Stealth")
	ok("…not a DEX check", str(r[4]) == "", r)
	sh.queue_free()
	# A hit of two types: each through its own defence.
	var rage := hero("Barbarian", 5, [], "2014", {"modifiers": [{"type": "resistance", "subType": "piercing"}]})
	_me(net, rage)
	var took := func(h: Dictionary) -> int:
		net.take_hit(h)
		return int(h.taken)
	ok("\"piercing and fire\", 12 and 8: half the piercing only", took.call({"id": "x1", "from": "Hound", "attack": "Bite", "dmg": 20, "type": "piercing and fire", "parts": [{"n": 8, "type": "fire"}]}) == 14)
	ok("…from an older device, no parts: in full, as before", took.call({"id": "x2", "from": "Hound", "attack": "Bite", "dmg": 20, "type": "piercing and fire"}) == 20)
	ok("…saved: each halved, then the resistance", took.call({"id": "x3", "from": "Hound", "attack": "Breath", "dmg": 20, "type": "piercing and fire", "parts": [{"n": 8, "type": "fire"}], "save_ab": "con", "dc": 1, "half": true, "save_d": 19}) == 3 + 4)
	net.fight = {}
	net.role = ""
	await _frames()

func _reroll() -> void:
	var c := hero("Fighter", 5, [], "2024")
	c.state["inspiration"] = true
	var sh = load("res://ui/sheet.gd").new().setup(c)
	root.add_child(sh)
	await _frames()
	var said := func() -> String:
		var t := ""
		for l in _labels(root):
			if str(l.text).begins_with("d20 (") and str(l.text).contains(" = "):
				t = str(l.text)
				l.text = ""
		return t
	var worst := 99
	var kept := 0
	for i in 40:
		sh._last_d20 = {"d": 15, "dice": [4, 15], "mode": "adv", "bonus": 3, "minus": 0, "plus": [[2, "Bless"], [5, "Bardic Inspiration"]], "ms": Time.get_ticks_msec(), "title": "Longbow to hit", "kind": "attack"}
		await sh._heroic_reroll()
		var s: String = said.call()
		worst = mini(worst, s.get_slice(" = ", 1).to_int())
		kept += 1 if s.contains("15") and s.contains("2 Bless") and s.contains("5 Bardic Inspiration") else 0
	ok("Heroic Inspiration with advantage: the lower die again, so never under the 15 kept", worst >= 15 + 3 + 2 + 5, worst)
	ok("…the other d20, Bless and the bard's die stay on it", kept == 40, kept)
	var most := 0
	for i in 60:
		sh._last_d20 = {"d": 4, "dice": [4, 9], "mode": "dis", "bonus": 0, "minus": 2, "minus_why": "exhaustion", "ms": Time.get_ticks_msec(), "title": "Stealth", "kind": "check"}
		await sh._heroic_reroll()
		most = maxi(most, said.call().get_slice(" = ", 1).to_int())
	ok("…with disadvantage: no more than the other die", most <= 7 and most >= 5, most)
	var net = Net.get_net(self)
	table_of(net, c)
	sh._last_d20 = {"d": 4, "dice": [4], "mode": "", "bonus": 1, "minus": 0, "ms": Time.get_ticks_msec(), "title": "Athletics check", "kind": "check"}
	await sh._heroic_reroll()
	await _frames(20)
	ok("…and it's in History, for the DM", net.combat_log.any(func(e): return str(e.get("what", "")).begins_with("Athletics check, rerolled")), net.combat_log)
	await sh._d20("attack", "str", 5, "Longsword")
	ok("a roll keeps its dice and its name for it", sh._last_d20.title == "Longsword" and sh._last_d20.dice.size() == 1 and sh._last_d20.kind == "attack", sh._last_d20)
	sh.queue_free()
	net.role = ""
	await _frames()

func _opp() -> void:
	var net = Net.get_net(self)
	var c := hero("Fighter", 5, [weapon("Longsword", "1d8", "Slashing"), weapon("Shortbow", "1d6", "Piercing", ["Ammunition"], {"attack": "ranged", "range": 80, "longRange": 320})], "2014")
	_me(net, c)
	var sh = load("res://ui/sheet.gd").new().setup(c)
	root.add_child(sh)
	await _frames()
	net.fight.cur = "g1"  # someone else's turn
	Fight.set_cond(net.fight, "g1", "Prone", true)
	c.maps[0].tokens[1].c = 9  # it has crawled off already
	var a := atk(c, "Longsword")
	ok("off my turn, an ordinary roll knows nothing of my last target", sh._target_fx(a).get("adv", []).is_empty())
	var fx: Dictionary = sh._target_fx(a.merged({"opp": true}))
	ok("an opportunity attack at a Prone one leaving: advantage", fx.get("adv", []).size() == 1 and fx.get("dis", []).is_empty(), fx)
	Fight.set_cond(net.fight, "g1", "Prone", false)
	Fight.set_cond(net.fight, "g1", "Invisible", true)
	ok("…an invisible one: disadvantage", sh._target_fx(a.merged({"opp": true})).get("dis", []).size() == 1)
	Fight.set_cond(net.fight, "g1", "Invisible", false)
	# A bow with a goblin beside you: only one that can see you.
	net.fight.cur = "eri"
	c.maps[0].tokens[1].c = 12
	var bow := atk(c, "Shortbow")
	var near := func() -> bool: return sh._target_fx(bow).get("dis", []).any(func(w): return str(w).contains("within 5 ft of you"))
	ok("a bow with an enemy beside you: disadvantage", near.call(), sh._target_fx(bow))
	Fight.set_cond(net.fight, "g2", "Blinded", true)
	ok("…not a blinded one", not near.call(), sh._target_fx(bow))
	Fight.set_cond(net.fight, "g2", "Blinded", false)
	Play.set_condition(c, "Invisible", true)
	ok("…nor when you're invisible", not near.call())
	sh.queue_free()
	net.fight = {}
	net.role = ""
	await _frames()

func _monster() -> void:
	var net = Net.get_net(self)
	var th: Dictionary = Themes.get_theme("obsidian")
	Image.create(400, 400, false, Image.FORMAT_RGB8).save_png(out.path_join("cc.png"))
	var gob := {"id": "g1", "name": "Goblin", "art": "goblin", "ed": "2014", "hp": 30, "hp_max": 30, "ac": 15, "target": "eri", "c": 11, "r": 10}
	var eri := {"id": "eri", "name": "Eri", "owner": "dev1", "target": "g1", "c": 10, "r": 10}
	net.ch = {"id": "dm", "identity": {"name": "DM"}, "maps": [{"map": out.path_join("cc.png"), "table": true, "grid": {"across": 40, "down": 40}, "tokens": [gob, eri]}]}
	net.shared_file = "cc.png"
	net.role = "host"
	net.fight = fight3()
	net.away = {"dev1": {"char": "Eri", "name": ""}}  # at the table (not on the bench), with no phone behind it here
	net.combat_log = []
	net.sheets["dev1"] = hero("Fighter", 5, [], "2014")
	var mv = load("res://ui/map_view.gd").new().setup(net.ch, th)
	root.add_child(mv)
	await _frames()
	var st := {}
	var roll := func(what: String) -> String:
		st = {}
		DmCard._check_roll(mv, gob, st, what, 2)
		return " | ".join(st.lines.map(func(l): return str(l[0])))
	ok("a goblin's save with nothing on it: one d20", RegEx.create_from_string("d20 \\(\\d+\\) \\+ 2 =").search(roll.call("DEX save")) != null, roll.call("DEX save"))
	Fight.set_cond(net.fight, "g1", "Restrained", true)
	ok("Restrained: its DEX save at disadvantage, and said", RegEx.create_from_string("d20 \\(\\d+, \\d+\\)").search(roll.call("DEX save")) != null and roll.call("DEX save").contains("restrained"), roll.call("DEX save"))
	ok("…not its WIS save", not roll.call("WIS save").contains("restrained"))
	Fight.set_cond(net.fight, "g1", "Restrained", false)
	Fight.set_cond(net.fight, "g1", "Paralyzed", true)
	ok("Paralyzed: its STR save fails with no roll", roll.call("STR save").contains("Fails: it's paralyzed"), roll.call("STR save"))
	Fight.set_cond(net.fight, "g1", "Paralyzed", false)
	Fight.set_cond(net.fight, "g1", "Poisoned", true)
	ok("Poisoned: its checks at disadvantage, not its saves", roll.call("Stealth").contains("poisoned") and not roll.call("CON save").contains("poisoned"), roll.call("Stealth"))
	Fight.set_cond(net.fight, "g1", "Poisoned", false)
	# A bite of two types goes in parts.
	var bite := {"name": "Bite", "desc": "Melee Weapon Attack: +5 to hit, reach 5 ft., one target.", "hit": 5, "dmg": [{"dice": "1d8+3", "type": "piercing"}, {"dice": "2d6", "type": "fire"}]}
	var state := {}
	var send := {}
	for i in 40:
		state = DmCard._state(mv, gob)
		DmCard._roll(Monsters.of(gob), bite, mv, state, gob)
		send = state.get("send", {})
		if not send.is_empty():
			break
	var d := DmCard.hit_dmg(send)
	ok("a monster's piercing and fire: the fire is a part of its own", str(d.type) == "piercing and fire" and d.parts.size() == 1 and str(d.parts[0].type) == "fire" and int(d.dmg) == int(send.dmg) and int(d.parts[0].n) == int(send.by.fire), [d, send])
	var half := DmCard.hit_dmg({"dmg": 14, "type": "piercing and fire", "by": {"piercing": 7, "fire": 7}}, true)
	ok("…the DM's Saved: each halved and rounded down", int(half.dmg) == 6 and int(half.parts[0].n) == 3, half)
	ok("…one type: no parts", DmCard.hit_dmg({"dmg": 9, "type": "cold", "by": {"cold": 9}}) == {"dmg": 9, "type": "cold", "parts": []})
	state["send"] = {"dmg": 10, "type": "slashing", "by": {"slashing": 10}, "crit": false, "rolls": []}
	state["charge"] = {"s": {"do": "extra", "dice": "2d6", "type": "bludgeoning"}, "on": false}
	DmCard._charge_set(state, true)
	ok("a charge's own type goes in a part too", int(state.send.by.get("bludgeoning", 0)) >= 2 and int(state.send.dmg) == 10 + int(state.send.by.bludgeoning), state.send)
	DmCard._charge_set(state, false)
	ok("…and off again", state.send.by == {"slashing": 10} and int(state.send.dmg) == 10, state.send)
	# Its opportunity attack on a Prone player beside it.
	Play.set_condition(net.sheets["dev1"], "Prone", true)
	Fight.set_cond(net.fight, "eri", "Prone", true)
	var oc = load("res://ui/opp_card.gd").new()
	oc.net = net
	oc.q = {"id": "q", "mover": "Eri", "mover_id": "eri", "foe": "Goblin", "foe_id": "g1"}
	var rows: Array = oc._rows(self)
	rows[0][2].call()
	var lines := " | ".join((DmCard._state(mv, gob).lines as Array).map(func(l): return str(l[0])))
	ok("a goblin's opportunity attack on a Prone player: advantage", lines.contains("Advantage") and lines.contains("prone, within 5 ft") and not lines.contains("it's prone"), lines)
	oc.free()
	Fight.set_cond(net.fight, "eri", "Prone", false)
	# Its bow with that player beside it.
	var bow := {"name": "Shortbow", "desc": "Ranged Weapon Attack: +4 to hit, range 80/320 ft., one target.", "hit": 4, "dmg": [{"dice": "1d6+2", "type": "piercing"}]}
	var near := func() -> bool: return (DmCard.adv_rules(mv, gob, Monsters.of(gob), bow).get("dis", []) as Array).any(func(w): return str(w).contains("within 5 ft. of it"))
	ok("a goblin's bow with a player beside it: disadvantage", near.call(), DmCard.adv_rules(mv, gob, Monsters.of(gob), bow))
	Fight.set_cond(net.fight, "eri", "Stunned", true)
	ok("…not a stunned one", not near.call(), DmCard.adv_rules(mv, gob, Monsters.of(gob), bow))
	mv.queue_free()
	net.fight = {}
	net.role = ""
	await _frames()

# 2014's "from nonmagical weapons": what the attack is made of goes with it, and the DM has the other call.
func _weapons() -> void:
	var wolf := {"ed": "2014", "immune": "bludgeoning, piercing, and slashing from nonmagical weapons that aren't silvered"}
	var gar := {"ed": "2014", "resist": "bludgeoning, piercing, and slashing from nonmagical weapons that aren't adamantine", "immune": "poison"}
	var of := func(st: Dictionary, wm: String, ty := "slashing") -> int: return int(Monsters.after_defences(st.merged({"wm": wm}, true), 20, ty)[0])
	ok("a werewolf: nothing from a plain sword, all from a silvered or a magic one, or a spell", ["plain", "adamantine", "silvered", "magic", "spell"].map(func(w): return of.call(wolf, w)) == [0, 0, 20, 20, 20])
	ok("a gargoyle: half from a plain or a silvered one, not from adamantine", ["plain", "silvered", "adamantine", "magic"].map(func(w): return of.call(gar, w)) == [10, 10, 20, 20])
	ok("…its own poison immunity whatever the weapon, and fire goes through", of.call(gar, "magic", "poison") == 0 and of.call(gar, "plain", "fire") == 20)
	ok("…petrified and hit with a magic sword: half", int(Monsters.after_defences(gar.merged({"wm": "magic", "stone": "2014"}), 20, "slashing")[0]) == 10)
	var mage := {"resist": "damage from spells, bludgeoning, piercing, and slashing from nonmagical attacks (from stoneskin)"}
	ok("an archmage: half from a spell of any type, all from a magic sword", of.call(mage, "spell", "fire") == 10 and of.call(mage, "magic") == 20 and of.call(mage, "", "fire") == 20)
	var rak := {"immune": "bludgeoning, piercing, and slashing from nonmagical weapons", "vulnerable": "piercing from magic weapons wielded by good creatures"}
	ok("a rakshasa: a magic rapier isn't doubled by itself, the DM may", of.call(rak, "magic", "piercing") == 20 and Monsters.weapon_call(rak.merged({"wm": "magic"}), "piercing").get("wm") == "weak" and of.call(rak, "weak", "piercing") == 40)
	ok("…a 2024 one neither", Monsters.after_defences({"vulnerable": "piercing damage from weapons wielded by creatures under the effect of a bless spell"}, 20, "piercing")[0] == 20)
	ok("no other call where it doesn't hang on the weapon", Monsters.weapon_call({"resist": "slashing", "wm": "plain"}, "slashing").is_empty() and Monsters.weapon_call(wolf.merged({"wm": "spell"}), "slashing").is_empty() and Monsters.weapon_call(wolf, "fire").is_empty())
	# What a character's attacks are made of.
	var kit := [weapon("Longsword", "1d8", "Slashing"), weapon("Silvered Dagger", "1d4", "Piercing"), weapon("Moon Blade", "1d8", "Slashing").merged({"magic": true}), weapon("Quarterstaff", "1d6", "Bludgeoning"),
		weapon("Longsword, +1", "1d8", "Slashing").merged({"modifiers": [{"type": "bonus", "subType": "magic", "value": 1}]})]
	var c := hero("Fighter", 5, kit, "2014")
	var stuff := func(ch: Dictionary) -> Array: return ["Longsword", "Silvered Dagger", "Moon Blade", "Quarterstaff", "Longsword, +1", "Unarmed Strike"].map(func(n): return Play.weapon_stuff(ch, atk(ch, n)))
	ok("a sword, a silvered dagger, two magic ones, a staff, a fist", stuff.call(c) == ["plain", "silvered", "magic", "plain", "magic", "plain"], stuff.call(c))
	Play.concentrate(c, "Magic Weapon")
	ok("…Magic Weapon on: a magic sword, not a magic fist", Play.weapon_stuff(c, atk(c, "Longsword")) == "magic" and Play.weapon_stuff(c, atk(c, "Unarmed Strike")) == "plain")
	var monk := hero("Monk", 6, [], "2014", {"features": [{"name": "Ki Empowered Strikes"}]})
	ok("a level 6 monk's fists count as magical", Play.weapon_stuff(monk, atk(monk, "Unarmed Strike")) == "magic")
	var druid := hero("Druid", 5, kit, "2014", {"spells": [{"name": "Shillelagh", "level": 0}]})
	ok("a druid's staff may have Shillelagh on: not known; their sword is plain", Play.weapon_stuff(druid, atk(druid, "Quarterstaff")) == "" and Play.weapon_stuff(druid, atk(druid, "Longsword")) == "plain", stuff.call(druid))
	var pal := hero("Paladin", 5, kit, "2014", {"features": [{"name": "Channel Divinity: Sacred Weapon"}]})
	ok("a paladin's sword is plain until Sacred Weapon is on it, then magical, and only that one", Play.weapon_stuff(pal, atk(pal, "Longsword")) == "plain" and load("res://core/oath.gd").light(pal, "w-longsword") != "" \
		and Play.weapon_stuff(pal, atk(pal, "Longsword")) == "magic" and Play.weapon_stuff(pal, atk(pal, "Quarterstaff")) == "plain", stuff.call(pal))
	# On the DM's card.
	var net = Net.get_net(self)
	var th: Dictionary = Themes.get_theme("obsidian")
	Image.create(400, 400, false, Image.FORMAT_RGB8).save_png(out.path_join("cw.png"))
	var tk := {"id": "g1", "name": "Wolf", "art": "werewolf-wolf", "ed": "2014", "hp": 60, "hp_max": 60, "ac": 10, "c": 11, "r": 10}
	net.ch = {"id": "dm", "identity": {"name": "DM"}, "maps": [{"map": out.path_join("cw.png"), "table": true, "grid": {"across": 40, "down": 40}, "tokens": [tk, {"id": "eri", "name": "Eri", "owner": "dev1", "target": "g1", "c": 10, "r": 10}]}]}
	net.shared_file = "cw.png"
	net.role = "host"
	net.fight = fight3()
	net.combat_log = []
	var hit := func(more: Dictionary) -> Dictionary:
		for x in (root.get_node("HitCards/Box").get_children() if root.has_node("HitCards/Box") else []):
			x.free()
		tk.hp = 60
		var r := {"who": "Eri", "dev": "dev1", "to_id": "g1", "attack": "Longsword", "dmg": 9, "type": "slashing", "roll": 18, "nofx": true}.merged(more, true)
		if r.roll == null:
			r.erase("roll")
		HitCard.player_attack(self, th, r, net)
		return root.get_node("HitCards/Box").get_child(-1).get_meta("s")
	var holder := func() -> Node: return root.get_node("HitCards/Box").get_child(-1)
	var words := func() -> String: return " | ".join(_labels(holder.call()).map(func(l): return str(l.text)))
	var s: Dictionary = hit.call({"wm": "plain"})
	ok("the DM's card: a plain sword does nothing, and why; not \"Miss\"", int(tk.hp) == 60 and words.call().contains("No damage") and words.call().contains("immune to nonmagical slashing"), words.call())
	ok("…the history says why too", CombatLog.words(net.log_entry(str(s.log_id)), th)[1].contains("immune to nonmagical slashing"), CombatLog.words(net.log_entry(str(s.log_id)), th))
	ok("…a button for the other call", str(s.options[-1].t) == "A magic weapon" and int(s.options[-1].k) == 9, s.options)
	HitCard._dm_apply(self, th, net, s, holder.call(), s.options.size() - 1)
	await _frames()
	ok("…tapped: all of it, and no more word of the immunity", int(tk.hp) == 51 and not words.call().contains("immune"), [tk.hp, words.call()])
	s = hit.call({"wm": "magic"})
	ok("a magic one: all of it, no button", int(tk.hp) == 51 and s.options.size() == 2, s.options)
	s = hit.call({})
	ok("a device with an older app: all of it, and the DM may say it's not magic", int(tk.hp) == 51 and str(s.options[-1].t) == "Not a magic weapon" and int(s.options[-1].k) == 0, s.options)
	s = hit.call({"wm": "plain"})
	HitCard._dm_apply(self, th, net, s, holder.call(), s.options.size() - 1)
	HitCard._dm_cover(self, th, net, s, holder.call(), 2)
	ok("…called magic, then half cover it still beats: it stays magic", int(tk.hp) == 51 and s.options[s.pick].t == "A magic weapon", [tk.hp, s.options[s.pick]])
	HitCard._dm_cover(self, th, net, s, holder.call(), 5)
	HitCard._dm_cover(self, th, net, s, holder.call(), 2)
	ok("…cover that makes it a miss, and back: magic still", int(tk.hp) == 51 and s.options[s.pick].t == "A magic weapon", [tk.hp, s.options[s.pick]])
	s = hit.call({"wm": "plain", "roll": null})
	ok("a hit with no roll sent: the other call's button too", s.kind == "plain" and int(tk.hp) == 60 and str(s.options[-1].t) == "A magic weapon", s.options)
	s = {"note": "", "options": [{"k": 0}, {"k": 9, "note": ""}, {"k": 4, "note": "half: resistant"}]}
	HitCard._note_add(s, "CON save each turn")
	ok("a condition's note joins the other call's too", s.note == "CON save each turn" and not s.options[0].has("note") and s.options[1].note == "CON save each turn" and s.options[2].note == "half: resistant · CON save each turn", s)
	s = hit.call({"spell": true, "attack": "Ice Knife"})
	ok("a spell's slashing: all of it, no button", int(tk.hp) == 51 and s.options.size() == 2, s.options)
	for x in root.get_node("HitCards/Box").get_children():
		x.free()
	# What the player's sheet sends, and one of the DM's test party (core/ally.gd).
	var me := hero("Fighter", 5, kit, "2014")
	table_of(net, me)
	var ally: Dictionary = load("res://core/ally.gd").roll(net, {"a": atk(me, "Silvered Dagger"), "melee": true, "ranged": false, "reach": 5}, me.maps[0].tokens[0], me.maps[0].tokens[1], [], [])
	ok("a test hero's attack says it too", ally.r.get("wm") == "silvered", ally)
	var sh = load("res://ui/sheet.gd").new().setup(me)
	root.add_child(sh)
	await _frames()
	sh._send_attack("Silvered Dagger", 15, false, 5, "piercing", false)
	sh._send_attack("Hooves", 15, false, 5, "bludgeoning", false, {"steed": true})
	sh._send_attack("Silvered Dagger (off-hand)", 15, false, 5, "piercing", false)
	sh._send_attack("Moon Blade (Cleave)", 15, false, 5, "slashing", false)
	await _frames(8)
	var got := attacks_in(sent(net))
	ok("the sheet says what it's made of, the off hand and Cleave too", got.map(func(r): return r.get("wm")) == ["silvered", "plain", "silvered", "magic"], got)
	sh.queue_free()
	net.fight = {}
	net.role = ""
	await _frames()

# The same condition from two effects: "each instance of the condition has its own duration" (SRD 5.1).
func _two_effects() -> void:
	var net = Net.get_net(self)
	var gob := {"id": "g1", "name": "Goblin", "art": "goblin", "ed": "2014", "hp": 30, "hp_max": 30, "ac": 15, "c": 11, "r": 10}
	net.ch = {"id": "dm", "identity": {"name": "DM"}, "maps": [{"map": out.path_join("cw.png"), "table": true, "grid": {"across": 40, "down": 40}, "tokens": [gob]}]}
	net.shared_file = "cw.png"
	net.role = "host"
	var e := func() -> Dictionary: return Fight.entry(net.fight, "g1")
	var on := func(n: String, uid: String, more := {}): net.fight_op({"op": "cond", "id": "g1", "n": n, "on": true, "left": -1, "uid": uid}.merged(more, true))
	var off := func(n: String, uid := "", more := {}): net.fight_op({"op": "cond", "id": "g1", "n": n, "on": false, "uid": uid}.merged(more, true))
	var left := func(n: String): return Fight._cond_of(e.call(), n).get("left") if not Fight._cond_of(e.call(), n).is_empty() else null
	var fresh := func():
		net.fight = fight3()
		net.fight.cur = "g1"
	var turn := func(): Fight.next(net.fight); net.fight.cur = "g1"
	fresh.call()
	on.call("Poisoned", "a", {"left": 10})
	on.call("Poisoned", "b", {"left": 1})
	ok("Poisoned for 10 rounds, then for 1: 10 left", left.call("Poisoned") == 10, e.call().conds)
	turn.call()
	ok("…its turn over: 9, and only the first holds it", left.call("Poisoned") == 9 and Fight.holds_of(e.call(), "Poisoned").size() == 1, e.call().conds)
	fresh.call()
	on.call("Poisoned", "b", {"left": 2})
	on.call("Poisoned", "a", {"left": 3})
	var was: Dictionary = net.fight.duplicate(true)
	turn.call()
	var after: Dictionary = net.fight.duplicate(true)
	Fight.unstep(net.fight, was, after)
	ok("…a turn back: both have their rounds again", Fight.holds_of(e.call(), "Poisoned").map(func(h): return int(h.left)) == [3, 2], e.call().conds)
	turn.call()
	Fight.back(net.fight)
	ok("…and with nothing kept to go back by", Fight.holds_of(Fight.entry(net.fight, "g1"), "Poisoned").size() == 2, e.call().conds)
	fresh.call()
	on.call("Prone", "a")
	on.call("Prone", "b")
	off.call("Prone", "a", {"undo": true})
	ok("knocked Prone twice, one hit undone: still Prone", left.call("Prone") == -1, e.call().conds)
	off.call("Prone", "zz", {"undo": true})
	ok("…a third's undo does nothing to it", left.call("Prone") == -1)
	off.call("Prone", "b", {"undo": true})
	ok("…both undone: up", left.call("Prone") == null, e.call().conds)
	on.call("Prone", "a")
	on.call("Prone", "b")
	off.call("Prone")
	ok("…it stands up: neither holds it", left.call("Prone") == null, e.call().conds)
	fresh.call()
	on.call("Prone", "a")
	on.call("Unconscious", "b")
	off.call("Unconscious", "b", {"undo": true})
	ok("Prone, then knocked out, and that undone: Prone still", left.call("Prone") == -1 and left.call("Unconscious") == null, e.call().conds)
	fresh.call()
	on.call("Unconscious", "b")
	on.call("Prone", "a")
	off.call("Unconscious", "b", {"undo": true})
	ok("…the other way round too", left.call("Prone") == -1 and Fight.holds_of(e.call(), "Prone").size() == 1, e.call().conds)
	# Two casters' spells.
	fresh.call()
	net.fight.list[0]["dev"] = "dev1"
	on.call("Restrained", "a", {"by": "dev1", "spell": "Entangle", "who": "eri"})
	on.call("Restrained", "b", {"by": "dev2", "spell": "Web"})
	ok("Entangle, then another's Web: the Web is the one shown", str(e.call().by_spell.Restrained.spell) == "Web", e.call())
	net._fight_apply("dev2", {"op": "spell_end", "spell": "Web"})
	ok("…the Web ends: Entangle holds it still", left.call("Restrained") == -1 and str(e.call().by_spell.Restrained.spell) == "Entangle", e.call())
	net._fight_apply("dev2", {"op": "spell_again", "spell": "Web"})
	ok("…it goes on after all: both", Fight.holds_of(e.call(), "Restrained").size() == 2, e.call())
	net._fight_apply("dev1", {"op": "spell_end", "spell": "Entangle"})
	net._fight_apply("dev2", {"op": "spell_end", "spell": "Web"})
	ok("…both end: free", left.call("Restrained") == null and not (e.call().get("by_spell") is Dictionary and e.call().by_spell.has("Restrained")), e.call())
	# Asleep by a spell, and knocked out by something damage doesn't end.
	on.call("Unconscious", "a", {"wake": true, "by": "dev2", "spell": "Sleep"})
	on.call("Unconscious", "b")
	net.wake("g1", 3, "h")
	ok("damage ends the Sleep, not the other", left.call("Unconscious") == -1 and Fight.holds_of(e.call(), "Unconscious").size() == 1 and not e.call().conds[0].get("wake", false), e.call())
	net._asleep_again("g1", 3, "h")
	ok("…that damage undone: asleep again", Fight.holds_of(e.call(), "Unconscious").size() == 2, e.call())
	off.call("Unconscious", "a", {"undo": true})
	ok("…and \"It saved\" on the Sleep's card still takes it off", Fight.holds_of(e.call(), "Unconscious").map(func(h): return str(h.get("uid", ""))) == ["b"], e.call())
	fresh.call()
	on.call("Restrained", "a", {"by": "dev2", "spell": "Web"})
	net._fight_apply("dev2", {"op": "spell_end", "spell": "Web"})
	net._fight_apply("dev2", {"op": "spell_again", "spell": "Web"})
	off.call("Restrained", "a", {"undo": true})
	ok("a Web that ended and went on: \"It saved\" still frees it", left.call("Restrained") == null, e.call())
	# A player: two spells of others, or a spell and something with no end of its own.
	var me := hero()
	Play.set_condition(me, "Restrained", true)
	Play.hold_cond(me, "Restrained", "Web", "d1")
	Play.hold_also(me, "Restrained", "Entangle", "d2")
	Play.free_held(me, "Web", "d1")
	ok("a player in a Web and an Entangle: the Web's end leaves them Restrained", Play.has_condition(me, "Restrained") and str(me.state.heldConds.Restrained.spell) == "Entangle", me.state)
	Play.free_held(me, "Entangle", "d2")
	ok("…both over: free", not Play.has_condition(me, "Restrained") and not me.state.has("heldConds"), me.state)
	Play.set_condition(me, "Frightened", true)
	Play.hold_cond(me, "Frightened", "Fear", "d1")
	Play.hold_also(me, "Frightened", "", "")
	Play.free_held(me, "Fear", "d1")
	ok("Fear, and a dragon's too: the spell's end leaves them Frightened", Play.has_condition(me, "Frightened"), me.state)
	# …and the DM's Undo of one of the two hits.
	net.fight = {}
	for order in [["w", "e"], ["e", "w"]]:
		me = hero()
		_me(net, me)
		for h in [["w", "Web", "d1"], ["e", "Entangle", "d2"]]:
			net.take_hit({"id": h[0], "from": "Someone", "from_dev": h[2], "attack": h[1], "dmg": 0, "save_ab": "str", "dc": 40, "save_d": 5, "save_only": true, "cond_fail": "Restrained", "conc": true})
		net._fix_hp(order[0], -1, "")
		var last: Array = {"w": ["Web", "d1"], "e": ["Entangle", "d2"]}[order[1]]
		ok("two spells hold a player, %s's hit undone: the other holds them still" % order[0], Play.has_condition(me, "Restrained") and Play.holds(me, "Restrained") == [{"spell": last[0], "from": last[1]}], me.state)
		net._fix_hp(order[1], -1, "")
		ok("…both undone: free", not Play.has_condition(me, "Restrained") and not me.state.has("heldConds"), me.state)
	net.fight = {}
	net.role = ""
