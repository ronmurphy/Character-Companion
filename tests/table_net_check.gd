# Two devices on one computer: a host and a guest find each other, the host lets the guest in,
# the map and tokens go across, and the guest moves its own token (and not the host's).
# A player who isn't there has no token on the guest's map; monsters do; a device back gets its
# old token, named for the character it plays now. A frame changed at the table reaches the host.
# Then the host vanishes without a word and comes back: the guest says it lost the table, gets back
# in by itself (let in before), and the host says it's back. Run with CC_TABLE_CFG=<dir>/x.cfg.
# Always with CC_TABLE_PORTS=100 (its own ports: a real table on this laptop isn't found) and
# CC_TABLE_CFG=<dir>/{h,g}.cfg.
#   CC_TABLE_ID=aaaa godot --headless --path app -s res://tests/table_net_check.gd -- host /tmp/dir &
#   CC_TABLE_ID=bbbb godot --headless --path app -s res://tests/table_net_check.gd -- guest /tmp/dir
# The guest prints PASS/FAIL lines; the host stops by itself after 40 s or when the guest leaves.
extends SceneTree

const Net := preload("res://core/table_net.gd")
const MP := preload("res://core/map_photo.gd")
const Portraits := preload("res://core/portraits.gd")

# A portrait for a made-up character, in this run's own folder (never the app's).
func _portrait(dir: String, id: String, col: Color) -> void:
	Portraits.dir = dir
	var img := Image.create(300, 400, false, Image.FORMAT_RGB8)
	img.fill(col)
	Portraits.save_bytes(id, img.save_png_to_buffer())
var _fails := 0

func _initialize() -> void:
	_run.call_deferred()

func ok(what: String, good: bool, got = "") -> void:
	print(("PASS " if good else "FAIL ") + what + ("" if good else "  got: " + str(got)))
	if not good:
		_fails += 1

