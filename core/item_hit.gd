# What an item adds to a hit for a charge, or once a dawn, and what its last charge does (the user's pick A, 2026-12-25:
# mockups/shots/app/srd-7-14-options-spend-on-hit.jpg). The free rules, both years:
#   Staff of Striking: "When you hit with a melee attack using it, you can expend up to 3 of its charges. For each
#     charge you expend, the target takes an extra 1d6 force damage."
#   Staff of Withering: "On a hit … you can expend 1 charge to deal an extra 2d10 necrotic damage", and a DC 15 CON save
#     "or have disadvantage for 1 hour on any ability check or saving throw that uses Strength or Constitution".
#   Staff of Power, 2014 only, Power Strike: 1 charge, 1d6 force.
#   Staff of Thunder and Lightning, each once a dawn: Lightning, 2d6 more; Thunder, a DC 17 CON save "or become stunned
#     until the end of your next turn"; 2024 also both at once, "immediately after you hit", as a Bonus Action, which
#     "doesn't expend the daily use of those properties".
# Asked on the hit's own card, beside a monk's (core/after_hit.gd groups; ui/after_hit.gd); the dice go to the DM's
# device as damage of their own, with their own Undo (ui/sheet.gd _item_strike).
# The last charge: "If you expend the last charge, roll a d20. On a 1, …": read from the item's own words (last).
extends RefCounted

const U := preload("res://core/util.gd")
const Edition := preload("res://core/edition.gd")
const SRD := preload("res://core/srd_items.gd")
const ItemSpells := preload("res://core/item_spells.gd")

# By the start of its name. max, regain: its charges, for one whose entry came without them. rows: k (its own key), t
# (its button; with most over 1 a button each number), most (charges at once), dice (for each charge), type, save and dc,
# p (what the DM's device puts on: core/after_hit.gd SAVE), dawn (no charge: once a dawn), alone (not with another of
# them, and it takes the bonus action).
const STAFFS := {
	"staff of striking": {"max": 10, "regain": "regains 1d6 + 4 expended charges daily at dawn",
		"both": [{"k": "force", "most": 3, "dice": "1d6", "type": "force"}]},
	"staff of withering": {"max": 3, "regain": "regains 1d3 expended charges daily at dawn",
		"both": [{"k": "wither", "most": 1, "dice": "2d10", "type": "necrotic", "p": "Wither", "save": "con", "dc": 15}]},
	"staff of power": {"max": 20, "regain": "regains 2d8 + 4 expended charges daily at dawn",
		"2014": [{"k": "force", "most": 1, "dice": "1d6", "type": "force"}]},
	"staff of thunder and lightning": {
		"both": [{"k": "lightning", "t": "Lightning", "dice": "2d6", "type": "lightning", "dawn": true},
			{"k": "thunder", "t": "Thunder", "p": "Stun", "save": "con", "dc": 17, "dawn": true},
			{"k": "storm", "t": "Both, as a bonus action", "dice": "2d6", "type": "lightning", "p": "Stun", "save": "con", "dc": 17, "dawn": true, "alone": true, "only": "2024"}]}}

static func _item(ch: Dictionary, id: String) -> Dictionary:
	for it in U.ag(ch, "items"):
		if it is Dictionary and id != "" and str(it.get("id", "")) == id:
			return it
	return {}

static func _of(it: Dictionary) -> Dictionary:
	var n := str(it.get("name", "")).strip_edges().to_lower()
	for k in STAFFS:
		if n.begins_with(k):
			return STAFFS[k]
	return {}

