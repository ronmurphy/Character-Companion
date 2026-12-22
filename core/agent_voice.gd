# Reads the agent's answers aloud (the user, 2026-12-06: "a on off toggle" in the Ask header, and
# a tool for the agent to turn it on and off). The device's own text-to-speech through Godot
# (DisplayServer.tts_*): Android's voice on a phone, speech-dispatcher on Linux. Only the agent's
# words, as they arrive a paragraph at a time; not the rolls, change cards or the app's lines.
# One switch for the whole app (Prefs "voice"), not per character.
extends RefCounted

const Prefs := preload("res://core/agent_prefs.gd")
const LONGEST := 3000  # characters per utterance (Android refuses past about 4000)
static var volume := 50  # 0–100 (the checks speak at 1)

static var _voice := ""
# The answer being read, lit in the chat (the user, 2026-12-06), until its last piece ends.
static var _reading = null  # the message Dictionary
static var _desk: WeakRef = null
static var _last_id := 0
static var _next_id := 1
static var _hooked := false

static func on() -> bool:
	return bool(Prefs.value("voice", false))

# Voice on turns short answers on too (the user, 2026-12-06), and off puts them back as they were.
static func set_on(yes: bool) -> void:
	if yes == on():
		return
	var all: Dictionary = Prefs.get_all()
	if yes:
		Prefs.set_values({"voice": true, "short": true, "short_before_voice": all.short})
	else:
		Prefs.set_values({"voice": false, "short": bool(Prefs.value("short_before_voice", all.short))})
		stop()

static func available() -> bool:
	return voice_id() != ""

static func stop() -> void:
	if DisplayServer.has_feature(DisplayServer.FEATURE_TEXT_TO_SPEECH):
		DisplayServer.tts_stop()
	_finished(_last_id)

# Whether this message is being read now.
static func reading(m: Dictionary) -> bool:
	return _reading != null and is_same(m, _reading)

static func _finished(id: int) -> void:
	if id != _last_id or _reading == null:
		return
	_reading = null
	var d = _desk.get_ref() if _desk != null else null
	if d != null:
		d.changed.emit.call_deferred()  # the TTS callback may come from another thread

static func speaking() -> bool:
	return DisplayServer.has_feature(DisplayServer.FEATURE_TEXT_TO_SPEECH) and DisplayServer.tts_is_speaking()

# The device's voice for its own language, else the first one it has; "" when it has none.
static func voice_id() -> String:
	if _voice != "" or not DisplayServer.has_feature(DisplayServer.FEATURE_TEXT_TO_SPEECH):
		return _voice
	var ids := DisplayServer.tts_get_voices_for_language(OS.get_locale_language())
	if ids.is_empty():
		for v in DisplayServer.tts_get_voices():
			ids.append(str(v.get("id", "")))
	_voice = ids[0] if ids.size() else ""
	return _voice

# The agent's message grew (streaming): speak each paragraph once it's finished; `done` at the
# end of the answer speaks the rest. The spoken part is kept in the message as "_said".
static func feed(m: Dictionary, done := false, desk = null) -> void:
	if not on() or (desk != null and str(desk.ch.get("kind", "")) == "reader"):  # its answer is for the app
		m["_said"] = str(m.get("text", "")).length()  # nothing older starts when switched on later
		return
	var tx := str(m.get("text", ""))
	var from: int = int(m.get("_said", 0))
	var upto := tx.length() if done else tx.rfind("\n\n")
	if upto <= from:
		return
	m["_said"] = upto
	say(tx.substr(from, upto - from), m, desk)

static func say(md: String, m = null, desk = null) -> void:
	var words := plain(md)
	if words == "" or voice_id() == "":
		return
	if not _hooked:
		_hooked = true
		DisplayServer.tts_set_utterance_callback(DisplayServer.TTS_UTTERANCE_ENDED, _finished)
		DisplayServer.tts_set_utterance_callback(DisplayServer.TTS_UTTERANCE_CANCELED, _finished)
	var lit: bool = m != null and not is_same(m, _reading)
	for part in _parts(words):
		_last_id = _next_id
		_next_id += 1
		DisplayServer.tts_speak(part, voice_id(), volume, 1.0, 1.0, _last_id)
	if m != null:
		_reading = m
		_desk = weakref(desk) if desk != null else null
		if lit and desk != null:
			desk.changed.emit()

# Markdown to words worth hearing: links read as their text, web addresses and code left out,
# no stars, hashes or bullets.
static func plain(md: String) -> String:
	var s := md
	s = RegEx.create_from_string("(?s)```.*?(```|$)").sub(s, " ", true)
	s = RegEx.create_from_string("!?\\[([^\\]]*)\\]\\([^)]*\\)").sub(s, "$1", true)
	s = RegEx.create_from_string("https?://\\S+").sub(s, "", true)
	s = RegEx.create_from_string("(?m)^\\s{0,3}(#{1,6}|>|[-*+]|\\d+\\.)\\s+").sub(s, "", true)
	s = RegEx.create_from_string("[*_`~|]+").sub(s, "", true)
	s = RegEx.create_from_string("[ \\t]+").sub(s, " ", true)
	s = RegEx.create_from_string(" *\\n[ \\n]*").sub(s, "\n", true)
	return s.strip_edges()

# Long text in pieces at sentence ends, each under LONGEST.
static func _parts(s: String) -> Array:
	var out := []
	while s.length() > LONGEST:
		var cut := s.rfind(". ", LONGEST)
		cut = cut + 1 if cut > 0 else LONGEST
		out.append(s.substr(0, cut))
		s = s.substr(cut).strip_edges()
	if s != "":
		out.append(s)
	return out
