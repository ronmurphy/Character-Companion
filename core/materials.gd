# Spell materials (a house rule: core/house.gd "materials"; the user's pick C of
# mockups/shots/app/materials-options.jpg, 2026-12-16; "at least the gemstones enforcement for the spell
# that names them … players die at inopportune times").
# SRD 5.1: "A character can use a component pouch or a spellcasting focus … in place of the components
# specified for a spell. But if a cost is indicated for a component, a character must have that specific
# component before he or she can cast the spell. If a spell states that a material component is consumed by
# the spell, the caster must provide this component for each casting of the spell." SRD 5.2: a pouch or a
# focus "if a spell doesn't consume its materials and doesn't specify a cost for them".
#
# An item's worth goes in its name, "Diamond (300 gp)", so it goes along with loot, a gift and a saved file.
#   check(ch, sp) -> {} (nothing asked) or {ok, needs: [{words, used, ok, have, low}], plain: {…} or {}}
#   why_not(ch, sp) -> ""  or why it can't be cast; lines(ch, sp) -> [[text, "need"|"ok"|"no"]] for its card
#   take(ch, sp) -> what the cast used up, for give_back() (core/play.gd cast and unspend)
#   asks(ch, sp) -> {} or what it's counted by (Create Undead's corpses), for the question before the cast
#   unsaid(ch, sp) -> {} or the gem whose worth nobody wrote down, for the question before the cast
extends RefCounted

const U := preload("res://core/util.gd")
const Edition := preload("res://core/edition.gd")

# The table's rule, for every sheet on this device while it's here (core/table_net.gd _sync_materials):
# "off" (nobody asks; away from a table too), "costly" (what has a cost or is used up), "all" (the free
# rules: a pouch or a focus for the rest too).
static var rule := "off"

# The spell being cast with 2024's Subtle Spell (its key), while ui/sheet.gd _cast_subtle casts it: "cast it
# without any … Material components, except Material components that are consumed by the spell or that have a
# cost specified in the spell" (SRD 5.2). 2014's leaves out only the words and the gestures.
static var subtle := ""

const GP := {"cp": 0.01, "sp": 0.1, "ep": 0.5, "gp": 1.0, "pp": 10.0}
# Stones by name; "gem" and "jewel" in a spell's words mean any of them.
const STONES := ["black pearl", "black onyx", "onyx", "diamond", "ruby", "sapphire", "emerald", "pearl", "jade", "agate", "jacinth", "opal",
	"amethyst", "topaz", "garnet", "citrine", "moonstone", "bloodstone", "carnelian", "zircon", "aquamarine", "peridot", "spinel", "tourmaline",
	"alexandrite", "amber", "coral", "jasper", "quartz", "turquoise", "lapis lazuli", "malachite", "obsidian", "chrysoprase", "sardonyx", "tiger eye", "star rose quartz"]
const GEMS := ["gem", "gemstone", "jewel"]
# Other things the spells ask for, most exact first: the word in the spell, and what an item may be called.
const THINGS := [["holy symbol", []], ["holy water", []], ["incense", []], ["charcoal", []], ["herb", []], ["oil", []], ["unguent", []],
	["ointment", ["mushroom powder"]], ["mushroom powder", ["ointment"]], ["chalk", []], ["ink", []], ["salt", []], ["mercury", []], ["phosphorus", []],
	["circlet", []], ["bowl", []], ["statuette", ["statue", "figurine"]], ["statue", ["statuette", "figurine"]], ["figurine", ["statuette", "statue"]],
	["depiction", ["statuette", "statue", "portrait"]], ["reliquary", []], ["ring", []], ["chest", []], ["replica", ["statuette"]], ["crystal ball", []], ["mirror", []], ["font", []],
	["horn", []], ["glass eye", []], ["vessel", ["urn", "coffin", "sarcophagus"]], ["urn", []], ["coffin", []], ["container", []], ["door", ["portal"]], ["portal", ["door"]], ["spoon", []],
	["token", ["augury sticks", "bones", "cards", "runes"]], ["stick", ["bones", "cards", "runes"]], ["divin", ["augury sticks", "bones", "cards", "runes"]], ["strip", ["ivory"]],
	["silver bar", ["bar of silver"]], ["bar of silver", ["silver bar"]], ["rod", []], ["sword", []], ["object", ["dragon"]], ["focus", []], ["crystal", []], ["brazier", []]]
const DUST_OF := ["gold", "silver", "iron", "platinum"]
# What can be used a bit at a time: some of a 100 gp vial of dust is still dust (a stone is spent whole).
const LOOSE := ["dust", "powder", "incense", "ink", "oil", "unguent", "ointment", "herb", "chalk", "salt", "charcoal"]

