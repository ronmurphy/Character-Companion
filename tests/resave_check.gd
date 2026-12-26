# "It repeats the save at the end of each of its turns", for a creature on the DM's device, both years (core/turn_due.gd
# _again, ui/turn_due.gd nap): one line and one button for each effect (Hold Person, Hideous Laughter, Blindness/Deafness,
# a medusa's gaze), what a save made or failed does, its Undo, a Legendary Resistance; and what the reminders say.
# With tests/lasting_check.gd's table and helpers. Through tests/all.sh (resave): its own settings. -- OUT_DIR
extends "res://tests/lasting_check.gd"

const RESAVES := 141
var how := {}  # each spell as Eri's own sheet sends it: {"Hold Person 2024": …}

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	out = args[0] if args.size() else "/tmp"
	net = Net.get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.save_cb = func(): pass
	for y in ["2014", "2024"]:
		await _sent(y)
		await _held(y)
		await _laughs(y)
		await _others(y)
		_words_of(y)
	await _legend()
	await _stone()
	await _stone_card()
	await _two_effects()
	await _miss_after()
	await _asleep_and_laughing()
	await _no_haste_back()
	for y in ["2014", "2024"]:
		await _on_eri_too(y)
	await _by_two_spells()
	if ran != RESAVES:
		print("FAIL %d checks ran, not %d: one crashed on the way (or RESAVES is old)" % [ran, RESAVES])
		failed += 1
	print("resave: %d failed" % failed)
	quit(1 if failed else 0)

func _naps() -> Array:
	return _rows("nap")

# Its save rolled: that total, whatever its bonus is.
func _rolled(made: bool, i := 0) -> void:
	TurnDueUi._napped(ui, net, _naps()[i].merged({"dc": -20 if made else 60}, true), {"mode": 0, "sure": 0}, 10, 0)

func _cast(spell: String, y: String, to: String, more := {}) -> Dictionary:
	var h: Dictionary = how["%s %s" % [spell, y]].duplicate(true)
	if h.get("conc", false) == true:
		net.sheets["dev1"] = hero("Wizard", 5, [], y, {"state": {"concentration": spell}})
		net.peers = {1: {"tcp": null, "out": [], "device": "dev1", "name": "Eri", "char": "Eri", "state": "in"}}
		net.fight.list[0].dev = "dev1"  # (the spell is hers, not this device's: the DM's)
	return _hit(net, {"dev": "dev1", "to_id": to, "attack": spell, "dmg": 0, "type": "", "save": h.has("save_ab"), "spell": true, "ed": y}.merged(h, true).merged({"dc": 60, "cond_again": str(h.cond_again).replace("15", "60")}, true).merged(more, true))

func _sorted(id: String) -> Array:
	var l := _conds(net, id)
	l.sort()
	return l

# ---------- what the caster's phone sends ----------

func _sent(y: String) -> void:
	await _hero_on(y)
	for n in ["Hold Person", "Hold Monster", "Blindness/Deafness", "Hideous Laughter", "Power Word Stun", "Sunburst", "Phantasmal Killer", "Weird", "Slow", "Fear", "Charm Person"]:
		var sp: Dictionary = load("res://core/srd_spells.gd").find(n, y).merged({"computed": {"dc": 15, "damage": null}}, true)
		var sc := InApp.save_cond_of(n, y)
		var h: Dictionary = mv._sc_how(sp, sc, sc.get("cond", ["Blinded"])) if sc.size() else {}
		how["%s %s" % [n, y]] = h
		# (2024's Phantasmal Killer puts no condition on: its save is the caster's damage line.)
		var again: bool = not n in ["Fear", "Charm Person"] and not (n == "Phantasmal Killer" and y == "2024")
		var ab: String = {"Blindness/Deafness": "CON", "Power Word Stun": "CON", "Sunburst": "CON"}.get(n, "WIS")
		if n == "Blindness/Deafness":
			ok(y + ": Blindness/Deafness is over after a minute", int(h.get("cond_left", 0)) == 10, h)
		ok("%s: %s: %s" % [y, n, "saved again each turn" if again else "no such save"], str(h.get("cond_again", "")) == ("%s save, DC 15" % ab if again else ""), h)
	await _player_done()

# ---------- Hold Person ----------

