# Creature saves made again, both years, kept apart: Confusion (a d10 as each turn starts, its save as it ends), three made
# or three failed (Flesh to Stone, Contagion), and a save each time it takes damage (Hideous Laughter, the Dominate
# spells). core/turn_due.gd _wild, _again, _hurts; ui/turn_due.gd wild, _nap_end, _nap_back; core/table_net.gd wake.
# With tests/resave_check.gd's table and helpers. Through tests/all.sh (resave_three): its own settings. -- OUT_DIR
extends "res://tests/resave_check.gd"

const Edition := preload("res://core/edition.gd")
const RollPad := preload("res://ui/roll_pad.gd")
const THREES := 236

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	out = args[0] if args.size() else "/tmp"
	net = Net.get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.save_cb = func(): pass
	for y in ["2014", "2024"]:
		await _sent(y)
		await _confused(y)
		await _confused_eri(y)
		await _stone_three(y)
		await _contagion(y)
		await _hurt_laugh(y)
		await _dominated(y)
		await _ours(y)
		await _hit_changed(y)
		await _no_card(y)
		await _by_hand(y)
		await _no_history(y)
		await _twice_ill(y)
		await _back_over(y)
	await _guest_dm()
	_words_d10()
	await _ill()
	await _stone_legend()
	if ran != THREES:
		print("FAIL %d checks ran, not %d: one crashed on the way (or THREES is old)" % [ran, THREES])
		failed += 1
	print("resave_three: %d failed" % failed)
	quit(1 if failed else 0)

# What the caster's phone sends: the save's words, and none an older DM's app would end at the first one made.
func _sent(y: String) -> void:
	await _hero_on(y)
	for n in ["Confusion", "Flesh to Stone", "Contagion", "Hideous Laughter", "Dominate Person", "Dominate Beast", "Dominate Monster"]:
		var sp: Dictionary = load("res://core/srd_spells.gd").find(n, y).merged({"computed": {"dc": 15, "damage": null}}, true)
		var sc := InApp.save_cond_of(n, y)
		var its: Dictionary = sc.choose["Filth Fever"].merged({"three": sc.three}) if sc.has("choose") else sc
		how["%s %s" % [n, y]] = mv._sc_how(sp.merged({"save": null}, true) if sc.has("choose") else sp, its, its.cond)
	var h: Dictionary = how["Confusion " + y]
	ok(y + ": Confusion: its word, its save again, and the words an older DM's app shows", h.cond == ["Confused"] and h.cond_again == "WIS save, DC 15" and h.fail == "confused: roll a d10 on its turns", h)
	for n in ["Flesh to Stone", "Contagion"]:
		h = how["%s %s" % [n, y]]
		ok("%s: %s: three of a kind, under a name an older DM's app leaves alone" % [y, n], h.get("cond_three") == {"again": "CON save, DC 15", "then": ["Petrified"] if n != "Contagion" else []} and not h.has("cond_again"), h)
	ok(y + ": Hideous Laughter: hurt, it saves with advantage; the Dominate spells %s" % ("when the party hit it" if y == "2024" else "plainly"), how["Hideous Laughter " + y].cond_hurt == "WIS save, DC 15, with advantage" and ["Person", "Beast", "Monster"].all(func(w): return how["Dominate %s %s" % [w, y]].cond_hurt == "WIS save, DC 15" + (", advantage if the party hit it" if y == "2024" else "")))
	mv._heavy = "o"
	var a := {"save_ab": "con", "cond_three": {"again": "CON save, DC 15", "then": []}, "cond_hurt": "WIS save, DC 15"}
	mv._heavy_put(a, "o")
	ok(y + ": Heightened: %s" % ("those saves too" if y == "2024" else "the first save only"), a.cond_three.again == "CON save, DC 15" + (", disadvantage" if y == "2024" else "") and a.cond_hurt == "WIS save, DC 15" + (", disadvantage" if y == "2024" else ""), a)
	mv._heavy = ""
	await _player_done()

func _cast(spell: String, y: String, to: String, more := {}) -> Dictionary:
	var h: Dictionary = how["%s %s" % [spell, y]].duplicate(true)
	if h.get("conc", false) == true:
		net.sheets["dev1"] = hero("Wizard", 5, [], y, {"state": {"concentration": spell}})
		net.peers = {1: {"tcp": null, "out": [], "device": "dev1", "name": "Eri", "char": "Eri", "state": "in"}}
		net.fight.list[0].dev = "dev1"
	return _hit(net, {"dev": "dev1", "to_id": to, "attack": spell, "dmg": 0, "type": "", "save": h.has("save_ab"), "spell": true, "ed": y}.merged(h, true).merged({"dc": 60} if h.has("save_ab") else {"roll": 30}, true).merged(more, true))

func _wilds() -> Array:
	return _rows("wild")

func _again_of(id: String, n: String) -> String:
	return str(Fight.hold(Fight.entry(net.fight, id), n).get("again", ""))

# ---------- Confusion ----------

