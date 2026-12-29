# The roll box (ui/roll_box.gd; the user's pick A, 2026-12-28): a player's roll says what it's for and waits for a tap on
# Roll, real taps here. An attack: its to-hit, then its damage with the to-hit on the card. Closed before the d20:
# nothing rolled, spent or sent; closed at the damage: the app rolls it. Bless goes with the tap just made; with their
# own dice the number pad follows the box. Through tests/all.sh (roll_box): its own settings.
extends "res://tests/cantrips_check.gd"

const RollBox := preload("res://ui/roll_box.gd")
const Steed := preload("res://core/steed.gd")
const SrdItems := preload("res://core/srd_items.gd")
const ALL := 104  # all of them: a crash half way isn't "0 failed"

var boxes := 0  # how many came up
var done := false

func _initialize() -> void:  # (no tests/roll_tap.gd: this one taps)
	node_added.connect(func(n: Node):
		if n.get_script() == RollBox:
			boxes += 1)
	_run.call_deferred()

func _run() -> void:
	root.size = Vector2i(720, 1560)  # (headless starts at 64 × 64)
	await _frames(3)
	await _attack()
	await _closed()
	await _bless()
	await _own()
	await _naturals()
	await _spells()
	await _many()
	await _steed()
	await _skin()
	await _cancel()
	await _given_back()
	await _still_owed()
	await _weapon_back()
	await _fits()
	if ran != ALL:
		print("FAIL %d checks ran, not %d: one crashed on the way (or ALL is old)" % [ran, ALL])
		failed += 1
	print("roll_box: %d failed" % failed)
	quit(1 if failed else 0)

# Started, not waited for: the box comes up meanwhile.
func go(what: Callable) -> void:
	done = false
	await what.call()
	done = true

func up(script: Script) -> Control:
	for i in 90:
		for n in root.get_children():
			if n.get_script() == script and not n.is_queued_for_deletion():
				await _frames(2)  # laid out
				return n
		await _frames(1)
	return null

func ended() -> bool:
	for i in 90:
		if done:
			break
		await _frames(1)
	return done

# A tap where a finger would put it, through the window.
func press(at: Vector2) -> void:
	for down in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = down
		ev.position = at
		ev.global_position = at
		root.push_input(ev, true)
		await process_frame

# A card's question answered: its row with these words.
func pick(w: String) -> void:
	if asked("Later") != null:  # a new dice skin's card, over the question
		await press(asked("Later").get_global_rect().get_center())
	for i in 60:
		await _frames(1)
		var c := asked(w)
		if c != null:
			await _frames(2)
			await press(asked(w).get_global_rect().get_center())
			return
	print("(no question with %s)" % w)

func roll(b: Control) -> void:
	await press((b.find_child("RollBoxGo", true, false) as Control).get_global_rect().get_center())

func shut(b: Control) -> void:
	await press(Vector2(b.size.x / 2.0, 30))

func said(b: Control) -> String:
	return "" if b == null else " | ".join(_labels(b).map(func(l): return str(l.text)))

func fighter(more := {}) -> Dictionary:
	return hero("Fighter", 5, [weapon("Longsword", "1d8", "Slashing", [])], "2014", more)

func done_with(sh: Control) -> void:
	sh.queue_free()
	await _frames()

# A seed whose first d20 is none of a 1 or a 20.
func plain() -> void:
	for i in 50:
		seed(i)
		if not randi_range(1, 20) in [1, 20]:
			seed(i)
			return

