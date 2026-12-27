# Reads a web page for a window: fetches it, and asks the wizard about it, with no character open (the
# creator's Follow a build and Add from rulebooks). The wizard gets no tools and no sheet here, only the
# brief and the page: its answer goes to the window, never into a chat.
#
#   fetch(parent, url, done)               done({ok, why, url, title, markdown})
#   ask(parent, brief, question, done)     done({ok, why, text}); → the asking, with cancel()
#   wait(desk, link, done)                 the same for a question put in a character's own chat; last: its last words
extends Node

const Web := preload("res://core/web.gd")
const WebGet := preload("res://core/web_get.gd")
const AgentLink := preload("res://core/agent_link.gd")
const Prefs := preload("res://core/agent_prefs.gd")
const Helper := preload("res://core/page_helper.gd")

const ID := "page-reader"
const LONGEST_MS := 4 * 60 * 1000
const CHAT_MS := 15 * 60 * 1000  # in a chat: signing in to the agent alone may take ten minutes (core/acp_link.gd)

var _desk
var _link: Node
var _helper: Node  # the one agent on a computer that reads every page; none with an API key
var _from := 0  # its messages before this question
var _done: Callable
var _until := 0
var _lent := false  # the chat is somebody else's: it stays when this has its answer

# ---------- the page ----------

# A link as someone pastes it: "tabletopbuilds.com/x" has no https.
static func tidy(url: String) -> String:
	url = url.strip_edges()
	if url != "" and not url.contains("://") and url.contains(".") and not url.contains(" "):
		url = "https://" + url
	return url

const BUSY := [429, 502, 503]
static var waits := [3.0, 8.0]  # a site that's busy is asked again after these seconds

static func fetch(parent: Node, url: String, done: Callable, tried := 0) -> void:
	var no := Web.refuse(url)
	if no != "":
		done.call({"ok": false, "why": no})
		return
	WebGet.run(parent, {"urls": [url], "headers": ["User-Agent: " + Web.UA, "Accept: text/html"]}, func(answers: Array):
		var a: Dictionary = answers[0]
		if int(a.code) in BUSY and tried < waits.size() and is_instance_valid(parent) and parent.is_inside_tree():
			parent.get_tree().create_timer(waits[tried]).timeout.connect(func():
				if is_instance_valid(parent):
					fetch(parent, url, done, tried + 1))
			return
		var why := ""
		if int(a.code) == 0:
			why = "The page didn't open. Is there internet here?"
		elif int(a.code) in BUSY:
			why = "The site is busy just now (%d). Try again in a minute." % int(a.code)
		elif int(a.code) in [401, 403]:
			why = "The site won't let the app read that page (%d). Open it in your browser instead." % int(a.code)
		elif int(a.code) != 200:
			why = "There's no page at that link (%d)." % int(a.code)
		elif not str(a.type).contains("html") and not str(a.type).contains("text/plain"):
			why = "That link isn't a web page the app can read."
		if why != "":
			done.call({"ok": false, "why": why})
			return
		var r := Web.html_to_markdown(str(a.body), url, 1000000)
		done.call({"ok": true, "why": "", "url": url, "title": r.title, "markdown": r.markdown, "html": str(a.body)}))

# ---------- the wizard ----------

static func ask(parent: Node, brief: String, question: String, done: Callable) -> Node:
	var r = load("res://core/page_reader.gd").new()
	parent.add_child(r)
	r._start(brief, question, done)
	return r

func _start(brief: String, question: String, done: Callable) -> void:
	_done = done
	var ch := {"id": ID, "kind": "reader", "brief": brief, "identity": {"name": "Page reader"}, "meta": {"rules": "2014"}}
	if str(Prefs.value("kind", "none")) in Helper.KINDS:
		_helper = Helper.of(get_tree())
		if _helper.take(ch, get_parent()):
			_desk = _helper.desk
			_link = _helper.link
	else:
		forget()  # a chat an app that was closed left behind
		_desk = load("res://core/agent_desk.gd").new()
		_desk.ch = ch
		_link = AgentLink.for_desk(_desk, get_tree())
	if _link == null:
		_desk = {}
		_end.call_deferred({"ok": false, "why": AgentLink.why_not()})
		return
	_hear(LONGEST_MS)
	_link.prompt(question)

# The answer to what's asked next in a chat (level up's wizard, a map's photo): call it just before link.prompt. A link
# that fails, is stopped or never answers says so here; those two waited for the turn's end alone, which never came, and
# took the chat's next answer for theirs (the audit for repeated code, 2026-12-26).
static func wait(desk, link: Node, done: Callable, longest_ms := CHAT_MS) -> Node:
	var r = load("res://core/page_reader.gd").new()
	r._lent = true
	r._desk = desk
	r._link = link
	r._done = done
	link.get_parent().add_child(r)
	r._hear(longest_ms)
	return r

func _hear(longest_ms: int) -> void:
	_from = _desk.messages.size()
	_until = Time.get_ticks_msec() + longest_ms
	_desk.turn_ended.connect(_turn_over)

func _turn_over() -> void:
	_over.call_deferred()

# A link that can't start says so in a note and never ends a turn.
func _process(_d: float) -> void:
	if _desk == null or _until == 0:
		return
	if not is_instance_valid(_link) or _link.is_queued_for_deletion():
		_end({"ok": false, "why": "The wizard was stopped. Try again."})
	elif str(_link.state) == "failed":
		_over()
	elif Time.get_ticks_msec() > _until:
		_end({"ok": false, "why": "The wizard took too long. Try again."})

func _over() -> void:
	if _desk == null:
		return
	var said := ""
	var last := ""
	var note := ""
	for m in _desk.messages.slice(_from):
		if str(m.who) == "agent":
			said += str(m.text) + "\n"
			last = str(m.text)
		elif str(m.who) == "note":
			note = str(m.text)
	_end({"ok": said.strip_edges() != "", "why": "" if said.strip_edges() != "" else (note if note != "" else "Nothing came back from the wizard. Try again."), "text": said.strip_edges(), "last": last.strip_edges()})

func cancel() -> void:
	_done = Callable()
	_end({})

func _end(r: Dictionary) -> void:
	if _desk == null:
		return
	if _desk is Object and _desk.turn_ended.is_connected(_turn_over):
		_desk.turn_ended.disconnect(_turn_over)
	_desk = null
	_let_go(r.get("ok", false))
	if _done.is_valid():
		_done.call(r)
	queue_free()

func _exit_tree() -> void:
	if _desk != null:  # the window closed meanwhile
		_desk = null
		_let_go()

# well: it answered, so the helper can take the next page. Stopped, too slow or broken: a new one then.
func _let_go(well := false) -> void:
	if _lent:
		_link = null
		return
	if _helper != null:
		if is_instance_valid(_helper) and _link != null and is_same(_helper.link, _link):
			if well:
				_helper.done()
			else:
				_helper.drop()
		_link = null
		return
	if is_instance_valid(_link):
		if _link.has_method("cancel"):
			_link.cancel()
		_link.stop()
		_link.queue_free()
		_link.name = "Done"  # the next one starts its own
	_link = null
	forget()

# Its chat is over: nothing of the page stays in the wizard's folder.
static func forget() -> void:
	var dir: String = load("res://core/agent_tools.gd").files_dir({"id": ID})
	var d := DirAccess.open(dir)
	if d != null:
		d.include_hidden = true  # the chat's are dot files
		for f in d.get_files():
			d.remove(f)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(dir))
