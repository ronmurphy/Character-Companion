# Claude Duet's list of 2026-12-27, the players' part: Weakened's die off darts and rays, Rage in a beast's shape, 2024's
# Sleep on an elf, a monster that found who's hiding, a Web on one already held, Nick while Slowed, Deflect Missiles and
# spells, a changed size with a Heavy weapon, items (an Animated Shield, a Crystal Ball, two potions, a Candle of
# Invocation), Cat's Grace, the land's Misty Step and an elf's own; and the user's ruling on the Arcane Hand's crush.
# Through tests/all.sh (duet_1227): its own settings. The monsters' part: tests/duet_1227m_check.gd.
extends "res://tests/duet_spells_check.gd"

const Metamagic := preload("res://core/metamagic.gd")
const Effects := preload("res://core/effects.gd")
const Hide := preload("res://core/hide.gd")
const Opp := preload("res://core/opp.gd")
const ItemRules := preload("res://core/item_rules.gd")
const ItemSpells := preload("res://core/item_spells.gd")
const Walls := preload("res://core/walls.gd")
const LevelUp := preload("res://core/level_up.gd")
const THESE := 130

func _run() -> void:
	await _crush()
	await _weak()
	_again()
	_beast()
	await _sleep()
	await _found()
	await _held()
	await _slowed()
	_missile()
	_heavy()
	await _shield()
	await _ball()
	await _cat()
	_potions()
	_land()
	_candle()
	_wound()
	if ran != THESE:
		print("FAIL %d checks ran, not %d: one crashed on the way (or THESE is old)" % [ran, THESE])
		failed += 1
	print("duet_1227: %d failed" % failed)
	quit(1 if failed else 0)

# ---------- the user's ruling: the crush may come on the turn it's cast, nothing else of the hand ----------

func _crush() -> void:
	var net = Net.get_net(self)
	for y in ["2014", "2024"]:
		await at_table(y, ["Arcane Hand"])
		await cast("Arcane Hand", 5, ["Grapple"])
		net.ch.maps[0].tokens.append({"id": SrdSpells.summons_on(net.ch)[0].id, "name": "Arcane Hand", "of": "eri", "c": 6, "r": 4})
		for form in ["", "Push", "Grapple"]:
			net.alert = {}
			sh.summon_turn("Arcane Hand", form)
			await _frames(6)
			ok("%s Arcane Hand, the turn it's cast: no second %s" % [y, form if form != "" else "Fist"], not _asked() and str(net.alert.get("text", "")).contains("later turns"), net.alert)
			await _close()
		net.alert = {}
		sent(net)
		sh.summon_turn("Arcane Hand", "Crush")
		await _frames(6)
		ok("…its crush may", _asked() and not str(net.alert.get("text", "")).contains("later turns"), net.alert)
		var p := _target_list()
		if p != null:
			p._finish({"id": "g1", "name": "Goblin"})
		for i in 200:
			await process_frame
			if net._out.any(func(m): return str(m).contains("attack")):
				break
		await _frames(12)
		var l := attacks_in(sent(net))
		var most := (24 if y == "2024" else 12) + 4
		ok("…%dd6 + 4 bludgeoning, for the bonus action" % (4 if y == "2024" else 2), l.size() == 1 and str(l[0].type) == "bludgeoning" and int(l[0].dmg) in range(6, most + 1) and turn_of().get("bonus", false) == true, [l, turn_of()])
		net.alert = {}
		sh.summon_turn("Arcane Hand", "Crush")
		await _frames(6)
		ok("…once: the bonus action is gone", not _asked(), net.alert)
		await _close()

# ---------- 1: Weakened's d8 off each dart and ray ----------

