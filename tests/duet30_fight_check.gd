# Claude Duet's list of 2026-12-30, the fight's part: what lasts until a dead monster's next turn, a poison that leaves its
# victim stable, 2014's webs, one save for Phantasmal Killer, until whose turn a spell lasts, what ends a monster's
# Invisibility, who sees a gaze or a Faerie Fire, and small ones. With tests/resave_check.gd's table and helpers.
# Through tests/all.sh (duet30_fight): it needs its own settings. -- OUT_DIR
extends "res://tests/resave_check.gd"

const DmCast := preload("res://ui/dm_cast.gd")
const MonsterCast := preload("res://core/monster_cast.gd")
const Sight := preload("res://core/sight.gd")
const DUETS := 160

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	out = args[0] if args.size() else "/tmp"
	net = Net.get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.save_cb = func(): pass
	await _its_next_turn()
	await _stable("2014")
	await _stable("2024")
	await _webs()
	await _one_save()
	await _whose_turn()
	await _damage_ends()
	await _shows_itself("2014")
	await _shows_itself("2024")
	await _gaze_in_fog()
	await _silence_and_sight()
	await _weapon_again()
	await _charges()
	await _small()
	if ran != DUETS:
		print("FAIL %d checks ran, not %d: one crashed on the way (or DUETS is old)" % [ran, DUETS])
		failed += 1
	print("duet30_fight: %d failed" % failed)
	quit(1 if failed else 0)

func has(id: String, n: String) -> bool:
	return n in _conds(net, id)

func _said_in(n: Node) -> Array:
	return _labels(n).map(func(l): return str(l.text))

func _next_to(id: String) -> void:
	for i in 12:
		_next()
		if str(net.fight.cur) == id:
			return

func _down(id: String) -> void:
	_tok(id)["hp"] = 0

# ---------- M1: "until the start of the centipede's next turn", and it's dead ----------

func _held_by(by: String, on: String, n: String, till: String) -> void:
	net.fight_op({"op": "cond", "id": on, "n": n, "on": true, "uid": "u-" + n, "till": till, "till_by": by})

func _bitten() -> void:
	await _foes([["c", "Centipede", "giant-centipede", {"ed": "2024"}], ["g", "Goblin", "goblin"], ["holt", "Holt", "", {"dev": "dev2", "owner": "dev2"}]])
	_holt_in("2024")
	net.combat_log = []
	_to("c")
	_held_by("c", "holt", "Poisoned", "start")

func _its_next_turn() -> void:
	await _bitten()
	_next_to("eri")
	ok("bitten by a centipede: Poisoned on the next round", has("holt", "Poisoned"))
	_down("c")
	_to("g")
	ok("…dead before its next turn: over as that would have come round", not has("holt", "Poisoned"), Fight.entry(net.fight, "holt"))
	ok("…and the History says so", net.combat_log.any(func(l): return str(l.get("text", "")).contains("Poisoned wore off")), net.combat_log.map(func(l): return l.get("text", "")))
	await _bitten()
	_down("c")
	_next()
	ok("killed on its own turn: no sooner than its next", has("holt", "Poisoned"))
	_next_to("eri")
	ok("…still, at the top of the round", has("holt", "Poisoned"))
	_next()
	ok("…then over", not has("holt", "Poisoned"))
	await _bitten()
	_next_to("eri")
	_down("c")
	_tok("c")["hp"] = 5
	_next()
	ok("the kill taken back, it's up: over as its turn starts, as ever", str(net.fight.cur) == "c" and not has("holt", "Poisoned"), net.fight.cur)
	await _bitten()
	_held_by("c", "holt", "Stunned", "end")
	_next_to("eri")
	ok("a vrock's, until the end of its next turn: still", has("holt", "Stunned"))
	net.fight_op({"op": "remove", "id": "c"})
	ok("the body taken off the map: neither ends at once", has("holt", "Poisoned") and has("holt", "Stunned"), Fight.entry(net.fight, "holt"))
	_next()
	ok("…both over as its place in the order goes by", str(net.fight.cur) == "g" and not has("holt", "Poisoned") and not has("holt", "Stunned"), Fight.entry(net.fight, "holt"))
	await _bitten()
	net._end_fight("The fight is over")
	var off: Callable = func(n: String) -> bool: return net.combat_log.any(func(l): return str(l.get("text", "")) == "Holt: %s wore off." % n)
	ok("the fight over first: nothing left to wait for", off.call("Poisoned"), net.combat_log.map(func(l): return l.get("text", "")))
	# The review, 2026-12-30.
	await _bitten()
	_next_to("eri")
	_down("c")
	net.fight_op({"op": "remove", "id": "eri"})
	ok("the one before it leaves on their turn: over as its place goes by, all the same", str(net.fight.cur) == "g" and not has("holt", "Poisoned") and off.call("Poisoned"), [net.fight.cur, Fight.entry(net.fight, "holt")])
	await _bitten()
	_held_by("holt", "holt", "Blinded", "its")
	net._end_fight("The fight is over")
	ok("till its own next turn: over with the fight too", off.call("Blinded"), net.combat_log.map(func(l): return l.get("text", "")))
	await _bitten()
	net.fight["went"] = [Fight.entry(net.fight, "holt")]
	net.fight.list.erase(net.fight.went[0])
	net._end_fight("The fight is over")
	ok("one who walked out of it before: theirs as well, by name", off.call("Poisoned"), net.combat_log.map(func(l): return l.get("text", "")))
	await _bitten()
	net.fight_op({"op": "remove", "id": "holt"})
	ok("a player the DM takes out of it: nobody counts it any more, so it's over", off.call("Poisoned"), net.combat_log.map(func(l): return l.get("text", "")))

