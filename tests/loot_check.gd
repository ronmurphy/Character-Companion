# The loot claim after a fight (core/loot.gd, core/table_net.gd, ui/reward_card.gd, ui/loot_strip.gd,
# ui/rewards_log.gd; the user's pick, 2026-12-12: D of mockups/shots/app/loot-claim-D.png).
#   unit: what creatures carry (a 2024 Gear line; a 2014 stat block's armour and weapon attacks), the pool
#     (stacked, where it came from, 1 common drop per 3 beaten and 1 uncommon per 6), the claim's
#     turns (1 claim on your own turn only, the order turning round, Pass, a full round of passes
#     ends it, everything claimed ends it, the DM's Skip and End).
#   host (the DM) + guest (Old Snag; Eri is in the fight but not connected):
#     Give out starts the claim; Old Snag's card: Your turn, the items with "not trained" where it
#     applies; Claim → the Scimitar on the sheet, Eri's turn; a player's Skip or End does nothing;
#     Close → the strip; the DM skips Eri; round 2, Eri first: the DM's list says when she'll be
#     skipped for being away (her screen off: 3 minutes; dropped off: 1; shortened here), then she
#     is → Old Snag's turn: the card comes back by itself;
#     Pass → a round with no claims: over; the card says what they took; the DM's record has it all
#     (what was left); Take back → the Scimitar comes off the sheet.
#   godot --headless --path app -s res://tests/loot_check.gd -- unit
#   (host and guest: as tests/rewards_check.gd, CC_TABLE_PORTS=890)
extends SceneTree

const Net := preload("res://core/table_net.gd")
const Rewards := preload("res://core/rewards.gd")
const Loot := preload("res://core/loot.gd")
const Monsters := preload("res://core/monsters.gd")
const SRD := preload("res://core/srd_items.gd")
const Card := preload("res://ui/reward_card.gd")
const Strip := preload("res://ui/loot_strip.gd")

var _fails := 0

func _initialize() -> void:
	_run.call_deferred()

func ok(what: String, good: bool, got = "") -> void:
	print(("PASS " if good else "FAIL ") + what + ("" if good else "  got: " + str(got)))
	if not good:
		_fails += 1

func _wait(cond: Callable, ms: int) -> bool:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < ms:
		if cond.call():
			return true
		await process_frame
	return cond.call()

func _tap(c: Control) -> void:
	if c == null:
		return
	for down in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = down
		ev.global_position = c.get_global_rect().get_center()
		c.gui_input.emit(ev)

func _labels(n: Node) -> Array:
	return n.find_children("*", "Label", true, false).map(func(x): return x.text) if n != null else []

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args[0] == "unit":
		_unit()
	else:
		if OS.get_environment("CC_TABLE_PORTS") == "":
			print("FAIL set CC_TABLE_PORTS=890, so this test can't join a real table")
			quit(1)
			return
		root.size = Vector2i(1200, 800)
		var net = Net.get_net(self)
		if args[0] == "host":
			await _host(net, args[1])
		else:
			await _guest(net)
	quit(1 if _fails else 0)

func _names(list: Array) -> Array:
	return list.map(func(g): return [g.name, g.qty])

