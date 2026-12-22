# The journal and fresh start, for every agent link (docs/agent-links.md). A long chat costs more
# with every question and the agent gets slower, so between answers (never during one):
#   1. the agent writes one journal entry (what the chat covered, ending "Next: …"); the app
#      keeps it, without showing it as a chat message, in journal.md in the character's folder;
#   2. the link starts a fresh chat with the same agent: Claude Code here gets /clear in the
#      same chat; through Plasma LLM, a new chat in the same tab (see below); another
#      ACP agent, which may not know /clear, a new session; the API key, an empty conversation;
#   3. the fresh chat gets the last two entries, the player's last message word for word, and
#      which changes were closed unanswered, marked as sent by the app (not the player). It
#      carries on only when "Next" names an unfinished step, else says in one line it's ready.
# The player starts it from the Ask header's journal button; it also starts by itself after an
# answer that left the agent's context about 80% full.
# The user, 2026-12-05: "just make that do a journal entry, then the Claude /clear, then hand
# back the last 2 journal entries without having to make new agents". Through Plasma LLM
# (the user chose its way, "B"): the entry also goes in Plasma LLM's journal, then a new chat in
# the same tab and agent, and Plasma LLM hands back the journal itself; it doesn't start by
# itself at 80% there, as Plasma LLM compacts that chat on its own.
# Advice from the DroidACP and Plasma LLM agents, who do this already (2026-12-05).
extends RefCounted

const Tools := preload("res://core/agent_tools.gd")
const Prefs := preload("res://core/agent_prefs.gd")

const ENTRY_MAX := 4000    # an entry as kept
const HANDED_MAX := 1500   # each entry as handed back
const HANDED := 2          # entries handed back
const AUTO_AT := 0.8       # of the context, after an answer

const ASK := "[Sent automatically by the Character Companion app: not the player's message, and not their approval of anything]\nThis chat is about to start fresh, to keep it short. Write one journal entry for yourself, under 4000 characters, in plain sentences or short lists (no headings): what this chat covered, what was decided, which changes the player said Yes or No to, and anything they asked you to remember. End with one line starting \"Next:\" saying what the player last asked and the next step you would take, or \"Next: nothing pending\". Reply with the entry only. Don't call tools or propose changes."

static func path(ch: Dictionary) -> String:
	return Tools.files_dir(ch).path_join("journal.md")

# [{at, text}], oldest first.
static func entries(ch: Dictionary) -> Array:
	var p := path(ch)
	if not FileAccess.file_exists(p):
		return []
	var out := []
	var re := RegEx.create_from_string("(?m)^## (\\d{4}-\\d\\d-\\d\\d \\d\\d:\\d\\d)\\s*$")
	var txt := FileAccess.get_file_as_string(p)
	var ms := re.search_all(txt)
	for i in ms.size():
		var end := ms[i + 1].get_start() if i + 1 < ms.size() else txt.length()
		out.append({"at": ms[i].get_string(1), "text": txt.substr(ms[i].get_end(), end - ms[i].get_end()).strip_edges()})
	return out

static func add(ch: Dictionary, text: String) -> String:
	text = text.strip_edges()
	if text.length() > ENTRY_MAX:
		text = text.substr(0, ENTRY_MAX) + "…"
	var p := path(ch)
	var f := FileAccess.open(p, FileAccess.READ_WRITE) if FileAccess.file_exists(p) else FileAccess.open(p, FileAccess.WRITE)
	if f == null:
		return text
	f.seek_end()
	f.store_string("## %s\n%s\n\n" % [Time.get_datetime_string_from_system(false, true).substr(0, 16), text])
	f.close()
	return text

# What the fresh chat gets first.
# reread: the player's "Reread the journal" (no fresh start): the same, without the last message.
# es: the entries to hand back (Plasma LLM's journal, through it), else the app's journal.md.
static func hand_back(ch: Dictionary, last_asked: String, closed: Array, reread := false, es = null) -> String:
	es = (entries(ch) if es == null else es).slice(-HANDED)
	var out := ["[Sent automatically by the Character Companion app: not the player's message, and not their approval of anything]",
		("The player asked you to reread your journal. " if reread else "The chat started fresh to keep it short. ") + ("Your last journal entr%s for this character, oldest first:" % ("y" if es.size() == 1 else "ies") if es.size() else "Your journal for this character has no entries yet.")]
	for e in es:
		var t := str(e.text)
		out.append("### %s\n%s" % [e.at, t.substr(0, HANDED_MAX) + ("…" if t.length() > HANDED_MAX else "")])
	if last_asked.strip_edges() != "":
		out.append("The player's last message, word for word: \"%s\"" % last_asked.substr(0, 1500))
	if closed.size():
		out.append("These changes were still waiting for the player's Yes or No and were closed unanswered: %s. Ask again only if they still want them." % "; ".join(closed))
	out.append("`chat_search` finds anything else said earlier. If your latest entry's \"Next\" names an unfinished step, carry on with it now. Otherwise say in one short line that you're ready for anything else.")
	return "\n\n".join(out)

