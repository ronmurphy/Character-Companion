# Who a heal can go to, and sending it there (the user, 2026-12-08: "healing spells needs a player
# or npc selector (or a famaliar, etc)"): you, the other players at the table (their own device
# heals them; one who's away is told out loud, and the history keeps it), and the creatures on the
# table's map, an NPC, a familiar or a monster (the DM's device keeps their hit points). Used by
# the Bonus action list (ui/turn_ui.gd) and healing spells cast from the sheet (ui/heal_pick.gd).
extends RefCounted

const Play := preload("res://core/play.gd")
const Rules := preload("res://core/engine.gd")
const TargetPick := preload("res://ui/target_pick.gd")
const U := preload("res://core/util.gd")
const Bodies := preload("res://core/bodies.gd")

# A healing spell's roll cast with a slot of slot_lv: its dice (D&D Beyond's, else its words:
# "regains … hit points equal to 1d8"; the PDF import has no dice), more dice from a higher slot
# ("the healing increases by 1d8 for each slot level above 1st"), and the spellcasting modifier
# when its words add it (the review, 2026-12-08: Cure Wounds rolled 1d8 alone). "" when it doesn't
# heal. abilities: the computed sheet's (else worked out here).
static func spell_expr(ch: Dictionary, sp: Dictionary, slot_lv := -1, abilities := {}) -> String:
	var txt := _plain(sp.get("description", ""))
	var dice := str(sp.healing) if sp.get("healing") != null else ""
	if dice == "":
		var m := RegEx.create_from_string("(?i)regains?\\s+(?:a number of\\s+)?hit points equal to (\\d+d\\d+)").search(txt)
		if m == null:
			m = RegEx.create_from_string("(?i)(?:regains?|restoring)\\s+(\\d+) hit points").search(txt)
		if m != null:
			dice = m.get_string(1)
		elif pool_of(sp) > 0:
			dice = str(pool_of(sp))
		else:
			return ""
	var lv := int(U.num(sp.get("level")))
	var b := RegEx.create_from_string("^(\\d+)d(\\d+)").search(dice)
	var own := RegEx.create_from_string("^(\\d+)d(\\d+)$").search(str(sp.get("healUp", "")))
	if slot_lv > lv and lv > 0 and b != null and own != null:  # the wizard's (core/fill_in.gd)
		if own.get_string(2) == b.get_string(2):
			dice = "%dd%s" % [int(b.get_string(1)) + (slot_lv - lv) * int(own.get_string(1)), b.get_string(2)] + dice.substr(b.get_end())
	elif slot_lv > lv and lv > 0 and b != null:
		var up := RegEx.create_from_string("(?i)increases? by (\\d+)d(\\d+) for each (?:spell )?(?:slot )?level above").search(txt)
		if up != null and up.get_string(2) == b.get_string(2):
			dice = "%dd%s" % [int(b.get_string(1)) + (slot_lv - lv) * int(up.get_string(1)), b.get_string(2)] + dice.substr(b.get_end())
	elif slot_lv > lv and lv > 0 and dice.is_valid_int():
		# A plain number: Heal's 70, "increases by 10 for each slot level above 6th" (Duet, 2026-12-23).
		var more := RegEx.create_from_string("(?i)healing increases by (\\d+) for each (?:spell )?(?:slot )?level above").search(txt)
		if more != null:
			dice = str(int(dice) + (slot_lv - lv) * int(more.get_string(1)))
	# (The wizard's add_modifier goes on top of a number the dice have; a sheet's own dice may have it counted already.)
	if sp.get("addMod", false) == true or (RegEx.create_from_string("(?i)(?:\\+|plus) your spellcasting ability modifier").search(txt) != null and not dice.contains("+") and not dice.contains("-")):
		var c: Dictionary = sp.get("computed", {}) if sp.get("computed") is Dictionary else {}
		var ab := str(c.get("ability", sp.get("ability", ""))) if c.get("ability", sp.get("ability")) != null else ""
		var abl: Dictionary = abilities if not abilities.is_empty() else Rules.compute(ch).get("abilities", {})
		if abl.get(ab) is Dictionary and int(abl[ab].get("mod", 0)) != 0:
			dice = load("res://core/srd_spells.gd").with_plus(dice, int(abl[ab].mod))
	return dice

