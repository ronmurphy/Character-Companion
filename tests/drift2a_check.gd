# Copies of one job that had drifted apart, round 2 (the audit for repeated code, 2026-12-26): the sheet and the table.
# With tests/mastery_check.gd's table and helpers. Through tests/all.sh (drift2a): its own settings. -- OUT_DIR
extends "res://tests/mastery_check.gd"

const Play := preload("res://core/play.gd")
const RollPad := preload("res://ui/roll_pad.gd")
const DmDo := preload("res://core/dm_do.gd")
const SrdSpells := preload("res://core/srd_spells.gd")
const ALL_OF_THEM := 35

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	out = args[0] if args.size() else "/tmp"
	var net = Net.get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.save_cb = func(): pass
	await _two_swings(net)
	await _rays(net)
	await _near(net)
	await _steed(net)
	await _dm_away(net)
	_word_saves(net)
	if ran != ALL_OF_THEM:
		print("FAIL %d checks ran, not %d: one crashed on the way (or ALL_OF_THEM is old)" % [ran, ALL_OF_THEM])
		failed += 1
	print("drift2a: %d failed" % failed)
	quit(1 if failed else 0)

func _sheet(net, me: Dictionary) -> Node:
	table_of(net, me)
	net.lock_off = true
	var sh = load("res://ui/sheet.gd").new().setup(me)
	root.add_child(sh)
	await _frames()
	return sh

# What the DM's device says of Eri's attack: a hit that does 6, unless more says otherwise.
func _said(net, id: String, what: String, more := {}) -> void:
	net._log_merge({"id": id, "k": "hit", "from": "%s (Eri)" % what, "to": "Goblin", "to_id": "g1", "by_dev": net.device_id(), "miss": false, "down": false, "undone": false, "taken": 6}.merged(more, true))
	net.combat_changed.emit()

# ---------- a second swing before the DM's device has answered the first ----------

