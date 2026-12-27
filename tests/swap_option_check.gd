# One option given up for another as a class goes up a level (core/swap_option.gd, ui/level_up.gd _swap_part):
# invocations in both years, 2024's Metamagic and a 2024 fighter's own style; what goes, what comes, taking the
# level back, and a Refresh.
#   godot --headless --path app -s res://tests/swap_option_check.gd
extends SceneTree

const Maker := preload("res://core/maker.gd")
const Swap := preload("res://core/swap_option.gd")
const LevelUp := preload("res://core/level_up.gd")
const Multi := preload("res://core/multiclass.gd")
const Metamagic := preload("res://core/metamagic.gd")
const U := preload("res://core/util.gd")
const Book := preload("res://core/my_book.gd")
const BP := preload("res://core/book_page.gd")
const W := preload("res://ui/level_up.gd")

var fails := 0
var n_checks := 0

func ok(what: String, cond: bool, got = null) -> void:
	n_checks += 1
	if not cond:
		fails += 1
		print("FAIL ", what, "  got: ", got)

func _initialize() -> void:
	_run.call_deferred()

# One of this class and level: picks is {level: {key: [ids]}}.
func _one(y: String, cn: String, lv: int, picks := {}, more := {}) -> Dictionary:
	var c := {"year": y, "class": cn, "species": "Human", "id": "swap", "picks": picks.get(1, {})}
	c.merge(more, true)
	var ch := Maker.make(c)
	for l in range(2, lv + 1):
		Maker.level(ch, {"class": cn, "picks": picks.get(l, {})})
	return ch

func _up(ch: Dictionary, swap: Dictionary, picks := {}, ci := 0) -> Dictionary:
	return LevelUp.apply(ch, ci, {"die": 4, "how": "avg", "picks": picks, "swap": swap})

func _names(ch: Dictionary, source := "Eldritch Invocations") -> Array:
	return ch.features.filter(func(f): return f.source == source).map(func(f): return f.name)

func _from(ch: Dictionary, list: String, source: String) -> Array:
	return ch[list].filter(func(x): return str(x.get("source", "")) == source)

func _ids(list: Array) -> Array:
	return list.map(func(e): return e.id)

func _sheet(ch: Dictionary) -> String:
	return JSON.stringify([ch.features, ch.modifiers, ch.resources, ch.spells, ch.classes, ch.hp, ch.get("spellSlots")])

# Every one for every other, there and back: how many there are stays right, and − gives back the same sheet.
func _all_ways(y: String, cn: String, lv: int, source: String, picks := {}) -> void:
	var ch := _one(y, cn, lv, picks)
	var was := _sheet(ch)
	var ways := 0
	var bad := []
	for m in Swap.mine(ch, 0):
		if m.why != "":
			continue
		for e in Swap.instead(ch, 0, lv + 1, m.id):
			ways += 1
			var a: Dictionary = ch.duplicate(true)
			var plain: Dictionary = ch.duplicate(true)
			var before := JSON.stringify(a)
			Swap.done(a, 0, Swap.good(a, 0, lv + 1, {"gone": m.id, "new": e.id}))
			if JSON.stringify(a) != before:
				bad.append("looking changed it: %s, %s" % [m.id, e.id])
			_up(a, {"gone": m.id, "new": e.id})
			_up(plain, {})
			if _names(a, source).size() != _names(plain, source).size():
				bad.append("%s for %s: %s" % [m.id, e.id, _names(a, source)])
			if not _names(a, source).any(func(n): return Swap.base(n) == e.id):
				bad.append("no %s" % e.id)
			a = JSON.parse_string(JSON.stringify(a))  # saved and opened again
			LevelUp.undo(a, 0)
			if _sheet(JSON.parse_string(JSON.stringify(a))) != _sheet(JSON.parse_string(JSON.stringify(ch))):
				bad.append("back: %s for %s" % [m.id, e.id])
	ok("%s %s %d: every swap, there and back (%d)" % [y, cn, lv, ways], ways > 0 and bad.is_empty() and was == _sheet(ch), bad.slice(0, 6))

