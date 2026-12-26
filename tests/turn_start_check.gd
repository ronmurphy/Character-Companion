# What happens by itself as a turn starts or ends (core/turn_harm.gd, core/turn_due.gd, ui/turn_due.gd; the user's pick,
# 2026-12-25: "one line, one button"): Burning, a fire aura, a barbed hide, Regeneration, being swallowed, an infernal
# wound, both years. The words read; the DM's lines and buttons; the player's own; what Back and an Undo do to them.
# With tests/gear_in_use_check.gd's table and helpers. Through tests/all.sh (turn_start): its own settings. -- OUT_DIR
extends "res://tests/gear_in_use_check.gd"

const TurnHarm := preload("res://core/turn_harm.gd")
const TurnDue := preload("res://core/turn_due.gd")
const TurnDueUi := preload("res://ui/turn_due.gd")
const MS := preload("res://core/monster_saves.gd")
const EVERY := 154

var net = null
var ui = null
var mv = null
var me := {}

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	out = args[0] if args.size() else "/tmp"
	net = Net.get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.save_cb = func(): pass
	_words()
	_records()
	await _burning_foe()
	await _flask()
	await _troll()
	await _auras()
	await _swallowed()
	await _late()
	await _mine("2014")
	await _mine("2024")
	await _my_wounds()
	await _throws()
	await _review()
	await _review_mine()
	if ran != EVERY:
		print("FAIL %d checks ran, not %d: one crashed on the way (or EVERY is old)" % [ran, EVERY])
		failed += 1
	print("turn_start: %d failed" % failed)
	quit(1 if failed else 0)

static func st(art: String, y: String) -> Dictionary:
	return Monsters.stats(art, y)

static func act(art: String, y: String, n: String) -> Dictionary:
	for sec in ["actions", "bonus"]:
		for a in (st(art, y).get(sec, []) if st(art, y).get(sec) is Array else []):
			if str(a.name).begins_with(n):
				return a
	return {}

# ---------- the words ----------

func _words() -> void:
	var r4 := TurnHarm.regen(st("troll", "2014"))
	var r24 := TurnHarm.regen(st("troll", "2024"))
	ok("a troll's Regeneration: 10 (2014) or 15 (2024), at 0 too, stopped by acid or fire", int(r4.get("n", 0)) == 10 and int(r24.get("n", 0)) == 15 and r4.zero and r24.zero and r4.stop == ["acid", "fire"] and r24.stop == ["acid", "fire"], [r4, r24])
	ok("…a goblin has none", TurnHarm.regen(st("goblin", "2014")).is_empty())
	ok("…what stops it: the type's own word, in a mixed hit too", TurnHarm.stops(st("troll", "2014"), "Fire") and TurnHarm.stops(st("troll", "2014"), "slashing and acid") and not TurnHarm.stops(st("troll", "2014"), "cold"))
	var a4 := TurnHarm.aura(st("balor", "2014"))
	var a24 := TurnHarm.aura(st("fire-elemental", "2024"))
	ok("a balor's Fire Aura, 2014: as its turn starts, 5 ft, 3d6", [a4.get("at"), a4.get("feet"), a4.get("dice"), a4.get("burns")] == ["start", 5, "3d6", false], a4)
	ok("a fire elemental's, 2024: as it ends, 10 ft, 1d10, and they burn", [a24.get("at"), a24.get("feet"), a24.get("dice"), a24.get("burns")] == ["end", 10, "1d10", true], a24)
	ok("an azer sentinel's: only whom it chooses", TurnHarm.aura(st("azer-sentinel", "2024")).get("choice") == true)
	var b4 := TurnHarm.barbs(st("barbed-devil", "2014"))
	var b24 := TurnHarm.barbs(st("barbed-devil", "2024"))
	ok("a barbed hide: whoever holds it; 2024, whom it holds too", b4.get("dice") == "1d10" and b4.held == false and b24.held == true, [b4, b24])
	var l := func(art: String, y: String, n: String) -> Array:
		var h := TurnHarm.lasting(act(art, y, n))
		return [h.get("dice"), h.get("type"), h.get("at"), h.get("whose"), h.get("tie")]
	ok("a fire elemental's touch, 2014: 1d10 fire, Burning", l.call("fire-elemental", "2014", "Touch") == ["1d10", "fire", "start", "own", "Burning"], l.call("fire-elemental", "2014", "Touch"))
	ok("…2024: Burning's own 1d4", l.call("fire-elemental", "2024", "Burn") == ["1d4", "fire", "start", "own", "Burning"], l.call("fire-elemental", "2024", "Burn"))
	ok("a giant toad's Swallow: as the toad's turn starts (2014) or ends (2024)", l.call("giant-toad", "2014", "Swallow") == ["3d6", "acid", "start", "mon", "Swallowed"] and l.call("giant-toad", "2024", "Swallow") == ["3d6", "acid", "end", "mon", "Swallowed"], [l.call("giant-toad", "2014", "Swallow"), l.call("giant-toad", "2024", "Swallow")])
	ok("a pit fiend's poison: while Poisoned, both years", l.call("pit-fiend", "2014", "Bite") == ["6d6", "poison", "start", "own", "Poisoned"] and l.call("pit-fiend", "2024", "Bite") == ["6d6", "poison", "start", "own", "Poisoned"])
	var w4 := TurnHarm.lasting(act("bearded-devil", "2014", "Glaive"))
	var w24 := TurnHarm.lasting(act("bearded-devil", "2024", "Infernal"))
	ok("an infernal wound: hit points lost, no type; 2014's grows, 2024's closes after a minute", [w4.dice, w4.type, w4.tie] == ["1d10", "", "Infernal Wound"] and w4.get("grows") == true and not w4.has("left") and int(w24.get("left", 0)) == 10 and not w24.has("grows"), [w4, w24])
	ok("a stirge drains as its own turn starts", l.call("stirge", "2014", "Blood") == ["1d4+3", "", "start", "mon", "Attached"] and l.call("stirge", "2024", "Proboscis") == ["2d4", "necrotic", "start", "mon", "Attached"], [l.call("stirge", "2014", "Blood"), l.call("stirge", "2024", "Proboscis")])
	ok("a longsword and a wolf's bite do nothing later", TurnHarm.lasting(act("wolf", "2014", "Bite")).is_empty() and TurnHarm.lasting(act("hobgoblin", "2014", "Longsword")).is_empty())
	var rec := MS.read(act("pit-fiend", "2014", "Bite"))
	ok("it goes with the bite's save, over the air too", rec.get("harm", {}).get("dice") == "6d6" and MS.wire(rec).rider.get("harm", {}).get("tie") == "Poisoned", rec)

