# Handouts (core/handouts.gd): a letter or a picture the DM shows the players.
#   unit: the picture made smaller and turned as the camera held it; what may come off the wire; the
#     files (one per copy, gone with it); the lists; who may show one
#   home: the DM's drawer with no table: making a letter and a picture ready, changing and deleting them
#   host + guest, two devices on one computer (as tests/notes_check.gd): the DM is the host.
#     A letter opens on the player's parchment, a picture over their screen, a small card in a fight;
#     the DM's row counts who opened it; shown twice to someone away, only the last one waits.
#   godot --headless --path app -s res://tests/handouts_check.gd -- unit DIR   (and home)
#   CC_TABLE_PORTS=… CC_TABLE_CFG=… CC_TABLE_ID=aaaa CC_HANDOUTS_DIR=… … -- host DIR   (and guest, bbbb)
extends SceneTree

const Net := preload("res://core/table_net.gd")
const Handouts := preload("res://core/handouts.gd")
const Note := preload("res://ui/familiar_note.gd")
const View := preload("res://ui/handout_view.gd")
const Edit := preload("res://ui/handout_edit.gd")
const List := preload("res://ui/handout_list.gd")
const Back := preload("res://ui/back_rule.gd")
const Themes := preload("res://ui/themes.gd")

var _fails := 0

func _initialize() -> void:
	_run.call_deferred()

func ok(what: String, good: bool, got = "") -> void:
	print(("PASS " if good else "FAIL ") + what + ("" if good else "  got: " + str(got).left(600)))
	if not good:
		_fails += 1

func _wait(cond: Callable, ms: int) -> bool:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < ms:
		if cond.call():
			return true
		await process_frame
	return cond.call()

func _labels(n: Node) -> Array:
	return n.find_children("*", "Label", true, false).map(func(l): return l.text) if n != null else []

func _find(n: Node, what: String) -> Control:
	return n.find_child(what, true, false) if n != null else null

func _tap(c: Control) -> void:
	if c == null:
		return
	for down in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = down
		ev.global_position = c.get_global_rect().get_center()
		c.gui_input.emit(ev)

func _files() -> Array:
	return Array(DirAccess.get_files_at(Handouts.dir())) if DirAccess.dir_exists_absolute(Handouts.dir()) else []

# A picture with its top half red and the rest blue, so a turn shows.
func _pic(w: int, h: int, alpha := false) -> Image:
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8 if alpha else Image.FORMAT_RGB8)
	img.fill(Color(0, 0, 1, 0.0 if alpha else 1.0))
	img.fill_rect(Rect2i(0, 0, w, h / 2), Color(1, 0, 0))
	return img

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	root.size = Vector2i(800, 1200)
	if args[0] == "unit":
		await _unit(args[1])
	elif args[0] == "home":
		await _home()
	else:
		if OS.get_environment("CC_TABLE_PORTS") == "":
			print("FAIL set CC_TABLE_PORTS, so this test can't join a real table")
			quit(1)
			return
		var net = Net.get_net(self)
		if args[0] == "host":
			await _host(net)
		else:
			await _guest(net)
	quit(1 if _fails else 0)

# ---------- what one device does ----------

