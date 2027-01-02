# Claude Duet's list of 2026-12-31, the fight's part: Shield counts the cover, no answer to a hit that did nothing, what a
# monster's spell leaves when a phone is asked and by the DM's own "Failed", an outlined creature isn't invisible, whose
# cover counts, and small ones of the rules. And his list of 2027-01-01: acid that comes once more, a burst through flames, blindsight, whose year an initiative is of, a hurt Cloak of Displacement, a shield in the off hand. With tests/monster_zones_check.gd's table and helpers.
# Through tests/all.sh (duet31_fight): its own settings. -- OUT_DIR
extends "res://tests/monster_zones_check.gd"

const Reactions := preload("res://core/reactions.gd")
const Cover := preload("res://core/cover.gd")
const SW := preload("res://core/spell_walls.gd")
const Opp := preload("res://core/opp.gd")
const Gifts := preload("res://core/gifts.gd")
const SpellList := preload("res://core/spell_list.gd")
const SrdSpells := preload("res://core/srd_spells.gd")
const ItemRules := preload("res://core/item_rules.gd")
const LevelUp := preload("res://core/level_up.gd")
const TargetPick := preload("res://ui/target_pick.gd")
const DUETS := 104

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	out = args[0] if args.size() else "/tmp"
	net = Net.get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.save_cb = func(): pass
	_shield_and_cover()
	await _no_damage()
	_no_slowing()
	_slow_steed()
	_small_rules()
	_lineage()
	_discoveries()
	_walls_of_stone()
	await _left_by_asking()
	await _by_hand()
	await _outlined()
	await _steps_inside()
	await _web_cover()
	await _still()
	await _acid_once()
	await _burst_by_fire()
	await _blindsight()
	_own_year()
	await _cloak()
	await _off_hand()
	if ran != DUETS:
		print("FAIL %d checks ran, not %d: one crashed on the way (or DUETS is old)" % [ran, DUETS])
		failed += 1
	print("duet31_fight: %d failed" % failed)
	quit(1 if failed else 0)

func _wizard(y: String, names: Array, more := {}) -> Dictionary:
	return hero("Wizard", 9, [], y, {"spells": names.map(func(n): return SrdSpells.find(n, y).duplicate(true).merged({"source": "Wizard", "ability": "int", "prepared": true, "alwaysPrepared": false, "usesSlot": true, "uses": null}, true)),
		"spellSlots": {"standard": [{"level": 1, "max": 4, "used": 0}, {"level": 2, "max": 3, "used": 0}]}}.merged(more, true))

func _offered(c: Dictionary, h: Dictionary) -> Array:
	return Reactions.for_hit(c, str(h.get("type", "")), h).map(func(r): return str(r.name))

# ---------- M1: Shield, "including against the triggering attack" ----------

func _shield_and_cover() -> void:
	for y in ["2014", "2024"]:
		var c := _wizard(y, ["Shield"])
		var ac := int(Rules.compute(c).armorClass.total)
		var r: Array = Reactions.for_hit(c, "bludgeoning", {"from": "Ogre", "attack": "Club", "roll": ac + 5, "ac": ac + 2, "taken": 9, "dmg": 9})
		ok("%s Shield, behind half cover: offered on a hit it can still stop" % y, r.size() == 1 and r[0].name == "Shield", r)
		if r.is_empty():
			continue
		var got := Reactions.use(c, r[0], {"from": "Ogre", "attack": "Club", "roll": ac + 5, "ac": ac + 2, "taken": 9, "dmg": 9})
		ok("…AC, cover and 5 more: it misses", got.misses == true and int(got.new_ac) == ac + 7 and str(got.lines[0]).contains("it misses"), got)
		var plain := _wizard(y, ["Shield"])
		got = Reactions.use(plain, r[0], {"from": "Ogre", "attack": "Club", "roll": ac + 5, "ac": ac, "taken": 9, "dmg": 9})
		ok("…with no cover the same roll still hits", got.misses == false and int(got.new_ac) == ac + 5, got)

# ---------- M2: "in response to taking damage" ----------