func _records() -> void:
	ok("a record from another device: only what it may hold", TurnHarm.clean({"dice": "1d4; rm", "tie": "Burning"}).is_empty() and TurnHarm.clean("x").is_empty() and not TurnHarm.clean({"dice": "1d4", "evil": 1}).has("evil"))
	var e := {}
	TurnHarm.put(e, TurnHarm.burning("2024").merged({"uid": "a"}))
	TurnHarm.put(e, TurnHarm.burning("2024").merged({"uid": "b"}))
	ok("burning twice is burning once", e.harm.size() == 1)
	TurnHarm.put(e, TurnHarm.lasting(act("fire-elemental", "2014", "Touch")).merged({"uid": "c"}))
	TurnHarm.put(e, TurnHarm.burning("2014").merged({"uid": "d"}))
	ok("…the hotter fire stays", e.harm.size() == 1 and e.harm[0].dice == "1d10", e.harm)
	TurnHarm.off(e, "Burning")
	ok("…put out: nothing left on it", not e.has("harm"))
	var w := TurnHarm.lasting(act("bearded-devil", "2014", "Glaive")).merged({"from_id": "d1"})
	for u in ["h1", "h2", "h3"]:
		TurnHarm.put(e, w.merged({"uid": u}))
	ok("2014's infernal wound: three hits, 3d10", e.harm.size() == 1 and e.harm[0].dice == "3d10", e.harm)
	TurnHarm.off(e, "", "h2")
	ok("…one of them undone: 2d10", e.harm[0].dice == "2d10", e.harm)

# ---------- the DM's device ----------

# The DM's map with these on it, and the turn order over it. They're all in the fight, round 1, Eri's turn.
func _foes(them: Array) -> Array:
	var t: Array = await _dm_table(net, them)
	mv = t[0]
	net.turn = {}
	net.fight.list = net.fight.list.slice(0, 1)
	var n := 0
	for x in them:
		n += 1
		net.fight.list.append({"id": x[0], "name": x[1], "dev": str(x[3].get("dev", "")) if x.size() > 3 else "", "art": x[2], "init": 10 - n, "d": 1, "tie": 1, "conds": []})
	net.fight.list[0].init = 20
	net.fight.cur = "eri"
	ui = load("res://ui/turn_ui.gd").new()
	root.add_child(ui)
	ui.set_character(net.ch, "obsidian")
	ui.net = net
	await _frames()
	return t[1]

func _dm_done() -> void:
	ui.queue_free()
	await _dm_leave(net, mv)

func _next() -> void:
	net.fight_op({"op": "next"})

# On to that one's turn, by Next.
func _to(id: String) -> void:
	for i in 12:
		_next()
		if str(net.fight.cur) == id:
			return

func _rows(kind := "") -> Array:
	return TurnDue.rows(net).filter(func(r): return kind == "" or r.kind == kind)

# One of a line's buttons, by its name, tapped, till its dice are done.
func _tap(r: Dictionary, n: String) -> bool:
	var v: Control = TurnDueUi.lines(ui, [r])
	root.add_child(v)
	var c: Node = v.find_child(n, true, false)
	if c != null:
		tap(_up(c))
	for i in 400:
		await process_frame
		if i > 3 and TurnDueUi._busy.is_empty():
			break
	v.queue_free()
	return c != null

func _said(r: Dictionary) -> String:
	var v: Control = TurnDueUi.lines(ui, [r])
	var s := " / ".join(v.find_children("*", "Label", true, false).map(func(l): return l.text))
	v.free()
	return s

func _tok(id: String) -> Dictionary:
	return net.table_token(id)

func _burning_foe() -> void:
	var toks: Array = await _foes([["g1", "Goblin", "goblin"], ["g2", "Grik", "goblin"], ["fe", "Flame", "fire-elemental", {"ed": "2014"}]])
	ok("nothing due: no lines", _rows().is_empty() and TurnDueUi.lines(ui, []) == null)
	net.harm_put("g1", TurnHarm.burning("2024"), "u1")
	ok("a goblin set alight: on its fight entry, and nothing due on Eri's turn", TurnHarm.words(Fight.entry(net.fight, "g1")) == ["Burning"] and _rows().is_empty(), Fight.entry(net.fight, "g1"))
	_to("g1")
	var r: Array = _rows()
	ok("its turn: one line, \"Goblin is burning: 1d4 fire damage now.\", with Roll and Put it out", r.size() == 1 and _said(r[0]).begins_with("Goblin is burning: 1d4 fire damage now.") and _said(r[0]).contains("Roll 1d4") and _said(r[0]).contains("Put it out · its action, Prone"), r.map(_said))
	var strip: Control = ui._reminder_lines(net.my_fight().list[1])
	ok("…in the turn order", strip != null and strip.find_child("Due_harm", true, false) != null)
	if strip != null:
		strip.free()
	ok("…the button's there", await _tap(r[0], "DueRoll"))
	var hp := int(_tok("g1").hp)
	ok("rolled: 1 to 4 off its hit points, and the line says so", hp >= 56 and hp <= 59 and _rows()[0].has("did") and _said(_rows()[0]).contains("%d fire" % (60 - hp)), [hp, _rows().map(_said)])
	await _tap(r[0], "DueRoll")
	ok("…a second tap does nothing", int(_tok("g1").hp) == hp)
	await _tap(_rows()[0], "DueUndo")
	ok("Undo: the hit points back, and it's to do again", int(_tok("g1").hp) == 60 and not _rows()[0].has("did"), [_tok("g1").hp, _rows()])
	await _tap(_rows()[0], "DueRoll")
	hp = int(_tok("g1").hp)
	_next()
	ok("the next one's turn: nothing of it", _rows().is_empty(), _rows())
	net.fight_op({"op": "undo_next"})
	ok("Back: its turn again, already done", _rows().size() == 1 and _rows()[0].has("did") and int(_tok("g1").hp) == hp, _rows())
	_to("g1")
	ok("a round later: due again", _rows().size() == 1 and not _rows()[0].has("did"))
	await _tap(_rows()[0], "DueOut")
	ok("Put it out: not burning, and Prone (2024)", not Fight.entry(net.fight, "g1").has("harm") and _conds(net, "g1") == ["Prone"] and _rows().is_empty(), Fight.entry(net.fight, "g1"))
	# Oil on it: the fire lights it, once.
	net.harm_put("g2", TurnHarm.burning("2014"), "u2")
	net.fight_op({"op": "mastery", "id": "g2", "p": "Oil", "by": "eri", "name": "Eri", "uid": "o1", "on": true})
	_to("g2")
	await _tap(_rows()[0], "DueRoll")
	hp = int(_tok("g2").hp)
	ok("oil on it: 5 more, once", hp >= 51 and hp <= 54 and Fight.mast_by(Fight.entry(net.fight, "g2"), "Oil").is_empty(), [hp, Fight.entry(net.fight, "g2")])
	await _tap(_rows()[0], "DueUndo")
	ok("…Undo: the oil's back too", int(_tok("g2").hp) == 60 and Fight.mast_by(Fight.entry(net.fight, "g2"), "Oil") == ["Eri"], Fight.entry(net.fight, "g2"))
	net.harm_put("fe", TurnHarm.burning("2014"), "u3")
	_to("fe")
	await _tap(_rows("harm")[0], "DueRoll")
	ok("a fire elemental that burns takes nothing, and the line says why", int(_tok("fe").hp) == 60 and _said(_rows("harm")[0]).to_lower().contains("immune"), _rows("harm").map(_said))
	# The DM's own chip, in the conditions list.
	var chips: Array = ui._harm_chips(Fight.entry(net.fight, "g1"))
	ok("the conditions list has Burning to put on by hand", chips.size() == 1 and str(chips[0].name) == "Harm_Burning")
	for c in chips:
		c.free()
	await _dm_done()

