# The agent link on a computer (Linux, Windows, macOS, Chromebook Linux): the app starts Claude
# Code's ACP adapter (claude-agent-acp, needs Node.js) and talks to it over its stdin/stdout
# (JSON-RPC, one message per line). The agent gets no built-in tools (no files, no commands,
# no web): only this app's tools, served on 127.0.0.1 with a random token (core/mcp_http.gd).
# Its changes go through the player's Yes (core/agent_desk.gd).
# Reading the pipes: polled once a frame with get_length(), no threads (the idea comes from
# github.com/dannroda/godot-agent, MIT, transport/agent_process.gd).
#
# Another ACP agent (kind "acp") is the player's own command. Codex (codex-acp, OpenAI's agent
# with a ChatGPT sign-in, free accounts too) gets its own folder in the app's data (CODEX_HOME:
# not the player's coding setup), read-only, low effort, and its shell, web, images and helpers
# switched off: without that it reads the computer's files without asking (seen 2026-12-08).
# An agent that wants a sign-in (session/new answers -32000) gets ACP's authenticate: Codex opens
# the browser and the chat carries on after.
extends Node

const Mcp := preload("res://core/mcp_http.gd")
const Memory := preload("res://core/agent_memory.gd")
const Tools := preload("res://core/agent_tools.gd")
const Prefs := preload("res://core/agent_prefs.gd")

const SERVER := "character"
const ADAPTER := "claude-agent-acp"
const NPM_PACKAGE := "@agentclientprotocol/claude-agent-acp"
const CODEX_PACKAGE := "@agentclientprotocol/codex-acp"
# Codex's own tools, all off (keys from openai/codex codex-rs/features/src/lib.rs); unknown keys
# are ignored, so an older Codex is fine.
const CODEX_OFF := ["shell_tool", "unified_exec", "code_mode", "code_mode_host", "sleep_tool", "multi_agent",
	"apps", "plugins", "image_generation", "view_image", "browser_use", "computer_use", "tool_suggest", "goals", "in_app_browser"]

var desk  # core/agent_desk.gd
var state := "off"  # off | starting | ready | busy | failed
var error := ""
var _mcp
var _pid := -1
var _io: FileAccess
var _err: FileAccess
var _rest := PackedByteArray()
var _next := 1
var _pending := {}  # request id → Callable(result: Dictionary, error)
var _session := ""
var _queue: Array = []  # prompts typed before the session was ready
var _stderr_tail: Array = []
var _last_use := 0
var _mem := {}  # this character's chat for this agent (core/agent_memory.gd): session, brief
var _auth_methods: Array = []  # from initialize: how the agent signs in
var _signing_in := false  # one sign-in per start
var _sign_in_ms := 0  # when the browser sign-in began (0: none waiting)
const SIGN_IN_MS := 10 * 60 * 1000  # a sign-in nobody finished: give up, so the next question can try again
var sign_in_limit := SIGN_IN_MS  # tests shorten it
var _takes_system := false  # the agent takes our instructions as its system prompt (ACP systemPrompt)
var _calls := {}  # toolCallId → the tool call as announced (Codex asks permission with the id only)
const IDLE_MS := 15 * 60 * 1000  # an idle agent is stopped; the next question starts a new one

static func supported() -> bool:
	return OS.has_feature("pc")

# One link per character, kept under the tree's root so it outlives sheet redraws.
static func for_desk(d, tree: SceneTree) -> Node:
	var name := "AgentLink_" + str(d.ch.get("id", "x")).validate_node_name()
	var n := tree.root.get_node_or_null(name)
	if n == null:
		n = load("res://core/acp_link.gd").new()
		n.name = name
		n.desk = d
		tree.root.add_child(n)
	return n

func _exit_tree() -> void:
	stop()

func stop() -> void:
	if _pid > 0 and OS.is_process_running(_pid):
		OS.kill(_pid)
	_pid = -1
	state = "off"

var kind := "claude"  # claude | acp (another agent, its command from the settings)