static var _read := {}  # a component text → needs_of's answer
static var _res := {}

static func _re(p: String) -> RegEx:
	if not _res.has(p):
		_res[p] = RegEx.create_from_string(p)
	return _res[p]

static func _n(x: String) -> float:
	return float(x.replace(",", ""))

# ---------- what a spell asks for ----------

# Its components as written ("V, S, M (a pinch of salt)"): the sheet's own; the free rules' when the sheet
# has none in words (a PDF lists only the letters).
static func text_of(ch: Dictionary, sp: Dictionary) -> String:
	var c := str(U.orv(sp.get("components"), ""))
	if c.contains("(") or (c != "" and not c.contains("M")):
		return c
	var e: Dictionary = load("res://core/srd_spells.gd").find(str(sp.get("name", "")), Edition.of(ch))
	return str(e.get("components", c)) if not e.is_empty() else c

# The words in the brackets, or "" when it has no material component.
static func _inside(comps: String) -> String:
	if not comps.get_slice("(", 0).contains("M"):
		return ""
	var a := comps.find("(")
	return comps.substr(a + 1).strip_edges().trim_suffix(")").strip_edges() if a >= 0 else ""

# The costly ones, and those used up: [{words, any: [what an item may be called], dust, gem (any stone does),
# gp (its worth, all together), sum (several may add up), used, coin, per (one for each corpse)}]. [] for a
# pouch's or a focus's.
static func needs_of(comps: String) -> Array:
	var txt := _inside(comps).replace("’", "'").replace("—worth", " worth").replace("-worth", " worth").replace("—such", ", such").replace("-such", ", such").replace("—", ", ")
	if _read.has(txt):
		return _read[txt]
	var out := []
	var low := txt.to_lower()
	var costs := _re("(\\d[\\d,]*)\\s*\\+?\\s*(gp|sp|cp|ep|pp)\\b").search_all(low)
	if costs.is_empty():
		var coin := _re("(\\d+) (copper|silver|gold|platinum) pieces?").search(low)
		if not low.contains("consume"):
			pass
		elif coin != null:
			out.append({"words": txt.substr(coin.get_start(), coin.get_end() - coin.get_start()), "any": [], "dust": false, "gem": false, "gp": 0.0, "sum": true, "used": true,
				"coin": [int(coin.get_string(1)), str(coin.get_string(2)).left(1) + "p"]})
		else:
			out.append(_need(_clean(low), "", 0.0, 1, true))
	var all_used := _re("all of which [a-z ]*consume").search(low) != null
	for i in costs.size():
		var m: RegExMatch = costs[i]
		var before := low.substr(costs[i - 1].get_end() if i > 0 else 0, m.get_start() - (costs[i - 1].get_end() if i > 0 else 0))
		var after := low.substr(m.get_end(), (costs[i + 1].get_start() if i + 1 < costs.size() else low.length()) - m.get_end())
		if before.contains("weapon"):
			continue  # True Strike's, Booming Blade's: the weapon it's cast with
		var phrase := _clean(before)
		if _re("^(one|a|an|the|\\d+)?$").search(phrase) != null or _re("\\b(and|,) (one|a|an)$").search(phrase) != null:
			# The cost comes first: "10 gp worth of charcoal", "one 150 gp black onyx stone for each corpse".
			phrase = _clean(_re("^\\s*(worth )?(of )?").sub(after, "")
				.get_slice(" that ", 0).get_slice(" which ", 0).get_slice(" for each", 0).trim_suffix(","))
		var each := _re("^\\s*each\\b").search(after) != null
		var n := 1
		if each:
			for w in [["pair", 2], ["two", 2], ["three", 3], ["four", 4], ["five", 5]]:
				if phrase.contains(str(w[0])):
					n = int(w[1])
		out.append(_need(phrase, _such(after), _n(m.get_string(1)) * float(GP[m.get_string(2)]), n, all_used or after.contains("consume")))
	var per := _per(low)
	if not per.is_empty():
		for x in out:
			x["per"] = per
			x["words"] += (" for each %s" if per.by == "each" else " per %s of the target") % per.one
	_read[txt] = out
	return out

# "one 150 gp black onyx stone for each corpse", "for each creature you affect", "500 gp per Hit Die of the
# target": what it's counted by. by "each": so many things; "gp": one thing worth so many times as much.
static func _per(low: String) -> Dictionary:
	if low.contains("per hit die"):
		return {"one": "Hit Die", "many": "Hit Dice", "by": "gp"}
	var m := _re("for each (corpse|creature|of the spell's targets)").search(low)
	if m == null:
		return {}
	return {"one": "corpse", "many": "corpses", "by": "each"} if m.get_string(1) == "corpse" else {"one": "creature", "many": "creatures", "by": "each"}

