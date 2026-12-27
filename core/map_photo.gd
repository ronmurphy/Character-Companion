# A battle map from a photo of the table's map (the players photograph it at the end of a session).
# The maths and files behind ui/map_photo.gd: where photos are kept, the photo lists for the
# mini browser, the four edges → corners, the perspective (homography) used to straighten it,
# and the saved map's record on the character (ch.maps, newest first).
# Photos are ordinary JPEGs in Documents/CharacterCompanion/Maps, so the player can see and copy
# them; Android lets the app write there, but not into Pictures or DCIM (tested 2026-12-05).
# Files never go through the agent: the computer gets them over Tailscale (plasma_link put_file).
extends RefCounted

const U := preload("res://core/util.gd")
const Portraits := preload("res://core/portraits.gd")

const PHOTO_EXT := ["jpg", "jpeg", "png", "webp"]

static var own_maps := "user://maps"  # tests use their own

# Writes a map picture that came from elsewhere (the table's host, the DM, the computer) into dir,
# the maps folder; when that can't take it, into the app's own folder. Android hides another
# install's files, so after a reinstall a map from before, sent again under the same name, can't be
# written over (the phone, 2026-12-14: the laptop's map never came, "The DM hasn't put a map on the
# table yet"; the old install's copy of it was still in Documents). The path written, or "".
static func write_received(dir: String, file: String, bytes: PackedByteArray) -> String:
	for d in [dir, own_maps]:
		DirAccess.make_dir_recursive_absolute(d)
		var p: String = d.path_join(file)
		var f := FileAccess.open(p, FileAccess.WRITE)
		if f != null:
			f.store_buffer(bytes)
			f.close()
			return p
	return ""

# Where a received map is now: the maps folder's, else the app's own (write_received).
static func received_path(dir: String, file: String) -> String:
	var p := dir.path_join(file)
	if not FileAccess.file_exists(p) and FileAccess.file_exists(own_maps.path_join(file)):
		return own_maps.path_join(file)
	return p

# ---------- folders and files ----------

static func maps_dir() -> String:
	return OS.get_system_dir(OS.SYSTEM_DIR_DOCUMENTS).path_join("CharacterCompanion").path_join("Maps")

static func camera_dir() -> String:
	return OS.get_system_dir(OS.SYSTEM_DIR_DCIM).path_join("Camera")

# "Sela Nightbloom" + time → "Sela Nightbloom 2026-12-05 2014" (no characters a file system dislikes).
static func base_name(char_name: String, unix: float = -1.0) -> String:
	if unix < 0:
		unix = Time.get_unix_time_from_system()
	var d := Time.get_datetime_dict_from_unix_time(int(unix + Time.get_time_zone_from_system().bias * 60))
	var safe := ""
	for c in char_name.strip_edges():
		safe += c if not (c in "\\/:*?\"<>|") else "-"
	if safe == "":
		safe = "Map"
	return "%s %04d-%02d-%02d %02d%02d" % [safe, d.year, d.month, d.day, d.hour, d.minute]

# A free path in dir for name + ext ("… 2014.jpg", then "… 2014 (2).jpg").
static func free_path(dir: String, name: String, ext := "jpg") -> String:
	var p := dir.path_join(name + "." + ext)
	var n := 2
	while FileAccess.file_exists(p):
		p = dir.path_join("%s (%d).%s" % [name, n, ext])
		n += 1
	return p

# Saves a photo as a JPEG in the maps folder; returns its path, or "" if it couldn't.
static func save_photo(img: Image, char_name: String, suffix := "", quality := 0.9) -> String:
	var dir := maps_dir()
	DirAccess.make_dir_recursive_absolute(dir)
	var p := free_path(dir, base_name(char_name) + suffix)
	return p if img.save_jpg(p, quality) == OK else ""

