# What happens by itself as a turn starts or ends, read from a stat block's own words (both years' free rules; the
# user's pick, 2026-12-25: A of mockups/shots/app/srd-7-14-options-turn-start.jpg, "one line, one button"). Pure:
# words in, records out; nothing here touches hit points.
#   regen(st)   = {n, zero (it works at 0 hit points: a troll), stop: ["acid", "fire"] (taking it stops the next one),
#                  dry: "sunlight or running water" (where it doesn't work)}
#   aura(st)    = {name, at: "start" | "end" (of its own turn), feet, dice, type, burns, choice (only whom it likes)}
#   barbs(st)   = {name, dice, type, held (whoever it holds too, 2024)}: at the start of its own turn
#   lasting(a)  = what a hit or a failed save goes on doing: {name, dice, type ("" for hit points lost, not damage),
#                  plus: [{dice, type}], at: "start" | "end", whose: "own" (the hurt one's turns) | "mon" (the
#                  monster's), tie: what it ends with, once (the next one only), save: {ab, dc}, out: how to end it}
# {} when the words say nothing of the kind.
extends RefCounted

const DICE := "\\d+ \\((\\d+d\\d+[^)]*)\\)"
# 2024's Burning (SRD 5.2, Rules Glossary): 1d4 fire at the start of each of its turns; an action puts it out, Prone.
const BURNING := {"name": "Burning", "dice": "1d4", "type": "fire", "at": "start", "whose": "own", "tie": "Burning", "out": "prone"}
# 2014's Alchemist's Fire: the same dice, till "using its action to make a DC 10 Dexterity check to extinguish the flames".
const FLASK := {"name": "Burning", "dice": "1d4", "type": "fire", "at": "start", "whose": "own", "tie": "Burning", "out": "dex10"}
# What isn't one of the rules' conditions but holds on until something ends it: a word of its own on the creature.
const OWN := ["Burning", "Swallowed", "Engulfed", "Infernal Wound", "Attached", "Acid"]
# Acid Arrow (both years) and 2024's Vitriolic Sphere: more of it, once, "at the end of its next turn".
const ACID := {"name": "Acid", "type": "acid", "at": "end", "whose": "own", "tie": "Acid", "once": true}
static var _re := {}

static func _find(p: String, s: String) -> RegExMatch:
	if not _re.has(p):
		_re[p] = RegEx.create_from_string(p)
	return _re[p].search(s)

static func _plain(s) -> String:
	return " ".join(str(s).replace("’", "'").replace("\n", " ").to_lower().split(" ", false))

static func _trait(st: Dictionary, names: Array) -> Dictionary:
	for a in (st.get("traits", []) if st.get("traits") is Array else []):
		if a is Dictionary and names.any(func(n): return str(a.get("name", "")).begins_with(n)):
			return a
	return {}

static func regen(st: Dictionary) -> Dictionary:
	var d := _plain(_trait(st, ["Regeneration"]).get("desc", ""))
	var m := _find("regains (\\d+) hit points at the start of (?:each of )?its turns?", d)
	if m == null:
		return {}
	var out := {"n": int(m.get_string(1)), "zero": not d.contains("if it has at least 1 hit"), "stop": [], "dry": ""}
	var s := _find("if the [a-z ]+ takes ([a-z]+)(?: or ([a-z]+))? damage", d)
	if s != null:
		out.stop = [s.get_string(1), s.get_string(2)].filter(func(x): return x != "")
	var w := _find("isn't in ([a-z ]+)\\.", d)
	if w != null:
		out.dry = w.get_string(1)
	return out

static func aura(st: Dictionary) -> Dictionary:
	var a := _trait(st, ["Fire Aura", "Heat Aura"])
	var d := _plain(a.get("desc", ""))
	var m := _find("at the (start|end) of each of the [a-z ]+'s turns, each creature ([^.]*?)takes %s (\\w+) damage" % DICE, d)
	if m == null:
		return {}
	var f := _find("within (\\d+) (?:feet|ft)|(\\d+)-foot emanation", m.get_string(2))
	return {"name": str(a.name), "at": m.get_string(1), "feet": int(f.get_string(1) + f.get_string(2)) if f != null else 5, "dice": m.get_string(3).replace(" ", ""),
		"type": m.get_string(4), "burns": d.contains("start burning") or d.contains("starts burning"), "choice": m.get_string(2).contains("choice"),
		"awake": d.contains("unless the") and d.contains("incapacitated")}  # 2024's azer

