# The 3D dice acting out the app's rolls (ui/dice_hand.gd and what uses it): a roll's message, its
# line in History and the attack to the DM wait until the dice lie still, with the numbers unchanged;
# a tap skips to that; the attack still goes when the sheet is gone; a death save's circle and the save
# card wait too; the DM's card says "Rolling…"; the others at the table see the same throw; with the 3D
# dice off everything is at once, as before. The user's picks, 2026-12-21 (dice-3d-options.jpg, D).
# godot --headless --path . -s res://tests/dice_hand_check.gd
extends SceneTree

const Hand := preload("res://ui/dice_hand.gd")
const Play := preload("res://core/play.gd")
const Sfx := preload("res://core/sfx.gd")
const TableNet := preload("res://core/table_net.gd")
const DeathSaves := preload("res://ui/death_saves.gd")
const DmCard := preload("res://ui/dm_card.gd")

var failed := 0

func ok(name: String, cond: bool, got = null) -> void:
	print(("PASS " if cond else "FAIL ") + name + ("" if cond else "  got: " + str(got)))
	if not cond:
		failed += 1

func _initialize() -> void:
	load("res://tests/roll_tap.gd").on(self)  # the roll box's Roll, pressed
	_run.call_deferred()

func _frames(n := 4) -> void:
	for i in n:
		await process_frame

func _trays() -> Array:
	return root.get_children().filter(func(c): return c is CanvasLayer and c.get("dice") is Array and not c.is_queued_for_deletion())

func _clear() -> void:
	for tr in _trays():
		tr.free()

# The dice in the air lie still now (as a tap does it).
func _land() -> void:
	for tr in _trays():
		tr._t = tr._rest
	await _frames(3)

func _said(text: String) -> bool:
	return root.find_children("*", "Label", true, false).any(func(l): return str(l.text).contains(text) and l.is_visible_in_tree())

func _sent(net, kind: String) -> Array:
	return net._out.map(func(b): return JSON.parse_string((b as PackedByteArray).get_string_from_utf8()) if b is PackedByteArray else b).filter(func(m):
		return m is Dictionary and (str(m.get("t", "")) == kind or (m.get("m") is Dictionary and str(m.m.get("t", "")) == kind)))

func _hero(id: String) -> Dictionary:
	return {"id": id, "meta": {"rules": "2014"}, "identity": {"name": "Eri"}, "classes": [{"name": "Fighter", "level": 5, "hitDie": 10}],
		"abilities": {"str": {"base": 16}, "con": {"base": 14}}, "items": [], "spells": [], "features": [], "hp": {"base": 44}, "state": {}}

func _tap(c: Control) -> void:
	for held in [true, false]:
		var mb := InputEventMouseButton.new()
		mb.button_index = MOUSE_BUTTON_LEFT
		mb.pressed = held
		c.gui_input.emit(mb)

