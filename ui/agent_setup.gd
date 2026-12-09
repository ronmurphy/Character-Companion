# The agent settings sheet (design C, mockups/shots/app/agent-setup-options.png): who answers in
# Ask (Claude Code on this computer, another ACP agent, an API key, or through my computer, coming),
# whether it may use the internet, and Test it. Opened from the gear on the character list, and
# from Ask when no agent is set up. Put it in a bottom sheet; it emits close_me and changed.
# On top, the free ways (ui/free_wizard.gd, the user's pick 2026-12-08): "Free, with an account of
# your own", Google Gemini and OpenRouter; the rest under OTHER WAYS. The host may set present
# (Callable(content) -> the dim to free) for OpenRouter's sheet.
extends VBoxContainer

signal close_me
signal changed

const K := preload("res://ui/kit.gd")
const Prefs := preload("res://core/agent_prefs.gd")
const Acp := preload("res://core/acp_link.gd")
const AgentDesk := preload("res://core/agent_desk.gd")
const AgentLink := preload("res://core/agent_link.gd")
const AgentMemory := preload("res://core/agent_memory.gd")
const FreeWizard := preload("res://ui/free_wizard.gd")
const FreeKeys := preload("res://core/free_keys.gd")

var t: Dictionary
var ch: Dictionary = {}  # opened from a character's Ask: its agent's name can be changed here
var present: Callable  # shows a card over everything (OpenRouter's sheet); returns what to free
var _free: VBoxContainer  # the free ways (kept across redraws)
var _scroll: ScrollContainer
var _body: VBoxContainer
var _scroll_v := 0
var _room := -1.0
var _a: Dictionary
var _cmd: LineEdit
var _model: LineEdit
var _context: LineEdit
var _key: LineEdit
var _base: LineEdit
var _host: LineEdit
var _name: LineEdit
var _test_lbl: Label
var _test_desk
var _test_t0 := 0

func _ready() -> void:
	add_theme_constant_override("separation", int(10 * K.S))
	_a = Prefs.get_all()
	_build()

