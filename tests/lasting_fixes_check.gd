# What a review found in the lasting words, the gazes and the areas cast empty (2026-12-26), a check for each: the DM on a
# guest's device, the turn strip's own copy of the kit, a hit of no damage, an Undo that gives back what a concentration
# did, a beast's Strength, a failure in words only, a DC kept from the player, reactions while Slowed, nobody's token,
# Strength attacks with no bonus printed, and who hears that a Web is over. (A gaze's second save: tests/resave_check.gd.)
# With tests/lasting_check.gd's table and helpers. Through tests/all.sh (lasting_fixes): its own settings. -- OUT_DIR
extends "res://tests/lasting_check.gd"

const FIXES := 52

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	out = args[0] if args.size() else "/tmp"
	net = Net.get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.save_cb = func(): pass
	await _guest_golem()
	await _no_damage()
	await _words_only()
	_by_strength()
	for y in ["2014", "2024"]:
		await _kits(y)
		await _beast(y)
	await _bless_back()
	await _hidden_dc()
	await _no_reaction()
	await _less_a_die()
	await _no_token()
	await _late_comer()
	if ran != FIXES:
		print("FAIL %d checks ran, not %d: one crashed on the way (or FIXES is old)" % [ran, FIXES])
		failed += 1
	print("lasting_fixes: %d failed" % failed)
	quit(1 if failed else 0)

# 1. The DM on a guest's device: the fight there is a copy, and what's asked next reads it before the host has answered.
func _guest_golem() -> void:
	await _foes([["g", "Golem", "stone-golem", {"ed": "2024", "c": 11, "r": 10}], ["holt", "Holt", "", {"dev": "dev2", "owner": "dev2", "c": 11, "r": 11}]])
	_holt_in("2024")
	net.role = "guest"
	net._dm = net.my_id()
	net._out.clear()
	var a := act("stone-golem", "2024", "Slow")
	var slow := func() -> Dictionary: return {"send": {"attack": "Slow", "dmg": 0, "rec": MS.read(a), "where": MS.where(a), "dc_ab": "WIS"}}
	var one: Dictionary = slow.call()
	Power.ask(mv, _tok("g"), one, net, {"dev": "dev2", "name": "Holt", "id": "holt"})
	var id := str(one.asked[0].id)
	ok("the DM on a guest's device: the golem concentrates at once, and Holt's save waits for it", net.is_dm() and net.conc_of("g") == "Slow" and str(U.dg(net._mconc_ask, id).get("spell", "")) == "Slow", [net.conc_of("g"), net._mconc_ask])
	var two: Dictionary = slow.call()
	Power.ask(mv, _tok("g"), two, net, {"dev": "dev2", "name": "Holt", "id": "holt"})
	ok("…a second Slow: it concentrates on that one", net.conc_of("g") == "Slow" and str(U.dg(net._mconc_ask, str(two.asked[0].id)).get("spell", "")) == "Slow", [net.conc_of("g"), net._mconc_ask])
	net.conc_put("g", "")
	ok("…and off again", net.conc_of("g") == "" and not Fight.entry(net.fight, "g").has("mconc"), Fight.entry(net.fight, "g"))
	net._mconc_ask = {}
	net._dm = ""
	net.role = "host"
	net.peers = {}
	await _dm_done()

