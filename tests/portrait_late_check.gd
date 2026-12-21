# A character imported from a link gets its picture (the user, 2026-12-14: imported by a D&D
# Beyond public link, the sheet came without the avatar; only the list's refresh brought it). The
# import opened the sheet at once, the list went, and the picture's download with it.
# And "From D&D Beyond" (the user, 2026-12-20, after the UI audit's #19: "i thought that it would
# offer a 'refresh from dnd beyond' if it was a linked url, if not, then it would do the file
# browser"): offered for a character brought in by its link, not for one that wasn't; it asks D&D
# Beyond again and sets the picture, or keeps the old one when it can't. And "Use D&D Beyond's
# picture" (the sample: D&D Beyond's link, no id), which lost the picture to the sheet's redraw
# (2026-12-20): downloaded past a redraw, the old one kept when it can't. Both set D&D Beyond's as
# the picture where the download lands, the sheet closed or not. No network: both downloads are
# faked.
#   godot --headless --path app -s res://tests/portrait_late_check.gd -- OUTDIR
extends SceneTree

const Storage := preload("res://core/storage.gd")
const Portraits := preload("res://core/portraits.gd")
const Roster := preload("res://ui/roster.gd")
const Sheet := preload("res://ui/sheet.gd")
const BackRule := preload("res://ui/back_rule.gd")
const U := preload("res://core/util.gd")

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

func _tap(c: Control) -> void:
	var d := InputEventMouseButton.new()
	d.button_index = MOUSE_BUTTON_LEFT
	d.pressed = true
	c.gui_input.emit(d)
	var u: InputEventMouseButton = d.duplicate()
	u.pressed = false
	c.gui_input.emit(u)

# Taps the tappable thing holding the label with this text; false when none.
func _tap_text(n: Node, text: String) -> bool:
	for l in n.find_children("*", "Label", true, false):
		if str(l.text) == text and l.is_visible_in_tree():
			var c: Node = l
			while c is Control and (c as Control).gui_input.get_connections().is_empty():
				c = c.get_parent()
			if c is Control:
				_tap(c)
				return true
	return false

# The pencil: the whole name menu (the user, 2026-12-20, after the UI audit's #19), then its
# Portrait row.
func _pencil(s: Node, badge: Control) -> void:
	_tap(badge)
	await _frames(2)
	var row: Control = s.find_child("PortraitRow", true, false)  # not the toast's "Portrait" title
	ok("the pencil: the whole menu, with its Portrait row", _texts(s).has("Art theme for this character") and row != null, _texts(s))
	if row != null:
		_tap(row)

func _texts(n: Node) -> Array:
	return n.find_children("*", "Label", true, false).filter(func(l): return not l.is_queued_for_deletion()).map(func(l): return str(l.text))

func _said(n: Node, part: String) -> bool:
	return _texts(n).any(func(x): return part in x)

func _dialogs(n: Node) -> int:
	return n.find_children("*", "FileDialog", true, false).filter(func(d): return not d.is_queued_for_deletion()).size()

# D&D Beyond's answer without the network: core/ddb_fetch.gd's fetch and finished.
class FakeFetch extends Node:
	signal finished(character: Dictionary, error: String)
	var asked := []
	var answer := {}
	var error := ""
	func fetch(link_or_id: String) -> void:
		asked.append(link_or_id)
		finished.emit.call_deferred({} if error != "" else answer, error)

# The picture's download without the network: core/portraits.gd's downloader. No bytes: it fails.
# hold: still on its way until let_go().
class FakePics extends Node:
	signal finished(id: String, ok: bool)
	var asked := []
	var bytes := PackedByteArray()
	var hold := false
	var _held := []
	func fetch(id: String, url: String) -> void:
		asked.append([id, url])
		if hold:
			_held.append(id)
			return
		_done(id)
	func let_go() -> void:
		for id in _held:
			_done(id)
		_held.clear()
	func _done(id: String) -> void:
		var done: bool = not bytes.is_empty() and load("res://core/portraits.gd").save_bytes(id, bytes)
		finished.emit.call_deferred(id, done)

# The app's own downloader (core/portraits.gd), all of it but the network: fetch queues as the
# app's does, and land() ends the first download as its request would (no bytes: it failed).
class HeldPics extends "res://core/portraits.gd":
	func _next() -> void:
		pass
	func land(body: PackedByteArray) -> void:
		_on_done(HTTPRequest.RESULT_SUCCESS if not body.is_empty() else HTTPRequest.RESULT_CANT_CONNECT, 200 if not body.is_empty() else 0, PackedStringArray(), body)

