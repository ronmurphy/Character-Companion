# Duet's list of 2026-12-30, the casting part: a Silence, what a feature does on a cast or a hit, who's spared in an
# area, gear in a beast's shape, the Book of Shadows, and the owner's rulings on scrolls, wands and True Strike.
# With tests/mastery_check.gd's table and helpers. Through tests/all.sh (duet30_cast): its own settings. -- OUT_DIR
extends "res://tests/mastery_check.gd"

const Play := preload("res://core/play.gd")
const Effects := preload("res://core/effects.gd")
const ClassPlay := preload("res://core/class_play.gd")
const ItemPlay := preload("res://core/item_play.gd")
const ItemRules := preload("res://core/item_rules.gd")
const ItemSpells := preload("res://core/item_spells.gd")
const Metamagic := preload("res://core/metamagic.gd")
const SaveEdge := preload("res://core/save_edge.gd")
const SrdSpells := preload("res://core/srd_spells.gd")
const Swap := preload("res://core/swap_option.gd")
const U := preload("res://core/util.gd")
const ALL_OF_THEM := 97

var Sub := GDScript.new()

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	out = args[0] if args.size() else "/tmp"
	Image.create(400, 400, false, Image.FORMAT_RGB8).save_jpg("user://t.jpg")
	Net.get_net(self).process_mode = Node.PROCESS_MODE_DISABLED
	# The sheet, its questions answered from a list ("" closes one), what it asked and said kept.
	Sub.source_code = "extends \"res://ui/sheet.gd\"\nvar said := \"\"\nvar asks := []\nvar answers := []\nvar hits := []\n" \
		+ "func _ask_type(name: String, picks: Array, last: String, words := {}, ask := \"\", hint := \"\") -> String:\n\tasks.append([name, picks, ask])\n\treturn str(answers.pop_front()) if answers.size() else \"\"\n" \
		+ "func _hit_roll(bonus: int, title := \"Attack\", a := {}) -> Array:\n\treturn hits.pop_front().duplicate(true) if hits.size() else await super(bonus, title, a)\n" \
		+ "func _aim_first(what: String, reach_ft: int, max_ft := -1, many := false) -> String:\n\treturn \" → Goblin\"\n" \
		+ "func _toast(a, b, c = null, d = 4.0, e = null) -> void:\n\tsaid += str(a) + str(b)\n"
	if Sub.reload() != OK:
		ok("the sheet stand-in reads", false)
	_silence()
	await _silence_sheet()
	_always()
	await _reckless()
	await _empowered()
	await _push()
	await _vigor()
	await _spared()
	await _drink()
	_shape()
	await _patron()
	_ritual()
	await _book()
	_types()
	_from_items()
	await _strike()
	if ran != ALL_OF_THEM:
		print("FAIL %d checks ran, not %d: one crashed on the way (or ALL_OF_THEM is old)" % [ran, ALL_OF_THEM])
		failed += 1
	print("duet30_cast: %d failed" % failed)
	quit(1 if failed else 0)

static func sp(n: String, y: String, cn: String, more := {}) -> Dictionary:
	return SrdSpells.find(n, y).duplicate(true).merged({"source": cn, "ability": "cha", "prepared": true, "alwaysPrepared": false, "usesSlot": true, "uses": null}, true).merged(more, true)

static func caster(cls: String, lv: int, y: String, feats: Array, spells: Array, more := {}) -> Dictionary:
	return hero(cls, lv, [], y, {"features": feats.map(func(n): return {"name": n, "kind": "class"}), "spells": spells.map(func(n): return sp(n, y, cls) if n is String else n),
		"abilities": {"str": {"base": 10}, "dex": {"base": 14}, "con": {"base": 14}, "int": {"base": 18}, "wis": {"base": 10}, "cha": {"base": 18}},
		"spellSlots": {"standard": range(1, 10).map(func(k): return {"level": k, "max": 4, "used": 0})}}.merged(more, true))

func _sheet(c: Dictionary) -> Node:
	var net = Net.get_net(self)
	table_of(net, c)
	net.map_in = true
	net.fight.cur = "eri"
	var sh = Sub.new().setup(c)
	root.add_child(sh)
	await _frames()
	return sh

func _bye(n: Node) -> void:
	n.queue_free()
	await _frames(2)

func _find(n: String) -> Control:
	return root.find_child(n, true, false) as Control

func _press(c: Control) -> void:
	for down in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = down
		c.gui_input.emit(ev)

# The button under a label that starts with these words.
func _button(words: String) -> Control:
	for l in root.find_children("", "Label", true, false):
		if str(l.text).begins_with(words) and l.is_visible_in_tree() and not l.is_queued_for_deletion():
			var c: Node = l
			while c != null and not (c is Control and c.gui_input.get_connections().size()):
				c = c.get_parent()
			if c != null:
				return c
	return null

