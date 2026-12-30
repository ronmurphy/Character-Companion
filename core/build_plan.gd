# A build: a character planned level by level (the user, 2026-12-21: "'i optimized this char for a specific
# build' type … say, a paladin/monk that is specalized in one thing, and it ends up being a glass cannon").
# The picture: mockups/shots/app/creator-build-flow.jpg. No screen here, and no build of anyone's: the app
# ships none. A plan is written by the player, or read from a page they gave (its site named and linked,
# the picks only), and stays with the character (ch.build) as it levels up.
#
# {name, url, site, year, species, species_said, lineage, background, scores: {str: 15, …}, up: {str: 2},
#  skills: [level 1's], subs: {"Paladin": "Devotion"}, spells: [names], levels: [{class, up: {str: 2}, feat, picks: {style:
#  ["Defense"], …}, skill, tool}, …]}: levels[0] is character level 1. Whatever isn't said, the app picks.
#
#   clean    whatever came in, as a plan the app can use, or why not
#   walk     the character made and levelled by it: a row for each level
#   check    what to say about it: allowed? weak? what's only in a book?
#   choices  for core/maker.gd make
#   rest     what a character still has to do of its plan (the level-up window)
extends RefCounted

const U := preload("res://core/util.gd")
const Rules := preload("res://core/engine.gd")
const LevelUp := preload("res://core/level_up.gd")
const Maker := preload("res://core/maker.gd")
const Multi := preload("res://core/multiclass.gd")
const SrdSpells := preload("res://core/srd_spells.gd")
const SpellList := preload("res://core/spell_list.gd")
const ClassPlay := preload("res://core/class_play.gd")

const POINTS := 27  # SRD 5.2, "Point Cost"
# Species a build names that the free rules have under another: the nearest one, said as such.
const NEAR := {"variant human": "Human", "custom lineage": "Human", "drow": "Elf", "duergar": "Dwarf", "deep gnome": "Gnome", "svirfneblin": "Gnome"}
const SECOND_ATTACK := ["Barbarian", "Fighter", "Monk", "Paladin", "Ranger"]  # at class level 5, both years

# An empty one, to write.
static func blank(year: String) -> Dictionary:
	return {"name": "", "url": "", "site": "", "year": "2024" if year == "2024" else "2014", "species": "", "background": "", "subs": {}, "spells": [], "levels": []}

# ---------- what came in ----------

# A plan from anything shaped like one (a page read by the wizard, a file, the screen): names as the rules
# write them, what makes no sense left out. {ok, why, build}.
static func clean(raw) -> Dictionary:
	if not (raw is Dictionary) or U.ag(raw, "levels").is_empty():
		return {"ok": false, "why": "There are no levels in it."}
	var y := "2024" if str(raw.get("year", "")).contains("2024") else "2014"
	var b := blank(y)
	b.name = _short(raw.get("name"), 60)
	b.site = _short(raw.get("site"), 60)
	var url := _short(raw.get("url"), 400)
	if url.begins_with("https://") or url.begins_with("http://"):
		b.url = url
		if b.site == "":
			b.site = url.get_slice("://", 1).get_slice("/", 0).trim_prefix("www.")
	if _short(raw.get("species_said"), 60) != "":  # one of ours again: the other year, or from the file
		_species(b, _short(raw.species_said, 60), "")
	else:
		_species(b, _short(raw.get("species"), 60), _short(raw.get("lineage", raw.get("dragon")), 60))
	b.background = _short(raw.get("background"), 60)
	var scores := U.dg(raw, "scores")
	if Maker.ABILS.all(func(a): return int(U.num(scores.get(a))) >= 3 and int(U.num(scores.get(a))) <= 18):
		b["scores"] = {}
		for a in Maker.ABILS:
			b.scores[a] = int(U.num(scores[a]))
	var up := _up(raw.get("up"), 3 if y == "2024" else 6)  # 2014: a half-elf's come to 4, a human's to 6
	if up.size():
		b["up"] = up
	var skills := U.ag(raw, "skills").map(func(x): return U.slug(_short(x, 60))).filter(func(x): return Rules.SKILLS.any(func(s): return s[0] == x))
	if skills.size():
		b["skills"] = skills.slice(0, 10)
	var subs := {}
	for k in U.dg(raw, "subs"):
		subs[_class(y, str(k))] = _short(raw.subs[k], 60)
	var had := {}  # what a class picked at its levels before: a page often gives the whole list again
	for s in U.ag(raw, "levels").slice(0, 20):
		var d: Dictionary = s if s is Dictionary else {"class": s}
		var cn := _class(y, str(d.get("class", "")))
		if cn == "":
			return {"ok": false, "why": "%s isn't a class in the free rules, so the app can't make this one. A character with it can come from D&D Beyond." % (_short(d.get("class"), 40) if str(d.get("class", "")) != "" else "A level with no class")}
		if str(d.get("sub", "")) != "" and str(subs.get(cn, "")) == "":
			subs[cn] = _short(d.sub, 60)
		var step := {"class": cn}
		up = _up(d.get("up"), 2)
		if up.size():
			step["up"] = up
		for k in ["feat", "skill", "tool"]:
			if _short(d.get(k), 60) != "":
				step[k] = _short(d.get(k), 60) if k == "feat" else U.slug(_short(d.get(k), 60))
		var picks := {}
		for k in Maker.PICKS:
			var list := U.ag(U.dg(d, "picks"), k).map(func(x): return _pick(y, cn, k, str(x))).filter(func(x): return x != "" and not [cn, k, x] in had)
			if list.size():
				picks[k] = list.slice(0, 6)
				for x in picks[k]:
					had[[cn, k, x]] = true
		if picks.size():
			step["picks"] = picks
		b.levels.append(step)
	for cn in subs:
		if cn != "" and subs[cn] != "" and b.levels.any(func(s): return s["class"] == cn):
			var srd: Dictionary = LevelUp.data(y).classes[cn]
			var known := LevelUp.srd_sub(srd, subs[cn])
			b.subs[cn] = known if known != "" else subs[cn]
	for n in U.ag(raw, "spells").slice(0, 80):
		var e := SrdSpells.find(_short(n, 60), y)
		var said: String = str(e.name) if not e.is_empty() else _short(n, 60)
		if said != "" and not said in b.spells:
			b.spells.append(said)
	return {"ok": true, "why": "", "build": b}

