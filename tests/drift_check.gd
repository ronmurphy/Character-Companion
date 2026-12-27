# Copies of one job that had drifted apart (the audit for repeated code, 2026-12-26): each one a player or the DM met.
# With tests/mastery_check.gd's table and helpers. Through tests/all.sh (drift): its own settings. -- OUT_DIR
extends "res://tests/mastery_check.gd"

const Play := preload("res://core/play.gd")
const U := preload("res://core/util.gd")
const Opp := preload("res://core/opp.gd")
const RollPad := preload("res://ui/roll_pad.gd")
const GearUse := preload("res://core/gear_use.gd")
const MapStill := preload("res://ui/map_still.gd")
const TargetPick := preload("res://ui/target_pick.gd")
const Walls := preload("res://core/walls.gd")
const Hide := preload("res://core/hide.gd")
const DmCard := preload("res://ui/dm_card.gd")
const SenseCard := preload("res://ui/sense_card.gd")
const MapShade := preload("res://ui/fx/map_shade.gd")
const Oath := preload("res://core/oath.gd")
const PlayTest := preload("res://core/play_test.gd")
const TurnDue := preload("res://core/turn_due.gd")
const TurnDueUi := preload("res://ui/turn_due.gd")
const MapView := preload("res://ui/map_view.gd")
const ALL_OF_THEM := 154

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	out = args[0] if args.size() else "/tmp"
	var net = Net.get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.save_cb = func(): pass
	await _leaving_upright(net)
	await _turned(net)
	await _dm_upright(net)
	_back_again(net)
	await _still_a_hit(net)
	_aura_gone(net)
	await _caught(net)
	await _in_the_fog(net)
	await _portcullis(net)
	await _not_here(net)
	await _con_saves(net)
	_turn_harm(net)
	_aims_back(net)
	await _clinging(net)
	await _host_walks(net)
	await _wait_over(net)
	_golem_burst(net)
	if ran != ALL_OF_THEM:
		print("FAIL %d checks ran, not %d: one crashed on the way (or ALL_OF_THEM is old)" % [ran, ALL_OF_THEM])
		failed += 1
	print("drift: %d failed" % failed)
	quit(1 if failed else 0)

# A guest's phone on its own turn, the DM's device at the table: Eri at 5,5, goblins at 6,5 and 6,6, one farther.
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
	net.my_turn()
	return net.ch.maps[0].tokens

func _asks(net) -> Array:
	return sent(net).filter(func(m): return m.get("t") == "relay" and m.m.get("t") == "opp_ask").map(func(m): return m.m.q)

# ---------- a move on the upright phone asks for opportunity attacks as the wide map does ----------

func _leaving_upright(net) -> void:
	var toks := _my_go(net)
	var up = load("res://ui/table_map.gd").new()
	up.t = Themes.get_theme("obsidian")
	root.add_child(up)
	var go := func(at: Vector2i) -> Array:  # [where she stands, who's asked about]
		sent(net)
		var me: Dictionary = net.ch.maps[0].tokens[0]
		up._move_to(net, me, at)
		var ids: Array = _asks(net).map(func(q): return str(q.foe_id) + ("?" if q.get("quiet", false) else ""))
		ids.sort()
		return [Vector2i(int(me.c), int(me.r)), ids]
	var sq := Vector2i(5, 5)
	toks[3].c = 25
	var got: Array = go.call(Vector2i(3, 5))
	ok("walking off from two goblins: she stops on the last square in reach and the DM is asked", got == [sq, ["g1", "g2"]] and int(net.my_turn().moved) == 0 and str(net.alert.text).contains("You're leaving Goblin and Grik's reach"), [got, net.alert])
	got = go.call(Vector2i(3, 5))
	ok("…the next move waits for the answer", got == [sq, []] and str(net.alert.text).begins_with("Waiting for the DM"), [got, net.alert])
	var ids: Array = net.opp_walk.asks.keys()
	net._combat_in("dmdev", {"t": "opp_said", "id": str(ids[0]), "yes": true})
	ok("…one answered: still waiting for the other", Opp.waits(net) and str(net.alert.text).contains("opportunity attack on you. Still waiting"), net.alert)
	net._combat_in("dmdev", {"t": "opp_said", "id": str(ids[1]), "yes": false})
	ok("…both: carry on", not Opp.waits(net) and str(net.alert.text).contains("lets you go. Carry on."), net.alert)
	got = go.call(Vector2i(3, 5))
	ok("…and from there she isn't asked about again", got == [Vector2i(3, 5), []] and int(net.my_turn().moved) == 10, [got, net.turn])
	# No answer in time.
	toks = _my_go(net)
	toks[3].c = 25
	go.call(Vector2i(3, 5))
	net.opp_walk.ms = Time.get_ticks_msec() - Opp.WAIT_MS - 1
	ok("no answer in 90 s: the next move goes on, not asked again", go.call(Vector2i(3, 5)) == [Vector2i(3, 5), []])
	# The DM's device asleep: asked out loud.
	toks = _my_go(net)
	net._guest_players[0]["away"] = true
	got = go.call(Vector2i(3, 5))
	ok("the DM's device away: she stops, told to ask out loud, and may go on", got == [sq, []] and str(net.alert.text).contains("ask out loud") and go.call(Vector2i(3, 5))[0] == Vector2i(3, 5), [got, net.alert])
	# Each of these as on the wide map: the same walk on both.
	var mv = load("res://ui/map_view.gd").new().setup(net.ch, Themes.get_theme("obsidian"))
	root.add_child(mv)
	mv.hide()  # (the phone upright has none on screen)
	await _frames()
	var both := func(what: String, want: Array, set_up: Callable, to := Vector2i(3, 5)) -> void:
		var tk := _my_go(net)
		tk[3].c = 25
		set_up.call(tk)
		mv.ch = net.ch
		mv._opp_done = {}
		var w: Dictionary = mv._opp_check(tk[0], sq, to)
		var wide: Array = w.get("foes", []).map(func(f): return str(f.foe.id)) + mv._opp_quiet.map(func(f): return str(f.foe.id) + "?")
		var stood: Vector2i = w.get("at", to)
		wide.sort()
		var res: Array = go.call(to)
		ok(what + ": the phone as the wide map", res == [stood, wide] and wide == want, [res, stood, wide, want])
	both.call("a plain walk", ["g1", "g2"], func(_tk): pass)
	both.call("a step that stays in Grik's reach", ["g1"], func(tk): tk[2].merge({"c": 5, "r": 7}, true), Vector2i(4, 6))
	both.call("after a Disengage", [], func(_tk): net.my_turn().did = ["Disengage"])
	both.call("a teleport", [], func(_tk): net.jump = {"what": "Misty Step", "ft": 30, "at": Time.get_ticks_msec(), "when": net._turn_key()})
	both.call("Goblin's reaction spent", ["g2"], func(_tk): Fight.entry(net.fight, "g1")["reacted"] = true)
	both.call("Goblin turned, Grik stunned", [], func(_tk):
		Fight.entry(net.fight, "g1").conds = [{"n": "Turned"}]
		Fight.entry(net.fight, "g2").conds = [{"n": "Stunned"}])
	both.call("Goblin blinded", ["g2"], func(_tk): Fight.entry(net.fight, "g1").conds = [{"n": "Blinded"}])
	both.call("Eri invisible", [], func(_tk): Fight.entry(net.fight, "eri").conds = [{"n": "Invisible"}])
	both.call("Goblin hidden by the DM: asked quietly, Grik's stops her", ["g2"], func(tk): tk[1]["hide"] = true)
	both.call("a wall between her and both", [], func(_tk): net.ch.maps[0]["walls"] = [{"a": [6, 0], "b": [6, 12], "k": "wall"}])
	both.call("dead ones", [], func(tk):
		tk[1].hp = 0
		tk[2].hp = 0)
	toks = _my_go(net)
	toks[3].c = 25
	toks[2].c = 25
	toks[1]["hide"] = true
	got = go.call(Vector2i(3, 5))
	ok("only a hidden one's reach: the move goes on, the DM alone is asked", got == [Vector2i(3, 5), ["g1?"]] and net.alert.is_empty(), [got, net.alert])
	# Round a wall: it stops on the walk's own squares.
	toks = _my_go(net)
	toks[1].merge({"c": 4, "r": 4}, true)
	toks[2].c = 25
	toks[3].c = 25
	net.ch.maps[0]["walls"] = [{"a": [6, 4], "b": [6, 6], "k": "wall"}]
	got = go.call(Vector2i(7, 5))
	ok("a way round a wall: she stops on it, never across it", got[1] == ["g1"] and got[0].x <= 5 and int(net.my_turn().moved) <= 5, [got, net.turn])
	# Outside her turn nothing's asked: the DM's Speed, no fight.
	toks = _my_go(net)
	net.fight = {}
	ok("no fight: no question", go.call(Vector2i(3, 5)) == [Vector2i(3, 5), []])
	mv.queue_free()
	up.queue_free()
	await _frames()
	# The question reaches the DM with its "quiet", so History doesn't tell the players.
	net.role = "host"
	net.dm = ""
	net.ch = {"id": "dm", "kind": "dm", "identity": {"name": "DM"}, "maps": []}
	net.shared_file = "m.png"
	net.fight = fight3()
	Image.create(400, 400, false, Image.FORMAT_RGB8).save_png(out.path_join("m.png"))
	net.ch.maps = [{"map": out.path_join("m.png"), "table": true, "grid": {"across": 30, "down": 30}, "tokens": [{"id": "g1", "name": "Goblin", "art": "goblin", "ed": "2014", "hp": 7, "c": 6, "r": 5}, {"id": "eri", "name": "Eri", "owner": "dev1", "c": 5, "r": 5}]}]
	mv = load("res://ui/map_view.gd").new().setup(net.ch, Themes.get_theme("obsidian"))
	root.add_child(mv)
	await _frames()
	net._combat_in("dev1", {"t": "opp_ask", "q": {"id": "o1", "mover": "Eri", "mover_id": "eri", "foe": "Goblin", "foe_id": "g1", "quiet": true}})
	var card = root.get_node_or_null("OppCard")
	net.combat_log = []
	if card != null:
		card._answer(false)
	ok("a hidden one's question comes in as one: its line is the DM's alone", net.combat_log.size() == 1 and net.combat_log[0].get("dm_only") == true, [card, net.combat_log])
	mv.queue_free()
	net.fight = {}
	await _frames()

