# Opportunity attacks: whose reach a creature leaves by its own move, and the question to them (the user's pick A,
# 2026-12-11: mockups/shots/app/opp-attack-options.jpg). One place for both maps: the wide one (ui/map_view.gd _opp_check,
# _opp_send) and the upright phone's (ui/table_map.gd _move_to), which had none of it: a walk away from a goblin there
# asked nobody (the audit for repeated code, 2026-12-26). The card is ui/opp_card.gd, the message table_net's "opp_ask".
extends RefCounted

const Fight := preload("res://core/fight.gd")
const Monsters := preload("res://core/monsters.gd")
const MP := preload("res://core/map_photo.gd")
const Reminders := preload("res://core/reminders.gd")
const Walls := preload("res://core/walls.gd")
const Steed := preload("res://core/steed.gd")

const WAIT_MS := 90000  # an answer this late isn't waited for

static func _conds(net, id: String) -> Array:
	return load("res://ui/dm_card.gd")._fight_conds(net, id)

static func _span(tk: Dictionary) -> int:
	return Monsters.squares(Monsters.token_size(tk))

static func is_monster(tk: Dictionary) -> bool:
	return str(tk.get("art", "")) != "" and not tk.get("me", false) and str(tk.get("owner", "")) == "" and not tk.has("of")  # of: a player's (a steed)

# My token goes by a walk of its own on this turn (or one I readied): not a teleport, not after a Disengage: my steed's while
# I ride it, as it's the steed that moves (core/steed.gd).
static func my_walk(net) -> bool:
	return (net.jump_now().is_empty() if net.is_my_turn() else net.jump_now().get("walk", false)) \
		and not (Steed.act(net.my_turn()) == "Disengage" if Steed.riding(net.ch) else load("res://core/bonus.gd").did(net.my_turn().get("did", []), "Disengage"))

# The steed under me as this is asked of my own token, {} afoot (or with no token of its own).
static func mount(net, tk: Dictionary) -> Dictionary:
	if net == null or tk.has("of") or not (tk.get("me", false) or str(tk.get("owner", "")) == str(net.my_id())) or not Steed.riding(net.ch):
		return {}
	return net.table_token(str(Steed.of(net.ch).get("id", "")))

# Flyby ("when it flies out of an enemy's reach": not while it's Prone) and 2024's Agile: no opportunity attack.
# me: this device's own token.
static func slips_by(net, tk: Dictionary, me: bool) -> bool:
	if me and not mount(net, tk).is_empty():
		return false  # the steed's own steps: none of its kinds has either
	var st := Monsters.of(tk)
	var down: bool = net != null and net.in_fight() and "Prone" in _conds(net, str(tk.get("id", "")))
	if me:  # a druid as an owl: the shape's own (a shape keeps the beast's traits, both years)
		var Play = load("res://core/play.gd")
		var sh: Dictionary = Play.shape(net.ch) if net != null else {}
		st = Monsters.stats(str(sh.get("key", "")), "2024" if Play.shape_rules(net.ch) == "2024" else "2014") if not sh.is_empty() else {}
		down = down or (net != null and Play.has_condition(net.ch, "Prone"))
	return Monsters.has_trait(st, "Agile") or (Monsters.has_trait(st, "Flyby") and not down)

# A reaction already spent: marked in the fight (core/table_net.gd "reacted", for every device), a
# monster's by the DM's card or heard here first (used: its id → the round), a player's by their own device
# (use_reaction: the turn strip's Reaction tile, an opportunity attack, a reaction to a hit). It's back at its own turn.
static func reacted(net, o: Dictionary, used := {}) -> bool:
	var id := str(o.get("id", ""))
	var fe: Dictionary = Fight.entry(net.fight, id)
	if fe.get("reacted", false) == true or Fight.cant_yet(fe):  # cant_yet: surprised (2014), no reaction yet
		return true
	return is_monster(o) and str(used.get(id, "-")) == str(net.fight.get("round", ""))