func _no_damage() -> void:
	for y in ["2014", "2024"]:
		var c := _wizard(y, ["Hellish Rebuke"])
		var h := {"from": "Mage", "from_id": "m1", "attack": "Fireball", "type": "fire", "save_ab": "dex", "from_card": true, "dmg": 20, "hp_was": 30, "hp": 30}
		ok("%s Hellish Rebuke: not after a save that left nothing to take" % y, not "Hellish Rebuke" in _offered(c, h.merged({"taken": 0})), _offered(c, h.merged({"taken": 0})))
		ok("…some taken: offered", "Hellish Rebuke" in _offered(c, h.merged({"taken": 4, "hp": 26})), _offered(c, h.merged({"taken": 4, "hp": 26})))
	# What temporary hit points soak was taken all the same.
	await _hero_on("2014")
	me.state["tempHp"] = 0
	Play.give_temp(me, 12)
	net.take_hit({"id": "t1", "from": "Wolf", "from_id": "w1", "to": "Eri", "to_dev": net.my_id(), "attack": "Bite", "dmg": 5, "type": "piercing", "roll": 30})
	ok("…5 off the temporary ones: 5 taken", int(net.log_entry("t1").get("taken", -1)) == 5 or net._told.values().any(func(x): return x is Dictionary and int(x.get("taken", -1)) == 5), net.log_entry("t1"))
	await _player_done()

# ---------- 9: Freedom of Movement, "spells and other magical effects can neither reduce the target's Speed" ----------

func _free_one(y: String) -> Dictionary:
	var h := hero("Ranger", 9, [], y)
	h["speed"] = {"walk": 30}
	h["items"] = [{"id": "r", "name": "Ring of Free Action", "quantity": 1, "equipped": true, "attuned": true, "requiresAttunement": true, "modifiers": []}]
	return h

func _no_slowing() -> void:
	for y in ["2014", "2024"]:
		var h := _free_one(y)
		ok("%s: a Ring of Free Action is one that magic can't slow" % y, ItemPlay.free_of(h) != "", ItemPlay.free_of(h))
		h["state"] = {"spirited": true}
		ok("…30 ft in a foe's Spirit Guardians", Engine_._exhausted(h, 30.0) == 30.0, Engine_._exhausted(h, 30.0))
		h["state"] = {"conditions": [load("res://core/lasting.gd").CHILLED]}
		ok("…and after a Ray of Frost", Engine_._exhausted(h, 30.0) == 30.0, Engine_._exhausted(h, 30.0))
		h["items"] = []
		ok("…without it: 20", Engine_._exhausted(h, 30.0) == 20.0, Engine_._exhausted(h, 30.0))

# ---------- 10: the steed in Spirit Guardians ----------

func _slow_steed() -> void:
	for y in ["2014", "2024"]:
		var p := hero("Paladin", 9, [], y)
		Steed.start(p, Steed.make(p, "warhorse", "Celestial", 2, 6), "sd1")
		Steed.ride(p, true)
		ok("%s: on a steed, 60 ft" % y, int(Steed.speeds(p)[0].value) == 60, Steed.speeds(p))
		p.state["spirited"] = true
		ok("…30 in a foe's Spirit Guardians, as the rider's own is halved", int(Steed.speeds(p)[0].value) == 30, Steed.speeds(p))

# ---------- 8, M7a ----------

func _small_rules() -> void:
	var c := hero("Fighter", 5, [], "2024", {"features": [{"name": "Savage Attacker"}]})
	ok("2024 Savage Attacker: with a weapon", Gifts.savage(c, {"kind": "weapon", "name": "Mace"}))
	ok("…not with a wolf's bite", not Gifts.savage(c, {"kind": "weapon", "name": "Bite", "beast": "wolf"}))
	var d := hero("Druid", 9, [], "2014")
	Play.take_shape(d, "giant-octopus", "Giant Octopus", 52, false)
	var arm: Array = Rules.compute(d).attacks.filter(func(a): return str(a.name).contains("Tentacles"))
	ok("a druid as 2014's giant octopus: 15 ft of reach", arm.size() == 1 and TargetPick.attack_reach(arm[0]) == 15, arm)
	net.sheets = {"dev2": d}
	ok("…for an opportunity attack too", Opp.reach(net, {"id": "holt", "owner": "dev2"}, 5) == 3, Opp.reach(net, {"id": "holt", "owner": "dev2"}, 5))
	ok("…a beast's 10 is still 10", TargetPick.attack_reach({"kind": "weapon", "name": "Bite", "notes": "Reach"}) == 10)