# ---------- M3: a spider's poison brings them to 0 ----------

func _spider(id: String, dmg: int) -> void:
	var r := MS.read(act("giant-spider", "2014", "Bite"))
	net.take_hit(JSON.parse_string(JSON.stringify({"id": id, "from": "Spider", "from_id": "w1", "to": "Eri", "to_dev": net.my_id(), "attack": "Bite", "dmg": dmg, "type": "poison", "save_ab": "con", "dc": 11,
		"half": true, "save_d": 1, "rider": MS.wire(r).rider})))

func _stable(y: String) -> void:
	var a := act("giant-spider" if y == "2014" else "phase-spider", y, "Bite")
	ok(y + ": the bite's words read: stable, an hour", MS.zero(a) == {"secs": 3600}, a)
	await _hero_on(y)
	me.hp = {"base": 40}
	var full := int(Rules.compute(me).hitPoints.max)
	me.state["damage"] = full - 5
	var bite := func(id: String, dmg: int):
		if y == "2014":
			_spider(id, dmg)
		else:
			net.take_hit({"id": id, "from": "Spider", "from_id": "w1", "to": "Eri", "to_dev": net.my_id(), "attack": "Bite", "dmg": dmg, "type": "poison", "roll": 30, "zero": MS.zero(a)})
	bite.call("p0", 2)
	ok(y + ": poisoned, still up: nothing more", not Play.has_condition(me, "Poisoned") and not Play.has_condition(me, "Paralyzed"), me.state)
	bite.call("p1", 9)
	_seen()
	ok(y + ": to 0 hit points: stable, no death saves", Play.death_state(me) == "stable", me.state)
	ok(y + ": …Poisoned for an hour, and Paralyzed", Play.has_condition(me, "Poisoned") and Play.has_condition(me, "Paralyzed") and float(ItemPlay.cond_time(me, "Poisoned").get("hours", 0)) == 1.0, me.state)
	Play.heal(me, 5)
	ok(y + ": …healed: up, and both still", Play.has_condition(me, "Poisoned") and Play.has_condition(me, "Paralyzed") and Play.death_state(me) == "", [Play.conditions(me), Play.death_state(me)])
	Play.end_of_fight(me, "x")
	ok(y + ": …the fight over: both still", Play.has_condition(me, "Poisoned") and Play.has_condition(me, "Paralyzed"), Play.conditions(me))
	Play.set_condition(me, "Poisoned", false)
	ok(y + ": …the poison gone: not Paralyzed any more", not Play.has_condition(me, "Paralyzed"), Play.conditions(me))
	await _player_done()
	await _hero_on(y)
	me.state["damage"] = int(Rules.compute(me).hitPoints.max) - 5
	bite.call("p2", 9)
	net._fix("p2", -1, "Undo")
	ok(y + ": the hit undone: up again, and neither", Play.death_state(me) == "" and not Play.has_condition(me, "Poisoned") and not Play.has_condition(me, "Paralyzed"), me.state)
	await _player_done()
	# The DM's card.
	await _foes([["s", "Spider", str("giant-spider" if y == "2014" else "phase-spider"), {"ed": y}]])
	var goes := DmCard.save_with(mv, {"mode": 0}, a)
	var said := DmCard.save_lines(Themes.get_theme("obsidian"), goes, "Eri", [])
	ok(y + ": the DM's card says what it does", said.any(func(l): return str(l[0]).begins_with("If it brings them to 0 HP: stable")), said)