func _flask() -> void:
	await _foes([["g1", "Goblin", "goblin"], ["g2", "Grik", "goblin"]])
	var f14 := {"attack": "Alchemist's Fire", "dmg": 0, "type": ""}.merged(GearUse.on_hit("alchemist's fire", false))
	var s := _hit(net, f14.merged({"to_id": "g1", "roll": 18}))
	ok("2014's Alchemist's Fire that hits: no damage yet, and it burns", int(_tok("g1").hp) == 60 and TurnHarm.words(Fight.entry(net.fight, "g1")) == ["Burning"] and str(s.mast_line).begins_with("Burning: 1d4 fire"), [_tok("g1").hp, s.get("mast_line")])
	ok("…put out by a DC 10 DEX check", str(Fight.entry(net.fight, "g1").harm[0].out) == "dex10")
	_pick(net, s, false)
	ok("…the DM says it missed: not burning", TurnHarm.words(Fight.entry(net.fight, "g1")).is_empty())
	_pick(net, s, true)
	ok("…a hit after all: burning again", TurnHarm.words(Fight.entry(net.fight, "g1")) == ["Burning"])
	_hit(net, f14.merged({"to_id": "g2", "roll": 4}))
	ok("…a miss: nothing", TurnHarm.words(Fight.entry(net.fight, "g2")).is_empty())
	var f24 := {"attack": "Alchemist's Fire", "dmg": 3, "type": "fire", "save": true, "save_ab": "dex", "half": false}.merged(GearUse.on_hit("alchemist's fire", true))
	_hit(net, f24.merged({"to_id": "g2", "dc": 1}))
	ok("2024's: a made save, nothing", int(_tok("g2").hp) == 60 and TurnHarm.words(Fight.entry(net.fight, "g2")).is_empty())
	_hit(net, f24.merged({"to_id": "g2", "dc": 40}))
	ok("…a failed one: its fire, and it burns; an action and Prone put it out", int(_tok("g2").hp) == 57 and str(Fight.entry(net.fight, "g2").get("harm", [{}])[0].get("out", "")) == "prone", [_tok("g2").hp, Fight.entry(net.fight, "g2")])
	await _dm_done()

func _troll() -> void:
	await _foes([["t", "Troll", "troll", {"ed": "2014", "hp": 40, "hp_max": 84}], ["g1", "Goblin", "goblin"]])
	_to("t")
	var r: Array = _rows("regen")
	ok("a troll's turn: Regeneration, +10 HP", r.size() == 1 and _said(r[0]).contains("it gets 10 HP back now") and _said(r[0]).contains("+10 HP") and _said(r[0]).contains("Not this turn"), r.map(_said))
	await _tap(r[0], "DueHeal")
	ok("…done: 50", int(_tok("t").hp) == 50 and _rows("regen")[0].has("did"), _tok("t").hp)
	await _tap(_rows("regen")[0], "DueUndo")
	ok("…Undo: 40 again", int(_tok("t").hp) == 40 and not _rows("regen")[0].has("did"), _tok("t").hp)
	await _tap(_rows("regen")[0], "DueSkip")
	ok("Not this turn: nothing, and said", int(_tok("t").hp) == 40 and _said(_rows("regen")[0]).contains("not this turn"))
	_next()
	var s := _hit(net, {"attack": "Fire Bolt", "spell": true, "dmg": 6, "type": "fire", "to_id": "t", "roll": 25})
	_to("t")
	ok("fire hurt it: no Regeneration this turn, and why", _rows("regen").size() == 1 and _rows("regen")[0].stopped and _said(_rows("regen")[0]).contains("it took acid or fire damage"), _rows("regen").map(_said))
	_next()
	_to("t")
	ok("…the turn after, it heals again", not _rows("regen")[0].stopped, Fight.entry(net.fight, "t").conds)
	_next()
	s = _hit(net, {"attack": "Fire Bolt", "spell": true, "dmg": 6, "type": "fire", "to_id": "t", "roll": 25})
	_pick(net, s, false)
	_to("t")
	ok("the fire missed after all: it heals", not _rows("regen")[0].stopped, Fight.entry(net.fight, "t").conds)
	# At 0.
	_next()
	_hit(net, {"attack": "Longsword", "dmg": 200, "type": "slashing", "to_id": "t", "roll": 25})
	ok("a sword takes it to 0: not dead yet, and its turn still comes", int(_tok("t").hp) == 0 and TurnDue.clings(net, "t") and not ("t" in net._down_ids()), [_tok("t").hp, net._down_ids()])
	var e: Dictionary = Fight.entry(net.fight, "t")
	var dms: bool = ui._dead(e)
	net.dm = "another"
	ok("…the DM's turn order shows no skull; a player's does, as for any other", not dms and ui._dead(e) and not net.is_dm(), [dms, ui._dead(e)])
	net.dm = ""
	_to("t")
	r = _rows("regen")
	ok("…its turn: it heals and gets up, or it's dead", str(net.fight.cur) == "t" and r.size() == 1 and _said(r[0]).contains("and gets up") and _said(r[0]).contains("It's dead"), [net.fight.cur, r.map(_said)])
	await _tap(r[0], "DueHeal")
	ok("…up again at 10", int(_tok("t").hp) == 10)
	_next()
	_hit(net, {"attack": "Fire Bolt", "spell": true, "dmg": 200, "type": "fire", "to_id": "t", "roll": 25})
	_to("t")
	r = _rows("regen")
	ok("0 by fire: its turn, it can't heal: it dies now", str(net.fight.cur) == "t" and r.size() == 1 and r[0].stopped and _said(r[0]).contains("At 0 HP, it dies now") and _said(r[0]).contains("It heals anyway"), [net.fight.cur, r.map(_said)])
	await _tap(r[0], "DueDead")
	ok("It's dead: it's down for good, and its turns are skipped", not TurnDue.clings(net, "t") and "t" in net._down_ids() and Fight.entry(net.fight, "t").get("slain") == true)
	await _tap(_rows("regen")[0], "DueUndo")
	ok("…Undo: not dead yet", TurnDue.clings(net, "t") and not Fight.entry(net.fight, "t").has("slain"))
	_next()
	ok("the DM goes on without a tap: dead, by the rule", not TurnDue.clings(net, "t") and "t" in net._down_ids(), Fight.entry(net.fight, "t"))
	net.hurt_token("t", -5, "a potion")
	net._harm_tidy()
	ok("…healed later: not \"dead\" any more", not Fight.entry(net.fight, "t").has("slain"))
	await _dm_done()