func _unit(_dir: String) -> void:
	var big: PackedByteArray = Handouts.shrink(_pic(2400, 1200).save_jpg_to_buffer(0.9))
	var img: Image = Handouts.Portraits.image_from_bytes(big)
	ok("a big picture is sent 1600 long, as a JPEG", img != null and img.get_size() == Vector2i(1600, 800) and Handouts.ext_of(big) == "jpg", img)
	var torn: PackedByteArray = Handouts.shrink(_pic(300, 200, true).save_png_to_buffer())
	img = Handouts.Portraits.image_from_bytes(torn)
	ok("one with see-through parts keeps them (WebP), and isn't made bigger", Handouts.ext_of(torn) == "webp" and img.get_size() == Vector2i(300, 200) and img.get_pixel(150, 190).a < 0.1, img)
	ok("a file that isn't a picture is nothing", Handouts.shrink("not a picture at all".to_utf8_buffer()).is_empty())
	# A phone held upright stores its photo lying down, and says so in EXIF (6: turn it a quarter right).
	var jpg := _pic(400, 200).save_jpg_to_buffer(0.95)
	for little in [true, false]:
		for how in [[6, Vector2i(200, 400), Vector2i(180, 200)], [8, Vector2i(200, 400), Vector2i(20, 200)], [3, Vector2i(400, 200), Vector2i(200, 180)], [1, Vector2i(400, 200), Vector2i(200, 20)]]:
			img = Handouts.Portraits.image_from_bytes(Handouts.shrink(_exif(jpg, how[0], little)))
			ok("a photo's EXIF turn %d (%s) is followed" % [how[0], "II" if little else "MM"], img.get_size() == how[1] and img.get_pixelv(how[2]).r > 0.7, [img.get_size(), img.get_pixelv(how[2])])
	var cut := _exif(jpg, 6, true)
	ok("a cut-off file's EXIF doesn't crash it", range(2, 40).all(func(n): return Handouts.Portraits.turned(cut.slice(0, n)) >= 1))

	var good := {"id": "a1", "sid": "s1", "kind": "letter", "title": "T", "text": "Words", "extra": 1}
	ok("off the wire: only what a handout has", Handouts.clean(good) == {"id": "a1", "sid": "s1", "kind": "letter", "title": "T", "text": "Words"}, Handouts.clean(good))
	for bad in [good.merged({"id": "../../evil"}, true), good.merged({"id": ""}, true), good.merged({"sid": "a/b"}, true), good.merged({"kind": "program"}, true),
			good.merged({"title": "", "text": ""}, true), good.merged({"kind": "picture"}, true), good.merged({"kind": "picture", "data": "x".repeat(Handouts.DATA_MAX + 1)}, true), "words", null]:
		ok("off the wire: refused (%s)" % str(bad).left(60), Handouts.clean(bad).is_empty())
	ok("too long: cut", Handouts.clean(good.merged({"text": "x".repeat(9000), "title": "y".repeat(500)}, true)).text.length() == Handouts.TEXT_MAX)
	ok("a file name from elsewhere is only a name of ours", not Handouts.file_ok("../x.jpg") and not Handouts.file_ok("/etc/x.jpg") and not Handouts.file_ok("a.b.jpg") and not Handouts.file_ok("a.txt") and not Handouts.file_ok("") and Handouts.file_ok("ab12.webp"))

	# The player's list: each copy has a file of its own, and takes it along when it goes.
	var pic := {"id": "p1", "sid": "s1", "kind": "picture", "title": "Poster", "text": "", "data": Marshalls.raw_to_base64(big)}
	var eri := {"id": "eri"}
	var pip := {"id": "pip"}
	var h: Dictionary = Handouts.take(eri, pic, "Morrow", 1000.0)
	Handouts.take(pip, pic, "Morrow", 1000.0)
	Handouts.take(eri, good, "Morrow", 1001.0)
	ok("two characters on one device: a file each", _files().size() == 2 and Handouts.path_of(h) != "", _files())
	ok("newest first", Handouts.list(eri).map(func(x): return x.id) == ["a1", "p1"], eri)
	Handouts.take(eri, pic.merged({"sid": "s2", "title": "The poster"}, true), "Morrow", 1002.0)
	ok("shown again: the same one, back on top, its old file gone", Handouts.list(eri).map(func(x): return [x.id, x.title]) == [["p1", "The poster"], ["a1", "T"]] and _files().size() == 2, [eri, _files()])
	ok("not a picture: nothing kept", Handouts.take(eri, pic.merged({"id": "p2", "data": Marshalls.raw_to_base64("no".to_utf8_buffer())}, true), "Morrow", 1.0).is_empty() and Handouts.list(eri).size() == 2)
	Handouts.remove(eri, "p1")
	ok("removed: its file goes, the other character's stays", _files().size() == 1 and Handouts.path_of(pip.handouts[0]) != "" and Handouts.list(eri).size() == 1, _files())

	# The DM's.
	var dm := {"id": "dm", "kind": "dm", "identity": {"name": "Gabe the Great"}}
	var x: Dictionary = Handouts.dm_add(dm, "letter", "  The reeve's letter ", "Do not trust the ferryman.")
	ok("not shown yet", Handouts.status(x) == "Not shown yet" and x.title == "The reeve's letter", x)
	Handouts.mark_shown(x, "s1", "all", "everyone", ["b", "c", "d"])
	ok("opened by one it went to, once; not by anyone else, nor for another show", Handouts.mark_seen(dm, x.id, "s1", "b") and not Handouts.mark_seen(dm, x.id, "s1", "b") and not Handouts.mark_seen(dm, x.id, "s1", "z") and not Handouts.mark_seen(dm, x.id, "s9", "c"))
	ok("the row: to whom, when, how many opened it", Handouts.status(x) == "Shown to everyone, %s · 1 of 3 opened it" % Handouts.day(Time.get_unix_time_from_system()), Handouts.status(x))
	Handouts.mark_shown(x, "s2", "c", "Eri", ["c"])
	ok("the last time it was shown counts", Handouts.status(x).begins_with("Shown to Eri, ") and Handouts.status(x).ends_with(" · not opened yet"), Handouts.status(x))
	ok("no title: its first words", Handouts.name_of({"kind": "letter", "text": "Do not trust the ferryman. He counts coins that are not his.\nR."}).begins_with("Do not trust the ferryman. He counts") and Handouts.name_of({"kind": "picture"}) == "A picture")

	# Kept by a refresh from D&D Beyond; never sent with the sheet.
	var was := {"handouts": [{"id": "q"}], "handouts_dm": [{"id": "r"}], "identity": {}}
	var now: Dictionary = load("res://core/refresh.gd").merge(was, {"identity": {}, "meta": {}})
	ok("a refresh keeps both lists", now.get("handouts") == was.handouts and now.get("handouts_dm") == was.handouts_dm, now)
	ok("the sheet the DM sees has neither", not Net.sheet_of(was).has("handouts") and not Net.sheet_of(was).has("handouts_dm"))

	# The host is a player and the DM is at the table: only the DM's goes on, to the host's own screen
	# too, and what the host opened goes back to the DM.
	var net = Net.get_net(self)
	net.ch = {"id": "holt", "identity": {"name": "Holt"}}
	net.save_cb = func(): pass
	net.set_process(false)  # its made-up players have no connection to look at
	net.role = "host"
	net.dm = "dddd"
	net.peers = {7: _peer("dddd", "Morrow"), 8: _peer("eeee", "Eri"), 9: _peer("test:rose", "Rose")}
	var devs: Array = net.handout_devs("all")
	ok("everyone: the players, not the DM, not the test party", devs.size() == 2 and "eeee" in devs and net.my_id() in devs, devs)
	ok("a host that isn't the DM can't show one", net.show_handout(x, "all") == 0)
	net._host_message(8, {"t": "handout", "h": good, "devs": devs})
	ok("nor can a player", net.ch.get("handouts", []).is_empty() and net.peers[8].out.is_empty(), net.ch)
	net._host_message(7, {"t": "handout", "h": good, "devs": devs + ["test:rose"]})
	ok("the DM's: on to Eri, and onto the host's own list, from the DM", _sent(net.peers[8]).any(func(m): return m.t == "handout_in" and m.h.id == "a1") and net.ch.handouts.size() == 1 and net.ch.handouts[0].from == "Morrow", [net.ch, _sent(net.peers[8])])
	ok("not to the test player", not _sent(net.peers[9]).any(func(m): return m.t == "handout_in"))
	ok("the host opens it: the DM hears", await _wait(func(): return _sent(net.peers[7]).any(func(m): return m.t == "handout_seen_in" and m.dev == net.my_id() and m.id == "a1"), 6000), _sent(net.peers[7]))

	# Another is the DM by the time it's opened: the one who showed it hears.
	net.peers[7].out = []
	net.peers[8].out = []
	net.dm = "eeee"
	net._handout_seen(net.my_id(), "a1", "s1")
	ok("the DM changed: the one who showed it hears it was opened", _sent(net.peers[7]).any(func(m): return m.t == "handout_seen_in") and not _sent(net.peers[8]).any(func(m): return m.t == "handout_seen_in"), [_sent(net.peers[7]), _sent(net.peers[8])])
	net.dm = "dddd"
	# Eri's screen goes off: her connection stays for some seconds, and swallows what goes into it.
	net.peers[7].out = []
	net._host_message(8, {"t": "away"})
	net.peers[8].out = []
	net._host_message(7, {"t": "handout", "h": good.merged({"id": "a2", "sid": "s2"}, true), "devs": ["eeee"]})
	net._host_message(7, {"t": "note", "n": {"id": "n1", "to": "eeee", "from": "Morrow", "text": "Wake up."}})
	net._host_message(7, {"t": "reward", "to": "eeee", "r": {"id": "r1", "xp": 50}})
	var kinds := func(list: Array) -> Array: return list.map(func(m): return m.t).filter(func(k): return k in ["handout_in", "note_in", "reward_in"])
	ok("asleep: a handout, a note and a reward wait, none goes into the sleeping phone", kinds.call(_sent(net.peers[8])) == [] and kinds.call(net._note_wait.get("eeee", [])) == ["handout_in", "note_in", "reward_in"], [_sent(net.peers[8]), net._note_wait])
	net._host_message(8, {"t": "here"})
	ok("awake: they come, in order", kinds.call(_sent(net.peers[8])) == ["handout_in", "note_in", "reward_in"] and not net._note_wait.has("eeee"), _sent(net.peers[8]))

	# A guest whose connection is lost: nothing is said to be done.
	net.role = "guest"
	net.status = "Lost the table, trying again…"
	net._dm = net.my_id()
	net._guest_players = [{"id": net.my_id(), "name": "Morrow", "dm": true}, {"id": "eeee", "name": "Eri"}]
	net._out = []
	var before: int = x.shown.size()
	ok("the DM's connection is lost: not shown, and the row doesn't say it was", net.show_handout(x, "all") == 0 and x.shown.size() == before and net._out.is_empty(), x.shown)
	net.status = "At the table"
	ok("back at it: shown", net.show_handout(x, "all") == 1 and x.shown.size() == before + 1)
	net.status = "Lost the table, trying again…"
	net._out = []
	net.ch.handouts[0].seen = false
	net.handout_opened(net.ch.handouts[0])
	ok("a player opens one meanwhile: opened, nothing sent into nothing", net.ch.handouts[0].seen == true and net._out.is_empty())
	net._guest_message({"t": "welcome", "table": "Morrow's table", "host": "hhhh"})
	ok("back at the table: said then", _sent({"out": net._out}).any(func(m): return m.t == "handout_seen" and m.sid == net.ch.handouts[0].sid), _sent({"out": net._out}))
	# A picture that's there but can't be read isn't sent as an empty one.
	var file: String = Handouts.keep_bytes(PackedByteArray(), "jpg")
	ok("a picture that can't be read isn't shown", net.show_handout({"id": "e1", "kind": "picture", "title": "T", "file": file}, "all") == 0)