# ---------- the phone turned with a window up: its answer still lands on the sheet ----------

func _turn(to: Vector2i) -> void:  # as main.gd _fit_phone has it on a phone
	root.content_scale_size = to
	root.size = to

func _turned(net) -> void:
	const HoldTurn := preload("res://ui/hold_turn.gd")
	var size := root.size
	net.role = ""
	_turn(Vector2i(412, 915))
	var main = load("res://main.gd").new()
	load("res://ui/kit.gd").full(main)
	root.add_child(main)
	await _frames(6)
	var me := hero("Fighter", 5, [weapon("Longsword", "1d8", "Slashing")])
	main.open_sheet(me)
	await _frames(6)
	var was = main.screen
	var hp0 := int(Rules.compute(me).hitPoints.current)
	var pad = load("res://ui/hp_pad.gd").open(self, was.t, me, was._hp_pad_done)
	_turn(Vector2i(915, 412))
	await _frames(20)
	var held: bool = main.screen == was and not main._wide
	for k in ["1", "2"]:
		pad.press(k)
	pad._apply()
	await _frames()
	ok("turned with the HP pad up: the sheet waits, and 12 damage is taken", held and int(Rules.compute(me).hitPoints.current) == hp0 - 12, [held, hp0, Rules.compute(me).hitPoints])
	var since := Time.get_ticks_msec()
	while not main._wide and Time.get_ticks_msec() - since < 3000:
		await process_frame
	ok("…then the wide screen", main._wide and main.screen != was)
	main.queue_free()
	_turn(size)
	await _frames()
	# The others go by the same group: who to attack, who to heal, a beast, the masteries.
	_my_go(net, hero("Fighter", 5, [weapon("Longsword", "1d8", "Slashing")]))
	var th: Dictionary = Themes.get_theme("obsidian")
	var druid := hero("Druid", 5, [], "2014")
	var ways := {
		"who to attack": func(): load("res://ui/target_pick.gd").ask(self, th, "Longsword", 5),
		"who to heal": func(): load("res://ui/heal_pick.gd").ask(self, th, net.ch, "Cure Wounds", 5),
		"Wild Shape": func(): load("res://ui/wild_shape.gd").open(self, th, druid, func(_r): pass),
		"Weapon Mastery": func(): load("res://ui/mastery.gd").ask(self, th, net.ch, "Longsword")}
	for w in ways:
		var before := HoldTurn.on(self)
		var had := root.get_children()
		ways[w].call()
		await _frames()
		var up := HoldTurn.on(self)
		for c in root.get_children().filter(func(x): return not x in had):
			c.queue_free()
		await _frames()
		ok("%s: a turned phone waits while it's up, no longer" % w, not before and up and not HoldTurn.on(self), [before, up, HoldTurn.on(self)])
	net.fight = {}

# ---------- a DM whose own device is upright is asked about an opportunity attack too ----------

func _press(n: Node) -> void:
	for down in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = down
		ev.position = Vector2(4, 4)
		n.gui_input.emit(ev)

