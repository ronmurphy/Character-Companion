# Our own character creator, without a screen: choices in, a whole character out (the user, 2026-12-21:
# "we definetly need the char creator in … several don't want to pay for dnd beyond"). The screen is
# ui/make_quick.gd (the user's pick, A with C's help: mockups/shots/app/creator-quick-options.jpg).
#
# choices: {year, class, species, name, level, …}: whatever isn't there is picked for the player
# (`fill`: "i want to pick my race and class, i don't care about anything else"), so a change of one
# line is a change of one choice and `make` again. The character is the app's own format, as an import
# makes it (core/import_pdf.gd `convert`), and keeps its choices in `made`.
#
# The rules are the free ones: data/srd_origins.json (tools/srd_origins.py) for species, backgrounds and
# each class's start, data/srd_classes.json for the levels. 2014's free rules don't say how to make
# ability scores, so both years use 2024's (SRD 5.2: the standard array, and where each class puts it).
#
# The engine reads bonuses from `modifiers` only, so everything a species, class or feat gives as a
# number is written there (`_feature_mods`), and what's counted goes to `resources` (`_uses`). A later
# level-up does the same through `grow` (core/level_up.gd apply).
extends RefCounted

const U := preload("res://core/util.gd")
const Rules := preload("res://core/engine.gd")
const LevelUp := preload("res://core/level_up.gd")
const Rewards := preload("res://core/rewards.gd")
const Items := preload("res://core/srd_items.gd")
const SpellList := preload("res://core/spell_list.gd")
const SrdSpells := preload("res://core/srd_spells.gd")
const Play := preload("res://core/play.gd")
const FillIn := preload("res://core/fill_in.gd")
const Multi := preload("res://core/multiclass.gd")
const Book := preload("res://core/my_book.gd")
const Invoke := preload("res://core/invocations.gd")
const ClassPlay := preload("res://core/class_play.gd")

const ABILS := ["str", "dex", "con", "int", "wis", "cha"]
const FILE := "res://data/srd_origins.json"
# Skills most useful at a table, for a pick no class or species speaks for.
const GOOD_SKILLS := ["perception", "stealth", "insight", "persuasion", "athletics", "investigation", "survival", "acrobatics", "arcana", "medicine",
	"deception", "nature", "history", "religion", "intimidation", "animal-handling", "sleight-of-hand", "performance"]
const LANGUAGES := {"2014": ["elvish", "dwarvish", "goblin", "giant", "halfling", "gnomish", "orc"],
	"2024": ["elvish", "dwarvish", "goblin", "giant", "halfling", "gnomish", "orc", "draconic", "common-sign-language"]}
# The language tables' others: SRD 5.1's exotic ones, SRD 5.2's rare ones (a class's languages: `asks` "tongues").
const RARE := {"2014": ["abyssal", "celestial", "draconic", "deep-speech", "infernal", "primordial", "sylvan", "undercommon"],
	"2024": ["abyssal", "celestial", "deep-speech", "druidic", "infernal", "primordial", "sylvan", "thieves-cant", "undercommon"]}
# The nine, each in the free rules' sense of it (SRD 5.1 page 58; 5.2 names the same nine, step 4), and none.
const ALIGNMENTS := {"Lawful Good": "Does the right thing, as others expect of you.", "Neutral Good": "Helps others as best you can.", "Chaotic Good": "Follows your conscience, whatever others expect.",
	"Lawful Neutral": "Keeps to the law, a tradition or your own code.", "Neutral": "Takes no side: what seems best at the time.", "Chaotic Neutral": "Follows your whims: your freedom comes first.",
	"Lawful Evil": "Takes what you want, within a code or an order.", "Neutral Evil": "Does whatever you can get away with.", "Chaotic Evil": "Violent, out of greed, hatred or bloodlust.",
	"Unaligned": "No alignment at all, as a beast."}
const COST := {8: 0, 9: 1, 10: 2, 11: 3, 12: 4, 13: 5, 14: 7, 15: 9}  # SRD 5.2, "Point Cost": 27 to spend
# The tools the rules name, by kind (SRD 5.1 "Tools", SRD 5.2 "Tools": 5.1 has two of the four gaming sets).
const ARTISAN := ["alchemists-supplies", "brewers-supplies", "calligraphers-supplies", "carpenters-tools", "cartographers-tools", "cobblers-tools", "cooks-utensils",
	"glassblowers-tools", "jewelers-tools", "leatherworkers-tools", "masons-tools", "painters-supplies", "potters-tools", "smiths-tools", "tinkers-tools", "weavers-tools", "woodcarvers-tools"]
const GAMES := ["dice-set", "dragonchess-set", "playing-card-set", "three-dragon-ante-set"]
const OTHER_TOOLS := ["disguise-kit", "forgery-kit", "herbalism-kit", "navigators-tools", "poisoners-kit", "thieves-tools"]
# "One kind of …": a background's tool that's the player's to pick, and what from.
const KINDS := {"artisans-tools": ARTISAN, "musical-instrument": Multi.INSTRUMENTS, "gaming-set": GAMES}
# 2024: gold pieces in place of a class's gear (SRD 5.2, each class's "Starting Equipment", its last choice) or a
# background's (p. 83: "a choice between a package of equipment and 50 GP"). SRD 5.1 has no such choice.
const COINS := {"Barbarian": 75, "Bard": 90, "Cleric": 110, "Druid": 50, "Fighter": 155, "Monk": 50, "Paladin": 150, "Ranger": 150,
	"Rogue": 100, "Sorcerer": 50, "Warlock": 100, "Wizard": 55, "background": 50}
const OWN_TONGUE := {"Dwarf": "dwarvish", "Elf": "elvish", "Gnome": "gnomish", "Goliath": "giant", "Halfling": "halfling", "Orc": "orc", "Dragonborn": "draconic"}

static var _data := {}

static func data(year: String) -> Dictionary:
	if _data.is_empty():
		var d = JSON.parse_string(FileAccess.get_file_as_string(FILE))
		_data = d if d is Dictionary else {"2014": {}, "2024": {}}
	return _data.get("2024" if year == "2024" else "2014", {})

static func classes(year: String) -> Dictionary:
	return data(year).get("classes", {})

# The free rules', then the player's own from their books (core/my_book.gd).
static func species(year: String) -> Array:
	return data(year).get("species", []) + Book.of("species", year)

static func backgrounds(year: String) -> Array:
	return data(year).get("backgrounds", []) + Book.of("backgrounds", year)

static func _named(list: Array, name: String) -> Dictionary:
	for x in list:
		if str(x.name).to_lower() == name.strip_edges().to_lower():
			return x
	return {}

static func species_of(c: Dictionary) -> Dictionary:
	if c.get("own_species") is Dictionary:  # one from a book, which the character carries (fill, below)
		return c.own_species
	return _named(species(str(c.year)), str(c.get("species", "")))

static func background_of(c: Dictionary) -> Dictionary:
	if c.get("own_background") is Dictionary:
		return c.own_background
	return _named(backgrounds(str(c.year)), str(c.get("background", "")))

static func lineage_of(c: Dictionary) -> Dictionary:
	return _named(U.dg(species_of(c), "pick").get("lineage", []), str(c.get("lineage", "")))

static func kit_of(c: Dictionary) -> Dictionary:
	var kits: Array = classes(str(c.year)).get(str(c["class"]), {}).get("kits", [])
	return kits[clampi(int(c.get("kit", 0)), 0, kits.size() - 1)] if kits.size() else {}

# 2014's "(c) chain mail (if proficient)": a Life cleric's, the subclass one gets with none picked.
static func kit_ok(c: Dictionary, kit: Dictionary) -> bool:
	return not kit.has("sub") or str(c.get("sub", "")) in ["", str(kit.sub)] or LevelUp.srd_sub(LevelUp.data(str(c.year)).classes[c["class"]], str(c.sub)) == str(kit.sub)

# ---------- the choices ----------

# Every choice made: the player's kept where the rules allow it, the rest picked for them.
static func fill(choices: Dictionary) -> Dictionary:
	var c := choices.duplicate(true)
	c["year"] = "2024" if str(c.get("year", "")) == "2024" else "2014"
	var y: String = c.year
	if not classes(y).has(str(c.get("class", ""))):
		c["class"] = "Fighter"
	var cl: Dictionary = classes(y)[c["class"]]
	if species_of(c).is_empty():
		c["species"] = cl.species[0]
	var sp := species_of(c)
	c["species"] = sp.name
	if background_of(c).is_empty():
		c["background"] = cl.past
	var bg := background_of(c)
	c["background"] = bg.name
	for k in [["own_species", sp], ["own_background", bg]]:
		if k[1].get("book", false):
			c[k[0]] = k[1].duplicate(true)
			c[k[0]].erase("said")
	if str(c.get("name", "")).strip_edges() == "":
		c["name"] = cl.names[0]
	c["level"] = clampi(int(U.num(c.get("level", 1))), 1, 20)
	var pick := U.dg(sp, "pick")
	if pick.has("lineage"):
		if lineage_of(c).is_empty():
			c["lineage"] = pick.lineage[0].name
	else:
		c.erase("lineage")
	if pick.has("dragon"):
		if not pick.dragon.has(str(c.get("dragon", ""))):
			c["dragon"] = "Red"
	else:
		c.erase("dragon")
	var sizes: Array = sp.size if sp.size is Array else [sp.size]
	if not str(c.get("size", "")) in sizes:
		c["size"] = sizes[0]
	# The scores before anything is added.
	var base := U.dg(c, "scores")
	if not ABILS.all(func(a): return int(U.num(base.get(a))) >= 3 and int(U.num(base.get(a))) <= 18):
		base = cl.scores.duplicate()
	c["scores"] = {}
	for a in ABILS:
		c.scores[a] = int(U.num(base[a]))
	c["up"] = _ups(c, cl)
	# Skills: the background's and the species' own first, then the class's, then any that are free.
	var fixed := fixed_skills(c)
	var want: Array = U.ag(c, "skills").filter(func(s): return not s in fixed)
	c["skills"] = _pick_skills(cl.skills.from, int(cl.skills.n), want, cl.skills.best, fixed)
	var had: Array = fixed + c.skills
	c["free_skills"] = _free_skills(c, U.ag(choices, "free_skills"), had)
	_tools(c, choices)
	# Skilled: "any combination of three skills or tools of your choice" (SRD 5.2). The app's own picks are skills.
	if skilled(c) > 0:
		c.free_skills += _pick_skills(GOOD_SKILLS + tools(), 3 * skilled(c), U.ag(choices, "free_skills"), cl.skills.best, had + c.free_skills + tools_of(c))
	c["languages"] = _languages(c, sp, bg)
	c["kit"] = clampi(int(U.num(c.get("kit", 0))), 0, cl.kits.size() - 1)
	if not kit_ok(c, cl.kits[c.kit]):
		c["kit"] = 0
	var coins := U.ag(c, "coins").filter(func(k): return y == "2024" and k in ["class", "background"])  # whose gear is coins instead (COINS)
	c.erase("coins")
	if coins.size():
		c["coins"] = coins
	if not str(c.get("style", "")) in styles_for(y, c["class"]):
		c["style"] = str(kit_of(c).get("style", "Defense"))
	return c

# The skills the background and the species give by themselves.
static func fixed_skills(c: Dictionary) -> Array:
	var out: Array = background_of(c).get("skills", []).duplicate()
	for x in _species_trains(c):
		if Rules.SKILLS.any(func(s): return s[0] == x) and not x in out:
			out.append(x)
	return out

# The skills this species leaves to the player (a half-elf's two), then one for each that came twice.
static func _free_skills(c: Dictionary, want: Array, had: Array) -> Array:
	var pick := U.dg(species_of(c), "pick")
	var best: Array = classes(c.year)[c["class"]].skills.best
	var out := _pick_skills(pick.skill_from if pick.has("skill_from") else GOOD_SKILLS, int(pick.get("skill", 0)), want, best, had)
	return out + _pick_skills(GOOD_SKILLS, twice(c).size(), want.filter(func(s): return not s in out), best, had + out)

# The species' skills that the background or the class gives too: an elf's Perception and a guard's. SRD
# 5.1 (page 60): "If a character would gain the same proficiency from two different sources, he or she can
# choose a different proficiency of the same kind (skill or tool) instead." SRD 5.2 has no such rule.
static func twice(c: Dictionary) -> Array:
	if c.year == "2024":
		return []
	var had: Array = background_of(c).get("skills", []) + U.ag(c, "skills")
	return _species_trains(c).filter(func(x): return x in had and Rules.SKILLS.any(func(s): return s[0] == x))

# The same for the tools that come by themselves: [the background's that the class gives too, the species'
# that either gives] (a rogue's thieves' tools with a book's background that has them).
static func tools_twice(c: Dictionary) -> Array:
	if c.year == "2024":
		return [[], []]
	var cl := _fixed_tools(c, "class")
	var bg := _fixed_tools(c, "background")
	return [bg.filter(func(x): return x in cl), _fixed_tools(c, "species").filter(func(x): return x in cl + bg)]

static func _pick_skills(from: Array, n: int, want: Array, best: Array, had: Array) -> Array:
	var out := []
	for list in [want, best, GOOD_SKILLS, from]:
		for s in list:
			if out.size() < n and s in from and not s in had and not s in out:
				out.append(s)
	return out

# How many times these choices bring Skilled: a human's feat, a background's from a book, or both.
static func skilled(c: Dictionary) -> int:
	return [_feat(c), str(background_of(c).get("feat", "")) if c.year == "2024" else ""].count("Skilled")

static func tools() -> Array:
	return ARTISAN + Multi.INSTRUMENTS + GAMES + OTHER_TOOLS

# Some of those by kind, for a list to pick from: [["Artisan's tools", ids], …].
static func tool_parts(ids: Array) -> Array:
	return [["Artisan's tools", ARTISAN], ["Instruments", Multi.INSTRUMENTS], ["Games", GAMES], ["Other tools", OTHER_TOOLS]].map(
		func(k): return [k[0], k[1].filter(func(x): return x in ids)]).filter(func(k): return k[1].size() > 0)

# The tools the class, the species and the background leave to the player: [{key, of, n, from, best: the
# app's own}]. SRD 5.1 and 5.2: a bard's three instruments, a monk's one artisan's tools or instrument; 5.1:
# a dwarf's smith's, brewer's or mason's; 5.2: a soldier's gaming set; and a book's "one kind of".
static func tool_asks(c: Dictionary) -> Array:
	var out := []
	var bg := background_of(c)
	for x in ([bg.tool] if bg.has("tool") else []) + U.ag(bg, "tools"):
		var from := of_kind(str(x))
		if from.size():
			var n := out.size()
			out.append({"key": "background" + (str(n + 1) if n else ""), "of": str(bg.name), "n": 1, "from": from, "best": from, "kind": str(x)})
	var pick := U.dg(species_of(c), "pick")
	if pick.has("tool"):
		out.append({"key": "species", "of": str(species_of(c).name), "n": 1, "from": pick.tool, "best": pick.tool, "kind": ""})
	var cn: String = c["class"]
	if cn in ["Bard", "Monk"]:
		out.append({"key": "class", "of": cn, "n": 3 if cn == "Bard" else 1, "from": Multi.INSTRUMENTS if cn == "Bard" else ARTISAN + Multi.INSTRUMENTS, "best": classes(c.year)[cn].tools, "kind": ""})
	var again := tools_twice(c)
	for i in 2:
		if again[i].size():
			out.append({"key": ["again", "species_again"][i], "of": str([bg, species_of(c)][i].name), "n": again[i].size(), "from": tools(), "best": OTHER_TOOLS + ARTISAN, "kind": "", "twice": again[i]})
	return out

# A book's "one kind of": the tools of that kind ("artisans-tools-or-musical-instrument": of either). [] for
# a tool by its name.
static func of_kind(slug: String) -> Array:
	var out := []
	for k in slug.split("-or-"):
		if not KINDS.has(k):
			return []
		out += KINDS[k]
	return out

# What a species trains by itself: its own, and a book's by its traits (at level 1).
static func _species_trains(c: Dictionary) -> Array:
	var sp := species_of(c)
	var mods: Array = sp.get("mods", []).duplicate()
	for p in sp.get("parts", []):
		if int(p.get("level", 1)) <= 1:
			mods += U.ag(p, "mods")
	return mods.filter(func(m): return m.type == "proficiency").map(func(m): return m.subType)

# The tools that come by themselves, for each of the three.
static func _fixed_tools(c: Dictionary, of: String) -> Array:
	match of:
		"class":
			return [] if c["class"] in ["Bard", "Monk"] else classes(c.year)[c["class"]].tools
		"background":
			var bg := background_of(c)
			return (([bg.tool] if bg.has("tool") else []) + U.ag(bg, "tools")).filter(func(x): return of_kind(str(x)).is_empty())
	return _species_trains(c).filter(func(x): return x in tools())