# What the Life domain adds to a healing spell cast at level lv (0: a cantrip, none of it); by_slot: a slot
# was spent. {add: Disciple of Life, for each one healed; back: Blessed Healer, for the cleric when somebody
# else was healed; most: Supreme Healing, no dice}. SRD 5.1 page 17: "a spell of 1st level or higher", 2 + the
# spell's level; SRD 5.2 page 40: "a spell you cast with a spell slot", 2 + the slot's level. (SRD section 3,
# 2026-12-24: all three were only words on the sheet.)
static func life(ch: Dictionary, lv: int, by_slot := true) -> Dictionary:
	var Fx = load("res://core/effects.gd")
	var out := {"add": 0, "back": 0, "most": Fx.has_feature(ch, "Supreme Healing")}
	if lv < 1 or (not by_slot and load("res://core/edition.gd").is_2024(ch)):
		return out
	if Fx.has_feature(ch, "Disciple of Life"):
		out.add = 2 + lv
	if Fx.has_feature(ch, "Blessed Healer"):
		out.back = 2 + lv
	return out

# A roll without rolling, every die its highest (Supreme Healing): ["2d8 (8, 8) + 3 = 19", 19].
static func highest(expr: String) -> Array:
	var m := RegEx.create_from_string("(\\d+)d(\\d+)\\s*([+-]\\s*\\d+)?").search(expr)
	if m == null:
		return [expr, expr.to_int()]
	var plus := int(m.get_string(3).replace(" ", "")) if m.get_string(3) != "" else 0
	var faces := []
	for i in int(m.get_string(1)):
		faces.append(m.get_string(2))
	var n := int(m.get_string(1)) * int(m.get_string(2)) + plus
	return ["%sd%s (%s)%s = %d" % [m.get_string(1), m.get_string(2), ", ".join(faces), (" %s %d" % ["+" if plus > 0 else "−", absi(plus)]) if plus != 0 else "", n], n]

# A heal's roll [words, total] with Disciple of Life's points in it: "1d8 (5) + 3 + 3 (Disciple of Life) = 11".
static func with_life(r: Array, add: int) -> Array:
	if add <= 0:
		return r
	var n := int(r[1]) + add
	return ["%s + %d (Disciple of Life) = %d" % [str(r[0]).trim_suffix(" = %d" % int(r[1])), add, n], n]

# Hit points the caster divides among those healed (Mass Heal, both years: "up to 700 hit points, divided
# as you choose among any number of creatures"); 0: each gets the whole roll.
static func pool_of(sp: Dictionary) -> int:
	var m := RegEx.create_from_string("(?i)restore up to (\\d+) hit points, divided").search(_plain(sp.get("description", "")))
	return int(m.get_string(1)) if m != null else 0

# A pool divided: what each of n gets, `own` (index: points) set by the player, the rest shared evenly.
static func shares(pool: int, n: int, own := {}) -> Array:
	var left := pool
	for k in own:
		left -= int(own[k])
	var free := range(n).filter(func(i): return not own.has(i))
	var out := []
	for i in n:
		out.append(int(own[i]) if own.has(i) else maxi(0, left) / maxi(1, free.size()))
	return out

static func _plain(html) -> String:
	var t := str(html if html != null else "")
	t = RegEx.create_from_string("<[^>]+>").sub(t, " ", true)
	return RegEx.create_from_string("\\s+").sub(t.replace("&nbsp;", " "), " ", true)

# [{kind: "me" | "player" | "token" | "other", id (a device or a token; "" for you), name, ft (feet
# away on the table's map; -1: not both on it), away, hp and hp_max (yours only: a creature's are
# the DM's), tk (its token, for its face), walled (a wall or a shut door between: no clear path)}]. You first, then the players nearest first, then the
# creatures within reach (all of them when your token isn't on the map), nearest first.
# players_only: Bardic Inspiration (another player, not you, not a creature).
static func targets(net, ch: Dictionary, reach := 9999, players_only := false) -> Array:
	var out := []
	var toks: Array = net.table_tokens() if net != null and str(net.role) != "" else []
	var feet := 5
	if net != null and str(net.role) != "" and net.host_rec().get("grid") is Dictionary:
		feet = maxi(1, int(net.host_rec().grid.get("feet", 5)))
	var mine := {}
	for tk in toks:
		if tk is Dictionary and (tk.get("me", false) or (str(tk.get("owner", "")) != "" and str(tk.owner) == net.my_id())):
			mine = tk
	if not players_only:
		var hp: Dictionary = Rules.compute(ch).hitPoints
		out.append({"kind": "me", "id": "", "name": "You", "ft": 0, "away": false, "hp": int(hp.current), "hp_max": int(hp.max), "tk": mine})
	if toks.is_empty() and (net == null or str(net.role) == ""):
		return out
	var pls := []
	for pl in net.players():
		if str(pl.get("id", "")) == net.my_id() or pl.get("dm", false):
			continue
		var x := {"kind": "player", "id": str(pl.get("id", "")), "name": str(pl.get("name", "?")), "ft": -1, "away": pl.get("away", false) == true, "tk": {}}
		for tk in toks:
			if tk is Dictionary and str(tk.get("owner", "")) == x.id:
				x.tk = tk
				x.ft = _feet(mine, tk, feet)
		x["state"] = net.down_of(str(x.id), x.tk)  # down: a heal brings them up; dead: it can't
		pls.append(x)
	var crs := []
	if not players_only:
		var hides := TargetPick.hides_of({"map": null, "net": net})
		for tk in toks:
			if not (tk is Dictionary) or not TargetPick._monster(tk) or str(tk.get("id", "")) == "" or (hides.is_valid() and hides.call(str(tk.id))):
				continue  # (or one this player doesn't see: under the fog, in the dark, hidden by the DM)
			if Bodies.cleared(tk):
				continue  # dead and off the map, or its loot bag: a beaten cultist was offered for Healing Light (walkthrough, 2027-01-02)
			var ft := _feet(mine, tk, feet)
			if ft > reach:
				continue  # out of reach: a creature isn't listed (a player is, greyed: they may come closer)
			crs.append({"kind": "token", "id": str(tk.id), "name": str(tk.get("name", "?")), "ft": ft, "away": false, "tk": tk})
	var walls: Array = load("res://core/walls.gd").sight_walls(net.host_rec(), "aim")
	for x in pls + crs:
		x["walled"] = not mine.is_empty() and not (x.tk as Dictionary).is_empty() and TargetPick.walled(walls, mine, x.tk, reach > 10)
	var near := func(a, b): return (a.ft if a.ft >= 0 else 99999) < (b.ft if b.ft >= 0 else 99999)
	pls.sort_custom(near)
	crs.sort_custom(near)
	return out + pls + crs

