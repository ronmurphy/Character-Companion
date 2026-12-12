# The SRD creatures' stat blocks, each year's own (CC-BY-4.0: the System Reference Document 5.1
# and 5.2 by Wizards of the Coast LLC; shaped from 5e-bits/5e-database by tools/srd_monsters.py):
# data/srd_monsters.json, the 2014 rules, and data/srd_monsters_2024.json, the 2024 rules.
# Which year (the user, 2026-12-12: "have the player report what rules set it's using and then use
# that monster or item… so a 2014 char only sees 2014 everything, even if the DM plays a 2024. this
# will encourage the DM to lock down a rules set, then the player has to adjust. not the DM"):
# - the map's monsters (the DM's): the table's rules (table_year), the same on every device there;
# - a player's own (Wild Shape's beasts): the sheet's year (core/edition.gd of), passed in.
# A key the year doesn't have (a 2014 goblin on a table now playing 2024) gets the other year's.
extends RefCounted

const Edition := preload("res://core/edition.gd")
const FILE := "res://data/srd_monsters.json"
const FILE_2024 := "res://data/srd_monsters_2024.json"
static var _years := {}  # "2014" / "2024" → {key: stat block}, the player's own in both
static var _mine := {}  # keys from the player's own file
static var dir := ""  # tests: their own folder
# The DM's screen away from a table: the rules the DM's table plays (main.gd show_dm, set_house).
static var dm_year := ""

# The 2014 creatures the picker leads with, by their 2024 names (SRD 5.2 renamed them).
const NAMES_2024 := {"goblin": "goblin-warrior", "hobgoblin": "hobgoblin-warrior", "bugbear": "bugbear-warrior",
	"kobold": "kobold-warrior", "gnoll": "gnoll-warrior", "sahuagin": "sahuagin-warrior", "minotaur": "minotaur-of-baphomet",
	"poisonous-snake": "venomous-snake", "giant-poisonous-snake": "giant-venomous-snake", "giant-sea-horse": "giant-seahorse"}

# The map's monsters' year: the table's rules; "each sheet's own" (and away from a table, a
# player's device) is 2014, what the group played before 2024 came in.
static func table_year() -> String:
	if Edition.lock in Edition.EDITIONS:
		return Edition.lock
	return dm_year if dm_year in Edition.EDITIONS else "2014"

static func _year(year: String) -> String:
	return year if year in Edition.EDITIONS else table_year()

# The player's own monsters (the user, 2026-12-06: "a monsters.json would mean the player could add
# in more with their own editor"): Documents/CharacterCompanion/Monsters/monsters.json, the same
# shape as the app's ({"monsters": {key: {...}}} or just {key: {...}}), with <key>.png pictures
# beside it. The same key as one of the app's replaces it.
static func my_dir() -> String:
	if dir != "":
		return dir
	return OS.get_system_dir(OS.SYSTEM_DIR_DOCUMENTS).path_join("CharacterCompanion").path_join("Monsters")

# Android 11 and later let an app read only the pictures of Documents, not a monsters.json it didn't
# write itself, until "All files access" is on for it (the user's tablet, 2026-12-07).
const ALL_FILES := "android.permission.MANAGE_EXTERNAL_STORAGE"

static func blocked() -> bool:
	return OS.get_name() == "Android" and dir == "" and not (ALL_FILES in OS.get_granted_permissions())

# A year's stat blocks ("": the table's), the player's own added.
static func all(year := "") -> Dictionary:
	var y := _year(year)
	if not _years.has(y):
		var one := {}
		var d = JSON.parse_string(FileAccess.get_file_as_string(FILE_2024 if y == "2024" else FILE))
		if d is Dictionary and d.get("monsters") is Dictionary:
			one = d.monsters
		for pair in mine_in(y):
			one[pair[0]] = pair[1]
			_mine[pair[0]] = true
		_years[y] = one
	return _years[y]

# The DM's own monsters for a year, [key, stat block] each: monsters.json's own (the same shape
# as the app's: {"monsters": {key: {...}}} or just {key: {...}}), and its year sections (the user,
# 2026-12-12: "a 2024 section to the monsters.json file. and have a year check"): "2014": {...}
# and "2024": {...}, at the top or in "monsters", count only at a table of that year; so does a
# stat block with its own "rules": "2024". The rest count for both. A section's comes last, so it
# wins over the same key outside one.
static func mine_in(year: String) -> Array:
	var path := my_dir().path_join("monsters.json")
	if not FileAccess.file_exists(path):
		return []
	var u = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not (u is Dictionary):
		return []
	var groups: Array = [u]
	if u.get("monsters") is Dictionary:
		groups.append(u.monsters)
	var out := []
	var later := []
	for gi in groups.size():
		var g: Dictionary = groups[gi]
		for k in g:
			var key := str(k).to_lower().replace(" ", "-")
			if key in Edition.EDITIONS:
				if key == year and g[k] is Dictionary:
					for k2 in g[k]:
						if g[k][k2] is Dictionary and str(k2) != "" and not str(k2).begins_with("_"):
							later.append([str(k2).to_lower().replace(" ", "-"), g[k][k2]])
			elif g[k] is Dictionary and key != "" and not key.begins_with("_") and not (gi == 0 and groups.size() > 1):
				var r := str(g[k].get("rules", ""))
				if not (r in Edition.EDITIONS) or r == year:
					out.append([key, g[k]])
	return out + later

# The picker's leading creatures in a year: by their 2024 names, and only those it has.
static func in_year(keys: Array, year := "") -> Array:
	var y := _year(year)
	var out := []
	for k in keys:
		var key: String = NAMES_2024.get(k, k) if y == "2024" else k
		if all(y).has(key) and not (key in out):
			out.append(key)
	return out

