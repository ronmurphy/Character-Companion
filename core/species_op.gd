# The wizard changes a character's species (the user, 2026-12-22: asked for a book's race from a page
# on the web, it could only write a note, and said the sheet was changed). One change, `species`: the old
# species' things come off and the new one's go on (core/maker.gd change_species). A free rules' species
# goes by its name alone; a book's brings its traits, each checked and written as a fill-in is
# (core/fill_in.gd: a page it read, its own words, the numbers in fields), on this device only. After the
# player's Yes it's in their book too (core/my_book.gd), for the next character.
# For characters made in the app: one from D&D Beyond gets its species there, or a Refresh undoes it.
extends RefCounted

const U := preload("res://core/util.gd")
const Maker := preload("res://core/maker.gd")
const FillIn := preload("res://core/fill_in.gd")
const Rules := preload("res://core/engine.gd")
const SrdSpells := preload("res://core/srd_spells.gd")
const Book := preload("res://core/my_book.gd")
const BookPage := preload("res://core/book_page.gd")

const MAX_TRAITS := 12
const HELP := "species {name} changes the character's species (race): the old one's traits come off and the new one's go on. A free rules' species needs only its name (e.g. \"Dwarf\", \"Wood Elf\"), and skills: [\"…\"] where it gives skills of the player's choice; a 2024 Human also feat: the Origin feat they choose. For one from a book, read its page first, then {\"op\": \"species\", \"name\": \"…\", \"source_url\": \"<the page>\", \"size\": \"Small\", \"speed\": 30, \"traits\": [{\"name\": \"…\", \"text\": \"your own words\", \"modifiers\": […], \"uses\": {…}, \"activation\": \"…\"}]}, every trait in this one change (fields as in fill_in_guide)"

static func _err(code: String, why: String) -> Dictionary:
	return {"ok": false, "error": code, "why": why}

# The free rules' species this name means, {species, lineage?}, or {}.
static func _free(name: String, year: String) -> Dictionary:
	var w := name.to_lower().strip_edges()
	for sp in Maker.species(year):
		for l in U.ag(U.dg(sp, "pick"), "lineage"):
			var ln := str(l.name).to_lower()
			if w in [ln, "%s %s" % [ln, str(sp.name).to_lower()]]:
				return {"species": sp.name, "lineage": l.name}
		if w in [str(sp.name).to_lower(), str(sp.get("full", sp.name)).to_lower()]:
			return {"species": sp.name}
	return {}

# A `species` op → {ok, name, to, parts: [FillIn.build's], view…} or {ok: false, error, why}.
static func build(ch: Dictionary, o: Dictionary, pages: Dictionary, checked := true) -> Dictionary:
	if not (ch.get("made") is Dictionary):
		return _err("not_here", "This character wasn't made in the app, so its species can't be changed here. " + ("Tell the player to change it on D&D Beyond, then Refresh here." if str(U.dg(ch, "meta").get("source", "")) == "dndbeyond" else "Offer fill_in for the new traits, and say the old ones stay.") + " Don't write a note instead and call it done.")
	var year := str(ch.meta.rules)
	var name := str(o.get("name", "")).strip_edges()
	if name == "" or name.length() > 40:
		return _err("bad_name", "name: the new species' name (under 40 characters)")
	if name.to_lower() == str(ch.identity.species).to_lower():
		return _err("no_change", "The character is a %s already." % name)
	var traits: Array = U.ag(o, "traits")
	var free := _free(name, year)
	if not free.is_empty() and traits.is_empty():
		if U.ag(o, "skills").size():
			free["free_skills"] = U.ag(o, "skills").map(func(s): return U.slug(str(s)))
		var as_one: Dictionary = (ch.made as Dictionary).duplicate()  # them, as this species
		as_one.erase("own_species")
		as_one.merge(free, true)
		if year == "2024" and U.dg(Maker.species_of(as_one), "pick").has("feat"):  # "an Origin feat of your choice"
			var can := Maker.free_feats(as_one)
			var said := str(o.get("feat", "")).strip_edges().to_lower()
			var got := can.filter(func(f): return str(f).to_lower() == said)
			if got.is_empty():
				return _err("need_feat", "A %s gets an Origin feat of the player's choice (and a skill: skills). Ask them which, then send it as feat: %s. Skilled is what the rules recommend." % [name, ", ".join(can)])
			free["feat"] = got[0]
		return {"ok": true, "name": name, "to": free, "parts": []}
	if traits.is_empty() or traits.size() > MAX_TRAITS:
		return _err("need_traits", "%s isn't in the free rules or the player's own rulebooks (the app has %s), so the change needs its traits: read its page, then send every trait in this one change. %s" % [name, ", ".join(Maker.species(year).map(func(s): return str(s.name))), HELP])
	var size := str(o.get("size", "Medium")).strip_edges().capitalize()
	if not size in ["Small", "Medium"]:
		return _err("bad_size", "size: Small or Medium")
	var speed := int(U.num(o.get("speed", 30)))
	if speed < 5 or speed > 60:
		return _err("bad_speed", "speed: the walking speed in feet, e.g. 30 (flying and the like are a trait's modifiers)")
	var up := {}
	if year == "2014":
		for a in U.dg(o, "up"):
			var ab := str(a).to_lower().left(3)
			if not ab in Rules.ABILS or int(U.num(o.up[a])) < 1 or int(U.num(o.up[a])) > 2:
				return _err("bad_up", "up: a 2014 race's ability score increases, e.g. {\"dex\": 2, \"cha\": 1}")
			up[ab] = int(U.num(o.up[a]))
		if up.is_empty():
			return _err("bad_up", "up: a 2014 race adds to the ability scores, e.g. {\"dex\": 2, \"cha\": 1}. Ask the player when they may choose.")
	var spells := []
	for x in U.ag(o, "spells"):
		var sn := str(x.get("name", "")) if x is Dictionary else str(x)
		var e := SrdSpells.find(sn, year)
		if e.is_empty():
			return _err("bad_spell", "%s isn't in the free rules: leave it out of spells, and add it after with a fill_in of kind spell" % sn)
		var lv := clampi(int(U.num(x.get("level", 1))), 1, 20) if x is Dictionary else 1
		spells.append({"name": str(e.name), "level": lv, "once": int(e.get("level", 0)) > 0, "slots": int(e.get("level", 0)) > 0})
	var own := {"name": name, "size": size, "speed": speed, "up": up, "spells": spells, "traits": [], "mods": [],
		"languages": ["common"] + U.ag(o, "languages").map(func(l): return U.slug(l)).filter(func(l): return l != "common" and l != "")}
	# Each trait as a fill-in, tried on the character without the old species (it may have the same trait).
	var bare := ch.duplicate(true)
	Maker.species_off(bare)
	var parts := []
	for tr in traits:
		if not (tr is Dictionary):
			return _err("bad_traits", "traits: a list of {name, text, …}")
		var f := (tr as Dictionary).duplicate(true)
		f.merge({"kind": "feature", "group": name, "feature_kind": "species"}, true)
		if str(f.get("source_url", "")) == "":
			f["source_url"] = str(o.get("source_url", ""))
		var b := FillIn.build(bare, f, pages, checked)
		if not b.ok:
			return _err(str(b.error), "In the trait \"%s\": %s" % [str(tr.get("name", "?")), str(b.why)])
		if tr.has("level"):
			b["level"] = clampi(int(U.num(tr.level)), 1, 20)
		b.erase("view")
		parts.append(b)
	own.merge({"parts": parts, "site": str(parts[0].fill.site), "url": str(parts[0].fill.url), "year": year, "book": true,
		"line": "From %s." % parts[0].fill.site}, true)
	var said := o.duplicate(true)  # the same as core/book_page.gd's draft, to change it in the player's book
	said.merge({"year": year, "url": own.url, "site": own.site, "tongues": U.ag(o, "languages"), "languages": 0}, true)
	own["said"] = BookPage.clean("species", said)
	return {"ok": true, "name": name, "to": {"own_species": own}, "parts": parts}

