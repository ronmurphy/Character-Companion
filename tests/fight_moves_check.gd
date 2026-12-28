# Small rules of a turn (SRD 5.1 pages 91-94, 5.2.1 pages 14-15 and the glossary; the pages in docs/srd/): dropping Prone,
# ending a turn in another's space, a flier that falls, climbing and swimming, Invisible against eyes that see it, keen
# senses, Search and Influence. With tests/turn_start_check.gd's table and helpers. Through tests/all.sh (fight_moves): its own settings. -- OUT_DIR
extends "res://tests/turn_start_check.gd"

const Checks := preload("res://core/checks.gd")
const Sight := preload("res://core/sight.gd")
const DmCard := preload("res://ui/dm_card.gd")
const MapView := preload("res://ui/map_view.gd")
const THESE := 137

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	out = args[0] if args.size() else "/tmp"
	net = Net.get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.save_cb = func(): pass
	for y in ["2014", "2024"]:
		await _down(y)
		await _climb(y)
	await _its_moves()
	await _shared()
	await _falls()
	await _she_falls()
	_eyes()
	await _unseen_her()
	await _unseen_it()
	_keen()
	for y in ["2014", "2024"]:
		await _search(y)
	await _search_dark()
	await _influence_hers()
	await _influence_dms()
	if ran != THESE:
		print("FAIL %d checks ran, not %d: one crashed on the way (or THESE is old)" % [ran, THESE])
		failed += 1
	print("fight_moves: %d failed" % failed)
	quit(1 if failed else 0)

# The Move tile as it is now, and one of its parts tapped. False: it isn't there.
func _tile(n: String) -> bool:
	var v: Control = ui._move_tile(net.my_turn(), ui._turn_kit())
	root.add_child(v)
	var c: Node = v.find_child(n, true, false)
	if c != null:
		tap(_up(c))
	v.queue_free()
	return c != null

func _tile_has(n: String) -> bool:
	var v: Control = ui._move_tile(net.my_turn(), ui._turn_kit())
	var had := v.find_child(n, true, false) != null
	v.free()
	return had

func _left() -> int:
	return int(ui.move_left(net.my_turn(), ui._turn_kit())[0])

# Eri's own device is another one (dev1), with her sheet here.
func _her_sheet(y: String) -> Dictionary:
	var c := hero("Fighter", 5, [], y)
	var tk := _tok("eri")
	tk.erase("me")
	tk["owner"] = "dev1"
	Fight.entry(net.fight, "eri")["dev"] = "dev1"
	net.sheets["dev1"] = c
	net.away["dev1"] = {"char": "Eri", "name": "", "until": Time.get_ticks_msec() + 600000}  # (at the table)
	return c

# ---------- a player's: Prone, climbing, swimming ----------

func _down(y: String) -> void:
	await _hero_on(y)
	_my_turn()
	var had := _left()
	ok("%s: Drop prone on the Move tile" % y, _tile("DropProne") and Play.has_condition(me, "Prone"), me.state)
	ok("…no feet, no action, no bonus action", _left() == had and not net.my_turn().action and not net.my_turn().bonus, net.my_turn())
	ok("…now it's Stand up there, not Drop prone", not _tile_has("DropProne") and _tile_has("StandUp"))
	ui._reset_move()
	ok("…Reset move: up again", not Play.has_condition(me, "Prone") and not net.my_turn().did.has("Dropped prone"), net.my_turn())
	Play.set_condition(me, "Restrained", true)
	ok("…at Speed 0: %s" % ("not in 2024" if y == "2024" else "2014 lets you"), _tile_has("DropProne") == (y == "2014"))
	await _player_done()

func _climb(y: String) -> void:
	await _hero_on(y)
	_my_turn()
	ok("%s: walking, a square is a square" % y, net.step_cost() == 1 and not net.climbs())
	for m in ["climb", "swim"]:
		ok("…%s: each foot costs one more, two more on rough ground" % m, _tile("Mode_" + m) and str(net.my_turn().mode) == m and net.step_cost() == 2 and net.step_cost(Vector2i(-1, -1), true) == 3, [net.my_turn(), net.step_cost()])
	Play.set_condition(me, "Prone", true)
	ok("…crawling isn't counted on top", net.step_cost() == 2, net.step_cost())
	Play.set_condition(me, "Prone", false)
	_tile("Mode_swim")
	ok("…tapped again: walking", str(net.my_turn().mode) == "walk" and net.step_cost() == 1)
	me.modifiers.append({"type": "set", "subType": "innate-speed-climbing", "value": 30})
	ui._kit_for = ""
	_tile("Mode_climb")
	if int(ui._turn_kit().get("climb", 0)) > 0:
		ok("…with a climbing speed: no more, and that speed is what counts", net.step_cost() == 1 and int(ui.move_left(net.my_turn(), ui._turn_kit())[1]) == int(ui._turn_kit().climb), [net.step_cost(), ui._turn_kit()])
	else:
		ok("…with a climbing speed", false, ui._turn_kit())
	_my_turn()
	ok("…the next turn walks again", str(net.my_turn().mode) == "walk")
	await _player_done()