func _run() -> void:
	# 2014: what it brought goes, what the new one brings comes.
	var ch := _one("2014", "Warlock", 5, {2: {"invocations": ["Agonizing Blast", "Beguiling Influence"]}, 5: {"invocations": ["Devil's Sight"]}})
	ok("2014: three to choose from", _ids(Swap.mine(ch, 0)) == ["Agonizing Blast", "Beguiling Influence", "Devil's Sight"], Swap.mine(ch, 0))
	ok("not the pact boon, and not one they have", not _ids(Swap.instead(ch, 0, 6, "Devil's Sight")).any(func(x): return x in ["Pact of the Tome", "Pact of the Blade", "Devil's Sight", "Agonizing Blast"]))
	ok("nor one of a higher level", not "Witch Sight" in _ids(Swap.instead(ch, 0, 6, "Devil's Sight")) and "Mire the Mind" in _ids(Swap.instead(ch, 0, 6, "Devil's Sight")))
	var was := _sheet(ch)
	var rec := _up(ch, {"gone": "Beguiling Influence", "new": "Armor of Shadows"})
	ok("Armor of Shadows instead", _names(ch).has("Armor of Shadows") and not _names(ch).has("Beguiling Influence") and _names(ch).size() == 3, _names(ch))
	ok("its skills go, the spell comes", _from(ch, "modifiers", "Beguiling Influence").is_empty() and _from(ch, "spells", "Armor of Shadows").size() == 1)
	ok("only its own went", _from(ch, "modifiers", "Agonizing Blast").size() == 1 and _from(ch, "modifiers", "Devil's Sight").size() == 1)
	ok("the record says it", rec.get("swap", {}).get("gone") == "Beguiling Influence" and rec.swap.new == "Armor of Shadows")
	LevelUp.undo(ch, 0)
	ok("− puts it back where it was", _sheet(ch) == was)
	# Again a level later: the one that came can go.
	_up(ch, {"gone": "Beguiling Influence", "new": "Armor of Shadows"})
	_up(ch, {"gone": "Armor of Shadows", "new": "Misty Visions"}, {"invocations": ["Eldritch Sight"]})
	ok("twice, and the level's own beside it", _names(ch) == ["Agonizing Blast", "Devil's Sight", "Misty Visions", "Eldritch Sight"] and _from(ch, "spells", "Armor of Shadows").is_empty(), _names(ch))
	LevelUp.undo(ch, 0)
	LevelUp.undo(ch, 0)
	ok("and both levels back", _sheet(ch) == was)
	# What the rules don't allow is left out: the level itself still goes.
	for bad in [{"gone": "Devil's Sight", "new": "Witch Sight"}, {"gone": "Mask of Many Faces", "new": "Misty Visions"}, {"gone": "Devil's Sight", "new": ""}, {"gone": "Devil's Sight", "new": "Agonizing Blast"}]:
		var c2: Dictionary = ch.duplicate(true)
		var r2 := _up(c2, bad)
		ok("not allowed: %s" % bad, not r2.has("swap") and _names(c2) == _names(ch) and int(c2.classes[0].level) == 6)
	# At 3 the pact boon taken with the level opens its own.
	var three := _one("2014", "Warlock", 2, {2: {"invocations": ["Agonizing Blast", "Devil's Sight"]}})
	ok("nothing to swap at 2: none were known", Swap.mine(_one("2014", "Warlock", 1), 0).is_empty())
	ok("the Tome's own only with the Tome", not "Book of Ancient Secrets" in _ids(Swap.instead(three, 0, 3, "Devil's Sight")) and "Book of Ancient Secrets" in _ids(Swap.instead(three, 0, 3, "Devil's Sight", ["Pact of the Tome"])))
	_up(three, {"gone": "Devil's Sight", "new": "Book of Ancient Secrets", "picks": {"tome_rituals": ["Identify", "Alarm"]}}, {"pact": ["Pact of the Tome"]})
	ok("with its two rituals", _from(three, "spells", "Book of Ancient Secrets").map(func(x): return x.name) == ["Identify", "Alarm"], _from(three, "spells", "Book of Ancient Secrets").map(func(x): return x.name))

	# 2024: one that another needs stays.
	var blade := _one("2024", "Warlock", 6, {1: {"invocations": ["Pact of the Blade"]}, 2: {"invocations": ["Agonizing Blast", "Devil's Sight"], "for_agonizing": ["Eldritch Blast"]}, 5: {"invocations": ["Thirsting Blade", "Eldritch Smite"]}}, {"cantrips": ["Eldritch Blast", "Chill Touch"]})
	var why := {}
	for m in Swap.mine(blade, 0):
		why[m.id] = m.why
	ok("Pact of the Blade stays while another needs it", why.get("Pact of the Blade", "") in ["Thirsting Blade needs it", "Eldritch Smite needs it"] and why.get("Thirsting Blade") == "" and why.get("Devil's Sight") == "", why)
	ok("and can't go", Swap.good(blade, 0, 7, {"gone": "Pact of the Blade", "new": "Misty Visions"}).is_empty())
	ok("one that needs what goes isn't offered", not "Lifedrinker" in _ids(Swap.instead(_one("2024", "Warlock", 8, {1: {"invocations": ["Pact of the Blade"]}, 2: {"invocations": ["Devil's Sight", "Misty Visions"]}, 5: {"invocations": ["Mask of Many Faces", "Fiendish Vigor"]}, 7: {"invocations": ["Otherworldly Leap"]}}), 0, 9, "Pact of the Blade")))
	# The same one for another cantrip (2024's repeatable ones).
	var cans: Array = Maker._for_cantrips(blade, "2024", "Agonizing Blast")
	ok("another cantrip to put it on", cans.size() > 0 and "Agonizing Blast" in _ids(Swap.instead(blade, 0, 7, "Agonizing Blast")), cans)
	var q := Swap.inner(blade, 0, "Agonizing Blast", "Agonizing Blast")
	ok("asked which, without the one it was on", q.size() == 1 and q[0].from.size() > 0 and not "Eldritch Blast" in _ids(q[0].from) and q[0].pick.size() == 1, q)
	if cans.size():
		_up(blade, {"gone": "Agonizing Blast", "new": "Agonizing Blast"})
	else:
		cans = [""]
	var ag: Array = blade.features.filter(func(f): return f.name.begins_with("Agonizing Blast"))
	ok("it's on the other one now", ag.size() == 1 and ag[0].of == cans[0] and _from(blade, "modifiers", "Agonizing Blast").map(func(m): return m.type) == [str(cans[0]).to_lower().replace(" ", "-")], ag)
	# The Book of Shadows and what came with Lessons go with them.
	for marked in [true, false]:
		var tome := _one("2024", "Warlock", 2, {1: {"invocations": ["Pact of the Tome"], "tome": ["Guidance", "Fire Bolt", "Mending"], "tome_rituals": ["Find Familiar", "Identify"]}, 2: {"invocations": ["Devil's Sight", "Lessons of the First Ones"], "lessons": ["Magic Initiate (Cleric)"]}}, {"background": "Soldier"})
		if not marked:
			for sp in tome.spells:
				sp.erase("of")
		var had: Array = tome.spells.map(func(x): return x.name)
		var full := _sheet(tome)
		_up(tome, {"gone": "Pact of the Tome", "new": "Misty Visions"})
		var left: Array = tome.spells.map(func(x): return x.name)
		ok("the book goes with the pact (marked %s)" % marked, had.filter(func(n): return not n in left).size() == 5 and not ["Guidance", "Fire Bolt", "Mending", "Find Familiar", "Identify"].any(func(n): return n in left), [had, left])
		LevelUp.undo(tome, 0)
		ok("and comes back", _sheet(tome) == full)
		_up(tome, {"gone": "Lessons of the First Ones", "new": "Misty Visions"})
		ok("the feat and its spells go with Lessons", _names(tome, "Lessons of the First Ones").is_empty() and _from(tome, "spells", "Magic Initiate (Cleric)").is_empty())
		LevelUp.undo(tome, 0)
		ok("and come back", _sheet(tome) == full)
	var les := _one("2024", "Warlock", 2, {2: {"invocations": ["Lessons of the First Ones", "Devil's Sight"], "lessons": ["Skilled"], "lesson_skills": ["stealth", "survival", "medicine"]}})
	ok("Lessons for Lessons, another feat", not "Skilled" in _ids(Swap.inner(les, 0, "Lessons of the First Ones", "Lessons of the First Ones")[0].from))
	_up(les, {"gone": "Lessons of the First Ones", "new": "Lessons of the First Ones", "picks": {"lessons": ["Alert"]}})
	ok("Alert now, and Skilled's three gone", _names(les, "Lessons of the First Ones") == ["Alert"] and _from(les, "modifiers", "Lessons of the First Ones").is_empty() and _from(les, "modifiers", "Alert").size() == 1, _names(les, "Lessons of the First Ones"))

	# A spell they had always ready already, that Lessons' feat only gave a free casting: that goes, the spell stays.
	var its: Dictionary = _from(_one("2024", "Warlock", 2, {2: {"invocations": ["Lessons of the First Ones", "Devil's Sight"], "lessons": ["Magic Initiate (Cleric)"]}}, {"background": "Soldier"}), "spells", "Magic Initiate (Cleric)").filter(func(x): return x.get("uses") != null)[0]
	var had2 := _one("2024", "Warlock", 1, {}, {"background": "Soldier"})
	had2.spells.append(its.merged({"source": "Cleric", "uses": null, "levelUp": ""}, true))
	Maker.level(had2, {"class": "Warlock", "picks": {"invocations": ["Lessons of the First Ones", "Devil's Sight"], "lessons": ["Magic Initiate (Cleric)"]}})
	var row := func() -> Dictionary: return had2.spells.filter(func(x): return x.name == its.name)[0]
	ok("the feat's free casting is on the spell they had", row.call().source == "Cleric" and row.call().get("uses") != null, row.call())
	var with_it := _sheet(had2)
	_up(had2, {"gone": "Lessons of the First Ones", "new": "Misty Visions"})
	ok("…it goes with Lessons, the spell stays", row.call().get("uses") == null and not row.call().has("usesBy") and row.call().alwaysPrepared, row.call())
	LevelUp.undo(had2, 0)
	ok("…and comes back", _sheet(had2) == with_it, row.call())

	# Metamagic: 2024's only.
	var sorc := _one("2024", "Sorcerer", 4)
	var known: Array = _names(sorc, "Metamagic")
	var other: String = _ids(Swap.instead(sorc, 0, 5, known[0])).filter(func(n): return n.get_slice(" ", 0) in Metamagic.NAMES)[0]
	_up(sorc, {"gone": known[0], "new": other})
	ok("a Metamagic option for another", _names(sorc, "Metamagic").size() == 2 and other in _names(sorc, "Metamagic") and not known[0] in _names(sorc, "Metamagic"), _names(sorc, "Metamagic"))
	ok("and it's what they can use", other.get_slice(" ", 0) in Metamagic.known(sorc) and not known[0].get_slice(" ", 0) in Metamagic.known(sorc), Metamagic.known(sorc))
	ok("2014's stay", Swap.mine(_one("2014", "Sorcerer", 4), 0).is_empty())

	# A fighter's own style, 2024.
	var f := _one("2024", "Fighter", 6, {1: {"style": ["Defense"]}})
	_up(f, {"gone": "Defense", "new": "Archery"}, {"style": ["Great Weapon Fighting"]})
	ok("Archery for Defense, and the Champion's second", _names(f, "Fighting Style") == ["Archery", "Great Weapon Fighting"] and _from(f, "modifiers", "Defense").is_empty() and _from(f, "modifiers", "Archery").size() == 1, _names(f, "Fighting Style"))
	ok("only their own can go again", _ids(Swap.mine(f, 0)) == ["Archery"], _ids(Swap.mine(f, 0)))
	ok("not 2014's, nor a paladin's", Swap.mine(_one("2014", "Fighter", 3), 0).is_empty() and Swap.mine(_one("2024", "Paladin", 3), 0).is_empty())
	var both := _one("2024", "Paladin", 2, {2: {"style": ["Dueling"]}}, {"scores": {"str": 15, "dex": 13, "con": 13, "int": 8, "wis": 10, "cha": 14}})
	Maker.level(both, {"class": "Fighter", "picks": {"style": ["Archery"]}})
	var fi := Multi.names(both).find("Fighter")
	ok("a paladin who took fighter: the fighter's", fi == 1 and _ids(Swap.mine(both, fi)).size() == 1 and _ids(Swap.mine(both, fi)) == _names(both, "Fighting Style").slice(-1), [_ids(Swap.mine(both, fi)), _names(both, "Fighting Style")])

	# D&D Beyond's own are changed there; a class taken here is done again by a Refresh, with its swap.
	var imp := _one("2024", "Paladin", 2)
	imp.erase("made")
	ok("not for D&D Beyond's own class", Swap.mine(imp, 0).is_empty())
	var ddb: Dictionary = imp.duplicate(true)
	ddb.levelUps = []
	for sw in [{}, {}, {"gone": "Devil's Sight", "new": "Misty Visions"}]:
		var j := Multi.names(imp).find("Warlock")
		LevelUp.apply(imp, j, {"die": 4, "how": "avg", "join": "Warlock" if j < 0 else "", "swap": sw, "picks": {"invocations": ["Eldritch Mind"] if j < 0 else ["Devil's Sight", "Fiendish Vigor"]}})
	ok("a warlock taken here", _names(imp) == ["Eldritch Mind", "Fiendish Vigor", "Misty Visions"], _names(imp))
	LevelUp.replay(imp, ddb)
	ok("the same after a Refresh", _names(ddb) == _names(imp) and _from(ddb, "modifiers", "Devil's Sight").is_empty() and _from(ddb, "spells", "Misty Visions").size() == 1, _names(ddb))
	LevelUp.undo(ddb, 1)
	ok("and − there too", _names(ddb) == ["Eldritch Mind", "Devil's Sight", "Fiendish Vigor"] and _from(ddb, "modifiers", "Devil's Sight").size() == 1, _names(ddb))

	_beside_a_feat()
	_the_rest()
	_all_ways("2014", "Warlock", 14, "Eldritch Invocations")
	_all_ways("2024", "Warlock", 11, "Eldritch Invocations", {2: {"invocations": ["Lessons of the First Ones", "Agonizing Blast"], "lessons": ["Magic Initiate (Wizard)"]}})
	_all_ways("2024", "Sorcerer", 9, "Metamagic")
	_all_ways("2024", "Fighter", 8, "Fighting Style")

	await _window()
	print("swap_option: %d checks, %d failed" % [n_checks, fails])
	quit(1 if fails else 0)