func _peer(dev: String, who: String) -> Dictionary:
	return {"tcp": StreamPeerTCP.new(), "buf": PackedByteArray(), "out": [], "device": dev, "name": "Phone", "char": who, "state": "in", "at": 0}

func _sent(p: Dictionary) -> Array:
	var all := PackedByteArray()
	for b in p.out:
		all.append_array(b)
	return Array(all.get_string_from_utf8().split("\n", false)).map(func(l): return JSON.parse_string(l))

# A JPEG with an EXIF part saying how it was held.
func _exif(jpg: PackedByteArray, how: int, little: bool) -> PackedByteArray:
	var n := func(v: int, len_: int) -> PackedByteArray:
		var out := PackedByteArray()
		for k in len_:
			out.append((v >> (8 * (k if little else len_ - 1 - k))) & 0xFF)
		return out
	var tiff := ("II" if little else "MM").to_ascii_buffer()
	for part in [[42, 2], [8, 4], [2, 2], [0x010F, 2], [2, 2], [1, 4], [0, 4], [0x0112, 2], [3, 2], [1, 4], [how, 2], [0, 2], [0, 4]]:
		tiff.append_array(n.call(part[0], part[1]))
	var body := "Exif".to_ascii_buffer() + PackedByteArray([0, 0]) + tiff
	var len_ := body.size() + 2
	return PackedByteArray([0xFF, 0xD8, 0xFF, 0xE1, len_ >> 8, len_ & 0xFF]) + body + jpg.slice(2)

