# D&D Beyond's character sheet PDF -> our format ("dndv-character" v1).
# For a character whose D&D Beyond page is private, so the link import can't fetch it (a player's,
# 2026-12-08): the player exports the sheet as a PDF, the laptop lists its words with their places
# (pdftotext -bbox; tools/pdf_to_dndv.gd) and this file builds the character from them. D&D Beyond
# prints every character, 2014 or 2024, on the same layout with no form fields, so each value is
# found by the printed label next to it; the pages' order varies (features and gear can share one).
# The PDF has only final numbers: the character is rebuilt from them (scores, proficiencies, gear
# from the SRD lists) and the rules engine works its numbers out again (`convert` returns both);
# what the engine can't explain is kept as a bonus "from the PDF" and listed in meta.warnings.
# Spells come without their text or damage: the PDF lists only name, time, range and duration.
extends RefCounted

const U := preload("res://core/util.gd")
const Rules := preload("res://core/engine.gd")
const SRD := preload("res://core/srd_items.gd")
const ImportDDB := preload("res://core/import_ddb.gd")

const ABIL := ["str", "dex", "con", "int", "wis", "cha"]
const LABEL := {"str": "STRENGTH", "dex": "DEXTERITY", "con": "CONSTITUTION", "int": "INTELLIGENCE", "wis": "WISDOM", "cha": "CHARISMA"}
const SAVE_NAME := {"str": "Strength", "dex": "Dexterity", "con": "Constitution", "int": "Intelligence", "wis": "Wisdom", "cha": "Charisma"}
const HIT_DIE := {"Barbarian": 12, "Fighter": 10, "Paladin": 10, "Ranger": 10, "Sorcerer": 6, "Wizard": 6}
const SUBCLASS_FEATURE := ["Martial Archetype", "Otherworldly Patron", "Primal Path", "Sacred Oath", "Divine Domain", "Arcane Tradition",
	"Roguish Archetype", "Monastic Tradition", "Ranger Archetype", "Ranger Conclave", "Druid Circle", "Bard College", "Sorcerous Origin",
	"Artificer Specialist"]
const TIME := {"A": "action", "BA": "bonus action", "R": "reaction", "m": "minute", "h": "hour"}
const FROM := "D&D Beyond's PDF"

# ---------- words and lines ----------

# pdftotext -bbox's XHTML -> one array of words per page: {x, y, r, b, t} (left, top, right, bottom, text).
static func pages_from_bbox(html: String) -> Array:
	var re := RegEx.create_from_string("<word xMin=\"([-\\d.]+)\" yMin=\"([-\\d.]+)\" xMax=\"([-\\d.]+)\" yMax=\"([-\\d.]+)\">([^<]*)</word>")
	var pages := []
	var chunks := html.split("<page ")
	for i in range(1, chunks.size()):
		var words := []
		for m in re.search_all(chunks[i]):
			words.append({"x": float(m.get_string(1)), "y": float(m.get_string(2)), "r": float(m.get_string(3)), "b": float(m.get_string(4)),
				"t": m.get_string(5).replace("&lt;", "<").replace("&gt;", ">").replace("&quot;", "\"").replace("&apos;", "'").replace("&amp;", "&")})
		pages.append(words)
	return pages

# Words in reading lines: the same top (within 2 pt) and close together (a gap under 6 pt).
static func _lines(words: Array) -> Array:
	var ws := words.duplicate()
	ws.sort_custom(func(a, b): return a.y < b.y or (a.y == b.y and a.x < b.x))
	var lines := []
	for w in ws:
		var put := false
		for l in lines:
			var last: Dictionary = l.w[-1]
			if absf(last.y - w.y) < 2.0 and w.x - last.r > -0.5 and w.x - last.r < 6.0:
				l.w.append(w)
				l.r = w.r
				l.b = maxf(l.b, w.b)
				l.t += " " + w.t
				put = true
				break
		if not put:
			lines.append({"x": w.x, "y": w.y, "r": w.r, "b": w.b, "t": w.t, "w": [w]})
	return _order(lines)

# Top to bottom; lines less than 2.5 pt apart are one row, left to right.
static func _order(ls: Array) -> Array:
	ls.sort_custom(func(a, b): return a.y < b.y)
	var out := []
	var row := []
	for l in ls:
		if row.size() and l.y - row[0].y >= 2.5:
			row.sort_custom(func(a, b): return a.x < b.x)
			out += row
			row = []
		row.append(l)
	row.sort_custom(func(a, b): return a.x < b.x)
	return out + row

static func _page(words: Array) -> Dictionary:
	return {"words": words, "lines": _lines(words)}

# Where a printed label is ({x, y, r, b}), or {}: its words in a row, first found inside `box`
# ([x0, y0, x1, y1], the label's top left corner).
static func _label(pg: Dictionary, text: String, box := []) -> Dictionary:
	var want := text.split(" ")
	for l in pg.lines:
		var ws: Array = l.w
		for i in ws.size() - want.size() + 1:
			var ok := true
			for j in want.size():
				if ws[i + j].t != want[j]:
					ok = false
					break
			if not ok:
				continue
			var w0: Dictionary = ws[i]
			if box.size() == 4 and not (w0.x >= box[0] and w0.y >= box[1] and w0.x < box[2] and w0.y < box[3]):
				continue
			return {"x": w0.x, "y": w0.y, "r": ws[i + want.size() - 1].r, "b": w0.b}
	return {}

static func _lines_in(pg: Dictionary, x0: float, y0: float, x1: float, y1: float) -> Array:
	return _lines(pg.words.filter(func(w): return w.x >= x0 and w.x < x1 and w.y >= y0 and w.y < y1))

# The text inside a box: its lines top to bottom, joined by `sep`.
static func _txt(pg: Dictionary, x0: float, y0: float, x1: float, y1: float, sep := " ") -> String:
	return sep.join(_lines_in(pg, x0, y0, x1, y1).map(func(l): return l.t))

# The text in a box placed from a label's top left corner, or "" when the label isn't there.
static func _by(pg: Dictionary, label: String, dx0: float, dy0: float, dx1: float, dy1: float, box := [], sep := " ") -> String:
	var lab := _label(pg, label, box)
	if lab.is_empty():
		return ""
	return _txt(pg, lab.x + dx0, lab.y + dy0, lab.x + dx1, lab.y + dy1, sep)

# A box's text as paragraphs: a gap of more than one empty line starts a new one.
static func _para(pg: Dictionary, x0: float, y0: float, x1: float, y1: float) -> Variant:
	var out := ""
	var prev = null
	for l in _lines_in(pg, x0, y0, x1, y1):
		if prev != null:
			out += "\n\n" if l.y - prev.y > 2.0 * maxf(4.0, prev.b - prev.y) else " "
		out += l.t
		prev = l
	return out if out != "" else null

