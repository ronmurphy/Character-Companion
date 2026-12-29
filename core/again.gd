extends RefCounted
# What can still help a d20 that was just rolled (SRD sections 3 to 6, 2026-12-25; the user's pick A,
# mockups/shots/app/srd-4-6-options-roll-again.jpg). Before it, only a bard's die was asked about; the
# rest was words and a counter on the sheet.
#   Indomitable          a fighter's (9): roll a failed save again; 2024 adds the fighter level.
#   Diamond Soul (2014), Disciplined Survivor (2024)  a monk's (14): 1 point, a failed save again.
#   Stroke of Luck       a rogue's (20): 2014 a failed check's d20 counts as a 20, a missed attack hits;
#                        2024 any failed D20 Test's d20 is a 20.
#   Tactical Mind        a 2024 fighter's (2): 1d10 on a failed check for a Second Wind, kept if it still fails.
#   Dark One's Own Luck  a Fiend warlock's (6): 1d10 on a check or a save; it needn't have failed.
#   Peerless Skill       a Lore bard's (14): a Bardic Inspiration die on their own check, 2014 before the DM
#                        says how it went; 2024 on a failed check or attack, kept if it still fails.
#   Guidance, Resistance (2014)  1d4 on a check, or on a save, once: "before or after" the roll (data/in_app.json "d4").
#   Bardic Inspiration   the die a bard gave this character (core/play.gd inspired): 2014's before the DM says how it went,
#                        2024's "when the creature fails a D20 Test", so on an attack the DM's device calls a miss.
#   Seeking Spell        a 2024 sorcerer's Metamagic: 1 point, a spell attack that missed again.
#   Countercharm         a 2024 bard's within 30 ft (q.charm, a Callable: core/table_net.gd charmer): their reaction,
#                        the whole save again with advantage, not one d20 of it.
#   Stonecunning, Artificer's Lore (2014)  a dwarf's and a rock gnome's: twice the proficiency bonus on a History check
#                        about stonework, or magic items and devices: only the player knows what it's about.
#   Favored Enemy (2014)  a ranger's advantage to track one, or to recall what they know of it: asked after the roll, as
#                        the app can't tell what a Survival or an Intelligence check is about. A second d20, the higher counts.
#   Gloves of Swimming and Climbing  5 on an Athletics check "made to climb or swim" (both years): the player says if it is.
#   Ring of Evasion, Scarab of Protection  a charge and the reaction: a failed save succeeds instead (both years).
#   Heroic Inspiration   2024: "reroll any die immediately after rolling it" (SRD 5.2, p. 8): offered last, on a roll known to
#                        have failed, a save the DM calls (q.called), or beside something else that asks "Did it fail?". On any
#                        other roll it's the Status chip's (ui/sheet.gd _heroic_reroll): not a question after every roll.
# ui/again.gd asks and rolls; this only knows the rules.
#
# A roll (q): {kind "save", "check", "init" or "attack"; d, the d20 that counts; bonus and minus; plus [[n, name]…],
# what else is in it; might, the least its total can be (Indomitable Might); dc, 0 when the app doesn't know it or
# mustn't tell; missed: an attack the DM's device called a miss; told: it will say if this one hit; nat: a 1 fails whatever is added (a death save);
# spell: a spell's attack; contest: against another's roll; held: a Callable, {counter's key: uses another roll may still spend}; used [ids], what went on it already; sure: a miss made a hit; was: the roll's words
# as they were said (a missed attack's, from its message)}.
#
# With advantage or disadvantage (mode "adv" or "dis", dice both d20s) one d20 is rolled again, not both: "you can reroll
# only one of the dice. You choose which one" (SRD 5.1), "only one die, not both" (5.2, page 8). The lower one, never the
# worse pick; the other stays (2026-12-26, Claude Duet's question; it was both).

const U := preload("res://core/util.gd")
const Play := preload("res://core/play.gd")
const Edition := preload("res://core/edition.gd")
const Effects := preload("res://core/effects.gd")
const ItemPlay := preload("res://core/item_play.gd")
const ItemRules := preload("res://core/item_rules.gd")

static func total(q: Dictionary) -> int:
	var n := int(q.d) + int(q.get("bonus", 0)) - int(q.get("minus", 0))
	for p in q.get("plus", []):
		n += int(p[0])
	return maxi(n, int(q.get("might", 0)))