func _skills(ch: Dictionary) -> Array:
	return ch.modifiers.filter(func(m): return m.type == "proficiency" and m.source in ["Skilled", "Lessons of the First Ones"]).map(func(m): return m.subType)

# A feat at the same level: what it brings doesn't come a second time (the review, 2026-12-26).
func _beside_a_feat() -> void:
	for w in [["Defense", "Archery"], ["Archery", "Defense"]]:
		var f := _one("2024", "Fighter", 3, {1: {"style": [w[0]]}})
		var was := _sheet(f)
		var r := LevelUp.apply(f, 0, {"die": 6, "how": "avg", "feat": {"name": w[1], "text": ""}, "swap": {"gone": w[0], "new": w[1]}})
		ok("%s as the feat: not for %s too" % [w[1], w[0]], not r.has("swap") and _names(f, "Fighting Style") == w and _from(f, "modifiers", w[1]).size() == 1, _names(f, "Fighting Style"))
		LevelUp.undo(f, 0)
		ok("…and back", _sheet(f) == was)
		LevelUp.apply(f, 0, {"die": 6, "how": "avg", "feat": {"name": w[1], "text": ""}, "swap": {"gone": w[0], "new": "Great Weapon Fighting"}})
		ok("…another one is fine", _names(f, "Fighting Style").size() == 2 and "Great Weapon Fighting" in _names(f, "Fighting Style") and not w[0] in _names(f, "Fighting Style"), _names(f, "Fighting Style"))
	var lock := _one("2024", "Warlock", 3, {2: {"invocations": ["Devil's Sight", "Misty Visions"]}})
	var plain := _sheet(lock)
	LevelUp.apply(lock, 0, {"die": 5, "how": "avg", "feat": {"name": "Skilled", "text": ""}, "swap": {"gone": "Devil's Sight", "new": "Lessons of the First Ones", "picks": {"lessons": ["Skilled"]}}})
	var got := _skills(lock)
	ok("Skilled twice: six skills, none twice", got.size() == 6 and got.all(func(x): return got.count(x) == 1), got)
	LevelUp.undo(lock, 0)
	ok("…and back", _sheet(lock) == plain)
	LevelUp.apply(lock, 0, {"die": 5, "how": "avg", "feat": {"name": "Alert", "text": ""}, "swap": {"gone": "Devil's Sight", "new": "Lessons of the First Ones", "picks": {"lessons": ["Alert"]}}})
	ok("Alert as the feat: Lessons gives another", _from(lock, "modifiers", "Alert").size() == 1 and _names(lock, "Lessons of the First Ones").size() == 1 and not "Alert" in _names(lock, "Lessons of the First Ones"), _names(lock, "Lessons of the First Ones"))
	# The level's own Lessons, without a swap (Warlock 12: a feat and an invocation).
	var twelve := _one("2024", "Warlock", 11, {2: {"invocations": ["Devil's Sight", "Misty Visions"]}})
	LevelUp.apply(twelve, 0, {"die": 5, "how": "avg", "feat": {"name": "Alert", "text": ""}, "picks": {"invocations": ["Lessons of the First Ones"], "lessons": ["Alert"]}})
	ok("the level's own Lessons too", _from(twelve, "modifiers", "Alert").size() == 1 and _names(twelve, "Lessons of the First Ones").size() == 1, _names(twelve, "Lessons of the First Ones"))

