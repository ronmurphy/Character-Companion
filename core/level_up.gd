# Levelling up in the app (the user's pick, 2026-12-12: mockups/shots/app/xp-window-options.jpg, 3):
# what a class's next level brings by the character's own rules (2014: SRD 5.1, 2024: SRD 5.2;
# data/srd_classes.json, built by tools/srd_classes.py), and doing it: the level, the hit points
# (a roll, the player's own dice, the average or the most), an Ability Score Improvement or a feat,
# the new features, the spell slots. Each level-up is kept as a record in ch.levelUps, so it can be
# taken back (− in the window) and done again on top of a Refresh from D&D Beyond that's a level behind.
# XP or milestone (identity.levelling) and the level the pop-up last asked about (identity.levelAsked).
extends RefCounted

const U := preload("res://core/util.gd")
const Rules := preload("res://core/engine.gd")
const FillIn := preload("res://core/fill_in.gd")
const Edition := preload("res://core/edition.gd")
const Rewards := preload("res://core/rewards.gd")
const Multi := preload("res://core/multiclass.gd")
const Book := preload("res://core/my_book.gd")
const Swap := preload("res://core/swap_option.gd")
const MC_SLOTS: Array = preload("res://core/import_ddb.gd").MC_SLOTS

static var _data := {}
static var _with := -1  # the player's own book as it was when it was joined in

static func data(year: String) -> Dictionary:
	if _data.is_empty():
		var d = JSON.parse_string(FileAccess.get_file_as_string("res://data/srd_classes.json"))
		_data = d if d is Dictionary else {"2014": {}, "2024": {}}
	Book.all()
	if _with != Book.version:  # their subclasses and feats beside the free ones
		_with = Book.version
		Book.join(_data)
	return _data.get(year, {})

static func year(ch: Dictionary) -> String:
	return Edition.own(ch)

# The free rules' class (by name, any case), or {}. A subclass from a book that this character brought from
# another device is in it too.
static func srd_class(ch: Dictionary, cname: String) -> Dictionary:
	var cl: Dictionary = data(year(ch)).get("classes", {})
	for k in cl:
		if str(k).to_lower() == cname.strip_edges().to_lower():
			for s in Book.carried(ch):
				if str(s.get("class", "")) == str(k) and s.get("levels") is Dictionary and not cl[k].get("subclasses", {}).has(s.name):
					var out: Dictionary = cl[k].duplicate()
					out["subclasses"] = cl[k].get("subclasses", {}).duplicate()
					out.subclasses[s.name] = s.levels
					return out
			return cl[k]
	return {}

# The free rules' subclass for the character's (by its main word: "The Fiend" is 2014's "Fiend",
# "Path of the Berserker" 2024's), or "".
const FILLER := ["the", "of", "path", "college", "circle", "oath", "school", "way", "domain", "patron", "sorcery", "bloodline", "warrior", "archetype", "tradition"]

static func srd_sub(srd: Dictionary, sub: String) -> String:
	var want := _words(sub)
	if want.is_empty():
		return ""
	for k in srd.get("subclasses", {}):
		var have := _words(str(k))
		if have.size() and have.all(func(w): return w in want):
			return str(k)
	return ""

# The free rules' "the subclass gives something here" line: 2014's "Otherworldly Patron feature"
# (its text is the level 1 choice's), 2024's "Warlock Subclass".
static func is_placeholder(n: String, cname: String) -> bool:
	var w := n.strip_edges().to_lower()
	return w.ends_with(" feature") or w == cname.strip_edges().to_lower() + " subclass"

static func _words(s: String) -> Array:
	var out := []
	for w in s.to_lower().replace("-", " ").split(" ", false):
		if not (w in FILLER):
			out.append(w)
	return out

# ---------- XP or milestone ----------

static func mode(ch: Dictionary) -> String:
	return "milestone" if str(U.dg(ch, "identity").get("levelling", "xp")) == "milestone" else "xp"

static func set_mode(ch: Dictionary, m: String) -> void:
	if not (ch.get("identity") is Dictionary):
		ch["identity"] = {}
	ch.identity["levelling"] = "milestone" if m == "milestone" else "xp"

static func total(ch: Dictionary) -> int:
	return Rewards.level_of(ch)

# The next level when the XP has reached it (XP levelling, under 20), else 0.
static func due(ch: Dictionary) -> int:
	if mode(ch) != "xp":
		return 0
	var lv := total(ch)
	return lv + 1 if lv < 20 and Rewards.level_for(Rewards.xp_of(ch)) > lv else 0

static func asked(ch: Dictionary) -> int:
	return int(U.num(U.dg(ch, "identity").get("levelAsked", 0)))

static func mark_asked(ch: Dictionary, lv: int) -> void:
	if not (ch.get("identity") is Dictionary):
		ch["identity"] = {}
	ch.identity["levelAsked"] = maxi(asked(ch), lv)

# ---------- what a level brings ----------

