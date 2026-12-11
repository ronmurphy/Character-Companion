# Grapple and Shove (the turn strip's Action list, ui/turn_ui.gd _grapple_chips): each takes one
# attack of the Attack action. The free rules: SRD 5.1 (2014) contests your Athletics with the
# target's Athletics or Acrobatics; SRD 5.2 (2024) has the target save, STR or DEX, against
# 8 + your STR modifier + your Proficiency Bonus. Either way the target is at most one size larger.
extends RefCounted

const U := preload("res://core/util.gd")
const Edition := preload("res://core/edition.gd")
const Monsters := preload("res://core/monsters.gd")

const SIZES := "TSMLHG"  # Tiny … Gargantuan, by their first letter

# A size's place in SIZES ("Large", "L"), -1 when it isn't one.
static func size_rank(s: String) -> int:
	var c := s.strip_edges().substr(0, 1).to_upper()
	return SIZES.find(c) if c != "" else -1

# Can this character grapple or shove that token? 1: yes, 0: it's too big, -1: a size is unknown
# (the sheet doesn't say, or no target), so the player is told to check.
static func size_ok(ch: Dictionary, tk: Dictionary) -> int:
	var mine := size_rank(str(U.dg(ch, "identity").get("size", "")))
	if mine < 0 or tk.is_empty():
		return -1
	var theirs := size_rank(Monsters.token_size(tk))
	if theirs < 0:
		return -1
	return 1 if theirs <= mine + 1 else 0

# 2024: the target's save DC (and a grapple's escape DC).
static func dc(computed: Dictionary) -> int:
	var str_mod := int(U.dg(U.dg(computed, "abilities"), "str").get("mod", 0))
	return 8 + str_mod + int(computed.get("profBonus", 2))

# 2014: the sheet's Athletics (its total, and "adv"/"dis"/"" from its own flags; both cancel).
static func athletics(computed: Dictionary) -> Dictionary:
	for sk in computed.get("skills", []):
		if sk is Dictionary and str(sk.get("id", "")) == "athletics":
			var a: bool = sk.get("advantage", false) == true
			var d: bool = sk.get("disadvantage", false) == true
			return {"total": int(sk.get("total", 0)), "mode": ("adv" if a else "dis") if a != d else ""}
	return {"total": 0, "mode": ""}

# The history's line (ui/combat_log.gd words, k "grapple"): [title, line under it].
# e: {who, to, what: Grapple|Shove, how: push|prone (a shove's), rules, roll (2014), dc (2024), size}
static func words(e: Dictionary) -> Array:
	var what := str(e.get("what", "Grapple"))
	var to := str(e.get("to", ""))
	var title := ("%s → %s · %s" % [str(e.get("who", "?")), to, what]) if to != "" else "%s · %s" % [str(e.get("who", "?")), what]
	var how := str(e.get("how", ""))
	if what == "Shove":
		title += ": knock Prone" if how == "prone" else ": push 5 ft"
	var sub := ""
	if str(e.get("rules", "2014")) == "2024":
		var n := int(e.get("dc", 0))
		var fail := "Grappled (escape DC %d)" % n
		if what == "Shove":
			fail = "Prone" if how == "prone" else "pushed 5 ft away"
		sub = "STR or DEX save DC %d; on a fail, %s" % [n, fail]
	else:
		sub = "Athletics %d: %s Athletics or Acrobatics to beat it" % [int(e.get("roll", 0)), (to + "'s") if to != "" else "the target's"]
	if int(e.get("size", 1)) < 0:
		sub += " · size not checked (at most one size larger)"
	return [title, sub]