# ---------- 21: "choose the ability when you select the lineage" ----------

func _up_to(ch: Dictionary, last: int, scores := {}) -> void:
	while int(ch.classes[0].level) < last:
		var p := LevelUp.plan(ch, 0)
		var c := {"die": LevelUp.average(int(p.die)), "how": "avg", "text": ""}
		if p.choose_sub.size():
			c["sub"] = str(p.choose_sub[0].name)
		if int(p.to) == 4 and scores.size():
			c["up"] = scores
		LevelUp.apply(ch, 0, c)

func _lineage() -> void:
	var ch := Maker.make({"year": "2024", "class": "Fighter", "species": "Tiefling", "level": 1, "scores": {"str": 15, "dex": 13, "con": 14, "int": 13, "wis": 8, "cha": 12}})
	var own := func() -> Array: return ch.spells.filter(func(x): return str(x.source) == str(ch.identity.species)).map(func(x): return str(x.ability))
	var first: String = own.call()[0] if own.call().size() else ""
	_up_to(ch, 3)
	var three: Array = own.call()
	# The best of the three is another one by level 5.
	var other := "cha" if first != "cha" else "wis"
	ch.abilities[other]["base"] = 20
	_up_to(ch, 5)
	ok("2024 tiefling: the legacy's spells at 1, 3 and 5 on one ability", first != "" and three.size() == own.call().size() - 1 and own.call().all(func(a): return a == first), [first, three, own.call()])

# ---------- M8: "You learn two spells of your choice" ----------

func _discoveries() -> void:
	var ch := Maker.make({"year": "2024", "class": "Bard", "species": "Elf", "lineage": "Drow", "level": 1, "spells": ["Faerie Fire"]})
	if not ch.spells.any(func(x): return str(x.name) == "Faerie Fire"):
		SpellList.add(ch, "Bard", "Faerie Fire")
	while int(ch.classes[0].level) < 6:
		var p := LevelUp.plan(ch, 0)
		var c := {"die": 5, "how": "avg", "text": ""}
		if p.choose_sub.size():
			c["sub"] = "College of Lore"
		LevelUp.apply(ch, 0, c)
	var ff: Array = ch.spells.filter(func(x): return str(x.name) == "Faerie Fire")
	ok("a drow bard's own Faerie Fire is always ready since 3", ff.size() == 1 and ff[0].has("readyBy") and str(ff[0].source) == "Bard", ff)
	var got := SpellList.caster(ch, "Bard")
	ok("2024 Lore bard 6: two Magical Discoveries, not one", int(got.free[0]) == 0 and int(got.free[1]) == 2, got)

# ---------- 18, 19a, 5: the walls ----------

func _walls_of_stone() -> void:
	ok("Wall of Stone: ten panels of 20 ft, 200 ft long", int(SW.kind("Wall of Stone").ft) == 200, SW.kind("Wall of Stone"))

func _wall_up(n: String, y: String, c := 25) -> Dictionary:
	var e: Dictionary = SW.line(net, n, "Eri", SW.row(Vector2i(c, 10), Vector2i(c, 30)), true, y)
	e.dev = "d1"
	net.log_put(e)
	return e

