# Which agent answers in the Ask chat, set from the gear on the character list (ui/agent_setup.gd).
#   claude: Claude Code on this computer (its ACP adapter; uses the computer's Claude sign-in)
#   acp:    another ACP agent on this computer: a command and its arguments
#   api:    an API key (Anthropic, or any OpenAI-compatible service), works on phones too
#   relay:  through my computer: Plasma LLM over Tailscale (core/plasma_link.gd)
#   none:   not set up
# The API key is kept apart, in a file encrypted with a password made from this device's id.
# That stops someone who copies the file to another device, not someone using this device.
extends RefCounted

# Tests give their own (CC_AGENT_CFG), so they never touch the app's settings or key.
static var PATH: String = OS.get_environment("CC_AGENT_CFG") if OS.get_environment("CC_AGENT_CFG") != "" else "user://agent.cfg"
static var KEY_PATH: String = PATH.get_basename() + "_key.cfg"
const KINDS := ["claude", "acp", "api", "relay"]
# The agent's name pool: each character's agent gets one at random (core/agent_memory.gd); the
# player can change it in the agent settings. The names and their pictures come from the wizard
# pack (packs/wizards: names.json and <name>.png), kept on the computer that builds the app and
# never published (the user, 2026-12-08). Without it every agent is "Wizard", with one picture.
const PACK := "res://packs/wizards"
const DEFAULT_NAME := "Wizard"
const DEFAULT_PIC := "res://art/wizard.png"
static var _names: Array = []

static func wizards() -> Array:
	if _names.is_empty():
		var f := PACK + "/names.json"
		var d = JSON.parse_string(FileAccess.get_file_as_string(f)) if FileAccess.file_exists(f) else null
		_names = d.names if d is Dictionary and d.get("names") is Array and not (d.names as Array).is_empty() else [DEFAULT_NAME]
	return _names

# A wizard's picture: the pack's, else the one picture.
static func wizard_pic(id: String) -> String:
	var p := "%s/%s.png" % [PACK, id.to_lower()]
	return p if ResourceLoader.exists(p) else DEFAULT_PIC
const PROVIDERS := {
	"anthropic": {"label": "Anthropic (Claude)", "base": "https://api.anthropic.com", "model": "claude-sonnet-5-5", "context": 200000},
	"openai": {"label": "OpenAI-compatible", "base": "https://api.openai.com/v1", "model": "", "context": 128000},
	# The free ways (ui/free_wizard.gd, the user's pick C, 2026-12-08): both OpenAI-compatible.
	# Gemini: a free key from Google AI Studio. OpenRouter: openrouter/free picks a free model that
	# can use tools, for each request (free models only, never charged).
	"gemini": {"label": "Google Gemini", "base": "https://generativelanguage.googleapis.com/v1beta/openai", "model": "gemini-flash-latest", "context": 128000, "free": true},
	"openrouter": {"label": "OpenRouter", "base": "https://openrouter.ai/api/v1", "model": "openrouter/free", "context": 64000, "free": true},
}

static func _cf() -> ConfigFile:
	var cf := ConfigFile.new()
	cf.load(PATH)
	return cf

static func get_all() -> Dictionary:
	var cf := _cf()
	var kind := str(cf.get_value("agent", "kind", "none"))
	return {
		"kind": kind if kind in KINDS else "none",
		"internet": bool(cf.get_value("agent", "internet", true)),
		"acp_command": str(cf.get_value("agent", "acp_command", "")),
		"provider": str(cf.get_value("agent", "provider", "anthropic")),
		"base_url": str(cf.get_value("agent", "base_url", "")),
		"model": str(cf.get_value("agent", "model", "")),
		"relay_host": str(cf.get_value("agent", "relay_host", "")),
		"context": str(cf.get_value("agent", "context", "")),  # the API model's context, as typed ("" = the provider's usual)
		"short": bool(cf.get_value("agent", "short", false)),  # ask the agent for short answers
		"clock24": bool(cf.get_value("agent", "clock24", false)),  # times in the chat: 18:40, not 6:40 PM
		# Through my computer (the user, 2026-12-06): chats start on Sonnet; with this on, a model
		# switch the agent suggests just happens (and the chat says so); off, it stays on Sonnet.
		"own_thinking": bool(cf.get_value("agent", "own_thinking", false)),
		# Through my computer, protocol 34: may the agent there use this app's tools? "" = not asked yet.
		"relay_tools": str(cf.get_value("agent", "relay_tools", "")),
		# Read the agent's answers aloud (core/agent_voice.gd): the Ask header's speaker, or the voice tool.
		"voice": bool(cf.get_value("agent", "voice", false)),
		"short_before_voice": bool(cf.get_value("agent", "short_before_voice", false)),  # "short" as it was before voice on
		"has_key": api_key() != "",
	}

static func value(key: String, def = null):
	return get_all().get(key, def)

