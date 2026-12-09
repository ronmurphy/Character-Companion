# The free ways to a wizard (the user's pick C, 2026-12-08, mockups/shots/app/wizard-free-setup-options.jpg):
# two buttons, Google Gemini and OpenRouter. Shown in Ask when no wizard is set up (ui/ask_chat.gd),
# and as the "Free, with an account of your own" card on top of the agent settings (ui/agent_setup.gd).
#   Gemini: opens Google's key page in the browser; back in the app, a key on the clipboard is
#     offered ("Found a key on the clipboard · Use it"), or one can be pasted.
#   OpenRouter: a sheet saying what it is, the free allowance and how; "Log in with OpenRouter"
#     (the browser, then back here: core/free_login.gd), or paste a key.
# A key is checked with the provider before it's used (that uses none of the free questions).
# The host sets t, and optionally intro, outro, other (a Callable: "Other ways ›") and present
# (a Callable(content) -> the dim to free, for the OpenRouter sheet; without it, the sheet shows in
# place). It emits done(provider) once a key is in use.
extends VBoxContainer

const K := preload("res://ui/kit.gd")
const Prefs := preload("res://core/agent_prefs.gd")
const FreeKeys := preload("res://core/free_keys.gd")

signal done(provider: String)

var t: Dictionary
var intro := ""
var outro := ""
var other: Callable
var present: Callable

var page := "pick"  # pick | gemini | openrouter (the sheet, in place)
var _found := {}  # provider -> a key seen on the clipboard
var _status := {}  # provider -> [text, "bad" | "good" | ""]
var _sheet_dim: Control
var _sheet_box: VBoxContainer
var _field := {}  # provider -> LineEdit
var _login_seen: Node
var _asked_models := false  # the key's model list asked for once (a key set up before the chooser)

func _ready() -> void:
	add_theme_constant_override("separation", int(10 * K.S))
	_build()

# Redraw (the host's settings changed: which one is in use).
func redraw() -> void:
	_build()

func _build() -> void:
	_keep_typed()
	for c in get_children():
		remove_child(c)
		c.queue_free()
	_watch_login()
	match page:
		"gemini":
			_fill_gemini(self)
		"openrouter":
			_fill_openrouter(self, false)
		_:
			_fill_pick(self)

# ---------- the two buttons ----------

func _fill_pick(box: VBoxContainer) -> void:
	if intro != "":
		box.add_child(K.L(intro, t.fb, 14, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	var g_sub := "your Google account · a free key"
	if FreeKeys.in_use("gemini"):
		g_sub = "in use · " + FreeKeys.masked(Prefs.api_key("gemini"))
	box.add_child(_big("G", "Google Gemini", g_sub, _gemini, FreeKeys.in_use("gemini")))
	if FreeKeys.in_use("gemini"):
		box.add_child(_speeds("gemini"))
	var o_sub := "free models · a free OpenRouter account"
	if FreeKeys.in_use("openrouter"):
		o_sub = "in use · free models"
	elif FreeKeys.login_running(get_tree()) != null:
		o_sub = "waiting for the log-in in your browser…"
	box.add_child(_big("OR", "OpenRouter", o_sub, _openrouter, FreeKeys.in_use("openrouter")))
	if other.is_valid():
		var o := K.L("Other ways (a paid key, your computer) ›", t.fb, 13, t.accent)
		K.on_tap(o, other)
		box.add_child(o)
	if outro != "":
		box.add_child(K.gap(4))
		box.add_child(K.L(outro, t.fb, 13, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))

func _big(letters: String, title: String, sub: String, fn: Callable, on := false) -> Control:
	var disc := K.P({"fill": t.accent if letters == "G" else Color(t.accent, 0.22), "radius": 19},
		K.L(letters, t.fh, 15 if letters.length() == 1 else 13, t.bg.fill2 if letters == "G" else t.accent, HORIZONTAL_ALIGNMENT_CENTER), [0, 0, 0, 0])
	disc.custom_minimum_size = Vector2(38, 38) * K.S
	var words := K.VB(1, [K.L(title, t.fb, 16, t.text), K.L(sub, t.fb, 12, t.success if on else t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})])
	var row := K.HB(12, [K.center_v(disc), K.expand(K.center_v(words)), K.center_v(K.icon("chevron", t.accent, 12))])
	var card := K.P({"fill": Color(t.accent, 0.10 if on else 0.05), "radius": 12, "border": Color(t.accent, 0.8 if on else 0.55), "bw": 1.2 if on else 1.0}, row, [12, 10, 12, 10])
	K.on_tap(card, fn)
	return card

# The model chooser under the provider in use (the user's pick A, 2026-12-08, of
# mockups/shots/app/wizard-model-options.jpg): Quickest, Balanced, Smartest. The same choices are
# behind the model's name in Ask (ui/ask_chat.gd).
func _speeds(provider: String) -> Control:
	if Prefs.models_known(provider).is_empty() and not _asked_models:
		_asked_models = true
		FreeKeys.refresh_models(self, provider, _build)
	var sps := Prefs.speeds(provider)
	if sps.is_empty():
		return K.gap(0)
	var now := Prefs.speed_now()
	var row := K.HB(6)
	for sp in sps:
		var on: bool = not now.is_empty() and now.model == sp.model
		var st := {"fill": Color(t.accent, 0.18) if on else Color(0, 0, 0, 0), "radius": 10, "border": Color(t.accent, 0.7) if on else Color(t.text2, 0.4), "bw": 1.2 if on else 1.0}
		var c := K.P(st, K.VB(1, [K.L(sp.label, t.fb, 13, t.accent if on else t.text, HORIZONTAL_ALIGNMENT_CENTER), K.L(sp.short, t.fb, 10, t.text2, HORIZONTAL_ALIGNMENT_CENTER)]), [8, 6, 8, 6])
		c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		K.on_tap(c, _pick_speed.bind(sp.model))
		row.add_child(c)
	var note := "%s: %s" % [now.model, now.note] if not now.is_empty() else "Pick how the wizard answers: quicker, or more careful."
	return K.P({"fill": Color(0, 0, 0, 0)}, K.VB(6, [K.L("MODEL", t.fb, 11, t.text2), row,
		K.L(note, t.fb, 12, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})]), [6, 2, 6, 4])