func _held(y: String) -> void:
	await _foes([["o", "Guard", "guard", {"ed": y}], ["g1", "Bandit", "bandit", {"ed": y}]])
	_cast("Hold Person", y, "o")
	ok(y + ": Hold Person, failed: Paralyzed; nothing to roll on Eri's turn", _conds(net, "o") == ["Paralyzed"] and _naps().is_empty(), [_conds(net, "o"), _naps()])
	_to("o")
	ok(y + ": …on its own turn, one line and one button", _naps().size() == 1 and _said(_naps()[0]) == "Hold Person: a WIS save, DC 60, or it stays Paralyzed. / Roll its WIS save", _naps().map(_said))
	var said: Array = Reminders.of(net, Fight.entry(net.fight, "o"))
	ok(y + ": …the reminder says the same", said.size() == 1 and str(said[0].long).contains("A WIS save, DC 60, as the turn ends, ends it"), said)
	await _tap(_naps()[0], "DueRoll")
	ok(y + ": …failed: still Paralyzed, and says so", _conds(net, "o") == ["Paralyzed"] and str(_naps()[0].did.t).ends_with(": still Paralyzed"), _naps())
	await _tap(_naps()[0], "DueUndo")
	ok(y + ": …undone: to roll again, Paralyzed as it was", _naps().size() == 1 and not _naps()[0].has("did") and _conds(net, "o") == ["Paralyzed"] and Fight.holds_of(Fight.entry(net.fight, "o"), "Paralyzed").size() == 1, _naps())
	_next()
	ok(y + ": …its turn over with none rolled: the DM still has it", _naps().size() == 1 and _said(_naps()[0]).contains("not rolled yet"), _naps().map(_said))
	_rolled(true)
	ok(y + ": …made: free, and the line stays with its Undo", _conds(net, "o").is_empty() and _naps().size() == 1 and _said(_naps()[0]).ends_with("it's over. / Undo"), [_conds(net, "o"), _naps().map(_said)])
	# The app closed and opened: the fight as it was kept.
	net.fight = JSON.parse_string(JSON.stringify(net.fight))
	await _tap(_naps()[0], "DueUndo")
	var c: Dictionary = Fight.hold(Fight.entry(net.fight, "o"), "Paralyzed")
	ok(y + ": …undone, the app opened again since: Paralyzed by Eri's Hold Person, to save again", _conds(net, "o") == ["Paralyzed"] and str(U.dg(c, "by").get("spell", "")) == "Hold Person" and str(c.get("again", "")) == "WIS save, DC 60" and not _naps()[0].has("did"), [c, _naps()])
	net._fight_apply("dev1", {"op": "spell_end", "spell": "Hold Person"})
	ok(y + ": Eri's concentration ends: free, nothing to save against", _conds(net, "o").is_empty() and _naps().is_empty(), [_conds(net, "o"), _naps()])
	net._fight_apply("dev1", {"op": "spell_again", "spell": "Hold Person"})
	ok(y + ": …kept after all: held, its save with it", str(Fight.hold(Fight.entry(net.fight, "o"), "Paralyzed").get("again", "")) == "WIS save, DC 60" and _naps().size() == 1, Fight.entry(net.fight, "o"))
	# Paralyzed by a ghoul as well: the spell's end and its start again leave that one alone, and keep the save.
	_put("o", "Paralyzed", true, {"uid": "gh", "left": 10})
	net._fight_apply("dev1", {"op": "spell_end", "spell": "Hold Person"})
	ok(y + ": Paralyzed by a ghoul too: the spell's end leaves the ghoul's", _conds(net, "o") == ["Paralyzed"] and _naps().is_empty(), Fight.entry(net.fight, "o"))
	net._fight_apply("dev1", {"op": "spell_again", "spell": "Hold Person"})
	ok(y + ": …the spell's back, with its save", Fight.holds_of(Fight.entry(net.fight, "o"), "Paralyzed").size() == 2 and _naps().size() == 1, Fight.entry(net.fight, "o"))
	_rolled(true)
	ok(y + ": …made: the ghoul's is still on", _conds(net, "o") == ["Paralyzed"] and Fight.holds_of(Fight.entry(net.fight, "o"), "Paralyzed").map(func(h): return str(h.get("uid", ""))) == ["gh"], Fight.entry(net.fight, "o"))
	# During its own turn (a readied spell): that turn's end counts.
	_to("g1")
	var s := _cast("Hold Person", y, "g1")
	ok(y + ": held during its own turn: this turn's end asks", _naps().size() == 1, _naps())
	_rolled(true)
	_pick(net, s, false)
	await _tap(_naps()[0], "DueUndo")
	ok(y + ": …the card says it saved after all: the Undo of the later save doesn't hold it", _conds(net, "g1").is_empty(), Fight.entry(net.fight, "g1"))
	_to("o")
	_cast("Hold Person", y, "g1")
	_to("g1")
	_rolled(true)
	Fight.entry(net.fight, "g1").conds.clear()
	net.fight.id = "another"
	ok(y + ": another fight: no line left over", _naps().is_empty(), _naps())
	await _dm_done()

