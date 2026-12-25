# What the Paladin's, Ranger's and Rogue's features do in play (core/class_play.gd, core/play.gd, core/effects.gd
# aura_of, core/bonus.gd, core/maker.gd; SRD section 5, docs/srd/05-paladin-ranger-rogue.md).
# With tests/mastery_check.gd's table and helpers. Through tests/all.sh (paladin_ranger_rogue): its own settings. -- OUT_DIR
extends "res://tests/mastery_check.gd"

const ClassPlay := preload("res://core/class_play.gd")
const Effects := preload("res://core/effects.gd")
const Play := preload("res://core/play.gd")
const Bonus := preload("res://core/bonus.gd")
const Checks := preload("res://core/checks.gd")
const SrdSpells := preload("res://core/srd_spells.gd")
const AttackMode := preload("res://core/attack_mode.gd")
const TableNet := preload("res://core/table_net.gd")
const BuildPlan := preload("res://core/build_plan.gd")
const TurnUi := preload("res://ui/turn_ui.gd")
const U := preload("res://core/util.gd")
const ALL_OF_THEM := 57

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	out = args[0] if args.size() else "/tmp"
	_reliable()
	_elusive()
	_mark()
	_auras()
	_made()
	_hunter()
	_rows()
	await _at_the_table()
	if ran != ALL_OF_THEM:
		print("FAIL %d checks ran, not %d: one crashed on the way (or ALL_OF_THEM is old)" % [ran, ALL_OF_THEM])
		failed += 1
	print("paladin_ranger_rogue: %d failed" % failed)
	quit(1 if failed else 0)

static func feats(names: Array) -> Array:
	return names.map(func(n): return {"name": n, "kind": "class"})

func _reliable() -> void:
	var c := hero("Rogue", 11, [], "2014", {"features": feats(["Reliable Talent"])})
	var low := func(ch: Dictionary, more: Dictionary, kind := "check") -> int:
		var least := 99
		for i in 200:
			least = mini(least, int(Play.roll_d20(ch, kind, "dex", "", more).d))
		return least
	ok("Reliable Talent: a check with proficiency is never under 10", low.call(c, {"prof": true}) == 10)
	ok("…without proficiency it is", low.call(c, {}) < 10)
	ok("…a save is", low.call(c, {"prof": true}, "save") < 10)
	ok("…another rogue's is", low.call(hero("Rogue", 10, [], "2014"), {"prof": true}) < 10)
	var r := {"d": 4, "line": ""}
	Play.reliable(c, r)
	ok("…and it says so", r.d == 10 and r.line == "Reliable Talent: the 4 counts as 10", r)
	c.modifiers.append({"type": "proficiency", "subType": "stealth"})
	var by := func(sk: String, d: int) -> int: return int(Checks.roll_player(c, {"ability": "dex", "skill": sk}, 15, d).d)
	ok("a check the DM asks for, with real dice: Stealth's 3 is 10, Acrobatics' stays", by.call("stealth", 3) == 10 and by.call("acrobatics", 3) == 3 and by.call("stealth", 15) == 15, [by.call("stealth", 3), by.call("acrobatics", 3)])

func _elusive() -> void:
	var c := hero("Rogue", 18, [], "2024", {"features": feats(["Elusive"])})
	var at := func(ch: Dictionary, conds: Array, gap := 1) -> Dictionary:
		var r: Dictionary = AttackMode.mode(["Invisible"], conds, gap, false, "Eri")
		ClassPlay.elusive(ch, r, "Eri")
		return r
	var r: Dictionary = at.call(c, [])
	ok("Elusive: an invisible attacker has no advantage, and it's said why", r.mode == 0 and r.adv == [] and str(r.elusive).contains("it's invisible"), r)
	ok("…a disadvantage beside it counts now", at.call(c, ["Dodging"]).mode == -1)
	ok("…anyone else: advantage", at.call(hero("Rogue", 17, [], "2024"), []).mode == 1)
	Play.set_condition(c, "Stunned", true)
	ok("…not while stunned", at.call(c, ["Stunned"]).mode == 1)

