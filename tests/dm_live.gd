# Live check of the DM's wizard: Claude Code's ACP adapter, as the DM at a pretend table (a goblin
# and a player's token on the map, a fight on its goblin's turn, Sela's sheet), asked one question;
# prints the chat. Uses the real Claude account. Its own chat folder and ports:
#   CC_TABLE_PORTS=500 CC_AGENT_FILES=/tmp/x/agent_files godot --headless --path app -s res://tests/dm_live.gd -- "<question>"
extends SceneTree
const AgentDesk := preload("res://core/agent_desk.gd")
const Link := preload("res://core/acp_link.gd")

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	if OS.get_environment("CC_TABLE_PORTS") == "" or OS.get_environment("CC_AGENT_FILES") == "":
		printerr("set CC_TABLE_PORTS and CC_AGENT_FILES (see the top of this file)")
		quit(1)
		return
	var args := OS.get_cmdline_user_args()
	var q: String = args[0] if args.size() else "It's Goblin 2's turn. What would it do? And roll its Stealth for me."
	var dm := {"id": "dm-live", "kind": "dm", "identity": {"name": "Dungeon Master"},
		"maps": [{"map": "user://none.jpg", "at": "2026-12-11 20:00:00", "grid": {"across": 24, "down": 16, "feet": 5},
			"tokens": [{"name": "Goblin 2", "art": "goblin", "c": 12, "r": 8, "id": "g2", "hp": 7}, {"name": "Sela", "c": 11, "r": 9, "id": "p1", "owner": "dev1"}]}]}
	var net = load("res://core/table_net.gd").get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.role = "host"
	net.ch = dm
	net.table_name = "Morrow's table"
	net.shared_file = load("res://core/map_photo.gd").map_file(dm.maps[0])
	var sela: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://samples/sample.dndv.json"))
	sela.identity["name"] = "Sela"
	net.sheets = {"dev1": sela}
	net.fight = {"on": true, "id": "f1", "round": 1, "cur": "g2", "list": [{"id": "p1", "name": "Sela", "init": 17, "conds": []}, {"id": "g2", "name": "Goblin 2", "init": 12, "conds": []}]}
	var desk = AgentDesk.for_character(dm)
	var link = Link.for_desk(desk, self)
	var t0 := Time.get_ticks_msec()
	desk.say("me", q)
	link.prompt(q)
	while Time.get_ticks_msec() - t0 < 170000:
		await create_timer(0.5).timeout
		if link.state == "failed":
			break
		if link.state == "ready" and not desk.busy and desk.messages.size() > 1 and Time.get_ticks_msec() - t0 > 3000:
			break
	print("--- state: %s %s (%.1f s)" % [link.state, link.error, (Time.get_ticks_msec() - t0) / 1000.0])
	for m in desk.messages:
		print("[%s] %s" % [m.who, m.get("text", "")])
	print("--- stderr tail: ", "\n".join(link._stderr_tail.slice(-5)))
	link.stop()
	quit()
