# Copies of one job that had drifted apart, round 2 (the audit for repeated code, 2026-12-26): the sheet and the table.
# With tests/mastery_check.gd's table and helpers. Through tests/all.sh (drift2a): its own settings. -- OUT_DIR
extends "res://tests/mastery_check.gd"

const Play := preload("res://core/play.gd")
const RollPad := preload("res://ui/roll_pad.gd")
const DmDo := preload("res://core/dm_do.gd")
const SrdSpells := preload("res://core/srd_spells.gd")
const ALL_OF_THEM := 69

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	out = args[0] if args.size() else "/tmp"
	var net = Net.get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.save_cb = func(): pass
	await _two_swings(net)
	await _by_id(net)
	await _rays(net)
	await _rays_alone(net)
	await _near(net)
	await _steed(net)
	await _dm_away(net)
	await _away_rest(net)
	await _wakes(net)
	_word_saves(net)
	if ran != ALL_OF_THEM:
		print("FAIL %d checks ran, not %d: one crashed on the way (or ALL_OF_THEM is old)" % [ran, ALL_OF_THEM])
		failed += 1
	print("drift2a: %d failed" % failed)
	quit(1 if failed else 0)

# Dice in the air till they're said to be down.
class FakeTray extends CanvasLayer:
	signal landed
	var down := false
	func is_down() -> bool:
		return down

# A map on screen: Grik is who's tapped.
class FakeMap extends Control:
	var toks := []
	func current() -> Dictionary:
		return {}
	func _table_map(_rec) -> bool:
		return true
	func _tokens() -> Array:
		return toks
	func ask_who_on_map_for(_what: String) -> Dictionary:
		return {"id": "g2", "name": "Grik"}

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

# ---------- each attack's own id (r.log), whatever order the answers come in ----------

