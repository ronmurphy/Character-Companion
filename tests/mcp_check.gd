# Checks the MCP server (core/mcp_http.gd) over real HTTP: token, tools/list, tools/call, a
# propose_change held until a Yes. Run: godot --headless --path app -s res://tests/mcp_check.gd
extends SceneTree
const ImportDDB := preload("res://core/import_ddb.gd")
const AgentDesk := preload("res://core/agent_desk.gd")
const Mcp := preload("res://core/mcp_http.gd")

var fails := 0
func ok(label: String, cond: bool, got = "") -> void:
	print(("ok   " if cond else "FAIL ") + label + ("" if cond else "  got: " + str(got)))
	if not cond: fails += 1

func _initialize() -> void:
	_run.call_deferred()

func post(srv, body: Dictionary, token := "") -> Array:
	var h := HTTPRequest.new()
	root.add_child(h)
	h.request(srv.url(), ["Content-Type: application/json", "Authorization: Bearer " + (token if token != "" else srv.token)], HTTPClient.METHOD_POST, JSON.stringify(body))
	var r: Array = await h.request_completed
	h.queue_free()
	return [r[1], JSON.parse_string(r[3].get_string_from_utf8()) if r[3].size() else null]

func _run() -> void:
	var raw = JSON.parse_string(JSON.stringify(load("res://tests/test_char.gd").load_char("res://samples/sample.dndv.json")))
	var ch: Dictionary = raw
	ch["id"] = "mcp-check"
	var desk = AgentDesk.for_character(ch)
	var srv = Mcp.new()
	srv.desk = desk
	root.add_child(srv)
	ok("listens on a local port", srv.start() and srv.port > 0)
	var r := await post(srv, {"jsonrpc": "2.0", "id": 1, "method": "tools/list"}, "wrong")
	ok("a wrong token is refused", r[0] == 401, r[0])
	r = await post(srv, {"jsonrpc": "2.0", "id": 1, "method": "initialize", "params": {"protocolVersion": "2025-06-18"}})
	ok("initialize", r[0] == 200 and r[1].result.serverInfo.name == "character", r)
	r = await post(srv, {"jsonrpc": "2.0", "method": "notifications/initialized"})
	ok("notification → 202", r[0] == 202, r[0])
	r = await post(srv, {"jsonrpc": "2.0", "id": 2, "method": "tools/list"})
	ok("eighteen tools (change_status and fill_in_guide too)", r[1].result.tools.size() == 18, r[1].result.tools.map(func(x): return x.name))
	r = await post(srv, {"jsonrpc": "2.0", "id": 9, "method": "tools/call", "params": {"name": "web_fetch", "arguments": {"url": "http://127.0.0.1:1/mcp"}}})
	ok("web_fetch refuses this computer", r[1].result.get("isError", false), r)
	r = await post(srv, {"jsonrpc": "2.0", "id": 3, "method": "tools/call", "params": {"name": "sheet", "arguments": {}}})
	var txt: String = r[1].result.content[0].text
	print(txt.substr(0, 600))
	ok("sheet text has HP and AC", txt.contains("HP ") and txt.contains("AC "), txt.substr(0, 200))
	r = await post(srv, {"jsonrpc": "2.0", "id": 4, "method": "tools/call", "params": {"name": "roll", "arguments": {"expr": "2d6+3", "reason": "Test"}}})
	ok("roll", str(r[1].result.content[0].text).contains("2d6"), r)
	# A change: held until the player says Yes.
	var gp0 := int(ch.get("currency", {}).get("gp", 0))
	(func():
		await create_timer(0.5).timeout
		ok("the reply waits for the player", desk.pending().size() == 1)
		desk.answer(desk.pending()[0], true)).call()
	r = await post(srv, {"jsonrpc": "2.0", "id": 5, "method": "tools/call", "params": {"name": "propose_change", "arguments": {"ops": [{"op": "coins", "amount": 3, "coin": "gp", "pay": false}], "note": "Found coins"}}})
	ok("applied after Yes", str(r[1].result.content[0].text).begins_with("applied") and int(ch.currency.gp) == gp0 + 3, r)
	r = await post(srv, {"jsonrpc": "2.0", "id": 6, "method": "tools/call", "params": {"name": "propose_change", "arguments": {"ops": [{"op": "fly"}]}}})
	ok("a bad op is an error", r[1].result.get("isError", false), r)
	print("%s" % ("all passed" if fails == 0 else "%d failed" % fails))
	# The test character's agent folder (the chat log core/agent_desk.gd keeps).
	for tid in ["mcp-check"]:
		var dir := ProjectSettings.globalize_path("user://agent_files/" + tid)
		var da := DirAccess.open(dir)
		if da:
			da.include_hidden = true
			for f in da.get_files():
				DirAccess.remove_absolute(dir.path_join(f))
			DirAccess.remove_absolute(dir)
	quit(1 if fails else 0)