func _unit() -> void:
	ok("a 2024 Goblin Warrior carries its Gear line", _names(Loot.gear_of(Monsters.stats("goblin-warrior", "2024"))) == [["Leather Armor", 1], ["Scimitar", 1], ["Shield", 1], ["Shortbow", 1]],
		Loot.gear_of(Monsters.stats("goblin-warrior", "2024")))
	ok("\"Light Hammers (3)\" is 3 Light Hammers", _names(Loot.gear_of({"gear": "Hide Armor, Light Hammers (3)"})) == [["Hide Armor", 1], ["Light Hammer", 3]],
		Loot.gear_of({"gear": "Hide Armor, Light Hammers (3)"}))
	ok("a 2014 Goblin: the armour behind its AC, then its weapon attacks", _names(Loot.gear_of(Monsters.stats("goblin", "2014"))) == [["Leather Armor", 1], ["Shield", 1], ["Scimitar", 1], ["Shortbow", 1]], Loot.gear_of(Monsters.stats("goblin", "2014")))
	ok("a 2014 Hobgoblin: Chain Mail and a Shield, a Longsword and a Longbow", _names(Loot.gear_of(Monsters.stats("hobgoblin", "2014"))) == [["Chain Mail", 1], ["Shield", 1], ["Longsword", 1], ["Longbow", 1]], Loot.gear_of(Monsters.stats("hobgoblin", "2014")))
	var arm14 := []
	for k in Monsters.all("2014"):
		for n in Monsters.stats(k, "2014").get("armor", []):
			if SRD.find(str(n), "2014").is_empty() or Loot.art_of(str(n)) == "":
				arm14.append("%s: %s" % [k, n])
	ok("every 2014 monster's armour is an SRD armour with its picture", arm14.is_empty(), arm14)
	var nopic := {}
	for y in ["2014", "2024"]:
		for k in Monsters.all(y):
			for gi in Loot.gear_of(Monsters.stats(k, y)):
				if Loot.art_of(str(gi.name)) == "":
					nopic[str(gi.name)] = "%s %s" % [y, k]
	ok("everything a monster carries has its picture (sheets 1–8)", nopic.is_empty(), nopic)
	var big := Loot.build({"foes": [{"id": "o1", "name": "Ogre", "art": "ogre", "on": true}, {"id": "g1", "name": "Goblin 1", "art": "goblin", "on": true}]})
	var ogre: Array = big.filter(func(e): return e.kind == "gear" and str(e.src).begins_with("Ogre"))
	var gob: Array = big.filter(func(e): return e.kind == "gear" and str(e.src) == "Goblin")
	var ogre_ok := ogre.all(func(e): return not e.on and e.size == "Large" and e.src == "Ogre · Large-sized" and str(e.k).ends_with("-large"))
	ok("a Large Ogre's gear: its own rows, unticked, \"Ogre · Large-sized\"; the Goblin's ticked as before", not ogre.is_empty() and ogre_ok
		and not gob.is_empty() and gob.all(func(e): return e.on and e.size == ""), big)
	for e in ogre:
		e.on = true
	ok("…and it goes into the claim with its size, when the DM ticks it", Loot.in_claim(ogre).size() == ogre.size() and Loot.in_claim(ogre).all(func(x): return x.size == "Large"))
	ok("a wolf carries nothing", Loot.gear_of(Monsters.stats("wolf", "2014")).is_empty() and Loot.gear_of(Monsters.stats("wolf", "2024")).is_empty())
	ok("picture names: Arrows (20) → arrows, Thieves' Tools → thieves-tools; Half Plate Armor and Spellbook have one, an Abacus none", Loot.slug("Arrows (20)") == "arrows" and Loot.slug("Thieves' Tools") == "thieves-tools"
		and Loot.art_of("Half Plate Armor") == "half-plate-armor" and Loot.art_of("Abacus") == "" and Loot.art_of("Spellbook") == "spellbook", [Loot.slug("Arrows (20)"), Loot.slug("Thieves' Tools")])
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var r := {"foes": [{"name": "Goblin Warrior 1", "art": "goblin-warrior", "on": true}, {"name": "Goblin Warrior 2", "art": "goblin-warrior", "on": true},
		{"name": "Hobgoblin Warrior", "art": "hobgoblin-warrior", "on": true}, {"name": "Wolf", "art": "wolf", "on": true}, {"name": "Orc", "art": "orc", "on": false}]}
	var pool := Loot.build(r, rng)
	var by := {}
	for e in pool:
		by[str(e.name)] = e
	ok("stacked: 3 Shields from 2 Goblin Warriors and the Hobgoblin; who carried them", by.has("Shield") and int(by.Shield.qty) == 3 and int(by.Shield.of) == 3
		and str(by.Shield.src) == "Goblin Warrior, Hobgoblin Warrior", by.get("Shield"))
	ok("the Hobgoblin's Half Plate Armor, Longsword and Longbow; nothing from the Orc that got away", by.has("Half Plate Armor") and by.has("Longsword") and by.has("Longbow") and not by.has("Greataxe"), by.keys())
	var drops := pool.filter(func(e): return e.kind == "drop")
	ok("4 beaten: 1 random common drop, no uncommon", drops.size() == 1 and drops[0].tier == "common" and drops[0].src == "random common drop", drops)
	ok("6 beaten: 2 common and 1 uncommon", Loot.drops_for(6) == {"common": 2, "uncommon": 1} and Loot.drops_for(2) == {"common": 0, "uncommon": 0})
	var was := str(drops[0].name)
	ok("Roll another: a different drop", Loot.reroll(pool, str(drops[0].k), rng) and str(pool.filter(func(e): return e.kind == "drop")[0].name) != was)
	# The DM ticks the Orc after all (it surrendered): its gear joins; the DM's ticks stay; 5 beaten: still 1 drop.
	by.Longbow.on = false
	r["pool"] = pool
	r.foes[4].on = true
	var p2 := Loot.refresh(r, rng)
	var by2 := {}
	for e in p2:
		by2[str(e.name)] = e
	ok("a creature ticked later: its gear joins the claim, the DM's unticks stay, the drop stays", by2.has("Greataxe") and by2.Longbow.on == false
		and p2.filter(func(e): return e.kind == "drop").size() == 1 and p2.filter(func(e): return e.kind == "drop")[0].name == pool.filter(func(e): return e.kind == "drop")[0].name, by2.keys())
	r.foes[0].on = false
	r.foes[1].on = false
	var p3 := Loot.refresh(r, rng)
	ok("two untick: 3 beaten, their Shields go (1 left), still 1 drop", p3.filter(func(e): return e.name == "Shield")[0].of == 1 and p3.filter(func(e): return e.kind == "drop").size() == 1, p3)
	by.Shield.qty = 2
	Loot.add(pool, "2 Potion of Healing")
	var items := Loot.in_claim(pool)
	var claimed := {}
	for x in items:
		claimed[str(x.name)] = int(x.qty)
	ok("into the claim: as many as the DM left (2 of 3 Shields), nothing unticked, and what was added", claimed.get("Shield") == 2 and not claimed.has("Longbow") and claimed.get("Potion of Healing") == 2, claimed)
	ok("a 2024 character gets a drop's 2024 name", Loot.name_in({"name": "Potion of Greater Healing", "y14": "Potion of Greater Healing", "y24": "Potion of Healing"}, "2024") == "Potion of Healing"
		and Loot.name_in({"name": "Shield", "y14": "", "y24": ""}, "2014") == "Shield")
	# The turns.
	var order := [{"dev": "a", "name": "Ann"}, {"dev": "b", "name": "Bo"}, {"dev": "c", "name": "Cy"}]
	var c := Loot.start("r1", order, [{"k": "ls", "name": "Longsword", "qty": 1}, {"k": "sh", "name": "Shield", "qty": 2}], 1.0)
	ok("it starts on: Ann first", c.on and Loot.cur(c) == "a" and Loot.next_up(c) == "b" and c.log[0].text == "The claim started: Ann first." and not Loot.again(c), c)
	ok("not your turn: no claim", Loot.claim(c, "b", "ls", "Longsword", 2.0).is_empty() and int(Loot.item(c, "ls").qty) == 1)
	var tk := Loot.claim(c, "a", "ls", "Longsword", 2.0)
	ok("Ann claims the Longsword: 1 claim, then Bo's turn", not tk.is_empty() and tk.item == "Longsword" and int(Loot.item(c, "ls").qty) == 0 and Loot.cur(c) == "b", c)
	ok("Bo passes (not this round): Cy's turn", Loot.pass_turn(c, "b", false, 3.0) and Loot.cur(c) == "c" and c.log[-1].text == "Bo passed.")
	Loot.claim(c, "c", "sh", "Shield", 4.0)
	ok("round 2 turns round: Cy first, then Bo, then Ann", int(c.round) == 2 and Loot.round_order(c) == ["c", "b", "a"] and Loot.cur(c) == "c" and c.log[-1].text == "Round 2: Cy first.", c)
	ok("Cy went last, so goes first: a second turn in a row, said so", Loot.again(c))
	ok("the DM skips Cy", Loot.pass_turn(c, "c", true, 5.0) and c.log[-1].text == "The DM skipped Cy." and Loot.cur(c) == "b" and not Loot.again(c))
	Loot.claim(c, "b", "sh", "Shield", 6.0)
	ok("everything claimed: over", not c.on and c.why == "Everything was claimed." and Loot.took(c, "b") == ["Shield"] and Loot.left_count(c) == 0, c)
	var c2 := Loot.start("r2", order, [{"k": "x", "name": "Rope", "qty": 1}], 1.0)
	Loot.pass_turn(c2, "a", false, 2.0)
	Loot.pass_turn(c2, "b", false, 2.0)
	ok("still on until the round is out", c2.on and Loot.cur(c2) == "c")
	Loot.pass_turn(c2, "c", true, 2.0)
	ok("a full round with no claims ends it", not c2.on and c2.why == "Everyone passed: the claim is over." and Loot.left_count(c2) == 1, c2)
	var c3 := Loot.start("r3", order, [{"k": "x", "name": "Rope", "qty": 1}], 1.0)
	Loot.end(c3, "The DM ended the claim.", 2.0)
	ok("the DM ends it", not c3.on and c3.log[-1].text == "The DM ended the claim." and Loot.cur(c3) == "")
	var c5 := Loot.start("r6", [{"dev": "a", "name": "Ann"}], [{"k": "x", "name": "Rope", "qty": 2}], 1.0)
	Loot.claim(c5, "a", "x", "Rope", 2.0)
	ok("one player alone: round 2 isn't called a turn \"again\"", int(c5.round) == 2 and Loot.cur(c5) == "a" and not Loot.again(c5), c5)
	ok("a claim with nothing, or nobody, doesn't start", not Loot.start("r4", order, [], 1.0).on and not Loot.start("r5", [], [{"k": "x", "name": "Rope", "qty": 1}], 1.0).on)
	var c4 := Loot.start("r6", order, [{"k": "p", "name": "Potion of Greater Healing", "y14": "Potion of Greater Healing", "y24": "Potion of Healing", "qty": 1}], 1.0)
	ok("claimed under the player's year's name; a name that isn't the item's falls back to its own", Loot.claim(c4, "a", "p", "Potion of Healing", 2.0).item == "Potion of Healing"
		and Loot.claim(Loot.start("r7", order, [{"k": "p", "name": "Rope", "qty": 1}], 1.0), "a", "p", "Vorpal Sword", 2.0).item == "Rope")