static func barbs(st: Dictionary) -> Dictionary:
	var a := _trait(st, ["Barbed Hide"])
	var d := _plain(a.get("desc", ""))
	var m := _find("at the start of each of its turns, the [a-z ]+ deals %s (\\w+) damage to any creature" % DICE, d)
	return {} if m == null else {"name": str(a.name), "dice": m.get_string(1).replace(" ", ""), "type": m.get_string(2), "held": d.contains("it is grappling")}

static func lasting(a: Dictionary) -> Dictionary:
	var d := _plain(a.get("desc", ""))
	var name_ := str(a.get("name", "")).get_slice(" (", 0)
	# (Not "a flammable object that isn't being worn or carried starts burning", 2024's Hurl Flame.)
	if _find("\\b(?:it|target|creatures?)[a-z ,']* starts? burning", d) != null and not d.contains("emanation") and not d.contains("if the target is a flammable object"):
		return BURNING.duplicate()
	var out := {}
	# "… takes 21 (6d6) acid damage at the start of each of the worm's turns", "loses 5 (1d10) hit points at …".
	var m := _find("(takes?|loses?) %s(?: (\\w+))? (damage|hit points)(?: plus %s (\\w+) damage)?(?: due to [a-z ]+)? at the (start|end) of each of (its|the target's|the [a-z ]+'s) turns" % [DICE, DICE], d)
	if m != null:
		out = {"dice": m.get_string(2), "type": m.get_string(3), "at": m.get_string(7), "whose": m.get_string(8)}
		if m.get_string(5) != "":
			out["plus"] = [{"dice": m.get_string(5).replace(" ", ""), "type": m.get_string(6)}]
	else:
		# "At the start of each of the stirge's turns, the target loses …"; 2024's frog, once: "At the end of the frog's next turn".
		m = _find("at the (start|end) of (?:each of )?(its|the target's|the [a-z ]+'s) (turns|next turn), (?:each |the )[a-z ]*?(?:target|creature)[a-z ]*? (takes?|loses?) %s(?: (\\w+))? (damage|hit points)" % DICE, d)
		if m != null:
			out = {"dice": m.get_string(5), "type": m.get_string(6), "at": m.get_string(1), "whose": m.get_string(2)}
			if m.get_string(3) == "next turn":
				out["once"] = true
		else:
			# 2014's shambling mound: a save as each of its turns starts, or the damage.
			m = _find("dc (\\d+) (\\w+) saving throw at the (start|end) of each of (its|the [a-z ]+'s) turns or take %s (\\w+) damage" % DICE, d)
			if m == null:
				return {}
			out = {"dice": m.get_string(5), "type": m.get_string(6), "at": m.get_string(3), "whose": m.get_string(4), "save": {"ab": m.get_string(2).left(3), "dc": int(m.get_string(1))}}
	out.dice = str(out.dice).replace(" ", "")
	out.whose = "own" if str(out.whose) in ["its", "the target's"] else "mon"
	out["name"] = name_
	out["tie"] = _tie(d)
	if out.tie == "Burning":
		out.name = "Burning"
		out["out"] = "douse"
	elif out.tie == "Infernal Wound":
		out.name = "Infernal Wound"
		if d.contains("wound increases by"):
			out["grows"] = true  # 2014: each hit more on the wounded one adds its dice again
		if d.contains("closes after 1 minute"):
			out["left"] = 10
		var c := _find("dc (\\d+) wisdom \\(medicine\\)", d)
		out["out"] = "An action and a DC %d Medicine check close it, and so does magical healing." % (int(c.get_string(1)) if c != null else 12)
	elif out.tie == "Attached":
		out["out"] = "An action pulls it off."
		var full := _find("does so after it drains (\\d+) hit points", d)
		if full != null:
			out["drink"] = int(full.get_string(1))  # 2014's stirge lets go then, by itself
	return out

# A power whose only dice are the ones that come later (2024's Swallow: "takes 17 (5d6) Acid damage at the start of
# each of the worm's turns"): without them as damage of its own, or a failed save took them at once too.
static func now(a: Dictionary) -> Dictionary:
	if a.has("hit") or not a.has("dmg"):
		return a
	var h := lasting(a)
	if h.is_empty() or str(a.dmg[0].get("dice", "")) != str(h.dice) or RegEx.create_from_string(DICE).search_all(_plain(a.get("desc", ""))).size() > 1 + (h.get("plus", []) as Array).size():
		return a
	var out := a.duplicate()
	out.erase("dmg")
	return out

