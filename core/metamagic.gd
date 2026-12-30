extends RefCounted
# Metamagic, as the spell is cast (SRD 5.1 p. 44, SRD 5.2 p. 66-67; the user's pick A, 2026-12-25,
# mockups/shots/app/srd-batch2-options-metamagic.jpg): buttons in the opened spell, above its levels. The quick Cast
# stays a plain cast. What each does is done where the spell is cast (ui/sheet.gd _cast); this only knows the rules.
#   Careful     some of the creatures in it succeed on their save; 2024: and take nothing where a success halves it.
#   Distant     twice the range; a touch, 30 ft.
#   Extended    twice the duration, a day at most; 2024: advantage on the saves to keep concentrating on it.
#   Heightened  one target's save at disadvantage: 2014 its first (3 points), 2024 every one (2 points).
#   Quickened   the bonus action (core/bonus.gd QUICK_COST; from the turn's Bonus list too).
#   Subtle      no words or gestures; 2024: nor materials without a cost (core/materials.gd).
#   Transmuted  2024: another damage type of the six.
#   Twinned     2014: a second creature, for the spell's level in points; 2024: one level higher, for one creature more.
# Not here, since they come after a roll: Empowered (ui/empower.gd) and 2024's Seeking (core/again.gd).

const U := preload("res://core/util.gd")
const Edition := preload("res://core/edition.gd")
const Effects := preload("res://core/effects.gd")
const SrdSpells := preload("res://core/srd_spells.gd")
const InApp := preload("res://core/in_app.gd")
const Area := preload("res://core/area.gd")

const NAMES := ["Careful", "Distant", "Extended", "Heightened", "Quickened", "Subtle", "Transmuted", "Twinned"]
# In sorcery points. 2014's Twinned is by the spell's level (cost, below); its book has no Transmuted or Seeking.
const COST := {
	"2014": {"Careful": 1, "Distant": 1, "Empowered": 1, "Extended": 1, "Heightened": 3, "Quickened": 2, "Subtle": 1, "Twinned": 1},
	"2024": {"Careful": 1, "Distant": 1, "Empowered": 1, "Extended": 1, "Heightened": 2, "Quickened": 2, "Seeking": 1, "Subtle": 1, "Transmuted": 1, "Twinned": 1}}
const TYPES := ["acid", "cold", "fire", "lightning", "poison", "thunder"]
const DAY := 14400  # rounds

# Knows this option, in this character's own rules ("Metamagic Options: Careful Spell" as D&D Beyond names it).
static func knows(ch: Dictionary, n: String) -> bool:
	return COST[_year(ch)].has(n) and U.ag(ch, "features").any(func(f): return f is Dictionary and str(f.get("name", "")).contains(n + " Spell"))

static func _year(ch: Dictionary) -> String:
	return "2024" if Edition.is_2024(ch) else "2014"

# The options with a button, for a character with sorcery points.
static func known(ch: Dictionary) -> Array:
	return NAMES.filter(func(n): return knows(ch, n)) if not points(ch).is_empty() else []

# {key, max, left} of the Sorcery Points, {} without the counter.
static func points(ch: Dictionary) -> Dictionary:
	var tr: Dictionary = load("res://core/bonus.gd").sorcery(ch)
	return {"key": str(tr.key), "max": int(tr.max), "left": maxi(0, int(tr.max) - int(tr.used))} if not tr.is_empty() else {}

static func points_said(n: int) -> String:
	return "%d sorcery point%s" % [n, "" if n == 1 else "s"]

# What an option costs on a spell cast at this level.
static func cost(ch: Dictionary, n: String, lv := 0) -> int:
	var y := _year(ch)
	return maxi(1, lv) if n == "Twinned" and y == "2014" else int(COST[y].get(n, 1))

static func cost_all(ch: Dictionary, picks: Array, lv := 0) -> int:
	return picks.reduce(func(a, n): return a + cost(ch, n, lv), 0)

# How many on one spell: one. 2024's Sorcery Incarnate (7): "While your Innate Sorcery feature is active, you can use
# up to two of your Metamagic options on each spell you cast."
static func most(ch: Dictionary) -> int:
	return 2 if Edition.is_2024(ch) and (Effects.class_level(ch, "Sorcerer") >= 7 or Effects.has_feature(ch, "Sorcery Incarnate")) and Effects.is_on(ch, "Innate Sorcery") else 1

