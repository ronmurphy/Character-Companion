# The agent's desk for one character: the chat so far, and the changes the agent asks to make.
#
# The agent never changes the character itself. It asks for a change (`propose`); the app works
# out what would change, shows it in the chat with "Should I make that change for you?" and a
# Yes and a No button, and only the player's answer (a tap, a click, or a typed "yes" / "no" in
# the app's own box) applies it. The agent's own words never count as an answer.
# (The user's rule, 2026-12-05.) Every change goes through core/play.gd, as a tap would.
extends RefCounted

const U := preload("res://core/util.gd")
const Portraits := preload("res://core/portraits.gd")
const Rules := preload("res://core/engine.gd")
const Play := preload("res://core/play.gd")
const Don := preload("res://core/don.gd")
const SRDItems := preload("res://core/srd_items.gd")
const Voice := preload("res://core/agent_voice.gd")
const FillIn := preload("res://core/fill_in.gd")
const SpeciesOp := preload("res://core/species_op.gd")

const QUESTION := "Should I make that change for you?"
const MAX_PENDING := 20
const MAX_OPS := 50
const COIN_NAMES := {"pp": "Platinum", "gp": "Gold", "ep": "Electrum", "sp": "Silver", "cp": "Copper"}

# A typed answer counts only when the whole message is one of these (case and end
# punctuation ignored): anything longer goes to the agent as a normal message.
const YES := ["yes", "y", "yeah", "yep", "yup", "sure", "ok", "okay", "do it", "yes please", "please do", "go ahead", "apply", "apply it", "make it so"]
const NO := ["no", "n", "nope", "nah", "no thanks", "no thank you", "don't", "dont", "do not", "cancel", "reject", "leave it", "not now"]

static var _desks := {}  # character id → desk, so the phone sheet and the table view share one

var ch: Dictionary
var messages: Array = []  # {who: "me" | "agent" | "note" | "roll" | "app" | "change", text, sources?: [{title, url}], proposal?: id, short?: folded line, detail?: folded text, open?: unfolded by the player}
var proposals: Dictionary = {}  # id → {id, ops, lines, note, status, at_hash}
var _next := 1
# The web pages the wizard read through the app's web_fetch (newest last, up to PAGES_KEPT): link →
# their text. A fill-in (core/fill_in.gd) must name one of them as its source, and mustn't copy it.
var pages := {}
const PAGES_KEPT := 12
var asking := ""  # set while a window waits for the wizard's fill-ins ("levelup"): no 45 s wait
# The level-up window's question (ui/level_up.gd _wizard_ask): {from (its first proposal's number),
# class, to}. A Yes in the chat to its fill-ins after the window closed ties them to that level.
var levelup_tie := {}

func read_page(url: String, text: String) -> void:
	pages.erase(url)
	pages[url] = text
	while pages.size() > PAGES_KEPT:
		pages.erase(pages.keys()[0])

# The DM's plans (core/dm_do.gd): the last one done, whose Undo still shows; and whether this answer
# read a web page, so its plan is shown even with "Wizard asks before doing" off.
var last_plan := ""
var read_web := false

signal changed  # a message or a proposal's state changed: redraw the chat
signal applied  # the character changed: save and redraw the sheet
signal status_used  # a roll used the one-roll mark or a "not this time": save, redraw the status row
var last_damage := 0  # damage in the last applied change (the sheet asks for the concentration save)
signal maps_synced(fetched: int)  # maps came from the computer (core/plasma_link.gd sync_maps): save, redraw
signal tools_answer(yes: bool)  # the player answered "Let the agent on my computer use my characters?" (core/plasma_link.gd)
signal turn_ended  # an answer ended (core/agent_journal.gd starts or finishes a journal then)

static func for_character(c: Dictionary) -> RefCounted:
	var id := str(c.get("id", ""))
	var d = _desks.get(id)
	if d == null or d.ch != c:
		d = load("res://core/agent_desk.gd").new()
		d.ch = c
		if id != "":
			_desks[id] = d
			d.restore()
	return d

# ---------- the chat ----------

# short: a roll's folded line ("Stealth check: 21"); detail: an app line's folded text.
# A roll the agent made: said as its 3D dice land on the player's sheet (ui/sheet.gd ask_rolled), or
# now with no sheet to show them. rolled: core/play.gd take_dice's; d20: its roll_d20's.
var roller := Callable()
func say_roll(line: String, short: String, rolled: Array, d20: Dictionary, said: Dictionary) -> void:
	var fn := func(): say("roll", line, [], short)
	if roller.is_valid():
		roller.call(rolled, d20, said, fn)
	else:
		fn.call()

