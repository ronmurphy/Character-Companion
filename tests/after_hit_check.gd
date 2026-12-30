# What else a hit can do (core/after_hit.gd, ui/after_hit.gd; the user's pick A, 2026-12-25): the monk's Stunning Strike
# and Open Hand Technique, and a deflected attack thrown back, by both years' rules: who can when, the player's card,
# the DM's device's saves and what they leave on the creature, and when it ends. With tests/channel_check.gd's table
# and helpers. Through tests/all.sh (after_hit): it needs its own settings. -- OUT_DIR
extends "res://tests/channel_check.gd"

const AfterHit := preload("res://core/after_hit.gd")
const AfterUi := preload("res://ui/after_hit.gd")
const TargetPick := preload("res://ui/target_pick.gd")
const RP := preload("res://ui/roll_pad.gd")
const ALL := 96
const FIST := {"kind": "unarmed", "name": "Unarmed Strike"}

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	out = args[0] if args.size() else "/tmp"
	_who_can()
	_until()
	await _dm_card()
	await _ask_side()
	await _deflect()
	if ran != ALL:
		print("FAIL %d checks ran, not %d: one crashed on the way (or ALL is old)" % [ran, ALL])
		failed += 1
	print("after_hit: %d failed" % failed)
	quit(1 if failed else 0)

static func monk(lv := 5, year := "2024", names := ["Stunning Strike", "Open Hand Technique"], used := 0, items := []) -> Dictionary:
	var pts := "Focus Points" if year == "2024" else "Ki Points"
	return hero("Monk", lv, items, year, {"features": names.map(func(n): return {"name": n, "kind": "class"}),
		"abilities": {"str": {"base": 10}, "dex": {"base": 18}, "con": {"base": 12}, "wis": {"base": 16}},
		"resources": [{"name": pts, "max": lv, "used": used, "reset": "short"}]})

static func _names(g: Array) -> Array:
	var l := []
	for x in g:
		l.append_array((x.opts as Array).map(func(o): return o.p))
	return l

# ---------- who can, with what, when ----------

func _who_can() -> void:
	var m := monk()
	var staff := {"kind": "weapon", "name": "Quarterstaff", "monk": true}
	var axe := {"kind": "weapon", "name": "Greataxe"}
	var bow := {"kind": "weapon", "name": "Shortbow", "ranged": true}
	var on := {"turns": true}
	ok("2024: an Unarmed Strike or a Monk weapon", _names(AfterHit.groups(m, FIST, on)) == ["Stun"] and _names(AfterHit.groups(m, staff, on)) == ["Stun"] and AfterHit.groups(m, axe, on).is_empty() and AfterHit.groups(m, bow, on).is_empty())
	ok("…a thrown Monk weapon too, and nothing on a spell's hit", _names(AfterHit.groups(m, staff, on.merged({"far": true}))) == ["Stun"] and AfterHit.groups(m, {"kind": "spell", "name": "Fire Bolt"}, on).is_empty())
	ok("…once a turn", AfterHit.groups(m, FIST, on.merged({"stunned": true})).is_empty())
	var o: Dictionary = AfterHit.groups(m, FIST, on)[0]
	ok("the price and what's left are on it; DC 8 + 3 + 3; a CON save", o.head == "For a focus point (5 left) · once a turn" and o.opts[0].dc == 14 and o.opts[0].save == "con", o)
	var old := monk(5, "2014")
	ok("2014: any melee weapon, as often as there's ki", _names(AfterHit.groups(old, axe, on.merged({"stunned": true}))) == ["Stun"] and AfterHit.groups(old, FIST, on)[0].head == "For a ki point (5 left)")
	ok("…not a bow, nor a thrown weapon", AfterHit.groups(old, bow, on).is_empty() and AfterHit.groups(old, staff, on.merged({"far": true})).is_empty())
	ok("no points, or no feature: nothing", AfterHit.groups(monk(5, "2024", ["Stunning Strike"], 5), FIST, on).is_empty() and AfterHit.groups(monk(5, "2024", []), FIST, on).is_empty())
	var fl := on.merged({"flurry": true})
	ok("Open Hand: on a Flurry of Blows hit; 2024 topples, pushes or addles", _names(AfterHit.groups(m, FIST, fl)) == ["Stun", "Topple", "Push", "Addle"], AfterHit.groups(m, FIST, fl))
	ok("…2014: no reactions in Addle's place", _names(AfterHit.groups(old, FIST, fl)) == ["Stun", "Topple", "Push", "NoReact"])
	ok("…free: with no points left too", _names(AfterHit.groups(monk(5, "2024", ["Stunning Strike", "Open Hand Technique"], 5), FIST, fl)) == ["Topple", "Push", "Addle"])
	ok("…with no fight there's no turn to count by: offered, and it says so", str(AfterHit.groups(m, FIST, {})[1].head).contains("if it's Flurry of Blows'"), AfterHit.groups(m, FIST, {}))
	var all: Array = AfterHit.groups(m, FIST, fl)
	ok("in a sentence", AfterHit.sentence("the Bandit", [all[0].opts[0], all[1].opts[0]]) == "The Bandit saves against your DC 14: CON or Stunned until your next turn starts, DEX or Prone. A CON save made still halves its Speed, and the next attack on it has advantage.", AfterHit.sentence("the Bandit", [all[0].opts[0], all[1].opts[0]]))
	ok("…2014's stun lasts to the end of your next turn, with nothing for a save made", AfterHit.sentence("It", AfterHit.groups(old, FIST, on)[0].opts) == "It saves against your DC 14: CON or Stunned until your next turn ends.", AfterHit.sentence("It", AfterHit.groups(old, FIST, on)[0].opts))
	var c := AfterHit.clean({"on": "x".repeat(40), "do": [{"p": "Stun", "dc": 99, "y24": true}, {"p": "Stun", "dc": 3}, {"p": "Doom"}, "x", {"p": "Push", "dc": 12}]})
	ok("from a message: only what it may be, each once", c == {"on": "x".repeat(16), "do": [{"p": "Stun", "dc": 30, "y24": true}, {"p": "Push", "dc": 12, "y24": false}]} and AfterHit.clean({"do": []}).is_empty() and AfterHit.clean("x").is_empty(), c)