# c.tools {key: [ids]}: the player's where the rules allow them, the rest picked. None twice ("If a character
# would gain the same proficiency from two different sources, he or she can choose a different proficiency of
# the same kind", SRD 5.1). c.carries: the one of a bard's three that's in the pack.
static func _tools(c: Dictionary, choices: Dictionary) -> void:
	var had := _fixed_tools(c, "class") + _fixed_tools(c, "background") + _fixed_tools(c, "species")
	c["tools"] = {}
	for a in tool_asks(c):
		c.tools[a.key] = _pick_skills(a.from, int(a.n), U.ag(U.dg(choices, "tools"), a.key), a.best, had)
		had += c.tools[a.key]
	c.erase("carries")
	if c["class"] == "Bard":
		var own: Array = c.tools["class"]
		c["carries"] = str(choices.get("carries", "")) if str(choices.get("carries", "")) in own else str("lute" if "lute" in own else own[-1])

# Every tool these choices bring, Skilled's aside.
static func tools_of(c: Dictionary) -> Array:
	var out := _fixed_tools(c, "background") + _fixed_tools(c, "species") + _fixed_tools(c, "class")
	for k in U.dg(c, "tools"):
		out += c.tools[k]
	return out

# A kit's things, with what the player picked in the place of the app's: a bard's lute, a 2024 monk's flute
# ("Artisan's Tools or Musical Instrument chosen for the tool proficiency above"), a soldier's dice.
static func _with_tools(c: Dictionary, things: Array, of: String) -> Array:
	var out := things.duplicate()
	var done := []  # two of one kind: two things in the pack
	for a in tool_asks(c):
		if not str(a.key).begins_with(of) or U.ag(c.tools, a.key).is_empty():
			continue
		var mine: String = str(c.carries) if of == "class" and c.has("carries") else str(c.tools[a.key][0])
		for i in out.size():
			var id := U.slug(str(out[i]).replace("'", "").replace("’", ""))
			if out[i] is String and not i in done and (id in a.from or (a.kind != "" and Array(str(a.kind).split("-or-")).any(func(k): return id.contains(k)))):
				out[i] = Rules.tool_name(mine)
				done.append(i)
				break
	return out

static func _languages(c: Dictionary, sp: Dictionary, bg: Dictionary) -> Array:
	var y: String = c.year
	var out: Array = sp.get("languages", ["common"]).duplicate()
	var n := out.size() + int(U.dg(sp, "pick").get("language", 0)) + int(bg.get("languages", 0))
	if y == "2024":  # SRD 5.2: Common and two more, whatever the species
		n = 3
	var own := str(OWN_TONGUE.get(sp.name, ""))
	for list in [U.ag(c, "languages"), [own], LANGUAGES[y]]:
		for l in list:
			if out.size() < n and str(l) != "" and not l in out:
				out.append(l)
	return out

# The feat a 2024 background or a human brings: its name, without "(Cleric)".
static func _feat(c: Dictionary) -> String:
	if c.year == "2024" and U.dg(species_of(c), "pick").has("feat"):
		return str(c.feat) if str(c.get("feat", "")) in free_feats(c) else "Skilled"
	return ""

# The feats a species that gives one lets you pick: 2024's origin feats (SRD 5.2: Magic Initiate again with
# another list, Alert and Savage Attacker once), 2014's of any kind; the player's own from their book.
static func free_feats(c: Dictionary) -> Array:
	var out := []
	var had := str(background_of(c).get("feat", ""))
	for f in LevelUp.data(str(c.year)).get("feats", []):
		if str(c.year) == "2024" and str(f.get("type", "")) != "origin":
			continue
		var n := str(f.name)
		for x in (["%s (Cleric)" % n, "%s (Druid)" % n, "%s (Wizard)" % n] if n == "Magic Initiate" else [n]):
			if x != had or x == "Skilled":
				out.append(x)
	return out

# Every way the scores may go up at level 1, [{ability: n}]: 2014 the species' (a half-elf's two picked, a
# book's own ways), 2024 the background's (+2 and +1, or +1 to all three).
static func up_ways(c: Dictionary) -> Array:
	var out := []
	if c.year == "2024":
		var ab: Array = background_of(c).abilities
		for a in ab:
			for b in ab:
				if a != b:
					out.append({a: 2, b: 1})
		out.append({ab[0]: 1, ab[1]: 1, ab[2]: 1})
		return out
	var sp := species_of(c)
	var fixed := {}
	for a in U.dg(sp, "up"):
		fixed[a] = int(sp.up[a])
	var pick := U.dg(sp, "pick")
	var ways: Array = pick.get("up_ways", [[1, 1]] if int(pick.get("up", 0)) == 2 else [])
	var free := ABILS.filter(func(a): return not fixed.has(a))
	for w in ways:
		for u in _spread(w, free):
			var x := fixed.duplicate()
			x.merge(u)
			out.append(x)
	return out if out.size() else [fixed]

# The amounts [2, 1] put on as many different abilities, each way once.
static func _spread(amounts: Array, from: Array) -> Array:
	var ways := [{}]
	for i in amounts.size():
		var next := []
		for w in ways:
			for a in from:
				# The same amount twice: in the list's order only, or it would come out twice.
				if not w.has(a) and (i == 0 or int(amounts[i]) != int(amounts[i - 1]) or from.find(w.keys()[-1]) < from.find(a)):
					var x: Dictionary = w.duplicate()
					x[a] = int(amounts[i])
					next.append(x)
		ways = next
	return ways

# The one of those the player picked, or the one that does this class the most good.
static func _ups(c: Dictionary, cl: Dictionary) -> Dictionary:
	var ways := up_ways(c)
	var mine := U.dg(c, "up")
	for w in ways:
		if w.size() == mine.size() and w.keys().all(func(a): return int(U.num(mine.get(a))) == w[a]):
			return w
	return best_up(c.scores, cl, ways)

static func best_up(scores: Dictionary, cl: Dictionary, ways: Array) -> Dictionary:
	var order := by_use(cl)
	var best := {}
	var top := -1.0
	for w in ways:
		var v := 0.0
		for i in 6:
			var sc: int = int(scores[order[i]]) + int(w.get(order[i], 0))
			v += [20.0, 8.0, 6.0, 2.0, 1.5, 1.0][i] * floori((sc - 10) / 2.0) + (0.5 if i == 0 else 0.1) * sc
		if v > top:
			top = v
			best = w
	return best

# The abilities by how much this class uses them (its own order in the standard array).
static func by_use(cl: Dictionary) -> Array:
	var out := ABILS.duplicate()
	out.sort_custom(func(a, b): return int(cl.scores[a]) > int(cl.scores[b]))
	return out

static func styles(year: String) -> Dictionary:
	if year != "2024":
		return data(year).get("styles", {})
	var out := {}
	for f in LevelUp.data("2024").get("feats", []):
		if str(f.get("type", "")) == "fighting-style":
			out["Two-Weapon Fighting" if str(f.name) == "Two Weapon Fighting" else str(f.name)] = str(f.text)
	return out

# The styles a class may take (SRD 5.1: a paladin's are Defense, Dueling, Great Weapon Fighting and
# Protection; a ranger's Archery, Defense, Dueling and Two-Weapon Fighting. SRD 5.2: any for all three).
const STYLES_2014 := {"Paladin": ["Defense", "Dueling", "Great Weapon Fighting", "Protection"], "Ranger": ["Archery", "Defense", "Dueling", "Two-Weapon Fighting"]}

# 2024's paladin has Blessed Warrior in place of a feat, its ranger Druidic Warrior: two cantrips.
static func styles_for(year: String, cn: String) -> Dictionary:
	var all := styles(year)
	if year == "2024" and data(year).get("warriors", {}).has(cn):
		all.merge(data(year).warriors[cn])
	if year == "2024" or not STYLES_2014.has(cn):
		return all
	var out := {}
	for n in all:
		if n in STYLES_2014[cn]:
			out[n] = all[n]
	return out

# The rules a character was made by: an imported one has no `made`, and takes a class here too.
static func _year(ch: Dictionary) -> String:
	return LevelUp.year(ch)

static func _sub_of(cls: Dictionary) -> String:
	return str(cls.subclass) if cls.get("subclass") != null else ""

# ---------- the character ----------

static func _mod(m: Dictionary, from: String) -> Dictionary:
	var out := {"source": from, "from": from, "type": m.type, "subType": m.subType, "value": m.get("value"), "ability": m.get("ability"), "dice": null,
		"restriction": m.get("restriction"), "requiresAttunement": false}
	if m.get("prof", false):
		out["prof"] = true
	for k in ["least", "per", "max"]:  # "minimum of +1"; so much for each level of a class; "to a maximum of 24"
		if m.has(k):
			out[k] = m[k]
	return out

static func _give(ch: Dictionary, type: String, subs: Array, from: String) -> void:
	for s in subs:
		if not ch.modifiers.any(func(m): return m.type == type and m.subType == s):
			ch.modifiers.append(_mod({"type": type, "subType": s}, from))

static func _feature(ch: Dictionary, name: String, source: String, kind: String, text: String, extra := {}) -> void:
	var f := {"name": name, "source": source, "kind": kind, "description": text}
	f.merge(extra)
	ch.features.append(f)

static func _resource(ch: Dictionary, r: Dictionary, source: String, text := "") -> void:
	var x := {"name": str(r.name), "max": int(r.get("max", 1)), "used": 0, "reset": str(r.reset), "source": source, "description": text}
	for k in ["maxFrom", "activation"]:
		if str(r.get(k, "")) != "":
			x[k] = r[k]
	ch.resources.append(x)

# choices.build: a plan (core/build_plan.gd) whose levels it goes up by, and that the character keeps.
static func make(choices: Dictionary) -> Dictionary:
	var ch := _begin(choices)
	var c: Dictionary = ch.made
	var cl: Dictionary = classes(c.year)[c["class"]]
	# The species' and the feats' spells first, then the class's: a Book of Shadows takes what they left.
	_species_grown(ch, {}, 1)
	var feat := _feat(c)
	for x in [[str(background_of(c).get("feat", "")), str(background_of(c).name)], [feat, species_name(c)]]:
		if x[0] != "":
			_origin_feat(ch, x[0], x[1], cl)
	_class_grown(ch, {}, 0)
	_first_spells(ch)
	for lv in range(2, int(c.level) + 1):
		level(ch, step_of(U.dg(ch, "build"), lv - 1))
	ch.identity.xp = Rewards.XP_AT[int(c.level) - 1]
	FillIn.regrow(ch)  # uses that follow an ability or the proficiency bonus: their number now
	return ch

# The choices inside the first class's first level (asks, below), for these choices.
static func first_asks(choices: Dictionary) -> Array:
	return asks(_begin(choices), 0, 1)

# Level 1 without what `_grown` adds: the scores, the training, the species, the features' words, the gear.
static func _begin(choices: Dictionary) -> Dictionary:
	var c := fill(choices)
	var y: String = c.year
	var cn: String = c["class"]
	var cl: Dictionary = classes(y)[cn]
	var sp := species_of(c)
	var bg := background_of(c)
	var srd: Dictionary = LevelUp.data(y).classes[cn]
	var sname := species_name(c)
	var id := str(choices.get("id", ""))
	if id == "":
		id = "made-%s-%d" % [U.slug(c.name), randi() % 1000000]
	var ch := {"format": "dndv-character", "version": 1, "id": id,
		"meta": {"source": "made", "sourceId": null, "importedAt": Time.get_datetime_string_from_system(true) + "Z", "rules": y, "rulesSet": true, "warnings": []},
		"identity": {"name": str(c.name).strip_edges(), "player": null, "species": sname, "background": bg.name, "alignment": c.alignment if ALIGNMENTS.has(str(c.get("alignment", ""))) else null, "size": c.size, "xp": 0,
			"faith": null, "age": null, "gender": null, "height": null, "weight": null, "hair": null, "eyes": null, "skin": null, "avatarUrl": null},
		"classes": [{"name": cn, "subclass": null, "level": 1, "hitDie": int(srd.die), "hitDiceUsed": 0, "starting": true, "spellcasting": null}],
		"abilities": {}, "modifiers": [], "hp": {"base": int(srd.die), "bonus": 0, "override": null},
		"speeds": {"walk": int(sp.speed), "fly": 0, "swim": 0, "climb": 0, "burrow": 0}, "items": [], "currency": {"cp": 0, "sp": 0, "ep": 0, "gp": 0, "pp": 0},
		"gearRules": {"encumbrance": "standard", "coinWeight": true}, "spells": [], "spellSlots": {"pact": null, "standard": []}, "features": [], "resources": [],
		"text": {}, "state": {"damage": 0, "tempHp": 0, "inspiration": false, "deathSaves": {"success": 0, "fail": 0}, "conditions": []}}
	for a in ABILS:
		ch.abilities[a] = {"base": int(c.scores[a]), "bonus": 0, "override": null}
	for a in c.up:
		if int(c.up[a]) > 0:
			ch.modifiers.append(_mod({"type": "bonus", "subType": Rules.FULL[a] + "-score", "value": int(c.up[a])}, str(bg.name) if y == "2024" else sname))
	# The class's start.
	_give(ch, "proficiency", cl.saves.map(func(a): return Rules.FULL[a] + "-saving-throws"), cn)
	_give(ch, "proficiency", cl.armor + cl.weapons + _fixed_tools(c, "class") + U.ag(c.tools, "class"), cn)
	_give(ch, "proficiency", bg.skills + _fixed_tools(c, "background") + U.ag(c.tools, "background") + U.ag(c.tools, "background2") + U.ag(c.tools, "background3") + U.ag(c.tools, "again"), str(bg.name))
	_species(ch, c, sp, sname)
	_give(ch, "proficiency", c.skills, cn)
	_give(ch, "proficiency", c.free_skills, sname)
	_give(ch, "language", c.languages, sname)
	for f in srd.levels[1].features:
		if not LevelUp.is_placeholder(str(f.name), cn):
			_feature(ch, str(f.name), "%s 1" % cn, "class", str(f.get("text", "")), {"level": 1})
	# 2014's clerics, sorcerers and warlocks choose at level 1: the free rules' one, or a build's (one from a
	# book the app doesn't have is its name: what it does is in the book).
	var first: Array = srd.get("subclasses", {}).keys().filter(func(k): return srd.subclasses[k].has("1"))
	if first.size():
		var own := str(c.get("sub", ""))
		var k := LevelUp.srd_sub(srd, own) if own != "" else str(first[0])
		ch.classes[0].subclass = own if own != "" else k
		if k in first:
			Book.carry(ch, Book.find("subclasses", y, k, cn))
			for f in srd.subclasses[k]["1"]:
				if f.get("part") is Dictionary:
					FillIn.put(ch, f.part)
				else:
					_feature(ch, str(f.name), "%s 1" % k, "class", str(f.get("text", "")), {"level": 1})
	# A feat at level 1 by a book's species or background, or a build's.
	var feat := str(c.get("feat", ""))
	if feat != "" and _feat(c) != feat and not str(bg.get("feat", "")).begins_with(feat) and (c.get("build") is Dictionary or U.dg(sp, "pick").has("feat")):
		feat_on(ch, feat, "Feat (level 1)", U.dg(c, "feat_up"))
	if bg.has("feature"):
		_feature(ch, str(bg.feature.name), str(bg.name), "background", str(bg.feature.text), {"fill": bg.feature.fill} if bg.feature.has("fill") else {})
	# Gear, before the spells and levels (a level needs nothing of it, but the numbers do).
	var gp := 0
	for k in [["class", kit_of(c), int(COINS.get(cn, 0))], ["background", bg, int(COINS.background)]]:
		if k[0] in U.ag(c, "coins"):
			gp += k[2]
			continue
		gp += int(k[1].get("gold", 0))
		for it in _with_tools(c, k[1].get("items", []), k[0]):
			_gear(ch, it, y)
	_hands(ch)
	ch.currency.gp = gp
	if c.get("build") is Dictionary:
		ch["build"] = c.build
	c.erase("build")  # kept beside the choices, not among them
	ch["made"] = c
	return ch