# 3. A weakened wolf's bite of nothing still knocks down.
func _no_damage() -> void:
	await _foes([["w", "Wolf", "wolf", {"ed": "2024", "target": "holt", "c": 11, "r": 10}], ["holt", "Holt", "", {"dev": "dev2", "owner": "dev2", "c": 12, "r": 10}]])
	net.sheets = {"dev2": hero("Fighter", 5, [], "2024")}
	var wolf: Dictionary = Monsters.of(_tok("w"))
	var bite: Dictionary = wolf.actions.filter(func(a): return str(a.name) == "Bite")[0]
	_put("w", "Weakened −1d6")
	var s := {"target": "Holt", "target_dev": "dev2", "lines": [], "typing": -1}
	var none := false
	for i in 400:
		seed(i)
		s.lines = DmCard._roll(wolf, bite, mv, s, _tok("w"))
		if s.has("send") and int(s.send.dmg) == 0 and s.send.get("miss", false) != true:
			none = true
			break
	ok("a weakened wolf's hit of 0 can be sent: Holt is still knocked down", none and s.send.get("goes", {}).get("put", {}).get("conds", []) == ["Prone"], s.get("send"))
	# By its own button, as the DM does it: Prone, a line in History, and an Undo that stands him up.
	_holt_in("2024")
	_tok("w")["target"] = "holt"
	s.send.merge({"to": "Holt", "to_dev": "dev2", "to_id": "holt"}, true)
	var parked: Dictionary = s.duplicate(true)
	ok("…its button says what it does", _on_row(s, "Send 0 to Holt ›"), s.send)
	var e: Dictionary = net.log_entry(str(s.get("sent", "")))
	ok("…tapped: Prone, and a line in History", _conds(net, "holt") == ["Prone"] and str(e.get("k", "")) == "hit" and int(e.get("dmg", -1)) == 0, [_conds(net, "holt"), e])
	ok("…once: the button is gone, its Undo there", not _on_row(s, "Send 0 to Holt ›") and _on_row(s, "Undo"), s)
	ok("…and undone: on his feet", _conds(net, "holt").is_empty(), Fight.entry(net.fight, "holt"))
	# The next attack rolled first: this one waits on its line, with its own Send.
	net.fight["cur"] = "w"  # (its own turn: only that one's list is its own)
	mv._sync_turn()
	mv.monster_turn["done"] = [{"a": "Bite", "w": "HIT"}]
	parked.send["done_at"] = 0
	DmCard._park_unsent(mv, _tok("w"), parked)
	var d: Dictionary = mv.monster_turn.done[0]
	ok("…the next attack rolled before it was sent: it waits on its line", d.has("send"), d)
	if d.has("send"):
		DmCard.send_parked(mv, _tok("w"), d)
	ok("…and is sent from there", _conds(net, "holt") == ["Prone"] and str(net.log_entry(str(d.get("sent", ""))).get("k", "")) == "hit", [d, _conds(net, "holt")])
	net.peers = {}
	await _dm_done()

# That word on the hit's row in the DM's card, tapped; false when it isn't there.
func _on_row(s: Dictionary, word: String) -> bool:
	var v: Control = DmCard._send_row(mv, _tok("w"), s)
	if v == null:
		return false
	root.add_child(v)
	var l: Array = v.find_children("*", "Label", true, false).filter(func(x): return x.text == word)
	if l.size():
		tap(_up(l[0]))
	v.queue_free()
	return l.size() > 0

# 8. A gibbering mouther's Gibbering puts no condition on: the player is told what it does.
func _words_only() -> void:
	await _foes([["m", "Mouther", "gibbering-mouther", {"ed": "2014", "c": 20, "r": 20}], ["holt", "Holt", "", {"dev": "dev2", "owner": "dev2", "c": 21, "r": 20}]])
	_holt_in("2014")
	_to("holt")
	var l := _asks().filter(func(r): return str(r.h.name) == "Gibbering")
	await _tap(l[0], "DueRoll")
	var e: Dictionary = net.log_entry(str(_asks().filter(func(r): return str(r.h.name) == "Gibbering")[0].did.hits[0]))
	ok("a mouther's Gibbering: his phone says what a failure does", str(U.dg(e, "rider").get("say", "")).begins_with("rolls a d8"), e)
	net.peers = {}
	await _dm_done()

