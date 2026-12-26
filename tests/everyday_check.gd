# Low-level spells and class features a table meets often, from the "What's left" lists of docs/srd/ (2026-12-26): Magic
# Missile's darts from a wand or a scroll, 2024 Sleep's second save (core/turn_due.gd _nap, core/table_net.gd), and on to
# Enhance Ability, Dispel Magic's caster and Vampiric Touch's healing taken back.
# With tests/spells_two_check.gd's caster and helpers. Through tests/all.sh (everyday): its own settings. -- OUT_DIR
extends "res://tests/spells_two_check.gd"

const TurnDue := preload("res://core/turn_due.gd")
const TurnDueUi := preload("res://ui/turn_due.gd")
const ItemSpells := preload("res://core/item_spells.gd")
const SaveAsk := preload("res://ui/save_ask.gd")
const ClassPlay := preload("res://core/class_play.gd")
const Effects := preload("res://core/effects.gd")
const Bonus := preload("res://core/bonus.gd")
const Reminders := preload("res://core/reminders.gd")
const TurnUi := preload("res://ui/turn_ui.gd")
const HealPick := preload("res://ui/heal_pick.gd")
const EVERY_ONE := 191

# The turn order, for a due line's button (ui/turn_due.gd).
class Turns extends Node:
	var net = null
	var t := {}
	var ch := {}
	var _due_ticks := {}
	func mark_dirty() -> void:
		pass
	func tone_col(th: Dictionary, _tone: String) -> Color:
		return th.accent
	func _chip(text: String, fn: Callable, _main := false, _px := 13) -> Control:
		var l := Label.new()
		l.text = text
		l.set_meta("fn", fn)
		return l

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	out = args[0] if args.size() else "/tmp"
	await _darts()
	await _nap_foe()
	await _nap_me()
	await _charm_24()
	await _charm_14()
	for y in ["2014", "2024"]:
		await _dread(y)
	await _dread_dm()
	for y in ["2014", "2024"]:
		await _pounce(y)
	await _lore()
	for y in ["2014", "2024"]:
		await _enhance(y)
		await _dispelled(y)
		await _drained(y)
	if ran != EVERY_ONE:
		print("FAIL %d checks ran, not %d: one crashed on the way (or EVERY_ONE is old)" % [ran, EVERY_ONE])
		failed += 1
	print("everyday: %d failed" % failed)
	quit(1 if failed else 0)

func _me() -> Dictionary:
	return Net.get_net(self).ch

# ---------- Magic Missile from a wand and a scroll: a creature for each dart, as from a slot ----------

func _darts() -> void:
	for y in ["2014", "2024"]:
		await at_table(y, [], {"items": [{"id": "w1", "name": "Wand of Magic Missiles", "quantity": 1, "equipped": true, "charges": {"max": 7, "used": 0}},
			{"id": "s1", "name": "Spell Scroll (Magic Missile)", "type": "Scroll", "quantity": 1}]})
		var net = Net.get_net(self)
		for x in [["w1", 3, ["Grik", "Goblin", "The rest at Goblin"], [4, 1]], ["s1", 1, ["Grik", "The rest at Grik"], [1, 2]]]:
			var o: Dictionary = ItemSpells.options(_me()).filter(func(q): return str(q.id) == x[0])[0]
			net.turn = {}
			net._out.clear()
			sh.cast_from_item(o, x[1])
			var l := await answered(x[2])
			var n := l.map(func(r): return str(r.rolls[0].t).get_slice(" = ", 0).split(" + ").size())
			ok("%s %s: %d darts, one hit for each creature (one concentration save each)" % [y, str(o.item), x[3][0] + x[3][1]], l.map(func(r): return str(r.to_id)) == ["g1", "g2"] and n == x[3] and l.all(func(r): return r.save == false), [l, n])


# ---------- 2024's Sleep: the second save ----------

func _host(foes := [["g1", "Goblin", "goblin"], ["g2", "Grik", "goblin"]]) -> Node:
	var net = Net.get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.role = "host"
	net._dm = ""
	net.turn = {}
	net.combat_log = []
	net._did_here = {}
	Image.create(400, 400, false, Image.FORMAT_RGB8).save_png(out.path_join("e.png"))
	var toks := [{"id": "eri", "name": "Eri", "owner": "dev1", "c": 10, "r": 10}]
	for x in foes:
		toks.append({"id": x[0], "name": x[1], "art": x[2], "ed": "2024", "hp": 30, "hp_max": 30, "ac": 12, "c": 11, "r": 10 + toks.size()})
	net.ch = {"id": "dm", "identity": {"name": "DM"}, "maps": [{"map": out.path_join("e.png"), "table": true, "grid": {"across": 40, "down": 40}, "tokens": toks}]}
	net.shared_file = "e.png"
	net.fight = fight3()
	net.sheets["dev1"] = hero("Wizard", 5, [], "2024", {"state": {"concentration": "Sleep"}})
	return net

func _turn_of(net, id: String) -> void:
	for i in 12:
		net.fight_op({"op": "next"})
		if str(net.fight.cur) == id:
			return

