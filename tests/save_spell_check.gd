# A monster's spell on a player, as the DM calls for its save, both years, kept apart (core/monster_saves.gd spell): the
# spells of the monsters in the fight on Call a save (ui/save_call.gd), what their phone does with a failure, and the DM's
# line and button for the save that damage gives, or that a phone asleep never asked for (core/turn_due.gd _players,
# _missed; ui/turn_due.gd ask_save). With tests/resave_check.gd's table and helpers.
# Through tests/all.sh (save_spell): its own settings. -- OUT_DIR
extends "res://tests/resave_check.gd"

const SaveCall := preload("res://ui/save_call.gd")
const MonSaves := preload("res://core/monster_saves.gd")
const Mons := preload("res://core/monsters.gd")
const ALL := 245
const FANATIC := {"2014": "cult-fanatic", "2024": "cultist-fanatic"}

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	out = args[0] if args.size() else "/tmp"
	net = Net.get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.save_cb = func(): pass
	for y in ["2014", "2024"]:
		_spells_of(y)
		await _the_call(y)
		await _hidden(y)
		await _laughing(y)
		await _dominated(y)
		await _turned(y)
		await _afraid(y)
		await _missed(y)
		await _asleep(y)
		await _two(y)
		await _undone(y)
		await _guest_fear(y)
		await _typing(y)
	await _older()
	await _friend_sleep()
	await _hidden_night()
	await _still_list()
	if ran != ALL:
		print("FAIL %d checks ran, not %d: one crashed on the way (or ALL is old)" % [ran, ALL])
		failed += 1
	print("save_spell: %d failed" % failed)
	quit(1 if failed else 0)

# ---------- the spells ----------

func _spells_of(y: String) -> void:
	var r := func(n: String, lv := 0) -> Dictionary: return MonSaves.spell(n, y, lv)
	var h: Dictionary = r.call("Hold Person")
	ok(y + ": Hold Person: WIS, Paralyzed a minute, concentration, again each turn", [h.ab, h.conds, h.left, h.conc, h.get("again"), h.many] == ["wis", ["Paralyzed"], 10, true, true, false], h)
	ok(y + ": Hold Monster the same", r.call("Hold Monster").conds == ["Paralyzed"] and r.call("Hold Monster").again)
	h = r.call("Hideous Laughter")
	ok(y + ": Hideous Laughter: Prone and Incapacitated, again each turn and with advantage when hurt", h.conds == ["Prone", "Incapacitated"] and h.again and h.hurt == "adv" and h.has("with") == (y == "2024"), h)
	for n in ["Dominate Person", "Dominate Beast", "Dominate Monster"]:
		h = r.call(n)
		ok("%s: %s: Charmed, again only when hurt, %s" % [y, n, "advantage if its side did it" if y == "2024" else "plainly"], h.conds == ["Charmed"] and not h.has("again") and h.hurt == ("ours" if y == "2024" else "plain") and h.foe, h)
	ok(y + ": Dominate Person a minute%s; Dominate Monster an hour" % ("; from a level 8 slot, as a succubus casts it, 8 hours" if y == "2024" else ""), (y == "2014" or r.call("Dominate Person", 8).get("secs") == 28800) and r.call("Dominate Person").get("left") == 10 and r.call("Dominate Monster").get("secs") == 3600, r.call("Dominate Person", 8))
	h = r.call("Blindness/Deafness")
	ok(y + ": Blindness/Deafness: one or the other, no concentration", h.choose == ["Blinded", "Deafened"] and h.conds == ["Blinded"] and h.again and not h.conc, h)
	h = r.call("Flesh to Stone")
	ok(y + ": Flesh to Stone: Restrained, three of a kind, then Petrified", h.ab == "con" and h.conds == ["Restrained"] and h.three == {"then": ["Petrified"]} and not h.has("again"), h)
	ok(y + ": Slow and Confusion: their own words, several creatures", r.call("Slow").marks == ["Slowed"] and r.call("Confusion").marks == ["Confused"] and r.call("Slow").many and r.call("Slow").again and str(r.call("Confusion").say).contains("reactions or bonus actions") == (y == "2024"), r.call("Confusion"))
	h = r.call("Fear")
	ok(y + ": Fear: Frightened, again only out of its sight", h.conds == ["Frightened"] and h.unseen and not h.has("again") and h.many, h)
	h = r.call("Contagion")
	ok(y + (": Contagion: 11d8 necrotic, Poisoned, three of a kind" if y == "2024" else ": Contagion is an attack roll: not here"), h.is_empty() if y == "2014" else h.conds == ["Poisoned"] and h.three == {"then": []} and h.dmg == "11d8 necrotic" and not h.half and not h.has("left"), h)
	ok(y + ": Sleep: %s" % ("one more save, then Unconscious" if y == "2024" else "by hit points, not here"), r.call("Sleep").is_empty() if y == "2014" else r.call("Sleep").next and r.call("Sleep").then == {"conds": ["Unconscious"], "wake": true}, r.call("Sleep"))
	ok(y + ": none of these, nor what isn't a spell", ["Fireball", "Phantasmal Killer", "Weird", "Power Word Stun", "Bless", "A pit trap", ""].all(func(n): return r.call(n).is_empty()))
	var of := func(k: String) -> Array: return InApp.save_spells_in(Mons.stats(k, y), y).map(func(x): return [x.name, x.dc, x.lv])
	if y == "2014":
		ok("2014: a cult fanatic's, a spirit naga's, a lich's", of.call("cult-fanatic") == [["Hold Person", 11, 0]] and of.call("spirit-naga") == [["Hold Person", 14, 0], ["Dominate Person", 14, 0]] and of.call("lich") == [["Dominate Monster", 20, 0]], [of.call("cult-fanatic"), of.call("spirit-naga"), of.call("lich")])
	else:
		ok("2024: with the level it's cast at; a dragon's Legendary Action", of.call("cultist-fanatic") == [["Hold Person", 12, 0]] and of.call("succubus") == [["Dominate Person", 15, 8]] and of.call("adult-white-dragon") == [["Fear", 14, 0]], [of.call("cultist-fanatic"), of.call("succubus"), of.call("adult-white-dragon")])
	ok(y + ": a brass dragon's Sleep Breath is no spell, a wolf has none", of.call("adult-brass-dragon").all(func(x): return x[0] != "Sleep") and of.call("wolf").is_empty(), of.call("adult-brass-dragon"))

