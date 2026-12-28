# Skill checks (the user, 2026-12-10: "this is actually the first of the skill checks system, kind
# of, so we will need a skill system file that's referanced, for maintaining ease"): data/checks.json
# says what each one is (its ability, skill, tool, DC, what it costs in a fight, what it does), and
# this rolls it, for a player from their sheet and for a monster from its stat block, and does what
# it does to a door. The door's card (ui/door_card.gd) and a monster's walk (ui/map_view.gd
# walk_into_reach) use it.
extends RefCounted

const Rules := preload("res://core/engine.gd")
const Play := preload("res://core/play.gd")
const Monsters := preload("res://core/monsters.gd")
const Walls := preload("res://core/walls.gd")
const U := preload("res://core/util.gd")
const Edition := preload("res://core/edition.gd")

const FILE := "res://data/checks.json"
const NAMES := {"str": "Strength", "dex": "Dexterity", "con": "Constitution", "int": "Intelligence", "wis": "Wisdom", "cha": "Charisma"}
static var _all := {}

static func all() -> Dictionary:
	if _all.is_empty():
		var d = JSON.parse_string(FileAccess.get_file_as_string(FILE))
		_all = d if d is Dictionary else {"checks": {}}
	return _all

# A check by its id ("pick_lock"), with its id in it; {} when there's none.
static func of(id: String) -> Dictionary:
	var c = (all().get("checks", {}) as Dictionary).get(id)
	if not (c is Dictionary):
		return {}
	var out: Dictionary = c.duplicate()
	out["id"] = id
	return out

# "Dexterity (Sleight of Hand)", as the rules write it; "" for an act with no roll.
static func said(c: Dictionary) -> String:
	if c.get("roll", false) != true:
		return ""
	var ab := str(NAMES.get(str(c.get("ability", "")), str(c.get("ability", "")).capitalize()))
	var sk := skill_name(str(c.get("skill", "")))
	return ab + (" (%s)" % sk if sk != "" else "")

static func skill_name(id: String) -> String:
	for s in Rules.SKILLS:
		if s[0] == id:
			return str(s[2])
	return ""

# What it costs in a fight, in words: "action", "bonus action", "" (free).
static func cost_said(c: Dictionary) -> String:
	match str(c.get("cost", "free")):
		"action":
			return "action"
		"bonus":
			return "bonus action"
	return ""

# ---------- Doors ----------

# A door's DC for a check: the door's own (the DM's, on its knob), else the check's, else 15.
static func dc(w: Dictionary, c: Dictionary) -> int:
	if w.get("dc") is int or w.get("dc") is float:
		return int(w.dc)
	return int(c.get("dc", 15))

# A door as a player at point p (squares) finds it: "open", "shut", "mine" (locked from their own
# side: a bolt they slide back) or "locked".
static func door_state(w: Dictionary, p := Vector2(-1e6, -1e6)) -> String:
	if w.get("open", false) == true:
		return "open"
	if not Walls.locked(w):
		return "shut"
	var side := int(w.get("lock_side", 0))
	return "mine" if side != 0 and Walls.side_of(w, p) == side else "locked"

# The checks and acts a player has at a door, in the file's order: [check…]. st: the door as the
# player takes it to be (a lock they haven't tried yet looks shut: ui/door_card.gd), else as it is.
static func door_acts(w: Dictionary, p: Vector2, st := "") -> Array:
	if st == "":
		st = door_state(w, p)
	var out := []
	var list: Dictionary = all().get("checks", {})
	for id in list:
		var c = list[id]
		if c is Dictionary and str(c.get("on", "")) == "door" and str(c.get("who", "player")) == "player" and st in (c.get("when", []) as Array):
			out.append(of(str(id)))
	return out

# What a check or act does to a door (in place). side: the side it was done from (a lock's). by_player: one who shuts a
# secret door knows where it is, so it isn't wall to them again (core/walls.gd secret_shut) till the DM picks its look anew.
static func apply(w: Dictionary, does: String, side := 0, by_player := false) -> void:
	if by_player and does in ["shut", "lock"]:
		w["found"] = true
	match does:
		"open":
			w["open"] = true
		"shut":
			w["open"] = false
		"lock":
			w["open"] = false
			w["locked"] = true
			if side in [-1, 1]:
				w["lock_side"] = side
			else:
				w.erase("lock_side")
		"unlock":
			w.erase("locked")
			w.erase("lock_side")
		"burst":
			w["open"] = true
			w.erase("locked")
			w.erase("lock_side")

