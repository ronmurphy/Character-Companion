# Three bugs from the game night of 2026-12-18: two players stopped on one square (the rules: "you
# can't willingly end your move in its space"); a player's History said an enemy's hit points; a
# beaten enemy the DM took off the map gave no XP or loot when the fight ended.
#   godot --headless --path . -s res://tests/game_night_check.gd -- OUT_DIR
extends SceneTree

const K := preload("res://ui/kit.gd")
const TableNet := preload("res://core/table_net.gd")
const Fight := preload("res://core/fight.gd")
const Rewards := preload("res://core/rewards.gd")
const CombatLog := preload("res://ui/combat_log.gd")
const Walls := preload("res://core/walls.gd")

var failed := 0

func ok(name: String, cond: bool, got = null) -> void:
	print(("PASS " if cond else "FAIL ") + name + ("" if cond else "  got: " + str(got)))
	if not cond:
		failed += 1

func _initialize() -> void:
	_run.call_deferred()

func _peer(dev: String, nm: String) -> Dictionary:
	return {"tcp": null, "out": [], "device": dev, "name": nm + "'s phone", "char": nm, "state": "in"}

func _at(tk: Dictionary) -> Vector2i:
	return Vector2i(int(tk.c), int(tk.r))

func _run() -> void:
	var dir: String = OS.get_cmdline_user_args()[0]
	K.S = 1.0
	create_timer(120.0).timeout.connect(func():
		print("FAIL timed out (a script error stopped the check)")
		quit(2))
	_squares()
	_history()
	await _table(dir)
	quit(1 if failed else 0)

func _squares() -> void:
	var eri := {"id": "eri", "name": "Eri", "owner": "devE", "c": 3, "r": 3}
	var bram := {"id": "bram", "name": "Bram", "owner": "devB", "c": 6, "r": 3, "hp": 0}
	var ogre := {"id": "og", "name": "Ogre", "art": "ogre", "c": 8, "r": 3, "hp": 40}
	var body := {"id": "b1", "name": "Bandit", "art": "bandit", "c": 5, "r": 5, "hp": 0}
	var bats := {"id": "sw", "name": "Bats", "art": "swarm-of-bats", "c": 1, "r": 1, "hp": 9}
	var steed := {"id": "st", "name": "Steed", "of": "devE", "c": 2, "r": 2, "hp": 9}
	var toks := [eri, bram, ogre, body, bats, steed]
	var by := func(at): return str(Fight.in_the_way(toks, eri, at).get("name", ""))
	ok("another player's square is taken, down or not", by.call(Vector2i(6, 3)) == "Bram", by.call(Vector2i(6, 3)))
	ok("a Large one takes all four", by.call(Vector2i(9, 4)) == "Ogre" and by.call(Vector2i(10, 4)) == "", [by.call(Vector2i(9, 4)), by.call(Vector2i(10, 4))])
	ok("her own square, a body, a swarm and a steed don't", [Vector2i(3, 3), Vector2i(5, 5), Vector2i(1, 1), Vector2i(2, 2)].all(func(q): return by.call(q) == ""))
	ok("free_near: beside it, on the side she came from", Fight.free_near(toks, eri, Vector2i(6, 3), Vector2i(3, 3), 20, 12, []) == Vector2i(5, 3), Fight.free_near(toks, eri, Vector2i(6, 3), Vector2i(3, 3), 20, 12, []))
	var wall := Walls.clean([{"a": [6, 0], "b": [6, 12], "k": "wall"}])
	var q = Fight.free_near(toks, eri, Vector2i(6, 3), Vector2i(3, 3), 20, 12, wall)
	ok("…never past a wall", wall.size() == 1 and q != null and q.x >= 6, [wall.size(), q])

func _history() -> void:
	var t: Dictionary = load("res://ui/themes.gd").get_theme("obsidian")
	var hit := {"k": "hit", "from": "Longsword (Bram)", "to": "Goblin", "to_id": "g1", "taken": 5, "type": "slashing", "hp": 2, "hp_max": 7, "monster": true}
	var on_eri := {"k": "hit", "from": "Goblin", "to": "Eri", "to_dev": "devE", "taken": 5, "type": "slashing", "hp": 20, "hp_max": 25}
	var own := {"k": "hit", "own": true, "from": "Eri", "to": "Eri", "to_dev": "devE", "taken": 1, "hp": 19, "hp_max": 25}
	var heal_g := {"k": "heal", "who": "Eri", "to": "Goblin", "what": "Cure Wounds", "n": 5, "got": 5, "tok": "g1", "hp": 7, "hp_max": 7}
	var heal_e := {"k": "heal", "who": "Bram", "to": "Eri", "what": "Cure Wounds", "n": 5, "got": 5, "to_dev": "devE", "hp": 25, "hp_max": 25}
	var said := func(e, dm): return " ".join(CombatLog.words(e, t, dm).slice(0, 2))
	ok("a player's History: no enemy's hit points, on a hit or a heal", not ("HP 2/7" in said.call(hit, false)) and not ("HP 7/7" in said.call(heal_g, false)) and "5 slashing" in said.call(hit, false), [said.call(hit, false), said.call(heal_g, false)])
	ok("the DM's says them", "HP 2/7" in said.call(hit, true) and "HP 7/7" in said.call(heal_g, true), [said.call(hit, true), said.call(heal_g, true)])
	ok("the players' own are for everyone", "HP 20/25" in said.call(on_eri, false) and "HP 19/25" in said.call(own, false) and "HP 25/25" in said.call(heal_e, false), [said.call(on_eri, false), said.call(own, false), said.call(heal_e, false)])

