extends SceneTree
# A tap on an attack's name on the Sheet tab shows what it is (game night, 2027-01-01: a player "thought that tapping the
# spell name on the Sheet tab would show it"): a spell's whole text, a weapon's card; the numbers and tags keep their taps.
#   godot --headless --path . -s res://tests/attack_read_check.gd

const K := preload("res://ui/kit.gd")
const Sheet := preload("res://ui/sheet.gd")
const SpellList := preload("res://core/spell_list.gd")
const Check := preload("res://tests/turn_start_check.gd")

var fails := 0

func ok(what: String, good: bool, got = "") -> void:
	print(("PASS " if good else "FAIL ") + what + ("" if good else "  got: " + str(got)))
	if not good:
		fails += 1

func _initialize() -> void:
	_run.call_deferred()

func _frames(n := 4) -> void:
	for i in n:
		await process_frame

# A tap as Godot delivers it: to the control, then up through the ones that pass it on.
func _tap(c: Control) -> void:
	for down in [true, false]:
		var at: Node = c
		while at is Control:
			var ev := InputEventMouseButton.new()
			ev.button_index = MOUSE_BUTTON_LEFT
			ev.pressed = down
			ev.global_position = c.get_global_rect().get_center()
			at.gui_input.emit(ev)
			if at.mouse_filter == Control.MOUSE_FILTER_STOP:
				break
			at = at.get_parent()

func _label(n: Node, text: String) -> Label:
	for l in n.find_children("*", "Label", true, false):
		if l.text == text and l.is_visible_in_tree():
			return l
	return null

func _pops() -> Array:
	return get_nodes_in_group("cc_popup").filter(func(p): return not p.is_queued_for_deletion())

func _said() -> String:
	var p := _pops()
	return "" if p.is_empty() else " ".join(p[-1].find_children("*", "Label", true, false).map(func(l): return l.text))

func _close() -> void:
	for p in _pops():
		p.queue_free()
	await _frames()

func _row(sh: Control, name: String) -> Control:
	var l := _label(sh._atk_box, name)
	return l.get_parent() if l != null else null

func _run() -> void:
	K.S = 1.0
	for w in [412, 360]:
		root.size = Vector2i(w, 915)
		var me: Dictionary = Check.hero("Wizard", 5, [Check.weapon("Longsword", "1d8", "Slashing", ["Versatile"], {"versatile": "1d10"})], "2024", {"display": {"theme": "obsidian"}, "speeds": {"walk": 30}, "identity": {"name": "Holt", "species": "Human"}})
		var got: Dictionary = SpellList.add(me, "Wizard", "Fire Bolt")
		ok("%d wide: Fire Bolt is learned" % w, got.get("ok", false), got)
		var sh: Control = Sheet.new().setup(me)
		root.add_child(sh)
		sh.size = Vector2(w, 915)
		await _frames(6)
		await _close()
		ok("nothing makes the sheet wider than the phone", sh._atk_box.size.x <= w, sh._atk_box.size)
		var hint := _label(sh._atk_box, "tap a name to read, a bonus to attack")
		ok("the line that says so is whole", hint != null and hint.get_theme_font("font").get_string_size(hint.text, HORIZONTAL_ALIGNMENT_LEFT, -1, hint.label_settings.font_size if hint.label_settings != null else hint.get_theme_font_size("font_size")).x <= hint.size.x + 0.5, hint.size if hint != null else null)
		var fb := _row(sh, "Fire Bolt")
		ok("the cantrip is on the Sheet tab", fb != null)
		if fb != null:
			_tap(fb)
			await _frames()
			ok("a tap on its name: its text, whole, on the same tab", _said().contains("Fire Bolt") and _said().contains("You hurl a mote of fire") and sh.tab == "Sheet", _said())
			ok("…the words the Spells tab's More has", _said().contains(sh.plain(sh.s.spells[0].get("description"))), _said())
			ok("…once", _pops().size() == 1, _pops().size())
			await _close()
		var ls := _row(sh, "Longsword")
		ok("the weapon is there", ls != null)
		if ls != null:
			_tap(ls)
			await _frames()
			ok("a tap on a weapon's name: its card", _pops().size() == 1 and _said().contains("Longsword"), _said())
			await _close()
			var tag: Control = ls.find_child("HandsTag", true, false)
			ok("its two hands tag is there", tag != null)
			if tag != null:
				_tap(tag)
				await _frames()
				ok("…and a tap on the tag only switches hands", _pops().is_empty(), _said())
		var un := _row(sh, "Unarmed Strike")
		if un != null:
			_tap(un)
			await _frames()
			ok("an Unarmed Strike has nothing to read: nothing opens", _pops().is_empty(), _said())
		sh.queue_free()
		await _frames()
	print("attack_read: %d failed" % fails)
	quit(1 if fails else 0)
