# Your turn's bar on a phone held upright (the user's pick B, 2026-12-24, mockups/shots/app/
# turn-bar-phone-options.jpg): two rows of three equal columns, nothing past the edge, whatever a turn
# holds; and the Action's dots beside its word, with room for a fighter's eight.
#   godot --headless --path app -s res://tests/turn_bar_check.gd -- DIR
extends SceneTree

const K := preload("res://ui/kit.gd")
const Check := preload("res://tests/help_out_check.gd")
const Themes := preload("res://ui/themes.gd")
const Fight := preload("res://core/fight.gd")
const Play := preload("res://core/play.gd")

var fails := 0
var net
var tu
var ch: Dictionary

func ok(what: String, yes: bool, got = null) -> void:
	print(("PASS " if yes else "FAIL ") + what + ("" if yes else ": got %s" % [got]))
	fails += 0 if yes else 1

func eq(what: String, got, want) -> void:
	ok(what, got == want, "%s, want %s" % [got, want])

func _initialize() -> void:
	_run.call_deferred()

# The tile (or button) whose first words are these.
func tile(words: String) -> Control:
	for l in tu._strip.find_children("*", "Label", true, false):
		if str(l.text) == words:
			var c: Node = l
			while c is Control and (c as Control).gui_input.get_connections().is_empty():
				c = c.get_parent()
			return c as Control
	return null

func under(words: String) -> String:
	var box: Node = tile(words).find_children("*", "VBoxContainer", true, false)[0]
	return str(box.get_child(1).text)

# [the rows, how many dots in each, how many are full]
func dots() -> Array:
	var d: Node = tu._strip.find_child("ActionDots", true, false)
	return [] if d == null else [d.get_child_count(), d.get_children().reduce(func(n, c): return n + int(c.get_meta("filled")), 0)]

func build() -> void:
	tu._kit_for = ""
	tu._build()
	for k in 5:
		await process_frame

# Three equal columns, inside the screen, with nothing sticking out of its box.
func grid(what: String, w: float) -> void:
	var a: Array = ["Action", "Bonus action", "Reaction", "Move", "End turn"].map(func(x): return tile(x).get_global_rect())
	var gap := 8.0
	ok("%s: three equal columns" % what, absf(a[0].size.x - a[1].size.x) < 1.5 and absf(a[1].size.x - a[2].size.x) < 1.5, a)
	ok("%s: Move takes two of them, End turn the third" % what, absf(a[3].size.x - (2 * a[0].size.x + gap)) < 1.5 and absf(a[4].position.x - a[2].position.x) < 1.5 and absf(a[4].size.x - a[2].size.x) < 1.5, a)
	ok("%s: two rows, each one height" % what, a[0].size.y == a[1].size.y and a[1].size.y == a[2].size.y and a[3].size.y == a[4].size.y and a[3].position.y >= a[0].end.y, a)
	var strip: Rect2 = tu._strip.get_global_rect()
	ok("%s: inside the screen" % what, strip.position.x >= 0 and strip.end.x <= w and a.all(func(r): return strip.encloses(r)), [strip, w])
	var d: Control = tu._strip.find_child("ActionDots", true, false)
	if d != null:
		ok("%s: the dots inside Action's box" % what, a[0].grow(-4).encloses(d.get_global_rect()), [a[0], d.get_global_rect()])

