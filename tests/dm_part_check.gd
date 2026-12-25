# Section 12 of the SRD read, the DM's part (SRD 5.1 pages 195-205, SRD 5.2.1 pages 192-203; docs/srd/12-dms-part.md):
# 2024's poisons, and what the DM's "Call a save" can put on a player (two kinds of damage, more than one
# condition, a level of Exhaustion).
#   CC_TABLE_PORTS=-19152 CC_TABLE_CFG=/tmp/x/t.cfg godot --headless --path . -s res://tests/dm_part_check.gd
extends SceneTree

const Play := preload("res://core/play.gd")
const Rules := preload("res://core/engine.gd")
const Items := preload("res://core/srd_items.gd")
const GU := preload("res://core/gear_use.gd")
const Themes := preload("res://ui/themes.gd")
const SaveCall := preload("res://ui/save_call.gd")
const SaveAsk := preload("res://ui/save_ask.gd")
const HurtHeal := preload("res://ui/hurt_heal.gd")
const Net := preload("res://core/table_net.gd")

var passed := 0
var failed := 0

func ok(what: String, good: bool, got = "") -> void:
	if good:
		passed += 1
		print("PASS ", what)
	else:
		failed += 1
		print("FAIL ", what, "  got=", got)

func _initialize() -> void:
	_run.call_deferred()

func _pc(year: String) -> Dictionary:
	return {"id": "p" + year, "meta": {"rules": year}, "identity": {"name": "Eri"}, "classes": [{"name": "Fighter", "level": 5, "hitDie": 10, "hitDiceUsed": 0}],
		"abilities": {"str": {"base": 16}, "dex": {"base": 12}, "con": {"base": 14}, "int": {"base": 10}, "wis": {"base": 10}, "cha": {"base": 10}},
		"items": [], "spells": [], "features": [], "modifiers": [], "hp": {"base": 44}, "speeds": {"walk": 30}, "state": {}}

func _tap(c: Node) -> void:
	for down in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = down
		(c as Control).gui_input.emit(ev)

func _labels(n: Node) -> Array:
	return n.find_children("*", "Label", true, false).map(func(x): return x.text)

