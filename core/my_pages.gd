# The pages the player gave Add from my book (ui/my_book.gd), kept so each is one tap the next time: "Your
# pages" (the user, 2026-12-22, wanted a button for a site they use; this in its place: "ok … smart"). The app
# names no site: the list is empty until the player pastes a link. On this device only, and only the link, its
# title and the names on it, none of the page's words.
#   {url, title, site, year: "2014" | "2024" | "" when the page doesn't say, items: [{kind, name, class, from, link}]}
# items as core/book_page.gd _found gives them.
extends RefCounted

const U := preload("res://core/util.gd")
const FillIn := preload("res://core/fill_in.gd")
const Book := preload("res://core/my_book.gd")

const FILE := "user://my_pages.json"
const MOST := 30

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

static func same(a: String, b: String) -> bool:
	return _key(a) == _key(b)

static func _key(url: String) -> String:
	return url.get_slice("#", 0).get_slice("://", 1).trim_prefix("www.").trim_suffix("/")

# "Species - The Site's Name" is "Species" here: the site is on the line under it.
static func short(title: String) -> String:
	for cut in [" - ", " | ", " – ", " — ", " :: "]:
		title = title.get_slice(cut, 0)
	return title.strip_edges().substr(0, 60)
