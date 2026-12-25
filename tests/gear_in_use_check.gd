# Gear in use (core/gear_use.gd, core/engine.gd, ui/turn_ui.gd, ui/sheet.gd, ui/hit_card.gd, core/fight.gd): what was
# left of the SRD read of sections 7 and 12 (docs/srd/07-equipment.md, 12-dms-part.md, 2026-12-25): a shield with a
# two-handed weapon, the Net, oil, Antitoxin, poison on a weapon. With tests/mastery_check.gd's table and helpers.
# Through tests/all.sh (gear_in_use): its own settings. -- OUT_DIR
extends "res://tests/mastery_check.gd"

const Play := preload("res://core/play.gd")
const SRD := preload("res://core/srd_items.gd")
const GearUse := preload("res://core/gear_use.gd")
const ItemPlay := preload("res://core/item_play.gd")
const Steed := preload("res://core/steed.gd")
const U := preload("res://core/util.gd")
const ALL_OF_THEM := 93

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	out = args[0] if args.size() else "/tmp"
	await _shield()
	await _lance()
	await _net("2014")
	await _net("2024")
	await _on_them()
	for y in ["2014", "2024"]:
		await _antitoxin(y)
		await _poison(y)
	await _injury()
	if ran != ALL_OF_THEM:
		print("FAIL %d checks ran, not %d: one crashed on the way (or ALL_OF_THEM is old)" % [ran, ALL_OF_THEM])
		failed += 1
	print("gear_in_use: %d failed" % failed)
	quit(1 if failed else 0)

func _sheet_for(c: Dictionary) -> Control:
	var sh = load("res://ui/sheet.gd").new().setup(c)
	root.add_child(sh)
	return sh

# At the table, on my turn, the turn lock on: [the sheet, the turn strip].
func _seat(net, c: Dictionary) -> Array:
	table_of(net, c)
	net.lock_off = false
	net.fight.cur = "eri"
	var sh := _sheet_for(c)
	var ui = load("res://ui/turn_ui.gd").new()
	root.add_child(ui)
	ui.set_character(c, "obsidian")
	ui.active = true
	ui.net = net
	await _frames(6)
	return [sh, ui]

func _leave(net, s: Array) -> void:
	for n in s:
		n.queue_free()
	net.fight = {}
	net.role = ""
	await _frames()

# The DM's own device, a map with these monsters on it: [[id, name, art, more], ...]. Their tokens.
func _dm_table(net, them: Array) -> Array:
	Image.create(400, 400, false, Image.FORMAT_RGB8).save_png(out.path_join("gu.png"))
	var toks := [{"id": "eri", "name": "Eri", "owner": net.my_id(), "me": true, "c": 10, "r": 10}]
	for x in them:
		toks.append({"id": x[0], "name": x[1], "art": x[2], "ed": "2024", "hp": 60, "hp_max": 60, "ac": 15, "c": 11, "r": 10 + toks.size()}.merged(x[3] if x.size() > 3 else {}, true))
	net.ch = {"id": "dm", "identity": {"name": "DM"}, "maps": [{"map": out.path_join("gu.png"), "table": true, "grid": {"across": 40, "down": 40}, "tokens": toks}]}
	net.shared_file = "gu.png"
	net.role = "host"
	net._dm = ""
	net.fight = fight3()
	net.fight.list[0].dev = net.my_id()  # (here, so the host keeps her in the fight)
	net.combat_log = []
	var mv = load("res://ui/map_view.gd").new().setup(net.ch, Themes.get_theme("obsidian"))
	root.add_child(mv)
	await _frames()
	return [mv, toks]

func _dm_leave(net, mv) -> void:
	mv.queue_free()
	for r in root.get_children():
		if r.name.begins_with("HitCards"):
			r.queue_free()
	net.fight = {}
	net.role = ""
	await _frames()

func _hit(net, m: Dictionary) -> Dictionary:
	HitCard.player_attack(self, Themes.get_theme("obsidian"), {"who": "Eri", "dev": net.my_id(), "nofx": true}.merged(m, true), net)
	return root.get_node("HitCards/Box").get_child(-1).get_meta("hits")[-1]

func _pick(net, s: Dictionary, on: bool) -> void:
	for k in s.options.size():
		if s.options[k].get("on", false) == on:
			HitCard._dm_apply(self, Themes.get_theme("obsidian"), net, s, root.get_node("HitCards/Box").get_child(-1), k)
			return

