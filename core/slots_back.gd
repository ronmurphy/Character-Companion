extends RefCounted
# Spell slots got back or made without a long rest (SRD sections 4 and 6, 2026-12-25; the user's pick A,
# mockups/shots/app/srd-4-6-options-slots-back.jpg). Before it only the counters were there: the slots were
# ticked by hand.
#   Arcane Recovery    a wizard's: as a short rest ends, spent slots with levels adding up to half the wizard
#                      level (rounded up), none of 6th or higher; once a long rest. Both years.
#   Natural Recovery   a Land druid's (2014 from 2, 2024 from 6), the same with the druid level.
#   Font of Magic      a sorcerer's (2): points into a slot, a bonus action (2, 3, 5, 6 or 7 points for level 1
#                      to 5; 2024 also asks sorcerer level 2, 3, 5, 7 or 9); a slot into as many points as its
#                      level: a bonus action in 2014, nothing in 2024. Never more points than the class has.
#   Wild Resurgence    a 2024 druid's (5): with no Wild Shape left, a slot for one use, once on each of your
#                      turns; and a use for a level 1 slot, once a long rest. No action.
#   Nature Magician    a 2024 druid's (20, in Archdruid): Wild Shapes into one slot, 2 levels each; once a long rest.
# A slot made while none of its level is spent is one more than the level has, until a long rest (Play.std_slots).
# ui/slots_back.gd has the window, ui/turn_ui.gd font_magic and wild_trade the turn.

const U := preload("res://core/util.gd")
const Play := preload("res://core/play.gd")
const Bonus := preload("res://core/bonus.gd")
const Edition := preload("res://core/edition.gd")
const Effects := preload("res://core/effects.gd")

const RECOVER := {"Arcane Recovery": "Wizard", "Natural Recovery": "Druid"}
const TOP := 5  # no slot of 6th level or higher
const COST := [0, 2, 3, 5, 6, 7]  # sorcery points for a slot of level 1 to 5
const LEAST := [0, 2, 3, 5, 7, 9]  # 2024: the sorcerer level it asks

# ---------- once a long rest, for what has no counter ----------
static func _counter(ch: Dictionary, name: String) -> Dictionary:
	for tr in Play.trackers(ch):
		if str(tr.kind) == "resource" and (str(tr.name) == name or str(tr.name).begins_with(name + " (")):
			return tr
	return {}

static func _ready_for(ch: Dictionary, name: String) -> bool:
	var tr := _counter(ch, name)
	return int(tr.used) < int(tr.max) if not tr.is_empty() else not U.dg(U.dg(ch, "state"), "slotsOnce").has(name)

static func _spend(ch: Dictionary, name: String) -> void:
	var tr := _counter(ch, name)
	if not tr.is_empty():
		Play.set_used(ch, str(tr.key), int(tr.used) + 1)
		return
	var st: Dictionary = Play._state(ch)
	if not (st.get("slotsOnce") is Dictionary):
		st["slotsOnce"] = {}
	st.slotsOnce[name] = true

# Every slot with one left, the lowest first (a pact slot before another of its level: a short rest brings it back).
static func _left(ch: Dictionary) -> Array:
	var out := []
	for tr in Play.trackers(ch):
		if str(tr.kind) == "slot" and int(tr.used) < int(tr.max):
			var pact: bool = str(tr.key) == "pact"
			out.append({"key": str(tr.key), "pact": pact, "left": int(tr.max) - int(tr.used), "used": int(tr.used),
				"level": int(U.num(U.dg(U.dg(ch, "spellSlots"), "pact").get("level"))) if pact else str(tr.key).get_slice(":", 1).to_int()})
	out.sort_custom(func(a, b): return a.level < b.level or (a.level == b.level and a.pact and not b.pact))
	return out

