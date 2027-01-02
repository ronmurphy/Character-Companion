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
	"poisonous-snake": "venomous-snake", "giant-poisonous-snake": "giant-venomous-snake", "giant-sea-horse": "giant-seahorse",
	# and the rest SRD 5.2 renamed (for swapping a map's monsters when the year changes)
	"acolyte": "priest-acolyte", "androsphinx": "sphinx-of-valor", "gynosphinx": "sphinx-of-lore", "azer": "azer-sentinel",
	"centaur": "centaur-trooper", "cult-fanatic": "cultist-fanatic", "flying-sword": "animated-flying-sword",
	"rug-of-smothering": "animated-rug-of-smothering", "half-red-dragon-veteran": "half-dragon", "merfolk": "merfolk-skirmisher",
	"quipper": "piranha", "sea-horse": "seahorse", "shrieker": "shrieker-fungus", "swarm-of-poisonous-snakes": "swarm-of-venomous-snakes",
	"swarm-of-quippers": "swarm-of-piranhas", "thug": "tough", "tribal-warrior": "warrior-infantry", "veteran": "warrior-veteran",
	"succubus-incubus": "succubus"}

# The map's monsters' year: the table's rules; "each sheet's own" (and away from a table, a
# player's device) is 2014, what the group played before 2024 came in.
static func table_year() -> String:
	if Edition.lock in Edition.EDITIONS:
		return Edition.lock
	return dm_year if dm_year in Edition.EDITIONS else "2014"

# The table's own year, "" for "each sheet's own" (no year to swap the map's monsters to).
static func set_year() -> String:
	if Edition.lock in Edition.EDITIONS:
		return Edition.lock
	return dm_year if dm_year in Edition.EDITIONS else ""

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
	var p := my_pic_file(key)
	var img := Image.load_from_file(p) if p != "" else null
	return ImageTexture.create_from_image(img) if img != null and not img.is_empty() else null

static func my_pic_file(key: String) -> String:
	if _my_files == null:
		_my_files = {}
		# No folder yet (Christmas's log, 2026-12-21: an error each run): no pictures, said quietly.
		for f in DirAccess.get_files_at(my_dir()) if DirAccess.dir_exists_absolute(my_dir()) else PackedStringArray():
			_my_files[f.to_lower()] = true
	for ext in ["png", "jpg", "jpeg", "webp"]:
		var p := my_dir().path_join("%s.%s" % [key, ext])
		if _my_files.has(p.get_file().to_lower()):
			return p
	return ""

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
	var st := stats(str(tk.get("art", "")), str(tk.get("ed", "")))
	return st if tk.get("steed", false) != true else load("res://core/steed.gd").block(tk, st)

# Which year a token's stat block is: "2014", "2024", or "" (none, or the DM's own that counts
# for both years).
static func year_of(tk: Dictionary) -> String:
	var key := str(tk.get("art", ""))
	var st := of(tk)
	if key == "" or st.is_empty():
		return ""
	if _mine.has(key):
		if all("2014").get(key) == all("2024").get(key):
			return ""
		return str(tk.ed) if str(tk.get("ed", "")) in Edition.EDITIONS else table_year()
	return "2024" if str(st.get("ed", "")) == "2024" else "2014"

# The rules its spells go by: the DM's own that counts for both years has none of its own, so its token's, else the table's.
static func cast_year(tk: Dictionary) -> String:
	var y := year_of(tk)
	return y if y != "" else _year(str(tk.get("ed", "")))

# The same creature in a year's SRD ("goblin" ↔ "goblin-warrior"), "" when that year has none.
static func counterpart(key: String, year: String) -> String:
	var k := key
	if year == "2024":
		k = NAMES_2024.get(key, key)
	else:
		for old in NAMES_2024:
			if NAMES_2024[old] == key:
				k = old
				break
	return k if all(year).has(k) else ""

# The map's monsters of the other year, for swapping to this one (the user's idea, 2026-12-12):
# {"tk", "to"} each, "to" "" when the year has no version of it. Players' tokens and spells stay out.
static func swap_list(tokens: Array, year: String) -> Array:
	var out := []
	for tk in tokens:
		if not (tk is Dictionary) or tk.has("of") or tk.get("me", false) or str(tk.get("owner", "")) != "":
			continue
		var y := year_of(tk)
		if y != "" and y != year:
			out.append({"tk": tk, "to": counterpart(str(tk.art), year)})
	return out