func _nap_foe() -> void:
	if sh != null:
		sh.free()
		sh = null
	var net = _host()
	var th := Themes.get_theme("obsidian")
	var tu := Turns.new()
	tu.net = net
	tu.t = th
	root.add_child(tu)
	var naps := func() -> Array: return TurnDue.rows(net).filter(func(r): return r.kind == "nap")
	var conds := func() -> Array:
		var l: Array = Fight.entry(net.fight, "g1").conds.map(func(c): return str(c.n))
		l.sort()
		return l
	var sleep := func(dc: int, more := "") -> Dictionary:
		HitCard.player_attack(self, th, {"who": "Eri", "dev": "dev1", "to_id": "g1", "attack": "Sleep", "dmg": 0, "type": "", "save": true, "save_ab": "wis", "dc": 40, "magic": true, "ed": "2024", "conc": true, "nofx": true,
			"cond": ["Incapacitated"], "cond_wake": true, "cond_again": "WIS save, DC %d%s" % [dc, more]}, net)
		return root.get_node("HitCards/Box").get_child(-1).get_meta("s")
	var fresh := func():
		net.fight = fight3()
		net.combat_log = []
	sleep.call(40)
	ok("Sleep's first failed save: Incapacitated, nothing to roll on another's turn", conds.call() == ["Incapacitated"] and naps.call().is_empty(), [conds.call(), naps.call()])
	_turn_of(net, "g1")
	var l: Array = naps.call()
	ok("on its next turn, the second save is a line with its button", l.size() == 1 and str(l[0].text).contains("WIS save, DC 40") and l[0].at == "end" and int(l[0].dc) == 40 and l[0].heavy == false, l)
	var line: Control = TurnDueUi.lines(tu, l)
	ok("…Roll its WIS save", line.find_children("*", "Label", true, false).any(func(x): return x.text == "Roll its WIS save"))
	line.free()
	net.fight_op({"op": "next"})
	l = naps.call()
	ok("not rolled as its turn ended: the DM still has it", l.size() == 1 and l[0].get("late", false) == true and str(l[0].text).contains("not rolled yet"), l)
	TurnDueUi.nap(tu, l[0])
	ok("failed: Unconscious, and Prone, the spell's still", conds.call() == ["Incapacitated", "Prone", "Unconscious"] and str(Fight.hold(Fight.entry(net.fight, "g1"), "Unconscious").get("by", {}).get("spell", "")) == "Sleep", Fight.entry(net.fight, "g1"))
	l = naps.call()
	ok("…the line says it", l.size() == 1 and str(l[0].get("did", {}).get("t", "")).ends_with("Unconscious"), l)
	TurnDueUi.undo(tu, l[0])
	ok("…undone: as before that save, and to roll again", conds.call() == ["Incapacitated"] and naps.call().size() == 1 and not naps.call()[0].has("did"), [conds.call(), naps.call()])
	TurnDueUi.nap(tu, naps.call()[0])
	_turn_of(net, "g1")
	ok("…its later turns ask for nothing more", naps.call().is_empty(), naps.call())
	net._fight_apply("dev1", {"op": "spell_end", "spell": "Sleep"})
	ok("Eri's concentration ends: it's awake", not "Unconscious" in conds.call() and not "Incapacitated" in conds.call(), conds.call())
	net._fight_apply("dev1", {"op": "spell_again", "spell": "Sleep"})
	ok("…kept after all: asleep again, its save with it", "Unconscious" in conds.call() and str(Fight._cond_of(Fight.entry(net.fight, "g1"), "Incapacitated").get("again", "")) == "WIS save, DC 40", Fight.entry(net.fight, "g1"))
	net.wake("g1", 3, "hit1")
	ok("damage wakes it", conds.call() == ["Prone"], conds.call())
	# Made.
	fresh.call()
	sleep.call(-20)
	Fight.entry(net.fight, "g1").conds[0]["again"] = "WIS save, DC 1"
	_turn_of(net, "g1")
	var st: Dictionary = net.table_token("g1")
	st["st"] = {}
	TurnDueUi._napped(tu, net, naps.call()[0], {"mode": 0, "sure": 0}, 20, 0)
	ok("the second save made: it's over for that one", conds.call().is_empty() and str(naps.call()[0].did.t).ends_with("it's over"), [conds.call(), naps.call()])
	TurnDueUi.undo(tu, naps.call()[0])
	var c: Dictionary = Fight._cond_of(Fight.entry(net.fight, "g1"), "Incapacitated")
	ok("…undone: Incapacitated by Eri's Sleep again, damage ends it", conds.call() == ["Incapacitated"] and c.get("wake", false) and str(c.get("again", "")) == "WIS save, DC 1" and str(Fight.entry(net.fight, "g1").by_spell.Incapacitated.spell) == "Sleep" and naps.call().size() == 1, [c, naps.call()])
	TurnDueUi._napped(tu, net, naps.call()[0], {"mode": 0, "sure": 0}, 20, 0)
	net.sheets["dev1"].state["concentration"] = null
	TurnDueUi.undo(tu, naps.call()[0])
	ok("…not when Eri has stopped concentrating since", conds.call().is_empty(), conds.call())
	net.sheets["dev1"].state["concentration"] = "Sleep"
	# On its own turn; with Heightened Spell; the first save called made after the second.
	fresh.call()
	net.fight.cur = "g1"
	var s: Dictionary = sleep.call(40, ", disadvantage")
	ok("put to sleep on its own turn: that turn's end isn't its next one's", naps.call().is_empty(), naps.call())
	net.fight_op({"op": "next"})
	ok("…nor as it ends", naps.call().is_empty(), naps.call())
	_turn_of(net, "g1")
	ok("…the next one is; Heightened Spell's disadvantage counts for it", naps.call().size() == 1 and naps.call()[0].heavy == true, naps.call())
	TurnDueUi.nap(tu, naps.call()[0])
	HitCard._dm_apply(self, th, net, s, root.get_node("HitCards/Box").get_child(-1), 1)
	ok("the DM's \"It saved\" on the spell's card, later: all of it off", conds.call().is_empty(), conds.call())
	for x in root.get_node("HitCards/Box").get_children():
		x.free()
	tu.queue_free()
	await _frames()

# The save card on this phone answered with that d20; false when none came.
func _roll(n: int) -> bool:
	for i in 60:
		for c in root.get_children():
			if c.get_script() == SaveAsk and not c.is_queued_for_deletion():
				c._finish({"n": n, "app": true})
				await _frames(6)
				return true
		await process_frame
	return false

