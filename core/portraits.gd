# Character portraits: one image per character in user://portraits/<id>.img, downloaded once
# from the character's link (D&D Beyond's avatarUrl) or chosen by the player. Never bundled
# with the app. Sent only to the player's own computer, through Plasma LLM, into the
# character's folder so its agent can see it (the user, 2026-12-05: "yes to sending portraits").
extends Node

signal finished(id: String, ok: bool)

static var dir := "user://portraits"
static var _cache := {}  # id → texture (or null: none)

static func path_for(id: String) -> String:
	return dir.path_join(id + ".img")

# The portrait as a texture, or null when the character has none yet.
static func texture(id: String) -> Texture2D:
	# A portrait changes only through the app (save_bytes, remove), which forgets the kept one, so
	# the disk is read once per character, not on every frame the map draws (the user, 2026-12-07).
	if _cache.has(id):
		return _cache[id]
	var p := path_for(id)
	var img := image_from_bytes(FileAccess.get_file_as_bytes(p)) if FileAccess.file_exists(p) else null
	var tex: Texture2D = ImageTexture.create_from_image(img) if img != null else null
	_cache[id] = tex
	return tex

# A picture for a character who has no file of their own, for as long as they're here: the test party
# (core/play_test.gd). null takes it back.
static func lend(id: String, tex: Texture2D) -> void:
	if tex != null:
		_cache[id] = tex
	else:
		_cache.erase(id)

# The character's portrait file gone (the sheet's Initials, or before downloading again).
static func remove(id: String) -> void:
	DirAccess.remove_absolute(path_for(id))
	_cache.erase(id)

# PNG, JPEG or WebP, by the file's first bytes (D&D Beyond's content type isn't reliable). Upright, as the camera held it.
# side: at most this long (0: as it is). Made small before it's turned, so there's less to turn; then it has the meta "cut".
static func image_from_bytes(b: PackedByteArray, side := 0, how := Image.INTERPOLATE_LANCZOS) -> Image:
	if b.size() < 12:
		return null
	var img := Image.new()
	var err := ERR_FILE_UNRECOGNIZED
	if b[0] == 0x89 and b[1] == 0x50:
		err = img.load_png_from_buffer(b)
	elif b[0] == 0xFF and b[1] == 0xD8:
		err = img.load_jpg_from_buffer(b)
	elif b.slice(0, 4).get_string_from_ascii() == "RIFF" and b.slice(8, 12).get_string_from_ascii() == "WEBP":
		err = img.load_webp_from_buffer(b)
	if err != OK or img.is_empty():
		return null
	var k := float(side) / maxi(img.get_width(), img.get_height())
	if side > 0 and k < 1.0:
		img.resize(maxi(1, int(img.get_width() * k)), maxi(1, int(img.get_height() * k)), how)
		img.set_meta("cut", true)
	match turned(b):
		3: img.rotate_180()
		6: _quarter(img, true)
		8: _quarter(img, false)
	return img

# A quarter turn to the right or the left, a column at a time: Godot's own goes dot by dot, 0.6 s for a 12 MP photo on the
# laptop, this 0.1 (2026-12-26).
static func _quarter(img: Image, right: bool) -> void:
	var w := img.get_width()
	var h := img.get_height()
	if right:
		img.flip_y()
	else:
		img.flip_x()
	var out := PackedByteArray()
	for x in w:
		out.append_array(img.get_region(Rect2i(x, 0, 1, h)).get_data())
	img.set_data(h, w, false, img.get_format(), out)

# How a phone's camera held the picture (EXIF's orientation, 1 to 8; 1 when it doesn't say): Godot
# reads the dots as stored, so a photo taken upright came out on its side.
static func turned(b: PackedByteArray) -> int:
	if b.size() < 4 or b[0] != 0xFF or b[1] != 0xD8:
		return 1
	var i := 2
	while i + 4 <= b.size() and b[i] == 0xFF and b[i + 1] != 0xDA:
		var n := (b[i + 2] << 8) | b[i + 3]
		if b[i + 1] == 0xE1 and i + 18 <= b.size() and b.slice(i + 4, i + 8).get_string_from_ascii() == "Exif":
			var at := i + 10  # the TIFF part: its byte order, then where the first list of tags is
			var end := mini(i + 2 + n, b.size())
			var little := b[at] == 0x49
			var num := func(p: int, len_: int) -> int:
				var v := 0
				for k in len_:
					if p + k < end:
						v |= b[p + k] << (8 * (k if little else len_ - 1 - k))
				return v
			var dir_ := at + int(num.call(at + 4, 4))
			for k in mini(int(num.call(dir_, 2)), 200):
				var tag := dir_ + 2 + k * 12
				if tag + 12 <= end and num.call(tag, 2) == 0x0112:
					return clampi(num.call(tag + 8, 2), 1, 8)
			return 1
		i += 2 + maxi(2, n)
	return 1

