# Keeps the agent links in step (docs/agent-links.md): the same checks for every link.
#   godot --headless --path app -s res://tests/links_check.gd
# - The shared brief (Tools.system_prompt) for "tools" (Claude Code, another ACP agent, API key)
#   and "relay" (through Plasma LLM): each says the agent's name, how changes work (Notes too),
#   where files go, and the edition.
# - AgentMemory.wrap: the brief and the sheet go once, and again only when they changed.
# - The API-key link end to end against a stand-in API on 127.0.0.1 (no key, no cost), for
#   Anthropic and OpenAI-compatible: a tool call (propose_change writing a note), the Yes/No
#   card, the answer, the conversation saved and resumed by a fresh link (as after a restart).
# - The relay link's change block becomes the same card (core/plasma_link.gd).
# - chat_search over the character's chat log, for every link with the app's tools.
# - The journal and fresh start (core/agent_journal.gd) with the API link: the entry is kept and
#   not shown, the fresh chat gets the hand-back, a waiting change is closed, and it starts by
#   itself at 80%. Every link's fresh() forgets its chat.
# The ACP link against a real Claude: tests/acp_live.gd; the relay against a Plasma LLM test
# window: tests/relay_check.gd. Puts the agent settings back and removes its test character's files.
extends SceneTree

const Tools := preload("res://core/agent_tools.gd")
const Memory := preload("res://core/agent_memory.gd")
const Prefs := preload("res://core/agent_prefs.gd")
const AgentDesk := preload("res://core/agent_desk.gd")
const Api := preload("res://core/api_link.gd")
const Relay := preload("res://core/plasma_link.gd")
const Acp := preload("res://core/acp_link.gd")
const Journal := preload("res://core/agent_journal.gd")

var fails := 0
var _srv := TCPServer.new()
var _port := 0
var _script: Array = []   # the stand-in API's answers, in order
var _bodies: Array = []   # what the link sent

func eq(what: String, got, want) -> void:
	if str(got) == str(want):
		print("ok   ", what)
	else:
		fails += 1
		print("FAIL ", what, ": got ", got, ", want ", want)

func _initialize() -> void:
	_run.call_deferred()

func _character(id: String) -> Dictionary:
	var ch: Dictionary = JSON.parse_string(JSON.stringify(load("res://tests/test_char.gd").load_char("res://samples/sample.dndv.json")))
	ch["id"] = id
	return ch

func _cleanup(ch: Dictionary) -> void:
	var dir := ProjectSettings.globalize_path(Tools.files_dir(ch))
	var da := DirAccess.open(dir)
	if da:
		da.include_hidden = true  # the app's dot files (core/agent_memory.gd)
		for f in da.get_files():  # journal.md and .chatlog.jsonl too
			DirAccess.remove_absolute(dir.path_join(f))
	DirAccess.remove_absolute(dir)