func say(who: String, text: String, sources := [], short := "", detail := "") -> Dictionary:
	var m := {"who": who, "text": text, "at": now_at()}
	if not sources.is_empty():
		m["sources"] = sources
	if short != "":
		m["short"] = short
	if detail != "":
		m["detail"] = detail
	if who == "me":
		last_asked = text
		read_web = false
	messages.append(m)
	if who != "app":
		_log(who, text)
	changed.emit()
	return m

# ---------- the chat log (the `chat_search` tool) ----------
# Every message of this character's chat, kept in the agent's folder (a dot file the `files`
# tool doesn't show), so an agent can look back after a fresh start or a restart.
const LOG_MAX := 2000000

func _log(who: String, text: String) -> void:
	if text.strip_edges() == "" or str(ch.get("id", "")) == "":
		return
	var p: String = log_path(ch)
	var f := FileAccess.open(p, FileAccess.READ_WRITE) if FileAccess.file_exists(p) else FileAccess.open(p, FileAccess.WRITE)
	if f == null:
		return
	f.seek_end()
	f.store_line(JSON.stringify({"who": who, "text": text, "at": Time.get_datetime_string_from_system(false, true)}))
	var big := f.get_length() > LOG_MAX
	f.close()
	if big:  # keep the newer half
		var lines := FileAccess.get_file_as_string(p).split("\n", false)
		var w := FileAccess.open(p, FileAccess.WRITE)
		w.store_string("\n".join(lines.slice(lines.size() / 2)) + "\n")
		w.close()

# After the app restarts: the end of this character's chat, from the log, so the player sees
# where they were. Answered changes come back as folded lines ("past"); the agent remembers
# the rest itself (its resumed chat, or its journal).
const RESTORE := 30

func restore() -> void:
	var p := log_path(ch)
	if not messages.is_empty() or not FileAccess.file_exists(p):
		return
	var lines := FileAccess.get_file_as_string(p).split("\n", false)
	var got := []
	for l in lines.slice(-RESTORE):
		var m = JSON.parse_string(l)
		if not (m is Dictionary):
			continue
		var who := str(m.get("who", ""))
		var t := str(m.get("text", ""))
		if who == "change":
			if not t.begins_with("Asked: "):
				got.append({"who": "past", "text": t, "at": str(m.get("at", ""))})
		elif who in ["me", "agent", "roll", "note"]:
			got.append({"who": who, "text": t, "at": str(m.get("at", ""))})
		if who == "me":
			last_asked = t
	var opened := _opened()
	for g in got:
		if _flag(g) + ":" + _open_key(g) in opened:
			g[_flag(g)] = true
	if got.size():
		# The divider under it gives the date and time (ui/sheet.gd, _ask_divider).
		messages = [{"who": "app", "text": "Earlier in this chat"}] + got

# Which messages the player opened (a long answer's "Show all", a folded line), kept so they
# stay open after a restart. By the message's words, the newest 100.
# An agent's answer uses "shown" ("open" there means it's still being written).
func set_open(m: Dictionary, open: bool) -> void:
	var flag := _flag(m)
	m[flag] = open
	var key := flag + ":" + _open_key(m)
	var l := _opened()
	l.erase(key)
	if open:
		l.append(key)
	var f := FileAccess.open(load("res://core/agent_tools.gd").files_dir(ch).path_join(".opened.json"), FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(l.slice(-100)))

static func _flag(m: Dictionary) -> String:
	return "shown" if str(m.get("who", "")) == "agent" else "open"

static func _open_key(m: Dictionary) -> String:
	return str((str(m.get("who", "")) + "|" + str(m.get("text", ""))).hash())

func _opened() -> Array:
	var p: String = load("res://core/agent_tools.gd").files_dir(ch).path_join(".opened.json")
	var l = JSON.parse_string(FileAccess.get_file_as_string(p)) if FileAccess.file_exists(p) else []
	return l if l is Array else []

# Local time, as the log keeps it: "2026-12-05 18:42:07".
static func now_at() -> String:
	return Time.get_datetime_string_from_system(false, true)

static func log_path(c: Dictionary) -> String:
	return load("res://core/agent_tools.gd").files_dir(c).path_join(".chatlog.jsonl")

# ---------- the agent's side (core/acp_link.gd) ----------

var busy := false  # the agent is answering
var status_text := "No agent connected yet"
var plan := {}  # the Claude plan's use: {session, week (percent), sessionResetsAt, weekResetsAt (ms)}
var tokens := 0  # API-key mode: tokens used in this chat
var ready_text := "Claude · on this computer"  # the status shown between answers (set by the link)
var context_used := 0  # how full the agent's context is, in tokens (set by the link when it knows)
var context_size := 0
var last_asked := ""   # the player's last message, word for word (for the journal)
var journal := ""      # "" | "wanted" (after this answer) | "writing" | "handing" (core/agent_journal.gd)
var captured := ""     # the journal entry as it comes in (not shown as a chat message)
var journal_msg = null # the app line that says how the journal went