# The feet one of a stat block's melee attacks reaches ("reach 10 ft."), 5 when it doesn't say.
static func arm(a: Dictionary) -> int:
	var m := RegEx.create_from_string("reach (\\d+) ft").search(str(a.get("desc", "")))
	return int(m.get_string(1)) if m != null else 5

# How far it reaches, in squares of `feet`: a monster's longest melee attack ("reach 10 ft."); a player's
# longest melee weapon on their sheet as this device has it (a glaive's Reach: 10 ft.), else 5 ft.
static func reach(net, o: Dictionary, feet: int) -> int:
	var ft := 5
	if is_monster(o):
		for a in Monsters.of(o).get("actions", []):
			if str(a.get("desc", "")).begins_with("Melee"):
				ft = maxi(ft, arm(a))
	else:
		var sh: Dictionary = net.sheet_for(str(o.get("owner", ""))) if net != null and str(o.get("owner", "")) != "" else {}
		if not sh.is_empty():
			var TP = load("res://ui/target_pick.gd")
			for a in load("res://core/engine.gd").compute(sh).get("attacks", []):
				if str(a.get("kind", "")) != "spell":
					ft = maxi(ft, TP.arm(a))  # a bow's 80 ft. isn't a reach
	return maxi(1, ft / maxi(1, feet))

# Another's steed (Find Steed) that nobody rides: a creature with a reaction of its own. A ridden one stands on its rider's
# square, and has "only three action options". reacts: its player's app can answer for it (core/table_net.gd summon_put).
# me: this device's id, whose own token may say only that it's mine.
static func loose(toks: Array, o: Dictionary, me := "") -> bool:
	return o.get("steed", false) == true and o.get("reacts", false) == true \
		and not toks.any(func(x): return x is Dictionary and str(o.get("of", "")) == (me if x.get("me", false) == true and me != "" else str(x.get("owner", ""))) and x.get("c") == o.get("c") and x.get("r") == o.get("r"))

# Whether o sees what leaves its reach with its eyes Blinded, or sees one that's Invisible: blindsight that goes that far
# does both (the owner, 2027-01-01: it counts as seeing in both years), truesight only the second.
static func _senses(net, o: Dictionary, feet: int, blinded: bool) -> bool:
	var eyes: Dictionary = load("res://ui/dm_card.gd")._eyes(net, o)
	if not eyes.has("blindsight") and not eyes.has("truesight"):
		return false
	return load("res://core/sight.gd").sees_unseen(eyes, reach(net, o, feet) * feet, blinded)