# The picture files in dir, newest first: [{path, name, mtime}], at most `limit` (0 = all).
static func list_photos(dir: String, limit := 0) -> Array:
	var out := []
	if not DirAccess.dir_exists_absolute(dir):
		return out  # none (a laptop has no Pictures/Camera: an error in the log each time, 2026-12-21)
	for f in DirAccess.get_files_at(dir):
		if f.begins_with(".") or not (f.get_extension().to_lower() in PHOTO_EXT):
			continue
		var p := dir.path_join(f)
		out.append({"path": p, "name": f, "mtime": FileAccess.get_modified_time(p)})
	out.sort_custom(func(a, b): return a.mtime > b.mtime or (a.mtime == b.mtime and a.name > b.name))
	return out.slice(0, limit) if limit > 0 else out

# A small copy of a picture for the browser's grid (longest side `side` pixels).
static func thumbnail(path: String, side := 256) -> Image:
	var img := Portraits.image_from_bytes(FileAccess.get_file_as_bytes(path))
	if img == null:
		return null
	var k := float(side) / maxf(img.get_width(), img.get_height())
	if k < 1.0:
		img.resize(maxi(1, int(img.get_width() * k)), maxi(1, int(img.get_height() * k)), Image.INTERPOLATE_BILINEAR)
	return img

# ---------- edges and corners ----------
# Corners are in the photo's pixels, clockwise from the top-left of the map: TL, TR, BR, BL.
# Each edge is a line through two points; the corners are where neighbouring edges meet, so a
# corner under a notebook needs no dot of its own.

# The edges (as point pairs) for four corners: top, right, bottom, left.
static func edges_from_corners(c: Array) -> Array:
	return [[c[0], c[1]], [c[1], c[2]], [c[2], c[3]], [c[3], c[0]]]

# Where two lines (each two points) cross; null when they're parallel.
static func intersect(a: Array, b: Array):
	var p: Vector2 = a[0]
	var r: Vector2 = a[1] - a[0]
	var q: Vector2 = b[0]
	var s: Vector2 = b[1] - b[0]
	var den := r.cross(s)
	if absf(den) < 1e-9:
		return null
	return p + r * ((q - p).cross(s) / den)

# The four corners for four edges (top, right, bottom, left); [] if two neighbours are parallel.
static func corners_from_edges(e: Array) -> Array:
	var out := []
	for pair in [[3, 0], [0, 1], [1, 2], [2, 3]]:
		var x = intersect(e[pair[0]], e[pair[1]])
		if x == null:
			return []
		out.append(x)
	return out

# A fair first outline before anyone drags: an inset rectangle on the photo.
static func default_corners(w: float, h: float) -> Array:
	return [Vector2(w * 0.12, h * 0.12), Vector2(w * 0.88, h * 0.12), Vector2(w * 0.88, h * 0.88), Vector2(w * 0.12, h * 0.88)]

# True when the four corners make a convex quadrilateral, in order (not twisted).
static func is_convex(c: Array) -> bool:
	if c.size() != 4:
		return false
	var sg := 0.0
	for i in 4:
		var z: float = (c[(i + 1) % 4] - c[i]).cross(c[(i + 2) % 4] - c[(i + 1) % 4])
		if absf(z) < 1e-6:
			return false
		if sg == 0.0:
			sg = signf(z)
		elif signf(z) != sg:
			return false
	return true

# The straightened map's width : height, guessed from the outline (the average length of the
# opposite edges). Perspective makes it approximate; fitting the grid settles it.
static func guess_aspect(c: Array) -> float:
	var w: float = (c[0].distance_to(c[1]) + c[3].distance_to(c[2])) * 0.5
	var h: float = (c[0].distance_to(c[3]) + c[1].distance_to(c[2])) * 0.5
	return w / maxf(1.0, h)

# ---------- the homography ----------

# The 3×3 matrix (9 floats, row by row) taking the points `from` to `to` (four each).
# Empty when the points are degenerate.
static func homography(from: Array, to: Array) -> PackedFloat64Array:
	var a := []
	for i in 4:
		var x: float = from[i].x
		var y: float = from[i].y
		var u: float = to[i].x
		var v: float = to[i].y
		a.append([x, y, 1.0, 0.0, 0.0, 0.0, -u * x, -u * y, u])
		a.append([0.0, 0.0, 0.0, x, y, 1.0, -v * x, -v * y, v])
	# Gaussian elimination with partial pivoting on the 8×9 augmented matrix.
	for col in 8:
		var piv := col
		for r in range(col + 1, 8):
			if absf(a[r][col]) > absf(a[piv][col]):
				piv = r
		if absf(a[piv][col]) < 1e-12:
			return PackedFloat64Array()
		var tmp = a[col]
		a[col] = a[piv]
		a[piv] = tmp
		for r in 8:
			if r != col:
				var f: float = a[r][col] / a[col][col]
				if f != 0.0:
					for k in range(col, 9):
						a[r][k] -= f * a[col][k]
	var h := PackedFloat64Array()
	for r in 8:
		h.append(a[r][8] / a[r][r])
	h.append(1.0)
	return h