func _dm_upright(net) -> void:
	var size := root.size
	_turn(Vector2i(412, 915))
	for f in ["m.png", "other.png"]:
		Image.create(400, 400, false, Image.FORMAT_RGB8).save_png(out.path_join(f))
	var toks := func() -> Array: return [{"id": "g1", "name": "Goblin", "art": "goblin", "ed": "2014", "hp": 7, "c": 6, "r": 5}, {"id": "eri", "name": "Eri", "owner": "dev1", "c": 5, "r": 5}]
	var dm := hero("Fighter", 5, [weapon("Longsword", "1d8", "Slashing")])  # they play too, and run the game
	var rec := {"map": out.path_join("m.png"), "table": true, "grid": {"across": 30, "down": 30}, "tokens": toks.call()}
	dm.maps = [{"map": out.path_join("other.png"), "grid": {"across": 30, "down": 30}, "tokens": []}, rec]  # the newest first: not the one at the table
	net.role = "host"
	net.dm = ""
	net.ch = dm
	net.shared_file = "m.png"
	var peers0: Dictionary = net.peers
	net.peers = {99: {"state": "in", "device": "dev1", "name": "Eri", "char": "", "out": []}}  # her phone at the table
	var main = load("res://main.gd").new()
	load("res://ui/kit.gd").full(main)
	root.add_child(main)
	await _frames(6)
	main.open_sheet(dm)
	await _frames(6)
	var n := [0]
	var ask := func(foe := {}) -> Control:
		n[0] += 1
		net.fight = fight3()
		net.combat_log = []
		net.peers[99].out = []
		rec.tokens = toks.call()
		rec.tokens[0].merge(foe, true)
		net._combat_in("dev1", {"t": "opp_ask", "q": {"id": "up%d" % n[0], "mover": "Eri", "mover_id": "eri", "foe": "Goblin", "foe_id": "g1"}})
		return root.get_node_or_null("OppCard")
	var lines := func() -> Array: return net.combat_log.map(func(e): return str(e.get("text", ""))).filter(func(x): return x.contains("opportunity"))
	var reacted := func() -> bool: return Fight.entry(net.fight, "g1").get("reacted", false)
	var said := func() -> Array:  # what her phone heard back
		var b := PackedByteArray()
		for part in net.peers[99].out:
			b.append_array(part)
		return Array(b.get_string_from_utf8().split("\n", false)).map(func(l): return JSON.parse_string(l)).filter(func(m): return m is Dictionary and str(m.get("t", "")) == "relayed" and str(m.m.get("t", "")) == "opp_said").map(func(m): return m.m.yes)
	var wait := func(c) -> void:
		var since := Time.get_ticks_msec()
		while is_instance_valid(c) and Time.get_ticks_msec() - since < 4000:
			await process_frame
	var card = ask.call()
	ok("the DM's phone upright, no map up: asked, with the goblin's Scimitar", get_nodes_in_group("cc_maps").is_empty() and card != null and card.find_child("OppAttack0", true, false) != null, [get_nodes_in_group("cc_maps"), card])
	if card == null:
		return
	await _frames(4)
	var box: Rect2 = card._card.get_global_rect()
	ok("…the whole card on the upright screen, both sides", box.position.x > 0 and box.end.x < 412 and box.size.x > 300, box)
	_press(card.find_child("OppAttack0", true, false))
	await _frames(30)
	ok("…picked: it waits for the map, nothing rolled or answered yet, and says so", is_instance_valid(card) and not card._sent and not reacted.call() and lines.call().is_empty() and said.call().is_empty()
		and str(card._hint.text).ends_with("Scimitar rolls on the map.") and str(card._hint.text).contains(":"), [card, lines.call()])
	ok("…the attack still whole above the hint", card._sc.size.y >= card._list.size.y - 1 and card._card.size.y < 400, [card._sc.size, card._list.size, card._card.size])
	_turn(Vector2i(915, 412))
	await wait.call(card)
	var maps := get_nodes_in_group("cc_maps")
	var mv = maps[0] if maps.size() else null
	ok("…turned: the Scimitar is rolled on the map at Eri, and only then she hears yes", mv != null and lines.call() == ["Goblin makes an opportunity attack on Eri."] and said.call() == [true] and reacted.call()
		and str(rec.tokens[0].get("target", "")) == "eri" and mv._sel == 0 and str(DmCard._state(mv, rec.tokens[0]).lines[0][0]) == "Scimitar → Eri", [mv, lines.call(), said.call(), reacted.call(), mv._sel if mv != null else ""])
	ok("…on the table's map: opening it put no other one up", net.shared_file == "m.png", net.shared_file)
	if mv == null:
		return
	# Turned upright and back before Send: the roll's still there to send, its card open.
	_turn(Vector2i(412, 915))
	await _frames(10)
	_turn(Vector2i(915, 412))
	await _frames(10)
	mv = get_nodes_in_group("cc_maps")[0]
	ok("…upright and back before Send: the same roll, its card open", mv._sel == 0 and mv.card_state.has("g1") and str((mv.card_state.g1.lines as Array).slice(0, 1)).contains("Scimitar → Eri"), [mv._sel, mv.card_state])
	_turn(Vector2i(412, 915))
	await _frames(10)
	net.fight.cur = "g2"  # (not its own: that clears it anyway)
	_turn(Vector2i(915, 412))
	await _frames(10)
	mv = get_nodes_in_group("cc_maps")[0]
	ok("…not on the next one's turn", not mv.card_state.has("g1") or (mv.card_state.g1.lines as Array).is_empty(), mv.card_state)
	# The map up, but on another one of the DM's: asked, and it goes back to the table's to roll.
	mv._opp_used.clear()
	mv.card_state.clear()
	mv._peek = true
	mv._which = "other.png"
	mv.refresh()
	await _frames()
	card = ask.call()
	var asked: bool = card != null
	if asked:
		_press(card.find_child("OppAttack0", true, false))
		await wait.call(card)
	ok("the DM looking at another map: asked too, and it rolls back on the table's", asked and said.call() == [true] and reacted.call() and mv._which == "m.png" and net.shared_file == "m.png"
		and (DmCard._state(mv, rec.tokens[0]).lines as Array).size() > 0, [asked, lines.call(), mv._which, net.shared_file])
	# Upright again: stunned while it waited, then one let go while it waited, then none to ask.
	_turn(Vector2i(412, 915))
	await _frames(10)
	var no := ["Goblin lets Eri go: no opportunity attack."]
	card = ask.call()
	_press(card.find_child("OppAttack0", true, false))
	Fight.entry(net.fight, "g1").conds.append({"n": "Stunned"})
	_turn(Vector2i(915, 412))
	await wait.call(card)
	ok("stunned while the phone was turned: no attack", lines.call() == no and said.call() == [false] and not reacted.call(), [lines.call(), said.call()])
	_turn(Vector2i(412, 915))
	await _frames(10)
	card = ask.call()
	_press(card.find_child("OppAttack0", true, false))
	_press(card.find_child("OppNo", true, false))
	await _frames()
	ok("Let it go still works while it waits", lines.call() == no and said.call() == [false] and not is_instance_valid(card), [lines.call(), said.call()])
	# The phone's Back, with a window open under the card: both stay, asked, waiting, and back from stepping aside.
	var below := ColorRect.new()
	below.add_to_group("cc_popup")
	root.add_child(below)
	card = ask.call()
	var stays := func() -> bool:
		root.propagate_notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
		await _frames(2)
		return is_instance_valid(below) and is_instance_valid(card) and not card._sent
	var held := [await stays.call()]
	_press(card.find_child("OppAttack0", true, false))
	await _frames()
	held.append(await stays.call())
	var busy: Node = load("res://ui/hold_turn.gd").start(root)
	await _frames(2)
	var stepped: bool = card.find_child("OppWaits", true, false) != null
	busy.free()
	await _frames(2)
	held.append(await stays.call())
	ok("Back: the card stays up, and what's under it", stepped and held == [true, true, true], [stepped, held])
	if is_instance_valid(below):
		below.queue_free()
	if is_instance_valid(card):
		_press(card.find_child("OppNo", true, false))
	await _frames()
	net.fight = fight3()
	Fight.entry(net.fight, "g1")["reacted"] = true
	net._combat_in("dev1", {"t": "opp_ask", "q": {"id": "up9", "mover": "Eri", "mover_id": "eri", "foe": "Goblin", "foe_id": "g1"}})
	ok("its reaction spent: not asked, upright or not", root.get_node_or_null("OppCard") == null)
	# A question of the DM's own sheet open under the card: the card steps aside till it's answered.
	_turn(Vector2i(412, 915))
	await _frames(20)
	var hp0 := int(Rules.compute(dm).hitPoints.current)
	var pad = load("res://ui/hp_pad.gd").open(self, main.screen.t, dm, main.screen._hp_pad_done)
	await _frames()
	card = ask.call()
	_press(card.find_child("OppAttack0", true, false))
	_turn(Vector2i(915, 412))
	await _frames(20)
	var strip = card.find_child("OppWaits", true, false)
	var under: bool = not card._lift.visible and not card._dim.visible and card.mouse_filter == Control.MOUSE_FILTER_IGNORE and not card.is_in_group("cc_back") \
		and strip != null and strip.mouse_filter == Control.MOUSE_FILTER_IGNORE and strip.size.x > 300 and strip.size.y < 80 and not card._sent
	var strip_at: Variant = strip.get_global_rect() if strip != null else null
	pad.press("3")
	pad._apply()
	await wait.call(card)
	ok("the HP pad open under it: the card lets it be answered, then the attack rolls", under and int(Rules.compute(dm).hitPoints.current) == hp0 - 3 and said.call() == [true] and reacted.call(), [under, strip_at, hp0, said.call()])
	# What can change while it waits.
	for w in ["the fight ended", "someone else is the DM", "the goblin's own turn came"]:
		_turn(Vector2i(412, 915))
		await _frames(20)
		card = ask.call()
		_press(card.find_child("OppAttack0", true, false))
		await _frames()
		match w:
			"the fight ended":
				net.fight = {}
			"someone else is the DM":
				net.dm = "dev1"
			_:
				net.fight.cur = "g1"
		_turn(Vector2i(915, 412))
		await wait.call(card)
		var own: bool = w.begins_with("the goblin")
		ok("%s while it waited: %s" % [w, "it rolls, and its new reaction isn't spent" if own else "no attack"], said.call() == [own] and not reacted.call(), [said.call(), reacted.call(), lines.call()])
		net.dm = ""
	# A mummy's line is a long one: the card still fits.
	_turn(Vector2i(412, 915))
	await _frames(20)
	for e in [["mummy", "2024"], ["mummy", "2014"], ["wight", "2024"], ["imp", "2014"]]:
		card = ask.call({"art": e[0], "ed": e[1]})
		await _frames(4)
		var r2: Rect2 = card._card.get_global_rect()
		var rows: Array = card._list.get_children()
		ok("%s, %s: the whole card on the upright screen" % e, r2.position.x > 0 and r2.end.x < 412 and rows.all(func(x): return x.get_global_rect().end.x <= r2.end.x) and card._sc.size.y >= card._list.size.y - 1, [r2, rows.map(func(x): return x.get_global_rect()), card._sc.size, card._list.size])
		_press(card.find_child("OppNo", true, false))
		await _frames()
	# The list of characters: no map to turn to, so it's answered at once, as before.
	main.show_list()
	await _frames(4)
	card = ask.call()
	ok("the DM at the list of characters: no attack, and she isn't kept waiting", card == null and said.call() == [false], [card, said.call()])
	main.queue_free()
	await _frames(4)
	# The DM's own screen on its first page: picking an attack opens the map there.
	var DmHome = load("res://ui/dm_home.gd")
	var path0: String = DmHome.PATH
	DmHome.PATH = out.path_join("dm_up.json")
	var home = DmHome.new().setup(null)
	load("res://ui/kit.gd").full(home)
	root.add_child(home)
	await _frames(4)
	home.dm.maps = dm.maps
	net.ch = home.dm
	card = ask.call()
	var first: bool = card != null and home.mv == null
	if card != null:
		_press(card.find_child("OppAttack0", true, false))
		await wait.call(card)
	ok("the DM's first page: the table's map opens and it's rolled", first and is_instance_valid(home.mv) and said.call() == [true] and reacted.call() and net.shared_file == "m.png", [first, home.mv, said.call(), net.shared_file])
	home.queue_free()
	DmHome.PATH = path0
	net.fight = {}
	net.ch = {}
	net.peers = peers0
	_turn(size)
	await _frames()

