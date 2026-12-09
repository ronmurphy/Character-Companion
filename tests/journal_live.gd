# Live check of the journal and fresh start with Claude Code (ACP): one question, then the
# journal button, as the player would. Prints the entry, the hand-back's answer and whether the
# session changed. Uses the real Claude account (three short turns).
# Run: godot --headless --path app -s res://tests/journal_live.gd
extends SceneTree
const AgentDesk := preload("res://core/agent_desk.gd")
const AgentLink := preload("res://core/agent_link.gd")
const Prefs := preload("res://core/agent_prefs.gd")
const Memory := preload("res://core/agent_memory.gd")
const Journal := preload("res://core/agent_journal.gd")
const Tools := preload("res://core/agent_tools.gd")

func _initialize() -> void:
	_run.call_deferred()

func _wait(desk, link, done: Callable, secs := 150) -> void:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < secs * 1000 and not done.call() and link.state != "failed":
		await create_timer(0.5).timeout

func _run() -> void:
	var keep := FileAccess.get_file_as_string(Prefs.PATH) if FileAccess.file_exists(Prefs.PATH) else ""
	Prefs.set_values({"kind": "claude"})
	var ch: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://samples/sample.dndv.json"))
	ch["id"] = "journal-live"
	var desk = AgentDesk.for_character(ch)
	var link = AgentLink.for_desk(desk, self)
	var q := "Which tools do you have, besides the app's? One line. Also remember that Tamsin's dagger is named Quillon. Then tell me his AC in one line, and say you'll also check his pact slots next time I ask."
	desk.say("me", q)
	link.prompt(q)
	await _wait(desk, link, func(): return not desk.busy and desk.messages.size() > 1 and link.state == "ready")
	var s1 := str(Memory.chat(ch, "claude").get("session", ""))
	print("--- first answer: ", desk.messages[-1].text)
	Journal.begin(desk, self)
	await _wait(desk, link, func(): return desk.journal == "" and not desk.busy and link.state == "ready", 240)
	var s2 := str(Memory.chat(ch, "claude").get("session", ""))
	var es := Journal.entries(ch)
	print("--- entry:\n", es[-1].text if es.size() else "(none)")
	print("--- after the fresh start: ", desk.messages[-1].who, ": ", desk.messages[-1].text)
	print("--- app lines: ", desk.messages.filter(func(m): return m.who == "app").map(func(m): return m.text))
	var tools := Tools.run(desk, "files", {"action": "list"})
	print("--- journal before the fresh start had: ", tools.content[0].text)
	print("--- same session (cleared, not a new agent): ", s1 != "" and s1 == s2, " · failed: ", link.state == "failed", " ", link.error)
	link.stop()
	# Put things back.
	var f := FileAccess.open(Prefs.PATH, FileAccess.WRITE)
	f.store_string(keep)
	f.close()
	var dir := ProjectSettings.globalize_path(Tools.files_dir(ch))
	var da := DirAccess.open(dir)
	if da:
		da.include_hidden = true
		for x in da.get_files():
			DirAccess.remove_absolute(dir.path_join(x))
	DirAccess.remove_absolute(dir)
	quit()
