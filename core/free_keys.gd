# The free ways to a wizard (the user, 2026-12-08: "choose a provider > login > web browser log
# in"; they picked C): Google Gemini with a free key from Google AI Studio, or OpenRouter's free
# models with a log-in in the browser or a pasted key. The screens are in ui/free_wizard.gd.
#
# OpenRouter's log-in is OAuth with PKCE: the browser goes to openrouter.ai/auth with a challenge
# and comes back to http://localhost:<port>/?code=…, where this app listens (only on this device,
# for ten minutes); the code and the verifier then buy a key (POST /api/v1/auth/keys). On a phone
# the app may be paused while the browser is in front: the browser waits, and the app answers when
# the player comes back to it.
extends RefCounted

const Prefs := preload("res://core/agent_prefs.gd")

const GEMINI_KEYS := "https://aistudio.google.com/apikey"
const GEMINI_MODELS := "https://generativelanguage.googleapis.com/v1beta/models?pageSize=1000"
const OR_AUTH := "https://openrouter.ai/auth"
const OR_EXCHANGE := "https://openrouter.ai/api/v1/auth/keys"
const OR_KEY_INFO := "https://openrouter.ai/api/v1/key"
const OR_KEYS := "https://openrouter.ai/keys"
const LOGIN_MS := 10 * 60 * 1000  # OpenRouter's codes last ten minutes

# Opens a page in the browser. Tests set opened to an Array: the address goes there instead.
static var opened = null

static func open(url: String) -> void:
	if opened is Array:
		opened.append(url)
	else:
		OS.shell_open(url)

# "gemini", "openrouter" or "" for what's typed or on the clipboard.
static func which(s: String) -> String:
	var k := s.strip_edges()
	if k.begins_with("AIza") and k.length() >= 35 and k.length() <= 45 and _plain(k):
		return "gemini"
	if k.begins_with("sk-or-") and k.length() >= 30 and k.length() <= 120 and _plain(k):
		return "openrouter"
	return ""

# Could this be the provider's key? OpenRouter's always start sk-or-. Google's started AIza, but
# newer ones don't (the user's, 2026-12-08, from the same key page), so for Gemini anything
# key-shaped will do: one word of 20 to 200 letters, digits and - _ . with a letter and a digit.
# Google's own check (check()) then says whether it works.
static func key_for(s: String, provider: String) -> bool:
	var k := s.strip_edges()
	var w := which(k)
	if provider == "openrouter" or w != "":
		return w == provider
	return k.length() >= 20 and k.length() <= 200 and RegEx.create_from_string("^[A-Za-z0-9_\\-.]+$").search(k) != null \
		and RegEx.create_from_string("[0-9]").search(k) != null and RegEx.create_from_string("[A-Za-z]").search(k) != null

static func _plain(k: String) -> bool:
	var re := RegEx.create_from_string("^[A-Za-z0-9_\\-]+$")
	return re.search(k) != null

# A key shown without giving it away: AIza··········k3Qf
static func masked(k: String) -> String:
	k = k.strip_edges()
	return k.left(4) + "··········" + k.right(4) if k.length() > 10 else "··········"

# Use this key: the agent becomes this provider's, with its usual model and address.
static func use_key(provider: String, key: String, model := "") -> void:
	Prefs.set_values({"kind": "api", "provider": provider, "model": model, "base_url": ""})
	Prefs.set_api_key(key, provider)

# Is this free provider the one in use now?
static func in_use(provider: String) -> bool:
	var a := Prefs.get_all()
	return a.kind == "api" and a.provider == provider and Prefs.api_key(provider) != ""

# ---------- checking a key ----------

# Asks the provider whether the key works, without using up any of the free questions:
# cb.call(result, model): result "ok", "refused" or "unknown" (no answer: no internet?);
# for Gemini, model is the newest Flash this key can use ("" to keep the usual one).
static func check(parent: Node, provider: String, key: String, cb: Callable) -> void:
	var http := HTTPRequest.new()
	http.timeout = 20.0
	parent.add_child(http)
	http.request_completed.connect(func(result: int, code: int, _h, body: PackedByteArray):
		http.queue_free()
		if result != HTTPRequest.RESULT_SUCCESS or code >= 500 or code == 0:
			cb.call("unknown", "")
		elif code == 200:
			cb.call("ok", _first_model(JSON.parse_string(body.get_string_from_utf8())) if provider == "gemini" else "")
		elif code in [400, 401, 403]:
			cb.call("refused", "")
		else:
			cb.call("unknown", ""))
	var err: int
	if provider == "gemini":
		err = http.request(GEMINI_MODELS, PackedStringArray(["x-goog-api-key: " + key.strip_edges()]))
	else:
		err = http.request(OR_KEY_INFO, PackedStringArray(["Authorization: Bearer " + key.strip_edges()]))
	if err != OK:
		http.queue_free()
		cb.call("unknown", "")