static func _scroll(n: String, y: String) -> Dictionary:
	return {"id": "s1", "name": "Spell Scroll (%s)" % n, "quantity": 1, "equipped": false, "magic": true}

# ---------- 1, M11 and the ruling on scrolls: a Silence ----------

func _silence() -> void:
	for y in ["2014", "2024"]:
		var c := caster("Wizard", 9, y, [], ["Fireball", "Fire Bolt", "Shield"], {"items": [_scroll("Fireball", y), {"id": "w1", "name": "Wand of Fireballs", "quantity": 1, "equipped": true, "attuned": true, "requiresAttunement": true, "charges": {"max": 7, "used": 0}}]})
		ok("%s: outside a Silence, a spell is cast" % y, Effects.no_casting(c, "Fireball") == "")
		c.state["hushed"] = true
		ok("%s: inside one, not one with words" % y, Effects.no_casting(c, "Fireball").contains("inside a Silence"))
		ok("…a readied one let go, or a Subtle one, has none now", Effects.no_casting(c, "Fireball", {}, true) == "")
		var from := {}
		for o in ItemSpells.options(c):
			from["scroll" if o.scroll else "wand"] = Effects.no_casting(c, "Fireball", ItemSpells.spell_entry(c, o, 1))
		ok("%s: a wand has no words; a scroll's are %s" % [y, "read aloud" if y == "2024" else "no part of it"], from.wand == "" and (from.scroll == "") == (y == "2014"), from)
		var feat := sp("Fireball", y, "Wizard", {"item": {"id": "", "key": "by:Some Feature", "name": "Some Feature"}})
		ok("%s: a feature's casting has its words" % y, Effects.no_casting(c, "Fireball", feat) != "")
		var Reactions = load("res://core/reactions.gd")
		var shield := func() -> bool: return Reactions.for_hit(c, "slashing", {"attack": "Longsword", "roll": 15, "hp_was": 40, "hp": 30}).any(func(r): return str(r.name) == "Shield")
		var inside: bool = shield.call()
		var agent: String = load("res://core/agent_desk.gd")._apply_op(c.duplicate(true), {"op": "cast", "spell": "Fireball", "level": 3})
		c.state.erase("hushed")
		ok("%s: Shield isn't offered there, and is outside" % y, not inside and shield.call(), [inside, shield.call()])
		ok("…nor cast by a chat's agent", agent.begins_with("cant_cast"), agent)

func _silence_sheet() -> void:
	var net = Net.get_net(self)
	for y in ["2014", "2024"]:
		var c := caster("Wizard", 9, y, [], ["Fireball", "Fire Bolt"], {"items": [_scroll("Magic Missile", y)]})
		c.state["hushed"] = true
		var sh = await _sheet(c)
		var bolt: Dictionary = sh.s.attacks.filter(func(a): return str(a.name) == "Fire Bolt")[0]
		await sh.rail_attack(bolt)
		ok("%s: Fire Bolt from the Attacks list stays in, inside a Silence" % y, attacks_in(sent(net)).is_empty() and sh.said.contains("inside a Silence"), sh.said)
		sh.said = ""
		sh.cast_from_item(ItemSpells.options(c)[0], 1)
		await _frames(20)
		ok("%s: a scroll there %s" % [y, "works" if y == "2014" else "doesn't, and isn't used up"], sh.said.contains("inside a Silence") == (y == "2024") and (y == "2014" or int(c.items[0].quantity) == 1), [sh.said, c.items])
		await _bye(sh)

	# Fire in the hand already, cast before the Silence: hurling it takes no words.
	var druid := caster("Druid", 5, "2014", [], ["Produce Flame"])
	druid.state["hushed"] = true
	var sh2 = await _sheet(druid)
	var fire: Dictionary = sh2.s.attacks.filter(func(a): return str(a.name) == "Produce Flame")[0]
	sent(net)
	sh2.hits = [["d20 (15) + 7 = 22", 22, 15, [], ""], ["d20 (15) + 7 = 22", 22, 15, [], ""]]
	await sh2.rail_attack(fire)
	var cold: int = attacks_in(sent(net)).size()
	druid.state["itemsOn"] = [{"key": "sp", "kind": "spell", "name": "Produce Flame", "year": "2014", "at": int(Time.get_unix_time_from_system()), "fight": "", "round": 0, "rounds": 0, "hours": 1}]
	await sh2.rail_attack(fire)
	ok("Produce Flame: not lit there, but hurled when it was lit before", cold == 0 and attacks_in(sent(net)).size() == 1 and sh2.said.contains("inside a Silence"), [cold, sh2.said])
	await _bye(sh2)
	# One above their level, read there: said before the check that could lose it.
	var low := caster("Wizard", 1, "2024", [], ["Fire Bolt"], {"items": [_scroll("Fireball", "2024")], "spellSlots": {"standard": [{"level": 1, "max": 2, "used": 0}]}})
	low.state["hushed"] = true
	var sh1 = await _sheet(low)
	net.combat_log = []
	sent(net)
	sh1.cast_from_item(ItemSpells.options(low)[0], 1)
	await _frames(40)
	ok("2024: a scroll above their level isn't checked for in a Silence", int(low.items[0].quantity) == 1 and sh1.said.contains("inside a Silence") and not str(net.combat_log).contains("check") and not str(sent(net)).contains("check"), [sh1.said, net.combat_log])
	await _bye(sh1)