# Swaps a token for its version in a year: the same share of its hit points (an ogre at half
# stays at half; one down stays down); its name, place, conditions and turn stay. Returns what
# the DM should know ("" nothing).
static func swap_token(tk: Dictionary, to: String, year: String) -> String:
	var old := of(tk)
	var was := squares(token_size(tk))
	var st := stats(to, year)
	tk["art"] = to
	tk["ed"] = year
	if st.has("hp") and (tk.has("hp") or tk.has("hp_max")):
		var top := maxi(1, int(tk.get("hp_max", old.get("hp", 1))))
		var now := int(tk.get("hp", top))
		var new_top := maxi(1, int(st.hp))
		tk["hp_max"] = new_top
		tk["hp"] = 0 if now <= 0 else clampi(roundi(float(now) * new_top / top), 1, new_top)
	var n := squares(token_size(tk))
	return "" if n == was else "%s now covers %d × %d squares" % [str(tk.get("name", "")), n, n]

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

static func has_trait(st: Dictionary, n: String) -> bool:
	return st.get("traits") is Array and (st.traits as Array).any(func(x): return x is Dictionary and str(x.get("name", "")) == n)

# 2024's steam mephit, Blurred Form: attack rolls against it have Disadvantage, unless it's Incapacitated. conds: names.
static func blurred(tk: Dictionary, conds: Array) -> bool:
	return has_trait(of(tk), "Blurred Form") and not conds.any(func(c): return str(c) in load("res://core/play.gd").INCAPACITATING)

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

# How many legendary actions it has left before its next turn, in a fight: [left, of], or [] when
# it has none. used: the fight entry's "leg"; lair: the token's "lair" (the DM's switch).
static func leg_left(st: Dictionary, used: int, lair: bool) -> Array:
	var u := leg_uses(st)
	if u.is_empty():
		return []
	var of_ := int(u[1]) if lair and u.size() > 1 else int(u[0])
	return [maxi(0, of_ - used), of_]

# What one legendary action costs: "Wing Attack (Costs 2 Actions)" 2 (the 2014 rules), else 1.
static func leg_cost(a: Dictionary) -> int:
	var m := RegEx.create_from_string("(?i)\\(costs (\\d) actions?\\)").search(str(a.get("name", "")))
	return int(m.get_string(1)) if m != null else 1

# A 2024 legendary action taken once a round: "can't take this action again until the start of its
# next turn".
static func leg_once(a: Dictionary) -> bool:
	return str(a.get("desc", "")).replace("’", "'").to_lower().contains("can't take this action again until the start of its next turn")

# The attacks a legendary action makes, from its actions by name: "makes one Rend attack" (2024),
# "makes a tail attack" and "one attack with its rotting fist" (2014); "one Claw or Tail attack" and
# "one claw attack or tail attack" give both, for the DM to pick.
static func leg_attacks(st: Dictionary, a: Dictionary) -> Array:
	if a.has("hit") or a.has("dmg"):
		return []
	var acts: Array = st.get("actions", []) if st.get("actions") is Array else []
	var out := []
	var re := RegEx.create_from_string("(?i)makes? (?:one|two|a|an) (?:attack with its ([\\w ]+)|([\\w ]+?) attacks?(?: or ([\\w ]+?) attacks?)?\\b)")
	for m in re.search_all(str(a.get("desc", ""))):
		for nm in (m.get_string(1) + " or " + m.get_string(2) + " or " + m.get_string(3)).split(" or "):
			for x in acts:
				if x is Dictionary and str(x.get("name", "")).to_lower() == nm.strip_edges().to_lower() and (x.has("hit") or x.has("dmg")) and not x in out:
					out.append(x)
	return out

# How many attacks it makes on its turn, from its Multiattack (Gabe, game night 2026-12-18: a flag
# for one more than its stat block allows): 1 without one, 0 when the text doesn't say a number
# ("as many Bite attacks as it has heads", "1d4 Rotting Touch attacks"). The words counted are the
# number words before "attack(s)"; "or it makes three…" is another way (the most of them counts);
# "It can replace one attack…" and "in place of one…" swap an attack, they don't add one; a
# breakdown after "seven attacks:" or between "--" repeats the number.
const _NUM := {"one": 1, "two": 2, "three": 3, "four": 4, "five": 5, "six": 6, "seven": 7, "eight": 8, "nine": 9, "ten": 10}

