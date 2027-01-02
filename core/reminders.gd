# Reminders when a turn starts (the user, 2026-12-24: "a DM will forget a lot, there is a lot going on
# for that screen … on the map the token does a kind of Notify Ring Flash with a brief summary"; their
# picks: D for the DM, both for the players, mockups/shots/app/reminders-options-dm.jpg and -player.jpg).
# The words are all here: what matters on that creature's turn, the worst first, two at most. Shown by
# ui/turn_flash.gd (the ring on the token, the glow round a player's name: 5 seconds) and
# ui/turn_ui.gd (a line that stays all turn). Both years' free rules (SRD 5.1 and 5.2, Conditions).
# And the grapple the DM forgets: whoever holds a creature moved off without it (dragging, bring).
extends RefCounted

const Fight := preload("res://core/fight.gd")
const Play := preload("res://core/play.gd")
const Grapple := preload("res://core/grapple.gd")
const Gifts := preload("res://core/gifts.gd")
const Monsters := preload("res://core/monsters.gd")
const Walls := preload("res://core/walls.gd")
const Lasting := preload("res://core/lasting.gd")
const PREFS := "user://app.cfg"

const MOST := 2
# The conditions where it matters who caused them (the fight's "cond" op keeps it: src).
const FROM := ["Grappled", "Restrained", "Frightened", "Charmed"]

# This device's switch: the DM's in the map's View menu, a player's in Settings.
static func on() -> bool:
	var cf := ConfigFile.new()
	cf.load(PREFS)
	return str(cf.get_value("app", "turn_reminders", "on")) != "off"

static func set_on(yes: bool) -> void:
	var cf := ConfigFile.new()
	cf.load(PREFS)
	cf.set_value("app", "turn_reminders", "on" if yes else "off")
	cf.save(PREFS)

# ---------- who did it ----------

# The fight entry of the player at this device: its id, or "".
static func id_of_dev(net, dev: String) -> String:
	if dev != "" and net != null and net.fight is Dictionary:
		for x in net.fight.get("list", []):
			if str(x.get("dev", "")) == dev:
				return str(x.get("id", ""))
	return ""

# Who put this condition on it, as {id, name, spell}: the player whose grapple holds it (the history), who
# the DM or the save said (src), or the caster whose concentration holds it (by_spell). {} when nobody knows.
# hide: the ids this screen doesn't show (a monster in the dark): "something", never its name.
static func by(net, e: Dictionary, cond: String, hide := {}) -> Dictionary:
	var id := ""
	var spell := ""
	if cond == "Grappled":
		id = str(grip(net, e).get("by_id", ""))
	var src: Dictionary = e.src if e.get("src") is Dictionary else {}
	if id == "" and src.get(cond) is Dictionary:
		id = str(src[cond].get("id", ""))
	var bs: Dictionary = e.by_spell if e.get("by_spell") is Dictionary else {}
	if bs.get(cond) is Dictionary:
		spell = str(bs[cond].get("spell", ""))
		if id == "":
			id = id_of_dev(net, str(bs[cond].get("dev", "")))
	var who: Dictionary = Fight.entry(net.fight, id) if id != "" else {}
	if who.is_empty() or id == str(e.get("id", "")):
		return {"id": "", "name": "", "spell": spell} if spell != "" else {}
	return {"id": id, "name": "something" if hide.has(id) else short_name(str(who.get("name", "?"))), "spell": spell}

# Who charmed or frightened it, {id, name}: {} when the app doesn't know, or they're immune to it (an aura, Heroism).
static func from_whom(net, e: Dictionary, cond: String, hide := {}) -> Dictionary:
	if e.is_empty() or Fight._cond_of(e, cond).is_empty() or (str(e.get("dev", "")) == net.my_id() and Play.immune_to(net.ch, cond) != ""):
		return {}
	var b := by(net, e, cond, hide)
	return b if str(b.get("id", "")) != "" else {}

