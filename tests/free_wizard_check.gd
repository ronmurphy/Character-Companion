# The free ways to a wizard (the user's pick C, 2026-12-08): Google Gemini and OpenRouter.
# Keys are told apart, shown masked, and kept per provider; the PKCE challenge is right; the
# log-in's return to this device gets the code, buys the key (from a stand-in for OpenRouter,
# here on 127.0.0.1) and saves it; an icon request or a refusal are handled. In Ask with no wizard
# the two buttons show (with Other ways), OpenRouter's sheet opens over it, Gemini's page offers a
# key found on the clipboard, and once a key is in use the chat is ready. The settings have the
# free card on top, lit while one is in use, and the paid key option apart. No browser opens
# (FreeKeys.opened), and the settings are the check's own (CC_AGENT_CFG).
#   CC_AGENT_CFG=DIR/agent.cfg CC_AGENT_FILES=DIR/agent_files godot --headless --path app -s res://tests/free_wizard_check.gd
extends SceneTree

const K := preload("res://ui/kit.gd")
const Prefs := preload("res://core/agent_prefs.gd")
const FreeKeys := preload("res://core/free_keys.gd")
const FreeWizard := preload("res://ui/free_wizard.gd")
const AskChat := preload("res://ui/ask_chat.gd")
const AgentSetup := preload("res://ui/agent_setup.gd")
const AgentLink := preload("res://core/agent_link.gd")
const Themes := preload("res://ui/themes.gd")
const Api := preload("res://core/api_link.gd")

const GKEY := "AIzaSyD3m0-k3y_f0r_t3st1ng_0nly_abcdk3Qf"
const NEWKEY := "AQ.Ab8RN6Kq_t3st-k3y.f0r1Ch3ck1ngZz9"
const OKEY := "sk-or-v1-0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcd"

var fails := 0

# A stand-in host for Ask: shows cards over everything like the sheet does.
class Host extends Control:
	var shown: Array = []
	func ask_present(content: Control) -> Control:
		var dim := ColorRect.new()
		dim.add_child(content)
		add_child(dim)
		shown.append(dim)
		return dim
	func ask_max_h() -> float:
		return 600.0

func ok(what: String, good: bool, got = "") -> void:
	print(("PASS " if good else "FAIL ") + what + ("" if good else "  got: " + str(got)))
	if not good:
		fails += 1

func _initialize() -> void:
	_run.call_deferred()

func _frames(n := 3) -> void:
	for i in n:
		await process_frame

func _texts(n: Node) -> Array:
	return n.find_children("*", "Label", true, false).map(func(l): return l.text)

func _tap_text(n: Node, text: String) -> bool:
	var ls := n.find_children("*", "Label", true, false).filter(func(l): return l.text == text)
	if ls.is_empty():
		return false
	# The label and what holds it, up to its card: whichever listens for the tap gets it.
	var c: Node = ls[0]
	while c != null:
		for down in [true, false]:
			var ev := InputEventMouseButton.new()
			ev.button_index = MOUSE_BUTTON_LEFT
			ev.pressed = down
			ev.global_position = Vector2(4, 4)
			c.gui_input.emit(ev)
		if c is PanelContainer:
			break
		c = c.get_parent()
	return true

# A browser's request to the log-in's port: the reply's first line and body.
func _browser(port: int, path: String) -> String:
	var p := StreamPeerTCP.new()
	p.connect_to_host("127.0.0.1", port)
	var until := Time.get_ticks_msec() + 3000
	while p.get_status() == StreamPeerTCP.STATUS_CONNECTING and Time.get_ticks_msec() < until:
		p.poll()
		await process_frame
	p.put_data(("GET %s HTTP/1.1\r\nHost: localhost:%d\r\n\r\n" % [path, port]).to_utf8_buffer())
	var got := PackedByteArray()
	until = Time.get_ticks_msec() + 3000
	while Time.get_ticks_msec() < until:
		p.poll()
		if p.get_status() != StreamPeerTCP.STATUS_CONNECTED:
			break  # the app answered and hung up
		var n := p.get_available_bytes()
		if n > 0:
			got.append_array(p.get_data(n)[1])
		await process_frame
	return got.get_string_from_utf8()