func _auras() -> void:
	await _foes([["b", "Balor", "balor", {"ed": "2014", "c": 20, "r": 20}], ["g1", "Goblin", "goblin", {"c": 23, "r": 20}], ["im", "Flame", "fire-elemental", {"c": 20, "r": 23}], ["far", "Far one", "goblin", {"c": 35, "r": 35}]])
	_to("b")
	var r: Array = _rows("area")
	ok("a balor's Fire Aura, 2014: due as its turn starts", r.size() == 1 and r[0].at == "start" and str(r[0].lead) == "Fire Aura", r)
	ok("…whoever is near, not one that fire can't hurt, nor the far one", r.size() == 1 and r[0].list.map(func(x): return x.id) == ["g1"], r[0].list if r.size() else [])
	await _tap(r[0], "DueRoll")
	var hp := int(_tok("g1").hp)
	ok("…rolled once, 3d6 off it", hp >= 42 and hp <= 57 and _said(_rows("area")[0]).contains("fire to Goblin"), [hp, _rows("area").map(_said)])
	await _tap(_rows("area")[0], "DueUndo")
	ok("…Undo", int(_tok("g1").hp) == 60)
	await _dm_done()
	await _foes([["fe", "Flame", "fire-elemental", {"c": 10, "r": 8}], ["g1", "Goblin", "goblin", {"c": 12, "r": 8}]])
	_to("fe")
	r = _rows("area")
	ok("a fire elemental's, 2024: as its turn ends; a player and a goblin near it", r.size() == 1 and r[0].at == "end" and r[0].list.filter(func(x): return x.on).size() == 2, r)
	if r.size():
		await _tap(r[0], "DueWho_eri")
		ok("…a tap leaves Eri out", TurnDueUi._ticked(ui, r[0]).map(func(x): return x.id) == ["g1"], ui._due_ticks)
		await _tap(r[0], "DueRoll")
	ok("…it burns now too", int(_tok("g1").hp) < 60 and TurnHarm.words(Fight.entry(net.fight, "g1")) == ["Burning"] and TurnHarm.words(Fight.entry(net.fight, "eri")).is_empty(), Fight.entry(net.fight, "g1"))
	await _tap(_rows("area")[0], "DueUndo")
	ok("…Undo: not burning either", int(_tok("g1").hp) == 60 and TurnHarm.words(Fight.entry(net.fight, "g1")).is_empty())
	await _dm_done()
	# A barbed devil held by a goblin.
	await _foes([["bd", "Barbed Devil", "barbed-devil", {"ed": "2014"}], ["g1", "Goblin", "goblin"]])
	_to("bd")
	ok("a barbed devil nobody holds: nothing", _rows("area").is_empty())
	net.fight_op({"op": "cond", "id": "bd", "n": "Grappled", "on": true, "left": -1, "who": "g1"})
	r = _rows("area")
	ok("…held by the goblin: 1d10 to it", r.size() == 1 and r[0].list.map(func(x): return x.id) == ["g1"], [r, Fight.entry(net.fight, "bd")])
	await _dm_done()

func _swallowed() -> void:
	for y in ["2014", "2024"]:
		await _foes([["toad", "Toad", "giant-toad", {"ed": y}], ["g1", "Goblin", "goblin"]])
		net.fight_op({"op": "cond", "id": "g1", "n": "Grappled", "on": true, "left": -1, "who": "toad"})
		_to("toad")
		var r: Array = _rows("gulp")
		ok("%s: a toad that holds a goblin can swallow it" % y, r.size() == 1 and _said(r[0]).contains("Goblin is swallowed"), _rows().map(_said))
		if r.is_empty():
			await _dm_done()
			continue
		await _tap(r[0], "DueGulp_g1")
		var c := _conds(net, "g1")
		c.sort()
		ok("…swallowed: Blinded, Restrained, the grapple over", c == ["Blinded", "Restrained"] and TurnHarm.words(Fight.entry(net.fight, "g1")) == ["Swallowed"], Fight.entry(net.fight, "g1"))
		if y == "2014":  # "at the start of each of the toad's turns": the next one, not this
			ok("…2014: nothing of its acid on the turn it's swallowed", _rows("harm").is_empty(), _rows("harm"))
			_next()
			_to("toad")
		var due := _rows("harm")
		ok("…3d6 acid as the toad's turn %s, on the toad's turn" % ("starts" if y == "2014" else "ends"), due.size() == 1 and due[0].at == ("start" if y == "2014" else "end") and _said(due[0]).contains("Goblin is inside Toad") and _said(due[0]).contains("3d6 acid"), due.map(_said))
		await _tap(due[0], "DueRoll")
		ok("…rolled: off the goblin", int(_tok("g1").hp) <= 57 and int(_tok("g1").hp) >= 42, _tok("g1").hp)
		net.hurt_token("toad", 200, "a sword")
		net._harm_tidy()
		ok("…the toad dies: out, and none of it left on", _conds(net, "g1").is_empty() and not Fight.entry(net.fight, "g1").has("harm"), Fight.entry(net.fight, "g1"))
		await _dm_done()