func _steps_inside() -> void:
	await _foes([["g1", "Goblin", "goblin", {"c": 27, "r": 20}]])
	var rec: Dictionary = net.host_rec()
	for x in [["Wall of Fire", "2014", false], ["Wall of Fire", "2024", false], ["Wall of Thorns", "2014", false], ["Wall of Thorns", "2024", true]]:
		var e := _wall_up(x[0], x[1])
		ok("%s %s: into it, a warning" % [x[1], x[0]], str(SW.meets(net, rec, Vector2i(24, 20), Vector2i(25, 20)).get("say", "")).begins_with("That's in"), SW.meets(net, rec, Vector2i(24, 20), Vector2i(25, 20)))
		var w := SW.meets(net, rec, Vector2i(25, 20), Vector2i(25, 21))
		ok("…a step along inside: %s" % ("one more (\"a space in the wall\")" if x[2] else "nothing new"), w.is_empty() != x[2], w)
		net.log_put({"id": e.id, "over": true})
	# 5: "fire is no cover from a Fireball" (docs/srd-rulings.md).
	for n in ["Wall of Fire", "Wall of Stone"]:
		var e := _wall_up(n, "2024")
		SW.lay(net)
		var gob := _tok("g1")
		var got := Cover.from_point(rec, [], Vector2(23, 20.5), gob)
		var aim := Cover.between(rec, [], {"id": "x", "c": 23, "r": 20}, gob)
		var solid: bool = n == "Wall of Stone"
		ok("a goblin behind a %s: %s from a Fireball" % [n, "covered" if solid else "no cover"], (int(got.n) > 0) == solid, got)
		ok("…an arrow, whatever it is made of: covered", int(aim.n) > 0, aim)
		net.log_put({"id": e.id, "over": true})
		SW.lay(net)
	await _dm_done()

# ---------- 1, 2, 3: what a monster's spell leaves ----------

func _dm_state(id: String, a: Dictionary) -> Dictionary:
	var tk := _tok(id)
	var state := DmCard._state(mv, tk)
	for k in ["send", "sent", "asked", "log_id", "goes_sent"]:
		state.erase(k)
	state.merge({"target": "Holt", "target_dev": "dev2"}, true)
	state.lines = DmCard._roll(Monsters.of(tk), a, mv, state, tk)
	return state

func _tapped(state: Dictionary, id: String, starts: String) -> bool:
	var p: Control = DmCard._send_row(mv, _tok(id), state)
	root.add_child(p)
	var l := p.find_children("*", "Label", true, false).filter(func(x): return str(x.text).begins_with(starts))
	if l.size():
		tap(_up(l[0]))
	await _frames(4)
	p.free()
	return l.size() > 0

func _vs_holt(id: String, art: String, y: String) -> void:
	await _foes([[id, art.capitalize(), art, {"ed": y, "c": 20, "r": 20, "target": "holt"}], ["holt", "Holt", "", {"dev": "dev2", "owner": "dev2", "c": 22, "r": 20}]])
	net.sheets = {"dev2": hero("Fighter", 5, [], y)}
	net.peers = {2: {"tcp": null, "out": [], "device": "dev2", "name": "Holt", "char": "Holt", "state": "in"}}

func _left_by_asking() -> void:
	for x in [["adult-black-dragon", "2024", "Vitriolic Sphere", "harm"], ["mummy-lord", "2024", "Harm", "drain"], ["mummy-lord", "2014", "Harm", "drain"], ["green-hag", "2014", "Vicious Mockery", "marks"], ["drider", "2024", "Faerie Fire", "marks"], ["drow", "2014", "Faerie Fire", "marks"]]:
		await _vs_holt("m", x[0], x[1])
		var a := one(x[0], x[1], x[2])
		var state := _dm_state("m", a)
		DmCard._ask(mv, _tok("m"), state, "dev2")
		var e: Dictionary = net.log_entry(str(state.asked[0].id)) if state.has("asked") else {}
		ok("%s %s's %s: the phone that's asked gets what a failure leaves" % [x[1], x[0], x[2]], (e.get("rider", {}) as Dictionary).has(x[3]) and (e.rider[x[3]] as Variant).size() > 0, e)
		await _dm_done()

# What went out to Holt's phone.
func _to_holt() -> Array:
	var txt := ""
	for b in net.peers[2].out:
		txt += (b as PackedByteArray).get_string_from_utf8()
	return Array(txt.split("\n", false)).map(func(l): return JSON.parse_string(l)).filter(func(m): return m is Dictionary)