func _the_rest() -> void:
	# A cantrip of the Book of Shadows that another invocation is for keeps the pact.
	var tome := _one("2024", "Warlock", 2, {1: {"invocations": ["Pact of the Tome"], "tome": ["Fire Bolt", "Guidance", "Mending"]}, 2: {"invocations": ["Agonizing Blast", "Devil's Sight"], "for_agonizing": ["Fire Bolt"]}}, {"cantrips": ["Eldritch Blast", "Chill Touch"]})
	var why := func(ch: Dictionary) -> String: return Swap.mine(ch, 0).filter(func(m): return m.id == "Pact of the Tome")[0].why
	ok("the Tome stays while its Fire Bolt is needed", why.call(tome) == "Agonizing Blast needs its Fire Bolt" and Swap.good(tome, 0, 3, {"gone": "Pact of the Tome", "new": "Misty Visions"}).is_empty(), why.call(tome))
	var r := _up(tome, {"gone": "Agonizing Blast", "new": "Agonizing Blast", "picks": {"for_agonizing": ["Eldritch Blast"]}})
	ok("…and may go once it's for another", why.call(tome) == "", why.call(tome))
	ok("the same one again is said with what it's for", Swap.said(r) == ["Agonizing Blast (Eldritch Blast)", "Agonizing Blast (Fire Bolt)"], Swap.said(r))

	# What was given up doesn't come back as the app's own pick; the player may still ask for it.
	for w in [["2024", "Warlock", 4, "Eldritch Invocations", {1: {"invocations": ["Pact of the Tome"]}, 2: {"invocations": ["Agonizing Blast", "Eldritch Mind"]}}, "Eldritch Mind", "Devil's Sight", "invocations"],
			["2014", "Warlock", 4, "Eldritch Invocations", {2: {"invocations": ["Agonizing Blast", "Devil's Sight"]}}, "Agonizing Blast", "Beast Speech", "invocations"],
			["2024", "Sorcerer", 9, "Metamagic", {}, "", "", "metamagic"], ["2024", "Fighter", 6, "Fighting Style", {1: {"style": ["Defense"]}}, "Defense", "Archery", "style"]]:
		var ch := _one(w[0], w[1], w[2], w[4])
		var gone: String = w[5] if w[5] != "" else _names(ch, w[3])[0]
		var new_one: String = w[6] if w[6] != "" else _ids(Swap.instead(ch, 0, w[2] + 1, gone))[-1]
		var again: Dictionary = ch.duplicate(true)
		_up(ch, {"gone": gone, "new": new_one})
		ok("%s %s: %s is gone, the app's pick is another" % [w[0], w[1], gone], new_one in _names(ch, w[3]) and not _names(ch, w[3]).any(func(n): return Swap.base(n) == gone), _names(ch, w[3]))
		_up(again, {"gone": gone, "new": new_one}, {w[7]: [gone]})
		ok("…the player may", gone in _names(again, w[3]), _names(again, w[3]))

	# An origin feat of the player's own book, by Lessons: with its numbers, and it goes with its level.
	var made := BP.build(BP.clean("feats", {"name": "Sure Grip", "year": "2024", "type": "origin", "up": [], "traits": [{"name": "x", "text": "You don't drop things.", "modifiers": [{"type": "bonus", "subType": "speed", "value": 5}], "uses": {"max": 1, "reset": "long"}}]}))
	Book.keep("feats", made.entry)
	var grip := func(ch: Dictionary) -> Array: return [_names(ch, "Lessons of the First Ones"), ch.modifiers.filter(func(m): return m.get("fillOf", "") == "Sure Grip").size(), ch.resources.filter(func(x): return x.name == "Sure Grip").size()]
	for sw in [{"gone": "Devil's Sight", "new": "Lessons of the First Ones", "picks": {"lessons": ["Sure Grip"]}}, {"gone": "Devil's Sight", "new": "Otherworldly Leap"}, {}]:
		var ch := _one("2024", "Warlock", 4, {2: {"invocations": ["Devil's Sight", "Misty Visions"]}})
		var was := _sheet(ch)
		_up(ch, sw, {} if sw.get("new") == "Lessons of the First Ones" else {"invocations": ["Lessons of the First Ones", "Fiendish Vigor"], "lessons": ["Sure Grip"]})
		ok("a book's feat by Lessons, swap %s" % sw.get("new", "none"), grip.call(ch) == [["Sure Grip"], 1, 1], grip.call(ch))
		var full := _sheet(ch)
		_up(ch, {"gone": "Lessons of the First Ones", "new": "Mask of Many Faces"})
		ok("…given up again: all of it goes", grip.call(ch) == [[], 0, 0], grip.call(ch))
		LevelUp.undo(ch, 0)
		ok("…and comes back", _sheet(ch) == full)
		LevelUp.undo(ch, 0)
		ok("…and goes with its level", _sheet(ch) == was, grip.call(ch))
	Book.take_out("feats", made.entry)

	# Lessons for Lessons: no question of the feat that goes.
	var les := _one("2024", "Warlock", 2, {2: {"invocations": ["Lessons of the First Ones", "Devil's Sight"], "lessons": ["Skilled"]}}, {"background": "Criminal"})
	var q := Swap.inner(les, 0, "Lessons of the First Ones", "Lessons of the First Ones")
	ok("Lessons for Lessons: which feat, nothing of Skilled", q.size() == 1 and q[0].key == "lessons" and q[0].pick.size() == 1 and not "Skilled" in _ids(q[0].from), q.map(func(a): return [a.key, a.pick]))
	_up(les, {"gone": "Lessons of the First Ones", "new": "Lessons of the First Ones"})
	ok("…one feat, no skills", _names(les, "Lessons of the First Ones").size() == 1 and _skills(les).is_empty(), [_names(les, "Lessons of the First Ones"), _skills(les)])

	# A Refresh where D&D Beyond hasn't got the one that went: nothing to swap, and not one too many.
	var imp := _one("2024", "Paladin", 2)
	imp.erase("made")
	var ddb: Dictionary = {}
	for sw in [{}, {}, {"gone": "Devil's Sight", "new": "Misty Visions"}]:
		var j := Multi.names(imp).find("Warlock")
		LevelUp.apply(imp, j, {"die": 4, "how": "avg", "join": "Warlock" if j < 0 else "", "swap": sw, "picks": {"invocations": ["Eldritch Mind"] if j < 0 else ["Devil's Sight", "Fiendish Vigor"]}})
		if ddb.is_empty() and int(imp.classes[1].level) == 2:
			ddb = imp.duplicate(true)
	for f in ddb.features:
		if f.name == "Devil's Sight":
			f.name = "Eldritch Spear"
	ddb.modifiers = ddb.modifiers.filter(func(m): return m.source != "Devil's Sight")
	for l in ["features", "modifiers", "resources", "spells"]:
		for e in ddb[l]:
			e.erase("levelUp")
	var bare := _names(ddb)
	LevelUp.replay(imp, ddb)
	ok("a Refresh without the one that went: no swap", int(ddb.classes[1].level) == 3 and _names(ddb) == bare and _from(ddb, "spells", "Misty Visions").is_empty() and Swap.said(ddb.levelUps[-1]).is_empty(), [_names(ddb), bare])
	LevelUp.undo(ddb, 1)
	ok("…and − there", _names(ddb) == bare and int(ddb.classes[1].level) == 2, _names(ddb))

	# 2014: Eldritch Sight's own Detect Magic, beside the ritual in the Book of Ancient Secrets.
	var old := _one("2014", "Warlock", 4, {2: {"invocations": ["Devil's Sight", "Misty Visions"]}, 3: {"pact": ["Pact of the Tome"]}})
	_up(old, {"gone": "Devil's Sight", "new": "Book of Ancient Secrets", "picks": {"tome_rituals": ["Detect Magic", "Identify"]}}, {"invocations": ["Eldritch Sight"]})
	ok("two Detect Magics, one at will and one as a ritual", old.spells.filter(func(x): return x.name == "Detect Magic").map(func(x): return x.source) == ["Book of Ancient Secrets", "Eldritch Sight"], old.spells.filter(func(x): return x.name == "Detect Magic").map(func(x): return x.source))