# ---------- the DM's ‹ Back out of a player's turn doesn't end it ----------

func _back_again(net) -> void:
	const Effects := preload("res://core/effects.gd")
	const ItemPlay := preload("res://core/item_play.gd")
	for year in ["2014", "2024"]:
		var b := hero("Barbarian", 5, [], year, {"features": [{"name": "Rage"}], "resources": [{"name": "Rage", "max": 3, "used": 0, "reset": "long"}]})
		table_of(net, b)
		net.fight.cur = "g2"  # the one before Eri, round 2
		net._rage_key = ""
		net._leth_key = ""
		net._buzz_turn()
		var step := func() -> void:
			Fight.next(net.fight)
			net.my_turn()
			net._buzz_turn()
		while str(net.fight.cur) != "eri":
			step.call()
		if year == "2024":  # raging since an earlier turn: this one's end counts
			Effects.set_on(b, "Rage", true)
			for k in net.fight.list.size():
				step.call()
		else:
			Effects.set_on(b, "Rage", true)
		b.state["hunterGuard"] = "fire"  # (Superior Hunter's Defense: to the end of this turn)
		b.state["hunterTurn"] = net._turn_key()
		var tired := 1 if year == "2014" else 0  # (2024's is Incapacitated: that alone ends a Rage)
		if tired:
			ItemPlay.add_spell(b, {"name": "Haste", "by": "Wiz", "from": "dev-w", "conc": "Haste", "level": 3})
			ItemPlay.end_spell(b, "Haste", "dev-w")
		var made := ItemPlay.records(b).size()
		for r in ItemPlay.records(b):
			r["made"] = ""  # (it ended before this turn: over with this one)
		ItemPlay.lethargy_turn_start(b, net._turn_key())
		var here: Dictionary = net.fight.duplicate(true)
		net.fight.cur = "g2" if net.fight.list[0].id != "eri" else "g3"
		if net.fight.list[0].id == "eri":
			net.fight.round = int(net.fight.round) - 1
		net._buzz_turn()
		var out_now := [Effects.is_on(b, "Rage"), ItemPlay.records(b).size(), b.state.has("hunterGuard"), ItemPlay.my_turn]
		ok(year + ", ‹ Back out of the turn: still raging, still lethargic, still guarded", made == tired and out_now == [true, tired, true, ""], out_now)
		net.fight = here
		net.my_turn()
		net._buzz_turn()
		ok(year + "…her turn again: the same", Effects.is_on(b, "Rage") and ItemPlay.records(b).size() == tired and ItemPlay.my_turn == net._turn_key(), b.state)
		step.call()
		ok(year + "…and Next ends all three", not Effects.is_on(b, "Rage") and ItemPlay.records(b).is_empty() and not b.state.has("hunterGuard"), b.state)
	net.fight = {}
	net._buzz_turn()
	ItemPlay.my_turn = ""

# ---------- a hit called a miss, or its target dropped, while its question is up: nothing is paid ----------