func _char(id: String, name: String) -> Dictionary:
	return {"format": "dndv-character", "id": id, "identity": {"name": name, "species": "Tiefling",
		"avatarUrl": "https://127.0.0.1:9/avatar.png"},  # refused at once: no network needed
		"classes": [{"name": "Wizard", "level": 5, "hitDie": 6.0}], "meta": {"rules": "2014"}, "display": {"theme": "obsidian"},
		"abilities": {"str": {"base": 8.0}, "dex": {"base": 14.0}, "con": {"base": 14.0}, "int": {"base": 16.0}, "wis": {"base": 12.0}, "cha": {"base": 12.0}},
		"state": {"damage": 0}}

func _initialize() -> void:
	var out: String = OS.get_cmdline_user_args()[0]
	Portraits.dir = out.path_join("portraits")
	DirAccess.make_dir_recursive_absolute(Portraits.dir)
	var st := Storage.new(out.path_join("chars"))

	# ---- 1. the download outlives the list ----
	var r = Roster.new().setup(st)
	r.size = Vector2(412, 915)
	root.add_child(r)
	await _frames(3)
	var dl: Node = Portraits.downloads(self)
	var came := []
	dl.finished.connect(func(id, _ok): came.append(id))
	r._add(_char("ddb-1", "Eri"))  # as from a link: saved, the download asked for, the sheet opened
	ok("1. the picture's download is asked for", dl._queue.any(func(q): return q[0] == "ddb-1") or "ddb-1" in came, dl._queue)
	r.queue_free()  # the sheet takes the list's place (main.gd _swap)
	for i in 120:
		if "ddb-1" in came:
			break
		await process_frame
	ok("1. the list gone, the download still went through to the end", is_instance_valid(dl) and dl.is_inside_tree() and "ddb-1" in came, came)

	# ---- 2. the open sheet shows the picture when it comes ----
	var ch := _char("ddb-2", "Gwark")
	st.save(ch)
	var sh = Sheet.new().setup(ch, st)
	sh.size = Vector2(412, 915)
	root.add_child(sh)
	await _frames(3)
	var img := Image.create(8, 8, false, Image.FORMAT_RGB8)
	img.fill(Color.RED)
	img.save_png(Portraits.path_for("ddb-2"))
	Portraits._cache.erase("ddb-2")
	var before = sh.scroll
	dl.finished.emit("ddb-1", true)  # another character's: not redrawn
	await _frames(2)
	ok("2. another character's picture: the sheet isn't redrawn", sh.scroll == before)
	dl.finished.emit("ddb-2", true)
	await _frames(2)
	ok("2. its own picture came: the sheet is redrawn with it", sh.scroll != before and is_instance_valid(sh.scroll))

	# ---- 3. not while something is open over it ----
	var pop := Control.new()
	sh.add_child(pop)
	BackRule.claim(pop, pop.queue_free)
	before = sh.scroll
	dl.finished.emit("ddb-2", true)
	await _frames(2)
	ok("3. a window open over the sheet: it stays open, no redraw", is_instance_valid(pop) and pop.is_inside_tree() and sh.scroll == before)
	sh.queue_free()
	await _frames()

	# ---- 4. "From D&D Beyond", for a character brought in by its link ----
	var pics := FakePics.new()
	root.add_child(pics)
	Portraits._one = pics  # the app's downloader, faked (core/portraits.gd downloads)
	var ff := FakeFetch.new()
	var vex := _char("ddb-4", "Vex Moor")
	vex.identity["avatarUrl"] = null  # none on D&D Beyond at the import: no picture yet
	vex["meta"] = {"rules": "2014", "source": "dndbeyond", "sourceId": 123456789.0}  # as saved: a float
	vex.display["pictureAsked"] = true
	st.save(vex)
	var sv = Sheet.new().setup(vex, st)
	sv.size = Vector2(412, 915)
	sv.set("ddb_fetch", ff)
	root.add_child(sv)
	await _frames(3)
	var add: Control = sv.find_child("AddPicture", true, false)
	ok("4. linked, no picture yet: Add a picture", add != null)
	if add != null:
		_tap(add)
	await _frames(2)
	ok("4. linked: Add a picture offers From D&D Beyond and Choose a picture, no file browser yet",
		[_texts(sv).has("From D&D Beyond"), _texts(sv).has("Choose a picture"), _texts(sv).has("Use the initials"), _dialogs(sv)] == [true, true, false, 0], [_texts(sv), _dialogs(sv)])
	ff.answer = {"identity": {"name": "Vex Moor", "avatarUrl": "https://www.dndbeyond.com/avatars/1/2/vex.jpeg"}}
	var red := Image.create(8, 8, false, Image.FORMAT_RGB8)
	red.fill(Color.RED)
	pics.bytes = red.save_png_to_buffer()
	ok("4. From D&D Beyond tapped", _tap_text(sv, "From D&D Beyond"))
	await _frames(4)
	ok("4. it asks D&D Beyond for the character by its id", ff.asked == ["123456789"], ff.asked)
	ok("4. then downloads the picture on its sheet", pics.asked == [["ddb-4", "https://www.dndbeyond.com/avatars/1/2/vex.jpeg"]], pics.asked)
	var saved = st.get_character("ddb-4")
	ok("4. the picture is set, its link kept, saved", [Portraits.texture("ddb-4") != null, str(vex.identity.avatarUrl), str(U.dg(vex, "display").get("portrait", "")),
		str(saved.identity.avatarUrl) if saved != null else ""] == [true, "https://www.dndbeyond.com/avatars/1/2/vex.jpeg", "", "https://www.dndbeyond.com/avatars/1/2/vex.jpeg"],
		[Portraits.texture("ddb-4"), vex.identity.avatarUrl, vex.display])
	ok("4. the pill gone, the pencil there; said", [sv.find_child("AddPicture", true, false) == null, sv.find_child("PictureBadge", true, false) != null, _said(sv, "picture from D&D Beyond is on")] == [true, true, true], _texts(sv))

	# The pencil: Portrait offers it again, though D&D Beyond's is the picture now (it may have
	# changed there). Offline: the old picture stays, and the toast says so.
	var old_pic := FileAccess.get_file_as_bytes(Portraits.path_for("ddb-4"))
	var badge: Control = sv.find_child("PictureBadge", true, false)
	if badge != null:
		await _pencil(sv, badge)
	await _frames(2)
	ok("4. the pencil: Portrait, From D&D Beyond and the rest", [_texts(sv).has("Portrait"), _texts(sv).has("From D&D Beyond"), _texts(sv).has("Choose a picture"), _texts(sv).has("Use the initials")] == [true, true, true, true], _texts(sv))
	ff.error = "Couldn't reach D&D Beyond. Check the internet connection and try again."
	ok("4. From D&D Beyond tapped again", _tap_text(sv, "From D&D Beyond"))
	await _frames(4)
	ok("4. offline: asked, the old picture and link kept, said plainly", [ff.asked.size(), pics.asked.size(), FileAccess.get_file_as_bytes(Portraits.path_for("ddb-4")) == old_pic,
		str(vex.identity.avatarUrl), _said(sv, "Couldn't reach D&D Beyond"), _said(sv, "Your picture stays as it was")] == [2, 1, true, "https://www.dndbeyond.com/avatars/1/2/vex.jpeg", true, true], [ff.asked, pics.asked, _texts(sv)])
	# The sheet came, the picture didn't: kept too.
	ff.error = ""
	ff.answer = {"identity": {"name": "Vex Moor", "avatarUrl": "https://www.dndbeyond.com/avatars/1/3/vex2.jpeg"}}
	pics.bytes = PackedByteArray()
	sv._portrait_menu()
	await _frames(2)
	_tap_text(sv, "From D&D Beyond")
	await _frames(4)
	ok("4. the picture's download failed: the old one and its link kept, said", [pics.asked.size(), FileAccess.get_file_as_bytes(Portraits.path_for("ddb-4")) == old_pic,
		str(vex.identity.avatarUrl), _said(sv, "Couldn't download the picture from D&D Beyond")] == [2, true, "https://www.dndbeyond.com/avatars/1/2/vex.jpeg", true], [pics.asked, _texts(sv)])
	# No picture on D&D Beyond now: nothing to download, said.
	ff.answer = {"identity": {"name": "Vex Moor", "avatarUrl": null}}
	sv._portrait_menu()
	await _frames(2)
	_tap_text(sv, "From D&D Beyond")
	await _frames(4)
	ok("4. no picture on D&D Beyond: nothing downloaded, the old one kept, said", [pics.asked.size(), FileAccess.get_file_as_bytes(Portraits.path_for("ddb-4")) == old_pic,
		_said(sv, "no picture on Vex's D&D Beyond sheet")] == [2, true, true], _texts(sv))
	sv.queue_free()
	await _frames()

	# ---- 5. not linked (a PDF import, with its D&D Beyond id in the file name): the file browser ----
	var pdf := _char("pdf-5", "Ora")
	pdf.identity["avatarUrl"] = null
	pdf["meta"] = {"rules": "2014", "source": "dndbeyond-pdf", "sourceId": 55555555.0}
	pdf.display["pictureAsked"] = true
	var sp = Sheet.new().setup(pdf, st)
	sp.size = Vector2(412, 915)
	var ff5 := FakeFetch.new()
	sp.set("ddb_fetch", ff5)
	root.add_child(sp)
	await _frames(3)
	var add5: Control = sp.find_child("AddPicture", true, false)
	if add5 != null:
		_tap(add5)
	await _frames(2)
	ok("5. not linked: Add a picture opens the file browser at once, no From D&D Beyond", [add5 != null, _dialogs(sp), _texts(sp).has("From D&D Beyond")] == [true, 1, false], [_dialogs(sp), _texts(sp)])
	for d in sp.find_children("*", "FileDialog", true, false):
		d.queue_free()
	await _frames(2)
	pdf.display["portrait"] = "initials"  # a picture of sorts: the pencil
	sp.rebuild()
	await _frames(2)
	var badge5: Control = sp.find_child("PictureBadge", true, false)
	if badge5 != null:
		await _pencil(sp, badge5)
	await _frames(2)
	ok("5. not linked: Portrait has no From D&D Beyond", [badge5 != null, _texts(sp).has("Portrait"), _texts(sp).has("From D&D Beyond"), ff5.asked.size()] == [true, true, false, 0], _texts(sp))
	sp.queue_free()
	ff5.free()  # never asked, so never put in the tree
	await _frames()

	# ---- 6. "Use D&D Beyond's picture": D&D Beyond's link, no id to ask D&D Beyond by (the sample) ----
	# It removed the picture, then downloaded on a node of the sheet's own that the redraw just after
	# freed: the picture was gone and never came (the user, 2026-12-20). Now the app's own downloader,
	# past a redraw; the old picture stays until the new one is saved.
	var smp := _char("ddb-6", "Sam Ple")
	smp.identity["avatarUrl"] = "https://127.0.0.1:9/sample.jpeg"  # never reached: the download is faked
	smp["meta"] = {"rules": "2014", "source": "dndbeyond", "sourceId": 100000001.0, "sample": true}  # as roster.gd _on_sample
	smp.display["pictureAsked"] = true
	smp.display["portrait"] = "own"
	var blue := Image.create(8, 8, false, Image.FORMAT_RGB8)
	blue.fill(Color.BLUE)
	Portraits.save_bytes("ddb-6", blue.save_png_to_buffer())
	var own_pic := FileAccess.get_file_as_bytes(Portraits.path_for("ddb-6"))
	st.save(smp)
	var s6 = Sheet.new().setup(smp, st)
	s6.size = Vector2(412, 915)
	var ff6 := FakeFetch.new()
	s6.set("ddb_fetch", ff6)
	root.add_child(s6)
	await _frames(3)
	pics.asked.clear()
	pics.bytes = PackedByteArray()  # it fails
	var badge6: Control = s6.find_child("PictureBadge", true, false)
	if badge6 != null:
		await _pencil(s6, badge6)
	await _frames(2)
	ok("6. the sample's Portrait: Use D&D Beyond's picture, no From D&D Beyond", [badge6 != null, _texts(s6).has("Use D&D Beyond's picture"), _texts(s6).has("From D&D Beyond")] == [true, true, false], _texts(s6))
	ok("6. Use D&D Beyond's picture tapped", _tap_text(s6, "Use D&D Beyond's picture"))
	await _frames(4)
	ok("6. the download failed: asked by its link, the own picture kept and still on, said plainly", [pics.asked, FileAccess.get_file_as_bytes(Portraits.path_for("ddb-6")) == own_pic,
		str(U.dg(smp, "display").get("portrait", "")), _said(s6, "Couldn't download the picture from D&D Beyond"), _said(s6, "Your picture stays as it was"), ff6.asked.size()]
		== [[["ddb-6", "https://127.0.0.1:9/sample.jpeg"]], true, "own", true, true, 0], [pics.asked, smp.display, _texts(s6)])
	# It comes, with the sheet redrawn while it's on its way (a hit from the DM, a tab): it still lands.
	var red6 := Image.create(8, 8, false, Image.FORMAT_RGB8)
	red6.fill(Color.RED)
	pics.bytes = red6.save_png_to_buffer()
	pics.hold = true
	s6._portrait_menu()
	await _frames(2)
	_tap_text(s6, "Use D&D Beyond's picture")
	await _frames(2)
	ok("6. on its way: the own picture still there", [pics.asked.size(), FileAccess.get_file_as_bytes(Portraits.path_for("ddb-6")) == own_pic] == [2, true], pics.asked)
	s6.rebuild()
	await _frames(2)
	pics.let_go()
	await _frames(4)
	var saved6 = st.get_character("ddb-6")
	ok("6. it came after a redraw: D&D Beyond's picture on, saved, said", [FileAccess.get_file_as_bytes(Portraits.path_for("ddb-6")) == pics.bytes, Portraits.texture("ddb-6") != null,
		str(U.dg(smp, "display").get("portrait", "")), str(U.dg(saved6, "display").get("portrait", "")) if saved6 != null else "?", _said(s6, "picture from D&D Beyond is on")]
		== [true, true, "", "", true], [smp.display, _texts(s6)])
	# Left by the old row: D&D Beyond's the picture, none on the device. The row is on and brings it.
	pics.hold = false
	Portraits.remove("ddb-6")
	s6.rebuild()
	await _frames(2)
	s6._portrait_menu()
	await _frames(2)
	_tap_text(s6, "Use D&D Beyond's picture")
	await _frames(4)
	ok("6. no picture on the device: the row is on and brings it back", [pics.asked.size(), FileAccess.get_file_as_bytes(Portraits.path_for("ddb-6")) == pics.bytes] == [3, true], [pics.asked, _texts(s6)])
	# A link the app can't download from: nothing asked, the picture kept, said.
	smp.identity["avatarUrl"] = "http://127.0.0.1:9/sample.jpeg"
	smp.display["portrait"] = "own"
	var kept6 := FileAccess.get_file_as_bytes(Portraits.path_for("ddb-6"))
	s6._portrait_menu()
	await _frames(2)
	_tap_text(s6, "Use D&D Beyond's picture")
	await _frames(4)
	ok("6. a link it can't download from: nothing asked, the picture kept, said", [pics.asked.size(), FileAccess.get_file_as_bytes(Portraits.path_for("ddb-6")) == kept6, kept6.size() > 0,
		str(smp.display.portrait), _said(s6, "can't download the picture from that link")] == [3, true, true, "own", true], [pics.asked, _texts(s6)])
	s6.queue_free()
	ff6.free()  # never asked, so never put in the tree
	await _frames()

	# ---- 7. the sheet closed before the picture came: D&D Beyond's is still the one ----
	# The picture landed, but the sheet that set "D&D Beyond's" on it was gone, so the file still
	# said "own" or "initials" (2026-12-20). The app's own downloader, its network cut out.
	var held := HeldPics.new()
	root.add_child(held)
	Portraits._one = held
	var grn := Image.create(8, 8, false, Image.FORMAT_RGB8)
	grn.fill(Color.GREEN)
	var grn_png := grn.save_png_to_buffer()
	# "Use D&D Beyond's picture" (the sample), over the player's own picture.
	var c7 := _char("ddb-7", "Sam Two")
	c7.identity["avatarUrl"] = "https://127.0.0.1:9/seven.jpeg"
	c7["meta"] = {"rules": "2014", "source": "dndbeyond", "sourceId": 100000001.0, "sample": true}
	c7.display["pictureAsked"] = true
	c7.display["portrait"] = "own"
	Portraits.save_bytes("ddb-7", blue.save_png_to_buffer())
	st.save(c7)
	var s7 = Sheet.new().setup(c7, st)
	s7.size = Vector2(412, 915)
	root.add_child(s7)
	await _frames(3)
	s7._portrait_menu()
	await _frames(2)
	_tap_text(s7, "Use D&D Beyond's picture")
	await _frames(2)
	ok("7. Use D&D Beyond's picture: on its way", held._queue.size() == 1, held._queue)
	# Tapped again while it's on its way: said, not asked twice.
	s7._portrait_menu()
	await _frames(2)
	_tap_text(s7, "Use D&D Beyond's picture")
	await _frames(2)
	ok("7. tapped again on its way: still getting it, said", [held._queue.size(), _said(s7, "Still getting the picture")] == [1, true], [held._queue, _texts(s7)])
	s7.queue_free()  # back to the list
	await _frames(2)
	held.land(grn_png)
	await _frames(2)
	var f7 = st.get_character("ddb-7")
	ok("7. closed before it came: the picture, and D&D Beyond's the one in the file", [FileAccess.get_file_as_bytes(Portraits.path_for("ddb-7")) == grn_png,
		str(U.dg(f7, "display").get("portrait", "?")) if f7 != null else "?", str(U.dg(f7, "identity").get("avatarUrl", "")) if f7 != null else ""]
		== [true, "", "https://127.0.0.1:9/seven.jpeg"], f7.display if f7 != null else null)
	# "From D&D Beyond" (linked), over the initials; closed, and opened again before it came.
	var c8 := _char("ddb-8", "Lin Ked")
	c8.identity["avatarUrl"] = null
	c8["meta"] = {"rules": "2014", "source": "dndbeyond", "sourceId": 888888.0}
	c8.display["pictureAsked"] = true
	c8.display["portrait"] = "initials"
	st.save(c8)
	var s8 = Sheet.new().setup(c8, st)
	s8.size = Vector2(412, 915)
	var ff8 := FakeFetch.new()
	ff8.answer = {"identity": {"name": "Lin Ked", "avatarUrl": "https://127.0.0.1:9/eight.jpeg"}}
	s8.set("ddb_fetch", ff8)
	root.add_child(s8)
	await _frames(3)
	s8._portrait_menu()
	await _frames(2)
	_tap_text(s8, "From D&D Beyond")
	await _frames(3)
	ok("7. From D&D Beyond: asked, the picture on its way", [ff8.asked, held._queue.size()] == [["888888"], 1], [ff8.asked, held._queue])
	s8._portrait_menu()
	await _frames(2)
	_tap_text(s8, "From D&D Beyond")
	await _frames(3)
	ok("7. From D&D Beyond again on its way: still getting it, said", [ff8.asked.size(), held._queue.size(), _said(s8, "Still getting the picture")] == [1, 1, true], [ff8.asked, _texts(s8)])
	s8.queue_free()
	await _frames(2)
	var s8b = Sheet.new().setup(st.get_character("ddb-8"), st)  # opened again from the list
	s8b.size = Vector2(412, 915)
	root.add_child(s8b)
	await _frames(3)
	held.land(grn_png)
	await _frames(3)
	var f8 = st.get_character("ddb-8")
	ok("7. it came: in the file, and on the sheet opened again", [FileAccess.get_file_as_bytes(Portraits.path_for("ddb-8")) == grn_png,
		str(U.dg(f8, "display").get("portrait", "?")), str(U.dg(f8, "identity").get("avatarUrl", "")), str(U.dg(s8b.ch, "display").get("portrait", "?"))]
		== [true, "", "https://127.0.0.1:9/eight.jpeg", ""], [f8.display, s8b.ch.display])
	s8b._changed()  # its next save
	ok("7. that sheet's next save keeps it", str(U.dg(st.get_character("ddb-8"), "display").get("portrait", "?")) == "", st.get_character("ddb-8").display)
	s8b.queue_free()
	# Failed with the sheet closed: nothing changes.
	c7 = st.get_character("ddb-7")
	c7.display["portrait"] = "own"
	Portraits.save_bytes("ddb-7", blue.save_png_to_buffer())
	st.save(c7)
	var s9 = Sheet.new().setup(c7, st)
	s9.size = Vector2(412, 915)
	root.add_child(s9)
	await _frames(3)
	s9._portrait_menu()
	await _frames(2)
	_tap_text(s9, "Use D&D Beyond's picture")
	await _frames(2)
	s9.queue_free()
	await _frames(2)
	held.land(PackedByteArray())
	await _frames(2)
	ok("7. failed with the sheet closed: the own picture and its choice kept", [held._queue.size(), FileAccess.get_file_as_bytes(Portraits.path_for("ddb-7")) == blue.save_png_to_buffer(),
		str(U.dg(st.get_character("ddb-7"), "display").get("portrait", "?"))] == [0, true, "own"], st.get_character("ddb-7").display)
	Portraits._one = dl
	held.queue_free()
	pics.queue_free()
	await _frames()

	print("portrait_late: %d failed" % fails)
	quit(1 if fails else 0)