func _build() -> void:
	if is_instance_valid(_free) and _free.get_parent() != null:
		_free.get_parent().remove_child(_free)  # kept: the rest is made again
	if is_instance_valid(_scroll):
		_scroll_v = _scroll.scroll_vertical  # a switch flipped near the bottom stays in view
	for c in get_children():
		remove_child(c)
		c.queue_free()
	var close := K.P({"fill": Color(0, 0, 0, 0)}, K.icon("close", t.text2, 14), [8, 6, 2, 6])
	K.on_tap(close, close_me.emit)
	add_child(K.HB(8, [K.expand(K.L("Agent", t.fh, 21, t.text)), K.center_v(close)]))
	# The rest scrolls, in a box no taller than the screen (less the keyboard): the free card made
	# the settings taller than a phone.
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	K.slim_scrollbar(_scroll, t)
	_body = K.VB(10)
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(_body)
	add_child(_scroll)
	_body.add_child(K.L("Who answers in Ask, and what it can reach.", t.fb, 13, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	# This character's agent's name (from the wizard pack, picked at random; the player can change it).
	if not ch.is_empty():
		var cur := AgentMemory.name_of(ch)
		_name = _field(cur, "Its name in the chat")
		var again := _chip("↻ Another", false, func():
			_save()
			AgentMemory.rename(ch, Prefs.random_name(AgentMemory.name_of(ch)))
			changed.emit()
			_build())
		_body.add_child(K.HB(8, [K.center_v(K.L("Name", t.fb, 15, t.text)), _name, K.center_v(again)]))
		_body.add_child(K.L("%s's agent. Each character's agent has its own name and files." % str(ch.get("identity", {}).get("name", "This character")).split(" ")[0], t.fb, 11, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	_body.add_child(_free_ways())
	_body.add_child(K.L("OTHER WAYS", t.fb, 11, t.text2))
	var pc := Acp.supported()
	var found := Acp.command_for("claude").size() > 0 if pc else false
	_body.add_child(_option("claude", "Claude Code on this computer",
		("Found · uses this computer's Claude sign-in" if found else "Not found: install Node.js, then npm install -g " + Acp.NPM_PACKAGE) if pc else "On a laptop or Chromebook only", pc))
	var acp := _option("acp", "Another ACP agent", "Codex (sign in with ChatGPT, free accounts too), Gemini CLI, Copilot… any agent that speaks ACP. Codex gets only this app's tools; other agents may still use their own to read this computer's files.", pc)
	if _a.kind == "acp":
		_cmd = _field(_a.acp_command, "Command, e.g. codex-acp (npm install -g @agentclientprotocol/codex-acp)")
		acp.get_meta("box").add_child(_cmd)
	_body.add_child(acp)
	var api := _option("api", "An API key", "Works on phones too, no computer needed; you pay the provider per use.", true)
	if _a.kind == "api" and not _free_on():
		var box: VBoxContainer = api.get_meta("box")
		var chips := K.HB(6)
		for p in Prefs.PROVIDERS:
			if not Prefs.PROVIDERS[p].get("free", false):  # those are in the free card
				chips.add_child(_chip(Prefs.PROVIDERS[p].label, _a.provider == p, _set_provider.bind(p)))
		chips.add_child(K.expand(K.gap(0)))
		box.add_child(chips)
		var def: Dictionary = Prefs.PROVIDERS.get(_a.provider, Prefs.PROVIDERS.anthropic)
		_model = _field(_a.model, "Model" + (": " + def.model if def.model != "" else ", e.g. gpt-5"))
		box.add_child(_model)
		if _a.provider != "anthropic":
			_base = _field(_a.base_url, "Address: " + def.base)
			box.add_child(_base)
		# When the chat gets near this, the agent writes its journal and starts fresh.
		_context = _field(_a.context, "Model's context, e.g. 32k (blank: %dk)" % (int(def.context) / 1000))
		box.add_child(_context)
		_key = _field("", "API key" + (" ············ (kept on this device)" if _a.has_key else ""))
		_key.secret = true
		box.add_child(_key)
		box.add_child(K.L("The key is kept in the app's own storage, encrypted with this device's id: safe from someone copying the file elsewhere, not from someone using this device.", t.fb, 11, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	_body.add_child(api)
	var relay := _option("relay", "Through my computer", "For phones and tablets: Plasma LLM on your computer, over Tailscale (Phone access on). Uses the computer's Claude; changes need your Yes, and its files go in Documents/Character Companion there.", true)
	if _a.kind == "relay":
		_host = _field(_a.relay_host, "Your computer's Tailscale name, e.g. my-laptop")
		relay.get_meta("box").add_child(_host)
		# The user's design, 2026-12-06: chats start on Sonnet; this lets the agent move up or down.
		relay.get_meta("box").add_child(_switch_row("Let the wizard choose its own thinking",
			"Chats start on Sonnet. On: the wizard may move to the quicker Haiku for simple lookups and back to Sonnet, and says so in the chat. Off: it stays on Sonnet.", "own_thinking"))
		relay.get_meta("box").add_child(_tools_row())
	_body.add_child(relay)
	# The internet switch.
	var sw := _switch(_a.internet)
	var net := K.HB(10, [K.expand(K.VB(2, [K.L("Internet", t.fb, 15, t.text),
		K.L("Let it look up the free rules (SRD 5.1 and 5.2), search the web with DuckDuckGo and read pages, always showing the source link.", t.fb, 12, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})])), K.center_v(sw)])
	K.on_tap(net, _flip_internet)
	_body.add_child(net)
	# The user, 2026-12-05: a short-answers option, and the clock in the gear menu.
	_body.add_child(_switch_row("Short answers", "Ask the agent to answer in a few sentences, unless you ask it for more.", "short"))
	_body.add_child(_switch_row("24-hour clock", "Times in the chat as 18:40 instead of 6:40 PM.", "clock24"))
	var test := K.P(t.roll_btn, K.L("Test it", t.fb, 15, t.accent, HORIZONTAL_ALIGNMENT_CENTER), [14, 8, 14, 8])
	K.on_tap(test, _test)
	_test_lbl = K.L("", t.fb, 13, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})
	_body.add_child(K.HB(10, [K.center_v(test), K.expand(K.center_v(_test_lbl))]))
	_fit_scroll.call_deferred(true)


# The free card: the two buttons, lit while one of them is the wizard. The buttons themselves
# (_free) are kept across redraws, so a Gemini page waiting for its key stays.
func _free_ways() -> Control:
	if not is_instance_valid(_free):
		_free = FreeWizard.new()
		_free.t = t
		_free.present = present
		_free.done.connect(func(_p):
			_a = Prefs.get_all()
			changed.emit()
			_build())
	else:
		if _free.get_parent() != null:
			_free.get_parent().remove_child(_free)
		_free.redraw.call_deferred()  # once it's back in the tree
	var on := _free_on()
	var head := K.VB(2, [K.L("Free, with an account of your own", t.fb, 15, t.accent),
		K.L("No computer needed. Pick one: the browser opens, you come back with a key.", t.fb, 12, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})])
	return K.P({"fill": Color(t.accent, 0.08 if on else 0.03), "radius": 12, "border": Color(t.accent, 0.7 if on else 0.4), "bw": 1.2},
		K.VB(10, [head, _free]), [12, 10, 12, 12])

# The scrolling part's height: all of it, or what the screen has room for.
func _fit_scroll(restore := false) -> void:
	if not is_instance_valid(_scroll) or not is_inside_tree():
		return
	await get_tree().process_frame  # the cards' padding counts only once they're drawn
	if not is_instance_valid(_scroll):
		return
	_room = _room_now()
	_scroll.custom_minimum_size.y = minf(_body.get_combined_minimum_size().y, _room)
	if restore:
		_scroll.scroll_vertical = _scroll_v

func _room_now() -> float:
	var kb := DisplayServer.virtual_keyboard_get_height() if DisplayServer.has_feature(DisplayServer.FEATURE_VIRTUAL_KEYBOARD) else 0
	var scale := get_viewport_rect().size.y / maxf(1.0, DisplayServer.window_get_size().y)
	# Less the title, the sheet's own padding and a little of the screen above it.
	return maxf(160 * K.S, get_viewport_rect().size.y - kb * scale - 150 * K.S)

func _process(_dt: float) -> void:
	if is_instance_valid(_scroll) and absf(_room_now() - _room) > 1.0:
		_fit_scroll()

func _free_on() -> bool:
	return _a.kind == "api" and Prefs.PROVIDERS.get(_a.provider, {}).get("free", false)

func _option(kind: String, title: String, sub: String, can: bool) -> Control:
	var on: bool = _a.kind == kind and not (kind == "api" and _free_on())
	var dot := K.drawn(Vector2(18, 18), func(c: Control):
		var r := 8 * K.S
		c.draw_arc(c.size / 2, r, 0, TAU, 32, t.accent if on else Color(t.text2, 0.6), 1.5 * K.S, true)
		if on:
			c.draw_circle(c.size / 2, r * 0.55, t.accent))
	var col: Color = t.text if can else Color(t.text2, 0.7)
	var head := K.HB(10, [K.center_v(dot), K.expand(K.VB(1, [K.L(title, t.fb, 15, col),
		K.L(sub, t.fb, 12, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})]))])
	var box := K.VB(8, [head])
	var st := {"fill": Color(t.accent, 0.08) if on else Color(0, 0, 0, 0), "radius": 12,
		"border": Color(t.accent, 0.7) if on else Color(t.text2, 0.25), "bw": 1.2}
	var card := K.P(st, box, [12, 10, 12, 10])
	card.set_meta("box", box)
	if can and not on:
		K.on_tap(head, func():
			_save()
			_a.kind = kind
			Prefs.set_values({"kind": kind})
			if kind == "api" and Prefs.PROVIDERS.get(_a.provider, {}).get("free", false):
				_a.merge({"provider": "anthropic", "model": "", "base_url": ""}, true)  # a paid key, not the free one
				Prefs.set_values({"provider": "anthropic", "model": "", "base_url": ""})
				_a.has_key = Prefs.api_key("anthropic") != ""
			changed.emit()
			_build())
	return card

func _switch_row(title: String, sub: String, key: String) -> Control:
	var on := bool(Prefs.value(key, false))
	var row := K.HB(10, [K.expand(K.VB(2, [K.L(title, t.fb, 15, t.text),
		K.L(sub, t.fb, 12, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})])), K.center_v(_switch(on))])
	K.on_tap(row, func():
		_save()
		Prefs.set_values({key: not on})
		if key == "short":
			changed.emit()  # the agent's instructions change
		_build())
	return row

# Protocol 34: the agent on the computer may use the app's tools ("" = not asked yet: off).
func _tools_row() -> Control:
	var on := str(Prefs.value("relay_tools", "")) == "yes"
	var row := K.HB(10, [K.expand(K.VB(2, [K.L("Let it use my characters", t.fb, 15, t.text),
		K.L("The agent on your computer can read the sheet, roll checks and ask to make changes (you still say Yes or No). New chats get it.", t.fb, 12, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})])), K.center_v(_switch(on))])
	K.on_tap(row, func():
		_save()
		Prefs.set_values({"relay_tools": "no" if on else "yes"})
		changed.emit()
		_build())
	return row