# What its Multiattack lets it do in place of an attack: "It can replace one attack with a use of (A) Paralyzing Breath or (B)
# Spellcasting to cast Ice Knife" = {most: how many it may swap (0: "any attack"), costs: attacks one swap takes ("two attacks
# with a use of Sleep Breath"), uses: ["paralyzing breath"], spells: ["ice knife"], cast: any spell of its own (an oni's)}; {}: none.
static func trades(st: Dictionary) -> Dictionary:
	for a in st.get("actions", []) if st.get("actions") is Array else []:
		if not a is Dictionary or str(a.get("name", "")).to_lower() != "multiattack":
			continue
		var m := RegEx.create_from_string("replace (one|two|any|the [a-z' ]+?) attacks? with (?:a |an )?([^.]+)").search(str(a.get("desc", "")).to_lower().replace("’", "'"))
		if m == null:
			return {}
		var out := {"most": 0 if m.get_string(1) == "any" else 1, "costs": 2 if m.get_string(1) == "two" else 1, "uses": [], "spells": [], "cast": false}
		for p in RegEx.create_from_string("\\([a-z]\\) ").sub(m.get_string(2), "", true).split(" or "):
			var w := p.strip_edges().trim_prefix("use of ").trim_suffix(" if available").trim_suffix(" attack")
			if w.begins_with("spellcasting to cast "):
				out.spells.append(w.trim_prefix("spellcasting to cast ").get_slice(" (", 0))
			elif w == "spellcasting":
				out.cast = true
			else:
				out.uses.append(w)
		return out
	return {}

# Whether this action, or this spell of its own (a.spell), is one it may do in place of an attack.
static func swaps(tr: Dictionary, a: Dictionary) -> bool:
	if tr.is_empty():
		return false
	var n := str(a.get("name", "")).to_lower().replace("’", "'").get_slice(" (", 0)
	return (tr.cast or n in tr.spells) if a.get("spell", false) == true else n in tr.uses

static func attacks_per_turn(st: Dictionary) -> int:
	var desc := ""
	for a in st.get("actions", []):
		if a is Dictionary and str(a.get("name", "")).to_lower() == "multiattack":
			desc = str(a.get("desc", "")).to_lower()
	if desc == "":
		return 1
	desc = RegEx.create_from_string("(replace|in place of) (one|two)[^.]*").sub(desc, "", true)
	desc = RegEx.create_from_string("only one of which[^.]*").sub(desc, "", true)  # 2014's vampires: "can be a bite attack"
	desc = RegEx.create_from_string("--[^-]*--").sub(desc, " ", true)
	desc = RegEx.create_from_string("attacks:[^.]*").sub(desc, "attacks", true)
	var nums := "|".join(_NUM.keys())
	var word := RegEx.create_from_string("\\b(%s)\\b((?:\\s+[\\w\\-]+){0,6}?)\\s+attacks?\\b" % nums)
	var alt := RegEx.create_from_string("\\bor (?:it )?(?:makes |can make )?(?=(?:%s)\\b)" % nums)
	var best := 0
	for sentence in desc.split("."):
		for way in alt.sub(sentence, "|", true).split("|"):
			var n := 0
			for m in word.search_all(way):
				n += int(_NUM[m.get_string(1)])
			best = maxi(best, n)
	# 2014's veteran and grick: "If it has a shortsword drawn, it can also make a shortsword attack".
	return best + RegEx.create_from_string("\\bif [^.]* can (?:also )?make (?:a|one) (?:\\w+ )?attack").search_all(desc).size()

# The lowest d6 that brings an action back ("Recharge 5–6": 5), 0 for one that doesn't recharge.
# The SRD data carries "recharge"; a DM's own block may say it in "usage" or the name.
static func recharge_of(a: Dictionary) -> int:
	if int(a.get("recharge", 0)) > 0:
		return int(a.recharge)
	var m := RegEx.create_from_string("(?i)recharge (\\d)").search(str(a.get("usage", "")) + " " + str(a.get("name", "")))
	return int(m.get_string(1)) if m != null else 0