# "such as a crystal ball, a silver mirror", "either a jeweled horn … or a glass eye": what it may be.
static func _such(after: String) -> String:
	var m := _re("(such as|either) ([^;)]*)").search(after)
	return m.get_string(2) if m != null else ""

# The thing's words alone: without the last one's ending and the "worth at least".
static func _clean(x: String) -> String:
	var s := x
	s = s.substr(s.rfind(";") + 1)
	var c := s.rfind("consumes")
	if c >= 0 and s.substr(c + 8).strip_edges().length() > 6:
		s = s.substr(c + 8)
	s = _re("^[\\s,;.]*(each[\\s,]+)?((all of )?which[^,]*,\\s*)?(and\\s+)?(you must provide\\s+)?").sub(s, "")
	s = _re("^for each [^,]*,\\s*(you must provide\\s+)?").sub(s, "")
	s = _re("[\\s,;]*(,\\s*)?((all )?of )?(which|that|and|this)\\b[^,]*\\bconsume.*$").sub(s, "")
	s = _re("[\\s,]*(together |each item |that is |and that is |with a total value of|that costs|with)?\\s*(worth)?( at least| of at least| more than)?\\s*$").sub(s, "")
	return s.strip_edges().trim_suffix(",").strip_edges()

static func _need(phrase: String, such: String, gp: float, n: int, used: bool) -> Dictionary:
	# What it's made of or decorated with isn't what it is ("a statuette … decorated with gems").
	var head := _re("\\b(with an? grip|with the image|with a grip|carved from|made from|constructed from|decorated|infused|engraved|appropriate|sprinkled|that has|that is)\\b").sub(phrase, "|").get_slice("|", 0)
	head = _re("gem-encrusted|jeweled|lead-based|mud-filled").sub(head, "", true) + " " + such
	if head.contains("object"):
		head = "object"
	var any := []
	var words := head
	for x in THINGS:
		var at := _re("\\b%s" % str(x[0])).search(words)
		if at != null:
			any.append(str(x[0]))
			any.append_array(x[1])
			words = _re("(\\w+ )?\\b%s\\w*" % str(x[0])).sub(words, " ", true) if str(x[0]) in ["circlet", "crystal ball"] else words
	var dust: bool = _re("\\b(dust|powder|powdered|crushed)\\b").search(head) != null and not ("mushroom powder" in any)
	for g in STONES + (DUST_OF if dust else []):
		if _re("\\b%s" % (g.trim_suffix("y") if g == "ruby" else g)).search(words) != null and not (g in ["pearl", "onyx"] and ("black " + g) in any):
			any.append(g)
	var gem: bool = GEMS.any(func(g): return _re("\\b%ss?\\b" % g).search(words) != null)
	if any.is_empty() and not gem:  # a book's own thing ("a rune-etched bone"): its last word
		var last := _re("([a-z'-]+)$").search(_re("\\b(of|for|from|on|in)\\b.*$").sub(head.strip_edges(), "").strip_edges())
		if last != null:
			any.append(last.get_string(1))
	var several: bool = n > 1 or dust or _re("\\b(diamonds|gems|jewels|pearls|rubies|tokens|cards|sticks|bones|runes|strips|herbs|oils|inks|ink|chalks|incense|charcoal|ointment|powder|tools)\\b").search(head) != null
	var said := phrase if phrase != "" else "its material"
	if gp > 0.0:
		said += " worth %s+ gp%s" % [_gp(gp), " each" if n > 1 else ""] if gp >= 1.0 else ""
	return {"words": said, "any": any, "dust": dust, "gem": gem, "gp": gp * n, "sum": several, "used": used}

static func _cap(x: String) -> String:
	return x.left(1).to_upper() + x.substr(1)

static func _gp(x: float) -> String:
	if x < 1.0:
		return U.ns(snappedf(x, 0.01))
	var s := str(int(roundf(x)))
	var i := s.length() - 3
	while i > 0:
		s = s.insert(i, ",")
		i -= 3
	return s

# ---------- what's in the gear ----------

# An item's worth in gp: in its name ("Diamond (300 gp)", "300gp diamond"), D&D Beyond's cost, its text's,
# else the free rules' price. −1: nothing says.
static func worth(it: Dictionary) -> float:
	var re := _re("(\\d[\\d,]*)\\s*\\+?\\s*(gp|sp|cp|ep|pp)\\b")
	var m := re.search(str(it.get("name", "")).to_lower())
	if m != null:
		return _n(m.get_string(1)) * float(GP[m.get_string(2)])
	if U.num(it.get("worth")) > 0:
		return U.num(it.worth)
	m = _re("worth[a-z ]* (\\d[\\d,]*)\\s*\\+?\\s*(gp|sp|cp|ep|pp)\\b").search(str(U.orv(it.get("description"), "")).to_lower())
	if m != null:
		return _n(m.get_string(1)) * float(GP[m.get_string(2)])
	var price := _price(str(it.get("name", "")).strip_edges().to_lower())
	m = re.search(price)
	return _n(m.get_string(1)) * float(GP[m.get_string(2)]) if m != null else -1.0