# ---------- a monster's ----------

func _on_line(tk: Dictionary, n: String) -> bool:
	var v: Control = DmCard.move_line(mv, tk)
	root.add_child(v)
	var c: Node = v.find_child(n, true, false)
	if c != null:
		tap(_up(c))
	v.queue_free()
	return c != null

func _its_moves() -> void:
	await _foes([["g1", "Goblin", "goblin"], ["sp", "Spider", "giant-spider"], ["b1", "Ooze", "black-pudding"]])
	_to("g1")
	var gob := _tok("g1")
	var sq: int = mv.squares_left(gob)
	ok("a goblin's line: Drop prone, and it costs nothing", _on_line(gob, "DropProne") and mv.is_prone(gob) and int(mv.monster_turn.get("moved", 0)) == 0, [mv.monster_turn, _conds(net, "g1")])
	ok("…tapped again before it moves: up, nothing spent", _on_line(gob, "DropProne") and not mv.is_prone(gob) and mv.squares_left(gob) == sq, [mv.monster_turn, mv.squares_left(gob)])
	Fight.set_cond(net.fight, "g1", "Prone", true)
	ok("…then knocked Prone where it stands: Stand up, nothing to take back", not _on_line(gob, "DropProne"))
	Fight.set_cond(net.fight, "g1", "Prone", false)
	ok("…Climb: half as far", _on_line(gob, "Climb") and mv.way_of(gob) == "climb" and mv.squares_left(gob) == sq / 2 and mv.reach_words(gob).contains("climbing"), [mv.squares_left(gob), sq])
	ok("…Swim instead: the same", _on_line(gob, "Swim") and mv.way_of(gob) == "swim" and mv.squares_left(gob) == sq / 2)
	ok("…tapped again: walking", _on_line(gob, "Swim") and mv.way_of(gob) == "" and mv.squares_left(gob) == sq)
	Fight.set_cond(net.fight, "g1", "Restrained", true)
	ok("2024, at Speed 0: no Drop prone", not _on_line(gob, "DropProne"))
	Fight.set_cond(net.fight, "g1", "Restrained", false)
	gob.art = "zombie"
	for p in ["Slow", "Hamstring"]:
		Fight.mast_put(net.fight, "g1", {"p": p, "by": "eri", "uid": p})
	ok("…nor slowed to 0; 2014 has no such rule", int(mv.allowed_squares(gob)) == 0 and not _on_line(gob, "DropProne") and _on_line(gob.merged({"ed": "2014"}, true), "DropProne"), mv.allowed_squares(gob))
	Fight.set_cond(net.fight, "g1", "Prone", false)
	_on_line(gob, "Climb")
	_to("sp")
	var spi := _tok("sp")
	ok("the next one's turn: it walks", mv.way_of(spi) == "")
	_on_line(spi, "Climb")
	ok("a giant spider climbs at its climbing speed", mv.goes_slow(spi) == false and mv.squares_left(spi) == MapView.way_ft(spi, "climb") / 5 and MapView.way_ft(spi, "climb") == 30, [mv.squares_left(spi), MapView.way_ft(spi, "climb")])
	_on_line(spi, "Swim")
	ok("…and swims slowly: it has no speed for that", mv.goes_slow(spi))
	_to("b1")
	ok("one that can't be Prone: no such button", not _on_line(_tok("b1"), "DropProne"))
	await _dm_done()

# ---------- 2024: a turn that ends in another's space ----------

