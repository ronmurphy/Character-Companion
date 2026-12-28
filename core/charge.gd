extends RefCounted
# 2014's Charge, Pounce and Trampling Charge (25 stat blocks): a trait of its own, "If the boar moves at least 20 ft.
# straight toward a target and then hits it with a tusk attack on the same turn, the target takes an extra 3 (1d6)
# slashing damage… it must succeed on a DC 11 Strength saving throw or be knocked prone." 2024 has it in the attack's
# own words instead (data/in_app.json, ui/dm_card.gd charge_rider).

const MonsterSaves := preload("res://core/monster_saves.gd")
const RUN := "moves at least (\\d+) (?:ft\\.?|feet) straight toward a (?:target|creature) and then hits it with (?:an? |its )([a-z]+)(?: attack)? on the same turn"
const MORE := "extra (?:\\d+ \\()?(\\d+d\\d+)\\)?(?: ([a-z]+))? damage"
const AGAIN := "[Ii]f the target is prone, the [a-z -]+ can make (?:one|another) (?:([a-z]+) attack|attack with its ([a-z]+))"

# What a run adds to this attack: {do: "extra", if: "charge", ft, dice, type, rec: the save it asks for
# (core/monster_saves.gd read), then: the attack it may make at a Prone target as a bonus action}. {} when it has none.
static func of(st: Dictionary, a: Dictionary) -> Dictionary:
	if not a.has("hit"):
		return {}
	for x in st.get("traits", []):
		if not (x is Dictionary):
			continue
		var words := " ".join(str(x.get("desc", "")).replace("’", "'").split("\n", false))
		var run := RegEx.create_from_string(RUN).search(words)
		if run == null or run.get_string(2) != str(a.get("name", "")).get_slice(" (", 0).to_lower():
			continue
		var out := {"do": "extra", "if": "charge", "ft": int(run.get_string(1)), "dice": "", "type": ""}
		var more := RegEx.create_from_string(MORE).search(words)
		if more != null:
			out.dice = more.get_string(1)
			var own: Array = a.get("dmg", [])
			out.type = more.get_string(2) if more.get_string(2) != "" else (str(own[0].get("type", "")) if own.size() else "")  # an elk's "extra 7 (2d6) damage"
		# ("ft. away" would end the sentence for the reader.)
		var rec := MonsterSaves.read({"desc": words.replace("ft.", "feet")})
		if rec.size():
			out["rec"] = rec
		var again := RegEx.create_from_string(AGAIN).search(words)
		if again != null:
			out["then"] = _named(st, again.get_string(1) + again.get_string(2))
		return out
	return {}

# "STR save or Prone", for its chip.
static func save_words(s: Dictionary) -> String:
	return "%s save or %s" % [str(s.rec.ab).to_upper(), MonsterSaves.short(s.rec)] if s.has("rec") else ""

static func _named(st: Dictionary, word: String) -> String:
	for a in st.get("actions", []):
		if a is Dictionary and str(a.get("name", "")).get_slice(" (", 0).to_lower() == word:
			return str(a.name).get_slice(" (", 0)
	return word.capitalize()
