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
	# The host's word to everyone who's in (table_net.gd _to_all, round 3 of the audit for repeated code, 2026-12-26).
	net.peers[7] = _peer("devW", "Wren").merged({"state": "waiting"}, true)
	net._to_all({"t": "to_all_a"})
	net._to_all({"t": "to_all_b"}, "devJ")
	ok("the host's word: to who's in, not who waits at the door, nor who it came from",
		[1, 3, 7].map(func(k): return [sent(net.peers[k], "to_all_a").size(), sent(net.peers[k], "to_all_b").size()]) == [[1, 1], [1, 0], [0, 0]])
	net.peers.erase(7)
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
	dm({"op": "add", "s": 600, "tag": "w1"})
	dm({"op": "add", "s": 60})
	dm({"op": "undo", "tag": "w1"})
	ok("the wizard's Undo leaves the DM's newer step", e() == 660, e())
	dm({"op": "undo"})
	ok("…the DM's own Undo first", e() == 600 and str(net.clock.tag) == "w1", net.clock)
	dm({"op": "undo", "tag": "w1"})
	ok("…then the wizard's takes its own", e() == 0 and str(net.clock.tag) == "", net.clock)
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
	net._rest_asked = []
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

	await _review()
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

# A fight as the host sends it to Mira's phone: t0, the round, whose turn.
func _in(f: Dictionary, held := []) -> void:
	net._guest_message(JSON.parse_string(JSON.stringify({"t": "fight", "f": f, "held": held})))

func _mira_last(id: String, round: int, cur: String, t0: int) -> Dictionary:
	return {"on": true, "id": id, "round": round, "cur": cur, "t0": t0, "list": [{"id": "w", "name": "Wolf", "dev": "", "init": 20, "tie": 1, "conds": []},
		{"id": "me", "name": "Mira", "dev": net.my_id(), "init": 10, "tie": 1, "conds": []}, {"id": "o", "name": "Ogre", "dev": "", "init": 5, "tie": 1, "conds": []}]}