# ---------- Hideous Laughter: two conditions, one save ----------

func _laughs(y: String) -> void:
	await _foes([["o", "Ogre", "ogre", {"ed": y}]])
	_cast("Hideous Laughter", y, "o")
	_to("o")
	ok(y + ": Hideous Laughter: Prone and Incapacitated, one save", _sorted("o") == ["Incapacitated", "Prone"] and _naps().size() == 1 and _said(_naps()[0]).begins_with("Hideous Laughter: a WIS save, DC 60, or it stays Incapacitated."), [_sorted("o"), _naps().map(_said)])
	_rolled(true)
	ok(y + ": …made: %s" % ("up to it to stand: still Prone" if y == "2014" else "both over"), _conds(net, "o") == (["Prone"] if y == "2014" else []), _conds(net, "o"))
	await _tap(_naps()[0], "DueUndo")
	ok(y + ": …undone: both again, one save", _sorted("o") == ["Incapacitated", "Prone"] and _naps().size() == 1 and not _naps()[0].has("did"), [_sorted("o"), _naps()])
	net._fight_apply("dev1", {"op": "spell_end", "spell": "Hideous Laughter"})
	ok(y + ": …the spell ends: %s" % ("Prone stays" if y == "2014" else "neither"), _conds(net, "o") == (["Prone"] if y == "2014" else []), _conds(net, "o"))
	await _dm_done()

# ---------- more than one effect, and none with a concentration ----------

func _others(y: String) -> void:
	await _foes([["o", "Guard", "guard", {"ed": y}]])
	_cast("Blindness/Deafness", y, "o")
	_cast("Hold Person", y, "o")
	_to("o")
	var l := _naps()
	ok(y + ": Blindness and Hold Person: a line and a save each", l.size() == 2 and l.map(func(r): return r.lead) == ["Blindness/Deafness", "Hold Person"] and str(l[0].text) == "a CON save, DC 60, or it stays Blinded.", l.map(_said))
	_rolled(true)
	ok(y + ": …the first made: it sees, still held", _conds(net, "o") == ["Paralyzed"] and _naps().filter(func(r): return not r.has("did")).size() == 1, [_conds(net, "o"), _naps()])
	var done: Array = _naps().filter(func(r): return r.has("did"))
	await _tap(done[0], "DueUndo")
	ok(y + ": …undone: Blinded for the rounds it had", _sorted("o") == ["Blinded", "Paralyzed"] and _naps().size() == 2 and not _naps().any(func(r): return r.has("did")), [_sorted("o"), _naps()])
	# Stunned with no first save: its line on the DM's card settles it, then each turn.
	Fight.entry(net.fight, "o").conds.clear()
	_put("o", "Stunned", true, {"again": "CON save, DC 60", "since": "", "left": -1})
	ok(y + ": with nothing known of what did it: named by its condition", _naps().size() == 1 and _said(_naps()[0]).begins_with("Stunned: a CON save, DC 60, ends it."), _naps().map(_said))
	# Slowed (core/lasting.gd) is one of them.
	Fight.entry(net.fight, "o").conds.clear()
	_cast("Slow", y, "o")
	_to("o")
	ok(y + ": Slow: a line too", _naps().size() == 1 and _said(_naps()[0]).begins_with("Slow: a WIS save, DC 60, or it stays Slowed."), _naps().map(_said))
	net.peers = {}
	await _dm_done()

