# A cleric's Channel Divinity (SRD section 3, 2026-12-24; the user's picks: mockups/shots/app/srd-3-options-*.jpg).
# Its counter could only be counted down. Three things, each an action for one use:
#   Turn Undead    each undead within 30 ft makes a WIS save. 2014: a failed one is turned for a minute or until
#     it takes damage, and one of a low CR is destroyed (Destroy Undead, from level 5). 2024: Frightened and
#     Incapacitated for a minute, "ends early … if it takes any damage, if you have the Incapacitated condition,
#     or if you die"; Sear Undead (5) adds as many d8 of radiant as the Wisdom modifier, once for all of them,
#     and "this damage doesn't end the turn effect".
#   Divine Spark   2024 only: another creature within 30 ft: 1d8 (2 at 7, 3 at 13, 4 at 18) + Wisdom, healed, or
#     radiant or necrotic damage with a CON save for half.
#   Preserve Life  the Life domain's: 5 × the cleric level, shared among creatures within 30 ft, each to no more
#     than half its hit point maximum. 2014: not undead or constructs. 2024: "Bloodied creatures", you too.
# A paladin's uses are in the same window (menu): their rules are core/oath.gd's.
# The window is ui/channel.gd. The saves are the DM's device's (ui/hit_card.gd turn_attack), as an area spell's.
# The cleric's phone lists only the undead the players know about (told); the DM's adds the others (records).
extends RefCounted

const U := preload("res://core/util.gd")
const Play := preload("res://core/play.gd")
const Rules := preload("res://core/engine.gd")
const Edition := preload("res://core/edition.gd")
const Effects := preload("res://core/effects.gd")
const Monsters := preload("res://core/monsters.gd")
const Hurt := preload("res://core/hurt.gd")
const TargetPick := preload("res://ui/target_pick.gd")
const Oath := preload("res://core/oath.gd")

const ClassPlay := preload("res://core/class_play.gd")

const NAME := "Channel Divinity"
const TURN := "Turn Undead"
const SPARK := "Divine Spark"
const LIFE := "Preserve Life"
const REACH := 30
const ROUNDS := 10  # a minute
const TURNED := "Turned"  # 2014's: no condition of the rules', so only a creature's, in the fight

static func level(ch: Dictionary) -> int:
	return Effects.class_level(ch, "Cleric")

static func is_name(n: String) -> bool:
	return n.strip_edges().begins_with(NAME) and not n.contains("(Paladin)")

# The cleric's counter ({} without one). A 2024 paladin's is its own, "Channel Divinity (Paladin)".
static func pool(ch: Dictionary) -> Dictionary:
	if level(ch) < 2:
		return {}
	for tr in Play.trackers(ch):
		if str(tr.kind) == "resource" and is_name(str(tr.name)) and int(tr.max) > 0:
			return tr
	return {}

static func left(ch: Dictionary) -> int:
	var tr := pool(ch)
	return maxi(0, int(tr.max) - int(tr.used)) if not tr.is_empty() else 0

static func has_life(ch: Dictionary) -> bool:
	return U.ag(ch, "features").any(func(f): return f is Dictionary and str(f.get("name", "")).contains(LIFE))

# What this cleric can do with a use, in the window's order.
static func options(ch: Dictionary) -> Array:
	if pool(ch).is_empty():
		return []
	return [TURN] + ([SPARK] if Edition.is_2024(ch) else []) + ([LIFE] if has_life(ch) else [])

# ---------- both classes' ----------

# Everything the window offers this character: the cleric's, then the paladin's.
static func menu(ch: Dictionary) -> Array:
	return options(ch) + Oath.options(ch)

# The counter a use of this comes from.
static func pool_of(ch: Dictionary, what: String) -> Dictionary:
	return ClassPlay.dread_pool(ch) if what == ClassPlay.DREAD else Oath.pool(ch, what) if what in Oath.ALL else pool(ch)

static func left_of(ch: Dictionary, what: String) -> int:
	var tr := pool_of(ch, what)
	return maxi(0, int(tr.max) - int(tr.used)) if not tr.is_empty() else 0

# What of the turn it takes (core/table_net.gd act_block's word): a cleric's are all actions.
static func turn_of(ch: Dictionary, what: String) -> String:
	if what == ClassPlay.DREAD:  # a barbarian's
		return "bonus" if Edition.is_2024(ch) else "action"
	return Oath.turn_of(ch, what) if what in Oath.ALL else "action"

# Uses left in all: a 2024 cleric and paladin has a counter for each.
static func left_all(ch: Dictionary) -> int:
	var by := {}
	for o in menu(ch):
		by[str(pool_of(ch, o).get("key", ""))] = left_of(ch, o)
	return by.values().reduce(func(a, b): return a + b, 0)