# Legendary Resistance a day: [3] or [3, 4] (4 in its lair), [] without it. The 2024 trait says
# "(3/day, 4/day in lair)"; the 2014 SRD's are all 3 a day.
static func lr_per_day(st: Dictionary) -> Array:
	for tr in st.get("traits", []):
		if not (tr is Dictionary) or not str(tr.get("name", "")).to_lower().begins_with("legendary resistance"):
			continue
		var out := []
		for m in RegEx.create_from_string("(\\d+)\\s*/\\s*day").search_all(str(tr.name).to_lower()):
			out.append(int(m.get_string(1)))
		return out if out.size() else [3]
	return []

# Legendary Resistance left today: [left, of] ([] without it). used: the token's "lr".
static func lr_left(st: Dictionary, used: int, lair: bool) -> Array:
	var u := lr_per_day(st)
	if u.is_empty():
		return []
	var of_ := int(u[1]) if lair and u.size() > 1 else int(u[0])
	return [maxi(0, of_ - used), of_]

# What it can do a number of times a day, or once till it rests: [{name, n, rest}]. Its "usage" or its name
# says so ("3/day", "recharge after rest"), and its spells' words ("1/day each: darkness, faerie fire"). Then a 2014
# caster's spell slots, a line a level: {name: "1st level", n, rest, slot: 1, spells: "bless, cure wounds"}.
# Used: the token's "day", {name: times}. Legendary Resistance has a count of its own (lr_per_day).
static func day_uses(st: Dictionary) -> Array:
	var out := []
	var put := func(nm: String, n: int, rest: bool) -> void:
		if nm != "" and n > 0 and not out.any(func(x): return x.name == _title(nm)):
			out.append({"name": _title(nm).left(60), "n": n, "rest": rest})
	var a_day := RegEx.create_from_string("(?i)(\\d+)\\s*/\\s*day")
	var spells := RegEx.create_from_string("(?i)(\\d+)/day(?: each)?: ([^\\n]+?)(?=\\.? \\d+/day|\\.? at will:|\\.?\\s*(?:\\n|$))")
	for part in ["traits", "actions", "bonus", "reactions"]:
		for a in st.get(part, []) if st.get(part) is Array else []:
			if not (a is Dictionary) or str(a.get("name", "")).to_lower().begins_with("legendary resistance"):
				continue
			var said := (str(a.get("usage", "")) + " " + str(a.get("name", ""))).to_lower()
			var nm := str(a.get("name", "")).get_slice(" (", 0).strip_edges()
			var m := a_day.search(said)
			if m != null:
				put.call(nm, int(m.get_string(1)), false)
			elif (said.contains("recharge") and said.contains(" rest")) or str(a.get("desc", "")).contains("it is reduced to 1 hit point instead"):  # (a boar's Relentless: the data has its name without the rest)
				put.call(nm, 1, true)
			if nm.to_lower().contains("spellcasting"):
				for sm in spells.search_all(str(a.get("desc", ""))):
					for sp in RegEx.create_from_string("\\s*\\([^)]*\\)").sub(sm.get_string(2), "", true).split(","):
						put.call(sp.strip_edges().trim_suffix("."), int(sm.get_string(1)), false)
	for s in load("res://core/monster_slots.gd").of(st):  # 2014's spell slots, by level
		out.append({"name": s.name, "n": s.n, "rest": false, "slot": s.level, "spells": s.spells})
	return out

# The token after a rest: a long one brings back everything it does a number of times a day, a short one what
# "recharges after a short or long rest". True when something came back.
static func rested(tk: Dictionary, long: bool) -> bool:
	var had := JSON.stringify([tk.get("day", {}), tk.get("lr", 0)])
	if long:
		for k in [["lr", 0], ["day", {}]]:  # (kept as such, not erased: a guest DM's change is sent)
			if tk.has(k[0]):
				tk[k[0]] = k[1]
	elif tk.get("day") is Dictionary:
		var day: Dictionary = tk.day.duplicate()  # (a new one: a guest DM sends what differs)
		for x in day_uses(of(tk)):
			if x.rest:
				day.erase(x.name)
		tk["day"] = day
	return JSON.stringify([tk.get("day", {}), tk.get("lr", 0)]) != had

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

