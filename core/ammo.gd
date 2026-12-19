# Monsters' ammunition, when the DM counts it (Gabe and Ann, 2026-12-19: "tracking ammo is a definite
# option the DM should have"; the user's pick B of mockups/shots/app/tracker-attacks-options.jpg, its
# common pieces). Off by default (Settings → "Count monsters' ammo"). A bow's arrows, a crossbow's
# bolts, a sling's bullets, a blowgun's needles, a pistol's bullets, and a thrown weapon itself (a
# javelin thrown, not stabbed): one a shot, on the monster's token ("ammo": {"arrows": 17}). The first
# shot asks how many (10, 20, 40), unless its 2024 gear line says ("Javelins (6)"). Out: "Out of
# arrows", Roll anyway. After the fight, half of what was spent can be picked up (the rules: "you can
# recover half your expended ammunition"), for the loot.
extends RefCounted

const ASK := [10, 20, 40]

# The ammunition weapons by a word in the attack's name, and what they shoot ("crossbow" before
# "bow": the first word found wins).
const SHOOTS := [["crossbow", "bolts"], ["longbow", "arrows"], ["shortbow", "arrows"], ["bow", "arrows"], ["sling", "sling bullets"],
	["blowgun", "needles"], ["pistol", "bullets"], ["musket", "bullets"]]
# Thrown weapons: the weapon itself goes (counted only when it's thrown, out of reach).
const THROWN := [["javelin", "javelins"], ["light hammer", "light hammers"], ["handaxe", "handaxes"], ["dagger", "daggers"],
	["spear", "spears"], ["dart", "darts"], ["trident", "tridents"]]

static func on() -> bool:
	var cf := ConfigFile.new()
	cf.load("user://app.cfg")
	return str(cf.get_value("app", "track_ammo", "off")) == "on"

static func set_on(yes: bool) -> void:
	var cf := ConfigFile.new()
	cf.load("user://app.cfg")
	cf.set_value("app", "track_ammo", "on" if yes else "off")
	cf.save("user://app.cfg")

# What an attack uses up ("arrows", "javelins"), "" for none. thrown: the attack is "melee or
# thrown" (ui/dm_card.gd attack_kind): only its thrown weapons count, and only when thrown.
static func kind_of(a: Dictionary) -> String:
	var n := str(a.get("name", "")).to_lower()
	for p in THROWN:
		if p[0] in n:
			return p[1]
	for p in SHOOTS:
		if p[0] in n:
			return p[1]
	return ""

static func is_thrown(kind: String) -> bool:
	return THROWN.any(func(p): return p[1] == kind)

# How many its gear line gives ("Javelins (6)" → 6 javelins; "Light Crossbow" → none said: -1).
static func gear_count(st: Dictionary, kind: String) -> int:
	var g := str(st.get("gear", "")).to_lower()
	if g == "" or kind == "":
		return -1
	var m := RegEx.create_from_string("%ss?\\s*\\((\\d+)\\)" % kind.trim_suffix("s")).search(g)
	return int(m.get_string(1)) if m != null else -1

# How many it has left, -1 when nobody said yet (its gear line fills it the first time).
static func left(tk: Dictionary, st: Dictionary, kind: String) -> int:
	var have = tk.get("ammo")
	if have is Dictionary and have.has(kind):
		return int(have[kind])
	var g := gear_count(st, kind)
	if g >= 0:
		set_count(tk, kind, g)
	return g

static func set_count(tk: Dictionary, kind: String, n: int) -> void:
	if not (tk.get("ammo") is Dictionary):
		tk["ammo"] = {}
	tk.ammo[kind] = maxi(0, n)

# One shot: one fewer (not below none), and one spent, for picking up after the fight.
static func spend(tk: Dictionary, st: Dictionary, kind: String) -> void:
	var n := left(tk, st, kind)
	if n <= 0:
		return
	set_count(tk, kind, n - 1)
	if not (tk.get("ammo_spent") is Dictionary):
		tk["ammo_spent"] = {}
	tk.ammo_spent[kind] = int(tk.ammo_spent.get(kind, 0)) + 1

# A shot taken back (the DM's − on a re-roll): one more, one fewer spent.
static func unspend(tk: Dictionary, kind: String) -> void:
	if not (tk.get("ammo") is Dictionary) or not tk.ammo.has(kind):
		return
	tk.ammo[kind] = int(tk.ammo[kind]) + 1
	if tk.get("ammo_spent") is Dictionary and int(tk.ammo_spent.get(kind, 0)) > 0:
		tk.ammo_spent[kind] = int(tk.ammo_spent[kind]) - 1

# After the fight: half of every token's spent ammunition, rounded down, by kind ({"arrows": 3}),
# and the spent counts cleared. Its own ammo left stays on the token (with it, for the loot).
static func pick_up(tokens: Array) -> Dictionary:
	var out := {}
	for tk in tokens:
		if not (tk is Dictionary) or not (tk.get("ammo_spent") is Dictionary):
			continue
		for k in tk.ammo_spent:
			var half := int(tk.ammo_spent[k]) / 2
			if half > 0:
				out[k] = int(out.get(k, 0)) + half
		tk.erase("ammo_spent")
	return out

# "17 arrows", "1 javelin", "arrows: how many?".
static func words(n: int, kind: String) -> String:
	if n < 0:
		return "%s: how many?" % kind
	return "%d %s" % [n, kind.trim_suffix("s") if n == 1 else kind]
