# A monster the DM hides by hand (ui/map_eye.gd; the user's picks A, B and D, 2026-12-25): Hide from players in the
# hold menu, the eye on the DM's map, an encounter that waits hidden, and what a player's device then shows: nothing
# on the map (flat, 3D, the phone held upright), a "?" in the turn order, no name in the lines, no light.
# CC_TABLE_CFG=OUT/t.cfg godot --headless --path . -s res://tests/map_eye_check.gd -- OUT_DIR
extends SceneTree

const MapView := preload("res://ui/map_view.gd")
const MapEye := preload("res://ui/map_eye.gd")
const MapMenu := preload("res://ui/map_menu.gd")
const EncPlace := preload("res://ui/enc_place.gd")
const MapPrep := preload("res://core/map_prep.gd")
const MapShade := preload("res://ui/fx/map_shade.gd")
const Walls := preload("res://core/walls.gd")
const Net := preload("res://core/table_net.gd")
const Themes := preload("res://ui/themes.gd")
const K := preload("res://ui/kit.gd")
const Fight := preload("res://core/fight.gd")
const SrdSpells := preload("res://core/srd_spells.gd")

const ALL_OF_THEM := 74
var ran := 0
var failed := 0

func ok(name: String, cond: bool, got = null) -> void:
	ran += 1
	print(("PASS " if cond else "FAIL ") + name + ("" if cond else "  got: " + str(got)))
	if not cond:
		failed += 1

func eq(name: String, got, want) -> void:
	ok(name, got == want, "%s, not %s" % [got, want])

func frames(n := 3) -> void:
	for k in n:
		await process_frame

func tap(c: Control) -> void:
	for down in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = down
		c.gui_input.emit(ev)

func words(n: Node) -> Array:
	return n.find_children("*", "Label", true, false).filter(func(l): return not l.is_queued_for_deletion()).map(func(l): return str(l.text)) if n != null else []

func row_of(n: Node, text: String) -> Control:
	for l in n.find_children("*", "Label", true, false):
		if str(l.text) == text and not l.is_queued_for_deletion():
			var c: Node = l
			while c != null and not (c is PanelContainer):
				c = c.get_parent()
			return c
	return null

func _initialize() -> void:
	load("res://tests/roll_tap.gd").on(self)  # the roll box's Roll, pressed
	_run.call_deferred()

