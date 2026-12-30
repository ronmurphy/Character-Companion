# What a failed save leaves on one for a while that is no condition of the rules' own: the Slow spell, a copper
# dragon's or a stone golem's slowness, a gold dragon's Weakening Breath, Ray of Enfeeblement, Confusion and 2014's
# diseases of Contagion. The app keeps each as it
# keeps a condition (the fight's conds, a sheet's state.conditions), by a word of its own, so its rounds, its save
# again, the caster's concentration and the DM's Undo are the condition's. An older app shows the word and counts nothing.
extends RefCounted

const SLOWED := "Slowed"  # the spell, both years
const HALF := "Half speed"  # the breath and 2014's golem: no −2, and 2024's breath doesn't limit the attacks
const WEAK := "Weakened"  # 2014's gold dragon; 2024's and the ray have their die in the name: "Weakened −1d8"
const FEEBLE := "Enfeebled"  # 2014's ray
const CONFUSED := "Confused"  # the spell, both years: a d10 as each of its turns starts (core/turn_due.gd _wild)
const MINDFIRE := "Mindfire"
# What a monster's spell leaves on a player beside its damage (core/monster_cast.gd LEAVES), both years' words:
const CHILLED := "Chilled"  # Ray of Frost: "its speed is reduced by 10 feet until the start of your next turn"
const SHOCKED := "Shocked"  # 2014's Shocking Grasp: "it can't take reactions until the start of its next turn"
const MOCKED := "Mocked"  # Vicious Mockery: "disadvantage on the next attack roll it makes before the end of its next turn"
const OUTLINED := "Outlined"  # Faerie Fire: attacks on it have advantage "if the attacker can see it" (core/fight.gd next_adv)
const LEFT := [CHILLED, SHOCKED, MOCKED, OUTLINED]
const TOUCHED := "Intoxicated"  # 2014's lamia, a curse of an hour
# 2014's Contagion: each disease, and the ability whose checks and saves have disadvantage (Flesh Rot's: checks only).
const ILL := {"Blinding Sickness": "wis", "Filth Fever": "str", "Flesh Rot": "cha", MINDFIRE: "int", "Seizure": "dex", "Slimy Doom": "con"}
const ILL_MORE := {"Blinding Sickness": "It's Blinded too.", "Filth Fever": "So have attacks that use Strength.", "Flesh Rot": "Vulnerable to all damage: double it by hand.",
	MINDFIRE: "In a fight it acts as if confused.", "Seizure": "So have attacks that use Dexterity.", "Slimy Doom": "Any damage stuns it until the end of its next turn."}

static func is_one(n: String) -> bool:
	return n in [SLOWED, HALF, WEAK, FEEBLE, CONFUSED, TOUCHED] or n in LEFT or ILL.has(n) or n.begins_with(WEAK + " −")

# Those among a list of conditions (names, or {n} as the fight keeps them, {name} as a sheet does).
static func of(conds) -> Array:
	return (conds as Array).map(func(c): return str(c.get("n", c.get("name", ""))) if c is Dictionary else str(c)).filter(is_one) if conds is Array else []

static func icon(n: String) -> String:
	if ILL.has(n) or n == TOUCHED:
		return "Poisoned"
	return "Slowed" if n in [SLOWED, HALF, CHILLED] else ("Stunned" if n == CONFUSED else ("Vexed" if n == OUTLINED else "Sapped"))

# The one that halves its speed, takes its reactions and one of action or bonus action; "" for none.
static func slow(conds) -> String:
	for n in of(conds):
		if n in [SLOWED, HALF]:
			return n
	return ""

# The one that has it roll a d10 as its turn starts, "" for none.
static func wild(conds) -> String:
	for n in of(conds):
		if n in [CONFUSED, MINDFIRE]:
			return n
	return ""

# The one that takes its reactions, "" for none.
static func no_react(conds) -> String:
	return slow(conds) if slow(conds) != "" else (wild(conds) if wild(conds) != "" else (SHOCKED if SHOCKED in of(conds) else ""))

# The disease (or the lamia's curse) that gives disadvantage on its saves (or checks) with that ability, "" for none.
static func ill(conds, ab: String, check := false) -> String:
	for n in of(conds):
		if (str(ILL.get(n, "")) == ab and (check or n != "Flesh Rot")) or (n == TOUCHED and (check or ab == "wis")):
			return n
	return ""

# "It can't make more than one attack": the spell in both years, the others by 2014's words only.
static func one_attack(conds, y24: bool) -> bool:
	return SLOWED in of(conds) or (HALF in of(conds) and not y24)

# Off its AC and its DEX saves.
static func less(conds) -> int:
	return 2 if SLOWED in of(conds) else 0

# The one that gives disadvantage on what uses Strength, "" for none.
static func weak(conds) -> String:
	for n in of(conds):
		if n.begins_with(WEAK) or n == "Filth Fever":
			return n
	return ""

# What of these gives disadvantage on its rolls with that ability, as a line says it: "weakened", "filth fever", "".
static func bad(conds, ab: String, check := false) -> String:
	return (weak(conds) if ab == "str" and weak(conds) != "" else ill(conds, ab, check)).get_slice(" −", 0).to_lower()

