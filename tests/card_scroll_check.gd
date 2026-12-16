# The DM's monster card when it's taller than its room (the gauntlet, 2026-12-15: on the big tablet
# Roll's answer, "Holt is behind a wall (total cover)…", landed below the screen and the card went
# back to its top, so a Roll looked like it did nothing): built again for the same token it stays
# scrolled where it was, and a new answer scrolls into view. Run through tests/all.sh (card_scroll),
# in its own HOME.
extends SceneTree

const MapView := preload("res://ui/map_view.gd")
const DmDock := preload("res://ui/dm_dock.gd")
const Themes := preload("res://ui/themes.gd")

var fails := 0

func ok(what: String, good: bool, got = "") -> void:
	print(("PASS " if good else "FAIL ") + what + ("" if good else "  got: " + str(got)))
	if not good:
		fails += 1

func _frames(n := 4) -> void:
	for i in n:
		await process_frame

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var out: String = OS.get_cmdline_user_args()[0]
	DmDock.PREFS = out.path_join("app.cfg")
	var t := Themes.get_theme("obsidian")
	var net = load("res://core/table_net.gd").get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	var img := Image.create(320, 320, false, Image.FORMAT_RGB8)
	img.save_png(out.path_join("c.png"))
	var dm := {"kind": "dm", "identity": {"name": "DM"}, "maps": [{"map": out.path_join("c.png"),
		"tokens": [{"name": "Goblin", "art": "goblin", "c": 3, "r": 2, "id": "g1", "hp": 7}]}]}
	var mv = MapView.new().setup(dm, t)
	mv.on_save = func(): pass
	mv.phone = true  # the card floats, as tall as the room under the bar
	root.add_child(mv)
	mv.size = Vector2(900, 330)
	await _frames()
	mv._sel = 0
	mv._show_token_bar()
	await _frames()
	var sc: ScrollContainer = mv._card_scroll
	var most: float = sc.get_v_scroll_bar().max_value - sc.get_v_scroll_bar().page
	ok("the Goblin's card is taller than its room (it scrolls)", is_instance_valid(sc) and most > 60, most)

	sc.scroll_vertical = 40
	mv._show_token_bar()  # its hit points changed, say
	await _frames()
	ok("built again for the same token: still scrolled where it was", mv._card_scroll != sc and mv._card_scroll.scroll_vertical == 40, mv._card_scroll.scroll_vertical)

	mv.card_state["g1"]["lines"] = [["Holt is behind a wall (total cover): it can't be targeted. Roll again to roll anyway.", 13, t.accent]]
	mv._show_token_bar()  # Roll's answer
	mv._show_token_bar()  # and again at once (a sheet came in): the scroll still goes to it
	await _frames()
	sc = mv._card_scroll
	var res: Control = mv._card_rows.find_child("RollResult", true, false)
	var sr: Rect2 = sc.get_global_rect()
	var rr: Rect2 = res.get_global_rect() if res != null else Rect2()
	ok("a new answer: the card scrolls to it", res != null and rr.position.y >= sr.position.y - 1 and rr.end.y <= sr.end.y + 1, [sr, rr, sc.scroll_vertical])
	var at: int = sc.scroll_vertical

	sc.scroll_vertical = 0  # the DM scrolls back up to the attacks
	mv._show_token_bar()  # the same answer, built again: not pulled down to it again
	await _frames()
	ok("the same answer built again: the card stays where the DM put it", mv._card_scroll.scroll_vertical == 0 and at > 0, [mv._card_scroll.scroll_vertical, at])

	mv._sel = -1
	mv._show_token_bar()
	mv.queue_free()
	await _frames()
	print("card_scroll: ", "all passed" if fails == 0 else "%d failed" % fails)
	quit(1 if fails else 0)