func _late() -> void:
	await _foes([["toad", "Toad", "giant-toad", {"ed": "2024"}], ["g1", "Goblin", "goblin"]])
	net.harm_put("g1", TurnHarm.lasting(act("giant-toad", "2024", "Swallow")), "u1", _tok("toad"))
	_to("toad")
	ok("as its turn ends: shown all turn", _rows("harm").size() == 1 and _rows("harm")[0].at == "end")
	_next()
	var r: Array = _rows("harm")
	ok("the DM went on without it: still there, \"Toad's turn is over\"", r.size() == 1 and r[0].get("late") == true and _said(r[0]).contains("Toad's turn is over.") and _said(r[0]).contains("3d6 acid damage, not rolled yet."), r.map(_said))
	await _tap(r[0], "DueRoll")
	ok("…done late", int(_tok("g1").hp) < 60 and _rows("harm")[0].has("did"))
	_next()
	ok("…and gone with the next turn", _rows("harm").is_empty(), _rows("harm"))
	await _dm_done()

# ---------- the player's own device ----------

# Eri here (this device hosts), another device the DM's.
func _hero_on(y: String, foe := ["w1", "Wolf", "wolf"]) -> void:
	me = hero("Fighter", 5, [], y)
	table_of(net, me)
	net.role = "host"
	net.dm = "dmdev"
	net.lock_off = false
	net._told = {}
	net._hits = {}
	net.fight.list = [net.fight.list[0], {"id": foe[0], "name": foe[1], "dev": "", "art": foe[2], "init": 5, "d": 5, "tie": 10, "conds": []}]
	me.maps[0].tokens[1].merge({"id": foe[0], "name": foe[1], "art": foe[2], "ed": y}, true)
	net.fight.cur = foe[0]
	var sh := _sheet_for(me)
	ui = load("res://ui/turn_ui.gd").new()
	root.add_child(ui)
	ui.set_character(me, "obsidian")
	ui.active = true
	ui.net = net
	mv = sh
	await _frames(6)

func _player_done() -> void:
	ui.queue_free()
	mv.queue_free()
	net.fight = {}
	net.role = ""
	net.dm = ""
	await _frames()

func _php() -> int:
	return int(Rules.compute(me).hitPoints.current)

func _my_turn() -> void:
	if net.fight.cur == "eri":
		net.fight.cur = net.fight.list[1].id
	net.fight.round = int(net.fight.round) + 1
	net.fight.cur = "eri"
	net.turn = {}

func _mine(y: String) -> void:
	await _hero_on(y)
	var full := _php()
	net.harm_put("eri", TurnHarm.burning(y), "u1")
	ok("%s: burning, on the monster's turn: nothing for Eri yet" % y, _rows().is_empty() and TurnHarm.words(net.my_entry()) == ["Burning"], _rows())
	_my_turn()
	var r: Array = _rows()
	ok("…her turn: \"You're burning: 1d4 fire damage now.\", Roll and I rolled", r.size() == 1 and _said(r[0]).begins_with("You're burning: 1d4 fire damage now.") and _said(r[0]).contains("Roll 1d4") and _said(r[0]).contains("I rolled"), r.map(_said))
	ok("…how it's put out", _said(r[0]).contains("Put it out · action, a DC 10 DEX check" if y == "2014" else "Put it out · action, Prone"), _said(r[0]))
	await _tap(r[0], "DueRoll")
	var lost := full - _php()
	ok("…rolled: 1 to 4 off, and the line says so", lost >= 1 and lost <= 4 and _rows()[0].has("did") and _said(_rows()[0]).contains("%d fire" % lost), [lost, _rows().map(_said)])
	ok("…a line in the history", net.combat_log.any(func(e): return str(e.get("k", "")) == "hit" and int(e.get("dmg", 0)) == lost and str(e.from) == "Burning"), net.combat_log)
	net._fix(str(_rows()[0].did.hits[0]), -1, "Undo")
	ok("…undone from the history: the hit points back, and to do again", _php() == full and not _rows()[0].has("did"), [_php(), full, _rows()])
	if y == "2024":
		await _tap(_rows()[0], "DueOut")
		ok("…Put it out: the action, Prone, not burning", Play.has_condition(me, "Prone") and not net.my_entry().has("harm") and net.my_turn().get("action", false) == true, [net.my_turn(), net.my_entry()])
	else:
		for i in 60:  # (a check that fails leaves it burning, with the action used)
			net.turn = {}
			await _tap(_rows()[0], "DueOut")
			await _frames(3)
			if _rows().is_empty():
				break
		ok("…Put it out: a check, and out in the end, not Prone", not net.my_entry().has("harm") and not Play.has_condition(me, "Prone") and net.my_turn().get("action", false) == true, [net.my_turn(), net.my_entry()])
	await _player_done()

func _my_wounds() -> void:
	# An infernal wound: hit points lost, whatever she resists.
	await _hero_on("2014", ["d1", "Bearded Devil", "bearded-devil"])
	var full := _php()
	Play.concentrate(me, "Bless")
	net.harm_put("eri", TurnHarm.lasting(act("bearded-devil", "2014", "Glaive")), "h1", net.table_token("d1"))
	_my_turn()
	var r: Array = _rows()
	ok("an infernal wound: \"you lose 1d10 hit points now\", and how it closes", r.size() == 1 and _said(r[0]).contains("you lose 1d10 hit points now") and _said(r[0]).contains("DC 12 Medicine check"), r.map(_said))
	if r.size():
		await _tap(r[0], "DueRoll")
	ok("…off her hit points", _php() < full and _php() >= full - 10, [_php(), full])
	ok("…lost, not damage: no concentration save", Play.conc_due(me).is_empty() and Play.concentration(me) == "Bless", Play.conc_due(me))
	net.harm_put("eri", TurnHarm.burning("2014"), "h9")
	ok("set alight on her own turn: it burns from the next one", not _rows().any(func(x): return x.lead == "You're burning"), _rows())
	_my_turn()
	await _tap(_rows().filter(func(x): return x.lead == "You're burning")[0], "DueRoll")
	ok("…burning is damage: one", Play.conc_due(me).size() == 1, Play.conc_due(me))
	net._fix("h1", -1, "Undo")
	net.fix_hit("h1", -1, "Undo")
	await _player_done()
	# Being inside a toad: the player's turn says what's coming; the DM does it.
	await _hero_on("2014", ["toad", "Giant Toad", "giant-toad"])
	net.harm_put("eri", TurnHarm.lasting(act("giant-toad", "2014", "Swallow")), "h2", net.table_token("toad"))
	_my_turn()
	r = _rows()
	ok("inside a toad: her turn says what's coming, with nothing to tap", r.size() == 1 and r[0].kind == "info" and _said(r[0]).contains("3d6 acid at the start of each of its turns"), r.map(_said))
	await _player_done()
	# A pit fiend's bite, its save failed: Poisoned and the 6d6 go together.
	await _hero_on("2024", ["pf", "Pit Fiend", "pit-fiend"])
	net.fight_op({"op": "cond", "id": "eri", "n": "Poisoned", "on": true, "left": -1, "uid": "b1", "who": "pf"})
	net.harm_put("eri", MS.read(act("pit-fiend", "2024", "Bite")).harm, "b1", net.table_token("pf"))
	_my_turn()
	r = _rows()
	ok("a pit fiend's poison: 6d6 as her turn starts", r.size() == 1 and _said(r[0]).contains("6d6 poison damage now"), [r.map(_said), net.my_entry()])
	net.fight_op({"op": "cond", "id": "eri", "n": "Poisoned", "on": false, "left": -1})
	net._harm_tidy()
	ok("…no longer Poisoned: over", _rows().is_empty() and not net.my_entry().has("harm"), net.my_entry())
	net.harm_put("eri", MS.read(act("pit-fiend", "2024", "Bite")).harm, "b2", net.table_token("pf"))
	ok("…immune to Poisoned: it never starts", not net.my_entry().has("harm"), net.my_entry())
	await _player_done()

