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
	list.rebuild()  # the phone turned, or a newer version found: the list drawn again under it
	await process_frame
	ok("…also after the list redraws (2026-12-25: the question vanished)", _label(list, "Leave the table to open Eri?") != null)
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
	# Run the game while hosting as a character (the gauntlet, 2026-12-15: hosting as the DM ended
	# Sildah's table for everyone without a word): asked first too.
	net.role = ""
	list = main.show_list()
	await process_frame
	var sildah := {"id": "si", "identity": {"name": "Sildah"}, "classes": [], "abilities": {}, "items": [], "spells": []}
	net.role = "host"
	net.ch = sildah
	net.table_name = "Sildah's table"
	main.show_dm()
	for k in 30:  # (a busy computer: one frame wasn't always enough, 2026-12-22)
		await process_frame
		if _label(list, "Stop hosting to run the game?") != null:
			break
	ok("Run the game while hosting: asked first, the list still there", main.screen == list and _label(list, "Stop hosting to run the game?") != null)
	_tap(_label(list, "Stay as Sildah"))
	await process_frame
	ok("Stay: still hosting as Sildah, on the list", net.role == "host" and net.ch == sildah and main.screen == list and _label(list, "Stop hosting to run the game?") == null)
	main.show_dm()
	await process_frame
	_tap(_label(list, "Stop hosting, run the game"))
	for k in 3:
		await process_frame
	ok("Stop hosting: off the table, the DM's page open", net.role == "" and main.screen != list and main.screen.get_script() == load("res://ui/dm_home.gd"), [net.role, main.screen])
	# At a table as the DM already: Run the game goes straight there.
	net.role = "guest"
	net.ch = {"id": "dm", "kind": "dm", "identity": {"name": "Dungeon Master"}}
	var was: Control = main.show_list()
	await process_frame
	main.show_dm()
	await process_frame
	ok("at the table as the DM: no question, the DM's page open", (not is_instance_valid(was) or was.is_queued_for_deletion()) and main.screen.get_script() == load("res://ui/dm_home.gd"), main.screen)
	net.role = ""

	# Back after a restart (core/table_net.gd rejoin; the two-device check has the real table): a
	# seat from the last hour takes the sheet back to its table by itself; an older one doesn't;
	# a table that doesn't answer is given up after a minute.
	var TN = load("res://core/table_net.gd")
	var cf := ConfigFile.new()
	cf.load(TN._cfg())
	cf.set_value("table", "seat", {"ip": "127.0.0.1", "port": 9, "id": "", "table": "Gabe's table", "char": "er", "at": Time.get_unix_time_from_system() - 2 * 3600})
	cf.save(TN._cfg())
	main.show_list()
	await process_frame
	main.open_sheet(eri)
	await process_frame
	ok("a seat from hours ago: the sheet opens off the table", net.role == "" and main.current_ch == eri, [net.role, net.status])
	main.show_list()
	await process_frame
	cf.set_value("table", "seat", {"ip": "127.0.0.1", "port": 9, "id": "", "table": "Gabe's table", "char": "gw", "at": Time.get_unix_time_from_system() - 600})
	cf.save(TN._cfg())
	main.open_sheet(eri)
	await process_frame
	ok("another character's seat: Eri opens off the table", net.role == "", [net.role, net.status])
	main.show_list()
	await process_frame
	cf.set_value("table", "seat", {"ip": "127.0.0.1", "port": 9, "id": "", "table": "Gabe's table", "char": "er", "at": Time.get_unix_time_from_system() - 600})
	cf.save(TN._cfg())
	main.open_sheet(eri)
	await process_frame
	ok("Eri's seat from 10 minutes ago: back to Gabe's table by itself", net.role == "guest" and is_same(net.ch, main.current_ch) and str(net.status).begins_with("Getting back to Gabe's table"), [net.role, net.status])
	net._retry["since"] = Time.get_ticks_msec() - TN.REJOIN_MS - 1000
	net._process(0.0)
	ok("no answer for a minute: given up, and it says so", net.role == "" and str(net.status).begins_with("Couldn't get back to Gabe's table"), [net.role, net.status])
	ok("…and the seat is forgotten", TN.seat_for(eri).is_empty())
	ok("…and it stops asking the Wi-Fi", net._udp == null, net._udp)
	net.status = ""

	# Antigravity's review, 2026-12-16. The first try can't even start (the Wi-Fi still coming up):
	# still trying, so the retries and the minute's limit run.
	main.show_list()
	await process_frame
	cf.set_value("table", "seat", {"ip": "no.such.address", "port": 9, "id": "", "table": "Gabe's table", "char": "er", "at": Time.get_unix_time_from_system() - 600})
	cf.save(TN._cfg())
	main.open_sheet(eri)
	await process_frame
	ok("a seat whose first try fails at once: still getting back", net.role == "guest" and str(net.status).begins_with("Getting back to Gabe's table") and net._retry.has("since"), [net.role, net.status, net._retry])
	net._retry["since"] = Time.get_ticks_msec() - TN.REJOIN_MS - 1000
	net._process(0.0)
	ok("…and given up after the minute", net.role == "" and str(net.status).begins_with("Couldn't get back"), [net.role, net.status])
	# Waiting to be let back in, then the connection drops: a minute again, not for ever.
	net.role = "guest"
	net._retry = {"ip": "127.0.0.1", "port": 9, "at": 0, "since": Time.get_ticks_msec()}
	net._guest_message({"t": "wait", "table": "Gabe's table"})
	ok("waiting to be let in: no limit while the host decides", not net._retry.has("since"))
	net._lost()
	ok("dropped while waiting: the minute's limit again", net._retry.has("since"), net._retry)
	net._retry["since"] = Time.get_ticks_msec() - TN.REJOIN_MS - 1000
	net._process(0.0)
	ok("…and given up after it", net.role == "", [net.role, net.status])
	# Joined by a typed address: the welcome gives the table's id, to find it again if it moves.
	net.role = "guest"
	net._table_id = ""
	net._join_at = {"ip": "10.0.0.9", "port": 9}
	net.ch = eri
	net._guest_message({"t": "welcome", "table": "Gabe's table", "host": "gabe-dev"})
	ok("joined by address: the table's id kept from its welcome", net._table_id == "gabe-dev" and str(TN.seat_for(eri).get("id", "")) == "gabe-dev", [net._table_id, TN.seat_for(eri)])
	net._tcp = null
	net.role = ""
	# Hosting later: the old seat goes (not back to Gabe's table when Eri opens next).
	net.host(eri, func(): pass)
	ok("hosting: the seat from another table is forgotten", TN.seat_for(eri).is_empty())
	net.stop()
	net.status = ""
	print("switch_char: ", "all passed" if fails == 0 else "%d failed" % fails)
	quit(1 if fails else 0)
