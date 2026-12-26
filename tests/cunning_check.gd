# 2024's Cunning Strike, Improved Cunning Strike, Devious Strikes and the Thief's Stealth Attack (core/cunning.gd,
# ui/cunning.gd; the user's pick A, 2026-12-25): what a rogue may add and for how many dice, the card, what goes to the
# DM's device and what it does there, Withdraw's walk, and when each ends. With tests/channel_check.gd's table and
# helpers. Through tests/all.sh (cunning): it needs its own settings. -- OUT_DIR
extends "res://tests/channel_check.gd"

const Cunning := preload("res://core/cunning.gd")
const AfterHit := preload("res://core/after_hit.gd")
const Reminders := preload("res://core/reminders.gd")
const RP := preload("res://ui/roll_pad.gd")
const ALL := 72
const KIT := {"id": "pk", "name": "Poisoner's Kit", "quantity": 1}

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	out = args[0] if args.size() else "/tmp"
	_who_can()
	_until()
	await _dm_card()
	await _player_side()
	if ran != ALL:
		print("FAIL %d checks ran, not %d: one crashed on the way (or ALL is old)" % [ran, ALL])
		failed += 1
	print("cunning: %d failed" % failed)
	quit(1 if failed else 0)

static func rogue(lv := 5, year := "2024", items := [KIT], more := []) -> Dictionary:
	var names: Array = ["Sneak Attack"] + (["Cunning Strike"] if lv >= 5 and year == "2024" else []) + (["Improved Cunning Strike"] if lv >= 11 else []) + (["Devious Strikes"] if lv >= 14 else []) + more
	return hero("Rogue", lv, [weapon("Rapier", "1d8", "Piercing", ["Finesse"])] + items, year, {"features": names.map(func(n): return {"name": n, "kind": "class"}),
		"abilities": {"str": {"base": 10}, "dex": {"base": 18}, "con": {"base": 12}, "wis": {"base": 12}}})

static func _ps(l: Array) -> Array:
	return l.map(func(o): return str(o.p))

# ---------- what they may add ----------

func _who_can() -> void:
	var r := rogue()
	var o := Cunning.options(r)
	ok("level 5: Poison, Trip and Withdraw, 1d6 each, one at a time", _ps(o) == ["Poison", "Trip", "Withdraw"] and o.all(func(x): return x.cost == 1 and x.no == "") and Cunning.most(r) == 1, o)
	ok("DC 8 + 4 + 3; a CON and a DEX save; half your Speed", o[0].dc == 15 and o[0].save == "con" and o[1].save == "dex" and o[2].ft == 15, o)
	ok("not in 2014, nor before level 5", not Cunning.on(rogue(5, "2014")) and not Cunning.on(rogue(4)) and Cunning.options(rogue(4)).is_empty())
	ok("no Poisoner's Kit, or none left: no Poison, and why", Cunning.options(rogue(5, "2024", []))[0].no.contains("Poisoner's Kit") and Cunning.options(rogue(5, "2024", [KIT.merged({"quantity": 0}, true)]))[0].no != "")
	ok("a Huge one: no Trip; not your turn: no Withdraw", Cunning.options(r, {"big": true})[1].no != "" and Cunning.options(r, {"off": true})[2].no != "")
	ok("Steady Aim, Speed 0 this turn: no Withdraw, and why", Cunning.options(r, {"still": true})[2].no == "You can't move, so no Withdraw.")
	var held := rogue()
	Play.set_condition(held, "Grappled", true)
	ok("…Grappled, the same", Cunning.options(held)[2].no == "You can't move, so no Withdraw.", Cunning.options(held)[2])
	ok("level 11: two at once", Cunning.most(rogue(11)) == 2)
	o = Cunning.options(rogue(14))
	ok("level 14: Daze 2d6, Knock Out 6d6, Obscure 3d6 too", _ps(o) == ["Poison", "Trip", "Withdraw", "Dazed", "Knock", "Obscure"] and o.slice(3).map(func(x): return x.cost) == [2, 6, 3] and o.slice(3).map(func(x): return x.save) == ["con", "con", "dex"], o)
	ok("a level 9 Thief: Stealth Attack", _ps(Cunning.options(rogue(9, "2024", [KIT], ["Supreme Sneak"]))) == ["Poison", "Trip", "Withdraw", "Stealth"])
	ok("the dice: less what's given up, twice as many on a critical hit", Cunning.dice(3 - Cunning.cost([o[1]])) == "2d6" and Cunning.dice(2, true) == "4d6" and Cunning.dice(0) == "")
	ok("in words", Cunning.does(o[1]) == "Trip: a DEX save against your DC 17, or it falls Prone. Large or smaller." and Cunning.line(o[1]) == "Trip: DEX save DC 17 or Prone", Cunning.does(o[1]))
	var c := AfterHit.clean({"on": "", "do": [{"p": "Trip", "dc": 15, "y24": true}, {"p": "Knock", "dc": 15, "y24": true}, {"p": "Withdraw", "dc": 15}]})
	ok("from a message: Knock Out first (then its DEX save fails), and only what has a save", _ps(c["do"]) == ["Knock", "Trip"], c)

