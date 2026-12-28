# Eleven leads read from the code on 2026-12-28, the sheet's part: moving Hunter's Mark or Hex, a melee spell attack made
# from afar, a summoned weapon's own target, one damage roll's bonus (Empowered Evocation, Elemental Affinity), 2014's
# Infernal Legacy, 2024's Divine Smite when no spell can be cast, Pass without Trace's many, and what a beast's shape keeps
# (AC, speed, its size). Through tests/all.sh (srd_1228_sheet): its own settings.
extends "res://tests/duet_spells_check.gd"

const Hide := preload("res://core/hide.gd")

const ALL_1228 := 106

func _run() -> void:
	await _mark()
	await _afar()
	await _its_own()
	await _once()
	_legacy()
	await _no_smite()
	await _rays()
	await _knife()
	_trace()
	_shape()
	_carries()
	if ran != ALL_1228:
		print("FAIL %d checks ran, not %d: one crashed on the way (or ALL_1228 is old)" % [ran, ALL_1228])
		failed += 1
	print("srd_1228_sheet: %d failed" % failed)
	quit(1 if failed else 0)

func tok(id: String) -> Dictionary:
	return Net.get_net(self).table_token(id)

# What a line on the sheet's message says: the last one with these words.
func said(words: String) -> String:
	var l := _labels(root).filter(func(x): return str(x.text).contains(words) and x.is_visible_in_tree())
	return str(l[-1].text) if l.size() else ""

# ---------- 1: the mark moves with the bonus action, once the marked one is down ----------

func _mark() -> void:
	for x in [["2014", "Hunter's Mark"], ["2024", "Hunter's Mark"], ["2024", "Hex"]]:
		await at_table(x[0], [x[1]])
		var net = Net.get_net(self)
		var on := func() -> String: return str(SrdSpells.mark_of(net.ch, x[1]).get("id", ""))
		var move := func(to: String) -> bool:
			net.alert = {}
			sh.move_mark()
			await _frames(6)
			var p := _target_list()
			var asked := p != null  # (freed once it's finished)
			if asked:
				p._finish({"id": to, "name": to})
			await _frames(6)
			return asked
		Play.concentrate(net.ch, x[1])
		net.turn_use("bonus", "Bonus: " + x[1])
		ok("%s %s, nobody marked yet: picked, the bonus action gone or not" % x, await move.call("g1") and on.call() == "g1", [on.call(), net.alert])
		next_turn()
		ok("…it's up: the mark stays, and why", not await move.call("g2") and on.call() == "g1" and str(net.alert.get("text", "")).contains("0 hit points") and turn_of().bonus == false, [net.alert, turn_of()])
		tok("g1")["hp"] = 0
		ok("…down: it moves, for the bonus action", await move.call("g2") and on.call() == "g2" and turn_of().bonus == true, [on.call(), turn_of()])
		tok("g2")["hp"] = 0
		ok("…once a turn", not await move.call("g3") and on.call() == "g2" and str(net.alert.get("text", "")).contains("bonus action"), net.alert)
		Fight.next(net.fight)
		ok("…nor on another's turn", not await move.call("g3") and on.call() == "g2" and str(net.alert.get("text", "")).contains("Not your turn"), net.alert)
		next_turn()
		net.ch.maps[0].tokens = net.ch.maps[0].tokens.filter(func(tk): return str(tk.id) != "g2")
		ok("…gone from the map: it moves", await move.call("g3") and on.call() == "g3", net.alert)
		# The turn goes on while it's asked who: nothing moved.
		next_turn()
		tok("g3")["hp"] = 0
		sh.move_mark()
		await _frames(6)
		Fight.next(net.fight)
		var p := _target_list()
		var up := p != null
		if up:
			p._finish({"id": "g1", "name": "g1"})
		await _frames(6)
		ok("…asked, and the turn went on: it stays", up and on.call() == "g3", on.call())
		net.fight = {}
		net.alert = {}
		sh.move_mark()
		await _frames(6)
		ok("…out of a fight: no word against it", net.alert.is_empty(), net.alert)
		await _close()

# ---------- 2: a melee spell attack from afar isn't a ranged one ----------