# What it can add to this hit: one group for the hit's card ([] for none), as core/after_hit.gd groups has them.
# at: {far: it was thrown, bonus: the bonus action is there to take, crit: its dice twice}.
static func groups(ch: Dictionary, a: Dictionary, at := {}) -> Array:
	var it := _item(ch, str(a.get("item", "")))
	if it.is_empty() or a.get("ranged", false) == true or at.get("far", false) == true:
		return []
	if U.truthy(it.get("requiresAttunement")) and not U.truthy(it.get("attuned")):
		return []
	var e := _of(it)
	var year := "2024" if Edition.is_2024(ch) else "2014"
	var rows: Array = e.get(year, e.get("both", []))
	if rows.is_empty():
		return []
	if e.has("max") and not (it.get("charges") is Dictionary):
		it["charges"] = {"max": int(e.max), "used": 0, "resetText": str(e.regain), "reset": "dawn"}
	var left: int = ItemSpells.charges(it)[0]
	var used := U.dg(U.dg(ch, "state"), "itemDawn")
	var base := {"id": str(it.id), "item": str(it.name), "y24": year == "2024"}
	var twice := 2 if at.get("crit", false) == true else 1
	base["crit"] = twice == 2
	var opts := []
	for r in rows:
		if str(r.get("only", year)) != year or (r.get("alone", false) and not at.get("bonus", false)):
			continue
		if r.get("dawn", false):
			if int(U.num(used.get(_dawn(it, r), 0))) <= 0:
				opts.append(base.merged({"p": str(r.get("p", "Item")), "k": r.k, "t": r.t, "n": 0, "save": str(r.get("save", "")), "dc": int(r.get("dc", 0)), "dice": _times(str(r.dice), twice) if r.has("dice") else "",
					"type": str(r.get("type", "")), "dawn": _dawn(it, r), "alone": r.get("alone", false)}))
			continue
		for n in range(1, mini(int(r.most), left) + 1):
			opts.append(base.merged({"p": str(r.get("p", "Item")), "k": r.k, "n": n, "t": str(n) if int(r.most) > 1 else "Add %s %s" % [r.dice, r.type], "save": str(r.get("save", "")), "dc": int(r.get("dc", 0)),
				"dice": _times(str(r.dice), n * twice), "type": str(r.type), "left": left, "alone": false}))
	if opts.is_empty():
		return []
	if e.has("max"):
		var most := int(rows[0].most)
		return [{"key": "item", "most": 1, "head": ("Charges on this hit · %d left" if most > 1 else "For 1 charge · %d left") % left, "opts": opts}.merged({"none": true} if most > 1 else {})]
	return [{"key": "item", "most": 2, "head": "Each once a day, back at dawn", "opts": opts}]

static func _dawn(it: Dictionary, r: Dictionary) -> String:
	return "%s:hit:%s" % [str(it.get("id", "")), str(r.k)]

static func _times(dice: String, n: int) -> String:
	return "%dd%s" % [dice.get_slice("d", 0).to_int() * n, dice.get_slice("d", 1)]

# An option of the card's that's an item's (not a monk's).
static func is_ours(o: Dictionary) -> bool:
	return o.has("item")

# What one adds, in a sentence for the card.
static func does(o: Dictionary) -> String:
	var out := []
	if str(o.get("dice", "")) != "":
		out.append("Adds %s %s%s" % [o.dice, o.type, " (twice the dice: a critical hit)" if o.get("crit", false) else ""])
	if str(o.p) == "Stun":
		out.append("%sa CON save against DC %d, or it's Stunned until your next turn ends" % ["and " if out.size() else "", int(o.dc)])
	elif str(o.p) == "Wither":
		out.append("and a CON save against DC %d. On a fail: disadvantage on its STR and CON checks and saves, for an hour" % int(o.dc))
	var s := ", ".join(out)
	s = s.left(1).to_upper() + s.substr(1) + "."
	if int(o.get("n", 0)) > 0:
		var left := int(o.left) - int(o.n)
		s += " %s left." % ("1 charge" if left == 1 else "%d charges" % left if left > 0 else "No charges")
	return s

# What a failed save does, after "or".
static func or_else(o: Dictionary) -> String:
	return "it's Stunned until your next turn ends" if str(o.p) == "Stun" else "disadvantage on its STR and CON checks and saves for an hour"

# What the DM's card and History call it: "Staff of Striking, 2 charges", "Staff of Thunder and Lightning: Thunder". Never
# only the item's name: that's its swing's own line (ui/sheet.gd _hit_line).
static func title(ours: Array) -> String:
	var o: Dictionary = ours[0]
	if o.has("dawn"):
		return "%s: %s" % [o.item, " and ".join(ours.map(func(x): return {"lightning": "Lightning", "thunder": "Thunder", "storm": "both"}[str(x.k)]))]
	return "%s, %s" % [o.item, charges_said(ours)]

static func charges_said(ours: Array) -> String:
	var n := 0
	for o in ours:
		n += int(o.get("n", 0))
	return "1 charge" if n == 1 else "%d charges" % n

# The save for the DM's device (core/after_hit.gd clean): {} for none. Both years' Thunder is till the end of your next
# turn, as 2014's Stunning Strike.
static func save(o: Dictionary) -> Dictionary:
	return {} if str(o.get("save", "")) == "" else {"p": o.p, "dc": int(o.dc), "y24": o.y24 and str(o.p) != "Stun", "name": "Thunder" if str(o.p) == "Stun" else "Withering"}

# Its charges or its use, spent: false when they're gone meanwhile. Spent again (the DM calls that hit a hit after all):
# what its last charge's d20 did stands again too.
static func spend(ch: Dictionary, o: Dictionary) -> bool:
	var it := _item(ch, str(o.id))
	if it.is_empty():
		return false
	if not ItemSpells.spend(ch, {"id": o.id, "n": int(o.get("n", 0))}.merged({"dawn": true, "key": str(o.dawn)} if o.has("dawn") else {})):
		return false
	_swap(it, o, "broken", "whole")
	some_back(ch, str(o.id), int(o.get("gave", 0)))
	return true

