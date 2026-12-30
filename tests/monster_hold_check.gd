# A monster's hit that grapples (SRD 5.1 p. 259, SRD 5.2 p. 182): which attacks of both books do, what goes on the target
# with the hit (core/monster_saves.gd grab, ui/dm_card.gd), what comes off again with it, whichever way it ends
# (core/table_net.gd _grip_over), and two that hold the same one (core/reminders.gd grips). With
# tests/duet_monsters_check.gd's table and helpers. Through tests/all.sh (monster_hold): it needs its own settings. -- OUT_DIR
extends "res://tests/duet_monsters_check.gd"

const Reminders := preload("res://core/reminders.gd")
const Grapple := preload("res://core/grapple.gd")
const HOLDS := 53

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	out = args[0] if args.size() else "/tmp"
	net = Net.get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.save_cb = func(): pass
	_which()
	await _with_the_hit()
	await _ways_out()
	await _two_hold()
	await _limits()
	await _npc()
	if ran != HOLDS:
		print("FAIL %d checks ran, not %d: one crashed on the way (or HOLDS is old)" % [ran, HOLDS])
		failed += 1
	print("monster_hold: %d failed" % failed)
	quit(1 if failed else 0)

# ---------- which attacks ----------

# Every attack that grapples by itself as it hits, read from the data (2026-12-28), R: Restrained too. The others that say
# "grappled": 2014's vampire and its spawn ("instead of dealing damage"), a shambling mound (both slams), a water
# elemental's Whelm (a save), a mimic's Adhesive; 2024's rug (a choice), and those with a save (behir, couatl, marilith,
# salamander, both constrictors, shambling mound, water elemental, invisible stalker, bugbear stalker).
const GRABS := {
	"2014": ["ankheg Bite", "behir Constrict R", "chain-devil Chain R", "chuul Pincer", "constrictor-snake Constrict R", "couatl Constrict R", "crocodile Bite R", "giant-constrictor-snake Constrict R", "giant-crab Claw", "giant-crocodile Bite R",
		"giant-frog Bite R", "giant-octopus Tentacles R", "giant-scorpion Claw", "giant-toad Bite R", "glabrezu Pincer", "kraken Tentacle R", "marilith Tail R", "octopus Tentacles", "otyugh Tentacle R", "remorhaz Bite R", "roc Talons R", "roper Tendril R",
		"rug-of-smothering Smother R", "salamander Tail R", "tarrasque Bite R", "tyrannosaurus-rex Bite R"],
	"2024": ["aboleth Tentacle", "ankheg Bite", "barbed-devil Claws", "bugbear-warrior Grab", "chain-devil Chain R", "chuul Pincer", "crocodile Bite R", "giant-crab Claw", "giant-crocodile Bite R", "giant-frog Bite", "giant-octopus Tentacles R", "giant-scorpion Claw",
		"giant-toad Bite", "glabrezu Pincer", "grick Tentacles", "griffon Rend", "kraken Tentacle R", "mimic Pseudopod", "otyugh Tentacle", "purple-worm Bite R", "remorhaz Bite R", "roc Talons R", "roper Tentacle", "tarrasque Bite R", "tyrannosaurus-rex Bite R",
		"vampire-spawn Claw", "vampire-vampire Grave Strike"]}

