# Claude Duet's list of 2027-01-02, the spells: how far a mark reaches, a spell a friend may be willing to take, 2014's True
# Strike with the rounds really passing, an immunity that comes late, what ends with an Invisibility you broke yourself, a
# ritual and the Light button as castings, one cast again, passive scores, and the small ones (15).
# With tests/spells_three_check.gd's table and helpers. Through tests/all.sh (duet02_spells): its own settings. -- OUT_DIR
extends "res://tests/spells_three_check.gd"

const Reminders := preload("res://core/reminders.gd")
const LightPick := preload("res://ui/light_pick.gd")
const U := preload("res://core/util.gd")
const Hide := preload("res://core/hide.gd")
const DUETS := 122

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	out = args[0] if args.size() else "/tmp"
	net = Net.get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.save_cb = func(): pass
	Sub.source_code = "extends \"res://ui/sheet.gd\"\nvar aims := []\nvar said := \"\"\nvar asked := []\nvar answers := {}\nvar marks := []\nvar shut := false\n" \
		+ "func _aim_first(what: String, reach_ft: int, max_ft := -1, many := false) -> String:\n\taims.append([what, reach_ft])\n\treturn \" → Goblin\"\n" \
		+ "func _toast(a, b, c = null, d = 4.0, e = null) -> void:\n\tsaid += str(a) + str(b)\n" \
		+ "func _ask_type(what: String, list: Array, last: String, words := {}, q := \"which type?\", note := \"\") -> String:\n\tasked.append([what, list, q])\n\treturn str(answers.get(what, \"\"))\n" \
		+ "func _pick_mark(spell: String, reach_ft: int) -> String:\n\tmarks.append([spell, reach_ft])\n\treturn \"\"\n" \
		+ "func _hit_roll(bonus: int, title := \"Attack\", a := {}) -> Array:\n\tif shut:\n\t\t_table()._broke_watch()\n\t\treturn []\n\treturn await super(bonus, title, a)\n"
	ok("the sheet stand-in reads", Sub.reload() == OK)
	net._guest_players = [{"id": "dev2", "name": "Holt"}, {"id": "dev3", "name": "Kell"}]
	await _marks()
	await _willing()
	await _strike()
	await _immune()
	await _broke()
	await _ritual()
	await _light()
	await _again()
	await _passive()
	await _small_ones()
	await _cloud()
	if ran != DUETS:
		print("FAIL %d checks ran, not %d: one crashed on the way (or DUETS is old)" % [ran, DUETS])
		failed += 1
	print("duet02_spells: %d failed" % failed)
	quit(1 if failed else 0)

# ---------- 2: "a creature you can see within range", 90 feet ----------

func _marks() -> void:
	for x in [["2014", "Hunter's Mark"], ["2024", "Hunter's Mark"], ["2024", "Hex"]]:
		var c := caster(x[0], [x[1]])
		var sh = await sheet(c)
		await cast(sh, x[1], 1)
		ok("%s %s: who it's on, out to 90 ft" % x, sh.marks == [[x[1], 90]] and sh.aims.is_empty(), [sh.marks, sh.aims])
		sh.move_mark()
		await _frames()
		ok("…and moved to another as far", sh.marks.size() == 2 and sh.marks[1] == [x[1], 90], sh.marks)
		await bye(sh)

# ---------- 3: "an unwilling creature" ----------