# ---------- when they end ----------

func _until() -> void:
	var f := fight3()
	Fight.mast_put(f, "g1", {"p": "Dazed", "by": "eri", "uid": "z", "till": "own"})
	Fight.next(f)
	ok("Dazed through its own next turn", str(f.cur) == "g1" and Fight.mast_by(Fight.entry(f, "g1"), "Dazed") == ["Eri"])
	Fight.next(f)
	ok("…gone as that ends", not Fight.entry(f, "g1").has("mast"))
	f = fight3()
	f.cur = "g1"  # hit by an opportunity attack on its own turn
	Fight.mast_put(f, "g1", {"p": "Dazed", "by": "eri", "uid": "z", "till": "own"})
	for i in 4:
		Fight.next(f)
	ok("…on its own turn: the next one counts, not this one", str(f.cur) == "g1" and Fight.mast_by(Fight.entry(f, "g1"), "Dazed").size() == 1)
	Fight.next(f)
	ok("…and then it's over", not Fight.entry(f, "g1").has("mast"))

# ---------- the DM's device ----------

var _n := 0

func _dm_card() -> void:
	var net = Net.get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.save_cb = func(): pass
	var th: Dictionary = Themes.get_theme("obsidian")
	var big := tok("og", "Ogre", "ogre", 11, 10, {"hp": 90, "hp_max": 90, "ac": 11})
	_dm_table(net, [big])
	net.sheets["dev1"] = rogue(14)
	var e := func() -> Dictionary: return Fight.entry(net.fight, "og")
	var hit := func(todo: Array, dc := 30, dmg := 7, cur := "eri") -> Dictionary:
		_cards_gone()
		_dm_table(net, [big])
		net.fight.cur = cur
		big.merge({"hp": 90}, true)
		_n += 1
		HitCard.player_attack(self, th, {"who": "Eri", "dev": "dev1", "to_id": "og", "nofx": true, "attack": "Sneak Attack", "dmg": dmg, "type": "piercing", "log": "sn%d" % _n,
			"after": {"on": "", "do": todo.map(func(p): return {"p": p, "dc": dc, "y24": true})}}, net)
		return _hits()[0]
	var pick := func(s: Dictionary, k: int): HitCard._dm_apply(self, th, net, s, root.get_node("HitCards/Box").get_child(-1), k)
	var s: Dictionary = hit.call(["Poison"])
	var c: Dictionary = Fight._cond_of(e.call(), "Poisoned")
	ok("Poison: the damage, then the save; Poisoned for a minute, and what it saves again", int(big.hp) == 83 and int(c.get("left", 0)) == 10 and c.get("again") == "CON save, DC 30" and s.after["do"][0].res == "Poisoned", [big.hp, c, s.after])
	ok("…in History under the id it came with, for its player", str(net.log_entry("sn%d" % _n).get("after", "")) == "poisoned for a minute", net.log_entry("sn%d" % _n))
	await _frames()
	ok("…the card says it saves again", _label_with("It saves again as each of its turns ends") != null and _label("Poisoned") != null)
	var said: Array = Reminders.of(net, e.call())
	ok("…and its turn does", said.size() == 1 and said[0].short == "Poisoned: attacks at disadvantage. CON save, DC 30 as the turn ends" and str(said[0].long).contains("ends it"), said)
	ok("…History knows which took hold", net.log_entry("sn%d" % _n).get("after_on") == ["Poison"], net.log_entry("sn%d" % _n))
	tap(_name("After_Poison"))
	ok("…and that it didn't after all", net.log_entry("sn%d" % _n).get("after_on") == [], net.log_entry("sn%d" % _n))
	ok("the DM's tap: it saved", conds(net, "og").is_empty() and s.after["do"][0].res == "Not poisoned")
	s = hit.call(["Poison"], 1)
	ok("a save made: nothing", conds(net, "og").is_empty() and str(net.log_entry("sn%d" % _n).after) == "it isn't poisoned")
	s = hit.call(["Trip"])
	ok("Trip: Prone", conds(net, "og") == ["Prone"] and str(s.after["do"][0].line).begins_with("Trip: DEX save, "), s.after)
	pick.call(s, 1)
	ok("the DM's Undo: up again, the damage back", conds(net, "og").is_empty() and int(big.hp) == 90)
	big["size"] = "Huge"
	s = hit.call(["Trip"])
	ok("a Huge one: too big, nothing to roll", conds(net, "og").is_empty() and s.after["do"][0].line == "Trip: it's too big (Large or smaller)" and not s.after["do"][0].has("d"), s.after)
	big.erase("size")
	s = hit.call(["Dazed"])
	ok("Daze: kept until its own next turn ends, with a word in the turn order", e.call().mast[0].p == "Dazed" and e.call().mast[0].till == "own" and Fight.mast_word(e.call().mast[0]) == "Dazed by Eri" and Fight.mast_why(e.call().mast[0]) != "", e.call())
	said = Reminders.of(net, e.call())
	ok("…its turn says one of the three", said.size() == 1 and str(said[0].short).begins_with("Dazed: move, or an action"), said)
	s = hit.call(["Obscure"], 30, 0)  # (no damage: that takes the players, not connected here, out of the fight)
	ok("Obscure: Blinded, through its next turn", conds(net, "og") == ["Blinded"] and int(Fight._cond_of(e.call(), "Blinded").left) == 1, e.call())
	s = hit.call(["Obscure"], 30, 7, "og")
	ok("…on its own turn: through the one after", int(Fight._cond_of(e.call(), "Blinded").left) == 2)
	s = hit.call(["Knock", "Trip"], 30, 0)
	var two: Array = s.after["do"]
	c = Fight._cond_of(e.call(), "Unconscious")
	ok("Knock Out, with no dice left to roll: Unconscious for a minute, or until any damage", int(big.hp) == 90 and int(c.get("left", 0)) == 10 and c.get("wake", false) and two[0].res == "Unconscious", [c, two])
	ok("…and out cold it can't save against the Trip", "Prone" in conds(net, "og") and two[1].line == "Trip: DEX save, it fails: out cold" and not two[1].has("d"), two)
	said = Reminders.of(net, e.call())
	ok("…its turn says so", said.size() == 1 and said[0].short == "Knocked out: its turn is lost. CON save, DC 30 as it ends", said)
	net.hurt_token("og", 5, "Longsword (Holt)", "slashing", "x1")
	ok("somebody hits it: awake, still Prone", conds(net, "og") == ["Prone"] and int(big.hp) == 85, [conds(net, "og"), big.hp])
	net.hurt_token("og", -5, "Longsword (Holt)", "slashing", "x1")
	c = Fight._cond_of(e.call(), "Unconscious")
	ok("…that hit taken back: out again, with its save", c.get("wake", false) and c.get("again") == "CON save, DC 30", c)
	s = hit.call(["Knock"], 30, 7)
	ok("Knock Out after its own damage: that doesn't wake it", "Unconscious" in conds(net, "og") and int(big.hp) == 83, conds(net, "og"))
	# The DM changes that same hit's damage ("A magic weapon"): not a new hurt.
	s.options.append({"t": "14", "k": 14, "on": true})
	pick.call(s, s.options.size() - 1)
	ok("…its damage counted again, 14 for 7: still out", "Unconscious" in conds(net, "og") and int(big.hp) == 76 and s.after["do"][0].res == "Unconscious", [conds(net, "og"), big.hp])
	net.hurt_token("og", 5, "Longsword (Holt)", "slashing", "x2")
	ok("…another hit wakes it", not "Unconscious" in conds(net, "og"), conds(net, "og"))
	# The rapier's own hit, from before the Knock Out: counted again, it doesn't wake it either.
	s = hit.call([], 30, 7)
	net.fight_op({"op": "cond", "id": "og", "n": "Unconscious", "on": true, "left": 10, "wake": true, "uid": "sn999k"})
	s.options.append({"t": "14", "k": 14, "on": true})
	pick.call(s, s.options.size() - 1)
	ok("a hit from before it, counted again: still out", "Unconscious" in conds(net, "og") and int(big.hp) == 76, [conds(net, "og"), big.hp])
	s = hit.call(["Poison", "Trip"], 30, 500)
	ok("the dice drop it: nothing more is put on", conds(net, "og").filter(func(x): return x in ["Poisoned", "Prone"]).is_empty() and int(big.hp) == 0, conds(net, "og"))
	big.merge({"art": "skeleton", "name": "Skeleton"}, true)
	s = hit.call(["Poison"])
	ok("one that can't be poisoned: said, nothing to roll", conds(net, "og").is_empty() and s.after["do"][0].line == "Poison: it can't be poisoned", s.after)
	_cards_gone()
	await _frames()