# A short usage line for the chat's status: "5 h 42% · week 18%", or tokens in API-key mode.
func usage_text() -> String:
	var bits := []
	var now := Time.get_unix_time_from_system() * 1000.0
	for k in [["session", "5 h"], ["week", "week"]]:
		if plan.has(k[0]):
			var pct := 0.0 if float(plan.get(k[0] + "ResetsAt", 0)) > 0 and now > float(plan.get(k[0] + "ResetsAt", 0)) else float(plan[k[0]])
			bits.append("%s %d%%" % [k[1], roundi(pct)])
	if tokens > 0:
		bits.append("%s tokens" % (("%.1fk" % (tokens / 1000.0)) if tokens >= 1000 else str(tokens)))
	return " · ".join(bits)

func set_plan(p: Dictionary) -> void:
	plan = p
	changed.emit()

func set_status(t: String) -> void:
	status_text = t
	changed.emit()

func set_busy(on: bool) -> void:
	busy = on
	if on:
		status_text = str(load("res://core/agent_memory.gd").name_of(ch)) + " is thinking…"
	changed.emit()

# Streamed text: added to the agent's message in progress (a new one after a change card).
func agent_chunk(t: String) -> void:
	if journal == "writing":
		captured += t
		return
	var last: Dictionary = messages[-1] if messages.size() else {}
	if last.get("who") == "agent" and last.get("open", false):
		last.text = str(last.text) + t
	else:
		messages.append({"who": "agent", "text": t.lstrip("\n"), "open": true, "at": now_at()})
	Voice.feed(messages[-1], false, self)
	changed.emit()

func end_turn() -> void:
	for m in messages:
		if m.get("who") == "agent" and m.get("open", false):
			m.erase("open")
			Voice.feed(m, true, self)
			m.text = str(m.text).strip_edges()
			_log("agent", m.text)
	busy = false
	if status_text.ends_with("…"):
		status_text = ready_text
	changed.emit()
	turn_ended.emit()

# Before a fresh start: the changes still waiting for Yes/No are closed (the new chat couldn't
# explain them). Returns their lines, for the hand-back.
func close_pending() -> Array:
	var out := []
	for id in pending():
		proposals[id].status = "closed"
		out.append(", ".join(proposals[id].lines))
	if out.size():
		changed.emit()
	return out

func pending() -> Array:
	var out := []
	for id in proposals:
		if proposals[id].status == "pending":
			out.append(id)
	return out

# What the player typed: "yes" or "no" to the one waiting question, or "" when it's a
# message for the agent (no question waiting, more than one waiting, or other words).
func typed_answer(text: String) -> String:
	var w := text.strip_edges().to_lower().rstrip(".!? ")
	w = w.replace("’", "'")
	if pending().size() != 1:
		return ""
	if w in YES:
		return "yes"
	if w in NO:
		return "no"
	return ""

# ---------- proposals ----------

# The agent asks to change the character. ops: a list of {op, …}:
#   damage {amount} · heal {amount} · temp_hp {amount}
#   use {what, count?} · restore {what, count?}   (what: "Level 1 slots", "Pact slots", a resource or spell name)
#   cast {spell, level?} · rest {kind: short|long}
#   equip {item, on?} · attune {item, on?} · add_item {name, quantity?} · remove_item {item}
#   coins {amount, coin?: gp, pay?: true} · species {name, traits?…} (core/species_op.gd)
# note: the agent's own one-line reason ("Shield: +5 AC until your next turn"), shown as its words.
# Returns {ok, id, lines, question} or {ok: false, error}.
func propose(ops: Array, note := "") -> Dictionary:
	if pending().size() >= MAX_PENDING:
		return {"ok": false, "error": "too_many_pending"}
	if ops.is_empty() or ops.size() > MAX_OPS:
		return {"ok": false, "error": "bad_ops"}
	# A fill-in is checked now (its page, its own words) and kept built, so the Yes puts on exactly
	# what the player saw, even after the page is no longer kept.
	var checked := []
	var own_web: bool = str(load("res://core/agent_prefs.gd").value("kind", "")) == "relay"
	ops = ops.map(understood)
	for o in ops:
		if o is Dictionary and str(o.get("op", "")) in ["fill_in", "species"]:
			var b: Dictionary = FillIn.build(ch, o, pages, not own_web) if str(o.op) == "fill_in" else SpeciesOp.build(ch, o, pages, not own_web)
			if not b.ok:
				return {"ok": false, "error": str(b.error), "why": str(b.why)}
			var o2: Dictionary = (o as Dictionary).duplicate(true)
			o2["_built"] = b
			checked.append(o2)
		else:
			checked.append(o)
	ops = checked
	if ops.any(func(o): return o is Dictionary and str(o.get("op", "")) == "rest") and load("res://core/table_net.gd").fight_now():
		return {"ok": false, "error": "in_fight", "why": Play.NO_REST}
	if _dons(ops):
		return {"ok": false, "error": "in_fight", "why": Don.IN_A_FIGHT}
	var trial: Dictionary = ch.duplicate(true)
	var before := snapshot(trial)
	for o in ops:
		var err := _apply_op(trial, o)
		if err != "":
			return {"ok": false, "error": err}
	var lines := diff(before, snapshot(trial))
	if ops.any(func(o): return o is Dictionary and str(o.get("op", "")) == "species"):
		# The species' own words first; its traits' "Add … to your features" would say them twice.
		lines = SpeciesOp.lines(ch, trial) + lines.filter(func(l): return not str(l).begins_with("Add ") or not str(l).contains(" to your features (from "))
	if lines.is_empty():
		return {"ok": false, "error": "no_change"}
	var id := "p%d" % _next
	_next += 1
	proposals[id] = {"id": id, "ops": ops.duplicate(true), "lines": lines, "keys": changed_keys(before, snapshot(trial)), "note": note, "status": "pending", "at_hash": _hash()}
	messages.append({"who": "change", "proposal": id, "at": now_at()})
	_log("change", "Asked: " + "; ".join(lines) + (" (" + note + ")" if note != "" else ""))
	changed.emit()
	return {"ok": true, "id": id, "lines": lines, "question": QUESTION}

