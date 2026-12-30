# What's due as the turn that's on now starts or ends: Burning, a fire aura, Regeneration, being swallowed (the user's
# pick, 2026-12-25: A of mockups/shots/app/srd-7-14-options-turn-start.jpg, "one line, one button"). core/turn_harm.gd
# reads the words; this says whose turn it is for, and on which screen. ui/turn_due.gd shows the lines and does them.
#   rows(net, hide) = [{k: its key (for "did"), kind, at: "start" | "end", lead, text, short: for the flash, late: that
#     turn is over and nobody did it, did: {t: what came of it, hits, toks} once done}], and by kind:
#     "harm":  id (who it hurts), dev, who, h (its record), me: this device's own player
#     "info":  nothing to do: what's coming, on the player's own turn
#     "regen": id, n, hp, max, stopped
#     "area":  h {name, dice, type}, burns, list: [{id, dev, name, far, on}] (an aura, a barbed hide)
#     "ask":   id (whose), h (core/monster_saves.gd near_start), list: the one whose turn it is: a ghast's Stench
#       zone: true for a monster's spell that lasts (_zoned: core/monster_zones.gd), at "start", or "end" of the turn that's over;
#       one with no save (Wall of Fire's later turns) is an "area" of that one
#     "drift": id (whose), z: 2014's Cloudkill moves on as its caster's turn starts
#     "gulp":  id, h, list: [{id, name}] whom it holds (a toad's Swallow, which asks for no save)
#     "don":   id, on: a shield to put on or take off with this turn's action (core/don.gd), as its player asked last turn
#     "nap":   id, c (2024's Sleep on it, the condition), ab, dc, heavy: the save again as its next turn ends
#       (l: its conditions instead, of: their spell; three: {save, made, failed}, till three of a kind)
#     "wild":  id, dev, who, me, y24: Confusion's d10 as its turn starts
#   and three that wait for no turn, at "now" (the user's pick, 2026-12-25: A of srd-7-14-options-hit-or-drops.jpg):
#     "harm" for whoever hit an azer up close (core/hit_back.gd heat), gone once it's rolled;
#     "nap" for one that took damage under Hideous Laughter or a Dominate spell: a save for each hit (_hurts);
#     "save" for a player who did: rec (what holds them, core/table_net.gd state.turnSaves), for (that hit's line), adv (why
#       it has advantage, "" for none), line (the save as asked): their phone is asked, once the DM says so (_players). At
#       "end" for the save of a turn that's over, which their phone never asked for: asleep, or skipped (_missed);
#     "fall": id, dev: one that may have been flying is Prone or can't move (falls): the DM says how high it was, once;
#     "burst": id, h (core/hit_back.gd burst), list as an area's: a mephit that's down, till the DM has asked who saves.
#       Called a miss after all, the hit that dropped it takes the burst back (ui/turn_due.gd burst_back)
extends RefCounted

const Fight := preload("res://core/fight.gd")
const TurnHarm := preload("res://core/turn_harm.gd")
const HitBack := preload("res://core/hit_back.gd")
const AfterHit := preload("res://core/after_hit.gd")
const Reminders := preload("res://core/reminders.gd")
const Monsters := preload("res://core/monsters.gd")
const Walls := preload("res://core/walls.gd")
const Don := preload("res://core/don.gd")
const Lasting := preload("res://core/lasting.gd")
const Zones := preload("res://core/monster_zones.gd")
const U := preload("res://core/util.gd")
const SpellWalls := preload("res://core/spell_walls.gd")
# On a creature whose Regeneration was stopped by damage (its fight entry, the DM's alone): through its next turn.
const NO_REGEN := "No Regeneration"

# It began on this very turn, so what comes as a turn starts isn't due till the next one; of a turn that's over: put on
# since. (The review, 2026-12-25: whoever a magmin set alight had just had their turn, and was "not rolled yet".) One
# the DM put on by hand counts at once.
static func fresh(h: Dictionary, t: String) -> bool:
	return TurnHarm.all_of(h).all(func(x): return str(x.get("since", "")) == t)

# As a creature with Regeneration starts its turn (the host, core/table_net.gd _harm_tidy): whether it's at 0, and what
# stops it then: which hits' acid or fire, whose Chill Touch. What comes during the turn counts for the next one.
static func begins(net, f: Dictionary, e: Dictionary) -> void:
	var t := "%s/%d/%s" % [str(f.get("id", "")), int(f.get("round", 0)), str(e.get("id", ""))]
	if str(e.get("dev", "")) != "" or (e.get("began") is Dictionary and str(e.began.get("t", "")) == t):
		return
	var tk: Dictionary = net.table_token(str(e.get("id", "")))
	if tk.is_empty() or TurnHarm.regen(Monsters.of(tk)).is_empty():
		e.erase("began")
		return
	e["began"] = {"t": t, "zero": tk.has("hp") and int(tk.hp) <= 0, "stop": _stops(e), "cold": _colds(e)}

static func _stops(e: Dictionary) -> Array:
	return Fight.holds_of(e, NO_REGEN).map(func(h): return str(h.get("uid", "")))

static func _colds(e: Dictionary) -> Array:
	return (e.get("mast", []) if e.get("mast") is Array else []).filter(func(m): return str(m.get("p", "")) == "NoHeal").map(func(m): return str(m.get("uid", "")))

# Why its Regeneration does nothing this turn: "damage", "cold" (Chill Touch), "" when it works. (A hit called a miss
# since doesn't count.)
static func halted(net, e: Dictionary) -> String:
	var b: Dictionary = e.began if e.get("began") is Dictionary and str(e.began.get("t", "")) == net._turn_key() else {"stop": _stops(e), "cold": _colds(e)}
	if (b.stop as Array).any(func(u): return u in _stops(e)):
		return "damage"
	return "cold" if (b.cold as Array).any(func(u): return u in _colds(e)) else ""

# "It dies only if it starts its turn with 0 hit points and doesn't regenerate": on its own turn. (One that drops during
# its turn is down, and its next turn says.)
static func dies(net, e: Dictionary) -> bool:
	if e.is_empty() or halted(net, e) == "" or not clings(net, str(e.id)):
		return false
	return e.get("began", {}).get("zero", true) == true or str(e.began.get("t", "")) != net._turn_key()

# Whether the players don't see it: the DM hid it, or the fog or the dark does from all of them. What hurts it is the
# DM's to know (its name in the history told them it was there: the review, 2026-12-25).
static func unseen(net, id: String) -> bool:
	var tk: Dictionary = net.table_token(id)
	if tk.is_empty() or str(tk.get("owner", "")) != "" or tk.get("me", false) == true:
		return false
	if tk.get("hide", false) == true:
		return true
	var rec: Dictionary = net.host_rec()
	if rec.is_empty():
		return false
	# Each player's own eyes, from where their token stands: one who sees it is enough.
	var them: Array = net.fight.get("list", []).filter(func(e): return str(e.get("dev", "")) != "")
	if them.is_empty():
		return load("res://ui/fx/map_shade.gd").hidden_ids(rec, false, 0).has(id)
	var SenseCard = load("res://ui/sense_card.gd")
	return them.all(func(e): return SenseCard.unseen(net, e, str(e.dev)).has(id))

# At 0 hit points and not dead yet: a troll "dies only if it starts its turn with 0 hit points and doesn't regenerate"
# (both years). In a fight only, till the DM says it's dead.
static func clings(net, id: String) -> bool:
	if net == null or id == "":
		return false
	for f in [net.fight] + net.held:
		var e: Dictionary = Fight.entry(f, id) if f is Dictionary and int(f.get("round", 0)) > 0 else {}
		if e.is_empty():
			continue
		if str(e.get("dev", "")) != "" or e.get("slain", false) == true:
			return false
		var tk: Dictionary = net.table_token(id)
		return tk.has("hp") and int(tk.hp) <= 0 and TurnHarm.regen(Monsters.of(tk)).get("zero", false) == true
	return false

# What hurts this one by itself: what the fight keeps on it, and what its holder's grapple does (a chain, a rug).
static func harms(net, e: Dictionary) -> Array:
	var out := TurnHarm.of(e).duplicate()
	for g in Reminders.grips(net, e):
		var by: Dictionary = net.table_token(str(g.by_id))
		if by.is_empty() or str(Fight.entry(net.fight, str(g.by_id)).get("dev", "")) != "":
			continue
		for a in _acts(Monsters.of(by)):
			var h := TurnHarm.lasting(a)
			if str(h.get("tie", "")) == "Grappled" and not out.any(func(x): return str(x.name) == str(h.name) and str(x.get("from_id", "")) == str(g.by_id)):
				out.append(h.merged({"from_id": str(g.by_id), "from": str(by.get("name", "")), "since": str(Fight._cond_of(e, "Grappled").get("since", ""))}))
	if inside(net, e):
		out.append(INSIDE.duplicate())
	return out