func _by_hand() -> void:
	# 2a: 2014's Harm, "can't reduce the target's hit points below 1".
	await _vs_holt("m", "mummy-lord", "2014")
	var state := _dm_state("m", one("mummy-lord", "2014", "Harm"))
	ok("2014's Harm by the DM's own Failed", await _tapped(state, "m", "Failed: send"), state.get("send"))
	var e := {}
	for m in _to_holt():
		if m.get("t") == "relayed" and m.m.get("t") == "hit":
			e = m.m.h
	ok("…the floor of 1 goes with it", int((e.get("rider", {}) as Dictionary).get("least", 0)) == 1, e)
	await _dm_done()
	await _hero_on("2014")
	me.state["damage"] = int(Rules.compute(me).hitPoints.max) - 6
	net.take_hit(JSON.parse_string(JSON.stringify(e.merged({"id": "harm1", "to": "Eri", "to_dev": net.my_id(), "to_id": "eri", "dmg": 49, "is_save": true}, true))))
	ok("…49 with 6 left: 1 hit point, no death saves", _php() == 1 and Play.death_state(me) == "", [_php(), me.state])
	await _player_done()
	# 2b: Vicious Mockery's mark.
	await _vs_holt("m", "green-hag", "2014")
	state = _dm_state("m", one("green-hag", "2014", "Vicious Mockery"))
	ok("Vicious Mockery by the DM's own Failed", await _tapped(state, "m", "Failed: send"), state.get("send"))
	ok("…Mocked, in the turn order", _has_cond("holt", "Mocked"), Fight.entry(net.fight, "holt"))
	await _dm_done()

# ---------- 4: outlined, "can't benefit from being invisible" ----------

func _outlined() -> void:
	await _vs_holt("m", "drow", "2014")
	net.sheets["dev2"].state = {"conditions": [{"name": "Invisible", "level": null}]}
	Fight.set_cond(net.fight, "holt", "Invisible", true)
	var st := Monsters.of(_tok("m"))
	var sword: Dictionary = st.actions.filter(func(x): return x.has("hit") and str(x.get("desc", "")).begins_with("Melee"))[0]
	ok("a drow's blade on an invisible Holt: disadvantage", int(DmCard.adv_rules(mv, _tok("m"), st, sword).mode) == -1, DmCard.adv_rules(mv, _tok("m"), st, sword))
	net.fight_op({"op": "cond", "id": "holt", "n": "Outlined", "on": true})
	ok("…outlined by its Faerie Fire: advantage", Fight.lit(Fight.entry(net.fight, "holt")) and int(DmCard.adv_rules(mv, _tok("m"), st, sword).mode) == 1, DmCard.adv_rules(mv, _tok("m"), st, sword))
	await _dm_done()

# ---------- 6: a Web's save has no cover from whoever cast it ----------

func _web_cover() -> void:
	await _foes([["d", "Drider", "drider", {"c": 20, "r": 30}], ["o1", "Ogre", "ogre", {"c": 25, "r": 30}], ["holt", "Holt", "", {"dev": "dev2", "owner": "dev2", "c": 30, "r": 30}]])
	net.sheets = {"dev2": hero("Fighter", 5, [], "2024")}
	net.peers = {2: {"tcp": null, "out": [], "device": "dev2", "name": "Holt", "char": "Holt", "state": "in"}}
	ok("an ogre between Holt and the drider: half cover from it", int(TargetPick.cover_of(self, "d", "holt").get("n", 0)) == 2, TargetPick.cover_of(self, "d", "holt"))
	_to("d")
	await _cast("d", "Web, level 2", [30, 30])
	_to("holt")
	ok("Holt's turn starts in its Web", _zone().size() == 1, _lines())
	if _zone().size():
		await _tap(_zone()[0], "DueRoll")
	var e := {}
	for x in net.combat_log:
		if str(x.get("to_dev", "")) == "dev2" and x.get("ask", false) == true:
			e = x
	ok("…asked, and with no cover on it", e.size() > 0 and str(e.get("save_ab", "")) == "dex" and int(e.get("cover", 0)) == 0, e)
	await _dm_done()