# A wizard's near misses, as it meant them (2026-12-22: a free one wrote {"op": "fill_in", "type":
# "feature"}, was told twice that kind was wrong, gave up and wrote a note): a change of race by another
# name, a fill-in's kind under `type`, or left out.
static func understood(o) -> Variant:
	if not (o is Dictionary):
		return o
	var x: Dictionary = o.duplicate(true)
	var op := str(x.get("op", "")).to_lower().replace("-", "_").replace(" ", "_")
	if op in ["race", "change_race", "set_race", "change_species", "set_species", "update_species", "lineage"]:
		op = "species"
	if op in ["species", "fill_in"]:
		x["op"] = op
	if op == "species" and str(x.get("name", "")) == "":
		for k in ["species", "race", "to", "value"]:
			if x.get(k) is String and str(x.get("name", "")) == "":
				x["name"] = x[k]
	if op == "fill_in" and not str(x.get("kind", "")).to_lower() in FillIn.KINDS:
		var ty := str(x.get("type", "")).to_lower()
		x["kind"] = ty if ty in FillIn.KINDS else ("spell" if x.has("castingTime") else "feature")
	return x

# Did an answered change only write on the Notes pages? The wizard is told so, plainly.
static func only_notes(p: Dictionary) -> bool:
	var ops: Array = p.get("ops", [])
	return ops.size() > 0 and ops.all(func(o): return o is Dictionary and str(o.get("op", "")) == "note")

# The player's answer. Yes applies it, unless the character changed since it was asked
# (then it's "stale" and the agent has to ask again with fresh numbers).
# Armor or a shield on or off, for a player in a fight: it takes time, and their own Gear asks (core/don.gd).
func _dons(ops: Array) -> bool:
	var net = load("res://core/table_net.gd").running(Engine.get_main_loop())
	if net == null or Don.fight(net).is_empty() or not (is_same(net.ch, ch) or (str(ch.get("id", "")) != "" and str(net.ch.get("id", "")) == str(ch.id))):
		return false
	return ops.any(func(o): return o is Dictionary and str(o.get("op", "")) == "equip" and Don.kind(Play.item(ch, _find_item(ch, o.get("item", "")))) != "")

func answer(id: String, yes: bool) -> String:
	var p = proposals.get(id)
	if p == null or p.status != "pending":
		return "" if p == null else str(p.status)
	if p.get("plan", false):
		return _answer_plan(p, yes)
	if not yes:
		p.status = "rejected"
	elif _hash() != p.at_hash and not only_fills(p.ops):  # a fill-in adds; it can't go stale
		p.status = "stale"
	elif p.ops.any(func(o): return o is Dictionary and str(o.get("op", "")) == "rest") and load("res://core/table_net.gd").fight_now():
		p.status = "in_fight"  # asked before the fight began (Antigravity's review, 2026-12-13)
	elif _dons(p.ops):
		p.status = "in_fight"
		p["don"] = true
	else:
		last_damage = 0
		var tie: bool = not levelup_tie.is_empty() and only_fills(p.ops) and int(id.substr(1)) >= int(levelup_tie.get("from", 1 << 30))
		for o in p.ops:
			if tie and load("res://core/level_up.gd").tie_fill(ch, levelup_tie, o._built):
				continue  # on with its level (core/level_up.gd tie_fill)
			_apply_op(ch, o)
			if str(o.get("op", "")) == "species":
				SpeciesOp.keep(o._built)
			if str(o.get("op", "")) == "damage":
				last_damage += int(U.num(o.get("amount", 0)))
			if str(o.get("op", "")) == "portrait" and portrait_offers.has(str(o.get("url", ""))):
				Portraits.save_bytes(str(ch.get("id", "")), portrait_offers[str(o.url)])
				portrait_offers.erase(str(o.url))
		p.status = "applied"
	_log("change", "%s: %s" % [{"applied": "Yes, done", "rejected": "No", "stale": "Not changed (the sheet changed first)", "in_fight": "Not changed (armor and shields take time in a fight)" if p.get("don", false) else "Not changed (no rest during a fight)"}.get(p.status, str(p.status)), "; ".join(p.lines)])
	changed.emit()
	if p.status == "applied":
		applied.emit()
	return str(p.status)

