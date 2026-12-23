# The game clock (the user's pick A, 2026-12-16, mockups/shots/app/clock-options.jpg): core/clock.gd,
# core/table_net.gd the_clock / clock_op / _clock_round / _clock_tick, the rests, Revivify's minute
# between fights (ui/turn_ui.gd _revive_who), the wizard's times (core/dm_do.gd).
# CC_TABLE_CFG=OUT_DIR/t.cfg godot --headless --path . -s res://tests/clock_check.gd -- OUT_DIR
extends SceneTree

const Clock := preload("res://core/clock.gd")
const Play := preload("res://core/play.gd")
const ItemPlay := preload("res://core/item_play.gd")
const TableNet := preload("res://core/table_net.gd")
const Themes := preload("res://ui/themes.gd")
const DmDo := preload("res://core/dm_do.gd")
const H := 3600

var failed := 0
var net

func ok(name: String, cond: bool, got = null) -> void:
	print(("PASS " if cond else "FAIL ") + name + ("" if cond else "  got: " + str(got)))
	if not cond:
		failed += 1

func _peer(dev: String, nm: String) -> Dictionary:
	return {"tcp": null, "out": [], "device": dev, "name": nm + "'s phone", "char": nm, "state": "in"}

func op(o: Dictionary, from := "devD") -> void:
	net._fight_apply(from, o)

func dm(o: Dictionary, from := "devD") -> void:
	net._clock_apply(from, o)

func e() -> int:
	return int(net.the_clock().e)

func _fight(id := "f1", who := ["w", "j", "o"]) -> Dictionary:
	return {"on": true, "id": id, "round": 0, "cur": "", "list": who.map(func(x): return {"id": x, "name": x.to_upper(), "dev": "devJ" if x == "j" else "", "init": 15 - who.find(x), "tie": 10, "conds": []})}

func sent(p: Dictionary, t: String) -> Array:
	return p.out.map(func(b): return JSON.parse_string(b.get_string_from_utf8()) if b is PackedByteArray else b).filter(func(m): return m is Dictionary and str(m.get("t", "")) == t)

func out(t: String) -> Array:
	return sent({"out": net._out}, t)

func _hero(rules := "2014") -> Dictionary:
	return {"id": "c1", "rules": rules, "identity": {"name": "Mira", "classes": [{"name": "Wizard", "level": 5}]},
		"abilities": {"con": {"base": 12}, "int": {"base": 16}, "dex": {"base": 14}}, "hp": {"base": 27, "bonus": 0, "override": null},
		"spells": [{"name": "Hold Person", "level": 2, "duration": "Concentration, up to 1 minute", "description": ""}], "state": {}}

# The guest's side: this device is Mira's phone, the DM is devD, the table's clock is c.
func _guest(ch: Dictionary, c: Dictionary) -> void:
	net.role = "guest"
	net.map_in = true
	net._dm = "devD"
	net.host_device = "devD"
	net.fight = {}
	net.held = []
	net.ch = ch
	net.alert = {}
	net._out = []
	net.clock = c.duplicate()