# Who may make one on this token now, wherever it goes: their places in rec.tokens. The question (leaving) and the wide
# maps' stripes (ui/map_view.gd risk_zones, which had an older list: a stunned ogre's reach was striped; 2026-12-26)
# both go by it. how: as leaving's; the one asking hides those the player doesn't see. stripes: it's for those, drawn again and
# again: without who would only sense it (_senses). They'd show a player which monsters can, and on the DM's map it works out
# a sheet for each player at every redraw (a review, 2027-01-01). The question keeps the rule.
static func able(net, rec: Dictionary, tk: Dictionary, how := {}) -> Array:
	# 2014: only a hostile creature leaving draws one (SRD 5.1), so not an NPC the DM marked Friendly or
	# Indifferent; 2024: any creature (SRD 5.2). (Codex's SRD check, 2026-12-17.)
	if str(tk.get("npc", "")) != "" and Monsters.table_year() != "2024":
		var npc: Dictionary = load("res://core/map_prep.gd").npc(rec, str(tk.npc))
		if not npc.is_empty() and str(npc.get("mood", "indifferent")) != "hostile":
			return []
	# Both years: "a creature that you can see": not an invisible one leaving, nor from a blinded one (_senses: but for
	# blindsight).
	# 2024's hidden is Invisible too, but one whose passive Perception finds them sees them: judged one by one below.
	var id := str(tk.get("id", ""))
	var hidden: bool = how.get("mine", false) and load("res://core/hide.gd").only(net.ch)
	var ridden: bool = how.get("mine", false) and not mount(net, tk).is_empty()  # the steed is what they see
	var unseen: bool = "Invisible" in _conds(net, id) and not hidden and not ridden
	if load("res://ui/fx/map_shade.gd").veiled(tk):
		return []
	if slips_by(net, tk, how.get("mine", false) or tk.get("me", false)):
		return []
	var used: Dictionary = how.get("used", {})
	var hid: int = how.get("hid", 0)
	var away: Dictionary = net.elsewhere_ids(id)  # in another room's fight: no reach across
	# Whoever it holds comes along: they never leave each other's reach (Let go first, to walk off alone).
	var held: Array = Reminders.holds(net, Fight.entry(net.fight, id)).map(func(h): return str(h.id))
	var out := []
	var toks: Array = rec.get("tokens", [])
	for k in toks.size():
		var o: Dictionary = toks[k]
		var oid := str(o.get("id", ""))
		if (how.get("mine", false) and not is_monster(o)) or (how.get("mon", false) and is_monster(o)):
			continue
		if oid in held or oid == id or (net.role == "host" and not net.present(o)):
			continue
		if hid > 0 and not ridden and is_monster(o) and load("res://core/hide.gd").from(hid, o, _conds(net, oid)):
			continue  # hidden from this one (both years)
		if (o.has("of") and not (how.get("mon", false) and loose(toks, o, net.my_id()))) or (o.has("hp") and int(o.hp) <= 0) or reacted(net, o, used) or away.has(oid) or (how.has("down") and how.down.call(o) != ""):
			continue
		var oc := _conds(net, oid)
		# (Turned, 2014: "it also can't take reactions"; Incapacitated: none either; 2024's Staggering Blow and Open Hand.)
		if oc.any(func(c): return c == "Turned" or c in load("res://core/play.gd").INCAPACITATING) or Fight.no_opp(Fight.entry(net.fight, oid)):
			continue
		if (unseen or "Blinded" in oc) and (how.get("stripes", false) or not _senses(net, o, MP.feet(rec), "Blinded" in oc)):
			continue
		out.append(k)
	return out

# Both years, "a creature that you can see": whether o doesn't see tk as it leaves from there, for the map's light
# (core/sight.gd). On the DM's device only: for a player's walk the DM's screen answers for the monster (ui/opp_card.gd
# _rows), and the stripes go by able alone, so neither shows a player which monsters see in the dark.
static func in_dark(net, rec: Dictionary, o: Dictionary, tk: Dictionary, at: Vector2i) -> bool:
	var Sight = load("res://core/sight.gd")
	if not Sight.on(net):
		return false
	var there: Dictionary = tk.merged({"c": at.x, "r": at.y}, true)
	var toks: Array = rec.get("tokens", []).map(func(x): return there if str(x.get("id", "")) == str(tk.get("id", "")) else x)
	return Sight.between(rec, toks, o, there, load("res://ui/dm_card.gd")._eyes(net, o), {}, load("res://ui/target_pick.gd").gap(o, there) * MP.feet(rec), net.fight, true).no_see != ""