# ---------- the DM's plans (core/dm_do.gd) ----------

const DM_DO := "res://core/dm_do.gd"  # loaded when used: it knows the map and the table

# A plan for the DM: its steps, all ticked. Kept with the other questions, so a typed yes, a fresh
# start and `change_status` treat it as one.
func add_plan(title: String, steps: Array, map_file := "") -> String:
	var id := "p%d" % _next
	_next += 1
	proposals[id] = {"id": id, "plan": true, "ops": [], "title": title, "steps": steps, "on": steps.map(func(_s): return true),
		"lines": steps.map(func(s): return str(s.line)), "failed": [], "undo": [], "keys": [], "note": "", "map": map_file, "status": "pending", "at_hash": 0}
	messages.append({"who": "change", "proposal": id, "at": now_at()})
	_log("change", "Asked: " + "; ".join(proposals[id].lines))
	changed.emit()
	return id

# A tap on a step: in, or left out.
func plan_tick(id: String, i: int) -> void:
	var p = proposals.get(id)
	if p != null and p.status == "pending" and i >= 0 and i < p.on.size():
		p.on[i] = not p.on[i]
		changed.emit()

func _answer_plan(p: Dictionary, yes: bool) -> String:
	if not yes or not (true in p.on):
		p.status = "rejected"
	else:
		p.status = "doing"  # its steps redraw the map, which draws the waiting plans' ghosts
		p.status = load(DM_DO).apply(p)
		if p.status == "applied":
			if last_plan != "":
				proposals[last_plan]["undo"] = []  # one Undo at a time: the newest
			last_plan = str(p.id)
	_log("change", {"applied": "Yes, done: " + "; ".join(p.lines), "rejected": "No: " + "; ".join(p.lines)}.get(p.status, "Not done: " + "; ".join(p.steps.map(func(s): return str(s.line)))))
	changed.emit()
	if p.status == "applied":
		applied.emit()
	return str(p.status)

# "" when it's taken back, else why not.
func undo_plan(id: String) -> String:
	var p = proposals.get(id)
	if p == null or p.status != "applied" or id != last_plan:
		return "Only the last plan can be undone."
	var why: String = load(DM_DO).undo(p)
	if why != "":
		return why
	p.status = "undone"
	last_plan = ""
	_log("change", "No: undone: " + (load(DM_DO).undone_text(p) if p.has("steps") else "; ".join(p.lines)))
	changed.emit()
	applied.emit()
	return ""

# All fill-ins (core/fill_in.gd)?
static func only_fills(ops: Array) -> bool:
	return ops.size() > 0 and ops.all(func(o): return o is Dictionary and str(o.get("op", "")) == "fill_in")

# The level-up window put a proposal's fill-ins on with the level-up itself (ui/level_up.gd): its
# answer is recorded without applying it again. status: "applied" or "rejected".
func settle(id: String, st: String, lines := []) -> void:
	var p = proposals.get(id)
	if p == null or p.status != "pending":
		return
	p.status = st
	if lines.size():
		p["lines"] = lines
	_log("change", "%s: %s" % [{"applied": "Yes, done", "rejected": "No"}.get(st, st), "; ".join(p.lines)])
	changed.emit()

func status(id: String) -> String:
	var p = proposals.get(id)
	return "unknown" if p == null else str(p.status)

func _hash() -> int:
	return JSON.stringify(ch).hash()

static func _find_item(c: Dictionary, what) -> String:
	var w := str(what).to_lower()
	for it in U.ag(c, "items"):
		if str(it.get("id")) == str(what) or str(it.get("name", "")).to_lower() == w:
			return str(it.id)
	return ""

static func _find_tracker(c: Dictionary, what) -> Dictionary:
	var w := str(what).to_lower().strip_edges()
	for tr in Play.trackers(c):
		var n := str(tr.name).to_lower()
		if tr.key == str(what) or n == w or (tr.key == "pact" and w.begins_with("pact")):
			return tr
	return {}