# 12. "A monster's attack that uses Strength", where its stat block prints no bonus, or another ability's.
func _by_strength() -> void:
	var uses := func(art: String, y: String, n: String) -> bool:
		var it := st(art, y)
		return it.actions.filter(func(a): return str(a.name).begins_with(n)).all(func(a): return Lasting.by_str(it, a)) and it.actions.any(func(a): return str(a.name).begins_with(n))
	for x in [["camel", "2014", "Bite"], ["gelatinous-cube", "2014", "Pseudopod"], ["drider", "2014", "Bite"], ["saber-toothed-tiger", "2014", "Bite"], ["glabrezu", "2014", "Fist"], ["ogre", "2014", "Greatclub"], ["ogre", "2024", "Greatclub"], ["wolf", "2024", "Bite"]]:
		if not st(x[0], x[1]).is_empty():
			var its: Array = st(x[0], x[1]).get("actions", []).map(func(a): return str(a.name))
			ok("%s %s's %s: Strength's" % [x[1], x[0], x[2]], uses.call(x[0], x[1], x[2]) or not its.any(func(n): return n.begins_with(x[2])), its)
	for x in [["scout", "2014", "Longbow"], ["priest", "2024", "Radiant Flame"], ["druid", "2024", "Verdant Wisp"], ["mummy-lord", "2024", "Channel Negative Energy"], ["drider", "2024", "Poison Burst"]]:
		var it := st(x[0], x[1])
		ok("%s %s's %s: not" % [x[1], x[0], x[2]], it.actions.any(func(a): return str(a.name).begins_with(x[2])) and it.actions.filter(func(a): return str(a.name).begins_with(x[2])).all(func(a): return not Lasting.by_str(it, a)))

# 2 and 5. What a turn allows, on the strip and in the turn lock, as the words come and go.
func _kits(y: String) -> void:
	await _hero_on(y)
	me.features.append({"name": "Extra Attack"})
	me["speeds"] = {"walk": 30}
	_my_turn()
	var n := func() -> Array: return [int(ui._turn_kit().attacks), int(ui._turn_kit().walk), int(net._kit().attacks)]
	var was: Array = n.call()
	Play.set_condition(me, "Weakened", true)
	var weak: Array = n.call()
	Play.set_condition(me, "Slowed", true)
	var slow: Array = n.call()
	ok(y + ": weakened, then slowed too: one attack and half her speed, on the strip and in the turn lock", was[0] == 2 and weak == was and slow == [1, was[1] / 2, 1], [was, weak, slow])
	Play.set_condition(me, "Slowed", false)
	ok(y + ": …slowed no more, still weakened: both back", n.call() == was, n.call())
	Play.set_condition(me, "Weakened", false)
	await _player_done()

# 6. In a beast's shape, her Strength attacks are the beast's; an Unarmed Strike is a melee weapon attack (SRD 5.1).
func _beast(y: String) -> void:
	await _hero_on(y)
	me.state["shape"] = {"key": "brown-bear", "name": "Brown Bear", "temp": 0, "rules": y}
	mv.setup(me)
	var atks: Array = Rules.compute(me).attacks
	ok(y + ": a bear's claws and bite are its Strength's", atks.size() > 0 and atks.all(func(a): return str(a.get("ab", "")) == "str" and str(a.get("beast", "")) != ""), atks.map(func(a): return [a.name, a.get("ab")]))
	Play.set_condition(me, "Weakened", true)
	var said := str(await mv._hit_roll(5, str(atks[0].name), atks[0]))
	ok(y + ": …at disadvantage while she's weakened", said.contains("Weakened"), said)
	Play.set_condition(me, "Weakened", false)
	Play.set_condition(me, "Enfeebled", true)
	var got := []
	for a in [atks[0], {"ab": "str", "kind": "unarmed"}, {"ab": "dex", "kind": "unarmed"}, {"ab": "str", "kind": "spell"}]:
		var dm := ["9", 9]
		mv._feeble(a, dm, {"add": 0, "parts": []})
		got.append(int(dm[1]))
	ok(y + ": …enfeebled: half with them and with a fist, not with Dexterity's fist or a spell", got == [4, 4, 9, 9], got)
	Play.set_condition(me, "Enfeebled", false)
	await _player_done()