func _run() -> void:
	var keep := FileAccess.get_file_as_string(Prefs.PATH) if FileAccess.file_exists(Prefs.PATH) else ""
	# The key file as it is (each provider has its own key in it): put back byte for byte.
	var keep_key := FileAccess.get_file_as_bytes(Prefs.KEY_PATH) if FileAccess.file_exists(Prefs.KEY_PATH) else PackedByteArray()
	var ch := _character("links-check")

	# ---- the shared brief ----
	var me := Memory.name_of(ch)
	eq("name: picked from the pool and kept", "%s %s" % [Prefs.wizards().has(me), Memory.name_of(ch) == me], "true true")
	for how in ["tools", "relay"]:
		var b := Tools.system_prompt(ch, how, "/home/x/Documents/Character Companion/tamsin-vale")
		eq("brief (%s): the name, the character, the edition" % how, b.contains(me) and b.contains(str(ch.identity.name).split(" ")[0]) and b.contains("2014 rules"), true)
		eq("brief (%s): changes with Yes/No, Notes included" % how, b.contains("Yes and No") and b.contains("Notes"), true)
		eq("brief (%s): files" % how, b.contains("files") or b.contains("Files"), true)
	# A player's wizard keeps the DM's secrets (the user, 2026-12-08); the DM's says them freely.
	for how in ["tools", "relay", "relay_tools"]:
		eq("brief (%s): the DM's secrets kept" % how, Tools.system_prompt(ch, how, "/F").contains("The DM's secrets") and Tools.system_prompt(ch, how, "/F").contains("hit points"), true)
	var dmch := {"id": "links-dm", "kind": "dm", "identity": {"name": "Dungeon Master"}}
	eq("brief (DM): no secrets rule", Tools.system_prompt(dmch).contains("The DM's secrets"), false)
	eq("brief (DM): the token's stat block from the app first", Tools.system_prompt(dmch).contains("The map's monsters: a token's stat block is the app's"), true)
	var bug := {"code": 200, "url": "https://api.open5e.com/v2/creatures/?name__icontains=bugbear&limit=6", "body": JSON.stringify({"results": [{"key": "srd_bugbear", "name": "Bugbear", "hit_points": 27, "armor_class": 16}]})}
	var none := {"code": 200, "url": "https://api.open5e.com/v2/spells/?name__icontains=bugbear&limit=6", "body": JSON.stringify({"results": []})}
	var pd = AgentDesk.new()
	pd.ch = ch
	var dd = AgentDesk.new()
	dd.ch = dmch
	var job := {"tool": "rules_lookup", "query": "bugbear"}
	eq("rules_lookup (player): a monster comes with the app's note", str(Tools.web_result(pd, job, [bug, none]).content[0].text).begins_with("[From the app: this chat is a player's"), true)
	eq("rules_lookup (DM): no note", str(Tools.web_result(dd, job, [bug, none]).content[0].text).contains("[From the app"), false)
	eq("rules_lookup (player): no monster, no note", str(Tools.web_result(pd, {"tool": "rules_lookup", "query": "fireball"}, [none]).content[0].text).contains("[From the app"), false)
	eq("brief (relay): the change block and the folder", Tools.system_prompt(ch, "relay", "/F").contains("```change") and Tools.system_prompt(ch, "relay", "/F").contains("/F"), true)
	eq("context size typed: 32k, 32, 32000, 1M, blank", [Prefs.context_tokens("32k", 1), Prefs.context_tokens("32", 1), Prefs.context_tokens("32000", 1), Prefs.context_tokens("1M", 1), Prefs.context_tokens("", 7)], [32000, 32000, 32000, 1000000, 7])
	Memory.rename(ch, "Testwise")
	eq("name: changed", Tools.system_prompt(ch).contains("Testwise"), true)

	# ---- wrap: brief and sheet once, again when changed ----
	var mem := {}
	var w1 := Memory.wrap(ch, mem, "Q1", "BRIEF", true)
	eq("wrap: first question has both", w1.contains("BRIEF") and w1.contains("[The character's sheet]") and w1.ends_with("Q1"), true)
	eq("wrap: nothing new, just the question", Memory.wrap(ch, mem, "Q2", "BRIEF", true), "Q2")
	ch.identity.name = "Tamsin the Bold"
	eq("wrap: the sheet again when it changed", Memory.wrap(ch, mem, "Q3", "BRIEF", true).contains("it changed"), true)
	eq("wrap: the brief again when it changed", Memory.wrap(ch, mem, "Q4", "BRIEF 2", true).contains("updated]"), true)
	eq("wrap: the player's question labelled so", Memory.wrap(ch, {}, "Q5", "BRIEF", false).contains("[The player asks]\nQ5"), true)
	eq("wrap: the app's own message labelled so", Memory.wrap(ch, {}, preload("res://core/agent_journal.gd").AFTER_RELAY, "BRIEF", false).contains("[The app asks]\n[Sent automatically"), true)

	# ---- the API-key link, both providers ----
	_port = 18000 + randi() % 2000
	_srv.listen(_port, "127.0.0.1")
	for provider in ["anthropic", "openai", "gemini"]:
		Prefs.set_values({"kind": "api", "provider": provider, "base_url": "http://127.0.0.1:%d" % _port, "model": "test-model"})
		Prefs.set_api_key("test-key")
		Memory.forget_history(ch)
		await _api_round(ch, provider)
	await _journal_round(ch)
	_srv.stop()

	# ---- chat_search ----
	var sd = AgentDesk.new()
	sd.ch = ch
	sd.say("me", "My sword is named Dawnbreaker")
	sd.agent_chunk("A fine name for a blade.")
	sd.end_turn()
	sd.say("me", "What about the shield?")
	var found := str(Tools.run(sd, "chat_search", {"text": "SWORD dawnbreaker"}).content[0].text)
	eq("chat_search: every word, any case, with where it is", found.contains("Dawnbreaker") and found.contains("message ") and found.contains(" of "), true)
	eq("chat_search: only the player's", str(Tools.run(sd, "chat_search", {"text": "blade", "who": "player"}).content[0].text).begins_with("Nothing"), true)
	eq("chat_search: the agent's", str(Tools.run(sd, "chat_search", {"text": "blade", "who": "agent"}).content[0].text).contains("A fine name"), true)
	eq("chat_search: in the tool list", Tools.list().any(func(x): return x.name == "chat_search"), true)
	Tools.run(sd, "journal_write", {"text": "The dagger is Quillon."})
	Tools.run(sd, "files", {"action": "append", "name": "journal.md", "text": "Promised: pact slots."})
	var je := Journal.entries(ch)
	eq("journal_write and files → dated entries the app can hand back", je.size() >= 2 and str(je[-2].text) == "The dagger is Quillon." and str(je[-1].text) == "Promised: pact slots.", true)
	eq("journal_write: in the brief", Tools.system_prompt(ch).contains("journal_write"), true)
	eq("chat_search: in the brief", Tools.system_prompt(ch).contains("chat_search"), true)
	var ag: Dictionary = sd.messages.filter(func(m): return str(m.who) == "agent")[-1]
	sd.set_open(ag, true)
	var back = AgentDesk.new()
	back.ch = ch
	back.restore()
	eq("an answer the player opened stays open after a restart", back.messages.filter(func(m): return str(m.who) == "agent" and m.get("shown", false) and not m.get("open", false)).size(), 1)
	var whos: Array = back.messages.map(func(m): return str(m.who))
	eq("restored after a restart: an app line, then the chat's end", whos[0] == "app" and whos.slice(-3) == ["me", "agent", "me"] and whos.has("past"), true)
	eq("restored: the last messages, in order", str(back.messages[-1].text) + " / " + str(back.last_asked), "What about the shield? / What about the shield?")

	# ---- every link's fresh() forgets its chat ----
	Memory.set_chat(ch, "relay", {"session": "s1", "host": "h"})
	var rf = Relay.new()
	rf.desk = sd
	rf.fresh()
	eq("fresh (relay): the chat forgotten", Memory.chat(ch, "relay").is_empty(), true)
	rf.free()
	Memory.set_chat(ch, "claude", {"session": "s2"})
	var af = Acp.new()
	af.desk = sd
	af.kind = "claude"
	af.fresh()
	eq("fresh (ACP): the chat forgotten", Memory.chat(ch, "claude").is_empty(), true)
	af.free()

	# ---- another ACP agent: Codex (codex-acp) ----
	eq("agent's name: codex-acp", Acp.agent_name("codex-acp"), "Codex")
	eq("agent's name: a path", Acp.agent_name("/home/x/.local/bin/codex-acp --foo"), "Codex")
	eq("agent's name: npx with a scope and version", Acp.agent_name("npx -y @agentclientprotocol/codex-acp@2.13.0"), "Codex")
	eq("agent's name: gemini", Acp.agent_name("gemini --experimental-acp"), "Gemini")
	eq("agent's name: nothing", Acp.agent_name(""), "The agent")
	eq("is Codex: the command", Acp.is_codex(["/home/x/.local/bin/codex-acp", []]), true)
	eq("is Codex: Windows", Acp.is_codex(["C:\\npm\\codex-acp.cmd", []]), true)
	eq("is Codex: npx", Acp.is_codex(["/usr/bin/npx", ["-y", "@agentclientprotocol/codex-acp"]]), true)
	eq("is Codex: not Gemini", Acp.is_codex(["/usr/bin/gemini", ["--experimental-acp"]]), false)
	var cenv: Dictionary = Acp.codex_env()
	var ccfg = JSON.parse_string(cenv.CODEX_CONFIG)
	eq("Codex: its own folder in the app's data", str(cenv.CODEX_HOME).ends_with("agent/codex") and not str(cenv.CODEX_HOME).contains(".codex"), true)
	eq("Codex: read-only", cenv.INITIAL_AGENT_MODE, "read-only")
	eq("Codex: no shell, no web, low effort", [ccfg.features.shell_tool, ccfg.features.unified_exec, ccfg.web_search, ccfg.model_reasoning_effort], [false, false, "disabled", "low"])
	# Codex's sign-in ways (from codex-acp 2.13's initialize): the browser one, not the key.
	var ways := [{"id": "api-key", "name": "API Key", "_meta": {"api-key": {"provider": "openai"}}},
		{"id": "chat-gpt", "name": "ChatGPT", "description": "Use ChatGPT to authenticate"},
		{"id": "chat-gpt-device-code", "name": "ChatGPT (device code)"}]
	eq("sign-in: the browser way", str(Acp.browser_sign_in(ways).get("id", "")), "chat-gpt")
	eq("sign-in: none with only a key", Acp.browser_sign_in([ways[0]]).is_empty(), true)
	eq("sign-in: Gemini CLI's Google log-in, not its key", str(Acp.browser_sign_in([{"id": "gemini-api-key", "name": "Use Gemini API key"}, {"id": "oauth-personal", "name": "Log in with Google"}]).get("id", "")), "oauth-personal")
	# Whose tool: Codex asks with the call's id; what it is came before (codex-acp 2.13, seen).
	eq("ours: Codex's call of the app's sheet", Acp.is_ours({"toolCallId": "exec-1", "kind": "execute", "title": "character: sheet", "rawInput": {"server": "character", "tool": "sheet", "arguments": {}}}), true)
	eq("ours: Claude's mcp__character__ tool", Acp.is_ours({"title": "mcp__character__propose_change", "rawInput": {}}), true)
	eq("not ours: a file edit with 'character' in it", Acp.is_ours({"kind": "edit", "title": "Edit character_notes.md", "rawInput": {"path": "/x/character_notes.md"}}), false)
	eq("not ours: a command naming the app's server", Acp.is_ours({"kind": "execute", "title": "cat character.json", "rawInput": {"command": ["cat", "character.json"]}}), false)
	eq("not ours: another MCP server", Acp.is_ours({"title": "drive: search", "rawInput": {"server": "drive", "tool": "search"}}), false)
	var al = Acp.new()
	al._on_update({"sessionUpdate": "tool_call", "toolCallId": "exec-9", "title": "character: sheet", "rawInput": {"server": "character", "tool": "sheet"}})
	var ans: Dictionary = al._on_request("session/request_permission", {"toolCall": {"toolCallId": "exec-9", "kind": "execute", "status": "pending"},
		"options": [{"optionId": "allow_once", "kind": "allow_once"}, {"optionId": "cancel", "kind": "reject_once"}]})
	eq("Codex's ask by id: allowed", str(ans.outcome.get("optionId", "")), "allow_once")
	ans = al._on_request("session/request_permission", {"toolCall": {"toolCallId": "exec-unknown", "kind": "execute"},
		"options": [{"optionId": "allow_once", "kind": "allow_once"}, {"optionId": "cancel", "kind": "reject_once"}]})
	# A sign-in nobody finishes: given up after ten minutes, so asking again can try once more.
	var sd2 = AgentDesk.new()
	sd2.ch = ch
	al.desk = sd2
	al.state = "starting"
	al._io = FileAccess.open("res://project.godot", FileAccess.READ)  # something to poll
	al.sign_in_limit = 0
	al._sign_in_ms = 1
	al._queue = ["How much HP?"]
	al._process(0.0)
	eq("sign-in given up: failed, the question dropped, a note", [al.state, al._queue.size(), str(sd2.messages[-1].text).contains("10 minutes")], ["failed", 0, true])
	eq("an ask for a call never announced: refused", str(ans.outcome.get("optionId", "")), "cancel")
	al.free()
	eq("sign-in: a terminal way is skipped", Acp.browser_sign_in([{"methodId": "login", "type": "terminal", "name": "Log in"}]).is_empty(), true)

	# ---- the relay's change block ----
	var rd = AgentDesk.new()
	rd.ch = ch
	var rl = Relay.new()
	rl.desk = rd
	rl.state = "busy"
	rl._chunk("Done.\n```change\n{\"note\": \"t\", \"ops\": [{\"op\": \"note\", \"page\": \"Other\", \"text\": \"relay\", \"append\": true}]}\n```")
	rl._finish_turn()
	eq("relay: a change block is the same card", rd.pending().size(), 1)
	rl.free()

	# Put things back.
	if keep != "":
		var f := FileAccess.open(Prefs.PATH, FileAccess.WRITE)
		f.store_string(keep)
		f.close()
	else:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(Prefs.PATH))
	if keep_key.size():
		var kf := FileAccess.open(Prefs.KEY_PATH, FileAccess.WRITE)
		kf.store_buffer(keep_key)
		kf.close()
	elif FileAccess.file_exists(Prefs.KEY_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(Prefs.KEY_PATH))
	_cleanup(ch)
	print("all passed" if fails == 0 else "%d failed" % fails)
	quit(1 if fails else 0)