func _who() -> String:
	return "Claude" if kind == "claude" else agent_name(str(Prefs.value("acp_command", "")))

# The agent's name from its command: "codex-acp" → "Codex", "npx -y @scope/gemini-acp" → "Gemini".
static func agent_name(command: String) -> String:
	var parts := Prefs.split_command(command)
	if parts.is_empty():
		return "The agent"
	var exe := str(parts[0]).get_file().get_basename().to_lower()
	if exe in ["npx", "bunx", "pnpx", "pnpm", "yarn"]:
		for a in parts.slice(1):
			if not str(a).begins_with("-") and str(a) != "dlx":
				exe = str(a).get_file().get_basename().to_lower()
				break
	exe = exe.split("@")[0] if not exe.begins_with("@") else exe  # codex-acp@latest
	return exe.trim_suffix("-acp").capitalize()

# Is this command Codex's ACP adapter (codex-acp, or npx @agentclientprotocol/codex-acp)?
static func is_codex(cmd: Array) -> bool:
	if cmd.is_empty():
		return false
	for a in [cmd[0]] + Array(cmd[1] if cmd.size() > 1 else []):
		if str(a).get_file().to_lower().begins_with("codex-acp"):
			return true
	return false

# Codex's setting for this app, in its environment (its children inherit the app's).
static func codex_env() -> Dictionary:
	var home := ProjectSettings.globalize_path("user://agent/codex")
	var feats := {}
	for f in CODEX_OFF:
		feats[f] = false
	return {"CODEX_HOME": home, "INITIAL_AGENT_MODE": "read-only",
		"CODEX_CONFIG": JSON.stringify({"features": feats, "web_search": "disabled", "model_reasoning_effort": "low"})}

# The command to start: kind "acp" is the player's own command line; "claude" finds the
# adapter on PATH or in ~/.local/bin, else npx fetches it.
static func command_for(k: String) -> Array:
	if k == "acp":
		var parts := Prefs.split_command(str(Prefs.value("acp_command", "")))
		if parts.is_empty():
			return []
		var exe: String = parts[0]
		if not exe.contains("/") and not exe.contains("\\"):
			exe = _which(exe)
		return [exe, parts.slice(1)] if exe != "" else []
	return _command()

static func _which(name: String) -> String:
	var paths := OS.get_environment("PATH").split(":" if OS.get_name() != "Windows" else ";")
	paths.append(OS.get_environment("HOME").path_join(".local/bin"))
	for p in paths:
		for n in [name, name + ".cmd", name + ".exe"]:
			if p != "" and FileAccess.file_exists(p.path_join(n)):
				return p.path_join(n)
	return ""

static func _command() -> Array:
	var paths := OS.get_environment("PATH").split(":" if OS.get_name() != "Windows" else ";")
	paths.append(OS.get_environment("HOME").path_join(".local/bin"))
	for p in paths:
		for n in [ADAPTER, ADAPTER + ".cmd"]:
			if p != "" and FileAccess.file_exists(p.path_join(n)):
				return [p.path_join(n), []]
	for p in paths:
		if p != "" and FileAccess.file_exists(p.path_join("npx")):
			return [p.path_join("npx"), ["-y", NPM_PACKAGE]]
	return []

