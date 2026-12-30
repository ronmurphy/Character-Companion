# The level 2 spells (ui/sheet.gd _cast, roll_later; core/item_play.gd; core/table_net.gd; ui/hit_card.gd): what the
# SRD read of them found wrong (docs/srd/spells-2.md, 2026-12-25). Magic Missile's targets too, level 1's.
# With tests/mastery_check.gd's table and helpers. Through tests/all.sh (spells_two): its own settings.
extends "res://tests/mastery_check.gd"

const Play := preload("res://core/play.gd")
const SrdSpells := preload("res://core/srd_spells.gd")
const ItemPlay := preload("res://core/item_play.gd")
const InApp := preload("res://core/in_app.gd")
const U := preload("res://core/util.gd")
const ALL_OF_THEM := 185

var sh: Node = null

func _run() -> void:
	await _weapon()
	await _blade()
	await _rays()
	await _buffs()
	await _size()
	await _see()
	await _words()
	await _whose()
	await _branding()
	await _images()
	await _prayer()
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
		# Regenerate: who it heals is asked once, and it stays on them for its hour (2026-12-30).
		await at_table(y, ["Regenerate"])
		me = net.ch
		me["spellSlots"] = {"standard": range(1, 8).map(func(k): return {"level": k, "max": 2, "used": 0})}
		Play.damage(me, 12)
		var hurt_was := int(Play.hit_state(me).hp)
		await cast_on("Regenerate", 7, ME)
		ok("%s Regenerate: heals at once, and nobody is asked for twice" % y, int(Play.hit_state(me).hp) > hurt_was and pick_list() == null, [hurt_was, Play.hit_state(me)])
		ok("…and it's on them for an hour, no concentration", ItemPlay.records(me).any(func(r): return str(r.name) == "Regenerate" and is_equal_approx(float(r.get("hours", 0)), 1.0)) and Play.concentration(me) == "", ItemPlay.records(me))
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

# ---------- what goes on the DM's card: Ray of Enfeeblement, Heat Metal, Shining Smite ----------

func _words() -> void:
	await at_table("2014", ["Ray of Enfeeblement"])
	var hit := []
	var nat1 := false
	for i in 60:
		if hit.size() and nat1:
			break
		next_turn()
		Net.get_net(self).ch.spellSlots.standard[1].used = 0
		seed(i)
		var l := await cast("Ray of Enfeeblement")
		if l.is_empty():
			nat1 = true
		else:
			hit = l
	ok("2014 Ray of Enfeeblement: its roll to the DM's card, no save, what a hit does", hit.size() == 1 and int(hit[0].roll) > 0 and hit[0].save == false and not hit[0].has("save_ab") and str(hit[0].fail) == "weakened"
		and str(hit[0].cond_note).contains("Half damage") and str(hit[0].cond_note).contains("DC 16"), hit)
	ok("…a natural 1 sends nothing", nat1)
	await at_table("2024", ["Ray of Enfeeblement"])
	hit = await cast("Ray of Enfeeblement")
	ok("2024's: a save, no roll, as before", hit.size() == 1 and hit[0].save == true and not hit[0].has("roll") and str(hit[0].save_ab) == "con", hit)
	for y in ["2014", "2024"]:
		await at_table(y, ["Heat Metal"])
		var l := await cast("Heat Metal")
		ok("%s Heat Metal: the save to keep hold of it on the DM's card, the damage whole" % y, l.size() == 1 and str(l[0].then).begins_with("DC 16 CON save or drop it") and str(l[0].then).length() <= 80 and l[0].save == false, l)
		next_turn()
		Net.get_net(self)._out.clear()
		sh.roll_later(at("Heat Metal"))
		await _frames(6)
		pick_list()._finish({"to": [{"kind": "token", "id": "g1", "name": "Goblin"}]})
		l = await answered([])
		ok("…again on a later turn", l.size() == 1 and str(l[0].get("then", "")).begins_with("DC 16 CON save") and turn_of().bonus == true, l)
	await at_table("2024", ["Shining Smite"])
	hit = await cast("Shining Smite")
	ok("2024 Shining Smite: advantage on it, and Invisible no help, on the DM's card", hit.size() == 1 and str(hit[0].get("then", "")).contains("have advantage") and str(hit[0].then).contains("Invisible"), hit)

# ---------- Dragon's Breath and Flaming Sphere: your action or not ----------