func _confused(y: String) -> void:
	await _foes([["o", "Guard", "guard", {"ed": y, "c": 11, "r": 10}], ["g1", "Bandit", "bandit", {"ed": y}]])
	_to("o")
	_cast("Confusion", y, "o")
	ok(y + ": Confusion, failed on its own turn: Confused, no d10 yet, a save as this turn ends", _conds(net, "o") == ["Confused"] and _wilds().is_empty() and _naps().size() == 1 and _said(_naps()[0]) == "Confusion: a WIS save, DC 15, as its turn ends, or it stays Confused. / Roll its WIS save", [_conds(net, "o"), _rows()])
	ok(y + ": …no opportunity attack", Fight.no_opp(Fight.entry(net.fight, "o")))
	_tok("o").merge({"art": "bandit-captain"}, true)
	var par := func() -> bool: return not HitBack.offer(net, _hit(net, {"attack": "Longsword", "dmg": 0, "type": "slashing", "to_id": "o", "roll": 16, "melee": true})).is_empty()
	var no: bool = par.call()
	_put("o", "Confused", false)
	ok(y + ": …nor a bandit captain's Parry, which it has without it", not no and par.call())
	_cast("Confusion", y, "o")
	_tok("o").merge({"art": "guard"}, true)
	_to("o")
	ok(y + ": …its next turn: one line, one button", _wilds().size() == 1 and _said(_wilds()[0]) == "Guard is confused: a d10 says what it does this turn. / Roll a d10", _wilds().map(_said))
	var said: Array = Reminders.of(net, Fight.entry(net.fight, "o"))
	ok(y + ": …the reminder: %s, and its save" % ("no reactions or bonus actions" if y == "2024" else "no reactions"), said.size() == 1 and str(said[0].long).begins_with("Confused: No reactions" + (" or bonus actions." if y == "2024" else ".")) and str(said[0].long).ends_with("A WIS save, DC 15, as the turn ends, ends it."), said)
	await _tap(_wilds()[0], "DueRoll")
	ok(y + ": …rolled: what it means, and an Undo", _wilds()[0].has("did") and _said(_wilds()[0]).begins_with("Guard is confused: a") and _said(_wilds()[0]).ends_with(" / Undo") and not _said(_wilds()[0]).contains(".."), _wilds().map(_said))
	await _tap(_wilds()[0], "DueUndo")
	ok(y + ": …undone: to roll again", _wilds().size() == 1 and not _wilds()[0].has("did"), _wilds())
	_put("o", "Stunned", true)
	ok(y + ": …Stunned too: nothing to roll, it can't act", _wilds().is_empty(), _wilds())
	_put("o", "Stunned", false)
	_tok("o")["hp"] = 0
	ok(y + ": …down: nothing", _wilds().is_empty())
	_tok("o")["hp"] = 60
	_rolled(true)
	ok(y + ": …its save made: free, its reaction too", _conds(net, "o").is_empty() and _wilds().is_empty() and not Fight.no_opp(Fight.entry(net.fight, "o")), _conds(net, "o"))
	await _tap(_naps()[0], "DueUndo")
	ok(y + ": …undone: Confused, of that year still", _conds(net, "o") == ["Confused"] and TurnDue.wild_24(net, Fight.entry(net.fight, "o")) == (y == "2024"))
	net._fight_apply("dev1", {"op": "spell_end", "spell": "Confusion"})
	ok(y + ": the caster's concentration ends: free", _conds(net, "o").is_empty())
	await _dm_done()

# On Eri's own phone. The spell is the other year's than her sheet.
func _confused_eri(y: String) -> void:
	await _hero_on("2014" if y == "2024" else "2024")
	me.items = [weapon("Longsword", "1d8", "Slashing")]
	me.features.append({"name": "Uncanny Dodge"})
	mv.setup(me)
	var opp = load("res://ui/opp_card.gd").new()
	opp.net = net
	opp.q = {"foe_id": "eri", "mover_id": "w1"}
	opp.t = mv.t
	# Her reactions, by each place that offers one: Uncanny Dodge, an opportunity attack.
	var can := func() -> Array:
		net.role = "guest"
		var n := [Reactions.for_hit(me, "Slashing", {"roll": 15, "ac": 14, "attack": "Bite"}).size(), mini(1, opp._rows(self).size())]
		net.role = "host"
		return n
	var before: Array = can.call()
	_spell_on("c1", "Confusion", "Confused", "dev2", {"ed": y})
	_seen()
	ok(y + ": Confusion on Eri: Confused, no reactions, saved again as her turns end", Play.has_condition(me, "Confused") and net.act_block("reaction") == "Confused: no reactions." and me.state.get("turnSaves", []).size() == 1, me.state)
	ok(y + ": …nothing offers her one", before == [1, 1] and can.call() == [0, 0], [before, can.call()])
	opp.free()
	net.role = "guest"
	_my_turn()
	ok(y + ": …her turn: a line of her own, Roll and I rolled", _wilds().size() == 1 and _said(_wilds()[0]) == "You're confused: a d10 says what you do this turn. / Roll a d10 / I rolled", _wilds().map(_said))
	ok(y + ": …%s, by the spell's year, not her sheet's" % ("no bonus action" if y == "2024" else "her bonus action is hers"), net.act_block("bonus") == ("Confused: no bonus actions." if y == "2024" else ""), net.act_block("bonus"))
	var tip := "Confused: No reactions" + (" or bonus actions." if y == "2024" else ".")
	ok(y + ": …the reminder and the chip as well", str(Reminders.of(net, net.my_entry(), true)[0].long).begins_with(tip) and ui._marks(net.my_entry()).any(func(m): return str(m.get("more", "")).begins_with(tip)), Reminders.of(net, net.my_entry(), true))
	var strip: Control = ui._turn_strip(true)
	root.add_child(strip)
	var words := strip.find_children("*", "Label", true, false).map(func(l): return l.text)
	ok(y + ": …her turn bar shows it on the tiles", words.count("Confused") == (2 if y == "2024" else 1), words)
	strip.queue_free()
	net.role = "host"
	await _tap(_wilds()[0], "DueRoll")
	ok(y + ": …rolled: what it means, no Undo of her own", _wilds()[0].has("did") and _said(_wilds()[0]).begins_with("You're confused: a") and not _said(_wilds()[0]).contains("Undo"), _wilds().map(_said))
	# Typed from her own dice: a 1, and the pad for which way closed.
	net.fight.did = {}
	net.role = "guest"
	var row: Dictionary = _wilds()[0]
	net.role = "host"
	TurnDueUi.wild(ui, row, true)
	for x in [{"n": 1}, {"cancel": true}]:
		await _frames()
		root.get_children().filter(func(c): return c is RollPad)[-1].done.emit(x)
	await _frames()
	root.get_children().filter(func(c): return c is RollPad).map(func(c): c.queue_free())
	ok(y + ": …a 1 typed, the pad for which way closed: the app rolls that one", str(net.dids().get(row.k, {}).get("t", "")).begins_with("a 1: all movement goes "), net.dids())
	_again_eri("c2", "c1", true)
	ok(y + ": …her save made: free", not Play.has_condition(me, "Confused") and net.act_block("bonus") == "" and _wilds().is_empty(), me.state)
	# The spell's own message, from a caster's phone (her own here): the save's line in History has the spell's year.
	var sp: Dictionary = load("res://core/srd_spells.gd").find("Confusion", y).merged({"computed": {"dc": 30, "damage": null}}, true)
	var its: String = Edition.of(me)
	mv._send_area(sp, AREA.merged({"allies": [{"id": "eri", "name": "Eri", "me": true}]}, true), 0, "", mv._sc_how(sp, InApp.save_cond_of("Confusion", y), ["Confused"]).merged({"save_only": true}))
	await _frames(12)
	var id: String = net._save_pads.keys().filter(func(k): return is_instance_valid(net._save_pads[k]) and net._save_pads[k] != null).reduce(func(_a, b): return b, "")
	if id != "":
		net._save_pads[id]._finish({"n": 1})
		await _frames(6)
	ok(y + ": …sent by a phone, her save failed: Confused, and its line knows the caster's rules", Play.has_condition(me, "Confused") and str(U.dg(net.log_entry(id), "of").get("ed", "")) == its, [id, net.log_entry(id), me.state])
	Play.set_condition(me, "Confused", false)
	net._again_drop(id)
	_cards_gone()
	_seen()
	# On the DM's screen: hers is her phone's to roll.
	net.fight_op({"op": "cond", "id": "eri", "n": "Confused", "on": true, "left": -1})
	net.dm = ""
	net._dm = ""
	net.fight.list[0].dev = "dev9"
	net.fight.did = {}
	ok(y + ": …the DM sees hers, for when her phone's away", _wilds().size() == 1 and _said(_wilds()[0]) == "Eri is confused: a d10 says what they do this turn. / Roll a d10 for Eri", [_wilds().map(_said), net.is_dm()])
	await _player_done()