# ---------- M7b: a speed of 0 ----------

func _still() -> void:
	await _foes([["s", "Shrieker", "shrieker", {"ed": "2014", "c": 20, "r": 20}], ["g1", "Goblin", "goblin", {"ed": "2014", "c": 24, "r": 20}]])
	ok("2014's shrieker doesn't move at all", mv.speed_squares(_tok("s")) == 0, mv.speed_squares(_tok("s")))
	ok("…a goblin its 6 squares", mv.speed_squares(_tok("g1")) == 6, mv.speed_squares(_tok("g1")))
	await _dm_done()

# ---------- 2027-01-01, M2: more acid "at the end of its next turn", once, and nobody falls ----------

func _acid_once() -> void:
	var acid := TurnHarm.ACID.merged({"dice": "5d4"})
	await _hero_on("2024", ["d1", "Black Dragon", "adult-black-dragon"])
	var full := _php()
	net.harm_put("eri", acid, "a1", net.table_token("d1"))
	_my_turn()
	var r := _rows("harm")
	ok("Vitriolic Sphere's later acid, as your turn ends", r.size() == 1 and _said(r[0]).contains("5d4 acid"), r.map(_said))
	if r.size():
		await _tap(r[0], "DueRoll")
	ok("…rolled: 5 to 20 off", full - _php() >= 5 and full - _php() <= 20, [full, _php()])
	ok("…and that was it", not net.my_entry().has("harm"), net.my_entry())
	await _player_done()
	for x in [["adult-black-dragon", acid, false], ["giant-frog", TurnHarm.lasting(act("giant-frog", "2024", "Swallow")), true]]:
		await _foes([["m", "Monster", x[0], {"ed": "2024"}], ["g1", "Goblin", "goblin", {"ed": "2024"}], ["g2", "Grik", "goblin", {"ed": "2024"}]])
		net.harm_put("g1", x[1], "a2", _tok("m"))
		for i in 8:
			if _rows("harm").size():
				break
			_next()
		r = _rows("harm")
		ok("%s: the DM's line for what comes later" % x[0], r.size() == 1, [x[1], _lines()])
		if r.size():
			await _tap(r[0], "DueRoll")
		ok("…once, and %s" % ("out of the frog, Prone" if x[2] else "the goblin stays on its feet"), not Fight.entry(net.fight, "g1").has("harm") and _has_cond("g1", "Prone") == x[2], Fight.entry(net.fight, "g1"))
		await _dm_done()

# ---------- 2027-01-01, M9: a burst through a Wall of Fire ----------

func _burst_by_fire() -> void:
	await _foes([["m", "Magmin", "magmin", {"ed": "2014", "c": 24, "r": 20, "hp": 5}], ["holt", "Holt", "", {"dev": "dev2", "owner": "dev2", "c": 26, "r": 20}]])
	net.sheets = {"dev2": hero("Fighter", 5, [], "2014")}
	net.peers = {2: {"tcp": null, "out": [], "device": "dev2", "name": "Holt", "char": "Holt", "state": "in"}}
	_wall_up("Wall of Fire", "2014", 25)
	SW.lay(net)
	ok("a Wall of Fire between them is cover from an arrow", int(TargetPick.cover_of(self, "m", "holt").get("n", 0)) > 0, TargetPick.cover_of(self, "m", "holt"))
	net.hurt_token("m", 20, "a sword")
	var r := _rows("burst")
	ok("a magmin bursts as it dies", r.size() == 1, _rows())
	if r.size():
		await _tap(r[0], "DueRoll")
	var e := {}
	for x in net.combat_log:
		if str(x.get("to_dev", "")) == "dev2" and x.get("ask", false) == true:
			e = x
	ok("…Holt's save has no cover from the flames", e.size() > 0 and str(e.get("save_ab", "")) == "dex" and int(e.get("cover", 0)) == 0, e)
	await _dm_done()

# ---------- 2027-01-01, M3 and J2: blindsight sees what leaves, Blinded or not, and an invisible one ----------