# ---------- the DM at home, with no table ----------

func _home() -> void:
	var dir: String = OS.get_cmdline_user_args()[1]
	_pic(64, 64).save_png(dir.path_join("m.png"))
	var saves := [0]
	var dm := {"id": "dm", "kind": "dm", "identity": {"name": "Gabe the Great"}, "maps": [{"map": dir.path_join("m.png"), "grid": {"across": 8, "down": 8}, "tokens": []}]}
	var mv: Control = load("res://ui/map_view.gd").new().setup(dm, Themes.get_theme("obsidian"))
	mv.on_save = func(): saves[0] += 1
	root.add_child(mv)
	mv.size = Vector2(1100, 800)
	await _wait(func(): return false, 300)
	ok("Notes is on the DM's map at home too", _find(mv, "NotesChip") != null or _more(mv, "Notes"))
	load("res://ui/notes_log.gd").toggle(mv)
	await _wait(func(): return _find(mv, "AddLetter") != null, 2000)
	var log_ := mv.get_node_or_null("NotesLog")
	ok("it opens with the handouts, and nothing about passing notes", _find(log_, "AddPicture") != null and _find(log_, "ToEveryone") == null and "Handouts" in _labels(log_), _labels(log_))
	_tap(_find(log_, "AddLetter"))
	await process_frame
	var w: Control = root.get_node("HandoutEdit").get_child(-1)
	_tap(_find(w, "Save"))
	ok("a letter with no words isn't saved", Handouts.dm_list(dm).is_empty() and "What does the letter say?" in _labels(w), _labels(w))
	w.title.text = "The reeve's letter"
	w.field.text = "Do not trust the ferryman."
	_tap(_find(w, "Seeit"))
	await _wait(func(): return Note.showing(self) != null and Note.showing(self)._open, 3000)
	ok("See it: on the parchment, and nobody opened anything", "The reeve's letter" in _labels(Note.showing(self)) and "As the players see it" in _labels(Note.showing(self)) and _find(Note.showing(self), "Reply") == null, _labels(Note.showing(self)))
	if Note.showing(self) != null:
		Note.showing(self).close()
	_tap(_find(w, "Save"))
	await _wait(func(): return false, 200)
	ok("saved, and in the list", Handouts.dm_list(dm).size() == 1 and saves[0] == 1 and "The reeve's letter" in _labels(mv.get_node("NotesLog")) and "Not shown yet" in _labels(mv.get_node("NotesLog")), [dm.get("handouts_dm"), saves])
	# A picture, as the file window gives it.
	w = Edit.picked(mv, Net.get_net(self), _pic(3000, 1500).save_png_to_buffer(), func(): pass)
	ok("the picture is made ready", await _wait(func(): return w.bytes.size() > 0, 8000))
	await _wait(func(): return false, 300)
	ok("and seen in the window, small", _find(w, "Thumb").find_children("*", "TextureRect", true, false)[0].texture != null)
	w.title.text = "The wanted poster"
	_tap(_find(w, "Save"))
	var p: Dictionary = Handouts.dm_list(dm)[-1]
	ok("kept as a file, not in the DM's own", p.kind == "picture" and Handouts.path_of(p) != "" and JSON.stringify(dm).length() < 3000, p)
	w = Edit.picked(mv, Net.get_net(self), "nonsense".to_utf8_buffer(), func(): pass)
	await _wait(func(): return not w._busy, 8000)
	_tap(_find(w, "Save"))
	ok("a file that isn't a picture: said, not saved", Handouts.dm_list(dm).size() == 2 and _labels(w).any(func(s): return "picture" in s and ("isn't" in s or "another" in s)), _labels(w))
	w.queue_free()
	w = Edit.show_to(mv, Net.get_net(self), p, func(): pass)
	await process_frame
	ok("Show at home: it waits, there's nobody to show it to", _labels(w).any(func(s): return s.begins_with("No players are at your table yet")) and _find(w, "Showit") == null, _labels(w))
	w.queue_free()
	var n := _files().size()
	w = Edit.open(mv, Net.get_net(self), p, "picture", func(): pass)
	await process_frame
	_tap(_find(w, "Delete"))
	ok("Delete asks once more", Handouts.dm_list(dm).size() == 2 and "Tap again to delete" in _labels(w))
	_tap(_find(w, "Delete"))
	ok("deleted, with its picture", Handouts.dm_list(dm).size() == 1 and _files().size() == n - 1, _files())
	# The map goes while a letter is being written (the tablet turned): Save still keeps it.
	_tap(_find(mv.get_node("NotesLog"), "AddLetter"))
	await process_frame
	w = root.get_node("HandoutEdit").get_child(-1)
	w.field.text = "Written while the tablet turned."
	mv.free()
	_tap(_find(w, "Save"))
	ok("the map gone meanwhile: the letter is still kept", Handouts.dm_list(dm).size() == 2 and w.is_queued_for_deletion(), dm.handouts_dm)
	await _windows(dm)


