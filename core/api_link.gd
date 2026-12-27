# The agent link with an API key (agent settings kind "api"): the app itself talks to the
# model's HTTP API and runs the tool loop, so it works on phones and tablets too, with no
# computer. Anthropic's Messages API, or any OpenAI-compatible chat API (base URL + model).
# The tools are the same as for ACP agents (core/agent_tools.gd), and changes still go through
# the player's Yes: propose_change waits for the answer.
# Same surface as core/acp_link.gd: for_desk, start, prompt, cancel, stop, state.
extends Node

const U := preload("res://core/util.gd")
const Tools := preload("res://core/agent_tools.gd")
const WebGet := preload("res://core/web_get.gd")
const Prefs := preload("res://core/agent_prefs.gd")
const Memory := preload("res://core/agent_memory.gd")

const MAX_ROUNDS := 12      # tool rounds in one answer
const WAIT_MS := 120000     # how long a proposed change waits for Yes/No inside one answer
const ANTHROPIC_VERSION := "2026-10-21"

var desk  # core/agent_desk.gd
var state := "off"  # off | ready | busy | failed
var error := ""
var _history: Array = []    # the conversation in the provider's own format
var _http: HTTPRequest
var _target: Dictionary
var _rounds := 0
var _cancelled := false
var _queue: Array = []
var _wrote := false          # some text was shown in this answer already
var _open_calls: Array = []
var _last_prompt_tokens := 0  # tool calls asked for but not answered yet
var _t_send := 0
var _sheet_seen := ""  # the sheet (or the DM's table) last put in a question: its hash

static func supported() -> bool:
	return true

static func for_desk(d, tree: SceneTree) -> Node:
	var name := "AgentApi_" + str(d.ch.get("id", "x")).validate_node_name()
	var n := tree.root.get_node_or_null(name)
	if n == null:
		n = load("res://core/api_link.gd").new()
		n.name = name
		n.desk = d
		tree.root.add_child(n)
	return n

func _who() -> String:
	return "Claude" if _target.get("provider") == "anthropic" else str(_target.get("model", "The agent"))

# The status between answers: the model, and its speed when it's one of the chooser's (a tap on
# it in Ask changes it: ui/ask_chat.gd).
static func ready_line() -> String:
	var t := Prefs.api_target()
	var sp := Prefs.speed_now()
	if sp.is_empty():
		return "%s · API key" % ("Claude" if t.provider == "anthropic" else str(t.model))
	return "%s · %s ▾" % [t.model, sp.label]

func start() -> void:
	_target = Prefs.api_target()
	if _target.key == "":
		_fail("No API key yet. Add one in the agent settings (the gear on the character list).")
		return
	if _target.model == "":
		_fail("No model chosen yet. Add one in the agent settings.")
		return
	# This character's conversation from earlier runs (core/agent_memory.gd), if it was with the
	# same provider and model (another model may not take the first one's thinking blocks).
	if _history.is_empty() and Memory.history_provider(desk.ch) == _target.provider + "/" + _target.model:
		_history = Memory.load_history(desk.ch)
	# Another model of the same provider (the chooser): the questions and answers go on, without
	# the tool calls and thinking only the first model may read back.
	elif _history.is_empty() and Memory.history_provider(desk.ch).get_slice("/", 0) == _target.provider:
		_history = plain(Memory.load_history(desk.ch))
	_sheet_seen = ""
	state = "ready"
	desk.ready_text = ready_line()
	desk.set_status(desk.ready_text)

# A conversation as words only: the questions and the answers' text, no tool calls, results or
# thinking (another model can't take the first one's thought signatures or thinking blocks).
static func plain(history: Array) -> Array:
	var out := []
	for m in history:
		if not (m is Dictionary):
			continue
		var role := str(m.get("role", ""))
		var c = m.get("content")
		var words := ""
		if c is String:
			words = c
		elif c is Array:
			if role == "user" and c.any(func(b): return b is Dictionary and str(b.get("type", "")) == "tool_result"):
				continue
			for b in c:
				if b is Dictionary and str(b.get("type", "")) == "text":
					words += ("\n\n" if words != "" else "") + str(b.get("text", ""))
		if role in ["user", "assistant"] and words.strip_edges() != "":
			out.append({"role": role, "content": words})
	return out

func stop() -> void:
	if is_instance_valid(_http):
		_http.cancel_request()
	state = "off"

# A fresh chat (core/agent_journal.gd): an empty conversation.
func fresh() -> void:
	_history = []
	_sheet_seen = ""
	Memory.forget_history(desk.ch)
	desk.context_used = 0