func _run() -> void:
	var out: String = OS.get_cmdline_user_args()[0]
	load("res://ui/map_view_3d.gd").CFG_PATH = out.path_join("view.cfg")
	create_timer(50.0).timeout.connect(func():
		print("FAIL timed out")
		quit(2))
	var img := Image.create(800, 480, false, Image.FORMAT_RGB8)
	img.fill(Color(0.5, 0.45, 0.4))
	img.save_png(out.path_join("table-eye.png"))
	var rec := {"map": out.path_join("table-eye.png"), "table": true, "grid": {"across": 20, "down": 12, "x": 0.0, "y": 0.0, "w": 0.05, "h": 1.0 / 12.0},
		"tokens": [{"id": "p1", "name": "Eri", "owner": "d1", "c": 3, "r": 3, "color": "#c86fd6"},
			{"id": "g1", "name": "Grik (Goblin)", "art": "goblin", "c": 6, "r": 3, "hp": 7, "hp_max": 7, "light": "torch"},
			{"id": "g2", "name": "Snag (Goblin)", "art": "goblin", "c": 9, "r": 6, "hp": 7, "hp_max": 7}],
		"roster": [{"key": "bandit", "ed": ""}]}
	var dm := {"kind": "dm", "identity": {"name": "DM"}, "maps": [rec]}
	var th: Dictionary = Themes.get_theme("obsidian")
	var mv = MapView.new().setup(dm, th)
	root.add_child(mv)
	mv.size = Vector2(1000, 640)
	await frames(4)
	var toks: Array = mv._tokens()
	var g1: Dictionary = toks[1]
	var at := func(i: int) -> Vector2: return mv._token_pos(i, mv._tokens()[i], {})

	# ---- the DM: the hold menu, the eye ----
	MapMenu.open(mv, at.call(1))
	await frames()
	var menu: Node = mv.find_child("MapMenu", true, false)
	ok("a goblin's hold menu: Hide from players, only you see it", words(menu).has("Hide from players") and words(menu).has("only you see it"), words(menu))
	tap(row_of(menu, "Hide from players"))
	await frames()
	ok("hidden: the token keeps it, a note says how to show it", g1.get("hide") == true and words(mv._note_node).any(func(w): return w.begins_with("Grik is hidden. Tap the eye")), [g1, words(mv._note_node)])
	eq("the DM still has it: dimmed, tapped and dragged as ever, its eye on it", [mv._unseen(1), mv._fog_hides(1), mv._token_at(at.call(1)), mv._eye_mids().map(func(m): return m[0])], [true, false, 1, [1]])
	MapMenu.open(mv, at.call(0))
	await frames()
	ok("no Hide on a player's token", mv.find_children("MapMenu", "", true, false).size() > 0 and not words(mv._pop_node).has("Hide from players"), words(mv._pop_node))
	mv._close_pop()
	MapMenu.open(mv, at.call(1))
	await frames()
	ok("the same row: Show to players; no Show all for one", words(mv._pop_node).has("Show to players") and not words(mv._pop_node).any(func(w): return w.begins_with("Show all")), words(mv._pop_node))
	mv._close_pop()
	await frames()
	# A tap on the token opens its card; one on the eye shows it.
	var eye := func(i: int) -> Vector2:
		for m in mv._eye_mids():
			if m[0] == i:
				return MapEye.spot(m[1], m[2]).at
		return Vector2(-1, -1)
	eq("the middle of the token isn't its eye", MapEye.under(at.call(1), mv._eye_mids()), -1)
	for z in [0.35, 1.0, 2.5]:
		var small := [[7, Vector2(200, 200), 20.0 * z]]
		ok("the eye and the token each have their own place to tap, at %s size" % z, MapEye.under(MapEye.spot(small[0][1], small[0][2]).at, small) == 7 and MapEye.under(Vector2(200, 200), small) == -1 and MapEye.under(Vector2(195, 205), small) == -1)
	var p: Vector2 = eye.call(1)
	mv._down(p)
	mv._up(p)
	await frames()
	ok("one tap on the eye: the players see it; Undo on the note", g1.get("hide") == false and mv._eye_mids().is_empty() and mv._sel == -1 and words(mv._note_node) == ["The players see Grik now.", "Undo"], [g1, words(mv._note_node)])
	tap(mv._note_node.find_child("NoteUndo", true, false))
	await frames()
	ok("Undo: hidden again", g1.get("hide") == true)
	var twins: Array = load("res://core/token_copy.gd").copies(toks, g1, 1, 20, 12, Net.new_id)
	ok("a copy of a hidden one is hidden too", twins.size() == 1 and twins[0].get("hide") == true, twins)

	# ---- an encounter that waits hidden ----
	EncPlace.edit(mv, "")
	await frames()
	var ed: Control = mv.find_child("EncEdit", true, false)
	ok("a new encounter: Seen at once, or Hidden at first", ed != null and words(ed).has("Seen at once") and words(ed).has("Hidden at first") and words(ed).has("The players see them as soon as you bring them in."), words(ed))
	tap(row_of(ed, "Hidden at first"))
	await frames(5)
	var win: ScrollContainer = ed.get_parent()
	ok("…and Save is in sight, nothing to scroll", ed.get_combined_minimum_size().y <= win.size.y + 1.0, [ed.get_combined_minimum_size().y, win.size.y])
	ok("…picked: it says what happens", words(ed).any(func(w): return w.begins_with("They wait unseen.")), words(ed))
	for k in 3:
		tap(ed.find_child("Who_bandit_*", true, false).find_child("More", true, false))
	tap(ed.find_child("BtnSave", true, false))
	await frames()
	var en: Dictionary = MapPrep.encounters(rec)[0]
	ok("kept with the encounter", en.hide == true and MapPrep.count(en) == 3, en)
	en["box"] = [12, 2, 5, 5]
	MapPrep.put_encounter(rec, en)
	mv.area_place._finish()
	await frames()
	var rng := RandomNumberGenerator.new()
	rng.seed = 4
	var put: Array = EncPlace.start(mv, str(en.id)).bring(rng)
	await frames()
	ok("Bring them in: three, all hidden, and the note says so", put.size() == 3 and put.all(func(x): return x.get("hide") == true) and words(mv._note_node)[0].contains("3 brought in, hidden."), words(mv._note_node))
	var i0: int = mv._tokens().find(put[0])
	MapMenu.open(mv, at.call(i0))
	await frames()
	ok("one's hold menu: Show to players, and Show all 3 (not the goblin hidden by hand)", words(mv._pop_node).has("Show to players") and words(mv._pop_node).has("Show all 3"), words(mv._pop_node))
	mv._close_pop()
	await frames()
	MapEye.show(mv, put[0])
	await frames()
	ok("one shown: the note offers the other two", words(mv._note_node) == ["The players see %s now. 2 more are hidden." % MapEye._name(put[0]), "Show all"], words(mv._note_node))
	tap(mv._note_node.find_child("NoteUndo", true, false))
	await frames()
	ok("Show all: every one of them, the goblin still hidden", put.all(func(x): return x.get("hide") == false) and g1.get("hide") == true, put)
	en = MapPrep.encounter(rec, str(en.id))
	en["hide"] = false
	MapPrep.put_encounter(rec, en)
	put = EncPlace.start(mv, str(en.id)).bring(rng)
	ok("an encounter seen at once: none hidden", put.size() == 3 and not put.any(func(x): return x.get("hide", false)), put)

	# ---- 3D, the DM ----
	mv.set_view_mode("orbit")
	await frames(5)
	var v3 = mv._view3d
	var m3: Array = v3._eye_mids(v3._sq_px_3d())
	ok("3D: its eye there too, on the screen", m3.size() == 1 and m3[0][0] == 1 and Rect2(Vector2.ZERO, v3.size).has_point(m3[0][1]), m3)
	for down in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = down
		ev.position = MapEye.spot(m3[0][1], m3[0][2]).at
		ev.global_position = ev.position
		v3._on_gui_input(ev)
	await frames()
	ok("3D: a tap on it shows the goblin", g1.get("hide") == false, g1)
	MapEye.put(mv, [g1], true)
	mv.set_view_mode("2d")
	await frames()

	# ---- a player's device ----
	mv.queue_free()
	var net = Net.get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	var prec: Dictionary = rec.duplicate(true)
	prec.tokens = prec.tokens.slice(0, 3)
	prec.tokens[0].erase("owner")
	prec.tokens[0]["me"] = true
	prec.tokens[1]["c"] = 4  # right beside Eri
	var pc := {"id": "eri", "identity": {"name": "Eri"}, "maps": [prec]}
	net.role = "guest"
	net._dm = "dmdev"
	net.ch = pc
	net.map_in = true
	net.shared_file = load("res://core/map_photo.gd").map_file(prec)
	net.fight = {"on": true, "id": "f1", "round": 1, "cur": "g1", "list": [{"id": "g1", "name": "Grik (Goblin)", "art": "goblin", "init": 15, "conds": []}, {"id": "p1", "name": "Eri", "dev": net.device_id(), "init": 9, "conds": []},
		{"id": "g2", "name": "Snag (Goblin)", "art": "goblin", "init": 4, "conds": []}]}
	var mp = MapView.new().setup(pc, th)
	root.add_child(mp)
	mp.size = Vector2(1000, 640)
	await frames(4)
	eq("a player, a bright map with no fog: not drawn, can't be tapped, no eye; the other goblin is there", [mp._fog_hides(1), mp._token_at(mp._token_pos(1, mp._tokens()[1], {})) == 1, mp._eye_mids(), mp._fog_hides(2), mp._fog_hides(0)], [true, false, [], false, false])
	var tu = load("res://ui/turn_ui.gd").new()
	root.add_child(tu)
	tu.set_character(pc, "obsidian")
	tu.net = net
	tu._map = mp
	eq("the turn order: a ? without its picture", tu._seen_list(net.fight).map(func(e): return [e.name, e.get("art", "")]), [["?", ""], ["Eri", ""], ["Snag (Goblin)", "goblin"]])
	tu._map = null
	eq("…on the sheet too, with no map on the screen", tu._seen_list(net.fight).map(func(e): return e.name), ["?", "Eri", "Snag (Goblin)"])
	ok("the turn lock doesn't name it", net.act_block("attack") == "Not your turn: a hidden creature is up.", net.act_block("attack"))
	eq("the turn lines: a hidden creature; the others by name", [net.turn_name(net.fight.list[0], true), net.turn_name(net.fight.list[2])], ["A hidden creature", "Snag (Goblin)"])
	var TP = load("res://ui/target_pick.gd")
	eq("beside you, but no hint says so", [TP.threat_near(self, "g2"), TP.beside_count(self)], [{}, 0])
	prec["light"] = "dark"
	eq("its torch gives no light on a player's map; on the DM's it does", [MapShade.light_list(prec, prec.tokens, 5.0).size(), MapShade.light_list(prec, prec.tokens, 5.0, true).size()], [0, 1])
	prec["light"] = "day"
	mp.set_view_mode("orbit")
	await frames(5)
	ok("3D: not there", not mp._view3d._token_nodes.has("1|g1") and mp._view3d._token_nodes.has("2|g2"), mp._view3d._token_nodes.keys())
	var still = load("res://ui/map_still.gd").make(net, {}, th)
	eq("the phone held upright: not there", still.toks.map(func(x): return x.id) if still != null else null, ["p1", "g2"])
	if still != null:
		still.free()
	prec.tokens[1]["hide"] = false
	mp.set_view_mode("2d")
	await frames()
	eq("the DM shows it: on the map, by name in the order, and the hint is back", [mp._fog_hides(1), tu._seen_list(net.fight)[0].name, net.act_block("attack"), TP.beside_count(self)], [false, "Grik (Goblin)", "Not your turn: Grik (Goblin) is up.", 1])
	prec.tokens[0]["hide"] = true
	eq("a player's own token never hides", [mp._fog_hides(0), MapShade.veiled({"owner": "d2", "hide": true})], [false, false])
	prec.tokens[0].erase("hide")
	tu.queue_free()
	mp.queue_free()
	await frames()

	# ---- the DM at someone else's table: the host gets it ----
	var hch := {"id": "bo", "identity": {"name": "Bo"}, "maps": [prec]}
	net.role = "host"
	net.ch = hch
	net._dm_tokens([{"id": "g1", "c": 4, "r": 3, "hide": true}], [])
	ok("a guest DM hides it: the host's map has it", prec.tokens[1].get("hide") == true, prec.tokens[1])
	eq("…and passes it on to the others", net._tokens_for_guests(prec)[1].get("hide"), true)
	net._dm_tokens([{"id": "g1", "c": 4, "r": 3}], [])
	ok("a move alone keeps it hidden", prec.tokens[1].get("hide") == true)
	net._dm_tokens([{"id": "g1", "c": 4, "r": 3, "hide": false}], [])
	ok("shown again", not prec.tokens[1].has("hide"), prec.tokens[1])
	net._dm_tokens([{"id": "p1", "c": 3, "r": 3, "hide": true}], [])
	ok("never a player's token", not MapShade.veiled(prec.tokens[0]))
	await _player_secrets(net, rec, th)
	await _dm_side(net, rec, th)
	net.role = ""
	net.fight = {}
	if ran != ALL_OF_THEM:
		failed += 1
		print("FAIL %d checks ran, not %d: one crashed on the way (or ALL_OF_THEM is old)" % [ran, ALL_OF_THEM])
	print("map_eye: %d failed" % failed)
	quit(1 if failed else 0)

