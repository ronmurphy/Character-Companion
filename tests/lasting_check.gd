# What a failed save leaves behind, counted (core/lasting.gd: the Slow spell, a copper dragon's and a stone golem's
# slowness, a gold dragon's Weakening Breath, Ray of Enfeeblement), both years: read from the words, on a creature on the
# DM's device, on a player's own phone, and off again as it ends. And who's asked for a save as their turn starts near a
# ghast, a pit fiend, a medusa (core/turn_due.gd _asks); a Web or a Sleet Storm cast where nobody stood (core/table_net.gd
# _zones_back), and what the sleet does to a concentration.
# With tests/turn_start_check.gd's table and helpers. Through tests/all.sh (lasting): its own settings. -- OUT_DIR
extends "res://tests/turn_start_check.gd"

const Lasting := preload("res://core/lasting.gd")
const SaveEdge := preload("res://core/save_edge.gd")
const Checks := preload("res://core/checks.gd")
const Grapple := preload("res://core/grapple.gd")
const Reminders := preload("res://core/reminders.gd")
const DmCard := preload("res://ui/dm_card.gd")
const Power := preload("res://ui/dm_power.gd")
const InApp := preload("res://core/in_app.gd")
const Reactions := preload("res://core/reactions.gd")
const HitBack := preload("res://ui/hit_back.gd")
const WHOLE := 174

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	out = args[0] if args.size() else "/tmp"
	net = Net.get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.save_cb = func(): pass
	_read_words()
	await _on_a_creature("2014")
	await _on_a_creature("2024")
	await _spells("2014")
	await _spells("2024")
	await _golem()
	await _on_eri("2014")
	await _on_eri("2024")
	_near_words()
	await _stench("2014")
	await _stench("2024")
	await _gazes()
	await _this_turn()
	for y in ["2014", "2024"]:
		await _empty_area(y)
		await _area_mine(y)
	await _sleet_on_it()
	if ran != WHOLE:
		print("FAIL %d checks ran, not %d: one crashed on the way (or WHOLE is old)" % [ran, WHOLE])
		failed += 1
	print("lasting: %d failed" % failed)
	quit(1 if failed else 0)

static func breath(art: String, y: String, n: String) -> Dictionary:
	for a in st(art, y).actions:
		for x in (MS.modes(a) if MS.modes(a).size() else [a]):
			if str(x.name) == n:
				return x
	return {}

func _read_words() -> void:
	var r := MS.read(breath("adult-copper-dragon", "2014", "Slowing Breath"))
	ok("2014's Slowing Breath: Half speed for a minute, saved again", r.get("marks") == ["Half speed"] and r.get("left") == 10 and r.get("again") == true, r)
	r = MS.read(breath("adult-copper-dragon", "2024", "Slowing Breath"))
	ok("…2024's: till the end of its next turn, no save again", r.get("marks") == ["Half speed"] and r.get("left") == 1 and not r.has("again"), r)
	r = MS.read(breath("adult-gold-dragon", "2014", "Weakening Breath"))
	ok("2014's Weakening Breath: no die", r.get("marks") == ["Weakened"] and r.get("left") == 10 and r.get("again") == true, r)
	r = MS.read(breath("adult-gold-dragon", "2024", "Weakening Breath"))
	ok("…2024's: 1d6 off its damage, and not one who has it already", r.get("marks") == ["Weakened −1d6"] and r.get("left") == 10 and r.get("again") == true and r.get("fresh") == true, r)
	r = MS.read(act("stone-golem", "2014", "Slow"))
	ok("2014's stone golem", r.get("marks") == ["Half speed"] and r.get("left") == 10 and r.get("again") == true, r)
	r = MS.read(act("stone-golem", "2024", "Slow"))
	ok("…2024's casts the spell: WIS, DC 17, its concentration", [r.get("ab"), r.get("dc"), r.get("marks"), r.get("spell"), r.get("again")] == ["wis", 17, ["Slowed"], "Slow", true] and "Slow" in Monsters.conc_spells(st("stone-golem", "2024"), "2024"), r)
	var other := []
	for y in ["2014", "2024"]:
		for k in Monsters.all(y):
			for a in st(k, y).get("actions", []) if st(k, y).get("actions") is Array else []:
				if MS.read(a).has("marks") and not (str(k).contains("copper") or str(k).contains("gold") or str(k) == "stone-golem"):
					other.append(k)
	ok("nothing else is read so", other.is_empty(), other)
	var h := {"save_ab": "con", "dc": 18, "from_id": "d"}
	MS.failed_as(h, JSON.parse_string(JSON.stringify(MS.wire(MS.read(breath("adult-copper-dragon", "2014", "Slowing Breath"))).rider)), false, true)
	ok("a failure on the phone: the word, its rounds, its save again", h.cond_fail == "Half speed" and h.cond_left == 10 and h.cond_again == "CON save, DC 18", h)
	var og := st("ogre", "2014")
	var hits := func(m: Dictionary, n: String) -> bool: return Lasting.by_str(m, m.actions.filter(func(a): return str(a.name).begins_with(n))[0])
	ok("which attacks use Strength: an ogre's club, not a goblin's bow or scimitar, nor a mage's bolt", hits.call(og, "Greatclub") and not hits.call(st("goblin", "2014"), "Shortbow") and not hits.call(st("goblin", "2014"), "Scimitar"))

# ---------- on a creature: the DM's device ----------

func _put(id: String, n: String, on := true, more := {}) -> void:
	net.fight_op({"op": "cond", "id": id, "n": n, "on": on, "left": 10 if on else -1}.merged(more))

