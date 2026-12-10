# What the app does when a spell is used, beyond its roll, from data/in_app.json (the user's idea,
# 2026-12-09: "a Spell section, name Misty Step, effect inApp Move … read in the load of the app,
# and when the player or dm uses misty step, it's checked against the loaded file"). The file only
# names verbs; what each verb does is the app's own code:
#   teleport {ft}: your token to a square within ft on the map, no movement spent (Misty Step: 30).
#     The sheet's cast starts it (ui/sheet.gd _cast, TableNet.start_jump); the map lights the
#     squares (ui/map_view.gd _draw_reach, ui/table_map.gd _start).
# Read once, at the first ask. A spell's name matches in any case.
extends RefCounted

const FILE := "res://data/in_app.json"
const VERBS := ["teleport"]

static var _data := {}

static func data() -> Dictionary:
	if _data.is_empty():
		var d = JSON.parse_string(FileAccess.get_file_as_string(FILE)) if FileAccess.file_exists(FILE) else null
		_data = {}
		if d is Dictionary:
			for sec in d:
				if d[sec] is Dictionary:
					var by := {}
					for n in d[sec]:
						if d[sec][n] is Array:
							by[str(n).strip_edges().to_lower().replace("’", "'")] = (d[sec][n] as Array).filter(func(s): return s is Dictionary and str(s.get("do", "")) in VERBS)
					_data[sec] = by
		if _data.is_empty():
			_data = {"spells": {}}
	return _data

# A spell's steps ([] when the file has none for it).
static func steps(section: String, name: String) -> Array:
	return (data().get(section, {}) as Dictionary).get(name.strip_edges().to_lower().replace("’", "'"), [])

# How far a spell teleports you, in feet (0: it doesn't).
static func teleport_ft(name: String) -> int:
	for s in steps("spells", name):
		if str(s.do) == "teleport":
			return int(s.get("ft", 0))
	return 0