func _attack() -> void:
	var net = Net.get_net(self)
	var me := fighter()
	var sh := await shown(net, me)
	var a := atk(me, "Longsword")
	plain()
	fresh(net)
	go(sh.rail_attack.bind(a))
	var b: Control = await up(RollBox)
	ok("an attack: a box first, and nothing sent", b != null and attacks_in(sent(net)).is_empty() and not done)
	ok("…it says what for, at whom, and with what", said(b).contains("Longsword to hit") and said(b).contains("At Goblin · d20 + %d" % int(a.toHit)) and said(b).ends_with("Roll"), said(b))
	await _frames(30)
	ok("…and waits", is_instance_valid(b) and not done and boxes == 1)
	await roll(b)
	b = await up(RollBox)
	ok("tapped: the damage's box, with the to-hit on it", b != null and b.find_child("RollBoxWas", true, false) != null and said(b).contains("Longsword to hit") and said(b).contains(" + %d = " % int(a.toHit)) and said(b).contains("Roll the damage, 1d8 + 3"), said(b))
	var total := int(str(b.find_child("RollBoxWas", true, false).text).get_slice("= ", 1)) if b != null else -1
	await roll(b)
	ok("tapped: done, after two boxes", await ended() and boxes == 2, boxes)
	await _frames(8)
	var l := attacks_in(sent(net))
	ok("…the DM gets the roll the box showed, and the damage", l.size() == 1 and int(l[0].roll) == total and int(l[0].dmg) >= 4, [total, l])
	boxes = 0
	plain()
	fresh(net)
	go(sh.rail_attack.bind(a))
	b = await up(RollBox)
	var came := b != null and not said(b).contains("Roll the damage")
	var ev := InputEventKey.new()
	ev.keycode = KEY_ENTER
	ev.pressed = true
	root.push_input(ev, true)
	b = await up(RollBox)
	ok("Enter rolls too", came and said(b).contains("Roll the damage"), said(b))
	ev = ev.duplicate()
	ev.keycode = KEY_ESCAPE
	root.push_input(ev, true)
	ok("…and Escape closes it", await ended() and boxes == 2, boxes)
	# A check: no table word, one box.
	boxes = 0
	go(sh._d20.bind("check", "str", 3, "Athletics"))
	b = await up(RollBox)
	ok("a check: its name and its dice", said(b).contains("Athletics") and said(b).contains("d20 + 3") and not said(b).contains("At "), said(b))
	await roll(b)
	ok("…one box", await ended() and boxes == 1)
	await done_with(sh)

# A dice skin earned in the middle of an attack: its card waits till the damage is rolled.
func _skin() -> void:
	var net = Net.get_net(self)
	var me := fighter()
	var sh := await shown(net, me)
	plain()
	fresh(net)
	var card := func() -> bool: return root.has_node("DiceMoment")
	for i in 240:  # any earned before
		if card.call() and asked("Later") != null:
			await press(asked("Later").get_global_rect().get_center())
		await _frames(1)
	go(sh.rail_attack.bind(atk(me, "Longsword")))
	var b: Control = await up(RollBox)
	load("res://ui/dice_moment.gd")._won(self, me, ["wood"])
	await _frames(40)
	ok("a skin earned with the box up: no card over it", b != null and is_instance_valid(b) and not card.call())
	await roll(b)
	b = await up(RollBox)
	await _frames(40)
	ok("…nor over the damage's box", b != null and said(b).contains("Roll the damage") and not card.call(), said(b))
	ok("…which says its dice once", said(b).count("1d8 + 3") == 1, said(b))
	await roll(b)
	ok("…the attack ends", await ended())
	for i in 400:
		if card.call():
			break
		await _frames(1)
	await _frames(4)
	ok("…then the card comes", card.call() and asked("Later") != null)
	if asked("Later") != null:
		await press(asked("Later").get_global_rect().get_center())
	await done_with(sh)

func _closed() -> void:
	var net = Net.get_net(self)
	var me := fighter()
	var sh := await shown(net, me)
	var a := atk(me, "Longsword")
	Play.set_next_roll(me, "adv")
	fresh(net)
	boxes = 0
	go(sh.rail_attack.bind(a))
	var b: Control = await up(RollBox)
	ok("advantage: the box says two d20s, and why", said(b).contains("Advantage: two d20s, the higher one counts") and said(b).contains("one-roll advantage") and not said(b).contains("used up"), said(b))
	await shut(b)
	ok("closed with a tap beside it: no roll", await ended() and boxes == 1)
	await _frames(8)
	ok("…nothing sent, no attack used, the advantage still there", attacks_in(sent(net)).is_empty() and int(net.turn.get("attacks", 0)) == 0 and Play.next_roll(me) == "adv", [net.turn, Play.next_roll(me)])
	Play.set_next_roll(me, "")
	plain()
	fresh(net)
	go(sh.rail_attack.bind(a))
	b = await up(RollBox)
	await roll(b)
	b = await up(RollBox)
	await shut(b)
	ok("the damage's box closed: done all the same", await ended())
	await _frames(8)
	var l := attacks_in(sent(net))
	ok("…the app rolled it, and it went out", l.size() == 1 and int(l[0].dmg) >= 4, l)
	await done_with(sh)

