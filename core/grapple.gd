# Grapple and Shove (the turn strip's Action list, ui/turn_ui.gd _grapple_chips): each takes one
# attack of the Attack action. The free rules: SRD 5.1 (2014) contests your Athletics with the
# target's Athletics or Acrobatics; SRD 5.2 (2024) has the target save, STR or DEX, against
# 8 + your STR modifier + your Proficiency Bonus. Either way the target is at most one size larger.
extends RefCounted

const U := preload("res://core/util.gd")
const Edition := preload("res://core/edition.gd")
const Monsters := preload("res://core/monsters.gd")
const SaveEdge := preload("res://core/save_edge.gd")
const Lasting := preload("res://core/lasting.gd")

const SIZES := "TSMLHG"  # Tiny … Gargantuan, by their first letter

# A size's place in SIZES ("Large", "L"), -1 when it isn't one.
static func size_rank(s: String) -> int:
	var c := s.strip_edges().substr(0, 1).to_upper()
	return SIZES.find(c) if c != "" else -1

# A character's size now, its place in SIZES (-1: the sheet doesn't say): the beast's in Wild Shape, Large with a 2024
# goliath's Large Form, and one up or down with Enlarge, Reduce or their potions (core/item_play.gd grown).
static func size_now(ch: Dictionary) -> int:
	var P = load("res://core/play.gd")
	var sh: Dictionary = P.shape(ch)
	var r := size_rank(str(Monsters.stats(str(sh.get("key", "")), "2024" if P.shape_rules(ch) == "2024" else "2014").get("size", ""))) if not sh.is_empty() else -1
	if r < 0:
		r = 3 if "Large Form" in U.ag(U.dg(ch, "state"), "effects") else size_rank(str(U.dg(ch, "identity").get("size", "")))
	return clampi(r + load("res://core/item_play.gd").grown(ch), 0, 5) if r >= 0 else -1

# Can this character grapple or shove that token? 1: yes, 0: it's too big, -1: a size is unknown
# (the sheet doesn't say, or no target), so the player is told to check.
static func size_ok(ch: Dictionary, tk: Dictionary) -> int:
	var mine := size_now(ch)
	if mine < 0 or tk.is_empty():
		return -1
	var theirs := size_rank(Monsters.token_size(tk))
	if theirs < 0:
		return -1
	return 1 if theirs <= mine + 1 else 0

# What fills both hands, in words, or [] with one free: a grapple takes "at least one free hand" (SRD 5.1 page 95),
# "a hand free to grab it" (5.2, Unarmed Strike), and that hand holds the one creature. A shield (not one that hovers), one
# weapon (more may be Equipped than are in hand; a two-handed one lets a hand go), and held: the names of those held.
# In a beast's shape there's nothing in hand.
static func hands_full(ch: Dictionary, held := []) -> Array:
	if not load("res://core/play.gd").shape(ch).is_empty():
		return []
	var out := held.map(func(n): return str(n))
	var arms := []
	for it in U.ag(ch, "items"):
		if not (it is Dictionary) or not U.truthy(it.get("equipped")):
			continue
		if it.get("armor") is Dictionary and str(it.armor.get("type", "")) == "shield":
			if not load("res://core/item_play.gd").is_on(ch, str(it.get("id", ""))):
				out.append("your " + str(it.name))
		elif it.get("weapon") is Dictionary and not "Two-Handed" in U.ag(it.weapon, "properties"):
			arms.append("your " + str(it.name))
	out += arms.slice(0, 1)
	return out if out.size() >= 2 else []

# 2024: the target's save DC (and a grapple's escape DC).
static func dc(ch: Dictionary, computed: Dictionary) -> int:
	return 8 + strength(ch, computed) + int(computed.get("profBonus", 2))