func cancel() -> void:
	if state == "busy":
		_cancelled = true
		if is_instance_valid(_http):
			_http.cancel_request()
		# Every tool call needs its answer before the next question, so the history stays valid.
		if _open_calls.size():
			_answer_calls(_open_calls.map(func(c): return {"call": c, "content": [{"type": "text", "text": "Stopped by the player."}], "error": true}))
		_done("")

func prompt(text: String) -> void:
	if state in ["off", "failed"]:
		start()
		if state == "failed":
			return
	if state == "busy":
		_queue.append(text)
		return
	state = "busy"
	_cancelled = false
	_rounds = 0
	_wrote = false
	desk.set_busy(true)
	desk.set_status("Thinking…")
	_history.append({"role": "user", "content": _with_sheet(text)})
	_send()

# One trip instead of two (the user, 2026-12-08, after two minutes for one answer: "we need a
# MUCH faster agent"): the sheet, or the DM's table, goes with the question whenever it changed
# since the model last saw it, so it needn't call `sheet` or `table` before it can answer.
func _with_sheet(text: String) -> String:
	if Tools.is_reader(desk.ch):
		return text
	var sh := Tools.sheet_text(desk.ch)
	if str(sh.hash()) == _sheet_seen:
		return text
	_sheet_seen = str(sh.hash())
	var dm := Tools.is_dm(desk.ch)
	var who := "[The app asks]" if text.begins_with("[Sent automatically by the Character Companion app") else ("[The DM asks]" if dm else "[The player asks]")
	return "%s\n%s\n\n%s\n%s" % ["[The table now, from the app]" if dm else "[The character's sheet now, from the app]", sh, who, text]

func _system() -> String:
	if Tools.is_reader(desk.ch):
		return Tools.system_prompt(desk.ch)
	var dm := Tools.is_dm(desk.ch)
	return Tools.system_prompt(desk.ch) + "\n\n" + ("Answer quickly: whenever the table changed since you last saw it, the app puts it in the DM's message, marked [The table now, from the app] (the map's tokens, the fight, the players in short). The latest copy is current: answer from it without calling `table` first. Call `table` only when something may have changed during your answer, and `party` with a name for a player's whole sheet." if dm
		else "Answer quickly: whenever the sheet changed since you last saw it, the app puts it in the player's message, marked [The character's sheet now, from the app]. The latest copy is current: answer from it without calling `sheet` first. Call `sheet` only when something changed during your answer (a change the player accepted), and `details` for a spell's or feature's full text.")

func _fail(msg: String) -> void:
	state = "failed"
	error = msg
	load("res://core/agent_journal.gd").cancel(desk)  # one it was to write: the next answer is the chat's again
	desk.set_busy(false)
	desk.set_status("Not connected")
	desk.say("note", msg)

func _done(note: String) -> void:
	print("CCAPI done: round %d%s" % [_rounds, (", note: " + note.left(160)) if note != "" else ""])
	if note != "":
		desk.say("note", note)
	# How full the conversation is: the last request's tokens, or how near the app's own trim it
	# is (the journal starts by itself at 80%, before the trim would drop the oldest questions).
	var bytes := JSON.stringify(_history).length()
	desk.context_size = int(_target.get("context", 128000))
	desk.context_used = maxi(_last_prompt_tokens, int(desk.context_size * maxf(float(bytes) / Memory.CHAT_BYTES, float(_history.size()) / Memory.CHAT_MAX)))
	var n := _history.size()
	_history = Memory.trim(_history)
	if _history.size() < n:
		_sheet_seen = ""  # the oldest questions went, maybe with the last copy of the sheet
	Memory.save_history(desk.ch, _history, str(_target.get("provider", "")) + "/" + str(_target.get("model", "")))
	desk.end_turn()
	state = "ready"
	if _queue.size():
		prompt(_queue.pop_front())

# ---------- one request ----------