func _words_d10() -> void:
	var b := hero("Bard", 6, [], "2024", {"features": [{"name": "Cutting Words"}], "resources": [{"name": "Bardic Inspiration", "max": 4, "used": 1, "reset": "long"}]})
	var off := func() -> int: return Reactions.cutting(b, {"k": "hit", "from_id": "g1", "roll": 17, "ac": 15, "dmg": 12, "taken": 12, "type": "bludgeoning"}).size()
	var had: int = off.call()
	Play.set_condition(b, "Confused", true)
	ok("a confused bard has no Cutting Words: a reaction", had > 0 and off.call() == 0, [had, off.call()])
	var a := func(y24: bool) -> Array: return range(1, 11).map(func(d): return TurnDue.wild_said(d, 3, y24))
	var o: Array = a.call(false)
	var n: Array = a.call(true)
	ok("2014's d10: a d8 for which way", o[0] == "a 1: all movement goes one random way (d8: 3), and no action", o[0])
	ok("2024's: a d4, and it's south", n[0] == "a 1: all movement goes south, and no action", n[0])
	ok("2 to 6 nothing, 9 and 10 a turn of its own", [1, 5].all(func(i): return o[i].ends_with("no moving and no action") and n[i] == o[i]) and [8, 9].all(func(i): return o[i].ends_with("a turn as usual") and n[i] == o[i]))
	ok("7 and 8 attack someone at random; 2024's doesn't move", [6, 7].all(func(i): return o[i].contains("melee attack on a random creature in reach") and not o[i].contains("no moving") and n[i].contains("no moving, and one melee attack on a random creature")), [o[6], n[6]])
	ok("none is longer than the host keeps", (o + n).all(func(s): return str(s).length() <= 120), (o + n).map(func(s): return str(s).length()))

# ---------- three made or three failed ----------