# Classes[ci]'s next level: {ok, why, class, sub, from, to, die, prof: [from, to], features: [{name,
# text}], sub_name, sub_note, asi: "asi" | "boon" | "", slots: "a line" | "", extra: [lines],
# spells: [lines], hit_dice: "line", joins, gains, notes: [lines]}. ok false with why when it can't go up
# (level 20, a class the free rules don't have). A class at level 0 is one being taken now
# (core/multiclass.gd joined): joins true, and gains what training it gives.
static func plan(ch: Dictionary, ci: int) -> Dictionary:
	var cls: Array = U.ag(ch, "classes")
	if ci < 0 or ci >= cls.size():
		return {"ok": false, "why": "No class to level up."}
	var c: Dictionary = cls[ci]
	var cname := str(c.get("name", ""))
	var lv := int(U.num(c.get("level")))
	var srd := srd_class(ch, cname)
	if total(ch) >= 20:
		return {"ok": false, "why": "Level 20 is the highest."}
	if srd.is_empty():
		return {"ok": false, "why": "%s isn't in the free rules: level up on D&D Beyond or by hand." % cname}
	var to := lv + 1
	var at: Dictionary = srd.levels[to] if srd.levels[to] is Dictionary else {}
	var was: Dictionary = srd.levels[lv] if lv >= 1 and srd.levels[lv] is Dictionary else {}
	var p := {"ok": true, "class": cname, "ci": ci, "sub": str(c.get("subclass", "")) if c.get("subclass") != null else "", "from": lv, "to": to,
		"die": int(srd.get("die", U.num(c.get("hitDie")))), "total_to": total(ch) + 1}
	if int(U.num(c.get("hitDie"))) > 0:
		p.die = int(U.num(c.get("hitDie")))
	p["prof"] = [U.prof_bonus(total(ch)), U.prof_bonus(total(ch) + 1)]
	p["joins"] = lv == 0
	p["gains"] = Multi.gains(ch, _srd_name(ch, cname)) if lv == 0 else {}
	p["notes"] = []
	var feats := []
	p["asi"] = ""
	var holders := []  # "Otherworldly Patron feature", "Warlock Subclass": the subclass's place
	for f in at.get("features", []):
		var n := str(f.get("name", ""))
		if n == "Ability Score Improvement":
			p.asi = "asi"
		elif n == "Epic Boon":
			p.asi = "boon"
		elif is_placeholder(n, cname):
			holders.append(f)
		elif lv == 0 and n == "Unarmored Defense" and year(ch) == "2014" and Multi.has_unarmored(ch):
			# SRD 5.1: "If you already have the Unarmored Defense feature, you can't gain it again".
			p.notes.append("Unarmored Defense: you have it from another class already, and it can't be gained twice.")
		else:
			feats.append(f)
	p["features"] = feats
	# The subclass's, when it's the free rules' one; else a note.
	p["sub_name"] = ""
	p["sub_features"] = []
	p["sub_note"] = ""
	var sk := srd_sub(srd, str(p.sub))
	if sk != "":
		p.sub_name = sk
		p.sub_features = srd.subclasses[sk].get(str(to), [])
	elif str(p.sub) != "":
		p.sub_note = "%s isn't in the free rules: see your rulebook or D&D Beyond for what it brings at level %d." % [p.sub, to]
	# No subclass yet, and this is the level it's chosen at (the free rules' one starts here), or a later one: offer it,
	# with what it brings at the levels missed too (lv: the feature's own). sub_since: the first of those.
	p["choose_sub"] = []
	p["sub_since"] = to
	if str(p.sub) == "":
		for k in srd.get("subclasses", {}):
			var lows: Array = (srd.subclasses[k] as Dictionary).keys().map(func(x): return int(x))
			if lows.size() and lows.min() <= to:
				p.sub_since = mini(int(p.sub_since), int(lows.min()))
				var own := []
				for l in range(int(lows.min()), to + 1):
					own += U.ag(srd.subclasses[k], str(l)).map(func(f): return f if l == to else f.merged({"lv": l}))
				p.choose_sub.append({"name": str(k), "features": own})
	# The free rules' stand-in for the subclass ("Otherworldly Patron feature", whose text is level
	# 1's) only when nothing else speaks for the subclass at this level.
	if str(p.sub) == "" and (p.choose_sub as Array).is_empty():
		feats.append_array(holders)
	# What goes up by itself, and the class's own numbers.
	var extra := []
	var ew: Dictionary = was.get("extra", {})
	for k in at.get("extra", {}):
		var a := str(ew.get(k, ""))
		var b := str(at.extra[k]).replace("9999", "unlimited")  # (a 2014 barbarian 20's Rages)
		if a != b:
			extra.append(("%s: new" % k) if b == "yes" else ("%s %s" % [k, b]) if a == "" else ("%s %s → %s" % [k, a, b]))
	p["extra"] = extra
	# Uses that grow with the level (Rage, Second Wind, Ki…): the sheet's counter goes up too, when
	# it's there by that name and holds the old level's number (anything else is left as it is).
	var res := []
	for k in at.get("extra", {}):
		var names: Array = USES.get(k, [])
		var a := str(ew.get(k, "")).to_int()
		var b := str(at.extra[k]).to_int()
		if names.is_empty() or b <= a or b >= 100:
			continue
		var own: Array = names.map(func(x): return Multi.own_use(str(x), cname))  # "Channel Divinity (Paladin)", beside a cleric's
		if U.ag(ch, "resources").any(func(r): return str(r.get("name", "")) in own):
			names = own
		for r in U.ag(ch, "resources"):
			if str(r.get("name", "")).to_lower() in names.map(func(x): return str(x).to_lower()) and int(U.num(r.get("max"))) == a:
				res.append({"name": str(r.name), "from": a, "to": b})
				break
	p["res"] = res
	var sp := []
	for pair in [["cantrips", "Cantrips known"], ["known", "Spells known"], ["prepared", "Prepared spells"]]:
		var a := int(was.get(pair[0], 0))
		var b := int(at.get(pair[0], 0))
		if b > a:
			sp.append(("%s %d → %d" % [pair[1], a, b]) if lv > 0 else ("%s: %d" % [pair[1], b]))
	if str(c.get("name", "")).to_lower() == "wizard":
		sp.append("Spellbook: 2 new spells" if lv > 0 else "Spellbook: 6 spells")
	p["spells"] = sp
	var hd := 0  # the hit dice of this size, all classes
	for x in cls:
		if load("res://core/play.gd").class_die(x) == int(p.die) or (load("res://core/play.gd").class_die(x) == 0 and x == c):
			hd += int(U.num(x.get("level")))
	p["hit_dice"] = "Hit dice %d → %d (d%d)" % [hd, hd + 1, p.die]
	var before = slots_for(ch)
	var after = slots_for(ch, ci)
	p["slots"] = ""
	p["slots_after"] = null
	if _caster(ch, c, srd):
		# before null, after not: a subclass caster (an Eldritch Knight) takes a second casting class, and the
		# multiclass table says what it has from now on.
		if after == null or (before != null and not _same_max(before, U.dg(ch, "spellSlots"))):
			p.slots = "Spell slots: check D&D Beyond or your rulebook (the app can't work them out for this class)."
		elif before == null or not _same_max(before, after):
			p.slots = "Spell slots: %s → %s" % [slots_text(before if before != null else U.dg(ch, "spellSlots")), slots_text(after)]
			p.slots_after = after
	return p