func _conds(net, id: String) -> Array:
	return Fight.entry(net.fight, id).get("conds", []).map(func(c): return str(c.n))

const SHIELD := {"id": "sh", "name": "Shield", "equipped": true, "quantity": 1, "armor": {"type": "shield", "ac": 2}}

# ---------- a shield and a weapon for two hands ----------

func _shield() -> void:
	var big := weapon("Greatsword", "2d6", "Slashing", ["Heavy", "Two-Handed"])
	var bow := weapon("Longbow", "1d8", "Piercing", ["Ammunition", "Heavy", "Two-Handed"], {"attack": "ranged", "range": 150, "longRange": 600})
	var ls := weapon("Longsword", "1d8", "Slashing", ["Versatile"], {"versatile": "1d10"})
	for y in ["2014", "2024"]:
		var c := hero("Fighter", 5, [big, bow, ls, SHIELD], y)
		ok("%s: a Greatsword and a Longbow with a shield on: both say so" % y, str(atk(c, "Greatsword").get("handsNo", "")) == "Shield" and atk(c, "Longbow").has("handsNo") and str(atk(c, "Greatsword").notes).contains("both hands"), atk(c, "Greatsword"))
		ok("…a Longsword uses its one-handed die", str(atk(c, "Longsword").damage).begins_with("1d8") and not atk(c, "Longsword").has("handsNo"))
	ok("no shield: nothing said", not atk(hero("Fighter", 5, [big]), "Greatsword").has("handsNo"))
	var anim: Dictionary = SHIELD.merged({"id": "as", "name": "Animated Shield", "attuned": true, "requiresAttunement": true}, true)
	var c2 := hero("Fighter", 5, [big, ls, anim], "2024")
	ok("an Animated Shield in the hand counts", atk(c2, "Greatsword").has("handsNo") and int(atk(c2, "Longsword").hands) == 1)
	ItemPlay.set_switch(c2, Play.item(c2, "as"), true)
	ok("…hovering, the hands are free", ItemPlay.is_on(c2, "as") and not atk(c2, "Greatsword").has("handsNo") and int(atk(c2, "Longsword").hands) == 2, atk(c2, "Longsword"))
	var net = Net.get_net(self)
	var c := hero("Fighter", 5, [big, SHIELD], "2014")
	var s: Array = await _seat(net, c)
	ok("on its line: \"two hands · shield\"", _label("two hands · shield") != null)
	var h: Array = await s[0]._hit_roll(6, "Greatsword", atk(c, "Greatsword"))
	ok("…and under the roll, in History too", h[3].any(func(l): return str(l[0]).contains("needs both hands")) and s[0]._hit_rolls(h).any(func(l): return str(l).contains("needs both hands")), h[3])
	await _leave(net, s)

func _lance() -> void:
	var l14 := weapon("Lance", "1d12", "Piercing", ["Reach", "Special"])
	var l24 := weapon("Lance", "1d10", "Piercing", ["Heavy", "Reach", "Two-Handed"])
	for x in [["2014", l14], ["2024", l24]]:
		var c := hero("Fighter", 5, [x[1], SHIELD], x[0])
		ok("%s: a Lance and a shield on foot: said, with \"mounted\"" % x[0], str(atk(c, "Lance").get("notes", "")).contains("mounted") and atk(c, "Lance").has("handsNo"), atk(c, "Lance"))
		c.state["steed"] = {"id": "st", "name": "Star", "speed": 60}
		Steed.ride(c, true)
		ok("…not on your steed", Steed.riding(c) and not atk(c, "Lance").has("handsNo"))
	var net = Net.get_net(self)
	for x in [["2014", l14], ["2024", l24]]:
		var c := hero("Fighter", 5, [x[1]], x[0])
		var s: Array = await _seat(net, c)
		var near: bool = s[0]._target_fx(atk(c, "Lance")).get("dis", []).any(func(w): return str(w).contains("Lance"))
		c.maps[0].tokens[1].c = 7
		var far: bool = s[0]._target_fx(atk(c, "Lance")).get("dis", []).any(func(w): return str(w).contains("Lance"))
		ok("%s: a Lance at 5 ft: %s; at 10 ft, none" % [x[0], "disadvantage" if x[0] == "2014" else "nothing"], near == (x[0] == "2014") and not far, [near, far])
		await _leave(net, s)

# ---------- the Net and oil, from the player's device ----------

