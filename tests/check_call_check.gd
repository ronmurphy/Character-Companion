# The DM asks for an ability check (core/check_call.gd, core/table_net.gd call_check, ui/save_call.gd Check,
# ui/check_ask.gd, ui/check_card.gd). SRD 5.1 page 79, group checks: "If at least half the group succeeds, the whole
# group succeeds."
#   unit: the bonus, Reliable Talent, Guidance, the count of a group; the DM's window and both cards; the history's words.
#   host + guest, two devices on one computer: the host is the DM, the guest a player: a check rolled on the phone, a
#     group's with someone who never answers, a number the DM typed with the DC hidden, one asked while they're away.
#   godot --headless --path app -s res://tests/check_call_check.gd -- unit
#   CC_TABLE_PORTS=820 CC_TABLE_CFG=/tmp/x/h.cfg CC_TABLE_ID=aaaa godot --headless --path app -s res://tests/check_call_check.gd -- host /tmp/x &
#   CC_TABLE_PORTS=820 CC_TABLE_ASK=127.0.0.1 CC_TABLE_CFG=/tmp/x/g.cfg CC_TABLE_ID=bbbb godot --headless --path app -s res://tests/check_call_check.gd -- guest /tmp/x
extends SceneTree

const Net := preload("res://core/table_net.gd")
const Call := preload("res://core/check_call.gd")
const Play := preload("res://core/play.gd")
const SaveCall := preload("res://ui/save_call.gd")
const CheckAsk := preload("res://ui/check_ask.gd")
const CheckCard := preload("res://ui/check_card.gd")
const CombatLog := preload("res://ui/combat_log.gd")
const Themes := preload("res://ui/themes.gd")

var _fails := 0

func _initialize() -> void:
	_run.call_deferred()

func ok(what: String, good: bool, got = "") -> void:
	print(("PASS " if good else "FAIL ") + what + ("" if good else "  got: " + str(got)))
	if not good:
		_fails += 1

func _wait(cond: Callable, ms: int) -> bool:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < ms:
		if cond.call():
			return true
		await process_frame
	return cond.call()

func _tap(c: Control) -> void:
	if c == null:
		ok("something to tap", false)
		return
	for down in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = down
		ev.global_position = c.get_global_rect().get_center()
		c.gui_input.emit(ev)

func _labels(n: Node) -> Array:
	return n.find_children("*", "Label", true, false).filter(func(x): return x.is_visible_in_tree()).map(func(x): return x.text) if n != null else []

func _card() -> Node:
	for c in root.find_children("*", "VBoxContainer", true, false):
		if c.has_meta("check") and not c.is_queued_for_deletion():
			return c
	return null

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	root.size = Vector2i(1400, 900)
	if args[0] == "unit":
		await _unit()
	else:
		if OS.get_environment("CC_TABLE_PORTS") == "":
			print("FAIL set CC_TABLE_PORTS=820, so this test can't join a real table")
			quit(1)
			return
		var net = Net.get_net(self)
		if args[0] == "host":
			await _host(net, args[1])
		else:
			await _guest(net)
	quit(1 if _fails else 0)

# A rogue: DEX 16, trained in Stealth. Level 11 has Reliable Talent in both years.
func _rogue(level := 5, year := "2014") -> Dictionary:
	var c := {"id": "g1", "identity": {"name": "Old Snag"}, "classes": [{"name": "Rogue", "level": level}], "maps": [], "rules": {"edition": year}, "hp": {"base": 30},
		"abilities": {"dex": {"base": 16}, "con": {"base": 10}, "wis": {"base": 8}}, "state": {}, "features": [],
		"modifiers": [{"type": "proficiency", "subType": "stealth"}]}
	if level >= 11:
		c.features.append({"name": "Reliable Talent", "kind": "class"})
	return c

const STEALTH := {"ab": "dex", "skill": "stealth", "dc": 13, "why": "Sneak past the guards"}