# The stand-in for OpenRouter's key exchange: one POST, answered with a key.
var _fake := TCPServer.new()
var _fake_body := ""
func _fake_openrouter() -> void:
	var until := Time.get_ticks_msec() + 8000
	while not _fake.is_connection_available() and Time.get_ticks_msec() < until:
		await process_frame
	if not _fake.is_connection_available():
		return
	var p := _fake.take_connection()
	var buf := PackedByteArray()
	while Time.get_ticks_msec() < until:
		p.poll()
		var n := p.get_available_bytes()
		if n > 0:
			buf.append_array(p.get_data(n)[1])
		var s := buf.get_string_from_utf8()
		if s.contains("\r\n\r\n"):
			var head := s.get_slice("\r\n\r\n", 0)
			var len := 0
			for line in head.split("\r\n"):
				if line.to_lower().begins_with("content-length:"):
					len = int(line.get_slice(":", 1).strip_edges())
			var body := s.substr(s.find("\r\n\r\n") + 4)
			if body.to_utf8_buffer().size() >= len:
				_fake_body = body
				break
		await process_frame
	var reply := JSON.stringify({"key": OKEY, "user_id": "test"})
	p.put_data(("HTTP/1.1 200 OK\r\nContent-Type: application/json\r\nContent-Length: %d\r\nConnection: close\r\n\r\n%s" % [reply.length(), reply]).to_utf8_buffer())
	await _frames(5)
	p.disconnect_from_host()