func _nap_me() -> void:
	var net = Net.get_net(self)
	var turn := func(id: String):  # the fight comes on with that one's turn
		net._conds_at = -5000
		net._fight_tick()
		if id == "eri":
			net.fight.round = int(net.fight.round) + 1
		net.fight.cur = id
		net._again_turns()
	var start := func(cur: String):
		_host()
		net.ch = hero("Fighter", 5, [], "2024")
		net.ch["maps"] = []
		net._dm = "dmdev"
		net._hits = {}
		net._again_key = ""
		net.fight.list[0].dev = net.my_id()
		net.fight.cur = cur
		net._again_turns()
		var h := {"id": "z1", "from": "Mira's Sleep", "who": "Mira", "from_dev": "dev2", "to_dev": net.my_id(), "to": "Eri", "attack": "Sleep", "dmg": 0, "type": "", "magic": true, "save_ab": "wis", "dc": 40, "save_only": true, "half": false,
			"cond_fail": "Incapacitated", "conc": true, "cond_wake": true, "cond_again": "WIS save, DC 40"}
		net.log_put(h.merged({"k": "hit"}))
		net._hit_in(h)
	start.call("g1")
	await _roll(1)
	ok("a friend's Sleep on a player: Incapacitated", Play.conditions(net.ch) == ["Incapacitated"], Play.conditions(net.ch))
	turn.call("eri")
	turn.call("g1")
	var asked := await _roll(1)
	ok("…asked again as their turn ends; failed: Unconscious, not Incapacitated by it any more", asked and Play.has_condition(net.ch, "Unconscious") and not Play.has_condition(net.ch, "Incapacitated") and not net.ch.state.has("turnSaves"), [asked, net.ch.state])
	ok("…held by Mira's concentration", str(U.dg(net.ch.state, "heldConds").get("Unconscious", {}).get("from", "")) == "dev2", net.ch.state.get("heldConds"))
	var again_id: String = str(net.combat_log.filter(func(e): return str(e.get("k", "")) == "hit")[-1].id)
	net._fix(again_id, -1, "Undo")
	ok("…that save undone by the DM: Incapacitated again, still Mira's, still to save", Play.has_condition(net.ch, "Incapacitated") and not Play.has_condition(net.ch, "Unconscious") and net.ch.state.get("turnSaves", []).size() == 1
		and str(U.dg(net.ch.state, "heldConds").get("Incapacitated", {}).get("from", "")) == "dev2", net.ch.state)
	turn.call("eri")
	turn.call("g1")
	await _roll(1)
	ok("…failed anew", Play.has_condition(net.ch, "Unconscious"))
	Play.free_held(net.ch, "Sleep", "dev2")
	ok("Mira stops concentrating: awake", not Play.has_condition(net.ch, "Unconscious"), net.ch.state)
	start.call("eri")
	await _roll(1)
	turn.call("g1")
	ok("put to sleep on their own turn: not asked as that one ends", not await _roll(1) and net.ch.state.get("turnSaves", []).size() == 1, net.ch.state)
	turn.call("eri")
	turn.call("g1")
	ok("…but as the next one does", await _roll(20))
	# The second save's card open as the Sleep ends another way (a review, 2026-12-26).
	var pads := func() -> Array: return root.get_children().filter(func(x): return x.get_script() == SaveAsk and not x.is_queued_for_deletion())
	for way in ["Mira stops concentrating", "a goblin's hit wakes them"]:
		start.call("g1")
		await _roll(1)
		turn.call("eri")
		turn.call("g1")
		await _frames(4)
		var up: int = pads.call().size()
		if way.begins_with("Mira"):
			net._combat_in("dev2", {"t": "buff_end", "spell": "Sleep"})
		else:
			net.wake_me(4, "gob1")
		net._conds_at = -5000
		net._fight_tick()
		await _frames(6)
		ok("the second save's card is up, and %s: it closes, nothing on them" % way, up == 1 and pads.call().is_empty() and not Play.has_condition(net.ch, "Incapacitated") and not Play.has_condition(net.ch, "Unconscious"), [up, pads.call().size(), Play.conditions(net.ch)])
		var e2: Dictionary = net.combat_log.filter(func(e): return str(e.get("again_of", "")) == "z1")[-1]
		ok("…its line says why", str(e2.get("why", "")) == net.AGAIN_OVER and e2.get("undone", false) == true, e2)
	start.call("g1")
	await _roll(1)
	turn.call("eri")
	turn.call("g1")
	await _frames(4)
	net.wake_me(4, "gob1")
	ok("answered in that very moment, a failure: still nothing", await _roll(1) and not Play.has_condition(net.ch, "Unconscious") and not Play.has_condition(net.ch, "Prone"), Play.conditions(net.ch))
	net._hits["gob1"] = {"id": "gob1", "dmg": 4, "taken": 4, "raw": [{"n": 4, "type": ""}], "was": Play.hit_state(net.ch), "now": Play.hit_state(net.ch)}
	net._fix("gob1", -1, "Undo")
	var held: Dictionary = Fight.hold(net.my_entry(), "Incapacitated")
	ok("that hit undone: Incapacitated again, its second save still to come", Play.has_condition(net.ch, "Incapacitated") and str(held.get("uid", "")) == "z1" and str(held.get("again", "")) == "WIS save, DC 40" and net._again_on("z1"), held)
	turn.call("eri")
	turn.call("g1")
	ok("…asked as their turn ends", await _roll(20) and not Play.has_condition(net.ch, "Incapacitated"), Play.conditions(net.ch))
	# A DC the DM hides stays hidden on every screen.
	for hide in [true, false]:
		start.call("g1")
		await _roll(20)
		_scare(net, "fp%s" % hide, {"dc": 19, "hide_dc": hide, "ask": true, "rider": {"conds": ["Frightened"], "left": 10, "again": true}})
		await _roll(1)
		net._conds_at = -5000
		net._fight_tick()
		var said: String = "; ".join(Reminders.of(net, net.my_entry(), true).map(func(x): return str(x.long)))
		ok("a dragon's fear on a player, the DC %s: their reminder %s" % (["hidden", "has the save without it"] if hide else ["shown", "has it"]), said.contains("A WIS save%s, as the turn ends" % ("" if hide else ", DC 19")) and said.contains("19") != hide, [said, net.my_entry()])
	if root.has_node("HitCards"):
		root.get_node("HitCards").queue_free()
	await _frames()

# ---------- a bard's Countercharm ----------

func _peer(charm: int) -> Dictionary:
	return {"state": "in", "char": "Lyra", "name": "phone", "device": "dev2", "tcp": null, "out": [], "charm": charm}

func _scare(net, id: String, more := {}) -> void:
	var h: Dictionary = {"id": id, "from": "Dragon", "to_dev": net.my_id(), "to": "Eri", "attack": "Frightful Presence", "dmg": 0, "type": "", "save_ab": "wis", "dc": 12, "save_only": true, "half": false, "cond_fail": "Frightened"}.merged(more, true)
	net.log_put(h.merged({"k": "hit"}))
	net._hit_in(h)

func _charm_btn() -> Control:
	return root.find_child("Again_charm", true, false)