static func _short(x, n: int) -> String:
	return str(x).strip_edges().substr(0, n) if x is String or x is StringName else ""

static func _class(y: String, name: String) -> String:
	for k in Maker.classes(y):
		if k.to_lower() == name.strip_edges().to_lower():
			return k
	return ""

# {"STR": 2} or {"strength": 2} → {str: 2}, `most` in all.
static func _up(x, most: int) -> Dictionary:
	var out := {}
	if x is Dictionary:
		for k in x:
			var a := str(k).to_lower().substr(0, 3)
			var n := clampi(int(U.num(x[k])), 0, mini(2, most))
			if a in Maker.ABILS and n > 0:
				out[a] = n
				most -= n
	return out

# A pick as the data names it: "defense" → "Defense", "Animal Handling" → "animal-handling".
static func _pick(y: String, cn: String, key: String, said: String) -> String:
	said = said.strip_edges().substr(0, 60)
	if key in ["expertise", "skills", "feat_skills", "lesson_skills"]:
		if Rules.SKILLS.any(func(s): return s[0] == U.slug(said)):
			return U.slug(said)
		var tool := U.slug(said.replace("'", "").replace("’", ""))  # Skilled's, and a 2014 rogue's Expertise
		return tool if key != "skills" and tool in (["thieves-tools"] if key == "expertise" else Maker.tools()) else ""
	if key in ["tongues", "affinity"]:
		return U.slug(said.replace("'", "").replace("’", ""))  # (one the level doesn't offer is left out: core/maker.gd _picked)
	if key in ["tome", "tome_rituals", "warrior"] or key.begins_with("for_"):
		return str(SrdSpells.find(said, y).get("name", said))
	if key == "dragon":  # "a red dragon"
		for d in ClassPlay.DRAGONS:
			if RegEx.create_from_string("(?i)\\b%s\\b" % d).search(said) != null:
				return d
		return ""
	var all: Array = {"style": Maker.styles_for(y, cn).keys(), "order": U.dg(Maker.ORDERS, cn).keys(), "blessed": (Maker.FURY if cn == "Druid" else Maker.BLESSED).keys(), "hunter": Maker.hunter_names(y), "pact": Maker.data(y).get("pacts", {}).keys(),
		"invocations": Maker.data(y).get("invocations", {}).keys(), "metamagic": Maker.data(y).get("metamagic", {}).keys()}.get(key, [])
	for x in all:
		if str(x).to_lower().replace("’", "'").replace("-", " ") == said.to_lower().replace("’", "'").replace("-", " "):
			return str(x)
	return said  # from a book: check says so

