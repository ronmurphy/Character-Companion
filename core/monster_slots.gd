extends RefCounted
# A 2014 monster's spell slots (12 stat blocks: mage, priest, lich…), read from its Spellcasting's lines: "- 1st level
# (4 slots): detect magic, magic missile". They count with what it does so many times a day (core/monsters.gd day_uses:
# the token's "day", {"1st level": used}). And the 2014 priest's Divine Eminence, which spends one for its melee hits.
# 2024's casters have uses a day instead of slots.

const LINE := "(?i)(\\d+)(?:st|nd|rd|th)[ -]level \\((\\d+) slots?\\):? *([^\\n]*)"
const EMINENCE := "(?i)as a bonus action, the [^.]+ can expend a spell slot to cause its melee weapon attacks to magically deal an extra (?:\\d+ \\()?(\\d+)d(\\d+)\\)? ([a-z]+) damage"

# [{level, n, name: "1st level", spells: "detect magic, magic missile"}], the lowest first.
static func of(st: Dictionary) -> Array:
	var out := []
	for x in st.get("traits", []) if st.get("traits") is Array else []:
		if not (x is Dictionary) or not str(x.get("name", "")).to_lower().contains("spellcasting"):
			continue
		for m in RegEx.create_from_string(LINE).search_all(str(x.get("desc", ""))):
			var lv := int(m.get_string(1))
			if lv < 1 or lv > 9 or int(m.get_string(2)) < 1 or out.any(func(s): return s.level == lv):
				continue
			out.append({"level": lv, "n": int(m.get_string(2)), "name": said(lv) + " level", "spells": m.get_string(3).replace("*", "").strip_edges().trim_suffix(".")})
	out.sort_custom(func(a, b): return a.level < b.level)
	return out

static func said(lv: int) -> String:
	return "%d%s" % [lv, {1: "st", 2: "nd", 3: "rd"}.get(lv, "th")]

# Slots left of a level: used is the token's "day".
static func left(s: Dictionary, used) -> int:
	return maxi(0, int(s.n) - (int(used.get(s.name, 0)) if used is Dictionary else 0))

# Divine Eminence with a slot of this level: {dice: "3d6", type: "radiant"}, a die more for each level above 1st. {}
# when it hasn't the trait.
static func eminence(st: Dictionary, lv := 1) -> Dictionary:
	for x in st.get("traits", []) if st.get("traits") is Array else []:
		if x is Dictionary and str(x.get("name", "")) == "Divine Eminence":
			var m := RegEx.create_from_string(EMINENCE).search(str(x.get("desc", "")))
			if m != null:
				return {"dice": "%dd%s" % [int(m.get_string(1)) + maxi(0, lv - 1), m.get_string(2)], "type": m.get_string(3).to_lower()}
	return {}
