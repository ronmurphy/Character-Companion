# The pages the player gave Add from rulebooks (ui/my_book.gd), kept so each is one tap the next time: "Your
# pages" (the user, 2026-12-22, wanted a button for a site they use; this in its place: "ok … smart"). The app
# names no site: the list is empty until the player pastes a link. On this device only, and only the link, its
# title and the names on it, none of the page's words.
#   {url, title, site, year: "2014" | "2024" | "" when the page doesn't say, items: [{kind, name, class, from, link}]}
# items as core/book_page.gd _found gives them.
# And the list it was filling in from one of them, until it's finished (the_list below).
extends RefCounted

const U := preload("res://core/util.gd")
const FillIn := preload("res://core/fill_in.gd")
const Book := preload("res://core/my_book.gd")
const BP := preload("res://core/book_page.gd")
const Backup := preload("res://core/backup.gd")

const FILE := "user://my_pages.json"
const MOST := 30
const LIST := "user://book_list.json"

# The last one used first.
static func all() -> Array:
	var j := JSON.new()
	if not FileAccess.file_exists(FILE) or j.parse(FileAccess.get_file_as_string(FILE)) != OK or not j.data is Array:
		return []
	return j.data.filter(func(e): return e is Dictionary and str(e.get("url", "")) != "" and e.get("items") is Array).map(_clean).filter(func(e): return e["items"].size() > 0)

static func _clean(e: Dictionary) -> Dictionary:
	var items: Array = e["items"].filter(func(x): return x is Dictionary and str(x.get("name", "")) != "" and str(x.get("kind", "")) in Book.KINDS)
	return {"url": str(e.url), "title": str(e.get("title", "")), "site": FillIn.site_of(str(e.url)), "year": str(e.get("year", "")) if str(e.get("year", "")) in ["2014", "2024"] else "",
		"items": items.map(func(x):
			var y := {"kind": str(x.kind), "name": str(x.name), "class": str(x.get("class", "")), "from": str(x.get("from", "")), "link": str(x.get("link", ""))}
			return y.merged({"renamed": true}) if x.get("renamed", false) == true else y)}

# In the place of the same page's, at the top.
static func keep(url: String, title: String, year: String, items: Array) -> void:
	if url == "" or items.is_empty():
		return
	_save([_clean({"url": url, "title": short(title), "year": year, "items": items})] + all().filter(func(e): return not same(e.url, url)))

static func drop(url: String) -> void:
	_save(all().filter(func(e): return not same(e.url, url)))

static func _save(list: Array) -> void:
	var f := FileAccess.open(FILE, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(list.slice(0, MOST)))
		f.close()
		Backup.keep_file(FILE)  # for after an uninstall, beside the characters' copies

static func same(a: String, b: String) -> bool:
	return _key(a) == _key(b)

static func _key(url: String) -> String:
	return url.get_slice("#", 0).get_slice("://", 1).trim_prefix("www.").trim_suffix("/")

# "Species - The Site's Name" is "Species" here: the site is on the line under it.
static func short(title: String) -> String:
	for cut in [" - ", " | ", " – ", " — ", " :: "]:
		title = title.get_slice(cut, 0)
	return title.strip_edges().substr(0, 60)

# ---------- the list that wasn't finished ----------
# Back from the list, or the app closed while it was read (A's downside, 2026-12-22: what was read was lost):
# it comes back as it was, the rest read again then. One for each page (the user's ok, 2026-12-22: starting
# another replaced it), the last one first. What's kept is what the
# wizard wrote, in its own words as the book's are, and not the page's words: those are fetched again.
#   {lists: [{url, title, year, page_year, added: [names], had: [names], items: [{kind, name, class, from,
#   state, draft, on, n, url, title, which, link, deep, renamed}]}]}, as ui/my_book.gd's _many has them. (Builds of
#   2026-12-22 kept the one list on its own: read too.)

const STATES := ["", "reading", "ready", "failed", "had", "added"]
const MOST_LISTS := 8  # the oldest goes

static func keep_list(m: Dictionary) -> void:
	var items: Array = m.get("items", []).map(func(x: Dictionary):
		var y := {}
		for k in ["kind", "name", "class", "from", "state", "on", "n", "url", "title", "which", "link", "deep", "renamed", "why"]:
			if x.has(k):
				y[k] = x[k]
		if x.get("state", "") == "ready":
			y["draft"] = x.draft
		elif x.get("state", "") == "reading":
			y.state = ""
		return y)
	var url := str(m.get("url", ""))
	_save_lists([{"url": url, "title": str(m.get("title", "")), "year": str(m.get("year", "")),
		"page_year": str(m.get("page_year", "")), "added": m.get("added", []), "had": m.get("had", []), "items": items}]
		+ _raw_lists().filter(func(x): return not same(str(x.get("url", "")), url)))

static func _save_lists(list: Array) -> void:
	if list.is_empty():
		if FileAccess.file_exists(LIST):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(LIST))
		return
	var f := FileAccess.open(LIST, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify({"lists": list.slice(0, MOST_LISTS)}))

static func _raw_lists() -> Array:
	var j := JSON.new()
	if not FileAccess.file_exists(LIST) or j.parse(FileAccess.get_file_as_string(LIST)) != OK or not j.data is Dictionary:
		return []
	return (U.ag(j.data, "lists") if j.data.has("lists") else [j.data]).filter(func(x): return x is Dictionary)

# Those with something still to read or add, the last one first.
static func lists() -> Array:
	return _raw_lists().map(_list_of).filter(func(m): return not m.is_empty())

# That page's list, or the last one with no page said. {} when there's none.
static func the_list(url := "") -> Dictionary:
	for m in lists():
		if url == "" or same(m.url, url):
			return m
	return {}

static func _list_of(m: Dictionary) -> Dictionary:
	var items := []
	for x in U.ag(m, "items"):
		if not x is Dictionary or not str(x.get("kind", "")) in Book.KINDS or str(x.get("name", "")) == "" or not str(x.get("state", "")) in STATES:
			continue
		var y := {"kind": str(x.kind), "name": str(x.name).substr(0, 60), "class": str(x.get("class", "")), "from": str(x.get("from", "")),
			"state": str(x.state), "on": x.get("on", true) == true, "n": int(U.num(x.get("n", items.size()))), "url": str(x.get("url", "")),
			"title": str(x.get("title", "")), "which": str(x.get("which", "")), "link": str(x.get("link", "")), "deep": int(U.num(x.get("deep", 0))),
			"md": "", "why": str(x.get("why", ""))}
		if x.get("renamed", false) == true:
			y["renamed"] = true
		if y.state == "reading":
			y.state = ""
		if y.state == "ready":
			if not x.get("draft") is Dictionary or str(x.draft.get("name", "")) == "":
				y.state = ""
			else:
				y["draft"] = BP.clean(y.kind, x.draft)
		items.append(y)
	if not items.any(func(x): return x.on and x.state in ["", "ready", "failed"]):
		return {}
	var year := str(m.get("year", ""))
	return {"url": str(m.get("url", "")), "title": str(m.get("title", "")), "year": year if year in ["2014", "2024"] else "2014",
		"page_year": str(m.get("page_year", "")) if str(m.get("page_year", "")) in ["2014", "2024"] else "",
		"added": U.ag(m, "added").map(func(s): return str(s)), "had": U.ag(m, "had").map(func(s): return str(s)), "items": items}

# That page's, or every one with no page said (a check).
static func drop_list(url := "") -> void:
	_save_lists([] if url == "" else _raw_lists().filter(func(x): return not same(str(x.get("url", "")), url)))
