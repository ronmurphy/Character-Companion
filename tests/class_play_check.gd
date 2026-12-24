# What the Barbarian's, Bard's and Cleric's features do in play (core/class_play.gd, core/heal_to.gd life,
# core/play.gd zero_hp, rage_mind, at_initiative; SRD section 3, docs/srd/03-barbarian-bard-cleric.md).
# With tests/mastery_check.gd's table and helpers. Through tests/all.sh (class_play): it needs its own settings. -- OUT_DIR
extends "res://tests/mastery_check.gd"

const ClassPlay := preload("res://core/class_play.gd")
const HealTo := preload("res://core/heal_to.gd")
const Effects := preload("res://core/effects.gd")
const Play := preload("res://core/play.gd")
const Bonus := preload("res://core/bonus.gd")
const ALL_OF_THEM := 87

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	out = args[0] if args.size() else "/tmp"
	_healing()
	_tables()
	_rage()
	_starts()
	_blessed()
	_font()
	await _song()
	await _player_side()
	await _review()
	if ran != ALL_OF_THEM:
		print("FAIL %d checks ran, not %d: one crashed on the way (or ALL_OF_THEM is old)" % [ran, ALL_OF_THEM])
		failed += 1
	print("class_play: %d failed" % failed)
	quit(1 if failed else 0)

static func feats(names: Array) -> Array:
	return names.map(func(n): return {"name": n, "kind": "class"})

func _barb(lv: int, year: String, names: Array, used := 0) -> Dictionary:
	return hero("Barbarian", lv, [weapon("Greataxe", "1d12", "Slashing", ["Heavy", "Two-Handed"])], year,
		{"features": feats(["Rage"] + names), "resources": [{"name": "Rage", "max": 4, "used": used, "reset": "long"}]})

func _healing() -> void:
	for y in ["2014", "2024"]:
		var c := hero("Cleric", 6, [], y, {"features": feats(["Disciple of Life", "Blessed Healer"])})
		ok(y + " Life 6: 2 + the slot's level for each one healed, and for the cleric", HealTo.life(c, 3) == {"add": 5, "back": 5, "most": false}, HealTo.life(c, 3))
		ok(y + "…not a cantrip", HealTo.life(c, 0) == {"add": 0, "back": 0, "most": false})
	ok("without a slot: 2014 yes, 2024 no", int(HealTo.life(hero("Cleric", 3, [], "2014", {"features": feats(["Disciple of Life"])}), 1, false).add) == 3 \
		and int(HealTo.life(hero("Cleric", 3, [], "2024", {"features": feats(["Disciple of Life"])}), 1, false).add) == 0)
	ok("another cleric adds nothing", HealTo.life(hero("Cleric", 6), 3) == {"add": 0, "back": 0, "most": false})
	ok("Supreme Healing is on the sheet", HealTo.life(hero("Cleric", 17, [], "2014", {"features": feats(["Supreme Healing"])}), 1).most == true)
	ok("Supreme Healing: every die its highest", HealTo.highest("2d8 + 3") == ["2d8 (8, 8) + 3 = 19", 19] and HealTo.highest("1d4-1")[1] == 3 and HealTo.highest("70") == ["70", 70], HealTo.highest("2d8 + 3"))
	ok("Disciple of Life in the words and the total", HealTo.with_life(["1d8 (5) + 3 = 8", 8], 3) == ["1d8 (5) + 3 + 3 (Disciple of Life) = 11", 11] and HealTo.with_life(["x = 8", 8], 0) == ["x = 8", 8], HealTo.with_life(["1d8 (5) + 3 = 8", 8], 3))

