# Claude Duet's list of 2026-12-26, the spells and the table: what comes only "on your later turns", Arcane Hand's ways
# at the cast, a save in every turn begun in a Web, a duplicate hit by a bite, Dispel Magic by the slot's level, a size
# that changed, resistance that counts once, an Oathbow's next enemy. Through tests/all.sh (duet_spells): its own settings.
extends "res://tests/spells_two_check.gd"

const Grapple := preload("res://core/grapple.gd")
const Footing := preload("res://core/footing.gd")
const GearUse := preload("res://core/gear_use.gd")
const DmCard := preload("res://ui/dm_card.gd")
const Reactions := preload("res://core/reactions.gd")
const MonsterSaves := preload("res://core/monster_saves.gd")
const TargetPick := preload("res://ui/target_pick.gd")
const HOW_MANY := 88

func _run() -> void:
	await _later()
	await _hand()
	await _in_it()
	await _image()
	_dispel()
	await _sizes()
	await _poisoned()
	_guard()
	_bow()
	_typed()
	await _touch()
	await _blessed()
	if ran != HOW_MANY:
		print("FAIL %d checks ran, not %d: one crashed on the way (or HOW_MANY is old)" % [ran, HOW_MANY])
		failed += 1
	print("duet_spells: %d failed" % failed)
	quit(1 if failed else 0)

func _asked() -> bool:
	return pick_list() != null or _target_list() != null

func _target_list() -> Node:
	for c in root.get_children():
		if c.get_script() == load("res://ui/target_pick.gd") and not c.is_queued_for_deletion():
			return c
	return null

func _close() -> void:
	for c in root.get_children():
		if c.get_script() in [load("res://ui/heal_pick.gd"), load("res://ui/target_pick.gd")] and not c.is_queued_for_deletion():
			c._finish({"cancel": true})
	await _frames()

# ---------- on your later turns ----------

func _later() -> void:
	var net = Net.get_net(self)
	for x in [["2014", "Heat Metal", 2, true], ["2024", "Heat Metal", 2, true], ["2024", "Conjure Fey", 6, true], ["2014", "Arcane Hand", 5, true], ["2024", "Arcane Hand", 5, true],
			["2024", "Arcane Sword", 7, true], ["2014", "Arcane Sword", 7, false]]:
		await at_table(x[0], [x[1]], {}, 13)
		seed(5)
		await cast(x[1], x[2], ["Fist"] if x[1] == "Arcane Hand" else [])
		var on := SrdSpells.summons_on(net.ch)
		if on.size():
			net.ch.maps[0].tokens.append({"id": on[0].id, "name": x[1], "of": "eri", "c": 6, "r": 4})
		var again := func() -> void:
			if on.size():
				sh.summon_turn(x[1])
			else:
				sh.roll_later(at(x[1]))
		net.alert = {}
		again.call()
		await _frames(6)
		if x[3]:
			ok("%s %s: not again on the turn it was cast" % [x[0], x[1]], not _asked() and str(net.alert.get("text", "")).contains("later turns") and turn_of().get("bonus", false) != true, [net.alert, turn_of()])
		else:
			ok("%s %s: \"on each of your turns\", this one too" % [x[0], x[1]], _asked(), net.alert)
		await _close()
		next_turn()
		sent(net)
		again.call()
		await _frames(12)
		ok("…your next turn: again", _asked() or attacks_in(sent(net)).size() == 1, net.alert)  # (Conjure Fey's goblin is beside it: no question)
		await _close()

# ---------- Arcane Hand: any of its ways at the cast ----------

