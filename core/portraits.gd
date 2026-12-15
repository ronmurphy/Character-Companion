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

# The character's portrait file gone (the sheet's Initials, or before downloading again).
static func remove(id: String) -> void:
	DirAccess.remove_absolute(path_for(id))
	_cache.erase(id)

# PNG, JPEG or WebP, by the file's first bytes (D&D Beyond's content type isn't reliable).
static func image_from_bytes(b: PackedByteArray) -> Image:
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
	return img if err == OK and not img.is_empty() else null

# Save picture bytes as the character's portrait (after checking they are an image).
# Large pictures are scaled down to 400 px (D&D Beyond sometimes sends the full upload).
static func save_bytes(id: String, b: PackedByteArray) -> bool:
	var img := image_from_bytes(b)
	if img == null:
		return false
	if maxi(img.get_width(), img.get_height()) > 400:
		var k := 400.0 / maxi(img.get_width(), img.get_height())
		img.resize(int(img.get_width() * k), int(img.get_height() * k), Image.INTERPOLATE_LANCZOS)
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
	var id: String = _queue.pop_front()[0]
	if ok:
		load("res://core/backup.gd").pic_came(id)  # the copy for after an uninstall gets it too
	finished.emit(id, ok)
	_next()