func start() -> void:
	if state in ["starting", "ready", "busy"]:
		return
	error = ""
	kind = "acp" if str(Prefs.value("kind", "claude")) == "acp" else "claude"
	var cmd := command_for(kind)
	if cmd.is_empty():
		if kind == "acp" and str(Prefs.value("acp_command", "")).to_lower().contains("codex-acp"):
			_fail("Codex's ACP adapter isn't on this computer. Install Node.js, then run: npm install -g " + CODEX_PACKAGE)
		elif kind == "acp":
			_fail("The agent's command wasn't found. Check it in the agent settings (the gear on the character list).")
		else:
			_fail("Claude Code's agent adapter wasn't found. Install Node.js, then run: npm install -g " + NPM_PACKAGE)
		return
	desk.ready_text = "%s · on this computer" % _who()
	_mcp = Mcp.new()
	_mcp.desk = desk
	add_child(_mcp)
	if not _mcp.start():
		_fail("The app couldn't open its local tool port.")
		return
	# The player's claude.ai connectors (Drive, Gmail…) are no business of a character's agent.
	OS.set_environment("ENABLE_CLAUDEAI_MCP_SERVERS", "false")
	if is_codex(cmd):
		var env := codex_env()
		DirAccess.make_dir_recursive_absolute(env.CODEX_HOME)
		for k in env:
			OS.set_environment(k, env[k])
	_signing_in = false
	_sign_in_ms = 0
	var info: Dictionary = OS.execute_with_pipe(cmd[0], PackedStringArray(cmd[1]), true)
	if info.is_empty():
		_fail("Couldn't start " + str(cmd[0]))
		return
	_pid = info.pid
	_io = info.stdio
	_err = info.stderr
	state = "starting"
	desk.set_status("Starting %s…" % _who())
	_request("initialize", {"protocolVersion": 1, "clientCapabilities": {"fs": {"readTextFile": false, "writeTextFile": false}, "terminal": false},
		"clientInfo": {"name": "character-companion", "version": "0.1"}}, _on_initialized)

func _on_initialized(_r: Dictionary, err) -> void:
	if err != null:
		_fail("%s didn't start: %s" % [_who(), str(err.get("message", err))])
		return
	_auth_methods = _r.get("authMethods", []) if _r.get("authMethods") is Array else []
	var caps = _r.get("agentCapabilities", {})
	var sc = caps.get("sessionCapabilities", {}) if caps is Dictionary else {}
	_takes_system = kind != "claude" and sc is Dictionary and sc.get("systemPrompt") != null
	# This character's chat with this agent, resumed if it has one (session/resume), so it
	# remembers earlier questions after the app restarts.
	_mem = Memory.chat(desk.ch, kind)
	var can_resume: bool = _r.get("agentCapabilities", {}).get("sessionCapabilities", {}).get("resume") != null if _r.get("agentCapabilities") is Dictionary and _r.agentCapabilities.get("sessionCapabilities") is Dictionary else false
	if can_resume and str(_mem.get("session", "")) != "":
		var p := _session_params()
		p["sessionId"] = str(_mem.session)
		_request("session/resume", p, func(r: Dictionary, e):
			if e == null:
				_on_session({"sessionId": str(_mem.session)}, null, true)
			else:
				_mem = {}
				_request("session/new", _session_params(), _on_session))
	else:
		_mem = {}
		_request("session/new", _session_params(), _on_session)

func _session_params() -> Dictionary:
	var cwd := ProjectSettings.globalize_path("user://agent")
	DirAccess.make_dir_recursive_absolute(cwd)
	var p := {"cwd": cwd,
		"mcpServers": [{"type": "http", "name": SERVER, "url": _mcp.url(), "headers": [{"name": "Authorization", "value": "Bearer " + _mcp.token}]}],
		"_meta": {"disableBuiltInTools": true, "systemPrompt": _system_prompt(),
			# The app keeps its own journal and fresh start (core/agent_journal.gd): Claude's own
			# compaction when idle would clash with it.
			"claudeCode": {"options": {"settingSources": [], "allowedTools": ["mcp__" + SERVER], "strictMcpConfig": true, "settings": {"idleCompaction": false}}}}}
	# ACP's systemPrompt (Codex has it): the instructions stay for the whole chat, as Claude's do.
	if _takes_system:
		p["systemPrompt"] = {"mode": "append", "content": [{"type": "text", "text": _system_prompt()}]}
	return p