func _two_swings(net) -> void:
	var axe := weapon("Greataxe", "1d12", "Slashing", ["Heavy", "Two-Handed"])
	var goliath := {"resources": [{"name": "Fire's Burn", "max": 3, "used": 0, "reset": "long"}], "features": [{"name": "Fire's Burn", "kind": "species"}]}
	var slots := {"standard": [{"level": 1, "max": 4, "used": 0}, {"level": 2, "max": 3, "used": 0}]}
	# [its hero, the chip that uses it, the one that doesn't]
	var asks := {
		"Divine Smite": [hero("Paladin", 5, [axe], "2014", {"features": [{"name": "Divine Smite"}], "spellSlots": slots}), "1st · 2d8", "No smite"],
		"Fire's Burn": [hero("Fighter", 5, [weapon("Greataxe", "1d12", "Slashing", [], {"baseType": "Club"})], "2024", goliath), "Use it · 1d10", "Not now"],
		"Cleave": [hero("Fighter", 5, [axe]), "Grik", "Nobody"]}
	for nm in asks:
		var q: Array = asks[nm]
		var swings := func(sh, me: Dictionary) -> void:  # two that go to the DM, the answers still out
			var n := 0
			for i in 60:
				seed(2000 + i)
				await sh.rail_attack(atk(me, "Greataxe"))
				n += attacks_in(sent(net)).size()
				if n >= 2:
					return
		# The first one missed, the second hit.
		var me: Dictionary = q[0].duplicate(true)
		var sh = await _sheet(net, me)
		await swings.call(sh, me)
		_said(net, "s1", "Greataxe", {"miss": true, "taken": 0})
		await _frames(8)
		var early := _label(q[1]) != null
		_said(net, "s2", "Greataxe")
		await _frames(8)
		ok("%s: a miss and a hit, both sent before the DM's word: asked, for the hit" % nm, not early and _label(q[1]) != null, [early, sh._asks.size()])
		sh.queue_free()
		await _frames()
		# Both hit.
		me = q[0].duplicate(true)
		sh = await _sheet(net, me)
		await swings.call(sh, me)
		_said(net, "b1", "Greataxe")
		_said(net, "b2", "Greataxe")
		await _frames(8)
		var asked := 0
		for i in 2:
			var no := _label(q[2])
			if no != null and _label(q[1]) != null:
				asked += 1
				tap(_up(no))
				await _frames(10)
		ok("…both hit: asked for each of them", asked == 2 and _label(q[1]) == null and sh._asks.is_empty(), [asked, sh._asks.size()])
		sh.queue_free()
		await _frames()
	# Cleave is once a turn: used on the first hit, the second one's question never comes, not while its dice are typed either.
	var me: Dictionary = asks["Cleave"][0].duplicate(true)
	var sh = await _sheet(net, me)
	for id in ["c1", "c2"]:
		sh._cleave_watch(atk(me, "Greataxe"))
	_said(net, "c1", "Greataxe")
	_said(net, "c2", "Greataxe")
	await _frames(8)
	RollPad.set_real_dice(true)
	tap(_up(_label("Grik")))
	await _frames(10)
	var pads := root.get_children().filter(func(p): return p.get_script() == RollPad)
	ok("Cleave used on the first hit: its attack's dice, and no second question over them", pads.size() == 1 and _label("Cleave · who else?") == null, [pads.size()])
	for i in 3:
		for p in root.get_children():
			if p.get_script() == RollPad:
				p._finish({"n": 15} if i == 0 else {"app": true})
		await _frames(10)
	RollPad.set_real_dice(false)
	ok("…nor after it", attacks_in(sent(net)).any(func(r): return str(r.attack) == "Greataxe (Cleave)") and _label("Cleave · who else?") == null and sh._asks.is_empty(), [sh._cleaved, sh._asks.size()])
	sh.queue_free()
	net.lock_off = false
	await _frames()
	# A phone turned with two of them waiting: both go over.
	me = asks["Fire's Burn"][0].duplicate(true)
	sh = await _sheet(net, me)
	for i in 2:
		await sh._gift(atk(me, "Greataxe"), i == 1, true, {"lines": [], "add": 0})
	var sh2 = load("res://ui/sheet.gd").new().setup(me)
	root.add_child(sh2)
	sh.queue_free()
	await _frames(6)
	_said(net, "t1", "Greataxe", {"miss": true, "taken": 0})
	_said(net, "t2", "Greataxe")
	await _frames(8)
	ok("the phone turned with two waiting: the second one is still asked, with its critical hit's dice", _label("Use it · 2d10") != null, sh2._gift_wait)
	sh2.queue_free()
	await _frames()

# ---------- Scorching Ray and a goliath's gift: "when you hit a target with an attack roll" ----------

func _rays(net) -> void:
	var ray: Dictionary = SrdSpells.find("Scorching Ray", "2024").duplicate(true)
	ray.merge({"source": "Sorcerer", "ability": "cha", "prepared": true}, true)
	var me := hero("Sorcerer", 5, [], "2024", {"spells": [ray], "spellSlots": {"standard": [{"level": 1, "max": 4, "used": 0}, {"level": 2, "max": 9, "used": 0}]},
		"resources": [{"name": "Fire's Burn", "max": 3, "used": 0, "reset": "long"}], "features": [{"name": "Fire's Burn", "kind": "species"}]})
	var sh = await _sheet(net, me)
	var went := []
	for i in 20:  # (a ray's natural 1 sends nothing)
		seed(40 + i)
		sh._cast(0, 2)
		await _frames(8)
		for w in ["Grik", "Far one"]:
			var all := _labels(root).filter(func(l): return l.text == w and l.is_visible_in_tree())
			tap(_up(all[-1]) if all.size() else null)
			await _frames(6)
		went = attacks_in(sent(net))
		if went.size() == 3:
			break
		sh._gift_wait.clear()
	ok("three rays at three of them: each waits for its own word", went.map(func(r): return str(r.to_id)) == ["g1", "g2", "g3"] and sh._gift_wait.map(func(w): return str(w.tg.id)) == ["g1", "g2", "g3"], [went.size(), sh._gift_wait])
	_said(net, "r1", "Scorching Ray", {"miss": true, "taken": 0})
	_said(net, "r2", "Scorching Ray", {"to": "Grik", "to_id": "g2"})
	await _frames(8)
	ok("…the second one hits: Fire's Burn is asked", _label("Fire's Burn · on this hit?") != null)
	tap(_up(_label("Use it · 1d10")))
	await _frames(12)
	went = attacks_in(sent(net))
	ok("…and goes at that one, for one use", went.size() == 1 and str(went[0].attack) == "Fire's Burn" and str(went[0].to_id) == "g2" and int(me.resources[0].used) == 1, went)
	sh.queue_free()
	await _frames()