func _rage() -> void:
	# Mindless Rage.
	for y in ["2014", "2024"]:
		var b := _barb(6, y, ["Mindless Rage"])
		Play.set_condition(b, "Frightened", true)
		Play.hold_cond(b, "Frightened", "Fear", "dev9")
		var said := Effects.set_on(b, "Rage", true)
		ok(y + " Mindless Rage: Frightened goes as the Rage starts", not Play.has_condition(b, "Frightened") and said.contains("not frightened"), said)
		Play.set_condition(b, "Charmed", true)
		ok(y + "…and Charmed can't take hold", not Play.has_condition(b, "Charmed") and Play.immune_to(b, "Charmed") == "Mindless Rage")
		Effects.set_on(b, "Rage", false)
		ok(y + ("…only held off: back when it ends" if y == "2014" else "…over for good"), Play.has_condition(b, "Frightened") == (y == "2014"), Play.conditions(b))
		if y == "2014":
			ok("…and it's still that spell's", Play.free_held(b, "Fear", "dev9") == ["Frightened"] and not Play.has_condition(b, "Frightened"))
			Play.set_condition(b, "Frightened", true)
			Play.hold_cond(b, "Frightened", "Fear", "dev9")
			Effects.set_on(b, "Rage", true)
			Play.free_held(b, "Fear", "dev9")
			Effects.set_on(b, "Rage", false)
			ok("…not back when the spell ended meanwhile", not Play.has_condition(b, "Frightened"))
	# Relentless Rage.
	for y in ["2014", "2024"]:
		var up := 0
		var wrong := []
		for i in 60:
			seed(i)
			var b := _barb(11, y, ["Relentless Rage"])
			Effects.set_on(b, "Rage", true)
			Play.damage(b, int(Rules.compute(b).hitPoints.current))
			var z := Play.zero_hp(b)
			var hp := int(Rules.compute(b).hitPoints.current)
			if z.up:
				up += 1
			if hp != ((22 if y == "2024" else 1) if z.up else 0) or Effects.is_on(b, "Rage") != z.up or not str(z.said).contains("vs DC 10") or z.fired != "Relentless Rage":
				wrong.append([z, hp])
		ok(y + " Relentless Rage: a CON save, then %s HP and still raging" % ("twice the level in" if y == "2024" else "1"), wrong.is_empty() and up > 20 and up < 60, [up, wrong.slice(0, 2)])
	var r := _barb(11, "2014", ["Relentless Rage", "Relentless Endurance"])
	var dcs := []
	for i in 3:
		Effects.set_on(r, "Rage", true)
		Play.damage(r, 500 if int(Rules.compute(r).hitPoints.current) > 500 else int(Rules.compute(r).hitPoints.current))
		dcs.append(str(Play.zero_hp(r).said).get_slice("vs DC ", 1).get_slice(":", 0).to_int())
		Play.heal(r, 200)
	ok("…5 more each time", dcs == [10, 15, 20], dcs)
	Effects.unfire(r, "Relentless Rage")
	ok("…the DM's Undo gives one back", int(r.state.relentless) == 2)
	Play.short_rest(r)
	ok("…10 again after a short rest", not r.state.has("relentless"))
	var calm := _barb(11, "2014", ["Relentless Rage"])
	Play.damage(calm, int(Rules.compute(calm).hitPoints.current))
	ok("…not without a Rage", Play.zero_hp(calm) == {"fired": "", "said": "", "up": false})
	# Persistent Rage.
	for y in ["2014", "2024"]:
		for lv in [14, 15]:
			var b := _barb(lv, y, ["Persistent Rage"] if lv == 15 else [])
			Effects.set_on(b, "Rage", true)
			for n in [1, 2]:
				Effects.rage_turn_start(b, "f1/%d/b" % n, "f1", n)
				Effects.rage_turn_end(b, "f1/%d/b" % n)
			ok("%s level %d: nothing done for two turns, the Rage %s" % [y, lv, "stays" if lv == 15 else "ends"], Effects.is_on(b, "Rage") == (lv == 15))
	var p := _barb(15, "2024", ["Persistent Rage"])
	Effects.set_on(p, "Rage", true)
	Play.set_condition(p, "Stunned", true)
	ok("2024 Persistent Rage: Stunned doesn't end it", Effects.is_on(p, "Rage"))
	Play.set_condition(p, "Unconscious", true)
	ok("…Unconscious does", not Effects.is_on(p, "Rage"))
	# 2014's level 20.
	for y in ["2014", "2024"]:
		var b := _barb(20, y, [], 3)
		Effects.set_on(b, "Rage", true)
		ok(y + " level 20: a Rage takes " + ("no use" if y == "2014" else "one"), int(b.resources[0].used) == (3 if y == "2014" else 4) and Effects.is_on(b, "Rage"), b.resources)
	# Indomitable Might.
	var m14 := _barb(18, "2014", ["Indomitable Might"])
	var m24 := _barb(18, "2024", ["Indomitable Might"])
	var score := int(Rules.compute(m14).abilities.str.score)
	ok("Indomitable Might: Strength checks, 2024's saves too", ClassPlay.might(m14, "check", "str") == score and ClassPlay.might(m14, "save", "str") == 0 and ClassPlay.might(m24, "save", "str") == score \
		and ClassPlay.might(m24, "check", "dex") == 0 and ClassPlay.might(_barb(17, "2014", []), "check", "str") == 0)