func _words_of(y: String) -> void:
	net.role = "host"
	net.fight = {"id": "f", "round": 1, "cur": "x", "list": []}
	for x in [["Restrained", "Restrained: it can't move, and its attacks have disadvantage. A CON save, DC 14, as the turn ends, ends it."], ["Blinded", "A CON save, DC 14, as the turn ends, ends it."], ["Charmed", "A CON save, DC 14, as the turn ends, ends it."],
			["Deafened", "Deafened: it can't hear. A CON save, DC 14, as the turn ends, ends it."], ["Stunned", "A CON save, DC 14, as the turn ends, ends it."]]:
		var e := {"id": "x", "dev": "", "name": "X", "conds": [{"n": x[0], "left": -1, "again": "CON save, DC 14"}]}
		var r: Array = Reminders.of(net, e)
		ok("%s: %s: the reminder says the save, and only that it ends it" % [y, x[0]], r.size() == 1 and str(r[0].long).contains(x[1]) and not str(r[0].long).contains("Unconscious"), r)
	net.fight = {}

# ---------- a Legendary Resistance ----------

func _legend() -> void:
	await _foes([["dr", "Dragon", "adult-red-dragon", {"ed": "2024"}]])
	_cast("Hold Monster", "2024", "dr")
	_to("dr")
	_rolled(false)
	var r: Dictionary = _naps()[0]
	ok("a dragon's save failed again: it may choose to succeed", _said(r).contains("Legendary Resistance (3 left)") and _conds(net, "dr") == ["Paralyzed"], _said(r))
	await _tap(r, "DueLR")
	ok("…it does: free, one used, and the line says so", _conds(net, "dr").is_empty() and int(_tok("dr").get("lr", 0)) == 1 and str(_naps()[0].did.t) == "Legendary Resistance: it's over" and not _said(_naps()[0]).contains("left)"), [_tok("dr"), _naps()])
	await _tap(_naps()[0], "DueUndo")
	ok("…undone: held again, and it has them all", _conds(net, "dr") == ["Paralyzed"] and int(_tok("dr").get("lr", 0)) == 0 and not _naps()[0].has("did"), [_tok("dr"), _naps()])
	_tok("dr")["lr"] = 3
	_rolled(false)
	ok("…none left: not offered", not _said(_naps()[0]).contains("Legendary"), _said(_naps()[0]))
	await _dm_done()

# ---------- a medusa's gaze on a friend of the party ----------