static func put(ch: Dictionary, b: Dictionary) -> void:
	Maker.change_species(ch, (b.to as Dictionary).duplicate(true))

# Said Yes to: in the player's book for the next character, unless they have one of that name there.
static func keep(b: Dictionary) -> void:
	if b.to.has("own_species") and Book.find("species", str(b.to.own_species.year), str(b.name)).is_empty():
		Book.keep("species", b.to.own_species)

# The change in words for the player's Yes: who they were and are, what comes off, what goes on.
static func lines(was: Dictionary, now: Dictionary) -> Array:
	var out := ["%s %s → %s" % ["Species" if str(U.dg(now, "meta").get("rules", "")) == "2024" else "Race", was.identity.species, now.identity.species]]
	if was.identity.size != now.identity.size:
		out.append("Size %s → %s" % [was.identity.size, now.identity.size])
	var a := _things(was)
	var b := _things(now)
	var off := a.filter(func(x): return not x in b)
	var on := b.filter(func(x): return not x in a)
	if off.size():
		out.append("Comes off: " + ", ".join(off))
	if on.size():
		out.append("Goes on: " + ", ".join(on))
	var twice := func(ch: Dictionary) -> Array: return U.ag(ch, "modifiers").filter(func(m): return str(m.get("type", "")) == "expertise").map(func(m): return str(m.subType))
	var ta: Array = twice.call(was)
	var tb: Array = twice.call(now)
	var gone := ta.filter(func(x): return not x in tb)
	var new := tb.filter(func(x): return not x in ta)
	if gone.size() and gone.size() == new.size():
		out.append(Maker.moved_text(range(gone.size()).map(func(i): return [gone[i], new[i]])))
	var sa := Rules.compute(was)
	var sb := Rules.compute(now)
	if sa.speeds != sb.speeds:
		out.append("Speed %s → %s" % [_speeds(sa), _speeds(sb)])
	for ab in Rules.ABILS:
		if sa.abilities[ab].score != sb.abilities[ab].score:
			out.append("%s %d → %d" % [ab.to_upper(), sa.abilities[ab].score, sb.abilities[ab].score])
	return out

static func _speeds(s: Dictionary) -> String:
	return ", ".join(s.speeds.map(func(x): return "%s %d" % [x.type, int(x.value)]))

static func _things(ch: Dictionary) -> Array:
	var s := Rules.compute(ch)
	var out := []
	for f in U.ag(ch, "features") + U.ag(ch, "spells"):
		out.append(str(f.name))
	for k in ["resistances", "immunities"]:
		for r in s.defenses[k]:
			out.append("%s %s" % [str(r).to_lower(), "immunity" if k == "immunities" else "resistance"])
	for x in s.skills:
		if x.prof >= 1:
			out.append("%s proficiency" % x.name)
	for l in s.proficiencies.languages:
		out.append(str(l) + " (language)")
	return out