func _afar() -> void:
	for x in [["2014", "Spiritual Weapon"], ["2024", "Spiritual Weapon"], ["2014", "Arcane Sword"], ["2024", "Arcane Sword"], ["2014", "Arcane Hand"], ["2024", "Arcane Hand"], ["2024", "Conjure Fey"],
			["2014", "Thorn Whip"], ["2024", "Chill Touch"]]:
		await at_table(x[0], [x[1]] if x[1] != "Thorn Whip" else [])
		var net = Net.get_net(self)
		if x[1] == "Thorn Whip":  # one the player typed in, as D&D Beyond's import has it
			net.ch.spells.append({"name": x[1], "level": 0, "attack": "melee", "prepared": true, "ability": "int", "source": "Wizard", "range": {"origin": "Ranged", "feet": 30}, "damage": {"dice": "1d6", "type": "piercing"}, "castingTime": "1 action"})
			sh.rebuild()
			await _frames()
		net.ch.maps[0].tokens[0].target = "g3"
		var sp: Dictionary = sh.s.spells[at(x[1])]
		var fx: Dictionary = sh._target_fx(sh._spell_aim(sp))
		ok("%s %s: a goblin beside you is no matter" % x, U_ag(fx, "dis").is_empty() and sh._melee_now(x[1]), fx)
	for y in ["2014", "2024"]:
		await at_table(y, ["Fire Bolt", "Spiritual Weapon"])
		var net = Net.get_net(self)
		net.ch.maps[0].tokens[0].target = "g3"
		var fx: Dictionary = sh._target_fx(sh._spell_aim(sh.s.spells[0]))
		ok("%s Fire Bolt: it is" % y, str(U_ag(fx, "dis")).contains("within 5 ft of you") and not sh._melee_now("Fire Bolt"), fx)
		net.ch.spells[1]["attack"] = "ranged"  # as a PDF's import guessed it
		sh.rebuild()
		await _frames()
		fx = sh._target_fx(sh._spell_aim(sh.s.spells[1]))
		ok("…a Spiritual Weapon from a PDF: not", U_ag(fx, "dis").is_empty(), fx)

static func U_ag(d: Dictionary, k: String) -> Array:
	return d.get(k, []) if d.get(k) is Array else []

# ---------- 3: a summoned weapon looks at the one it attacks ----------

# The weapon's turn at `to` (a natural 1 again on the next turn): what went to the DM.
func weapon_turn(n: String, to: String, form := "") -> Dictionary:
	var net = Net.get_net(self)
	for k in 8:
		next_turn()
		sent(net)
		sh.summon_turn(n, form)
		await _frames(6)
		var p := _target_list()
		if p == null:
			return {}
		p._finish({"id": to, "name": to})
		for i in 60:
			await process_frame
			var l := attacks_in(sent(net))
			if l.size():
				await _frames(4)
				return l[0]
	return {}

func stands(n: String) -> void:
	var net = Net.get_net(self)
	net.ch.maps[0].tokens.append({"id": SrdSpells.summons_on(net.ch)[0].id, "name": n, "of": "eri", "c": 7, "r": 6})  # beside the two goblins