func _blindsight() -> void:
	for y in ["2014", "2024"]:
		await _hero_on(y, ["b1", "Giant Bat", "giant-bat"])
		net.fight.list.append({"id": "g2", "name": "Grik", "dev": "", "art": "goblin", "init": 4, "d": 4, "tie": 10, "conds": []})
		var toks: Array = me.maps[0].tokens
		var able := func() -> Array: return Opp.able(net, me.maps[0], toks[0], {"mine": true}).map(func(k): return str(toks[k].id)).filter(func(id): return id in ["b1", "g2"])
		ok(y + ": a giant bat and a goblin may both strike as you walk off", able.call() == ["b1", "g2"], able.call())
		for id in ["b1", "g2"]:
			Fight.set_cond(net.fight, id, "Blinded", true)
		ok("…both Blinded: only the bat, by its blindsight", able.call() == ["b1"], able.call())
		if y == "2014":
			Fight.set_cond(net.fight, "b1", "Deafened", true)
			ok("…Deafened too, 2014's bat hears nothing to go by", able.call() == [], able.call())
			Fight.set_cond(net.fight, "b1", "Deafened", false)
		for id in ["b1", "g2"]:
			Fight.set_cond(net.fight, id, "Blinded", false)
		Fight.set_cond(net.fight, "eri", "Invisible", true)
		ok("…you're Invisible: only the bat again", able.call() == ["b1"], able.call())
		await _player_done()
	# The DM's card: a bow beside a Blinded enemy, who has blindsight or hasn't.
	for sees in [false, true]:
		await _vs_holt("m", "drow", "2014")
		_tok("m").target = "far"
		mv.current().tokens.append({"id": "far", "name": "Far", "owner": "dev3", "c": 25, "r": 20})
		mv.current().tokens.filter(func(x): return x.id == "holt")[0].c = 21
		if sees:
			net.sheets["dev2"].modifiers.append({"type": "set-base", "subType": "blindsight", "value": 30})
		Fight.set_cond(net.fight, "holt", "Blinded", true)
		var st := Monsters.of(_tok("m"))
		if sees:
			net.fight.cur = "m"
			var asked := func() -> Array: return Opp.able(net, mv.current(), _tok("m"), {"mon": true}).map(func(k): return str(mv.current().tokens[k].id))
			ok("…the drow walks off: he may strike", "holt" in asked.call(), asked.call())
			ok("…and the map's stripes don't work that out at every redraw", mv.risk_zones(mv._tokens(), {}).size() == 0, mv.risk_zones(mv._tokens(), {}).size())
			Fight.set_cond(net.fight, "holt", "Blinded", false)
			ok("…(with his eyes open there are stripes round him)", mv.risk_zones(mv._tokens(), {}).size() == 1, mv.risk_zones(mv._tokens(), {}).size())
			Fight.set_cond(net.fight, "holt", "Blinded", true)
		var bow: Dictionary = st.actions.filter(func(x): return x.has("hit") and str(x.get("desc", "")).begins_with("Ranged"))[0]
		var r: Dictionary = DmCard.adv_rules(mv, _tok("m"), st, bow)
		ok("a drow's crossbow beside a Blinded Holt: %s" % ("disadvantage, he has blindsight" if sees else "nothing against it"), int(r.get("mode", 9)) == (-1 if sees else 0), r)
		await _dm_done()

# ---------- 2027-01-01, M10: a 2014 creature at a table that plays 2024 by now ----------

func _own_year() -> void:
	var Ed = load("res://core/edition.gd")
	var was: String = Ed.lock
	Ed.lock = "2024"
	for x in [["2014", 0, 10], ["2024", 1, 12]]:
		var e := Fight.entry_for({"id": "b", "name": "Bear", "art": "brown-bear", "ed": x[0]}, "")
		ok("%s's brown bear, its own year's initiative: %+d" % [x[0], x[1]], int(e.get("mod", 9)) == x[1] and int(e.tie) == x[2], e)
	Ed.lock = was

# ---------- 2027-01-01, 6: a Cloak of Displacement, "until the start of your next turn" ----------