# What a counter's button opens the window at (its key), "" when it isn't one of these: 2014's Divine Sense too,
# whose uses are its own.
static func opens(ch: Dictionary, key: String) -> String:
	if key == "":
		return ""
	for o in menu(ch) + [Oath.SENSE]:
		if str(pool_of(ch, o).get("key", "")) == key:
			return o
	return ""

# "the DC equals the spell save DC from this class".
static func dc(ch: Dictionary, s := {}) -> int:
	var c: Dictionary = s if not s.is_empty() else Rules.compute(ch)
	for x in c.get("casting", []):
		if x is Dictionary and str(x.get("className", "")).begins_with("Cleric"):
			return int(x.dc)
	return 8 + int(c.get("profBonus", 2)) + int(c.abilities.wis.mod)

static func wis(ch: Dictionary) -> int:
	return int(Rules.compute(ch).abilities.wis.mod)

# ---------- Turn Undead ----------

# Sear Undead's dice (2024, level 5): "a number of d8s equal to your Wisdom modifier (minimum of 1d8)". "" without.
static func sear(ch: Dictionary) -> String:
	return "%dd8" % maxi(1, wis(ch)) if Edition.is_2024(ch) and level(ch) >= 5 else ""

# Destroy Undead's highest CR (2014), -1 for none.
static func destroys(lv: int) -> float:
	return 4.0 if lv >= 17 else (3.0 if lv >= 14 else (2.0 if lv >= 11 else (1.0 if lv >= 8 else (0.5 if lv >= 5 else -1.0))))

static func cr_word(cr: float) -> String:
	return {0.125: "1/8", 0.25: "1/4", 0.5: "1/2"}.get(cr, str(int(cr)))

static func is_undead(tk: Dictionary) -> bool:
	return str(Monsters.of(tk).get("type", "")).to_lower().contains("undead")

# What it turns: undead, and fiends with Turn the Unholy.
static func turns(tk: Dictionary, unholy := false) -> bool:
	return is_undead(tk) or (unholy and str(Monsters.of(tk).get("type", "")).to_lower().contains("fiend"))

const UNDEAD_WORDS := ["undead", "skeleton", "zombie", "ghoul", "ghast", "ghost", "vampire", "lich", "mummy", "wight", "wraith", "specter", "spectre",
	"revenant", "banshee", "wisp", "poltergeist", "corpse", "bones", "death"]
const FIEND_WORDS := ["fiend", "demon", "devil", "hell ?hound", "succubus", "incubus", "imps?\\b"]

# Whether the name a player reads on it says what it is: its stat block's whole name (Shadow), or a word for an
# undead. (A vampire on the map as "Baron Vane" isn't in the cleric's list, nor an Ogre Zombie as "Ogre": that
# would give it away.)
static func told(tk: Dictionary, unholy := false) -> bool:
	var nm := str(tk.get("name", "")).to_lower()
	var own := str(Monsters.of(tk).get("name", "")).to_lower().strip_edges()
	# (From a word's start: a vampire called "Dwight" isn't told by the "wight" in it, nor lichen by "lich". A lich may
	# have a number, or be a demilich or a dracolich.)
	return (own != "" and nm.contains(own)) or RegEx.create_from_string("\\b(?:%s|(?:demi|draco)?lich(?:es)?(?![a-z])|mummies)" % "|".join(UNDEAD_WORDS.filter(func(w): return w != "lich") + (FIEND_WORDS if unholy else []))).search(nm) != null

static func _up(tk: Dictionary) -> bool:
	return int(tk.get("hp", 1)) > 0

# The undead the cleric's own device may name: [{id, name, ft}], nearest first (ft -1: not both on the map).
# hides: whether the fog hides one here (ui/map_view.gd fog_hides_id).
static func undead(toks: Array, mine: Dictionary, feet: int, hides := Callable(), unholy := false) -> Array:
	var out := []
	for tk in toks:
		if tk is Dictionary and TargetPick._monster(tk) and str(tk.get("id", "")) != "" and _up(tk) and turns(tk, unholy) and told(tk, unholy) \
				and not (hides.is_valid() and hides.call(str(tk.id))):
			out.append({"id": str(tk.id), "name": str(tk.get("name", "?")), "ft": TargetPick.gap(mine, tk) * feet if not mine.is_empty() else -1})
	out.sort_custom(func(a, b): return a.ft < b.ft)
	return out