func _stone() -> void:
	await _foes([["m", "Medusa", "medusa", {"ed": "2014", "c": 20, "r": 20}], ["n", "Guard", "guard", {"ed": "2014", "c": 22, "r": 20, "side": "friend"}]])
	var h: Dictionary = MS.near_start(st("medusa", "2014"))[0].merged({"from_id": "m", "from": "Medusa"})
	var got := {"total": 0, "parts": []}
	var gaze := func(dc: int, uid: String, five := {}) -> String: return TurnDueUi._burst_on(net, {"id": "n", "name": "Guard"}, h.merged({"dc": dc}, true), got, MS.read(h).merged({"five": five}, true), {"t": "", "hits": [], "toks": []}, 0, uid)
	_to("n")
	# (By less than 5: "five" left out, since its d20 is rolled here.)
	var s: String = gaze.call(60, "gz1")
	var c: Dictionary = Fight.hold(Fight.entry(net.fight, "n"), "Restrained")
	ok("a gaze on a guard beside the party, failed: Restrained, to save once more", s == "Guard fails, restrained" and _conds(net, "n") == ["Restrained"] and U.dg(c, "then").get("conds", []) == ["Petrified"], [s, c])
	ok("…\"at the end of its next turn\": not of this one", _naps().is_empty(), _naps())
	_next()
	ok("…nor as this one ends", _naps().is_empty(), _naps())
	_to("n")
	ok("…its next: or it's Petrified", _naps().size() == 1 and _said(_naps()[0]) == "Restrained: a CON save, DC 60, or it's Petrified. / Roll its CON save", _naps().map(_said))
	var said: Array = Reminders.of(net, Fight.entry(net.fight, "n"))
	ok("…the reminder too", said.any(func(x): return str(x.long).ends_with("CON save, DC 60 as the turn ends: failed, it's Petrified.")), said)
	net.fight = JSON.parse_string(JSON.stringify(net.fight))
	await _tap(_naps()[0], "DueRoll")
	ok("…failed: stone, not Restrained by it any more", _conds(net, "n") == ["Petrified"] and str(_naps()[0].did.t).ends_with(": Petrified"), [_conds(net, "n"), _naps()])
	_next()
	_to("n")
	ok("…stone stays: nothing to save against", _conds(net, "n") == ["Petrified"] and _naps().is_empty(), _naps())
	Fight.entry(net.fight, "n").conds.clear()
	gaze.call(60, "gz2")
	_to("n")
	_rolled(false)
	await _tap(_naps()[0], "DueUndo")
	ok("…undone: Restrained, and the same second save to make", _conds(net, "n") == ["Restrained"] and _naps().size() == 1 and not _naps()[0].has("did") and _said(_naps()[0]).contains("or it's Petrified"), [_conds(net, "n"), _naps()])
	_rolled(true)
	ok("…made: free", _conds(net, "n").is_empty() and str(_naps()[0].did.t).ends_with("it's over"), [_conds(net, "n"), _naps()])
	# By 5 or more.
	s = gaze.call(60, "gz3", MS.read(h).five)
	ok("a gaze failed by 5 or more: stone at once", _conds(net, "n") == ["Petrified"] and s == "Guard fails, petrified", [s, _conds(net, "n")])
	# A sea hag: safe for a day once it's over, saved or not.
	var hag: Dictionary = MS.near_start(st("sea-hag", "2014"))[0].merged({"from_id": "m", "from": "Hag"})
	Fight.entry(net.fight, "n").conds.clear()
	TurnDueUi._burst_on(net, {"id": "n", "name": "Guard"}, hag.merged({"dc": 60}, true), got, MS.read(hag), {"t": "", "hits": [], "toks": []}, 0, "hg")
	_tok("m").art = "sea-hag"
	_to("n")
	_rolled(true)
	ok("a sea hag's horror saved against as its turn ends", _conds(net, "n").is_empty() and str(_naps()[0].did.t).ends_with("it's over"), [_conds(net, "n"), _naps()])
	_to("m")
	_to("n")
	ok("…and it's safe from her for a day", _asks().is_empty(), _asks().map(_said))
	await _dm_done()

# A creature's bite or gaze rolled from its own card, on another creature.
func _stone_card() -> void:
	await _foes([["m", "Medusa", "medusa", {"ed": "2014"}], ["g1", "Goblin", "goblin", {"ed": "2014"}]])
	var p := MS.read(MS.near_start(st("medusa", "2014"))[0])
	DmCard._put_on(net, _tok("m"), p, "g1", "hx")
	var c: Dictionary = Fight.hold(Fight.entry(net.fight, "g1"), "Restrained")
	ok("from the medusa's card: Restrained, with the second save and what it does", str(c.get("again", "")) == "CON save, DC 14" and U.dg(c, "then").get("conds", []) == ["Petrified"], c)
	# What a phone may not put in: nothing but conditions there are, and no more than three.
	net._fight_apply(net.my_id(), {"op": "cond", "id": "g1", "n": "Stunned", "on": true, "left": -1, "uid": "z", "again": "CON save, DC 14", "then": {"conds": ["Dead", "Petrified", "Prone", "Poisoned", "Blinded"], "left": 9999, "x": "y"}})
	var th: Dictionary = U.dg(Fight.hold(Fight.entry(net.fight, "g1"), "Stunned"), "then")
	ok("a made-up condition isn't kept", th.conds == ["Petrified", "Prone", "Poisoned"] and int(th.left) == 100 and not th.has("x"), th)
	await _dm_done()

# ---------- what the review of 2026-12-26 found ----------

func _lead(s: String) -> int:
	var l := _naps()
	for i in l.size():
		if str(l[i].lead) == s:
			return i
	return -1

func _rogue_hit(id: String, more := {}) -> void:
	net.log_put({"id": id, "k": "hit", "from": "Eri", "by_dev": "dev1", "to_id": "n", "of": {"n": "Shortsword", "magic": false, "ed": "2024"}, "after_on": ["Poison", "Knock"]}.merged(more, true))