# Undead Fortitude (the SRD's Zombie and Ogre Zombie in both years, and a DM's own creature with the
# trait): damage that takes it to 0 HP lets it make a CON save, DC 5 + the damage taken, and on a success
# it's at 1 HP instead. Not for radiant damage, nor a critical hit. Found missing by the play test's log,
# 2026-12-23. type: the hit's, "slashing and radiant" for one with a rider: any radiant in it counts.
static func fort_rolls(st: Dictionary, hp: int, dmg: int, type: String, crit: bool) -> bool:
	if hp <= 0 or dmg < hp or crit or type.to_lower().contains("radiant"):
		return false
	var l = st.get("traits", [])
	return l is Array and (l as Array).any(func(x): return x is Dictionary and str(x.get("name", "")).to_lower().begins_with("undead fortitude"))

# That save with d on its d20: {up (it stays at 1 HP), dc, tot, dice ("d20 (12) + 3 = 15")}.
# less: Bane's d4 and 2024's Exhaustion (core/save_edge.gd bane_d4), tired: the Exhaustion's part of it.
static func fort_save(st: Dictionary, dmg: int, d: int, less := 0, tired := 0) -> Dictionary:
	var b := save_bonus(st, "con")
	var tot := d + b - less
	return {"up": tot >= 5 + dmg, "dc": 5 + dmg, "tot": tot, "less": less, "tired": tired, "dice": "d20 (%d) %s %d%s = %d" % [d, "+" if b >= 0 else "−", absi(b), load("res://core/save_edge.gd").less_said(less, tired), tot]}

# What it can concentrate on: the concentration spells its Spellcasting names (that year's), and an action of its
# own that says so (an imp's Invisibility, "as if concentrating on a spell"; 2024's Luring Song). Not one it
# keeps up without (2024's Shapechange, "no Concentration … required to maintain the spell").
static func conc_spells(st: Dictionary, year: String) -> Array:
	var out := []
	var spells: Dictionary = load("res://core/srd_spells.gd").data().get(year, {})
	for sec in ["traits", "actions", "bonus", "reactions"]:
		for x in st.get(sec, []) if st.get(sec) is Array else []:
			if not (x is Dictionary):
				continue
			var d := str(x.get("desc", "")).replace("’", "'").to_lower()
			if str(x.get("name", "")).to_lower().contains("spellcasting"):
				d = RegEx.create_from_string("[\\w' ]+\\([^)]*no concentration[^)]*\\)|\\([^)]*\\)").sub(d, "", true)
				for w in RegEx.create_from_string("[,:.\n]").sub(d, "|", true).split("|"):
					var n := w.lstrip(" -*").rstrip(" *")
					if spells.has(n) and spells[n].get("concentration", false) == true:
						out.append(_title(n))
			elif RegEx.create_from_string("concentrating on a spell|maintains concentration|until [^.]{0,60}concentration (on it )?ends").search(d) != null:
				out.append(str(x.get("name", "")))
			else:  # 2024's spells with an entry of their own: a stone golem's Slow, an imp's Invisibility, a drider's Web
				for y in load("res://core/monster_cast.gd").entry(st, x, sec).get("spells", []):
					if spells.get(str(y.name).to_lower(), {}).get("concentration", false) == true:
						out.append(str(y.name))
	for x in st.get("legendary", []) if st.get("legendary") is Array else []:
		for y in load("res://core/monster_cast.gd").entry(st, x, "legendary").get("spells", []) if x is Dictionary else []:
			if spells.get(str(y.name).to_lower(), {}).get("concentration", false) == true:
				out.append(str(y.name))
	out = out.reduce(func(l, n): return l if n in l else l + [n], [])
	out.sort()
	return out

# Does what it does now end the invisibility it concentrates on? The spell's: an attack or a casting (both years), 2024's
# damage dealt too. A stat block's own: what its words name besides ("until it attacks or uses Scare"). Never Greater
# Invisibility. what: "attack", "cast", or "act" for any other action a.
static func shows_itself(st: Dictionary, spell: String, what: String, a: Dictionary, year: String) -> bool:
	if not spell in ["Invisibility", "Invisible Passage", "Vanish"]:
		return false
	if what != "act":
		return str(a.get("name", "")) != spell  # (cast anew: it starts again)
	if year == "2024" and spell == "Invisibility" and a.has("dmg"):
		return true
	var own := []
	for sec in ["actions", "bonus"]:
		own.append_array((st.get(sec, []) if st.get(sec) is Array else []).filter(func(x): return str(x.get("name", "")) == spell))
	var n := str(a.get("name", "-")).get_slice(" (", 0)  # (its row says "Consume Life (bonus action)")
	return own.any(func(x): return RegEx.create_from_string("\\buses (its )?" + n).search(str(x.get("desc", ""))) != null)