# The class tables' numbers that are a counter on the sheet (D&D Beyond's names for them).
const USES := {"Rages": ["Rage"], "Second Wind uses": ["Second Wind"], "Action Surge uses": ["Action Surge"],
	"Indomitable uses": ["Indomitable"], "Channel Divinity uses": ["Channel Divinity"], "Wild Shape uses": ["Wild Shape"],
	"Ki points": ["Ki Points", "Ki"], "Focus points": ["Focus Points", "Monk's Focus"], "Sorcery points": ["Sorcery Points", "Font of Magic"]}

# The class as the free rules write it ("monk" → "Monk"), or as it is.
static func _srd_name(ch: Dictionary, cname: String) -> String:
	for k in data(year(ch)).get("classes", {}):
		if str(k).to_lower() == cname.strip_edges().to_lower():
			return str(k)
	return cname

static func _caster(ch: Dictionary, c: Dictionary, srd: Dictionary) -> bool:
	return c.get("spellcasting") is Dictionary or str(srd.get("caster", "")) != ""

# ---------- hit points ----------

# The hit point maximum with classes[ci] one level up and `die` on its hit die (exact: the engine
# adds CON and anything per level, Dwarven Toughness, say). mods: this level's own (an ASI's +2 CON).
static func max_after(ch: Dictionary, ci: int, die: int, mods: Array = []) -> Array:
	die = counted(ch, die)
	var a := ch.duplicate(true)
	if a.get("hp") is Dictionary:
		a.hp.erase("override")
	var b := a.duplicate(true)
	b.classes[ci]["level"] = int(U.num(b.classes[ci].get("level"))) + 1
	if not (b.get("hp") is Dictionary):
		b["hp"] = {}
	b.hp["base"] = U.num(b.hp.get("base")) + die
	if mods.size():
		if not (b.get("modifiers") is Array):
			b["modifiers"] = []
		for m in mods:
			b.modifiers.append((m as Dictionary).duplicate(true))
	var was := int(Rules.compute(ch).hitPoints.max)
	var add := int(Rules.compute(b).hitPoints.max) - int(Rules.compute(a).hitPoints.max)
	return [was, was + add, add]

# What the hit die counts as: 2024's level gives 1 hit point at least, after CON ("add the total (minimum
# of 1) to your Hit Point maximum", SRD 5.2 page 23), so a 1 with CON −2 counts as 3. SRD 5.1 (page 56)
# has no such least.
static func counted(ch: Dictionary, die: int) -> int:
	return maxi(die, 1 - int(Rules.compute(ch).hitPoints.con)) if die > 0 and year(ch) == "2024" else die

static func average(die: int) -> int:
	return die / 2 + 1

# ---------- slots ----------