func _send() -> void:
	_rounds += 1
	var anthropic: bool = _target.provider == "anthropic"
	var url: String
	var headers := ["Content-Type: application/json"]
	var body: Dictionary
	if anthropic:
		url = _target.base + "/v1/messages"
		headers += ["x-api-key: " + _target.key, "anthropic-version: " + ANTHROPIC_VERSION,
			"anthropic-beta: server-side-fallback-2026-07-01"]
		var tools := []
		for t in Tools.list_for(desk.ch):
			tools.append({"name": t.name, "description": t.description, "input_schema": t.inputSchema})
		body = {"model": _target.model, "max_tokens": 16000, "system": _system(),
			"tools": tools, "messages": _history, "output_config": {"effort": "medium"},
			"fallbacks": "default", "cache_control": {"type": "ephemeral"}}  # caches tools + system + history
	else:
		url = _target.base + "/chat/completions"
		headers.append("Authorization: Bearer " + _target.key)
		var tools := []
		for t in Tools.list_for(desk.ch):
			var fn := {"name": t.name, "description": t.description, "parameters": t.inputSchema}
			# Gemini refuses an object with no properties: a tool that takes nothing sends none.
			if _target.provider == "gemini" and (t.inputSchema.get("properties", {}) as Dictionary).is_empty():
				fn.erase("parameters")
			tools.append({"type": "function", "function": fn})
		body = {"model": _target.model, "messages": [{"role": "system", "content": _system()}] + _history, "tools": tools}
		# Gemini's Flash thinks at "medium" by itself: 65 to 71 seconds a step on the user's phone
		# (2026-12-08). "low" is its quickest level that every Gemini 3 and 4 model takes
		# ("minimal" is an error on gemini-3.8-flash).
		# Flash-Lite thinks least by itself ("minimal"); asking for "low" would be more.
		if _target.provider == "gemini" and not str(_target.model).contains("flash-lite"):
			body["reasoning_effort"] = "low"
	if (body.tools as Array).is_empty():
		body.erase("tools")  # an empty list is refused
	if is_instance_valid(_http):
		_http.queue_free()
	_http = HTTPRequest.new()
	_http.timeout = 180.0
	add_child(_http)
	_http.request_completed.connect(_on_reply.bind(anthropic))
	var raw_body := JSON.stringify(body)
	_t_send = Time.get_ticks_msec()
	# The app's log (never the key or the words): where an answer that never came stopped.
	print("CCAPI send: %s %s, round %d, %d tools, %d KB" % [_target.provider, _target.model, _rounds, U.ag(body, "tools").size(), raw_body.length() / 1024])
	if _http.request(url, PackedStringArray(headers), HTTPClient.METHOD_POST, raw_body) != OK:
		_done("Couldn't reach " + url)

func _on_reply(result: int, code: int, _h: PackedStringArray, raw: PackedByteArray, anthropic: bool) -> void:
	print("CCAPI reply: result %d, HTTP %d, %d KB, %d ms" % [result, code, raw.size() / 1024, Time.get_ticks_msec() - _t_send])
	if _cancelled:
		return
	if result != HTTPRequest.RESULT_SUCCESS:
		_done("No answer from the API (no internet, or it took too long).")
		return
	var d = JSON.parse_string(raw.get_string_from_utf8())
	if d is Array and d.size() == 1 and d[0] is Dictionary and code != 200:
		d = d[0]  # Gemini sends its errors in a list
	if code != 200 or not (d is Dictionary):
		var msg := ""
		if d is Dictionary:
			var e = d.get("error")
			msg = str(e.get("message", "")) if e is Dictionary else str(e if e != null else "")
		_done(_explain(code, msg))
		return
	var use: Dictionary = d.get("usage", {}) if d.get("usage") is Dictionary else {}
	# Where the time went: thinking shows as the total beyond the question and the answer.
	var det = use.get("completion_tokens_details", {})
	print("CCAPI usage: in %d, out %d, total %d, thinking %d" % [int(use.get("input_tokens", use.get("prompt_tokens", 0))), int(use.get("output_tokens", use.get("completion_tokens", 0))),
		int(use.get("total_tokens", 0)), int(det.get("reasoning_tokens", 0)) if det is Dictionary else 0])
	desk.tokens += int(use.get("input_tokens", use.get("prompt_tokens", 0))) + int(use.get("output_tokens", use.get("completion_tokens", 0))) + int(use.get("cache_read_input_tokens", 0)) + int(use.get("cache_creation_input_tokens", 0))
	_last_prompt_tokens = int(use.get("input_tokens", use.get("prompt_tokens", 0))) + int(use.get("cache_read_input_tokens", 0)) + int(use.get("cache_creation_input_tokens", 0)) + int(use.get("output_tokens", use.get("completion_tokens", 0)))
	var calls := []  # [{id, name, input}]
	if anthropic:
		var content: Array = d.get("content", [])
		_history.append({"role": "assistant", "content": content})  # as it came, thinking blocks too
		for b in content:
			if b.get("type") == "text":
				_show(str(b.get("text", "")))
			elif b.get("type") == "tool_use":
				calls.append({"id": b.id, "name": str(b.name), "input": b.get("input", {}) if b.get("input") is Dictionary else {}})
		if str(d.get("stop_reason", "")) == "refusal":
			_done("The model declined to answer that.")
			return
	else:
		var ch0: Dictionary = d.get("choices", [{}])[0] if d.get("choices") is Array and d.choices.size() else {}
		var m: Dictionary = ch0.get("message", {}) if ch0.get("message") is Dictionary else {}
		var keep := {"role": "assistant", "content": m.get("content")}
		# Gemini wants its thought signatures back as they came, and OpenRouter its reasoning:
		# for those, the whole message is kept.
		if _target.provider in ["gemini", "openrouter"]:
			keep = m.duplicate(true)
			keep["role"] = "assistant"
			for k in keep.keys():
				if k != "content" and (keep[k] == null or keep[k] is Array and keep[k].is_empty()):
					keep.erase(k)  # an empty tool_calls or a null field can be refused on the way back
		if m.get("tool_calls") is Array and m.tool_calls.size():
			keep["tool_calls"] = m.tool_calls
			for tc in m.tool_calls:
				var f: Dictionary = tc.get("function", {})
				var args = JSON.parse_string(str(f.get("arguments", "{}")))
				calls.append({"id": tc.get("id", ""), "name": str(f.get("name", "")), "input": args if args is Dictionary else {}})
		_history.append(keep)
		if m.get("content") is String:
			_show(m.content)
	if calls.is_empty():
		_done("")
		return
	if _rounds >= MAX_ROUNDS:
		_done("Stopped after %d tool rounds." % MAX_ROUNDS)
		return
	_run_tools(calls, anthropic)