# ---------- when they end ----------

func _stun_on(f: Dictionary, till: String, uid := "h1") -> void:
	Fight.set_cond(f, "g1", "Stunned", true)
	Fight._cond_of(Fight.entry(f, "g1"), "Stunned")["uid"] = uid
	Fight.mast_put(f, "g1", {"p": "Stun", "by": "eri", "uid": uid, "till": till})

func _until() -> void:
	var stunned := func(f: Dictionary) -> bool: return not Fight._cond_of(Fight.entry(f, "g1"), "Stunned").is_empty()
	var f := fight3()
	_stun_on(f, "start")
	for i in 3:
		Fight.next(f)
	var there: bool = stunned.call(f)
	var r := Fight.next(f)
	ok("2024: Stunned through its own turn, gone as Eri's next turn starts, and said", there and str(f.cur) == "eri" and not stunned.call(f) and r.expired.map(func(x): return [x.id, x.n]) == [["g1", "Stunned"]] and not Fight.entry(f, "g1").has("mast"), [there, r, Fight.entry(f, "g1")])
	f = fight3()
	_stun_on(f, "end")
	for i in 4:
		Fight.next(f)
	there = stunned.call(f)
	r = Fight.next(f)
	ok("2014: through Eri's next turn, gone as it ends", there and str(f.cur) == "g1" and not stunned.call(f) and r.expired.size() == 1, [there, r])
	f = fight3()
	f.cur = "holt"
	_stun_on(f, "end")
	for i in 2:
		Fight.next(f)
	there = stunned.call(f) and str(f.cur) == "eri"
	Fight.next(f)
	ok("…from an opportunity attack on someone else's turn: the same next turn", there and not stunned.call(f), Fight.entry(f, "g1"))
	f = fight3()
	_stun_on(f, "start")
	var held := Fight.holds_of(Fight.entry(f, "g1"), "Stunned")
	Fight._cond_of(Fight.entry(f, "g1"), "Stunned")["uid"] = "other"
	Fight.hold_two(Fight.entry(f, "g1"), "Stunned", held)
	for i in 4:
		Fight.next(f)
	ok("stunned by something else as well: that one stays", stunned.call(f) and Fight.holds_of(Fight.entry(f, "g1"), "Stunned").size() == 1, Fight.entry(f, "g1"))
	f = fight3()
	_stun_on(f, "start")
	Fight.set_cond(f, "g1", "Stunned", false)
	for i in 3:
		Fight.next(f)
	ok("the DM took it off before: nothing more is said", Fight.next(f).expired.is_empty())
	f = fight3()
	_stun_on(f, "start")
	Fight.remove(f, "eri")
	var before: bool = stunned.call(f)
	var turns := 0
	while stunned.call(f) and turns < 6:
		Fight.next(f)
		turns += 1
	ok("the monk leaves the fight: stunned till their turn would have come, not for good", before and turns == f.list.size(), [before, turns])  # (the other three have had theirs)
	f = fight3()
	_stun_on(f, "start")
	for i in 3:
		Fight.next(f)
	var was := f.duplicate(true)
	Fight.next(f)
	var after := f.duplicate(true)
	Fight.unstep(f, was, after)
	ok("the DM's Back over that turn: Stunned again, and its end with it", stunned.call(f) and Fight.entry(f, "g1").get("mast", []).size() == 1, Fight.entry(f, "g1"))
	# 2014's, over the monk's own Next: the count goes back on the same record (the review, 2026-12-25).
	f = fight3()
	_stun_on(f, "end")
	Fight.mast_put(f, "g2", {"p": "Vex", "by": "eri", "uid": "v"})
	was = f.duplicate(true)
	Fight.next(f)
	after = f.duplicate(true)
	Fight.unstep(f, was, after)
	ok("Next and Back on the monk's own turn: one record each, as before", Fight.entry(f, "g1").mast == Fight.entry(was, "g1").mast and Fight.entry(f, "g2").mast == Fight.entry(was, "g2").mast, [Fight.entry(f, "g1"), Fight.entry(f, "g2")])
	for i in 4:
		Fight.next(f)
	there = stunned.call(f) and Fight.mast_by(Fight.entry(f, "g2"), "Vex").size() == 1
	Fight.next(f)
	ok("…and Next again: Stunned to the end of the monk's next turn, not of this one", there and not stunned.call(f) and not Fight.entry(f, "g2").has("mast"), [there, f.list])
	f = fight3()
	_stun_on(f, "end")
	was = f.duplicate(true)
	Fight.next(f)
	after = f.duplicate(true)
	Fight.mast_off(f, "g1", "h1")
	Fight.unstep(f, was, after)
	ok("…taken off by the DM before the Back: it stays off", not stunned.call(f) and not Fight.entry(f, "g1").has("mast"), Fight.entry(f, "g1"))
	f = fight3()
	Fight.mast_put(f, "g1", {"p": "Addle", "by": "eri", "uid": "a", "till": "its"})
	Fight.mast_put(f, "g2", {"p": "NoReact", "by": "eri", "uid": "n", "till": "end"})
	Fight.mast_put(f, "g2", {"p": "Daze", "by": "eri", "uid": "d", "till": "start"})
	ok("Addled, or no reactions: no opportunity attacks", Fight.no_opp(Fight.entry(f, "g1")) and Fight.no_opp(Fight.entry(f, "g2")))
	Fight.next(f)
	ok("Addle ends as its own turn starts", str(f.cur) == "g1" and not Fight.no_opp(Fight.entry(f, "g1")) and Fight.no_opp(Fight.entry(f, "g2")))
	for i in 3:
		Fight.next(f)
	ok("2024's half Speed as Eri's next turn starts; 2014's reactions as it ends", Fight.mast_by(Fight.entry(f, "g2"), "Daze").is_empty() and Fight.no_opp(Fight.entry(f, "g2")), Fight.entry(f, "g2"))
	Fight.next(f)
	ok("…", not Fight.entry(f, "g2").has("mast"))
	Fight.mast_put(f, "g2", {"p": "Daze", "by": "eri", "uid": "d", "till": "start"})
	var e := Fight.entry(f, "g2")
	var x := Fight.next_adv(e, "holt")
	ok("saved against it: anybody's next attack on it has advantage", x.why == ["Eri's Stunning Strike"] and x.uses == [{"p": "Daze", "by": "eri"}], x)
	Fight.mast_use(f, "g2", "Daze", "eri")
	ok("…one attack; its Speed stays halved", Fight.next_adv(e, "holt").is_empty() and Fight.mast_by(e, "Daze") == ["Eri"] and Fight.mast_why(e.mast[0]) == "Half its speed until Eri's turn. Tap: off", e)
	Fight.mast_put(f, "g2", {"p": "Vex", "by": "eri", "uid": "v"})
	Fight.mast_put(f, "g2", {"p": "Daze", "by": "eri", "uid": "d2", "till": "start"})
	ok("…with a Vex of one's own: both are used by it", Fight.next_adv(e, "eri").uses.size() == 2 and Fight.next_adv(e, "holt").uses.size() == 1)

