# The rules Duet's SRD check found wrong (2026-12-17, the freeze before Friday): a DM-called save and
# a death save take 2024's Exhaustion and Raise Dead's −4; a concentration save for each hit; Reckless
# Attack's advantage; 2014's Jack of All Trades on initiative; 2024's Incapacitated initiative; 2024's
# long rest gives back every hit die; 2014's rituals only for the classes with Ritual Casting; Exhaustion's
# speed; two spells' data (2024 Prayer of Healing, 2014 Shapechange).
# Run through tests/all.sh (srd_fixes), in its own HOME.
extends SceneTree

const Play := preload("res://core/play.gd")
const Rules := preload("res://core/engine.gd")
const Effects := preload("res://core/effects.gd")
const U := preload("res://core/util.gd")

var arts_done := false  # _arts_in_hand reached its end
var fails := 0

func ok(what: String, good: bool, got = "") -> void:
	print(("PASS " if good else "FAIL ") + what + ("" if good else "  got: " + str(got)))
	if not good:
		fails += 1

func _initialize() -> void:
	load("res://tests/roll_tap.gd").on(self)  # the roll box's Roll, pressed
	_run.call_deferred()

func _frames(n := 4) -> void:
	for i in n:
		await process_frame

static func _pc(year: String, cls := "Fighter", level := 5, more := {}) -> Dictionary:
	var ch := {"id": "pc" + year + cls, "meta": {"rules": year}, "identity": {"name": "Wren"}, "classes": [{"name": cls, "level": level, "hitDie": 10, "hitDiceUsed": 0}],
		"abilities": {"str": {"base": 16}, "dex": {"base": 12}, "con": {"base": 14}, "int": {"base": 10}, "wis": {"base": 10}, "cha": {"base": 10}},
		"items": [], "spells": [], "features": [], "modifiers": [], "hp": {"base": 44}, "speeds": {"walk": 30}, "state": {}}
	ch.merge(more, true)
	return ch

func _labels(n: Node) -> Array:
	return n.find_children("*", "Label", true, false)