func _by_id(net) -> void:
	var me := hero("Fighter", 5, [weapon("Greataxe", "1d12", "Slashing", [], {"baseType": "Club"})], "2024",
		{"resources": [{"name": "Fire's Burn", "max": 3, "used": 0, "reset": "long"}], "features": [{"name": "Fire's Burn", "kind": "species"}]})
	var axe := atk(me, "Greataxe")
	# Two swings, the second a critical hit; how: the DM's app. Which of them is asked about, by its dice.
	var ask := func(how: String, says: Array) -> Array:
		var sh = await _sheet(net, me)
		for i in 2:
			await sh._gift(axe, i == 1, true, {"lines": [], "add": 0})
			sh._send_attack("Greataxe", 15, i == 1, 6, "slashing", false)
			await _frames()
		var went := attacks_in(sent(net))
		var got := [went.size() == 2 and str(went[0].get("log", "")) != "" and str(went[0].get("log", "")) != str(went[1].get("log", ""))]
		for x in says:
			_said(net, str(went[x[0]].get("log", "")) if how == "new" else "own%d" % int(x[0]), "Greataxe", {} if x[1] else {"miss": true, "taken": 0})
			await _frames(8)
			got.append("crit" if _label("Use it · 2d10") != null else ("plain" if _label("Use it · 1d10") != null else ""))
		sh.queue_free()
		await _frames()
		return got
	var got: Array = await ask.call("new", [[1, true], [0, false]])
	ok("the second swing's hit heard first: asked with its own dice", got == [true, "crit", "crit"], got)
	got = await ask.call("new", [[1, false], [0, true]])
	ok("…its miss first: the first one's question comes with its own", got == [true, "", "plain"], got)
	got = await ask.call("old", [[0, false], [1, true]])
	ok("a DM's app that writes lines of its own: by their order, as before", got == [true, "", "crit"], got)
	# Two of Scorching Ray's at one creature: their waits first, then both go.
	var sh = await _sheet(net, me)
	for i in 2:
		await sh._gift({"kind": "spell", "name": "Scorching Ray", "type": "fire"}, i == 1, true, {"lines": [], "add": 0})
	for i in 2:
		sh._send_attack("Scorching Ray", 15, i == 1, 6, "fire", false)
	await _frames()
	var went := attacks_in(sent(net))
	ok("two rays at one creature: each wait has its own ray's id", went.map(func(r): return r.get("log")) == sh._gift_wait.map(func(w): return w.get("sent")) and went.size() == 2 and went[0].log != went[1].log, [went.size(), sh._gift_wait])
	# What's once a turn, on the first swing: the second one's miss doesn't give it back.
	sh._sneak = {"turn": "t", "from": "Greataxe (Eri)", "seen": []}
	for i in 2:
		sh._send_attack("Greataxe", 15, false, 6, "slashing", false)
	await _frames()
	went = attacks_in(sent(net))
	_said(net, str(went[1].log), "Greataxe", {"miss": true, "taken": 0})
	var first: String = sh._sneak_used("t", net)
	_said(net, str(went[0].log), "Greataxe")
	ok("Sneak Attack on the first swing, the second one's miss heard first: still used", [first, sh._sneak_used("t", net)] == ["ask", "yes"], [first, sh._sneak])
	# One casting at two creatures, its message made once: a line each.
	for id in ["g1", "g2"]:
		sh._send_attack("Chromatic Orb", 15, false, 6, "fire", false, {"log": "orb1", "aim": {"id": id, "name": id}})
	await _frames()
	went = attacks_in(sent(net))
	ok("one casting at two: an id each", went.size() == 2 and str(went[0].log) == "orb1" and not str(went[1].log) in ["", "orb1"], went)
	# The phone turned: the ids go over too.
	var gave: Array = sh._line_gave
	var sh2 = load("res://ui/sheet.gd").new().setup(me)
	root.add_child(sh2)
	sh.queue_free()
	await _frames(6)
	ok("the phone turned: the ids given out go over", gave.size() > 0 and sh2._line_gave == gave, sh2._line_gave)
	sh2.queue_free()
	# The DM's device: the line has that id, with no roll to hit too.
	net.role = "host"
	net.dm = ""
	HitCard.player_attack(self, Themes.get_theme("obsidian"), {"who": "Eri", "dev": "dev1", "to_id": "g1", "attack": "Sacred Flame", "dmg": 3, "type": "radiant", "save": true, "save_ab": "dex", "dc": 10, "nofx": true, "log": "sf1"}, net)
	await _frames()
	ok("on the DM's device: a save's line has its attack's id", str(net.log_entry("sf1").get("from", "")) == "Sacred Flame (Eri)", net.combat_log)
	# What a miss did is kept for the same attack come again (Stroke of Luck): every attack has an id now, so for the last 40.
	HitCard._judged.clear()
	var kept := []
	for i in 45:
		HitCard.player_attack(self, Themes.get_theme("obsidian"), {"who": "Eri", "dev": "dev1", "to_id": "g1", "attack": "Longsword", "dmg": 3, "type": "slashing", "roll": 2, "nofx": true, "log": "m%d" % i}, net)
		if i in [39, 44]:
			kept.append([HitCard._judged.has("m0"), HitCard._judged.size()])
	ok("the 40 attacks before this one are kept for a miss turned, no more", kept == [[true, 40], [false, 40]], kept)
	await _frames()
	# Divine Smite: an undead by the one the swing hit, not by who's aimed at once it's asked.
	var pal := hero("Paladin", 5, [weapon("Longsword", "1d8", "Slashing")], "2014", {"features": [{"name": "Divine Smite"}], "spellSlots": {"standard": [{"level": 1, "max": 4, "used": 0}]}})
	sh = await _sheet(net, pal)
	pal.maps[0].tokens[1]["art"] = "skeleton"
	await sh._smite(atk(pal, "Longsword"), false, true, {"lines": [], "add": 0, "maybe": 0})
	sh._send_attack("Longsword", 15, false, 6, "slashing", false)
	await _frames()
	went = attacks_in(sent(net))
	pal.maps[0].tokens[0]["target"] = "g2"
	_said(net, str(went[0].log), "Longsword")
	await _frames(8)
	tap(_up(_label("1st · 2d8")))
	await _frames(12)
	went = attacks_in(sent(net))
	ok("a smite on a skeleton, a goblin aimed at since: its 1d8 more", went.size() == 1 and str(went[0].to_id) == "g1" and str(went[0].rolls).contains("3d8") and str(went[0].rolls).contains("an undead"), went)
	sh.queue_free()
	net.lock_off = false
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