# What a guest's net sent: each message of kind t, to whichever device.
static func sent(net, kind: String) -> Array:
	var all: Array = net._out.map(func(b): return JSON.parse_string((b as PackedByteArray).get_string_from_utf8()) if b is PackedByteArray else b)
	return all.map(func(m): return m.m if m is Dictionary and m.get("m") is Dictionary else m).filter(func(m): return m is Dictionary and str(m.get("t", "")) == kind)

# ---- what a player's screen may not tell (the review of 280f08a, 2026-12-25): Grik is hidden, right beside Eri; Snag
# isn't, two squares off; Moss, an NPC, is hidden too ----
func _player_secrets(net, rec: Dictionary, th: Dictionary) -> void:
	var r2: Dictionary = rec.duplicate(true)
	r2["light"] = "day"
	r2["tokens"] = [{"id": "p1", "name": "Eri", "me": true, "c": 3, "r": 3, "color": "#c86fd6", "target": "g1"},
		{"id": "g1", "name": "Grik (Goblin)", "art": "goblin", "c": 4, "r": 3, "hp": 7, "hp_max": 7, "hide": true},
		{"id": "g2", "name": "Snag (Goblin)", "art": "goblin", "c": 5, "r": 3, "hp": 7, "hp_max": 7},
		{"id": "n1", "name": "Moss", "npc": "moss", "c": 3, "r": 5, "hide": true}]
	var toks: Array = r2.tokens
	var pc := {"id": "eri", "meta": {"rules": "2014"}, "identity": {"name": "Eri"}, "classes": [{"name": "Wizard", "level": 17, "hitDie": 6, "hitDiceUsed": 0}], "maps": [r2],
		"abilities": {"str": {"base": 10}, "dex": {"base": 12}, "con": {"base": 14}, "int": {"base": 16}, "wis": {"base": 10}, "cha": {"base": 10}},
		"items": [], "features": [], "modifiers": [], "resources": [], "hp": {"base": 60}, "speeds": {"walk": 30}, "state": {}, "spellSlots": {"standard": []},
		"spells": ["Fireball", "Sleep", "Prismatic Spray"].map(func(n): return SrdSpells.find(n, "2014").duplicate(true).merged({"source": "Wizard", "prepared": true}, true))}
	net.role = "guest"
	net._dm = "dmdev"
	net._guest_players = [{"id": "dmdev", "name": "Gabe", "dm": true}, {"id": net.device_id(), "name": "Eri"}]
	net.save_cb = func(): pass
	net.ch = pc
	net.map_in = true
	net.lock_off = true
	net.shared_file = load("res://core/map_photo.gd").map_file(r2)
	net.fight = {"on": true, "id": "f2", "round": 1, "cur": "p1", "list": [{"id": "p1", "name": "Eri", "dev": net.device_id(), "init": 15, "conds": []}, {"id": "g1", "name": "Grik (Goblin)", "art": "goblin", "dev": "", "init": 9, "conds": []},
		{"id": "g2", "name": "Snag (Goblin)", "art": "goblin", "dev": "", "init": 4, "conds": []}, {"id": "n1", "name": "Moss", "dev": "", "init": 2, "conds": []}]}
	var mp = MapView.new().setup(pc, th)
	root.add_child(mp)
	mp.size = Vector2(1000, 640)
	var ss = load("res://ui/sheet.gd").new().setup(pc)
	root.add_child(ss)
	await frames(4)
	var log_of := func() -> String: return JSON.stringify(sent(net, "log"))

	# The map: aiming, the card, the banner, effects.
	eq("nobody aims at a hidden one by a tap; at the other goblin, yes", [mp._can_aim(1), mp._can_aim(2)], [false, true])
	eq("aimed at before it was hidden: no target now, so nothing names it", net.my_target(), {})
	toks[1]["hide"] = false
	eq("…shown again: still the target", str(net.my_target().get("id", "")), "g1")
	mp._sel = 1
	mp._show_token_bar()
	ok("(seen: a tap opens its row)", mp._sel == 1 and words(mp).has("Grik (Goblin)"), words(mp))
	toks[1]["hide"] = true
	mp._show_token_bar()
	await frames()
	ok("its row on the map goes when the DM hides it", mp._sel == -1 and not words(mp).any(func(w): return w.contains("Grik")), [mp._sel, words(mp)])
	mp._bursts.clear()
	var swirl := {"k": "fx", "fx": "teleport_swirl", "what": "Misty Step", "tid": "g1", "c": 4, "r": 3, "c2": 8, "r2": 3}
	swirl.fx = load("res://ui/fx/spell_fx.gd").pick("Misty Step", "teleport")
	mp._one_landed(swirl, net)
	var hid_n: int = mp._bursts.size()
	mp._one_landed(swirl.merged({"tid": "g2"}, true), net)
	ok("an effect on a hidden one doesn't play; on the other it does", hid_n == 0 and mp._bursts.size() == 2, [hid_n, mp._bursts.size()])
	mp._bursts.clear()

	# Leaving its reach: the DM is asked, the player neither stopped nor told.
	net._out.clear()
	toks[2]["c"] = 12
	mp._drop(toks[0], Vector2i(3, 7))
	await frames()
	var asks := sent(net, "opp_ask")
	eq("leaving a hidden one's reach: the move goes on, not a word", [toks[0].r, mp._opp_wait, words(mp).filter(func(w): return w.contains("reach"))], [7, {}, []])
	ok("…and the DM is asked, told that the player doesn't know", asks.size() == 1 and str(asks[0].q.foe_id) == "g1" and asks[0].q.get("quiet") == true, asks)
	toks[0]["r"] = 3
	toks[2]["c"] = 4
	toks[2]["r"] = 4
	net._out.clear()
	mp._drop(toks[0], Vector2i(3, 7))
	await frames()
	asks = sent(net, "opp_ask")
	ok("one you see beside it: stopped and told of that one only", mp._opp_wait.get("asks", {}).size() == 1 and asks.filter(func(m): return m.q.get("quiet", false) != true).map(func(m): return m.q.foe_id) == ["g2"]
		and words(mp).any(func(w): return w.contains("Snag")) and not words(mp).any(func(w): return w.contains("Grik")), [asks, words(mp)])
	mp._opp_wait = {}
	toks[0].merge({"c": 3, "r": 3}, true)
	toks[2].merge({"c": 5, "r": 3}, true)

	# The sheet: a spell's area, Sleep's pool, Prismatic Spray, a bow, Cleave, who a heal or Help is for.
	var idx := func(n: String) -> Dictionary: return ss.s.spells.filter(func(x): return str(x.name) == n)[0]
	var place := {"origin": Vector2(4, 3), "mid": Vector2(4, 3), "feet": 20, "area": {"shape": "sphere", "size": 20, "at": Vector2(4, 3)}, "monsters": [toks[1], toks[2]], "allies": [], "safe": {}, "from": null}
	net._out.clear()
	ss._send_area(idx.call("Fireball"), place, 24, "fire", {"save_ab": "dex", "dc": 17, "half": true})
	await frames()
	var at_dm := sent(net, "attack").map(func(m): return [m.r.to_id, m.r.get("unseen", false), m.r.get("seen", false)])
	eq("a Fireball: both go to the DM, the hidden one as unseen", at_dm, [["g1", true, false], ["g2", false, false]])
	var line: Dictionary = sent(net, "log").map(func(m): return m.e).filter(func(e): return str(e.get("k", "")) == "area")[0]
	eq("…its line names only the one you see", [line["in"], line.in_ids], [["Snag (Goblin)"], ["g2"]])
	net._out.clear()
	ss._send_area(idx.call("Sleep"), place, 0, "", {"cond": ["Unconscious"], "save_only": true, "pool": 20, "unmoved": []})
	await frames()
	var pool: Dictionary = sent(net, "attack")[0].r
	ok("Sleep: the DM's device gets both, the hidden one marked", pool.ids == ["g1", "g2"] and pool.marks.keys() == ["g1"] and pool.marks.g1.unseen == true and not log_of.call().contains("Grik"), [pool, log_of.call()])
	var rays: Dictionary = await ss._prismatic(idx.call("Prismatic Spray"), place)
	ok("Prismatic Spray: a ray for each, and nothing said of the hidden one", rays.each.keys().size() == 2 and rays.each.has("g1") and str(rays.lines).contains("Snag") and not str(rays.lines).contains("Grik"), rays)
	toks[0]["target"] = "g2"
	var bow := {"name": "Shortbow", "kind": "weapon", "ranged": true, "notes": "Range 80/320"}
	toks[2]["c"] = 7
	ok("a bow with a hidden one beside you: no hint", not str(ss._target_fx(bow)).contains("within 5 ft"), ss._target_fx(bow))
	toks[1].erase("hide")
	ok("…(shown, there is)", str(ss._target_fx(bow)).contains("Grik (Goblin) is within 5 ft"), ss._target_fx(bow))
	toks[2]["c"] = 5
	var axe := {"name": "Greataxe", "kind": "weapon", "notes": "Heavy"}
	toks[2]["c"] = 4
	toks[2]["r"] = 4
	eq("Cleave: the goblin beside the first", ss._cleave_foes(net, toks[2], axe).map(func(x): return x.id), ["g1"])
	toks[1]["hide"] = true
	eq("…not when it's hidden", ss._cleave_foes(net, toks[2], axe), [])
	var ids := func() -> Array: return load("res://core/heal_to.gd").targets(net, pc, 60).filter(func(x): return x.kind == "token").map(func(x): return x.id)
	eq("who a heal can go to: not the hidden ones", ids.call(), ["g2"])
	var tu = load("res://ui/turn_ui.gd").new()
	root.add_child(tu)
	tu.set_character(pc, "obsidian")
	tu.net = net
	tu._map = mp
	eq("who Help can go to: not a hidden NPC", tu._help_npcs("g2"), [])
	toks[3]["hide"] = false
	eq("…shown, yes", tu._help_npcs("g2").map(func(e): return e.name), ["Moss"])
	toks[3]["hide"] = true
	tu.queue_free()
	net.fight.cur = "g1"
	ok("a saved fight doesn't say whose turn it was", Net.fight_at_text({"fight": net.fight}) == "Round 1, a hidden creature's turn", Net.fight_at_text({"fight": net.fight}))
	net.fight.cur = "p1"

	# The phone held upright: an area holds it, unsaid; its square stays lit, a tap there says someone's there.
	var still_of := load("res://ui/map_still.gd")
	var pic: Control = still_of.make(net, pc, th, {})
	pic.size = Vector2(400, 300)
	var q = still_of.new()
	q.t = th
	var spec := {"shape": "sphere", "size": 20, "range": 150, "title": "Fireball · 8d6 fire"}
	var ticked := {}
	q._ask_area(self, net, pic, ticked, spec)
	root.add_child(q)
	await frames(2)
	pic.tapped.emit(Vector2i(4, 3), {})
	await frames()
	ok("upright: a Fireball over both ticks and lists only the one you see", not ticked.has("g1") and ticked.has("g2") and not words(q).any(func(w): return w.contains("Grik")), [ticked, words(q)])
	eq("…and holds the hidden ones too", q._result({"g2": true}, pic.me_tok, spec, pic.area_now()).monsters.map(func(x): return x.id), ["g2", "g1", "n1"])
	q.queue_free()
	var tm = load("res://ui/table_map.gd").new()
	tm._pic = still_of.make(net, pc, th, {})
	tm.t = th
	eq("upright: its square is lit like any; the goblin you see has its own", [tm._can_stand(net, Vector2i(4, 3), toks[0]), tm._can_stand(net, Vector2i(4, 4), toks[0])], [true, false])
	root.add_child(tm)
	tm._pic = still_of.make(net, pc, th, {})
	tm._moving = true
	tm._reach = {Vector2i(4, 3): true}
	tm._on_tap(Vector2i(4, 3), {})
	eq("…a tap there: someone's there, and you stay", [toks[0].c, str(net.alert.get("text", ""))], [3, "Someone's there already: you can't stop on the same square."])
	tm.queue_free()
	ss.queue_free()
	mp.queue_free()
	await frames()