func _run() -> void:
	# --- a death save is a saving throw: 2024's Exhaustion, Raise Dead's −4 ---
	var d24 := _pc("2024")
	Play.set_exhaustion(d24, 2)
	var r := Play.death_save(d24, 11, 4, "exhaustion")
	ok("2024, Exhaustion 2, a death save of 11: 7, a fail", int(r.fail) == 1 and int(r.success) == 0 and str(r.said).contains("11 − 4 exhaustion = 7"), r)
	var d14 := _pc("2014")
	r = Play.death_save(d14, 11)
	ok("2014, no exhaustion, 11: a success", int(r.success) == 1, r)
	var back := _pc("2014")
	back.state["backMinus"] = 4
	var fx := Play.d20_effects(back, "save", "")
	ok("Raise Dead's −4 counts on a death save (d20_effects, a save with no ability)", int(fx.minus) == 4, fx)
	r = Play.death_save(back, 12, int(fx.minus), str(fx.minus_why))
	ok("…12 − 4 = 8: a fail", int(r.fail) == 1, r)
	r = Play.death_save(_pc("2024"), 20, 6)
	ok("a natural 20 is still up with 1 HP, whatever the minus", str(r.said).begins_with("up with 1 HP"), r)
	var one := _pc("2024")
	r = Play.death_save(one, 1, 0)
	ok("a natural 1 is still two fails", int(r.fail) == 2, r)
	var ex3 := _pc("2014")
	Play.set_exhaustion(ex3, 3)
	ok("2014 Exhaustion 3: a death save at disadvantage", Play.d20_effects(ex3, "save", "").dis.size() == 1)

	# --- initiative ---
	var stun := _pc("2024")
	Play.set_condition(stun, "Stunned", true)
	ok("2024, Stunned (it includes Incapacitated): initiative at disadvantage", "Stunned" in Play.d20_effects(stun, "init").dis, Play.d20_effects(stun, "init"))
	var stun14 := _pc("2014")
	Play.set_condition(stun14, "Stunned", true)
	ok("2014, Stunned: no such rule on initiative", Play.d20_effects(stun14, "init").dis.is_empty())
	var bard14 := _pc("2014", "Bard", 2, {"modifiers": [{"type": "half-proficiency", "subType": "ability-checks"}]})
	ok("2014 bard 2, DEX +1, Jack of All Trades: initiative +2", int(Rules.compute(bard14).initiative.total) == 2, Rules.compute(bard14).initiative)
	var bard24 := _pc("2024", "Bard", 2, {"modifiers": [{"type": "half-proficiency", "subType": "ability-checks"}]})
	ok("2024 bard 2: initiative +1 (2024's only counts with a skill)", int(Rules.compute(bard24).initiative.total) == 1, Rules.compute(bard24).initiative)

	# --- 2024's long rest: every hit die back ---
	var lr24 := _pc("2024", "Fighter", 6)
	lr24.classes[0]["hitDiceUsed"] = 6
	Play.long_rest(lr24)
	ok("2024: a long rest gives back all 6 hit dice", int(lr24.classes[0].hitDiceUsed) == 0, lr24.classes)
	var lr14 := _pc("2014", "Fighter", 6)
	lr14.classes[0]["hitDiceUsed"] = 6
	Play.long_rest(lr14)
	ok("2014: half of them (3)", int(lr14.classes[0].hitDiceUsed) == 3, lr14.classes)

	# --- rituals ---
	var dm := {"name": "Detect Magic", "level": 1, "ritual": true, "prepared": true}
	var so14 := _pc("2014", "Sorcerer", 3, {"spells": [dm.merged({"source": "Sorcerer"})]})
	ok("2014 sorcerer: no ritual casting", not Play.can_ritual(so14, 0))
	ok("2014 fighter or rogue with a wizard's spells: none either", ["Fighter", "Rogue"].all(func(c): return not Play.can_ritual(_pc("2014", c, 3, {"spells": [dm.merged({"source": c})]}), 0)))
	var cl14 := _pc("2014", "Cleric", 3, {"spells": [dm.merged({"source": "Cleric"})]})
	ok("2014 cleric, prepared: a ritual", Play.can_ritual(cl14, 0))
	var so24 := _pc("2024", "Sorcerer", 3, {"spells": [dm.merged({"source": "Sorcerer"})]})
	ok("2024 sorcerer, prepared: a ritual", Play.can_ritual(so24, 0))

	# --- Exhaustion's speed ---
	var sp24 := _pc("2024")
	Play.set_exhaustion(sp24, 2)
	ok("2024 Exhaustion 2: speed 30 → 20", _walk(sp24) == 20, Rules.compute(sp24).speeds)
	var sp14 := _pc("2014")
	Play.set_exhaustion(sp14, 1)
	ok("2014 Exhaustion 1: speed 30", _walk(sp14) == 30)
	Play.set_exhaustion(sp14, 2)
	ok("2014 Exhaustion 2: speed halved, 15", _walk(sp14) == 15, Rules.compute(sp14).speeds)

	# --- spell data ---
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/srd_spells.json"))
	ok("2024 Prayer of Healing: 2d8, 10 minutes", str(data["2024"]["prayer of healing"].healing) == "2d8" and str(data["2024"]["prayer of healing"].castingTime) == "10 minutes")
	ok("2014 Shapechange: no save", data["2014"]["shapechange"].save == null)

	# --- Reckless Attack ---
	var bb := _pc("2014", "Barbarian", 5, {"items": [{"name": "Greataxe", "equipped": true, "weapon": {"damage": "1d12", "damageType": "slashing", "attack": "melee", "category": "martial", "properties": ["Heavy", "Two-Handed"]}}]})
	var atk: Dictionary = {}
	for a in Rules.compute(bb).attacks:
		if str(a.name) == "Greataxe":
			atk = a
	ok("a greataxe attacks with Strength", str(atk.get("ab", "")) == "str", atk)
	bb.state["effects"] = ["Reckless Attack"]  # switched on in Status
	var sh = load("res://ui/sheet.gd").new().setup(bb)
	root.add_child(sh)
	await _frames()
	ok("Reckless on, a Strength melee attack: advantage", "Reckless Attack" in Play.d20_effects(bb, "attack", sh._reckless_ab(atk)).adv)
	ok("2014, a ranged attack: not reckless", sh._reckless_ab({"ab": "str", "ranged": true}) == "")
	ok("a DEX attack: not reckless", sh._reckless_ab({"ab": "dex"}) == "")

	# --- concentration: a save for each hit; − taps add up ---
	bb.state.erase("effects")
	bb.state["concentration"] = "Bless"
	sh._conc_hit(12)
	sh._conc_hit(12)
	sh._conc_ask()
	await _frames()
	ok("two hits of 12: a save each, DC 10 and DC 10", _labels(root).any(func(l): return str(l.text).contains("a CON save for each hit, DC 10 and 10")))
	for l in _labels(root):
		if str(l.text) == "Kept it":
			var c: Node = l
			while c != null and not (c is Control and not (c as Control).gui_input.get_connections().is_empty()):
				c = c.get_parent()
			if c != null:
				for down in [true, false]:
					var ev := InputEventMouseButton.new()
					ev.button_index = MOUSE_BUTTON_LEFT
					ev.pressed = down
					c.gui_input.emit(ev)
	await _frames(6)
	sh._conc_hit(1, false)
	sh._conc_hit(1, false)
	sh._conc_hit(1, false)
	sh._conc_ask()
	await _frames()
	ok("three − taps: one save, DC 10", _labels(root).any(func(l): return str(l.text).contains("You took 3 damage") and str(l.text).contains("DC 10")))
	sh.queue_free()
	await _frames()

	# --- Codex's SRD check, 2026-12-17: resistance then vulnerability; temp HP at 0 HP ---
	var rv := _pc("2024", "Fighter", 5, {"modifiers": [{"type": "vulnerability", "subType": "fire"}]})
	Play.set_condition(rv, "Petrified", true)
	var ad: Array = Play.after_defenses(rv, 5, "fire")
	ok("Petrified (resistant to all) and vulnerable to fire: 5 → 2 → 4", int(ad[0]) == 4 and str(ad[1]).contains("resistant") and str(ad[1]).contains("vulnerable"), ad)
	ok("vulnerable alone: 5 → 10", int(Play.after_defenses(_pc("2014", "Fighter", 5, {"modifiers": [{"type": "vulnerability", "subType": "fire"}]}), 5, "fire")[0]) == 10)
	var down := _pc("2014")
	Play.damage(down, 999)
	Play.set_death_saves(down, 3, 0)  # stable
	down.state["tempHp"] = 3
	Play.damage(down, 1)
	ok("stable at 0 HP, 1 damage all taken by temp HP: a failed save, not stable", int(Play.death_saves(down).fail) == 1 and int(Play.death_saves(down).success) == 0 and int(down.state.tempHp) == 2, Play.death_saves(down))

	# --- a save the DM calls for: 2024's Exhaustion off the roll ---
	var sv := _pc("2024", "Fighter", 5, {"abilities": {"str": {"base": 10}, "dex": {"base": 16}, "con": {"base": 14}, "int": {"base": 10}, "wis": {"base": 10}, "cha": {"base": 10}}})
	Play.set_exhaustion(sv, 2)
	var net = load("res://core/table_net.gd").get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.ch = sv
	var h := {"id": "sv1", "save_ab": "dex", "dc": 15, "save_d": 13, "dmg": 10, "type": "fire", "half": true, "from": "Fireball", "to": "Wren"}
	net.take_hit(h)
	await _frames()
	ok("2024, Exhaustion 2, DEX +3, d20 13 vs DC 15: 12, failed", h.get("save_made", true) == false and str(h.get("save_said", "")).contains("− 4 exhaustion = 12"), h.get("save_said", ""))
	var p = load("res://ui/save_ask.gd").new()
	p.setup({}, sv, {"dc": 15, "ask": true}, "dex", 3 - 4)
	root.add_child(p)
	await _frames()
	ok("the save card says the −4 is taken off", p.find_child("SaveMinus", true, false) != null)
	p.queue_free()
	await _frames()
	# --- Codex's midday review, 2026-12-17 ---
	# A roll pad closed: "Not this time" and the one-roll mode come back (Play.unroll).
	var nt := _pc("2014")
	Play.set_exhaustion(nt, 3)
	Play.skip_once(nt, "Exhaustion")
	Play.set_next_roll(nt, "adv")
	var rd := Play.roll_d20(nt, "save", "")
	ok("a roll spends Not this time and the one-roll advantage", not nt.state.has("skipOnce") and Play.next_roll(nt) == "")
	Play.unroll(nt, rd)
	ok("…a closed pad gives both back", Play.d20_effects(nt, "save", "").dis.is_empty() and Play.next_roll(nt) == "adv", nt.state)
	# The death save's own pad, closed (real dice).
	var RollPad = load("res://ui/roll_pad.gd")
	RollPad.set_real_dice(true)
	var dn := _pc("2014")
	Play.set_exhaustion(dn, 3)
	Play.skip_once(dn, "Exhaustion")
	var DS = load("res://ui/death_saves.gd")
	var pend := [true]
	var closed := func():
		var res: Dictionary = await DS.roll(self, {}, dn, true, Callable())
		pend[0] = false
		return res
	closed.call()
	await _frames(4)
	for pd in root.get_children():
		if pd.get_script() == RollPad:
			pd._finish({"cancel": true})
	await _frames(4)
	ok("a death save's pad closed: Not this time on Exhaustion is still there", not pend[0] and (U.ag(dn.state, "skipOnce") as Array).has("Exhaustion"), dn.state)
	# Healed while the pad was up (a friend's Healing Word), then a 1 typed: no failure on a standing
	# character (the review, 2026-12-17).
	var dh := _pc("2014")
	Play.damage(dh, int(Rules.compute(dh).hitPoints.current))
	Play.set_death_saves(dh, 0, 0)
	var pend5 := [true]
	var go5 := func():
		await DS.roll(self, {}, dh, true, Callable())
		pend5[0] = false
	go5.call()
	await _frames(4)
	Play.heal(dh, 5)
	for pd in root.get_children():
		if pd.get_script() == RollPad:
			pd._finish({"n": 1, "total": 1})
	await _frames(4)
	ok("healed while the death save's pad was up: a 1 typed counts for nothing", not pend5[0] and int(Play.death_saves(dh).fail) == 0, Play.death_saves(dh))
	# Concentration with real dice: two hits, the second pad closed: the question again for that one.
	var cc := _pc("2014", "Cleric", 5)
	cc.state["concentration"] = "Bless"
	var sc = load("res://ui/sheet.gd").new().setup(cc)
	root.add_child(sc)
	await _frames()
	sc._conc_roll([30, 12], 99)
	await _frames(4)
	for pd in root.get_children():
		if pd.get_script() == RollPad:
			pd._finish({"n": 20})
	await _frames(4)
	for pd in root.get_children():
		if pd.get_script() == RollPad:
			pd._finish({"cancel": true})
	await _frames(6)
	ok("the second save's pad closed: asked again for the hit of 12, still concentrating", Play.concentration(cc) == "Bless" and _labels(root).any(func(l): return str(l.text).contains("You took 12 damage")), Play.concentration(cc))
	sc.queue_free()
	RollPad.set_real_dice(false)
	await _frames()
	# 2014's smite spells: cast first, the damage on the next hit; 2024's: cast after the hit.
	var Srd = load("res://core/srd_spells.gd")
	ok("2014 Branding Smite: damage later", Srd.damage_when(_pc("2014"), "Branding Smite") == "later")
	ok("2014 Searing Smite (D&D Beyond's): damage later", Srd.damage_when(_pc("2014"), "Searing Smite") == "later")
	ok("2024 Searing Smite: at the cast (after the hit), and its burn again on each of its turns", Srd.damage_when(_pc("2024"), "Searing Smite") == "again")
	ok("2024 Divine Smite: at the cast", Srd.damage_when(_pc("2024"), "Divine Smite") == "")
	# --- Duet's paladin check, 2026-12-17: Reckless Attack ends at the start of your next turn ---
	var Fight = load("res://core/fight.gd")
	var rk := _pc("2014", "Barbarian", 5)
	var rnet = load("res://core/table_net.gd").get_net(self)
	rnet.process_mode = Node.PROCESS_MODE_DISABLED
	rnet.role = ""
	rnet.ch = rk
	rnet.save_cb = func(): pass
	var rf: Dictionary = Fight.start([{"id": "a", "name": "Wren", "owner": rnet.device_id()}, {"id": "b", "name": "Goblin", "art": "goblin"}], rnet.device_id())
	Fight.set_init(rf, "a", 18, 14)
	Fight.set_init(rf, "b", 1, 1)
	Fight.next(rf)
	rnet.fight = rf
	rnet.turn = {}
	Effects.set_on(rk, "Reckless Attack", true)  # before the first turn of the fight
	rnet.my_turn()
	ok("Reckless on before your first turn: still on at it", rnet.is_my_turn() and Effects.is_on(rk, "Reckless Attack"), rf)
	Fight.next(rf)  # the goblin
	ok("…on through the goblin's turn (attacks against you: advantage)", Effects.is_on(rk, "Reckless Attack"))
	Fight.next(rf)  # round 2: yours again
	rnet.my_turn()
	ok("…ends when your next turn starts", rnet.is_my_turn() and not Effects.is_on(rk, "Reckless Attack"), rk.state)
	# The turn bar asks: again this turn? (the user's idea, 2026-12-17) Keep it: on again.
	ok("…and the turn asks whether again", rnet.turn.get("reckless_ask", false) == true, rnet.turn)
	var tui = load("res://ui/turn_ui.gd").new()
	root.add_child(tui)
	tui.set_character(rk, "obsidian")
	tui.active = true
	tui.net = rnet
	await _frames(8)
	var ask: Node = tui.find_child("RecklessAsk", true, false)
	ok("the turn bar: \"Attack recklessly again this turn?\"", ask != null)
	if ask != null:
		_tap_text(ask, "Keep it")
	await _frames(6)
	ok("Keep it: Reckless Attack on again, the question gone", Effects.is_on(rk, "Reckless Attack") and not rnet.turn.has("reckless_ask") and tui.find_child("RecklessAsk", true, false) == null, rk.state)
	tui.queue_free()
	await _frames()
	rnet.my_turn()
	ok("switched on again this turn: stays on for it", Effects.is_on(rk, "Reckless Attack"))
	# Not answered: a folded turn bar shows it as a chip; a Strength attack says it's off.
	Effects.set_on(rk, "Reckless Attack", false)
	rnet.turn["reckless_ask"] = true
	var tui2 = load("res://ui/turn_ui.gd").new()
	root.add_child(tui2)
	tui2.set_character(rk, "obsidian")
	tui2.active = true
	tui2.net = rnet
	tui2._folded = true
	tui2._dirty = true
	await _frames(8)
	ok("the folded turn bar: a Reckless? chip", tui2.find_child("RecklessFolded", true, false) != null)
	tui2.queue_free()
	var rsh = load("res://ui/sheet.gd").new().setup(rk)
	root.add_child(rsh)
	await _frames()
	var hr: Array = await rsh._hit_roll(5, "Greataxe", {"ab": "str"})
	ok("not answered, a Strength attack: \"Reckless Attack: off this turn\"", hr.size() >= 4 and (hr[3] as Array).any(func(x): return str(x[0]).begins_with("Reckless Attack: off")), hr)
	rsh.queue_free()
	await _frames()
	# The app restarted (the turn here starts empty): mid-turn, Reckless switched on this turn stays
	# on; between turns, the next turn still ends it (Codex's review, 2026-12-17).
	Effects.set_on(rk, "Reckless Attack", true)
	rnet.turn = {}
	rnet.my_turn()
	ok("restarted in the same turn: Reckless stays on", Effects.is_on(rk, "Reckless Attack"), rk.state)
	Fight.next(rf)
	Fight.next(rf)
	rnet.turn = {}
	rnet.my_turn()
	ok("restarted between turns: Reckless ends at your next turn all the same", rnet.is_my_turn() and not Effects.is_on(rk, "Reckless Attack") and rnet.turn.get("reckless_ask", false) == true, [rk.state, rnet.turn])
	# --- Duet's classes check, 2026-12-17 ---
	# Flurry of Blows: its two unarmed strikes come after the Attack action's.
	var mk := _pc("2024", "Monk", 5, {"features": [{"name": "Extra Attack"}, {"name": "Flurry of Blows"}]})
	rnet.ch = mk
	rnet.role = "guest"
	rnet._dm = "dmdev"
	rnet.turn = {}
	var mtu: Dictionary = rnet.my_turn()
	mtu["attacks"] = 2
	ok("monk, both attacks made: a third is blocked", rnet.act_block("attack") != "", rnet.act_block("attack"))
	var tui3 = load("res://ui/turn_ui.gd").new()
	root.add_child(tui3)
	tui3.set_character(mk, "obsidian")
	tui3.net = rnet
	tui3._bonus_mark("bonus", "Flurry of Blows")
	ok("Flurry of Blows: two unarmed strikes more", rnet.act_block("attack") == "", rnet.act_block("attack"))
	mtu["attacks"] = 4
	ok("…and then no more", rnet.act_block("attack") != "")
	tui3._bonus_undo()
	mtu["attacks"] = 2
	ok("Flurry not used after all: its strikes go too", rnet.act_block("attack") != "")
	# Flurry's strikes aren't the Attack action's: Action Surge's second action is still there (Codex's
	# review, 2026-12-17).
	tui3._bonus_mark("bonus", "Flurry of Blows")
	mtu["attacks"] = 4
	mtu["surge"] = true
	ok("Attack, Flurry, then Action Surge: an action left (Dash, a spell)", rnet.act_block("action") == "", [rnet.act_block("action"), mtu])
	mtu["attacks"] = 6
	ok("…the second Attack action's two swings: now both used", rnet.act_block("action") != "")
	# 2014 Flurry comes right after the Attack action (SRD 5.1); 2024's needs none first (SRD 5.2).
	var mk14 := _pc("2014", "Monk", 5, {"features": [{"name": "Extra Attack"}, {"name": "Flurry of Blows"}], "resources": [{"name": "Ki", "max": 5, "used": 0, "reset": "short"}]})
	rnet.ch = mk14
	rnet.turn = {}
	rnet.my_turn()
	tui3.set_character(mk14, "obsidian")
	var fl14: Array = tui3._bonus_opts().filter(func(e): return str(e.name) == "Flurry of Blows")
	ok("2014 Flurry before the Attack action: \"Attack first\"", fl14.size() == 1 and str(fl14[0].get("note", "")).begins_with("Attack first"), fl14)
	rnet.turn["attacks"] = 2
	fl14 = tui3._bonus_opts().filter(func(e): return str(e.name) == "Flurry of Blows")
	ok("…after it: no note", fl14.size() == 1 and str(fl14[0].get("note", "")) == "", fl14)
	var mk24 := _pc("2024", "Monk", 5, {"features": [{"name": "Extra Attack"}, {"name": "Flurry of Blows"}], "resources": [{"name": "Focus Points", "max": 5, "used": 0, "reset": "short"}]})
	rnet.ch = mk24
	rnet.turn = {}
	rnet.my_turn()
	tui3.set_character(mk24, "obsidian")
	var fl24: Array = tui3._bonus_opts().filter(func(e): return str(e.name) == "Flurry of Blows")
	ok("2024 Flurry first: no note, no \"after the Attack action\"", fl24.size() == 1 and str(fl24[0].get("note", "")) == "" and not str(fl24[0].line).contains("Attack action"), fl24)
	# --- Duet's SRD gaps, 2026-12-20, #16 and #19: Deflect cuts the damage; Uncanny Dodge needs to see ---
	var RX = load("res://core/reactions.gd")
	var dm14 := _pc("2014", "Monk", 5, {"features": [{"name": "Deflect Missiles"}]})
	var dmx := int(Rules.compute(dm14).abilities.dex.mod)
	var dfl: Array = RX.for_hit(dm14, "piercing", {"kind": "ranged"}).filter(func(r): return str(r.name) == "Deflect Missiles")
	ok("#16: 2014 Deflect Missiles against an arrow: offered", dfl.size() == 1, RX.for_hit(dm14, "piercing", {"kind": "ranged"}))
	ok("#16: …not against a sword", RX.for_hit(dm14, "slashing", {"kind": "melee"}).filter(func(r): return str(r.name) == "Deflect Missiles").is_empty())
	var dback := int(RX.use(dm14, dfl[0], {"taken": 40}).get("back", -1)) if dfl.size() else -1
	ok("#16: …the damage drops by 1d10 + DEX + monk level 5 (given back)", dback >= 1 + dmx + 5 and dback <= 10 + dmx + 5, [dback, dmx])
	var da24 := _pc("2024", "Monk", 5, {"features": [{"name": "Deflect Attacks"}]})
	ok("#16: 2024 Deflect Attacks: piercing and poison yes, fire no", RX.for_hit(da24, "piercing and poison", {}).any(func(r): return str(r.name) == "Deflect Attacks")
		and not RX.for_hit(da24, "fire", {}).any(func(r): return str(r.name) == "Deflect Attacks"))
	da24.features.append({"name": "Deflect Energy"})
	ok("#16: …with Deflect Energy, fire too", RX.for_hit(da24, "fire", {}).any(func(r): return str(r.name) == "Deflect Attacks"))
	var udg := _pc("2014", "Rogue", 5, {"features": [{"name": "Uncanny Dodge"}]})
	var has_ud := func(hh: Dictionary) -> bool: return RX.for_hit(udg, "slashing", hh).any(func(r): return str(r.name) == "Uncanny Dodge")
	ok("#19: Uncanny Dodge against a seen attacker, not an unseen one", has_ud.call({}) and not has_ud.call({"unseen": true}))
	Play.set_condition(udg, "Blinded", true)
	ok("#19: …nor while Blinded", not has_ud.call({}))
	# --- Duet's SRD gaps, 2026-12-20, #3 and #17: the other extra attacks ---
	# 3a: Martial Arts' bonus unarmed strike (2014 after the Attack action, "Attack first" before it).
	var ma14 := _pc("2014", "Monk", 5, {"features": [{"name": "Extra Attack"}, {"name": "Martial Arts", "description": "When you use the Attack action with an unarmed strike or a monk weapon on your turn, you can make one unarmed strike as a bonus action."}]})
	rnet.ch = ma14
	rnet.turn = {}
	rnet.my_turn()
	tui3.set_character(ma14, "obsidian")
	var maro: Array = tui3._bonus_opts().filter(func(e): return str(e.name) == "Martial Arts")
	ok("#3a: 2014 Martial Arts before the Attack action: \"Attack first\"", maro.size() == 1 and str(maro[0].get("note", "")).begins_with("Attack first"), maro)
	rnet.turn["attacks"] = 2
	tui3._bonus_mark("bonus", "Martial Arts")
	ok("#3a: both attacks made, then Martial Arts: one unarmed strike more", rnet.act_block("attack") == "", rnet.act_block("attack"))
	rnet.turn["attacks"] = 3
	ok("#3a: …and then no more", rnet.act_block("attack") != "", rnet.act_block("attack"))
	# Duet's morning look, 2026-12-22, #5: 2014's strike comes after an unarmed strike or a monk weapon,
	# not a longbow; and in neither year in armor or with a shield.
	for y in ["2014", "2024"]:
		var mnk := _pc(y, "Monk", 5, {"features": [{"name": "Extra Attack"}, {"name": "Martial Arts", "description": "You can make one unarmed strike as a bonus action."}, {"name": "Flurry of Blows"}]})
		mnk["items"] = []
		for n in ["Longbow", "Quarterstaff", "Shield", "Leather Armor"]:
			var it: Dictionary = load("res://core/srd_items.gd").find(n, y)
			it.merge({"id": n, "equipped": n in ["Longbow", "Quarterstaff"], "quantity": 1}, true)
			mnk["items"].append(it)
		rnet.ch = mnk
		tui3.set_character(mnk, "obsidian")
		var note_of := func(nm: String) -> String: return str(tui3._bonus_opts().filter(func(e): return str(e.name) == nm)[0].note)
		var swing := func(nm: String) -> void:
			rnet.swung(Rules.compute(mnk).attacks.filter(func(a): return str(a.name) == nm)[0])
			rnet.turn_use("attack")
		var fresh := func() -> void:
			rnet.turn = {}
			rnet.my_turn()
		fresh.call()
		swing.call("Longbow")
		ok("#5a: %s a longbow shot, then Martial Arts" % y, note_of.call("Martial Arts").begins_with("Attack with an unarmed strike or a monk weapon first") == (y == "2014"), note_of.call("Martial Arts"))
		ok("#5a: %s …Flurry of Blows is open" % y, note_of.call("Flurry of Blows") == "", note_of.call("Flurry of Blows"))
		swing.call("Quarterstaff")
		ok("#5a: %s …then the quarterstaff: open" % y, note_of.call("Martial Arts") == "", note_of.call("Martial Arts"))
		fresh.call()
		swing.call("Unarmed Strike")
		ok("#5a: %s an unarmed strike: open" % y, note_of.call("Martial Arts") == "", note_of.call("Martial Arts"))
		fresh.call()
		rnet.turn_use("attack")
		ok("#5a: %s a swing only marked: no word" % y, note_of.call("Martial Arts") == "", note_of.call("Martial Arts"))
		for i in [2, 3]:
			mnk["items"][i].equipped = true
			var row: Dictionary = tui3._bonus_opts().filter(func(e): return str(e.name) == "Martial Arts")[0]
			ok("#5b: %s with %s on: it says so" % [y, mnk["items"][i].name], str(row.note) == "Only without armor or a shield: you have %s on" % mnk["items"][i].name and not row.ok, row)
			mnk["items"][i].equipped = false
	# Flurry of Blows: three strikes from level 10 in 2024 (Heightened Focus), else two.
	for w in [["2014", 10, 2], ["2024", 9, 2], ["2024", 10, 3]]:
		var fm := _pc(w[0], "Monk", w[1], {"features": [{"name": "Extra Attack"}, {"name": "Flurry of Blows"}]})
		rnet.ch = fm
		rnet.turn = {}
		rnet.my_turn()
		tui3.set_character(fm, "obsidian")
		rnet.turn["attacks"] = 2
		var line := str(tui3._bonus_opts().filter(func(e): return str(e.name) == "Flurry of Blows")[0].line)
		tui3._bonus_mark("bonus", "Flurry of Blows")
		rnet.turn["attacks"] = 2 + int(w[2]) - 1
		var open_: bool = rnet.act_block("attack") == ""
		rnet.turn["attacks"] = 2 + int(w[2])
		ok("%s monk %d: Flurry of Blows is %d strikes" % w, open_ and rnet.act_block("attack") != "" and line.contains("three" if w[2] == 3 else "two"), [open_, rnet.act_block("attack"), line])
	# 3e: 2014 Frenzy's melee attack, while raging only.
	var fz := _pc("2014", "Barbarian", 5, {"features": [{"name": "Extra Attack"}, {"name": "Frenzy"}]})
	rnet.ch = fz
	rnet.turn = {}
	rnet.my_turn()
	tui3.set_character(fz, "obsidian")
	rnet.turn["attacks"] = 2
	tui3._bonus_mark("bonus", "Frenzy")
	ok("#3e: Frenzy not raging: no attack more", rnet.act_block("attack") != "", rnet.act_block("attack"))
	rnet.turn = {}
	rnet.my_turn()
	fz.state["effects"] = ["Rage"]
	rnet.turn["attacks"] = 2
	tui3._bonus_mark("bonus", "Frenzy")
	ok("#3e: raging, Frenzy: one melee attack more", rnet.act_block("attack") == "", rnet.act_block("attack"))
	# 3b: Horde Breaker, one more weapon attack a turn.
	var hb := _pc("2014", "Ranger", 5, {"features": [{"name": "Extra Attack"}, {"name": "Horde Breaker"}]})
	rnet.ch = hb
	rnet.turn = {}
	rnet.my_turn()
	rnet.turn["attacks"] = 2
	ok("#3b: Horde Breaker: a third weapon attack after Extra Attack's two", rnet.act_block("attack") == "", rnet.act_block("attack"))
	rnet.turn["attacks"] = 3
	ok("#3b: …not a fourth", rnet.act_block("attack") != "", rnet.act_block("attack"))
	# 3d: Thirsting Blade, Devouring Blade.
	ok("#3d: Thirsting Blade two attacks, Devouring Blade three", [Fight.turn_kit({"features": [{"name": "Thirsting Blade"}]}, {}).attacks, Fight.turn_kit({"features": [{"name": "Thirsting Blade"}, {"name": "Devouring Blade"}]}, {}).attacks] == [2, 3])
	# 3c: a beast's Multiattack in Wild Shape; the kit made anew when the shape changes.
	var bd := _pc("2014", "Druid", 4, {})
	rnet.ch = bd
	rnet.turn = {}
	rnet.my_turn()
	rnet.turn["attacks"] = 1
	ok("#3c: a druid, one attack made: no second", rnet.act_block("attack") != "", rnet.act_block("attack"))
	bd.state["shape"] = {"key": "black-bear", "name": "Black Bear", "temp": 0, "rules": "2014"}
	ok("#3c: …as a black bear (bite and claws): a second", Fight.turn_kit(bd, {}).attacks == 2 and rnet.act_block("attack") == "", [Fight.turn_kit(bd, {}).attacks, rnet.act_block("attack")])
	bd.state.erase("shape")
	# 17: 2024's Monk's Focus: the three rows by name, its counter for their points, no plain row.
	var mfc := _pc("2024", "Monk", 2, {"features": [{"name": "Monk's Focus", "description": "Flurry of Blows. You can expend 1 Focus Point to make two Unarmed Strikes as a Bonus Action."}],
		"resources": [{"name": "Monk's Focus", "max": 2, "used": 0, "reset": "short"}]})
	rnet.ch = mfc
	rnet.turn = {}
	rnet.my_turn()
	tui3.set_character(mfc, "obsidian")
	var mfo: Array = tui3._bonus_opts().map(func(e): return [str(e.name), int(e.get("uses", {}).get("left", -1)) if e.get("uses") is Dictionary else -1])
	ok("#17: 2024 Monk's Focus: Flurry of Blows, Patient Defense, Step of the Wind, each with its 2 points; no Monk's Focus row",
		mfo.filter(func(x): return x[0] in ["Flurry of Blows", "Patient Defense", "Step of the Wind"] and x[1] == 2).size() == 3 and not mfo.any(func(x): return x[0] == "Monk's Focus"), mfo)
	tui3.queue_free()
	# Action Surge spends its use; none left: no chip.
	var fi := _pc("2014", "Fighter", 2, {"features": [{"name": "Action Surge"}], "resources": [{"name": "Action Surge", "max": 1, "used": 0, "reset": "short"}]})
	rnet.ch = fi
	rnet.turn = {}
	var tui4 = load("res://ui/turn_ui.gd").new()
	root.add_child(tui4)
	tui4.set_character(fi, "obsidian")
	tui4.active = true
	tui4.net = rnet
	await _frames(4)
	tui4._action_list()
	await _frames(4)
	var sgc: Node = root.find_child("SurgeChip", true, false)
	ok("Action Surge: the chip in the action list", sgc != null)
	if sgc != null:
		_tap_text(sgc, "Action Surge: one more action")
	await _frames(4)
	ok("…tapped: the use spent, the turn has its second action", int(fi.resources[0].used) == 1 and rnet.turn.get("surge", false) == true, [fi.resources, rnet.turn])
	rnet.turn = {}
	tui4._action_list()
	await _frames(4)
	ok("…none left next turn: no chip", root.find_child("SurgeChip", true, false) == null or not root.find_child("SurgeChip", true, false).is_visible_in_tree())
	tui4._close_pop()
	tui4.queue_free()
	await _frames()
	rnet.role = ""
	rnet._dm = ""
	# A spell's critical hit: every die twice, the bonus once.
	var SheetS = load("res://ui/sheet.gd")
	ok("crit dice: 1d10 + 4 → 2d10 + 4; 2d6 + 1d4 → 4d6 + 2d4", SheetS.crit_dice("1d10 + 4") == "2d10 + 4" and SheetS.crit_dice("2d6 + 1d4") == "4d6 + 2d4", [SheetS.crit_dice("1d10 + 4"), SheetS.crit_dice("2d6 + 1d4")])
	# Fire Bolt on the attacks card: a ranged attack (an enemy within 5 ft gives disadvantage).
	var wz := _pc("2014", "Wizard", 3, {"spells": [{"name": "Fire Bolt", "level": 0, "source": "Wizard", "prepared": true}]})
	load("res://core/srd_spells.gd").fill(wz)
	var fb: Array = Rules.compute(wz).attacks.filter(func(x): return str(x.name) == "Fire Bolt")
	ok("Fire Bolt on the attacks card is ranged", fb.size() == 1 and fb[0].get("ranged", false) == true, fb)
	# Shield with no level 1 slot left but a level 2: still offered, at level 2.
	var sw := _pc("2014", "Wizard", 3, {"spells": [{"name": "Shield", "level": 1, "source": "Wizard", "prepared": true, "castingTime": "1 reaction"}],
		"spellSlots": {"standard": [{"level": 1, "max": 4, "used": 4}, {"level": 2, "max": 2, "used": 0}]}})
	load("res://core/srd_spells.gd").fill(sw)
	var rx: Array = load("res://core/reactions.gd").for_hit(sw, "slashing", {"roll": 15})
	var shd: Array = rx.filter(func(x): return str(x.get("name", "")) == "Shield")
	ok("Shield, level 1 slots spent, a level 2 left: offered at level 2", shd.size() == 1 and int(shd[0].level) == 2, rx)
	# The UI audit #10 (the user's pick B, 2026-12-20: mockups/shots/app/ui-audit-10-cast-no-slot.jpg): the
	# Spells tab's Cast with its level's slots spent asks the rail's question (before: it opened the spell).
	var mm10 := _pc("2014", "Wizard", 3, {"spells": [{"name": "Magic Missile", "level": 1, "source": "Wizard", "prepared": true, "castingTime": "1 action"}],
		"spellSlots": {"standard": [{"level": 1, "max": 4, "used": 4}, {"level": 2, "max": 3, "used": 0}]}})
	mm10["id"] = "mm10"
	load("res://core/srd_spells.gd").fill(mm10)
	var sh10 = load("res://ui/sheet.gd").new().setup(mm10)
	root.add_child(sh10)
	await _frames(4)
	var mi := -1
	for k in sh10.s.spells.size():
		if str(sh10.s.spells[k].name) == "Magic Missile":
			mi = k
	var cb: Control = sh10._spell_button(mi) if mi >= 0 else null
	if cb != null:
		sh10.add_child(cb)
		for pressed10 in [true, false]:
			var ev10 := InputEventMouseButton.new()
			ev10.button_index = MOUSE_BUTTON_LEFT
			ev10.pressed = pressed10
			cb.gui_input.emit(ev10)
	await _frames(4)
	var said10: Array = _labels(root).map(func(l): return str(l.text))
	ok("UI audit #10: the Spells tab's Cast, level 1 slots spent: \"No level 1 slots left. Cast it with a higher slot?\", Magic Missile, level 2 (3 left)",
		cb != null and said10.has("No level 1 slots left. Cast it with a higher slot?") and said10.has("Magic Missile, level 2 (3 left)"), said10.filter(func(x): return x.contains("slot") or x.contains(" left)")))
	_tap_text(root, "Not now")
	await _frames(2)
	sh10.queue_free()
	await _frames(2)
	# --- The UI audit #9 (the user's pick B, 2026-12-20: mockups/shots/app/ui-audit-09-free-actions.jpg):
	# in a fight, Status's Rage and item switches and Gear's Drink go through the turn (the bonus action
	# marked, the turn lock); a hold just switches (a fix-up); out of a fight, free ---
	var b9 := _pc("2014", "Barbarian", 5, {"features": [{"name": "Rage"}], "resources": [{"name": "Rage", "max": 3, "used": 0, "reset": "long"}],
		"items": [{"id": "pot9", "name": "Potion of Healing", "quantity": 2}, {"id": "ft9", "name": "Flame Tongue", "equipped": true, "requiresAttunement": true, "attuned": true}]})
	b9["id"] = "b9"
	var keep9 := [rnet.ch, rnet.fight, rnet.turn, rnet.role, rnet.dm]
	rnet.ch = b9
	rnet.role = "guest"  # at a table: the turn lock is on (none without one)
	rnet.dm = "dm-elsewhere"
	var f9: Dictionary = Fight.start([{"id": "a9", "name": "Bors", "owner": rnet.device_id()}, {"id": "g9", "name": "Goblin", "art": "goblin"}], rnet.device_id())
	Fight.set_init(f9, "a9", 18, 14)
	Fight.set_init(f9, "g9", 1, 1)
	Fight.next(f9)
	rnet.fight = f9
	rnet.turn = {}
	var sh9 = load("res://ui/sheet.gd").new().setup(b9)
	root.add_child(sh9)
	var tu9 = load("res://ui/turn_ui.gd").new()
	root.add_child(tu9)
	tu9.set_character(b9, "obsidian")
	tu9.active = true
	tu9.net = rnet
	await _frames(6)
	var menu9 := func(head: String) -> Node:  # a part of the Status menu, by its heading
		for l in _labels(sh9):
			if str(l.text) == head:
				return l.get_parent()
		return null
	sh9._status_menu()
	await _frames(4)
	_tap_text(menu9.call("ABILITIES IN PLAY"), "Rage")
	await _frames(4)
	ok("UI audit #9: in a fight, my turn: Status's Rage on marks the bonus action", rnet.is_my_turn() and Effects.is_on(b9, "Rage") and rnet.my_turn().get("bonus", false) == true
		and str(rnet.my_turn().get("bonus_by", "")) == "Rage", [Effects.is_on(b9, "Rage"), rnet.my_turn()])
	ok("UI audit #9: …and Status stays open, Rage on in it", menu9.call("ABILITIES IN PLAY") != null and _labels(menu9.call("ABILITIES IN PLAY")).any(func(l): return str(l.text) == "Rage"))
	f9.cur = "g9"  # the goblin's turn
	_tap_text(menu9.call("ITEMS IN PLAY"), "Flame Tongue")
	await _frames(4)
	var ft9: Dictionary = Play.item(b9, "ft9")
	ok("UI audit #9: not my turn: Status's Flame Tongue isn't lit (the turn lock says why)", not load("res://core/item_play.gd").switches(b9).any(func(w): return str(w.id) == "ft9" and w.on)
		and str(rnet.alert.get("text", "")) != "", [rnet.alert, ft9])
	# A hold (a right-click): Just switch it, without the turn.
	sh9._status_menu()
	await _frames(4)
	var ft_chip: Control = null
	for l in _labels(menu9.call("ITEMS IN PLAY")):
		if str(l.text) == "Flame Tongue":
			ft_chip = l
			while ft_chip != null and ft_chip.gui_input.get_connections().size() < 2:
				ft_chip = ft_chip.get_parent() as Control
	if ft_chip != null:
		var rc := InputEventMouseButton.new()
		rc.button_index = MOUSE_BUTTON_RIGHT
		rc.pressed = true
		ft_chip.gui_input.emit(rc)
	await _frames(4)
	ok("UI audit #9: a hold on it: Just switch it", ft_chip != null and _labels(root).any(func(l): return str(l.text) == "Just switch it"))
	_tap_text(root, "Just switch it")
	await _frames(4)
	ok("UI audit #9: Just switch it: lit, no turn used", load("res://core/item_play.gd").switches(b9).any(func(w): return str(w.id) == "ft9" and w.on))
	# Out of a fight: free, as before.
	rnet.fight = {}
	await _frames(2)
	sh9._status_menu()
	await _frames(4)
	_tap_text(menu9.call("ITEMS IN PLAY"), "Flame Tongue")
	await _frames(4)
	ok("UI audit #9: out of a fight: Status's Flame Tongue put out, free", not load("res://core/item_play.gd").switches(b9).any(func(w): return str(w.id) == "ft9" and w.on))
	# Gear's Drink, in a fight on my turn: the turn's potion step (the bonus action by 2014's table rule here: the action).
	rnet.fight = f9
	f9.cur = "a9"
	rnet.turn = {}
	ok("UI audit #9: Gear's Drink in a fight: the turn's potion step opens", sh9._through_turn("potion", "pot9") and is_instance_valid(tu9._pop) and _labels(tu9._pop).any(func(l): return str(l.text).begins_with("Potion of Healing")),
		_labels(tu9._pop).map(func(l): return str(l.text)) if is_instance_valid(tu9._pop) else [])
	tu9._close_pop()
	tu9.queue_free()
	sh9.queue_free()
	rnet.ch = keep9[0]
	rnet.fight = keep9[1]
	rnet.turn = keep9[2]
	rnet.role = keep9[3]
	rnet.dm = keep9[4]
	await _frames(2)
	# --- Gear's Use one in a fight (the user's test, 2026-12-20: Rations used from Gear left nothing in
	# the combat history and the turn still had 2 attacks; "we need to check the SRD, it may fall under use
	# an item / object"). By the item's own words, each year (core/gear_use.gd turn_of): SRD 5.1's Use an
	# Object and SRD 5.2's Utilize take the action; one object a turn is free, with its line for the DM ---
	var GU = load("res://core/gear_use.gd")
	var u14 := _pc("2014")
	var u24 := _pc("2024")
	ok("Gear in a fight: Rations, a Torch: the free object interaction, both years (no words give them an action)",
		[GU.turn_of(u14, {"id": "x", "name": "Rations (1 day)"}), GU.turn_of(u24, {"id": "x", "name": "Rations"}), GU.turn_of(u14, {"id": "x", "name": "Torch"})] == ["", "", ""])
	ok("…arrows: part of the attack (no line)", GU.turn_of(u14, {"id": "x", "name": "Arrows (20)"}) == "ammo")
	ok("…Basic Poison: 2014 the action (\"Applying the poison takes an action\"), 2024 the bonus action (\"As a Bonus Action\")",
		[GU.turn_of(u14, {"id": "x", "name": "Poison, Basic (vial)"}), GU.turn_of(u24, {"id": "x", "name": "Basic Poison"})] == ["action", "bonus"])
	ok("…a potion with no Drink: the rules (2014 the action, 2024 a bonus action), or the table's rule",
		[GU.turn_of(u14, {"id": "x", "name": "Potion of Poison", "type": "Potion"}), GU.turn_of(u24, {"id": "x", "name": "Potion of Poison", "type": "Potion"}),
		GU.turn_of(u14, {"id": "x", "name": "Potion of Poison", "type": "Potion"}, "bonus")] == ["action", "bonus", "bonus"])
	ok("…a Spell Scroll: its spell's casting time, both years (Healing Word: a bonus action)",
		[GU.turn_of(u14, {"id": "x", "name": "Spell Scroll (Healing Word)", "type": "Scroll"}), GU.turn_of(u24, {"id": "x", "name": "Spell Scroll (Healing Word)", "type": "Scroll"}),
		GU.turn_of(u24, {"id": "x", "name": "Spell Scroll (Fireball)", "type": "Scroll"})] == ["bonus", "bonus", "action"])
	ok("…a magic item by its own words (\"you can use an action\", \"take a Magic action\", \"use your reaction\"); someone else's action isn't yours",
		[GU.turn_of(u14, {"id": "x", "name": "Wand of Secrets", "magic": true, "description": "While holding it, you can use an action to expend 1 of its charges"}),
		GU.turn_of(u24, {"id": "x", "name": "Wand of Secrets", "magic": true, "description": "<p>While holding it, you can take a Magic action to expend 1 charge</p>"}),
		GU.turn_of(u14, {"id": "x", "name": "Ring of Evasion", "magic": true, "description": "you can use your reaction to expend 1 of its charges to succeed on that saving throw"}),
		GU.turn_of(u14, {"id": "x", "name": "Drow Poison", "type": "Poison", "description": "The creature wakes up if it takes damage or if another creature takes an action to shake it awake."})] == ["action", "action", "reaction", ""])
	var b10 := _pc("2014", "Fighter", 5, {"items": [{"id": "ra10", "name": "Rations (1 day)", "quantity": 3}, {"id": "to10", "name": "Torch", "quantity": 5},
		{"id": "ca10", "name": "Caltrops (bag of 20)", "quantity": 20}, {"id": "bp10", "name": "Basic Poison", "quantity": 2},
		{"id": "dg10", "name": "Dagger", "quantity": 1, "equipped": true, "weapon": {"damage": "1d4", "damageType": "Piercing"}},
		{"id": "hk10", "name": "Healer's Kit", "quantity": 1, "charges": {"max": 10, "used": 0}}]})
	b10["id"] = "b10"
	b10.identity["name"] = "Bee"
	ok("…caltrops in the pack: the turn's own Use an object row", GU.turn_of(b10, b10.items[2]) == "gear")
	var keep10 := [rnet.ch, rnet.fight, rnet.turn, rnet.role, rnet.dm]
	rnet.ch = b10
	rnet.role = "guest"  # at a table: the turn lock is on
	rnet.dm = "dm-elsewhere"
	var f10: Dictionary = Fight.start([{"id": "a10", "name": "Bee", "owner": rnet.device_id()}, {"id": "g10", "name": "Goblin", "art": "goblin"}], rnet.device_id())
	Fight.set_init(f10, "a10", 18, 14)
	Fight.set_init(f10, "g10", 1, 1)
	Fight.next(f10)
	rnet.fight = f10
	rnet.turn = {}
	var sh10b = load("res://ui/sheet.gd").new().setup(b10)
	root.add_child(sh10b)
	var tu10 = load("res://ui/turn_ui.gd").new()
	root.add_child(tu10)
	tu10.set_character(b10, "obsidian")
	tu10.active = true
	tu10.net = rnet
	await _frames(6)
	var lines10 := func() -> Array: return rnet.combat_log.filter(func(x): return str(x.get("k", "")) == "gear")
	var use10 := func(id: String, btn := "Use one"):
		sh10b._item_pop(id)
		await _frames(3)
		_tap_text(root, btn)
		await _frames(4)
	var n10: int = lines10.call().size()
	await use10.call("ra10")
	var gl: Array = lines10.call()
	var tu: Dictionary = rnet.my_turn()
	ok("Gear's Use one, in a fight on my turn: Rations eaten, no action (the 2 attacks still there), and the history says so (\"Bee · Rations: no action\")",
		int(Play.item(b10, "ra10").quantity) == 2 and not tu.get("action", false) and int(tu.get("attacks", 0)) == 0 and gl.size() == n10 + 1
		and str(gl[-1].get("name", "")) == "Rations (1 day)" and str(gl[-1].get("who", "")) == "Bee" and str(gl[-1].get("said", "")).begins_with("no action"), [gl.slice(n10), tu])
	await use10.call("to10")
	gl = lines10.call()
	tu = rnet.my_turn()
	ok("…a second object this turn (a Torch): it takes the action (SRD 5.1 \"more than one object\", 5.2 \"a second object\"), said in the history",
		int(Play.item(b10, "to10").quantity) == 4 and tu.get("action", false) and (tu.did as Array).has("Use an object: Torch") and gl.size() == n10 + 2
		and str(gl[-1].get("said", "")).contains("second object"), [gl.slice(n10), tu])
	await use10.call("ra10")
	ok("…a third, the action used: the turn lock says no, nothing eaten, no line", int(Play.item(b10, "ra10").quantity) == 2 and lines10.call().size() == n10 + 2
		and str(rnet.alert.get("text", "")) == "Your action is used.", [rnet.alert, lines10.call().size()])
	var back10: String = tu10._bonus_undo("act_undo")  # the Action's "Not used after all"
	ok("…Not used after all: the Torch back in the pack, the action back", int(Play.item(b10, "to10").quantity) == 5 and not rnet.my_turn().get("action", false)
		and back10.contains("Torch"), [back10, rnet.my_turn()])
	rnet.turn = {}  # a fresh turn
	await use10.call("ca10")
	gl = lines10.call()
	tu = rnet.my_turn()
	ok("Caltrops from Gear: the turn's own Use an object row (the action; laid down, not used up), its line in the history",
		tu.get("action", false) and (tu.did as Array).has("Use an object: Caltrops") and int(Play.item(b10, "ca10").quantity) == 20 and gl.size() == n10 + 3
		and str(gl[-1].get("name", "")) == "Caltrops", [gl.slice(n10), tu])
	# 2024: Basic Poison is a bonus action (SRD 5.2 "As a Bonus Action, you can use a vial of Basic Poison").
	b10.meta["rules"] = "2024"
	await use10.call("bp10")
	_tap_text(root, "Dagger", true)  # "on which weapon?" (the question's, not the Attacks card's)
	await _frames(4)
	tu = rnet.my_turn()
	gl = lines10.call()
	ok("2024: Basic Poison from Gear: the bonus action, one used, its line (\"it takes the bonus action\")",
		tu.get("bonus", false) and (tu.did as Array).has("Bonus: Basic Poison") and int(Play.item(b10, "bp10").quantity) == 1 and gl.size() == n10 + 4
		and str(gl[-1].get("said", "")) == "it takes the bonus action", [gl.slice(n10), tu])
	b10.meta["rules"] = "2014"
	# A Healer's Kit: the turn's own row, which asks who (SRD 5.1 "expend one use of the kit to stabilize a
	# creature that has 0 hit points"). Nobody is down here, so nothing is spent (it was, until the SRD read of
	# section 7, 2026-12-25; tests/equipment_check.gd has someone down).
	rnet.turn = {}
	await use10.call("hk10", "Use 1")
	tu = rnet.my_turn()
	gl = lines10.call()
	ok("A Healer's Kit from Gear (Use 1), nobody down: said so, no action, none of its 10 uses spent, no line",
		not tu.get("action", false) and int(Play.item(b10, "hk10").charges.used) == 0 and gl.size() == n10 + 4
		and str(rnet.alert.get("text", "")) == "Nobody in this fight is down.", [gl.slice(n10), tu, Play.item(b10, "hk10"), rnet.alert])
	# Not my turn: the turn lock says no, a ration too (the free object is on your turn).
	f10.cur = "g10"
	await use10.call("ra10")
	ok("Not my turn: Gear's Rations not eaten (the turn lock says why), no line", int(Play.item(b10, "ra10").quantity) == 2 and lines10.call().size() == n10 + 4
		and str(rnet.alert.get("text", "")).begins_with("Not your turn"), [rnet.alert, Play.item(b10, "ra10")])
	# A hold (a right-click): Just use it, free, no line (a fix-up).
	sh10b._item_pop("ra10")
	await _frames(3)
	var ub: Control = null
	for l in _labels(root):
		if str(l.text) == "Use one":
			ub = l
			while ub != null and ub.gui_input.get_connections().size() < 2:
				ub = ub.get_parent() as Control
	if ub != null:
		var rc10 := InputEventMouseButton.new()
		rc10.button_index = MOUSE_BUTTON_RIGHT
		rc10.pressed = true
		ub.gui_input.emit(rc10)
	await _frames(4)
	ok("…a hold on Use one: Just use it", ub != null and _labels(root).any(func(l): return str(l.text) == "Just use it"))
	_tap_text(root, "Just use it")
	await _frames(4)
	ok("…Just use it: eaten, no turn, no line", int(Play.item(b10, "ra10").quantity) == 1 and lines10.call().size() == n10 + 4, Play.item(b10, "ra10"))
	# Out of a fight: free, as before, no line.
	rnet.fight = {}
	await _frames(2)
	await use10.call("to10")
	ok("Out of a fight: Gear's Use one, free as before, no line", int(Play.item(b10, "to10").quantity) == 4 and lines10.call().size() == n10 + 4, Play.item(b10, "to10"))
	tu10.queue_free()
	sh10b.queue_free()
	rnet.ch = keep10[0]
	rnet.fight = keep10[1]
	rnet.turn = keep10[2]
	rnet.role = keep10[3]
	rnet.dm = keep10[4]
	await _frames(2)
	# Rage ends at 0 HP (knocked unconscious).
	var rg := _pc("2014", "Barbarian", 5, {"features": [{"name": "Rage"}]})
	Effects.set_on(rg, "Rage", true)
	Play.damage(rg, int(Rules.compute(rg).hitPoints.current) + 2)  # down, not killed outright
	ok("raging, dropped to 0 HP: Rage ends", not Effects.is_on(rg, "Rage") and "Unconscious" in Play.conditions(rg), rg.state)
	# --- Duet's night list, 2026-12-18 ---
	# Rage in heavy armour: none of its benefits (2014); 2024 can't start one in it.
	var plate := {"id": "pl", "name": "Plate", "equipped": true, "armor": {"type": "heavy", "ac": 18, "strength": 15}}
	var rh := _pc("2014", "Barbarian", 5, {"features": [{"name": "Rage"}], "items": [plate.duplicate(true)]})
	var said_h := Effects.set_on(rh, "Rage", true)
	ok("2014, raging in plate: no resistance, no extra damage, no advantage, and it says so", Effects.is_on(rh, "Rage") and Effects.resists(rh).is_empty() and Effects.melee_bonus(rh) == 0
		and Effects.adv_for(rh, "save", "str").is_empty() and Rules.compute(rh).defenses.resistances.is_empty() and said_h.contains("none of its benefits"), [Effects.resists(rh), Effects.melee_bonus(rh), said_h])
	rh.items[0].equipped = false
	ok("…plate off: all three back", Effects.resists(rh).size() == 3 and Effects.melee_bonus(rh) == 2 and Effects.adv_for(rh, "save", "str") == ["Rage"], [Effects.resists(rh), Effects.melee_bonus(rh)])
	var rh24 := _pc("2024", "Barbarian", 5, {"features": [{"name": "Rage"}], "items": [plate.duplicate(true)], "resources": [{"name": "Rage", "max": 3, "used": 0, "reset": "long"}]})
	var said24 := Effects.set_on(rh24, "Rage", true)
	ok("2024, in plate: Rage can't start, no use spent", not Effects.is_on(rh24, "Rage") and said24.begins_with("No rage") and int(rh24.resources[0].used) == 0, [said24, rh24.resources])
	# A Monk's Unarmored Defense doesn't count with a shield; a Barbarian's does.
	var shield_i := {"id": "sh", "name": "Shield", "equipped": true, "armor": {"type": "shield", "ac": 2}}
	var abil := {"str": {"base": 10}, "dex": {"base": 16}, "con": {"base": 14}, "int": {"base": 10}, "wis": {"base": 14}, "cha": {"base": 10}}
	var ud := func(ab: String) -> Dictionary: return {"type": "set", "subType": "unarmored-armor-class", "ability": ab, "value": 0, "source": "class", "from": "Unarmored Defense"}
	var mac := _pc("2014", "Monk", 5, {"abilities": abil.duplicate(true), "items": [shield_i.duplicate()], "modifiers": [ud.call("wis")]})
	ok("monk DEX 16 WIS 14 with a shield: AC 15 (10 + 3, the shield's 2), not 17", int(Rules.compute(mac).armorClass.total) == 15, Rules.compute(mac).armorClass)
	mac.items[0].equipped = false
	ok("…without it: 15 (10 + 3 + 2)", int(Rules.compute(mac).armorClass.total) == 15, Rules.compute(mac).armorClass)
	var bac := _pc("2024", "Barbarian", 5, {"abilities": abil.duplicate(true), "items": [shield_i.duplicate()], "modifiers": [ud.call("con")]})
	ok("barbarian DEX 16 CON 14 with a shield: AC 17 (10 + 3 + 2, the shield's 2)", int(Rules.compute(bac).armorClass.total) == 17, Rules.compute(bac).armorClass)
	# Raging: no reaction spells either (Shield on the hit card).
	sw.state["effects"] = ["Rage"]
	ok("raging: Shield not offered on a hit", load("res://core/reactions.gd").for_hit(sw, "slashing", {"roll": 15}).filter(func(x): return str(x.get("name", "")) == "Shield").is_empty())
	sw.state["effects"] = []
	rnet.fight = {}
	rnet.turn = {}
	rnet.ch = {}
	# Scorching Ray: each ray to the DM's device on its own, with its roll; a natural 1 sends nothing,
	# a natural 20 is a critical. A spell attack whose pad was closed sends nothing (Codex's review,
	# 2026-12-17: all three rays went as one hit with no roll; a closed pad's damage went as a hit).
	var sr := _pc("2014", "Wizard", 5, {"spells": [{"name": "Scorching Ray", "level": 2, "source": "Wizard", "prepared": true},
		{"name": "Fire Bolt", "level": 0, "source": "Wizard", "prepared": true}, {"name": "Guiding Bolt", "level": 1, "source": "Cleric", "prepared": true}, {"name": "Bless", "level": 1, "source": "Cleric", "prepared": true}],
		"spellSlots": {"standard": [{"level": 1, "max": 4, "used": 0}, {"level": 2, "max": 3, "used": 0}]}})
	load("res://core/srd_spells.gd").fill(sr)
	sr["maps"] = [{"map": "user://t.jpg", "table": true, "tokens": [{"id": "me1", "name": "Wren", "me": true, "c": 1, "r": 1, "target": "b1"},
		{"id": "b1", "name": "Sorrel", "art": "bandit", "c": 4, "r": 1, "hp": 30}]}]
	rnet.role = "guest"
	rnet._dm = "dmdev"
	rnet.ch = sr
	rnet.shared_file = "t.jpg"
	var Sub := GDScript.new()
	Sub.source_code = "extends \"res://ui/sheet.gd\"\nvar fake := []\nvar fx := {}\nfunc _hit_roll(bonus: int, title := \"Attack\", a := {}) -> Array:\n\treturn fake.pop_front() if fake.size() else []\n" \
		+ "func _target_fx(a := {}) -> Dictionary:\n\treturn fx if fx.size() else super(a)\n"
	Sub.reload()
	var ss = Sub.new().setup(sr)
	root.add_child(ss)
	await _frames()
	var si := {}
	for j in ss.s.spells.size():
		si[str(ss.s.spells[j].name)] = j
	ss.fake = [["To hit: 15", 15, 10, []], ["To hit: 4", 4, 1, []], ["To hit: 27", 27, 20, []]]
	rnet._out.clear()
	await ss._cast(int(si.get("Scorching Ray", -1)), 2)
	await _frames()
	var sent: Array = rnet._out.map(func(b): return JSON.parse_string((b as PackedByteArray).get_string_from_utf8()) if b is PackedByteArray else b) \
		.filter(func(m): return m is Dictionary and m.get("m") is Dictionary and str(m.m.get("t", "")) == "attack").map(func(m): return m.m.r)
	ok("Scorching Ray: two rays sent on their own (the natural 1 not), each with its roll", sent.size() == 2 and int(sent[0].get("roll", -1)) == 15 and int(sent[1].get("roll", -1)) == 27, sent)
	ok("…the natural 20 a critical: its dice twice (4d6: 4 or more)", sent.size() == 2 and sent[1].get("crit", false) == true and sent[0].get("crit", true) == false and int(sent[1].dmg) >= 4, sent)
	ss.fake = []
	rnet._out.clear()
	await ss._cast(int(si.get("Fire Bolt", -1)), 0)
	await _frames()
	sent = rnet._out.map(func(b): return JSON.parse_string((b as PackedByteArray).get_string_from_utf8()) if b is PackedByteArray else b) \
		.filter(func(m): return m is Dictionary and m.get("m") is Dictionary and str(m.m.get("t", "")) == "attack")
	ok("Fire Bolt, its to-hit pad closed: nothing sent to the DM", sent.is_empty(), sent)
	ok("…and \"Not cast\" said", _labels(root).any(func(l): return str(l.text).begins_with("Not cast: the to-hit roll was closed")))
	rnet._out.clear()
	await ss._cast(int(si.get("Guiding Bolt", -1)), 1)
	await _frames()
	sent = rnet._out.map(func(b): return JSON.parse_string((b as PackedByteArray).get_string_from_utf8()) if b is PackedByteArray else b) \
		.filter(func(m): return m is Dictionary and m.get("m") is Dictionary and str(m.m.get("t", "")) == "attack")
	ok("Guiding Bolt, its pad closed: nothing sent, the 1st-level slot back", sent.is_empty() and int(sr.spellSlots.standard[0].used) == 0, [sent, sr.spellSlots])
	ok("…said: \"Given back: your 1st-level slot.\"", _labels(root).any(func(l): return str(l.text).contains("Given back: your 1st-level slot.")))
	# Paralyzed and within 5 ft: a spell attack's hit is a critical too, its dice doubled; the DM's card
	# still compares the roll (crit stays the natural 20). Duet's night list, 2026-12-18.
	var attacks_sent := func() -> Array:
		return rnet._out.map(func(b): return JSON.parse_string((b as PackedByteArray).get_string_from_utf8()) if b is PackedByteArray else b) \
			.filter(func(m): return m is Dictionary and m.get("m") is Dictionary and str(m.m.get("t", "")) == "attack").map(func(m): return m.m.r)
	ss.fx = {"crit": true}
	ss.fake = [["To hit: 15", 15, 10, []]]
	rnet._out.clear()
	await ss._cast(int(si.get("Fire Bolt", -1)), 0)
	await _frames()
	sent = attacks_sent.call()
	ok("Fire Bolt at a paralyzed one within 5 ft: 4d10 (its 2d10 doubled), not sent as a natural 20", sent.size() == 1 and sent[0].get("crit", true) == false and JSON.stringify(sent[0]).contains("4d10"), sent)
	ss.fake = [["To hit: 15", 15, 10, []], ["To hit: 16", 16, 11, []], ["To hit: 17", 17, 12, []]]
	rnet._out.clear()
	await ss._cast(int(si.get("Scorching Ray", -1)), 2)
	await _frames()
	sent = attacks_sent.call()
	ok("…Scorching Ray at it: each ray 4d6, none a natural 20", sent.size() == 3 and sent.all(func(x): return JSON.stringify(x).contains("4d6") and x.get("crit", true) == false), sent)
	ss.fx = {}
	# Raging: no spells, from the spell list or the attacks card.
	sr.state["effects"] = ["Rage"]
	ss.fake = [["To hit: 15", 15, 10, []]]
	rnet._out.clear()
	var used_r := int(sr.spellSlots.standard[0].used)
	await ss._cast(int(si.get("Guiding Bolt", -1)), 1)
	await _frames()
	ok("raging: Guiding Bolt not cast, no slot spent, and it says why", attacks_sent.call().is_empty() and int(sr.spellSlots.standard[0].used) == used_r and ss.fake.size() == 1
		and _labels(root).any(func(l): return str(l.text).contains("You can't cast spells while raging.")), [attacks_sent.call(), sr.spellSlots, ss.fake])
	var fb_a: Array = Rules.compute(sr).attacks.filter(func(x): return str(x.name) == "Fire Bolt")
	for way in ["card", "rail"]:
		ss.fake = [["To hit: 15", 15, 10, []]]
		rnet._out.clear()
		if way == "card":
			await ss._roll_attack(fb_a[0])
		else:
			await ss.rail_attack(fb_a[0])
		await _frames()
		ok("raging: Fire Bolt from the %s not rolled" % ("attacks card" if way == "card" else "rail"), fb_a.size() == 1 and attacks_sent.call().is_empty() and ss.fake.size() == 1, [fb_a.size(), attacks_sent.call(), ss.fake])
	sr.state["effects"] = []
	# Eldritch Blast at level 5 from the Spells tab or Cast: two beams, each its own roll, as from the
	# Attacks card; the turn lock lets the second through, not a third (Duet's SRD gaps, 2026-12-20, #2).
	var ew := _pc("2014", "Warlock", 5, {"spells": [{"name": "Eldritch Blast", "level": 0, "source": "Warlock", "prepared": true}]})
	load("res://core/srd_spells.gd").fill(ew)
	ew["maps"] = sr.maps.duplicate(true)
	rnet.ch = ew
	var SubEb := GDScript.new()  # its aim taken as Sorrel (the beams are what's checked here)
	SubEb.source_code = Sub.source_code + "func _aim_first(what: String, reach_ft: int, max_ft := -1, many := false) -> String:\n\treturn \" → Sorrel\"\n"
	SubEb.reload()
	var es = SubEb.new().setup(ew)
	root.add_child(es)
	await _frames()
	var ebi := -1
	for j in es.s.spells.size():
		if str(es.s.spells[j].name) == "Eldritch Blast":
			ebi = j
	rnet.fight = {"on": true, "id": "feb", "round": 1, "cur": "me1", "list": [{"id": "me1", "name": "Wren", "dev": rnet.device_id()}, {"id": "b1", "name": "Sorrel", "dev": ""}]}  # the map's tokens: a target in this fight
	rnet.turn = {}
	es.fake = [["To hit: 15", 15, 10, []], ["To hit: 16", 16, 11, []], ["To hit: 17", 17, 12, []]]
	rnet._out.clear()
	for k in 3:
		await es._cast(ebi, -1)
		await _frames()
	sent = attacks_sent.call()
	ok("#2: Eldritch Blast (Warlock 5) cast from the Spells tab three times: two beams sent, each its own roll; no third", ebi >= 0 and sent.size() == 2 and int(sent[0].get("roll", -1)) == 15 and int(sent[1].get("roll", -1)) == 16 and es.fake.size() == 1,
		[ebi, sent, es.fake.size()])
	es.queue_free()
	rnet.fight = {}
	rnet.turn = {}
	rnet.ch = sr
	# The UI audit #3 (the user's pick B, 2026-12-20: mockups/shots/app/ui-audit-03-attack-tap.jpg): the
	# Attacks card's to-hit tap is the whole attack, as the rail: the to-hit and its damage sent at once.
	ss.fx = {}
	ss.fake = [["To hit: 15", 15, 10, []]]
	rnet._out.clear()
	var fb_hit := _card_hit(ss, "Fire Bolt")
	if fb_hit != null:
		for pressed3 in [true, false]:
			var ev3 := InputEventMouseButton.new()
			ev3.button_index = MOUSE_BUTTON_LEFT
			ev3.pressed = pressed3
			fb_hit.gui_input.emit(ev3)
	await _frames(8)
	sent = attacks_sent.call()
	ok("UI audit #3: one tap on the Attacks card's Fire Bolt to-hit sends the attack, its roll and its damage",
		fb_hit != null and sent.size() == 1 and int(sent[0].get("roll", -1)) == 15 and int(sent[0].get("dmg", 0)) > 0, [fb_hit, sent])
	ss.fake = []
	# From an item: a wand's charge, a scroll, given back the same way (Play.unspend; the review).
	var wi := _pc("2014", "Wizard", 5, {"items": [{"id": "w1", "name": "Wand of Sparks", "charges": {"max": 7, "used": 0}}, {"id": "s1", "name": "Spell Scroll (Fire Bolt)", "quantity": 1}],
		"spells": [{"name": "Sparks", "level": 1, "item": {"id": "w1", "n": 2, "level": 1}}, {"name": "Fire Bolt", "level": 0, "item": {"id": "s1", "scroll": true, "level": 0}}]})
	var w_got := Play.cast(wi, 0)
	var w_used := int(wi.items[0].charges.used)
	var w_back := Play.unspend(wi, Play.last_spent)
	var s_got := Play.cast(wi, 1)
	var s_q := int(wi.items[1].quantity)
	var s_back := Play.unspend(wi, Play.last_spent)
	ok("a wand's 2 charges and a scroll: spent, then given back", w_got == 1 and w_used == 2 and int(wi.items[0].charges.used) == 0 and w_back == "2 charges of your Wand of Sparks"
		and s_got == 0 and s_q == 0 and int(wi.items[1].quantity) == 1 and s_back == "your Spell Scroll (Fire Bolt)", [w_got, w_used, w_back, s_got, s_q, s_back, wi.items])
	# The first ray's pad closed: Scorching Ray not cast, its 2nd-level slot back.
	ss.fake = []
	var used2 := int(sr.spellSlots.standard[1].used)
	await ss._cast(int(si.get("Scorching Ray", -1)), 2)
	await _frames()
	ok("Scorching Ray, the first ray's pad closed: not cast, the slot back", int(sr.spellSlots.standard[1].used) == used2, sr.spellSlots)
	# In a fight on your turn: the action it marked comes off too.
	var cf: Dictionary = Fight.start([{"id": "a", "name": "Wren", "owner": rnet.device_id()}, {"id": "b", "name": "Sorrel", "art": "bandit"}], rnet.device_id())
	Fight.set_init(cf, "a", 18, 14)
	Fight.set_init(cf, "b", 1, 1)
	Fight.next(cf)
	rnet.fight = cf
	rnet.turn = {}
	rnet.my_turn()
	await ss._cast(int(si.get("Guiding Bolt", -1)), 1)
	await _frames()
	ok("…in a fight: the action not used, nothing on the turn's list", rnet.is_my_turn() and rnet.turn.get("action", true) == false and not (rnet.turn.get("did", []) as Array).has("Guiding Bolt"), rnet.turn)
	rnet.fight = {}
	rnet.turn = {}
	# Bless: "who is it for?" first; tapped away, nothing spent, no concentration (the review,
	# 2026-12-17: the slot, the action and your concentration went, and Bless was on nobody).
	var HP2 = load("res://ui/heal_pick.gd")
	var used1 := int(sr.spellSlots.standard[0].used)
	var pend3 := [true]
	var go3 := func():
		await ss._cast(int(si.get("Bless", -1)), 1)
		pend3[0] = false
	go3.call()
	await _frames(4)
	var picker_up := false
	for pd in root.get_children():
		if pd.get_script() == HP2:
			picker_up = true
			pd._finish({"cancel": true})
	await _frames(4)
	ok("Bless: \"who is it for?\" tapped away: not cast, the slot kept, no concentration", picker_up and not pend3[0] and int(sr.spellSlots.standard[0].used) == used1 and Play.concentration(sr) == "", [picker_up, sr.spellSlots, Play.concentration(sr)])
	# Find Steed's attack with real dice: the pad closed, nothing sent; "Roll it for me", sent (the
	# sweep, 2026-12-17: a closed pad rolled the app's d20 and sent it).
	var RP = load("res://ui/roll_pad.gd")
	RP.set_real_dice(true)
	var hooves := {"name": "Hooves", "hit": 5, "dice": "1d8 + 3", "type": "bludgeoning"}
	for how in [{"cancel": true}, {"app": true}]:
		rnet._out.clear()
		var pend2 := [true]
		var go := func():
			await ss.steed_attack(hooves)
			pend2[0] = false
		go.call()
		await _frames(4)
		for pd in root.get_children():
			if pd.get_script() == RP:
				pd._finish(how)
		await _frames(4)
		for pd in root.get_children():
			if pd.get_script() == RP:
				pd._finish({"app": true})  # its damage pad
		await _frames(4)
		sent = rnet._out.map(func(b): return JSON.parse_string((b as PackedByteArray).get_string_from_utf8()) if b is PackedByteArray else b) \
			.filter(func(m): return m is Dictionary and m.get("m") is Dictionary and str(m.m.get("t", "")) == "attack")
		if how.has("cancel"):
			ok("the steed's to-hit pad closed: no attack sent", not pend2[0] and sent.is_empty(), sent)
		else:
			ok("…\"Roll it for me\": the app's d20, the attack sent (a natural 1 aside)", not pend2[0] and (sent.size() == 1 or _labels(root).any(func(l): return str(l.text).begins_with("d20 (1)"))), sent)
	# An opportunity attack (ui/opp_card.gd spends the reaction, then rail_attack): its to-hit pad
	# closed, the reaction back (the review, 2026-12-17).
	rnet.use_reaction(true)
	var pend4 := [true]
	var go4 := func():
		await ss.rail_attack({"name": "Dagger", "kind": "weapon", "toHit": 5, "damage": "1d4 + 3 piercing"}, "", true)
		pend4[0] = false
	go4.call()
	await _frames(4)
	for pd in root.get_children():
		if pd.get_script() == RP:
			pd._finish({"cancel": true})
	await _frames(4)
	ok("an opportunity attack's to-hit pad closed: the reaction back", not pend4[0] and rnet.reaction_used == false)
	RP.set_real_dice(false)
	ss.queue_free()
	await _frames()
	rnet.role = ""
	rnet._dm = ""
	rnet.shared_file = ""
	rnet.ch = {}
	# 2024: Channel Divinity (and Wild Shape, Second Wind) give back one use on a short rest.
	var cd24 := _pc("2024", "Paladin", 5, {"resources": [{"name": "Channel Divinity", "max": 2, "used": 2, "reset": "short"}, {"name": "Second Wind", "max": 2, "used": 2, "reset": "short"}, {"name": "Action Surge", "max": 1, "used": 1, "reset": "short"}]})
	Play.short_rest(cd24)
	ok("2024 short rest: Channel Divinity 2 used → 1, Second Wind → 1, Action Surge all back", int(cd24.resources[0].used) == 1 and int(cd24.resources[1].used) == 1 and int(cd24.resources[2].used) == 0, cd24.resources)
	Play.long_rest(cd24)
	ok("…a long rest: all back", int(cd24.resources[0].used) == 0 and int(cd24.resources[1].used) == 0)
	var rg24 := _pc("2024", "Barbarian", 5, {"resources": [{"name": "Rage", "max": 3, "used": 3, "reset": "short"}]})
	Play.short_rest(rg24)
	ok("2024 short rest: Rage 3 used → 2", int(rg24.resources[0].used) == 2, rg24.resources)
	var cd14 := _pc("2014", "Cleric", 5, {"resources": [{"name": "Channel Divinity", "max": 1, "used": 1, "reset": "short"}]})
	Play.short_rest(cd14)
	ok("2014 short rest: Channel Divinity back", int(cd14.resources[0].used) == 0)
	# A reaction spent in this fight: the next hit's card offers none; a new fight, it's back (the
	# review, 2026-12-17: Shield offered on a monster's second hit, a second slot spent).
	var Fight2 = load("res://core/fight.gd")
	rnet.role = "guest"
	rnet._dm = "dmdev"
	rnet.ch = _pc("2014", "Wizard", 3)
	for fn in 2:
		var rfx: Dictionary = Fight2.start([{"id": "a", "name": "Wren", "owner": rnet.device_id()}, {"id": "b", "name": "Goblin", "art": "goblin"}], rnet.device_id())
		Fight2.set_init(rfx, "a", 18, 14)
		Fight2.set_init(rfx, "b", 1, 1)
		Fight2.next(rfx)
		rnet.fight = rfx
		if fn == 0:
			rnet.use_reaction(true)
			ok("a reaction spent in this fight: spent (no reactions on the next hit)", rnet.reaction_spent(), [rnet.reaction_used, rnet.in_fight()])
		else:
			ok("…a new fight: not spent any more", rnet.reaction_used and not rnet.reaction_spent())
	rnet.fight = {}
	rnet.reaction_used = false
	rnet.role = ""
	rnet._dm = ""
	rnet.ch = {}
	# --- Duet's code check, 2026-12-17 ---
	# At 0 HP, − taps less than 8 s apart are one hit: one failed death save, not one a tap.
	var dw := _pc("2014", "Fighter", 3)
	var dsh = load("res://ui/sheet.gd").new().setup(dw)
	root.add_child(dsh)
	await _frames()
	Play.damage(dw, int(Rules.compute(dw).hitPoints.current))  # down at 0
	Play.set_death_saves(dw, 0, 0)
	for k in 3:
		dsh._hp_step(-1)
	ok("at 0 HP, three − taps for one hit: one failed death save", int(Play.death_saves(dw).fail) == 1, Play.death_saves(dw))
	dsh._minus_burst["at"] = int(dsh._minus_burst.at) - 9000
	dsh._hp_step(-1)
	ok("…a tap 9 s later is another hit: two", int(Play.death_saves(dw).fail) == 2, Play.death_saves(dw))
	dsh.queue_free()
	await _frames()
	# Dead: a healing potion isn't drunk and doesn't bring you back; Aid's hit points neither.
	var dd := _pc("2014", "Fighter", 3, {"items": [{"id": "p1", "name": "Potion of Healing", "quantity": 1}]})
	Play.damage(dd, int(Rules.compute(dd).hitPoints.current))
	Play.set_death_saves(dd, 0, 3)
	var pu: Dictionary = Play.use_item(dd, "p1", 1, true)
	ok("dead: a Potion of Healing isn't used, still dead", pu.get("ok", true) == false and int(dd.items[0].quantity) == 1 and Play.heal_blocked(dd) != "", [pu, dd.items])
	var IP = load("res://core/item_play.gd")
	IP.add_spell(dd, {"name": "Aid", "level": 2, "from": "", "conc": ""})
	ok("dead: Aid doesn't bring you back", Play.heal_blocked(dd) != "" and int(Rules.compute(dd).hitPoints.current) <= 0, Rules.compute(dd).hitPoints)
	# Aid at 0 HP (not dead): up, no longer Unconscious.
	var da := _pc("2014", "Fighter", 3)
	Play.damage(da, int(Rules.compute(da).hitPoints.current))
	IP.add_spell(da, {"name": "Aid", "level": 2, "from": "", "conc": ""})
	ok("Aid at 0 HP: 5 HP, no longer Unconscious", int(Rules.compute(da).hitPoints.current) == 5 and not ("Unconscious" in Play.conditions(da)), [Rules.compute(da).hitPoints, Play.conditions(da)])
	# --- Duet's third report, 2026-12-17 ---
	# (3) The DM's "+1 attack" on a phone: the fight comes over JSON, so its round is 2.0.
	rnet.role = "guest"
	rnet._dm = "dmdev"
	rnet.ch = _pc("2014", "Fighter", 5)
	var mf := {"on": true, "id": "f9", "round": 2, "cur": "a", "list": [{"id": "a", "name": "Wren", "dev": rnet.device_id(), "more": {"key": "f9/2/a", "n": 1}}]}
	rnet.fight = JSON.parse_string(JSON.stringify(mf))
	ok("(3) a phone hears the DM's +1 attack (round 2.0 after JSON)", rnet.more_attacks() == 1, [rnet._turn_key(), rnet.more_attacks()])
	rnet.fight = {}
	rnet.role = ""
	rnet._dm = ""
	rnet.ch = {}
	# (14) A table ended while paused: the next one isn't paused.
	rnet.frozen = true
	rnet.stop()
	ok("(14) ending a paused table ends the pause", rnet.frozen == false)
	# (5) Charges spent in the app on a D&D Beyond item survive a refresh (the saved base is JSON's).
	var Refresh = load("res://core/refresh.gd")
	var wbase := {"items": {"w": {"equipped": true, "attuned": true, "quantity": 1, "used": 0, "containerId": null}}}
	var wold: Dictionary = JSON.parse_string(JSON.stringify({"state": {}, "ddbBase": wbase, "currency": {},
		"items": [{"id": "w", "name": "Wand of Magic Missiles", "equipped": true, "attuned": true, "quantity": 1, "charges": {"max": 7, "used": 3}}]}))
	var wnew := {"state": {}, "ddbBase": wbase.duplicate(true), "currency": {}, "items": [{"id": "w", "name": "Wand of Magic Missiles", "equipped": true, "attuned": true, "quantity": 1, "charges": {"max": 7, "used": 0}}]}
	var wm: Dictionary = Refresh.merge(wold, wnew)
	ok("(5) a wand used 3 times in the app: still 3 used after a refresh", int(wm.items[0].charges.used) == 3, wm.items[0])
	# (2) Bless cast at the door, then the DM starts the fight: it lasts the fight's 10 rounds, not a
	# real minute.
	var bl := _pc("2014", "Fighter", 3)
	IP.add_spell(bl, {"name": "Bless", "level": 1, "from": "cleric", "conc": "Bless", "rounds": 10, "fight": "", "at": int(Time.get_unix_time_from_system()) - 20})
	IP.prune(bl, "f7", 1)
	var blr: Array = IP.records(bl)
	ok("(2) Bless cast 20 s before the fight: taken into it at round 1", blr.size() == 1 and str(blr[0].fight) == "f7" and int(blr[0].round) == 1, blr)
	blr[0]["at"] = int(blr[0].at) - 120  # two real minutes later, round 4
	ok("…two real minutes later, round 4: still on", IP.prune(bl, "f7", 4).is_empty() and IP.records(bl).size() == 1, IP.records(bl))
	ok("…round 11, before your turn: still on", IP.prune(bl, "f7", 11).is_empty() and IP.records(bl).size() == 1, IP.records(bl))
	ok("…round 12, your turn missed (the phone was away): gone", IP.prune(bl, "f7", 12) == ["Bless"], IP.records(bl))
	var bl2 := _pc("2014", "Fighter", 3)
	IP.add_spell(bl2, {"name": "Bless", "level": 1, "from": "cleric", "conc": "Bless", "rounds": 10, "fight": "", "at": int(Time.get_unix_time_from_system()) - 900})
	ok("…cast 15 minutes before: gone when the fight is seen", IP.prune(bl2, "f7", 1) == ["Bless"], IP.records(bl2))
	# (4) Rests end concentration: Divine Favor cast outside a fight doesn't ride on hits the next day.
	var df := _pc("2014", "Paladin", 5, {"spells": [{"name": "Divine Favor", "level": 1, "duration": "Concentration, up to 1 minute"},
		{"name": "Hunter's Mark", "level": 1, "duration": "Concentration, up to 1 hour"}, {"name": "Hold Monster", "level": 5, "duration": "Concentration, up to 8 hours"}]})
	Play.concentrate(df, "Divine Favor", "")
	Play.long_rest(df)
	ok("(4) a long rest ends concentration (Divine Favor)", Play.concentration(df) == "", Play.concentration(df))
	Play.concentrate(df, "Hunter's Mark", "")
	df.state["mark"] = {"spell": "Hunter's Mark", "id": "g1", "name": "Goblin"}
	Play.short_rest(df)
	ok("…a short rest ends Hunter's Mark (an hour) and its mark", Play.concentration(df) == "" and not df.state.has("mark"), [Play.concentration(df), df.state.get("mark")])
	Play.concentrate(df, "Hold Monster", "")
	Play.short_rest(df)
	ok("…a short rest keeps a spell of 8 hours", Play.concentration(df) == "Hold Monster")
	# Cast with a higher slot it lasts longer (Duet's SRD gaps, 2026-12-20, #14): Hunter's Mark with a
	# 3rd-level slot, 8 hours.
	Play.concentrate(df, "Hunter's Mark", "", 3)
	df.state["mark"] = {"spell": "Hunter's Mark", "id": "g1", "name": "Goblin"}
	Play.short_rest(df)
	ok("#14: a short rest keeps Hunter's Mark cast with a 3rd-level slot, and its mark", Play.concentration(df) == "Hunter's Mark" and df.state.has("mark"), [Play.concentration(df), df.state.get("mark")])
	Play.long_rest(df)
	ok("#14: …a long rest ends it", Play.concentration(df) == "" and not df.state.has("concLevel"), [Play.concentration(df), df.state.get("concLevel")])
	var hx := _pc("2024", "Warlock", 5)
	ok("#14: 2024 Hex at levels 1, 2, 3, 5: an hour, 4, 8, 24 hours (in rounds)", [Play.spell_rounds(hx, "Hex", 1), Play.spell_rounds(hx, "Hex", 2), Play.spell_rounds(hx, "Hex", 3), Play.spell_rounds(hx, "Hex", 5)] == [600, 2400, 4800, 14400],
		[Play.spell_rounds(hx, "Hex", 1), Play.spell_rounds(hx, "Hex", 2), Play.spell_rounds(hx, "Hex", 3), Play.spell_rounds(hx, "Hex", 5)])
	var hx14 := _pc("2014", "Warlock", 5)
	ok("#14: a 2014 Hex (not in SRD 5.1) doesn't take 2024's \"level 2 (up to 4 hours)\"", Play.spell_rounds(hx14, "Hex", 2) == 600, Play.spell_rounds(hx14, "Hex", 2))
	ok("#14: 2014 Hunter's Mark at 3rd and 5th: 8 and 24 hours; 2014 Dominate Person at 6th: 10 minutes",
		[Play.spell_rounds(hx14, "Hunter's Mark", 3), Play.spell_rounds(hx14, "Hunter's Mark", 5), Play.spell_rounds(hx14, "Dominate Person", 6), Play.spell_rounds(hx14, "Dominate Person", 5)] == [4800, 14400, 100, 10],
		[Play.spell_rounds(hx14, "Hunter's Mark", 3), Play.spell_rounds(hx14, "Hunter's Mark", 5), Play.spell_rounds(hx14, "Dominate Person", 6), Play.spell_rounds(hx14, "Dominate Person", 5)])
	Play.concentrate(df, "Bless", "")  # not on the sheet: the free rules' duration (1 minute)
	Play.short_rest(df)
	ok("…a spell not on the sheet: the free rules' duration (Bless: ended)", Play.concentration(df) == "")
	# (6) Plate Armor +1 from loot over Chain Mail: the chain mail comes off, AC 19 (18 + 1).
	var ar := _pc("2014", "Fighter", 5, {"items": [{"id": "cm", "name": "Chain Mail", "equipped": true, "armor": {"type": "heavy", "ac": 16}},
		{"id": "s1", "name": "Shield", "equipped": true, "armor": {"type": "shield", "ac": 2}},
		{"id": "bag", "name": "Bag of Holding", "isContainer": true},
		{"id": "pl", "name": "Plate Armor", "equipped": false, "containerId": "bag", "armor": {"type": "heavy", "ac": 18}},
		{"id": "s2", "name": "Shield", "equipped": false, "armor": {"type": "shield", "ac": 2}}]})
	var took: Array = Play.set_equipped(ar, "pl", true)
	ok("(6) plate on: the chain mail off, the shield kept, out of the bag", took == ["Chain Mail"] and not ar.items[0].equipped and ar.items[1].equipped and ar.items[3].containerId == null, [took, ar.items])
	ok("…AC 20 (plate 18 + shield 2)", int(Rules.compute(ar).armorClass.total) == 20, Rules.compute(ar).armorClass)
	took = Play.set_equipped(ar, "s2", true)
	ok("…a second shield: the first comes off", took == ["Shield"] and not ar.items[1].equipped and ar.items[4].equipped, took)
	# (7) A spell scroll is read only when the spell is on one of your classes' lists, with that
	# class's ability for the check.
	var ISp = load("res://core/item_spells.gd")
	var scr := {"items": [{"id": "sc", "name": "Spell Scroll (Cure Wounds)", "quantity": 1}]}
	var sfi := _pc("2014", "Fighter", 5, scr.duplicate(true))
	var so: Array = ISp.options(sfi).filter(func(o): return o.scroll)
	ok("(7) a Fighter can't read a Cure Wounds scroll", so.size() == 1 and str(ISp.why_not(sfi, so[0])).contains("isn't on your class's spell list"), [so.size(), ISp.why_not(sfi, so[0]) if so.size() else ""])
	var swz := _pc("2014", "Wizard", 5, scr.duplicate(true))
	swz.classes[0]["spellcasting"] = {"ability": "int"}
	ok("…nor a Wizard", ISp.why_not(swz, ISp.options(swz).filter(func(o): return o.scroll)[0]) != "")
	swz.classes.append({"name": "Cleric", "level": 1, "hitDie": 8, "spellcasting": {"ability": "wis"}})
	var swo: Dictionary = ISp.options(swz).filter(func(o): return o.scroll)[0]
	ok("…a Wizard 5 / Cleric 1 can, with Wisdom (the cleric's)", ISp.why_not(swz, swo) == "" and str(ISp.spell_entry(swz, swo, 0).get("ability", "")) == "wis", ISp.spell_entry(swz, swo, 0).get("ability"))
	var sek := _pc("2014", "Fighter", 5, {"items": [{"id": "fb", "name": "Spell Scroll (Fire Bolt)", "quantity": 1}]})
	sek.classes[0]["subclass"] = "Eldritch Knight"
	ok("…an Eldritch Knight reads a Fire Bolt scroll (the wizard's list)", ISp.why_not(sek, ISp.options(sek).filter(func(o): return o.scroll)[0]) == "")
	# (8) A phone silent too long: its token goes to "Not here"; back, its place in the fight too.
	var ptk := {"id": "p1", "name": "Eri", "owner": "phone1", "c": 1, "r": 1}
	var gtk := {"id": "g1", "name": "Goblin", "art": "goblin", "c": 3, "r": 1}
	var af: Dictionary = Fight2.start([ptk, gtk], "host1")
	Fight2.set_init(af, "p1", 17, 12)
	Fight2.set_init(af, "g1", 5, 5)
	Fight2.follow_tokens(af, [gtk], "host1")
	ok("(8) the player's token gone: out of the list, kept in went", Fight2.entry(af, "p1").is_empty() and (af.get("went", []) as Array).size() == 1, af)
	Fight2.follow_tokens(af, [gtk, ptk], "host1")
	ok("…back: initiative 17 kept", int(Fight2.entry(af, "p1").get("init", 0)) == 17, Fight2.entry(af, "p1"))
	# (1) A refresh from D&D Beyond while at the table: the table's copy is the refreshed one (not
	# saved back over it on the next tap).
	var rdir := "user://rf-test"
	var rst = load("res://core/storage.gd").new(rdir)
	var rme := _pc("2014", "Wizard", 4, {"id": "rf1", "format": "dndv-character", "ddbBase": {}, "currency": {}, "meta": {"rules": "2014", "source": "dndbeyond"}})
	rst.save(rme)
	rnet.role = "guest"
	rnet._dm = "dmdev"
	rnet.ch = rst.get_character("rf1")
	var held: Dictionary = rnet.ch  # the sheet and the map hold this one
	var rr = load("res://ui/roster.gd").new().setup(rst)
	root.add_child(rr)
	await _frames()
	var rnew: Dictionary = rme.duplicate(true)
	rnew.classes[0].level = 5
	rr.refreshing = "rf1"
	rr._refreshed(rnew, "")
	await _frames()
	ok("(1) refreshed at the table: the table's copy is Wizard 5, the same one the sheet holds", int(held.classes[0].level) == 5 and is_same(held, rnet.ch), held.classes)
	ok("…and the saved file too", int(rst.get_character("rf1").classes[0].level) == 5)
	rr.queue_free()
	await _frames()
	rnet.role = ""
	rnet._dm = ""
	rnet.ch = {}
	for f in DirAccess.get_files_at(rdir):
		DirAccess.remove_absolute(rdir.path_join(f))
	DirAccess.remove_absolute(rdir)
	# (10) A refresh keeps the character's maps from a photo.
	var mo := {"state": {}, "ddbBase": {}, "currency": {}, "items": [], "maps": [{"id": "m1", "name": "Cellar"}], "maps_removed": ["m0"]}
	var mm: Dictionary = Refresh.merge(mo, {"state": {}, "ddbBase": {}, "currency": {}, "items": []})
	ok("(10) a refresh keeps the maps from a photo", (mm.get("maps", []) as Array).size() == 1 and mm.get("maps_removed", []) == ["m0"], mm.keys())
	# The spell sweep (2026-12-17): higher-level dice the free rules' data left out, and 2024 Ice
	# Knife's Cold step not on its Piercing.
	var SS = load("res://core/srd_spells.gd")
	var SH = load("res://ui/sheet.gd")
	var aa: Dictionary = SS.find("Acid Arrow", "2014")
	var ik: Dictionary = SS.find("Ice Knife", "2024")
	var gw: Dictionary = SS.find("Glyph of Warding", "2014")
	ok("2014 Acid Arrow with a 3rd-level slot: 5d4; Glyph of Warding with a 5th: 7d8", SH.dice_at(aa, "4d4", 3) == "5d4" and SH.dice_at(gw, "5d8", 5) == "7d8", [SH.dice_at(aa, "4d4", 3), SH.dice_at(gw, "5d8", 5)])
	ok("2024 Ice Knife with a 2nd-level slot: still 1d10 Piercing", SH.dice_at(ik, "1d10", 2) == "1d10", SH.dice_at(ik, "1d10", 2))
	# The monster sweep (2026-12-17): stat block numbers, an attack's DC, flyers' speed.
	var Mo = load("res://core/monsters.gd")
	var m14: Dictionary = Mo.all("2014")
	var m24: Dictionary = Mo.all("2024")
	ok("2014 Cult Fanatic 33 HP, Lizardfolk AC 15, Dretch 50 XP; 2024 Archmage 8,400 XP", int(m14["cult-fanatic"].hp) == 33 and int(m14["lizardfolk"].ac) == 15 and int(m14["dretch"].xp) == 50 and int(m24["archmage"].xp) == 8400,
		[m14["cult-fanatic"].hp, m14["lizardfolk"].ac, m14["dretch"].xp, m24["archmage"].xp])
	var sickle: Array = (m24["cultist"].actions as Array).filter(func(a): return str(a.name) == "Ritual Sickle")
	ok("2024 Cultist's Ritual Sickle: plus 1 Necrotic", sickle.size() == 1 and (sickle[0].dmg as Array).any(func(x): return str(x.type) == "necrotic" and str(x.dice) == "1"), sickle)
	var DMC = load("res://ui/dm_card.gd")
	var grab := {"name": "Grab", "hit": 4, "dc": {"n": 12, "ab": "STR"}, "desc": "Melee Attack Roll: +4, reach 10 ft. Hit: 9 (2d6 + 2) Bludgeoning damage, and the target has the Grappled condition (escape DC 12)."}
	ok("an attack's escape DC isn't a saving throw for half", DMC.dc_line(grab) == "Escape DC 12 (grappled)" and DMC.dc_line({"dc": {"n": 13, "ab": "DEX"}}) == "DC 13 DEX saving throw", DMC.dc_line(grab))
	var MV = load("res://ui/map_view.gd")
	ok("a ghost's speed \"0 ft., fly 40 ft.\": 40; a giant eagle's \"10 ft., fly 80 ft.\": 80, a crocodile's \"20 ft., swim 30 ft.\": 20", MV.speed_feet("0 ft., fly 40 ft. (hover)") == 40 and MV.speed_feet("10 ft., fly 80 ft.") == 80 and MV.speed_feet("20 ft., swim 30 ft.") == 20, [MV.speed_feet("0 ft., fly 40 ft. (hover)"), MV.speed_feet("10 ft., fly 80 ft.")])
	# The item sweep (2026-12-17).
	var SI = load("res://core/srd_items.gd")
	var Lo = load("res://core/loot.gd")
	var ld: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/loot_drops.json"))
	var gh: Array = ((ld.get("common", []) as Array) + (ld.get("uncommon", []) as Array)).filter(func(x): return x is Dictionary and str(x.get("name", "")) == "Potion of Greater Healing")
	var gh24: Dictionary = SI.find(str(gh[0].get("2024", "")) if gh.size() == 1 else "", "2024")
	ok("loot's Potion of Greater Healing on a 2024 sheet: the 2024 rules' uncommon potion, heals 4d4 + 4", str(SI.use_of(gh24).get("roll", "")) == "4d4+4"
		and gh24.get("rarity") == "uncommon" and gh24.get("type") == "Potion" and str(gh24.get("description", "")).contains("10d4 + 20"), [gh, gh24])
	ok("the Periapt of Proof against Poison isn't used up; a Basic Poison is", not SI.is_consumable({"name": "Periapt of Proof against Poison", "type": "Wondrous Item"}) and SI.is_consumable({"name": "Basic Poison (vial)"}))
	var am24: Dictionary = SI.find("Ammunition, +1", "2024")
	ok("2024 Ammunition, +1 is used up one at a time", SI.is_consumable(am24), am24.get("type"))
	ok("2024 Ring of Resistance needs no attunement (its book: \"Ring, Rare\"), 2014's does; the Rod of Alertness gives no +1 AC by itself", not U.truthy(SI.find("Ring of Resistance", "2024").get("requiresAttunement")) and U.truthy(SI.find("Ring of Resistance", "2014").get("requiresAttunement")) and (SI.find("Rod of Alertness", "2014").get("modifiers", []) as Array).is_empty(),
		[SI.find("Ring of Resistance", "2024").get("requiresAttunement"), SI.find("Rod of Alertness", "2014").get("modifiers")])
	var dfw := _pc("2014", "Fighter", 5, {"items": [{"id": "df", "name": "Defender", "equipped": true, "requiresAttunement": true, "attuned": false,
		"weapon": {"category": "martial", "attack": "melee", "damage": "1d8", "damageType": "slashing", "properties": ["Versatile"], "baseType": "Longsword"},
		"modifiers": [{"type": "bonus", "subType": "magic", "value": 3}]}]})
	var hit_un := int(Rules.compute(dfw).attacks.filter(func(a): return str(a.name) == "Defender")[0].toHit)
	dfw.items[0].attuned = true
	var hit_at := int(Rules.compute(dfw).attacks.filter(func(a): return str(a.name) == "Defender")[0].toHit)
	ok("a Defender (+3) unattuned: no +3; attuned: +3", hit_at - hit_un == 3, [hit_un, hit_at])
	# --- Duet's six-area check, 2026-12-17 ---
	# Bless's d4 on a save the DM calls (core/table_net.gd take_hit), and on a death save.
	var bls := _pc("2014", "Rogue", 5)
	IP.add_spell(bls, {"name": "Bless", "level": 1, "from": "dev-x", "conc": "Bless", "rounds": 10})
	ok("Bless is on the rogue", IP.bless(bls) == "Bless", bls.get("state"))
	var bsb := int(Rules.compute(bls).saves.dex.total)
	rnet.ch = bls
	var bh := {"id": "bl1", "save_ab": "dex", "dc": 10 + bsb + 1, "save_d": 10, "dmg": 8, "type": "fire", "half": true, "from": "Fireball", "to": "Rogue"}
	rnet.take_hit(bh)
	ok("blessed, d20 10 + DEX vs a DC one more: the d4 makes it", bh.get("save_made") == true and int(bh.get("save_b4", 0)) in [1, 2, 3, 4]
		and str(bh.get("save_said", "")).contains("+ %d Bless = %d" % [int(bh.get("save_b4", 0)), 10 + bsb + int(bh.get("save_b4", 0))]), bh.get("save_said"))
	var sbl = load("res://ui/save_ask.gd").new()
	sbl.setup({}, bls, {"dc": 15, "ask": true}, "dex", bsb)
	root.add_child(sbl)
	await _frames()
	ok("the save card says the app adds Bless's d4", sbl.find_child("SaveBless", true, false) != null)
	sbl.queue_free()
	await _frames()
	ok("a death save of 9 with Bless's 1: 10, a success", str(Play.death_save(_pc("2014"), 9, 0, "", 1).said) == "9 + 1 Bless = 10: a success")
	Play.damage(bls, int(Rules.compute(bls).hitPoints.current))
	var dsr := {}
	for i in 30:
		if int(Rules.compute(bls).hitPoints.current) > 0:  # a natural 20 woke them (1 in 20: it failed now and then)
			Play.damage(bls, int(Rules.compute(bls).hitPoints.current))
		Play.set_death_saves(bls, 0, 0)
		dsr = await load("res://ui/death_saves.gd").roll(self, {}, bls, false, Callable())
		if int(dsr.get("d", 0)) > 1 and int(dsr.get("d", 0)) < 20:
			break
	ok("a blessed death save from the app: the d4 is added", str(dsr.get("said", "")).contains(" Bless = "), dsr)
	# Dodge is lost when you're Paralyzed, Grappled or down at 0 HP.
	var dg := _pc("2014", "Fighter", 5)
	rnet.ch = dg
	var dgf: Dictionary = Fight.start([{"id": "a", "name": "Wren", "owner": rnet.device_id()}, {"id": "b", "name": "Goblin", "art": "goblin"}], rnet.device_id())
	Fight.set_init(dgf, "a", 18, 14)
	Fight.set_init(dgf, "b", 1, 1)
	Fight.next(dgf)
	rnet.fight = dgf
	rnet.turn = {}
	rnet.my_turn()
	rnet.turn_use("action", "Dodge")
	var dg_on: bool = rnet.dodging()
	Play.set_condition(dg, "Paralyzed", true)
	var dg_par: bool = rnet.dodging()
	Play.set_condition(dg, "Paralyzed", false)
	Play.set_condition(dg, "Grappled", true)
	var dg_gr: bool = rnet.dodging()
	Play.set_condition(dg, "Grappled", false)
	var dg_back: bool = rnet.dodging()
	Play.damage(dg, int(Rules.compute(dg).hitPoints.current))
	ok("Dodge: on; off while Paralyzed or Grappled; on again; off at 0 HP", dg_on and not dg_par and not dg_gr and dg_back and not rnet.dodging(), [dg_on, dg_par, dg_gr, dg_back])
	# --- Duet's night list, 2026-12-19 ---
	# 1. 2024's Fighter: Two Extra Attacks (11) is three attacks, Three Extra Attacks (20) four.
	var F19 = load("res://core/fight.gd")
	var ka: Array = [F19.turn_kit({"features": [{"name": "Extra Attack"}, {"name": "Two Extra Attacks"}]}, {}).attacks,
		F19.turn_kit({"features": [{"name": "Extra Attack"}, {"name": "Two Extra Attacks"}, {"name": "Three Extra Attacks"}]}, {}).attacks,
		F19.turn_kit({"features": [{"name": "Extra Attack (2)"}]}, {}).attacks]
	ok("2024 Fighter 11: 3 attacks, 20: 4; 2014's Extra Attack (2): 3", ka == [3, 4, 3], ka)
	# 6. 2024: Rage marked as a long-rest use (a PDF's) still comes back one on a short rest; 2014 not.
	var rage24 := _pc("2024", "Barbarian", 5, {"resources": [{"name": "Rage", "max": 3, "used": 2, "reset": "long"}]})
	var rage14 := _pc("2014", "Barbarian", 5, {"resources": [{"name": "Rage", "max": 3, "used": 2, "reset": "long"}]})
	Play.short_rest(rage24)
	Play.short_rest(rage14)
	ok("short rest: 2024's long-marked Rage 2 → 1 used; 2014's stays 2", [int(rage24.resources[0].used), int(rage14.resources[0].used)] == [1, 2], [rage24.resources, rage14.resources])
	# 4. Dueling: +2 with a one-handed melee weapon, not a Two-Handed one; Great Weapon Fighting's dice.
	var LS := {"name": "Longsword", "equipped": true, "weapon": {"category": "martial", "attack": "melee", "damage": "1d8", "damageType": "slashing", "properties": ["Versatile"], "baseType": "Longsword", "versatile": "1d10"}}
	var GS := {"name": "Greatsword", "equipped": true, "weapon": {"category": "martial", "attack": "melee", "damage": "2d6", "damageType": "slashing", "properties": ["Heavy", "Two-Handed"], "baseType": "Greatsword"}}
	var du := _pc("2014", "Fighter", 1, {"features": [{"name": "Fighting Style"}, {"name": "Dueling", "kind": "option"}], "items": [LS.duplicate(true), GS.duplicate(true)]})
	var dua := {}
	for a in Rules.compute(du).attacks:
		dua[str(a.name)] = a
	ok("Dueling, STR 16: Longsword 1d8+5, Greatsword (Two-Handed) 2d6+3", str(dua.Longsword.damage).begins_with("1d8+5 ") and str(dua.Greatsword.damage).begins_with("2d6+3 "), [dua.Longsword.damage, dua.Greatsword.damage])
	var gwf24 := _pc("2024", "Fighter", 1, {"features": [{"name": "Great Weapon Fighting"}], "items": [GS.duplicate(true), LS.duplicate(true)]})
	var gwa := {}
	for a in Rules.compute(gwf24).attacks:
		gwa[str(a.name)] = a
	# The Longsword with nothing in the other hand is held in two (Duet's night list, 2026-12-20; its
	# own checks are in srd_fixes2): Great Weapon Fighting on it too.
	ok("Great Weapon Fighting: on the Greatsword (2024), and the Longsword in two hands", str(gwa.Greatsword.get("gwf", "")) == "2024" and str(gwa.Longsword.get("gwf", "")) == "2024", [gwa.Greatsword, gwa.Longsword])
	ok("gwf_die: 2024 a 1 counts as 3; 2014 a 2 rolled again; a 5 stays; none without it",
		Play.gwf_die(1, 6, "2024") == [3, "1→3"] and str(Play.gwf_die(2, 6, "2014")[1]).begins_with("2→") and Play.gwf_die(5, 6, "2024") == [5, "5"] and Play.gwf_die(1, 6, "") == [1, "1"])
	var gsh = load("res://ui/sheet.gd").new().setup(gwf24)
	var low := 99
	for k in 40:
		var dr: Array = await gsh._damage_roll(gwa.Greatsword, false)
		low = mini(low, int(dr[1]))
	ok("the sheet's Greatsword damage with 2024's GWF: never under 3 + 3 + 3 = 9 in 40 rolls", low >= 9, low)
	gsh.free()
	# 2. Shield: +5 AC until the start of your next turn, and no damage from Magic Missile.
	var IP19 = load("res://core/item_play.gd")
	var R19 = load("res://core/reactions.gd")
	var wiz19 := _pc("2014", "Wizard", 5)
	var wac := int(Rules.compute(wiz19).armorClass.total)
	rnet.ch = wiz19
	rnet.role = "guest"
	rnet._dm = "dmdev"
	var wf: Dictionary = Fight.start([{"id": "a", "name": "Wren", "owner": rnet.device_id()}, {"id": "b", "name": "Goblin", "art": "goblin"}], rnet.device_id())
	Fight.set_init(wf, "a", 18, 14)
	Fight.set_init(wf, "b", 1, 1)
	Fight.next(wf)
	rnet.fight = wf
	rnet.turn = {}
	rnet._buzz_turn()  # my turn, round 1
	Fight.next(wf)  # the goblin's: it attacks, Shield
	var shr: Dictionary = R19.use(wiz19, {"name": "Shield", "effect": "shield", "kind": "feature"}, {"roll": wac + 2, "from": "Goblin"})
	ok("Shield: this hit misses, and AC + 5 stays on the sheet", shr.misses == true and int(Rules.compute(wiz19).armorClass.total) == wac + 5, [shr, Rules.compute(wiz19).armorClass.total])
	var shr2: Dictionary = R19.use(wiz19, {"name": "Shield", "effect": "shield", "kind": "feature"}, {"roll": wac + 2, "from": "Goblin"})
	ok("…a second look counts from the AC without it (AC %d → %d)" % [wac, wac + 5], int(shr2.ac) == wac and int(shr2.new_ac) == wac + 5, shr2)
	IP19.prune(wiz19, str(wf.id), int(wf.round))
	ok("…still on after the round's look", IP19.shielded(wiz19))
	var hpw := int(Rules.compute(wiz19).hitPoints.current)
	rnet.take_hit({"id": "mm1", "from": "Magic Missile", "attack": "", "dmg": 7, "type": "force"})
	ok("…Magic Missile does no damage while it's up", int(Rules.compute(wiz19).hitPoints.current) == hpw, [hpw, Rules.compute(wiz19).hitPoints.current])
	Fight.next(wf)  # round 2: mine
	IP19.prune(wiz19, str(wf.id), int(wf.round))
	ok("…a new round alone doesn't end it", IP19.shielded(wiz19))
	rnet._buzz_turn()
	ok("…gone as my turn starts: AC back to %d" % wac, not IP19.shielded(wiz19) and int(Rules.compute(wiz19).armorClass.total) == wac, Rules.compute(wiz19).armorClass.total)
	# Shield is offered against Magic Missile (the DM's Hurt named so), not against another Hurt.
	var wizmm := _pc("2014", "Wizard", 5, {"spells": [{"name": "Shield", "level": 1, "castingTime": "1 Reaction", "prepared": true, "uses": {"max": 1, "used": 0}}]})
	var offer := func(h: Dictionary) -> bool: return R19.for_hit(wizmm, "force", h).any(func(x): return x.name == "Shield")
	ok("Shield offered against Magic Missile, not a trap's Hurt", offer.call({"attack": "", "from": "Magic Missile", "dmg": 7}) and not offer.call({"attack": "", "from": "The DM", "dmg": 7}))
	var mmr: Dictionary = R19.use(wizmm, {"name": "Shield", "effect": "shield", "kind": "feature"}, {"attack": "", "from": "Magic Missile", "dmg": 7})
	ok("…and it takes the damage away (the DM's Undo)", mmr.misses == true, mmr)
	# 3. Spells in one turn.
	var sb := func(year: String, done: Array, sp: Dictionary) -> bool: return F19.spell_block(year, done, F19.spell_info(sp)) == ""
	var HW := {"name": "Healing Word", "level": 1, "castingTime": "1 Bonus Action"}
	var FB := {"name": "Fireball", "level": 3, "castingTime": "1 Action"}
	var FBOLT := {"name": "Fire Bolt", "level": 0, "castingTime": "1 Action"}
	var SW := {"name": "Shillelagh", "level": 0, "castingTime": "1 Bonus Action"}
	var hw_done := [F19.spell_info(HW).merged({"slot": true})]
	var fb_done := [F19.spell_info(FB).merged({"slot": true})]
	ok("2014: Healing Word, then Fireball: no; then Fire Bolt: yes", not sb.call("2014", hw_done, FB) and sb.call("2014", hw_done, FBOLT))
	ok("2014: Fireball, then Healing Word: no; Fire Bolt, then Healing Word: yes", not sb.call("2014", fb_done, HW) and sb.call("2014", [F19.spell_info(FBOLT)], HW))
	ok("2014: Shillelagh (a bonus cantrip), then Fire Bolt: yes; then Fireball: no", sb.call("2014", [F19.spell_info(SW)], FBOLT) and not sb.call("2014", [F19.spell_info(SW)], FB))
	ok("2014: two action spells (Action Surge): yes", sb.call("2014", fb_done, FB))
	ok("2024: Fireball, then Healing Word with a slot: no; Fire Bolt: yes; a free use: yes",
		not sb.call("2024", fb_done, HW) and sb.call("2024", fb_done, FBOLT) and sb.call("2024", fb_done, HW.merged({"uses": {"max": 1, "used": 0}})))
	ok("2024: Healing Word, then Fireball with a slot (Action Surge): no; with none spent yet: yes", not sb.call("2024", hw_done, FB) and sb.call("2024", [], FB))
	# Through the turn lock: a 2014 cleric after Healing Word, Fireball's button says why.
	var cl := _pc("2014", "Cleric", 5)
	rnet.ch = cl
	rnet.turn = {}
	var clf: Dictionary = Fight.start([{"id": "a", "name": "Wren", "owner": rnet.device_id()}, {"id": "b", "name": "Goblin", "art": "goblin"}], rnet.device_id())
	Fight.set_init(clf, "a", 18, 14)
	Fight.set_init(clf, "b", 1, 1)
	Fight.next(clf)
	rnet.fight = clf
	rnet.my_turn()
	ok("the lock: Fireball allowed before any spell", rnet.act_block("cast", 0, {"spell": FB}) == "", rnet.act_block("cast", 0, {"spell": FB}))
	rnet.turn_use("bonus", "Bonus: Healing Word")
	rnet.spell_cast(F19.spell_info(HW).merged({"slot": true}))
	ok("…after Healing Word: Fireball locked, Fire Bolt not", rnet.act_block("cast", 0, {"spell": FB}).contains("bonus-action spell") and rnet.act_block("cast", 0, {"spell": FBOLT}) == "", [rnet.act_block("cast", 0, {"spell": FB}), rnet.act_block("cast", 0, {"spell": FBOLT})])
	# 5. Aura of Protection: the paladin's [bonus, feet]; the allies in it get it on every save.
	var E19 = load("res://core/effects.gd")
	var TN = load("res://core/table_net.gd")
	var pal := _pc("2014", "Paladin", 6, {"features": [{"name": "Aura of Protection"}]})
	pal.abilities.cha.base = 16
	var pal18 := _pc("2024", "Paladin", 18, {"features": [{"name": "Aura of Protection"}, {"name": "Aura Expansion"}]})
	pal18.abilities.cha.base = 8
	ok("aura_of: CHA 16 → [3, 10]; 2024 level 18, CHA 8 → [1, 30] (at least +1); none without it",
		E19.aura_of(pal) == [3, 10] and E19.aura_of(pal18) == [1, 30] and E19.aura_of(_pc("2014", "Fighter", 6)) == [], [E19.aura_of(pal), E19.aura_of(pal18)])
	Play.set_condition(pal, "Stunned", true)
	Play.set_condition(pal18, "Stunned", true)
	ok("Stunned: 2014's still on (conscious), 2024's off (Incapacitated)", E19.aura_of(pal) == [3, 10] and E19.aura_of(pal18) == [], [E19.aura_of(pal), E19.aura_of(pal18)])
	Play.set_condition(pal, "Stunned", false)
	Play.set_condition(pal18, "Stunned", false)
	Play.damage(pal, int(Rules.compute(pal).hitPoints.current))
	ok("down at 0 HP: off", E19.aura_of(pal) == [], E19.aura_of(pal))
	var me_tk := {"id": "m", "name": "Wren", "c": 0, "r": 0}
	var at := func(c: int, aura: Array, name := "Gareth") -> Dictionary: return {"id": name, "name": name, "c": c, "r": 0, "aura": aura}
	ok("aura_from: 10 ft away (2 squares) in it, 15 ft not; the best of two; a paladin in another's gets only the more",
		TN.aura_from([me_tk, at.call(2, [3, 10])], me_tk, 5) == {"n": 3, "by": "Gareth"} and TN.aura_from([me_tk, at.call(3, [3, 10])], me_tk, 5).is_empty()
		and int(TN.aura_from([me_tk, at.call(1, [2, 10], "A"), at.call(2, [4, 10], "B")], me_tk, 5).get("n", 0)) == 4
		and int(TN.aura_from([me_tk, at.call(1, [4, 10])], me_tk, 5, 3).get("n", 0)) == 1 and TN.aura_from([me_tk, at.call(1, [3, 10])], me_tk, 5, 3).is_empty())
	var tok_a := {}
	TN._set_aura(tok_a, [50, 99])
	var tok_b := {"aura": [3, 10]}
	TN._set_aura(tok_b, [])
	ok("a token's aura from a device: kept within 1–10 and 10 or 30 ft; none taken off", tok_a.aura == [10, 30] and not tok_b.has("aura"), [tok_a, tok_b])
	var ally := _pc("2014", "Rogue", 5)
	var sv0 := int(Rules.compute(ally).saves.wis.total)
	rnet.ch = ally
	rnet._aura_put({"n": 3, "by": "Gareth"})
	var sv1: Dictionary = Rules.compute(ally).saves.wis
	ok("in Gareth's aura: every save +3, said where from", int(sv1.total) == sv0 + 3 and str(sv1.parts).contains("Aura of Protection, Gareth"), sv1)
	var ads := {}
	for k in 60:
		Play.damage(ally, 999)
		Play.set_death_saves(ally, 0, 0)
		ads = await load("res://ui/death_saves.gd").roll(self, {}, ally, false, Callable())
		if int(ads.get("d", 0)) > 1 and int(ads.get("d", 0)) < 20:
			break
	ok("a death save in the aura: + 3 Aura of Protection", str(ads.get("said", "")).contains("+ 3 Aura of Protection"), ads)
	rnet._aura_put({})
	ok("out of it: gone from the saves", int(Rules.compute(ally).saves.wis.total) == sv0 and not ally.state.has("aura"))
	rnet.fight = {}
	rnet.turn = {}
	rnet.ch = {}
	# --- Martial Arts (both years; 2026-12-22): a monk's fists did 1 + STR ---
	var monk_ := func(y: String, lv: int, extra := {}) -> Dictionary:
		var m := _pc(y, "Monk", lv, {"abilities": {"str": {"base": 12}, "dex": {"base": 17}, "wis": {"base": 14}}, "modifiers": [{"type": "proficiency", "subType": "simple-weapons"}, {"type": "proficiency", "subType": "shortsword"}]})
		m["items"] = []
		for n in ["Shortsword", "Quarterstaff", "Greatclub", "Dart"] + extra.get("more", []):
			var it: Dictionary = load("res://core/srd_items.gd").find(n, y)
			it.merge({"id": n, "equipped": true, "quantity": 1}, true)
			m["items"].append(it)
		return m
	var fist := func(ch0: Dictionary, n: String) -> Array:
		for a in Rules.compute(ch0).attacks:
			if a.name == n:
				return [int(a.toHit), str(a.damage)]
		return []
	ok("2014 monk 1: fists +5, 1d4+3 by Dexterity", fist.call(monk_.call("2014", 1), "Unarmed Strike") == [5, "1d4+3 Bludgeoning"], fist.call(monk_.call("2014", 1), "Unarmed Strike"))
	ok("2014 monk 5: 1d6; 2024 monk 1: 1d6, monk 5: 1d8", fist.call(monk_.call("2014", 5), "Unarmed Strike")[1] == "1d6+3 Bludgeoning" and fist.call(monk_.call("2024", 1), "Unarmed Strike")[1] == "1d6+3 Bludgeoning" and fist.call(monk_.call("2024", 5), "Unarmed Strike")[1] == "1d8+3 Bludgeoning")
	ok("a monk's quarterstaff by Dexterity", fist.call(monk_.call("2014", 1), "Quarterstaff")[0] == 5, fist.call(monk_.call("2014", 1), "Quarterstaff"))
	ok("2014: a greatclub (Two-Handed) isn't a monk weapon; 2024 it is", fist.call(monk_.call("2014", 1), "Greatclub")[0] == 3 and fist.call(monk_.call("2024", 1), "Greatclub")[0] == 5)
	ok("2014 monk 11: a d8 in place of the shortsword's d6", fist.call(monk_.call("2014", 11), "Shortsword")[1] == "1d8+3 Piercing", fist.call(monk_.call("2014", 11), "Shortsword"))
	ok("with a shield up: no Martial Arts", fist.call(monk_.call("2014", 1, {"more": ["Shield"]}), "Unarmed Strike") == [3, "2 Bludgeoning"], fist.call(monk_.call("2014", 1, {"more": ["Shield"]}), "Unarmed Strike"))
	ok("a fighter's fists as before", fist.call(_pc("2014", "Fighter", 5, {"abilities": {"str": {"base": 16}, "dex": {"base": 17}}}), "Unarmed Strike")[1] == "4 Bludgeoning")
	# --- the 2014 class spell lists read against SRD 5.1's "Spell Lists" (2026-12-21): five were wrong ---
	var lists: Dictionary = load("res://core/srd_spells.gd").data()["2014"]
	for w in [["faerie fire", ["Bard", "Druid"]], ["divination", ["Cleric"]], ["arcane eye", ["Wizard"]], ["meld into stone", ["Cleric", "Druid"]],
			["create food and water", ["Cleric", "Paladin"]]]:
		ok("2014 %s is on the lists of: %s" % [w[0], ", ".join(w[1])], lists[w[0]].classes == w[1], lists[w[0]].classes)
	await _review_22()
	await _review_22b()
	_review_22c()
	await _review_22d()
	await _review_22e()
	await _monk_focus()
	await _downsides_22()
	_arts_in_hand()
	ok("arts: every part ran", arts_done)
	print("srd_fixes: ", "all passed" if fails == 0 else "%d failed" % fails)
	quit(1 if fails else 0)