# With no table each ray asks as it's rolled: which one is in the question.
func _rays_alone(net) -> void:
	var ray: Dictionary = SrdSpells.find("Scorching Ray", "2024").duplicate(true)
	ray.merge({"source": "Sorcerer", "ability": "cha", "prepared": true}, true)
	var me := hero("Sorcerer", 5, [], "2024", {"spells": [ray], "spellSlots": {"standard": [{"level": 1, "max": 4, "used": 0}, {"level": 2, "max": 9, "used": 0}]},
		"resources": [{"name": "Fire's Burn", "max": 3, "used": 0, "reset": "long"}], "features": [{"name": "Fire's Burn", "kind": "species"}]})
	var sh = await _sheet(net, me)
	net.role = ""
	net.fight = {}
	var asked := []
	for i in 20:  # (a ray's natural 1 asks nothing)
		seed(60 + i)
		asked = []
		sh._cast(0, 2)
		for k in 3:
			await _frames(8)
			var l := _label_with("Fire's Burn · ")
			if l != null:
				asked.append(l.text)
				tap(_up(_label("Not now")))
		await _frames(8)
		if asked.size() == 3:
			break
	ok("no table: each ray's question says which ray", asked == ["Fire's Burn · if Ray 1 hits?", "Fire's Burn · if Ray 2 hits?", "Fire's Burn · if Ray 3 hits?"], asked)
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
		for how in ["", "fight", "wall", "window"]:
			var me: Dictionary = q[1].duplicate(true)
			var sh = await _sheet(net, me)
			var toks: Array = me.maps[0].tokens
			toks[2].hp = 0  # Grik's out of it: the Far one is who's asked about, beside the Goblin and within 10 ft of her
			toks[3].merge({"c": 6, "r": 6}, true)
			toks[2].merge({"c": 20, "r": 20}, true)
			if how == "fight":
				net.fight.list = net.fight.list.filter(func(e): return str(e.id) != "g3")
			elif how != "":
				me.maps[0]["walls"] = [{"a": [0, 6], "b": [30, 6], "k": how}]
			var w: Dictionary = {"name": "Greataxe", "turn": "x", "ms": Time.get_ticks_msec(), "seen": [], "tg": toks[1].duplicate(), "line": "h1"}.merged(q[2].duplicate(true), true)
			if nm == "Cleave":
				w["a"] = atk(me, "Greataxe")
			sh.call(q[0], w)
			await _frames(8)
			got.append(_label(q[3]) != null)
			sh.queue_free()
			await _frames()
		var sees: bool = nm == "Superior Hunter's Prey"  # "that you can see": no reach, no steps
		ok("%s: the one near by, but not another fight's, nor one behind a wall%s" % [nm, "; through a window, yes" if sees else " or a window"], got == [true, false, false, sees], got)

# ---------- the steed's attack ----------

