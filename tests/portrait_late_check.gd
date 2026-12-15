# A character imported from a link gets its picture (the user, 2026-12-14: imported by a D&D
# Beyond public link, the sheet came without the avatar; only the list's refresh brought it). The
# import opened the sheet at once, the list went, and the picture's download with it.
#   godot --headless --path app -s res://tests/portrait_late_check.gd -- OUTDIR
extends SceneTree

const Storage := preload("res://core/storage.gd")
const Portraits := preload("res://core/portraits.gd")
const Roster := preload("res://ui/roster.gd")
const Sheet := preload("res://ui/sheet.gd")
const BackRule := preload("res://ui/back_rule.gd")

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

	print("portrait_late: %d failed" % fails)
	quit(1 if fails else 0)