# "Human" and "Variant" are one name: the free rules' human isn't that one.
static func _species(b: Dictionary, said: String, lineage: String) -> void:
	if said == "":
		return
	var whole := said
	if lineage.to_lower().contains(said.to_lower()):
		whole = lineage
	elif lineage != "" and not said.to_lower().contains(lineage.to_lower()) and not lineage.to_lower() in ["standard", "none", "default"]:
		whole = "%s %s" % [lineage, said]
	if _known(b, whole, "") or (whole != said and _known(b, said, lineage) and (b.has("lineage") or b.has("dragon"))):
		return
	var low := whole.to_lower()
	b["species_said"] = whole
	b.species = str(NEAR.get(low, ""))
	if b.species == "":  # "Mountain Dwarf" → Dwarf
		for sp in Maker.species(b.year):
			if low.ends_with(" " + str(sp.name).to_lower()):
				b.species = str(sp.name)
	if Maker.species(b.year).all(func(sp): return sp.name != b.species):
		b.species = "Human"

# Is it one of the free rules'? Then it's put in the plan, with its lineage or its dragon.
static func _known(b: Dictionary, said: String, lineage: String) -> bool:
	var low := said.to_lower()
	for sp in Maker.species(b.year):
		var kinds: Array = U.dg(sp, "pick").get("lineage", []).map(func(l): return str(l.name))
		for k in kinds:  # "Wood Elf", "Infernal Tiefling", or the lineage by itself
			if low in [k.to_lower(), (k + " " + str(sp.name)).to_lower()]:
				b.species = str(sp.name)
				b["lineage"] = k
				return true
		if low in [str(sp.name).to_lower(), str(sp.get("full", sp.name)).to_lower()]:
			b.species = str(sp.name)
			for k in kinds:
				if k.to_lower() == lineage.to_lower():
					b["lineage"] = k
			for k in U.dg(sp, "pick").get("dragon", {}):
				if lineage.to_lower().contains(str(k).to_lower()):
					b["dragon"] = str(k)
			return true
	return false

# ---------- in words ----------

static func title(b: Dictionary) -> String:
	return str(b.name) if str(b.get("name", "")) != "" else classes_text(b)

static func classes_of(b: Dictionary) -> Array:
	var out := []
	for s in U.ag(b, "levels"):
		if not s["class"] in out:
			out.append(s["class"])
	return out

static func classes_text(b: Dictionary) -> String:
	return " / ".join(classes_of(b))

# The class's level at step i (levels[i] is its Monk 2).
static func class_level(b: Dictionary, i: int) -> int:
	var cn: String = b.levels[i]["class"]
	return b.levels.slice(0, i + 1).filter(func(s): return s["class"] == cn).size()

# 2014's names for the place a subclass is chosen at (2024's say "Subclass": core/level_up.gd is_placeholder).
const SUB_PLACES := ["Primal Path", "Bard College", "Divine Domain", "Druid Circle", "Martial Archetype", "Monastic Tradition", "Sacred Oath", "Ranger Archetype",
	"Roguish Archetype", "Sorcerous Origin", "Otherworldly Patron", "Arcane Tradition"]
const PLAIN := {"Unarmored Movement": "faster on foot", "Fast Movement": "faster on foot", "Spellcasting": "spells", "Pact Magic": "spells", "Epic Boon": "an Epic Boon"}
const QUIET := ["Flexible Casting", "Domain Spells", "Oath Spells", "Thieves' Cant", "Druidic", "Ritual Adept"]  # nothing to look forward to by its name