# ---------- the DM's window ----------

func _table_with(y: String, them := []) -> Control:
	await _foes(them if them.size() else [["f", "Cult Fanatic 1", FANATIC[y], {"ed": y}], ["f2", "Cult Fanatic 2", FANATIC[y], {"ed": y}], ["n", "Spirit Naga", "spirit-naga", {"ed": y}], ["h", "Holt", "", {"dev": "dev2"}]])
	Mons.dm_year = y
	net.peers = {1: {"tcp": null, "out": [], "device": "dev1", "name": "a", "char": "Eri", "state": "in"}, 2: {"tcp": null, "out": [], "device": "dev2", "name": "b", "char": "Holt", "state": "in"}}
	net.sheets = {"dev1": hero("Fighter", 5, [], y), "dev2": hero("Wizard", 5, [], y)}
	net.fight.list[0].dev = "dev1"
	return await _call()

func _call() -> Control:
	var w: Control = SaveCall.open(self, mv.t, net)
	await _frames()
	return w

func _on(w: Control, n: String) -> void:
	var c: Node = w.find_child(n, true, false)
	if c == null:
		ok("a chip called " + n, false, w.find_children("*", "PanelContainer", true, false).map(func(x): return x.name))
		return
	tap(c)
	await _frames(2)

func _texts(w: Node) -> Array:
	return w.find_children("*", "Label", true, false).filter(func(l): return l.is_visible_in_tree()).map(func(l): return l.text)

# The last save asked of that device, as its line keeps it.
func _asked(dev: String) -> Dictionary:
	var l: Array = net.combat_log.filter(func(e): return str(e.get("to_dev", "")) == dev and e.has("save_ab"))
	return l[-1] if l.size() else {}

func _shut(w: Control) -> void:
	if is_instance_valid(w):
		w.queue_free()
	net.peers = {}
	net.sheets = {}
	await _dm_done()

func _the_call(y: String) -> void:
	var w := await _table_with(y)
	ok(y + ": Call a save: the spells of the monsters here, one of a kind once", _texts(w).filter(func(s): return s.contains(" · ") and not s.contains("easy")) == ["Hold Person · Cult Fanatic", "Hold Person · Spirit Naga"] + (["Dominate Person · Spirit Naga"] if y == "2014" else []), _texts(w))
	_tok("f")["target"] = "h"
	await _on(w, "Spell_Hold Person_f")
	ok(y + ": …Hold Person: its ability, its DC, Paralyzed a minute, saved again each turn, whom it's after", [w._what.text, w._ab, w._dc, w._conds, w._secs, w._who] == ["Hold Person", "WIS", 11 if y == "2014" else 12, ["Paralyzed"], 60, {"dev1": false, "dev2": true}], [w._what.text, w._ab, w._dc, w._conds, w._secs, w._who])
	var said := _texts(w)
	ok(y + ": …said on its chips", ["For 1 minute", "Again as each turn ends", "Not when they're hurt", "Held by Cult Fanatic 1's Hold Person", "Ask Holt to roll ›"].all(func(s): return s in said) and said.any(func(s): return s.begins_with("A humanoid only.")), said)
	net.conc_put("f", "Bless")
	w._fill()
	await _frames(2)
	ok(y + ": …what else it held ends: said", _texts(w).any(func(s): return s.ends_with("Its concentration on Bless ends.")), _texts(w))
	await _on(w, "Spell_Hold Person_f")
	ok(y + ": …tapped again: all of it gone", w._what.text == "" and w._conds.is_empty() and w._rec().is_empty() and w._secs == 0 and w._who == {"dev1": true, "dev2": true}, [w._what.text, w._conds, w._more])
	await _on(w, "Spell_Hold Person_f")
	await _on(w, "SendCall")
	await _frames()
	var e := _asked("dev2")
	ok(y + ": …sent to Holt alone, with the year, the caster, and what a failure does", _asked("dev1").is_empty() and [e.save_ab, e.dc, e.from, e.from_id, e.attack, e.ed, e.rider.conds, e.rider.left, e.rider.again] == ["wis", 11 if y == "2014" else 12, "Cult Fanatic 1", "f", "Hold Person", y, ["Paralyzed"], 10, true], e)
	ok(y + ": …the fanatic concentrates on it, and holds it", net.conc_of("f") == "Hold Person" and str(U.dg(net._mconc_ask, str(e.id)).get("spell", "")) == "Hold Person", [net.conc_of("f"), net._mconc_ask])
	ok(y + ": …an older phone's words are in it: the condition, and a minute", [e.cond_fail, e.cond_secs] == ["Paralyzed", 60], e)
	# Its name typed, by one that has it on its turn; then by hand.
	_to("n")
	w = await _call()
	w._what.text = "hold person"
	w._named("hold person")
	ok(y + ": …typed: the same, the one whose turn it is", w._spell.get("name") == "Hold Person" and w._by == "n" and w._dc == 14 and w._held_by() == "n", [w._spell, w._by, w._dc])
	w._what.text = "hold person trap"
	w._named("hold person trap")
	ok(y + ": …typed on: something else, nothing kept", w._spell.is_empty() and w._conds.is_empty() and w._what.text == "hold person trap", [w._spell, w._conds])
	w._named("Blindness/Deafness")
	await _on(w, "Cond_Deafened")
	ok(y + ": Blindness/Deafness typed: Deafened instead of Blinded, no concentration", w._conds == ["Deafened"] and w._rec().conds == ["Deafened"] and w._rec().again == true and w._held_by() == "" and not w._casts(), [w._conds, w._rec()])
	w._named("Flesh to Stone")
	ok(y + ": Flesh to Stone typed over it: till three are made or three failed", w._conds == ["Restrained"] and "Again each turn: 3 made or 3 failed" in _texts(w), _texts(w))
	await _on(w, "Again")
	ok(y + ": …changed by hand: plainly each turn", w._rec().get("again") == true and not w._rec().has("three"), w._rec())
	w._named("Slow")
	ok(y + ": Slow: its own word, for all of them", w._conds == ["Slowed"] and w._rec().marks == ["Slowed"] and str(w._rec().say).begins_with("slowed for 1 minute") and w.find_child("Cond_Slowed", true, false) != null, w._rec())
	w._named("Dominate Person")
	ok(y + ": Dominate Person: the first save with advantage, again when hurt", w._foe and w._rec().hurt == ("ours" if y == "2024" else "plain") and "No save again" in _texts(w) and "First save with advantage" in _texts(w), _texts(w))
	w._named("")
	await _on(w, "Cond_Poisoned")
	ok(y + ": no spell, Poisoned by hand: a plain call as ever", w._rec().is_empty())
	await _on(w, "Again")
	ok(y + ": …with a save again each turn: that goes with it", w._rec().get("again") == true and w._rec().conds == ["Poisoned"], w._rec())
	await _shut(w)

