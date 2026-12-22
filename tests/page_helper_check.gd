# One wizard for every page read (core/page_helper.gd, core/page_reader.gd, core/plasma_link.gd leave), against
# a stand-in Plasma LLM that keeps tabs as the real one does (docs/companion-protocol.md, versions 15 to 32): a
# list of 51 species left 51 agents running on the user's computer (2026-12-22).
# Through tests/all.sh (page_helper), which gives it a HOME and an agent.cfg of its own.
extends SceneTree
const Reader := preload("res://core/page_reader.gd")
const Helper := preload("res://core/page_helper.gd")
const Prefs := preload("res://core/agent_prefs.gd")
const AgentLink := preload("res://core/agent_link.gd")
const U := preload("res://core/util.gd")

var fails := 0
var srv := TCPServer.new()
var seen := 0  # connections taken: a link asks two things over http, then opens its socket
var socks := []  # [{ws, tab}]
var tabs := {}  # the reader's, open now: tab id → its chat
var front := "the user's chat"  # the tab in front on the laptop: a device that just connected follows that one
var opened := 0
var most := 0  # tabs open at once, at the most
var chats := 0
var prompts := []  # [chat, text]
var held := false  # the wizard is still thinking
var elsewhere := false  # a fresh chat gets another tab: its own is busy
var said := "{}"

func ok(what: String, good: bool, got = null) -> void:
	if not good:
		fails += 1
		print("FAIL ", what, "  got: ", got)

func _initialize() -> void:
	_run.call_deferred()

# ---------- the stand-in ----------

func _process(_d: float) -> bool:
	while srv.is_connection_available():
		var c := srv.take_connection()
		seen += 1
		if seen % 3 == 0:
			var ws := WebSocketPeer.new()
			ws.accept_stream(c)
			socks.append({"ws": ws, "tab": "front"})
		else:
			_http(c)
	for s in socks.duplicate():
		s.ws.poll()
		while s.ws.get_available_packet_count() > 0:
			_on(s, JSON.parse_string(s.ws.get_packet().get_string_from_utf8()))
		if s.ws.get_ready_state() == WebSocketPeer.STATE_CLOSED:
			socks.erase(s)
	most = maxi(most, tabs.size())
	return false

func _http(c: StreamPeerTCP) -> void:
	var got := ""
	while not got.contains("\r\n\r\n"):
		await process_frame
		c.poll()
		if c.get_available_bytes() > 0:
			got += c.get_data(c.get_available_bytes())[1].get_string_from_utf8()
	var body := JSON.stringify({"home": "/home/someone", "separator": "/"})
	c.put_data(("HTTP/1.1 200 OK\r\nContent-Type: application/json\r\nContent-Length: %d\r\nConnection: close\r\n\r\n%s" % [body.length(), body]).to_utf8_buffer())
	for i in 5:
		await process_frame
	c.disconnect_from_host()

func _say(s: Dictionary, m: Dictionary) -> void:
	m["jsonrpc"] = "2.0"
	s.ws.send_text(JSON.stringify(m))

func _on(s: Dictionary, m: Dictionary) -> void:
	var p: Dictionary = m.get("params", {})
	var answer := func(r: Dictionary): _say(s, {"id": m.id, "result": r})
	match str(m.method):
		"initialize":
			answer.call({"_meta": {"plasmallm": {"protocol": 34}}})
		"session/new":
			chats += 1
			var same: bool = U.dg(U.dg(p, "_meta"), "plasmallm").get("sameTab", false)
			if s.tab == "front" and same:
				front = "gone"
			var fresh_tab: bool = not tabs.has(s.tab) or elsewhere
			if fresh_tab:
				opened += 1
				s.tab = "tab-%d" % opened
			tabs[s.tab] = "chat-%d" % chats
			answer.call({"sessionId": tabs[s.tab], "_meta": {"plasmallm": {"tabId": s.tab}.merged({"newTab": true} if fresh_tab else {})}})
		"session/resume":
			var at = tabs.find_key(p.sessionId)
			var gone: bool = at == null
			if gone:
				opened += 1
				at = "tab-%d" % opened
				tabs[at] = p.sessionId
			s.tab = at
			answer.call({"_meta": {"plasmallm": {"tabId": at}.merged({"newTab": true} if gone else {})}})
		"session/prompt":
			prompts.append([p.sessionId, str(p.prompt[0].text)])
			ok("asked in a chat that's open", p.sessionId in tabs.values(), p.sessionId)
			_say(s, {"method": "_plasmallm/turn", "params": {"sessionId": p.sessionId, "state": "started"}})
			_answer(s, m, p)
		"_plasmallm/close_tab":
			tabs.erase(p.tabId)
			answer.call({})
		_:
			if m.has("id"):
				answer.call({})