func _charm_24() -> void:
	var net = _host()
	net.ch = hero("Fighter", 5, [], "2024", {"maps": net.ch.maps})
	net.fight.list[0].dev = net.my_id()
	net.fight.list[2].name = "Lyra"
	net._hits = {}
	var toks: Array = net.ch.maps[0].tokens
	toks[0].owner = net.my_id()
	toks.append({"id": "holt", "name": "Lyra", "owner": "dev2", "c": 10, "r": 16})
	net.peers = {2: _peer(24)}
	_scare(net, "c1")
	await _roll(3)
	ok("failed against Frightened, a 2024 bard 30 ft away: the row offers Countercharm, whose reaction it is", _charm_btn() != null and _labels(root).any(func(x): return x.text.contains("Lyra's reaction, if they say yes")), _labels(root).map(func(x): return x.text))
	tap(_up(_charm_btn()))
	await _frames(10)
	var e: Dictionary = net.log_entry("c1")
	ok("…the whole save again with advantage: two new d20s, the higher one", str(e.get("save_said", net.combat_log)).contains("Countercharm: a new roll with advantage"), e)
	var got: Array = net.peers[2].out.map(func(b): return b.get_string_from_utf8()).filter(func(x): return x.contains('"t":"charm"'))
	ok("…and Lyra's phone is told, once", got.size() == 1 and got[0].contains("Eri"), got)
	for x in [["35 ft away", func(): toks[-1].r = 17], ["with the reaction spent", func(): net.fight.list[2]["reacted"] = true], ["down or Incapacitated (her phone says so)", func(): net.peers[2].charm = 0], ["a save against Prone", func(): pass]]:
		toks[-1].r = 16
		net.fight.list[2].erase("reacted")
		net.peers[2].charm = 24
		x[1].call()
		_scare(net, "c-" + x[0], {"cond_fail": "Prone"} if x[0].ends_with("Prone") else {})
		await _roll(3)
		ok("…not offered: " + x[0], _charm_btn() == null)
	# Two rolls of one dragon's: the reaction gone meanwhile.
	net.peers[2].charm = 24
	var q := {"kind": "save", "d": 3, "dice": [3, 9], "mode": "dis", "bonus": 0, "plus": [], "dc": 12, "title": "WIS save", "notes": [], "charm": func(): return net.charmer({"cond_fail": "Charmed"}, 24)}
	var Again = load("res://core/again.gd")
	var l: Array = Again.options(net.ch, q)
	ok("a save against Charmed too", l.size() == 1 and l[0].id == "charm", l)
	await load("res://ui/again.gd")._take(self, Themes.get_theme("obsidian"), net.ch, q, l[0], null)
	ok("a roll with disadvantage: the two cancel, one new d20", q.mode == "" and q.dice.size() == 1, q)
	net.fight.list[2]["reacted"] = true
	ok("another friend used it first: gone from this one's row", Again.options(net.ch, q.merged({"d": 3}, true)).is_empty())
	# The bard's own phone.
	net.fight.list[2].erase("reacted")
	net.peers = {}
	net.ch.features.append({"name": "Countercharm"})
	net.reaction_used = false
	ok("the bard's own failed save too", str(net.charmer({"cond_fail": "Charmed"}, 24).get("name", "")) == "Your" and net._me_now().charm == 24)
	net._combat_in("dev2", {"t": "charm", "who": "Holt", "what": "WIS save"})
	ok("a friend's use of it: the bard's reaction is spent, on every map", net.reaction_spent() and net.fight.list[0].get("reacted", false) == true and net.charmer({"cond_fail": "Charmed"}, 24).is_empty())
	Play.set_condition(net.ch, "Stunned", true)
	ok("a stunned bard has none to give", net.my_charm() == 0 and net._me_now().charm == 0, net.my_charm())
	net.peers = {2: _peer(0)}
	net._host_message(2, {"t": "me", "charm": 24})
	ok("what a bard's phone says is in the players' list", net.players().any(func(p): return int(p.get("charm", 0)) == 24), net.players())
	net.peers = {}

func _charm_14() -> void:
	var fe := {"features": [{"name": "Countercharm"}], "classes": [{"name": "Bard", "level": 6, "hitDie": 8}]}
	await at_table("2014", [], fe)
	var net = Net.get_net(self)
	net.lock_off = false
	net._guest_players = [{"id": net.my_id(), "name": "Eri"}]
	var tu = TurnUi.new()
	var acts: Array = sh.feature_acts().filter(func(x): return x.name == "Countercharm")
	ok("2014's is an action in the turn's list", acts.size() == 1 and acts[0].turn == "action", acts)
	var h := {"cond_fail": "Frightened"}
	ok("nothing before it", net.save_more("wis", h).is_empty(), net.save_more("wis", h))
	acts[0].go.call()
	ok("begun: the action is spent, and saves against Frightened have advantage, the bard's too", net.my_turn().action and net.my_charm() == 14 and net.save_more("wis", h).get("adv", []) == ["Countercharm"], net.save_more("wis", h))
	ok("…not against Prone", net.save_more("wis", {"cond_fail": "Prone"}).is_empty())
	ok("…a repeated save against being Charmed too", net.save_more("wis", {"rider": {"conds": ["Charmed"]}}).has("adv"))
	Fight.next(net.fight)
	ok("on through the others' turns", net.my_charm() == 14)
	while str(net.fight.cur) != "eri":
		Fight.next(net.fight)
	ok("…and the bard's next turn", net.my_charm() == 14 and int(net.fight.round) == 3)
	var was: Dictionary = net.fight.duplicate(true)
	Fight.next(net.fight)
	ok("over as that one ends", net.my_charm() == 0)
	net.fight = was
	ok("…on again when the DM takes that Next back", net.my_charm() == 14)
	Play.set_condition(net.ch, "Stunned", true)
	net.my_charm()
	Play.set_condition(net.ch, "Stunned", false)
	ok("Stunned ends it for good", net.my_charm() == 0 and not net.ch.state.has("charming"))
	net.turn = {}
	acts[0].go.call()
	tu.net = net
	tu.ch = net.ch
	tu.t = Themes.get_theme("obsidian")
	root.add_child(tu)
	var said: String = tu._bonus_undo("act_undo")
	ok("Not used after all: the performance is over, the action back", net.my_charm() == 0 and not net.my_turn().action and said.contains("performance"), [said, net.my_turn()])
	tu.queue_free()
	# A friend near a performing bard.
	net.ch.features = []
	net.ch.maps[0].tokens.append({"id": "holt", "name": "Lyra", "owner": "dev2", "c": 11, "r": 5})
	net._guest_players = [{"id": "dev2", "name": "Lyra", "charm": 14.0}]
	ok("a friend 30 ft away: advantage, by whom", net.save_more("wis", h).get("adv", []) == ["Lyra's Countercharm"], net.save_more("wis", h))
	Play.set_condition(net.ch, "Deafened", true)
	ok("…not Deafened: \"must be able to hear you\"", net.save_more("wis", h).is_empty())
	Play.set_condition(net.ch, "Deafened", false)
	net.ch.maps[0].tokens[-1].c = 12
	ok("…not 35 ft away", net.save_more("wis", h).is_empty())
	net._guest_players = []
	net.lock_off = true

# ---------- a Berserker's Intimidating Presence ----------

func _name_up(n: String) -> Control:
	return root.find_child(n, true, false)

func _said(words: String) -> bool:
	return root.find_children("*", "Label", true, false).any(func(x): return x.text.contains(words) and x.is_visible_in_tree())

func _turns_ui() -> Node:
	var tu = TurnUi.new()
	root.add_child(tu)
	tu.set_character(Net.get_net(self).ch, "obsidian")
	tu.active = true
	return tu

