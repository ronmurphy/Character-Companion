# Handouts: a letter or a picture the DM made ready, shown to everyone or one player at the right
# moment (the user's picks, 2026-12-25: B of mockups/shots/app/handout-dm-options.jpg, A for letters
# and B for pictures of handout-player-options.jpg). Two lists, each on the device's own character:
#   ch.handouts_dm  the DM's: {id, kind: "letter"|"picture", title, text, file, at, shown: [{sid, to,
#                   to_name, at, devs, seen}]}, in the order they were made
#   ch.handouts     what this player was shown: {id, kind, title, text, file, from, at, sid, seen},
#                   newest first
# The pictures are files of their own (dir below), never in the character's file, and neither list
# goes to the table with the sheet (core/table_net.gd SHEET_SKIP). The way there and back:
# core/table_net.gd show_handout. The screens: ui/handout_list.gd, ui/handout_view.gd.
extends RefCounted

const Portraits := preload("res://core/portraits.gd")

const SIDE := 1600  # a picture's long side: sharp when pinched on a phone, a few hundred KB to send
const TITLE_MAX := 80
const TEXT_MAX := 4000
const DATA_MAX := 6 * 1024 * 1024  # a picture off the wire, base64
const KINDS := ["letter", "picture"]

# ---------- files ----------

static var _own := "user://handouts"  # where one goes when Documents can't be written (map_photo.gd write_received)

static func dir() -> String:
	var e := OS.get_environment("CC_HANDOUTS_DIR")  # tests: two devices on one computer
	if e != "":
		return e
	return OS.get_system_dir(OS.SYSTEM_DIR_DOCUMENTS).path_join("CharacterCompanion").path_join("Handouts")

# A name of ours: letters and digits, one dot, a picture's ending. Anything else (a path in a
# character's file from elsewhere) is no file.
static func file_ok(file: String) -> bool:
	var parts := file.split(".")
	return parts.size() == 2 and id_ok(parts[0]) and parts[1] in ["jpg", "webp"]

static func id_ok(id: String) -> bool:
	if id == "" or id.length() > 40:
		return false
	for c in id:
		if not (c in "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789"):
			return false
	return true

static func new_id() -> String:
	return Crypto.new().generate_random_bytes(8).hex_encode()

# Where a handout's picture is, or "" (a letter, or it isn't on this device any more).
static func path_of(h: Dictionary) -> String:
	var file := str(h.get("file", ""))
	if not file_ok(file):
		return ""
	for d in [dir(), _own]:
		if FileAccess.file_exists(d.path_join(file)):
			return d.path_join(file)
	return ""

# Bytes kept under a name of their own; its name, or "" when nothing could be written.
static func keep_bytes(b: PackedByteArray, ext: String) -> String:
	var file := new_id() + "." + ext
	for d in [dir(), _own]:
		DirAccess.make_dir_recursive_absolute(d)
		var f := FileAccess.open(d.path_join(file), FileAccess.WRITE)
		if f == null:
			continue
		f.store_buffer(b)
		var good := f.get_error() == OK
		f.close()
		if good:
			return file
		DirAccess.remove_absolute(d.path_join(file))  # a full disk: no half a picture
	return ""

static func drop_file(h: Dictionary) -> void:
	var p := path_of(h)
	if p != "":
		DirAccess.remove_absolute(p)

static func ext_of(b: PackedByteArray) -> String:
	return "webp" if b.size() > 12 and b.slice(0, 4).get_string_from_ascii() == "RIFF" else "jpg"

# A picture made ready to send: at most SIDE long, a JPEG (WebP when parts of it are see-through, a
# torn map's edge). Empty when the bytes aren't a picture the app reads. Safe on a worker thread.
static func shrink(b: PackedByteArray) -> PackedByteArray:
	var img: Image = Portraits.image_from_bytes(b)
	if img == null:
		return PackedByteArray()
	match turned(b):
		3: img.rotate_180()
		6: img.rotate_90(CLOCKWISE)
		8: img.rotate_90(COUNTERCLOCKWISE)
	var k := float(SIDE) / maxi(img.get_width(), img.get_height())
	if k < 1.0:
		img.resize(maxi(1, int(img.get_width() * k)), maxi(1, int(img.get_height() * k)), Image.INTERPOLATE_LANCZOS)
	if img.detect_alpha() != Image.ALPHA_NONE:
		return img.save_webp_to_buffer(true, 0.85)
	img.convert(Image.FORMAT_RGB8)
	return img.save_jpg_to_buffer(0.85)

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