func _flip_internet() -> void:
	_save()
	_a.internet = not _a.internet
	Prefs.set_values({"internet": _a.internet})
	changed.emit()
	_build()

func _set_provider(p: String) -> void:
	_save()
	if p != _a.provider:
		_a.provider = p
		_a.model = ""
		_a.base_url = ""
		Prefs.set_values({"provider": p, "model": "", "base_url": ""})
		changed.emit()
	_build()

# Keep what's typed in the fields.
func _save() -> void:
	var d := {}
	if is_instance_valid(_cmd) and _cmd.text.strip_edges() != _a.acp_command:
		d.acp_command = _cmd.text.strip_edges()
	if is_instance_valid(_model) and _model.text.strip_edges() != _a.model:
		d.model = _model.text.strip_edges()
	if is_instance_valid(_host) and _host.text.strip_edges() != _a.relay_host:
		d.relay_host = _host.text.strip_edges()
	if is_instance_valid(_name) and not ch.is_empty() and _name.text.strip_edges() != "" and _name.text.strip_edges() != AgentMemory.name_of(ch):
		AgentMemory.rename(ch, _name.text)
		changed.emit()
	if is_instance_valid(_context) and _context.text.strip_edges() != _a.context:
		d.context = _context.text.strip_edges()
	if is_instance_valid(_base) and _base.text.strip_edges() != _a.base_url:
		d.base_url = _base.text.strip_edges()
	if d.size():
		Prefs.set_values(d)
		_a.merge(d, true)
	if is_instance_valid(_key) and _key.text.strip_edges() != "":
		Prefs.set_api_key(_key.text)
		_key.text = ""
		_a.has_key = true
		d.key = true
	if d.size():
		changed.emit()