func _its_own() -> void:
	for y in ["2014", "2024"]:
		await at_table(y, ["Spiritual Weapon"])
		var net = Net.get_net(self)
		await cast("Spiritual Weapon")
		stands("Spiritual Weapon")
		Fight.entry(net.fight, "g1").conds = [{"n": "Restrained", "left": -1}]  # my own target
		var a := await weapon_turn("Spiritual Weapon", "g2")
		ok("%s Spiritual Weapon at Grik: the Goblin's Restrained is no matter" % y, str(a.get("to_id", "")) == "g2" and sh._last_d20.dice.size() == 1, [a, sh._last_d20])
		a = await weapon_turn("Spiritual Weapon", "g1")
		ok("…at the Goblin: advantage", str(a.get("to_id", "")) == "g1" and sh._last_d20.dice.size() == 2, [a, sh._last_d20])
		Fight.entry(net.fight, "g1").conds = []
		Fight.entry(net.fight, "g2").conds = [{"n": "Paralyzed", "left": -1}]
		a = await weapon_turn("Spiritual Weapon", "g2")
		ok("…at a Paralyzed Grik, beside you: advantage, and a critical hit if it hits", sh._last_d20.dice.size() == 2 and a.get("critical", false) == true and said("Damage: ").contains("2d8"), [a, said("Damage: ")])
		ok("…and it's his alone: your next roll is at your target", sh._ray_at.is_empty() and sh._aimed(net).id == "g1", sh._ray_at)
	# Hidden (2014) from Grik, whom the weapon attacks, not from the Goblin, my own target; and my last attack on Grik missed.
	await at_table("2014", ["Spiritual Weapon"])
	var net = Net.get_net(self)
	var aim: Dictionary = sh._spell_aim(sh.s.spells[0])
	Hide.start(net.ch, 7)  # a goblin's passive Perception: 9, 4 while Poisoned
	Fight.entry(net.fight, "g2").conds = [{"n": "Poisoned", "left": -1}]
	sh._studied = {"g2": {"log": "", "nat1": true, "fight": sh._fight_id(), "till": 99}}
	ok("(test) the Goblin notices you there", str(await sh._hit_roll(5, "x", aim)).contains("notices") and sh._studied.has("g2"))
	Hide.start(net.ch, 7)
	sh._ray_at = tok("g2")
	var h := str(await sh._hit_roll(5, "x", aim))
	ok("Grik doesn't, whom it attacks: advantage", not h.contains("notices") and sh._last_d20.dice.size() == 2, h)
	ok("…with Studied Attacks, after the miss on him: used up", h.contains("Studied Attacks") and not sh._studied.has("g2"), h)

# ---------- 4: Empowered Evocation, on one damage roll of the spell ----------

func _once() -> void:
	for x in [["2014", "Arcane Sword", 7, "3d10", 0], ["2024", "Arcane Sword", 7, "4d12", 4], ["2014", "Arcane Hand", 5, "4d8", 0], ["2024", "Arcane Hand", 5, "5d8", 0]]:
		var bare: String = x[3] + (" + %d" % x[4] if x[4] else "")
		await at_table(x[0], [x[1]], {"features": [{"name": "Empowered Evocation"}]}, 13)
		var net = Net.get_net(self)
		for k in range(5, 30):  # (one that's no natural 1)
			seed(k)
			if (await cast(x[1], x[2], ["Fist"] if x[1] == "Arcane Hand" else [])).size():
				break
			net.turn = {}
			await at_table(x[0], [x[1]], {"features": [{"name": "Empowered Evocation"}]}, 13)
		ok("%s %s, cast by an evoker: INT once" % [x[0], x[1]], net.ch.spells[0].get("onceUsed", false) == true, said("Damage: "))
		stands(x[1])
		var a := await weapon_turn(x[1], "g1")
		var n := said("Damage: ")
		ok("…its next hit: no INT more", not a.is_empty() and _plus(n) == x[4], n)
		if x[1] != "Arcane Hand":
			continue
		await at_table(x[0], [x[1]], {"features": [{"name": "Empowered Evocation"}]}, 13)
		await cast(x[1], 5, ["Grapple"])
		stands(x[1])
		a = await weapon_turn(x[1], "g1", "Crush")
		n = said("Damage: ")
		ok("…cast to grapple: its crush has it", a.get("type", "") == "bludgeoning" and _plus(n) == 8, n)
		a = await weapon_turn(x[1], "g1", "Crush")
		n = said("Damage: ")
		ok("…the next crush its own 4 alone", _plus(n) == 4, n)

# "Damage: 3d10 (1, 2, 3) + 4 = 10 force": 4.
func _plus(line: String) -> int:
	var m := RegEx.create_from_string("\\) \\+ (\\d+) =").search(line)
	return int(m.get_string(1)) if m != null else 0

# ---------- 5 and 8: a 2014 tiefling's Infernal Legacy ----------

