# "Through my computer" (agent settings kind "relay"): the app on a phone or tablet talks to
# Plasma LLM on the player's computer over Tailscale, as a companion device
# (plasmaLLM/docs/companion-protocol.md: ws://<computer>:8766, JSON-RPC 2.0, one message per
# text frame, no token: Plasma LLM admits only devices on the same Tailscale account).
# The chat opens in its own tab in Plasma LLM (protocol 25: a device follows its own tab).
# Each character keeps one chat: its sessionId is saved (core/agent_memory.gd) and resumed
# on the next connection (session/resume, no history), so tabs don't pile up. If that chat is
# gone, Plasma LLM's replacement (open_failed) or a new chat is used instead.
# The sheet goes along again whenever it changed since the agent last saw it.
# Files on the computer: each character has a folder, ~/CharacterCompanion/<name>/, for the
# agent's notes, session logs and lists. A new chat opens in it once it exists (so Plasma LLM's
# tab is named after the character), else in ~/CharacterCompanion, home only if that's missing; requests to read or write inside ~/CharacterCompanion/
# are allowed from here, everything else is refused (_decide).
# The sheet goes with the questions as text. Protocol 34 (2026-12-06): once the player said yes in
# the app ("Let the agent on my computer use my characters?"), the app offers its own tools as the
# MCP server "characters" (Tools.relay_list: sheet, roll, check, propose_change…); calls come back
# here as mcp/message, for the character open in the app. Chats without them (started before,
# or a Plasma LLM older than 34) get change blocks instead: the agent writes what to change and the
# app shows it with Yes and No. Other requests to act on the computer that come back here
# (session/request_permission) are refused, except files in ~/CharacterCompanion and the web.
# Same surface as core/acp_link.gd: for_desk, start, prompt, cancel, stop, state.
extends Node

const Tools := preload("res://core/agent_tools.gd")
const Prefs := preload("res://core/agent_prefs.gd")

const PROTOCOL := 34  # 30: the agent's model switch cards; 31-33: files; 34: this app's own tools
const PORT := 8766
const BACKOFF := [2, 5, 10, 30, 60, 120, 300]
const FOLDER := "Character Companion"  # in ~/Documents
const U := preload("res://core/util.gd")
const Memory := preload("res://core/agent_memory.gd")
const Portraits := preload("res://core/portraits.gd")
const Web := preload("res://core/web.gd")
const MapCore := preload("res://core/map_photo.gd")
const WebGet := preload("res://core/web_get.gd")

var desk
var state := "off"  # off | connecting | ready | busy | failed
var error := ""
var _ws: WebSocketPeer
var _next := 1
var _pending := {}
var _session := ""
var _home := ""
var _queue: Array = []
var _mem := {}  # this character's relay chat (core/agent_memory.gd): session, host, cwd, brief, sheet
var _inbox: Array = []  # frames waiting to be handled, a few per frame
var _tries := 0
var _retry_at := 0
var _host := ""
var _sep := "/"
var _cwd_now := ""     # the new chat's folder: the character's, if it exists, else home
var _turn_raw := ""     # this answer's text as it came, change blocks included
var _turn_shown := 0    # how much of the visible part is in the chat already
var _asked: Array = []  # change cards from the last answer, reported with the next question
var _warned_home := false
var _proto := 0           # the computer's companion protocol (initialize's answer)
var _turn_running := false  # _plasmallm/turn started … ended, for this chat
var _chat_tools := false  # this chat lists the app's tools (_plasmallm/state: its tab's apps)
var _calls := {}  # tools/call held open (propose_change, web lookups), by the request's id: {wait?, until}
var _tab := ""  # the tab this chat is in, on the computer
var _own_tab := false  # …and it was opened for this link, so it may close it (leave)
var _leaving := 0  # until when it waits for that (ticks)
var _switches := {}  # model switch cards (protocol 30) seen before their end, by key: what we answered

static func supported() -> bool:
	return true

static func for_desk(d, tree: SceneTree) -> Node:
	var name := "AgentRelay_" + str(d.ch.get("id", "x")).validate_node_name()
	var n := tree.root.get_node_or_null(name)
	if n == null:
		n = load("res://core/plasma_link.gd").new()
		n.name = name
		n.desk = d
		tree.root.add_child(n)
	return n

# "my-laptop", "100.64.1.2" or "host:port" → the WebSocket address and the http one.
static func urls(host: String) -> Array:
	var h := host.strip_edges().trim_prefix("ws://").trim_prefix("http://").trim_suffix("/")
	if h == "":
		return []
	if not h.contains(":"):
		h += ":%d" % PORT
	return ["ws://" + h, "http://" + h]

func start() -> void:
	if state in ["connecting", "ready", "busy"]:
		return
	var u := urls(str(Prefs.value("relay_host", "")))
	if u.is_empty():
		_fail("Add your computer's Tailscale name in the agent settings (the gear on the character list).")
		return
	state = "connecting"
	_host = str(Prefs.value("relay_host", "")).strip_edges()
	desk.ready_text = "Through my computer"
	desk.set_status("Connecting to your computer…")
	# Plasma LLM's home folder, for the new chat's folder.
	var hr := HTTPRequest.new()
	hr.timeout = 10.0
	add_child(hr)
	hr.request_completed.connect(func(res, code, _h, body):
		hr.queue_free()
		if res != HTTPRequest.RESULT_SUCCESS:
			_retry_or_fail("Your computer didn't answer. Is Plasma LLM running with Phone access on, and Tailscale connected on both?")
			return
		if code == 403:
			_fail("Your computer said no: this device isn't on the same Tailscale account.")
			return
		var d = JSON.parse_string(body.get_string_from_utf8())
		_home = str(d.get("home", "")) if d is Dictionary else ""
		_sep = str(d.get("separator", "/")) if d is Dictionary and str(d.get("separator", "")) != "" else "/"
		_cwd_now = _home
		# Does the character's folder exist yet? (The agent makes it the first time it saves.)
		var hc := HTTPRequest.new()
		hc.timeout = 10.0
		add_child(hc)
		hc.request_completed.connect(func(r2, c2, _h2, _b2):
			hc.queue_free()
			if r2 == HTTPRequest.RESULT_SUCCESS and c2 == 200:
				_cwd_now = char_dir()
				_open(u[0])
				return
			# No folder for this character yet: ~/CharacterCompanion, so Claude's unasked reads
			# (anything in a chat's own folder) stay inside it; home only when that's missing too.
			_folder_exists(u[1], base_dir(), func(there: bool):
				if there:
					_cwd_now = base_dir()
				_open(u[0])))
		hc.request.call_deferred(u[1] + "/droidacp/folders?path=" + char_dir().uri_encode())
		)
	hr.request.call_deferred(u[1] + "/droidacp/folders")