func _exit_tree() -> void:
	_save()
	if is_instance_valid(_free) and _free.get_parent() == null:
		_free.free()
	if _test_desk != null:
		var n = AgentLink.running(_test_desk, get_tree())
		if n != null:
			n.stop()
			n.queue_free()

# Test it: a throwaway character asks for a one-word answer and times it.
func _test() -> void:
	_save()
	AgentLink.reset_all(get_tree())
	_test_desk = AgentDesk.new()
	_test_desk.ch = {"id": "agent-settings-test", "identity": {"name": "Test"}, "meta": {"rules": "2024"}}
	var link = AgentLink.for_desk(_test_desk, get_tree())
	if link == null:
		_say(AgentLink.why_not(), true)
		return
	_say("Asking…", false)
	_test_t0 = Time.get_ticks_msec()
	_test_desk.changed.connect(_test_check)
	link.prompt("This is a connection test from the app's settings. Reply with just: OK")

func _test_check() -> void:
	if _test_desk == null or _test_desk.busy:
		if _test_desk != null and str(_test_desk.status_text) != "":
			_say(str(_test_desk.status_text), false)
		return
	var said := ""
	var note := ""
	for m in _test_desk.messages:
		if m.who == "agent":
			said = str(m.text)
		elif m.who == "note":
			note = str(m.text)
	if said != "":
		_say("✓ answered in %.0f s" % ((Time.get_ticks_msec() - _test_t0) / 1000.0), false, true)
	elif note != "":
		_say(note, true)

func _say(msg: String, bad: bool, good := false) -> void:
	if is_instance_valid(_test_lbl):
		_test_lbl.text = msg
		_test_lbl.label_settings.font_color = t.danger if bad else (t.success if good else t.text2)

func _chip(text: String, on: bool, fn: Callable) -> Control:
	var st := {"fill": Color(t.accent, 0.18) if on else Color(0, 0, 0, 0), "radius": 10, "border": Color(t.accent, 0.6) if on else Color(t.text2, 0.4), "bw": 1.0}
	var c := K.P(st, K.L(text, t.fb, 12, t.accent if on else t.text2), [9, 5, 9, 5])
	K.on_tap(c, fn)
	return c

func _switch(on: bool) -> Control:
	return K.drawn(Vector2(40, 22), func(c: Control):
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(t.accent, 0.8) if on else Color(t.text2, 0.3)
		sb.set_corner_radius_all(int(11 * K.S))
		c.draw_style_box(sb, Rect2(Vector2.ZERO, c.size))
		var r := c.size.y / 2 - 3 * K.S
		c.draw_circle(Vector2(c.size.x - c.size.y / 2 if on else c.size.y / 2, c.size.y / 2), r, Color.WHITE))

func _field(text: String, placeholder: String) -> LineEdit:
	var le := LineEdit.new()
	le.text = text
	le.placeholder_text = placeholder
	var sb := StyleBoxFlat.new()
	sb.bg_color = t.field.fill
	sb.border_color = t.field.border
	sb.set_border_width_all(int(maxf(1, t.field.bw * K.S)))
	sb.set_corner_radius_all(int(t.field.radius * K.S))
	sb.set_content_margin_all(9 * K.S)
	for st in ["normal", "focus", "read_only"]:
		le.add_theme_stylebox_override(st, sb)
	le.add_theme_font_override("font", t.fb)
	le.add_theme_font_size_override("font_size", int(14 * K.S))
	le.add_theme_color_override("font_color", t.text)
	le.add_theme_color_override("font_placeholder_color", Color(t.text2, 0.7))
	le.add_theme_color_override("caret_color", t.accent)
	le.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	le.text_submitted.connect(func(_x): _save())
	return le