func _on_session(r: Dictionary, err, resumed := false) -> void:
	if err != null:
		var m := str(err.get("message", err))
		if m.to_lower().contains("auth") and kind == "claude":
			m = "Claude Code isn't signed in on this computer. Run `claude` in a terminal once to sign in."
		elif kind == "acp" and (int(err.get("code", 0)) == -32000 or m.to_lower().contains("auth")) and not _signing_in:
			var way := browser_sign_in(_auth_methods)
			if not way.is_empty():
				_sign_in(way)
				return
			m = "%s isn't signed in on this computer. Sign in to it once in a terminal, then ask again." % _who()
		_fail(m)
		return
	_session = str(r.get("sessionId", ""))
	# Claude takes the instructions as its system prompt (new or resumed: it's sent both times);
	# other agents get them with a question (wrap, in prompt).
	if kind == "claude" or _takes_system:
		_mem["brief"] = str(_system_prompt().hash())
	elif not resumed:
		_mem.erase("brief")
	_mem["session"] = _session
	Memory.set_chat(desk.ch, kind, _mem)
	state = "ready"
	desk.set_status(desk.ready_text)
	if _queue.size():
		prompt(_queue.pop_front())

# The agent's sign-in that opens the browser by itself (Codex's "chat-gpt"): not a key, not a
# code to type, not a terminal. {} when there's none.
static func browser_sign_in(methods: Array) -> Dictionary:
	for m in methods:
		if not (m is Dictionary):
			continue
		var id := str(m.get("id", m.get("methodId", ""))).to_lower()
		var meta = m.get("_meta", {})
		if str(m.get("type", "agent")) != "agent" or (meta is Dictionary and (meta.has("api-key") or meta.has("gateway"))):
			continue
		if id == "" or id.contains("key") or id.contains("device") or id.contains("gateway") or id.contains("vertex"):
			continue
		return m
	return {}

func _sign_in(way: Dictionary) -> void:
	_signing_in = true
	_sign_in_ms = Time.get_ticks_msec()
	var service := str(way.get("name", _who()))
	desk.set_status("Waiting for you to sign in…")
	desk.say("note", "%s needs you to sign in with %s once. Your browser opens: sign in there, then come back here. Your question is answered after." % [_who(), service])
	_request("authenticate", {"methodId": str(way.get("id", way.get("methodId", "")))}, func(_r2: Dictionary, e):
		if _sign_in_ms == 0:  # given up already
			return
		_sign_in_ms = 0
		if e != null:
			_fail("The sign-in didn't finish: %s. Ask again to try once more." % str(e.get("message", e)))
			return
		desk.set_status("Signed in · starting %s…" % _who())
		_request("session/new", _session_params(), _on_session))

func prompt(text: String) -> void:
	if state in ["off", "failed"]:
		_queue.append(text)
		start()
		return
	if state != "ready":
		_queue.append(text)
		return
	state = "busy"
	_last_use = Time.get_ticks_msec()
	desk.set_busy(true)
	# Other agents don't take our system prompt in session/new: they get it with the first question.
	# The instructions, when this chat hasn't had them as they are now (a new name, the internet
	# switch…). The sheet comes from the `sheet` tool, so it isn't added here.
	text = Memory.wrap(desk.ch, _mem, text, _system_prompt(), false)
	Memory.set_chat(desk.ch, kind, _mem)
	_request("session/prompt", {"sessionId": _session, "prompt": [{"type": "text", "text": text}]}, _on_prompt_done)

# A fresh chat (core/agent_journal.gd). Claude Code: "/clear" in the same session, so it's the
# same agent with an empty chat (its system prompt stays). Another ACP agent may not know
# /clear: a new session, and the instructions go again.
func fresh() -> void:
	desk.context_used = 0
	if kind == "claude" and state == "ready" and _session != "":
		state = "clearing"  # prompts wait in the queue; its output isn't shown
		_request("session/prompt", {"sessionId": _session, "prompt": [{"type": "text", "text": "/clear"}]}, func(_r, err):
			state = "ready"
			if err != null:
				desk.say("note", "Couldn't clear the chat: " + str(err.get("message", err)))
			if _queue.size():
				prompt(_queue.pop_front()))
		return
	_mem = {}
	Memory.set_chat(desk.ch, kind, {})
	if state == "ready":
		state = "starting"
		_request("session/new", _session_params(), _on_session)

func cancel() -> void:
	if state == "busy":
		_notify("session/cancel", {"sessionId": _session})