func _net(y: String) -> void:
	var net = Net.get_net(self)
	var c := hero("Fighter", 5, [{"id": "oi", "name": "Oil (flask)", "quantity": 99}, {"id": "ne", "name": "Net", "quantity": 99}], y)
	var s: Array = await _seat(net, c)
	var op := {}
	for e in GearUse.options(c):
		op[str(e.gear.name)] = e
	for n in ["Net", "Oil"]:
		var a := {}
		for i in 40:  # (a natural 1 isn't sent)
			net.turn = {}
			net.combat_log = []
			sent(net)
			await s[1]._gear_do(op[n])
			var l := attacks_in(sent(net))
			if l.size():
				a = l[0]
				break
		ok("%s: a thrown %s goes to the DM's device, with %s" % [y, n, "its roll" if y == "2014" else "its save"], str(a.get("attack", "")) == n and (a.has("roll") if y == "2014" else (a.get("save", false) == true and str(a.save_ab) == "dex" and int(a.dc) == 13)), a)
		ok("…what it does: %s" % ("Restrained" if n == "Net" else "oil"), (a.get("cond", []) == ["Restrained"] and str(a.get("cond_note", "")).contains("DC 10")) if n == "Net" else str(U.dg(a, "mastery").get("p", "")) == "Oil", a)
		ok("…one line in History, not two", not net.combat_log.any(func(e): return str(e.get("k", "")) == "gear"), net.combat_log)
	await _leave(net, s)
	if y == "2014":
		var c2 := hero("Fighter", 5, [weapon("Net", "", "", ["Thrown"], {"attack": "ranged", "range": 5, "longRange": 15})], y)
		s = await _seat(net, c2)
		var got := {}
		for i in 40:
			net.turn = {}
			sent(net)
			await s[0].rail_attack(atk(c2, "Net"))
			var l := attacks_in(sent(net))
			if l.size():
				got = l[0]
				break
		ok("2014: the Net's own row on the sheet too", got.get("cond", []) == ["Restrained"] and got.has("roll"), got)
		await _leave(net, s)

# ---------- on the DM's device ----------