# ---------- M2: 2014's webs ----------

func _webs() -> void:
	await _foes([["s", "Spider", "giant-spider", {"ed": "2014"}], ["holt", "Holt", "", {"dev": "dev2", "owner": "dev2"}]])
	_holt_in("2014")
	for x in [["giant-spider", 12], ["ettercap", 11]]:
		var p := MS.put(act(x[0], "2014", "Web"))
		ok("2014's %s: its web restrains, DC %d to get free" % x, p.get("conds") == ["Restrained"] and int(p.get("free", 0)) == x[1], p)
	var goes := DmCard.save_with(mv, {}, act("giant-spider", "2014", "Web"))
	DmCard._put_on(net, _tok("s"), goes.put, "holt", "w1")
	ok("…on with the hit", has("holt", "Restrained"), Fight.entry(net.fight, "holt"))
	ok("…not 2024's, a save", MS.put(act("giant-spider", "2024", "Web")).is_empty())
	goes = DmCard.save_with(mv, {}, act("lamia", "2014", "Intoxicating Touch"))
	DmCard._put_on(net, _tok("s"), goes.get("put", {}), "holt", "w2")
	ok("a lamia's touch: a curse with the hit", has("holt", Lasting.TOUCHED), goes)
	var c := hero("Fighter", 5, [], "2014")
	Play.set_condition(c, Lasting.TOUCHED, true)
	var dis := func(kind: String, ab: String) -> bool: return Play.d20_effects(c, kind, ab).dis.size() > 0
	ok("…disadvantage on WIS saves and every check, not on another save", dis.call("save", "wis") and dis.call("check", "str") and not dis.call("save", "con"))

# ---------- M6: Phantasmal Killer and Weird, one save ----------

var last_s := {}  # …its damage's card

func _killer(y: String, spell: String, made: bool, card_first: bool) -> void:
	if not how.has("%s %s" % [spell, y]):
		await _sent(y)
	await _foes([["o", "Ogre", "ogre", {"ed": y, "hp": 200, "hp_max": 200}]])
	_cast(spell, y, "o")
	ok("%s: %s: Frightened" % [y, spell], has("o", "Frightened"), Fight.entry(net.fight, "o"))
	_to("o")
	var dmg := {"dev": "dev1", "to_id": "o", "attack": spell, "dmg": 20, "type": "psychic", "save": true, "save_ab": "wis", "dc": 12, "half": false, "nofx": true, "who": "Eri", "spell": true, "ed": y}
	if not card_first:
		_rolled(made)
	# (Its own die here; saved already, a second save would go the other way.)
	HitCard.player_attack(self, Themes.get_theme("obsidian"), dmg, net, 20 if made == card_first else 1)
	last_s = root.get_node("HitCards/Box").get_child(-1).get_meta("hits")[-1]

func _one_save() -> void:
	for x in [["2014", "Phantasmal Killer"], ["2024", "Weird"]]:
		await _killer(x[0], x[1], false, false)
		ok("%s: %s: failed as its turn ended: the damage lands with no second save" % x, int(_tok("o").hp) == 180 and str(last_s.how).contains("it failed its save as its turn ended"), [_tok("o").hp, last_s.how])
		await _killer(x[0], x[1], true, false)
		ok("%s: %s: made: no damage" % x, int(_tok("o").hp) == 200 and not has("o", "Frightened"), [_tok("o").hp, last_s.how])
		await _killer(x[0], x[1], true, true)
		ok("%s: %s: made on the damage's card: it's free, and its line is done" % x, int(_tok("o").hp) == 200 and not has("o", "Frightened") and _naps().all(func(r): return U.dg(net.dids(), str(r.k)).size() > 0), [_conds(net, "o"), _naps()])
		_pick(net, last_s, true)
		ok("%s: …\"It fails\" after all: the damage, and Frightened again" % x[0], int(_tok("o").hp) == 180 and has("o", "Frightened"), [_tok("o").hp, _conds(net, "o")])
		await _killer(x[0], x[1], false, true)
		ok("%s: %s: failed there: the damage, Frightened on" % x, int(_tok("o").hp) == 180 and has("o", "Frightened"), [_tok("o").hp, _conds(net, "o")])