# ---------- the DM's device ----------

var _n := 0

func _dm_card() -> void:
	var net = Net.get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.save_cb = func(): pass
	var th: Dictionary = Themes.get_theme("obsidian")
	var big := tok("og", "Hill Giant", "hill-giant", 11, 10, {"hp": 90, "hp_max": 90, "ac": 13})
	_dm_table(net, [big])
	net.sheets["dev1"] = monk()
	var mv = load("res://ui/map_view.gd").new().setup(net.ch, th)
	root.add_child(mv)
	await _frames()
	var e := func() -> Dictionary: return Fight.entry(net.fight, "og")
	# A hit of 9, then what its player picked; dc 30: every save fails, 1: every save is made.
	var hit := func(todo: Array, dc := 30, y24 := true, roll := 30) -> Dictionary:
		_cards_gone()
		e.call().erase("mast")
		e.call().conds = []
		big.merge({"hp": 90, "c": 11, "r": 10}, true)
		_n += 1
		var base := {"who": "Eri", "dev": "dev1", "to_id": "og", "nofx": true}
		HitCard.player_attack(self, th, base.merged({"attack": "Unarmed Strike", "dmg": 9, "type": "bludgeoning", "roll": roll, "log": "hit%d" % _n}), net)
		HitCard.player_attack(self, th, base.merged({"attack": "Stunning Strike", "dmg": 0, "type": "", "after": {"on": "hit%d" % _n, "do": todo.map(func(p): return {"p": p, "dc": dc, "y24": y24})}}), net)
		return _hits()[0]
	var pick := func(s: Dictionary, k: int): HitCard._dm_apply(self, th, net, s, root.get_node("HitCards/Box").get_child(-1), k)
	var s: Dictionary = hit.call(["Stun"])
	var line: Dictionary = net.log_entry("hit1")
	ok("on the hit's own card, one row, one line in History", _hits().size() == 1 and int(s.applied) == 9 and net.combat_log.filter(func(x): return x.get("k") == "hit").size() == 1, [_hits().size(), net.combat_log])
	ok("the save failed: Stunned in the fight, until Eri's next turn starts", conds(net, "og") == ["Stunned"] and e.call().mast[0].p == "Stun" and e.call().mast[0].till == "start" and str(s.after["do"][0].line).begins_with("Stunning Strike: CON save, ") and str(s.after["do"][0].line).ends_with("vs DC 30"), [e.call(), s.after])
	ok("…said to everyone, without its bonus; the player hears it", str(line.mast) == "Stunned until Eri's next turn starts" and line.after == line.mast, line)
	ok("…its roll is in History, for the DM", str(line.rolls).contains("CON save") and str(line.rolls).contains("DC 30"), line.rolls)
	ok("one chip for it on the DM's card, not two", Fight.mast_word(e.call().mast[0]) == "")
	await _frames()
	ok("the card has the result as a button", _label("Stunned") != null and _label("Tap a result to change it.") != null)
	tap(_name("After_Stun"))
	await _frames()
	ok("the DM's tap: it saved. Half its Speed instead", conds(net, "og").is_empty() and Fight.mast_by(e.call(), "Daze") == ["Eri"] and _label("Half speed") != null and str(s.after["do"][0].line).contains("(your call)") and mv.slowed_ft(big) == 20 and mv.speed_squares(big) == 4, [e.call(), s.after, mv.slowed_ft(big)])
	ok("…History follows", str(net.log_entry("hit1").mast).begins_with("half its Speed until Eri's next turn starts"), net.log_entry("hit1"))
	pick.call(s, 1)
	ok("the DM calls the hit a miss: all of it goes, the damage too", conds(net, "og").is_empty() and not e.call().has("mast") and int(big.hp) == 90 and str(net.log_entry("hit1").mast) == "", [e.call(), big.hp])
	pick.call(s, 0)
	ok("…and a hit again: as it was, not rolled anew", Fight.mast_by(e.call(), "Daze") == ["Eri"] and int(big.hp) == 81)
	s = hit.call(["Stun"], 1)
	ok("2024, a save made: half Speed, and the next attack on it has advantage", conds(net, "og").is_empty() and not Fight.next_adv(e.call(), "holt").is_empty())
	s = hit.call(["Stun"], 1, false)
	ok("2014, a save made: nothing", conds(net, "og").is_empty() and not e.call().has("mast") and s.after["do"][0].res == "Not stunned", e.call())
	s = hit.call(["Stun"], 30, false)
	ok("2014, a fail: until Eri's next turn ends", conds(net, "og") == ["Stunned"] and e.call().mast[0].till == "end" and str(net.log_entry("hit%d" % _n).mast) == "Stunned until Eri's next turn ends", e.call())
	# Two at once.
	s = hit.call(["Stun", "Topple"])
	var two: Array = s.after["do"]
	ok("stunned by the same hit: the DEX save fails by itself, with no roll", conds(net, "og") == ["Stunned", "Prone"] and not two[1].has("d") and str(two[1].line) == "Topple: DEX save, it fails: stunned", [two, conds(net, "og")])
	# (At a DC it could make: 30 hid a stunned one getting up again by a die of its own, the review, 2026-12-26.)
	var stuns := 0
	var up_again := []
	for i in 60:
		var x: Array = hit.call(["Stun", "Topple"], 12).after["do"]
		if x[0].res == "Stunned":
			stuns += 1
			if not x[1].bad or x[1].res != "Prone" or not "Prone" in conds(net, "og"):
				up_again.append(x[1])
	ok("…whatever the DC", stuns > 0 and up_again.is_empty(), [stuns, up_again.size(), up_again.slice(0, 1)])
	s = hit.call(["Stun", "Topple"])
	two = s.after["do"]
	await _frames()
	tap(_name("After_Stun"))
	await _frames()
	ok("…the DM says it isn't stunned: then it rolls", two[1].has("d") and "Prone" in conds(net, "og") and not "Stunned" in conds(net, "og"), [two, conds(net, "og")])
	for i in 20:  # (its DEX is −1: a 1 fails even DC 1)
		s = hit.call(["Stun", "Topple"], 1)
		if int(s.after["do"][1].d) > 1:
			break
	ok("both made: still up, half its Speed", conds(net, "og").is_empty() and two.size() == 2 and str(net.log_entry("hit%d" % _n).mast).ends_with(" · it stays up"), net.log_entry("hit%d" % _n))
	s = hit.call(["Push"])
	ok("Push: 15 ft straight away, a Huge one too", int(big.c) == 14 and s.after["do"][0].res == "Pushed 15 ft", [big.c, s.after])
	await _frames()
	tap(_name("After_Push"))
	ok("…back where it stood when the DM says so", int(big.c) == 11 and s.after["do"][0].res == "Not pushed", [big.c, s.after])
	s = hit.call(["Addle"])
	ok("Addle: no save, nothing to change; no opportunity attacks", Fight.no_opp(e.call()) and e.call().mast[0].till == "its" and s.after["do"][0].line == "Addle: no opportunity attacks until its next turn starts", [s.after, e.call()])
	s = hit.call(["NoReact"], 30, false)
	ok("2014's: no reactions", Fight.no_opp(e.call()) and e.call().mast[0].till == "end" and s.after["do"][0].line == "Open Hand: no reactions until Eri's next turn ends", s.after)
	# One that can't be.
	big.merge({"art": "clay-golem", "name": "Clay Golem"}, true)
	var golem: Array = HitCard._immune_to(Monsters.of(big))
	s = hit.call(["Topple"])
	ok("a golem isn't immune to Prone, nor to Stunned", not "Prone" in golem and conds(net, "og") == ["Prone"], golem)
	var proof := ""
	for a in ["ghost", "specter", "swarm-of-bats", "air-elemental"]:  # (not the rats: CON −1, a rolled 1 fails even DC 1)
		if "Stunned" in HitCard._immune_to(Monsters.stats(a, "2024")):
			proof = a
	big.merge({"art": proof, "name": "Swarm"}, true)
	s = hit.call(["Stun"])
	ok("one that can't be stunned (%s): 2024 rolls all the same, and a fail does nothing" % proof, proof != "" and conds(net, "og").is_empty() and not e.call().has("mast") and s.after["do"][0].res == "Can't be stunned", s.after)
	s = hit.call(["Stun"], 1)
	ok("…a save made still halves its Speed", Fight.mast_by(e.call(), "Daze") == ["Eri"])
	s = hit.call(["Stun"], 30, false)
	ok("…2014: nothing to roll", not s.after["do"][0].has("d") and s.after["do"][0].line == "Stunning Strike: it can't be stunned", s.after)
	big.merge({"art": "hill-giant", "name": "Hill Giant"}, true)
	# Its save's edge: Staggering Blow counts for the first one only.
	e.call().conds = []
	_cards_gone()
	Fight.mast_put(net.fight, "og", {"p": "Stagger", "by": "holt", "name": "Holt", "uid": "st"})
	var base := {"who": "Eri", "dev": "dev1", "to_id": "og", "nofx": true}
	HitCard.player_attack(self, th, base.merged({"attack": "Unarmed Strike", "dmg": 9, "type": "bludgeoning", "roll": 30, "log": "st1"}), net)
	HitCard.player_attack(self, th, base.merged({"attack": "x", "dmg": 0, "type": "", "after": {"on": "st1", "do": [{"p": "Stun", "dc": 1, "y24": true}, {"p": "Topple", "dc": 1, "y24": true}]}}), net)
	two = _hits()[0].after["do"]
	ok("Staggering Blow's disadvantage: on the first save only", int(two[0].d2) > 0 and int(two[1].d2) == 0 and str(two[0].line).contains("disadvantage: Holt's Staggering Blow"), two)
	# From somebody else, twice, or for a hit nobody knows.
	var before := JSON.stringify(two)
	HitCard.player_attack(self, th, base.merged({"attack": "x", "dmg": 0, "type": "", "after": {"on": "st1", "do": [{"p": "Push", "dc": 30, "y24": true}]}}), net)
	ok("sent twice: the hit's own stays, the second is a row of its own", JSON.stringify(_hits()[0].after["do"]) == before and _hits().size() == 2, _hits().size())
	_cards_gone()
	e.call().erase("mast")
	e.call().conds = []
	HitCard.player_attack(self, th, base.merged({"attack": "Stunning Strike", "dmg": 0, "type": "", "after": {"on": "gone", "do": [{"p": "Stun", "dc": 30, "y24": true}]}}), net)
	ok("the DM's app started since: a card of its own, and it works", conds(net, "og") == ["Stunned"] and _hits().size() == 1)
	# A blow that drops it, and the card tapped away before the picks came.
	_cards_gone()
	e.call().conds = []
	HitCard.player_attack(self, th, base.merged({"attack": "Unarmed Strike", "dmg": 9, "type": "bludgeoning", "roll": 30, "log": "aw1"}), net)
	_cards_gone()
	HitCard.player_attack(self, th, base.merged({"attack": "Stunning Strike", "dmg": 0, "type": "", "after": {"on": "aw1", "do": [{"p": "Stun", "dc": 30, "y24": true}]}}), net)
	ok("the card tapped away already: it comes back with the hit on it", _hits().size() == 1 and int(_hits()[0].applied) == 9 and conds(net, "og") == ["Stunned"], _hits().size())
	mv.queue_free()
	_cards_gone()
	await _frames()