# A feat put on outside a level-up: its words, what a book's does (core/my_book.gd), and the 1 it adds to a
# score (up: the player's own pick, {dex: 1}, else the one of its own this class uses most).
# rec: a level-up's record, for one that comes with a level (− takes it back with it).
static func feat_on(ch: Dictionary, name: String, source: String, up := {}, rec := {}) -> void:
	var y := _year(ch)
	var f := feat_of(y, name)
	if not (f.get("part") is Dictionary):
		_put(ch, rec, "features", {"name": str(f.get("name", name)), "kind": "feat"}, source, str(f.get("text", "")))
	elif rec.is_empty():
		FillIn.put(ch, FillIn.placed(f.part, source))
	else:
		LevelUp._fill_into(rec, FillIn.placed(f.part, source))
	if not (f.get("asi") is Dictionary):
		return
	var from: Array = ABILS.filter(func(a): return not (f.asi.get("from") is Array) or Rules.FULL[a] in f.asi["from"])
	var a: String = up.keys()[0] if up.size() and up.keys()[0] in from else ""
	if a == "":
		var cl: Dictionary = classes(y).get(str(ch.classes[0].name), {})
		var now := {}
		for x in ABILS:
			now[x] = int(ch.abilities[x].base) + ch.modifiers.filter(func(m): return m.subType == Rules.FULL[x] + "-score").reduce(func(n, m): return n + int(U.num(m.value)), 0)
		a = best_up(now, cl, from.map(func(x): return {x: 1})).keys()[0]
	_put(ch, rec, "modifiers", {"type": "bonus", "subType": Rules.FULL[a] + "-score", "value": 1}, str(f.name))

static func feat_of(y: String, name: String) -> Dictionary:
	var n := name.strip_edges().to_lower().replace("two-weapon", "two weapon")
	for f in LevelUp.data(y).get("feats", []):
		if str(f.name).to_lower() == n or LevelUp.feat_names(str(f.name)).any(func(x): return x.to_lower() == n):
			return f
	return {}

# An origin or a fighting style feat taken at a level (2024), with what it does: Alert's initiative, Magic
# Initiate's spells, Skilled's three skills, Archery's +2, Defense's +1. All on the record, so − takes it back.
static func level_feat(ch: Dictionary, rec: Dictionary, f: Dictionary, name: String) -> void:
	if str(f.type) == "fighting-style":
		_style(ch, rec, str(f.name).replace("Two Weapon", "Two-Weapon"), str(f.text))
		return
	if str(f.name) == "Magic Initiate" and not name.contains("("):
		name = "Magic Initiate (Wizard)"
	var cl: Dictionary = classes(_year(ch)).get(LevelUp._srd_name(ch, str(ch.classes[0].name)), {"cantrips": [], "spells": []})
	_origin_feat(ch, name, "Feat (level %d)" % int(rec.total), cl, rec)
	for a in feat_asks(ch, name, rec):
		for id in _picked({}, rec, a):
			_put(ch, rec, "modifiers", {"type": "proficiency", "subType": id}, "Skilled")

# What a feat lets the player choose, as asks() has it: Skilled's three skills or tools.
static func feat_asks(ch: Dictionary, name: String, rec: Dictionary) -> Array:
	if _year(ch) != "2024" or name.strip_edges().to_lower() != "skilled":
		return []
	var had := _trained(ch, rec)
	var from := _skills_or_tools(had)
	return [{"key": "feat_skills", "title": "Skilled: skills or tools", "n": mini(3, from.size()), "from": from,
		"pick": _pick_skills(from.map(func(e): return e.id), 3, [], GOOD_SKILLS, had), "cn": ""}].filter(func(a): return int(a.n) > 0)

static func _trained(ch: Dictionary, rec: Dictionary) -> Array:
	return (U.ag(ch, "modifiers") + U.ag(rec, "mods")).filter(func(m): return m.type == "proficiency").map(func(m): return m.subType)

# What's left for Skilled, the skills first; a tool says so, for the windows to keep them apart.
static func _skills_or_tools(had: Array) -> Array:
	return Rules.SKILLS.filter(func(s): return not s[0] in had).map(func(s): return {"id": s[0], "name": s[2], "text": ""}) \
		+ tools().filter(func(x): return not x in had).map(func(x): return {"id": x, "name": Rules.tool_name(x), "text": "", "tool": true})

# What the sheet calls the species: "Wood Elf", "Chthonic Tiefling", "Hill Dwarf".
static func species_name(c: Dictionary) -> String:
	var sp := species_of(c)
	if sp.name == "Tiefling" and c.has("lineage"):
		return "%s Tiefling" % c.lineage
	return str(c.lineage) if c.has("lineage") and sp.name in ["Elf", "Gnome"] else str(sp.get("full", sp.name))

static func _species(ch: Dictionary, c: Dictionary, sp: Dictionary, sname: String) -> void:
	var pick := U.dg(sp, "pick")
	var lin := lineage_of(c)
	for m in sp.get("mods", []) + lin.get("mods", []):
		ch.modifiers.append(_mod(m, str(m.get("trait", sname))))
	for tr in sp.traits:
		if tr.name in sp.get("hide", []) or int(U.dg(sp, "from_level").get(tr.name, 1)) > 1:
			continue
		_feature(ch, tr.name, sname, "species", tr.text)
	for p in sp.get("parts", []):  # a book's, each with what the app runs of it
		if int(p.get("level", 1)) <= 1:
			FillIn.put(ch, p)
	if not lin.is_empty() and str(lin.get("text", "")) != "":
		_feature(ch, lin.name, sname, "species", lin.text, {"activation": lin.activation} if lin.has("activation") else {})
	if c.has("dragon"):
		var d: Array = pick.dragon[c.dragon]
		_feature(ch, "Draconic Ancestry: %s" % c.dragon, sname, "species", "%s damage. Breath: %s, %s save." % [str(d[0]).capitalize(), d[1], Rules.FULL[d[2]].capitalize()])
		ch.modifiers.append(_mod({"type": "resistance", "subType": d[0]}, "Damage Resistance"))
	_give(ch, "proficiency", U.ag(U.dg(c, "tools"), "species") + U.ag(U.dg(c, "tools"), "species_again"), sname)
	if pick.has("cantrip"):
		var have := {}
		for n in classes(c.year)[pick.cantrip].cantrips:
			if have.is_empty() and not (c["class"] == pick.cantrip and n in classes(c.year)[pick.cantrip].cantrips.slice(0, 3)):
				have = {"name": n}
		_own_spell(ch, {"name": have.get("name", "Mage Hand"), "level": 1}, sname, str(sp.get("spell_ability", "int")))

# What a character level brings by the species (its spells and uses at 1, 3 and 5) and by the class
# (uses, bonuses, a caster's numbers). rec: a level-up's record (core/level_up.gd), or {} at the start.
# ci: the class that goes up.
static func _grown(ch: Dictionary, rec: Dictionary, total: int, ci: int) -> void:
	if ch.get("made") is Dictionary:
		_species_grown(ch, rec, total)
	_class_grown(ch, rec, ci)

# What a species' own spells are cast with: the ability it says, or the best of the three.
static func _species_ability(ch: Dictionary, sp: Dictionary) -> String:
	var ab := str(sp.get("spell_ability", ""))
	if ab == "":  # picked once, with the lineage ("choose the ability when you select the lineage"): what its first spell has
		for x in U.ag(ch, "spells"):
			if x is Dictionary and str(x.get("source", "")) == str(ch.identity.species) and str(x.get("ability", "")) in ["int", "wis", "cha"]:
				return str(x.ability)
	return ab if ab != "" else _best_of(ch, ["int", "wis", "cha"])

static func _species_grown(ch: Dictionary, rec: Dictionary, total: int) -> void:
	var c: Dictionary = ch.made
	var sp := species_of(c)
	var sname := str(ch.identity.species)
	var lin := lineage_of(c)
	var ab := _species_ability(ch, sp)
	for s in sp.get("spells", []) + lin.get("spells", []):
		if int(s.level) == total:
			_own_spell(ch, s, sname, ab, rec)
	for p in sp.get("parts", []):
		if total > 1 and int(p.get("level", 1)) == total:
			if rec.is_empty():
				FillIn.put(ch, p)
			else:
				LevelUp._fill_into(rec, p)
	for r in sp.get("uses", []):
		if int(r.get("level", 1)) == total:
			var x: Dictionary = r.duplicate()
			if r.get("lineage", false):
				x.name = lin.name
				x["activation"] = lin.get("activation", "")
			var txt := ""
			for tr in sp.traits:
				if tr.name == r.name:
					txt = tr.text
			if r.get("lineage", false):
				txt = str(lin.get("text", ""))
			_put(ch, rec, "resources", x, sname, txt)
	for n in U.dg(sp, "from_level"):
		if int(sp.from_level[n]) == total:
			for tr in sp.traits:
				if tr.name == n:
					_put(ch, rec, "features", {"name": n, "kind": "species"}, sname, tr.text)

# Something new with a level: on the character, and in the level-up's record so − takes it back.
static func _put(ch: Dictionary, rec: Dictionary, what: String, x: Dictionary, source: String, text := "") -> void:
	var box := {"modifiers": [], "features": [], "resources": [], "spells": []}
	match what:
		"modifiers": box.modifiers.append(_mod(x, source))
		"features": _feature(box, str(x.name), source, str(x.get("kind", "class")), text, {"of": x.of} if x.has("of") else {})
		"resources": _resource(box, x, source, text)
		"spells": box.spells.append(x)
	var e: Dictionary = box[what][0]
	if rec.is_empty():
		ch[what].append(e)
		return
	e["levelUp"] = str(rec.id)
	var k: String = {"modifiers": "mods", "features": "features", "resources": "new_res", "spells": "spells"}[what]
	if not (rec.get(k) is Array):
		rec[k] = []
	rec[k].append(e)

# A species' or feat's own spell: always ready, free once a long rest (or as often as the proficiency
# bonus), with a slot too when the rules say so.
static func _own_spell(ch: Dictionary, s: Dictionary, source: String, ability: String, rec := {}) -> void:
	var e := SrdSpells.find(str(s.name), str(ch.meta.rules))
	if e.is_empty():
		return
	var x := e.duplicate(true)
	x.erase("classes")
	x.erase("edition")
	var lv := int(e.get("level", 0))
	x.merge({"source": source, "ability": ability, "alwaysPrepared": true, "prepared": true, "usesSlot": bool(s.get("slots", false)) and lv > 0, "uses": null}, true)
	if s.get("once", false) or s.get("prof", false):
		x.uses = {"max": U.prof_bonus(Rewards.level_of(ch)) if s.get("prof", false) else 1, "used": 0, "reset": "long"}
		if s.get("prof", false):
			x.uses["maxFrom"] = "prof"  # grows with the character (FillIn.regrow)
	if s.has("cast_at"):
		x["castAt"] = int(s.cast_at)
	_give_spell(ch, rec, x, source)

# What an invocation or a pact brings beside its words (core/invocations.gd). Its spell is a row of its own
# (`apart`), also beside the same spell known another way: that one costs a slot, and isn't only for you.
static func _invoked(ch: Dictionary, rec: Dictionary, id: String, of: String) -> void:
	var y := _year(ch)
	var b := Invoke.brings(y, id, of)
	for m in U.ag(b, "mods"):
		_put(ch, rec, "modifiers", m, id)
	if b.has("uses"):
		_put(ch, rec, "resources", b.uses, id, str(data(y).invocations.get(id, "")))
	if not b.has("spell"):
		return
	var e := SrdSpells.find(str(b.spell[0]), y)
	var how := str(b.spell[1])
	var more: Dictionary = b.spell[2]
	var x := _class_spell(e, "Warlock")
	x.merge({"source": id, "apart": true, "usesSlot": how in ["slot", "known"], "description": "%s: %s\n\n%s" % [id, Invoke.how(b.spell), str(e.get("description", ""))]}, true)
	if how in ["slot", "once"]:
		x.uses = {"max": 1, "used": 0, "reset": "long"}
		x.uses["with" if how == "slot" else "only"] = "pact" if how == "slot" else true  # core/play.gd
	if more.get("self", false):
		x.range = {"aoeType": null, "aoeValue": null, "feet": 0, "origin": "Self"}
	if more.has("time"):
		x.castingTime = more.time
	_put(ch, rec, "spells", x, id)

static func _best_of(ch: Dictionary, of: Array) -> String:
	var ab: Dictionary = Rules.compute(ch).abilities
	var best: String = of[0]
	for a in of:
		if int(ab[a].score) > int(ab[best].score):
			best = a
	return best

static func _origin_feat(ch: Dictionary, name: String, source: String, cl: Dictionary, rec := {}) -> void:
	var y := _year(ch)
	var plain := name.get_slice(" (", 0)
	var known := feat_of(y, plain)
	if known.is_empty() or known.get("book", false):
		feat_on(ch, name, source, {}, rec)
		return
	_put(ch, rec, "features", {"name": name, "kind": "feat"}, source, str(known.text))
	if plain == "Alert":
		_put(ch, rec, "modifiers", {"type": "bonus", "subType": "initiative", "prof": true}, "Alert")
	if plain != "Magic Initiate":
		return
	var list := name.get_slice("(", 1).trim_suffix(")")
	var ab := _best_of(ch, ["int", "wis", "cha"])
	var mine := {}
	if str(ch.classes[0].name) == list:  # its own class's first picks are taken by the class
		for n in cl.cantrips.slice(0, 4) + cl.spells.slice(0, 6):
			mine[n] = true
	var from: Dictionary = classes(y)[list]
	var n := 0
	for s in from.cantrips + ["Mending", "Message", "Resistance"]:
		if n < 2 and not mine.has(s) and not ch.spells.any(func(x): return x.name == s) and list in SrdSpells.find(s, y).get("classes", []):
			_own_spell(ch, {"name": s, "level": 1}, name, ab, rec)
			n += 1
	for s in from.spells:
		if not mine.has(s) and int(SrdSpells.find(s, y).get("level", 0)) == 1:
			_own_spell(ch, {"name": s, "once": true, "slots": true}, name, ab, rec)
			break

# ---------- gear ----------

static func _gear(ch: Dictionary, it, year: String) -> void:
	var name := str(it[0]) if it is Array else str(it)
	var e := Items.find(name, year)
	if e.is_empty():
		e = {"name": name, "weight": 0.0, "type": "Gear"}
	e["quantity"] = int(it[1]) if it is Array else 1
	for old in ch["items"]:  # the class's dagger and the background's: one row
		if old.name == e.name:
			old.quantity = int(old.quantity) + int(e.quantity)
			return
	e["equipped"] = e.get("weapon") is Dictionary or e.get("armor") is Dictionary
	e.erase("line")
	var nid := Play.add_item(ch, e)
	ch["items"][-1]["id"] = "%s-%d" % [nid, ch["items"].size()]

# A big weapon needs both hands: with a two-handed melee weapon first in the kit, the shield is put away;
# else the shield stays up and the two-handed ones wait in the pack (ammunition weapons stay at hand).
static func _hands(ch: Dictionary) -> void:
	var first := {}
	var shield := {}
	for it in ch["items"]:
		if it.get("weapon") is Dictionary and first.is_empty():
			first = it
		if it.get("armor") is Dictionary and it.armor.type == "shield":
			shield = it
	if not shield.is_empty() and not first.is_empty() and "Two-Handed" in first.weapon.properties:
		shield.equipped = false

# ---------- what the class gives by level ----------