func _starts() -> void:
	var bard := func(y: String, used: int, names := ["Superior Inspiration"]) -> Dictionary:
		return hero("Bard", 20, [], y, {"features": feats(names), "resources": [{"name": "Bardic Inspiration", "max": 4, "used": used, "reset": "short"}]})
	var left := func(c: Dictionary) -> int:
		Play.at_initiative(c)
		return int(c.resources[0].max) - int(c.resources[0].used)
	ok("2014 Superior Inspiration: one when none are left", left.call(bard.call("2014", 4)) == 1 and left.call(bard.call("2014", 3)) == 1 and left.call(bard.call("2014", 2)) == 2)
	ok("2024: up to two", left.call(bard.call("2024", 4)) == 2 and left.call(bard.call("2024", 3)) == 2 and left.call(bard.call("2024", 1)) == 3)
	ok("no such feature: nothing", left.call(bard.call("2024", 4, [])) == 0)
	var b := _barb(15, "2024", ["Persistent Rage"], 4)
	ok("2024 Persistent Rage: all the Rages at initiative", left.call(b) == 4)
	b.resources[0].used = 4
	ok("…once a long rest", left.call(b) == 0)
	Play.long_rest(b)
	b.resources[0].used = 4
	ok("…then again", left.call(b) == 4)
	ok("2014's doesn't", left.call(_barb(15, "2014", ["Persistent Rage"], 4)) == 0)

# What the maker gives by itself, beside the books.
func _tables() -> void:
	ok("2014 Life's domain spells (SRD 5.1 page 17)", Maker.data("2014").sub_spells.Life.at == {"1": ["Bless", "Cure Wounds"], "3": ["Lesser Restoration", "Spiritual Weapon"],
		"5": ["Beacon of Hope", "Revivify"], "7": ["Death Ward", "Guardian of Faith"], "9": ["Mass Cure Wounds", "Raise Dead"]})
	ok("2024 Life's (SRD 5.2 page 40)", Maker.data("2024").sub_spells["Life Domain"].at == {"3": ["Aid", "Bless", "Cure Wounds", "Lesser Restoration"],
		"5": ["Mass Healing Word", "Revivify"], "7": ["Aura of Life", "Death Ward"], "9": ["Greater Restoration", "Mass Cure Wounds"]})
	ok("2014 Life: heavy armor", Maker.class_mods("2014", "Cleric", "Life", 1).any(func(m): return m.type == "proficiency" and m.subType == "heavy-armor"))
	ok("Danger Sense at 2, both years", ["2014", "2024"].all(func(y): return Maker.class_mods(y, "Barbarian", "", 2).any(func(m): return m.type == "advantage" and m.subType == "dexterity-saving-throws")))
	var left := []
	for y in ["2014", "2024"]:
		for w in [["Barbarian", "Rage", 3, "long"], ["Cleric", "Channel Divinity", 3, "long" if y == "2024" else "short"]]:
			var c := hero(w[0], 6, [], y, {"features": feats([w[1]]), "resources": [{"name": w[1], "max": w[2], "used": 3, "reset": w[3]}]})
			Play.short_rest(c)
			left.append(int(w[2]) - int(c.resources[0].used))
	ok("a short rest: 2014 no Rage, every Channel Divinity; 2024 one of each", left == [0, 3, 1, 1], left)