# One conversation: a question → the API asks for propose_change (a note) → the card gets Yes →
# the API answers in words. Then a fresh link (as after a restart) sends the whole conversation.
func _api_round(ch: Dictionary, provider: String) -> void:
	var op := {"note": "test", "ops": [{"op": "note", "page": "My notes", "text": "from " + provider, "append": true}]}
	if provider == "anthropic":
		_script = [{"content": [{"type": "text", "text": "Adding it."}, {"type": "tool_use", "id": "tu1", "name": "propose_change", "input": op}], "stop_reason": "tool_use", "usage": {"input_tokens": 10, "output_tokens": 5}},
			{"content": [{"type": "text", "text": "Saved in your notes."}], "stop_reason": "end_turn", "usage": {"input_tokens": 10, "output_tokens": 5}},
			{"content": [{"type": "text", "text": "I remember."}], "stop_reason": "end_turn"}]
	else:
		_script = [{"choices": [{"message": {"role": "assistant", "content": "Adding it.", "tool_calls": [{"id": "c1", "type": "function", "function": {"name": "propose_change", "arguments": JSON.stringify(op)}}]}}]},
			{"choices": [{"message": {"role": "assistant", "content": "Saved in your notes."}}]},
			{"choices": [{"message": {"role": "assistant", "content": "I remember."}}]}]
	_script.append(_script[-1].duplicate(true))  # the question after that
	_bodies.clear()
	var d = AgentDesk.new()
	d.ch = ch
	var link = Api.new()
	link.desk = d
	root.add_child(link)
	link.prompt("put a note in")
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 15000 and (d.busy or link.state == "busy"):
		_serve()
		if d.pending().size():
			d.answer(d.pending()[0], true)
		await process_frame
	var said := []
	for m in d.messages:
		if m.who == "agent":
			said.append(str(m.text))
	eq("api (%s): words before and after the tool" % provider, " | ".join(said), "Adding it. | Saved in your notes.")
	eq("api (%s): Yes wrote the note" % provider, AgentDesk.note_text(d.ch, "mine").contains("from " + provider), true)
	var auth := str(_bodies[0].head)
	eq("api (%s): the key sent the provider's way" % provider, auth.contains("x-api-key: test-key") if provider == "anthropic" else auth.contains("Bearer test-key"), true)
	eq("api (%s): the name in the instructions" % provider, str(_bodies[0].body).contains("Testwise"), true)
	var q1 := str(JSON.parse_string(_bodies[0].body).messages[-1].content)
	eq("api (%s): the sheet goes with the first question" % provider, q1.begins_with("[The character's sheet now, from the app]\n") and q1.contains("Tamsin") and q1.ends_with("[The player asks]\nput a note in"), true)
	eq("api (%s): Gemini thinks at its lowest level" % provider, JSON.parse_string(_bodies[0].body).get("reasoning_effort", ""), "low" if provider == "gemini" else "")
	link.queue_free()
	# After a restart: a fresh link has the conversation.
	var link2 = Api.new()
	link2.desk = d
	root.add_child(link2)
	link2.prompt("what did I ask?")
	t0 = Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 15000 and (d.busy or link2.state == "busy"):
		_serve()
		await process_frame
	eq("api (%s): resumed with the earlier conversation" % provider, str(_bodies[-1].body).contains("put a note in"), true)
	eq("api (%s): after a restart, the sheet again" % provider, str(_bodies[-1].body).count("[The character's sheet now, from the app]\\n"), 2)
	link2.prompt("and now?")
	t0 = Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 15000 and (d.busy or link2.state == "busy"):
		_serve()
		await process_frame
	var b3 := str(_bodies[-1].body)
	eq("api (%s): the same sheet isn't sent twice" % provider, b3.contains("and now?") and b3.count("[The character's sheet now, from the app]\\n") == 2, true)
	link2.queue_free()