# The window, by its buttons.
func _window() -> void:
	var ch := _one("2024", "Warlock", 6, {1: {"invocations": ["Pact of the Blade"]}, 2: {"invocations": ["Devil's Sight", "Misty Visions"]}, 5: {"invocations": ["Thirsting Blade", "Repelling Blast"]}})
	ch["display"] = {"theme": "arcane", "pictureAsked": true}
	ch.identity["levelAsked"] = 7
	root.size = Vector2i(412, 900)
	var sh = load("res://ui/sheet.gd").new().setup(ch)
	root.add_child(sh)
	sh.size = Vector2(412, 900)
	for i in 6:
		await process_frame
	W.open_level(sh, 0)
	await _frames()
	var w = sh.find_child("LevelUpWindow", true, false).get_meta("w")
	ok("folded at first", _see("SwapOpen") != null and _see("SwapKeep") == null)
	var own: Array = w.st.picks.invocations.duplicate()
	await _tap("SwapOpen")
	ok("open: theirs, none given up yet", _see("Gone_Devil\'sSight".replace("'", "")) != null and _see("New_MistyVisions") == null and w._swap(LevelUp.plan(ch, 0)).is_empty())
	await _tap("Gone_PactoftheBlade")
	ok("Pact of the Blade stays, and says why", w.st.swap.gone == "" and w.v.find_children("*", "Label", true, false).any(func(l): return l.text.contains("needs it")))
	await _tap("Gone_DevilsSight")
	ok("what comes instead", w.st.swap.gone == "Devil's Sight" and _see("New_ArmorofShadows") != null and _see("New_DevilsSight") == null)
	await _tap("New_ArmorofShadows")
	ok("the level's own choice no longer has it", w.st.swap.new == "Armor of Shadows" and _see("Pick_ArmorofShadows") == null and _see("Pick_DevilsSight") != null, [own, w.st.picks])
	await _tap("SwapKeep")
	ok("Keep them all: as before", not w.st.swap.open and _see("Pick_ArmorofShadows") != null)
	await _tap("SwapOpen")
	await _tap("Gone_DevilsSight")
	await _tap("New_PactoftheTome")
	ok("a choice inside the new one", w.st.picks.has("swap_tome") and w.st.picks.swap_tome.size() == 3, w.st.picks)
	await _tap("Gone_DevilsSight")
	ok("a tap on the struck one keeps it", w.st.swap.gone == "" and not w.st.picks.has("swap_tome"))
	await _tap("Gone_DevilsSight")
	await _tap("New_Fiendishvigor".replace("vigor", "Vigor"))
	w.st.how = "avg"
	w.st.die = 5
	w._refill()
	await _frames()
	await _tap("LevelUpDo")
	ok("done with the level", int(ch.classes[0].level) == 7 and _names(ch).has("Fiendish Vigor") and not _names(ch).has("Devil's Sight") and _names(ch).size() == 6, _names(ch))
	ok("the record's own picks are the level's", ch.levelUps[-1].picks.keys().all(func(k): return not str(k).begins_with("swap_")), ch.levelUps[-1].picks)
	sh.queue_free()
	await _frames()
	# A feat at the same level: what it brings isn't offered for the swap.
	ch = _one("2024", "Fighter", 3, {1: {"style": ["Defense"]}})
	ch["display"] = {"theme": "arcane", "pictureAsked": true}
	ch.identity["levelAsked"] = 4
	sh = load("res://ui/sheet.gd").new().setup(ch)
	root.add_child(sh)
	sh.size = Vector2(412, 900)
	for i in 6:
		await process_frame
	W.open_level(sh, 0)
	await _frames()
	w = sh.find_child("LevelUpWindow", true, false).get_meta("w")
	await _tap("SwapOpen")
	ok("Archery may come for Defense", _see("New_Archery") != null)
	await _tap("New_Archery")
	w._pick("Archery")
	await _frames()
	ok("…not when it's the feat", _see("New_Archery") == null and _see("New_GreatWeaponFighting") != null and w._swap(LevelUp.plan(ch, 0)).is_empty(), w.st.swap)
	sh.queue_free()
	await _frames()

func _frames() -> void:
	for i in 4:
		await process_frame

func _see(name_: String) -> Control:
	var hit: Control = null
	for x in root.find_children(name_, "Control", true, false):
		if x.is_visible_in_tree() and not x.is_queued_for_deletion():
			hit = x
	return hit

func _tap(name_: String) -> void:
	var hit := _see(name_)
	ok("there's a " + name_, hit != null)
	if hit == null:
		return
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = down
		e.position = hit.size / 2.0
		e.global_position = hit.global_position + hit.size / 2.0
		hit.gui_input.emit(e)
	await _frames()