func _still_a_hit(net) -> void:
	const ClassPlay := preload("res://core/class_play.gd")
	var axe := weapon("Greataxe", "1d12", "Slashing", ["Heavy", "Two-Handed"])
	var burn := {"resources": [{"name": "Fire's Burn", "max": 3, "used": 0, "reset": "long"}], "features": [{"name": "Fire's Burn", "kind": "species"}]}
	var slots := {"standard": [{"level": 1, "max": 4, "used": 0}, {"level": 2, "max": 3, "used": 0}]}
	var fighter := hero("Fighter", 5, [axe])
	var monk := hero("Monk", 5, [], "2024", {"features": [{"name": "Stunning Strike", "kind": "class"}], "abilities": {"str": {"base": 10}, "dex": {"base": 18}, "con": {"base": 12}, "wis": {"base": 16}},
		"resources": [{"name": "Focus Points", "max": 5, "used": 0, "reset": "short"}]})
	# [the question, its hero, what waits for the DM's word, the chip tapped, who mustn't drop meanwhile ("": it doesn't matter)]
	var asks := {
		"Divine Smite": ["_smite", hero("Paladin", 5, [axe], "2014", {"features": [{"name": "Divine Smite"}], "spellSlots": slots}), {"a": {"name": "Greataxe"}, "crit": false}, "1st · 2d8", "g1"],
		"Fire's Burn": ["_gift", hero("Fighter", 5, [axe], "2024", burn), {"crit": false}, "Use it · 1d10", "g1"],
		"Brutal Strike": ["_brutal", hero("Barbarian", 9, [axe], "2024", {"features": [{"name": "Rage"}, {"name": "Brutal Strike"}]}), {}, "Forceful Blow · Push it 15 ft", "g1"],
		"Superior Hunter's Prey": ["_prey", fighter, {"dice": "1d6", "turn": "x"}, "Grik", "g2"],
		"Potent Spellcasting": ["_vital", fighter, {"n": 5}, "You", ""],
		"Primal Strike": ["_strike", hero("Druid", 7), {"strike": "Primal Strike", "d": {"dice": "1d8", "type": "thunder", "picks": ["cold", "thunder"]}, "crit": false, "turn": "x"}, "Cold", "g1"],
		"Cleave": ["_cleave", fighter, {"a": atk(fighter, "Greataxe"), "turn": "x"}, "Grik", "g2"],
		"Stunning Strike": ["_after", monk, {"a": {"kind": "unarmed", "name": "Greataxe"}, "at": {"turns": true}, "turn": "x"}, "Do_Stun", "g1"]}
	for nm in asks:
		var q: Array = asks[nm]
		for how in ["stands", "miss", "down"]:
			var me: Dictionary = q[1].duplicate(true)
			_my_go(net, me)
			net.lock_off = true
			var sh = load("res://ui/sheet.gd").new().setup(me)
			root.add_child(sh)
			await _frames()
			var say := func(id: String, more := {}) -> void: net._log_merge({"id": id, "k": "hit", "from": "Greataxe (Eri)", "to": "Goblin", "to_id": "g1", "by_dev": net.device_id(), "miss": false, "down": false, "undone": false, "taken": 6}.merged(more, true))
			say.call("h1")
			var used := func() -> String: return JSON.stringify([me.get("resources"), me.get("spellSlots"), Rules.compute(me).hitPoints, net.my_turn().get("free_ft", 0), sh._preyed, sh._cleaved, sh._rider_used, sh._stunned])
			var before: String = used.call()
			sent(net)
			var w: Dictionary = {"name": "Greataxe", "ms": Time.get_ticks_msec(), "seen": [], "tg": net.table_token("g1").duplicate(), "line": "h1", "log": "h1"}.merged(q[2].duplicate(true), true)
			sh.call(q[0] + "_ask", w)
			await _frames(8)
			var chip: Control = root.find_child(q[3], true, false) if str(q[3]).begins_with("Do_") else _up(_label(q[3]))
			var up := chip != null
			if how == "miss" and nm != "Stunning Strike":  # (that card goes by itself then: tests/after_hit_check.gd)
				say.call("h1", {"miss": true})
			elif how == "down" and q[4] != "":
				net.table_token(q[4]).hp = 0
			await _frames()
			if is_instance_valid(chip):
				tap(chip)
				await _frames()
				tap(root.find_child("Send", true, false))
			await _frames(12)
			var went := attacks_in(sent(net)).size() > 0
			var paid: bool = used.call() != before
			var stands: bool = how == "stands" or (how == "down" and q[4] == "") or (how == "miss" and nm == "Stunning Strike")
			ok("%s: %s" % [nm, {"stands": "the hit stands, it goes", "miss": "called a miss while it was up: nothing spent, nothing sent", "down": "somebody dropped it while it was up: nothing spent, nothing sent"}[how]],
				up and (went or paid) == stands and (how != "miss" or stands or sh._missed.size() == 1), [up, went, paid, sh._missed.size()])
			sh.queue_free()
			await _frames()
	# …or while the player's own dice are typed.
	RollPad.set_real_dice(true)
	var rogue := hero("Rogue", 5, [axe], "2024", {"features": [{"name": "Sneak Attack"}]})
	var poisoned := hero("Fighter", 5, [axe], "2024", {"items": [axe, {"id": "p1", "name": "Poison, Basic", "quantity": 1}]})
	var coat := GearUse.coat(poisoned, GearUse.poison_of(poisoned, poisoned.items[1]), "Greataxe")
	var pads := {
		"Divine Smite": ["_smite_ask"] + asks["Divine Smite"].slice(1),
		"Fire's Burn": ["_gift_ask"] + asks["Fire's Burn"].slice(1),
		"Primal Strike": ["_strike_ask"] + asks["Primal Strike"].slice(1),
		"Sneak Attack": ["_sneak_ask", rogue, {"n": 3, "crit": false, "turn": "x", "typ": "piercing", "why": "Holt is beside it", "iff": false, "wm": ""}, "All"],
		"Poison": ["_coat_go", poisoned, {"coat": coat, "crit": false}, ""]}
	for nm in pads:
		var q: Array = pads[nm]
		var me: Dictionary = q[1].duplicate(true)
		_my_go(net, me)
		net.lock_off = true
		var sh = load("res://ui/sheet.gd").new().setup(me)
		root.add_child(sh)
		await _frames()
		var line := {"id": "h1", "k": "hit", "from": "Greataxe (Eri)", "to": "Goblin", "to_id": "g1", "by_dev": net.device_id(), "miss": false, "down": false, "undone": false, "taken": 6}
		net._log_merge(line.duplicate())
		var before := JSON.stringify([me.get("resources"), me.get("spellSlots"), me.state.get("itemsOn")])
		sent(net)
		sh.call(q[0], {"name": "Greataxe", "ms": Time.get_ticks_msec(), "seen": [], "tg": net.table_token("g1").duplicate(), "line": "h1"}.merged(q[2].duplicate(true), true))
		await _frames(8)
		tap(root.find_child("All", true, false) if q[3] == "All" else _up(_label(q[3])) if q[3] != "" else null)
		await _frames(12)
		var pad: Array = root.get_children().filter(func(x): return x.get_script() == RollPad)
		net._log_merge(line.merged({"miss": true}, true))
		for x in pad:
			x._finish({"n": 9, "total": 9})
		await _frames(12)
		ok(nm + ": called a miss while its dice are typed: nothing spent, nothing sent", pad.size() == 1 and attacks_in(sent(net)).is_empty() and JSON.stringify([me.get("resources"), me.get("spellSlots"), me.state.get("itemsOn")]) == before,
			[pad.size(), me.get("resources"), me.get("spellSlots")])
		sh.queue_free()
		await _frames()
	# A staff's charge, its dice typed while somebody else drops the goblin.
	var staff := {"id": "sw", "name": "Staff of Withering", "equipped": true, "requiresAttunement": true, "attuned": true, "charges": {"max": 3, "used": 0}}
	var me2 := hero("Fighter", 5, [staff], "2014")
	_my_go(net, me2)
	net.lock_off = true
	var sh2 = load("res://ui/sheet.gd").new().setup(me2)
	root.add_child(sh2)
	await _frames()
	net._log_merge({"id": "h1", "k": "hit", "from": "Staff of Withering (Eri)", "to": "Goblin", "to_id": "g1", "by_dev": net.device_id(), "miss": false, "down": false, "undone": false, "taken": 6})
	sent(net)
	sh2._after_ask({"name": "Staff of Withering", "a": {"kind": "weapon", "name": "Staff of Withering", "item": "sw"}, "at": {"turns": true}, "turn": "x", "ms": Time.get_ticks_msec(), "seen": [], "tg": net.table_token("g1").duplicate(), "line": "h1", "log": "h1"})
	await _frames(8)
	tap(root.find_child("Item_wither*", true, false))
	await _frames()
	tap(root.find_child("Send", true, false))
	await _frames(12)
	var pads2: Array = root.get_children().filter(func(x): return x.get_script() == RollPad)
	net.table_token("g1").hp = 0
	for x in pads2:
		x._finish({"n": 9, "total": 9})
	await _frames(12)
	ok("Staff of Withering: the goblin dropped while its dice are typed: no charge spent, nothing sent", pads2.size() == 1 and attacks_in(sent(net)).is_empty() and int(me2["items"][0].charges.used) == 0, [pads2.size(), me2["items"][0].charges])
	sh2.queue_free()
	await _frames()
	RollPad.set_real_dice(false)
	net.fight = {}
	net.lock_off = false
	net.combat_log = []

# ---------- a paladin's aura ends with the table, whoever ended it ----------

func _aura_gone(net) -> void:
	for how in ["the host ended it", "left by choice"]:
		var me := hero("Rogue", 5)
		var sv := int(Rules.compute(me).saves.wis.total)
		table_of(net, me)
		net.fight = {}
		net._aura_put({"n": 3, "by": "Gareth"})
		var there := int(Rules.compute(me).saves.wis.total)
		if how == "left by choice":
			net.stop()
		else:
			net._guest_message({"t": "bye"})
		ok("%s: Gareth's aura is off every save" % how, there == sv + 3 and int(Rules.compute(me).saves.wis.total) == sv and not me.state.has("aura") and net.role == "", [sv, there, me.state])
	# The app closed at the table: off as the sheet's opened at home.
	var me := hero("Rogue", 5, [], "2024", {"state": {"aura": {"n": 3, "by": "Gareth"}}})
	if OS.get_environment("CC_TABLE_PORTS") != "":  # (only on tests/all.sh's own network: it looks for tables)
		OS.set_environment("CC_NO_WATCH", "")
		net.watch(me, func(): pass, net)
		net.unwatch(net)
		OS.set_environment("CC_NO_WATCH", "1")
	else:
		me.state.erase("aura")
	ok("opened again away from the table: off too", not me.state.has("aura"), me.state)
	net.alert = {}

# ---------- who an area spell catches: the same on an upright phone and a wide map ----------

