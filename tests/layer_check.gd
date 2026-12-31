# Raise / Lower on the map card: a tap moves a token past the next one it overlaps (skipping
# tokens far away), a hold sends it to the very top or bottom.
# godot --headless --path . -s res://tests/layer_check.gd -- OUT_DIR
extends SceneTree

const MapView := preload("res://ui/map_view.gd")
const Themes := preload("res://ui/themes.gd")

var failed := 0

func ok(name: String, cond: bool, got = null) -> void:
	print(("PASS " if cond else "FAIL ") + name + ("" if cond else "  got: " + str(got)))
	if not cond:
		failed += 1

func _initialize() -> void:
	var out: String = OS.get_cmdline_user_args()[0]
	var img := Image.create(400, 400, false, Image.FORMAT_RGB8)
	img.save_png(out.path_join("m.png"))
	var rec := {"map": out.path_join("m.png"), "grid": {"across": 40, "down": 40}, "tokens": [
		{"name": "giant", "c": 5, "r": 5, "size": "Huge"},
		{"name": "far", "c": 20, "r": 20},
		{"name": "hound1", "c": 6, "r": 8},
		{"name": "far2", "c": 30, "r": 1},
		{"name": "hound2", "c": 7, "r": 7}]}
	var mv = MapView.new().setup({"maps": [rec]}, Themes.get_theme("obsidian"))
	root.add_child(mv)
	await process_frame
	var names := func(): return rec.tokens.map(func(x): return x.name)
	mv._sel = 0
	mv._layer(1)
	ok("Raise skips the far token, goes over hound1", names.call() == ["far", "hound1", "giant", "far2", "hound2"], names.call())
	ok("the giant stays selected", mv._sel == 2, mv._sel)
	mv._layer(1)
	ok("Raise again: over hound2, skipping far2", names.call() == ["far", "hound1", "far2", "hound2", "giant"], names.call())
	mv._layer(1)
	ok("on top already: nothing moves, a note says so", names.call() == ["far", "hound1", "far2", "hound2", "giant"] and mv._status.begins_with("Already on top"), [names.call(), mv._status])
	ok("on top: Raise dimmed, Lower not", not mv._can_layer(1) and mv._can_layer(-1))
	mv._layer(-1, true)
	ok("held Lower: under everything it touches", names.call() == ["far", "giant", "hound1", "far2", "hound2"], names.call())
	ok("at the bottom: Lower dimmed", not mv._can_layer(-1) and mv._can_layer(1))
	mv._sel = 0
	ok("a token touching nothing: both dimmed", not mv._can_layer(1) and not mv._can_layer(-1))
	mv._sel = 2
	mv._layer(1, true)
	ok("held Raise: hound1 to the top of what it touches", names.call() == ["far", "giant", "far2", "hound2", "hound1"], names.call())
	# The Target list's distances (squares between edges) and reach.
	var DmCard = load("res://ui/dm_card.gd")
	var giant := {"c": 6, "r": 5, "size": "Huge"}
	ok("beside a Huge giant: 1 square", DmCard.gap(giant, {"c": 9, "r": 5}, mv) == 1)
	ok("diagonal counts as 1", DmCard.gap(giant, {"c": 9, "r": 8}, mv) == 1)
	ok("5 squares below", DmCard.gap(giant, {"c": 4, "r": 12}, mv) == 5)
	ok("hill giant reach 10 ft. = 2", DmCard.reach_squares(load("res://core/monsters.gd").stats("hill-giant")) == 2)
	ok("a goblin's 5 ft. = 1", DmCard.reach_squares(load("res://core/monsters.gd").stats("goblin")) == 1)
	# A monster down at 0 HP: targets on it clear, a player's at 0 HP stay.
	var toks: Array = [
		{"id": "gob", "name": "Goblin", "art": "goblin", "hp": 3, "hp_max": 7, "target": "sela", "c": 1, "r": 1},
		{"id": "sela", "name": "Sela", "owner": "dev1", "hp": 4, "hp_max": 31, "target": "gob", "c": 2, "r": 1},
		{"id": "gw", "name": "Snag", "me": true, "target": "gob", "c": 3, "r": 1},
		{"id": "gob2", "name": "Goblin 2", "art": "goblin", "hp": 7, "hp_max": 7, "target": "sela", "c": 4, "r": 1}]
	rec.tokens = toks
	DmCard.set_hp(mv, toks[0], 1)
	ok("a goblin hurt but up: targets stay", toks[1].target == "gob" and toks[0].target == "sela")
	DmCard.set_hp(mv, toks[0], -5)
	ok("goblin at 0 HP: nobody targets it", toks[1].target == "" and toks[2].target == "", toks)
	ok("goblin at 0 HP targets nobody", toks[0].target == "" and toks[0].hp == 0)
	ok("the other goblin keeps its target", toks[3].target == "sela")
	toks[1].target = "gob2"
	DmCard.set_hp(mv, toks[1], 0)
	ok("a player at 0 HP: targets on them and theirs stay", toks[3].target == "sela" and toks[1].target == "gob2", toks)
	# Back up (healed, or a mistake fixed): its arrows come back, unless one was aimed elsewhere since.
	DmCard.set_hp(mv, toks[0], 2)
	ok("goblin back up: its target and Snag's come back, Sela's new one stays", toks[0].target == "sela" and toks[2].target == "gob" and toks[1].target == "gob2" and not toks[0].has("aims_was"), toks)
	# A plain token with no stat block (the user, 2026-12-08: the DM fills it in, a stat block
	# preferred): its name searched, the stat block picked gives its HP, its name and colour stay.
	var pic := func(k): return MapView.monster_pic(k).resource_path.get_file() if MapView.monster_pic(k) != null else ""
	# Every SRD creature has its own picture since the sheets 09 to 11 (2026-12-09); the stand-ins stay
	# for creatures without one (a pack's), so they're checked by name.
	ok("pictures: its own (every SRD creature), else none",
		pic.call("goblin") == "goblin.png" and pic.call("adult-red-dragon") == "adult-red-dragon.png" and pic.call("werewolf-wolf") == "werewolf-wolf.png"
		and pic.call("tarrasque") == "tarrasque.png" and pic.call("plain") == "",
		[pic.call("adult-red-dragon"), pic.call("werewolf-wolf"), pic.call("tarrasque")])
	ok("stand-ins: a dragon's other age, a werewolf's wolf, a swarm's one creature; none for a colour with no picture",
		MapView._stand_in("adult-red-dragon") == "young-red-dragon" and MapView._stand_in("werewolf-wolf") == "wolf"
		and MapView._stand_in("swarm-of-rats") == "rat" and MapView._stand_in("adult-shadow-dragon") == "" and MapView._stand_in("plain") == "",
		[MapView._stand_in("adult-red-dragon"), MapView._stand_in("werewolf-wolf"), MapView._stand_in("adult-shadow-dragon")])
	ok("a plain token's search: \"Owl 2\" → owl", MapView.search_word("Owl 2") == "owl" and MapView.search_word("Bandit Captain") == "bandit captain")
	var owl := {"id": "ow", "name": "Owl 2", "color": "#9b5fd0", "c": 3, "r": 3, "hp": 1, "hp_max": 1}
	rec.tokens.append(owl)
	mv._give_stats("ow", "owl")
	var owl_hp := int(load("res://core/monsters.gd").stats("owl").get("hp", -1))
	ok("the Owl stat block: its HP, art; name and colour kept", owl.art == "owl" and int(owl.hp_max) == owl_hp and int(owl.hp) == owl_hp and owl.name == "Owl 2" and owl.color == "#9b5fd0", owl)
	var bear := {"id": "bb", "name": "Bear", "c": 9, "r": 9, "hp": 6, "hp_max": 10, "hp_set": true}
	rec.tokens.append(bear)
	mv._give_stats("bb", "brown-bear")
	ok("HP typed then a stat block: the damage taken stays taken", int(bear.hp) == int(bear.hp_max) - 4 and int(bear.hp_max) > 10, bear)
	# Advantage and disadvantage on the monster's card (A of mockups/shots/app/attack-conditions-options.png):
	# from the target's conditions (their sheet, the fight), the distance, Pack Tactics, a player next
	# to an archer; the DM's own pick stays while the target does.
	var net = load("res://core/table_net.gd").get_net(self)
	net.role = "guest"  # the DM at someone else's table (a host's map benches players who aren't in)
	net._dm = net.device_id()
	var eri := {"identity": {"name": "Eri"}, "classes": [{"name": "Wizard", "level": 5}], "abilities": {"dex": {"base": 14}, "con": {"base": 12}},
		"hp": {"base": 27}, "state": {"conditions": [{"name": "Prone", "level": null}]}}
	net.sheets["dev1"] = eri
	var gstat: Dictionary = load("res://core/monsters.gd").stats("goblin")
	var wstat: Dictionary = load("res://core/monsters.gd").stats("wolf")
	var scim: Dictionary = gstat.actions.filter(func(x): return str(x.name) == "Scimitar")[0]
	var bow: Dictionary = gstat.actions.filter(func(x): return str(x.name) == "Shortbow")[0]
	var bite: Dictionary = wstat.actions.filter(func(x): return str(x.name) == "Bite")[0]
	var gob := {"id": "g1", "name": "Goblin", "art": "goblin", "hp": 7, "hp_max": 7, "target": "eri", "c": 10, "r": 10}
	var eri_t := {"id": "eri", "name": "Eri", "owner": "dev1", "c": 14, "r": 10}
	var w1 := {"id": "w1", "name": "Wolf", "art": "wolf", "hp": 11, "hp_max": 11, "target": "eri", "c": 13, "r": 10}
	var w2 := {"id": "w2", "name": "Wolf 2", "art": "wolf", "hp": 11, "hp_max": 11, "target": "eri", "c": 15, "r": 10}
	rec.tokens = [gob, eri_t]
	var st := {"target": "Eri", "lines": [], "typing": -1}
	var r_bow: Dictionary = DmCard.adv_rules(mv, gob, gstat, bow)
	var r_scim: Dictionary = DmCard.adv_rules(mv, gob, gstat, scim)
	ok("prone Eri 4 squares off: the shortbow has disadvantage", int(r_bow.mode) == -1 and str(r_bow.dis) == "[\"Eri is prone, more than 5 ft. away\"]", r_bow)
	ok("the scimitar walks up first: advantage", int(r_scim.mode) == 1 and int(r_scim.far) == 4, r_scim)
	var box: Control = DmCard._adv_box(mv, gob, gstat, gstat.actions, st)
	# The turn order's narrow box: nothing left behind (its row made, then replaced by a wrapping one,
	# stayed until the app closed: the laptop's console, 2026-12-21).
	var orphans := Node.get_orphan_node_ids().size()
	var cbox: Control = DmCard._adv_box(mv, gob, gstat, gstat.actions, st, true)
	ok("the turn order's advantage box: made", cbox != null)
	if cbox != null:
		cbox.free()
	ok("…nothing left behind", Node.get_orphan_node_ids().size() == orphans, Node.get_orphan_node_ids().size() - orphans)
	# The same with the laptop's console of 2026-12-30: "60 RIDs of type CanvasItem were leaked", a round icon for each
	# row that shows none (a Multiattack), and the Send row of a hit on nobody's sheet, at each redraw of the card.
	var bstat: Dictionary = load("res://core/monsters.gd").stats("brown-bear")
	var multi: Array = bstat.actions.filter(func(x): return str(x.name) == "Multiattack")
	orphans = Node.get_orphan_node_ids().size()
	var mrow: Control = DmCard._attack_row(mv, gob, bstat, multi[0], 0, {"target": "Eri", "lines": [], "typing": -1}) if multi.size() else null
	ok("a Multiattack's row: made", mrow != null)
	if mrow != null:
		mrow.free()
	ok("…nothing left behind", Node.get_orphan_node_ids().size() == orphans, Node.get_orphan_node_ids().size() - orphans)
	var srow: Control = DmCard._send_row(mv, gob, {"target": "Wolf", "send": {"dmg": 5, "to": "Wolf", "to_dev": "", "to_id": "w1", "attack": "Scimitar", "type": "slashing"}})
	if srow != null:
		srow.free()
	ok("a hit on a token with no sheet, nothing to send: nothing left behind", Node.get_orphan_node_ids().size() == orphans, Node.get_orphan_node_ids().size() - orphans)
	var texts: Array = box.find_children("*", "Label", true, false).map(func(x): return x.text) if box != null else []
	ok("the box: the facts, each attack's way, no switch picked", box.find_children("Adv_*", "", true, false).all(func(c): return c.get_meta("on") == false) and "Eri is prone, 4 squares away" in texts and "Scimitar: advantage (Eri is prone, within 5 ft.)" in texts
		and "Shortbow: disadvantage (Eri is prone, more than 5 ft. away)" in texts, texts)
	var lines: Array = DmCard._roll(gstat, bow, mv, st, gob)
	var hl: Array = lines.filter(func(l): return str(l[0]).begins_with("Hit: "))
	var why_at: int = lines.map(func(l): return str(l[0])).find("Disadvantage: Eri is prone, more than 5 ft. away.")
	ok("Roll: two d20s, disadvantage, the reason under it", hl.size() == 1 and str(hl[0][0]).contains("disadvantage: ") and why_at == lines.find(hl[0]) + 1, lines)
	# MISS or HIT said plainly, big, before the dice (Gabe, game night 2026-12-18; the user's pick B, 2026-12-19).
	var wl: Array = lines.filter(func(l): return l.size() > 3 and l[3] is Dictionary)
	ok("…a word, when there is one, comes just before the dice", wl.is_empty() or (wl.size() == 1 and lines.find(wl[0]) == lines.find(hl[0]) - 1), lines)
	var words := func(d: int, tot: int, ac, crit: bool, miss: bool) -> Array:
		var w: Array = DmCard.hit_word(mv.t, d, tot, ac, crit, miss, "Mira")
		return [str(w[0]), str(w[3].after)] if w.size() > 3 else []
	var got_w := [words.call(7, 11, 16, false, true), words.call(15, 19, 16, false, false), words.call(20, 24, 16, true, false), words.call(1, 5, 16, false, true), words.call(12, 16, null, false, false), words.call(1, 5, null, false, true)]
	ok("the word: MISS / HIT against her AC, CRITICAL HIT on a 20, MISS on a 1, none with no AC known",
		got_w == [["MISS", "11 vs Mira's AC 16"], ["HIT", "19 vs Mira's AC 16"], ["CRITICAL HIT", "natural 20"], ["MISS", "natural 1"], [], ["MISS", "natural 1"]], got_w)
	# The DM's own pick: Advantage for all (Faerie Fire), until the target changes.
	st["adv_dm"] = 1
	st["adv_on"] = "eri"
	ok("the DM's pick wins, said as theirs", int(DmCard.adv_for(mv, gob, gstat, bow, st).mode) == 1 and DmCard.adv_said(DmCard.adv_for(mv, gob, gstat, bow, st)).begins_with("Your call: advantage."))
	gob.target = "w1"
	ok("another target: the pick is forgotten", DmCard._adv_dm(gob, st) == DmCard.NO_PICK)
	gob.target = "eri"
	st.erase("adv_dm")
	# Not prone, an archer with Eri next to it: disadvantage at range, the scimitar plain.
	eri.state.conditions = []
	eri_t.c = 11
	ok("a player next to the archer: the bow at disadvantage", int(DmCard.adv_rules(mv, gob, gstat, bow).mode) == -1 and int(DmCard.adv_rules(mv, gob, gstat, scim).mode) == 0,
		[DmCard.adv_rules(mv, gob, gstat, bow), DmCard.adv_rules(mv, gob, gstat, scim)])
	eri_t.c = 27  # 17 squares, 85 ft.: past the shortbow's 80 ft.
	var r_far: Dictionary = DmCard.adv_rules(mv, gob, gstat, bow)
	ok("past its normal range: disadvantage, said", int(r_far.mode) == -1 and "Eri is more than 80 ft. away (long range)" in r_far.dis, r_far)
	eri_t.c = 26
	ok("16 squares (80 ft.): no long range", int(DmCard.adv_rules(mv, gob, gstat, bow).mode) == 0, DmCard.adv_rules(mv, gob, gstat, bow))
	# Eri's worn items (core/item_rules.gd against_you): a Cloak of Displacement's disadvantage (off
	# after a hit until her turn), an Arrow-Catching Shield's +2 AC against ranged attacks, Adamantine.
	eri_t.c = 13
	eri["items"] = [{"id": "c1", "name": "Cloak of Displacement", "equipped": true, "requiresAttunement": true, "attuned": true},
		{"id": "s1", "name": "Arrow-Catching Shield", "equipped": true, "requiresAttunement": true, "attuned": true, "armor": {"type": "shield", "ac": 2}},
		{"id": "a1", "name": "Adamantine Armor (Plate)", "equipped": true, "armor": {"type": "heavy", "ac": 18}}]
	var r_cl: Dictionary = DmCard.adv_rules(mv, gob, gstat, bow)
	ok("Eri's cloak: disadvantage; her shield +2 against the bow; Adamantine: no critical", int(r_cl.mode) == -1 and "Eri's Cloak of Displacement" in r_cl.dis
		and int(r_cl.ac_plus) == 2 and str(r_cl.no_crit) == "Adamantine Armor (Plate)" and int(DmCard._ac_for({"ac": 15}, DmCard.adv_for(mv, gob, gstat, bow, st)).ac) == 17, r_cl)
	ok("the scimitar (melee): no +2", int(DmCard.adv_rules(mv, gob, gstat, scim).ac_plus) == 0)
	eri.state["displacedOff"] = true
	ok("hit since her turn: the cloak is off", not ("Eri's Cloak of Displacement" in DmCard.adv_rules(mv, gob, gstat, bow).dis), DmCard.adv_rules(mv, gob, gstat, bow))
	eri.state.erase("displacedOff")
	eri.erase("items")
	eri_t.c = 11
	box = DmCard._adv_box(mv, gob, gstat, [scim], st)
	ok("nothing to say: only the plain switch, Normal picked", box != null and box.get_node_or_null("Adv_0") != null and box.find_children("AdvBox", "", true, false).is_empty())
	# Pack Tactics: another wolf next to Eri.
	rec.tokens = [w1, eri_t, w2]
	eri_t.c = 14
	var r_bite: Dictionary = DmCard.adv_rules(mv, w1, wstat, bite)
	ok("Pack Tactics: Wolf 2 next to Eri", int(r_bite.mode) == 1 and "Pack Tactics: Wolf 2 is next to Eri" in r_bite.adv, r_bite)
	w2.hp = 0
	ok("not with Wolf 2 down", int(DmCard.adv_rules(mv, w1, wstat, bite).mode) == 0)
	# Down at 0 HP: unconscious, a hit within 5 ft. a critical.
	eri["hp"] = {"base": 27}
	eri.state["damage"] = 999
	var r_down: Dictionary = DmCard.adv_rules(mv, w1, wstat, bite)
	ok("Eri at 0 HP: advantage, and a hit is a critical", int(r_down.mode) == 1 and r_down.crit == true, r_down)
	# A 2024 table (SRD 5.2): the gorgon's card has its bonus action's Trample to roll; a goblin
	# warrior's scimitar rolls its 1d6 + 2 only (the 1d4 is on Advantage, left to the DM).
	var Ed = load("res://core/edition.gd")
	Ed.lock = "2024"
	var gor := {"id": "gor", "name": "Gorgon", "art": "gorgon", "hp": 114, "hp_max": 114, "c": 30, "r": 30}
	rec.tokens = [gor]
	var card: Control = DmCard.build(mv, gor, LineEdit.new(), Control.new(), Control.new())
	var said := card.find_children("", "Label", true, false).map(func(l): return l.text)
	ok("2024 gorgon: Trample (bonus action) to roll, with its DC", "Trample (bonus action)" in said and said.any(func(s): return s.begins_with("DC 16 DEX")), said)
	var gws: Dictionary = load("res://core/monsters.gd").stats("goblin-warrior")
	var gw_lines: Array = DmCard._roll(gws, gws.actions[0], mv, DmCard._state(mv, gor))
	var dmg_line: String = str(gw_lines.filter(func(l): return str(l[0]).begins_with("Damage: "))[0][0])
	ok("2024 goblin warrior's scimitar: one damage roll, 1d6 + 2", dmg_line.count(" slashing") == 1 and not dmg_line.contains("1d4"), gw_lines)
	# Its in-app tags (never in the stat block's text): with Advantage the 1d4 comes too; a swarm
	# at half its HP or less rolls its smaller damage instead; a charge waits for the DM.
	var with_adv: Array = DmCard.dmg_now(mv, {}, gws, gws.actions[0], {}, 1)
	ok("with Advantage: 1d6 + 2, then 1d4 (Advantage)", with_adv.map(func(d): return "%s %s" % [d.dice, d.why]) == ["1d6+2 ", "1d4 Advantage"], with_adv)
	var bats: Dictionary = load("res://core/monsters.gd").stats("swarm-of-bats")
	ok("a swarm of bats: 2d4 whole, 1d4 once Bloodied", [DmCard.dmg_now(mv, {"hp": 22, "hp_max": 22}, bats, bats.actions[0], {})[0].dice,
		DmCard.dmg_now(mv, {"hp": 11, "hp_max": 22}, bats, bats.actions[0], {})[0].dice] == ["2d4", "1d4"])
	var boar: Dictionary = load("res://core/monsters.gd").stats("boar")
	ok("a boar's charge isn't added by itself", DmCard.dmg_now(mv, {}, boar, boar.actions[0], {}, 1).size() == 1)
	ok("the tags stay out of the stat block's words", not str(gws.actions[0].desc).contains("in_app") and gws.actions[0].has("in_app"))
	# The year switch and the swap (the user's idea and picks A, 2026-12-12): a 2024 table with
	# Friday's 2014 monsters on the map.
	var Mon = load("res://core/monsters.gd")
	ok("counterparts: goblin ↔ goblin warrior, thug → tough, no 2024 orc",
		[Mon.counterpart("goblin", "2024"), Mon.counterpart("goblin-warrior", "2014"), Mon.counterpart("thug", "2024"), Mon.counterpart("orc", "2024")] == ["goblin-warrior", "goblin", "tough", ""])
	var g14 := {"id": "g1", "name": "Goblin", "art": "goblin", "ed": "2014", "hp": 4, "hp_max": 7, "c": 1, "r": 1}
	var o14 := {"id": "o1", "name": "Ogre", "art": "ogre", "ed": "2014", "hp": 30, "hp_max": 59, "c": 3, "r": 1, "conds": ["Prone"]}
	var orc := {"id": "x1", "name": "Orc", "art": "orc", "ed": "2014", "c": 6, "r": 1}
	var w24 := {"id": "w1", "name": "Wolf", "art": "wolf", "ed": "2024", "c": 8, "r": 1}
	var hero := {"id": "h1", "name": "Eri", "owner": "dev1", "c": 9, "r": 1}
	rec.tokens = [g14, o14, orc, w24, hero]
	var sl: Array = Mon.swap_list(rec.tokens, "2024")
	ok("to 2024: the goblin, the ogre and the orc (none), not the wolf or Eri", sl.map(func(e): return [e.tk.id, e.to]) == [["g1", "goblin-warrior"], ["o1", "ogre"], ["x1", ""]], sl.map(func(e): return [e.tk.id, e.to]))
	net.role = ""
	mv._kept_swap.clear()
	mv._check_table_year()
	var yes: Control = mv.find_child("SwapYes", true, false)
	ok("the table now plays 2024: the swap card asks, Swap 2", yes != null and yes.find_children("", "Label", true, false)[0].text == "Swap 2")
	for down in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = down
		yes.gui_input.emit(ev)
	ok("swapped: a goblin warrior at the same share (6 of 10), the 2024 ogre at 35 of 68 still Prone, the orc as it was",
		[g14.art, g14.ed, g14.hp, g14.hp_max, o14.ed, o14.hp, o14.hp_max, o14.conds, orc.art, orc.ed] == ["goblin-warrior", "2024", 6, 10, "2024", 35, 68, ["Prone"], "orc", "2014"],
		[g14, o14, orc])
	ok("then it says the orc stayed", mv.find_child("SwapOk", true, false) != null)
	mv._close_pop()
	await process_frame
	mv._check_table_year()
	ok("asked once per map and year", mv.find_child("SwapYes", true, false) == null)
	# The picker starts on the table's year; All shows both ogres, each with its year; a 2014 one
	# placed keeps 2014.
	var pk: Control = mv._build_picker()
	mv.add_child(pk)
	pk.get_meta("mode").call(false, "")
	var cells := func(key: String) -> Array:
		return pk.find_children("", "VBoxContainer", true, false).filter(func(c): return c.has_meta("key") and c.get_meta("key") == key)
	ok("2024 first: the goblin warrior shown, no 2014 goblin made yet", cells.call("goblin-warrior").size() == 1 and cells.call("goblin").is_empty())
	var sw: Control = pk.find_child("YearSwitch", true, false)
	mv._kept_swap["2014"] = ",".join(Mon.swap_list(rec.tokens, "2014").map(func(e): return str(e.tk.id)))  # not asked here
	for down in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = down
		sw.get_child(2).gui_input.emit(ev)
	var ogres: Array = cells.call("ogre")
	ok("All: an ogre of each year, side by side, both shown with their year",
		ogres.map(func(c): return [c.get_meta("year"), c.visible, (c.get_meta("tag") as Control).visible]) == [["2024", true, true], ["2014", true, true]] and ogres[1].get_index() == ogres[0].get_index() + 1,
		ogres.map(func(c): return [c.get_meta("year"), c.visible, c.get_index()]))
	mv._place_token("ogre", "2014")
	ok("a 2014 ogre placed at a 2024 table keeps 2014", str(rec.tokens[-1].get("ed", "")) == "2014" and int(Mon.of(rec.tokens[-1]).get("hp", 0)) == 59)
	pk.free()
	Ed.lock = ""
	card.free()
	net.role = ""
	net.sheets.clear()
	quit(failed)