# What a level brings, a few words for each thing: ["Divine Smite", "Defense"]. step: what's picked for it.
static func brings(y: String, cn: String, to: int, step := {}) -> Array:
	var srd: Dictionary = LevelUp.data(y).classes[cn]
	var at: Dictionary = srd.levels[to]
	var picks := U.dg(step, "picks")
	var sub := str(step.get("sub", ""))
	var own := LevelUp.srd_sub(srd, sub) if sub != "" else (str(srd.get("subclasses", {}).keys()[0]) if srd.get("subclasses", {}).size() else "")
	var out := []
	var add := func(s: String) -> void:
		if s != "" and not s in out:
			out.append(s)
	for f in at.get("features", []):
		var n := str(f.name).get_slice(" (", 0)
		if n.begins_with("Spellcasting"):
			n = "Spellcasting"
		if n == "Ability Score Improvement" or n == "Epic Boon":
			var up := U.dg(step, "up")
			var got: Array = ([str(step.feat)] if str(step.get("feat", "")) != "" else []) + up.keys().map(func(a): return "%s +%d" % [str(a).to_upper(), int(up[a])])
			add.call(", ".join(got) if got.size() else ("Ability scores go up" if n != "Epic Boon" else PLAIN[n]))
		elif n in SUB_PLACES or n == cn + " Subclass":
			var first: bool = own != "" and int(srd.subclasses[own].keys().map(func(x): return int(x)).min()) == to
			if first or own == "" or not n.ends_with("Subclass"):
				add.call(sub if sub != "" else own)
			else:
				for g in srd.subclasses[own].get(str(to), []):
					add.call(str(g.name))
		elif LevelUp.is_placeholder(n, cn):
			if own == "":
				add.call("more of " + sub)
			else:
				for g in srd.subclasses[own].get(str(to), []):
					add.call(str(g.name))
		elif n == "Fighting Style":
			add.call(str(picks.style[0]) if U.ag(picks, "style").size() else "a fighting style")
		elif n == "Divine Order" or n == "Primal Order":
			add.call(str(picks.order[0]) if U.ag(picks, "order").size() else n)
		elif n == "Blessed Strikes" or n == "Elemental Fury":
			add.call(str(picks.blessed[0]) if U.ag(picks, "blessed").size() else n)
		elif not QUIET.any(func(q): return n.replace("’", "'").begins_with(q)):
			add.call(str(PLAIN.get(n, n)))
	for k in ["hunter", "dragon", "pact", "invocations", "metamagic"]:
		for x in U.ag(picks, k):
			add.call(str(x) if k != "dragon" else "%s dragon ancestor" % x)
	var top := _top_slot(srd, to)
	if top > 1 and top > _top_slot(srd, to - 1):
		add.call("level %d spells" % top)
	return out if out.size() else ["More hit points"]

# The same in a line, the first few: "A fighting style, spells, Divine Smite".
static func line(y: String, cn: String, to: int, step := {}, most := 4) -> String:
	var s := ", ".join(brings(y, cn, to, step).slice(0, most))
	return s.left(1).to_upper() + s.substr(1)

static func _top_slot(srd: Dictionary, lv: int) -> int:
	var row = srd.levels[lv] if lv >= 1 else null
	var top := 0
	if row is Dictionary:
		for j in U.ag(row, "slots").size():
			if int(row.slots[j]) > 0:
				top = j + 1
	return top

# The points these scores cost (SRD 5.2's "Point Cost"), or -1 when one can't be bought (under 8, over 15).
static func points(scores: Dictionary) -> int:
	var n := 0
	for a in Maker.ABILS:
		if not Maker.COST.has(int(U.num(scores.get(a)))):
			return -1
		n += int(Maker.COST[int(U.num(scores.get(a)))])
	return n

# ---------- made and levelled by it ----------

# What core/maker.gd make takes, to make the character by this plan (level 1; `more` on top: a name, a level).
static func choices(b: Dictionary, more := {}) -> Dictionary:
	var first: Dictionary = b.levels[0]
	var c := {"year": b.year, "class": first["class"], "level": 1, "build": b, "sub": str(U.dg(b, "subs").get(first["class"], "")), "spells": U.ag(b, "spells"), "cantrips": U.ag(b, "spells")}
	for k in ["species", "lineage", "dragon", "background", "scores", "up", "skills"]:
		if b.has(k) and (not b[k] is String or b[k] != ""):
			c[k] = b[k]
	var picks := U.dg(first, "picks")
	if U.ag(picks, "style").size():
		c["style"] = str(picks.style[0])
	if U.ag(picks, "expertise").size():
		c["expertise"] = picks.expertise
	c["picks"] = picks
	if str(first.get("feat", "")) != "":
		c["feat"] = first.feat
	c.merge(more, true)
	return c