# The DM's pick for the monsters (the user, 2026-12-21: "the monster's rolls can be the old notif
# system, however, we should offer the dm the choice"): with the quick message a save is settled at
# once; with 3D dice it's settled when they land, with the number they showed. (3D dice are picked
# when this starts.)
func _monsters(net) -> void:
	var HitCard = load("res://ui/hit_card.gd")
	var Fight = load("res://core/fight.gd")
	var th: Dictionary = load("res://ui/themes.gd").get_theme("obsidian")
	net.role = ""
	net.shared_file = "mon.png"
	Image.create(320, 320, false, Image.FORMAT_RGB8).save_png("user://mon.png")
	var toks := [{"id": "a1", "name": "Ogre 1", "art": "ogre", "c": 3, "r": 3}, {"id": "a2", "name": "Ogre 2", "art": "ogre", "c": 7, "r": 3}, {"id": "a3", "name": "Ogre 3", "art": "ogre", "c": 11, "r": 3},
		{"id": "pc", "name": "Eri", "owner": "y", "c": 5, "r": 3}]
	var dm := {"kind": "dm", "identity": {"name": "DM"}, "maps": [{"map": "user://mon.png", "table": true, "named": true, "grid": {"x": 0.0, "y": 0.0, "w": 0.05, "h": 0.05, "across": 20, "down": 20}, "tokens": toks}]}
	net.ch = dm
	net.fight = Fight.start(toks, net.device_id())
	var hp := func(id: String) -> int:
		var x: Dictionary = net.table_token(id)
		return int(x.get("hp", 59))
	var ball := func(id: String) -> Dictionary:
		return {"who": "Eri", "dev": "y", "attack": "Fireball", "to_id": id, "dmg": 20, "type": "fire", "save": true, "save_ab": "dex", "dc": 14, "half": true}
	var cards := func() -> int:
		var box = root.get_node_or_null("HitCards/Box")
		return box.get_children().filter(func(c): return not c.is_queued_for_deletion()).size() if box != null else 0
	var were: int = cards.call()
	# The quick message.
	Hand.set_pref("dice_monsters", "msg")
	HitCard.player_attack(self, th, ball.call("a1"), net)
	ok("the quick message: a Fireball's save settled at once, its card up", hp.call("a1") in [39, 49] and cards.call() == were + 1 and _trays().is_empty(), [hp.call("a1"), cards.call(), were])
	# 3D dice: three ogres in one Fireball.
	Hand.set_pref("dice_monsters", "3d")
	net.table_token("a1").hp = 59
	for id in ["a1", "a2", "a3"]:
		HitCard.player_attack(self, th, ball.call(id), net)
	await create_timer(0.3).timeout
	ok("3D dice: one throw of three d20s, named, no 20's or 1's moment; nobody hurt yet", _trays().size() == 1 and _trays()[0].dice.size() == 3 and _trays()[0].tag == "3 monsters · DEX save"
		and _trays()[0].dice.all(func(x): return x.kind == "d20" and x.nat == 0 and x.tell == 0.0) and [hp.call("a1"), hp.call("a2"), hp.call("a3")] == [59, 59, 59], [_trays().size(), hp.call("a1")])
	var showed: Array = _trays()[0].dice.map(func(x): return int(x.n)) if _trays().size() else [0, 0, 0]
	await _land()
	ok("…they land: each takes what its own die says (d20 − 1 vs DC 14)", ["a1", "a2", "a3"].map(func(id): return hp.call(id)) == showed.map(func(n): return 49 if n - 1 >= 14 else 39), [showed, ["a1", "a2", "a3"].map(func(id): return hp.call(id))])
	_clear()
	# One alone: its name, and only its own.
	HitCard.player_attack(self, th, ball.call("a2"), net)
	await create_timer(0.3).timeout
	ok("one alone: its name by its die", _trays().size() == 1 and _trays()[0].tag == "Ogre 2 · DEX save", _trays().map(func(x): return x.tag))
	await _land()
	_clear()
	# Advantage or disadvantage: two d20s of its own, the right one counts; paralyzed, none (core/save_edge.gd).
	net.fight_op({"op": "cond", "id": "a2", "n": "Restrained", "on": true, "left": -1})
	net.table_token("a2").hp = 59
	HitCard.player_attack(self, th, ball.call("a2"), net)
	await create_timer(0.3).timeout
	var two: Array = _trays()[0].dice.map(func(x): return int(x.n)) if _trays().size() else [0]
	await _land()
	ok("a restrained ogre throws two d20s, the lower counts", two.size() == 2 and hp.call("a2") == (49 if two.min() - 1 >= 14 else 39), [two, hp.call("a2")])
	_clear()
	net.fight_op({"op": "cond", "id": "a2", "n": "Paralyzed", "on": true, "left": -1})
	net.table_token("a2").hp = 59
	HitCard.player_attack(self, th, ball.call("a2"), net)
	ok("a paralyzed one throws none: it fails", _trays().is_empty() and hp.call("a2") == 39, hp.call("a2"))
	net.fight_op({"op": "cond", "id": "a2", "n": "Paralyzed", "on": false, "left": -1})
	net.fight_op({"op": "cond", "id": "a2", "n": "Restrained", "on": false, "left": -1})
	_clear()
	# An attack with a roll to hit has no die of the monster's: at once.
	var h0: int = hp.call("a3")
	HitCard.player_attack(self, th, {"who": "Eri", "dev": "y", "attack": "Longsword", "to_id": "a3", "dmg": 8, "type": "slashing", "roll": 19}, net)
	ok("a player's hit: at once, the monster rolls nothing", hp.call("a3") == h0 - 8 and _trays().is_empty(), [h0, hp.call("a3")])
	# A grapple: its side, the condition and the line when the die lands; taken back meanwhile: nothing.
	var line := {"k": "grapple", "who": "Eri", "to": "Ogre 1", "to_id": "a1", "what": "Grapple", "rules": "2014", "roll": 40, "size": 1, "dev": "y"}
	var held := func() -> bool: return Fight.entry(net.fight, "a1").get("conds", []).any(func(c): return str(c.n) == "Grappled")
	net.log_put(line.merged({"id": "mg1", "at": Time.get_unix_time_from_system()}))
	await create_timer(0.3).timeout
	ok("a grapple: the ogre's die first", _trays().size() == 1 and not net.log_entry("mg1").has("them") and not held.call(), net.log_entry("mg1"))
	var die: int = _trays()[0].dice[0].n if _trays().size() else 0
	await _land()
	ok("…then its number in the line, and Grappled", int(net.log_entry("mg1").get("them", {}).get("d", 0)) == die and held.call(), [die, net.log_entry("mg1")])
	_clear()
	net.log_put(line.merged({"id": "mg2", "to_id": "a2", "at": Time.get_unix_time_from_system()}))
	await create_timer(0.3).timeout
	net.log_put({"id": "mg2", "undone": true})
	await _land()
	ok("…one taken back while the die rolled: nothing", not net.log_entry("mg2").has("them") and Fight.entry(net.fight, "a2").get("conds", []).is_empty(), net.log_entry("mg2"))
	_clear()
	# Hellish Rebuke: the DM's card once the die lands, with that number.
	var up: int = cards.call()
	HitCard.react(self, th, {"who": "Eri", "name": "Hellish Rebuke", "effect": "rebuke", "dmg": 11, "type": "fire", "dc": 13, "save": "Dexterity", "target": "Ogre 1", "target_id": "a1", "lines": []}, net)
	await create_timer(0.3).timeout
	ok("Hellish Rebuke: the die, no card yet", _trays().size() == 1 and cards.call() == up, [_trays().size(), cards.call(), up])
	die = _trays()[0].dice[0].n if _trays().size() else 0
	await _land()
	ok("…then the card, the number on it", cards.call() == up + 1 and _said("DEX save: d20 (%d)" % die), [die, cards.call()])
	_clear()
	# The switch, in the DM's View menu; a player's has their own dice there, not this.
	var map = load("res://ui/map_view.gd").new()
	map.setup(dm, th)
	map.on_save = func(): pass
	map.size = Vector2(900, 800)
	root.add_child(map)
	await _frames(3)
	_tap(map._bar.find_child("ViewChip", true, false))
	await _frames(2)
	var chip = map._pop_node.find_child("MonsterDiceChip", true, false) if is_instance_valid(map._pop_node) else null
	ok("the DM's View menu: Monsters' rolls, and not Your dice roll", chip != null and _said("Monsters' rolls") and not _said("Your dice roll"))
	if chip != null:
		_tap(chip)
		await _frames(3)
		ok("…a tap: back to the quick message, the menu says so", not Hand.monsters() and _said("The answer at once"), Hand.pref("dice_monsters", "?"))
	map.free()
	net.fight = {}
	for c in root.get_node("HitCards/Box").get_children():
		c.queue_free()
	Hand.set_pref("dice_monsters", "msg")
	await _frames(2)