func _on_a_creature(y: String) -> void:
	await _foes([["o", "Ogre", "ogre", {"ed": y, "ac": 11, "target": "holt", "c": 11, "r": 10}], ["holt", "Holt", "", {"dev": "dev2", "owner": "dev2", "c": 12, "r": 10}]])
	net.sheets = {"dev2": hero("Fighter", 5, [], y)}
	var tk := _tok("o")
	var ogre: Dictionary = Monsters.of(tk)
	var s := {"target": "Holt", "target_dev": "dev2", "lines": [], "typing": -1}
	var club: Dictionary = ogre.actions.filter(func(a): return str(a.name).begins_with("Greatclub"))[0]
	var walk: int = mv.speed_squares(tk)
	_put("o", "Slowed")
	ok(y + ": slowed: half its speed", mv.speed_squares(tk) == walk / 2, [walk, mv.speed_squares(tk)])
	ok(y + ": …2 off its DEX saves, said so, and no other", SaveEdge.less(SaveEdge.at(net, tk, "dex")) == 2 and SaveEdge.less(SaveEdge.at(net, tk, "wis")) == 0 and SaveEdge.less_said(2, 0, 2) == " − 2 Slow" and SaveEdge.off_said(6, 0, 2) == "2 off for Slow, 4 off for Bane")
	var hit := _hit(net, {"to_id": "o", "attack": "Longsword", "dmg": 5, "type": "slashing", "roll": 9})
	ok(y + ": …2 off its AC: a 9 hits AC 11", hit.options[hit.pick].get("on", false) == true, hit.get("how"))
	ok(y + ": …no opportunity attack", Fight.no_opp(Fight.entry(net.fight, "o")))
	_to("o")
	var rs: Array = Reminders.of(net, Fight.entry(net.fight, "o"))
	ok(y + ": …its turn says: an action or a bonus action, one attack", rs.size() == 1 and str(rs[0].short).contains("an action or a bonus action, not both; one attack") and str(rs[0].long).contains("−2 to AC"), rs)
	ok(y + ": …its chip says what it does", ui._marks(Fight.entry(net.fight, "o")).any(func(m): return m.n == "Slowed" and m.key == "Slowed" and str(m.more).contains("Speed halved")))
	_put("o", "Slowed", false)
	ok(y + ": …off: all of it back", mv.speed_squares(tk) == walk and SaveEdge.less(SaveEdge.at(net, tk, "dex")) == 0 and not Fight.no_opp(Fight.entry(net.fight, "o")))
	hit = _hit(net, {"to_id": "o", "attack": "Longsword", "dmg": 5, "type": "slashing", "roll": 9})
	ok(y + ": …and a 9 misses", hit.options[hit.pick].get("on", false) == false, hit.get("how"))
	_pick(net, hit, false)
	# (A veteran's or a bandit captain's Parry is its reaction.)
	_tok("o").merge({"art": "bandit-captain"}, true)
	var par := func() -> bool: return not HitBack.offer(net, _hit(net, {"attack": "Longsword", "dmg": 0, "type": "slashing", "to_id": "o", "roll": 12, "melee": true})).is_empty()
	var can: bool = par.call()
	_put("o", "Half speed")
	ok(y + ": no Parry while it's slowed", can and not par.call(), can)
	_put("o", "Half speed", false)
	_tok("o").merge({"art": "ogre"}, true)
	_card_lines(y, tk, ogre)
	# Weakened.
	var word := "Weakened" if y == "2014" else "Weakened −1d6"
	ok(y + ": its club, an ordinary roll", int(DmCard.adv_for(mv, tk, ogre, club, s).mode) == 0)
	_put("o", word)
	ok(y + ": weakened: disadvantage on its STR save, its Athletics and its club", int(SaveEdge.at(net, tk, "str").mode) == -1 and int(SaveEdge.at(net, tk, "con").mode) == 0
		and Checks.roll_monster(tk, {"skill": "athletics", "ability": "str"}, 10, -1, DmCard._fight_conds(net, "o")).dice.size() == 2 and Checks.roll_monster(tk, {"ability": "dex"}, 10, -1, DmCard._fight_conds(net, "o")).dice.size() == 1
		and int(DmCard.adv_for(mv, tk, ogre, club, s).mode) == -1, DmCard.adv_for(mv, tk, ogre, club, s))
	ok(y + ": …against a shove too", int(Grapple.monster_side(ogre, {"rules": y}, DmCard._fight_conds(net, "o")).mode) == (-1 if str(Grapple.monster_side(ogre, {"rules": y}, DmCard._fight_conds(net, "o")).ab) in ["Athletics", "STR save"] else 0))
	var by := {"bludgeoning": 10}
	var line := DmCard._less_dmg(mv, tk, ogre, club, by)
	ok(y + ": …its damage: %s" % ("as it is" if y == "2014" else "1d6 less"), (line == "" and by.bludgeoning == 10) if y == "2014" else (by.bludgeoning >= 4 and by.bludgeoning <= 9 and line.contains("Weakened")), [line, by])
	if y == "2024":
		by = {"bludgeoning": 0, "fire": 1}
		DmCard._less_dmg(mv, tk, ogre, club, by)
		ok("…never under nothing", by == {"bludgeoning": 0, "fire": 0}, by)
	_put("o", word, false)
	if y == "2014":
		_put("o", "Enfeebled")
		by = {"bludgeoning": 11}
		line = DmCard._less_dmg(mv, tk, ogre, club, by)
		var bow := {"bludgeoning": 11}
		DmCard._less_dmg(mv, tk, ogre, {"hit": 0, "desc": "Ranged Weapon Attack", "dmg": [{"dice": "1d8-1", "type": "piercing"}]}, bow)
		ok("2014's Ray of Enfeeblement: half with its club, not with what isn't Strength's", by.bludgeoning == 5 and line == "half, Enfeebled" and bow.bludgeoning == 11, [by, line, bow])
		for i in 30:
			seed(i)
			s.lines = DmCard._roll(ogre, club, mv, s, tk)
			if s.has("send") and not s.get("crit", false):
				break
		ok("…the roll sends the half", s.has("send") and int(s.send.dmg) <= 14 and s.lines.any(func(l): return str(l[0]) == "half, Enfeebled") and Play.parts_sum(s.send.by.values().map(func(n): return {"n": n})) == int(s.send.dmg), s.get("send"))
	await _dm_done()