# ---------- M5: saves with advantage whatever they're against ----------

func _always() -> void:
	var adv := func(c: Dictionary, ab: String) -> Array: return Play.d20_effects(c, "save", ab).adv
	var b := hero("Barbarian", 3, [], "2024", {"features": [{"name": "Danger Sense"}]})
	ok("2024's Danger Sense: advantage on every DEX save, no other", "Danger Sense" in adv.call(b, "dex") and not "Danger Sense" in adv.call(b, "str"), adv.call(b, "dex"))
	ok("…2014's only against what you can see: a reminder", not "Danger Sense" in adv.call(hero("Barbarian", 3, [], "2014", {"features": [{"name": "Danger Sense"}]}), "dex"))
	Play.set_condition(b, "Incapacitated", true)
	ok("…not while Incapacitated", not "Danger Sense" in adv.call(b, "dex"))
	var g := hero("Druid", 5, [], "2024", {"features": [{"name": "Gnomish Cunning"}]})
	ok("2024's Gnomish Cunning: INT, WIS and CHA", ["int", "wis", "cha"].all(func(a): return "Gnomish Cunning" in adv.call(g, a)) and not "Gnomish Cunning" in adv.call(g, "con"))
	g.state["shape"] = {"key": "wolf", "name": "Wolf", "rules": "2024"}
	ok("…a species' trait, so not in a beast's shape", not "Gnomish Cunning" in adv.call(g, "wis"))

	# The player's card for the DM's call: once, as what counts, not a reminder beside it.
	for y in ["2014", "2024"]:
		var made: Dictionary = Maker.make({"year": y, "class": "Barbarian", "species": "Human", "level": 3})
		var card = load("res://ui/save_ask.gd").new().setup(Themes.get_theme("obsidian"), made, {"dc": 15, "attack": "Fireball", "from": "Mage"}, "dex", 2, self)
		var reminded: bool = Array(card.find_children("", "Label", true, false)).any(func(l): return str(l.text).to_lower().begins_with("advantage on dex"))
		ok("%s: the save card %s" % [y, "has no second word of Danger Sense" if y == "2024" else "reminds of Danger Sense"], reminded == (y == "2014"), Array(card.find_children("", "Label", true, false)).map(func(l): return l.text))
		card.free()

# ---------- M4: 2014's Reckless Attack is for your turn ----------

func _reckless() -> void:
	var net = Net.get_net(self)
	for y in ["2014", "2024"]:
		var c := hero("Barbarian", 5, [weapon("Greataxe", "1d12", "Slashing", ["Heavy", "Two-Handed"])], y)
		var sh = await _sheet(c)
		var a := atk(c, "Greataxe")
		var mine: String = sh._reckless_ab(a)
		net.fight.cur = "g1"
		ok("%s: Reckless Attack on your turn, and on another's %s" % [y, "too" if y == "2024" else "not"], mine == "str" and sh._reckless_ab(a) == ("str" if y == "2024" else ""), [mine, sh._reckless_ab(a)])
		await _bye(sh)

# ---------- 9: Empowered Spell on a cantrip from the Attacks list ----------

func _empowered() -> void:
	var net = Net.get_net(self)
	for y in ["2014", "2024"]:
		var c := caster("Sorcerer", 5, y, ["Empowered Spell"], ["Fire Bolt"], {"resources": [{"name": "Sorcery Points", "max": 5, "used": 0, "reset": "long"}],
			"features": [{"name": "Metamagic Options: Empowered Spell", "source": "Metamagic", "description": ""}]})
		var sh = await _sheet(c)
		var bolt: Dictionary = sh.s.attacks.filter(func(a): return str(a.name) == "Fire Bolt")[0]
		var asked := false
		for k in 12:
			sent(net)
			seed(k)
			sh.said = ""
			sh.hits = [["d20 (15) + 7 = 22", 22, 15, [], ""]]
			sh.rail_attack(bolt)
			for i in 40:
				await process_frame
				if _find("EmpowerRoll") != null and not _find("Empower").is_queued_for_deletion():
					asked = true
					_press(_find("EmpowerRoll"))
			if asked:
				break
			net.turn = {}
		ok("%s: Empowered is asked after Fire Bolt's damage" % y, asked)
		var l := attacks_in(sent(net))
		ok("…a point spent, said, and the new damage sent", int(Metamagic.points(c).left) == 4 and sh.said.contains("Empowered") and l.size() == 1, [Metamagic.points(c), sh.said, l.size()])
		await _bye(sh)

