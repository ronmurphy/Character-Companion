# Divine Smite (the user, 2026-12-16: "charlie likes ot use it with his paladin on friday nights"):
# the rules of both years (core/play.gd smite_*), and the sheet's question after a melee hit
# (ui/sheet.gd _smite): a slot's chip spends it and adds the radiant dice; a miss asks nothing.
# Run through tests/all.sh (smite), in its own HOME.
extends SceneTree

const Play := preload("res://core/play.gd")

var fails := 0

func ok(what: String, good: bool, got = "") -> void:
	print(("PASS " if good else "FAIL ") + what + ("" if good else "  got: " + str(got)))
	if not good:
		fails += 1

func _initialize() -> void:
	load("res://tests/roll_tap.gd").on(self)  # the roll box's Roll, pressed
	_run.call_deferred()

func tap(c: Control) -> void:
	for down in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = down
		c.gui_input.emit(ev)

static func _paladin(year: String, slots := [3, 2]) -> Dictionary:
	var std := []
	for i in slots.size():
		std.append({"level": i + 1, "max": slots[i], "used": 0})
	return {"id": "pal" + year, "meta": {"rules": year}, "identity": {"name": "Holt"}, "classes": [{"name": "Paladin", "level": 5, "hitDie": 10}],
		"abilities": {"str": {"base": 16}, "cha": {"base": 14}}, "items": [], "spells": [], "features": [{"name": "Divine Smite" if year == "2014" else "Paladin's Smite"}],
		"hp": {"base": 44}, "spellSlots": {"standard": std}, "state": {}}

func _labels(n: Node) -> Array:
	return n.find_children("*", "Label", true, false)

func _chip(text: String) -> Control:
	for l in _labels(root):
		if str(l.text) == text and l.is_visible_in_tree():
			var c: Node = l
			while c != null and not (c is Control and not (c as Control).gui_input.get_connections().is_empty()):
				c = c.get_parent()
			return c
	return null

func _frames(n := 4) -> void:
	for i in n:
		await process_frame