# "hold person" as the sheets write it: "Hold Person", "Protection from Evil and Good".
static func _title(n: String) -> String:
	return " ".join(Array(n.split(" ")).map(func(w): return w if w in ["of", "and", "from", "the", "without"] else w.left(1).to_upper() + w.substr(1)))

# Its Constitution save to keep concentrating, d on its d20: "DC 10 or half the damage, whichever is higher", 2024's
# no more than 30. {up, dc, tot, dice}, as fort_save.
static func conc_save(st: Dictionary, dmg: int, d: int, year: String, less := 0, tired := 0) -> Dictionary:
	var dc := maxi(10, dmg / 2) if dmg >= 0 else -dmg  # (under 0: a DC of its own, 2014's Sleet Storm)
	return fort_save(st, (mini(dc, 30) if year == "2024" else dc) - 5, d, less, tired)

static func conc_said(spell: String, got: Dictionary, up: bool, why := "") -> String:
	if int(got.get("less", 0)) > 0:
		why = (why + ", " if why != "" else "") + load("res://core/save_edge.gd").off_said(int(got.less), int(got.get("tired", 0)))
	return "Concentration on %s: CON save %d%s vs DC %d: %s" % [spell, int(got.tot), (", " + why) if why != "" else "", int(got.dc), "it holds" if up else "it ends"]

# A 2014 bearded devil's Steadfast: "can't be frightened while it can see an allied creature within 30 feet of it". One that's
# down isn't seen as an ally, and a wall between them is left to the DM.
static func _steady(net, tk: Dictionary) -> bool:
	var Footing = load("res://core/footing.gd")
	var rec: Dictionary = net.host_rec()
	if "Blinded" in load("res://core/attack_mode.gd").names(load("res://core/fight.gd").entry(net.fight, str(tk.get("id", ""))).get("conds", [])):
		return false
	return net.table_tokens().any(func(x): return x is Dictionary and str(x.get("id", "")) != str(tk.get("id", "")) and x.get("hide", false) != true and int(x.get("hp", 1)) > 0 \
		and Footing.side(rec, x) == Footing.side(rec, tk) and load("res://ui/target_pick.gd").gap(tk, x) * maxi(1, int(net.grid_feet())) <= 30)

# A token's stat block as it is in the fight: `of`, and `stone` (the table's year) while it's Petrified.
static func now(net, tk: Dictionary) -> Dictionary:
	var st := of(tk)
	# What a paladin's aura keeps off a friendly NPC or a steed in it (Aura of Courage, Aura of Devotion).
	var no: Array = net.aura_from(net.table_tokens(), tk, maxi(1, int(net.grid_feet()))).get("no", []) if load("res://core/save_edge.gd").aura_for(net, tk) else []
	if no.size():
		var own = st.get("cond_immune", "")
		st = st.merged({"cond_immune": ", ".join((own if own is Array else [str(own)]) + no)}, true)
	if net != null and has_trait(st, "Steadfast") and _steady(net, tk):
		st = st.merged({"cond_immune": ", ".join([str(st.get("cond_immune", "")), "Frightened"].filter(func(x): return x != ""))}, true)
	if net != null and net.hushed(str(tk.get("id", ""))):  # entirely inside a Silence on the map (core/veils.gd)
		st = st.merged({"hush": true})
	if net == null or not net.in_fight():
		return st
	var e: Dictionary = load("res://core/fight.gd").entry(net.fight, str(tk.get("id", "")))
	if not (e.get("conds", []) as Array).any(func(c): return c is Dictionary and str(c.get("n", "")) == "Petrified"):
		return st
	st = st.duplicate()
	st["stone"] = table_year()
	return st