func _dread(y: String) -> void:
	var y24 := y == "2024"
	var uses := [{"id": "r0", "name": "Rage", "max": 4, "used": 0, "reset": "long"}] + ([{"id": "r1", "name": "Intimidating Presence", "max": 1, "used": 0, "reset": "long"}] if y24 else [])
	await at_table(y, [], {"features": [{"name": "Intimidating Presence"}, {"name": "Rage"}], "classes": [{"name": "Barbarian", "level": 14, "hitDie": 12}], "resources": uses,
		"abilities": {"str": {"base": 18}, "dex": {"base": 14}, "con": {"base": 12}, "cha": {"base": 14}}})
	var net = Net.get_net(self)
	net._guest_players = [{"id": "dmdev", "name": "DM", "dm": true}]
	net.lock_off = false
	var tu = _turns_ui()
	await _frames()
	var left := func(n: String) -> int: return Play.trackers(net.ch).filter(func(tr): return str(tr.name) == n).map(func(tr): return int(tr.max) - int(tr.used))[0]
	var rows: Array = tu._bonus_opts().filter(func(e): return e.name == "Intimidating Presence")
	ok(y + (": a bonus action's row" if y24 else ": no bonus action's row"), rows.size() == (1 if y24 else 0) and (not y24 or (rows[0].kind == "dread" and int(rows[0].uses.left) == 1)), rows)
	if y24:
		tu._bonus_do(rows[0], "Choose ›")
	else:
		tu._action_list()
		await _frames()
		ok("2014: a chip in the Action list", _name_up("DreadChip") != null)
		tap(_up(_name_up("DreadChip")))
	await _frames()
	var win: Node = root.get_node("ChannelDivinity")
	ok(y + ": those within 30 ft picked" + ("" if y24 else ", one"), win._picks == (["g1", "g2"] if y24 else ["g1"]) and _name_up("Far_g3") != null and _said("DC %d" % (17 if y24 else 15)), win._picks)
	tap(_name_up("Go"))
	await _frames()
	var l: Array = attacks_in(sent(net))
	ok(y + ": the DM's screen gets each one's WIS save", l.map(func(r): return str(r.to_id)) == (["g1", "g2"] if y24 else ["g1"]) and l.all(func(r): return r.save and r.save_ab == "wis" and int(r.dc) == (17 if y24 else 15) and r.cond == ["Frightened"]), l)
	ok(y + (": a minute, a save again each turn" if y24 else ": until the end of the barbarian's next turn"), (int(l[0].cond_left) == 10 and l[0].cond_again == "WIS save, DC 17") if y24 else (l[0].till == "end" and int(l[0].cond_left) == 1), l)
	if y24:
		Fight.set_cond(net.fight, "g2", "Frightened", true, 9)
		Fight.entry(net.fight, "g2")["src"] = {"Frightened": {"id": "eri"}}
		ok("2024: the bonus action, and its use", net.my_turn().bonus and not net.my_turn().action and left.call("Intimidating Presence") == 0 and left.call("Rage") == 4)
		net.turn = {}
		rows = tu._bonus_opts().filter(func(e): return e.name == "Intimidating Presence")
		ok("…used: again for a Rage, and it says so", rows[0].ok and str(rows[0].note).contains("Rage"), rows)
		tu._bonus_do(rows[0], "Choose ›")
		await _frames()
		ok("…the window too", _said("Takes a Rage: 4 of 4 left"))
		ok("…one frightened already says so, and isn't picked by itself", root.get_node("ChannelDivinity")._picks == ["g1"] and _said("· frightened"), root.get_node("ChannelDivinity")._picks)
		var head: Control = root.get_node("ChannelDivinity").find_child("Grip", true, false)
		ok("…and it fits a 360-wide phone", head.get_combined_minimum_size().x <= load("res://ui/kit.gd").pick_width(Vector2(360, 780)) - 32, head.get_combined_minimum_size().x)
		tap(_name_up("Go"))
		await _frames()
		ok("…a Rage spent", left.call("Rage") == 3 and left.call("Intimidating Presence") == 0)
		tu._bonus_undo()
		ok("Not used after all: the Rage is back, not the other", left.call("Rage") == 4 and left.call("Intimidating Presence") == 0)
		net.ch.resources[0].used = 4
		net.turn = {}
		rows = tu._bonus_opts().filter(func(e): return e.name == "Intimidating Presence")
		ok("no Rage left either: nothing to use", not rows[0].ok and Bonus.left_of(net.ch, str(ClassPlay.dread_pool(net.ch).key)) == 0, rows)
	else:
		ok("2014: the action", net.my_turn().action and not net.my_turn().bonus)
		# The next turn: g1 is Frightened, g2 saved.
		net.turn = {}
		Fight.mast_put(net.fight, "g1", {"p": "Held", "cond": "Frightened", "by": "eri", "name": "", "uid": "d1", "till": "end"})
		net.combat_log.append({"id": "d2", "k": "hit", "from": "Intimidating Presence (Eri)", "to_id": "g2", "by_dev": net.my_id(), "saved": true})
		tu.dread()
		await _frames()
		win = root.get_node("ChannelDivinity")
		ok("…on the next turn: the one frightened goes on, no save; one that saved is safe for 24 hours", win._picks == ["g1"] and _said("frightened") and _said("saved") and _name_up("Foe_g2") == null and _said("Keep up the fear"))
		tap(_name_up("Go"))
		await _frames()
		l = attacks_in(sent(net))
		ok("…kept up: sent with no save", l.size() == 1 and l[0].to_id == "g1" and not l[0].has("save") and l[0].fate.hit == true and l[0].till == "end", l)
	tu.queue_free()
	net.lock_off = true
	net._guest_players = []
	await _frames()