# The uses a class has at a level: [{name, max | maxFrom, reset, activation}] (the names the app knows:
# core/bonus.gd, core/effects.gd, core/play.gd).
static func class_uses(year: String, cn: String, lv: int) -> Array:
	var y24 := year == "2024"
	var row: Dictionary = LevelUp.data(year).classes[cn].levels[lv].get("extra", {})
	var n := func(k: String, other := 0) -> int: return str(row.get(k, other)).to_int()
	var out := []
	match cn:
		"Barbarian":
			out.append({"name": "Rage", "max": n.call("Rages"), "reset": "long", "activation": "1 bonus action"})
		"Bard":
			out.append({"name": "Bardic Inspiration", "maxFrom": "cha", "reset": "short" if lv >= 5 else "long", "activation": "1 bonus action"})
		"Cleric":
			if lv >= 2:
				out.append({"name": "Channel Divinity", "max": n.call("Channel Divinity uses"), "reset": "long" if y24 else "short", "activation": "1 action"})
			if lv >= 10:
				out.append({"name": "Divine Intervention", "max": 1, "reset": "long", "activation": "1 action"})
		"Druid":
			if lv >= 2:
				out.append({"name": "Wild Shape", "max": n.call("Wild Shape uses", 2), "reset": "long" if y24 else "short", "activation": "1 bonus action" if y24 else "1 action"})
		"Fighter":
			out.append({"name": "Second Wind", "max": n.call("Second Wind uses", 1), "reset": "long" if y24 else "short", "activation": "1 bonus action"})
			if lv >= 2:
				out.append({"name": "Action Surge", "max": n.call("Action Surge uses", 2 if lv >= 17 else 1), "reset": "short", "activation": "special"})
			if lv >= 9:
				out.append({"name": "Indomitable", "max": n.call("Indomitable uses", 3 if lv >= 17 else (2 if lv >= 13 else 1)), "reset": "long", "activation": "special"})
		"Monk":
			if lv >= 2:
				out.append({"name": "Focus Points", "max": n.call("Focus points"), "reset": "short"} if y24 else {"name": "Ki Points", "max": n.call("Ki points"), "reset": "short"})
			if y24 and lv >= 2:
				out.append({"name": "Uncanny Metabolism", "max": 1, "reset": "long", "activation": "special"})
		"Paladin":
			out.append({"name": "Lay On Hands" if y24 else "Lay on Hands", "max": 5 * lv, "reset": "long", "activation": "1 bonus action" if y24 else "1 action"})
			if not y24:
				out.append({"name": "Divine Sense", "maxFrom": "cha", "plus": 1, "reset": "long", "activation": "1 action"})
			if lv >= 3:
				out.append({"name": "Channel Divinity", "max": n.call("Channel Divinity uses", 1), "reset": "long" if y24 else "short", "activation": "special"})
			if lv >= 14 and not y24:
				out.append({"name": "Cleansing Touch", "maxFrom": "cha", "reset": "long", "activation": "1 action"})
		"Ranger":
			if y24:
				out.append({"name": "Favored Enemy", "max": n.call("Favored enemies"), "reset": "long", "activation": "1 bonus action"})
				if lv >= 10:
					out.append({"name": "Tireless", "maxFrom": "wis", "reset": "long", "activation": "1 action"})
				if lv >= 14:
					out.append({"name": "Nature's Veil", "maxFrom": "wis", "reset": "long", "activation": "1 bonus action"})
		"Rogue":
			if lv >= 20:
				out.append({"name": "Stroke of Luck", "max": 1, "reset": "short", "activation": "special"})
		"Sorcerer":
			if y24:
				out.append({"name": "Innate Sorcery", "max": 2, "reset": "long", "activation": "1 bonus action"})
			if lv >= 2:
				out.append({"name": "Sorcery Points", "max": n.call("Sorcery points"), "reset": "long"})
			if y24 and lv >= 5:
				out.append({"name": "Sorcerous Restoration", "max": 1, "reset": "long", "activation": "special"})
		"Warlock":
			if y24 and lv >= 2:
				out.append({"name": "Magical Cunning", "max": 1, "reset": "long", "activation": "1 minute"})
			if lv >= 20 and not y24:
				out.append({"name": "Eldritch Master", "max": 1, "reset": "long", "activation": "1 minute"})
		"Wizard":
			out.append({"name": "Arcane Recovery", "max": 1, "reset": "long", "activation": "special"})
	return out.filter(func(r): return r.has("maxFrom") or int(r.max) > 0)

# The uses the free rules' subclasses have (SRD section 4, 2026-12-24): a Land druid's Natural Recovery (2014
# from 2, 2024 from 6), an Open Hand monk's Wholeness of Body (6; 2024: WIS times). Section 6: a Fiend warlock's
# Dark One's Own Luck (6; 2024: CHA times a long rest) and Hurl Through Hell (14), a 2024 draconic sorcerer's
# Dragon Wings (14; 2014's have no count). Section 5: a Devotion paladin's Holy Nimbus (20).
static func sub_uses(year: String, sub: String, lv: int) -> Array:
	var y24 := year == "2024"
	if sub in ["Land", "Circle of the Land"] and lv >= (6 if y24 else 2):
		return [{"name": "Natural Recovery", "max": 1, "reset": "long", "activation": "special"}]
	if sub.ends_with("Open Hand") and lv >= 6:
		return [{"name": "Wholeness of Body", "maxFrom": "wis", "reset": "long", "activation": "1 bonus action"} if y24
			else {"name": "Wholeness of Body", "max": 1, "reset": "long", "activation": "1 action"}]
	if sub in ["Fiend", "Fiend Patron"] and lv >= 6:
		var out := [{"name": "Dark One's Own Luck", "maxFrom": "cha", "reset": "long", "activation": "special"} if y24
			else {"name": "Dark One's Own Luck", "max": 1, "reset": "short", "activation": "special"}]
		return out + ([{"name": "Hurl Through Hell", "max": 1, "reset": "long", "activation": "special"}] if lv >= 14 else [])
	if sub.ends_with("Devotion") and lv >= 20:
		return [{"name": "Holy Nimbus", "max": 1, "reset": "long", "activation": "1 bonus action" if y24 else "1 action"}]
	if sub.ends_with("Berserker") and y24 and lv >= 14:
		return [{"name": "Intimidating Presence", "max": 1, "reset": "long", "activation": "1 bonus action"}]
	if sub == "Draconic Sorcery" and lv >= 14:
		return [{"name": "Dragon Wings", "max": 1, "reset": "long", "activation": "1 bonus action"}]
	return []

# The bonuses that come with class features at exactly this level: [{type, subType, …, from}].
static func class_mods(year: String, cn: String, sub: String, lv: int) -> Array:
	var y24 := year == "2024"
	var out := []
	var add := func(from: String, ty: String, st: String, more := {}):
		var m := {"type": ty, "subType": st, "from": from}
		m.merge(more)
		out.append(m)
	match "%s %d" % [cn, lv]:
		"Barbarian 1": add.call("Unarmored Defense", "set", "unarmored-armor-class", {"value": 0, "ability": "con"})
		"Barbarian 2": add.call("Danger Sense", "advantage", "dexterity-saving-throws", {"restriction": "(Danger Sense)" if y24 else "against effects you can see"})
		"Barbarian 5": add.call("Fast Movement", "bonus", "speed", {"value": 10})
		"Barbarian 7": add.call("Feral Instinct", "advantage", "initiative")
		"Barbarian 20":
			for s in ["strength", "constitution"]:  # 24 at most in 2014, 25 in 2024
				add.call("Primal Champion", "bonus", s + "-score", {"value": 4, "max": 25 if y24 else 24})
		"Monk 1": add.call("Unarmored Defense", "set", "unarmored-armor-class", {"value": 0, "ability": "wis"})
		"Monk 2": add.call("Unarmored Movement", "bonus", "speed", {"value": 10})
		"Monk 6", "Monk 10", "Monk 14", "Monk 18": add.call("Unarmored Movement", "bonus", "speed", {"value": 5})
		"Monk 20":
			if y24:
				for s in ["dexterity", "wisdom"]:
					add.call("Body and Mind", "bonus", s + "-score", {"value": 4, "max": 25})
		"Paladin 3":
			if not y24:
				add.call("Divine Health", "immunity", "disease")
		"Paladin 6": add.call("Aura of Protection", "bonus", "saving-throws", {"value": 0, "ability": "cha"})
		"Paladin 10": add.call("Aura of Courage", "immunity", "frightened")
		"Ranger 18":
			if y24:
				add.call("Feral Senses", "set-base", "blindsight", {"value": 30})
		"Ranger 6":
			if y24:
				add.call("Roving", "bonus", "speed", {"value": 10})
				add.call("Roving", "set", "innate-speed-climbing", {"value": "walk"})
				add.call("Roving", "set", "innate-speed-swimming", {"value": "walk"})
		"Rogue 15":
			for s in (["wisdom", "charisma"] if y24 else ["wisdom"]):
				add.call("Slippery Mind", "proficiency", s + "-saving-throws")
	if (cn == "Monk" and lv == 14):
		for a in ABILS:
			add.call("Disciplined Survivor" if y24 else "Diamond Soul", "proficiency", Rules.FULL[a] + "-saving-throws")
	# What a class or its subclass speaks, and what can't hurt it (both years; Duet's night list, 2026-12-24).
	if cn == "Druid" and lv == 1:
		add.call("Druidic", "language", "druidic")
	if cn == "Rogue" and lv == 1:
		add.call("Thieves' Cant", "language", "thieves-cant")
	if sub == "Draconic" and lv == 1:
		add.call("Dragon Ancestor", "language", "draconic")
	if lv == 10 and not y24 and (cn == "Monk" or sub == "Land"):  # "immune to disease and poison"
		for s in ["poison", "poisoned", "disease"]:
			add.call("Purity of Body" if cn == "Monk" else "Nature's Ward", "immunity", s)
	if lv == 10 and sub == "Circle of the Land":  # (the damage goes by the land: _class_grown)
		add.call("Nature's Ward", "immunity", "poisoned")
		add.call("Nature's Ward", "resistance", "lightning")
	if cn == "Bard" and lv == 2:
		add.call("Jack of All Trades", "half-proficiency", "ability-checks")
	if sub == "Life" and lv == 1:
		add.call("Bonus Proficiency", "proficiency", "heavy-armor")
	if (sub == "Draconic" and lv == 1) or (sub == "Draconic Sorcery" and lv == 3):
		add.call("Draconic Resilience", "bonus", "hit-points-per-level", {"value": 1})
		add.call("Draconic Resilience", "set", "unarmored-armor-class", {"value": 0, "ability": "cha"} if y24 else {"value": 3})
	if sub.ends_with("Devotion") and lv == 7:
		add.call("Aura of Devotion", "immunity", "charmed")
	if sub == "Thief" and lv == 3 and y24:  # "You gain a Climb Speed equal to your Speed"
		add.call("Second-Story Work", "set", "innate-speed-climbing", {"value": "walk"})
	if sub == "Champion" and lv == 3 and y24:
		add.call("Remarkable Athlete", "advantage", "initiative")
		add.call("Remarkable Athlete", "advantage", "athletics")
	return out

# What the subclass alone brings at the levels from `since` up to lv: one taken late (core/level_up.gd plan sub_since).
static func sub_mods(year: String, cn: String, sub: String, since: int, lv: int) -> Array:
	var out := []
	for l in range(since, lv):
		var plain := class_mods(year, cn, "", l)
		out += class_mods(year, cn, sub, l).filter(func(m): return not m in plain)
	return out

# A character made in the app before `class_mods` knew a class's languages, immunities and resistances
# (2026-12-24) gets them the next time it's opened: how many came. Undoing the level they belong to takes
# them along. (One from D&D Beyond has them from there.)
static func catch_up(ch: Dictionary) -> int:
	var n := 0
	for cls in U.ag(ch, "classes"):
		if not (cls is Dictionary) or not (ch.get("made") is Dictionary or cls.get("joined", false)):
			continue
		for lv in range(1, int(U.num(cls.get("level"))) + 1):
			for m in class_mods(_year(ch), str(cls.get("name", "")), _sub_of(cls), lv):
				if not (m.type in ["language", "immunity", "resistance"] or str(m.from) in ["Feral Senses", "Second-Story Work"]) or U.ag(ch, "modifiers").any(func(x): return x is Dictionary and str(x.get("type", "")) == m.type and str(x.get("subType", "")) == m.subType):
					continue
				var e := _mod(m, str(m.from))
				for rec in U.ag(ch, "levelUps"):
					if str(rec.get("class", "")) == str(cls.name) and int(U.num(rec.get("to"))) == lv:
						e["levelUp"] = str(rec.id)
						rec["mods"] = U.ag(rec, "mods") + [e.duplicate(true)]
						break
				ch["modifiers"] = U.ag(ch, "modifiers") + [e]
				n += 1
		n += _late_uses(ch, cls)
	return n + _late_free(ch)

# A species' own spell that the class had always ready first (a High Elf's Misty Step, on a temperate land): its free
# casting was lost until 2026-12-27, and with a change of land the spell itself. How many came back.
static func _late_free(ch: Dictionary) -> int:
	if not (ch.get("made") is Dictionary):
		return 0
	var sp := species_of(ch.made)
	var sname := str(U.dg(ch, "identity").get("species", ""))
	var moved: bool = U.dg(ch, "state").has("land") and land_class(ch) >= 0
	var n := 0
	for s in sp.get("spells", []) + lineage_of(ch.made).get("spells", []):
		if int(s.level) > Rewards.level_of(ch) or not (s.get("once", false) or s.get("prof", false)):
			continue
		var rows: Array = U.ag(ch, "spells").filter(func(x): return str(x.get("name", "")) == str(s.name) and not x.get("apart", false))
		if rows.any(func(x): return sname in [str(x.get("source", "")), str(U.dg(x, "readyBy").get("from", "")), str(U.dg(x, "usesBy").get("from", ""))]):
			continue
		var ready: bool = rows.size() > 0 and rows[0].get("alwaysPrepared", false) == true
		if (ready and rows[0].get("uses") != null) or (not ready and not moved):
			continue  # (gone or not ready with no change of land: that was somebody's choice)
		var rec := {}
		for r in U.ag(ch, "levelUps"):
			if int(U.num(r.get("total", 0))) == int(s.level):
				rec = {"id": str(r.get("id", ""))}
		_own_spell(ch, s, sname, _species_ability(ch, sp), rec)
		ch.spells.append_array(U.ag(rec, "spells"))
		n += 1
	return n

# The uses `class_uses` and `sub_uses` learned to count from 2026-12-24 on, for one made before: with the level each comes at.
const LATE_USES := {"Tireless": 10, "Nature's Veil": 14, "Cleansing Touch": 14, "Stroke of Luck": 20,
	"Sorcerous Restoration": 5, "Eldritch Master": 20, "Dark One's Own Luck": 6, "Hurl Through Hell": 14, "Dragon Wings": 14, "Holy Nimbus": 20, "Divine Intervention": 10, "Intimidating Presence": 14}

static func _late_uses(ch: Dictionary, cls: Dictionary) -> int:
	var cn := str(cls.get("name", ""))
	if not classes(_year(ch)).has(cn):
		return 0
	var n := 0
	var at := clampi(int(U.num(cls.get("level"))), 1, 20)
	for r in class_uses(_year(ch), cn, at) + sub_uses(_year(ch), _sub_of(cls), at):
		if not LATE_USES.has(r.name) or U.ag(ch, "resources").any(func(x): return x is Dictionary and str(x.get("name", "")) == r.name):
			continue
		var text := ""
		for f in U.ag(ch, "features"):
			if str(f.get("name", "")).begins_with(r.name):
				text = str(f.get("description", ""))
		var got := {"id": ""}
		_put(ch, got, "resources", r, cn, text)
		_late(ch, cn, int(LATE_USES[r.name]), got)
		n += 1
	return n

# What a level should have brought (got: a record as `_put` fills it), on the sheet now; kept in that level's own
# record too, so taking the level back takes it along. subs: it's the subclass's, so of the level that was picked at
# when that came later (rec sub_since). Returns that record, {} for none.
static func _late(ch: Dictionary, cn: String, lv: int, got: Dictionary, subs := false) -> Dictionary:
	var rec := {}
	for r in U.ag(ch, "levelUps"):
		if str(r.get("class", "")) != cn:
			continue
		var to := int(U.num(r.get("to")))
		if to == lv and rec.is_empty():
			rec = r
		elif subs and str(r.get("sub_set", "")) != "" and int(U.num(r.get("sub_since", to))) <= lv and lv < to:
			rec = r
			break
	for k in {"mods": "modifiers", "features": "features", "new_res": "resources"}:
		for e in U.ag(got, k):
			if rec.is_empty():
				e.erase("levelUp")
			else:
				e["levelUp"] = str(rec.id)
				rec[k] = U.ag(rec, k) + [e.duplicate(true)]
			var on: String = {"mods": "modifiers", "features": "features", "new_res": "resources"}[k]
			ch[on] = U.ag(ch, on) + [e]
	return rec

# A 2014 draconic sorcerer's Dragon Ancestor (1), the one that fits what their Elemental Affinity deals.
static func _dragons() -> Array:
	return ClassPlay.DRAGONS.keys().map(func(k): return {"id": k, "name": "%s (%s)" % [k, ClassPlay.DRAGONS[k]], "text": "%s damage." % str(ClassPlay.DRAGONS[k]).capitalize()})

# A Hunter made before the app asked their choices (2026-12-24), or a 2014 draconic sorcerer (2026-12-25): those
# still to make, [{ci, lv, name, key, cn, from: [{id, name, text}]}]. The sheet asks them (ui/sheet.gd _hunter_ask).
static func hunter_due(ch: Dictionary) -> Array:
	var out := []
	var y := _year(ch)
	var list := U.ag(ch, "classes")
	for ci in list.size():
		var cls = list[ci]
		if y == "2014" and cls is Dictionary and (ch.get("made") is Dictionary or cls.get("joined", false)) and str(cls.get("name", "")) == "Sorcerer" and _sub_of(cls) == "Draconic" \
				and not U.ag(ch, "features").any(func(f): return str(f.get("name", "")).begins_with("Dragon Ancestor: ")):
			out.append({"ci": ci, "lv": 1, "name": "Dragon Ancestor", "key": "dragon", "cn": "Sorcerer", "from": _dragons()})
		if not (cls is Dictionary) or not (ch.get("made") is Dictionary or cls.get("joined", false)) or str(cls.get("name", "")) != "Ranger" or _sub_of(cls) != "Hunter":
			continue
		for lv in HUNTER.get(y, {}):
			var can: Dictionary = HUNTER[y][lv]
			# (Evasion and Uncanny Dodge are a rogue's too, and Evasion a monk's.)
			if int(U.num(cls.get("level"))) < lv or U.ag(ch, "features").any(func(f): return can.has(str(f.get("name", ""))) and not str(f.get("source", "")).get_slice(" ", 0) in ["Rogue", "Monk"]):
				continue
			out.append({"ci": ci, "lv": lv, "name": HUNTER_OF[lv], "key": "hunter", "cn": "Ranger", "from": can.keys().map(func(k): return {"id": k, "name": k, "text": can[k]})})
	return out

