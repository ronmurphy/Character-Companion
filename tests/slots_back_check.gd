# Spell slots got back or made (core/slots_back.gd, ui/slots_back.gd; the user's pick A, 2026-12-25): Arcane and
# Natural Recovery, Font of Magic, Wild Resurgence and Nature Magician, in both years; the window, the ways into it,
# the turn's bonus action and "Not used after all".
# With tests/mastery_check.gd's table and helpers. Through tests/all.sh (slots_back): its own settings.
extends "res://tests/mastery_check.gd"

const S := preload("res://core/slots_back.gd")
const Play := preload("res://core/play.gd")
const Bonus := preload("res://core/bonus.gd")
const Refresh := preload("res://core/refresh.gd")
const ALL_OF_THEM := 82

func _run() -> void:
	_recovery()
	_magic()
	_made()
	_wild()
	await _window()
	await _rest()
	await _fight()
	await _wild_table()
	if ran != ALL_OF_THEM:
		print("FAIL %d checks ran, not %d: one crashed on the way (or ALL_OF_THEM is old)" % [ran, ALL_OF_THEM])
		failed += 1
	print("slots_back: %d failed" % failed)
	quit(1 if failed else 0)

# slots: [[max, used] by level]; res: {counter: [max, used]}.
static func pc(cls: String, lv: int, y: String, names: Array, slots: Array, res := {}, more := {}) -> Dictionary:
	return hero(cls, lv, [], y, {"features": names.map(func(n): return {"name": n, "kind": "class", "description": "Its words."}), "resources": res.keys().map(func(k): return {"name": k, "max": res[k][0], "used": res[k][1], "reset": "long"}),
		"spellSlots": {"pact": null, "standard": range(slots.size()).map(func(i): return {"level": i + 1, "max": slots[i][0], "used": slots[i][1]})}}.merged(more, true))

static func left(ch: Dictionary) -> Array:
	return Play.std_slots(ch).map(func(s): return int(s.max) - int(s.used))

static func used(ch: Dictionary, name: String) -> int:
	for tr in Play.trackers(ch):
		if str(tr.name) == name:
			return int(tr.used)
	return -1

static func wizard(lv: int, y: String, slots: Array) -> Dictionary:
	return pc("Wizard", lv, y, ["Arcane Recovery"], slots, {"Arcane Recovery": [1, 0]})

func _recovery() -> void:
	for y in ["2014", "2024"]:
		var w := wizard(5, y, [[4, 3], [3, 2], [2, 2]])
		var rec := S.recovery(w, "Arcane Recovery")
		ok(y + ": a level 5 wizard gets 3 levels back (half, rounded up), the highest that fits picked", int(rec.most) == 3 and S.best(rec) == {3: 1}, [rec, S.best(rec)])
		var p := S.add(rec, S.best(rec), 2)
		ok("…a level 2 instead: the level 3 gives way", p == {2: 1}, p)
		p = S.add(rec, p, 1)
		ok("…and a level 1 with it", p == {2: 1, 1: 1}, p)
		ok("…a second level 1 takes the level 2's room", S.add(rec, p, 1) == {1: 2}, S.add(rec, p, 1))
		ok("…both back, the counter used, the rest as it was", S.recover(w, "Arcane Recovery", p) == "A level 2 slot and a level 1 slot back." and left(w) == [2, 2, 0] and used(w, "Arcane Recovery") == 1, [left(w), used(w, "Arcane Recovery")])
		ok("…not twice", S.recovery(w, "Arcane Recovery").is_empty() and S.recover(w, "Arcane Recovery", {1: 1}) == "")
		Play.long_rest(w)
		ok("…a long rest brings it back, with every slot", used(w, "Arcane Recovery") == 0 and left(w) == [4, 3, 2])
	ok("no spent slot: nothing to get back", S.recovery(wizard(5, "2024", [[4, 0], [3, 0], [2, 0]]), "Arcane Recovery").is_empty())
	var top := wizard(17, "2024", [[4, 0], [3, 0], [3, 0], [3, 0], [2, 2], [1, 1], [1, 1], [1, 1], [1, 1]])
	var rec := S.recovery(top, "Arcane Recovery")
	ok("level 17: 9 levels, none of 6th or higher", int(rec.most) == 9 and rec.rows.size() == 5 and S.best(rec) == {5: 1} and S.add(rec, {}, 6) == {} and S.recover(top, "Arcane Recovery", {6: 1}) == "", S.best(rec))
	ok("more than fits: not done", S.recover(wizard(5, "2024", [[4, 4], [3, 3], [2, 2]]), "Arcane Recovery", {3: 1, 1: 1}) == "")
	ok("no room for a fourth: as it was", S.add(S.recovery(wizard(5, "2024", [[4, 4]]), "Arcane Recovery"), {1: 3}, 1) == {1: 3})
	var d := pc("Druid", 6, "2024", ["Natural Recovery"], [[4, 2], [3, 1], [3, 1]], {"Natural Recovery": [1, 0]})
	ok("Natural Recovery: half the druid level", S.best(S.recovery(d, "Natural Recovery")) == {3: 1} and S.recovery(d, "Arcane Recovery").is_empty())
	var bare := pc("Druid", 2, "2014", ["Natural Recovery"], [[3, 2]])
	ok("…with no counter on the sheet (an import): kept all the same, until a long rest", S.recover(bare, "Natural Recovery", {1: 1}) != "" and S.recovery(bare, "Natural Recovery").is_empty() and left(bare) == [2], bare.state)
	Play.long_rest(bare)
	Play.set_used(bare, "slot:1", 1)
	ok("…and back after it", not S.recovery(bare, "Natural Recovery").is_empty())
	ok("in words", S.words({1: 2, 3: 1, 2: 1}) == "a level 3 slot, a level 2 slot and two level 1 slots" and S.words({2: 1}) == "a level 2 slot")

