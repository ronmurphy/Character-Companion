# Small helpers shared by the engine and importer (JSON-ish data in Dictionaries).
extends RefCounted

const ABILS := ["str", "dex", "con", "int", "wis", "cha"]

# d[k] as a Dictionary / Array, or empty when missing or null.
static func dg(d, k) -> Dictionary:
	if d is Dictionary and d.get(k) is Dictionary:
		return d[k]
	return {}

static func ag(d, k) -> Array:
	if d is Dictionary and d.get(k) is Array:
		return d[k]
	return []

# d[k], or `def` when missing or null.
static func g(d, k, def = null):
	if d is Dictionary and d.get(k) != null:
		return d[k]
	return def

# JavaScript truthiness (null, false, 0, "" are false; empty arrays/objects are true).
static func truthy(v) -> bool:
	if v == null:
		return false
	if v is bool:
		return v
	if v is int or v is float:
		return v != 0
	if v is String:
		return v != ""
	return true

# `v || def` from JavaScript.
static func orv(v, def):
	return v if truthy(v) else def

static func num(v) -> float:
	return float(v) if (v is int or v is float) else 0.0

# A number as text without ".0" when it's whole (JSON numbers arrive as floats).
static func ns(v) -> String:
	if v is float and is_equal_approx(v, round(v)):
		return str(int(round(v)))
	return str(v)

static func signed(n) -> String:
	return ("+" if num(n) >= 0 else "") + ns(n)

static func mod_of(score) -> int:
	return floori((num(score) - 10.0) / 2.0)

static func prof_bonus(level) -> int:
	return ceili(maxf(1.0, num(level)) / 4.0) + 1

static func slug(s) -> String:
	var t := str(s if s != null else "").to_lower()
	var re := RegEx.create_from_string("[^a-z0-9]+")
	t = re.sub(t, "-", true)
	while t.begins_with("-"):
		t = t.substr(1)
	while t.ends_with("-"):
		t = t.substr(0, t.length() - 1)
	return t

# "half-proficiency" -> "Half Proficiency" (JS: replace(/-/g,' ') then \b\w upper).
static func title(s) -> String:
	var t := str(s if s != null else "").replace("-", " ")
	var out := ""
	var prev_word := false
	for i in t.length():
		var ch := t[i]
		var is_word := (ch >= "a" and ch <= "z") or (ch >= "A" and ch <= "Z") or (ch >= "0" and ch <= "9") or ch == "_"
		out += ch.to_upper() if (is_word and not prev_word) else ch
		prev_word = is_word
	return out

# A tablet, for the layout (main.gd) and the name others see at a table (core/table_net.gd): the
# screen's short side is at least 3.4 inches (phones are about 2.6 to 3.1), and it isn't
# phone-shaped. Android's dots per inch follow its Display size setting: the user's phone, set
# smaller (1220 × 2712 at 382, really 450), measured 7.8 inches across the corners and was named
# Tablet at the table (2026-12-14). A screen 1.9 times as long as it is wide is a phone's, whatever
# that setting; tablets are 16:9 (1.78) or squarer.
static func is_tablet(px := Vector2.ZERO, dpi := 0.0) -> bool:
	if px == Vector2.ZERO:
		px = Vector2(DisplayServer.screen_get_size())
		dpi = DisplayServer.screen_get_dpi()
	var short := minf(px.x, px.y)
	if short <= 0.0 or maxf(px.x, px.y) / short >= 1.9:
		return false
	return short / maxf(1.0, dpi) >= 3.4