func _hidden(y: String) -> void:
	var w := await _table_with(y, [["f", "Cult Fanatic", FANATIC[y], {"ed": y}], ["g", "Goblin", "goblin", {"ed": y}]])
	_tok("f")["hide"] = true
	await _on(w, "Spell_Hold Person_f")
	ok(y + ": one creature's spell, its caster after nobody: the DM says who", w._who == {"dev1": false, "dev2": false} and "Who rolls? ›" in _texts(w), w._who)
	await _on(w, "Who_dev1")
	await _on(w, "SendCall")
	await _frames()
	var e := _asked("dev1")
	ok(y + ": a caster the DM hid isn't named", str(e.from) == "Hold Person" and not JSON.stringify(e).contains("Fanatic"), e)
	net.fight = {}
	w = await _call()
	w._named("Hold Person")
	ok(y + ": no fight: the condition and its minute, no turns to save on", w._rec().conds == ["Paralyzed"] and w._rec().left == 10 and not w._rec().has("again") and w.find_child("Again", true, false) == null, w._rec())
	await _shut(w)

# ---------- the player's phone, and the DM's line ----------

# This device is Eri's; then the DM's, whose copy of her sheet is the same.
func _dm_side(on := true) -> void:
	net.dm = "" if on else "dmdev"
	net._dm = net.dm

func _cast_on(n: String, y: String, more := {}, by := "w1") -> String:
	var r := MonSaves.spell(n, y)
	_dm_side()
	if r.conc:
		net.conc_cast(by, n)
	var ids: Array = net.call_save([net.my_id()], {"from": "Vex", "from_id": by, "what": n, "ab": r.ab, "dc": 15, "half": r.half, "ed": y, "magic": true}.merged(MonSaves.wire(r)).merged(more, true))
	if r.conc:
		net.conc_asked(ids, by, r.conds + r.marks)
	await _answer(false)
	return str(ids[0])

# Her card, answered; what it said comes back.
func _answer(made: bool) -> Array:
	await _frames(12)
	var l: Array = net._save_pads.keys().filter(func(k): return net._save_pads[k] != null and is_instance_valid(net._save_pads[k]))
	if l.is_empty():
		ok("a card to answer", false, net._save_pads)
		return []
	var said := _texts(net._save_pads[l[-1]])
	net._save_pads[l[-1]]._finish({"n": 20 if made else 1})
	await _frames(8)
	_seen()
	net._mconc_tick(Time.get_ticks_msec() + 5000)
	net._mconc_at = -5000
	return said

func _cons() -> Array:
	return net.my_entry().get("conds", []).map(func(c): return str(c.n))

func _bite(id: String, n := 5, more := {}) -> void:
	net.log_put({"id": id, "k": "hit", "from": str(more.get("from", "Vex")), "from_id": str(more.get("from_id", "w1")), "to": "Eri", "to_dev": net.my_id(), "attack": "Bite", "dmg": n})
	net.take_hit({"id": id, "from": "Vex", "from_id": "w1", "to": "Eri", "to_dev": net.my_id(), "attack": "Bite", "dmg": n, "type": "piercing"}.merged(more, true))
	_seen()

# How many saves she has been asked against what holds her.
func _asked_now() -> int:
	return net.combat_log.filter(func(e): return e.has("again_of")).size()

func _saves() -> Array:
	return _rows("save")

func _cards_done() -> void:
	_cards_gone()
	net._told = {}
	await _player_done()

func _laughing(y: String) -> void:
	await _hero_on(y, ["w1", "Vex", "mage"])
	var id := await _cast_on("Hideous Laughter", y)
	ok(y + ": Hideous Laughter failed: Prone, Incapacitated, kept with what it's saved against", _sorted_me() == ["Incapacitated", "Prone"] and me.state.turnSaves.size() == 1 and me.state.turnSaves[0].hurt == "adv" and not me.state.turnSaves[0].has("turns"), [me.state, _cons()])
	ok(y + ": …held by the mage's concentration", net.conc_of("w1") == "Hideous Laughter" and str(U.dg(Fight.hold(net.my_entry(), "Incapacitated"), "by").get("dev", "")) == "m:w1", net.my_entry())
	ok(y + ": …no line yet", _saves().is_empty(), _saves())
	_bite("b1")
	ok(y + ": hurt: a line for the DM", _saves().size() == 1 and _said(_saves()[0]) == "Hideous Laughter on Eri: 5 damage taken. A WIS save, DC 15, with advantage, ends it. / Ask Eri to save / Not this time", _saves().map(_said))
	_bite("b2", 0)
	_bite("b3", 3)
	ok(y + ": …each hit its own, none for one that did nothing", _saves().size() == 2, _saves().map(_said))
	net._fix("b3", -1, "A miss")
	ok(y + ": …none for one taken back", _saves().size() == 1 and _saves()[0]["for"] == "b1", _saves().map(_said))
	_dm_side(false)
	ok(y + ": …the DM's alone", _saves().is_empty())
	_dm_side()
	TurnDueUi.ask_save(ui, _saves()[0])
	ok(y + ": …asked: it says so", _saves().size() == 1 and _said(_saves()[0]) == "Hideous Laughter on Eri: Eri is asked for a WIS save. / Undo", _saves().map(_said))
	var said := await _answer(false)
	ok(y + ": …her card: what holds her, advantage and why, Roll or I rolled", "Save again: incapacitated" in said and "You took damage: advantage" in said and "Roll" in said and "I rolled" in said and "On a success it's over. On a fail: you stay incapacitated, and save again as your next turn ends and when you next take damage." in said, said)
	ok(y + ": …failed: the DM reads it, she's still in it", _said(_saves()[0]).begins_with("Hideous Laughter on Eri: WIS save") and _said(_saves()[0]).contains("failed, it goes on") and _sorted_me() == ["Incapacitated", "Prone"], _said(_saves()[0]))
	net._fix("b1", -1, "A miss")
	ok(y + ": …the hit called a miss since: nothing left of it", _saves().is_empty(), _saves().map(_said))
	_bite("b4")
	TurnDueUi.ask_save(ui, _saves()[0])
	await _answer(true)
	ok(y + ": …the next one made: over%s" % (", still on the ground" if y == "2014" else ", the ground too"), _sorted_me() == (["Prone"] if y == "2014" else []) and not me.state.has("turnSaves") and _said(_saves()[-1]).contains("it's over"), [_cons(), me.state, _saves().map(_said)])
	var undo: Dictionary = _saves()[-1]
	await _tap(undo, "DueUndo")
	_seen()
	ok(y + ": …Undo: laughing again, held by the mage, and the line to ask", _sorted_me() == ["Incapacitated", "Prone"] and me.state.turnSaves.size() == 1 and str(U.dg(Fight.hold(net.my_entry(), "Incapacitated"), "by").get("dev", "")) == "m:w1" and _saves().size() == 1 and not _saves()[0].has("did"), [_cons(), me.state, _saves().map(_said), net.my_entry()])
	var n0 := _asked_now()
	await _tap(_saves()[0], "DueSkip")
	ok(y + ": …not this time: it says so, and asks nobody", _said(_saves()[0]).begins_with("Hideous Laughter on Eri: not this time.") and _asked_now() == n0, _saves().map(_said))
	net.conc_put("w1", "")
	_seen()
	ok(y + ": the mage stops concentrating: free, %s" % ("on the ground still" if y == "2014" else "Prone too"), _cons() == (["Prone"] if y == "2014" else []), [_cons(), me.state])
	await _cards_done()

