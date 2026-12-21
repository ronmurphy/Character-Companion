extends SceneTree
# Text size (core/text_size.gd, the user's pick A of mockups/shots/app/text-size-options.jpg,
# 2026-12-20): the whole app zooms, as far as the screen has room for. An upright phone stays as it
# is and its menu leaves the setting out; a wide screen keeps its map (the 820 line); a computer's
# Ctrl + / Ctrl − / Ctrl 0 step it. Set in the sheet's menu (tap your name).

const TextSize := preload("res://core/text_size.gd")
const Sheet := preload("res://ui/sheet.gd")

var fails := 0

# The engine's errors, to see a freed node passed to a lambda ("Lambda capture … was freed").
class Catch extends Logger:
	var errs: Array = []
	func _log_error(function: String, file: String, line: int, code: String, rationale: String, editor_notify: bool, error_type: int, script_backtraces: Array[ScriptBacktrace]) -> void:
		errs.append(code + " " + rationale)
	func _log_message(message: String, error: bool) -> void:
		pass

var catch := Catch.new()

func _freed() -> Array:
	return catch.errs.filter(func(e): return "Lambda capture" in e)

func ok(what: String, cond: bool, got = null) -> void:
	if cond:
		print("PASS ", what)
	else:
		fails += 1
		print("FAIL ", what, "  got: ", got)

func _tap(c: Control) -> void:
	for down in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = down
		ev.global_position = c.get_global_rect().get_center()
		c.gui_input.emit(ev)

func _frames(n := 4) -> void:
	for i in n:
		await process_frame

func _sheet(n: Node) -> Node:
	if n.get_script() == Sheet:
		return n
	for c in n.get_children():
		var s := _sheet(c)
		if s != null:
			return s
	return null

func _named(n: Node, name: String) -> Control:
	var all := n.find_children(name, "", true, false)
	return all[0] if all.size() else null

func _words() -> String:
	var w := _named(root, "TextSizeWords")
	if w == null:
		return ""
	return (w.get_child(0) as Label).text

func _key(main: Node, code: Key) -> void:
	var ev := InputEventKey.new()
	ev.pressed = true
	ev.ctrl_pressed = true
	ev.keycode = code
	main._input(ev)

func _size(w: int, h: int) -> void:
	root.size = Vector2i(w, h)
	await _frames(4)

# The open pop-up's card (the sheet's _sheet: dim > holder > card).
func _pop_cards() -> Array:
	var out := []
	for d in root.get_tree().get_nodes_in_group("cc_popup"):
		if is_instance_valid(d) and not d.is_queued_for_deletion() and d.get_child_count():
			var holder: Node = d.get_child(0)
			if holder.get_child_count():
				out.append(holder.get_child(0))
	return out

func _pop_fits(tb) -> bool:
	var cards := _pop_cards()
	var pr: Rect2 = tb.panel.get_global_rect()
	return cards.size() == 1 and cards[0].get_global_rect().end.x <= pr.end.x + 1.0 and cards[0].get_combined_minimum_size().x <= pr.size.x

func _pop_widths(tb) -> Array:
	return [tb.panel.get_global_rect()] + _pop_cards().map(func(c): return [c.get_global_rect(), c.get_combined_minimum_size().x])