func _run() -> void:
	# The rules.
	var p14 := _paladin("2014")
	ok("2014 paladin: smites by the 2014 rules", Play.smite_rules(p14) == "2014")
	ok("a fighter: no smite", Play.smite_rules({"meta": {"rules": "2014"}, "classes": [{"name": "Fighter", "level": 5}]}) == "")
	ok("2014: 2d8 with a 1st-level slot, 4d8 with a 3rd", Play.smite_d8(p14, 1, false) == 2 and Play.smite_d8(p14, 3, false) == 4)
	ok("2014: at most 5d8 (a 5th-level slot), 6d8 on an undead", Play.smite_d8(p14, 5, false) == 5 and Play.smite_d8(p14, 5, true) == 6 and Play.smite_d8(p14, 1, true) == 3)
	var p24 := _paladin("2024")
	ok("2024: 2d8 +1d8 a level, no cap (a 5th-level slot: 6d8)", Play.smite_rules(p24) == "2024" and Play.smite_d8(p24, 5, false) == 6)
	ok("the slots it can spend: 1st and 2nd", Play.smite_slots(p14).map(func(o): return o.key) == ["slot:1", "slot:2"], Play.smite_slots(p14))
	ok("spending a 2nd-level slot", Play.smite_spend(p14, "slot:2") and int(p14.spellSlots.standard[1].used) == 1)
	ok("…in words: one left, and the last one", Play.smite_spent(p14, "slot:2", 2) == "2nd-level slot spent, 1 left · takes no action" and Play.smite_spend(p14, "slot:2") and Play.smite_spent(p14, "slot:2", 2) == "2nd-level slot spent, none left · takes no action", Play.smite_spent(p14, "slot:2", 2))
	ok("2014: nothing free", not Play.smite_free(p14) and not Play.smite_spend(p14, "free"))
	ok("2024: once a long rest without a slot", Play.smite_free(p24) and Play.smite_spend(p24, "free") and not Play.smite_free(p24))
	ok("…in words, 2024's: the free one, and a slot (a bonus action there)", Play.smite_spent(p24, "free", 1) == "No slot: your free one, back after a long rest" and Play.smite_spend(p24, "slot:1") and Play.smite_spent(p24, "slot:1", 1) == "1st-level slot spent, 2 left", Play.smite_spent(p24, "slot:1", 1))
	p24.spellSlots.standard[0].used = 0
	Play.long_rest(p24)
	ok("…back after a long rest", Play.smite_free(p24))
	# D&D Beyond's import: the free one is a "Divine Smite" spell with a use of its own (Bee, the user's
	# test 2026-12-16): the question after a hit counts that use, so they share it.
	var pb := _paladin("2024")
	pb.spells.append({"name": "Divine Smite", "level": 1, "castingTime": "1 bonus action", "usesSlot": false, "uses": {"max": 1, "reset": "long", "used": 0}})
	ok("D&D Beyond's free Divine Smite: offered while its use is left", Play.smite_free(pb))
	ok("spending it uses the spell's own use", Play.smite_spend(pb, "free") and int(pb.spells[0].uses.used) == 1 and not pb.state.has("smiteFree"), pb.spells[0])
	ok("…then not free any more (as after casting it from the bonus actions)", not Play.smite_free(pb))
	Play.long_rest(pb)
	ok("…back after a long rest", Play.smite_free(pb), pb.spells[0])
	ok("\"Paladin’s Smite\" (D&D Beyond's curly ’) counts", Play.smite_rules({"meta": {"rules": "2024"}, "classes": [{"name": "Fighter", "level": 5}], "features": [{"name": "Paladin’s Smite"}]}) == "2024")

	# The sheet: a hit with a longsword, then its damage: the question, a 1st-level slot.
	var pal := _paladin("2014")
	var sh = load("res://ui/sheet.gd").new().setup(pal)
	root.add_child(sh)
	await _frames()
	var sword := {"name": "Longsword", "kind": "weapon", "damage": "1d8+3 slashing"}
	sh._last_hit = {"name": "Longsword", "roll": 18, "crit": false, "auto": false, "miss": false, "ms": Time.get_ticks_msec(), "turn": "", "rolls": []}
	sh._roll_damage(sword)
	await _frames()
	var c1 := _chip("1st · 2d8")
	ok("after a hit: Divine Smite? with 1st · 2d8, 2nd · 3d8 and No smite", c1 != null and _chip("2nd · 3d8") != null and _chip("No smite") != null)
	if c1 != null:
		tap(c1)
	await _frames(8)
	ok("the 1st-level slot spent, the pick kept for next time", int(pal.spellSlots.standard[0].used) == 1 and str(pal.state.get("smiteLast", "")) == "slot:1", [pal.spellSlots, pal.state])
	ok("…and what it cost: the slot, how many are left, no action (2014)", _labels(root).any(func(l): return str(l.text) == "1st-level slot spent, 2 left · takes no action"), _labels(root).map(func(l): return str(l.text)).filter(func(x): return x.contains("slot")))
	ok("its line under the weapon's damage", _labels(root).any(func(l): return str(l.text).begins_with("Divine Smite: ") and str(l.text).contains("radiant")))
	# No smite: nothing spent, remembered first next time.
	sh._last_hit = {"name": "Longsword", "roll": 15, "crit": false, "auto": false, "miss": false, "ms": Time.get_ticks_msec(), "turn": "", "rolls": []}
	sh._roll_damage(sword)
	await _frames()
	var no := _chip("No smite")
	if no != null:
		tap(no)
	await _frames(8)
	ok("No smite: no slot spent", int(pal.spellSlots.standard[0].used) == 1 and int(pal.spellSlots.standard[1].used) == 0 and str(pal.state.smiteLast) == "no")
	# A miss (a natural 1): not asked.
	sh._last_hit = {"name": "Longsword", "roll": 1, "crit": false, "auto": false, "miss": true, "ms": Time.get_ticks_msec(), "turn": "", "rolls": []}
	sh._roll_damage(sword)
	await _frames()
	ok("a miss: no question", _chip("No smite") == null)
	# A bow: not a melee weapon.
	sh._last_hit = {"name": "Longbow", "roll": 17, "crit": false, "auto": false, "miss": false, "ms": Time.get_ticks_msec(), "turn": "", "rolls": []}
	sh._roll_damage({"name": "Longbow", "kind": "weapon", "ranged": true, "damage": "1d8+1 piercing"})
	await _frames()
	ok("a longbow: no question", _chip("No smite") == null)
	# The one-tap attack (the rail's: the hit and its damage at once; the user's test 2026-12-16 never
	# saw the question): asked too. A natural 1 asks nothing, so tried until it isn't one.
	var asked := false
	for i in 6:
		sh.rail_attack({"name": "Longsword", "kind": "weapon", "toHit": 5, "damage": "1d8+3 slashing"})
		await _frames(6)
		if _chip("No smite") != null:
			asked = true
			break
	ok("the one-tap attack: Divine Smite? after it", asked)
	if asked:
		tap(_chip("No smite"))
		await _frames(8)
	sh.queue_free()
	await _frames()

	# At a table, aimed at a bandit: the question waits for the DM's device to say it hit (Bee's
	# second swing missed AC 12 that night, and a slot picked before would have been spent on it).
	var pt := _paladin("2014")
	var net = load("res://core/table_net.gd").get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.role = "guest"
	net.ch = pt
	net.shared_file = "t.jpg"
	pt["maps"] = [{"map": "user://t.jpg", "table": true, "tokens": [{"id": "me1", "name": "Holt", "me": true, "c": 1, "r": 1, "target": "b1"},
		{"id": "b1", "name": "Sorrel", "art": "bandit", "c": 2, "r": 1, "hp": 11}]}]
	var st = load("res://ui/sheet.gd").new().setup(pt)
	root.add_child(st)
	await _frames()
	st._last_hit = {"name": "Longsword", "roll": 11, "crit": false, "auto": false, "miss": false, "ms": Time.get_ticks_msec(), "turn": "", "rolls": []}
	st._roll_damage(sword)
	await _frames()
	ok("at a table: not asked before the DM's device says it hit", _chip("No smite") == null and not st._smite_wait.is_empty(), st._smite_wait)
	net._log_merge({"id": "h1", "k": "hit", "from": "Longsword (Holt)", "to": "Sorrel", "by_dev": net.device_id(), "miss": true, "down": false, "undone": false, "taken": 0})
	await _frames()
	ok("it missed (11 vs AC 12): nothing asked, nothing spent", _chip("No smite") == null and st._smite_wait.is_empty() and int(pt.spellSlots.standard[0].used) == 0)
	st._last_hit = {"name": "Longsword", "roll": 17, "crit": false, "auto": false, "miss": false, "ms": Time.get_ticks_msec(), "turn": "", "rolls": []}
	st._roll_damage(sword)
	await _frames()
	net._log_merge({"id": "h2", "k": "hit", "from": "Longsword (Bob)", "to": "Sorrel", "by_dev": "other", "miss": false, "down": false, "undone": false, "taken": 5})
	await _frames()
	ok("someone else's hit: still waiting", _chip("No smite") == null and not st._smite_wait.is_empty())
	net._log_merge({"id": "h3", "k": "hit", "from": "Longsword (Holt)", "to": "Sorrel", "by_dev": net.device_id(), "miss": false, "down": false, "undone": false, "taken": 7})
	await _frames()
	var c2 := _chip("1st · 2d8")
	ok("it hit: Divine Smite? now", c2 != null)
	if c2 != null:
		tap(c2)
	await _frames(8)
	ok("…the 1st-level slot spent, its radiant said on its own", int(pt.spellSlots.standard[0].used) == 1 and _labels(root).any(func(l): return str(l.text).begins_with("Divine Smite: ") and str(l.text).contains("radiant")), pt.spellSlots)
	st._last_hit = {"name": "Longsword", "roll": 19, "crit": false, "auto": false, "miss": false, "ms": Time.get_ticks_msec(), "turn": "", "rolls": []}
	st._roll_damage(sword)
	await _frames()
	net._log_merge({"id": "h4", "k": "hit", "from": "Longsword (Holt)", "to": "Sorrel", "by_dev": net.device_id(), "miss": false, "down": true, "undone": false, "taken": 9})
	await _frames()
	ok("the hit dropped it: nothing asked", _chip("No smite") == null and st._smite_wait.is_empty())
	# Aimed elsewhere before the DM's device answers: the Smite goes to the one the swing hit (Codex's
	# review, 2026-12-17).
	net._dm = "dmdev"
	pt.maps[0].tokens.append({"id": "b2", "name": "Thorn", "art": "bandit", "c": 3, "r": 3, "hp": 11})
	st._last_hit = {"name": "Longsword", "roll": 18, "crit": false, "auto": false, "miss": false, "ms": Time.get_ticks_msec(), "turn": "", "rolls": []}
	st._roll_damage(sword)
	await _frames()
	pt.maps[0].tokens[0]["target"] = "b2"
	ok("…the player aims at Thorn now", str(net.my_target().get("id", "")) == "b2", net.my_target())
	net._out.clear()
	net._log_merge({"id": "h5", "k": "hit", "from": "Longsword (Holt)", "to": "Sorrel", "by_dev": net.device_id(), "miss": false, "down": false, "undone": false, "taken": 6})
	await _frames()
	var c5 := _chip("1st · 2d8")
	if c5 != null:
		tap(c5)
	await _frames(8)
	# (the guest's queue holds each message as JSON bytes)
	var sm: Array = net._out.map(func(b): return JSON.parse_string((b as PackedByteArray).get_string_from_utf8()) if b is PackedByteArray else b) \
		.filter(func(m): return m is Dictionary and m.get("m") is Dictionary and str(m.m.get("t", "")) == "attack" and str(m.m.r.get("attack", "")) == "Divine Smite")
	ok("aimed at Thorn since: the Smite still goes to Sorrel, whom the swing hit", sm.size() == 1 and str(sm[0].m.r.get("to_id", "")) == "b1", sm)
	net._dm = ""
	net._out.clear()
	# Cast up front from the bonus actions (D&D Beyond's Divine Smite, range Self): aimed within your
	# melee reach, as an attack is (ui/sheet.gd _cast; the user: "side by side").
	var Sheet = load("res://ui/sheet.gd")
	ok("D&D Beyond's Divine Smite (range Self) counts as a smite to aim", Sheet.smite_spell({"name": "Divine Smite", "computed": {"damage": {"dice": "2d8", "type": "radiant"}, "range": {"origin": "Self"}}}))
	ok("…not Shield", not Sheet.smite_spell({"name": "Shield", "computed": {"damage": null}}))
	ok("melee reach: 5 ft with no Reach weapon", st._melee_reach() == 5)
	st.queue_free()
	net.role = ""
	await _frames()
	print("smite: ", "all passed" if fails == 0 else "%d failed" % fails)
	quit(1 if fails else 0)