func _stone_three(y: String) -> void:
	await _foes([["o", "Guard", "guard", {"ed": y}]])
	_cast("Flesh to Stone", y, "o")
	ok(y + ": Flesh to Stone: Restrained, none counted: the first save isn't one of them", _conds(net, "o") == ["Restrained"] and _again_of("o", "Restrained") == "CON save, DC 15: 0 made, 0 failed", Fight.entry(net.fight, "o"))
	_to("o")
	ok(y + ": …its turn: the line says how far it is", _naps().size() == 1 and _said(_naps()[0]) == "Flesh to Stone: a CON save, DC 15. 0 made, 0 failed so far: three made end it; three failed, it's Petrified. / Roll its CON save", _naps().map(_said))
	var lines: int = net.combat_log.size()
	_rolled(true)
	ok(y + ": …one made: still Restrained, 1 made, and no line in History for it", _conds(net, "o") == ["Restrained"] and _again_of("o", "Restrained") == "CON save, DC 15: 1 made, 0 failed" and _naps().size() == 1 and _said(_naps()[0]).ends_with("1 made, 0 failed so far. / Undo") and net.combat_log.size() == lines, [_naps().map(_said), net.combat_log.slice(lines)])
	await _tap(_naps()[0], "DueUndo")
	ok(y + ": …undone: none again", _again_of("o", "Restrained").ends_with("0 made, 0 failed") and not _naps()[0].has("did"), Fight.entry(net.fight, "o"))
	for made in [false, true, false, true]:
		_rolled(made)
		_to("o")
	ok(y + ": …two of each, not in a row", _again_of("o", "Restrained") == "CON save, DC 15: 2 made, 2 failed", Fight.entry(net.fight, "o"))
	var said: Array = Reminders.of(net, Fight.entry(net.fight, "o"))
	ok(y + ": …the reminder too", said.size() == 1 and str(said[0].short).contains("CON save: 2 made, 2 failed") and str(said[0].long).ends_with("A CON save, DC 15, as the turn ends: 2 made, 2 failed so far. Three made end it; three failed, it's Petrified."), said)
	# The app closed and opened: the count is the fight's.
	net.fight = JSON.parse_string(JSON.stringify(net.fight))
	_rolled(false)
	ok(y + ": …the third failure: Petrified in its place, the spell's still, no more saves", _conds(net, "o") == ["Petrified"] and _again_of("o", "Petrified") == "" and str(U.dg(Fight.hold(Fight.entry(net.fight, "o"), "Petrified"), "by").get("spell", "")) == "Flesh to Stone", Fight.entry(net.fight, "o"))
	await _tap(_naps()[0], "DueUndo")
	ok(y + ": …undone: Restrained, two of each", _conds(net, "o") == ["Restrained"] and _again_of("o", "Restrained").ends_with("2 made, 2 failed"), Fight.entry(net.fight, "o"))
	_rolled(true)
	ok(y + ": …the third made: free", _conds(net, "o").is_empty() and _said(_naps()[0]).ends_with("it's over. / Undo"), [_conds(net, "o"), _naps().map(_said)])
	await _tap(_naps()[0], "DueUndo")
	_rolled(false)
	_to("o")
	ok(y + ": Petrified: its next turn asks for nothing", _conds(net, "o") == ["Petrified"] and _naps().is_empty(), _naps())
	net._fight_apply("dev1", {"op": "spell_end", "spell": "Flesh to Stone"})
	ok(y + ": …the caster's concentration ends: flesh again", _conds(net, "o").is_empty(), _conds(net, "o"))
	# Its card called back after it's stone.
	var s := _cast("Flesh to Stone", y, "o")
	for i in 3:
		_to("o")
		_rolled(false)
	_pick(net, s, false)
	ok(y + ": …it had saved after all, by its card: not Petrified", _conds(net, "o").is_empty(), Fight.entry(net.fight, "o"))
	# Taken off by hand since: the Undo of a count doesn't put it back.
	_cast("Flesh to Stone", y, "o")
	_to("o")
	_rolled(false)
	_put("o", "Restrained", false)
	await _tap(_naps()[0], "DueUndo")
	ok(y + ": …the DM took it off since: the Undo of a counted save leaves it off", _conds(net, "o").is_empty(), Fight.entry(net.fight, "o"))
	net.peers = {}
	await _dm_done()

func _contagion(y: String) -> void:
	await _foes([["o", "Guard", "guard", {"ed": y}]])
	var word := "Filth Fever" if y == "2014" else "Poisoned"
	_cast("Contagion", y, "o")
	ok(y + ": Contagion: %s, none counted" % word, _conds(net, "o") == [word] and _again_of("o", word) == "CON save, DC 15: 0 made, 0 failed", Fight.entry(net.fight, "o"))
	for i in 3:
		_to("o")
		if i == 2:
			ok(y + ": …two failed, a third and it stays", _said(_naps()[0]).begins_with("Contagion: a CON save, DC 15. 0 made, 2 failed so far: three made end it; three failed, %s stays." % word), _naps().map(_said))
		_rolled(false)
	ok(y + ": …three failed: it stays, and says so", _conds(net, "o") == [word] and _again_of("o", word) == "" and _said(_naps()[0]).ends_with("three failed, %s stays. / Undo" % word), [Fight.entry(net.fight, "o"), _naps().map(_said)])
	await _tap(_naps()[0], "DueUndo")
	ok(y + ": …undone: two failed", _again_of("o", word).ends_with("0 made, 2 failed"), Fight.entry(net.fight, "o"))
	_rolled(false)
	_to("o")
	ok(y + ": …its next turn: no more saves", _conds(net, "o") == [word] and _naps().is_empty(), _naps())
	Fight.entry(net.fight, "o").conds.clear()
	_cast("Contagion", y, "o")
	for i in 3:
		_to("o")
		_rolled(true)
	ok(y + ": three made: over", _conds(net, "o").is_empty(), Fight.entry(net.fight, "o"))
	await _dm_done()

# 2014's diseases, where a roll reads them.
func _ill() -> void:
	await _foes([["o", "Ogre", "ogre", {"ed": "2014", "c": 11, "r": 10, "target": "holt"}], ["holt", "Holt", "", {"dev": "dev2", "owner": "dev2", "c": 12, "r": 10}]])
	net.sheets = {"dev2": hero("Fighter", 5, [], "2014")}
	var tk := _tok("o")
	var ogre: Dictionary = Monsters.of(tk)
	var dice := func(ab: String) -> int: return Checks.roll_monster(tk, {"ability": ab}, 10, -1, DmCard._fight_conds(net, "o")).dice.size()
	for n in Lasting.ILL:
		_put("o", n)
		var ab: String = Lasting.ILL[n]
		ok("%s: disadvantage on %s checks%s, no other" % [n, ab.to_upper(), " and saves" if n != "Flesh Rot" else ", not saves"],
			["str", "dex", "con", "int", "wis", "cha"].all(func(x): return dice.call(x) == (2 if x == ab else 1) and int(SaveEdge.at(net, tk, x).mode) == (-1 if x == ab and n != "Flesh Rot" else 0)), [n, ab])
		if n == "Filth Fever":
			var s := {"target": "Holt", "target_dev": "dev2", "lines": [], "typing": -1}
			ok("…and on its club, by its name", str(DmCard.adv_for(mv, tk, ogre, ogre.actions.filter(func(a): return str(a.name).begins_with("Greatclub"))[0], s)).contains("Filth Fever"))
			ok("…and holding its own against a shove", int(Grapple.monster_side(ogre, {"rules": "2014"}, DmCard._fight_conds(net, "o")).mode) == -1, Grapple.monster_side(ogre, {"rules": "2014"}, DmCard._fight_conds(net, "o")))
		if n == "Blinding Sickness":
			ok("…5 less passive Perception", load("res://core/hide.gd").passive(tk, DmCard._fight_conds(net, "o")) == load("res://core/hide.gd").passive(tk) - 5)
		if n == "Seizure":
			var said := func(what: String) -> bool:
				var s := {"lines": [], "typing": -1}
				DmCard._check_roll(mv, tk, s, what, 0)
				return str(s).to_lower().contains("seizure")
			ok("…its card says so on Stealth and a DEX check, not on Athletics", said.call("Stealth") and said.call("DEX check") and not said.call("Athletics"))
		if n == "Mindfire":
			_to("o")
			ok("Mindfire: Confusion's d10, 2014's, and no reactions", _wilds().size() == 1 and _wilds()[0].y24 == false and Fight.no_opp(Fight.entry(net.fight, "o")), _wilds())
		_put("o", n, false)
	await _dm_done()