# Every level of it, by making the character and levelling it: [{n, class, to, sub, line, hp, why: [lines the
# rules say no with], asks: [core/maker.gd asks], asi: "asi" | "boon" | "", open: the choices nobody made}].
# cache: an Array of the caller's, so a change at one level does only that one and those after it again
# (a level takes 10 to 20 ms on a laptop). upto: only the first so many levels (the rest of the cache waits).
# who: a character already in play (caught_up): the levels it has are `done`, and the rest go on top of it.
static func walk(b: Dictionary, cache := [], upto := 20, who := {}) -> Array:
	var rows := []
	var have := _levels_of(who)
	var base := choices(b)
	base.erase("build")
	base.erase("spells")  # neither changes a number here
	base.erase("cantrips")
	var key := JSON.stringify([base, b.subs])
	var ch := who
	var n := mini(upto, U.ag(b, "levels").size())
	for i in n:
		var step := Maker.step_of(b, i)
		key = "%s|%s" % [key.md5_text(), JSON.stringify(step)]
		if i < cache.size() and cache[i].key == key:
			ch = cache[i].ch
			rows.append(cache[i].row)
			continue
		cache.resize(i)
		var row := {"n": i + 1, "class": step["class"], "to": class_level(b, i), "sub": step.sub, "line": "", "hp": 0, "why": [], "asks": [], "asi": "", "open": [], "done": false}
		row.line = line(b.year, step["class"], row.to, step)
		if row.to <= int(have.get(str(step["class"]).to_lower(), 0)):
			row.done = true
			cache.append({"key": key, "ch": ch, "row": row})
			rows.append(row)
			continue
		if i == 0 and who.is_empty():
			row.asks = Maker.first_asks(base)
			ch = Maker.make(base)
		else:
			ch = ch.duplicate(true)
			var cn: String = step["class"]
			var ci := Multi.names(ch).find(cn)
			var now := ch if ci >= 0 else Multi.joined(ch, cn)
			var p := LevelUp.plan(now, ci if ci >= 0 else ch.classes.size())
			if not p.ok:  # past level 20: levels of something else took its place
				row.why = [str(p.why).trim_suffix(".")]
				cache.append({"key": key, "ch": ch, "row": row})
				rows.append(row)
				continue
			row.asi = p.asi
			row["sub_late"] = p.choose_sub.size() > 0 and int(p.sub_since) < int(p.to)  # its class has none yet, past the level for it
			var gained := {"mods": [], "picks": U.dg(step, "picks")}
			if p.joins:
				row.why = Multi.why_not(Multi.scores_of(ch), Multi.names(ch), cn)
				for k in [["skill", "skills", "A skill from the %s" % cn], ["tool", "tools", "An instrument"]]:
					if p.gains[k[1]].size():
						row.asks.append({"key": k[0], "title": k[2], "n": 1, "from": p.gains[k[1]].map(func(x): return {"id": x, "name": U.title(x), "text": ""}), "pick": [p.gains[k[0]]]})
				gained.mods = Multi.trained(p.gains, str(step.get("skill", p.gains.skill)), str(step.get("tool", p.gains.tool)))
			var feat := str(step.get("feat", ""))  # what it brings isn't offered again
			row.asks += Maker.asks(now, ci if ci >= 0 else ch.classes.size(), int(p.to), str(step.sub), LevelUp.so_far(now, p, gained.mods, gained.picks, {"name": feat, "text": ""} if feat != "" else {}))
			row.asks += Maker.feat_asks(now, str(step.get("feat", "")), gained)
			Maker.level(ch, step, false)
		row.hp = int(Rules.compute(ch).hitPoints.max)
		row.open = row.asks.filter(func(a): return picked(step, a).size() < int(a.n)).map(func(a): return a.key)
		if row.asi != "" and U.dg(step, "up").is_empty() and str(step.get("feat", "")) == "":
			row.open.append("asi")
		cache.append({"key": key, "ch": ch, "row": row})
		rows.append(row)
	if n == b.levels.size():
		cache.resize(n)
	return rows

# What a step says for one of its level's choices, those the rules allow there.
static func picked(step: Dictionary, a: Dictionary) -> Array:
	if a.key in ["skill", "tool"]:
		return [str(step[a.key])] if step.has(a.key) and a.from.any(func(e): return e.id == step[a.key]) else []
	return U.ag(U.dg(step, "picks"), a.key).filter(func(x): return a.from.any(func(e): return e.id == x)).slice(0, int(a.n))

static func set_pick(step: Dictionary, key: String, ids: Array) -> void:
	if key in ["skill", "tool"]:
		if ids.is_empty():
			step.erase(key)
		else:
			step[key] = ids[0]
		return
	if not (step.get("picks") is Dictionary):
		step["picks"] = {}
	step.picks[key] = ids

# ---------- what to say about it ----------

# {rows, points: "27 of 27 points used", lines: [{kind, text}]}. kind: "no" (the rules say no; a DM may still
# say yes), "ok", "weak" (what a plain character of its class does better), "note", "book" (the free rules
# don't have it).
static func check(b: Dictionary, cache := [], who := {}) -> Dictionary:
	var rows := walk(b, cache, 20, who)
	var lines := []
	var cls := classes_of(b)
	var bad := false
	for r in rows:
		for w in r.why:
			bad = true
			lines.append({"kind": "no", "text": "Not allowed at level %d: %s." % [r.n, w]})
	if cls.size() > 1 and not bad:
		lines.append({"kind": "ok", "text": "Allowed: %s." % _needs(cls)})
	lines += _weak(b, rows)
	lines += _clashes(b)
	var bk := from_book(b)
	if bk.size():
		var words := "Not in the free rules: %s. The app keeps the names; what they do is in your rulebook."
		var l := {"kind": "book", "text": words % ", ".join(bk)}
		if bk.size() > 7:
			l["all"] = l.text
			l.text = words % (", ".join(bk.slice(0, 6)) + " and %d more" % (bk.size() - 6))
		lines.append(l)
	var pts := ""
	if b.has("scores"):
		var n := points(b.scores)
		pts = "%d of %d points used" % [n, POINTS] if n >= 0 and n <= POINTS else ("Scores worth %d points, the rules give %d" % [n, POINTS] if n > POINTS else "Rolled scores")
	return {"rows": rows, "points": pts, "lines": lines}

