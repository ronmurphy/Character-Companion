# The phone's Back (ui/back_rule.gd). Seen on the tablet 2026-12-14, mid-fight: the turn order's
# menu (Make it their turn, Earlier…) was open and Back closed the whole app. Then Antigravity's
# review (2026-12-14): a window opening in the same frame as a Back kept the wrong setting; the Map
# screen closed a question hidden under it, or one under the turn order's card; the roll pad, a save
# and other windows let Back through to what's under them.
#   godot --headless --path app -s res://tests/back_rule_check.gd -- OUTDIR
extends SceneTree

const K := preload("res://ui/kit.gd")
const Themes := preload("res://ui/themes.gd")
const BackRule := preload("res://ui/back_rule.gd")
const TurnUI := preload("res://ui/turn_ui.gd")
const MapView := preload("res://ui/map_view.gd")
const TableNet := preload("res://core/table_net.gd")
const RollPad := preload("res://ui/roll_pad.gd")
const TablePanel := preload("res://ui/table_panel.gd")
const Tour := preload("res://ui/tour.gd")

var fails := 0

func ok(what: String, cond: bool, got = null) -> void:
	if cond:
		print("PASS ", what)
	else:
		fails += 1
		print("FAIL ", what, "" if got == null else ": got %s" % [got])

func _frames(n := 3) -> void:
	for i in n:
		await process_frame

# The phone's Back; true when the app would close (the engine reads quit_on_go_back once it's through).
func _press() -> bool:
	root.propagate_notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	return quit_on_go_back

func _live(n) -> bool:
	return is_instance_valid(n) and not n.is_queued_for_deletion()

# A window like the pickers (ui/hp_pad.gd): it answers Back itself, and keeps the app's setting
# while it's up, to give back when it closes. `aside`: a tour stepped aside (takes_back false).
func _modal(aside := false) -> Control:
	var s := GDScript.new()
	s.source_code = """extends Control
var aside := false
var _q := true
func _enter_tree():
	add_to_group("cc_modal")
	_q = get_tree().quit_on_go_back
	get_tree().quit_on_go_back = false
func _exit_tree():
	get_tree().quit_on_go_back = _q
func takes_back() -> bool:
	return not aside
"""
	s.reload()
	var m: Control = s.new()
	m.aside = aside
	return m