func _legacy() -> void:
	var row := func(ch: Dictionary, n: String) -> int: return ch.spells.find_custom(func(x): return str(x.name) == n)
	var hit := {"roll": 15, "from": "Ogre", "dmg": 5, "type": "bludgeoning"}
	var burn := func(ch: Dictionary) -> String:
		for r in Reactions.for_hit(ch, "bludgeoning", hit):
			if str(r.name) == "Hellish Rebuke":
				return "%s, %s" % [r.cost, str(Reactions.use(ch, r, hit).dice).get_slice(" ", 0)]
		return ""
	var f: Dictionary = Maker.make({"year": "2014", "class": "Fighter", "species": "Tiefling", "level": 5})
	var i: int = row.call(f, "Hellish Rebuke")
	ok("2014 tiefling fighter: Hellish Rebuke \"as a 2nd-level spell\"", Play.quick_level(f, i) == 2 and burn.call(f) == "1 use, 3d10", f.spells[i])
	ok("…and no more: SRD 5.1 gives no slots for it", burn.call(f) == "" and Play.cast(f, i) == -1 and Play.quick_level(f, i) == -1)
	var f2: Dictionary = Maker.make({"year": "2014", "class": "Fighter", "species": "Tiefling", "level": 5})
	ok("…cast from the list: level 2 too, and Undo gives it back", Play.cast(f2, i) == 2 and Play.unspend(f2, Play.last_spent) == "a use of Hellish Rebuke" and Play.can_cast(f2, i))
	ok("…Darkness at its own level", Play.cast(f2, row.call(f2, "Darkness")) == 2 and Play.cast(f2, row.call(f2, "Darkness")) == -1)
	# A warlock who knew both before: their species' free cast comes on the same row.
	var w: Dictionary = Maker.make({"year": "2014", "class": "Warlock", "species": "Human", "level": 5})
	for n in ["Hellish Rebuke", "Darkness"]:
		w.spells = w.spells.filter(func(x): return str(x.name) != n) + [Maker._class_spell(SrdSpells.find(n, "2014"), "Warlock").merged({"alwaysPrepared": false}, true)]
		Maker._own_spell(w, {"name": n, "once": true}, "Tiefling", "cha")
	i = row.call(w, "Hellish Rebuke")
	ok("2014 tiefling warlock 5: one row, a free cast", w.spells.filter(func(x): return str(x.name) == "Hellish Rebuke").size() == 1 and burn.call(w) == "1 use, 3d10", w.spells[i])
	ok("…then with a pact slot, level 3: 4d10", burn.call(w) == "1 pact slot, 4d10" and int(w.spellSlots.pact.used) == 1, w.spellSlots)
	i = row.call(w, "Darkness")
	ok("…Darkness: free, then the other slot, then no more", Play.cast(w, i) == 2 and Play.can_cast(w, i) and Play.cast(w, i) == 3 and int(w.spellSlots.pact.used) == 2 and Play.cast(w, i) == -1, w.spellSlots)
	var t24: Dictionary = Maker.make({"year": "2024", "class": "Fighter", "species": "Tiefling", "level": 5})
	i = row.call(t24, "Hellish Rebuke")
	if i < 0:  # another legacy's by default
		Maker._own_spell(t24, {"name": "Hellish Rebuke", "once": true}, "Tiefling", "cha")
		i = row.call(t24, "Hellish Rebuke")
	ok("2024's: at level 1, 2d10", Play.quick_level(t24, i) == 1 and burn.call(t24) == "1 use, 2d10", t24.spells[i])

# ---------- 6: 2024's Divine Smite is a spell ----------

func _no_smite() -> void:
	var net = Net.get_net(self)
	var pal := {"classes": [{"name": "Paladin", "level": 5, "hitDie": 10}, {"name": "Barbarian", "level": 1, "hitDie": 12}, {"name": "Druid", "level": 2, "hitDie": 8}]}
	for y in ["2014", "2024"]:
		for how in ["", "Rage", "Wolf", "armor"]:
			await at_table(y, [], pal)
			match how:
				"Rage":
					net.ch.state["effects"] = ["Rage"]
				"Wolf":
					Play.take_shape(net.ch, "wolf", "Wolf", 11, false)
				"armor":
					net.ch.items = [{"id": "cm", "name": "Chain Mail", "equipped": true, "armor": {"type": "heavy", "ac": 16}}]
			sh._smite_roll({"name": "Longsword", "kind": "weapon"}, false, net)
			await _frames(6)
			var l := _label("No smite")
			ok("%s Divine Smite, %s: %s" % [y, how if how != "" else "nothing in the way", "asked" if how == "" or y == "2014" else "no spell now, not asked"], (l != null) == (how == "" or y == "2014"))
			if l != null:
				tap(_up(l))
				await _frames(6)