func _willing() -> void:
	for y in ["2014", "2024"]:
		for n in ["Levitate", "Polymorph", "Resilient Sphere"]:
			var c := caster(y, [n])
			var sh = await sheet(c)
			var l := await cast(sh, n, 4, ["me"])
			ok("%s %s on yourself: on your sheet, nobody saves" % [y, n], on_me(c) == [n] and attacks_in(l).is_empty() and sh.aims.is_empty() and not "save" in sh.said, [on_me(c), l, sh.aims, sh.said])
			l = await cast(sh, n, 4, ["Holt"])
			ok("…on a friend: to their device, nobody saves", relayed(l, "buff").size() == 1 and str(relayed(l, "buff")[0].to) == "dev2" and attacks_in(l).is_empty(), l)
			c.maps[0].tokens[0].target = "g2"
			l = attacks_in(await cast(sh, n, 4, ["Goblin"]))
			ok("…on a foe picked, not the one aimed at last: its save on the DM's card", l.size() == 1 and l[0].to_id == "g1" and l[0].save_ab == ("con" if n == "Levitate" else "wis" if n == "Polymorph" else "dex")
				and str(l[0].get("fail", "")) != "" and on_me(c).is_empty() and "card rolls it" in sh.said, [l, sh.said])
			if n == "Levitate":
				c.maps[0].tokens[1]["npc"] = "Friendly"
				ok("…on an NPC: a friend, as Enlarge has it", attacks_in(await cast(sh, n, 4, ["Goblin"])).is_empty())
				ok("…on someone not on the map: the save in words, sent to nobody", attacks_in(await cast(sh, n, 4, ["Someone else"])).is_empty() and "On a failed CON save" in sh.said, sh.said)
				ok("…the question closed: not cast", (await cast(sh, n, 4, ["nobody here"])).is_empty() and sh.said == "", sh.said)
			await bye(sh)

	# Heightened Spell goes to the one picked, not to the one aimed at last.
	var so := hero("Sorcerer", 10, [], "2014", {"abilities": {"cha": {"base": 18}, "con": {"base": 12}}, "spells": spells(["Levitate"], "2014").map(func(s): return s.merged({"source": "Sorcerer", "ability": "cha"}, true)),
		"features": [{"name": "Metamagic Options: Heightened Spell", "source": "Metamagic", "description": ""}], "resources": [{"name": "Sorcery Points", "max": 10, "used": 0, "reset": "long"}], "spellSlots": {"standard": SLOTS.duplicate(true)}})
	var sh2 = await sheet(so)
	so.maps[0].tokens[0].target = "g2"
	(func(): sh2._cast(0, 2, false, false, false, ["Heightened"])).call()
	await _frames(6)
	for p in root.get_children():
		if p.get_script() == HealPick and not p.is_queued_for_deletion():
			p._finish({"to": p._targets.filter(func(x): return str(x.name) == "Goblin")})
	await _frames(20)
	var hv := attacks_in(sent(net))
	ok("Levitate with Heightened Spell: the foe picked saves at disadvantage", hv.size() == 1 and hv[0].to_id == "g1" and hv[0].get("heavy", false) == true, [hv, sh2.said])
	await bye(sh2)

# ---------- 5: "on your next turn, you gain advantage on your first attack roll against the target" ----------

func go_to(round: int, id: String) -> void:
	net.fight.round = round
	net.fight.cur = id
	net._buzz_turn()
	await _frames(2)

func _strike() -> void:
	var c := caster("2014", ["True Strike", "Fire Bolt"])
	var sh = await sheet(c)
	net._grow_key = ""
	net.clock = load("res://core/clock.gd").fresh()
	net.fight["t0"] = 0
	await go_to(2, "eri")
	ok("the table's clock runs, by the fight's rounds", net._clock_runs() and int(net._my_time().get("e", 0)) == 12, net._my_time())
	await cast(sh, "True Strike", 0)
	ok("2014 True Strike: who it's at is asked, 30 ft", sh.aims == [["True Strike", 30]] and str(U.dg(c.state, "strikeAt").get("id", "")) == "g1", [sh.aims, c.state])
	await go_to(2, "g1")
	await go_to(2, "holt")
	ok("…this round over, you concentrate on it", Play.concentration(c) == "True Strike", c.state)
	await go_to(3, "eri")
	var adv := func() -> String: return str(sh._target_fx({"kind": "spell", "name": "Fire Bolt"}).get("adv", []))
	ok("…still as your next turn starts, by the clock too: advantage", Play.concentration(c) == "True Strike" and adv.call().contains("True Strike"), [Play.concentration(c), net.alert, adv.call()])
	await go_to(3, "g1")
	ok("…not used: over with that turn", Play.concentration(c) == "", c.state)
	# Cast on the turn it was to be used: that one's for the turn after.
	await go_to(4, "eri")
	await cast(sh, "True Strike", 0)
	await go_to(4, "g1")
	ok("…the turn it's cast on doesn't end it", Play.concentration(c) == "True Strike", c.state)
	Play.end_concentration(c)
	net.clock = {}
	await bye(sh)

