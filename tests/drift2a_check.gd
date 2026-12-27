# Copies of one job that had drifted apart, round 2 (the audit for repeated code, 2026-12-26): the sheet and the table.
# With tests/mastery_check.gd's table and helpers. Through tests/all.sh (drift2a): its own settings. -- OUT_DIR
extends "res://tests/mastery_check.gd"

const Play := preload("res://core/play.gd")
const RollPad := preload("res://ui/roll_pad.gd")
const ALL_OF_THEM := 9

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	out = args[0] if args.size() else "/tmp"
	var net = Net.get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.save_cb = func(): pass
	await _two_swings(net)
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