# ---------- 2: Repelling Blast on a cantrip that leaves something of its own ----------

func _push() -> void:
	var net = Net.get_net(self)
	var c := caster("Warlock", 5, "2024", [], ["Chill Touch"], {"features": [{"name": "Repelling Blast (Chill Touch)", "of": "Chill Touch", "source": "Eldritch Invocations"}]})
	var sh = await _sheet(c)
	sent(net)
	sh.hits = [["d20 (15) + 7 = 22", 22, 15, [], ""]]
	sh.rail_attack(sh.s.attacks.filter(func(a): return str(a.name) == "Chill Touch")[0])
	await _frames(20)
	var l := attacks_in(sent(net))
	var m: Dictionary = U.dg(l[0], "mastery") if l.size() else {}
	ok("Chill Touch goes to the DM with its own effect and the push", str(m.get("spell", "")) == "Chill Touch" and m.get("push", false) == true, m)
	ok("…read there as both; without it, as before", M.clean(m).get("push", {}).get("p", "") == "Push" and not M.clean({"spell": "Chill Touch", "ed": "2024"}).has("push"), M.clean(m))
	await _bye(sh)
	# The DM's device: both on the hit, both back off a miss.
	Image.create(400, 400, false, Image.FORMAT_RGB8).save_png(out.path_join("m.png"))
	var gob := {"id": "g1", "name": "Goblin", "art": "goblin", "ed": "2024", "hp": 30, "hp_max": 30, "ac": 15, "target": "eri", "c": 11, "r": 10}
	net.ch = {"id": "dm", "identity": {"name": "DM"}, "maps": [{"map": out.path_join("m.png"), "table": true, "grid": {"across": 40, "down": 40}, "tokens": [gob, {"id": "eri", "name": "Eri", "owner": "dev1", "target": "g1", "c": 10, "r": 10}]}]}
	net.shared_file = "m.png"
	net.role = "host"
	net.fight = fight3()
	net.sheets["dev1"] = c
	var th: Dictionary = Themes.get_theme("obsidian")
	var mv = load("res://ui/map_view.gd").new().setup(net.ch, th)
	root.add_child(mv)
	await _frames()
	HitCard.player_attack(self, th, {"who": "Eri", "dev": "dev1", "to_id": "g1", "attack": "Chill Touch", "dmg": 5, "type": "necrotic", "roll": 18, "nofx": true, "mastery": m}, net)
	await _frames(3)
	var hb: Node = root.get_node("HitCards/Box")
	var s: Dictionary = hb.get_child(hb.get_child_count() - 1).get_meta("s")
	ok("the DM's card: no healing, and pushed 10 ft", int(gob.c) == 13 and Fight.entry(net.fight, "g1").get("mast", []).size() == 1 and str(s.mast_line).contains(" · "), [gob.c, Fight.entry(net.fight, "g1"), s.get("mast_line")])
	for x in hb.get_children():
		x.free()
	await _bye(mv)
	net.role = "guest"

# ---------- 10: 2024's Fiendish Vigor ----------

func _vigor() -> void:
	for y in ["2014", "2024"]:
		var got := {}
		var c := caster("Warlock", 5, y, ["Fiendish Vigor"], [sp("False Life", y, "Warlock", {"usesSlot": false})])
		var sh = await _sheet(c)
		for k in 4:
			c.state["tempHp"] = 0
			Net.get_net(self).turn = {}
			sh._cast(0, 1)
			await _frames(30)
			got[int(U.num(c.state.get("tempHp")))] = true
		var top := 12 if y == "2024" else 8
		ok("%s: Fiendish Vigor %s" % [y, "gives the most, not rolled" if y == "2024" else "rolls its die"], got.keys() == [12] if y == "2024" else (got.keys().size() > 0 and got.keys().all(func(n): return n >= 5 and n <= top)), got)
		if y == "2024":
			c.spells[0].usesSlot = true
			sh.s = Rules.compute(c)
			var low := false
			for k in 12:
				c.state["tempHp"] = 0
				Net.get_net(self).turn = {}
				sh._cast(0, 1)
				await _frames(30)
				low = low or int(U.num(c.state.get("tempHp"))) < 12
				if low:
					break
				c.spellSlots.standard[0].used = 0
			ok("…a False Life of your own, with a slot, is rolled", low, c.state)
		await _bye(sh)

# ---------- 6, 7 and 8: who's spared in an area on the map ----------