# ---------- 6: "it doesn't affect you in any way" ----------

func _immune() -> void:
	for y in ["2014", "2024"]:
		var c := caster(y, ["Fire Bolt"])
		var sh = await sheet(c)
		Play.set_condition(c, "Frightened", true)
		Play.set_condition(c, "Charmed", true)
		net.my_entry()["conds"] = [{"n": "Frightened"}, {"n": "Charmed"}]
		net.my_entry()["src"] = {"Charmed": {"id": "g1"}, "Frightened": {"id": "g1"}}
		ok("%s: frightened, disadvantage" % y, str(Play.d20_effects(c, "attack", "int").dis).contains("Frightened"), Play.d20_effects(c, "attack", "int"))
		var who: Dictionary = Reminders.from_whom(net, net.my_entry(), "Charmed")
		ok("…charmed by the goblin", str(who.get("id", "")) == "g1", [who, net.my_entry()])
		ItemPlay.add_spell(c, {"name": "Heroism", "mod": 3, "rounds": 10, "from": "dev2"})
		ok("…then a friend's Heroism: it stays on the sheet and does nothing", Play.has_condition(c, "Frightened") and Play.d20_effects(c, "attack", "int").dis.is_empty(), Play.d20_effects(c, "attack", "int"))
		var rows: Array = Reminders.of(net, net.my_entry(), true)
		ok("…the turn's reminder says so", str(rows).contains("Frightened: immune") and str(rows).contains("Heroism"), rows)
		ItemPlay.add_spell(c, {"name": "Mind Blank", "mod": 3, "hours": 24.0, "from": "dev2"})
		ok("…Mind Blank: charmed by nobody that counts", Reminders.from_whom(net, net.my_entry(), "Charmed").is_empty(), Reminders.from_whom(net, net.my_entry(), "Charmed"))
		Play.set_condition(c, "Poisoned", true)
		var low := passive(c, "perception")
		ItemPlay.add_spell(c, {"name": "Heroes' Feast", "mod": 3, "hours": 24.0, "from": "dev2", "hp": 1})
		ok("…Heroes' Feast over Poisoned: 5 back on passive Perception", passive(c, "perception") == low + 5, [low, passive(c, "perception")])
		await bye(sh)

static func passive(c: Dictionary, id: String) -> int:
	return int(Rules.compute(c).passives.filter(func(p): return p.id == id)[0].total)

# ---------- 7: "the spell ends for a target that attacks or casts a spell" ----------

func unseen(c: Dictionary, from := "") -> void:
	ItemPlay.add_spell(c, {"name": "Invisibility", "conc": "Invisibility", "mod": 3, "hours": 1.0, "from": from})