# The d20 that stays when the other is rolled again: the higher one. 0: there's one d20, or it isn't known (their own
# dice with disadvantage: only the one kept was typed).
static func stays(q: Dictionary) -> int:
	var dice: Array = q.get("dice", [])
	if str(q.get("mode", "")) == "":
		return 0
	if dice.size() == 2:
		return maxi(int(dice[0]), int(dice[1]))
	return int(q.d) if q.mode == "adv" else 0

# The one of these d20s that counts.
static func counts(dice: Array, mode: String) -> int:
	var a := int(dice[0])
	return a if dice.size() < 2 or mode == "" else (maxi(a, int(dice[1])) if mode == "adv" else mini(a, int(dice[1])))

const NEW := "The new roll counts, even if it's lower."

# What a roll again does to this one, in words.
static func _one_of(q: Dictionary) -> String:
	var dice: Array = q.get("dice", [])
	var high := "higher" if q.mode == "adv" else "lower"
	if dice.size() < 2:
		return "Only your lower d20, and the %s of the two counts." % high
	return "Only the %d is rolled again; the %d stays, and the %s counts." % [mini(int(dice[0]), int(dice[1])), stays(q), high]

# The roll in words: "d20 (6) + 1 + 3 Bless".
static func said(q: Dictionary) -> String:
	var b := int(q.get("bonus", 0))
	var dice: Array = q.get("dice", [])
	if q.has("was"):
		return str(q.was) + "".join(q.get("plus", []).map(func(p): return " + %d %s" % [int(p[0]), str(p[1])]))
	var s := "%s (%s) %s %d" % ["your d20" if q.get("real", false) else "d20", str(int(q.d)) if dice.size() < 2 else "%d, %d" % [int(dice[0]), int(dice[1])], "+" if b >= 0 else "−", absi(b)]
	if int(q.get("minus", 0)) > 0:
		s += " − %d %s" % [int(q.minus), str(q.get("minus_why", "exhaustion"))]
	for p in q.get("plus", []):
		s += " + %d %s" % [int(p[0]), str(p[1])]
	return s

# A bard's own die: d6, d8 from 5, d10 from 10, d12 from 15 (both years).
static func bard_die(ch: Dictionary) -> int:
	var lv := Effects.class_level(ch, "Bard")
	return 12 if lv >= 15 else (10 if lv >= 10 else (8 if lv >= 5 else 6))

# The counter whose name starts with this, with a use left; {} when none. held: {key: n}, not free just now.
static func _counter(ch: Dictionary, name: String, held := {}) -> Dictionary:
	for tr in Play.trackers(ch):
		var n := str(tr.name).replace("’", "'")
		if str(tr.kind) == "resource" and (n == name or n.begins_with(name + " (")) and int(tr.max) > int(tr.used) + int(held.get(tr.key, 0)):
			tr["used"] = int(tr.used) + int(held.get(tr.key, 0))
			return tr
	return {}

static func _points(ch: Dictionary) -> Dictionary:
	for tr in Play.trackers(ch):
		if str(tr.kind) == "resource" and Play._is_ki(str(tr.name)) and int(tr.max) > int(tr.used):
			return tr
	return {}

static func _left(tr: Dictionary) -> int:
	return int(tr.max) - int(tr.used)

static func _until(tr: Dictionary) -> String:
	return "%d left until a %s rest" % [_left(tr), "short or long" if str(tr.get("reset", "long")) == "short" else "long"]