func _bless() -> void:
	var net = Net.get_net(self)
	var me := fighter()
	ItemPlay.drink(me, SrdItems.find("Potion of Heroism", "2014"))
	ok("(blessed)", ItemPlay.bless(me) != "", me.state)
	var sh := await shown(net, me)
	plain()
	fresh(net)
	boxes = 0
	go(sh.rail_attack.bind(atk(me, "Longsword")))
	await roll(await up(RollBox))
	var b: Control = await up(RollBox)
	ok("Bless goes with the to-hit's tap: the next box is the damage's", said(b).contains("Roll the damage"), said(b))
	ok("…and its d4 is in the number shown", str(b.find_child("RollBoxWas", true, false).text).contains("Bless"), said(b))
	await roll(b)
	ok("…two boxes in all", await ended() and boxes == 2, boxes)
	await done_with(sh)

func type_in(n: String) -> void:
	var p: Control = await up(RollPad)
	ok("their own dice: the pad for %s" % n, p != null)
	if p == null:
		return
	for k in n:
		p._press(k)
	p._press("OK")

func _own() -> void:
	RollPad.set_real_dice(true)
	var net = Net.get_net(self)
	var me := fighter()
	var sh := await shown(net, me)
	var a := atk(me, "Longsword")
	fresh(net)
	boxes = 0
	go(sh.rail_attack.bind(a))
	var b: Control = await up(RollBox)
	ok("their own dice: the box comes first", b != null and root.get_children().all(func(n): return n.get_script() != RollPad))
	await roll(b)
	await type_in("12")
	b = await up(RollBox)
	ok("…the damage's box has the number typed in", said(b).contains("= %d" % (12 + int(a.toHit))), said(b))
	await roll(b)
	await type_in("6")
	ok("…two boxes and two pads", await ended() and boxes == 2, boxes)
	await _frames(8)
	var l := attacks_in(sent(net))
	ok("…both numbers go out", l.size() == 1 and int(l[0].roll) == 12 + int(a.toHit) and int(l[0].dmg) == 9, l)
	RollPad.set_real_dice(false)
	await done_with(sh)

# A natural 20 or 1 is on the line their roll makes (core/naturals.gd): the heart it gets by itself.
func _naturals() -> void:
	load("res://core/dice_feats.gd").share(["marble"])  # (a 1 and a 20 in one fight earn it: its card would come over a later question)
	RollPad.set_real_dice(true)
	var net = Net.get_net(self)
	var me := fighter()
	var sh := await shown(net, me)
	fresh(net)
	var line := func() -> Array:
		var l: Array = net.combat_log.filter(func(e): return str(e.get("k", "")) in ["hit", "check"])
		return [l.size(), load("res://core/naturals.gd").of(net, l[-1]).map(func(x): return x.n) if l.size() else []]
	net.combat_log = []
	go(sh.rail_attack.bind(atk(me, "Longsword")))
	await roll(await up(RollBox))
	await type_in("1")
	ok("a 1 to hit: the attack ends", await ended())
	await _frames(8)
	ok("…a miss in History, with their natural 1", line.call() == [1, [1]], [line.call(), net.combat_log])
	go(sh._roll_check.bind("Athletics", 5))
	await roll(await up(RollBox))
	await type_in("20")
	await ended()
	await _frames(8)
	ok("a check: a natural 20", line.call() == [2, [20]], net.combat_log.slice(-1))
	sh._log_id = str(net.combat_log[-1].id)  # (something could still help that one: its line had its id first)
	sh._status_set("conc", "Bless")
	go(sh._conc_roll.bind([4], 2))
	await roll(await up(RollBox))
	await type_in("1")
	await ended()
	await _frames(8)
	ok("a concentration save is in History too: a line of its own, a natural 1, what it came to", line.call() == [3, [1]] and str(net.combat_log[-1].get("said", "")) == "Bless ends", net.combat_log.slice(-2))
	RollPad.set_real_dice(false)
	net.combat_log = []
	await done_with(sh)

func slots(c: Dictionary, lv: int) -> int:
	return int(c.spellSlots.standard[lv - 1].used)