# ---- the DM's side: the eye among its neighbours, Undo with new copies, its own lines ----
func _dm_side(net, rec: Dictionary, th: Dictionary) -> void:
	var small := [[0, Vector2(200, 200), 8.0 * K.S]]
	var eye: Vector2 = MapEye.spot(small[0][1], small[0][2]).at
	var near := Vector2(200, 200) + Vector2(20, -20) * K.S  # the square up and to the right, on a map of small squares
	eq("small squares: a tap on the neighbour is the neighbour's, on the eye the eye's", [MapEye.under(near, small, [Vector2(200, 200), near]), MapEye.under(eye, small, [Vector2(200, 200), near])], [-1, 0])
	var r3: Dictionary = rec.duplicate(true)
	r3["tokens"] = [{"id": "p1", "name": "Eri", "owner": "d1", "c": 3, "r": 3}, {"id": "g1", "name": "Grik (Goblin)", "art": "goblin", "c": 6, "r": 3, "hp": 7, "hp_max": 7, "hide": true}]
	var dm := {"kind": "dm", "identity": {"name": "DM"}, "maps": [r3]}
	net.role = "host"
	net.ch = dm
	net.peers = {}
	net.shared_file = load("res://core/map_photo.gd").map_file(r3)
	var mv = MapView.new().setup(dm, th)
	root.add_child(mv)
	mv.size = Vector2(1000, 640)
	await frames(4)
	ok("(the DM here, the goblin hidden)", net.is_dm() and mv._eye_mids().size() == 1, [net.is_dm(), mv._eye_mids()])
	# In 2D and 3D the taps go through the same rule, with every token's middle.
	var g: Dictionary = mv._tokens()[1]
	MapEye.show(mv, g)
	await frames()
	r3.tokens = r3.tokens.duplicate(true)  # the host's list came again
	tap(mv._note_node.find_child("NoteUndo", true, false))
	ok("Undo after the table's list came anew: hidden on the map there is now", mv._tokens()[1].get("hide") == true, mv._tokens()[1])
	net.combat_log.clear()
	mv._jump_said(mv._tokens()[1], Vector2i(6, 3), Vector2i(9, 3), "Misty Step")
	eq("a hidden one teleports: no line, no swirl", net.combat_log.size(), 0)
	mv._jump_said(mv._tokens()[0], Vector2i(3, 3), Vector2i(5, 3), "Misty Step")
	eq("…a player: there is", net.combat_log.size(), 1)
	net.fight = {"on": true, "id": "f3", "round": 1, "cur": "p1", "list": [{"id": "p1", "name": "Eri", "dev": "d1", "init": 15, "conds": []}, {"id": "g1", "name": "Grik (Goblin)", "art": "goblin", "dev": "", "init": 9, "conds": []}]}
	net.away = {"d1": {"char": "Eri", "name": "phone"}}  # (at the table, so her token isn't on the bench)
	var leaves := func() -> int: return mv._opp_check(mv._tokens()[1], Vector2i(4, 3), Vector2i(8, 3), [], true).get("foes", []).size()
	var unasked: int = leaves.call()
	mv._tokens()[1]["hide"] = false
	eq("a hidden one leaving a player's reach: nobody is asked; seen, she is", [unasked, leaves.call()], [0, 1])
	mv._tokens()[1]["hide"] = true
	net.away = {}
	net.combat_log.clear()
	net.fight_op({"op": "cond", "id": "g1", "n": "Prone", "on": true, "secret": true})
	net.fight_op({"op": "cond", "id": "g1", "n": "Poisoned", "on": true})
	eq("a line for the DM alone has its name; one for everybody doesn't", net.combat_log.map(func(e): return [e.text.get_slice(":", 0), e.get("dm_only", false)]), [["Grik (Goblin)", true], ["A hidden creature", false]])
	# The question about a hidden one: it says the player wasn't told, and what's said of it is the DM's.
	var card = load("res://ui/opp_card.gd").open(self, net, {"id": "o1", "mover": "Eri", "mover_id": "p1", "foe": "Grik (Goblin)", "foe_id": "g1", "from_dev": "d1", "quiet": true})
	await frames()
	ok("the DM's question says the player wasn't told", card != null and words(card).any(func(w): return w.contains("they weren't told")), words(card))
	net.combat_log.clear()
	if card != null:
		card._answer(false)
	ok("…and its line is the DM's alone", net.combat_log.size() == 1 and net.combat_log[0].get("dm_only") == true, net.combat_log)
	# Sleep's pool on the DM's card: the marked one unseen.
	net.combat_log.clear()
	load("res://ui/hit_card.gd").pool_attack(self, th, {"who": "Eri", "attack": "Sleep", "to_id": "", "dmg": 0, "type": "", "pool": 30, "ids": ["g1"], "marks": {"g1": {"unseen": true, "seen": false}}, "cond": ["Unconscious"], "nofx": true, "dev": "d1", "magic": true}, net)
	await frames()
	ok("Sleep's pool: the hidden one's lines are the DM's alone", net.combat_log.size() > 0 and net.combat_log.all(func(e): return e.get("dm_only", false) == true), net.combat_log)
	for n in root.get_children():
		if n.name.begins_with("HitCards") or n.name.begins_with("OppCard"):
			n.queue_free()
	mv.queue_free()
	await frames()
