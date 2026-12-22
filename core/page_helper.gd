# One wizard for every page read (core/page_reader.gd), for an agent on a computer. Each question used to start
# an agent and a tab of its own in Plasma LLM, and none was closed: a list of species left 51 of them, 12 GB,
# and each took longer to start than the last (the user, 2026-12-22: "can we use one helper agent … and after
# each 5 readings, the agent clear itself?"). So the chat goes on from one page to the next, starts afresh after
# MOST of them (a page needs nothing of the last ones, and a full chat is slower and costs more), and is closed
# once nobody has asked for a while, or the window it read for is gone.
# An API key (Gemini) has no agent to start, and sends its whole chat with every question: page_reader.gd gives
# it an empty one each time.
extends Node

const Prefs := preload("res://core/agent_prefs.gd")
const Memory := preload("res://core/agent_memory.gd")

const KINDS := ["relay", "claude", "acp"]
const MOST := 5
static var idle_ms := 2 * 60 * 1000

var desk
var link: Node
var _kind := ""
var _turns := 0
var _busy := false
var _since := 0  # the last answer (ticks)
var _for: Node  # what it read for last

static func of(tree: SceneTree) -> Node:
	var h := tree.root.get_node_or_null("PageHelper")
	if h == null:
		h = load("res://core/page_helper.gd").new()
		h.name = "PageHelper"
		tree.root.add_child(h)
	return h

# Ready for one more question from this window; false when no wizard can start (core/agent_link.gd why_not).
func take(ch: Dictionary, window: Node) -> bool:
	var kind := str(Prefs.value("kind", "none"))
	# Claude here on the computer gets its instructions only when its chat starts.
	if _busy or not is_instance_valid(link) or link.is_queued_for_deletion() or str(link.state) == "failed" or kind != _kind or (kind == "claude" and desk.ch.brief != ch.brief):
		drop()
	if link == null:
		if kind != "relay":  # a tab left open by an app that was closed is used again (core/plasma_link.gd)
			_forget()
		desk = load("res://core/agent_desk.gd").new()
		desk.ch = ch
		link = load("res://core/agent_link.gd").for_desk(desk, get_tree())
		if link == null:
			desk = null
			return false
		_kind = kind
		_turns = 0
	elif _turns >= MOST or desk.ch.brief != ch.brief:
		desk.ch.brief = ch.brief
		_turns = 0
		desk.messages.clear()
		if kind != "relay" or str(link.state) == "ready":  # not connected: it starts a fresh one when it is
			link.fresh()
	_turns += 1
	_busy = true
	_for = window
	return true

# Answered: the next question can come.
func done() -> void:
	_busy = false
	_since = Time.get_ticks_msec()

# The chat is over: stopped, or not needed any more. Nothing of the pages stays.
func drop() -> void:
	var l := link
	link = null
	desk = null
	_busy = false
	if not is_instance_valid(l):
		return
	l.name = "Done"  # the next one starts its own
	_forget()
	if l.has_method("leave"):
		l.leave()
		return
	if l.has_method("cancel"):
		l.cancel()
	l.stop()
	l.queue_free()

func _process(_d: float) -> void:
	if link != null and not _busy and (Time.get_ticks_msec() - _since > idle_ms or not is_instance_valid(_for) or not _for.is_inside_tree()):
		drop()

static func _forget() -> void:
	load("res://core/page_reader.gd").forget()