func _initialize() -> void:
	var out: String = OS.get_cmdline_user_args()[0]
	var t := Themes.get_theme("obsidian")
	var rule := BackRule.new()
	root.add_child(rule)
	quit_on_go_back = true
	var net = TableNet.get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED

	# ---- 1. the turn order's card (the one seen on the tablet) ----
	var tu := TurnUI.new()
	tu.t = t
	root.add_child(tu)
	await _frames()
	tu._popup("Lump (Guard)", [K.L("Initiative 6", t.fb, 13, t.text2)], [["Make it their turn", func(): pass]])
	var card = tu._pop
	ok("1. the turn order's card is up", _live(card))
	ok("1. Back: the app stays", _press() == false)
	# Straight after Back: with no fight, the turn order tidies its card away itself a few frames on.
	ok("1. …and Back closed the card", not _live(card) and tu._pop == null)
	await _frames(2)

	# ---- 2. the map's menu (map_view's pop-up) ----
	var img := Image.create(320, 320, false, Image.FORMAT_RGB8)
	img.save_png(out.path_join("b.png"))
	var dm := {"kind": "dm", "identity": {"name": "DM"}, "maps": [{"map": out.path_join("b.png"), "tokens": []}]}
	var mv = MapView.new().setup(dm, t)
	mv.on_save = func(): pass
	root.add_child(mv)
	mv.size = Vector2(1000, 700)
	await _frames(4)
	mv._pop(K.L("A menu", t.fb, 13, t.text), Vector2(40, 40))
	var menu = mv._pop_node
	ok("2. the map's menu is up", _live(menu))
	ok("2. Back: the app stays", _press() == false)
	ok("2. …and Back closed the menu", not _live(menu))
	await _frames(2)
	ok("2. then Back with nothing open closes the app, as before", _press() == true)

	# ---- 3. two up: Back closes the top one only ----
	var under := Control.new()
	BackRule.claim(under, under.queue_free)
	root.add_child(under)
	var sheet_q := ColorRect.new()  # a sheet's question (ui/sheet.gd _sheet), added later: on top
	sheet_q.add_to_group("cc_popup")
	root.add_child(sheet_q)
	await _frames()
	_press()
	await _frames(2)
	ok("3. Back closes the top one (the sheet's question)", not _live(sheet_q) and _live(under))
	_press()
	await _frames(2)
	ok("3. …then the one under it", not _live(under))

	# ---- 4. a window that answers Back itself: left to it ----
	var card4 := Control.new()
	BackRule.claim(card4, card4.queue_free)
	root.add_child(card4)
	var modal := _modal()
	root.add_child(modal)
	await _frames()
	ok("4. with a picker up (cc_modal), Back is the picker's: the app stays", _press() == false)
	await _frames(2)
	ok("4. …and the card under it stays", _live(card4))
	modal.queue_free()
	card4.queue_free()
	await _frames(2)

	# ---- 5. nothing open ----
	ok("5. nothing open, no table: Back closes the app, as before", _press() == true)
	await _frames()
	net.role = "host"
	ok("5. nothing open, hosting a table: the app stays", _press() == false)
	await _frames(2)
	net.role = "guest"
	ok("5. nothing open, at someone's table: the app stays", _press() == false)
	await _frames(2)
	net.role = ""
	net.fight = {"on": true}
	ok("5. nothing open, a fight on this device without a table: the app stays", _press() == false)
	await _frames(2)
	net.fight = {}
	ok("5. the table left: Back closes the app again", _press() == true)

	# ---- 6. the app has one (main.gd), and the Map screen goes first ----
	var main_src := FileAccess.get_file_as_string("res://main.gd")
	ok("6. main.gd adds the rule", "BackRule.new()" in main_src)
	var tm_src := FileAccess.get_file_as_string("res://ui/table_map.gd")
	ok("6. the Map screen answers Back itself (the rule leaves it be) and closes what's over it first",
		"add_to_group(\"cc_back_self\")" in tm_src and "close_top(get_tree(), self)" in tm_src)

	# ---- 7. a window opening in the same frame as a Back (Antigravity, 1A and 1B) ----
	# 1A: at a table, Back; the Map screen opens that frame (a join request opens it). Back on the Map
	# screen must not close the app when the map closes.
	await _frames()
	net.role = "host"
	_press()
	var map7 := Control.new()
	map7.add_to_group("cc_back_self")
	root.add_child(map7)
	await _frames(2)
	ok("7. the Map screen opened in Back's frame: Back on it doesn't close the app", _press() == false)
	map7.queue_free()
	await _frames(2)
	# 1B: a picker opens in Back's frame and keeps "stay" to give back; after it closes and the
	# table is left, Back is the app's again (it stayed "stay" for good).
	_press()
	var pick7 := _modal()
	root.add_child(pick7)
	await _frames(2)
	pick7.queue_free()
	await _frames(2)
	net.role = ""
	ok("7. a picker opened in Back's frame: once it's closed and the table left, Back closes the app", _press() == true)

	# ---- 8. what's on top over the Map screen (Antigravity, 2A and 2B) ----
	# The Map screen covers the sheet without hiding it; the turn order sits after it (main.gd).
	var sheet8 := Control.new()
	root.add_child(sheet8)
	var left8 := ColorRect.new()  # a question left open on the sheet, under the map
	left8.add_to_group("cc_popup")
	sheet8.add_child(left8)
	var map8 := Control.new()
	root.add_child(map8)
	var pops8 := ColorRect.new()  # the map's own question (its pops)
	pops8.add_to_group("cc_popup")
	map8.add_child(pops8)
	var card8 := Control.new()  # the turn order's card, drawn over the map's pops
	BackRule.claim(card8, card8.queue_free)
	root.add_child(card8)
	await _frames()
	ok("8. over the map, Back closes the turn order's card first", BackRule.close_top(self, map8) and not _live(card8) and _live(pops8))
	ok("8. …then the map's own question", BackRule.close_top(self, map8) and not _live(pops8))
	ok("8. …then nothing over the map: the map closes, the sheet's question stays", BackRule.close_top(self, map8) == false and _live(left8))
	# The "Update first" card: made before the Map screen, but on a layer over it (the review, 2027-01-01: Back closed the
	# map under it, and the card stayed).
	var lay8 := CanvasLayer.new()
	lay8.layer = 85
	root.add_child(lay8)
	root.move_child(lay8, 0)
	var upd8 := Control.new()
	BackRule.claim(upd8, upd8.queue_free)
	lay8.add_child(upd8)
	await _frames()
	ok("8. a card on a higher layer, earlier in the tree: over the map too", BackRule.close_top(self, map8) and not _live(upd8) and _live(left8))
	ok("8. …then the map closes", BackRule.close_top(self, map8) == false)
	lay8.queue_free()
	sheet8.queue_free()
	map8.queue_free()
	await _frames(2)

	# ---- 9. the roll pad (Antigravity, 3): Back is Cancel, the window under it stays ----
	var q9 := ColorRect.new()  # the level-up window, a short rest: the pad's answer goes back to it
	q9.add_to_group("cc_popup")
	root.add_child(q9)
	var got9 := []
	var ask9 := func(): got9.append(await RollPad.ask(self, t, "Hit points", "1d8", 2))
	ask9.call()
	await _frames()
	ok("9. Back with the roll pad up: the app stays", _press() == false)
	await _frames(2)
	ok("9. …the pad answers Cancel, and the window under it stays", got9 == [{"cancel": true}] and _live(q9), got9)
	# A number typed in, then Back: the number goes (the user, 2026-12-17).
	var got9b := []
	var ask9b := func(): got9b.append(await RollPad.ask(self, t, "Hit points", "1d8", 2))
	ask9b.call()
	await _frames()
	for pd in root.get_children():
		if pd.get_script() == RollPad:
			pd._press("5")
	ok("9. 5 typed, then Back: the app stays", _press() == false)
	await _frames(2)
	ok("9. …the pad sends the 5 (5 + 2), and the window under it stays", got9b == [{"n": 5, "total": 7}] and _live(q9), got9b)
	q9.queue_free()
	await _frames(2)

	# ---- 10. a question that has to be answered (a save, an opportunity attack; Antigravity, 5) ----
	var map10 := Control.new()
	root.add_child(map10)
	var save10 := Control.new()
	BackRule.hold(save10)
	root.add_child(save10)
	await _frames()
	ok("10. a save up, no table: Back leaves it up and the app stays", _press() == false)
	await _frames(2)
	ok("10. …and nothing under it closes", _live(save10) and BackRule.close_top(self, map10) and _live(save10))
	var got10 := []
	var ask10 := func(): got10.append(await RollPad.ask(self, t, "Dexterity save", "d20", 2))
	ask10.call()
	await _frames()
	_press()
	await _frames(2)
	ok("10. its \"Enter my roll\" pad over it: Back cancels the pad only", got10 == [{"cancel": true}] and _live(save10), got10)
	save10.queue_free()
	map10.queue_free()
	await _frames(2)

	# ---- 11. the tour stepped aside for a pop-up (Antigravity, 4) ----
	Tour.welcome(self, t)
	await _frames()
	var tour11 = Tour.running(self)
	ok("11. the tour is up", tour11 != null)
	tour11._paused = true  # stepped aside (_wait_out): hidden while where a number comes from is open
	tour11._show_all(false)
	var q11 := ColorRect.new()
	q11.add_to_group("cc_popup")
	root.add_child(q11)
	await _frames()
	ok("11. Back with the tour stepped aside for a pop-up: the app stays", _press() == false)
	await _frames(2)
	ok("11. …Back closed the pop-up on screen, not the tour behind it", not _live(q11) and Tour.running(self) == tour11 and _live(tour11))
	ok("11. stepped aside with nothing over it: Back skips the tour, as before, and the app stays", _press() == false)
	await _frames(2)
	ok("11. …the tour is gone", Tour.running(self) == null)
	var aside11 := _modal(true)  # a window that lets Back through (takes_back false)
	var q11b := ColorRect.new()
	q11b.add_to_group("cc_popup")
	root.add_child(q11b)
	root.add_child(aside11)
	await _frames()
	_press()
	await _frames(2)
	ok("11. a window that lets Back through: the pop-up closes", not _live(q11b) and _live(aside11))
	aside11.queue_free()
	await _frames(2)

	# ---- 12. the other windows (Antigravity, 5) ----
	var host12 := Control.new()
	root.add_child(host12)
	var dim12: Control = TablePanel.ask(host12, t, "Leave the table to open Eri?", "", "Stay", "Leave", func(): pass)
	await _frames()
	ok("12. the table's questions (Leave the table to open …?): Back closes them", _press() == false and not _live(dim12))
	host12.queue_free()
	await _frames(2)
	for f in ["roster", "report_sheet", "dm_home", "dm_ask", "note_write", "hurt_heal", "save_call", "roll_pad"]:
		ok("12. %s.gd: Back closes it" % f, "back_rule.gd\").claim(" in FileAccess.get_file_as_string("res://ui/%s.gd" % f))
	for f in ["save_ask", "opp_card"]:
		ok("12. %s.gd: Back leaves it up" % f, "back_rule.gd\").hold(self)" in FileAccess.get_file_as_string("res://ui/%s.gd" % f))

	# ---- 13. Android 16 sends each Back twice in one frame (the emulator's log, 2026-12-14: the
	# first closed "Take a rest", the second found nothing open and closed the app) ----
	var a13 := Control.new()
	BackRule.claim(a13, a13.queue_free)
	root.add_child(a13)
	var b13 := ColorRect.new()
	b13.add_to_group("cc_popup")
	root.add_child(b13)
	await _frames()
	var first13 := _press()
	var second13 := _press()
	await _frames(2)
	ok("13. two Backs in one frame: the app stays", first13 == false and second13 == false)
	ok("13. …and only the top window closed", not _live(b13) and _live(a13))
	a13.queue_free()
	await _frames(2)
	first13 = _press()
	second13 = _press()
	ok("13. nothing open, no table, two in one frame: the app closes, as before", first13 == true and second13 == true)
	await _frames()
	ok("13. the rule and the windows with their own Back take one per frame",
		"BackRule.once(self)" in FileAccess.get_file_as_string("res://ui/table_map.gd")
		and ["hp_pad", "target_pick", "light_pick", "heal_pick", "wild_shape", "map_still", "tour"].all(func(f): return ".once(self)" in FileAccess.get_file_as_string("res://ui/%s.gd" % f)))

	# ---- 14. a character's sheet: Back goes to the character list (the UI audit's #20, pick C,
	# 2026-12-20: mockups/shots/app/ui-audit-20-back.jpg); at a table, nothing, as before ----
	var went: Array = []
	var sheet14 := Control.new()
	BackRule.home(sheet14, func(): went.append(1))
	root.add_child(sheet14)
	var q14 := ColorRect.new()  # a question open on the sheet
	q14.add_to_group("cc_popup")
	root.add_child(q14)
	await _frames()
	ok("14. a question open on the sheet: Back closes it, the app stays, the sheet stays", _press() == false)
	await _frames(2)
	ok("14. …not to the list", not _live(q14) and went.is_empty())
	net.role = "guest"
	ok("14. nothing open, at a table: the app stays", _press() == false)
	await _frames(2)
	ok("14. …and the sheet stays (no dropping out by an edge swipe)", went.is_empty())
	net.role = ""
	var first14 := _press()
	var second14 := _press()  # Android 16's second
	ok("14. nothing open, no table: the app stays", first14 == false and second14 == false)
	await _frames(2)
	ok("14. …and the sheet goes to the list, once", went.size() == 1)
	sheet14.queue_free()
	await _frames(2)
	ok("14. on the list (no sheet): Back closes the app, as before", _press() == true)
	ok("14. main.gd: a character's screen goes back to the list", "BackRule.home(sh, show_list)" in FileAccess.get_file_as_string("res://main.gd"))

	print("back_rule: %d failed" % fails)
	quit(1 if fails else 0)
