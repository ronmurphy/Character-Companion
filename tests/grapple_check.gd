# Grapple and Shove (core/grapple.gd; the turn strip's Action list): the size rule, 2014's
# Athletics with its own advantage, 2024's save DC, and the history's words. Its own character,
# no sample needed.
#   godot --headless --path . -s res://tests/grapple_check.gd
extends SceneTree

const Grapple := preload("res://core/grapple.gd")
const Rules := preload("res://core/engine.gd")
const Play := preload("res://core/play.gd")
const Edition := preload("res://core/edition.gd")
const CombatLog := preload("res://ui/combat_log.gd")
const Themes := preload("res://ui/themes.gd")

var fails := 0

func eq(what: String, got, want) -> void:
	if str(got) == str(want):
		print("ok   ", what)
	else:
		fails += 1
		print("FAIL ", what, ": got ", got, ", want ", want)

func _initialize() -> void:
	# A level 5 fighter (Proficiency Bonus 3), STR 16 (+3), proficient in Athletics.
	var eri := {"identity": {"name": "Eri", "size": "Medium"}, "meta": {"rules": "2014"},
		"abilities": {"str": {"base": 16.0}, "dex": {"base": 12.0}, "con": {"base": 14.0}, "int": {"base": 10.0}, "wis": {"base": 10.0}, "cha": {"base": 8.0}},
		"classes": [{"name": "Fighter", "level": 5, "hitDie": 10.0}], "modifiers": [{"type": "proficiency", "subType": "athletics"}]}
	var comp: Dictionary = Rules.compute(eri)

	# Sizes: at most one larger than you.
	eq("size letters and words", [Grapple.size_rank("Tiny"), Grapple.size_rank("M"), Grapple.size_rank("large"), Grapple.size_rank(""), Grapple.size_rank("Big")], [0, 2, 3, -1, -1])
	eq("Medium grapples Large, not Huge", [Grapple.size_ok(eri, {"id": "a", "size": "Large"}), Grapple.size_ok(eri, {"id": "b", "size": "Huge"})], [1, 0])
	eq("a size letter on the picture (ogre-L)", Grapple.size_ok(eri, {"id": "c", "art": "ogre-L"}), 1)
	eq("no target: not checked", Grapple.size_ok(eri, {}), -1)
	var nosize: Dictionary = eri.duplicate(true)
	nosize.identity.erase("size")
	eq("the sheet has no size: not checked", Grapple.size_ok(nosize, {"id": "a", "size": "Large"}), -1)
	var small: Dictionary = eri.duplicate(true)
	small.identity.size = "Small"
	eq("Small: Medium yes, Large no", [Grapple.size_ok(small, {"id": "a", "size": "Medium"}), Grapple.size_ok(small, {"id": "b", "size": "L"})], [1, 0])

	# 2014: the sheet's Athletics, and its advantage from the sheet.
	eq("Athletics: STR 3 + proficiency 3, no advantage", Grapple.athletics(comp), {"total": 6, "mode": ""})
	var adv: Dictionary = eri.duplicate(true)
	adv.modifiers.append({"type": "advantage", "subType": "athletics"})
	eq("advantage on Athletics", Grapple.athletics(Rules.compute(adv)).mode, "adv")
	eq("the roll takes it (asked for)", Play.roll_d20(eri, "check", "str", "adv").mode, "adv")
	var nosk := Grapple.athletics({})
	eq("no skills: 0, no mode", [nosk.total, nosk.mode], [0, ""])

	# 2024: DC 8 + STR + Proficiency Bonus; the edition from the sheet or the table's lock.
	eq("save DC 8 + 3 + 3", Grapple.dc(comp), 14)
	eq("edition: the sheet's", Edition.of(eri), "2014")
	Edition.lock = "2024"
	eq("edition: the table's lock wins", Edition.of(eri), "2024")
	Edition.lock = ""

	# The history's words (ui/combat_log.gd).
	var t: Dictionary = Themes.get_theme("obsidian")
	var w14: Array = CombatLog.words({"k": "grapple", "who": "Eri", "to": "Goblin", "what": "Grapple", "rules": "2014", "roll": 17, "size": 1}, t)
	eq("2014 grapple", [w14[0], w14[1]], ["Eri → Goblin · Grapple", "Athletics 17: Goblin's Athletics or Acrobatics to beat it"])
	var w24: Array = CombatLog.words({"k": "grapple", "who": "Eri", "to": "Goblin", "what": "Grapple", "rules": "2024", "dc": 13, "size": 1}, t)
	eq("2024 grapple", w24[1], "STR or DEX save DC 13; on a fail, Grappled (escape DC 13)")
	var sh24: Array = CombatLog.words({"k": "grapple", "who": "Eri", "to": "Goblin", "what": "Shove", "how": "prone", "rules": "2024", "dc": 13, "size": 1}, t)
	eq("2024 shove, Prone", [sh24[0], sh24[1]], ["Eri → Goblin · Shove: knock Prone", "STR or DEX save DC 13; on a fail, Prone"])
	var push: Array = CombatLog.words({"k": "grapple", "who": "Eri", "what": "Shove", "how": "push", "rules": "2014", "roll": 9, "size": -1}, t)
	eq("2014 shove, no target, size unchecked", [push[0], push[1]], ["Eri · Shove: push 5 ft", "Athletics 9: the target's Athletics or Acrobatics to beat it · size not checked (at most one size larger)"])
	var undone: Array = CombatLog.words({"k": "grapple", "who": "Eri", "to": "Goblin", "what": "Grapple", "rules": "2024", "dc": 13, "undone": true}, t)
	eq("undone", [str(undone[1]).begins_with("undone · was "), undone[2] == t.text2], [true, true])

	print("grapple: %d failed" % fails)
	quit(1 if fails else 0)
