# The level 2 spells (ui/sheet.gd _cast, roll_later; core/item_play.gd; core/table_net.gd; ui/hit_card.gd): what the
# SRD read of them found wrong (docs/srd/spells-2.md, 2026-12-25). Magic Missile's targets too, level 1's.
# With tests/mastery_check.gd's table and helpers. Through tests/all.sh (spells_two): its own settings.
extends "res://tests/mastery_check.gd"

const Play := preload("res://core/play.gd")
const SrdSpells := preload("res://core/srd_spells.gd")
const ItemPlay := preload("res://core/item_play.gd")
const InApp := preload("res://core/in_app.gd")
const U := preload("res://core/util.gd")
const ALL_OF_THEM := 46

var sh: Node = null

func _run() -> void:
	await _weapon()
	await _blade()
	await _rays()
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
		var l = _label(w)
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