static func _int(s) -> Variant:
	var t := str(s).replace(",", "").replace("+", "").replace("−", "-").strip_edges()
	return int(t) if t.is_valid_int() else null

static func _html(s: String) -> String:
	if s == "":
		return ""
	return "<p>" + s.replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;").replace("\n\n", "</p><p>") + "</p>"

static func _mod(type: String, sub: String, value = null, ability = null, restriction = null, from := FROM) -> Dictionary:
	return {"source": from, "from": from, "type": type, "subType": sub, "value": value, "ability": ability, "dice": null,
		"restriction": restriction, "requiresAttunement": false}

# ---------- the pages ----------

# Page 1: the numbers. Every box is placed from its label (offsets measured on D&D Beyond's PDFs, 2026-12).
static func _read_main(pg: Dictionary) -> Dictionary:
	var s := {"saves": {}, "saveProf": {}, "skills": {}, "skillMark": {}, "scores": {}, "passives": {}, "attacks": []}
	s.name = _by(pg, "CHARACTER NAME", -40, -30, 175, -1)
	s.classes = _by(pg, "CLASS & LEVEL", -5, -16, 195, -1)
	s.player = _by(pg, "PLAYER NAME", -5, -16, 140, -1)
	s.species = _by(pg, "SPECIES", -5, -16, 108, -1)
	s.background = _by(pg, "BACKGROUND", -5, -16, 92, -1)
	s.xp = _by(pg, "EXPERIENCE POINTS", -5, -16, 130, -1)
	for a in ABIL:
		s.scores[a] = _int(_by(pg, LABEL[a], -25, 8, 50, 32))
	var stm := _label(pg, "Saving Throw Modifiers")
	var bottom: float = stm.y if stm.size() else 230.0
	for a in ABIL:
		var lab := _label(pg, SAVE_NAME[a], [120, 110, 200, bottom])
		if lab.size():
			s.saves[a] = _int(_txt(pg, lab.x - 22, lab.y - 3, lab.x - 2, lab.y + 5))
			s.saveProf[a] = _txt(pg, lab.x - 36, lab.y - 3, lab.x - 22, lab.y + 5) != ""
	var st := _label(pg, "SAVING THROWS")
	var sk := _label(pg, "SKILLS")
	for row in Rules.SKILLS:
		var lab := _label(pg, row[2], [120, st.get("y", 270.0), 200, sk.get("y", 600.0)])
		if lab.size():
			s.skills[row[0]] = _int(_txt(pg, lab.x - 22, lab.y - 2, lab.x - 2, lab.y + 5))
			s.skillMark[row[0]] = _txt(pg, lab.x - 36, lab.y - 2, lab.x - 22, lab.y + 5)
	s.ac = _int(_by(pg, "ARMOR", -15, 6, 40, 36, [300, 100, 400, 220]))
	s.init = _int(_by(pg, "INITIATIVE", -20, -36, 50, -4))
	s.hp = _int(_by(pg, "Max HP", -10, 6, 40, 38))
	s.hpNow = _int(_by(pg, "Current HP", -5, 6, 50, 38))
	s.temp = _int(_by(pg, "Temp HP", -5, 6, 50, 38))
	s.hitDice = _by(pg, "Total", 10, -8, 70, 6)
	s.pb = _int(_by(pg, "PROFICIENCY BONUS", -60, -6, -3, 8))
	s.speed = _by(pg, "SPEED", -75, -45, 105, -3, [], "\n")
	s.defenses = _by(pg, "DEFENSES", -75, -40, 108, -2)
	if stm.size():
		s.saveMods = _txt(pg, stm.x - 20, stm.y + 6, stm.x + 110, stm.y + 52)
	s.profs = _by(pg, "PROFICIENCIES & TRAINING", -45, -165, 160, -2, [], "\n")
	s.senses = _by(pg, "SENSES", -90, -50, 100, -2, [], "\n")
	for p in ["perception", "insight", "investigation"]:
		s.passives[p] = _int(_by(pg, "PASSIVE " + p.to_upper(), -45, -6, -3, 8))
	# Weapon attacks and attack cantrips: NAME | HIT | DAMAGE/TYPE | NOTES.
	var dmg := _label(pg, "DAMAGE/TYPE")
	var end := _label(pg, "WEAPON ATTACKS & CANTRIPS")
	if dmg.size():
		var box := [0, dmg.y - 3, 600, dmg.y + 3]
		var hn := _label(pg, "NAME", box)
		var hh := _label(pg, "HIT", box)
		var hno := _label(pg, "NOTES", box)
		var y1: float = end.y - 2 if end.size() else dmg.y + 140
		if hn.size() and hh.size() and hno.size():
			for l in _lines_in(pg, hn.x - 5, dmg.y + 6, hh.x - 5, y1):
				s.attacks.append({"name": l.t, "hit": _int(_txt(pg, hh.x - 5, l.y - 5, dmg.x - 5, l.y + 5)),
					"damage": _txt(pg, dmg.x - 5, l.y - 5, hno.x - 5, l.y + 5), "notes": _txt(pg, hno.x - 5, l.y - 5, 600, l.y + 5)})
	return s

# Feature boxes (any page with "FEATURES & TRAITS"): three columns read top to bottom, one after
# another. Lines: "=== FIGHTER FEATURES ===" (a group), "* Second Wind • PHB 72" (a feature),
# "| Archery • PHB" (a choice), "| 1 / Short Rest • 1 Bonus Action" (uses), else description.
static func _feature_lines(pg: Dictionary) -> Array:
	var lab := _label(pg, "FEATURES & TRAITS")
	var top := _label(pg, "CHARACTER NAME")
	if lab.is_empty():
		return []
	var y0: float = top.y + 20 if top.size() else 110.0
	var cols := [[], [], []]
	for l in _lines_in(pg, 0, y0, 612, lab.y - 3):
		cols[0 if l.x < 211 else (1 if l.x < 396 else 2)].append(l)
	var out := []
	for c in cols:
		if c.is_empty():
			continue
		var left: float = c.map(func(l): return l.x).min()
		for l in c:
			out.append({"t": l.t, "indent": l.x - left})
	return out

static func _use_line(body: String) -> Dictionary:
	var re := RegEx.create_from_string("^(?:(\\d+) / ([A-Za-z ]+?))?(?:\\s*•\\s*)?(Special|No Action|\\d+ (?:Action|Bonus Action|Reaction|Minutes?|Hours?))?$")
	var m := re.search(body.strip_edges())
	if m == null or (m.get_string(1) == "" and m.get_string(3) == ""):
		return {}
	var per := m.get_string(2).to_lower()
	var act := m.get_string(3).to_lower()
	act = RegEx.create_from_string("^1 ").sub(act, "")
	return {"max": int(m.get_string(1)) if m.get_string(1) != "" else 0,
		"reset": "short" if per.contains("short") else ("long" if per.contains("long") else ("dawn" if per.contains("dawn") else "other")), "activation": act}