func _answer(s: Dictionary, m: Dictionary, p: Dictionary) -> void:
	await _wait(2)
	while held:
		await process_frame
	if s.ws.get_ready_state() != WebSocketPeer.STATE_OPEN:
		return
	_say(s, {"method": "session/update", "params": {"sessionId": p.sessionId, "update": {"sessionUpdate": "agent_message_chunk", "content": {"type": "text", "text": said}}}})
	_say(s, {"id": m.id, "result": {"stopReason": "end_turn"}})
	_say(s, {"method": "_plasmallm/turn", "params": {"sessionId": p.sessionId, "state": "ended"}})

# ---------- the checks ----------

func _wait(n := 4) -> void:
	for i in n:
		await process_frame

func _until(good: Callable) -> bool:
	var t0 := Time.get_ticks_msec()
	while not good.call() and Time.get_ticks_msec() - t0 < 8000:
		await process_frame
	return good.call()

func _read(window: Node, brief: String, question: String) -> Dictionary:
	var got := []
	Reader.ask(window, brief, question, func(r): got.append(r))
	await _until(func(): return got.size() > 0)
	return got[0] if got.size() else {}

func _window() -> Control:
	var w := Control.new()
	root.add_child(w)
	return w

func _links() -> int:
	return root.get_children().filter(func(n): return n is Node and n.has_method("leave") and not n.is_queued_for_deletion()).size()

func _left() -> bool:
	return DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(OS.get_environment("CC_AGENT_FILES").path_join("page-reader")))