# Frightened (both years): "can't willingly move closer" to the one feared. The words when its own walk from was
# brought it nearer, "" else: said, not refused. unseen: whether this device mustn't name that token.
static func fear_said(net, tk: Dictionary, was: Vector2i, me: bool, unseen: Callable) -> String:
	var f := from_whom(net, net.my_entry() if me else Fight.entry(net.fight, str(tk.get("id", ""))), "Frightened")
	var foe: Dictionary = net.table_token(str(f.get("id", "")))
	if foe.is_empty():
		return ""
	var gap: Callable = load("res://ui/target_pick.gd").gap
	if gap.call(tk, foe) >= gap.call(tk.merged({"c": was.x, "r": was.y}, true), foe):
		return ""
	return "%s Frightened of %s: %s can't willingly go closer." % ["You're" if me else str(tk.get("name", "It")) + " is",
		"something you can't see" if me and unseen.is_valid() and unseen.call(str(f.id)) else str(f.name), "you" if me else "it"]

# Whose grapple holds it: {by_id, gap: how far apart they may be, log: the history line of a player's grapple,
# "" for one the DM or a failed save put on}, or {}. (Not a spell's: Bigby's hand holds, not its caster.)
static func grip(net, e: Dictionary) -> Dictionary:
	var l := grips(net, e)
	return l[0] if l.size() else {}

# …and everyone's, when two hold it (two crabs, a claw each). One that came with a hit has uid, and with: the
# conditions it brought ("restrained until this grapple ends").
static func grips(net, e: Dictionary) -> Array:
	if Fight._cond_of(e, "Grappled").is_empty():
		return []
	var out := {}
	for l in net.combat_log:
		if str(l.get("to_id", "")) == str(e.get("id", "-")) and Grapple.holding(l):
			out = {"by_id": id_of_dev(net, str(l.get("dev", ""))), "gap": maxi(1, int(l.get("gap", 1))), "log": str(l.get("id", ""))}
	var all := [out] if str(out.get("by_id", "")) != "" else []
	for h in Fight.holds_of(e, "Grappled"):
		var src = h.get("src")
		if not src is Dictionary or h.get("by") is Dictionary or str(src.get("id", "")) == "" or all.any(func(x): return str(x.by_id) == str(src.id)):
			continue
		var uid := str(h.get("uid", ""))
		all.append({"by_id": str(src.id), "gap": maxi(1, int(src.get("gap", 1))), "log": ""}.merged({"uid": uid, "with": e.conds.map(func(c): return str(c.n)).filter(func(n): return n != "Grappled" and Fight.holds_of(e, n).any(func(x): return str(x.get("uid", "")) == uid))} if uid != "" else {}))
	return all

# "Kenny (Bandit Captain)": Kenny.
static func short_name(n: String) -> String:
	return n.get_slice(" (", 0)

# Whom this one holds: [{id, name, light, by_id, by, gap, log}] (grip). light: two or more sizes smaller, so
# it costs no extra feet (both years; 2024 also a Tiny one).
static func holds(net, e: Dictionary, hide := {}) -> Array:
	var out := []
	for x in net.fight.get("list", []):
		var id := str(x.get("id", ""))
		var gs := grips(net, x).filter(func(q): return str(q.by_id) == str(e.get("id", "-")))
		if id == str(e.get("id", "")) or gs.is_empty():
			continue
		var Footing = load("res://core/footing.gd")
		var mine: int = Footing.rank(net, net.table_token(str(e.id))) if not net.table_token(str(e.id)).is_empty() else -1
		var its: int = Footing.rank(net, net.table_token(id)) if not net.table_token(id).is_empty() else -1
		var tiny: bool = its == 0 and year_of(net, e) == "2024"
		# 2024's Grappler, Fast Wrestler: "You don't have to spend extra movement to move a creature Grappled by
		# you if the creature is your size or smaller" (SRD 5.2).
		var fast: bool = mine >= 0 and its >= 0 and its <= mine and str(e.get("dev", "")) != "" and year_of(net, e) == "2024" and Gifts.grappler(net._rules_sheet(str(e.dev)))
		out.append({"id": id, "name": "something" if hide.has(id) else short_name(str(x.get("name", "?"))), "light": tiny or fast or (mine >= 0 and its >= 0 and mine - its >= 2),
			"by": short_name(str(e.get("name", "?")))}.merged(gs[0]))
	return out

# "Eri", "Eri and Holt".
static func names(hs: Array) -> String:
	return " and ".join(hs.map(func(h): return str(h.name)))