# ---------- 3, M7: until whose next turn ----------

func _how(n: String, y: String) -> Dictionary:
	var sc := InApp.save_cond_of(n, y)
	return mv._sc_how(load("res://core/srd_spells.gd").find(n, y).merged({"computed": {"dc": 60, "damage": null}}, true), sc, sc.get("cond", []))

func _whose_turn() -> void:
	var sends := {}
	for y in ["2014", "2024"]:
		await _hero_on(y)
		for n in ["Sunbeam"] + (["Conjure Fey", "Telekinesis"] if y == "2024" else []):
			sends["%s %s" % [n, y]] = _how(n, y)
		await _player_done()
	for k in sends:
		var y: String = k.right(4)
		var spell: String = k.left(-5)
		var cond: String = {"Sunbeam": "Blinded", "Conjure Fey": "Frightened", "Telekinesis": "Restrained"}[spell]
		await _foes([["o", "Ogre", "ogre", {"ed": y}], ["g", "Goblin", "goblin"]])
		_hit(net, {"dev": net.my_id(), "to_id": "o", "attack": spell, "dmg": 0, "type": "", "save": true, "spell": true, "ed": y}.merged(sends[k], true))
		_next_to("g")
		ok("%s: %s after its own turn: still" % [k, cond], has("o", cond), [sends[k], Fight.entry(net.fight, "o")])
		_next_to("eri")
		ok("%s: …%s its caster's turn" % [k, "all through" if spell == "Telekinesis" else "over at the start of"], has("o", cond) == (spell == "Telekinesis"), Fight.entry(net.fight, "o"))
		_next()
		ok("%s: …over after it" % k, not has("o", cond), Fight.entry(net.fight, "o"))
	# A friend's Sunbeam on a player's own phone.
	await _hero_on("2024")
	net.fight.list.append({"id": "holt", "name": "Holt", "dev": "dev2", "init": 4, "d": 1, "tie": 1, "conds": []})
	net.fight.cur = "holt"
	net.take_hit(JSON.parse_string(JSON.stringify({"id": "sb", "from": "Holt's Sunbeam", "who": "Holt", "from_dev": "dev2", "to": "Eri", "to_dev": net.my_id(), "attack": "Sunbeam", "dmg": 0, "type": "", "magic": true, "half": false,
		"save_only": true, "save_ab": "con", "dc": 60, "save_d": 1, "cond_fail": "Blinded"}.merged(sends["Sunbeam 2024"]))))
	_seen()
	for i in 2:
		net._fight_apply_one("dmdev", {"op": "next"})
	ok("a friend's Sunbeam on Eri: past her own turn", str(net.fight.cur) == "w1" and Play.has_condition(me, "Blinded"), net.fight.list)
	net._fight_apply_one("dmdev", {"op": "next"})
	_seen()
	ok("…over as his turn starts", str(net.fight.cur) == "holt" and not has("eri", "Blinded"), [net.fight.cur, net.my_entry()])
	await _player_done()
	for c in root.get_node("HitCards/Box").get_children():
		c.free()
	ok("a monster's Telekinesis by the DM's call: the same", MS.spell("Telekinesis", "2024", 0, true).get("till") == "end" and MS.spell("Sunbeam", "2014", 0, true).get("till") == "start", MS.spell("Telekinesis", "2024"))

# ---------- M10: damage ends it ----------