# 2024's Blessed Strikes: the maker's question at level 7, and Potent Spellcasting on cleric cantrips.
func _blessed() -> void:
	var made := func(order: String, pick: Array) -> Dictionary:
		var c: Dictionary = Maker.make({"year": "2024", "class": "Cleric", "picks": {"order": [order]}})
		for i in 6:
			Maker.level(c, {"class": "Cleric", "picks": {"blessed": pick} if i == 5 and pick.size() else {}})
		return c
	var has := func(c: Dictionary, n: String) -> bool: return c.features.any(func(f): return str(f.name) == "Blessed Strikes: " + n)
	var flame := func(c: Dictionary) -> int:
		for x in Rules.compute(c).spells:
			if x.name == "Sacred Flame":
				return int(x.computed.damage.bonus)
		return -99
	var six: Dictionary = Maker.make({"year": "2024", "class": "Cleric"})
	for i in 5:
		Maker.level(six, {"class": "Cleric"})
	ok("asked at level 7, not at 6", Maker.asks(six, 0, 7).any(func(a): return a.key == "blessed" and a.from.size() == 2) and not Maker.asks(six, 0, 6).any(func(a): return a.key == "blessed"))
	var p: Dictionary = made.call("Protector", [])
	var th: Dictionary = made.call("Thaumaturge", [])
	ok("the app's: by the Divine Order", has.call(p, "Divine Strike") and has.call(th, "Potent Spellcasting") and ClassPlay.blessed(p) == "strike" and ClassPlay.blessed(th) == "potent", [p.features.map(func(f): return f.name)])
	var q: Dictionary = made.call("Protector", ["Potent Spellcasting"])
	ok("or the player's", has.call(q, "Potent Spellcasting") and not has.call(q, "Divine Strike"))
	var wis := int(Rules.compute(q).abilities.wis.mod)
	ok("Potent Spellcasting: WIS on Sacred Flame, not with Divine Strike", wis > 0 and flame.call(q) == wis and flame.call(p) == 0, [wis, flame.call(q), flame.call(p)])
	ok("…a cleric's cantrips only", not ClassPlay.potent(q, {"name": "Fire Bolt", "level": 0, "source": "Wizard"}) and not ClassPlay.potent(q, {"name": "Guiding Bolt", "level": 1, "source": "Cleric"}) \
		and ClassPlay.potent(q, {"name": "Sacred Flame", "level": 0, "source": "Magic Initiate"}))
	ok("…not by a druid's Elemental Fury", ClassPlay.blessed({"rules": "2024", "features": [{"name": "Elemental Fury: Potent Spellcasting"}]}) == "")

# 2024's Font of Inspiration: a slot for one use.
func _font() -> void:
	var bard := func(y: String, used: int, slots: Array, pact = null) -> Dictionary:
		var c := hero("Bard", 5, [], y, {"features": feats(["Bardic Inspiration", "Font of Inspiration"]), "resources": [{"name": "Bardic Inspiration", "max": 4, "used": used, "reset": "short"}]})
		c["spellSlots"] = {"standard": slots}
		if pact != null:
			c.spellSlots["pact"] = pact
		return c
	var b: Dictionary = bard.call("2024", 4, [{"level": 1, "max": 4, "used": 4}, {"level": 2, "max": 3, "used": 1}])
	var row := func(c: Dictionary) -> Dictionary: return Bonus.options(c, Rules.compute(c)).filter(func(e): return e.name == "Bardic Inspiration")[0]
	ok("Font of Inspiration: on the row, with the lowest slot left", row.call(b).btns == ["Use", "+1 for a level 2 slot"] and row.call(b).ok, row.call(b))
	var said := ClassPlay.font_go(b)
	ok("…the slot for one use", int(b.resources[0].used) == 3 and int(b.spellSlots.standard[1].used) == 2 and said.contains("1 use of"), [said, b.resources, b.spellSlots])
	ok("not with every use there, no slot, or in 2014", ClassPlay.font(bard.call("2024", 0, [{"level": 1, "max": 4, "used": 0}])).is_empty() and ClassPlay.font(bard.call("2024", 2, [{"level": 1, "max": 4, "used": 4}])).is_empty() \
		and ClassPlay.font(bard.call("2014", 2, [{"level": 1, "max": 4, "used": 0}])).is_empty() and row.call(bard.call("2014", 2, [{"level": 1, "max": 4, "used": 0}])).btns == ["Use"])
	ok("a pact slot by its own level", ClassPlay.font(bard.call("2024", 2, [{"level": 2, "max": 3, "used": 0}], {"level": 1, "max": 1, "used": 0})).slot == "pact")