func _folder_exists(http: String, path: String, done: Callable) -> void:
	var hq := HTTPRequest.new()
	hq.timeout = 10.0
	add_child(hq)
	hq.request_completed.connect(func(r, c, _h, _b):
		hq.queue_free()
		done.call(r == HTTPRequest.RESULT_SUCCESS and c == 200))
	hq.request.call_deferred(http + "/droidacp/folders?path=" + path.uri_encode())

# ~/CharacterCompanion and this character's folder in it, on the computer.
func base_dir() -> String:
	return _home.trim_suffix(_sep) + _sep + "Documents" + _sep + FOLDER

func char_dir() -> String:
	var n := U.slug(str(desk.ch.get("identity", {}).get("name", ""))) if desk.ch.get("identity") is Dictionary else ""
	return base_dir() + _sep + (n if n != "" else U.slug(str(desk.ch.get("id", "character"))))

func _open(url: String) -> void:
	_ws = WebSocketPeer.new()
	_ws.set("heartbeat_interval", 20.0)  # Tailscale paths go quiet otherwise
	# Files (protocol 31/33) come and go in this connection: parts of 1 MB arrive as ~1.4 MB of
	# base64; a picture sent with put_file goes whole (up to 32 MB, ~43 MB of base64).
	_ws.inbound_buffer_size = 4 * 1024 * 1024
	_ws.outbound_buffer_size = 48 * 1024 * 1024
	if _ws.connect_to_url(url) != OK:
		_retry_or_fail("Couldn't open " + url)
		return
	_request("initialize", {"protocolVersion": 1, "clientCapabilities": {}, "clientInfo": {"name": "character-companion", "version": "0.1"},
		"_meta": {"plasmallm": {"protocol": PROTOCOL}}}, _on_initialized)

func _on_initialized(_r: Dictionary, err) -> void:
	if _leaving > 0:
		_gone()
		return
	if err != null:
		_fail("Plasma LLM didn't start the agent: " + str(err.get("message", err)))
		return
	var pm = _r.get("_meta", {}).get("plasmallm", {}) if _r.get("_meta") is Dictionary else {}
	_proto = int(pm.get("protocol", 0)) if pm is Dictionary else 0
	if _cwd_now != char_dir() and _proto < 31 and not _warned_home:
		_warned_home = true
		desk.say("note", "Tip: make a folder named \"%s\" in Documents on the computer. Then the agent keeps this character's files there and can only look inside it. Until then, its chat opens in your home folder, where it can read your files." % FOLDER)
	var saved := Memory.chat(desk.ch, "relay")
	if str(saved.get("host", "")) != _host:
		saved = {}  # a chat on another computer
	if saved.get("session", "") != "":
		_request("session/resume", {"sessionId": saved.session, "cwd": saved.get("cwd", _cwd()), "mcpServers": _servers()},
			_on_resumed.bind(saved))
	else:
		_new_chat()

func _cwd() -> String:
	return _cwd_now if _cwd_now != "" else (_home if _home != "" else "/")

func _new_chat() -> void:
	var p := {"cwd": _cwd(), "mcpServers": _servers()}
	# Protocol 32 (the user's choice, 2026-12-05): keep the device's own tab even while it's open
	# on the laptop, and hand back 2 journal entries, as the app does on its other links.
	# Older Plasma LLMs ignore both. Only once it has a tab: until then "the device's own tab" is the one in
	# front on the laptop, and the first chat took the place of whatever the user had there (2026-12-22).
	p["_meta"] = {"plasmallm": {"sameTab": _session != "", "journalEntries": 0 if Tools.is_reader(desk.ch) else 2}}
	# Protocol 31: Plasma LLM makes the character's folder, so the chat opens there, not at home.
	if _proto >= 31 and _home != "" and _cwd_now != char_dir():
		var q := p.duplicate(true)
		q.cwd = char_dir()
		q._meta.plasmallm["createFolder"] = true
		_request("session/new", q, func(r: Dictionary, err):
			if err == null:
				_cwd_now = char_dir()
				_on_session(r, err)
			else:
				_request("session/new", p, _on_session))  # not made: as before
		return
	_request("session/new", p, _on_session)

func _on_resumed(_r: Dictionary, err, saved: Dictionary) -> void:
	var reader := Tools.is_reader(desk.ch)
	if reader:
		_own_tab = bool(saved.get("own", false))
	if err == null:
		_in_tab(_r)
		if reader:  # core/page_helper.gd: the tab of last time, with an empty chat
			_session = str(saved.session)
			_new_chat()
			return
		_mem = saved.duplicate()  # what the chat has heard
		_start_on_sonnet(str(saved.session), _r, false)
		_use_chat(str(saved.session))
		return
	# Gone: Plasma LLM may have started a new chat in its place (open_failed names it).
	var data = err.get("data", {}) if err is Dictionary else {}
	var pl = data.get("plasmallm", {}) if data is Dictionary else {}
	var code := int(err.get("code", 0)) if err is Dictionary else 0
	var started := str(pl.get("sessionId", "")) if pl is Dictionary and code == -32603 else ""
	_mem = {}
	if started != "" and started != str(saved.session):
		_in_tab({"_meta": {"plasmallm": pl}})
		_use_chat(started)
	else:
		_new_chat()

func _on_session(r: Dictionary, err) -> void:
	if err != null:
		_fail("Plasma LLM couldn't open a chat: " + str(err.get("message", err)))
		return
	_in_tab(r)
	if _leaving > 0:
		_close_tab()
		return
	_mem = {}
	var pm = r.get("_meta", {}).get("plasmallm", {}) if r.get("_meta") is Dictionary else {}
	if pm is Dictionary and pm.get("newTab", false) and _session != "":
		desk.say("note", "Plasma LLM opened the new chat in another tab, because this character's tab was open on your computer or busy.")
	_start_on_sonnet(str(r.get("sessionId", "")), r, true)
	_use_chat(str(r.get("sessionId", "")))

