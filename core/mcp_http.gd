# A tiny MCP server over HTTP (JSON replies, no streaming), on 127.0.0.1 only, for the agent this
# app starts. Every request must carry the random token the app gave the agent (Authorization:
# Bearer …), so other programs on the computer can't use it. Tools: core/agent_tools.gd.
# A propose_change call is held open until the player answers (or 45 seconds pass).
extends Node

const Tools := preload("res://core/agent_tools.gd")
const WebGet := preload("res://core/web_get.gd")
const WAIT_MS := 45000
const MAX_BODY := 1 << 20

var desk  # core/agent_desk.gd
var token := ""
var port := 0
var _server := TCPServer.new()
var _conns: Array = []  # {peer, buf: PackedByteArray, at}
var _waiting: Array = []  # {peer, id (JSON-RPC), proposal, until}

func start() -> bool:
	var c := Crypto.new()
	token = c.generate_random_bytes(24).hex_encode()
	if _server.listen(0, "127.0.0.1") != OK:
		return false
	port = _server.get_local_port()
	return true

func url() -> String:
	return "http://127.0.0.1:%d/mcp" % port

func _exit_tree() -> void:
	_server.stop()

func _process(_d: float) -> void:
	while _server.is_connection_available():
		_conns.append({"peer": _server.take_connection(), "buf": PackedByteArray(), "at": Time.get_ticks_msec()})
	for c in _conns.duplicate():
		var p: StreamPeerTCP = c.peer
		p.poll()
		if p.get_status() != StreamPeerTCP.STATUS_CONNECTED:
			_conns.erase(c)
			continue
		var n := p.get_available_bytes()
		if n > 0:
			var got: Array = p.get_partial_data(n)
			if got[0] == OK:
				c.buf.append_array(got[1])
		if c.buf.size() > MAX_BODY or Time.get_ticks_msec() - c.at > 30000:
			_reply(p, 413, "")
			_conns.erase(c)
			continue
		var req := _parse(c.buf)
		if req.is_empty():
			continue
		_conns.erase(c)
		_handle(p, req)
	for w in _waiting.duplicate():
		var st: String = desk.status(w.proposal)
		if st != "pending" or Time.get_ticks_msec() > w.until:
			_waiting.erase(w)
			_rpc_result(w.peer, w.id, Tools.outcome(desk, w.proposal))

# A complete HTTP request in buf: {method, path, headers, body}, or {} while more is coming.
static func _parse(buf: PackedByteArray) -> Dictionary:
	var text := buf.get_string_from_utf8()
	var end := text.find("\r\n\r\n")
	if end < 0:
		return {}
	var lines := text.substr(0, end).split("\r\n")
	var first := lines[0].split(" ")
	var headers := {}
	for i in range(1, lines.size()):
		var k := lines[i].find(":")
		if k > 0:
			headers[lines[i].substr(0, k).strip_edges().to_lower()] = lines[i].substr(k + 1).strip_edges()
	var head_bytes := text.substr(0, end + 4).to_utf8_buffer().size()
	var need := int(headers.get("content-length", "0"))
	if buf.size() - head_bytes < need:
		return {}
	var body := buf.slice(head_bytes, head_bytes + need).get_string_from_utf8()
	return {"method": first[0] if first.size() > 0 else "", "path": first[1] if first.size() > 1 else "", "headers": headers, "body": body}

func _handle(p: StreamPeerTCP, req: Dictionary) -> void:
	if req.headers.get("authorization", "") != "Bearer " + token:
		_reply(p, 401, "")
		return
	if req.method == "GET":
		_reply(p, 405, "")  # no server-to-client stream
		return
	if req.method == "DELETE":
		_reply(p, 200, "")
		return
	if req.method != "POST" or not str(req.path).begins_with("/mcp"):
		_reply(p, 404, "")
		return
	var msg = JSON.parse_string(req.body)
	if not (msg is Dictionary):
		_reply(p, 400, JSON.stringify({"jsonrpc": "2.0", "id": null, "error": {"code": -32700, "message": "Parse error"}}))
		return
	if not msg.has("id"):
		_reply(p, 202, "")  # a notification
		return
	var params: Dictionary = msg.get("params", {}) if msg.get("params") is Dictionary else {}
	match str(msg.get("method", "")):
		"initialize":
			_rpc_result(p, msg.id, {"protocolVersion": str(params.get("protocolVersion", "2025-06-18")),
				"capabilities": {"tools": {}}, "serverInfo": {"name": "character", "version": "1"}})
		"ping":
			_rpc_result(p, msg.id, {})
		"tools/list":
			_rpc_result(p, msg.id, {"tools": Tools.list_for(desk.ch)})
		"tools/call":
			var args: Dictionary = params.get("arguments", {}) if params.get("arguments") is Dictionary else {}
			var r: Dictionary = Tools.run(desk, str(params.get("name", "")), args)
			if r.has("shot"):
				_rpc_result(p, msg.id, Tools.screenshot_result(get_viewport()))
			elif r.has("web"):
				desk.set_status({"rules_lookup": "Looking in the SRD…", "web_search": "Searching the web…", "web_fetch": "Reading a page…"}.get(r.web.tool, "Working…"))
				var id = msg.id
				WebGet.run(self, r.web, func(answers: Array):
					var wr: Dictionary = Tools.web_result(desk, r.web, answers)
					if wr.has("wait"):  # set_portrait: now it waits for the player like a change
						_waiting.append({"peer": p, "id": id, "proposal": wr.wait, "until": Time.get_ticks_msec() + WAIT_MS})
					else:
						_rpc_result(p, id, wr))
			elif r.has("wait"):
				_waiting.append({"peer": p, "id": msg.id, "proposal": r.wait, "until": Time.get_ticks_msec() + WAIT_MS})
			else:
				_rpc_result(p, msg.id, r)
		_:
			_reply(p, 200, JSON.stringify({"jsonrpc": "2.0", "id": msg.id, "error": {"code": -32601, "message": "Method not found"}}))

func _rpc_result(p: StreamPeerTCP, id, result) -> void:
	_reply(p, 200, JSON.stringify({"jsonrpc": "2.0", "id": id, "result": result}))

static func _reply(p: StreamPeerTCP, code: int, body: String) -> void:
	var reason: String = {200: "OK", 202: "Accepted", 400: "Bad Request", 401: "Unauthorized", 404: "Not Found", 405: "Method Not Allowed", 413: "Too Large"}.get(code, "OK")
	var b := body.to_utf8_buffer()
	var head := "HTTP/1.1 %d %s\r\nContent-Type: application/json\r\nContent-Length: %d\r\nConnection: close\r\n\r\n" % [code, reason, b.size()]
	p.put_data(head.to_utf8_buffer())
	p.put_data(b)
	p.disconnect_from_host()