# What goes to the DM's device for one use: ids, those in it; out, those left out or listed too far away, so
# it doesn't add them. sear: Sear Undead's roll.
static func turn_message(ch: Dictionary, who: String, ids: Array, out: Array, sear_n := 0, rolls := []) -> Dictionary:
	return {"who": who, "attack": TURN, "to": "", "to_id": "", "dmg": 0, "type": "", "crit": false, "magic": true, "ed": Edition.of(ch), "nofx": true, "rolls": rolls,
		"turning": {"ids": ids, "out": out, "lv": level(ch), "dc": dc(ch), "sear": sear_n}}

# A 2014 paladin's Turn the Unholy, the same way. (lv 1: an older DM's app destroys nothing either.)
static func unholy_message(ch: Dictionary, who: String, ids: Array, out: Array) -> Dictionary:
	return turn_message(ch, who, ids, out).merged({"attack": Oath.UNHOLY, "turning": {"ids": ids, "out": out, "lv": 1, "dc": Oath.dc(ch), "sear": 0, "fiends": true}}, true)

# On the DM's device: that message as one attack record for each undead (ui/hit_card.gd player_attack). Those
# within 30 ft of the cleric's token the message doesn't name are in it too, as "unseen": what the players
# weren't told stays between the DM's device and the DM.
static func records(r: Dictionary, toks: Array, mine: Dictionary, feet: int) -> Array:
	var m: Dictionary = r.get("turning", {}) if r.get("turning") is Dictionary else {}
	var ids: Array = (m.get("ids", []) as Array).map(func(x): return str(x)).slice(0, 60) if m.get("ids") is Array else []
	var skip: Array = (m.get("out", []) as Array).map(func(x): return str(x)) if m.get("out") is Array else []
	var y24: bool = str(r.get("ed", "")) == "2024"
	var unholy: bool = m.get("fiends", false) == true
	var cr := destroys(clampi(int(U.num(m.get("lv"))), 1, 20)) if not y24 else -1.0
	var one := r.duplicate(true)
	for k in ["turning", "fx_wait", "seen", "defied"]:
		one.erase(k)
	one.merge({"save": true, "save_ab": "wis", "dc": clampi(int(U.num(m.get("dc"))), 1, 30), "half": false, "turns": true, "dmg": 0, "cond_left": ROUNDS, "cond_wake": true,
		"cond": ["Frightened", "Incapacitated"] if y24 else [TURNED]}, true)
	var burn := clampi(int(U.num(m.get("sear"))), 0, 200) if y24 else 0
	if burn > 0:
		one.merge({"dmg": burn, "type": "radiant"}, true)
	else:
		one.rolls = []
	var out := []
	for tk in toks:
		if not (tk is Dictionary) or not TargetPick._monster(tk) or not _up(tk):
			continue
		var id := str(tk.get("id", ""))
		var more: bool = not (id in ids) and not (id in skip) and not mine.is_empty() and turns(tk, unholy) and TargetPick.gap(mine, tk) * feet <= REACH
		if id == "" or not (id in ids or more):
			continue
		var x: Dictionary = one.duplicate(true).merged({"to": str(tk.get("name", "")), "to_id": id}, true)
		if more:
			x["unseen"] = true
			if told(tk, unholy):  # only the fog hid it from the cleric: its chip shows like the others'
				x["seen"] = true
		# 2014's Turn Defiance: the saves are made together, so a ghast that fails first still helps the ghouls.
		if str(Monsters.of(tk).get("name", "")).to_lower().contains("ghoul"):
			x["defied"] = load("res://core/save_edge.gd").ghast_by(toks, tk, feet)
		if cr >= 0.0 and float(Monsters.of(tk).get("cr", 99)) <= cr:
			x["destroy"] = "CR %s or lower" % cr_word(cr)
		out.append(x)
	return out

# ---------- Divine Spark ----------

static func spark(ch: Dictionary) -> String:
	var lv := level(ch)
	var w := wis(ch)
	return "%dd8%s" % [4 if lv >= 18 else (3 if lv >= 13 else (2 if lv >= 7 else 1)), U.signed(w) if w != 0 else ""]

# 2024's Supreme Healing (Life, 17): "with a spell or Channel Divinity, don't roll those dice for the healing;
# instead use the highest number possible for each die". Healing only.
static func supreme(ch: Dictionary) -> bool:
	return load("res://core/heal_to.gd").life(ch, 0).most

# A foe's: what the DM's device rolls the save for.
static func spark_message(ch: Dictionary, who: String, tg: Dictionary, n: int, type: String, rolls: Array) -> Dictionary:
	return {"who": who, "attack": SPARK, "to": str(tg.get("name", "")), "to_id": str(tg.get("id", "")), "dmg": maxi(0, n), "type": type, "crit": false,
		"save": true, "save_ab": "con", "dc": dc(ch), "half": true, "magic": true, "ed": Edition.of(ch), "rolls": rolls}

