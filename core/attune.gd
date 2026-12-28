extends RefCounted
# Who may attune to a magic item: "requires attunement by a druid, sorcerer, warlock, or wizard", "by a spellcaster",
# "by a dwarf", "by a creature of good alignment" (SRD 5.1 page 206 and each item; 5.2 the same). The app says so and
# the player may do it all the same: the DM can have ruled otherwise.

const U := preload("res://core/util.gd")
const Edition := preload("res://core/edition.gd")
const Effects := preload("res://core/effects.gd")
const Play := preload("res://core/play.gd")
const SRDItems := preload("res://core/srd_items.gd")
const SpellList := preload("res://core/spell_list.gd")
const CLASSES := ["artificer", "barbarian", "bard", "cleric", "druid", "fighter", "monk", "paladin", "ranger", "rogue", "sorcerer", "warlock", "wizard"]

# "by a druid", "outdoors at night"; "" when anyone may. The item's own words (attuneBy), else the free rules' item of
# that name: one added before the app kept them.
static func who(ch: Dictionary, it: Dictionary) -> String:
	if not U.truthy(it.get("requiresAttunement")):
		return ""
	return str(it.get("attuneBy", "")) if it.has("attuneBy") else str(SRDItems.find(str(it.get("name", "")), Edition.of(ch)).get("attuneBy", ""))

# "Requires Attunement by a Druid" -> "by a druid".
static func tidy(words: String) -> String:
	var m := RegEx.create_from_string("(?i)(?:requires )?attunement[ :]+(.+)").search(words)
	var w := (m.get_string(1) if m != null else words).strip_edges().trim_suffix(".").to_lower()
	return w if w == "" or w.begins_with("by ") or w.begins_with("outdoors") else "by a " + w.trim_prefix("a ")

# Why the rules say this character can't attune to it, "" when they can or the app can't tell.
static func why_not(ch: Dictionary, it: Dictionary) -> String:
	var w := who(ch, it)
	if w == "":
		return ""
	if w.contains("at night"):
		return "You attune to it %s." % w
	var said := "The rules keep it for %s." % w.trim_prefix("by ")
	var al := RegEx.create_from_string("of (good|evil) alignment").search(w)
	if al != null:
		var mine := str(U.orv(U.dg(ch, "identity").get("alignment"), "")).to_lower()
		return "" if mine.strip_edges() == "" or mine.contains(al.get_string(1)) else said
	# 2014's Thief 13: "You ignore all class, race, and level requirements on the use of magic items."
	if Edition.of(ch) == "2014" and Effects.has_feature(ch, "Use Magic Device"):
		return ""
	var told := false
	for c in CLASSES:
		if RegEx.create_from_string("\\b%s\\b" % c).search(w) != null:
			told = true
			if U.ag(ch, "classes").any(func(x): return str(x.get("name", "")).to_lower().contains(c)):
				return ""
	if w.contains("spellcaster"):
		told = true
		if casts(ch):
			return ""
	if w.contains("dwarf"):
		told = true
		if str(U.dg(ch, "identity").get("species", "")).to_lower().contains("dwarf"):
			return ""
		if w.contains("belt of dwarvenkind") and U.ag(ch, "items").any(func(x): return U.truthy(x.get("attuned")) and str(x.get("name", "")).to_lower().contains("belt of dwarvenkind")):
			return ""
	return said if told else ""

# "A creature qualifies if it can cast at least one spell using its traits or features, not using a magic item or the like."
static func casts(ch: Dictionary) -> bool:
	return SpellList.casters(ch).size() > 0 or U.ag(ch, "spells").any(func(s): return s is Dictionary and not (s.get("item") is Dictionary) and not Play._ddb_item(ch, s))