# "a number of … up to your Charisma modifier (minimum of one)": Careful's creatures, Empowered's dice.
static func upto(cha_mod: int) -> int:
	return maxi(1, cha_mod)

# ---------- what it can go on ----------

# The save a creature makes against it, "" for none (Contact Other Plane's is your own).
static func _save(sp: Dictionary) -> String:
	return "" if SrdSpells.DCS.has(str(sp.get("name", ""))) else str(U.orv(sp.get("save"), ""))

static func _range(sp: Dictionary) -> Dictionary:
	var r = U.dg(sp, "computed").get("range")
	return r if r is Dictionary else U.dg(sp, "range")

# Its duration as [rounds, whether it gives a number].
static func _lasts(sp: Dictionary) -> Array:
	var m := _dur().search(str(U.orv(sp.get("duration"), "")).to_lower())
	if m == null:
		return [0, false]
	return [int(m.get_string(1)) * int({"round": 1, "minute": 10, "hour": 600, "day": DAY}[m.get_string(2)]), true]

static func _dur() -> RegEx:
	return RegEx.create_from_string("(\\d+)\\s*(round|minute|hour|day)")

# The types it deals that Transmuted can change.
static func changes(ch: Dictionary, sp: Dictionary) -> Array:
	var out := []
	var by := SrdSpells.called(str(sp.get("name", "")))
	if by == "Prismatic Spray":  # its rays' colours, a type each
		return SrdSpells.RAYS.values().map(func(r): return str(r[1])).filter(func(x): return x in TYPES)
	if SrdSpells.LAYERS.has(by):
		return (SrdSpells.LAYERS[by] as Array).filter(func(x): return x in TYPES)
	for ty in [str(U.dg(U.dg(sp, "computed"), "damage").get("type", U.dg(sp, "damage").get("type", ""))), str(SrdSpells.plus_of(ch, sp).get("type", "")),
			str(SrdSpells.second_of(ch, str(sp.get("name", "")), 0).get("type", ""))]:  # (Ice Knife's burst)
		if ty.to_lower() in TYPES and not (ty.to_lower() in out):
			out.append(ty.to_lower())
	return out

# A higher slot takes one creature more (2024's Twinned): "one additional creature for each spell slot level above 1",
# or "up to three willing creatures (including yourself) for each spell slot level above 7" (Etherealness).
static func _one_more(sp: Dictionary, y: String) -> bool:
	var n := str(sp.get("name", ""))
	return int(InApp.buff_of(n, y).get("up", 0)) > 0 or int(InApp.save_cond_in(sp, y).get("up", 0)) > 0 \
		or RegEx.create_from_string("(?i)(?:(?:additional|another|more) (?:\\w+ )?|up to \\w+ (?:willing )?)(?:creature|target|humanoid|beast)s?[^.]{0,30} for (?:each|every) (?:spell )?slot level above").search(str(sp.get("description", ""))) != null

# 2014's Twinned, by name, where nothing in the data tells (the review, 2026-12-26: Tongues and Power Word Kill were
# refused, Light and Wall of Stone taken): cast on one creature, with no attack, save, healing or "buff" of its own…
const ONE := ["Animal Messenger", "Arcanist's Magic Aura", "Awaken", "Counterspell", "Dispel Magic", "Greater Restoration", "Hex", "Hunter's Mark", "Irresistible Dance",
	"Lesser Restoration", "Maze", "Message", "Nondetection", "Power Word Kill", "Raise Dead", "Reincarnate", "Remove Curse", "Resurrection", "Revivify", "Sending",
	"Sequester", "Spare the Dying", "Tongues", "True Polymorph", "True Resurrection", "True Strike"]
# …on an object, a place or a thing it makes, though it has one of those…
const NOT_ON := ["Arcane Hand", "Arcane Sword", "Control Water", "Forcecage", "Guardian of Faith", "Hallow", "Heat Metal", "Light", "Magic Weapon", "Prismatic Wall",
	"Shillelagh", "Spiritual Weapon", "Wall of Stone"]
