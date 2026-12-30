# Giving up an option for another as a class goes up a level (Claude Duet's finding 24; the user's pick A,
# 2026-12-26: mockups/shots/app/swap-option-options.jpg). SRD 5.1: a warlock's invocations. SRD 5.2: those, a
# sorcerer's Metamagic options, and the Fighting Style feat a fighter chose at level 1 (not a Champion's second,
# nor one taken as a feat). One at each level, and only one known before it.
# A swap: {key, gone (the name on the sheet), new (the option), picks (the choices inside the new one)}. It's
# kept in the level's record with what came off (`took`) and which of the record's entries are its own (`put`),
# so − puts that back and a Refresh does it again. With a feat at the same level, `ch` here is beside(ch, rec).
extends RefCounted

const U := preload("res://core/util.gd")
const Invoke := preload("res://core/invocations.gd")
const LISTS := ["features", "modifiers", "resources", "spells"]
const BOXES := {"features": "features", "modifiers": "mods", "resources": "new_res", "spells": "spells"}  # a record's names for them
const OF := {"Warlock": {"key": "invocations", "source": "Eldritch Invocations", "what": "invocation"}, "Sorcerer": {"key": "metamagic", "source": "Metamagic", "what": "Metamagic option"},
	"Fighter": {"key": "style", "source": "Fighting Style", "what": "fighting style"}}
const LESSONS := "Lessons of the First Ones"
const TOME := "Pact of the Tome"

static func _mk() -> GDScript:
	return load("res://core/maker.gd")

# What classes[ci] may swap: {key, source, what, cn}, or {}. As core/maker.gd asks, only for a character made
# here or a class taken here: D&D Beyond's own are changed there.
static func kind(ch: Dictionary, ci: int) -> Dictionary:
	var list := U.ag(ch, "classes")
	if ci < 0 or ci >= list.size() or not (ch.get("made") is Dictionary or list[ci].get("joined", false)):
		return {}
	var cn: String = _mk().LevelUp._srd_name(ch, str(list[ci].get("name", "")))
	if not OF.has(cn) or (cn != "Warlock" and _mk()._year(ch) != "2024"):
		return {}
	return OF[cn].merged({"cn": cn})

static func base(n: String) -> String:
	return n.get_slice(" (", 0)

static func _all(ch: Dictionary, k: Dictionary) -> Dictionary:
	var y: String = _mk()._year(ch)
	return _mk().styles_for(y, k.cn) if k.key == "style" else _mk().data(y)[k.key]

# The character with what a level's record has already, but for its scores (they count from the level on, as for
# its other choices): a copy.
static func beside(ch: Dictionary, rec: Dictionary) -> Dictionary:
	var now := ch.duplicate()
	for l in LISTS:
		now[l] = U.ag(ch, l) + U.ag(rec, BOXES[l]).filter(func(e): return l != "modifiers" or not str(e.get("subType", "")).ends_with("-score"))
	return now

# The ones they know, that could go: [{id: the name on the sheet, name, text, why: "" or what keeps it: "Thirsting
# Blade needs it"}].
static func mine(ch: Dictionary, ci: int) -> Array:
	var k := kind(ch, ci)
	if k.is_empty():
		return []
	var all := _all(ch, k)
	var had: Array = U.ag(ch, "features").filter(func(f): return f is Dictionary and str(f.get("source", "")) == k.source and all.has(base(str(f.name))))
	if k.key == "style":
		had = had.filter(func(f): return _first_style(ch, f))
	return had.map(func(f): return {"id": str(f.name), "name": str(f.name), "text": str(f.get("description", "")), "why": _needed(ch, k, had, f, all)})

# "You can't replace an invocation if it's a prerequisite for another invocation that you have" (SRD 5.2). A
# Book of Shadows' cantrip that another one is for counts too: without it that one does nothing.
static func _needed(ch: Dictionary, k: Dictionary, had: Array, f: Dictionary, all: Dictionary) -> String:
	if k.key != "invocations" or had.any(func(g): return g != f and base(str(g.name)) == base(str(f.name))):
		return ""
	var book: Array = _book(ch).map(func(s): return str(s.name)) if str(f.name) == TOME else []
	for g in had:
		if base(str(f.name)) in Invoke.needs(str(all[base(str(g.name))])).after:
			return "%s needs it" % g.name
		if str(g.get("of", "")) in book:
			return "%s needs its %s" % [base(str(g.name)), g.of]
	return ""