func _on_them() -> void:
	var net = Net.get_net(self)
	var t: Array = await _dm_table(net, [["g1", "Goblin", "goblin"], ["g2", "Grik", "goblin"], ["g3", "Ogre", "ogre"], ["g4", "Giant", "hill-giant", {"size": "Huge"}], ["g5", "Pudding", "black-pudding"]])
	var toks: Array = t[1]
	for i in 3:
		net.fight.list.append({"id": "g%d" % (i + 3), "name": str(toks[i + 3].name), "dev": "", "init": 1, "d": 1, "tie": 1, "conds": []})
	var throw := {"attack": "Net", "dmg": 0, "type": ""}.merged(GearUse.on_hit("net", false))
	var s := _hit(net, throw.merged({"to_id": "g1", "roll": 18}))
	ok("2014: a Net that hits: Restrained, by itself", _conds(net, "g1") == ["Restrained"] and str(s.note).contains("DC 10"), [_conds(net, "g1"), s])
	_pick(net, s, false)
	ok("…the DM says it missed: off again", _conds(net, "g1").is_empty(), _conds(net, "g1"))
	_hit(net, throw.merged({"to_id": "g1", "roll": 4}))
	ok("…a miss: nothing", _conds(net, "g1").is_empty())
	_hit(net, throw.merged({"to_id": "g3", "roll": 18}))
	ok("…a Large ogre: held", _conds(net, "g3") == ["Restrained"], _conds(net, "g3"))
	s = _hit(net, throw.merged({"to_id": "g4", "roll": 18}))
	ok("…a Huge giant isn't, and the card says why", _conds(net, "g4").is_empty() and str(s.how).contains("too big"), s.how)
	s = _hit(net, throw.merged({"to_id": "g5", "roll": 18}))
	ok("…nor a formless pudding", _conds(net, "g5").is_empty() and str(s.how).contains("formless"), s.how)
	var save := {"attack": "Net", "dmg": 0, "type": "", "save": true, "save_ab": "dex", "half": false}.merged(GearUse.on_hit("net", true))
	_hit(net, save.merged({"to_id": "g1", "dc": 40}))
	_hit(net, save.merged({"to_id": "g2", "dc": 1}))
	ok("2024: a failed save Restrains, a made one doesn't", _conds(net, "g1") == ["Restrained"] and _conds(net, "g2").is_empty(), [_conds(net, "g1"), _conds(net, "g2")])
	_hit(net, save.merged({"to_id": "g4", "dc": 40}))
	ok("…a Huge giant saves by itself", _conds(net, "g4").is_empty())
	# Oil, then fire.
	var oiled := func(id: String) -> bool: return Fight.mast_by(Fight.entry(net.fight, id), "Oil") == ["Eri"]
	var hp := func(i: int) -> int: return int(toks[i].hp)
	var oil := {"attack": "Oil", "dmg": 0, "type": ""}.merged(GearUse.on_hit("oil", false))
	s = _hit(net, oil.merged({"to_id": "g2", "roll": 18}))
	ok("oil that hits stays on it, and the card says so", oiled.call("g2") and str(s.mast_line).contains("5 more fire") and Fight.mast_word(Fight.entry(net.fight, "g2").mast[0]) == "Oiled by Eri", s)
	_hit(net, {"attack": "Longsword", "dmg": 4, "type": "slashing", "to_id": "g2", "roll": 18})
	ok("…a sword doesn't burn it", hp.call(2) == 56 and oiled.call("g2"), hp.call(2))
	s = _hit(net, {"attack": "Fire Bolt", "spell": true, "dmg": 6, "type": "fire", "to_id": "g2", "roll": 18})
	ok("…fire does: 5 more, and the oil is gone", hp.call(2) == 45 and not oiled.call("g2"), [hp.call(2), s.options])
	_pick(net, s, false)
	ok("…a miss after all: the hit points and the oil are back", hp.call(2) == 56 and oiled.call("g2"), hp.call(2))
	_pick(net, s, true)
	_hit(net, {"attack": "Fire Bolt", "spell": true, "dmg": 6, "type": "fire", "to_id": "g2", "roll": 18})
	ok("…once: the next fire is only its own", hp.call(2) == 39, hp.call(2))
	_hit(net, oil.merged({"to_id": "g1", "roll": 18}))
	_hit(net, {"attack": "Flame Tongue", "dmg": 9, "type": "slashing", "parts": [{"n": 4, "type": "fire"}], "to_id": "g1", "roll": 18})
	ok("…a flaming sword burns it too", hp.call(1) == 46, hp.call(1))
	# It dries after a minute: ten of the thrower's turns.
	_hit(net, oil.merged({"to_id": "g1", "roll": 18}))
	var n := 0
	for i in 200:
		if not oiled.call("g1"):
			break
		if str(net.fight.cur) == "eri":
			n += 1
		Fight.next(net.fight)
	ok("…it dries after ten turns of the thrower's", n == 10, n)
	await _dm_leave(net, t[0])

# ---------- against poison, and poison on a weapon ----------

func _antitoxin(y: String) -> void:
	var net = Net.get_net(self)
	var c := hero("Fighter", 5, [weapon("Dagger", "1d4", "Piercing"), {"id": "at", "name": "Antitoxin (vial)", "quantity": 2}], y)
	var s: Array = await _seat(net, c)
	var hit := {"type": "poison", "dmg": 5, "save_ab": "con", "dc": 10}
	ok("%s: nothing against poison before it's drunk" % y, Play.poison_adv(c, "con", hit).is_empty())
	s[1]._gear_do(GearUse.options(c).filter(func(e): return e.gear.name == "Antitoxin")[0])
	await _frames()
	var tu: Dictionary = net.my_turn()
	ok("%s: Antitoxin drunk: one used, %s, on for its hour" % [y, "the action" if y == "2014" else "the bonus action"], int(Play.item(c, "at").quantity) == 1 and tu.get("action" if y == "2014" else "bonus", false) == true
		and not tu.get("bonus" if y == "2014" else "action", false) and ItemPlay.records(c).size() == 1 and float(ItemPlay.records(c)[0].hours) == 1.0, [tu, ItemPlay.records(c)])
	ok("…a save or Poisoned has advantage, by itself", net.save_more("con", {"cond_fail": "Poisoned"}).get("adv", []) == ["Antitoxin (vial)"], net.save_more("con", {"cond_fail": "Poisoned"}))
	ok("…against poison damage: %s" % ("too" if y == "2014" else "2024's is for the condition only"), net.save_more("con", hit).get("adv", []).size() == (1 if y == "2014" else 0), net.save_more("con", hit))
	ok("…not against fire, nor a save nothing's known of", net.save_more("con", {"type": "fire", "dmg": 5}).is_empty() and net.save_more("con").is_empty())
	var card = load("res://ui/save_ask.gd").new().setup(Themes.get_theme("obsidian"), c, {"cond_fail": "Poisoned", "dc": 12}, "con", 1, self)
	ok("…the save's card has Advantage lit, and says why", card._mode == 1 and _labels(card).any(func(l): return str(l.text).contains("Antitoxin (vial): advantage")), _labels(card).map(func(l): return l.text))
	card.free()
	var h := {"id": "h1", "save_only": true, "save_ab": "con", "dc": 12, "cond_fail": "Poisoned", "dmg": 0}
	net.take_hit(h)
	ok("…rolled by the app: two d20s", str(h.save_said).contains("advantage: "), h.save_said)
	s[1]._bonus_undo("act_undo" if y == "2014" else "bonus_undo")
	ok("…\"Not used after all\": back in the pack, its hour over", int(Play.item(c, "at").quantity) == 2 and ItemPlay.records(c).is_empty(), ItemPlay.records(c))
	await _leave(net, s)
	if y == "2014":
		var dw := hero("Fighter", 5, [], y)
		dw.modifiers.append({"type": "advantage", "subType": "saving-throws", "restriction": "against poison"})
		ok("2014: a dwarf's too", Play.poison_adv(dw, "con", hit) == ["against poison"] and Play.poison_adv(dw, "con", {"type": "cold", "dmg": 5}).is_empty(), Play.poison_adv(dw, "con", hit))

