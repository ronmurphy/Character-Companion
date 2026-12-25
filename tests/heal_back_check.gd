# The DM's Undo of a heal a player cast gives the caster back what it cost (the user's test,
# 2026-12-15: the DM undid Holt's Cure Wounds on Eri and Holt "was locked out": his action and his
# slot stayed spent, and "Not used after all" hides after a roll). core/table_net.gd heal_back,
# core/play.gd last_spent / unspend.
#   godot --headless --path . -s res://tests/heal_back_check.gd
extends SceneTree

const Net := preload("res://core/table_net.gd")
const Play := preload("res://core/play.gd")

var failed := 0

func ok(name: String, cond: bool, got = null) -> void:
	print(("PASS " if cond else "FAIL ") + name + ("" if cond else "  got: " + str(got)))
	if not cond:
		failed += 1

func _caster() -> Dictionary:
	return {"id": "holt", "identity": {"name": "Holt"},
		"spellSlots": {"standard": [{"level": 1, "max": 3, "used": 0}, {"level": 2, "max": 2, "used": 0}], "pact": {"level": 1, "max": 1, "used": 0}},
		"spells": [{"name": "Cure Wounds", "level": 1, "castingTime": "1 action"},
			{"name": "Healing Word", "level": 1, "castingTime": "1 bonus action"},
			{"name": "Lay On Hands Spell", "level": 1, "castingTime": "1 action", "uses": {"max": 2, "used": 0}},
			{"name": "Sacred Flame", "level": 0, "castingTime": "1 action"}],
		"state": {}}