func _whose() -> void:
	var net = Net.get_net(self)
	for x in [["2024", "Dragon's Breath", "Another creature", "You", "action", ["Fire"]], ["2014", "Flaming Sphere", "It ended its turn beside it", "You rammed it", "bonus", []], ["2024", "Flaming Sphere", "It ended its turn beside it", "You rammed it", "bonus", []]]:
		await at_table(x[0], [x[1]])
		await cast(x[1], 2, x[5])
		for mine in [false, true]:
			next_turn()
			net._out.clear()
			sh.roll_later(at(x[1]))
			await answered([x[3] if mine else x[2]])
			var p := pick_list()
			ok("%s %s, %s: who's in it" % [x[0], x[1], x[3] if mine else x[2]], p != null)
			if p != null:
				p._finish({"to": [{"kind": "token", "id": "g1", "name": "Goblin"}]})
			var l := await answered([])
			ok("…%s" % ("your " + x[4] if mine else "nothing of yours"), l.size() == 1 and l[0].save == true and (turn_of()[x[4]] == true) == mine, [l, turn_of()])
		sh.roll_later(at(x[1]))
		await answered([x[3]])
		ok("…once a turn", pick_list() == null)
		Fight.next(net.fight)
		sh.roll_later(at(x[1]))
		await _frames(6)
		ok("…off your turn: never yours, so not asked", pick_list() != null and _label(x[3]) == null)
		pick_list()._finish({"cancel": true})
		await _frames()
	ok("Dragon's Breath: its 15-ft cone, not Touch's 5", sh.harm_reach(Rules.compute({"identity": {}, "rules": "2024", "spells": [spell("Dragon's Breath", "2024")]}).spells[0]) == 15)

# ---------- Branding Smite, 2014: any weapon attack, one hit ----------

func _branding() -> void:
	await at_table("2014", ["Branding Smite"], {"items": [weapon("Longbow", "1d8", "Piercing", ["Two-Handed"], {"attack": "ranged", "range": 150, "longRange": 600})]})
	await cast("Branding Smite")
	for k in 2:
		Net.get_net(self)._out.clear()
		sh.roll_later(at("Branding Smite"))
		await _frames(6)
		var p := pick_list()
		if k == 1:
			ok("…its damage once a casting", p == null and _label_with("one hit for each casting") != null)
			break
		ok("2014 Branding Smite: as far as your bow", p != null and int(p.get("_reach")) == sh._weapon_reach() and sh._weapon_reach() == 600, [sh._weapon_reach()])
		if p != null:
			p._finish({"to": [{"kind": "token", "id": "g3", "name": "Far one"}]})
		ok("…sent", (await answered([])).size() == 1)
	next_turn()
	await cast("Branding Smite")
	sh.roll_later(at("Branding Smite"))
	await _frames(6)
	ok("…a new casting: again", pick_list() != null)
	if pick_list() != null:
		pick_list()._finish({"cancel": true})
	await _frames()

# ---------- Mirror Image: hits on a duplicate ----------

func _images() -> void:
	var net = Net.get_net(self)
	for y in ["2014", "2024"]:
		await at_table(y, ["Mirror Image"])
		await cast("Mirror Image")
		var me: Dictionary = net.ch
		var hp := func() -> int: return int(Rules.compute(net.ch).hitPoints.current)
		ok("%s Mirror Image: on Status, three of them" % y, ItemPlay.records(me).size() == 1 and ItemPlay.text_of(me, ItemPlay.records(me)[0]).begins_with("Mirror Image: 3 duplicates"), ItemPlay.records(me))
		var full: int = hp.call()
		var hit := {"from": "Ogre", "attack": "Greatclub", "dmg": 1, "type": "bludgeoning", "roll": 25, "ac": 12}
		net.take_hit(hit.merged({"id": "s" + y, "sees": true}))
		net.take_hit({"id": "f" + y, "from": "Fire", "dmg": 1, "type": "fire"})
		ok("…not with blindsight, nor from what isn't an attack", hp.call() == full - 2 and not ItemPlay.records(me)[0].has("left"), hp.call())
		seed(4)
		var need := {3: 6, 2: 8, 1: 11}
		var good := true
		var on := {3: 0, 2: 0, 1: 0}
		for i in 400:
			ItemPlay.add_spell(me, {"name": "Mirror Image", "from": "", "conc": "", "left": 1 + i % 3})
			var x: Dictionary = ItemPlay.image_hit(me, hit)
			var dice := RegEx.create_from_string("(?:d20 |d6 \\()([0-9, ]+)").search(x.said).get_string(1).split(", ", false)
			if y == "2014":
				dice = dice.slice(0, 1)  # (the other is what it needs)
			var top := 0
			for d in dice:
				top = maxi(top, int(d))
			on[1 + i % 3] += 1 if x.gone else 0
			good = good and x.gone == (top >= (3 if y == "2024" else need[1 + i % 3])) and (y == "2014" or dice.size() == 1 + i % 3) \
				and (int(ItemPlay.records(me)[0].left) if ItemPlay.records(me).size() else 0) == 1 + i % 3 - (1 if x.gone else 0)
		ok("…%s: each hit by its dice, one duplicate gone each time" % ("a d20, 6, 8 or 11 and up" if y == "2014" else "a d6 for each left, 3 or higher"), good and on[3] > on[2] and on[2] > on[1], on)
		ItemPlay.add_spell(me, {"name": "Mirror Image", "from": "", "conc": "", "left": 1})
		var last := {}
		var missed := {}
		for i in 20:
			me.state.damage = 0
			last = hit.merged({"id": "z" + y})
			net.take_hit(last)
			if ItemPlay.records(me).is_empty():
				break
			missed = last
		ok("…the last one gone, no damage: the spell is over", ItemPlay.records(me).is_empty() and hp.call() == full and int(last.taken) == 0)
		ok("…its words in the note, and no Shield for it", str(last.note).contains("a duplicate is hit instead, the last one") and load("res://core/reactions.gd").for_hit(me, "", last).is_empty(), last)
		ok("…a hit on you says so", missed.is_empty() or (int(missed.taken) == 1 and str(missed.note).ends_with("it's you")), missed)
		net._fix("z" + y, -1, "Undo")
		ok("…the DM's Undo brings it back", ItemPlay.records(me).size() == 1 and int(ItemPlay.records(me)[0].left) == 1, ItemPlay.records(me))
		if y == "2014":
			var low := false
			for i in 20:
				ItemPlay.add_spell(me, {"name": "Mirror Image", "from": "", "conc": "", "left": 3})
				me.state.damage = 0
				var h: Dictionary = hit.merged({"id": "l%d" % i, "roll": 11}, true)
				net.take_hit(h)
				if h.get("image", false):
					low = hp.call() == full and int(ItemPlay.records(me)[0].left) == 3 and str(h.note).contains("misses its AC of 12")
					break
			ok("…a roll under the duplicate's AC (10 + DEX): it stays, and you aren't hit", low)
	var DmCard = load("res://ui/dm_card.gd")
	ok("a creature with blindsight or truesight sees through it", DmCard.sees_true(null, {"art": "bat"}) and DmCard.sees_true(null, {"art": "couatl"}) and not DmCard.sees_true(null, {"art": "ogre"}))