static func _read_features(lines: Array, species: String) -> Dictionary:
	var feats := []
	var group := {"kind": "class", "source": ""}
	var feat = null
	var opt = null
	for l in lines:
		var t: String = l.t
		if t.begins_with("===") and t.ends_with("==="):
			var g := t.trim_prefix("===").trim_suffix("===").strip_edges()
			if g.ends_with(" FEATURES"):
				group = {"kind": "class", "source": g.trim_suffix(" FEATURES").capitalize()}
			elif g.ends_with("TRAITS"):
				group = {"kind": "species", "source": species}
			elif g.begins_with("FEAT"):
				group = {"kind": "feat", "source": "Feat"}
			elif g.contains("BACKGROUND"):
				group = {"kind": "background", "source": g.replace("BACKGROUND", "").strip_edges().capitalize()}
			else:
				group = {"kind": "other", "source": g.capitalize()}
			feat = null
			opt = null
		elif t.begins_with("* "):
			var bits := t.substr(2).split(" • ")
			feat = {"name": bits[0].strip_edges(), "cite": bits[1].strip_edges() if bits.size() > 1 else "", "kind": group.kind,
				"group": group.source, "text": "", "options": [], "use": {}}
			feats.append(feat)
			opt = null
		elif t.begins_with("| ") and feat != null:
			var body := t.substr(2)
			var use := _use_line(body)
			if use.size():
				var on = opt if opt != null and l.indent > 9.0 else feat
				on.use = use
			else:
				var bits := body.split(" • ")
				opt = {"name": bits[0].strip_edges(), "cite": bits[1].strip_edges() if bits.size() > 1 else "", "text": "", "use": {}}
				feat.options.append(opt)
		elif feat != null:
			var on = opt if opt != null else feat
			on.text = (on.text + " " + t).strip_edges()
	return {"features": feats}

# The gear box (any page with "EQUIPMENT" and the NAME / QTY / WEIGHT columns).
static func _read_gear(pg: Dictionary) -> Dictionary:
	var qty: Array = pg.words.filter(func(w): return w.t == "QTY")
	qty.sort_custom(func(a, b): return a.y < b.y or (a.y == b.y and a.x < b.x))
	var lab := _label(pg, "EQUIPMENT", [150, 600, 450, 800])
	if qty.size() < 2 or lab.is_empty():
		return {}
	var top: float = qty[0].y
	var att := qty.filter(func(w): return w.y > top + 20)
	var items := []
	for q in qty.filter(func(w): return absf(w.y - top) < 2):
		# The ATTUNED MAGIC ITEMS table sits under one column's list (the right one).
		var under := att.filter(func(w): return absf(w.x - q.x) < 5)
		var att_y: float = under[0].y if under.size() else 9999.0
		var nm: Array = pg.words.filter(func(w): return w.t == "NAME" and absf(w.y - q.y) < 2 and w.x < q.x)
		var wt: Array = pg.words.filter(func(w): return w.t == "WEIGHT" and absf(w.y - q.y) < 2 and w.x > q.x)
		if nm.is_empty() or wt.is_empty():
			continue
		var nx: float = nm.map(func(w): return w.x).max()
		var wx: float = wt.map(func(w): return w.x).min()
		var last = null
		for l in _lines_in(pg, nx - 3, q.y + 6, q.x - 5, lab.y - 2):
			if absf(l.y - att_y) < 3:
				continue  # the ATTUNED MAGIC ITEMS heading
			var n = _int(_txt(pg, q.x - 5, l.y - 5, wx - 5, l.y + 5))
			if n == null and last != null:
				last.name += " " + l.t  # a long name on two lines
				continue
			var w := _txt(pg, wx - 5, l.y - 5, wx + 50, l.y + 5)
			var lb := RegEx.create_from_string("([\\d.]+)\\s*lb").search(w)
			last = {"name": l.t, "qty": n if n != null else 1, "weight": float(lb.get_string(1)) if lb != null else 0.0, "attuned": l.y > att_y}
			items.append(last)
	var coins := {}
	for c in ["cp", "sp", "ep", "gp", "pp"]:
		var cl := _label(pg, c.to_upper(), [0, top, 45, lab.y])
		coins[c] = _int(_txt(pg, cl.x + 12, cl.y - 6, cl.x + 80, cl.y + 6)) if cl.size() else 0
		if coins[c] == null:
			coins[c] = 0
	var carried := RegEx.create_from_string("([\\d.]+)\\s*lb").search(_by(pg, "WEIGHT CARRIED", -15, 8, 60, 22))
	var enc := RegEx.create_from_string("([\\d.]+)\\s*lb").search(_by(pg, "ENCUMBERED", -15, 8, 60, 22))
	return {"items": items, "coins": coins, "carried": float(carried.get_string(1)) if carried != null else -1.0,
		"encumbered": float(enc.get_string(1)) if enc != null else -1.0}

# The details page: looks, personality, backstory.
static func _read_details(pg: Dictionary) -> Dictionary:
	var d := {}
	for k in ["GENDER", "AGE", "SIZE", "HEIGHT", "WEIGHT", "ALIGNMENT", "FAITH", "SKIN", "EYES", "HAIR"]:
		var v := _by(pg, k, -10, -16, 58, -1, [200, 40, 612, 110])
		d[k.to_lower()] = v if v != "" else null
	var y := 110.0
	for k in ["PERSONALITY TRAITS", "IDEALS", "BONDS", "FLAWS"]:
		var lab := _label(pg, k, [400, 100, 612, 400])
		if lab.size():
			d[k] = _para(pg, 410, y, 612, lab.y - 2)
			y = lab.y + 8
	var ap := _label(pg, "CHARACTER APPEARANCE")
	var al := _label(pg, "ALLIES & ORGANIZATIONS")
	var bs := _label(pg, "CHARACTER BACKSTORY")
	var no := _label(pg, "ADDITIONAL NOTES")
	if ap.size():
		d.appearance = _para(pg, 15, 110, 225, ap.y - 2)
	if al.size():
		d.allies = _para(pg, 225, 110, 410, al.y - 2)
	var y0: float = ap.y + 12 if ap.size() else 360.0
	if bs.size():
		d.backstory = _para(pg, 15, y0, 225, bs.y - 2)
	if no.size():
		d.notes = _para(pg, 225, y0, 612, no.y - 2)
	return d