func _caught(net) -> void:
	var toks := _my_go(net)
	net.map_in = true
	toks[2].hp = 0  # Grik lies dead at 6,6
	toks[3].c = 25
	toks.append({"id": "holt", "name": "Holt", "owner": "holtdev", "c": 7, "r": 6})
	toks.append({"id": "horse", "name": "Star", "of": "holtdev", "steed": true, "art": "horse", "hp": 19, "hp_max": 19, "c": 7, "r": 5})
	toks.append({"id": "blade", "name": "Spiritual Weapon", "of": "holtdev", "c": 5, "r": 6})
	var spec := {"shape": "sphere", "size": 20, "range": 150, "from_self": false, "title": "Fireball · 8d6 fire"}
	var th: Dictionary = Themes.get_theme("obsidian")
	var q = MapStill.new()
	q.t = th
	var pic: Control = MapStill.make(net, net.ch, th, {})
	pic.size = Vector2(300, 300)
	q._ask_area(self, net, pic, {}, spec)
	root.add_child(q)
	await _frames()
	pic.aim = Vector2(6, 6)
	var ids: Array = pic.area_ids()
	ids.sort()
	ok("upright: the dead goblin and a summoned blade aren't ticked", ids == ["eri", "g1", "holt", "horse"], ids)
	ok("…nor in the list", _label_with("Star") != null and _label_with("Grik") == null and _label_with("Spiritual Weapon") == null, _labels(q).map(func(l): return l.text))
	var chosen := {}
	for id in ids:
		chosen[id] = true
	var place: Dictionary = q._result(chosen, pic.me_tok, spec, pic.area_now())
	var up := _sides(place.monsters, place.allies)
	var sh = load("res://ui/sheet.gd").new().setup(net.ch)
	root.add_child(sh)
	await _frames()
	sent(net)
	sh._send_area({"name": "Fireball", "level": 3}, place, 20, "fire", {"save_ab": "dex", "dc": 14, "half": true})
	await create_timer(1.5).timeout
	await _frames(8)
	ok("…the steed's damage goes to the DM", attacks_in(sent(net)).map(func(a): return str(a.to_id)) == ["g1", "horse"], net._out)
	sh.queue_free()
	q.queue_free()
	var mv = MapView.new().setup(net.ch, th)
	root.add_child(mv)
	await _frames()
	var p = load("res://ui/area_place.gd").new()
	p.mv = mv
	p.t = th
	p.spec = spec
	mv.add_child(p)
	p._start()
	p.origin = Vector2(6, 6)
	var inn: Array = p._inside()
	var wide := _sides(inn.filter(func(x): return x[2]).map(func(x): return x[1]), inn.filter(func(x): return not x[2]).map(func(x): return x[1]))
	ok("on the wide map: the dead one and the blade aren't in it", wide[0] == ["g1", "horse"] and wide[1] == ["eri", "holt"], wide)
	ok("…the same both ways", wide == up, [wide, up])
	mv.queue_free()
	net.fight = {}
	net.alert = {}
	await _frames()

func _sides(mons: Array, allies: Array) -> Array:
	return [mons, allies].map(func(l):
		var ids: Array = l.map(func(tk): return str(tk.id))
		ids.sort()
		return ids)

# ---------- "right beside you" doesn't name a monster under the fog ----------

func _in_the_fog(net) -> void:
	for wide in [false, true]:
		var toks := _my_go(net)
		net.map_in = true
		toks[3].c = 25
		var rec: Dictionary = net.ch.maps[0]
		rec.merge({"grid": {"x": 0.0, "y": 0.0, "w": 1.0 / 30, "h": 1.0 / 30, "across": 30, "down": 30}}, true)
		TargetPick._told = {}
		var mv = null
		if wide:
			mv = MapView.new().setup(net.ch, Themes.get_theme("obsidian"))
			root.add_child(mv)
			await _frames()
		var seen := [str(TargetPick.threat_near(self, "g3").get("id", "")), TargetPick.beside_count(self)]
		rec.merge({"fog": true, "rooms": [{"pts": [[6, 0], [30, 0], [30, 30], [6, 30]], "shown": false}]}, true)  # she's in its open doorway
		if wide:
			mv._fog_update(mv._tokens())
		var got := [TargetPick.threat_near(self, "g3"), TargetPick.beside_count(self)]
		var on := "on the wide map" if wide else "upright"
		ok("%s, no fog: the goblin beside you is a threat, two to choose from" % on, seen == ["g1", 2], seen)
		ok("%s, their room under the fog: neither is named or counted" % on, got == [{}, 0], got)
		if wide:
			mv.queue_free()
			await _frames()
	net.fight = {}

# ---------- a map whose doors are portcullises: a look and an arrow go through a shut one, a reach doesn't ----------

func _portcullis(net) -> void:
	for look in ["grate", "oak"]:
		var through: bool = look == "grate"
		var bard := hero("Bard", 6, [], "2024", {"features": [{"name": "Cutting Words"}], "resources": [{"name": "Bardic Inspiration", "max": 4, "used": 0, "reset": "long"}]})
		var toks := _my_go(net, bard)
		net.map_in = true
		var rec: Dictionary = net.ch.maps[0]
		rec.merge({"door_tex": look, "walls": [Walls.make(Vector2(6, 0), Vector2(6, 30), "door")], "light": "dim",
			"grid": {"x": 0.0, "y": 0.0, "w": 1.0 / 30, "h": 1.0 / 30, "across": 30, "down": 30}}, true)
		toks[1].merge({"name": "Imp", "art": "imp"}, true)
		var way := "through a shut portcullis" if through else "not through a shut oak door"
		ok("%s: the monster past it shows in an upright phone's list" % way, MapShade.hidden_ids(rec, false).has("g1") != through)
		var day := rec.duplicate(true)
		var lit := PackedByteArray()  # all of it seen before
		lit.resize(3600)
		lit.fill(1)
		day.merge({"light": "day", "fog": true, "explore": true, "seen": {"c0": 0, "r0": 0, "w": 60, "h": 60, "d": Marshalls.raw_to_base64(lit.compress(FileAccess.COMPRESSION_DEFLATE))}}, true)
		ok("…exploring by day too", MapShade.hidden_ids(day, false).has("g1") != through, MapShade.hidden_ids(day, false))
		ok("…a bow can aim at it", TargetPick.can_reach(self, "g1", 60) == through)
		ok("…a sword never", not TargetPick.can_reach(self, "g1", 5))
		var dark := rec.duplicate(true)
		dark.merge({"light": "dark", "lights": [{"at": [8.5, 5.5], "k": "torch"}]}, true)
		ok("…a torch past it lights your square", (Hide.gloom_at(dark, toks, toks[0], bard) != "dark") == through, Hide.gloom_at(dark, toks, toks[0], bard))
		net._cuts = {}
		net._log_merge({"k": "hit", "id": "cut" + look, "from": "Imp", "from_id": "g1", "to": "Holt", "to_dev": "dev2", "attack": "Sting", "roll": 17, "ac": 15, "dmg": 12, "taken": 12, "type": "piercing", "at": Time.get_unix_time_from_system()})
		await _frames()
		ok("…Cutting Words on its hit", net._cuts.has("cut" + look) == through, net._cuts)
		SenseCard.came(self, {"from": "Eri", "from_dev": net.device_id(), "text": Oath.COVER}, net)
		ok("…Divine Sense: it isn't behind total cover", (_label_with("behind a wall") == null and _label_with("Imp · fiend") != null) == through)
		root.find_child("SenseCard", true, false).free()
		var mv = MapView.new().setup(net.ch, Themes.get_theme("obsidian"))
		root.add_child(mv)
		await _frames()
		var mt: Array = mv._tokens()
		mt[1]["target"] = "eri"
		var shot: Dictionary = await DmCard._close_in(mv, mt[1], {"name": "Shortbow", "desc": "Ranged Weapon Attack: +4 to hit, range 80/320 ft., one target."}, {})
		ok("…a monster's bow", shot.ok == through, shot)
		var pt = PlayTest.new()
		pt.mv = mv
		pt.net = net
		ok("…a monster's bow in a play test, not its sword", pt._can(mt[1], mt[0], 12, true) == through and not pt._can(mt[1], mt[0], 1, false))
		pt.free()
		mv.queue_free()
		await _frames()
	net.fight = {}

# ---------- a player who isn't at the table isn't on the host's upright map ----------