func _steed(net) -> void:
	var me := hero("Fighter", 13, [], "2024", {"features": [{"name": "Studied Attacks"}]})
	var sh = await _sheet(net, me)
	var hooves := {"name": "Hooves", "hit": 5, "dice": "1d8 + 3", "type": "bludgeoning"}
	var asked := [false]
	var attack := func(want: Callable) -> Dictionary:  # what went to the DM, or its line in History for a natural 1
		for i in 80:
			seed(300 + i)
			net.combat_log = []
			sent(net)
			sh.steed_attack(hooves)
			await _frames(4)
			if _label("Who are you attacking?") != null:
				asked[0] = true
				tap(_up(_label("Attack anyway")))
				await _frames(6)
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
	# Sent in on its own (me.state.steed): from where it stands, not its rider.
	var toks: Array = me.maps[0].tokens
	me.state["steed"] = {"id": "st1", "name": "Warhorse", "mounted": false}
	toks[0].merge({"c": 15, "r": 15}, true)
	ok("its rider far off and no token of its own: beside its target", sh._target_fx({"steed": true}).crit == true)
	toks.append({"id": "st1", "name": "Warhorse", "of": net.my_id(), "steed": true, "c": 6, "r": 4})
	var by_it: bool = sh._target_fx({"steed": true}).crit
	asked[0] = false
	var from_it: Dictionary = await attack.call(func(_x, went): return went)
	ok("…its target beside it is in reach, wherever its rider is: no question", not asked[0])
	var HC = load("res://ui/hit_card.gd")
	ok("…and on the DM's card it comes from the steed (its cover, its flight on the maps); without a token of its own, from its rider", HC._from_id(net, from_it) == "st1"
		and plain.get("from_id", "") == "" and HC._from_id(net, plain.merged({"dev": net.device_id()}, true)) == str(toks[0].id), [from_it.get("from_id"), plain.get("from_id")])
	# An enemy come up beside the steed while its target is further off: the question, with that one in reach.
	toks[1].merge({"c": 11, "r": 4}, true)
	toks[2].merge({"c": 6, "r": 5}, true)
	sh.steed_attack(hooves)
	await _frames(4)
	var near := _label("Grik is right beside you.") != null and _label("in reach") != null and _label("your target · 5 squares") != null
	tap(_up(_label("Grik")))
	await _frames(6)
	ok("…its target gone, another beside it: asked, measured from the steed, and that one's yours", near and str(toks[0].target) == "g2", [near, toks[0]])
	# The steed is in no fight of its own: its rider's says who counts.
	var list: Array = net.fight.list
	net.fight.list = list.filter(func(x): return not str(x.id) in ["g2", "g3"])
	load("res://ui/target_pick.gd")._told.clear()
	ok("…not about those that aren't in its rider's fight", load("res://ui/target_pick.gd").threat_near(self, "g1", "st1").is_empty())
	net.fight.list = list
	# On a map its target is tapped: beside the steed, that's settled.
	var map := FakeMap.new()
	map.toks = toks
	map.add_to_group("cc_maps")
	root.add_child(map)
	toks[0].erase("target")
	var at := ["?"]
	sh._aim_stand = "st1"
	(func(): at[0] = await sh._aim_first("Steed's Hooves", 5)).call()
	await _frames(4)
	ok("…tapped on the map, beside the steed: no list after it", at[0] == " → Grik" and _label("Who are you attacking?") == null, at)
	map.free()
	toks[0]["target"] = "g1"
	toks[1].merge({"c": 6, "r": 5}, true)
	toks[2].merge({"c": 6, "r": 6}, true)
	toks[0].merge({"c": 5, "r": 5}, true)
	toks[-1].merge({"c": 15, "r": 15}, true)
	asked[0] = false
	var far: Dictionary = await attack.call(func(x, went): return went and not x.crit)
	ok("the steed beside a paralyzed one, its rider far off: a critical hit if it hits; the other way round: none", by_it and far.get("critical") == false and not str(far.rolls).contains("2d8"), [by_it, far.get("rolls")])
	ok("…and that one is out of its reach, though beside its rider: asked", asked[0])
	at[0] = "?"
	(func(): at[0] = await sh._aim_first("Longsword", 5)).call()
	await _frames()
	ok("…its rider's own swing at it after that: not asked", at[0] == " → Goblin", at)
	toks.pop_back()
	me.state.erase("steed")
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
			sh.rail_attack(atk(me, "Longsword"))  # (not awaited: asleep, it stops at the smite's question)
			await _frames(8)
			tap(_up(_label("No smite")))
			await _frames(8)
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
	# What a hit does more is asked at once then, as with no table.
	sh.rail_attack(atk(me, "Longsword"))
	await _frames(8)
	for i in 40:  # (a natural 1 asks nothing)
		if _label("1st · 2d8") != null or _label("1st · 4d8") != null:
			break
		sh.rail_attack(atk(me, "Longsword"))
		await _frames(8)
	var chip := _label("1st · 2d8") if _label("1st · 2d8") != null else _label("1st · 4d8")
	ok("…Divine Smite is asked at once", chip != null and sh._smite_wait.is_empty() and sh._asks.is_empty(), sh._smite_wait)
	net.combat_log = []
	tap(_up(chip))
	await _frames(12)
	e = net.combat_log[-1] if net.combat_log.size() else {}
	ok("…its dice in the same line that wasn't delivered, its slot spent", e.get("dm_away", false) == true and str(e.get("rolls", "")).contains("Divine Smite: ") and int(me.spellSlots.standard[0].used) == 1, [e, me.spellSlots])
	sh._sneak = {"turn": "t", "from": "Longsword (Eri)", "seen": [], "sent": str(e.get("id", ""))}
	ok("…once a turn: nobody has said that hit landed, so the next one says \"if\"", sh._once_used(sh._sneak, "t", net) == "ask", sh._sneak)
	net.alert = {}
	sent(net)
	net.send_react({"name": "Shield", "who": "Eri", "hit": "x1"})
	ok("a reaction the same", str(net.alert.get("text", "")).contains("your Shield") and not sent(net).any(func(m): return m.get("t") == "relay"), net.alert)
	net._guest_players = []
	net.reaction_used = false
	sh.queue_free()
	await _frames()

