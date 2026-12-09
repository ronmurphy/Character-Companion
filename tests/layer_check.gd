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
	ok("pictures: its own, else a near one stands in (a dragon's other age, a werewolf's wolf), else none",
		pic.call("goblin") == "goblin.png" and pic.call("adult-red-dragon") == "young-red-dragon.png" and pic.call("werewolf-wolf") == "wolf.png"
		and pic.call("swarm-of-rats") == "rat.png" and pic.call("adult-blue-dragon") == "" and pic.call("plain") == "",
		[pic.call("adult-red-dragon"), pic.call("werewolf-wolf"), pic.call("adult-blue-dragon")])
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
	quit(failed)