# The journal with the API link (openai shape): an answer, then the journal button.
func _journal_round(ch: Dictionary) -> void:
	Prefs.set_values({"kind": "api", "provider": "openai", "base_url": "http://127.0.0.1:%d" % _port, "model": "test-model"})
	Memory.forget_history(ch)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Journal.path(ch)))
	var say := func(t: String): return {"choices": [{"message": {"role": "assistant", "content": t}}]}
	var op := {"note": "t", "ops": [{"op": "note", "page": "My notes", "text": "waiting", "append": true}]}
	_script = [{"choices": [{"message": {"role": "assistant", "content": "Shall I?", "tool_calls": [{"id": "c9", "type": "function", "function": {"name": "propose_change", "arguments": JSON.stringify(op)}}]}}]},
		say.call("Asked."),
		say.call("We talked about a note.\nNext: nothing pending"),
		say.call("Ready for anything else.")]
	_bodies.clear()
	var d = AgentDesk.new()
	d.ch = ch
	var link = Api.new()
	link.name = "AgentApi_" + str(ch.id).validate_node_name()
	link.desk = d
	root.add_child(link)
	Journal.hook(d, self)
	d.say("me", "remember my note")
	link.prompt("remember my note")
	await _until(d, link, func(): return d.pending().size() > 0)  # leave the card waiting
	link.cancel()   # the answer ends with the card still waiting
	_script.pop_front()  # "Asked." was never fetched
	await process_frame
	Journal.begin(d, self)
	await _until(d, link, func(): return d.journal == "" and not d.busy and _bodies.size() >= 3)
	var es := Journal.entries(ch)
	eq("journal: the entry kept", es.size() == 1 and str(es[0].text).contains("Next: nothing pending"), true)
	var shown := " | ".join(d.messages.filter(func(m): return m.who == "agent").map(func(m): return str(m.text)))
	eq("journal: the entry isn't a chat message", shown.contains("We talked"), false)
	eq("journal: the fresh chat answered", shown.ends_with("Ready for anything else."), true)
	var last := str(_bodies[-1].body)
	eq("journal: the hand-back is the fresh chat's first message", last.contains("Sent automatically") and last.contains("We talked about a note") and last.contains("remember my note") and not last.contains("Shall I?"), true)
	eq("journal: the waiting change closed and named", d.proposals.values()[0].status == "closed" and last.contains("closed unanswered"), true)
	eq("journal: app lines, folded", d.messages.filter(func(m): return m.who == "app" and m.has("detail")).size(), 2)
	# By itself at 80%: an answer that leaves the context that full.
	var long: Dictionary = say.call("Long answer.")
	long["usage"] = {"prompt_tokens": 110000, "completion_tokens": 10}  # of 128k: over 80%
	_script = [long, say.call("Entry two.\nNext: nothing pending"), say.call("Ready.")]
	link.prompt("a long question")
	await _until(d, link, func(): return Journal.entries(ch).size() == 2 and d.journal == "" and not d.busy)
	eq("journal: starts by itself at 80%", Journal.entries(ch).size(), 2)
	# Reread: the agent gets its entries again in the same chat, and answers.
	_script = [say.call("Reread; ready.")]
	var before: int = _bodies.size()
	Journal.reread(d, self)
	await _until(d, link, func(): return _bodies.size() > before and not d.busy)
	var rb := str(_bodies[-1].body)
	eq("journal: reread sends the entries in the same chat", rb.contains("reread your journal") and rb.contains("Entry two") and rb.contains("\"Ready.\""), true)
	link.queue_free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Journal.path(ch)))