static func apply(h: PackedFloat64Array, p: Vector2) -> Vector2:
	var w := h[6] * p.x + h[7] * p.y + h[8]
	return Vector2((h[0] * p.x + h[1] * p.y + h[2]) / w, (h[3] * p.x + h[4] * p.y + h[5]) / w)

# The matrix for the straightening shader: from the output's UV (0..1) to the photo's UV.
static func uv_matrix(corners: Array, photo_size: Vector2) -> PackedFloat64Array:
	var src := []
	for c in corners:
		src.append(Vector2(c.x / photo_size.x, c.y / photo_size.y))
	return homography([Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)], src)

# As a Basis for the shader's mat3 (columns), since shaders take no float arrays of 9.
static func uv_basis(h: PackedFloat64Array) -> Basis:
	return Basis(Vector3(h[0], h[3], h[6]), Vector3(h[1], h[4], h[7]), Vector3(h[2], h[5], h[8]))

const WARP_SHADER := """shader_type canvas_item;
uniform sampler2D photo : filter_linear_mipmap;
uniform mat3 h;
void fragment() {
	vec3 p = h * vec3(UV, 1.0);
	vec2 uv = p.xy / p.z;
	COLOR = (uv.x < 0.0 || uv.y < 0.0 || uv.x > 1.0 || uv.y > 1.0) ? vec4(0.0, 0.0, 0.0, 1.0) : vec4(texture(photo, uv).rgb, 1.0);
}"""

static func warp_material(tex: Texture2D, corners: Array) -> ShaderMaterial:
	var sh := Shader.new()
	sh.code = WARP_SHADER
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("photo", tex)
	m.set_shader_parameter("h", uv_basis(uv_matrix(corners, tex.get_size())))
	return m

# The straightened picture's size: longest side `side`, with the given width : height.
static func out_size(aspect: float, side := 2048) -> Vector2i:
	aspect = clampf(aspect, 0.2, 5.0)
	return Vector2i(side, maxi(1, int(side / aspect))) if aspect >= 1.0 else Vector2i(maxi(1, int(side * aspect)), side)

# ---------- the grid ----------
# The grid is one square, in the straightened map's 0..1 coordinates ({x, y, w, h}): every other
# square repeats it across the map. Squares across = 1 / w, down = 1 / h (partial at the edges).

static func grid_counts(sq: Dictionary) -> Vector2i:
	return Vector2i(maxi(1, roundi(1.0 / maxf(0.001, float(sq.w)))), maxi(1, roundi(1.0 / maxf(0.001, float(sq.h)))))

# The square resized so the map has `n` squares across (or down), keeping its top-left.
static func grid_with_count(sq: Dictionary, n: int, across: bool) -> Dictionary:
	var out := sq.duplicate()
	out["w" if across else "h"] = 1.0 / maxi(1, n)
	return out

# A first grid, to adjust: about 36 squares along the longer side (a common battle mat is 36 × 24),
# a number that comes out whole both ways where there's one near (4:3 → 36 × 27, 16:9 → 32 × 18).
static func default_grid(aspect: float) -> Dictionary:
	aspect = clampf(aspect, 0.2, 5.0)
	var ratio := maxf(aspect, 1.0 / aspect)
	var long := 36
	for d in [0, 1, -1, 2, -2, 3, -3, 4, -4, 5, -5, 6, -6]:
		if absf((36 + d) / ratio - roundf((36 + d) / ratio)) < 0.04:
			long = 36 + d
			break
	return square_grid({"x": 0.0, "y": 0.0}, long, aspect >= 1.0, aspect)