# The DM's own roll of its saves and Athletics, from its card.
func _card_lines(y: String, tk: Dictionary, ogre: Dictionary) -> void:
	var said := func(what: String) -> String:
		var s := {}
		DmCard._check_roll(mv, tk, s, what, 0)
		return " ".join(s.get("lines", []).map(func(l): return str(l[0])))
	_put("o", "Slowed")
	ok(y + ": its card: AC and speed less, and a DEX save says why", DmCard._slow_ac(mv, tk) == 2 and str(said.call("dex save")).contains("2 Slow") and not str(said.call("con save")).contains("Slow"), said.call("dex save"))
	_put("o", "Slowed", false)
	_put("o", "Weakened")
	ok(y + ": …weakened: Athletics from its card at disadvantage", str(said.call("Athletics")).to_lower().contains("weakened") and not str(said.call("Acrobatics")).to_lower().contains("weakened"), said.call("Athletics"))
	_put("o", "Weakened", false)

# ---------- cast by a player, from the DM's card ----------

func _spells(y: String) -> void:
	await _foes([["o", "Ogre", "ogre", {"ed": y, "c": 11, "r": 10}]])
	var sh := _sheet_for(hero("Wizard", 9, [], y))
	await _frames()
	var how := func(n: String) -> Dictionary:
		var sc := InApp.save_cond_of(n, y)
		return sh._sc_how(load("res://core/srd_spells.gd").find(n, y).merged({"computed": {"dc": 30}}), sc, sc.get("cond", []))
	var x: Dictionary = how.call("Slow")
	ok(y + ": Slow goes with its word, its save again, and the words an older DM's app shows", x.cond == ["Slowed"] and x.cond_again == "WIS save, DC 30" and x.fail == "slowed" and sh._sc_words(InApp.save_cond_of("Slow", y), ["Slowed"]) == "slowed", x)
	var s := _hit(net, x.merged({"to_id": "o", "attack": "Slow", "dmg": 0, "type": "", "save": true, "spell": true, "conc": true, "save_only": true}))
	var c: Dictionary = Fight._cond_of(Fight.entry(net.fight, "o"), "Slowed")
	ok(y + ": …the ogre fails: Slowed, saved again as its turns end, held by the caster's concentration", str(c.get("again", "")) == "WIS save, DC 30" and Fight.entry(net.fight, "o").by_spell.Slowed.spell == "Slow" and str(s.how).count("slowed") == 1, [c, s.how])
	net._fight_apply(net.my_id(), {"op": "spell_end", "spell": "Slow"})
	ok(y + ": …concentration over: off", _conds(net, "o").is_empty(), _conds(net, "o"))
	x = how.call("Ray of Enfeeblement")
	var word := "Enfeebled" if y == "2014" else "Weakened −1d8"
	if y == "2014":
		x.erase("save_ab")
		x.erase("dc")
	s = _hit(net, x.merged({"to_id": "o", "attack": "Ray of Enfeeblement", "dmg": 0, "type": "", "save": y == "2024", "spell": true, "conc": true, "save_only": true}).merged({"roll": 25} if y == "2014" else {}))
	ok(y + ": Ray of Enfeeblement: " + word, _conds(net, "o") == [word] and str(Fight._cond_of(Fight.entry(net.fight, "o"), word).get("again", "")) == "CON save, DC 30", [_conds(net, "o"), s.get("how")])
	_pick(net, s, false)
	ok(y + ": …the DM calls it off", _conds(net, "o").is_empty(), _conds(net, "o"))
	sh.queue_free()
	await _dm_done()

# 2024's stone golem casts Slow: its concentration holds whoever fails.
func _golem() -> void:
	await _foes([["g", "Golem", "stone-golem", {"ed": "2024", "c": 11, "r": 10}], ["holt", "Holt", "", {"dev": "dev2", "owner": "dev2", "c": 11, "r": 11}]])
	net.sheets = {"dev2": hero("Fighter", 5, [], "2024")}
	var a := act("stone-golem", "2024", "Slow")
	var rec := MS.read(a)
	var state := {"send": {"attack": "Slow", "dmg": 0, "rec": rec, "where": MS.where(a), "dc_ab": "WIS"}}
	Power.ask(mv, _tok("g"), state, net, {"dev": "dev2", "name": "Holt", "id": "holt"})
	ok("a golem's Slow: it concentrates, and Holt is asked", net.conc_of("g") == "Slow" and state.asked.size() == 1 and net.log_entry(str(state.asked[0].id)).rider.marks == ["Slowed"], net.log_entry(str(state.asked[0].id)))
	# His phone's answer: failed, and the word in the fight.
	var id := str(state.asked[0].id)
	_put("holt", "Slowed", true, {"uid": id, "again": "WIS save, DC 17"})
	net.log_put({"id": id, "saved": false, "taken": 0, "note": "WIS save: d20 (2) + 0 = 2 vs DC 17: failed (now slowed)"})
	ok("…his pill says Slowed", Power.answer(net.log_entry(id), rec) == "Slowed", Power.answer(net.log_entry(id), rec))
	net._mconc_at = 0
	net._mconc_tick(100000)
	var c: Dictionary = Fight._cond_of(Fight.entry(net.fight, "holt"), "Slowed")
	ok("…held by the golem, his save still there", str(Fight.entry(net.fight, "holt").by_spell.Slowed.dev) == "m:g" and str(c.get("again", "")) == "WIS save, DC 17" and int(c.left) == 10, Fight.entry(net.fight, "holt"))
	net.hurt_token("g", 400, "a hammer")
	net._mconc_tick(200000)
	ok("…the golem falls: Holt's free", _conds(net, "holt").is_empty(), Fight.entry(net.fight, "holt"))
	await _dm_done()

