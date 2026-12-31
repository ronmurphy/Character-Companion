# After the table run of 2026-12-09 (the user):
#   - "if a battle is ended, then conditions should be resolved": Gwark's Hunter's Mark stayed on
#     after the fight, on a dead goblin. What ends with the fight ends (core/play.gd end_of_fight),
#     said on the banner with an Undo; what can last longer stays.
#   - "gwarks misty step as a bonus action didn't do anything": data/in_app.json's teleport. The
#     map lights the squares within 30 ft and the move there spends no feet (the phone's Map
#     screen and the map beside the sheet).
#   godot --headless --path app -s res://tests/fight_end_check.gd -- ../samples/ddb-100000001.json OUTDIR
extends SceneTree

const Play := preload("res://core/play.gd")
const Fight := preload("res://core/fight.gd")
const SrdSpells := preload("res://core/srd_spells.gd")
const InApp := preload("res://core/in_app.gd")
const Themes := preload("res://ui/themes.gd")
const SFX0 := preload("res://ui/fx/spell_fx.gd")
const TargetPick := preload("res://ui/target_pick.gd")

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

func _tap(c: Control) -> void:
	var d := InputEventMouseButton.new()
	d.button_index = MOUSE_BUTTON_LEFT
	d.pressed = true
	c.gui_input.emit(d)
	var u: InputEventMouseButton = d.duplicate()
	u.pressed = false
	c.gui_input.emit(u)

# Taps the tappable thing holding the label with this text (a chip, a button); false when none.
func _tap_text(n: Node, text: String) -> bool:
	for l in n.find_children("*", "Label", true, false):
		if str(l.text) == text:
			var c: Node = l
			while c is Control and (c as Control).gui_input.get_connections().is_empty():
				c = c.get_parent()
			if c is Control:
				_tap(c)
				return true
	return false

func _texts(n: Node) -> Array:
	return n.find_children("*", "Label", true, false).map(func(l): return str(l.text)) if n != null and is_instance_valid(n) else []

func frames(n := 3) -> void:
	for k in n:
		await process_frame

