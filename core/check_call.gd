# The DM asks players for an ability check (the user's pick, 2026-12-25: A in
# mockups/shots/app/srd-batch2-options-check.jpg): "Sneak past the guards", Dexterity (Stealth), DC 13, each for
# themselves or together. Together is the SRD's group check (5.1 page 79): "If at least half the group succeeds,
# the whole group succeeds. Otherwise, the group fails."
# The call is in the history and nowhere else, one line for each player asked (core/table_net.gd call_check):
#   {k "check", ask, group: the call's id, to_dev, who, what: "Stealth", ab, skill, tool ("Thieves' Tools", or not there), why: "Sneak past the guards", dc,
#    hide_dc, together, edge: "adv" or "dis" with 2024's Influence}, and once it's rolled {total, d, sum: "12 + 5", made, typed: the DM typed the number}
# made isn't "ok" (the door's word), so that an older app doesn't colour it by a DC the DM keeps hidden.
# A group's end is a line of its own, whose id is the call's: {k "check", group_end, said: "2 of 3 made it: …"}.
# The player's card: ui/check_ask.gd. The DM's: ui/check_card.gd.
extends RefCounted

const Rules := preload("res://core/engine.gd")
const Play := preload("res://core/play.gd")
const Checks := preload("res://core/checks.gd")
const ItemPlay := preload("res://core/item_play.gd")

# An ability's skills, [[id, name]…]: none for Constitution.
static func skills(ab: String) -> Array:
	return Rules.SKILLS.filter(func(s): return s[1] == ab).map(func(s): return [s[0], s[2]])

# "Stealth", "Thieves' Tools", "Sleight of Hand with Thieves' Tools", or "Dexterity" for the ability alone.
static func title(q: Dictionary) -> String:
	var sk := Checks.skill_name(str(q.get("skill", "")))
	var tool := str(q.get("tool", ""))
	if tool != "":
		return sk + " with " + tool if sk != "" else tool
	return sk if sk != "" else str(Checks.NAMES.get(str(q.get("ab", "")), str(q.get("ab", "")).to_upper()))

# "Stealth (DEX)", "DEX check".
static func said(q: Dictionary) -> String:
	var ab := str(q.get("ab", "")).to_upper()
	return "%s (%s)" % [title(q), ab] if Checks.skill_name(str(q.get("skill", ""))) != "" or str(q.get("tool", "")) != "" else ab + " check"

# What this character rolls it with: {bonus, minus and minus_why (exhaustion, back from the dead), mode "adv", "dis"
# or "" and why, ab (Strength for 2024's Primal Knowledge), prof: their proficiency is in it, might}.
# help: whose Help gives it advantage ("Holt's Help": core/help_out.gd). worse: what more gives it disadvantage
# ("dim light").
static func rolls_with(ch: Dictionary, q: Dictionary, help := "", worse := "") -> Dictionary:
	var pb := Checks.player_bonus(ch, {"ability": str(q.get("ab", "")), "skill": str(q.get("skill", "")), "tool": str(q.get("tool", ""))})
	if worse != "":
		pb.more.dis = (pb.more.dis as Array) + [worse]
	if str(q.get("edge", "")) in ["adv", "dis"]:  # 2024's Influence: Friendly or Hostile, the DM's pick (influence_call)
		pb.more[q.edge] = (pb.more[q.edge] as Array) + ["how it feels about you"]
	var how := Checks.player_mode(ch, pb, help)
	return {"bonus": int(pb.bonus), "minus": int(how.minus), "minus_why": str(Play.d20_effects(ch, "check", str(pb.ab)).minus_why),
		"mode": str(how.mode), "why": str(how.why), "ab": str(pb.ab), "prof": pb.more.prof == true,
		"might": load("res://core/class_play.gd").might(ch, "check", str(pb.ab))}

# The d20 as it counts: Reliable Talent's 10, Glibness's 15. {d, line: why, "" when it counts as it fell}.
static func counts(ch: Dictionary, w: Dictionary, d: int) -> Dictionary:
	var r := {"d": d, "line": ""}
	if w.prof:
		Play.reliable(ch, r)
	Play.least(ch, str(w.ab), r)
	return r