# The DM's device's word on my last swing.
func _says(net, what: String, more := {}) -> void:
	net.combat_log.append({"id": net.new_id(), "k": "hit", "from": what + " (Eri)", "by_dev": net.my_id(), "to_id": "g1", "taken": 4, "miss": false}.merged(more, true))
	net.combat_changed.emit()
	await _frames(6)

# A swing that isn't a natural 1, and what went to the DM.
func _swing(net, sh, a: Dictionary) -> Array:
	for i in 40:
		net.turn = {}
		sent(net)
		await sh.rail_attack(a)
		var l := attacks_in(sent(net))
		if l.size():
			return l
	return []

func _poison(y: String) -> void:
	var net = Net.get_net(self)
	var c := hero("Fighter", 5, [weapon("Dagger", "1d4", "Piercing"), weapon("Mace", "1d6", "Bludgeoning"), weapon("Longbow", "1d8", "Piercing", ["Ammunition", "Two-Handed"], {"attack": "ranged", "range": 150, "longRange": 600}),
		{"id": "po", "name": "Poison, basic (vial)", "quantity": 5}], y)
	var s: Array = await _seat(net, c)
	var sh = s[0]
	ok("%s: Basic Poison goes on a slashing or piercing weapon" % y, GearUse.coatable(c) == ["Dagger", "Longbow"], GearUse.coatable(c))
	sh._item_pop("po")  # Gear's own button
	await _frames()
	tap(_up(_label("Use one")))
	await _frames()
	ok("…asked which, nothing spent yet", _label("Dagger") != null and int(Play.item(c, "po").quantity) == 5 and not net.my_turn().get("action", false))
	tap(_up(_labels(root).filter(func(l): return str(l.text) == "Dagger")[-1]))  # (the question's, not the Attacks card's)
	await _frames()
	var tu: Dictionary = net.my_turn()
	ok("…on the Dagger: %s, one used, for a minute" % ("the action" if y == "2014" else "the bonus action"), tu.get("action" if y == "2014" else "bonus", false) == true and int(Play.item(c, "po").quantity) == 4 and int(GearUse.coat_on(c, "Dagger").get("rounds", 0)) == 10, [tu, ItemPlay.records(c)])
	ok("…and its line says so", _label_with(" · poisoned") != null)
	var u: Dictionary = U.dg(tu, "act_undo" if y == "2014" else "bonus_undo")
	ok("…\"Not used after all\" would take it off", str(u.get("drank", "")) == "coat:Dagger", u)
	await _swing(net, sh, atk(c, "Dagger"))
	await _says(net, "Dagger", {"miss": true, "taken": 0})
	ok("…a miss: nothing, still on it", attacks_in(sent(net)).is_empty() and not GearUse.coat_on(c, "Dagger").is_empty())
	await _swing(net, sh, atk(c, "Dagger"))
	await _says(net, "Dagger")
	var l := attacks_in(sent(net))
	var m: Dictionary = l[0] if l.size() else {}
	if y == "2014":
		ok("2014: a hit: a DC 10 CON save or 1d4 poison, on the DM's device", l.size() == 1 and m.get("save", false) == true and m.save_ab == "con" and int(m.dc) == 10 and m.half == false and m.type == "poison" and int(m.dmg) in [1, 2, 3, 4] and m.to_id == "g1", l)
		ok("…it stays on for its minute", not GearUse.coat_on(c, "Dagger").is_empty())
	else:
		ok("2024: a hit: 1d4 poison more, no save", l.size() == 1 and m.get("save", true) == false and m.type == "poison" and int(m.dmg) >= 1 and int(m.dmg) <= 8 and not m.has("dc"), l)
		ok("…dealt once: it's off", GearUse.coat_on(c, "Dagger").is_empty())
	GearUse.coat(c, GearUse.poison_of(c, Play.item(c, "po")), "Dagger", str(net.fight.id), 2)
	ItemPlay.my_turn = "x"
	ItemPlay.prune(c, str(net.fight.id), 12)
	ItemPlay.my_turn = ""
	ok("…dry after ten rounds", GearUse.coat_on(c, "Dagger").is_empty())
	# Three arrows.
	GearUse.coat(c, GearUse.poison_of(c, Play.item(c, "po")), "Longbow", str(net.fight.id), 2)
	ok("%s: on a bow it's three arrows" % y, int(GearUse.coat_on(c, "Longbow").shots) == 3 and GearUse.coat_on(c, "Dagger").is_empty())
	net.turn = {}
	await sh.rail_attack(atk(c, "Longbow"))
	ok("…one shot, hit or miss: two left", int(GearUse.coat_on(c, "Longbow").get("shots", 0)) == 2, ItemPlay.records(c))
	for i in 2:
		net.turn = {}
		await sh.rail_attack(atk(c, "Longbow"))
	ok("…three: none", GearUse.coat_on(c, "Longbow").is_empty())
	sh._coat_wait.clear()
	await _leave(net, s)