# The grid with `n` squares across (or down) and as many the other way as keeps them square on a
# picture of this width : height. Setting the two apart squeezed the user's Tavern, a 4:3 picture
# saved as 43 × 37 (2026-12-21); the user's pick A, mockups/shots/app/grid-fit-options.jpg.
static func square_grid(sq: Dictionary, n: int, across: bool, aspect: float) -> Dictionary:
	var out := grid_with_count(sq, n, across)
	if across:
		out["h"] = float(out.w) * aspect
	else:
		out["w"] = float(out.h) / aspect
	return out

# How much taller the map is saved to make this grid's squares square (1: not at all).
static func stretch(sq: Dictionary, aspect: float) -> float:
	return float(sq.w) * aspect / maxf(0.0001, float(sq.h))

# The same grid by its square nearest the picture's top-left corner: the map's first square. The
# gold square may be put anywhere, and the map's squares are counted from there.
static func grid_home(sq: Dictionary) -> Dictionary:
	var out := sq.duplicate()
	out.x = float(sq.x) - roundf(float(sq.x) / float(sq.w)) * float(sq.w)
	out.y = float(sq.y) - roundf(float(sq.y) / float(sq.h)) * float(sq.h)
	return out

# Whether the map is a flat picture (its corners make an upright rectangle), so its shape is known
# for sure; a photo taken at an angle only gives a guess.
static func is_flat(c: Array, size: Vector2) -> bool:
	if c.size() != 4:
		return false
	var off := maxf(maxf(absf(c[0].y - c[1].y), absf(c[3].y - c[2].y)) / maxf(1.0, size.y), maxf(absf(c[0].x - c[3].x), absf(c[1].x - c[2].x)) / maxf(1.0, size.x))
	return off < 0.006

# ---------- the record on the character ----------

# Adds a saved map to ch.maps (newest first, at most 20 kept) and returns the record.
static func add_map(ch: Dictionary, photo_path: String, map_path: String, corners: Array, photo_size: Vector2, sq: Dictionary) -> Dictionary:
	if not (ch.get("maps") is Array):
		ch["maps"] = []
	var cs := []
	for c in corners:
		cs.append([snappedf(c.x / photo_size.x, 0.0001), snappedf(c.y / photo_size.y, 0.0001)])
	var n := grid_counts(sq)
	var rec := {"photo": photo_path, "map": map_path, "corners": cs, "grid": {"x": sq.x, "y": sq.y, "w": sq.w, "h": sq.h, "across": n.x, "down": n.y},
		"at": Time.get_datetime_string_from_system(false, true)}
	ch.maps.push_front(rec)
	if ch.maps.size() > MAPS_KEPT:
		ch.maps.resize(MAPS_KEPT)
	return rec

const MAPS_KEPT := 20

# How many feet one square is (the user, 2026-12-06: asked when a map is made; 5 unless set).
static func feet(rec: Dictionary) -> int:
	var g = rec.get("grid", {})
	var f: int = int(g.get("feet", 5)) if g is Dictionary else 5
	return f if f >= 1 else 5

# ---------- the same maps on every device (over Tailscale) ----------
# The character's folder on the computer has Maps/<file>.jpg and Maps/maps.json, the list of
# them: [{file, grid, at, …}], newest first. A device sends the maps it has that the list
# lacks, fetches the ones it lacks, and writes the list back with both. The JPEGs go by
# plasma_link's put_file/get_file, never through the agent.
const SYNC_DIR := "Maps"
const SYNC_LIST := "Maps/maps.json"

# A map's file name, the key that's the same on every device.
static func map_file(rec: Dictionary) -> String:
	return str(rec.get("map", rec.get("file", ""))).get_file()

# What a map record looks like in maps.json: no device's own paths.
static func shared_record(rec: Dictionary) -> Dictionary:
	var out := rec.duplicate(true)
	out.erase("map")
	out.erase("photo")  # the photo stays on the device that took it
	out["file"] = map_file(rec)
	return out