# ---------- the player's side ----------

func _player_side() -> void:
	var net = Net.get_net(self)
	var me := rogue()
	table_of(net, me)
	me.maps[0].tokens.append({"id": "holt", "name": "Holt", "owner": "dev2", "c": 7, "r": 4})
	net.lock_off = true
	var sh = load("res://ui/sheet.gd").new().setup(me)
	root.add_child(sh)
	await _frames()
	var a := atk(me, "Rapier")
	var tu: Dictionary = net.my_turn()
	var swing := func() -> Dictionary:
		for i in 60:  # (a natural 1 sends nothing; a 20 doubles the dice, looked at on its own below)
			sent(net)
			sh._sneak_wait.clear()
			await sh.rail_attack(a)
			var got := attacks_in(sent(net))
			if got.size() and not got[0].crit:
				return got[0]
		return {}
	var said := func(id: String, more := {}):
		net._log_merge({"id": id, "k": "hit", "from": "Rapier (Eri)", "to": "Goblin", "to_id": "g1", "by_dev": net.device_id(), "miss": false, "down": false, "undone": false, "taken": 6}.merged(more, true))
		net.combat_changed.emit()
		await _frames(12)
	var r: Dictionary = await swing.call()
	ok("the swing goes without Sneak Attack's dice, and says they're to come", int(r.dmg) <= 12 and str(r.rolls).contains("Sneak Attack: 3d6 once it hits (Holt is beside it)") and sh._sneak_wait.size() == 1 and _name("Cunning") == null, r)
	await said.call("h1", {"miss": true})
	ok("a miss: nothing asked", _name("Cunning") == null and sh._sneak_wait.is_empty())
	await said.call("h1")
	ok("…the DM calls it a hit after all: the card, all the dice on it", _name("Cunning") != null and _label("Rapier hits") != null and _label("Roll 3d6") != null and _label("GIVE UP 1D6 FOR ONE OF THESE") != null and _name("Roll") == null)
	tap(_name("Do_Poison"))
	await _frames()
	tap(_name("Do_Trip"))
	await _frames()
	ok("one at a time; the dice count down before they're rolled", _label("Roll 2d6") != null and _label("All 3d6") != null and (_name("Dice") as Label).text == "2d6" and (_name("Said") as Label).text == "Trip: a DEX save against your DC 15, or it falls Prone. Large or smaller.", (_name("Said") as Label).text)
	tap(_name("Roll"))
	await _frames(12)
	var got := attacks_in(sent(net))
	ok("2d6 of the rapier's piercing, at the one it hit, with the Trip", got.size() == 1 and got[0].attack == "Sneak Attack" and int(got[0].dmg) >= 2 and int(got[0].dmg) <= 12 and got[0].type == "piercing" and str(got[0].to_id) == "g1" and got[0].after["do"] == [{"p": "Trip", "dc": 15.0, "y24": true}] and str(got[0].log) != "" and got[0].has("wm"), got)
	ok("…its words in the rolls, for any DM's app", str(got[0].rolls).contains("Sneak Attack: 2d6") and str(got[0].rolls).contains("Trip: DEX save DC 15 or Prone"), got[0].rolls)
	net._log_merge({"id": str(got[0].log), "after": "it falls prone"})
	net.combat_changed.emit()
	await _frames(6)
	ok("what came of it is said here", _label_with("it falls prone") != null and sh._after_told.is_empty())
	r = await swing.call()
	ok("used this turn: the next swing says so, and waits for nothing", str(r.rolls).contains("No Sneak Attack: used this turn already") and sh._sneak_wait.is_empty(), r.rolls)
	# Two swings before the DM has said anything (an off-hand attack too): the first hit has it.
	net.fight.round = 3
	sh._sneak_wait.clear()
	await swing.call()
	var first: Dictionary = sh._sneak_wait[0]
	await swing.call()
	sh._sneak_wait.push_front(first)
	await said.call("h3", {"miss": true})
	await said.call("h4")
	ok("two swings, the first a miss: asked once, for the second", root.find_children("Cunning", "", true, false).size() == 1 and sh._sneak_wait.is_empty(), sh._sneak_wait)
	tap(_name("All"))
	await _frames(12)
	got = attacks_in(sent(net))
	ok("All 3d6: only damage", got.size() == 1 and int(got[0].dmg) >= 3 and not got[0].has("after"), got)
	# Withdraw.
	net.fight.round = 4
	tu["moved"] = 10
	await swing.call()
	await said.call("h5")
	tap(_name("Do_Withdraw"))
	await _frames()
	tap(_name("Roll"))
	await _frames(12)
	got = attacks_in(sent(net))
	ok("Withdraw: 2d6, and 15 ft to walk with no opportunity attacks", got.size() == 1 and not got[0].has("after") and str(got[0].rolls).contains("Withdraw: up to 15 ft") and net.free_walk_ft() == 15 and _label_with("Withdraw: up to 15 ft with no opportunity attacks") != null, [got, net.my_turn()])
	# The swing drops it on its own: Withdraw still, with another foe near.
	net.my_turn().erase("free_ft")
	net.fight.round = 5
	await swing.call()
	await said.call("h6", {"down": true})
	ok("the swing dropped it: only Withdraw is asked", _name("Cunning") == null and _label("Withdraw · up to 15 ft") != null)
	tap(_up(_label("Withdraw · up to 15 ft")))
	await _frames(12)
	ok("…taken: no dice, the feet", attacks_in(sent(net)).is_empty() and net.free_walk_ft() == 15)
	net.fight.round = 6
	for id in ["g2", "g3"]:
		net.table_token(id)["hp"] = 0
	await swing.call()
	await said.call("h7", {"down": true})
	ok("…nobody else near: nothing asked", _label("Withdraw · up to 15 ft") == null and sh._asks.is_empty())
	# A critical hit, and a phone turned with the card up.
	net.fight.round = 7
	sh._sneak_wait.clear()
	await sh._sneak_roll(a, true, "adv", {"lines": [], "add": 0, "maybe": 0, "parts": []}, net, net.my_target())
	await said.call("h8")
	ok("a critical hit: 6d6", _label("Roll 6d6") != null)
	tap(_name("Do_Trip"))
	await _frames()
	ok("…4d6 with one given up", _label("Roll 4d6") != null)
	var was = sh
	sh = load("res://ui/sheet.gd").new().setup(me)
	root.add_child(sh)
	was.queue_free()
	await _frames(12)
	ok("a phone turned with it up: asked again on the new sheet", root.find_children("Cunning", "", true, false).size() == 1 and sh._asks.size() == 1, sh._asks.size())
	tap(_name("All"))
	await _frames(12)
	got = attacks_in(sent(net))
	ok("…and its 6d6 go", got.size() == 1 and int(got[0].dmg) >= 6, got)
	# Your own dice, two swings that both hit: the second isn't asked while the first one's dice are typed.
	net.fight.round = 9
	sh._sneak_wait.clear()
	for i in 2:
		await sh._sneak_roll(a, false, "adv", {"lines": [], "add": 0, "maybe": 0, "parts": []}, net, net.my_target())
	RP.set_real_dice(true)
	await said.call("h8a")
	await said.call("h8b")
	tap(_name("All"))
	await _frames(12)
	var pads: Array = root.get_children().filter(func(x): return x.get_script() == RP)
	ok("your own dice, two swings that hit: the pad, and no second card over it", pads.size() == 1 and _name("Cunning") == null, [pads.size(), sh._asks.size()])
	for x in pads:
		x._finish({"n": 9, "total": 9})
	await _frames(12)
	RP.set_real_dice(false)
	got = attacks_in(sent(net))
	ok("…one Sneak Attack a turn", got.size() == 1 and int(got[0].dmg) == 9 and _name("Cunning") == null and sh._asks.is_empty(), [got, sh._asks.size()])
	# One the app can't tell: a to-hit not rolled in the app, and nobody beside it.
	net.fight.round = 8
	net.table_token("holt")["c"] = 15
	await sh._sneak_roll(a, false, "?", {"lines": [], "add": 0, "maybe": 0, "parts": []}, net, net.my_target())
	await said.call("h9")
	ok("not sure it counts: the card says when, and has No Sneak Attack", _label("if you had advantage") != null and _name("None") != null)
	tap(_name("None"))
	await _frames(12)
	ok("…nothing sent, nothing used", attacks_in(sent(net)).is_empty() and sh._sneak_used(sh._any_turn_key(net), net) == "")
	# An opportunity attack, on somebody else's turn.
	net.fight.cur = "g2"
	net.table_token("holt")["c"] = 7
	await sh._sneak_roll(a, false, "", {"lines": [], "add": 0, "maybe": 0, "parts": []}, net, net.my_target())
	await said.call("h10")
	ok("on another's turn: Sneak Attack counts anew, Withdraw can't", _name("Cunning") != null and _label_with("Withdraw is for your own turn here") != null)
	tap(_name("All"))
	await _frames(12)
	sent(net)
	# No table: at once.
	net.role = ""
	net.fight = {}
	var rr := {}
	var roll := func(): rr["r"] = await sh._rider_roll(a, false, "adv")
	roll.call()
	await _frames(12)
	ok("no table: asked before the dice, if it hits", _label("Rapier: if it hits") != null)
	tap(_name("Do_Trip"))
	await _frames()
	tap(_name("Roll"))
	await _frames(12)
	ok("…2d6 in with the damage, and the save told", rr.has("r") and str(rr.r.lines).contains("Sneak Attack: 2d6") and str(rr.r.lines).contains("Trip: DEX save DC 15 or Prone") and int(rr.r.add) >= 2, rr)
	# Level 14: prices, two at once, and what's left can't pay for.
	sh.queue_free()
	var old := rogue(14)
	sh = load("res://ui/sheet.gd").new().setup(old)
	root.add_child(sh)
	await _frames()
	rr.clear()
	roll = func(): rr["r"] = await sh._rider_roll(atk(old, "Rapier"), false, "adv")
	roll.call()
	await _frames(12)
	for p in ["Do_Trip", "Do_Dazed"]:
		tap(_name(p))
		await _frames()
	ok("level 14: 7d6, less 1 and 2", _label("Roll 4d6") != null and _label("Daze · 2") != null and _label_with("UP TO TWO") != null, _labels(root).map(func(l): return l.text).slice(-16))
	tap(_name("Do_Knock"))
	await _frames()
	ok("Knock Out in place of the oldest would cost 8: not taken", _label("Roll 4d6") != null)
	tap(_name("Do_Dazed"))
	await _frames()
	tap(_name("Do_Knock"))
	await _frames()
	ok("…with the Trip: 7, and no dice left to roll", _label("No dice, just that") != null)
	tap(_name("Roll"))
	await _frames(12)
	ok("…said, with no damage", rr.has("r") and int(rr.r.add) == 0 and str(rr.r.lines).contains("Knock Out: CON save DC 17 or Unconscious"), rr)
	sh.queue_free()
	await _frames()
