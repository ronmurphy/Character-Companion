# The saved nights (ui/nights.gd, core/play_history.gd nights): which are listed and what's said of each, the
# switch that keeps a player's copy, and Send, to a pretend computer: every file, the night itself last,
# and what's said when it can't.
#   CC_HISTORY_DIR=DIR/h CC_AGENT_CFG=DIR/agent.cfg godot --headless --path app -s res://tests/nights_check.gd -- DIR
extends SceneTree

const K := preload("res://ui/kit.gd")
const Nights := preload("res://ui/nights.gd")
const PH := preload("res://core/play_history.gd")
const Themes := preload("res://ui/themes.gd")
const Prefs := preload("res://core/agent_prefs.gd")
const Check := preload("res://tests/help_out_check.gd")

# The link to the computer, as much of it as Send uses (core/plasma_link.gd).
class Computer extends Node:
	var state := "off"
	var error := ""
	var got := []
	var refuse := ""  # what it answers the second file
	var dead := false
	var asleep := false  # takes the file and never says so
	func start() -> void:
		state = "connecting"
		await get_tree().process_frame
		state = "error" if dead else "ready"
		error = "Couldn't reach the computer." if dead else ""
	func put_file(name: String, bytes: PackedByteArray, done: Callable) -> void:
		await get_tree().process_frame
		if asleep:
			return
		if refuse != "" and got.size() == 1:
			done.call(refuse)
			return
		got.append([name, bytes.size()])
		done.call("")

var fails := 0
var net

func ok(what: String, yes: bool, got = null) -> void:
	print(("PASS " if yes else "FAIL ") + what + ("" if yes else ": got %s" % [got]))
	fails += 0 if yes else 1

func eq(what: String, got, want) -> void:
	ok(what, got == want, "%s, want %s" % [got, want])

func _initialize() -> void:
	_run.call_deferred()

func press(c: Control) -> void:
	if c == null:
		ok("something to press", false, "none")
		return
	for down in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = down
		ev.global_position = c.get_global_rect().get_center()
		ev.position = ev.global_position
		c.gui_input.emit(ev)

func labels(n: Node) -> Array:
	return n.find_children("*", "Label", true, false).filter(func(l): return not l.is_queued_for_deletion()).map(func(l): return str(l.text)) if n != null else []

func write(at: String, lines: Array, tail := "") -> void:
	var f := FileAccess.open(at, FileAccess.WRITE)
	for l in lines:
		f.store_line(JSON.stringify(l))
	f.store_string(tail)
	f.close()

func mark(id: String, t: float, more := {}) -> Dictionary:
	return {"k": "log", "t": t, "e": {"id": id, "k": "mark", "by": "Holt", "text": "the soup pot"}.merged(more, true)}