static func _find_spell(c: Dictionary, what) -> int:
	var sp := U.ag(c, "spells")
	for i in sp.size():
		if str(sp[i].get("name", "")).to_lower() == str(what).to_lower():
			return i
	return -1

# The Notes tab's pages: [key, label]. Edits live in state.notes (a D&D Beyond refresh keeps them).
# Pictures the agent offered as the portrait, by link, until the player answers.
var portrait_offers := {}

const NOTE_PAGES := [["mine", "My notes"], ["backstory", "Backstory"], ["personalityTraits", "Traits"], ["ideals", "Ideals"],
	["bonds", "Bonds"], ["flaws", "Flaws"], ["appearance", "Appearance"], ["allies", "Allies"], ["enemies", "Enemies"],
	["organizations", "Groups"], ["personalPossessions", "Possessions"], ["otherNotes", "Other"]]

static func note_page(what) -> Array:
	var w := str(what).strip_edges().to_lower()
	for kv in NOTE_PAGES:
		if w == str(kv[0]).to_lower() or w == str(kv[1]).to_lower():
			return kv
	return []

static func note_text(c: Dictionary, key: String) -> String:
	var mine := U.dg(U.dg(c, "state"), "notes")
	if mine.has(key):
		return str(mine[key])
	var t := str(U.dg(c, "text").get(key, ""))
	t = RegEx.create_from_string("(?i)<br\\s*/?>|</p>").sub(t, "\n", true)
	return RegEx.create_from_string("<[^>]+>").sub(t, "", true).strip_edges()