func _damage_ends() -> void:
	for y in ["2014", "2024"]:
		var all := ["Modify Memory", "Charm Person", "Animal Friendship"] + (["Suggestion", "Mass Suggestion"] if y == "2024" else [])
		await _hero_on(y)
		var hows := all.map(func(n): return _how(n, y))
		await _player_done()
		var them := []
		for i in all.size():
			them.append(["o%d" % i, "Thug %d" % i, "bandit" if all[i] != "Animal Friendship" else "wolf", {"ed": y}])
		await _foes(them)
		for i in all.size():
			var id := "o%d" % i
			_hit(net, {"dev": net.my_id(), "to_id": id, "attack": all[i], "dmg": 0, "type": "", "save": true, "spell": true, "ed": y}.merged(hows[i], true))
			var was := has(id, "Charmed")
			_hit(net, {"to_id": id, "attack": "Longsword", "dmg": 5, "type": "slashing", "roll": 30})
			ok("%s %s: damage ends it" % [y, all[i]], was and _conds(net, id).is_empty(), [was, _conds(net, id)])

# ---------- 11: a monster's own Invisibility ----------

func _unseen(spell: String) -> void:
	_put("a", "Invisible")
	net.conc_put("a", spell)

func _shows_itself(y: String) -> void:
	await _foes([["a", "Archmage", "archmage", {"ed": y, "target": "holt"}], ["holt", "Holt", "", {"dev": "dev2", "owner": "dev2", "c": 12, "r": 11}]])
	_holt_in(y)
	_to("a")
	var tk := _tok("a")
	var seen := func() -> Array: return [has("a", "Invisible"), net.conc_of("a")]
	_unseen("Invisibility")
	DmCard._roll_used(mv, tk, {})
	ok(y + ": an attack ends its Invisibility, the condition and the concentration", seen.call() == [false, ""], seen.call())
	_unseen("Greater Invisibility")
	DmCard._roll_used(mv, tk, {})
	ok(y + ": …never Greater Invisibility", seen.call() == [true, "Greater Invisibility"], seen.call())
	_put("a", "Invisible", false)
	net.conc_put("a", "Invisibility")
	DmCard._roll_used(mv, tk, {})
	ok(y + ": …nor one it cast on somebody else", seen.call() == [false, "Invisibility"], seen.call())
	# A spell, and taken back.
	var state: Dictionary = DmCard._state(mv, tk)
	var pick := func(n: String) -> Array:
		for g in MonsterCast.of(Monsters.of(tk)):
			for x in g.spells:
				if str(x.name) == n:
					return [g, x]
		return []
	_unseen("Invisibility")
	var bolt: Array = pick.call("Lightning Bolt")
	await DmCast.cast(mv, tk, Monsters.of(tk), state, bolt[0], bolt[1], y, false, false)
	ok(y + ": a spell ends it too", seen.call() == [false, ""], seen.call())
	var row: Control = DmCast.last_row(mv, tk, state, y, false)
	root.add_child(row)
	tap(_up(row.find_child("TakeBack", true, false)))
	await _frames()
	ok(y + ": …Take it back: unseen again", seen.call() == [true, "Invisibility"], seen.call())
	row.queue_free()
	var inv: Array = pick.call("Invisibility")
	await DmCast.cast(mv, tk, Monsters.of(tk), state, inv[0], inv[1], y, false, false)
	ok(y + ": Invisibility cast again: it goes on", seen.call() == [true, "Invisibility"], seen.call())
	_unseen("Invisibility")
	DmCard._roll(Monsters.of(tk), {"name": "Breath", "desc": "x", "dmg": [{"dice": "1d6", "type": "fire"}]}, mv, state, tk)
	ok(y + ": damage with no attack roll: " + ("it stays" if y == "2014" else "over"), seen.call() == ([true, "Invisibility"] if y == "2014" else [false, ""]), seen.call())
	# A stat block's own.
	var q := Monsters.stats("quasit", y)
	ok(y + ": a quasit's Scare", Monsters.shows_itself(q, "Invisibility", "act", act("quasit", y, "Scare"), y) == (y == "2014") and not Monsters.shows_itself(q, "Invisibility", "act", {"name": "Invisibility"}, y))
	ok(y + ": an imp concentrates on its Invisibility", "Invisibility" in Monsters.conc_spells(Monsters.stats("imp", y), y))
	if y == "2024":
		ok("2024: a will-o'-wisp's Vanish: Consume Life ends it", Monsters.shows_itself(Monsters.stats("will-o-wisp", y), "Vanish", "act", {"name": "Consume Life"}, y))
		var row_: Array = DmCard._acts(Monsters.stats("will-o-wisp", y)).filter(func(a): return str(a.name).begins_with("Consume Life"))
		ok("…by its row on the card, a bonus action", row_.size() == 1 and str(row_[0].name) != "Consume Life" and Monsters.shows_itself(Monsters.stats("will-o-wisp", y), "Vanish", "act", row_[0], y), row_)