# What it ends with: one of the rules' conditions (Grappled, Poisoned, Restrained), or a word of OWN.
static func _tie(d: String) -> String:
	if d.contains("infernal wound"):
		return "Infernal Wound"
	if d.contains("ignites") or d.contains("catches fire"):
		return "Burning"
	if d.contains("while poisoned"):
		return "Poisoned"
	if d.contains("attache"):
		return "Attached"
	if d.contains("swallow"):
		return "Swallowed"
	if d.contains("whirlwind"):
		return "Restrained"
	if d.contains("engulfs") or d.contains("engulfed"):
		return "Grappled" if d.contains("until the grapple ends") else "Engulfed"
	return "Grappled"

# "3d6 acid", "3d6 acid and 3d6 fire", "1d10 hit points".
static func dice_words(r: Dictionary) -> String:
	var l := ["%s %s" % [str(r.dice), str(r.type) if str(r.get("type", "")) != "" else "hit points"]]
	for p in r.get("plus", []):
		l.append("%s %s" % [str(p.dice), str(p.type)])
	return " and ".join(l)

# Burning by itself, as this year has it: the DM's chip, a flask of Alchemist's Fire.
static func burning(year: String) -> Dictionary:
	return (BURNING if year == "2024" else FLASK).duplicate()

# Damage of this type stops its Regeneration: "acid", "slashing and fire".
static func stops(st: Dictionary, type: String) -> bool:
	return (regen(st).get("stop", []) as Array).any(func(k): return type.to_lower().contains(k))

# ---------- in the fight: e.harm, a list of such records on the entry of the one it hurts ----------
# at "now": once, at once (core/hit_back.gd heat: whoever hit an azer up close), gone when it's rolled.
# Each also says {uid: the hit that put it on, from_id, from: whose, held: tied to that hit's own condition, since: the
# turn it began on (core/turn_due.gd fresh), drunk: what a stirge has had so far, more: the same from other hits, which
# wait beside it: one of them undone takes only its own}.

static func of(e: Dictionary) -> Array:
	return e.get("harm", []) if e.get("harm") is Array else []

# A record from a message: only what it may hold.
static func clean(r) -> Dictionary:
	if not (r is Dictionary) or _find("^\\d{1,2}d\\d{1,3}(?:[+−-]\\d{1,3})?$", str(r.get("dice", ""))) == null:
		return {}
	var out := {"name": str(r.get("name", "")).left(40), "dice": str(r.dice), "type": str(r.get("type", "")).left(16), "at": str(r.get("at", "")) if str(r.get("at", "")) in ["end", "now"] else "start",
		"whose": "mon" if str(r.get("whose", "")) == "mon" else "own", "tie": str(r.get("tie", "")).left(20)}
	for k in ["uid", "from_id", "from"]:
		if str(r.get(k, "")) != "":
			out[k] = str(r[k]).left(40)
	if str(r.get("out", "")) != "":
		out["out"] = str(r.out).left(120)
	for k in ["once", "grows"]:
		if r.get(k, false) == true:
			out[k] = true
	for k in ["left", "drink", "drunk"]:
		if int(r.get(k, 0)) > 0:
			out[k] = clampi(int(r[k]), 1, 100 if k == "left" else 999)
	if r.get("plus") is Array:
		out["plus"] = (r.plus as Array).slice(0, 2).filter(func(p): return p is Dictionary and _find("^\\d{1,2}d\\d{1,3}$", str(p.get("dice", ""))) != null).map(func(p): return {"dice": str(p.dice), "type": str(p.get("type", "")).left(16)})
	if r.get("save") is Dictionary:
		out["save"] = {"ab": str(r.save.get("ab", "con")).left(3), "dc": clampi(int(r.save.get("dc", 10)), 1, 40)}
	return out

# Every hit's own record of one that's on: the one that counts first, then those that wait beside it.
static func all_of(r: Dictionary) -> Array:
	return [r] + (r.get("more", []) if r.get("more") is Array else [])

# The hits it comes from.
static func hits_of(r: Dictionary) -> Array:
	var out := []
	for x in all_of(r):
		out.append_array(x.uids if x.get("uids") is Array else [str(x.get("uid", ""))])
	return out