func _sorted_me() -> Array:
	var l := _cons()
	l.sort()
	return l

func _dominated(y: String) -> void:
	await _hero_on(y, ["w1", "Vex", "mage"])
	await _cast_on("Dominate Person", y, {"adv": "You're fighting its caster"})
	ok(y + ": Dominate Person failed: Charmed, saved against when hurt and not as turns end", _cons() == ["Charmed"] and me.state.turnSaves[0].turns == false and me.state.turnSaves[0].hurt == ("ours" if y == "2024" else "plain"), me.state)
	_bite("d1")
	ok(y + ": …hurt by the mage's side: %s" % ("with advantage" if y == "2024" else "plainly"), _saves().size() == 1 and _saves()[0].adv == ("Its side hit you" if y == "2024" else ""), _saves())
	_bite("d2", 4, {"from": "Holt", "from_id": "zz"})
	ok(y + ": …hurt by a friend: plainly", _saves().size() == 2 and _saves()[1].adv == "", _saves())
	TurnDueUi.ask_save(ui, _saves()[0])
	await _answer(true)
	ok(y + ": …made: free, and the other hit's line goes", _cons().is_empty() and _saves().size() == 1 and _saves()[0].has("did"), [_cons(), _saves().map(_said)])
	net._fix(str(U.ag(_saves()[0].did, "hits")[0]), -1, "Undo")
	_seen()
	ok(y + ": …that save undone in the History: Charmed, and both to ask again", _cons() == ["Charmed"] and _saves().size() == 2 and not _saves().any(func(r): return r.has("did")), [_cons(), _saves().map(_said)])
	TurnDueUi.ask_save(ui, _saves()[0])
	await _answer(true)
	net._fix("d1", -1, "A miss")
	_seen()
	ok(y + ": …made, and the hit a miss after all: Charmed, the save went with it", _cons() == ["Charmed"] and _saves().size() == 1 and _saves()[0]["for"] == "d2", [_cons(), _saves().map(_said)])
	await _cards_done()

func _turned(y: String) -> void:
	await _hero_on(y, ["w1", "Vex", "mage"])
	await _cast_on("Flesh to Stone", y)
	ok(y + ": Flesh to Stone failed: Restrained, nothing counted yet", _cons() == ["Restrained"] and me.state.turnSaves[0].three == {"then": ["Petrified"]} and not me.state.turnSaves[0].has("count"), me.state)
	var ask := func(n: String, made: bool) -> Array:
		net._hit_in({"id": n, "for": n, "to_dev": net.my_id(), "to": "Eri", "from": "Vex", "from_id": "w1", "attack": "Flesh to Stone", "dmg": 0, "type": "", "half": false, "save_only": true, "save_ab": "con", "dc": 15, "ask": true, "again_of": str(me.state.turnSaves[0].uid)})
		return await _answer(made)
	await ask.call("s1", true)
	await ask.call("s2", false)
	ok(y + ": …her result: so far, and when next", _texts(root.get_node("HitCards/Box")).any(func(s): return s == "1 made, 1 failed. You save again as your next turn ends."), _texts(root.get_node("HitCards/Box")))
	ok(y + ": …one made, one failed: still Restrained, counted", _cons() == ["Restrained"] and me.state.turnSaves[0].count.values() == [true, false], me.state)
	var said: Array = await ask.call("s3", false)
	ok(y + ": …her card says how it stands", said.any(func(s): return s.begins_with("1 made, 1 failed so far: three made and it's over, three failed and you're petrified.")), said)
	net._fix("s2", -1, "Undo")
	ok(y + ": …one undone: off the count", me.state.turnSaves[0].count.values() == [true, false] and me.state.turnSaves[0].count.keys() == ["s1", "s3"], me.state)
	await ask.call("s4", false)
	said = await ask.call("s5", false)
	ok(y + ": …the third failed: Petrified, not Restrained, held by the mage", _cons() == ["Petrified"] and said.any(func(s): return s.contains("On a fail: petrified.")) and str(U.dg(Fight.hold(net.my_entry(), "Petrified"), "by").get("dev", "")) == "m:w1", [said, net.my_entry()])
	net._fix("s5", -1, "Undo")
	_seen()
	ok(y + ": …undone: Restrained, two failed", _cons() == ["Restrained"] and me.state.turnSaves[0].count.values().count(false) == 2, [_cons(), me.state])
	await ask.call("s6", true)
	await ask.call("s7", true)
	ok(y + ": …three made: free", _cons().is_empty() and not me.state.has("turnSaves"), [_cons(), me.state])
	if y == "2024":
		_cards_gone()
		await _cast_on("Contagion", y)
		ok(y + ": Contagion failed: Poisoned, 11d8 aside, till it's ended", _cons() == ["Poisoned"] and int(net.my_entry().conds[0].get("left", -1)) == -1, net.my_entry())
		for n in ["c1", "c2"]:
			await ask.call(n, false)
		_cards_gone()
		await ask.call("c3", false)
		ok(y + ": …three failed: Poisoned for good, no more saves asked", _cons() == ["Poisoned"] and not me.state.has("turnSaves") and str(Fight.hold(net.my_entry(), "Poisoned").get("again", "")) == "", [me.state, net.my_entry()])
		var card := _texts(root.get_node("HitCards/Box"))
		ok(y + ": …her card: how many, and no \"you save again\"", card.has("0 made, 3 failed.") and not card.any(func(s): return s.contains("You save again")), card)
		net._fix("c3", -1, "Undo")
		ok(y + ": …undone: two failed, and to save again", me.state.get("turnSaves", []).size() == 1 and me.state.turnSaves[0].count.size() == 2, me.state)
	await _cards_done()