func _on_prompt_done(_r: Dictionary, err) -> void:
	desk.end_turn()
	_last_use = Time.get_ticks_msec()
	if err != null:
		desk.say("note", "%s stopped: %s" % [_who(), str(err.get("message", err))])
	state = "ready"
	if _queue.size():
		prompt(_queue.pop_front())

func _fail(msg: String) -> void:
	if desk.busy:
		desk.end_turn()  # it stopped in the middle of an answer: what came is closed off, and whoever waits for its end hears it
	else:
		load("res://core/agent_journal.gd").cancel(desk)  # one it was to write: the next answer is the chat's again
	state = "failed"
	error = msg
	_queue.clear()  # said to have failed: not asked again in front of the next question
	desk.set_busy(false)
	desk.set_status("Not connected")
	desk.say("note", msg)
	stop()
	state = "failed"
	if is_instance_valid(_mcp):
		_mcp.queue_free()
	_mcp = null

func _system_prompt() -> String:
	return Tools.system_prompt(desk.ch)

# ---------- JSON-RPC over the pipes ----------

func _send(msg: Dictionary) -> void:
	if _io == null:
		return
	_io.store_buffer((JSON.stringify(msg) + "\n").to_utf8_buffer())
	_io.flush()

func _request(method: String, params: Dictionary, done: Callable) -> void:
	var id := _next
	_next += 1
	_pending[id] = done
	_send({"jsonrpc": "2.0", "id": id, "method": method, "params": params})

func _notify(method: String, params: Dictionary) -> void:
	_send({"jsonrpc": "2.0", "method": method, "params": params})

func _process(_d: float) -> void:
	if _io == null:
		return
	if _sign_in_ms > 0 and state == "starting" and Time.get_ticks_msec() - _sign_in_ms > sign_in_limit:
		_sign_in_ms = 0
		_fail("The sign-in wasn't finished in 10 minutes. Ask again to try once more.")
		return
	if state == "ready" and _last_use > 0 and Time.get_ticks_msec() - _last_use > IDLE_MS:
		stop()
		_io = null
		desk.set_status("%s · resting (asks start it again)" % _who())
		return
	if _err != null:
		var n := _err.get_length()
		if n > 0:
			for l in _err.get_buffer(mini(n, 65536)).get_string_from_utf8().split("\n", false):
				_stderr_tail.append(l)
				if _stderr_tail.size() > 40:
					_stderr_tail.pop_front()
	var n := _io.get_length()
	if n > 0:
		_rest.append_array(_io.get_buffer(mini(n, 1 << 20)))
		var nl := _rest.find(10)
		while nl >= 0:
			var line := _rest.slice(0, nl).get_string_from_utf8().strip_edges()
			_rest = _rest.slice(nl + 1)
			if line != "":
				_on_line(line)
			nl = _rest.find(10)
	if state in ["starting", "ready", "busy"] and _pid > 0 and not OS.is_process_running(_pid):
		_io = null
		_fail("%s stopped running." % _who() + ("\n" + "\n".join(_stderr_tail.slice(-3)) if _stderr_tail.size() else ""))

func _on_line(line: String) -> void:
	var msg = JSON.parse_string(line)
	if not (msg is Dictionary):
		return
	if msg.has("id") and not msg.has("method"):
		var done = _pending.get(int(msg.id))
		_pending.erase(int(msg.id))
		if done is Callable:
			done.call(msg.get("result", {}) if msg.get("result") is Dictionary else {}, msg.get("error"))
		return
	var method := str(msg.get("method", ""))
	var params: Dictionary = msg.get("params", {}) if msg.get("params") is Dictionary else {}
	if msg.has("id"):
		_send({"jsonrpc": "2.0", "id": msg.id, "result": _on_request(method, params)} if method == "session/request_permission"
			else {"jsonrpc": "2.0", "id": msg.id, "error": {"code": -32601, "message": "Not supported by this app"}})
		return
	if method == "session/update":
		_on_update(params.get("update", {}))