func mage(names: Array, cls := "Druid") -> Dictionary:
	var c := caster(cls, 5, "2014", names)
	c["spellSlots"] = {"standard": [{"level": 1, "max": 4, "used": 0}, {"level": 2, "max": 3, "used": 0}, {"level": 3, "max": 2, "used": 0}]}
	return c

func _spells() -> void:
	var net = Net.get_net(self)
	var c := mage(["Guiding Bolt", "Cure Wounds"])
	var sh := await shown(net, c)
	fresh(net)
	boxes = 0
	go(sh._cast.bind(0, 1))
	var b: Control = await up(RollBox)
	ok("a spell's attack: its box", said(b).contains("Guiding Bolt to hit"), said(b))
	await shut(b)
	await ended()
	await _frames(4)
	ok("closed: not cast, its slot back", slots(c, 1) == 0 and attacks_in(sent(net)).is_empty(), c.spellSlots)
	plain()
	fresh(net)
	go(sh._cast.bind(0, 1))
	await roll(await up(RollBox))
	b = await up(RollBox)
	ok("rolled: the damage's box", said(b).contains("Roll the damage, 4d6"), said(b))
	await roll(b)
	await ended()
	await _frames(8)
	ok("…its slot spent, and it went out", slots(c, 1) == 1 and attacks_in(sent(net)).size() == 1, c.spellSlots)
	fresh(net)
	boxes = 0
	c.state["damage"] = 20
	go(sh._cast.bind(1, 1))
	await pick("You")
	b = await up(RollBox)
	ok("healing: a box of its own", said(b).contains("Cure Wounds healing") and said(b).contains("1d8 + 4"), said(b))
	if b != null:
		await roll(b)
	ok("…one", await ended() and boxes == 1, boxes)
	await done_with(sh)

func _many() -> void:
	var net = Net.get_net(self)
	var c := mage(["Magic Missile", "Scorching Ray"], "Sorcerer")
	var sh := await shown(net, c)
	fresh(net)
	boxes = 0
	go(sh._cast.bind(0, 1))
	await pick("Goblin")
	await pick("The rest at Goblin")
	var b: Control = await up(RollBox)
	ok("Magic Missile: one box for its three darts", said(b).contains("Magic Missile: 3 darts") and said(b).contains("1d4 + 1"), said(b))
	if b != null:
		await roll(b)
	ok("…and no other", await ended() and boxes == 1, boxes)
	seed(2)
	fresh(net)
	boxes = 0
	go(sh._cast.bind(1, 2))
	await pick("Goblin")
	await pick("The rest at Goblin")
	for k in 3:
		b = await up(RollBox)
		ok("Scorching Ray %d: its own box, Cancel only on the first" % (k + 1), said(b).contains("attack %d" % (k + 1)) and (no_of(b) != null) == (k == 0), said(b))
		if b != null:
			await roll(b)
	ok("…three in all, its damage with each tap", await ended() and boxes == 3, boxes)
	RollPad.set_real_dice(true)
	fresh(net)
	boxes = 0
	go(sh._cast.bind(0, 1))
	await pick("Goblin")
	await pick("The rest at Goblin")
	await roll(await up(RollBox))
	for k in 3:
		await type_in(str(k + 1))
	ok("their own dice, Magic Missile: a box, then each dart's number", await ended() and boxes == 1, boxes)
	RollPad.set_real_dice(false)
	await done_with(sh)

# Cancel (the user, 2026-12-28: "no, wait, I don't want to do that"): while it can all still be taken back.
func no_of(b: Control) -> Control:
	return null if b == null else b.find_child("RollBoxNo", true, false)