# Fear: never asked by itself unless the map says she's out of its sight.
func _afraid(y: String) -> void:
	await _hero_on(y, ["w1", "Vex", "mage"])
	await _cast_on("Fear", y)
	ok(y + ": Fear failed: Frightened, saved against only out of its sight", _cons() == ["Frightened"] and me.state.turnSaves[0].unseen == true, me.state)
	_turn_over()
	ok(y + ": …her turn over in its sight: not asked", _asked_now() == 0)
	await _late()
	ok(y + ": …nor does the DM's screen say it's missed", _saves().is_empty(), _saves())
	var all: Array = net.host_rec().tokens
	net.host_rec()["tokens"] = all.filter(func(tk): return str(tk.id) != "w1")
	ok(y + ": …its caster not on the map: the DM says whether she could see it", _saves().map(_said) == ["Eri's turn is over. Fear: a WIS save, DC 15, if they ended it out of its sight, not rolled yet. / Ask Eri to save / Not this time"], _saves().map(_said))
	net.host_rec()["tokens"] = all
	net.host_rec()["walls"] = [load("res://core/walls.gd").make(Vector2(6, 0), Vector2(6, 20))]
	_asleep_turn()
	ok(y + ": …a wall between, her phone away the whole turn: the DM's line", _saves().map(_said) == ["Eri's turn is over. Fear: a WIS save, DC 15, not rolled yet. / Ask Eri to save / Not this time"], _saves().map(_said))
	net.host_rec().erase("walls")
	ok(y + ": …the wall gone since: she was out of its sight as the turn ended", _saves().size() == 1, _saves().map(_said))
	net.host_rec()["walls"] = [load("res://core/walls.gd").make(Vector2(6, 0), Vector2(6, 20))]
	_turn_over()
	ok(y + ": …a wall between as a turn ends: asked", _asked_now() == 1, _asked_now())
	await _answer(true)
	ok(y + ": …made: free", _cons().is_empty(), _cons())
	await _cards_done()

# Her turn starts and ends, on this device as her phone.
func _turn_over() -> void:
	for who in ["eri", "w1"]:
		_to(who)
		_dm_side(false)
		net._again_turns()
		_dm_side()

# Her turn, with her phone asleep: its key.
func _asleep_turn() -> String:
	_to("eri")
	var k: String = net._turn_key()
	net._again_key = ""
	_to("w1")
	return k

func _late() -> void:
	_saves()
	TurnDue.late_ms = 0
	await _frames(2)

func _missed(y: String) -> void:
	await _hero_on(y, ["w1", "Vex", "mage"])
	await _cast_on("Hold Person", y)
	TurnDue.late_ms = 60000
	var hers := _asleep_turn()
	ok(y + ": her turn over, her phone asleep: not at once", _saves().is_empty(), _saves())
	await _late()
	ok(y + ": …then the DM's line", _saves().size() == 1 and _said(_saves()[0]) == "Eri's turn is over. Hold Person: a WIS save, DC 15, not rolled yet. / Ask Eri to save / Not this time", _saves().map(_said))
	TurnDueUi.ask_save(ui, _saves()[0])
	net._again_turns()
	var n := _asked_now()
	net._again_key = hers
	_dm_side(false)
	net._again_turns()
	_dm_side()
	ok(y + ": …asked: her phone, awake again, doesn't ask a second time", n > 0 and _asked_now() == n, _asked_now())
	await _answer(true)
	ok(y + ": …made: free", _cons().is_empty(), _cons())
	# Cast again on a later turn: the last one it held is free. With the DC the DM keeps.
	await _cast_on("Hold Person", y)
	net.fight.round = int(net.fight.round) + 1
	net.conc_cast("w1", "Hold Person")
	_seen()
	ok(y + ": Hold Person cast again on a later turn: she's free of the first", _cons().is_empty() and net.conc_of("w1") == "Hold Person", _cons())
	await _cast_on("Hideous Laughter", y, {"hide_dc": true})
	_bite("h1")
	TurnDueUi.ask_save(ui, _saves()[-1])
	var said := await _answer(false)
	ok(y + ": a DC the DM keeps: not on her card when they ask again", "Save again: incapacitated" in said and not said.any(func(s): return s.contains("DC")), said)
	# On time: no line.
	await _cards_done()
	await _hero_on(y, ["w1", "Vex", "mage"])
	await _cast_on("Hold Person", y)
	_turn_over()
	await _late()
	ok(y + ": her phone asked on time: no line for the DM", _saves().is_empty(), _saves().map(_said))
	var e: Dictionary = net.combat_log.filter(func(x): return x.has("again_of"))[-1]
	await _frames(12)
	net._hit_in(e.merged({"id": "twin", "note": ""}, true))
	await _frames(12)
	ok(y + ": …the DM's own ask crossing it: one card, not two", str(e["for"]) != "" and net._save_pads.values().filter(func(p): return p != null and is_instance_valid(p)).size() == 1, net._save_pads)
	await _answer(false)
	ok(y + ": …rolled, and failed: none either", _saves().is_empty() and _cons() == ["Paralyzed"], _saves().map(_said))
	TurnDue.late_ms = 4000
	await _cards_done()