static func _feet(mine: Dictionary, tk: Dictionary, feet: int) -> int:
	return TargetPick.gap(mine, tk) * feet if not mine.is_empty() else -1

# n hit points to one of targets(): {line (what happened, for the caster), healed (your own hit
# points it gave, for "Not used after all"), id (its line in the history), saves (your death saves
# before it, [successes, failures], when it got you up from 0 HP)}.
# dice: the roll's words ("2d4 (3, 1) + 2 = 6"), for the heal's History line (the roll log).
# cure: what it ends as well, or alone with n 0 (core/lay_hands.gd): off their sheet, or off the
# creature in the fight. Yours that came off: cured.
# Beacon of Hope on whoever it heals: "regains the maximum number of hit points possible from any healing"
# (both years; Duet's night list, 2026-12-24). Theirs to know (core/item_play.gd max_heal), so what's sent says
# the most its dice could give, and their device counts that.
static func most(dice: String, n: int) -> int:
	var out := n
	for m in RegEx.create_from_string("(\\d+)d(\\d+) \\((?:yours: )?([\\d, ]+)\\)").search_all(dice):
		out += int(m.get_string(1)) * int(m.get_string(2))
		for x in m.get_string(3).split(","):
			out -= int(x)
	return maxi(n, out)

static func give(net, ch: Dictionary, tg: Dictionary, n: int, what: String, dice := "", cure := []) -> Dictionary:
	if str(tg.get("kind", "me")) == "me" and n > 0 and most(dice, n) > n and load("res://core/item_play.gd").max_heal(ch) != "":
		n = most(dice, n)
		dice += "; Beacon of Hope: the most, %d" % n
	if cure.size():
		return _give_cure(net, ch, tg, n, what, cure, dice)
	var me: String = net.char_name(ch) if net != null else str(ch.get("identity", {}).get("name", ""))
	var rl: Array = [load("res://ui/combat_log.gd").roll("healing", dice)] if dice.strip_edges() != "" else []
	var nm := str(tg.get("name", ""))
	var at_table: bool = net != null and str(net.role) != ""
	match str(tg.get("kind", "me")):
		"player":
			if tg.get("away", false) or not at_table:
				var id: String = net.heal_told(str(tg.get("id", "")), {"from": me, "to": nm, "what": what, "n": n, "rolls": rl}) if at_table else ""
				return {"line": "%s is away from the table: tell them +%d HP (it's in the history)" % [nm, n], "id": id, "told": true}
			return {"line": "+%d HP sent to %s" % [n, nm], "id": net.send_heal(str(tg.id), {"from": me, "to": nm, "what": what, "n": n, "most": most(dice, n), "rolls": rl}.merged({"to_half": true} if tg.get("to_half", false) else {}).merged({"rest": true} if tg.get("rest", false) else {}))}
		"token":
			if not at_table:
				return {"line": "%s: +%d HP" % [nm, n], "id": ""}
			var here: bool = net.dm_here()
			var id: String = net.send_heal_token(str(tg.id), {"from": me, "to": nm, "what": what, "n": n, "most": most(dice, n), "rolls": rl})
			if not here:
				return {"line": "The DM is away: tell them %s gets +%d HP (it's in the history)" % [nm, n], "id": id, "told": true}
			return {"line": ("%s: +%d HP" if net.is_dm() else "+%d HP for %s: the DM's screen has it") % ([nm, n] if net.is_dm() else [n, nm]), "id": id}
		"other":
			var id: String = net.heal_told("", {"from": me, "to": "someone else", "what": what, "n": n, "rolls": rl}) if at_table else ""
			return {"line": "Someone else: +%d HP, nothing changed here" % n, "id": id, "told": true}
	if Play.heal_blocked(ch) != "":
		return {"line": Play.heal_blocked(ch), "healed": 0, "id": ""}
	if tg.get("rest", false) and not Play.prayed(ch):  # 2024's Prayer of Healing
		return {"line": "You: nothing, you had it since your last long rest", "healed": 0, "id": ""}
	var hp0 := int(Rules.compute(ch).hitPoints.current)
	# Down at 0 HP: the heal clears your death saves; kept, so an Undo gives them back.
	var ds: Dictionary = Play.death_saves(ch)
	var saves := [int(ds.success), int(ds.fail)] if hp0 <= 0 else []
	var beast := Play.in_beast(ch)
	var pool0 := Play.heal_pool(ch)
	Play.heal(ch, n)
	var hp: Dictionary = Rules.compute(ch).hitPoints
	var got := Play.heal_pool(ch) - pool0
	var hid := ""
	if net != null:
		hid = net.heal_said(what, n, int(hp.current), int(hp.max), got, saves, beast, rl)
		if tg.get("rest", false) and hid != "":
			net.log_put({"id": hid, "rested": true})  # (the DM's Undo lets the next one help)
	if beast:
		return {"line": "The %s: now %d / %d HP (yours stay %d)" % [str(Play.shape(ch).name), int(hp.temp), int(Play.shape(ch).temp), int(hp.current)], "healed": got, "id": hid, "saves": saves}
	return {"line": "You: now %d / %d HP" % [int(hp.current), int(hp.max)], "healed": got, "id": hid, "saves": saves}