# Martial Arts, "wielding only monk weapons" (both years; the user's pick, 2026-12-23): what's equipped
# counts, a Two-Handed or ranged weapon is one to switch to; a Kensei's own kensei weapons are monk weapons.
func _arts_in_hand() -> void:
	var Bonus = load("res://core/bonus.gd")
	for y in ["2014", "2024"]:
		var monk := func(items: Array, more := {}) -> Dictionary:
			var m := _pc(y, "Monk", 5, {"abilities": {"str": {"base": 12}, "dex": {"base": 17}, "wis": {"base": 14}},
				"features": [{"name": "Martial Arts", "description": "You can make one unarmed strike as a bonus action."}],
				"modifiers": [{"type": "proficiency", "subType": "simple-weapons"}, {"type": "proficiency", "subType": "longsword"}] + more.get("modifiers", [])})
			m.classes[0]["subclass"] = more.get("subclass")
			m["items"] = []
			for n in items:
				var it: Dictionary = load("res://core/srd_items.gd").find(n, y)
				it.merge({"id": n, "equipped": true, "quantity": 1}, true)
				m["items"].append(it)
			return m
		# [the fists' to hit and damage, the longsword's to hit, the bonus strike's note, open?]
		var arts := func(ch: Dictionary) -> Array:
			var atk := {}
			for a in Rules.compute(ch).attacks:
				atk[str(a.name)] = a
			var row: Dictionary = Bonus.options(ch, Rules.compute(ch)).filter(func(e): return str(e.name) == "Martial Arts")[0]
			return [int(atk["Unarmed Strike"].toHit), str(atk["Unarmed Strike"].damage).get_slice(" ", 0), int(atk.get("Longsword", {}).get("toHit", 0)), str(row.note), bool(row.ok), str(atk["Unarmed Strike"].notes)]
		var die: String = "d6" if y == "2014" else "d8"
		var on := [6, "1%s+3" % die, 0, "", true, "Martial Arts " + die]
		var no := "Only with monk weapons: your Longsword is equipped"
		var got: Array = arts.call(monk.call(["Longsword"]))
		ok("arts: %s a longsword equipped: 1 + STR, no bonus strike, both say why" % y, got == [4, "2", 4, no, false, "Martial Arts is off: Longsword equipped"], got)
		var ch: Dictionary = monk.call(["Longsword"])
		var sh = load("res://ui/sheet.gd").new().setup(ch)
		root.add_child(sh)
		var left := Node.get_orphan_node_ids().size()
		var card: Control = sh._attacks_card()
		ok("arts: %s the Unarmed Strike's row says it, whole" % y, card.find_children("*", "Label", true, false).any(func(l): return l.text == "Melee · Martial Arts is off: Longsword equipped" and l.autowrap_mode != TextServer.AUTOWRAP_OFF), card.find_children("*", "Label", true, false).map(func(l): return l.text))
		card.free()
		ok("…%s nothing left behind" % y, Node.get_orphan_node_ids().size() == left, Node.get_orphan_node_ids().size() - left)
		var two: Control = sh._info_sheet("Two", Color.WHITE, "Two buttons", [["One", Color.WHITE, func(): pass], ["Two", Color.WHITE, func(): pass]])
		two.free()
		ok("…%s a card with two buttons: nothing left behind" % y, Node.get_orphan_node_ids().size() == left, Node.get_orphan_node_ids().size() - left)
		sh.free()
		ch["items"][0].equipped = false
		got = arts.call(ch)
		ok("arts: %s …unequipped: on again" % y, got == on, got)
		got = arts.call(monk.call(["Greatsword", "Longbow", "Quarterstaff", "Dagger"]))
		ok("arts: %s a greatsword and a longbow are carried, monk weapons are fine" % y, got == on, got)
		got = arts.call(monk.call(["Quarterstaff", "Longsword"]))
		ok("arts: %s a longsword beside a quarterstaff: off, the staff by STR" % y, got[3] == no and int(Rules.compute(monk.call(["Quarterstaff", "Longsword"])).attacks.filter(func(a): return a.name == "Quarterstaff")[0].toHit) == 4, got)
		got = arts.call(monk.call(["Longsword", "Shield"]))
		ok("arts: %s armor's words are as before" % y, got[3] == "Only without armor or a shield: you have Shield on", got)
		# The Scimitar is Light: a monk weapon in 2024 only.
		got = arts.call(monk.call(["Scimitar"]))
		ok("arts: %s a scimitar" % y, (got[3] == "") == (y == "2024"), got)
		# A Kensei: the export's own kensei weapons, else no weapon turns it off.
		var ken := func(items: Array, mods: Array) -> Array: return arts.call(monk.call(items, {"subclass": "Way of the Kensei", "modifiers": mods.map(func(n): return {"type": "kensei", "subType": n})}))
		got = ken.call(["Longsword"], ["longsword", "longbow"])
		ok("arts: %s a Kensei's longsword: on, by DEX" % y, got == [6, "1%s+3" % die, 6, "", true, "Martial Arts " + die], got)
		got = ken.call(["Longsword"], ["battleaxe", "longbow"])
		ok("arts: %s …not one of theirs: off" % y, got[3] == no and got[1] == "2", got)
		got = ken.call(["Longsword"], [])
		ok("arts: %s …the export doesn't say which: a weapon never turns it off" % y, got[3] == "" and got[1] == "1%s+3" % die, got)
		got = ken.call(["Shield"], [])
		ok("arts: %s …a shield still does" % y, got[3].contains("Shield") and got[1] == "2", got)
		# Tasha's Dedicated Weapon, the same way (the user, 2026-12-23): the one ticked is a monk weapon; with
		# none ticked, or an optional feature the file gives by number only, no weapon turns it off.
		var ded := func(items: Array, tick: String, how: String) -> Array:
			var m: Dictionary = monk.call(items)
			if how == "named":
				m.features.append({"name": "Dedicated Weapon"})
			else:
				m["meta"]["unnamedFeatures"] = 1
			for it in m["items"]:
				if it.name == tick:
					it.weapon["dedicated"] = true
			return arts.call(m)
		for how in ["named", "by number"]:
			got = ded.call(["Longsword"], "Longsword", how)
			ok("arts: %s Dedicated Weapon (%s), the longsword ticked: on, by DEX" % [y, how], got == [6, "1%s+3" % die, 6, "", true, "Martial Arts " + die], got)
			got = ded.call(["Longsword", "Battleaxe"], "Longsword", how)
			ok("arts: %s …a battleaxe beside it: off" % y, got[3] == "Only with monk weapons: your Battleaxe is equipped" and got[1] == "2", got)
			got = ded.call(["Longsword"], "", how)
			ok("arts: %s …none ticked: a weapon never turns it off" % y, got[3] == "" and got[1] == "1%s+3" % die, got)
			got = ded.call(["Shield"], "", how)
			ok("arts: %s …a shield still does" % y, got[3].contains("Shield"), got)
		for n in ["hand-crossbow", "crossbow-hand"]:
			ok("arts: %s a kensei's %s is a monk weapon" % [y, n], Rules.monk_weapon({"attack": "ranged", "category": "martial", "baseType": "Crossbow, Hand", "properties": ["Light"]}, y == "2024", {"modifiers": [{"type": "kensei", "subType": n}]}))
	# D&D Beyond's file: the tick is type 48 on the item's number; the optional features are numbers.
	var raw := func(ticks: Array, opt: Array) -> Dictionary:
		var sword := func(id: int, n: String) -> Dictionary: return {"id": id, "equipped": true, "quantity": 1, "definition": {"id": id + 1000, "name": n, "type": n, "filterType": "Weapon", "categoryId": 2, "attackType": 1, "damage": {"diceString": "1d8"}, "damageType": "Slashing", "properties": [{"name": "Versatile", "notes": "1d10"}]}}
		return load("res://core/import_ddb.gd").convert({"id": 7, "name": "M", "baseHitPoints": 30, "stats": range(1, 7).map(func(k): return {"id": k, "value": [12, 17, 14, 10, 14, 10][k - 1]}),
			"modifiers": {"class": [{"id": "1", "type": "proficiency", "subType": "simple-weapons"}]}, "classes": [{"level": 5, "definition": {"name": "Monk", "hitDice": 8}, "classFeatures": [{"definition": {"id": 11, "name": "Martial Arts", "description": "x"}}]}],
			"inventory": [sword.call(501, "Longsword"), sword.call(502, "Battleaxe")], "characterValues": ticks, "optionalClassFeatures": opt})
	var tick := {"typeId": 48, "value": true, "valueId": "501", "valueTypeId": "1"}
	var add := {"classFeatureId": 99, "affectedClassFeatureId": null}
	var im: Dictionary = raw.call([tick], [add])
	ok("import: the Dedicated Weapon tick goes on its weapon only", im["items"].map(func(i): return i.weapon.get("dedicated", false)) == [true, false], im["items"])
	ok("import: …and isn't a value left out", not im.meta.warnings.any(func(w): return str(w).contains("characterValues")), im.meta.warnings)
	ok("import: …unticked again, or another tick: neither", raw.call([tick.merged({"value": false}, true), tick.merged({"typeId": 20}, true)], [])["items"].all(func(i): return not i.weapon.get("dedicated", false)))
	ok("import: other values are still told", raw.call([{"typeId": 8, "value": "Fang", "valueId": "501"}], []).meta.warnings.any(func(w): return str(w).contains("characterValues")))
	ok("import: the battleaxe turns it off, not the longsword", Rules.arts_block(im) == {"name": "Battleaxe", "weapon": true}, Rules.arts_block(im))
	ok("import: an optional feature given by number, no tick: on", raw.call([], [add]).meta.unnamedFeatures == 1 and Rules.arts_block(raw.call([], [add])).is_empty())
	ok("import: one that replaces a feature, or that the class lists by name, isn't it", raw.call([], [{"classFeatureId": 98, "affectedClassFeatureId": 11}, {"classFeatureId": 11, "affectedClassFeatureId": null}]).meta.unnamedFeatures == 0)
	ok("import: no optional feature: the longsword turns it off", Rules.arts_block(raw.call([], [])).get("name", "") == "Longsword", Rules.arts_block(raw.call([], [])))
	arts_done = true

