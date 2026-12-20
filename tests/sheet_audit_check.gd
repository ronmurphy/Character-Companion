# The player sheet's part of the UI audit (2026-12-19; the owner's picks, 2026-12-20: mockups/shots/
# app/ui-audit-*.jpg). #22, pick B: one shape per kind, everywhere: diamonds for spells (slots, a
# spell's own uses), circles for a feature's uses (the Sheet tab drew slots as circles, the Features
# tab drew a feature's uses as diamonds). The odd controls and names (ui-audit-odd-controls.jpg,
# ui-audit-names.jpg): the SPELL chip's tap shows its breakdown, its bare roll a button in it; "Map
# from a photo" leaves the name menu beside a map; a potion's "Mark one used"; the pin's line
# without "(tablet)"; a mark spell's "Mark someone". (Concentration's End it: tests/rider_check.gd
# and fight_end_check.gd; the upright map's HP hold: tests/strip_sheet_check.gd.)
#   godot --headless --path . -s res://tests/sheet_audit_check.gd -- <D&D Beyond JSON>
extends SceneTree

const Play := preload("res://core/play.gd")

var fails := 0

func ok(what: String, cond: bool, got = null) -> void:
	print(("PASS " if cond else "FAIL ") + what + ("" if cond else "  got: " + str(got)))
	if not cond:
		fails += 1

func _frames(n := 3) -> void:
	for i in n:
		await process_frame

func _label(n: Node, text: String) -> Label:
	for l in n.find_children("*", "Label", true, false):
		if str(l.text) == text and l.is_visible_in_tree():
			return l
	return null

# The shape of the pips under `n` (K.pips' "pips" meta), or "none".
func _shape(n: Node) -> String:
	if n == null:
		return "none"
	for c in n.find_children("*", "Control", true, false):
		if c.has_meta("pips"):
			return str(c.get_meta("pips"))
	return "none"

func _texts(n: Node) -> Array:
	return n.find_children("*", "Label", true, false).filter(func(l): return l.is_visible_in_tree()).map(func(l): return str(l.text)) if n != null and is_instance_valid(n) else []

func _tap(c: Control) -> void:
	for down in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = down
		c.gui_input.emit(ev)

# Taps what holds the label with this text (a chip, a button, a row); false when none.
func _tap_text(n: Node, text: String) -> bool:
	var l := _label(n, text)
	var c: Node = l
	while c is Control and (c as Control).gui_input.get_connections().is_empty():
		c = c.get_parent()
	if l == null or not (c is Control):
		return false
	_tap(c)
	return true