# On the DM's device.
func _dread_dm() -> void:
	sh.free()
	sh = null
	var net = _host()
	var th := Themes.get_theme("obsidian")
	var tu := Turns.new()
	tu.net = net
	tu.t = th
	root.add_child(tu)
	var scared := func() -> bool: return not Fight._cond_of(Fight.entry(net.fight, "g1"), "Frightened").is_empty()
	var send := func(y: String, more := false, dc := 40):
		var b := hero("Barbarian", 14, [], y)
		HitCard.player_attack(self, th, ClassPlay.dread_message(b, "Eri", {"id": "g1", "name": "Goblin"}, more).merged({"dev": "dev1"} if more else {"dev": "dev1", "dc": dc}, true), net)
	# 2014: until the end of Eri's next turn, and a turn more for an action.
	send.call("2014")
	ok("2014, failed: Frightened of Eri", scared.call() and str(U.dg(Fight.hold(Fight.entry(net.fight, "g1"), "Frightened"), "src").get("id", "")) == "eri", Fight.entry(net.fight, "g1"))
	_turn_of(net, "eri")
	ok("…still on Eri's next turn", scared.call())
	send.call("2014", true)
	net.fight_op({"op": "next"})
	ok("…kept up with that turn's action: on past its end", scared.call(), Fight.entry(net.fight, "g1"))
	_turn_of(net, "eri")
	ok("…to the end of the one after", scared.call())
	net.fight_op({"op": "next"})
	ok("…and over then", not scared.call(), Fight.entry(net.fight, "g1"))
	send.call("2014")
	var card: Control = root.get_node("HitCards/Box").get_child(-1)
	HitCard._dm_apply(self, th, net, card.get_meta("s"), card, 1)
	ok("saved: nothing", not scared.call())
	# 2024: the save again as each of its turns ends.
	net.fight = fight3()
	send.call("2024")
	var fears := func() -> Array: return TurnDue.rows(net).filter(func(r): return r.kind == "nap")
	var c: Dictionary = Fight._cond_of(Fight.entry(net.fight, "g1"), "Frightened")
	ok("2024, failed: Frightened for a minute", scared.call() and int(c.left) == 10 and fears.call().is_empty(), c)
	_turn_of(net, "g1")
	var l: Array = fears.call()
	ok("on its turn, the save again is a line with its button", l.size() == 1 and str(l[0].text).contains("WIS save, DC ") and l[0].at == "end", l)
	ok("…and its card says so", Reminders.of(net, Fight.entry(net.fight, "g1")).any(func(x): return str(x.long).contains("as the turn ends, ends it")))
	TurnDueUi._napped(tu, net, l[0].merged({"dc": 40}, true), {"mode": 0, "sure": 0}, 3, 0)
	ok("failed: it goes on, and says so", scared.call() and str(fears.call()[0].did.t).ends_with("still Frightened"), fears.call())
	_turn_of(net, "g1")
	ok("…asked again on its next turn", fears.call().size() == 1 and not fears.call()[0].has("did"), fears.call())
	TurnDueUi._napped(tu, net, fears.call()[0].merged({"dc": 1}, true), {"mode": 0, "sure": 0}, 19, 0)
	ok("made: it's over", not scared.call() and str(fears.call()[0].did.t).ends_with("it's over"), fears.call())
	TurnDueUi.undo(tu, fears.call()[0])
	c = Fight._cond_of(Fight.entry(net.fight, "g1"), "Frightened")
	ok("…undone: Frightened of Eri again, for the rounds it had, to roll again", scared.call() and int(c.get("left", 0)) == 9 and str(c.get("again", "")) != "" and str(U.dg(Fight.hold(Fight.entry(net.fight, "g1"), "Frightened"), "src").get("id", "")) == "eri" and not fears.call()[0].has("did"), c)
	# Just after its own turn, and during it.
	net.fight = fight3()
	_turn_of(net, "g1")
	net.fight_op({"op": "next"})
	send.call("2024")
	ok("frightened just after its own turn: that turn's end asks nothing", scared.call() and fears.call().is_empty(), fears.call())
	_turn_of(net, "g1")
	ok("…its next one does", fears.call().size() == 1)
	net.fight = fight3()
	_turn_of(net, "g1")
	send.call("2024")
	net.fight_op({"op": "next"})
	ok("frightened during its turn: that turn's end does too", fears.call().size() == 1 and fears.call()[0].get("late", false) == true, fears.call())
	# Used on it twice (a Rage for the second), and Undo once the card says it saved.
	net.fight = fight3()
	send.call("2024")
	send.call("2024")
	_turn_of(net, "g1")
	ok("used on it twice: one save", Fight.holds_of(Fight.entry(net.fight, "g1"), "Frightened").size() == 2 and fears.call().size() == 1, Fight.entry(net.fight, "g1"))
	TurnDueUi._napped(tu, net, fears.call()[0].merged({"dc": 1}, true), {"mode": 0, "sure": 0}, 19, 0)
	ok("…made: not Frightened any more", not scared.call(), Fight.entry(net.fight, "g1"))
	net.fight = fight3()
	send.call("2024")
	_turn_of(net, "g1")
	TurnDueUi._napped(tu, net, fears.call()[0].merged({"dc": 1}, true), {"mode": 0, "sure": 0}, 19, 0)
	card = root.get_node("HitCards/Box").get_child(-1)
	HitCard._dm_apply(self, th, net, card.get_meta("s"), card, 1)
	TurnDueUi.undo(tu, fears.call()[0])
	ok("the first save called made, then the second one's Undo: still not Frightened", not scared.call(), Fight.entry(net.fight, "g1"))
	for x in root.get_node("HitCards/Box").get_children():
		x.free()
	tu.queue_free()
	await _frames()

# ---------- 2024's Instinctive Pounce ----------

func _pounce(y: String) -> void:
	await at_table(y, [], {"features": [{"name": "Rage"}, {"name": "Instinctive Pounce"}], "classes": [{"name": "Barbarian", "level": 7, "hitDie": 12}],
		"resources": [{"id": "r0", "name": "Rage", "max": 4, "used": 0, "reset": "long"}]})
	var net = Net.get_net(self)
	net.lock_off = false
	var tu = _turns_ui()
	await _frames()
	var left := func() -> int: return int(TurnUi.move_left(net.my_turn(), tu._turn_kit(), net.ch)[0])
	var was: int = left.call()
	net.my_turn()["moved"] = was
	var e: Dictionary = tu._bonus_opts().filter(func(x): return x.name == "Rage")[0]
	tu._bonus_do(e, "Use")
	await _frames()
	if y == "2014":
		ok("2014: Rage gives no feet", left.call() == 0, left.call())
	else:
		ok("2024: all walked, Rage gives half the Speed more", was == 30 and left.call() == 15, [was, left.call()])
		ok("…which still provoke opportunity attacks", net.free_walk_ft() == 0)
		tu._bonus_undo()
		ok("…gone with Not used after all", left.call() == 0 and not Effects.is_on(net.ch, "Rage"), left.call())
		net.my_turn()["bonus"] = false
		Effects.set_on(net.ch, "Rage", true)
		tu._bonus_do(tu._bonus_opts().filter(func(x): return x.name == "Rage")[0], "Keep raging")
		ok("…none for keeping it going", left.call() == 0, left.call())
	tu.queue_free()
	net.lock_off = true
	await _frames()

# ---------- 2014's Stonecunning and Artificer's Lore ----------

func _lore() -> void:
	var Again = load("res://core/again.gd")
	var dwarf := func(prof: String, y := "2014", n := "Stonecunning") -> Dictionary: return hero("Fighter", 5, [], y, {"features": [{"name": n}], "modifiers": [{"type": prof, "subType": "history"}] if prof != "" else []})
	var q := {"kind": "check", "title": "History check", "d": 8, "bonus": 0, "plus": []}
	var add := func(c: Dictionary, more := {}) -> Array: return Again.options(c, q.merged(more, true)).map(func(o): return [o.id, o.die])
	ok("Stonecunning on a History check: twice the proficiency bonus in all", add.call(dwarf.call("")) == [["Stonecunning", 6]] and add.call(dwarf.call("proficiency")) == [["Stonecunning", 3]] and add.call(dwarf.call("expertise")).is_empty(),
		[add.call(dwarf.call("")), add.call(dwarf.call("proficiency")), add.call(dwarf.call("expertise"))])
	ok("Artificer's Lore the same, D&D Beyond's apostrophe too", add.call(dwarf.call("", "2014", "Artificer’s Lore")) == [["Artificer's Lore", 6]])
	ok("not on Arcana, a save, nor by the 2024 rules (another trait)", add.call(dwarf.call(""), {"title": "Arcana check"}).is_empty() and add.call(dwarf.call(""), {"kind": "save"}).is_empty() and add.call(dwarf.call("", "2024")).is_empty())
	await at_table("2014", [], {"features": [{"name": "Stonecunning"}]})
	sh._roll_check("History check", 0, "check", "int", {})
	await _frames(12)
	ok("on the sheet's roll: the row says what it's for", _said("only if it's about where stonework comes from") and _name_up("Again_Stonecunning") != null)
	tap(_up(_name_up("Again_Stonecunning")))
	await _frames(12)
	var said: Array = Net.get_net(self).combat_log.filter(func(e): return str(e.get("k", "")) == "check")
	ok("…added, with no die to roll", said.size() == 1 and str(said[0].rolls).contains("+ 8 Stonecunning"), said)
	# The DM's call, with a DC it can still make.
	var ask = load("res://ui/check_ask.gd").new()
	var got := []
	var call := {"skill": "history", "ab": "int", "dc": 15}
	root.add_child(ask.setup_check(Themes.get_theme("obsidian"), sh.ch, call, load("res://core/check_call.gd").rolls_with(sh.ch, call)))
	ask.done.connect(func(r): got.append(r))
	ask._finish({"n": 4, "app": true})
	await _frames(6)
	tap(_up(_name_up("Again_Stonecunning")))
	await _frames(12)
	ok("…on the DM's check too: a failed 4 + 4 is made with 8 more", got.size() == 1 and got[0].get("plus", []) == [[8, "Stonecunning"]], got)