static func sorcerer(lv: int, y: String, slots: Array, spent := 0) -> Dictionary:
	return pc("Sorcerer", lv, y, ["Font of Magic"], slots, {"Sorcery Points": [lv, spent]})

func _magic() -> void:
	var s := sorcerer(5, "2024", [[4, 4], [3, 3], [2, 0]], 2)
	var m := S.magic(s)
	ok("a level 5 sorcerer with 3 points: a level 1 or 2 slot, not a 3 (5 points)", m.make.map(func(x): return [x.level, x.cost, x.ok]) == [[1, 2, true], [2, 3, true], [3, 5, false]] and m.free, m.make)
	ok("…a level 3 slot gives what fits: 2 points", m.give.map(func(x): return [x.level, x.gain]) == [[3, 2]], m.give)
	var u := S.make_slot(s, 2)
	ok("points into a level 2 slot: 3 points, a spent one back", not u.made and left(s) == [0, 1, 2] and used(s, "Sorcery Points") == 5, [u, left(s)])
	ok("…not with no points left", S.make_slot(s, 1).is_empty())
	ok("…not used after all: both back", S.undo(s, u).begins_with("the 3 sorcery points") and left(s) == [0, 0, 2] and used(s, "Sorcery Points") == 2, left(s))
	u = S.make_slot(s, 1)
	Play.set_used(s, "slot:1", 4)
	ok("…the slot cast meanwhile: nothing given back", S.undo(s, u) == "" and used(s, "Sorcery Points") == 4)
	u = S.to_points(s, "slot:3")
	ok("a level 3 slot into 3 points", int(u.got) == 3 and left(s) == [0, 0, 1] and used(s, "Sorcery Points") == 1, u)
	ok("…and back", S.undo(s, u) != "" and left(s) == [0, 0, 2] and used(s, "Sorcery Points") == 4)
	ok("all the points there: a slot gives none", S.to_points(sorcerer(5, "2024", [[4, 0]]), "slot:1").is_empty())
	var s6 := func(y: String) -> Array: return S.magic(sorcerer(6, y, [[4, 0], [3, 0], [3, 0]])).make.map(func(x): return x.level)
	ok("level 6: 2014 makes up to a level 4 slot (6 points), 2024 asks level 7 for it", s6.call("2014") == [1, 2, 3, 4] and s6.call("2024") == [1, 2, 3], [s6.call("2014"), s6.call("2024")])
	ok("2014: a slot into points is a bonus action too", not S.magic(sorcerer(5, "2014", [[4, 0]])).free)
	ok("only a sorcerer: another's points don't make slots", S.magic(pc("Fighter", 6, "2024", [], [], {"Sorcery Points": [2, 0]})).is_empty())
	var mix := sorcerer(3, "2024", [[4, 0], [2, 0]], 3)
	mix.classes.append({"name": "Warlock", "level": 3, "hitDie": 8})
	mix.spellSlots["pact"] = {"level": 2, "max": 2, "used": 0}
	ok("a warlock's pact slot turns into points too", S.magic(mix).give.any(func(x): return x.pact and int(x.gain) == 2) and int(S.to_points(mix, "pact").got) == 2 and int(mix.spellSlots.pact.used) == 1)

