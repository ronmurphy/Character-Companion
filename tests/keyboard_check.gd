# The room the pages and pop-ups leave for a phone's on-screen keyboard (K.keyboard): only while a text box
# of ours is being typed in. Coming back from another app with its keyboard up, Godot keeps that height, and
# the creator's page and every pop-up stood half a screen up (the user's phone, 2026-12-22).
extends SceneTree
const K := preload("res://ui/kit.gd")
const Themes := preload("res://ui/themes.gd")
const Make := preload("res://ui/make_quick.gd")
const BP := preload("res://core/book_page.gd")
const KB := 370.0
var fails := 0

func ok(what: String, good: bool, got = "") -> void:
	if not good:
		fails += 1
		print("FAIL ", what, "  got: ", got)

func _init() -> void:
	_run.call_deferred()

func _wait(n := 4) -> void:
	for i in n:
		await process_frame

func _bottom(c: Control) -> float:  # what's left under it
	return root.size.y - c.get_global_rect().end.y

func _click(at: Vector2) -> void:
	for down in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = down
		ev.position = at
		ev.global_position = at
		root.push_input(ev, true)

func _run() -> void:
	root.size = Vector2i(412, 915)
	var t := Themes.get_theme("obsidian")
	K.keyboard_fake = KB  # another app's, kept by the engine

	# --- the creator's pages ---
	var mq: Control = Make.new().setup(t, "2014")
	mq.page = "how"
	mq.asks_how = true
	root.add_child(mq)
	await _wait()
	ok("the first question: the whole screen", mq._pad.size.y < 1.0, mq._pad.size.y)
	mq.add_from_book("species", "2014")
	await _wait()
	ok("Add from rulebooks: the whole screen", mq._pad.size.y < 1.0 and _bottom(mq._sc) < 120, [mq._pad.size.y, _bottom(mq._sc)])
	var le: LineEdit = mq.find_child("BookLink", true, false)
	le.grab_focus()
	await _wait()
	ok("typing the link: the page ends above the keyboard", absf(mq._pad.size.y - KB) < 1.0, mq._pad.size.y)
	mq.show_page()
	await _wait()
	ok("the box left: it goes down with the keyboard", mq._pad.size.y > 0.0, mq._pad.size.y)
	await create_timer(K.KEYBOARD_SLIDE / 1000.0 + 0.1).timeout
	await _wait()
	ok("…and the page is whole again", mq._pad.size.y < 1.0, mq._pad.size.y)

	# --- its windows: not behind the keyboard, and a reading isn't stopped by a tap beside it ---
	le = mq.find_child("BookLink", true, false)
	le.grab_focus()
	await _wait()
	mq.book._doing = {"url": "https://example.com/x", "title": "", "md": "", "which": ""}
	mq.book._wait_win("Getting the page…")
	await _wait()
	var typed := root.gui_get_focus_owner()
	ok("a window opened while typing: the box is left, and the keyboard goes", not (typed is LineEdit), typed)
	_click(Vector2(200, 60))
	await _wait()
	ok("a tap beside \"Reading the page\" doesn't stop it", is_instance_valid(mq._win) and not mq.book._doing.is_empty())
	mq.back()
	await _wait()
	ok("…Back does", not is_instance_valid(mq._win) and mq.book._doing.is_empty())
	await create_timer(K.KEYBOARD_SLIDE / 1000.0 + 0.1).timeout
	mq.book.d.traits.append(BP.trait_of({"name": "Keen Nose", "text": "You smell far."}))
	mq.book._open_trait(0)
	await _wait()
	var card := func() -> Rect2: return ((mq._win.get_meta("holder") as Control).get_child(0) as Control).get_global_rect()
	ok("a trait's window sits at the bottom", root.size.y - card.call().end.y < 20, card.call())
	(mq._win.find_child("TraitText", true, false) as TextEdit).grab_focus()
	await _wait(8)
	ok("…above the keyboard while its words are typed", absf(root.size.y - card.call().end.y - KB) < 20 and card.call().position.y >= 0, card.call())
	var words: Rect2 = (mq._win.find_child("TraitText", true, false) as Control).get_global_rect()
	ok("…with the words in sight", words.position.y >= card.call().position.y and words.end.y <= card.call().end.y + 1, [words, card.call()])
	_click(Vector2(200, 5))
	await _wait()
	ok("a tap beside that one closes it", not is_instance_valid(mq._win))
	await create_timer(K.KEYBOARD_SLIDE / 1000.0 + 0.1).timeout
	mq.queue_free()
	await _wait()

	# --- a pop-up on the list of characters ---
	var ro: Control = load("res://ui/roster.gd").new().setup(load("res://core/storage.gd").new("user://keyboard_chars"))
	root.add_child(ro)
	await _wait()
	var box := LineEdit.new()
	var pop: Control = ro._sheet(K.VB(8, [K.L("Add a character", t.fh, 20, t.text), box]))
	await _wait()
	var under := func() -> float: return (pop.get_meta("holder") as Control).get_theme_constant("margin_bottom")
	ok("a pop-up sits at the bottom", under.call() < 20, under.call())
	box.grab_focus()
	await _wait()
	ok("…and above the keyboard while its box is typed in", under.call() > KB, under.call())
	box.release_focus()
	await create_timer(K.KEYBOARD_SLIDE / 1000.0 + 0.1).timeout
	await _wait()
	ok("…and down again after", under.call() < 20, under.call())
	ro.queue_free()
	await _wait()

	# --- every screen asks the kit ---
	for f in DirAccess.get_files_at("res://ui"):
		if f.ends_with(".gd") and f != "kit.gd":
			ok(f + " asks K.keyboard for the height", not FileAccess.get_file_as_string("res://ui/" + f).contains("virtual_keyboard_get_height"))
	K.keyboard_fake = -1.0
	print("keyboard: ", "all passed" if fails == 0 else "%d failed" % fails)
	quit(1 if fails else 0)