# The agent asks to use a tool: our own tools yes, anything else no. Codex sends only the call's
# id here: what it is came with the tool_call update before.
func _on_request(_method: String, params: Dictionary) -> Dictionary:
	var tc: Dictionary = params.get("toolCall", {}) if params.get("toolCall") is Dictionary else {}
	var seen = _calls.get(str(tc.get("toolCallId", "")), {})
	if seen is Dictionary and not seen.is_empty():
		tc = seen.merged(tc, false)  # what was announced, and what this request adds
	var want := ["allow_once", "allow_always"] if is_ours(tc) else ["reject_once", "reject_always"]
	for o in params.get("options", []):
		if str(o.get("kind", "")) in want:
			return {"outcome": {"outcome": "selected", "optionId": o.optionId}}
	return {"outcome": {"outcome": "cancelled"}}

# Is this tool call one of this app's tools? Claude: "mcp__character__…" (in its title or _meta);
# Codex: rawInput {"server": "character", "tool": …} (seen 2026-12-08); Gemini CLI: "… (character MCP
# Server)" (from its code, not tried).
# A word "character" alone isn't enough: a file edit or command may have it in its text.
static func is_ours(tc: Dictionary) -> bool:
	var title := str(tc.get("title", "")).to_lower()
	var raw = tc.get("rawInput")
	if raw is Dictionary and str(raw.get("server", "")) == SERVER:
		return true
	var label := (title + " " + JSON.stringify(raw if raw != null else "") + " " + JSON.stringify(tc.get("_meta", {}))).to_lower()
	if label.contains("mcp__" + SERVER + "__") or title.contains("(" + SERVER + " mcp server)"):
		return true
	return false

func _on_update(u: Dictionary) -> void:
	if str(u.get("sessionUpdate", "")) == "tool_call" and str(u.get("toolCallId", "")) != "":
		if _calls.size() > 200:
			_calls.clear()
		_calls[str(u.toolCallId)] = {"title": u.get("title", ""), "rawInput": u.get("rawInput"), "_meta": u.get("_meta", {}), "kind": u.get("kind", "")}
	# Its window closed while the agent was still going (seen in a test, 2026-12-09: set_status on
	# Nil): the rest is for the window only.
	if desk == null or not is_instance_valid(desk):
		return
	match str(u.get("sessionUpdate", "")):
		"agent_message_chunk":
			var c: Dictionary = u.get("content", {})
			if str(c.get("type", "")) == "text" and state == "busy":  # not a resumed chat's history
				desk.agent_chunk(str(c.get("text", "")))
		"usage_update":
			# How full the context is (the journal starts by itself at 80%).
			if u.has("used") and u.has("size") and int(u.size) > 0:
				desk.context_used = int(u.used)
				desk.context_size = int(u.size)
			# Claude's plan use rides on some usage updates: keep the last one.
			var rl = u.get("_meta", {}).get("_claude/rateLimit", {}) if u.get("_meta") is Dictionary else {}
			var w = rl.get("unifiedWindows", {}) if rl is Dictionary else {}
			if w is Dictionary and (w.has("five_hour") or w.has("seven_day")):
				var p := {}
				for k in [["five_hour", "session"], ["seven_day", "week"]]:
					if w.get(k[0]) is Dictionary:
						p[k[1]] = float(w[k[0]].get("utilization", 0)) * 100.0
						p[k[1] + "ResetsAt"] = float(w[k[0]].get("resetsAt", 0)) * 1000.0
				desk.set_plan(p)
		"tool_call":
			var title := str(u.get("title", ""))
			for k in ["sheet", "details", "srd_items", "propose_change", "roll", "change_status"]:
				if title.contains(k):
					desk.set_status({"sheet": "Reading the sheet…", "details": "Reading the details…", "srd_items": "Looking in the SRD…",
						"propose_change": "Asking you…", "roll": "Rolling…", "change_status": "Checking…",
							"rules_lookup": "Looking in the SRD…", "web_search": "Searching the web…", "web_fetch": "Reading a page…"}[k])
					break
