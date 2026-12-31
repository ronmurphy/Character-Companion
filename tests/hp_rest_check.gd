# Before Friday (the user's picks, 2026-12-09: "yes to all the A selections"):
#   - the HP pad: a tap on the hit points, Damage / Heal / Temp HP, typed or dice, resistances count
#   - temp HP: the higher stays; the DM's Hurt or heal (ui/hurt_heal.gd) parses and gives temp HP
#   - Wild Shape: the beasts by level and circle, their temp HP (2014 the beast's HP, 2024 the
#     level, ×3 for the Moon), Leave, the token's picture
#   - Hit Dice on a short rest (pick how many, roll, Rest)
#   - Dodge until your next turn; Stand up from prone takes half your speed, Reset undoes it
#   - the phone's still map draws an area spell's shape (Burning Hands' cone) and ticks who's in it
#   godot --headless --path app -s res://tests/hp_rest_check.gd -- ../samples/ddb-100000001.json OUTDIR
extends SceneTree

const Play := preload("res://core/play.gd")
const Rules := preload("res://core/engine.gd")
const Fight := preload("res://core/fight.gd")
const Themes := preload("res://ui/themes.gd")
const HpPad := preload("res://ui/hp_pad.gd")
const HurtHeal := preload("res://ui/hurt_heal.gd")
const MapStill := preload("res://ui/map_still.gd")
const RollPad := preload("res://ui/roll_pad.gd")

var fails := 0

func eq(what: String, got, want) -> void:
	if str(got) == str(want):
		print("ok   ", what)
	else:
		fails += 1
		print("FAIL ", what, ": got ", got, ", want ", want)

func _named(n: Node, nm: String) -> Array:
	var out := []
	if n.name == nm:
		out.append(n)
	for k in n.get_children():
		out.append_array(_named(k, nm))
	return out

func tap(c: Node) -> bool:
	while c is Control:
		if (c as Control).mouse_default_cursor_shape == Control.CURSOR_POINTING_HAND:
			var d := InputEventMouseButton.new()
			d.button_index = MOUSE_BUTTON_LEFT
			d.pressed = true
			c.gui_input.emit(d)
			var u: InputEventMouseButton = d.duplicate()
			u.pressed = false
			c.gui_input.emit(u)
			return true
		c = c.get_parent()
	return false

func frames(n := 3) -> void:
	for k in n:
		await process_frame

func hp(ch: Dictionary) -> int:
	return int(Rules.compute(ch).hitPoints.current)

