# inApp tags (data/srd_spells.json) and the weapon-hit riders they drive (ui/sheet.gd _rider_roll):
# Hunter's Mark adds its 1d6 only on the creature you marked (then it goes to the DM with the
# damage), says so on another, says to move the mark when the marked one is down, and with no table
# shows it "if it's your marked target"; a lasting Divine Favor (2024) counts on every hit in the fight
# it was cast in, not in the next one; cantrips get nothing; a typed-in spell can be a rider, and
# spreads to the device's file (CC_MY_SPELLS) from a character that came with it.
#   CC_MY_SPELLS=/tmp/x.json godot --headless --path app -s res://tests/rider_check.gd
extends SceneTree

const SrdSpells := preload("res://core/srd_spells.gd")
const Sheet := preload("res://ui/sheet.gd")
const Play := preload("res://core/play.gd")
const ItemRules := preload("res://core/item_rules.gd")

var fails := 0

func eq(what: String, cond: bool, got = "") -> void:
	if cond:
		print("ok   ", what)
	else:
		fails += 1
		print("FAIL ", what, "  ", got)

func _texts(n: Node) -> Array:
	var out := []
	if n is Label:
		out.append(n.text)
	for c in n.get_children():
		out.append_array(_texts(c))
	return out

func _initialize() -> void:
	load("res://tests/roll_tap.gd").on(self)  # the roll box's Roll, pressed
	_run.call_deferred()