func _shared() -> void:
	await _foes([["g1", "Goblin", "goblin"], ["g2", "Grik", "goblin"], ["og", "Ogre", "ogre"], ["rat", "Rat", "rat"]])
	_her_sheet("2024")
	var by := {}
	for x in ["eri", "g1", "g2", "og", "rat"]:
		by[x] = _tok(x)
	var at := func(id: String, c: int, r: int):
		by[id].c = c
		by[id].r = r
	var ends := func(id: String) -> bool:  # its turn ends: Prone?
		for x in by:
			Fight.set_cond(net.fight, x, "Prone", false)
		if str(net.fight.cur) != id:
			_to(id)
			for x in by:
				Fight.set_cond(net.fight, x, "Prone", false)
		_next()
		return "Prone" in _conds(net, id)
	at.call("eri", 20, 20)
	at.call("g1", 5, 5)
	at.call("g2", 5, 5)
	at.call("og", 10, 10)
	at.call("rat", 30, 30)
	ok("two goblins in one square: Prone as its turn ends", ends.call("g1") and not "Prone" in _conds(net, "g2"), [_conds(net, "g1"), _conds(net, "g2")])
	net.fight_op({"op": "undo_next"})
	ok("…Back: up again", str(net.fight.cur) == "g1" and not "Prone" in _conds(net, "g1"), [net.fight.cur, _conds(net, "g1")])
	at.call("g2", 6, 5)
	ok("…beside each other: no", not ends.call("g1"))
	at.call("g1", 10, 10)
	ok("a goblin on an ogre of its own side: a rider, no", not ends.call("g1"))
	ok("…nor the ogre, the larger one", not ends.call("og"))
	at.call("g1", 5, 5)
	at.call("rat", 5, 5)
	ok("a rat, Tiny: no", not ends.call("rat"))
	ok("…nor the goblin it's with, the larger one", not ends.call("g1"))
	at.call("rat", 20, 20)
	ok("…a rat under Eri's feet: no", not ends.call("rat") and not ends.call("eri"), [_conds(net, "rat"), _conds(net, "eri")])
	at.call("eri", 11, 11)
	var dm_line := func(w: String) -> bool: return net.combat_log.any(func(e): return str(e.get("text", "")).contains(w) and e.get("dm_only", false) == true)
	var says := func(fly: int): net._fight_apply_one("dev1", {"op": "sheet_conds", "names": [], "ds": {}, "shape": "", "conc": "", "exh": 0, "src": {}, "fly": fly})
	net.combat_log = []
	ok("Eri in an ogre's space, on an app that doesn't say whether she flies: the DM's to say", not ends.call("eri") and dm_line.call("unless they fly over it or ride it"), net.combat_log)
	says.call(0)
	ok("…on foot, says her phone: Prone, her turn over", ends.call("eri"), _conds(net, "eri"))
	for up in [1, 2]:
		says.call(up)
		ok("…in the air (%d), and the DM taps Next: no" % up, not ends.call("eri"), _conds(net, "eri"))
	_to("eri")
	net._fight_apply_one("dev1", {"op": "next"})
	ok("…her own End turn knows better than what her phone said before: Prone", "Prone" in _conds(net, "eri"), _conds(net, "eri"))
	says.call(0)
	by.og["art"] = "riding-horse"
	ok("…on a horse nobody marked as a friend: she rides it, no", not ends.call("eri"), _conds(net, "eri"))
	by.og["art"] = "ogre"
	# Another's the DM, so this device hasn't their list of NPCs.
	by.og["npc"] = "n1"
	var dm_was: String = net.dm
	_to("eri")
	net.dm = "dev-gm"
	net.combat_log = []
	for x in by:
		Fight.set_cond(net.fight, x, "Prone", false)
	net.peers[77] = {"state": "in", "device": "dev-gm", "out": []}
	net._fight_apply_one("dev-gm", {"op": "next"})
	var told := "".join(net.peers[77].out.map(func(x): return x.get_string_from_utf8() if x is PackedByteArray else str(x)))
	ok("…on an NPC, the host not the DM: the DM's to say, and only the DM reads it", not "Prone" in _conds(net, "eri") and told.contains("unless they fly over it or ride it") and net.combat_log.all(func(e): return e.get("dm_only", false) == true or not str(e.get("text", "")).contains("ride it")), [_conds(net, "eri"), told, net.combat_log])
	net.peers.erase(77)
	net.dm = dm_was
	by.og.erase("npc")
	for tie in ["Swallowed", "Engulfed"]:
		Fight.entry(net.fight, "eri")["harm"] = [{"name": tie, "dice": "3d6", "type": "acid", "at": "start", "tie": tie}]
		ok("…%s: she's in there for a reason, no" % tie.to_lower(), not ends.call("eri"), _conds(net, "eri"))
		Fight.entry(net.fight, "eri").erase("harm")
	by.og["hide"] = true
	net.combat_log = []
	ok("…a hidden ogre: nothing on her, and a line for the DM alone", not ends.call("eri") and net.combat_log.any(func(e): return str(e.get("text", "")).contains("Ogre's space") and e.get("dm_only", false) == true) \
		and not net.combat_log.any(func(e): return str(e.get("text", "")).contains("Ogre's space") and e.get("dm_only", false) != true), net.combat_log)
	by.og.erase("hide")
	_to("eri")
	net.fight_op({"op": "next", "fly": true})
	ok("…flying over it: no", not "Prone" in _conds(net, "eri"))
	for x in by:
		by[x]["ed"] = "2014"
	net.sheets.erase("dev1")
	net.ch["meta"] = {"rules": "2014", "rulesSet": true}
	at.call("g1", 5, 5)
	at.call("g2", 5, 5)
	ok("2014 has no such rule", not ends.call("g1"), _conds(net, "g1"))
	await _dm_done()

