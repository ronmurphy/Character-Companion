# The phone's Back (ui/back_rule.gd). Seen on the tablet 2026-12-14, mid-fight: the turn order's
# menu (Make it their turn, Earlier…) was open and Back closed the whole app.
#   godot --headless --path app -s res://tests/back_rule_check.gd -- OUTDIR
extends SceneTree

const K := preload("res://ui/kit.gd")
const Themes := preload("res://ui/themes.gd")
const BackRule := preload("res://ui/back_rule.gd")
const TurnUI := preload("res://ui/turn_ui.gd")
const MapView := preload("res://ui/map_view.gd")
const TableNet := preload("res://core/table_net.gd")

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

func _back() -> void:
	root.propagate_notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)

func _live(n) -> bool:
	return is_instance_valid(n) and not n.is_queued_for_deletion()

func _initialize() -> void:
	var out: String = OS.get_cmdline_user_args()[0]
	var t := Themes.get_theme("obsidian")
	var rule := BackRule.new()
	root.add_child(rule)
	quit_on_go_back = true

	# ---- 1. the turn order's card (the one seen on the tablet) ----
	var tu := TurnUI.new()
	tu.t = t
	root.add_child(tu)
	await _frames()
	tu._popup("Lump (Guard)", [K.L("Initiative 6", t.fb, 13, t.text2)], [["Make it their turn", func(): pass]])
	var card = tu._pop
	ok("1. the turn order's card is up", _live(card))
	_back()
	ok("1. Back: the app stays", quit_on_go_back == false)
	# Straight after Back: with no fight, the turn order tidies its card away itself a few frames on.
	ok("1. …and Back closed the card", not _live(card) and tu._pop == null)
	await _frames(2)
	ok("1. Back is the app's again after", quit_on_go_back == true)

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
	_back()
	ok("2. Back: the app stays", quit_on_go_back == false)
	ok("2. …and Back closed the menu", not _live(menu))
	await _frames(2)
	ok("2. Back is the app's again after", quit_on_go_back == true)

	# ---- 3. two up: Back closes the top one only ----
	var under := Control.new()
	BackRule.claim(under, under.queue_free)
	root.add_child(under)
	var sheet_q := ColorRect.new()  # a sheet's question (ui/sheet.gd _sheet), added later: on top
	sheet_q.add_to_group("cc_popup")
	root.add_child(sheet_q)
	await _frames()
	_back()
	await _frames(2)
	ok("3. Back closes the top one (the sheet's question)", not _live(sheet_q) and _live(under))
	_back()
	await _frames(2)
	ok("3. …then the one under it", not _live(under))

	# ---- 4. a window that answers Back itself: left to it ----
	var card4 := Control.new()
	BackRule.claim(card4, card4.queue_free)
	root.add_child(card4)
	var modal := Control.new()
	modal.add_to_group("cc_modal")
	root.add_child(modal)
	await _frames()
	_back()
	await _frames(2)
	ok("4. with a picker up (cc_modal), Back is the picker's: the card under it stays", _live(card4))
	modal.queue_free()
	card4.queue_free()
	await _frames(2)

	# ---- 5. nothing open ----
	_back()
	ok("5. nothing open, no table: Back closes the app, as before", quit_on_go_back == true)
	var net = TableNet.get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.role = "host"
	_back()
	ok("5. nothing open, hosting a table: the app stays", quit_on_go_back == false)
	await _frames(2)
	net.role = "guest"
	_back()
	ok("5. nothing open, at someone's table: the app stays", quit_on_go_back == false)
	await _frames(2)
	net.role = ""
	net.fight = {"on": true}
	_back()
	ok("5. nothing open, a fight on this device without a table: the app stays", quit_on_go_back == false)
	await _frames(2)
	net.fight = {}
	ok("5. Back is the app's again after", quit_on_go_back == true)

	# ---- 6. the app has one (main.gd), and the Map screen goes first ----
	var main_src := FileAccess.get_file_as_string("res://main.gd")
	ok("6. main.gd adds the rule", "BackRule.new()" in main_src)
	var tm_src := FileAccess.get_file_as_string("res://ui/table_map.gd")
	ok("6. the Map screen answers Back itself (the rule leaves it be) and closes a card over it first",
		"add_to_group(\"cc_back_self\")" in tm_src and "close_top(get_tree())" in tm_src)

	print("back_rule: %d failed" % fails)
	quit(1 if fails else 0)