# 4. The DM's Undo of a failed save that ended her concentration: what the spell did is back, and who hears of its end.
func _bless_back() -> void:
	await _hero_on("2024")
	net.peers = {2: {"tcp": null, "out": [], "device": "dev2", "name": "Holt", "char": "Holt", "state": "in"}}
	ItemPlay.add_spell(me, {"name": "Haste", "conc": "Haste", "left": 10})
	Play.concentrate(me, "Haste")
	net._conc_watch()
	net.hold_on("dev2", "Haste")
	var fast := int(Rules.compute(me).armorClass.total)
	net.take_hit({"id": "sl1", "from": "Holt's Sleet Storm", "to": "Eri", "to_dev": net.my_id(), "attack": "Sleet Storm", "dmg": 0, "type": "", "save_ab": "dex", "dc": 60, "save_d": 1, "half": false, "save_only": true, "cond_fail": "Prone", "conc": true, "breaks": true})
	await _frames(3)
	net._conc_watch()
	ok("she fails in the sleet: her Haste is over, and its Lethargy on", Play.concentration(me) == "" and not ItemPlay.has_spell(me, "Haste") and int(Rules.compute(me).armorClass.total) == fast - 2, ItemPlay.all_on(me))
	net._fix("sl1", -1, "Undo")
	net._conc_watch()
	ok("…the DM's Undo: she concentrates, hasted, with no Lethargy", Play.concentration(me) == "Haste" and ItemPlay.has_spell(me, "Haste") and int(Rules.compute(me).armorClass.total) == fast and not ItemPlay.all_on(me).any(func(r): return str(r.name).begins_with("Lethargy")), ItemPlay.all_on(me))
	ok("…and whoever it held besides hears when it ends, still", net._buff_sent.get("Haste", {}).has("dev2"), net._buff_sent)
	net.peers = {}
	await _player_done()

# 9. "Hide the DC": not in what her own screen reminds her of either, nor in the fight every screen reads.
func _hidden_dc() -> void:
	for hide in [false, true]:
		await _hero_on("2024", ["d1", "Medusa", "medusa"])
		var rec := MS.read(MS.near_start(st("medusa", "2014"))[0])
		var w := MS.wire(rec)
		net.take_hit(JSON.parse_string(JSON.stringify({"id": "z1", "from": "Medusa", "from_id": "d1", "to": "Eri", "to_dev": net.my_id(), "attack": "Petrifying Gaze", "dmg": 0, "type": "", "save_ab": "con", "dc": 17, "hide_dc": hide, "half": false, "save_only": true, "save_d": 14, "save_total": 15,
			"cond_fail": w.cond, "cond_secs": w.cond_secs, "rider": w.rider})))
		var c: Dictionary = Fight.hold(net.my_entry(), "Restrained")
		var long := " ".join(Reminders.of(net, net.my_entry(), true).map(func(r): return str(r.short) + str(r.long)))
		ok("the DC %s: %s" % ["hidden" if hide else "shown", "nowhere on her screen" if hide else "in the reminder"], str(c.get("again", "")).begins_with("CON save") and long.contains("17") != hide and str(c.again).contains("17") != hide, [c, long])
		ok("…and that a second failure is stone", long.contains("failed, you're Petrified"), long)
		await _player_done()
	# The DM's own "Failed" for a player, and the same on a creature: that one's save is the DM's to roll, so it keeps its DC.
	var dock = load("res://ui/dm_dock.gd")
	dock.set_pref("save_hide_dc", "1")
	await _foes([["m", "Medusa", "medusa", {"ed": "2014"}], ["g1", "Goblin", "goblin", {"ed": "2014"}], ["holt", "Holt", "", {"dev": "dev2", "owner": "dev2"}]])
	_holt_in("2014")
	var gaze := MS.read(MS.near_start(st("medusa", "2014"))[0])
	for id in ["holt", "g1"]:
		DmCard._put_on(net, _tok("m"), gaze, id, "hd")
	var on := func(id: String) -> String: return str(Fight.hold(Fight.entry(net.fight, id), "Restrained").get("again", ""))
	ok("the DM's own Failed, the DC hidden: not on the player's reminder", on.call("holt") == "CON save" and U.dg(Fight.hold(Fight.entry(net.fight, "holt"), "Restrained"), "then").size() > 0, on.call("holt"))
	ok("…a goblin's has it", on.call("g1") == "CON save, DC 14", on.call("g1"))
	dock.set_pref("save_hide_dc", "0")
	net.peers = {}
	await _dm_done()