func _injury() -> void:
	for x in [["2014", "Serpent Venom", {"dice": "3d6", "dc": 11, "half": true, "cond": ""}], ["2024", "Purple Worm Poison", {"dice": "10d6", "dc": 21, "half": true, "cond": ""}], ["2014", "Drow Poison", {"dice": "", "dc": 13, "half": false, "cond": "Poisoned"}],
			["2024", "Spider's Sting", {"dice": "", "dc": 13, "half": false, "cond": "Poisoned"}], ["2014", "Wyvern Poison", {"dice": "7d6", "dc": 15, "half": true, "cond": ""}]]:
		var c := hero("Fighter", 5, [], x[0])
		var it = Play.item(c, Play.add_item(c, SRD.find(x[1], x[0])))
		var p := GearUse.poison_of(c, it)
		ok("%s: %s, by its own words" % [x[0], x[1]], (x[2] as Dictionary).keys().all(func(k): return p.get(k) == x[2][k]) and p.once and int(p.rounds) == 0, p)
	ok("an ingested one doesn't go on a weapon", GearUse.poison_of(hero("Fighter", 5, [], "2014"), SRD.find("Assassin's Blood", "2014")).is_empty() and GearUse.poison_of(hero(), SRD.find("Malice", "2024")).is_empty())
	var net = Net.get_net(self)
	var c := hero("Fighter", 5, [weapon("Dagger", "1d4", "Piercing")], "2014")
	var s: Array = await _seat(net, c)
	GearUse.coat(c, GearUse.poison_of(c, SRD.find("Drow Poison", "2014")), "Dagger")
	ItemPlay.rest(c, true)
	ok("an injury poison stays on through a rest", not GearUse.coat_on(c, "Dagger").is_empty())
	await _swing(net, s[0], atk(c, "Dagger"))
	await _says(net, "Dagger", {"taken": 0})
	ok("…a hit with no wound doesn't deliver it", attacks_in(sent(net)).is_empty() and not GearUse.coat_on(c, "Dagger").is_empty())
	await _swing(net, s[0], atk(c, "Dagger"))
	await _says(net, "Dagger")
	var l := attacks_in(sent(net))
	ok("…a wound does: DC 13 or Poisoned, once", l.size() == 1 and l[0].get("cond", []) == ["Poisoned"] and int(l[0].dc) == 13 and GearUse.coat_on(c, "Dagger").is_empty(), l)
	await _leave(net, s)