# A ghost, both years: "It takes 5 (1d10) force damage if it ends its turn inside an object."
const INSIDE := {"name": "Incorporeal Movement", "dice": "1d10", "type": "force", "at": "end", "whose": "own", "tie": "Inside"}

# It stands in what the map knows to be solid: ground the DM painted no-go, a Wall of Stone. (No-go may be a pit: the DM says.)
static func inside(net, e: Dictionary) -> bool:
	if str(e.get("dev", "")) != "" or not net.is_dm():
		return false
	var tk: Dictionary = net.table_token(str(e.get("id", "")))
	if not tk.has("c") or (tk.has("hp") and int(tk.hp) <= 0) or not Monsters.has_trait(Monsters.of(tk), "Incorporeal Movement"):
		return false
	var rec: Dictionary = net.host_rec()
	var shut := Walls.nogo_of(rec)
	shut.merge(SpellWalls.ground(net, rec).shut)
	return Walls.nogo_hits(shut, Vector2i(int(tk.c), int(tk.r)), Monsters.squares(Monsters.token_size(tk)))

static func _acts(st: Dictionary) -> Array:
	return ((st.get("actions", []) if st.get("actions") is Array else []) + (st.get("bonus", []) if st.get("bonus") is Array else [])).filter(func(a): return a is Dictionary)

static func rows(net, hide := {}) -> Array:
	if net == null or not net.in_fight() or int(net.fight.get("round", 0)) <= 0:
		return []
	var now: String = net._turn_key()
	var out := _hot(net, hide)
	if net.is_dm():
		out.append_array(_hurts(net))
		out.append_array(_players(net))
		out.append_array(bursts(net))
		out.append_array(_falls(net))
	# As the last turn ended: what nobody did then is the DM's to do still.
	var last: Dictionary = net.fight.last if net.fight.get("last") is Dictionary else {}
	if net.is_dm() and str(last.get("t", now)) != now:
		for r in _turn(net, Fight.entry(net.fight, str(last.id)), str(last.t), hide):
			if r.at == "end" and (r.kind in ["harm", "area", "nap", "save"] or r.has("zone")) and (not r.has("did") or str(r.did.get("on", "")) == now):
				r["late"] = true
				if not r.has("did") and not r.has("zone"):
					r.text = "%s, not rolled yet." % str(r.text).get_slice(" as ", 0).trim_suffix(".")
				r.lead = "%s's turn is over. %s" % [Reminders.short_name(str(Fight.entry(net.fight, str(last.id)).get("name", "?"))), r.lead]
				out.append(r)
	out.append_array(_turn(net, Fight.entry(net.fight, str(net.fight.get("cur", ""))), now, hide))
	if not net.is_dm() and net.is_my_turn():  # a shield that waited for this turn (core/don.gd)
		var d: Dictionary = Don.due(net.ch, str(net.fight.get("id", "")), "turn", now)
		if d.size():
			out.append({"k": "don|" + str(d.id), "kind": "don", "at": "start", "id": str(d.id), "on": d.on, "lead": str(d.name), "text": "you wanted to %s: it takes your action." % ("put it on" if d.on else "take it off"),
				"short": ("%s: put it on?" if d.on else "%s: take it off?") % str(d.name)})
	return out

# This one's turn: t its key.
static func _turn(net, e: Dictionary, t: String, hide: Dictionary) -> Array:
	var out := []
	var dm: bool = net.is_dm()
	var id := str(e.get("id", ""))
	var me: bool = not dm and id != "" and str(e.get("dev", "")) == net.my_id()
	if not dm and not me:
		return out
	var now: String = net._turn_key()
	var yet := func(h: Dictionary) -> bool: return (str(h.at) == "start" and fresh(h, t)) or (t != now and fresh(h, now))
	for h in harms(net, e):
		if str(h.at) == "now":
			continue
		if str(h.whose) == "own":
			if not yet.call(h):
				out.append(_harm(net, e, h, t, me, hide))
		elif me:
			out.append(_info(net, h, hide))
	if id != "" and t == now:
		_wild(net, e, t, me, out)
	if dm and id != "" and t == now:
		_asks(net, e, t, hide, out)
	if dm and id != "":
		_zoned(net, e, t, hide, out)
	elif me and t == now:
		_walled_me(net, e, t, out)
	if dm and str(e.get("dev", "")) != "" and t != now:
		_missed(net, e, t, out)
	if dm and id != "" and str(e.get("dev", "")) == "":
		for x in net.fight.get("list", []):
			if str(x.get("id", "")) != id:
				for h in harms(net, x):
					if str(h.whose) == "mon" and str(h.get("from_id", "")) == id and str(h.get("not", "")) != t and not yet.call(h):
						out.append(_harm(net, x, h, t, false, hide))
		var tk: Dictionary = net.table_token(id)
		if not tk.is_empty():
			var st: Dictionary = Monsters.of(tk)
			var down: bool = tk.has("hp") and int(tk.hp) <= 0
			_regen(net, e, tk, st, t, out)
			if not down:
				_around(net, e, tk, st, t, out)
				_gulps(net, e, st, t, out)
				_nap(net, e, t, out)
	var did: Dictionary = net.dids()
	for r in out:
		var d = did.get(str(r.get("k", "")))
		if not d is Dictionary:
			continue
		# (Undone since from its card or the history: to do again. Not when others it hurt still have theirs.)
		var hits: Array = d.get("hits", [])
		if hits.is_empty() or (d.get("toks", []) as Array).size() or not hits.all(func(h): return net.log_entry(str(h)).get("undone", false) == true):
			r["did"] = d
	return out

# Confusion, both years: "must roll a d10 at the start of each of its turns to determine its behavior for that turn".
# Not on the turn it was put on in, nor when it can't act anyway.
static func _wild(net, e: Dictionary, t: String, me: bool, out: Array) -> void:
	var n := Lasting.wild(e.get("conds", []))
	var k := "%s|wild|%s" % [t, str(e.id)]
	if n == "" or (not net.dids().has(k) and Fight.holds_of(e, n).all(func(h): return str(h.get("since", "")) == t)):
		return
	var Play = load("res://core/play.gd")
	var dev := str(e.get("dev", ""))
	var tk: Dictionary = net.table_token(str(e.id)) if dev == "" else {}
	var sh: Dictionary = net._rules_sheet(dev)
	if Play.cant_act_of(e.conds.map(func(c): return str(c.n))) != "" or (tk.has("hp") and int(tk.hp) <= 0) or (not sh.is_empty() and (Play.cant_act(sh) != "" or Play.death_state(sh) != "")):
		return
	var who := Reminders.short_name(str(e.get("name", "?")))
	out.append({"k": k, "kind": "wild", "at": "start", "id": str(e.id), "dev": dev, "who": who, "me": me, "y24": wild_24(net, e),
		"lead": "You're confused" if me else "%s is confused" % who, "text": "a d10 says what %s this turn." % ("you do" if me else "it does" if dev == "" else "they do"), "short": ""})  # (its reminder flashes)

# Whether it's 2024's Confusion that holds it (no bonus actions either): the spell's year, kept with its save, else its
# caster's. (Mindfire is 2014's.)
static func wild_24(net, e: Dictionary) -> bool:
	return Fight.holds_of(e, Lasting.CONFUSED).any(func(h):
		var of := cause(net, h)
		return (of.ed if of.ed != "" else str(net._surprise_year(of.dev))) == "2024")

# The year whose words fit one of core/lasting.gd's: the spell's for a Confusion the fight has, else y.
static func year(net, e: Dictionary, n: String, y: String) -> String:
	return ("2024" if wild_24(net, e) else "2014") if n == Lasting.CONFUSED and Fight.holds_of(e, n).size() else y