func _hand() -> void:
	var net = Net.get_net(self)
	for y in ["2014", "2024"]:
		await at_table(y, ["Arcane Hand"])
		var l := await cast("Arcane Hand", 5, ["Push"])
		if y == "2024":
			ok("2024 Arcane Hand cast to push: a STR save, no roll to hit", l.size() == 1 and l[0].get("save_ab", "") == "str" and not l[0].has("roll") and str(l[0].get("fail", "")).contains("25 ft"), l)
		else:
			ok("2014 Arcane Hand cast to push: its Strength check, nothing rolled to hit", l.is_empty() and _label_with("pushed up to 25 ft") != null, l)
		ok("…the action, not the bonus action", turn_of().get("action", false) == true and turn_of().get("bonus", false) != true and SrdSpells.summons_on(net.ch).size() == 1, turn_of())
		await at_table(y, ["Arcane Hand"])
		l = await cast("Arcane Hand", 5, ["Stand in the way"])
		ok("…or to stand in the way: nothing sent", l.is_empty() and SrdSpells.summons_on(net.ch).size() == 1 and _label_with("half cover for you") != null, l)
		await at_table(y, ["Arcane Hand"])
		seed(5)
		l = await cast("Arcane Hand", 5, ["Fist"])
		ok("…or its fist: a roll to hit", l.size() == 1 and int(l[0].get("roll", 0)) > 0 and int(l[0].dmg) > 0, l)

# ---------- a save in every turn begun in it ----------

func _save_pad() -> Node:
	var pads: Dictionary = Net.get_net(self)._save_pads
	for k in pads:
		if pads[k] != null and is_instance_valid(pads[k]) and not pads[k].is_queued_for_deletion():
			return pads[k]
	return null

func _roll_save(n: int) -> bool:
	await _frames(4)
	var p := _save_pad()
	var up := p != null  # (freed once it's finished)
	if up:
		p._finish({"n": n})
	await _frames(4)
	return up

func _my_turn_in(round: int) -> void:
	var net = Net.get_net(self)
	net.fight.cur = "g1"
	net._buzz_turn()
	net.fight.round = round
	net.fight.cur = "eri"
	net._buzz_turn()

func _in_it() -> void:
	var net = Net.get_net(self)
	await at_table("2024", [])
	var me: Dictionary = net.ch
	net.fight.cur = "g1"
	net._buzz_turn()
	net.combat_log.append({"k": "area", "id": "a1", "name": "Web", "dev": "dev2", "shape": "sphere", "feet": 20, "c": 5.0, "r": 5.0})
	net._hit_in({"id": "w1", "from": "Holt's Web", "attack": "Web", "to": "Eri", "from_dev": "dev2", "save_ab": "dex", "dc": 30, "dmg": 0, "save_only": true, "cond_fail": "Restrained", "conc": true, "at_turn": true, "ed": "2024"})
	await _frames()
	ok("a Web on another's turn: no save yet", _save_pad() == null)
	_my_turn_in(3)
	ok("…my turn starts in it: the save", await _roll_save(2) and Play.has_condition(me, "Restrained"), Play.conditions(me))
	_my_turn_in(4)
	ok("…caught in it still: not asked", not await _roll_save(2))
	Play.set_condition(me, "Restrained", false)
	_my_turn_in(5)
	ok("…broken free, and my turn starts in it again: another save", await _roll_save(2) and Play.has_condition(me, "Restrained"), Play.conditions(me))
	ok("…in a line of its own", net.combat_log.filter(func(e): return str(e.get("attack", "")) == "Web" and e.get("save_made", e.get("saved", null)) != null).size() >= 1 and net.log_entry("w1") != {}, net.combat_log)
	Play.set_condition(me, "Restrained", false)
	me.maps[0].tokens[0].c = 20
	_my_turn_in(6)
	ok("…out of it: not asked", not await _roll_save(2))
	me.maps[0].tokens[0].c = 5
	_my_turn_in(7)
	ok("…back in it: asked", await _roll_save(20))
	net._combat_in("dev2", {"t": "buff_end", "spell": "Web"})
	Play.set_condition(me, "Restrained", false)
	_my_turn_in(8)
	ok("…the spell over: never again", not await _roll_save(2) and net._turn_saves.is_empty(), net._turn_saves)
	# 2014's Stinking Cloud puts on no condition: it needs its caster's device all the same, to find the cloud.
	await at_table("2014", ["Stinking Cloud"])
	var how: Dictionary = sh._sc_how(sh.s.spells[0], InApp.save_cond_of("Stinking Cloud", "2014"), []).merged({"save_only": true})
	sh._send_area(sh.s.spells[0], {"origin": Vector2(5, 5), "area": {"shape": "sphere", "size": 20, "at": Vector2(5, 5)}, "monsters": [], "allies": [{"id": "holt", "name": "Holt", "owner": "dev2", "c": 5, "r": 6}], "safe": {}}, 0, "", how)
	await _frames(6)
	var hits := sent(net).filter(func(m): return m.get("t") == "relay" and m.m.get("t") == "hit").map(func(m): return m.m.h)
	ok("2014 Stinking Cloud on a friend: whose it is goes with it", hits.size() == 1 and str(hits[0].get("from_dev", "")) == net.my_id() and hits[0].get("save_only", false) == true and str(hits[0].get("ed", "")) == "2014", hits)