func _weak() -> void:
	var net = Net.get_net(self)
	for word in ["", "Weakened −1d8"]:
		await at_table("2024", ["Magic Missile", "Scorching Ray"])
		if word != "":
			Play.set_condition(net.ch, word, true)
		var off := 0
		var n := 0
		for i in 6:
			seed(40 + i)
			var l := await cast("Magic Missile", 1, ["The rest at Goblin"])
			for r in l:
				n += int(r.dmg)
			next_turn()
		if word == "":
			ok("Magic Missile at one, six times: 6 to 15 each", n >= 36 and n <= 90, n)
		else:
			ok("…Weakened: 1d8 less on each dart", n < 36, n)
			ok("…and it says so", _label_with("Weakened: 1d8 off each") != null)
		seed(19)  # (a ray that Weakened leaves nothing of isn't sent, as a sword's isn't)
		var l2 := await cast("Scorching Ray", 2, ["Grik", "Far one"])
		for r in l2:
			off += int(str(r.rolls).contains("Weakened"))
		ok("Scorching Ray%s" % (": nothing off" if word == "" else ", Weakened: a die off each ray"), l2.size() >= 2 and off == (0 if word == "" else l2.size()), l2.map(func(r): return r.rolls))

# ---------- 2: Empowered Spell doesn't give Weakened's die back ----------

func _again() -> void:
	var a := Metamagic.again("3d6 (1, 2, 6) = 9, less 1d8 (4) = 4 (Weakened): 5", {0: 5})
	ok("Empowered: the new dice, Weakened's d8 still off", int(a[1]) == 9 and str(a[0]).contains("= 13, less 1d8 (4) = 4 (Weakened): 9"), a)
	ok("…never under 0", int(Metamagic.again("1d6 (6) = 6, less 1d8 (8) = 8 (Weakened): 0", {0: 1})[1]) == 0)
	ok("…not Weakened: as before", int(Metamagic.again("3d6 (1, 2, 6) = 9", {0: 5})[1]) == 13)
	ok("…one's own dice typed: the same", Metamagic.still_less(", less 1d8 (4) = 4 (Weakened): 5", 20) == [", less 1d8 (4) = 4 (Weakened): 16", 16], Metamagic.still_less(", less 1d8 (4) = 4 (Weakened): 5", 20))

# ---------- 3: 2014's Rage in a beast's shape ----------

func _beast() -> void:
	for y in ["2014", "2024"]:
		var b := hero("Barbarian", 5, [], y, {"features": [{"name": "Rage"}], "resources": [{"name": "Rage", "max": 3, "used": 0, "reset": "long"}]})
		b.classes.append({"name": "Druid", "level": 5, "hitDie": 8})
		b.state["shape"] = {"key": "brown-bear", "name": "Brown Bear"}
		var dice := func() -> Array: return Rules.compute(b).attacks.map(func(a): return str(a.damage))
		var calm: Array = dice.call()
		Effects.set_on(b, "Rage", true)
		var mad: Array = dice.call()
		var more: bool = calm.size() > 0 and range(calm.size()).all(func(i): return _plus(mad[i]) == _plus(calm[i]) + 2)
		ok("%s a raging brown bear's claws and bite: %s" % [y, "2 more" if y == "2014" else "no more (a weapon's or an Unarmed Strike's only)"], more if y == "2014" else mad == calm and calm.size() > 0, [calm, mad])

static func _plus(d: String) -> int:
	var m := RegEx.create_from_string("d\\d+\\s*([+-])\\s*(\\d+)").search(d)
	return 0 if m == null else int(m.get_string(1) + m.get_string(2))

# ---------- 5: 2024's Sleep on one who doesn't sleep ----------

func _sleep() -> void:
	var net = Net.get_net(self)
	var n := 0
	for x in [["Elf", {}, true], ["Human", {}, false], ["Human", {"modifiers": [{"type": "immunity", "subType": "exhaustion", "source": "A ring"}]}, true], ["Half-Orc", {}, false]]:
		await at_table("2024", [], x[1])
		net.ch.identity["species"] = x[0]
		n += 1
		net._hit_in({"id": "sl%d" % n, "from": "Holt's Sleep", "attack": "Sleep", "to": "Eri", "from_dev": "dev2", "save_ab": "wis", "dc": 30, "dmg": 0, "save_only": true, "cond_fail": "Incapacitated", "conc": true, "ed": "2024"})
		await _frames(8)
		var pad := await _roll_save(2)
		ok("2024 Sleep, %s%s: %s" % [x[0], " who can't be exhausted" if x[1].size() else "", "it does nothing" if x[2] else "a save"], pad != x[2] and Play.has_condition(net.ch, "Incapacitated") != x[2], [pad, Play.conditions(net.ch)])