# ---------- the flask, from the player's device ----------

func _throws() -> void:
	for y in ["2014", "2024"]:
		var c := hero("Fighter", 5, [{"id": "af", "name": "Alchemist's Fire (flask)", "quantity": 99}], y)
		var s: Array = await _seat(net, c)
		var op := {}
		for e in GearUse.options(c):
			op[str(e.gear.name)] = e
		var a := {}
		for i in 40:  # (a natural 1 isn't sent)
			net.turn = {}
			sent(net)
			await s[1]._gear_do(op["Alchemist's Fire"])
			var l := attacks_in(sent(net))
			if l.size():
				a = l[0]
				break
		ok("%s: a thrown Alchemist's Fire goes to the DM with Burning, %s" % [y, "its roll and no damage" if y == "2014" else "its save and its damage"],
			U.dg(a, "mastery").get("p") == "Burn" and str(a.mastery.ed) == y and (a.has("roll") and int(a.dmg) == 0 if y == "2014" else (a.get("save") == true and int(a.dmg) >= 1 and int(a.dmg) <= 4)), a)
		await _leave(net, s)

# ---------- the review of 2026-12-25: ten findings ----------

func _bolt(to: String, n: int, more := {}) -> Dictionary:
	return _hit(net, {"attack": "Fire Bolt", "spell": true, "dmg": n, "type": "fire", "to_id": to, "roll": 25}.merged(more, true))

func _sword(to: String, n: int) -> Dictionary:
	return _hit(net, {"attack": "Longsword", "dmg": n, "type": "slashing", "to_id": to, "roll": 25})