# What that d10 means, for its screen and the DM's: way is the die for a 1's direction.
static func wild_said(d: int, way: int, y24: bool) -> String:
	if d <= 1:
		return "a 1: all movement %s, and no action" % (("goes " + ["north", "east", "south", "west"][clampi(way, 1, 4) - 1]) if y24 else "goes one random way (d8: %d)" % way)
	if d <= 6:
		return "a %d: no moving and no action" % d
	if d <= 8:
		return ("a%s %d: no moving, and one melee attack on a random creature in reach, if any" if y24 else "a%s %d: the action is a melee attack on a random creature in reach; with none there, nothing") % ["n" if d == 8 else "", d]
	return "a %d: a turn as usual" % d

# "Each time it takes damage" (Hideous Laughter, with advantage; the Dominate spells): the hits it hasn't saved for yet
# (core/table_net.gd wake), and this turn's that it has. None for one that's down, or that the spell let go of.
const HURT := "due"
# 2024's Dominate spells: "Advantage on the save if you or your allies are fighting it". A hit of the players' says so; one
# the DM typed, or a monster's, doesn't.
const OURS := ", advantage if the party hit it"

static func hurting(net, e: Dictionary) -> Array:
	var out := []
	for c in e.get("conds", []):
		for h in Fight.holds_of(e, str(c.n)):
			if hurt_of(net, h) != "" and not str(h.uid) in out:
				out.append(str(h.uid))
	return out

static func hurt_of(net, h: Dictionary) -> String:
	return str(_of(net, h).get("hurt", "")) if U.dg(h, "by").size() else ""

# What put it on, with the condition itself, else (a host's app from before that) on its hit's line in History.
static func _of(net, h: Dictionary) -> Dictionary:
	return U.dg(h, "of") if U.dg(h, "of").size() else U.dg(hit_of(net, str(h.get("uid", ""))).e, "of")

static func _hurts(net) -> Array:
	var out := []
	var did: Dictionary = net.dids()
	for k in did:
		if not str(k).begins_with("hurt|"):
			continue
		var x := str(k).split("|")
		var e: Dictionary = Fight.entry(net.fight, x[1])
		if str(e.get("dev", "")) != "":
			continue  # (_players)
		var row := {"k": k, "kind": "nap", "at": "now", "id": x[1], "l": [], "of": {"n": "", "dev": ""}, "then": {}, "ab": "", "dc": 0, "heavy": false, "text": "", "short": ""}
		if str(did[k].t) != HURT:
			if str(did[k].get("on", "")) == net._turn_key():
				var n := U.dg(did[k], "nap")
				out.append(row.merged({"l": U.ag(n, "l"), "lead": str(n.get("lead", Reminders.short_name(str(e.get("name", "?"))))), "did": did[k]}, true))
			continue
		var tk: Dictionary = net.table_token(x[1])
		for c in e.get("conds", []):
			for h in Fight.holds_of(e, str(c.n)):
				if str(h.get("uid", "")) == x[3] and hurt_of(net, h) != "":
					row.l.append(h.merged({"n": str(c.n), "sec": c.get("sec", false) == true, "seen": c.get("seen", false) == true}))
		if row.l.is_empty() or (tk.has("hp") and int(tk.hp) <= 0):
			continue
		var by := str(net.log_entry(x[2]).get("by_dev", ""))
		var said := hurt_of(net, row.l[0]).replace(OURS, ", with advantage" if by != "" and by != net.dm_device() else "")
		var m := RegEx.create_from_string("^(\\w+) save, DC (\\d+)").search(said)
		if m != null:
			row.merge({"of": cause(net, row.l[0]), "ab": m.get_string(1).to_lower(), "dc": int(m.get_string(2)), "heavy": said.contains("disadvantage"), "hurt": said.contains("with advantage")}, true)
			out.append(row.merged({"lead": "%s on %s" % [row.of.n, Reminders.short_name(str(e.get("name", "?")))], "text": "it took damage. A %s, ends it." % said}, true))
	return out

# A player held by such a spell: their phone keeps it (state.turnSaves, on the DM's copy of their sheet) and says on each hit's
# line in History what they were under as it hurt them ("hurts"). A line for each; none for a hit called a miss since.
static func _players(net) -> Array:
	var out := []
	var did: Dictionary = net.dids()
	for e in net.fight.get("list", []):
		var recs := kept(net, e)
		for h in net.combat_log if str(e.get("dev", "")) != "" else []:
			if not h is Dictionary or not h.get("hurts") is Array or str(h.get("to_dev", "")) != str(e.dev):
				continue
			var n := int(h.get("taken", 0)) - int(h.get("back", 0))
			for uid in h.hurts if h.get("undone", false) != true and n > 0 else []:
				var k := "hurt|%s|%s|%s" % [str(e.id), str(h.id), str(uid)]
				var line: Dictionary = net.again_line(str(uid), str(h.id))
				var its := recs.filter(func(r): return str(r.uid) == str(uid) and str(r.get("hurt", "")) != "")
				var done: bool = did.has(k) and (U.ag(did[k], "hits").is_empty() or line.get("undone", false) != true)
				if done and str(did[k].get("on", "")) == net._turn_key():
					out.append(_save_row(net, e, k, its[0] if its.size() else {}, str(h.id), "now", line).merged({"did": did[k]}))
				elif not done and its.size() and (line.is_empty() or line.get("undone", false) == true):
					var why: String = "You took damage" if its[0].hurt == "adv" else "Its side hit you" if its[0].hurt == "ours" and _its_side(net, h) else ""
					var row := _save_row(net, e, k, its[0], str(h.id), "now", line).merged({"adv": why}, true)
					row.text = "%d damage taken. A %s save, DC %d%s, ends it." % [n, str(its[0].ab).to_upper(), int(its[0].dc), ", with advantage" if why != "" else ""]
					out.append(row)
	return out

# What holds this player still, of what they save against again (theirs to say: core/table_net.gd state.turnSaves).
static func kept(net, e: Dictionary) -> Array:
	var sh: Dictionary = net.sheet_for(str(e.get("dev", "")))
	var l := U.ag(U.dg(sh, "state"), "turnSaves")
	if l.is_empty() or load("res://core/play.gd").death_state(sh) == "dead":
		return []
	return l.filter(func(r): return r is Dictionary and U.ag(r, "conds").any(func(c): return Fight.holds_of(e, str(c)).any(func(h): return str(h.get("uid", "")) == str(r.get("uid", "-")))))

# 2024's Dominate spells, on a player: "Advantage on the save if you or your allies are fighting it": the damage a monster did.
static func _its_side(net, h: Dictionary) -> bool:
	var tk: Dictionary = net.table_token(str(h.get("from_id", "")))
	return not tk.is_empty() and str(tk.get("owner", "")) == "" and tk.get("me", false) != true and not net._friend(tk)

static func _save_row(net, e: Dictionary, k: String, r: Dictionary, why: String, at: String, line: Dictionary) -> Dictionary:
	var who := Reminders.short_name(str(e.get("name", "?")))
	var what := str(r.get("attack", line.get("attack", "")))
	return {"k": k, "kind": "save", "at": at, "id": str(e.id), "dev": str(e.dev), "who": who, "rec": r, "for": why, "adv": "", "line": line, "text": "", "short": "", "lead": "%s on %s" % [what if what != "" else "What holds them", who]}

# How the save the DM asked for went, on its line.
static func asked_said(r: Dictionary) -> String:
	var l: Dictionary = r.line
	var ab := str(l.get("save_ab", "")).to_upper()
	if l.is_empty() or U.ag(r.did, "hits").is_empty():
		return str(r.did.t)
	if l.get("undone", false) == true:
		return "that save was taken back"
	if not l.has("taken"):
		return "%s is asked for a %s save" % [str(r.who), ab]
	var n := RegEx.create_from_string("= (\\d+)").search(str(l.get("note", "")))
	return "%s save%s: %s" % [ab, " " + n.get_string(1) if n != null else "", "it's over" if l.get("saved", false) == true and U.dg(r.rec, "three").is_empty() else "made" if l.get("saved", false) == true else "failed, it goes on"]

# A player's save as their turn ended, which their phone never asked for: it was asleep, or the DM skipped it. A moment is
# left for its line to come. Fear's only when the map has them out of its sight, or can't tell. (since: an older phone
# doesn't say which turn a save is for, so nothing is known. last: the turn it was asked for, though History was cleared.)
static var late_ms := 4000
static var _over := {}  # by table: {t: the turn that's over, ms: when this screen saw it end, out: what they couldn't see the caster of then}