# …and given back: nothing came of it. Nor of the d20 its last charge asked for: a staff that 1 destroyed is whole again
# (o.whole, kept by before_last), and a 20's charges (o.gave) go.
static func unspend(ch: Dictionary, o: Dictionary) -> void:
	var it := _item(ch, str(o.id))
	_swap(it, o, "whole", "broken")
	if int(o.get("gave", 0)) > 0 and it.get("charges") is Dictionary:
		it.charges["used"] = mini(int(U.num(it.charges.get("max"))), int(U.num(it.charges.get("used"))) + int(o.gave))
	ItemSpells.unspend(ch, {"id": o.id, "n": int(o.get("n", 0))}.merged({"dawn": true, "key": str(o.dawn)} if o.has("dawn") else {}))

# The item as o[from] has it, and what it was till now in o[to].
static func _swap(it: Dictionary, o: Dictionary, from: String, to: String) -> void:
	if it.is_empty() or not (o.get(from) is Dictionary):
		return
	o[to] = it.duplicate(true)
	it.clear()
	it.merge(o[from])
	o.erase(from)

# ---------- the last charge ----------

static func _words(ch: Dictionary, it: Dictionary) -> String:
	var txt := RegEx.create_from_string("<[^>]+>").sub(str(U.orv(it.get("description"), "")), " ", true).replace("’", "'")
	if txt.strip_edges() == "":
		txt = str(SRD.find(str(it.get("name", "")), "2024" if Edition.is_2024(ch) else "2014").get("description", ""))
	return RegEx.create_from_string("\\s+").sub(txt, " ", true)

# What a d20 does now that its last charge is spent: {} for an item with charges left, or one whose words don't ask for
# it. {id, item, one: "the staff turns to water and is destroyed" ("" for nothing), how ("gone", "plain": a plain quarterstaff,
# "weak": only its + to attacks), back: the dice of charges a 20 gives ("" for none)}.
static func last(ch: Dictionary, id: String) -> Dictionary:
	var it := _item(ch, id)
	if it.is_empty() or int(U.num(it.get("quantity", 1))) <= 0:
		return {}
	var c := ItemSpells.charges(it)
	if int(c[1]) <= 0 or int(c[0]) > 0:
		return {}
	var txt := _words(ch, it)
	var at := RegEx.create_from_string("(?i)last charge, roll (?:a |1)d20\\.").search(txt)
	if at == null:
		return {}
	var rest := txt.substr(at.get_end(), 260)
	var one := RegEx.create_from_string("^ ?On a 1, ([^.]+)\\.").search(rest)
	var back := RegEx.create_from_string("On a 20, [^.]*?regains (\\d+d\\d+) ?\\+ ?(\\d+)").search(rest)
	if one == null and back == null:
		return {}
	var w := one.get_string(1) if one != null else ""
	return {"id": id, "item": str(it.name), "one": w, "how": "" if w == "" else ("weak" if w.contains("retains") else ("plain" if w.contains("nonmagical") else "gone")), "back": "%s+%s" % [back.get_string(1), back.get_string(2)] if back != null else ""}

# Before that d20 does anything: the item as it is, with the hit that spent its last charge (o, for unspend).
static func before_last(ch: Dictionary, o: Dictionary) -> void:
	o["whole"] = _item(ch, str(o.id)).duplicate(true)

# The d20 came up a 1.
static func spent_out(ch: Dictionary, id: String, l: Dictionary) -> void:
	var it := _item(ch, id)
	if it.is_empty():
		return
	if str(l.how) == "gone":
		it["quantity"] = maxi(0, int(U.num(it.get("quantity", 1))) - 1)
		if int(it.quantity) <= 0:
			it["equipped"] = false
			it["attuned"] = false
		return
	var was := str(it.name)
	var plus := 0
	for m in U.ag(it, "modifiers"):
		if m is Dictionary and str(m.get("type", "")) == "bonus" and str(m.get("subType", "")) == "magic":
			plus = int(U.num(m.get("value")))
	it.erase("gems")
	it.merge({"charges": null, "rarity": null, "modifiers": [], "requiresAttunement": false, "attuned": false, "magic": false, "name": "Quarterstaff"}, true)
	it["description"] = "Once a %s. Its last charge was spent, and the d20 came up a 1." % was
	if str(l.how) == "weak" and plus > 0:
		it["name"] = "Quarterstaff, +%d" % plus
		it["magic"] = true
		it["modifiers"] = [{"type": "bonus", "subType": "magic", "value": plus}]

# …or a 20: n charges back.
static func some_back(ch: Dictionary, id: String, n: int) -> void:
	var it := _item(ch, id)
	if it.get("charges") is Dictionary:
		it.charges["used"] = maxi(0, int(U.num(it.charges.get("used"))) - n)
