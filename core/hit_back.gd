# What a monster does by itself as it's hit, or as it drops, read from its stat block's own words (both years' free
# rules; the user's pick, 2026-12-25: A of mockups/shots/app/srd-7-14-options-hit-or-drops.jpg). Pure: words in,
# records out; nothing here touches hit points.
#   parry(st) = {name: "Parry" | "Riposte", n: added to its AC against one melee attack that would hit, then: "one
#                Rapier attack" (2024's pirate captain, on that miss)}
#   heat(st)  = {name, dice, type, feet: 5, or 0 for a melee attack from any distance (2024's black pudding)}: what
#                whoever hits it with a melee attack takes
#   burst(st) = {name, desc, feet, ab, dc, dice, type, plus: [{dice, type}], half}: what everyone near it saves
#                against as it dies (dice "" for the 2014 dust mephit's: only a condition)
#   tough(st) = a hit of this much or less leaves it at 1 hit point instead of 0, once till it rests (a boar); 0: no
# {} (or 0) when the words say nothing of the kind.
extends RefCounted

const DICE := "\\d+ \\((\\d+d\\d+[^)]*)\\)"
static var _re := {}

static func _find(p: String, s: String) -> RegExMatch:
	if not _re.has(p):
		_re[p] = RegEx.create_from_string(p)
	return _re[p].search(s)

static func _plain(s) -> String:
	return " ".join(str(s).replace("’", "'").replace("\n", " ").to_lower().split(" ", false))

static func _list(st: Dictionary, k: String) -> Array:
	return (st.get(k) as Array).filter(func(a): return a is Dictionary) if st.get(k) is Array else []

static func parry(st: Dictionary) -> Dictionary:
	for a in _list(st, "reactions"):
		var d := _plain(a.get("desc", ""))
		var m := _find("adds (\\d+) to its ac against (?:one melee attack|that attack)", d)
		if m == null or not d.contains("melee attack"):
			continue
		var out := {"name": str(a.get("name", "Parry")).get_slice(" (", 0), "n": int(m.get_string(1)), "then": ""}
		var th := _find("on a miss, the [a-z ]+ makes (one [a-z ]+? attack)", d)
		if th != null:
			var w := th.get_string(1).split(" ")
			out.then = " ".join(Array(w).map(func(x): return x if x in ["one", "attack"] else x.capitalize()))
		return out
	return {}

static func heat(st: Dictionary) -> Dictionary:
	for a in _list(st, "traits"):
		# "A creature that touches the azer or hits it with a melee attack while within 5 ft. of it takes 5 (1d10) fire
		# damage", 2024 "A creature that hits the pudding with a melee attack roll takes 4 (1d8) Acid damage".
		var m := _find("hits (?:it|the [a-z ]+?) with a melee attack(?: roll)?( while within (\\d+) (?:feet|ft\\.?) of it)? takes %s (\\w+) damage" % DICE, _plain(a.get("desc", "")))
		if m != null:
			return {"name": str(a.get("name", "")).get_slice(" (", 0), "dice": m.get_string(3).replace(" ", ""), "type": m.get_string(4), "feet": int(m.get_string(2)) if m.get_string(1) != "" else 0}
	return {}

static func burst(st: Dictionary) -> Dictionary:
	for a in _list(st, "traits"):
		var d := _plain(a.get("desc", ""))
		if _find("explodes when it dies|when the [a-z ]+ dies, it explodes", d) == null:
			continue
		var f := _find("within (\\d+) (?:feet|ft)|(\\d+)-foot emanation", d)
		var s := _find("dc (\\d+) (\\w+) saving throw|(\\w+) saving throw: dc (\\d+)", d)
		if f == null or s == null:
			continue
		var out := {"name": str(a.get("name", "")).get_slice(" (", 0), "desc": str(a.desc), "feet": int(f.get_string(1) + f.get_string(2)), "ab": (s.get_string(2) + s.get_string(3)).left(3), "dc": int(s.get_string(1) + s.get_string(4)),
			"dice": "", "type": "", "plus": [], "half": d.contains("half as much damage on a success") or d.contains("success: half damage")}
		var h := _find("(?:taking|take|takes|failure:) %s (\\w+) damage(?: plus %s (\\w+) damage)?" % [DICE, DICE], d)
		if h != null:
			out.dice = h.get_string(1).replace(" ", "")
			out.type = h.get_string(2)
			if h.get_string(3) != "":
				out.plus = [{"dice": h.get_string(3).replace(" ", ""), "type": h.get_string(4)}]
		return out
	return {}

static func tough(st: Dictionary) -> int:
	for a in _list(st, "traits"):
		var m := _find("takes (\\d+) damage or less that would reduce it to 0 hit points, it is reduced to 1 hit point instead", _plain(a.get("desc", "")))
		if m != null:
			return int(m.get_string(1))
	return 0

# "Relentless (Recharges after a Short or Long Rest)": the token's "day" has it once it's used (core/monsters.gd day_uses).
const TOUGH := "Relentless"

static func tough_used(tk: Dictionary) -> bool:
	return tk.get("day") is Dictionary and int(tk.day.get(TOUGH, 0)) > 0

static func day_with(tk: Dictionary, on: bool, what := TOUGH) -> Dictionary:
	var day: Dictionary = tk.day.duplicate() if tk.get("day") is Dictionary else {}
	if on:
		day[what] = 1
	else:
		day.erase(what)
	return day

# Whether this much, once its resistances are off it, would leave it at 1 instead of 0.
static func holds(st: Dictionary, hp: int, dmg: int) -> bool:
	return hp > 0 and dmg >= hp and dmg <= tough(st)

# "2d6 fire", "9d6 fire and 9d6 force", "" for no damage.
static func dice_words(b: Dictionary) -> String:
	if str(b.get("dice", "")) == "":
		return ""
	return " and ".join(["%s %s" % [str(b.dice), str(b.type)]] + (b.get("plus", []) as Array).map(func(p): return "%s %s" % [str(p.dice), str(p.type)]))