func _mark() -> void:
	var with := func(lv: int, y: String, f: Array) -> Dictionary:
		var c := hero("Ranger", lv, [], y, {"features": feats(f), "spells": [{"name": "Hunter's Mark", "level": 1, "concentration": true, "source": "Ranger"}, {"name": "Entangle", "level": 1, "concentration": true, "source": "Ranger"}]})
		Play.concentrate(c, "Hunter's Mark", "")
		SrdSpells.set_mark(c, "Hunter's Mark", "g1", "Goblin")
		return c
	var c: Dictionary = with.call(20, "2024", ["Relentless Hunter", "Precise Hunter"])
	Play.conc_due_set(c, [12])
	ok("Relentless Hunter: damage asks for no save on Hunter's Mark", Play.conc_due(c) == [] and Play.conc_proof(c) == "Relentless Hunter")
	ok("Precise Hunter: advantage on the marked one only", ClassPlay.precise(c, "g1") and not ClassPlay.precise(c, "g2") and not ClassPlay.precise(c, ""))
	ok("Foe Slayer: 2024's mark is a d10 at 20", SrdSpells.rider_of(c, "Hunter's Mark").dice == "1d10", SrdSpells.rider_of(c, "Hunter's Mark"))
	Play.concentrate(c, "Entangle", "")
	Play.conc_due_set(c, [12])
	ok("…another spell's save is asked, and has no mark", Play.conc_due(c) == [12] and not ClassPlay.precise(c, "g1"))
	var d: Dictionary = with.call(12, "2024", [])
	Play.conc_due_set(d, [12])
	ok("a ranger of 12: the save, no advantage, a d6", Play.conc_due(d) == [12] and not ClassPlay.precise(d, "g1") and SrdSpells.rider_of(d, "Hunter's Mark").dice == "1d6")
	ok("2014 at 20: still a d6", SrdSpells.rider_of(with.call(20, "2014", ["Foe Slayer"]), "Hunter's Mark").get("dice", "") in ["1d6", ""])

func _auras() -> void:
	var p := hero("Paladin", 10, [], "2024", {"features": feats(["Aura of Protection", "Aura of Courage", "Aura of Devotion"])})
	ok("the paladin's aura says what it keeps off", Effects.aura_of(p) == [1, 10, ["Frightened", "Charmed"]], Effects.aura_of(p))
	ok("…a level 6 one's nothing", Effects.aura_of(hero("Paladin", 6, [], "2024", {"features": feats(["Aura of Protection"])})) == [1, 10])
	var tk := {"id": "p", "name": "Arthas", "c": 5, "r": 6}
	TableNet._set_aura(tk, [3, 10, ["Frightened", "Prone", 7]])
	ok("on the token: only those two conditions", tk.aura == [3, 10, ["Frightened"]], tk)
	var me := {"id": "eri", "name": "Eri", "c": 5, "r": 5}
	var got: Dictionary = TableNet.aura_from([me, tk], me, 5)
	ok("an ally beside them has both", got == {"n": 3, "by": "Arthas", "no": ["Frightened"], "no_by": "Arthas"}, got)
	ok("…20 ft away nothing", TableNet.aura_from([me, tk.merged({"r": 9}, true)], me, 5) == {})
	ok("…a paladin with a better bonus still isn't frightened", TableNet.aura_from([me, tk], me, 5, 4) == {"no": ["Frightened"], "no_by": "Arthas"}, TableNet.aura_from([me, tk], me, 5, 4))
	var c := hero()
	Play.set_condition(c, "Frightened", true)
	ok("frightened: disadvantage", "Frightened" in Play.d20_effects(c, "attack", "str").dis)
	c.state["aura"] = got
	ok("…not in the aura, and it stays on the sheet", Play.d20_effects(c, "attack", "str").dis == [] and Play.has_condition(c, "Frightened"), Play.d20_effects(c, "attack", "str"))
	ok("…nor does a new one take hold there", Play.immune_to(c, "Frightened") == "Arthas's aura" and Play.immune_to(c, "Charmed") == "")
	c.state.erase("aura")
	ok("out of it again: disadvantage again", "Frightened" in Play.d20_effects(c, "attack", "str").dis)

func _up_to(y: String, cn: String, sub: String, to: int, picks := {}) -> Dictionary:
	var c: Dictionary = Maker.make({"year": y, "class": cn})
	for i in to - 1:
		Maker.level(c, {"class": cn, "sub": sub, "picks": picks.get(i + 2, {})})
	return c