# Everything this character has for this roll, whether or not it can still help: [{id, name, how ("again", "twenty" or
# "add"), die (add), plus (again), key (the counter), failed (only after a fail), keeps (not spent if it still fails),
# btn, note}].
static func has(ch: Dictionary, kind: String, busy := {}) -> Array:
	var out := []
	if ch.is_empty():
		return out
	var y24 := Edition.is_2024(ch)
	if kind == "save":
		var ind := _counter(ch, "Indomitable")
		if not ind.is_empty():
			var lv := Effects.class_level(ch, "Fighter") if y24 else 0
			out.append({"id": "indomitable", "name": "Indomitable", "how": "again", "plus": lv, "key": str(ind.key), "failed": true,
				"btn": "Indomitable: roll again" + (", +%d" % lv if lv > 0 else ""), "note": ("Indomitable: %s. " + NEW) % _until(ind)})
		for n in ["Diamond Soul", "Disciplined Survivor"]:
			var ki := _points(ch) if Effects.has_feature(ch, n) else {}
			if not ki.is_empty():
				var word := "focus" if y24 else "ki"
				out.append({"id": "monk", "name": n, "how": "again", "plus": 0, "key": str(ki.key), "failed": true,
					"btn": "%s: roll again, 1 %s" % [n, word], "note": ("%s: %d %s left. " + NEW) % [n, _left(ki), word]})
				break
	if kind in ["check", "attack"] or (kind == "save" and y24):
		var luck := _counter(ch, "Stroke of Luck")
		if not luck.is_empty():
			var hit: bool = kind == "attack" and not y24
			out.append({"id": "stroke", "name": "Stroke of Luck", "how": "hit" if hit else "twenty", "key": str(luck.key), "failed": true,
				"btn": "Stroke of Luck: " + ("a hit" if hit else "a 20"), "note": "Stroke of Luck: %s. Once until a short or long rest." % ("the miss is a hit" if hit else ("the d20 counts as a 20, a critical hit" if kind == "attack" else "the d20 counts as a 20"))})
	if kind == "check" and Effects.has_feature(ch, "Tactical Mind"):
		var sw := _counter(ch, "Second Wind")
		if not sw.is_empty():
			out.append({"id": "tactical", "name": "Tactical Mind", "how": "add", "die": 10, "key": str(sw.key), "failed": true, "keeps": true,
				"btn": "Tactical Mind: + 1d10", "note": "Tactical Mind: %d Second Wind left. If it still fails with the d10, none is spent." % _left(sw)})
	if Effects.has_feature(ch, "Peerless Skill") and (kind == "check" or (kind == "init" and not y24) or (kind == "attack" and y24)):
		var bi := _counter(ch, "Bardic Inspiration", busy)
		if not bi.is_empty():
			var die := bard_die(ch)
			out.append({"id": "peerless", "name": "Peerless Skill", "how": "add", "die": die, "key": str(bi.key), "failed": y24, "keeps": y24,
				"btn": "Peerless Skill: + 1d%d" % die, "note": "Peerless Skill: %d Bardic Inspiration left. %s" % [_left(bi), "If it still fails with the d%d, none is spent." % die if y24 else "Before the DM says how it went."]})
	if kind == "attack":
		var Meta = load("res://core/metamagic.gd")
		var sp: Dictionary = Meta.points(ch) if Meta.knows(ch, "Seeking") else {}
		if int(sp.get("left", 0)) > 0:
			out.append({"id": "seeking", "name": "Seeking Spell", "how": "again", "plus": 0, "key": str(sp.key), "failed": true, "spells": true,
				"btn": "Seeking Spell: roll again, 1 point", "note": ("Seeking Spell: %s left. " + NEW) % Meta.points_said(int(sp.left))})
	if kind in ["check", "save", "init"]:
		var dk := _counter(ch, "Dark One's Own Luck")
		if not dk.is_empty():
			out.append({"id": "dark", "name": "Dark One's Own Luck", "how": "add", "die": 10, "key": str(dk.key), "failed": false,
				"btn": "Dark One's Own Luck: + 1d10", "note": "Dark One's Own Luck: %s." % _until(dk)})
	for r in ItemPlay.records(ch):
		if kind in (ItemPlay.entry_of(ch, r).get("d4", []) as Array):
			out.append({"id": str(r.name), "name": str(r.name), "how": "add", "die": 4, "key": "", "failed": false, "spell": true,
				"btn": "%s: + 1d4" % r.name, "note": "%s: once, and the spell ends." % r.name})
	for n in (["Ring of Evasion", "Scarab of Protection"] if kind == "save" and Play.cant_act(ch) == "" else []):
		var it := ItemRules.wearing(ch, n)
		var left := int(U.num(U.dg(it, "charges").get("max"))) - int(U.num(U.dg(it, "charges").get("used")))
		if left > 0:
			out.append({"id": n, "name": n, "how": "made", "key": "", "item": it, "failed": true, "ab": "dex" if n == "Ring of Evasion" else "", "btn": "%s: it succeeds" % n,
				"note": "%s: your reaction and 1 of %d charge%s.%s" % [n, left, "" if left == 1 else "s", "" if n == "Ring of Evasion" else " Only on a Necromancy spell, or harm from an undead. It crumbles with its last charge."]})
	var held := Play.inspired(ch)
	if not held.is_empty():
		var hd := int(held.die)
		out.append({"id": "bard", "name": "Bardic Inspiration", "how": "add", "die": hd, "key": "", "failed": false, "bard": true, "late": str(held.get("rules", "")) == "2024",
			"btn": "+ d%d Inspiration" % hd, "note": "%s's d%d: once%s." % [str(held.get("from", "the bard")), hd, ", when it fails" if str(held.get("rules", "")) == "2024" else ", before the DM says how it went"]})
	return out