# Each effect has a save of its own, whatever their DCs are; and one effect has one, whatever it puts on.
func _two_effects() -> void:
	await _foes([["m", "Medusa", "medusa", {"ed": "2014", "c": 20, "r": 20}], ["n", "Guard", "guard", {"ed": "2014", "c": 22, "r": 20, "side": "friend"}]])
	var h: Dictionary = MS.near_start(st("medusa", "2014"))[0].merged({"from_id": "m", "from": "Medusa"})
	TurnDueUi._burst_on(net, {"id": "n", "name": "Guard"}, h.merged({"dc": 60}, true), {"total": 0, "parts": []}, MS.read(h).merged({"five": {}}, true), {"t": "", "hits": [], "toks": []}, 0, "gz")
	_rogue_hit("p1")
	_put("n", "Poisoned", true, {"uid": "p1o", "again": "CON save, DC 60"})
	_to("n")
	ok("a gaze and a rogue's Poison, the same DC: a line and a save each", _naps().size() == 2 and _said(_naps()[_lead("Restrained")]).contains("or it's Petrified") and _said(_naps()[_lead("Poison")]).begins_with("Poison: a CON save, DC 60, or it stays Poisoned."), _naps().map(_said))
	_rolled(false, _lead("Restrained"))
	ok("…the gaze's failed: stone, and still Poisoned", _sorted("n") == ["Petrified", "Poisoned"] and not _naps()[_lead("Poison")].has("did"), [_sorted("n"), _naps()])
	_rolled(true, _lead("Poison"))
	ok("…the Poison's made: still stone", _conds(net, "n") == ["Petrified"], _conds(net, "n"))
	Fight.entry(net.fight, "n").conds.clear()
	net.fight.erase("did")
	_put("n", "Poisoned", true, {"uid": "p1o", "again": "CON save, DC 60", "since": ""})
	_put("n", "Unconscious", true, {"uid": "p1k", "again": "CON save, DC 60", "wake": true, "since": ""})
	ok("one rogue's Poison and Knock Out: a save each", _naps().size() == 2 and _lead("Poison") >= 0 and _lead("Knock Out") >= 0, _naps().map(_said))
	_rolled(true, _lead("Knock Out"))
	ok("…awake, and still Poisoned", "Poisoned" in _conds(net, "n") and not "Unconscious" in _conds(net, "n"), _conds(net, "n"))
	# Frightened is kept with who it's of, Incapacitated isn't: one spell all the same.
	Fight.entry(net.fight, "n").conds.clear()
	net.fight.erase("did")
	net.log_put({"id": "w1", "k": "hit", "by_dev": "dev1", "of": {"n": "Dread", "magic": true, "ed": "2024"}})
	for c in ["Frightened", "Incapacitated"]:
		_put("n", c, true, {"uid": "w1", "again": "WIS save, DC 60", "who": "eri", "since": ""})
	ok("one spell that puts on two: one save", _naps().size() == 1 and _said(_naps()[0]).contains("or it stays Frightened and Incapacitated"), _naps().map(_said))
	await _dm_done()

# The hit called a miss, undone, or only its Poison saved against, after the later save: that one's Undo holds nothing.
func _miss_after() -> void:
	await _foes([["m", "Medusa", "medusa", {"ed": "2024"}], ["n", "Ogre", "ogre", {"ed": "2024"}]])
	_to("n")
	for x in [["a miss", {"miss": true}], ["undone", {"undone": true}], ["its Poison saved against", {"after_on": ["Knock"]}]]:
		net.fight.erase("did")
		_rogue_hit("p2", {"miss": false, "undone": false})
		_put("n", "Poisoned", true, {"uid": "p2o", "again": "CON save, DC 60", "since": ""})
		_rolled(true)
		await _tap(_naps()[0], "DueUndo")
		ok("the save undone: Poisoned again", _conds(net, "n") == ["Poisoned"], _conds(net, "n"))
		_rolled(true)
		net.log_put({"id": "p2"}.merged(x[1]))
		await _tap(_naps()[0], "DueUndo")
		ok("…the hit %s since: not Poisoned by that Undo" % x[0], _conds(net, "n").is_empty(), Fight.entry(net.fight, "n"))
	# An attack roll's own condition, called a miss on its card (2014's Ray of Enfeeblement).
	net.fight.erase("did")
	_put("n", "Weakened", true, {"uid": "ray", "again": "CON save, DC 60", "since": ""})
	net.log_put({"id": "ray", "k": "hit", "by_dev": "dev1", "of": {"n": "Ray of Enfeeblement", "magic": true, "ed": "2014"}, "miss": false})
	_rolled(true)
	net.log_put({"id": "ray", "miss": true})
	await _tap(_naps()[0], "DueUndo")
	ok("…a ray that missed after all: the same", _conds(net, "n").is_empty(), Fight.entry(net.fight, "n"))
	await _dm_done()