func _made() -> void:
	var res := func(c: Dictionary, n: String) -> Dictionary:
		for r in c.resources:
			if r.name == n:
				return r
		return {}
	var p14 := _up_to("2014", "Paladin", "Devotion", 14)
	var p24 := _up_to("2024", "Paladin", "Oath of Devotion", 10)
	ok("a made paladin can't be frightened from 10, nor charmed from 7", [p14, p24].all(func(c): return Play.immune_to(c, "Frightened") == "Aura of Courage" and Play.immune_to(c, "Charmed") == "Aura of Devotion"), [Play.immune_to(p14, "Charmed"), Play.immune_to(p24, "Frightened")])
	ok("Divine Health is 2014's", "Disease" in Rules.compute(p14).defenses.immunities and not "Disease" in Rules.compute(p24).defenses.immunities, Rules.compute(p14).defenses)
	ok("2014's Cleansing Touch: CHA times a long rest", str(res.call(p14, "Cleansing Touch").get("reset", "")) == "long" and Play.trackers(p14).any(func(t): return t.name == "Cleansing Touch" and int(t.max) == maxi(1, int(Rules.compute(p14).abilities.cha.mod))), res.call(p14, "Cleansing Touch"))
	var r24 := _up_to("2024", "Ranger", "Hunter", 18)
	ok("2024's Feral Senses: blindsight 30 ft", str(Rules.compute(r24).senses).to_lower().contains("blindsight") and str(Rules.compute(r24).senses).contains("30"), Rules.compute(r24).senses)
	ok("…Tireless and Nature's Veil have counters, 2014's ranger hasn't", not res.call(r24, "Tireless").is_empty() and not res.call(r24, "Nature's Veil").is_empty() and res.call(_up_to("2014", "Ranger", "Hunter", 14), "Tireless").is_empty())
	var t24 := _up_to("2024", "Rogue", "Thief", 13)
	var t14 := _up_to("2014", "Rogue", "Thief", 13)
	var climb := func(c: Dictionary) -> int: return int(Fight.turn_kit(c, Rules.compute(c)).climb)
	ok("2024's Thief climbs at their speed; 2014's has no climb speed", climb.call(t24) == 30 and climb.call(t14) == 0, [climb.call(t24), climb.call(t14)])
	ok("…and attunes to four", Play.attune_max(t24) == 4 and Play.attune_max(t14) == 3 and Play.attune_max(hero()) == 3)
	ok("Stroke of Luck at 20, once a short rest", str(res.call(_up_to("2024", "Rogue", "Thief", 20), "Stroke of Luck").get("reset", "")) == "short" and res.call(t24, "Stroke of Luck").is_empty())
	# One made before this comes along when it's opened; once.
	var old := p14.duplicate(true)
	old.modifiers = old.modifiers.filter(func(m): return not (str(m.get("from", "")) in ["Aura of Courage", "Divine Health"]))
	ok("an older paladin catches up, once", Maker.catch_up(old) == 2 and Play.immune_to(old, "Frightened") == "Aura of Courage" and Maker.catch_up(old) == 0)
	var tired := hero("Ranger", 10, [], "2024", {"features": feats(["Tireless"])})
	Play.set_exhaustion(tired, 2)
	Play.short_rest(tired)
	ok("Tireless: a short rest takes one level of Exhaustion", Play.exhaustion(tired) == 1)
	var other := hero("Ranger", 9, [], "2024")
	Play.set_exhaustion(other, 2)
	Play.short_rest(other)
	ok("…nobody else's", Play.exhaustion(other) == 2)

func _hunter() -> void:
	var asked := func(y: String, to: int) -> Array:
		for a in Maker.asks(_up_to(y, "Ranger", "Hunter", to - 1), 0, to, "Hunter"):
			if a.key == "hunter":
				return a.from.map(func(e): return e.name)
		return []
	ok("2014's Hunter is asked at 3, 7, 11 and 15", [3, 7, 11, 15].map(func(l): return asked.call("2014", l).size()) == [3, 3, 2, 3] and asked.call("2014", 8) == [])
	ok("2024's at 3 and 7", [3, 7, 11, 15].map(func(l): return asked.call("2024", l).size()) == [2, 2, 0, 0], [3, 7, 11, 15].map(func(l): return asked.call("2024", l)))
	var c := _up_to("2014", "Ranger", "Hunter", 15, {3: {"hunter": ["Horde Breaker"]}, 7: {"hunter": ["Steel Will"]}})
	ok("Horde Breaker picked: one more attack in the turn's kit", Fight.turn_kit(c, Rules.compute(c)).horde)
	ok("Steel Will: advantage against being frightened", c.modifiers.any(func(m): return m.type == "advantage" and str(m.get("restriction", "")) == "against being frightened"))
	ok("the app's own at 15 is Evasion, and it works", Play.evasion(c, "dex", true) == "Evasion")
	ok("the app's own at 3: Colossus Slayer", ClassPlay.colossus(_up_to("2024", "Ranger", "Hunter", 3), {"kind": "weapon"}) == {"dice": "1d8"} and ClassPlay.colossus(c, {"kind": "weapon"}) == {})
	ok("a build's own words find it", BuildPlan._pick("2014", "Ranger", "hunter", "colossus slayer") == "Colossus Slayer")
	ok("an unarmed strike: 2014's yes, 2024's no", not ClassPlay.colossus(hero("Ranger", 3, [], "2014", {"features": feats(["Colossus Slayer"])}), {"kind": "unarmed"}).is_empty() and ClassPlay.colossus(hero("Ranger", 3, [], "2024", {"features": feats(["Colossus Slayer"])}), {"kind": "unarmed"}).is_empty())