static func set_values(d: Dictionary) -> void:
	var cf := _cf()
	for k in d:
		if k in ["kind", "internet", "acp_command", "provider", "base_url", "model", "relay_host", "context", "short", "clock24", "own_thinking", "relay_tools", "voice", "short_before_voice"]:
			cf.set_value("agent", k, d[k])
	cf.save(PATH)

# This install's id towards Plasma LLM (protocol 34's serverId): made once, kept while installed.
static func server_id() -> String:
	var cf := _cf()
	var id := str(cf.get_value("agent", "server_id", ""))
	if id == "":
		id = "charcompanion:" + Crypto.new().generate_random_bytes(12).hex_encode()
		cf.set_value("agent", "server_id", id)
		cf.save(PATH)
	return id

static func _pass() -> String:
	return "character-companion:" + OS.get_unique_id()

# Each provider keeps its own key ("key_gemini"…), so going from a free key to a paid one and back
# loses neither. "key" is from before that: the Anthropic or OpenAI-compatible key.
static func api_key(provider := "") -> String:
	var cf := _keys()
	var p := provider if provider != "" else str(_cf().get_value("agent", "provider", "anthropic"))
	var k := str(cf.get_value("agent", "key_" + p, ""))
	if k == "" and p in ["anthropic", "openai"]:
		k = str(cf.get_value("agent", "key", ""))
	return k

static func _keys() -> ConfigFile:
	var cf := ConfigFile.new()
	if FileAccess.file_exists(KEY_PATH) and cf.load_encrypted_pass(KEY_PATH, _pass()) != OK:
		cf = ConfigFile.new()
	return cf

static func set_api_key(k: String, provider := "") -> void:
	var cf := _keys()
	var p := provider if provider != "" else str(_cf().get_value("agent", "provider", "anthropic"))
	if k.strip_edges() == "":
		if cf.has_section_key("agent", "key_" + p):
			cf.erase_section_key("agent", "key_" + p)
		if p in ["anthropic", "openai"] and cf.has_section_key("agent", "key"):
			cf.erase_section_key("agent", "key")
	else:
		cf.set_value("agent", "key_" + p, k.strip_edges())
	if not cf.has_section("agent") or cf.get_section_keys("agent").is_empty():
		if FileAccess.file_exists(KEY_PATH):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(KEY_PATH))
		return
	cf.save_encrypted_pass(KEY_PATH, _pass())

# The model and address to use for API mode, with the provider's defaults filled in.
static func api_target() -> Dictionary:
	var a := get_all()
	var p: Dictionary = PROVIDERS.get(a.provider, PROVIDERS.anthropic)
	return {"provider": a.provider if PROVIDERS.has(a.provider) else "anthropic",
		"base": (a.base_url if a.base_url != "" else p.base).trim_suffix("/"),
		"model": a.model if a.model != "" else p.model, "key": api_key(),
		"context": context_tokens(a.context, int(p.context))}

# "32", "32k", "32000", "1M" → tokens; anything else → def. Small numbers are thousands.
static func context_tokens(typed: String, def: int) -> int:
	var t := typed.strip_edges().to_lower().replace(",", "").replace(" ", "")
	var mul := 1000.0
	if t.ends_with("k"):
		t = t.trim_suffix("k")
	elif t.ends_with("m"):
		t = t.trim_suffix("m")
		mul = 1000000.0
	if not t.is_valid_float() or float(t) <= 0:
		return def
	var n := float(t) * (mul if float(t) < 10000 else 1.0)
	return clampi(int(n), 4000, 10000000)

# The command line for kind "acp", split like a shell would for simple cases ("…" groups words).
static func split_command(line: String) -> Array:
	var out := []
	var cur := ""
	var quote := ""
	var has := false
	for c in line:
		if quote != "":
			if c == quote:
				quote = ""
			else:
				cur += c
		elif c == "\"" or c == "'":
			quote = c
			has = true
		elif c == " " or c == "\t":
			if cur != "" or has:
				out.append(cur)
			cur = ""
			has = false
		else:
			cur += c
	if cur != "" or has:
		out.append(cur)
	return out

# A short line for the gear's status dot and the chat: what's set up.
static func summary(a := {}) -> String:
	if a.is_empty():
		a = get_all()
	match str(a.kind):
		"claude": return "Claude Code on this computer"
		"acp": return "ACP agent: " + (str(split_command(str(a.acp_command))[0]).get_file() if str(a.acp_command).strip_edges() != "" else "no command yet")
		"api":
			var t := api_target()
			return "%s · %s" % [PROVIDERS.get(t.provider, {}).get("label", t.provider), t.model if t.model != "" else "no model yet"]
		"relay": return "Through my computer" + (": " + str(a.relay_host) if str(a.relay_host) != "" else "")
	return "No agent set up"

static func random_name(not_this := "") -> String:
	var pool := wizards().filter(func(n): return n != not_this)
	if pool.is_empty():
		pool = wizards()
	return str(pool[randi() % pool.size()])