# What the review found in the windows (2026-12-25): Back, a turned phone, more than one at once.
func _windows(dm: Dictionary) -> void:
	var net = Net.get_net(self)
	net.ch = dm
	await _wait(func(): return Note.showing(self) == null, 3000)
	# A note came earlier in the evening: "FamiliarNotes" is before the window's layer in the tree.
	root.get_node("HandoutEdit").free()
	var w: Control
	var holder := FakeMap.new()
	holder.ch = dm
	holder.t = Themes.get_theme("obsidian")
	root.add_child(holder)
	w = Edit.open(holder, net, {}, "letter", func(): pass)
	await process_frame
	w.field.text = "Half a letter"
	_tap(_find(w, "Seeit"))
	await _wait(func(): return Note.showing(self) != null and Note.showing(self)._open, 3000)
	ok("Back on See it closes the preview, not the window with the words", Back.top(self) == Note.showing(self), Back.top(self))
	Note.came(self, {"id": "n9", "from": "Eri", "from_dev": "eeee", "to": "dm", "text": "Psst.", "fam": "owl", "at": 0}, net)
	Back.close_top(self)
	await _wait(func(): return Note.showing(self) != null and Note.showing(self).n.id == "n9", 3000)
	ok("the window is still there, and a note that came meanwhile has its table (Reply, Keep)", is_instance_valid(w) and not w.is_queued_for_deletion() and Note.showing(self) != null and Note.showing(self).net == net)
	Note.showing(self).close()
	await _wait(func(): return Note.showing(self) == null, 3000)
	w.queue_free()

	# Three that waited for a sleeping phone, in one go: only the one on screen was opened.
	var got := []
	for k in 3:
		got.append({"id": "w%d" % k, "sid": "s", "kind": "picture", "title": "P%d" % k, "file": "", "from": "Morrow", "at": 0, "seen": false})
		View.open(self, got[k], dm, {})
	ok("a picture isn't opened before it's been on screen", not got[2].seen)
	await _wait(func(): return got[2].seen, 3000)
	ok("three at once: only the last was seen", got.map(func(g): return g.seen) == [false, false, true], got)
	View.showing(self).close()
	# A fight starts while a picture is up.
	net.role = "host"
	net.set_process(false)
	View.open(self, got[0], dm, {"net": net})
	net.fight = {"on": true, "list": [], "round": 1}
	net.fight_changed.emit()
	await process_frame
	ok("a fight starts under a picture: the small card in its place", View.showing(self) == null and View.card(self) != null)
	View._drop(View.card(self))
	net.fight = {}
	net.role = ""

	# The phone turned with a letter open: it fits the narrower screen.
	root.size = Vector2i(1830, 824)
	await process_frame
	View.open(self, {"id": "l1", "kind": "letter", "title": "Long", "text": "Do not trust the ferryman. ".repeat(20), "from": "Morrow", "at": 0}, dm, {})
	await _wait(func(): return Note.showing(self) != null and Note.showing(self)._open, 3000)
	root.size = Vector2i(824, 1830)
	await _wait(func(): return false, 500)
	var v: Control = Note.showing(self)
	ok("the phone turned: the letter fits", v._card.size.x <= v.size.x, [v._card.size, v.size])
	v.close()
	root.size = Vector2i(800, 1200)

	# The sheet that opened a window is built again when the phone turns: what it changes is saved all the same.
	var DmHome = load("res://ui/dm_home.gd")
	DmHome.PATH = OS.get_cmdline_user_args()[1].path_join("dm.json")
	var gone := FakeMap.new()
	var cb := gone.save
	gone.free()
	List.keep(dm, cb)
	ok("the DM's, with its screen gone: on the disk", FileAccess.get_file_as_string(DmHome.PATH).contains("Written while the tablet turned."))
	var pc := {"id": "snag", "format": "dndv-character", "identity": {"name": "Old Snag"}, "handouts": [{"id": "z1", "title": "Zed"}]}
	List.keep(pc, cb)
	ok("a player's too", FileAccess.get_file_as_string(load("res://core/storage.gd").new().path_for("snag")).contains("Zed"))