func _until(d, link, done: Callable, each := Callable()) -> void:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 15000 and not done.call():
		_serve()
		if each.is_valid():
			each.call()
		await process_frame

# The stand-in API: one request per connection, answered from _script.
var _peers: Array = []

func _serve() -> void:
	while _srv.is_connection_available():
		_peers.append({"c": _srv.take_connection(), "buf": PackedByteArray()})
	for p in _peers.duplicate():
		var c: StreamPeerTCP = p.c
		c.poll()
		var n := c.get_available_bytes()
		if n > 0:
			p.buf.append_array(c.get_data(n)[1])
		var txt: String = p.buf.get_string_from_utf8()
		var he := txt.find("\r\n\r\n")
		if he < 0:
			continue
		var m := RegEx.create_from_string("(?i)content-length: *(\\d+)").search(txt.substr(0, he))
		var want := int(m.get_string(1)) if m else 0
		if p.buf.size() - (txt.substr(0, he + 4).to_utf8_buffer().size()) < want:
			continue
		_bodies.append({"head": txt.substr(0, he), "body": txt.substr(he + 4)})
		var ans: String = JSON.stringify(_script.pop_front() if _script.size() else {"error": {"message": "no more"}})
		c.put_data(("HTTP/1.1 200 OK\r\nContent-Type: application/json\r\nContent-Length: %d\r\nConnection: close\r\n\r\n" % ans.to_utf8_buffer().size()).to_utf8_buffer() + ans.to_utf8_buffer())
		c.disconnect_from_host()
		_peers.erase(p)