func _pick_speed(model: String) -> void:
	load("res://core/agent_link.gd").set_model(get_tree(), model)
	_build()

# ---------- Gemini ----------

func _gemini() -> void:
	page = "gemini"
	# No key yet: straight to Google's key page (the user: "pass them through their web browser to
	# that exact prompt"). With one from before, the page offers it first.
	if Prefs.api_key("gemini") == "":
		FreeKeys.open(FreeKeys.GEMINI_KEYS)
	_build()

func _fill_gemini(box: VBoxContainer) -> void:
	box.add_child(_head("Google Gemini", func():
		page = "pick"
		_build()))
	var before := Prefs.api_key("gemini")
	if before != "" and not FreeKeys.in_use("gemini"):
		box.add_child(_offer("Your key from before", FreeKeys.masked(before), func(): _try("gemini", before)))
	for line in ["1  Google's key page opens in your browser (sign in with your Google account).",
			"2  Tap Create API key, then Copy.", "3  Come back here."]:
		box.add_child(K.L(line, t.fb, 13, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	var again := K.L("Open Google's key page" + (" again" if before == "" else ""), t.fb, 13, t.accent)
	K.on_tap(again, func(): FreeKeys.open(FreeKeys.GEMINI_KEYS))
	box.add_child(again)
	if _found.has("gemini"):
		box.add_child(_offer("Found a key on the clipboard", FreeKeys.masked(_found.gemini), func(): _try("gemini", _found.gemini)))
	box.add_child(_paste_row("gemini", "Or paste your key here"))  # no line above it: fits a phone's Ask
	_status_line(box, "gemini")
	box.add_child(K.L("Google's free allowance is small and changes; Google may use free chats to improve its products.", t.fb, 11, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))

# ---------- OpenRouter ----------

func _openrouter() -> void:
	if present.is_valid():
		_sheet_box = K.VB(10)
		_sheet_dim = present.call(_sheet_box)
		_sheet_box.tree_exited.connect(_sheet_gone)
		_fill_openrouter(_sheet_box, true)
	else:
		page = "openrouter"
		_build()

func _sheet_gone() -> void:
	_keep_typed()
	_sheet_box = null
	_field.erase("openrouter")

func _refill_sheet() -> void:
	if not is_instance_valid(_sheet_box):
		return
	_keep_typed()
	for c in _sheet_box.get_children():
		_sheet_box.remove_child(c)
		c.queue_free()
	_fill_openrouter(_sheet_box, true)

func _close_sheet() -> void:
	if is_instance_valid(_sheet_dim):
		_sheet_dim.queue_free()
	_sheet_dim = null

func _fill_openrouter(box: VBoxContainer, in_sheet: bool) -> void:
	if in_sheet:
		var close := K.P({"fill": Color(0, 0, 0, 0)}, K.icon("close", t.text2, 14), [8, 6, 2, 6])
		K.on_tap(close, _close_sheet)
		box.add_child(K.HB(8, [K.expand(K.L("OpenRouter", t.fh, 21, t.accent)), K.center_v(close)]))
	else:
		box.add_child(_head("OpenRouter", func():
			page = "pick"
			_build()))
	box.add_child(K.L("A website that lets apps like this one use AI models. Many of them are free.", t.fb, 14, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	box.add_child(K.L("You need a free OpenRouter account (you can sign up with Google). With no credits added, nothing can ever be charged.", t.fb, 12, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	box.add_child(K.L("Free: 50 requests a day. One answer often takes 2 to 4, so about 15 to 25 questions a day.", t.fb, 12, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	box.add_child(K.L("HOW", t.fb, 11, t.text2))
	for line in ["1  Tap Log in below: your browser opens.", "2  Sign in, or make an account.",
			"3  Tap Authorize.", "4  Come back here: the wizard is ready."]:
		box.add_child(K.L(line, t.fb, 13, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	var waiting := FreeKeys.login_running(get_tree()) != null
	var btn := K.P({"fill": t.accent, "radius": 14}, K.L("Log in again" if waiting else "Log in with OpenRouter", t.fb, 16, t.bg.fill2, HORIZONTAL_ALIGNMENT_CENTER), [14, 10, 14, 10])
	K.on_tap(btn, _log_in)
	box.add_child(btn)
	_status_line(box, "openrouter")
	if _found.has("openrouter"):
		box.add_child(_offer("Found a key on the clipboard", FreeKeys.masked(_found.openrouter), func(): _try("openrouter", _found.openrouter)))
	var keys := K.L("Or paste a key from openrouter.ai/keys:", t.fb, 12, t.text2)
	K.on_tap(keys, func(): FreeKeys.open(FreeKeys.OR_KEYS))
	box.add_child(keys)
	box.add_child(_paste_row("openrouter", "sk-or-v1-…"))

func _log_in() -> void:
	var n := FreeKeys.login(get_tree())
	var url: String = n.begin()
	if url == "":
		_say("openrouter", "Couldn't start the log-in on this device. Paste a key instead.", "bad")
		return
	_watch_login()
	_say("openrouter", "Waiting for OpenRouter in your browser… Come back here when it says Authorize is done.", "")
	FreeKeys.open(url)

# Follow the log-in, if one is running, so this card hears when it's done.
func _watch_login() -> void:
	var n := FreeKeys.login_running(get_tree())
	if n == null or n == _login_seen:
		return
	_login_seen = n
	n.done.connect(_login_done)
	n.failed.connect(_login_failed)

func _login_done(_key: String) -> void:
	_say("openrouter", "✓ Logged in: your wizard is ready.", "good")
	_finish("openrouter")

func _login_failed(why: String) -> void:
	_say("openrouter", why, "bad")

# ---------- keys ----------

func _try(provider: String, key: String) -> void:
	key = key.strip_edges()
	var who := "Google" if provider == "gemini" else "OpenRouter"
	if not FreeKeys.key_for(key, provider):
		_say(provider, "That doesn't look like a key. Copy it again from Google's key page (its Copy button)." if provider == "gemini" else "That doesn't look like an OpenRouter key (they start with sk-or-).", "bad")
		return
	_say(provider, "Checking the key with %s…" % who, "")
	FreeKeys.check(self, provider, key, func(res: String, model: String):
		if not is_instance_valid(self):
			return
		if res == "refused":
			_say(provider, "%s refused that key. Copy it again from the key page." % who, "bad")
			return
		FreeKeys.use_key(provider, key, model)
		_found.erase(provider)
		if is_instance_valid(_field.get(provider)):
			_field[provider].text = ""
		_say(provider, "✓ Your wizard is ready." + (" (The key couldn't be checked just now: no internet?)" if res == "unknown" else ""), "good")
		_finish(provider))

# Done: the message stays a moment, then the host moves on.
func _finish(provider: String) -> void:
	get_tree().create_timer(1.2).timeout.connect(_finished.bind(provider))

func _finished(provider: String) -> void:
	_close_sheet()
	page = "pick"
	_status.clear()
	_build()
	done.emit(provider)

func _say(provider: String, text: String, kind: String) -> void:
	_status[provider] = [text, kind]
	if provider == "openrouter" and is_instance_valid(_sheet_box):
		_refill_sheet()
	elif page == provider or page == "pick" and provider == "openrouter":
		_build()

func _status_line(box: VBoxContainer, provider: String) -> void:
	if not _status.has(provider):
		return
	var s: Array = _status[provider]
	box.add_child(K.L(s[0], t.fb, 13, t.danger if s[1] == "bad" else (t.success if s[1] == "good" else t.text2), HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))

# Back in the app (from the browser): a key on the clipboard is offered, for the page that's open.
func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_IN or what == NOTIFICATION_APPLICATION_RESUMED:
		if page == "gemini" or is_instance_valid(_sheet_box) or page == "openrouter":
			get_tree().create_timer(0.4).timeout.connect(_check_clipboard)

func _check_clipboard() -> void:
	if is_inside_tree() and DisplayServer.has_feature(DisplayServer.FEATURE_CLIPBOARD):
		clipboard_seen(DisplayServer.clipboard_get())

# What's on the clipboard (tests call this with their own).
func clipboard_seen(text: String) -> void:
	var c := text.strip_edges()
	var p := FreeKeys.which(c)
	if p == "" and page == "gemini" and FreeKeys.key_for(c, "gemini"):
		p = "gemini"  # a newer Google key, not starting AIza
	if p == "" or _found.get(p, "") == c or Prefs.api_key(p) == c and FreeKeys.in_use(p):
		return
	if p == "gemini" and page == "gemini":
		_found.gemini = c
		_build()
	elif p == "openrouter" and (is_instance_valid(_sheet_box) or page == "openrouter"):
		_found.openrouter = c
		if is_instance_valid(_sheet_box):
			_refill_sheet()
		else:
			_build()

# ---------- bits ----------

func _head(title: String, back: Callable) -> Control:
	var b := K.P({"fill": Color(0, 0, 0, 0)}, K.L("‹", t.fb, 22, t.accent), [2, 0, 8, 0])
	K.on_tap(b, back)
	return K.HB(6, [K.center_v(b), K.expand(K.center_v(K.L(title, t.fh, 18, t.accent)))])

func _offer(title: String, masked: String, fn: Callable) -> Control:
	var use := K.P({"fill": t.accent, "radius": 14}, K.L("Use it", t.fb, 13, t.bg.fill2, HORIZONTAL_ALIGNMENT_CENTER), [12, 5, 12, 5])
	K.on_tap(use, fn)
	var words := K.VB(1, [K.L(title, t.fb, 13, t.accent), K.L(masked, t.fb, 12, t.text2)])
	return K.P({"fill": Color(t.accent, 0.10), "radius": 10, "border": Color(t.accent, 0.8), "bw": 1.2},
		K.HB(8, [K.expand(K.center_v(words)), K.center_v(use)]), [10, 8, 10, 8])

func _paste_row(provider: String, ph: String) -> Control:
	var le := LineEdit.new()
	le.placeholder_text = ph
	le.secret = true
	le.text = str(get_meta("typed_" + provider, ""))
	K.field(le, t, 14, 9)
	le.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	le.text_submitted.connect(func(x: String): _try(provider, x))
	_field[provider] = le
	var use := K.P({"fill": Color(0, 0, 0, 0), "radius": 12, "border": Color(t.accent, 0.6), "bw": 1.0}, K.L("Use it", t.fb, 13, t.accent, HORIZONTAL_ALIGNMENT_CENTER), [12, 6, 12, 6])
	K.on_tap(use, func(): _try(provider, le.text))
	return K.HB(8, [le, K.center_v(use)])

# What's typed in a paste field survives a redraw.
func _keep_typed() -> void:
	for p in _field:
		if is_instance_valid(_field[p]):
			set_meta("typed_" + p, _field[p].text)
