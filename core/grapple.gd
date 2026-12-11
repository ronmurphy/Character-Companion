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

# The target's side, a monster's from its stat block (the user, 2026-12-11: "i can't roll an
# athletics, it isnt shown"): its better choice. 2014: Athletics or Acrobatics (the stat block's
# skill, else STR or DEX); 2024: a STR or DEX save. {ab, bonus}
static func monster_side(st: Dictionary, e: Dictionary) -> Dictionary:
	if str(e.get("rules", "2014")) == "2024":
		var s := Monsters.save_bonus(st, "str")
		var d := Monsters.save_bonus(st, "dex")
		return {"ab": "STR save" if s >= d else "DEX save", "bonus": maxi(s, d)}
	var Checks = load("res://core/checks.gd")
	var a: int = Checks.monster_bonus(st, {"skill": "athletics", "ability": "str"})
	var c: int = Checks.monster_bonus(st, {"skill": "acrobatics", "ability": "dex"})
	return {"ab": "Athletics" if a >= c else "Acrobatics", "bonus": maxi(a, c)}

# Does the player win against the target's total? 2014: beat it (a tie leaves things as they were);
# 2024: the save failed.
static func player_wins(e: Dictionary, total: int) -> bool:
	if str(e.get("rules", "2014")) == "2024":
		return total < int(e.get("dc", 0))
	return int(e.get("roll", 0)) > total

# A grapple still holding: won, a Grapple, not taken back, not escaped or ended.
static func holding(e: Dictionary) -> bool:
	return str(e.get("k", "")) == "grapple" and str(e.get("what", "")) == "Grapple" and e.get("won", false) == true \
		and not e.get("undone", false) and not (e.get("escaped") is Dictionary) and str(e.get("ended", "")) == ""

# What a win puts on the target's token: Grappled, Prone, or "" (a push: the DM drags it 5 ft).
static func condition(e: Dictionary) -> String:
	if str(e.get("what", "")) == "Grapple":
		return "Grappled"
	return "Prone" if str(e.get("how", "")) == "prone" else ""

# The target's roll in words: "Athletics: d20 (9) + 2 = 11 vs Eri's 17", "DEX save: d20 (9) + 0 = 9 vs DC 13".
static func them_said(e: Dictionary) -> String:
	var th: Dictionary = e.get("them", {}) if e.get("them") is Dictionary else {}
	var b := int(th.get("b", 0))
	var vs := ("DC %d" % int(e.get("dc", 0))) if str(e.get("rules", "2014")) == "2024" else "%s's %d" % [str(e.get("who", "?")), int(e.get("roll", 0))]
	return "%s: d20 (%d) %s = %d vs %s" % [str(th.get("ab", "")), int(th.get("d", 0)), ("+ %d" % b) if b >= 0 else ("− %d" % -b), int(th.get("tot", 0)), vs]

# A win's result in a few words: "Prone", "Grappled", "pushed 5 ft".
static func won_said(e: Dictionary) -> String:
	var n := condition(e)
	return n if n != "" else "pushed 5 ft"

# The history's line (ui/combat_log.gd words, k "grapple"): [title, line under it].
# e: {who, to, what: Grapple|Shove, how: push|prone (a shove's), rules, roll (2014), dc (2024), size;
#   once the DM's device rolled the target's side (ui/hit_card.gd grapple_roll): them {ab, d, b, tot}, won}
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
	if e.get("them") is Dictionary:
		var who := to if to != "" else "it"
		sub = them_said(e) + ": " + (("%s is %s" % [who, won_said(e)]) if e.get("won", false) else "%s resists" % who)
		if e.get("call", false):
			sub += " · the DM's call"
		if e.get("escaped") is Dictionary:
			sub += " · then it escaped (%s %d vs %d)" % [str(e.escaped.get("ab", "")), int(e.escaped.get("tot", 0)), int(e.escaped.get("vs", 0))]
		elif str(e.get("ended", "")) != "":
			sub += " · " + str(e.ended)
	if int(e.get("size", 1)) < 0:
		sub += " · size not checked (at most one size larger)"
	return [title, sub]