# ---------- the player's own phone ----------

func _on_eri(y: String) -> void:
	var sword := weapon("Longsword", "1d8", "Slashing")
	await _hero_on(y, ["d1", "Dragon", "adult-copper-dragon"])
	me.items = [sword]
	me["speeds"] = {"walk": 30}
	me.features.append({"name": "Extra Attack"})
	var sh = mv
	sh.setup(me)
	var was := Rules.compute(me)
	me.features.append({"name": "Uncanny Dodge"})
	var dodge := func() -> int: return Reactions.for_hit(me, "Slashing", {"roll": 15, "ac": 14, "attack": "Bite"}).size()
	var opp = load("res://ui/opp_card.gd").new()
	opp.net = net
	opp.q = {"foe_id": "eri", "mover_id": "d1"}
	opp.t = sh.t
	var role: String = net.role
	net.role = "guest"
	ok(y + ": as she is: Uncanny Dodge, an opportunity attack", dodge.call() == 1 and opp._rows(self).size() > 0, [dodge.call(), opp._rows(self).size()])
	net.role = role
	var walk := func(c: Dictionary) -> int: return int(c.speeds.filter(func(q): return q.type == "walk")[0].value)
	var h := {"id": "s1", "from": "Dragon", "from_id": "d1", "to": "Eri", "to_dev": net.my_id(), "attack": "Slow", "dmg": 0, "type": "", "save_ab": "wis", "dc": 40, "half": false, "save_only": true, "save_d": 1}
	var w := MS.wire(MS.read(act("stone-golem", "2024", "Slow")))
	h.merge({"cond_fail": w.cond, "cond_secs": w.cond_secs, "rider": w.rider})
	net.take_hit(JSON.parse_string(JSON.stringify(h)))
	var now := Rules.compute(me)
	ok(y + ": her save fails: Slowed, ten rounds, saved again", Play.has_condition(me, "Slowed") and int(Fight._cond_of(net.my_entry(), "Slowed").get("left", 0)) == 10 and me.state.get("turnSaves", []).size() == 1, [me.state, net.my_entry()])
	ok(y + ": …AC and DEX save 2 less, half her speed, no other save", int(now.armorClass.total) == int(was.armorClass.total) - 2 and int(now.saves.dex.total) == int(was.saves.dex.total) - 2 and int(now.saves.wis.total) == int(was.saves.wis.total)
		and walk.call(was) == 30 and walk.call(now) == 15, [now.armorClass, walk.call(now)])
	ok(y + ": …no reactions", net.act_block("reaction") == "Slowed: no reactions." and dodge.call() == 0, dodge.call())
	net.role = "guest"
	ok(y + ": …nor an opportunity attack", opp._rows(self).is_empty())
	net.role = role
	opp.free()
	_my_turn()
	ok(y + ": …one attack, though she has two", int(net._kit().attacks) == 1 and net.per_action() == 1 and net.act_block("attack") == "", net._kit())
	net.my_turn()["attacks"] = 1
	net.my_turn()["hasteAtk"] = true
	ok(y + ": …%s" % ("not one more by any means" if y == "2014" else "in the Attack action: Haste's is its own"), (net.act_block("attack") == "Slowed: one attack a turn, and it's used.") == (y == "2014"), net.act_block("attack"))
	var rs: Array = Reminders.of(net, net.my_entry(), true)
	ok(y + ": …her turn says so, and what ends it", rs.any(func(r): return str(r.long).contains("On your turn an action or a bonus action, not both") and str(r.long).contains("A WIS save, DC 40, as the turn ends, ends it.")), rs)
	ok(y + ": …her Status explains it", Play.condition_rule(me, "Slowed").contains("−2 to AC and DEX saves") and Play.condition_rule(me, "Slowed").contains("25%" if y == "2024" else "roll a d20"))
	net._fix("s1", -1, "Undo")
	ok(y + ": the DM's Undo: all of it back", not Play.has_condition(me, "Slowed") and int(Rules.compute(me).armorClass.total) == int(was.armorClass.total) and int(net._kit().attacks) == 2 and not me.state.has("turnSaves"), me.state)
	# Weakened: Strength at disadvantage; 2024's die off her damage.
	var word := "Weakened" if y == "2014" else "Weakened −1d6"
	Play.set_condition(me, word, true)
	var dis := func(kind: String, ab: String) -> bool: return "Weakened" in Play.d20_effects(me, kind, ab).dis
	ok(y + ": weakened: her STR attacks, checks and saves, nothing else", dis.call("attack", "str") and dis.call("check", "str") and dis.call("save", "str") and not dis.call("save", "dex") and not dis.call("attack", ""))
	var aim: Array = await sh._hit_roll(5, "Handaxe", {"name": "Handaxe", "kind": "weapon", "ab": "str", "ranged": true, "range": "20/60 ft."})
	var axe: Array = await sh._hit_roll(5, "Longsword", {"name": "Longsword", "kind": "weapon", "ab": "str"})
	var bow: Array = await sh._hit_roll(5, "Shortbow", {"name": "Shortbow", "kind": "weapon", "ab": "dex"})
	ok(y + ": …her swing and her throw say so, once, a bow's doesn't", str(aim).count("Weakened") == 1 and str(axe).count("Weakened") == 1 and not str(bow).contains("Weakened"), [aim, axe, bow])
	var low := 0
	for i in 20:
		seed(i)
		var r: Array = await sh._damage_roll({"name": "Longsword", "damage": "1d8+3 slashing", "kind": "weapon", "ab": "str"}, false)
		if str(r[0]).contains("(Weakened)") and int(r[1]) >= 0:
			low += 1
	ok(y + ": …her damage: %s" % ("as it is" if y == "2014" else "less a die, each roll"), low == (0 if y == "2014" else 20), low)
	Play.set_condition(me, word, false)
	Play.set_condition(me, "Enfeebled", true)
	var dm := ["1d8 (6) + 3 = 9", 9]
	var rr := {"add": 7, "parts": [{"n": 5, "type": "fire"}], "lines": []}
	sh._feeble({"ab": "str", "kind": "weapon"}, dm, rr)
	ok(y + ": enfeebled: half of a Strength weapon's, each type on its own", int(dm[1]) == 5 and int(rr.add) == 2 and int(rr.parts[0].n) == 2, [dm, rr])
	dm = ["9", 9]
	sh._feeble({"ab": "dex", "kind": "weapon"}, dm, {"add": 0, "parts": []})
	ok(y + ": …not of a Dexterity one's", int(dm[1]) == 9)
	Play.end_of_fight(me, str(net.fight.id))
	ok(y + ": the fight over: gone", Lasting.of(Play.conditions(me)).is_empty(), Play.conditions(me))
	await _player_done()