# "13 or more in STR, CHA, DEX and WIS"
static func _needs(cls: Array) -> String:
	var bits := []
	var sure := []
	for cn in cls:
		for g in Multi.NEEDS[cn]:
			if g.size() == 1:
				sure.append(g[0])
	for cn in cls:
		for g in Multi.NEEDS[cn]:
			var s := " or ".join(g.map(func(a): return Rules.SHORT[a]))
			if not s in bits and (g.size() == 1 or not g.any(func(a): return a in sure)):  # "STR or DEX" once DEX is asked for
				bits.append(s)
	return "%d or more in %s" % [Multi.LEAST, bits[0] if bits.size() == 1 else ", ".join(bits.slice(0, -1)) + " and " + bits[-1]]

static func _caster(y: String, cn: String) -> bool:
	return str(LevelUp.data(y).classes[cn].get("caster", "")) in ["full", "pact"]

# Who it's measured against: its first class, or the spellcaster it's mostly (a wizard who began as a fighter).
static func main_class(b: Dictionary) -> String:
	var n := {}
	for s in b.levels:
		n[s["class"]] = int(n.get(s["class"], 0)) + 1
	for cn in n:
		if n[cn] * 2 > b.levels.size() and _caster(b.year, cn):
			return cn
	return b.levels[0]["class"]

static func _weak(b: Dictionary, rows: Array) -> Array:
	var out := []
	var plain := main_class(b)
	if rows.size() >= 3:
		for at in ([5, rows.size()] if rows.size() > 5 else [rows.size()]):  # where most games are, then the end
			var hp: int = rows[at - 1].hp  # 0: a level already there, with the hit points it has
			var other := plain_hp(b, plain, at)
			if hp > 0 and hp < 0.85 * other:
				out.append({"kind": "weak", "text": "Goes down fast: %d HP at level %d. A plain %s has about %d." % [hp, at, plain, other]})
				break
	var slow := []
	var at_level := func(good: Callable) -> int:
		for r in rows:
			if good.call(r):
				return r.n
		return 0
	if rows.any(func(r): return r.done):
		return out  # its first levels are what they are
	if plain in SECOND_ATTACK and rows.size() >= 5:
		var at: int = at_level.call(func(r): return r["class"] in SECOND_ATTACK and r.to == 5)
		if at == 0:
			slow.append("no second attack by level %d (a plain %s's comes at 5)" % [rows.size(), plain])
		elif at > 5:
			slow.append("the second attack at level %d, not 5" % at)
	if rows.size() >= 5:
		var at: int = at_level.call(func(r): return r.asi != "")
		if at == 0:
			slow.append("no ability score improvement by level %d" % rows.size())
		elif at > 5:
			slow.append("the first ability score improvement at level %d, not 4" % at)
	if slow.size():
		out.append({"kind": "weak", "text": "Slow to grow: %s." % ", and ".join(slow)})
	return out

static var _plain := {}

# The hit points of the same species in one class all the way, its scores where the app puts them.
static func plain_hp(b: Dictionary, cn: String, at: int) -> int:
	var c := {"year": b.year, "class": cn, "species": b.get("species", ""), "level": 1}
	if b.has("lineage"):
		c["lineage"] = b.lineage
	var k := JSON.stringify([c, at])
	if not _plain.has(k):
		var ch := Maker.make(c)
		for i in at - 1:
			Maker.level(ch, {}, false)
		_plain[k] = int(Rules.compute(ch).hitPoints.max)
	return _plain[k]

# Two classes that get in each other's way, by the rules' words.
static func _clashes(b: Dictionary) -> Array:
	var out := []
	var cls := classes_of(b)
	if cls.size() < 2:
		return out
	var lv := {}
	for s in b.levels:
		lv[s["class"]] = int(lv.get(s["class"], 0)) + 1
	if "Monk" in cls:
		out.append({"kind": "note", "text": "Martial Arts works with no armor and no shield, and only monk weapons in hand: leave the others off."})
	if "Barbarian" in cls and cls.any(func(cn): return str(LevelUp.data(b.year).classes[cn].get("caster", "")) != ""):
		out.append({"kind": "note", "text": "No spells while raging: you can't cast one or concentrate on one."})
	if lv.keys().filter(func(cn): return cn in SECOND_ATTACK and lv[cn] >= 5).size() > 1:
		out.append({"kind": "note", "text": "Extra Attack from two classes doesn't add up: it stays two attacks."})
	return out