func _initialize() -> void:
	load("res://tests/roll_tap.gd").on(self)  # the roll box's Roll, pressed
	_run.call_deferred()

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var dir: String = args[1] if args.size() > 1 else "/tmp"
	var ch: Dictionary = load("res://tests/test_char.gd").read(args[0])
	var t := Themes.get_theme("obsidian")

	# 1. What ends with the fight, and Undo.
	# A spell of a minute (Bless) ends with it; one of an hour goes on (Duet's SRD gaps, 2026-12-20, #4).
	Play.concentrate(ch, "Bless", "f1", 1)
	Play.set_condition(ch, "Prone", true)
	Play.set_condition(ch, "Poisoned", true)
	ch.state["effects"] = ["Rage"]
	var r: Dictionary = Play.end_of_fight(ch, "f1")
	eq("a spell of a minute cast in the fight, Prone and Rage end with it", r.ended, ["Bless", "Prone", "Rage"])
	eq("its concentration is gone", Play.concentration(ch), "")
	eq("Poisoned can last longer: it stays", Play.conditions(ch), ["Poisoned"])
	Play.undo_end_of_fight(ch, r.undo)
	eq("Undo: all of it back", [Play.concentration(ch), Play.has_condition(ch, "Prone"), ch.state.effects], ["Bless", true, ["Rage"]])
	Play.set_condition(ch, "Prone", false)
	ch.state["effects"] = []
	Play.concentrate(ch, "Hunter's Mark", "f1", 1)
	SrdSpells.set_mark(ch, "Hunter's Mark", "g3", "Goblin 3")
	eq("#4: Hunter's Mark (an hour) cast in the fight, its goblin up: it goes on, the mark too", [Play.end_of_fight(ch, "f1").ended, Play.concentration(ch), str(SrdSpells.mark_of(ch, "Hunter's Mark").get("name", ""))], [[], "Hunter's Mark", "Goblin 3"])
	var rm: Dictionary = Play.end_of_fight(ch, "f1", true)
	eq("#4: …its goblin down: only the mark comes off; the concentration goes on (Mark someone moves it)", [rm.ended, Play.concentration(ch), SrdSpells.mark_of(ch, "Hunter's Mark").is_empty()], [["Hunter's Mark on Goblin 3"], "Hunter's Mark", true])
	Play.undo_end_of_fight(ch, rm.undo)
	eq("#4: …Undo: the mark back", str(SrdSpells.mark_of(ch, "Hunter's Mark").get("name", "")), "Goblin 3")
	Play.end_concentration(ch)
	ch.state.erase("mark")
	Play.set_condition(ch, "Prone", false)
	Play.set_condition(ch, "Poisoned", false)
	ch.state["effects"] = []
	Play.concentrate(ch, "Pass without Trace", "")
	eq("a spell cast before the fight goes on", [Play.end_of_fight(ch, "f1").ended, Play.concentration(ch)], [[], "Pass without Trace"])
	Play.concentrate(ch, "Hunter's Mark", "")
	SrdSpells.set_mark(ch, "Hunter's Mark", "g3", "Goblin 3")
	eq("a mark cast before the fight, its creature down: the mark comes off, the concentration goes on", [Play.end_of_fight(ch, "f1", true).ended, Play.concentration(ch)], [["Hunter's Mark on Goblin 3"], "Hunter's Mark"])
	Play.end_concentration(ch)
	Play.concentrate(ch, "Divine Favor", "")
	SrdSpells.set_mark(ch, "Divine Favor", "g3", "Goblin 3")
	eq("…a minute's mark-like spell from before, its creature down: it ends", Play.end_of_fight(ch, "f1", true).ended, ["Divine Favor"])
	ch.state.erase("mark")
	SrdSpells.start_summon(ch, "Spiritual Weapon", "w9", 2, false, "f1")
	SrdSpells.start_summon(ch, "Arcane Sword", "w8", 7, false, "")
	var rs: Dictionary = Play.end_of_fight(ch, "f1")
	eq("a Spiritual Weapon cast in the fight ends with it; one from before stays", [rs.ended, SrdSpells.summons_on(ch).map(func(x): return x.name)], [["Spiritual Weapon"], ["Arcane Sword"]])
	Play.undo_end_of_fight(ch, rs.undo)
	eq("Undo: back", SrdSpells.summons_on(ch).map(func(x): return x.id), ["w8", "w9"])
	SrdSpells.end_summon(ch, "Spiritual Weapon")
	SrdSpells.end_summon(ch, "Arcane Sword")
	# At 0 HP (unconscious, dying): Prone stays, Frightened ends (the gauntlet, 2026-12-15).
	ch.state["damage"] = int(load("res://core/engine.gd").compute(ch).hitPoints.max)
	Play.set_condition(ch, "Prone", true)
	Play.set_condition(ch, "Frightened", true)
	Play.set_condition(ch, "Incapacitated", true)  # a spell's, not the drop's (Codex, 2026-12-15)
	eq("at 0 HP, Prone stays with the fight's end; Frightened and a spell's Incapacitated end", [Play.end_of_fight(ch, "f1").ended, Play.conditions(ch)], [["Frightened", "Incapacitated"], ["Prone"]])
	Play.set_condition(ch, "Prone", false)
	ch.state["damage"] = 0

	# 2. At the table: a player's device hears the fight is over; the banner says what ended, Undo.
	var img := Image.create(600, 400, false, Image.FORMAT_RGB8)
	img.fill(Color(0.4, 0.35, 0.3))
	var map_path := dir.path_join("endmap.png")
	img.save_png(map_path)
	var net = load("res://core/table_net.gd").get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.map_in = true  # the table's map has come (core/table_net.gd)
	net.role = "guest"
	net.ch = ch
	net.shared_file = map_path.get_file()
	ch["maps"] = [{"map": map_path, "table": true, "grid": {"x": 0.0, "y": 0.0, "w": 1.0 / 30, "h": 0.05, "across": 30, "down": 20},
		"tokens": [{"id": "me", "name": "Gwark da Nasty", "me": true, "c": 12, "r": 12, "color": "#4f8fd9"},
		{"id": "g1", "name": "Goblin", "art": "goblin", "c": 14, "r": 8, "color": "#d9a84f", "hp": 7},
		{"id": "g3", "name": "Goblin 3", "art": "goblin", "c": 16, "r": 8, "color": "#d9a84f", "hp": 0}]}]
	var scr := Control.new()
	scr.size = Vector2(412, 915)
	root.add_child(scr)
	var bn: Control = load("res://ui/table_banner.gd").new()
	scr.add_child(bn)
	var f := Fight.start([{"id": "me", "name": "Gwark da Nasty", "owner": net.device_id()}, {"id": "g1", "name": "Goblin", "art": "goblin"}], net.device_id())
	net.fight = f
	Play.concentrate(ch, "Hunter's Mark", str(f.id))
	SrdSpells.set_mark(ch, "Hunter's Mark", "g3", "Goblin 3")
	Play.set_condition(ch, "Prone", true)
	net._guest_message({"t": "fight", "f": {}})
	await frames(3)
	eq("the fight's end, as the DM's device sends it: Hunter's Mark (an hour) goes on, its mark off the downed goblin; Prone ends", [Play.concentration(ch), SrdSpells.mark_of(ch, "Hunter's Mark").is_empty(), Play.has_condition(ch, "Prone")], ["Hunter's Mark", true, false])
	eq("the banner says so", str(net.alert.get("text", "")), "The fight is over. Ended with it: Hunter's Mark on Goblin 3 and Prone.")
	var undo: Array = _named(bn, "FightEndUndo")
	eq("with an Undo", undo.size(), 1)
	if undo.size():
		var d := InputEventMouseButton.new()
		d.button_index = MOUSE_BUTTON_LEFT
		d.pressed = true
		undo[0].gui_input.emit(d)
		var u: InputEventMouseButton = d.duplicate()
		u.pressed = false
		undo[0].gui_input.emit(u)
	await frames(2)
	eq("Undo puts them back and the message goes", [Play.concentration(ch), str(SrdSpells.mark_of(ch, "Hunter's Mark").get("name", "")), Play.has_condition(ch, "Prone"), net.alert.is_empty()], ["Hunter's Mark", "Goblin 3", true, true])
	ch.state.erase("mark")
	eq("kept: nothing left to keep", net.fight_end_kept(), [])
	# Again, the banner gone: the sheet's status row has "Ended with the fight" for 10 minutes, Keep them.
	net._guest_message({"t": "fight", "f": Fight.start([{"id": "me", "name": "Gwark da Nasty", "owner": net.device_id()}], net.device_id())})
	Play.concentrate(ch, "Bless", str(net.fight.id), 1)
	net._guest_message({"t": "fight", "f": {}})
	net.dismiss()
	var sh0 = load("res://ui/sheet.gd").new().setup(ch)
	root.add_child(sh0)
	await frames(2)
	eq("the status row: Ended with the fight", sh0.status_list().map(func(x): return str(x.name)).has("Ended with the fight"), true)
	net.say("rewards", "Something else", 5)
	net.undo_fight_end()
	eq("Keep them: it's back, the status goes, another message stays", [Play.concentration(ch), sh0.status_list().map(func(x): return str(x.name)).has("Ended with the fight"), str(net.alert.get("kind", ""))], ["Bless", false, "rewards"])
	net.dismiss()
	sh0.queue_free()
	Play.end_concentration(ch)
	Play.set_condition(ch, "Prone", false)
	net._guest_message({"t": "fight", "f": Fight.start([{"id": "me", "name": "Gwark da Nasty", "owner": net.device_id()}], net.device_id())})
	net.dismiss()
	net._guest_message({"t": "fight", "f": {}})
	eq("nothing on: no message", net.alert.is_empty(), true)

	# 3. Misty Step: the file says 30 ft (any case); others don't teleport.
	eq("in_app.json: Misty Step 30 ft, Dimension Door 500, Fire Bolt none", [InApp.teleport_ft("Misty Step"), InApp.teleport_ft("misty step"), InApp.teleport_ft("Dimension Door"), InApp.teleport_ft("Fire Bolt")], [30, 30, 500, 0])
	# The DM's own in_app.json beside monsters.json: adds, and the same name replaces the app's.
	InApp.dir = dir
	var uf := FileAccess.open(dir.path_join("in_app.json"), FileAccess.WRITE)
	uf.store_string(JSON.stringify({"spells": {"Fey Step": [{"do": "teleport", "ft": 30}], "Misty Step": [{"do": "teleport", "ft": 60}]},
		"monsters": {"Ogre: Greatclub": [{"do": "extra", "dice": "1d6", "type": "bludgeoning", "if": "advantage"}, {"do": "explode"}]}}))
	uf.close()
	InApp.forget()
	eq("their own file: Fey Step added, Misty Step replaced, Dimension Door still the app's", [InApp.teleport_ft("Fey Step"), InApp.teleport_ft("Misty Step"), InApp.teleport_ft("Dimension Door")], [30, 60, 500])
	var ogre: Dictionary = load("res://core/monsters.gd").stats("ogre", "2014")
	eq("their own monster tags (\"Ogre: Greatclub\"): the app's verbs only", InApp.monster_steps(ogre, ogre.actions[0]).map(func(x): return str(x.do)), ["extra"])
	DirAccess.remove_absolute(dir.path_join("in_app.json"))
	InApp.forget()
	eq("a monster's stat block: the archmage's misty step", InApp.teleports_in(load("res://core/monsters.gd").stats("archmage")), [{"name": "Misty Step", "ft": 30}])

	# 4. The phone's Map screen, on Gwark's turn: the squares within 30 ft lit, the move free.
	f = Fight.start([{"id": "me", "name": "Gwark da Nasty", "owner": net.device_id()}, {"id": "g1", "name": "Goblin", "art": "goblin"}], net.device_id())
	Fight.set_init(f, "me", 18, 14)
	Fight.set_init(f, "g1", 1, 1)
	Fight.next(f)
	net.fight = f
	net.turn = {}
	eq("Gwark's turn", net.is_my_turn(), true)
	var sh = load("res://ui/sheet.gd").new().setup(ch)
	root.add_child(sh)
	await frames(2)
	# Cast as the turn strip's Bonus action list does (sheet.rail_cast), from the sheet's own spell.
	var ms := -1
	for k in ch.spells.size():
		if str(ch.spells[k].get("name", "")) == "Misty Step":
			ms = k
	eq("the sample has Misty Step", ms >= 0, true)
	_fresh_turn()  # each spell on a turn of its own (the turn lock: one action a turn)
	sh.rail_cast(ms)
	await frames(40)  # the Map screen waits for its picture
	var maps: Array = root.get_children().filter(func(n): return n.get_script() == load("res://ui/table_map.gd"))
	var m: Control = maps[0] if maps.size() else null
	eq("Cast: the teleport waits, the Map screen opens, moving", [net.jump_now().get("ft", 0), m != null and m._moving], [30, true])
	if m == null:
		print("%d failed" % (fails))
		quit(1)
		return
	eq("lit: 6 squares away yes, 7 no, a goblin's square no", [m._reach.has(Vector2i(18, 12)), m._reach.has(Vector2i(19, 12)), m._reach.has(Vector2i(14, 8)), m._reach.has(Vector2i(6, 6))], [true, false, false, true])
	eq("its words", str(m._pic.banner), "Misty Step · tap a lit square, up to 30 ft")
	m._on_tap(Vector2i(18, 6), {})
	await frames(2)
	var me: Dictionary = load("res://ui/table_map.gd").my_token(net)
	eq("Gwark is there, no feet spent, the teleport used", [int(me.c), int(me.r), int(net.my_turn().get("moved", -1)), net.jump_now().is_empty()], [18, 6, 0, true])
	net.start_jump("Misty Step", 30)
	m.close()
	eq("Back on the Map: the waiting teleport goes with it", net.jump_now().is_empty(), true)
	m = load("res://ui/table_map.gd").open(sh, t)
	await frames(3)
	m._start(net, false)
	eq("then the walk again", [str(m._pic.banner).begins_with("Walk · "), str(m._pic.banner).contains(" ft left")], [true, true])
	m.queue_free()
	# A spell whose damage comes later (data/srd_spells.json damageWhen: Spirit Guardians): the cast
	# places, aims and rolls nothing and says when; Damage on the concentration line rolls it then.
	var sg: Dictionary = SrdSpells.find("Spirit Guardians", "2014")
	sg["prepared"] = true
	sg["uses"] = {"max": 2, "used": 0}
	ch.spells.append(sg)
	sh.rebuild()
	await frames(2)
	var sgi: int = ch.spells.size() - 1
	eq("Spirit Guardians: its damage comes later; Dimension Door's only in a rare case; Fireball's now",
		[SrdSpells.damage_when(ch, "Spirit Guardians"), SrdSpells.damage_when(ch, "Dimension Door"), SrdSpells.damage_when(ch, "Fireball")], ["later", "special", ""])
	var me_name := str(ch.identity.name)
	# Its spirits' type by the rules: radiant if good or neutral, necrotic if evil; the sheet's
	# alignment says, else the cast asks (the review, 2026-12-09: always gold).
	eq("Spirit Guardians' type by the sheet's alignment",
		[SrdSpells.aura_type_fixed({"identity": {"alignment": "Chaotic Evil"}}, "Spirit Guardians"), SrdSpells.aura_type_fixed({"identity": {"alignment": "Lawful Good"}}, "Spirit Guardians"),
		SrdSpells.aura_type_fixed({"identity": {"alignment": "NE"}}, "Spirit Guardians"), SrdSpells.aura_type_fixed({"identity": {"alignment": null}}, "Spirit Guardians"),
		SrdSpells.aura_type_fixed({"identity": {"alignment": "Chaotic Evil"}}, "Fire Shield")], ["necrotic", "radiant", "necrotic", "", ""])
	var al0 = ch.identity.get("alignment")
	ch.identity["alignment"] = "Neutral Good"  # not asked: radiant
	var n_log0: int = net.combat_log.size()
	_fresh_turn()  # each spell on a turn of its own (the turn lock: one action a turn)
	sh._cast(sgi, -1)
	await frames(4)
	var words: Array = _texts(sh._toast_node)
	eq("cast: nothing rolled, it says so and to report it, concentrating", [words.has("Not rolled now: its damage (3d8 radiant) comes later. When it's needed, roll it with Damage on the concentration line and report it to the DM."),
		words.any(func(w): return w.begins_with("Damage:")), Play.concentration(ch), int(ch.spells[sgi].get("castAt", 0))], [true, false, "Spirit Guardians", 3])
	# It moves with you (no area to place): a line of its own in the history (the user, 2026-12-09:
	# "a notification showed and logged").
	var lines: Array = net.combat_log.slice(n_log0)
	eq("logged: its own line, its dice", lines.map(func(e): return [str(e.k), str(e.get("dice", "")), str(e.get("when", ""))]), [["later", "3d8 radiant", "later"]])
	if lines.size():
		eq("its history line", load("res://ui/combat_log.gd").words(lines[0], t).slice(0, 2),
			["%s casts Spirit Guardians" % me_name, "its damage (3d8 radiant) comes later: %s rolls it when it's needed and reports it to the DM" % me_name])
	var cl = sh.conc_line_ui()
	eq("the concentration line: Damage and End it (it said Drop)", cl.find_children("*", "Label", true, false).map(func(l): return str(l.text)).filter(func(x): return x in ["Damage", "End it", "Drop"]) if cl != null else [], ["Damage", "End it"])
	if cl != null:
		cl.free()
	# Damage for several at once (the review, 2026-12-09): the creatures on the map only, ticked.
	var hk = load("res://ui/heal_pick.gd").new()
	hk._harm = true
	var sheet_gd = load("res://ui/sheet.gd")
	eq("how far a later spell's damage reaches: Spirit Guardians 15 ft (2014, 2024, the sheet's), Moonbeam 120, Fire Shield 5",
		[sheet_gd.harm_reach(sg), sheet_gd.harm_reach(SrdSpells.find("Spirit Guardians", "2024")), sheet_gd.harm_reach(sh.s.spells[sgi]),
		sheet_gd.harm_reach(SrdSpells.find("Moonbeam", "2014")), sheet_gd.harm_reach(SrdSpells.find("Fire Shield", "2024"))], [15, 15, 15, 120, 5])
	hk.setup(self, t, ch, "Spirit Guardians · 3d8", sheet_gd.harm_reach(sg), 99)
	root.add_child(hk)
	await frames(2)
	eq("who takes it: the creatures, then someone not on the map; tick each", [hk._targets.slice(0, -1).all(func(x): return str(x.kind) == "token"),
		hk._targets.any(func(x): return str(x.name) == "Goblin"), str(hk._targets[-1].name), hk._btn_label.text], [true, true, "Someone not on the map", "Pick who takes it"])
	# The goblin is 20 ft from Gwark (since the Misty Step): past Spirit Guardians' 15, greyed (the user,
	# 2026-12-09), still there to tick.
	var grow: Array = hk._list.get_children().filter(func(r): return _texts(r).has("Goblin"))
	eq("the goblin 20 ft away: greyed, and says how far", [grow.size(), grow[0].modulate.a < 0.9 if grow.size() else false, _texts(grow[0]).has("20 ft") if grow.size() else false], [1, true, true])
	eq("its words", _texts(hk).has("Greyed: farther than 15 ft from you. One roll for all of them; each rolls its own save on the DM's device."), true)
	hk.free()
	# A later spell placed on the map (Web, Moonbeam): drawn everywhere, nobody hit.
	var n_log: int = net.combat_log.size()
	sh._send_area(sg, {"origin": Vector2(14, 8), "area": {"shape": "cube", "size": 20, "box": Rect2(13, 7, 4, 4)}, "feet": 20,
		"monsters": [{"id": "g1", "name": "Goblin"}], "allies": [], "safe": {}}, 0, "radiant", {}, true)
	var last: Dictionary = net.combat_log[-1] if net.combat_log.size() > n_log else {}
	eq("its line: an area, later, nobody in it", [str(last.get("k", "")), last.get("later", false), last.get("in", [])], ["area", true, []])
	# The Damage roll later for someone not on the map: the roll, "Report it to the DM", in the history.
	n_log0 = net.combat_log.size()
	sh.roll_later(sgi)
	await frames(3)
	var hq: Array = root.get_children().filter(func(n): return n.get_script() == load("res://ui/heal_pick.gd"))
	if hq.size():
		hq[0]._finish({"to": [hq[0]._targets[-1]]})
	await frames(4)
	words = _texts(sh._toast_node)
	lines = net.combat_log.slice(n_log0).filter(func(e): return str(e.k) != "feat")  # (a dice skin its first roll here earned)
	eq("rolled for someone not on the map: told to report it, and logged", [hq.size(), words.has("Report it to the DM"), lines.map(func(e): return str(e.k)), lines[0].get("rolled", 0) > 0 if lines.size() else false],
		[1, true, ["later"], true])
	if lines.size():
		eq("its history line", load("res://ui/combat_log.gd").words(lines[0], t).slice(0, 2),
			["%s · Spirit Guardians damage" % me_name, "%d radiant · rolled; told to the DM" % int(lines[0].rolled)])
	Play.end_concentration(ch)
	ch.spells.remove_at(sgi)
	# Moonbeam, with an area: on a phone held upright (no map on this screen), only where it goes, nobody
	# to tick (the review, 2026-12-09: the phone didn't place Web or Moonbeam at all).
	# (Web was here: it asks who's in it since 2026-12-23, for its Restrained: tests/srd_area_check.gd.)
	var wb: Dictionary = SrdSpells.find("Moonbeam", "2014")
	wb["prepared"] = true
	wb["uses"] = {"max": 2, "used": 0}
	ch.spells.append(wb)
	sh.rebuild()
	await frames(2)
	n_log0 = net.combat_log.size()
	_fresh_turn()  # each spell on a turn of its own (the turn lock: one action a turn)
	sh._cast(ch.spells.size() - 1, -1)
	await frames(4)
	var qs: Array = root.get_children().filter(func(n): return n.get_script() == load("res://ui/map_still.gd") and n.get("_later") == true)
	eq("a phone: where does it go, Place it, no list", [qs.size(), str(qs[0]._cast_l.text) if qs.size() else "", _texts(qs[0]).any(func(w): return w.ends_with("where does it go?")) if qs.size() else false],
		[1, "Place it", true])
	# …and that its damage comes later; a Daylight, which never hurts, says nothing of damage (the phone, 2026-12-30).
	var hurts := func(n) -> bool: return _texts(n).any(func(w): return w.contains("Nobody takes damage now"))
	eq("a Moonbeam's damage comes later, it says", hurts.call(qs[0]) if qs.size() else false, true)
	if qs.size():
		_tap(qs[0]._cast)
	await frames(4)
	(func(): await sh._veil_ask(SrdSpells.find("Daylight", "2014").merged({"computed": {"damage": null, "dc": 15}}), 3)).call()
	await frames(4)
	qs = root.get_children().filter(func(n): return n.get_script() == load("res://ui/map_still.gd") and n.get("_later") == true and not n.is_queued_for_deletion())
	eq("a Daylight on a phone: where does it go, no word of damage", [qs.size(), _texts(qs[0]).any(func(w): return w.begins_with("Tap the map to place the circle. Pinch")) if qs.size() else false, hurts.call(qs[0]) if qs.size() else true], [1, true, false])
	if qs.size():
		qs[0]._finish({"cancel": true})
	await frames(4)
	lines = net.combat_log.slice(n_log0)
	eq("Moonbeam: the area, later, its dice, nobody in it", lines.map(func(e): return [str(e.k), e.get("later", false), str(e.get("dice", "")), e.get("in", [])]), [["area", true, "2d10 radiant", []]])
	eq("#14: the cast keeps its slot level with its concentration (how long it lasts)", [Play.concentration(ch), int(ch.state.get("concLevel", 0))], ["Moonbeam", 2])
	if lines.size():
		eq("its history line", load("res://ui/combat_log.gd").words(lines[0], t).slice(0, 2),
			["%s casts Moonbeam" % me_name, "placed · its damage (2d10 radiant) comes later: %s rolls it when it's needed and reports it to the DM" % me_name])
	# A later one with no concentration (Guardian of Faith): on the status row until ended or a long
	# rest, its Damage there (the review, 2026-12-09).
	var gf: Dictionary = SrdSpells.find("Guardian of Faith", "2014")
	gf["prepared"] = true
	gf["uses"] = {"max": 2, "used": 0}
	ch.spells.append(gf)
	sh.rebuild()
	await frames(2)
	_fresh_turn()  # each spell on a turn of its own (the turn lock: one action a turn)
	sh._cast(ch.spells.size() - 1, -1)
	await frames(4)
	var st_names: Array = sh.status_list().map(func(x): return str(x.name))
	eq("Guardian of Faith: on the status row", [SrdSpells.later_on(ch), st_names.has("Guardian of Faith: its damage comes later")], [["Guardian of Faith"], true])
	sh._later_info("Guardian of Faith")
	await frames(2)
	eq("its card: Roll the damage, It's over", [_texts(sh).has("Roll the damage"), _texts(sh).has("It's over")], [true, true])
	Play.long_rest(ch)
	eq("a long rest ends it", SrdSpells.later_on(ch), [])
	ch.spells.remove_at(ch.spells.size() - 1)
	sh.rebuild()
	eq("special: the history's words", load("res://ui/combat_log.gd").later_sub({"who": "Sela", "dice": "4d6 force", "when": "special"}),
		"its damage (4d6 force) only comes in a rare case: if it happens, Sela rolls it and reports it to the DM")
	Play.end_concentration(ch)
	ch.spells.remove_at(ch.spells.size() - 1)
	sh.rebuild()
	# Fire Shield (the user's pick D, 2026-12-09: its flames round the token): warm or chill asked
	# at the cast, on the status row (its 2d8 later), its ring the colour picked.
	var fsh: Dictionary = SrdSpells.find("Fire Shield", "2014")
	fsh["prepared"] = true
	fsh["uses"] = {"max": 2, "used": 0}
	ch.spells.append(fsh)
	sh.rebuild()
	await frames(2)
	_fresh_turn()  # each spell on a turn of its own (the turn lock: one action a turn)
	sh._cast(ch.spells.size() - 1, -1)
	await frames(3)
	eq("Fire Shield: warm or chill?", [_texts(root).has("Fire Shield · warm or chill?"), _texts(root).has("Warm shield: fire")], [true, true])
	eq("chill tapped", _tap_text(root, "Chill shield: cold"), true)
	await frames(4)
	eq("its ring: flames, blue; on the status row", [SrdSpells.auras(ch).map(func(a): return [a.kind, a.dt]), SrdSpells.later_on(ch)], [[["flames", "cold"]], ["Fire Shield"]])
	Play.long_rest(ch)
	eq("a long rest: no ring", SrdSpells.auras(ch), [])
	ch.spells.remove_at(ch.spells.size() - 1)
	# Spirit Guardians with no alignment on the sheet: asked, good or evil spirits; evil's are necrotic.
	var sg2: Dictionary = SrdSpells.find("Spirit Guardians", "2024")
	sg2["prepared"] = true
	sg2["uses"] = {"max": 2, "used": 0}
	ch.spells.append(sg2)
	ch.identity["alignment"] = null
	sh.rebuild()
	await frames(2)
	_fresh_turn()  # each spell on a turn of its own (the turn lock: one action a turn)
	sh._cast(ch.spells.size() - 1, -1)
	await frames(3)
	eq("no alignment: Spirit Guardians asks", [_texts(root).has("Spirit Guardians · good or evil spirits?"), _texts(root).has("Radiant: good or neutral")], [true, true])
	eq("evil tapped", _tap_text(root, "Necrotic: evil"), true)
	await frames(4)
	eq("its spirits necrotic, its damage too", [SrdSpells.auras(ch).filter(func(a): return a.name == "Spirit Guardians").map(func(a): return a.dt), str(ch.spells[-1].get("lastType", ""))], [["necrotic"], "necrotic"])
	Play.end_concentration(ch)
	ch.spells.remove_at(ch.spells.size() - 1)
	ch.identity["alignment"] = al0
	sh.rebuild()
	# A character imported without a picture (ui/roster.gd _add): asked once when the sheet opens,
	# and "Add a picture" under the portrait until one is set (the user's pick A + C, 2026-12-09).
	var nopic: Dictionary = ch.duplicate(true)
	nopic["id"] = "ask-picture-check"
	nopic["identity"]["avatarUrl"] = null
	nopic["display"] = {"askPicture": true}
	var sh2 = load("res://ui/sheet.gd").new().setup(nopic)
	root.add_child(sh2)
	await frames(3)
	eq("asked once: the question shows, the mark is gone", [sh2.find_child("AskPicture", true, false) != null, nopic.display.has("askPicture")], [true, false])
	var addp: Control = sh2.find_child("AddPicture", true, false)
	# On the portrait's lower edge since 2026-12-20 (beside the name it left "Sir B", or no name at all
	# beside Play together, on a 360 dp phone): the name keeps its row.
	var name_l: Array = sh2.find_children("*", "Label", true, false).filter(func(l): return l.text == str(nopic.identity.name))
	eq("Add a picture on the portrait, not beside the name", [addp != null, addp.get_parent() is CenterContainer if addp != null else false,
		name_l.size() >= 1 and not (name_l[0].get_parent() is HBoxContainer and name_l[0].get_parent().find_child("AddPicture", true, false) != null)], [true, true, true])
	# The UI audit's #19, pick C (2026-12-20: mockups/shots/app/ui-audit-19-picture.jpg): no picture
	# yet, the pill only (no + badge); with one, a pencil that opens Portrait at once (not the whole
	# name menu); the Ask row only with an agent set up, and it opens Ask with a first line typed.
	eq("#19: no picture yet, no badge on the portrait", sh2.find_child("PictureBadge", true, false) == null, true)
	nopic.display["portrait"] = "initials"
	sh2.rebuild()
	await frames(2)
	eq("initials chosen on purpose: no Add a picture", sh2.find_child("AddPicture", true, false) == null, true)
	var badge: Control = sh2.find_child("PictureBadge", true, false)
	eq("#19: a picture (the initials on purpose): the pencil", badge != null, true)
	if badge != null:
		# The user, 2026-12-20, after #19: "all of that is supposed to be in that pencil edit button
		# menu": the pencil opens the whole name menu (as before #19), its Portrait row opens Portrait.
		_tap(badge)
		await frames(2)
		var mt := _texts(root)
		eq("the pencil opens the whole menu: Portrait, the art theme", [mt.has("Portrait"), mt.has("Art theme for this character"), mt.has("Choose a picture")], [true, true, false])
		eq("…its Portrait row opens Portrait", _tap_text(root, "Portrait"), true)
		await frames(2)
		var pt := _texts(root)
		eq("#19: Portrait: Choose a picture, Use the initials", [pt.has("Choose a picture"), pt.has("Use the initials"), pt.has("Art theme for this character")], [true, true, false])
		eq("#19: no agent set up: no Ask row, no dead row", [pt.has("Ask the agent for a portrait"), pt.has("Coming with the agent link")], [false, false])
		_tap_text(root, "Use the initials")  # closes it (already the initials)
		await frames(2)
		var APrefs = load("res://core/agent_prefs.gd")
		APrefs.set_values({"kind": "relay", "relay_host": "127.0.0.1:1"})  # the check's own agent.cfg (CC_AGENT_CFG)
		_tap(sh2.find_child("PictureBadge", true, false))
		await frames(2)
		_tap_text(root, "Portrait")
		await frames(2)
		# Its downside (2026-12-20): the line is typed, not sent; the row says ↑ sends it.
		eq("#19: the Ask row says the question comes typed, ↑ sends it", root.find_children("*", "Label", true, false).any(func(l): return l.is_visible_in_tree() and "send it with ↑" in str(l.text)), true)
		eq("#19: an agent set up: the Ask row", _tap_text(root, "Ask the agent for a portrait"), true)
		await frames(3)
		var chat = sh2._chat
		eq("#19: Ask opens with the portrait line typed, nothing sent", [is_instance_valid(chat), str(chat.field.text).contains("portrait") if is_instance_valid(chat) else false,
			chat.desk().messages.filter(func(m): return str(m.get("who", "")) == "me").size() if is_instance_valid(chat) else -1], [true, true, 0])
		sh2.ask_close()
		APrefs.set_values({"kind": "none", "relay_host": ""})
		await frames(2)
	# The UI audit's #20, pick C (2026-12-20: mockups/shots/app/ui-audit-20-back.jpg): a ‹ left of the
	# portrait goes back to the list.
	var back20: Control = sh2.find_child("BackToList", true, false)
	var went20: Array = []
	sh2.back_requested.connect(func(): went20.append(1))
	if back20 != null:
		_tap(back20)
	eq("#20: the ‹ left of the portrait goes back to the list", [back20 != null, went20.size(), back20.get_parent().get_child(1) is Control and back20.get_index() == 0 if back20 != null else false], [true, 1, true])
	sh2.queue_free()
	# A character from before the question (no mark): asked on its first open in the app (a sheet
	# with storage), once; the table view's second sheet doesn't ask again.
	var old_c: Dictionary = ch.duplicate(true)
	old_c["id"] = "ask-picture-old"
	old_c["identity"]["avatarUrl"] = null
	old_c["display"] = {}
	var st_gd := GDScript.new()
	st_gd.source_code = "extends RefCounted\nvar saved := 0\nfunc save(_c) -> void:\n\tsaved += 1\n"
	st_gd.reload()
	var st = st_gd.new()
	var sh3 = load("res://ui/sheet.gd").new().setup(old_c, st)
	var sh4 = load("res://ui/sheet.gd").new().setup(old_c, st)
	root.add_child(sh3)
	root.add_child(sh4)
	await frames(3)
	eq("an older character: asked once, remembered, saved", [_named(sh3, "AskPicture").size() + _named(sh4, "AskPicture").size(), old_c.display.get("pictureAsked", false), st.saved > 0], [1, true, true])
	sh3.queue_free()
	sh4.queue_free()
	await frames(2)
	var sh5 = load("res://ui/sheet.gd").new().setup(old_c, st)
	root.add_child(sh5)
	await frames(3)
	eq("opened again: not asked again", _named(sh5, "AskPicture").size(), 0)
	sh5.queue_free()

	# 5. The map beside the sheet (a tablet, a laptop): dropped within 30 ft, free; farther, walked.
	var mv = load("res://ui/map_view.gd").new().setup(ch, t)
	mv.size = Vector2(800, 600)
	root.add_child(mv)
	await frames(3)
	var i: int = mv._my_token()
	eq("the map has Gwark", i >= 0, true)
	if i >= 0:
		# The UI audit #5 (the user's pick D, 2026-12-20: mockups/shots/app/ui-audit-05-aim.jpg): a tap on
		# the goblin on my turn, "Attack it ›" (aimed, then Attack with…); not my turn, "Target it" /
		# "Stop targeting"; the strip's Attack › with nobody targeted, "Tap who you're attacking" on the
		# map; the hold menu has no aiming rows for a player.
		var ui5 = load("res://ui/turn_ui.gd").new()
		root.add_child(ui5)
		ui5.set_character(ch, "obsidian")
		ui5.active = true
		ui5.net = net
		await frames(3)
		var me5: Dictionary = mv._tokens()[i]
		me5["target"] = ""
		mv.open_card(mv._token_index("g1"))
		await frames(2)
		var ai = mv.find_child("AttackIt", true, false)
		eq("UI audit #5: my turn, the goblin tapped: Attack it ›, no Target it", [net.is_my_turn(), ai != null, mv.find_child("TargetIt", true, false) == null], [true, true, true])
		var left5 := Node.get_orphan_node_ids().size()
		var chip5: Control = mv._attack_chip(mv._tokens()[mv._token_index("g1")])
		var made5 := chip5 != null
		if made5:
			chip5.free()
		eq("a creature tapped that isn't your target: its button, and nothing left behind", [made5, Node.get_orphan_node_ids().size() - left5], [true, 0])
		if ai != null:
			_tap(ai)
		await frames(3)
		eq("UI audit #5: Attack it ›: aimed at it, Attack with… open", [str(me5.get("target", "")), _texts(ui5).has("Attack with…")], ["g1", true])
		ui5._close_pop()
		var cur5 := str(f.cur)
		f.cur = "g1"  # not my turn
		mv.open_card(mv._token_index("g1"))
		await frames(2)
		eq("UI audit #5: not my turn, my target: Stop targeting only", [mv.find_child("StopTargeting", true, false) != null, mv.find_child("AttackIt", true, false) == null, mv.find_child("TargetIt", true, false) == null], [true, true, true])
		_tap(mv.find_child("StopTargeting", true, false))
		await frames(2)
		eq("UI audit #5: Stop targeting: no target, and Target it now", [str(me5.get("target", "")), mv.find_child("TargetIt", true, false) != null], ["", true])
		_tap(mv.find_child("TargetIt", true, false))
		await frames(2)
		eq("UI audit #5: Target it: aimed, no Attack with…", [str(me5.get("target", "")), _texts(ui5).has("Attack with…")], ["g1", false])
		f.cur = cur5
		var MapMenu = load("res://ui/map_menu.gd")
		MapMenu.open(mv, mv._token_pos(mv._token_index("g1"), mv._tokens()[mv._token_index("g1")], {}))
		await frames(2)
		var menu5: Array = _texts(mv.find_child("MapMenu", true, false))
		eq("UI audit #5: the hold menu on the goblin: no Attack it ›, Mark as target, Stop targeting it", [menu5.has("Measure from here"), menu5.any(func(x): return x in ["Attack it ›", "Mark as target", "Stop targeting it"])], [true, false])
		mv._close_pop()
		# The strip's Attack › with nobody targeted: one monster up (Goblin 3 is at 0 HP), aimed at it.
		ui5._map = mv
		ui5._on_map = true
		me5["target"] = ""
		ui5._attack_from_strip()
		await frames(3)
		var asked := func() -> bool: return is_instance_valid(mv._note_node) and not mv._note_node.is_queued_for_deletion() and _texts(mv._note_node).has("Tap who you're attacking")
		eq("UI audit #5: Attack ›, one goblin up: aimed at it, Attack with… open, no question", [str(me5.get("target", "")), _texts(ui5).has("Attack with…"), asked.call()], ["g1", true, false])
		ui5._close_pop()
		# Two up: "Tap who you're attacking", a tap on Goblin 3 aims and opens it.
		var g3: Dictionary = mv._tokens()[mv._token_index("g3")]
		g3["hp"] = 7
		# …and in the fight (the DM's Add to the fight): the list has only those in mine.
		var g3e := Fight.entry_for(g3, net.device_id())
		g3e.init = 1
		net.fight.list.append(g3e)
		me5["target"] = ""
		# From Your action (the strip's Action): its Attack › (the user's test, 2026-12-20: Your action
		# stayed up over "Tap who you're attacking").
		ui5._action_list()
		await frames(3)
		var had_list: bool = _texts(ui5).has("Your action")
		_tap_text(ui5, "Attack ›")
		await frames(3)
		var note5 = mv._note_node
		eq("UI audit #5: Attack ›, two goblins: Tap who you're attacking, From a list", [asked.call(), _texts(note5).has("From a list"), _texts(ui5).has("Attack with…")], [true, true, false])
		eq("…Your action's Attack ›: the list gone, the question on the map", [had_list, _texts(ui5).has("Your action")], [true, false])
		mv.open_card(mv._token_index("g3"))
		await frames(3)
		eq("UI audit #5: a tap on Goblin 3: aimed at it, Attack with… open, the words gone", [str(me5.get("target", "")), _texts(ui5).has("Attack with…"), not is_instance_valid(note5) or note5.is_queued_for_deletion()], ["g3", true, true])
		ui5._close_pop()
		# From a list (the user's test, 2026-12-20: it opened Attack with… first, "as if the first attack
		# tap didnt count", and only a weapon's tap there showed the list): "Who are you attacking?" at
		# once; Goblin 3 picked there: aimed at it, then Attack with… open, as a tap on the map does.
		var picker := func():
			for n in root.get_children():
				if n.get_script() == TargetPick and not n.is_queued_for_deletion():
					return n
			return null
		me5["target"] = ""
		ui5._attack_from_strip()
		await frames(3)
		eq("From a list: tapped", _tap_text(mv._note_node, "From a list"), true)
		await frames(3)
		var pk6 = picker.call()
		eq("From a list: Who are you attacking? at once, not Attack with…", [pk6 != null, _texts(pk6).has("Who are you attacking?"), _texts(ui5).has("Attack with…")], [true, true, false])
		if pk6 != null:
			_tap_text(pk6, "Goblin 3")
		await frames(3)
		eq("From a list, Goblin 3 picked: aimed at it, Attack with… open, the list gone", [str(me5.get("target", "")), _texts(ui5).has("Attack with…"), picker.call() == null], ["g3", true, true])
		ui5._close_pop()
		# Closed without a pick: nothing aimed, nothing opened (a closed question passes nothing).
		me5["target"] = ""
		ui5._attack_from_strip()
		await frames(3)
		_tap_text(mv._note_node, "From a list")
		await frames(3)
		var pk7 = picker.call()
		var had7: bool = pk7 != null
		if had7:
			pk7._finish({"cancel": true})  # as a tap outside it, Back or Escape
		await frames(3)
		eq("From a list, closed: nobody aimed at, no Attack with…", [had7, str(me5.get("target", "")), _texts(ui5).has("Attack with…")], [true, "", false])
		ui5._close_pop()
		# The sheet's spell or attack with nobody targeted (the user's test, 2026-12-21: Bonus › Divine
		# Smite › Cast opened the list): the map asks first, "Tap your target for Divine Smite", From a
		# list under it; a tap on Goblin 3 answers it, aimed at them.
		me5["target"] = ""
		var aimed_at := ["?"]
		var go_aim := func(): aimed_at[0] = await sh._aim_first("Divine Smite", 120)
		go_aim.call()
		await frames(3)
		var note8 = mv._note_node
		eq("Divine Smite, nobody targeted: Tap your target for Divine Smite, From a list, no list yet",
			[is_instance_valid(note8) and _texts(note8).has("Tap your target for Divine Smite"), is_instance_valid(note8) and _texts(note8).has("From a list"), picker.call() == null], [true, true, true])
		mv.open_card(mv._token_index("g3"))
		await frames(3)
		eq("…a tap on Goblin 3: aimed at them, the spell goes at them", [str(me5.get("target", "")), aimed_at[0]], ["g3", " → Goblin 3"])
		# From a list: the list, as before.
		me5["target"] = ""
		aimed_at[0] = "?"
		go_aim.call()
		await frames(3)
		_tap_text(mv._note_node, "From a list")
		await frames(3)
		var pk8 = picker.call()
		eq("…From a list: the list", pk8 != null, true)
		if pk8 != null:
			_tap_text(pk8, "Goblin 3")
		await frames(3)
		eq("…Goblin 3 picked there: at them", aimed_at[0], " → Goblin 3")
		ui5._close_pop()
		# The Action list after an attack (the user's test, 2026-12-20): what the turn lock stops is
		# greyed with a lock, and "Cast a spell ›" plain like Dash, not gold as if ready; Attack › gold
		# while an attack of it is left, plain once it's locked too.
		var att_was := int(net.my_turn().get("attacks", 0))
		net.turn_use("attack")
		ui5._action_list()
		await frames(2)
		var chip_of := func(text: String) -> Array:  # [its words' colour, the chip's alpha]
			for l in ui5.find_children("*", "Label", true, false):
				if str(l.text) == text:
					var pc: Node = l
					while pc != null and not (pc is PanelContainer):
						pc = pc.get_parent()
					return [l.label_settings.font_color, (pc as Control).modulate.a if pc != null else -1.0]
			return [Color.BLACK, -1.0]
		var cast6: Array = chip_of.call("Cast a spell ›")
		var dash6: Array = chip_of.call("Dash")
		var atk6: Array = chip_of.call("Attack ›")
		var atk_open: bool = net.act_block("attack") == ""
		eq("Action list after an attack: Cast a spell › locked, greyed and plain like Dash, not gold", [net.act_block("cast") != "", cast6[0] == ui5.t.text, cast6[1] < 0.5, cast6[0] == dash6[0], dash6[1] < 0.5], [true, true, true, true, true])
		eq("…Attack › gold while an attack is left, plain when it's locked", [atk6[0] == (ui5.t.bg.fill2 if atk_open else ui5.t.text), atk6[1] < 0.5], [true, not atk_open])
		ui5._close_pop()
		net.my_turn()["attacks"] = att_was
		g3["hp"] = 0
		me5["target"] = ""
		mv.open_card(-1)
		ui5.queue_free()
		await frames(2)
		net.start_jump("Misty Step", 30)
		var tk: Dictionary = mv._tokens()[i]
		var from := Vector2i(int(tk.c), int(tk.r))
		mv._drop(tk, from + Vector2i(-6, 0))
		eq("a drop within 30 ft: free, the teleport used", [int(net.my_turn().get("moved", -1)), net.jump_now().is_empty()], [0, true])
		mv._drop(tk, from + Vector2i(-6, 2))
		eq("the next drop is a walk again (2 squares)", int(net.my_turn().get("moved", -1)), 10)
		# Off the map's edge: kept on the grid (Duet's code check, 2026-12-17).
		var keep_at := Vector2i(int(tk.c), int(tk.r))
		tk.c = 0  # on the first column: a square to the left is off the map
		mv._drop(tk, Vector2i(-1, int(tk.r)))
		eq("dropped past the map's left edge: on its first column", int(tk.c), 0)
		mv._drop(tk, keep_at)
		# Never past the feet left (the user, 2026-12-10: "i put her 1 block past where i should
		# have been able to"): back where it was, nothing counted; to the last square, it goes.
		var g_was := []
		for x in mv._tokens():
			if str(x.get("id", "")) == "g1":
				g_was = [x, int(x.c), int(x.r)]
				x.c = 0
				x.r = 0  # out of the way: leaving its reach would stop the walk first (move_check's opportunity attacks)
		var at2 := Vector2i(int(tk.c), int(tk.r))
		var left0: int = mv.my_feet_left()
		mv._drop(tk, at2 + Vector2i(left0 / 5 + 1, 0))
		eq("a drop one square past the feet left: back, nothing counted", [Vector2i(int(tk.c), int(tk.r)) == at2, int(net.my_turn().get("moved", -1)), left0 > 0], [true, 10, true])
		mv._drop(tk, at2 + Vector2i(left0 / 5, 0))
		eq("to the last square it may reach: it goes, no feet left", [int(tk.c) == at2.x + left0 / 5, mv.my_feet_left()], [true, 0])
		var at3 := Vector2i(int(tk.c), int(tk.r))
		mv._drop(tk, at3 + Vector2i(0, -1))
		eq("no feet left: a one-square drop goes back", Vector2i(int(tk.c), int(tk.r)) == at3, true)
		if g_was.size():
			g_was[0].c = g_was[1]
			g_was[0].r = g_was[2]
		tk.c = from.x - 6
		tk.r = from.y + 2
		# The DM's monster (the token menu's Misty Step): within 30 ft, no feet counted.
		var gob: Dictionary = mv._tokens()[mv._token_index("g1")]
		mv.start_token_jump(gob, "Misty Step", 30)
		eq("a monster's teleport waits", mv.token_jump_now().get("ft", 0), 30)
		mv._drop(gob, Vector2i(int(gob.c) + 5, int(gob.r)))
		eq("dropped within 30 ft: used", [mv.token_jump_now().is_empty(), int(gob.c)], [true, 19])
		net.start_jump("Misty Step", 30)
		Fight.next(f)
		eq("the turn moved on: the teleport is gone", net.jump_now().is_empty(), true)

		# 6. The spell effects (Antigravity's looks, ui/fx/spell_fx.gd) on one creature: the teleports
		# above left a line each for every screen, not shown in the history list: the upright phone's (+6) first.
		var fxs: Array = net.combat_log.filter(func(e): return str(e.get("k", "")) == "fx")
		eq("each teleport: an fx line, Misty Step's look, where it left and landed", fxs.map(func(e): return [e.fx, int(e.c2) - int(e.c)]), [["mist_step", 6], ["mist_step", -6], ["mist_step", 5]])
		# When each line came is set here: the map plays only those of the last 8 seconds, and a busy
		# laptop took longer than that to get here (2026-12-27: the first teleport was too old).
		for e in fxs:
			net._came[str(e.id)] = Time.get_unix_time_from_system() - 9.0
		mv._bursts = []
		mv._burst_seen = {}
		mv._area_landed()
		eq("teleports of 9 seconds ago: not played again", mv._bursts.filter(func(b): return b.has("tok")).size(), 0)
		for e in fxs:
			net._came[str(e.id)] = Time.get_unix_time_from_system()
		mv._bursts = []
		mv._burst_seen = {}
		mv._area_landed()
		var tb: Array = mv._bursts.filter(func(b): return b.has("tok"))
		eq("on the map: vanish then arrive, for each", tb.map(func(b): return [b.fx, b.arriving]), [["mist_step", false], ["mist_step", true], ["mist_step", false], ["mist_step", true], ["mist_step", false], ["mist_step", true]])
		eq("the arrival waits for the vanishing", int(tb[1].t0) - int(tb[0].t0) >= 600, true)
		await create_timer(0.3).timeout
		var rect = tb[0].get("rect")
		eq("the vanishing plays: 3 squares wide on where Gwark stood", rect is ColorRect and is_instance_valid(rect) and absf(rect.size.x - mv._grid()[1].x * mv._scale * 3.0) < 0.5, true)
		var col_mid = (rect.material as ShaderMaterial).get_shader_parameter("col_mid") if rect is ColorRect else null
		eq("its colours: the teleport's", col_mid is Vector3 and (col_mid as Vector3).is_equal_approx(Vector3(0.62, 0.56, 0.96)) if col_mid is Vector3 else str(col_mid), true)
		# A heal: the history's line plays on the token of who got it; a + tap on the sheet doesn't.
		mv._bursts = []
		var me_tk: Dictionary = mv._tokens()[i]
		net.log_put({"k": "heal", "who": "Eri", "to": str(me_tk.get("name", "")), "to_dev": net.device_id(), "what": "Cure Wounds", "n": 7, "at": Time.get_unix_time_from_system()})
		net.log_put({"k": "heal", "who": "Gwark", "to": str(me_tk.get("name", "")), "to_dev": net.device_id(), "what": "+ on the sheet", "n": 2, "at": Time.get_unix_time_from_system()})
		net.log_put({"k": "heal", "who": "Eri", "to": "Goblin", "what": "Lay on Hands", "n": 5, "at": Time.get_unix_time_from_system()})
		mv._area_landed()
		eq("Cure Wounds blooms on Gwark, Lay on Hands on the goblin, the + tap nothing", mv._bursts.map(func(b): return [b.fx, b.at]),
			[["healing_bloom", Vector2(float(me_tk.c), float(me_tk.r)) + Vector2(0.5, 0.5)], ["life_stream", Vector2(float(gob.c), float(gob.r)) + Vector2(0.5, 0.5)]])
		# Wild Shape (the user, 2026-12-09): the form picked → the swirl → the token becomes the beast;
		# the form lost → the swirl again → their own token. A line from the druid's device, any time.
		mv._bursts = []
		net.ch = ch
		net._shape_sent = null
		net._shape_at = 0
		net._shape_tick()
		var shape_lines := func(): return net.combat_log.filter(func(e): return str(e.get("k", "")) == "fx" and e.has("shape"))
		eq("in their own shape on joining: no line", shape_lines.call().size(), 0)
		var own_pic = mv._token_pic(me_tk)
		Play.take_shape(ch, "brown-bear", "Brown Bear", 34)
		net._shape_at = 0
		net._shape_tick()
		eq("the bear taken: a shape line", shape_lines.call().map(func(e): return [e.shape, e.was, e.still]), [["brown-bear", "", false]])
		mv._area_landed()
		eq("the swirl plays on Gwark", mv._bursts.map(func(b): return [b.fx, b.get("tid", "")]), [["morph_swirl", str(me_tk.get("id", ""))]])
		eq("while it rises: still Gwark's own picture", mv._token_pic(me_tk) == own_pic, true)
		await create_timer(1.0).timeout
		eq("then the bear's", mv._token_pic(me_tk) == load("res://ui/map_view.gd").monster_pic("brown-bear"), true)
		# The phone's picture (ui/map_still.gd): the bear on Gwark there too (the review, 2026-12-09).
		var still = load("res://ui/map_still.gd").new()
		still.toks = [me_tk]
		eq("the phone's picture: the bear on Gwark", still._pic_of(me_tk, net) == load("res://ui/map_view.gd").monster_pic("brown-bear"), true)
		eq("another screen reads the bear from the line, out of a fight too", net.shape_of(net.device_id()), "brown-bear")
		net._shape_at = 0
		net._shape_tick()
		eq("no change: no new line", shape_lines.call().size(), 1)
		var swirls := func(): return mv._bursts.filter(func(b): return b.has("shape_from")).size()
		var before: int = swirls.call()  # (the first one, or none: on a busy computer it's over by now)
		Play.damage(ch, 40)
		net._shape_at = 0
		net._shape_tick()
		eq("the bear's HP gone: the shape lost, a line back", shape_lines.call().map(func(e): return [e.shape, e.was]), [["brown-bear", ""], ["", "brown-bear"]])
		mv._area_landed()
		eq("the swirl again", swirls.call() - before, 1)
		still._token_fx(shape_lines.call()[-1], net)
		eq("the phone: the swirl, and the bear while it rises", [still._flashes.size(), still._pic_of(me_tk, net) == load("res://ui/map_view.gd").monster_pic("brown-bear")], [1, true])
		await create_timer(1.0).timeout
		eq("then Gwark's initials", still._pic_of(me_tk, net), null)
		still.free()
		Play.heal(ch, 99)
		# No table (no Play together): the map plays the swirl itself (the review, 2026-12-09).
		mv._bursts = []
		net.role = ""
		mv._shape_watch()
		Play.take_shape(ch, "wolf", "Wolf", 11)
		mv._shape_watch()
		eq("no table: the swirl on your token, from your own shape", mv._bursts.map(func(b): return [b.fx, b.get("shape_from", "?")]), [["morph_swirl", ""]])
		Play.leave_shape(ch)
		net.role = "guest"
		mv._shape_watch()
		eq("at a table: the map waits for the table's line", mv._bursts.size(), 1)
		Play.leave_shape(ch)
		# Rings while a spell lasts (the user's pick D, 2026-12-09): a line from the player's device
		# when they change, read by every map: the spirits at 15 ft, the flames close round.
		var aura_lines := func(): return net.combat_log.filter(func(e): return str(e.get("k", "")) == "fx" and e.has("auras"))
		net._aura_sent = null
		net._aura_at = 0
		net._aura_tick()
		eq("no ring on joining: no line", aura_lines.call().size(), 0)
		Play.concentrate(ch, "Spirit Guardians")
		SrdSpells.start_later(ch, "Fire Shield")
		# Still asking to join: nothing said yet (the host wouldn't have it: the user's test, 2026-12-21,
		# Boston's Fire Shield on his phone only); once in, the line.
		var st0: String = net.status
		net.status = "Waiting for Beastly's table to let you in…"
		net._aura_at = 0
		net._aura_tick()
		eq("asking to join: no line yet", aura_lines.call().size(), 0)
		net.status = "At Beastly's table"
		net._aura_at = 0
		net._aura_tick()
		eq("Spirit Guardians and Fire Shield: a line", aura_lines.call().map(func(e): return e.auras.map(func(a): return [a.kind, a.feet, a.dt])),
			[[["spirits", 15, "radiant"], ["flames", 5, "fire"]]])
		eq("another screen reads them from the line", net.auras_of(net.device_id()).map(func(a): return a.name), ["Spirit Guardians", "Fire Shield"])
		eq("not an effect that plays once", SFX0.token_effects(aura_lines.call()[0], mv._tokens(), net.device_id()), [])
		mv._canvas.queue_redraw()
		await frames(2)
		eq("the map beside the sheet: two rings on Gwark", mv._aura_rects.size(), 2)
		var sqx: float = mv._grid()[1].x * mv._scale
		var spr = mv._aura_rects.get("%s|Spirit Guardians" % str(me_tk.get("id", "")))
		if spr is ColorRect:
			eq("the spirits' square: 3.5 squares out each way, and a little room", snappedf(spr.size.x / sqx, 0.01), snappedf(3.5 * 2.0 * 1.12, 0.01))
		var still2 = load("res://ui/map_still.gd").new()
		still2.toks = [me_tk]
		root.add_child(still2)
		still2._draw_auras()
		eq("the phone's picture: both rings, under the tokens", [still2._aura_rects.size(), still2._aura_rects.values().all(func(r): return r.show_behind_parent)], [2, true])
		await frames(1)
		still2.free()
		Play.end_concentration(ch)
		SrdSpells.end_later(ch, "Fire Shield")
		net._aura_at = 0
		net._aura_tick()
		eq("ended: an empty line", aura_lines.call()[-1].auras, [])
		net.status = st0
		mv._canvas.queue_redraw()
		await frames(2)
		eq("the rings gone", mv._aura_rects.size(), 0)
		# A summoned weapon (the user's pick B, 2026-12-09): "the player assigns it a target every
		# turn and it tries to go to the target within it's range and tries to attack".
		eq("how far each moves; Spiritual Weapon adds the modifier, Arcane Hand's fist doesn't",
			[SrdSpells.summon_move(SrdSpells.find("Spiritual Weapon", "2014")), SrdSpells.summon_move(SrdSpells.find("Arcane Sword", "2024")),
			SrdSpells.summon_move(SrdSpells.find("Arcane Hand", "2014")), SrdSpells.adds_mod(SrdSpells.find("Spiritual Weapon", "2014")),
			SrdSpells.adds_mod(SrdSpells.find("Arcane Hand", "2014"))], [20, 30, 60, true, false])
		eq("beside a goblin: the free square nearest you", Fight.beside(Rect2i(14, 8, 1, 1), Vector2i(12, 12), [Rect2i(14, 8, 1, 1)], 30, 20), Vector2i(13, 9))
		net.role = "host"
		net.dm = "q"
		var dm_peer := {"state": "in", "device": "q", "out": [], "name": "Morrow", "char": ""}
		net.peers = {77: dm_peer}
		seed(7)
		var swp: Dictionary = SrdSpells.find("Spiritual Weapon", "2014")
		swp["prepared"] = true
		swp["uses"] = {"max": 3, "used": 0}
		ch.spells.append(swp)
		sh.rebuild()
		await frames(2)
		_fresh_turn()  # each spell on a turn of its own (the turn lock: one action a turn)
		net.lock_off = true  # the summon's own steps, cast on the Goblin's turn as before the turn lock
		sh._cast(ch.spells.size() - 1, -1)
		await frames(6)
		var mine_w := func(): return net.table_tokens().filter(func(x): return str(x.get("of", "")) == net.device_id())
		var wt: Array = mine_w.call()
		eq("cast: its token on the map, in your colour", [wt.size(), str(wt[0].get("name", "")) if wt.size() else "", str(wt[0].get("color", "")) if wt.size() else ""],
			[1, "Spiritual Weapon", str(me_tk.get("color", ""))])
		if wt.size():
			eq("beside you (nobody aimed at)", TargetPick.gap(wt[0], me_tk), 1)
			eq("no turn of its own, not a target, not a monster's either", [Fight.start(net.table_tokens(), "h").list.any(func(e): return str(e.id) == str(wt[0].id)), TargetPick._monster(wt[0])], [false, false])
		eq("on the status row: Move and attack", sh.status_list().map(func(x): return str(x.name)).has("Spiritual Weapon: move and attack"), true)
		sh._summon_info("Spiritual Weapon")
		await frames(2)
		eq("its card", [_texts(root).has("Move and attack"), _texts(root).has("It's over")], [true, true])
		_tap_text(root, "Not now")
		await frames(2)
		# Its turn: the goblin picked, it walks within 5 ft of it and attacks; the hit goes to the DM.
		var g1: Dictionary = {}
		for x in net.table_tokens():
			if str(x.get("id", "")) == "g1":
				g1 = x
		g1["c"] = int(wt[0].c) + 4 if wt.size() else 16
		g1["r"] = int(wt[0].r) if wt.size() else 12
		sh.summon_turn("Spiritual Weapon")
		await frames(3)
		eq("who does it go for? (from its square)", _texts(root).has("Who does it go for?"), true)
		_tap_text(root, "Goblin")
		await create_timer(1.6).timeout
		wt = mine_w.call()
		if wt.size():
			eq("it walked within 5 ft of the goblin", TargetPick.gap(wt[0], g1), 1)
			# Its mark on who it's going for, on every map (the review, 2026-12-09: no sign of it).
			eq("going for the goblin: its mark", str(wt[0].get("target", "")), "g1")
			net.summon_walk(str(wt[0].id), [], str(wt[0].id))
			eq("not at itself", str(wt[0].get("target", "")), "")
			net.summon_walk(str(wt[0].id), [], "g1")
			eq("no step to take: the mark all the same", str(wt[0].get("target", "")), "g1")
			# The DM's card for it: whose it is and who it's going for, and Remove; not a plain
			# token's "No stat block" and hit points to type.
			var card: Control = load("res://ui/dm_card.gd").summon(mv, wt[0], LineEdit.new(), null)
			root.add_child(card)
			await frames(1)
			var cw: Array = _texts(card)
			eq("the DM's card: whose, attacking, Remove; no hit points", [cw.has("%s's spell, not a creature of yours" % str(me_tk.get("name", ""))), cw.has("Attacking: " + str(g1.get("name", ""))),
				cw.has("Remove"), cw.any(func(x): return str(x).contains("HIT POINTS") or str(x).contains("stat block"))], [true, true, true, false])
			card.free()
		var sent := []
		var buf := PackedByteArray()
		for b in dm_peer.out:
			buf.append_array(b)
		for line in buf.get_string_from_utf8().split("\n", false):
			var msg = JSON.parse_string(line)
			if msg is Dictionary and msg.get("m") is Dictionary and str(msg.m.get("t", "")) == "attack":
				sent.append(msg.m.r)
		var missed: bool = _texts(root).has("A miss, no damage.")
		print("     sent to the DM: ", sent.map(func(a): return "%s → %s: %d %s, roll %d" % [a.attack, a.to, a.dmg, a.type, a.get("roll", -1)]), " missed: ", missed)
		eq("its attack to the DM (or a natural 1)", missed or sent.any(func(a): return str(a.attack) == "Spiritual Weapon" and str(a.to_id) == "g1" and int(a.dmg) > 0), true)
		# Too far: it goes as far as it can, nothing rolled.
		g1["c"] = int(wt[0].c) + 12 if wt.size() else 28
		var n_sent: int = dm_peer.out.size()
		sh.summon_turn("Spiritual Weapon")
		await frames(3)
		eq("greyed past 20 ft + 5", _texts(root).has("Greyed: farther than it can go and still hit (20 ft, then 5 ft). Picked anyway, it goes as far as it can."), true)
		_tap_text(root, "Goblin")
		await create_timer(1.2).timeout
		wt = mine_w.call()
		if wt.size():
			eq("4 squares nearer, out of reach: nothing rolled", [TargetPick.gap(wt[0], g1), dm_peer.out.size() == n_sent or not dm_peer.out.slice(n_sent).any(func(b): return b.get_string_from_utf8().contains("attack"))], [8, true])
		# The attack on every map (ui/fx/attack_fx.gd, the user's pick B, 2026-12-09): the DM's device
		# says hit, miss or save in a line; a player's from their token, a monster's from its own.
		var fx_lines := func(): return net.combat_log.filter(func(e): return str(e.get("k", "")) == "fx" and str(e.get("fx", "")) == "attack")
		var nfx: int = fx_lines.call().size()
		load("res://ui/hit_card.gd").attack_fx_line(net, {"attack": "Longbow", "type": "piercing", "dev": net.device_id()}, "g1", "hit")
		var fl: Array = fx_lines.call()
		eq("a player's attack: a line from their token to the goblin", [fl.size() - nfx, str(fl[-1].get("from_id", "")) if fl.size() else "", str(fl[-1].get("to_id", "")) if fl.size() else "", str(fl[-1].get("how", "")) if fl.size() else ""],
			[1, str(me_tk.get("id", "")), "g1", "hit"])
		load("res://ui/hit_card.gd").attack_fx_line(net, {"attack": "Spirit Guardians", "type": "radiant", "dev": net.device_id(), "nofx": true}, "g1", "hit")
		eq("a later spell's burn: no line (nothing flies from the caster)", fx_lines.call().size() - nfx, 1)
		mv._area_landed()
		eq("the map beside the sheet plays it: an arrow", mv._swings.map(func(p): return str(p.kind)).has("arrow"), true)
		g1["target"] = str(me_tk.get("id", ""))
		load("res://ui/dm_card.gd").monster_fx(mv, g1, {"name": "Scimitar", "dmg": [{"dice": "1d6+2", "type": "slashing"}]}, "miss", false)
		fl = fx_lines.call()
		eq("a monster's attack: from the goblin to who it attacks, missing", [str(fl[-1].get("from_id", "")), str(fl[-1].get("to_id", "")), str(fl[-1].get("attack", "")), str(fl[-1].get("how", ""))],
			["g1", str(me_tk.get("id", "")), "Scimitar", "miss"])
		var still3 = load("res://ui/map_still.gd").new()
		still3.toks = [me_tk, g1]
		root.add_child(still3)
		still3._token_fx(fl[-1], net)
		eq("the phone's map plays it too", still3._swings.size(), 1)
		await frames(1)
		still3.free()
		g1.erase("target")
		SrdSpells.end_summon(ch, "Spiritual Weapon")
		net._summon_at = 0
		net._summon_tick()
		eq("It's over: its token goes", mine_w.call().size(), 0)
		ch.spells.remove_at(ch.spells.size() - 1)
		sh.rebuild()
		net.role = "guest"
		net.dm = ""
		net.peers = {}
	# The looks: every spell's look exists and compiles to a shader; cones, lines and cubes have theirs.
	var SFX = load("res://ui/fx/spell_fx.gd")
	var missing := []
	for nm in SFX.BY_NAME:
		if SFX.shader(str(SFX.BY_NAME[nm])) == null:
			missing.append(nm)
	eq("every named spell's look has a shader", missing, [])
	eq("Burning Hands, Lightning Bolt, Thunderwave, a cold cone, Fireball", [SFX.pick("Burning Hands", "fire", "cone"), SFX.pick("Lightning Bolt", "lightning", "line"),
		SFX.pick("Thunderwave", "thunder", "cube"), SFX.pick("Frost Fan", "cold", "cone"), SFX.pick("Fireball", "fire")], ["fire_wave", "arc_bolts", "shock_ripple", "frost_crystals", "fire_ball"])
	eq("colours: the damage type's, else the look's own", [SFX.ramp_key("fire_ball", "cold"), SFX.ramp_key("starlight_vortex", ""), SFX.ramp_key("shock_ripple", "bludgeoning")], ["cold", "force", "thunder"])
	var cone := {"shape": "cone", "size": 30, "at": Vector2(4, 4), "dir": Vector2(0, -1)}
	var mat: ShaderMaterial = SFX.material("frost_crystals", "cold", cone)
	eq("a cone's material: shape 1, pointing up", [mat.get_shader_parameter("shape"), mat.get_shader_parameter("dir")], [1, Vector2(0, -1)])
	var rr: Rect2 = SFX.rect_for(cone, 5, func(q): return q * 10.0, 10.0)
	eq("a cone's square: 2.4 × its length, on its point of origin", [rr.get_center(), rr.size.x], [Vector2(40, 40), 144.0])
	var cube := {"shape": "cube", "size": 15, "box": Rect2(2, 2, 3, 3)}
	rr = SFX.rect_for(cube, 5, func(q): return q * 10.0, 10.0)
	eq("a cube's: on its middle, its sides at 1", [rr.get_center(), rr.size.x], [Vector2(35, 35), 36.0])
	# The looks prepared a few per frame when a map opens (ui/fx/spell_fx.gd warm_up).
	eq("every look prepared by now", SFX.warmed(), true)
	print("%d failed" % fails)
	quit(1 if fails else 0)

# A new turn: the turn lock (core/table_net.gd act_block) lets one action spell a turn.
func _fresh_turn() -> void:
	var n = root.get_node_or_null("TableNet")
	if n != null:
		n.turn = {}