# 2014's Song of Rest: the die by level, the table's best, and the short rest's window.
func _song() -> void:
	var bard := func(lv: int, names: Array) -> int: return ClassPlay.song(hero("Bard", lv, [], "2014", {"features": feats(names)}))
	ok("Song of Rest: d6, d8 at 9, d10 at 13, d12 at 17", [2, 8, 9, 13, 17].map(func(lv): return bard.call(lv, ["Song of Rest (d6)"])) == [6, 6, 8, 10, 12] and bard.call(5, []) == 0)
	var net = Net.get_net(self)
	var me := hero("Fighter", 5, [], "2014", {"identity": {"name": "Eri", "size": "Medium"}})
	table_of(net, me)
	net.lock_off = true
	net.fight = {}
	net.role = "guest"
	var list := [{"name": "Eri", "id": net.my_id(), "song": 12}, {"name": "Bram", "id": "d2", "song": 6}, {"name": "Lute", "id": "d3", "song": 10, "away": true}, {"name": "Odd", "id": "d4", "song": 20}]
	net._guest_players = list
	ok("the best of the bards at the table now", net.song_here() == {"die": 6, "from": "Bram"}, net.song_here())
	Play.damage(me, 20)
	var sh = load("res://ui/sheet.gd").new().setup(me)
	root.add_child(sh)
	await _frames()
	var st := {"n": 1, "die": 10, "rolls": [], "hp": 0}
	sh.roll_hit_dice_app(st)
	ok("one die more with the Hit Dice, by its bard's name", st.get("song") is Dictionary and int(st.song.n) in range(1, 7) and st.song.from == "Bram", st)
	var first := int(st.song.n)
	st.song["kept"] = true
	st.n = 1
	sh.roll_hit_dice_app(st)
	ok("…once a rest", st.rolls.size() == 2 and st.song.has("kept"))
	st.rolls = st.rolls.slice(0, 1)
	var hp0 := int(Rules.compute(me).hitPoints.current)
	var box := VBoxContainer.new()
	sh.add_child(box)
	sh._hd_fill(box, st, box)
	ok("…in the rest's total", int(st.hp) == int(st.rolls[0].hp) + first and _texts(box).any(func(x): return x.begins_with("Song of Rest (Bram): 1d6")), [st, _texts(box)])
	sh._finish_short_rest(st)
	ok("…and healed", int(Rules.compute(me).hitPoints.current) == hp0 + int(st.hp), [hp0, st.hp, Rules.compute(me).hitPoints.current])
	net.role = "host"
	net.ch = hero("Bard", 9, [], "2014", {"features": feats(["Song of Rest (d8)"]), "identity": {"name": "Lute", "size": "Medium"}})
	net._sent_me = net._me_now()
	net.peers = {7: {"state": "in", "char": "Bram", "name": "phone", "device": "d2", "frame": "", "ds": "", "de": -1, "out": PackedByteArray()}}
	net._host_message(7, {"t": "me", "song": 10, "worn": []})
	ok("the table tells everyone each bard's die", net.players().map(func(x): return int(x.get("song", 0))) == [8, 10], net.players())
	net.peers = {}
	net._sent_me = {}
	net.ch = me
	net.role = "guest"
	net._guest_players = []
	st = {"n": 1, "die": 10, "rolls": [], "hp": 0}
	sh.roll_hit_dice_app(st)
	ok("no bard: nothing", not st.has("song"))
	sh.queue_free()
	net.lock_off = false
	await _frames()