# ---------- 6: a monster that found who's hiding ----------

func _found() -> void:
	var net = Net.get_net(self)
	for y in ["2014", "2024"]:
		await at_table(y, [])
		var toks: Array = net.ch.maps[0].tokens
		toks[2].merge({"art": "adult-red-dragon", "ed": y}, true)
		toks[1]["ed"] = y
		var who := func() -> Array: return Opp.able(net, net.ch.maps[0], toks[0], {"mine": true, "hid": Hide.total(net.ch)}).map(func(k): return str(toks[k].id))
		ok("%s, not hidden: all three may" % y, who.call() == ["g1", "g2", "g3"], who.call())
		Hide.start(net.ch, 18)
		Fight.set_cond(net.fight, "eri", "Invisible", y == "2024")  # (as the host's fight has it: 2024's hidden is Invisible)
		ok("…hidden with 18: only the dragon, which notices", who.call() == ["g2"], [who.call(), Play.conditions(net.ch)])
		Hide.stop(net.ch)
		Play.set_condition(net.ch, "Invisible", true)
		Fight.set_cond(net.fight, "eri", "Invisible", true)
		# (Its blindsight counts as seeing: the owner, 2027-01-01. The map's stripes don't show which monster has it.)
		ok("…really invisible: only the dragon, by its blindsight", who.call() == ["g2"], who.call())
		ok("…and the stripes show none of them", Opp.able(net, net.ch.maps[0], toks[0], {"mine": true, "hid": Hide.total(net.ch), "stripes": true}).is_empty())

# ---------- 7: a Web's save for one held by something else ----------

func _held() -> void:
	var net = Net.get_net(self)
	await at_table("2024", [])
	var me: Dictionary = net.ch
	net.fight.cur = "g1"
	net._buzz_turn()
	net.combat_log.append({"k": "area", "id": "a1", "name": "Web", "dev": "dev2", "shape": "sphere", "feet": 20, "c": 5.0, "r": 5.0})
	Play.set_condition(me, "Restrained", true)
	net._conds_at = -5000
	net._fight_tick()
	net._hit_in({"id": "w1", "from": "Holt's Web", "attack": "Web", "to": "Eri", "from_dev": "dev2", "save_ab": "dex", "dc": 30, "dmg": 0, "save_only": true, "cond_fail": "Restrained", "conc": true, "at_turn": true, "ed": "2024"})
	await _frames()
	_my_turn_in(3)
	ok("in a Web, Restrained by manacles: the save all the same", await _roll_save(2))
	_my_turn_in(4)
	ok("…caught by the Web too: no more", not await _roll_save(2), [Play.conditions(me), net.my_entry()])
	# A creature, on the DM's device.
	var e := Fight.entry(net.fight, "g1")
	Fight.set_cond(net.fight, "g1", "Restrained", true)
	ok("a goblin held by a rope isn't held by the Web", not Fight.held_from(e, "Restrained", "Web"), e)
	Fight.set_cond(net.fight, "g1", "Restrained", false)
	Fight.set_cond(net.fight, "g1", "Restrained", true)
	e["by_spell"] = {"Restrained": {"dev": "dev2", "spell": "Web"}}
	ok("…by the Web: it is", Fight.held_from(e, "Restrained", "Web") and not Fight.held_from(e, "Restrained", "Entangle"), e)

# ---------- 8: 2024's Slow and Nick ----------