# The dice off each of its damage rolls: ["1d8"].
static func dice(conds) -> Array:
	return of(conds).filter(func(n): return n.contains("−")).map(func(n): return n.get_slice("−", 1))

# What a stat block's words of a failure leave on one: ["Half speed"], ["Weakened −1d6"]. s: in lower case.
static func read(s: String) -> Array:
	if s.contains("speed is halved") and s.contains("reactions"):
		return [HALF]
	if s.contains("disadvantage on wisdom saving throws and all ability checks"):
		return [TOUCHED]
	if s.contains("disadvantage on strength-based"):
		var d := RegEx.create_from_string("subtracts \\d+ \\((\\d+d\\d+)\\) from").search(s)
		return [WEAK + (" −" + d.get_string(1) if d != null else "")]
	return []

# What it does, for the sheet's Status, the chips and the turn's reminder. me: "your".
static func rule(n: String, y24: bool, me := true) -> String:
	var its := "your" if me else "its"
	if n in [SLOWED, HALF]:
		var out := "Speed halved, no reactions. On %s turn an action or a bonus action, not both" % its
		out += ", and only one attack." if one_attack([n], y24) else "."
		if n == SLOWED:
			out += " −2 to AC and DEX saves. " + ("A spell with a somatic part fails 25% of the time." if y24 else "A spell cast with an action: roll a d20, and on 11 or higher it takes effect next turn, with that turn's action.")
		return out
	if n == CONFUSED:
		return "No reactions%s. As %s turn starts, a d10 says what %s." % [" or bonus actions" if y24 else "", its, "you do" if me else "it does"]
	if ILL.has(n):
		return "Disadvantage on %s checks%s. %s" % [str(ILL[n]).to_upper(), " and saves" if n != "Flesh Rot" else "", ILL_MORE[n]]
	if n == TOUCHED:
		return "A curse: disadvantage on WIS saves and on all ability checks."
	if n == FEEBLE:
		return "Half damage with weapon attacks that use Strength."
	if n in LEFT:
		return {CHILLED: "10 ft less speed.", SHOCKED: "No reactions.", MOCKED: "Disadvantage on %s next attack roll." % its,
			OUTLINED: "Whoever can see %s has advantage on attack rolls against %s, and being invisible doesn't help." % (["you", "you"] if me else ["it", "it"])}[n]
	return "Disadvantage on Strength attacks, checks and saves." + ("" if dice([n]).is_empty() else " %s off each of %s damage rolls." % [dice([n])[0], its])

# The same in a few words, for the token's flash as its turn starts.
static func short(n: String, y24: bool) -> String:
	if n in [SLOWED, HALF]:
		return "an action or a bonus action, not both" + ("; one attack" if one_attack([n], y24) else "")
	if n == CONFUSED:
		return "a d10 for this turn"
	if ILL.has(n):
		return "%s rolls at disadvantage" % str(ILL[n]).to_upper()
	if n in LEFT:
		return {CHILLED: "10 ft less speed", SHOCKED: "no reactions", MOCKED: "the next attack at disadvantage", OUTLINED: "attacks on it have advantage"}[n]
	if n == TOUCHED:
		return "WIS saves and all checks at disadvantage"
	return "half damage with Strength" if n == FEEBLE else "Strength rolls at disadvantage"

# A monster's attack that uses Strength; the stat blocks don't say which do. Its damage bonus is its Strength's, or in
# melee its bonus to hit is (a camel's Bite prints no bonus to damage, a glabrezu's Fist its Dexterity's). A ranged one
# that could be its Dexterity's is; one with no bonus to damage is no weapon (a priest's Radiant Flame).
static func by_str(st: Dictionary, a: Dictionary) -> bool:
	var ab = st.get("abilities")
	var desc := str(a.get("desc", ""))
	if not a.has("hit") or not (ab is Array) or (ab as Array).size() < 6 or desc.contains("Spell Attack"):
		return false
	var mods: Array = (ab as Array).map(func(x): return floori((int(x) - 10) / 2.0))
	var d: String = str(a.dmg[0].get("dice", "")) if a.get("dmg") is Array and (a.dmg as Array).size() and a.dmg[0] is Dictionary else ""
	var m := RegEx.create_from_string("^\\d+d\\d+\\s*([+-]\\s*\\d+)?$").search(d.replace("−", "-"))
	var cr := float(st.get("cr", 0))
	var hit := int(a.hit) - (2 if cr < 5 else 2 + ceili((cr - 4) / 4.0))
	var ranged := desc.begins_with("Ranged")
	# A druid's Verdant Wisp, a mummy lord's Channel Negative Energy: magic from afar, no weapon thrown or drawn.
	if ranged and not str(a.dmg[0].get("type", "") if d != "" else "").to_lower() in ["", "bludgeoning", "piercing", "slashing"]:
		return false
	var b := int(m.get_string(1).replace(" ", "")) if m != null else hit
	if not ranged and hit == int(mods[0]) and (hit != int(mods[1]) or m == null or m.get_string(1) == ""):
		return true
	return b == int(mods[0]) and (int(mods[1]) != b or not ranged)