# A review's list of 2026-12-22, each checked against SRD 5.1 / 5.2 (the data's text).
func _review_22() -> void:
	var Maker = load("res://core/maker.gd")
	var Fight = load("res://core/fight.gd")
	var Reactions = load("res://core/reactions.gd")
	var spell_of := func(n: String, y: String, src := "Druid") -> Dictionary:
		return load("res://core/srd_spells.gd").find(n, y).duplicate(true).merged({"source": src, "prepared": true}, true)
	# 1. Action Surge, as the 2014 data names it ("Action Surge (1 use)", "(2 uses)").
	for w in [["2014", 2], ["2014", 17], ["2024", 2]]:
		var fi: Dictionary = Maker.make({"year": w[0], "class": "Fighter", "level": w[1]})
		ok("%s fighter made at %d: Action Surge in the turn" % w, Fight.turn_kit(fi, Rules.compute(fi)).surge == true, fi.features.map(func(f): return f.name))
	# 2. No spells in a beast's shape (both years), but Beast Spells at druid 18.
	for y in ["2014", "2024"]:
		var dr := _pc(y, "Druid", 5, {"spells": [spell_of.call("Cure Wounds", y)]})
		ok("%s druid: Cure Wounds before the shape" % y, Effects.no_casting(dr, "Cure Wounds") == "")
		Play.take_shape(dr, "wolf", "Wolf", 11, false)
		ok("%s druid as a wolf: no spells" % y, Effects.no_casting(dr, "Cure Wounds") != "" and Effects.no_casting(dr) != "", Effects.no_casting(dr, "Cure Wounds"))
		var dsh = load("res://ui/sheet.gd").new().setup(dr)
		root.add_child(dsh)
		await _frames()
		ok("%s: the sheet won't cast it" % y, dsh._no_casting("Cure Wounds") == true)
		Play.leave_shape(dr)
		ok("%s: itself again, it casts" % y, Effects.no_casting(dr, "Cure Wounds") == "" and dsh._no_casting("Cure Wounds") == false)
		dsh.queue_free()
		await _frames()
	var b14 := _pc("2014", "Druid", 18, {"features": [{"name": "Beast Spells"}], "spells": [spell_of.call("Cure Wounds", "2014"), spell_of.call("Barkskin", "2014"),
		spell_of.call("Stoneskin", "2014"), spell_of.call("Shield", "2014", "Wizard")]})
	Play.take_shape(b14, "wolf", "Wolf", 11, false)
	ok("2014 Beast Spells: Cure Wounds (V, S) yes; Barkskin (a material) no; a wizard's Shield no",
		Effects.no_casting(b14, "Cure Wounds") == "" and Effects.no_casting(b14, "Barkskin") != "" and Effects.no_casting(b14, "Shield") != "",
		[Effects.no_casting(b14, "Barkskin"), Effects.no_casting(b14, "Shield")])
	var bsh = load("res://ui/sheet.gd").new().setup(b14)
	root.add_child(bsh)
	await _frames()
	ok("…the sheet asks about the spell cast", bsh._no_casting("Barkskin") == true and bsh._no_casting("Cure Wounds") == false)
	bsh.queue_free()
	await _frames()
	ok("…and Shield isn't offered as a reaction", not Reactions.for_hit(b14, "slashing", {"roll": 15}).any(func(x): return str(x.get("name", "")) == "Shield"))
	b14.features.append({"name": "Archdruid"})
	ok("2014 Archdruid: Barkskin's bark it can do without; Stoneskin's 100 gp of diamond dust it can't",
		Effects.no_casting(b14, "Barkskin") == "" and Effects.no_casting(b14, "Stoneskin") != "", Effects.no_casting(b14, "Barkskin"))
	var b24 := _pc("2024", "Druid", 18, {"features": [{"name": "Beast Spells"}], "spells": [spell_of.call("Barkskin", "2024"), spell_of.call("Stoneskin", "2024"),
		spell_of.call("Shield", "2024", "Wizard")]})
	Play.take_shape(b24, "wolf", "Wolf", 11, false)
	ok("2024 Beast Spells: Barkskin yes, Shield yes; Stoneskin (a cost, consumed) no",
		Effects.no_casting(b24, "Barkskin") == "" and Effects.no_casting(b24, "Shield") == "" and Effects.no_casting(b24, "Stoneskin") != "", Effects.no_casting(b24, "Stoneskin"))
	# 3. Wild Shape: the beast's skill proficiencies and its higher bonus, 2024 as 2014.
	for w in [["2014", 3], ["2024", 5]]:
		var wd := _pc(w[0], "Druid", 2)
		Play.take_shape(wd, "wolf", "Wolf", 11, false)
		var per: Dictionary = Rules.compute(wd).skills.filter(func(k): return k.id == "perception")[0]
		var ste: Dictionary = Rules.compute(wd).skills.filter(func(k): return k.id == "stealth")[0]
		ok("%s druid 2 (WIS +0) as a wolf: Perception +%d, the wolf's; Stealth proficient (+2 DEX, +2)" % w,
			int(per.total) == int(w[1]) and float(ste.prof) >= 1.0 and int(ste.total) == 4, [per.total, ste.total, ste.prof])
	# 4. 2024's prepared spells, every class by its table: the Bard's, Sorcerer's and Warlock's too.
	for w in [["Bard", 5, 9], ["Sorcerer", 3, 6], ["Warlock", 11, 11], ["Wizard", 14, 18]]:
		var pc: Dictionary = Maker.make({"year": "2024", "class": w[0], "level": w[1]})
		var lim: Array = Play.prepare_limits(pc, Rules.compute(pc))
		ok("2024 %s %d: %d prepared at most, %d now" % [w[0], w[1], w[2], int(lim[0].count) if lim.size() else -1], lim.size() == 1 and int(lim[0].max) == int(w[2]) and int(lim[0].count) <= int(w[2]), lim)
	var arc: Dictionary = Maker.make({"year": "2024", "class": "Warlock", "level": 11})
	var arc_lim: Array = Play.prepare_limits(arc, Rules.compute(arc))
	ok("…the warlock's Mystic Arcanum (a use of its own) isn't one of them",
		arc.spells.any(func(x): return x.get("uses") is Dictionary and int(x.level) == 6) and arc_lim.size() == 1 and int(arc_lim[0].count) == 11, arc_lim)
	var s14: Dictionary = Maker.make({"year": "2014", "class": "Sorcerer", "level": 3})
	ok("2014 sorcerer: spells known, no prepared count", Play.prepare_limits(s14, Rules.compute(s14)).is_empty())
	# 5. Hellish Rebuke's DC: the spell's own, by its ability.
	var rebuke := {"name": "Hellish Rebuke", "level": 1, "source": "Tiefling", "ability": "cha", "prepared": true, "alwaysPrepared": true, "castingTime": "1 reaction",
		"usesSlot": false, "uses": {"max": 1, "used": 0, "reset": "long"}, "save": "dex", "components": "V, S"}
	var hr_dc := func(c0: Dictionary) -> int:
		var hit := {"roll": 15, "from": "Ogre", "dmg": 5, "type": "bludgeoning"}
		for r in Reactions.for_hit(c0, "bludgeoning", hit):
			if str(r.name) == "Hellish Rebuke":
				return int(Reactions.use(c0, r, hit).get("dc", 0))
		return -1
	var tf := _pc("2014", "Fighter", 5, {"spells": [rebuke.duplicate(true)]})
	tf.abilities.cha.base = 16
	var dc_f: int = hr_dc.call(tf)  # once: it spends the spell's one use
	ok("2014 tiefling fighter 5, CHA 16: DC 14 (8 + 3 + 3), not 13", dc_f == 14, dc_f)
	var tw := _pc("2024", "Wizard", 5, {"classes": [{"name": "Wizard", "level": 5, "hitDie": 6, "hitDiceUsed": 0, "spellcasting": {"ability": "int"}}], "spells": [rebuke.duplicate(true)]})
	tw.abilities.int.base = 18
	tw.abilities.cha.base = 12
	var dc_w: int = hr_dc.call(tw)
	ok("a tiefling wizard (INT 18, CHA 12): DC 12 by CHA, not the wizard's 15", dc_w == 12, dc_w)
	# 6. Exhaustion: 2014 level 4 halves the hit point maximum; level 6 is death (both years).
	var ex := _pc("2014")  # 44 + 2 × 5 = 54
	Play.damage(ex, 10)
	Play.set_exhaustion(ex, 4)
	var hp4: Dictionary = Rules.compute(ex).hitPoints
	ok("2014 Exhaustion 4: 54 max → 27; 44 HP → 27", int(hp4.max) == 27 and int(hp4.current) == 27, [hp4.max, hp4.current])
	Play.set_exhaustion(ex, 3)
	ok("…back to 3: 54 max, still 27 HP (no heal)", int(Rules.compute(ex).hitPoints.max) == 54 and int(Rules.compute(ex).hitPoints.current) == 27, Rules.compute(ex).hitPoints)
	Play.set_exhaustion(ex, 4)
	Play.long_rest(ex)
	ok("…a long rest at 4: level 3, all 54", Play.exhaustion(ex) == 3 and int(Rules.compute(ex).hitPoints.current) == 54, [Play.exhaustion(ex), Rules.compute(ex).hitPoints.current])
	var ex24 := _pc("2024")
	Play.set_exhaustion(ex24, 5)
	ok("2024 Exhaustion 5: the maximum stays 54", int(Rules.compute(ex24).hitPoints.max) == 54)
	for e6 in [ex, ex24]:
		Play.set_exhaustion(e6, 6)
		ok("%s Exhaustion 6: dead, whatever the hit points; no heal helps" % e6.meta.rules, Play.death_state(e6) == "dead" and Play.heal_blocked(e6) != "", [Play.death_state(e6), Rules.compute(e6).hitPoints])
	var esh = load("res://ui/sheet.gd").new().setup(ex24)
	root.add_child(esh)
	await _frames()
	ok("…the sheet's hit points say DEAD", _labels(esh).any(func(l): return str(l.text) == "HIT POINTS · DEAD"))
	esh.queue_free()
	await _frames()
	Play.set_exhaustion(ex24, 5)
	ok("…and 5 isn't", Play.death_state(ex24) == "")
	# 7. Relentless Endurance with temporary HP: killed outright counts only what got past them.
	var orc_of := func() -> Dictionary:
		var o := _pc("2014", "Fighter", 5, {"features": [{"name": "Relentless Endurance", "kind": "race"}], "resources": [{"name": "Relentless Endurance", "max": 1, "used": 0, "reset": "long"}]})
		Play.damage(o, 49)  # 5 of 54 left
		o.state["tempHp"] = 10
		return o
	var o1: Dictionary = orc_of.call()
	var rnet = load("res://core/table_net.gd").get_net(self)
	rnet.process_mode = Node.PROCESS_MODE_DISABLED
	rnet.ch = o1
	rnet.fight = {}
	rnet.turn = {}
	rnet.take_hit({"id": "rv1", "from": "Ogre", "dmg": 60, "type": "bludgeoning"})
	ok("5 HP and 10 temp, a hit of 60 from the DM: 45 past 0, under 54: Relentless Endurance, 1 HP", int(Rules.compute(o1).hitPoints.current) == 1, [Rules.compute(o1).hitPoints, rnet.log_entry("rv1")])
	var o2: Dictionary = orc_of.call()
	var osh = load("res://ui/sheet.gd").new().setup(o2)
	root.add_child(osh)
	await _frames()
	osh._hp_pad_done({"mode": "damage", "n": 60, "type": ""})
	ok("…the same 60 on the HP pad: 1 HP", int(Rules.compute(o2).hitPoints.current) == 1, Rules.compute(o2).hitPoints)
	osh.queue_free()
	await _frames()
	var o3: Dictionary = orc_of.call()
	rnet.ch = o3
	rnet.take_hit({"id": "rv2", "from": "Ogre", "dmg": 69, "type": "bludgeoning"})
	ok("…69 (54 past 0): killed outright, no Relentless", Play.death_state(o3) == "dead" and int(o3.resources[0].used) == 0, [Play.death_state(o3), o3.resources])
	rnet.ch = {}