func _slowed() -> void:
	var net = Net.get_net(self)
	for slow in [false, true]:
		await at_table("2024", [], {"classes": [{"name": "Rogue", "level": 5, "hitDie": 8}], "features": [{"name": "Weapon Mastery"}],
			"items": [weapon("Shortsword", "1d6", "Piercing", ["Finesse", "Light"]), weapon("Dagger", "1d4", "Piercing", ["Finesse", "Light"])]})
		var ui = load("res://ui/turn_ui.gd").new()
		root.add_child(ui)
		ui.net = net
		ui.active = true
		ui.set_character(net.ch, "obsidian")
		await _frames()
		if slow:
			Play.set_condition(net.ch, load("res://core/lasting.gd").SLOWED, true)
		seed(7)
		await sh.rail_attack(atk(net.ch, "Shortsword"))
		var row: Array = ui._bonus_opts().filter(func(x): return str(x.kind) == "offhand")
		ok("Slowed: no attack by Nick" if slow else "2024 a Light weapon swung: Nick's Dagger", int(net.my_turn().get("attacks", 0)) == 1 and (row.size() > 0 and row[0].has("nick")) != slow, [net.my_turn(), row])
		ui.queue_free()
		await _frames()

# ---------- 9: Deflect Missiles and a spell's attack ----------

func _missile() -> void:
	var monk := hero("Monk", 5, [], "2014", {"features": [{"name": "Deflect Missiles"}]})
	var may := func(h: Dictionary) -> bool: return Reactions.for_hit(monk, str(h.get("type", "piercing")), h).any(func(r): return str(r.name) == "Deflect Missiles")
	ok("2014 Deflect Missiles: an arrow", may.call({"kind": "ranged", "roll": 18, "ac": 15}))
	ok("…not a spell's bolt", not may.call({"kind": "ranged", "roll": 18, "ac": 15, "spell_hit": true}))
	var fire := {"fire": 9}
	ok("…told on the DM's card: 2014's Hurl Flame", DmCard.spell_hit({"desc": "Ranged Spell Attack: +5 to hit, range 150 ft., one target. Hit: 10 (3d6) fire damage."}, fire) and not DmCard.spell_hit({"desc": "Ranged Weapon Attack: +4 to hit, range 80/320 ft."}, {"piercing": 5}))
	ok("…2024's, by its damage", DmCard.spell_hit({"desc": "Ranged Attack Roll: +5, range 150 ft. Hit: 17 (5d6) Fire damage."}, fire) and not DmCard.spell_hit({"desc": "Ranged Attack Roll: +4, range 80/320 ft. Hit: 5 (1d6 + 2) Piercing damage plus 3 (1d6) Fire damage."}, {"piercing": 5, "fire": 3})
		and not DmCard.spell_hit({"desc": "Melee Attack Roll: +5, reach 5 ft. Hit: 9 (2d8) Fire damage."}, fire))

# ---------- 10: 2014's Heavy, by the size they are now ----------

func _heavy() -> void:
	var gs := weapon("Greatsword", "2d6", "Slashing", ["Heavy", "Two-Handed"])
	var bad := func(ch: Dictionary) -> String: return ", ".join(atk(ch, "Greatsword").get("disFrom", []))
	var small := hero("Fighter", 5, [gs], "2014")
	small.identity["size"] = "Small"
	ok("2014 a halfling's greatsword: disadvantage", bad.call(small).contains("you're Small"), bad.call(small))
	ItemPlay.add_spell(small, {"name": "Enlarge/Reduce", "choose": "Enlarge", "from": "", "conc": ""})
	ok("…Enlarged: none", bad.call(small) == "", bad.call(small))
	var mid := hero("Fighter", 5, [gs], "2014")
	mid.identity["size"] = "Medium"
	ok("a human's: none", bad.call(mid) == "", bad.call(mid))
	ItemPlay.add_spell(mid, {"name": "Enlarge/Reduce", "choose": "Reduce", "from": "", "conc": ""})
	ok("…Reduced: disadvantage", bad.call(mid).contains("you're Small"), bad.call(mid))
	var y24 := hero("Fighter", 5, [gs], "2024")
	y24.identity["size"] = "Small"
	ok("2024: by Strength, not by size", bad.call(y24) == "", bad.call(y24))

# ---------- 11: an Animated Shield and Incapacitated ----------