# Those it would drag along by going to that square: not the light ones, nor one still in its reach from there
# (round the creature it holds is a plain walk). at (-1, -1): anywhere.
static func drags(net, e: Dictionary, at := Vector2i(-1, -1), hide := {}) -> Array:
	if net == null or e.is_empty() or not net.in_fight():
		return []
	var TP = load("res://ui/target_pick.gd")
	return holds(net, e, hide).filter(func(h):
		if h.light:
			return false
		var a: Dictionary = net.table_token(str(e.id))
		var b: Dictionary = net.table_token(str(h.id))
		return at.x < 0 or not a.has("c") or not b.has("c") or TP.gap(a.merged({"c": at.x, "r": at.y}, true), b) > int(h.gap))

# What a square costs it, in squares. Crawling: 2 ("every foot of movement while crawling costs 1 extra foot",
# both years). Dragging someone along: 2014 halves the speed ("your speed is halved, unless the creature is
# two or more sizes smaller than you"), so twice as much; 2024 one more ("every foot of movement costs it 1
# extra foot unless you are Tiny or two or more sizes smaller"). at: see drags. rough: onto difficult terrain
# (core/footing.gd), one more, crawling too ("2 extra feet in Difficult Terrain", both years).
static func step_cost(net, e: Dictionary, crawl: bool, at := Vector2i(-1, -1), rough := false) -> int:
	var c := 1 + int(crawl) + int(rough)
	if drags(net, e, at).is_empty():
		return c
	return c + 1 if year_of(net, e) == "2024" else c * 2

# The rules it plays by: a player's sheet, a monster's stat block, else the table's.
static func year_of(net, e: Dictionary) -> String:
	if str(e.get("dev", "")) != "":
		return str(net._surprise_year(str(e.dev)))
	return str(net.table_token(str(e.get("id", ""))).get("ed", Monsters.table_year()))

# ---------- the words ----------