func _host(net, dir: String) -> void:
	var img := Image.create(64, 64, false, Image.FORMAT_RGB8)
	img.save_png(dir.path_join("m.png"))
	var rec := {"map": dir.path_join("m.png"), "grid": {"across": 8, "down": 8}, "tokens": [{"id": "p1", "name": "Old Snag", "owner": "bbbb", "c": 1, "r": 1}]}
	var dm := {"id": "dm", "kind": "dm", "identity": {"name": "Dungeon Master"}, "maps": [rec], "state": {}}
	print("host: ", net.host(dm, func(): pass))  # never saved
	net.shared_file = "m.png"
	var mv: Control = load("res://ui/map_view.gd").new().setup(dm, load("res://ui/themes.gd").get_theme("obsidian"))
	root.add_child(mv)
	var t0 := Time.get_ticks_msec()
	var step := 0
	var rid := ""
	var said := func(x: String) -> bool: return net.combat_log.any(func(e): return str(e.get("text", "")) == x)
	while Time.get_ticks_msec() - t0 < 90000 and step < 9:
		await process_frame
		for w in net.waiting():
			net.let_in(w.id, true)
		match step:
			0:
				if net.peers.values().any(func(pp): return str(pp.device) == "bbbb" and pp.state == "in"):
					step = 1
					var r: Dictionary = Rewards.from_fight({"id": "f1", "at": 0.0, "list": [{"id": "p1", "dev": "bbbb", "name": "Old Snag"}, {"id": "p2", "dev": "cccc", "name": "Eri"},
						{"id": "g1", "dev": "", "name": "Goblin Warrior 1", "art": "goblin-warrior"}, {"id": "g2", "dev": "", "name": "Goblin Warrior 2", "art": "goblin-warrior"}]}, [], [], Time.get_unix_time_from_system())
					for f in r.foes:
						f.on = true
					r["pool"] = Loot.build(r)
					for e in r.pool:
						e.on = str(e.name) in ["Scimitar", "Shield", "Shortbow"]
						e.qty = 1
					net.rewards().append(r)
					rid = str(r.id)
					load("res://ui/rewards_log.gd").toggle(mv)
					await process_frame
					var dr: Node = mv.get_node_or_null("RewardsLog")
					ok("the DM's drawer: LOOT CLAIM with its rows, and Give out says the claim starts", dr != null and "LOOT CLAIM" in _labels(dr) and dr.find_child("Pool_g-scimitar", true, false) != null
						and "Give out, then start the claim" in _labels(dr), _labels(dr))
					_tap(dr.find_child("Pool_g-leather-armor", true, false) if dr else null)  # ticked back on…
					await process_frame
					ok("a tap on a row ticks it", net.reward(rid).pool.filter(func(e): return e.name == "Leather Armor")[0].on == true)
					await process_frame
					_tap(mv.get_node("RewardsLog").find_child("Pool_g-leather-armor", true, false))  # …and off again
					await process_frame
					await process_frame
					ok("a second tap unticks it", net.reward(rid).pool.filter(func(e): return e.name == "Leather Armor")[0].on == false)
					_tap(mv.get_node("RewardsLog").find_child("GiveOut", true, false))
					await process_frame
					ok("Give out starts the claim: Old Snag first (initiative), Scimitar, Shield, Shortbow", net.claim.get("on", false) and Loot.cur(net.claim) == "bbbb"
						and net.claim.items.map(func(x): return x.name) == ["Scimitar", "Shield", "Shortbow"], net.claim)
					ok("the drawer stays open on the claim: whose turn, Skip, End looting", mv.get_node_or_null("RewardsLog") != null and mv.get_node("RewardsLog").find_child("ClaimSkip", true, false) != null
						and mv.get_node("RewardsLog").find_child("EndLooting", true, false) != null)
			1:
				if (net.claim.get("taken", []) as Array).size() == 1 and said.call("closed"):
					step = 2
					ok("Old Snag took the Scimitar; Eri's turn (a player's Skip and End did nothing)", net.claim.on and net.claim.taken[0].item == "Scimitar" and Loot.cur(net.claim) == "cccc", net.claim)
					ok("the DM's record keeps the claim", (net.reward(rid).get("claim", {}).get("taken", []) as Array).size() == 1)
					var labels := _labels(mv.get_node_or_null("RewardsLog"))
					ok("the drawer: Eri choosing now · away", labels.any(func(x): return str(x).begins_with("choosing now… · away")), labels)
					_tap(mv.get_node("RewardsLog").find_child("ClaimSkip", true, false))
					await process_frame
					ok("Skip: round 2 turns round, Eri first again", int(net.claim.round) == 2 and Loot.cur(net.claim) == "cccc", net.claim)
					net.claim_away_ms = 4000  # a minute at the table
					net.claim_asleep_ms = 30000  # 3 minutes
					net.away["cccc"] = {"char": "Eri", "name": "Eri's phone", "until": Time.get_ticks_msec() + 600000, "said": true}  # screen off
					step = 5
			5:
				var labels := _labels(mv.get_node_or_null("RewardsLog"))
				if labels.any(func(x): return str(x).begins_with("choosing now… · away: skipped at ") and str(x).ends_with(" if not back")):
					step = 6
					ok("the drawer says when Eri will be skipped for being away", Loot.cur(net.claim) == "cccc", labels)
					ok("her screen is off: the longer wait (3 minutes)", is_equal_approx(float(net.claim.get("away_s", 0)), 30.0), net.claim)
					net.away.erase("cccc")  # now she's dropped off: a minute from the start
			6:
				if Loot.cur(net.claim) == "bbbb":
					step = 2
					ok("away a minute: Eri is skipped by herself; Old Snag's turn", net.claim.log[-1].text == "Eri was away: skipped." and int(net.claim.round) == 2 and not net.claim.has("away_at"), net.claim)
			2:
				if not net.claim.get("on", true):
					step = 3
					ok("Old Snag passed after Eri was skipped: no claims that round, over", net.claim.why == "Everyone passed: the claim is over.", net.claim)
					var gt: String = load("res://ui/rewards_log.gd").given_text(net.reward(rid))
					ok("the Rewards list: what was taken, and what was left", gt.contains("Scimitar (Old Snag)") and gt.contains("left unclaimed: Shield, Shortbow"), gt)
			3:
				if said.call("over"):
					step = 4
					net.take_back_reward(rid)
			4:
				if said.call("done"):
					step = 9
	ok("the host saw every step", step == 9, step)