# ---------- a turn started near a ghast, a pit fiend, a medusa ----------

func _near_words() -> void:
	for y in ["2014", "2024"]:
		var all := {}
		for k in Monsters.all(y):
			for h in MS.near_start(st(k, y)):
				all["%s %s" % [k, h.name]] = int(h.feet)
		ok(y + ": who asks a save at a turn's start, and how near", all == ({"basilisk Petrifying Gaze": 30, "chain-devil Unnerving Mask": 30, "ghast Stench": 5, "gibbering-mouther Aberrant Ground": 10, "gibbering-mouther Gibbering": 20,
			"hezrou Stench": 10, "medusa Petrifying Gaze": 30, "pit-fiend Fear Aura": 20, "sea-hag Horrific Appearance": 30} if y == "2014" else {"chain-devil Unnerving Gaze": 30, "ghast Stench": 5, "gibbering-mouther Gibbering": 20, "hezrou Stench": 10,
			"pit-fiend Fear Aura": 20, "sea-hag Vile Appearance": 30}), all)
	var rd := func(k: String, n: String, y := "2014") -> Dictionary: return MS.read((st(k, y).traits + st(k, y).get("reactions", [])).filter(func(a): return str(a.name) == n)[0])
	ok("\"unless the pit fiend is incapacitated\": Frightened only", rd.call("pit-fiend", "Fear Aura").conds == ["Frightened"])
	var m: Dictionary = rd.call("medusa", "Petrifying Gaze")
	ok("a medusa's: Restrained, stone at the second failure, stone at once by 5", m.conds == ["Restrained"] and m.next == true and m.then.conds == ["Petrified"] and m.five.conds == ["Petrified"], m)
	ok("a mouther's d8, in words", str(rd.call("gibbering-mouther", "Gibbering").say).begins_with("rolls a d8: 1–4 does nothing") and str(rd.call("gibbering-mouther", "Aberrant Ground").say).begins_with("speed 0 until"))

func _asks() -> Array:
	return _rows("ask")

# Holt's phone is at the table (one that isn't loses his place in the fight).
func _holt_in(y: String) -> void:
	net.sheets = {"dev2": hero("Fighter", 5, [], y)}
	net.peers = {2: {"tcp": null, "out": [], "device": "dev2", "name": "Holt", "char": "Holt", "state": "in"}}

func _stench(y: String) -> void:
	await _foes([["gh", "Ghast", "ghast", {"ed": y, "c": 20, "r": 20}], ["holt", "Holt", "", {"dev": "dev2", "owner": "dev2", "c": 21, "r": 20}], ["g1", "Goblin", "goblin", {"ed": y, "c": 20, "r": 21}], ["g2", "Ghoul", "ghoul", {"ed": y, "c": 20, "r": 19}]])
	_holt_in(y)
	ok(y + ": Eri starts far from it: nothing, and the ghast's own turn has nothing", _asks().is_empty())
	_to("gh")
	ok(y + ": …nor its own", _asks().is_empty())
	_to("holt")
	var r := _asks()
	ok(y + ": Holt starts his turn beside a ghast: one line, one button", r.size() == 1 and _said(r[0]) == "Ghast: Stench: a CON save, DC 10, for starting its turn within 5 ft. / Ask Holt to save", r.map(_said))
	_tok("holt").c = 30
	ok(y + ": …still, when he has walked off", _asks().size() == 1)
	_tok("holt").c = 21
	await _tap(_asks()[0], "DueRoll")
	var id := str(_asks()[0].did.hits[0]) if _asks().size() and _asks()[0].has("did") else ""
	var e: Dictionary = net.log_entry(id)
	ok(y + ": …his phone is asked, once: Poisoned till his next turn starts", str(e.get("attack", "")) == "Stench" and e.rider.conds == ["Poisoned"] and e.rider.till == "its" and _said(_asks()[0]).contains("Holt asked") and not _said(_asks()[0]).contains("Ask Holt"), [e, _asks().map(_said)])
	await _tap(_asks()[0], "DueUndo")
	ok(y + ": …Undo: to ask again", _asks().size() == 1 and not _asks()[0].has("did"))
	await _tap(_asks()[0], "DueRoll")
	net.log_put({"id": str(_asks()[0].did.hits[0]), "saved": false, "taken": 0})
	_to("eri")
	_to("holt")
	ok(y + ": …he failed: asked again the next round", _asks().size() == 1 and not _asks()[0].has("did"))
	await _tap(_asks()[0], "DueRoll")
	net.log_put({"id": str(_asks()[0].did.hits[0]), "saved": true, "taken": 0})
	ok(y + ": …he saves: the line stays this turn, with its Undo", _asks().size() == 1 and _asks()[0].has("did"))
	_to("eri")
	_to("holt")
	ok(y + ": …and he's safe from it for 24 hours", _asks().is_empty(), _asks())
	# The goblin: the DM rolls, and the app keeps what came of it.
	var failed := false
	var made := false
	var undone := []
	for i in 30:
		seed(i)
		_to("g1")
		if _asks().is_empty():
			break
		if failed and _conds(net, "g1").has("Poisoned"):
			ok(y + ": poisoned past its turn's start", false)
		await _tap(_asks()[0], "DueRoll")
		if _conds(net, "g1") == ["Poisoned"]:
			failed = true
			if not "failed" in undone:
				await _tap(_asks()[0], "DueUndo")
				if _conds(net, "g1").is_empty():
					undone.append("failed")
				net.fight_op({"op": "cond", "id": "g1", "n": "Poisoned", "on": false, "left": -1})
				continue
			_next()
			if _conds(net, "g1") != ["Poisoned"]:
				ok(y + ": poisoned till its next turn", false)
		else:
			made = _said(_asks()[0]).contains("Goblin saves")
			if failed and "saved" in undone:
				break
			await _tap(_asks()[0], "DueUndo")
			if _asks().size() == 1 and not _asks()[0].has("did") and not _tok("g1").get("day", {}).has(TurnDue.safe_key("gh", "Stench")):
				undone.append("saved")
	ok(y + ": the goblin: Poisoned till its next turn starts, then it saves", failed and made and _conds(net, "g1").is_empty(), [failed, made, _conds(net, "g1")])
	ok(y + ": …Undo takes back the one and the other", "failed" in undone and "saved" in undone, undone)
	_next()
	_to("g1")
	ok(y + ": …and is safe from it too, the ghast it was from", _asks().is_empty() and _tok("g1").day.has(TurnDue.safe_key("gh", "Stench")), _tok("g1"))
	_to("g2")
	ok(y + ": a ghoul can't be poisoned: not asked", _asks().is_empty())
	net.log_put({"id": net.combat_log.filter(func(x): return x.get("saved", false) == true and str(x.get("attack", "")) == "Stench" and x.get("undone", false) != true)[0].id, "undone": true})
	_to("holt")
	var again := _asks().size()
	_tok("gh").hp = 0
	ok(y + ": the ghast is down: nothing", again == 1 and _asks().is_empty(), again)
	net.peers = {}
	await _dm_done()