# ---------- 7: one damage roll's bonus, on Prismatic Spray and Ice Knife's burst ----------

const EVOKER := {"features": [{"name": "Empowered Evocation"}]}

static func drake(typ: String) -> Dictionary:
	return {"features": [{"name": "Elemental Affinity"}], "modifiers": [{"type": "resistance", "subType": typ, "from": "Elemental Affinity"}], "classes": [{"name": "Sorcerer", "level": 13, "hitDie": 6}],
		"abilities": {"str": {"base": 10}, "dex": {"base": 14}, "con": {"base": 12}, "int": {"base": 10}, "wis": {"base": 10}, "cha": {"base": 18}}}

func _rays() -> void:
	var many := range(24).map(func(k): return {"id": "m%d" % k, "name": "M%d" % k, "c": k, "r": 1})
	for y in ["2014", "2024"]:
		var dice := "10d6" if y == "2014" else "12d6"
		for who in [["an evoker", EVOKER, ""], ["a red dragon's sorcerer", drake("fire"), "Red"]]:
			await at_table(y, ["Prismatic Spray"], who[1], 13)
			seed(3)
			var r: Dictionary = await sh._prismatic(sh.s.spells[0], {"origin": [1, 1], "monsters": many})
			var rolls: Array = r.lines.filter(func(x): return str(x[0]).contains(dice)).map(func(x): return str(x[0]))
			var up := rolls.filter(func(x): return _plus(x) == 4)
			ok("%s Prismatic Spray, %s: + 4 on one ray's roll" % [y, who[0]], rolls.size() >= 4 and up.size() == 1 and up[0].begins_with(who[2]), rolls)
	await at_table("2024", ["Prismatic Spray"], {}, 13)
	seed(3)
	var r0: Dictionary = await sh._prismatic(sh.s.spells[0], {"origin": [1, 1], "monsters": many})
	ok("…anyone else: none", r0.lines.all(func(x): return _plus(str(x[0])) == 0), r0.lines)

func _knife() -> void:
	var net = Net.get_net(self)
	for x in [["cold", 4], ["fire", 0]]:
		await at_table("2024", ["Ice Knife"], drake(x[0]), 13)
		seed(4)
		await cast("Ice Knife", 1)
		var first := said("Damage: ")
		var p := pick_list()
		var up := p != null
		if up:
			p._finish({"to": [{"kind": "token", "id": "g1", "name": "Goblin"}]})
		await _frames(12)
		var burst := said("Damage: 2d6")
		ok("2024 Ice Knife, a sorcerer of %s: + %d on the burst" % x, up and burst != "" and _plus(burst) == x[1], [first, burst])
		ok("…its 1d10 piercing: none", first.contains("1d10") and _plus(first) == 0, first)
	await at_table("2024", ["Ice Knife"], drake("cold"), 13)
	net.role = ""
	seed(4)
	await cast("Ice Knife", 1)
	ok("…with no table, the burst beside it: + 4", _plus(said("It bursts")) == 4, said("It bursts"))
	# Once: Acid Arrow's second splash only when the arrow's own roll hasn't had it.
	await at_table("2014", ["Acid Arrow"], EVOKER, 13)
	seed(4)
	await cast("Acid Arrow", 2)
	var first_acid := said("Damage: ")
	sh.roll_later(0)
	await _frames(6)
	if pick_list() != null:
		pick_list()._finish({"to": [{"kind": "token", "id": "g1", "name": "Goblin"}]})
	await _frames(12)
	ok("2014 Acid Arrow, an evoker's: + 4 on the arrow, not on the splash after", _plus(first_acid) == 4 and said("Damage: 2d4") != "" and _plus(said("Damage: 2d4")) == 0, [first_acid, said("Damage: 2d4")])

