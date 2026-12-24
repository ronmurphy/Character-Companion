# No rest in a fight (core/play.gd NO_REST; the user, 2026-12-13: "a player can not long rest or
# short rest during combat"): in a fight the sheet's Rest says why instead of opening, a rest menu
# opened before the fight does nothing, and the agent's rest isn't asked; once it's over, both work.
# Run: godot --headless -s res://tests/rest_fight_check.gd -- <D&D Beyond JSON>
extends SceneTree

var fails := 0

func ok(what: String, cond: bool, got = null) -> void:
	print(("PASS " if cond else "FAIL ") + what + ("" if cond else "  got: " + str(got)))
	if not cond:
		fails += 1

func _seen(n: Node, text: String) -> bool:
	for c in n.find_children("*", "Label", true, false):
		if text in str(c.text) and c.is_visible_in_tree() and not c.is_queued_for_deletion():
			return true
	return false

func _init() -> void:
	var ch: Dictionary = load("res://tests/test_char.gd").read(OS.get_cmdline_user_args()[0])
	var Play = load("res://core/play.gd")
	var Tools = load("res://core/agent_tools.gd")
	var net = load("res://core/table_net.gd").get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.role = "guest"
	net.status = "At Morrow's table"
	net.ch = ch
	var sh = load("res://ui/sheet.gd").new().setup(ch)
	root.add_child(sh)
	sh.size = Vector2(412, 915)
	for i in 3:
		await process_frame
	var trs: Array = Play.trackers(ch).filter(func(x): return int(x.max) > 0)
	ok("the sample has something a rest brings back", trs.size() > 0)
	if trs.is_empty():
		quit(1)
		return
	var key: String = trs[0].key
	var used := func() -> int:
		for x in Play.trackers(ch):
			if x.key == key:
				return int(x.used)
		return -1
	Play.set_used(ch, key, 1)
	var desk = load("res://core/agent_desk.gd").new()  # not for_character: nothing kept on disk
	desk.ch = ch

	# Before the fight: the menu opens (it stays open as the fight begins), and the agent asks for a
	# long rest the player hasn't answered yet.
	sh._rest_menu()
	await process_frame
	ok("out of a fight: Rest opens \"Take a rest\"", _seen(root, "Take a rest"))
	var before: Array = get_nodes_in_group("cc_popup")
	var asked: Dictionary = desk.propose([{"op": "rest", "kind": "long"}])
	ok("out of a fight: the agent's long rest is asked", asked.get("ok", false), asked)

	net.fight = {"on": true, "id": "f1", "round": 1, "order": []}
	# Antigravity's review (2026-12-13): a Yes once the fight began, and the menu's Short rest.
	var st: String = desk.answer(str(asked.get("id", "")), true)
	ok("in a fight: Yes to the agent's rest asked before it does nothing", st == "in_fight" and used.call() == 1, [st, used.call()])
	ok("and the agent's told why", str(Tools.outcome(desk, str(asked.get("id", ""))).get("content", [{}])[0].get("text", "")).contains("Not during a fight"))
	sh._short_rest_menu()
	await process_frame
	ok("in a fight: the menu's Short rest doesn't open the Hit Dice", root.find_child("ShortRest", true, false) == null)
	var dummy := Control.new()
	root.add_child(dummy)
	sh._do_rest(true, dummy)  # its Long rest, tapped now
	await process_frame
	ok("in a fight: the Long rest of a menu opened before does nothing", used.call() == 1, used.call())
	ok("and says why", _seen(root, "Not during a fight"))
	sh._finish_short_rest({"n": 0, "die": 0, "rolls": [], "hp": 0})  # the short rest's Rest
	await process_frame
	ok("in a fight: the short rest's Rest does nothing", used.call() == 1, used.call())
	for n in before:
		if is_instance_valid(n):
			n.free()
	sh._rest_menu()
	await process_frame
	ok("in a fight: Rest doesn't open the menu", not _seen(root, "Take a rest"))
	ok("in a fight: Rest says why", _seen(root, "Not during a fight"))
	var r: Dictionary = Tools.run(desk, "propose_change", {"ops": [{"op": "rest", "kind": "long"}]})
	var said := str(r.get("content", [{}])[0].get("text", "")) if r.has("content") else str(r)
	ok("in a fight: the agent's long rest isn't asked, and it's told why", r.get("isError", false) and said.contains("Not during a fight") and desk.pending().is_empty(), said)
	r = Tools.run(desk, "propose_change", {"ops": [{"op": "use", "what": str(trs[0].get("name", key)), "amount": 1}]})
	ok("in a fight: the agent's other changes are still asked", not r.get("isError", false), r)

	# The fight over: both rest again.
	net.fight = {}
	sh._rest_menu()
	await process_frame
	ok("the fight over: Rest opens the menu", _seen(root, "Take a rest"))
	var holder: Control = get_nodes_in_group("cc_popup")[-1]
	sh._do_rest(true, holder)
	ok("the fight over: a long rest brings it back", used.call() == 0, used.call())
	Play.set_used(ch, key, 1)
	r = Tools.run(desk, "propose_change", {"ops": [{"op": "rest", "kind": "long"}]})
	ok("the fight over: the agent's long rest is asked", r.has("wait"), r)

	# The gauntlet (2026-12-15): another room's fight says whose; no long rest at 0 HP.
	for n in get_nodes_in_group("cc_popup"):
		n.free()
	net.fight = {"on": true, "id": "f2", "round": 1, "order": [], "list": [{"id": "c1", "name": "Cobb", "art": "bandit"}]}
	sh._rest_menu()
	await process_frame
	ok("another room's fight: Rest says whose", _seen(root, "Not while the Cobb fight goes on"))
	net.fight = {}
	for n in get_nodes_in_group("cc_popup"):
		n.free()
	ch.state["damage"] = 999
	Play.set_used(ch, key, 1)
	sh._rest_menu()
	await process_frame
	ok("at 0 HP: the menu says there's no long rest", _seen(root, "At 0 hit points there's no long rest"))
	sh._do_rest(true, get_nodes_in_group("cc_popup")[-1])
	await process_frame
	ok("at 0 HP: its Long rest brings nothing back", used.call() == 1, used.call())
	r = Tools.run(desk, "propose_change", {"ops": [{"op": "rest", "kind": "long"}]})
	said = str(r.get("content", [{}])[0].get("text", "")) if r.has("content") else str(r)
	ok("at 0 HP: the agent's long rest is refused", r.get("isError", false) and said.contains("0 hit points"), said)
	ch.state["damage"] = 0
	# No hit points set up yet (max 0, e.g. no class): that isn't "at 0", so a long rest isn't refused.
	var bare := {"name": "Kai", "identity": {"name": "Kai"}}
	sh.ch = bare
	ok("no HP set up (max 0): not 'at 0' for the rest card", load("res://core/play.gd").rest_blocked(bare, true) == "")
	sh.ch = ch
	desk.ch = bare
	r = Tools.run(desk, "propose_change", {"ops": [{"op": "rest", "kind": "long"}]})
	ok("no HP set up (max 0): the agent's long rest isn't refused for 0 HP", not str(r).contains("0 hit points"), r)
	desk.ch = ch
	sh.free()
	net.free()
	quit(1 if fails else 0)