func _spared() -> void:
	var net = Net.get_net(self)
	var c := caster("Wizard", 9, "2024", ["Sculpt Spells"], ["Fireball", "Slow"])
	var sh = await _sheet(c)
	var toks: Array = c.maps[0].tokens
	toks[0].merge({"c": 1, "r": 1}, true)
	for i in range(1, 4):
		toks[i].merge({"c": 9 + i, "r": 10}, true)
	for i in 5:
		toks.append({"id": "n%d" % i, "name": "Orc %d" % i, "art": "goblin", "c": 10 + i, "r": 11, "hp": 9})
	toks.append({"id": "p1", "name": "Holt", "c": 11, "r": 12, "owner": "holtdev"})
	var mv = load("res://ui/map_view.gd").new().setup(c, Themes.get_theme("obsidian"))
	mv.size = Vector2(1100, 800)
	root.add_child(mv)
	await _frames(10)
	sent(net)
	sh._cast(0, 3)
	await _frames(10)
	var pl = mv.area_place
	ok("Fireball's placing bar", pl != null)
	if pl == null:
		return
	pl.origin = Vector2(12, 11)
	pl._build_bar()
	await _frames(3)
	ok("Sculpt Spells: a creature the DM runs is there to keep safe, with the players", _button("Goblin: takes it") != null and _button("Holt: takes it") != null and _button("Sculpt Spells (0 of 4)") == null)
	for n in ["Goblin: takes it", "Holt: takes it"]:
		_press(_button(n))
		await _frames(3)
	ok("…a tap keeps them safe", pl._spared(pl._inside()).keys().size() == 2, pl.safe)
	for n in ["Grik: takes it", "Orc 0: takes it"]:
		_press(_button(n))
		await _frames(3)
	ok("…four at most", pl._spared(pl._inside()).size() == 4 and _button("Orc 4: takes it") != null)
	_press(_button("Orc 4: takes it"))
	await _frames(3)
	ok("…a fifth isn't", not pl._spared(pl._inside()).has("n4"))
	pl.origin = Vector2(17, 11)
	pl._build_bar()
	await _frames(3)
	ok("…moved off them: their places are free again", pl._spared(pl._inside()).is_empty() and pl._inside().size() > 0, pl._spared(pl._inside()))
	_press(_button("Orc 4: takes it"))
	await _frames(3)
	ok("…for another", pl._spared(pl._inside()).keys() == ["n4"], pl.safe)
	_press(_button("Orc 4: kept safe"))
	await _frames(3)
	pl.origin = Vector2(12, 11)
	pl._build_bar()
	await _frames(3)
	for n in ["Goblin: takes it", "Holt: takes it"]:
		_press(_button(n))
		await _frames(3)
	_press(_button("Cast here"))
	await _frames(30)
	var all := sent(net)
	var line: Dictionary = net.combat_log.filter(func(e): return str(e.get("k", "")) == "area").back()
	var to: Array = attacks_in(all).map(func(r): return str(r.get("to_id", "")))
	ok("…neither gets the Fireball, everyone else does", to.size() == 7 and not "g1" in to and not all.any(func(x): return U.dg(x, "m").get("t") == "hit") and U.ag(line, "safe").has("Goblin"), [to, line])
	# Slow: six at most.
	net.turn = {}
	sh._cast(1, 3)
	await _frames(10)
	mv.area_place.origin = Vector2(12, 11)
	mv.area_place._build_bar()
	await _frames(3)
	_press(_button("Cast here"))
	await _frames(30)
	ok("Slow, cast as it lies: six saves", attacks_in(sent(net)).size() == 6)
	net.turn = {}
	sh._cast(1, 3)
	await _frames(10)
	pl = mv.area_place
	ok("Slow's bar says how many", pl != null and int(pl.most) == 6)
	if pl != null:
		pl.origin = Vector2(12, 11)
		pl._build_bar()
		await _frames(3)
		var inside: Array = pl._inside()
		ok("…eight creatures there: six in it, Holt and two left out", inside.size() == 9 and inside.size() - pl._spared(inside).size() == 6 and _button("Holt: left out") != null, [inside.size(), pl._spared(inside)])
		_press(_button("Orc 4: left out"))
		await _frames(3)
		ok("…a seventh isn't let in", inside.size() - pl._spared(pl._inside()).size() == 6 and pl._spared(pl._inside()).has("n4"))
		_press(_button("Goblin: in it"))
		await _frames(3)
		ok("…nor comes in by itself when a place is free", pl._spared(pl._inside()).has("n4") and pl._spared(pl._inside()).has("g1"), pl._spared(pl._inside()))
		_press(_button("Orc 4: left out"))
		await _frames(3)
		ok("…one left out makes room for another", not pl._spared(pl._inside()).has("n4") and pl._spared(pl._inside()).has("g1"), pl._spared(pl._inside()))
		_press(_button("Cast here"))
		await _frames(30)
		to = attacks_in(sent(net)).map(func(r): return str(r.get("to_id", "")))
		ok("…six saves go to the DM", to.size() == 6 and "n4" in to and not "g1" in to, to)
	# Careful Spell's own save, on the DM's card.
	var edge: Dictionary = SaveEdge.at(null, toks[1], "dex", SaveEdge.how_of({"save_ab": "dex", "dc": 15, "half": true, "save_by": "Careful Spell"}))
	ok("Careful Spell on the DM's card: the save succeeds by itself", int(edge.get("sure", 0)) == 1 and str(edge.get("why", "")) == "Careful Spell", edge)
	await _bye(mv)
	await _bye(sh)