func _cancel() -> void:
	var net = Net.get_net(self)
	var me := fighter()
	var sh := await shown(net, me)
	plain()
	fresh(net)
	boxes = 0
	go(sh.rail_attack.bind(atk(me, "Longsword")))
	var b: Control = await up(RollBox)
	var no := no_of(b)
	ok("an attack: Cancel beside Roll, as tall, inside the window", no != null and absf(no.size.y - b.find_child("RollBoxGo", true, false).size.y) < 1.0 and root.get_visible_rect().encloses(no.get_global_rect()) and no.get_global_rect().end.x < b.find_child("RollBoxGo", true, false).get_global_rect().position.x, said(b))
	await press(no.get_global_rect().get_center())
	ok("…tapped: no attack made, nothing sent", await ended() and boxes == 1 and attacks_in(sent(net)).is_empty() and int(net.turn.get("attacks", 0)) == 0, net.turn)
	go(sh.rail_attack.bind(atk(me, "Longsword")))
	await roll(await up(RollBox))
	b = await up(RollBox)
	ok("…and none on its damage: the d20 is seen", said(b).contains("Roll the damage") and no_of(b) == null, said(b))
	await roll(b)
	await ended()
	await _frames(8)
	fresh(net)
	go(sh._d20.bind("check", "str", 3, "Athletics"))
	b = await up(RollBox)
	ok("a check has it", no_of(b) != null)
	await press(no_of(b).get_global_rect().get_center())
	await ended()
	fresh(net)
	sh._last_hit = {}
	boxes = 0
	go(sh._roll_damage.bind(atk(me, "Longsword")))
	b = await up(RollBox)
	ok("damage tapped on its own: it says so, and has it", said(b).contains("Longsword damage") and said(b).contains("1d8 + 3") and no_of(b) != null, said(b))
	await press(no_of(b).get_global_rect().get_center())
	ok("…tapped: nothing sent", await ended() and boxes == 1 and attacks_in(sent(net)).is_empty(), sent(net))
	go(sh._roll_damage.bind(atk(me, "Longsword")))
	await roll(await up(RollBox))
	await ended()
	await _frames(8)
	ok("…rolled: that one box, and it goes out", boxes == 2 and attacks_in(sent(net)).size() == 1, [boxes, sent(net)])
	await done_with(sh)
	# Spells with no to-hit: asked before the slot goes.
	var c := mage(["Cure Wounds", "Fireball", "Magic Missile"], "Sorcerer")
	sh = await shown(net, c)
	c.state["damage"] = 20
	fresh(net)
	boxes = 0
	go(sh._cast.bind(0, 2))
	await pick("You")
	b = await up(RollBox)
	ok("healing, at level 2: its dice, its slot not gone yet", said(b).contains("2d8 + ") and no_of(b) != null and slots(c, 2) == 0, said(b))
	await press(no_of(b).get_global_rect().get_center())
	ok("…Cancel: no slot, no healing, no action", await ended() and slots(c, 2) == 0 and int(c.state.damage) == 20 and int(net.turn.get("acts", 0)) == 0 and boxes == 1, [c.spellSlots, c.state, net.turn])
	go(sh._cast.bind(2, 1))
	await pick("Goblin")
	await pick("The rest at Goblin")
	b = await up(RollBox)
	ok("Magic Missile has it", said(b).contains("3 darts") and no_of(b) != null, said(b))
	await press(no_of(b).get_global_rect().get_center())
	ok("…Cancel: no slot, nothing sent", await ended() and slots(c, 1) == 0 and attacks_in(sent(net)).is_empty(), c.spellSlots)
	boxes = 0
	go(sh._cast.bind(1, 3))
	b = await up(RollBox)
	ok("Fireball: its damage first, its slot not gone yet", said(b).contains("Fireball damage") and said(b).contains("8d6") and no_of(b) != null and slots(c, 3) == 0, said(b))
	await press(no_of(b).get_global_rect().get_center())
	await ended()
	await _frames(8)
	ok("…Cancel: no slot, no action, nothing sent", slots(c, 3) == 0 and int(net.turn.get("acts", 0)) == 0 and attacks_in(sent(net)).is_empty() and boxes == 1, [c.spellSlots, net.turn])
	go(sh._cast.bind(1, 3))
	await roll(await up(RollBox))
	await ended()
	await _frames(8)
	ok("…Roll: cast, with that one box", slots(c, 3) == 1 and boxes == 2 and attacks_in(sent(net)).size() == 1, [boxes, c.spellSlots, sent(net)])
	# A save that is owed has none.
	c.state["concentration"] = "Bless"
	go(sh._conc_roll.bind([10], 2))
	b = await up(RollBox)
	ok("a concentration save: no Cancel, it's owed", said(b).contains("Concentration save") and no_of(b) == null, said(b))
	if b != null:
		await roll(b)
	await ended()
	await done_with(sh)