# ---------- falling ----------

func _falls() -> void:
	await _foes([["h1", "Harpy", "harpy", {"ed": "2014"}], ["g1", "Goblin", "goblin"], ["gh", "Ghost", "ghost", {"ed": "2014"}], ["h2", "Harpy 2", "harpy", {"ed": "2024"}]])
	var put := func(id: String, n: String): net.fight_op({"op": "cond", "id": id, "n": n, "on": true, "left": -1})
	put.call("g1", "Prone")
	put.call("gh", "Prone")
	ok("a goblin Prone, a ghost that hovers: no question", _rows("fall").is_empty(), _rows("fall"))
	put.call("h1", "Prone")
	var r := _rows("fall")
	ok("a harpy knocked Prone: one line for the DM, with heights and On the ground", r.size() == 1 and _said(r[0]).contains("how high was it?") and _said(r[0]).contains("30 ft") and _said(r[0]).contains("On the ground"), r.map(_said))
	put.call("h1", "Restrained")
	ok("…Speed 0 on top: not asked twice", _rows("fall").size() == 1)
	var hp := int(_tok("h1").hp)
	await _tap(r[0], "DueFall_30")
	var lost := hp - int(_tok("h1").hp)
	ok("30 ft: 3d6 off it, and the line says so", lost >= 3 and lost <= 18 and _rows("fall")[0].has("did") and _said(_rows("fall")[0]).contains("fell 30 ft"), [lost, _rows("fall").map(_said)])
	await _tap(_rows("fall")[0], "DueUndo")
	ok("…Undo: its hit points back, and asked again", int(_tok("h1").hp) == hp and not _rows("fall")[0].has("did"), [_tok("h1").hp, _rows("fall")])
	await _tap(_rows("fall")[0], "DueSkip")
	ok("On the ground: nothing off it, and the line's answered", int(_tok("h1").hp) == hp and _said(_rows("fall")[0]).contains("on the ground"), _rows("fall").map(_said))
	_to("h2")
	_to("eri")
	ok("a round later the line's gone", _rows("fall").is_empty(), _rows("fall"))
	put.call("h1", "Paralyzed")
	ok("…and it's not asked again of one that lies there already", _rows("fall").is_empty(), _rows("fall"))
	Fight.set_cond(net.fight, "h1", "Paralyzed", false)
	put.call("h2", "Incapacitated")
	ok("2024: Incapacitated brings it down too", _rows("fall").size() == 1, _rows("fall"))
	Fight.set_cond(net.fight, "h1", "Prone", false)
	Fight.set_cond(net.fight, "h1", "Restrained", false)
	put.call("h1", "Incapacitated")
	ok("…2014: not by itself", _rows("fall").size() == 1, _rows("fall"))
	_to("h2")
	Fight.set_cond(net.fight, "h2", "Incapacitated", false)
	_to("h2")
	_on_line(_tok("h2"), "DropProne")
	ok("one the DM lays down by its own choice didn't fall", "Prone" in _conds(net, "h2") and _rows("fall").is_empty(), _rows("fall"))
	await _dm_done()