# ---------- 13: 2024's Lifedrinker on the hit that drops it ----------

func _drink() -> void:
	var net = Net.get_net(self)
	var c := caster("Warlock", 12, "2024", ["Pact of the Blade", "Lifedrinker"], [], {"items": [weapon("Longsword", "1d8", "Slashing")], "spellSlots": {"pact": {"max": 3, "used": 0, "level": 5}}})
	var sh = await _sheet(c)
	c.state["damage"] = 20
	var had := int(Rules.compute(c).hitPoints.current)
	var d: Dictionary = ClassPlay.lifedrinker(c, atk(c, "Longsword"))
	var w := func() -> Dictionary: return {"strike": "Lifedrinker", "name": "Longsword", "d": d, "crit": false, "turn": "2:eri", "ms": 0, "seen": [], "tg": net.my_target().duplicate(), "down": true}
	ok("a hit that drops it still asks, and Eldritch Smite's doesn't", sh._asks_down("_strike_wait", w.call()) and not sh._asks_down("_strike_wait", {"d": {"slot": true}}))
	sent(net)
	sh.answers = ["no"]
	sh._strike_ask(w.call())
	await _frames(8)
	ok("…only for the Hit Die; not taken, it's there for the next hit", sh.asks.size() == 1 and str(sh.asks[0][2]).contains("Hit Die") and not sh._rider_used.has("Lifedrinker"), [sh.asks, sh._rider_used])
	sh.answers = ["10"]
	sh._strike_ask(w.call())
	await _frames(20)
	ok("…taken: hit points back, no damage sent, this turn's one had", int(Rules.compute(c).hitPoints.current) > had and attacks_in(sent(net)).is_empty() and sh._rider_used.has("Lifedrinker"), [had, Rules.compute(c).hitPoints])
	await _bye(sh)

# ---------- 15: gear in a beast's shape ----------

func _shape() -> void:
	for y in ["2014", "2024"]:
		var worn := func(n: String, more := {}) -> Dictionary: return {"id": n, "name": n, "quantity": 1, "equipped": true, "attuned": true, "requiresAttunement": true, "magic": true}.merged(more, true)
		var c := hero("Druid", 9, [worn.call("Ring of the Ram", {"charges": {"max": 3, "used": 0}}), worn.call("Ring of Invisibility"), worn.call("Boots of Speed", {"attuned": false}), worn.call("Ring of Free Action"), worn.call("Ring of Elemental Command (Fire)"),
			worn.call("Oathbow", {"weapon": {"baseType": "Longbow", "category": "martial", "attack": "ranged", "damage": "1d8", "damageType": "Piercing", "properties": []}}),
			{"id": "plate", "name": "Plate Armor", "equipped": true, "quantity": 1, "armor": {"type": "heavy", "ac": 18}}], y)
		var elem := {"type": "elemental", "languages": "Ignan"}
		var ram := func() -> String: return ItemSpells.why_not(c, ItemSpells.options(c).filter(func(o): return str(o.id) == "Ring of the Ram")[0])
		ok("%s, in your own shape: the gear works" % y, ram.call() == "" and ItemPlay.switches(c).size() == 2 and ItemPlay.switch_waits(c).size() == 1 and ItemPlay.free_of(c) != "" and ItemRules.elemental_ring(c, elem) != "" and Effects.heavy_armor(c) != "",
			[ram.call(), ItemPlay.switches(c).size(), ItemPlay.free_of(c), ItemRules.elemental_ring(c, elem), Effects.heavy_armor(c)])
		ItemPlay.set_switch(c, Play.item(c, "Ring of Invisibility"), true)
		ItemPlay.set_switch(c, Play.item(c, "Oathbow"), true)
		var was: bool = Play.has_condition(c, "Invisible")
		c.state["shape"] = {"key": "wolf", "name": "Wolf", "rules": y}
		ok("%s, as a wolf: a Ring of the Ram is merged, and says so" % y, ram.call().begins_with("Merged into"), ram.call())
		ok("…nothing to switch on", ItemPlay.switches(c).is_empty() and ItemPlay.switch_waits(c).is_empty())
		ItemPlay.prune(c, "")
		ok("…a Ring of Invisibility that was on goes off, an oath sworn stays", was and not Play.has_condition(c, "Invisible") and ItemPlay.is_on(c, "Oathbow"), [was, Play.conditions(c), ItemPlay.records(c)])
		ok("…no Free Action, no Elemental Command, and Rage works though there's plate", ItemPlay.free_of(c) == "" and ItemRules.elemental_ring(c, elem) == "" and Effects.heavy_armor(c) == "")
		ok("…a potion drunk isn't gear", ItemSpells.why_not(c, {"more": {"drunk": "Potion of Animal Friendship"}, "spell": "Animal Friendship", "cost": 0, "left": 0, "sp": {}}) == "")
	var stone := {"id": "io", "name": "Ioun Stone (Awareness)", "quantity": 1, "equipped": true, "attuned": true, "requiresAttunement": true}
	var a := hero("Druid", 9, [stone], "2014")
	var own := Effects.no_surprise(a)
	a.state["shape"] = {"key": "wolf", "name": "Wolf", "rules": "2014"}
	ok("2014's Ioun Stone of Awareness: not as a wolf", own != "" and Effects.no_surprise(a) == "", own)