# What it names that the player can add from their own book (ui/my_book.gd): [{kind, name, class}].
static func missing(b: Dictionary) -> Array:
	var out := []
	if b.has("species_said"):
		out.append({"kind": "species", "name": b.species_said})
	if str(b.get("background", "")) != "" and Maker._named(Maker.backgrounds(b.year), b.background).is_empty():
		out.append({"kind": "backgrounds", "name": b.background})
	for cn in U.dg(b, "subs"):
		if str(b.subs[cn]) != "" and LevelUp.srd_sub(LevelUp.data(b.year).classes[cn], str(b.subs[cn])) == "":
			out.append({"kind": "subclasses", "name": str(b.subs[cn]), "class": cn})
	for s in b.levels:
		var n := str(s.get("feat", ""))
		if n != "" and Maker.feat_of(b.year, n).is_empty() and not out.any(func(x): return x.kind == "feats" and x.name == n):
			out.append({"kind": "feats", "name": n})
	return out

# One of those is in the book now (its entry): the plan calls it by its name there.
static func found(b: Dictionary, m: Dictionary, e: Dictionary) -> void:
	match m.kind:
		"species":
			b.species = str(e.name)
			for k in ["species_said", "lineage", "dragon"]:
				b.erase(k)
		"backgrounds":
			b.background = str(e.name)
		"subclasses":
			b.subs[m["class"]] = str(e.name)
		"feats":
			for s in b.levels:
				if str(s.get("feat", "")) == m.name:
					s.feat = str(e.name)

# The names in it that the free rules don't have.
static func from_book(b: Dictionary) -> Array:
	var y: String = b.year
	var out := []
	var add := func(s: String) -> void:
		if s != "" and not s in out:
			out.append(s)
	if b.has("species_said"):
		add.call("%s (the app uses %s)" % [b.species_said, b.species])
	if str(b.get("background", "")) != "" and Maker._named(Maker.backgrounds(y), b.background).is_empty():
		add.call("the background %s (the app uses %s)" % [b.background, Maker.classes(y)[b.levels[0]["class"]].past])
	for cn in U.dg(b, "subs"):
		if LevelUp.srd_sub(LevelUp.data(y).classes[cn], str(b.subs[cn])) == "":
			add.call(str(b.subs[cn]))
	for s in b.levels:
		if str(s.get("feat", "")) != "" and Maker.feat_of(y, str(s.feat)).is_empty():
			add.call(str(s.feat))
		for k in [["style", Maker.styles_for(y, s["class"])], ["pact", Maker.data(y).get("pacts", {})], ["invocations", Maker.data(y).get("invocations", {})], ["metamagic", Maker.data(y).get("metamagic", {})]]:
			for x in U.ag(U.dg(s, "picks"), k[0]):
				if not k[1].has(x):
					add.call(str(x))
	for n in U.ag(b, "spells"):
		if SrdSpells.find(str(n), y).is_empty():
			add.call(str(n))
	return out

# ---------- scores that fit ----------

# 27 points spent so every class in it is allowed from the first (13s), and the rest where its first class
# uses them, hit points second; {} when 27 can't. ups: what's added to them (a species' or background's).
static func fit_scores(b: Dictionary, ups: Dictionary) -> Dictionary:
	var cls := classes_of(b)
	var cl: Dictionary = Maker.classes(b.year)[main_class(b)]
	var order := Maker.by_use(cl)
	order.erase("con")
	order.insert(1, "con")
	var out := {}
	for a in Maker.ABILS:
		out[a] = 8
	for cn in cls:
		for g in Multi.NEEDS[cn] if cls.size() > 1 else []:
			var best: String = g[0]  # "STR or DEX": the one its first class uses more
			for a in g:
				if order.find(a) < order.find(best):
					best = a
			out[best] = clampi(Multi.LEAST - int(U.num(ups.get(best, 0))), int(out[best]), 15)
	if points(out) > POINTS or cls.any(func(cn): return cls.size() > 1 and Multi.short_of(_plus(out, ups), cn).size() > 0):
		return {}
	for even in [true, false]:  # a bonus goes up at the even numbers: those first
		for a in order:
			while true:
				var step := 1
				if even and (int(out[a]) + int(U.num(ups.get(a, 0)))) % 2 == 0:
					step = 2
				var more := out.duplicate()
				more[a] = int(out[a]) + step
				if int(more[a]) > 15 or points(more) > POINTS:
					break
				out = more
	return out