func _run() -> void:
	var port := 0
	for p in range(38251, 38290):
		if srv.listen(p, "127.0.0.1") == OK:
			port = p
			break
	Prefs.set_values({"kind": "relay", "relay_host": "127.0.0.1:%d" % port})
	var w := _window()
	# Twelve pages, one after another.
	for i in 12:
		said = "{\"n\": %d}" % i
		var r := await _read(w, "BRIEF", "PAGE %d." % i)
		ok("page %d is answered, by its own answer" % i, r.get("ok", false) and r.text == said, r)
	ok("one agent for all twelve", opened == 1 and most == 1 and socks.size() == 1 and _links() == 1, [opened, most, socks.size(), _links()])
	ok("a fresh chat after every five", prompts.map(func(p): return p[0]) == ["chat-1", "chat-1", "chat-1", "chat-1", "chat-1", "chat-2", "chat-2", "chat-2", "chat-2", "chat-2", "chat-3", "chat-3"], prompts.map(func(p): return p[0]))
	ok("each chat is told what to do, once", range(12).filter(func(i): return prompts[i][1].contains("BRIEF")) == [0, 5, 10] and prompts[1][1] == "PAGE 1.", range(12).filter(func(i): return prompts[i][1].contains("BRIEF")))
	# Another kind of thing to read: told so in a fresh chat, in the same tab.
	await _read(w, "OTHER WORDS", "PAGE x.")
	ok("other instructions: a fresh chat in the same tab", opened == 1 and prompts[-1][0] == "chat-4" and prompts[-1][1].contains("OTHER WORDS") and not prompts[-1][1].contains("BRIEF"), prompts[-1])
	# The connection goes for a moment (the phone slept): the same tab again.
	socks[0].ws.close()
	await _until(func(): return socks.is_empty())
	await _wait(6)
	var r2 := await _read(w, "OTHER WORDS", "PAGE y.")
	ok("the connection was lost: the same tab, a chat of its own", r2.get("ok", false) and opened == 1 and tabs.size() == 1 and prompts[-1][0] == "chat-5" and prompts[-1][1].contains("OTHER WORDS"), [r2, opened, tabs, prompts[-1]])
	# The app was closed without a word: its tab is used again, not left behind.
	for n in root.get_children():
		if n.name == "PageHelper" or n.has_method("leave"):
			n.free()
	await _until(func(): return socks.is_empty())
	ok("the tab is still there, as after a crash", tabs.size() == 1)
	r2 = await _read(w, "BRIEF", "PAGE z.")
	ok("the next time: that tab again", r2.get("ok", false) and opened == 1 and tabs.size() == 1, [r2, opened, tabs])
	# Its fresh chat lands in another tab: the first is closed.
	elsewhere = true
	await _read(w, "NEW WORDS", "PAGE a.")
	elsewhere = false
	await _until(func(): return tabs.size() == 1)
	ok("a fresh chat in another tab: the old one is closed", opened == 2 and tabs.keys() == ["tab-2"], tabs)
	# The window is closed: so is the tab.
	w.free()
	await _until(func(): return _links() == 0 and socks.is_empty())
	ok("the window is gone: its tab and its agent too", tabs.is_empty() and _links() == 0 and socks.is_empty() and not _left(), [tabs, _links(), _left()])
	# Nobody asks for a while.
	w = _window()
	await _read(w, "BRIEF", "PAGE b.")
	await _wait(20)
	ok("just read: it stays for the next page", tabs.size() == 1)
	Helper.idle_ms = 100
	await _until(func(): return tabs.is_empty() and _links() == 0)
	ok("nobody asks for a while: closed", tabs.is_empty() and _links() == 0 and not _left(), [tabs, _links(), _left()])
	Helper.idle_ms = 120000
	# Stopped while it's read, and asked again.
	held = true
	most = 0
	var got := []
	var asking = Reader.ask(w, "BRIEF", "PAGE c.", func(x): got.append(x))
	var n0 := prompts.size()
	await _until(func(): return prompts.size() > n0)
	asking.cancel()
	await _until(func(): return tabs.is_empty())
	held = false
	ok("stopped: no answer, its tab closed", got.is_empty() and tabs.is_empty(), [got, tabs])
	said = "{\"after\": 1}"
	r2 = await _read(w, "BRIEF", "PAGE d.")
	ok("asked again after that: a new one, its own answer", r2.get("text", "") == said and tabs.size() == 1 and _links() == 1, [r2, tabs])
	# Stopped before its tab was even there.
	AgentLink.reset_all(self)
	await _until(func(): return tabs.is_empty() and _links() == 0)
	ok("other settings: closed", tabs.is_empty() and _links() == 0, [tabs, _links()])
	asking = Reader.ask(w, "BRIEF", "PAGE e.", func(x): got.append(x))
	await _until(func(): return socks.size() == 1)
	asking.cancel()
	await _until(func(): return _links() == 0 and tabs.is_empty())
	await _wait(20)
	ok("stopped while it opens: nothing left", tabs.is_empty() and _links() == 0 and got.is_empty() and socks.is_empty(), [tabs, _links(), socks.size()])
	# The settings change in the middle of a page: it says so.
	held = true
	Reader.ask(w, "BRIEF", "PAGE f.", func(x): got.append(x))
	n0 = prompts.size()
	await _until(func(): return prompts.size() > n0)
	AgentLink.reset_all(self)
	await _until(func(): return got.size() > 0)
	held = false
	ok("…in the middle of a page: said, not waited for", got.size() == 1 and not got[0].ok and str(got[0].why).contains("Try again"), got)
	await _until(func(): return tabs.is_empty() and _links() == 0)
	ok("the tab the user has in front keeps its chat", front == "the user's chat", front)
	ok("at the end nothing is open", tabs.is_empty() and _links() == 0 and not _left(), [tabs, _links(), _left()])
	srv.stop()
	print("page_helper: ", "all passed" if fails == 0 else "%d failed" % fails)
	quit(1 if fails else 0)