# What only the DM's own devices keep of a map (core/map_prep.gd: the map's list of creatures, its
# encounters, its loot tables, its NPCs; ui/map_notes.gd: the DM's notes on it): never sent to the table's
# players (Antigravity's review, 2026-12-13). Its name too (ui/map_view.gd Rename; the user's pick A,
# 2026-12-21, mockups/shots/app/map-name-options.jpg): "The trap room" would give the surprise away, so the
# players' bar keeps the date. And what a play test puts back at its end (core/play_test.gd keep): it names
# every monster and door as they were.
const DM_ONLY := ["roster", "encounters", "loot", "dm_notes", "npcs", "name", "test_was"]

# A map record as the table's players get it: shared_record without the DM's own lists.
static func table_record(rec: Dictionary) -> Dictionary:
	var out := shared_record(rec)
	for k in DM_ONLY:
		out.erase(k)
	return out

# A record from maps.json, saved here at local_path.
static func local_record(shared: Dictionary, local_path: String) -> Dictionary:
	var out := shared.duplicate(true)
	out.erase("file")
	out["map"] = local_path
	out["photo"] = ""
	return out

# {send: [local records the computer lacks], fetch: [shared records this device lacks],
#  list: the merged maps.json, newest first, at most MAPS_KEPT}.
# removed: the files the player took off this device's list (the user, 2026-12-07): never fetched again.
static func sync_plan(local: Array, remote: Array, removed: Array = []) -> Dictionary:
	var there := {}
	for r in remote:
		if r is Dictionary and map_file(r) != "":
			there[map_file(r)] = r
	var here := {}
	var send := []
	for r in local:
		if r is Dictionary and map_file(r) != "":
			here[map_file(r)] = r
			if not there.has(map_file(r)):
				send.append(r)
	var fetch := []
	var update := []  # in both, edited later there (tokens moved on another device)
	var merged := {}
	for k in there:
		merged[k] = there[k]
		if not here.has(k):
			if not (k in removed):
				fetch.append(there[k])
		elif str(here[k].get("edited", "")) > str(there[k].get("edited", "")):
			merged[k] = shared_record(here[k])
		elif str(there[k].get("edited", "")) > str(here[k].get("edited", "")):
			update.append(there[k])
	for k in here:
		if not merged.has(k):
			merged[k] = shared_record(here[k])
	var list: Array = merged.values()
	list.sort_custom(func(a, b): return str(a.get("at", "")) > str(b.get("at", "")))
	if list.size() > MAPS_KEPT:
		list.resize(MAPS_KEPT)
	var kept := {}
	for r in list:
		kept[map_file(r)] = true
	return {"send": send.filter(func(r): return kept.has(map_file(r))),
		"fetch": fetch.filter(func(r): return kept.has(map_file(r))), "update": update, "list": list}

# A map's record changed on another device: take its tokens, grid and so on, keeping this
# device's own paths.
static func take_update(ch: Dictionary, shared: Dictionary) -> void:
	for i in (ch.get("maps", []) as Array).size():
		var r = ch.maps[i]
		if r is Dictionary and map_file(r) == map_file(shared):
			ch.maps[i] = local_record(shared, str(r.get("map", "")))
			ch.maps[i]["photo"] = str(r.get("photo", ""))
			return

# Marks a map's record as changed now (tokens, grid), so the newer copy wins on the other devices.
static func touch(rec: Dictionary) -> void:
	rec["edited"] = Time.get_datetime_string_from_system(true, true) + "Z"

# ---------- the agent finds the border ----------
# The agent reads the photo on its own computer (sent over Tailscale, or saved in its folder
# here), never through the chat; it answers with one line the app reads.