# One slot of this level: a spent one back, else one more than the level has. True for one more.
static func _put(ch: Dictionary, level: int) -> bool:
	for s in Play.std_slots(ch):
		if int(s.level) == level and int(s.used) > 0:
			Play.set_used(ch, "slot:%d" % level, int(s.used) - 1)
			return false
	var st: Dictionary = Play._state(ch)
	if not (st.get("slotsMade") is Dictionary):
		st["slotsMade"] = {}
	st.slotsMade[str(level)] = int(U.num(st.slotsMade.get(str(level)))) + 1
	return true

# A Pearl of Power: the highest spent slot of level 3 or lower back. 2014: "If the expended slot was of 4th level or
# higher, the new slot is 3rd level". What it did, "" when no slot is spent.
static func pearl(ch: Dictionary) -> String:
	var best := {}
	for tr in Play.trackers(ch):
		if str(tr.kind) != "slot" or int(tr.used) <= 0:
			continue
		var lv := int(U.num(U.dg(U.dg(ch, "spellSlots"), "pact").get("level"))) if str(tr.key) == "pact" else str(tr.key).get_slice(":", 1).to_int()
		if lv > 3 and Edition.is_2024(ch):
			continue
		var e := {"lv": mini(lv, 3), "own": lv <= 3, "key": str(tr.key), "used": int(tr.used)}
		if best.is_empty() or e.lv > best.lv or (e.lv == best.lv and e.own and not best.own):
			best = e
	if best.is_empty():
		return ""
	if best.own:
		Play.set_used(ch, best.key, best.used - 1)
	else:
		_put(ch, 3)
	return "A level %d slot is back. The pearl works again after the next dawn." % best.lv

# ---------- Arcane Recovery, Natural Recovery ----------
# {name, most: the levels it gives in all, rows: [{level, max, used}]}, {} when there's nothing to get back.
static func recovery(ch: Dictionary, name: String) -> Dictionary:
	var lv := Effects.class_level(ch, str(RECOVER.get(name, "")))
	if lv <= 0 or not Effects.has_feature(ch, name) or not _ready_for(ch, name):
		return {}
	var most := (lv + 1) / 2
	var rows := Play.std_slots(ch).filter(func(s): return int(s.level) <= mini(TOP, most))
	return {"name": name, "most": most, "rows": rows} if rows.any(func(s): return int(s.used) > 0) else {}

static func levels(picked: Dictionary) -> int:
	var n := 0
	for lv in picked:
		n += int(lv) * int(picked[lv])
	return n

static func count(picked: Dictionary) -> int:
	return picked.values().reduce(func(a, b): return a + int(b), 0)

static func _spent(rec: Dictionary, level: int) -> int:
	for s in rec.rows:
		if int(s.level) == level:
			return int(s.used)
	return 0

# What it starts with: the highest that fit. {level: how many}.
static func best(rec: Dictionary) -> Dictionary:
	var out := {}
	var room := int(rec.most)
	var rows: Array = rec.rows.duplicate()
	rows.sort_custom(func(a, b): return int(a.level) > int(b.level))
	for s in rows:
		var n := mini(int(s.used), room / int(s.level))
		if n > 0:
			out[int(s.level)] = n
			room -= n * int(s.level)
	return out

# One more of this level. With no room, picks of other levels give way: the smallest that makes enough, else the
# largest. As it was when it can't be.
static func add(rec: Dictionary, picked: Dictionary, level: int) -> Dictionary:
	if int(picked.get(level, 0)) >= _spent(rec, level) or level > int(rec.most):
		return picked
	var p := picked.duplicate()
	while int(rec.most) - levels(p) < level:
		var need := level - (int(rec.most) - levels(p))
		var others := p.keys().filter(func(k): return int(k) != level)
		if others.is_empty():
			return picked
		others.sort()
		var enough := others.filter(func(k): return int(k) >= need)
		take(p, enough[0] if enough.size() else others.back())
	p[level] = int(p.get(level, 0)) + 1
	return p

