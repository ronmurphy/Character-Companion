# The level 2 spells (ui/sheet.gd _cast, roll_later; core/item_play.gd; core/table_net.gd; ui/hit_card.gd): what the
# SRD read of them found wrong (docs/srd/spells-2.md, 2026-12-25). Magic Missile's targets too, level 1's.
# With tests/mastery_check.gd's table and helpers. Through tests/all.sh (spells_two): its own settings.
extends "res://tests/mastery_check.gd"

const Play := preload("res://core/play.gd")
const SrdSpells := preload("res://core/srd_spells.gd")
const ItemPlay := preload("res://core/item_play.gd")
const InApp := preload("res://core/in_app.gd")
const U := preload("res://core/util.gd")
const ALL_OF_THEM := 109

var sh: Node = null

func _run() -> void:
	await _weapon()
	await _blade()
	await _rays()
	await _buffs()
	await _size()
	await _see()
	if ran != ALL_OF_THEM:
		print("FAIL %d checks ran, not %d: one crashed on the way (or ALL_OF_THEM is old)" % [ran, ALL_OF_THEM])
		failed += 1
	print("spells_two: %d failed" % failed)
	quit(1 if failed else 0)

static func spell(n: String, y: String, cls := "Wizard") -> Dictionary:
	var sp: Dictionary = SrdSpells.find(n, y).duplicate(true)
	sp.merge({"source": cls, "ability": "int", "prepared": true}, true)
	return sp

# A caster with INT 18 at the table, on their turn, their sheet open.
func at_table(y: String, names: Array, more := {}, lv := 9) -> Node:
	if sh != null:
		sh.free()
	var slots := range(1, 10).map(func(k): return {"level": k, "max": 9, "used": 0})
	var me := hero("Wizard", lv, [], y, {"spells": names.map(func(n): return spell(n, y)), "spellSlots": {"standard": slots},
		"abilities": {"str": {"base": 16}, "dex": {"base": 14}, "con": {"base": 12}, "int": {"base": 18}, "wis": {"base": 10}, "cha": {"base": 10}}}.merged(more, true))
	var net = Net.get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.save_cb = func(): pass
	table_of(net, me)
	me.maps[0].tokens[3].c = 12  # the Far one: far off
	sh = load("res://ui/sheet.gd").new().setup(me)
	root.add_child(sh)
	await _frames()
	return sh

func at(n: String) -> int:
	return sh._spell_at(n)

# Casts it; what's asked on the way is answered with the labels in `taps`. What went to the DM's device.
func cast(n: String, lv := 2, taps := []) -> Array:
	var net = Net.get_net(self)
	net._out.clear()
	sh._cast(at(n), lv)
	return await answered(taps)

func answered(taps: Array) -> Array:
	await _frames(6)
	for w in taps:
		var all := root.find_children("*", "Label", true, false).filter(func(x): return x.text == w and x.is_visible_in_tree())
		var l = all[-1] if all.size() else null  # the question's, not the sheet's under it
		ok("asked: " + w, l != null)
		if l != null:
			tap(_up(l))
		await _frames(6)
	await _frames(6)
	return attacks_in(sent(Net.get_net(self)))

func turn_of() -> Dictionary:
	return Net.get_net(self).my_turn()

# My next turn in the fight.
func next_turn() -> void:
	var net = Net.get_net(self)
	Fight.next(net.fight)
	for i in 9:
		if str(net.fight.cur) == "eri":
			break
		Fight.next(net.fight)
	net.my_turn()

# ---------- Spiritual Weapon: "as a bonus action on your turn" ----------

func _weapon() -> void:
	for y in ["2014", "2024"]:
		await at_table(y, ["Spiritual Weapon"])
		var net = Net.get_net(self)
		seed(5)
		var l := await cast("Spiritual Weapon")
		ok("%s Spiritual Weapon: it attacks at the cast, for the bonus action" % y, l.size() == 1 and turn_of().bonus == true, [l, turn_of()])
		net.ch.maps[0].tokens.append({"id": SrdSpells.summons_on(net.ch)[0].id, "name": "Spiritual Weapon", "of": "eri", "c": 6, "r": 4})
		sh.summon_turn("Spiritual Weapon")
		await _frames(6)
		ok("…not again the same turn: nobody asked, and why", _label("Who does it go for?") == null and str(net.alert.get("text", "")).to_lower().contains("bonus action"), net.alert)
		next_turn()
		sh.summon_turn("Spiritual Weapon")
		await _frames(6)
		ok("…your next turn: asked", _label("Who does it go for?") != null)
		for c in root.get_children():
			if c.get_script() == load("res://ui/target_pick.gd"):
				c._finish({"cancel": true})
		await _frames()
		Fight.next(net.fight)
		sh.summon_turn("Spiritual Weapon")
		await _frames(6)
		ok("…not on another's turn", _label("Who does it go for?") == null)