func _close_pops() -> void:
	for n in get_nodes_in_group("cc_popup"):
		n.free()

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var ch: Dictionary = load("res://tests/test_char.gd").read(OS.get_cmdline_user_args()[0])
	# One of each kind: a level 1 slot, a feature's uses (Channel Divinity) and a spell's own uses.
	ch["spellSlots"] = {"standard": [{"level": 1, "max": 4, "used": 1}]}
	ch["resources"] = [{"name": "Channel Divinity", "max": 2, "used": 1, "reset": "short"}]
	ch["features"] = U_features(ch) + [{"name": "Channel Divinity", "source": "Cleric 2", "kind": "class", "description": "Two uses."}]
	if ch.get("spells") is Array and not ch.spells.is_empty():
		ch.spells[0]["uses"] = {"max": 1, "used": 0, "reset": "long"}
	var sh = load("res://ui/sheet.gd").new().setup(ch)
	sh.size = Vector2(412, 915)
	root.add_child(sh)
	await _frames()

	# ---- #22: the Sheet tab ----
	var slot := _label(sh, "LEVEL 1 SLOTS")
	ok("#22 Sheet tab: the slots are diamonds", _shape(slot.get_parent() if slot else null) == "diamond", _shape(slot.get_parent() if slot else null))
	var cd := _label(sh, "CHANNEL DIVINITY")
	ok("#22 Sheet tab: a feature's uses are circles", _shape(cd.get_parent() if cd else null) == "circle", _shape(cd.get_parent() if cd else null))
	if ch.spells.size():
		var su := _label(sh, str(ch.spells[0].name).to_upper())
		ok("#22 Sheet tab: a spell's own uses are diamonds", _shape(su.get_parent() if su else null) == "diamond", _shape(su.get_parent() if su else null))

	# ---- #22: the Features tab ----
	sh.tab = "Features"
	sh.rebuild()
	await _frames()
	var fl := _label(sh, "Channel Divinity")
	var row: Node = fl.get_parent().get_parent() if fl else null
	ok("#22 Features tab: a feature's uses are circles, as on the Sheet tab", _shape(row) == "circle", _shape(row))

	# ---- the SPELL chip: its breakdown, and the bare roll a button in it ----
	sh.tab = "Sheet"
	sh.rebuild()
	await _frames()
	var tapped := _tap_text(sh, "SPELL")
	await _frames(2)
	ok("SPELL: a tap shows its breakdown, with the roll as a button", tapped and _texts(sh).has("Roll a spell attack anyway") and _texts(sh).has("Proficiency")
		and not _texts(sh).has("Spell attack"), _texts(sh))
	_tap_text(sh, "Roll a spell attack anyway")
	await _frames(3)
	ok("SPELL: …the button closes it and rolls today's spell attack", not _texts(sh).has("Roll a spell attack anyway") and _texts(sh).has("Spell attack"), _texts(sh))
	_close_pops()
	if is_instance_valid(sh._toast_node):
		sh._toast_node.free()
	await _frames()

	# ---- Map from a photo: in the name menu on an upright phone, not beside a map ----
	sh._menu()
	await _frames()
	ok("Map from a photo: still in the name menu on the upright phone's sheet (no map there)", _texts(sh).has("Map from a photo"))
	_close_pops()
	sh.table_button = false  # the table view's panel sheet: the map beside it has the button
	sh.rebuild()
	await _frames()
	sh._menu()
	await _frames()
	ok("Map from a photo: gone from the name menu beside the map", not _texts(sh).has("Map from a photo") and _texts(sh).has("Portrait"), _texts(sh))
	_close_pops()
	var mv = sh.map_view()
	ok("…the map beside it has it (its first-open button and Maps ▾: on_new)", mv.on_new.is_valid())
	mv.free()
	sh.table_button = true
	sh.rebuild()
	await _frames()

	# ---- a potion's card: Drink and "Mark one used"; a ration keeps "Use one" ----
	var pid: String = Play.add_item(ch, {"name": "Potion of Healing", "type": "Potion", "quantity": 2})
	var rid: String = Play.add_item(ch, {"name": "Rations (1 day)", "type": "Adventuring Gear", "quantity": 3})
	sh._item_pop(pid)
	await _frames()
	ok("a potion: Drink and Mark one used (not Use one)", _texts(sh).has("Drink") and _texts(sh).has("Mark one used") and not _texts(sh).has("Use one"), _texts(sh))
	# Its downside, fixed the same night: the two buttons squeezed "2d4 + 2 hit points" to three lines
	# on a phone; the line sits above them now, in a row of its own.
	var il: Control = sh.find_child("ItemLine", true, false)
	ok("…its line (hit points) on its own row above the buttons", il is Label and "hit points" in str(il.text) and not (il.get_parent() is HBoxContainer)
		and il.get_parent().find_children("*", "Label", true, false).filter(func(l): return l.text == "Drink").size() == 1, str(il.text) if il is Label else ["no ItemLine"] + _texts(sh))
	_close_pops()
	await _frames()
	sh._item_pop(rid)
	await _frames()
	ok("a ration: Use one, alone, as before", _texts(sh).has("Use one") and not _texts(sh).has("Mark one used"), _texts(sh))
	_close_pops()
	await _frames()

	# ---- Pin it to the rail: not "(tablet)" ----
	sh._pin_menu("attack:Sling", "Sling")
	await _frames()
	ok("Pin it to the rail: \"…when the sheet is folded\", no (tablet)", _texts(sh).has("The quick actions beside the map when the sheet is folded")
		and not _texts(sh).any(func(x): return x.contains("(tablet)")), _texts(sh))
	_close_pops()
	await _frames()

	# ---- a mark spell's card: "Mark someone" ----
	var hm: Dictionary = ch.spells[0].duplicate(true)  # a whole spell record, renamed
	hm.merge({"name": "Hunter's Mark", "level": 1, "description": "<p>D&D Beyond's.</p>", "concentration": true, "prepared": true}, true)
	hm.erase("uses")
	ch.spells.append(hm)
	Play.concentrate(ch, "Hunter's Mark")
	sh.rebuild()
	await _frames()
	var card: Control = sh._spell_open(ch.spells.size() - 1)
	var words: Array = card.find_children("*", "Label", true, false).map(func(l): return str(l.text)) if card != null else []
	ok("a mark spell, nobody marked: Mark someone (not Pick who it's on)", words.has("Mark someone") and not words.has("Pick who it's on"), words)
	if card != null:
		card.free()

	sh.queue_free()
	await _frames(2)
	print("sheet_audit: %d failed" % fails)
	quit(1 if fails else 0)

func U_features(ch: Dictionary) -> Array:
	return (ch.get("features", []) as Array).filter(func(f): return str(f.get("name", "")) != "Channel Divinity")