func _show(t: String) -> void:
	if t.strip_edges() == "":
		return
	desk.agent_chunk(("\n\n" if _wrote else "") + t)
	_wrote = true

func _explain(code: int, msg: String) -> String:
	if code == 400 and msg.contains("API key"):  # Gemini: "API key not valid"
		return "The API key was refused (400). Check it in the agent settings."
	match code:
		401, 403: return "The API key was refused (%d). Check it in the agent settings." % code
		404: return "The API couldn't find that model or address (404). Check the model name in the agent settings. " + msg
		429:
			if Prefs.PROVIDERS.get(_target.get("provider", ""), {}).get("free", false):
				return "The free allowance is used up for now (429). Try again in a minute; if today's is gone, it comes back tomorrow."
			return "The API says it's busy or the limit is reached (429). Try again in a minute."
		529, 503: return "The API is overloaded right now (%d). Try again in a minute." % code
	return "The API answered with an error (%d): %s" % [code, msg.substr(0, 300)]

# ---------- the tools, then the next request ----------

const STATUS := {"sheet": "Reading the sheet…", "details": "Reading the details…", "srd_items": "Looking in the SRD…",
	"propose_change": "Asking you…", "roll": "Rolling…", "change_status": "Checking…",
	"rules_lookup": "Looking in the SRD…", "web_search": "Searching the web…", "web_fetch": "Reading a page…",
	"do": "At the table…", "table": "Reading the table…", "party": "Reading the party…", "monster": "Looking up the monster…"}

func _run_tools(calls: Array, anthropic: bool) -> void:
	_open_calls = calls
	var answers := []
	print("CCAPI tools: " + ", ".join(calls.map(func(c): return str(c.name))))
	for c in calls:
		desk.set_status(STATUS.get(c.name, "Working…"))
		var r: Dictionary = Tools.run(desk, c.name, c.input)
		if r.has("web"):
			var got := [null]
			WebGet.run(self, r.web, func(answers): got[0] = Tools.web_result(desk, r.web, answers))
			while got[0] == null and not _cancelled:
				await get_tree().process_frame
			r = got[0] if got[0] != null else Tools.text("Cancelled", true)
		if r.has("shot"):
			r = Tools.screenshot_result(get_viewport())
		elif r.has("wait"):
			var until := Time.get_ticks_msec() + WAIT_MS
			while desk.status(r.wait) == "pending" and Time.get_ticks_msec() < until and not _cancelled:
				await get_tree().process_frame
			r = Tools.outcome(desk, r.wait)
		if _cancelled:
			return
		answers.append({"call": c, "content": r.get("content", []), "error": r.get("isError", false)})
	desk.set_status("Thinking…")
	_answer_calls(answers)
	_send()

func _answer_calls(answers: Array) -> void:
	_open_calls = []
	if _target.provider == "anthropic":
		var results := []
		for a in answers:
			var blocks := []
			for x in a.content:
				if x.get("type") == "image":
					blocks.append({"type": "image", "source": {"type": "base64", "media_type": x.get("mimeType", "image/png"), "data": x.data}})
				else:
					blocks.append({"type": "text", "text": str(x.get("text", ""))})
			var tr := {"type": "tool_result", "tool_use_id": a.call.id, "content": blocks}
			if a.error:
				tr["is_error"] = true
			results.append(tr)
		_history.append({"role": "user", "content": results})  # all results in one message
	else:
		for a in answers:
			var txt := "\n".join(a.content.map(func(x): return "(a picture: this API can't take pictures in tool results)" if x.get("type") == "image" else str(x.get("text", ""))))
			_history.append({"role": "tool", "tool_call_id": a.call.id, "content": txt})