func _broke() -> void:
	for y in ["2014", "2024"]:
		var c := caster(y, ["Invisibility", "Fire Bolt", "Detect Magic", "Mislead"])
		var sh = await sheet(c)
		var mine := func():
			net._conc_was = ""
			net._buff_sent = {}
			ItemPlay.end_spell(c, "Invisibility", "", true)
			ItemPlay.end_spell(c, "Invisibility", "dev2", true)
			Play.concentrate(c, "Invisibility", "", 2)
			unseen(c)
			net._conc_watch()
		mine.call()
		ItemPlay.broken_by(c, "attack")
		net._broke_watch()
		ok("%s: your own Invisibility, you attack: no more concentration on it" % y, Play.concentration(c) == "" and not "Invisible" in Play.conditions(c) and str(net.alert.text).begins_with("Your Invisibility ended as you attacked"), [Play.concentration(c), net.alert])
		mine.call()
		net._buff_sent = {"Invisibility": {"dev2": {"name": "Invisibility"}}}
		ItemPlay.broken_by(c, "attack")
		net._broke_watch()
		ok("…a friend still has it: you go on", Play.concentration(c) == "Invisibility", c.state)
		net._combat_in("dev2", {"t": "buff_gone", "spell": "Invisibility", "why": "cast"})
		ok("…until they cast a spell, their device says", Play.concentration(c) == "" and str(net.alert.text).contains("Holt cast a spell"), [Play.concentration(c), net.alert])
		mine.call()
		net._buff_sent = {"Invisibility": {"dev2": {"name": "Invisibility"}}}
		ItemPlay.broken_by(c, "attack")
		net._broke_watch()
		net._combat_in("dev2", {"t": "buff_gone", "spell": "Invisibility"})
		ok("…an older app's, with no word of why: as a Dispel Magic's", Play.concentration(c) == "" and str(net.alert.text).begins_with("Dispel Magic"), net.alert)
		Play.concentrate(c, "Detect Magic", "", 1)
		unseen(c, "dev2")
		sent(net)
		ItemPlay.broken_by(c, "attack")
		net._broke_watch()
		var l := relayed(sent(net), "buff_gone")
		ok("…a friend's on you: their device hears it, yours keeps its own", l.size() == 1 and str(l[0].to) == "dev2" and str(l[0].m.why) == "attack" and Play.concentration(c) == "Detect Magic", l)
		Play.concentrate(c, "Mislead", "", 5)
		ItemPlay.add_spell(c, {"name": "Mislead", "conc": "Mislead", "mod": 3, "hours": 1.0, "from": ""})
		ItemPlay.broken_by(c, "attack")
		net._broke_watch()
		ok("…Mislead: its double stays", Play.concentration(c) == "Mislead", c.state)
		# A cast: it ends once that can't be taken back.
		mine.call()
		sh.shut = true
		await cast(sh, "Fire Bolt", 0)
		net._broke_watch()
		ok("…a cast taken back (its to-hit closed): still invisible, still concentrating", Play.concentration(c) == "Invisibility" and "Invisible" in Play.conditions(c), [sh.said, c.state])
		sh.shut = false
		await cast(sh, "Fire Bolt", 0)
		net._broke_watch()
		ok("…cast: both are over", Play.concentration(c) == "" and not "Invisible" in Play.conditions(c), [sh.said, c.state])
		mine.call()
		await cast(sh, "Invisibility", 2, ["Holt"])
		net._broke_watch()
		ok("…cast again, on a friend: that one's concentration stays", Play.concentration(c) == "Invisibility" and not "Invisible" in Play.conditions(c), [sh.said, c.state])
		await bye(sh)
		# Nobody's table: the same.
		mine.call()
		net.role = ""
		net.fight = {}
		ItemPlay.broken_by(c, "attack")
		net._process(0.0)
		ok("…off a table, by itself", Play.concentration(c) == "", c.state)
	net._buff_sent = {}

# ---------- 8: a ritual is a casting, and a readied spell ----------

func _ritual() -> void:
	for y in ["2014", "2024"]:
		var c := caster(y, ["Detect Magic", "Fire Bolt"])
		var sh = await sheet(c)
		net.lock_off = false
		for x in ["ritual", "ready"]:
			unseen(c, "dev2")
			Hide.start(c, 18)
			sh.said = ""
			if x == "ritual":
				net.fight = {}
				sh._cast(0, -1, true)
			else:
				table_of(net, c)
				net.lock_off = false
				sh.ready_spell(1, 0)
			await _frames(12)
			ok("%s, %s: not invisible or hidden any more, and it says so" % [y, "a ritual" if x == "ritual" else "a spell readied"], not "Invisible" in Play.conditions(c) and Hide.total(c) == 0
				and "Casting ends your Invisibility" in sh.said and "Its words give you away" in sh.said, [Play.conditions(c), Hide.total(c), sh.said])
		await bye(sh)
	ItemPlay.broke_from = []