func _use_chat(session: String) -> void:
	if session != _session:
		_chat_tools = false  # until _plasmallm/state says what this chat lists
	_session = session
	_remember()
	_tries = 0
	state = "ready"
	desk.set_status(desk.ready_text)
	if not Tools.is_reader(desk.ch):
		_copy_files()
		sync_maps()
		_ask_tools()
	if _queue.size():
		prompt(_queue.pop_front())

# ---------- the agent's words: change blocks become Yes/No cards ----------

const MARK := "```change"

# What of the answer so far the player sees: everything before a change block, holding back a
# tail that may be the start of one.
static func visible_part(raw: String) -> String:
	var at := raw.find(MARK)
	if at >= 0:
		return raw.substr(0, at)
	for n in range(mini(MARK.length() - 1, raw.length()), 0, -1):
		if raw.ends_with(MARK.substr(0, n)):
			return raw.substr(0, raw.length() - n)
	return raw

# The change blocks in an answer: [{note, ops}] (bad JSON is left out).
static func change_blocks(raw: String) -> Array:
	var out := []
	var re := RegEx.create_from_string("```change[ \\t]*\\n?([\\s\\S]*?)```")
	for m in re.search_all(raw):
		var d = JSON.parse_string(m.get_string(1).strip_edges())
		if d is Dictionary and d.get("ops") is Array:
			out.append(d)
	return out

func _chunk(t: String) -> void:
	if state != "busy":
		return
	_turn_raw += t
	var v := visible_part(_turn_raw)
	if v.length() > _turn_shown:
		desk.agent_chunk(v.substr(_turn_shown))
		_turn_shown = v.length()

func _finish_turn() -> void:
	var at := _turn_raw.find(MARK)
	if at < 0 and _turn_raw.length() > _turn_shown:
		desk.agent_chunk(_turn_raw.substr(_turn_shown))  # a held-back tail that wasn't a block
	for b in change_blocks(_turn_raw):
		var r: Dictionary = desk.propose(b.ops, str(b.get("note", "")))
		if r.ok:
			_asked.append(r.id)
		else:
			desk.say("note", "The agent asked for a change the app couldn't show (%s)." % r.error)
	_turn_raw = ""
	_turn_shown = 0

# ---------- each character's chat, kept between connections ----------

func _remember() -> void:
	_mem.merge({"session": _session, "host": _host, "cwd": _cwd()}, true)
	if Tools.is_reader(desk.ch):
		_mem["own"] = _own_tab
	Memory.set_chat(desk.ch, "relay", _mem)

func prompt(text: String) -> void:
	if state in ["off", "failed"]:
		_queue.append(text)
		start()
		return
	if state != "ready":
		_queue.append(text)
		return
	state = "busy"
	desk.set_busy(true)
	_keep_on(true)
	# How the player answered the change cards of the last answer.
	if _asked.size():
		var said := []
		for id in _asked:
			said.append(Tools.outcome(desk, id).content[0].text)
		text = "[Your change requests: " + " | ".join(said) + "]\n\n" + text
		_asked.clear()
	# The shared instructions and the sheet, when this chat hasn't had them as they are now.
	text = Memory.wrap(desk.ch, _mem, text, Tools.system_prompt(desk.ch, "relay_tools" if _chat_tools and _tools_on() else "relay", char_dir()), true)
	_remember()
	_turn_raw = ""
	_turn_shown = 0
	_request("session/prompt", {"sessionId": _session, "prompt": [{"type": "text", "text": text}]}, _on_prompt_done)

func cancel() -> void:
	if state == "busy":
		_notify("session/cancel", {"sessionId": _session})

func _on_prompt_done(_r: Dictionary, err) -> void:
	_keep_on(false)
	_finish_turn()
	desk.end_turn()
	desk.set_status(desk.ready_text)
	if err != null:
		desk.say("note", "Your computer stopped: " + str(err.get("message", err)))
	state = "ready"
	if _queue.size():
		prompt(_queue.pop_front())

# A fresh chat (core/agent_journal.gd): a new chat in the same tab, with the same agent on the
# computer. Plasma LLM's way (its agent, 2026-12-05; the user chose it): session/new with the
# same folder and no `agent`, only once the tab's turn has ended (else Plasma LLM opens a new
# tab), and Plasma LLM hands the new chat its journal with the first message, so the app sends
# none of its own. Protocol 32: `sameTab` keeps the same tab even while it's open on the laptop,
# and `journalEntries` 2 hands back two entries.
func fresh() -> void:
	_asked = []
	desk.context_used = 0
	_mem = {}
	if not Tools.is_reader(desk.ch):  # that one's tab is found again by it, if the connection goes now
		Memory.set_chat(desk.ch, "relay", {})
	if state != "ready" or _session == "":
		return  # the next connection opens a new chat
	state = "connecting"  # prompts wait in the queue
	var t0 := Time.get_ticks_msec()
	while _turn_running and Time.get_ticks_msec() - t0 < 15000:
		await get_tree().process_frame
	if _leaving == 0 and _ws != null:
		_new_chat()

# Which tab the chat is in. The page reader's fresh chat went to another one (its own was busy, or another
# device follows it): the one it left is closed.
func _in_tab(r: Dictionary) -> void:
	var pm = r.get("_meta", {}).get("plasmallm", {}) if r.get("_meta") is Dictionary else {}
	var id := str(pm.get("tabId", "")) if pm is Dictionary else ""
	if id == "":
		return
	if pm.get("newTab", false):
		if _tab != "" and _tab != id and _own_tab and Tools.is_reader(desk.ch):
			_request("_plasmallm/close_tab", {"tabId": _tab, "force": true}, func(_a: Dictionary, _e): pass)
		_own_tab = true
	_tab = id

# A chat nobody goes on with (core/page_helper.gd): its tab on the computer is closed, and its agent with it,
# then the connection. session/close would leave both there. Only a tab that was opened for it.
func leave() -> void:
	_queue.clear()
	_leaving = Time.get_ticks_msec() + 20000
	_keep_on(false)
	if _ws == null:
		_gone()
	elif _tab != "":
		cancel()
		_close_tab()
	# else it's still being opened: closed once it's there