# ---------- the player's side ----------

func _ask_side() -> void:
	var net = Net.get_net(self)
	var me := monk()
	table_of(net, me)
	net.lock_off = true
	var sh = load("res://ui/sheet.gd").new().setup(me)
	root.add_child(sh)
	await _frames()
	var a := atk(me, "Unarmed Strike")
	var tu: Dictionary = net.my_turn()
	var swing := func() -> Dictionary:
		var n0 := int(tu.get("attacks", 0))
		for i in 40:  # (a natural 1 sends nothing, and counts as one of the turn's attacks)
			sent(net)
			tu["attacks"] = n0
			await sh.rail_attack(a)
			var got := attacks_in(sent(net))
			if got.size():
				return got[0]
		return {}
	var said := func(id: String, more := {}):
		net._log_merge({"id": id, "k": "hit", "from": "Unarmed Strike (Eri)", "to": "Goblin", "to_id": "g1", "by_dev": net.device_id(), "miss": false, "down": false, "undone": false, "taken": 6}.merged(more, true))
		net.combat_changed.emit()
		await _frames(12)
	var r: Dictionary = await swing.call()
	ok("the attack goes with its line's id; nothing's asked yet", str(r.get("log", "")) != "" and sh._after_wait.size() == 1 and _name("AfterHit") == null, [r, sh._after_wait])
	await said.call(str(r.log), {"miss": true})
	ok("a miss: nothing asked, nothing spent", _name("AfterHit") == null and sh._after_wait.is_empty() and int(me.resources[0].used) == 0)
	await said.call(str(r.log))
	ok("…the DM calls it a hit after all: then it's asked", _name("AfterHit") != null and _label("Unarmed Strike hits") != null)
	ok("the card: its damage, the price, and no Send with nothing picked", _label(str(int(r.dmg)) + " bludgeoning") != null and _label("FOR A FOCUS POINT (5 LEFT) · ONCE A TURN") != null and _name("Send") == null and _label("Only the damage") != null and _name("Do_Topple") == null)
	tap(_name("OnlyDamage"))
	await _frames(8)
	ok("Only the damage: nothing sent, nothing spent", _name("AfterHit") == null and attacks_in(sent(net)).is_empty() and int(me.resources[0].used) == 0 and sh._asks.is_empty())
	# Flurry of Blows: two strikes one after the other, before the DM's device answers.
	tu["bonus_by"] = "Flurry of Blows"
	tu["flurry"] = 2
	tu["flurry_at"] = int(tu.get("attacks", 0))
	var one: Dictionary = await swing.call()
	tu["attacks"] = int(tu.flurry_at) + 1
	var two: Dictionary = await swing.call()
	ok("two strikes close together: each its own line", sh._after_wait.size() == 2 and str(one.log) != str(two.log), sh._after_wait)
	await said.call(str(two.log))
	ok("the second's word first: the second's card, with Open Hand's three", _name("Do_Topple") != null and _name("Do_Push") != null and _name("Do_Addle") != null and sh._after_wait.size() == 1, sh._after_wait)
	tap(_name("Do_Stun"))
	await _frames()
	tap(_name("Do_Push"))
	await _frames()
	tap(_name("Do_Topple"))
	await _frames()
	ok("one of Open Hand's at a time; the sentence says it all", str((_name("Said") as Label).text).begins_with("Goblin saves against your DC 14: CON or Stunned until your next turn starts, DEX or Prone."), (_name("Said") as Label).text)
	await said.call(str(one.log))
	tap(_name("Send"))
	await _frames(12)
	var got := attacks_in(sent(net))
	ok("Send: to that hit's own line, the point spent", got.size() == 1 and str(got[0].after.on) == str(two.log) and got[0].after["do"].map(func(x): return x.p) == ["Stun", "Topple"] and int(got[0].after["do"][0].dc) == 14 and int(me.resources[0].used) == 1 and int(got[0].dmg) == 0, got)
	ok("then the first one's: no second Stunning Strike this turn, and Topple still on from last time", _name("AfterHit") != null and _name("Do_Stun") == null and _name("Send") != null, _labels(root).map(func(l): return l.text).slice(-12))
	tap(_name("Send"))
	await _frames(12)
	got = attacks_in(sent(net))
	ok("…only the Topple, and no point", got.size() == 1 and got[0].after["do"].map(func(x): return x.p) == ["Topple"] and int(me.resources[0].used) == 1, got)
	net._log_merge({"id": str(two.log), "after": "Stunned until Eri's next turn starts · it falls prone"})
	net.combat_changed.emit()
	await _frames(6)
	ok("what came of it is said on the player's screen", _label_with("Stunned until Eri's next turn starts") != null and sh._after_told.size() == 1, sh._after_told)
	# The DM's "It misses" on their card, after the picks went, and before.
	await said.call(str(two.log), {"miss": true})
	ok("the DM calls that hit a miss: the point is back, and this turn may stun still", int(me.resources[0].used) == 0 and sh._stunned == "" and _label_with("missed after all: your point is back") != null, [me.resources, sh._stunned])
	await said.call(str(two.log), {"miss": true})
	ok("…once", int(me.resources[0].used) == 0)
	await said.call(str(two.log))
	ok("…a hit again: spent again", int(me.resources[0].used) == 1 and sh._stunned != "", [me.resources, sh._stunned])
	sh._after_spent.clear()
	sh._stunned = ""
	tu["attacks"] = int(tu.flurry_at)
	r = await swing.call()
	await said.call(str(r.log))
	var up := _name("AfterHit") != null
	await said.call(str(r.log), {"miss": true})
	ok("a miss while the card is up: it goes, nothing sent", up and _name("AfterHit") == null and attacks_in(sent(net)).is_empty() and int(me.resources[0].used) == 1 and sh._asks.is_empty(), [up, sh._asks.size(), me.resources])
	await said.call(str(r.log))
	ok("…a hit after all: the card again", _name("AfterHit") != null and sh._asks.size() == 1)
	tap(_name("OnlyDamage"))
	await _frames(8)
	# A phone turned with the card up.
	sh._stunned = ""
	tu["attacks"] = int(tu.flurry_at)
	r = await swing.call()
	await said.call(str(r.log))
	var was = sh
	sh = load("res://ui/sheet.gd").new().setup(me)
	root.add_child(sh)
	was.queue_free()
	await _frames(12)
	ok("a phone turned with it up: asked again on the new sheet", root.find_children("AfterHit", "", true, false).size() == 1 and sh._asks.size() == 1, sh._asks.size())
	tap(_name("OnlyDamage"))
	await _frames(8)
	# The next attack on one that saved.
	Fight.mast_put(net.fight, "g1", {"p": "Daze", "by": "holt", "uid": "d", "till": "start"})
	var fx: Dictionary = sh._target_fx(a)
	ok("an ally's Stunning Strike it saved against: advantage, once", "Holt's Stunning Strike" in fx.get("adv", []), fx)
	sent(net)
	sh._vex_spent(fx.vex)
	ok("…used, here and for everyone", not sh._target_fx(a).has("vex") and sent(net).any(func(m): return str(m).contains("mastery_used") and str(m).contains("Daze")))
	# No table: at once, on the roll's own message.
	net.role = ""
	net.fight = {}
	sh.rail_attack.call_deferred(a)
	for i in 40:
		await _frames(3)
		if _name("AfterHit") != null:
			break
		sh.rail_attack.call_deferred(a)
	ok("no table: asked right after the roll, if it hits", _label("Unarmed Strike: if it hits") != null, _labels(root).map(func(l): return l.text).slice(-12))
	tap(_name("Do_Stun"))
	await _frames()
	tap(_name("Send"))
	await _frames(12)
	ok("…the message says the save, the point is spent", _label_with("The target saves against your DC 14") != null and int(me.resources[0].used) == 2, me.resources)
	sh.queue_free()
	await _frames()