# ---------- who else is near: my fight's, and not behind a wall ----------

func _near(net) -> void:
	var asks := {
		"Superior Hunter's Prey": ["_prey_ask", hero("Fighter", 5), {"dice": "1d6"}, "Far one"],
		"Cleave": ["_cleave_ask", hero("Fighter", 5, [weapon("Greataxe", "1d12", "Slashing", ["Heavy", "Two-Handed"])]), {}, "Far one"],
		"Withdraw": ["_sneak_ask", hero("Rogue", 5, [weapon("Shortsword", "1d6", "Piercing", ["Finesse", "Light"])], "2024", {"features": [{"name": "Sneak Attack"}, {"name": "Cunning Strike"}]}),
			{"n": 3, "crit": false, "typ": "piercing", "why": "", "iff": false, "wm": "", "off": false, "down": true}, "Withdraw · up to 15 ft"]}
	for nm in asks:
		var q: Array = asks[nm]
		var got := []
		for how in ["", "fight", "wall"]:
			var me: Dictionary = q[1].duplicate(true)
			var sh = await _sheet(net, me)
			var toks: Array = me.maps[0].tokens
			toks[2].hp = 0  # Grik's out of it: the Far one is who's asked about, beside the Goblin and within 10 ft of her
			toks[3].merge({"c": 6, "r": 6}, true)
			toks[2].merge({"c": 20, "r": 20}, true)
			if how == "fight":
				net.fight.list = net.fight.list.filter(func(e): return str(e.id) != "g3")
			elif how == "wall":
				me.maps[0]["walls"] = [{"a": [0, 6], "b": [30, 6], "k": "wall"}]
			var w: Dictionary = {"name": "Greataxe", "turn": "x", "ms": Time.get_ticks_msec(), "seen": [], "tg": toks[1].duplicate(), "line": "h1"}.merged(q[2].duplicate(true), true)
			if nm == "Cleave":
				w["a"] = atk(me, "Greataxe")
			sh.call(q[0], w)
			await _frames(8)
			got.append(_label(q[3]) != null)
			sh.queue_free()
			await _frames()
		ok("%s: the one near by, but not another fight's, nor one behind a wall" % nm, got == [true, false, false], got)

# ---------- the steed's attack ----------