# …and the rest of what a hit brings: at once, "if it hits", nothing left waiting.
func _away_rest(net) -> void:
	net._guest_players = [{"id": "dmdev", "name": "DM", "dm": true, "away": true}, {"id": net.device_id(), "name": "Eri"}]
	var me := hero("Fighter", 5, [weapon("Greataxe", "1d12", "Slashing", [], {"baseType": "Club"})], "2024",
		{"resources": [{"name": "Fire's Burn", "max": 3, "used": 0, "reset": "long"}], "features": [{"name": "Fire's Burn", "kind": "species"}]})
	var sh = await _sheet(net, me)
	var rr := {"lines": [], "add": 0}
	sh._gift(atk(me, "Greataxe"), false, true, rr)
	await _frames(8)
	var up: bool = _label("Fire's Burn · on this hit?") != null and sh._gift_wait.is_empty()
	tap(_up(_label("Use it · 1d10")))
	await _frames(8)
	ok("asleep, a goliath's gift: asked at once, its dice in the attack's own", up and int(rr.add) > 0 and int(me.resources[0].used) == 1, [up, rr, sh._gift_wait])
	var axe := atk(me, "Greataxe")
	rr = {"lines": [], "add": 0, "maybe": 0}
	sh._drain({"name": "Vampiric Touch"}, 6, rr)
	sh._coat(axe, false, rr, {"key": "x", "shots": 0, "p": {"name": "Poison", "does": "a CON save", "once": true}})
	sh._cleave_watch(axe.merged({"mastery": "Cleave", "cleave": "1d12 Slashing"}, true))
	ok("…Vampiric Touch and a poisoned blade: said in the attack's own lines; Cleave: nothing left waiting", rr.lines.size() == 2 and rr.lines.all(func(l): return str(l[0]).begins_with("If it hits, ")) and [sh._drain_wait, sh._coat_wait, sh._cleave_wait] == [[], [], []], [rr.lines, sh._cleave_wait])
	sh._slay({"name": "Longbow", "ammo": {"name": "Arrow of Slaying", "slay": "dragon"}}, rr)
	await _frames(8)
	up = _label("Yes, roll %s" % load("res://core/ammo.gd").SLAY.dice) != null
	tap(_up(_label("No")))
	await _frames(8)
	sh._turn_rider(axe, false, rr, net, "Divine Strike", {"dice": "1d8", "type": "radiant", "picks": ["radiant", "necrotic"], "any": true}, "slashing")
	await _frames(8)
	up = up and _label_with("Divine Strike · ") != null
	tap(_up(_label("Radiant")))
	await _frames(8)
	ok("…a slaying arrow and Divine Strike's type: asked at once", up and int(rr.add) > 0 and sh._slay_wait.is_empty() and sh._strike_wait.is_empty(), [up, rr])
	rr = {"lines": [], "add": 0, "maybe": 0}
	me["spellSlots"] = {"standard": [{"level": 1, "max": 4, "used": 0}]}
	sh._rider_used["Eldritch Smite"] = {"turn": sh._any_turn_key(net), "from": "x", "seen": []}
	sh._turn_rider(axe, false, rr, net, "Eldritch Smite", {"dice": "2d8", "type": "force", "slot": "slot:1", "any": true}, "slashing")
	await _frames()
	ok("…no slot for a second one while nobody has said how the first went", rr.lines.is_empty() and int(me.spellSlots.standard[0].used) == 0, [rr, me.spellSlots])
	var got: Dictionary = await sh._rider_roll(axe.merged({"riders": [{"id": "x", "name": "Dagger of Venom", "dice": "2d10", "type": "poison", "save": {"save_ab": "con", "dc": 15, "cond": ["Poisoned"]}}]}, true), false)
	ok("…a weapon's own save: said in its lines, not \"once it hits\"", sh._strike_wait.is_empty() and got.lines.any(func(l): return str(l[0]).contains("CON save, DC 15") and not str(l[0]).contains("once it hits")), [got.lines, sh._strike_wait])
	sh.queue_free()
	await _frames()
	me = hero("Barbarian", 9, [weapon("Greataxe", "1d12", "Slashing")], "2024", {"features": [{"name": "Brutal Strike"}]})
	sh = await _sheet(net, me)
	rr = {"lines": [], "add": 0, "maybe": 0}
	sh._brutal_dice(atk(me, "Greataxe"), false, rr)
	await _frames()
	ok("…Brutal Strike: what it may do is in its lines", sh._brutal_wait.is_empty() and rr.lines.any(func(l): return str(l[0]).begins_with("If it hits: ")), [rr.lines, sh._brutal_wait])
	sh.queue_free()
	await _frames()
	me = hero("Monk", 5, [], "2014", {"features": [{"name": "Stunning Strike"}], "resources": [{"name": "Ki Points", "max": 5, "used": 0, "reset": "short"}]})
	sh = await _sheet(net, me)
	sh._after({"name": "Unarmed Strike", "kind": "unarmed", "damage": "1d6 Bludgeoning"}, true, 15, 5, {"lines": [], "add": 0})
	await _frames(8)
	ok("…a monk's Stunning Strike: asked at once", sh._after_wait.is_empty() and _label("Unarmed Strike: if it hits") != null, [sh._after_wait, _labels(root).map(func(l): return l.text)])
	sh.queue_free()
	await _frames()
	me = hero("Rogue", 5, [weapon("Shortsword", "1d6", "Piercing", ["Finesse", "Light"])], "2024", {"features": [{"name": "Sneak Attack"}, {"name": "Cunning Strike"}]})
	sh = await _sheet(net, me)
	rr = {"lines": [], "add": 0, "maybe": 0}
	sh._sneak_roll(atk(me, "Shortsword"), false, "adv", rr, net, net.my_target())
	await _frames(8)
	up = _label("Shortsword: if it hits") != null and sh._sneak_wait.is_empty()
	tap(_up(_label_with("Roll")))
	await _frames(8)
	ok("…Sneak Attack with its Cunning Strike the same", up and int(rr.add) > 0, [up, rr, sh._sneak_wait, _labels(root).map(func(l): return l.text)])
	sh.queue_free()
	await _frames()
	me = hero("Ranger", 11, [weapon("Longsword", "1d8", "Slashing")], "2024", {"features": [{"name": "Superior Hunter's Prey"}],
		"spells": [SrdSpells.find("Hunter's Mark", "2024").duplicate(true).merged({"prepared": true, "source": "Ranger", "ability": "wis"}, true)],
		"state": {"concentration": "Hunter's Mark", "mark": {"spell": "Hunter's Mark", "id": "g1", "name": "Goblin"}}})
	sh = await _sheet(net, me)
	sh._send_attack("Longsword", 15, false, 6, "slashing", false)
	await _frames(8)
	up = _label("Superior Hunter's Prey · if it does damage, who else does the mark hurt?") != null and sh._prey_wait.is_empty()
	tap(_up(_label("Grik")))
	await _frames(12)
	var e: Dictionary = net.combat_log[-1] if net.combat_log.size() else {}
	ok("…Superior Hunter's Prey: its damage in History too, not delivered; the next hit may still have it", up and str(e.get("from", "")).begins_with("Superior Hunter's Prey") and str(e.get("to_id", "")) == "g2" and e.get("dm_away", false) == true and sh._preyed == "", [up, e, sh._preyed])
	sh.queue_free()
	await _frames()
	me = hero("Cleric", 14, [], "2024", {"features": [{"name": "Potent Spellcasting"}], "abilities": {"wis": {"base": 16}},
		"spells": [SrdSpells.find("Sacred Flame", "2024").duplicate(true).merged({"prepared": true, "source": "Cleric", "ability": "wis"}, true)]})
	sh = await _sheet(net, me)
	sh._send_attack("Sacred Flame", null, false, 6, "radiant", true, {"save_ab": "dex", "dc": 15})
	await _frames(8)
	up = _label("Potent Spellcasting · if it does damage, who gets 6 temporary hit points?") != null and sh._vital_wait.is_empty()
	tap(_up(_label("You")))
	await _frames(8)
	ok("…a cleric's temporary hit points", up and int(me.state.get("tempHp", 0)) == 6, [up, me.state])
	sh.queue_free()
	await _frames()
	me = hero("Fighter", 5, [weapon("Longsword", "1d8", "Slashing")], "2024", {"features": [{"name": "Remarkable Athlete"}]})
	sh = await _sheet(net, me)
	net.alert = {}
	var had: int = net.free_walk_ft()
	sh._send_attack("Longsword", 25, true, 6, "slashing", false)
	await _frames(8)
	ok("…a Champion's walk after a critical hit: theirs at once, and the line still says to tell the DM", had == 0 and net.free_walk_ft() == 15 and sh._walk_wait.is_empty()
		and str(net.alert.get("text", "")).begins_with("The DM is away: tell them about your Longsword. If that critical hit lands, Remarkable Athlete: you can move 15 ft"), [had, net.free_walk_ft(), net.alert])
	# Its dice still in the air: both are said once they lie still, the walk's line last.
	var tray := FakeTray.new()
	root.add_child(tray)
	sh._hand.tray = tray
	net.alert = {}
	sh._send_attack("Longsword", 25, true, 6, "slashing", false)
	await _frames(8)
	up = net.alert.is_empty()
	tray.down = true
	tray.landed.emit()
	await _frames()
	ok("…with 3D dice, not before they land", up and str(net.alert.get("text", "")).contains("Remarkable Athlete"), [up, net.alert])
	tray.queue_free()
	sh.queue_free()
	net._guest_players = []
	net.alert = {}
	await _frames()