# ---------- what a review found (2026-12-26) ----------

# Her phone asleep, still connected: the DM's ask waits for it, and it wakes.
func _asleep(y: String) -> void:
	await _hero_on(y, ["w1", "Vex", "mage"])
	await _cast_on("Hold Person", y)
	var hers := _asleep_turn()
	await _late()
	# The DM's Ask, as the DM's screen has it before the phone hears of it.
	var uid := str(me.state.turnSaves[0].uid)
	var s := {"id": "S", "k": "hit", "to": "Eri", "to_dev": net.my_id(), "from": "Vex", "from_id": "w1", "attack": "Hold Person", "dmg": 0, "type": "", "half": false, "save_only": true, "save_ab": "wis", "dc": 15, "ask": true, "again_of": uid, "for": hers}
	net.log_put(s.duplicate())
	# The phone reads the turn's end first, and asks its own; then the DM's ask comes.
	var log_: Array = net.combat_log
	net.combat_log = log_.filter(func(e): return str(e.id) != "S")
	net._again_key = hers
	net._again_turns()
	var own: Array = net.combat_log.filter(func(e): return str(e.get("again_of", "")) == uid)
	net.combat_log.insert(net.combat_log.find(own[0]), s.duplicate())
	net.due_did("%s|save|eri|%s" % [hers, uid], {"t": "Eri is asked for a WIS save", "hits": ["S"]})
	net._hit_in(s.duplicate())
	ok(y + ": the phone asked first, and the DM's ask came after: one card, \"Asked already\"", own.size() == 1 and net.log_entry("S").get("undone", false) == true and _cards_open() == 1, [own.size(), net.log_entry("S")])
	ok(y + ": …the DM isn't told it's not rolled yet", _saves().is_empty(), _saves().map(_said))
	net.combat_log.append(net.combat_log.pop_at(net.combat_log.find(net.log_entry("S"))))
	ok(y + ": …nor where the two lines came the other way round", _saves().is_empty(), _saves().map(_said))
	await _answer(false)
	ok(y + ": …nor once it's rolled, and failed", _saves().is_empty() and _cons() == ["Paralyzed"], _saves().map(_said))
	net.combat_log = []
	ok(y + ": …nor with the History cleared", _saves().is_empty(), _saves().map(_said))
	# "Not this time", then the phone wakes.
	hers = _asleep_turn()
	await _tap(_saves()[0], "DueSkip")
	net._again_key = hers
	net._again_turns()
	await _frames(12)
	ok(y + ": \"Not this time\": the phone that wakes doesn't ask for it", _asked_now() == 0 and _cards_open() == 0, [_asked_now(), _saves().map(_said)])
	# What always goes with that save, whoever asks (2024's Heightened Spell).
	me.state.turnSaves[0]["heavy"] = true
	_asleep_turn()
	TurnDueUi.ask_save(ui, _saves()[0])
	var said := await _answer(false)
	ok(y + ": the DM's ask of a Heightened one: with disadvantage, as her own phone's", "Heightened Spell: disadvantage" in said, said)
	# Dead under Hideous Laughter: nothing to save. At 0 and not dead: still.
	await _cast_on("Hideous Laughter", y)
	_bite("k1")
	me.state["damage"] = 999
	ok(y + ": down to 0: the line stays", _saves().filter(func(r): return r["for"] == "k1").size() == 1, _saves().map(_said))
	me.state["deathSaves"] = {"success": 0, "fail": 3}
	ok(y + ": …dead: gone", _saves().filter(func(r): return r["for"] == "k1").is_empty(), _saves().map(_said))
	await _cards_done()

func _cards_open() -> int:
	return net._save_pads.values().filter(func(p): return p != null and is_instance_valid(p)).size()

# Held by two at once.
func _two(y: String) -> void:
	await _hero_on(y, ["w1", "Vex", "mage"])
	net.fight.list.append({"id": "w2", "name": "Mora", "dev": "", "art": "mage", "init": 4, "d": 5, "tie": 9, "conds": []})
	net.host_rec().tokens.append({"id": "w2", "name": "Mora", "art": "mage", "c": 8, "r": 8, "hp": 40, "ed": y})
	await _cast_on("Hold Person", y)
	await _cast_on("Hold Person", y, {}, "w2")
	var by: Array = Fight.holds_of(net.my_entry(), "Paralyzed").map(func(h): return str(U.dg(h, "by").get("dev", "")))
	ok(y + ": two mages' Hold Person: each its own, held by its own caster", by.size() == 2 and "m:w1" in by and "m:w2" in by and me.state.turnSaves.size() == 2, [by, me.state])
	TurnDue.late_ms = 0
	_to("eri")
	_dm_side(false)
	net._again_turns()
	_dm_side()
	_to("w1")
	_dm_side(false)
	net._again_turns()
	_dm_side()
	await _frames(12)
	ok(y + ": …her turn over: one card, and neither is said to be missed", _asked_now() == 2 and _cards_open() == 1 and _saves().is_empty(), [_asked_now(), _cards_open(), _saves().map(_said)])
	ok(y + ": …and History has no \"Roll my save\" for the one to come", net._save_pads.size() == 2, net._save_pads)
	await _answer(false)
	await _answer(false)
	ok(y + ": …the second card after the first", _asked_now() == 2 and net.combat_log.filter(func(e): return e.has("again_of") and e.has("taken")).size() == 2, _asked_now())
	_to("eri")
	_dm_side(false)
	net._again_turns()
	_dm_side()
	_to("w1")
	_dm_side(false)
	net._again_turns()
	_dm_side()
	await _frames(12)
	var last: Dictionary = net.combat_log.filter(func(e): return e.has("again_of"))[-1]
	net.conc_put("w1" if str(me.state.turnSaves[1].from_id) == "w1" else "w2", "")
	ok(y + ": …one stops concentrating: still Paralyzed", _cons() == ["Paralyzed"], _cons())
	for p in net._save_pads.values().filter(func(p): return p != null and is_instance_valid(p)):
		p._finish({"n": 1})
	await _frames(8)
	ok(y + ": …with the first card open: the other one never comes", _cards_open() == 0 and net.log_entry(str(last.id)).get("why", "") == net.AGAIN_OVER, [_cards_open(), net.log_entry(str(last.id))])
	for w in ["w1", "w2"]:
		net.conc_put(w, "")
	_seen()
	ok(y + ": …both: free", _cons().is_empty(), net.my_entry())
	TurnDue.late_ms = 4000
	await _cards_done()