func _rows() -> void:
	var row := func(c: Dictionary, n: String) -> Dictionary:
		for e in Bonus.options(c, Rules.compute(c)):
			if e.name == n:
				return e
		return {}
	var aim: Dictionary = row.call(hero("Rogue", 3, [], "2024", {"features": feats(["Steady Aim"])}), "Steady Aim")
	ok("Steady Aim's row", aim.get("kind", "") == "aim" and aim.btns == ["Aim"], aim)
	ok("Vanish: Hide", row.call(hero("Ranger", 14, [], "2014", {"features": feats(["Vanish"])}), "Vanish").get("btns") == ["Hide"])
	var t: Dictionary = row.call(hero("Ranger", 10, [], "2024", {"features": feats(["Tireless"]), "resources": [{"name": "Tireless", "max": 2, "used": 0, "reset": "long"}], "abilities": {"str": {"base": 10}, "dex": {"base": 14}, "con": {"base": 12}, "wis": {"base": 16}}}), "Tireless")
	ok("Tireless: 1d8 + WIS temporary HP, the Action", t.get("temp", "") == "1d8+3" and t.turn == "action" and int(t.uses.left) == 2, t)
	ok("Steady Aim only before moving, once", ClassPlay.aim_no({"moved": 0}) == "" and ClassPlay.aim_no({"moved": 10}).contains("10 ft") and ClassPlay.aim_no({"moved": 0, "aim": "used"}) != "")
	ok("…then no moving this turn", TurnUi.move_left({"moved": 0, "aim": "on"}, {"walk": 30}) == [0, 0] and TurnUi.move_left({"moved": 0, "aim": "used"}, {"walk": 30}) == [0, 0] and TurnUi.move_left({"moved": 0}, {"walk": 30}) == [30, 30])

func _at_the_table() -> void:
	var net = load("res://core/table_net.gd").get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	var c := hero("Ranger", 17, [], "2024", {"features": feats(["Colossus Slayer", "Steady Aim"])})
	table_of(net, c)
	net.lock_off = true
	var sh = load("res://ui/sheet.gd").new().setup(c)
	root.add_child(sh)
	await _frames()
	var sword := {"name": "Longsword", "kind": "weapon", "toHit": 5, "damage": "1d8+3 Slashing"}
	var fresh: Dictionary = await sh._rider_roll(sword, false, "")
	ok("Colossus Slayer on a creature nobody has hurt: rolled, with its if, not sent", int(fresh.add) == 0 and int(fresh.maybe) > 0 and str(fresh.lines).contains("if it was hurt before this hit"), fresh)
	net._log_merge({"id": "h0", "k": "hit", "from": "Dagger (Tam)", "to": "Goblin", "to_id": "g1", "by_dev": "x", "taken": 0, "miss": true})
	fresh = await sh._rider_roll(sword, false, "")
	ok("…a miss on it doesn't count", int(fresh.add) == 0, fresh)
	net._log_merge({"id": "h1", "k": "hit", "from": "Dagger (Tam)", "to": "Goblin", "to_id": "g1", "by_dev": "x", "taken": 3})
	var hurt: Dictionary = await sh._rider_roll(sword, false, "")
	ok("…hurt by an ally: 1d8 of the sword's type goes with the hit", int(hurt.add) >= 1 and int(hurt.add) <= 8 and hurt.parts == [] and str(hurt.lines).contains("Colossus Slayer: 1d8"), hurt)
	net._log_merge({"id": "h2", "k": "hit", "from": "Longsword (Eri)", "to": "Goblin", "to_id": "g1", "by_dev": net.device_id(), "miss": false, "taken": 9, "dmg": 9})
	var again: Dictionary = await sh._rider_roll(sword, false, "")
	ok("…once a turn", not str(again.lines).contains("Colossus"), again)
	net.fight.round = 7
	var crit: Dictionary = await sh._rider_roll(sword, true, "")
	ok("…the next turn again, doubled on a critical hit", str(crit.lines).contains("Colossus Slayer: 2d8"), crit)
	# Steady Aim, armed on the turn: one attack with advantage.
	net.my_turn()["aim"] = "on"
	var first: Array = await sh._hit_roll(5, "Longsword", sword)
	ok("Steady Aim: advantage on the next attack", str(first[4]) == "adv" and str(first[3]).contains("Steady Aim") and str(net.turn.aim) == "used", first)
	var second: Array = await sh._hit_roll(5, "Longsword", sword)
	ok("…not on the one after", str(second[4]) == "", second)
	net.lock_off = false
	net.fight = {}
	net.role = ""
	net.combat_log = []
	sh.queue_free()
	await _frames()