static var _prices := {}

static func _price(name: String) -> String:
	if _prices.is_empty():
		for g in load("res://core/srd_items.gd").GEAR:
			_prices[str(g[0]).to_lower()] = str(g[2])
	return str(_prices.get(name, ""))

static func _qty(it: Dictionary) -> int:
	return int(U.num(it.quantity)) if it.get("quantity") != null else 1

static func _is(it: Dictionary, need: Dictionary) -> bool:
	if it.get("weapon") is Dictionary or it.get("armor") is Dictionary or _qty(it) <= 0:
		return false
	var n := " " + _re("\\([^)]*\\d[^)]*\\)").sub(str(it.get("name", "")).to_lower().replace("’", "'"), " ") + " "
	# A Pearl of Power, an Elemental Gem or a Ring of Protection isn't a material (a Crystal Ball is).
	if U.truthy(it.get("magic")) and not n.contains("crystal ball"):
		return false
	var dusty: bool = _re("\\b(dust|powder|powdered|crushed)\\b").search(n) != null
	for a in need.any:
		var stone: bool = a in STONES or a in DUST_OF
		if _re("\\b%s" % ("rub(y|ies)" if a == "ruby" else str(a))).search(n) == null:
			continue
		if stone and dusty != bool(need.dust) and not (a == "black pearl"):
			continue
		return true
	return bool(need.gem) and dusty == bool(need.dust) and (STONES.any(func(g): return _re("\\b%s" % g).search(n) != null) or GEMS.any(func(g): return _re("\\b%ss?\\b" % g).search(n) != null))

# What in the gear could meet a need: [[its worth, the item], cheapest first], and those with no worth written.
static func _gear(ch: Dictionary, need: Dictionary) -> Array:
	var known := []
	var none := []
	for it in U.ag(ch, "items"):
		if not (it is Dictionary) or not _is(it, need):
			continue
		var w := worth(it)
		if w < 0.0 and need.gp > 0.0:
			none.append(it)
		else:
			known.append([maxf(0.0, w), it])
	known.sort_custom(func(a, b): return a[0] < b[0])
	return [known, none]

# One for each of `many`, each worth enough by itself.
static func _find_each(ch: Dictionary, need: Dictionary, many: int) -> Dictionary:
	var g := _gear(ch, need)
	var out := {"ok": false, "have": "", "picks": [], "over": 0.0, "low": "", "unsaid": false}
	var left := many
	var names := []
	for k in g[0] + g[1].map(func(x): return [-1.0, x]):
		if k[0] >= 0.0 and k[0] < need.gp:
			out.low = str(k[1].get("name", ""))
			continue
		var n := mini(left, _qty(k[1]))
		if n <= 0:
			continue
		left -= n
		out.picks.append([str(k[1].get("id", "")), n])
		names.append(("%d × " % n if n > 1 else "") + str(k[1].get("name", "")))
		out.unsaid = out.unsaid or k[0] < 0.0
	out.ok = left <= 0
	out.have = ", ".join(names)
	if names.size():
		out.low = ""
	return out

# What in the gear meets a need: {ok, have (its words), picks: [[id, how many]], over (gp left over), low (one
# that isn't worth enough)}. The cheapest that does; one whose worth nobody wrote down counts, last. many: for
# how many corpses, creatures or Hit Dice (a need with "per").
static func _find(ch: Dictionary, need: Dictionary, many := 1) -> Dictionary:
	if need.has("coin"):
		var got := int(U.num(U.dg(ch, "currency").get(need.coin[1])))
		return {"ok": got >= int(need.coin[0]), "have": "%d %s" % [got, need.coin[1]], "picks": [], "over": 0.0, "low": ""}
	if need.has("per"):
		if need.per.by == "each":
			return _find_each(ch, need, many)
		need = need.duplicate()
		need.gp *= many
	var g := _gear(ch, need)
	var known: Array = g[0]
	var unsaid: Array = g[1]
	for k in known:
		if k[0] >= need.gp:
			return {"ok": true, "have": str(k[1].get("name", "")), "picks": [[str(k[1].get("id", "")), 1]], "over": k[0] - need.gp, "low": ""}
	if need.sum:
		var sum := 0.0
		var picks := []
		var names := []
		for i in range(known.size() - 1, -1, -1):  # the dearest first: the fewest things
			var q := _qty(known[i][1])
			if known[i][0] <= 0.0:
				continue
			var n := mini(q, ceili((need.gp - sum) / known[i][0]))
			sum += n * known[i][0]
			picks.append([str(known[i][1].get("id", "")), n])
			names.append(("%d × " % n if n > 1 else "") + str(known[i][1].get("name", "")))
			if sum >= need.gp:
				return {"ok": true, "have": ", ".join(names), "picks": picks, "over": sum - need.gp, "low": ""}
	if unsaid.size():
		return {"ok": true, "have": str(unsaid[0].get("name", "")), "picks": [[str(unsaid[0].get("id", "")), 1]], "over": 0.0, "low": "", "unsaid": true}
	return {"ok": false, "have": "", "picks": [], "over": 0.0, "low": str(known[-1][1].get("name", "")) if known.size() else ""}