# Saves undone, in an order nobody would pick.
func _undone(y: String) -> void:
	await _hero_on(y, ["w1", "Vex", "mage"])
	var ask := func(n: String, made: bool, ab: String) -> void:
		net._hit_in({"id": n, "for": n, "to_dev": net.my_id(), "to": "Eri", "from": "Vex", "from_id": "w1", "attack": "x", "dmg": 0, "type": "", "half": false, "save_only": true, "save_ab": ab, "dc": 15, "ask": true, "again_of": str(me.state.turnSaves[0].uid)})
		await _answer(made)
	var first := await _cast_on("Hold Person", y)
	await ask.call("u1", true, "wis")
	net._fix(first, -1, "Undo")
	net._fix("u1", -1, "Undo")
	_seen()
	ok(y + ": Hold Person's first save undone, then the one that freed her: free all the same", _cons().is_empty() and not me.state.has("turnSaves"), [_cons(), me.state])
	for kind in [false, true]:
		await _cast_on("Flesh to Stone", y)
		var n := "t" + str(kind)
		await ask.call(n + "0", not kind, "con")
		for i in 3:
			await ask.call(n + str(i + 1), kind, "con")
		var want: Array = [] if kind else ["Petrified"]
		ok("%s: Flesh to Stone, three %s, one not" % [y, "made" if kind else "failed"], _cons() == want, _cons())
		net._fix(n + "0", -1, "Undo")
		_seen()
		ok(y + ": …the other one undone: there are three still", _cons() == want and not me.state.has("turnSaves"), [_cons(), me.state])
		net._fix(n + "3", -1, "Undo")
		_seen()
		ok(y + ": …the last undone too: Restrained, two on the count", _cons() == ["Restrained"] and me.state.turnSaves[0].count.values() == [kind, kind], [_cons(), me.state])
		net.conc_put("w1", "")
		_seen()
		me.state.erase("turnSaves")
		net.fight.round = int(net.fight.round) + 1
	await _cards_done()

# The DM on a guest's device: a dragon's Fear again on a later turn, while Holt is still Frightened by the first.
func _guest_fear(y: String) -> void:
	await _foes([["g", "Dragon", "adult-white-dragon", {"ed": y}], ["holt", "Holt", "", {"dev": "dev2", "owner": "dev2", "c": 11, "r": 11}]])
	net.peers = {1: {"tcp": null, "out": [], "device": "dev2", "name": "b", "char": "Holt", "state": "in"}}
	net.sheets = {"dev2": hero("Wizard", 5, [], y)}
	var mine: String = net.my_id()
	var says := func(ops: Array):  # the host takes them
		net.role = "host"
		for op in _ops_of(ops):
			if op.op == "conc" and op.spell == "":
				Fight.entry(net.fight, "g")["mconc"] = "Fear"  # (the host's own copy has it still)
			net._fight_apply(mine, op)
		net._out.clear()
		net.role = "guest"
	var failed_ := func(id: String):  # Holt's phone: its save failed, and what that puts on
		net.role = "host"
		net._fight_apply("dev2", {"op": "cond", "id": "holt", "n": "Frightened", "on": true, "left": 10, "uid": id, "who": "g"})
		net.role = "guest"
		net.log_put({"id": id, "k": "hit", "saved": false})
	var tick := func():
		net._mconc_at = -5000
		net._mconc_tick(Time.get_ticks_msec())
	net.role = "guest"
	net._dm = mine
	net._out.clear()
	var r := MonSaves.spell("Fear", y)
	var cast := func() -> String:
		net.conc_cast("g", "Fear")
		var ids: Array = net.call_save(["dev2"], {"from": "Dragon", "from_id": "g", "what": "Fear", "ab": r.ab, "dc": 60}.merged(MonSaves.wire(r)))
		net.conc_asked(ids, "g", r.conds)
		return str(ids[0])
	var one: String = cast.call()
	says.call(net._out.duplicate())
	failed_.call(one)
	tick.call()
	says.call(net._out.duplicate())
	var of := func() -> Array: return Fight.holds_of(Fight.entry(net.fight, "holt"), "Frightened").map(func(h): return [str(h.get("uid", "")), str(U.dg(h, "by").get("dev", ""))])
	ok(y + ": the DM on a guest's device: Holt is held by the dragon's Fear", of.call() == [[one, "m:g"]], of.call())
	net.fight.round = int(net.fight.round) + 1
	var two: String = cast.call()  # the copy here still has the first one
	var sent: Array = net._out.duplicate()
	net._out.clear()
	net.log_put({"id": two, "k": "hit", "saved": false})  # (his save's line can come before what it puts on)
	tick.call()
	ok(y + ": …cast again: nothing said of the old one meanwhile", of.call() == [[one, "m:g"]] and _ops_of(net._out).filter(func(op): return op.op == "cond").is_empty(), _ops_of(net._out))
	says.call(sent)
	failed_.call(two)
	tick.call()
	says.call(net._out.duplicate())
	ok(y + ": …the second one holds him", of.call() == [[two, "m:g"]], of.call())
	net.conc_put("g", "")
	says.call(net._out.duplicate())
	ok(y + ": …and lets go as the dragon drops", of.call().is_empty(), of.call())
	net.role = "host"
	net._dm = ""
	net._mconc_ask = {}
	net.peers = {}
	net.sheets = {}
	await _dm_done()

# What a guest's device sent the host about the fight.
func _ops_of(out_: Array) -> Array:
	return out_.map(func(b): return JSON.parse_string((b as PackedByteArray).get_string_from_utf8())).filter(func(m): return m is Dictionary and str(m.get("t", "")) == "fight_op").map(func(m): return m.op)