# One less of this level, in place.
static func take(p: Dictionary, level: int) -> void:
	p[level] = int(p.get(level, 0)) - 1
	if int(p[level]) <= 0:
		p.erase(level)

# "a level 3 slot", "a level 2 slot and two level 1 slots"
static func words(picked: Dictionary) -> String:
	var lvs := picked.keys()
	lvs.sort()
	lvs.reverse()
	var out := []
	for lv in lvs:
		var n := int(picked[lv])
		out.append("%s level %d slot%s" % [["no", "a", "two", "three", "four", "five", "six"][n] if n < 7 else str(n), int(lv), "" if n == 1 else "s"])
	return "".join(out) if out.size() < 2 else ", ".join(out.slice(0, -1)) + " and " + str(out[-1])

# Does it: what came back, in words; "" when it can't (the sheet has changed since).
static func recover(ch: Dictionary, name: String, picked: Dictionary) -> String:
	var rec := recovery(ch, name)
	if rec.is_empty() or picked.is_empty() or levels(picked) > int(rec.most) or picked.keys().any(func(lv): return int(picked[lv]) > _spent(rec, int(lv))):
		return ""
	for lv in picked:
		Play.set_used(ch, "slot:%d" % int(lv), _spent(rec, int(lv)) - int(picked[lv]))
	_spend(ch, name)
	var w := words(picked)
	return "%s back." % (w.left(1).to_upper() + w.substr(1))

# ---------- Font of Magic ----------
# {key: the points' counter, left, max, make: [{level, cost, ok}], give: [{key, level, pact, left, gain}], free: a slot
# into points takes no action}, {} for anyone else.
static func magic(ch: Dictionary) -> Dictionary:
	var lv := Effects.class_level(ch, "Sorcerer")
	var pts := Bonus.sorcery(ch)
	if lv < 2 or pts.is_empty() or int(pts.max) <= 0:
		return {}
	var y24 := Edition.is_2024(ch)
	var left := maxi(0, int(pts.max) - int(pts.used))
	var make := []
	for l in range(1, TOP + 1):
		if int(COST[l]) <= int(pts.max) and (not y24 or lv >= int(LEAST[l])):
			make.append({"level": l, "cost": int(COST[l]), "ok": left >= int(COST[l])})
	var give := _left(ch)
	for g in give:
		g["gain"] = mini(int(g.level), int(pts.used))
	return {"key": str(pts.key), "left": left, "max": int(pts.max), "make": make, "give": give, "free": y24}

# Points into a slot. What it did, for the turn's "Not used after all" (undo); {} when it can't.
static func make_slot(ch: Dictionary, level: int) -> Dictionary:
	var m := magic(ch)
	if m.is_empty() or not m.make.any(func(x): return int(x.level) == level and x.ok):
		return {}
	Play.set_used(ch, str(m.key), int(m.max) - int(m.left) + int(COST[level]))
	return {"level": level, "made": _put(ch, level), "pts": str(m.key), "cost": int(COST[level])}

# A slot (its key) into points.
static func to_points(ch: Dictionary, key: String) -> Dictionary:
	var m := magic(ch)
	for g in m.get("give", []):
		if str(g.key) == key and int(g.gain) > 0:
			Play.set_used(ch, key, int(g.used) + 1)
			Play.set_used(ch, str(m.key), int(m.max) - int(m.left) - int(g.gain))
			return {"level": int(g.level), "slot": key, "pts": str(m.key), "got": int(g.gain)}
	return {}