func _which() -> void:
	for y in ["2014", "2024"]:
		var got := []
		var off := []
		for k in _all_of(y):
			var m: Dictionary = _all_of(y)[k]
			for sec in ["actions", "bonus", "legendary"]:
				for a in (m.get(sec, []) if m.get(sec) is Array else []):
					var g := MS.grab(a)
					if g.is_empty():
						continue
					got.append("%s %s%s" % [k, str(a.name).get_slice(" (", 0), " R" if "Restrained" in g.conds else ""])
					if int(g.esc) <= 0 or int(g.esc) != Grapple.escape_dc(m, y) or MS.put(a) != g:
						off.append("%s %s" % [k, g])
		got.sort()
		ok(y + ": the attacks that grapple with the hit, no more and no fewer", got == GRABS[y], got)
		ok(y + ": …each with the escape DC the player's check is held against", off.is_empty(), off)
	var g14 := func(k: String, n: String) -> Dictionary: return MS.grab(act("2014", k, n))
	var g24 := func(k: String, n: String) -> Dictionary: return MS.grab(act("2024", k, n))
	ok("how many it can hold: a snake one, a scorpion two, a kraken ten, a roper's tendrils as many", [g14.call("constrictor-snake", "Constrict").most, g14.call("giant-scorpion", "Claw").most, g14.call("kraken", "Tentacle").most, g14.call("roper", "Tendril").most,
		g24.call("aboleth", "Tentacle").most, g24.call("chain-devil", "Chain").most, g24.call("grick", "Tentacles").most, g24.call("roper", "Tentacle").most] == [1, 2, 10, 0, 4, 2, 1, 6])
	ok("…2014's behir, chain devil and chuul: with those full, no grapple", ["behir Constrict", "chain-devil Chain", "chuul Pincer"].all(func(s): return g14.call(s.get_slice(" ", 0), s.get_slice(" ", 1)).get("only", false) == true) and g14.call("chuul", "Pincer").most == 2 and not g14.call("crocodile", "Bite").has("only"))
	ok("a rug blinds, 2024's roper poisons, till the grapple ends", g14.call("rug-of-smothering", "Smother").conds == ["Grappled", "Restrained", "Blinded"] and g24.call("roper", "Tentacle").conds == ["Grappled", "Poisoned"], g14.call("rug-of-smothering", "Smother"))
	ok("the size its words say, both ways of saying it", [g14.call("otyugh", "Tentacle").size, g14.call("couatl", "Constrict").size, g24.call("roc", "Talons").size, g14.call("tarrasque", "Bite").has("size")] == ["Medium", "Medium", "Huge", false])

# ---------- with the hit ----------

func _conds_now(id := "eri") -> Array:
	var l := conds(net, id)
	l.sort()
	return l

# Its attack rolled at the one it's aimed at, till it hits (its bonus so high that only a 1 misses).
func _hits_with(id: String, y: String, n: String) -> Dictionary:
	var tk := _t(id)
	var a := act(y, str(tk.art), n).duplicate(true)
	a.hit = 60
	var state := DmCard._state(mv, tk)
	for i in 40:
		state.erase("sent")  # (its last one's been sent)
		state.lines = DmCard._roll(Monsters.of(tk), a, mv, state, tk)
		if state.has("send") and not state.send.get("miss", false):
			break
	return state

func _words_on(state: Dictionary) -> String:
	return " | ".join(state.lines.map(func(l): return str(l[0])))

# …and the DM taps the chip under it that starts with this.
func _tap(id: String, state: Dictionary, starts: String) -> bool:
	var row: Control = DmCard._send_row(mv, _t(id), state)
	if row == null:
		return false
	root.add_child(row)
	var l: Array = _said(row).filter(func(s): return s.begins_with(starts))
	if l.size():
		_press(row, l[0])
	row.queue_free()
	return l.size() > 0

func _said(c: Control) -> Array:
	return c.find_children("*", "Label", true, false).map(func(l): return l.text) if c != null else []