func _run() -> void:
	eq("Hunter's Mark (2014): rider, mark", "rider" in SrdSpells.find("Hunter's Mark", "2014").inApp and "mark" in SrdSpells.find("Hunter's Mark", "2014").inApp)
	eq("Hex (2024): rider, mark", "mark" in SrdSpells.find("Hex", "2024").inApp)
	eq("Divine Favor (2024): rider, lasts (no concentration)", "lasts" in SrdSpells.find("Divine Favor", "2024").inApp)
	eq("Divine Favor (2014): rider, by concentration", "rider" in SrdSpells.find("Divine Favor", "2014").inApp and not ("lasts" in SrdSpells.find("Divine Favor", "2014").inApp))
	eq("Enlarge/Reduce: no rider (the target's weapons, not yours)", SrdSpells.find("Enlarge/Reduce", "2014").rider == null)
	eq("Chromatic Orb (2024): choose", "choose" in SrdSpells.find("Chromatic Orb", "2024").inApp)
	# A 2014 ranger with a longbow at a table, concentrating on Hunter's Mark (from D&D Beyond: no tags of its own).
	var ch: Dictionary = JSON.parse_string(JSON.stringify(load("res://tests/test_char.gd").load_char()))
	ch.spells.append({"name": "Hunter's Mark", "level": 1, "description": "<p>D&D Beyond's.</p>", "concentration": true})
	Play.concentrate(ch, "Hunter's Mark")
	var net = load("res://core/table_net.gd").get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.role = "guest"
	net.ch = ch
	net.shared_file = "t.jpg"
	ch["maps"] = [{"map": "user://t.jpg", "table": true, "tokens": [{"id": "me1", "name": "Tamsin", "me": true, "c": 1, "r": 1, "target": "g1"},
		{"id": "g1", "name": "Goblin", "art": "goblin", "c": 2, "r": 1, "hp": 7}, {"id": "g2", "name": "Goblin 2", "art": "goblin", "c": 3, "r": 1, "hp": 7}]}]
	var sh = Sheet.new().setup(ch)
	root.add_child(sh)
	for k in 3:
		await process_frame
	var bow := {"name": "Sling", "kind": "weapon"}
	SrdSpells.set_mark(ch, "Hunter's Mark", "g1", "Goblin")
	var r: Dictionary = await sh._rider_roll(bow, false)
	eq("aiming at the marked Goblin: 1d6 rolled and sent to the DM", r.lines.size() == 1 and str(r.lines[0][0]).begins_with("Hunter's Mark: 1d6") and int(r.add) >= 1 and int(r.more) == 0, r)
	r = await sh._rider_roll(bow, true)
	eq("a critical hit rolls it twice (2d6)", str(r.lines[0][0]).begins_with("Hunter's Mark: 2d6"), r.lines)
	ch.maps[0].tokens[0].target = "g2"
	r = await sh._rider_roll(bow, false)
	eq("aiming at Goblin 2: not your marked target, nothing added", r.lines.size() == 1 and str(r.lines[0][0]).begins_with("Not your marked target (Goblin)") and int(r.add) == 0, r)
	ch.maps[0].tokens[1].hp = 0
	# End it (it said Drop: the UI audit's names, 2026-12-20) ends it and draws again what shows the
	# line (the Status card stayed stale on the tablet).
	var redrawn := {"n": 0}
	var row: Control = sh.conc_line_ui(13, func(): redrawn.n += 1)
	root.add_child(row)
	for c in row.find_children("*", "PanelContainer", true, false):
		if _texts(c).has("End it"):
			var ev := InputEventMouseButton.new()
			ev.button_index = MOUSE_BUTTON_LEFT
			ev.pressed = true
			c.gui_input.emit(ev)
			ev = ev.duplicate()
			ev.pressed = false
			c.gui_input.emit(ev)
	eq("End it: concentration over, the card drawn again", Play.concentration(ch) == "" and redrawn.n == 1, [Play.concentration(ch), redrawn.n])
	row.queue_free()
	Play.concentrate(ch, "Hunter's Mark")
	r = await sh._rider_roll(bow, false)
	eq("the marked Goblin is down: move your mark", str(r.lines[0][0]).contains("is down: move your Hunter's Mark"), r.lines)
	eq("a cantrip gets nothing", (await sh._rider_roll({"name": "Eldritch Blast", "kind": "spell"}, false)).lines.is_empty())
	var cl := SrdSpells.conc_line(ch, net)
	eq("the concentration line: Hunter's Mark, Goblin down, a mark spell", cl.spell == "Hunter's Mark" and cl.on == "Goblin" and cl.down and cl.mark, cl)
	var ui: Control = sh.conc_line_ui()
	eq("its row has Move the mark and End it", ui != null and _texts(ui).has("Move the mark") and _texts(ui).has("End it") and _texts(ui).any(func(x): return x.contains("Goblin is down")), _texts(ui) if ui != null else null)
	# Two buttons go under the words, not beside them (a downside of the UI audit, 2026-12-20: End it
	# is wider than Drop, and the words were a narrow column on a phone).
	var cb: Control = ui.find_child("ConcButtons", true, false) if ui != null else null
	eq("…the two buttons on a row under the words", cb != null and _texts(cb).has("Move the mark") and _texts(cb).has("End it") and not _texts(cb).any(func(x): return x.contains("Goblin is down")), _texts(cb) if cb != null else null)
	ch.maps[0].tokens[1].hp = 7
	eq("Goblin up again: \"on Goblin\", no Move", _texts(sh.conc_line_ui()).any(func(x): return x.contains("on Goblin")) and not _texts(sh.conc_line_ui()).has("Move the mark"))
	ch.maps[0].tokens[1].hp = 0
	net.role = ""
	r = await sh._rider_roll(bow, false)
	eq("no table: rolled, \"if it's your marked target\"", r.lines.size() == 1 and int(r.add) == 0 and int(r.more) >= 1 and sh._rider_lines(r, 5).size() == 2, r)
	Play.end_concentration(ch)
	eq("concentration over: no rider", (await sh._rider_roll(bow, false)).lines.is_empty())
	# A magic weapon's own (core/item_rules.gd RIDERS): Holy Avenger on an undead goes to the DM; on a
	# goblin, nothing; with nobody aimed at, rolled "if it's a fiend or an undead" and not sent.
	net.role = "guest"
	ch.maps[0].tokens.append({"id": "z1", "name": "Zombie", "art": "zombie", "c": 4, "r": 1, "hp": 22})
	ch.maps[0].tokens[0].target = "z1"
	var ha := {"name": "Holy Avenger (Longsword)", "kind": "weapon", "damage": "1d8+6 Slashing", "riders": ItemRules.riders({"name": "Holy Avenger (Longsword)"}, "2014")}
	r = await sh._rider_roll(ha, false)
	eq("Holy Avenger at a zombie: 2d10 radiant sent to the DM", r.lines.size() == 1 and str(r.lines[0][0]).begins_with("Holy Avenger: 2d10")
		and str(r.lines[0][0]).ends_with("radiant") and int(r.add) >= 2, r)
	ch.maps[0].tokens[0].target = "g1"
	r = await sh._rider_roll(ha, false)
	eq("at a goblin: nothing", r.lines.is_empty() and int(r.add) == 0, r)
	ch.maps[0].tokens[0].target = ""
	r = await sh._rider_roll(ha, true)
	eq("nobody aimed at, a critical: 4d10 \"if it's a fiend or an undead\", not sent", r.lines.size() == 1 and str(r.lines[0][0]).begins_with("Holy Avenger: 4d10")
		and str(r.lines[0][0]).ends_with("if it's a fiend or an undead") and int(r.add) == 0 and int(r.maybe) >= 4 and sh._rider_right(r).is_empty(), r)
	# Life Stealing (2014) on a natural 20 at the goblin: 3d6 necrotic (not doubled) and as many temporary HP.
	ch.maps[0].tokens[0].target = "g1"
	Play.set_temp(ch, 0)
	var ls := {"name": "Sword of Life Stealing (Longsword)", "kind": "weapon", "damage": "1d8+3 Slashing", "riders": ItemRules.riders({"name": "Sword of Life Stealing (Longsword)"}, "2014")}
	r = await sh._rider_roll(ls, true)
	eq("Life Stealing on a 20: 3d6 necrotic and as many temporary HP", r.lines.size() == 2 and str(r.lines[0][0]).begins_with("Life Stealing: 3d6")
		and int(ch.state.tempHp) == int(r.add) and int(r.add) >= 3, [r, ch.state.get("tempHp")])
	eq("Life Stealing: not on a normal hit", (await sh._rider_roll(ls, false)).lines.is_empty())
	var vi := {"name": "Vicious Weapon (Rapier)", "kind": "weapon", "damage": "1d8+3 Piercing", "riders": ItemRules.riders({"name": "Vicious Weapon (Rapier)"}, "2014")}
	r = await sh._rider_roll(vi, true)
	eq("Vicious on a 20: 2d6 of the weapon's type (piercing)", r.lines.size() == 1 and str(r.lines[0][0]).begins_with("Vicious: 2d6") and str(r.lines[0][0]).ends_with("piercing"), r.lines)
	var md := {"name": "Mace of Disruption", "kind": "weapon", "damage": "1d6 Bludgeoning", "riders": ItemRules.riders({"name": "Mace of Disruption"}, "2024")}
	ch.maps[0].tokens[0].target = "z1"
	r = await sh._rider_roll(md, false)
	eq("Mace of Disruption at a zombie: 2d6 radiant and the DM's note (the save)", r.lines.size() == 2 and str(r.lines[1][0]).contains("DC 15 Wisdom"), r.lines)
	ch.maps[0].tokens.pop_back()
	# Ranged attacks on your turn (ui/sheet.gd _target_fx): a living enemy beside you, past the normal
	# range (both years); a Heavy weapon's own disadvantage (core/engine.gd disFrom).
	net.fight = {"on": true, "id": "f9", "round": 1, "cur": "me1", "list": [{"id": "me1", "name": "Tamsin", "dev": net.device_id(), "conds": []},
		{"id": "g1", "name": "Goblin", "conds": []}, {"id": "g2", "name": "Goblin 2", "conds": []}]}
	ch.maps[0].tokens[1].hp = 7
	ch.maps[0].tokens[0].target = "g2"
	var bowa := {"name": "Shortbow", "kind": "weapon", "ranged": true, "notes": "Simple, Ammunition, Two-Handed, Range (80/320)"}
	var fx: Dictionary = sh._target_fx(bowa)
	eq("a bow with Goblin beside you: disadvantage", fx.get("dis", []).any(func(x): return str(x).begins_with("Goblin is within 5 ft")), fx)
	eq("a sword (melee): none", sh._target_fx({"name": "Longsword", "kind": "weapon", "notes": "Martial, Versatile (1d10)"}).is_empty())
	ch.maps[0].tokens[1].hp = 0
	eq("Goblin down: none", sh._target_fx(bowa).is_empty(), sh._target_fx(bowa))
	ch.maps[0].tokens[2].c = 20
	fx = sh._target_fx(bowa)
	eq("95 ft with a shortbow (80/320): long range", fx.get("dis", []).any(func(x): return str(x).contains("past your normal range (80 ft)")), fx)
	var dag := {"name": "Dagger", "kind": "weapon", "notes": "Simple, Finesse, Light, Thrown, Range (20/60)"}
	ch.maps[0].tokens[2].c = 7
	eq("a dagger thrown 30 ft (20/60): long range", sh._target_fx(dag).get("dis", []).size() == 1, sh._target_fx(dag))
	eq("…thrown, so no Divine Smite on it (ui/sheet.gd _thrown_far)", sh._thrown_far(dag) and not sh._thrown_far({"name": "Longsword", "kind": "weapon", "notes": "Martial"}))
	ch.maps[0].tokens[2].c = int(ch.maps[0].tokens[0].c) + 1
	ch.maps[0].tokens[2].r = int(ch.maps[0].tokens[0].r)
	eq("a dagger beside it: melee, Divine Smite asked", not sh._thrown_far(dag))
	ch.maps[0].tokens[2].c = 3
	eq("a Heavy weapon's own disadvantage", sh._target_fx({"name": "Maul", "kind": "weapon", "disFrom": ["a Heavy weapon, Strength under 13"]}).get("dis", []).size() == 1)
	# Paralyzed (a Hold Person, 2026-12-13) and you're beside it: a hit is a critical hit (both years);
	# from 15 ft it isn't.
	var sword := {"name": "Longsword", "kind": "weapon", "notes": "Martial, Versatile (1d10)"}
	net.fight.list[2]["conds"] = [{"n": "Paralyzed", "left": -1}]
	ch.maps[0].tokens[2].c = int(ch.maps[0].tokens[0].c) + 1
	ch.maps[0].tokens[2].r = int(ch.maps[0].tokens[0].r)
	var pfx: Dictionary = sh._target_fx(sword)
	eq("Paralyzed beside you: advantage, and a hit is a critical hit", pfx.get("crit", false) == true and (pfx.get("adv", []) as Array).size() > 0, pfx)
	ch.maps[0].tokens[2].c = int(ch.maps[0].tokens[0].c) + 3
	eq("Paralyzed 15 ft off: advantage, no critical", sh._target_fx(sword).get("crit", false) == false, sh._target_fx(sword))
	net.fight.list[2]["conds"] = []
	ch.maps[0].tokens[2].c = 3
	# Damage with no dice (the game, 2026-12-11: Ann saw a 0): a Net says so; flat damage is summed.
	var nd: Array = await sh._damage_roll({"name": "Net", "kind": "weapon", "damage": " "}, false)
	eq("a Net: \"no damage dice on the sheet\", not a 0", nd.size() == 3 and str(nd[0]).begins_with("no damage dice") and int(nd[1]) == 0, nd)
	eq("a Blowgun's 1 + 2: 3 (not 12)", int((await sh._damage_roll({"name": "Blowgun", "kind": "weapon", "damage": "1+2 Piercing"}, false))[1]) == 3)
	eq("an unarmed strike's 4", int((await sh._damage_roll({"name": "Unarmed Strike", "kind": "unarmed", "damage": "4 Bludgeoning"}, false))[1]) == 4)
	# Loading: one shot per action on your turn (two with Action Surge); Crossbow Expert ignores it.
	var xb := {"name": "Light Crossbow", "kind": "weapon", "ranged": true, "notes": "Simple, Ammunition, Loading, Two-Handed, Range (80/320)"}
	eq("Loading: the first shot is free", not sh._loading_block(xb))
	sh._loading_used(xb)
	eq("Loading: a second shot in the same action is stopped", sh._loading_block(xb))
	eq("a weapon without Loading isn't", not sh._loading_block(bowa))
	net.my_turn()["surge"] = true
	eq("Action Surge: a second shot", not sh._loading_block(xb))
	net.my_turn()["surge"] = false
	ch.features.append({"name": "Crossbow Expert", "description": ""})
	eq("Crossbow Expert ignores Loading", not sh._loading_block(xb))
	ch.features.pop_back()
	net.fight = {}
	net.role = ""
	# A lasting Divine Favor (2024) on a 2024 character: on in the fight it was cast in only.
	var c24 := {"meta": {"rules": "2024"}, "spells": [{"name": "Divine Favor", "level": 1, "description": "<p>x</p>"}]}
	SrdSpells.start_lasting(c24, "Divine Favor", "f1")
	eq("Divine Favor rides in its fight", SrdSpells.riders_now(c24, "f1").size() == 1 and SrdSpells.riders_now(c24, "f1")[0].dice == "1d4")
	eq("and not in the next one", SrdSpells.riders_now(c24, "f2").is_empty())
	SrdSpells.end_lasting(c24, "Divine Favor")
	eq("ended: gone", SrdSpells.riders_now(c24, "f1").is_empty())
	SrdSpells.start_lasting(c24, "Divine Favor", "f1", 3, SrdSpells.rounds_of("1 minute"))
	eq("a minute is 10 rounds: on in round 12", SrdSpells.riders_now(c24, "f1", 12).size() == 1)
	eq("and over in round 13", SrdSpells.riders_now(c24, "f1", 13).is_empty())
	SrdSpells.start_lasting(c24, "Divine Favor", "", 0, 10)
	c24.state.lasting["Divine Favor"]["at"] = int(Time.get_unix_time_from_system()) - 61
	eq("out of a fight: over after a minute", SrdSpells.riders_now(c24, "").is_empty())
	c24.state.lasting["Divine Favor"] = "f1"  # as saved by the first build: the fight's id only
	eq("an older save still reads", SrdSpells.riders_now(c24, "f1").size() == 1)
	# A typed-in spell can be a rider (Ensnaring Strike), and spreads to this device's file.
	if OS.get_environment("CC_MY_SPELLS") != "":
		DirAccess.remove_absolute(OS.get_environment("CC_MY_SPELLS"))
		var es := {"name": "Ensnaring Strike", "level": 1, "description": "", "concentration": true}
		SrdSpells.apply_mine(es, {"name": "Ensnaring Strike", "dice": "1d6", "type": "piercing", "rider": true, "mark": false, "note": "Vines."})
		eq("typed in as a rider: no roll of its own, concentration", es.get("damage") == null and es.rider.dice == "1d6" and "rider" in es.inApp and not ("lasts" in es.inApp), es)
		var other := {"meta": {"rules": "2014"}, "spells": [es.duplicate(true)]}
		SrdSpells.fill(other)
		eq("a character that came with it puts it in this device's file", SrdSpells.mine().has("ensnaring strike") and SrdSpells.mine()["ensnaring strike"].rider == true, SrdSpells.mine())
		DirAccess.remove_absolute(OS.get_environment("CC_MY_SPELLS"))
	print("%d failed" % fails)
	quit(1 if fails else 0)