func _guest(net) -> void:
	var gch := {"id": "g1", "identity": {"name": "Old Snag", "xp": 6500}, "classes": [{"name": "Fighter", "level": 5}], "maps": [], "items": [],
		"modifiers": [{"type": "proficiency", "subType": "simple-weapons"}, {"type": "proficiency", "subType": "light-armor"}]}
	net.look(gch, func(): pass)
	ok("finds the table", await _wait(func(): return net.found.size() > 0, 8000), net.found)
	if net.found.is_empty():
		return
	var t: Dictionary = net.found.values()[0]
	net.join(t.ip, t.port)
	ok("let in", await _wait(func(): return net.status.begins_with("At "), 8000), net.status)
	ok("the Spoils card comes, with the claim: your turn", await _wait(func(): return Card.showing(self) != null and Card.showing(self).find_child("YourTurn", true, false) != null, 20000))
	var v: Control = Card.showing(self)
	var texts := _labels(v)
	ok("worded: 1 claim each, on your own turn only; Your turn: claim 1 item, or pass", "1 claim each, on your own turn only." in texts and "Your turn: claim 1 item, or pass." in texts, texts)
	var row := func(k: String) -> Node: return v.find_child("Item_" + k, true, false) if v else null
	ok("not trained in the Scimitar (martial) or the Shield; trained in the Shortbow (simple)", row.call("g-scimitar") != null and row.call("g-scimitar").find_child("NotTrained", true, false) != null
		and row.call("g-shield").find_child("NotTrained", true, false) != null and row.call("g-shortbow").find_child("NotTrained", true, false) == null)
	_tap(v.find_child("Claim_g-scimitar", true, false))
	ok("claimed: the Scimitar is on the sheet", await _wait(func(): return gch.items.any(func(i): return str(i.get("name", "")) == "Scimitar"), 8000), gch.items)
	ok("the card: Eri's turn, and who took what", await _wait(func(): return v.find_child("Waiting", true, false) != null, 3000)
		and "Eri's turn to claim." in _labels(v) and "Taken so far: Scimitar (Old Snag)" in _labels(v), _labels(v))
	net.claim_op({"op": "skip"})  # not the DM's: nothing
	net.claim_op({"op": "end"})
	_tap(v.find_child("OnMySheet", true, false))
	ok("Close: the card goes, the strip waits", await _wait(func(): return Card.showing(self) == null and Strip.showing(self) != null, 3000))
	ok("the strip: whose turn and what's left", "Loot claim · Eri's turn" in _labels(Strip.showing(self)) and "2 left · tap to look" in _labels(Strip.showing(self)), _labels(Strip.showing(self)))
	net.log_put({"k": "fight", "text": "closed"})
	ok("the DM skips Eri, then she's skipped for being away: the card comes back by itself on Old Snag's turn", await _wait(func(): return Card.showing(self) != null and Card.showing(self).find_child("YourTurn", true, false) != null, 25000))
	var v2: Control = Card.showing(self)
	ok("the claim alone (no XP this time)", v2 != null and v2.find_child("Xp", true, false) == null)
	_tap(v2.find_child("Pass", true, false) if v2 else null)
	ok("Pass: a round with no claims, the claim is over", await _wait(func(): return not net.claim.get("on", true), 8000), net.claim)
	await _wait(func(): return false, 300)
	ok("the card says what they took", "The claim is over. You took Scimitar: in your Gear." in _labels(Card.showing(self)), _labels(Card.showing(self)))
	ok("the strip has gone", Strip.showing(self) == null)
	_tap(Card.showing(self).find_child("OnMySheet", true, false) if Card.showing(self) else null)
	net.log_put({"k": "fight", "text": "over"})
	ok("Take back: the Scimitar comes off the sheet", await _wait(func(): return not gch.items.any(func(i): return str(i.get("name", "")) == "Scimitar"), 15000), gch.items)
	net.log_put({"k": "fight", "text": "done"})
	await _wait(func(): return false, 1000)
