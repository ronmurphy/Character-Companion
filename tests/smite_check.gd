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
		"abilities": {"str": 16, "cha": 14}, "items": [], "spells": [], "features": [{"name": "Divine Smite" if year == "2014" else "Paladin's Smite"}],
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
	ok("2014: nothing free", not Play.smite_free(p14) and not Play.smite_spend(p14, "free"))
	ok("2024: once a long rest without a slot", Play.smite_free(p24) and Play.smite_spend(p24, "free") and not Play.smite_free(p24))
	Play.long_rest(p24)
	ok("…back after a long rest", Play.smite_free(p24))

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
	sh.queue_free()
	await _frames()
	print("smite: ", "all passed" if fails == 0 else "%d failed" % fails)
	quit(1 if fails else 0)
