# The Bonus action list's buttons in the turn strip (ui/turn_ui.gd; the user's pick, 2026-12-08: A):
# each does what it says (heals, spends, marks the turn), "Not used after all" gives it back, and
# healing for another player knows how far they are and whether they're connected.
# Tamsin from the sample, and copies of him as a fighter, a barbarian and a rogue.
#   godot --headless --path app -s res://tests/bonus_ui_check.gd -- ../samples/ddb-100000001.json
extends SceneTree

const Fight := preload("res://core/fight.gd")
const Bonus := preload("res://core/bonus.gd")
const Rules := preload("res://core/engine.gd")
const Play := preload("res://core/play.gd")
const Effects := preload("res://core/effects.gd")
const HealTo := preload("res://core/heal_to.gd")
const Edition := preload("res://core/edition.gd")

var fails := 0
var kept := []

func eq(what: String, got, want) -> void:
	if str(got) == str(want):
		print("ok   ", what)
	else:
		fails += 1
		print("FAIL ", what, ": got ", got, ", want ", want)

func hp(ch: Dictionary) -> int:
	return int(Rules.compute(ch).hitPoints.current)

func opt(ch: Dictionary, kind: String) -> Dictionary:
	for e in Bonus.options(ch, Rules.compute(ch)):
		if str(e.kind) == kind:
			return e
	return {}

# A row as the turn strip lists it (the table's potion rule applied).
func uopt(ui, kind: String) -> Dictionary:
	for e in ui._bonus_opts():
		if str(e.kind) == kind:
			return e
	return {}

# What this device last queued for the host (a guest's messages), as text.
func last_sent(net) -> String:
	return (net._out.back() as PackedByteArray).get_string_from_utf8() if net._out.size() else ""

# A tap on the control showing text (a chip, a button), as a finger would. False when none shows it.
func tap_text(n: Node, text: String) -> bool:
	var lb := _label(n, text)
	var c: Node = lb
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

func _label(n: Node, text: String) -> Label:
	if n == null:
		return null
	if n is Label and (n as Label).text == text:
		return n
	for k in n.get_children():
		var r := _label(k, text)
		if r != null:
			return r
	return null

# A sheet and a turn strip for ch, on its own turn (the goblin rolls last).
func setup(ch: Dictionary) -> Array:
	for n in kept:
		n.queue_free()
	var sh = load("res://ui/sheet.gd").new().setup(ch)
	root.add_child(sh)
	var net = load("res://core/table_net.gd").get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.role = ""
	net.ch = ch
	net.save_cb = func(): pass
	var f := Fight.start([{"id": "a", "name": str(ch.identity.name), "owner": net.device_id()}, {"id": "b", "name": "Goblin", "art": "goblin"}], net.device_id())
	Fight.set_init(f, "a", 18, 14)
	Fight.set_init(f, "b", 1, 1)
	Fight.next(f)
	net.fight = f
	net.turn = {}
	var ui = load("res://ui/turn_ui.gd").new()
	root.add_child(ui)
	ui.set_character(ch, "obsidian")
	ui.active = true
	ui.net = net
	kept = [sh, ui]
	await process_frame
	return [net, ui]

func _initialize() -> void:
	load("res://tests/roll_tap.gd").on(self)  # the roll box's Roll, pressed
	_run.call_deferred()