# One of those that are the same thing from several hits: burning twice is burning once (the hotter fire counts), a
# second infernal wound does nothing (2024: "doesn't already have an infernal wound"), nor a second poisoning by the
# same bite.
static func _one(l: Array) -> Dictionary:
	var top: Dictionary = l[0]
	for x in l:
		if str(x.tie) == "Burning" and int(str(x.dice).get_slice("d", 1)) > int(str(top.dice).get_slice("d", 1)):
			top = x
	var out := top.duplicate()
	var rest := l.filter(func(x): return not is_same(x, top)).map(func(x):
		var y: Dictionary = x.duplicate()
		y.erase("more")
		return y)
	out.erase("more")
	if rest.size():
		out["more"] = rest.slice(0, 8)
	return out

# On this one. 2014's infernal wound grows with each hit; anything else the same waits beside the one that counts.
static func put(e: Dictionary, rec: Dictionary) -> void:
	var l := of(e).duplicate()
	if rec.at == "now":  # each hit on an azer burns on its own
		e["harm"] = l + [rec]
		return
	var grows: bool = rec.get("grows", false) == true
	for i in l.size():
		var was: Dictionary = l[i]
		if str(was.name) != str(rec.name) or str(was.tie) != str(rec.tie) or not (str(was.get("from_id", "")) == str(rec.get("from_id", "")) or rec.tie == "Burning" or (rec.tie == "Infernal Wound" and not grows)):
			continue
		var all := all_of(was)
		var j := all.find_custom(func(x): return str(x.get("uid", "")) == str(rec.get("uid", "")))
		if j >= 0 or (was.get("uids") is Array and str(rec.get("uid", "")) in was.uids):  # that hit's own, told again
			if j >= 0:
				var mine: Dictionary = all[j]
				all[j] = mine.merged(rec, true)
				for k in ["since", "dice"]:
					if mine.has(k) and (k == "since" or mine.has("uids")):
						all[j][k] = mine[k]
				l[i] = _one(all)
		elif grows:
			var d := str(was.dice).split("d")
			l[i] = was.merged({"dice": "%dd%s" % [int(d[0]) + int(str(rec.dice).get_slice("d", 0)), d[1]], "uids": was.get("uids", [str(was.get("uid", ""))]) + [str(rec.get("uid", ""))]}, true)
		else:
			l[i] = _one(all + [rec])
		e["harm"] = l
		return
	e["harm"] = l + [rec]

# Off: by its name's word ("Burning"), or what that hit put on. The records that went.
static func off(e: Dictionary, tie: String, uid := "") -> Array:
	var gone := []
	var stay := []
	for r in of(e):
		if tie != "" and str(r.tie) != tie:
			stay.append(r)
		elif uid == "":
			gone.append_array(all_of(r))
		elif r.get("uids") is Array and uid in r.uids and (r.uids as Array).size() > 1:
			var d := str(r.dice).split("d")  # one hit's share of a wound that grew
			stay.append(r.merged({"dice": "%dd%s" % [int(d[0]) - int(d[0]) / (r.uids as Array).size(), d[1]], "uids": (r.uids as Array).filter(func(u): return u != uid)}, true))
		else:
			var left := []
			for x in all_of(r):
				(gone if uid in hits_of(x.merged({"more": null}, true)) else left).append(x)
			if left.size():
				stay.append(_one(left))
	if stay.is_empty():
		e.erase("harm")
	else:
		e["harm"] = stay
	return gone

# One of them, from that hit, whichever waits beside which.
static func from_hit(e: Dictionary, uid: String) -> bool:
	return of(e).any(func(r): return uid in hits_of(r))

# As chips to take off: a word each, but two stirges are two (an action pulls one of them off). [{n, tie, uid}]
static func chips(e: Dictionary) -> Array:
	var out := []
	var on := of(e).filter(func(r): return str(r.tie) == "Attached")
	for w in words(e):
		if w != "Attached" or on.size() < 2:
			out.append({"n": w, "tie": w, "uid": ""})
		else:
			out.append_array(on.map(func(r): return {"n": "Attached: %s" % str(r.get("from", "")), "tie": w, "uid": str(r.get("uid", ""))}))
	return out

# The words shown on it: "Burning", "Swallowed". (One tied to a condition shows as that condition.)
static func words(e: Dictionary) -> Array:
	var out := []
	for r in of(e):
		if str(r.tie) in OWN and not (str(r.tie) in out):
			out.append(str(r.tie))
	return out