func _table(dir: String) -> void:
	var img := Image.create(800, 480, false, Image.FORMAT_RGB8)
	var map_path := dir.path_join("night-map.png")
	img.save_png(map_path)
	var ch := {"kind": "dm", "identity": {"name": "Morrow"}, "maps": [{"map": map_path, "table": true, "named": true,
		"grid": {"x": 0.0, "y": 0.0, "w": 1.0 / 20, "h": 1.0 / 12, "across": 20, "down": 12, "feet": 5},
		"tokens": [{"id": "g1", "name": "Goblin 1", "art": "goblin", "c": 10, "r": 5, "hp": 7, "enc": "en1"},
			{"id": "g2", "name": "Goblin 2", "art": "goblin", "c": 12, "r": 5, "hp": 7},
			{"id": "eri", "name": "Eri", "owner": "devE", "c": 3, "r": 3}, {"id": "bram", "name": "Bram", "owner": "devB", "c": 6, "r": 3}]}]}
	var net = TableNet.get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.save_cb = func(): pass
	net.role = "host"
	net.ch = ch
	net.dm = net.device_id()
	net.shared_file = load("res://core/map_photo.gd").map_file(ch.maps[0])
	net.peers = {1: _peer("devE", "Eri"), 2: _peer("devB", "Bram")}
	var toks: Array = net.host_rec().tokens
	var eri: Dictionary = toks[2]
	var bram: Dictionary = toks[3]
	ok("the table is set", net.is_dm() and toks.size() == 4, [net.is_dm(), toks.size()])

	# Both phones moved to the same square at the same moment: the second one is put beside it.
	net._host_message(1, {"t": "move", "file": net.shared_file, "c": 5, "r": 6})
	net._host_message(2, {"t": "move", "file": net.shared_file, "c": 5, "r": 6})
	ok("two moves to one square: Eri on it, Bram beside it", _at(eri) == Vector2i(5, 6) and _at(bram) != Vector2i(5, 6) and Fight.squares_between(_at(eri), _at(bram)) == 1, [_at(eri), _at(bram)])
	# Bram off the map ("Not here"): his square is free; back, he stands beside whoever took it.
	var his := _at(bram)
	net.peers.erase(2)
	net._host_message(1, {"t": "move", "file": net.shared_file, "c": his.x, "r": his.y})
	ok("a player who isn't here holds no square", _at(eri) == his, [_at(eri), his])
	net.peers[2] = _peer("devB", "Bram")
	net._add_guest_token(2, net.peers[2])
	ok("back at the table: beside her, not on her", _at(bram) != _at(eri) and Fight.squares_between(_at(eri), _at(bram)) == 1, [_at(eri), _at(bram)])

	# A drag on the map: the player's own token goes back; the DM's drag may.
	var mv = load("res://ui/map_view.gd").new()
	mv.ch = ch
	mv.t = load("res://ui/themes.gd").get_theme("obsidian")
	mv.size = Vector2(1200, 700)
	root.add_child(mv)
	for i in 4:
		await process_frame
	var was := _at(bram)
	bram["me"] = true
	ch.erase("kind")  # Bram's own map now: a player's, with Gabe the DM
	net.dm = "devD"
	net.peers[3] = _peer("devD", "Gabe")
	mv._drop(bram, _at(eri))
	ok("a player's drag onto someone: back where it was", _at(bram) == was, [_at(bram), was])
	mv._drop(bram, was + Vector2i(0, 2))
	ok("…a free square: it goes", _at(bram) == was + Vector2i(0, 2), _at(bram))
	ch["kind"] = "dm"
	net.dm = net.device_id()
	net.peers.erase(3)
	bram.erase("me")
	mv._drop(bram, _at(eri))
	ok("the DM's drag may put them together", _at(bram) == _at(eri), [_at(bram), _at(eri)])
	mv.queue_free()

	# The fight: Goblin 1 falls and the DM takes it off the map; Goblin 2 is taken off alive.
	net.fight = Fight.start(net._tokens_for_guests(net.host_rec()), net.device_id())
	net.fight["round"] = 1
	toks[0]["hp"] = 0
	net.tokens_changed(net.host_rec())
	toks.remove_at(0)
	net.tokens_changed(net.host_rec())
	toks.remove_at(0)
	net.tokens_changed(net.host_rec())
	ok("both goblins are out of the turns", net.fight.list.map(func(e): return str(e.name)).filter(func(n): return n.begins_with("Goblin")).is_empty(), net.fight.list)
	var before: int = net.rewards().size()
	net._end_fight("over")
	var r: Dictionary = net.rewards()[-1] if net.rewards().size() > before else {}
	var foes: Array = r.get("foes", []).map(func(f): return [f.name, f.on, f.xp, f.enc])
	ok("the rewards count the beaten one, its XP and its encounter; not the living one", foes == [["Goblin 1", true, 50, "en1"]], foes)
	ok("…and there's loot from it", r.get("pool", []).size() > 0, r.get("pool"))
	# Healed before it went (an Undo): it wasn't beaten.
	var f := {"on": true, "id": "f2", "round": 1, "cur": "", "list": [{"id": "g9", "dev": "", "name": "Goblin 9", "art": "goblin"}]}
	Fight.follow_tokens(f, [{"id": "g9", "name": "Goblin 9", "art": "goblin"}], "host", Callable(), [], {}, ["g9"])
	Fight.follow_tokens(f, [{"id": "g9", "name": "Goblin 9", "art": "goblin"}], "host")
	Fight.follow_tokens(f, [], "host")
	ok("up again before it went: not beaten", Rewards.from_fight(f, [], [], 0.0).foes.is_empty(), f)