static func border_prompt(where: String) -> String:
	return ("[The app asks] The player took a photo of the table's battle map, at an angle: %s. Open it with your file-reading tool and find the four corners of the printed map (the map area itself, not the table, and not a white margin around it). " +
		"A corner may be covered (a box, a notebook): then follow the two edges you can see to where they would meet. " +
		"Answer with these lines, all positions as fractions of the photo's width and height (0 to 1, from the photo's top-left):\n" +
		"CORNERS x,y x,y x,y x,y\n" +
		"  the map's top-left, top-right, bottom-right, bottom-left as seen in the photo.\n" +
		"GRID across down\n" +
		"  how many printed squares the whole map has along its top edge (top-left to top-right) and down its left edge, counting part squares at the edges as squares; write GRID ? if you can't count them.\n" +
		"FIGURE x,y left,top,right,bottom name\n" +
		"  one line for each figure (miniature, token or die standing for a creature) on the map: x,y is where its base touches the map (the middle of the base), then the box around the whole figure, then a short name with its main colour (\"pink wizard\", \"grey knight\"). No FIGURE lines if there are none.\n" +
		"Then one short sentence for the player: what covered a corner, if anything, and anything unsure about the grid or the figures.") % where

# Counting on the straightened map: seen from straight above, squares several times bigger than
# in the table photo (the user's test, 2026-12-05: "too small to tell apart at this size").
static func count_prompt(where: String) -> String:
	return ("[The app asks] This is the table's battle map, already straightened (seen from straight above; the picture's edges are the map's edges): %s. Open it with your file-reading tool and count the printed grid squares. " +
		"Answer with these lines, positions as fractions of the picture's width and height (0 to 1, from its top-left):\n" +
		"GRID across down\n" +
		"  the squares along the whole top edge and down the whole left edge, counting part squares at the edges. If you can't count them exactly, give your best guess with a question mark after it (GRID 37 21 ?), for instance from the size of the figures' bases (one square each).\n" +
		"FIRST x,y\n" +
		"  the top-left corner of one whole printed square near the map's top-left, where two grid lines cross.\n" +
		"Then one short sentence for the player: how sure you are, and anything that made it hard.") % where

# Whether the agent's GRID line was a guess ("GRID 37 21 ?").
static func grid_is_guess(text: String) -> bool:
	return RegEx.create_from_string("GRID:?\\s+\\d+\\s*[x×, ]\\s*\\d+\\s*\\?").search(text) != null

# Where the agent saw grid lines cross (0..1), or (-1, -1).
static func parse_first(text: String) -> Vector2:
	var m := RegEx.create_from_string("FIRST:?\\s+([-0-9.]+)\\s*,\\s*([-0-9.]+)").search(text)
	if m == null:
		return Vector2(-1, -1)
	var p := Vector2(float(m.get_string(1)), float(m.get_string(2)))
	return p if p.x >= 0 and p.x <= 1 and p.y >= 0 and p.y <= 1 else Vector2(-1, -1)

# The square from a count and (if given) a crossing: the crossing nearest the top-left.
static func grid_from_count(sq: Dictionary, n: Vector2i, first: Vector2) -> Dictionary:
	var out := grid_with_count(grid_with_count(sq, n.x, true), n.y, false)
	if first.x >= 0:
		out.x = fposmod(first.x, float(out.w))
		out.y = fposmod(first.y, float(out.h))
	return out

# The squares the agent counted: (across, down), or (0, 0) if it didn't (or wrote GRID ?).
static func parse_grid(text: String) -> Vector2i:
	var m := RegEx.create_from_string("GRID:?\\s+(\\d+)\\s*[x×, ]\\s*(\\d+)").search(text)
	if m == null:
		return Vector2i.ZERO
	var g := Vector2i(int(m.get_string(1)), int(m.get_string(2)))
	return g if g.x >= 2 and g.y >= 2 and g.x <= 200 and g.y <= 200 else Vector2i.ZERO

# The figures in a reply: [{base: Vector2, box: Rect2 (photo pixels), name}].
static func parse_figures(text: String, photo_size: Vector2) -> Array:
	var re := RegEx.create_from_string("FIGURE:?\\s+([-0-9.]+)\\s*,\\s*([-0-9.]+)\\s+([-0-9.]+)\\s*,\\s*([-0-9.]+)\\s*,\\s*([-0-9.]+)\\s*,\\s*([-0-9.]+)\\s*(.*)")
	var out := []
	for m in re.search_all(text):
		var v := []
		for i in range(1, 7):
			v.append(clampf(float(m.get_string(i)), -0.2, 1.2))
		var box := Rect2(Vector2(minf(v[2], v[4]), minf(v[3], v[5])) * photo_size, Vector2(absf(v[4] - v[2]), absf(v[5] - v[3])) * photo_size)
		var name := m.get_string(7).strip_edges().trim_prefix("\"").trim_suffix("\"").strip_edges()
		out.append({"base": Vector2(v[0], v[1]) * photo_size, "box": box, "name": name if name != "" else "Figure %d" % (out.size() + 1)})
	return out

