# The DM's lists for a map, kept in its record (ch.maps[i]) and never sent to the players (the map's
# messages name their fields: core/table_net.gd). The user's idea as a DM, 2026-12-13: "a custom
# roster for the dm.. choose a token from the token picker > custom roster with stats, then those
# are the enemy options for the game, for that map. it's just a way for the dm to not have to
# search over 200+ tokens for one specific one". Encounters, loot tables and NPC lists build on it.
#
# roster: [{"key": a creature's key (art/monsters, data/srd_monsters*.json, the DM's own),
#           "ed": "2014" / "2024" for a stat block of that year, "" for one the same in both}]
extends RefCounted

static func roster(rec: Dictionary) -> Array:
	var out := []
	var seen := {}
	for e in rec.get("roster", []):
		if not (e is Dictionary) or str(e.get("key", "")) == "":
			continue
		var id := _id(str(e.key), str(e.get("ed", "")))
		if seen.has(id):
			continue
		seen[id] = true
		out.append({"key": str(e.key), "ed": str(e.get("ed", ""))})
	return out

static func in_roster(rec: Dictionary, key: String, ed: String) -> bool:
	var id := _id(key, ed)
	return roster(rec).any(func(e): return _id(e.key, e.ed) == id)

# Adds it, or takes it off when it's there; says whether it's on the list now.
static func flip(rec: Dictionary, key: String, ed: String) -> bool:
	var list := roster(rec)
	var id := _id(key, ed)
	var was := list.filter(func(e): return _id(e.key, e.ed) == id)
	if was.is_empty():
		list.append({"key": key, "ed": ed})
	else:
		list.erase(was[0])
	rec["roster"] = list
	return was.is_empty()

static func _id(key: String, ed: String) -> String:
	return key + "|" + ed