# What to remember on this one's turn: [{key: its icon, short (the ring), long (the line), tone}].
# me: the player's own screen ("you"). hide: see by().
static func of(net, e: Dictionary, me := false, hide := {}) -> Array:
	if net == null or e.is_empty() or not (net.fight is Dictionary):
		return []
	var y := year_of(net, e)
	var monster := str(e.get("dev", "")) == ""
	var its := "your" if me else ("its" if monster else "their")
	var it := "you" if me else ("it" if monster else "they")
	var cond := func(n: String) -> Dictionary: return Fight._cond_of(e, n)
	var left := func(n: String) -> String:
		var k := int(cond.call(n).get("left", -1))
		return "" if k <= 0 else " (%d round%s left)" % [k, "" if k == 1 else "s"]
	# The save it makes again as its turn ends, and what comes of it: 2024's Sleep and a medusa's gaze get worse.
	var again := func(n: String) -> String:
		var c: Dictionary = cond.call(n)
		if str(c.get("again", "")) == "":
			return ""
		var c3 := Fight.three(str(c.again))  # Flesh to Stone, Contagion
		if c3.size():
			return " A %s, as the turn ends: %d made, %d failed so far. Three made end it; three failed, %s." % [c3.save, c3.made, c3.failed,
				("%s %s" % ["you're" if me else ("it's" if monster else "they're"), " and ".join(c.then.get("conds", []))]) if c.get("then") is Dictionary else "it stays"]
		var worse: Array = c.then.get("conds", []) if c.get("then") is Dictionary else (["Unconscious"] if n == "Incapacitated" and c.get("wake", false) == true else [])
		return (" %s as the turn ends: failed, %s %s." % [c.again, "you're" if me else ("it's" if monster else "they're"), " and ".join(worse)]) if worse.size() else (" A %s, as the turn ends, ends it." % c.again)
	var soon := func(n: String) -> String:  # the ring's few words
		var c3 := Fight.three(str(cond.call(n).get("again", "")))
		if c3.size():
			return ". %s: %d made, %d failed" % [str(c3.save).get_slice(",", 0), c3.made, c3.failed]
		return left.call(n) if str(cond.call(n).get("again", "")) == "" else ". %s as the turn ends" % cond.call(n).again
	var out := []
	var put := func(key: String, short: String, long: String, tone := "warn"):
		out.append({"key": key, "short": short, "long": long, "tone": tone})
	# In a paladin's Aura of Courage or Devotion, or immune by something else (core/play.gd immune_to), the condition does
	# nothing for now.
	var calm := func(n: String) -> bool:
		var by_aura := str(Play.aura_no(net.ch, n)) if me and net.ch is Dictionary else ""
		if by_aura != "":
			if not cond.call(n).is_empty():
				put.call(n, "%s: not in %s" % [n, by_aura], "%s: it does nothing to you while you're in %s." % [n, by_aura])
			return true
		var no := str(Play.immune_to(net.ch, n)) if me and net.ch is Dictionary else ""
		if no != "" and not cond.call(n).is_empty():
			put.call(n, "%s: immune" % n, "%s: it does nothing to you, you're immune to it (%s)." % [n, no])
		return no != ""
	# The whole turn gone: nothing else matters.
	for n in ["Unconscious", "Petrified", "Paralyzed"] + (["Stunned"] if y != "2024" else []):
		var c: Dictionary = cond.call(n)
		if c.is_empty():
			continue
		if str(c.get("again", "")) != "":  # a rogue's Knock Out (core/cunning.gd)
			put.call(n, "%s: %s turn is lost. %s as it ends" % ["Knocked out" if c.get("wake", false) == true else n, its, c.again],
				"%s: %s can't move or act%s. A %s, as the turn ends, ends it%s." % ["Knocked out" if c.get("wake", false) == true else n, it, left.call(n), c.again, ", and so does any damage" if c.get("wake", false) == true else ""], "danger")
		elif c.get("wake", false) == true:
			put.call(n, "Asleep: damage wakes %s" % ("you" if me else ("it" if monster else "them")), "Asleep: %s turn is lost. Damage ends it%s, and so does an action to shake %s awake." % [its, left.call(n), "you" if me else ("it" if monster else "them")], "danger")
		else:
			put.call(n, "%s: %s turn is lost%s" % [n, its, left.call(n)], "%s: %s can't move or act%s." % [n, it, left.call(n)], "danger")
		return out
	# No actions, but it can still walk.
	var stop := ""
	for n in ["Stunned", "Incapacitated"]:
		var c: Dictionary = cond.call(n)
		if stop == "" and not c.is_empty():
			stop = n
			put.call(n, "%s: no actions%s" % [n, left.call(n) if str(c.get("again", "")) == "" else ". %s as it ends" % c.again], "%s: no actions, bonus actions or reactions%s.%s" % [n, left.call(n), " Damage ends it." if c.get("wake", false) == true else ""] + again.call(n), "danger")
	if stop == "" and Fight.mast_by(e, "Dazed").size():
		put.call("Dazed", "Dazed: move, or an action, or a bonus action", "Dazed: on this turn %s can only move, or take an action, or take a bonus action. One of the three." % it)
	var held := false
	if not cond.call("Grappled").is_empty():
		held = true
		var b := by(net, e, "Grappled", hide)
		var w := "Held by %s" % b.name if str(b.get("name", "")) != "" else "Grappled"
		put.call("Grappled", "%s: can't move" % w, "%s: %s can't move.%s" % [w, it, "" if stop != "" else " Escaping takes %s action." % its])
	if not cond.call("Restrained").is_empty():
		held = true
		var b := by(net, e, "Restrained", hide)
		var w := "Restrained" + ((" by %s" % (b.spell if str(b.get("spell", "")) != "" else b.name)) if not b.is_empty() else "")
		put.call("Restrained", "%s: can't move%s" % [w, soon.call("Restrained")], "%s: %s can't move, and %s attacks have disadvantage%s.%s" % [w, it, its, left.call("Restrained"), again.call("Restrained")])
	for n in Lasting.of(e.get("conds", [])):  # the Slow spell, a gold dragon's Weakening Breath
		if stop == "" or Lasting.no_react([n]) == "":
			var y24: bool = y == "2024" if n != Lasting.CONFUSED else load("res://core/turn_due.gd").wild_24(net, e)
			put.call(Lasting.icon(n), "%s: %s%s" % [n, Lasting.short(n, y24), soon.call(n)], "%s: %s%s%s" % [n, Lasting.rule(n, y24, me), left.call(n), again.call(n)])
	if not calm.call("Frightened") and not cond.call("Frightened").is_empty():
		var b := by(net, e, "Frightened", hide)
		var who := str(b.get("name", ""))
		var only: bool = cond.call("Frightened").get("only", false) == true  # a paladin's Abjure Foes (core/oath.gd)
		var one := " On its turn it does one of these: move, take an action, or take a bonus action. Damage ends it." if only else ""
		one += again.call("Frightened")  # a Berserker's Intimidating Presence
		if who != "":
			put.call("Frightened", ("Frightened of %s: move, or an action, or a bonus action%s" if only else "Frightened of %s: can't go closer%s") % [who, left.call("Frightened")], "Frightened of %s: %s can't move closer, and %s attacks and checks have disadvantage while %s in sight%s." % [who, it, its, "it's" if who == "something" else who + " is", left.call("Frightened")] + one)
		else:
			put.call("Frightened", ("Frightened: move, or an action, or a bonus action%s" if only else "Frightened: attacks at disadvantage%s") % left.call("Frightened"), "Frightened: %s can't move closer to what scares %s, and %s attacks and checks have disadvantage while it's in sight%s." % [it, "you" if me else ("it" if monster else "them"), its, left.call("Frightened")] + one)
	if not calm.call("Charmed") and not cond.call("Charmed").is_empty():
		var b := by(net, e, "Charmed", hide)
		var who := str(b.get("name", ""))
		if who != "":
			put.call("Charmed", "Charmed: can't attack %s%s" % [who, left.call("Charmed")], "Charmed by %s: %s can't attack %s, or aim anything harmful there%s.%s" % [who, it, "it" if who == "something" else who, left.call("Charmed"), again.call("Charmed")], "charm")
		else:
			put.call("Charmed", "Charmed: can't attack the charmer%s" % left.call("Charmed"), "Charmed: %s can't attack whoever charmed %s, or aim anything harmful there%s.%s" % [it, "you" if me else ("it" if monster else "them"), left.call("Charmed"), again.call("Charmed")], "charm")
	for n in ["Blinded", "Poisoned"]:
		if not cond.call(n).is_empty():
			put.call(n, "%s: attacks at disadvantage%s" % [n, soon.call(n)], (("Blinded: %s can't see, and %s attacks have disadvantage%s." % [it, its, left.call(n)]) if n == "Blinded" else ("Poisoned: disadvantage on %s attacks and ability checks%s." % [its, left.call(n)])) + again.call(n))  # (a rogue's Poison: core/cunning.gd)
	if not cond.call("Deafened").is_empty() and str(cond.call("Deafened").get("again", "")) != "":
		put.call("Deafened", "Deafened%s" % soon.call("Deafened"), "Deafened: %s can't hear%s.%s" % [it, left.call("Deafened"), again.call("Deafened")])
	if not cond.call("Prone").is_empty() and not held:
		put.call("Prone", "Prone: standing up takes half %s speed" % its, "Prone: standing up takes half %s speed, crawling costs double. Attacks from the ground have disadvantage." % its)
	if not cond.call("Turned").is_empty():
		var b := by(net, e, "Turned", hide)
		put.call("Turned", "Turned%s: it must run%s" % [(" by " + str(b.name)) if str(b.get("name", "")) != "" else "", left.call("Turned")],
			"Turned: it spends its turn getting as far away as it can, and can't come within 30 ft by choice. Only Dash, or getting free of what holds it (Dodge with nowhere to go); no reactions. Any damage ends it%s." % left.call("Turned"))
	if Fight.staggered(e).size():
		put.call("Stagger", "Staggered: %s next save is at disadvantage" % its, "Staggered: %s next saving throw has disadvantage, and no opportunity attacks." % its)
	if Fight.mast_by(e, "Sap").size():
		put.call("Sap", "Sapped: %s next attack is at disadvantage" % its, "Sapped: %s next attack roll has disadvantage." % its)
	if Fight.mast_by(e, "Baned").size():
		put.call("Baned", "Bane: 1d4 off %s attacks and saves" % its, "Bane: 1d4 comes off each of %s attack rolls and saves. The app takes it off what it rolls; with your own dice, roll it too." % its)
	# Who holds someone, last: "Don't forget Grapple".
	var heavy := holds(net, e, hide).filter(func(h): return not h.light)
	if heavy.size() and not held:
		var who := names(heavy)
		put.call("Grappled", "Holding %s: moving costs double" % who, "Holding %s: each foot costs one more to bring %s along." % [who, "them" if heavy.size() > 1 or heavy[0].name == "something" else heavy[0].name])
	return out.slice(0, MOST)