# 2024's Heroic Inspiration, when this character has it ([] else).
static func heroic(ch: Dictionary) -> Array:
	if ch.is_empty() or not Edition.is_2024(ch) or not Play.inspiration(ch):
		return []
	return [{"id": "heroic", "name": "Heroic Inspiration", "how": "again", "plus": 0, "key": "", "failed": true, "heroic": true,
		"btn": "Heroic Inspiration: roll again", "note": "Heroic Inspiration: you have one. " + NEW}]

const LORE := {"Stonecunning": "about where stonework comes from", "Artificer's Lore": "about magic items, alchemical objects or technological devices"}

const GLOVES := "Gloves of Swimming and Climbing"

# What those two add to this check (its title), over the proficiency bonus that's in it already: none with Expertise.
static func lore(ch: Dictionary, title: String) -> Array:
	if title.begins_with("Athletics") and not ItemRules.wearing(ch, GLOVES).is_empty():
		return [{"id": GLOVES, "name": GLOVES, "how": "add", "die": 5, "flat": true, "key": "", "failed": false,
			"btn": "Gloves: + 5", "note": "%s: only if it's to climb or swim. 5 more." % GLOVES}]
	if ch.is_empty() or Edition.is_2024(ch):
		return []
	var out := _enemy(ch, title)
	if not title.begins_with("History"):
		return out
	var c: Dictionary = load("res://core/engine.gd").compute(ch)
	var sk: Array = c.skills.filter(func(s): return s.id == "history")
	var n := 2 * int(c.profBonus) - floori(int(c.profBonus) * U.num(sk[0].prof))
	var mine := U.ag(ch, "features").map(func(f): return str(f.get("name", "")).replace("’", "'") if f is Dictionary else "")
	return out + LORE.keys().filter(func(w): return w in mine and n > 0).map(func(w): return {"id": w, "name": w, "how": "add", "die": n, "flat": true, "key": "", "failed": false,
		"btn": "%s: + %d" % [w, n], "note": "%s: only if it's %s. Twice your proficiency bonus, so %d more." % [w, LORE[w], n]})

# 2014's Favored Enemy: "advantage on Wisdom (Survival) checks to track your favored enemies, as well as on Intelligence
# checks to recall information about them".
const RECALL := ["Arcana", "History", "Nature", "Religion", "Intelligence"]
static func _enemy(ch: Dictionary, title: String) -> Array:
	var track := title.begins_with("Survival")
	if not (track or RECALL.any(func(w): return title.begins_with(w))) or not U.ag(ch, "features").any(func(f): return f is Dictionary and str(f.get("name", "")).begins_with("Favored Enemy")):
		return []
	return [{"id": "enemy", "name": "Favored Enemy", "how": "higher", "key": "", "failed": false,
		"btn": "Favored Enemy: advantage", "note": "Favored Enemy: only if it's to %s one of your favored enemies." % ("track" if track else "recall something about")}]