static func hunter_take(ch: Dictionary, due: Dictionary, id: String) -> void:
	var got := {"id": ""}
	_choose(ch, got, {"key": due.key, "cn": due.cn, "from": due.from}, [id])
	var rec := _late(ch, str(due.cn), int(due.lv), got, true)
	if rec.size() and int(U.num(rec.get("to"))) == int(due.lv):  # (a later level's record has its own pick there)
		if not (rec.get("picks") is Dictionary):
			rec["picks"] = {}
		rec.picks[due.key] = [id]

# A 2024 Hunter's options: "Whenever you finish a Short or Long Rest, you can replace the chosen option with the other one":
# [{name, now, from: {option: its words}}], one for each chosen. Asked as a rest ends (ui/sheet.gd _hunter_swap). [] for one
# from D&D Beyond, which sends its own pick again.
static func hunter_swaps(ch: Dictionary) -> Array:
	var out := []
	if _year(ch) != "2024" or not U.ag(ch, "classes").any(func(c): return c is Dictionary and (ch.get("made") is Dictionary or c.get("joined", false)) and str(c.get("name", "")) == "Ranger" and _sub_of(c) == "Hunter"):
		return out
	for lv in HUNTER["2024"]:
		var can: Dictionary = HUNTER["2024"][lv]
		for f in U.ag(ch, "features"):
			if can.has(str(f.get("name", ""))) and str(f.get("source", "")) == "Hunter":
				out.append({"name": HUNTER_OF[lv], "now": str(f.name), "from": can})
	return out

# swap: one of those. In the level's own record too, so taking the level back takes the new one along.
static func hunter_swap(ch: Dictionary, swap: Dictionary, to: String) -> void:
	var recs := U.ag(ch, "levelUps").filter(func(r): return str(r.get("class", "")) == "Ranger")
	for f in U.ag(ch, "features") + recs.reduce(func(a, r): return a + U.ag(r, "features"), []):
		if str(f.get("name", "")) == swap.now and str(f.get("source", "")) == "Hunter":
			f.name = to
			f.description = str(swap.from[to])
	for r in recs:
		if U.dg(r, "picks").get("hunter") == [swap.now]:
			r.picks.hunter = [to]

const SCHOLAR := ["arcana", "history", "investigation", "medicine", "nature", "religion"]  # what a 2024 wizard's may be

# How many skills a class doubles at exactly this level (Expertise).
static func expertise_at(year: String, cn: String, lv: int) -> int:
	if cn == "Rogue":
		return 2 if lv in [1, 6] else 0
	if cn == "Bard":
		return 2 if lv in ([2, 9] if year == "2024" else [3, 10]) else 0
	if cn == "Ranger" and year == "2024":
		return 1 if lv == 2 else (2 if lv == 9 else 0)
	return 1 if cn == "Wizard" and year == "2024" and lv == 2 else 0

static func _class_grown(ch: Dictionary, rec: Dictionary, ci: int) -> void:
	var y := _year(ch)
	var c := U.dg(ch, "made")
	var cn := str(ch.classes[ci].name)
	var lv := int(ch.classes[ci].level)
	var cl: Dictionary = classes(y)[cn]
	var sub := _sub_of(ch.classes[ci])
	if str(rec.get("sub_set", "")) != "":
		sub = str(rec.sub_set)
	var twice := y == "2014" and Multi.has_unarmored(ch)  # Unarmored Defense: once only (SRD 5.1)
	for m in class_mods(y, cn, sub, lv) + sub_mods(y, cn, sub, int(rec.get("sub_since", lv)), lv):
		if m.type == "resistance" and m.from == "Nature's Ward":
			m.subType = LAND_WARD[land(ch, rec)]
		if not (twice and m.from == "Unarmored Defense"):
			_put(ch, rec, "modifiers", m, str(m.from))
	# Uses: new ones; a bigger number of one that's there goes in the record's `res` (from → to).
	for r in _uses_here(ch, y, cn, lv, sub):
		var x: Dictionary = r.duplicate()
		if r.get("plus", 0) > 0:  # Divine Sense: 1 + CHA
			x.erase("maxFrom")
			x["max"] = 1 + maxi(0, int(Rules.compute(ch).abilities[r.maxFrom].mod))
		var old = null
		for e in ch.resources:
			if e.name == x.name:
				old = e
		if old == null:
			var txt := ""
			for f in ch.features + rec.get("features", []):
				if str(f.name).begins_with(str(r.name).get_slice(" (", 0)) and (str(f.get("source", "")).begins_with(cn) or txt == ""):
					txt = str(f.get("description", ""))
			_put(ch, rec, "resources", x, cn, txt)
		else:
			if x.has("max") and int(U.num(old.max)) != int(x.max) and not U.ag(rec, "res").any(func(e): return e.name == old.name):
				if not (rec.get("res") is Array):
					rec["res"] = []
				rec.res.append({"name": old.name, "from": int(U.num(old.max)), "to": int(x.max)})
			if str(old.get("reset", "")) != str(x.reset):
				old.reset = x.reset  # Font of Inspiration: back on a short rest too
	# Choices inside the features: the player's (or their build's), else the app's.
	var all := asks(ch, ci, lv, sub, rec)
	var got := {}
	for a in all:
		got[a.key] = _picked(c, rec, a)
	for a in all:
		_choose(ch, rec, a, got[a.key], got)
	_class_spells(ch, rec, y, cn, lv)
	# A warlock's Mystic Arcanum: one spell of level 6 at 11, 7 at 13, 8 at 15, 9 at 17, once a long rest
	# with no slot, theirs to change on the Spells tab (as core/spell_list.gd adds one).
	if cn == "Warlock" and lv in [11, 13, 15, 17]:
		for n2 in cl.get("spells", []) + _class_list(y, cn, false):
			if int(SrdSpells.find(str(n2), y).get("level", 0)) == 6 + (lv - 11) / 2:
				_sub_spell(ch, rec, str(n2), cn, {"alwaysPrepared": false, "usesSlot": false, "uses": {"max": 1, "used": 0, "reset": "long"},
					"added": {"how": "free", "on": Time.get_date_string_from_system()}})
				break
	for l in range(int(rec.get("sub_since", lv)), lv + 1):
		_sub_spells(ch, rec, y, cn, sub, l)
	casting(ch, ci)

# ---------- the choices inside a class's level ----------

# The two orders of SRD 5.2 (Cleric 1 and Druid 1), the app's pick first: {class: {title, order: text}}.
const ORDERS := {
	"Cleric": {"Protector": "Trained for battle, you gain proficiency with Martial weapons and training with Heavy armor.",
		"Thaumaturge": "You know one extra cantrip from the Cleric spell list. In addition, your mystical connection to the divine gives you a bonus to your Intelligence (Arcana or Religion) checks. The bonus equals your Wisdom modifier (minimum of +1)."},
	"Druid": {"Warden": "Trained for battle, you gain proficiency with Martial weapons and training with Medium armor.",
		"Magician": "You know one extra cantrip from the Druid spell list. In addition, your mystical connection to nature gives you a bonus to your Intelligence (Arcana or Nature) checks. The bonus equals your Wisdom modifier (minimum bonus of +1)."}}
const ORDER_NAME := {"Cleric": "Divine Order", "Druid": "Primal Order"}
# SRD 5.2's Blessed Strikes (Cleric 7), one of the two; core/class_play.gd puts them in play.
const BLESSED := {
	"Divine Strike": "Once on each of your turns when you hit a creature with an attack roll using a weapon, you can cause the target to take an extra 1d8 Necrotic or Radiant damage (your choice). At level 14, 2d8.",
	"Potent Spellcasting": "Add your Wisdom modifier to the damage you deal with any Cleric cantrip. At level 14, when you deal damage to a creature with one, you can also give yourself or another creature within 60 feet Temporary Hit Points equal to twice your Wisdom modifier."}
# A 2024 druid's Elemental Fury (level 7), asked the same way (the key "blessed" too).
const FURY := {
	"Primal Strike": "Once on each of your turns when you hit a creature with an attack roll using a weapon or a Beast form's attack in Wild Shape, you can cause the target to take an extra 1d8 Cold, Fire, Lightning, or Thunder damage (choose when you hit). At level 15, 2d8.",
	"Potent Spellcasting": "Add your Wisdom modifier to the damage you deal with any Druid cantrip. At level 15, a Druid cantrip with a range of 10 feet or greater reaches 300 feet farther."}
# The keys there are. The second line's follow another's pick: a pact's or a style's spells, the cantrip an
# invocation is for, a feat.
# A Hunter's choices, by year and level (the feature that gives each: HUNTER_OF). They were only named on the
# sheet, never asked, so Horde Breaker, Evasion and Uncanny Dodge did nothing for a ranger made here.
const HUNTER_OF := {3: "Hunter's Prey", 7: "Defensive Tactics", 11: "Multiattack", 15: "Superior Hunter's Defense"}
const HUNTER := {
	"2014": {
		3: {"Colossus Slayer": "When you hit a creature with a weapon attack, the creature takes an extra 1d8 damage if it's below its hit point maximum. You can deal this extra damage only once per turn.",
			"Giant Killer": "When a Large or larger creature within 5 feet of you hits or misses you with an attack, you can use your reaction to attack that creature immediately after its attack, provided that you can see the creature.",
			"Horde Breaker": "Once on each of your turns when you make a weapon attack, you can make another attack with the same weapon against a different creature that is within 5 feet of the original target and within range of your weapon."},
		7: {"Escape the Horde": "Opportunity attacks against you are made with disadvantage.",
			"Multiattack Defense": "When a creature hits you with an attack, you gain a +4 bonus to AC against all subsequent attacks made by that creature for the rest of the turn.",
			"Steel Will": "You have advantage on saving throws against being frightened."},
		11: {"Volley": "You can use your action to make a ranged attack against any number of creatures within 10 feet of a point you can see within your weapon's range. You must have ammunition for each target, as normal, and you make a separate attack roll for each target.",
			"Whirlwind Attack": "You can use your action to make a melee attack against any number of creatures within 5 feet of you, with a separate attack roll for each target."},
		15: {"Evasion": "When you are subjected to an effect that allows you to make a Dexterity saving throw to take only half damage, you instead take no damage if you succeed on the saving throw, and only half damage if you fail.",
			"Stand Against the Tide": "When a hostile creature misses you with a melee attack, you can use your reaction to force that creature to repeat the same attack against another creature (other than itself) of your choice.",
			"Uncanny Dodge": "When an attacker that you can see hits you with an attack, you can use your reaction to halve the attack's damage against you."}},
	"2024": {
		3: {"Colossus Slayer": "When you hit a creature with a weapon, the weapon deals an extra 1d8 damage to the target if it's missing any of its Hit Points. You can deal this extra damage only once per turn.",
			"Horde Breaker": "Once on each of your turns when you make an attack with a weapon, you can make another attack with the same weapon against a different creature that is within 5 feet of the original target, that is within the weapon's range, and that you haven't attacked this turn."},
		7: {"Escape the Horde": "Opportunity Attacks have Disadvantage against you.",
			"Multiattack Defense": "When a creature hits you with an attack roll, that creature has Disadvantage on all other attack rolls against you this turn."}}}

# The Hunter's options at every level, for a build's own words (core/build_plan.gd).
static func hunter_names(y: String) -> Array:
	var out := []
	for lv in HUNTER.get(y, {}):
		out += HUNTER[y][lv].keys()
	return out

const PICKS := ["expertise", "style", "order", "blessed", "hunter", "dragon", "land", "pact", "invocations", "metamagic", "skills", "tongues", "affinity",
	"tome", "tome_rituals", "warrior", "for_agonizing", "for_spear", "for_repelling", "lessons", "lesson_skills", "feat_skills"]