# …and on several, whatever its words say first.
const SEVERAL := ["Acid Splash", "Chain Lightning", "Enthrall", "Ice Knife", "Magic Missile", "Scorching Ray", "Telekinesis", "Wind Wall"]

# A spell the free rules haven't got (an import's): its own words name one creature.
static func _on_creature(sp: Dictionary) -> bool:
	return SrdSpells.find(str(sp.get("name", "")), "2014").is_empty() and RegEx.create_from_string("(?i)\\b(?:a|an|one|the) (?:[\\w-]+ ){0,3}(?:creature|humanoid|beast)s? (?:\\w+ ){0,2}(?:you (?:touch|can see|choose)|within range|of your choice)|\\b(?:touch|choose|target) (?:a|an|one) (?:[\\w-]+ ){0,3}(?:creature|humanoid|beast)\\b") \
		.search(str(sp.get("description", ""))) != null

# 2014's Twinned: "a spell must be incapable of targeting more than one creature at the spell's current level". Why it
# isn't one, or "".
static func _not_single(sp: Dictionary, lv: int) -> String:
	var n := str(sp.get("name", ""))
	var base := int(U.num(sp.get("level")))
	var over := maxi(0, lv - base)
	var bf := InApp.buff_of(n, "2014")
	var sc := InApp.save_cond_in(sp, "2014")
	if str(_range(sp).get("origin", "")) == "Self":
		return "Its range is you, so it can't be twinned."
	var by := SrdSpells.called(n)
	if by in ONE:
		return ""
	if by in NOT_ON:
		return "It isn't cast on a creature, so there's nothing to twin."
	if not Area.of_spell(sp, lv).is_empty() or n in SrdSpells.TICKED or by in SEVERAL \
			or int(bf.get("who", 1)) + int(bf.get("up", 0)) * over > 1 or maxi(1, int(sc.get("many", 1))) + int(sc.get("up", 0)) * over > 1 \
			or load("res://ui/heal_pick.gd").most_of(sp) > 1 or (over > 0 and _one_more(sp, "2014")) \
			or RegEx.create_from_string("(?i)\\b(?:up to|maximum of|one or) (?:two|three|four|five|six|eight|nine|ten|twelve|\\d+) (?:\\w+ )?(?:creatures|targets)|each creature|any number of (?:\\w+ )?creatures|(?:second|different) creature").search(str(sp.get("description", ""))) != null:
		return "It can take more than one creature%s, so it can't be twinned." % (" at level %d" % lv if over > 0 else "")
	if sp.get("attack") == null and _save(sp) == "" and sp.get("healing") == null and bf.is_empty() and not _on_creature(sp):
		return "It isn't cast on a creature, so there's nothing to twin."
	return ""

# Why this option can't go on this spell, "" when it can. lv: the level it's cast at.
static func why_not(ch: Dictionary, sp: Dictionary, n: String, lv := 0) -> String:
	var r := _range(sp)
	var touch: bool = str(r.get("origin", "")) == "Touch"
	match n:
		"Careful":
			if _save(sp) == "":
				return "Careful is for a spell others save against."
			if str(sp.get("name", "")) in SrdSpells.TICKED:
				return "You tick who's in this one: leave them out."
			if Area.of_spell(sp, lv).is_empty():
				return "Careful protects others in an area. This one takes only those you pick."
		"Distant":
			if str(r.get("origin", "")) == "Self" or (not touch and int(U.num(r.get("feet"))) < 5):
				return "Its range is you, so Distant does nothing." if str(r.get("origin", "")) == "Self" else "It has no range in feet to double."
		"Extended":
			var d := _lasts(sp)
			if int(d[0]) < 10:
				return "Extended is for a spell that lasts a minute or longer."
			if int(d[0]) >= DAY:
				return "It lasts a day already, the most Extended can give."
		"Heightened":
			if _save(sp) == "":
				return "Heightened is for a spell a creature saves against."
			if SrdSpells.saves_after(sp):
				return "The DM does its save after the hit, so the app can't make it a Heightened one."
		"Quickened":
			if not load("res://core/bonus.gd").quick_ok(sp):
				return "Only a spell cast with 1 action can be quickened."
		"Subtle":
			var c := str(U.orv(sp.get("components"), "")).get_slice("(", 0)
			if c != "" and not c.contains("V") and not c.contains("S"):
				return "It has no words or gestures to leave out."
		"Transmuted":
			# D&D Beyond's own Chromatic Orb has no list: the free rules' (by name), as its cast asks (ui/sheet.gd _cast).
			if U.ag(U.dg(sp, "damage"), "choose").size() or (not SrdSpells.LAYERS.has(SrdSpells.called(str(sp.get("name", "")))) \
					and U.ag(U.dg(SrdSpells.find(str(sp.get("name", "")), _year(ch)), "damage"), "choose").size()):
				return "You pick its damage type as you cast it already."
			if changes(ch, sp).is_empty():
				return "Transmuted is for acid, cold, fire, lightning, poison or thunder damage."
		"Twinned":
			if _year(ch) == "2014":
				return _not_single(sp, lv)
			if not _one_more(sp, "2024"):
				return "Twinned is for a spell that takes one more creature with a higher slot (Charm Person)."
	return ""