# The slots by the class tables: {pact: {level, max} | null, standard: [{level, max}]}, with
# classes[up] one level higher (-1: as it is), or null when the app can't tell (a subclass caster
# like the Eldritch Knight alone, a class outside the free rules).
static func slots_for(ch: Dictionary, up := -1):
	var pact = null
	var std := []  # [class level, divisor, round up, srd]
	var y := year(ch)
	var cls: Array = U.ag(ch, "classes")
	for i in cls.size():
		var c: Dictionary = cls[i]
		var lv := int(U.num(c.get("level"))) + (1 if i == up else 0)
		var srd := srd_class(ch, str(c.get("name", "")))
		var sc = c.get("spellcasting")
		var kind := str(srd.get("caster", ""))
		if lv < 1:
			continue  # being taken now
		if kind != "" and srd.levels[lv] is Dictionary and int(srd.levels[lv].get("cantrips", 0)) == 0 and not U.ag(srd.levels[lv], "slots").any(func(n): return int(n) > 0):
			continue  # no Spellcasting yet (a 2014 paladin or ranger at 1): "from more than one class" doesn't count it
		if sc is Dictionary and bool(sc.get("pact", false)) or kind == "pact":
			if srd.is_empty() or not (srd.levels[lv] is Dictionary):
				return null
			var row: Array = srd.levels[lv].get("slots", [])
			for j in row.size():
				if int(row[j]) > 0:
					pact = {"level": j + 1, "max": int(row[j])}
			continue
		# (A PDF doesn't say how a class counts: half for a paladin or a ranger, and unknown for a subclass's spells.)
		var pdf := str(U.dg(ch, "meta").get("source", "")) == "dndbeyond-pdf"
		if sc is Dictionary and kind == "" and pdf:
			return null
		if sc is Dictionary and not (kind == "half" and pdf):
			std.append([lv, U.num(sc.get("multiclassDivisor", 1)), bool(sc.get("multiclassRoundUp", false)), srd if kind != "" else {}])
		elif kind != "":
			std.append([lv, 1.0 if kind == "full" else 2.0, y == "2024", srd])
	var rows := []
	if std.size() == 1:
		var s: Array = std[0]
		if (s[3] as Dictionary).is_empty():
			return null  # a subclass caster alone: its own table isn't in the free rules
		var lvd = s[3].levels[s[0]]
		rows = lvd.get("slots", []) if lvd is Dictionary else []
	elif std.size() > 1:
		var cl := 0
		for s in std:
			var f: float = float(s[0]) / maxf(1.0, float(s[1]))
			cl += ceili(f) if s[2] else floori(f)
		rows = MC_SLOTS[mini(20, cl)]
	var standard := []
	for j in rows.size():
		if int(rows[j]) > 0:
			standard.append({"level": j + 1, "max": int(rows[j])})
	return {"pact": pact, "standard": standard}

static func _same_max(a: Dictionary, b: Dictionary) -> bool:
	var pa = a.get("pact")
	var pb = b.get("pact")
	if (pa is Dictionary) != (pb is Dictionary):
		return false
	if pa is Dictionary and (int(U.num(pa.level)) != int(U.num(pb.level)) or int(U.num(pa.max)) != int(U.num(pb.max))):
		return false
	var sa := U.ag(a, "standard").map(func(s): return "%d:%d" % [int(U.num(s.level)), int(U.num(s.max))])
	var sb := U.ag(b, "standard").filter(func(s): return int(U.num(s.get("max"))) > 0).map(func(s): return "%d:%d" % [int(U.num(s.level)), int(U.num(s.max))])
	return sa == sb

static func slots_text(s: Dictionary) -> String:
	var bits := []
	if s.get("pact") is Dictionary:
		bits.append("%d pact (level %d)" % [int(s.pact.max), int(s.pact.level)])
	var std := U.ag(s, "standard")
	if std.size():
		bits.append(" ".join(std.map(func(x): return str(int(x.max)))) + (" (levels 1–%d)" % int(std[-1].level) if int(std[-1].level) > 1 else " (level 1)"))
	return ", ".join(bits) if bits.size() else "none"

# ---------- feats ----------

# The feats this character can take now, the free rules' and their book's: at level 4 (an Ability Score
# Improvement) and at 19 (an Epic Boon) alike "another feat of your choice for which you qualify" (SRD
# 5.2; Duet, 2026-12-23: only the general ones, only the boons), 2014 Grappler. The boons first at 19,
# then general, origin, fighting styles. [{name, type, text, asi, prereq}], Magic Initiate once a list.
static func feats(ch: Dictionary, kind: String, to_total: int) -> Array:
	return _feats(ch, kind, to_total).filter(func(f): return lacks(ch, f) == "")

# The ones of their level they don't qualify for, by a score or a feature: ["Grappler (STR or DEX 13)"].
static func feats_missed(ch: Dictionary, kind: String, to_total: int) -> Array:
	return _feats(ch, kind, to_total).filter(func(f): return lacks(ch, f) != "").map(func(f): return "%s (%s)" % [f.name, lacks(ch, f)])

const FEAT_ORDER := ["general", "origin", "fighting-style", "epic-boon"]

static func _feats(ch: Dictionary, kind: String, to_total: int) -> Array:
	var groups := {}
	for f in data(year(ch)).get("feats", []):
		var tp := str(f.get("type", "general")) if year(ch) == "2024" else "general"
		if int(f.get("min_level", 0)) > to_total or str(f.name) == "Ability Score Improvement":  # (the + buttons are that one)
			continue
		if not groups.has(tp):
			groups[tp] = []
		for n in feat_names(str(f.name)):
			if has_feat(ch, n) and not (f.get("again", false) and n == f.name):
				continue  # once only; Magic Initiate again with another list
			var e: Dictionary = f.duplicate()
			e["name"] = n
			groups[tp].append(e)
	var out := []
	for tp in (["epic-boon"] if kind == "boon" else []) + FEAT_ORDER + groups.keys():
		out += groups.get(tp, [])
		groups.erase(tp)
	return out

# What a feat goes by here: Magic Initiate is picked with its list (SRD 5.2).
static func feat_names(n: String) -> Array:
	return {"Magic Initiate": ["Magic Initiate (Cleric)", "Magic Initiate (Druid)", "Magic Initiate (Wizard)"], "Two Weapon Fighting": ["Two-Weapon Fighting"]}.get(n, [n])

static func has_feat(ch: Dictionary, n: String) -> bool:
	var plain := func(x) -> String: return str(x).to_lower().replace("-", " ").strip_edges()
	return U.ag(ch, "features").any(func(f): return f is Dictionary and plain.call(f.get("name", "")) == plain.call(n))