func _run() -> void:
	# The poisons, each year's own.
	var p24: Array = Items.POISONS_2024
	ok("2024: 14 poisons, 2014: 14", p24.size() == 14 and Items.POISONS.size() == 14)
	var worm := Items.find("Purple Worm Poison", "2024")
	ok("2024 Purple Worm Poison: DC 21, 10d6", "DC 21" in str(worm.get("description", "")) and "35 (10d6)" in str(worm.get("description", "")), worm)
	var worm14 := Items.find("Purple Worm Poison", "2014")
	ok("2014 Purple Worm Poison: DC 19, 12d6", "DC 19" in str(worm14.get("description", "")) and "42 (12d6)" in str(worm14.get("description", "")), worm14)
	ok("2024 Wyvern Poison DC 14, 2014's 15", "DC 14" in str(Items.find("Wyvern Poison", "2024").get("description", "")) and "DC 15" in str(Items.find("Wyvern Poison", "2014").get("description", "")))
	ok("Spider's Sting only in 2024, Drow Poison only in 2014", not Items.find("Spider's Sting", "2024").is_empty() and Items.find("Spider's Sting", "2014").is_empty()
		and Items.find("Drow Poison", "2024").is_empty() and not Items.find("Drow Poison", "2014").is_empty())
	ok("2024 Torpor halves the speed", "Speed is halved" in str(Items.find("Torpor", "2024").get("description", "")))
	var u24 := _pc("2024")
	var u14 := _pc("2014")
	ok("2024: an injury poison is a Bonus Action to put on, one that's swallowed isn't", [GU.turn_of(u24, worm), GU.turn_of(u24, Items.find("Torpor", "2024"))] == ["bonus", ""],
		[GU.turn_of(u24, worm), GU.turn_of(u24, Items.find("Torpor", "2024"))])

	# What the DM types.
	var two: Dictionary = SaveCall.parse_dmg("1d6 bludgeoning plus 2d8 piercing")
	ok("a spiked pit: both kinds, the second in parts", int(two.get("dmg", 0)) >= 3 and int(two.dmg) <= 22 and two.type == "bludgeoning" and two.parts.size() == 1 and two.parts[0].type == "piercing"
		and int(two.parts[0].n) >= 2 and int(two.parts[0].n) < int(two.dmg), two)
	for s in ["1 piercing and 11 poison", "1 piercing + 11 poison", "1 piercing, 11 poison", "1 piercing damage plus 11 poison damage"]:
		var d: Dictionary = SaveCall.parse_dmg(s)
		ok("\"%s\"" % s, int(d.get("dmg", 0)) == 12 and d.get("parts", []) == [{"n": 11, "type": "poison"}], d)
	ok("a misspelled kind isn't taken", SaveCall.parse_dmg("10 fier").is_empty() and SaveCall.parse_dmg("1d6 fire plus 3 cald").is_empty())
	ok("the bonus of a roll isn't a second kind", SaveCall.parse_dmg("2d6 + 3 fire").type == "fire" and not SaveCall.parse_dmg("2d6 + 3 fire").has("parts"))
	ok("Hurt / heal keeps the second kind too", HurtHeal.parse("1 piercing plus 11 poison").get("parts", []) == [{"n": 11, "type": "poison"}])

	# The call's card: more than one condition, and Exhaustion.
	var t: Dictionary = Themes.get_theme("obsidian")
	var net = Net.get_net(self)
	root.size = Vector2i(400, 860)
	var w: Control = SaveCall.open(self, t, net)
	await process_frame
	for c in ["Poisoned", "Paralyzed", "Exhaustion"]:
		_tap(w.find_child("Cond_" + c, true, false))
		await process_frame
	ok("three of them picked", w._conds == ["Poisoned", "Paralyzed", "Exhaustion"], w._conds)
	_tap(w.find_child("Cond_Paralyzed", true, false))
	await process_frame
	ok("a second tap takes one off", w._conds == ["Poisoned", "Exhaustion"], w._conds)
	_tap(w.find_child("Cond_None", true, false))
	await process_frame
	ok("Nothing clears them", w._conds.is_empty(), w._conds)
	w.close()

	# On the player's device.
	for ch in [u14, u24]:
		var y: String = ch.meta.rules
		net.ch = ch
		var hp0 := int(Rules.compute(ch).hitPoints.current)
		net.take_hit({"id": "a" + y, "from": "Extreme cold", "dmg": 0, "save_ab": "con", "dc": 30, "save_d": 5, "save_only": true, "tire": 1})
		ok(y + ": a failed save: a level of Exhaustion", Play.exhaustion(ch) == 1 and "Exhaustion 1 now" in str(net.log_entry("a" + y).get("note", "")), net.log_entry("a" + y))
		net.take_hit({"id": "b" + y, "from": "Extreme cold", "dmg": 0, "save_ab": "con", "dc": 1, "save_d": 15, "save_only": true, "tire": 1})
		ok(y + ": made: none", Play.exhaustion(ch) == 1, Play.exhaustion(ch))
		net._fix("a" + y, -1, "Undo")
		ok(y + ": the DM's Undo takes it off", Play.exhaustion(ch) == 0, Play.exhaustion(ch))
		net.take_hit({"id": "c" + y, "from": "Crawler Mucus", "dmg": 0, "save_ab": "con", "dc": 30, "save_d": 5, "save_only": true, "cond_fail": "Poisoned, Paralyzed"})
		ok(y + ": Poisoned and Paralyzed, both", Play.has_condition(ch, "Poisoned") and Play.has_condition(ch, "Paralyzed"))
		net._fix("c" + y, -1, "Undo")
		ok(y + ": and both off again", not Play.has_condition(ch, "Poisoned") and not Play.has_condition(ch, "Paralyzed"))
		# 2014's fourth level halves the maximum: the damage first, then the level, and an Undo gives back only the hit.
		Play.set_exhaustion(ch, 3)
		net.take_hit({"id": "d" + y, "from": "A pit", "dmg": 10, "type": "bludgeoning", "parts": [{"n": 6, "type": "piercing"}], "save_ab": "con", "dc": 30, "save_d": 5, "tire": 1})
		var now := int(Rules.compute(ch).hitPoints.current)
		ok(y + ": the damage and the level together", Play.exhaustion(ch) == 4 and now == (mini(hp0 - 10, hp0 / 2) if y == "2014" else hp0 - 10), [Play.exhaustion(ch), now, hp0])
		net._fix("d" + y, -1, "Undo")
		ok(y + ": undone: the level and the damage back", Play.exhaustion(ch) == 3 and int(Rules.compute(ch).hitPoints.current) == hp0, [Play.exhaustion(ch), Rules.compute(ch).hitPoints])
	# What the player reads before they roll.
	var ask: Control = SaveAsk.new().setup(t, u24, {"id": "z", "from": "A spiked pit", "dmg": 14, "type": "bludgeoning", "parts": [{"n": 9, "type": "piercing"}], "half": true, "cond_fail": "Prone", "tire": 1,
		"save_ab": "dex", "dc": 13}, "dex", 1)
	root.add_child(ask)
	await process_frame
	ok("the ask says both kinds, the condition and the level", "On a fail: 14 bludgeoning and piercing and prone and a level of Exhaustion. On a success: half." in _labels(ask), _labels(ask))
	print("%d passed, %d failed" % [passed, failed])
	quit(1 if failed else 0)