# The DM's phone awake again, in the same turn: whether the swing it never got had used up what's once a turn, only the
# player knows. The next hit asks, and says "if" (it said "once it hits", and then nothing came).
func _wakes(net) -> void:
	net._guest_players = [{"id": "dmdev", "name": "DM", "dm": true}, {"id": net.device_id(), "name": "Eri"}]
	var me := hero("Rogue", 5, [weapon("Shortsword", "1d6", "Piercing", ["Finesse", "Light"])], "2024", {"features": [{"name": "Sneak Attack"}, {"name": "Cunning Strike"}]})
	var sh = await _sheet(net, me)
	var before := func(away: bool) -> Dictionary:  # this turn's first swing, as it's kept: never delivered, or a hit
		net.combat_log = [{"id": "old1", "k": "hit", "from": "Shortsword (Eri)", "to": "Goblin", "to_id": "g1", "by_dev": net.device_id()}.merged({"dm_away": true} if away else {"miss": false, "taken": 6})]
		return {"turn": sh._any_turn_key(net), "from": "Shortsword (Eri)", "seen": [], "sent": "old1"}
	var hits := func(rider: Callable) -> void:  # the second one, which the DM's device says hit
		rider.call()
		sent(net)
		sh._send_attack("Shortsword", 15, false, 5, "piercing", false)
		_said(net, str(attacks_in(sent(net))[0].log), "Shortsword")
		await _frames(8)
	var sneak := func(): sh._sneak_roll(atk(me, "Shortsword"), false, "adv", {"lines": [], "add": 0, "maybe": 0}, net, net.my_target())
	sh._sneak = before.call(true)
	await hits.call(sneak)
	ok("the DM's phone awake again: the second hit's Sneak Attack is asked, if the one before missed", _label_with("if your hit before this one missed") != null, _labels(root).map(func(l): return l.text))
	tap(_up(_label_with("Roll")))
	await _frames(12)
	ok("…and its dice go to the DM", attacks_in(sent(net)).any(func(a): return str(a.attack).begins_with("Sneak Attack")) and sh._asks.is_empty(), sh._asks)
	sh._sneak = before.call(false)
	await hits.call(sneak)
	ok("…the one before did hit: not asked again", sh._asks.is_empty() and _label_with("Shortsword hits") == null, sh._asks)
	var strike := func(): sh._turn_rider(atk(me, "Shortsword"), false, {"lines": [], "add": 0, "maybe": 0}, net, "Divine Strike", {"dice": "1d8", "type": "radiant", "picks": ["radiant", "necrotic"], "any": true}, "piercing")
	sh._rider_used["Divine Strike"] = before.call(true)
	await hits.call(strike)
	ok("…a strike with a type to pick the same", _label("Divine Strike · if your hit before this one missed, which type?") != null, _labels(root).map(func(l): return l.text))
	tap(_up(_label("Radiant")))
	await _frames(12)
	sh.queue_free()
	net._guest_players = []
	net.alert = {}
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
	var step := {"ab": "dex", "dc": 30, "dmg": {}, "half": false, "why": "Fire Breath"}
	var r: Dictionary = DmDo._save(c, step, [who.call(1), who.call(2)])
	var mine: Array = net.combat_log.filter(func(e): return str(e.get("k", "")) == "check")
	ok("each creature's save is a line in the DM's History", mine.map(func(e): return str(e.who)) == ["Goblin", "Grik"] and mine.all(func(e): return str(e.what) == "DEX save" and str(e.said).begins_with("Fire Breath · fails (") and str(e.said).ends_with("DC 30") and e.dm_only == true), mine)
	ok("…a goblin has no Legendary Resistance to name", not str(r.said).contains("Legendary"), r)
	# Cover is the DM's to add: the step doesn't ask who it's from. (The Goblin stands between Eri and the Far one.)
	var st: Dictionary = DmDo._check(c, {"do": "save", "who": "Far one", "ability": "dex", "dc": 30, "from": "Eri"})
	r = DmDo._save(c, st, [who.call(3)])
	ok("no cover is worked out for it", not str(DmDo.STEPS.save).contains("cover") and not st.has("err") and not st.has("from") and not str(r.said).contains("cover"), [st, r.said])
	toks[3].merge({"name": "Adult Red Dragon", "art": "adult-red-dragon", "hp": 200, "hp_max": 256, "lr": 1}, true)
	r = DmDo._save(c, step, [who.call(3)])
	ok("a dragon that fails: its Legendary Resistance is named, with what's left", str(r.said).contains("Legendary Resistance, 2 of 3 left"), r.said)
	toks[3]["lr"] = 3
	r = DmDo._save(c, step, [who.call(3)])
	ok("…none left: not named", not str(r.said).contains("Legendary"), r.said)
	net.role = "guest"