# ---------- Preserve Life ----------

static func points(ch: Dictionary) -> int:
	return 5 * level(ch)

# How far under half: [hit points up to half their maximum, 0 not Bloodied · 1 Bloodied · 2 Barely standing ·
# 3 at 0]. A player's device tells it to the table (core/table_net.gd _me_now): the cleric's doesn't know
# their hit points, and never shows these.
static func hurt(cur: int, most: int) -> Array:
	var bad: int = 3 if cur <= 0 else {Hurt.BARELY: 2, Hurt.BLOODIED: 1}.get(Hurt.word(cur, most), 0)
	return [maxi(0, most / 2 - maxi(0, cur)) if bad > 0 else 0, bad]

# (2014's Wild Shape: "you assume the beast's hit points", and a heal goes to them, so half is the beast's half.)
static func hurt_of(ch: Dictionary) -> Array:
	var h: Dictionary = Rules.compute(ch).hitPoints
	if Play.in_beast(ch):
		return hurt(int(h.temp), int(Play.shape(ch).get("temp", 0)))
	return hurt(int(h.current), int(h.max))

static func clean_hurt(x) -> Array:
	return [clampi(int(U.num(x[0])), 0, 999), clampi(int(U.num(x[1])), 0, 3)] if x is Array and x.size() == 2 else []

const BAD := ["not Bloodied", "Bloodied", "Barely standing", "at 0 HP"]

# Who it can go to, from HealTo.targets: [{tg, name, need, bad, say, why}], the worst hurt first; why: not now,
# in a few words ("" when it can). An enemy isn't in it (the DM's NPCs are): a list saying which of them is
# Bloodied isn't this player's to see. told_hurt: a player's device id → clean_hurt, {} when it hasn't said.
static func wounded(ch: Dictionary, targets: Array, told_hurt: Dictionary) -> Array:
	var y24 := Edition.is_2024(ch)
	var out := []
	for tg in targets:
		var h := []
		match str(tg.kind):
			"me":
				h = hurt(int(tg.hp), int(tg.hp_max))
			"player":
				h = clean_hurt(told_hurt.get(str(tg.id)))
			"token":
				if str(tg.tk.get("npc", "")) == "":
					continue
				var most := int(tg.tk.get("hp_max", Monsters.of(tg.tk).get("hp", 0)))
				h = hurt(int(tg.tk.get("hp", most)), most)
			_:
				continue
		var x := {"tg": tg, "name": str(tg.name), "need": int(h[0]) if h.size() else 0, "bad": int(h[1]) if h.size() else 0, "why": ""}
		x["say"] = BAD[x.bad]
		var ty := str(Monsters.of(tg.get("tk", {})).get("type", "")).to_lower() if str(tg.kind) == "token" else ""
		if str(tg.get("state", "")) == "dead" or (str(tg.kind) == "me" and Play.heal_blocked(ch) != ""):
			x.why = "dead"
		elif int(tg.get("ft", -1)) > REACH:
			x.why = "%d ft" % int(tg.ft)
		elif tg.get("away", false):
			x.why = "away"
		elif not y24 and (ty.begins_with("undead") or ty.begins_with("construct")):
			x.why = "no effect on it"
		elif h.is_empty():
			x.why = "their app is older"
		elif int(x.need) <= 0:
			x.why = BAD[0] if x.bad == 0 else "at half already"
		out.append(x)
	out.sort_custom(func(a, b): return a.bad > b.bad if a.bad != b.bad else a.need > b.need)
	return out

# n points over these needs: the worst hurt first, each to half.
static func share(n: int, needs: Array) -> Array:
	var out := []
	for x in needs:
		var g := clampi(n, 0, int(x))
		out.append(g)
		n -= g
	return out

# The same, one point at a time round the table.
static func even(n: int, needs: Array) -> Array:
	var out := needs.map(func(_x): return 0)
	var any := true
	while n > 0 and any:
		any = false
		for i in needs.size():
			if n > 0 and int(out[i]) < int(needs[i]):
				out[i] += 1
				n -= 1
				any = true
	return out

# One use gone; the counter's key.
static func spend(ch: Dictionary, what := "") -> String:
	var tr := pool_of(ch, what)
	if tr.is_empty() or int(tr.used) >= int(tr.max):
		return ""
	Play.set_used(ch, str(tr.key), int(tr.used) + 1)
	return str(tr.key)