static func _missed(net, e: Dictionary, t: String, out: Array) -> void:
	var was: Dictionary = _over.get(net.get_instance_id(), {})
	if str(was.get("t", "")) != t:
		was = {"t": t, "ms": Time.get_ticks_msec(), "out": kept(net, e).filter(func(r): return net._out_of_sight(str(r.get("from_id", "")), net.table_token(str(e.id)))).map(func(r): return str(r.uid))}
		_over[net.get_instance_id()] = was
	for r in kept(net, e):
		var line: Dictionary = net.again_line(str(r.uid), t)
		var k := "%s|save|%s|%s" % [t, str(e.id), str(r.uid)]
		if not r.has("since") or str(r.since) == net._turn_key() or str(r.get("not", "")) == t or r.get("turns", true) == false:
			continue
		var blind: bool = r.get("unseen", false) == true
		if blind and not str(r.uid) in was.out and not net.table_token(str(e.id)).is_empty() and not net.table_token(str(r.get("from_id", ""))).is_empty():
			continue
		var d := U.dg(net.dids(), k)
		if not line.is_empty() and line.get("undone", false) != true and not str(line.id) in U.ag(d, "hits"):
			continue  # their phone asked it itself (the DM's own ask crossed it: "Asked already")
		if line.is_empty() and (str(r.get("last", "")) == t or (d.is_empty() and Time.get_ticks_msec() - int(was.ms) < late_ms)):
			continue
		var row := _save_row(net, e, k, r, t, "end", line)
		row.lead = str(r.get("attack", "")) if str(r.get("attack", "")) != "" else "What holds them"
		row.text = "a %s save, DC %d%s" % [str(r.ab).to_upper(), int(r.dc), ", if they ended it out of its sight" if blind and not str(r.uid) in was.out else ""]
		out.append(row)

# Who hit something hot, and hasn't rolled what that does to them yet: the DM's lines, or this device's own.
static func _hot(net, hide: Dictionary) -> Array:
	var out := []
	var did: Dictionary = net.dids()
	for e in net.fight.get("list", []):
		var me: bool = not net.is_dm() and str(e.get("dev", "")) == net.my_id()
		if not net.is_dm() and not me:
			continue
		for h in TurnHarm.of(e):
			if str(h.at) == "now" and not did.has("hot|%s|%s" % [str(e.id), str(h.get("uid", ""))]):
				var who := Reminders.short_name(str(e.get("name", "?")))
				var from := _name(net, str(h.get("from_id", "")), hide)
				out.append({"k": "hot|%s|%s" % [str(e.id), str(h.get("uid", ""))], "kind": "harm", "at": "now", "id": str(e.id), "dev": str(e.get("dev", "")), "who": who, "h": h, "me": me, "from": from,
					"lead": "%s hit %s up close" % ["You" if me else who, from if from != "" else "it"], "text": "%s damage (%s)." % [TurnHarm.dice_words(h), str(h.name)], "short": ""})
	return out

# The dead that burst as they die, with whoever's near: till the DM has asked them, or said there's no burst. waiting:
# only those not answered yet.
static var _near := {}  # {"fight|token": who was near as it dropped}: whoever walks up later isn't caught

static func bursts(net, waiting := false) -> Array:
	var out := []
	if net == null or not net.in_fight() or int(net.fight.get("round", 0)) <= 0:
		return out
	var did: Dictionary = net.dids()
	for e in net.fight.get("list", []):
		var id := str(e.get("id", ""))
		var tk: Dictionary = net.table_token(id) if str(e.get("dev", "")) == "" else {}
		var at := "%s|%s" % [str(net.fight.get("id", "")), id]
		if not tk.has("hp") or int(tk.hp) > 0 or clings(net, id):
			_near.erase(at)
			# Its hit points put back by hand (a kill that wasn't one?): what its burst did can still be undone, this turn.
			var was: Dictionary = did.get("burst|" + id, {})
			if not waiting and tk.has("hp") and int(tk.hp) > 0 and str(was.get("on", "-")) == net._turn_key() and (was.get("hits", []) as Array).size() + (was.get("toks", []) as Array).size() > 0:
				out.append({"k": "burst|" + id, "kind": "burst", "at": "now", "id": id, "h": HitBack.burst(Monsters.of(tk)), "list": [], "did": was,
					"lead": "%s is up again. Its burst" % Reminders.short_name(str(e.get("name", "?"))), "text": "", "short": ""})
			continue
		var b := HitBack.burst(Monsters.of(tk))
		var k := "burst|" + id
		var done: bool = did.has(k) and did[k].get("up", false) != true  # (it was up again since: asked anew)
		if b.is_empty() or (done and (waiting or str(did[k].get("on", "")) != net._turn_key())) or load("res://ui/hit_card.gd").knocked(net, id):
			continue
		if not _near.has(at):
			_near[at] = near(net, tk, int(b.feet), b, false)
		if not (_near[at] as Array).any(func(x): return x.on):
			continue  # nobody was near it
		var what := HitBack.dice_words(b)
		var name_ := Reminders.short_name(str(e.get("name", "?")))
		out.append({"k": k, "kind": "burst", "at": "now", "id": id, "h": b, "list": _near[at], "lead": "%s bursts" % name_,
			"text": "%s save, DC %d, for everyone within %d ft%s." % [str(b.ab).to_upper(), int(b.dc), int(b.feet), (": %s%s" % [what, ", half on a success" if b.half else ""]) if what != "" else ""], "short": ""}.merged({"did": did[k]} if done else {}))
	return out

# What brings a flier down. 2014: "knocked prone, has its speed reduced to 0, or is otherwise deprived of the ability to
# move"; 2024: Incapacitated or Prone, or its Fly Speed 0. The conditions of this entry that do, y its year.
static func drops(e: Dictionary, y: String) -> Array:
	var P = load("res://core/play.gd")
	return (e.get("conds", []) as Array).map(func(c): return str(c.get("n", ""))).filter(func(n): return n in P.SPEED_ZERO + ["Prone", "Stunned"] or (y == "2024" and n == "Incapacitated"))

# A creature that can fly and doesn't hover, by its stat block.
static func flier(tk: Dictionary) -> bool:
	var sp := str(Monsters.of(tk).get("speed", "")).to_lower()
	return RegEx.create_from_string("\\bfly [1-9]").search(sp) != null and not sp.contains("hover")

# A player's in the air as this device knows it: they picked Fly on this turn, or were up there as it started and haven't
# moved since ("up": core/table_net.gd my_turn; a new turn walks till Fly is picked again).
static func up(turn: Dictionary) -> bool:
	var m := str(turn.get("mode", "walk"))
	return m == "fly" or (m == "walk" and turn.get("up", false) == true and int(turn.get("moved", 0)) == 0 and load("res://core/steed.gd").moved(turn) == 0)

# And nothing holds them up there (2014's Fly spell "held aloft by magic", what says you can hover).
static func aloft(ch: Dictionary, turn: Dictionary) -> bool:
	if not up(turn):
		return false
	var ItemPlay = load("res://core/item_play.gd")
	# (2024's Ring of Elemental Command (Air): "a Fly Speed equal to your Speed and can hover". 2014's comes with a slain elemental.)
	if load("res://core/edition.gd").is_2024(ch) and load("res://core/item_spells.gd").plane_of(str(load("res://core/item_rules.gd").wearing(ch, "Ring of Elemental Command").get("name", ""))) == "Air":
		return false
	var beast: Dictionary = load("res://core/play.gd").shape(ch)
	return not ItemPlay.cloud(ch) and not ItemPlay.records(ch).any(func(r): return str(r.get("name", "")) == "Fly" or RegEx.create_from_string("(?i)you (can )?hover").search(str(ItemPlay.entry_of(ch, r).get("text", ""))) != null) \
		and not str(Monsters.stats(str(beast.get("key", "")), str(beast.get("rules", ""))).get("speed", "") if beast.size() else "").contains("hover")