func _she_falls() -> void:
	await _foes([["g1", "Goblin", "goblin"]])
	var up := {"op": "sheet_conds", "names": ["Prone"], "ds": {}, "shape": {}, "conc": "", "exh": 0, "src": {}}
	net._fight_apply_one(net.my_id(), up.merged({"names": []}, true))
	net._fight_apply_one(net.my_id(), up)
	ok("Eri goes down on foot: nothing asked", _rows("fall").is_empty(), _rows("fall"))
	net._fight_apply_one(net.my_id(), up.merged({"names": []}, true))
	net._fight_apply_one(net.my_id(), up.merged({"air": true}))
	ok("…flying: the DM is asked how high", _rows("fall").size() == 1 and str(_rows("fall")[0].id) == "eri", _rows("fall"))
	var e: Dictionary = Fight.entry(net.fight, "eri")
	for high in [0, 1, 2]:
		Fight.set_cond(net.fight, "eri", "Prone", false)
		e.erase("air")
		net._fight_apply_one(net.my_id(), up_of(high))
		net.fight_op({"op": "cond", "id": "eri", "n": "Prone", "on": true, "left": -1})
		net._fight_apply_one(net.my_id(), up_of(high).merged({"names": ["Prone"]}, true).merged({"air": true} if high == 2 else {}))
		ok("…the DM puts her Prone %s" % ["on foot: nothing asked", "held up by a spell: nothing asked", "in the air: asked how high"][high], _rows("fall").size() == (1 if high == 2 else 0), _rows("fall"))
	await _dm_done()
	await _hero_on("2014")
	_my_turn()
	net.my_turn()["mode"] = "fly"
	ok("her own device: in the air once she picked Fly", TurnDue.aloft(me, net.turn))
	net.take_hit({"id": "f1", "from": "A fall", "to": "Eri", "attack": "", "dmg": 4, "type": "bludgeoning", "fall": 20})
	ok("…after the fall she's Prone, and on foot", Play.has_condition(me, "Prone") and str(net.turn.mode) == "walk", net.turn)
	net.turn["mode"] = "fly"
	me.state["itemsOn"] = [{"name": "Fly", "kind": "spell", "id": "sp-fly"}]
	ok("…2014's Fly spell holds her up", not TurnDue.aloft(me, net.turn), ItemPlay.records(me))
	me.state.erase("itemsOn")
	Play.set_condition(me, "Prone", false)
	# A new turn walks till Fly is picked: she's up there still, till she moves, lands or falls.
	var again := func(mode: String):
		net.turn["mode"] = mode
		net.turn.erase("up")
		net.turn["key"] = "%s:%d" % [str(net.fight.id), int(net.fight.round) - 1]
		return net.my_turn()
	ok("a new turn after one in the air: she's up there", TurnDue.up(again.call("fly")) and str(net.turn.mode) == "walk" and TurnDue.aloft(me, net.turn), net.turn)
	net._conds_at = -10000
	net._conds_sent = ""
	net._fight_tick()
	ok("…and the table's told", int(net.my_entry().get("fly", -1)) == 2, net.my_entry())
	net.turn["moved"] = 5
	ok("…a step on foot: down", not TurnDue.up(net.turn))
	ok("…after a turn on foot: not up", not TurnDue.up(again.call("walk")), net.turn)
	again.call("fly")
	ok("…Walk tapped: down", _tile("Mode_walk") and not TurnDue.up(net.turn), net.turn)
	Play.set_condition(me, "Prone", true)
	ok("…Prone since: down", not TurnDue.up(again.call("fly")), net.turn)
	Play.set_condition(me, "Prone", false)
	await _player_done()

func up_of(fly: int) -> Dictionary:
	return {"op": "sheet_conds", "names": [], "ds": {}, "shape": "", "conc": "", "exh": 0, "src": {}, "fly": fly}

# ---------- Invisible ----------

func _eyes() -> void:
	ok("a grimlock's blindsight, a balor's truesight, by the stat block", int(Sight.of_block(Monsters.stats("grimlock", "2014")).get("blindsight", 0)) == 30 and int(Sight.of_block(Monsters.stats("balor", "2014")).get("truesight", 0)) == 120)
	var c := hero()
	c.modifiers.append({"type": "sense", "subType": "blindsight", "value": 10})
	ok("a player's, from the sheet", int(Sight.of_sheet(c, Rules.compute(c)).get("blindsight", 0)) == 10, Sight.of_sheet(c, Rules.compute(c)))
	ok("blindsight reaches so far and no farther, blinded or not", Sight.sees_unseen({"blindsight": 30}, 30, true) and not Sight.sees_unseen({"blindsight": 30}, 35))
	ok("truesight not while blinded; darkvision never", Sight.sees_unseen({"truesight": 120}, 60) and not Sight.sees_unseen({"truesight": 120}, 60, true) and not Sight.sees_unseen({"dark": 60, "only": 0}, 5))