func _texts(n: Node) -> Array:
	var got := []
	if n is Label:
		got.append(n.text)
	for c in n.get_children():
		got += _texts(c)
	return got

func _player_side() -> void:
	# Divine Strike by the year, level and choice.
	var mace := weapon("Mace", "1d6", "Bludgeoning")
	var cl := func(lv: int, y: String, names: Array) -> Dictionary:
		return ClassPlay.divine_strike(hero("Cleric", lv, [mace], y, {"features": feats(names)}), {"kind": "weapon"})
	ok("Divine Strike: 1d8 radiant, 2d8 at 14", cl.call(8, "2014", ["Divine Strike"]) == {"dice": "1d8", "type": "radiant"} and cl.call(14, "2024", ["Blessed Strikes: Divine Strike"]).dice == "2d8")
	ok("2024's choice: Potent Spellcasting instead, or by the Divine Order when it isn't said", cl.call(7, "2024", ["Blessed Strikes: Potent Spellcasting"]).is_empty() \
		and cl.call(7, "2024", ["Blessed Strikes", "Divine Order: Thaumaturge"]).is_empty() and not cl.call(7, "2024", ["Blessed Strikes", "Divine Order: Protector"]).is_empty())
	var net = Net.get_net(self)
	var me := hero("Cleric", 8, [mace], "2014", {"features": feats(["Divine Strike"]), "identity": {"name": "Eri", "size": "Medium"}})
	table_of(net, me)
	net.lock_off = true
	var sh = load("res://ui/sheet.gd").new().setup(me)
	root.add_child(sh)
	await _frames()
	var said := func(n: String, id: String, more := {}):
		net._log_merge({"id": id, "k": "hit", "from": "%s (Eri)" % n, "to": "Goblin", "by_dev": net.device_id(), "miss": false, "down": false, "undone": false, "taken": 6, "dmg": 6}.merged(more, true))
		net.combat_changed.emit()
	var a := atk(me, "Mace")
	ok("a miss: no Divine Strike", not str((await sh._rider_roll(a, false, "miss")).lines).contains("Divine Strike"))
	var r: Dictionary = await sh._rider_roll(a, false, "")
	ok("a hit: 1d8 radiant, its own type", str(r.lines).contains("Divine Strike: 1d8") and r.parts.size() == 1 and r.parts[0].type == "radiant" and int(r.add) == int(r.parts[0].n) and int(r.add) in range(1, 9), r)
	r = await sh._rider_roll(a, false, "")
	ok("the next, before the DM's word: only if that one missed", int(r.add) == 0 and str(r.lines).contains("if your last attack missed"), r)
	said.call("Mace", "d1")
	ok("…it hit: used this turn", not str((await sh._rider_roll(a, false, "")).lines).contains("Divine Strike"))
	net.fight.round = 3
	r = await sh._rider_roll(a, true, "")
	ok("the next turn, a critical hit: 2d8", str(r.lines).contains("Divine Strike: 2d8"), r.lines)
	net.fight.round = 4
	var was: String = str(net.fight.cur)
	net.fight.cur = "g1"
	ok("not on another's turn", not str((await sh._rider_roll(a, false, "")).lines).contains("Divine Strike"))
	net.fight.cur = was
	sh.queue_free()
	await _frames()
	# Frenzy and Indomitable Might.
	var b := _barb(9, "2024", ["Frenzy", "Reckless Attack", "Indomitable Might"])
	b["identity"] = {"name": "Eri", "size": "Medium"}
	table_of(net, b)
	net.lock_off = true
	sh = load("res://ui/sheet.gd").new().setup(b)
	root.add_child(sh)
	await _frames()
	a = atk(b, "Greataxe")
	Effects.set_on(b, "Rage", true)
	ok("2024 Frenzy: not without Reckless Attack", not str((await sh._rider_roll(a, false, "")).lines).contains("Frenzy"))
	Effects.set_on(b, "Reckless Attack", true)
	r = await sh._rider_roll(a, false, "adv")
	ok("…with it: 3d6 at level 9, the axe's type", str(r.lines).contains("Frenzy: 3d6") and r.parts.is_empty() and int(r.add) >= 3, r)
	var low := 99
	for i in 20:
		seed(i)
		low = mini(low, int((await sh._d20("check", "str", -5))[1]))
	ok("Indomitable Might: a Strength check never under the score", low >= int(Rules.compute(b).abilities.str.score), low)
	sh.queue_free()
	net.lock_off = false
	await _frames()