# A spells page: the class's numbers at the top, then one row per spell under level headings
# ("=== 1st LEVEL ===" with "4 Slots OOOO" or "2 Pact OO" beside it).
static func _read_spells(pg: Dictionary) -> Dictionary:
	var out := {"spells": [], "slots": []}
	out.className = _by(pg, "SPELLCASTING", -25, -25, 150, -2, [0, 60, 200, 120])
	out.ability = _by(pg, "SPELLCASTING", -10, -28, 60, -4, [250, 60, 360, 120]).to_lower()
	out.dc = _int(_by(pg, "SPELL SAVE DC", -10, -28, 70, -4))
	out.attack = _int(_by(pg, "SPELL ATTACK", -10, -28, 70, -4))
	var src := _label(pg, "SOURCE", [100, 100, 220, 200])
	var end := _label(pg, "SPELLS", [200, 600, 400, 800])
	if src.is_empty():
		return out
	var hdr: Array = pg.words.filter(func(w): return absf(w.y - src.y) < 2)
	var at := {}
	for w in hdr:
		at[w.t] = w.x - 3
	for k in ["SPELL", "SOURCE", "SAVE/ATK", "TIME", "RANGE", "COMP", "DURATION", "PAGE", "NOTES"]:
		if not at.has(k):
			return out
	var col := func(l, a: String, b: String) -> String:
		return _txt(pg, at[a], l.y - 1.5, at[b] if b != "" else 612.0, l.y + 4)
	var level := 0
	var y1: float = end.y - 2 if end.size() else 760.0
	for l in _lines_in(pg, at.SPELL, src.y + 6, at.SOURCE, y1):
		if l.t.begins_with("==="):
			var lm := RegEx.create_from_string("(\\d+)").search(l.t)
			level = int(lm.get_string(1)) if lm != null else 0
			var sm := RegEx.create_from_string("(\\d+)\\s+(Pact|Slot)").search(col.call(l, "SOURCE", "SAVE/ATK"))
			if sm != null:
				out.slots.append({"level": level, "max": int(sm.get_string(1)), "pact": sm.get_string(2) == "Pact"})
			continue
		out.spells.append({"name": l.t, "level": level, "source": col.call(l, "SOURCE", "SAVE/ATK"), "hit": col.call(l, "SAVE/ATK", "TIME"),
			"time": col.call(l, "TIME", "RANGE"), "range": col.call(l, "RANGE", "COMP"), "comp": col.call(l, "COMP", "DURATION"),
			"duration": col.call(l, "DURATION", "PAGE"), "page": col.call(l, "PAGE", "NOTES"), "notes": col.call(l, "NOTES", "")})
	return out

# ---------- building the character ----------

static func _srd_entry(name: String, year := "2014") -> Dictionary:
	var n := name.to_lower()
	var best := {}
	for e in SRD.all(year):
		var en := str(e.name).to_lower()
		if en == n:
			return e.duplicate(true)
		if best.is_empty() and (en.begins_with(n + " ") or en.begins_with(n + "(") or n.begins_with(en + " ")):
			best = e.duplicate(true)
	return best

# "Club, +1" -> ["Club", 1]; "+2 Longsword" -> ["Longsword", 2].
static func _plus(name: String) -> Array:
	var m := RegEx.create_from_string("^(.*?),?\\s*\\+(\\d)$").search(name)
	if m != null:
		return [m.get_string(1).strip_edges(), int(m.get_string(2))]
	m = RegEx.create_from_string("^\\+(\\d)\\s+(.*)$").search(name)
	if m != null:
		return [m.get_string(2).strip_edges(), int(m.get_string(1))]
	return [name, 0]

static func _item(row: Dictionary, idx: int, attack: Dictionary, year := "2014") -> Dictionary:
	var p := _plus(row.name)
	var e := _srd_entry(p[0], year)
	var q: int = maxi(1, row.qty)
	var it := {"id": "pdf-%s-%d" % [U.slug(row.name), idx], "name": row.name, "quantity": q, "weight": row.weight / q,
		"equipped": false, "attuned": row.attuned, "requiresAttunement": row.attuned or U.truthy(e.get("requiresAttunement")),
		"magic": p[1] > 0 or U.truthy(e.get("magic")) or row.attuned, "rarity": null, "containerId": null,
		"isContainer": U.truthy(e.get("isContainer")), "contentsWeight": U.num(e.get("contentsWeight", 1.0)),
		"type": str(e.get("type", "Gear")), "description": "", "charges": null, "modifiers": (e.get("modifiers", []) as Array).duplicate(true)}
	if U.num(e.get("charges")) > 0:
		it.charges = {"max": int(e.charges), "used": 0, "reset": str(e.get("reset", "dawn")), "resetText": str(e.get("resetText", ""))}
	if e.get("weapon") is Dictionary:
		it.weapon = (e.weapon as Dictionary).duplicate(true)
	elif attack.size():
		it.weapon = _weapon_from_row(attack)
	if it.has("weapon"):
		it.type = "Weapon"
		if attack.size():
			# The PDF's own properties (2024 masteries too), less the category and the range.
			var props := []
			for x in str(attack.notes).split(", "):
				if x in ["Simple", "Martial", "Range"] or x.begins_with("Range (") or x.begins_with("Versatile (") or x == "":
					continue
				props.append(x)
			if "Range (" in str(attack.notes) and not ("Thrown" in props):
				props.append("Range")
			it.weapon.properties = props
		if p[1] > 0:
			it.modifiers.append(_mod("bonus", "magic", p[1], null, null, row.name))
	if e.get("armor") is Dictionary:
		it.armor = (e.armor as Dictionary).duplicate()
		if p[1] > 0:
			it.modifiers.append(_mod("bonus", "armor-class", p[1], null, null, row.name))
	return it

# A weapon the SRD lists don't have, from its row in the attacks table.
static func _weapon_from_row(a: Dictionary) -> Dictionary:
	var m := RegEx.create_from_string("^(\\d+d\\d+)?(?:[+-]\\d+)?\\s*([A-Za-z]+)?").search(str(a.damage))
	var notes := str(a.notes)
	var rng := RegEx.create_from_string("Range \\((\\d+)/(\\d+)\\)").search(notes)
	var two := RegEx.create_from_string("Versatile \\((\\d+d\\d+)\\)").search(notes)
	return {"category": "martial" if notes.begins_with("Martial") else "simple",
		"attack": "ranged" if notes.contains("Ammunition") else "melee", "baseType": null,
		"damage": m.get_string(1) if m != null else "", "damageType": m.get_string(2) if m != null else "", "properties": [],
		"range": int(rng.get_string(1)) if rng != null else null, "longRange": int(rng.get_string(2)) if rng != null else null,
		"versatile": two.get_string(1) if two != null else null}