# ---------- Prayer of Healing, 2024: a short rest's benefits, once until a long rest ----------

func _prayer() -> void:
	var net = Net.get_net(self)
	var more := {"resources": [{"id": "r1", "name": "Odd Trick", "max": 2, "used": 2, "reset": "short"}], "classes": [{"name": "Wizard", "level": 9, "hitDie": 6}]}
	for y in ["2014", "2024"]:
		await at_table(y, ["Prayer of Healing"], more)
		net.fight = {}
		var me: Dictionary = net.ch
		me.state["damage"] = 40
		sh._changed()
		await _frames()
		var l := await cast_on("Prayer of Healing", 2, ME)
		ok("%s Prayer of Healing on you: healed%s" % [y, ", your short-rest uses back" if y == "2024" else " only"], int(me.state.damage) < 40 and (int(me.resources[0].used) == 0) == (y == "2024"), [me.state, me.resources])
		ok("…%s" % ("the Hit Dice asked" if y == "2024" else "no Hit Dice asked"), (_label("Done") != null) == (y == "2024"))
		if y == "2024":
			tap(_up(_label("Roll")))
			await _frames(20)
			var was := int(me.state.damage)
			for lb in _labels(root):
				if str(lb.text).begins_with("Rest: HP") and lb.is_visible_in_tree():
					tap(_up(lb))
					break
			await _frames(6)
			ok("…spent and healed, with no hour of rest", int(me.state.damage) < was and int(me.classes[0].get("hitDiceUsed", 0)) == 1, [was, me.state, me.classes])
			me.resources[0].used = 2
			was = int(me.state.damage)
			await cast_on("Prayer of Healing", 2, ME)
			ok("…a second one does nothing", int(me.state.damage) == was and int(me.resources[0].used) == 2 and _label_with("since your last long rest") != null, me.state)
			sh._cast(at("Prayer of Healing"), 2)
			await _frames(6)
			net._out.clear()
			pick_list()._finish({"to": [{"kind": "player", "id": "dev2", "name": "Holt"}]})
			await _frames(6)
			var to_holt := sent(net).filter(func(m): return str(m).contains("Prayer of Healing") and str(m).contains("\"rest\": true"))
			ok("…Holt's device is told of the rest", to_holt.size() == 1, sent(net))
			Play.long_rest(me)
			me.state["damage"] = 30
			me.resources[0].used = 2
			net._heal_in({"id": "p1", "from": "Holt", "what": "Prayer of Healing", "n": 9, "rest": true})
			await _frames(6)
			ok("…from another after a long rest: healed, uses back, the Hit Dice asked", int(me.state.damage) == 21 and int(me.resources[0].used) == 0 and _label("Done") != null, [me.state, me.resources])
			net._heal_in({"id": "p2", "from": "Holt", "what": "Prayer of Healing", "n": 9, "rest": true})
			ok("…and only once", int(me.state.damage) == 21)
			net._heal_fix_in("p1")
			net._heal_in({"id": "p3", "from": "Holt", "what": "Prayer of Healing", "n": 9, "rest": true})
			ok("…taken back by the DM, the next one helps", int(me.state.damage) == 21 and net.log_entry("p3").get("got", 0) == 9, [me.state, net.log_entry("p1"), net.log_entry("p3")])