# What a feat asks for that the character hasn't got, "" when they qualify. A book's own words for it
# can't be checked here: the window shows them.
static func lacks(ch: Dictionary, f: Dictionary) -> String:
	var needs := U.dg(f, "needs")
	var scores := U.dg(needs, "scores")
	if scores.size():
		var ab: Dictionary = Rules.compute(ch).abilities
		if not Rules.ABILS.any(func(a): return scores.has(Rules.FULL[a]) and int(ab[a].score) >= int(scores[Rules.FULL[a]])):
			return str(f.get("prereq", ""))
	var style: bool = str(f.get("type", "")) == "fighting-style" and year(ch) == "2024"
	var feature := "Fighting Style" if style else str(needs.get("feature", ""))
	if feature != "" and not _has_class_feature(ch, feature):
		return "the %s feature" % feature
	return ""

# "Fighting Style" (2024: a Fighter's first level, a Paladin's and a Ranger's second) or "Spellcasting"
# (a warlock's is Pact Magic, another feature).
static func _has_class_feature(ch: Dictionary, what: String) -> bool:
	if U.ag(ch, "features").any(func(f): return f is Dictionary and (str(f.get("name", "")).begins_with(what) or str(f.get("source", "")) == what)):
		return true
	for c in U.ag(ch, "classes"):
		if what == "Spellcasting" and c.get("spellcasting") is Dictionary and not c.spellcasting.get("pact", false):
			return true
		if what == "Fighting Style" and int(U.num(c.get("level"))) >= int({"Fighter": 1, "Paladin": 2, "Ranger": 2}.get(_srd_name(ch, str(c.get("name", ""))), 99)):
			return true
	return false

# The most a score may come to by a feat: 30 by an Epic Boon, 20 by any other and by the Ability Score
# Improvement, at level 19 too (both years; Duet, 2026-12-23). In 2014 a manual or tome also raises that
# score's own maximum by 2 ("as does your maximum for that score", SRD 5.1).
static func feat_cap(ch: Dictionary, name: String, ab := "") -> int:
	var cap := 30 if year(ch) == "2024" and name.strip_edges().to_lower().begins_with("boon of") else 20
	for f in data(year(ch)).get("feats", []):
		if str(f.name).to_lower() == name.strip_edges().to_lower():
			cap = int(U.dg(f, "asi").get("max", 30 if str(f.get("type", "")) == "epic-boon" else 20))
			break
	if ab != "" and year(ch) != "2024":
		cap = maxi(cap, Rules.score_cap(ch, ab))
	return cap

# ---------- doing it ----------

# choice: {die (what the hit die gave), how ("roll" | "own" | "avg" | "max"), text (the roll, said),
# up: {strength: 2} (the ability scores), feat: {name, text} | {}, why (the scores' source), join (a
# class the character hasn't got, taken now: ci isn't looked at), skill and tool (the one that class's
# first level lets you pick; none: the app's pick), picks: {style: ["Defense"], …} (core/maker.gd asks),
# swap: {gone, new, picks} (core/swap_option.gd)}
static func apply(ch: Dictionary, ci: int, choice: Dictionary) -> Dictionary:
	var join := str(choice.get("join", ""))
	if join != "":
		ci = Multi.join(ch, join)
	var p := plan(ch, ci)
	if not p.ok:
		if join != "" and ci >= 0:
			ch.classes.remove_at(ci)
		return {}
	var to := int(p.to)
	var id := "lu-%d-%d" % [int(p.total_to), Time.get_ticks_msec()]
	var hp: Array = max_after(ch, ci, int(choice.get("die", 0)))
	var counts := counted(ch, int(choice.get("die", 0)))  # before this level's own CON
	var rec := {"id": id, "class": p["class"], "from": int(p.from), "to": to, "total": int(p.total_to), "die": counts,
		"how": str(choice.get("how", "")), "text": str(choice.get("text", "")), "hp_add": int(hp[2]), "mods": [], "features": [],
		"slots_before": U.dg(ch, "spellSlots").duplicate(true), "slots_after": p.slots_after, "at": Time.get_datetime_string_from_system(true), "spells": [], "new_res": []}
	var why := str(choice.get("why", "Level %d: Ability Score Improvement" % int(p.total_to)))
	var up: Dictionary = choice.get("up", {}) if choice.get("up") is Dictionary else {}
	for a in up:
		if int(up[a]) > 0:
			rec.mods.append({"type": "bonus", "subType": "%s-score" % str(a), "value": int(up[a]), "source": why, "levelUp": id})
	if p.joins:
		_gain(rec, p.gains, choice)
	rec["res"] = p.res.duplicate(true)
	if not U.dg(choice, "picks").is_empty():
		rec["picks"] = choice.picks
	var sub := str(choice.get("sub", "")).strip_edges()
	if sub != "":
		rec["sub_set"] = sub
		rec["sub_since"] = int(p.sub_since)
		for o in p.choose_sub:
			if str(o.name) == sub:
				for f in o.features:
					_sub_into(rec, [f], "%s %d" % [sub, int(f.get("lv", to))])
		var own := Book.find("subclasses", year(ch), sub, _srd_name(ch, str(p["class"])))
		if not own.is_empty():
			rec["sub_book"] = own
	_feat_into(ch, rec, U.dg(choice, "feat"))
	var with_feat := Swap.beside(ch, rec)  # what comes for an option given up isn't what the feat brings already
	for f in p.features:
		rec.features.append({"name": str(f.name), "source": "%s %d" % [p["class"], to], "kind": "class", "level": to, "description": str(f.get("text", "")), "levelUp": id})
	_sub_into(rec, p.sub_features, "%s %d" % [p.sub_name, to])
	# The wizard's fill-ins the player ticked (core/fill_in.gd builds): with this level, so − takes
	# them back and a Refresh redoes them with it.
	for b in choice.get("fills", []):
		if b is Dictionary:
			_fill_into(rec, b)
	# A character made in the app (core/maker.gd): what the level's features add as numbers and uses, and
	# its species' spells. D&D Beyond's characters get theirs from D&D Beyond, but for a class taken here.
	if ch.get("made") is Dictionary or ch.classes[ci].get("joined", false):
		# One option given up for another first: the level's own choices are made without it.
		var swap := Swap.good(with_feat, ci, to, choice.get("swap"), U.ag(U.dg(choice, "picks"), "pact"))
		var now := ch
		if swap.size():
			rec["swap"] = swap
			now = Swap.done(with_feat, ci, swap, rec)
		load("res://core/maker.gd").grow(now, rec)
	# With this level's scores in: an ASI's +2 CON gives one more a level, all levels (both years;
	# Duet's six-area check, 2026-12-17: a hand-set maximum missed it, and the toast said less).
	rec["hp_add"] = int(max_after(ch, ci, counts, rec.mods)[2])
	do_record(ch, rec)
	mark_asked(ch, int(p.total_to))
	return rec