# ---------- dragged along ----------

# Grapples whose holder has moved out of reach of the one they hold: [{id, by_id, name, by, gap, log}].
# gap: how far apart they may be. log: the history line of a player's grapple, "" for one the DM put on.
static func dragging(net) -> Array:
	var out := []
	if net == null or not net.in_fight():
		return out
	var TP = load("res://ui/target_pick.gd")
	for x in net.fight.get("list", []):
		for g in grips(net, x):
			var a: Dictionary = net.table_token(str(g.by_id))
			var b: Dictionary = net.table_token(str(x.get("id", "")))
			if not a.has("c") or not b.has("c") or TP.gap(a, b) <= int(g.gap):
				continue
			out.append({"id": str(x.get("id", "")), "name": short_name(str(x.get("name", "?"))), "by": short_name(str(Fight.entry(net.fight, str(g.by_id)).get("name", "?")))}.merged(g))
	return out

# The free square beside the holder nearest to where the held one stands, or (-1, -1): on the map, no wall
# between, nobody on it (one that's down doesn't count).
static func beside(net, d: Dictionary) -> Vector2i:
	var a: Dictionary = net.table_token(str(d.by_id))
	var b: Dictionary = net.table_token(str(d.id))
	var rec: Dictionary = net.host_rec()
	if a.is_empty() or b.is_empty() or rec.is_empty():
		return Vector2i(-1, -1)
	var TP = load("res://ui/target_pick.gd")
	var g: Dictionary = rec.get("grid", {}) if rec.get("grid") is Dictionary else {}
	var walls: Array = Walls.of(rec)
	var na := Monsters.squares(Monsters.token_size(a))
	var nb := Monsters.squares(Monsters.token_size(b))
	var at := Vector2i(int(a.c), int(a.r))
	var was := Vector2i(int(b.c), int(b.r))
	var best := Vector2i(-1, -1)
	var near := INF
	for c in range(at.x - nb - int(d.gap) + 1, at.x + na + int(d.gap)):
		for r in range(at.y - nb - int(d.gap) + 1, at.y + na + int(d.gap)):
			var to: Dictionary = b.duplicate()
			to["c"] = c
			to["r"] = r
			if c < 0 or r < 0 or (int(g.get("across", 0)) > 0 and c + nb > int(g.across)) or (int(g.get("down", 0)) > 0 and r + nb > int(g.down)):
				continue
			var far: int = TP.gap(a, to)
			if TP._rect(a).intersects(TP._rect(to)) or far > int(d.gap):
				continue
			var way := Vector2(Vector2i(c, r) - was).length() + far * 0.01  # as near as may be: right beside, when it's the same walk
			if way >= near or TP.walled(walls, a, to):
				continue
			if net.table_tokens().any(func(x): return x is Dictionary and str(x.get("id", "")) != str(d.id) and x.has("c") \
				and not (TP._monster(x) and x.has("hp") and int(x.hp) <= 0) and TP._rect(x).intersects(TP._rect(to))):
				continue
			near = way
			best = Vector2i(c, r)
	return best