# ---------- Duet's night list, 2026-12-29: what Cancel left behind, and rolls that can't be got out of ----------

func _given_back() -> void:
	var net = Net.get_net(self)
	for y in ["2014", "2024"]:
		var c := caster("Cleric", 5, y, ["Guiding Bolt"])
		c["spellSlots"] = {"standard": [{"level": 1, "max": 4, "used": 0}, {"level": 2, "max": 3, "used": 0}, {"level": 3, "max": 2, "used": 0}]}
		ItemPlay.drink(c, SrdItems.find("Potion of Invisibility", y))
		ok(y + " (invisible)", "Invisible" in Play.conditions(c), Play.conditions(c))
		var sh := await shown(net, c)
		for round in 2:
			fresh(net)
			go(sh._cast.bind(0, 1))
			var b: Control = await up(RollBox)
			ok("%s: Guiding Bolt's box%s" % [y, "" if round == 0 else ", cast again after a Cancel"], said(b).contains("Guiding Bolt to hit") and no_of(b) != null, said(b))
			if b != null:
				await press(no_of(b).get_global_rect().get_center())
			ok("…Cancel: the turn has no spell of it, its slot is back, still invisible", await ended() and (net.turn.get("spells", []) as Array).is_empty() and slots(c, 1) == 0 and "Invisible" in Play.conditions(c) and ItemPlay.records(c).size() == 1,
				[net.turn.get("spells"), c.spellSlots, Play.conditions(c)])
			await _frames(4)
		# …and in the same turn, with no fresh() between.
		plain()
		go(sh._cast.bind(0, 1))
		var b2: Control = await up(RollBox)
		ok(y + ": in the same turn, not refused as a second spell", said(b2).contains("Guiding Bolt to hit"), said(b2))
		if b2 != null:
			await roll(b2)
			await roll(await up(RollBox))
		await ended()
		await _frames(8)
		ok("…rolled: counted once, and the invisibility is over", (net.turn.get("spells", []) as Array).size() == 1 and slots(c, 1) == 1 and not ("Invisible" in Play.conditions(c)), [net.turn.get("spells"), Play.conditions(c)])
		await done_with(sh)
	# The DM's Undo of a heal takes it off the turn's spells too.
	var h := caster("Cleric", 5, "2024", ["Cure Wounds"])
	net.ch = h
	fresh(net)
	var id: String = net.spell_cast({"lv": 1, "slot": true, "ct": "action"})
	net.spell_cast({"lv": 0, "slot": false, "ct": "action"})
	net.heal_spent_keep("h1", "Cure Wounds", {"told": id}, "action")
	net._heal_back_in("h1")
	ok("the DM's Undo of a heal: off the turn's spells, the cantrip stays", (net.turn.spells as Array).size() == 1 and int(net.turn.spells[0].lv) == 0, net.turn.spells)

func _still_owed() -> void:
	var net = Net.get_net(self)
	var c := mage(["Scorching Ray"], "Sorcerer")
	var sh := await shown(net, c)
	plain()
	fresh(net)
	boxes = 0
	go(sh._stop_check.bind("Dispel Magic", "Bless", 5, "cha"))
	var b: Control = await up(RollBox)
	ok("Dispel Magic's check: no Cancel", said(b).contains("Dispel Magic") and no_of(b) == null, said(b))
	await shut(b)
	await _frames(3)
	b = await up(RollBox)
	ok("…a tap beside it: it comes back, and says why", not done and boxes == 2 and said(b).contains("has to be rolled"), [done, boxes, said(b)])
	RollPad.set_real_dice(true)
	await roll(b)
	var pad: Control = await up(RollPad)
	pad._finish({"cancel": true})
	await _frames(3)
	b = await up(RollBox)
	ok("…the number pad closed: it comes back", not done and boxes == 3 and b != null, [done, boxes])
	await roll(b)
	await type_in("15")
	ok("…a number: done", await ended() and boxes == 3, boxes)
	RollPad.set_real_dice(false)
	fresh(net)
	boxes = 0
	seed(2)
	go(sh._cast.bind(0, 2))
	await pick("Goblin")
	await pick("The rest at Goblin")
	await roll(await up(RollBox))
	b = await up(RollBox)
	await shut(b)
	await _frames(3)
	b = await up(RollBox)
	ok("a second ray closed: it comes back", said(b).contains("attack 2") and said(b).contains("has to be rolled"), said(b))
	await roll(b)
	await roll(await up(RollBox))
	ok("…all three rolled", await ended() and boxes == 4, boxes)
	await done_with(sh)

