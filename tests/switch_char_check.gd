# Opening another character while at a table (the game, 2026-12-11: at the table as Gwark, Eri opened
# from the list, and the phone was half Eri, half Gwark): the app asks first, Stay keeps the table
# and the list, Leave stops the table and opens the other sheet. Run through tests/all.sh
# (switch_char), in its own HOME.
extends SceneTree

var fails := 0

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

func _label(root_: Node, text: String) -> Control:
	for l in root_.find_children("*", "Label", true, false):
		if l.text == text:
			var c: Node = l
			while c != null and not (c is Control and (c as Control).gui_input.get_connections().size() > 0):
				c = c.get_parent()  # the button: the panel the label sits in, which takes the tap
			return c as Control
	return null

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var main = load("res://main.gd").new()
	root.add_child(main)
	await process_frame
	var gwark := {"id": "gw", "identity": {"name": "Gwark"}, "classes": [], "abilities": {}, "items": [], "spells": []}
	var eri := {"id": "er", "identity": {"name": "Eri"}, "classes": [], "abilities": {}, "items": [], "spells": []}
	var net = load("res://core/table_net.gd").get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.role = "guest"
	net.ch = gwark
	net.table_name = "Gabe's table"
	var list: Control = main.screen
	main.open_sheet(eri)
	await process_frame
	ok("asked first, the list still there", main.screen == list and _label(list, "Leave the table to open Eri?") != null)
	_tap(_label(list, "Stay as Gwark"))
	await process_frame
	ok("Stay: still at the table as Gwark, on the list, the question gone", net.role == "guest" and net.ch == gwark and main.screen == list and _label(list, "Leave the table to open Eri?") == null)
	main.open_sheet(eri)
	await process_frame
	_tap(_label(list, "Leave, open Eri"))
	for k in 3:
		await process_frame
	ok("Leave: off the table, Eri's sheet open", net.role == "" and main.current_ch == eri and main.screen != list, [net.role, main.current_ch])
	# The same character again at a table: no question.
	net.role = "guest"
	net.ch = eri
	main.open_sheet(eri)
	await process_frame
	ok("the same character: opened straight away", _label(main.screen, "Leave the table to open Eri?") == null and main.current_ch == eri)
	net.role = ""
	print("switch_char: ", "all passed" if fails == 0 else "%d failed" % fails)
	quit(1 if fails else 0)