# ---------- a deflected attack, thrown back ----------

func _deflect() -> void:
	var m := monk(5, "2024", ["Deflect Attacks"])
	var h := {"id": "h1", "from": "Goblin", "from_id": "g1", "attack": "Scimitar", "kind": "melee", "type": "slashing", "taken": 5, "dmg": 5, "hp_was": 30, "hp": 25}
	var b := AfterHit.throw_back(m, "Deflect Attacks", h, 5)
	ok("all of it off: two Martial Arts dice + DEX of its type, DC 14, within 5 ft", b == {"y24": true, "dc": 14, "die": 8, "dex": 4, "prof": 3, "type": "slashing", "feet": 5, "left": 5}, b)
	ok("some of it left, another reaction, or no points: nothing", AfterHit.throw_back(m, "Deflect Attacks", h, 4).is_empty() and AfterHit.throw_back(m, "Uncanny Dodge", h, 5).is_empty() and AfterHit.throw_back(monk(5, "2024", ["Deflect Attacks"], 5), "Deflect Attacks", h, 5).is_empty())
	ok("a ranged attack: 60 ft", int(AfterHit.throw_back(m, "Deflect Attacks", h.merged({"kind": "ranged"}, true), 5).feet) == 60)
	var old := monk(5, "2014", ["Deflect Missiles"])
	var c := AfterHit.missile(AfterHit.throw_back(old, "Deflect Missiles", h.merged({"kind": "ranged", "type": "piercing"}, true), 5))
	ok("2014: the missile, a ranged attack with proficiency, the Martial Arts die", int(c.toHit) == 7 and c.damage == "1d6+4 Piercing" and c.ranged and c.notes == "Range (20/60)" and TargetPick.attack_reach(c) == 20 and TargetPick.attack_reach_max(c) == 60, c)
	var net = Net.get_net(self)
	var th: Dictionary = Themes.get_theme("obsidian")
	table_of(net, m)
	var sh = load("res://ui/sheet.gd").new().setup(m)
	root.add_child(sh)
	await _frames()
	var near: Array = AfterUi.throw_at(self, b, h)
	ok("who's near enough: the attacker first, then the other beside you", near.map(func(x): return x.id) == ["g1", "g2"], near)
	near = AfterUi.throw_at(self, b.merged({"feet": 60}, true), h.merged({"from_id": "g3"}, true))
	ok("…60 ft: the archer first", near.size() == 3 and near[0].id == "g3", near)
	var done := []
	var row: Control = AfterUi.throw_row(self, m, "Deflect Attacks", h, 5, th, func(): done.append(1))
	root.add_child(row)
	await _frames()
	ok("asked: the price, and what it does", _label("Throw it back · 1 point") != null and _label("It makes a DEX save against DC 14, or takes 2d8 + 4 slashing.") != null and _label("Grik") != null, _labels(row).map(func(l): return l.text))
	tap(_up(_label("Grik")))
	await _frames()
	sent(net)
	tap(_name("Throw"))
	await _frames(12)
	var got := attacks_in(sent(net))
	ok("thrown at the one picked: a DEX save, no damage on a success; the point spent", done.size() == 1 and got.size() == 1 and str(got[0].to_id) == "g2" and got[0].save and got[0].save_ab == "dex" and int(got[0].dc) == 14 and got[0].half == false and int(got[0].dmg) >= 6 and str(got[0].type) == "slashing" and int(m.resources[0].used) == 1, got)
	row.queue_free()
	# A phone turned while it's asked: the new sheet throws it.
	done.clear()
	row = AfterUi.throw_row(self, m, "Deflect Attacks", h, 5, th, func(): done.append(1))
	root.add_child(row)
	var old_sh = sh
	sh = load("res://ui/sheet.gd").new().setup(m)
	root.add_child(sh)
	old_sh.queue_free()
	await _frames()
	tap(row.find_child("Throw", true, false))
	await _frames(12)
	got = attacks_in(sent(net))
	ok("a phone turned while it's asked: thrown all the same, for one point", done.size() == 1 and got.size() == 1 and str(got[0].to_id) == "g1" and int(m.resources[0].used) == 2, [done, got, m.resources])
	Play.set_used(m, "res:0", 1)
	row.queue_free()
	ok("nobody near enough: not asked", AfterUi.throw_row(self, m, "Deflect Attacks", h.merged({"taken": 9}, true), 5, th, func(): pass) == null)
	# On the player's own hit card.
	_cards_gone()
	net.reaction_used = false
	HitCard.hit(self, m, h.merged({"taken": 1, "dmg": 1}, true))
	await _frames()
	tap(_up(_label("Deflect Attacks")))
	await _frames(8)
	ok("on the hit card, after Deflect Attacks", _name("ThrowBack") != null and _label("Deflected") != null, _labels(root).map(func(l): return l.text).slice(-10))
	tap(_name("LetGo"))
	await _frames()
	ok("Let it go: the cards go, nothing spent", _name("ThrowBack") == null and int(m.resources[0].used) == 1)
	# 2014, on the sheet: a ranged attack at the archer, then back to the aim it had.
	table_of(net, old)
	net.fight.cur = "g1"  # caught on its turn: the reaction taken stays taken
	sh.queue_free()
	sh = load("res://ui/sheet.gd").new().setup(old)
	root.add_child(sh)
	await _frames()
	old.maps[0].tokens[3].merge({"c": 12, "r": 5}, true)
	net.use_reaction(true)
	b = AfterHit.throw_back(old, "Deflect Missiles", h.merged({"kind": "ranged", "type": "piercing"}, true), 5)
	for i in 30:
		sent(net)
		await sh.throw_back(b, {"id": "g3", "name": "Far one"})
		got = attacks_in(sent(net))
		if got.size():
			break
	ok("2014: an attack roll at the archer 35 ft away, at disadvantage; the aim is as before", got.size() == 1 and str(got[0].to_id) == "g3" and str(got[0].attack) == "Caught missile" and got[0].has("roll") and str(got[0].rolls).contains("past your normal range") and str(net.my_target().id) == "g1" and net.reaction_used, [got, net.my_target(), net.reaction_used])
	# Your own dice, and the number pad closed: nothing thrown.
	RP.set_real_dice(true)
	var used0 := int(old.resources[0].used)
	AfterHit.spend(old)
	sent(net)
	sh.throw_back(b, {"id": "g3", "name": "Far one"})
	await _frames(6)
	var pads: Array = root.get_children().filter(func(x): return x.get_script() == RP)
	for x in pads:
		x._close()
	await _frames(6)
	RP.set_real_dice(false)
	ok("tapped away from its roll: nothing thrown, the point and the aim as they were", pads.size() == 1 and attacks_in(sent(net)).is_empty() and int(old.resources[0].used) == used0 and str(net.my_target().id) == "g1", [pads.size(), old.resources[0], used0])
	sh.queue_free()
	_cards_gone()
	await _frames()