# How the door was, to put it back (the DM's Undo in the history).
static func door_was(w: Dictionary) -> Dictionary:
	var out := {"open": w.get("open", false) == true, "locked": Walls.locked(w)}
	if int(w.get("lock_side", 0)) != 0:
		out["lock_side"] = int(w.lock_side)
	return out

static func door_back(w: Dictionary, was: Dictionary) -> void:
	w["open"] = was.get("open", false) == true
	w.erase("locked")
	w.erase("lock_side")
	if was.get("locked", false) == true:
		w["locked"] = true
		if int(was.get("lock_side", 0)) in [-1, 1]:
			w["lock_side"] = int(was.lock_side)

# The door with these ends (a door is found by where it is, not by its place in the list, which
# the DM's drawing changes); -1 when it's gone.
static func find_door(walls: Array, a, b) -> int:
	if not (a is Array and b is Array and a.size() == 2 and b.size() == 2):
		return -1
	var pa := Vector2(float(a[0]), float(a[1]))
	var pb := Vector2(float(b[0]), float(b[1]))
	for k in walls.size():
		var w = walls[k]
		if w is Dictionary and str(w.get("k", "")) == "door":
			var wa := Walls.a_of(w)
			var wb := Walls.b_of(w)
			if (wa.distance_to(pa) < 0.02 and wb.distance_to(pb) < 0.02) or (wa.distance_to(pb) < 0.02 and wb.distance_to(pa) < 0.02):
				return k
	return -1

# ---------- Players ----------

# A character's bonus for a check, from their sheet (core/engine.gd): the skill's total; with the
# tool's proficiency and not the skill's, the ability's modifier, the proficiency bonus and what adds to
# every check; with both, advantage too (2024). With no skill, the sheet's own ability check.
# {bonus, adv: why ("" none), how: "Sleight of Hand +5", more: {adv, dis} the skill's (an item's, 2024's
# Remarkable Athlete on Athletics), for Play.roll_d20}.
static func player_bonus(ch: Dictionary, c: Dictionary) -> Dictionary:
	var d := Rules.compute(ch)
	var ab := str(c.get("ability", ""))
	var ab_mod := 0
	if d.get("abilities", {}).get(ab) is Dictionary:
		ab_mod = int(d.abilities[ab].get("mod", 0))
	var sk_id := str(c.get("skill", ""))
	var sk := {}
	for s in d.get("skills", []):
		if str(s.get("id", "")) == sk_id:
			sk = s
	var skilled: bool = not sk.is_empty() and U.num(sk.get("prof", 0)) >= 1
	var tool := str(c.get("tool", ""))
	var tooled := tool != "" and has_tool(d, tool)
	# The ability's own check (core/engine.gd _ability_check): 2014's Jack of All Trades and Remarkable
	# Athlete on a check without proficiency, a Stone of Good Luck's +1 on every one (SRD 5.1 and 5.2).
	var plain: Dictionary = d.get("checks", {}).get(ab, {}) if d.get("checks", {}).get(ab) is Dictionary else {}
	var bonus: int = int(sk.get("total", ab_mod)) if not sk.is_empty() else int(plain.get("total", ab_mod))
	var label := skill_name(sk_id) if sk_id != "" else str(NAMES.get(ab, ab))
	var other: bool = not sk.is_empty() and ab != "" and ab != str(sk.get("ability", ab)) and (c.get("other", false) or not Rules.SKILLS.any(func(s): return s[0] == sk_id and s[1] == ab))
	if other:
		bonus = _other_ability(d, sk, ab, ab_mod, plain, Edition.is_2024(ch))
	var twice := tooled and U.ag(d, "toolExpertise").any(func(x): return _letters(str(x)) == _letters(tool))
	if twice:  # 2014's rogue, with thieves' tools: "Your proficiency bonus is doubled for any ability check"
		var n: int = ab_mod + 2 * int(d.get("profBonus", 2)) + check_extra(plain)
		if not skilled or n > bonus:
			bonus = n
			label = tool
	elif tooled and not skilled:
		# The tool's proficiency, so no half of it (Jack of All Trades: "that doesn't already include your
		# proficiency bonus"), but the rest of what adds to the ability's checks. The audit, 2026-12-22: a
		# Stone of Good Luck's +1 was left off a lock picked with thieves' tools.
		bonus = ab_mod + int(d.get("profBonus", 2)) + check_extra(plain)
		label = tool
	return {"bonus": bonus, "adv": ("%s and %s" % [skill_name(sk_id), tool]) if tooled and skilled and Edition.is_2024(ch) else "",  # (2024's rule only, page 9)
		 "label": label, "how": "%s %s" % [label, U.signed(bonus)],
		"ab": ab if other else str(sk.get("ability", ab)),  # (Strength for 2024's Primal Knowledge while raging)
		"more": {"adv": sk.get("advFrom", []), "dis": sk.get("disFrom", []), "prof": skilled or tooled}}