func _cloak() -> void:
	await _hero_on("2014")
	me.items.append({"id": "cd", "name": "Cloak of Displacement", "equipped": true, "attuned": true, "requiresAttunement": true, "quantity": 1})
	var on := func() -> bool: return ItemRules.against_you(me, false, [], "Eri").dis.any(func(s): return str(s).contains("Cloak of Displacement"))
	var hit := func(id: String) -> void: net.take_hit({"id": id, "from": "Wolf", "attack": "Bite", "dmg": 3, "type": "piercing"})
	ok("a Cloak of Displacement, unhurt: it works", on.call())
	hit.call("c1")
	hit.call("c2")
	ok("…hurt twice: it doesn't", not on.call())
	net._fix_hp("c1", -1, "")
	ok("…one of them undone: still not", not on.call())
	net._fix_hp("c2", 3, "Stone's Endurance", {"off": 3})
	ok("…nothing left of the other either: it works again", on.call(), me.state)
	hit.call("c3")
	net._my_fight_over(net.fight)
	ok("…hurt by a fight's last blow: it works once the fight is over", on.call(), me.state)
	var f: Dictionary = net.fight
	net.fight = {}
	hit.call("c4")
	ok("…hurt by a trap, out of a fight: it doesn't", not on.call())
	net.fight = f
	net.fight.id = "the-next"
	net._init_turns()
	ok("…and then a fight starts: it works", on.call(), me.state)
	me.state["initFor"] = "another"  # its initiative comes late
	hit.call("c5")
	net._init_turns()
	ok("…hurt in that fight before your initiative: not till your turn", not on.call(), me.state)
	net._cloak_by = []  # the app started again
	hit.call("c6")
	net._fix_hp("c6", -1, "")
	ok("…the app started again, hurt once more and that undone: the first still stands", not on.call(), me.state)
	await _player_done()

# ---------- 2027-01-01, 8: 2014's "a different light melee weapon that you're holding in the other hand" ----------

func _off_hand() -> void:
	for x in [["2014", true], ["2014", false], ["2024", true]]:
		await _hero_on(x[0])
		var axe: Dictionary = load("res://core/srd_items.gd").find("Handaxe", x[0])
		axe.merge({"equipped": true, "quantity": 2}, true)
		Play.add_item(me, axe)
		if x[1]:
			var sd: Dictionary = load("res://core/srd_items.gd").find("Shield", x[0])
			sd["equipped"] = true
			Play.add_item(me, sd)
		me.maps[0].tokens[0].target = "w1"
		net.role = "guest"  # what goes out to the DM's device is read
		net._dm = "dmdev"
		_my_turn()
		var said: bool = x[0] == "2014" and x[1]
		var row := func() -> Dictionary: return ui._bonus_opts().filter(func(e): return str(e.kind) == "offhand")[0]
		ok("%s, two handaxes%s: the off-hand attack is there%s" % [x[0], " and a shield on" if x[1] else "", ", and says the shield is in that hand" if said else ", with nothing about a shield"],
			str(row.call().note).contains("Shield is in your other hand") == said and row.call().ok != false, row.call())
		net.turn_use("attack")
		sent(net)
		var r := []
		ui._offhand_list(row.call())
		await _frames()
		var chip: Control = null
		for l in ui.get_parent().find_children("*", "Label", true, false):
			if str(l.text).begins_with("Handaxe · ") or str(l.text).contains("Handaxe · +"):
				chip = l
		ok("…its button can be tapped", chip != null)
		seed(5)  # no natural 1: a sure miss sends the DM nothing, and about one run in seven failed here
		if chip != null:
			tap(_up(chip))
		var till := Time.get_ticks_msec() + 20000  # by the clock: the dice take their time on a busy laptop
		while Time.get_ticks_msec() < till:
			await process_frame
			r += attacks_in(sent(net))
			if r.size():
				break
		var l: String = str(r)
		ok("…the roll %s" % ("says so too" if said else "says nothing of it"), l.contains("off-hand") and l.contains("An off-hand attack needs that hand free, and your Shield is in it") == said, l.left(600))
		await _player_done()