func _with_the_hit() -> void:
	for y in ["2014", "2024"]:
		await _foes_on([tok("cr", "Croc", "crocodile", 11, 10, {"ed": y, "target": "eri"})], y)
		var s := _hits_with("cr", y, "Bite")
		ok(y + ": a crocodile's bite says what it puts on, and the escape DC", _words_on(s).contains("Puts on: Grappled and Restrained, escape DC 12") and not _words_on(s).contains("Escape DC"), _words_on(s))
		ok(y + ": …nothing on Eri till it's sent", _conds_now().is_empty(), _conds_now())
		_tap("cr", s, "Send ")
		ok(y + ": …sent: Grappled and Restrained, held by it", _conds_now() == ["Grappled", "Restrained"] and Reminders.grip(net, Fight.entry(net.fight, "eri")).get("by_id") == "cr" and Reminders.holds(net, Fight.entry(net.fight, "cr")).map(func(h): return h.id) == ["eri"], Fight.entry(net.fight, "eri"))
		var again := _hits_with("cr", y, "Bite")
		var lines: int = net.combat_log.filter(func(l): return str(l.get("text", "")).contains("Grappled on")).size()
		_tap("cr", again, "Send ")
		ok(y + ": …bitten again: no second line in the history", net.combat_log.filter(func(l): return str(l.get("text", "")).contains("Grappled on")).size() == lines and lines == 1, lines)
		_tap("cr", s, "Undo") # (one state a card: the last hit's)
		ok(y + ": …the second bite undone: the first still holds", _conds_now() == ["Grappled", "Restrained"], _conds_now())
	await _foes_on([tok("sn", "Snake", "constrictor-snake", 11, 10, {"ed": "2014", "target": "eri"})])
	var h := _hits_with("sn", "2014", "Constrict")
	_tap("sn", h, "Send ")
	var on := _conds_now()
	_tap("sn", h, "Undo")
	ok("the DM's Undo takes both back", on == ["Grappled", "Restrained"] and _conds_now().is_empty() and not Fight.entry(net.fight, "eri").has("src"), Fight.entry(net.fight, "eri"))
	h = _hits_with("sn", "2014", "Constrict")
	_tap("sn", h, "Send ")
	on = _conds_now()
	net.fix_hit(str(h.sent), -1, "Shield")
	ok("a Shield that made it miss too", on == ["Grappled", "Restrained"] and _conds_now().is_empty(), [on, _conds_now()])
	h = _hits_with("sn", "2014", "Constrict")
	h.send["miss"] = true
	ok("a miss sends nothing", not _tap("sn", h, "Send ") and _conds_now().is_empty())
	# A roper's tendril, no damage at all: a tap all the same, and its hit waits in the turn order as any other.
	await _foes_on([tok("ro", "Roper", "roper", 11, 10, {"ed": "2014", "target": "eri"})])
	h = _hits_with("ro", "2014", "Tendril")
	ok("no damage: \"Grapple Eri\"", _tap("ro", h, "Grapple Eri ›") and _conds_now() == ["Grappled", "Restrained"], [_words_on(h), _conds_now()])
	_tap("ro", h, "Undo")
	h.send["log_id"] = ""
	DmCard.send_parked(mv, _t("ro"), {"send": h.send})
	ok("…and from its line in the turn order", _conds_now() == ["Grappled", "Restrained"], _conds_now())
	# A Mirror Image's duplicate took it.
	await _foes_on([tok("sn", "Snake", "constrictor-snake", 11, 10, {"ed": "2014", "target": "eri"})])
	h = _hits_with("sn", "2014", "Constrict")
	_tap("sn", h, "Send ")
	net.log_put({"id": str(h.sent), "image": true})
	ok("a duplicate took it: she isn't held", _conds_now().is_empty(), _conds_now())

# ---------- each way out ----------

func _held(web := false) -> void:
	await _foes_on([tok("cr", "Croc", "crocodile", 11, 10, {"ed": "2014", "target": "eri"})])
	if web:
		net.fight_op({"op": "cond", "id": "eri", "n": "Restrained", "on": true, "uid": "web"})
	_tap("cr", _hits_with("cr", "2014", "Bite"), "Send ")