# The ability a Grapple or Shove goes by: Strength, and for a 2024 monk Dexterity when it's better (SRD 5.2, Dexterous
# Attacks: "you can use your Dexterity modifier instead of your Strength modifier to determine the save DC"), while
# nothing they hold or wear turns Martial Arts off.
static func strength(ch: Dictionary, computed: Dictionary) -> int:
	var mod := func(ab: String) -> int: return int(U.dg(U.dg(computed, "abilities"), ab).get("mod", 0))
	var E = load("res://core/engine.gd")
	if Edition.is_2024(ch) and mod.call("dex") > mod.call("str") and E.martial_arts_die(ch) > 0 and E.arts_block(ch).is_empty():
		return mod.call("dex")
	return mod.call("str")

# 2014: the sheet's Athletics (its total, and "adv"/"dis"/"" from its own flags; both cancel).
static func athletics(computed: Dictionary) -> Dictionary:
	for sk in computed.get("skills", []):
		if sk is Dictionary and str(sk.get("id", "")) == "athletics":
			var a: bool = sk.get("advantage", false) == true and not sk.get("climb", false)
			var d: bool = sk.get("disadvantage", false) == true
			return {"total": int(sk.get("total", 0)), "mode": ("adv" if a else "dis") if a != d else "", "prof": U.num(sk.get("prof")) >= 1}
	return {"total": 0, "mode": "", "prof": false}

# The target's side, a monster's from its stat block (the user, 2026-12-11: "i can't roll an
# athletics, it isnt shown"): its better choice. 2014: Athletics or Acrobatics (the stat block's
# skill, else STR or DEX); 2024: a STR or DEX save. conds: its conditions in the fight (Duet's night list,
# 2026-12-24: they never counted). A save as any other (core/save_edge.gd): Paralyzed, Petrified, Stunned and
# Unconscious fail it, Restrained gives DEX disadvantage; it picks the better one. A check: Poisoned and
# Frightened give disadvantage. {ab, bonus, mode: 1, -1 or 0, adv, dis: [why…], sure: -1 it fails, why}
# staggered: whose Staggering Blow waits for its next save (core/fight.gd staggered); a check isn't one.
# baned: whose Bane is on it, 1d4 off the save; a check isn't one.
# withered: whose Staff of Withering is on it: disadvantage on STR checks and saves (so its DEX side may be the better).
static func monster_side(st: Dictionary, e: Dictionary, conds: Array = [], staggered: Array = [], withered: Array = [], baned: Array = []) -> Dictionary:
	if str(e.get("rules", "2014")) == "2024":
		var pick := {}
		for ab in ["str", "dex"]:
			var g := SaveEdge.of(st, conds, ab, {"year": "2024", "fight": true, "staggered": staggered, "withered": withered})
			var x := {"ab": ab.to_upper() + " save", "bonus": Monsters.save_bonus(st, ab), "mode": int(g.mode), "adv": g.adv, "dis": g.dis, "sure": mini(int(g.sure), 0), "why": str(g.why), "slow": int(g.get("slow", 0))}
			# (Advantage is worth about 5, as for a passive score.)
			if pick.is_empty() or int(x.bonus) + 5 * int(x.mode) + 99 * int(x.sure) > int(pick.bonus) + 5 * int(pick.mode) + 99 * int(pick.sure):
				pick = x
		pick["bane"] = baned.size() > 0
		pick["tired"] = SaveEdge.tired(conds)
		return pick
	var Checks = load("res://core/checks.gd")
	var bad: Array = Checks.monster_bad(conds)
	var a: int = Checks.monster_bonus(st, {"skill": "athletics", "ability": "str"})
	var c: int = Checks.monster_bonus(st, {"skill": "acrobatics", "ability": "dex"})
	var strong: bool = a - (5 if (withered.size() or Lasting.weak(conds) != "") and bad.is_empty() else 0) >= c
	bad = Checks.monster_bad(conds, "str" if strong else "dex")
	if strong and withered.size():
		bad = bad + ["%s's Staff of Withering" % str(withered[0])]
	return {"ab": "Athletics" if strong else "Acrobatics", "bonus": a if strong else c, "mode": -1 if bad.size() else 0, "adv": [], "dis": bad, "sure": 0, "why": "", "tired": SaveEdge.tired(conds)}