# ---------- 9: the Light button's cantrip ----------

func _light() -> void:
	for y in ["2014", "2024"]:
		var c := caster(y, ["Light"])
		var sh = await sheet(c)
		net.fight = {}
		ok("%s: Light from its button, nothing in the way" % y, LightPick._why(net, c, "cast") == "", LightPick._why(net, c, "cast"))
		c.state["hushed"] = true
		ok("…not in a Silence; a torch is", LightPick._why(net, c, "cast").contains("Silence") and LightPick._why(net, c, "action") == "" and LightPick._why(net, c, "") == "", LightPick._why(net, c, "cast"))
		c.state.erase("hushed")
		c.items.append({"id": "pl", "name": "Plate", "equipped": true, "quantity": 1, "armor": {"ac": 18, "type": "heavy"}})
		ok("…not in armour you aren't trained with", LightPick._why(net, c, "cast").contains("Plate"), LightPick._why(net, c, "cast"))
		c.items.clear()
		unseen(c, "dev2")
		Hide.start(c, 18)
		var p = LightPick.new()
		p.t = Themes.get_theme("obsidian")
		root.add_child(p)
		p._build(c, net, Rect2(10, 10, 60, 30), Callable())
		var row: Control = p.find_child("Light_light", true, false)
		for down in [true, false]:
			var ev := InputEventMouseButton.new()
			ev.button_index = MOUSE_BUTTON_LEFT
			ev.pressed = down
			ev.position = Vector2(5, 5)
			ev.global_position = row.global_position + Vector2(5, 5)
			row.gui_input.emit(ev)
		await _frames()
		ok("…lit: a casting, so you're seen and heard", not "Invisible" in Play.conditions(c) and Hide.total(c) == 0 and str(net.alert.text).contains("Invisibility"), [Play.conditions(c), net.alert])
		await bye(sh)
	ItemPlay.broke_from = []

# ---------- 12: "the spell ends early if you cast it again" ----------

func _again() -> void:
	for x in [["2014", "Magic Weapon", false], ["2024", "Magic Weapon", true], ["2014", "Foresight", true], ["2024", "Foresight", true]]:
		var c := caster(x[0], [x[1]], {"items": [weapon("Dagger", "1d4", "Piercing")]})
		c.spellSlots.standard = [{"level": 9, "max": 9, "used": 0}] if x[1] == "Foresight" else SLOTS.duplicate(true)
		var lv := 9 if x[1] == "Foresight" else 2
		var sh = await sheet(c)
		var off := func(l: Array) -> Array: return relayed(l, "buff_end").filter(func(m): return m.m.get("undo", false) == true).map(func(m): return [m.to, m.m.spell])
		ok("%s %s on a friend" % [x[0], x[1]], relayed(await cast(sh, x[1], lv, ["Holt"]), "buff").size() == 1)
		var l := await cast(sh, x[1], lv, ["Kell"])
		ok("…then on another: %s" % ("the first one's ends" if x[2] else "its concentration tells them"), off.call(l) == ([["dev2", x[1]]] if x[2] else []) and relayed(l, "buff").size() == 1, l)
		l = await cast(sh, x[1], lv, ["me"])
		ok("…then on yourself", off.call(l) == ([["dev3", x[1]]] if x[2] else []) and on_me(c) == [x[1]], [l, on_me(c)])
		if x[2]:
			ItemPlay.add_spell(c, {"name": x[1], "level": lv, "hours": 1.0, "from": "dev2"})
			l = await cast(sh, x[1], lv, ["Holt"])
			ok("…then on the friend again: off you, another caster's stays", ItemPlay.all_on(c).map(func(r): return str(r.get("from", ""))) == ["dev2"], ItemPlay.all_on(c))
		await bye(sh)
	var me := caster("2024", ["Magic Weapon"])
	table_of(net, me)
	ItemPlay.add_spell(me, {"name": "Foresight", "hours": 8.0, "from": "dev2"})
	net._combat_in("dev2", {"t": "buff_end", "spell": "Foresight", "undo": true})
	ok("its words on the friend's device: no concentration in them", str(net.alert.text) == "Foresight ended." and on_me(me).is_empty(), net.alert)