# 2024's Sleep, and then Hideous Laughter on the same one: both have it Incapacitated.
func _asleep_and_laughing() -> void:
	await _foes([["o", "Ogre", "ogre", {"ed": "2024"}], ["g1", "Goblin", "goblin", {"ed": "2024"}]])
	_put("o", "Incapacitated", true, {"uid": "zz", "left": -1, "wake": true, "again": "WIS save, DC 60", "by": "dev3", "spell": "Sleep"})
	_cast("Hideous Laughter", "2024", "o")
	net.sheets["dev3"] = hero("Wizard", 5, [], "2024", {"state": {"concentration": "Sleep"}})
	_to("o")
	ok("Sleep's second save is there beside Hideous Laughter's", _naps().size() == 2 and _lead("Sleep") >= 0 and _lead("Hideous Laughter") >= 0, _naps().map(_said))
	_rolled(false, _lead("Sleep"))
	ok("…failed: Unconscious, by the Sleep", "Unconscious" in _conds(net, "o") and str(Fight.entry(net.fight, "o").by_spell.Unconscious.spell) == "Sleep", Fight.entry(net.fight, "o"))
	await _tap(_naps()[_lead("Sleep")], "DueUndo")
	ok("…undone: Incapacitated by both", not "Unconscious" in _conds(net, "o") and Fight.holds_of(Fight.entry(net.fight, "o"), "Incapacitated").size() == 2, Fight.entry(net.fight, "o"))
	_rolled(true, _lead("Sleep"))
	ok("…made: laughing all the same", _sorted("o") == ["Incapacitated", "Prone"] and _lead("Hideous Laughter") >= 0 and not _naps()[_lead("Hideous Laughter")].has("did"), [_sorted("o"), _naps().map(_said)])
	await _dm_done()

# A mage concentrating, held during its own turn: the save as that turn ends frees it, and its spell is over all the same.
func _no_haste_back() -> void:
	await _foes([["o", "Mage", "mage", {"ed": "2024"}], ["g1", "Goblin", "goblin", {"ed": "2024"}]])
	var tick := func():
		net._mconc_at = -5000
		net._mconc_tick(Time.get_ticks_msec())
	_to("o")
	net.conc_put("o", "Haste")
	var s := _cast("Hold Person", "2024", "o")
	tick.call()
	ok("a mage held on its own turn: Haste ends", net.conc_of("o") == "" and _conds(net, "o") == ["Paralyzed"], [net.conc_of("o"), _conds(net, "o")])
	_rolled(true)
	tick.call()
	ok("…its save made as that turn ends: free, and Haste is still over", net.conc_of("o") == "" and _conds(net, "o").is_empty(), [net.conc_of("o"), _conds(net, "o")])
	await _tap(_naps()[0], "DueUndo")
	tick.call()
	_pick(net, s, false)
	tick.call()
	ok("…but the spell saved against in the first place, on its card: Haste goes on", net.conc_of("o") == "Haste" and _conds(net, "o").is_empty(), [net.conc_of("o"), _conds(net, "o")])
	await _dm_done()

# On Eri's own phone: a friend's spell on her.
func _spell_on(id: String, spell: String, conds: String, dev: String, more := {}) -> void:
	net.take_hit(JSON.parse_string(JSON.stringify({"id": id, "from": "%s's %s" % [dev, spell], "who": dev, "from_dev": dev, "to": "Eri", "to_dev": net.my_id(), "attack": spell, "dmg": 0, "type": "", "magic": true, "save_ab": "wis", "dc": 60, "half": false,
		"save_only": true, "save_d": 1, "cond_fail": conds, "conc": true, "cond_again": "WIS save, DC 60"}.merged(more, true))))

