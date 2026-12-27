# Picks the agent link for the kind set in the agent settings (core/agent_prefs.gd):
# Claude Code or another ACP agent on this computer (core/acp_link.gd), or an API key
# (core/api_link.gd). Returns null when none can answer here, with why_not() saying why.
extends RefCounted

const Prefs := preload("res://core/agent_prefs.gd")
const Acp := preload("res://core/acp_link.gd")
const Api := preload("res://core/api_link.gd")
const Relay := preload("res://core/plasma_link.gd")

static func for_desk(desk, tree: SceneTree) -> Node:
	load("res://core/agent_journal.gd").hook(desk, tree)
	match str(Prefs.value("kind", "none")):
		"claude", "acp":
			return Acp.for_desk(desk, tree) if Acp.supported() else null
		"api":
			return Api.for_desk(desk, tree)
		"relay":
			return Relay.for_desk(desk, tree)
	return null

# The link already running for this desk, if any (for Stop), without starting one.
static func running(desk, tree: SceneTree) -> Node:
	for prefix in ["AgentLink_", "AgentApi_", "AgentRelay_"]:
		var n := tree.root.get_node_or_null(prefix + str(desk.ch.get("id", "x")).validate_node_name())
		if n != null:
			return n
	return null

# Whether an agent is set up that can answer here (the gear's dot and the Ask pill's dot).
static func set_up() -> bool:
	var a := Prefs.get_all()
	match str(a.kind):
		"claude": return Acp.supported()
		"acp": return Acp.supported() and str(a.acp_command).strip_edges() != ""
		"api": return bool(a.has_key)
		"relay": return str(a.relay_host).strip_edges() != ""
	return false

static func why_not() -> String:
	var kind := str(Prefs.value("kind", "none"))
	if kind in ["claude", "acp"] and not Acp.supported():
		return "That agent runs on a computer. On a phone or tablet, use an API key (agent settings: the gear on the character list)."
	return "No wizard is set up yet: pick a free one (Google Gemini or OpenRouter), or another way in the agent settings."

# After the settings change: stop every running link, so the next question uses the new setup.
static func reset_all(tree: SceneTree) -> void:
	var h := tree.root.get_node_or_null("PageHelper")  # core/page_helper.gd: it closes its tab too
	if h != null:
		h.drop()
	for n in tree.root.get_children():
		if str(n.name).begins_with("AgentLink_") or str(n.name).begins_with("AgentApi_") or str(n.name).begins_with("AgentRelay_"):
			n.stop()
			n.name = "Done"  # before the turn ends: a journal waiting for that goes to the new link, not to this one
			if n.desk != null and n.desk.busy:
				n.desk.end_turn()  # stopped in the middle of an answer: the chat isn't left "thinking"
			n.queue_free()

# The model chooser (ui/free_wizard.gd, ui/ask_chat.gd): this model from the next question on.
# The running links stop; the next one goes on with the same conversation (core/api_link.gd plain).
static func set_model(tree: SceneTree, model: String, desk = null) -> void:
	Prefs.set_values({"model": model})
	reset_all(tree)
	if desk != null:
		desk.ready_text = Api.ready_line()
		desk.set_status(desk.ready_text)
