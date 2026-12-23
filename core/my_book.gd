# What the player added from their own books (the user, 2026-12-21: "we are not supplying information, just
# parsing what's given to us in the app … it should be saved so that as the player levels up, the info can be
# stored in a format that can be checked against"). Kept on this device only, in the player's own files, and
# never shipped or sent. The screen is ui/my_book.gd, a page read into it core/book_page.gd.
#
# Each entry has the free rules' own shape, so what reads those reads these too, after them:
#   species      as data/srd_origins.json's, with `parts` (core/fill_in.gd builds) for its traits
#   backgrounds  as data/srd_origins.json's
#   subclasses   {name, class, levels: {"3": [{name, text, part}]}, spells: {"3": [names]}}
#   feats        as data/srd_classes.json's, with `part`
# and {book: true, year, site, url, said: what it was made from, to change it again}.
# A character carries what it uses (made.own_species, made.own_background, book.subclasses), so it's whole
# on another device too.
extends RefCounted

const Backup := preload("res://core/backup.gd")

const FILE := "user://my_book.json"
const KINDS := ["species", "backgrounds", "subclasses", "feats"]

static var _all := {}
static var version := 0  # goes up with every change: core/level_up.gd data joins them again
static var _joined := []  # the subclasses put among the free ones: [year, class, name]

static func all() -> Dictionary:
	if _all.is_empty():
		var j := JSON.new()
		var d = j.data if FileAccess.file_exists(FILE) and j.parse(FileAccess.get_file_as_string(FILE)) == OK else {}
		for k in KINDS:
			var list = d.get(k) if d is Dictionary else null
			_all[k] = (list if list is Array else []).filter(func(e): return e is Dictionary and str(e.get("name", "")) != "")
		version += 1
	return _all

static func of(kind: String, year: String) -> Array:
	return all()[kind].filter(func(e): return str(e.get("year", "")) == year)

static func find(kind: String, year: String, name: String, cls := "") -> Dictionary:
	for e in of(kind, year):
		if str(e.name).to_lower() == name.strip_edges().to_lower() and (cls == "" or str(e.get("class", "")) == cls):
			return e
	return {}

# In the place of the one of that name; was: the name it had before it was changed.
static func keep(kind: String, e: Dictionary, was := "") -> void:
	var list: Array = all()[kind]
	var names := [str(e.name).to_lower(), was.to_lower()]
	var at := -1
	for i in range(list.size() - 1, -1, -1):
		if str(list[i].year) == str(e.year) and str(list[i].name).to_lower() in names and str(list[i].get("class", "")) == str(e.get("class", "")):
			list.remove_at(i)
			at = i
	list.insert(at if at >= 0 else list.size(), JSON.parse_string(JSON.stringify(e)))  # as it reads back
	_save()

# e: the entry itself, as find or of gave it. {} takes nothing out (the review, 2026-12-23: every row's
# comparison failed then, and the whole list went, with its backup).
static func take_out(kind: String, e: Dictionary) -> void:
	if str(e.get("name", "")) == "":
		return
	all()[kind] = all()[kind].filter(func(x): return not is_same_one(x, e))
	_save()

static func is_same_one(a: Dictionary, b: Dictionary) -> bool:
	return ["name", "year", "class"].all(func(k): return str(a.get(k, "")) == str(b.get(k, "")))

static func _save() -> void:
	version += 1
	var f := FileAccess.open(FILE, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(_all))
		f.close()
		Backup.keep_file(FILE)  # for after an uninstall, beside the characters' copies

# The file read again (a check).
static func reread() -> void:
	_all = {}
	all()

# ---------- among the free rules' ----------

# Its subclasses and feats beside the free ones in core/level_up.gd's data, after them.
static func join(data: Dictionary) -> void:
	for x in _joined:
		data[x[0]].classes[x[1]].subclasses.erase(x[2])
	_joined.clear()
	for y in ["2014", "2024"]:
		if not (data.get(y) is Dictionary) or not data[y].has("classes"):
			continue
		data[y]["feats"] = data[y].get("feats", []).filter(func(f): return not f.get("book", false)) + of("feats", y)
		for s in of("subclasses", y):
			var cl = data[y].classes.get(str(s.get("class", "")))
			if cl is Dictionary and not cl.get("subclasses", {}).has(s.name):
				if not cl.has("subclasses"):
					cl["subclasses"] = {}
				cl.subclasses[s.name] = s.levels
				_joined.append([y, str(s["class"]), s.name])

# ---------- what a character carries ----------

# The subclass this character has from a book: its own copy, or this device's.
static func subclass_of(ch: Dictionary, year: String, cn: String, name: String) -> Dictionary:
	for s in carried(ch):
		if str(s.get("class", "")) == cn and str(s.get("name", "")) == name:
			return s
	return find("subclasses", year, name, cn)

static func carried(ch: Dictionary) -> Array:
	var b = ch.get("book")
	return b.subclasses if b is Dictionary and b.get("subclasses") is Array else []

static func carry(ch: Dictionary, s: Dictionary) -> void:
	if s.is_empty():
		return
	var mine: Dictionary = s.duplicate(true)
	mine.erase("said")
	ch["book"] = {"subclasses": carried(ch).filter(func(x): return x.get("class", "") != s["class"]) + [mine]}
