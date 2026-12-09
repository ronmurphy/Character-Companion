# Protocol 34 against a test Plasma LLM (never the live one): the app offers its own tools,
# Plasma LLM reads them, a new chat lists them, and the mock agent's calls come back here.
#   ~/.config/plasmallm/tools/plasmallm-test-window.sh start WORK 18777
#   godot --headless --path app -s res://tests/relay_tools_check.gd -- 127.0.0.1:18777
# The mock agent calls a tool when a line of the prompt is "app characters TOOL {json}".
# Puts the agent settings back as they were afterwards.
extends SceneTree

const Prefs := preload("res://core/agent_prefs.gd")
const AgentDesk := preload("res://core/agent_desk.gd")
const AgentLink := preload("res://core/agent_link.gd")

var _fails := 0

func _initialize() -> void:
	_run.call_deferred()

func ok(what: String, good: bool, got = "") -> void:
	print(("PASS " if good else "FAIL ") + what + ("" if good else "  got: " + str(got).substr(0, 600)))
	if not good:
		_fails += 1

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var keep := FileAccess.get_file_as_string(Prefs.PATH) if FileAccess.file_exists(Prefs.PATH) else ""
	Prefs.set_values({"kind": "relay", "relay_host": args[0], "relay_tools": "", "own_thinking": false})
	var ch: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://samples/sample.dndv.json"))
	ch["id"] = "relay-tools-check"
	var desk = AgentDesk.for_character(ch)
	var link = AgentLink.for_desk(desk, self)
	await _ask(desk, link, "hello")
	ok("protocol 34 spoken", link._proto >= 34, link._proto)
	var asked: Array = desk.messages.filter(func(m): return m.who == "consent")
	ok("the app asks once before offering its tools", asked.size() == 1, desk.messages.map(func(m): return m.who))
	ok("nothing declared before the yes", link._servers().is_empty(), link._servers())
	# The player says yes; a fresh chat gets the tools (a chat's tools are fixed as it starts).
	asked[0]["answer"] = true
	desk.tools_answer.emit(true)
	await _wait(func(): return false, 1500)
	ok("declared after the yes", link._servers().size() == 1, link._servers())
	link._new_chat()
	await _wait(func(): return link._chat_tools, 15000)
	ok("the new chat lists the app's tools (_plasmallm/state)", link._chat_tools)
	await _ask(desk, link, 'Roll for me.\napp characters check {"what": "Perception"}')
	var ans := _last_agent(desk)
	ok("check reaches the app and comes back", ans.contains("Perception") and desk.messages.any(func(m): return m.who == "roll"), ans)
	await _ask(desk, link, 'app characters sheet {}')
	ok("sheet comes back", _last_agent(desk).contains("Tamsin") or _last_agent(desk).contains("HP"), _last_agent(desk))
	# A change waits for the player: answer Yes after a moment.
	var hp0: int = int(ch.get("state", {}).get("hp", {}).get("current", 0)) if ch.get("state", {}).get("hp") is Dictionary else -1
	link.prompt('app characters propose_change {"ops": [{"op": "damage", "amount": 1}], "note": "test"}')
	var pid := ""
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 15000 and pid == "":
		await process_frame
		for id in desk.proposals:
			if desk.proposals[id].status == "pending":
				pid = id
	ok("the change card shows in the app while the call waits", pid != "")
	await _wait(func(): return false, 1500)
	ok("the call is still held", link._calls.size() == 1, link._calls)
	if pid != "":
		desk.answer(pid, true)
	await _wait(func(): return not desk.busy, 15000)
	ok("Yes reaches the agent as applied", _last_agent(desk).contains("applied"), _last_agent(desk))
	print("hp before ", hp0, ", after ", ch.get("state", {}).get("hp"))
	await _ask(desk, link, 'app characters files {"action": "list"}')
	ok("a tool the app doesn't offer never reaches it", not _last_agent(desk).contains("Your files"), _last_agent(desk))
	# Another character's chat: refused with a reason.
	ok("which_character refuses another folder", link.which_character(link.base_dir() + "/sela", link.base_dir(), link.char_dir()) == "sela")
	# Clean up: the test character's folder in the app, then the settings.
	var dir := ProjectSettings.globalize_path(load("res://core/agent_tools.gd").files_dir(ch))
	var da := DirAccess.open(dir)
	if da:
		da.include_hidden = true
		for f in da.get_files():
			DirAccess.remove_absolute(dir.path_join(f))
	DirAccess.remove_absolute(dir)
	link.stop()
	if keep != "":
		var f := FileAccess.open(Prefs.PATH, FileAccess.WRITE)
		f.store_string(keep)
		f.close()
	else:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(Prefs.PATH))
	print("%d failed" % _fails)
	quit(1 if _fails else 0)

func _last_agent(desk) -> String:
	for i in range(desk.messages.size() - 1, -1, -1):
		if desk.messages[i].who == "agent":
			return str(desk.messages[i].text)
	return ""

func _wait(cond: Callable, ms: int) -> void:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < ms and not cond.call():
		await process_frame

func _ask(desk, link, q: String) -> void:
	var n: int = desk.messages.size()
	link.prompt(q)
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 30000:
		await process_frame
		if desk.messages.size() > n + 1 and not desk.busy and link.state in ["ready", "failed"]:
			break