func _close_tab() -> void:
	if not _own_tab or _tab == "":
		_gone()
		return
	_request("_plasmallm/close_tab", {"tabId": _tab, "force": true}, func(_r: Dictionary, _e): _gone())

func _gone() -> void:
	stop()
	queue_free()

func stop() -> void:
	if _ws != null:
		_ws.close()
	_ws = null
	state = "off"
	_keep_on(false)

# The phone's screen stays on for an answer, and only for one: however it ends, the lock is let go (a connection lost in
# the middle of one kept the screen on until another answer had ended).
var _awake := false

func _keep_on(on: bool) -> void:
	if on != _awake:
		_awake = on
		DisplayServer.screen_set_keep_on(on)

func _fail(msg: String) -> void:
	stop()
	state = "failed"
	error = msg
	_queue.clear()  # said to have failed: not asked again in front of the next question
	load("res://core/agent_journal.gd").cancel(desk)  # one it was to write: the next answer is the chat's again
	desk.set_busy(false)
	desk.set_status("Not connected")
	desk.say("note", msg)

func _retry_or_fail(msg: String) -> void:
	if _queue.is_empty() or _tries >= 2:
		_fail(msg)
		return
	stop()
	state = "off"
	_retry_at = Time.get_ticks_msec() + BACKOFF[mini(_tries, BACKOFF.size() - 1)] * 1000
	_tries += 1
	desk.set_status("Trying your computer again…")

# ---------- JSON-RPC over the WebSocket ----------

var _outbox: Array = []
var _ws_code := 0  # sent once the socket is open

func _send(msg: Dictionary) -> void:
	if _ws == null:
		return
	if _ws.get_ready_state() != WebSocketPeer.STATE_OPEN:
		_outbox.append(msg)
	else:
		_ws.send_text(JSON.stringify(msg))

# ---------- protocol 31: the journal and files ----------

# Plasma LLM's journal for this character's folder (what the agent saved with journal_write),
# as the app's entries: [{at, text}], oldest first. [] when it can't (older Plasma LLM, offline).
func journal(limit: int, done: Callable) -> void:
	if _proto < 31 or state not in ["ready", "busy"]:
		done.call([])
		return
	_request("_plasmallm/journal", {"cwd": _cwd(), "limit": limit}, func(r: Dictionary, err):
		var out := []
		if err == null:
			for e in r.get("entries", []):
				if e is Dictionary:
					out.push_front({"at": "%s %s" % [e.get("day", ""), e.get("time", "")], "text": str(e.get("text", ""))})
		done.call(out))

# The character's files kept in the app (notes, session logs the agent wrote on the other
# links) go to its folder on the computer too, so this agent can read them. Once each, never
# over a file that's there (the computer's copy may be newer); dot files stay on the device.
func _copy_files() -> void:
	if _proto < 31 or _cwd_now != char_dir():
		return
	var dir: String = Tools.files_dir(desk.ch)
	var sent: Dictionary = Memory.chat(desk.ch, "relay_files")
	var todo := []
	for f in DirAccess.get_files_at(dir):
		if f.begins_with(".") or f == "journal.md":
			continue  # the journal: Plasma LLM keeps its own, and hands it back itself
		var mt := str(FileAccess.get_modified_time(dir.path_join(f)))
		if str(sent.get(f, "")) != mt:
			sent[f] = mt
			todo.append(f)
	_send_portrait(sent)
	if todo.is_empty():
		Memory.set_chat(desk.ch, "relay_files", sent)
		return
	Memory.set_chat(desk.ch, "relay_files", sent)
	# One line in the chat for them all, once every answer is in.
	var copied := []
	var left := [todo.size()]
	for f in todo:
		var b := FileAccess.get_file_as_bytes(dir.path_join(f))
		var data := Marshalls.raw_to_base64(b)
		# A file that's already there (the agent's, or an older copy): never replaced; this one
		# goes next to it as "<name> (from phone).md", replacing only an earlier such copy.
		var alt: String = f.get_basename() + " (from phone)" + ("." + f.get_extension() if f.get_extension() != "" else "")
		var finish := func(name: String, ok: bool):
			if ok:
				copied.append(name)
			else:
				sent.erase(f)  # tried again next time
				Memory.set_chat(desk.ch, "relay_files", sent)
			left[0] -= 1
			if left[0] == 0 and copied.size():
				desk.say("app", "Copied %s from this device to %s's folder on your computer" % [", ".join(copied), str(U.dg(desk.ch, "identity").get("name", "the character"))])
		_request("_plasmallm/put_file", {"path": char_dir() + _sep + f, "data": data}, func(_r: Dictionary, err):
			if err == null:
				finish.call(f, true)
				return
			_request("_plasmallm/put_file", {"path": char_dir() + _sep + alt, "data": data, "overwrite": true}, func(_r2: Dictionary, err2):
				finish.call(alt, err2 == null)))

# The character's portrait, as portrait.png (or .jpg, .webp) in its folder, so the agent can
# look at it; sent again when it changes. The app's own picture, so it replaces the last one.
func _send_portrait(sent: Dictionary) -> void:
	var p: String = Portraits.path_for(str(desk.ch.get("id", "")))
	if not FileAccess.file_exists(p):
		return
	var mt := str(FileAccess.get_modified_time(p))
	if str(sent.get(".portrait", "")) == mt:
		return
	var b := FileAccess.get_file_as_bytes(p)
	var ext := "png" if b.size() > 1 and b[0] == 0x89 else ("jpg" if b.size() > 1 and b[0] == 0xFF else "webp")
	sent[".portrait"] = mt
	_request("_plasmallm/put_file", {"path": char_dir() + _sep + "portrait." + ext, "data": Marshalls.raw_to_base64(b), "overwrite": true}, func(_r: Dictionary, err):
		if err != null:
			sent.erase(".portrait")
		Memory.set_chat(desk.ch, "relay_files", sent))

# ---------- protocol 33: files from the computer ----------
# Over this same connection (Tailscale), straight from Plasma LLM's disk: never through the
# agent (the user, 2026-12-05: files must not cost the agent's tokens).
const PART := 1024 * 1024