# The corners in a reply (fractions → photo pixels); [] if there's no usable CORNERS line.
static func parse_border(text: String, photo_size: Vector2) -> Array:
	var re := RegEx.create_from_string("CORNERS:?\\s+([-0-9.]+)\\s*,\\s*([-0-9.]+)\\s+([-0-9.]+)\\s*,\\s*([-0-9.]+)\\s+([-0-9.]+)\\s*,\\s*([-0-9.]+)\\s+([-0-9.]+)\\s*,\\s*([-0-9.]+)")
	var m := re.search(text)
	if m == null:
		return []
	var out := []
	for i in 4:
		var x := float(m.get_string(1 + i * 2))
		var y := float(m.get_string(2 + i * 2))
		if x < -0.5 or x > 1.5 or y < -0.5 or y > 1.5:
			return []
		out.append(Vector2(x * photo_size.x, y * photo_size.y))
	return out if is_convex(out) else []

# The reply without its CORNERS, GRID and FIGURE lines (the sentence for the player).
static func border_note(text: String) -> String:
	var keep := []
	for l in text.split("\n"):
		var ls := l.strip_edges()
		if ls.begins_with("CORNERS") or ls.begins_with("GRID") or ls.begins_with("FIGURE") or ls.begins_with("FIRST") or (ls.begins_with("(") and ls.length() < 3):
			continue
		if ls != "" and not ls.begins_with("```"):
			keep.append(l.strip_edges())
	return " ".join(keep)

# The copy the agent looks at: 1568 on the long side (what vision models read at full detail).
static func agent_copy(img: Image) -> PackedByteArray:
	var c: Image = img.duplicate()
	var k := 1568.0 / maxf(c.get_width(), c.get_height())
	if k < 1.0:
		c.resize(int(c.get_width() * k), int(c.get_height() * k), Image.INTERPOLATE_LANCZOS)
	return c.save_jpg_to_buffer(0.85)

# A map fetched from the computer, saved here at local_path: added to ch.maps in its place by date.
static func take_shared(ch: Dictionary, shared: Dictionary, local_path: String) -> void:
	if not (ch.get("maps") is Array):
		ch["maps"] = []
	for r in ch.maps:
		if r is Dictionary and map_file(r) == map_file(shared):
			return
	ch.maps.append(local_record(shared, local_path))
	ch.maps.sort_custom(func(a, b): return str(a.get("at", "")) > str(b.get("at", "")))
	if ch.maps.size() > MAPS_KEPT:
		ch.maps.resize(MAPS_KEPT)


# ---------- figures on the map: tokens, and erased from the picture ----------
# The user's pick (2026-12-05, mockups/shots/app/map-figures-options.png, option A): the agent
# finds the figures with the border; each becomes a token on its square, and is erased from the
# map by copying floor from whole squares away (so the printed grid lines still meet).

# A figure in the straightened map's 0..1 coordinates: {base: Vector2, box: Rect2, name}.
# The box is kept near the base (a tall figure leans over the squares behind it in the photo).
static func figure_on_map(fig: Dictionary, corners: Array, sq: Dictionary) -> Dictionary:
	var h := homography(corners, [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)])
	var base := apply(h, fig.base)
	var b: Rect2 = fig.box
	var pts := [apply(h, b.position), apply(h, Vector2(b.end.x, b.position.y)), apply(h, b.end), apply(h, Vector2(b.position.x, b.end.y)), base]
	var lo: Vector2 = pts[0]
	var hi: Vector2 = pts[0]
	for p in pts:
		lo = lo.min(p)
		hi = hi.max(p)
	var w := float(sq.get("w", 0.03))
	var hh := float(sq.get("h", 0.03))
	lo = lo.max(base - Vector2(w * 1.5, hh * 4.0))
	hi = hi.min(base + Vector2(w * 1.5, hh * 0.8))
	lo = lo.max(Vector2.ZERO)
	hi = hi.min(Vector2.ONE)
	return {"base": base, "box": Rect2(lo, (hi - lo).max(Vector2.ZERO)), "name": fig.name}