# The style of the fighter's own first level, or what it was swapped for since.
static func _first_style(ch: Dictionary, f: Dictionary) -> bool:
	var by := str(f.get("levelUp", ""))
	if by == "":
		return str(U.ag(ch, "classes")[0].get("name", "")) == "Fighter"
	for r in U.ag(ch, "levelUps"):
		if str(r.get("id", "")) == by:
			return str(r.get("class", "")) == "Fighter" and (int(r.get("to", 0)) == 1 or str(U.dg(r, "swap").get("new", "")) == str(f.name))
	return false

# What may come instead of `gone` at class level `to`: [{id, name, text}]. beside: this level's own pact boon
# (2014, level 3).
static func instead(ch: Dictionary, ci: int, to: int, gone: String, beside := []) -> Array:
	var k := kind(ch, ci)
	if k.is_empty():
		return []
	var all := _all(ch, k)
	var now := without(ch, k.key, gone)
	var y: String = _mk()._year(ch)
	var free := all.keys().filter(func(id):
		if k.key == "style":
			return id != gone and not _mk()._has_style(now, id)
		# The same one again only for something else (2024's repeatable ones).
		return _mk()._may_take(ch if id == base(gone) else now, y, id, str(all[id]), to, beside))
	return _mk()._listed(all, free)

# The choices inside the new one (a cantrip it's for, a Book of Shadows), as core/maker.gd asks has them.
static func inner(ch: Dictionary, ci: int, gone: String, id: String, picks := {}) -> Array:
	var k := kind(ch, ci)
	if k.is_empty() or k.key == "metamagic":
		return []
	return _mk().inside(without(ch, k.key, gone), k.cn, k.key, id, picks, _is_for(ch, gone) if id == base(gone) else "")

# The cantrip an option of theirs is for, or the feat Lessons gave.
static func _is_for(ch: Dictionary, name: String) -> String:
	if base(name) == LESSONS:
		return str(_lesson(ch, name).get("name", ""))
	for f in U.ag(ch, "features"):
		if str(f.get("name", "")) == name:
			return str(f.get("of", ""))
	return ""

# The feat that came with this one of their Lessons: the first with the first.
static func _lesson(ch: Dictionary, name: String) -> Dictionary:
	var of := func(source: String) -> Array: return U.ag(ch, "features").filter(func(f): return str(f.get("source", "")) == source)
	var i: int = of.call("Eldritch Invocations").filter(func(f): return base(str(f.name)) == LESSONS).map(func(f): return str(f.name)).find(name)
	var feats: Array = of.call(LESSONS)
	return feats[i] if i >= 0 and i < feats.size() else {}

# The swap when the rules allow it, with its key; else {}.
static func good(ch: Dictionary, ci: int, to: int, swap, beside := []) -> Dictionary:
	if not (swap is Dictionary) or str(swap.get("gone", "")) == "" or str(swap.get("new", "")) == "":
		return {}
	if not mine(ch, ci).any(func(m): return m.id == swap.gone and m.why == "") or not instead(ch, ci, to, str(swap.gone), beside).any(func(e): return e.id == swap.new):
		return {}
	return {"key": kind(ch, ci).key, "gone": str(swap.gone), "new": str(swap.new), "picks": U.dg(swap, "picks").duplicate(true)}

# ---------- off, on, back ----------

# What `gone` put on the sheet: {features: [its places], modifiers: …}.
static func _places(ch: Dictionary, key: String, gone: String) -> Dictionary:
	var source: String = OF.values().filter(func(o): return o.key == key)[0].source
	var f := {}
	for x in U.ag(ch, "features"):
		if f.is_empty() and str(x.get("name", "")) == gone and str(x.get("source", "")) == source:
			f = x
	if f.is_empty():
		return {}
	var id := base(gone)
	var slug := str(f.get("of", "")).to_lower().replace(" ", "-")
	var its := {"features": [f], "modifiers": [], "resources": [], "spells": []}
	if id != LESSONS:
		its.modifiers = U.ag(ch, "modifiers").filter(func(m): return str(m.get("source", "")) == id and (slug == "" or str(m.get("type", "")) == slug))
		its.resources = U.ag(ch, "resources").filter(func(r): return str(r.get("source", "")) == id)
		its.spells = U.ag(ch, "spells").filter(func(s): return str(s.get("source", "")) == id)
	if id == TOME:
		its.spells += _book(ch)
	if id == LESSONS:
		var feat := _lesson(ch, gone)
		if feat.size():
			var n := str(feat.name)  # (one from the player's own book marks what's its own: fillOf)
			var own := func(e) -> bool: return str(e.fillOf) == n if e.has("fillOf") else str(e.get("source", "")) == (LESSONS if n == "Skilled" else n)
			its.features.append(feat)
			for l in ["modifiers", "resources", "spells"]:
				its[l] = U.ag(ch, l).filter(own)
	var out := {}
	for l in LISTS:
		var at := []
		for i in U.ag(ch, l).size():
			if its[l].any(func(e): return is_same(e, ch[l][i])):
				at.append(i)
		out[l] = at
	return out