func _gazes() -> void:
	await _foes([["pf", "Pit Fiend", "pit-fiend", {"ed": "2014", "c": 20, "r": 20}], ["holt", "Holt", "", {"dev": "dev2", "owner": "dev2", "c": 24, "r": 20}], ["g1", "Goblin", "goblin", {"ed": "2014", "c": 20, "r": 23}]])
	_holt_in("2014")
	_to("holt")
	ok("20 ft from a pit fiend: a WIS save", _asks().size() == 1 and _said(_asks()[0]).contains("WIS save, DC 21"), _asks().map(_said))
	net.fight_op({"op": "cond", "id": "pf", "n": "Stunned", "on": true, "left": -1})
	ok("…not while it's Incapacitated", _asks().is_empty())
	net.fight_op({"op": "cond", "id": "pf", "n": "Stunned", "on": false, "left": -1})
	_to("g1")
	ok("…its own side isn't asked", _asks().is_empty())
	_tok("pf").art = "medusa"
	_to("holt")
	ok("a medusa: he may avert his eyes", _asks().size() == 1 and _said(_asks()[0]).contains("CON save, DC 14") and _said(_asks()[0]).contains("unless it averts its eyes"), _asks().map(_said))
	net.fight_op({"op": "cond", "id": "holt", "n": "Blinded", "on": true, "left": -1})
	ok("…blinded, he can't see it", _asks().is_empty())
	net.fight_op({"op": "cond", "id": "holt", "n": "Blinded", "on": false, "left": -1})
	net.fight_op({"op": "cond", "id": "holt", "n": "Restrained", "on": true, "left": -1})
	ok("…turning to stone already: his phone asks as his turn ends, not this", _asks().is_empty())
	net.fight_op({"op": "cond", "id": "holt", "n": "Restrained", "on": false, "left": -1})
	# 2014's hag: safe from her once it's over, too.
	_tok("pf").art = "sea-hag"
	_to("g1")
	ok("a sea hag frightens a goblin too: a humanoid", _asks().size() == 1 and _said(_asks()[0]).contains("Roll its save"), _asks().map(_said))
	_to("holt")
	await _tap(_asks()[0], "DueRoll")
	net.log_put({"id": str(_asks()[0].did.hits[0]), "saved": false, "taken": 0})
	net.fight_op({"op": "cond", "id": "holt", "n": "Frightened", "on": true, "left": 10})
	_to("eri")
	_to("holt")
	var still := _asks().size()
	net.fight_op({"op": "cond", "id": "holt", "n": "Frightened", "on": false, "left": -1})
	ok("…frightened by her: not asked while it lasts, nor once it's over", still == 0 and _asks().is_empty(), [still, _asks().map(_said)])
	_tok("pf").art = "chain-devil"
	_to("eri")
	_to("holt")
	ok("a chain devil's mask", _asks().size() == 1 and _said(_asks()[0]).contains("(its reaction)"), _asks().map(_said))
	await _tap(_asks()[0], "DueRoll")
	ok("…its reaction is spent", Fight.entry(net.fight, "pf").get("reacted", false) == true)
	await _tap(_asks()[0], "DueUndo")
	ok("…Undo: it has it back", Fight.entry(net.fight, "pf").get("reacted", false) != true and _asks().size() == 1)
	net.fight_op({"op": "reacted", "id": "pf"})
	ok("…spent on something else: not asked", _asks().is_empty())
	net.peers = {}
	await _dm_done()