# The map knows no heights, and not whether a harpy was in the air: a line to answer or leave, this turn and the next
# (its "air": core/table_net.gd _air).
static func _falls(net) -> Array:
	var out := []
	var did: Dictionary = net.dids()
	var now: String = net._turn_key()
	var last: Dictionary = net.fight.last if net.fight.get("last") is Dictionary else {}
	for e in net.fight.get("list", []):
		var at := str(U.dg(e, "air").get("t", ""))
		if at == "" or not at in [now, str(last.get("t", ""))]:
			continue
		var id := str(e.get("id", ""))
		var k := "fall|%s|%s" % [id, at]
		var by := drops(e, Reminders.year_of(net, e))
		var tk: Dictionary = net.table_token(id)
		if by.is_empty() or (tk.has("hp") and int(tk.hp) <= 0 and not did.has(k)):
			continue
		out.append({"k": k, "kind": "fall", "at": "now", "id": id, "dev": str(e.get("dev", "")), "lead": Reminders.short_name(str(e.get("name", "?"))),
			"text": "%s. In the air, it falls: how high was it?" % by[0], "short": ""}.merged({"did": did[k]} if did.has(k) else {}))
	return out

static func _name(net, id: String, hide: Dictionary) -> String:
	return "something" if hide.has(id) else Reminders.short_name(str(Fight.entry(net.fight, id).get("name", "")))

static func _harm(net, e: Dictionary, h: Dictionary, t: String, me: bool, hide: Dictionary) -> Dictionary:
	var who := Reminders.short_name(str(e.get("name", "?")))
	var tie := str(h.tie)
	var from := _name(net, str(h.get("from_id", "")), hide)
	var lead := ""
	match tie:
		"Burning":
			lead = "You're burning" if me else "%s is burning" % who
		"Swallowed", "Engulfed":
			lead = "%s inside %s" % ["You're" if me else who + " is", from if from != "" else "it"]
		"Infernal Wound":
			lead = "Your infernal wound" if me else "%s's infernal wound" % who
		"Inside":
			lead = "%s is inside something" % who
		_:
			lead = str(h.name) + ("" if me else ", on %s" % who)
	var dice := TurnHarm.dice_words(h)
	var lost: bool = str(h.type) == ""
	var when := "now" if str(h.at) == "start" else "as %s turn ends" % ("your" if me else ("their" if str(h.whose) == "own" else "its"))
	var text := "%s%s %s." % [dice, "" if lost else " damage", when]
	if lost:
		text = "%s %s %s." % ["you lose" if me else "loses", dice, when]
	if tie == "Inside":
		text = "%s damage as its turn ends there, if it's solid." % dice
	if h.get("save") is Dictionary:
		text = "a %s save, DC %d, or %s %s." % [str(h.save.ab).to_upper(), int(h.save.dc), dice, when]
	if int(h.get("drunk", 0)) > 0:
		text = "%s (%d so far: at %d it lets go.)" % [text, int(h.drunk), int(h.drink)] if int(h.drunk) < int(h.drink) else text
	return {"k": "%s|harm|%s|%s|%s" % [t, str(e.id), str(h.name), str(h.get("from_id", ""))], "kind": "harm", "at": str(h.at), "id": str(e.id), "dev": str(e.get("dev", "")), "who": who, "h": h, "me": me,
		"lead": lead, "text": text, "short": "%s: %s" % [lead, text.trim_suffix(".")]}

# On the player's own turn: what comes on the monster's.
static func _info(net, h: Dictionary, hide: Dictionary) -> Dictionary:
	var from := _name(net, str(h.get("from_id", "")), hide)
	var lead := str(h.name)
	if str(h.tie) in ["Swallowed", "Engulfed"]:
		lead = "Inside %s" % (from if from != "" else "it")
	elif str(h.tie) == "Attached":
		lead = "%s is on you" % (from.left(1).to_upper() + from.substr(1) if from != "" else "It")
	var text := "%s at the %s of each of its turns." % [TurnHarm.dice_words(h), str(h.at)] if h.get("once", false) != true else "%s at the end of its next turn." % TurnHarm.dice_words(h)
	return {"k": "", "kind": "info", "at": "start", "h": h, "lead": lead, "text": text, "short": "%s: %s a turn" % [lead, TurnHarm.dice_words(h)]}

static func _regen(net, e: Dictionary, tk: Dictionary, st: Dictionary, t: String, out: Array) -> void:
	var r := TurnHarm.regen(st)
	if r.is_empty():
		return
	var mx := int(tk.get("hp_max", st.get("hp", 1)))
	var hp := int(tk.get("hp", mx))
	var k := "%s|regen|%s" % [t, str(e.id)]
	var done: bool = net.dids().has(k)
	if (hp >= mx or (hp <= 0 and (r.zero != true or e.get("slain", false) == true))) and not done:
		return
	var why := halted(net, e)
	var stopped: bool = why != ""
	var dead: bool = hp <= 0 and dies(net, e)
	var n := mini(int(r.n), mx - hp)
	var row := {"k": k, "kind": "regen", "at": "start", "id": str(e.id), "n": n, "hp": hp, "max": mx, "stopped": stopped, "dies": dead, "lead": "Regeneration", "text": "it gets %d HP back now%s." % [n, " and gets up" if hp <= 0 else ""]}
	if stopped:
		row.text = ("it took %s damage, so it can't heal this turn." % " or ".join(r.stop) if why == "damage" else "it can't regain hit points this turn (Chill Touch).") \
			+ (" At 0 HP, it dies now." if dead else (" It's down, not dead: its next turn says." if hp <= 0 else ""))
	elif str(r.dry) != "":
		row.text = "it gets %d HP back now, unless it's in %s." % [n, str(r.dry)]
	row["short"] = "Regeneration: +%d HP" % n if not stopped else "No Regeneration this turn"
	out.append(row)

# Who's round it: an aura, a barbed hide.
static func _around(net, e: Dictionary, tk: Dictionary, st: Dictionary, t: String, out: Array) -> void:
	var a := TurnHarm.aura(st)
	if a.size() and not (a.awake and (e.get("conds", []) as Array).any(func(c): return str(c.n) in load("res://core/play.gd").INCAPACITATING)):
		var list := near(net, tk, int(a.feet), a, a.choice == true)
		var k := "%s|area|%s|%s" % [t, str(e.id), str(a.name)]
		if list.any(func(x): return x.on) or net.dids().has(k):
			out.append({"k": k, "kind": "area", "at": str(a.at), "id": str(e.id), "h": a, "burns": a.burns == true, "list": list,
				"lead": str(a.name), "text": "%s %s, to %s within %d ft%s." % [str(a.dice), str(a.type), "those it chooses" if a.choice == true else "everyone", int(a.feet), " now" if str(a.at) == "start" else " as its turn ends"],
				"short": "%s: %s %s" % [str(a.name), str(a.dice), str(a.type)]})
	var b := TurnHarm.barbs(st)
	if b.is_empty():
		return
	var g := Reminders.grips(net, e).map(func(x): return str(x.by_id))
	var held := []
	for x in net.fight.get("list", []):
		var id := str(x.get("id", ""))
		if id != str(e.id) and (id in g or (b.held == true and Reminders.grips(net, x).any(func(q): return str(q.by_id) == str(e.id)))):
			held.append({"id": id, "dev": str(x.get("dev", "")), "name": Reminders.short_name(str(x.get("name", "?"))), "far": 0, "on": true})
	if held.size():
		out.append({"k": "%s|area|%s|%s" % [t, str(e.id), str(b.name)], "kind": "area", "at": "start", "id": str(e.id), "h": b, "burns": false, "list": held,
			"lead": str(b.name), "text": "%s %s now, to %s." % [str(b.dice), str(b.type), "whoever holds it or is held by it" if b.held == true else "whoever holds it"], "short": "%s: %s %s" % [str(b.name), str(b.dice), str(b.type)]})

# Whoever starts a turn near a ghast, a pit fiend, a medusa… saves (core/monster_saves.gd near_start), once: not one
# that's safe from it for 24 hours, or that has it still.
static var _began := {}  # by table: {t: the turn, at: {token id: feet}}, who was near as it started: they walk off, or up, during it