func _run() -> void:
	await _frames(1)
	var win := root.get_visible_rect()
	# ---- the dice of a roll ----
	var h := Hand.new()
	h.add_d20({"d": 7, "dice": [15, 7], "mode": "dis"})
	ok("disadvantage: both dice, the 15 not kept", h.due.map(func(x): return [x.n, x.drop]) == [[15, true], [7, false]], h.due)
	h.due.clear()
	h.add_d20({"d": 20, "dice": [20, 20], "mode": "adv"})
	ok("two 20s: one is kept, one has the moment", h.due.filter(func(x): return not x.drop).size() == 1 and h.due.filter(func(x): return int(x.get("nat", 0)) == 20).size() == 1, h.due)
	h.due.clear()
	h.add_d20({"d": 12, "dice": [12], "real": true})
	ok("their own die, typed in: nothing to act out", h.due.is_empty())
	var pct := Hand.dice_of(100, 7) + Hand.dice_of(100, 100) + Hand.dice_of(100, 40)
	ok("a d100: 7 is 00 and 7, 100 is 00 and 0, 40 is 40 and 0", pct.map(func(x): return x.face[x.n]) == ["00", "7", "00", "0", "40", "0"], pct.map(func(x): return x.face[x.n]))
	ok("a d3 has no shape: not shown", Hand.dice_of(3, 2).is_empty())
	seed(5)
	var glow := range(400).map(func(_i): return Hand.tell_for(19)).filter(func(x): return x > 0.0).size()
	ok("a 20 always glows, a 17 never, a 19 about one time in four", Hand.tell_for(20) == 1.0 and Hand.tell_for(17) == 0.0 and glow > 60 and glow < 140, glow)
	Hand.set_pref("dice_tells", "off")
	ok("Dice tells off: not even a 20", Hand.tell_for(20) == 0.0)
	Hand.set_pref("dice_tells", "on")
	# ---- off, as before ----
	ok("no screen: no dice", not Hand.on())
	Hand.force = true
	var a := _hero("a")
	var sh = load("res://ui/sheet.gd").new().setup(a)
	root.add_child(sh)
	await _frames()
	Hand.set_pref("dice3d", "off")
	sh._roll_check("Athletics check", 6, "check", "str")
	await _frames(1)
	ok("3D dice off: the message at once, no dice", _trays().is_empty() and _said("Athletics check") and sh._hand.due.is_empty())
	sh._toast_node.free()
	Hand.set_pref("dice3d", "on")
	# ---- the sheet ----
	sh._roll_check("Athletics check", 6, "check", "str")
	await _frames(2)
	var tr = _trays()[0] if _trays().size() else null
	ok("a check: one d20 rolls over the sheet, nothing said yet", tr != null and tr.dice.size() == 1 and tr.dice[0].kind == "d20" and not _said("Athletics check"))
	if tr == null:
		quit(1)
		return
	ok("…in the starter set, until they choose", tr.dice[0].look == "starter", tr.dice[0].look)
	await _land()
	ok("they land: the message, with the die's number", _said("Athletics check") and _said("d20 (%d)" % tr.dice[0].n))
	_clear()
	# A tap skips.
	sh._roll_check("Stealth check", 2, "check", "dex")
	await _frames(2)
	tr = _trays()[0]
	tr._t = 0.3
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = true
	tr._input(ev)
	await _frames(3)
	ok("a tap: they lie still at once, and it's said", tr.is_down() and _said("Stealth check"))
	_clear()
	# To hit, then its damage once Roll is tapped again (the roll box, 2026-12-28); the second attack throws the first one's dice off.
	var sword := {"name": "Longsword", "kind": "weapon", "toHit": 6, "damage": "1d8+3 slashing", "ab": "str"}
	seed(2)
	var over := [false]
	var swing := func():
		await sh.rail_attack(sword)
		over[0] = true
	swing.call()
	await _frames(2)
	tr = _trays()[0]
	ok("an attack: the d20 first, alone, and its damage waits for it", tr.dice.map(func(d): return d.kind) == ["d20"] and not over[0], tr.dice.map(func(d): return d.kind))
	await _land()
	for i in 200:
		if over[0]:
			break
		await process_frame
	await _frames(2)
	tr = _trays().back()
	ok("…then its d8", over[0] and tr.dice.map(func(d): return d.kind) == ["d8"], tr.dice.map(func(d): return d.kind))
	await sh.rail_attack(sword)
	await _frames(2)
	ok("attacking again before they land: the first one's message came, one throw on the table", _trays().size() == 1 and _trays()[0] != tr and _said("Longsword"))
	await _land()
	_clear()
	# Its natural 20 and 1 sound as they land, once, never at the tap.
	Sfx.last = []
	sh._hand.add_d20({"d": 20, "dice": [20]})
	sh._dice_go()
	ok("a 20 in the air: no sound yet", Sfx.last.is_empty(), Sfx.last)
	await _land()
	ok("…it lands: the fanfare, once", Sfx.last == ["nat20"], Sfx.last)
	_clear()
	# Another set of dice.
	sh._set_dice("metal", Control.new())
	await _frames(2)
	ok("Dice for this character: Metal, kept with the character, and shown", str(a.dice.look) == "metal" and _trays().size() == 1 and _trays()[0].dice[0].look == "metal")
	_clear()
	var row: Control = sh.find_child("DiceLooks", true, false)
	ok("the row: the two sets, the theme's own and the four anyone can wear (gemstones and engraved gold are earned)", row != null and row.get_child_count() == 7 and not row.has_node("Dice_gems") and not row.has_node("Dice_engraved"), row.get_child_count() if row != null else 0)
	sh._set_dice("theme:obsidian", Control.new())
	ok("back to the theme's own: follows the theme again", a.dice.look == "theme" and load("res://core/dice_looks.gd").id_for(a, "walnut") == "theme:walnut")
	sh._set_dice("gummi", Control.new())
	await process_frame
	var seven = root.get_children().filter(func(x): return x is CanvasLayer and x.get("dice") is Array and not x.is_queued_for_deletion()).back()
	ok("a set picked: all seven of it are thrown", a.dice.look == "gummi" and seven != null and seven.dice.size() == 7 and seven.dice.all(func(x): return x.look == "gummi"), seven.dice.map(func(x): return x.kind) if seven != null else null)
	_clear()
	sh.free()
	# ---- at a table: the attack waits for the dice, and goes with the sheet gone ----
	var p := _hero("p")
	var net = TableNet.get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.role = "guest"
	net._tcp = StreamPeerTCP.new()
	net.ch = p
	net._dm = "dmdev"
	net.shared_file = "t.jpg"
	p["maps"] = [{"map": "user://t.jpg", "table": true, "tokens": [{"id": "me1", "name": "Eri", "me": true, "c": 1, "r": 1, "target": "b1"},
		{"id": "b1", "name": "Thug", "art": "bandit", "c": 2, "r": 1, "hp": 11}]}]
	var st = load("res://ui/sheet.gd").new().setup(p)
	root.add_child(st)
	await _frames()
	seed(2)  # (as above: a 1 would send no attack)
	net._out.clear()
	await st.rail_attack(sword)
	await _frames(2)
	var shown := _sent(net, "dice")
	ok("the others see the throw as it starts: who, the dice, the words", shown.size() == 2 and str(shown[0].who) == "Eri" and str(shown[0].tid) == "me1" and (shown[0].dice as Array).size() == 1 and str(shown[0].what) == " to hit Thug", shown)
	ok("…and its damage's own throw", shown.size() == 2 and str(shown[1].who) == "Eri" and shown[1].dice[0].kind == "d8" and str(shown[1].what) == " damage" and int(shown[1].n) == int(shown[1].dice[0].n) + 3, shown)
	ok("…but the DM's card gets nothing before they land", _sent(net, "attack").is_empty(), _sent(net, "attack"))
	st.free()
	await _land()
	var att := _sent(net, "attack")
	ok("the sheet gone (the phone turned): the attack still goes", att.size() == 1 and str(att[0].m.r.to_id) == "b1", att)
	ok("…with the number the dice showed", att.size() == 1 and shown.size() == 2 and int(att[0].m.r.roll) == int(shown[0].n) and int(shown[0].dice[0].n) + 6 == int(shown[0].n) and int(att[0].m.r.dmg) == int(shown[1].n), [att, shown])
	_clear()
	# ---- what the others show ----
	var m: Dictionary = TableNet.clean_dice(shown[0])
	ok("the same throw on the other screen", m.dice.map(func(d): return [d.kind, d.n, d.throw]) == (shown[0].dice as Array).map(func(d): return [d.kind, int(d.n), int(d.throw)]), m)
	ok("…in words, for a phone held upright", Hand.said(m) == "Eri rolled %d to hit Thug" % int(shown[0].n) and Hand.said(TableNet.clean_dice(shown[1])) == "Eri rolled %d damage" % int(shown[1].n), Hand.said(m))
	var bad: Dictionary = TableNet.clean_dice({"who": "x".repeat(200), "dice": [{"kind": "d20", "n": 99}, {"kind": "d6", "n": 3, "nat": 20, "throw": 5000}, "?", {"kind": "d10", "n": 10, "pct": "tens"}] + range(30).map(func(_i): return {"kind": "d6", "n": 1})})
	ok("nonsense is left out: %d dice at most twelve, a d6 has no moment" % bad.dice.size(), bad.dice.size() <= 12 and str(bad.who).length() == 40 and bad.dice[0].kind == "d6" and bad.dice[0].nat == 0 and str(bad.dice[1].face[10]) == "00", bad.dice.slice(0, 2))
	await Hand.came(self, {"who": "Eri", "n": 17, "what": " to hit the Thug", "look": "metal", "dice": [{"kind": "d20", "n": 11, "throw": 0, "yaw": 0.0}]})
	var ln := root.get_node_or_null("DiceLine")
	ok("no map on the screen: one line at the top, inside it", ln != null and _said("Eri rolled 17 to hit the Thug") and win.encloses((ln.get_child(0) as Control).get_global_rect()) and _trays().is_empty())
	var lbl := "A very long name of a hero ".repeat(6)
	ln = Hand.line(self, lbl)
	await _frames(2)
	ok("a long one is cut short, still inside, and there's only the one", win.encloses((ln.get_child(0) as Control).get_global_rect()) and root.get_children().filter(func(c): return str(c.name).begins_with("DiceLine") and not c.is_queued_for_deletion()).size() == 1, (ln.get_child(0) as Control).get_global_rect())
	ln.free()
	# Through the host: to everyone else, not back to who rolled, and only from someone let in.
	net._tcp = null
	net.role = "host"
	net.peers = {1: {"tcp": null, "out": [], "device": "e", "name": "E", "char": "Eri", "state": "in"}, 2: {"tcp": null, "out": [], "device": "f", "name": "F", "char": "Fay", "state": "in"},
		3: {"tcp": null, "out": [], "device": "g", "name": "G", "char": "Gus", "state": "waiting"}}
	var wire: Dictionary = JSON.parse_string(JSON.stringify(shown[0]))
	net._host_message(3, wire)
	ok("someone still waiting to be let in: nothing", (net.peers[2].out as Array).is_empty() and net.peers[1].out.is_empty())
	net._host_message(1, wire)
	ok("the host passes it on to the others only", net.peers[2].out.size() == 1 and net.peers[1].out.is_empty() and net.peers[3].out.is_empty(), [net.peers[1].out.size(), net.peers[2].out.size()])
	net.role = "guest"
	net._guest_message(wire)
	ok("…and a guest's phone takes it (no map up: a line comes when they land)", _trays().is_empty())
	await create_timer(2.6).timeout
	ok("…there it is", root.get_node_or_null("DiceLine") != null and _said("Eri rolled %d to hit Thug" % int(shown[0].n)))
	net.peers = {}
	# On a map: by the token, on the side away from who it's attacking.
	var pm := _hero("m")
	Image.create(320, 320, false, Image.FORMAT_RGB8).save_png("user://dice-map.png")
	pm["maps"] = [{"map": "user://dice-map.png", "table": true, "named": true, "grid": {"x": 0.0, "y": 0.0, "w": 0.05, "h": 0.05, "across": 20, "down": 20}, "tokens": [
		{"id": "m1", "name": "Mo", "me": true, "c": 10, "r": 10, "target": "g1"}, {"id": "g1", "name": "Goblin", "art": "goblin", "c": 12, "r": 10}, {"id": "e1", "name": "Eri", "owner": "e", "c": 10, "r": 14}]}]
	var map = load("res://ui/map_view.gd").new()
	map.setup(pm, load("res://ui/themes.gd").get_theme("obsidian"))
	map.on_save = func(): pass
	map.size = Vector2(400, 800)
	root.add_child(map)
	await _frames(3)
	var mine: Dictionary = map.dice_spot("")
	var hers: Dictionary = map.dice_spot("e1")
	ok("on the map: left of a token attacking to its right, right of one that isn't", int(mine.get("beside", 0)) == -1 and int(hers.get("beside", 0)) == 1, [mine, hers])
	ok("a token that isn't here: the middle of the map", int(map.dice_spot("zz").get("beside", 9)) == 0)
	await Hand.came(self, {"who": "Eri", "tid": "e1", "n": 17, "what": "", "look": "metal", "dice": [{"kind": "d20", "n": 11, "throw": 4, "yaw": 0.2}, {"kind": "d8", "n": 2, "throw": 1, "yaw": 0.0}]})
	var on_map := _trays()
	ok("her dice there, the same throw, her name, all right of her token", on_map.size() == 1 and on_map[0].dice[0].throw == 4 and on_map[0].get_node_or_null("Tag") != null and on_map[0].at.x > hers.at.x, on_map.size())
	map.free()
	_clear()
	# ---- a death save: the circle after the die ----
	net.role = ""
	var down := _hero("down")
	Play.damage(down, int(load("res://core/engine.gd").compute(down).hitPoints.max))
	ok("(the hero is down)", Play.death_state(down) == "down", [Play.death_state(down), down.state])
	var box := {"r": null, "second": null}
	var before: Dictionary = Play.death_saves(down).duplicate()
	var go := func(): box.r = await DeathSaves.roll(self, {}, down, false, Callable())
	go.call()
	await _frames(2)
	ok("a death save: the die rolls, no circle filled yet", _trays().size() == 1 and box.r == null and Play.death_saves(down) == before, [box, Play.death_saves(down)])
	box.second = await DeathSaves.roll(self, {}, down, false, Callable())
	# The turn order's little pips (7 across) on a phone (2 pixels a unit): an empty one shows its hole, at least half of it;
	# a big one is as it was.
	var Kit = load("res://ui/kit.gd")
	var was_s: float = Kit.S
	Kit.S = 2.0
	ok("an empty pip is a ring at 7 across too, and as before at 18", (5.0 - DeathSaves.ring_w(6.0) / 2.0) / 6.0 >= 0.5 and DeathSaves.ring_w(6.0) <= 2.0 and is_equal_approx(DeathSaves.ring_w(17.0), 4.0), [DeathSaves.ring_w(6.0), DeathSaves.ring_w(17.0)])
	Kit.S = was_s
	ok("tapped twice: one save", (box.second as Dictionary).is_empty() and _trays().size() == 1)
	var d: int = _trays()[0].dice[0].n if _trays().size() else 0
	await _land()
	ok("it lands: the save it showed", box.r is Dictionary and int(box.r.get("d", 0)) == d, [box, d])
	_clear()
	# ---- the save card ----
	var ask = load("res://ui/save_ask.gd").new().setup({}, _hero("s"), {"dc": 13, "attack": "Fireball"}, "dex", 1)
	root.add_child(ask)
	var got := []
	ask.done.connect(func(r): got.append(r))
	ask._mode = 1
	ask._roll()
	ask._roll()
	await _frames(2)
	ok("the save card's Roll with advantage: two dice, no answer yet, a second tap is nothing", got.is_empty() and _trays().size() == 1 and _trays()[0].dice.size() == 2, [got, _trays().size()])
	var kept: Array = _trays()[0].dice.filter(func(x): return not x.drop)
	await _land()
	ok("…then the one kept", got.size() == 1 and kept.size() == 1 and int(got[0].n) == int(kept[0].n), [got, kept.map(func(x): return x.n)])
	_clear()
	# ---- the DM's card ----
	var state := {"typing": -1, "lines": [["Bite", 12, Color.WHITE]]}
	var mv := FakeMap.new()
	root.add_child(mv)
	var hand := Hand.new()
	hand.add(6, 3)
	DmCard._dice(mv, state, hand)
	var at_once := [0]
	hand.then(func(): at_once[0] += 1)
	ok("a monster's roll, the DM hasn't picked: the quick message, no dice", _trays().is_empty() and not state.has("rolling") and at_once[0] == 1, [_trays().size(), state.keys(), at_once])
	Hand.set_pref("dice_monsters", "3d")
	hand = Hand.new()
	hand.add(6, 3)
	DmCard._dice(mv, state, hand)
	await _frames(1)
	ok("3D dice picked, the DM's card: Rolling… while a monster's dice are in the air", state.has("rolling") and state.rolling.rolling() and _trays().size() == 1)
	await _land()
	ok("…then it's drawn again with the answer", not state.has("rolling") and mv.drawn == 1, [state.keys(), mv.drawn])
	_clear()
	await _monsters(net)
	# ---- after the user's test, 2026-12-21: a heal's hit points moved before its dice landed; the HP
	# pad, a level up and the agent rolled without dice ----
	var b := _hero("b")
	load("res://core/play.gd").damage(b, 20)
	var sb = load("res://ui/sheet.gd").new().setup(b)
	root.add_child(sb)
	await _frames()
	var shows := func() -> String: return str(sb.find_child("HpNumbers", true, false).get_child(1).get_child(0).text)
	var was: String = shows.call()
	sb._hp_pad_done({"mode": "heal", "n": 6, "type": "", "text": "1d8 (6)", "dice": [[8, 6]]})
	await _frames(2)
	var now := str(int(was) + 6)
	ok("the HP pad's d8 rolls; healed at once, the card still says %s" % was, _trays().size() == 1 and _trays()[0].dice[0].kind == "d8" and int(load("res://core/engine.gd").compute(b).hitPoints.current) == int(now) and shows.call() == was and not _said("Healing"), [_trays().size(), was, shows.call()])
	await _land()
	ok("…it lands: %s, and the message" % now, shows.call() == now and _said("Healing") and sb.find_children("HpCard", "", true, false).size() == 1, [shows.call(), now])
	_clear()
	sb._hp_pad_done({"mode": "damage", "n": 3, "type": "", "text": ""})
	await _frames(2)
	ok("a number typed, no dice: the card at once", _trays().is_empty() and shows.call() == str(int(now) - 3), shows.call())
	var pad = load("res://ui/hp_pad.gd")
	var gave := []
	pad.open(self, sb.t, b, func(r): gave.append(r))
	var pd = root.find_children("*", "", true, false).filter(func(x): return x.get_script() == pad)[0]
	pd.mode = "heal"
	pd._typed = "2d4+1"
	pd._apply()
	ok("the pad says what each die showed", gave.size() == 1 and gave[0].dice.size() == 2 and gave[0].dice[0][0] == 4 and int(gave[0].dice[0][1]) + int(gave[0].dice[1][1]) + 1 == int(gave[0].n), gave)
	# The agent's rolls: the chat's line as they land; with no sheet to show them, at once.
	var desk = load("res://core/agent_desk.gd").new()
	desk.ch = b
	desk.roller = sb.ask_rolled
	var said_it := func() -> int: return desk.messages.filter(func(m): return m.who == "roll").size()
	load("res://core/agent_tools.gd").run(desk, "roll", {"expr": "2d6+1", "reason": "Luck"})
	await _frames(1)
	ok("the agent's 2d6: two dice, its line not in the chat yet", _trays().size() == 1 and _trays()[0].dice.size() == 2 and said_it.call() == 0, [_trays().size(), said_it.call()])
	await _land()
	ok("…then it is", said_it.call() == 1, said_it.call())
	_clear()
	load("res://core/agent_tools.gd").run(desk, "check", {"what": "Strength check"})
	await _frames(1)
	ok("the agent's check: a d20", _trays().size() == 1 and _trays()[0].dice[0].kind == "d20")
	await _land()
	_clear()
	desk.roller = Callable()
	load("res://core/agent_tools.gd").run(desk, "roll", {"expr": "1d6"})
	ok("no sheet: said at once, no dice", said_it.call() == 3 and _trays().is_empty(), said_it.call())
	# A level up's hit points: rolled once, shown as the die lands.
	load("res://ui/level_up.gd").open_level(sb, 0)
	await _frames()
	var hr = root.find_child("HpRoll", true, false)
	ok("the level up's Roll is there", hr != null)
	if hr != null:
		for i in 2:  # a double tap rolls once
			for held in [true, false]:
				var mb := InputEventMouseButton.new()
				mb.button_index = MOUSE_BUTTON_LEFT
				mb.pressed = held
				hr.gui_input.emit(mb)
		await _frames(2)
		ok("one d10 in the air, the hit points not said yet", _trays().size() == 1 and _trays()[0].dice.size() == 1 and _trays()[0].dice[0].kind == "d10" and not _said("Rolled "), _trays().size())
		var n: int = _trays()[0].dice[0].n if _trays().size() else 0
		await _land()
		ok("…it lands: Rolled %d on the d10" % n, _said("Rolled %d on the d10" % n))
	_clear()
	print("dice_hand_check: %d failed" % failed)
	quit(1 if failed else 0)

class FakeMap extends Control:
	var t := {}
	var drawn := 0
	func _show_token_bar() -> void:
		drawn += 1