func _not_here(net) -> void:
	var toks := _my_go(net)
	net.map_in = true
	net.role = "host"
	net.fight = {}
	net.away = {"dev3": {"char": "Kas", "name": "", "until": Time.get_ticks_msec() + 60000}}
	toks.append({"id": "holt", "name": "Holt", "owner": "dev2", "c": 7, "r": 6})  # never joined tonight
	toks.append({"id": "kas", "name": "Kas", "owner": "dev3", "c": 7, "r": 4})  # its screen is off
	var spec := {"shape": "sphere", "size": 20, "range": 150, "from_self": false, "title": "Fireball · 8d6 fire"}
	var th: Dictionary = Themes.get_theme("obsidian")
	var pic: Control = MapStill.make(net, net.ch, th, {})
	pic.size = Vector2(300, 300)
	pic.area_spec = spec
	pic.aim = Vector2(6, 6)
	var on: Array = pic.toks.map(func(tk): return str(tk.id))
	ok("the host's upright map: the absent player isn't on it, one whose screen is off is", not "holt" in on and "kas" in on, on)
	ok("…nor in a spell's area", not "holt" in pic.area_ids() and "kas" in pic.area_ids(), pic.area_ids())
	ok("…nor beside a goblin for Sneak Attack", TargetPick.ally_by(self, "g2") != "Holt", TargetPick.ally_by(self, "g2"))
	pic.free()
	var mv = MapView.new().setup(net.ch, th)
	root.add_child(mv)
	await _frames()
	var p = load("res://ui/area_place.gd").new()
	p.mv = mv
	p.t = th
	p.spec = spec
	mv.add_child(p)
	p._start()
	p.origin = Vector2(6, 6)
	var ids: Array = p._inside().map(func(x): return str(x[1].id))
	ok("…nor in one placed on the wide map", not "holt" in ids and "kas" in ids, ids)
	mv.queue_free()
	net.role = "guest"
	net.away = {}
	await _frames()

# ---------- a monster's CON save for its concentration or Undead Fortitude counts what any other does ----------

func _con_saves(net) -> void:
	var toks := _my_go(net)
	net.role = "host"
	net._guest_players = []
	net.away = {"dev1": {"char": "Eri", "name": "", "until": Time.get_ticks_msec() + 60000}}
	net.make_dm(net.my_id())
	toks[0].merge({"owner": "dev1"})
	toks[0].erase("me")
	net.fight.list[0].dev = "dev1"
	var g: Dictionary = toks[1]
	var why := "disadvantage: Eri's Staff of Withering"
	var wither := func(): Fight.mast_put(net.fight, "g1", {"p": "Wither", "by": "eri", "uid": "w1"})  # (gone when it drops)
	wither.call()
	var hit := func(dmg: int) -> Dictionary:
		for c in root.get_node("HitCards/Box").get_children() if root.has_node("HitCards/Box") else []:
			c.free()
		HitCard.player_attack(self, Themes.get_theme("obsidian"), {"who": "Eri", "dev": "dev1", "to_id": "g1", "attack": "Mace", "dmg": dmg, "type": "bludgeoning", "roll": 30, "nofx": true}, net)
		return root.get_node("HitCards/Box").get_child(-1).get_meta("s")
	g.merge({"name": "Zombie", "art": "zombie", "ed": "2024", "hp": 5, "hp_max": 15}, true)
	ok("a withered zombie's Undead Fortitude: disadvantage", str(hit.call(9).get("fort_line", "")).contains(why))
	g.hp = 5
	wither.call()
	net.combat_log = []
	net.hurt_token("g1", 9, "Fire", "fire")
	ok("…damage with no card too", str(net.combat_log).contains("disadvantage: Eri") and str(net.combat_log).contains("Staff of Withering"), net.combat_log)
	g.merge({"name": "Mage", "art": "mage", "hp": 40, "hp_max": 40}, true)
	wither.call()
	net.conc_put("g1", "Hold Person")
	var s: Dictionary = hit.call(3)
	ok("a withered mage's concentration: disadvantage", str(s.get("conc_line", "")).contains(why), s.get("conc_line"))
	net.conc_put("g1", "Hold Person")
	net.combat_log = []
	net.conc_hurt("g1", 3)
	ok("…damage with no card too", str(net.combat_log).contains("disadvantage: Eri") and str(net.combat_log).contains("Staff of Withering"), net.combat_log)
	Fight.entry(net.fight, "g1").erase("mast")
	toks[2].merge({"name": "Captain", "art": "hobgoblin-captain", "ed": "2024", "hp": 58}, true)
	net.conc_put("g1", "Hold Person")
	s = hit.call(3)
	ok("beside a hobgoblin captain: advantage", str(s.get("conc_line", "")).contains("advantage: Aura of Authority (Captain)"), s.get("conc_line"))
	for c in root.get_node("HitCards/Box").get_children():
		c.free()
	net.role = "guest"
	net.away = {}
	net.fight = {}

# ---------- damage as a turn starts, an aura's, a burst's: Petrified and a golem's Absorption count ----------

func _turn_harm(net) -> void:
	var toks := _my_go(net)
	net.role = "host"
	net._guest_players = []
	net.make_dm(net.my_id())
	var g: Dictionary = toks[1]
	var harm := func(n: int, type: String) -> Dictionary:
		var did := {"t": "", "hits": [], "toks": []}
		TurnDueUi._token(net, "g1", "Burning", {"name": "Burning", "type": type}, {"total": n, "parts": []}, did)
		return did
	Fight.entry(net.fight, "g1")["conds"] = [{"n": "Petrified"}]
	g.merge({"hp": 30, "hp_max": 30}, true)
	harm.call(10, "fire")
	ok("a petrified goblin takes half of its burning", int(g.hp) == 25, g.hp)
	TurnDueUi._burst_on(net, {"id": "g1", "name": "Goblin", "dev": ""}, {"name": "Death Burst", "from": "Magmin", "from_id": "g2", "ab": "dex", "dc": 40, "half": true, "type": "fire"}, {"total": 10, "parts": []}, {}, {"t": "", "hits": [], "toks": []}, 0, "u1")
	ok("…and of a burst", int(g.hp) == 20, g.hp)
	Fight.entry(net.fight, "g1")["conds"] = []
	g.merge({"name": "Iron Golem", "art": "iron-golem", "ed": "2014", "hp": 100, "hp_max": 210}, true)
	var did: Dictionary = harm.call(10, "fire")
	ok("an iron golem gets fire's 10 back", int(g.hp) == 110 and str(did.t).contains("it gets 10 HP back"), [g.hp, did])
	TurnDueUi.toks_back(net, did, "k")
	ok("…the DM's Undo takes them off again", int(g.hp) == 100, g.hp)
	ok("…and it's in a fire aura's list", TurnDue.near(net, toks[2], 5, {"type": "fire"}, false).any(func(x): return x.id == "g1"), TurnDue.near(net, toks[2], 5, {"type": "fire"}, false))
	net.role = "guest"
	net.fight = {}

# ---------- a DM who isn't the host: a monster back from 0 HP has its arrows again ----------

func _aims_back(net) -> void:
	var toks := _my_go(net, hero("Fighter", 5))
	net._dm = net.my_id()  # the DM, at a player's table
	toks[0].erase("me")
	toks[0]["owner"] = "dev1"
	toks[1].merge({"target": "eri", "hp_set": true}, true)
	var echo := func() -> Dictionary:  # the host's copy comes back, without what it doesn't know of
		var l: Array = net.ch.maps[0].tokens.map(func(tk):
			var x: Dictionary = tk.duplicate(true)
			for k in ["aims_was", "hp_set", "enc"]:
				x.erase(k)
			return x)
		net._got_tokens("m.png", l)
		return net.ch.maps[0].tokens[1]
	net.hurt_token("g1", 20, "Fire", "fire")
	var g: Dictionary = echo.call()
	ok("down: nobody aims at it, nor it at anybody", int(g.hp) == 0 and str(g.target) == "" and str(net.ch.maps[0].tokens[0].target) == "", net.ch.maps[0].tokens)
	ok("…its hit points set by hand still count as set", g.get("hp_set", false) == true, g)
	net.hurt_token("g1", -7, "Undo")
	g = echo.call()
	ok("…the kill undone: both arrows are back", str(g.target) == "eri" and str(net.ch.maps[0].tokens[0].target) == "g1", net.ch.maps[0].tokens)
	net._got_tokens("m.png", net.ch.maps[0].tokens.map(func(tk): return tk.merged({"aims_was": {"own": "holt", "at": []}})))
	ok("…and what they were before is forgotten, whatever the host still has", not net.ch.maps[0].tokens[1].has("aims_was"), net.ch.maps[0].tokens[1])
	net._dm = "dmdev"
	net.fight = {}

# ---------- a troll at 0 isn't dead yet: fire over it stops its Regeneration ----------