func _shield() -> void:
	for y in ["2014", "2024"]:
		for c in ["Stunned", "Prone"]:
			var it := {"id": "as", "name": "Animated Shield", "type": "Armor", "equipped": true, "attuned": true, "requiresAttunement": true, "quantity": 1, "armor": {"type": "shield", "ac": 2}}
			await at_table(y, [], {"items": [it]})
			var me: Dictionary = Net.get_net(self).ch
			ItemPlay.set_switch(me, me.items[0], true)
			var was := ItemPlay.is_on(me, "as")
			Play.set_condition(me, c, true)
			ok("%s an Animated Shield, %s: it %s" % [y, c, "falls" if c == "Stunned" else "hovers on"], was and ItemPlay.is_on(me, "as") == (c == "Prone"), [was, ItemPlay.records(me)])

# ---------- 12: a Crystal Ball's second spell ----------

func _ball() -> void:
	var net = Net.get_net(self)
	for y in ["2014", "2024"]:
		for x in [["Crystal Ball of Mind Reading", "Detect Thoughts"], ["Crystal Ball of Telepathy", "Suggestion"]]:
			await at_table(y, [], {"items": [{"id": "cb", "name": x[0], "attuned": true, "requiresAttunement": true, "quantity": 1}]})
			var me: Dictionary = net.ch
			var o: Array = ItemSpells.options(me).filter(func(q): return str(q.spell) == x[1])
			if o.is_empty():
				ok("%s %s has %s" % [y, x[0], x[1]], false, ItemSpells.options(me).map(func(q): return q.spell))
				continue
			ok("%s %s: %s only while scrying" % [y, x[0], x[1]], ItemSpells.why_not(me, o[0]).contains("cast Scrying first"), ItemSpells.why_not(me, o[0]))
			me.state["concentration"] = "Scrying"
			var e := ItemSpells.spell_entry(me, o[0], int(o[0].cost))
			ok("…scrying: yes, with no concentration of its own", ItemSpells.why_not(me, o[0]) == "" and e.get("concentration") == false and str(e.get("held", "")) == "Scrying", [ItemSpells.why_not(me, o[0]), e.get("concentration")])
			if x[1] == "Suggestion":
				var how: Dictionary = sh._sc_how(e.merged({"computed": {"dc": 17}}), {"fail": "does it"}, ["Charmed"])
				ok("…what it puts on ends with the Scrying", how.get("conc", false) == true and str(how.get("conc_sp", "")) == "Scrying", how)

# ---------- 13: Cat's Grace and a short fall ----------

func _cat() -> void:
	var net = Net.get_net(self)
	var n := 0
	for x in [["2014", "Cat's Grace", 20, "", 0], ["2014", "Cat's Grace", 30, "", 9], ["2014", "Cat's Grace", 20, "Stunned", 9], ["2014", "Bull's Strength", 20, "", 9], ["2014", "", 20, "", 9]]:
		await at_table(x[0], [])
		var me: Dictionary = net.ch
		if x[1] != "":
			ItemPlay.add_spell(me, {"name": "Enhance Ability", "choose": x[1], "from": "", "conc": ""})
		if x[3] != "":
			Play.set_condition(me, x[3], true)
		var was := int(Rules.compute(me).hitPoints.current)
		n += 1
		net.take_hit({"id": "f%d" % n, "from": "A fall", "attack": "Fall", "to": "Eri", "dmg": 9, "type": "bludgeoning", "fall": x[2]})
		await _frames()
		ok("a %d ft fall%s%s: %d" % [x[2], ", " + x[1] if x[1] != "" else "", ", " + x[3] if x[3] != "" else "", x[4]], was - int(Rules.compute(me).hitPoints.current) == x[4] and Play.has_condition(me, "Prone") == (x[4] > 0), [was, Rules.compute(me).hitPoints.current, Play.conditions(me)])

# ---------- 25: a second potion or oil that does something else ----------