# done(entries: Array, err): [{name, type: "file"|"folder", bytes, modified}]; path relative to
# the character's folder ("" = the folder itself).
func list_files(path: String, recursive: bool, done: Callable) -> void:
	if _proto < 33 or state not in ["ready", "busy"]:
		done.call([], "Plasma LLM on your computer can't list files yet (it needs version 33).")
		return
	_request("_plasmallm/list_files", {"path": _abs(path), "recursive": recursive}, func(r: Dictionary, err):
		done.call(r.get("entries", []) if err == null else [], _err_text(err)))

# done(bytes: PackedByteArray, err): the whole file, fetched in parts of 1 MB (so chat messages
# don't wait behind a big file); starts again if the file changes on the way.
func get_file(path: String, done: Callable, _tries := 0) -> void:
	if _proto < 33 or state not in ["ready", "busy"]:
		done.call(PackedByteArray(), "Plasma LLM on your computer can't send files yet (it needs version 33).")
		return
	var got := PackedByteArray()
	var seen := [""]
	var step := func(step_fn: Callable) -> void:
		_request("_plasmallm/get_file", {"path": _abs(path), "offset": got.size(), "length": PART}, func(r: Dictionary, err):
			if err != null:
				done.call(PackedByteArray(), _err_text(err))
				return
			var mod := str(r.get("modified", ""))
			if seen[0] != "" and mod != seen[0]:
				if _tries < 2:
					get_file(path, done, _tries + 1)  # changed while coming: again
				else:
					done.call(PackedByteArray(), "The file kept changing on the computer.")
				return
			seen[0] = mod
			var part := Marshalls.base64_to_raw(str(r.get("data", "")))
			got.append_array(part)
			if part.is_empty() or got.size() >= int(r.get("bytes", 0)):
				done.call(got, "")
			else:
				step_fn.call(step_fn))
	step.call(step)

# A file for the agent to look at, put in the character's folder over Tailscale, replacing the
# last one of that name (the map photos: one copy, not one per question). done(err: String).
func put_file(name: String, bytes: PackedByteArray, done: Callable) -> void:
	if _proto < 31 or state not in ["ready", "busy"]:
		done.call("Plasma LLM on your computer can't take files yet (it needs version 31).")
		return
	_request("_plasmallm/put_file", {"path": char_dir() + _sep + name, "data": Marshalls.raw_to_base64(bytes), "overwrite": true}, func(_r: Dictionary, err):
		done.call(_err_text(err)))

# ---------- the character's maps, the same on every device ----------
# Maps/<file>.jpg and Maps/maps.json in the character's folder (core/map_photo.gd sync_plan):
# this device sends what the list lacks, fetches what it lacks, then writes the merged list.
# done(sent: int, fetched: int, err: String).
var _syncing := false

func sync_maps(done: Callable = Callable()) -> void:
	var finish := func(s: int, f: int, e: String):
		_syncing = false
		if f > 0:
			desk.maps_synced.emit(f)
		if done.is_valid():
			done.call(s, f, e)
	if _proto < 33 or _cwd_now != char_dir() or state not in ["ready", "busy"]:
		if done.is_valid():
			done.call(0, 0, "Maps go to the computer once Plasma LLM there is version 33 or newer and the character has a folder.")
		return
	if _syncing:
		if done.is_valid():
			done.call(0, 0, "Already sending maps.")
		return
	_syncing = true
	# The list is small: one request. Missing (not_found) means no maps there yet; any other
	# error stops here, so a list that couldn't be read is never written over.
	_request("_plasmallm/get_file", {"path": _abs(MapCore.SYNC_LIST)}, func(r0: Dictionary, err0):
		if err0 != null and _err_reason(err0) != "not_found":
			finish.call(0, 0, _err_text(err0))
			return
		var remote = JSON.parse_string(Marshalls.base64_to_raw(str(r0.get("data", ""))).get_string_from_utf8()) if err0 == null else []
		if not (remote is Array):
			remote = []
		var local: Array = desk.ch.get("maps", []) if desk.ch.get("maps") is Array else []
		var plan := MapCore.sync_plan(local, remote, desk.ch.get("maps_removed", []) if desk.ch.get("maps_removed") is Array else [])
		for r in plan.update:
			MapCore.take_update(desk.ch, r)
		var failed := {}
		var counts := [0, 0]
		var jobs: Array = []
		for r in plan.send:
			jobs.append(["send", r])
		for r in plan.fetch:
			jobs.append(["fetch", r])
		# One file at a time, so chat messages slip in between.
		var next := func(next_fn: Callable) -> void:
			if jobs.is_empty():
				var list: Array = plan.list.filter(func(r): return not failed.has(MapCore.map_file(r)))
				if JSON.stringify(list) == JSON.stringify(remote):
					finish.call(counts[0], counts[1] + plan.update.size(), "")
					return
				var data := Marshalls.utf8_to_base64(JSON.stringify(list, "\t"))
				_request("_plasmallm/put_file", {"path": _abs(MapCore.SYNC_LIST), "data": data, "overwrite": true}, func(_r: Dictionary, e2):
					finish.call(counts[0], counts[1] + plan.update.size(), _err_text(e2)))
				return
			var job: Array = jobs.pop_front()
			var rec: Dictionary = job[1]
			var file := MapCore.map_file(rec)
			if job[0] == "send":
				var b2 := FileAccess.get_file_as_bytes(str(rec.get("map", "")))
				if b2.is_empty():
					failed[file] = true
					next_fn.call(next_fn)
					return
				_request("_plasmallm/put_file", {"path": _abs(MapCore.SYNC_DIR + _sep + file), "data": Marshalls.raw_to_base64(b2), "overwrite": true}, func(_r: Dictionary, e3):
					if e3 == null:
						counts[0] += 1
					else:
						failed[file] = true
					next_fn.call(next_fn))
			else:
				get_file(MapCore.SYNC_DIR + _sep + file, func(b3: PackedByteArray, e4: String):
					var dir := MapCore.maps_dir()
					var p := MapCore.received_path(dir, file)
					if e4 == "" and not b3.is_empty() and not FileAccess.file_exists(p):
						p = MapCore.write_received(dir, file, b3)  # the app's own folder when Documents won't take it
					if e4 == "" and not b3.is_empty() and p != "":
						MapCore.take_shared(desk.ch, rec, p)
						counts[1] += 1
					next_fn.call(next_fn))
		next.call(next))