# ---------- a pouch or a focus ----------

const FOCUS := {"Bard": "instrument", "Cleric": "holy", "Paladin": "holy", "Druid": "druidic", "Ranger": "druidic", "Sorcerer": "arcane", "Warlock": "arcane", "Wizard": "arcane"}
const FOCUS_NAME := {"instrument": "a musical instrument", "holy": "a holy symbol", "druidic": "a druidic focus", "arcane": "an arcane focus"}
const INSTRUMENTS := ["bagpipes", "drum", "dulcimer", "flute", "lute", "lyre", "horn", "pan flute", "shawm", "viol", "violin", "harp", "fiddle", "mandolin", "zither", "whistle"]

# Which focuses do for this spell: its class's ("your cleric spells"); one from elsewhere (a feat, a species),
# any its owner could use. 2014's ranger has none: the pouch. A class the free rules haven't got (Artificer),
# or a third-caster's: any.
static func _kinds(ch: Dictionary, sp: Dictionary) -> Array:
	var y24 := Edition.is_2024(ch)
	var src := str(U.orv(sp.get("source"), ""))
	var out := []
	for c in ([src] if FOCUS.has(src) else U.ag(ch, "classes").map(func(c): return str(c.get("name", "")) if c is Dictionary else "")):
		if c == "Ranger" and not y24:
			continue
		if FOCUS.has(c) and not (FOCUS[c] in out):
			out.append(FOCUS[c])
		elif not FOCUS.has(c) and not (c in ["Barbarian", "Monk"]) and not FOCUS.has(src):
			for k in ["arcane"] if c in ["Fighter", "Rogue"] else ["arcane", "tools"]:
				if not (k in out):
					out.append(k)
	return out

static func _is_focus(it: Dictionary, kinds: Array, y24: bool) -> bool:
	var n := str(it.get("name", "")).to_lower()
	var txt := str(U.orv(it.get("description"), "")).to_lower()
	if n.contains("component pouch") or (kinds.size() and txt.contains("spellcasting focus")):
		return true
	var staff: bool = _re("\\bstaff\\b").search(n) != null or (y24 and n.contains("quarterstaff"))
	for k in kinds:
		match k:
			"arcane":
				if n.contains("arcane focus") or txt.contains("arcane focus") or staff or (_re("\\b(crystal|orb|rod|wand)\\b").search(n) != null and _re("fishing|ball|forked|silver").search(n) == null):
					return true
			"druidic":
				if n.contains("druidic focus") or txt.contains("druidic focus") or n.contains("mistletoe") or n.contains("totem") or n.contains("yew wand") or staff:
					return true
			"holy":
				if n.contains("holy symbol") or txt.contains("holy symbol") or n.strip_edges() in ["amulet", "emblem", "reliquary"]:
					return true
			"instrument":
				if str(U.orv(it.get("type"), "")).to_lower().contains("instrument") or n.contains("instrument") or INSTRUMENTS.any(func(x): return _re("\\b%s\\b" % x).search(n) != null):
					return true
			"tools":
				if n.contains("tools") or n.contains("supplies") or n.contains("utensils"):
					return true
	return false

# What stands in for a plain material: the item's name, what a feature lets you use, the thing itself, or "".
static func focus(ch: Dictionary, sp: Dictionary, inside: String) -> String:
	var y24 := Edition.is_2024(ch)
	if y24 and str(sp.get("source", "")) == "Wizard":
		return "your spellbook"  # 2024: "an Arcane Focus or your spellbook"
	var kinds := _kinds(ch, sp)
	var low := inside.to_lower()
	for it in U.ag(ch, "items"):
		if not (it is Dictionary) or _qty(it) <= 0:
			continue
		var n := _re("\\s*\\([^)]*\\)").sub(str(it.get("name", "")), "").strip_edges().to_lower()
		if _is_focus(it, kinds, y24) or (n.length() >= 4 and low != "" and _re("\\b%s\\b" % _re("[^a-z0-9 ]").sub(n, ".", true)).search(low) != null):
			return str(it.get("name", ""))
	for f in U.ag(ch, "features"):  # Pact of the Blade (2024: "you can use it as a Spellcasting Focus"), the Tome
		if f is Dictionary:
			var d := str(U.orv(f.get("description"), "")).to_lower()
			if d.contains("as a spellcasting focus") and _re("arcane focus|holy symbol|druidic focus|musical instrument").search(d) == null:
				return str(f.get("name", ""))
	return ""