# The same review's second list (2026-12-22), each against SRD 5.1 / 5.2 (the data's text).
func _review_22b() -> void:
	var Sheet = load("res://ui/sheet.gd")
	var RP = load("res://ui/roll_pad.gd")
	var attack_of := func(c0: Dictionary, n: String) -> Dictionary:
		return Rules.compute(c0).attacks.filter(func(a): return str(a.name) == n)[0]
	# 1. Rage: 2014 "a melee weapon attack using Strength", so not a handaxe thrown past its reach (a
	# ranged attack); 2024 "an attack using Strength", thrown too.
	var axe := {"id": "ha1", "name": "Handaxe", "equipped": true, "quantity": 1, "weapon": {"category": "simple", "attack": "melee", "damage": "1d6", "damageType": "slashing",
		"properties": ["Light", "Thrown"], "baseType": "Handaxe", "range": 20, "longRange": 60}}
	for y in ["2014", "2024"]:
		var bb := _pc(y, "Barbarian", 5, {"items": [axe.duplicate(true)]})
		Effects.set_on(bb, "Rage", true)
		var ha: Dictionary = attack_of.call(bb, "Handaxe")
		var thrown := str(Sheet.throw_line(ha, true).damage)
		if y == "2014":
			ok("2014 raging, STR +3: a handaxe swung 1d6+5, thrown 1d6+3; thrown off-hand 1d6 (the off-hand's 1d6+2 less the Rage)", str(ha.damage).begins_with("1d6+5 ")
				and thrown.begins_with("1d6+3 ") and str(ha.get("offhandThrown", "")).begins_with("1d6 ") and str(ha.offhand).begins_with("1d6+2 "), ha)
		else:
			ok("2024 raging: thrown it's still 1d6+5", str(ha.damage).begins_with("1d6+5 ") and thrown.begins_with("1d6+5 ") and not ha.has("offhandThrown"), ha)
	var calm := _pc("2014", "Barbarian", 5, {"items": [axe.duplicate(true)]})
	ok("…2014 not raging: 1d6+3 either way, no thrown line", str(attack_of.call(calm, "Handaxe").damage).begins_with("1d6+3 ") and not attack_of.call(calm, "Handaxe").has("thrownDamage"))
	# 2. An ability check with no skill: 2014's Jack of All Trades (half proficiency on "any ability
	# check"), 2024's only with a skill; a Stone of Good Luck's +1 on every check.
	var joat := [{"type": "half-proficiency", "subType": "ability-checks", "from": "Jack of All Trades"}]
	var b14 := _pc("2014", "Bard", 2, {"modifiers": joat.duplicate(true)})
	var b24 := _pc("2024", "Bard", 2, {"modifiers": joat.duplicate(true)})
	ok("2014 bard 2, STR +3: a Strength check +4; 2024: +3", int(Rules.compute(b14).checks.str.total) == 4 and int(Rules.compute(b24).checks.str.total) == 3, [Rules.compute(b14).checks.str, Rules.compute(b24).checks.str])
	var luck := _pc("2024", "Fighter", 5, {"items": [{"id": "sl1", "name": "Stone of Good Luck", "own": true, "equipped": true, "requiresAttunement": true, "attuned": true}]})
	ok("2024 fighter, DEX +1, a Stone of Good Luck: a Dexterity check +2", int(Rules.compute(luck).checks.dex.total) == 2, Rules.compute(luck).checks.dex)
	for w in [[b14, 4], [b24, 3]]:
		var bsh = Sheet.new().setup(w[0])
		root.add_child(bsh)
		await _frames()
		bsh._last_d20 = {}
		_tap_ctl(_ability_card(bsh, "STR"))
		await _frames(4)
		ok("%s: the sheet's STR card rolls d20 + %d" % [w[0].meta.rules, w[1]], int(bsh._last_d20.get("bonus", -99)) == int(w[1]), bsh._last_d20)
		bsh.queue_free()
		await _frames()
	var desk = load("res://core/agent_desk.gd").new()
	desk.ch = b14
	var said: String = load("res://core/agent_tools.gd").run(desk, "check", {"what": "Strength"}).content[0].text
	ok("…the agent's Strength check too: + 4", said.begins_with("Strength check: d20 (") and said.contains(" + 4 = "), said)
	# 3. A paladin's own Aura of Protection: 2014 "you must be conscious", 2024 off while Incapacitated.
	for y in ["2014", "2024"]:
		var pal := _pc(y, "Paladin", 6, {"features": [{"name": "Aura of Protection"}], "modifiers": [{"type": "bonus", "subType": "saving-throws", "value": 0, "ability": "cha", "from": "Aura of Protection"}]})
		pal.abilities.cha.base = 16
		var dex_save := func() -> int:
			return int(Rules.compute(pal).saves.dex.total)
		ok("%s paladin 6, DEX +1, CHA +3: DEX save +4" % y, dex_save.call() == 4, dex_save.call())
		Play.set_condition(pal, "Paralyzed", true)
		ok("…Paralyzed: %s" % ("+1 (it brings Incapacitated)" if y == "2024" else "+4 (still conscious)"), dex_save.call() == (1 if y == "2024" else 4), dex_save.call())
		Play.set_condition(pal, "Paralyzed", false)
		Play.damage(pal, 100)
		ok("…at 0 HP (Unconscious): +1, and no aura for the others", dex_save.call() == 1 and Effects.aura_of(pal).is_empty(), [dex_save.call(), Play.conditions(pal)])
	# 4. Evasion: a DEX save for half, no damage on a success and half on a fail; 2024 not while
	# Incapacitated. Only DEX, only half on a success.
	var rnet = load("res://core/table_net.gd").get_net(self)
	rnet.process_mode = Node.PROCESS_MODE_DISABLED
	rnet.fight = {}
	rnet.turn = {}
	var took := func(c0: Dictionary, id: String, ab: String, d: int, half := true) -> int:
		rnet.ch = c0
		Play.heal(c0, 999)
		var hp0 := int(Rules.compute(c0).hitPoints.current)
		rnet.take_hit({"id": id, "from": "Fireball", "dmg": 20, "type": "fire", "save_ab": ab, "dc": 12, "save_d": d, "half": half})
		return hp0 - int(Rules.compute(c0).hitPoints.current)
	for y in ["2014", "2024"]:
		var ro := _pc(y, "Rogue", 7, {"features": [{"name": "Evasion"}]})
		ok("%s rogue 7, Evasion: a DEX save for half made, 0; failed, 10" % y, took.call(ro, "ev1" + y, "dex", 15) == 0 and took.call(ro, "ev2" + y, "dex", 2) == 10)
		ok("…History says why", str(rnet.log_entry("ev1" + y).get("note", "")).contains("Evasion: no damage"), rnet.log_entry("ev1" + y))
		ok("…a CON save for half: made, 10; a DEX save with nothing on a success: failed, 20",
			took.call(ro, "ev3" + y, "con", 15) == 10 and took.call(ro, "ev4" + y, "dex", 2, false) == 20)
		Play.set_condition(ro, "Stunned", true)  # a DEX save fails by itself
		ok("…Stunned: %s" % ("20 (Incapacitated: no Evasion)" if y == "2024" else "10 (still Evasion)"), took.call(ro, "ev5" + y, "dex", 15) == (20 if y == "2024" else 10))
		Play.set_condition(ro, "Stunned", false)
		var ask = load("res://ui/save_ask.gd").new()
		ask.setup({}, ro, {"dmg": 20, "type": "fire", "dc": 12, "half": true, "from": "Fireball"}, "dex", 4)
		root.add_child(ask)
		await _frames()
		ok("…the save card says so", _labels(ask).any(func(l): return str(l.text) == "On a fail: half of 20 fire. On a success: nothing (Evasion)."), _labels(ask).map(func(l): return l.text))
		ask.queue_free()
		var no := _pc(y, "Fighter", 7)
		ok("%s a fighter: made, 10; failed, 20" % y, took.call(no, "ev6" + y, "dex", 15) == 10 and took.call(no, "ev7" + y, "dex", 2) == 20)
	var hunt := _pc("2014", "Ranger", 15, {"features": [{"name": "Superior Hunter's Defense"}, {"name": "Evasion", "kind": "option"}]})
	ok("2014 Hunter 15's Evasion: made, 0", took.call(hunt, "ev8", "dex", 15) == 0)
	rnet.ch = {}
	await _frames()
	# 5. 2014 Improved Divine Smite ("hit a creature with a melee weapon"), 2024 Radiant Strikes ("a Melee
	# weapon or an Unarmed Strike"): 1d8 radiant, doubled on a critical hit.
	var sword := {"name": "Longsword", "kind": "weapon", "toHit": 5, "damage": "1d8+3 slashing", "ab": "str"}
	var fist := {"name": "Unarmed Strike", "kind": "unarmed", "damage": "4 Bludgeoning"}
	var bow := {"name": "Longbow", "kind": "weapon", "ranged": true, "damage": "1d8+1 piercing"}
	for y in ["2014", "2024"]:
		var nm := "Improved Divine Smite" if y == "2014" else "Radiant Strikes"
		var psh = Sheet.new().setup(_pc(y, "Paladin", 11))
		root.add_child(psh)
		await _frames()
		var rr: Dictionary = await psh._rider_roll(sword, false)
		var rc: Dictionary = await psh._rider_roll(sword, true)
		ok("%s paladin 11, a longsword hit: %s 1d8, a critical 2d8" % [y, nm], rr.lines.size() == 1 and str(rr.lines[0][0]).begins_with(nm + ": 1d8")
			and int(rr.add) >= 1 and int(rr.add) <= 8 and str(rc.lines[0][0]).begins_with(nm + ": 2d8") and int(rc.add) >= 2, [rr, rc])
		ok("…a longbow: none", (await psh._rider_roll(bow, false)).lines.is_empty())
		var fr: Dictionary = await psh._rider_roll(fist, false)
		ok("…an unarmed strike: %s" % ("none (not a weapon)" if y == "2014" else "1d8"), fr.lines.size() == (0 if y == "2014" else 1), fr)
		psh.queue_free()
		await _frames()
		var p10 = Sheet.new().setup(_pc(y, "Paladin", 10))
		root.add_child(p10)
		await _frames()
		ok("%s paladin 10: none yet" % y, (await p10._rider_roll(sword, false)).lines.is_empty())
		p10.queue_free()
		await _frames()
	# 6. A Champion's Improved Critical (19-20) and Superior Critical (18-20), both years, weapons and
	# unarmed strikes, not spells. Below 20 a critical only if it hits: doubled dice, not sent as a 20.
	for y in ["2014", "2024"]:
		var c3 := _pc(y, "Fighter", 3, {"features": [{"name": "Improved Critical"}]})
		var c15 := _pc(y, "Fighter", 15, {"features": [{"name": "Improved Critical"}, {"name": "Superior Critical"}]})
		ok("%s Champion 3: 19 with a sword or a fist, 20 with a spell; 15: 18; another fighter: 20" % y, int(Play.crit_range(c3, sword).min) == 19
			and int(Play.crit_range(c3, fist).min) == 19 and int(Play.crit_range(c3, {"name": "Fire Bolt", "kind": "spell"}).min) == 20
			and int(Play.crit_range(c15, sword).min) == 18 and int(Play.crit_range(_pc(y, "Fighter", 15), sword).min) == 20)
	RP.set_real_dice(true)
	var c14 := _pc("2014", "Fighter", 3, {"features": [{"name": "Improved Critical"}]})
	for w in [[c14, 19, "2d8"], [c14, 18, "1d8"], [_pc("2014", "Fighter", 3), 19, "1d8"]]:
		var fsh = Sheet.new().setup(w[0])
		root.add_child(fsh)
		await _frames()
		var dice := [""]
		var go := func():
			await fsh.rail_attack(sword)
		go.call()
		await _frames(4)
		for pd in root.get_children():
			if pd.get_script() == RP and str(pd.what) == "d20":
				pd._finish({"n": w[1]})
		await _frames(4)
		for pd in root.get_children():
			if pd.get_script() == RP and str(pd.what) != "d20":
				dice[0] = str(pd.what)
				pd._finish({"app": true})
		await _frames(4)
		ok("a %d on the d20 (%s): its damage %s" % [w[1], "Improved Critical" if w[0].features.size() else "no feature", w[2]], dice[0] == w[2], dice[0])
		if w[2] == "2d8":
			ok("…said: a critical hit if it hits", _labels(root).any(func(l): return str(l.text).begins_with("A critical hit if it hits: Improved Critical, 19-20")))
			fsh._last_hit = {}
			var go2 := func():
				await fsh._roll_attack(sword)
			go2.call()
			await _frames(4)
			for pd in root.get_children():
				if pd.get_script() == RP:
					pd._finish({"n": 19})
			await _frames(4)
			ok("…the sheet's to-hit alone: kept as a critical if it hits, not a 20 (the DM's card checks the AC)",
				fsh._last_hit.get("auto", false) == true and fsh._last_hit.get("crit", true) == false, fsh._last_hit)
		fsh.queue_free()
		await _frames()
	RP.set_real_dice(false)
	for pd in root.get_children():
		if pd.get_script() == RP:
			pd._finish({"cancel": true})
	await _frames()