func _close_pops() -> void:
	for d in root.get_tree().get_nodes_in_group("cc_popup"):
		d.queue_free()

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	# How far each screen can zoom (units before the zoom).
	ok("an upright phone (412 × 915): no room, Largest stays 100%", is_equal_approx(TextSize.zoom_for("Largest", Vector2(412, 915)), 1.0), TextSize.zoom_for("Largest", Vector2(412, 915)))
	ok("a phone on its side (915 × 412): no room either", is_equal_approx(TextSize.zoom_for("Largest", Vector2(915, 412)), 1.0))
	ok("a tablet on its side (1465 × 915): Largest is 150%", is_equal_approx(TextSize.zoom_for("Largest", Vector2(1465, 915)), 1.5))
	var z43 := TextSize.zoom_for("Largest", Vector2(1220, 915))
	ok("a 4:3 tablet on its side (1220 × 915): Largest stops where the map still fits (820 across)", z43 < 1.5 and 1220.0 / z43 >= 819.9, z43)
	var zup := TextSize.zoom_for("Largest", Vector2(571, 915))
	ok("an upright tablet (571 × 915): never narrower than a phone", zup > 1.3 and 571.0 / zup >= 411.9, zup)
	ok("Large on a tablet: 115%", is_equal_approx(TextSize.zoom_for("Large", Vector2(1465, 915)), 1.15))
	# The window keeps its zoom as a 32-bit float: at every width, the map's 820 line still met.
	var under := []
	for w in range(821, 1301):
		var z32: float = PackedFloat32Array([TextSize.zoom_for("Largest", Vector2(w, 915))])[0]
		if w / z32 < 820.0:
			under.append(w)
	ok("every window 821–1300 wide at Largest keeps the map (the zoom rounded as the window stores it)", under.is_empty(), under.slice(0, 5))

	# The app at a tablet's size: the table view, the sheet beside the map.
	OS.add_logger(catch)
	var main = load("res://main.tscn").instantiate()  # full-screen, as the app runs it
	root.size = Vector2i(1465, 915)
	root.add_child(main)
	await _frames()
	ok("starts at Normal: no zoom", is_equal_approx(root.content_scale_factor, 1.0), root.content_scale_factor)
	var eri := {"id": "er", "identity": {"name": "Eri"}, "classes": [], "abilities": {}, "items": [], "spells": []}
	main.open_sheet(eri)
	await _frames()
	ok("the table view (wide)", main._wide, root.get_visible_rect().size)
	var sh = _sheet(main.screen)
	ok("the sheet is in it", sh != null)
	sh._menu()
	await _frames()
	ok("the sheet's menu has Text size: Normal", _words() == "Text size: Normal", _words())
	# The laptop's sheet floats ("Drag to move"), placed in units: at the right edge for this check.
	var tb = main.screen
	tb.mode = "float"
	tb.float_rect = Rect2(1465 - 412 - 32, 24, 412, 760)
	tb._layout()
	var larger := _named(root, "TextSizeLarger")
	ok("…with Larger to tap", larger != null)
	if larger != null:
		_tap(larger)
	await _frames(6)
	ok("Larger: the whole app at 130%", is_equal_approx(root.content_scale_factor, 1.3), root.content_scale_factor)
	ok("…saved on this device", TextSize.chosen() == "Larger", TextSize.chosen())
	ok("…the map is still there (still wider than 820)", main._wide and root.get_visible_rect().size.x >= 820, root.get_visible_rect().size)
	ok("…the menu opens again at the new size, showing Larger", _words() == "Text size: Larger", _words())
	var view: Vector2 = tb.size
	ok("…the floating sheet moved in from the right edge, all on screen", Rect2(Vector2.ZERO, view).grow(0.5).encloses(tb.float_rect), [tb.float_rect, view])
	# The app started again at Larger, with a place saved before (no screen saved with it): moved in.
	tb._pref_set("table_float", "%d,24,412,760" % (1465 - 412 - 32))
	main._show_character(eri)
	await _frames(6)
	tb = main.screen
	if str(tb.mode) == "float":
		view = tb.size
		ok("a place saved before the zoom: moved in on the next start", Rect2(Vector2.ZERO, view).grow(0.5).encloses(tb.float_rect), [tb.float_rect, view])
	else:
		ok("the table opened floating again", false, tb.mode)
	# No maps yet: its card beside the floating sheet, not under it.
	var empty: Control = null
	for l in tb.find_children("*", "Label", true, false):
		if l.text == "No maps yet":
			empty = l.get_parent().get_parent()  # its words' box, then the card
	ok("No maps yet: its card clear of the floating sheet", empty != null and not empty.get_global_rect().intersects(tb.panel.get_global_rect()),
		[empty.get_global_rect() if empty != null else null, tb.panel.get_global_rect()])
	# Tucked half off the edge on purpose: left as it was put.
	tb.float_rect = Rect2(view.x - 150, 24, 412, 600)
	tb._layout()
	tb._layout()
	ok("a sheet tucked half off the edge stays tucked", is_equal_approx(tb.float_rect.position.x, view.x - 150), tb.float_rect)

	# A smaller screen: only as far as it has room for, back up when it's bigger again.
	await _size(1220, 915)
	ok("a 4:3 tablet's size: Larger (1220 / 1.3 = 938) still fits", is_equal_approx(root.content_scale_factor, 1.3), root.content_scale_factor)
	await _size(412, 915)
	ok("an upright phone's size: back to 100%, the pick kept for later", is_equal_approx(root.content_scale_factor, 1.0) and TextSize.chosen() == "Larger", [root.content_scale_factor, TextSize.chosen()])
	ok("…the sheet alone (narrow)", not main._wide)
	ok("…the menu that opened again at the new size closed with the map, no freed node in its lambda", _freed().is_empty(), _freed())
	sh = _sheet(main.screen)
	if sh != null:
		sh._menu()
	await _frames()
	ok("…its menu leaves Text size out (no room on a phone)", sh != null and _named(root, "TextSizeWords") == null, _words())
	await _size(1465, 915)
	ok("a tablet's size again: 130% again", is_equal_approx(root.content_scale_factor, 1.3), root.content_scale_factor)

	# A computer's keys.
	_key(main, KEY_EQUAL)
	await _frames()
	ok("Ctrl +: Largest, 150%", TextSize.chosen() == "Largest" and is_equal_approx(root.content_scale_factor, 1.5), [TextSize.chosen(), root.content_scale_factor])
	ok("…the map still there", main._wide, root.get_visible_rect().size)
	_key(main, KEY_EQUAL)
	await _frames()
	ok("Ctrl + at Largest: stays", TextSize.chosen() == "Largest")
	_key(main, KEY_MINUS)
	await _frames()
	ok("Ctrl −: Larger, 130%", TextSize.chosen() == "Larger" and is_equal_approx(root.content_scale_factor, 1.3), [TextSize.chosen(), root.content_scale_factor])
	_key(main, KEY_0)
	await _frames()
	ok("Ctrl 0: Normal, 100%", TextSize.chosen() == "Normal" and is_equal_approx(root.content_scale_factor, 1.0), [TextSize.chosen(), root.content_scale_factor])
	await _size(1220, 915)
	TextSize.set_chosen("Larger")
	_key(main, KEY_EQUAL)
	await _frames()
	ok("4:3 tablet at Larger, Ctrl +: Largest, stopped where the map fits", TextSize.chosen() == "Largest" and root.get_visible_rect().size.x >= 819.9 and main._wide, [TextSize.chosen(), root.get_visible_rect().size])

	# The narrowest docked panel (340; Christmas, 2026-12-20: the Portrait card and the name menu ran
	# off its edge): both fit, at Normal.
	await _size(1465, 915)
	TextSize.set_chosen("Normal")
	TextSize.apply(root)
	eri.identity["avatarUrl"] = "https://example.invalid/eri.png"  # the long "Use D&D Beyond's picture" row
	main._show_character(eri)
	await _frames(6)
	tb = main.screen
	tb.mode = "left"
	tb.panel_w = 340.0
	tb._layout()
	await _frames(6)
	var psh = tb.panel_sheet
	psh._menu()
	await _frames(6)
	ok("a 340 panel: the name menu fits it", _pop_fits(tb), _pop_widths(tb))
	# A theme's name on two lines: its four colours stay round, not stretched to the row's height
	# (Christmas, 2026-12-20: Dragon-Scale Bound's swatches were tall pills).
	var sws := root.find_children("ThemeSwatches", "", true, false)
	var tall := sws.filter(func(s): return s.size.y > s.get_combined_minimum_size().y + 0.5)
	var two_lines := sws.filter(func(s): return s.get_parent().size.y > s.get_combined_minimum_size().y + 20.0)
	ok("a 340 panel: the theme names that take two lines keep round colours", sws.size() >= 10 and two_lines.size() >= 1 and tall.is_empty(),
		["themes %d, on two lines %d, stretched %d" % [sws.size(), two_lines.size(), tall.size()]])
	_close_pops()
	await _frames(4)
	psh._portrait_menu()
	await _frames(6)
	ok("a 340 panel: the Portrait card fits it", _pop_fits(tb), _pop_widths(tb))
	_close_pops()
	OS.remove_logger(catch)
	print("text_size: %s" % ("all passed" if fails == 0 else "%d FAILED" % fails))
	quit(1 if fails else 0)