# ---------- a spell on a sheet ----------

# No materials asked at all: from an item ("requires no components"), or by a feature that says so (2014's
# Armor of Shadows: "without expending a spell slot or material components"; 2024's Dragon Companion). A
# class's own copy of the same spell still needs its own.
static func waived(ch: Dictionary, sp: Dictionary) -> bool:
	if sp.get("item") is Dictionary or load("res://core/play.gd")._ddb_item(ch, sp):
		return true
	var name := str(sp.get("name", "")).to_lower()
	if FOCUS.has(str(sp.get("source", ""))) and U.ag(ch, "spells").filter(func(x): return x is Dictionary and str(x.get("name", "")).to_lower() == name).size() > 1:
		return false
	for f in U.ag(ch, "features"):
		if not (f is Dictionary):
			continue
		var d := str(U.orv(f.get("description"), "")).to_lower()
		var at := d.find("material component")
		if at < 0:
			continue
		for line in d.split("."):
			if line.contains("material component") and line.contains("without") and _re("\\b%s\\b" % _re("[^a-z0-9 ]").sub(name, ".", true)).search(line) != null:
				return true
	return false

static func key(sp: Dictionary) -> String:
	return "%s|%s" % [str(sp.get("name", "")), str(U.orv(sp.get("source"), ""))]

# The sorcery points of one who knows 2024's Subtle Spell and has any left (core/bonus.gd sorcery), else {}.
static func subtle_points(ch: Dictionary) -> Dictionary:
	if not Edition.is_2024(ch) or not U.ag(ch, "features").any(func(f): return f is Dictionary and str(f.get("name", "")).contains("Subtle Spell")):
		return {}
	var tr: Dictionary = load("res://core/bonus.gd").sorcery(ch)
	return tr if not tr.is_empty() and int(tr.get("max", 0)) > int(tr.get("used", 0)) else {}

static func check(ch: Dictionary, sp: Dictionary, many := 1) -> Dictionary:
	if rule == "off":
		return {}
	var comps := text_of(ch, sp)
	if not comps.get_slice("(", 0).contains("M") or waived(ch, sp):
		return {}
	var needs := []
	var ok := true
	for n in needs_of(comps):
		var f := _find(ch, n, many) if not _symbol(n) else _symbol_in(ch, sp)
		f["words"] = str(n.words)
		f["gp"] = float(n.gp)
		if n.has("per"):
			f["per"] = n.per
		f["used"] = bool(n.used)
		f["coin"] = n.get("coin", [])
		needs.append(f)
		ok = ok and f.ok
	var plain := {}
	if needs.is_empty() and rule == "all" and not comps.to_lower().contains("weapon") and not (str(sp.get("source", "")) == "Druid" and not Edition.is_2024(ch) and load("res://core/effects.gd").has_feature(ch, "Archdruid")):
		var inside := _inside(comps)
		var have := focus(ch, sp, inside)
		var does := ["a Component Pouch"] + _kinds(ch, sp).filter(func(k): return FOCUS_NAME.has(k)).map(func(k): return FOCUS_NAME[k])
		var could: bool = have == "" and not subtle_points(ch).is_empty()
		var by: bool = could and subtle == key(sp)
		plain = {"words": inside, "ok": have != "" or by, "have": have if not by else "Subtle Spell", "does": " or ".join(does), "subtle": by, "could": could}
		ok = ok and plain.ok
	if needs.is_empty() and plain.is_empty():
		return {}
	return {"ok": ok, "needs": needs, "plain": plain}

# 2024's Bless: "a Holy Symbol worth 5+ GP". Every one is.
static func _symbol(n: Dictionary) -> bool:
	return "holy symbol" in n.any

static func _symbol_in(ch: Dictionary, _sp: Dictionary) -> Dictionary:
	for it in U.ag(ch, "items"):
		if it is Dictionary and not str(it.get("name", "")).to_lower().contains("component pouch") and _is_focus(it, ["holy"], true):
			return {"ok": true, "have": str(it.get("name", "")), "picks": [], "over": 0.0, "low": ""}
	return {"ok": false, "have": "", "picks": [], "over": 0.0, "low": ""}