func _run() -> void:
	if OS.get_environment("CC_AGENT_CFG") == "" or OS.get_environment("CC_AGENT_FILES") == "":
		print("FAIL set CC_AGENT_CFG and CC_AGENT_FILES, so this check keeps out of the app's own settings and chats")
		quit(1)
		return
	FreeKeys.opened = []
	if FileAccess.file_exists(Prefs.PATH):
		DirAccess.remove_absolute(Prefs.PATH)
	if FileAccess.file_exists(Prefs.KEY_PATH):
		DirAccess.remove_absolute(Prefs.KEY_PATH)
	ok("the check's own settings", Prefs.PATH == OS.get_environment("CC_AGENT_CFG") and not Prefs.KEY_PATH.begins_with("user://"), [Prefs.PATH, Prefs.KEY_PATH])

	# ---- keys ----
	ok("a Gemini key is told apart", FreeKeys.which(GKEY) == "gemini" and FreeKeys.which("  " + GKEY + "\n") == "gemini", FreeKeys.which(GKEY))
	ok("an OpenRouter key is told apart", FreeKeys.which(OKEY) == "openrouter", FreeKeys.which(OKEY))
	ok("other things aren't keys", ["", "hello", "AIza", "AIza has spaces in it and is long enough to pass", "sk-ant-api03-xyz", "https://aistudio.google.com/apikey"].all(func(x): return FreeKeys.which(x) == ""))
	ok("masked", FreeKeys.masked(GKEY) == "AIza··········k3Qf", FreeKeys.masked(GKEY))
	# Newer Google keys don't start AIza (the user's, 2026-12-08): anything key-shaped will do for Gemini.
	ok("a newer Google key is a Gemini key", FreeKeys.key_for(NEWKEY, "gemini") and FreeKeys.key_for(GKEY, "gemini") and FreeKeys.which(NEWKEY) == "")
	ok("…but not words, links, or an OpenRouter key", not ["hello there friend of mine", "abcdefghijklmnopqrstuvwxyz", "https://aistudio.google.com/apikey", OKEY, "short1"].any(func(x): return FreeKeys.key_for(x, "gemini")))
	ok("OpenRouter still wants sk-or-", FreeKeys.key_for(OKEY, "openrouter") and not FreeKeys.key_for(NEWKEY, "openrouter"))
	var pk := FreeKeys.pkce()
	var h := HashingContext.new()
	h.start(HashingContext.HASH_SHA256)
	h.update(pk.verifier.to_utf8_buffer())
	var want := Marshalls.raw_to_base64(h.finish()).replace("+", "-").replace("/", "_").replace("=", "")
	ok("PKCE: the challenge is the verifier's SHA-256, base64url", pk.challenge == want and pk.verifier.length() == 43 and not ("=" in pk.verifier + pk.challenge or "+" in pk.verifier or "/" in pk.verifier), pk)
	var url := FreeKeys.auth_url("http://localhost:4567/", pk.challenge)
	ok("the log-in address", url.begins_with("https://openrouter.ai/auth?callback_url=http%3A%2F%2Flocalhost%3A4567%2F&code_challenge=" + pk.challenge) and url.ends_with("&code_challenge_method=S256"), url)
	ok("Gemini's model: the latest alias when it's there", FreeKeys.pick_gemini_model({"models": [{"name": "models/gemini-3.8-flash", "supportedGenerationMethods": ["generateContent"]}, {"name": "models/gemini-flash-latest", "supportedGenerationMethods": ["generateContent"]}]}) == "gemini-flash-latest")
	ok("Gemini's model: else the newest plain Flash", FreeKeys.pick_gemini_model({"models": [{"name": "models/gemini-3.6-flash"}, {"name": "models/gemini-3.8-flash"}, {"name": "models/gemini-3.9-flash-lite"}, {"name": "models/gemini-4-hydrogen"}, {"name": "models/text-embedding-9", "supportedGenerationMethods": ["embedContent"]}]}) == "gemini-3.8-flash")
	ok("Gemini's model: nothing usable, the usual one", FreeKeys.pick_gemini_model(null) == "" and FreeKeys.pick_gemini_model({"models": []}) == "")

	# ---- each provider its own key ----
	Prefs.set_values({"kind": "api", "provider": "anthropic"})
	Prefs.set_api_key("sk-ant-test")
	FreeKeys.use_key("gemini", GKEY, "gemini-3.8-flash")
	var a := Prefs.get_all()
	ok("Gemini in use", a.kind == "api" and a.provider == "gemini" and a.has_key and Prefs.api_key() == GKEY and AgentLink.set_up(), a)
	ok("the paid key kept apart", Prefs.api_key("anthropic") == "sk-ant-test", Prefs.api_key("anthropic"))
	var tg := Prefs.api_target()
	ok("Gemini's address and model", tg.base == "https://generativelanguage.googleapis.com/v1beta/openai" and tg.model == "gemini-3.8-flash" and tg.key == GKEY, tg)
	ok("the summary", Prefs.summary() == "Google Gemini · gemini-3.8-flash", Prefs.summary())
	FreeKeys.use_key("gemini", GKEY)
	ok("Gemini's usual model", Prefs.api_target().model == "gemini-flash-latest", Prefs.api_target().model)
	ok("in use: Gemini, not OpenRouter", FreeKeys.in_use("gemini") and not FreeKeys.in_use("openrouter"))
	# A key file from before (one "key"): still the paid key's.
	var old := ConfigFile.new()
	old.set_value("agent", "key", "sk-old")
	old.save_encrypted_pass(Prefs.KEY_PATH, "character-companion:" + OS.get_unique_id())
	ok("a key from before is the paid one's", Prefs.api_key("anthropic") == "sk-old" and Prefs.api_key("openai") == "sk-old" and Prefs.api_key("gemini") == "", [Prefs.api_key("anthropic"), Prefs.api_key("gemini")])
	Prefs.set_api_key("", "anthropic")
	ok("removing the last key removes the file", not FileAccess.file_exists(Prefs.KEY_PATH))
	Prefs.set_values({"kind": "none", "provider": "anthropic", "model": ""})

	# ---- OpenRouter's log-in: back to this device ----
	ok("no log-in running", FreeKeys.login_running(self) == null)
	var n = FreeKeys.login(self)
	_fake.listen(0, "127.0.0.1")
	n.exchange_url = "http://127.0.0.1:%d/api/v1/auth/keys" % _fake.get_local_port()
	var lurl: String = n.begin()
	ok("the log-in listens on a port of its own", n.port > 0 and lurl.contains("localhost%3A" + str(n.port)) and FreeKeys.login_running(self) == n, lurl)
	var got_key := [""]
	n.done.connect(func(k): got_key[0] = k)
	var icon := await _browser(n.port, "/favicon.ico")
	ok("the browser's icon request: 404, still waiting", icon.begins_with("HTTP/1.1 404") and n.state == "waiting", icon.left(40))
	_fake_openrouter()
	var page := await _browser(n.port, "/?code=abc-123")
	ok("the browser's return: a page saying it worked", page.begins_with("HTTP/1.1 200") and page.contains("Logged in"), page.left(60))
	var until := Time.get_ticks_msec() + 8000
	while got_key[0] == "" and Time.get_ticks_msec() < until:
		await process_frame
	var sent = JSON.parse_string(_fake_body)
	ok("the code and the verifier went to OpenRouter", sent is Dictionary and sent.code == "abc-123" and sent.code_verifier == n.verifier and sent.code_challenge_method == "S256", _fake_body)
	ok("the key is saved: OpenRouter's free models", got_key[0] == OKEY and FreeKeys.in_use("openrouter") and Prefs.api_target().model == "openrouter/free" and Prefs.api_target().base == "https://openrouter.ai/api/v1", [got_key[0], Prefs.api_target()])
	ok("the port is shut", n.state == "done" and FreeKeys.login_running(self) == null)
	var lt := StreamPeerTCP.new()
	lt.connect_to_host("127.0.0.1", n.port)
	await _frames(10)
	lt.poll()
	ok("nothing listens there now", lt.get_status() != StreamPeerTCP.STATUS_CONNECTED, lt.get_status())
	# A refusal.
	var n2 = FreeKeys.login(self)
	var p2: int = 0
	n2.begin()
	p2 = n2.port
	var why := [""]
	n2.failed.connect(func(w): why[0] = w)
	var deny := await _browser(p2, "/?error=access_denied")
	ok("refused in the browser: said, and the log-in stops", deny.contains("access_denied") and why[0].contains("access_denied") and n2.state == "failed", [why[0], n2.state])
	n2.queue_free()
	_fake.stop()
	Prefs.set_values({"kind": "none", "provider": "anthropic", "model": ""})
	Prefs.set_api_key("", "openrouter")

	# ---- in Ask, with no wizard ----
	var t: Dictionary = Themes.get_theme("obsidian")
	var host := Host.new()
	host.size = Vector2(412, 900)
	root.add_child(host)
	var ch := {"id": "free-check", "identity": {"name": "Brakka Stonefist"}, "meta": {"rules": "2024"}}
	var chat = AskChat.new().setup(ch, t, host)
	host.add_child(chat)
	await _frames()
	var free: Node = chat._tail
	ok("Ask with no wizard: the free ways", free is FreeWizard, free)
	var words := _texts(chat)
	ok("…Gemini, OpenRouter, other ways, and what then", ["Google Gemini", "OpenRouter", "Other ways (a paid key, your computer) ›", "Then ask about Brakka, a rule or a spell, right here."].all(func(w): return w in words), words)
	ok("…saying it isn't set up", words.any(func(w): return w.begins_with("Your wizard isn't set up yet")), words)
	# OpenRouter: its sheet over Ask.
	_tap_text(chat, "OpenRouter")
	await _frames()
	ok("OpenRouter: its sheet", host.shown.size() == 1 and "Log in with OpenRouter" in _texts(host.shown[0]) and "HOW" in _texts(host.shown[0]), host.shown.size())
	ok("…no browser yet", FreeKeys.opened.is_empty(), FreeKeys.opened)
	free._check_clipboard()  # headless: no clipboard, nothing happens
	free.clipboard_seen(OKEY)
	await _frames()
	ok("…a key on the clipboard is offered", "Found a key on the clipboard" in _texts(host.shown[0]) and FreeKeys.masked(OKEY) in _texts(host.shown[0]), _texts(host.shown[0]))
	_tap_text(host.shown[0], "Log in with OpenRouter")
	await _frames()
	ok("…Log in opens OpenRouter in the browser", FreeKeys.opened.size() == 1 and str(FreeKeys.opened[0]).begins_with(FreeKeys.OR_AUTH) and FreeKeys.login_running(self) != null, FreeKeys.opened)
	ok("…and says it's waiting", _texts(host.shown[0]).any(func(w): return w.begins_with("Waiting for OpenRouter")), _texts(host.shown[0]))
	FreeKeys.login_running(self).stop()
	free._close_sheet()
	await _frames()
	ok("…the sheet closes", not is_instance_valid(host.shown[0]) or host.shown[0].is_queued_for_deletion())
	# Gemini: the key page, then a key on the clipboard.
	FreeKeys.opened.clear()
	_tap_text(chat, "Google Gemini")
	await _frames()
	ok("Gemini: Google's key page opens", FreeKeys.opened == [FreeKeys.GEMINI_KEYS], FreeKeys.opened)
	ok("…and the steps show", free.page == "gemini" and _texts(free).any(func(w): return w.begins_with("2  Tap Create API key")), _texts(free))
	free.clipboard_seen("some other text")
	await _frames()
	ok("…not a key: nothing offered", not ("Found a key on the clipboard" in _texts(free)))
	free.clipboard_seen(GKEY)
	await _frames()
	ok("…a key on the clipboard is offered", "Found a key on the clipboard" in _texts(free) and FreeKeys.masked(GKEY) in _texts(free), _texts(free))
	free._try("gemini", "not a key")
	await _frames()
	ok("…a wrong paste is said", _texts(free).any(func(w): return w.begins_with("That doesn't look like a key")), _texts(free))
	free._found.erase("gemini")
	free.clipboard_seen(NEWKEY)
	await _frames()
	ok("…a newer Google key on the clipboard is offered too", "Found a key on the clipboard" in _texts(free) and FreeKeys.masked(NEWKEY) in _texts(free), _texts(free))
	# The key in use (as after Google said yes): the chat is ready.
	FreeKeys.use_key("gemini", GKEY)
	free._finished("gemini")
	await _frames(5)
	ok("in use: the free ways go, the chat says so", not (chat._tail is FreeWizard) and desk_note(chat).contains("Google Gemini, free"), [chat._tail, desk_note(chat)])
	host.queue_free()
	await _frames()

	# ---- the settings: the free card on top ----
	var s = AgentSetup.new()
	s.t = t
	var shown := []
	s.present = func(c):
		var d := Control.new()
		d.add_child(c)
		root.add_child(d)
		shown.append(d)
		return d
	root.add_child(s)
	await _frames()
	var sw := _texts(s)
	ok("settings: the free card first, then the other ways", sw.find("Free, with an account of your own") >= 0 and sw.find("Free, with an account of your own") < sw.find("OTHER WAYS") and sw.find("OTHER WAYS") < sw.find("An API key"), sw)
	ok("…Gemini in use, its key masked", ("in use · " + FreeKeys.masked(GKEY)) in sw, sw)
	ok("…the paid key isn't lit, and its fields hidden", not sw.any(func(w): return w.begins_with("API key")) and not ("Anthropic (Claude)" in sw), sw)
	_tap_text(s, "OpenRouter")
	await _frames()
	ok("…OpenRouter's sheet over the settings", shown.size() == 1 and "Log in with OpenRouter" in _texts(shown[0]))
	for d in shown:
		d.queue_free()
	_tap_text(s, "An API key")
	await _frames()
	var a2 := Prefs.get_all()
	ok("…An API key: a paid one, the Gemini key kept", a2.kind == "api" and a2.provider == "anthropic" and Prefs.api_key("gemini") == GKEY and not a2.has_key, a2)
	ok("…its provider chips, without the free ones", "Anthropic (Claude)" in _texts(s) and _texts(s).count("Google Gemini") == 1, _texts(s))
	_tap_text(s, "Google Gemini")
	await _frames()
	ok("…Gemini again: its key from before offered, no browser", s._free.page == "gemini" and "Your key from before" in _texts(s) and FreeKeys.opened == [FreeKeys.GEMINI_KEYS], [s._free.page, FreeKeys.opened])
	s.queue_free()
	await _frames()

	# ---- the model chooser (the user's pick, 2026-12-08: A in the settings, D in Ask) ----
	Prefs.set_models("gemini", [])
	ok("chooser: no list yet, the three from Google's docs", Prefs.speeds("gemini").map(func(x): return x.model) == ["gemini-3.5-flash-lite", "gemini-flash-latest", "gemini-4-hydrogen"], Prefs.speeds("gemini"))
	Prefs.set_models("gemini", ["gemini-3.1-flash-lite", "gemini-3.9-flash-lite", "gemini-flash-latest", "gemini-3.8-flash"])
	ok("chooser: the newest stand-in for a gone model, one not there left out", Prefs.speeds("gemini").map(func(x): return x.model) == ["gemini-3.9-flash-lite", "gemini-flash-latest"], Prefs.speeds("gemini"))
	Prefs.set_models("gemini", ["gemini-flash-latest"])
	ok("chooser: one model, nothing to choose", Prefs.speeds("gemini").is_empty() and Prefs.speeds("openrouter").is_empty())
	var lst := {"models": [{"name": "models/gemini-3.5-flash-lite"}, {"name": "models/gemini-flash-latest"}, {"name": "models/gemini-4-hydrogen"}, {"name": "models/embed-9", "supportedGenerationMethods": ["embedContent"]}]}
	ok("a new key starts on the quickest, its list kept", FreeKeys._first_model(lst) == "gemini-3.5-flash-lite" and Prefs.models_known("gemini").size() == 3, Prefs.models_known("gemini"))
	FreeKeys.use_key("gemini", GKEY, "gemini-3.5-flash-lite")
	ok("in use: Quickest, said in Ask's status line", Prefs.speed_now().get("label", "") == "Quickest" and Api.ready_line() == "gemini-3.5-flash-lite · Quickest ▾", Api.ready_line())
	FreeKeys.use_key("gemini", GKEY, "gemini-2.0-own")
	ok("a model of its own: no speed, just its name", Prefs.speed_now().is_empty() and Api.ready_line() == "gemini-2.0-own · API key", Api.ready_line())
	var hist := [{"role": "user", "content": "Q1"}, {"role": "assistant", "content": null, "tool_calls": [{"id": "c1"}], "extra_content": {"google": {"thought_signature": "sig"}}},
		{"role": "tool", "tool_call_id": "c1", "content": "the table"}, {"role": "assistant", "content": "A1"}, {"role": "user", "content": "Q2"},
		{"role": "assistant", "content": [{"type": "thinking", "thinking": "hmm"}, {"type": "text", "text": "A2"}]}, {"role": "user", "content": [{"type": "tool_result", "tool_use_id": "t", "content": "r"}]}]
	ok("another model gets the words only", Api.plain(hist) == [{"role": "user", "content": "Q1"}, {"role": "assistant", "content": "A1"}, {"role": "user", "content": "Q2"}, {"role": "assistant", "content": "A2"}], Api.plain(hist))
	# A: under Gemini in the settings.
	FreeKeys.use_key("gemini", GKEY, "gemini-3.5-flash-lite")
	Prefs.set_models("gemini", ["gemini-3.5-flash-lite", "gemini-flash-latest", "gemini-4-hydrogen"])
	var s2 = AgentSetup.new()
	s2.t = t
	s2.present = func(c): return c
	root.add_child(s2)
	await _frames()
	var w2 := _texts(s2)
	ok("settings: the three under Gemini, Quickest said", ["MODEL", "Quickest", "Balanced", "Smartest", "Flash-Lite", "Gemini 4"].all(func(w): return w in w2) and w2.any(func(w): return w.begins_with("gemini-3.5-flash-lite: answers in seconds")), w2)
	_tap_text(s2, "Balanced")
	await _frames()
	ok("…Balanced tapped: in use, and said", Prefs.api_target().model == "gemini-flash-latest" and _texts(s2).any(func(w): return w.begins_with("gemini-flash-latest: more careful")), [Prefs.api_target().model, _texts(s2)])
	s2.queue_free()
	# D: a tap on the model's name in Ask.
	var host2 := Host.new()
	host2.size = Vector2(412, 900)
	root.add_child(host2)
	var chat2 = AskChat.new().setup({"id": "speed-check", "identity": {"name": "Wren"}, "meta": {"rules": "2024"}}, t, host2)
	host2.add_child(chat2)
	await _frames()
	chat2._speed_menu()
	await _frames()
	var w3 := _texts(chat2)
	ok("Ask: the model's name opens the three", "The wizard's model" in w3 and "⚡ Quickest" in w3 and "Flash · slower" in w3 and "Agent settings ›" in w3, w3)
	_tap_text(chat2, "⚡ Quickest")
	await _frames()
	ok("…Quickest tapped: in use, the menu shut, the chat told, the status changed", Prefs.api_target().model == "gemini-3.5-flash-lite" and not ("The wizard's model" in _texts(chat2))
		and desk_note(chat2).begins_with("The wizard is on gemini-3.5-flash-lite now (quickest)") and str(chat2.desk().status_text) == "gemini-3.5-flash-lite · Quickest ▾", [desk_note(chat2), chat2.desk().status_text])
	host2.queue_free()
	await _frames()

	FreeKeys.opened = null
	print("free wizard: %s" % ("ok" if fails == 0 else "%d failed" % fails))
	quit(1 if fails else 0)

func desk_note(chat) -> String:
	for m in chat.desk().messages:
		if m.who == "note":
			return str(m.text)
	return ""
