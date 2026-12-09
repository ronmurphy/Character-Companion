# Fetches a web tool's addresses (core/agent_tools.gd web_job) at the same time, then calls
# done(answers) with [{code, body, url, type}] in the same order. Bodies are capped at 2 MB,
# each request at 20 seconds. Frees itself when finished.
extends Node

const MAX_BYTES := 2 * 1024 * 1024

var _answers: Array = []
var _left := 0
var _done: Callable

static func run(parent: Node, job: Dictionary, done: Callable) -> void:
	var g = load("res://core/web_get.gd").new()
	parent.add_child(g)
	g._start.call_deferred(job, done)  # HTTPRequest needs to be in the tree first

func _start(job: Dictionary, done: Callable) -> void:
	_done = done
	var urls: Array = job.get("urls", [])
	_answers.resize(urls.size())
	_left = urls.size()
	if _left == 0:
		_finish()
		return
	for i in urls.size():
		var r := HTTPRequest.new()
		r.timeout = 20.0
		r.body_size_limit = MAX_BYTES
		r.max_redirects = 5
		add_child(r)
		r.request_completed.connect(_got.bind(i, str(urls[i])))
		var err := r.request(str(urls[i]), PackedStringArray(job.get("headers", [])))
		if err != OK:
			_got(HTTPRequest.RESULT_CANT_CONNECT, 0, PackedStringArray(), PackedByteArray(), i, str(urls[i]))

func _got(result: int, code: int, headers: PackedStringArray, body: PackedByteArray, i: int, url: String) -> void:
	if _answers[i] != null:
		return
	var ty := ""
	for h in headers:
		if h.to_lower().begins_with("content-type:"):
			ty = h.substr(13).strip_edges()
	_answers[i] = {"code": code if result == HTTPRequest.RESULT_SUCCESS else 0, "body": body.get_string_from_utf8(), "bytes": body, "url": url, "type": ty}
	_left -= 1
	if _left <= 0:
		_finish()

func _finish() -> void:
	if _done.is_valid():
		_done.call(_answers)
	queue_free()