# Eri's own attacks.
func _unseen_her() -> void:
	for y in ["2014", "2024"]:
		await _hero_on(y, ["g1", "Goblin", "goblin"])
		me.items = [weapon("Longsword", "1d8", "Slashing")]
		me.maps[0].tokens = me.maps[0].tokens.slice(0, 2)
		mv._changed()
		_my_turn()
		var foe: Dictionary = me.maps[0].tokens[1]
		Play.set_condition(me, "Invisible", true)
		var edge := func() -> Array:
			var fx: Dictionary = mv._target_fx(atk(me, "Longsword"))
			return Play.d20_effects(me, "attack", "", "", fx).adv
		ok("%s: Eri invisible on a goblin: advantage" % y, "Invisible" in edge.call(), edge.call())
		foe.art = "grimlock"
		ok("…on a grimlock beside her: none", not "Invisible" in edge.call(), edge.call())
		var said := str(mv._target_fx(atk(me, "Longsword")))
		ok("…and nothing names the sense it has", not said.to_lower().contains("blindsight"), said)
		foe.c = 15
		ok("…50 ft off, past its blindsight: advantage", "Invisible" in edge.call(), edge.call())
		foe.c = 6
		Play.set_condition(me, "Invisible", false)
		foe.art = "goblin"
		Fight.set_cond(net.fight, "g1", "Invisible", true)
		ok("…an invisible goblin: disadvantage", str(mv._target_fx(atk(me, "Longsword")).get("dis", [])).contains("invisible"))
		me.modifiers.append({"type": "sense", "subType": "blindsight", "value": 10})
		mv._changed()
		ok("…not with blindsight of her own", not str(mv._target_fx(atk(me, "Longsword")).get("dis", [])).contains("invisible"), mv._target_fx(atk(me, "Longsword")))
		await _player_done()

# The DM's card.
func _unseen_it() -> void:
	await _foes([["g1", "Goblin", "goblin", {"target": "eri", "c": 11, "r": 10}]])
	var c := _her_sheet("2024")
	var g := _tok("g1")
	var r := func() -> Dictionary: return DmCard.adv_rules(mv, g, Monsters.of(g), Monsters.of(g).actions[0])
	Fight.set_cond(net.fight, "eri", "Invisible", true)
	ok("a goblin on an invisible Eri: disadvantage", int(r.call().mode) == -1, r.call())
	g.art = "grimlock"
	ok("…a grimlock: an ordinary roll, and the card says why", int(r.call().mode) == 0 and DmCard.adv_said({"rules": r.call(), "mode": 0, "dm": false}).contains("Invisible or not"), r.call())
	Fight.set_cond(net.fight, "eri", "Invisible", false)
	g.art = "goblin"
	Fight.set_cond(net.fight, "g1", "Invisible", true)
	ok("an invisible goblin on Eri: advantage", int(r.call().mode) == 1, r.call())
	c.modifiers.append({"type": "sense", "subType": "blindsight", "value": 10})
	ok("…not with her blindsight", int(r.call().mode) == 0, r.call())
	net.sheets.erase("dev1")
	await _dm_done()

# ---------- keen senses ----------

func _keen() -> void:
	var wolf := {"id": "w", "name": "Wolf", "art": "wolf", "ed": "2014"}
	var see := Checks.of("search")
	var a := Checks.roll_monster(wolf, see, 15)
	ok("a wolf searching: two dice, the higher, and why", a.dice.size() == 2 and int(a.d) == a.dice.max() and str(a.why).contains("Keen"), a)
	for x in [["a goblin", {"art": "goblin"}], ["2024's wolf, whose stat block has no such trait", {"ed": "2024"}]]:
		var one := Checks.roll_monster(wolf.merged(x[1], true), see, 15)
		ok("…%s: one" % x[0], one.dice.size() == 1 and str(one.why) == "", one)
	var p := Checks.roll_monster(wolf, see, 15, -1, [{"n": "Poisoned", "left": -1}])
	ok("…Poisoned as well: they cancel, one die", p.dice.size() == 1, p)
	var eagle := {"id": "e", "name": "Eagle", "art": "eagle", "ed": "2014"}
	ok("Keen Sight: not while Blinded", Checks.keen(Monsters.of(eagle)) == ["Keen Sight"] and Checks.keen(Monsters.of(eagle), [{"n": "Blinded"}]).is_empty(), Checks.keen(Monsters.of(eagle)))
	var th := Checks.roll_monster({"id": "w", "name": "Wolf", "art": "wolf", "ed": "2014"}, Checks.of("bash"), 15)
	ok("a wolf on a door: its nose doesn't help", th.dice.size() == 1, th)

