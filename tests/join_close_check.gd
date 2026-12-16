# The map's table menu after joining (the gauntlet, 2026-12-15: on the Lenovo, "At X's table" stayed
# open over the turn order): opened before getting in, it closes once let in, as the sheet's Join card
# does; opened at the table, it stays open while the table changes. Run through tests/all.sh
# (join_close), in its own HOME.
extends SceneTree

const MapView := preload("res://ui/map_view.gd")
const TableNet := preload("res://core/table_net.gd")
const Themes := preload("res://ui/themes.gd")

var fails := 0

func ok(what: String, good: bool, got = "") -> void:
	print(("PASS " if good else "FAIL ") + what + ("" if good else "  got: " + str(got)))
	if not good:
		fails += 1

func _frames(n := 3) -> void:
	for i in n:
		await process_frame

func _initialize() -> void:
	_run.call_deferred()

func _up(mv) -> bool:
	return mv._table_open and is_instance_valid(mv._pop_node) and not mv._pop_node.is_queued_for_deletion()

func _run() -> void:
	var out: String = OS.get_cmdline_user_args()[0]
	var t := Themes.get_theme("obsidian")
	var net = TableNet.get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	var img := Image.create(320, 320, false, Image.FORMAT_RGB8)
	img.save_png(out.path_join("j.png"))
	var dm := {"kind": "dm", "identity": {"name": "DM"}, "maps": [{"map": out.path_join("j.png"), "tokens": []}]}
	var mv = MapView.new().setup(dm, t)
	mv.on_save = func(): pass
	root.add_child(mv)
	mv.size = Vector2(1000, 700)
	await _frames(4)

	# Joining: Join was tapped in the menu, the host hasn't let us in yet.
	net.role = "guest"
	net.table_name = "Gabe's table"
	net.status = "Asking to join…"
	mv._table_menu()
	await _frames()
	ok("asking to join: the menu is up", _up(mv))
	net.status = "Waiting for Gabe's table to let you in…"
	net.changed.emit()
	await _frames()
	ok("waiting to be let in: the menu stays up", _up(mv))
	net.status = "At Gabe's table"
	net.changed.emit()
	await _frames()
	ok("let in: the menu closes by itself", not _up(mv), [mv._table_open, mv._pop_node])

	# At the table already: the menu opened on purpose stays while the table changes.
	mv._table_menu()
	await _frames()
	net.changed.emit()
	await _frames()
	ok("opened at the table: it stays up when the table changes", _up(mv))
	mv._close_table()
	await _frames()

	# Closed by hand while waiting, then opened at the table: not closed by the old join.
	net.status = "Waiting for Gabe's table to let you in…"
	mv._table_menu()
	await _frames()
	mv._pop_node.queue_free()  # a tap outside
	await _frames()
	net.status = "At Gabe's table"
	mv._table_menu()
	await _frames()
	net.changed.emit()
	await _frames()
	ok("closed while waiting, opened again at the table: it stays up", _up(mv))

	net.role = ""
	net.status = ""
	mv.queue_free()
	await _frames()
	print("join_close: ", "all passed" if fails == 0 else "%d failed" % fails)
	quit(1 if fails else 0)