static func _spell(r: Dictionary, cls: Dictionary, attacks: Array, mods: Array) -> Dictionary:
	var hit := str(r.hit)
	var save = null
	var sm := RegEx.create_from_string("^(STR|DEX|CON|INT|WIS|CHA)\\b").search(hit)
	if sm != null:
		save = sm.get_string(1).to_lower()
	var tm := RegEx.create_from_string("^(\\d+)\\s*(BA|A|R|m|h)").search(str(r.time))
	var time := str(r.time)
	if tm != null:
		var n := int(tm.get_string(1))
		time = "%d %s%s" % [n, TIME[tm.get_string(2)], "s" if n > 1 and tm.get_string(2) in ["m", "h"] else ""]
	var rng := {"origin": null, "feet": 0, "aoeType": null, "aoeValue": null}
	var parts := str(r.range).split("/")
	var fm := RegEx.create_from_string("^(\\d+) ft").search(parts[0].strip_edges())
	if fm != null:
		rng.origin = "Ranged"
		rng.feet = int(fm.get_string(1))
	elif parts[0].strip_edges() != "":
		rng.origin = parts[0].strip_edges()
	if parts.size() > 1:
		var am := RegEx.create_from_string("(\\d+) ft\\.?\\s*([A-Za-z]+)").search(parts[1])
		if am != null:
			rng.aoeValue = int(am.get_string(1))
			rng.aoeType = am.get_string(2)
	var is_class: bool = cls.size() > 0 and str(r.source) == str(cls.get("className", ""))
	var dur := str(r.duration)
	# D&D Beyond marks a ritual "Detect Magic [R]" (Pell, a 2024 wizard, 2026-12-08).
	var nm := str(r.name)
	var ritual := nm.ends_with(" [R]")
	if ritual:
		nm = nm.trim_suffix(" [R]")
	var out := {"name": nm, "level": r.level, "school": null, "source": r.source, "ability": cls.ability if is_class else null,
		"prepared": true, "alwaysPrepared": not is_class, "castingTime": time, "range": rng, "components": str(r.comp).replace(",", ", "),
		"duration": dur, "concentration": dur.contains("Concentration"), "ritual": ritual,
		"attack": (("melee" if rng.origin in ["Touch", "Self"] else "ranged") if hit.begins_with("+") else null), "save": save,
		"damage": null, "healing": null, "usesSlot": is_class and int(r.level) > 0, "uses": null,
		"description": _html("The PDF lists no text for this spell (%s)." % str(r.page)) if str(r.page) != "" else ""}
	# A cantrip in the attacks table brings its damage ("1d10+3 Force").
	for a in attacks:
		if a.name == nm:
			var dm := RegEx.create_from_string("^(\\d+d\\d+)([+-]\\d+)?\\s*([A-Za-z]+)?").search(str(a.damage))
			if dm != null:
				out.damage = {"dice": dm.get_string(1), "type": dm.get_string(3).to_lower(), "scaling": null, "steps": []}
				if dm.get_string(2) != "":
					mods.append(_mod(U.slug(nm), "bonus-damage", int(dm.get_string(2))))
	return out