func _review() -> void:
	# 1. "The troll dies only if it starts its turn with 0 hit points and doesn't regenerate."
	await _foes([["t", "Troll", "troll", {"ed": "2014", "hp": 40, "hp_max": 84}], ["g1", "Goblin", "goblin"]])
	_bolt("t", 6)
	_to("t")
	_sword("t", 200)
	var r: Array = _rows("regen")
	ok("a troll burned before its turn drops on it: down, not dead", int(_tok("t").hp) == 0 and r.size() == 1 and not r[0].dies and _said(r[0]).contains("It's down, not dead") and not _said(r[0]).contains("It's dead"), r.map(_said))
	_next()
	ok("…Next: its turns go on", TurnDue.clings(net, "t") and not Fight.entry(net.fight, "t").has("slain"), Fight.entry(net.fight, "t"))
	_to("t")
	ok("…its next turn: it gets up", _rows("regen").size() == 1 and not _rows("regen")[0].stopped and _said(_rows("regen")[0]).contains("and gets up"), _rows("regen").map(_said))
	await _tap(_rows("regen")[0], "DueHeal")
	_next()
	net.harm_put("t", TurnHarm.burning("2014"), "b1")
	_to("t")
	await _tap(_rows("harm")[0], "DueRoll")
	ok("it burns as its turn starts: this turn's Regeneration still works, the next one's doesn't", _rows("regen").size() == 1 and not _rows("regen")[0].stopped and not Fight._cond_of(Fight.entry(net.fight, "t"), TurnDue.NO_REGEN).is_empty(), [_rows("regen").map(_said), Fight.entry(net.fight, "t")])
	await _tap(_rows("harm")[0], "DueUndo")
	ok("…the burning undone: nothing stops the next one either", Fight._cond_of(Fight.entry(net.fight, "t"), TurnDue.NO_REGEN).is_empty(), Fight.entry(net.fight, "t").conds)
	net.harm_off("t", "Burning")
	# 8. Two fires, one called a miss.
	_next()
	_tok("t")["hp"] = 60
	_bolt("t", 3)
	var two := _bolt("t", 3)
	_pick(net, two, false)
	_to("t")
	ok("two rays of fire, one called a miss: the other still stops it", _rows("regen")[0].stopped, Fight.entry(net.fight, "t"))
	# 6. Chill Touch.
	_to("eri")  # (cast on her turn: till the end of her next one)
	net.fight_op({"op": "mastery", "id": "t", "p": "NoHeal", "by": "eri", "name": "Eri", "uid": "c1", "on": true, "till": "end", "spell": "Chill Touch"})
	_to("t")
	ok("Chill Touch: no Regeneration, and why", _rows("regen").size() == 1 and _rows("regen")[0].stopped and _said(_rows("regen")[0]).contains("it can't regain hit points this turn (Chill Touch)"), [_rows("regen").map(_said), Fight.entry(net.fight, "t")])
	# 10. A flask on one that's down.
	_next()
	_sword("t", 200)
	_hit(net, {"attack": "Alchemist's Fire", "dmg": 0, "type": "", "to_id": "t", "roll": 18}.merged(GearUse.on_hit("alchemist's fire", false)))
	ok("2014's Alchemist's Fire on a troll at 0: it burns", TurnHarm.words(Fight.entry(net.fight, "t")) == ["Burning"], Fight.entry(net.fight, "t"))
	var tp = load("res://ui/target_pick.gd")
	ok("…and it's still there to aim at", TurnDue.clings(net, "t") and tp._monster(_tok("t")))
	await _dm_done()

	# 2. The DM is a guest: the host hasn't answered yet.
	await _foes([["t", "Troll", "troll", {"ed": "2014", "hp": 40, "hp_max": 84}], ["g1", "Goblin", "goblin"], ["toad", "Toad", "giant-toad", {"ed": "2014"}]])
	_to("t")
	r = _rows("regen")
	net.role = "guest"
	net._dm = net.my_id()
	sent(net)
	var ops := func(op: String) -> int: return sent(net).filter(func(m): return str(U.dg(m, "op").get("op", "")) == op).size()
	await _tap(r[0], "DueHeal")
	await _tap(r[0], "DueHeal")
	ok("a guest DM taps +10 HP twice before the host answers: once", net.is_dm() and ops.call("did") == 1 and _rows("regen")[0].has("did"), _rows("regen"))
	net.fight["did"] = {str(r[0].k): {"t": "10 HP back", "on": net._turn_key(), "hits": [], "toks": [["t", -10]]}}
	r = _rows("regen")
	ok("…the host's answer: still done", r[0].has("did") and net._did_here.is_empty())
	await _tap(r[0], "DueUndo")
	await _tap(r[0], "DueUndo")
	ok("…Undo twice: once", ops.call("did") == 1 and not _rows("regen")[0].has("did"), _rows("regen"))
	net.fight.did = {}
	net.fight.list[2]["conds"] = [{"n": "Grappled", "left": -1}]
	net.fight.list[2]["src"] = {"Grappled": {"id": "toad"}}
	net.fight.cur = "toad"
	sent(net)
	r = _rows("gulp")
	if r.size():
		await _tap(r[0], "DueGulp_g1")
		await _tap(r[0], "DueGulp_g1")
	ok("…swallowed, tapped twice: once", r.size() == 1 and ops.call("harm") == 1, r)
	net._did_here = {}
	net._tapped = {}
	net._dm = ""
	net.role = "host"
	await _dm_done()

	# 3. One player's aura hit undone.
	await _foes([["b", "Balor", "balor", {"ed": "2014", "c": 10, "r": 8}], ["g1", "Goblin", "goblin", {"c": 30, "r": 30}]])
	_to("b")
	net.log_put({"id": "a1", "k": "hit", "at": 1.0})
	net.log_put({"id": "a2", "k": "hit", "at": 1.0})
	r = _rows("area")
	ok("(an aura that reaches Eri)", r.size() == 1, r)
	net.due_did(str(r[0].k), {"t": "9 fire to Eri and Bram", "hits": ["a1", "a2"], "toks": []})
	net.log_put({"id": "a1", "undone": true})
	ok("one of two hits undone in the history: the aura isn't due again", _rows("area")[0].has("did"))
	net.log_put({"id": "a2", "undone": true})
	ok("…both: it is", not _rows("area")[0].has("did"))
	await _dm_done()

	# 4. Set alight just after its own turn, by a 2014 magmin.
	await _foes([["g1", "Goblin", "goblin"], ["mg", "Magmin", "magmin", {"ed": "2014"}]])
	_to("mg")
	net.harm_put("g1", TurnHarm.lasting(act("magmin", "2014", "Touch")), "m1", _tok("mg"))
	ok("a magmin's fire, \"at the end of each of its turns\": not overdue from the turn before", _rows("harm").is_empty(), _rows("harm").map(_said))
	_to("g1")
	ok("…due as the goblin's next turn ends", _rows("harm").size() == 1 and _rows("harm")[0].at == "end")
	_next()
	ok("…and late when the DM went on without it", _rows("harm").size() == 1 and _rows("harm")[0].get("late") == true)
	# 8. Burning from two hits; one undone. And Back.
	net.harm_put("g1", TurnHarm.burning("2014"), "f2")
	ok("a second fire: one Burning", TurnHarm.words(Fight.entry(net.fight, "g1")) == ["Burning"] and Fight.entry(net.fight, "g1").harm.size() == 1)
	net.harm_off("g1", "", "f2")
	ok("…the second called a miss: the first still burns", TurnHarm.of(Fight.entry(net.fight, "g1")).map(func(h): return [h.uid, h.dice]) == [["m1", "1d6"]], Fight.entry(net.fight, "g1"))
	net.harm_off("g1", "Burning")
	ok("…put out: not burning", not Fight.entry(net.fight, "g1").has("harm"))
	await _dm_done()
	await _foes([["g1", "Goblin", "goblin"], ["d1", "Barb", "bearded-devil", {"ed": "2024"}], ["d2", "Beard", "bearded-devil", {"ed": "2024"}]])
	# 7. 2024: one infernal wound, whoever makes it, and its minute isn't started again.
	var w24 := TurnHarm.lasting(act("bearded-devil", "2024", "Infernal"))
	net.harm_put("g1", w24, "w1", _tok("d1"))
	_to("g1")
	_next()
	net.harm_put("g1", w24, "w2", _tok("d2"))
	net.harm_put("g1", w24, "w3", _tok("d1"))
	var h: Array = TurnHarm.of(Fight.entry(net.fight, "g1"))
	ok("2024: a second infernal wound does nothing, and the minute goes on", h.size() == 1 and h[0].dice == "1d10" and int(h[0].left) == 9, h)
	net.harm_put("g1", TurnHarm.burning("2024"), "f3")
	net.fight_op({"op": "undo_next"})
	h = TurnHarm.of(Fight.entry(net.fight, "g1"))
	ok("Back: the minute's round is back, and the fire put on since stays", str(net.fight.cur) == "g1" and TurnHarm.words(Fight.entry(net.fight, "g1")) == ["Infernal Wound", "Burning"] and int(h[0].left) == 10, [net.fight.cur, h])
	await _dm_done()

	# 5. Two stirges on a goblin; 2014's lets go after 10. Hit points lost aren't damage.
	await _foes([["g1", "Goblin", "goblin"], ["s1", "Stirge 1", "stirge", {"ed": "2014"}], ["s2", "Stirge 2", "stirge", {"ed": "2014"}]])
	var drain := TurnHarm.lasting(act("stirge", "2014", "Blood"))
	ok("a stirge's own words: it lets go after 10", int(drain.get("drink", 0)) == 10 and not TurnHarm.lasting(act("stirge", "2024", "Proboscis")).has("drink"), drain)
	net.harm_put("g1", drain, "s1", _tok("s1"))
	net.harm_put("g1", drain, "s2", _tok("s2"))
	var ch: Array = ui._harm_chips(Fight.entry(net.fight, "g1"))
	ok("…two chips to take off, each with its own", ch.map(func(c): return str(c.name)).filter(func(n): return n.contains("Attached")).size() == 2, ch.map(func(c): return str(c.name)))
	for c in ch:
		c.free()
	_to("s1")
	for i in 5:
		if not _rows("harm").is_empty() and not _rows("harm")[0].has("did"):
			await _tap(_rows("harm")[0], "DueRoll")
		if int(TurnHarm.of(Fight.entry(net.fight, "g1"))[0].get("drunk", 0)) >= 10:
			break
		_next()
		_to("s1")
	h = TurnHarm.of(Fight.entry(net.fight, "g1"))
	ok("…10 drunk: the line says it lets go as this turn ends", int(h[0].drunk) >= 10 and _said(_rows("harm")[0]).contains("lets go as this turn ends") and int(_tok("g1").hp) == 60 - int(h[0].drunk), [h, _rows("harm").map(_said)])
	await _tap(_rows("harm")[0], "DueUndo")
	ok("…Undo: that drink isn't counted", int(TurnHarm.of(Fight.entry(net.fight, "g1"))[0].get("drunk", 0)) < 10, TurnHarm.of(Fight.entry(net.fight, "g1")))
	await _tap(_rows("harm")[0], "DueRoll")
	var n := int(TurnHarm.of(Fight.entry(net.fight, "g1"))[0].drunk)
	_next()
	h = TurnHarm.of(Fight.entry(net.fight, "g1"))
	ok("…Next: that one's off, the other still on", h.size() == (1 if n >= 10 else 2) and str(h[-1].uid) == "s2", [n, h])
	_tok("g1")["stone"] = "2014"
	var did := {"toks": []}
	var got := {"total": 10, "parts": [], "text": ""}
	TurnDueUi._token(net, "g1", "Blood Drain", drain, got, did)
	ok("hit points lost: nothing halves them", did.toks == [["g1", 10]], did)
	await _dm_done()

	# 9. A creature the DM hid: the history names it to nobody. And "is down", undone with the line.
	await _foes([["b", "Balor", "balor", {"ed": "2014", "c": 20, "r": 20}], ["a", "Assassin Vex", "assassin", {"c": 23, "r": 20, "hide": true}], ["g1", "Goblin", "goblin", {"c": 19, "r": 20, "hp": 1}]])
	_to("b")
	net.combat_log.clear()
	await _tap(_rows("area")[0], "DueRoll")
	var told: Array = net.combat_log.filter(func(e): return str(e).contains("Assassin Vex"))
	ok("a hidden creature by an aura: only the DM's history has it", told.size() > 0 and told.all(func(e): return e.get("dm_only", false) == true), told)
	ok("…the goblin's line is everyone's", net.combat_log.any(func(e): return str(e.get("to", "")) == "Goblin" and not e.has("dm_only")))
	ok("…and it's down", net.combat_log.any(func(e): return str(e.get("k", "")) == "down" and str(e.who) == "Goblin" and e.undone == false), net.combat_log)
	await _tap(_rows("area")[0], "DueUndo")
	ok("…Undo: not down in the history either", int(_tok("g1").hp) == 1 and net.combat_log.filter(func(e): return str(e.get("k", "")) == "down" and str(e.who) == "Goblin").all(func(e): return e.undone == true), net.combat_log)
	net.harm_put("a", TurnHarm.burning("2024"), "z1")
	ok("…burning, hidden: the DM's too", net.combat_log.filter(func(e): return str(e.get("text", "")).contains("Burning")).all(func(e): return e.get("dm_only", false) == true), net.combat_log)
	await _dm_done()