# The picture as a texture, at most `side` long (0: as it is), or null. Small ones are remembered.
static var _small := {}

static func texture(h: Dictionary, side := 0) -> Texture2D:
	var key := "%s %d" % [str(h.get("file", "")), side]
	if side > 0 and _small.has(key):
		return _small[key]
	var b = h.get("bytes")  # the DM's See it, before it's saved (ui/handout_edit.gd)
	var p := path_of(h)
	if not (b is PackedByteArray) and p == "":
		return null
	var img: Image = Portraits.image_from_bytes(b if b is PackedByteArray else FileAccess.get_file_as_bytes(p))
	if img == null:
		return null
	if side > 0:
		var k := float(side) / maxi(img.get_width(), img.get_height())
		if k < 1.0:
			img.resize(maxi(1, int(img.get_width() * k)), maxi(1, int(img.get_height() * k)), Image.INTERPOLATE_LANCZOS)
	var tex := ImageTexture.create_from_image(img)
	if side > 0:
		if _small.size() > 60:
			_small.clear()
		_small[key] = tex
	return tex

# ---------- the DM's list ----------

static func dm_list(ch: Dictionary) -> Array:
	return ch.handouts_dm if ch.get("handouts_dm") is Array else []

static func dm_get(ch: Dictionary, id: String) -> Dictionary:
	for h in dm_list(ch):
		if h is Dictionary and str(h.get("id", "")) == id:
			return h
	return {}

static func dm_add(ch: Dictionary, kind: String, title: String, text: String, file := "") -> Dictionary:
	if not (ch.get("handouts_dm") is Array):
		ch["handouts_dm"] = []
	var h := {"id": new_id(), "kind": kind if kind in KINDS else "letter", "title": title.strip_edges().left(TITLE_MAX),
		"text": text.strip_edges().left(TEXT_MAX), "file": file, "at": Time.get_unix_time_from_system(), "shown": []}
	ch.handouts_dm.append(h)
	return h

static func dm_remove(ch: Dictionary, id: String) -> void:
	var h := dm_get(ch, id)
	if h.is_empty():
		return
	drop_file(h)
	ch.handouts_dm.erase(h)

# What it's called: its title, else its first words, else what it is.
static func name_of(h: Dictionary) -> String:
	var s := str(h.get("title", "")).strip_edges()
	if s != "":
		return s
	s = str(h.get("text", "")).strip_edges().split("\n")[0]
	if s != "":
		return s if s.length() <= 40 else s.left(39).strip_edges() + "…"
	return "A picture" if str(h.get("kind", "")) == "picture" else "A letter"

# Shown just now: to whom (words), and the devices it went to. Its show's id, for who opened it.
static func mark_shown(h: Dictionary, sid: String, to: String, to_name: String, devs: Array) -> void:
	if not (h.get("shown") is Array):
		h["shown"] = []
	h.shown.append({"sid": sid, "to": to, "to_name": to_name, "at": Time.get_unix_time_from_system(), "devs": devs.duplicate(), "seen": []})
	while h.shown.size() > 20:
		h.shown.pop_front()

# A device opened it. Whether that was news.
static func mark_seen(ch: Dictionary, id: String, sid: String, dev: String) -> bool:
	for s in dm_get(ch, id).get("shown", []):
		if s is Dictionary and str(s.get("sid", "")) == sid and s.get("devs") is Array and dev in s.devs:
			if not (s.get("seen") is Array):
				s["seen"] = []
			if not (dev in s.seen):
				s.seen.append(dev)
				return true
	return false