# ---------- a bite on a duplicate ----------

func _image() -> void:
	var net = Net.get_net(self)
	await at_table("2024", [])
	var me: Dictionary = net.ch
	var got := false
	for i in 40:
		me.state.erase("itemsOn")
		me.state.damage = 0
		ItemPlay.add_spell(me, {"name": "Mirror Image", "from": "", "conc": "", "left": 3})
		var id := "b%d" % i
		var bite := {"id": id, "from": "Spider", "attack": "Bite", "dmg": 3, "type": "piercing", "roll": 25, "ac": 12, "kind": "melee"}
		net.log_put({"id": id, "k": "hit", "from": "Spider", "to": "Eri", "to_dev": net.my_id()})
		net.take_hit(bite)
		if bite.get("image", false):
			got = true
			ok("a bite on a duplicate: the DM's device hears so", net.log_entry(id).get("image", false) == true, net.log_entry(id))
			net._hit_in({"id": id + "s", "with": id, "ask": true, "from": "Spider", "attack": "Bite", "save_ab": "con", "dc": 30, "dmg": 9, "type": "poison", "cond_fail": "Poisoned", "save_only": true})
			for k in 3:  # the hit's own card closes: the save would come now
				if root.has_node("HitCards/Box"):
					for box in root.get_node("HitCards/Box").get_children():
						box.free()
				await create_timer(0.15).timeout
			ok("…its save isn't asked", not await _roll_save(2) and Play.conditions(me).is_empty(), Play.conditions(me))
			break
	ok("one of the bites was on a duplicate", got)
	# The DM's side: a wolf's Prone, put on as the hit was sent.
	var dm: Dictionary = {"id": "dm", "identity": {"name": "DM"}, "maps": [{"map": "user://t.jpg", "table": true, "grid": {"across": 40, "down": 40}, "tokens": [{"id": "w", "name": "Wolf", "art": "wolf", "c": 6, "r": 5}, {"id": "eri", "name": "Eri", "owner": "dev1", "c": 5, "r": 5}]}]}
	net.ch = dm
	net.role = "host"
	net.fight = fight3()
	net.combat_log = [{"id": "h1", "k": "hit", "from": "Wolf", "to": "Eri", "to_dev": "dev1"}, {"id": "h2", "k": "hit", "from": "Wolf", "to": "Eri", "to_dev": "dev1", "image": true}]
	var wolf: Dictionary = dm.maps[0].tokens[0]
	var on := func() -> Array: return Fight.entry(net.fight, "eri").conds.map(func(c): return str(c.n))
	DmCard._put_on(net, wolf, {"conds": ["Prone"]}, "eri", "h1")
	ok("a wolf's hit knocks them Prone", on.call() == ["Prone"], on.call())
	net._log_merge({"id": "h1", "k": "hit", "taken": 0, "image": true})
	ok("…it was a duplicate: they stand", on.call().is_empty(), on.call())
	DmCard._put_on(net, wolf, {"conds": ["Prone"]}, "eri", "h2")
	ok("…known before it's put on: nothing", on.call().is_empty(), on.call())