# ---------- Enhance Ability's others, Dispel Magic and its caster, Vampiric Touch taken back ----------

func _relayed(l: Array, t: String) -> Array:
	return l.filter(func(m): return str(m.get("t", "")) == "relay" and str(m.m.get("t", "")) == t)

func _enhance(y: String) -> void:
	await at_table(y, ["Enhance Ability"])
	var net = Net.get_net(self)
	net._guest_players = [{"id": "dev2", "name": "Holt"}]
	net._out.clear()
	sh._cast(at("Enhance Ability"), 3)
	for k in 12:
		await process_frame
		for p in root.get_children():
			if p.get_script() == HealPick and not p.is_queued_for_deletion():
				p._finish({"to": p._targets.filter(func(x): return str(x.kind) == "me" or str(x.name) == "Holt")})
	var asks := [_said("which for you?"), _said("which for Holt?")]
	var tap_on := func(w: String) -> void:
		var all := root.find_children("*", "Label", true, false).filter(func(x): return x.text == w and x.is_visible_in_tree())
		if all.size():
			tap(_up(all[-1]))
		await _frames(8)
	await tap_on.call("Cat's Grace" if y == "2014" else "Dexterity")
	asks.append(_said("which for Holt?"))
	if y == "2024":
		await tap_on.call("Charisma")
	var got := _relayed(sent(net), "buff")
	var mine: Array = ItemPlay.records(net.ch).map(func(r): return str(r.get("choose", "")))
	if y == "2014":
		ok("2014 Enhance Ability on two: one effect for both, asked once", asks == [false, false, false] and mine == ["Cat's Grace"] and got.size() == 1 and got[0].m.rec.choose == "Cat's Grace", [asks, mine, got])
	else:
		ok("2024 Enhance Ability on two: an ability asked for each", asks == [true, false, true] and mine == ["Dexterity"] and got.size() == 1 and got[0].m.rec.choose == "Charisma", [asks, mine, got])
	net._buff_sent = {}

func _dispelled(y: String) -> void:
	await at_table(y, ["Bless", "Haste"])
	var net = Net.get_net(self)
	var rec := func(from: String, conc := "Haste") -> Dictionary: return {"name": "Haste", "level": 3, "by": "Eri", "from": from, "conc": conc}
	# On the one it's on: their app ends it and tells its caster's.
	ItemPlay.add_spell(net.ch, rec.call("dev2"))
	net._out.clear()
	net._dispel_in({"lv": 3}, "dev3")
	var got := _relayed(sent(net), "buff_gone")
	ok(y + " Dispel Magic ends a friend's Haste on me: their app is told", got.size() == 1 and got[0].to == "dev2" and got[0].m.spell == "Haste", got)
	ItemPlay.add_spell(net.ch, rec.call("dev2", "").merged({"name": "Longstrider", "level": 1}, true))
	net._dispel_in({"lv": 3}, "dev3")
	ok("…not for a spell nobody concentrates on", _relayed(sent(net), "buff_gone").is_empty())
	# The caster's.
	var cast_it := func(spell: String, more: String) -> void:
		net._buff_sent = {}
		Play.concentrate(net.ch, spell, "", 10)
		net.ch.state["concMore"] = more
		for d in ["dev2", "dev3"] if spell == "Bless" else ["dev2"]:
			net._buff_sent[spell] = net._buff_sent.get(spell, {}).merged({d: {}})
	net._guest_players = [{"id": "dev2", "name": "Holt"}, {"id": "dev3", "name": "Mira"}]
	cast_it.call("Haste", "")
	net._combat_in("dev2", {"t": "buff_gone", "spell": "Haste"})
	ok("…the caster stops concentrating, and hears whose it was", Play.concentration(net.ch) == "" and str(net.alert.get("text", "")).contains("Haste on Holt"), net.alert)
	cast_it.call("Bless", "")
	net._combat_in("dev2", {"t": "buff_gone", "spell": "Bless"})
	var still := Play.concentration(net.ch)
	net._combat_in("dev2", {"t": "buff_gone", "spell": "Bless"})  # (sent again: a phone back at the table)
	ok("…not while another has it still", still == "Bless" and Play.concentration(net.ch) == "Bless" and net._buff_sent.Bless.keys() == ["dev3"], net._buff_sent)
	net._combat_in("dev3", {"t": "buff_gone", "spell": "Bless"})
	ok("…only with the last one", Play.concentration(net.ch) == "")
	cast_it.call("Haste", "Haste")
	net._combat_in("dev2", {"t": "buff_gone", "spell": "Haste"})
	ok("…nor while one with no sheet here may have it", Play.concentration(net.ch) == "Haste")
	cast_it.call("Haste", "")
	net._buff_sent = {"Haste": {"dev3": {}}}
	net._combat_in("dev2", {"t": "buff_gone", "spell": "Haste"})
	ok("…nor for one it's off already (cast again on another)", Play.concentration(net.ch) == "Haste")
	cast_it.call("Haste", "")
	net._held_keep()
	net._buff_sent = {}
	var status0: String = net.status
	net.status = "At the table"
	net._combat_in("dev2", {"t": "buff_gone", "spell": "Haste"})
	net.status = status0
	ok("…told as this app is opened again: it stops all the same", Play.concentration(net.ch) == "" and not net.ch.state.has("heldOn"), net.ch.state)
	# On myself, by my own Dispel Magic or another's.
	net._buff_sent = {}
	ItemPlay.add_spell(net.ch, rec.call(""))
	net._dispel_in({"lv": 3}, "dev3")
	ok("…my own on me: I stop too", Play.concentration(net.ch) == "" and ItemPlay.records(net.ch).all(func(r): return r.get("tired", false)), [Play.concentration(net.ch), ItemPlay.records(net.ch)])  # (its lethargy stays)

	Play.concentrate(net.ch, "Haste", "", 10)
	ItemPlay.add_spell(net.ch, rec.call(""))
	await sh._stops(sh.s.spells[0].merged({"name": "Dispel Magic"}, true), {"kind": "me"}, 3)
	ok("…by my own Dispel Magic too", Play.concentration(net.ch) == "")
	# Cast on one only the DM counts.
	for x in [["npc", "Haste"], ["player", ""]]:
		await sh._buff_cast(at("Haste"), sh.s.spells[at("Haste")], 3, {"targets": [{"kind": x[0], "id": "dev2", "name": "Holt"}]})
		ok("…cast on a %s: %s" % [x[0], "kept that one with no sheet has it" if x[1] != "" else "nothing kept"], str(net.ch.state.get("concMore", "-")) == x[1], net.ch.state.get("concMore", "-"))
	net._buff_sent = {}