# The level's feat on its record: {name, text}, or {} for none.
static func _feat_into(ch: Dictionary, rec: Dictionary, feat: Dictionary) -> void:
	var Mk = load("res://core/maker.gd")
	var at := "Feat (level %d)" % int(rec.total)
	var known: Dictionary = Mk.feat_of(year(ch), str(feat.get("name", "")))
	if known.get("part") is Dictionary:  # one from their book, with what the app runs of it
		_fill_into(rec, FillIn.placed(known.part, at))
	elif year(ch) == "2024" and str(known.get("type", "")) in ["origin", "fighting-style"]:
		Mk.level_feat(ch, rec, known, str(feat.name))
	elif str(feat.get("name", "")) != "":
		rec.features.append({"name": str(feat.name), "source": at, "kind": "feat", "description": str(feat.get("text", "")), "levelUp": str(rec.id)})

# A level's record before it's taken, for its choices (core/maker.gd asks): what a new class trains you in
# (mods), the picks so far, and what the level's feat brings, so nothing is offered twice. Only to look.
static func so_far(ch: Dictionary, p: Dictionary, mods: Array, picks: Dictionary, feat: Dictionary) -> Dictionary:
	var rec := {"id": "look", "from": int(p.from), "to": int(p.to), "total": int(p.total_to), "sub_since": int(p.get("sub_since", p.to)), "mods": mods.duplicate(), "picks": picks, "features": [], "spells": [], "new_res": []}
	if str(p.asi) != "" and feat.size():
		var who := ch.duplicate()  # a feat's spell makes one of theirs ready: not yet
		who["spells"] = U.ag(ch, "spells").duplicate(true)
		_feat_into(who, rec, feat)
	return rec

# What a new class's first level trains you in (core/multiclass.gd gains), on the record.
static func _gain(rec: Dictionary, g: Dictionary, choice: Dictionary) -> void:
	var subs: Array = g.prof.duplicate()
	for pair in [["skill", "skills"], ["tool", "tools"]]:
		var want := str(choice.get(pair[0], ""))
		if not want in g[pair[1]]:
			want = str(g[pair[0]])
		if want != "":
			subs.append(want)
			rec[pair[0]] = want
	for x in subs:
		rec.mods.append({"type": "proficiency", "subType": str(x), "value": null, "ability": null, "source": rec["class"], "from": rec["class"], "levelUp": rec.id})

# A subclass's features at a level: the free rules' words, or a book's with what the app runs of them.
static func _sub_into(rec: Dictionary, features: Array, source: String) -> void:
	for f in features:
		if f.get("part") is Dictionary:
			_fill_into(rec, FillIn.placed(f.part, source))
		else:
			rec.features.append({"name": str(f.name), "source": source, "kind": "class", "level": int(rec.to), "description": str(f.get("text", "")), "levelUp": str(rec.id)})

# A fill-in (core/fill_in.gd build) as part of record rec: its feature, spell, modifiers and counters,
# marked with the level-up's id. What it added: {features, spells, mods, new_res}.
static func _fill_into(rec: Dictionary, b: Dictionary) -> Dictionary:
	var id := str(rec.id)
	var got := {"features": [], "spells": [], "mods": [], "new_res": []}
	if b.get("feature") is Dictionary:
		var f: Dictionary = b.feature.duplicate(true)
		f["levelUp"] = id
		f["level"] = int(rec.get("to", b.get("level", 1)))
		got.features.append(f)
	if b.get("spell") is Dictionary:
		var sp: Dictionary = b.spell.duplicate(true)
		sp["levelUp"] = id
		got.spells.append(sp)
	for m in b.get("mods", []):
		var mm: Dictionary = (m as Dictionary).duplicate(true)
		mm["levelUp"] = id
		got.mods.append(mm)
	for r in b.get("resources", []):
		var rr: Dictionary = (r as Dictionary).duplicate(true)
		rr["levelUp"] = id
		got.new_res.append(rr)
	for k in got:
		if not (rec.get(k) is Array):
			rec[k] = []
		rec[k].append_array(got[k])
	return got