# What to offer on this roll. With its DC known: only on a fail, and only what can still turn it (dice that make it
# together count together). Not known: everything that isn't pointless on a 20, for the player to say.
static func options(ch: Dictionary, q: Dictionary) -> Array:
	var kind := str(q.get("kind", ""))
	var d := int(q.d)
	var used: Array = q.get("used", [])
	if str(q.get("fail", "")) != "" or q.get("sure", false) or q.get("made", false):  # fails on its own (Paralyzed: a STR or DEX save): nothing helps
		return []
	var out := has(ch, kind, q.held.call() if q.has("held") else {})
	var bard: Dictionary = q.charm.call() if q.has("charm") else {}  # near enough, with a reaction left just now
	if bard.size():
		var whose := "Your" if str(bard.name) == "Your" else str(bard.name) + "'s"
		out.append({"id": "charm", "name": "Countercharm", "how": "fresh", "key": "", "failed": true, "dev": str(bard.dev), "btn": "%s Countercharm: roll again" % whose,
			"note": "Countercharm: %s. The whole save again, with advantage. The new roll counts." % ("your reaction" if whose == "Your" else "%s reaction, if they say yes" % whose)})
	if kind == "check" and not q.get("contest", false):  # (a grapple is no climb)
		out.append_array(lore(ch, str(q.get("title", ""))))
	if int(q.get("dc", 0)) > 0 or q.get("missed", false) or q.get("still", false) or q.get("called", false) or out.any(func(o): return o.failed):
		out.append_array(heroic(ch))
	out = out.filter(func(o): return not o.id in used)
	out = out.filter(func(o): return str(o.get("ab", "")) in ["", str(q.get("ab", ""))])  # the ring: a Dexterity save
	if not q.get("spell", false):
		out = out.filter(func(o): return o.get("spells", false) != true)
	if q.get("contest", false):  # against another's roll, not made yet: whether it failed isn't known
		out = out.filter(func(o): return not o.failed)
	if d == 20:
		out = out.filter(func(o): return o.how == "add")
	# Advantage they have already is no more with another; with disadvantage the two cancel, so both d20s must be known.
	out = out.filter(func(o): return o.how != "higher" or str(q.get("mode", "")) == "" or (str(q.mode) == "dis" and (q.get("dice", []) as Array).size() == 2))
	# A 1 misses, and fails a death save, whatever is added to it; a 20 hits.
	if (kind == "attack" or q.get("nat", false)) and d in [1, 20]:
		out = out.filter(func(o): return o.how != "add")
	# Whether an attack hit is the DM's device's to say: before that only a 2014 bard's die (it goes into the roll). 2024's
	# is for a miss; with no such device to call it, the player says.
	if kind == "attack":
		out = out.filter(func(o): return o.id != "bard" or o.late) if q.get("missed", false) else out.filter(func(o): return o.id == "bard" and not (o.late and q.get("told", false)))
	# The best one new d20 can give: with disadvantage, no more than the one that stays.
	var best := stays(q) if str(q.get("mode", "")) == "dis" and stays(q) > 0 else 20
	out = out.filter(func(o): return o.how != "again" or best > d or int(o.plus) > 0)
	if str(q.get("mode", "")) != "":
		for o in out:
			if o.how == "again":
				o.note = str(o.note).replace(NEW, _one_of(q))
	var dc := int(q.get("dc", 0))
	if dc <= 0 or kind == "attack":
		return out
	var now := total(q)
	var ones: bool = q.get("nat", false) and d == 1
	if now >= dc and not ones:
		return []
	var dice := out.filter(func(o): return o.how == "add").map(func(o): return [int(o.die), ""])
	var most := total(q.merged({"plus": (q.get("plus", []) as Array) + dice}, true))  # (they go on the roll, not on Indomitable Might's least)
	var top := func(o: Dictionary) -> int: return total(q.merged({"d": best if o.how == "again" else 20}, true)) + int(o.get("plus", 0))
	return out.filter(func(o): return true if o.how == "made" else most >= dc if o.how == "add" else top.call(o) >= dc and not (ones and o.how == "again" and best == 1))

# Spent: its counter one up, or the bard's die gone.
static func spend(ch: Dictionary, o: Dictionary) -> void:
	if o.get("bard", false):
		Play.drop_inspired(ch)
		return
	if o.get("heroic", false):
		Play.set_inspiration(ch, false)
		return
	if o.get("spell", false):
		ItemPlay.spell_used(ch, str(o.name))
	if o.has("item"):
		o.item.charges["used"] = int(U.num(o.item.charges.get("used"))) + 1
		if o.id == "Scarab of Protection" and int(o.item.charges.used) >= int(U.num(o.item.charges.max)):
			o.item["quantity"] = 0  # "crumbles into powder and is destroyed when its last charge is expended"
			o.item["equipped"] = false
		return
	for tr in Play.trackers(ch):
		if str(tr.key) == str(o.key):
			Play.set_used(ch, str(tr.key), int(tr.used) + 1)
			return