# Not used after all: back as it was, in words; "" when what it gave is spent already.
static func undo(ch: Dictionary, u: Dictionary) -> String:
	var used := {}
	var most := {}
	for tr in Play.trackers(ch):
		used[str(tr.key)] = int(tr.used)
		most[str(tr.key)] = int(tr.max)
	var pts := str(u.get("pts", ""))
	if not used.has(pts):
		return ""
	if u.has("cost"):
		var k := "slot:%d" % int(u.level)
		if int(most.get(k, 0)) - int(used.get(k, 0)) <= 0:
			return ""
		if u.get("made", false):
			var made := U.dg(U.dg(ch, "state"), "slotsMade")
			if int(U.num(made.get(str(int(u.level))))) <= 0:
				return ""  # (a long rest since)
			made[str(int(u.level))] = int(U.num(made[str(int(u.level))])) - 1
		else:
			Play.set_used(ch, k, int(used[k]) + 1)
		Play.set_used(ch, pts, int(used[pts]) - int(u.cost))
		return "the %d sorcery points (the level %d slot is %s again)" % [int(u.cost), int(u.level), "gone" if u.get("made", false) else "spent"]
	var slot := str(u.get("slot", ""))
	if int(most[pts]) - int(used[pts]) < int(u.get("got", 0)) or int(used.get(slot, 0)) <= 0:
		return ""
	Play.set_used(ch, pts, int(used[pts]) + int(u.got))
	Play.set_used(ch, slot, int(used[slot]) - 1)
	return "the level %d slot (its %d sorcery point%s gone again)" % [int(u.level), int(u.got), "" if int(u.got) == 1 else "s"]

# ---------- Wild Resurgence, Nature Magician ----------
# {key: Wild Shape's counter, left, max, one: a use into a level 1 slot now, slot: {key, level} a slot into a use now
# ({} not), mage: [uses it can turn into one slot], has_mage}, {} for anyone else.
static func wild(ch: Dictionary) -> Dictionary:
	var lv := Play.druid_level(ch)
	if lv < 5 or not Edition.is_2024(ch):
		return {}
	var key := Play.wild_key(ch)
	for tr in Play.trackers(ch):
		if str(tr.key) == key and int(tr.max) > 0:
			var left := maxi(0, int(tr.max) - int(tr.used))
			var slots := _left(ch)
			return {"key": key, "left": left, "max": int(tr.max), "used": int(tr.used), "one": left > 0 and _ready_for(ch, "Wild Resurgence"),
				"slot": slots[0] if left == 0 and slots.size() else {}, "has_mage": lv >= 20,
				"mage": range(1, mini(left, 4) + 1) if lv >= 20 and _ready_for(ch, "Nature Magician") else []}
	return {}

# Is there anything to trade now?
static func wild_any(ch: Dictionary) -> bool:
	var w := wild(ch)
	return not w.is_empty() and (w.one or not (w.slot as Dictionary).is_empty() or (w.mage as Array).size() > 0)

# Wild Resurgence: a slot (the lowest) for one use. In words, "" when it can't.
static func wild_use(ch: Dictionary) -> String:
	var w := wild(ch)
	if w.is_empty() or (w.slot as Dictionary).is_empty():
		return ""
	Play.set_used(ch, str(w.slot.key), int(w.slot.used) + 1)
	Play.set_used(ch, str(w.key), int(w.used) - 1)
	return "A level %d slot spent: one use of Wild Shape back. It takes no action." % int(w.slot.level)

# Wild Resurgence: a use for a level 1 slot.
static func wild_slot(ch: Dictionary) -> String:
	var w := wild(ch)
	if w.is_empty() or not w.one:
		return ""
	Play.set_used(ch, str(w.key), int(w.used) + 1)
	_put(ch, 1)
	_spend(ch, "Wild Resurgence")
	return "A level 1 slot for a use of Wild Shape: %d left. Once until a long rest." % (int(w.left) - 1)

# Nature Magician: n uses for one slot of twice as many levels.
static func mage(ch: Dictionary, n: int) -> String:
	var w := wild(ch)
	if w.is_empty() or not n in w.mage:
		return ""
	Play.set_used(ch, str(w.key), int(w.used) + n)
	_put(ch, 2 * n)
	_spend(ch, "Nature Magician")
	return "A level %d slot for %d use%s of Wild Shape: %d left. Once until a long rest." % [2 * n, n, "" if n == 1 else "s", int(w.left) - n]