class FakeMap extends Control:
	var ch := {}
	var t := {}
	func save() -> void:
		pass

func _more(mv: Control, what: String) -> bool:
	return mv.find_children("*", "Control", true, false).any(func(c): return str(c.tooltip_text).begins_with("More: ") and what in str(c.tooltip_text))

# ---------- two devices ----------

func _host(net) -> void:
	var dm := {"id": "dm", "kind": "dm", "identity": {"name": "Gabe the Great"}, "maps": []}
	var letter: Dictionary = Handouts.dm_add(dm, "letter", "The reeve's letter", "Do not trust the ferryman.")
	var pic: Dictionary = Handouts.dm_add(dm, "picture", "The wanted poster", "Pinned to the door.", Handouts.keep_bytes(Handouts.shrink(_pic(2000, 1000).save_jpg_to_buffer(0.9)), "jpg"))
	net.host(dm, func(): pass)
	var seat := func() -> bool:
		for w in net.waiting():
			net.let_in(w.id, true)
		return net.peers.values().any(func(p): return str(p.device) == "bbbb" and p.state == "in")
	ok("host: the player is in", await _wait(seat, 20000))
	await _wait(func(): return net.handout_devs("all").size() == 1, 3000)
	ok("host: shown to one player", net.show_handout(letter, "all") == 1)
	ok("host: the row says they opened it", await _wait(func(): return Handouts.status(letter).ends_with(" · opened"), 12000), Handouts.status(letter))
	ok("host: a picture", net.show_handout(pic, "bbbb") == 1)
	ok("host: opened too", await _wait(func(): return Handouts.status(pic).ends_with(" · opened"), 12000), Handouts.status(pic))
	ok("host: the letter again, in their fight", await _wait(func(): return _heard(net, "fight now"), 12000) and net.show_handout(letter, "all") == 1)
	ok("host: not opened while the card waits", Handouts.status(letter).ends_with(" · not opened yet"), Handouts.status(letter))
	ok("host: opened from the card", await _wait(func(): return Handouts.status(letter).ends_with(" · opened"), 12000), Handouts.status(letter))
	ok("host: their phone goes quiet: away", await _wait(func(): return net.away.has("bbbb"), 15000))
	net.show_handout(pic, "bbbb")
	pic.title = "The poster, torn"
	net.show_handout(pic, "bbbb")
	var waits: Array = net._note_wait.get("bbbb", [])
	ok("host: shown twice while they're away: the last one waits", waits.size() == 1 and waits[0].h.title == "The poster, torn", waits.map(func(m): return m.get("h", {}).get("title")))
	ok("host: back, and opened", await _wait(func(): return seat.call() and Handouts.status(pic).ends_with(" · opened"), 25000), Handouts.status(pic))
	await _wait(func(): return false, 200)