# 2024's Guidance on this very skill: its d4 goes on by itself.
static func guided(ch: Dictionary, q: Dictionary) -> bool:
	return str(q.get("skill", "")) != "" and not ItemPlay.chosen(ch, "Guidance", Checks.skill_name(str(q.skill))).is_empty()

# The app rolls it all, asking nobody (a test player's: core/play_test.gd).
static func app_roll(ch: Dictionary, w: Dictionary) -> Dictionary:
	var a := randi_range(1, 20)
	var b := randi_range(1, 20)
	var dice := [a] if w.mode == "" else [a, b]
	var lk := Play.luck_dice(ch, "check", dice, str(w.mode))
	if not lk.is_empty():
		dice = lk.dice
	return {"n": int(dice[0]) if dice.size() < 2 else (maxi(int(dice[0]), int(dice[1])) if w.mode == "adv" else mini(int(dice[0]), int(dice[1])))}

# What a roll came to, for its line in the history. r: the player's card's answer ({n the d20, b4 Guidance's d4,
# insp a bard's die, plus [[n, name]…], how}), or {n} when the DM typed the number they said.
static func result(ch: Dictionary, q: Dictionary, w: Dictionary, r: Dictionary) -> Dictionary:
	var c := counts(ch, w, int(r.n))
	var plus: Array = (r.get("plus", []) as Array).duplicate() if r.get("plus") is Array else []
	if r.has("b4") or guided(ch, q):
		plus.push_front([int(r.get("b4", randi_range(1, 4))), "Guidance"])
	if int(r.get("insp", 0)) > 0:
		plus.append([int(r.insp), "Bardic Inspiration"])
	var total: int = int(c.d) + int(w.bonus) - int(w.minus)
	for p in plus:
		total += int(p[0])
	var notes := [str(r.get("how", "")), str(c.line)]
	if total < int(w.might):
		total = int(w.might)
		notes.append("Indomitable Might: the Strength score, %d" % total)
	var b: int = int(w.bonus) - int(w.minus)
	var sum := "%d %s %d" % [int(c.d), "+" if b >= 0 else "−", absi(b)] + "".join(plus.map(func(p): return " + %d %s" % [int(p[0]), str(p[1])]))
	return {"total": total, "d": int(c.d), "sum": sum, "made": total >= int(q.get("dc", 0)),
		"note": "; ".join(notes.filter(func(x): return x != ""))}

# ---------- the whole call ----------

# The call's lines in the history, in the order they were asked.
static func lines(log: Array, group: String) -> Array:
	return log.filter(func(e): return e is Dictionary and group != "" and str(e.get("group", "")) == group and e.get("ask", false) == true)

static func rolled(e: Dictionary) -> bool:
	return e.has("total")

# Asked and not rolled yet.
static func waits(e: Dictionary) -> bool:
	return not e.has("total") and e.get("undone", false) != true

# e: a player's own roll that comes after the DM typed a number for the same check (the two crossed on the way). The
# DM's counts, whichever came first, so that every device ends up with the same total.
static func late(have: Dictionary, e: Dictionary) -> bool:
	return str(have.get("k", "")) == "check" and have.get("typed", false) == true and e.has("total") and e.get("typed", false) != true

# How it stands: {of: how many roll it, made, wait: how many still have to, need: how many must make it (half, rounded
# up), over: no one is waited for, ok: the group does it}. One left out (undone) isn't counted.
static func tally(list: Array) -> Dictionary:
	var inn := list.filter(func(e): return e.get("undone", false) != true)
	var made := inn.filter(func(e): return e.get("made", false) == true).size()
	var wait := inn.filter(waits).size()
	var need := ceili(inn.size() / 2.0)
	return {"of": inn.size(), "made": made, "wait": wait, "need": need, "over": wait == 0, "ok": inn.size() > 0 and made >= need}

# "2 of 3 made it: the group does it"; while some still roll, "1 made it so far, 2 needed".
static func group_said(y: Dictionary) -> String:
	if int(y.of) == 0:
		return "Nobody rolled"
	if not y.over:
		return "%d made it so far, %d needed" % [int(y.made), int(y.need)]
	return "%d of %d made it: the group %s" % [int(y.made), int(y.of), "does it" if y.ok else "fails"]
