# The list's sheets on a phone (ui/roster.gd _sheet): Settings is taller than the screen, so it scrolls;
# until 2026-12-26 its title and first row (the app's dice or real ones) were cut off at the top.
#   godot --headless --path app -s res://tests/settings_fit_check.gd -- OUTDIR
extends SceneTree

const K := preload("res://ui/kit.gd")
const Roster := preload("res://ui/roster.gd")
const Storage := preload("res://core/storage.gd")

var fails := 0

func ok(what: String, cond: bool, got = null) -> void:
	print(("PASS " if cond else "FAIL ") + what + ("" if cond or got == null else ": got %s" % [got]))
	if not cond:
		fails += 1

func _frames(n := 6) -> void:
	for i in n:
		await process_frame

func _label(n: Node, starts: String) -> Label:
	for l in n.find_children("*", "Label", true, false):
		if str(l.text).begins_with(starts) and l.is_visible_in_tree() and not _going(l):
			return l
	return null

func _going(n: Node) -> bool:
	while n != null:
		if n.is_queued_for_deletion():
			return true
		n = n.get_parent()
	return false

func _tap(l: Label) -> void:
	var p: Node = l
	while not (p is PanelContainer):
		p = p.get_parent()
	for down in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = down
		p.gui_input.emit(ev)

func _open(r) -> Control:
	for d in r.overlay.get_children():
		if d.has_meta("scroll") and not d.is_queued_for_deletion():
			return d
	return null

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var out: String = OS.get_cmdline_user_args()[0]
	for high in [915, 700, 400]:
		var vp := SubViewport.new()
		vp.size = Vector2i(Vector2(412, high) * K.S)
		root.add_child(vp)
		var r = Roster.new().setup(Storage.new(out.path_join("none")))
		vp.add_child(r)
		r.size = Vector2(vp.size)
		await _frames()
		r._gear_menu()
		await _frames()
		var on_screen := func(l: Label) -> bool:
			return l != null and l.get_global_rect().position.y >= 0.0 and l.get_global_rect().end.y <= vp.size.y
		var sc: ScrollContainer = _open(r).get_meta("scroll")
		var room := sc.get_global_rect()
		var tag := "%d high: " % high
		ok(tag + "Settings' title and its first row are on the screen", on_screen.call(_label(r, "Settings")) and on_screen.call(_label(r, "Dice: ")), _label(r, "Settings").get_global_rect())
		ok(tag + "it scrolls", sc.get_v_scroll_bar().max_value > sc.size.y, [sc.get_v_scroll_bar().max_value, sc.size.y])
		sc.scroll_vertical = 100000
		await _frames(2)
		var last := _label(r, "Build ").get_global_rect()
		ok(tag + "…down to the build's date", last.position.y >= room.position.y and last.end.y <= room.end.y + 1, [last, room])
		# Sounds is near the bottom: flipped, it stays where it was.
		var was: int = sc.scroll_vertical
		_tap(_label(r, "Sounds: "))
		await _frames(8)
		var now: ScrollContainer = _open(r).get_meta("scroll")
		ok(tag + "a switch flipped near the bottom keeps the place", now != sc and absi(now.scroll_vertical - was) <= 40 * K.S, [was, now.scroll_vertical])
		_tap(_label(r, "Sounds: "))
		await _frames(8)
		_open(r).queue_free()
		await _frames(2)
		# A short sheet is only as tall as its words; the agent's setup scrolls by itself.
		r._message("Hello", "A line.", true)
		await _frames()
		sc = _open(r).get_meta("scroll")
		ok(tag + "a short sheet: no taller than what's in it", absf(sc.size.y - sc.get_child(0).get_combined_minimum_size().y) <= 1.0 and sc.size.y < 200 * K.S, sc.size)
		_open(r).queue_free()
		await _frames(2)
		if high > 400:
			r.show_agent_setup()
			await _frames(10)
			sc = _open(r).get_meta("scroll")
			ok(tag + "the agent's setup: one scroll, its own", sc.get_v_scroll_bar().max_value <= sc.size.y + 1, [sc.get_v_scroll_bar().max_value, sc.size.y])
		vp.queue_free()
		await _frames(2)
	await _keyboard(out)
	print("settings fit: %d failed" % fails)
	quit(1 if fails else 0)

# A phone on its side, a box near the end of a long sheet, and the keyboard: the sheet stays between the
# screen's top and the keyboard, and the box in sight, whether the keyboard comes at once or slides.
func _keyboard(out: String) -> void:
	for steps in [1, 16]:
		var vp := SubViewport.new()
		vp.size = Vector2i(Vector2(915, 412) * K.S)
		root.add_child(vp)
		var r = Roster.new().setup(Storage.new(out.path_join("none")))
		vp.add_child(r)
		r.size = Vector2(vp.size)
		await _frames()
		var v := K.VB(8)
		var box: LineEdit
		for i in 14:
			var e := LineEdit.new()
			e.custom_minimum_size.y = 40 * K.S
			v.add_child(e)
			if i == 11:
				box = e
		var dim: Control = r._sheet(v)
		await _frames()
		var card: Control = dim.get_meta("holder").get_child(0)
		var tag := "keyboard %s: " % ("at once" if steps == 1 else "in %d steps" % steps)
		var fits := func(kb: float) -> bool:
			var c := card.get_global_rect()
			return c.position.y >= 0.0 and c.end.y <= vp.size.y - kb + 1 and c.end.y >= vp.size.y - kb - 12 * K.S
		ok(tag + "the sheet fits before", fits.call(0.0), card.get_global_rect())
		K.keyboard_fake = 0.0
		box.grab_focus()
		await _frames()
		var tall := 220.0 * K.S
		for i in steps:
			K.keyboard_fake = tall * (i + 1) / steps
			await process_frame
		await _frames(4)
		ok(tag + "between the screen's top and the keyboard", fits.call(tall), [card.get_global_rect(), vp.size.y - tall])
		var room: Rect2 = dim.get_meta("scroll").get_global_rect()
		var at := box.get_global_rect()
		ok(tag + "the box being typed in is in sight", at.position.y >= room.position.y - 1 and at.end.y <= room.end.y + 1, [at, room])
		for i in steps:
			K.keyboard_fake = tall * (steps - i - 1) / steps
			await process_frame
		await _frames(4)
		ok(tag + "gone: the sheet is back at the bottom", fits.call(0.0), card.get_global_rect())
		K.keyboard_fake = -1.0
		vp.queue_free()
		await _frames(2)
