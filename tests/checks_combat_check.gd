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
const ALL_OF_THEM := 61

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