# ---------- 12: a gaze ----------

func _gaze_in_fog() -> void:
	await _foes([["m", "Medusa", "medusa", {"ed": "2014", "c": 20, "r": 20}], ["holt", "Holt", "", {"dev": "dev2", "owner": "dev2", "c": 23, "r": 20}]])
	_holt_in("2014")
	_to("holt")
	ok("15 ft from a medusa: a save", _asks().size() == 1, _rows())
	var rec: Dictionary = net.host_rec()
	rec["veils"] = [{"id": "v1", "k": "fog", "ft": 20, "at": [23, 20], "by": "dev1", "who": "Eri", "round": true}]
	_to("m")
	_to("holt")
	ok("…in a Fog Cloud: none", _asks().is_empty(), _asks())
	rec.veils = []
	ok("…nor when he walks out of it during that turn", _asks().is_empty(), _asks())
	rec["light"] = "dark"
	_to("m")
	_to("holt")
	ok("…in the dark, with no darkvision: he doesn't see her eyes", _asks().is_empty(), _asks())
	net.house = {"dark": "off"}
	_to("m")
	_to("holt")
	ok("…the table doesn't count the dark: a save", _asks().size() == 1, _asks())
	net.house = {}

# ---------- 18, 19, 20 ----------

func _silence_and_sight() -> void:
	var bard := hero("Bard", 5, [], "2014", {"features": [{"name": "Cutting Words"}], "resources": [{"name": "Bardic Inspiration", "max": 3, "used": 0, "reset": "long"}]})
	var by := {"roll": 15, "ac": 14, "from_id": "g", "ft": 10, "type": "slashing", "dmg": 5}
	var offered := func() -> bool: return Reactions.cutting(bard, by).size() > 0
	var was: bool = offered.call()
	bard.state["hushed"] = true
	ok("2014's Cutting Words: not from inside a Silence", was and not offered.call(), [was, offered.call()])
	bard.meta.rules = "2024"
	ok("…2024's says nothing of hearing", offered.call())
	await _foes([["b", "Bat", "giant-bat", {"ed": "2014", "c": 12, "r": 10, "target": "holt"}], ["holt", "Holt", "", {"dev": "dev2", "owner": "dev2", "c": 13, "r": 10}]])
	_holt_in("2014")
	var rec: Dictionary = net.host_rec()
	var silence := [{"id": "v2", "k": "hush", "ft": 20, "at": [12, 10], "by": "dev1", "who": "Eri", "round": true}]
	rec["veils"] = silence
	HitCard.react(self, Themes.get_theme("obsidian"), {"id": "r1", "who": "Eri", "name": "Cutting Words", "rules": "2014", "from_id": "b", "lines": []}, net)
	await _frames()
	ok("…nor on a creature inside one", _said_in(root.get_node("HitCards/Box")).any(func(l): return str(l).contains("It can't hear it")), _said_in(root.get_node("HitCards/Box")))
	var bat := _tok("b")
	ok("20: a 2014 bat in a Silence: no blindsight", Sight.of_tok(net, bat) == {"dark": 0, "only": 0}, Sight.of_tok(net, bat))
	rec.veils = []
	ok("…out of it: 60 ft", int(Sight.of_tok(net, bat).get("blindsight", 0)) == 60, Sight.of_tok(net, bat))
	_put("b", "Deafened")
	ok("…Deafened: none", not Sight.of_tok(net, bat).has("blindsight"), Sight.of_tok(net, bat))
	bat.art = "grimlock"
	ok("…a grimlock's, 10 ft, and blind past it", Sight.of_tok(net, bat) == {"dark": 10, "only": 10, "blindsight": 10}, Sight.of_tok(net, bat))
	bat.art = "killer-whale"
	ok("…a killer whale's: none", not Sight.of_tok(net, bat).has("blindsight"))
	_put("b", "Deafened", false)
	# Faerie Fire.
	bat.art = "bandit"
	rec["light"] = "dark"
	Fight.mast_put(net.fight, "holt", {"p": "Outlined", "by": "eri", "name": "Eri", "spell": "Faerie Fire", "uid": "ff"})
	var adv := func() -> Array: return DmCard.adv_rules(mv, bat, Monsters.of(bat), Monsters.of(bat).actions[0]).get("adv", [])
	ok("19: outlined by Faerie Fire in the dark: it sheds light, so it's seen", adv.call().any(func(w): return str(w).contains("outlined")), adv.call())
	rec["veils"] = [{"id": "v3", "k": "dark", "ft": 15, "at": [13, 10], "by": "dev1", "who": "Eri", "round": true}]
	ok("…inside a Darkness: not seen, no advantage from it", not adv.call().any(func(w): return str(w).contains("outlined")), adv.call())
	rec.veils = []

	# A player's own roll.
	await _hero_on("2014")
	Fight.mast_put(net.fight, "w1", {"p": "Outlined", "by": "x", "name": "Bee", "spell": "Faerie Fire", "uid": "ff"})
	net.fight.cur = "eri"
	me.maps[0].tokens[0]["target"] = "w1"
	var mine := func() -> Array: return mv._target_fx({}).get("adv", [])
	ok("…a player's attack: with it by day", mine.call().any(func(w): return str(w).contains("outlined")), mine.call())
	net.host_rec()["veils"] = [{"id": "v4", "k": "dark", "ft": 15, "at": [6, 5], "by": "dev2", "who": "Bee", "round": true}]
	ok("…in a Darkness: not", not mine.call().any(func(w): return str(w).contains("outlined")), mine.call())
	await _player_done()