func _typing(y: String) -> void:
	var w := await _table_with(y)
	await _on(w, "Ab_CON")
	w._dc = 13
	w._dmg.text = "3d6 poison"
	await _on(w, "Cond_Poisoned")
	w._secs = 60
	await _on(w, "Again")
	var as_set := func() -> Array: return [w._ab, w._dc, w._dmg.text, w._half, w._conds, w._secs, w._more, w._spell.size()]
	var was: Array = as_set.call().duplicate(true)
	for s in (["Sleep", "Sleeping gas"] if y == "2024" else []) + ["Slow", "Slow poison", "Fear", "Fearsome gas"]:
		w._what.text = s
		w._named(s)
		if s.contains(" "):
			ok("%s: \"%s\" typed through a spell's name: what the DM set is still there" % [y, s], as_set.call() == was, as_set.call())
	w._what.text = ""
	await _on(w, "Spell_Hold Person_f")
	ok(y + ": a spell picked over \"again as each turn ends\" and Poisoned: its own only", w._conds == ["Paralyzed"] and w._more == {"again": true}, [w._conds, w._more])
	await _on(w, "Spell_Hold Person_f")
	w._named("Dominate Person")
	ok(y + ": …Dominate Person: no save as each turn ends", not w._rec().has("again") and w._rec().has("hurt"), w._rec())
	w._named("")
	w._what.text = ""
	await _on(w, "Spell_Hold Person_f")
	await _on(w, "Kind_Check")
	w._what.text = "Climb the wall"
	w._named(w._what.text)
	await _on(w, "Kind_Save")
	ok(y + ": Hold Person, then a check to climb the wall, then a save: not Hold Person", w._spell.is_empty() and w._conds == ["Poisoned"] and not w._casts(), [w._spell, w._conds])
	w.set_anchors_preset(Control.PRESET_TOP_LEFT)
	w.size = Vector2(360, 480)
	await _frames()
	w._dmg.text = "lots"
	w._who = {"dev1": true}
	w._scroll.scroll_vertical = 0
	await _frames()
	w._send()
	await _frames()
	ok(y + ": damage that can't be read: said where it's seen", w._err.visible and w._scroll.get_global_rect().intersects(w._err.get_global_rect()) and w._scroll.scroll_vertical > 0, [w._scroll.get_global_rect(), w._err.get_global_rect()])
	await _shut(w)

# 2024's Sleep, a friend's, her phone asleep as her turn ends: the DM's ask knows it's the friend's.
func _friend_sleep() -> void:
	await _hero_on("2024", ["w1", "Vex", "mage"])
	_spell_on("sl", "Sleep", "Incapacitated", "dev2", {"cond_wake": true, "ed": "2024"})
	_seen()
	_dm_side()
	_asleep_turn()
	await _late()
	TurnDueUi.ask_save(ui, _saves()[0])
	await _answer(false)
	ok("a friend's Sleep, the second save asked by the DM and failed: Unconscious, held by the friend", "Unconscious" in _cons() and U.dg(U.dg(me.state, "heldConds"), "Unconscious").get("from") == "dev2", [_cons(), me.state])
	TurnDue.late_ms = 4000
	await _cards_done()

# A caster the DM hid, in a player's saved night.
func _hidden_night() -> void:
	await _hero_on("2024", ["w1", "Vex", "mage"])
	var ph = load("res://core/play_history.gd").new()
	net.add_child(ph)
	ph.process_mode = Node.PROCESS_MODE_DISABLED
	ph._full = false
	_tok("w1")["hide"] = true
	ph._show_named({"id": "h", "from": "Hold Person", "from_id": "w1", "to": "Eri"})
	ok("a player's saved night: a caster the DM hid isn't in it", not ph._toks.has("w1"), ph._toks)
	_tok("w1").erase("hide")
	ph._show_named({"id": "h", "from": "Vex", "from_id": "w1", "to": "Eri"})
	ok("…one in sight is", ph._toks.has("w1"), ph._toks)
	ph.queue_free()
	await _cards_done()

# The turn list, made again for a player's save and not for any other line of History.
func _still_list() -> void:
	await _hero_on("2024", ["w1", "Vex", "mage"])
	await _cast_on("Hideous Laughter", "2024")
	ui.net = null  # (it finds the table by itself, and listens)
	await create_timer(1.0).timeout
	var at := func() -> int: return ui.get_child(0).get_instance_id() if ui.get_child_count() else 0
	var was: int = at.call()
	net.log_put({"k": "say", "said": "hello"})
	net.combat_changed.emit()
	await _frames(6)
	ok("a line of History that's no save: the turn list stays as it is", was != 0 and at.call() == was, [was, at.call()])
	net.log_put({"id": "z1", "k": "hit", "to_dev": net.my_id(), "taken": 4, "hurts": [str(me.state.turnSaves[0].uid)]})
	net.combat_changed.emit()
	await _frames(6)
	ok("…a hit she must save for: made again", at.call() != was and _saves().size() == 1, [was, at.call(), _saves()])
	await _cards_done()

# A phone with an older app: no "since", no "hurts". And the fight's keeping of what was asked for a hit.
func _older() -> void:
	await _hero_on("2024", ["w1", "Vex", "mage"])
	await _cast_on("Hold Person", "2024")
	me.state.turnSaves[0].erase("since")
	_asleep_turn()
	await _late()
	ok("an older phone's save: the DM isn't told it was missed", _saves().is_empty(), _saves())
	net.due_did("hurt|eri|b1|x", {"t": "not this time"})
	for i in 60:
		net.due_did("harm|%d" % i, {"t": "x"})
	ok("sixty lines later: that hit isn't asked for again", net.fight.did.has("hurt|eri|b1|x") and net.fight.did.size() < 40, net.fight.did.size())
	# Her app: the hit's line says what she was under, for this DM's or an older one's.
	await _cast_on("Hideous Laughter", "2024")
	_bite("o1")
	ok("her line says what the hit hurt her under", net.log_entry("o1").get("hurts") == [str(me.state.turnSaves[-1].uid)], net.log_entry("o1"))
	net.log_entry("o1").erase("hurts")
	ok("…an older phone's doesn't: no line for the DM", _saves().is_empty(), _saves())
	# Hit points lost outside a hit (a fall, typed on her sheet).
	net.hurt_said({"taken": 6, "dmg": 6, "hp_lost": 6, "hp": 20, "hp_max": 40})
	ok("six typed on her own sheet: the same line, plainly said", _saves().size() == 1 and str(_saves()[0].text).begins_with("6 damage taken. A WIS save, DC 15"), _saves())
	TurnDue.late_ms = 4000
	await _cards_done()