# Applies one op to c (a trial copy or the real character). "" or an error code.
static func _apply_op(c: Dictionary, o) -> String:
	if not (o is Dictionary):
		return "bad_op"
	var n := int(U.num(o.get("amount", o.get("count", 1))))
	match str(o.get("op", "")):
		"damage":
			if n <= 0: return "bad_amount"
			Play.damage(c, n)
		"heal":
			if n <= 0: return "bad_amount"
			if Play.heal_blocked(c) != "": return "dead"  # healing can't bring them back
			Play.heal(c, n)
		"temp_hp":
			Play.set_temp(c, n)
		"use", "restore":
			var tr := _find_tracker(c, o.get("what", ""))
			if tr.is_empty(): return "not_found"
			var used: int = tr.used + (n if o.op == "use" else -n)
			if used > tr.max or used < 0: return "none_left" if o.op == "use" else "nothing_to_restore"
			Play.set_used(c, tr.key, used)
		"cast":
			var i := _find_spell(c, o.get("spell", ""))
			if i < 0: return "not_found"
			var cant: String = Play.Effects.no_casting(c, str(U.ag(c, "spells")[i].name), U.ag(c, "spells")[i])
			if cant != "": return "cant_cast: " + cant
			var mats: String = Play.Materials.why_not(c, U.ag(c, "spells")[i])
			if mats != "": return "no_material: " + mats
			var many := maxi(1, int(U.num(o.get("many", 1))))  # Create Undead's corpses, Astral Projection's creatures
			var asks: Dictionary = Play.Materials.asks(c, U.ag(c, "spells")[i])
			if many > int(asks.get("most", many)): return "no_material: their Gear has enough for %d %s" % [int(asks.most), str(asks.one if int(asks.most) == 1 else asks.many)]
			var gem: Dictionary = Play.Materials.unsaid(c, U.ag(c, "spells")[i], many)
			if not gem.is_empty(): return "unknown_worth: it needs %s, and nothing says what their %s is worth. Ask the player; they can write it in its name in Gear, like %s, or cast it from the sheet, which asks them" % [gem.words, gem.name, Play.Materials.priced(gem.name, gem.gp)]
			if Play.cast(c, i, int(U.num(o.get("level", -1))), many) < 0: return "none_left"
			if Play.long_cast(c.spells[i]) and Play.concentration(c) != str(c.spells[i].name):
				Play.end_concentration(c)  # a minute's casting or more takes it (the sheet's cast says so)
		"rest":
			if str(o.get("kind", "")) in ["long", "short"]:
				var no: String = Play.rest_blocked(c, str(o.kind) == "long")  # at 0 hit points, or dead
				if no != "":
					return ("dead: " if no == Play.DEAD_NO_REST else "at_zero_hp: ") + no
			if str(o.get("kind", "")) == "long":
				Play.long_rest(c)
				Play.Clock.rested_here(c)
			elif str(o.get("kind", "")) == "short":
				Play.short_rest(c)
			else:
				return "bad_kind"
		"equip", "attune":
			var id := _find_item(c, o.get("item", ""))
			if id == "": return "not_found"
			var on: bool = o.get("on", true) != false
			if o.op == "equip":
				if Play.stuck(c, id, on) != "":
					return "cursed"
				Play.set_equipped(c, id, on)
			elif on and o.get("anyway", false) != true and load("res://core/attune.gd").why_not(c, Play.item(c, id)) != "":
				return "attune_who"
			elif Play.item(c, id).get("byWear", false) == true or (on and not Play.item(c, id).get("equipped", false) and Play.wear_attunes(c, Play.item(c, id))):
				return "no_change" if on and Play.item(c, id).get("attuned", false) else "worn_counts"
			elif not Play.set_attuned(c, id, on):
				return "cursed" if not on else "attuned_to_a_copy" if Play.copy_attuned(c, id) else "attunement_full"
		"add_item":
			var name := str(o.get("name", "")).strip_edges()
			if name == "": return "bad_name"
			var d: Dictionary = SRDItems.find(name, load("res://core/edition.gd").of(c))
			if d.is_empty():
				d = {"name": name}
			d["quantity"] = maxi(1, int(U.num(o.get("quantity", 1))))
			Play.add_item(c, d)
		"remove_item":
			var id := _find_item(c, o.get("item", ""))
			if id == "": return "not_found"
			Play.remove_item(c, id)
		"coins":
			var k := str(o.get("coin", "gp"))
			if not COIN_NAMES.has(k) or n <= 0: return "bad_amount"
			if o.get("pay", true) == false:
				Play.receive(c, n, k)
			elif not Play.pay(c, n, k):
				return "not_enough"
		"condition":
			var cn := _condition_name(o.get("name", ""))
			if cn == "": return "not_found"
			if cn == "Exhaustion":
				Play.set_exhaustion(c, clampi(int(U.num(o.get("level", 1))) if o.get("on", true) != false else 0, 0, 6))
			else:
				Play.set_condition(c, cn, o.get("on", true) != false)
		"exhaustion":
			Play.set_exhaustion(c, clampi(int(U.num(o.get("level", 0))), 0, 6))
		"inspiration":
			Play.set_inspiration(c, o.get("on", true) != false)
		"concentrate":
			var sn := str(o.get("spell", "")).strip_edges()
			if sn == "":
				Play.end_concentration(c)
			else:
				var si := _find_spell(c, sn)
				Play.concentrate(c, str(c.spells[si].name) if si >= 0 else sn)
		"next_roll":
			var m := str(o.get("mode", "normal")).to_lower()
			if not m in ["advantage", "disadvantage", "normal"]: return "bad_mode"
			Play.set_next_roll(c, {"advantage": "adv", "disadvantage": "dis"}.get(m, ""))
		"portrait":
			# Only a picture the app already fetched and checked (tool set_portrait).
			var url := str(o.get("url", ""))
			if url == "": return "bad_url"
			if not c.has("state"): c["state"] = {}
			c.state["portraitFrom"] = url
		"fill_in", "species":
			if not (o.get("_built") is Dictionary):
				return "bad_op"
			if str(o.op) == "species":
				SpeciesOp.put(c, o._built)
			else:
				FillIn.put(c, o._built)
		"note":
			var pg := note_page(o.get("page", "mine"))
			if pg.is_empty(): return "not_found"
			var txt := str(o.get("text", "")).strip_edges()
			if txt == "" or txt.length() > 4000: return "bad_text"
			var old := note_text(c, pg[0])
			if not c.has("state"): c["state"] = {}
			if not c.state.has("notes"): c.state["notes"] = {}
			c.state.notes[pg[0]] = (old + "\n\n" + txt).strip_edges() if o.get("append", true) != false else txt
		_:
			return "unknown_op"
	return ""

# ---------- what changed, in words ----------

# The numbers a player would notice, by name.
# A condition by name, any case ("poisoned" → "Poisoned"); "Exhaustion" too. "" if none.
static func _condition_name(n) -> String:
	var w := str(n).strip_edges().to_lower()
	for c in Play.CONDITIONS + ["Exhaustion"]:
		if c.to_lower() == w:
			return c
	return ""