# ---------- 16: a priest's Spiritual Weapon, again ----------

func _weapon_again() -> void:
	await _foes([["p", "Priest", "mummy-lord", {"ed": "2014", "c": 2, "r": 2, "target": "holt"}], ["holt", "Holt", "", {"dev": "dev2", "owner": "dev2", "c": 30, "r": 2}]])
	_holt_in("2014")
	_to("p")
	var tk := _tok("p")
	var stb := Monsters.of(tk)
	var x := {}
	var up := {}
	for g in MonsterCast.of(stb):
		for s in g.spells:
			if str(s.name) == "Spiritual Weapon":
				x = s
		if g.kind == "slot" and int(g.level) == 4:
			up = g
	var state: Dictionary = DmCard._state(mv, tk)
	await DmCast.cast(mv, tk, stb, state, up, x, "2014", false, true)
	ok("again: the weapon goes there, its caster stays put", int(_tok("p").c) == 2 and state.has("send"), [_tok("p").c, state.lines])
	tk["keeps"] = {"Spiritual Weapon": {"g": str(up.key), "round": 1, "turn": "x", "fight": str(net.fight.id)}}
	var kept := DmCast._kept(tk, stb)
	ok("cast with a higher slot, the app closed since: still there to come again", kept.has("Spiritual Weapon") and int(kept["Spiritual Weapon"].g.level) == 4, kept.keys())

# ---------- M8, M9: a charge that only knocks Prone; a bugbear's javelin ----------