func _ways_out() -> void:
	var eri := func() -> Dictionary: return Fight.entry(net.fight, "eri")
	await _held(true)  # in a Web already
	HitCard.player_escape(net, {"id": "f1", "dev": "dev1", "free": {"id": "eri", "ab": "Athletics", "tot": 11}})
	ok("11 against DC 12: held still", _conds_now() == ["Grappled", "Restrained"], _conds_now())
	HitCard.player_escape(net, {"id": "f1", "dev": "dev1", "free": {"id": "eri", "ab": "Athletics", "tot": 12}})
	ok("12: free, and only the Web's Restrained stays", _conds_now() == ["Restrained"] and Fight.holds_of(eri.call(), "Restrained").map(func(x): return x.get("uid")) == ["web"], eri.call())
	await _held()
	net.fight_op({"op": "cond", "id": "eri", "n": "Grappled", "on": false, "left": -1})
	ok("the DM's own tap takes the Restrained too", _conds_now().is_empty(), _conds_now())
	await _held()
	net.fight_op({"op": "cond", "id": "eri", "n": "Restrained", "on": false, "left": -1})
	ok("…on the Restrained alone: the grapple stays", _conds_now() == ["Grappled"], _conds_now())
	await _held()
	var d: Dictionary = Reminders.holds(net, Fight.entry(net.fight, "cr"))[0]
	Reminders.let_go(net, d)
	var free: bool = _conds_now().is_empty()
	Reminders.hold_again(net, d)
	ok("Let go, and its Undo: both off, both on again", free and _conds_now() == ["Grappled", "Restrained"] and Reminders.grip(net, eri.call()).get("by_id") == "cr", [free, eri.call()])
	Reminders.let_go(net, Reminders.holds(net, Fight.entry(net.fight, "cr"))[0])
	ok("…and let go once more", _conds_now().is_empty(), _conds_now())
	await _held()
	net.fight_op({"op": "cond", "id": "cr", "n": "Stunned", "on": true})
	HitCard.grapple_watch(net)
	ok("the crocodile is stunned: free", _conds_now().is_empty(), _conds_now())
	await _held()
	_t("cr").hp = 0
	HitCard.grapple_watch(net)
	ok("…down: free", _conds_now().is_empty(), _conds_now())
	# Her own sheet says it's off.
	await _held()
	net._fight_apply("dev1", {"op": "sheet_conds", "names": ["Restrained"], "ds": {}})
	ok("taken off on her own sheet: the Restrained with it", _conds_now().is_empty(), _conds_now())
	# A toad swallows whom it holds: its own Restrained stays.
	await _foes_on([tok("to", "Toad", "giant-toad", 11, 10, {"ed": "2014", "target": "eri"})])
	_tap("to", _hits_with("to", "2014", "Bite"), "Send ")
	for c in ["Blinded", "Restrained"]:
		net.fight_op({"op": "cond", "id": "eri", "n": c, "on": true, "left": -1, "uid": "gulp", "who": "to"})
	net.harm_put("eri", TurnHarm.lasting(act("2014", "giant-toad", "Swallow")), "gulp", _t("to"))
	ok("swallowed: the grapple's over, Blinded and Restrained are the swallow's", _conds_now() == ["Blinded", "Restrained"] and Fight.holds_of(eri.call(), "Restrained").map(func(x): return x.get("uid")) == ["gulp"], eri.call())
	# 2024's roper: Poisoned until the grapple ends.
	await _foes_on([tok("ro", "Roper", "roper", 11, 10, {"ed": "2024", "target": "eri"})], "2024")
	_tap("ro", _hits_with("ro", "2024", "Tentacle"), "Grapple Eri ›")
	var had := _conds_now()
	net.fight_op({"op": "cond", "id": "eri", "n": "Grappled", "on": false, "left": -1})
	ok("2024's roper: Poisoned as long as it holds", had == ["Grappled", "Poisoned"] and _conds_now().is_empty(), [had, _conds_now()])

# ---------- two of them ----------