# A review's item and spell data, 2026-12-22, each against the data's own SRD text.
func _review_22c() -> void:
	var SI = load("res://core/srd_items.gd")
	var IR = load("res://core/item_rules.gd")
	# 1. 2014's Mithral Armor (Half Plate) is armour, not a weapon.
	ok("2014 Mithral Armor (Half Plate) is Armor", SI.find("Mithral Armor (Half Plate)", "2014").get("type") == "Armor", SI.find("Mithral Armor (Half Plate)", "2014").get("type"))
	# 2. Only a potion's text heals by "regain XdY hit points": the Ring of Regeneration heals by itself.
	var regen: Dictionary = SI.find("Ring of Regeneration", "2014")
	ok("2014 Ring of Regeneration: nothing to drink, not used up", SI.use_of(regen).is_empty() and not SI.is_consumable(regen), SI.use_of(regen))
	ok("…a potion's text still heals; 2014's Restorative Ointment 2d8+2", str(SI.use_of({"name": "Draught", "type": "Potion", "description": "You regain 2d4 + 2 hit points."}).get("roll", "")) == "2d4+2"
		and str(SI.use_of(SI.find("Restorative Ointment", "2014")).get("roll", "")) == "2d8+2", SI.use_of(SI.find("Restorative Ointment", "2014")))
	# 3. Used up, by their text.
	for y in ["2014", "2024"]:
		var gone := []
		for n in ["Dust of Disappearance", "Dust of Dryness", "Dust of Sneezing and Choking", "Feather Token" if y == "2014" else "Feather Token (Bird)",
				"Universal Solvent", "Sovereign Glue", "Marvelous Pigments", "Bead of Force"]:
			var e: Dictionary = SI.find(n, y)
			if e.is_empty() or not SI.is_consumable(e):
				gone.append(n)
		ok("%s: the dusts, a feather token, the solvent, the glue, the pigments, a bead of force are used up (Use one)" % y, gone.is_empty(), gone)
	# 4. Charges the text gives.
	for w in [["2014", "Pipes of Haunting", 3], ["2024", "Pipes of Haunting", 3], ["2014", "Pipes of the Sewers", 3], ["2024", "Pipes of the Sewers", 3],
			["2014", "Cube of Force", 36], ["2024", "Cube of Force", 10], ["2014", "Chime of Opening", 10], ["2024", "Chime of Opening", 10]]:
		var e: Dictionary = SI.find(w[1], w[0])
		var how := "other" if w[1] == "Chime of Opening" else "dawn"
		ok("%s %s: %d charges (%s)" % [w[0], w[1], w[2], how], int(e.get("charges", 0)) == w[2] and str(e.get("reset", "")) == how, [e.get("charges"), e.get("reset"), e.get("resetText")])
	# 5. Dragon Scale Mail: the dragon's type, from its table.
	ok("Dragon Scale Mail: acid, cold, fire, lightning or poison", IR.choices("Dragon Scale Mail") == ["Acid", "Cold", "Fire", "Lightning", "Poison"], IR.choices("Dragon Scale Mail"))
	var res := func(c0: Dictionary, ty: String) -> bool:
		return Rules.active_modifiers(c0).any(func(m): return m.get("type") == "resistance" and m.get("subType") == ty)
	var item_pc := func(y: String, cls: String, n: String) -> Dictionary:
		var c0 := _pc(y, cls, 5)
		var id := Play.add_item(c0, SI.find(n, y))
		for it in c0.items:
			if it.id == id:
				it["equipped"] = true
				it["attuned"] = true
		return c0
	# 6. The staffs' resistance while held.
	for y in ["2014", "2024"]:
		ok("%s Staff of Fire held: resistance to fire; Staff of Frost: cold" % y, res.call(item_pc.call(y, "Wizard", "Staff of Fire"), "fire") and res.call(item_pc.call(y, "Wizard", "Staff of Frost"), "cold"))
	# 7. 2014's talismans: +2 spell attacks for a cleric or paladin only (the alignment isn't checked).
	var plus2 := func(c0: Dictionary) -> bool:
		return Rules.active_modifiers(c0).any(func(m): return m.get("type") == "bonus" and m.get("subType") == "spell-attacks" and int(U.num(m.get("value"))) == 2)
	for n in ["Talisman of Pure Good", "Talisman of Ultimate Evil"]:
		ok("2014 %s: +2 spell attacks for a cleric, none for a wizard; 2024 a wizard's too" % n, plus2.call(item_pc.call("2014", "Cleric", n)) and not plus2.call(item_pc.call("2014", "Wizard", n))
			and plus2.call(item_pc.call("2024", "Wizard", n)))
	# 8. The walls' higher-level dice ("At Higher Levels" / "Using a Higher-Level Spell Slot").
	var sp: Dictionary = load("res://core/srd_spells.gd").data()
	for w in [["2014", "wall of fire", "1d8"], ["2014", "wall of ice", "2d6"], ["2014", "wall of thorns", "1d8"], ["2024", "wall of ice", "2d6"]]:
		var dm = sp[w[0]][w[1]].get("damage")
		ok("%s %s: +%s a slot level" % w, dm is Dictionary and dm.get("scaling") == "slot-level" and (dm.steps as Array).size() == 1 and str(dm.steps[0].dice) == w[2], dm)