# The square a point (0..1) is in, counted from the grid's first square.
static func square_of(p: Vector2, sq: Dictionary) -> Vector2i:
	return Vector2i(floori((p.x - float(sq.x)) / float(sq.w)), floori((p.y - float(sq.y)) / float(sq.h)))

const NAMED_COLORS := {"red": "#d94f4f", "crimson": "#d94f4f", "blue": "#4f8fd9", "green": "#4fb36b", "yellow": "#d9c44f",
	"gold": "#d9a84f", "orange": "#e08a3c", "purple": "#9b5fd0", "violet": "#9b5fd0", "pink": "#e07bb5", "black": "#2a2a2e",
	"white": "#e8e8e8", "grey": "#9a9aa0", "gray": "#9a9aa0", "silver": "#b8bcc4", "brown": "#8a5a3c", "teal": "#5fc9c9"}

# Tokens for figures on the map (from figure_on_map), each on its square; colour from its name.
static func figure_tokens(figs: Array, sq: Dictionary) -> Array:
	var out := []
	var i := 0
	for f in figs:
		var col := ""
		for word in str(f.name).to_lower().split(" ", false):
			if NAMED_COLORS.has(word):
				col = NAMED_COLORS[word]
				break
		if col == "":
			col = ["#d94f4f", "#4f8fd9", "#4fb36b", "#d9a84f", "#9b5fd0", "#e07bb5"][i % 6]
		var s := square_of(f.base, sq)
		var nm := str(f.name)
		out.append({"name": nm.substr(0, 1).to_upper() + nm.substr(1), "color": col, "c": s.x, "r": s.y})
		i += 1
	return out

# The map with the figures erased: each box (0..1, a little bigger) is covered by the same-sized
# patch a whole number of squares away, the nearest that's on the map and clear of every
# figure, blended in at its edges. Returns a new image.
static func erase_figures(img: Image, figs: Array, sq: Dictionary) -> Image:
	var out: Image = img.duplicate()
	var size := Vector2(img.get_size())
	var step := Vector2(float(sq.w), float(sq.h)) * size
	if step.x < 2 or step.y < 2:
		return out
	var boxes := []
	for f in figs:
		var b: Rect2 = f.box
		boxes.append(Rect2(b.position * size, b.size * size).grow(maxf(4.0, step.x * 0.15)))
	var offsets := []
	for dx in range(-4, 5):
		for dy in range(-4, 5):
			if dx != 0 or dy != 0:
				offsets.append(Vector2(dx, dy))
	offsets.sort_custom(func(a, b): return a.length_squared() < b.length_squared() or (a.length_squared() == b.length_squared() and absf(a.y) < absf(b.y)))
	var whole := Rect2(Vector2.ZERO, size)
	for b in boxes:
		var r: Rect2 = b.intersection(whole)
		if r.size.x < 1 or r.size.y < 1:
			continue
		var shift := Vector2.INF
		for o in offsets:
			var src := Rect2(r.position + o * step, r.size)
			if not whole.encloses(src):
				continue
			if boxes.any(func(other): return other.intersects(src)):
				continue
			shift = o * step
			break
		if shift == Vector2.INF:
			continue  # nowhere clear: left as it is
		var feather := maxf(3.0, minf(r.size.x, r.size.y) * 0.18)
		var x0 := int(r.position.x)
		var y0 := int(r.position.y)
		var x1 := int(r.end.x)
		var y1 := int(r.end.y)
		for y in range(y0, y1):
			for x in range(x0, x1):
				var edge := minf(minf(x - x0, x1 - 1 - x), minf(y - y0, y1 - 1 - y))
				var a := clampf((edge + 1.0) / feather, 0.0, 1.0)
				var sc := img.get_pixel(int(x + shift.x), int(y + shift.y))
				out.set_pixel(x, y, out.get_pixel(x, y).lerp(sc, a))
	return out