static func _asks(net, e: Dictionary, t: String, hide: Dictionary, out: Array) -> void:
	var MonsterSaves = load("res://core/monster_saves.gd")
	var id := str(e.id)
	var tk: Dictionary = net.table_token(id)
	if not tk.has("c"):
		return
	var was: Dictionary = _began.get(net.get_instance_id(), {})
	if str(was.get("t", "")) != t:
		was = {"t": t, "at": {}}
		for x in near(net, tk, 60, {}, false):
			if x.get("shut", false) != true:
				was.at[x.id] = int(x.far)
		_began[net.get_instance_id()] = was
	var dev := str(e.get("dev", ""))
	var sh: Dictionary = net.sheet_for(dev) if dev != "" else {}
	var st: Dictionary = Monsters.of(tk) if dev == "" else {}
	var its: Array = (e.get("conds", []) as Array).map(func(c): return str(c.n)) + load("res://core/play.gd").conditions(sh)
	var dids: Dictionary = net.dids()
	for x in net.fight.get("list", []):
		var by := str(x.get("id", ""))
		var from: Dictionary = net.table_token(by) if was.at.has(by) and str(x.get("dev", "")) == "" else {}
		if from.is_empty() or (from.has("hp") and int(from.hp) <= 0):
			continue
		var on: Array = (x.get("conds", []) as Array).map(func(c): return str(c.n))
		var out_: bool = load("res://core/play.gd").cant_act_of(on) != ""
		for h in MonsterSaves.near_start(Monsters.of(from)):
			var k := "%s|ask|%s|%s|%s" % [t, id, by, str(h.name)]
			if not dids.has(k):
				var rec: Dictionary = MonsterSaves.read({"name": h.name, "desc": h.desc})
				var conds: Array = rec.get("conds", [])
				if int(was.at[by]) > int(h.feet) or "Unconscious" in its or "Petrified" in its or (h.awake and out_) \
						or (h.sees and ("Blinded" in its or "Invisible" in on)) or (h.seen and ("Blinded" in on or "Invisible" in its)) \
						or ((h.sees or h.seen) and _dark_between(net, was, from, tk, h)) \
						or (h.react and (x.get("reacted", false) == true or Fight.no_opp(x) or Fight.cant_yet(x))) \
						or ((rec.get("again", false) or rec.get("next", false)) and conds.all(func(c): return c in its)):
					continue
				if dev != "":
					if MonsterSaves.spared(rec, sh) != "" or load("res://ui/dm_power.gd").safe_from(net, from, {"rec": rec, "attack": str(h.name)}, dev):
						continue
				elif (h.foe and not net._friend(tk)) or (tk.has("hp") and int(tk.hp) <= 0) or (h.has("kinds") and not h.kinds.any(func(w): return str(st.get("type", "")).to_lower().contains(w))) \
						or (conds.size() and conds.all(func(c): return c in load("res://ui/hit_card.gd")._immune_to(st))) or (tk.get("day") is Dictionary and tk.day.has(safe_key(by, str(h.name)))):
					continue
			var lead := "%s: %s" % [_name(net, by, hide), str(h.name)]
			var what := "%s save, DC %d" % [str(h.ab).to_upper(), int(h.dc)]
			out.append({"k": k, "kind": "ask", "at": "start", "id": by, "h": h, "list": [{"id": id, "dev": dev, "name": Reminders.short_name(str(e.get("name", "?"))), "far": int(was.at[by]), "on": true}],
				"lead": lead, "text": "a %s, for starting its turn within %d ft%s%s." % [what, int(h.feet), ", unless it averts its eyes" if h.away else "", " (its reaction)" if h.react else ""], "short": "%s: a %s" % [str(h.name), what]})

# A gaze is lost in a Darkness, a fog or the dark between them (core/sight.gd, as for an attack), as they stood when the
# turn started: was keeps it with who was near.
static func _dark_between(net, was: Dictionary, from: Dictionary, tk: Dictionary, h: Dictionary) -> bool:
	var Sight = load("res://core/sight.gd")
	if not Sight.on(net):
		return false
	var by := str(from.id)
	if not was.has("sight"):
		was["sight"] = {}
	if not was.sight.has(by):
		var C = load("res://ui/dm_card.gd")
		was.sight[by] = Sight.between(net.host_rec(), net.table_tokens(), from, tk, C._eyes(net, from), C._eyes(net, tk), int(was.at[by]), net.fight, true)
	return (h.sees and was.sight[by].not_seen != "") or (h.seen and was.sight[by].no_see != "")

# A monster's spell that goes on hurting whoever is in it (Spirit Guardians, Cloudkill, Moonbeam, Wall of Fire…): a line for the
# DM as one starts its turn there (2014), or has ended it there (2024 and what else says "ends"), and when somebody came into
# it, or 2024's moved onto them, since the turn began. Once a turn for each, whatever brings it (the user, 2026-12-29). With no
# place on the map (a wall): a line at each of the other side's turns, and the DM knows.
static var _zone_was := {}  # by table: {t: the turn, z: {its key: {in: who stood in it as the turn began, pos: where each stood}}}
static var _came := {}  # by table: {t, k: {line: true}}: who came into it by the DM's word

static func zone_key(t: String, id: String, z: Dictionary) -> String:
	return "%s|zone|%s|%s|%s" % [t, id, str(z.by), str(z.n)]

static func came_in(net, id: String, z: Dictionary) -> void:
	var now: String = net._turn_key()
	var was: Dictionary = _came.get(net.get_instance_id(), {})
	if str(was.get("t", "")) != now:
		was = {"t": now, "k": {}}
		_came[net.get_instance_id()] = was
	was.k[zone_key(now, id, z)] = true

# Every one that's on, for the lines: a monster's spells, and the walls drawn on the map, whoever's (core/spell_walls.gd zones).
static func _zones(net) -> Array:
	var drawn := SpellWalls.zones(net, net.host_rec())
	return drawn + (Zones.on(net).filter(func(z): return not drawn.any(func(w): return w.by == z.by and w.n == z.n)) if net.is_dm() else [])

# Who stood in one as this turn began: {in: {id: "in" or "hot" (beside a Wall of Fire)}, pos}.
static func _zone_base(net, z: Dictionary, walls: Array) -> Dictionary:
	var now: String = net._turn_key()
	var was: Dictionary = _zone_was.get(net.get_instance_id(), {})
	if str(was.get("t", "")) != now:
		was = {"t": now, "z": {}}
		_zone_was[net.get_instance_id()] = was
	var its := "%s|%s|%s" % [z.by, z.n, z.since]
	if not was.z.has(its):
		was.z[its] = {"in": {}, "pos": {}}
		for x in net.fight.get("list", []):
			var tk: Dictionary = net.table_token(str(x.id))
			was.z[its].pos[str(x.id)] = _spot(tk)
			var at: String = SpellWalls.stands(z, tk) if z.has("sqs") else ("in" if Zones.inside(net, z, tk, walls) else "")
			if at != "":
				was.z[its].in[str(x.id)] = at
	return was.z[its]

# A player's own lines for a wall that hurts (the user, 2026-12-30: "the button to either roll the dice … or the dice pad"): on
# their turn, once they came into it, or while they stand where it hurts as the turn ends. The DM's line has the same key.
static func _walled_me(net, e: Dictionary, t: String, out: Array) -> void:
	var id := str(e.id)
	var tk: Dictionary = net.table_token(id)
	var walls := []
	for z in SpellWalls.zones(net, net.host_rec()):
		var b := _zone_base(net, z, walls)
		var k := zone_key(t, id, z)
		var at := SpellWalls.stands(z, tk)
		var hand: Dictionary = _came.get(net.get_instance_id(), {})
		var why := ""
		if net.dids().has(k):
			why = "done"
		elif str(hand.get("t", "")) == t and hand.k.has(k) or (at == "in" and str(b.in.get(id, "")) != "in" and _spot(tk) != b.pos.get(id, [-1, -1])):
			why = "you went into it"
		elif z.w.at == "start" and z.since != t and str(b.in.get(id, "")) == "in":
			why = "you start your turn in it"
		elif z.w.at == "end" and at != "":
			why = "if you end your turn %s" % ("in it" if at == "in" else "here, within 10 ft of its hot side")
		if why == "":
			continue
		var h := {"name": z.n, "dice": z.h.dice, "type": z.h.type, "plus": [], "whose": "wall", "tie": "", "from": z.who, "from_id": "" if str(z.by).begins_with("wall:") else z.by, "ab": z.h.ab, "dc": z.h.dc, "half": z.h.half, "ed": z.h.y, "hide_dc": z.get("hide_dc", false)}
		out.append({"k": k, "kind": "harm", "zone": true, "at": "end" if why.begins_with("if") else "start", "id": id, "dev": net.my_id(), "who": Reminders.short_name(str(e.get("name", "?"))), "me": true, "h": h,
			"lead": z.n, "text": "%s: %s." % [why, wall_said(z.h, h.hide_dc)], "short": "%s: %s" % [z.n, "%s %s" % [z.h.dice, z.h.type]]})