# "Frightened until the end of its turn": the turn that's on, not the next.
func _this_turn() -> void:
	await _hero_on("2014", ["d1", "Devil", "chain-devil"])
	_my_turn()
	var w := MS.wire(MS.read(st("chain-devil", "2014").reactions[0]))
	var h := {"id": "s1", "from": "Devil", "from_id": "d1", "to": "Eri", "to_dev": net.my_id(), "attack": "Unnerving Mask", "dmg": 0, "type": "", "save_ab": "wis", "dc": 40, "half": false, "save_only": true, "save_d": 1, "cond_fail": w.cond, "cond_secs": w.cond_secs, "rider": w.rider, "_mine": true}
	net.take_hit(JSON.parse_string(JSON.stringify(h)))
	ok("a mask on her turn: Frightened till this turn ends", int(Fight._cond_of(net.my_entry(), "Frightened").get("left", 0)) == 1, net.my_entry())
	_next()
	ok("…and off then", Fight._cond_of(net.my_entry(), "Frightened").is_empty(), net.my_entry())
	await _player_done()

# ---------- an area cast where nobody stood; Sleet Storm and concentration ----------

const AREA := {"origin": Vector2(5, 5), "area": {"shape": "sphere", "size": 20, "at": Vector2(5, 5)}, "monsters": [], "allies": [], "safe": {}}

# Eri casts it on her own phone, with nobody in it: its line in History.
func _cast_empty(spell: String, y: String) -> Dictionary:
	var sp: Dictionary = load("res://core/srd_spells.gd").find(spell, y).merged({"computed": {"dc": 30, "damage": null}}, true)
	var sc := InApp.save_cond_of(spell, y)
	net.combat_log = []
	mv._send_area(sp, AREA, 0, "", mv._sc_how(sp, sc, sc.get("cond", [])).merged({"save_only": true}))
	await _frames(6)
	return net._zone_line(net.my_id(), spell).duplicate(true)

var _cards := []

func _came(r: Dictionary) -> void:
	_cards.append(r)

func _told(id: String) -> int:
	_cards = []
	_to(id)
	net._dm_turn_told()
	return _cards.size()

func _empty_area(y: String) -> void:
	await _hero_on(y)
	Play.concentrate(me, "Sleet Storm")
	net._conc_watch()
	var e: Dictionary = await _cast_empty("Sleet Storm", y)
	ok(y + ": a Sleet Storm on nobody: its line in History has what it asks", U.dg(e, "zone").get("save_ab", "").to_lower().begins_with("dex") and int(e.zone.dc) == 30 and e.zone.cond == ["Prone"] and e.zone.ed == y
		and [e.zone.get("breaks", false), int(e.zone.get("conc_dc", 0))] == ([false, 30] if y == "2014" else [true, 0]), e.get("zone"))
	Play.end_concentration(me)
	net._conc_watch()
	ok(y + ": …her concentration over: so is the line", net._zone_line(net.my_id(), "Sleet Storm").get("over", false) == true)
	Play.concentrate(me, "Web")
	net._conc_watch()
	net.peers = {2: {"tcp": null, "out": [], "device": "dev2", "name": "Holt", "char": "Holt", "state": "in"}}
	var web: Dictionary = await _cast_empty("Web", y)
	ok(y + ": …everyone at the table hears when it ends, for whoever walks in", net._buff_sent.get("Web", {}).has("dev2"), net._buff_sent)
	net.peers = {}
	await _player_done()
	# The DM's device: Holt holds it, an ogre walks in.
	await _foes([["o", "Ogre", "ogre", {"ed": y, "c": 20, "r": 20}], ["holt", "Holt", "", {"dev": "dev2", "owner": "dev2", "c": 15, "r": 15}]])
	_holt_in(y)
	net._zones = []
	net._last_key = ""
	net.attack_came.connect(_came)
	for x in [web, e]:
		x.dev = "dev2"
		x.erase("over")
		x.zone.map = net.shared_file
	net.combat_log = [web]
	Fight.entry(net.fight, "holt")["conc"] = "Web"
	ok(y + ": a Web on nobody, the ogre's turn starts outside it: nothing", _told("o") == 0)
	_to("eri")
	_tok("o").merge({"c": 5, "r": 5}, true)
	ok(y + ": …in it: it saves", _told("o") == 1 and _cards[0].to_id == "o" and str(_cards[0].attack) == "Web" and _cards[0].cond == ["Restrained"] and int(_cards[0].dc) == 30 and _cards[0].get("save", false) == true and Fight.entry(net.fight, "o").conds.size() == 1, [_cards, Fight.entry(net.fight, "o")])
	# The app closed and opened, on this very turn: the fight and the history are kept, the rest isn't.
	net.fight = JSON.parse_string(JSON.stringify(net.fight))
	net.combat_log = JSON.parse_string(JSON.stringify(net.combat_log))
	net._zones = []
	net._last_key = ""
	net._did_here = {}
	_put("o", "Restrained", false)
	_cards = []
	net._dm_turn_told()
	ok(y + ": …the DM's app opened again on that turn: not asked twice", _cards.is_empty(), _cards)
	_to("eri")
	ok(y + ": …the next one: asked again", _told("o") == 1)
	_to("eri")
	ok(y + ": …caught in it: not asked", _told("o") == 0)
	_put("o", "Restrained", false)
	Fight.entry(net.fight, "holt")["conc"] = ""
	_to("eri")
	ok(y + ": …Holt lets it go: nothing", _told("o") == 0 and net._zones.is_empty(), net._zones)
	Fight.entry(net.fight, "holt")["conc"] = "Web"
	net._zone_line("dev2", "Web").zone.map = "other.jpg"
	_to("eri")
	ok(y + ": …placed on another map: nothing here", _told("o") == 0)
	net._zone_line("dev2", "Web").zone.map = net.shared_file
	net.log_put({"id": str(web.id), "over": true})
	_to("eri")
	ok(y + ": …another Web of his, not placed: not the old one's", _told("o") == 0)
	# Sleet Storm, and what the ogre holds.
	net.combat_log = [e]
	Fight.entry(net.fight, "holt")["conc"] = "Sleet Storm"
	net.conc_put("o", "Hold Person")
	_to("eri")
	_put("o", "Prone")
	ok(y + ": Sleet Storm: it's Prone already, and saves for its concentration", _told("o") == 1 and net.conc_of("o") == "", [_cards.size(), net.conc_of("o")])
	net.attack_came.disconnect(_came)
	net.peers = {}
	await _dm_done()