func _unit() -> void:
	ok("Dexterity's skills: three", Call.skills("dex").map(func(s): return s[1]) == ["Acrobatics", "Sleight of Hand", "Stealth"], Call.skills("dex"))
	ok("Constitution has none", Call.skills("con").is_empty())
	ok("every skill is under one ability", ["str", "dex", "con", "int", "wis", "cha"].reduce(func(n, a): return n + Call.skills(a).size(), 0) == 18)
	ok("the names", Call.title(STEALTH) == "Stealth" and Call.said(STEALTH) == "Stealth (DEX)" and Call.title({"ab": "con"}) == "Constitution" and Call.said({"ab": "con"}) == "CON check",
		[Call.title(STEALTH), Call.said(STEALTH), Call.title({"ab": "con"}), Call.said({"ab": "con"})])
	var c := _rogue()
	var w := Call.rolls_with(c, STEALTH)
	ok("Stealth with +3 DEX and proficiency 3: +6", int(w.bonus) == 6 and w.prof and w.mode == "", w)
	ok("just DEX: +3, no proficiency", int(Call.rolls_with(c, {"ab": "dex", "skill": ""}).bonus) == 3 and not Call.rolls_with(c, {"ab": "dex", "skill": ""}).prof, Call.rolls_with(c, {"ab": "dex", "skill": ""}))
	var r := Call.result(c, STEALTH, w, {"n": 7})
	ok("7 + 6 = 13 makes DC 13", int(r.total) == 13 and r.made and r.sum == "7 + 6", r)
	ok("6 + 6 = 12 misses it", not Call.result(c, STEALTH, w, {"n": 6}).made)
	ok("a natural 20 isn't a success by itself, nor a 1 a failure", not Call.result(c, STEALTH.merged({"dc": 30}, true), w, {"n": 20}).made and Call.result(c, STEALTH.merged({"dc": 7}, true), w, {"n": 1}).made)
	r = Call.result(c, STEALTH, w, {"n": 5, "insp": 4, "plus": [[3, "Guidance"]]})
	ok("a bard's die and Guidance are in the sum", int(r.total) == 18 and r.sum == "5 + 6 + 3 Guidance + 4 Bardic Inspiration", r)
	for year in ["2014", "2024"]:
		var hi := _rogue(11, year)
		var wh := Call.rolls_with(hi, STEALTH)
		r = Call.result(hi, STEALTH, wh, {"n": 4})
		ok("%s: Reliable Talent makes a 4 a 10" % year, int(r.d) == 10 and int(r.total) == 10 + int(wh.bonus) and str(r.note).contains("Reliable Talent"), r)
		r = Call.result(hi, {"ab": "wis", "skill": "perception", "dc": 10}, Call.rolls_with(hi, {"ab": "wis", "skill": "perception"}), {"n": 4})
		ok("%s: not on a skill they aren't trained in" % year, int(r.d) == 4, r)
	Play.set_condition(c, "Poisoned", true)
	ok("Poisoned: disadvantage, and it says why", Call.rolls_with(c, STEALTH).mode == "dis" and str(Call.rolls_with(c, STEALTH).why).contains("Poisoned"), Call.rolls_with(c, STEALTH))
	ok("Poisoned with a friend's Help: they cancel", Call.rolls_with(c, STEALTH, "Holt's Help").mode == "")
	Play.set_condition(c, "Poisoned", false)
	ok("a friend's Help: advantage", Call.rolls_with(c, STEALTH, "Holt's Help").mode == "adv")
	for i in 40:
		var ar := Call.app_roll(c, w)
		if int(ar.n) < 1 or int(ar.n) > 20:
			ok("the app's own roll is a d20", false, ar)
	# A group: at least half.
	var line := func(made, more := {}) -> Dictionary: return {"k": "check", "ask": true, "group": "g", "total": 10, "made": made}.merged(more, true)
	for x in [[[true, true, false], true, "2 of 3 made it: the group does it"], [[true, false, false], false, "1 of 3 made it: the group fails"], [[true, false], true, "1 of 2 made it: the group does it"],
			[[true, true, false, false, false], false, "2 of 5 made it: the group fails"]]:
		var y := Call.tally(x[0].map(line))
		ok("%s" % x[2], y.ok == x[1] and y.over and Call.group_said(y) == x[2], [y, Call.group_said(y)])
	var some := [line.call(true), {"k": "check", "ask": true, "group": "g"}, {"k": "check", "ask": true, "group": "g"}]
	ok("one in, two to come: it isn't over", not Call.tally(some).over and Call.group_said(Call.tally(some)) == "1 made it so far, 2 needed", Call.group_said(Call.tally(some)))
	some[1]["undone"] = true
	some[2]["undone"] = true
	ok("the two left out don't count", Call.tally(some).over and Call.group_said(Call.tally(some)) == "1 of 1 made it: the group does it", Call.group_said(Call.tally(some)))
	# The last roll came while the DM's device was away: the group's result is written once it's back (the review, 2026-12-26).
	var net = Net.get_net(self)
	var mode: int = net.process_mode
	net.process_mode = Node.PROCESS_MODE_DISABLED
	var before := [net.role, net._dm]
	net.role = "guest"
	net._dm = net.my_id()
	var asked := {"k": "check", "ask": true, "group": "g9", "what": "Stealth", "dc": 13, "hide_dc": true, "together": true}
	net._guest_message({"t": "log_all", "list": [asked.merged({"id": "a1", "to_dev": "p1", "total": 15, "made": true}), asked.merged({"id": "a2", "to_dev": "p2", "total": 4, "made": false})]})
	await process_frame
	await process_frame
	ok("back at the table: the group's result is written, for the DM alone with the DC hidden", net.log_entry("g9").get("group_end", false) == true and str(net.log_entry("g9").said) == "1 of 2 made it: the group does it" and net.log_entry("g9").dm_only == true, net.combat_log)
	net._guest_message({"t": "log_all", "list": [asked.merged({"id": "a3", "group": "g8", "to_dev": "p1", "total": 15, "made": true}, true), asked.merged({"id": "a4", "group": "g8", "to_dev": "p2"}, true)]})
	await process_frame
	await process_frame
	ok("…not while someone still rolls", net.log_entry("g8").is_empty(), net.combat_log)
	ok("a hidden DC isn't in the player's own log", not Net._trail_line(asked).contains("13") and Net._trail_line(asked.merged({"hide_dc": false}, true)).contains("13"), Net._trail_line(asked))
	# The DM typed a number just as the player's own roll came: the same total on every device, whichever came first.
	var own := asked.merged({"id": "a5", "group": "g7", "to_dev": "p1", "total": 18, "d": 12, "sum": "12 + 6", "made": true}, true)
	var typed := own.merged({"total": 9, "d": 3, "sum": "3 + 6", "made": false, "typed": true}, true)
	for order in [[own, typed], [typed, own]]:
		net.combat_log.clear()
		net._log_merge(asked.merged({"id": "a5", "group": "g7", "to_dev": "p1"}, true))
		for x in order:
			net._log_merge(x)
		var end: Dictionary = net.log_entry("a5")
		ok("the DM's number and the player's roll crossed, %s first: the DM's counts" % ("the roll" if order[0] == own else "the number"),
			int(end.total) == 9 and str(end.sum) == "3 + 6" and end.made == false, end)
	net._log_merge({"id": "a5", "k": "check", "undone": true})
	ok("…and the line can still change otherwise", net.log_entry("a5").get("undone", false) == true)
	net.combat_log.clear()
	net._out.clear()
	net.role = before[0]
	net._dm = before[1]
	net.process_mode = mode
	# The history's words.
	var t: Dictionary = Themes.get_theme("obsidian")
	var e := {"k": "check", "ask": true, "who": "Eri", "what": "Stealth", "why": "Sneak past the guards", "dc": 13}
	ok("asked: rolling", CombatLog.words(e, t)[0] == "Eri: Stealth" and CombatLog.words(e, t)[1] == "rolling · Sneak past the guards · DC 13", CombatLog.words(e, t))
	e.merge({"total": 9, "made": false})
	ok("rolled: missed", CombatLog.words(e, t)[1] == "9 · missed · Sneak past the guards · DC 13", CombatLog.words(e, t))
	e["hide_dc"] = true
	ok("a hidden DC: a player sees the number and no more", CombatLog.words(e, t)[1] == "9 · Sneak past the guards" and CombatLog.words(e, t)[2] == t.accent, CombatLog.words(e, t))
	ok("and the DM all of it", CombatLog.words(e, t, true)[1] == "9 · missed · Sneak past the guards · DC 13", CombatLog.words(e, t, true))
	# The player's card.
	var q := STEALTH.merged({"together": true})
	var p: Control = CheckAsk.new().setup_check(t, c, q, w)
	root.add_child(p)
	await process_frame
	var said := _labels(p)
	ok("the player's card", said.has("The DM asks for a check") and said.has("Stealth (DEX) · DC 13 · Sneak past the guards") and said.has("Your Stealth: +6")
		and said.has("Together: at least half of you have to make it.") and said.has("Roll") and said.has("I rolled"), said)
	ok("no save's words on it", not said.any(func(x): return str(x).to_lower().contains("save") or str(x).contains("On a fail")), said)
	p.queue_free()
	Play.set_condition(c, "Poisoned", true)
	p = CheckAsk.new().setup_check(t, c, STEALTH.merged({"hide_dc": true}), Call.rolls_with(c, STEALTH))
	root.add_child(p)
	await process_frame
	said = _labels(p)
	ok("a hidden DC isn't on it; Poisoned picks Disadvantage", said.has("Stealth (DEX) · Sneak past the guards") and not said.any(func(x): return str(x).contains("DC")) and said.has("Poisoned: disadvantage") and p._mode == 2, said)
	p.queue_free()
	Play.set_condition(c, "Poisoned", false)
	# Reliable Talent on the card: the 4 is a 10 before anyone asks "it failed".
	var hi2 := _rogue(11)
	p = CheckAsk.new().setup_check(t, hi2, STEALTH, Call.rolls_with(hi2, STEALTH))
	root.add_child(p)
	var got := []
	p.done.connect(func(x): got.append(x))
	var mine := {"n": 4, "how": ""}
	p._counts(mine)
	p._finish(mine)
	await _wait(func(): return got.size() > 0, 2000)
	ok("the card's answer: 10, and it fell as a 4", got.size() == 1 and int(got[0].n) == 10 and int(got[0].nat) == 4 and str(got[0].how).contains("Reliable Talent"), got)
	r = Call.result(hi2, STEALTH, Call.rolls_with(hi2, STEALTH), got[0])
	ok("said once in the history", str(r.note).count("Reliable Talent") == 1 and int(r.d) == 10, r)