func _stone_legend() -> void:
	await _foes([["d", "Dragon", "adult-red-dragon", {"ed": "2014"}]])
	_cast("Flesh to Stone", "2014", "d")
	_to("d")
	_rolled(true)
	ok("a legendary creature's save made: no Legendary Resistance to use on it", not _said(_naps()[0]).contains("Legendary"), _naps().map(_said))
	_to("d")
	_rolled(false)
	ok("…failed: it can", _said(_naps()[0]).contains("Legendary Resistance (3 left)") and _again_of("d", "Restrained").ends_with("1 made, 1 failed"), _naps().map(_said))
	await _tap(_naps()[0], "DueLR")
	ok("…used: that failure is one made", _again_of("d", "Restrained").ends_with("2 made, 0 failed") and int(_tok("d").get("lr", 0)) == 1, [Fight.entry(net.fight, "d"), _tok("d")])
	await _tap(_naps()[0], "DueUndo")
	ok("…undone: as before that save, and the use back", _again_of("d", "Restrained").ends_with("1 made, 0 failed") and int(_tok("d").get("lr", 0)) == 0, [Fight.entry(net.fight, "d"), _tok("d")])
	_to("d")
	_rolled(false)
	net._fight_apply("dev1", {"op": "spell_end", "spell": "Flesh to Stone"})
	ok("…failed, and the caster stops: no Legendary Resistance to waste on it", _conds(net, "d").is_empty() and not _said(_naps()[0]).contains("Legendary"), [_conds(net, "d"), _naps().map(_said)])
	net.peers = {}
	await _dm_done()

# ---------- a save each time it takes damage ----------

func _hurts() -> Array:
	return _rows("nap").filter(func(r): return r.at == "now")

func _hurt_laugh(y: String) -> void:
	await _foes([["o", "Ogre", "ogre", {"ed": y}], ["g1", "Bandit", "bandit", {"ed": y}]])
	_sword("o", 3)
	_cast("Hideous Laughter", y, "o")
	ok(y + ": Hideous Laughter: no save for a hit from before it", _hurts().is_empty(), _hurts())
	var s := _sword("o", 5)
	ok(y + ": …hurt: one line, one save, with advantage", _hurts().size() == 1 and _said(_hurts()[0]) == "Hideous Laughter on Ogre: it took damage. A WIS save, DC 15, with advantage, ends it. / Roll its WIS save / Not this time", _hurts().map(_said))
	ok(y + ": …two dice", int(SaveEdge.at(net, _tok("o"), "wis", {"hurt": true}).mode) == 1 and _hurts()[0].hurt == true)
	_sword("o", 4)
	ok(y + ": …a second hit: a save of its own", _hurts().size() == 2, _hurts())
	_pick(net, s, false)
	ok(y + ": …the first was a miss: its save goes", _hurts().size() == 1, _hurts())
	_pick(net, s, true)
	ok(y + ": …a hit after all: it's back", _hurts().size() == 2, _hurts())
	await _tap(_hurts()[0], "DueSkip")
	ok(y + ": …Not this time, and its Undo", _hurts()[0].has("did") and _said(_hurts()[0]).ends_with("not this time. / Undo"), _hurts().map(_said))
	await _tap(_hurts()[0], "DueUndo")
	ok(y + ": …to do again", _hurts().size() == 2 and not _hurts()[0].has("did"), _hurts())
	var mine: Dictionary = _hurts().filter(func(r): return str(r.k).contains(str(s.log_id)))[0]
	TurnDueUi._napped(ui, net, mine.merged({"dc": -20}, true), {"mode": 0, "sure": 0}, 10, 0)
	ok(y + ": …made: %s, and the other hit's save goes with the spell" % ("Prone only" if y == "2014" else "free"), _conds(net, "o") == (["Prone"] if y == "2014" else []) and _hurts().size() == 1 and _said(_hurts()[0]).begins_with("Hideous Laughter on Ogre: WIS save"), [_conds(net, "o"), _hurts().map(_said)])
	_pick(net, s, false)
	ok(y + ": …that hit was a miss: laughing again, the other one still to save for", _sorted("o") == ["Incapacitated", "Prone"] and _hurts().size() == 1 and not _hurts()[0].has("did"), [_conds(net, "o"), _hurts().map(_said)])
	TurnDueUi._napped(ui, net, _hurts()[0].merged({"dc": 60}, true), {"mode": 0, "sure": 0}, 10, 0)
	ok(y + ": …failed: it laughs on, and says so", _sorted("o") == ["Incapacitated", "Prone"] and _said(_hurts()[0]).contains("still Incapacitated"), _hurts().map(_said))
	_next()
	ok(y + ": …the next turn: that line is gone", _hurts().is_empty(), _hurts())
	_sword("o", 0)
	ok(y + ": no damage, no save", _hurts().is_empty(), _hurts())
	net.hurt_token("o", 2, "Burning", "fire")
	ok(y + ": burning, with no card: a save too", _hurts().size() == 1, _hurts())
	_tok("o")["hp"] = 5
	_sword("o", 50)
	ok(y + ": down: none", int(_tok("o").hp) == 0 and _hurts().is_empty(), _hurts())
	net.peers = {}
	await _dm_done()

