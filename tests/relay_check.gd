# "Through my computer" against a Plasma LLM: connects as a companion, opens its own chat,
# asks one question and prints the answer. Use a test window, never the live one:
#   ~/.config/plasmallm/tools/plasmallm-test-window.sh start WORK 18777
#   godot --headless --path app -s res://tests/relay_check.gd -- 127.0.0.1:18777 "question" [twice]
# "fresh": then Journal & start fresh, checking it stays in the same tab.
# "p31": protocol 31: the character's folder made, a file of the app's copied there, the journal read.
# "maps": the character's maps to the computer (Maps/ + maps.json), then fetched back as another device would.
# "twice": then drops the connection and asks again, checking the same chat (tab) is resumed.
# Puts the agent settings back as they were afterwards.
extends SceneTree

const Prefs := preload("res://core/agent_prefs.gd")
const AgentDesk := preload("res://core/agent_desk.gd")
const AgentLink := preload("res://core/agent_link.gd")

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var keep := FileAccess.get_file_as_string(Prefs.PATH) if FileAccess.file_exists(Prefs.PATH) else ""
	Prefs.set_values({"kind": "relay", "relay_host": args[0]})
	var ch: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://samples/sample.dndv.json"))
	ch["id"] = "relay-check"
	var desk = AgentDesk.for_character(ch)
	if args.size() > 2 and args[2] == "p31":
		var nf := FileAccess.open(load("res://core/agent_tools.gd").files_dir(ch).path_join("loot.md"), FileAccess.WRITE)
		nf.store_string("# Loot\n- a silver key\n")
		nf.close()
		var png := Image.create(8, 8, false, Image.FORMAT_RGB8)
		png.fill(Color.RED)
		DirAccess.make_dir_recursive_absolute(preload("res://core/portraits.gd").dir)
		var pf := FileAccess.open(preload("res://core/portraits.gd").path_for("relay-check"), FileAccess.WRITE)
		pf.store_buffer(png.save_png_to_buffer())
		pf.close()
		var ph := PackedByteArray()
		ph.resize(6000000)
		ph.fill(77)
		var phf := FileAccess.open(load("res://core/agent_tools.gd").files_dir(ch).path_join("photo.bin"), FileAccess.WRITE)
		phf.store_buffer(ph)
		phf.close()
		var nf2 := FileAccess.open(load("res://core/agent_tools.gd").files_dir(ch).path_join("quests.md"), FileAccess.WRITE)
		nf2.store_string("# Quests\n")
		nf2.close()
	var link = AgentLink.for_desk(desk, self)
	await _ask(desk, link, args[1] if args.size() > 1 else "hello")
	if args.size() > 2 and args[2] == "fresh":
		# Journal & start fresh: a new chat in the same tab (no "another tab" note), and the
		# first message of it sent once the journal turn ended.
		var first: String = link._session
		load("res://core/agent_journal.gd").begin(desk, self)
		var t0 := Time.get_ticks_msec()
		while Time.get_ticks_msec() - t0 < 90000 and (desk.journal != "" or desk.busy or link.state != "ready"):
			await process_frame
		var other_tab: bool = desk.messages.any(func(m): return str(m.text).contains("another tab"))
		print("fresh: first chat ", first, ", now ", link._session, ": ", "NEW CHAT" if first != link._session and link._session != "" else "SAME CHAT", ", ", "ANOTHER TAB" if other_tab else "same tab")
	if args.size() > 2 and args[2] == "p31":
		print("p31: protocol ", link._proto, ", chat folder ", link._cwd(), " (character's: ", link._cwd() == link.char_dir(), ")")
		var t1 := Time.get_ticks_msec()
		while Time.get_ticks_msec() - t1 < 5000 and not FileAccess.file_exists(link.char_dir() + "/loot.md"):
			await process_frame
		print("p31: portrait copied: ", FileAccess.file_exists(link.char_dir() + "/portrait.png"))
		DirAccess.remove_absolute(ProjectSettings.globalize_path(preload("res://core/portraits.gd").path_for("relay-check")))
		var t5 := Time.get_ticks_msec()
		while Time.get_ticks_msec() - t5 < 15000 and FileAccess.get_size(link.char_dir() + "/photo.bin") != 6000000:
			await process_frame
		print("p31: 6 MB photo.bin sent whole: ", FileAccess.get_size(link.char_dir() + "/photo.bin") == 6000000)
		print("p31: loot.md copied: ", FileAccess.get_file_as_string(link.char_dir() + "/loot.md") == "# Loot\n- a silver key\n")
		var got := []
		link.journal(5, func(es: Array): got.append(es))
		var t2 := Time.get_ticks_msec()
		while Time.get_ticks_msec() - t2 < 5000 and got.is_empty():
			await process_frame
		print("p31: journal answered: ", not got.is_empty(), ", entries ", got[0].size() if got.size() else -1)
		# Protocol 33: list the folder, fetch a file bigger than one part (1 MB), whole and unchanged.
		var big := PackedByteArray()
		big.resize(2600000)
		for i in big.size():
			big[i] = (i * 7919) % 251
		var bf := FileAccess.open(link.char_dir() + "/map.bin", FileAccess.WRITE)
		bf.store_buffer(big)
		bf.close()
		var listed := []
		link.list_files("", false, func(es: Array, e: String): listed.append([es, e]))
		var t3 := Time.get_ticks_msec()
		while Time.get_ticks_msec() - t3 < 5000 and listed.is_empty():
			await process_frame
		print("p33: listed: ", listed[0][0].map(func(x): return str(x.name)) if listed.size() else "nothing", " ", listed[0][1] if listed.size() else "")
		var fetched := []
		link.get_file("map.bin", func(b: PackedByteArray, e: String): fetched.append([b, e]))
		var t4 := Time.get_ticks_msec()
		while Time.get_ticks_msec() - t4 < 20000 and fetched.is_empty():
			await process_frame
		print("p33: map.bin fetched whole: ", fetched.size() > 0 and fetched[0][0] == big, " (", fetched[0][0].size() if fetched.size() else -1, " bytes) ", fetched[0][1] if fetched.size() else "timeout")
	if args.size() > 2 and args[2] == "maps":
		var MP := preload("res://core/map_photo.gd")
		DirAccess.make_dir_recursive_absolute(MP.maps_dir())
		var img := Image.create(64, 48, false, Image.FORMAT_RGB8)
		img.fill(Color.DARK_GREEN)
		var p1 := MP.maps_dir().path_join("Relay Check 2026-12-05 2101 map.jpg")
		img.save_jpg(p1)
		ch["maps"] = [{"map": p1, "photo": "", "at": "2026-12-05 21:01:00", "grid": {"x": 0, "y": 0, "w": 0.1, "h": 0.1, "across": 10, "down": 7}}]
		var res := []
		link.sync_maps(func(a: int, b: int, e: String): res.append([a, b, e]))
		var t6 := Time.get_ticks_msec()
		while Time.get_ticks_msec() - t6 < 10000 and res.is_empty():
			await process_frame
		print("maps: first sync (sent, fetched, error): ", res)
		var remote_dir: String = link.char_dir() + "/Maps"
		print("maps: on the computer: ", FileAccess.file_exists(remote_dir + "/Relay Check 2026-12-05 2101 map.jpg"), ", list: ", FileAccess.get_file_as_string(remote_dir + "/maps.json").replace("\n", " "))
		# Another device's map, put there by hand; this device has never seen it.
		var other := Image.create(32, 32, false, Image.FORMAT_RGB8)
		other.fill(Color.MAROON)
		other.save_jpg(remote_dir + "/Tablet 2026-12-04 1800 map.jpg")
		var lst = JSON.parse_string(FileAccess.get_file_as_string(remote_dir + "/maps.json"))
		lst.append({"file": "Tablet 2026-12-04 1800 map.jpg", "at": "2026-12-04 18:00:00", "grid": {"across": 20, "down": 14}})
		var lf := FileAccess.open(remote_dir + "/maps.json", FileAccess.WRITE)
		lf.store_string(JSON.stringify(lst))
		lf.close()
		var synced := []
		desk.maps_synced.connect(func(n: int): synced.append(n))
		res.clear()
		link.sync_maps(func(a: int, b: int, e: String): res.append([a, b, e]))
		var t7 := Time.get_ticks_msec()
		while Time.get_ticks_msec() - t7 < 10000 and res.is_empty():
			await process_frame
		var p2 := MP.maps_dir().path_join("Tablet 2026-12-04 1800 map.jpg")
		print("maps: second sync: ", res, ", signal ", synced, ", fetched file same: ", FileAccess.get_file_as_bytes(p2) == FileAccess.get_file_as_bytes(remote_dir + "/Tablet 2026-12-04 1800 map.jpg"))
		print("maps: ch.maps now: ", ch.maps.map(func(r): return [str(r.map).get_file(), r.get("grid", {}).get("across")]))
		res.clear()
		link.sync_maps(func(a: int, b: int, e: String): res.append([a, b, e]))
		var t8 := Time.get_ticks_msec()
		while Time.get_ticks_msec() - t8 < 10000 and res.is_empty():
			await process_frame
		print("maps: third sync, nothing to do: ", res)
		# The photo for the agent: one file, replaced each time.
		var put := []
		link.put_file("map photo.jpg", PackedByteArray([1, 2, 3]), func(e: String): put.append(e))
		while put.size() < 1:
			await process_frame
		link.put_file("map photo.jpg", PackedByteArray([4, 5]), func(e: String): put.append(e))
		while put.size() < 2:
			await process_frame
		print("maps: photo replaced: ", put, " ", FileAccess.get_file_as_bytes(link.char_dir() + "/map photo.jpg") == PackedByteArray([4, 5]))
		DirAccess.remove_absolute(link.char_dir() + "/map photo.jpg")
		for f in [p1, p2]:
			DirAccess.remove_absolute(f)
		DirAccess.remove_absolute(MP.maps_dir())
		DirAccess.remove_absolute(MP.maps_dir().get_base_dir())
		for f in DirAccess.get_files_at(remote_dir):
			DirAccess.remove_absolute(remote_dir + "/" + f)
		DirAccess.remove_absolute(remote_dir)
	if args.size() > 2 and args[2] == "twice":
		var first: String = link._session
		link.stop()
		link.free()
		link = AgentLink.for_desk(desk, self)
		desk.messages.clear()
		await _ask(desk, link, "and again")
		print("first chat ", first, ", second ", link._session, ": ", "SAME (resumed)" if first == link._session and first != "" else "DIFFERENT")
	# The test character's folder (its agent's name and chats).
	var dir := ProjectSettings.globalize_path(load("res://core/agent_tools.gd").files_dir(ch))
	var da := DirAccess.open(dir)
	if da:
		da.include_hidden = true  # the app's dot files (core/agent_memory.gd)
		for f in da.get_files():
			DirAccess.remove_absolute(dir.path_join(f))
	DirAccess.remove_absolute(dir)
	for m in desk.messages:
		print("[", m.who, "] ", str(m.text).substr(0, 400))
	print("plan: ", desk.plan, "  usage: ", desk.usage_text())
	link.stop()
	if keep != "":
		var f := FileAccess.open(Prefs.PATH, FileAccess.WRITE)
		f.store_string(keep)
		f.close()
	else:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(Prefs.PATH))
	quit()

func _ask(desk, link, q: String) -> void:
	var t0 := Time.get_ticks_msec()
	link.prompt(q)
	var seen := ""
	while Time.get_ticks_msec() - t0 < 30000:
		await process_frame
		if str(desk.status_text) != seen:
			seen = str(desk.status_text)
			print("status: ", seen, "  (", Time.get_ticks_msec() - t0, " ms)")
		if not desk.busy and desk.messages.size() > 0 and link.state in ["ready", "failed"]:
			break