# What classes[ci]'s level `to` lets the player choose: [{key, title, n, from: [{id, name, text}], pick: the
# app's own}]. ch: before that level's numbers are on (the class may be at level 0, core/multiclass.gd
# joined). sub: the subclass chosen with it. rec: what the level has brought already (a skill to double), and
# its `picks` so far: some choices are inside another's pick. Its `swap` too (core/swap_option.gd): the app
# doesn't pick what was just given up, though the player may.
static func asks(ch: Dictionary, ci: int, to: int, sub := "", rec := {}) -> Array:
	var y := _year(ch)
	var cn := LevelUp._srd_name(ch, str(ch.classes[ci].name))
	if not classes(y).has(cn):
		return []
	var cl: Dictionary = classes(y)[cn]
	if sub == "":
		sub = _sub_of(ch.classes[ci])
	var out := []
	var ask := _asker(out, cn)
	var mods := U.ag(ch, "modifiers") + U.ag(rec, "mods")
	var subs := func(type: String) -> Array: return mods.filter(func(m): return m.type == type).map(func(m): return m.subType)
	var skills := func(good: Callable) -> Array: return Rules.SKILLS.filter(func(s): return good.call(s[0])).map(func(s): return {"id": s[0], "name": s[2], "text": ""})
	var x := expertise_at(y, cn, to)
	if x > 0:
		var had: Array = subs.call("expertise")
		var prof: Array = subs.call("proficiency")
		var want := []
		for s in (SCHOLAR if cn == "Wizard" else U.ag(U.dg(ch, "made"), "expertise") + cl.get("expertise", []) + cl.skills.best + GOOD_SKILLS):
			if not s in want:
				want.append(s)
		var from: Array = skills.call(func(s): return s in want and s in prof and not s in had)
		# SRD 5.1, the rogue's: "or one of your skill proficiencies and your proficiency with thieves' tools".
		if cn == "Rogue" and y == "2014" and "thieves-tools" in prof and not "thieves-tools" in had:
			from.append({"id": "thieves-tools", "name": "Thieves' Tools", "text": ""})
		ask.call("expertise", "Expertise: twice your proficiency bonus in", x, from, want)
	var swap := U.dg(rec, "swap")
	var gave_up := func(key: String) -> String: return str(swap.get("gone", "")).get_slice(" (", 0) if str(swap.get("key", "")) == key else ""
	var second: bool = sub.contains("Champion") and to == (7 if y == "2024" else 10)  # Additional Fighting Style
	if (cn == "Fighter" and (to == 1 or second)) or (cn in ["Paladin", "Ranger"] and to == 2):
		var all := styles_for(y, cn)
		var free := all.keys().filter(func(k): return not _has_style(ch, k))
		ask.call("style", "Another fighting style" if second else "Your fighting style", 1, free.map(func(k): return {"id": k, "name": k, "text": str(all[k])}), [_second_style(ch, cn, gave_up.call("style")) if second else _style_pick(ch, cn)])
	if y == "2024" and to == 1 and ORDERS.has(cn):
		ask.call("order", "Your %s" % str(ORDER_NAME[cn]).to_lower(), 1, ORDERS[cn].keys().map(func(k): return {"id": k, "name": k, "text": ORDERS[cn][k]}), ORDERS[cn].keys())
	if y == "2024" and cn == "Cleric" and to == 7:  # the app's: the one that goes with their Divine Order
		var strikes: Array = ["Potent Spellcasting", "Divine Strike"] if U.ag(ch, "features").any(func(f): return str(f.name).contains("Thaumaturge")) else BLESSED.keys()
		ask.call("blessed", "Your blessed strikes", 1, BLESSED.keys().map(func(k): return {"id": k, "name": k, "text": BLESSED[k]}), strikes)
	if y == "2024" and cn == "Druid" and to == 7:  # with their Primal Order, the same way
		var furies: Array = ["Potent Spellcasting", "Primal Strike"] if U.ag(ch, "features").any(func(f): return str(f.name).contains("Magician")) else FURY.keys()
		ask.call("blessed", "Your elemental fury", 1, FURY.keys().map(func(k): return {"id": k, "name": k, "text": FURY[k]}), furies)
	if cn == "Ranger" and sub == "Hunter" and HUNTER[y].has(to):
		var can: Dictionary = HUNTER[y][to]
		ask.call("hunter", "Your %s" % str(HUNTER_OF[to]).to_lower(), 1, can.keys().map(func(k): return {"id": k, "name": k, "text": can[k]}), can.keys())
	if y == "2014" and sub == "Draconic" and to == 1:
		ask.call("dragon", "Your dragon ancestor", 1, _dragons(), ["Red"])
	if cn == "Druid" and sub in LAND_SUBS and to == 3:
		var first: Array = LANDS[y].keys()
		ask.call("land", "Your circle's land" + ("" if y == "2014" else ", for now: again after each long rest"), 1, first.map(func(k): return {"id": k, "name": k, "text": "Always prepared: %s." % ", ".join(LANDS[y][k].reduce(func(a, b): return a + b, []))}), first)
	if y == "2014" and cn == "Warlock" and to == 3:
		ask.call("pact", "Your pact boon", 1, _listed(data(y).pacts, data(y).pacts.keys()), data(y).pacts.keys())
	for o in [["Warlock", "invocations", "Eldritch invocations"], ["Sorcerer", "metamagic", "Metamagic options"]]:
		if cn != o[0]:
			continue
		var by: int = metamagic_by(y, to) if cn == "Sorcerer" else str(LevelUp.data(y).classes.Warlock.levels[to].get("extra", {}).get("Eldritch Invocations", 0)).to_int()
		var all: Dictionary = data(y)[o[1]]
		var n: int = by - ch.features.filter(func(f): return all.has(str(f.name).get_slice(" (", 0))).size()
		var beside: Array = U.ag(U.dg(U.dg(ch, "made") if rec.is_empty() else rec, "picks"), o[1])
		var free := all.keys().filter(func(k): return _may_take(ch, y, k, str(all[k]), to, beside))
		if n > 0 and free.size():
			var gone: String = gave_up.call(o[1])
			ask.call(o[1], o[2], n, _listed(all, free), free.filter(func(k): return not _has_option(ch, k) and k != gone) + free.filter(func(k): return k == gone))
	if cn == "Bard" and sub.contains("Lore") and to == 3:
		var had: Array = subs.call("proficiency")
		ask.call("skills", "Three more skills", 3, skills.call(func(s): return not s in had), _pick_skills(GOOD_SKILLS, 3, [], cl.skills.best, had))
	if cn == "Barbarian" and y == "2024" and to == 3:  # Primal Knowledge: "another skill of your choice from the skill list"
		var had: Array = subs.call("proficiency")
		ask.call("skills", "Primal Knowledge: one more skill", 1, skills.call(func(s): return s in cl.skills.from and not s in had), _pick_skills(cl.skills.from, 1, [], cl.skills.best, had))
	if sub == "Draconic Sorcery" and to == 6:
		var types := ["fire", "cold", "lightning", "acid", "poison"]
		var got: Array = subs.call("resistance")  # (a red dragonborn resists fire already)
		ask.call("affinity", "Elemental Affinity: you resist it", 1, types.map(func(k): return {"id": k, "name": k.capitalize(), "text": ""}), types.filter(func(k): return not k in got) + types)
	# The languages a class brings: 2024's Thieves' Cant ("one other language") and Deft Explorer (two); 2014's
	# Favored Enemy, "one language of your choice that is spoken by your favored enemies, if they speak one at all".
	var tn: int = {"2024 Rogue 1": 1, "2024 Ranger 2": 2, "2014 Ranger 1": 1, "2014 Ranger 6": 1, "2014 Ranger 14": 1}.get("%s %s %d" % [y, cn, to], 0)
	if tn > 0:
		var known: Array = subs.call("language") + (["thieves-cant"] if cn == "Rogue" else [])
		var l: Array = (LANGUAGES[y] + RARE[y]).filter(func(k): return not k in known).map(func(k): return {"id": k, "name": Rules.tongue(k), "text": ""})
		if y == "2014":
			l.append({"id": "none", "name": "None", "text": "Your favored enemies speak no language."})
		ask.call("tongues", "A language your favored enemies speak" if y == "2014" else ("One more language" if tn == 1 else "Two more languages"), tn, l, l.map(func(e): return e.id))
	# A subclass taken late: its own choices at the levels missed, once each (a Hunter's and a dragon's: hunter_due).
	for l in range(int(rec.get("sub_since", to)), to):
		var plain := asks(ch, ci, l, "-").map(func(a): return a.key) + ["hunter", "dragon"] + out.map(func(a): return a.key)
		out += asks(ch, ci, l, sub if sub != "" else "-").filter(func(a): return not a.key in plain)
	# 2014's Lore bard, level 3: "choose two of your skill proficiencies", and the college's three skills with it. Expertise may
	# go on one of those three (the owner, 2027-01-02), so they're asked first; one let go isn't offered, and its Expertise goes.
	var twice := out.filter(func(a): return a.key == "expertise")
	var three := out.filter(func(a): return a.key == "skills")
	if y == "2014" and twice.size() and three.size():
		var can: Array = twice[0].from.map(func(e): return e.id) + _picked(U.dg(ch, "made"), rec, three[0])
		twice[0].from = skills.call(func(s): return s in can)
		twice[0].n = mini(x, twice[0].from.size())
		out.erase(twice[0])
		out.insert(out.find(three[0]) + 1, twice[0])
	_inside(ch, y, cn, rec, out, ask)
	return out.filter(func(a): return int(a.n) > 0)

static func _asker(out: Array, cn: String) -> Callable:
	return func(key: String, title: String, n: int, from: Array, pick: Array) -> void:
		var ids: Array = from.map(func(e): return e.id)
		out.append({"key": key, "title": title, "n": mini(n, from.size()), "from": from, "pick": pick.filter(func(x): return x in ids).slice(0, n), "cn": cn})

# Only the choices inside one option (core/swap_option.gd), with the picks made in them so far. but: the
# cantrip or the feat the same option was for, when it's taken again for something else.
static func inside(ch: Dictionary, cn: String, key: String, id: String, picks: Dictionary, but := "") -> Array:
	var out := [{"key": key, "n": 1, "from": [{"id": id}], "pick": [id]}]
	_inside(ch, _year(ch), cn, {"picks": picks, "but": but}, out, _asker(out, cn))
	return out.slice(1).filter(func(a): return int(a.n) > 0)

static func _listed(all: Dictionary, names: Array) -> Array:
	var by_name := names.duplicate()
	by_name.sort()
	return by_name.map(func(k): return {"id": k, "name": k, "text": str(all[k])})

# An option of the sheet's by its name: "Agonizing Blast" is there as "Agonizing Blast (Chill Touch)" too.
static func _has_option(ch: Dictionary, id: String) -> bool:
	return U.ag(ch, "features").any(func(f): return str(f.name) == id or str(f.name).begins_with(id + " ("))

# Whether an option can be learned at this level of its class: not one there already (2024's repeatable ones
# again, for something else), and what it asks for is on the sheet, or picked beside it.
static func _may_take(ch: Dictionary, y: String, id: String, text: String, lv: int, beside: Array) -> bool:
	var need := Invoke.needs(text)
	if lv < int(need.level) or not need.after.all(func(n): return _has_option(ch, n) or n in beside):
		return false
	var there := _has_option(ch, id)
	if there and not Invoke.again(y, id):
		return false
	if need.cantrip == "" or (not there and _cantrips(ch, "").is_empty()):  # a plan's levels have no spells on
		return true
	return _for_cantrips(ch, y, id).size() > 0

# The cantrips of the warlock's: all, or the ones that deal damage ("damage"), by an attack roll ("attack").
static func _cantrips(ch: Dictionary, kind: String) -> Array:
	return U.ag(ch, "spells").filter(func(x): return x.get("source") == "Warlock" and int(U.num(x.get("level"))) == 0 and (kind == "" or x.get("damage") is Dictionary) and (kind != "attack" or x.get("attack") != null))

# The ones an invocation can be for, without those it's for already. 2014's are for Eldritch Blast.
static func _for_cantrips(ch: Dictionary, y: String, id: String) -> Array:
	var out := _cantrips(ch, "attack" if id == "Repelling Blast" else "damage")
	if id == "Eldritch Spear":
		out = out.filter(func(x): return U.num(U.dg(x, "range").get("feet")) >= 10)
	var names: Array = out.map(func(x): return str(x.name)).filter(func(n): return (y == "2024" or n == "Eldritch Blast") and not ch.features.any(func(f): return str(f.name).get_slice(" (", 0) == id and f.get("of", "") == n))
	# Eldritch Blast first, then the warlock list's, then a Book of Shadows' from another class.
	var rank := func(n: String) -> int: return 0 if n == "Eldritch Blast" else (1 if "Warlock" in SrdSpells.find(n, y).get("classes", []) else 2)
	names.sort_custom(func(a, b): return rank.call(a) < rank.call(b) or (rank.call(a) == rank.call(b) and a < b))
	return names

# The choices inside what's picked above (or inside the app's pick, until the player has one).
static func _inside(ch: Dictionary, y: String, cn: String, rec: Dictionary, out: Array, ask: Callable) -> void:
	var c := U.dg(ch, "made")
	var on := []
	for a in out:
		if a.key in ["style", "pact", "invocations"]:
			on += _picked(c, rec, a)
	var there := (U.ag(ch, "spells") + U.ag(rec, "spells")).map(func(x): return str(x.name))
	var spells := func(lv: int, list: String, ritual: bool) -> Array:
		var es: Array = SrdSpells.data().get(y, {}).values().filter(func(e): return int(e.get("level", 0)) == lv and (list == "" or list in e.get("classes", [])) and (not ritual or e.get("ritual", false)) and not str(e.name) in there)
		es.sort_custom(func(a, b): return str(a.name) < str(b.name))
		return es.map(func(e): return {"id": str(e.name), "name": str(e.name), "text": "%s. %s" % [", ".join(e.get("classes", [])), _start(str(e.get("description", "")))]})
	if "Pact of the Tome" in on:
		var mine: Array = U.ag(c, "cantrips").filter(func(n): return not "Warlock" in SrdSpells.find(str(n), y).get("classes", []))
		ask.call("tome", "Your Book of Shadows: three cantrips of any class", 3, spells.call(0, "", false), mine + ["Guidance", "Light", "Shocking Grasp", "Message", "Acid Splash", "Mending", "Fire Bolt"])
	if ("Pact of the Tome" in on and y == "2024") or "Book of Ancient Secrets" in on:
		ask.call("tome_rituals", "Your Book of Shadows: two rituals of any class", 2, spells.call(1, "", true), ["Find Familiar", "Detect Magic", "Comprehend Languages", "Identify"])
	for w in [["Blessed Warrior", "Cleric", "Sacred Flame"], ["Druidic Warrior", "Druid", "Starry Wisp"]]:
		if w[0] in on:
			ask.call("warrior", "%s: two %s cantrips" % [w[0], w[1]], 2, spells.call(0, w[1], false), ["Guidance", w[2]])
	for id in Invoke.FOR_A_CANTRIP:
		var names := _for_cantrips(ch, y, id) if id in on else []
		if names.size() > 1:
			names = names.filter(func(n): return n != str(rec.get("but", "")))
			ask.call(Invoke.FOR_A_CANTRIP[id], id + ": for which cantrip?", 1, names.map(func(n): return {"id": n, "name": n, "text": ""}), names)
	if "Lessons of the First Ones" in on:
		var feats := []
		var got: Array = ch.features + U.ag(rec, "features")  # with the feat this same level brings
		for f in LevelUp.data(y).get("feats", []):
			if str(f.get("type", "")) == "origin":
				for n in (["Magic Initiate (Cleric)", "Magic Initiate (Druid)", "Magic Initiate (Wizard)"] if f.name == "Magic Initiate" else [str(f.name)]):
					if n != str(rec.get("but", "")) and not got.any(func(g): return g.name == n and (n != "Skilled" or g.get("source") == "Lessons of the First Ones")):
						feats.append({"id": n, "name": n, "text": str(f.text)})
		ask.call("lessons", "Lessons of the First Ones: an origin feat", 1, feats, ["Alert", "Skilled", "Savage Attacker"] + feats.map(func(e): return e.id))
		if "Skilled" in _picked(c, rec, out[-1]):
			var had := _trained(ch, rec)
			ask.call("lesson_skills", "Skilled: skills or tools", 3, _skills_or_tools(had), _pick_skills(GOOD_SKILLS, 3, [], classes(y)[cn].skills.best, had))

# A spell's first words, for a list to pick from.
static func _start(text: String) -> String:
	var s := FillIn.plain_text(text).replace("\n", " ")
	return s if s.length() <= 220 else s.substr(0, 220).rstrip(" ,.;:") + "…"

static func _has_style(ch: Dictionary, name: String) -> bool:
	return U.ag(ch, "features").any(func(f): return f.name == name and f.get("source") == "Fighting Style")

# What's chosen for one of those: the level's own picks (rec.picks, or the maker's for level 1) where the
# rules allow them, and the app's for the rest.
static func _picked(c: Dictionary, rec: Dictionary, a: Dictionary) -> Array:
	var ids: Array = a.from.map(func(e): return e.id)
	var out := []
	for x in U.ag(U.dg(c if rec.is_empty() else rec, "picks"), a.key) + a.pick + ids:
		if x in ids and not x in out and out.size() < int(a.n):
			out.append(x)
	return out

# got: every choice of this level's, {key: ids} (an invocation's cantrip is one of its own).
static func _choose(ch: Dictionary, rec: Dictionary, a: Dictionary, ids: Array, got := {}) -> void:
	for id in ids:
		var text := ""
		for e in a.from:
			if e.id == id:
				text = str(e.text)
		match str(a.key):
			"expertise":
				_put(ch, rec, "modifiers", {"type": "expertise", "subType": id}, "Expertise")
			"skills":
				_put(ch, rec, "modifiers", {"type": "proficiency", "subType": id}, "Primal Knowledge" if a.cn == "Barbarian" else "Bonus Proficiencies")
			"tongues":
				if id != "none":
					_put(ch, rec, "modifiers", {"type": "language", "subType": id}, {"Rogue": "Thieves' Cant", "Ranger": "Deft Explorer" if _year(ch) == "2024" else "Favored Enemy"}.get(a.cn, a.cn))
			"affinity":
				_put(ch, rec, "modifiers", {"type": "resistance", "subType": id}, "Elemental Affinity")
			"style":
				_style(ch, rec, id, text)
			"order":
				var cn: String = "Cleric" if ORDERS.Cleric.has(id) else "Druid"
				_put(ch, rec, "features", {"name": "%s: %s" % [ORDER_NAME[cn], id]}, "%s 1" % cn, text)
				for s in {"Protector": ["martial-weapons", "heavy-armor"], "Warden": ["martial-weapons", "medium-armor"]}.get(id, []):
					_put(ch, rec, "modifiers", {"type": "proficiency", "subType": s}, id)
				for s in {"Thaumaturge": ["arcana", "religion"], "Magician": ["arcana", "nature"]}.get(id, []):
					_put(ch, rec, "modifiers", {"type": "bonus", "subType": s, "value": 0, "ability": "wis", "least": 1}, id)
			"blessed":
				var druid: bool = str(a.from[0].name) == "Primal Strike"  # both classes have a Potent Spellcasting
				_put(ch, rec, "features", {"name": "%s: %s" % ["Elemental Fury" if druid else "Blessed Strikes", id]}, "Druid 7" if druid else "Cleric 7", text)
			"metamagic":
				_put(ch, rec, "features", {"name": id, "kind": "option"}, "Metamagic", text)
			"hunter":
				_put(ch, rec, "features", {"name": id, "kind": "option"}, "Hunter", text)
				if id == "Steel Will":
					_put(ch, rec, "modifiers", {"type": "advantage", "subType": "saving-throws", "restriction": "against being frightened"}, id)
			"dragon":  # core/class_play.gd affinity reads it
				_put(ch, rec, "features", {"name": "Dragon Ancestor: %s" % id, "kind": "option"}, "Dragon Ancestor", text)
			"land":
				_put(ch, rec, "features", {"name": "Circle Land: %s" % id, "kind": "option"}, "Circle of the Land", text)
			"pact":
				_put(ch, rec, "features", {"name": id, "kind": "option"}, "Pact Boon", text)
				_invoked(ch, rec, id, "")
			"invocations":
				var of := ""
				if Invoke.FOR_A_CANTRIP.has(id):
					var can := _for_cantrips(ch, _year(ch), id)
					of = str((U.ag(got, Invoke.FOR_A_CANTRIP[id]) + can + ["Eldritch Blast"])[0])
				var f := {"name": id, "kind": "option"}
				if of != "":
					f["of"] = of
				if _has_option(ch, id):  # learned again, for something else
					f.name = "%s (%s)" % [id, of if of != "" else str((U.ag(got, "lessons") + ["again"])[0])]
				_put(ch, rec, "features", f, "Eldritch Invocations", text if of == "" or _year(ch) == "2014" else "For %s.\n%s" % [of, text])
				_invoked(ch, rec, id, of)
			"tome", "warrior":
				_sub_spell(ch, rec, id, a.cn, {"of": "Pact of the Tome"} if a.key == "tome" else {})
			"tome_rituals":
				if _year(ch) == "2024":
					_sub_spell(ch, rec, id, a.cn, {"of": "Pact of the Tome"})
				else:  # Book of Ancient Secrets: "You can't cast the spells except as rituals"
					var x := _class_spell(SrdSpells.find(id, "2014"), a.cn)
					x.merge({"source": "Book of Ancient Secrets", "apart": true, "usesSlot": false, "castingTime": str(x.castingTime) + " + 10 minutes",
						"description": "Book of Ancient Secrets: only as a ritual, so it takes 10 minutes longer and no slot.\n\n" + str(x.get("description", ""))}, true)
					_put(ch, rec, "spells", x, "Book of Ancient Secrets")
			"lessons":
				_origin_feat(ch, id, "Lessons of the First Ones", classes(_year(ch))[a.cn], rec)
			"lesson_skills":
				_put(ch, rec, "modifiers", {"type": "proficiency", "subType": id}, "Lessons of the First Ones")