# A skill with another ability than its own ("Strength (Intimidation)", SRD 5.1 page 78): that ability's modifier and
# what adds to its checks, with the skill's proficiency and what adds to the skill alone. Not proficient: half of it as
# for the ability's own check (2014's Jack of All Trades, Remarkable Athlete), in 2024 as the skill has it (Jack of All
# Trades is for a skill you lack). c.other: said to be another one, though it's the skill's own (Primal Knowledge has Strength).
static func _other_ability(d: Dictionary, sk: Dictionary, ab: String, ab_mod: int, plain: Dictionary, y24: bool) -> int:
	var n := ab_mod + check_extra(plain)
	var own: Array = sk.get("parts", []) if sk.get("parts") is Array else []
	var rest := own.filter(func(p): return p is Dictionary and not str(p.get("label", "")) in ["Proficiency", "Expertise"])
	n += check_extra({"parts": rest}) - check_extra(U.dg(d.get("checks", {}), str(sk.get("ability", ""))))
	if U.num(sk.get("prof", 0)) >= 1:
		return n + int(d.get("profBonus", 2)) * int(U.num(sk.prof))
	for p in own if y24 else U.ag(plain, "parts"):
		if p is Dictionary and str(p.get("label", "")).begins_with("Half proficiency"):
			n += int(U.num(p.get("value")))
	return n

# What adds to an ability's checks on the sheet besides its modifier and a half proficiency (a Stone of
# Good Luck's +1, a bonus to Dexterity checks): plain is core/engine.gd's checks[ab].
static func check_extra(plain: Dictionary) -> int:
	var n := 0
	var parts: Array = plain.get("parts", []) if plain.get("parts") is Array else []
	for i in parts.size():
		var p = parts[i]
		if i == 0 or not (p is Dictionary) or str(p.get("label", "")).begins_with("Half proficiency"):
			continue  # the modifier, Jack of All Trades, Remarkable Athlete
		if p.get("value") is int or p.get("value") is float:
			n += int(p.value)
	return n

# Whether the sheet lists a tool's proficiency ("Thieves' Tools", "Thieves Tools").
static func has_tool(d: Dictionary, tool: String) -> bool:
	var key := _letters(tool)
	for x in (d.get("proficiencies", {}) as Dictionary).get("tools", []):
		if _letters(str(x)) == key:
			return true
	return false

# What a check can't be done without (data/checks.json "needs": Thieves' Tools to pick a lock) that
# isn't in the character's gear; "" when nothing's missing.
static func missing(ch: Dictionary, c: Dictionary) -> String:
	var need := str(c.get("needs", ""))
	return "" if need == "" or has_item(ch, need) else need

# Whether the character's gear holds an item ("Thieves' Tools", "Thieves Tools"; at least one).
static func has_item(ch: Dictionary, item: String) -> bool:
	var key := _letters(item)
	for it in ch.get("items", []) if ch.get("items") is Array else []:
		if it is Dictionary and _letters(str(it.get("name", ""))) == key:
			var q = it.get("quantity", 1)
			if not (q is int or q is float) or int(q) > 0:
				return true
	return false

static func _letters(s: String) -> String:
	return RegEx.create_from_string("[^a-z]").sub(s.to_lower(), "", true)