# Every monster the picker offers: the app's, then the player's own new ones.
static func keys(bundled: Array, year := "") -> Array:
	var out := in_year(bundled, year)
	for k in all(year):
		if _mine.has(k) and not (k in out):
			out.append(k)
	return out

# The player's own picture for a monster, if there is one.
# The player's monster folder is listed once per run: asking the disk for every creature was slow
# on a tablet's shared storage (2026-12-07). New files need an app restart.
static var _my_files = null  # file name → true

static func my_pic(key: String) -> Texture2D:
	if _my_files == null:
		_my_files = {}
		for f in DirAccess.get_files_at(my_dir()):
			_my_files[f.to_lower()] = true
	for ext in ["png", "jpg", "jpeg", "webp"]:
		var p := my_dir().path_join("%s.%s" % [key, ext])
		if _my_files.has(p.get_file().to_lower()):
			var img := Image.load_from_file(p)
			if img != null and not img.is_empty():
				return ImageTexture.create_from_image(img)
	return null

# Read the files again at the next ask. Not reload(): that name is Godot's own Script.reload(),
# which recompiled the script instead (found 2026-12-09).
static func forget() -> void:
	_years = {}
	_mine = {}

# A creature's stat block in a year ("": the table's), else the other year's.
static func stats(key: String, year := "") -> Dictionary:
	var y := _year(year)
	var m = all(y).get(key)
	if not (m is Dictionary):
		m = all("2014" if y == "2024" else "2024").get(key)
	return m if m is Dictionary else {}

# A token's stat block: the year it was placed in ("ed": the user, 2026-12-12, a table changed to
# 2024 mid-game keeps the ogres already there as they were), else the table's.
static func of(tk: Dictionary) -> Dictionary:
	return stats(str(tk.get("art", "")), str(tk.get("ed", "")))

# Squares a creature of this size covers on a side (5e: Large 2 × 2, Huge 3 × 3, Gargantuan
# 4 × 4; Tiny, Small and Medium one square). A size letter works too: T S M L H G.
static func squares(size: String) -> int:
	match size.substr(0, 1).to_upper():
		"L":
			return 2
		"H":
			return 3
		"G":
			return 4
	return 1

# A token's size: its own ("size": "Large" or "L"), a size letter at the end of its picture's
# name (ogre-L, hill-giant-H: the user's idea, 2026-12-06), else its SRD stat block's.
static func token_size(tk: Dictionary) -> String:
	if str(tk.get("size", "")) != "":
		return str(tk.size)
	var art := str(tk.get("art", ""))
	if art.length() > 2 and art[art.length() - 2] == "-" and "TSMLHG".contains(art[art.length() - 1].to_upper()):
		return art[art.length() - 1].to_upper()
	return str(of(tk).get("size", "Medium"))

# How many legendary actions it gets between its turns: [3] or [3, 4] (4 in its lair). The 2024
# data carries it (SRD 5.2: every one says 3, "4 in Lair" for those with a lair); the 2014 SRD's
# all take 3 (their lair actions are separate). A DM's own block may say "leg_uses": [2].
static func leg_uses(st: Dictionary) -> Array:
	var l = st.get("legendary", [])
	if not (l is Array) or l.is_empty():
		return []
	var u = st.get("leg_uses", [3])
	if u is Array and u.size() and int(u[0]) > 0:
		return u.map(func(x): return int(x))
	return [int(u)] if (u is int or u is float) and int(u) > 0 else [3]

# The same in words, for the stat block: "3 a round, 4 in its lair".
static func leg_uses_text(st: Dictionary) -> String:
	var u := leg_uses(st)
	if u.is_empty():
		return ""
	return "%d a round" % u[0] + (", %d in its lair" % u[1] if u.size() > 1 else "")

# A monster's saving throw bonus for an ability ("dex"): its stat block's "saves" ("DEX +5, WIS +3")
# when it lists that one, else the ability's modifier.
static func save_bonus(st: Dictionary, ab: String) -> int:
	var names := ["str", "dex", "con", "int", "wis", "cha"]
	var k := names.find(ab.to_lower().substr(0, 3))
	if k < 0:
		return 0
	var m := RegEx.create_from_string("(?i)\\b%s\\s*([-+−]\\s*\\d+)" % names[k]).search(str(st.get("saves", "")))
	if m != null:
		return m.get_string(1).replace("−", "-").replace(" ", "").to_int()
	var a = st.get("abilities")
	return floori((int(a[k]) - 10) / 2.0) if a is Array and a.size() > k else 0

# Damage after the monster's immunities, resistances and vulnerabilities to its type: [n, note].
# Bludgeoning, piercing and slashing that hang on the weapon ("from nonmagical weapons",
# "silvered") are left to the DM: the app can't tell. (The SRD data runs the clauses together:
# "lightning, thunder, bludgeoning, piercing, and slashing from nonmagical weapons".)
static func after_defences(st: Dictionary, n: int, type: String) -> Array:
	var ty := type.strip_edges().to_lower()
	if ty == "":
		return [n, ""]
	var weapon := ty in ["bludgeoning", "piercing", "slashing"]
	for pair in [["immune", "immune to %s", 0], ["resist", "resists %s", 1], ["vulnerable", "vulnerable to %s", 2]]:
		var said := str(st.get(pair[0], "")).to_lower()
		if weapon and (said.contains("nonmagical") or said.contains("silvered") or said.contains("adamantine") or said.contains("magical")):
			continue
		if RegEx.create_from_string("\\b%s\\b" % ty).search(said) != null:
			var k: int = [0, n / 2, n * 2][pair[2]]
			return [k, pair[1] % ty]
	return [n, ""]