# "5d8 fire", "7d8 slashing, a DEX save (DC 15) for half".
static func wall_said(h: Dictionary, hide_dc := false) -> String:
	return "%s %s" % [h.dice, h.type] + ("" if str(h.ab) == "" else ", a %s save%s%s" % [str(h.ab).to_upper(), "" if hide_dc else " (DC %d)" % int(h.dc), " for half" if h.half else ""])

static func _zoned(net, e: Dictionary, t: String, hide: Dictionary, out: Array) -> void:
	var zs := _zones(net)
	var now: String = net._turn_key()
	zs = zs.filter(func(z): return not z.w.has("put") or z.at is Array)  # (Control Water with no whirlpool: nothing to ask)
	if zs.is_empty():
		return
	var walls := Walls.sight_walls(net.host_rec(), "burst")
	var hand: Dictionary = _came.get(net.get_instance_id(), {})
	var by_hand: Dictionary = hand.k if str(hand.get("t", "")) == now else {}
	for z in zs:
		var toks := {}
		for x in net.fight.get("list", []):
			toks[str(x.id)] = net.table_token(str(x.id))
		var b := _zone_base(net, z, walls)
		if t == now and str(z.w.get("moves", "")) == "drift" and str(e.id) == z.by and z.since != now and z.at is Array:
			out.append({"k": "%s|drift|%s" % [t, z.by], "kind": "drift", "at": "start", "id": z.by, "z": z, "lead": z.n, "text": "it moves 10 ft away from %s now." % _name(net, z.by, hide), "short": "%s moves 10 ft" % z.n})
		for x in net.fight.get("list", []):
			var id := str(x.id)
			var tk: Dictionary = toks[id]
			var k := zone_key(t, id, z)
			var own: bool = id == str(e.id)
			var drawn: bool = z.has("sqs")
			var known: bool = (Zones.known(z) or drawn) and tk.has("c")
			var why := ""
			if net.dids().has(k):
				why = "done"
			elif t != now:
				if own and z.w.at == "end" and z.since != now and (b.in.has(id) if known else Zones.party(net, tk) and id != z.by):
					why = "ended"
			elif by_hand.has(k):
				why = "came"
			elif own and z.w.at == "start" and z.since != now and (b.in.has(id) if known else Zones.party(net, tk) and id != z.by):
				why = "starts"
			elif known and z.w.get("now", false) and z.since == now and b.in.has(id):
				why = "cast"
			elif drawn:
				if SpellWalls.stands(z, tk) == "in" and str(b.in.get(id, "")) != "in" and _spot(tk) != b.pos.get(id, [-1, -1]):
					why = "came"
			elif known and not z.w.has("once") and Zones.inside(net, z, tk, walls) and (z.w.get("step", false) or not b.in.has(id)):
				if _spot(tk) != b.pos.get(id, [-1, -1]):
					why = "came"
				elif z.w.get("sweep", false) and not b.in.has(id):
					why = "swept"
			if why == "" or (why != "done" and not Zones.hurts(net, z, x, tk)):
				continue
			var who := Reminders.short_name(str(x.get("name", "?")))
			var their: String = "their" if str(x.get("dev", "")) != "" else "its"
			var said: String = {"done": "", "ended": "%s ended %s turn in it" % [who, their], "starts": "%s starts %s turn in it" % [who, their], "came": "%s came into it" % who, "swept": "it moved onto %s" % who, "cast": "%s is in it" % who if not z.w.has("on") else "%s is by the shard as it bursts" % who}[why]
			if why == "came" and z.w.get("step", false):
				said = "%s moved within 10 ft of it" % who
			if why == "ended" and str(b.in.get(id, "")) == "hot":
				said = "%s ended %s turn within 10 ft of its hot side" % [who, their]
			if not known and why in ["ended", "starts"]:
				said = "if " + said
				if z.n == "Wall of Fire":
					said += ", or within 10 ft of its hot side"
			var h := {"name": z.n, "desc": "", "ab": str(z.h.ab), "dc": int(z.h.dc), "dice": str(z.h.dice), "type": str(z.h.type), "plus": [], "half": z.h.half == true, "react": false, "rec": Zones.leaves(z.n, str(z.h.y), int(z.h.dc)), "magic": true, "ed": str(z.h.y)}
			if z.h.get("conc", false) == true and (h.rec.get("conds", []) as Array).size():
				h["held"] = {"by": z.by, "spell": z.n}  # over with its concentration
			var what := ("%s %s" % [h.dice, h.type]).strip_edges()
			if h.rec.size():
				var left := " and ".join((h.rec.conds as Array) + ([str(h.rec.say)] if (h.rec.conds as Array).is_empty() else []))
				what += (", and " if what != "" else "") + left
			var row := {"k": k, "kind": "ask" if h.ab != "" else "area", "zone": true, "at": "end" if t != now else "start", "id": z.by, "h": h, "burns": false,
				"list": [{"id": id, "dev": str(x.get("dev", "")), "name": who, "far": 0, "on": true}], "lead": "%s: %s" % [_name(net, z.by, hide), z.n] if _name(net, z.by, hide) != "" else z.n, "short": "%s: %s" % [z.n, said], "by_name": str(z.get("who", ""))}
			row["text"] = "%s: %s" % [said, "%s, no save." % what if h.ab == "" else "a %s save, DC %d, or %s%s." % [h.ab.to_upper(), h.dc, what, " (half on a success)" if h.half else ""]]
			out.append(row)

static func _spot(tk: Dictionary) -> Array:
	return [int(tk.c), int(tk.r)] if tk.has("c") else [-1, -1]

# A creature that saved is safe from it for 24 hours: its token's "day" says so, till a long rest.
static func safe_key(by: String, what: String) -> String:
	return ("Safe from %s of %s" % [what, by]).left(60)

# Everyone in this fight round that token, the nearest first: ticked when the aura reaches them (a player just out of
# reach is there to be ticked by hand). h: its damage; whom none of its types can hurt is left out (a 2024 balor's fire
# and force reach a hell hound; a golem that gets it back isn't). choice: only whom it likes: its own side isn't ticked.
static func near(net, tk: Dictionary, feet: int, h: Dictionary, choice: bool) -> Array:
	var types: Array = [str(h.get("type", ""))] + (h.get("plus", []) as Array).map(func(p): return str(p.type))
	var TP = load("res://ui/target_pick.gd")
	var rec: Dictionary = net.host_rec()
	var sq: int = net.grid_feet()
	var walls: Array = Walls.sight_walls(rec, "burst") if not rec.is_empty() else []
	var out := []
	for e in net.fight.get("list", []):
		var id := str(e.get("id", ""))
		var x: Dictionary = net.table_token(id)
		if id == str(tk.get("id", "")) or not x.has("c") or not tk.has("c"):
			continue
		var player: bool = str(e.get("dev", "")) != ""
		if not player and ((x.has("hp") and int(x.hp) <= 0 and not clings(net, id)) or types.all(func(y): return int(Monsters.after_defences(Monsters.now(net, x), 10, y)[0]) <= 0 and Monsters.absorbed(Monsters.of(x), 10, y) <= 0)):
			continue
		var far: int = TP.gap(tk, x) * sq
		if far > feet + (10 if player else 0):
			continue
		var shut: bool = TP.walled(walls, tk, x, true)
		out.append({"id": id, "dev": str(e.get("dev", "")), "name": Reminders.short_name(str(e.get("name", "?"))), "far": far, "on": far <= feet and not shut and (player or not choice)}.merged({"shut": true} if shut else {}))
	out.sort_custom(func(a, b): return a.far < b.far if a.far != b.far else str(a.name) < str(b.name))
	return out

# A swallow that asks for no save (2014's toad, frog, behir: a bite that hits whom it holds; 2024's toad and frog): the
# DM says when.
static func _gulps(net, e: Dictionary, st: Dictionary, t: String, out: Array) -> void:
	var MonsterSaves = load("res://core/monster_saves.gd")
	for a in _acts(st):
		var h := TurnHarm.lasting(a)
		if not str(h.get("tie", "")) in ["Swallowed", "Engulfed"] or not MonsterSaves.read(a).is_empty():
			continue
		var held := []
		for x in net.fight.get("list", []):
			if Reminders.grips(net, x).any(func(q): return str(q.by_id) == str(e.id)):
				held.append({"id": str(x.id), "name": Reminders.short_name(str(x.get("name", "?")))})
		if held.size():
			out.append({"k": "%s|gulp|%s" % [t, str(e.id)], "kind": "gulp", "at": "start", "id": str(e.id), "h": h, "list": held, "lead": str(a.get("name", "")).get_slice(" (", 0),
				"text": "it can swallow whom it holds: Blinded and Restrained inside it. Tap when it happens.", "short": ""})