func _abs(path: String) -> String:
	return char_dir() if path == "" else (path if path.begins_with("/") or path.begins_with("~") else char_dir() + _sep + path)

# error.data.plasmallm.reason ("not_found", "exists", …), or "".
static func _err_reason(err) -> String:
	var d = err.get("data") if err is Dictionary else null
	var pl = d.get("plasmallm") if d is Dictionary else null
	return str(pl.get("reason", "")) if pl is Dictionary else ""

static func _err_text(err) -> String:
	if err == null:
		return ""
	return str(err.get("message", err)) if err is Dictionary else str(err)

func _request(method: String, params: Dictionary, done: Callable) -> void:
	var id := _next
	_next += 1
	_pending[id] = done
	_send({"jsonrpc": "2.0", "id": id, "method": method, "params": params})

func _notify(method: String, params: Dictionary) -> void:
	_send({"jsonrpc": "2.0", "method": method, "params": params})

func _process(_d: float) -> void:
	if state == "off" and _retry_at > 0 and Time.get_ticks_msec() >= _retry_at:
		_retry_at = 0
		start()
	if _leaving > 0 and (_ws == null or Time.get_ticks_msec() > _leaving):
		_gone()
		return
	if _ws == null:
		return
	_ws.poll()
	match _ws.get_ready_state():
		WebSocketPeer.STATE_OPEN:
			while _outbox.size():
				_ws.send_text(JSON.stringify(_outbox.pop_front()))
			while _ws.get_available_packet_count() > 0:
				_inbox.append(_ws.get_packet().get_string_from_utf8())
		WebSocketPeer.STATE_CLOSED:
			var was := state
			_ws_code = _ws.get_close_code()
			_ws = null
			_keep_on(false)
			if was == "busy":
				desk.end_turn()
			if was in ["connecting", "ready", "busy"]:
				state = "off"
				_session = ""
				desk.set_status("Through my computer · disconnected (asks reconnect)")
			_pending.clear()
			_outbox.clear()
			_calls.clear()
			_chat_tools = false
			if was == "connecting":
				_retry_or_fail("Couldn't connect to your computer (code %d)." % _ws_code)
			return
	if _calls.size():
		_check_calls()
	# A few messages per frame, so a long history can't freeze the app.
	for i in mini(_inbox.size(), 20):
		_on_frame(_inbox.pop_front())

func _on_frame(line: String) -> void:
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
		if method == "session/request_permission":
			# Only this character's chat; another chat this connection hears of is left to the
			# laptop and other devices ("cancelled" is ignored by Plasma LLM).
			if str(params.get("sessionId", "")) != _session or _session == "":
				_send({"jsonrpc": "2.0", "id": msg.id, "result": {"outcome": {"outcome": "cancelled"}}})
			else:
				_send({"jsonrpc": "2.0", "id": msg.id, "result": _decide(params)})
		elif method == "mcp/message":
			_mcp(msg.id, params)
		else:
			_send({"jsonrpc": "2.0", "id": msg.id, "error": {"code": -32601, "message": "Not supported by this app"}})
		return
	if method == "session/update" and str(params.get("sessionId", _session)) == _session:
		var u: Dictionary = params.get("update", {})
		match str(u.get("sessionUpdate", "")):
			"agent_message_chunk":
				var c: Dictionary = u.get("content", {})
				if str(c.get("type", "")) == "text" and state == "busy":
					_chunk(str(c.get("text", "")))
			"tool_call":
				desk.set_status("Working… " + str(u.get("title", "")).substr(0, 40))
				var um = u.get("_meta", {})
				var ucc = um.get("claudeCode", {}) if um is Dictionary else {}
				if (ucc is Dictionary and str(ucc.get("toolName", "")) in ["WebFetch", "WebSearch"]) or str(u.get("kind", "")) == "fetch":
					desk.read_web = true  # its own web tools: the DM's `do` shows its plan after this
	elif method == "_plasmallm/turn" and str(params.get("sessionId", "")) == _session:
		_turn_running = str(params.get("state", "")) == "started"
	elif method == "$/cancel_request":
		var rid = params.get("requestId")
		for k in _calls.keys():
			if str(k) == str(rid):
				_calls.erase(k)
				_send({"jsonrpc": "2.0", "id": k, "error": {"code": -32800, "message": "Cancelled"}})
	elif method == "_plasmallm/state":
		if params.get("plan") is Dictionary:
			desk.set_plan(params.plan)
		if params.get("tabs") is Array:
			for tb in params.tabs:
				if tb is Dictionary and str(tb.get("sessionId", "")) == _session and _session != "":
					_chat_tools = tb.get("apps") is Array and "characters" in tb.apps
	elif method == "_plasmallm/model_switch" and str(params.get("sessionId", "")) == _session:
		_on_switch(params)

# ---------- this app's tools for the agent on the computer (protocol 34) ----------

const KIND := "characters"

func _tools_on() -> bool:
	return str(Prefs.value("relay_tools", "")) == "yes"

func _servers() -> Array:
	if _proto < 34 or not _tools_on() or Tools.is_reader(desk.ch):
		return []
	return [{"type": "acp", "name": "Character Companion", "serverId": Prefs.server_id(), "kind": KIND, "version": Tools.RELAY_TOOLS_VERSION}]

# Plasma LLM asks nothing, so the app asks once (the answer holds for every character).
func _ask_tools() -> void:
	if _proto < 34 or str(Prefs.value("relay_tools", "")) != "":
		return
	for m in desk.messages:
		if str(m.get("who", "")) == "consent" and not m.has("answer"):
			return
	if not desk.tools_answer.is_connected(_on_tools_answer):
		desk.tools_answer.connect(_on_tools_answer)
	desk.say("consent", "Let the agent on my computer use my characters? It could read the sheet, roll checks with your bonuses, and ask to make changes. You still say Yes or No to every change.")

