# Copies of one job that had drifted apart, round 2: the maps, the links to the agents, the makers (the audit for
# repeated code, 2026-12-26). The first round's: tests/drift_check.gd.
# With tests/mastery_check.gd's table and helpers. Through tests/all.sh (drift2b): its own settings. -- OUT_DIR
extends "res://tests/mastery_check.gd"

const Opp := preload("res://core/opp.gd")
const Hide := preload("res://core/hide.gd")
const Walls := preload("res://core/walls.gd")
const MapView := preload("res://ui/map_view.gd")
const ALL_OF_THEM := 16

var mv  # the wide map (a member: a lambda keeps a local's value from when it was made)

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	out = args[0] if args.size() else "/tmp"
	var net = Net.get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.save_cb = func(): pass
	await _stripes(net)
	net.fight = {}
	net.role = ""
	await _frames()
	if ran != ALL_OF_THEM:
		print("FAIL %d checks ran, not %d: one crashed on the way (or ALL_OF_THEM is old)" % [ran, ALL_OF_THEM])
		failed += 1
	print("drift2b: %d failed" % failed)
	quit(1 if failed else 0)

# A guest's phone on its own turn, the DM's device at the table: Eri at 5,5, Goblin at 6,5 and Grik at 6,6, one farther.
func _my_go(net, me := {}) -> Array:
	table_of(net, me if me.size() else hero("Fighter", 5, [], "2014", {"speeds": {"walk": 30}}))
	Image.create(300, 300, false, Image.FORMAT_RGB8).save_png(out.path_join("m.png"))
	net.ch.maps[0].map = out.path_join("m.png")
	net.shared_file = "m.png"
	net.fight.cur = "eri"
	net._guest_players = [{"id": "dmdev", "name": "DM", "dm": true}, {"id": net.device_id(), "name": "Eri"}]
	net.opp_walk = {}
	net.reaction_used = false
	net.alert = {}
	net.jump = {}
	net.my_turn()
	return net.ch.maps[0].tokens

func _wide(net) -> void:
	mv = MapView.new().setup(net.ch, Themes.get_theme("obsidian"))
	root.add_child(mv)
	await _frames()

# ---------- the stripes are round those the opportunity question would ask, and no others ----------

func _stripes(net) -> void:
	_my_go(net)
	await _wide(net)
	# Who's striped, by the middle of each reach, and who's asked about as it walks to `to`.
	var both := func(what: String, want: Array) -> void:
		var toks: Array = mv._tokens()
		var on: Dictionary = toks[0]
		mv._sync_turn()
		mv._opp_done = {}
		mv._risk_turn = ""
		var striped := []
		for z in mv.risk_zones(toks, mv._bench()):
			for tk in toks:
				if tk != on and (z as Dictionary).size() == 9 and range(9).all(func(i): return z.has(Vector2i(int(tk.c) - 1 + i % 3, int(tk.r) - 1 + i / 3))):
					striped.append(str(tk.id))
		var asked: Array = mv._opp_check(on, Vector2i(5, 5), Vector2i(5, 9)).get("foes", []).map(func(f): return str(f.foe.id))
		ok(what, striped == want and asked == want, [striped, asked])
	var mine := func(what: String, want: Array, set_up: Callable) -> void:
		var toks := _my_go(net)
		toks[1].c = 4
		toks[2].merge({"c": 6, "r": 5}, true)
		toks[3]["hp"] = 0
		set_up.call(toks)
		mv.ch = net.ch
		both.call(what, want)
	var cond := func(id: String, n: String) -> void: Fight.entry(net.fight, id).conds = [{"n": n}]
	mine.call("your turn, a goblin either side: both striped, both asked", ["g1", "g2"], func(_tk): pass)
	for c in ["Stunned", "Blinded", "Turned"]:
		mine.call("…a %s one: neither" % c, ["g2"], func(_tk): cond.call("g1", c))
	mine.call("…one that can't take reactions (Open Hand)", ["g2"], func(_tk): Fight.entry(net.fight, "g1")["mast"] = [{"p": "NoReact", "by": "eri", "n": 9}])
	mine.call("…one you hold comes along", ["g2"], func(_tk):
		cond.call("g1", "Grappled")
		Fight.entry(net.fight, "g1")["src"] = {"Grappled": {"id": "eri"}})
	mine.call("…you're invisible: none", [], func(_tk): cond.call("eri", "Invisible"))
	mine.call("…2014, hidden from both: none", [], func(_tk): Hide.start(net.ch, 25))
	mine.call("…a reaction spent", ["g1"], func(_tk): Fight.entry(net.fight, "g2")["reacted"] = true)
	mine.call("…one the DM hides: no stripes to tell of it, nor a word", ["g2"], func(tk): tk[1]["hide"] = true)
	mv.queue_free()
	# The DM's map on a monster's turn.
	var dms := func(what: String, want: Array, set_up: Callable) -> void:
		net.role = "host"
		net.fight = fight3()
		net.fight.cur = "g1"
		net.away = {"dev1": {"char": "Eri", "name": "", "until": Time.get_ticks_msec() + 600000}, "dev2": {"char": "Holt", "name": "", "until": Time.get_ticks_msec() + 600000}}
		net.sheets = {"dev1": hero("Fighter", 5, [], "2014")}
		net.ch = {"id": "dm", "kind": "dm", "identity": {"name": "DM"}, "maps": [{"map": out.path_join("m.png"), "table": true, "grid": {"across": 30, "down": 30}, "npcs": [{"id": "np1", "name": "Tam", "key": "goblin", "ed": "2014", "mood": "friendly"}],
			"tokens": [{"id": "g1", "name": "Goblin", "art": "goblin", "ed": "2014", "hp": 7, "c": 5, "r": 5}, {"id": "eri", "name": "Eri", "owner": "dev1", "c": 4, "r": 5}, {"id": "holt", "name": "Holt", "owner": "dev2", "c": 6, "r": 5}]}]}
		Monsters.dm_year = "2014"
		set_up.call(net.ch.maps[0].tokens)
		mv.ch = net.ch
		both.call(what, want)
	net.dm = ""
	_my_go(net)
	await _wide(net)
	dms.call("the DM's map, a goblin's turn: both players", ["eri", "holt"], func(_tk): pass)
	dms.call("…a paralyzed player: neither", ["holt"], func(_tk): cond.call("eri", "Paralyzed"))
	dms.call("…a player down: neither", ["holt"], func(_tk): Fight.entry(net.fight, "eri")["ds"] = {"state": "down"}; net.sheets = {})
	dms.call("…a player with no phone too", ["eri", "holt"], func(tk): tk[2].erase("owner"))
	dms.call("…2014, a friendly NPC's own move draws none", [], func(tk): tk[0]["npc"] = "np1")
	dms.call("…nor one the players don't see", [], func(tk): tk[0]["hide"] = true)
	mv.queue_free()
	net.away = {}
	net.sheets = {}
	Monsters.dm_year = ""