# The DM's row: "Not shown yet", "Shown to everyone, 18:55 · 2 of 3 opened it", "Shown to Eri, Dec 18
# · opened". The last time it was shown.
static func status(h: Dictionary) -> String:
	var list: Array = h.get("shown", []) if h.get("shown") is Array else []
	if list.is_empty() or not (list[-1] is Dictionary):
		return "Not shown yet"
	var s: Dictionary = list[-1]
	var n: int = s.get("devs", []).size() if s.get("devs") is Array else 0
	var seen: int = s.get("seen", []).size() if s.get("seen") is Array else 0
	var opened := ("opened" if seen else "not opened yet") if n <= 1 else "%d of %d opened it" % [seen, n]
	return "Shown to %s, %s · %s" % [str(s.get("to_name", "?")), day(float(s.get("at", 0))), opened]

const MONTHS := ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]

# "18:55" today, "Dec 18" before that, in the device's own time.
static func day(at: float) -> String:
	var bias := int(Time.get_time_zone_from_system().get("bias", 0)) * 60
	var d := Time.get_datetime_dict_from_unix_time(int(at) + bias)
	var now := Time.get_datetime_dict_from_unix_time(int(Time.get_unix_time_from_system()) + bias)
	if d.year == now.year and d.month == now.month and d.day == now.day:
		return "%02d:%02d" % [int(d.hour), int(d.minute)]
	return "%s %d" % [MONTHS[int(d.month) - 1], int(d.day)] + ("" if d.year == now.year else " %d" % int(d.year))

# ---------- on the wire ----------

# A handout as it's sent: the words, and the picture's bytes in base64.
static func pack(h: Dictionary, sid: String) -> Dictionary:
	var m := {"id": str(h.get("id", "")), "sid": sid, "kind": str(h.get("kind", "letter")), "title": str(h.get("title", "")), "text": str(h.get("text", ""))}
	if m.kind == "picture":
		var p := path_of(h)
		if p == "":
			return {}
		var b := FileAccess.get_file_as_bytes(p)
		if b.is_empty():
			return {}  # there, but this app can't read it (made by one that was uninstalled)
		m["data"] = Marshalls.raw_to_base64(b)
	return m

# One that came in, only what a handout has and no longer than it may be; {} when it isn't one.
static func clean(m) -> Dictionary:
	if not (m is Dictionary) or not id_ok(str(m.get("id", ""))) or not id_ok(str(m.get("sid", ""))) or not (str(m.get("kind", "")) in KINDS):
		return {}
	var out := {"id": str(m.id), "sid": str(m.sid), "kind": str(m.kind), "title": str(m.get("title", "")).left(TITLE_MAX), "text": str(m.get("text", "")).left(TEXT_MAX)}
	if out.kind == "picture":
		var data = m.get("data")
		if not (data is String) or data == "" or data.length() > DATA_MAX:
			return {}
		out["data"] = data
	elif out.text == "" and out.title == "":
		return {}
	return out

# ---------- the player's list ----------

static func list(ch: Dictionary) -> Array:
	return ch.handouts if ch.get("handouts") is Array else []

static func get_one(ch: Dictionary, id: String) -> Dictionary:
	for h in list(ch):
		if h is Dictionary and str(h.get("id", "")) == id:
			return h
	return {}

# A cleaned handout onto the player's list, newest first; the same one shown again takes its old
# place's stead. The entry, or {} when the picture isn't one or couldn't be kept.
static func take(ch: Dictionary, m: Dictionary, from: String, at: float) -> Dictionary:
	var file := ""
	if str(m.kind) == "picture":
		var b := Marshalls.base64_to_raw(str(m.get("data", "")))
		if Portraits.image_from_bytes(b) == null:
			return {}
		file = keep_bytes(b, ext_of(b))
		if file == "":
			return {}
	var was := get_one(ch, str(m.id))
	if not was.is_empty():
		drop_file(was)
		ch.handouts.erase(was)
	if not (ch.get("handouts") is Array):
		ch["handouts"] = []
	var h := {"id": str(m.id), "sid": str(m.sid), "kind": str(m.kind), "title": str(m.title), "text": str(m.text), "file": file, "from": from.left(60), "at": at, "seen": false}
	ch.handouts.push_front(h)
	return h

static func remove(ch: Dictionary, id: String) -> void:
	var h := get_one(ch, id)
	if h.is_empty():
		return
	drop_file(h)
	ch.handouts.erase(h)