# Its roll with side (monster_side): d, and d2 when it has advantage or disadvantage. {ab, d, d2, b, tot, why, sure}
static func them(side: Dictionary, d: int, d2 := 0) -> Dictionary:
	var out := {"ab": str(side.ab), "d": SaveEdge.best(side, d, d2), "b": int(side.bonus), "tot": SaveEdge.best(side, d, d2) + int(side.bonus) - SaveEdge.less(side)}
	if SaveEdge.less(side) > 0:
		out["less"] = SaveEdge.less(side)
		out["tired"] = int(side.get("tired", 0))
		out["slow"] = int(side.get("slow", 0))
	if int(side.mode) != 0 and d2 > 0:
		out["d2"] = d2 if int(out.d) == d else d  # the one that doesn't count
		out["why"] = SaveEdge.said(side)
	if int(side.sure) < 0:
		out["sure"] = -1
		out["why"] = str(side.why)
	return out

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

# What a held character's check must reach to get free of this creature: its attack's escape DC, or 10 + its
# Athletics when that attack gives none (SRD 5.1 p. 259); 8 + STR + proficiency in 2024 (SRD 5.2 p. 190).
# 0: 2014's ordinary grapple, a contest with its Athletics.
static func escape_dc(st: Dictionary, year: String) -> int:
	var words := hold_words(st)
	var esc := RegEx.create_from_string("(?i)escape dc (\\d+)").search(words)
	if esc != null:
		return int(esc.get_string(1))
	if year == "2024":
		var ab: Array = st.get("abilities", [10])
		return 8 + floori((int(ab[0]) - 10) / 2.0) + int(st.get("prof", 2))
	return 10 + load("res://core/checks.gd").monster_bonus(st, {"skill": "athletics", "ability": "str"}) if words != "" else 0

# The words of its first attack (or a trait: 2014's mimic) that grapples, "" when none does.
static func hold_words(st: Dictionary) -> String:
	var all: Array = U.ag(st, "actions") + U.ag(st, "bonus") + U.ag(st, "traits")
	for has in ["escape dc", "is grappled", "grappled condition"]:
		for a in all:
			if a is Dictionary and str(a.get("desc", "")).to_lower().contains(has):
				return str(a.desc)
	return ""

# What gives a character advantage on the check to get free: 2024's Powerful Build ("Advantage on any ability
# check you make to end the Grappled condition"); 2014's has no such words.
static func escape_adv(ch: Dictionary) -> Array:
	return U.ag(ch, "features").filter(func(f): return f is Dictionary and ((str(f.get("name", "")) == "Powerful Build" and Edition.of(ch) == "2024") \
		or str(f.get("description", "")).contains("to end the Grappled condition"))).map(func(f): return str(f.name)).slice(0, 1)

# What a win puts on the target's token: Grappled, Prone, or "" (a push: the DM drags it 5 ft).
static func condition(e: Dictionary) -> String:
	if str(e.get("what", "")) == "Grapple":
		return "Grappled"
	return "Prone" if str(e.get("how", "")) == "prone" else ""

# The target's roll in words: "Athletics: d20 (9) + 2 = 11 vs Eri's 17", "DEX save: d20 (9) + 0 = 9 vs DC 13".
static func them_said(e: Dictionary) -> String:
	var th: Dictionary = e.get("them", {}) if e.get("them") is Dictionary else {}
	var b := int(th.get("b", 0))
	if int(th.get("sure", 0)) < 0:
		return "%s: it fails (%s)" % [str(th.get("ab", "")), str(th.get("why", ""))]
	var vs := ("DC %d" % int(e.get("dc", 0))) if str(e.get("rules", "2014")) == "2024" else "%s's %d" % [str(e.get("who", "?")), int(e.get("roll", 0))]
	return "%s: d20 (%d%s) %s%s = %d vs %s" % [str(th.get("ab", "")), int(th.get("d", 0)), (", not %d: %s" % [int(th.d2), str(th.get("why", ""))]) if int(th.get("d2", 0)) > 0 else "", ("+ %d" % b) if b >= 0 else ("− %d" % -b), SaveEdge.less_said(int(th.get("less", 0)), int(th.get("tired", 0)), int(th.get("slow", 0))), int(th.get("tot", 0)), vs]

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