# give() with something it ends: the same ways, in its own words.
static func _give_cure(net, ch: Dictionary, tg: Dictionary, n: int, what: String, cure: Array, dice := "") -> Dictionary:
	var LH = load("res://core/lay_hands.gd")
	var ends: String = LH.words(cure)
	var nm := str(tg.get("name", ""))
	var at_table: bool = net != null and str(net.role) != ""
	var g := {"from": net.char_name(ch) if net != null else "", "to": nm, "what": what, "n": n, "most": most(dice, n), "cure": cure}
	if dice.strip_edges() != "" and n > 0:
		g["rolls"] = [load("res://ui/combat_log.gd").roll("healing", dice)]
	var gets := ("+%d HP, " % n if n > 0 else "") + ends
	match str(tg.get("kind", "me")):
		"player":
			if tg.get("away", false) or not at_table:
				return {"line": "%s is away from the table: tell them %s (it's in the history)" % [nm, gets], "id": net.heal_told(str(tg.get("id", "")), g) if at_table else "", "told": true}
			return {"line": "Sent to %s: %s" % [nm, gets], "id": net.send_heal(str(tg.id), g)}
		"token":
			if not at_table:
				return {"line": "%s: %s" % [nm, gets], "id": ""}
			var here: bool = net.dm_here()
			var id: String = net.send_heal_token(str(tg.id), g)
			if not here:
				return {"line": "The DM is away: tell them %s gets %s (it's in the history)" % [nm, gets], "id": id, "told": true}
			return {"line": "%s: %s%s" % [nm, gets, "" if net.is_dm() else ". The DM's screen has it"], "id": id}
		"other":
			g.to = "someone else"
			return {"line": "Someone else: %s, nothing changed here" % gets, "id": net.heal_told("", g) if at_table else "", "told": true}
	# You: the hit points as any heal, then the conditions, on the same line of the history.
	var out := {"line": "", "healed": 0, "id": "", "saves": []}
	if n > 0:
		out = give(net, ch, tg, n, what, dice)
	out["cured"] = LH.end_on(ch, cure)
	if at_table and n <= 0:
		out.id = net.heal_said(what, 0, 0, 0, 0)
	if at_table and str(out.id) != "":
		net.log_put({"id": str(out.id), "k": "heal", "cure": cure, "cured": out.cured})
	var gone: Array = cure.filter(func(c): return not c in LH.SAID and not c in out.cured)
	var said: String = ("You: " + ends) if str(out.line) == "" else str(out.line) + ", " + ends
	out.line = said + (" (your sheet didn't have %s)" % " or ".join(gone) if gone.size() else "")
	return out