func _run() -> void:
	var dir: String = OS.get_cmdline_user_args()[0]
	OS.low_processor_usage_mode = false
	K.S = 1.0
	create_timer(20.0).timeout.connect(func():
		print("FAIL timed out (a script error stopped the check)")
		quit(2))
	load("res://ui/dm_dock.gd").PREFS = dir.path_join("turn_bar.cfg")
	OS.set_environment("CC_TABLE_ID", "dev-holt")
	ch = Check.new().who("Holt", "2024", {"classes": [{"name": "Fighter", "level": 20, "hitDie": 10}], "features": [{"name": "Three Extra Attacks"}, {"name": "Action Surge (1 use)"}]})
	net = load("res://core/table_net.gd").get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.role = "guest"
	net._dm = "dev-dm"
	net._guest_players = [{"name": "Morrow", "id": "dev-dm", "dm": true, "device": "Phone"}, {"name": "Holt", "id": "dev-holt", "device": "Phone"}]
	net.ch = ch
	net.fight = Fight.start([{"id": "p1", "name": "Holt", "owner": "dev-holt", "me": true, "c": 2, "r": 2}, {"id": "g1", "name": "Bandit", "c": 3, "r": 2, "hp": 30, "hp_max": 52}], net.my_id())
	for e in net.fight.list:
		e["init"] = 18 if e.id == "p1" else 9
	net.fight["round"] = 1
	net.fight["cur"] = "p1"
	tu = load("res://ui/turn_ui.gd").new()
	root.add_child(tu)
	tu.set_character(ch, "obsidian")
	tu.active = true
	tu.set_process(false)
	tu._hook(net)
	for w in [412.0, 360.0, 320.0]:
		net.fight.round += 1
		tu._area = Rect2(0, 0, w, 780)
		await build()
		eq("%d wide: four attacks, one row of four dots" % w, [under("Action"), dots()], ["4 attacks", [1, 4]])
		grid("%d wide" % w, w)
		net.turn_use("attack")
		await build()
		eq("%d wide: one made" % w, [under("Action"), dots()], ["3 attacks left", [1, 3]])
		net.turn_use("surge", "Action Surge")
		await build()
		eq("%d wide: Action Surge, a row of dots for each action, the second one's emptied first" % w, [under("Action"), dots()], ["7 attacks left", [2, 7]])
		grid("%d wide, Action Surge" % w, w)
		# All a turn can add: prone, holding someone, a bonus action's long name.
		Play.set_condition(ch, "Prone", true)
		Fight.entry(net.fight, "g1")["conds"] = [{"n": "Grappled"}]
		Fight.entry(net.fight, "g1")["src"] = {"Grappled": {"id": "p1", "gap": 1}}
		net.my_turn()["bonus"] = true
		net.my_turn()["did"] = ["Bonus: Something With a Very Long Name"]
		await build()
		ok("%d wide: Stand up and Let go in the Move box" % w, ["StandUp", "LetGo"].all(func(n): return tu._strip.find_child(n, true, false) != null and tile("Move").get_global_rect().encloses(tu._strip.find_child(n, true, false).get_global_rect())), tile("Move").get_global_rect())
		if w == 412.0:
			ok("412 wide: they're side by side, so End turn stays a button", tu._strip.find_child("StandUp", true, false).get_global_rect().position.y == tu._strip.find_child("LetGo", true, false).get_global_rect().position.y)
		grid("%d wide, a crowded turn" % w, w)
		Play.set_condition(ch, "Prone", false)
		Fight.entry(net.fight, "g1").erase("conds")
		Fight.entry(net.fight, "g1").erase("src")
	# The heart: in the title's row, at its right end.
	var h: Control = tu._strip.find_child("Heart", true, false)
	ok("the heart is in the title's row, not in a row of its own", h != null and h.get_global_rect().end.y <= tile("Action").get_global_rect().position.y, h.get_global_rect() if h != null else null)
	# The Ask button on a sheet, with the turn order's bar along its foot: above the bar when the bar
	# reaches it, back down when it doesn't, and when the fight ends.
	var sh = load("res://ui/sheet.gd").new().setup(ch)
	root.add_child(sh)
	sh.size = Vector2(412, 780)
	for k in 6:
		await process_frame
	var rest: float = sh._pill_rest().y
	var many := []
	for i in 6:
		many.append({"id": "b%d" % i, "name": "Bandit %d" % i, "init": 8 - i})
	net.fight.list.append_array(many)
	net.fight.cur = "g1"
	tu._area = Rect2(0, 0, 412, 730)
	await build()
	var bar: Rect2 = tu._tracker.get_global_rect()
	ok("somebody else's turn, a long order: Ask is above it, not under", sh._pill.get_global_rect().end.y <= bar.position.y and sh._pill.position.y < rest, [sh._pill.get_global_rect(), bar])
	tu._clear()
	await process_frame
	ok("no fight: Ask is back at the foot", absf(sh._pill.position.y - rest) < 1.0, [sh._pill.position.y, rest])
	sh.queue_free()
	net.fight.list = net.fight.list.slice(0, 2)
	net.fight.cur = "p1"
	tu._tracker = null
	# Wider: one row, the dots beside the word there too.
	net.fight.round += 1
	tu._area = Rect2(0, 0, 1000, 700)
	await build()
	eq("a wide screen: the same words and dots", [under("Action"), dots()], ["4 attacks", [1, 4]])
	ok("a wide screen: one row", tile("Action").get_global_rect().position.y == tile("Move").get_global_rect().position.y, [tile("Action").get_global_rect(), tile("Move").get_global_rect()])
	print("%d failed" % fails)
	net.role = ""
	quit(1 if fails else 0)