func _at(e_: int, u := 0, c := {}) -> void:
	var n: Dictionary = net.clock.duplicate()
	n.e = e_
	n.u = u
	n.merge(c, true)
	net._guest_message({"t": "clock", "c": n})

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	# ---- in words ----
	var c := Clock.fresh()
	ok("a new clock: Day 1, 8:00 am, morning, not used", Clock.words(c) == "Day 1 · 8:00 am" and Clock.part(c) == "morning" and not c.on, Clock.words(c))
	c.e = 25 * H + 40 * 60
	ok("25 h 40 min later: Day 2 · 9:40 am", Clock.words(c) == "Day 2 · 9:40 am", Clock.words(c))
	c.e = 4 * H
	ok("noon is 12:00 pm, midnight 12:00 am", Clock.time(c) == "12:00 pm" and Clock.time({"off": 86400, "e": 0}) == "12:00 am")
	ok("the parts of the day and their pictures", [3, 6, 13, 18, 20, 22].map(func(h): return Clock.part({"off": h * H})) == ["night", "dawn", "afternoon", "evening", "dusk", "night"]
		and Clock.icon({"off": 22 * H}) == "night" and Clock.icon({"off": 6 * H}) == "dawn" and Clock.icon({"off": 13 * H}) == "sun")
	ok("time passed, only the units reached (the user's \"3d 4h 20m\")", Clock.passed(3 * 86400 + 4 * H + 20 * 60) == "3d 4h 20m" and Clock.passed(24) == "24 sec" and Clock.passed(400 * 86400 + 60) == "1y 1mo 5d 1m", [Clock.passed(400 * 86400 + 60)])
	ok("a length: 8 hours, 1 minute, 1 day; time left rounds up", Clock.long(8 * H) == "8 hours" and Clock.long(60) == "1 minute" and Clock.long(86400) == "1 day" and Clock.left_words(3661) == "1h 2m" and Clock.left_words(30) == "30 sec")
	ok("rubbish isn't a clock", Clock.clean(null).is_empty() and Clock.clean({"e": 5}).is_empty() and int(Clock.clean({"id": "x", "e": -5}).e) == 0)

	# ---- the host, the DM on another device ----
	net = TableNet.get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.save_cb = func(): pass
	await process_frame
	net.ch = {"name": "Bram", "maps": []}
	net.role = "host"
	net.dm = "devD"
	net.peers = {1: _peer("devD", "The DM"), 3: _peer("devJ", "Jenna")}
	ok("the host has a clock, not used yet", net.the_clock().size() > 0 and net.the_clock().on == false and e() == 0)
	dm({"op": "add", "s": 600}, "devJ")
	ok("a player can't move it", e() == 0)
	dm({"op": "add", "s": 600})
	ok("the DM's +10 min: 10 minutes on, in use, can be undone", e() == 600 and net.clock.on == true and int(net.clock.undo) == 1 and int(net.clock.u) == 600, net.clock)
	ok("…and in History", net.combat_log.any(func(x): return str(x.get("text", "")) == "10 minutes passed: Day 1 · 8:10 am."), net.combat_log)
	ok("…every device is told", sent(net.peers[3], "clock").size() == 1 and int(sent(net.peers[3], "clock")[0].c.e) == 600, net.peers[3].out)
	dm({"op": "set", "to": 2 * 86400 + 21 * H})
	ok("Set: Day 3 · 9:00 pm, and no time passed", Clock.words(net.clock) == "Day 3 · 9:00 pm" and e() == 600, net.clock)
	dm({"op": "add", "s": 86400})
	ok("+1 day: Day 4 · 9:00 pm", Clock.words(net.clock) == "Day 4 · 9:00 pm")
	dm({"op": "undo"})
	dm({"op": "undo"})
	ok("Undo twice: the day, then Set", Clock.words(net.clock) == "Day 1 · 8:10 am" and e() == 600, net.clock)
	dm({"op": "undo"})
	ok("…and the first step: not used again", e() == 0 and net.clock.on == false and int(net.clock.undo) == 0, net.clock)
	dm({"op": "undo"})
	ok("nothing more to undo", e() == 0)
	dm({"op": "add", "s": 8 * H})
	var id := str(net.clock.id)
	dm({"op": "new"})
	ok("Start over: Day 1 again, another clock, not used", e() == 0 and str(net.clock.id) != id and net.clock.on == false)
	dm({"op": "undo"})
	ok("…Undo: the old one back", e() == 8 * H and str(net.clock.id) == id and net.clock.on == true, net.clock)
	var kept: Dictionary = TableNet._clock_saved("devD")
	ok("kept on the host, for this DM only", int(kept.e) == 8 * H and TableNet._clock_saved("devX").is_empty(), kept)
	net.dm = ""
	ok("the host as the DM: their own clock", str(net.the_clock().id) != id and e() == 0)
	net.dm = "devD"
	ok("the DM back: theirs again", str(net.the_clock().id) == id and e() == 8 * H)

	# ---- a fight: 6 seconds a round ----
	var t0 := e()
	net.fight = _fight()
	op({"op": "next"})
	ok("round 1 begins: 6 seconds", int(net.fight.round) == 1 and e() == t0 + 6, [net.fight.round, e() - t0])
	for k in 2:
		op({"op": "next"})
	ok("the other turns of the round add nothing", e() == t0 + 6)
	op({"op": "next"})
	ok("round 2: 12 seconds", int(net.fight.round) == 2 and e() == t0 + 12, e() - t0)
	op({"op": "undo_next"})
	ok("‹ Back over the round's start: 6 again", int(net.fight.round) == 1 and e() == t0 + 6, e() - t0)
	op({"op": "next"})
	for k in 6:
		op({"op": "next"})
	ok("round 4: 24 seconds", int(net.fight.round) == 4 and e() == t0 + 24, e() - t0)
	op({"op": "undo_round"})
	op({"op": "undo_round"})
	ok("held ‹ Back twice (this round's start is where it was): round 2 or 3, its own seconds", e() == t0 + 6 * int(net.fight.round), [net.fight.round, e() - t0])
	net._fight_undo = []
	var rd := int(net.fight.round)
	for k in 3:
		op({"op": "undo_next"})
	ok("…with nothing kept (the app restarted) too", int(net.fight.round) == rd - 1 and e() == t0 + 6 * (rd - 1), [net.fight.round, e() - t0])
	dm({"op": "add", "s": 600})
	for k in 3:
		op({"op": "next"})
	ok("ten minutes added in the fight, then a round: both count", e() == t0 + 6 * rd + 600, e() - t0)
	dm({"op": "undo"})
	ok("…and only the ten minutes are undone", e() == t0 + 6 * rd, e() - t0)
	for k in 3:
		op({"op": "next"})
	ok("…the next round adds 6", e() == t0 + 6 * (rd + 1), e() - t0)

	# ---- two fights side by side: the same seconds once ----
	net.fight = _fight("fa")
	net._fight_undo = []
	t0 = e()
	for k in 7:
		op({"op": "next"})
	ok("fight A, round 3", int(net.fight.round) == 3 and e() == t0 + 18)
	var a: Dictionary = net.fight
	var b := _fight("fb", ["x", "y"])
	b["t0"] = t0  # begun with A
	net.held = [a]
	net.fight = b
	net._fight_undo = []
	for k in 5:
		op({"op": "next"})
	ok("fight B beside it, 3 rounds: no time added twice", int(net.fight.round) == 3 and e() == t0 + 18, [net.fight.round, e() - t0])
	op({"op": "next"})
	op({"op": "next"})
	ok("B's round 4 goes past A: 6 more", int(net.fight.round) == 4 and e() == t0 + 24, e() - t0)
	for k in 2:
		op({"op": "undo_next"})
	ok("Back: never behind A's round 3", e() == t0 + 18, e() - t0)
	net.held = []

	# ---- the play test's fights don't move it ----
	net.fight = _fight("ft")
	net.peers[9] = _peer("test:rose", "Rose")
	net.peers[9]["test"] = true
	t0 = e()
	for k in 4:
		op({"op": "next"})
	ok("a play test's rounds: the clock stands still", int(net.fight.round) == 2 and e() == t0, e() - t0)
	net.peers.erase(9)
	net.fight = {}

	# ---- the DM's own clock goes along to a table that doesn't know it ----
	var mine := {"id": "gabe", "e": 5 * 86400, "off": Clock.START, "on": true, "u": 0, "undo": 0, "at": 100}
	dm({"op": "put", "c": mine})
	ok("this table's clock is in use: the DM's other one doesn't replace it", str(net.clock.id) == id)
	dm({"op": "new"})
	dm({"op": "put", "c": mine})
	ok("a clock not used yet: the DM's own from their device", str(net.clock.id) == "gabe" and e() == 5 * 86400, net.clock)

	# ---- the messages themselves ----
	net._host_message(3, {"t": "clock_op", "op": {"op": "add", "s": 60.0}})
	ok("a player's phone asking the host to move it: no", e() == 5 * 86400)
	net._host_message(1, {"t": "clock_op", "op": {"op": "add", "s": 60.0}})
	ok("the DM's phone at the host's table: yes", e() == 5 * 86400 + 60, e())
	net.peers[3].out = []
	net._send_players()
	ok("who joins gets it with the players list", int(sent(net.peers[3], "players")[0].clock.e) == e())
	var cf := ConfigFile.new()
	cf.load(TableNet._cfg())
	cf.set_value("table", "clock_of", {net.my_id(): {"id": "home", "e": 700, "off": 0, "on": true, "u": 0, "undo": 0, "at": 50}})
	cf.save(TableNet._cfg())
	for x in [["a host that doesn't know it: the DM's own clock is sent", {"id": "new", "e": 0, "off": 0, "on": false, "at": 1}, 1],
			["a host with an older copy: sent", {"id": "home", "e": 100, "off": 0, "on": true, "at": 40}, 1],
			["a host with the same: not", {"id": "home", "e": 700, "off": 0, "on": true, "at": 50}, 0],
			["a table with a clock of its own in use: not", {"id": "other", "e": 9, "off": 0, "on": true, "at": 1}, 0]]:
		cf.save(TableNet._cfg())
		_guest({"id": "dm", "kind": "dm", "identity": {"name": "DM"}, "maps": []}, {})
		net._dm = ""
		net._guest_message(JSON.parse_string(JSON.stringify({"t": "players", "list": [], "dm": net.my_id(), "house": {}, "clock": x[1]})))
		ok("the DM at someone's table, " + x[0], out("clock_op").size() == x[2] and (x[2] == 0 or str(out("clock_op")[0].op.op) == "put"), net._out)

	# ---- a player's phone: what has run out ends ----
	var ch := _hero()
	var g := {"id": "t1", "e": 1000, "off": Clock.START, "on": true, "u": 0, "undo": 0, "at": 1}
	_guest(ch, g)
	ItemPlay.add_spell(ch, {"key": "sp:ma", "kind": "spell", "name": "Mage Armor", "year": "2014", "at": int(Time.get_unix_time_from_system()), "fight": "", "round": 0, "rounds": 0, "hours": 8.0})
	Play.concentrate(ch, "Hold Person")
	net._clock_tick()
	ok("seen by the clock: Mage Armor 8 hours, Hold Person 1 minute", Clock.left(ch).map(func(r): return [r.name, int(r.left)]) == [["Mage Armor", 8 * H], ["Hold Person", 60]], Clock.left(ch))
	ok("…the sheet's line has the time left", ItemPlay.time_line(ch, ItemPlay.records(ch)[0]) == "8h left", ItemPlay.time_line(ch, ItemPlay.records(ch)[0]))
	_at(1000 + 59)
	ok("59 seconds: both on", Play.concentration(ch) == "Hold Person" and ItemPlay.records(ch).size() == 1 and net.alert.is_empty())
	_at(1000 + 60)
	ok("a minute: Hold Person ends, and says so", Play.concentration(ch) == "" and str(net.alert.get("kind", "")) == "time_up" and str(net.alert.text) == "Time's up: Hold Person ended after 1 minute.", net.alert)
	net.clock_keep()
	ok("Keep it: on again, its minute from now", Play.concentration(ch) == "Hold Person" and net.alert.is_empty() and Clock.left(ch).any(func(r): return r.name == "Hold Person" and int(r.left) == 60), Clock.left(ch))
	_at(1000 + 60 + 8 * H, 8 * H)
	ok("8 hours on: both ended", Play.concentration(ch) == "" and ItemPlay.records(ch).is_empty() and str(net.alert.text).contains("Mage Armor and Hold Person"), net.alert)
	_at(1000 + 60)
	ok("the DM's Undo: both on again, with the time they had", Play.concentration(ch) == "Hold Person" and ItemPlay.records(ch).size() == 1 and str(net.alert.kind) == "time_back"
		and Clock.left(ch).map(func(r): return int(r.left)) == [8 * H - 60, 60], [net.alert, Clock.left(ch)])
	_at(1000 + 61, 0, {"off": 0})
	ok("Set changes only the calendar: nothing ends", Play.concentration(ch) == "Hold Person")
	_at(0, 0, {"id": "t2"})
	ok("another table's clock: their time from now", Clock.left(ch).map(func(r): return int(r.left)) == [8 * H, 60], Clock.left(ch))

	# A potion of 10 minutes ("hours" 0.17) ends with the DM's +10 min, not 12 seconds after.
	ok("0.17 hours is 10 minutes, 8.0 is 8 hours", Clock.item_secs({"hours": 0.17}) == 600 and Clock.item_secs({"hours": 8.0}) == 8 * H and Clock.item_secs({"rounds": 10, "fight": "f"}) == 0 and Clock.item_secs({"rounds": 10}) == 60)

	# Cast just before the clock moved: from the time before.
	ch = _hero()
	_guest(ch, g)
	Play.concentrate(ch, "Hold Person")
	_at(1000 + 60)
	ok("cast just before the DM's minute: ended with it", Play.concentration(ch) == "")

	# In a fight: to the start of their own turn, 10 rounds on.
	ch = _hero()
	_guest(ch, g)
	net.fight = {"on": true, "id": "f9", "round": 1, "cur": "me", "list": [{"id": "w", "name": "Wolf", "dev": "", "init": 20, "conds": []}, {"id": "me", "name": "Mira", "dev": net.my_id(), "init": 10, "conds": []}]}
	Play.concentrate(ch, "Hold Person", "f9")
	net._clock_tick()
	net.fight.round = 11
	net.fight.cur = "w"
	_at(1060)
	ok("round 11, the Wolf's turn: Hold Person still on", Play.concentration(ch) == "Hold Person")
	net.fight.cur = "me"
	net._clock_tick()
	ok("round 11, Mira's turn: its minute is up", Play.concentration(ch) == "", net.alert)
	net.fight.cur = "w"
	net.fight.round = 10
	_at(1054)
	ok("‹ Back over the round: on again", Play.concentration(ch) == "Hold Person", net.alert)
	net.fight = {}

	# The bard's die, by the clock and not this world's.
	ch = _hero()
	_guest(ch, g)
	Play.set_inspired(ch, 8, "Eri", "2014")
	ch.state.inspired.at = float(ch.state.inspired.at) - 5000  # more than 10 real minutes ago
	ok("without the clock: gone by this world's time", Play.inspired(ch).is_empty())
	net._clock_tick()
	ok("with the DM's clock: only its time counts, 10 minutes left", not Play.inspired(ch).is_empty() and Play.inspired_left(ch) == 10, Play.inspired_left(ch))
	_at(1000 + 601)
	ok("10 minutes on: gone", Play.inspired(ch).is_empty() and Play.inspired_raw(ch).is_empty())
	_at(1000 + 602, 0, {"on": false})
	ItemPlay.add_spell(ch, {"key": "sp:b", "kind": "spell", "name": "Bless", "year": "2014", "at": int(Time.get_unix_time_from_system()) - 90, "fight": "", "round": 0, "rounds": 10, "hours": 0.0})
	net._clock_tick()
	ItemPlay.prune(ch, "")
	ok("a clock the DM doesn't use: this world's time, as before", ItemPlay.records(ch).is_empty(), ItemPlay.records(ch))

	# ---- a long rest once a day ----
	ch = _hero()
	_guest(ch, g)
	ok("no rest yet: may rest", Clock.rest_soon(ch, net.clock) == -1)
	Clock.rested(ch, net.clock)
	ok("just rested: too soon", Clock.rest_soon(ch, net.clock) == 0)
	_at(1000 + 8 * H, 8 * H)
	ok("the DM's 8 hours after the tap were that rest", int(ch.state.longRest.e) == 1000 + 8 * H and Clock.rest_soon(ch, net.clock) == 0, ch.state.longRest)
	_at(1000 + 18 * H, 10 * H)
	ok("10 hours into the day, in one step: too soon", Clock.rest_soon(ch, net.clock) >= 0, Clock.rest_soon(ch, net.clock))
	_at(1000 + 24 * H - 1)
	ok("a second short of 16 hours: too soon, 15 hours ago", Clock.rest_soon(ch, net.clock) == 15, Clock.rest_soon(ch, net.clock))
	_at(1000 + 24 * H)
	ok("16 hours after it: may rest", Clock.rest_soon(ch, net.clock) == -1)
	_at(1000 + 32 * H, 8 * H)
	ok("the DM's 8 hours first, then the tap: may rest", Clock.rest_soon(ch, net.clock) == -1, Clock.rest_soon(ch, net.clock))
	Clock.rested(ch, net.clock)
	ok("…and that rest ended now", int(ch.state.longRest.e) == 1000 + 32 * H and ch.state.longRest.wait == false, ch.state.longRest)
	_at(1000 + 40 * H, 8 * H)
	ok("8 more hours aren't that rest's", int(ch.state.longRest.e) == 1000 + 32 * H)
	ok("another table's clock, or one not used: no word on it", Clock.rest_soon(ch, {"id": "zz", "e": 5, "u": 0, "on": true}) == -1 and Clock.rest_soon(ch, {"id": "t1", "e": 1000 + 33 * H, "u": 0, "on": false}) == -1)
	# A table whose DM has an older app: no clock comes, and every rest goes as before.
	var was_rest: Dictionary = ch.state.longRest.duplicate()
	var on: Dictionary = net.clock
	net.clock = {}
	Clock.rested(ch, net.the_clock())
	Clock.rested_here(_hero())
	net._clock_tick()
	ok("no clock at the table: a rest writes nothing, and none is too soon", ch.state.longRest == was_rest and Clock.rest_soon(ch, net.the_clock()) == -1 and Clock.left(_hero()).is_empty(), ch.state.longRest)
	net.clock = on

	# ---- the DM is asked for a rest's hours, once ----
	net._out = []
	net.rest_told(true)
	ok("a player's rest is told to the DM", out("relay").any(func(m): return str(m.to) == "devD" and str(m.m.get("t", "")) == "rested" and m.m.long == true), net._out)
	net._dm = net.my_id()
	net.alert = {}
	net._rest_asked = -1
	net.clock.u = 0
	net._combat_in("devJ", {"t": "rested", "long": true, "name": "Eri"})
	ok("the DM is asked: 8 hours?", str(net.alert.get("kind", "")) == "rest_ask" and str(net.alert.text).begins_with("Eri took a long rest."), net.alert)
	net.dismiss()
	net._combat_in("devK", {"t": "rested", "long": true, "name": "Holt"})
	ok("…once for the party, at the same time", net.alert.is_empty(), net.alert)
	net._out = []
	net.rest_time(true)
	ok("+8 hours goes to the host", out("clock_op").size() == 1 and int(out("clock_op")[0].op.s) == 8 * H, net._out)
	net.clock.e = int(net.clock.e) + 8 * H
	net.clock.u = 8 * H
	net._combat_in("devK", {"t": "rested", "long": true, "name": "Holt"})
	ok("after the DM's 8 hours: not asked", net.alert.is_empty(), net.alert)
	net._dm = "devD"
	net._combat_in("devX", {"t": "rest_offer", "long": true})
	ok("only the DM offers a rest", net.alert.is_empty())
	net._combat_in("devD", {"t": "rest_offer", "long": true})
	ok("the DM's offer asks the player", str(net.alert.get("kind", "")) == "rest_offer", net.alert)
	net.rest_taken(true)
	ok("taken with no sheet open: rested", int(ch.state.longRest.e) == int(net.clock.e) and net.alert.is_empty(), ch.state.get("longRest"))

	# ---- Revivify's minute, between fights ----
	var tu = load("res://ui/turn_ui.gd").new()
	root.add_child(tu)
	tu.set_character(ch, "obsidian")
	await process_frame
	net.clock = {"id": "t1", "e": 5000, "off": Clock.START, "on": true, "u": 0, "undo": 0, "at": 1}
	ok("died_ago: by the clock; -1 when nobody knows", net.died_ago(4970) == 30 and net.died_ago(-1) == -1)
	var r: Dictionary = {"ok": [], "late": []}
	net.fight = {"on": true, "id": "f1", "round": 2, "cur": "p1", "list": [{"id": "p1", "name": "Mira", "dev": net.my_id()},
		{"id": "p2", "name": "Eri", "dev": "devE", "ds": {"state": "dead", "fail": 3, "e": 4970}}, {"id": "p3", "name": "Kip", "dev": "devK", "ds": {"state": "dead", "fail": 3, "e": 4800}}]}
	r = tu._revive_who("Revivify")
	ok("Eri died 30 seconds ago, before this fight: in time; Kip 3 minutes ago: too late", r.ok.map(func(x): return x.name) == ["Eri"] and r.late == ["Kip (died 3m ago)"], r)
	net.clock["on"] = false
	r = tu._revive_who("Revivify")
	ok("the clock not in use: the DM says, as before", r.late.is_empty() and r.ok.size() == 2, r)
	net.fight = {}
	net.clock["on"] = true
	net.ch.state.erase("died")
	net._died_watch("dead")
	ok("this device's own death has the clock's second", net._died_e() == 5000 and int(net.ch.state.died.e) == 5000, net.ch.state.get("died"))
	net._died_watch("")
	ok("alive again: forgotten", net._died_e() == -1)
	tu.queue_free()

	# ---- the wizard's times ----
	ok("the wizard: \"8 hours\", \"half an hour\", \"1 day and 2 hours\", \"an hour\", \"10 min\", no time", ["8 hours", "half an hour", "1 day and 2 hours", "an hour", "10 min", "soon"].map(func(x): return DmDo.secs_of(x)) == [8 * H, 1800, 26 * H, H, 600, 0], ["8 hours", "half an hour", "1 day and 2 hours", "an hour", "10 min", "soon"].map(func(x): return DmDo.secs_of(x)))
	ok("…\"9:40 am\", \"12 am\", \"21:15\", \"noon\", \"9 p.m.\", \"25:00\"", ["9:40 am", "12 am", "21:15", "noon", "9 p.m.", "25:00"].map(func(x): return DmDo.minute_of(x)) == [580, 0, 1275, 720, 1260, -1], ["9:40 am", "12 am", "21:15", "noon", "9 p.m.", "25:00"].map(func(x): return DmDo.minute_of(x)))

	await _windows()
	net.role = ""
	print("%d failed" % failed)
	quit(1 if failed else 0)