# The Book of Shadows' spells: they're the warlock's own rows, marked since 2026-12-26 (`of`). Before that: the
# always ready cantrips that aren't a warlock's, and the rituals.
static func _book(ch: Dictionary) -> Array:
	var own: Array = U.ag(ch, "spells").filter(func(s): return str(s.get("source", "")) == "Warlock")
	var marked := own.filter(func(s): return str(s.get("of", "")) == TOME)
	if marked.size():
		return marked
	var picks := []
	for x in [U.dg(ch, "made")] + U.ag(ch, "levelUps"):
		picks += U.ag(U.dg(x, "picks"), "tome") + U.ag(U.dg(x, "picks"), "tome_rituals")
	var y: String = _mk()._year(ch)
	return own.filter(func(s): return s.get("alwaysPrepared", false) and (s.name in picks or (int(U.num(s.get("level"))) == 0 and not "Warlock" in _mk().SrdSpells.find(str(s.name), y).get("classes", [])) or (int(U.num(s.get("level"))) == 1 and s.get("ritual", false))))

# 2024: "When the book appears, choose three cantrips, and choose two level 1 spells that have the Ritual tag", and a Short
# or Long Rest's end makes it appear again: {a spell in it: [what may take its place]}. Not one with a free casting on
# it too, nor a cantrip another invocation is for (as _needed). {}: no such book, or D&D Beyond's own.
static func book_swaps(ch: Dictionary) -> Dictionary:
	var y: String = _mk()._year(ch)
	var had := U.ag(ch, "features").filter(func(f): return f is Dictionary and str(f.get("source", "")) == OF.Warlock.source)
	if y != "2024" or not had.any(func(f): return str(f.name) == TOME) or not range(U.ag(ch, "classes").size()).any(func(ci): return kind(ch, ci).get("key", "") == "invocations"):
		return {}
	var here := U.ag(ch, "spells").map(func(s): return str(s.name))
	var out := {}
	for s in _book(ch):
		if s.has("usesBy") or had.any(func(f): return str(f.get("of", "")) == str(s.name)):
			continue
		var lv := int(U.num(s.get("level")))
		var can: Array = _mk().SrdSpells.data().get(y, {}).values().filter(func(e): return int(e.get("level", 0)) == lv and (lv == 0 or e.get("ritual", false)) and not str(e.name) in here).map(func(e): return str(e.name))
		can.sort()
		out[str(s.name)] = can
	return out

# In the level's own record too, so taking the level back takes the new one along.
static func book_swap(ch: Dictionary, gone: String, to: String) -> void:
	if not to in book_swaps(ch).get(gone, []):
		return
	for s in _book(ch):  # (one from before they were marked)
		s["of"] = TOME
	var was: Dictionary = _book(ch).filter(func(s): return str(s.name) == gone)[0].duplicate()
	var x: Dictionary = _mk()._class_spell(_mk().SrdSpells.find(to, "2024"), "Warlock").merged({"of": TOME})
	if was.has("levelUp"):
		x["levelUp"] = was.levelUp
	for l in [U.ag(ch, "spells")] + U.ag(ch, "levelUps").map(func(r): return U.ag(r, "spells")):
		for i in l.size():
			if str(l[i].get("name", "")) == gone and str(l[i].get("source", "")) == "Warlock" and l[i].get("levelUp") == was.get("levelUp"):
				l[i] = x.duplicate(true)
	for r in [U.dg(ch, "made")] + U.ag(ch, "levelUps"):
		for k in ["tome", "tome_rituals"]:
			var at := U.ag(U.dg(r, "picks"), k).find(gone)
			if at >= 0:
				r.picks[k][at] = to