# A class's uses as this character's counters. Channel Divinity from two classes: 2014, one counter,
# the larger number ("getting the feature again doesn't give you an additional use of it", SRD 5.1);
# 2024, "this class's Channel Divinity" is a counter of its own (SRD 5.2).
# sub: its subclass, the one just picked too.
static func _uses_here(ch: Dictionary, y: String, cn: String, lv: int, sub: String) -> Array:
	var out := class_uses(y, cn, lv) + sub_uses(y, sub, lv)
	for r in out:
		if r.name != "Channel Divinity":
			continue
		for o in U.ag(ch, "classes"):
			if str(o.name) == cn or not str(o.name) in ["Cleric", "Paladin"] or int(o.level) < 1:
				continue
			if y == "2014":
				for r2 in class_uses(y, str(o.name), int(o.level)):
					if r2.name == r.name:
						r.max = maxi(int(r.max), int(r2.max))
			elif U.ag(ch, "resources").any(func(e): return e.name == r.name and str(e.get("source", "")) == str(o.name)):
				r.name = Multi.own_use(r.name, cn)
	return out

# The class's own always-prepared spells (a 2024 paladin's Divine Smite), some free once a long rest.
static func _class_spells(ch: Dictionary, rec: Dictionary, y: String, cn: String, lv: int) -> void:
	for r in U.ag(U.dg(data(y), "class_spells"), cn):
		if int(r.level) == lv:
			_sub_spell(ch, rec, str(r.name), cn, {"uses": {"max": int(r.free), "used": 0, "reset": "long"}} if int(r.free) > 0 else {})

# The subclass's always-prepared spells, all those up to this level the first time.
static func _sub_spells(ch: Dictionary, rec: Dictionary, y: String, cn: String, sub: String, lv: int) -> void:
	var ss: Dictionary = data(y).get("sub_spells", {}).get(sub, {}).get("at", {})
	if ss.is_empty() and sub != "":
		ss = U.dg(Book.subclass_of(ch, y, cn, sub), "spells")
	if cn == "Druid" and sub in LAND_SUBS:
		ss = land_at(y, land(ch, rec))
	for at in ss:
		if int(at) == lv:
			for s in ss[at]:
				_sub_spell(ch, rec, str(s), cn)

# A Circle of the Land druid's lands and their spells at druid levels 3, 5, 7 and 9 (SRD 5.1 page 22; SRD 5.2 page 46, with
# the damage Nature's Ward resists), the one the app picks first.
const LAND_SUBS := ["Land", "Circle of the Land"]
const LANDS := {
	"2014": {"Forest": [["Barkskin", "Spider Climb"], ["Call Lightning", "Plant Growth"], ["Divination", "Freedom of Movement"], ["Commune with Nature", "Tree Stride"]],
		"Arctic": [["Hold Person", "Spike Growth"], ["Sleet Storm", "Slow"], ["Freedom of Movement", "Ice Storm"], ["Commune with Nature", "Cone of Cold"]],
		"Coast": [["Mirror Image", "Misty Step"], ["Water Breathing", "Water Walk"], ["Control Water", "Freedom of Movement"], ["Conjure Elemental", "Scrying"]],
		"Desert": [["Blur", "Silence"], ["Create Food and Water", "Protection from Energy"], ["Blight", "Hallucinatory Terrain"], ["Insect Plague", "Wall of Stone"]],
		"Grassland": [["Invisibility", "Pass without Trace"], ["Daylight", "Haste"], ["Divination", "Freedom of Movement"], ["Dream", "Insect Plague"]],
		"Mountain": [["Spider Climb", "Spike Growth"], ["Lightning Bolt", "Meld into Stone"], ["Stone Shape", "Stoneskin"], ["Passwall", "Wall of Stone"]],
		"Swamp": [["Acid Arrow", "Darkness"], ["Water Walk", "Stinking Cloud"], ["Freedom of Movement", "Locate Creature"], ["Insect Plague", "Scrying"]]},
	"2024": {"Temperate": [["Misty Step", "Shocking Grasp", "Sleep"], ["Lightning Bolt"], ["Freedom of Movement"], ["Tree Stride"]],
		"Arid": [["Blur", "Burning Hands", "Fire Bolt"], ["Fireball"], ["Blight"], ["Wall of Stone"]],
		"Polar": [["Fog Cloud", "Hold Person", "Ray of Frost"], ["Sleet Storm"], ["Ice Storm"], ["Cone of Cold"]],
		"Tropical": [["Acid Splash", "Ray of Sickness", "Web"], ["Stinking Cloud"], ["Polymorph"], ["Insect Plague"]]}}
const LAND_WARD := {"Arid": "fire", "Polar": "cold", "Temperate": "lightning", "Tropical": "poison"}

static func land_at(y: String, name: String) -> Dictionary:
	var l: Array = LANDS[y].get(name, LANDS[y].values()[0])
	return {"3": l[0], "5": l[1], "7": l[2], "9": l[3]}

# The druid's land: the last one a 2024 druid chose after a long rest, the one picked at level 3, or (made before it was
# asked) the app's. rec: the level-up under way.
static func land(ch: Dictionary, rec := {}) -> String:
	var now := str(U.dg(ch, "state").get("land", ""))
	if LANDS[_year(ch)].has(now):
		return now
	for f in U.ag(ch, "features") + U.ag(rec, "features"):
		if str(f.get("name", "")).begins_with("Circle Land: "):
			return str(f.name).trim_prefix("Circle Land: ")
	return LANDS[_year(ch)].keys()[0]

# The class (its index) of a 2024 Land druid made here, whose land can change now: "Whenever you finish a Long Rest, choose
# one type of land". -1 for others: D&D Beyond sends its own land's spells.
static func land_class(ch: Dictionary) -> int:
	for ci in U.ag(ch, "classes").size():
		var cls: Dictionary = ch.classes[ci]
		if ch.get("made") is Dictionary and _year(ch) == "2024" and str(cls.get("name", "")) == "Druid" and _sub_of(cls) in LAND_SUBS and int(U.num(cls.get("level"))) >= 3:
			return ci
	return -1

# Another land: the old one's spells off (a spell the druid had picked is that again), the new one's on, each with the level
# it came with, and Nature's Ward's resistance.
static func change_land(ch: Dictionary, to: String) -> void:
	var ci := land_class(ch)
	if ci < 0 or not LANDS["2024"].has(to) or to == land(ch):
		return
	var was: Array = land_at("2024", land(ch)).values().reduce(func(a, b): return a + b, [])
	for sp in ch.spells.duplicate():
		if not (str(sp.name) in was) or not sp.get("alwaysPrepared", false) or str(U.dg(sp, "readyBy").get("from", sp.get("source", ""))) != "Druid":
			continue  # (one the druid picked, made ready by their species: not the land's)
		if sp.get("usesBy") is Dictionary:  # a species' spell too: that, on its own, from here on
			if sp.get("readyBy") is Dictionary:
				sp["readyBy"] = {"id": sp.usesBy.id, "prepared": sp.readyBy.get("prepared", false), "from": sp.usesBy.from}
			else:
				sp.merge({"source": sp.usesBy.from, "ability": sp.usesBy.ability}, true)
				if str(sp.usesBy.id) != "":
					sp["levelUp"] = str(sp.usesBy.id)
				else:
					sp.erase("levelUp")
			sp.erase("usesBy")
		elif sp.get("readyBy") is Dictionary:
			sp.alwaysPrepared = false
			sp.prepared = sp.readyBy.prepared
			sp.uses = null
			sp.erase("readyBy")
		else:
			ch.spells.erase(sp)
	ch.get_or_add("state", {})["land"] = to
	var by := {}
	for r in U.ag(ch, "levelUps"):
		if str(r.get("class", "")) == "Druid":
			by[int(U.num(r.get("to", 0)))] = str(r.get("id", ""))
	for lv in range(3, int(ch.classes[ci].level) + 1):
		var rec := {"id": by[lv]} if by.has(lv) else {}
		_sub_spells(ch, rec, "2024", "Druid", _sub_of(ch.classes[ci]), lv)
		ch.spells.append_array(U.ag(rec, "spells"))
		for sp in ch.spells:
			if str(sp.name) in land_at("2024", to).get(str(lv), []) and not sp.get("apart", false):
				_land_first(ch, sp, str(rec.get("id", "")))
	for m in U.ag(ch, "modifiers"):
		if str(m.get("type", "")) == "resistance" and str(m.get("source", m.get("from", ""))) == "Nature's Ward":
			m.subType = LAND_WARD[to]

# A land's spell that's on the sheet as their species' own (or a feat's), from a later level than the land's (id: its
# level-up): the land's again, with the free casting on it (`usesBy`), so − takes back only that.
static func _land_first(ch: Dictionary, sp: Dictionary, id: String) -> void:
	var by = sp.get("readyBy")
	var its := str(by.id) if by is Dictionary else str(sp.get("levelUp", ""))
	var order := [""] + U.ag(ch, "levelUps").map(func(r): return str(r.get("id", "")))
	if not sp.get("alwaysPrepared", false) or sp.get("uses") == null or sp.has("usesBy") or order.find(its) <= order.find(id):
		return
	sp["usesBy"] = {"id": its, "from": str(by.from if by is Dictionary else sp.get("source", "")), "ability": sp.get("ability")}
	if by is Dictionary:
		sp["readyBy"] = {"id": id, "prepared": by.get("prepared", false), "from": "Druid"}
		return
	sp.merge({"source": "Druid", "ability": "wis", "levelUp": id}, true)
	if id == "":
		sp.erase("levelUp")

static func _sub_spell(ch: Dictionary, rec: Dictionary, name: String, cn: String, more := {}) -> void:
	var e := SrdSpells.find(name, _year(ch))
	if e.is_empty():
		return
	var x := _class_spell(e, cn)
	x.merge(more, true)
	_give_spell(ch, rec, x, cn)

# A spell of the free rules as a class's own on a sheet, always ready.
static func _class_spell(e: Dictionary, cn: String) -> Dictionary:
	var x := e.duplicate(true)
	x.erase("classes")
	x.erase("edition")
	x.merge({"source": cn, "ability": str(SpellList.ABILITY.get(cn, "wis")), "alwaysPrepared": true, "prepared": true, "usesSlot": int(e.get("level", 0)) > 0, "uses": null}, true)
	return x

# A spell that's always ready from now on. One the class had picked already is that spell, made ready
# (its place is free again), not a second row; `readyBy` is the level-up it came with (shrink). Always ready already (a
# circle's Misty Step, then a High Elf's own): the free casting comes on it, `usesBy` whose (2026-12-27: it was lost).
static func _give_spell(ch: Dictionary, rec: Dictionary, x: Dictionary, source: String) -> void:
	for old in ch.spells:
		if old.name == x.name and not old.get("apart", false):
			if not old.get("alwaysPrepared", false):
				old["readyBy"] = {"id": str(rec.get("id", "")), "prepared": old.get("prepared", false), "from": source}
				old["alwaysPrepared"] = true
				old["prepared"] = true
				old["uses"] = x.uses
			elif x.get("uses") != null and old.get("uses") == null:
				old["uses"] = x.uses
				old["usesBy"] = {"id": str(rec.get("id", "")), "from": source, "ability": x.get("ability")}
			return
	_put(ch, rec, "spells", x, source)

static func _style(ch: Dictionary, rec: Dictionary, name: String, text: String) -> void:
	_put(ch, rec, "features", {"name": name, "kind": "option"}, "Fighting Style", text)
	if name == "Archery":
		_put(ch, rec, "modifiers", {"type": "bonus", "subType": "ranged-weapon-attacks", "value": 2}, "Archery")
	elif name == "Defense":
		_put(ch, rec, "modifiers", {"type": "bonus", "subType": "armored-armor-class", "value": 1}, "Defense")

# The style a class brings: the one picked for the character, unless another class brought it already
# ("You can't take a Fighting Style option more than once", SRD 5.1) or this class hasn't got it.
static func _style_pick(ch: Dictionary, cn: String) -> String:
	var want := str(U.dg(ch, "made").get("style", ""))
	if styles_for(_year(ch), cn).has(want) and not _has_style(ch, want):
		return want
	return _second_style(ch, cn)

# Another style (a Champion's second: 2014 at 10, 2024 at 7; a second class's): Defense, or with that
# one already, what suits the weapon in hand (the 2024 free rules have no Dueling). but: one just given up.
static func _second_style(ch: Dictionary, cn: String, but := "") -> String:
	var all := styles_for(_year(ch), cn)
	var fit := "Dueling"
	for it in ch["items"]:
		if it.get("weapon") is Dictionary:
			if "Two-Handed" in U.ag(it.weapon, "properties"):
				fit = "Great Weapon Fighting"
			break
	for s in ["Defense", fit, "Archery"] + all.keys():
		if all.has(s) and s != but and not _has_style(ch, s):
			return s
	return "Defense"

# How many Metamagic options a sorcerer has at a level. SRD 5.1: two at 3, another at 10 and at 17.
# SRD 5.2: two at 2, two more at 10 and at 17.
static func metamagic_by(year: String, lv: int) -> int:
	if year == "2024":
		return 6 if lv >= 17 else (4 if lv >= 10 else (2 if lv >= 2 else 0))
	return 4 if lv >= 17 else (3 if lv >= 10 else (2 if lv >= 3 else 0))

# A class's spellcasting at its level, from the first it has any (a 2014 paladin's second).
static func casting(ch: Dictionary, ci: int) -> void:
	var cls: Dictionary = ch.classes[ci]
	var lv := int(cls.level)
	var srd: Dictionary = LevelUp.srd_class(ch, str(cls.name))
	var kind := str(srd.get("caster", ""))
	if kind == "":
		return
	var row: Dictionary = srd.levels[lv] if srd.levels[lv] is Dictionary else {}
	var slots: Array = row.get("slots", [])
	if not slots.any(func(x): return int(x) > 0) and int(row.get("cantrips", 0)) == 0:
		cls.spellcasting = null
		return
	cls.spellcasting = {"ability": str(SpellList.ABILITY.get(str(cls.name), "int")), "pact": kind == "pact", "slotRow": slots.duplicate(),
		"multiclassDivisor": 1 if kind in ["full", "pact"] else 2, "multiclassRoundUp": kind == "half" and _year(ch) == "2024"}

static func _first_spells(ch: Dictionary) -> void:
	var s = LevelUp.slots_for(ch)
	if s is Dictionary and str(LevelUp.data(str(ch.meta.rules)).classes[str(ch.classes[0].name)].get("caster", "")) != "":
		LevelUp._set_slots(ch, s)
	fill_spells(ch)

# The class's open places filled from its picks (data/srd_origins.json), the highest level it can cast
# first (the player's own picks before those), then from its whole list.
static func fill_spells(ch: Dictionary) -> void:
	for guard in 80:
		var now := Rules.compute(ch)
		var o := SpellList.open(ch, now)
		if not o.any(func(e): return _fill_one(ch, e, now)):
			return

# A Lore bard's two spells of other classes, the app's picks: stop a spell, and hit a crowd (bards have neither).
const SECRETS := ["Counterspell", "Fireball", "Revivify", "Spirit Guardians"]

