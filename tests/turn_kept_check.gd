# The turn's record over a restart (core/table_net.gd _turn_keep, _turn_found; game night, 2027-01-01): an app closed
# mid-turn came back with everything unused. The same turn comes back with its attacks, bonus action and feet spent;
# another fight's, another character's or a broken file's doesn't; the next turn starts fresh.
# godot --headless --path . -s res://tests/turn_kept_check.gd
extends SceneTree

const TableNet := preload("res://core/table_net.gd")
const Fight := preload("res://core/fight.gd")

var failed := 0

func ok(name: String, cond: bool, got = null) -> void:
	print(("PASS " if cond else "FAIL ") + name + ("" if cond else "  got: " + str(got)))
	if not cond:
		failed += 1

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var net = TableNet.get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.save_cb = func(): pass
	net.ch = {"id": "eri", "identity": {"name": "Eri"}, "classes": [{"name": "Fighter", "level": 5, "hitDie": 10}], "hp": {"base": 44, "bonus": 0, "override": null}, "speeds": {"walk": 30}, "state": {}, "maps": []}
	net.role = "host"
	net.dm = "d9"
	DirAccess.remove_absolute(TableNet._turn_file())
	var start := func(id: String) -> void:
		net.fight = {"on": true, "id": id, "round": 2, "cur": "me", "list": [{"id": "me", "name": "Eri", "dev": net.device_id(), "init": 20, "tie": 10, "conds": []},
			{"id": "g1", "name": "Goblin", "dev": "", "init": 5, "tie": 10, "conds": []}]}
	var tick := func() -> void:
		net._turn_at = -1000
		net._turn_tick(Time.get_ticks_msec())
	var restart := func() -> void:  # the app's memory is gone; the sheet, the fight and its own file stay
		net.turn = {}
		net.reaction_used = false
		net._react_fight = ""
		net._turn_rec = null
		net._reacted_at = 0
		net._turn_kept = 0
	start.call("f1")
	tick.call()
	ok("nothing kept before the turn begins", not FileAccess.file_exists(TableNet._turn_file()))
	var tu: Dictionary = net.my_turn()
	tu.attacks = 1
	tu.bonus = true
	tu.moved = 15
	tu["spells"] = [{"lv": 1, "slot": true}]
	tu["ready_cb"] = func(): pass  # (nothing that can't be written may stop it)
	net.use_reaction(true)
	var was = tu.from
	tick.call()
	tu.erase("ready_cb")
	restart.call()
	var now: Dictionary = net.my_turn()
	ok("closed mid-turn: the attack, the bonus action, the feet and the spell are still spent", int(now.attacks) == 1 and now.bonus == true and int(now.moved) == 15 and now.spells == [{"lv": 1, "slot": true}] and now.from == was, now)
	ok("…and the reaction", net.reaction_used and net._react_fight == "f1", [net.reaction_used, net._react_fight])
	# A change after it is kept too.
	now.moved = 30
	tick.call()
	restart.call()
	tick.call()  # (found by the clock, before anything asks)
	ok("…a second time", int(net.turn.get("moved", 0)) == 30, net.turn)
	# The next round: a new turn.
	net.fight.round = 3
	ok("the next turn starts unused", int(net.my_turn().attacks) == 0 and net.my_turn().bonus == false and not net.reaction_used, net.turn)
	tick.call()
	# Closed on somebody else's turn: the reaction stays used, the turn after is fresh.
	net.fight.cur = "g1"
	net.use_reaction(true)
	tick.call()
	restart.call()
	tick.call()
	ok("closed on the goblin's turn: the reaction is still used", net.reaction_used)
	net.fight.round = 4
	net.fight.cur = "me"
	ok("…and back at your turn", net.my_turn().key == "f1:4" and not net.reaction_used)
	# The DM's Next passes her while the app is closed (or asleep): her turn came, so the reaction is back and the Dodge over.
	for asleep in [true, false]:
		start.call("f3" if asleep else "f4")
		net.my_turn().did = ["Dodge"]
		net.turn.action = true
		net.fight.cur = "g1"
		net.use_reaction(true)
		tick.call()
		ok("she dodges, then uses her reaction", net.dodging() and net.reaction_spent(), net.turn)
		if not asleep:
			restart.call()
		net.fight.round = 3  # …her turn of round 3 is passed: the goblin's again
		tick.call()
		ok("%s over her next turn: no Dodge, the reaction back" % ("asleep" if asleep else "closed"), not net.dodging() and not net.reaction_spent(), [net.turn, net.reaction_used])
		net.use_reaction(true)
		tick.call()
		ok("…one used after it stays used", net.reaction_spent(), net._reacted_at)
	# A reaction before her first turn.
	start.call("f5")
	net.fight.round = 1
	net.fight.cur = "g1"
	net.fight.list.reverse()  # the goblin goes first
	net.use_reaction(true)
	tick.call()
	restart.call()
	tick.call()
	ok("a reaction before her first turn: kept too", net.reaction_spent())
	net.fight.cur = "me"
	ok("…and back as it begins", net.my_turn().key == "f5:1" and not net.reaction_spent())
	# The party split: closed with a half-used turn in one fight, opened while the other runs.
	start.call("f6")
	net.my_turn().attacks = 1
	tick.call()
	var mine: Dictionary = net.fight
	restart.call()
	net.fight = {"on": true, "id": "b1", "round": 1, "cur": "g9", "list": [{"id": "g9", "name": "Orc", "dev": "", "init": 5, "tie": 10, "conds": []}]}
	tick.call()
	ok("the other fight runs: nothing comes back in it", net.turn.is_empty(), net.turn)
	net.fight = mine
	ok("…her own again: the attack is still spent", int(net.my_turn().attacks) == 1, net.turn)
	start.call("f1")
	net.fight.round = 4
	net.turn = {}
	# Not another's.
	net.my_turn().attacks = 1
	tick.call()
	restart.call()
	net.ch.id = "holt"
	ok("another character: nothing comes back", int(net.my_turn().attacks) == 0, net.turn)
	net.ch.id = "eri"
	net.my_turn().attacks = 1
	net._turn_kept = 0
	tick.call()
	restart.call()
	start.call("f2")
	ok("another fight: nothing comes back", int(net.my_turn().attacks) == 0, net.turn)
	var fa := FileAccess.open(TableNet._turn_file(), FileAccess.WRITE)
	fa.store_string("not a record at all")
	fa.close()
	restart.call()
	ok("a broken file: a turn of its own, no crash", int(net.my_turn().attacks) == 0, net.turn)
	# Android puts the app away: written at once.
	net.my_turn().attacks = 1
	net._notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	restart.call()
	ok("the app put away: kept at that moment", int(net.my_turn().attacks) == 1, net.turn)
	# A play test's player has no files.
	net._turn_kept = 0
	DirAccess.remove_absolute(TableNet._turn_file())
	net.as_dev = "test:rose"
	tick.call()
	net.as_dev = ""
	ok("a play test's player: nothing written", not FileAccess.file_exists(TableNet._turn_file()))
	print("turn_kept: %d failed" % failed)
	quit(1 if failed else 0)