# ---------- 9: each creature you choose ----------

func _trace() -> void:
	for y in ["2014", "2024"]:
		ok("%s Pass without Trace: no number of them, within 30 ft" % y, int(InApp.buff_of("Pass without Trace", y).who) == 99 and int(InApp.buff_of("Pass without Trace", y).reach) == 30)

# ---------- 10: your class's AC and speed, in a beast's shape ----------

func _shape() -> void:
	var in_shape := func(ch: Dictionary, key: String) -> Array:
		Play.take_shape(ch, key, key, 5, false)
		var c: Dictionary = Rules.compute(ch)
		return [int(c.armorClass.total), int(c.speeds[0].value)]
	var made := func(y: String, cls: String, sp := "Human") -> Dictionary:
		var ch: Dictionary = Maker.make({"year": y, "class": cls, "species": sp, "level": 6})
		ch.abilities.wis.base = 18
		return ch
	for y in ["2014", "2024"]:
		var bear := 11  # both years' brown bear: AC 11, DEX 10 or 12, CON 16 or 15, 40 ft
		var plain: Array = in_shape.call(made.call(y, "Fighter"), "brown-bear")
		ok("(test) %s a fighter as a Brown Bear: AC %d, 40 ft" % [y, bear], plain == [bear, 40], plain)
		var b: Dictionary = made.call(y, "Barbarian")
		var got: Array = in_shape.call(b, "brown-bear")
		var ab: Dictionary = Rules.compute(b).abilities
		ok("%s a barbarian: 10 + its DEX + its CON, and 10 ft faster" % y, got == [10 + int(ab.dex.mod) + int(ab.con.mod), 50] and got[0] == 13, [got, ab.dex.mod, ab.con.mod])
		var wis := int(Rules.compute(made.call(y, "Monk")).abilities.wis.mod)
		got = in_shape.call(made.call(y, "Monk", "Elf"), "wolf")
		ok("%s a monk 6 as a Wolf: its DEX, your own WIS; 15 ft faster" % y, got == [10 + 2 + wis, 55], got)
		b.state.shape.key = "elephant"
		ok("…its own hide when that's better: an Elephant's 12", int(Rules.compute(b).armorClass.total) == maxi(12, 10 + int(Rules.compute(b).abilities.dex.mod) + int(Rules.compute(b).abilities.con.mod)), Rules.compute(b).armorClass)
	var m: Dictionary = made.call("2014", "Fighter")
	Play.take_shape(m, "brown-bear", "Brown Bear", 5, false)
	ItemPlay.add_spell(m, {"name": "Mage Armor", "level": 1, "by": "", "from": "", "conc": "", "rounds": 0, "hours": 8.0})
	ok("Mage Armor on the bear: 13 + its DEX", int(Rules.compute(m).armorClass.total) == 13, Rules.compute(m).armorClass)

# ---------- 11: the beast's size carries ----------

func _carries() -> void:
	for y in ["2014", "2024"]:
		var ch: Dictionary = Maker.make({"year": y, "class": "Druid", "species": "Human", "level": 4})
		var cap := func(key: String) -> float:
			Play.take_shape(ch, key, key, 5, false)
			var c: Dictionary = Rules.compute(ch)
			return float(c.weight.capacity) / int(c.abilities.str.score)
		ok("%s in a beast's shape: a Riding Horse 30 x its Strength, a Wolf 15, a Rat 7.5" % y, [cap.call("riding-horse"), cap.call("wolf"), cap.call("rat")] == [30.0, 15.0, 7.5], [cap.call("riding-horse"), cap.call("wolf"), cap.call("rat")])
		ch.features.append({"name": "Powerful Build"})
		ok("…with Powerful Build, a Riding Horse: %s" % ("60, 2014 keeps what your race gives" if y == "2014" else "30, 2024 doesn't keep a species' trait"), cap.call("riding-horse") == (60.0 if y == "2014" else 30.0), cap.call("riding-horse"))