func _steed(net) -> void:
	var me := hero("Fighter", 13, [], "2024", {"features": [{"name": "Studied Attacks"}]})
	var sh = await _sheet(net, me)
	var hooves := {"name": "Hooves", "hit": 5, "dice": "1d8 + 3", "type": "bludgeoning"}
	var attack := func(want: Callable) -> Dictionary:  # what went to the DM, or its line in History for a natural 1
		for i in 80:
			seed(300 + i)
			net.combat_log = []
			sent(net)
			await sh.steed_attack(hooves)
			await _frames(3)
			var a := attacks_in(sent(net))
			var x: Dictionary = a[0] if a.size() else (net.combat_log[0] if net.combat_log.size() else {})
			if want.call(x, a.size() > 0):
				return x
		return {}
	var one: Dictionary = await attack.call(func(_x, went): return not went)
	ok("the steed's natural 1: a line in History, as any other's", str(one.get("from", "")) == "Steed's Hooves (Eri)" and one.get("miss", false) == true and str(one.rolls).contains("d20 (1) + 5 = 6"), one)
	ok("…and no Studied Attacks for its rider", sh._studied.is_empty(), sh._studied)
	var plain: Dictionary = await attack.call(func(x, went): return went and not x.crit)
	ok("nothing on the target: one d20, its dice once", not str(plain.rolls).contains("dvantage") and str(plain.rolls).contains("1d8") and plain.critical == false, plain.get("rolls"))
	Fight.set_cond(net.fight, "g1", "Paralyzed", true)
	var held: Dictionary = await attack.call(func(x, went): return went and not x.crit)
	ok("a paralyzed target: advantage, and a critical hit if it hits", str(held.rolls).contains("Advantage: ") and str(held.rolls).contains("Goblin is paralyzed") and str(held.rolls).contains("2d8") and held.critical == true, held.get("rolls"))
	Fight.entry(net.fight, "g1").conds = []
	Fight.mast_put(net.fight, "g1", {"p": "Vex", "by": "eri", "uid": "v1"})
	Play.set_condition(me, "Poisoned", true)
	var mine: Dictionary = await attack.call(func(x, went): return went and not x.crit)
	ok("what's the rider's own isn't the steed's: Vex, their Poisoned", not str(mine.rolls).contains("dvantage") and not sh._target_fx({"steed": true}).get("adv", []).size(), mine.get("rolls"))
	# With the player's own dice: the pad says to roll two.
	Fight.set_cond(net.fight, "g1", "Paralyzed", true)
	RollPad.set_real_dice(true)
	sent(net)
	sh.steed_attack(hooves)
	await _frames()
	var says := _label_with("roll two d20s and keep the higher") != null
	for i in 2:
		for p in root.get_children():
			if p.get_script() == RollPad:
				p._finish({"n": 14} if i == 0 else {"app": true})
		await _frames(6)
	RollPad.set_real_dice(false)
	var typed := attacks_in(sent(net))
	ok("…with their own dice: the pad says two d20s, and the one they kept counts", says and typed.size() == 1 and int(typed[0].roll) == 19 and str(typed[0].rolls).contains("you kept 14"), [says, typed])
	sh.queue_free()
	await _frames()

# ---------- a guest DM's phone asleep: an attack says so, as a heal does ----------

func _dm_away(net) -> void:
	var me := hero("Paladin", 5, [weapon("Longsword", "1d8", "Slashing")], "2014", {"features": [{"name": "Divine Smite"}], "spellSlots": {"standard": [{"level": 1, "max": 4, "used": 0}]}})
	var sh = await _sheet(net, me)
	net._guest_players = [{"id": "dmdev", "name": "DM", "dm": true}, {"id": net.device_id(), "name": "Eri"}]
	var swing := func() -> Array:  # what's in the queue for the DM's device after one that isn't a natural 1
		net.combat_log = []
		sent(net)
		for i in 40:
			seed(700 + i)
			await sh.rail_attack(atk(me, "Longsword"))
			await _frames()
			if not sh._smite_wait.is_empty() or net.combat_log.any(func(e): return e.get("dm_away", false)):
				break
			net.combat_log = []
		return attacks_in(sent(net))
	net.alert = {}
	var here: Array = await swing.call()
	ok("the DM's phone awake: the attack goes there, nothing said", here.size() == 1 and net.alert.is_empty(), [here.size(), net.alert])
	sh._smite_wait.clear()
	net._guest_players[0]["away"] = true
	var gone: Array = await swing.call()
	ok("asleep: nothing goes to it, and the player's told", gone.is_empty() and str(net.alert.get("text", "")) == "The DM is away: tell them about your Longsword (it's in the history).", [gone.size(), net.alert])
	var e: Dictionary = net.combat_log[-1] if net.combat_log.size() else {}
	ok("…its line in History has the roll and the damage, and says it wasn't delivered", str(e.get("to", "")) == "Goblin" and int(e.get("dmg", 0)) > 0 and str(e.get("rolls", "")).contains("to hit")
		and str(CombatLog.words(e, sh.t, false)[1]).ends_with("slashing · not delivered: the DM was away, tell them"), [e, CombatLog.words(e, sh.t, false)])
	net.combat_changed.emit()
	await _frames(8)
	ok("…and Divine Smite isn't asked on it", sh._smite_wait.is_empty() and sh._asks.is_empty() and _label("No smite") == null, sh._smite_wait)
	net.alert = {}
	sent(net)
	net.send_react({"name": "Shield", "who": "Eri", "hit": "x1"})
	ok("a reaction the same", str(net.alert.get("text", "")).contains("your Shield") and not sent(net).any(func(m): return m.get("t") == "relay"), net.alert)
	net._guest_players = []
	net.reaction_used = false
	sh.queue_free()
	await _frames()