# A Gemini key's first model: the list is kept for the chooser (Prefs.speeds), and the quickest
# comes first (the user, 2026-12-08: "this api flash is too slow").
static func _first_model(d) -> String:
	var names := gemini_names(d)
	if names.is_empty():
		return pick_gemini_model(d)
	Prefs.set_models("gemini", names)
	var sp := Prefs.speeds("gemini")
	return str(sp[0].model) if sp.size() else pick_gemini_model(d)

# The models in Gemini's list that can chat (generateContent), without "models/".
static func gemini_names(d) -> Array:
	var names := []
	if not (d is Dictionary) or not (d.get("models") is Array):
		return names
	for m in d.models:
		if m is Dictionary:
			var ways = m.get("supportedGenerationMethods", ["generateContent"])
			if ways is Array and "generateContent" in ways:
				names.append(str(m.get("name", "")).trim_prefix("models/"))
	return names

# The list again, for a key set up before the chooser (no free question used): cb.call() after.
static func refresh_models(parent: Node, provider: String, cb: Callable) -> void:
	if provider != "gemini" or Prefs.api_key("gemini") == "":
		return
	var http := HTTPRequest.new()
	http.timeout = 20.0
	parent.add_child(http)
	http.request_completed.connect(func(result: int, code: int, _h, body: PackedByteArray):
		http.queue_free()
		if result == HTTPRequest.RESULT_SUCCESS and code == 200:
			var names := gemini_names(JSON.parse_string(body.get_string_from_utf8()))
			if names.size():
				Prefs.set_models("gemini", names)
				cb.call())
	if http.request(GEMINI_MODELS, PackedStringArray(["x-goog-api-key: " + Prefs.api_key("gemini")])) != OK:
		http.queue_free()

# From Gemini's list of models: "gemini-flash-latest" if it's there (Google gives two weeks'
# notice before it moves), else the newest plain Flash ("gemini-3.8-flash"), else "".
static func pick_gemini_model(d) -> String:
	if not (d is Dictionary) or not (d.get("models") is Array):
		return ""
	var names := gemini_names(d)
	if "gemini-flash-latest" in names:
		return "gemini-flash-latest"
	var best := ""
	var best_v := -1.0
	var re := RegEx.create_from_string("^gemini-(\\d+(?:\\.\\d+)?)-flash$")
	for n in names:
		var r := re.search(n)
		if r != null and float(r.get_string(1)) > best_v:
			best_v = float(r.get_string(1))
			best = n
	return best

# ---------- OpenRouter's log-in (PKCE) ----------

static func b64url(raw: PackedByteArray) -> String:
	return Marshalls.raw_to_base64(raw).replace("+", "-").replace("/", "_").trim_suffix("=").trim_suffix("=")

static func pkce() -> Dictionary:
	var verifier := b64url(Crypto.new().generate_random_bytes(32))
	var h := HashingContext.new()
	h.start(HashingContext.HASH_SHA256)
	h.update(verifier.to_utf8_buffer())
	return {"verifier": verifier, "challenge": b64url(h.finish())}

static func auth_url(callback: String, challenge: String) -> String:
	return "%s?callback_url=%s&code_challenge=%s&code_challenge_method=S256" % [OR_AUTH, callback.uri_encode(), challenge]

# The log-in waiting for the browser: one at a time, kept on the tree's root so it carries on
# while the screens change. It saves the key itself (the player may have closed Ask meanwhile).
static func login(tree: SceneTree) -> Node:
	var old := tree.root.get_node_or_null("OpenRouterLogin")
	if old != null:
		old.stop()
		old.free()
	var n: Node = load("res://core/free_login.gd").new()
	n.name = "OpenRouterLogin"
	tree.root.add_child(n)
	return n

static func login_running(tree: SceneTree) -> Node:
	var n := tree.root.get_node_or_null("OpenRouterLogin")
	return n if n != null and n.waiting() else null
