# A dragonborn's Breath Weapon (SRD section 2): its area is put on the map and saved against as an area spell's is
# (ui/sheet.gd breathe, _send_area), but it isn't a spell: no slot, no Counterspell, no Magic Resistance.
#   2014 (SRD 5.1 page 5): an action, once a short or long rest. The dragon says the shape and the save. 2d6, 3d6
#     at level 6, 4d6 at 11, 5d6 at 16.
#   2024 (SRD 5.2 page 84): in place of one attack of the Attack action, as often as the proficiency bonus. A
#     15-foot cone or a 30-foot line, picked each time, a DEX save. 1d10, 2d10 at 5, 3d10 at 11, 4d10 at 17.
# Both: DC 8 + CON + the proficiency bonus, half on a save.
extends RefCounted

const U := preload("res://core/util.gd")
const Play := preload("res://core/play.gd")
const Edition := preload("res://core/edition.gd")
const ClassPlay := preload("res://core/class_play.gd")

const NAME := "Breath Weapon"
const CONE := {"shape": "cone", "size": 15, "range": 0, "from_self": true}
const LINE := {"shape": "line", "size": 30, "width": 5, "range": 0, "from_self": true}
const LINES := ["Black", "Blue", "Brass", "Bronze", "Copper"]  # 2014's dragons that breathe a line

static func is_name(n: String) -> bool:
	return n.begins_with(NAME)

# Which dragon ("" when the sheet doesn't say): "Draconic Ancestry: Red" by the app's own maker, an import's option.
static func dragon(ch: Dictionary) -> String:
	for f in U.ag(ch, "features"):
		if f is Dictionary and ["Draconic Ancest", NAME].any(func(w): return str(f.get("name", "")).begins_with(w) or str(f.get("source", "")).contains(w)):
			for d in ClassPlay.DRAGONS:
				if RegEx.create_from_string("\\b%s\\b" % d).search(str(f.name)) != null:
					return d
	return ""

# This character's: {dice, type, save, dc, shapes (core/area.gd's, by their words), turn ("action", "attack"), key
# (its counter, "" without one), left}. {} without one, or when the sheet doesn't say the dragon or the damage.
static func of(ch: Dictionary, computed := {}) -> Dictionary:
	var has := U.ag(ch, "features").filter(func(f): return f is Dictionary and is_name(str(f.get("name", ""))))
	if has.is_empty():
		return {}
	var y24 := Edition.is_2024(ch)
	# (Another book's dragonborn, by the 2014 rules, has other dice: its words only.)
	if not y24 and has.any(func(f): return str(f.get("description", "")).contains("d10")):
		return {}
	var d := dragon(ch)
	var type := str(ClassPlay.DRAGONS.get(d, ""))
	if type == "" and y24:  # the damage named, or what they resist by it
		for f in has:
			for t in ClassPlay.DRAGONS.values():
				if type == "" and str(f.name).to_lower().contains(t):
					type = t
		for m in U.ag(ch, "modifiers"):
			if type == "" and m is Dictionary and str(m.get("type", "")) == "resistance" and str(m.get("subType", "")) in ClassPlay.DRAGONS.values() \
					and [m.get("source"), m.get("from")].any(func(w): return ["Damage Resistance", "Draconic Ancest", "Dragonborn"].any(func(x): return str(w).contains(x))):
				type = str(m.subType)
	if type == "":
		return {}
	var c: Dictionary = computed if not computed.is_empty() else load("res://core/engine.gd").compute(ch)
	var lv := int(c.get("level", 1))
	var out := {"type": type, "dc": 8 + int(c.abilities.con.mod) + int(c.profBonus), "key": "", "left": 1}
	if y24:
		out.merge({"dice": "%dd10" % (4 if lv >= 17 else (3 if lv >= 11 else (2 if lv >= 5 else 1))), "save": "dex", "turn": "attack", "shapes": {"15-ft cone": CONE, "30-ft line": LINE}})
	else:
		out.merge({"dice": "%dd6" % (5 if lv >= 16 else (4 if lv >= 11 else (3 if lv >= 6 else 2))), "save": "con" if d in ["Green", "Silver", "White"] else "dex", "turn": "action",
			"shapes": {"30-ft line": LINE} if d in LINES else {"15-ft cone": CONE}})
	for tr in Play.trackers(ch):
		if str(tr.kind) == "resource" and is_name(str(tr.name)) and out.key == "":
			out.key = str(tr.key)
			out.left = maxi(0, int(tr.max) - int(tr.used))
	return out

# One use spent. False with none left.
static func spend(ch: Dictionary, b: Dictionary) -> bool:
	return ClassPlay.spend_one(ch, str(b.key))