# On her own phone: she walks into another's.
func _area_mine(y: String) -> void:
	await _hero_on(y)
	me.maps[0].tokens[0].merge({"c": 5, "r": 5}, true)
	var web: Dictionary = await _cast_empty("Web", y)
	web.dev = "dev2"
	net.combat_log = [web]
	net.fight.list.append({"id": "holt", "name": "Holt", "dev": "dev2", "conc": "Web", "init": 1, "d": 1, "tie": 1, "conds": []})
	net._turn_saves = []
	_cards_gone()
	_my_turn()
	net._turn_saves_go()
	await _frames(4)
	var id: String = net._save_pads.keys().filter(func(k): return is_instance_valid(net._save_pads[k]) and net._save_pads[k] != null).reduce(func(_a, b): return b, "")
	ok(y + ": Holt's Web, cast before she came: her turn starts in it, and her phone asks", id != "" and str(net.log_entry(id).get("attack", "")) == "Web", [net._save_pads, net.combat_log])
	if id != "":
		net._save_pads[id]._finish({"n": 1})
		await _frames(6)
	ok(y + ": …she fails: Restrained, till his concentration ends", Play.has_condition(me, "Restrained") and str(me.state.get("heldConds", {}).get("Restrained", {}).get("spell", "")) == "Web", me.state)
	Play.set_condition(me, "Restrained", false)
	var n: int = net.combat_log.size()
	net._turn_saves = []
	net._turn_saves_go()
	await _frames(4)
	ok(y + ": …her app opened again on that turn: not asked twice", net.combat_log.size() == n and not net._save_pads.values().any(func(p): return is_instance_valid(p) and p != null and not p.is_queued_for_deletion()), net._save_pads)
	net._turn_saves = []
	_cards_gone()
	await _player_done()

func _cards_gone() -> void:
	if root.has_node("HitCards/Box"):
		for c in root.get_node("HitCards/Box").get_children():
			c.free()

func _sleet_on_it() -> void:
	for y in ["2014", "2024"]:
		var how := {"breaks": true} if y == "2024" else {"conc_dc": 16}
		# A creature that concentrates.
		await _foes([["o", "Ogre", "ogre", {"ed": y, "c": 20, "r": 20}]])
		net.conc_put("o", "Hold Person")
		var s := _hit(net, {"to_id": "o", "attack": "Sleet Storm", "dmg": 0, "type": "", "save": true, "save_ab": "dex", "dc": 30, "save_only": true, "cond": ["Prone"], "spell": true}.merged(how))
		if y == "2024":
			ok("2024: the ogre fails: its concentration ends, and the card says so", net.conc_of("o") == "" and str(s.conc_line).contains("it ends with the failed save"), s.get("conc_line"))
			_pick(net, s, false)
			ok("…the DM says it saved: it holds on", net.conc_of("o") == "Hold Person", s.get("conc_line"))
		else:
			var up: bool = net.conc_of("o") == "Hold Person"
			ok("2014: a CON save of its own, against the caster's DC", str(s.conc_line).contains("vs DC 16") and str(s.conc_line).contains("holds" if up else "ends"), s.get("conc_line"))
		await _dm_done()
		# A player.
		await _hero_on(y)
		Play.concentrate(me, "Bless")
		net._conc_watch()
		net.take_hit({"id": "sl1", "from": "Holt's Sleet Storm", "to": "Eri", "to_dev": net.my_id(), "attack": "Sleet Storm", "dmg": 0, "type": "", "save_ab": "dex", "dc": 40, "save_d": 1, "half": false, "save_only": true, "cond_fail": "Prone", "conc": true}.merged(how))
		await _frames(3)
		if y == "2024":
			ok("2024: she fails: Prone, and Bless ends", Play.has_condition(me, "Prone") and Play.concentration(me) == "" and str(net.log_entry("sl1").note).contains("Bless ends"), net.log_entry("sl1"))
			net._fix("sl1", -1, "Undo")
			ok("…the DM's Undo: she keeps it", Play.concentration(me) == "Bless" and not Play.has_condition(me, "Prone"), me.state)
			net.take_hit({"id": "sl2", "from": "Holt's Sleet Storm", "to": "Eri", "to_dev": net.my_id(), "attack": "Sleet Storm", "dmg": 0, "type": "", "save_ab": "dex", "dc": 2, "save_d": 20, "half": false, "save_only": true, "cond_fail": "Prone", "conc": true}.merged(how))
			ok("…she makes it: Bless goes on", Play.concentration(me) == "Bless")
		else:
			ok("2014: a CON save against the caster's DC is owed, and Bless goes on till then", Play.conc_due(me) == [-16] and Play.concentration_dc(me, -16) == 16 and Play.concentration(me) == "Bless", Play.conc_due(me))
			mv._conc_sheet(Play.conc_due(me))
			await _frames(3)
			var txt := " ".join(root.find_children("*", "Label", true, false).map(func(l): return l.text))
			ok("…asked in words of its own", txt.contains("You're in the sleet while keeping Bless.") and txt.contains("CON save, DC 16."))
			net._fix("sl1", -1, "Undo")
			ok("…the DM's Undo: not owed any more", Play.conc_due(me).is_empty(), Play.conc_due(me))
		_cards_gone()
		await _player_done()