# The whole PDF -> {error, character, sheet (what was read)}. `opts`: {id, file}.
static func convert(pages: Array, opts := {}) -> Dictionary:
	var P := pages.map(func(w): return _page(w))
	var main := {}
	for pg in P:
		if _label(pg, "PASSIVE PERCEPTION").size() and _label(pg, "SAVING THROWS").size():
			main = pg
			break
	if main.is_empty():
		return {"error": "That PDF isn't a D&D Beyond character sheet.", "character": {}}
	var s := _read_main(main)
	var warnings := []
	var flines := []
	var gear := {}
	var det := {}
	var spell_pages := []
	for pg in P:
		flines += _feature_lines(pg)
		if gear.is_empty():
			gear = _read_gear(pg)
		if _label(pg, "PERSONALITY TRAITS").size():
			det = _read_details(pg)
		if _label(pg, "SPELL SAVE DC").size():
			spell_pages.append(_read_spells(pg))
	var fr := _read_features(flines, s.species)

	# Classes: "Fighter 5", "Fighter 3 / Rogue 2".
	var classes := []
	for m in RegEx.create_from_string("([A-Z][A-Za-z' ]*?)\\s+(\\d+)").search_all(s.classes):
		var nm := m.get_string(1).strip_edges()
		classes.append({"name": nm, "subclass": null, "level": int(m.get_string(2)), "hitDie": HIT_DIE.get(nm, 8), "hitDiceUsed": 0,
			"starting": classes.is_empty(), "spellcasting": null})
	if classes.is_empty():
		warnings.append("Couldn't read the class and level (\"%s\")." % s.classes)
		classes.append({"name": "Adventurer", "subclass": null, "level": 1, "hitDie": 8, "hitDiceUsed": 0, "starting": true, "spellcasting": null})
	if classes.size() == 1:
		var hd := RegEx.create_from_string("d(\\d+)").search(str(s.hitDice))
		if hd != null:
			classes[0].hitDie = int(hd.get_string(1))
	var level := 0
	for c in classes:
		level += c.level
	var pb := U.prof_bonus(level)
	if s.pb != null and s.pb != pb:
		warnings.append("The PDF's proficiency bonus is +%d; level %d gives +%d." % [s.pb, level, pb])

	var mods := []
	# Proficiencies & Training: === ARMOR === / WEAPONS / TOOLS / LANGUAGES, comma lists.
	var bucket := ""
	var lists := {}
	for line in str(s.profs).split("\n"):
		if line.begins_with("==="):
			bucket = line.replace("=", "").strip_edges()
			lists[bucket] = ""
		elif bucket != "":
			lists[bucket] += " " + line
	for b in lists:
		for x in lists[b].split(","):
			var name: String = x.strip_edges()
			if name == "":
				continue
			var sub := U.slug(name)
			if b == "LANGUAGES":
				mods.append(_mod("language", sub))
				continue
			if b == "WEAPONS" and sub.ends_with("s") and not sub.ends_with("weapons") and sub.left(-1) in Rules.WEAPONS:
				sub = sub.left(-1)
			mods.append(_mod("proficiency", sub))
	for a in ABIL:
		if s.saveProf.get(a, false):
			mods.append(_mod("proficiency", Rules.FULL[a] + "-saving-throws"))
	for id in s.skillMark:
		var mk: String = s.skillMark[id]
		if mk == "P":
			mods.append(_mod("proficiency", id))
		elif mk == "E":
			mods.append(_mod("proficiency", id))
			mods.append(_mod("expertise", id))
		elif mk == "H":
			mods.append(_mod("half-proficiency", id))
	for m in RegEx.create_from_string("(Darkvision|Blindsight|Tremorsense|Truesight)\\s+(\\d+)\\s*ft").search_all(str(s.senses)):
		mods.append(_mod("set-base", m.get_string(1).to_lower(), int(m.get_string(2))))
	for m in RegEx.create_from_string("(Resistances?|Immunit(?:y|ies)|Vulnerabilit(?:y|ies))\\s*-\\s*(.*?)(?=\\s*(?:Resistance|Immunit|Vulnerabilit)|$)").search_all(str(s.defenses)):
		var kind := "resistance" if m.get_string(1).begins_with("Resist") else ("immunity" if m.get_string(1).begins_with("Immun") else "vulnerability")
		for x in m.get_string(2).split(","):
			if x.strip_edges() != "":
				mods.append(_mod(kind, U.slug(x)))
	# "Advantage on INT Against Magic", "Advantage against being charmed".
	for m in RegEx.create_from_string("(Advantage|Disadvantage)(?: on (STR|DEX|CON|INT|WIS|CHA))?\\s*(.*?)(?=\\s*(?:Advantage|Disadvantage)\\b|$)").search_all(str(s.get("saveMods", ""))):
		var ab := m.get_string(2).to_lower()
		var rest := m.get_string(3).strip_edges()
		if rest.begins_with("Against") or rest.begins_with("against"):
			rest = "against " + rest.substr(8).to_lower()
		mods.append(_mod(m.get_string(1).to_lower(), (Rules.FULL[ab] + "-saving-throws") if ab != "" else "saving-throws", null, null, rest))

	# Features, their choices (the subclass among them) and their uses.
	var features := []
	var resources := []
	for f in fr.features:
		var src: String = f.group if f.group != "" else str(classes[0].name)
		features.append({"name": f.name, "source": src, "kind": f.kind, "cite": f.cite, "description": _html(f.text)})
		if f.use.size():
			features[-1]["activation"] = f.use.activation
		for o in f.options:
			features.append({"name": o.name, "source": f.name, "kind": "option", "cite": o.cite, "description": _html(o.text)})
			if o.use.size():
				features[-1]["activation"] = o.use.activation
			if f.kind == "class" and (f.name in SUBCLASS_FEATURE or f.name.ends_with("Subclass")):
				for c in classes:
					if c.name == f.group and c.subclass == null:
						c.subclass = o.name
		for x in [f] + f.options:
			if x.use.get("max", 0) > 0:
				resources.append({"name": x.name, "max": x.use.max, "used": 0, "reset": x.use.reset, "source": src, "description": x.text,
					"activation": x.use.activation})
		# What a feature changes that the engine counts (the rest is in the PDF's numbers).
		if f.name == "Unarmored Defense":
			mods.append(_mod("set", "unarmored-armor-class", 0, "wis" if f.group == "Monk" else "con", null, f.name))
		if f.name == "Jack of All Trades":
			mods.append(_mod("half-proficiency", "ability-checks", null, null, null, f.name))
		# Aura of Protection: the paladin's own saves, + CHA (core/effects.gd aura_of gives it to the
		# others near; Duet's night list, 2026-12-19: a PDF's paladin had neither).
		if f.name == "Aura of Protection":
			mods.append(_mod("bonus", "saving-throws", 0, "cha", null, f.name))
		for o in [f] + f.options:
			if o.name == "Archery":
				mods.append(_mod("bonus", "ranged-weapon-attacks", 2, null, null, "Archery"))
			elif o.name == "Defense":
				mods.append(_mod("bonus", "armored-armor-class", 1, null, null, "Defense"))

	var rules := "2014"
	for f in fr.features:
		for c in [f.cite] + f.options.map(func(o): return o.cite):
			if str(c).contains("2024") or str(c).begins_with("XPHB"):
				rules = "2024"

	# Gear; weapons in the attacks table are the ones in hand.
	var items := []
	var by_name := {}
	for a in s.attacks:
		by_name[a.name] = a
	var used_attack := {}
	for i in U.ag(gear, "items").size():
		var row: Dictionary = gear.items[i]
		var atk: Dictionary = by_name.get(row.name, {}) if not used_attack.has(row.name) else {}
		var it := _item(row, i, atk, rules)
		if atk.size() and it.has("weapon"):
			it.equipped = true
			used_attack[row.name] = true
		if row.attuned:
			it.equipped = true
		items.append(it)

	# Spells and spellcasting.
	var spells := []
	var slots := {"pact": null, "standard": []}
	for sp in spell_pages:
		var cls := {}
		for c in classes:
			if c.name == sp.get("className", ""):
				cls = c
		var row := [0, 0, 0, 0, 0, 0, 0, 0, 0]
		var pact := false
		for sl in sp.slots:
			if sl.level >= 1 and sl.level <= 9:
				row[sl.level - 1] = sl.max
			if sl.pact:
				pact = true
				slots.pact = {"level": sl.level, "max": sl.max, "used": 0}
			else:
				slots.standard.append({"level": sl.level, "max": sl.max, "used": 0})
		if cls.size() and str(sp.ability) in ABIL:
			cls.spellcasting = {"ability": sp.ability, "pact": pact, "slotRow": row, "multiclassDivisor": 1, "multiclassRoundUp": false}
		var info := {"className": sp.get("className", ""), "ability": sp.ability}
		for r in sp.spells:
			spells.append(_spell(r, info if cls.size() else {}, s.attacks, mods))

	var scores := {}
	for a in ABIL:
		if s.scores[a] == null:
			warnings.append("Couldn't read the %s score; 10 used." % LABEL[a].capitalize())
		scores[a] = {"base": s.scores[a] if s.scores[a] != null else 10, "bonus": 0, "override": null}
	var con := U.mod_of(scores.con.base)
	var hp_max: int = s.hp if s.hp != null else 0
	if s.hp == null:
		warnings.append("Couldn't read the hit point maximum.")
	var speeds := {"walk": 0, "fly": 0, "swim": 0, "climb": 0, "burrow": 0}
	var key := {"walking": "walk", "flying": "fly", "swimming": "swim", "climbing": "climb", "burrowing": "burrow"}
	for m in RegEx.create_from_string("(\\d+)\\s*ft\\.?\\s*\\((\\w+)\\)").search_all(str(s.speed)):
		var k: String = key.get(m.get_string(2).to_lower(), "")
		if k != "":
			speeds[k] = int(m.get_string(1))
	var xp = _int(str(s.xp))
	var coins: Dictionary = gear.get("coins", {"cp": 0, "sp": 0, "ep": 0, "gp": 0, "pp": 0})
	var id := str(opts.get("id", ""))
	var ch := {
		"format": "dndv-character", "version": 1,
		"id": ("pdf-" + id) if id != "" else ("pdf-" + U.slug(s.name)),
		"meta": {"source": "dndbeyond-pdf", "sourceId": int(id) if id.is_valid_int() else null, "file": opts.get("file", ""),
			"importedAt": Time.get_datetime_string_from_system(true) + "Z", "rules": rules, "warnings": warnings},
		"identity": {"name": s.name, "player": s.player if s.player != "" else null, "species": s.species if s.species != "" else null,
			"background": s.background if s.background != "" else null, "alignment": det.get("alignment"), "size": det.get("size"),
			"xp": xp if xp != null else 0, "faith": det.get("faith"), "age": det.get("age"), "gender": det.get("gender"),
			"height": det.get("height"), "weight": det.get("weight"), "hair": det.get("hair"), "eyes": det.get("eyes"), "skin": det.get("skin"),
			"avatarUrl": null},
		"classes": classes, "abilities": scores, "modifiers": mods,
		"hp": {"base": hp_max - con * level, "bonus": 0, "override": null},
		"speeds": speeds, "items": items, "currency": coins.duplicate(),
		"gearRules": {"encumbrance": "standard", "coinWeight": true},
		"spells": spells, "spellSlots": slots, "features": features, "resources": resources,
		"text": {"personalityTraits": det.get("PERSONALITY TRAITS"), "ideals": det.get("IDEALS"), "bonds": det.get("BONDS"), "flaws": det.get("FLAWS"),
			"appearance": det.get("appearance"), "backstory": det.get("backstory"), "allies": det.get("allies"), "enemies": null,
			"organizations": null, "personalPossessions": null, "otherHoldings": null, "otherNotes": det.get("notes")},
		"state": {"damage": maxi(0, hp_max - s.hpNow) if s.hpNow != null else 0, "tempHp": s.temp if s.temp != null else 0, "inspiration": false,
			"deathSaves": {"success": 0, "fail": 0}, "conditions": []},
	}
	if U.num(gear.get("encumbered", -1)) > 0 and absf(U.num(gear.encumbered) - 5 * scores.str.base) < 1:
		ch.gearRules.encumbrance = "variant"
	var untold := []
	spell_uses(ch, untold)
	if untold.size():
		warnings.append("%s: the PDF doesn't say how often you can cast %s, so the app doesn't count it." % [", ".join(untold), "it" if untold.size() == 1 else "them"])
	_fit(ch, s, gear, spell_pages, warnings)
	var base_items := {}
	for it in items:
		base_items[it.id] = ImportDDB.item_base(it)
	ch["ddbBase"] = {"items": base_items, "currency": coins.duplicate()}
	# The spells' text, school, damage and healing from the free rules (the PDF has none).
	load("res://core/srd_spells.gd").fill(ch)
	return {"error": "", "character": ch, "sheet": s}

