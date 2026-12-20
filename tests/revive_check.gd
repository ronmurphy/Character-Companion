# Back from the dead (the user, 2026-12-16: "a player is rolling death saves and a player casts heal
# wounds, would that bring them back? … we may need to adjust the game for any spell that brings back
# a char"; my pick A with D of mockups/shots/app/revive-options.jpg). Healing does nothing to the dead
# (it brought them back); Revivify (within a minute), Raise Dead, Resurrection and True Resurrection
# cast on a dead player, or the DM's Bring back, bring them back on their own device; the DM can
# Undo it. Run through tests/all.sh (revive), in its own HOME.
extends SceneTree

const Play := preload("res://core/play.gd")
const HealTo := preload("res://core/heal_to.gd")
const MapView := preload("res://ui/map_view.gd")
const DmCard := preload("res://ui/dm_card.gd")
const Themes := preload("res://ui/themes.gd")
const RollPad := preload("res://ui/roll_pad.gd")

var fails := 0

func ok(what: String, good: bool, got = "") -> void:
	print(("PASS " if good else "FAIL ") + what + ("" if good else "  got: " + str(got)))
	if not good:
		fails += 1

func _initialize() -> void:
	_run.call_deferred()

func tap(c: Control) -> void:
	for down in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = down
		c.gui_input.emit(ev)

static func _dead(id := "er", name := "Eri") -> Dictionary:
	return {"id": id, "identity": {"name": name}, "classes": [{"name": "Cleric", "level": 5, "hitDie": 8}], "abilities": {}, "items": [], "spells": [],
		"hp": {"base": 30}, "state": {"damage": 30, "deathSaves": {"success": 1, "fail": 3},
			"conditions": [{"name": "Unconscious"}, {"name": "Prone"}], "downConds": ["Unconscious", "Prone"]}}

func _hp(c: Dictionary) -> int:
	return int(load("res://core/engine.gd").compute(c).hitPoints.current)

func _sent(net, t: String) -> Array:
	var out := []
	for b in net._out:
		var m = JSON.parse_string(b.get_string_from_utf8()) if b is PackedByteArray else b
		if m is Dictionary and m.get("m") is Dictionary and str(m.m.get("t", "")) == t:
			out.append(m.m)
	return out