func _wait(cond: Callable, ms: int) -> bool:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < ms:
		if cond.call():
			return true
		await process_frame
	return cond.call()

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var dir: String = args[1]
	if OS.get_environment("CC_TABLE_PORTS") == "":
		print("FAIL set CC_TABLE_PORTS=100, so this test can't join a real table")
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(dir)
	var net = Net.get_net(self)
	if args[0] == "host":
		net.maps_dir = dir + "/host"  # a map the DM puts up lands here, not in Documents
		var img := Image.create(64, 48, false, Image.FORMAT_RGB8)
		img.fill(Color(0.4, 0.3, 0.2))
		img.save_jpg(dir + "/table-map.jpg")
		_portrait(dir + "/pics-host", "h1", Color.RED)
		# Tamsin's whole sheet (the DM's damage lands on it), with the test's map.
		var ch: Dictionary = JSON.parse_string(JSON.stringify(load("res://tests/test_char.gd").load_char()))
		ch.merge({"id": "h1", "display": {"frame": "hex"}, "identity": {"name": "Tamsin Vale"}}, true)
		ch["maps"] = [{"map": dir + "/table-map.jpg", "at": "2026-12-06 18:00:00",
			"grid": {"across": 8, "down": 6}, "tokens": [{"name": "Sela", "color": "#7a5cff", "c": 7, "r": 5, "owner": "zzzz"},
			{"name": "Goblin", "color": "#3a8a3a", "c": 6, "r": 5}, {"name": "Old Snag", "color": "#c04040", "c": 5, "r": 5, "owner": "bbbb"}]}]
		print("host: ", net.host(ch, func(): pass))
		net.share(ch.maps[0])
		for x in ch.maps[0].tokens:
			if x.get("me", false):
				x.c = 2  # off 5,4, where the guest goes: nobody stops on a taken square
				x.r = 1
		var t0 := Time.get_ticks_msec()
		var guest_moved := false
		var vanished := false
		var froze := false
		var said_back := false
		var saw_oval := false
		var restart := 0  # the guest's app restarts: 1 said so, 3 back in on a new connection
		var before_restart: Array = []
		while Time.get_ticks_msec() - t0 < 100000:
			await process_frame
			for w in ([] if vanished else net.waiting()):
				print("host: letting in ", w.char, " on ", w.device)
				net.let_in(w.id, true)
			var toks: Array = ch.maps[0].tokens
			if not guest_moved and toks.any(func(x): return x.get("owner", "") == "bbbb" and int(x.c) == 5 and int(x.r) == 4):
				guest_moved = true
				print("host: the guest's token moved to 5,4")
				ch.maps[0].grid["feet"] = 10  # and makes the squares 10 ft
				for x in toks:
					if x.get("me", false):
						x.c = 1  # the host moves its own: the guest should see it
				net.tokens_changed(ch.maps[0])
			if guest_moved and not froze and toks.any(func(x): return x.get("owner", "") == "bbbb" and int(x.c) == 6 and int(x.r) == 0):
				# The guest asks the host to go silent (Wi-Fi dead): nothing closed, nothing said.
				froze = true
				print("host: silent for 16 s")
				net.process_mode = Node.PROCESS_MODE_DISABLED
				await _wait(func(): return false, 16000)
				net.process_mode = Node.PROCESS_MODE_INHERIT
				print("host: talking again")
			if guest_moved and not vanished and toks.any(func(x): return x.get("owner", "") == "bbbb" and int(x.c) == 7 and int(x.r) == 0):
				# The guest asks the host to vanish: everything shut, no goodbye; back in 2 s.
				vanished = true
				print("host: vanishing")
				for id in net.peers.keys():
					net.peers[id].tcp.disconnect_from_host()
				net.peers.clear()
				net._server.stop()
				net._udp.close()
				net.role = ""
				await _wait(func(): return false, 2000)
				print("host: back: ", net.host(ch, func(): pass))
				net.shared_file = ""
				net.share(ch.maps[0])
			if not vanished and net.alert.get("kind", "") == "left":
				print("host: alert ", net.alert.text)
				net.dismiss()
			if vanished and not said_back and net.alert.get("kind", "") == "back":
				said_back = true
				print("host: alert ", net.alert.text)
			# The guest asks to be made DM (its token on 4,4), and to stop being it (on 4,5).
			if net.dm != "bbbb" and toks.any(func(x): return x.get("owner", "") == "bbbb" and int(x.c) == 4 and int(x.r) == 4):
				print("host: making the guest DM")
				net.make_dm("bbbb")
			if net.dm == "bbbb" and toks.any(func(x): return x.get("owner", "") == "bbbb" and int(x.c) == 4 and int(x.r) == 5):
				print("host: the DM is the host again; tokens ", JSON.stringify(toks))
				net.make_dm("aaaa")
			# Hit by the DM (the guest): Tamsin reacts once, with Hellish Rebuke.
			if net._hits.size() and not net.has_meta("reacted"):
				net.set_meta("reacted", true)
				print("host: hit by the DM: ", JSON.stringify(net.log_entry(str(net._hits.keys()[0]))))
				net.send_react({"hit": str(net._hits.keys()[0]), "name": "Hellish Rebuke", "effect": "rebuke", "who": "Tamsin Vale", "lines": ["→ Goblin 2 · DC 13 Dexterity save"], "dmg": 9, "type": "fire", "target_id": "g2x"})
			if net.sheets.has("bbbb") and not net.has_meta("said_sheet"):
				net.set_meta("said_sheet", true)
				print("host: got the guest's sheet: ", net.sheets.bbbb.get("identity", {}).get("name", ""))
			if toks.any(func(x): return x.get("owner", "") == "bbbb" and x.get("frame", "") == "oval") and not saw_oval:
				saw_oval = true
				print("host: the guest's frame is now oval")
			if restart == 0 and toks.any(func(x): return x.get("owner", "") == "bbbb" and int(x.c) == 0 and int(x.r) == 0):
				restart = 1
				before_restart = net.peers.keys()
				print("host: the guest's app restarts")
			if restart == 1 and net.peers.keys().any(func(id): return not (id in before_restart) and net.peers[id].state == "in"):
				restart = 3
				print("host: the guest is back after its restart")
			if vanished and net.peers.is_empty() and said_back and restart != 1:
				break
		print("host: tokens ", JSON.stringify(ch.maps[0].tokens))
		net.stop()
		quit()
		return
	# guest
	_portrait(dir + "/pics-guest", "g1", Color.BLUE)
	var gch := {"id": "g1", "display": {"frame": "shield"}, "identity": {"name": "Snag Bentnose"}, "maps": []}
	net.maps_dir = dir + "/guest"
	net.look(gch, func(): pass)
	ok("finds the table on the Wi-Fi", await _wait(func(): return net.found.size() > 0, 8000), net.found)
	if net.found.is_empty():
		quit(1)
		return
	var t: Dictionary = net.found.values()[0]
	ok("its name: the host's whole name (Gabe: \"Dungeon Master\" showed as \"Dungeon\")", t.name == "Tamsin Vale's table" and Net.table_name_of("Dungeon Master") == "Dungeon Master's table" and Net.table_name_of("  ") == "The host's table", t)
	net.join(t.ip, t.port)
	ok("let in", await _wait(func(): return net.status.begins_with("At "), 8000), net.status)
	ok("the map came", await _wait(func(): return gch.maps.size() == 1, 8000), gch.maps)
	if gch.maps.is_empty():
		quit(1)
		return
	var rec: Dictionary = gch.maps[0]
	ok("the picture saved", FileAccess.file_exists(rec.map), rec.map)
	var mine: Array = rec.tokens.filter(func(x): return x.get("me", false))
	ok("my token is there, marked mine", mine.size() == 1 and mine[0].name == "Snag Bentnose", rec.tokens)
	ok("no token for a player who isn't there", not rec.tokens.any(func(x): return x.name == "Sela"), rec.tokens)
	ok("a monster is there", rec.tokens.any(func(x): return x.name == "Goblin"), rec.tokens)
	ok("my old token, not a second one", rec.tokens.filter(func(x): return x.get("me", false)).size() == 1 and int(mine[0].c) == 5 and int(mine[0].r) == 5, rec.tokens)
	var theirs: Array = rec.tokens.filter(func(x): return not x.get("me", false) and x.name != "Goblin")
	ok("the host's own token, made by itself, not mine", theirs.size() == 1 and theirs[0].name == "Tamsin Vale" and not net.may_move(theirs[0], rec), rec.tokens)
	ok("my token in my frame", mine[0].get("frame", "") == "shield", mine)
	ok("the host's token in its frame", theirs.size() == 1 and theirs[0].get("frame", "") == "hex", theirs)
	ok("the portraits came", await _wait(func(): return net.pics.size() == 2, 8000), net.pics.keys())
	var ht = net.pic_texture("aaaa")
	ok("the host's portrait, small and red", ht != null and maxi(ht.get_width(), ht.get_height()) <= Net.PIC_SIDE and ht.get_image().get_pixel(10, 10).r > 0.8, ht)
	ok("players: two", await _wait(func(): return net.players().size() == 2, 8000), net.players())  # a message of its own: it can come after the portraits
	# Every device at the table keeps the others' faces, by name (core/faces.gd); not its own.
	if OS.get_environment("CC_FACES_DIR") != "":
		var fd := OS.get_environment("CC_FACES_DIR")
		ok("the host's face kept on this device", await _wait(func(): return FileAccess.file_exists(fd.path_join("Tamsin Vale.jpg")), 8000), DirAccess.get_files_at(fd))
		ok("the guest's kept on the host's", await _wait(func(): return FileAccess.file_exists(fd.path_join("../faces-host/Snag Bentnose.jpg")), 8000), DirAccess.get_files_at(fd.path_join("../faces-host")))
		ok("not my own", not FileAccess.file_exists(fd.path_join("Snag Bentnose.jpg")), DirAccess.get_files_at(fd))
	net.move_mine(net.shared_file, 5, 4)
	ok("the host's move comes back", await _wait(func(): return gch.maps[0].tokens.any(func(x): return x.name == "Tamsin Vale" and int(x.c) == 1), 8000), gch.maps[0].tokens)
	ok("the host's 10 ft squares came", int(gch.maps[0].grid.get("feet", 0)) == 10, gch.maps[0].grid)
	ok("my move kept", gch.maps[0].tokens.any(func(x): return x.get("me", false) and int(x.c) == 5 and int(x.r) == 4), gch.maps[0].tokens)
	gch.display.frame = "oval"
	ok("my new frame comes back from the host", await _wait(func(): return gch.maps[0].tokens.any(func(x): return x.get("me", false) and x.get("frame", "") == "oval"), 8000), gch.maps[0].tokens)
	var gob_id := str(gch.maps[0].tokens.filter(func(x): return x.name == "Goblin")[0].get("id", ""))
	ok("every token has an id to aim at", gob_id != "" and gch.maps[0].tokens.all(func(x): return str(x.get("id", "")) != ""), gch.maps[0].tokens)
	net.aim_mine(net.shared_file, gob_id)
	ok("my aim at the goblin comes back from the host", await _wait(func(): return gch.maps[0].tokens.any(func(x): return x.get("me", false) and str(x.get("target", "")) == gob_id), 8000), gch.maps[0].tokens)
	var my_id := str(gch.maps[0].tokens.filter(func(x): return x.get("me", false))[0].get("id", ""))
	net.show_aims("all")
	await _wait(func(): return false, 1200)
	ok("a player can't show everyone's arrows", net.aims_now() == "", net.aim_show)
	net.show_aims(my_id)
	ok("My target: shown on every screen (back from the host)", await _wait(func(): return net.aims_now() == my_id, 8000), net.aim_show)
	ok("for 5 seconds", await _wait(func(): return net.aims_now() == "", 8000), net.aim_show)
	# Report a problem (core/report.gd): to the host, saved in its reports folder, and a thank-you.
	var rep: String = load("res://core/report.gd").build("the goblin didn't lose HP", [gch])
	ok("a report has the note, the sheet and the log", rep.contains("the goblin didn't lose HP") and rep.contains("== Sheet: Snag Bentnose") and rep.contains("== The app's log"), rep.substr(0, 400))
	ok("Send to the host", net.send_report(rep, "Snag Bentnose"))
	ok("the host saved it, and says thank you", await _wait(func(): return str(net.alert.get("text", "")).contains("reached"), 8000), net.alert)
	var reps := Array(DirAccess.get_files_at(dir + "/reports"))
	ok("in the host's reports folder, named for the player", reps.size() == 1 and str(reps[0]).begins_with("CharacterCompanion-report-snag-bentnose-") and FileAccess.get_file_as_string(dir + "/reports/" + str(reps[0])) == rep, reps)
	# The host makes this guest the DM: it moves the goblin and the host's token, adds a monster,
	# then takes it off again.
	ok("not the DM yet: the goblin isn't mine to move", not net.is_dm() and not net.may_move(gch.maps[0].tokens.filter(func(x): return x.name == "Goblin")[0], gch.maps[0]))
	net.move_mine(net.shared_file, 4, 4)
	ok("made DM", await _wait(func(): return net.is_dm(), 8000), net.players())
	ok("the players list says who's DM", net.players().any(func(x): return x.name == "Snag Bentnose" and x.get("dm", false)), net.players())
	var gt: Array = gch.maps[0].tokens
	ok("as DM, the goblin is mine to move", net.may_move(gt.filter(func(x): return x.name == "Goblin")[0], gch.maps[0]))
	for x in gt:
		if x.name == "Goblin":
			x.c = 2
			x.r = 2
		elif x.name == "Tamsin Vale":
			x.c = 3
			x.r = 0
		elif x.get("me", false):
			x.c = 4
			x.r = 4
	gt.append({"name": "Goblin 2", "art": "goblin", "color": "#3a8a3a", "c": 3, "r": 3, "id": "g2x"})
	net.dm_tokens(net.shared_file, gt)
	var dm_done := func(): return gch.maps[0].tokens.any(func(x): return x.name == "Goblin" and int(x.c) == 2) and gch.maps[0].tokens.any(func(x): return x.name == "Tamsin Vale" and int(x.c) == 3) and gch.maps[0].tokens.any(func(x): return x.get("id", "") == "g2x" and x.get("art", "") == "goblin")
	ok("the DM's moves and new goblin come back from the host", await _wait(dm_done, 8000), gch.maps[0].tokens)
	gt = gch.maps[0].tokens
	var kh_id := str(gt.filter(func(x): return x.name == "Tamsin Vale")[0].get("id", ""))
	for x in gt:
		if x.get("id", "") == "g2x":
			x["target"] = kh_id
	net.dm_tokens(net.shared_file, gt)
	ok("the DM's goblin aims at the host's token, for everyone", await _wait(func(): return gch.maps[0].tokens.any(func(x): return x.get("id", "") == "g2x" and str(x.get("target", "")) == kh_id), 8000), gch.maps[0].tokens)
	net.show_aims("all")
	ok("the DM's All targets: on every screen, and it stays", await _wait(func(): return net.aims_now() == "all", 8000) and not await _wait(func(): return net.aims_now() != "all", 6000), net.aim_show)
	net.show_aims("")
	ok("the DM hides them again", await _wait(func(): return net.aims_now() == "", 8000), net.aim_show)
	gt = gch.maps[0].tokens
	for x in gt:
		x["target"] = ""
	net.dm_tokens(net.shared_file, gt)
	ok("the DM's cleared targets (End, since the UI audit #8) reach everyone", await _wait(func(): return gch.maps[0].tokens.all(func(x): return str(x.get("target", "")) == ""), 8000), gch.maps[0].tokens.map(func(x): return x.get("target", "")))
	gt = gch.maps[0].tokens
	var top_id := str(gt[0].id)
	var first: Dictionary = gt[0]
	gt.remove_at(0)
	gt.append(first)  # the DM raises the bottom token to the top
	net.dm_tokens(net.shared_file, gt)
	ok("the DM's layers come back from the host", await _wait(func(): return str(gch.maps[0].tokens[-1].get("id", "")) == top_id, 8000), gch.maps[0].tokens.map(func(x): return x.get("id", "")))
	gt = gch.maps[0].tokens
	gt.assign(gt.filter(func(x): return x.get("id", "") != "g2x"))
	net.dm_tokens(net.shared_file, gt)
	ok("the DM removes it", await _wait(func(): return not gch.maps[0].tokens.any(func(x): return x.get("id", "") == "g2x"), 8000), gch.maps[0].tokens)
	ok("as DM, the host's sheet came (to the DM only)", await _wait(func(): return str(net.sheet_for("aaaa").get("identity", {}).get("name", "")) == "Tamsin Vale", 8000), net.sheets.keys())
	ok("its maps stay behind", not net.sheet_for("aaaa").has("maps"))
	# Send damage (the user, 2026-12-07): the DM's hit goes onto the host's sheet; the history says
	# what was taken; the player's reaction comes to the DM; the DM's Undo gives it all back.
	var reacts := []
	net.react_came.connect(func(r): reacts.append(r))
	var hid: String = net.send_hit("aaaa", {"from": "Goblin 2", "from_id": "g2x", "art": "goblin", "to": "Tamsin Vale", "attack": "Scimitar", "dmg": 4, "type": "slashing", "roll": 15, "ac": 13})
	ok("Send: taken on the host's sheet, in the history", await _wait(func(): return int(net.log_entry(hid).get("taken", -1)) == 4 and net.log_entry(hid).has("hp"), 8000), net.log_entry(hid))
	ok("the player's reaction reaches the DM", await _wait(func(): return reacts.size() == 1 and str(reacts[0].get("name", "")) == "Hellish Rebuke", 8000), reacts)
	ok("and goes in the history", str(net.log_entry(hid + ":r").get("name", "")) == "Hellish Rebuke", net.combat_log)
	var hp_after := int(net.log_entry(hid).hp)
	net.fix_hit(hid, -1, "Undo")
	ok("the DM's Undo: all 4 back, the history says undone", await _wait(func(): return net.log_entry(hid).get("undone", false) == true and int(net.log_entry(hid).get("hp", 0)) == hp_after + 4, 8000), net.log_entry(hid))
	# Down at 0 HP (the user, 2026-12-07): a hit that drops the host's character; one more while it's
	# down is a failed death save, on its sheet and in the history; the DM's Undo takes the fail back.
	var PlayD = load("res://core/play.gd")
	var hp_full := hp_after + 4
	var h1: String = net.send_hit("aaaa", {"from": "Goblin 2", "from_id": "g2x", "art": "goblin", "to": "Tamsin Vale", "attack": "Scimitar", "dmg": hp_full, "type": "", "roll": 15, "ac": 13})
	ok("Down: the history says down", await _wait(func(): return net.log_entry(h1).get("down", false) == true and int(net.log_entry(h1).get("hp", -1)) == 0, 8000), net.log_entry(h1))
	var h2: String = net.send_hit("aaaa", {"from": "Goblin 2", "from_id": "g2x", "art": "goblin", "to": "Tamsin Vale", "attack": "Scimitar", "dmg": 1, "type": "", "roll": 15, "ac": 13})
	ok("Down: a hit while down is a failed death save, in the history", await _wait(func(): return int(net.log_entry(h2).get("fails", 0)) == 1, 8000), net.log_entry(h2))
	ok("Down: and on the sheet the DM has", await _wait(func(): return PlayD.death_state(net.sheet_for("aaaa")) == "down" and int(PlayD.death_saves(net.sheet_for("aaaa")).fail) == 1, 8000), net.sheet_for("aaaa").get("state", {}))
	net.fix_hit(h2, -1, "Undo")
	ok("Down: the DM's Undo takes the fail back", await _wait(func(): return int(PlayD.death_saves(net.sheet_for("aaaa")).fail) == 0 and net.log_entry(h2).get("undone", false) == true, 8000), net.sheet_for("aaaa").get("state", {}))
	net.fix_hit(h1, -1, "Undo")
	ok("Down: Undo of the first hit: up again", await _wait(func(): return PlayD.death_state(net.sheet_for("aaaa")) == "" and int(net.log_entry(h1).get("hp", 0)) == hp_full, 8000), net.log_entry(h1))
	# Healing another player (2026-12-08, the Bonus action list: Healing Light, a potion given): it
	# lands on the host's sheet; the history says how much and the HP now.
	var h4: String = net.send_hit("aaaa", {"from": "Goblin 2", "from_id": "g2x", "art": "goblin", "to": "Tamsin Vale", "attack": "Scimitar", "dmg": 6, "type": "", "roll": 15, "ac": 13})
	ok("Heal: hurt first", await _wait(func(): return int(net.log_entry(h4).get("hp", -1)) == hp_full - 6, 8000), net.log_entry(h4))
	var gid: String = net.send_heal("aaaa", {"from": "Snag", "to": "Tamsin Vale", "what": "Potion of Healing", "n": 5})
	ok("Heal: the potion reaches the host's sheet, in the history", await _wait(func(): return int(net.log_entry(gid).get("got", -1)) == 5 and int(net.log_entry(gid).get("hp", -1)) == hp_full - 1, 8000), net.log_entry(gid))
	ok("Heal: and on the sheet the DM has", await _wait(func(): return int(load("res://core/engine.gd").compute(net.sheet_for("aaaa")).hitPoints.current) == hp_full - 1, 8000), net.sheet_for("aaaa").get("state", {}))
	var gid2: String = net.send_heal("aaaa", {"from": "Snag", "to": "Tamsin Vale", "what": "Healing Light", "n": 1})
	ok("Heal: a second one, back where he was", await _wait(func(): return int(net.log_entry(gid2).get("got", -1)) == 1 and int(net.log_entry(gid2).get("hp", -1)) == hp_full, 8000), net.log_entry(gid2))
	# The DM's Undo on a heal (the user, 2026-12-08): the hit points go again, on the host's sheet.
	net.fix_heal(gid2)
	ok("Heal: the DM's Undo takes it back on the host's sheet", await _wait(func(): return net.log_entry(gid2).get("undone", false) == true and int(net.log_entry(gid2).get("hp", -1)) == hp_full - 1, 8000), net.log_entry(gid2))
	var gid3: String = net.send_heal("aaaa", {"from": "Snag", "to": "Tamsin Vale", "what": "Healing Light", "n": 1})
	ok("Heal: healed again, back where he was", await _wait(func(): return int(net.log_entry(gid3).get("hp", -1)) == hp_full, 8000), net.log_entry(gid3))
	# The DM's Undo of a heal that got him up from 0 HP: down again, with the death saves he had
	# then (the user, 2026-12-08).
	var h5: String = net.send_hit("aaaa", {"from": "Goblin 2", "from_id": "g2x", "art": "goblin", "to": "Tamsin Vale", "attack": "Scimitar", "dmg": hp_full, "type": "", "roll": 15, "ac": 13})
	ok("Heal from 0: down first", await _wait(func(): return net.log_entry(h5).get("down", false) == true, 8000), net.log_entry(h5))
	var h6: String = net.send_hit("aaaa", {"from": "Goblin 2", "from_id": "g2x", "art": "goblin", "to": "Tamsin Vale", "attack": "Scimitar", "dmg": 1, "type": "", "roll": 15, "ac": 13})
	ok("Heal from 0: a failed death save", await _wait(func(): return int(net.log_entry(h6).get("fails", 0)) == 1, 8000), net.log_entry(h6))
	var gid4: String = net.send_heal("aaaa", {"from": "Snag", "to": "Tamsin Vale", "what": "Healing Word", "n": 3})
	ok("Heal from 0: up again, the line keeps his saves", await _wait(func(): var sv = net.log_entry(gid4).get("saves"); return sv is Array and sv.size() == 2 and int(sv[1]) == 1 and PlayD.death_state(net.sheet_for("aaaa")) == "", 8000), net.log_entry(gid4))
	net.fix_heal(gid4)
	ok("Heal from 0: the DM's Undo: down again, the failed save back", await _wait(func(): return PlayD.death_state(net.sheet_for("aaaa")) == "down" and int(PlayD.death_saves(net.sheet_for("aaaa")).fail) == 1, 8000), net.sheet_for("aaaa").get("state", {}))
	# Stabilize / Spare the Dying from another player (core/table_net.gd send_stable, 2026-12-15):
	# Stable on their device, the failed save cleared, still at 0 HP; in the history.
	net.send_stable("aaaa", "Snag", "Medicine 14 vs DC 10")
	ok("Stabilize: the downed player is Stable", await _wait(func(): return PlayD.death_state(net.sheet_for("aaaa")) == "stable" and int(PlayD.death_saves(net.sheet_for("aaaa")).fail) == 0, 8000), net.sheet_for("aaaa").get("state", {}))
	ok("Stabilize: in the history", await _wait(func(): return net.combat_log.any(func(x): return str(x.get("text", "")) == "Snag stabilized Tamsin Vale (Medicine 14 vs DC 10)."), 8000))
	# The DM's Undo (core/table_net.gd fix_stable): down again, with the death saves he had.
	var stl: Array = net.combat_log.filter(func(x): return x.get("stab", false) == true)
	var st_id: String = str(stl[-1].get("id", "")) if stl.size() else ""
	ok("Stabilize: the line keeps his saves (0 successes, 1 fail)", stl.size() and stl[-1].get("was") is Array and int(stl[-1].was[0]) == 0 and int(stl[-1].was[1]) == 1, stl)
	net.fix_stable(st_id)
	ok("Stabilize: the DM's Undo: down again, the failed save back", await _wait(func(): return PlayD.death_state(net.sheet_for("aaaa")) == "down" and int(PlayD.death_saves(net.sheet_for("aaaa")).fail) == 1 and net.log_entry(st_id).get("undone", false) == true, 8000), net.sheet_for("aaaa").get("state", {}))
	net.fix_stable(st_id)
	ok("Stabilize: a second Undo does nothing", await _wait(func(): return int(PlayD.death_saves(net.sheet_for("aaaa")).fail) == 1, 1500))
	# Stable (A), hurt while stable (down again), stable again (B): the DM's Undo of A changes
	# nothing; only B, the latest, can be undone (Codex's review, 2026-12-15).
	net.send_stable("aaaa", "Snag", "Medicine 15 vs DC 10")
	ok("Stabilize A: stable", await _wait(func(): return PlayD.death_state(net.sheet_for("aaaa")) == "stable", 8000))
	var st_a: String = net.last_stab("aaaa")
	var h7: String = net.send_hit("aaaa", {"from": "Goblin 2", "from_id": "g2x", "art": "goblin", "to": "Tamsin Vale", "attack": "Scimitar", "dmg": 1, "type": "", "roll": 15, "ac": 13})
	ok("Stabilize A: hurt while stable, down again", await _wait(func(): return PlayD.death_state(net.sheet_for("aaaa")) == "down", 8000), net.log_entry(h7))
	net.send_stable("aaaa", "Snag", "Spare the Dying")
	ok("Stabilize B: stable again", await _wait(func(): return PlayD.death_state(net.sheet_for("aaaa")) == "stable" and net.last_stab("aaaa") != st_a, 8000))
	ok("Stabilize: the DM's Undo is on B only", net.last_stab("aaaa") != st_a and net.last_stab("aaaa") != "")
	net.fix_stable(st_a)
	net._route("aaaa", {"t": "stable_fix", "id": st_a})  # past the DM's own guard: the player's device refuses it too
	await create_timer(2.0).timeout
	ok("Stabilize: undoing A leaves B (still stable)", PlayD.death_state(net.sheet_for("aaaa")) == "stable" and not net.log_entry(st_a).get("undone", false), net.sheet_for("aaaa").get("state", {}))
	var gid5: String = net.send_heal("aaaa", {"from": "Snag", "to": "Tamsin Vale", "what": "Cure Wounds", "n": hp_full})
	ok("Heal from 0: healed to full again", await _wait(func(): return int(net.log_entry(gid5).get("hp", -1)) == hp_full, 8000), net.log_entry(gid5))
	# Spare the Dying on someone who isn't down (outside a fight it lists every player in reach):
	# the caster's device is told.
	net.send_stable("aaaa", "Snag", "Spare the Dying")
	ok("Stabilize: one who isn't down says so", await _wait(func(): return str(net.alert.get("text", "")) == "Tamsin Vale isn't down: nothing to stabilize.", 8000), net.alert)
	# The DM's switch for potions (the table's rules): it goes to the host and back to everyone.
	net.set_house("potion", "action")
	net.house = {}
	ok("Table rules: the DM's potion switch comes back from the host", await _wait(func(): return net.house_rule("potion") == "action", 8000), net.house)
	net.set_house("potion", "bonus")
	net.house = {}
	ok("Table rules: and back to the bonus action", await _wait(func(): return net.house.get("potion", "") == "bonus", 8000), net.house)
	# The DM's rules edition for the table: back from the host, and every sheet on this device plays it.
	net.set_house("rules", "2024")
	net.house = {}
	ok("Table rules: the DM's 2024 for everyone comes back from the host", await _wait(func(): return net.house.get("rules", "") == "2024" and load("res://core/edition.gd").lock == "2024", 8000), net.house)
	net.set_house("rules", "own")
	ok("Table rules: each sheet its own again", await _wait(func(): return net.house.get("rules", "") == "own" and load("res://core/edition.gd").lock == "", 8000), net.house)

	# The fight (the user, 2026-12-07): the DM starts it, the players roll, the turns go round;
	# a condition the DM puts on the host's character goes on its sheet and wears off by itself.
	var PlayF = load("res://core/play.gd")
	net.fight_op({"op": "start"})
	ok("Fight: everyone on the map is in it", await _wait(func(): return net.in_fight() and net.fight.list.size() >= 3, 8000), net.fight)
	ok("Fight: my entry waits for my roll", net.my_entry().get("init", 0) == null, net.my_entry())
	net.fight_op({"op": "init", "id": str(net.my_entry().id), "total": 25, "d": 20})
	var kh_e := func(): return net.fight.list.filter(func(x): return str(x.get("dev", "")) == "aaaa")
	ok("Fight: my roll is in, first in the order", await _wait(func(): return net.fight.list.size() > 0 and str(net.fight.list[0].get("dev", "")) == "bbbb", 8000), net.fight.list)
	var kid := str(kh_e.call()[0].id)
	net.fight_op({"op": "init", "id": kid, "total": 1})
	ok("Fight: the DM types the host's initiative", await _wait(func(): return kh_e.call()[0].get("init") != null, 8000), net.fight.list)
	net.fight_op({"op": "next"})
	ok("Fight: Begin: round 1, my turn", await _wait(func(): return int(net.fight.round) == 1 and net.is_my_turn(), 8000), [net.fight.round, net.fight.cur])
	ok("Fight: my turn strip counts", net.my_turn().get("attacks", -1) == 0)
	# "Who are you attacking?" with no map on screen (ui/target_pick.gd): the target goes through the host.
	var foe: Array = net.table_tokens().filter(func(x): return str(x.get("owner", "")) == "" and not x.get("me", false))
	ok("Target: a monster to aim at", foe.size() > 0, net.table_tokens())
	if foe.size():
		net.aim_my_token(str(foe[0].id))
		ok("Target: set on my own copy at once (an attack in the same frame is sent with it)", str(net.my_target().get("id", "")) == str(foe[0].id), net.my_target())
		ok("the guest knows the host's id (conditions it passes on are let in)", net.host_device != "" and net.host_device != net.device_id(), net.host_device)
		ok("Target: my token aims at it, back from the host", await _wait(func(): return net.table_tokens().any(func(x): return str(x.get("owner", "")) == "bbbb" and str(x.get("target", "")) == str(foe[0].id)), 8000), net.table_tokens())
		ok("Target: my_target() finds it, for sending my damage to the DM", str(net.my_target().get("id", "")) == str(foe[0].id), net.my_target())
		# Out of reach, the attack asks again (ui/sheet.gd _aim_first): my token is found on the table's
		# copy, and the reach is measured between the two tokens.
		var TP = load("res://ui/target_pick.gd")
		var tt: Dictionary = TP.table_toks(self)
		ok("Reach: my token found among the table's tokens", tt.mine >= 0 and str(tt.toks[tt.mine].get("owner", "")) == "bbbb", tt)
		if tt.mine >= 0:
			var far: int = TP.gap(tt.toks[tt.mine], net.table_token(str(foe[0].id)))
			var sq: int = net.grid_feet()  # (10: the host made them so)
			ok("Reach: measured as the picker does; a bow reaches; a missing token never holds an attack back",
				[TP.can_reach(self, str(foe[0].id), 5), TP.can_reach(self, str(foe[0].id), sq * (far + 1)), TP.can_reach(self, "nobody", 5)] == [far <= 1, true, true], [far, tt.toks[tt.mine]])
			# The picker for a sword (5 ft): the target out of reach gets its red row (the user's pick B,
			# 2026-12-09) with Move first and Attack anyway; a bow's long range reaches it: no red row.
			for c in [[5, far > 1], [sq * (far + 1), false]]:
				var tpk = TP.new()
				var made: bool = tpk.setup(self, {}, "Mace", c[0], c[0])
				root.add_child(tpk)
				await process_frame
				var outs: Array = tpk.find_children("*", "PanelContainer", true, false).filter(func(n): return n.has_meta("out_of_reach"))
				var labels: Array = tpk.find_children("*", "Label", true, false).map(func(n): return n.text)
				ok("Picker at %d ft: %s" % [c[0], "the red row, Move first, Attack anyway" if c[1] else "no red row"],
					made and outs.size() == (1 if c[1] else 0) and (not c[1] or ("Move first" in labels and "Attack anyway" in labels and "out of reach" in labels)), [far, labels])
				if c[1] and outs.size():
					# A 360-wide phone: the card is 336 wide, 304 inside its padding.
					var wmin: float = outs[0].get_combined_minimum_size().x
					ok("Picker: the red row fits a 360-wide phone (%d of 304)" % int(wmin), wmin <= 304.0, wmin)
				tpk.queue_free()
				await process_frame
		var came := []
		net.attack_came.connect(func(r): came.append(r))
		net.send_attack({"who": "Snag", "attack": "Greataxe", "to": str(foe[0].name), "to_id": str(foe[0].id), "dmg": 9, "type": "slashing", "roll": 17})
		ok("Attack: a player's hit reaches the DM (here: this device)", came.size() == 1 and int(came[0].dmg) == 9, came)
		# It lands at once, with no map on screen (the user, 2026-12-07: the bandit's bar waited for the DM).
		ok("Attack: the damage is on the monster at once (no map on screen)", int(net.table_token(str(foe[0].id)).get("hp", 999)) < int(net.table_token(str(foe[0].id)).get("hp_max", 0)), net.table_token(str(foe[0].id)))
		ok("Attack: the history has the hit", net.combat_log.any(func(x): return str(x.get("k", "")) == "hit" and str(x.get("from", "")).contains("Greataxe")), net.combat_log)
		# A heal for a creature on the map (an NPC, a familiar; the user, 2026-12-08): the DM's device
		# heals its token, and the DM's Undo takes it back.
		var ftk := func() -> Dictionary: return net.table_token(str(foe[0].id))
		var fhp := int(ftk.call().get("hp", 0))
		var fto := mini(fhp + 2, int(ftk.call().get("hp_max", 1)))
		var fid: String = net.send_heal_token(str(foe[0].id), {"from": "Snag", "to": str(foe[0].name), "what": "Potion of Healing", "n": 2})
		ok("Heal a creature: its token gets the HP, the history says how much", await _wait(func(): return int(ftk.call().get("hp", 0)) == fto and int(net.log_entry(fid).get("got", -1)) == fto - fhp, 8000), [ftk.call(), net.log_entry(fid)])
		net.fix_heal(fid)
		ok("Heal a creature: the DM's Undo takes it back", await _wait(func(): return int(ftk.call().get("hp", -1)) == fhp and net.log_entry(fid).get("undone", false) == true, 8000), [ftk.call(), net.log_entry(fid)])
	net.fight_op({"op": "cond", "id": kid, "n": "Prone", "on": true, "left": 1})
	ok("Fight: the DM's Prone reaches the host's sheet", await _wait(func(): return PlayF.has_condition(net.sheet_for("aaaa"), "Prone") and kh_e.call()[0].conds.size() == 1, 10000), [kh_e.call()[0].conds])
	for k in 6:
		if not PlayF.has_condition(net.sheet_for("aaaa"), "Prone"):
			break
		var was := str(net.fight.cur)
		net.fight_op({"op": "next"})
		await _wait(func(): return str(net.fight.cur) != was, 4000)
	ok("Fight: Prone wears off after the host's turn, sheet too", await _wait(func(): return not PlayF.has_condition(net.sheet_for("aaaa"), "Prone") and kh_e.call()[0].conds.is_empty(), 10000), [kh_e.call()[0].conds, net.fight.round])
	ok("Fight: the history tells it", net.combat_log.any(func(x): return str(x.get("text", "")).contains("Prone wore off")), net.combat_log.map(func(x): return x.get("text", "")))
	# A spell on another player (data/in_app.json "buff"; 2026-12-13): Bless sent to the host's
	# character goes on its sheet; the caster's concentration ending takes it off.
	var buffed := func(): return (net.sheet_for("aaaa").get("state", {}).get("itemsOn", []) as Array).any(func(r): return r is Dictionary and str(r.get("name", "")) == "Bless" and str(r.get("by", "")) == "Snag")
	net.send_buff("aaaa", {"name": "Bless", "level": 1, "by": "Snag", "conc": "Bless", "rounds": 10, "fight": str(net.fight.get("id", "")), "round": int(net.fight.get("round", 0))})
	ok("Buff: Bless reaches the host's sheet", await _wait(buffed, 8000), net.sheet_for("aaaa").get("state", {}).get("itemsOn"))
	net._route("aaaa", {"t": "buff_end", "spell": "Bless"})
	ok("Buff: the caster's concentration ends: gone from their sheet", await _wait(func(): return not buffed.call(), 8000), net.sheet_for("aaaa").get("state", {}).get("itemsOn"))
	# A condition on a failed save (data/in_app.json "save_cond"; 2026-12-13): Hold Person at a monster,
	# DC 30 (it fails): Paralyzed on its fight entry; its caster's concentration ending takes it off.
	if foe.size():
		var fid := str(foe[0].id)
		var para := func(): return (load("res://core/fight.gd").entry(net.fight, fid).get("conds", []) as Array).any(func(c): return str(c.n) == "Paralyzed")
		net._attack_ui({"id": "hp1", "who": "Snag", "attack": "Hold Person", "to": str(foe[0].name), "to_id": fid, "dmg": 0, "type": "", "save": true,
			"save_ab": "wis", "dc": 30, "half": false, "cond": ["Paralyzed"], "conc": true, "dev": net.device_id()})
		ok("Hold Person: the monster fails, Paralyzed in the fight", await _wait(para, 8000), load("res://core/fight.gd").entry(net.fight, fid))
		net.fight_op({"op": "spell_end", "spell": "Hold Person"})
		ok("Hold Person: concentration ends, Paralyzed comes off", await _wait(func(): return not para.call(), 8000), load("res://core/fight.gd").entry(net.fight, fid))
		# Immune to it (its stat block says so): nothing put on.
		var art_was := str(net.table_token(fid).get("art", ""))
		net.table_token(fid)["art"] = "ghoul"  # immune to Charmed
		net._attack_ui({"id": "hp2", "who": "Snag", "attack": "Charm Person", "to": "Ghoul", "to_id": fid, "dmg": 0, "type": "", "save": true,
			"save_ab": "wis", "dc": 30, "half": false, "cond": ["Charmed"], "conc": false, "dev": net.device_id()})
		await _wait(func(): return false, 600)
		ok("Charm Person at a ghoul (immune): not charmed", not (load("res://core/fight.gd").entry(net.fight, fid).get("conds", []) as Array).any(func(c): return str(c.n) == "Charmed"),
			load("res://core/fight.gd").entry(net.fight, fid))
		net.table_token(fid)["art"] = art_was
	# The DM's Undo after Next, and Make it their turn (Gabe at the game, 2026-12-11).
	var was_cur := str(net.fight.cur)
	var was_round := int(net.fight.round)
	net.fight_op({"op": "next"})
	await _wait(func(): return str(net.fight.cur) != was_cur, 4000)
	ok("Undo: the bar can take it back (undo_n)", int(net.fight.get("undo_n", 0)) >= 1, net.fight.get("undo_n"))
	net.fight_op({"op": "undo_next"})
	ok("Undo: the turn and the round back as they were", await _wait(func(): return str(net.fight.cur) == was_cur and int(net.fight.round) == was_round, 8000), [net.fight.cur, net.fight.round])
	ok("Undo: the history says so", await _wait(func(): return net.combat_log.any(func(x): return str(x.get("text", "")).begins_with("The DM took back the turn change")), 4000))
	var other := kid if was_cur != kid else str(net.my_entry().id)
	net.fight_op({"op": "set_turn", "id": other})
	ok("Make it their turn: it's theirs", await _wait(func(): return str(net.fight.cur) == other, 8000), net.fight.cur)
	net.fight_op({"op": "undo_next"})
	ok("Make it their turn, undone: back", await _wait(func(): return str(net.fight.cur) == was_cur, 8000), net.fight.cur)
	# Down in a fight: the host's device tells the fight its death saves, so every player sees them.
	var h3: String = net.send_hit("aaaa", {"from": "Goblin 2", "from_id": "g2x", "art": "goblin", "to": "Tamsin Vale", "attack": "Scimitar", "dmg": hp_full, "type": "", "roll": 15, "ac": 13})
	ok("Fight: the host's character down: its death saves are in the fight, for everyone", await _wait(func(): return str(kh_e.call()[0].get("ds", {}).get("state", "")) == "down", 8000), kh_e.call()[0])
	net.fix_hit(h3, -1, "Undo")
	ok("Fight: up again: the death saves leave the fight", await _wait(func(): return not kh_e.call()[0].has("ds"), 8000), kh_e.call()[0])
	net.fight_op({"op": "end"})
	ok("Fight: the DM ends it", await _wait(func(): return not net.in_fight(), 8000), net.fight)

	ok("the players' tokens stay", gch.maps[0].tokens.filter(func(x): return x.has("owner")).size() == 2, gch.maps[0].tokens)
	# The DM puts up a map of their own, an ogre already on it: the table moves to it.
	var own_pic: String = gch.maps[0].map.get_base_dir().path_join("dm-own.jpg")
	DirAccess.copy_absolute(gch.maps[0].map, own_pic)
	gch.maps.append({"map": own_pic, "at": "2026-12-07 10:00:00", "grid": {"across": 10, "down": 8, "feet": 5},
		"tokens": [{"name": "Ogre", "art": "ogre", "color": "#8a3a3a", "c": 6, "r": 6, "id": "og1"}]})
	ok("the DM sends a map", net.dm_share(gch.maps[-1]))
	var moved := func(): return net.shared_file == "table-dm-own.jpg" and gch.maps[0].has("table") and MP.map_file(gch.maps[0]) == "table-dm-own.jpg"
	ok("the table moves to the DM's map", await _wait(moved, 10000), [net.shared_file, gch.maps.map(func(r): return MP.map_file(r))])
	ok("the ogre came with it, and both players' tokens", gch.maps[0].tokens.any(func(x): return x.get("id", "") == "og1") and gch.maps[0].tokens.filter(func(x): return x.has("owner") or x.get("me", false)).size() == 2, gch.maps[0].tokens)
	ok("the DM's own map is kept as it was", gch.maps.any(func(r): return str(r.get("map", "")) == own_pic and not r.has("table")), gch.maps.size())
	net.move_mine(net.shared_file, 4, 5)
	ok("not DM any more", await _wait(func(): return not net.is_dm(), 8000), net.players())
	net.move_mine(net.shared_file, 3, 1)  # the host's own token is on 5,4 of this map
	await _wait(func(): return gch.maps[0].tokens.any(func(x): return x.get("me", false) and int(x.c) == 3 and int(x.r) == 1), 8000)
	# Screen off: the app says "away" as it pauses; on waking, a fresh connection, straight in.
	net._notification(NOTIFICATION_APPLICATION_PAUSED)
	ok("asleep: the table shows me away", await _wait(func(): return net.players().any(func(x): return x.name == "Snag Bentnose" and x.get("away", false)), 8000), net.players())
	await _wait(func(): return false, 6000)
	net._paused_at = Time.get_ticks_msec() - 60000  # an hour asleep, as far as it knows
	net._notification(NOTIFICATION_APPLICATION_RESUMED)
	ok("awake: back in, not away", await _wait(func(): return net.status.begins_with("At ") and net._retry.is_empty() and net.players().any(func(x): return x.name == "Snag Bentnose" and not x.get("away", false)), 10000), [net.status, net.players()])
	ok("my token where it was", gch.maps[0].tokens.any(func(x): return x.get("me", false) and int(x.c) == 3 and int(x.r) == 1), gch.maps[0].tokens)
	net.move_mine(net.shared_file, 6, 0)  # the host: go silent now
	ok("a silent host: a message says so", await _wait(func(): return net.alert.get("kind", "") == "lost", 20000), net.alert)
	ok("a silent host comes back: back in by itself", await _wait(func(): return net.status.begins_with("At ") and net.alert.get("kind", "") == "back", 25000), [net.status, net.alert])
	net.move_mine(net.shared_file, 7, 0)  # the host: vanish now
	ok("the host's gone: a message says so", await _wait(func(): return net.alert.get("kind", "") == "lost", 20000), net.alert)
	print("guest: alert ", net.alert.get("text", ""))
	ok("back in by itself, no Let in", await _wait(func(): return net.status.begins_with("At ") and net.alert.get("kind", "") == "back", 25000), [net.status, net.alert])
	print("guest: alert ", net.alert.get("text", ""))
	ok("the maps still mine (the table's two, and the DM's own)", gch.maps.size() == 3 and FileAccess.file_exists(gch.maps[0].map), gch.maps)
	# The app restarts mid-game (the gauntlet, 2026-12-15: Join had to be tapped again): the seat
	# was kept, and the fresh start goes back to it by itself, with no Join and no Let in.
	ok("the seat is kept while at the table", str(Net.seat_for(gch).get("table", "")) == "Tamsin Vale's table", Net.seat_for(gch))
	net.move_mine(net.shared_file, 0, 0)  # the host: the app restarts now
	await _wait(func(): return false, 1500)
	net._tcp.disconnect_from_host()  # the app ended: no goodbye
	net._tcp = null
	root.remove_child(net)
	net.free()
	var again := {"id": "g1", "display": {"frame": "oval"}, "identity": {"name": "Snag Bentnose"}, "maps": gch.maps}  # read from the device again
	net = Net.get_net(self)
	net.maps_dir = dir + "/guest"
	ok("restarted: going back to the table by itself", net.rejoin(again, func(): pass) and net.role == "guest" and str(net.status).begins_with("Getting back to"), [net.role, net.status])
	ok("restarted: back in, no Join, no Let in", await _wait(func(): return net.status.begins_with("At "), 15000), net.status)
	ok("restarted: it says so", str(net.alert.get("text", "")).begins_with("Back at"), net.alert)
	net.stop()
	ok("left by choice: the seat is forgotten (no going back by itself)", Net.seat_for(again).is_empty(), Net.seat_for(again))
	await _wait(func(): return false, 500)
	print("%d failed" % _fails)
	quit(1 if _fails else 0)