# ---------- Flame Blade: made with the bonus action, swung with the action ----------

func _blade() -> void:
	for y in ["2014", "2024"]:
		await at_table(y, ["Flame Blade"])
		seed(5)
		var l := await cast("Flame Blade")
		ok("%s Flame Blade: nothing rolled or sent at the cast" % y, l.is_empty() and turn_of().bonus == true and turn_of().action != true, [l, turn_of()])
		ok("…and it says how to attack", _label_with("Attack with it (your action") != null)
		sh.roll_later(at("Flame Blade"))
		l = await answered([])
		ok("…the attack with it: a roll to hit, 3d6%s, your action" % (" + 4" if y == "2024" else ""), l.size() == 1 and int(l[0].get("roll", 0)) > 0 and int(l[0].dmg) in range(7 if y == "2024" else 3, 23 if y == "2024" else 19)
			and turn_of().action == true, [l, turn_of()])
		sh.roll_later(at("Flame Blade"))
		ok("…once a turn", (await answered([])).is_empty())

# ---------- Scorching Ray and Magic Missile: at one target or several ----------

func _rays() -> void:
	for y in ["2014", "2024"]:
		await at_table(y, ["Scorching Ray", "Magic Missile"])
		var net = Net.get_net(self)
		Fight.set_cond(net.fight, "g2", "Restrained", true)
		seed(11)
		var l := await cast("Scorching Ray", 2, ["Grik", "Far one"])
		ok("%s Scorching Ray: a ray each at three creatures" % y, l.map(func(r): return str(r.to_id)) == ["g1", "g2", "g3"] and l.all(func(r): return int(r.roll) > 0 and int(r.dmg) in range(2, 25)), l)
		ok("…each by its own creature's conditions: advantage on the restrained one only", l.size() == 3 and [0, 1, 2].map(func(k): return str(l[k].rolls).contains("Grik is restrained")) == [false, true, false], l.map(func(r): return r.rolls))
		ok("…your aim stays at the first", str(net.my_target().id) == "g1" and sh._ray_at.is_empty())
		next_turn()
		seed(12)
		l = await cast("Scorching Ray", 3, ["Grik", "The rest at Grik"])
		ok("…the rest at the last one picked, four rays from slot 3", l.map(func(r): return str(r.to_id)) == ["g1", "g2", "g2", "g2"], l.map(func(r): return r.to_id))
		next_turn()
		seed(12)
		l = await cast("Magic Missile", 1, ["Grik", "The rest at Grik"])
		ok("%s Magic Missile: one hit each, its darts together" % y, l.map(func(r): return str(r.to_id)) == ["g1", "g2"] and l.size() == 2 and int(l[0].dmg) in range(2, 6) and int(l[1].dmg) in range(4, 11), l)
		ok("…each with its own darts in History", l.size() == 2 and l.all(func(r): return str(r.rolls).contains("= %d force" % int(r.dmg))), l.map(func(r): return r.rolls))
		next_turn()
		l = await cast("Magic Missile", 1, ["The rest at Goblin"])
		ok("…all at one: one hit, as before", l.size() == 1 and int(l[0].dmg) in range(6, 16) and str(l[0].to_id) == "g1", l)
		next_turn()
		for id in [2, 3]:
			net.ch.maps[0].tokens[id].hp = 0
		l = await cast("Magic Missile", 1)
		ok("…nobody else up: not asked", l.size() == 1, l)

# ---------- spells on a sheet: data/in_app.json "buff" ----------

func with_items(y: String, names: Array) -> Node:
	return await at_table(y, names, {"items": [weapon("Longsword", "1d8", "Slashing"), weapon("Longbow", "1d8", "Piercing", ["Two-Handed"], {"attack": "ranged"}),
		weapon("Moon Blade", "1d8", "Slashing").merged({"magic": true})]})

func pick_list() -> Node:
	for c in root.get_children():
		if c.get_script() == load("res://ui/heal_pick.gd") and not c.is_queued_for_deletion():
			return c
	return null

# Casts it on `to` (ui/heal_pick.gd's answer), then the labels, as cast().
func cast_on(n: String, lv: int, to: Dictionary, taps := []) -> Array:
	var net = Net.get_net(self)
	net._out.clear()
	sh._cast(at(n), lv)
	await _frames(6)
	var p := pick_list()
	ok("asked: who %s is for" % n, p != null)
	if p != null:
		p._finish({"to": [to]})
	await _frames(6)
	return await answered(taps)

const ME := {"kind": "me", "name": "You"}