# The audit's batch of 2026-12-22 (d), each against SRD 5.1 / 5.2's own words.
func _review_22d() -> void:
	var Sheet = load("res://ui/sheet.gd")
	var RP = load("res://ui/roll_pad.gd")
	var HitCard = load("res://ui/hit_card.gd")
	var Checks = load("res://core/checks.gd")
	var th: Dictionary = load("res://ui/themes.gd").get_theme("obsidian")
	var pads := func(what := "d20") -> Array:
		return root.get_children().filter(func(c): return c.get_script() == RP and str(c.what) == what and not c.is_queued_for_deletion())
	# 1. A halfling's Lucky (2014: "When you roll a 1 on the d20 for an attack roll, ability check, or saving
	# throw, you can reroll the die and must use the new roll") and Luck (2024: "the d20 of a D20 Test").
	var hal := _pc("2014", "Rogue", 5, {"features": [{"name": "Lucky", "source": "Lightfoot Halfling", "kind": "species"}]})
	var hal24 := _pc("2024", "Rogue", 5, {"features": [{"name": "Luck", "source": "Halfling", "kind": "species"}]})
	var feat := _pc("2024", "Fighter", 5, {"features": [{"name": "Lucky", "source": "Feat", "kind": "feat"}]})
	ok("2014 Lucky and 2024 Luck are the species trait; the 2024 feat Lucky (Luck Points) isn't", Play.lucky(hal) == "Lucky" and Play.lucky(hal24) == "Luck" and Play.lucky(feat) == "",
		[Play.lucky(hal), Play.lucky(hal24), Play.lucky(feat)])
	ok("…a 1 on one d20: rolled again; on damage, never", not Play.luck_dice(hal, "attack", [1], "").is_empty() and Play.luck_dice(hal, "damage", [1], "").is_empty()
		and Play.luck_dice(feat, "save", [1], "").is_empty() and Play.luck_dice(hal, "check", [7], "").is_empty())
	ok("…advantage, a 1 and a 15: the 15 is kept, nothing rolled again", Play.luck_dice(hal, "check", [1, 15], "adv").is_empty())
	var dl: Dictionary = Play.luck_dice(hal, "save", [1, 15], "dis")
	ok("…disadvantage, a 1 and a 15: the 1 rolled again, the lower of it and 15 kept", not dl.is_empty() and int(dl.dice[1]) == 15 and int(dl.d) == mini(int(dl.dice[0]), 15)
		and str(dl.said).begins_with("Lucky: the 1 rolled again"), dl)
	var d11: Dictionary = Play.luck_dice(hal, "save", [1, 1], "dis")
	ok("…disadvantage and two 1s: only one rolled again, so a 1 is kept", not d11.is_empty() and (d11.dice as Array).count(1) >= 1 and int(d11.d) == 1, d11)
	var a11: Dictionary = Play.luck_dice(hal24, "attack", [1, 1], "adv")
	ok("…advantage and two 1s: one rolled again, kept", not a11.is_empty() and int(a11.d) == maxi(int(a11.dice[0]), int(a11.dice[1])) and str(a11.said).begins_with("Luck: "), a11)
	# A seed whose first d20 is a 1 and the next two aren't: the app's roll, rolled again.
	var sd := -1
	var seq := []
	for k in range(1, 200000):
		seed(k)
		seq = [randi_range(1, 20), randi_range(1, 20), randi_range(1, 20)]
		if seq[0] == 1 and seq[1] != 1 and seq[2] != 1:
			sd = k
			break
	seed(sd)
	var rh := Play.roll_d20(hal, "check", "str")
	ok("the app's d20 shows a 1 (Play.roll_d20): rolled again, %d, and said" % seq[2], int(rh.d) == seq[2] and str(rh.line).contains("Lucky: the 1 rolled again, %d" % seq[2]), rh)
	seed(sd)
	var rf := Play.roll_d20(feat, "check", "str")
	ok("…the feat's owner keeps the 1", int(rf.d) == 1 and not str(rf.line).contains("Luck"), rf)
	seed(sd)
	var rnet = load("res://core/table_net.gd").get_net(self)
	rnet.process_mode = Node.PROCESS_MODE_DISABLED
	rnet.fight = {}
	rnet.turn = {}
	rnet.ch = hal
	var lh := {"id": "l22d1", "from": "Trap", "dmg": 10, "type": "fire", "save_ab": "dex", "dc": 30, "half": true}
	rnet.take_hit(lh)
	ok("a save the DM rolls with the app's die (take_hit): the 1 rolled again, %d" % seq[1], int(lh.get("_d", 0)) == seq[1] and str(lh.get("save_how", "")).contains("Lucky"), lh)
	rnet.ch = {}
	var got := [{}]
	var ask = load("res://ui/save_ask.gd").new()
	ask.setup(th, hal, {"dc": 12, "from": "Trap", "ask": true}, "dex", 2)
	root.add_child(ask)
	ask.done.connect(func(r): got[0] = r)
	await _frames()
	seed(sd)
	ask._roll()
	await _frames()
	ok("the save card's Roll: the 1 rolled again, %d" % seq[2], int(got[0].get("n", 0)) == seq[2] and str(got[0].get("how", "")).contains("Lucky"), got[0])
	randomize()
	RP.set_real_dice(true)
	var ask2 = load("res://ui/save_ask.gd").new()
	ask2.setup(th, hal, {"dc": 12, "from": "Trap", "ask": true}, "dex", 2)
	root.add_child(ask2)
	ask2.done.connect(func(r): got[0] = r)
	await _frames()
	ask2._own()
	await _frames()
	for pd in pads.call():
		pd._finish({"n": 1})
	await _frames()
	var again: Array = pads.call()
	ok("the save card's I rolled, a 1 typed: the pad asks again, Lucky's words on it", again.size() == 1 and _labels(again[0]).any(func(l): return str(l.text).begins_with("Lucky: roll the d20 that shows the 1 again")),
		again.map(func(pd): return _labels(pd).map(func(l): return l.text)))
	for pd in again:
		pd._finish({"n": 9})
	await _frames()
	ok("…9 typed: the save is 9", int(got[0].get("n", 0)) == 9 and str(got[0].get("how", "")).contains("Lucky"), got[0])
	var hsh = Sheet.new().setup(hal)
	root.add_child(hsh)
	await _frames()
	var go := func():
		await hsh._roll_check("Athletics check", 3, "check", "str")
	go.call()
	await _frames()
	for pd in pads.call():
		pd._finish({"n": 1})
	await _frames()
	again = pads.call()
	ok("the sheet's check with real dice, a 1 typed: asked again", again.size() == 1, again.size())
	for pd in again:
		pd._finish({"n": 14})
	await _frames()
	ok("…14 typed: d20 14 + 3", int(hsh._last_d20.get("d", 0)) == 14, hsh._last_d20)
	hsh.queue_free()
	RP.set_real_dice(false)
	for pd in pads.call():
		pd._finish({"cancel": true})
	await _frames()
	# 2. A rider's dice keep their own type: Hex necrotic (both years), 2024 Hunter's Mark force, 2014's
	# none (the weapon's), Divine Favor and Improved Divine Smite / Radiant Strikes radiant.
	var SS = load("res://core/srd_spells.gd")
	ok("riders' types: Hex necrotic (2014 too), Hunter's Mark 2024 force and 2014 none, Divine Favor radiant",
		str(SS.rider_of(_pc("2014"), "Hex").get("type")) == "necrotic" and str(SS.rider_of(_pc("2024"), "Hex").get("type")) == "necrotic"
		and str(SS.rider_of(_pc("2024"), "Hunter's Mark").get("type")) == "force" and SS.rider_of(_pc("2014"), "Hunter's Mark").get("type") == null
		and str(SS.rider_of(_pc("2014"), "Divine Favor").get("type")) == "radiant")
	var sword := {"name": "Longsword", "kind": "weapon", "toHit": 5, "damage": "1d8+3 Slashing", "ab": "str"}
	var pal = Sheet.new().setup(_pc("2014", "Paladin", 11, {"state": {"concentration": "Divine Favor"}}))
	root.add_child(pal)
	await _frames()
	var prr: Dictionary = await pal._rider_roll(sword, false)
	var radiant := (prr.get("parts", []) as Array).filter(func(p): return str(p.type) == "radiant")
	ok("2014 paladin 11 with Divine Favor, a longsword hit: the d4 and Improved Divine Smite's d8 go as radiant, apart from the slashing",
		radiant.size() == 1 and int(radiant[0].n) == int(prr.add) and int(prr.add) >= 2, prr)
	pal.queue_free()
	await _frames()
	var hm = Sheet.new().setup(_pc("2014", "Ranger", 5))
	root.add_child(hm)
	await _frames()
	var out := {"lines": [], "add": 0, "more": 0, "maybe": 0, "parts": []}
	hm._rider_add(out, 4, "", "slashing")
	hm._rider_add(out, 3, "slashing", "slashing")
	ok("…2014 Hunter's Mark (no type) and a rider of the weapon's own type: with the weapon's damage, no part", int(out.add) == 7 and (out.parts as Array).is_empty(), out)
	hm.queue_free()
	# The DM's card: a 2014 swarm of rats resists slashing (SRD 5.1). 10 = 6 slashing + 4 Hex necrotic: 3 + 4 = 7.
	rnet.role = "guest"
	rnet._dm = "dmdev"
	var dmch := _pc("2014", "Warlock", 5)
	dmch["maps"] = [{"map": "user://t.jpg", "table": true, "tokens": [{"id": "me1", "name": "Wren", "me": true, "c": 1, "r": 1, "target": "r1"},
		{"id": "r1", "name": "Squeak", "art": "swarm-of-rats", "ed": "2014", "c": 2, "r": 1, "hp": 24}]}]
	rnet.ch = dmch
	rnet.shared_file = "t.jpg"
	var dm_row := func() -> Dictionary:
		var box = root.get_node_or_null("HitCards/Box")
		var row := {}
		for c in (box.get_children() if box != null else []):
			if c.has_meta("s") and not c.is_queued_for_deletion():
				row = c.get_meta("s")
		return row
	HitCard.player_attack(self, th, {"id": "h22d1", "to_id": "r1", "roll": 18, "dmg": 10, "type": "slashing", "parts": [{"n": 4, "type": "necrotic"}],
		"attack": "Longsword", "who": "Wren", "dev": "dev-w"}, rnet)
	await _frames()
	var hx: Dictionary = dm_row.call()
	ok("the DM's card: 6 slashing and 4 Hex necrotic on a swarm resisting slashing: it hits for 7", int(hx.get("options", [{}])[0].get("k", -1)) == 7 and str(hx.get("type", "")) == "slashing and necrotic", hx)
	var hcs = root.get_node_or_null("HitCards")
	if hcs != null:
		hcs.free()
	HitCard.player_attack(self, th, {"id": "h22d2", "to_id": "r1", "roll": 18, "dmg": 10, "type": "slashing", "attack": "Longsword", "who": "Wren", "dev": "dev-w"}, rnet)
	await _frames()
	var old_hit: Dictionary = dm_row.call()
	ok("…a hit with no parts reads as before: 10 slashing, 5", int(old_hit.get("options", [{}])[0].get("k", -1)) == 5 and str(old_hit.get("type", "")) == "slashing", old_hit)
	hcs = root.get_node_or_null("HitCards")
	if hcs != null:
		hcs.free()
	# On a player's device (take_hit): a raging barbarian resists the slashing, not the necrotic.
	var brb := _pc("2014", "Barbarian", 5, {"features": [{"name": "Rage"}], "state": {"effects": ["Rage"]}})
	rnet.role = ""
	rnet.ch = brb
	var bh := {"id": "h22d3", "from": "Wren", "dmg": 10, "type": "slashing", "parts": [{"n": 4, "type": "necrotic"}]}
	rnet.take_hit(bh)
	var bh2 := {"id": "h22d4", "from": "Wren", "dmg": 10, "type": "slashing"}
	rnet.take_hit(bh2)
	ok("take_hit, raging: 6 slashing and 4 necrotic, 3 + 4 = 7; 10 slashing alone, 5", int(bh.get("taken", -1)) == 7 and int(bh2.get("taken", -1)) == 5, [bh.get("taken"), bh2.get("taken")])
	hcs = root.get_node_or_null("HitCards")
	if hcs != null:
		hcs.free()
	# 4. A to-hit total under 0 is a roll (a 1 with −2 is −1): sent as one, and null is "no roll".
	rnet.role = "guest"
	rnet.ch = dmch
	var wsh = Sheet.new().setup(dmch)
	root.add_child(wsh)
	await _frames()
	rnet._out.clear()
	wsh._send_attack("Longsword", -1, false, 7, "slashing", false, {"parts": [{"n": 3, "type": "necrotic"}]})
	wsh._send_attack("Longsword", null, false, 7, "slashing", false, {"parts": []})
	await _frames()
	var sent: Array = rnet._out.map(func(b): return JSON.parse_string((b as PackedByteArray).get_string_from_utf8()) if b is PackedByteArray else b) \
		.filter(func(m): return m is Dictionary and m.get("m") is Dictionary and str(m.m.get("t", "")) == "attack").map(func(m): return m.m.r)
	ok("an attack total of −1 goes to the DM as a roll of −1, with its parts", sent.size() == 2 and sent[0].has("roll") and int(sent[0].roll) == -1
		and (sent[0].get("parts", []) as Array).size() == 1, sent)
	ok("…no roll (null): none sent, and no empty parts", sent.size() == 2 and not sent[1].has("roll") and not sent[1].has("parts"), sent)
	HitCard.player_attack(self, th, {"id": "h22d5", "to_id": "r1", "roll": -1, "dmg": 7, "type": "slashing", "attack": "Club", "who": "Wren", "dev": "dev-w"}, rnet)
	await _frames()
	var neg: Dictionary = dm_row.call()
	ok("…the DM's card: −1 vs its AC, a miss picked", str(neg.get("kind", "")) == "roll" and int(neg.get("pick", 0)) == 1 and str(neg.get("how", "")).begins_with("-1 vs AC"), neg)
	hcs = root.get_node_or_null("HitCards")
	if hcs != null:
		hcs.free()
	wsh.queue_free()
	rnet._out.clear()
	await _frames()
	# 3. The DM's "Type the number" pad, for a rogue with Evasion on a DEX save for half: "you instead take
	# no damage if you succeed on the saving throw, and only half damage if you fail" (SRD 5.1 and 5.2).
	var ro := _pc("2014", "Rogue", 7, {"features": [{"name": "Evasion"}]})
	rnet.role = ""
	rnet.ch = {}
	rnet.sheets["dev-ro"] = ro
	HitCard.save_wait(self, th, {"hid": "s22d1", "dev": "dev-ro", "who": "Fire trap", "what": "Fireball", "to": "Wren", "ab": "dex", "dc": 15, "bonus": 4, "half": true}, rnet)
	await _frames()
	_tap_text(root, "Type the number")
	await _frames()
	var dmp: Array = pads.call()
	var note_of := func(pd) -> String:
		var ls: Array = _labels(pd).filter(func(l): return str(l.text).begins_with("The number on their d20"))
		return str(ls[0].text) if ls.size() else ""
	ok("the floating card's pad (an older device's message, the rogue's sheet here): Evasion's words",
		dmp.size() == 1 and note_of.call(dmp[0]) == "The number on their d20. DC 15: no damage on a success, half on a fail (Evasion).", dmp.map(func(pd): return note_of.call(pd)))
	for pd in dmp:
		pd._finish({"cancel": true})
	hcs = root.get_node_or_null("HitCards")
	if hcs != null:
		hcs.free()
	await _frames()
	HitCard.save_wait(self, th, {"hid": "s22d2", "dev": "dev-x", "who": "Fire trap", "what": "Fireball", "to": "Eri", "ab": "dex", "dc": 15, "bonus": 4, "half": true, "ev": "", "luck": "Lucky"}, rnet)
	await _frames()
	_tap_text(root, "Type the number")
	await _frames()
	dmp = pads.call()
	ok("…a halfling without Evasion: half on a success, and a 1 is rolled again",
		dmp.size() == 1 and note_of.call(dmp[0]) == "The number on their d20. DC 15: half damage on a success. Lucky: a 1 is rolled again, so type the new roll.", dmp.map(func(pd): return note_of.call(pd)))
	for pd in dmp:
		pd._finish({"cancel": true})
	hcs = root.get_node_or_null("HitCards")
	if hcs != null:
		hcs.free()
	await _frames()
	# The DM's monster card (ui/dm_card.gd _asked_rows): the same pad.
	var MvStub := GDScript.new()
	MvStub.source_code = "extends Control\nvar t := {}\nvar chips := []\nfunc _chip(l, fn) -> Control:\n\tchips.append(fn)\n\treturn Control.new()\nfunc _show_token_bar() -> void:\n\tpass\n"
	MvStub.reload()
	var mv = MvStub.new()
	mv.t = th
	root.add_child(mv)
	await _frames()
	var rows: Control = load("res://ui/dm_card.gd")._asked_rows(mv, {"id": "m1", "name": "Hell Hound"}, {"send": {"dc_ab": "DEX", "dc_n": 12, "type": "fire", "attack": "Fire Breath", "dmg": 21},
		"asked": [{"id": "s22d3", "dev": "dev-ro", "to": "Wren", "ab": "dex"}]}, rnet)
	mv.chips[0].call()
	await _frames()
	dmp = pads.call()
	ok("the DM's monster card's Type the number: Evasion's words for the rogue", dmp.size() == 1 and note_of.call(dmp[0]).ends_with("no damage on a success, half on a fail (Evasion)."),
		dmp.map(func(pd): return note_of.call(pd)))
	for pd in dmp:
		pd._finish({"cancel": true})
	rows.free()
	mv.queue_free()
	rnet.sheets.erase("dev-ro")
	rnet.role = ""
	rnet._dm = ""
	rnet.ch = {}
	await _frames()
	# 5. Tool checks: the ability check's bonuses where the rules give them.
	var luckstone := {"id": "sl1", "name": "Stone of Good Luck", "own": true, "equipped": true, "requiresAttunement": true, "attuned": true}
	var thief := _pc("2014", "Rogue", 4, {"modifiers": [{"type": "proficiency", "subType": "thieves-tools"}], "items": [luckstone.duplicate(true)]})
	thief.abilities.dex.base = 16
	var pick: Dictionary = Checks.player_bonus(thief, Checks.of("pick_lock"))
	ok("2014 rogue 4, DEX +3, thieves' tools and a Stone of Good Luck: Pick the lock +6 (3 + 2 + 1)", int(pick.bonus) == 6 and str(pick.label) == "Thieves' Tools", pick)
	var bard := _pc("2014", "Bard", 2, {"modifiers": [{"type": "half-proficiency", "subType": "ability-checks", "from": "Jack of All Trades"}]})
	ok("…a check with no skill (a Strength check): the sheet's own, 2014 Jack of All Trades' +1 (+4)", int(Checks.player_bonus(bard, {"ability": "str", "roll": true}).bonus) == 4,
		Checks.player_bonus(bard, {"ability": "str", "roll": true}))
	var tooled_bard := _pc("2014", "Bard", 2, {"modifiers": [{"type": "half-proficiency", "subType": "ability-checks", "from": "Jack of All Trades"}, {"type": "proficiency", "subType": "thieves-tools"}]})
	ok("…with thieves' tools' proficiency, no Jack of All Trades on top (DEX +1, +2: +3)", int(Checks.player_bonus(tooled_bard, Checks.of("pick_lock")).bonus) == 3,
		Checks.player_bonus(tooled_bard, Checks.of("pick_lock")))
	# 2014 Remarkable Athlete (Champion 7): "half your proficiency bonus (round up) to any Strength, Dexterity,
	# or Constitution check you make that doesn't already use your proficiency bonus".
	var champ := _pc("2014", "Fighter", 7, {"features": [{"name": "Remarkable Athlete", "kind": "class"}], "modifiers": [{"type": "proficiency", "subType": "perception"}]})
	var cc: Dictionary = Rules.compute(champ)
	var sk_of := func(c0: Dictionary, id: String) -> int:
		return int(c0.skills.filter(func(k): return k.id == id)[0].total)
	ok("2014 Champion 7 (prof +3, STR +3, DEX +1): STR check +5, Athletics +5, Acrobatics +3, initiative +3, a WIS check +0",
		int(cc.checks.str.total) == 5 and sk_of.call(cc, "athletics") == 5 and sk_of.call(cc, "acrobatics") == 3 and int(cc.initiative.total) == 3 and int(cc.checks.wis.total) == 0,
		[cc.checks.str.total, sk_of.call(cc, "athletics"), sk_of.call(cc, "acrobatics"), cc.initiative.total, cc.checks.wis.total])
	ok("…Perception (proficient, WIS): +3, as before", sk_of.call(cc, "perception") == 3)
	ok("…Force it open (Athletics): +5", int(Checks.player_bonus(champ, Checks.of("force_door")).bonus) == 5)
	champ.modifiers.append({"type": "half-proficiency", "subType": "ability-checks", "from": "Jack of All Trades"})
	var cj: Dictionary = Rules.compute(champ)
	ok("…with Jack of All Trades too: no stacking, the higher (STR +5, a WIS check +1)", int(cj.checks.str.total) == 5 and int(cj.checks.wis.total) == 1, [cj.checks.str, cj.checks.wis])
	ok("a 2014 fighter 7 without it: STR check +3", int(Rules.compute(_pc("2014", "Fighter", 7)).checks.str.total) == 3)
	# 2024 Remarkable Athlete (Champion 3): "Advantage on Initiative rolls and Strength (Athletics) checks".
	var ch24 := _pc("2024", "Fighter", 3, {"features": [{"name": "Remarkable Athlete", "kind": "class"}]})
	var c24: Dictionary = Rules.compute(ch24)
	ok("2024 Champion 3 (the feature only): advantage on initiative and Athletics, no half proficiency",
		c24.initiative.advFrom.has("Remarkable Athlete") and c24.skills.filter(func(k): return k.id == "athletics")[0].advFrom.has("Remarkable Athlete") and int(c24.checks.str.total) == 3,
		[c24.initiative, c24.checks.str])
	var made: Dictionary = load("res://core/maker.gd").make({"year": "2024", "class": "Fighter", "level": 3, "subclass": "Champion"})
	ok("…a made one (its modifiers and the feature): Remarkable Athlete once", Rules.compute(made).initiative.advFrom.count("Remarkable Athlete") == 1, Rules.compute(made).initiative)
	ok("…forcing a door (Athletics) is rolled with advantage", str(Checks.roll_player(ch24, Checks.of("force_door"), 15).mode) == "adv", Checks.roll_player(ch24, Checks.of("force_door"), 15))
	await _frames()