# A fill-in the wizard found for a level-up (ui/level_up.gd asked: tie {class, to}) and the player
# said Yes to in the chat after the window closed: put on with that level's record, so − takes it
# back and a Refresh redoes it with the level. False when that level hasn't been taken (then it goes
# on as any fill-in does).
static func tie_fill(ch: Dictionary, tie: Dictionary, b: Dictionary) -> bool:
	var rec := {}
	for r in U.ag(ch, "levelUps"):
		if str(r.get("class", "")).to_lower() == str(tie.get("class", "")).to_lower() and int(r.get("to", 0)) == int(tie.get("to", 0)):
			rec = r
	if rec.is_empty():
		return false
	var got := _fill_into(rec, b)
	if not (ch.get("modifiers") is Array):
		ch["modifiers"] = []
	for m in got.mods:
		ch.modifiers.append((m as Dictionary).duplicate(true))
	for pair in [["features", "features"], ["resources", "new_res"], ["spells", "spells"]]:
		if not (ch.get(pair[0]) is Array):
			ch[pair[0]] = []
		for e in got[pair[1]]:
			if not ch[pair[0]].any(func(x): return x is Dictionary and str(x.get("name", "")).to_lower() == str(e.get("name", "")).to_lower()):
				ch[pair[0]].append((e as Dictionary).duplicate(true))
	FillIn.regrow(ch)
	return true

# Puts a record's level-up on the character (also on a refreshed one: replay()).
static func do_record(ch: Dictionary, rec: Dictionary) -> bool:
	var ci := _class_at(ch, str(rec.get("class", "")), int(rec.get("from", 0)))
	if ci < 0 and int(rec.get("from", 0)) == 0:  # taken here, and D&D Beyond doesn't have it yet
		ci = Multi.join(ch, str(rec.get("class", "")))
	if ci < 0:
		return false
	ch.classes[ci]["level"] = int(rec.to)
	if str(rec.get("sub_set", "")) != "":
		ch.classes[ci]["subclass"] = str(rec.sub_set)
	if rec.get("sub_book") is Dictionary:
		Book.carry(ch, rec.sub_book)
	if ch.classes[ci].get("joined", false):
		load("res://core/maker.gd").casting(ch, ci)
	var skip := {}  # the swap's own, when what it gives up isn't there (a Refresh, changed on D&D Beyond)
	if rec.get("swap") is Dictionary:
		rec.swap["took"] = Swap.off(ch, str(rec.swap.key), str(rec.swap.gone))
		if rec.swap.took.is_empty():
			skip = U.dg(rec.swap, "put")
	_set_uses(ch, rec.get("res", []), "to")
	if not (ch.get("hp") is Dictionary):
		ch["hp"] = {"base": 0, "bonus": 0, "override": null}
	ch.hp["base"] = U.num(ch.hp.get("base")) + int(rec.die)
	if ch.hp.get("override") != null:
		ch.hp["override"] = U.num(ch.hp.override) + int(rec.hp_add)
	if not (ch.get("modifiers") is Array):
		ch["modifiers"] = []
	for m in _but(rec, "mods", skip):
		ch.modifiers.append((m as Dictionary).duplicate(true))
	if not (ch.get("features") is Array):
		ch["features"] = []
	var have := {}
	for f in ch.features:
		if f is Dictionary:
			have["%s|%s" % [str(f.get("name", "")), str(f.get("source", ""))]] = true
	for f in _but(rec, "features", skip):
		if not have.has("%s|%s" % [str(f.get("name", "")), str(f.get("source", ""))]):
			ch.features.append((f as Dictionary).duplicate(true))
	for pair in [["resources", "new_res"], ["spells", "spells"]]:
		if not (ch.get(pair[0]) is Array):
			ch[pair[0]] = []
		for e in _but(rec, pair[1], skip):
			# (An invocation's own row of a spell, "apart", stands beside the same spell known another way, another
			# invocation's too: Eldritch Sight's Detect Magic, and the ritual in a Book of Ancient Secrets.)
			if not ch[pair[0]].any(func(x): return str(x.get("name", "")).to_lower() == str(e.get("name", "")).to_lower() and x.get("apart", false) == e.get("apart", false) \
					and (not e.get("apart", false) or str(x.get("source", "")) == str(e.get("source", "")))):
				ch[pair[0]].append((e as Dictionary).duplicate(true))
	FillIn.regrow(ch)
	if rec.get("swap") is Dictionary:  # an invocation given up may have brought a skill that's doubled
		rec["moved"] = load("res://core/maker.gd").keep_expertise(ch)
	if rec.get("slots_after") is Dictionary:
		_set_slots(ch, rec.slots_after)
	if not (ch.get("levelUps") is Array):
		ch["levelUps"] = []
	if not ch.levelUps.any(func(r): return str(r.get("id", "")) == str(rec.id)):
		ch.levelUps.append(rec)
	return true

# A record's list without its places from skip[k][0] up to skip[k][1].
static func _but(rec: Dictionary, k: String, skip: Dictionary) -> Array:
	var all: Array = rec.get(k, [])
	return all.slice(0, int(skip[k][0])) + all.slice(int(skip[k][1])) if skip.has(k) else all