static func _plus(scores: Dictionary, ups: Dictionary) -> Dictionary:
	var out := {}
	for a in Maker.ABILS:
		out[a] = int(scores[a]) + int(U.num(ups.get(a, 0)))
	return out

# ---------- with the character ----------

# The levels of its plan this character hasn't done, in order: [{i, class, to, step, line}]. By each class's
# own level, so a level of something else in between leaves the plan waiting where it was.
static func rest(ch: Dictionary) -> Array:
	var b := U.dg(ch, "build")
	var have := _levels_of(ch)
	var out := []
	for i in U.ag(b, "levels").size():
		var step := Maker.step_of(b, i)
		var to := class_level(b, i)
		if to > int(have.get(str(step["class"]).to_lower(), 0)):
			out.append({"i": i, "class": step["class"], "to": to, "step": step, "line": line(str(b.year), step["class"], to, step)})
	return out

static func _levels_of(ch: Dictionary) -> Dictionary:
	var out := {}
	for c in U.ag(ch, "classes"):
		out[str(c.get("name", "")).to_lower()] = int(U.num(c.get("level")))
	return out

# Can this character follow one: every class it has is in the free rules, and there are levels to come.
static func can_follow(ch: Dictionary) -> bool:
	var cls := U.ag(ch, "classes")
	return cls.size() > 0 and cls.all(func(c): return not LevelUp.srd_class(ch, str(c.get("name", ""))).is_empty()) and LevelUp.total(ch) < 20

# A character's plan to look at and change: the levels it has first (those the plan didn't have too), then
# what's left of it. One without a plan: its own levels so far. The character's own plan isn't touched.
static func caught_up(ch: Dictionary) -> Dictionary:
	var b: Dictionary = U.dg(ch, "build").duplicate(true)
	if b.is_empty():
		b = blank(LevelUp.year(ch))
		b.species = str(U.dg(ch, "identity").get("species", ""))
	var have := _levels_of(ch)
	var done := []
	var left := []
	var n := {}
	for s in b.levels:
		var k := str(s["class"]).to_lower()
		n[k] = int(n.get(k, 0)) + 1
		(done if n[k] <= int(have.get(k, 0)) else left).append(s)
	for c in U.ag(ch, "classes"):
		var cn := _class(b.year, str(c.get("name", "")))
		for i in range(int(n.get(cn.to_lower(), 0)), int(have.get(cn.to_lower(), 0))):
			done.append({"class": cn})
		if c.get("subclass") != null and str(c.subclass) != "":
			b.subs[cn] = str(c.subclass)
	b.levels = (done + left).slice(0, 20)
	return b

# After a level-up (its record): the plan's named spells its open places take, the highest it can cast first,
# marked with that level, so − takes them back. Their names.
static func learn(ch: Dictionary, rec: Dictionary) -> Array:
	var out := []
	var want := U.ag(U.dg(ch, "build"), "spells")
	var y := LevelUp.year(ch)
	for guard in 40:
		var now := Rules.compute(ch)
		var got := ""
		for o in SpellList.open(ch, now):
			var who := SpellList.caster(ch, o.name, now)
			var top := int(who.max_level)
			var mine := SpellList.have(ch, o.name)
			var best := {}
			for n in want:
				var e := SrdSpells.find(str(n), y)
				var lv := int(e.get("level", 0))
				if e.is_empty() or lv > top or mine.has(str(e.name).to_lower()):
					continue
				# Its own list's while there's a place, or one of a Lore bard's two of any class.
				if not (SpellList.on_list(who, e) and int(o.cantrips if lv == 0 else o.spells) > 0) and not (int(o.secret) > 0 and SpellList.secret_ok(e, o.secrets, top)):
					continue
				if ch.spells.any(func(x): return x.name == e.name):  # another class's or a species' own
					continue
				if best.is_empty() or lv > int(best.get("level", 0)):
					best = e
			if not best.is_empty():
				var r := SpellList.add(ch, o.name, str(best.name), "free", now)
				if r.ok:
					got = str(best.name)
					var sp: Dictionary = ch.spells[r.index]
					sp["levelUp"] = str(rec.id)
					if not (rec.get("spells") is Array):
						rec["spells"] = []
					rec.spells.append(sp.duplicate(true))
					break
		if got == "":
			break
		out.append(got)
	return out