func _two_hold() -> void:
	var crabs := [tok("c1", "Crab", "giant-crab", 11, 10, {"ed": "2014", "target": "eri"}), tok("c2", "Croc", "crocodile", 9, 10, {"ed": "2014", "target": "eri"})]
	var eri := func() -> Dictionary: return Fight.entry(net.fight, "eri")
	var by := func() -> Array:
		var l: Array = Reminders.grips(net, eri.call()).map(func(g): return g.by_id)
		l.sort()
		return l
	await _foes_on(crabs)
	_tap("c1", _hits_with("c1", "2014", "Claw"), "Send ")
	_tap("c2", _hits_with("c2", "2014", "Bite"), "Send ")
	ok("a crab and a crocodile both hold her, and each knows it", by.call() == ["c1", "c2"] and ["c1", "c2"].all(func(id): return DmCard._holds_it(net, _t(id), eri.call())), eri.call())
	HitCard.player_escape(net, {"id": "f1", "dev": "dev1", "free": {"id": "eri", "ab": "Athletics", "tot": 30}})
	ok("free of one: the other holds her still", by.call().size() == 1 and "Grappled" in _conds_now(), eri.call())
	HitCard.player_escape(net, {"id": "f1", "dev": "dev1", "free": {"id": "eri", "ab": "Athletics", "tot": 30}})
	ok("…and of the other", _conds_now().is_empty(), eri.call())
	await _foes_on(crabs)
	_tap("c2", _hits_with("c2", "2014", "Bite"), "Send ")
	var held_so := _conds_now()
	HitCard.player_escape(net, {"id": "f2", "dev": "dev1", "free": {"id": "eri", "slip": "Freedom of Movement"}})
	ok("Freedom of Movement: out of a crocodile's bite with no check, no longer Restrained either", held_so == ["Grappled", "Restrained"] and _conds_now().is_empty(), [held_so, eri.call()])
	await _foes_on(crabs)
	_tap("c1", _hits_with("c1", "2014", "Claw"), "Send ")
	_tap("c2", _hits_with("c2", "2014", "Bite"), "Send ")
	Reminders.let_go(net, Reminders.holds(net, Fight.entry(net.fight, "c1"))[0])
	ok("the crab lets go: the crocodile doesn't", by.call() == ["c2"] and _conds_now() == ["Grappled", "Restrained"], eri.call())
	await _foes_on(crabs)
	_tap("c1", _hits_with("c1", "2014", "Claw"), "Send ")
	_tap("c2", _hits_with("c2", "2014", "Bite"), "Send ")
	_t("c2").hp = 0
	HitCard.grapple_watch(net)
	ok("the crocodile falls: its Restrained goes, the crab's claw doesn't", by.call() == ["c1"] and _conds_now() == ["Grappled"], eri.call())
	Reminders.let_go(net, Reminders.holds(net, Fight.entry(net.fight, "c1"))[0])
	ok("…the crab lets go: free", _conds_now().is_empty(), eri.call())

# ---------- what the words limit ----------