# "Bring along": the held one's token goes beside its holder, on every map. Where it stood, or (-1, -1)
# when there was no room.
static func bring(net, d: Dictionary) -> Vector2i:
	var to := beside(net, d)
	var tk: Dictionary = net.table_token(str(d.id))
	if to.x < 0 or tk.is_empty():
		return Vector2i(-1, -1)
	var was := Vector2i(int(tk.c), int(tk.r))
	load("res://ui/hit_card.gd")._put_token(net, tk, to.x, to.y)
	return was

# "Let go": the grapple is over (letting go takes no action, both years). The DM's screen, or the holder's own
# (the condition first: the table lets its holder take it off, core/table_net.gd "cond").
static func let_go(net, d: Dictionary) -> void:
	net.fight_op({"op": "cond", "id": str(d.id), "n": "Grappled", "on": false, "left": -1}.merged({"who": str(d.by_id)} if str(d.log) == "" else {}))
	if str(d.log) != "":
		net.log_put({"id": str(d.log), "ended": "%s let go" % str(d.by)})

# The DM's Undo of it: held again, as it was.
static func hold_again(net, d: Dictionary) -> void:
	if str(d.log) != "":
		net.log_put({"id": str(d.log), "ended": ""})
	for n in ["Grappled"] + d.get("with", []):
		net.fight_op({"op": "cond", "id": str(d.id), "n": n, "on": true, "left": -1, "who": str(d.by_id), "gap": int(d.gap)}.merged({"uid": d.uid} if d.has("uid") else {}))
