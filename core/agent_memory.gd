# What the agent keeps per character, in the character's own folder (user://agent_files/<id>/,
# the folder the `files` tool uses), for every kind of agent link alike:
#   .agent.cfg   its name (from the wizard pack, picked at random the first time, "Wizard" without one; the player can
#                change it), and each link's chat to resume: [chat] claude / acp / relay
#                (a sessionId, plus the computer for relay) and the sheet the agent saw last.
#   .chat.json   the API-key link's conversation (it has no session of its own), trimmed.
# Dot files: the agent's `files` tool neither lists nor opens them.
extends RefCounted

const Tools := preload("res://core/agent_tools.gd")
const Prefs := preload("res://core/agent_prefs.gd")

const CHAT_MAX := 60          # messages kept of an API conversation
const CHAT_BYTES := 400000    # and at most this much of it

static func _cfg_path(ch: Dictionary) -> String:
	return Tools.files_dir(ch).path_join(".agent.cfg")

static func _cfg(ch: Dictionary) -> ConfigFile:
	var cf := ConfigFile.new()
	cf.load(_cfg_path(ch))
	return cf

# ---------- the name ----------

static func name_of(ch: Dictionary) -> String:
	var cf := _cfg(ch)
	var n := str(cf.get_value("agent", "name", ""))
	if n == "":
		n = Prefs.random_name()
		cf.set_value("agent", "name", n)
		cf.save(_cfg_path(ch))
	return n

static func rename(ch: Dictionary, n: String) -> void:
	n = n.strip_edges().substr(0, 40)
	if n == "":
		return
	var cf := _cfg(ch)
	cf.set_value("agent", "name", n)
	cf.save(_cfg_path(ch))

# ---------- a link's chat, to resume ----------

static func chat(ch: Dictionary, kind: String) -> Dictionary:
	var d = _cfg(ch).get_value("chat", kind, {})
	return d if d is Dictionary else {}

static func set_chat(ch: Dictionary, kind: String, d: Dictionary) -> void:
	var cf := _cfg(ch)
	if d.is_empty():
		if cf.has_section_key("chat", kind):
			cf.erase_section_key("chat", kind)
	else:
		cf.set_value("chat", kind, d)
	cf.save(_cfg_path(ch))

# The API-key link's conversation, kept between app runs. It's trimmed from the front at a
# question (a "user" message that isn't tool results), so tool calls keep their answers.
static func load_history(ch: Dictionary) -> Array:
	var p := Tools.files_dir(ch).path_join(".chat.json")
	if not FileAccess.file_exists(p):
		return []
	var d = JSON.parse_string(FileAccess.get_file_as_string(p))
	return d.get("history", []) if d is Dictionary and d.get("history") is Array else []

static func save_history(ch: Dictionary, history: Array, provider: String) -> void:
	var h := trim(history)
	var f := FileAccess.open(Tools.files_dir(ch).path_join(".chat.json"), FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify({"provider": provider, "history": h}))
		f.close()

static func history_provider(ch: Dictionary) -> String:
	var p := Tools.files_dir(ch).path_join(".chat.json")
	var d = JSON.parse_string(FileAccess.get_file_as_string(p)) if FileAccess.file_exists(p) else null
	return str(d.get("provider", "")) if d is Dictionary else ""

static func forget_history(ch: Dictionary) -> void:
	var p := Tools.files_dir(ch).path_join(".chat.json")
	if FileAccess.file_exists(p):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(p))

static func trim(history: Array) -> Array:
	var h := history.duplicate()
	while h.size() > 1 and (h.size() > CHAT_MAX or JSON.stringify(h).length() > CHAT_BYTES):
		h.pop_front()
		while h.size() and not _is_question(h[0]):
			h.pop_front()
	return h

static func _is_question(m) -> bool:
	if not (m is Dictionary) or str(m.get("role", "")) != "user":
		return false
	var c = m.get("content")
	if c is String:
		return true
	if c is Array:
		for b in c:
			if b is Dictionary and str(b.get("type", "")) == "tool_result":
				return false
		return true
	return false

# ---------- the sheet the agent saw last (links without a sheet tool) ----------

static func sheet_hash(ch: Dictionary) -> String:
	return str(Tools.sheet_text(ch).hash())

# A question for a link whose chat lives on elsewhere (ACP, relay): adds the instructions when
# the chat hasn't had these yet (new chat, or they changed: a new name, the internet switch…),
# and the sheet when it changed, for links without a sheet tool. `mem` is the link's chat()
# entry; it's updated here, and the caller saves it with set_chat.
static func wrap(ch: Dictionary, mem: Dictionary, text: String, brief: String, with_sheet: bool) -> String:
	var out := []
	var reader := Tools.is_reader(ch)  # core/page_reader.gd: no sheet, and the app asks
	var bh := str(brief.hash())
	if str(mem.get("brief", "")) != bh:
		out.append(("[Instructions from the Character Companion app, updated]\n" if mem.has("brief") else "[Instructions from the Character Companion app]\n") + brief)
		mem["brief"] = bh
	if with_sheet and not reader:
		var sh := sheet_hash(ch)
		if str(mem.get("sheet", "")) != sh:
			out.append(("[The character's sheet now (it changed)]\n" if mem.has("sheet") else "[The character's sheet]\n") + Tools.sheet_text(ch))
			mem["sheet"] = sh
	if out.is_empty():
		return text
	# The app's own messages (the journal, a fresh start) aren't the player's: the user, 2026-12-05.
	var who := "[The app asks]" if reader or text.begins_with("[Sent automatically by the Character Companion app") else "[The player asks]"
	return "\n\n".join(out) + "\n\n" + who + "\n" + text