func _limits() -> void:
	var holt := {"id": "holt", "name": "Holt", "art": "", "owner": "dev2", "c": 12, "r": 11}
	var holds_holt := func(id: String):
		Fight.entry(net.fight, "holt")["dev"] = "dev2"
		net.fight_op({"op": "cond", "id": "holt", "n": "Grappled", "on": true, "left": -1, "who": id})
	await _foes_on([tok("cr", "Croc", "crocodile", 11, 10, {"ed": "2014", "target": "eri"}), holt])
	holds_holt.call("cr")
	var s := _hits_with("cr", "2014", "Bite")
	ok("its jaws are full: said, not stopped", _words_on(s).contains("It's holding Holt already: it can't use this on another till it lets go.") and _tap("cr", s, "Send ") and "Grappled" in _conds_now(), _words_on(s))
	await _foes_on([tok("cd", "Devil", "chain-devil", 11, 10, {"ed": "2014", "target": "eri"}), holt])
	holds_holt.call("cd")
	s = _hits_with("cd", "2014", "Chain")
	ok("a chain devil that holds one: the hit, and no grapple", _words_on(s).contains("Doesn't grapple: it's holding Holt already.") and _tap("cd", s, "Send ") and _conds_now().is_empty(), [_words_on(s), _conds_now()])
	await _foes_on([tok("sc", "Scorpion", "giant-scorpion", 11, 10, {"ed": "2014", "target": "eri"}), holt])
	holds_holt.call("sc")
	s = _hits_with("sc", "2014", "Claw")
	ok("a scorpion has another claw: nothing to say", not _words_on(s).contains("holding"), _words_on(s))
	# Sizes: a sheet that doesn't say, one too big, one that fits.
	await _foes_on([tok("ot", "Otyugh", "otyugh", 11, 10, {"ed": "2024", "target": "eri"})], "2024")
	net.sheets["dev1"].identity.erase("size")
	s = _hits_with("ot", "2024", "Tentacle")
	ok("a size the app doesn't know: said, and put on", _words_on(s).contains("Only on one that's Medium or smaller: the app doesn't know Eri's size.") and _tap("ot", s, "Send ") and _conds_now() == ["Grappled"], [_words_on(s), _conds_now()])
	net.fight_op({"op": "cond", "id": "eri", "n": "Grappled", "on": false, "left": -1})
	net.sheets["dev1"].identity["size"] = "Large"
	s = _hits_with("ot", "2024", "Tentacle")
	ok("too big for it: the damage only, and why", _words_on(s).contains("Doesn't grapple: Eri is Large.") and _tap("ot", s, "Send ") and _conds_now().is_empty(), [_words_on(s), _conds_now()])
	net.sheets["dev1"].identity["size"] = "Medium"
	s = _hits_with("ot", "2024", "Tentacle")
	ok("Medium: nothing to say, and held", not _words_on(s).contains("Medium") and _tap("ot", s, "Send ") and _conds_now() == ["Grappled"], [_words_on(s), _conds_now()])
	net.fight_op({"op": "cond", "id": "eri", "n": "Grappled", "on": false, "left": -1})
	net.sheets["dev1"]["modifiers"] = [{"type": "immunity", "subType": "grappled", "from": "a ring"}]
	s = _hits_with("ot", "2024", "Tentacle")
	ok("immune: the damage only, and why", _words_on(s).contains("Doesn't grapple: Eri is immune to it (a ring).") and _tap("ot", s, "Send ") and _conds_now().is_empty(), [_words_on(s), _conds_now()])

# ---------- an NPC, or another creature ----------

func _npc() -> void:
	await _foes_on([tok("cr", "Croc", "crocodile", 11, 10, {"ed": "2014", "target": "gu"}), tok("gu", "Guard", "guard", 12, 10, {"npc": "n1", "ed": "2014"}), tok("gh", "Ghost", "ghost", 12, 11, {"ed": "2014"})])
	var s := _hits_with("cr", "2014", "Bite")
	ok("an NPC: one tap", _tap("cr", s, "Grapple Guard ›") and _conds_now("gu") == ["Grappled", "Restrained"] and Reminders.grip(net, Fight.entry(net.fight, "gu")).get("by_id") == "cr", [_words_on(s), _conds_now("gu")])
	ok("…with its Undo", _tap("cr", s, "Undo") and _conds_now("gu").is_empty(), _conds_now("gu"))
	_t("cr")["target"] = "gh"
	s = _hits_with("cr", "2014", "Bite")
	ok("a ghost can't be: no tap, and why", _words_on(s).contains("Doesn't grapple: Ghost is immune to it.") and not _tap("cr", s, "Grapple"), _words_on(s))
	_t("cr")["target"] = "gu"
	s = _hits_with("cr", "2014", "Bite")
	s.send["miss"] = true
	ok("a natural 1: no tap", not _tap("cr", s, "Grapple"))