# Why it can't be cast, or "".
static func why_not(ch: Dictionary, sp: Dictionary) -> String:
	var c := check(ch, sp)
	if c.is_empty() or c.ok:
		return ""
	var nm := str(sp.get("name", "This spell"))
	for n in c.needs:
		if not n.ok:
			return "%s needs %s. %s" % [nm, n.words, "Your %s isn't worth enough." % n.low if str(n.low) != "" else "There's none in your Gear."]
	return "%s needs %s. There's none in your Gear." % [nm, c.plain.does]

# How to add what's missing, once they have it: the free rules' list has every costly one by name.
static func tip(ch: Dictionary, sp: Dictionary) -> String:
	var needs := needs_of(text_of(ch, sp))
	var c := check(ch, sp)
	for i in (c.get("needs", []) as Array).size():
		if not c.needs[i].ok:
			var nm := called(needs[i])
			return "When you get it, add it in Gear as %s." % nm if nm != "" else ""
	return ""

# What the free rules' gear list calls the cheapest thing that does ("Gem-Encrusted Bowl (1,000 gp)"), or
# how many of the dearest ("5 × Diamond (5,000 gp)"), or "".
static func called(need: Dictionary) -> String:
	if need.has("coin"):
		return ""
	var best := ""
	var least := INF
	var top := ""
	var most := 0.0
	for g in load("res://core/srd_items.gd").GEAR:
		var it := {"name": str(g[0])}
		if not _is(it, need):
			continue
		var w := worth(it)
		if w >= need.gp and w < least:
			least = w
			best = it.name
		if w > most:
			most = w
			top = it.name
	if best == "" and need.sum and most > 0.0:
		return "%d × %s" % [ceili(need.gp / most), top]
	return best

# What a spell's material is counted by, for the question before the cast: {one, many, by, most: how many the
# gear does for}, {} for the others (and when there's none at all: why_not says so).
static func asks(ch: Dictionary, sp: Dictionary) -> Dictionary:
	var c := check(ch, sp)
	if c.is_empty() or not c.ok:
		return {}
	for n in c.needs:
		if n.has("per"):
			var k := 1
			while k < 40 and check(ch, sp, k + 1).ok:
				k += 1
			return (n.per as Dictionary).merged({"most": k})
	return {}

# The most the spell itself allows. SRD: Create Undead's three corpses with a 6th-level slot, one more for each
# level above; Astral Projection's "you and up to eight willing creatures".
static func allows(sp: Dictionary, lv: int) -> int:
	return 3 + maxi(0, lv - 6) if str(sp.get("name", "")) == "Create Undead" else 9

# The thing in the gear this cast would count on with no worth written down: {id, name, gp, words}, or {}.
static func unsaid(ch: Dictionary, sp: Dictionary, many := 1) -> Dictionary:
	var c := check(ch, sp, many)
	for n in c.get("needs", []):
		if n.ok and n.get("unsaid", false) and n.gp > 0.0:
			for p in n.picks:
				var it = load("res://core/play.gd").item(ch, str(p[0]))
				if it is Dictionary and worth(it) < 0.0:
					return {"id": str(p[0]), "name": str(it.get("name", "")), "gp": n.gp * (many if n.has("per") and n.per.by == "gp" else 1), "words": str(n.words)}
	return {}

static func priced(name: String, gp: float) -> String:
	return "%s (%s gp)" % [name.strip_edges(), _gp(gp)]

# For the spell's card: what it needs, and what you have for it.
static func lines(ch: Dictionary, sp: Dictionary) -> Array:
	var c := check(ch, sp)
	var out := []
	if c.is_empty():
		return out
	for n in c.needs:
		out.append(["Needs: %s%s" % [n.words, ", used up" if n.used else ""], "need"])
		if n.ok:
			var many := ""
			if n.has("per"):
				var a := asks(ch, sp)
				if not a.is_empty():
					n.have = str(check(ch, sp, a.most).needs[c.needs.find(n)].have)
					many = ", enough for %d %s" % [a.most, a.one if a.most == 1 else a.many]
			out.append(["In your Gear: %s%s%s" % [n.have, many, " (its worth isn't written down)" if n.get("unsaid", false) else ""], "ok"])
		else:
			out.append(["Your %s isn't worth enough" % n.low if str(n.low) != "" else "None in your Gear", "no"])
	if not (c.plain as Dictionary).is_empty():
		if str(c.plain.words) != "":
			out.append(["Needs: %s" % c.plain.words, "need"])
		out.append(["%s stands in for it" % _cap(str(c.plain.have)) if c.plain.ok else "None in your Gear: %s does" % c.plain.does, "ok" if c.plain.ok else "no"])
		if c.plain.could and not c.plain.ok:
			out.append(["Or Subtle Spell, for 1 sorcery point", "need"])
	return out

