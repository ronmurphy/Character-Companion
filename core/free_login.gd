# OpenRouter's log-in in the browser (core/free_keys.gd login): listens on this device only
# (127.0.0.1, and ::1 when there is one) on a port the system picks, for ten minutes; the browser
# comes back to http://localhost:<port>/?code=…; the code and the PKCE verifier buy the key, which
# is saved as the agent's (OpenRouter, free models). Signals: done(key) or failed(why).
extends Node

const FreeKeys := preload("res://core/free_keys.gd")

signal done(key: String)
signal failed(why: String)

var port := 0
var verifier := ""
var state := "off"  # off | waiting | buying | done | failed
var _servers: Array = []
var _peers: Array = []  # [{peer, buf}]
var _until := 0
var _http: HTTPRequest
# Tests: where the code is exchanged (the real one is OpenRouter's).
var exchange_url := FreeKeys.OR_EXCHANGE

# Starts listening; gives the address to open in the browser ("" if no port could be had).
func begin() -> String:
	var s4 := TCPServer.new()
	if s4.listen(0, "127.0.0.1") != OK:
		state = "failed"
		return ""
	port = s4.get_local_port()
	_servers = [s4]
	var s6 := TCPServer.new()
	if s6.listen(port, "::1") == OK:  # "localhost" may be ::1 to the browser
		_servers.append(s6)
	var p := FreeKeys.pkce()
	verifier = p.verifier
	_until = Time.get_ticks_msec() + FreeKeys.LOGIN_MS
	state = "waiting"
	return FreeKeys.auth_url("http://localhost:%d/" % port, p.challenge)

func waiting() -> bool:
	return state in ["waiting", "buying"]

func stop() -> void:
	for s in _servers:
		s.stop()
	_servers = []
	for p in _peers:
		p.peer.disconnect_from_host()
	_peers = []
	if is_instance_valid(_http):
		_http.cancel_request()
	if state in ["waiting", "buying"]:
		state = "off"

func _process(_dt: float) -> void:
	if state != "waiting":
		return
	if Time.get_ticks_msec() > _until:
		_fail("The log-in took more than ten minutes. Tap Log in again.")
		return
	for s in _servers:
		while s.is_connection_available():
			_peers.append({"peer": s.take_connection(), "buf": PackedByteArray(), "t": Time.get_ticks_msec()})
	for p in _peers.duplicate():
		var peer: StreamPeerTCP = p.peer
		peer.poll()
		if peer.get_status() != StreamPeerTCP.STATUS_CONNECTED or Time.get_ticks_msec() - int(p.t) > 15000:
			_peers.erase(p)
			continue
		var n := peer.get_available_bytes()
		if n > 0:
			var got: Array = peer.get_data(n)
			if got[0] == OK:
				p.buf.append_array(got[1])
		var text: String = p.buf.get_string_from_utf8()
		if text.contains("\r\n\r\n") or p.buf.size() > 16384:
			_peers.erase(p)
			_answer(peer, text)
			if state != "waiting":
				return

# One request from the browser: "GET /?code=… HTTP/1.1".
func _answer(peer: StreamPeerTCP, request: String) -> void:
	var target := request.get_slice("\r\n", 0).get_slice(" ", 1)
	var q := _query(target)
	if q.has("code") and q.code != "":
		_reply(peer, 200, "Logged in", "Your wizard is set up with OpenRouter. Go back to Character Companion.")
		_buy(q.code)
	elif q.has("error"):
		_reply(peer, 200, "Not logged in", "OpenRouter said: %s. Go back to Character Companion and try again." % q.error.xml_escape())
		_fail("OpenRouter said: " + q.error)
	else:
		_reply(peer, 404, "Not here", "")  # the browser asking for an icon

static func _query(target: String) -> Dictionary:
	var out := {}
	var qs := target.get_slice("?", 1) if target.contains("?") else ""
	for pair in qs.split("&", false):
		out[pair.get_slice("=", 0).uri_decode()] = pair.get_slice("=", 1).replace("+", " ").uri_decode() if pair.contains("=") else ""
	return out

func _reply(peer: StreamPeerTCP, code: int, title: String, msg: String) -> void:
	var body := "<!doctype html><meta charset=utf-8><meta name=viewport content='width=device-width'><title>%s</title><body style='font-family:sans-serif;background:#141a24;color:#e8e2d4;padding:2em;font-size:1.2em'><h2 style='color:#d9a94a'>%s</h2><p>%s</p></body>" % [title, title, msg]
	var raw := body.to_utf8_buffer()
	var head := "HTTP/1.1 %d %s\r\nContent-Type: text/html; charset=utf-8\r\nContent-Length: %d\r\nConnection: close\r\nCache-Control: no-store\r\n\r\n" % [code, "OK" if code == 200 else "Not Found", raw.size()]
	peer.put_data(head.to_utf8_buffer())
	peer.put_data(raw)
	peer.disconnect_from_host()

# The code and the verifier buy the key.
func _buy(code: String) -> void:
	state = "buying"
	for s in _servers:
		s.stop()
	_servers = []
	_http = HTTPRequest.new()
	_http.timeout = 30.0
	add_child(_http)
	_http.request_completed.connect(func(result: int, rc: int, _h, body: PackedByteArray):
		var d = JSON.parse_string(body.get_string_from_utf8())
		if result != HTTPRequest.RESULT_SUCCESS:
			_fail("Couldn't reach OpenRouter to finish the log-in (no internet?). Tap Log in again.")
		elif rc == 200 and d is Dictionary and str(d.get("key", "")) != "":
			FreeKeys.use_key("openrouter", str(d.key))
			state = "done"
			done.emit(str(d.key))
		else:
			var why := ""
			if d is Dictionary and d.get("error") is Dictionary:
				why = str(d.error.get("message", ""))
			_fail("OpenRouter didn't give a key (%d%s). Tap Log in again." % [rc, ": " + why if why != "" else ""]))
	var body := JSON.stringify({"code": code, "code_verifier": verifier, "code_challenge_method": "S256"})
	if _http.request(exchange_url, PackedStringArray(["Content-Type: application/json"]), HTTPClient.METHOD_POST, body) != OK:
		_fail("Couldn't reach OpenRouter to finish the log-in. Tap Log in again.")

func _fail(why: String) -> void:
	stop()
	state = "failed"
	failed.emit(why)

func _exit_tree() -> void:
	stop()