# How a player's roll for a check goes, for real dice (ui/door_card.gd): {mode "adv", "dis" or "", why, minus}, all that
# roll_player counts: their conditions, exhaustion, the skill's own, a Help. Both cancel, whatever their number. The SRD
# read, 2026-12-25: the pad told a Poisoned player nothing, and with both "keep the higher".
static func player_mode(ch: Dictionary, pb: Dictionary, help := "") -> Dictionary:
	var fx := Play.d20_effects(ch, "check", str(pb.ab), "", {"adv": ([str(pb.adv)] if str(pb.adv) != "" else []) + (pb.more.adv as Array) + ([help] if help != "" else []), "dis": pb.more.dis})
	var a: bool = fx.adv.size() > 0
	var b: bool = fx.dis.size() > 0
	if a and b:
		return {"mode": "", "why": "Advantage and disadvantage cancel out: one d20. (%s)" % ", ".join((fx.adv + fx.dis).map(func(w): return str(w))), "minus": int(fx.minus)}
	return {"mode": "adv" if a else ("dis" if b else ""), "why": ", ".join((fx.adv + fx.dis).map(func(w): return str(w))), "minus": int(fx.minus)}

# A player's roll (Play.roll_d20: their conditions, exhaustion, a one-roll advantage), against dc.
# d20: the player's own die (real dice), else the app rolls. {d, dice, bonus, total, dc, ok, line,
# how}.
# help: whose Help gives this check advantage ("Holt's Help": ui/door_card.gd, core/fight.gd).
static func roll_player(ch: Dictionary, c: Dictionary, dc_n: int, d20 := -1, help := "") -> Dictionary:
	var pb := player_bonus(ch, c)
	# The skill's own advantage and disadvantage reach the roll (an item, loud armour, 2024's Remarkable
	# Athlete on Athletics: forcing a door), as the sheet's skill buttons do.
	var more := {"adv": (pb.more.adv as Array) + ([help] if help != "" else []), "dis": (pb.more.dis as Array).duplicate(), "prof": pb.more.prof}
	var r := Play.roll_d20(ch, "check", str(pb.ab), "adv" if str(pb.adv) != "" else "", more)
	if str(pb.adv) != "":
		r.line = str(r.line).replace("this roll's own", str(pb.adv))
	if d20 >= 1:
		r.d = d20
		r.dice = [d20]
		r.line = ""
		if pb.more.prof:
			Play.reliable(ch, r)
		Play.least(ch, str(pb.ab), r)
	var total: int = int(r.d) + int(pb.bonus) - int(r.minus)
	var might: int = load("res://core/class_play.gd").might(ch, "check", str(pb.ab))  # a barbarian 18's, on a door too
	if total < might:
		total = might
		r.line = (str(r.line) + "; " if str(r.line) != "" else "") + "Indomitable Might: your Strength score, %d" % might
	return {"d": int(r.d), "dice": r.dice, "bonus": int(pb.bonus), "minus": int(r.minus), "total": total, "dc": dc_n, "ok": total >= dc_n,
		"line": str(r.line), "how": str(pb.how), "label": str(pb.label), "adv": str(pb.adv), "mode": str(r.mode)}

# ---------- Monsters ----------

# A monster's bonus for a check: its stat block's skill ("Athletics +5"), else the ability's modifier.
static func monster_bonus(st: Dictionary, c: Dictionary) -> int:
	var sk := skill_name(str(c.get("skill", "")))
	if sk != "":
		var m := RegEx.create_from_string("(?i)\\b%s\\s*([-+−]\\s*\\d+)" % sk).search(str(st.get("skills", "")))
		if m != null:
			return m.get_string(1).replace("−", "-").replace(" ", "").to_int()
	var k := ["str", "dex", "con", "int", "wis", "cha"].find(str(c.get("ability", "")))
	var a = st.get("abilities")
	return floori((int(a[k]) - 10) / 2.0) if k >= 0 and a is Array and a.size() > k else 0