func _initialize() -> void:
	# ---- 1. what a cast spent, and giving it back ----
	var ch := _caster()
	ok("1. Cure Wounds at 1st: a 1st-level slot", Play.cast(ch, 0) == 1 and Play.last_spent == {"key": "slot:1", "level": 1} and int(ch.spellSlots.standard[0].used) == 1, Play.last_spent)
	ok("1. unspend gives it back, with words", Play.unspend(ch, Play.last_spent) == "your 1st-level slot" and int(ch.spellSlots.standard[0].used) == 0, ch.spellSlots)
	ok("1. at 2nd: that slot", Play.cast(ch, 0, 2) == 2 and Play.last_spent.get("key", "") == "slot:2")
	ok("1. …and back", Play.unspend(ch, Play.last_spent) == "your 2nd-level slot" and int(ch.spellSlots.standard[1].used) == 0)
	ok("1. a spell with its own uses: one use", Play.cast(ch, 2) == 1 and Play.last_spent == {"uses": "Lay On Hands Spell"})
	ok("1. …and back", Play.unspend(ch, Play.last_spent) == "a use of Lay On Hands Spell" and int(ch.spells[2].uses.used) == 0)
	ok("1. a cantrip spends nothing", Play.cast(ch, 3) == 0 and Play.last_spent.is_empty())
	ok("1. nothing to give back: no words, nothing changed", Play.unspend(ch, {"key": "slot:1", "level": 1}) == "" and int(ch.spellSlots.standard[0].used) == 0)

	# ---- 2. the caster's device: the DM takes the heal back on the same turn ----
	var net = Net.new()
	net.role = "host"
	ch = _caster()
	net.ch = ch
	var me: String = Net.device_id()
	net.fight = {"on": true, "id": "f1", "round": 2, "cur": "t-holt", "list": [{"id": "t-holt", "name": "Holt", "dev": me}]}
	ok("2. Holt's turn", net.is_my_turn())
	Play.cast(ch, 0)
	var spent: Dictionary = Play.last_spent.duplicate()
	net.turn_use("action", "Cure Wounds")
	net.turn["rolls"] = 1
	net.heal_spent_keep("h1", "Cure Wounds", spent, "action")
	ok("2. locked: action used, a roll made, the slot spent", net.my_turn().action == true and int(net.turn.rolls) == 1 and int(ch.spellSlots.standard[0].used) == 1)
	net._heal_back_in("h1")
	ok("2. the DM's Undo: the action back, out of the roll lock", net.my_turn().action == false and int(net.turn.get("rolls", 0)) == 0 and not ("Cure Wounds" in net.turn.did), net.turn)
	ok("2. …and the slot", int(ch.spellSlots.standard[0].used) == 0, ch.spellSlots)
	ok("2. a second Undo of the same heal gives nothing more", (func(): net._heal_back_in("h1"); return int(ch.spellSlots.standard[0].used) == 0 and not net.heal_spent().has("h1")).call())

	# A bonus-action heal (Healing Word): the bonus action back.
	Play.cast(ch, 1)
	spent = Play.last_spent.duplicate()
	net.turn_use("bonus", "Bonus: Healing Word")
	net.heal_spent_keep("h2", "Healing Word", spent, "bonus")
	net._heal_back_in("h2")
	ok("2. Healing Word: the bonus action and the slot back", net.my_turn().bonus == false and int(ch.spellSlots.standard[0].used) == 0 and not ("Bonus: Healing Word" in net.turn.did), net.turn)

	# Readied, and cast on someone else's turn: the reaction back (a review, 2026-12-25).
	net.turn_use("action", "Ready")
	net.fight.cur = "t-gob"
	Play.cast(ch, 0)
	spent = Play.last_spent.duplicate()
	net.ready_use()
	ok("2. a readied heal: the reaction spent", net.reaction_used and not net.readied())
	net.heal_spent_keep("h4", "Cure Wounds", spent, "ready")
	net._heal_back_in("h4")
	ok("2. …undone: the reaction and the slot back, still readied", not net.reaction_used and net.readied() and int(ch.spellSlots.standard[0].used) == 0, [net.turn, ch.spellSlots])
	net.heal_spent_keep("h5", "Cure Wounds", {}, "ready")
	net.fight.cur = "t-holt"
	net.turn = {}
	net.fight["round"] = 2
	net.my_turn()
	net.reaction_used = true
	net._heal_back_in("h5")
	ok("2. …on your next turn: that turn's reaction is left alone", net.reaction_used)
	net.reaction_used = false
	net.turn = {}

	# ---- 3. the turn has passed: the slot back, the old turn left alone ----
	Play.cast(ch, 0)
	spent = Play.last_spent.duplicate()
	net.turn_use("action", "Cure Wounds")
	net.heal_spent_keep("h3", "Cure Wounds", spent, "action")
	net.fight["round"] = 3  # Holt's next turn: a new turn record
	var tu3: Dictionary = net.my_turn()
	net.turn_use("action", "Dodge")
	net._heal_back_in("h3")
	ok("3. a later turn: the slot back, this turn's action stays used", int(ch.spellSlots.standard[0].used) == 0 and tu3.action == true, [ch.spellSlots, tu3])

	# ---- 4. the whole way: the heal's line keeps who cast it; the DM's Undo (fix_heal) sends heal_back
	# there (here the host is the DM and the caster at once, so it comes straight back), not for the
	# DM's own heals ----
	ok("4. this host is the DM", net.is_dm())
	var gid: String = net.send_heal("dev-eri", {"from": "Holt", "to": "Eri", "what": "Cure Wounds", "n": 9})
	ok("4. the heal's line keeps the caster's device", str(net.log_entry(gid).get("from_dev", "")) == me, net.log_entry(gid))
	Play.cast(ch, 0)
	net.heal_spent_keep(gid, "Cure Wounds", Play.last_spent.duplicate(), "action")
	ok("4. a slot spent", int(ch.spellSlots.standard[0].used) == 1)
	net.fix_heal(gid)
	ok("4. the DM's Undo: the slot back on the caster's device (the healed one marks it undone)", int(ch.spellSlots.standard[0].used) == 0 and not net.heal_spent().has(gid), [net.log_entry(gid), ch.spellSlots])
	var gid2: String = net.send_heal("dev-eri", {"from": "The DM", "to": "Eri", "what": "healing", "n": 4})
	net.heal_spent_keep(gid2, "x", {}, "action")
	net.fix_heal(gid2)
	ok("4. the DM's own heal: nothing sent back", net.heal_spent().has(gid2))

	# ---- 5. Codex's review (2026-12-15): kept with the character, cleared by a rest, a self heal ----
	Play.cast(ch, 0)
	net.heal_spent_keep("h5", "Cure Wounds", Play.last_spent.duplicate(), "action")
	ok("5. kept in the character's state (an app restart keeps it)", (ch.state.get("healSpent", {}) as Dictionary).has("h5"), ch.state)
	Play.short_rest(ch)
	ok("5. a rest clears it: an old heal's Undo can't give back a later slot", not (ch.state.get("healSpent", {}) as Dictionary).has("h5"))
	ch.spellSlots.standard[0].used = 0
	for i in 12:
		net.heal_spent_keep("k%d" % i, "x", {}, "")
	ok("5. only the last 10", net.heal_spent().size() == 10 and net.heal_spent().has("k11") and not net.heal_spent().has("k0"))
	ok("5. a heal on yourself keeps your device", str(net.log_entry(net.heal_said("Cure Wounds", 5, 10, 20)).get("from_dev", "")) == me)
	ok("5. so does one told to an away player", str(net.log_entry(net.heal_told("dev-x", {"from": "Holt", "to": "Kas", "what": "Cure Wounds", "n": 5})).get("from_dev", "")) == me)
	var hb := {"t": "heal_back", "id": "zz"}
	net._relay_or_wait("dev-away", me, hb)
	ok("5. a give-back for a device that's away waits for it", (net._note_wait.get("dev-away", []) as Array).size() == 1, net._note_wait)
	# A hit, a heal, the DM's Undo of a hit and a fight's condition wait too (the review, 2026-12-17:
	# a phone asleep past 15 s never got the goblin's 7).
	for tm in [{"t": "hit", "h": {"id": "h9", "dmg": 7}}, {"t": "heal", "g": {"n": 3}}, {"t": "hit_fix", "id": "h9"}, {"t": "fight_cond", "n": "Prone", "on": true}]:
		net._relay_or_wait("dev-away", me, tm)
	ok("5. …a hit, a heal, an Undo and a condition for it wait too, in order", (net._note_wait.get("dev-away", []) as Array).map(func(x): return str(x.m.t)) == ["heal_back", "hit", "heal", "hit_fix", "fight_cond"], net._note_wait.get("dev-away", []))
	print("heal_back: %d failed" % failed)
	quit(1 if failed else 0)