# 10. Slowed: "It can't use reactions": a readied attack is one. And 2014's one attack is the off hand's too.
func _no_reaction() -> void:
	for y in ["2014", "2024"]:
		await _hero_on(y)
		_my_turn()
		net.turn_use("action", "Ready")
		_next()
		ok(y + ": readied, on the wolf's turn: her attack", net.readied() and net.act_block("attack") == "", [net.turn, net.act_block("attack")])
		Play.set_condition(me, "Slowed", true)
		ok(y + ": …slowed: not that either, and why", not net.readied() and net.act_block("attack") == "Slowed: no reactions, so not what you readied.", net.act_block("attack"))
		Play.set_condition(me, "Slowed", false)
		await _player_done()
	await _hero_on("2014")
	me.items = [weapon("Shortsword", "1d6", "Piercing", ["Light", "Finesse"])]
	mv.setup(me)
	_my_turn()
	Play.set_condition(me, "Slowed", true)
	net.my_turn()["attacks"] = 1
	mv.rail_attack(Rules.compute(me).attacks[0], "Off-hand")
	await _frames(8)
	ok("2014: slowed, her one attack made: no off-hand one, and the bonus action's still hers", net.my_turn().get("bonus", false) != true and _all_words().contains("one attack a turn, and it's used"), [net.my_turn(), _all_words().right(300)])
	await _player_done()

func _all_words() -> String:
	return " ".join(root.find_children("*", "Label", true, false).map(func(l): return l.text))

# 12. 2024's Weakened: "subtracts 1d6 from the target's damage rolls", a thrown-back missile's and the like too.
func _less_a_die() -> void:
	await _hero_on("2024")
	var sent := []
	var got := func(r): sent.append(r)
	net.attack_came.connect(got)
	Play.set_condition(me, "Weakened −1d6", true)
	await mv.throw_back({"y24": true, "die": 8, "dex": 3, "dc": 14, "type": "piercing"}, {"id": "w1", "name": "Wolf"})
	await _frames(20)
	ok("weakened: what she throws back is a die less", _all_words().contains("(Weakened)") or str(sent).contains("(Weakened)") or str(net.combat_log).contains("(Weakened)"), [_all_words().right(300), sent])
	net.attack_came.disconnect(got)
	await _player_done()

# 11. With no token on the map nobody knows whether she's in his Web: not asked at each turn. Aimed at her: once.
func _no_token() -> void:
	await _hero_on("2014")
	var web: Dictionary = await _cast_empty("Web", "2014")
	web.dev = "dev2"
	net.combat_log = [web]
	net.fight.list.append({"id": "holt", "name": "Holt", "dev": "dev2", "conc": "Web", "init": 1, "d": 1, "tie": 1, "conds": []})
	me.maps[0].tokens = me.maps[0].tokens.filter(func(x): return str(x.id) != "eri")
	net._turn_saves = []
	_cards_gone()
	_my_turn()
	var n: int = net.combat_log.size()
	net._turn_saves_go()
	await _frames(4)
	ok("no token of hers on the map: Holt's Web doesn't ask her every turn", net.table_token("eri").is_empty() and net.combat_log.size() == n and not net._save_pads.values().any(func(p): return is_instance_valid(p) and not p.is_queued_for_deletion()), [net._save_pads, net.combat_log.size(), n])
	net._turn_saves = []
	_cards_gone()
	await _player_done()

# 13. Who came to the table after the Web was cast hears that it's over too.
func _late_comer() -> void:
	await _hero_on("2014")
	Play.concentrate(me, "Web")
	net._conc_watch()
	await _cast_empty("Web", "2014")
	net.peers = {3: {"tcp": null, "out": [], "device": "dev3", "name": "Lyra", "char": "Lyra", "state": "in"}}
	ok("Lyra joins after the Web: she'll hear when it ends", net._held_devs("Web") == ["dev3"] and net._held_devs("Bless").is_empty(), net._held_devs("Web"))
	Play.end_concentration(me)
	net._conc_watch()
	var told: String = "".join(net.peers[3].out.map(func(b): return b.get_string_from_utf8()))
	ok("…and does", told.contains("\"buff_end\"") and told.contains("\"Web\""), told.left(400))
	net.peers = {}
	await _player_done()