func _potions() -> void:
	for y in ["2014", "2024"]:
		var ch := hero("Fighter", 5, [weapon("Longsword", "1d8", "Slashing"), weapon("Dagger", "1d4", "Piercing")], y)
		var pot := func(n: String, pick := "", blade := "") -> void: ItemPlay.drink(ch, {"id": "p" + n, "name": n, "type": "Potion", "quantity": 1}, pick, "", 0, blade)
		var on := func(fam: String) -> int: return ItemPlay.all_on(ch).filter(func(r): return str(r.get("fam", "")) == fam).size()
		pot.call("Potion of Resistance (Fire)")
		pot.call("Potion of Resistance", "Cold")
		var res: Array = Rules.compute(ch).defenses.resistances
		ok("%s Resistance to fire, then to cold: both" % y, "Fire" in res and "Cold" in res, res)
		pot.call("Potion of Resistance", "Cold")
		ok("…cold again: it starts over, not a third", on.call("Potion of Resistance") == 2, ItemPlay.all_on(ch))
		pot.call("Potion of Giant Strength (Fire)")
		pot.call("Potion of Giant Strength (Hill)")
		ok("…a hill giant's Strength after a fire giant's: the higher one still counts", int(Rules.compute(ch).abilities.str.score) == 25, Rules.compute(ch).abilities.str)
		pot.call("Oil of Sharpness", "", "w-longsword")
		pot.call("Oil of Sharpness", "", "w-dagger")
		ok("…oil on the longsword, then on the dagger: both", ItemPlay.all_on(ch).filter(func(r): return str(r.get("fam", "")) == "Oil of Sharpness").map(func(r): return str(r.get("blade", ""))) == ["w-longsword", "w-dagger"], ItemPlay.all_on(ch))
		pot.call("Oil of Sharpness", "", "w-dagger")
		ok("…on the dagger again: starts over", on.call("Oil of Sharpness") == 2)
		# The DM's clock ends one of the two, and the time is taken back: both again (the review, 2026-12-27).
		for fam in ["Potion of Resistance", "Potion of Giant Strength", "Oil of Sharpness"]:
			var one: Array = ItemPlay.all_on(ch).filter(func(r): return str(r.get("fam", "")) == fam).slice(0, 1).map(func(r): return r.duplicate(true))
			ItemPlay.end_these(ch, ItemPlay.all_on(ch).filter(func(r): return str(r.key) == str(one[0].key)))
			var left: int = on.call(fam)
			ItemPlay.undo_end(ch, one)
			ok("%s %s: one of two ended, then taken back: two" % [y, fam], left == 1 and on.call(fam) == 2, [left, ItemPlay.all_on(ch)])
			ItemPlay.end_these(ch, ItemPlay.all_on(ch).filter(func(r): return str(r.key) == str(one[0].key)))
			pot.call(str(one[0].name), str(one[0].get("pick", "")), str(one[0].get("blade", "")))
			ItemPlay.undo_end(ch, one)
			ok("…drunk again before that: still two", on.call(fam) == 2, ItemPlay.all_on(ch))

# ---------- 26: the land's Misty Step and a High Elf's own ----------