# ---------- Dispel Magic: the slot it was cast with ----------

func _dispel() -> void:
	var net = Net.get_net(self)
	var held := {"identity": {"name": "Holt"}, "meta": {"rules": "2024", "rulesSet": true}, "state": {"concentration": "Hold Person", "concLevel": 5}}
	net.sheets["dev2"] = held
	for lv in [3, 5]:
		net.fight = fight3()
		net.fight_op({"op": "cond", "id": "g1", "n": "Paralyzed", "on": true, "left": 10, "by": "dev2", "spell": "Hold Person"})
		net._dispel_tok_in({"by": "Eri", "tok": "g1", "lv": lv})
		var left: Array = Fight.entry(net.fight, "g1").conds.map(func(c): return str(c.n))
		ok("Dispel Magic with a level %d slot on a level 5 Hold Person: %s" % [lv, "it stays" if lv == 3 else "it ends"], left == (["Paralyzed"] if lv == 3 else []), left)
	held.state.concLevel = 2
	net.fight = fight3()
	net.fight_op({"op": "cond", "id": "g1", "n": "Paralyzed", "on": true, "left": 10, "by": "dev2", "spell": "Hold Person"})
	net._dispel_tok_in({"by": "Eri", "tok": "g1", "lv": 3})
	ok("…on a level 2 one: it ends", Fight.entry(net.fight, "g1").conds.is_empty())
	net.sheets.erase("dev2")

# ---------- a size that changed ----------

func _sizes() -> void:
	for y in ["2014", "2024"]:
		await at_table(y, [])
		var me: Dictionary = Net.get_net(self).ch
		me.identity["size"] = "Medium"
		var huge := {"id": "h", "name": "Giant", "size": "Huge"}
		var base := int(Rules.carrying(me, 10).capacity)
		ok("%s Medium: a Huge one is too big" % y, Grapple.size_now(me) == 2 and Grapple.size_ok(me, huge) == 0, Grapple.size_now(me))
		ItemPlay.add_spell(me, {"name": "Enlarge/Reduce", "choose": "Enlarge", "from": "", "conc": ""})
		ok("…Enlarged: Large, and it isn't", Grapple.size_now(me) == 3 and Grapple.size_ok(me, huge) == 1, [Grapple.size_now(me), ItemPlay.records(me)])
		ok("…on the map too", Footing.rank(Net.get_net(self), me.maps[0].tokens[0]) == 3)
		ok("…too big for a wolf that knocks down a Medium one or smaller", MonsterSaves.spared({"size": "Medium"}, me) == "Large")
		ok("…and carries twice as much", int(Rules.carrying(me, 10).capacity) == base * 2, Rules.carrying(me, 10))
		ItemPlay.drink(me, {"id": "p", "name": "Potion of Growth"})
		ok("…a Potion of Growth on top: no bigger", Grapple.size_now(me) == 3)
		me.state.erase("itemsOn")
		for r in ItemPlay.all_on(me).duplicate():
			ItemPlay.end(me, str(r.key))
		ItemPlay.add_spell(me, {"name": "Enlarge/Reduce", "choose": "Reduce", "from": "", "conc": ""})
		ok("…Reduced: Small", Grapple.size_now(me) == 1 and Grapple.size_ok(me, huge) == 0, Grapple.size_now(me))
		for r in ItemPlay.all_on(me).duplicate():
			ItemPlay.end(me, str(r.key))
		me.state["shape"] = {"key": "brown-bear", "name": "Brown Bear"}
		ok("…a brown bear is too big for that wolf too", MonsterSaves.spared({"size": "Medium"}, me) == "Large")
		ok("…a brown bear: Large", Grapple.size_now(me) == 3 and Grapple.size_ok(me, huge) == 1, Grapple.size_now(me))
		me.state.erase("shape")