# Every enemy whose reach it leaves at the earliest step: {stop: {s, at (the last square in reach), foes: [{foe, dev}]}
# (two goblins either side: both are asked) or {}, quiet: [{s, foe, dev}], the ones it left before that without this
# player seeing them}. s counts the steps from was. Whether it's a move that asks at all is the caller's: my_walk, or the
# DM's monster on its turn. rec: the map. how:
#   mine: this device's own token walks, a monster's reach counts. mon: the DM's monster does, the players' count.
#   steps: the walk's own squares after was, else straight, diagonal first.   done: ids of those who let it go from there.
#   hides: Callable(k) -> bool, whether this player doesn't see token k.      used: as reacted.
#   ground: Callable() -> its footing (core/footing.gd), for Forceful Blow's free feet.   hid: its Stealth total, hidden.
#   down: Callable(o) -> String, "" while that player is up (ui/map_view.gd _player_down).
static func leaving(net, rec: Dictionary, tk: Dictionary, was: Vector2i, to: Vector2i, how := {}) -> Dictionary:
	var out := {"stop": {}, "quiet": []}
	var mine: bool = how.get("mine", false)
	var mon: bool = how.get("mon", false)
	var steps: Array = how.get("steps", [])
	var path := [was]  # its steps, diagonal first (as a walk counts them)
	path.append_array(steps)
	var at := was
	while steps.is_empty() and at != to:
		at += Vector2i(signi(to.x - at.x), signi(to.y - at.y))
		path.append(at)
	var n := _span(mount(net, tk)) if mine and not mount(net, tk).is_empty() else _span(tk)
	# Forceful Blow's free feet: what it leaves within them isn't asked; the rest of the same drag is.
	var free := 0
	if mine and net.free_walk():
		var ft: int = net.free_walk_ft()
		var ground: Dictionary = how.ground.call() if how.has("ground") else {}
		while free + 1 < path.size() and ft > 0:
			free += 1
			ft -= maxi(1, int(net.grid_feet())) * int(net.step_cost(path[free], Walls.nogo_hits(ground.get("rough", {}), path[free], n)))
	var walls: Array = Walls.sight_walls(rec, "aim")  # (a wall spell stops it too)
	var feet: int = MP.feet(rec)
	var best := {}
	var done: Array = how.get("done", [])
	var toks: Array = rec.get("tokens", [])
	for k in able(net, rec, tk, how):
		var o: Dictionary = toks[k]
		if done.has(str(o.get("id", ""))):
			continue  # let go (or attacked) as it left from this very square: on it goes
		# A player's token with no phone (the game, 2026-12-11: the DM dragged, nothing was asked):
		# still in reach; asked out loud (the caller).
		var dev: String = net.dm_device() if mine else str(o.get("owner", o.get("of", "")))
		var orect := Rect2i(int(o.c), int(o.r), _span(o), _span(o))
		var far := reach(net, o, feet)
		var unseen: bool = mine and how.has("hides") and how.hides.call(k)
		for s in range(1 + free, path.size()):
			if best.has("s") and s > int(best.s):
				break
			if Walls.in_reach(walls, Rect2i(path[s - 1], Vector2i(n, n)), orect, far) and not Walls.in_reach(walls, Rect2i(path[s], Vector2i(n, n)), orect, far):
				if mon and in_dark(net, rec, o, tk, path[s - 1]):
					continue  # that player doesn't see it leave
				if unseen:
					out.quiet.append({"s": s, "foe": o, "dev": dev, "at": path[s - 1]})
				elif best.has("s") and s == int(best.s):
					best.foes.append({"foe": o, "dev": dev, "at": path[s - 1]})
				else:
					best = {"s": s, "at": path[s - 1], "foes": [{"foe": o, "dev": dev, "at": path[s - 1]}]}
				break
	if best.has("s"):  # stopped before it left that one's: asked when they go on
		out.quiet = out.quiet.filter(func(x): return int(x.s) < int(best.s))
	out.stop = best
	return out

# The question to one of them (f: leaving's {foe, dev}): its id, for the answer; "" when their device isn't here.
# quiet: a foe the mover doesn't see: only the DM is asked, and nothing says so to the player.
static func ask(net, tk: Dictionary, f: Dictionary, quiet := false) -> String:
	if str(f.dev) == "" or not net.device_here(str(f.dev)):
		return ""
	var o: Dictionary = f.foe
	var id := "opp%d-%s" % [Time.get_ticks_msec(), str(o.get("id", ""))]
	var who := {"mover": str(tk.get("name", "?")), "mover_id": str(tk.get("id", "")), "mover_art": str(tk.get("art", ""))}
	var under := mount(net, tk)
	if not under.is_empty():  # on a steed: 2014's attacker picks one of the two, 2024's has the steed only (Steed.opp_who)
		var its := {"steed": "%s's steed" % who.mover, "steed_id": str(under.get("id", "")), "steed_art": str(under.get("art", ""))}
		who = who.merged(its) if Steed.opp_who(net.ch) == "either" else {"mover": its.steed, "mover_id": its.steed_id, "mover_art": its.steed_art}
	net.opp_ask(str(f.dev), who.merged({"id": id,
		"foe": str(o.get("name", "?")), "foe_id": str(o.get("id", "")), "foe_art": str(o.get("art", ""))}).merged({"at": [f.at.x, f.at.y]} if f.has("at") else {}).merged({"quiet": true} if quiet else {}))
	return id