func _host(net, dir: String) -> void:
	var img := Image.create(64, 64, false, Image.FORMAT_RGB8)
	img.save_png(dir.path_join("m.png"))
	var rec := {"map": dir.path_join("m.png"), "grid": {"across": 8, "down": 8}, "tokens": [{"id": "p1", "name": "Old Snag", "owner": "bbbb", "c": 1, "r": 1}]}
	var dm := {"id": "dm", "kind": "dm", "identity": {"name": "Dungeon Master"}, "maps": [rec], "state": {}}
	print("host: ", net.host(dm, func(): pass))  # never saved: nothing written outside the test
	load("res://ui/dm_dock.gd").PREFS = dir.path_join("app.cfg")
	net.shared_file = "m.png"
	var t: Dictionary = Themes.get_theme("obsidian")
	ok("the player is in", await _let_in(net))
	ok("their sheet came", await _wait(func(): return not net.sheet_for("bbbb").is_empty(), 5000))
	# 1. The window: Save | Check.
	var pop: Control = SaveCall.open(self, t, net)
	await process_frame
	ok("it opens as a save, with no skills", _labels(pop).has("Call a save") and not _labels(pop).has("Stealth") and _labels(pop).has("ON A FAIL, ALSO"), _labels(pop))
	_tap(pop.find_child("Kind_Check", true, false))
	await process_frame
	var said := _labels(pop)
	ok("Check: DEX's skills, who has to make it, and nothing of a save", said.has("Call a check") and said.has("Just DEX") and said.has("Stealth") and said.has("WHO HAS TO MAKE IT")
		and not said.has("ON A FAIL, ALSO") and not said.has("Half on a success") and not said.has("Prone") and not pop._dmg.visible, said)
	_tap(pop.find_child("Ab_CON", true, false))
	await process_frame
	ok("CON has no skills of its own: just CON, and More for the others", _labels(pop._skills) == ["Just CON", "More ›"], _labels(pop._skills))
	_tap(pop.find_child("Ab_DEX", true, false))
	await process_frame
	_tap(pop.find_child("Skill_stealth", true, false))
	await process_frame
	_tap(pop.find_child("DcDown", true, false))
	await process_frame
	(pop.find_child("What", true, false) as LineEdit).text = "Sneak past the guards"
	_tap(pop.find_child("SendCall", true, false))
	await _wait(func(): return false, 200)
	ok("it closes, and the DM's card is up: rolling", root.get_node_or_null("SaveCall") == null and _labels(_card()).has("Stealth") and _labels(_card()).has("DC 14")
		and _labels(_card()).has("Rolling…") and _labels(_card()).has("Type the number"), _labels(_card()))
	var e: Dictionary = net.combat_log.filter(func(x): return x.get("ask", false) == true)[-1]
	ok("nothing in the history is a hit (an older app would roll a save)", not net.combat_log.any(func(x): return str(x.k) == "hit"))
	ok("their roll comes in", await _wait(func(): return net.log_entry(str(e.id)).has("total"), 15000))
	e = net.log_entry(str(e.id))
	ok("with +6, against DC 14", int(e.total) == int(e.d) + 6 and e.made == (int(e.total) >= 14) and str(e.dev) == "bbbb", e)
	await process_frame
	ok("on the card: the total and how it went", _labels(_card()).has(str(int(e.total))) and _labels(_card()).has("made it" if e.made else "missed") and not _labels(_card()).has("Type the number"), _labels(_card()))
	if _card() != null:
		_card().queue_free()
	# 1b. The DM typed a number while that roll was on its way: theirs counts on both devices.
	var n := 3 if int(e.d) == 2 else 2
	net._check_put(e, Call.result(net.sheet_for("bbbb"), e, Call.rolls_with(net.sheet_for("bbbb"), e), {"n": n}).merged({"typed": true}), "bbbb")
	ok("the phone's own roll comes after it", await _wait(func(): return net.combat_log.any(func(x): return str(x.get("text", "")) == "sent late"), 10000))
	ok("the DM's number stays", int(net.log_entry(str(e.id)).total) == n + 6 and net.log_entry(str(e.id)).typed == true, net.log_entry(str(e.id)))
	# 2. Together, with one who never answers.
	var g: String = net.call_check(["bbbb", "cccc"], {"ab": "dex", "skill": "stealth", "why": "Past the dragon", "dc": 1, "together": true})
	CheckCard.open(self, t, net, g)
	ok("the group's roll comes in", await _wait(func(): return Call.tally(Call.lines(net.combat_log, g)).made == 1, 15000), Call.lines(net.combat_log, g))
	await process_frame
	ok("the group waits for the other", _labels(_card()).has("Stealth, together") and _labels(_card()).has("1 made it so far, 1 needed") and net.log_entry(g).is_empty(), _labels(_card()))
	_card().queue_free()
	await process_frame
	CheckCard.open(self, t, net, g)
	await process_frame
	ok("tapped away and opened again: the same card", _labels(_card()).has("1 made it so far, 1 needed"), _labels(_card()))
	_tap(_card().find_child("LeaveOut", true, false))
	ok("Go on without them: the group does it, in the history", await _wait(func(): return str(net.log_entry(g).get("said", "")) == "1 of 1 made it: the group does it", 3000), net.log_entry(g))
	await process_frame
	ok("and on the card", _labels(_card()).has("1 of 1 made it: the group does it") and not _labels(_card()).has("Go on without them"), _labels(_card()))
	_card().queue_free()
	# 3. The DC hidden, and the DM types the number they said.
	g = net.call_check(["bbbb"], {"ab": "wis", "skill": "perception", "why": "", "dc": 12, "hide_dc": true})
	e = Call.lines(net.combat_log, g)[0]
	await _wait(func(): return false, 1500)
	net.check_typed(str(e.id), 7)
	e = net.log_entry(str(e.id))
	ok("typed: it counts at once, with their −1", int(e.get("total", 0)) == 6 and e.made == false and str(e.dev) == "bbbb", e)
	net.check_typed(str(e.id), 19)
	ok("a second number doesn't change it", int(net.log_entry(str(e.id)).total) == 6)
	# 4. Away: it waits for them.
	ok("the player went", await _wait(func(): return not net.peers.values().any(func(pp): return str(pp.device) == "bbbb" and pp.state == "in"), 15000))
	g = net.call_check(["bbbb"], {"ab": "str", "skill": "", "why": "Lift the gate", "dc": 5})
	ok("a check called while they're away waits for them", net._note_wait.get("bbbb", []).size() == 1, net._note_wait)
	ok("they're back", await _let_in(net))
	ok("and their roll comes", await _wait(func(): return Call.lines(net.combat_log, g)[0].has("total"), 15000), Call.lines(net.combat_log, g))
	net.log_put({"k": "fight", "text": "done"})
	await _wait(func(): return false, 1500)