# ---------- the Search and Influence actions ----------

# The Action list's More › (the user's pick A, 2026-12-28), when it isn't open yet.
func _more() -> void:
	if ui.find_child("MoreList", true, false) != null and not ui.find_child("MoreList", true, false).is_visible_in_tree():
		tap(ui.find_child("MoreChip", true, false))
		await _frames(6)

# The Action list's button, then a skill's chip.
func _act(n: String) -> void:
	ui._action_list()
	await _frames(6)
	await _more()
	tap(_up(_label(n + " ›")))
	await _frames(10)

func _checks() -> Array:
	return net.combat_log.filter(func(e): return str(e.get("k", "")) == "check")

func _search(y: String) -> void:
	await _hero_on(y)
	_my_turn()
	await _act("Search")
	var there := ["Perception", "Investigation", "Insight", "Medicine", "Survival"].filter(func(n): return _label_with(n + " +") != null and _up(_label_with(n + " +")) != null)
	ok("%s: Search asks which skill" % y, _label("Search · with which skill?") != null and there.has("Perception") and there.has("Investigation") == (y == "2014") and there.has("Survival") == (y == "2024"), there)
	ok("…nothing spent yet", net.my_turn().action == false and _checks().is_empty())
	tap(_up(_pick_chip("Perception")))
	await _frames(20)
	ok("…rolled: in the history, the action used", _checks().size() == 1 and _checks()[0].what == "Perception: search" and _checks()[0].cost == "action" and net.my_turn().action and "Search" in net.my_turn().did, [_checks(), net.my_turn()])
	ok("…a roll can't be taken back and tried again", int(net.my_turn().get("rolls", 0)) == 1)
	await _act("Search")
	ok("…a second one: the action's gone", _checks().size() == 1 and _label("Search · with which skill?") == null)
	await _player_done()

func _search_dark() -> void:
	await _hero_on("2024")
	_my_turn()
	me.maps[0]["light"] = "dark"
	net.map_in = true
	await _act("Search")
	tap(_up(_pick_chip("Perception")))
	await _frames(10)
	tap(_up(_label_with("By sight: it fails")))
	await _frames(20)
	ok("a Search by sight in the dark: it fails, and the action's used", _checks().is_empty() and net.my_turn().action and "Search" in net.my_turn().did and _label_with("too dark to see") != null, [_checks(), net.my_turn()])
	await _player_done()

func _pick_chip(n: String) -> Control:
	var hits := _labels(root).filter(func(l): return str(l.text).begins_with(n + " ") and l.is_visible_in_tree() and str(l.text).length() <= n.length() + 4)
	return hits[-1] if hits.size() else null

func _influence_hers() -> void:
	await _hero_on("2014")
	_my_turn()
	ui._action_list()
	await _frames(6)
	await _more()
	ok("2014 has no Influence action", _label("Influence ›") == null and _label("Search ›") != null)
	ui._close_pop()
	await _player_done()
	await _hero_on("2024")
	_my_turn()
	await _act("Influence")
	ok("2024: Influence asks which of the five", ["Persuasion", "Deception", "Intimidation", "Performance", "Animal Handling"].all(func(n): return _pick_chip(n) != null))
	tap(_up(_pick_chip("Persuasion")))
	await _frames(20)
	var l := _checks()
	ok("…it waits for the DM: a line in the history, the action used, no roll", l.size() == 1 and net.influence_waits(l[0]) and l[0].what == "Influence (Persuasion)" and not l[0].has("total") and net.my_turn().action, l)
	ui._action_list()
	await _frames(6)
	tap(_up(_label("Not used after all")))
	await _frames(6)
	ok("…taken back: the line too", net.log_entry(str(l[0].id)).get("undone", false) == true and not net.influence_waits(l[0]) and not net.my_turn().action, [l, net.my_turn()])
	net.combat_log = []
	mv.act_check("Influence")
	await _frames(10)
	tap(_up(_pick_chip("Deception")))
	await _frames(20)
	var id := str(_checks()[-1].id)
	# An older DM's app, or nobody looking.
	await mv.act_roll("Influence", "deception", id)
	ok("…Roll it now, without the DM: rolled, and it waits no more", _checks().size() == 2 and _checks()[-1].what == "Deception: influence" and _checks()[-1].has("total") and not net.influence_waits(net.log_entry(id)), _checks())
	ui._action_list()
	await _frames(6)
	ok("…and it's not taken back after that", _label("Not used after all") == null and net.my_turn().action)
	ui._close_pop()
	# The DM's answer, on her phone.
	net.combat_log = []
	net.influence("cha", "persuasion")
	net._log_merge({"id": str(_checks()[0].id), "answered": true, "said": "no roll needed"})
	net._check_put({"id": "q1", "k": "check", "ask": true, "group": "g", "to_dev": net.my_id(), "why": "Influence", "ab": "cha", "skill": "persuasion", "dc": 17, "hide_dc": true}, {"total": 12, "sum": "10 + 2", "note": "", "d": 10}, net.my_id())
	var words: Array = CombatLog.words(net.log_entry("q1"), Themes.get_theme("obsidian"))
	ok("her history has the total, not the DC, nor whether it made it", str(words).contains("12") and not str(words).contains("17") and not str(words).contains("missed"), words)
	ok("No roll needed: she's told", str(net.alert.get("text", "")).contains("needs no roll") and not net.influence_waits(_checks()[0]), net.alert)
	await _player_done()
	for w in [["adv", "adv"], ["dis", "dis"], ["", ""], ["nonsense", ""]]:
		var c := hero("Fighter", 5, [], "2024")
		var got: Dictionary = load("res://core/check_call.gd").rolls_with(c, {"ab": "cha", "skill": "persuasion", "edge": w[0]})
		ok("asked with \"%s\": %s" % [w[0], w[1] if w[1] != "" else "an ordinary roll"], str(got.mode) == w[1] and str(got.why).contains("how it feels about you") == (w[1] != ""), got)

