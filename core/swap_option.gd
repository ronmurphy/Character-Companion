# Giving up an option for another as a class goes up a level (Claude Duet's finding 24; the user's pick A,
# 2026-12-26: mockups/shots/app/swap-option-options.jpg). SRD 5.1: a warlock's invocations. SRD 5.2: those, a
# sorcerer's Metamagic options, and the Fighting Style feat a fighter chose at level 1 (not a Champion's second,
# nor one taken as a feat). One at each level, and only one known before it.
# A swap: {key, gone (the name on the sheet), new (the option), picks (the choices inside the new one)}. It's
# kept in the level's record with what came off (`took`), so − puts that back and a Refresh does it again.
extends RefCounted

const U := preload("res://core/util.gd")
const Invoke := preload("res://core/invocations.gd")
const LISTS := ["features", "modifiers", "resources", "spells"]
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

# The ones they know, that could go: [{id: the name on the sheet, name, text, why: "" or what keeps it}].
static func mine(ch: Dictionary, ci: int) -> Array:
	var k := kind(ch, ci)
	if k.is_empty():
		return []
	var all := _all(ch, k)
	var had: Array = U.ag(ch, "features").filter(func(f): return f is Dictionary and str(f.get("source", "")) == k.source and all.has(base(str(f.name))))
	if k.key == "style":
		had = had.filter(func(f): return _first_style(ch, f))
	return had.map(func(f): return {"id": str(f.name), "name": str(f.name), "text": str(f.get("description", "")), "why": _needed(ch, k, had, f, all)})

# "You can't replace an invocation if it's a prerequisite for another invocation that you have" (SRD 5.2).
static func _needed(_ch: Dictionary, k: Dictionary, had: Array, f: Dictionary, all: Dictionary) -> String:
	if k.key != "invocations" or had.any(func(g): return g != f and base(str(g.name)) == base(str(f.name))):
		return ""
	for g in had:
		if base(str(f.name)) in Invoke.needs(str(all[base(str(g.name))])).after:
			return str(g.name)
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
	var out: Array = _mk().inside(without(ch, k.key, gone), k.cn, k.key, id, picks)
	if id == base(gone):  # the same one, for something else
		var was := _is_for(ch, gone)
		for a in out:
			if a.key in ["lessons"] + Invoke.FOR_A_CANTRIP.values():
				a.from = a.from.filter(func(e): return e.id != was)
				a.pick = a.pick.filter(func(x): return x != was)
				if a.pick.is_empty() and a.from.size():
					a.pick = [a.from[0].id]
	return out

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
			its.features.append(feat)
			its.modifiers = U.ag(ch, "modifiers").filter(func(m): return str(m.get("source", "")) == (LESSONS if feat.name == "Skilled" else str(feat.name)))
			its.spells = U.ag(ch, "spells").filter(func(s): return str(s.get("source", "")) == str(feat.name))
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

# Takes it off ch. What came off: {list: [[its place, the entry]]}.
static func off(ch: Dictionary, key: String, gone: String) -> Dictionary:
	var at := _places(ch, key, gone)
	var took := {}
	if at.is_empty():
		return took
	# A spell of theirs that it only made always ready (core/maker.gd _give_spell) is as it was again.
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
	var boxes := {"features": "features", "modifiers": "mods", "resources": "new_res", "spells": "spells"}
	for l in boxes:
		had[l] = U.ag(rec, boxes[l]).size()
	var got := {k.key: [swap.new]}
	var parts := inner(ch, ci, swap.gone, swap.new, swap.picks)
	for a in parts:
		got[a.key] = _mk()._picked({}, {"picks": swap.picks}, a)
	var all := _all(ch, k)
	_mk()._choose(now, rec, {"key": k.key, "cn": k.cn, "from": [{"id": swap.new, "name": swap.new, "text": str(all[swap.new])}]}, [swap.new], got)
	for a in parts:
		if not a.key in Invoke.FOR_A_CANTRIP.values():
			_mk()._choose(now, rec, a, got[a.key], got)
	for l in boxes:
		now[l].append_array(U.ag(rec, boxes[l]).slice(had[l]))
	return now