func _made() -> void:
	var s := sorcerer(7, "2014", [[4, 0], [3, 0], [3, 0], [1, 0]])
	s.spells = [{"name": "Cone of Cold", "level": 5, "prepared": true, "source": "Sorcerer", "castingTime": "1 Action"}]
	var own := str(s.spellSlots)
	var u := S.make_slot(s, 5)
	ok("a level the sorcerer has no slots of: one made, on the sheet and for the spell", u.made and left(s) == [4, 3, 3, 1, 1] and Play.cast_options(s, 0).map(func(x): return [x.level, x.left]) == [[5, 1]], left(s))
	ok("…the character's own numbers untouched", str(s.spellSlots) == own)
	ok("…cast: gone", Play.cast(s, 0) == 5 and left(s) == [4, 3, 3, 1, 0], left(s))
	Play.long_rest(s)
	ok("…and no longer there after a long rest", left(s) == [4, 3, 3, 1] and not s.state.has("slotsMade"), left(s))
	S.make_slot(s, 1)
	ok("a full level: one more than it has, 5 of 5", Play.std_slots(s)[0] == {"level": 1, "max": 5, "used": 0, "made": 1}, Play.std_slots(s)[0])
	Play.set_used(s, "slot:1", 5)
	ok("…all five can be spent", left(s)[0] == 0 and int(s.spellSlots.standard[0].used) == 5)
	var fresh := sorcerer(7, "2014", [[4, 0], [3, 0], [3, 0], [1, 0]])
	var after: Dictionary = Refresh.merge(JSON.parse_string(JSON.stringify(s)), fresh)
	ok("…through a save and a refresh: still 5, none left", Play.std_slots(after)[0].max == 5 and left(after)[0] == 0, Play.std_slots(after))
	var six := sorcerer(6, "2014", [[4, 0], [3, 0], [3, 0]])
	S.make_slot(six, 4)
	Play.set_used(six, "slot:4", 1)
	after = Refresh.merge(JSON.parse_string(JSON.stringify(six)), sorcerer(6, "2014", [[4, 0], [3, 0], [3, 0]]))
	ok("…a made slot of a level with none of its own, cast: still gone after a refresh", left(after) == [4, 3, 3, 0], Play.std_slots(after))
	var up: Dictionary = JSON.parse_string(JSON.stringify(six))
	load("res://core/level_up.gd")._set_slots(up, {"pact": null, "standard": [{"level": 1, "max": 4}, {"level": 2, "max": 3}, {"level": 3, "max": 3}, {"level": 4, "max": 1}]})
	ok("…level 7 brings a level 4 slot of its own: that one's there, the made one still spent", left(up) == [4, 3, 3, 1], Play.std_slots(up))
	up = JSON.parse_string(JSON.stringify(s))
	load("res://core/level_up.gd")._set_slots(up, {"pact": null, "standard": [{"level": 1, "max": 4}, {"level": 2, "max": 3}, {"level": 3, "max": 3}, {"level": 4, "max": 2}]})
	ok("…five of five spent: a level-up gives none back", left(up)[0] == 0, Play.std_slots(up))
	Play.short_rest(s)
	ok("a short rest leaves it", int(Play.std_slots(s)[0].max) == 5)
	Play.long_rest(s)
	ok("a long rest: the level's own four, all there", left(s) == [4, 3, 3, 1], left(s))
	S.make_slot(s, 1)
	ok("made, then not used after all: gone", S.undo(s, S.make_slot(s, 2)).ends_with("is gone again)") and left(s) == [5, 3, 3, 1], left(s))

static func druid(lv: int, slots: Array, spent: int, y := "2024") -> Dictionary:
	return pc("Druid", lv, y, ["Wild Resurgence"] + (["Archdruid"] if lv >= 20 else []), slots, {"Wild Shape": [4 if lv >= 17 else (3 if lv >= 6 else 2), spent]})