# Her save as a turn ends, against that one (core/table_net.gd _again_turns asks it so).
func _again_eri(id: String, of: String, made: bool) -> void:
	net.take_hit({"id": id, "to": "Eri", "to_dev": net.my_id(), "from": "x", "attack": "x", "dmg": 0, "type": "", "half": false, "save_only": true, "save_ab": "wis", "dc": 5 if made else 60, "save_d": 19 if made else 1, "again_of": of})
	_seen()

# The fight hears what her sheet says, as each second.
func _seen() -> void:
	net._conds_at = -5000
	net._fight_tick()

func _on_eri_too(y: String) -> void:
	await _hero_on(y)
	_spell_on("v1", "Weird", "Frightened", "dev2")
	_seen()
	_again_eri("v2", "v1", true)
	ok(y + ": Weird on Eri, her later save made: free", not Play.has_condition(me, "Frightened") and not me.state.has("turnSaves"), me.state)
	net._fix("v2", -1, "Undo")
	_seen()
	ok(y + ": …that save undone: Frightened by the spell again, to save again", Play.has_condition(me, "Frightened") and str(U.dg(me.state, "heldConds").get("Frightened", {}).get("from", "")) == "dev2" and me.state.get("turnSaves", []).size() == 1 and str(Fight.hold(net.my_entry(), "Frightened").get("again", "")) == "WIS save, DC 60", [me.state, net.my_entry()])
	Play.free_held(me, "Weird", "dev2")
	ok(y + ": …its caster stops concentrating: free", not Play.has_condition(me, "Frightened"), me.state)
	_seen()
	net._again_drop("v1")
	# Its caster stopped before the Undo.
	_spell_on("v3", "Weird", "Frightened", "dev2")
	_seen()
	_again_eri("v4", "v3", true)
	net._combat_in("dev2", {"t": "buff_end", "spell": "Weird"})
	net._fix("v4", -1, "Undo")
	_seen()
	ok(y + ": …the caster stopped first: that Undo puts nothing back", not Play.has_condition(me, "Frightened") and not me.state.has("turnSaves"), me.state)
	# Hideous Laughter: 2024's holds her down too, 2014's only knocks her over.
	_spell_on("l1", "Hideous Laughter", "Prone, Incapacitated", "dev2", {"cond_stays": ["Prone"]} if y == "2014" else {})
	_seen()
	ok(y + ": Hideous Laughter on Eri", Play.has_condition(me, "Prone") and Play.has_condition(me, "Incapacitated"), me.state)
	_again_eri("l2", "l1", true)
	ok(y + ": …her later save made: %s" % ("still lying there, up to her to stand" if y == "2014" else "neither"), Play.conditions(me) == (["Prone"] if y == "2014" else []) and Fight.entry(net.fight, "eri").conds.map(func(c): return str(c.n)) == (["Prone"] if y == "2014" else []), [Play.conditions(me), net.my_entry()])
	net._fix("l2", -1, "Undo")
	_seen()
	ok(y + ": …undone: both again", Play.has_condition(me, "Prone") and Play.has_condition(me, "Incapacitated"), me.state)
	Play.free_held(me, "Hideous Laughter", "dev2")
	ok(y + ": …the spell ends: %s" % ("Prone stays" if y == "2014" else "neither"), Play.conditions(me) == (["Prone"] if y == "2014" else []), me.state)
	await _player_done()

# Two friends' spells have her Frightened: one save's Undo leaves the other's as it is.
func _by_two_spells() -> void:
	await _hero_on("2024")
	_spell_on("f1", "Fear", "Frightened", "dev3", {"cond_again": ""})
	_seen()
	_spell_on("f2", "Weird", "Frightened", "dev2")
	_seen()
	_again_eri("f3", "f2", true)
	ok("Frightened by two spells, the later save against one made: the other's still", Play.has_condition(me, "Frightened"), me.state)
	net._fix("f3", -1, "Undo")
	_seen()
	Play.free_held(me, "Weird", "dev2")
	ok("…undone, and that one's caster stops: the other's still", Play.has_condition(me, "Frightened"), me.state)
	Play.free_held(me, "Fear", "dev3")
	ok("…and that one's too: free", not Play.has_condition(me, "Frightened"), me.state)
	await _player_done()