# Whether a monster bashes a locked door on its walk (data/checks.json "bash"): any but an ooze; a
# beast only Large or bigger (a bear, not a wolf).
static func can_bash(tk: Dictionary) -> bool:
	var st := Monsters.of(tk)
	var ty := str(st.get("type", "")).to_lower()
	var rule: Dictionary = all().get("bash", {})
	for never in rule.get("never", ["ooze"]):
		if ty.begins_with(str(never)):
			return false
	if ty.begins_with("beast"):
		return Monsters.squares(Monsters.token_size(tk)) >= Monsters.squares(str(rule.get("beasts_from", "Large")))
	return true

# A monster's roll for a check against dc, with its conditions in the fight (monster_bad) and its keen senses. {d, dice, bonus, total, dc, ok, why}.
static func roll_monster(tk: Dictionary, c: Dictionary, dc_n: int, d20 := -1, conds: Array = []) -> Dictionary:
	var b := monster_bonus(Monsters.of(tk), c)
	var d := d20 if d20 >= 1 else randi_range(1, 20)
	var dice := [d]
	var bad := monster_bad(conds, str(c.get("ability", "")))
	var good := keen(Monsters.of(tk), conds) if str(c.get("skill", "")) == "perception" else []
	if bad.is_empty() != good.is_empty() and d20 < 1:
		dice.append(randi_range(1, 20))
		d = dice.max() if good.size() else dice.min()
	var off: int = load("res://core/save_edge.gd").tired(conds)  # 2024's Exhaustion
	return {"d": d, "dice": dice, "bonus": b, "minus": off, "total": d + b - off, "dc": dc_n, "ok": d + b - off >= dc_n,
		"why": load("res://core/save_edge.gd").said({"mode": signi(good.size()) - signi(bad.size()), "adv": good, "dis": bad})}

# What gives a creature advantage on Perception checks: Keen Smell and its kin ("Wisdom (Perception) checks that rely on
# smell"; an ettin's Two Heads on all of them). Which sense a check goes by is the DM's to say, so it counts, with its name;
# not sight alone while it's Blinded.
static func keen(st: Dictionary, conds: Array = []) -> Array:
	var blind: bool = "Blinded" in load("res://core/attack_mode.gd").names(conds)
	return (st.get("traits", []) as Array).filter(func(x): return x is Dictionary and str(x.get("desc", "")).contains("has advantage on Wisdom (Perception) checks") \
		and not (blind and str(x.get("name", "")) == "Keen Sight")).map(func(x): return str(x.name)) if st.get("traits") is Array else []

# What gives a creature disadvantage on ability checks: Poisoned, and Frightened (while it can see what scares it);
# a flesh golem that took fire damage. Both years. 2014's Exhaustion, from its first level.
# ab: the check's ability (core/lasting.gd: a gold dragon's Weakening Breath, 2014's Contagion).
static func monster_bad(conds: Array, ab := "") -> Array:
	var bad: String = load("res://core/lasting.gd").bad(conds, ab, true)
	return ([bad] if bad != "" else []) + load("res://core/attack_mode.gd").names(conds).filter(func(n): return n in ["Poisoned", "Frightened", "Aversion To Fire"] or (str(n).begins_with("Exhaustion ") and Monsters.table_year() != "2024")).map(func(n): return str(n).to_lower())

# What the Search and Influence actions are rolled with, by year: 2014's Search "a Wisdom (Perception) check or an
# Intelligence (Investigation) check"; 2024's own tables. Influence is 2024's.
const ACTION_SKILLS := {"2014": {"Search": ["perception", "investigation"]},
	"2024": {"Search": ["perception", "insight", "medicine", "survival"], "Influence": ["persuasion", "deception", "intimidation", "performance", "animal-handling"]}}

# "It finds Eri" from "It finds them." (a check on a player, by name).
static func on_name(words: String, who: String) -> String:
	return words.trim_suffix(".").replace("them", who)

# "12 + 4 = 16", the roll in words ("12 + 4 + 6 Tactical Mind = 22": ui/door_card.gd _again).
static func sum_said(r: Dictionary) -> String:
	var b := int(r.get("bonus", 0)) - int(r.get("minus", 0))
	var more := "".join((r.get("plus", []) as Array).map(func(p): return " + %d %s" % [int(p[0]), str(p[1])]))
	return "%d %s %d%s = %d" % [int(r.d), "+" if b >= 0 else "−", absi(b), more, int(r.total)]