# ---------- used up by a cast ----------

# Takes what this cast uses up. [{coin: [n, kind]} | {item: the item as it was, n, back: the id of what's left
# of it} | {points: the counter's key, n} for Subtle Spell's] for give_back, [] when nothing is.
static func take(ch: Dictionary, sp: Dictionary, many := 1) -> Array:
	var c := check(ch, sp, many)
	var out := []
	if c.is_empty() or not c.ok:
		return out
	var Play = load("res://core/play.gd")
	if c.plain.get("subtle", false):
		var tr := subtle_points(ch)
		Play.set_used(ch, str(tr.key), int(tr.used) + 1)
		out.append({"points": str(tr.key), "n": 1})
	for n in c.needs:
		if not n.used:
			continue
		if (n.coin as Array).size():
			Play.set_coin(ch, str(n.coin[1]), int(U.num(U.dg(ch, "currency").get(n.coin[1]))) - int(n.coin[0]))
			out.append({"coin": n.coin})
			continue
		for i in n.picks.size():
			var it = Play.item(ch, str(n.picks[i][0]))
			if not (it is Dictionary):
				continue
			var rec := {"item": it.duplicate(true), "n": int(n.picks[i][1])}
			var left := _qty(it) - int(rec.n)
			if left > 0:
				it["quantity"] = left
			else:
				Play.remove_item(ch, str(it.get("id", "")))
			# Dust, incense, ink: only as much as it takes. 25 gp of a 100 gp vial leaves 75.
			if n.over >= 1.0 and i == n.picks.size() - 1 and LOOSE.any(func(x): return str(it.get("name", "")).to_lower().contains(x)):
				var nm: String = _rest(str(it.get("name", "")), n.over)
				if nm != "":
					rec["back"] = Play.add_item(ch, {"name": nm, "weight": U.num(it.get("weight")), "type": it.get("type"), "description": it.get("description"), "containerId": it.get("containerId")})
			out.append(rec)
	return out

static func _rest(name: String, gp: float) -> String:
	var re := _re("(?i)\\d[\\d,]*\\s*\\+?\\s*(gp|sp|cp|ep|pp)\\b")
	return re.sub(name, _gp(gp) + " gp") if re.search(name) != null else ""

# "Diamond (300 gp)", "2 × Diamond (100 gp)", "part of your Diamond Dust (100 gp)".
static func words(took: Array) -> String:
	var out := []
	for r in took:
		if r.has("coin"):
			out.append("%d %s" % [int(r.coin[0]), r.coin[1]])
		elif r.has("points"):
			out.append("1 sorcery point (Subtle Spell)")
		elif r.has("back"):
			out.append("part of your %s" % r.item.get("name", ""))
		else:
			out.append(("%d × " % int(r.n) if int(r.n) > 1 else "") + str(r.item.get("name", "")))
	return ", ".join(out)

# "your Diamond (300 gp)", for a sentence.
static func yours(took: Array) -> String:
	var w := words(took)
	return w if took.any(func(r): return r.has("points")) else "your " + w.trim_prefix("part of your ")

# The cast was taken back: they're in the gear again, as they were.
static func give_back(ch: Dictionary, took: Array) -> void:
	var Play = load("res://core/play.gd")
	for r in took:
		if r.has("coin"):
			Play.receive(ch, int(r.coin[0]), str(r.coin[1]))
			continue
		if r.has("points"):
			var tg = Play._target(ch, str(r.points))
			if tg is Dictionary:
				Play.set_used(ch, str(r.points), maxi(0, int(U.num(tg.get("used"))) - int(r.n)))
			continue
		if r.has("back"):
			Play.remove_item(ch, str(r.back))
		var id := str(r.item.get("id", ""))
		var it = Play.item(ch, id)
		if it is Dictionary:
			it["quantity"] = int(U.num(it.get("quantity"))) + int(r.n)
			continue
		if not (ch.get("items") is Array):
			ch["items"] = []
		var was: Dictionary = r.item.duplicate(true)
		was["quantity"] = int(r.n)
		ch["items"].append(was)
		var st = ch.get("state")
		if st is Dictionary and st.get("gearRemoved") is Array:
			st.gearRemoved.erase(id)

# The names of the prepared spells this sheet can't cast here for want of a material (told once, when the
# table's rule comes: core/table_net.gd _sync_materials).
static func missing(ch: Dictionary) -> Array:
	var out := []
	for sp in U.ag(ch, "spells"):
		if sp is Dictionary and (sp.get("prepared", false) or int(U.num(sp.get("level"))) == 0) and why_not(ch, sp) != "" and not (str(sp.get("name", "")) in out):
			out.append(str(sp.get("name", "")))
	return out
