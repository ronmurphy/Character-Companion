# Dead enemies on the map (Gabe: "auto remove dead enemies, but keep their gear, xp, etc, for the
# rewards and loot"; the user's pick D, 2026-12-24: mockups/shots/app/dead-enemies-options.jpg).
# A monster at 0 HP has a red ring and a big skull until the next turn starts, then a small loot bag
# marks where it fell. The token stays in the map's list the whole time, so the fight, the rewards
# and an Undo find it as before; its "body" says how it's drawn:
#   ""     the skull (it just fell)
#   "bag"  a loot bag on the DM's screen; the players see nothing there
#   "open" the bag, on every screen: the DM shares the loot, or wants the players to see the bags
#   "gone" nothing (the DM's setting)
#   "shared" nothing: its loot has been given out, or its rewards thrown away
#   "off"  nothing: the DM took it off by hand
#   "stay" the skull: the DM put it back by hand
# Back up (an Undo, healing): alive again, whatever "body" says. Only the DM's device changes it
# (core/table_net.gd _body_tick). An NPC of the DM's keeps the skull: it may be saved yet.
extends RefCounted

const PREFS := "user://app.cfg"
const WAYS := [["bag", "Loot bag"], ["stay", "Stay"], ["gone", "Gone"]]
const FATES := [["fled", "Fled"], ["surrendered", "Surrendered"], ["", "Still fighting"]]
const WORDS := ["bag", "open", "gone", "shared", "off", "stay"]
const WAIT_MS := 6000  # with no fight there's no next turn: this long after it fell

# ---------- the DM's switches (the map's View menu) ----------

static var _prefs := {}  # as read once: the table asks twice a second while there are bodies

static func _pref(key: String, def: String) -> String:
	if not _prefs.has(key):
		var cf := ConfigFile.new()
		cf.load(PREFS)
		_prefs[key] = str(cf.get_value("app", key, def))
	return _prefs[key]

static func _keep(key: String, v: String) -> void:
	_prefs[key] = v
	var cf := ConfigFile.new()
	cf.load(PREFS)
	cf.set_value("app", key, v)
	cf.save(PREFS)

static func way() -> String:
	var v := _pref("dead_enemies", "bag")
	return v if v in ["bag", "stay", "gone"] else "bag"

static func set_way(v: String) -> void:
	_keep("dead_enemies", v)

static func players_see() -> bool:
	return _pref("dead_bags_seen", "off") == "on"

static func set_players_see(on: bool) -> void:
	_keep("dead_bags_seen", "on" if on else "off")

# ---------- a token ----------

# A monster (not a player's token, nor something a player summoned).
static func is_foe(tk: Dictionary) -> bool:
	return str(tk.get("art", "")) != "" and tk.get("me", false) != true and str(tk.get("owner", "")) == "" and not tk.has("of")

static func fallen(tk: Dictionary) -> bool:
	return is_foe(tk) and tk.has("hp") and int(tk.hp) <= 0

# How it's drawn on this screen: "" (alive), "skull", "bag" or "gone".
static func look(tk: Dictionary, dm: bool) -> String:
	if not fallen(tk):
		return ""
	match str(tk.get("body", "")):
		"bag":
			return "bag" if dm else "gone"
		"open":
			return "bag"
		"gone", "shared", "off":
			return "gone"
	return "skull"

# No longer in anyone's way on the map: a bag, or gone (on any screen).
static func cleared(tk: Dictionary) -> bool:
	return fallen(tk) and str(tk.get("body", "")) in ["bag", "open", "gone", "shared", "off"]

# Those off the map now, that the DM can bring back.
static func off_map(toks: Array) -> Array:
	return toks.filter(func(tk): return tk is Dictionary and look(tk, true) == "gone")

# What a body should be now, or null to leave it. moved: a turn has started since it fell. loot: its
# fight's rewards: "" (none), "waiting", "sharing" or "done".
static func next(tk: Dictionary, moved: bool, want: String, seen: bool, loot: String):
	var body := str(tk.get("body", ""))
	if not fallen(tk):
		return "" if body != "" else null
	if body in ["stay", "off"]:
		return null
	if body == "shared" and loot == "":
		return null  # thrown away, or the record is too old to be kept
	if body == "" and (not moved or want == "stay" or str(tk.get("npc", "")) != ""):
		return null
	var to := want
	if want == "stay":
		to = ""
	elif loot == "done":
		to = "shared"
	elif want == "bag" and (seen or loot == "sharing"):
		to = "open"
	return to if to != body else null