func _run() -> void:
	var out: String = OS.get_cmdline_user_args()[0]
	# The rules (both editions).
	var eri := _dead()
	ok("dead: healing is blocked, with the reason", Play.heal_blocked(eri) == Play.DEAD_NO_HEAL)
	var down := _dead()
	down.state.deathSaves = {"success": 0, "fail": 2}
	ok("down (dying): healing works", Play.heal_blocked(down) == "")
	ok("a heal on yourself while dead: nothing, and why", str(HealTo.give(null, eri, {"kind": "me"}, 8, "Healing").get("line", "")) == Play.DEAD_NO_HEAL and _hp(eri) == 0)
	var r := Play.revive(eri, "Revivify")
	ok("Revivify: back with 1 HP, saves cleared", _hp(eri) == 1 and Play.death_state(eri) == "" and Play.death_saves(eri) == {"success": 0, "fail": 0}, [_hp(eri), eri.state])
	ok("…awake, still lying down", not Play.has_condition(eri, "Unconscious") and Play.has_condition(eri, "Prone"), eri.state.get("conditions"))
	ok("…no penalty", Play.back_minus(eri) == 0 and int(r.minus) == 0)
	ok("not dead: nothing to bring back", Play.revive(eri, "Revivify").is_empty())
	Play.unrevive(eri, r.was)
	ok("the DM's Undo: dead again, as before", Play.death_state(eri) == "dead" and int(Play.death_saves(eri).success) == 1 and Play.has_condition(eri, "Unconscious"), eri.state)
	r = Play.revive(eri, "Raise Dead")
	ok("Raise Dead: 1 HP and −4", _hp(eri) == 1 and Play.back_minus(eri) == 4)
	var fx: Dictionary = Play.d20_effects(eri, "attack")
	ok("−4 on an attack roll, said why", int(fx.minus) == 4 and str(fx.minus_why) == "back from the dead", fx)
	ok("…on a save and a check too", int(Play.d20_effects(eri, "save", "con").minus) == 4 and int(Play.d20_effects(eri, "check", "wis").minus) == 4)
	Play.long_rest(eri)
	ok("a long rest: −3", Play.back_minus(eri) == 3)
	for i in 3:
		Play.long_rest(eri)
	ok("three more: gone", Play.back_minus(eri) == 0 and not eri.state.has("backMinus"))
	var mo := _dead("mo", "Mo")
	Play.revive(mo, "resurrection")
	ok("Resurrection (any case): all hit points, −4", _hp(mo) == 30 and Play.back_minus(mo) == 4, [_hp(mo), Play.back_minus(mo)])
	var tr := _dead("tr", "Tru")
	Play.revive(tr, "True Resurrection")
	ok("True Resurrection: all hit points, no penalty", _hp(tr) == 30 and Play.back_minus(tr) == 0)
	ok("Cure Wounds isn't one of them", Play.revive_spell("Cure Wounds").is_empty() and not Play.revive_spell("Revivify").is_empty())

	# The heal list (ui/heal_pick.gd): a dead player is greyed, says why, and can't be picked (the
	# healer's slot kept); one who's down says a heal brings them up.
	var hp_pick = load("res://ui/heal_pick.gd").new()
	hp_pick.t = Themes.get_theme("obsidian")
	var row_dead: Control = hp_pick._row({"kind": "player", "id": "devE", "name": "Eri", "ft": -1, "state": "dead"})
	var row_down: Control = hp_pick._row({"kind": "player", "id": "devB", "name": "Bram", "ft": -1, "state": "down"})
	var said := func(c: Control, text: String): return c.find_children("*", "Label", true, false).any(func(l): return str(l.text) == text)
	ok("heal list: dead, said, greyed, not tappable", said.call(row_dead, "dead: healing can't bring them back") and row_dead.modulate.a < 0.9 and row_dead.gui_input.get_connections().is_empty())
	ok("heal list: down, a heal brings them up, tappable", said.call(row_down, "at 0 HP: any healing brings them back up") and not row_down.gui_input.get_connections().is_empty())
	row_dead.free()
	row_down.free()
	hp_pick.free()

	# At the table: a heal that reaches a dead player does nothing; the history says so.
	var net = load("res://core/table_net.gd").get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.role = "guest"
	net._dm = "dmdev"
	net.ch = _dead()
	net._heal_in({"id": "h1", "from": "Holt", "what": "Cure Wounds", "n": 9})
	ok("Cure Wounds on a dead player: no hit points", _hp(net.ch) == 0 and Play.death_state(net.ch) == "dead")
	ok("…the history: no effect, dead", net.log_entry("h1").get("dead", false) == true and int(net.log_entry("h1").get("got", -1)) == 0, net.log_entry("h1"))
	# Brought back on their own device.
	net._revive_in("Holt", "Revivify")
	ok("Holt's Revivify on Eri's device: 1 HP", _hp(net.ch) == 1 and Play.death_state(net.ch) == "")
	var rid: String = net.last_revive(net.device_id())
	ok("…a history line the DM can Undo", rid != "" and str(net.log_entry(rid).get("text", "")).begins_with("Holt's Revivify brought Eri back to life: 1 HP"), net.log_entry(rid))
	net._revive_fix_in(rid)
	ok("the DM's Undo: dead again", Play.death_state(net.ch) == "dead" and net.log_entry(rid).get("undone", false))
	# When they died: kept while dead (Revivify's minute), gone once alive.
	net.fight = {"on": true, "id": "f1", "round": 3, "cur": "x", "list": []}
	net._died_watch("dead")
	ok("died in round 3 of this fight: kept", net.ch.state.get("died", {}).get("round", 0) == 3 and str(net.ch.state.died.fight) == "f1", net.ch.state.get("died"))
	net._died_watch("")
	ok("alive: forgotten", not net.ch.state.has("died"))
	# The DM's Undo keeps when they died, so Revivify's minute doesn't start again (Codex's review).
	net.ch = _dead()
	net.ch.state["died"] = {"fight": "f1", "round": 3, "at": 100.0}
	net._revive_in("Holt", "Revivify")
	rid = net.last_revive(net.device_id())
	ok("revived: when they died, gone", Play.death_state(net.ch) == "" and not net.ch.state.has("died"))
	net._revive_fix_in(rid)
	net._died_watch("dead")
	ok("…the DM's Undo: dead again, still died in round 3", Play.death_state(net.ch) == "dead" and int(net.ch.state.get("died", {}).get("round", 0)) == 3, net.ch.state.get("died"))

	# The caster's list (ui/turn_ui.gd revive): Eri died two rounds ago, Kip fourteen.
	var me: String = net.device_id()
	net.ch = {"id": "ho", "identity": {"name": "Holt"}, "classes": [{"name": "Cleric", "level": 5}], "abilities": {}, "items": [], "spells": []}
	net.fight = {"on": true, "id": "f1", "round": 17, "cur": "p1", "list": [{"id": "p1", "name": "Holt", "dev": me},
		{"id": "p2", "name": "Eri", "dev": "devE", "ds": {"state": "dead", "fail": 3, "died": 15}},
		{"id": "p3", "name": "Kip", "dev": "devK", "ds": {"state": "dead", "fail": 3, "died": 3}},
		{"id": "p4", "name": "Bram", "dev": "devB", "ds": {"state": "down", "fail": 1}}]}
	var tu = load("res://ui/turn_ui.gd").new()
	tu.t = Themes.get_theme("obsidian")
	tu.net = net
	tu.ch = net.ch
	root.add_child(tu)
	await process_frame
	ok("who's dead: Eri and Kip, not Bram (down)", tu.dead_players().map(func(e): return str(e.name)) == ["Eri", "Kip"], tu.dead_players())
	ok("Revivify with someone dead: cast", tu.revive_why_not() == "")
	tu.revive("Revivify")  # read at once: with no sheet under it, the panel clears itself a frame later
	var who: Node = tu.find_child("ReviveWho", true, false)
	ok("Eri in time (round 15, now 17): a chip; Kip too late, said", who != null and who.find_child("Revive_devE", true, false) != null and who.find_child("Revive_devK", true, false) == null
		and tu.find_children("*", "Label", true, false).any(func(l): return str(l.text).begins_with("Too late for Revivify: Kip (died 14 rounds ago)")))
	net._out = []
	if who != null:
		tap(who.find_child("Revive_devE", true, false))
	ok("picked: sent to Eri's device, from Holt", _sent(net, "revive").size() == 1 and str(_sent(net, "revive")[0].by) == "Holt" and str(_sent(net, "revive")[0].spell) == "Revivify", net._out)
	tu.revive("Raise Dead")
	who = tu._pop.find_child("ReviveWho", true, false) if tu._pop != null else null  # the new card, not the one closing
	ok("Raise Dead: Kip too (no minute)", who != null and who.find_child("Revive_devK", true, false) != null)
	tu._close_pop()
	ok("Revivify, Eri in time: cast", tu.revive_why_not("Revivify") == "")
	# Only Kip, too late: Revivify isn't cast (the slot kept), and says why; Raise Dead is (Codex's review).
	var holt := {"id": "p1", "name": "Holt", "dev": me}
	net.fight = {"on": true, "id": "f1", "round": 17, "cur": "p1", "list": [holt, {"id": "p3", "name": "Kip", "dev": "devK", "ds": {"state": "dead", "fail": 3, "died": 3}}]}
	ok("only Kip, too late: Revivify not cast, said why", tu.revive_why_not("Revivify") == "Too late for Revivify: Kip (died 14 rounds ago).", tu.revive_why_not("Revivify"))
	ok("…Raise Dead: cast", tu.revive_why_not("Raise Dead") == "")
	# Died outside this fight (no round): can be picked, and the card says the DM decides.
	net.fight = {"on": true, "id": "f1", "round": 17, "cur": "p1", "list": [holt, {"id": "p2", "name": "Eri", "dev": "devE", "ds": {"state": "dead", "fail": 3}}]}
	ok("Eri died outside this fight: Revivify cast", tu.revive_why_not("Revivify") == "")
	tu.revive("Revivify")
	ok("…a chip, and the DM says if it was within a minute", tu._pop != null and tu._pop.find_child("Revive_devE", true, false) != null
		and tu._pop.find_children("*", "Label", true, false).any(func(l): return str(l.text).begins_with("Eri died outside this fight: only if it was within a minute")))
	tu._close_pop()
	# Real dice for initiative: the −4 back from the dead is taken off, as the app's own roll does.
	RollPad.set_real_dice(true)
	tu.ch["state"] = {"backMinus": 4}
	var card: Control = tu._ask_card({"id": "p1", "name": "Holt"})
	root.add_child(card)
	var enter: Array = card.find_children("*", "Label", true, false).filter(func(l): return str(l.text) == "Enter my roll")
	var chip: Node = enter[0] if enter.size() else null
	while chip != null and chip.gui_input.get_connections().is_empty():
		chip = chip.get_parent()
	if chip != null:
		tap(chip)
	await process_frame
	var pads: Array = root.get_children().filter(func(n): return n.get_script() == RollPad)
	ok("real dice, back from the dead: initiative's bonus −4 on the pad", pads.size() == 1 and int(pads[0].bonus) == -4, pads.map(func(n): return n.bonus))
	for pd in pads:
		pd.done.emit({"cancel": true})
		pd.queue_free()
	card.queue_free()
	tu.ch.erase("state")
	RollPad.set_real_dice(false)
	# The UI audit's names (2026-12-20): a death save's other way says what it is (it said "Real dice").
	var dstrip: Control = tu._death_strip(false, "down")
	root.add_child(dstrip)
	ok("UI audit names: a death save's other way: I rolled real dice", dstrip.find_children("*", "Label", true, false).any(func(l): return str(l.text) == "I rolled real dice"),
		dstrip.find_children("*", "Label", true, false).map(func(l): return str(l.text)))
	dstrip.queue_free()
	net.fight = {"on": true, "id": "f1", "round": 17, "cur": "p1", "list": [{"id": "p1", "name": "Holt", "dev": me}]}
	ok("nobody dead: not cast", tu.revive_why_not() == "Nobody at the table is dead.")
	# Between fights: as their device told the table (the token's ds).
	net.fight = {}
	net._guest_players = [{"name": "Eri", "id": "devE"}, {"name": "The DM", "id": "dmdev", "dm": true}]
	ok("no fight, nothing told: nobody dead", tu.dead_players().is_empty())
	tu.queue_free()

	# The DM's Bring back (ui/dm_card.gd), on the card of a dead player.
	var img := Image.create(64, 64, false, Image.FORMAT_RGB8)
	img.save_png(out.path_join("r.png"))
	var mv = MapView.new().setup({"kind": "dm", "identity": {"name": "DM"}, "maps": [{"map": out.path_join("r.png"), "tokens": []}]}, Themes.get_theme("obsidian"))
	mv.on_save = func(): pass
	root.add_child(mv)
	await process_frame
	var bb: Control = DmCard._bring_back(mv, net, "devE")
	mv.add_child(bb)
	net._out = []
	tap(bb.find_child("Back_Raise_Dead", true, false))
	ok("the DM's Raise Dead: sent to Eri's device, from the DM", _sent(net, "revive").size() == 1 and str(_sent(net, "revive")[0].by) == "The DM" and str(_sent(net, "revive")[0].spell) == "Raise Dead", net._out)
	mv.queue_free()
	net.role = ""
	net.fight = {}
	net._guest_players = []
	net.ch = {}
	await process_frame
	print("revive: ", "all passed" if fails == 0 else "%d failed" % fails)
	quit(1 if fails else 0)