# 2024's Sleep (SRD 5.2, page 163): Incapacitated "until the end of its next turn, at which point it must repeat the save. If
# the target fails the second save, the target has the Unconscious condition for the duration." Put on during its own
# turn, that turn isn't its next one.
static func _nap(net, e: Dictionary, t: String, out: Array) -> void:
	_again(net, e, t, out)
	var k := "%s|nap|%s" % [t, str(e.id)]
	var it: Dictionary = Fight._cond_of(e, "Incapacitated")
	var c: Dictionary = Fight.asleep(e).merged({"sec": it.get("sec", false) == true, "seen": it.get("seen", false) == true})  # (Hideous Laughter's may be the one shown)
	var said := str(c.get("again", ""))
	var m := RegEx.create_from_string("^(\\w+) save, DC (\\d+)").search(said)
	var due: bool = m != null and Fight.sleeps_on(e, "Unconscious") and not str(c.get("since", "")) in [t, net._turn_key()]
	if due or net.dids().has(k):
		out.append({"k": k, "kind": "nap", "at": "end", "id": str(e.id), "c": c, "ab": m.get_string(1).to_lower() if m != null else "wis", "dc": int(m.get_string(2)) if m != null else 0, "heavy": said.contains("disadvantage"),
			"lead": "Sleep", "text": "a %s, or it's Unconscious as its turn ends." % said, "short": ""})

# What else it saves against again as each of its turns ends, a line each: "At the end of each of its turns, the target
# repeats the save, ending the spell on itself on a success" (Hold Person, Blindness/Deafness, Slow, a rogue's poison, a
# 2024 Berserker's Intimidating Presence…). The same effect's conditions are one line and one save, used on it twice too;
# another caster's is its own. Put on just after its own turn ended, its next one is still to come; during it, that end
# counts. then: a medusa's gaze, saved against once more "at the end of its next turn", or it's Petrified.
static func _again(net, e: Dictionary, t: String, out: Array) -> void:
	var now: String = net._turn_key()
	var pre := "%s|nap|%s|" % [t, str(e.id)]
	var rows := {}
	for c in e.get("conds", []):
		for h in Fight.holds_of(e, str(c.n)):
			var said := str(h.get("again", ""))
			var m := RegEx.create_from_string("^(\\w+) save, DC (\\d+)").search(said)
			if m == null or (str(c.n) == "Incapacitated" and h.get("wake", false) == true):  # (2024's Sleep: _nap)
				continue
			var then := U.dg(h, "then")
			var since := str(h.get("since", ""))
			var c3 := Fight.three(said)  # Flesh to Stone, Contagion: each of its turns, from this one's end on
			if (t != now and since == now) or (then.size() and c3.is_empty() and since == t):
				continue
			var of := cause(net, h)
			# (With no name for it, by its hit: a gaze's save isn't the one against a poison of the same DC.)
			var one: String = "%s|%s" % [of.dev, of.n] if of.n != "" else str(h.get("uid", U.dg(h, "src").get("id", "")))
			if c3.size():
				one += "|" + str(h.get("uid", ""))  # (each casting has its own count)
			var k := pre + ("%s|%s" % [c3.get("save", said), one]).md5_text().left(12)
			if not rows.has(k):
				rows[k] = {"k": k, "kind": "nap", "at": "end", "id": str(e.id), "l": [], "of": of, "then": then, "ab": m.get_string(1).to_lower(), "dc": int(m.get_string(2)), "heavy": said.contains("disadvantage"), "said": said, "three": c3, "short": ""}
			rows[k].l.append(h.merged({"n": str(c.n), "sec": c.get("sec", false) == true, "seen": c.get("seen", false) == true}))
	for r in rows.values():
		var on := names_of(r.l)
		r["lead"] = r.of.n if r.of.n != "" else on
		r["text"] = "a %s, or it's %s." % [r.said, _list(r.then.get("conds", []))] if r.then.size() else ("a %s, or it stays %s." % [r.said, on] if r.of.n != "" else "a %s, ends it." % r.said)
		if r.of.n != "" and Lasting.wild(r.l) != "" and t == now:  # (its d10 is on the screen as well: this one's for the turn's end)
			r.text = "a %s, as its turn ends, or it stays %s." % [r.said, on]
		if r.three.size():
			r.text = "a %s. %d made, %d failed so far: three made end it; three failed, %s." % [r.three.save, r.three.made, r.three.failed, "it's " + _list(r.then.conds) if r.then.size() else "%s stays" % on]
		out.append(r)
	# What a save has ended (or made worse) is on it no more: its line stays for the turn, with its Undo.
	var did: Dictionary = net.dids()
	for k in did:
		if str(k).begins_with(pre) and not rows.has(k):
			var n := U.dg(did[k], "nap")
			out.append({"k": k, "kind": "nap", "at": "end", "id": str(e.id), "l": U.ag(n, "l"), "of": {"n": "", "dev": ""}, "then": {}, "ab": "", "dc": 0, "heavy": false, "lead": str(n.get("lead", "Its save")), "text": "", "short": ""})

# The save a creature makes again as its last turn ended, or its turn now will, against that caster's spell: _again's row, with
# what came of it (did), {} for none. For the damage of a failed one (2014's Phantasmal Killer, Weird: ui/hit_card.gd).
static func again_of(net, id: String, spell: String, dev: String) -> Dictionary:
	var e := Fight.entry(net.fight, id)
	var out := []
	if spell != "" and not e.is_empty():
		_again(net, e, "%s/%d/%s" % [str(net.fight.get("id", "")), int(net.fight.get("round", 0)) - (0 if Fight.turn_come(net.fight, id) else 1), id], out)
	for r in out:
		var did := U.dg(net.dids(), str(r.k))
		if (r.of.n == spell and r.of.dev == dev) or U.ag(U.dg(did, "nap"), "l").any(func(h): return str(U.dg(h, "by").get("spell", "")) == spell and str(U.dg(h, "by").get("dev", "")) == dev):
			return r.merged({"did": did})
	return {}

# "Paralyzed", "Blinded and Deafened": each once, a Prone that came with them left out.
static func names_of(l: Array) -> String:
	var out := []
	for h in l:
		if not str(h.n) in out and (str(h.n) != "Prone" or l.all(func(x): return str(x.n) == "Prone")):
			out.append(str(h.n))
	return _list(out)

static func _list(l: Array) -> String:
	return " and ".join(l.map(func(c): return str(c)))

# The line in History of the hit that put it on: {e: the line or {}, part: "Poison" for what went with the hit (a rogue's
# Cunning Strike, a monk's Stunning Strike: core/after_hit.gd MARK), else ""}.
static func hit_of(net, uid: String) -> Dictionary:
	var e: Dictionary = net.log_entry(uid) if uid != "" else {}
	if e.is_empty() and uid.length() > 1:
		var p = AfterHit.MARK.find_key(uid.right(1))
		if p != null:
			e = net.log_entry(uid.left(-1))
			if not e.is_empty():
				return {"e": e, "part": str(p)}
	return {"e": e, "part": ""}

# Whether that hit counts no more: called a miss, saved against or undone on its card, or only this part of it was.
static func hit_off(net, uid: String) -> bool:
	var hit := hit_of(net, uid)
	var e: Dictionary = hit.e
	return ["saved", "undone", "miss"].any(func(k): return e.get(k, false) == true) or (hit.part != "" and e.get("after_on") is Array and not hit.part in e.after_on)

# What put it on: {n: "Hold Person" ("" when nobody knows), dev: whose, magic, ed} (ui/hit_card.gd _cond_apply "of").
static func cause(net, h: Dictionary) -> Dictionary:
	var by := U.dg(h, "by")
	var hit := hit_of(net, str(h.get("uid", "")))
	var e: Dictionary = hit.e
	var of := _of(net, h)
	if hit.part != "":
		of = {"n": str(AfterHit.WORDS.get(hit.part, hit.part)), "ed": str(of.get("ed", ""))}
	return {"n": str(of.get("n", by.get("spell", ""))), "dev": str(by.get("dev", e.get("by_dev", of.get("dev", "")))), "magic": of.get("magic", str(by.get("spell", "")) != "") == true, "ed": str(of.get("ed", ""))}