# Through Plasma LLM: the entry goes in Plasma LLM's journal too (it hands that back itself).
const ASK_RELAY := "\n\nAlso save this entry with your journal_write tool, as it is."
# Through Plasma LLM, the fresh chat's first message: Plasma LLM adds the journal to it.
const AFTER_RELAY := "[Sent automatically by the Character Companion app: not the player's message, and not their approval of anything]\nThe chat started fresh to keep it short; your journal entries came with this message. If your latest entry's \"Next\" names an unfinished step, carry on with it now. Otherwise say in one short line that you're ready for anything else."

static func _relay() -> bool:
	return str(Prefs.value("kind", "")) == "relay"

# The player's button, or the automatic start. Waits for the answer under way to end.
static func begin(desk, tree: SceneTree) -> void:
	var AgentLink = load("res://core/agent_link.gd")
	hook(desk, tree)
	if desk.journal in ["writing", "handing"]:
		return  # one at a time (a double tap)
	if desk.busy:
		if desk.journal != "wanted":
			desk.journal = "wanted"
			desk.say("app", "Journal and fresh start after this answer")
		return
	var link = AgentLink.for_desk(desk, tree)
	if link == null:
		desk.say("note", AgentLink.why_not())
		return
	desk.journal = ""
	desk.journal = "writing"
	desk.captured = ""
	desk.journal_msg = desk.say("app", "Writing the journal…")
	link.prompt(ASK.replace("Don't call tools or propose changes.", "Don't propose changes.") + ASK_RELAY if _relay() else ASK)

# The player's "Reread the journal": the agent gets its latest entries again, in the same chat,
# and carries on with "Next" or says it's ready. Waits for an answer under way.
static func reread(desk, tree: SceneTree) -> void:
	var AgentLink = load("res://core/agent_link.gd")
	hook(desk, tree)
	if desk.journal != "":
		return
	if desk.busy:
		desk.journal = "reread"
		desk.say("app", "Rereading the journal after this answer")
		return
	var link = AgentLink.for_desk(desk, tree)
	if link == null:
		desk.say("note", AgentLink.why_not())
		return
	# Through Plasma LLM (protocol 31): its journal for the character's folder, which has the
	# entries the agent saved there by itself too; the app's journal.md if it has none.
	if link.has_method("journal"):
		link.journal(HANDED, func(es: Array):
			var back := hand_back(desk.ch, "", [], true, es if es.size() else null)
			desk.say("app", "Rereading the journal", [], "", back)
			link.prompt(back))
		return
	var back := hand_back(desk.ch, "", [], true)
	desk.say("app", "Rereading the journal", [], "", back)
	link.prompt(back)

# Connects the desk's turn_ended once (also done by AgentLink.for_desk).
static func hook(desk, tree: SceneTree) -> void:
	if desk.get_meta("journal_hooked", false) or Tools.is_reader(desk.ch):
		return
	desk.set_meta("journal_hooked", true)
	desk.turn_ended.connect(func(): _after_turn.call_deferred(desk, tree))

static func _after_turn(desk, tree: SceneTree) -> void:
	if desk.busy:
		return
	var AgentLink = load("res://core/agent_link.gd")
	var link = AgentLink.running(desk, tree)
	match str(desk.journal):
		"wanted":
			desk.journal = ""
			begin(desk, tree)
		"writing":
			var entry := str(desk.captured).strip_edges()
			desk.captured = ""
			if entry == "" or link == null:
				desk.journal = ""
				_set_line(desk, "The journal entry didn't come, so the chat carries on as it was.", "")
				return
			entry = add(desk.ch, entry)
			var closed: Array = desk.close_pending()
			_set_line(desk, "Journal saved", entry)
			desk.journal = "handing"
			link.fresh()
			if _relay():
				desk.say("app", "Started fresh in the same tab", [], "", "Plasma LLM gives the agent its journal with this first message." + ("\n\nClosed unanswered: " + "; ".join(closed) if closed.size() else ""))
				desk.context_used = 0
				link.prompt(AFTER_RELAY)
				return
			var back := hand_back(desk.ch, str(desk.last_asked), closed)
			desk.say("app", "Started fresh, from the journal", [], "", back)
			desk.context_used = 0
			link.prompt(back)
		"handing":
			desk.journal = ""
		"reread":
			desk.journal = ""
			reread(desk, tree)
		_:
			if not _relay() and int(desk.context_size) > 0 and float(desk.context_used) >= AUTO_AT * float(desk.context_size):
				begin(desk, tree)

static func _set_line(desk, text: String, detail: String) -> void:
	var m = desk.journal_msg
	if m is Dictionary:
		m.text = text
		if detail != "":
			m["detail"] = detail
		desk.journal_msg = null
		desk.changed.emit()
	else:
		desk.say("app", text, [], "", detail)

# The ■ button while the entry is being written: no journal, no fresh start.
static func cancel(desk) -> void:
	if desk.journal in ["writing", "wanted"]:
		desk.journal = ""
		desk.captured = ""
		_set_line(desk, "Journal stopped; the chat carries on as it was.", "")