# The clock and the turns, checked over again (the review of 2026-12-23).
func _review() -> void:
	var g := {"id": "t1", "e": 1000, "off": Clock.START, "on": true, "u": 0, "undo": 0, "at": 1}

	# 2. A new round: its seconds come before whose turn it is.
	var ch := _hero()
	_guest(ch, g)
	var f := _mira_last("f2", 1, "me", 1000)
	f.list.pop_back()  # she's the last in the order
	_in(f)
	_at(1006)
	Play.concentrate(ch, "Hold Person", "f2")
	net._clock_tick()
	f.round = 10
	_at(1060)
	_in(f)
	ok("round 10, her turn: on", Play.concentration(ch) == "Hold Person")
	_at(1066)
	ok("round 11's seconds come first, while it still looks like her turn: on", Play.concentration(ch) == "Hold Person", net.alert)
	f.round = 11
	f.cur = "w"
	_in(f)
	ok("…the Wolf's turn: on", Play.concentration(ch) == "Hold Person", net.alert)
	f.cur = "me"
	_in(f)
	ok("…her own turn: its minute is up", Play.concentration(ch) == "", net.alert)

	# 4. ‹ Back within the round: what ended as her turn began is on again, once.
	f.cur = "w"
	_in(f)
	ok("Back to the Wolf in the same round: on again", Play.concentration(ch) == "Hold Person" and str(net.alert.get("kind", "")) == "time_back", net.alert)
	f.cur = "me"
	_in(f)
	ok("…Next: ended again", Play.concentration(ch) == "")
	f = _mira_last("f2", 11, "o", 1000)
	net.alert = {}
	_in(f)
	ok("the turn after hers, the same round: it stays ended", Play.concentration(ch) == "" and net.alert.is_empty(), net.alert)
	f.round = 12
	f.cur = "w"
	_at(1072)
	_in(f)
	ok("…and the next round", Play.concentration(ch) == "")
	_in({})
	ok("…and after the fight", Play.concentration(ch) == "" and net.alert.get("kind", "") != "time_back", net.alert)

	# 3. The party split: her fight waits, the other's rounds go by.
	ch = _hero()
	_guest(ch, g)
	var a := _mira_last("fa", 1, "me", 1000)
	_in(a)
	_at(1006)
	Play.concentrate(ch, "Hold Person", "fa")
	net._clock_tick()
	a.round = 3
	a.cur = "w"
	_at(1018)
	_in(a)
	var b := {"on": true, "id": "fb", "round": 1, "cur": "x", "t0": 1012, "list": [{"id": "x", "name": "Orc", "dev": "", "init": 9, "tie": 1, "conds": []}, {"id": "e", "name": "Eri", "dev": "devE", "init": 5, "tie": 1, "conds": []}]}
	for k in range(1, 12):
		b.round = k
		_at(1012 + 6 * k)
		_in(b, [a])
	ok("the other fight's 11 rounds: hers waits in round 3, Hold Person on", Play.concentration(ch) == "Hold Person" and Clock.left(ch, true).map(func(r): return int(r.left)) == [48], [net.alert, Clock.left(ch, true)])
	_in(a, [b])
	ok("back to her fight, round 3: still on", Play.concentration(ch) == "Hold Person", net.alert)
	a.round = 11
	a.cur = "me"
	_in(a, [b])
	ok("…its minute is up in its own round 11", Play.concentration(ch) == "")
	_in({})

	# 5. Keep it, and Back, bring back what it did too.
	net._conc_was = "Hold Person"
	ch = _hero()
	_guest(ch, g)
	f = _mira_last("f5", 11, "me", 1000)
	_in(f)
	Play.concentrate(ch, "Haste", "f5")
	ItemPlay.add_spell(ch, {"name": "Haste", "conc": "Haste", "from": "", "by": "", "fight": "f5", "round": 1, "rounds": 10, "hours": 0.0})
	ch.state.concFight = "f5"
	net._clock_tick()
	for x in ch.state.clk.t:
		ch.state.clk.t[x] = 1006
	net._clock_tick()
	ok("Haste's minute is up on her turn: ended, the lethargy on", Play.concentration(ch) == "" and ItemPlay.lethargy(ch) != "" and ItemPlay.haste(ch) == "", ItemPlay.records(ch))
	net.clock_keep()
	ItemPlay.prune(ch, "f5", 11)
	ok("Keep it: Haste on again and stays, no lethargy", Play.concentration(ch) == "Haste" and ItemPlay.haste(ch) == "Haste" and ItemPlay.lethargy(ch) == "", ItemPlay.records(ch))
	ok("…its rounds from now", ItemPlay.time_line(ch, ItemPlay.records(ch)[0], "f5", 11) == "10 rounds left", ItemPlay.time_line(ch, ItemPlay.records(ch)[0], "f5", 11))
	var r1: Dictionary = {"key": "sp:x", "kind": "spell", "name": "Bless", "fam": "Bless", "year": "2014", "at": 0, "fight": "f5", "round": 1, "rounds": 10, "hours": 0.0}
	ch.state.itemsOn = [r1]
	ItemPlay.my_turn = ""
	ItemPlay.prune(ch, "f5", 11)
	ok("a minute counted in rounds: on till her own turn in the last one", ItemPlay.records(ch).size() == 1 and ItemPlay.time_line(ch, r1, "f5", 11) == "until your turn", ItemPlay.records(ch))
	ItemPlay.my_turn = "f5/11/me"
	ItemPlay.prune(ch, "f5", 11)
	ok("…then gone", ItemPlay.records(ch).is_empty(), ItemPlay.records(ch))
	ItemPlay.my_turn = ""
	_in({})
	net._out = []
	net._conc_was = "Hold Person"
	Play.end_concentration(ch)
	f = _mira_last("f6", 2, "me", 1000)
	_in(f)
	net._conc_watch()
	Play.concentrate(ch, "Hold Person", "f6")
	net._conc_again()
	ok("a concentration back in the fight: the host is told, after its end", out("fight_op").map(func(m): return str(m.op.op)) == ["spell_end", "spell_again"], net._out)
	_in({})
	# …on the host: the Goblin's Paralyzed, off and on.
	_host()
	net.fight = _fight("f7")
	net.fight.round = 2
	net.fight.cur = "w"
	op({"op": "cond", "id": "o", "n": "Paralyzed", "on": true, "left": 4, "by": "devJ", "spell": "Hold Person"})
	op({"op": "cond", "id": "w", "n": "Prone", "on": true})
	op({"op": "spell_end", "spell": "Hold Person"}, "devJ")
	var o: Dictionary = net.Fight.entry(net.fight, "o")
	ok("the spell ends: Paralyzed off", o.conds.is_empty(), o)
	op({"op": "spell_again", "spell": "Hold Person"}, "devK")
	ok("another player's word doesn't bring it back", o.conds.is_empty(), o)
	op({"op": "spell_again", "spell": "Hold Person"}, "devJ")
	ok("it goes on: Paralyzed again, its rounds, still the spell's", o.conds.size() == 1 and int(o.conds[0].left) == 4 and str(o.by_spell.Paralyzed.spell) == "Hold Person", o)
	op({"op": "cond", "id": "o", "n": "Paralyzed", "on": false})
	op({"op": "spell_again", "spell": "Hold Person"}, "devJ")
	ok("…once: what the DM took off stays off", o.conds.is_empty(), o)

	# 1. ‹ Back when the one before has left the fight.
	net.clock.e = 0
	net.fight = _fight("f1")
	net._fight_undo = []
	for k in 2:
		op({"op": "next"})
	ok("round 1, Jenna's turn", str(net.fight.cur) == "j" and e() == 6, [net.fight.cur, e()])
	net.fight.list = net.fight.list.filter(func(x): return x.id != "w")  # killed, its body cleared
	op({"op": "undo_next"})
	ok("Back, the Wolf gone: the initiative rolls, no time passed", str(net.fight.cur) == "" and int(net.fight.round) == 0 and e() == 0, [net.fight.cur, net.fight.round, e()])
	net.fight = _fight("f1")
	net._fight_undo = []
	for k in 5:
		op({"op": "next"})
	ok("round 2, Jenna's turn", str(net.fight.cur) == "j" and int(net.fight.round) == 2 and e() == 12, [net.fight.cur, e()])
	net.fight.list = net.fight.list.filter(func(x): return x.id != "w")
	op({"op": "undo_next"})
	ok("Back, the Wolf gone: the Ogre in round 1, 6 seconds less", str(net.fight.cur) == "o" and int(net.fight.round) == 1 and e() == 6, [net.fight.cur, net.fight.round, e()])
	op({"op": "next"})
	ok("Next: Jenna in round 2", str(net.fight.cur) == "j" and int(net.fight.round) == 2 and e() == 12, [net.fight.cur, net.fight.round, e()])
	op({"op": "next"})
	op({"op": "undo_round"})
	ok("held Back: the round's start is Jenna's, not round 1", str(net.fight.cur) == "j" and int(net.fight.round) == 2, [net.fight.cur, net.fight.round])
	net._fight_undo = net._fight_undo.slice(-1)
	net.fight.list = [net.fight.list[1], {"id": "q", "name": "Q", "dev": "", "init": 1, "tie": 1, "conds": []}]
	net.fight.cur = "q"
	net._fight_undo = [{"f": {"round": 2, "cur": "j", "list": [{"id": "o"}, {"id": "j"}, {"id": "q"}]}, "g": {"round": 2, "cur": "q", "list": []}, "x": []}]
	op({"op": "undo_next"})
	ok("nothing kept from before: the nearest one before them", str(net.fight.cur) == "o" and int(net.fight.round) == 2, [net.fight.cur, net.fight.round])
	# The last one in the order taken out on their turn: a new round, its seconds; Back to round 1.
	net.clock.e = 0
	net.fight = _fight("f8")
	net._fight_undo = []
	for k in 3:
		op({"op": "next"})
	op({"op": "remove", "id": "o"})
	ok("the Ogre taken out on its turn: round 2, 12 seconds", str(net.fight.cur) == "w" and int(net.fight.round) == 2 and e() == 12, [net.fight.cur, net.fight.round, e()])
	op({"op": "undo_next"})
	ok("Back: Jenna in round 1, 6 seconds", str(net.fight.cur) == "j" and int(net.fight.round) == 1 and e() == 6, [net.fight.cur, net.fight.round, e()])
	op({"op": "next"})
	ok("Next: the Wolf in round 2", str(net.fight.cur) == "w" and int(net.fight.round) == 2 and e() == 12, [net.fight.cur, net.fight.round, e()])
	net.fight = {}
	net._fight_undo = []

	# 6. The table opened before its DM comes, and Start over taken back: every time goes on.
	dm({"op": "new"})
	dm({"op": "add", "s": H})
	var gabe := str(net.clock.id)
	TableNet._save_last_dm("devD")
	net.dm = ""
	net._clock_gone()
	net.ch = _hero()
	ok("a player's table just opened: the last DM's clock, not one of its own", str(net.the_clock().id) == gabe and e() == H, net.the_clock())
	net.dm = "devD"
	ok("…the DM comes: the same", str(net.the_clock().id) == gabe)
	net.dm = ""
	net._clock_apply(net.my_id(), {"op": "add", "s": 60})
	ok("the host moves it themselves: their own clock, the DM's stays as it was", str(net.clock.id) != gabe and int(TableNet._clock_saved("devD").e) == H, [net.clock, TableNet._clock_saved("devD")])
	TableNet._save_last_dm("")
	ch = _hero()
	_guest(ch, g)
	ItemPlay.add_spell(ch, {"key": "sp:ma", "kind": "spell", "name": "Mage Armor", "at": 1, "fight": "", "round": 0, "rounds": 0, "hours": 8.0})
	net._clock_tick()
	_at(1000 + 7 * H)
	_at(0, 0, {"id": "other", "on": false})
	_at(1000 + 7 * H, 0, {"id": "t1", "on": true})
	ok("another clock for a moment, then the DM's: 1 hour left, as before", Clock.left(ch).map(func(r): return int(r.left)) == [H], Clock.left(ch))
	_at(1000 + 8 * H)
	_at(0, 0, {"id": "other"})
	_at(1000 + 7 * H, 0, {"id": "t1"})
	ok("…what ran out can still come back", ItemPlay.records(ch).size() == 1 and Clock.left(ch).map(func(r): return int(r.left)) == [H], ch.state)
	Play._state(ch)["effects"] = ["Rage"]
	net._clock_tick()
	_at(0, 0, {"id": "other"})
	ch.state.effects = []
	net._clock_tick()
	_at(1000 + 7 * H + 50, 0, {"id": "t1"})
	ch.state.effects = ["Rage"]
	net._clock_tick()
	ok("a new Rage isn't the one from before", Clock.left(ch).any(func(r): return r.name == "Rage" and int(r.left) == 60), Clock.left(ch))

	# 7. A rest before the DM uses the clock isn't counted.
	ch = _hero()
	_guest(ch, g.merged({"on": false, "e": 0}, true))
	Clock.rested(ch, net.clock)
	_at(8 * H, 8 * H, {"on": true})
	ok("the DM's first step, +8 hours: a long rest may be taken", Clock.rest_soon(ch, net.clock) == -1, ch.state.get("longRest"))

	# 8. When it began is kept on the device.
	ch = _hero()
	_guest(ch, g)
	var saves := [0]
	net.save_cb = func(): saves[0] += 1
	ItemPlay.add_spell(ch, {"key": "sp:ma", "kind": "spell", "name": "Mage Armor", "at": 1, "fight": "", "round": 0, "rounds": 0, "hours": 8.0})
	net._clock_tick()
	ok("a new spell with a time: saved", saves[0] == 1, saves)
	net._clock_tick()
	ok("…once", saves[0] == 1, saves)
	_at(1000 + 3 * H, 3 * H)
	ok("…and as the clock moves", saves[0] == 2, saves)
	net.save_cb = func(): pass

	# 9. A short rest's Not now doesn't answer for a long one.
	net._dm = net.my_id()
	net.alert = {}
	net._rest_asked = []
	net.clock.u = 0
	net._combat_in("devJ", {"t": "rested", "long": false, "name": "Eri"})
	net.dismiss()
	net._combat_in("devJ", {"t": "rested", "long": true, "name": "Eri"})
	ok("a long rest after a short one, the clock not moved: asked", str(net.alert.get("kind", "")) == "rest_ask" and str(net.alert.text).contains("8 hours"), net.alert)
	net.dismiss()
	net._combat_in("devK", {"t": "rested", "long": false, "name": "Holt"})
	ok("…each once", net.alert.is_empty(), net.alert)
	net._dm = "devD"

	# 10. Parts of an hour.
	for x in [["1.5 hours", 5400], ["1/2 hour", 1800], ["an hour and a half", 5400], ["1½ hours", 5400], ["1 1/2 hours", 5400], ["two and a half hours", 9000], ["2 and a quarter hours", 8100], ["half a day", 12 * H], ["a quarter of an hour", 900],
			["three quarters of an hour", 2700], ["1h30", 5400], ["1h 30m", 5400], ["10-minute", 600], ["two days", 2 * 86400], ["0,5 hours", 1800], ["8 hours, until 4 am", 8 * H], ["a round", 6]]:
		ok("the wizard: \"%s\"" % x[0], DmDo.secs_of(x[0]) == x[1], DmDo.secs_of(x[0]))

	# 11. Bestow Curse with a higher slot.
	for y in ["2014", "2024"]:
		var w := _hero(y)
		w.spells = []
		ok("Bestow Curse, %s: 1 minute, 10 with a level 4 slot, 8 hours with 5, 24 with 7" % y, [3, 4, 5, 7].map(func(l): return Play.spell_secs(w, "Bestow Curse", l)) == [60, 600, 8 * H, 24 * H], [3, 4, 5, 7].map(func(l): return Play.spell_secs(w, "Bestow Curse", l)))

	# 12, 13. Cast again, then the hours taken back: one of it. One line for a spell held on yourself.
	ch = _hero()
	_guest(ch, g)
	ch.state.damage = 3
	ItemPlay.add_spell(ch, {"key": "sp:aid1", "name": "Aid", "at": 1, "fight": "", "round": 0, "rounds": 0, "hours": 8.0, "hp": 5})
	net._clock_tick()
	_at(1000 + 8 * H, 8 * H)
	ok("Aid ran out", ItemPlay.records(ch).is_empty() and int(ch.state.damage) == 0, ch.state)
	_at(1000)
	ok("the hours taken back: Aid, and the damage as it was", ItemPlay.records(ch).size() == 1 and int(ch.state.damage) == 3, ch.state)
	_at(1000 + 8 * H, 8 * H)
	ItemPlay.add_spell(ch, {"key": "sp:aid2", "name": "Aid", "at": 1, "fight": "", "round": 0, "rounds": 0, "hours": 8.0, "hp": 5})
	_at(1000)
	ok("cast again meanwhile: only the new one", ItemPlay.records(ch).map(func(r): return str(r.key)) == ["sp:aid2"], ItemPlay.records(ch))
	ch = _hero()
	_guest(ch, g)
	ch.spells.append({"name": "Bless", "level": 1, "duration": "Concentration, up to 1 minute", "description": ""})
	Play.concentrate(ch, "Bless")
	ItemPlay.add_spell(ch, {"name": "Bless", "conc": "Bless", "from": "", "fight": "", "round": 0, "rounds": 10, "hours": 0.0})
	net._clock_tick()
	ok("Bless on yourself: one line", Clock.left(ch).map(func(r): return r.name) == ["Bless"], Clock.left(ch))
	_at(1060)
	ok("…and one name when it ends", str(net.alert.get("text", "")) == "Time's up: Bless ended after 1 minute." and ItemPlay.records(ch).is_empty(), net.alert)

	# 14. Dead, and the phone reconnects: when they died is told again.
	net._out = []
	net._sent_me = net._me_now()
	net._sent_me.erase("de")
	net.status = "Waiting to be let in"
	net._me_check_at = -5000
	net._check_me()
	ok("not let in yet: nothing told", out("me").is_empty() and not net._sent_me.has("de"), net._out)
	net._me_check_at = -5000
	net.status = "At the table"
	var tcp = net._tcp
	net._tcp = StreamPeerTCP.new()
	net._check_me()
	ok("let in: the time of death goes with it", out("me").size() == 1 and out("me")[0].has("de"), net._out)
	net._tcp = tcp
	net.status = ""
	net._out = []
	await process_frame

func _host() -> void:
	net.role = "host"
	net.ch = {"name": "Bram", "maps": []}
	net.dm = "devD"
	net.peers = {1: _peer("devD", "The DM"), 3: _peer("devJ", "Jenna")}
	net.held = []
	net.fight = {}
	net._fight_undo = []
	net._clock_gone()
	net.the_clock()
	net.clock["on"] = true