func _dominated(y: String) -> void:
	await _foes([["o", "Guard", "guard", {"ed": y}]])
	_cast("Dominate Person", y, "o")
	_to("o")
	ok(y + ": Dominate Person: Charmed, no save as its turn ends", _conds(net, "o") == ["Charmed"] and _naps().is_empty(), [_conds(net, "o"), _naps()])
	DmCard.set_hp(mv, _tok("o"), int(_tok("o").hp) - 4)
	ok(y + ": …hurt, typed by the DM: a plain save", _hurts().size() == 1 and _said(_hurts()[0]).begins_with("Dominate Person on Guard: it took damage. A WIS save, DC 15, ends it.") and _hurts()[0].hurt == false, _hurts().map(_said))
	_to("o")
	ok(y + ": …a turn later it's still to do", _hurts().size() == 1, _hurts())
	net._fight_apply("dev1", {"op": "spell_end", "spell": "Dominate Person"})
	ok(y + ": …the caster stops: nothing to save against", _hurts().is_empty(), _hurts())
	net._fight_apply("dev1", {"op": "spell_again", "spell": "Dominate Person"})
	net.fight = JSON.parse_string(JSON.stringify(net.fight))
	await _tap(_hurts()[0], "DueRoll")
	ok(y + ": …the button rolls it", _hurts().size() == 1 and _hurts()[0].has("did"), _hurts())
	await _tap(_hurts()[0], "DueUndo")
	TurnDueUi._napped(ui, net, _hurts()[0].merged({"dc": -20}, true), {"mode": 0, "sure": 0}, 10, 0)
	ok(y + ": …made: free", _conds(net, "o").is_empty() and _said(_hurts()[0]).ends_with("it's over. / Undo"), [_conds(net, "o"), _hurts().map(_said)])
	await _tap(_hurts()[0], "DueUndo")
	ok(y + ": …undone: Charmed, to save again", _conds(net, "o") == ["Charmed"] and not _hurts()[0].has("did"), [_conds(net, "o"), _hurts()])
	net.role = "guest"
	net._dm = "other"
	net.dm = "other"
	ok(y + ": …a player's phone shows none of it", _hurts().is_empty(), _hurts())
	net.role = "host"
	net._dm = ""
	net.dm = ""
	net.peers = {}
	await _dm_done()

func _made(r: Dictionary, made: bool) -> void:
	TurnDueUi._napped(ui, net, r.merged({"dc": -20 if made else 60}, true), {"mode": 0, "sure": 0}, 10, 0)

# The Dominate spells: "Advantage on the save if you or your allies are fighting it" (2024), and the later ones repeat it.
func _ours(y: String) -> void:
	await _foes([["o", "Guard", "guard", {"ed": y}]])
	_cast("Dominate Person", y, "o")
	_hit(net, {"dev": "dev1", "attack": "Longsword", "dmg": 3, "type": "slashing", "to_id": "o", "roll": 25})
	var words := "A WIS save, DC 15%s, ends it." % (", with advantage" if y == "2024" else "")
	ok(y + ": Dominate Person, a player hits it: %s" % ("with advantage" if y == "2024" else "a plain save"), _hurts().size() == 1 and _said(_hurts()[0]).contains(words) and _hurts()[0].hurt == (y == "2024"), _hurts().map(_said))
	_sword("o", 3)
	ok(y + ": …a hit of the DM's: plain", _hurts().size() == 2 and _said(_hurts()[1]).contains("A WIS save, DC 15, ends it.") and _hurts()[1].hurt == false, _hurts().map(_said))
	net.hurt_token("o", 2, "Hellish Rebuke (Eri)", "fire", "", false, "dev1")
	ok(y + ": …a player's reaction, with no card: as their hit", _hurts().size() == 3 and _hurts()[2].hurt == (y == "2024"), _hurts().map(_said))
	net.peers = {}
	await _dm_done()

# A hit whose damage the DM changes after the save it asked for was made: only one that did nothing after all takes it back.
func _hit_changed(y: String) -> void:
	await _foes([["o", "Ogre", "ogre", {"ed": y}]])
	_cast("Dominate Monster", y, "o")
	var s := _sword("o", 5)
	_made(_hurts()[0], false)
	net.hurt_token("o", 5, "", "", str(s.log_id))
	ok(y + ": a hit's save failed, the hit counted higher since: the same save, made already", _hurts().size() == 1 and _hurts()[0].has("did"), _hurts())
	net.hurt_token("o", -5, "", "", str(s.log_id))
	await _tap(_hurts()[0], "DueUndo")
	_made(_hurts()[0], true)
	net.hurt_token("o", 5, "", "", str(s.log_id))
	net.hurt_token("o", -5, "", "", str(s.log_id))
	ok(y + ": a save made, the hit counted up and down again: still free, still made", _conds(net, "o").is_empty() and _hurts().size() == 1 and _hurts()[0].has("did"), [_conds(net, "o"), _hurts()])
	net.hurt_token("o", -5, "", "", str(s.log_id))
	ok(y + ": …down to nothing: Charmed again, no save", _conds(net, "o") == ["Charmed"] and _hurts().is_empty(), [_conds(net, "o"), _hurts()])
	net.peers = {}
	await _dm_done()