# ---------- the poison on a blade that dropped it ----------

func _poisoned() -> void:
	var net = Net.get_net(self)
	await at_table("2024", [], {"items": [weapon("Dagger", "1d4", "Piercing"), {"id": "po", "name": "Poison, basic (vial)", "quantity": 5}]})
	var c: Dictionary = net.ch
	for x in [[true, 4, true, "dropped it: the poison went in, and the blade is clean"], [true, 0, false, "nothing got through: still on it"], [false, 4, true, "a hit: dealt, and clean"]]:
		GearUse.coat(c, GearUse.poison_of(c, Play.item(c, "po")), "Dagger", str(net.fight.id), 2)
		for i in 40:
			net.turn = {}
			sent(net)
			await sh.rail_attack(atk(c, "Dagger"))
			if attacks_in(sent(net)).size():
				break
		net.combat_log.append({"id": net.new_id(), "k": "hit", "from": "Dagger (Eri)", "by_dev": net.my_id(), "to_id": "g1", "taken": x[1], "miss": false, "down": x[0]})
		net.combat_changed.emit()
		await _frames(8)
		ok("a poisoned dagger " + x[3], GearUse.coat_on(c, "Dagger").is_empty() == x[2] and (attacks_in(sent(net)).size() == 1) == (not x[0]), ItemPlay.records(c))
		for r in ItemPlay.all_on(c).duplicate():
			ItemPlay.end(c, str(r.key))

# ---------- Superior Hunter's Defense: resistance counts once ----------

func _guard() -> void:
	var net = Net.get_net(self)
	var c := hero("Ranger", 15, [], "2024", {"features": [{"name": "Superior Hunter's Defense"}], "resources": [], "modifiers": [{"type": "resistance", "subType": "fire"}]})
	net.ch = c
	c["maps"] = []
	net.fight = {}
	var offered := func(h: Dictionary) -> Array: return Reactions.for_hit(c, str(h.type), h).filter(func(x): return x.name == "Superior Hunter's Defense")
	var h := {"id": "q1", "from": "Hound", "attack": "Bite", "dmg": 10, "type": "fire", "roll": 18, "kind": "melee"}
	net.take_hit(h)
	ok("fire on one resistant to it: 5 taken, and halving it again isn't offered", int(h.taken) == 5 and offered.call(h).is_empty(), h)
	h = {"id": "q2", "from": "Hound", "attack": "Bite", "dmg": 9, "type": "piercing", "dmg2": 10, "type2": "fire", "roll": 18, "kind": "melee"}
	net.take_hit(h)
	var r: Array = offered.call(h)
	ok("…piercing and fire: only the piercing is halved", int(h.taken) == 14 and r.size() == 1 and int(Reactions.use(c, r[0], h).back) == 5, [h, r])
	h = {"id": "q3", "from": "Hound", "attack": "Claw", "dmg": 9, "type": "slashing", "roll": 18, "kind": "melee"}
	net.take_hit(h)
	r = offered.call(h)
	ok("…slashing alone: 5 of 9 back", r.size() == 1 and int(Reactions.use(c, r[0], h).back) == 5, h)

# ---------- an Oathbow's next enemy ----------

func _bow() -> void:
	var c := hero("Fighter", 5, [], "2014")
	var bow := {"id": "ob", "name": "Oathbow", "equipped": true, "attuned": true, "requiresAttunement": true, "quantity": 1}
	c.items.append(bow)
	ok("an Oathbow: an enemy sworn", ItemPlay.set_switch(c, bow, true) == "" and not ItemPlay.sworn(c).is_empty())
	ItemPlay.set_switch(c, bow, false)
	ok("…off again within a minute, a mistake: another can be sworn", ItemPlay.set_switch(c, bow, true) == "" and not ItemPlay.sworn(c).is_empty(), c.state)
	ItemPlay.sworn(c)["at"] -= 90
	ItemPlay.set_switch(c, bow, false)
	ok("…dead: no other before the next dawn", ItemPlay.set_switch(c, bow, true).contains("next dawn") and ItemPlay.sworn(c).is_empty(), c.state)
	Play.long_rest(c)
	ok("…after a long rest: a new one", ItemPlay.set_switch(c, bow, true) == "" and not ItemPlay.sworn(c).is_empty(), c.state)