# The evening review of 2026-12-24: a Rage that ends with the fight or by the clock, the DM's Undo of Relentless
# Rage and of Life's healing, a door, a PDF's cantrip, another domain's Divine Strike.
func _review() -> void:
	var net = Net.get_net(self)
	var mindful := func(y: String) -> Dictionary:
		var x := _barb(6, y, ["Mindless Rage"])
		x["identity"] = {"name": "Eri", "size": "Medium"}
		for n in ["Charmed", "Frightened"]:
			Play.set_condition(x, n, true)
			Play.hold_cond(x, n, "Spell of " + n, "dev9")
		Effects.set_on(x, "Rage", true)
		return x
	var b: Dictionary = mindful.call("2014")
	var r := Play.end_of_fight(b, "f1")
	ok("2014: the fight ends the Rage: Charmed is back, Frightened over with the fight", Play.conditions(b) == ["Charmed"] and not b.state.has("rageMind") and not Effects.is_on(b, "Rage") and str(r.said).contains("Charmed again"), [Play.conditions(b), r])
	ok("…Charmed still its spell's", str(b.state.get("heldConds", {}).get("Charmed", {}).get("spell", "")) == "Spell of Charmed", b.state.get("heldConds"))
	Play.undo_end_of_fight(b, r.undo)
	ok("…Undo: raging, both held off", Effects.is_on(b, "Rage") and Play.conditions(b).is_empty() and (b.state.get("rageMind", []) as Array).size() == 2, b.state)
	Effects.set_on(b, "Rage", false)
	ok("…and both back when it ends by hand", Play.has_condition(b, "Charmed") and Play.has_condition(b, "Frightened"))
	b = mindful.call("2014")
	var u := Play.time_up(b, [{"what": "fx", "key": "Rage"}])
	ok("the clock ends the Rage: both are back", Play.has_condition(b, "Charmed") and Play.has_condition(b, "Frightened") and not b.state.has("rageMind"), b.state)
	Play.time_up_back(b, u)
	ok("…and held off again with the Undo", Effects.is_on(b, "Rage") and Play.conditions(b).is_empty() and (b.state.get("rageMind", []) as Array).size() == 2, b.state)
	# The rounds a condition had go on while the Rage holds it off.
	var timed := func(later: int) -> Dictionary:
		var x := _barb(6, "2014", ["Mindless Rage"])
		x["identity"] = {"name": "Eri", "size": "Medium"}
		table_of(net, x)
		var e: Dictionary = net.my_entry()
		Play.set_condition(x, "Frightened", true)
		e.conds = [{"n": "Frightened", "left": 3}]
		Effects.set_on(x, "Rage", true)
		net._mind_rounds()
		e.conds = []
		net.fight.round = int(net.fight.round) + later
		net._mind_rounds()
		var held: int = (x.state.get("rageMind", []) as Array).size()
		Effects.set_on(x, "Rage", false)
		var lefts: Dictionary = net._mind_rounds()
		return {"left": lefts, "on": Play.has_condition(x, "Frightened"), "e": e, "held": held}
	var t2: Dictionary = timed.call(2)
	ok("Frightened for 3 rounds, 2 of them raging: 1 left", t2.left == {"Frightened": 1} and t2.on, t2)
	Fight.sheet_conds(net.fight, str(t2.e.id), ["Frightened"], t2.left)
	ok("…in the turn order too", t2.e.conds == [{"n": "Frightened", "left": 1}], t2.e.conds)
	var t3: Dictionary = timed.call(3)
	ok("…all 3 raging: over, it doesn't come back", t3.left.is_empty() and not t3.on and t3.held == 0 and t2.held == 1, t3)
	# 2024's Relentless Rage, and the DM's Undo of that hit.
	var strong := _barb(11, "2024", ["Relentless Rage"])
	strong["identity"] = {"name": "Eri", "size": "Medium"}
	table_of(net, strong)
	var up := false
	for i in 60:
		strong.state["damage"] = int(Rules.compute(strong).hitPoints.max) - 10
		strong.state.erase("relentless")
		if not Effects.is_on(strong, "Rage"):
			Effects.set_on(strong, "Rage", true)
			strong.resources[0].used = 0
		seed(i)
		net.take_hit({"id": "rr%d" % i, "dmg": 10, "type": "force", "from": "Goblin", "attack": "Bolt"})
		if int(Rules.compute(strong).hitPoints.current) == 22:
			up = true
			net._fix_hp("rr%d" % i, -1, "")
			break
		Play.undo_down(strong)
	ok("the DM's Undo of a hit Relentless Rage survived: the 10 HP from before, not 22", up and int(Rules.compute(strong).hitPoints.current) == 10 and int(strong.state.get("relentless", 0)) == 0, [up, Rules.compute(strong).hitPoints.current])
	# Indomitable Might on a door.
	var might := _barb(18, "2014", ["Indomitable Might"])
	var least := 99
	var Checks = load("res://core/checks.gd")
	for i in 30:
		seed(i)
		least = mini(least, int(Checks.roll_player(might, {"name": "Force it", "skill": "Athletics", "ability": "str"}, 15).total))
	ok("Indomitable Might on a door", least >= int(Rules.compute(might).abilities.str.score), least)
	# A PDF's cantrip has its whole bonus; WIS isn't added to it again.
	var flame := {"name": "Sacred Flame", "level": 0, "source": "Cleric", "ability": "wis", "damage": {"dice": "2d8", "type": "radiant"}}
	var cl := hero("Cleric", 8, [], "2024", {"features": feats(["Blessed Strikes: Potent Spellcasting"]), "spells": [flame]})
	cl.abilities["wis"] = {"base": 18}
	var once := int(Rules.compute(cl).spells[0].computed.damage.bonus)
	cl["modifiers"] = [load("res://core/import_pdf.gd")._mod("sacred-flame", "bonus-damage", 4)]
	ok("Potent Spellcasting: WIS once", once > 0 and int(Rules.compute(cl).spells[0].computed.damage.bonus) == 4, [once, Rules.compute(cl).spells[0].computed.damage])
	# Divine Strike in another domain's words (made up here).
	var sort := func(words: String) -> String:
		return str(ClassPlay.divine_strike(hero("Cleric", 8, [], "2014", {"features": [{"name": "Divine Strike", "description": words}]}), {"kind": "weapon", "type": "Slashing"}).type)
	ok("Divine Strike's type: named, a choice's first, the weapon's own", [sort.call("It deals an extra 1d8 cold damage."), sort.call("It deals an extra 1d8 fire, cold or lightning damage. Later 2d8 thunder."), sort.call("An extra 1d8 damage of the same type as the blow."), sort.call("")] == ["cold", "fire", "slashing", "radiant"])
	# Life's Blessed Healer goes with the DM's Undo of the heal.
	var life := hero("Cleric", 6, [], "2014", {"features": feats(["Blessed Healer"]), "identity": {"name": "Eri", "size": "Medium"}})
	table_of(net, life)
	life.state["damage"] = 10
	var hp0 := int(Rules.compute(life).hitPoints.current)
	var bh: Dictionary = HealTo.give(net, life, {"kind": "me"}, 3, "Blessed Healer")
	net.heal_spent_keep("h1", "Cure Wounds", {}, "")
	net.heal_spent_also("h1", str(bh.id))
	var hp1 := int(Rules.compute(life).hitPoints.current)
	net._heal_back_in("h1")
	ok("Blessed Healer's own HP go with the Undo of the heal", hp1 == hp0 + 3 and int(Rules.compute(life).hitPoints.current) == hp0, [hp0, hp1, Rules.compute(life).hitPoints.current])
	await _frames()