# The sheet's ability card (ui/sheet.gd _abilities) for "STR"…: the panel a tap rolls the check on.
func _ability_card(sh: Node, short: String) -> Control:
	for l in sh.find_children("*", "Label", true, false):
		if str(l.text) != short or l.get_parent() == null:
			continue
		var col: Node = l.get_parent()
		if not col.get_children().any(func(c): return c is Control and _labels(c).any(func(x): return str(x.text).begins_with("save ")) or (c is Label and str(c.text).begins_with("save "))):
			continue
		var c: Node = col
		while c != null and not (c is Control and not (c as Control).gui_input.get_connections().is_empty()):
			c = c.get_parent()
		return c
	return null

func _tap_ctl(c: Control) -> void:
	if c == null:
		return
	for down in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = down
		c.gui_input.emit(ev)

# Taps the control under the label with this text, inside n (K.on_tap listens on gui_input).
# The Attacks card's to-hit button on the row named name (ui/sheet.gd _attacks_card).
func _card_hit(sh: Node, name: String) -> Control:
	for l in sh.find_children("*", "Label", true, false):
		if str(l.text) != name or not l.is_visible_in_tree():
			continue
		var row: Node = l
		while row != null and not (row is HBoxContainer and row.get_child_count() == 3):
			row = row.get_parent()
		if row == null:
			continue
		for c in [row.get_child(1)] + row.get_child(1).find_children("*", "PanelContainer", true, false):
			if c is Control and not (c as Control).gui_input.get_connections().is_empty():
				return c
	return null

func _tap_text(n: Node, text: String, last := false) -> void:  # last: the topmost one of that name
	var all := n.find_children("*", "Label", true, false)
	if last:
		all.reverse()
	for l in all:
		if str(l.text) == text:
			var c: Node = l
			while c != null and not (c is Control and not (c as Control).gui_input.get_connections().is_empty()):
				c = c.get_parent()
			if c != null:
				for down in [true, false]:
					var ev := InputEventMouseButton.new()
					ev.button_index = MOUSE_BUTTON_LEFT
					ev.pressed = down
					c.gui_input.emit(ev)
			return

func _walk(ch: Dictionary) -> int:
	for s in Rules.compute(ch).speeds:
		if str(s.type) == "walk":
			return int(s.value)
	return 0

# 2014's Brutal Critical (Barbarian 9/13/17: one, two, three more weapon dice on a critical hit with a
# melee attack) and a half-orc's Savage Attacks (one more, a melee weapon attack), SRD 5.1. 2024 has
# neither. MUST_KNOW's "Not there yet", 2026-12-22.
func _review_22e() -> void:
	var axe := {"id": "ga1", "name": "Greataxe", "equipped": true, "quantity": 1, "weapon": {"category": "martial", "attack": "melee", "damage": "1d12", "damageType": "slashing",
		"properties": ["Heavy", "Two-Handed"], "baseType": "Greataxe"}}
	var bow := {"id": "lb1", "name": "Longbow", "equipped": true, "quantity": 1, "weapon": {"category": "martial", "attack": "ranged", "damage": "1d8", "damageType": "piercing",
		"properties": ["Ammunition", "Heavy", "Two-Handed"], "baseType": "Longbow", "range": 150, "longRange": 600}}
	var attack_of := func(c0: Dictionary, n: String) -> Dictionary:
		return Rules.compute(c0).attacks.filter(func(a): return str(a.name) == n)[0]
	for w in [[8, 0], [9, 1], [13, 2], [17, 3]]:
		var b := _pc("2014", "Barbarian", w[0], {"items": [axe.duplicate(true)]})
		ok("2014 barbarian %d: %d more dice on a melee critical hit" % [w[0], w[1]], int(Play.crit_more(b, attack_of.call(b, "Greataxe"), true).n) == w[1], Play.crit_more(b, attack_of.call(b, "Greataxe"), true))
	var b17 := _pc("2014", "Barbarian", 17, {"items": [axe.duplicate(true), bow.duplicate(true)]})
	ok("…none with a longbow, none thrown at range (melee false)", int(Play.crit_more(b17, attack_of.call(b17, "Longbow"), true).n) == 0
		and int(Play.crit_more(b17, attack_of.call(b17, "Greataxe"), false).n) == 0)
	ok("…none on a spell attack", int(Play.crit_more(b17, {"kind": "spell", "name": "Fire Bolt"}, true).n) == 0)
	var b24 := _pc("2024", "Barbarian", 17, {"items": [axe.duplicate(true)]})
	ok("2024 barbarian 17: none (Brutal Strike is another thing)", int(Play.crit_more(b24, attack_of.call(b24, "Greataxe"), true).n) == 0)
	var orc := _pc("2014", "Fighter", 5, {"items": [axe.duplicate(true)], "features": [{"name": "Savage Attacks", "kind": "species"}]})
	ok("a 2014 half-orc fighter: one more die (Savage Attacks)", Play.crit_more(orc, attack_of.call(orc, "Greataxe"), true) == {"n": 1, "why": "Savage Attacks"}, Play.crit_more(orc, attack_of.call(orc, "Greataxe"), true))
	var both := _pc("2014", "Barbarian", 9, {"items": [axe.duplicate(true)], "features": [{"name": "Savage Attacks", "kind": "species"}]})
	ok("a half-orc barbarian 9: two, both named", Play.crit_more(both, attack_of.call(both, "Greataxe"), true) == {"n": 2, "why": "Brutal Critical and Savage Attacks"}, Play.crit_more(both, attack_of.call(both, "Greataxe"), true))
	var named := _pc("2014", "Fighter", 5, {"items": [axe.duplicate(true)], "features": [{"name": "Brutal Critical (2 dice)"}]})
	ok("a sheet with only the feature's name, \"(2 dice)\": two", int(Play.crit_more(named, attack_of.call(named, "Greataxe"), true).n) == 2)
	# The sheet's damage roll: a critical hit's dice twice, and Brutal Critical's one more.
	var bsh = load("res://ui/sheet.gd").new().setup(both)
	var ga: Dictionary = attack_of.call(both, "Greataxe")
	var dc: Array = await bsh._damage_roll(ga, true)
	ok("the sheet: a half-orc barbarian 9's Greataxe critical rolls 4d12, and says why", str(dc[0]).begins_with("4d12 (") and str(dc[0]).contains("(+2d12 Brutal Critical and Savage Attacks)"), dc)
	var dn: Array = await bsh._damage_roll(ga, false)
	ok("…not a critical hit: 1d12", str(dn[0]).begins_with("1d12 (") and not str(dn[0]).contains("Brutal"), dn)
	bsh.free()

# 2024's Patient Defense and Step of the Wind, free or with a Focus Point, and Heightened Focus's temporary
# hit points (SRD 5.2, Monk's Focus; the user's pick A, 2026-12-22: two buttons on each row).
func _monk_focus() -> void:
	var Bonus = load("res://core/bonus.gd")
	var net = load("res://core/table_net.gd").get_net(self)
	var Fight = load("res://core/fight.gd")
	var monk := func(year: String, lv: int, used := 0) -> Dictionary:
		return _pc(year, "Monk", lv, {"features": [{"name": "Monk's Focus"}] if year == "2024" else [{"name": "Patient Defense"}, {"name": "Step of the Wind"}],
			"resources": [{"name": "Monk's Focus" if year == "2024" else "Ki Points", "max": lv, "used": used, "reset": "short"}]})
	var row := func(ui, n: String) -> Dictionary:
		return ui._bonus_opts().filter(func(x): return str(x.name) == n)[0]
	var start := func(c: Dictionary):
		net.ch = c
		net.save_cb = func(): pass
		var f: Dictionary = Fight.start([{"id": "a", "name": "Wren", "owner": net.device_id()}, {"id": "b", "name": "Goblin", "art": "goblin"}], net.device_id())
		Fight.set_init(f, "a", 18, 14)
		Fight.set_init(f, "b", 1, 1)
		Fight.next(f)
		net.fight = f
		net.turn = {}
		var ui = load("res://ui/turn_ui.gd").new()
		root.add_child(ui)
		ui.set_character(c, "obsidian")
		ui.net = net
		return ui
	var pts := func(c: Dictionary) -> int: return int(c.resources[0].used)
	var tmp := func(c: Dictionary) -> int: return int(U.num(c.state.get("tempHp")))
	var m: Dictionary = monk.call("2024", 5)
	var ui = start.call(m)
	var pd: Dictionary = row.call(ui, "Patient Defense")
	var sw: Dictionary = row.call(ui, "Step of the Wind")
	ok("2024 monk: Patient Defense and Step of the Wind, a free button and a paid one each", pd.btns == ["Disengage", "Disengage + Dodge"] and pd.paid == ["Disengage + Dodge"]
		and sw.btns == ["Dash", "Dash + Disengage"] and sw.paid == ["Dash + Disengage"], [pd, sw])
	ok("…level 5: no temporary HP yet", not pd.has("temp"), pd)
	await ui._bonus_do(pd, "Disengage")
	ok("free Patient Defense: no point, Disengaged, not Dodging", pts.call(m) == 0 and Bonus.did(net.my_turn().did, "Disengage") and not net.dodging() and net.my_turn().bonus, [m.resources, net.my_turn()])
	net.turn = {}
	await ui._bonus_do(pd, "Disengage + Dodge")
	ok("with a point: one spent, Disengaged and Dodging, no temporary HP at level 5", pts.call(m) == 1 and Bonus.did(net.my_turn().did, "Disengage") and net.dodging() and tmp.call(m) == 0, [m.resources, net.my_turn()])
	ui._bonus_undo()
	ok("Not used after all: the point back", pts.call(m) == 0, m.resources)
	net.turn = {}
	await ui._bonus_do(sw, "Dash")
	ok("free Step of the Wind: no point, a Dash, no Disengage", pts.call(m) == 0 and int(net.my_turn().dash) == 1 and not Bonus.did(net.my_turn().did, "Disengage"), net.my_turn())
	net.turn = {}
	await ui._bonus_do(sw, "Dash + Disengage")
	ok("with a point: one spent, a Dash and a Disengage", pts.call(m) == 1 and int(net.my_turn().dash) == 1 and Bonus.did(net.my_turn().did, "Disengage"), net.my_turn())
	ui._bonus_undo()
	ok("…not used after all: the point and the Dash back", pts.call(m) == 0 and int(net.my_turn().dash) == 0, net.my_turn())
	# Out of points: the free ones still work, the paid ones say so and mark nothing.
	m.resources[0].used = 5
	net.turn = {}
	pd = row.call(ui, "Patient Defense")
	await ui._bonus_do(pd, "Disengage + Dodge")
	ok("no points left: the paid one does nothing", not net.my_turn().bonus and not net.dodging() and pts.call(m) == 5, net.my_turn())
	await ui._bonus_do(pd, "Disengage")
	ok("…the free one works", net.my_turn().bonus and Bonus.did(net.my_turn().did, "Disengage") and pts.call(m) == 5, net.my_turn())
	var shown: Control = ui._bonus_row(pd)
	ok("…and the row draws both buttons, one dot", _labels(shown).filter(func(l): return l.text in ["Disengage", "Disengage + Dodge"]).size() == 2
		and shown.find_children("PaidDot", "", true, false).size() == 1)
	shown.free()
	ui.queue_free()
	# Heightened Focus (level 10): two Martial Arts dice (d8) of temporary HP with the paid one only.
	var m10: Dictionary = monk.call("2024", 10)
	m10.state["tempHp"] = 1
	ui = start.call(m10)
	pd = row.call(ui, "Patient Defense")
	ok("level 10: 2d8", str(pd.get("temp", "")) == "2d8", pd)
	await ui._bonus_do(pd, "Disengage")
	ok("…none with the free one", tmp.call(m10) == 1)
	net.turn = {}
	await ui._bonus_do(pd, "Disengage + Dodge")
	ok("…2 to 16 temporary HP with the point", tmp.call(m10) >= 2 and tmp.call(m10) <= 16, m10.state)
	ui._bonus_undo()
	ok("…not used after all: the 1 it had", tmp.call(m10) == 1 and pts.call(m10) == 0, [m10.state, m10.resources])
	m10.state["tempHp"] = 30
	net.turn = {}
	await ui._bonus_do(pd, "Disengage + Dodge")
	ok("…30 already: they don't add up, 30 stays", tmp.call(m10) == 30, m10.state)
	ui.queue_free()
	# 2014: as it was, each button a ki point.
	var k: Dictionary = monk.call("2014", 10)
	ui = start.call(k)
	pd = row.call(ui, "Patient Defense")
	ok("2014 monk: Dodge for 1 ki, no free button", pd.btns == ["Dodge"] and not pd.has("paid") and not pd.has("temp"), pd)
	await ui._bonus_do(pd, "Dodge")
	ok("…a ki spent, Dodging", pts.call(k) == 1 and net.dodging(), [k.resources, net.my_turn()])
	ui.queue_free()
	net.fight = {}
	net.turn = {}
	await _frames()

# The downsides of 2026-12-22 (the user: "ok to your downside fixes"): the DM's pads ask again for a halfling's
# 1, and a healing salve of the player's own keeps its button.
func _downsides_22() -> void:
	var RP = load("res://ui/roll_pad.gd")
	var SI = load("res://core/srd_items.gd")
	var Bonus = load("res://core/bonus.gd")
	var pads := func() -> Array:
		return root.get_children().filter(func(c): return c.get_script() == RP and not c.is_queued_for_deletion())
	var typed := func(r: Dictionary):
		for pd in pads.call():
			pd._finish(r)
		await _frames()
	# The DM types a halfling's initiative total: DEX +1, so a total of 2 is a natural 1.
	var net = load("res://core/table_net.gd").get_net(self)
	var Fight = load("res://core/fight.gd")
	var hal := _pc("2014", "Rogue", 5, {"features": [{"name": "Lucky", "kind": "species"}]})
	var f: Dictionary = Fight.start([{"id": "a", "name": "Wren", "owner": "dev9"}, {"id": "b", "name": "Goblin", "art": "goblin"}], net.device_id())
	var dm0: String = net._dm
	net._dm = net.device_id()
	net.fight = f
	net.sheets["dev9"] = hal
	var ui = load("res://ui/turn_ui.gd").new()
	root.add_child(ui)
	ui.set_character(_pc("2014"), "obsidian")
	ui.net = net
	var total := func() -> int:
		var i = Fight.entry(net.fight, "a").get("init")
		return int(i) if i != null else -99
	ok("(the DM's device has the halfling's sheet)", net.is_dm() and Play.lucky(net.sheet_for("dev9")) == "Lucky")
	ui._type_init(Fight.entry(net.fight, "a"))
	await _frames()
	await typed.call({"n": 2, "total": 2})
	ok("the DM types a halfling's total of 2 (a 1 on the d20): the pad asks for the new roll", pads.call().size() == 1 and str(pads.call()[0].what) == "d20"
		and _labels(pads.call()[0]).any(func(l): return str(l.text).begins_with("Lucky: Wren rolls that 1 again")), pads.call().size())
	await typed.call({"n": 13, "total": 14})
	ok("…13 typed: initiative 14", total.call() == 14, net.fight)
	ui._type_init(Fight.entry(net.fight, "a"))
	await _frames()
	await typed.call({"n": 2, "total": 2})
	await typed.call({"cancel": true})
	ok("…closed (they'd rolled it again already): the 2 stays", total.call() == 2 and pads.call().is_empty(), net.fight)
	ui._type_init(Fight.entry(net.fight, "a"))
	await _frames()
	await typed.call({"n": 9, "total": 9})
	ok("…a total of 9: nothing more asked", total.call() == 9 and pads.call().is_empty(), net.fight)
	net.sheets["dev9"] = _pc("2014", "Rogue", 5)
	ui._type_init(Fight.entry(net.fight, "a"))
	await _frames()
	await typed.call({"n": 2, "total": 2})
	ok("…not a halfling: a 2 is a 2", total.call() == 2 and pads.call().is_empty(), net.fight)
	net.sheets.erase("dev9")
	ui.queue_free()
	net.fight = {}
	net._dm = dm0
	# A save said out loud: the card's pad.
	var got := [{}]
	var go := func(luck: String):
		got[0] = await RP.lucky_again(self, load("res://ui/themes.gd").get_theme("obsidian"), "Wren's DEX save", 3, {"n": 1, "total": 4}, luck, "", "Wren")
	go.call("Luck")
	await _frames()
	ok("a save's 1 typed by the DM: asked again, in Wren's name", pads.call().size() == 1 and _labels(pads.call()[0]).any(func(l): return str(l.text) == "What did Wren's d20 show?"), pads.call().size())
	await typed.call({"cancel": true})
	ok("…closed: the 1 stays", int(got[0].get("n", 0)) == 1, got[0])
	for w in [["ui/hit_card.gd", 1], ["ui/dm_card.gd", 2]]:
		ok("…%s's Type the number asks it" % w[0], FileAccess.get_file_as_string("res://" + str(w[0])).count("RollPad.lucky_again(") == int(w[1]))
	# A salve the free rules don't have.
	var salve := {"id": "sv1", "name": "Marsh Salve", "type": "Gear", "quantity": 2, "description": "Rub it on a wound: the creature regains 1d8 + 1 hit points."}
	ok("a homebrew salve heals 1d8+1, one at a time", str(SI.use_of(salve).get("roll", "")) == "1d8+1" and SI.is_consumable(salve), SI.use_of(salve))
	for w in [["a ring that heals every 10 minutes", {"name": "Moss Ring", "description": "You regain 1d6 hit points every 10 minutes."}],
			["one that heals each turn", {"name": "Moss Stone", "description": "At the start of each of your turns you regain 1d6 hit points."}],
			["one attuned to", {"name": "Moss Charm", "requiresAttunement": true, "description": "You regain 1d6 hit points."}],
			["the free rules' Ring of Regeneration", SI.find("Ring of Regeneration", "2014")]]:
		ok("…not " + str(w[0]), SI.use_of(w[1]).is_empty(), SI.use_of(w[1]))
	var c := _pc("2024", "Fighter", 5, {"items": [salve, {"id": "ph1", "name": "Potion of Healing", "type": "Potion", "quantity": 1}]})
	var rows := {}
	for e in Bonus.options(c, Rules.compute(c), "bonus"):
		rows[str(e.get("item", ""))] = e
	ok("in a fight: the salve's button is Use, and it takes the action", rows.has("sv1") and rows.sv1.btns == ["Use"] and rows.sv1.turn == "action", rows.get("sv1"))
	ok("…a potion is still Drink, a bonus action", rows.has("ph1") and rows.ph1.btns == ["Drink"] and rows.ph1.turn == "bonus", rows.get("ph1"))
	var ro: Dictionary = SI.find("Restorative Ointment", "2014")
	ro["id"] = "ro1"
	ro["quantity"] = 1
	c = _pc("2014", "Fighter", 5, {"items": [ro]})
	var re: Array = Bonus.options(c, Rules.compute(c), "bonus").filter(func(e): return str(e.get("item", "")) == "ro1")
	ok("Restorative Ointment: Use, \"As an action\" (SRD 5.1), whatever the table's potion rule", re.size() == 1 and re[0].btns == ["Use"] and re[0].turn == "action", re)