# ---------- the DM's typed number against a grapple, with Bane ----------

func _typed() -> void:
	var net = Net.get_net(self)
	net.role = "host"
	net.ch = {"id": "dm", "identity": {"name": "DM"}, "maps": []}
	net.fight = {}
	net.combat_log = [{"id": "g", "k": "grapple", "what": "Grapple", "rules": "2024", "dc": 14, "who": "Eri", "to": "Goblin", "to_id": "", "won": true, "them": {"ab": "STR save", "d": 5, "b": 2, "less": 3, "tot": 4}}]
	HitCard.grapple_typed(net, net.combat_log[0], 13)
	var e: Dictionary = net.log_entry("g")
	ok("a typed 13 + 2, less Bane's 3: 12, under DC 14", int(e.them.tot) == 12 and e.won == true, e)
	HitCard.grapple_typed(net, e, 15)
	ok("…a 15: 14, it gets away", int(net.log_entry("g").them.tot) == 14 and net.log_entry("g").won == false, net.log_entry("g"))

# ---------- a touch has your own reach ----------

func _touch() -> void:
	for y in ["2014", "2024"]:
		await at_table(y, ["Vampiric Touch"], {"items": [weapon("Glaive", "1d10", "Slashing", ["Heavy", "Reach", "Two-Handed"])]})
		for tk in Net.get_net(self).ch.maps[0].tokens.slice(1):
			tk.c = 7  # 10 ft off
		sh._cast(at("Vampiric Touch"), 3)
		await _frames(6)
		ok("%s Vampiric Touch with a glaive in hand: the goblin 10 ft off is out of reach, so who it's for is asked" % y, sh._melee_reach() == 10 and _target_list() != null)
		await _close()

	# A map of 10 ft squares: a range is counted by its squares, and a melee swing still reaches the next one.
	await at_table("2014", ["Fire Bolt"])
	var net = Net.get_net(self)
	for x in [[5, 12, true], [10, 12, true], [10, 13, false]]:
		net.ch.maps[0].grid["feet"] = x[0]
		net.ch.maps[0].tokens[1].c = 5 + x[1]
		ok("%d squares of %d ft off: %s 120 ft" % [x[1], x[0], "within" if x[2] else "past"], TargetPick.can_reach(self, "g1", 120) == x[2])
	net.ch.maps[0].tokens[1].c = 6
	ok("…beside you: a sword reaches it", TargetPick.can_reach(self, "g1", 5))
	net.ch.maps[0].grid["feet"] = 5

# ---------- Dark One's Blessing, 2024: 10 ft, whatever the map's squares are ----------

func _blessed() -> void:
	var net = Net.get_net(self)
	for x in [[5, 2, true], [10, 1, true], [10, 2, false], [1, 9, true]]:
		await at_table("2024", [], {"classes": [{"name": "Warlock", "level": 5, "hitDie": 8}], "features": [{"name": "Dark One's Blessing"}]})
		var c: Dictionary = net.ch
		c.maps[0].grid["feet"] = x[0]
		c.maps[0].tokens[1].c = 5 + x[1]
		net.combat_log = [{"id": "k", "k": "hit", "by_dev": "dev2"}, {"id": "k:down", "k": "down", "who": "Goblin", "tid": "g1"}]
		net._blessings = {}
		net._blessed_by("k")
		ok("a goblin falls %d ft away: %s" % [x[0] * x[1], "the blessing" if x[2] else "too far"], (int(U.num(c.state.get("tempHp", 0))) > 0) == x[2], c.state)