func _run() -> void:
	var dir: String = OS.get_cmdline_user_args()[0]
	OS.low_processor_usage_mode = false
	K.S = 1.0
	create_timer(25.0).timeout.connect(func():
		print("FAIL timed out (a script error stopped the check)")
		quit(2))
	load("res://ui/dm_dock.gd").PREFS = dir.path_join("nights.cfg")
	OS.set_environment("CC_TABLE_ID", "dev-holt")
	var h := PH.dir()
	DirAccess.make_dir_recursive_absolute(h)
	var t: Dictionary = Themes.get_theme("obsidian")
	var start := func(at: String, eyes: String) -> Dictionary: return {"k": "start", "v": 2, "t": 0.0, "table": "Morrow's table", "at": at, "eyes": eyes}
	# A long night: two hearts (one had its words changed, a third was taken off), a map, a creature's
	# picture, and a last line a crash cut short.
	var long: String = h.path_join("2026-12-25 19-30 Morrow's table.jsonl")
	write(long, [start.call("2026-12-25T19:30:05", "dm"), mark("a", 60.0), mark("a", 70.0, {"text": "right through the soup pot"}), mark("b", 90.0),
		mark("c", 95.0), mark("c", 99.0, {"undone": true}), {"k": "log", "t": 11520.0, "e": {"id": "d", "k": "check", "what": "\"k\":\"mark\""}}], "{\"k\":\"move\",\"t\":1")
	write(long.trim_suffix(".jsonl") + ".map-1.jpg", [], "map")
	write(long.trim_suffix(".jsonl") + ".art-my_ogre.png", [], "ogre")
	# The same minute's second file has a name that starts the same: its own night.
	write(h.path_join("2026-12-25 19-30 Morrow's table (2).jsonl"), [start.call("2026-12-25T19:30:40", "player"), {"k": "end", "t": 600.0}])
	write(h.path_join("2026-12-25 19-30 Morrow's table (2).map-1.jpg"), [], "map two")
	write(h.path_join("2026-12-20 08-00 A try.jsonl"), [start.call("2026-12-20T08:00:00", "dm"), {"k": "end", "t": 40.0}])
	write(h.path_join("2026-12-21 08-00 A short joke.jsonl"), [start.call("2026-12-21T00:05:00", "player"), mark("z", 12.0), {"k": "end", "t": 40.0}])
	write(h.path_join("2026-12-19 08-00 Not ours.jsonl"), [{"hello": 1}])
	var skipped := []
	var all := PH.nights(12, "", skipped)
	eq("newest first; a try and a file that isn't ours left out, a short one with a heart in", all.map(func(n): return n.file.get_file()),
		["2026-12-25 19-30 Morrow's table.jsonl", "2026-12-25 19-30 Morrow's table (2).jsonl", "2026-12-21 08-00 A short joke.jsonl"])
	eq("two left out", skipped.size(), 2)
	var n0: Dictionary = all[0] if all.size() else {}
	eq("two hearts: one changed counts once, one taken off doesn't", n0.get("hearts"), 2)
	eq("its length, past a last line cut short", n0.get("secs"), 11520.0)
	eq("its files: the pictures, then the night", PH.parts(long).map(func(f): return f.get_file().trim_prefix("2026-12-25 19-30 Morrow's table")), [".art-my_ogre.png", ".map-1.jpg", ".jsonl"])
	eq("in words", [Nights.when("2026-12-25T19:30:05"), Nights.when("2026-12-21T00:05:00"), Nights.when(""), Nights.long(11520.0), Nights.long(3600.0), Nights.long(2640.0), Nights.long(20.0)],
		["Fri, Dec 25 · 7:30 pm", "Mon, Dec 21 · 12:05 am", "A night", "3 h 12 min", "1 h 00 min", "44 min", "under a minute"])
	# The card, a player's.
	var ch: Dictionary = Check.new().who("Holt", "2024")
	net = load("res://core/table_net.gd").get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.ch = ch
	var c: Control = Nights.open(self, t, net, ch)
	await process_frame
	await process_frame
	eq("a player's copy is off until they say so", PH.night_on(), false)
	press(c.find_child("KeepNight", true, false))
	eq("the switch keeps it", PH.night_on(), true)
	await process_frame
	press(c.find_child("KeepNight", true, false))
	eq("…and lets it go", PH.night_on(), false)
	await process_frame
	var said := " | ".join(labels(c))
	ok("the nights, with their hearts and whose copy", said.contains("Fri, Dec 25 · 7:30 pm | Morrow's table | 3 h 12 min · 0.1 MB · the DM's copy | 2") and said.contains("a player's copy"), said)
	ok("the try is said to be left out", said.contains("2 shorter than 2 minutes aren't listed."), said)
	eq("no computer set up: no Send", labels(c).count("Send"), 0)
	Prefs.set_values({"kind": "api", "relay_host": "boston"})  # another agent now: the old computer's name is still there
	eq("an agent that isn't on a computer: no Send", Nights.can_send(), false)
	# With one: the agent settings' "Through my computer".
	Prefs.set_values({"kind": "relay", "relay_host": "boston"})
	c = Nights.open(self, t, net, ch)
	await process_frame
	eq("through my computer: a Send for each", labels(c).count("Send"), 3)
	var pc := Computer.new()
	root.add_child(pc)
	Nights.link_for = func(_who, _tree): return pc
	var read_once = c._all
	press(c.find_child("SendNight", true, false))
	Nights.send(self, net, ch, all[1].file)  # one at a time: not sent
	for i in 30:
		await process_frame
	eq("every file to Nights/, the night last", pc.got, [["Nights/2026-12-25 19-30 Morrow's table.art-my_ogre.png", 4], ["Nights/2026-12-25 19-30 Morrow's table.map-1.jpg", 3],
		["Nights/2026-12-25 19-30 Morrow's table.jsonl", FileAccess.get_file_as_bytes(long).size()]])
	ok("…and the card says so", labels(c).any(func(x): return x.begins_with("On your computer")), labels(c))
	eq("…with Send back on each", labels(c).count("Send"), 3)
	ok("the nights are read once, not again at each file sent", is_same(read_once, c._all))
	ok("where they are: the folder's name", labels(c).any(func(x): return x.contains("They're in ") and not x.contains("They're in .")), labels(c))
	eq("…an Android that keeps them in the app", Nights.folder(PH.own_dir().path_join("2026-12-25 19-30 A table.jsonl")), "the app's history folder")
	pc.got = []
	pc.refuse = "The disk is full"
	c.close()  # sending goes on without the card
	Nights.send(self, net, ch, long)
	for i in 30:
		await process_frame
	eq("refused: it stops there, so the night itself isn't there half", [pc.got.size(), Nights.said.get(long), Nights.sending], [1, "Not sent. The disk is full", ""])
	pc.refuse = ""
	pc.asleep = true
	Nights.wait_ms = 60
	await Nights.send(self, net, ch, long)
	eq("no answer while still connected: too long, not closed", Nights.said.get(long), "Not sent. Your computer took too long. Try again?")
	pc.state = "off"
	pc.dead = true
	await Nights.send(self, net, ch, long)
	eq("no computer: why", [Nights.said.get(long), Nights.sending], ["Not sent. Couldn't reach the computer.", ""])
	Nights.link_for = func(_who, _tree): return null
	await Nights.send(self, net, ch, long)
	eq("no link at all: why", Nights.said.get(long), "Not sent. No computer is set up in the agent settings.")
	# The DM's device keeps every night by itself: no switch.
	var dm := {"id": "dm", "kind": "dm", "identity": {"name": "Morrow"}}
	PH.set_night(true)
	c = Nights.open(self, t, net, dm)
	await process_frame
	press(c.find_child("KeepNight", true, false))
	ok("the DM: said, and nothing to switch", PH.night_on() and labels(c).any(func(x): return x.begins_with("You're running this table")), labels(c))
	c.close()
	print("%d failed" % fails)
	quit(1 if fails else 0)