func _heard(net, text: String) -> bool:
	return net.notes.any(func(n): return str(n.get("text", "")) == text)

func _guest(net) -> void:
	var gch := {"id": "g1", "identity": {"name": "Old Snag"}, "maps": []}
	var join := func() -> bool:
		net.look(gch, func(): pass)
		await _wait(func(): return net.found.size() > 0, 10000)
		if net.found.is_empty():
			return false
		var t: Dictionary = net.found.values()[0]
		net.join(t.ip, t.port)
		return await _wait(func(): return net.status.begins_with("At "), 8000)
	ok("let in", await join.call(), net.status)
	ok("the letter comes, on parchment", await _wait(func(): return Note.showing(self) != null and Note.showing(self)._open, 12000))
	var v: Control = Note.showing(self)
	var said := _labels(v)
	ok("its title, its words, from the DM, where it's kept; no Reply, no Keep", "The reeve's letter" in said and "Do not trust the ferryman." in said and said.any(func(s): return s.begins_with("from Gabe the Great")) and "Kept in your Notes, under Handouts" in said and _find(v, "Reply") == null and _find(v, "Keep") == null, said)
	_tap(_find(v, "Close"))
	ok("the picture fills the screen", await _wait(func(): return View.showing(self) != null, 12000))
	v = View.showing(self)
	said = _labels(v)
	var pic = _find(v, "Pic")
	ok("its title and its line, and the picture", "The wanted poster" in said and "Pinned to the door." in said and pic != null and pic.tex.get_width() == 1600, said)
	ok("kept on this device, newest first", gch.handouts.map(func(h): return h.title) == ["The wanted poster", "The reeve's letter"] and Handouts.path_of(gch.handouts[0]) != "", gch.handouts)
	if pic != null:
		await process_frame
		var at: Vector2 = pic.size * 0.25
		var under: Vector2 = (at - pic.rect().position) / pic.rect().size
		pic.closer(3.0, at)
		var there: Vector2 = pic.rect().position + under * pic.rect().size
		ok("closer: 3 times, never past its edge", is_equal_approx(pic.zoom, 3.0) and pic.rect().position.x <= 0.5 and pic.rect().end.x >= pic.size.x - 0.5 and absf(there.x - at.x) < 1.0, [pic.zoom, pic.rect(), there, at])
		pic.closer(0.01, at)
		ok("back out: whole, in the middle", is_equal_approx(pic.zoom, 1.0) and pic.off == Vector2.ZERO, [pic.zoom, pic.off])
	_tap(_find(v, "Close"))
	await process_frame
	ok("closed", View.showing(self) == null)
	# In a fight: a card, and nothing over the turn.
	net.fight = {"on": true, "list": [], "round": 1}
	net.send_note("dm", "fight now", "bat")
	ok("in a fight: the small card", await _wait(func(): return View.card(self) != null, 12000))
	await _wait(func(): return false, 300)
	ok("nothing over the screen; it's in the list, new", Note.showing(self) == null and View.showing(self) == null and gch.handouts.size() == 2 and gch.handouts[0].title == "The reeve's letter" and gch.handouts[0].seen == false, gch.handouts)
	var small := _find(View.card(self), "Card")
	ok("the card is small, low on the screen", small != null and small.size.y < 140 and small.get_global_rect().end.y < root.size.y - 60 and small.position.y > root.size.y * 0.6, small.get_global_rect() if small != null else null)
	_tap(small)
	ok("a tap opens it, with no flight, and the card goes", await _wait(func(): return Note.showing(self) != null and Note.showing(self)._open, 1500) and View.card(self) == null)
	if Note.showing(self) != null:
		_tap(_find(Note.showing(self), "Close"))
	net.fight = {}
	await _wait(func(): return false, 300)  # the word that it was opened gets out
	# The phone sleeps for two seconds: its connection is gone, and it comes back by itself.
	net._tcp.disconnect_from_host()
	net.set_process(false)
	await _wait(func(): return false, 2000)
	net.set_process(true)
	ok("what was shown meanwhile comes", await _wait(func(): return View.showing(self) != null and "The poster, torn" in _labels(View.showing(self)), 20000), gch.handouts)
	ok("the same one, not another", gch.handouts.map(func(h): return h.title) == ["The poster, torn", "The reeve's letter"] and _files().size() == 1, [gch.handouts, _files()])
	if View.showing(self) != null:
		View.showing(self).close()
	# The Notes tab's list.
	var tapped := [0]
	var box: Control = load("res://ui/handout_list.gd").player_section(gch, Themes.get_theme("obsidian"), self, func(): tapped[0] += 1, func(): pass)
	root.add_child(box)
	await process_frame
	ok("the Notes tab lists them", "The poster, torn" in _labels(box) and "The reeve's letter" in _labels(box), _labels(box))
	_tap(_find(box, "Handout " + str(gch.handouts[0].id)))
	await process_frame
	v = View.showing(self)
	_tap(_find(v, "Remove"))
	ok("Remove asks once more", gch.handouts.size() == 2 and "Tap again to remove it" in _labels(v), _labels(v))
	_tap(_find(v, "Remove"))
	ok("removed, with its picture, and saved", gch.handouts.size() == 1 and _files().is_empty() and tapped[0] == 1, [gch.handouts, _files(), tapped])
	ok("nobody without one sees the list", load("res://ui/handout_list.gd").player_section({}, Themes.get_theme("obsidian"), self, func(): pass, func(): pass) == null)
	await _wait(func(): return false, 300)