# A levelled spell from a species or a feat: how often it's cast, which the PDF's spell row doesn't say (it had no end; the
# second reader, 2026-12-29). By the free rules' species, else by the feature's own words in the PDF ("Once per short rest,
# you can cast the misty step spell"). One a class's feature brings stays at will (an invocation), and so does one nothing
# is said of (its name goes in untold). At the import, and as a sheet from before opens (ui/sheet.gd setup). How many changed.
static func spell_uses(ch: Dictionary, untold := []) -> int:
	var n := 0
	if str(U.dg(ch, "meta").get("source", "")) != "dndbeyond-pdf":
		return n
	for sp in U.ag(ch, "spells"):
		if not (sp is Dictionary) or int(U.num(sp.get("level"))) < 1 or sp.get("usesSlot") != false or sp.get("uses") != null \
				or ["item", "added", "apart", "levelUp"].any(func(k): return sp.has(k)):
			continue
		var words := _own_words(ch, str(sp.get("source", "")))
		if words == "-":
			continue
		var u := _often(ch, str(sp.name), words)
		if u.is_empty() or str(u.reset) == "":
			if u.is_empty():
				untold.append(str(sp.name))
			continue
		sp["uses"] = {"max": 1, "used": 0, "reset": str(u.reset)}
		if u.get("prof", false):
			sp.uses.merge({"max": U.prof_bonus(load("res://core/rewards.gd").level_of(ch)), "maxFrom": "prof"}, true)  # (grows with them: FillIn.regrow)
		if u.get("slots", false):
			sp.uses["slots"] = true  # (core/play.gd slots_after_free)
		if u.has("cast_at"):
			sp["castAt"] = int(u.cast_at)
		n += 1
	return n

# The words of the species' trait or the feat a spell comes from, its options' too; "-" when it isn't one.
static func _own_words(ch: Dictionary, source: String) -> String:
	const OURS := ["species", "feat", "background"]
	var all := U.ag(ch, "features").filter(func(f): return f is Dictionary)
	var out := []
	for f in all:
		if source == "" or not str(f.get("name", "")).to_lower().begins_with(source.to_lower()):
			continue
		var up := all.filter(func(p): return f.get("kind") == "option" and p.name == f.get("source") and p.get("kind") in OURS)
		if f.get("kind") in OURS or up.size():
			for x in [f] + up + all.filter(func(o): return o.get("kind") == "option" and o.get("source") == f.name):
				out.append(load("res://core/fill_in.gd").plain_text(str(x.get("description", ""))))
	return " ".join(out) if out.size() else "-"

# {reset ("": at will), prof, cast_at, slots: with spell slots too, by its words}, or {} when nothing says.
static func _often(ch: Dictionary, spell: String, words: String) -> Dictionary:
	for s in load("res://core/maker.gd").species(str(ch.meta.get("rules", "2014"))):
		if not str(s.name).to_lower() in str(U.dg(ch, "identity").get("species", "")).to_lower():
			continue
		for x in U.ag(s, "spells") + U.ag(U.dg(s, "pick"), "lineage").reduce(func(a, l): return a + U.ag(l, "spells"), []):
			if str(x.name).to_lower() == spell.to_lower() and (x.get("once", false) or x.get("prof", false)):
				return {"reset": "long", "prof": x.get("prof", false)}.merged({"cast_at": x.cast_at} if x.has("cast_at") else {})
	var text := words.to_lower().replace("’", "'")
	var named := Array(text.split(".")).filter(func(l): return spell.to_lower() in l)
	if named.any(func(l): return "at will" in l):
		return {"reset": ""}
	var rest := RegEx.create_from_string("(?:once (?:per|a|each|every)|(?:regain|again)[^.]*?finish an?) (short or long|short|long|day)")
	# (A 2014 feat's "You can also cast these spells using spell slots you have".)
	var slots := RegEx.create_from_string("\\bcast [^.]*(?<!without )(?:using|with) (?:any |your )*spell slots").search(text) != null
	for l in named + [text]:
		var m := rest.search(l)
		if m != null:
			return {"reset": "short" if m.get_string(1).begins_with("short") else "long", "prof": "equal to your proficiency bonus" in l, "slots": slots}
	return {}

static func _speed_now(ch: Dictionary, k: String) -> int:
	for sp in Rules.compute(ch).speeds:
		if str(sp.type) == k:
			return int(sp.value)
	return 0