func _wild() -> void:
	var d := druid(5, [[4, 4], [3, 1], [2, 0]], 0)
	ok("a use into a level 1 slot", S.wild(d).one and S.wild(d).slot.is_empty() and S.wild_slot(d).begins_with("A level 1 slot") and left(d) == [1, 2, 2] and used(d, "Wild Shape") == 1, left(d))
	ok("…once until a long rest", not S.wild(d).one and S.wild_slot(d) == "")
	ok("a slot into a use: not while one is left", S.wild_use(d) == "")
	Play.set_used(d, Play.wild_key(d), 2)
	ok("…with none: the lowest slot", S.wild_use(d).begins_with("A level 1 slot spent") and left(d) == [0, 2, 2] and used(d, "Wild Shape") == 1, left(d))
	Play.long_rest(d)
	ok("a long rest: once more", S.wild(d).one)
	ok("not before level 5, nor in 2014", S.wild(druid(4, [[4, 0]], 0)).is_empty() and S.wild(druid(5, [[4, 0]], 0, "2014")).is_empty())
	var a := druid(20, [[4, 0], [3, 0], [3, 0], [3, 1], [3, 0], [2, 0], [2, 0], [1, 0], [1, 0]], 1)
	ok("Nature Magician: 1 to 3 uses with three left", S.wild(a).mage == [1, 2, 3], S.wild(a).mage)
	ok("…two into a level 4 slot, once", S.mage(a, 2).begins_with("A level 4 slot for 2 uses") and left(a)[3] == 3 and used(a, "Wild Shape") == 3 and S.wild(a).mage.is_empty() and S.mage(a, 1) == "", left(a))

func _win() -> Node:
	for n in root.get_children():
		if n.name.begins_with("SlotsBack") and not n.is_queued_for_deletion():
			return n
	return null

func _in(nm: String) -> Control:
	var w := _win()
	return w.find_child(nm, true, false) if w != null else null

func _window() -> void:
	var w := wizard(5, "2024", [[4, 3], [3, 2], [2, 2]])
	var got := []
	var go := func(): got.append(await load("res://ui/slots_back.gd").ask(self, {}, w, "Arcane Recovery"))
	go.call()
	await _frames()
	ok("the window: the level 3 picked already, its first spent diamond", _label("3 of 3 levels picked") != null and _label("Get 1 slot back") != null and _label("1 of 4 left") != null and _label("none of 2 left") != null)
	tap(_in("Pip_2_1"))
	await _frames()
	tap(_in("Pip_1_1"))
	await _frames()
	ok("a tap on a level 2, then a level 1: those instead", _win()._picked == {2: 1, 1: 1} and _label("Get 2 slots back") != null, _win()._picked)
	tap(_in("Pip_1_0"))
	await _frames()
	ok("one still yours: nothing to tap", _win()._picked == {2: 1, 1: 1})
	tap(_in("Pip_1_1"))
	await _frames()
	ok("a tap on one coming back lets it go", _win()._picked == {2: 1} and _label("2 of 3 levels picked") != null, _win()._picked)
	tap(_in("Go"))
	await _frames()
	ok("Get 1 slot back: what was picked", got == [{"picked": {2: 1}}] and _win() == null, got)

func _rest() -> void:
	var net = Net.get_net(self)
	net.role = ""
	net.fight = {}
	var w := wizard(5, "2024", [[4, 3], [3, 2], [2, 2]])
	net.ch = w
	var sh = load("res://ui/sheet.gd").new().setup(w)
	root.add_child(sh)
	await _frames()
	ok("a button by the counter on the sheet", sh.find_child("SlotsBackUse", true, false) != null)
	sh._finish_short_rest({"rolls": [], "hp": 0})
	await _frames()
	ok("a short rest ends: it asks", _win() != null)
	tap(_in("Cancel"))
	await _frames()
	ok("Not now: nothing used, the button still there", _win() == null and used(w, "Arcane Recovery") == 0 and sh.find_child("SlotsBackUse", true, false) != null)
	tap(sh.find_child("SlotsBackUse", true, false))
	await _frames()
	tap(_in("Go"))
	await _frames(8)
	ok("…from it later: the level 3 back, said on the sheet, and the button gone", left(w) == [1, 1, 1] and used(w, "Arcane Recovery") == 1 and sh.find_child("SlotsBackUse", true, false) == null and _label_with("A level 3 slot back.") != null, left(w))
	sh._finish_short_rest({"rolls": [], "hp": 0})
	await _frames()
	ok("the next short rest doesn't ask", _win() == null)
	sh.queue_free()
	await _frames()