# Save picture bytes as the character's portrait (after checking they are an image).
# Large pictures are scaled down to 400 px (D&D Beyond sometimes sends the full upload).
static func save_bytes(id: String, b: PackedByteArray) -> bool:
	var img := image_from_bytes(b, 400)
	if img == null:
		return false
	if img.has_meta("cut") or turned(b) != 1:  # (a photo on its side is kept upright: the agent reads the file)
		b = img.save_png_to_buffer()
	DirAccess.make_dir_recursive_absolute(dir)
	var f := FileAccess.open(path_for(id), FileAccess.WRITE)
	if f == null:
		return false
	f.store_buffer(b)
	f.close()
	_cache.erase(id)
	return true

# A 300 px square version of a D&D Beyond avatar link (their links carry the size as a query).
static func sized_url(url: String) -> String:
	return url.split("?")[0] + "?width=300&height=300&fit=crop&quality=95"

var _http: HTTPRequest
var _queue: Array = []  # [id, url]

static var _one: Node = null

# The app's own downloader, under the root: a download outlives the screen that asked for it (the
# user, 2026-12-14: a character imported from a link opened its sheet at once, the list went, and
# the picture's download with it; it came only with a refresh from the list).
static func downloads(tree: SceneTree) -> Node:
	if is_instance_valid(_one):
		return _one
	var d = tree.root.get_node_or_null("PortraitDownloads")
	if d == null:
		d = load("res://core/portraits.gd").new()
		d.name = "PortraitDownloads"
		tree.root.add_child.call_deferred(d)  # the root may be busy adding the first screen
	_one = d
	return d

# Download a portrait in the background; finished(id, ok) when done.
func fetch(id: String, url: String) -> void:
	if url == "" or not url.begins_with("https://"):
		return
	var u := sized_url(url)
	if _queue.any(func(q): return q[0] == id and q[1] == u):
		return
	_queue.append([id, u])
	if _queue.size() == 1 and is_inside_tree():
		_next()

func _ready() -> void:
	if not _queue.is_empty():  # asked before it was in the tree
		_next()

func _next() -> void:
	if _queue.is_empty():
		return
	if _http == null:
		_http = HTTPRequest.new()
		_http.timeout = 30.0
		_http.body_size_limit = 8 * 1024 * 1024
		add_child(_http)
		_http.request_completed.connect(_on_done)
	if _http.request(_queue[0][1], ["User-Agent: CharacterCompanion/0.1"]) != OK:
		_finish(false)

func _on_done(result: int, code: int, _h: PackedStringArray, body: PackedByteArray) -> void:
	_finish(result == HTTPRequest.RESULT_SUCCESS and code == 200 and save_bytes(_queue[0][0], body))

func _finish(ok: bool) -> void:
	var q: Array = _queue.pop_front()
	var id: String = q[0]
	var then = _then.get(id)
	if then != null and sized_url(then.url) == q[1]:  # not another download for the same character
		_then.erase(id)
		if ok:
			_ddb_on(id, then.url, then.store)
	if ok:
		load("res://core/backup.gd").pic_came(id)  # the copy for after an uninstall gets it too
	finished.emit(id, ok)
	_next()

# What a sheet's "From D&D Beyond" or "Use D&D Beyond's picture" (ui/sheet.gd _ddb_download) is
# for, besides the picture: id → {url, store}. When it lands, D&D Beyond's is the picture, set
# here and not by the sheet, which may be gone by then: closed before it came, the picture landed
# and the file still said "own" or "initials" (2026-12-20).
static var _then := {}

static func ddb_then(id: String, url: String, store) -> void:
	_then[id] = {"url": url, "store": store}

# D&D Beyond's picture is the one: its link kept (the list's Refresh then sees no new link: no
# second download), and not the player's own or the initials.
static func mark_ddb(ch: Dictionary, url: String) -> void:
	if ch.get("identity") is Dictionary:
		ch.identity["avatarUrl"] = url
	if not (ch.get("display") is Dictionary):
		ch["display"] = {}
	ch.display["portrait"] = ""

# In the character's file, and on every sheet open on it (ui/sheet.gd ddb_picture_on), whose next
# save would write the old choice back: one opened again before it came, or the same character
# shown again after the screen turned.
func _ddb_on(id: String, url: String, store) -> void:
	var c = store.get_character(id) if store != null else null
	if c is Dictionary:
		mark_ddb(c, url)
		store.save(c)
	if is_inside_tree():
		get_tree().call_group("cc_sheets", "ddb_picture_on", id, url)