func _clinging(net) -> void:
	for y in ["2014", "2024"]:
		var toks := _my_go(net)
		net.map_in = true
		toks[1].merge({"name": "Troll", "art": "troll", "ed": y, "hp": 0, "hp_max": 84}, true)
		toks[2].hp = 0  # Grik lies dead beside it
		toks[3].c = 25
		var spec := {"shape": "sphere", "size": 20, "range": 150, "from_self": false, "title": "Fireball · 8d6 fire"}
		var th: Dictionary = Themes.get_theme("obsidian")
		var q = MapStill.new()
		q.t = th
		var pic: Control = MapStill.make(net, net.ch, th, {})
		pic.size = Vector2(300, 300)
		q._ask_area(self, net, pic, {}, spec)
		root.add_child(q)
		await _frames()
		pic.aim = Vector2(6, 6)
		var ids: Array = pic.area_ids()
		ids.sort()
		ok("%s, upright: a troll at 0 is in the Fireball, dead Grik isn't" % y, ids == ["eri", "g1"] and _label_with("Troll") != null and _label_with("Grik") == null, ids)
		pic._hid = [toks[1], toks[2]]
		ok("…one she doesn't see too", pic.area_hid().map(func(tk): return str(tk.id)) == ["g1"], pic.area_hid())
		q.queue_free()
		var mv = MapView.new().setup(net.ch, th)
		root.add_child(mv)
		await _frames()
		var p = load("res://ui/area_place.gd").new()
		p.mv = mv
		p.t = th
		p.spec = spec
		mv.add_child(p)
		p._start()
		p.origin = Vector2(6, 6)
		ok("…and on the wide map", _sides(p._inside().map(func(x): return x[1]), [])[0] == ["eri", "g1"], p._inside())
		mv.queue_free()
		# On the DM's card, then its turn.
		net.role = "host"
		net._guest_players = []
		net.away = {"dev1": {"char": "Eri", "name": "", "until": Time.get_ticks_msec() + 60000}}
		net.make_dm(net.my_id())
		toks[0].merge({"owner": "dev1"})
		toks[0].erase("me")
		net.fight.list[0].dev = "dev1"
		ok("…in a fire aura's list too", TurnDue.near(net, toks[2], 5, {"type": "fire"}, false).any(func(x): return x.id == "g1"))
		HitCard.player_attack(self, th, {"who": "Eri", "dev": "dev1", "to_id": "g1", "attack": "Fireball", "dmg": 28, "type": "fire", "save": true, "save_ab": "dex", "dc": 15, "half": true, "magic": true, "ed": y, "lv": 3, "nofx": true}, net)
		net.fight.cur = "g1"
		var r: Array = TurnDue.rows(net).filter(func(x): return x.kind == "regen")
		ok("…the DM's card, then its turn: no Regeneration, it dies", r.size() == 1 and r[0].dies and r[0].stopped, r)
		for c in root.get_node("HitCards/Box").get_children():
			c.free()
		net.role = "guest"
		net.away = {}
		await _frames()
	net.fight = {}

# ---------- a player who isn't at the table doesn't stand in the way on the host's upright map ----------

func _host_walks(net) -> void:
	var toks := _my_go(net)
	net.map_in = true
	net.role = "host"
	net.fight = {}
	for i in [1, 2, 3]:
		toks[i].c = 25
	toks.append({"id": "holt", "name": "Holt", "owner": "dev2", "c": 4, "r": 5})
	var up = load("res://ui/table_map.gd").new()
	up.t = Themes.get_theme("obsidian")
	root.add_child(up)
	await _frames()
	var me: Dictionary = net.ch.maps[0].tokens[0]
	var sq := Vector2i(4, 5)
	var rough := func() -> bool: return JSON.stringify(up._footing(net, me, sq)).contains("4, 5")
	var gone := [up._can_stand(net, sq, me), rough.call()]
	net.away = {"dev2": {"char": "Holt", "name": "", "until": Time.get_ticks_msec() + 60000}}
	var here := [up._can_stand(net, sq, me), rough.call()]
	ok("an absent player's square on the host's upright map: free, and no rough ground", gone == [true, false] and here == [false, true], [gone, here])
	net.away = {}
	up._free = true
	up._moving = true
	up._on_tap(sq, {})
	ok("…a tap goes there", Vector2i(int(me.c), int(me.r)) == sq, [me.c, me.r, net.alert])
	up.queue_free()
	net.role = "guest"
	net.alert = {}
	await _frames()

# ---------- the opportunity question: heard upright, it counts on the wide map; ↺ Reset and the turn's end close it ----------

func _wait_over(net) -> void:
	var th: Dictionary = Themes.get_theme("obsidian")
	var up = load("res://ui/table_map.gd").new()
	up.t = th
	root.add_child(up)
	var toks := _my_go(net)
	net.map_in = true
	toks[3].c = 25
	up._move_to(net, toks[0], Vector2i(3, 5))
	for id in net.opp_walk.asks.keys():
		net._combat_in("dmdev", {"t": "opp_said", "id": str(id), "yes": false})
	var mv = MapView.new().setup(net.ch, th)
	root.add_child(mv)
	await _frames()
	ok("let go upright, then the phone turned: the wide map doesn't ask again", mv._opp_check(net.ch.maps[0].tokens[0], Vector2i(5, 5), Vector2i(3, 5)).is_empty(), net.opp_walk)
	mv.queue_free()
	await _frames()
	var tui = load("res://ui/turn_ui.gd").new()
	tui.net = net
	tui.process_mode = Node.PROCESS_MODE_DISABLED
	root.add_child(tui)
	for how in ["↺ Reset", "the turn's end"]:
		toks = _my_go(net)
		toks[3].c = 25
		tui.ch = net.ch
		up._move_to(net, toks[0], Vector2i(3, 5))
		var was: bool = Opp.waits(net) and str(net.alert.text).ends_with("Waiting…")
		if how == "↺ Reset":
			tui._reset_move()
		else:
			net.fight.cur = "g1"
			net._buzz_turn()
		ok("%s, upright, the question still open: nothing waits, its line goes" % how, was and not Opp.waits(net) and not str(net.alert.get("text", "")).contains("Waiting"), [was, net.opp_walk, net.alert])
		toks = _my_go(net)
		toks[3].c = 25
		tui.ch = net.ch
		mv = MapView.new().setup(net.ch, th)
		root.add_child(mv)
		await _frames()
		mv._drop(mv._tokens()[0], Vector2i(3, 5))
		await _frames()
		was = not mv._opp_wait.is_empty() and _label_with("Waiting…") != null
		if how == "↺ Reset":
			tui._map = mv
			tui._reset_move()
			tui._map = null
		else:
			net.fight.cur = "g1"
			net.fight_changed.emit()
		await _frames()
		ok("…on the wide map too", was and mv._opp_wait.is_empty() and _label_with("Waiting…") == null, [was, mv._opp_wait])
		mv.queue_free()
		await _frames()
	# Another line up meanwhile stays.
	toks = _my_go(net)
	toks[3].c = 25
	up._move_to(net, toks[0], Vector2i(3, 5))
	net.say("rest", "A short rest?")
	net.fight.cur = "g1"
	net._buzz_turn()
	ok("…another message that came up meanwhile stays", not Opp.waits(net) and str(net.alert.get("text", "")) == "A short rest?", net.alert)
	tui.queue_free()
	up.queue_free()
	net.fight = {}
	net.alert = {}
	await _frames()

# ---------- a burst's line says a golem's Absorption ----------

func _golem_burst(net) -> void:
	var g: Dictionary = _my_go(net)[1]
	net.role = "host"
	net._guest_players = []
	net.make_dm(net.my_id())
	g.merge({"name": "Iron Golem", "art": "iron-golem", "ed": "2014", "hp": 100, "hp_max": 210}, true)
	var said: String = TurnDueUi._burst_on(net, {"id": "g1", "name": "Iron Golem", "dev": ""}, {"name": "Death Burst", "from": "Magmin", "from_id": "g2", "ab": "dex", "dc": 40, "half": true, "type": "fire"}, {"total": 10, "parts": []}, {}, {"t": "", "hits": [], "toks": []}, 0, "u1")
	ok("a Death Burst on an iron golem: its line says what it gets back", int(g.hp) == 110 and said == "Iron Golem fails, gets 10 HP back (Absorption)", [g.hp, said])
	net.role = "guest"
	net.fight = {}