# ---------- 13: "if the character has advantage on the check, add 5" ----------

func _passive() -> void:
	for y in ["2014", "2024"]:
		var c := caster(y, [])
		var was := ["perception", "insight", "investigation"].map(func(id): return passive(c, id))
		var up := func() -> Array: return range(3).map(func(k): return passive(c, ["perception", "insight", "investigation"][k]) - was[k])
		ItemPlay.add_spell(c, {"name": "Enhance Ability", "choose": "Owl's Wisdom" if y == "2014" else "Wisdom", "hours": 1.0, "from": "dev2"})
		ok("%s Enhance Ability, Wisdom: 5 on passive Perception and Insight" % y, up.call() == [5, 5, 0], up.call())
		ItemPlay.add_spell(c, {"name": "Foresight", "hours": 8.0, "from": "dev2"})
		ok("…Foresight: Investigation too, and once only", up.call() == [5, 5, 5], up.call())
		Play.set_condition(c, "Poisoned", true)
		ok("…Poisoned: they cancel out", up.call() == [0, 0, 0], up.call())

# ---------- 15: the small ones ----------

func _small_ones() -> void:
	# a. 2014's Bull's Strength.
	var c := caster("2014", [])
	c.abilities.str.base = 10
	c.items.append({"id": "l", "name": "Lead", "quantity": 1, "weight": 200.0})
	var w := Rules.compute(c)
	ItemPlay.add_spell(c, {"name": "Enhance Ability", "choose": "Cat's Grace", "hours": 1.0, "from": "dev2"})
	ok("STR 10 with 200 lb: over; Cat's Grace is no help", str(w.weight.status) == "over" and str(Rules.compute(c).weight.status) == "over", w.get("weight"))
	ItemPlay.add_spell(c, {"name": "Enhance Ability", "choose": "Bull's Strength", "hours": 1.0, "from": "dev2"})
	w = Rules.compute(c)
	ok("…Bull's Strength: you carry 300", str(w.weight.status) == "ok" and int(w.weight.capacity) == 300, w.weight)
	# b. Mage Armor and armor.
	for y in ["2014", "2024"]:
		c = caster(y, [])
		c.items = [{"id": "sh", "name": "Shield", "equipped": false, "quantity": 1, "armor": {"ac": 2, "type": "shield"}}, {"id": "le", "name": "Leather", "equipped": false, "quantity": 1, "armor": {"ac": 11, "type": "light"}}]
		ItemPlay.add_spell(c, {"name": "Mage Armor", "hours": 8.0, "from": "dev2"})
		Play.set_equipped(c, "sh", true)
		ok("%s Mage Armor: a shield doesn't end it" % y, on_me(c) == ["Mage Armor"], on_me(c))
		Play.set_equipped(c, "le", true)
		Play.set_equipped(c, "le", false)
		ok("…armor does, and it doesn't come back", on_me(c).is_empty(), on_me(c))
		# d. Mass Cure Wounds.
		c = caster(y, ["Mass Cure Wounds", "Healing Word"])
		ok("%s Mass Cure Wounds: 60 ft to its point, 30 more from there" % y, Rules.compute(c).spells.map(func(s): return HealPick.reach_of(s)) == [90, 60], Rules.compute(c).spells.map(func(s): return HealPick.reach_of(s)))
	# e. "A Huge or smaller creature".
	var Edge := preload("res://core/save_edge.gd")
	var edge := func(n: String, size: String, ab: String, y: String) -> Dictionary: return Edge.of({"type": "dragon", "size": size, "abilities": [10, 10, 10, 10, 10, 10]}, [], ab, {"magic": true, "year": y, "spell": n})
	for n in ["Telekinesis", "Arcane Hand", "Bigby's Hand"]:
		ok("2024 %s: nothing on a Gargantuan one, its save on a Huge" % n, edge.call(n, "Gargantuan", "str", "2024").none and "bigger than Huge" in edge.call(n, "Gargantuan", "str", "2024").why and not edge.call(n, "Huge", "str", "2024").none, edge.call(n, "Gargantuan", "str", "2024"))
	ok("…the hand's fist hits any size", not edge.call("Arcane Hand", "Gargantuan", "", "2024").none)
	# f. The free casting spent: the pact slot's level says how many.
	c = caster("2024", ["Bless"])
	c.classes[0].name = "Warlock"
	c.spellSlots = {"standard": [], "pact": {"level": 3, "max": 2, "used": 0}}
	var sh = await sheet(c)
	(func(): sh._cast(0, -1)).call()
	await _frames(6)
	var p: Array = root.get_children().filter(func(q): return q.get_script() == HealPick and not q.is_queued_for_deletion())
	ok("a warlock's Bless from the quick Cast, a level 3 slot: five of them", p.size() == 1 and p[0]._most == 5, [p.size(), p[0]._most if p.size() else 0, sh.said])
	if p.size():
		p[0]._finish({"cancel": true})
	await bye(sh)