static func _set_uses(ch: Dictionary, res: Array, side: String) -> void:
	for x in res:
		for r in U.ag(ch, "resources"):
			if str(r.get("name", "")) == str(x.name):
				r["max"] = int(x[side])
				r["used"] = mini(int(U.num(r.get("used"))), int(x[side]))

static func _class_at(ch: Dictionary, cname: String, lv: int) -> int:
	var cls: Array = U.ag(ch, "classes")
	for i in cls.size():
		if str(cls[i].get("name", "")).to_lower() == cname.to_lower() and int(U.num(cls[i].get("level"))) == lv:
			return i
	return -1

# New maximums; what was spent stays spent (up to the new maximum), a new slot level starts full.
static func _set_slots(ch: Dictionary, s: Dictionary) -> void:
	var old := U.dg(ch, "spellSlots")
	var out := {"pact": null, "standard": []}
	if s.get("pact") is Dictionary:
		var used := 0
		if old.get("pact") is Dictionary:
			used = int(U.num(old.pact.get("used")))
		out.pact = {"level": int(s.pact.level), "max": int(s.pact.max), "used": mini(used, int(s.pact.max))}
	for x in U.ag(s, "standard"):
		out.standard.append({"level": int(x.level), "max": int(x.max), "used": 0})
	ch["spellSlots"] = out
	load("res://core/play.gd").keep_spent(ch, U.ag(old, "standard"))

# The last level-up of classes[ci] made in the app (the one − takes back), or {}.
static func last_of(ch: Dictionary, ci: int) -> Dictionary:
	var cls: Array = U.ag(ch, "classes")
	if ci < 0 or ci >= cls.size():
		return {}
	var c: Dictionary = cls[ci]
	var recs: Array = U.ag(ch, "levelUps")
	for i in range(recs.size() - 1, -1, -1):
		var r: Dictionary = recs[i]
		if str(r.get("class", "")).to_lower() == str(c.get("name", "")).to_lower() and int(r.get("to", 0)) == int(U.num(c.get("level"))):
			return r
	return {}

# The newest level-up made here that the character still has, whatever its class, or {}. With two classes,
# only this one can be taken back: slots, the proficiency bonus and a species' spells follow the order.
static func newest(ch: Dictionary) -> Dictionary:
	var recs: Array = U.ag(ch, "levelUps")
	for i in range(recs.size() - 1, -1, -1):
		if _class_at(ch, str(recs[i].get("class", "")), int(recs[i].get("to", 0))) >= 0:
			return recs[i]
	return {}

# Takes back the last level-up of classes[ci] made here: the level, its hit points, scores, feat,
# features and slots (a class taken here goes with its first level). False when that level didn't come
# from the app, or another class's came after it.
static func undo(ch: Dictionary, ci: int) -> bool:
	var r := last_of(ch, ci)
	if r.is_empty() or str(r.get("id", "")) != str(newest(ch).get("id", "")):
		return false
	var id := str(r.id)
	ch.classes[ci]["level"] = int(r.from)
	if str(r.get("sub_set", "")) != "":
		ch.classes[ci]["subclass"] = null
	_set_uses(ch, r.get("res", []), "from")
	ch.hp["base"] = maxf(0.0, U.num(ch.hp.get("base")) - int(r.die))
	if ch.hp.get("override") != null:
		ch.hp["override"] = U.num(ch.hp.override) - int(r.hp_add)
	ch["modifiers"] = U.ag(ch, "modifiers").filter(func(m): return str(m.get("levelUp", "")) != id)
	ch["features"] = U.ag(ch, "features").filter(func(f): return str(f.get("levelUp", "")) != id)
	ch["resources"] = U.ag(ch, "resources").filter(func(r): return str(r.get("levelUp", "")) != id)
	ch["spells"] = U.ag(ch, "spells").filter(func(x): return str(x.get("levelUp", "")) != id)
	if r.get("swap") is Dictionary:
		Swap.back(ch, r.swap)
		for x in U.ag(r, "moved"):
			for m in U.ag(ch, "modifiers"):
				if str(m.get("type", "")) == "expertise" and str(m.get("source", "")) == "Expertise" and str(m.get("subType", "")) == x[1]:
					m["subType"] = x[0]
	FillIn.regrow(ch)
	if r.get("slots_after") is Dictionary and r.get("slots_before") is Dictionary:
		var before: Dictionary = r.slots_before
		_set_slots(ch, before)
	ch["levelUps"] = U.ag(ch, "levelUps").filter(func(x): return str(x.get("id", "")) != id)
	if int(r.from) == 0:
		ch.classes.remove_at(ci)
	load("res://core/maker.gd").shrink(ch)
	if asked(ch) >= int(r.get("total", 0)):
		ch.identity["levelAsked"] = int(r.get("total", 1)) - 1
	# Hurt no more than the new maximum allows.
	var mx := int(Rules.compute(ch).hitPoints.max)
	if ch.get("state") is Dictionary and U.num(ch.state.get("damage")) > mx:
		ch.state["damage"] = mx
	return true

# After a Refresh from D&D Beyond (core/refresh.gd): the app's level-ups that D&D Beyond doesn't have
# yet (its class still at the level the record started from) are done again; the rest are dropped
# (D&D Beyond has that level now, with its own hit points and choices).
static func replay(old: Dictionary, out: Dictionary) -> Array:
	var kept := []
	out["levelUps"] = []
	for r in U.ag(old, "levelUps"):
		if r is Dictionary and do_record(out, r):
			kept.append(r)
	return kept