func _buffs() -> void:
	var net = Net.get_net(self)
	for y in ["2014", "2024"]:
		# Magic Weapon.
		await with_items(y, ["Magic Weapon"])
		var me: Dictionary = net.ch
		var was := atk(me, "Longbow")
		await cast_on("Magic Weapon", 2, ME, ["Longbow"])
		var now := atk(me, "Longbow")
		ok("%s Magic Weapon: +1 to hit and damage with the weapon picked, now magical" % y, int(now.toHit) == int(was.toHit) + 1 and str(was.damage) == "1d8+2 Piercing" and str(now.damage) == "1d8+3 Piercing"
			and Play.weapon_stuff(me, now) == "magic", now)
		ok("…only that one", Play.weapon_stuff(me, atk(me, "Longsword")) == "plain" and str(atk(me, "Longsword").damage) == "1d8+3 Slashing" and str(atk(me, "Moon Blade").damage) == "1d8+3 Slashing", atk(me, "Longsword"))
		ok("…%s" % ("held by concentration" if y == "2014" else "without concentration"), (Play.concentration(me) == "Magic Weapon") == (y == "2014"))
		ok("…Status says which", ItemPlay.text_of(me, ItemPlay.records(me)[0]).begins_with("Your Longbow: +1"), ItemPlay.text_of(me, ItemPlay.records(me)[0]))
		var more := []
		for lv in [3, 4, 6]:
			ItemPlay.add_spell(me, {"name": "Magic Weapon", "level": lv, "from": "", "conc": ""})
			more.append(int(atk(me, "Longsword").toHit) - 7)
		ok("…a higher slot's: %s with slots 3, 4 and 6; with no weapon said, the first it can go on" % ("+1, +2, +3" if y == "2014" else "+2, +2, +3"), more == ([1, 2, 3] if y == "2014" else [2, 2, 3]), more)
		# Enhance Ability.
		await at_table(y, ["Enhance Ability", "Protection from Poison", "Warding Bond"])
		me = net.ch
		var con: Array = Play.d20_effects(me, "check", "con").adv
		await cast_on("Enhance Ability", 2, ME, ["Bear's Endurance" if y == "2014" else "Strength"])
		if y == "2014":
			ok("2014 Bear's Endurance: advantage on CON checks, 2d6 temporary hit points", con.is_empty() and Play.d20_effects(me, "check", "con").adv == ["Enhance Ability"] and Play.d20_effects(me, "check", "str").adv.is_empty()
				and Play.d20_effects(me, "save", "con").adv.is_empty() and int(me.state.get("tempHp", 0)) in range(2, 13), [Play.d20_effects(me, "check", "con"), me.state])
			Play.end_concentration(me)
			ItemPlay.conc_check(me, "")
			ok("…both gone with the spell", Play.d20_effects(me, "check", "con").adv.is_empty() and int(me.state.get("tempHp", 0)) == 0, me.state)
		else:
			ok("2024 Enhance Ability: advantage on the ability picked, five of them, no temporary hit points", Play.d20_effects(me, "check", "str").adv == ["Enhance Ability"] and int(me.state.get("tempHp", 0)) == 0
				and InApp.buff_of("Enhance Ability", y).choose.keys() == ["Strength", "Dexterity", "Intelligence", "Wisdom", "Charisma"], me.state)
		# Protection from Poison: ends Poisoned, and an hour of more, on the same one, asked once.
		next_turn()
		Play.set_condition(me, "Poisoned", true)
		await cast_on("Protection from Poison", 2, ME)
		ok("%s Protection from Poison: Poisoned ends, poison halved for an hour" % y, pick_list() == null and not Play.has_condition(me, "Poisoned") and Play.after_defenses(me, 11, "poison")[0] == 5
			and Rules.compute(me).defenses.resistances == ["Poison"] and float(ItemPlay.records(me)[-1].hours) == 1.0, [ItemPlay.records(me), Rules.compute(me).defenses])
		ok("…advantage on saves against Poisoned, said with the saves", str(Rules.compute(me)).contains("against being poisoned" if y == "2014" else "to avoid or end Poisoned"))
		# Warding Bond: on another only; the caster takes the same.
		next_turn()
		await cast_on("Warding Bond", 2, ME)
		ok("%s Warding Bond isn't for yourself: not cast" % y, int(me.spellSlots.standard[1].used) == 2 and _label_with("on another creature") != null, me.spellSlots.standard[1])
		await cast_on("Warding Bond", 2, {"kind": "player", "id": "dev2", "name": "Holt"})
		ok("…on Holt: his device is sent it, and it's kept to end with you", net._buff_sent.has("Warding Bond") and int(me.spellSlots.standard[1].used) == 3, net._buff_sent)
		net._out.clear()
		net.take_hit({"id": "wb1" + y, "from": "Ogre", "dmg": 900, "type": "bludgeoning"})
		ok("…you drop to 0: it ends on him", sent(net).any(func(m): return m.get("t") == "relay" and m.m.get("t") == "buff_end" and m.m.spell == "Warding Bond") and not net._buff_sent.has("Warding Bond"))
		# The other side of it.
		await at_table(y, [])
		me = net.ch
		var ac := int(Rules.compute(me).armorClass.total)
		var wis := int(Rules.compute(me).saves.wis.total)
		net._buff_in("dev2", {"name": "Warding Bond", "by": "Holt", "conc": "Warding Bond", "level": 2, "hours": 1.0})
		ok("%s Warding Bond on you: +1 AC and saves" % y, int(Rules.compute(me).armorClass.total) == ac + 1 and int(Rules.compute(me).saves.wis.total) == wis + 1)
		var hp := int(Rules.compute(me).hitPoints.current)
		net._out.clear()
		net.take_hit({"id": "wb2" + y, "from": "Ogre", "dmg": 11, "type": ""})
		var to_holt := sent(net).filter(func(m): return m.get("t") == "relay" and m.m.get("t") == "hit")
		ok("…half of any damage, no type too, and Holt takes the same", int(Rules.compute(me).hitPoints.current) == hp - 5 and to_holt.size() == 1 and str(to_holt[0].to) == "dev2" and int(to_holt[0].m.h.dmg) == 5 and to_holt[0].m.h.area == true, to_holt)
		sh._hp_step(-3)
		to_holt = sent(net).filter(func(m): return m.get("t") == "relay" and m.m.get("t") == "hit")
		ok("…the sheet's own − too", to_holt.size() == 1 and int(to_holt[0].m.h.dmg) == 3, to_holt)
		net.take_hit({"id": "wb3" + y, "from": "Warding Bond on Holt", "dmg": 4, "type": "", "bond": true})
		ok("…a bond's own damage goes no further", not sent(net).any(func(m): return m.get("t") == "relay" and m.m.get("t") == "hit"))
		net._combat_in("dev2", {"t": "buff_end", "spell": "Warding Bond"})
		ok("…over when Holt's device says so", int(Rules.compute(me).armorClass.total) == ac)