func _charges() -> void:
	for x in [["elephant", "Gore", 20, "Huge"], ["gorgon", "Gore", 20, "Large"], ["mammoth", "Gore", 20, "Huge"], ["warhorse-skeleton", "Hooves", 20, "Large"], ["allosaurus", "Claws", 30, "Large"]]:
		var s := DmCard.charge_rider(Monsters.stats(x[0], "2024"), act(x[0], "2024", x[1]))
		ok("2024's %s: its %s after %d ft" % [x[0], x[1], x[2]], s.get("cond") == "Prone" and int(s.get("ft", 0)) == x[2] and s.get("size") == x[3] and str(s.get("dice", "-")) == "", s)
	await _foes([["e", "Elephant", "elephant", {"ed": "2024", "target": "holt"}], ["holt", "Holt", "", {"dev": "dev2", "owner": "dev2", "c": 12, "r": 11}]])
	_holt_in("2024")
	var state := {"send": {"dmg": 15, "type": "piercing", "by": {"piercing": 15}, "rolls": []}, "target": "Holt"}
	state["charge"] = {"s": DmCard.charge_rider(Monsters.stats("elephant", "2024"), act("elephant", "2024", "Gore")), "on": false, "auto": "", "die": 0, "from_id": "e"}
	var words := func() -> Array:
		var r: Control = DmCard._charge_rows(mv, state)
		var l := _said_in(r)
		r.queue_free()
		return l
	ok("…offered as Prone", words.call().any(func(w): return str(w) == "+ Charged: Prone"), words.call())
	DmCard._charge_set(state, true)
	ok("…on: Prone goes with the hit, no more damage", state.send.get("cond") == "Prone" and int(state.send.dmg) == 15 and words.call().any(func(w): return str(w) == "Holt is Prone"), [state.send, words.call()])
	DmCard._charge_set(state, false)
	ok("…off again: as it was", not state.send.has("cond") and state.send.by == {"piercing": 15}, state.send)
	state.charge.s = DmCard.charge_rider(Monsters.stats("allosaurus", "2024"), act("allosaurus", "2024", "Claws"))
	DmCard._charge_set(state, true)
	ok("an allosaurus: and one Bite", words.call().any(func(w): return str(w) == "One Bite attack at Holt now, with this one"), words.call())
	# The bugbear.
	await _foes([["b", "Bugbear", "bugbear", {"ed": "2014", "c": 11, "r": 10, "target": "holt"}], ["holt", "Holt", "", {"dev": "dev2", "owner": "dev2", "c": 12, "r": 10}]])
	_holt_in("2014")
	var bug := _tok("b")
	var dice := func() -> String: return str(DmCard.dmg_now(mv, bug, Monsters.of(bug), act("bugbear", "2014", "Javelin"), {})[0].dice)
	var near: String = dice.call()
	_tok("holt").c = 17
	ok("a 2014 bugbear's Javelin: 2d6 beside it, 1d6 thrown", [near, dice.call()] == ["2d6+2", "1d6+2"], [near, dice.call()])
	bug["target"] = ""
	ok("…at nobody picked: as in the book's first number", dice.call() == "2d6+2", dice.call())

# ---------- M12, M19 ----------

func _small() -> void:
	var of := func(k: String, y: String, how_: Dictionary, on := []) -> Dictionary: return SaveEdge.of(Monsters.stats(k, y), on, "dex", {"magic": true, "year": y}.merged(how_))
	var stiff := [{"n": "Paralyzed"}]
	ok("Evasion on a paralyzed assassin: 2014's still, 2024's not", of.call("assassin", "2014", {"spell": "Fireball", "half": true}, stiff).evade and not of.call("assassin", "2024", {"spell": "Fireball", "half": true}, stiff).evade)
	ok("2014's Irresistible Dance: nothing on one that can't be charmed", of.call("zombie", "2014", {"spell": "Irresistible Dance"}).none == false and of.call("clay-golem", "2014", {"spell": "Irresistible Dance"}).none and not of.call("clay-golem", "2024", {"spell": "Irresistible Dance"}).none)
	for y in ["2014", "2024"]:
		ok(y + ": Resilient Sphere: Large or smaller", of.call("hill-giant", y, {"spell": "Resilient Sphere"}).none and not of.call("ogre", y, {"spell": "Resilient Sphere"}).none, of.call("hill-giant", y, {"spell": "Resilient Sphere"}))
	var fling := {}
	for a in Monsters.stats("kraken", "2014").actions:
		if a.name == "Fling":
			fling = MS.read(a)
	ok("2014's kraken: its Fling says whose save it is", MS.short(fling) == "Prone and the damage of the one thrown at it, 1d6 for every 10 ft", fling)
	var nim := MS.read(act("nalfeshnee", "2024", "Horror Nimbus"))
	ok("2024's nalfeshnee: out of its sight as a turn ends, it's over: said", str(MS.fail_words(JSON.parse_string(JSON.stringify(MS.wire(nim).rider)))[1]).contains("It ends too if a turn of yours ends out of its sight."), MS.fail_words(nim))