# Makes the engine's numbers the PDF's: picks the armour worn, then keeps what's left over as
# bonuses from the PDF, each one a warning.
static func _fit(ch: Dictionary, s: Dictionary, gear: Dictionary, spell_pages: Array, warnings: Array) -> void:
	var mods: Array = ch.modifiers
	var armors: Array = ch.items.filter(func(i): return i.get("armor") is Dictionary and i.armor.type != "shield")
	var shields: Array = ch.items.filter(func(i): return i.get("armor") is Dictionary and i.armor.type == "shield")
	if s.ac != null:
		var found := false
		for a in armors + [null]:
			for sh in shields + [null]:
				for i in armors + shields:
					i.equipped = (i == a or i == sh)
				if Rules.compute(ch).armorClass.total == s.ac:
					found = true
					break
			if found:
				break
		if not found:
			for i in armors + shields:
				i.equipped = false
			ch["overrides"] = {"ac": s.ac}
			warnings.append("AC %d: the app can't tell which armor makes it, so it's kept as it is." % s.ac)
	var r := Rules.compute(ch)
	var pb: int = r.profBonus
	for a in ABIL:
		var want = s.saves.get(a)
		if want != null and want != r.saves[a].total:
			mods.append(_mod("bonus", Rules.FULL[a] + "-saving-throws", want - r.saves[a].total))
			warnings.append("%s save: %+d from the PDF." % [Rules.SHORT[a], want - r.saves[a].total])
	for sk in r.skills:
		var want = s.skills.get(sk.id)
		if want == null or want == sk.total:
			continue
		var d: int = want - sk.total
		if sk.prof == 0 and d == pb:
			mods.append(_mod("proficiency", sk.id))
		elif sk.prof == 1 and d == pb:
			mods.append(_mod("expertise", sk.id))
		else:
			mods.append(_mod("bonus", sk.id, d))
			warnings.append("%s: %+d from the PDF." % [sk.name, d])
	if s.init != null and s.init != r.initiative.total:
		mods.append(_mod("bonus", "initiative", s.init - r.initiative.total))
		warnings.append("Initiative: %+d from the PDF." % (s.init - r.initiative.total))
	# Weapons: a hit and damage both off by the same amount is the weapon's own +N.
	for at in r.attacks:
		if at.kind != "weapon":
			continue
		var row: Dictionary = {}
		for a in s.attacks:
			if a.name == at.name:
				row = a
		if row.is_empty() or row.hit == null:
			continue
		var dh: int = row.hit - at.toHit
		var dd := _dmg_bonus(row.damage) - _dmg_bonus(at.damage)
		if dh != 0 and dh == dd:
			for it in ch.items:
				if it.name == at.name:
					it.modifiers.append(_mod("bonus", "magic", dh, null, null, at.name))
					it.magic = true
	r = Rules.compute(ch)
	for p in r.passives:
		var want = s.passives.get(p.id)
		if want != null and want != p.total:
			mods.append(_mod("bonus", "passive-" + p.id, want - p.total))
			warnings.append("%s: %+d from the PDF." % [p.name, want - p.total])
	for sp in spell_pages:
		for c in r.casting:
			if c.className != sp.get("className"):
				continue
			if sp.dc != null and sp.dc != c.dc:
				mods.append(_mod("bonus", "spell-save-dc", sp.dc - c.dc))
				warnings.append("Spell save DC: %+d from the PDF." % (sp.dc - c.dc))
			if sp.attack != null and sp.attack != c.attack:
				mods.append(_mod("bonus", "spell-attacks", sp.attack - c.attack))
				warnings.append("Spell attack: %+d from the PDF." % (sp.attack - c.attack))
	# Coins counted, as D&D Beyond does unless the player turned it off.
	if U.num(gear.get("carried", -1)) >= 0:
		var with_coins: float = Rules.carrying(ch, r.abilities.str.score).carried
		ch.gearRules.coinWeight = false
		var without: float = Rules.carrying(ch, r.abilities.str.score).carried
		ch.gearRules.coinWeight = absf(with_coins - gear.carried) <= absf(without - gear.carried)
	# The speeds it prints have what D&D Beyond took off already (heavy armor without its Strength, the weight) and what it
	# added (a monk's); the app does that itself, so their base is what comes to the printed ones (2027-01-01). Once it's
	# known whether the coins weigh anything.
	for k in ch.speeds:
		var printed := int(ch.speeds[k])
		var made := _speed_now(ch, k)
		if printed <= 0 or made == printed:
			continue
		ch.speeds[k] = printed + printed - made
		if int(ch.speeds[k]) < 0 or _speed_now(ch, k) != printed:
			ch.speeds[k] = printed
			warnings.append("%s speed %d ft. in the PDF: the app makes it %d." % [str(k).capitalize(), printed, _speed_now(ch, k)])
	for a in s.attacks:
		if a.name == "Unarmed Strike":
			continue
		var known := false
		for it in ch.items:
			known = known or it.name == a.name
		for sp in ch.spells:
			known = known or sp.name == a.name
		if not known:
			warnings.append("The attack \"%s\" isn't in the gear or spells, so it isn't on the app's sheet." % a.name)

static func _dmg_bonus(t) -> int:
	var m := RegEx.create_from_string("^\\d+d\\d+([+-]\\d+)").search(str(t).strip_edges())
	return int(m.get_string(1)) if m != null else 0

# Every number the PDF prints against the app's own, for the laptop tool and the tests:
# [[what, pdf, app], …], the ones that differ first.
static func compare(ch: Dictionary, s: Dictionary) -> Array:
	var r := Rules.compute(ch)
	var rows := []
	rows.append(["AC", s.ac, r.armorClass.total])
	rows.append(["HP", s.hp, r.hitPoints.max])
	rows.append(["Initiative", s.init, r.initiative.total])
	rows.append(["Proficiency", s.pb, r.profBonus])
	for a in ABIL:
		rows.append([Rules.SHORT[a] + " score", s.scores[a], r.abilities[a].score])
		rows.append([Rules.SHORT[a] + " save", s.saves.get(a), r.saves[a].total])
	for sk in r.skills:
		rows.append([sk.name, s.skills.get(sk.id), sk.total])
	for p in r.passives:
		rows.append([p.name, s.passives.get(p.id), p.total])
	var walk := 0
	for sp in r.speeds:
		if sp.type == "walk":
			walk = sp.value
	var sw := RegEx.create_from_string("(\\d+)\\s*ft\\.?\\s*\\(Walking\\)").search(str(s.speed))
	rows.append(["Speed", int(sw.get_string(1)) if sw != null else null, walk])
	for a in s.attacks:
		for at in r.attacks:
			if at.name == a.name:
				rows.append([a.name + " to hit", a.hit, at.toHit])
				rows.append([a.name + " damage", str(a.damage).replace(" ", ""), str(at.damage).replace(" ", "")])
	return rows.filter(func(x): return str(x[1]) != str(x[2])) + rows.filter(func(x): return str(x[1]) == str(x[2]))