func _weapon_back() -> void:
	var net = Net.get_net(self)
	var c := mage(["Spiritual Weapon"], "Cleric")
	var sh := await shown(net, c)
	var rec: Dictionary = net.host_rec()
	SrdSpells.start_summon(c, "Spiritual Weapon", "sw1", 2, false, sh._fight_id(), "earlier")
	fresh(net)
	rec.tokens.append({"id": "sw1", "name": "Spiritual Weapon", "of": net.my_id(), "c": 9, "r": 8, "target": ""})
	net.role = "host"  # (it walks the weapon itself)
	var stood := func() -> Array: return [int(net.table_token("sw1").get("c", -1)), int(net.table_token("sw1").get("r", -1))]
	for how in ["Cancel", "Roll"]:
		plain()
		go(sh.summon_turn.bind("Spiritual Weapon"))
		await _frames(4)
		await pick("Goblin")
		var b: Control = null
		for i in 4:
			b = await up(RollBox)
			if b != null:
				break
		ok("Spiritual Weapon's later attack: its box, Cancel on it", said(b).contains("Spiritual Weapon to hit") and no_of(b) != null, said(b))
		if b == null:
			break
		var walked: bool = stood.call() != [9, 8]
		if how == "Cancel":
			await press(no_of(b).get_global_rect().get_center())
			ok("…Cancel: the bonus action is there again, the weapon back on its square", await ended() and net.turn.get("bonus", false) != true and not ("Bonus: Spiritual Weapon" in net.turn.did) and walked and stood.call() == [9, 8], [net.turn, walked, stood.call()])
		else:
			await roll(b)
			b = await up(RollBox)
			if b != null:
				await roll(b)
			ok("…Roll: the bonus action is used", await ended() and net.turn.get("bonus", false) == true and stood.call() != [9, 8], [net.turn, stood.call()])
	net.role = "guest"
	await done_with(sh)

func _steed() -> void:
	var net = Net.get_net(self)
	var c := mage([], "Paladin")
	var sd := Steed.make(c, "warhorse", "Celestial", 2, 7)
	Steed.start(c, sd, "st1")
	var sh := await shown(net, c)
	ok("(a steed with an attack)", (sd.get("attacks", []) as Array).size() > 0, sd)
	if (sd.get("attacks", []) as Array).size():
		plain()
		boxes = 0
		go(sh.steed_attack.bind(sd.attacks[0]))
		var b: Control = await up(RollBox)
		ok("the steed's attack: its to-hit", said(b).contains("Steed's") and said(b).contains("to hit"), said(b))
		await roll(b)
		b = await up(RollBox)
		ok("…and its damage", said(b).contains("Roll the damage"), said(b))
		if b != null:
			await roll(b)
		ok("…two boxes", await ended() and boxes == 2, boxes)
	await done_with(sh)

# In the window, upright and sideways, with long words.
func _fits() -> void:
	var was := root.size
	for sz in [Vector2i(720, 1560), Vector2i(1560, 720)]:
		root.size = sz
		await _frames(3)
		go(RollBox.ask.bind(self, {}, {"title": "Melf's Minute Meteors, a second meteor", "sub": "At the Very Long Named Goblin Captain · d20 + 11", "note": "Disadvantage: two d20s, the lower one counts (Poisoned, Restrained, a long reach)", "btn": "Roll the damage, 12d10 + 14"}))
		var b: Control = await up(RollBox)
		var r := (b.find_child("RollBoxGo", true, false) as Control).get_global_rect()
		var win := Rect2(Vector2.ZERO, b.size)
		ok("%s: its button is in the window, big enough for a thumb" % sz, win.encloses(r) and r.size.y >= 40 and r.size.x >= 120, [win, r])
		ok("…and all its words", _labels(b).all(func(l): return win.encloses(l.get_global_rect())), _labels(b).map(func(l): return l.get_global_rect()))
		await shut(b)
		ok("…closed beside it", await ended())
	root.size = was