# ---------- 21: 2024's Contact Patron ----------

func _patron() -> void:
	for free in [true, false]:
		var c := caster("Warlock", 9, "2024", ["Contact Patron"], [sp("Contact Other Plane", "2024", "Warlock", {"alwaysPrepared": true, "uses": {"max": 1, "used": 0 if free else 1, "reset": "long"}})])
		var sh = await _sheet(c)
		sh.said = ""
		sh._cast(0, -1 if free else 5)
		await create_timer(0.5).timeout
		await _frames(30)
		ok("Contact Other Plane, %s" % ("free from Contact Patron: no save" if free else "with a slot: the save"), sh.said.contains("save, DC 15") != free and sh.said.contains("your save succeeds by itself") == free, sh.said)
		if free:
			ok("…the use is spent, nobody's hurt", int(c.spells[0].uses.used) == 1 and int(U.num(c.state.get("damage"))) == 0 and not Play.has_condition(c, "Incapacitated"), c.state)
		await _bye(sh)

# ---------- 22: 2014's Book of Ancient Secrets ----------

func _ritual() -> void:
	var c := caster("Warlock", 5, "2014", [], ["Comprehend Languages", "Hex"])
	ok("2014: a warlock's own ritual spell isn't cast as one", not Play.can_ritual(c, 0))
	c.features.append({"name": "Book of Ancient Secrets", "source": "Eldritch Invocations", "kind": "option"})
	ok("…with the Book of Ancient Secrets it is", Play.can_ritual(c, 0) and not Play.can_ritual(c, 1))
	c.spells[0].source = "Sorcerer"
	ok("…not a sorcerer's spell beside it", not Play.can_ritual(c, 0))

# ---------- 23: 2024's Pact of the Tome, conjured again ----------

func _book() -> void:
	var c: Dictionary = JSON.parse_string(JSON.stringify(Maker.make({"year": "2024", "class": "Warlock", "species": "Human", "level": 3, "picks": {"invocations": ["Pact of the Tome"]}})))
	c.id = "eri"
	var can := Swap.book_swaps(c)
	var names: Array = can.keys()
	ok("the book's three cantrips and two rituals can be changed", names.size() == 5, names)
	if names.size() != 5:
		return
	var cant: String = names.filter(func(n): return int(SrdSpells.find(n, "2024").level) == 0)[0]
	var rit: String = names.filter(func(n): return int(SrdSpells.find(n, "2024").level) == 1)[0]
	ok("…a cantrip for a cantrip of any class, a ritual for a level 1 ritual, none that's on the sheet", can[cant].all(func(n): return int(SrdSpells.find(n, "2024").level) == 0) \
		and can[rit].all(func(n): return int(SrdSpells.find(n, "2024").level) == 1 and SrdSpells.find(n, "2024").ritual) and not can.values().any(func(l): return l.any(func(n): return c.spells.any(func(s): return s.name == n))), can)
	var sh = await _sheet(c)
	var n: int = c.spells.size()
	var new: String = can[cant][0]
	sh.answers = [cant, new, ""]
	await sh._rest_asks(false)
	ok("asked as a rest ends: one for another", c.spells.size() == n and c.spells.any(func(s): return s.name == new and s.alwaysPrepared and s.source == "Warlock") and not c.spells.any(func(s): return s.name == cant), sh.asks)
	ok("…five still, the new one with them", Swap.book_swaps(c).size() == 5 and Swap.book_swaps(c).has(new), Swap.book_swaps(c).keys())
	sh.asks = []
	sh.answers = [""]
	await sh._book_ask()
	ok("…closed: they stay", sh.asks.size() == 1 and c.spells.size() == n and c.spells.any(func(s): return s.name == new))
	await _bye(sh)
	c.features.append({"name": "Agonizing Blast", "source": "Eldritch Invocations", "kind": "option", "of": new})
	ok("…a cantrip another invocation is for stays", Swap.book_swaps(c).size() == 4 and not Swap.book_swaps(c).has(new))
	# The windows as they are, on the narrowest phone.
	var real = load("res://ui/sheet.gd").new().setup(c)
	real.size = Vector2(360, 720)
	root.size = Vector2i(360, 720)
	root.add_child(real)
	await _frames()
	var words := {}
	for x in can[cant]:
		words[x] = x
	real._ask_type("Book of Shadows", can[cant], "", words, "what instead of %s?" % cant, "Close this to keep %s." % cant)
	await _frames(20)
	var chip := _button(can[cant][-1])
	var first := _button("Book of Shadows")
	ok("the longest list fits a 360 by 720 phone", chip != null and chip.get_global_rect().end.x <= 360 and first != null and _top(real) >= 0.0, [chip.get_global_rect() if chip != null else null, _top(real)])
	await _bye(real)
	var old := hero("Warlock", 5, [], "2014", {"made": {}, "features": [{"name": "Pact of the Tome", "source": "Pact Boon"}]})
	ok("2014's book is for good", Swap.book_swaps(old).is_empty())