# Why it can't be cast with these at this level: one that doesn't fit, too many, too few points. "" when it can.
static func stop(ch: Dictionary, sp: Dictionary, picks: Array, lv: int) -> String:
	for n in picks:
		if not knows(ch, n):
			return "You don't know %s Spell." % n
		var why := why_not(ch, sp, n, lv)
		if why != "":
			return why
	if picks.size() > most(ch):
		return "One Metamagic option on a spell." if most(ch) == 1 else "Two Metamagic options on a spell at most."
	var need := cost_all(ch, picks, lv)
	var left := int(points(ch).get("left", 0))
	return "It takes %s: you have %d. A long rest brings them back." % [points_said(need), left] if need > left else ""

# What it does to this spell, for the line under the buttons.
static func does(ch: Dictionary, sp: Dictionary, n: String, cha_mod: int) -> String:
	var y24 := _year(ch) == "2024"
	match n:
		"Careful":
			var many := upto(cha_mod)
			var who := "one other you pick makes its save" if many == 1 else "up to %d others you pick make their save" % many
			return who + ((", and take%s nothing" % ("s" if many == 1 else "")) if y24 or not SrdSpells.half(sp) else " (half damage)")
		"Distant":
			return "you can cast it 30 ft away" if str(_range(sp).get("origin", "")) == "Touch" else "it reaches %d ft" % (int(U.num(_range(sp).get("feet"))) * 2)
		"Extended":
			return "it lasts %s%s" % [_long(sp), ", with advantage on the saves to keep it" if y24 and sp.get("concentration") else ""]
		"Heightened":
			return "one target rolls its save%s with disadvantage" % ("s" if y24 else "")
		"Quickened":
			return "it takes your bonus action"
		"Subtle":
			return "no words or gestures" + (", and no materials but costly ones" if y24 else "")
		"Transmuted":
			var of := changes(ch, sp)
			return "its %s damage becomes another type" % " or ".join(of) if of.size() < 3 else "one of its damage types becomes another"
		"Twinned":
			return "one creature more" if y24 else "the same spell on a second creature too"
	return ""

# ---------- what it does ----------

# Twice this long, a day at most: "Up to 1 minute" → "Up to 2 minutes".
static func longer(dur: String) -> String:
	var m := _dur().search(dur.to_lower())
	if m == null:
		return dur
	var n := int(m.get_string(1)) * 2
	var unit := m.get_string(2)
	if unit == "hour":
		n = mini(n, 24)
	return dur.left(m.get_start()) + "%d %ss" % [n, unit] + dur.substr(m.get_end()).trim_prefix("s")

static func _long(sp: Dictionary) -> String:
	var m := _dur().search(longer(str(sp.get("duration", ""))).to_lower())
	return "%s %ss" % [m.get_string(1), m.get_string(2)] if m != null else "longer"