func _let_in(net) -> bool:
	return await _wait(func():
		for x in net.waiting():
			net.let_in(x.id, true)
		return net.peers.values().any(func(pp): return str(pp.device) == "bbbb" and pp.state == "in"), 20000)

func _ask() -> Control:
	var c: Control = root.get_node_or_null("CheckAsk")
	return c if c != null and not c.is_queued_for_deletion() else null

func _guest(net) -> void:
	var gch := _rogue()
	net.look(gch, func(): pass)
	ok("finds the table", await _wait(func(): return net.found.size() > 0, 8000), net.found)
	if net.found.is_empty():
		return
	net.join(net.found.values()[0].ip, net.found.values()[0].port)
	ok("let in", await _wait(func(): return net.status.begins_with("At "), 8000), net.status)
	ok("the DM asks for a check", await _wait(func(): return _ask() != null, 15000))
	var said := _labels(_ask())
	ok("the card: Stealth, DC 14, what for, +6", said.has("Stealth (DEX) · DC 14 · Sneak past the guards") and said.has("Your Stealth: +6") and not said.any(func(x): return str(x).begins_with("Together")), said)
	await _wait(func(): return false, 800)
	Play.set_next_roll(gch, "adv")
	_tap(_ask().find_child("SaveRoll", true, false))
	ok("Roll closes it", await _wait(func(): return _ask() == null, 4000))
	ok("the phone says how it went", await _wait(func(): return _labels(root).any(func(x): return str(x).ends_with("· made it") or str(x).ends_with("· missed")), 3000), _labels(root))
	ok("the one-roll advantage is used up", Play.next_roll(gch) == "")
	# The DM's number crossed it on the way.
	var own: Dictionary = net.combat_log.filter(func(x): return str(x.get("what", "")) == "Stealth")[0].duplicate(true)
	ok("the phone says the DM's number counts", await _wait(func(): return _labels(root).any(func(x): return str(x).begins_with("The DM's number counts. Stealth: ")), 8000), _labels(root))
	net.log_put(own)
	net.log_put({"k": "fight", "text": "sent late"})
	var now: Dictionary = net.log_entry(str(own.id))
	ok("and it stays here too", now.typed == true and int(now.total) != int(own.total), [own, now])
	# Together.
	ok("the group's check", await _wait(func(): return _ask() != null, 15000))
	ok("it says it's together", _labels(_ask()).has("Together: at least half of you have to make it."), _labels(_ask()))
	_tap(_ask().find_child("SaveRoll", true, false))
	ok("the phone hears how the group did", await _wait(func(): return _labels(root).has("Stealth, together: 1 of 1 made it: the group does it"), 8000), _labels(root))
	# Hidden, and the DM types it.
	ok("the third", await _wait(func(): return _ask() != null, 15000))
	ok("no DC on it", _labels(_ask()).has("Perception (WIS)") and not _labels(_ask()).any(func(x): return str(x).contains("DC")), _labels(_ask()))
	ok("the DM's number closes it", await _wait(func(): return _ask() == null, 8000))
	ok("the number, and not whether it was enough", await _wait(func(): return _labels(root).has("Perception: 7 − 1") and _labels(root).has("6"), 3000), _labels(root))
	var mine: Dictionary = net.combat_log.filter(func(x): return str(x.get("what", "")) == "Perception")[0]
	ok("nor in the history", not str(CombatLog.words(mine, Themes.get_theme("obsidian"))[1]).contains("missed"), CombatLog.words(mine, Themes.get_theme("obsidian")))
	# Away for a moment: the next one waits.
	await _wait(func(): return false, 500)
	net.stop()
	await _wait(func(): return false, 3000)
	net.look(gch, func(): pass)
	await _wait(func(): return net.found.size() > 0, 8000)
	if net.found.size():
		net.join(net.found.values()[0].ip, net.found.values()[0].port)
	ok("back at the table", await _wait(func(): return net.status.begins_with("At "), 8000), net.status)
	ok("the check called while away comes", await _wait(func(): return _ask() != null, 15000))
	# Its card goes with the app: the history has it.
	var last: Dictionary = net.combat_log.filter(func(x): return str(x.get("why", "")) == "Lift the gate")[0]
	ok("no Roll my check while its card is up", not net.check_missed(last))
	_ask().queue_free()
	net._check_pads.clear()
	await process_frame
	ok("Roll my check, once it's gone", net.check_missed(last))
	net.roll_check(str(last.id))
	ok("the card again", await _wait(func(): return _ask() != null, 2000))
	_tap(_ask().find_child("SaveRoll", true, false))
	ok("the last roll is in", await _wait(func(): return net.log_entry(str(last.id)).has("total"), 4000))
	ok("the table is done", await _wait(func(): return net.combat_log.any(func(x): return str(x.get("text", "")) == "done"), 15000))