# Damage with no card (Burning, a fall, the wizard's): what it lost is what its Undo gives back, a boar's Relentless too.
func _no_card(y: String) -> void:
	await _foes([["bo", "Boar", "boar", {"ed": "2014", "hp": 3, "hp_max": 11}]])
	_cast("Dominate Beast", y, "bo")
	_put("bo", "Unconscious", true, {"wake": true, "uid": "zz"})
	var hurt: Dictionary = net.hurt_token("bo", 4, "Burning", "fire")
	ok(y + ": a boar at 3 burns for 4, and stays up: awake, one save", int(_tok("bo").hp) == 1 and _sorted("bo") == ["Charmed", "Prone"] and _hurts().size() == 1, [_tok("bo"), _conds(net, "bo"), _hurts()])
	TurnDueUi.toks_back(net, {"toks": [["bo", 2]], "fx": [["bo", hurt.fx]], "tough": ["bo"]}, "k")
	ok(y + ": …undone: asleep, and nothing to save against", int(_tok("bo").hp) == 3 and _sorted("bo") == ["Charmed", "Prone", "Unconscious"] and _hurts().is_empty(), [_tok("bo"), _conds(net, "bo"), _hurts()])
	_tok("bo")["hp"] = 1
	var r: Dictionary = load("res://core/dm_do.gd")._monster_hp({"net": net, "m": mv, "rec": net.host_rec()}, _tok("bo"), 4, "The DM", "fire")
	ok(y + ": …at 1, and it stays at 1: hurt all the same", int(_tok("bo").hp) == 1 and _sorted("bo") == ["Charmed", "Prone"] and _hurts().size() == 1, [_tok("bo"), _hurts()])
	r.back.call()
	ok(y + ": …undone: as it was", int(_tok("bo").hp) == 1 and _sorted("bo") == ["Charmed", "Prone", "Unconscious"] and _hurts().is_empty(), [_tok("bo"), _conds(net, "bo"), _hurts()])
	net.peers = {}
	await _dm_done()

# Hit points typed on the DM's map.
func _by_hand(y: String) -> void:
	await _foes([["o", "Ogre", "ogre", {"ed": y}]])
	_cast("Dominate Monster", y, "o")
	var hp := func(n: int) -> void: DmCard.set_hp(mv, _tok("o"), int(_tok("o").hp) + n)
	hp.call(-4)
	hp.call(-3)
	ok(y + ": 4 typed, then 3: one hurt, one save", _hurts().size() == 1, _hurts())
	hp.call(4)
	ok(y + ": …4 back: still hurt", _hurts().size() == 1, _hurts())
	hp.call(3)
	ok(y + ": …all of it back: a slip, no save", _hurts().is_empty(), _hurts())
	hp.call(-4)
	_made(_hurts()[0], false)
	hp.call(-3)
	ok(y + ": …rolled, and hurt again: another save", _hurts().size() == 2 and not _hurts()[1].has("did"), _hurts())
	hp.call(7)
	ok(y + ": …healed: the one that was rolled stays", _hurts().size() == 1 and _hurts()[0].has("did"), _hurts())
	hp.call(-4)
	_to("o")
	hp.call(-4)
	ok(y + ": …on another turn: one of its own", _hurts().size() == 2 and _hurts().all(func(x): return not x.has("did")), _hurts())
	net.peers = {}
	await _dm_done()

# History cleared, or its line gone past the 300 it keeps: the fight knows what holds it.
func _no_history(y: String) -> void:
	await _foes([["o", "Guard", "guard", {"ed": y}], ["g1", "Guard", "guard", {"ed": y}]])
	_cast("Hideous Laughter", y, "o")
	net.combat_log = []
	_sword("o", 3)
	ok(y + ": Hideous Laughter, History cleared: hurt, it still saves, with advantage", _hurts().size() == 1 and _said(_hurts()[0]).begins_with("Hideous Laughter on Guard: it took damage. A WIS save, DC 15, with advantage"), _hurts().map(_said))
	var other := "2014" if y == "2024" else "2024"
	_cast("Confusion", y, "g1")
	net.sheets["dev1"] = hero("Wizard", 5, [], other, {"state": {"concentration": "Confusion"}})
	var its := func() -> Array: return [_conds(net, "g1"), TurnDue.wild_24(net, Fight.entry(net.fight, "g1"))]
	var want := [["Confused"], y == "2024"]
	net.combat_log = []
	ok(y + ": …Confusion is still that year's", its.call() == want, its.call())
	var chip: Control = DmCard.fight_rows(mv, _tok("g1"))
	ok(y + ": …the chip on its card says so", chip.find_child("Cond_Confused", true, false).tooltip_text.contains("or bonus actions") == (y == "2024"), chip.find_child("Cond_Confused", true, false).tooltip_text)
	chip.free()
	net._fight_apply("dev1", {"op": "spell_end", "spell": "Confusion"})
	net._fight_apply("dev1", {"op": "spell_again", "spell": "Confusion"})
	ok(y + ": …after the caster's concentration was kept", its.call() == want, its.call())
	_to("g1")
	var nap := func() -> Dictionary: return _naps().filter(func(r): return str(r.id) == "g1")[0]
	_made(nap.call(), true)
	var freed := _conds(net, "g1").is_empty()
	await _tap(nap.call(), "DueUndo")
	ok(y + ": …after a save undone", freed and its.call() == want, [freed, its.call()])
	Fight.entry(net.fight, "g1").conds[0]["wake"] = true
	var hurt: Dictionary = net.hurt_token("g1", 2, "Burning", "fire")
	TurnDueUi.toks_back(net, {"toks": [["g1", 2]], "fx": [["g1", hurt.fx]]}, "k")
	ok(y + ": …after damage taken back", its.call() == want, its.call())
	_put("g1", "Confused", true, {"uid": "x2", "left": 1})
	_to("g1")
	_to("g1")
	ok(y + ": …after another one ran out", its.call() == want, [its.call(), Fight.entry(net.fight, "g1")])
	net.peers = {}
	await _dm_done()
	# Eri's own, by her sheet's words, which is the other year's.
	await _hero_on(other)
	_spell_on("n1", "Confusion", "Confused", "dev2", {"ed": y})
	_seen()
	net.combat_log = []
	net.role = "guest"
	ok(y + ": Confusion on Eri, History cleared: that year's", TurnDue.wild_24(net, net.my_entry()) == (y == "2024"), net.my_entry())
	net.role = "host"
	mv._cond_info("Confused")
	await _frames()
	var said := root.find_children("*", "Label", true, false).filter(func(l): return l.text.begins_with("No reactions")).map(func(l): return l.text)
	ok(y + ": …her Status says that year's too", said.size() == 1 and said[0].contains("or bonus actions") == (y == "2024"), said)
	await _player_done()