# Damage after the monster's immunities, resistances and vulnerabilities to its type: [n, note].
# Bludgeoning, piercing and slashing that hang on the weapon (2014's "from nonmagical weapons", "that aren't
# silvered") go by st.wm, what a player's attack is made of (core/play.gd weapon_stuff): "plain", "silvered",
# "adamantine", "magic", "spell"; without it the DM's call (weapon_call), and so is the Rakshasa's weakness to a
# good creature's magic weapon ("weak"). (The SRD data runs the clauses together: "lightning, thunder,
# bludgeoning, piercing, and slashing from nonmagical weapons".)
# Petrified (now, below): "Resistance to all damage", both years, on top of its own; 2014's "immune to poison" too
# (Duet's night list, 2026-12-24: only a character's halved).
static func after_defences(st: Dictionary, n: int, type: String) -> Array:
	if st.get("hush", false) == true and type.strip_edges().to_lower() == "thunder":
		return [0, "immune to thunder: inside a Silence"]
	var stone := str(st.get("stone", ""))
	if stone != "":
		var bare := st.duplicate()
		bare.erase("stone")
		var own := after_defences(bare, n, type)
		if str(own[1]).begins_with("immune"):
			return own
		if stone == "2014" and type.strip_edges().to_lower() == "poison":
			return [0, "immune to poison (petrified)"]
		if str(own[1]).begins_with("resists"):
			return own  # resistance counts once
		if str(own[1]).begins_with("vulnerable"):
			return [n / 2 * 2, "petrified: half, and " + str(own[1])]
		return [n / 2, "petrified: resists all damage"]
	var ty := type.strip_edges().to_lower()
	if ty == "":
		return [n, ""]
	var weapon := ty in ["bludgeoning", "piercing", "slashing"]
	var made := str(st.get("wm", ""))
	var out := [n, ""]  # both resistant and vulnerable: "Resistance and then vulnerability are applied after all other modifiers"
	for pair in [["immune", "immune to %s", 0], ["resist", "resists %s", 1], ["vulnerable", "vulnerable to %s", 2]]:
		var said := str(st.get(pair[0], "")).to_lower()
		if pair[0] == "resist" and ty == str(st.get("past", "-")):
			continue  # a Vorpal Sword "ignores resistance to slashing damage" (both years)
		if made == "spell" and said.contains("damage from spells"):  # 2014's Archmage
			out = [n / 2, "resists damage from spells"]
			continue
		var by_it: bool = weapon and _by_weapon(said)
		if by_it and (made != "weak" if pair[0] == "vulnerable" else made in ["", "magic", "spell", "weak"] or said.contains(made)):
			continue
		if RegEx.create_from_string("\\b%s\\b" % ty).search(said) != null:
			var why: String = pair[1] % (("nonmagical " if by_it and pair[0] != "vulnerable" else "") + ty)
			if pair[2] == 0:
				return [0, why]
			out = [int(out[0]) / 2 if pair[2] == 1 else int(out[0]) * 2, why if out[1] == "" else "%s, then %s" % [out[1], why]]
	return out

# A golem's Fire, Acid or Lightning Absorption: it "regains a number of hit points equal to the damage dealt".
# How many of n damage of a type it gets back so, 0 without it. The DM's to see, never the players'.
static func absorbed(st: Dictionary, n: int, type: String) -> int:
	return maxi(0, n) if type != "" and has_trait(st, "%s Absorption" % type.strip_edges().capitalize()) else 0

# A swarm "can't regain hit points or gain temporary hit points" (both years): "" or why, for a heal.
static func no_heal(st: Dictionary) -> String:
	return "a swarm can't regain hit points" if has_trait(st, "Swarm") else ""

# A defence whose words hang on the weapon, for its bludgeoning, piercing and slashing.
static func _by_weapon(said: String) -> bool:
	return ["magic", "silvered", "adamantine", "weapons"].any(func(w): return said.contains(w))

# The DM's other call when a defence against this type hangs on the weapon: {t: the button's words, wm: what
# after_defences takes then}; {} when it doesn't. The app may not know: a friend's Magic Weapon, +1 arrows.
static func weapon_call(st: Dictionary, type: String) -> Dictionary:
	var made := str(st.get("wm", ""))
	if made == "spell":
		return {}
	var as_is := int(after_defences(st, 100, type)[0])
	for x in [["Not a magic weapon", "plain"] if made == "" else ["A magic weapon", "magic"], ["The kind it's weak to", "weak"]]:
		if int(after_defences(st.merged({"wm": x[1]}, true), 100, type)[0]) != as_is:
			return {"t": x[0], "wm": x[1]}
	return {}