# ---------- a save the DM asks for in words (core/dm_do.gd) ----------

func _word_saves(net) -> void:
	table_of(net, hero())
	net.role = "host"
	net.dm = ""
	net.combat_log = []
	var toks: Array = net.host_rec().tokens
	var who := func(k: int) -> Dictionary: return {"tk": toks[k], "dev": "", "name": str(toks[k].name), "player": false}
	var c := {"net": net, "m": null, "rec": net.host_rec(), "new": []}
	var step := {"ab": "dex", "dc": 30, "dmg": {}, "half": false, "why": "Fire Breath", "from": ""}
	var r: Dictionary = DmDo._save(c, step, [who.call(1), who.call(2)])
	var mine: Array = net.combat_log.filter(func(e): return str(e.get("k", "")) == "check")
	ok("each creature's save is a line in the DM's History", mine.map(func(e): return str(e.who)) == ["Goblin", "Grik"] and mine.all(func(e): return str(e.what) == "DEX save" and str(e.said).begins_with("Fire Breath · fails (") and str(e.said).ends_with("DC 30") and e.dm_only == true), mine)
	ok("…a goblin has no Legendary Resistance to name", not str(r.said).contains("Legendary"), r)
	# Cover: the Goblin at 6,5 stands between the one it comes from (Eri's square) and the Far one.
	toks[2].merge({"c": 20, "r": 20}, true)
	for how in [["dex", "eri", true], ["dex", "", false], ["wis", "eri", false]]:
		r = DmDo._save(c, step.merged({"ab": how[0], "from": how[1]}, true), [who.call(3)])
		ok("a %s save %s: %s" % [str(how[0]).to_upper(), "from Eri, a goblin between them" if how[1] != "" else "from nobody named", "+2 cover" if how[2] else "no cover"], str(r.said).contains(", +2 cover") == how[2], r.said)
	for x in [["Eri", "eri"], ["a trap", ""]]:
		var st: Dictionary = DmDo._check(c, {"do": "save", "who": "Far one", "ability": "dex", "dc": 30, "from": x[0]})
		ok("the step's from: %s" % x[0], str(st.get("from", "?")) == x[1] and not st.has("err"), st)
	toks[3].merge({"name": "Adult Red Dragon", "art": "adult-red-dragon", "hp": 200, "hp_max": 256, "lr": 1}, true)
	r = DmDo._save(c, step, [who.call(3)])
	ok("a dragon that fails: its Legendary Resistance is named, with what's left", str(r.said).contains("Legendary Resistance, 2 of 3 left"), r.said)
	toks[3]["lr"] = 3
	r = DmDo._save(c, step, [who.call(3)])
	ok("…none left: not named", not str(r.said).contains("Legendary"), r.said)
	net.role = "guest"