func _on_tools_answer(yes: bool) -> void:
	Prefs.set_values({"relay_tools": "yes" if yes else "no"})
	if yes and _session != "" and _ws != null:
		# Declared now; a chat gets the tools when it starts, so the next fresh start has them.
		_request("session/resume", {"sessionId": _session, "cwd": _cwd(), "mcpServers": _servers(),
			"_meta": {"plasmallm": {"declareOnly": true}}}, func(_a: Dictionary, _e): pass)
		desk.say("note", "The agent gets the app's tools in its next chat: start fresh (in the chat's book menu) to give them to it now. You can change this in the agent settings.")
	elif not yes:
		desk.say("note", "The agent on your computer won't use the app's tools. It still gets the sheet with your messages. You can change this in the agent settings.")

# Whether a permission request is for one of this app's tools (Claude asks before an MCP tool).
# Only Claude's exact tool name counts, never the title (a command's title is the command itself:
# plasmaLLM's advice, 2026-12-06); without it the request is refused as before.
static func is_app_tool(params: Dictionary) -> bool:
	var tc: Dictionary = params.get("toolCall", {}) if params.get("toolCall") is Dictionary else {}
	var meta = tc.get("_meta", {})
	var cc = meta.get("claudeCode", {}) if meta is Dictionary else {}
	if not (cc is Dictionary):
		return false
	var n := str(cc.get("toolName", ""))
	var srv = cc.get("mcpServer")
	if srv is Dictionary and str(srv.get("name", KIND)) != KIND:
		return false
	return n.begins_with("mcp__%s__" % KIND) and Tools.RELAY_TOOLS.has(n.trim_prefix("mcp__%s__" % KIND))

func _mcp_answer(id, result: Dictionary) -> void:
	_send({"jsonrpc": "2.0", "id": id, "result": {"result": result}})

func _mcp(id, p: Dictionary) -> void:
	if str(p.get("serverId", "")) != Prefs.server_id() or not _tools_on():
		_send({"jsonrpc": "2.0", "id": id, "error": {"code": -33001,
			"message": "the player hasn't let the agent on the computer use Character Companion's tools (its agent settings)"}})
		return
	var inner: Dictionary = p.get("params", {}) if p.get("params") is Dictionary else {}
	match str(p.get("method", "")):
		"initialize":
			_mcp_answer(id, {"protocolVersion": str(inner.get("protocolVersion", "2025-06-18")), "capabilities": {"tools": {}},
				"serverInfo": {"name": "character-companion", "version": Tools.RELAY_TOOLS_VERSION}, "instructions": Tools.relay_readme(desk.ch)})
		"ping":
			_mcp_answer(id, {})
		"tools/list":
			_mcp_answer(id, {"tools": Tools.relay_list(desk.ch)})
		"tools/call":
			var name := str(inner.get("name", ""))
			var args: Dictionary = inner.get("arguments", {}) if inner.get("arguments") is Dictionary else {}
			var who := which_character(str(p.get("cwd", "")), base_dir(), char_dir(), _sep)
			if not Tools.RELAY_TOOLS.has(name):
				_mcp_answer(id, Tools.text("Character Companion has no tool " + name, true))
			elif who != "":
				_mcp_answer(id, Tools.text("Character Companion has %s open, and this chat is for another character (%s). Ask the player to open that character's Ask in the app." % [str(desk.ch.get("identity", {}).get("name", "another character")), who], true))
			else:
				_run_tool(id, name, args)
		_:
			_send({"jsonrpc": "2.0", "id": id, "result": {"error": {"code": -32601, "message": "Method not found"}}})

# "" when a chat in folder cwd is for the character open in the app (its folder, or the shared
# one, or none given); else the other character's folder name.
static func which_character(cwd: String, base: String, mine: String, sep := "/") -> String:
	var c := cwd.replace("\\", "/").trim_suffix("/")
	if c == "" or c == base.replace("\\", "/").trim_suffix("/") or c == mine.replace("\\", "/").trim_suffix("/"):
		return ""
	if c.begins_with(base.replace("\\", "/").trim_suffix("/") + "/"):
		return c.get_file()
	return ""  # a chat outside the characters' folders: the character open in the app

const CALL_WAIT_MS := 10 * 60 * 1000  # a change waits this long for the player's Yes or No

func _run_tool(id, name: String, args: Dictionary) -> void:
	var r: Dictionary = Tools.run(desk, name, args)
	if r.has("web"):
		_calls[id] = {}
		WebGet.run(self, r.web, func(answers: Array):
			if not _calls.has(id):
				return  # cancelled meanwhile
			var wr: Dictionary = Tools.web_result(desk, r.web, answers)
			if wr.has("wait"):
				_calls[id] = {"wait": wr.wait, "until": Time.get_ticks_msec() + CALL_WAIT_MS}
			else:
				_calls.erase(id)
				_mcp_answer(id, wr))
	elif r.has("wait"):
		_calls[id] = {"wait": r.wait, "until": Time.get_ticks_msec() + CALL_WAIT_MS}
	elif r.has("shot"):
		_mcp_answer(id, Tools.text("No screenshots through the computer.", true))
	else:
		_mcp_answer(id, r)

func _check_calls() -> void:
	for id in _calls.keys():
		var c: Dictionary = _calls[id]
		if not c.has("wait"):
			continue
		if desk.status(c.wait) != "pending" or Time.get_ticks_msec() > int(c.until):
			_calls.erase(id)
			_mcp_answer(id, Tools.outcome(desk, c.wait))

# ---------- which model thinks (the user's design, 2026-12-06) ----------
# "It's D&D stuff, not code": the app's chats start on Sonnet. With "Let the wizard choose its own
# thinking" on, a switch the agent suggests (protocol 30's card) is taken at once and the chat says
# so when it has happened; off, it's declined and the chat stays on Sonnet.

func _own_thinking() -> bool:
	return bool(Prefs.value("own_thinking", false))

# A new chat always starts on Sonnet; a chat picked up again goes back to it only when the wizard
# may not choose (with the switch on, its own choice stands).
# Sent before the chat's first question, so that one is answered by Sonnet too.
# Only Sonnet and Haiku (the user: "if a user needs Opus … it's not a D&D question"): a chat found on
# anything else goes back to Sonnet, even with the switch on.
func _start_on_sonnet(session: String, r: Dictionary, fresh: bool) -> void:
	var pick := sonnet_pick(r.get("configOptions", []), not fresh and _own_thinking())
	if pick.is_empty():
		return
	_request("session/set_config_option", {"sessionId": session, "configId": pick.id, "value": pick.value},
		func(_a: Dictionary, _e): pass)