func _influence_dms() -> void:
	await _foes([["g1", "Goblin", "goblin"], ["mg", "Mage", "archmage"]])
	_her_sheet("2024")
	var ask := func(id: String) -> Control:
		net.log_put({"id": id, "k": "check", "influence": true, "who": "Eri", "what": "Influence (Persuasion)", "ab": "cha", "skill": "persuasion", "dev": "dev1", "said": "the DM says how it feels", "at": Time.get_unix_time_from_system()})
		await _frames(4)
		return root.find_child("InfluenceCard", true, false)
	var card: Control = await ask.call("i1")
	var wits := int(Monsters.stats("archmage", "2024").abilities[3])
	ok("the DM's card: the three attitudes, and a DC past 15 only for one that clever", card != null and card.find_child("Mood_friendly", true, false) != null and card.find_child("Mood_indifferent", true, false) != null and card.find_child("Mood_hostile", true, false) != null \
		and card.find_child("Dc_15", true, false) != null and card.find_child("Dc_%d" % wits, true, false) != null and wits > 15, wits)
	var asked := func() -> Array: return _checks().filter(func(e): return e.get("ask", false) == true)
	tap(card.find_child("Mood_friendly", true, false))
	await _frames(4)
	var q: Dictionary = asked.call()[-1] if asked.call().size() else {}
	ok("Friendly: Eri's asked, with advantage, DC 15, hidden", str(q.get("edge", "")) == "adv" and int(q.get("dc", 0)) == 15 and q.get("hide_dc", false) == true and str(q.get("to_dev", "")) == "dev1" and str(q.get("skill", "")) == "persuasion", q)
	ok("…her line's answered, and the card's gone", not net.influence_waits(net.log_entry("i1")) and root.find_child("InfluenceCard", true, false) == null)
	_tok("eri")["target"] = "mg"
	card = await ask.call("i2")
	tap(card.find_child("Mood_hostile", true, false))
	await _frames(4)
	q = asked.call()[-1]
	ok("the mage she aims at, Hostile: disadvantage, and its Intelligence", str(q.get("edge", "")) == "dis" and int(q.dc) == wits, q)
	card = await ask.call("i3")
	tap(card.find_child("Dc_15", true, false))
	await _frames(2)
	tap(card.find_child("Mood_indifferent", true, false))
	await _frames(4)
	q = asked.call()[-1]
	ok("…someone else after all, Indifferent: 15, a plain roll", not q.has("edge") and int(q.dc) == 15, q)
	var n: int = asked.call().size()
	card = await ask.call("i4")
	tap(card.find_child("NoRoll", true, false))
	await _frames(4)
	ok("No roll needed: nobody's asked, and the line says so", asked.call().size() == n and str(net.log_entry("i4").said) == "no roll needed")
	card = await ask.call("i5")
	net.log_put({"id": "i5", "undone": true})
	await _frames(4)
	ok("taken back: the card goes", root.find_child("InfluenceCard", true, false) == null)
	await _dm_done()