func _run() -> void:
	var path: String = OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args().size() else "../samples/ddb-100000001.json"
	var kh: Dictionary = load("res://core/import_ddb.gd").convert(JSON.parse_string(FileAccess.get_file_as_string(path)))
	var s := await setup(kh)
	var net = s[0]
	var ui = s[1]

	# Healing Light on yourself: 2 dice spent, healed, the turn says so, the history has it.
	kh.state["damage"] = 13
	var hl := opt(kh, "pool")
	var hp0 := hp(kh)
	ui._bsel = {"n": 2, "to": ""}
	await ui._bonus_go(hl)
	eq("Healing Light: 2 dice spent", Bonus.left_of(kh, str(hl.uses.key)), int(hl.uses.left) - 2)
	eq("healed 2..12", hp(kh) - hp0 >= 2 and hp(kh) - hp0 <= 12, true)
	eq("the bonus action is marked, by Healing Light", [net.my_turn().bonus, ui.bonus_by(net.my_turn())], [true, "Healing Light"])
	eq("in the history", net.combat_log.filter(func(x): return x.k == "heal").size(), 1)
	# Not used after all: both dice and the healing back.
	ui._bonus_undo()
	eq("Not used after all: the dice back", Bonus.left_of(kh, str(hl.uses.key)), int(hl.uses.left))
	eq("and the healing", hp(kh), hp0)
	# Up from 0 HP, then "Not used after all": down again, with the death saves you had (2026-12-08).
	kh.state["damage"] = int(Rules.compute(kh).hitPoints.max)
	Play.set_death_saves(kh, 2, 1)
	ui._bsel = {"n": 1, "to": ""}
	await ui._bonus_go(hl)
	eq("healed from 0 HP: up, the saves cleared", [Play.death_state(kh), Play.death_saves(kh)], ["", {"success": 0, "fail": 0}])
	eq("the history line keeps them", net.combat_log.back().get("saves", []), [2, 1])
	ui._bonus_undo()
	eq("Not used after all: down again, 2 successes and 1 failure back", [hp(kh), Play.death_saves(kh)], [0, {"success": 2, "fail": 1}])
	kh.state["damage"] = 13
	Play.set_death_saves(kh, 0, 0)

	# A potion, the table's way (the user, 2026-12-08): the first a turn is the bonus action, a
	# second one takes the Action; undo puts it back in the pack.
	net.turn = {}
	var pot := uopt(ui, "potion")
	eq("the table's rule: a potion is the bonus action", [pot.turn, pot.note], ["bonus", ""])
	ui._bsel = {"n": 1, "to": ""}
	await ui._bonus_go(pot)
	eq("potion drunk: one left, healed, the bonus action used", [str(uopt(ui, "potion").name), hp(kh) > hp0, net.my_turn().bonus, net.my_turn().action], ["Potion of Healing", true, true, false])
	var hp1 := hp(kh)
	var pot2 := uopt(ui, "potion")
	eq("a second potion this turn takes the Action", [pot2.turn, pot2.note], ["action", "Your bonus action is used: another potion takes your Action"])
	await ui._bonus_go(pot2)
	eq("drunk: none left, the Action used too", [uopt(ui, "potion").ok, net.my_turn().action], [false, true])
	ui._bonus_undo("act_undo")
	eq("Not used after all: that potion back, its healing gone, the Action free", [str(uopt(ui, "potion").name), hp(kh), net.my_turn().action], ["Potion of Healing", hp1, false])
	eq("the history says it was undone", net.combat_log.back().get("undone", false), true)
	net.house = {"potion": "action"}
	eq("the DM's switch: a potion takes the Action", [uopt(ui, "potion").turn, uopt(ui, "potion").note], ["action", "The DM's rule: drinking takes your action"])
	net.house = {}
	# The Action list has the potion too (the review, 2026-12-08): drunk with the Action, the bonus
	# action stays free; the Action list's "Not used after all" puts it back.
	var pq := func() -> int: return int(kh.items.filter(func(i): return str(i.get("name", "")).begins_with("Potion"))[0].quantity)
	var q0: int = pq.call()
	net.turn = {}
	ui._action_list()
	eq("the Action list has the potion", tap_text(ui._pop, "Potion of Healing ›"), true)
	await process_frame
	eq("its step: Drink", tap_text(ui._pop, "Drink"), true)
	for k in 5:
		await process_frame
	eq("drunk with the Action: one fewer, the Action used, the bonus action free", [pq.call(), net.my_turn().action, net.my_turn().bonus], [q0 - 1, true, false])
	ui._action_list()
	eq("the Action list's Not used after all", tap_text(ui._pop, "Not used after all"), true)
	eq("the potion back, the Action free", [pq.call(), net.my_turn().action], [q0, false])
	kh.items.filter(func(i): return str(i.get("name", "")).begins_with("Potion"))[0].quantity = 2

	# Cure Wounds from the sheet (the user, 2026-12-08: a healing spell asks who it's for): on
	# yourself, 1d8 + CHA (+1d8 a slot level above 1st), healed, a slot spent.
	var sh = kept[0]
	var ci := -1
	for k in kh.spells.size():
		if str(kh.spells[k].name) == "Cure Wounds":
			ci = k
	kh.state["damage"] = 25
	for tr in Play.trackers(kh):
		if str(tr.key) == "pact" or str(tr.key).begins_with("slot:"):
			Play.set_used(kh, str(tr.key), 0)  # the sample's slots are spent
	var hpc := hp(kh)
	var slots0: int = Play.cast_options(kh, ci).reduce(func(a, o): return a + int(o.left), 0)
	sh.rail_cast(ci)  # waits at "Who is it for?"
	await process_frame
	var pick: Array = root.get_children().filter(func(n): return n.get_script() == load("res://ui/heal_pick.gd"))
	eq("Cure Wounds asks who it's for: you, then someone else", pick.map(func(p): return p._targets.map(func(x): return str(x.kind))), [["me", "other"]])
	if pick.size():
		pick[0]._tap(pick[0]._targets[0])
	for k in 10:
		await process_frame
	var lvl: int = Play.quick_level(kh, ci)
	eq("healed %dd8+3: between %d and %d" % [maxi(1, lvl), maxi(1, lvl) + 3, maxi(1, lvl) * 8 + 3], [hp(kh) - hpc >= maxi(1, lvl) + 3, hp(kh) - hpc <= maxi(1, lvl) * 8 + 3], [true, true])
	eq("a slot spent", Play.cast_options(kh, ci).reduce(func(a, o): return a + int(o.left), 0), slots0 - 1)

	# For another player: their distance on the map, greyed past the reach; away: nothing sent.
	net.role = "guest"
	net._guest_players = [{"name": "Tamsin Vale", "id": net.device_id()}, {"name": "Wren", "id": "y"}, {"name": "Snag", "id": "z", "away": true}, {"name": "The DM", "id": "q", "dm": true}]
	net._dm = "q"
	net.shared_file = "t.jpg"
	kh["maps"] = [{"map": "user://t.jpg", "table": true, "grid": {"feet": 5, "across": 20, "down": 20}, "tokens": [
		{"id": "a", "name": "Tamsin Vale", "me": true, "c": 2, "r": 2}, {"id": "s", "name": "Wren", "owner": "y", "c": 3, "r": 3},
		{"id": "g", "name": "Snag", "owner": "z", "c": 16, "r": 2}, {"id": "o", "name": "Owl", "c": 2, "r": 3},
		{"id": "gb", "name": "Goblin", "art": "goblin", "c": 12, "r": 2}]}]
	var show := func(l: Array): return l.map(func(x): return "%s %d%s" % [x.name, x.ft, " away" if x.get("away", false) else ""])
	eq("who a heal can go to: you, the players (all), the creatures in reach, nearest first", show.call(HealTo.targets(net, kh, 60)), ["You 0", "Wren 5", "Snag 70 away", "Owl 5", "Goblin 50"])
	eq("a potion (5 ft): the Goblin isn't listed", show.call(HealTo.targets(net, kh, 5)), ["You 0", "Wren 5", "Snag 70 away", "Owl 5"])
	# One that's dead: still there with its skull (an NPC may be brought back up), not once its token is off the map.
	var dead: Dictionary = net.table_tokens().filter(func(x): return str(x.get("name", "")) == "Goblin")[0]
	var dead_was := dead.duplicate()
	dead.merge({"hp": 0, "hp_max": 7, "art": "goblin"}, true)
	var lying: Array = show.call(HealTo.targets(net, kh, 60))
	var offered := ["off", "gone", "bag", "open", "shared"].filter(func(b):
		dead["body"] = b
		return "Goblin 50" in show.call(HealTo.targets(net, kh, 60)))
	eq("a dead one: offered while its body lies there, not once it's off the map or a loot bag", ["Goblin 50" in lying, offered], [true, []])
	dead.clear()
	dead.merge(dead_was)
	eq("Bardic Inspiration: the players only", show.call(HealTo.targets(net, kh, 60, true)), ["Wren 5", "Snag 70 away"])
	var logs: int = net.combat_log.size()
	ui._bsel = {"n": 1, "to": "player:z"}
	await ui._bonus_go(opt(kh, "pool"))
	eq("Snag is away: a line in the history, told out loud", [net.combat_log.size() - logs, net.combat_log.back().get("told"), net.combat_log.back().get("to")], [1, true, "Snag"])
	eq("the die is spent and the turn marked", [Bonus.left_of(kh, str(hl.uses.key)), ui.bonus_by(net.my_turn())], [int(hl.uses.left) - 1, "Healing Light to Snag"])
	net.turn = {}
	ui._bsel = {"n": 1, "to": "token:o"}
	await ui._bonus_go(opt(kh, "pool"))
	eq("the Owl (a familiar): the heal goes to the DM's device, the history says for whom", [str(net.combat_log.back().get("tok")), str(net.combat_log.back().get("to")), last_sent(net).contains("\"heal_tok\"") and last_sent(net).contains("\"to\":\"q\"")], ["o", "Owl", true])
	# The DM's device away (the user, 2026-12-08): nothing sent; the history says "not delivered".
	net._guest_players[3]["away"] = true
	net.turn = {}
	ui._bsel = {"n": 1, "to": "token:o"}
	await ui._bonus_go(opt(kh, "pool"))
	var le: Dictionary = net.combat_log.back()
	eq("the DM is away: not delivered, told, nothing sent (only the history line)", [le.get("dm_away"), le.get("told"), last_sent(net).contains("\"heal_tok\"")], [true, true, false])
	# Back at the table, the DM's "Heal it" puts it on the Owl's token.
	net._dm = net.device_id()
	var owl: Dictionary = net.table_token("o")
	owl["hp"] = 1
	owl["hp_max"] = 9
	net.late_heal(str(le.id))
	le = net.log_entry(str(le.id))
	eq("the DM's Heal it: the Owl healed, the line says so", [int(net.table_token("o").get("hp", 0)) == 1 + int(le.get("got", -1)), int(le.get("got", 0)) > 0, le.get("dm_away"), le.get("late")], [true, true, false, true])
	net.role = ""
	kh.erase("maps")

	# A fighter: Second Wind heals and spends its use; a second tap with none left does nothing.
	var fi: Dictionary = kh.duplicate(true)
	fi.classes = [{"name": "Fighter", "level": 5, "hitDie": 10, "subclass": null}]
	fi.features = [{"name": "Second Wind", "description": "bonus action"}]
	fi.resources = [{"name": "Second Wind", "max": 1, "used": 0, "reset": "short"}]
	fi.state["damage"] = 15
	s = await setup(fi)
	net = s[0]
	ui = s[1]
	await ui._bonus_do(opt(fi, "heal"), "Use")
	eq("Second Wind: the use spent, healed 6..15", [Bonus.left_of(fi, "res:0"), int(fi.state.damage) <= 9], [0, true])
	eq("marked", ui.bonus_by(net.my_turn()), "Second Wind")
	var dmg := int(fi.state.damage)
	await ui._bonus_do(opt(fi, "heal"), "Use")
	eq("again, none left: nothing more", [Bonus.left_of(fi, "res:0"), int(fi.state.damage)], [0, dmg])

	# A barbarian: Rage on, a use spent; undo: off, the use back.
	var ba: Dictionary = kh.duplicate(true)
	ba.classes = [{"name": "Barbarian", "level": 5, "hitDie": 12, "subclass": null}]
	ba.features = [{"name": "Rage", "description": "bonus action"}]
	ba.resources = [{"name": "Rage", "max": 3, "used": 0, "reset": "long"}]
	s = await setup(ba)
	net = s[0]
	ui = s[1]
	await ui._bonus_do(opt(ba, "rage"), "Use")
	eq("Rage on, a use spent, marked", [Effects.is_on(ba, "Rage"), Bonus.left_of(ba, "res:0"), ui.bonus_by(net.my_turn())], [true, 2, "Rage"])
	ui._bonus_undo()
	eq("Not used after all: Rage off, the use back", [Effects.is_on(ba, "Rage"), Bonus.left_of(ba, "res:0")], [false, 3])
	await ui._bonus_do(opt(ba, "rage"), "Use")
	net.turn_use("bonus", "Bonus: Off-hand attack")  # another bonus action after it (the DM's call)
	ui._bonus_undo()
	eq("then another: Not used after all doesn't take back the Rage (Antigravity's review)", [Effects.is_on(ba, "Rage"), Bonus.left_of(ba, "res:0")], [true, 2])

	# A rogue: Cunning Action's Dash doubles the move; undo takes it back.
	var ro: Dictionary = kh.duplicate(true)
	ro.features = [{"name": "Cunning Action", "description": "x"}]
	ro.resources = []
	s = await setup(ro)
	net = s[0]
	ui = s[1]
	await ui._bonus_do(opt(ro, "move"), "Dash")
	eq("Cunning Action Dash: one more move, marked", [net.my_turn().dash, ui.bonus_by(net.my_turn())], [1, "Cunning Action: Dash"])
	ui._bonus_undo()
	eq("Not used after all: the Dash back", net.my_turn().dash, 0)

	# A 2024 orc's Adrenaline Rush (SRD 5.2): Dash, and temporary hit points equal to the proficiency bonus.
	var orc: Dictionary = kh.duplicate(true)
	orc.features = [{"name": "Adrenaline Rush", "description": "You can take the Dash action as a Bonus Action."}]
	orc.resources = [{"name": "Adrenaline Rush", "max": 3, "used": 0, "reset": "short", "activation": "1 bonus action"}]
	orc.state["tempHp"] = 0
	var pb: int = load("res://core/engine.gd").compute(orc).profBonus
	s = await setup(orc)
	net = s[0]
	ui = s[1]
	await ui._bonus_do(opt(orc, "move"), "Dash")
	eq("Adrenaline Rush: Dash, its temporary HP, one use", [net.my_turn().dash, int(orc.state.tempHp), Bonus.left_of(orc, "res:0")], [1, pb, 2])
	ui._bonus_undo()
	eq("Not used after all: all three back", [net.my_turn().dash, int(orc.state.tempHp), Bonus.left_of(orc, "res:0")], [0, 0, 3])

	# A 2024 goliath's Large Form, from the row: on, one use, and back.
	var gol: Dictionary = kh.duplicate(true)
	gol.features = [{"name": "Large Form", "description": "x"}]
	gol.resources = [{"name": "Large Form", "max": 1, "used": 0, "reset": "long", "activation": "1 bonus action"}]
	s = await setup(gol)
	net = s[0]
	ui = s[1]
	await ui._bonus_do(opt(gol, "form"), "Start")
	eq("Large Form: on, its use spent, the bonus action marked", [Effects.is_on(gol, "Large Form"), Bonus.left_of(gol, "res:0"), net.my_turn().bonus], [true, 0, true])
	ui._bonus_undo()
	eq("Not used after all: off, its use back", [Effects.is_on(gol, "Large Form"), Bonus.left_of(gol, "res:0")], [false, 1])

	# The off-hand attack (2026-12-11): Attack first, then pick the other light weapon; its roll is the
	# bonus action, not one more attack of the Action.
	var tw: Dictionary = kh.duplicate(true)
	tw.items = [{"name": "Shortsword", "equipped": true, "quantity": 1, "weapon": {"damage": "1d6", "damageType": "Piercing", "properties": ["Finesse", "Light"], "attack": "melee", "category": "martial"}},
		{"name": "Scimitar", "equipped": true, "quantity": 1, "weapon": {"damage": "1d6", "damageType": "Slashing", "properties": ["Finesse", "Light"], "attack": "melee", "category": "martial"}}]
	s = await setup(tw)
	net = s[0]
	ui = s[1]
	eq("off-hand before the Attack action: a reminder", uopt(ui, "offhand").note, "Attack first: it comes after your Attack action")
	# Only a cantrip rolled (ui/sheet.gd _turn_used keeps it): not the Attack action (2026-12-15).
	net.cantrip_used({"name": "Fire Bolt", "kind": "spell"}, 1)
	eq("after a cantrip: the reminder says a weapon first", uopt(ui, "offhand").note, "Attack with a weapon first: a cantrip isn't the Attack action")
	net.my_turn().merge({"attacks": 0, "cantrip": "", "cantrip_rolls": 0, "cantrip_casts": 0, "cantrip_took": 0}, true)
	net.turn_use("attack")
	eq("after it: none", uopt(ui, "offhand").note, "")
	ui._bonus_do(uopt(ui, "offhand"), "Attack ›")
	eq("its button lists the light weapons", [_label(ui, "Off-hand attack") != null, tap_text(ui, "Scimitar · %s · 1d6" % ("+%d" % Rules.compute(tw).attacks[1].toHit))], [true, true])
	for k in 5:
		await process_frame
	eq("rolled as the bonus action, not a second attack", [net.my_turn().bonus, ui.bonus_by(net.my_turn()), net.my_turn().attacks], [true, "Off-hand attack", 1])

	# The Attack action's swing with a weapon that isn't light: no off-hand attack after it (Duet's SRD
	# night list, 2026-12-21, #1; SRD 5.1 Two-Weapon Fighting, SRD 5.2's Light property). Both years.
	for ed in ["2014", "2024"]:
		ui._close_pop()
		await process_frame
		var ls: Dictionary = tw.duplicate(true)
		Edition.set_own(ls, ed)
		ls.items.append({"name": "Longsword", "equipped": true, "quantity": 1, "weapon": {"damage": "1d8", "damageType": "Slashing", "properties": ["Versatile"], "versatile": "1d10", "attack": "melee", "category": "martial"}})
		s = await setup(ls)
		net = s[0]
		ui = s[1]
		var atks: Array = Rules.compute(ls).attacks
		var long_a: Dictionary = atks.filter(func(a): return str(a.name) == "Longsword")[0]
		var short_a: Dictionary = atks.filter(func(a): return str(a.name) == "Shortsword")[0]
		var not_light := ("Attack with a Light weapon first" if ed == "2024" else "Attack with a light melee weapon first") + ": this turn's swings weren't with one"
		kept[0]._turn_used("attack", long_a)  # the sheet's roll of the Longsword (ui/sheet.gd rail_attack)
		eq(ed + " a Longsword swing: the off-hand attack says a light weapon first", uopt(ui, "offhand").note, not_light)
		kept[0]._turn_used("attack", short_a)  # Extra Attack's second swing, with the Shortsword
		eq(ed + " …then a Shortsword swing: it's open", uopt(ui, "offhand").note, "")
		net.turn = {}
		net.my_turn()
		net.swung({"name": "Shove"})
		net.turn_use("attack", "Shove")
		eq(ed + " a Shove: not a light weapon either", uopt(ui, "offhand").note, not_light)
		net.turn_use("attack")  # a swing only marked (rolled at the table): the app didn't see it
		eq(ed + " …and a swing only marked: no word (the app can't tell)", uopt(ui, "offhand").note, "")
	# 2024: any Light weapon starts it (a Hand Crossbow); 2014: a light melee one. A thrown Dagger both.
	var hc: Dictionary = tw.duplicate(true)
	hc.items = [{"name": "Hand Crossbow", "equipped": true, "quantity": 1, "weapon": {"damage": "1d6", "damageType": "Piercing", "properties": ["Ammunition", "Light", "Loading"], "attack": "ranged", "range": 30, "longRange": 120, "category": "martial"}},
		{"name": "Dagger", "equipped": true, "quantity": 1, "weapon": {"damage": "1d4", "damageType": "Piercing", "properties": ["Finesse", "Light", "Thrown"], "range": 20, "longRange": 60, "attack": "melee", "category": "simple"}}]
	var TN = load("res://core/table_net.gd")
	var hca: Array = Rules.compute(hc).attacks
	var by := func(n): return hca.filter(func(a): return str(a.name) == n)[0]
	eq("Light weapons: a Hand Crossbow 2024 yes, 2014 no; a Dagger both", [TN.light_weapon(by.call("Hand Crossbow"), "2024"), TN.light_weapon(by.call("Hand Crossbow"), "2014"), TN.light_weapon(by.call("Dagger"), "2024"), TN.light_weapon(by.call("Dagger"), "2014")], [true, false, true, true])
	s = await setup(tw)
	net = s[0]
	ui = s[1]

	# The map's hold menu, your turn: "Attack it ›" opens Attack with… (ui/map_menu.gd; 2026-12-11).
	ui._close_pop()
	ui.attack_now()
	eq("Attack it: the Attack list opens", _label(ui, "Attack with…") != null, true)
	ui._close_pop()
	await process_frame
	Fight.next(net.fight)
	ui.attack_now()
	eq("not your turn: it doesn't", _label(ui, "Attack with…") != null, false)

	# Action Surge, one swing, then a cantrip: the list says first that it ends this Attack action
	# (the downside of 2026-12-15: the swing left went without a word).
	var sg: Dictionary = tw.duplicate(true)
	sg.features = (sg.get("features", []) as Array) + [{"name": "Extra Attack"}, {"name": "Action Surge"}]
	s = await setup(sg)
	net = s[0]
	ui = s[1]
	kept[0].s.attacks.append({"name": "Fire Bolt", "kind": "spell", "toHit": 5})
	net.turn_use("surge", "Action Surge")
	net.turn_use("attack")
	ui._attack_list()
	var lost_line := "A spell now uses your second action, and the swing left in this one is lost."
	eq("Surge, one swing: Fire Bolt offered, and the swing it costs said", [_label(ui, "Fire Bolt · +5") != null, _label(ui, lost_line) != null], [true, true])
	ui._close_pop()
	await process_frame
	net.turn_use("attack")
	ui._attack_list()
	eq("…after the Attack action's two swings: nothing lost, nothing said", [_label(ui, "Fire Bolt · +5") != null, _label(ui, lost_line) != null], [true, false])
	ui._close_pop()
	await process_frame
	# The DM counts ammunition (the table's rule, core/ammo.gd): a bow's chip says how many are left.
	net.house = {"ammo": "on"}
	kept[0].s.attacks.append({"name": "Shortbow", "kind": "weapon", "toHit": 6, "notes": "Simple, Ammunition, Two-Handed, Range (80/320)"})
	(kept[0].ch.items as Array).append({"id": "ar1", "name": "Arrows", "quantity": 12, "weight": 0.05})
	Fight.next(net.fight)
	Fight.next(net.fight)
	net.turn = {}
	ui._attack_list()
	eq("ammunition counted: \"Shortbow · +6 · 12 arrows\" in Attack with…", _label(ui, "Shortbow · +6 · 12 arrows") != null, true)
	ui._close_pop()
	net.house = {}
	await process_frame

	# Use an object ›: the pack's gear (core/gear_use.gd; 2026-12-11, the user's pick A).
	var GearUse = load("res://core/gear_use.gd")
	var gu: Dictionary = kh.duplicate(true)
	gu.items = [{"id": "c1", "name": "Caltrops (bag of 20)", "quantity": 1}, {"id": "a1", "name": "Acid (vial)", "quantity": 2},
		{"id": "x1", "name": "Antitoxin (vial)", "quantity": 1}, {"id": "o1", "name": "Oil of Slipperiness", "quantity": 1}, {"id": "r1", "name": "Rope, hempen (50 feet)", "quantity": 1}]
	var gopts: Array = GearUse.options(gu)
	eq("the gear that does something: caltrops, acid, antitoxin (not a magic oil, not rope)", gopts.map(func(x): return str(x.gear.name)), ["Caltrops", "Acid", "Antitoxin"])
	var c24: Dictionary = Rules.compute(gu)
	gu.meta["rules"] = "2024"
	eq("2024 acid: a DEX save against 8 + DEX + proficiency", GearUse.options(gu)[1].text.contains("DC %d" % (8 + int(c24.abilities.dex.mod) + int(c24.profBonus))), true)
	gu.meta["rules"] = "2014"
	s = await setup(gu)
	net = s[0]
	ui = s[1]
	ui._gear_list()
	eq("Use an object: a row each, with its button", [_label(ui, "Use an object") != null, ui.find_child("Gear_Caltrops", true, false) != null], [true, true])
	await ui._gear_do(GearUse.options(gu)[0])
	eq("caltrops scattered: the action, none used up, the DM told", [net.my_turn().action, int(gu.items[0].quantity), net.combat_log.filter(func(x): return x.k == "gear").size()], [true, 1, 1])
	await ui._gear_do(GearUse.options(gu)[2])
	eq("antitoxin drunk: one less", int(gu.items[2].quantity), 0)
	ui._bonus_undo("act_undo")
	eq("Not used after all: back in the pack", int(gu.items[2].quantity), 1)
	# 2014: a net thrown, its to-hit pad closed (real dice): not thrown, no attack used (the sweep,
	# 2026-12-17: the net stayed thrown and the attack counted).
	gu.items.append({"id": "n1", "name": "Net", "quantity": 1})
	var nopt: Array = GearUse.options(gu).filter(func(x): return str(x.gear.name) == "Net")
	var RP = load("res://ui/roll_pad.gd")
	RP.set_real_dice(true)
	net.turn = {}  # (the action is caltrops' by now, and 2014's Net takes the whole action)
	var att0 := int(net.my_turn().get("attacks", 0))
	var pend := [true]
	var go := func():
		await ui._gear_do(nopt[0])
		pend[0] = false
	go.call()
	for k in 4:
		await process_frame
	for pd in root.get_children():
		if pd.get_script() == RP:
			pd._finish({"cancel": true})
	for k in 4:
		await process_frame
	eq("a net's to-hit pad closed: still in the pack, no attack used", [nopt.size(), not pend[0], int(gu.items[-1].quantity), int(net.my_turn().get("attacks", 0)), net.my_turn().action], [1, true, 1, att0, false])
	RP.set_real_dice(false)
	# Grapple and Shove (core/grapple.gd, Antigravity's, merged 2026-12-11): chips in the Action list;
	# each takes one attack, goes in the history, and "Not used after all" marks its line undone.
	Fight.next(net.fight)
	Fight.next(net.fight)
	net.turn = {}
	ui._action_list()
	await process_frame
	eq("the Action list has Grapple › and Shove ›", [_label(ui, "Grapple ›") != null, _label(ui, "Shove ›") != null], [true, true])
	ui._close_pop()
	var a0 := int(net.my_turn().get("attacks", 0))
	await ui._grapple("Grapple")
	var gl: Array = net.combat_log.filter(func(x): return x.get("k") == "grapple")
	eq("2014 grapple: an attack used, the Athletics roll in the history", [int(net.my_turn().attacks) - a0, gl.size(), int(gl.back().get("roll", 0)) > 0 if gl.size() else false], [1, 1, true])
	gu.meta["rules"] = "2024"
	await ui._grapple_go("Shove", "prone", {"name": "Goblin", "id": "b"}, 1)
	gl = net.combat_log.filter(func(x): return x.get("k") == "grapple")
	eq("2024 shove: another attack, the save DC in the history", [int(net.my_turn().attacks) - a0, int(gl.back().get("dc", 0)) == 8 + int(c24.abilities.str.mod) + int(c24.profBonus), str(gl.back().how)], [2, true, "prone"])
	ui._grapple_undo(net.my_turn())
	eq("Not used after all: both lines undone", net.combat_log.filter(func(x): return x.get("k") == "grapple" and x.get("undone", false)).size(), 2)
	gu.meta["rules"] = "2014"
	print("%d failed" % fails)
	quit(1 if fails else 0)