# The model option's id and Sonnet's value in it, or {} when it's on Sonnet already (or has none).
static func sonnet_pick(opts, haiku_ok := false) -> Dictionary:
	if not (opts is Array):
		return {}
	for o in opts:
		if not (o is Dictionary) or str(o.get("category", "")) != "model":
			continue
		var choices: Array = []
		for c in o.get("options", []):
			if c is Dictionary and c.get("options") is Array:
				choices.append_array(c.options)  # grouped
			elif c is Dictionary:
				choices.append(c)
		var cur := str(o.get("currentValue", ""))
		var fams := [2, 1] if haiku_ok else [2]
		for c in choices:
			if str(c.get("value", "")) == cur and _family(str(c.get("name", "")) + " " + cur) in fams:
				return {}
		if _family(cur) in fams:
			return {}
		for c in choices:
			if _family(str(c.get("name", "")) + " " + str(c.get("value", ""))) == 2:
				return {"id": str(o.get("id", "")), "value": str(c.get("value", ""))}
	return {}

const _EFFORTS := ["low", "medium", "high", "xhigh", "max"]

# Haiku 1 < Sonnet 2 < Opus 3; 0 when none is named.
static func _family(s: String) -> int:
	s = s.to_lower()
	for i in 3:
		if ["haiku", "sonnet", "opus"][i] in s:
			return i + 1
	return 0

static func _effort(s: String) -> int:
	var at := s.to_lower().rsplit(" at ", true, 1)
	return _EFFORTS.find(at[1].strip_edges()) if at.size() == 2 else -1

# The chat's line once a switch has happened: up or down, by family, else by effort.
static func switch_note(p: Dictionary, name: String) -> String:
	var to := str(p.get("target", p.get("model", "")))
	var was := str(p.get("current", ""))
	var d := _family(to) - _family(was)
	if d == 0 and _family(to) != 0:
		d = _effort(to) - _effort(was)
	if d < 0:
		return "%s has opted for the efficient answer… (%s)" % [name, to]
	if d > 0:
		return "%s chose the intelligent answer… (%s)" % [name, to]
	return ""

func _on_switch(p: Dictionary) -> void:
	var key := str(p.get("key", ""))
	var st := str(p.get("state", ""))
	if key == "":
		return
	if st == "ask" and not _switches.has(key):
		# Sonnet or Haiku only; Opus, Fable or anything unnamed is turned down.
		var choice := "now" if _own_thinking() and _family(str(p.get("model", p.get("target", "")))) in [1, 2] else "keep"
		_switches[key] = choice
		# not_pending: answered on the laptop or in DroidACP first; nothing to do.
		_request("_plasmallm/model_switch_answer", {"sessionId": _session, "key": key, "choice": choice},
			func(_a: Dictionary, _e): pass)
	elif st in ["compacting", "waiting", "switching"] and not _switches.has(key):
		_switches[key] = "elsewhere"
	elif st == "done" and _switches.has(key):
		_switches.erase(key)
		var line := switch_note(p, Memory.name_of(desk.ch))
		if line != "":
			desk.say("note", line)
	elif st in ["kept", "replaced", "failed"]:
		_switches.erase(key)

# A request to act on the computer: reading or writing inside ~/CharacterCompanion/ is allowed,
# everything else refused.
func _decide(params: Dictionary) -> Dictionary:
	if inside(params, base_dir(), _sep) or web_ok(params, bool(Prefs.value("internet", true))) \
			or (_tools_on() and is_app_tool(params)):
		return _allow(params)
	return _refuse(params)

# Claude's WebFetch and WebSearch (kind "fetch") when the internet switch is on, never to this
# computer or the home network (the same check as the app's own web_fetch).
static func web_ok(params: Dictionary, internet: bool) -> bool:
	var tc: Dictionary = params.get("toolCall", {}) if params.get("toolCall") is Dictionary else {}
	if not internet or str(tc.get("kind", "")) != "fetch":
		return false
	var ri = tc.get("rawInput", {})
	var url := str(ri.get("url", "")) if ri is Dictionary else ""
	return url == "" or Web.refuse(url) == ""

# Whether a permission request only reads or edits files inside base (no commands, no "..").
static func inside(params: Dictionary, base: String, sep := "/") -> bool:
	var tc: Dictionary = params.get("toolCall", {}) if params.get("toolCall") is Dictionary else {}
	if not (str(tc.get("kind", "")) in ["edit", "read"]) or base.split(sep, false).size() < 3:
		return false
	var paths := []
	for l in tc.get("locations", []) if tc.get("locations") is Array else []:
		if l is Dictionary and l.has("path"):
			paths.append(str(l.path))
	var ri = tc.get("rawInput", {})
	if ri is Dictionary:
		for k in ["file_path", "path", "notebook_path"]:
			if ri.has(k):
				paths.append(str(ri[k]))
	if paths.is_empty():
		return false
	var b := base.replace("\\", "/") + "/"
	for p in paths:
		var q: String = str(p).replace("\\", "/")
		if not q.begins_with(b) or q.contains("/../") or q.ends_with("/.."):
			return false
	return true

static func _allow(params: Dictionary) -> Dictionary:
	for o in params.get("options", []):
		if str(o.get("kind", "")) == "allow_once":
			return {"outcome": {"outcome": "selected", "optionId": o.optionId}}
	return _refuse(params)

# Nothing else on the computer is done on this app's say-so. Plasma LLM takes the first answer from
# the computer or any device (companion-protocol.md, permissions), so this refusal also beats the
# laptop. That's on purpose: the character chat only answers, and answering "cancelled" instead
# would leave the phone's turn waiting on a laptop nobody may be at.
static func _refuse(params: Dictionary) -> Dictionary:
	for o in params.get("options", []):
		if str(o.get("kind", "")) in ["reject_once", "reject_always"]:
			return {"outcome": {"outcome": "selected", "optionId": o.optionId}}
	return {"outcome": {"outcome": "cancelled"}}