# ---------- Enlarge/Reduce ----------

func _size() -> void:
	var net = Net.get_net(self)
	for y in ["2014", "2024"]:
		await at_table(y, ["Enlarge/Reduce"], {"items": [weapon("Dagger", "1d4", "Piercing", ["Finesse", "Light"])]})
		var l := await cast_on("Enlarge/Reduce", 2, {"kind": "token", "id": "g1", "name": "Goblin", "tk": net.ch.maps[0].tokens[1]}, ["Reduce"])
		ok("%s Reduce on a foe: its CON save on the DM's card, with what it does" % y, l.size() == 1 and str(l[0].save_ab) == "con" and int(l[0].dc) == 16 and str(l[0].fail) == "reduced" and str(l[0].cond_note).contains("1d4 less") and str(l[0].to_id) == "g1", l)
		var me: Dictionary = net.ch
		var get := func(form: String, a: Dictionary) -> Dictionary:
			ItemPlay.add_spell(me, {"name": "Enlarge/Reduce", "choose": form, "from": "", "conc": ""})
			return await sh._rider_roll(a, false)
		var fist: Dictionary = await get.call("Enlarge", atk(me, "Unarmed Strike"))
		ok("…Enlarge with an Unarmed Strike: %s" % ("nothing in 2014" if y == "2014" else "1d4 more"), (int(fist.add) in range(1, 5)) == (y == "2024"), fist)
		var low := 99
		for i in 40:
			var rr: Dictionary = await get.call("Reduce", atk(me, "Dagger"))
			if i == 0:
				ok("…Reduce: 1d4 less", int(rr.get("less", 0)) in range(1, 5) and int(rr.add) == 0, rr)
			var dm := ["1d4", 3]
			sh._reduced(dm, rr)
			low = mini(low, int(dm[1]))
		ok("…never under 1", low == 1, low)
		seed(3)
		var hit := {}
		for i in 40:
			next_turn()
			net._out.clear()
			await sh.rail_attack(atk(me, "Dagger"))
			await _frames(4)
			var got := attacks_in(sent(net))
			if got.size() and int(got[0].dmg) > 0:
				hit = got[0]
				break
		ok("…on the attack itself, in what the DM reads", str(hit.get("rolls", "")).contains("less (Reduced)"), hit)

# ---------- See Invisibility ----------

func _see() -> void:
	var net = Net.get_net(self)
	await at_table("2024", ["See Invisibility"])
	Fight.set_cond(net.fight, "g1", "Invisible", true)
	var a := {"kind": "weapon", "name": "x"}
	ok("an invisible goblin: disadvantage", str(sh._target_fx(a).get("dis", [])).contains("invisible"))
	await cast("See Invisibility")
	ok("…with See Invisibility: none", not str(sh._target_fx(a).get("dis", [])).contains("invisible"), sh._target_fx(a))