# The spell as it's cast with these: a copy, with its longer range and duration.
static func shaped(sp: Dictionary, picks: Array) -> Dictionary:
	var out := sp.duplicate(true)
	if "Distant" in picks:
		for box in [out, out.get("computed")]:
			if box is Dictionary and box.get("range") is Dictionary:
				var r: Dictionary = (box.range as Dictionary).duplicate()
				if str(r.get("origin", "")) == "Touch":
					r.merge({"origin": "Ranged", "feet": 30}, true)
				elif r.get("feet") != null:
					r["feet"] = int(U.num(r.feet)) * 2
				box["range"] = r
	if "Extended" in picks:
		out["duration"] = longer(str(U.orv(sp.get("duration"), "")))
	return out

# A spell this character cast lasts twice as long (state.extended), until it's cast again without.
static func extend(ch: Dictionary, spell: String, on: bool) -> void:
	var st: Dictionary = load("res://core/play.gd")._state(ch)
	var ext: Dictionary = U.dg(st, "extended").duplicate()
	if on:
		ext[spell] = true
	else:
		ext.erase(spell)
	if ext.is_empty():
		st.erase("extended")
	else:
		st["extended"] = ext

static func extended(ch: Dictionary, spell: String) -> bool:
	return spell != "" and U.dg(U.dg(ch, "state"), "extended").has(spell)

# n more points spent (back < 0: given back). {key, n}, for Play.unspend.
static func spend(ch: Dictionary, n: int) -> Dictionary:
	var Play = load("res://core/play.gd")
	for tr in Play.trackers(ch):
		if str(tr.key) == str(points(ch).get("key", "")):
			Play.set_used(ch, str(tr.key), clampi(int(tr.used) + n, 0, int(tr.max)))
			return {"key": str(tr.key), "n": n}
	return {}

# ---------- Empowered ----------

static func _roll_re() -> RegEx:
	return RegEx.create_from_string("^(\\d+)d(\\d+) \\((yours: )?([\\d, ]+)\\)(?: ([+−]) (\\d+))? = (\\d+)")

# A damage roll's words read back ("8d6 (6, 1, 4…) + 3 = 27"): {n, die, vals, plus, own (typed: only its sum is
# known), rest}, {} when it has no dice.
static func dice_in(text: String) -> Dictionary:
	var m := _roll_re().search(text)
	if m == null:
		return {}
	var own := m.get_string(3) != ""
	return {"n": int(m.get_string(1)), "die": int(m.get_string(2)), "own": own, "vals": [] if own else Array(m.get_string(4).split(", ")).map(func(x): return int(x)),
		"plus": int(m.get_string(6)) * (-1 if m.get_string(5) == "−" else 1), "rest": text.substr(m.get_end())}

# The same roll with these dice rolled again (got: {which: its new number}): [text, total], in the same words.
static func again(text: String, got: Dictionary) -> Array:
	var d := dice_in(text)
	var vals: Array = d.vals.duplicate()
	for k in got:
		vals[int(k)] = int(got[k])
	var sum: int = vals.reduce(func(a, b): return a + b, 0) + int(d.plus)
	var rest := still_less(str(d.rest), sum)
	return ["%dd%d (%s)%s = %d%s" % [d.n, d.die, ", ".join(vals.map(func(x): return str(x))), " %s %d" % ["+" if int(d.plus) > 0 else "−", absi(int(d.plus))] if int(d.plus) != 0 else "", sum, rest[0]], rest[1]]

# What Weakened took off the roll (ui/sheet.gd _weaker: ", less 1d8 (4) = 4 (Weakened): 23") stays off the new one:
# [those words with their new total, the total].
static func still_less(rest: String, sum: int) -> Array:
	var out := ""
	var at := 0
	for m in RegEx.create_from_string("(, less [^=]*= (\\d+) \\(Weakened\\): )\\d+").search_all(rest):
		sum = maxi(0, sum - int(m.get_string(2)))
		out += rest.substr(at, m.get_start() - at) + m.get_string(1) + str(sum)
		at = m.get_end()
	return [out + rest.substr(at), sum]

# The dice to light up first: the lowest, those under the die's average only.
static func worst(vals: Array, die: int, most_of: int) -> Array:
	var order := range(vals.size())
	order.sort_custom(func(a, b): return vals[a] < vals[b] or (vals[a] == vals[b] and a < b))
	return order.filter(func(k): return int(vals[k]) * 2 < die + 1).slice(0, most_of)