# ---------- the upright phone's own move: no map to keep the wait, so the table does (net.opp_walk) ----------
# {mover_id, at (the square), key (the turn), foes: [ids let go there], asks: {question's id: {foe_id, foe}}, ms}

# Those my token may leave now from this square: they were asked there already.
static func let_go(net, tk: Dictionary, was: Vector2i) -> Array:
	var w: Dictionary = net.opp_walk
	return w.foes if str(w.get("mover_id", "")) == str(tk.get("id", "")) and w.get("at") == was and str(w.get("key", "")) == net._turn_key() else []

# Whether an answer is still to come: the next move waits for it. None in time: on it goes, not asked there again.
static func waits(net) -> bool:
	var w: Dictionary = net.opp_walk
	if w.get("asks", {}).is_empty() or str(w.key) != net._turn_key():
		return false
	if Time.get_ticks_msec() - int(w.ms) < WAIT_MS:
		return true
	w.foes.append_array(w.asks.values().map(func(x): return str(x.foe_id)))
	w.asks = {}
	return false

# My token stopped at the edge of their reach (stop: leaving's): the DM is asked, and the table's line says so.
static func stopped(net, tk: Dictionary, stop: Dictionary) -> void:
	var w := {"mover_id": str(tk.get("id", "")), "at": stop.at, "key": net._turn_key(), "foes": [], "asks": {}, "ms": Time.get_ticks_msec()}
	for f in stop.foes:
		var id := ask(net, tk, f)
		if id == "":
			w.foes.append(str(f.foe.get("id", "")))  # nobody there to answer: asked out loud
		else:
			w.asks[id] = {"foe_id": str(f.foe.get("id", "")), "foe": str(f.foe.get("name", "?"))}
	net.opp_walk = w
	var who := Reminders.names(stop.foes.map(func(f): return {"name": str(f.foe.get("name", "?"))}))
	if w.asks.is_empty():
		net.say("turn", "You're leaving %s's reach (an opportunity attack?). The DM's device is away: ask out loud, then move on." % who, 8.0)
	else:
		net.say("turn", "You're leaving %s's reach: the DM may make an opportunity attack. Waiting…" % who, WAIT_MS / 1000.0, {"opp": true})

# Nothing to wait for any more, with the question still open (↺ Reset, or that turn is over): its line goes too.
static func over(net) -> void:
	if net.opp_walk.get("asks", {}).is_empty():
		return
	net.opp_walk = {}
	if net.alert.get("opp", false):
		net.dismiss()

# The DM's answer in words, to the one who moved. steed: the DM picked the steed under them (2014); 2024's is always at it.
static func said_me(net, foe: String, yes: bool, steed: bool) -> String:
	if not yes:
		return "%s lets you go." % foe
	return "%s makes an opportunity attack on %s." % [foe, "your steed" if steed or Steed.opp_who(net.ch) == "steed" else "you"]

# The DM's answer to one of them (core/table_net.gd "opp_said"); an answer to the wide map's question isn't in here.
static func heard(net, id: String, yes: bool, steed := false) -> void:
	var w: Dictionary = net.opp_walk
	if not w.get("asks", {}).has(id):
		return
	var x: Dictionary = w.asks[id]
	w.asks.erase(id)
	w.foes.append(str(x.foe_id))
	net.say("turn", said_me(net, str(x.foe), yes, steed) + (" Carry on." if w.asks.is_empty() else " Still waiting for the DM."), 4.0 if w.asks.is_empty() else WAIT_MS / 1000.0, {} if w.asks.is_empty() else {"opp": true})
