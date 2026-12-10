# The SRD 5.1 stat blocks of the monsters with a picture (data/srd_monsters.json, CC-BY-4.0:
# System Reference Document 5.1 by Wizards of the Coast LLC; shaped from 5e-bits/5e-database).
extends RefCounted

const FILE := "res://data/srd_monsters.json"
static var _all := {}
static var _mine := {}  # keys from the player's own file
static var dir := ""  # tests: their own folder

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

static func all() -> Dictionary:
	if _all.is_empty():
		var d = JSON.parse_string(FileAccess.get_file_as_string(FILE))
		if d is Dictionary and d.get("monsters") is Dictionary:
			_all = d.monsters
		var path := my_dir().path_join("monsters.json")
		if FileAccess.file_exists(path):
			var u = JSON.parse_string(FileAccess.get_file_as_string(path))
			if u is Dictionary and u.get("monsters") is Dictionary:
				u = u.monsters
			if u is Dictionary:
				for k in u:
					if u[k] is Dictionary and str(k) != "" and not str(k).begins_with("_"):
						var key := str(k).to_lower().replace(" ", "-")
						_all[key] = u[k]
						_mine[key] = true
	return _all

# Every monster the picker offers: the app's, then the player's own new ones.
static func keys(bundled: Array) -> Array:
	var out := bundled.duplicate()
	for k in all():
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
	_all = {}
	_mine = {}

static func stats(key: String) -> Dictionary:
	var m = all().get(key)
	return m if m is Dictionary else {}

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
	return str(stats(art).get("size", "Medium"))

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