# Where the topmost words of the question start.
func _top(sh: Node) -> float:
	var top := INF
	for l in root.find_children("", "Label", true, false):
		if str(l.text).begins_with("Book of Shadows ·"):
			top = minf(top, l.get_global_rect().position.y)
	return top

# ---------- 14 and 28: which spells a Metamagic goes on ----------

func _types() -> void:
	var c := caster("Sorcerer", 17, "2024", ["Metamagic"], [])
	ok("2024's Transmuted Spell on Ice Knife: its cold", Metamagic.changes(c, SrdSpells.find("Ice Knife", "2024")) == ["cold"] and Metamagic.why_not(c, SrdSpells.find("Ice Knife", "2024"), "Transmuted", 1) == "", Metamagic.changes(c, SrdSpells.find("Ice Knife", "2024")))
	ok("2024's Twinned Spell on Etherealness: a higher slot takes more", Metamagic.why_not(c, SrdSpells.find("Etherealness", "2024"), "Twinned", 7) == "", Metamagic.why_not(c, SrdSpells.find("Etherealness", "2024"), "Twinned", 7))
	ok("…not on Aid or Animate Objects", ["Aid", "Animate Objects"].all(func(n): return Metamagic.why_not(c, SrdSpells.find(n, "2024"), "Twinned", 5) != "" or SrdSpells.find(n, "2024").is_empty()))

# ---------- the rulings: an item's spell, and True Strike ----------

func _from_items() -> void:
	for y in ["2014", "2024"]:
		var c := caster("Wizard", 10, y, ["Empowered Evocation"], [], {"items": [_scroll("Fireball", y), {"id": "w1", "name": "Wand of Fireballs", "quantity": 1, "equipped": true, "attuned": true, "requiresAttunement": true, "charges": {"max": 7, "used": 0}}]})
		c.spells = ItemSpells.options(c).map(func(o): return ItemSpells.spell_entry(c, o, 1))
		var once := func(k: int) -> int: return int(Rules.compute(c).spells[k].computed.damage.get("once", 0))
		ok("%s: Empowered Evocation on a scroll's Fireball and a wand's" % y, once.call(0) == 4 and once.call(1) == 4, [once.call(0), once.call(1)])
		c.features = [{"name": "Elemental Affinity"}]
		c.modifiers.append({"type": "resistance", "subType": "fire", "source": "Elemental Affinity"})
		if ClassPlay.affinity(c) != "":
			ok("%s: Elemental Affinity too" % y, once.call(0) == 4, once.call(0))
		else:
			ok("%s: Elemental Affinity's type is read" % y, false, ClassPlay.affinity(c))
		c.features = [{"name": "Empowered Evocation"}]
		c.modifiers.pop_back()
		var cleric := sp("Sacred Flame", y, "Cleric", {"item": {"id": "x", "key": "x", "name": "x"}, "school": "Evocation"})
		ok("…not on a spell that isn't a wizard's", ClassPlay.spell_more(c, cleric, "radiant", Rules.compute(c).abilities).is_empty())
		ok("…nor on an item's own power", ClassPlay.spell_more(c, c.spells[1].merged({"power": true}, true), "fire", Rules.compute(c).abilities).is_empty())

func _strike() -> void:
	var c := caster("Sorcerer", 5, "2024", ["Innate Sorcery"], ["True Strike"], {"items": [weapon("Longsword", "1d8", "Slashing")], "resources": [{"name": "Innate Sorcery", "max": 2, "used": 0, "reset": "long"}]})
	var sh = await _sheet(c)
	var last := {}
	var adv := func() -> bool:
		Net.get_net(self).turn = {}
		sh.said = ""
		sh.answers = ["Longsword", "Radiant"]
		sh._cast(0, -1)
		await create_timer(0.4).timeout
		await _frames(20)
		last["said"] = sh.said
		return sh.said.contains("Innate Sorcery")
	var off: bool = await adv.call()
	Effects.set_on(c, "Innate Sorcery", true)
	sh.s = Rules.compute(c)
	var on: bool = await adv.call()
	ok("2024's True Strike: Innate Sorcery's advantage on the weapon's attack, while it's on", on and not off, [off, on, Effects.is_on(c, "Innate Sorcery"), last])
	await _bye(sh)