func _review_mine() -> void:
	# 7. 2014: a hit on the wounded one makes it grow, with no second save.
	await _hero_on("2014", ["d1", "Bearded Devil", "bearded-devil"])
	var goes := {"rec": MS.read(act("bearded-devil", "2014", "Glaive")), "from_id": "d1"}
	var DC = load("res://ui/dm_card.gd")
	ok("2014's glaive, nobody wounded: the save is asked", not DC._wounded(net, goes, net.my_id()))
	net.harm_put("eri", goes.rec.harm, "h1", net.table_token("d1"))
	ok("…already wounded: no save, it grows", DC._wounded(net, goes, net.my_id()) and not DC._wounded(net, goes.merged({"from_id": "d2"}, true), net.my_id()))
	net.harm_put("eri", goes.rec.harm, "h2", net.table_token("d1"))
	ok("…2d10", str(net.my_entry().harm[0].dice) == "2d10", net.my_entry())
	# Hit points lost to it: a resistance to all damage doesn't halve them.
	var full := _php()
	Play.set_condition(me, "Petrified", true)
	net.turn_harm(goes.rec.harm, 10)
	ok("…10 hit points lost while Petrified: 10", full - _php() == 10, full - _php())
	net.turn_harm(TurnHarm.burning("2014"), 10)
	ok("…10 fire damage: 5", full - _php() == 15, full - _php())
	await _player_done()
	# 10. A troll at 0 isn't dead yet: still in "Who are you attacking?", under those that are up.
	await _hero_on("2014", ["t", "Troll", "troll"])
	me.maps[0].tokens[1].merge({"hp": 0, "hp_max": 84}, true)
	var names := func() -> Array:
		var p = load("res://ui/target_pick.gd").new()
		p.setup(self, Themes.get_theme("obsidian"), "Fire Bolt", 120)
		root.add_child(p)
		var l: Array = p.find_children("*", "Label", true, false).map(func(x): return x.text)
		p.free()
		return l
	ok("a troll at 0: in the player's list, \"down\"", "Troll" in names.call() and "down" in names.call(), names.call())
	me.maps[0].tokens[1].art = "goblin"
	ok("…a goblin at 0 isn't", not "Troll" in names.call(), names.call())
	await _player_done()
	# 5. Two stirges on her: an action pulls one off.
	await _hero_on("2024", ["s1", "Stirge 1", "stirge"])
	net.fight.list.append({"id": "s2", "name": "Stirge 2", "dev": "", "art": "stirge", "init": 4, "d": 5, "tie": 10, "conds": []})
	var on := TurnHarm.lasting(act("stirge", "2024", "Proboscis"))
	net.harm_put("eri", on, "s1", {"id": "s1", "name": "Stirge 1"})
	net.harm_put("eri", on, "s2", {"id": "s2", "name": "Stirge 2"})
	_my_turn()
	var r: Array = _rows("info")
	ok("two stirges: two lines", r.size() == 2, r.map(_said))
	await _tap(r[0], "DueOut")
	ok("…Pull it off: one action, one stirge", TurnHarm.of(net.my_entry()).map(func(x): return x.uid) == ["s2"], net.my_entry())
	await _player_done()
