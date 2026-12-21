# The turn lock and the DM's Freeze (core/table_net.gd act_block, _may_walk, set_frozen, the "more"
# fight op; the user's pick A, 2026-12-12: mockups/shots/app/turn-lock-options.jpg): in a fight a
# player acts on their own turn only, an Attack action has as many attacks as they have (Extra
# Attack, Action Surge, the DM's +1), one action spell, one bonus action; reactions stay open; the
# Freeze stops everything a player does; the DM is never stopped. The host refuses a move out of turn.
#   godot --headless --path app -s res://tests/turn_lock_check.gd   (all.sh: CC_TABLE_PORTS=900)
extends SceneTree

const Net := preload("res://core/table_net.gd")

var fails := 0

func ok(what: String, cond: bool, got = null) -> void:
	if cond:
		print("PASS ", what)
	else:
		fails += 1
		print("FAIL ", what, "  got: ", got)

func _initialize() -> void:
	var net = Net.get_net(self)
	var me: String = net.device_id()
	net.ch = {"id": "k1", "identity": {"name": "Kheldar"}, "classes": [{"name": "Fighter", "level": 5}], "features": [{"name": "Extra Attack"}, {"name": "Action Surge"}]}
	# A player at someone else's table.
	net.role = "guest"
	net._dm = "dmdev"
	ok("no fight: nothing locked", net.act_block("attack") == "" and net.act_block("move") == "")
	net.fight = {"on": true, "id": "f1", "round": 0, "cur": "", "list": [{"id": "p1", "name": "Kheldar", "dev": me}, {"id": "g1", "name": "Goblin", "dev": ""}]}
	ok("initiative still being rolled: wait", net.act_block("attack") == "Not yet: initiative first.", net.act_block("attack"))
	net.fight.round = 1
	net.fight.cur = "g1"
	ok("the Goblin's turn: not yours, by name", net.act_block("attack") == "Not your turn: Goblin is up." and net.act_block("move") == "Not your turn: Goblin is up."
		and net.act_block("cast") != "" and net.act_block("bonus") != "" and net.act_block("turn") != "", net.act_block("attack"))
	ok("a reaction (an opportunity attack, Shield) stays open on someone else's turn", net.act_block("reaction") == "")
	net.fight.cur = "p1"
	ok("your turn: attack, cast, bonus, move", net.act_block("attack") == "" and net.act_block("cast") == "" and net.act_block("bonus") == "" and net.act_block("move") == "")
	ok("Extra Attack: two attacks", net.attacks_allowed() == 2, net.attacks_allowed())
	# The reminder (the user, 2026-12-11): 30 s with no input on your turn, once a turn.
	net._turn_ms = Time.get_ticks_msec()
	net._input_ms = 0
	net._remind_tick(Time.get_ticks_msec() + 5000)
	ok("5 s into your turn: no reminder yet", not str(net.alert.get("text", "")).begins_with("Your turn!"), net.alert)
	net._remind_tick(Time.get_ticks_msec() + 31000)
	ok("30 s with no input: Your turn! (the buzz)", str(net.alert.get("text", "")).begins_with("Your turn! The table is waiting for Kheldar") and load("res://core/buzz.gd").last == "turn", net.alert)
	net.dismiss()
	net._remind_tick(Time.get_ticks_msec() + 62000)
	ok("once a turn", net.alert.is_empty(), net.alert)
	net.turn_use("attack")
	# Locked, it says the Attack action took the action and how many of its attacks are left, not "Your
	# action is used." (the user's test, 2026-12-20: Cast a spell › and Dash said that with one left).
	ok("one attack made: one more, and no spell or Dash with the action: the Attack action, 1 attack left", net.act_block("attack") == ""
		and net.act_block("cast") == "Your action is the Attack action: 1 attack left." and net.act_block("action") == net.act_block("cast"), [net.act_block("cast"), net.act_block("action")])
	net.turn_use("attack")
	ok("both made: \"Both attacks used (2 of 2).\"", net.act_block("attack") == "Both attacks used (2 of 2).", net.act_block("attack"))
	ok("moving is still fine (the feet are counted elsewhere)", net.act_block("move") == "")
	net.turn_use("surge", "Action Surge")
	ok("Action Surge: two more attacks", net.act_block("attack") == "" and net.attacks_allowed() == 4, net.attacks_allowed())
	net.turn_use("attack")
	net.turn_use("attack")
	ok("all four made", net.act_block("attack") == "All 4 attacks used (4 of 4).", net.act_block("attack"))
	net.turn_use("bonus", "Bonus: Second Wind")
	ok("a bonus action used: no second", net.act_block("bonus") == "Your bonus action is used.")
	# The DM's +1 attack (Haste, a magic item), for this turn only.
	net.role = "host"
	net.dm = "dmdev"
	net._fight_apply("dmdev", {"op": "more", "id": "p1"})
	ok("the DM's +1 attack: one more this turn", net.more_attacks() == 1 and net.act_block("attack") == "", [net.more_attacks(), net.act_block("attack")])
	net._fight_apply(me, {"op": "more", "id": "p1"})
	ok("a player can't give it", net.more_attacks() == 1)
	net._fight_apply("dmdev", {"op": "more", "id": "g1"})
	ok("…nor for someone whose turn it isn't", not net.fight.list[1].has("more"))
	# A new turn: everything back, the +1 gone.
	net.fight.round = 2
	ok("next round: attacks back, the DM's +1 gone", net.act_block("attack") == "" and net.more_attacks() == 0 and int(net.my_turn().attacks) == 0)
	net.turn_use("action", "Dash")
	ok("Dashed: no attack and no action spell", net.act_block("attack") == "Your action is used." and net.act_block("cast") == "Your action is used.")
	# Eldritch Blast's beams count instead of Extra Attack.
	net.fight.round = 3
	ok("3 beams: 3 attack rolls", net.act_block("attack", 3) == "")
	for i in 3:
		net.turn_use("attack")
	ok("…then no fourth", net.act_block("attack", 3) == "All 3 attacks used (3 of 3).", net.act_block("attack", 3))
	# The host: a move from a device out of turn is refused.
	ok("the host: the one whose turn it is may move; someone not in the fight too", net._may_walk(me) and net._may_walk("other"))
	net.fight.list.append({"id": "p2", "name": "Eri", "dev": "eri"})
	ok("…Eri, in the fight, not on her turn: refused; the DM: fine", not net._may_walk("eri") and net._may_walk("dmdev") and net._may_walk(me))
	# The Freeze.
	net._set_frozen(true)
	ok("frozen: the DM's device isn't stopped (this host is a player now, so it is)", net.act_block("reaction") == "Paused by the DM." and net.act_block("move") == "Paused by the DM.")
	ok("…the host refuses every player's move, not the DM's", not net._may_walk(me) and net._may_walk("dmdev"))
	net.fight = {}
	ok("…outside a fight too", net.act_block("attack") == "Paused by the DM." and not net._may_walk(me))
	ok("…and the strip says it", str(net.alert.get("kind", "")) == "frozen" and str(net.alert.get("text", "")).begins_with("Paused by the DM"), net.alert)
	net._set_frozen(false)
	ok("lifted: free again, the strip gone", net.act_block("attack") == "" and net._may_walk(me) and str(net.alert.get("kind", "")) != "frozen")
	# The DM is never stopped.
	net.dm = me
	net._set_frozen(true)
	net.fight = {"on": true, "id": "f2", "round": 1, "cur": "g1", "list": [{"id": "p1", "name": "Kheldar", "dev": me}, {"id": "g1", "name": "Goblin", "dev": ""}]}
	ok("the DM: never locked, frozen or not, any turn", net.act_block("attack") == "" and net.act_block("move") == "" and str(net.alert.get("kind", "")) != "frozen")
	net.set_frozen(false)
	ok("the DM lifts it", not net.frozen)
	# The DM's notice (the user, 2026-12-11): when the turn goes from a player to a monster, not from
	# one monster to the next.
	net.fight = {"on": true, "id": "f3", "round": 1, "cur": "p1", "list": [{"id": "p1", "name": "Kheldar", "dev": "x"}, {"id": "g1", "name": "Goblin", "dev": ""}, {"id": "g2", "name": "Orc", "dev": ""}]}
	net.dismiss()
	net._dm_turn_told()
	ok("a player's turn: no notice for the DM", net.alert.is_empty(), net.alert)
	net.fight.cur = "g1"
	net._dm_turn_told()
	ok("player → Goblin: Your turn, DM", str(net.alert.get("text", "")) == "Your turn, DM: Goblin.", net.alert)
	net.dismiss()
	net.fight.cur = "g2"
	net._dm_turn_told()
	ok("Goblin → Orc: no second notice", net.alert.is_empty(), net.alert)
	net.role = ""
	net.fight = {}
	# A cantrip isn't an Extra Attack swing, unless a feature says it may be (the gauntlet, 2026-12-15).
	ok("a Paladin's Extra Attack: no cantrip swings", not load("res://core/play.gd").cantrip_swings({"features": [{"name": "Extra Attack", "description": "You can attack twice, instead of once, whenever you take the Attack action on your turn."}]}))
	ok("a Bladesinger's Extra Attack: a cantrip may replace one", load("res://core/play.gd").cantrip_swings({"features": [{"name": "Extra Attack", "description": "You can attack twice. Moreover, you can cast one of your cantrips in place of one of those attacks."}]}))
	ok("2024's War Magic: a cantrip may replace one", load("res://core/play.gd").cantrip_swings({"features": [{"name": "War Magic", "description": "When you take the Attack action on your turn, you can replace one of the attacks with a casting of one of your Wizard cantrips that has a casting time of an action."}]}))
	# A cantrip and the Attack action (core/table_net.gd _cantrip_block; Codex, 2026-12-15): the
	# sheet's _turn_used keeps the cantrip in the turn; the lock reads it.
	net.role = "guest"
	net.fight = {"on": true, "id": "f9", "round": 1, "cur": "p1", "list": [{"id": "p1", "name": "Kheldar", "dev": me}, {"id": "g1", "name": "Goblin", "dev": ""}]}
	var sh = load("res://ui/sheet.gd").new().setup(net.ch)
	root.add_child(sh)
	await process_frame  # in the tree now: the sheet finds the TableNet
	await process_frame
	var fb := {"name": "Fire Bolt", "kind": "spell", "toHit": 5, "damage": "1d10 fire"}
	var eb := {"name": "Eldritch Blast", "kind": "spell", "toHit": 5, "damage": "1d10 force"}
	var sw := {"name": "Longsword", "kind": "weapon", "toHit": 7, "damage": "1d8+4 slashing"}
	ok("a fresh turn: Fire Bolt may be the action", net.act_block("attack", 0, fb) == "", net.act_block("attack", 0, fb))
	sh._turn_used("attack", fb)
	ok("Fire Bolt cast: no Longsword swing after it (Extra Attack or not)", net.act_block("attack", 0, sw) == "Your action is used: Fire Bolt took it.", net.act_block("attack", 0, sw))
	ok("…nor a second Fire Bolt", net.act_block("attack", 0, fb) == "Your action is used: Fire Bolt took it.", net.act_block("attack", 0, fb))
	ok("…and the turn strip's Attack is used", net.act_block("attack") != "", net.act_block("attack"))
	net.fight.round = 2
	net.turn_use("attack")
	ok("a Longsword swing made: no Fire Bolt as the second", net.act_block("attack", 0, fb) == net.CANTRIP_WHOLE, net.act_block("attack", 0, fb))
	ok("…the second swing is fine", net.act_block("attack", 0, sw) == "", net.act_block("attack", 0, sw))
	net.fight.round = 3
	sh._turn_used("attack", eb)  # level 5: two beams (ui/sheet.gd _beams)
	ok("Eldritch Blast's first beam: the second stays, from the strip too", net.act_block("attack", 2, eb) == "" and net.act_block("attack") == "", [net.act_block("attack", 2, eb), net.act_block("attack")])
	ok("…but no Longsword", net.act_block("attack", 0, sw) == "Your action is used: Eldritch Blast took it.", net.act_block("attack", 0, sw))
	sh._turn_used("attack", eb)
	ok("both beams: done", net.act_block("attack", 2, eb) != "" and net.act_block("attack") != "", [net.act_block("attack", 2, eb), net.act_block("attack")])
	net.ch.features.append({"name": "Extra Attack", "description": "Moreover, you can cast one of your cantrips in place of one of those attacks."})
	net.fight.round = 4
	sh._turn_used("attack", fb)
	ok("a Bladesinger's Fire Bolt as one swing: the Longsword still swings", net.act_block("attack", 0, sw) == "", net.act_block("attack", 0, sw))
	ok("…but no second Fire Bolt", net.act_block("attack", 0, fb).begins_with("One cantrip in place of an attack"), net.act_block("attack", 0, fb))
	net.fight.round = 5
	net.turn_use("attack")
	ok("a Bladesinger's swing first: Fire Bolt may replace the second", net.act_block("attack", 0, fb) == "", net.act_block("attack", 0, fb))
	# Codex, 2026-12-15 (1ded435): a multi-beam cantrip replacing one attack takes one, beams or not.
	net.fight.round = 6
	sh._turn_used("attack", eb)
	sh._turn_used("attack", eb)
	ok("a Bladesinger's Eldritch Blast first (2 beams): one attack taken, the Longsword still swings", net.my_turn().attacks == 1 and net.act_block("attack", 0, sw) == "", [net.my_turn().attacks, net.act_block("attack", 0, sw)])
	net.ch.features.pop_back()
	# …Action Surge: two actions, so two casts, or a cast and an Attack action; no more.
	net.fight.round = 7
	net.turn_use("surge", "Action Surge")
	sh._turn_used("attack", fb)
	ok("Surge: Fire Bolt takes one action (2 of 4 attacks)", net.my_turn().attacks == 2 and net.act_block("attack", 0, fb) == "", [net.my_turn().attacks, net.act_block("attack", 0, fb)])
	sh._turn_used("attack", fb)
	ok("Surge: a second Fire Bolt takes the other; no third", net.act_block("attack", 0, fb) == "Your actions are used." and net.act_block("attack", 0, sw) == "Your actions are used.", [net.act_block("attack", 0, fb), net.act_block("attack", 0, sw)])
	net.fight.round = 8
	net.turn_use("surge", "Action Surge")
	sh._turn_used("attack", fb)
	net.turn_use("attack")
	ok("Surge: Fire Bolt, then an Attack action's two swings", net.act_block("attack", 0, sw) == "", net.act_block("attack", 0, sw))
	net.turn_use("attack")
	ok("…and then nothing", net.act_block("attack", 0, sw) != "" and net.act_block("attack", 0, fb) != "", [net.act_block("attack", 0, sw), net.act_block("attack", 0, fb)])
	# …Haste's one attack is a weapon's: after a cantrip, the Longsword, not a second cantrip.
	net.fight.round = 9
	sh._turn_used("attack", fb)
	net.my_turn()["hasteAtk"] = true
	ok("Haste after Fire Bolt: one Longsword swing, no second Fire Bolt", net.act_block("attack", 0, sw) == "" and net.act_block("attack", 0, fb) != "", [net.act_block("attack", 0, sw), net.act_block("attack", 0, fb)])
	# Antigravity's review, 2026-12-16: Action Surge's two actions, one of them not an attack.
	net.fight.round = 10
	net.turn_use("surge", "Action Surge")
	net.turn_use("action", "Dash")
	ok("Surge, Dash: Fire Bolt with the other action", net.act_block("attack", 0, fb) == "", net.act_block("attack", 0, fb))
	sh._turn_used("attack", fb)
	ok("…then no second Fire Bolt, no swing (three actions)", net.act_block("attack", 0, fb) != "" and net.act_block("attack", 0, sw) != "", [net.act_block("attack", 0, fb), net.act_block("attack", 0, sw)])
	net.fight.round = 11
	net.turn_use("surge", "Action Surge")
	net.turn_use("action", "Fireball")
	net.turn_use("attack")
	net.turn_use("attack")
	ok("Surge, a spell, then one Attack action's two swings: no third", net.act_block("attack", 0, sw) != "", net.act_block("attack", 0, sw))
	net.fight.round = 12
	net.turn_use("surge", "Action Surge")
	for i in 3:
		net.turn_use("attack")
	ok("Surge, three swings of four: no Dash or spell, the second Attack action's last swing said", net.act_block("attack", 0, sw) == ""
		and net.act_block("action") == "Both your actions are taken: the Attack action has 1 attack left." and net.act_block("cast") == net.act_block("action"), [net.act_block("action"), net.act_block("cast")])
	net.turn_use("attack")
	ok("Surge, four swings: no Dash or spell after (three actions)", net.act_block("action") == "Your actions are used." and net.act_block("cast") == "Your actions are used.", [net.act_block("action"), net.act_block("cast")])
	net.fight.round = 13
	net.turn_use("surge", "Action Surge")
	net.turn_use("attack")
	net.turn_use("attack")
	ok("Surge, one Attack action: Dash with the other", net.act_block("action") == "", net.act_block("action"))
	net.turn_use("action", "Dash")
	ok("…and then no third", net.act_block("action") != "" and net.act_block("attack", 0, sw) != "", [net.act_block("action"), net.act_block("attack", 0, sw)])
	ok("…said as used, no attack left to name", net.act_block("action") == "Your actions are used.", net.act_block("action"))
	net.fight.round = 16
	net.turn_use("surge", "Action Surge")
	net.turn_use("action", "Dash")
	net.turn_use("attack")
	ok("Surge, Dash, one swing: the other action is the Attack action, 1 attack left", net.act_block("attack", 0, sw) == ""
		and net.act_block("action") == "Both your actions are taken: the Attack action has 1 attack left.", net.act_block("action"))
	# Haste's one weapon attack first: an action of its own, the turn's action still free.
	net.fight.round = 14
	net.my_turn()["hasteAtk"] = true
	net.turn_use("attack")
	ok("Haste's swing first: Fire Bolt with the action", net.act_block("attack", 0, fb) == "", net.act_block("attack", 0, fb))
	sh._turn_used("attack", fb)
	ok("…then no swing (Fire Bolt took the action)", net.act_block("attack", 0, sw) != "", net.act_block("attack", 0, sw))
	net.fight.round = 15
	net.my_turn()["hasteAtk"] = true
	net.turn_use("attack")
	ok("Haste's swing first: Dash with the action", net.act_block("action") == "", net.act_block("action"))
	# A level up mid-session (2026-12-16: the attacks were kept per character id, never made anew):
	# Extra Attack gained counts at once.
	var keep: Array = net.ch.features
	net.ch.features = [{"name": "Action Surge"}]
	net.ch.classes = [{"name": "Fighter", "level": 4}]
	var at4: int = net.per_action()
	net.ch.features = keep
	net.ch.classes = [{"name": "Fighter", "level": 5}]
	ok("a level up to 5 mid-session: Extra Attack's two attacks at once", at4 == 1 and net.per_action() == 2, [at4, net.per_action()])
	# Three attacks an Attack action (Thirsting Blade and Devouring Blade): two left after the first.
	var fighter: Dictionary = net.ch
	net.ch = {"id": "w1", "identity": {"name": "Kheldar"}, "classes": [{"name": "Warlock", "level": 12}], "features": [{"name": "Thirsting Blade"}, {"name": "Devouring Blade"}]}
	net.fight.round = 17
	net.turn_use("attack")
	ok("three attacks, one made: \"2 attacks left\"", net.per_action() == 3 and net.act_block("action") == "Your action is the Attack action: 2 attacks left.", [net.per_action(), net.act_block("action")])
	net.ch = fighter
	sh.queue_free()
	print("turn lock: %s" % ("ok" if fails == 0 else "%d failed" % fails))
	quit(1 if fails else 0)
