# Live check of the agent link: starts Claude Code's ACP adapter, asks one question, says Yes
# to a change it proposes (as the player would), prints the chat. Uses the real Claude account.
# Run: godot --headless --path app -s res://tests/acp_live.gd -- "<question>" [yes|no] [seconds]
# Another ACP agent: give it a settings file (CC_AGENT_CFG) with kind "acp" and its acp_command;
# seconds is how long to wait (an agent's first sign-in in the browser takes a while).
extends SceneTree
const AgentDesk := preload("res://core/agent_desk.gd")
const Link := preload("res://core/acp_link.gd")

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var q: String = args[0] if args.size() else "What's my AC, and how many pact slots do I have left?"
	var answer: String = args[1] if args.size() > 1 else "yes"
	var ch: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://samples/sample.dndv.json"))
	ch["id"] = "acp-live"
	var desk = AgentDesk.for_character(ch)
	desk.changed.connect(func():
		for id in desk.pending():
			if not desk.has_meta("seen_" + id):
				desk.set_meta("seen_" + id, true)
				print("[change asked] ", desk.proposals[id].note, " :: ", desk.proposals[id].lines, " → answering ", answer)
				(func():
					await create_timer(1.0).timeout
					desk.answer(id, answer == "yes")).call())
	var link = Link.for_desk(desk, self)
	var t0 := Time.get_ticks_msec()
	desk.say("me", q)
	link.prompt(q)
	var wait_ms := int(args[2]) * 1000 if args.size() > 2 else 170000
	while Time.get_ticks_msec() - t0 < wait_ms:
		await create_timer(0.5).timeout
		if link.state == "failed":
			break
		if link.state == "ready" and not desk.busy and desk.messages.size() > 1 and Time.get_ticks_msec() - t0 > 3000:
			break
	print("--- state: %s %s (%.1f s)" % [link.state, link.error, (Time.get_ticks_msec() - t0) / 1000.0])
	for m in desk.messages:
		if m.who == "change":
			var p: Dictionary = desk.proposals[m.proposal]
			print("[CHANGE %s] %s" % [p.status, ", ".join(p.lines)])
		else:
			print("[%s] %s" % [m.who, m.get("text", "")])
	print("--- stderr tail: ", "\n".join(link._stderr_tail.slice(-5)))
	link.stop()
	quit()