func tap(c: Node) -> void:
	for down in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = down
		c.gui_input.emit(ev)

func words(c: Node) -> String:
	return "\n".join(c.find_children("*", "Label", true, false).map(func(l): return str(l.text)))

# The clock's window (ui/clock_card.gd), the messages (ui/table_banner.gd) and the sheet's Rest.
func _windows() -> void:
	var t: Dictionary = Themes.get_theme("obsidian")
	var ClockCard = load("res://ui/clock_card.gd")
	net.role = "host"
	net.ch = {"id": "dm", "kind": "dm", "identity": {"name": "DM"}, "maps": []}
	net.dm = ""
	net.fight = {}
	net.held = []
	net._clock_gone()
	net.peers = {3: _peer("devJ", "Jenna")}
	net._clock_apply(net.my_id(), {"op": "new"})
	var card: Control = ClockCard.open(self, t, net)
	await process_frame
	ok("the DM's window: day 1, not used yet", words(card).contains("Day 1 · 8:00 am") and words(card).contains("Not used yet"), words(card))
	tap(card.find_child("Step_28800", true, false))
	ok("a tap on +8 hours: Day 1 · 4:00 pm, and a rest to offer", words(card).contains("Day 1 · 4:00 pm") and words(card).contains("8 hours passed.") and card.find_child("OfferRest", true, false) != null, words(card))
	tap(card.find_child("OfferRest", true, false))
	ok("Offer: every player is asked", sent(net.peers[3], "relayed").any(func(m): return str(m.m.t) == "rest_offer" and m.m.long == true) and words(card).contains("The long rest is offered on every phone."), words(card))
	tap(card.find_child("ClockSet", true, false))
	tap(card.find_child("DayPlus", true, false))
	tap(card.find_child("At_18", true, false))
	tap(card.find_child("SetIt", true, false))
	ok("Set: Day 2, Evening; no time passed", Clock.words(net.clock) == "Day 2 · 6:00 pm" and int(net.clock.e) == 8 * H, net.clock)
	tap(card.find_child("ClockUndo", true, false))
	ok("Undo in the window", Clock.words(net.clock) == "Day 1 · 4:00 pm", net.clock)
	tap(card.find_child("ClockClose", true, false))
	ok("Close", card.is_queued_for_deletion())
	net.peers[3]["away"] = true
	net.peers[3].out = []
	net._note_wait = {}
	net.offer_rest(false)
	ok("a sleeping phone gets the offer when it's back", net.peers[3].out.is_empty() and net._note_wait.get("devJ", []).size() == 1, net._note_wait)
	net._note_wait = {}

	# A player's phone.
	var ch := _hero()
	var g := {"id": "t1", "e": 50000, "off": Clock.START, "on": true, "u": 0, "undo": 0, "at": 1}
	_guest(ch, g)
	Play.concentrate(ch, "Hold Person")
	Clock.rested(ch, net.clock)
	net._clock_tick()
	card = ClockCard.open(self, t, net)
	await process_frame
	ok("a player's window: what's running, the next long rest, no steps", words(card).contains("Hold Person") and words(card).contains("1m left") and words(card).contains("in 16 hours") and card.find_child("Step_60", true, false) == null, words(card))
	card.close()
	var ban: Control = load("res://ui/table_banner.gd").new()
	root.add_child(ban)
	_at(50060)
	ban._process(0.0)
	ok("the message has Keep it", ban.find_child("TimeKeep", true, false) != null, net.alert)
	tap(ban.find_child("TimeKeep", true, false))
	ok("…which keeps it", Play.concentration(ch) == "Hold Person")
	Play.end_concentration(ch)

	var sheet: Control = load("res://ui/sheet.gd").new()
	sheet.ch = ch
	sheet.size = Vector2(412, 915)
	root.add_child(sheet)
	await process_frame
	await process_frame
	net._out = []
	sheet._rest_menu()
	var b: Node = sheet.find_child("LongRest", true, false)
	ok("Rest, too soon: says why, and Rest anyway", b != null and words(b).contains("Rest anyway") and words(sheet).contains("The rules allow one a day"), words(b) if b != null else null)
	ch.state["hpSpent"] = 0
	tap(b)
	ok("Rest anyway: rested, and the DM is told", out("relay").any(func(m): return str(m.m.get("t", "")) == "rested") and int(ch.state.longRest.e) == 50060, net._out)
	_at(50060 + 9 * H, 8 * H)
	net._combat_in("devD", {"t": "rest_offer", "long": true})
	ban._process(0.0)
	net._out = []
	tap(ban.find_child("RestYes", true, false))
	ok("the DM's offer, too soon after the last one: the sheet asks first", out("relay").is_empty() and sheet.find_child("LongRest", true, false) != null, net._out)
	sheet.queue_free()
	ban.queue_free()
	await process_frame