# Takes it off ch. What came off: {list: [[its place, the entry]]}.
static func off(ch: Dictionary, key: String, gone: String) -> Dictionary:
	var at := _places(ch, key, gone)
	var took := {}
	if at.is_empty():
		return took
	# A spell of theirs that it only made always ready, or gave a free casting (core/maker.gd _give_spell), is as it was
	# again.
	var from := [base(gone)] + ([str(_lesson(ch, gone).get("name", ""))] if base(gone) == LESSONS else [])
	var ready := []
	for i in U.ag(ch, "spells").size():
		var by = ch.spells[i].get("readyBy")
		if by is Dictionary and str(by.get("from", "")) in from:
			var e: Dictionary = ch.spells[i].duplicate(true)
			ready.append([str(e.name), {"readyBy": by, "uses": e.get("uses"), "prepared": e.get("prepared"), "alwaysPrepared": true}])
			e.merge({"alwaysPrepared": false, "prepared": by.get("prepared", false), "uses": null}, true)
			e.erase("readyBy")
			ch.spells[i] = e
		var free = ch.spells[i].get("usesBy")
		if free is Dictionary and str(free.get("from", "")) in from:
			var e: Dictionary = ch.spells[i].duplicate(true)
			ready.append([str(e.name), {"usesBy": free, "uses": e.get("uses")}])
			e["uses"] = null
			e.erase("usesBy")
			ch.spells[i] = e
	for l in at:
		took[l] = at[l].map(func(i): return [i, ch[l][i]])
		if at[l].size():
			ch[l] = range(ch[l].size()).filter(func(i): return not i in at[l]).map(func(i): return ch[l][i])
	if ready.size():
		took["ready"] = ready
	return took

# And puts it back where it was.
static func back(ch: Dictionary, swap: Dictionary) -> void:
	var took := U.dg(swap, "took")
	for l in LISTS:
		if not (ch.get(l) is Array):
			ch[l] = []
		for e in U.ag(took, l):
			ch[l].insert(mini(int(e[0]), ch[l].size()), e[1])
	for r in U.ag(took, "ready"):
		for sp in ch.spells:
			if str(sp.get("name", "")) == r[0] and not sp.get("apart", false):
				sp.merge(r[1].duplicate(true), true)

# The character without it: a copy, whose entries are the character's own.
static func without(ch: Dictionary, key: String, gone: String) -> Dictionary:
	var now := ch.duplicate()
	for l in LISTS:
		now[l] = U.ag(ch, l).duplicate()
	off(now, key, gone)
	return now

# The character with the swap done, for this level's other choices: a copy. With the level's record, what the new
# one brings goes on it too.
static func done(ch: Dictionary, ci: int, swap: Dictionary, rec := {}) -> Dictionary:
	var k := kind(ch, ci)
	var now := without(ch, k.key, swap.gone)
	if rec.is_empty():  # only to look: nothing of the character's own is touched
		rec = {"id": "swap"}
		now.spells = now.spells.duplicate(true)
	var had := {}
	for l in LISTS:
		had[l] = U.ag(rec, BOXES[l]).size()
	var got := {k.key: [swap.new]}
	var parts := inner(ch, ci, swap.gone, swap.new, swap.picks)
	for a in parts:
		got[a.key] = _mk()._picked({}, {"picks": swap.picks}, a)
	var all := _all(ch, k)
	_mk()._choose(now, rec, {"key": k.key, "cn": k.cn, "from": [{"id": swap.new, "name": swap.new, "text": str(all[swap.new])}]}, [swap.new], got)
	for a in parts:
		if not a.key in Invoke.FOR_A_CANTRIP.values():
			_mk()._choose(now, rec, a, got[a.key], got)
	var put := {}
	for l in LISTS:
		now[l].append_array(U.ag(rec, BOXES[l]).slice(had[l]))
		put[BOXES[l]] = [had[l], U.ag(rec, BOXES[l]).size()]
	if rec.get("swap") is Dictionary:
		rec.swap["put"] = put
	return now

# A record's swap in words: [what came, what went], with what each is for when it's the same one again. [] when
# there was nothing to give up (do_record).
static func said(rec: Dictionary) -> Array:
	var s := U.dg(rec, "swap")
	if U.dg(s, "took").is_empty():
		return []
	if base(str(s.gone)) != str(s.new):
		return [str(s.new), str(s.gone)]
	var put: Array = U.dg(s, "put").get("features", [0, 0])
	var of := func(list: Array) -> String:
		for f in list:
			if str(f.get("of", "")) != "" or str(f.get("source", "")) == LESSONS:
				return "%s (%s)" % [s.new, f.of if str(f.get("of", "")) != "" else f.name]
		return str(s.new)
	return [of.call(U.ag(rec, "features").slice(int(put[0]), int(put[1]))), of.call(U.ag(s.took, "features").map(func(e): return e[1]))]