func temp(ch: Dictionary) -> int:
	return int(Rules.compute(ch).hitPoints.temp)

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var dir: String = args[1] if args.size() > 1 else "/tmp"
	var ch: Dictionary = load("res://tests/test_char.gd").read(args[0])
	var t := Themes.get_theme("obsidian")
	var full := int(Rules.compute(ch).hitPoints.max)
	Play.heal(ch, 999)  # the sample comes hurt

	# 0. Down at 0 HP and conditions that stop you (the SRD audit, 2026-12-14; both years' rules,
	# core/play.gd speed_zero, cant_act, _go_down, undo_down).
	var conds := func(): return Play.conditions(ch).filter(func(n): return n in ["Unconscious", "Prone"])
	Play.damage(ch, full)
	eq("0 HP: Unconscious and Prone", [hp(ch), conds.call()], [0, ["Unconscious", "Prone"]])
	eq("down: can't move, can't act", [Play.speed_zero(ch), Play.cant_act(ch)], ["Unconscious", "Unconscious"])
	Play.heal(ch, 3)
	eq("healed: no longer Unconscious, still Prone", [hp(ch), conds.call()], [3, ["Prone"]])
	Play.set_condition(ch, "Prone", false)
	Play.damage(ch, 3)
	Play.undo_down(ch)  # Relentless Endurance: 1 HP instead of 0 (ui/sheet.gd, core/table_net.gd)
	Play.heal(ch, 1)
	eq("Relentless Endurance: never down, neither condition", [hp(ch), conds.call()], [1, []])
	Play.heal(ch, 999)
	Play.set_condition(ch, "Unconscious", true)  # a Sleep spell's
	Play.damage(ch, full)
	Play.heal(ch, 5)
	eq("a Sleep spell's Unconscious stays after a heal (only the drop's goes)", conds.call(), ["Prone", "Unconscious"])  # (it fell when it fell asleep: 2026-12-24)
	Play.set_condition(ch, "Unconscious", false)
	Play.set_condition(ch, "Prone", false)
	Play.heal(ch, 999)
	Play.damage(ch, full * 2 + 5)
	eq("killed outright: no conditions added", conds.call(), [])
	Play.set_death_saves(ch, 0, 0)
	Play.damage(ch, 0)
	Play.heal(ch, 999)
	Play.damage(ch, full)
	Play.long_rest(ch)
	eq("a long rest: up, and on their feet", [hp(ch) == full, conds.call()], [true, []])
	# The review, 2026-12-15: an Undo of the hit that dropped them takes both back (it never
	# happened: core/table_net.gd _fix); an Undo of the heal that got them up: Unconscious again.
	Play.damage(ch, full)
	Play.undo_down(ch)  # _fix: up from 0 by an Undo
	Play.heal(ch, full)
	eq("an Undo of the hit that dropped them: up, neither condition", [hp(ch) == full, conds.call()], [true, []])
	Play.damage(ch, full)
	Play.heal(ch, 4)
	ch.state["damage"] = int(ch.state.damage) + 4  # the heal's Undo (ui/turn_ui.gd, _heal_fix_in)
	Play.back_down(ch)
	eq("an Undo of the heal that got them up: 0 HP, Unconscious again, still Prone", [hp(ch), conds.call()], [0, ["Prone", "Unconscious"]])
	Play.heal(ch, 2)
	Play.long_rest(ch)
	eq("healed, then a long rest: on their feet too (the drop's Prone stays marked)", [hp(ch) == full, conds.call()], [true, []])
	Play.damage(ch, full)
	Play.heal(ch, 2)
	Play.set_condition(ch, "Prone", false)  # stood up
	Play.set_condition(ch, "Prone", true)  # shoved down again
	Play.long_rest(ch)
	eq("stood up, shoved down again: that Prone isn't the drop's (a long rest leaves it)", conds.call(), ["Prone"])
	Play.set_condition(ch, "Prone", false)
	Play.heal(ch, 999)
	var keep_rules = (ch.get("meta", {}) as Dictionary).get("rules") if ch.get("meta") is Dictionary else null
	if not (ch.get("meta") is Dictionary):
		ch["meta"] = {}
	for y in ["2014", "2024"]:
		ch.meta["rules"] = y
		Play.set_exhaustion(ch, 5)
		eq("%s Exhaustion 5: %s" % [y, "speed 0" if y == "2014" else "can still move"], Play.speed_zero(ch), "Exhaustion 5" if y == "2014" else "")
		Play.set_exhaustion(ch, 0)
	if keep_rules == null:
		ch.meta.erase("rules")
	else:
		ch.meta["rules"] = keep_rules
	var meta0: Dictionary = (ch.get("meta", {}) as Dictionary).duplicate()
	if not (ch.get("meta") is Dictionary):
		ch["meta"] = {}
	for y in ["2014", "2024"]:
		ch.meta["rules"] = y
		for c in ["Grappled", "Restrained", "Stunned", "Incapacitated", "Paralyzed"]:
			Play.set_condition(ch, c, true)
			eq("%s %s: can't move / can't act" % [y, c], [Play.speed_zero(ch), Play.cant_act(ch)],
				[c if c in ["Grappled", "Restrained", "Paralyzed"] or (c == "Stunned" and y == "2014") else "", c if c in ["Stunned", "Incapacitated", "Paralyzed"] else ""])
			Play.set_condition(ch, c, false)
	ch["meta"] = meta0
	Play.heal(ch, 999)

	# 1. The rules underneath.
	eq("temp HP: the higher stays", [Play.give_temp(ch, 5), Play.give_temp(ch, 3), temp(ch), Play.give_temp(ch, 8), temp(ch)], [true, false, 5, true, 8])
	Play.set_temp(ch, 0)
	ch.state["effects"] = ["Rage"]
	eq("raging: bludgeoning halved", Play.after_defenses(ch, 15, "bludgeoning"), [7, "resistant to bludgeoning"])
	eq("fire isn't", Play.after_defenses(ch, 15, "fire"), [15, ""])
	ch.state["effects"] = []
	eq("no type: all of it", Play.after_defenses(ch, 9, ""), [9, ""])

	# 2. The HP pad on the sheet: a tap on the hit points opens it.
	var sh = load("res://ui/sheet.gd").new().setup(ch)
	root.add_child(sh)
	await frames(2)
	var nums := _named(sh, "HpNumbers")
	eq("the HP card's numbers are there", nums.size(), 1)
	if nums.size():
		tap(nums[0])
	await frames(2)
	var pad = root.get_node_or_null("HpPad")
	eq("a tap opens the HP pad", pad != null, true)
	if pad != null:
		pad.press("1")
		pad.press("4")
		eq("its button says what it does", pad._button_text(), "Take 14")
		pad._apply()
	await frames(2)
	eq("14 damage taken", hp(ch), full - 14)
	# A type with a resistance: half.
	ch.state["effects"] = ["Rage"]
	pad = HpPad.open(self, t, ch, sh._hp_pad_done)
	pad.type = "slashing"
	pad.press("1")
	pad.press("0")
	pad._fill()
	eq("raging, 10 slashing: says 5", pad._button_text(), "Take 5  (10 slashing, resistant)")
	pad._apply()
	await frames(1)
	eq("5 taken", hp(ch), full - 19)
	ch.state["effects"] = []
	# Heal.
	pad = HpPad.open(self, t, ch, sh._hp_pad_done, "heal")
	pad.press("9")
	pad._apply()
	await frames(1)
	eq("healed 9", hp(ch), full - 10)
	# Temp HP, typed.
	pad = HpPad.open(self, t, ch, sh._hp_pad_done, "temp")
	pad.press("6")
	pad._apply()
	await frames(1)
	eq("6 temp HP", temp(ch), 6)
	pad = HpPad.open(self, t, ch, sh._hp_pad_done, "temp")
	pad.press("4")
	eq("4 temp when you have 6: it says so", pad._button_text(), "You have 6 temp HP: the higher stays")
	pad.close()
	# Dice: rolled for you, and temp HP soak first.
	pad = HpPad.open(self, t, ch, sh._hp_pad_done)
	for k in ["2", "d", "6"]:
		pad.press(k)
	eq("dice: the button rolls", pad._button_text(), "Roll 2d6 and take it")
	var before := hp(ch) + temp(ch)
	pad._apply()
	await frames(1)
	var lost := before - hp(ch) - temp(ch)
	eq("2d6 rolled: 2 to 12 off (temp first)", lost >= 2 and lost <= 12 and (temp(ch) == 0 or lost < 6), true)
	eq("not dice: d0 or a lone d", [_pad_ok(t, ch, ["4", "d", "0"]), _pad_ok(t, ch, ["d"])], [false, false])
	Play.set_temp(ch, 0)
	Play.heal(ch, 999)

	# 3. The DM's Hurt or heal: what it reads.
	eq("parse: 4d10 fire", [HurtHeal.parse("4d10 fire").type, int(HurtHeal.parse("4d10 fire").n) >= 4], ["fire", true])
	eq("parse: 10", HurtHeal.parse("10").n, 10)
	eq("parse: not a damage type", HurtHeal.parse("10 banana"), {})

	# 4. Hit Dice on a short rest (Warlock 4: d8).
	eq("hit dice", Play.hit_dice(ch), [{"die": 8, "left": 4, "total": 4}])
	Play.damage(ch, 20)
	sh._changed()
	sh._short_rest_menu()
	await frames(2)
	var plus := _named(sh, "HdPlus")
	if plus.size():
		tap(plus[0])
	await frames(1)
	var rl := _named(sh, "HdRoll")
	eq("the short rest has Roll", rl.size(), 1)
	if rl.size():
		tap(rl[0])
	await frames(1)
	var rest := _named(sh, "HdRest")
	eq("and Rest", rest.size(), 1)
	var h0 := hp(ch)
	if rest.size():
		tap(rest[0])
	await frames(2)
	var con: int = int(Rules.compute(ch).abilities.con.mod)
	var got := hp(ch) - h0
	eq("2 Hit Dice spent", Play.hit_dice(ch)[0].left, 2)
	eq("their HP: 2 to 16 + CON each", got >= maxi(0, 2 + 2 * con) and got <= 16 + 2 * con, true)
	eq("spend back (an Undo) and the long rest", [Play.spend_hit_dice(ch, 8, -1), Play.hit_dice(ch)[0].left], [1, 3])
	Play.heal(ch, 999)
	# "I rolled" (real dice) on a 2024 sheet, CON 6 (−2): a 1 still gives 1 HP (SRD 5.2: "minimum of 1
	# Hit Point"; Duet's SRD night list, 2026-12-21, #2: it gave 0).
	var meta_hd: Dictionary = (ch.get("meta", {}) as Dictionary).duplicate(true)
	var con0 = ch.abilities.con.get("override")
	ch["meta"] = meta_hd.duplicate(true)
	ch.meta["rules"] = "2024"
	ch.abilities.con["override"] = 6
	Play.damage(ch, hp(ch) - 1)  # (at 0 HP 2024 has no short rest)
	sh._changed()
	sh._short_rest_menu()  # one die picked (the window starts at 1)
	await frames(2)
	if _named(sh, "HdOwn").size():
		tap(_named(sh, "HdOwn")[0])
	await frames(2)
	for pd in root.get_children():
		if pd.get_script() == RollPad:
			pd._press("1")
			pd._press("OK")
	await frames(2)
	var h1 := hp(ch)
	if _named(sh, "HdRest").size():
		tap(_named(sh, "HdRest")[0])
	await frames(2)
	eq("2024, CON -2, I rolled a 1: 1 HP (at least 1 a die)", [hp(ch) - h1, Play.hit_dice(ch)[0].left], [1, 2])
	Play.spend_hit_dice(ch, 8, -1)
	ch["meta"] = meta_hd
	ch.abilities.con["override"] = con0
	Play.heal(ch, 999)
	# A class with no hit die in the file (the laptop's Kheldar, 2026-12-21: Barbarian 3 showed "3 of 3 d0"
	# and a short rest offered no d12s): the free rules' die for it. One the rules don't know: left out.
	var mc: Dictionary = ch.duplicate(true)
	mc.classes.append({"name": "Barbarian", "level": 3, "hitDie": null, "hitDiceUsed": 0, "subclass": null, "starting": null})
	mc.classes.append({"name": "Pirate King", "level": 1, "hitDie": null, "hitDiceUsed": 0})
	var d8: Dictionary = Play.hit_dice(ch)[0]
	eq("no hit die in the file: a Barbarian's d12s", Play.hit_dice(mc), [{"die": 12, "left": 3, "total": 3}, d8])
	eq("…the sheet's line says d12, never d0", Play.hit_dice_text(mc), "%d of 4 d8, 3 of 3 d12" % int(d8.left))
	eq("…and one can be spent", [Play.spend_hit_dice(mc, 12, 1), Play.hit_dice(mc)[0].left], [1, 2])

	# 5. Wild Shape.
	var dr: Dictionary = ch.duplicate(true)
	dr.classes = [{"name": "Druid", "subclass": "Circle of the Moon", "level": 6, "hitDie": 8, "hitDiceUsed": 0}]
	dr["resources"] = [{"name": "Wild Shape", "max": 2, "used": 0, "reset": "short"}]
	dr.state = {}
	eq("2014 Moon druid 6: CR 2, no flying", Play.wild_limits(dr), {"cr": 2.0, "no_fly": true, "no_swim": false})
	var beasts := Play.wild_beasts(dr)
	eq("beasts: some, none over CR 2, none that fly, most HP first", [beasts.size() > 10, beasts.all(func(b): return b.cr <= 2.0),
		beasts.all(func(b): return not "fly" in str(load("res://core/monsters.gd").stats(b.key).get("speed", ""))), beasts[0].hp >= beasts[-1].hp], [true, true, true, true])
	eq("no swarms (a swarm of Tiny beasts isn't a Wild Shape form)", beasts.any(func(b): return str(b.key).begins_with("swarm")), false)
	var dr24: Dictionary = dr.duplicate(true)
	dr24["meta"] = {"rules": "2024"}
	var b24 := Play.wild_beasts(dr24)
	eq("a 2014 sheet gets the 2014 beasts, a 2024 sheet the 2024 ones (giant poisonous / venomous snake)",
		[beasts.any(func(b): return b.key == "giant-poisonous-snake"), b24.any(func(b): return b.key == "giant-venomous-snake"),
		b24.all(func(b): return load("res://core/monsters.gd").all("2024").has(b.key))], [true, true, true])
	var bear: Dictionary = beasts.filter(func(b): return b.key == "brown-bear")[0] if beasts.any(func(b): return b.key == "brown-bear") else beasts[0]
	eq("Become a bear: its HP as temp (2014)", Play.take_shape(dr, bear.key, bear.name, bear.hp), bear.hp)
	eq("one use spent, the shape kept", [Play.trackers(dr).filter(func(x): return x.name == "Wild Shape")[0].used, Play.shape(dr).name], [1, bear.name])
	Play.damage(dr, 5)
	eq("damage takes the bear's HP first", [temp(dr), hp(dr) == int(Rules.compute(dr).hitPoints.max)], [bear.hp - 5, true])
	eq("Leave: what's left of them goes (2014)", [Play.leave_shape(dr), temp(dr), Play.shape(dr)], [bear.hp - 5, 0, {}])
	Play.take_shape(dr, bear.key, bear.name, bear.hp)
	var mx := int(Rules.compute(dr).hitPoints.max)
	Play.damage(dr, bear.hp + 3)
	eq("2014: the bear's HP run out, you're yourself, 3 carry on", [Play.shape(dr), hp(dr), str(dr.state.get("shapeDropped", ""))], [{}, mx - 3, bear.name])
	dr.state.erase("shapeDropped")
	Play.heal(dr, 99)
	Play.set_used(dr, Play.wild_key(dr), 0)  # both uses back: with none left there's no shape (Duet's SRD gaps #10)
	var l2: Dictionary = dr.duplicate(true)
	l2["meta"] = {"rules": "2024"}
	l2.classes[0].subclass = null
	eq("2024 druid 6 (no circle): temp HP = level", Play.take_shape(l2, bear.key, bear.name, bear.hp), 6)
	eq("2024: leaving keeps the temp HP", [Play.leave_shape(l2), temp(l2)], [0, 6])
	l2.classes[0].subclass = "Circle of the Moon"
	l2.state = {}
	eq("2024 Moon: three times the level, CR 2", [Play.take_shape(l2, bear.key, bear.name, bear.hp), Play.wild_limits(l2).cr], [18, 2.0])
	eq("a long rest ends the shape", [Play.long_rest(l2) != null, Play.shape(l2)], [true, {}])
	var b2: Array = load("res://core/bonus.gd").options(l2, Rules.compute(l2))
	eq("2024: Wild Shape in the Bonus action list", b2.any(func(e): return str(e.kind) == "shape"), true)
	var d14: Dictionary = dr.duplicate(true)
	d14.classes[0].subclass = null
	var w14: Array = load("res://core/bonus.gd").options(d14, Rules.compute(d14)).filter(func(e): return str(e.name) == "Wild Shape")
	eq("2014 not Moon: in the Bonus list, but it takes the Action", w14.map(func(e): return [e.kind, e.turn]), [["shape", "action"]])
	# The first game (2026-12-11): a 2024 druid at a 2014 table, D&D Beyond's use says "Bonus Action":
	# still the one row that opens the beasts, never a plain "use" row that spends one with no beast.
	var g14: Dictionary = l2.duplicate(true)
	g14.classes[0].subclass = "Circle of the Land"
	g14.resources[0]["activation"] = "Bonus Action"
	g14["features"] = [{"name": "Wild Shape", "description": "As a Bonus Action, you shape-shift into a Beast form."}]
	load("res://core/edition.gd").lock = "2014"
	var wg: Array = load("res://core/bonus.gd").options(g14, Rules.compute(g14)).filter(func(e): return str(e.name).begins_with("Wild Shape"))
	load("res://core/edition.gd").lock = ""
	eq("2024 sheet at a 2014 table: one Wild Shape row, the beasts, the Action", wg.map(func(e): return [e.kind, e.turn]), [["shape", "action"]])
	# The panel: tiles, Become.
	var left := Node.get_orphan_node_ids().size()
	var ws0 = load("res://ui/wild_shape.gd").open(self, t, dr, func(_r): pass)
	ws0.free()
	eq("the Wild Shape list opened and closed: nothing left behind", Node.get_orphan_node_ids().size() - left, 0)
	var ws = load("res://ui/wild_shape.gd").open(self, t, dr, func(_r): pass)
	await frames(2)
	# The top 6 first (the most hit points), then "All N beasts".
	var live := func(): return ws._tiles.get_children().filter(func(c): return not c.is_queued_for_deletion())
	eq("the top 6 first, and All N", [live.call().size(), _named(ws, "AllBeasts").size() == 1 and _named(ws, "AllBeasts")[0].visible], [6, true])
	# Land first (no sea beasts at the top); Water shows the swimmers.
	eq("Land first: no water beast among them", live.call().any(func(c): return str(c.name) in ["Beast_plesiosaurus", "Beast_hunter-shark", "Beast_giant-octopus"]), false)
	tap(_named(ws, "Where_Water")[0])
	await frames(2)
	eq("Water: the swimmers", live.call().any(func(c): return str(c.name) == "Beast_plesiosaurus"), true)
	tap(_named(ws, "Where_Land")[0])
	await frames(2)
	# The search box (a long list on a phone): "wolf" leaves only wolves; nonsense leaves the "no beast" line.
	var find := _named(ws, "FindBeast")
	eq("a search box for the long list", find.size(), 1)
	if find.size():
		(find[0] as LineEdit).text_changed.emit("WOLF")
		await frames(2)
		var names: Array = ws._tiles.get_children().filter(func(c): return not c.is_queued_for_deletion()).map(func(c): return str(c.name))
		eq("only wolves", names.size() > 0 and names.all(func(n): return n.contains("wolf")), true)
		(find[0] as LineEdit).text_changed.emit("zzz")
		await frames(2)
		eq("nothing found: the line says so", [ws._shown().size(), ws._none.visible], [0, true])
		(find[0] as LineEdit).text_changed.emit("")
		await frames(2)
	tap(_named(ws, "AllBeasts")[0])
	await frames(2)
	eq("All: every land beast, the button gone", [live.call().size(), _named(ws, "AllBeasts")[0].visible], [Play.wild_beasts(dr).filter(func(b): return not b.water).size(), false])
	var tile := _named(ws, "Beast_" + str(bear.key).validate_node_name())
	eq("the bear's tile", tile.size(), 1)
	if tile.size():
		tap(tile[0])
	await frames(1)
	var become := _named(root, "BecomeBeast")
	eq("Become a Brown Bear", become.size() and str((become[0] as Control).find_children("*", "Label", true, false)[0].text).begins_with("Become a "), true)
	if become.size():
		tap(become[0])
	await frames(1)
	eq("in the shape", str(Play.shape(dr).get("key", "")), str(bear.key))
	# The beast's statistics on the sheet: its AC, speeds and attacks.
	var bc: Dictionary = Rules.compute(dr)
	eq("the bear's AC, walk and climb, Bite and Claws", [int(bc.armorClass.total), bc.speeds.map(func(x): return [x.type, x.value]), bc.attacks.map(func(a): return [a.name, a.toHit, a.damage])],
		[11, [["walk", 40], ["climb", 30]], [["Bite", 5, "1d8+4 Piercing"], ["Claws", 5, "2d6+4 Slashing"]]])
	var in_bear := Rules.compute(dr)
	dr.state.erase("shape")
	var me0 := Rules.compute(dr)
	dr.state["shape"] = {"key": bear.key, "name": bear.name, "temp": bear.hp}
	eq("the bear's STR 19, DEX 10, CON 16; your INT, WIS, CHA; your max HP", [in_bear.abilities.str.score, in_bear.abilities.dex.score, in_bear.abilities.con.score,
		in_bear.abilities.wis.score == me0.abilities.wis.score, in_bear.hitPoints.max == me0.hitPoints.max], [19, 10, 16, true, true])
	eq("its STR in Athletics and the STR save", [in_bear.skills.filter(func(s): return s.id == "athletics")[0].parts[0].value, in_bear.saves.str.parts[0].value], [4, 4])
	# Both years: the beast's skill and save proficiencies too, and its bonus where it's higher (a Giant
	# Spider's Stealth +7 beats DEX 16's +3 and the proficiency it brings; SRD 5.1 and 5.2).
	eq("a stat block's skills and saves read", [Rules.stat_bonuses("Perception +3, Sleight of Hand +4"), Rules.stat_bonuses("DEX +5, CON +7")],
		[{"perception": 3, "sleight-of-hand": 4}, {"dex": 5, "con": 7}])
	var keep_shape: Dictionary = dr.state.shape
	dr.state["shape"] = {"key": "giant-spider", "name": "Giant Spider", "temp": 0}
	var sp: Dictionary = (Rules.compute(dr).skills as Array).filter(func(s): return s.id == "stealth")[0]
	eq("2014, a Giant Spider: Stealth +7, proficient, why in its parts", [sp.total, float(sp.prof) >= 1.0, sp.parts.any(func(p): return str(p.label).begins_with("Giant Spider's own +7"))], [7, true, true])
	var in_bear_perc: Dictionary = (in_bear.skills as Array).filter(func(s): return s.id == "perception")[0]
	eq("the bear's Perception +3 at least", in_bear_perc.total >= 3 and float(in_bear_perc.prof) >= 1.0, true)
	dr.state["shape"] = keep_shape
	var l2_had = l2.get("state", {}).get("shape")
	l2.state["shape"] = {"key": "giant-spider", "name": "Giant Spider", "temp": 0}
	var sp24: Dictionary = (Rules.compute(l2).skills as Array).filter(func(s): return s.id == "stealth")[0]
	eq("2024 the same (SRD 5.2: \"use the one in the stat block\"): Stealth +7", [sp24.total, sp24.parts.any(func(p): return str(p.label).contains("Giant Spider"))], [7, true])
	if l2_had == null:
		l2.state.erase("shape")
	else:
		l2.state["shape"] = l2_had
	# 2014: heals go to the beast's hit points (temp HP here), up to the bear's 34; yours stay.
	var own_hp := hp(dr)
	Play.damage(dr, 10)
	eq("10 damage: the bear's 34 → 24, yours stay", [temp(dr), hp(dr)], [24, own_hp])
	var hg: Dictionary = load("res://core/heal_to.gd").give(null, dr, {"kind": "me"}, 6, "Potion")
	eq("a 6 HP heal: the bear's 30, it says so", [temp(dr), hp(dr), int(hg.healed), str(hg.line).begins_with("The Brown Bear")], [30, own_hp, 6, true])
	Play.heal(dr, 50)
	eq("no more than the bear's 34", temp(dr), 34)
	# The token's picture: the beast's.
	var mv = load("res://ui/map_view.gd").new()
	mv.ch = dr
	eq("your token shows the beast", mv._token_pic({"me": true}) == load("res://ui/map_view.gd").monster_pic(str(bear.key)), true)
	mv.free()

	# 6. Dodge and Stand up, at a table on your turn.
	var img := Image.create(600, 400, false, Image.FORMAT_RGB8)
	img.fill(Color(0.4, 0.35, 0.3))
	var map_path := dir.path_join("hpmap.png")
	img.save_png(map_path)
	var net = load("res://core/table_net.gd").get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.role = "host"
	net.ch = ch
	net.shared_file = map_path.get_file()
	ch["maps"] = [{"map": map_path, "table": true, "grid": {"x": 0.0, "y": 0.0, "w": 1.0 / 30, "h": 0.05, "across": 30, "down": 20},
		"tokens": [{"id": "me", "name": "Kheldar", "me": true, "c": 10, "r": 10},
		{"id": "g1", "name": "Goblin", "art": "goblin", "c": 12, "r": 10, "hp": 7},
		{"id": "g2", "name": "Goblin 2", "art": "goblin", "c": 10, "r": 12, "hp": 7}]}]
	var f := Fight.start([{"id": "me", "name": "Kheldar", "owner": net.device_id()}, {"id": "g1", "name": "Goblin", "art": "goblin"}], net.device_id())
	Fight.set_init(f, "me", 18, 14)
	Fight.set_init(f, "g1", 1, 1)
	Fight.next(f)
	net.fight = f
	net.turn = {}
	eq("Kheldar's turn", net.is_my_turn(), true)
	net.turn_use("action", "Dodge")
	eq("dodging on your turn", net.dodging(), true)
	Fight.next(f)  # the goblin's turn
	eq("still dodging on the goblin's turn", net.dodging(), true)
	Fight.next(f)  # round 2: yours again
	eq("your next turn: not any more", net.dodging(), false)
	var tu: Dictionary = net.my_turn()
	tu.did.append("Bonus: Patient Defense: Dodge")
	eq("Patient Defense's Dodge counts", net.dodging(), true)
	tu.did.clear()
	Play.set_condition(ch, "Prone", true)
	var tui = load("res://ui/turn_ui.gd").new()
	tui.net = net
	tui.ch = ch
	tui.process_mode = Node.PROCESS_MODE_DISABLED
	root.add_child(tui)
	tui._stand_up(15)
	eq("Stand up: not prone, 15 ft used", [Play.has_condition(ch, "Prone"), int(net.my_turn().moved)], [false, 15])
	var mine: Dictionary = load("res://ui/table_map.gd").my_token(net)
	eq("the turn began on Kheldar's square", net.my_turn().get("from"), [10, 10])
	mine.c = 13  # walked on the phone's upright map: no wide map on screen (tui._map is null)
	tui._reset_move()
	eq("Reset: prone again, the feet back", [Play.has_condition(ch, "Prone"), int(net.my_turn().moved)], [true, 0])
	eq("Reset with no wide map (a phone upright): the token back too", [int(mine.get("c", -1)), int(mine.get("r", -1))], [10, 10])
	Play.set_condition(ch, "Prone", false)
	tui.queue_free()
	# Damage typed on your own pad, at a table: a line in the history, and the DM's Undo gives it back.
	Play.set_temp(ch, 0)
	var hp_a := hp(ch)
	sh._hp_pad_done({"mode": "damage", "n": 6, "type": "fire"})
	await frames(1)
	var own: Array = net.combat_log.filter(func(e): return e.get("own", false))
	eq("the pad's damage is in the history", [own.size(), int(own[0].taken) if own.size() else -1, str(own[0].type) if own.size() else ""], [1, 6, "fire"])
	eq("6 taken", hp(ch), hp_a - 6)
	if own.size():
		net._fix(str(own[0].id), -1, "Undo")
	eq("the DM's Undo gives it back", hp(ch), hp_a)
	# The − taps: one line adding up while they come quickly; + is a heal line.
	sh._hp_step(-1)
	sh._hp_step(-1)
	sh._hp_step(-1)
	var steps: Array = net.combat_log.filter(func(e): return e.get("own", false) and not e.get("undone", false))
	eq("three − taps: one line, 3 taken", [steps.size(), int(steps[0].taken) if steps.size() else -1, hp(ch)], [1, 3, hp_a - 3])
	if steps.size():
		net._fix(str(steps[0].id), -1, "Undo")
	eq("its Undo gives all 3 back", hp(ch), hp_a)
	sh._hp_step(-2)
	sh._hp_step(1)
	sh._hp_step(1)
	var heals: Array = net.combat_log.filter(func(e): return str(e.get("k", "")) == "heal" and str(e.get("what", "")) == "+ on the sheet")
	eq("then + twice: a heal line of 2", [heals.size(), int(heals[0].got) if heals.size() else -1, hp(ch)], [1, 2, hp_a])
	# Codex's review, 2026-12-15. A hit drops them, a heal gets them up (still lying), then the DM's
	# Undo of the hit: the drop never happened, so not Prone either.
	net.take_hit({"id": "cx1", "from": "Ogre", "dmg": hp(ch), "type": "bludgeoning"})
	eq("dropped: Unconscious and Prone", [hp(ch), Play.has_condition(ch, "Unconscious"), Play.has_condition(ch, "Prone")], [0, true, true])
	Play.heal(ch, 1)
	eq("healed to 1: up, still Prone", [Play.has_condition(ch, "Unconscious"), Play.has_condition(ch, "Prone")], [false, true])
	net._fix("cx1", -1, "Undo")
	eq("then the hit's Undo: all HP back, not Prone", [hp(ch), Play.has_condition(ch, "Prone")], [hp_a + 1 if hp_a + 1 <= int(Rules.compute(ch).hitPoints.max) else int(Rules.compute(ch).hitPoints.max), false])
	ch.state["damage"] = 0
	# A hit that didn't drop them, undone after a later drop and heal: that drop's Prone stays.
	net.take_hit({"id": "cx2", "from": "Goblin", "dmg": 2, "type": "slashing"})
	net.take_hit({"id": "cx3", "from": "Ogre", "dmg": hp(ch) + 2, "type": "bludgeoning"})
	Play.heal(ch, 3)
	net._fix("cx2", -1, "Undo")
	eq("an Undo of an earlier hit: the later drop's Prone stays", [hp(ch), Play.has_condition(ch, "Prone")], [3, true])
	Play.set_condition(ch, "Prone", false)
	ch.state["damage"] = 0
	# The later one dropped them only because of those 2: at 2 after it, they never fell (2026-12-26).
	net.take_hit({"id": "cx2b", "from": "Goblin", "dmg": 2, "type": "slashing"})
	net.take_hit({"id": "cx3b", "from": "Ogre", "dmg": hp(ch), "type": "bludgeoning"})
	Play.heal(ch, 3)
	net._fix("cx2b", -1, "Undo")
	eq("…and one that wouldn't have dropped them without it: 2 left, 3 healed, not Prone", [hp(ch), Play.has_condition(ch, "Prone")], [5, false])
	Play.set_condition(ch, "Prone", false)
	ch.state["damage"] = 0
	# Unconscious, Stunned…: a DEX save fails by itself, with no d20 in the roll log.
	Play.set_condition(ch, "Stunned", true)
	net.take_hit({"id": "cx4", "from": "Fireball", "dmg": 8, "type": "fire", "save_ab": "dex", "dc": 5, "save_d": 20})
	var cx4: Dictionary = net.log_entry("cx4")
	eq("Stunned: the DEX save fails by itself, full damage, no roll", [cx4.get("saved"), int(cx4.get("taken", -1)), cx4.has("save_roll"), "fails, stunned" in str(cx4.get("note", ""))], [false, 8, false, true])
	net.take_hit({"id": "cx5", "from": "Poison", "dmg": 4, "type": "poison", "save_ab": "con", "dc": 5, "save_d": 20})
	eq("Stunned: a CON save is still rolled", net.log_entry("cx5").get("saved"), true)
	Play.set_condition(ch, "Stunned", false)
	ch.state["damage"] = 0
	# Restrained: the save's pad starts at Disadvantage, and says why.
	Play.set_condition(ch, "Restrained", true)
	var sk = load("res://ui/save_ask.gd").new()
	sk.setup(t, ch, {"dc": 12, "attack": "Web"}, "dex", 2)
	root.add_child(sk)
	await frames(1)
	eq("Restrained: the DEX save's pad starts at Disadvantage", [sk._mode, sk.find_child("SaveWhy", true, false) != null], [2, true])
	sk.queue_free()
	Play.set_condition(ch, "Restrained", false)

	# 7. The phone held upright: Burning Hands' cone on the still map, aimed by a tap.
	var spec := {"shape": "cone", "size": 15, "range": 0, "from_self": true, "title": "Burning Hands · 3d6 fire"}
	var q = MapStill.new()
	q.t = t
	var pic: Control = MapStill.make(net, ch, t, {})
	pic.size = Vector2(400, 300)
	q._ask_area(self, net, pic, {}, spec)
	root.add_child(q)
	await frames(2)
	eq("the cone is there", str(pic.area_now().get("shape", "")), "cone")
	eq("aimed at the nearest goblin, it's ticked", pic.area_ids(), ["g1"])
	pic.tapped.emit(Vector2i(10, 13), {})  # a tap below you: the cone turns
	await frames(1)
	eq("tapped below: the other goblin", pic.area_ids(), ["g2"])
	var res: Dictionary = q._result({"g2": true}, pic.me_tok, spec, pic.area_now())
	eq("the result is a cone (not a burst in the middle)", [str(res.shape), str(res.area.get("shape", "")), res.monsters.size()], ["cone", "cone", 1])
	q.queue_free()
	# A spell cast at a distance (Shatter, 60 ft): aimed past its range, it says so and Cast waits.
	var sp2 := {"shape": "sphere", "size": 10, "range": 60, "title": "Shatter · 3d8 thunder"}
	var q2 = MapStill.new()
	q2.t = t
	var pic2: Control = MapStill.make(net, ch, t, {})
	pic2.size = Vector2(400, 300)
	q2._ask_area(self, net, pic2, {}, sp2)
	root.add_child(q2)
	await frames(2)
	# Zoomed out to the whole range: 60 ft (12 squares) either side of you, as far as the map goes.
	var rx: Array = [pic2._off.x + (pic2.g0.x + maxf(0.0, 10.5 - 12) * pic2.sq.x) * pic2._scale, pic2._off.x + (pic2.g0.x + (10.5 + 12) * pic2.sq.x) * pic2._scale]
	eq("the range in view", [rx[0] >= -1.0, rx[1] <= pic2.size.x + 1.0], [true, true])
	pic2.tapped.emit(Vector2i(28, 10), {})
	await frames(1)
	eq("Shatter aimed 90 ft away: out of range", [pic2.area_far(), pic2.area_away_ft(), q2._cast_l.text, q2._far_l.visible], [true, 90, "Out of range", true])
	pic2.tapped.emit(Vector2i(14, 10), {})
	await frames(1)
	eq("aimed 20 ft away: in range", [pic2.area_far(), q2._far_l.visible], [false, false])
	q2.queue_free()
	# The pegboard flashes an area cast at the table.
	var peg: Control = MapStill.make(net, ch, t, {})
	root.add_child(peg)
	await frames(1)
	net.log_put({"k": "area", "shape": "cone", "feet": 15, "ax": 10.5, "ay": 10.5, "dx": 1.0, "dy": 0.0, "w": 5, "at": Time.get_unix_time_from_system()})
	await create_timer(0.7).timeout
	eq("the pegboard flashes it", peg._flashes.size(), 1)
	peg.queue_free()

	await frames(2)
	print("hp_rest_check: %d failed" % fails)
	quit(1 if fails else 0)

func _pad_ok(t: Dictionary, ch: Dictionary, keys: Array) -> bool:
	var p = HpPad.open(self, t, ch, func(_r): pass)
	for k in keys:
		p.press(k)
	var ok: bool = p._ok()
	p.close()
	return ok