# One of a class's open places filled ({name, cantrips, spells}: core/spell_list.gd open): false when
# there's nothing left on its list to pick.
static func _fill_one(ch: Dictionary, o: Dictionary, now: Dictionary) -> bool:
	var y := _year(ch)
	var cn: String = o.name
	var cl: Dictionary = classes(y).get(cn, {})
	var who := SpellList.caster(ch, cn, now)
	var top := int(who.max_level)
	var mine := SpellList.have(ch, cn)
	# 2024's Evocation Savant: its places are for evocation spells, so that many of the book's are.
	var evo: bool = int(who.savant) > U.ag(ch, "spells").filter(func(x): return str(x.get("source", "")) == cn and int(U.num(x.get("level"))) > 0 and str(x.get("school", "")).to_lower() == "evocation").size()
	if int(o.cantrips) + int(o.spells) == 0:  # a Lore bard's two of any class
		for n in U.ag(U.dg(ch, "made"), "spells") + SECRETS:
			var e2 := SrdSpells.find(str(n), y)
			if SpellList.secret_ok(e2, o.secrets, top) and not cn in e2.get("classes", []) and not ch.spells.any(func(x): return x.name == e2.name):
				return SpellList.add(ch, cn, str(e2.name), "free", now).ok
		return false
	var want := ""
	var kind := "cantrips" if int(o.cantrips) > 0 else "spells"
	var best := -1
	for list in [U.ag(U.dg(ch, "made"), kind), cl.get(kind, []), _class_list(y, cn, kind == "cantrips")]:
		for n in list:
			var e := SrdSpells.find(str(n), y)
			var lv := int(e.get("level", 0))
			if e.is_empty() or mine.has(str(e.name).to_lower()) or not SpellList.on_list(who, e) or lv > top or (kind == "cantrips") != (lv == 0):
				continue
			if evo and lv > 0 and str(e.get("school", "")).to_lower() != "evocation":
				continue
			if ch.spells.any(func(x): return x.name == e.name):  # a species' or feat's own, or another class's
				continue
			if lv > best:
				best = lv
				want = str(e.name)
		if want != "":
			break
	return want != "" and SpellList.add(ch, cn, want, "free", now).ok

# Every free spell on a class's list, by name: for the places its picks leave open.
static func _class_list(y: String, cn: String, cantrips: bool) -> Array:
	var book: Dictionary = SrdSpells.data().get(y, {})
	return book.values().filter(func(e): return cn in e.get("classes", []) and (int(e.get("level", 0)) == 0) == cantrips).map(func(e): return str(e.name))

# ---------- levels above the first ----------

# One level more, by core/level_up.gd as the player's own would be: the average hit points, and what the
# step says (choice_of). The level-up's record, or {} when that class can't go up.
static func level(ch: Dictionary, step := {}, spells := true) -> Dictionary:
	var cn := str(step.get("class", ch.classes[0].name))
	var ci := Multi.names(ch).find(cn)
	var p := LevelUp.plan(ch, ci) if ci >= 0 else LevelUp.plan(Multi.joined(ch, cn), ch.classes.size())
	if not p.ok:
		return {}
	var rec := LevelUp.apply(ch, ci, choice_of(ch, p, step))
	if spells:
		fill_spells(ch)
	return rec

# A build's step i (its level i + 1) with the subclass of its class; past its end, its last class again.
static func step_of(b: Dictionary, i: int) -> Dictionary:
	var steps := U.ag(b, "levels")
	if steps.is_empty():
		return {}
	var out: Dictionary = (steps[i] as Dictionary).duplicate(true) if i < steps.size() else {"class": steps[-1]["class"]}
	out["sub"] = str(U.dg(b, "subs").get(str(out["class"]), ""))
	return out

# What core/level_up.gd's apply takes, from a step {class, sub, up: {str: 2}, feat, picks, skill, tool}. What
# it doesn't say is the app's pick: the free rules' subclass, and the class's best ability at an improvement.
static func choice_of(ch: Dictionary, p: Dictionary, step: Dictionary) -> Dictionary:
	var out := {"die": LevelUp.average(int(p.die)), "how": "avg", "text": "", "picks": U.dg(step, "picks").duplicate(true)}
	if p.joins:
		out.merge({"join": str(p["class"]), "skill": str(step.get("skill", "")), "tool": str(step.get("tool", ""))})
	if p.choose_sub.size():
		out["sub"] = str(step.get("sub", "")) if str(step.get("sub", "")) != "" else str(p.choose_sub[0].name)
	if p.asi != "":
		var up := U.dg(step, "up")
		var feat := str(step.get("feat", ""))
		if up.is_empty() and feat == "":
			out["up"] = improve(ch, classes(_year(ch)).get(str(p["class"]), classes(_year(ch))[str(ch.classes[0].name)]))
		else:
			var own := Rules.own_scores(ch)
			out["up"] = {}
			for a in up:  # 20 at most, by an Epic Boon 30 (2014: a manual's or tome's raised maximum too)
				var n := mini(int(up[a]), LevelUp.feat_cap(ch, feat, str(a)) - int(own[a]))
				if n > 0:
					out.up[Rules.FULL[a]] = n
			var plus := U.dg(feat_of(_year(ch), feat), "asi")
			if up.is_empty() and plus.size():  # its +1 not placed: where this class needs it most, as an improvement's
				for a in by_use(classes(_year(ch)).get(str(p["class"]), classes(_year(ch))[str(ch.classes[0].name)])):
					if (not (plus.get("from") is Array) or Rules.FULL[a] in plus.from) and int(own[a]) < LevelUp.feat_cap(ch, feat, str(a)):
						out.up[Rules.FULL[a]] = 1
						break
		if feat != "":
			out["why"] = feat
			out["feat"] = {"name": feat, "text": ""}
			var f := feat_of(_year(ch), feat)
			if f.size():
				out.feat = {"name": feat if str(f.name) == "Magic Initiate" else str(f.name), "text": str(f.text)}
	return out

# +2 where this class needs it most: its best ability up to 20 (or its 2014 book cap), then the next (odd scores: +1 and +1).
static func improve(ch: Dictionary, cl: Dictionary) -> Dictionary:
	var ab := Rules.own_scores(ch)
	var up := {}
	var left := 2
	for a in by_use(cl):
		var room := LevelUp.feat_cap(ch, "", str(a)) - int(ab[a])
		if left > 0 and room > 0:
			if left == 2 and int(ab[a]) % 2 == 1:
				for b in by_use(cl).slice(0, 3):
					if b != a and int(ab[b]) % 2 == 1 and int(ab[b]) < LevelUp.feat_cap(ch, "", str(b)):
						return {Rules.FULL[a]: 1, Rules.FULL[b]: 1}
			var n := mini(left, room)
			up[Rules.FULL[a]] = n
			left -= n
	return up

# core/level_up.gd's apply, for a character made here (or a class taken here): what this level adds
# beside the features' texts. Before the record goes on, so − takes it back too.
static func grow(ch: Dictionary, rec: Dictionary) -> void:
	var ci := LevelUp._class_at(ch, str(rec["class"]), int(rec.from))
	if ci < 0:
		return
	var was: Dictionary = ch.classes[ci]
	var now := ch.duplicate()  # the class one level up, for what follows the level; the rest is the same
	var cls := was.duplicate()
	cls.level = int(rec.to)
	now.classes = ch.classes.duplicate()
	now.classes[ci] = cls
	for k in ["features", "modifiers", "resources", "spells"]:  # an imported character may lack one
		if not (now.get(k) is Array):
			now[k] = []
			ch[k] = now[k]
	_grown(now, rec, int(rec.total), ci)
	was.spellcasting = cls.spellcasting

# core/level_up.gd's undo, for a character made here (or a class taken here): the spellcasting and the
# rests its uses come back on, as they are at the level it's at again.
static func shrink(ch: Dictionary) -> void:
	var made: bool = ch.get("made") is Dictionary
	if land_class(ch) < 0:  # no circle any more: the land chosen after a rest goes with it, and level 3 asks again
		U.dg(ch, "state").erase("land")
	var still := U.ag(ch, "levelUps").map(func(x): return str(x.get("id", "")))
	for sp in U.ag(ch, "spells"):
		var free = sp.get("usesBy")
		if free is Dictionary and str(free.id) != "" and not str(free.id) in still:
			sp.uses = null
			sp.erase("usesBy")
		var by = sp.get("readyBy")
		if by is Dictionary and str(by.id) != "" and not str(by.id) in still:
			sp.alwaysPrepared = false
			sp.prepared = by.prepared
			sp.uses = null
			sp.erase("readyBy")
	for ci in U.ag(ch, "classes").size():
		var cls: Dictionary = ch.classes[ci]
		if not (made or cls.get("joined", false)) or LevelUp.srd_class(ch, str(cls.name)).is_empty():
			continue
		casting(ch, ci)
		for r in class_uses(_year(ch), str(cls.name), int(cls.level)):
			for e in ch.resources:
				if e.name == r.name:
					e.reset = r.reset

# Expertise doubles a proficiency ("choose two of your skill proficiencies", both years). One whose skill has gone, with a
# species or an invocation given up, goes to another skill they're trained in: the app's pick, as for a level's own.
# What moved: [[from, to], …], ids.
static func keep_expertise(ch: Dictionary) -> Array:
	var all := U.ag(ch, "modifiers").filter(func(m): return str(m.get("type", "")) == "expertise")
	var prof := _trained(ch, {})
	var out := []
	for m in all:
		if str(m.get("source", "")) != "Expertise" or m.subType in prof:
			continue
		var cn := str(U.ag(ch, "classes")[0].get("name", ""))  # whose Expertise: the level's it came with
		for r in U.ag(ch, "levelUps"):
			if str(r.get("id", "")) == str(m.get("levelUp", "")):
				cn = str(r.get("class", ""))
		var cl: Dictionary = classes(_year(ch)).get(cn, {})
		var from: Array = SCHOLAR if cn == "Wizard" else Rules.SKILLS.map(func(s): return s[0])
		var to := _pick_skills(from.filter(func(s): return s in prof), 1, U.ag(U.dg(ch, "made"), "expertise"), cl.get("expertise", []) + U.ag(U.dg(cl, "skills"), "best"),
			all.map(func(e): return e.subType))
		if to.size():
			out.append([str(m.subType), str(to[0])])
			m.subType = to[0]
	return out

# That, in words: "Expertise: Perception → Stealth".
static func moved_text(moved: Array) -> String:
	return "Expertise: " + ", ".join(moved.map(func(x): return "%s → %s" % x.map(func(id): return Rules.tool_name(id) if not Rules.SKILLS.any(func(s): return s[0] == id) else Rules.SKILLS.filter(func(s): return s[0] == id)[0][2])))

# ---------- another species, on a character already made ----------

# Every name the species' own entries go by on the sheet: its own, and a trait's for what came of it.
static func _species_marks(ch: Dictionary) -> Array:
	var c: Dictionary = ch.made
	var out := [str(ch.identity.species)]
	for m in species_of(c).get("mods", []) + lineage_of(c).get("mods", []):
		if m.has("trait"):
			out.append(str(m.trait))
	if c.has("dragon"):
		out.append("Damage Resistance")
	var feat := _feat(c)
	if c.year != "2024" and U.dg(species_of(c), "pick").has("feat"):  # a book's species that gives one
		feat = str(c.get("feat", ""))
		out.append("Feat (level 1)")
	# Skilled's own go by the species' name; "Skilled" is what a level's go by, and those stay.
	if feat != "" and str(background_of(c).get("feat", "")) != feat and not (c.year == "2024" and feat == "Skilled"):
		out.append(feat)
	return out

# What the species brought comes off: features, bonuses, uses, spells. A spell of the class's that it
# made always ready is the class's pick again. The class, background, gear, notes and wounds stay.
static func species_off(ch: Dictionary) -> void:
	var marks := _species_marks(ch)
	var stays := func(e) -> bool: return not (str(e.get("source", "")) in marks or str(e.get("from", "")) in marks)
	ch.features = ch.features.filter(func(f): return stays.call(f) and str(f.get("kind", "")) != "species")
	for k in ["modifiers", "resources", "spells"]:
		ch[k] = ch[k].filter(stays)
	for sp in ch.spells:
		if sp.get("usesBy") is Dictionary and str(sp.usesBy.get("from", "")) in marks:
			sp.uses = null
			sp.erase("usesBy")
		if sp.get("readyBy") is Dictionary and str(sp.readyBy.get("from", "")) in marks:
			sp.alwaysPrepared = false
			sp.prepared = sp.readyBy.prepared
			sp.uses = null
			sp.erase("readyBy")

# The species changes: the old one's things off, the new one's on, for the level the character is now.
# to: {species, lineage?} of the free rules or the player's book, or {own_species: {name, size, speed, up,
# languages, spells, parts}} for one just read (core/species_op.gd).
static func change_species(ch: Dictionary, to: Dictionary) -> void:
	var was: Dictionary = ch.made
	var old_tongues: Array = species_of(was).get("languages", [])
	species_off(ch)
	var c := was.duplicate(true)
	for k in ["own_species", "lineage", "dragon", "up", "free_skills", "feat", "feat_up"]:
		if k != "up" or c.year != "2024":  # 2024's scores come from the background
			c.erase(k)
	c["languages"] = U.ag(was, "languages").filter(func(l): return not l in old_tongues)
	c.merge(to, true)
	if to.has("own_species"):
		c["species"] = str(to.own_species.name)
	if c.year == "2024" and str(background_of(was).get("feat", "")) == "Skilled":  # a book's: its three stay
		var n := int(U.dg(species_of(was), "pick").get("skill", 0))
		var three: Array = U.ag(was, "free_skills").slice(n, n + 3)
		var its := U.dg(species_of(c), "pick")  # the new species' own skill is one beside them
		c["free_skills"] = _pick_skills(U.ag(its, "skill_from") if its.has("skill_from") else GOOD_SKILLS, int(its.get("skill", 0)), U.ag(to, "free_skills"),
			classes(c.year)[c["class"]].skills.best, three + fixed_skills(c) + U.ag(was, "skills")) + three
	c = fill(c)
	c["skills"] = was.get("skills", [])  # the class's stay as they were picked
	for k in U.dg(was, "tools"):
		if not str(k).begins_with("species"):
			c.tools[k] = was.tools[k]
	if was.has("carries"):
		c["carries"] = was.carries
	ch["made"] = c
	var sp := species_of(c)
	if c.tools.has("species"):
		c.tools.species = _pick_skills(sp.pick.tool, 1, U.ag(U.dg(to, "tools"), "species"), sp.pick.tool, _trained(ch, {}))
	if c.year != "2024":  # a skill the new species brings that they had: another one (twice, above)
		c["free_skills"] = _free_skills(c, U.ag(to, "free_skills"), fixed_skills(c) + c.skills + _trained(ch, {}))
	else:  # 2024 has no such rule, but "one skill of your choice", and Skilled's three, aren't ones a level gave already
		var had: Array = fixed_skills(c) + c.skills + _trained(ch, {}) + tools_of(c)
		var pick := U.dg(sp, "pick")
		var n := int(pick.get("skill", 0))
		var best: Array = classes(c.year)[c["class"]].skills.best
		var own := _pick_skills(pick.skill_from if pick.has("skill_from") else GOOD_SKILLS, n, c.free_skills.slice(0, n), best, had)
		c["free_skills"] = own + _pick_skills(GOOD_SKILLS + tools(), c.free_skills.size() - n, c.free_skills.slice(n), best, had + own)
	var sname := species_name(c)
	ch.identity.species = sname
	ch.identity.size = c.size
	ch.speeds.walk = int(sp.speed)
	if c.year != "2024":
		for a in c.up:
			if int(c.up[a]) > 0:
				ch.modifiers.append(_mod({"type": "bonus", "subType": Rules.FULL[a] + "-score", "value": int(c.up[a])}, sname))
	_species(ch, c, sp, sname)
	_give(ch, "proficiency", c.free_skills, sname)
	_give(ch, "language", c.languages, sname)
	# What it brings at each level up to now, marked with that level's record, so − takes it back.
	var total := Rewards.level_of(ch)
	var recs := {}
	for r in U.ag(ch, "levelUps"):
		recs[int(U.num(r.get("total", 0)))] = str(r.get("id", ""))
	for lv in range(1, total + 1):
		var rec := {"id": recs[lv]} if recs.has(lv) else {}
		_species_grown(ch, rec, lv)
		for kv in [["mods", "modifiers"], ["features", "features"], ["new_res", "resources"], ["spells", "spells"]]:
			ch[kv[1]].append_array(U.ag(rec, kv[0]))
	if _feat(c) != "":
		_origin_feat(ch, _feat(c), sname, classes(c.year)[c["class"]])
	# A spell the class gives too was the species' row: the class's own again.
	for cls in ch.classes:
		var by := {}  # the class's level → the level-up it came with
		for r in U.ag(ch, "levelUps"):
			if str(r.get("class", "")) == str(cls.name):
				by[int(U.num(r.get("to", 0)))] = str(r.get("id", ""))
		for lv in range(1, int(cls.level) + 1):
			var rec := {"id": by[lv]} if by.has(lv) else {}
			_class_spells(ch, rec, str(c.year), str(cls.name), lv)
			_sub_spells(ch, rec, str(c.year), str(cls.name), _sub_of(cls), lv)
			ch.spells.append_array(U.ag(rec, "spells"))
	FillIn.regrow(ch)
	keep_expertise(ch)