static func snapshot(c: Dictionary) -> Dictionary:
	var s := Rules.compute(c)
	var out := {"HP": "%d / %d" % [s.hitPoints.current, s.hitPoints.max], "Temp HP": str(s.hitPoints.temp), "AC": str(s.armorClass.total)}
	for tr in Play.trackers(c):
		out[str(tr.name)] = "%d of %d" % [tr.max - tr.used, tr.max]
	var cur := U.dg(c, "currency")
	for k in COIN_NAMES:
		out[COIN_NAMES[k]] = str(int(U.num(cur.get(k))))
	var items := {}
	for it in U.ag(c, "items"):
		var nm := str(it.get("name", "?"))
		items[nm] = int(items.get(nm, 0)) + maxi(1, int(U.num(it.get("quantity", 1))))
		if it.get("equipped", false):
			out["equipped:" + nm] = "1"
		if it.get("attuned", false):
			out["attuned:" + nm] = "1"
	out["items"] = items
	# Status (the sheet's row): always there, so a change reads "Conditions none → Poisoned".
	var conds := Play.conditions(c)
	out["Conditions"] = ", ".join(conds) if conds.size() else "none"
	out["Exhaustion"] = str(Play.exhaustion(c))
	out["Inspiration"] = "yes" if Play.inspiration(c) else "no"
	out["Concentrating on"] = Play.concentration(c) if Play.concentration(c) != "" else "nothing"
	out["Next roll"] = {"adv": "advantage", "dis": "disadvantage"}.get(Play.next_roll(c), "normal")
	if str(U.dg(c, "state").get("portraitFrom", "")) != "":
		out["Portrait"] = "from " + str(U.dg(c, "state").portraitFrom).get_slice("/", 2)
	for kv in NOTE_PAGES:
		var nt := note_text(c, kv[0])
		if nt != "":
			out["note:" + str(kv[1])] = nt
	# The wizard's fill-ins, so one reads "Add Radiant Soul to your features (from …)".
	for pair in [["features", "feature"], ["spells", "spell"]]:
		for e in U.ag(c, pair[0]):
			if e is Dictionary and e.get("fill") is Dictionary:
				out["fill:%s:%s" % [pair[1], str(e.get("name", ""))]] = "%s|%d" % [str(e.fill.get("site", "")), JSON.stringify(e).hash()]
	return out

# The names of what changed (snapshot keys, and "item:<name>" for items), so the sheet can
# light up those numbers after a Yes.
static func changed_keys(a: Dictionary, b: Dictionary) -> Array:
	var out := []
	for k in a:
		if k != "items" and b.get(k) != a[k]:
			out.append(k)
	for k in b:
		if k != "items" and not a.has(k):
			out.append(k)
	var ia: Dictionary = a["items"]
	var ib: Dictionary = b["items"]
	for nm in ia:
		if ib.get(nm) != ia[nm]:
			out.append("item:" + nm)
	for nm in ib:
		if not ia.has(nm):
			out.append("item:" + nm)
	return out

static func diff(a: Dictionary, b: Dictionary) -> Array:
	var lines := []
	# Notes: the new text, not the whole page (an addition shows only what's added).
	for k in b:
		if k.begins_with("note:") and b[k] != a.get(k, ""):
			var old := str(a.get(k, ""))
			var nw := str(b[k])
			var shown := nw.substr(old.length()).strip_edges() if old != "" and nw.begins_with(old) else nw
			lines.append("%s %s: “%s”" % ["Add to" if old != "" and nw.begins_with(old) else "Write", k.substr(5), shown.substr(0, 300) + ("…" if shown.length() > 300 else "")])
	for k in b:
		if k.begins_with("fill:") and b[k] != a.get(k, ""):
			var kind: String = str(k).get_slice(":", 1)
			var nm: String = str(k).substr(("fill:%s:" % kind).length())
			var site: String = str(b[k]).get_slice("|", 0)
			lines.append(("Add %s to your %s (from %s)" if not a.has(k) else "Fill in %s (%s, from %s)") % ([nm, kind + "s", site] if not a.has(k) else [nm, kind, site]))
	for k in a:
		if k == "items" or k.begins_with("equipped:") or k.begins_with("attuned:") or k.begins_with("note:") or k.begins_with("fill:"):
			continue
		if b.get(k) != a[k]:
			lines.append("%s %s → %s" % [k, a[k], b.get(k, "—")])
	for k in b:
		if not a.has(k) and not (k == "items" or k.begins_with("equipped:") or k.begins_with("attuned:") or k.begins_with("note:") or k.begins_with("fill:")):
			lines.append("%s → %s" % [k, b[k]])
	for pre in ["equipped:", "attuned:"]:
		var word: String = "Equip" if pre == "equipped:" else "Attune to"
		for k in b:
			if k.begins_with(pre) and not a.has(k):
				lines.append("%s %s" % [word, k.substr(pre.length())])
		for k in a:
			if k.begins_with(pre) and not b.has(k):
				lines.append("%s %s" % ["Unequip" if pre == "equipped:" else "End attunement to", k.substr(pre.length())])
	var ia: Dictionary = a["items"]
	var ib: Dictionary = b["items"]
	for nm in ib:
		var d: int = ib[nm] - int(ia.get(nm, 0))
		if d > 0:
			lines.append("Add %s%s" % [nm, " ×%d" % d if d > 1 else ""])
	for nm in ia:
		var d: int = ia[nm] - int(ib.get(nm, 0))
		if d > 0:
			lines.append("Remove %s%s" % [nm, " ×%d" % d if d > 1 else ""])
	return lines