# ---------- 15c: 2014's Stinking Cloud, "completely within the cloud" ----------

func _cloud() -> void:
	for y in ["2014", "2024"]:
		var big := {"id": "g1", "name": "Ogre", "art": "ogre", "hp": 59, "hp_max": 59, "ac": 11, "c": 14, "r": 10}
		at_dm([big, {"id": "eri", "name": "Eri", "owner": "dev1", "c": 2, "r": 10}])
		Fight.entry(net.fight, "eri")["conc"] = "Stinking Cloud"
		net.combat_log.append({"k": "area", "id": "a1", "name": "Stinking Cloud", "dev": "dev1", "shape": "sphere", "feet": 20, "c": 11.0, "r": 11.0})
		net._attack_ui({"who": "Eri", "dev": "dev1", "attack": "Stinking Cloud", "to": "Ogre", "to_id": "g1", "dmg": 0, "type": "", "save": true, "save_ab": "con", "dc": 30, "half": false, "cond": [], "fail": "it spends its action retching",
			"conc": true, "at_turn": true, "ed": y, "magic": true})
		await _frames()
		await turn_of("g1")
		ok("%s Stinking Cloud, an ogre half in it: %s" % [y, "not asked" if y == "2014" else "its save"], _hits("Stinking Cloud").size() == int(y == "2024"), _hits("Stinking Cloud"))
		big.c = 11
		net.fight.round = 3
		await turn_of("eri")
		await turn_of("g1")
		ok("…wholly in it: its save", _hits("Stinking Cloud").size() == 1 + int(y == "2024"), _hits("Stinking Cloud"))
		clear()
		net.fight = {}
		net._buzz_turn()
	# A player's, on their own device, by the same words.
	var me := {"id": "eri", "c": 14, "r": 10}
	var a := {"shape": "sphere", "size": 20, "at": Vector2(11, 11)}
	ok("a player of one square at its edge is wholly in it", net._in_zone(me, a, true) and net._wholly("Stinking Cloud", {"ed": "2014"}) and not net._wholly("Stinking Cloud", {"ed": "2024"}) and not net._wholly("Web", {"ed": "2014"}))