func _land() -> void:
	var c: Dictionary = JSON.parse_string(JSON.stringify(Maker.make({"year": "2024", "class": "Druid", "subclass": "Circle of the Land", "species": "Elf", "lineage": "High Elf", "level": 5})))
	var ms := func() -> Array: return c.spells.filter(func(s): return str(s.name) == "Misty Step")
	ok("2024 a High Elf druid, temperate land: Misty Step once, with the elf's free cast", ms.call().size() == 1 and ms.call()[0].get("uses") != null, ms.call())
	Maker.change_land(c, "Arid")
	ok("…arid: the elf's own stays, with its free cast", ms.call().size() == 1 and ms.call()[0].get("uses") != null and ms.call()[0].get("alwaysPrepared", false) == true and str(ms.call()[0].source) != "Druid", ms.call())
	Maker.change_land(c, "Temperate")
	ok("…temperate again: one, and free once a day still", ms.call().size() == 1 and ms.call()[0].get("uses") != null, ms.call())
	var h: Dictionary = JSON.parse_string(JSON.stringify(Maker.make({"year": "2024", "class": "Druid", "subclass": "Circle of the Land", "species": "Human", "level": 5})))
	Maker.change_land(h, "Arid")
	ok("a human's goes with the land", not h.spells.any(func(s): return str(s.name) == "Misty Step"))
	# Grown a level at a time: − takes back only what that level brought (the review, 2026-12-27).
	var grown := func() -> Dictionary:
		var g := Maker.make({"year": "2024", "class": "Druid", "species": "Elf", "lineage": "High Elf", "subclass": "Circle of the Land", "level": 2})
		for l in 3:
			Maker.level(g, {"class": "Druid"})
		return JSON.parse_string(JSON.stringify(g))
	var step := func(g: Dictionary) -> Array: return g.spells.filter(func(s): return str(s.name) == "Misty Step")
	var free := func(g: Dictionary) -> bool: return step.call(g).size() == 1 and step.call(g)[0].get("uses") != null and step.call(g)[0].get("alwaysPrepared", false) == true
	var a: Dictionary = grown.call()
	ok("grown to 5: Misty Step once, free once a day", free.call(a), step.call(a))
	Maker.change_land(a, "Arid")
	Maker.change_land(a, "Temperate")
	ok("…arid and back: the same", free.call(a), step.call(a))
	var b: Dictionary = a.duplicate(true)
	LevelUp.undo(b, 0)
	ok("…back at 4: the land's stays, with no free cast", step.call(b).size() == 1 and step.call(b)[0].get("uses") == null and str(step.call(b)[0].source) == "Druid", step.call(b))
	Maker.change_land(a, "Arid")
	ok("…arid at 5: the elf's own", free.call(a) and str(step.call(a)[0].source) != "Druid", step.call(a))
	LevelUp.undo(a, 0)
	ok("…back at 4 there: none", step.call(a).is_empty(), step.call(a))
	# One saved before the free cast was kept, as it was then: opened, it has it.
	for land in ["Temperate", "Arid"]:
		var old: Dictionary = grown.call()
		if land == "Arid":
			Maker.change_land(old, land)
			old.spells = old.spells.filter(func(s): return str(s.name) != "Misty Step")
		else:
			step.call(old)[0].uses = null
			step.call(old)[0].erase("usesBy")
		ok("an older one, %s: its free cast comes, once" % land, Maker.catch_up(old) == 1 and Maker.catch_up(old) == 0 and free.call(old), step.call(old))
		LevelUp.undo(old, 0)
		ok("…and goes with its level", step.call(old).size() == (1 if land == "Temperate" else 0) and not free.call(old), step.call(old))
	var off: Dictionary = grown.call()
	off.spells = off.spells.filter(func(s): return str(s.name) != "Misty Step")
	ok("…one taken off by hand stays off", Maker.catch_up(off) == 0 and step.call(off).is_empty(), step.call(off))

# ---------- 27: a Candle of Invocation ----------

func _candle() -> void:
	for y in ["2014", "2024"]:
		var ch := hero("Cleric", 5, [{"id": "ci", "name": "Candle of Invocation", "quantity": 1}, {"id": "c", "name": "Candle", "quantity": 3}], y)
		var l := Walls.gear_lights(ch)
		ok("%s a Candle of Invocation is a light of its own" % y, l.map(func(g): return [g.k, g.name]) == [["invocation", "Candle of Invocation"], ["candle", "Candle"]], l)
		ok("…30 ft of dim light, four hours", Walls.LIGHTS.invocation == [0, 30] and GearUse.BURNS.invocation == 4 * 3600)
		GearUse.light_on(ch, "invocation", "Candle of Invocation")
		ok("…it burns itself, not a plain candle", str(GearUse.light_of(ch).get("id", "")) == "ci", GearUse.light_of(ch))

# ---------- 28: a Sword of Wounding's save, again each turn ----------

func _wound() -> void:
	var note := str(ItemRules.riders(weapon("Longsword", "1d8", "Slashing").merged({"name": "Sword of Wounding"}, true), "2024"))
	ok("2024 Sword of Wounding: it saves again as each of its turns ends", note.contains("saves again at the end of each of its turns"), note)