func _turn_ui(me: Dictionary) -> Node:
	var ui = load("res://ui/turn_ui.gd").new()
	root.add_child(ui)
	ui.set_character(me, "obsidian")
	ui.active = true
	await _frames()
	return ui

func _fight() -> void:
	var net = Net.get_net(self)
	for y in ["2024", "2014"]:
		var s := sorcerer(5, y, [[4, 4], [3, 3], [2, 0]], 2)
		table_of(net, s)
		net.lock_off = false
		var ui = await _turn_ui(s)
		var row: Array = Bonus.options(s, Rules.compute(s)).filter(func(e): return e.name == "Font of Magic")
		ok(y + ": one row in the bonus actions", row.size() == 1 and row[0].btns == ["Choose ›"] and row[0].ok, row)
		ui._bonus_do(row[0], "Choose ›")
		await _frames()
		ok("…its window, the level 2 slot picked", _label("Make a level 2 slot") != null and _label("3 of 5 points") != null and _label("A SLOT INTO POINTS (%s)" % ("FREE" if y == "2024" else "A BONUS ACTION")) != null)
		tap(_in("Go"))
		await _frames()
		ok("…made: the bonus action used", left(s) == [0, 1, 2] and net.my_turn().bonus == true and used(s, "Sorcery Points") == 5, [left(s), net.my_turn()])
		ui.font_magic()
		await _frames()
		if y == "2024":
			ok("…again this turn: only a slot into points, free", _in("Make_1") == null and _in("NoMake_1") != null and _in("Give_slot2") != null)
			tap(_in("Give_slot2"))
			await _frames()
			tap(_in("Go"))
			await _frames()
			ok("…+2 points, and the turn says nothing of it", left(s) == [0, 0, 2] and used(s, "Sorcery Points") == 3 and net.my_turn().did.size() == 1, net.my_turn().did)
			Play.set_used(s, "slot:2", 2)
			Play.set_used(s, Bonus.sorcery(s).key, 5)
		else:
			ok("…again this turn: the turn lock, as both take it", _win() == null)
		var said: String = ui._bonus_undo()
		ok("…Not used after all: the points back, the slot spent again", said.contains("3 sorcery points") and left(s) == [0, 0, 2] and used(s, "Sorcery Points") == 2, [said, left(s)])
		ui.queue_free()
		await _frames()

func _wild_table() -> void:
	var net = Net.get_net(self)
	var d := druid(5, [[4, 0], [3, 0], [2, 0]], 2)
	table_of(net, d)
	net.lock_off = false
	var ui = await _turn_ui(d)
	var row: Array = Bonus.options(d, Rules.compute(d)).filter(func(e): return e.name == "Wild Shape")
	ok("no Wild Shape left: a slot for one, on its row", row.size() == 1 and row[0].btns == ["Choose ›", "+1 for a level 1 slot"] and row[0].ok, row)
	ui._bonus_do(row[0], "+1 for a level 1 slot")
	await _frames()
	ok("…a tap does it, no action used", used(d, "Wild Shape") == 1 and left(d) == [3, 3, 2] and not net.my_turn().get("bonus", false), net.my_turn())
	Play.set_used(d, Play.wild_key(d), 2)
	ui._bonus_do(row[0], "+1 for a level 1 slot")
	await _frames()
	ok("…once on each of your turns", used(d, "Wild Shape") == 2 and left(d) == [3, 3, 2])
	ui._close_pop()
	ui.wild_trade()
	await _frames()
	ok("…and its window says so", _in("NoWildUse") != null and _label("A slot into a Wild Shape: once on each of your turns.") != null)
	tap(_in("Cancel"))
	await _frames()
	Play.set_used(d, Play.wild_key(d), 0)
	ui.wild_trade()
	await _frames()
	tap(_in("WildSlot"))
	await _frames()
	ok("a Wild Shape into a level 1 slot, from the window", left(d) == [4, 3, 2] and used(d, "Wild Shape") == 1, left(d))
	ui.queue_free()
	await _frames()