func _drained(y: String) -> void:
	await at_table(y, ["Vampiric Touch"])
	var net = Net.get_net(self)
	var st: Dictionary = net.ch.state
	var hp := func() -> int: return int(Play.hit_state(net.ch).hp)
	var most: int = Play.hit_state(net.ch).max
	var line := func(id: String, more: Dictionary) -> void:
		net._log_merge({"id": id, "k": "hit", "from": "Vampiric Touch (Eri)", "to": "Goblin", "by_dev": net.device_id(), "miss": false, "undone": false}.merged(more, true))
		await _frames(4)
	var hit := func(id: String) -> void:
		await line.call(id, {"taken": 12})
		await sh._drain_ask({"name": "Vampiric Touch", "own": 10, "all": 10, "line": id})
	st["damage"] = 20
	await hit.call("v1")
	ok(y + " Vampiric Touch: 12 dealt, 6 back", hp.call() == most - 14, hp.call())
	st["damage"] = 17  # (3 more taken in between)
	await line.call("v1", {"miss": true, "taken": 0})
	ok("…the DM calls it a miss: those 6 go, what came since stays", hp.call() == most - 23, hp.call())
	await line.call("v1", {"miss": true, "taken": 0})
	ok("…once", hp.call() == most - 23, hp.call())
	await line.call("v1", {"miss": false, "taken": 12})
	ok("…a hit after all: they're back", hp.call() == most - 17, hp.call())
	await line.call("v1", {"taken": 6})
	ok("…halved by the DM: 3 of them", hp.call() == most - 20, hp.call())
	net.ch.state = JSON.parse_string(JSON.stringify(st))  # the app closed and opened, the sheet too
	st = net.ch.state
	sh.free()
	sh = null
	await line.call("v1", {"undone": true})
	ok("…undone with no sheet open, after a restart: all of them", hp.call() == most - 23, hp.call())
	sh = load("res://ui/sheet.gd").new().setup(net.ch)
	root.add_child(sh)
	await _frames()
	st["damage"] = 2
	await hit.call("v2")
	await line.call("v2", {"undone": true})
	ok("…only what it healed: 2 of 6", hp.call() == most - 2, hp.call())
	st["damage"] = most - 1
	await hit.call("v3")
	st["damage"] = most - 4
	await line.call("v3", {"undone": true})
	ok("…down without it", hp.call() == 0 and Play.has_condition(net.ch, "Unconscious"), hp.call())
	Play.heal(net.ch, 10)
	await hit.call("v4")
	Play.long_rest(net.ch)
	await line.call("v4", {"undone": true})
	ok("…nothing goes after a rest", hp.call() == most, hp.call())
	# Among the hits taken (a review, 2026-12-26). 5 HP, healed 6, hit for 14.
	var goblin := func(id: String, n: int) -> void:
		net.log_put({"id": id, "k": "hit", "to_dev": net.my_id(), "dmg": n, "at": 1.0})
		net.take_hit({"id": id, "from": "Goblin", "to": "Eri", "attack": "Scimitar", "dmg": n, "type": "Slashing"})
		await _frames(2)
	Play.heal(net.ch, 200)
	st = net.ch.state
	st["damage"] = most - 5
	await hit.call("v5")
	await goblin.call("k1", 14)
	ok("5 HP, 6 back, then 14 taken: down", hp.call() == 0, hp.call())
	await line.call("v5", {"miss": true, "taken": 0})
	await line.call("v5", {"miss": false, "taken": 12})
	ok("…a miss, then a hit after all: still down, the healing came first", hp.call() == 0 and Play.has_condition(net.ch, "Unconscious"), hp.call())
	await line.call("v5", {"taken": 24})
	ok("…12 back, it turns out: 5 + 12 − 14, up with 3", hp.call() == 3 and not Play.has_condition(net.ch, "Unconscious"), [hp.call(), Play.conditions(net.ch)])
	await line.call("v5", {"taken": 12})
	ok("…and down again without", hp.call() == 0 and Play.has_condition(net.ch, "Unconscious"), hp.call())
	Play.heal(net.ch, 200)
	st["damage"] = 0
	await goblin.call("k2", 10)
	await hit.call("v6")
	net._fix("k2", -1, "Undo")
	ok("hit for 10, 6 back, that hit undone: no more than all", hp.call() == most, hp.call())
	ok("…with no line in History for the healing", net.combat_log.all(func(e): return not str(e.get("id", "")).begins_with("heal:")))
	await line.call("v6", {"miss": true, "taken": 0})
	ok("…and the Touch a miss: still all of them", hp.call() == most, hp.call())
	# The DM's change came while this phone was away: with the whole History, as it's back.
	st["damage"] = 20
	await hit.call("v7")
	var role0 = net.role
	net.role = "guest"
	net._guest_message({"t": "log_all", "list": net.combat_log.map(func(e): return e.duplicate() if str(e.id) != "v7" else e.merged({"undone": true}, true))})
	net.role = role0
	ok("undone while this phone was away: back at the table, those 6 go", hp.call() == most - 20, hp.call())
	# An app opened again knows no hits.
	st["damage"] = most - 5
	await hit.call("v8")
	st["damage"] = most
	Play.back_down(net.ch)
	net._hits = {}
	await line.call("v8", {"miss": true, "taken": 0})
	await line.call("v8", {"miss": false, "taken": 12})
	ok("after a restart, down since: a changed call doesn't stand them up", hp.call() == 0, hp.call())
	Play.heal(net.ch, 200)
	st["damage"] = most - 5
	await hit.call("v9")
	st["damage"] = most - 4
	net._hits = {}
	await line.call("v9", {"miss": true, "taken": 0})
	var low: int = hp.call()
	await line.call("v9", {"miss": false, "taken": 12})
	ok("…down by the change itself: up again with what they had", low == 0 and hp.call() == 4, [low, hp.call()])