# One caster's Contagion twice on the same creature: each has its own count.
func _twice_ill(y: String) -> void:
	await _foes([["o", "Guard", "guard", {"ed": y}]])
	_cast("Contagion", y, "o")
	_cast("Contagion", y, "o")
	_to("o")
	ok(y + ": two Contagions: a save for each", _naps().size() == 2, _naps().map(_said))
	_rolled(true, 0)
	var l: Array = Fight.holds_of(Fight.entry(net.fight, "o"), _conds(net, "o")[0]).map(func(h): return h.again)
	l.sort()
	ok(y + ": …one made counts for its own", l == ["CON save, DC 15: 0 made, 0 failed", "CON save, DC 15: 1 made, 0 failed"], l)
	await _dm_done()

# ‹ Back over turns, and an earlier save undone: only that one comes off.
func _back_over(y: String) -> void:
	await _foes([["o", "Dragon", "adult-red-dragon", {"ed": y}]])
	var back := func(n: int) -> void:
		for i in n:
			net.fight_op({"op": "undo_next"})
	var laps := func(made: Array) -> int:
		for m in made:
			_to("o")
			_rolled(m)
		return net.fight.list.size() * (made.size() - 1)
	_cast("Flesh to Stone", y, "o")
	back.call(laps.call([false, true]))
	ok(y + ": a failure and a save made, then back to the first turn", _naps().size() == 1 and _said(_naps()[0]).contains("0 made, 1 failed so far") and _again_of("o", "Restrained").ends_with("1 made, 1 failed"), [_naps().map(_said), Fight.entry(net.fight, "o")])
	await _tap(_naps()[0], "DueUndo")
	ok(y + ": …that failure undone: the one made still counts", _again_of("o", "Restrained").ends_with("1 made, 0 failed"), Fight.entry(net.fight, "o"))
	_put("o", "Restrained", false)
	net.fight.did = {}
	_cast("Flesh to Stone", y, "o")
	back.call(laps.call([false, false]))
	await _tap(_naps()[0], "DueLR")
	ok(y + ": two failures, and Legendary Resistance on the first: one of each", _again_of("o", "Restrained").ends_with("1 made, 1 failed"), Fight.entry(net.fight, "o"))
	_put("o", "Restrained", false)
	net.fight.did = {}
	_cast("Flesh to Stone", y, "o")
	back.call(laps.call([false, false, false]))
	ok(y + ": three failures, and back to the first turn", _conds(net, "o") == ["Petrified"] and _naps().size() == 1, [_conds(net, "o"), _naps().map(_said)])
	await _tap(_naps()[0], "DueUndo")
	ok(y + ": …undone: Restrained, two failed", _conds(net, "o") == ["Restrained"] and _again_of("o", "Restrained").ends_with("0 made, 2 failed"), Fight.entry(net.fight, "o"))
	_rolled(false)
	await _tap(_naps()[0], "DueLR")
	ok(y + ": …rolled, failed, Legendary Resistance: two failed and one made", _conds(net, "o") == ["Restrained"] and _again_of("o", "Restrained").ends_with("1 made, 2 failed"), Fight.entry(net.fight, "o"))
	_put("o", "Restrained", false)
	net.fight.did = {}
	_cast("Contagion", y, "o")
	var word: String = _conds(net, "o")[0]
	back.call(laps.call([false, false, false]))
	await _tap(_naps()[0], "DueUndo")
	ok(y + ": Contagion, three failed, the first one undone: two", _conds(net, "o") == [word] and _again_of("o", word).ends_with("0 made, 2 failed"), Fight.entry(net.fight, "o"))
	net.peers = {}
	await _dm_done()

# The DM's device a guest at a player's table: its own screen has the old fight till the host answers.
func _guest_dm() -> void:
	await _foes([["d", "Dragon", "adult-red-dragon", {"ed": "2014"}]])
	_cast("Flesh to Stone", "2014", "d")
	var asks := func(fn: Callable) -> void:
		net.role = "guest"
		net._dm = net.my_id()
		net._out.clear()
		await fn.call()
		var l: Array = net._out.map(func(b): return JSON.parse_string(b.get_string_from_utf8())).filter(func(m): return str(m.t) == "fight_op")
		net.role = "host"
		net._dm = ""
		for m in l:
			net._fight_apply(net.my_id(), m.op)
		net._out.clear()
	_to("d")
	await asks.call(func():
		_rolled(false)
		await _tap(_naps()[0], "DueUndo"))
	ok("a guest DM: a save undone before the host has answered: none counted", _again_of("d", "Restrained").ends_with("0 made, 0 failed"), Fight.entry(net.fight, "d"))
	await asks.call(func(): _rolled(false))
	for i in 2:
		_to("d")
		await asks.call(func(): _rolled(false))
	ok("…three failed: Petrified", _conds(net, "d") == ["Petrified"], Fight.entry(net.fight, "d"))
	await asks.call(func(): await _tap(_naps()[0], "DueLR"))
	ok("…Legendary Resistance: Restrained, 1 made", _conds(net, "d") == ["Restrained"] and _again_of("d", "Restrained").ends_with("1 made, 2 failed"), Fight.entry(net.fight, "d"))
	await asks.call(func(): await _tap(_naps()[0], "DueUndo"))
	ok("…undone: as before that save, not Petrified beside it", _conds(net, "d") == ["Restrained"] and _again_of("d", "Restrained").ends_with("0 made, 2 failed"), Fight.entry(net.fight, "d"))
	for made in [true, true, false]:
		_to("d")
		await asks.call(func(): _rolled(made))
	await asks.call(func(): await _tap(_naps()[0], "DueLR"))
	ok("…two made and the third failure, Legendary Resistance: free", _conds(net, "d").is_empty(), Fight.entry(net.fight, "d"))
	await asks.call(func(): await _tap(_naps()[0], "DueUndo"))
	ok("…undone: Restrained, and not Petrified too", _conds(net, "d") == ["Restrained"] and _again_of("d", "Restrained").ends_with("2 made, 2 failed"), Fight.entry(net.fight, "d"))
	net.peers = {}
	await _dm_done()
