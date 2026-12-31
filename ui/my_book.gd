# Add from rulebooks (the picture: mockups/shots/app/creator-build-flow.jpg, 5; the user, 2026-12-21: "yes to a
# direct link …, then we are not supplying information, just parsing what's given to us in the app"): a race,
# a background, a subclass or a feat the free rules don't have. The wizard reads the player's link, or they
# type it in; they check it against their book, and it stays on this device for every character made here
# (core/my_book.gd). What's on the screen is a draft (core/book_page.gd). No site is suggested.
# One of ui/make_quick.gd's pages.
extends "res://ui/page_ask.gd"

const Rules := preload("res://core/engine.gd")
const LevelUp := preload("res://core/level_up.gd")
const Maker := preload("res://core/maker.gd")
const FillIn := preload("res://core/fill_in.gd")
const Book := preload("res://core/my_book.gd")
const BP := preload("res://core/book_page.gd")
const Pages := preload("res://core/my_pages.gd")

const KINDS := [["species", "Species"], ["backgrounds", "Background"], ["subclasses", "Subclass"], ["feats", "Feat"]]
const WAYS := [["+1 to two", [[1, 1]]], ["+2 to one", [[2]]], ["+2 and +1", [[2, 1]]], ["+2 and +1, or +1 to three", [[2, 1], [1, 1, 1]]]]
const FEARS := [["Charmed", "against being charmed"], ["Frightened", "against being frightened"], ["Poisoned", "against being poisoned"], ["Magic", "against magic"]]

var d := {}  # the draft
var was := ""  # the name it has in the book, when it's one of those
var _open := {}  # …and that entry, as it was: its class or year may be changed on the page
var from_page := "how"  # Back goes there
var then := Callable()  # what to do with it once it's added: (entry)
var _for_year := ""  # the rules of who it's for, when it's for one character
var any_year := false  # …whose rules may still change to the entry's (the creator's first page)
var _link := ""
var _pasted := ""  # the link they gave: that page is kept (core/my_pages.gd), not the ones it leads to
var _all_pages := false  # every one of theirs, or the first few
var _note := ""
var _part := -1  # the trait whose window is open
# What they ticked on a page that has several things: {year, page_year: the rules the page says it's for, items:
# [{kind, name, class, from, state: "" | "reading" | "ready" | "failed" | "had" (the app has it), draft, why,
# url, title, md: the page its rules are on, link: when that one is still to be opened, which: its name there,
# deep: links followed, on: ticked, n: its row, look: why it can't be added as it is, now: read it even when
# stopped}], at: the one on the screen, added: [names], had: [names], list: shown as a list (more than one),
# look: the one of the list open to be checked, stopped, next: the next row's n, scroll: where the list was}.
# They're read one after another, the next page fetched while this one is read.
var _many := {}
var _many_row: Control  # where it's from, on the page
var _slots := {}  # the list's rows, by their n: each changes on its own while the rest are read
var _list_top: Control
var _list_foot: Control

# kind: a core/my_book.gd kind. more: {name, class, traits} to start with.
func open(kind: String, year: String, more := {}, then_ := Callable()) -> void:
	from_page = q.page
	then = then_
	_for_year = year
	any_year = false
	_link = ""
	_all_pages = false
	_start(kind, year)
	d.merge(more, true)
	var have := Book.find(kind, year, str(d.name), str(d.get("class", "")))
	if not have.is_empty():
		_edit(have, kind)
	q.page = "book"
	_again()

func leave() -> void:
	if _listing():
		if not _many.look.is_empty():
			_to_list(bool(_many.look.on))  # Back from one of them: the list, its changes kept
		else:
			_list_away()
		return
	_drop_many()
	q.page = from_page

func _start(kind: String, year: String) -> void:
	d = BP.blank(kind, year)
	_opened({})
	_note = ""

func _opened(e: Dictionary) -> void:
	_open = {} if e.is_empty() else {"name": str(e.name), "year": str(e.get("year", "")), "class": str(e.get("class", ""))}
	was = str(e.get("name", ""))

func _edit(e: Dictionary, kind: String) -> void:
	d = BP.clean(kind, U.dg(e, "said"))
	_opened(e)
	_note = ""

# ---------- the page ----------

func page(col: Control, v: Control, foot: Control) -> void:
	if _listing() and _many.look.is_empty():
		_list_page(col, v, foot)
		return
	var slim: bool = q.size.x < 390 * K.S
	if _listing():  # one of the list: its rules are the page's, said in the note when they aren't the ones chosen
		col.add_child(q._head("Check it"))
	else:
		col.add_child(q._head("From rulebooks", null if slim else _years()))  # (a longer one is cut on a phone)
	if slim and not _listing():
		v.add_child(K.HB(8, [K.expand(q._cap("RULES")), _years()]))
	if not _many.is_empty():
		_many_row = K.VB(0)
		v.add_child(_many_row)
		_many_say()
	else:
		_ways_in(v)
	if d.url != "":
		v.add_child(_read_from())
	if _note != "":
		v.add_child(_say(_note, t.accent, "heart"))
	v.add_child(q._card(_fields(), false, 9))
	v.add_child(q._card(_traits(), false, 4))
	var lost := BP.unknown_spells(d)
	if lost.size():
		v.add_child(_say("Not in the free rules, so not on the Spells tab: %s." % ", ".join(lost), t.text2, "book"))
	v.add_child(q._dim("Check it against your rulebook. It stays on this device, for every character you make here."))
	if _listing():
		foot.add_child(K.HB(10, [K.expand(q._ghost("Leave it out", _to_list.bind(false))), K.expand(q._gold("Looks right", _looks_right))]))
	elif not _many.is_empty():
		foot.add_child(K.HB(10, [K.expand(q._ghost("Skip it", _many_next)), K.expand(q._gold("Keep it" if was != "" else "Add it", _add))]))
	elif was != "":
		foot.add_child(K.HB(10, [K.expand(q._ghost("Take it out", _take_out)), K.expand(q._gold("Keep it", _add))]))
	else:
		foot.add_child(K.HB(10, [K.expand(q._ghost("Not now", q.back)), K.expand(q._gold("Add it", _add))]))

# Which kind, what's in the book already, and the page's link.
func _ways_in(v: Control) -> void:
	v.add_child(q._flow(KINDS.map(func(k): return q._chip("Race" if k[0] == "species" and d.year == "2014" else k[1], d.kind == k[0], func():
		if d.kind != k[0]:
			_start(k[0], d.year)
			_again()))))
	if was == "" and d.name == "" and Book.of(d.kind, d.year).size():
		v.add_child(_have())
	if was == "":
		var le := _field("BookLink", _link, "The page's link", func(x: String): _link = x)
		le.max_length = 400
		le.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_URL
		le.text_submitted.connect(func(_x): _read_link())
		var go := K.P(t.roll_btn, K.center(q._l("Read it", 15, t.accent)), [15, 8, 15, 9])
		go.set_meta("say", "Read it")
		K.on_tap(go, _read_link)
		v.add_child(K.HB(8, [K.expand(le), go]))
		if d.url == "":
			var left := Pages.lists() if not then.is_valid() else []
			for m in left:
				v.add_child(_unfinished(m))
			var mine := _my_pages()
			if mine.is_empty() and left.is_empty():
				v.add_child(q._dim("Have the rulebook? Paste a link to a page about it, or to a page that lists them all, and your wizard fills this in. Or type it in yourself."))
			if not has_wizard.call():
				v.add_child(_no_wizard())
			if mine.size():
				v.add_child(_your_pages(mine))

# ---------- the pages they gave before ----------

# Opened for one thing (a race for this character): only the pages that have such a thing, for these rules.
func _my_pages() -> Array:
	return Pages.all().filter(func(e): return not then.is_valid() or (e.year in ["", d.year] and e["items"].any(func(x): return x.kind == d.kind)))

const FEW := 3
func _your_pages(list: Array) -> Control:
	var rows := [q._cap("YOUR PAGES")]
	for e in (list if _all_pages or list.size() <= FEW + 1 else list.slice(0, FEW)):
		rows.append(_page_row(e))
	if rows.size() <= list.size():
		rows.append(q._link("All %d of your pages" % list.size(), func():
			_all_pages = true
			_again()))
	rows.append(q._dim("Each opens its list at once. Hold one to take it off."))
	return K.VB(7, rows)

func _page_row(e: Dictionary) -> Control:
	var year: String = e.year if e.year != "" else str(d.year)
	var items: Array = e["items"]
	var mine := {}  # by name and by the page it was read from, once: a list can be 200 long
	for kind in Book.KINDS:
		for x in Book.of(kind, year):
			mine[kind + str(x.get("class", "")) + str(x.name).to_lower()] = true
			mine[kind + str(x.name).to_lower()] = true
			mine[kind + str(x.get("url", ""))] = true
	var n := items.filter(func(x): return mine.has(x.kind + x["class"] + x.name.to_lower()) or (x.link != "" and mine.has(x.kind + x.link))).size()
	var title: String = e.title if e.title != "" else e.site
	var what := "%d on it" % items.size() if items.size() > 1 else str(items[0].name)
	var x := K.P({"fill": Color(t.text2, 0.07), "radius": 12, "border": Color(t.text2, 0.2), "bw": 1.0}, K.HB(10, [
		K.expand(K.VB(1, [q._l(title, 16, null, {"wrap": true}), q._dim(e.site + (" · %s rules" % e.year if e.year != "" else "")),
			q._dim(what + ("" if n == 0 else (", %d in your rulebooks" % n if items.size() > 1 else ", in your rulebooks")))])),
		K.center_v(q._l("Open", 14, t.accent)), K.center_v(K.icon("chevron", t.accent, 12))]), [13, 9, 12, 10])
	x.set_meta("say", "Open " + title)
	K.on_hold(x, _page_off.bind(e, title))
	return K.on_tap(x, _open_page.bind(e))

# Its names are here already: no wizard and no waiting until some of them are ticked.
func _open_page(e: Dictionary) -> void:
	Pages.keep(e.url, e.title, e.year, e["items"])  # the last one used first
	_pasted = e.url
	_doing = {"url": e.url, "title": e.title, "which": "", "page_year": e.year, "kept": true}
	_several(e["items"], e.year if e.year != "" else str(d.year))

func _page_off(e: Dictionary, title: String) -> void:
	q._window("Take it off your pages?", [q._l("%s, %s. What you added from it stays in your rulebooks." % [title, e.site], 15, null, {"wrap": true}),
		K.HB(10, [K.expand(q._ghost("Take it off", func():
			Pages.drop(e.url)
			q._close_win()
			_again())), K.expand(q._gold("Leave it", q._close_win))])])

func _years() -> Control:
	var row := K.HB(6)
	for y in ["2014", "2024"]:
		row.add_child(q._chip(y, d.year == y, func():
			if d.year != y:
				var x := d.duplicate(true)
				x.year = y
				d = BP.clean(d.kind, x)
				_again(), 13.5))
	return row

func _say(words: String, col: Color, icon: String) -> Control:
	return K.P({"fill": Color(col, 0.1), "radius": 11, "border": Color(col, 0.5), "bw": 1.0},
		K.HB(10, [K.center_v(K.icon(icon, col, 15)), K.expand(q._l(words, 14, null, {"wrap": true}))]), [12, 8, 12, 9])

func _read_from() -> Control:
	var x := K.P(q._lit().merged({"radius": 12, "fill": Color(t.accent, 0.08), "bw": 1.0}, true), K.VB(1, [q._cap("READ FROM"), K.L(str(d.site), t.fh, 19, t.accent, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}),
		q._dim("%s rules · %s" % [d.year, "marked as homebrew: ask your DM" if d.homebrew else "not marked as homebrew"])]), [14, 9, 14, 10])
	x.set_meta("say", "Open the page")
	return K.on_tap(x, func(): OS.shell_open(str(d.url)))

# ---------- its fields ----------

func _cell(cap: String, x: Control, grow := 1.0) -> Control:
	var c: Control = K.expand(K.VB(4, [q._cap(cap), x]))
	c.size_flags_stretch_ratio = grow
	return c

func _text(field: String, key: String, hint: String, most := 40) -> LineEdit:
	var le := _field(field, str(d[key]), hint, func(x: String): d[key] = x.strip_edges())
	le.max_length = most
	return le

func _number(field: String, key: String) -> LineEdit:
	var le := _field(field, str(int(d[key])), "0", func(x: String): d[key] = clampi(x.to_int(), 0, 999))
	le.max_length = 3
	le.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_NUMBER
	return le

func _chips(cap: String, kids: Array) -> Array:
	return [q._cap(cap), q._flow(kids.map(func(k): return q._chip(k[0], k[1], func():
		(k[2] as Callable).call()
		_again(), 13.5)), 7)]

# Taps on a list: in it, or out of it (at most n: the oldest lets go).
func _toggle(list: Array, x, n := 99) -> void:
	if x in list:
		list.erase(x)
	else:
		list.append(x)
		if list.size() > n:
			list.pop_front()

func _fields() -> Array:
	var name_ := _text("BookName", "name", "Its name")
	match d.kind:
		"species":
			var out := [K.HB(8, [_cell("NAME", name_, 2.2), _cell("SPEED", _number("BookSpeed", "speed")), _cell("DARK SIGHT", _number("BookDark", "darkvision"))])]
			out += _chips("SIZE", [["Small", d.size == "Small", func(): d.size = "Small"], ["Medium", d.size == "Medium", func(): d.size = "Medium"], ["You choose", d.size == "either", func(): d.size = "either"]])
			if d.year == "2014":
				out += _chips("ABILITY SCORES: TAP FOR +1, +2", Rules.ABILS.map(func(a):
					var n := int(d.up.get(a, 0))
					return [a.to_upper() + (" +%d" % n if n else ""), n > 0, func():
						if n >= 2:
							d.up.erase(a)
						else:
							d.up[a] = n + 1]))
				var known := false
				var ways := []
				for w in WAYS:
					var on: bool = d.up_ways == w[1]
					known = known or on
					ways.append([w[0], on, func(): d.up_ways = [] if on else w[1].duplicate(true)])
				if not known and d.up_ways.size():
					ways.append([_ways_words(), true, func(): d.up_ways = []])
				out += _chips("OR WHERE THE PLAYER LIKES", ways)
			out += _chips("THE PLAYER PICKS", [_count("skill", "skills", 2), _count("feat", "feat", 1), _count("language", "languages", 2)])
			out.append_array(_spell_part("The character level it comes at"))
			if d.spells.size():
				out += _chips("CAST WITH", [["int", "INT"], ["wis", "WIS"], ["cha", "CHA"], ["", "The best of them"]].map(func(a): return [a[1], d.spell_ability == a[0], func(): d.spell_ability = a[0]]))
			return out
		"backgrounds":
			var out := [_cell("NAME", name_)]
			out += _chips("SKILLS: PICK 2", Rules.SKILLS.map(func(s): return [s[2], s[0] in d.skills, func(): _toggle(d.skills, s[0], 2)]))
			if d.year == "2024":
				out += _chips("RAISES: PICK 3", Rules.ABILS.map(func(a): return [a.to_upper(), a in d.abilities, func(): _toggle(d.abilities, a, 3)]))
				var feats: Array = LevelUp.data("2024").feats.filter(func(f): return str(f.get("type", "")) == "origin").map(func(f): return str(f.name))
				out += [_cell("ITS FEAT", _text("BookFeat", "feat", "Its name", 60))]
				out += [q._flow(feats.map(func(f): return q._chip(f, str(d.feat).begins_with(f), func():
					d.feat = "Magic Initiate (Wizard)" if f == "Magic Initiate" else f
					_again(), 13)), 7)]
			else:
				out += _chips("LANGUAGES", [0, 1, 2].map(func(n): return [str(n), int(d.languages) == n, func(): d.languages = n]))
			var list := func(x: String) -> Array: return Array(x.split(",")).map(func(s): return s.strip_edges()).filter(func(s): return s != "")
			var tools := _field("BookTools", ", ".join(d.tools.map(func(x): return Rules.tool_name(x))), "None", func(x: String): d.tools = list.call(x).map(func(s): return BP.tool_slug(s)))
			var gold := _number("BookGold", "gold")
			out.append(K.HB(8, [_cell("TOOLS", tools, 2.5), _cell("GOLD", gold)]))
			var things := _field("BookThings", ", ".join(d["items"].map(func(i): return "%s x %d" % i if i is Array else str(i))), "Book, Candle x 5", func(x: String):
				d["items"] = list.call(x).map(func(s):
					var m := RegEx.create_from_string("^(.+?)\\s*[x×]\\s*(\\d+)$").search(s)
					return [m.get_string(1), m.get_string(2).to_int()] if m else s))
			things.max_length = 400
			out.append(_cell("THINGS", things))
			return out
		"subclasses":
			var out := [_cell("NAME", name_)]
			out += _chips("ITS CLASS", Maker.classes(d.year).keys().map(func(cn): return [cn, d["class"] == cn, func(): d["class"] = cn]))
			out.append_array(_spell_part("The %s level it comes at" % str(d["class"]).to_lower()))
			return out
	var out := [_cell("NAME", name_)]
	if d.year == "2024":
		out += _chips("KIND", [["origin", "Origin"], ["general", "General"], ["epic-boon", "Epic Boon"]].map(func(k): return [k[1], d.type == k[0], func(): d.type = k[0]]))
	out += _chips("ADDS 1 TO ONE OF", Rules.ABILS.map(func(a): return [a.to_upper(), a in d.up, func(): _toggle(d.up, a)]))
	out.append(_cell("NEEDS", _text("BookNeeds", "prereq", "Nothing", 80)))
	return out

func _count(word: String, key: String, most: int) -> Array:
	var n := int(d[key])
	return ["%d %ss" % [n, word] if n > 1 else "A " + word, n > 0, func(): d[key] = 0 if n >= most else n + 1]

func _ways_words() -> String:
	return ", or ".join(d.up_ways.map(func(w): return " and ".join(w.map(func(n): return "+%d" % int(n)))))

func _spell_part(when: String) -> Array:
	var chips: Array = d.spells.map(func(s): return q._chip("%s%s" % [s.name, " · level %d" % int(s.level) if int(s.level) > 1 else ""], true, _spell_win.bind(when, d.spells.find(s)), 13.5))
	chips.append(q._chip("+ A spell", false, _spell_win.bind(when, -1), 13.5))
	return [q._cap("SPELLS IT GIVES"), q._flow(chips, 7)]

func _spell_win(when: String, i: int, now := {}) -> void:
	if now.is_empty():
		now = d.spells[i].duplicate() if i >= 0 else {"name": "", "level": 3 if d.kind == "subclasses" else 1}
	var name_ := _field("SpellName", now.name, "The spell's name", func(x: String): now.name = x.strip_edges())
	var done := func(keep: bool) -> void:
		if i >= 0:
			d.spells.remove_at(i)
		if keep and str(now.name) != "":
			d.spells.insert(i if i >= 0 else d.spells.size(), now)
		q._close_win()
		_again()
	var levels: Array = [1, 3, 5, 7, 9] if d.kind == "species" else [1, 2, 3, 5, 6, 7, 9, 10, 13, 14, 17]
	q._window("A spell it gives", [name_, q._cap(when.to_upper()), q._flow(levels.map(func(n): return q._chip(str(n), int(now.level) == n, func():
		now.level = n
		_spell_win(when, i, now))), 7),
		K.HB(10, ([K.expand(q._ghost("Take it out", done.bind(false)))] if i >= 0 else []) + [K.expand(q._gold("Done", done.bind(true)))])])

# ---------- its traits ----------

func _traits() -> Array:
	var word: String = {"species": "TRAITS", "backgrounds": "ITS FEATURE", "subclasses": "FEATURES", "feats": "WHAT IT DOES"}[d.kind]
	var out := [q._cap(word)]
	var order := range(d.traits.size())
	order.sort_custom(func(a, b): return [int(d.traits[a].level), a] < [int(d.traits[b].level), b])
	for i in order:
		var x: Dictionary = d.traits[i]
		var chips := BP.chips(x)
		var lv := int(x.level)
		var head := K.HB(8, [K.expand(q._l((d.name if d.kind == "feats" and d.name != "" else str(x.name)) + (" · level %d" % lv if d.kind in ["species", "subclasses"] and lv > 1 else ""), 15.5, null, {"wrap": true})),
			K.center_v(q._l("The app uses it" if chips.size() else "Words only", 12, t.success if chips.size() else t.text2))])
		var kids := [head, q._dim(str(x.text) if str(x.text) != "" else "No words yet: tap to write what it does.", 13)]
		if chips.size():
			kids.append(q._l(", ".join(chips), 12.5, t.success, {"wrap": true}))
		var row := K.P({}, K.VB(1, kids), [0, 7, 0, 8])
		row.set_meta("say", "Trait " + str(x.name))
		out.append(K.on_tap(row, _open_trait.bind(i)))
		out.append(K.line(Color(t.text2, 0.14)))
	var one: bool = d.kind in ["backgrounds", "feats"]
	if not one or d.traits.is_empty():
		var add: String = {"species": "+ Another trait" if d.traits.size() else "+ A trait", "backgrounds": "+ Its feature", "subclasses": "+ Another feature" if d.traits.size() else "+ A feature", "feats": "+ Its words"}[d.kind]
		if d.kind == "backgrounds" and d.year == "2024":
			return out + [q._dim("A 2024 background has a feat in its place.")]
		var x := K.P({}, q._l(add, 15, t.accent), [0, 7, 14, 7])
		x.set_meta("say", add)
		out.append(K.HB(0, [K.on_tap(x, func():
			d.traits.append(BP.trait_of({"name": "", "text": "", "level": BP.start_of(d.year, d["class"]) if d.kind == "subclasses" else 1}))
			_open_trait(d.traits.size() - 1)), K.expand(K.gap(0))]))
	elif out.size() > 1:
		out.pop_back().free()  # the line under the last one
	return out

func _open_trait(i: int) -> void:
	_part = i
	_trait_win()

# One trait: its words, and what the app can do with it, all by taps.
func _trait_win() -> void:
	var i := _part
	var x: Dictionary = d.traits[i]
	var kids := []
	if d.kind != "feats":
		var le := _field("TraitName", str(x.name), "Its name", func(s: String): x.name = s.strip_edges())
		kids += [q._cap("NAME"), le]
	kids += [q._cap("WHAT IT DOES, IN YOUR OWN WORDS"), _words(x)]
	if d.kind in ["species", "subclasses"]:
		var levels: Array = [1, 3, 5] if d.kind == "species" else _levels()
		if not int(x.level) in levels:
			levels.append(int(x.level))
			levels.sort()
		kids += _group("COMES AT LEVEL", levels.map(func(n): return [str(n), int(x.level) == n, func(): x.level = n]))
	if d.kind != "backgrounds":
		kids += [K.line(Color(t.text2, 0.25)), K.L("What the app does with it", t.fh, 17, t.text), q._dim("Tap what fits. The rest stays in the words.")]
		kids += _does(x)
	kids.append(K.HB(10, [K.expand(q._ghost("Take it out", func():
		d.traits.remove_at(i)
		q._close_win())), K.expand(q._gold("Done", q._close_win))]))
	q._on_close = Callable()
	q._window("A trait" if d.kind == "species" else ("A feature" if d.kind != "feats" else "What it does"), kids)
	q._on_close = func():
		d.traits = d.traits.filter(func(y): return str(y.name) != "" or str(y.text) != "")
		for y in d.traits:
			if str(y.name) == "":
				y.name = str(d.name) if d.kind == "feats" and str(d.name) != "" else "Its feature"
		_again()

func _words(x: Dictionary) -> TextEdit:
	var te := TextEdit.new()
	te.name = "TraitText"
	te.text = str(x.text)
	te.placeholder_text = "You can… When you… Once a long rest…"
	te.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	te.custom_minimum_size.y = 104 * K.S
	var look := LineEdit.new()
	K.field(look, t, 15, 9)
	for st in ["normal", "focus", "read_only"]:
		te.add_theme_stylebox_override(st, look.get_theme_stylebox(st))
	look.free()
	te.add_theme_font_override("font", t.fb)
	te.add_theme_font_size_override("font_size", int(15 * K.S))
	te.add_theme_color_override("font_color", t.text)
	te.add_theme_color_override("font_placeholder_color", Color(t.text2, 0.7))
	te.add_theme_color_override("caret_color", t.accent)
	te.text_changed.connect(func(): x.text = te.text.strip_edges().substr(0, FillIn.TEXT_MAX))
	return te

func _group(cap: String, kids: Array) -> Array:
	return [q._cap(cap), q._flow(kids.map(func(k): return q._chip(k[0], k[1], func():
		(k[2] as Callable).call()
		_trait_win(), 13.5)), 7)]

# The levels this class's subclass brings something at, by the free rules' one.
func _levels() -> Array:
	var subs: Dictionary = LevelUp.data(d.year).classes[d["class"]].get("subclasses", {})
	for k in subs:
		if Book.find("subclasses", d.year, k, d["class"]).is_empty():
			var out: Array = subs[k].keys().map(func(n): return int(n))
			out.sort()
			return out
	return [3]

func _does(x: Dictionary) -> Array:
	var out := []
	var u := U.dg(x, "uses")
	var mx = u.get("max")
	var times := []
	times.append(["Any time", u.is_empty(), func(): x.erase("uses")])
	for m in [1, 2, 3]:
		times.append([str(m), not mx is String and int(U.num(mx)) == m, func(): x["uses"] = {"max": m, "reset": str(u.get("reset", "long"))}])
	for m in ["prof"] + ([mx] if mx is String and mx != "prof" else []):
		times.append(["Proficiency bonus" if m == "prof" else Rules.SHORT[m] + " bonus", mx is String and mx == m, func(): x["uses"] = {"max": m, "reset": str(u.get("reset", "long"))}])
	if not mx is String and int(U.num(mx)) > 3:
		times.append([str(int(mx)), true, func(): pass])
	out += _group("HOW OFTEN", times)
	if not u.is_empty():
		out += _group("BACK AFTER", [["A short rest", "short"], ["A long rest", "long"], ["Dawn", "dawn"]].map(func(r): return [r[0], u.reset == r[1], func(): x.uses.reset = r[1]]))
	out += _group("IT TAKES", [["Nothing", ""], ["An action", "action"], ["A bonus action", "bonus action"], ["A reaction", "reaction"]].map(func(a): return [a[0], x.activation == a[1], func(): x.activation = a[1]]))
	var mods := func(cap: String, all: Array) -> void:  # all: [[words, the modifier]]
		out.append_array(_group(cap, all.map(func(e): return [e[0], _has(x, e[1]), _flip.bind(x, e[1])])))
	mods.call("HALF DAMAGE FROM", FillIn.DAMAGE.map(func(k): return [U.title(k), {"type": "resistance", "subType": k}]))
	mods.call("TRAINED IN", Rules.SKILLS.map(func(s): return [s[2], {"type": "proficiency", "subType": s[0]}]))
	mods.call("TRAINED IN SAVES", Rules.ABILS.map(func(k): return [Rules.SHORT[k], {"type": "proficiency", "subType": Rules.FULL[k] + "-saving-throws"}]))
	mods.call("ADVANTAGE ON SAVES AGAINST", FEARS.map(func(f): return [f[0], {"type": "advantage", "subType": "saving-throws", "restriction": f[1]}]))
	var fast: int = int(d.get("speed", 30))
	mods.call("ALSO MOVES", [["Flies", "flying"], ["Swims", "swimming"], ["Climbs", "climbing"]].map(func(s): return [s[0], {"type": "set", "subType": "innate-speed-" + s[1], "value": fast}]))
	mods.call("MORE", [["+1 armor class", {"type": "bonus", "subType": "armor-class", "value": 1}], ["+1 hit point a level", {"type": "bonus", "subType": "hit-points-per-level", "value": 1}], ["+5 speed", {"type": "bonus", "subType": "speed", "value": 5}],
		["Sees 60 feet in the dark", {"type": "sense", "subType": "darkvision", "value": 60}]])
	# What the page's reader found that has no chip here: in words, a tap takes it off.
	var shown := []
	for m in x.modifiers:
		if not m.has("chip"):
			shown.append(m)
	if shown.size():
		out += [q._cap("AND, AS IT WAS READ"), q._flow(shown.map(func(m): return q._chip(FillIn.mod_words({}, m) + "  ×", true, func():
			x.modifiers.erase(m)
			_trait_win(), 13)), 7)]
	return out

static func _same(a: Dictionary, b: Dictionary) -> bool:
	return a.type == b.type and a.subType == b.subType and str(a.get("restriction", "")).to_lower() == str(b.get("restriction", "")).to_lower() and (b.type in ["set", "sense"] or int(U.num(a.get("value"))) == int(U.num(b.get("value"))))

func _has(x: Dictionary, m: Dictionary) -> bool:
	var on := false
	for e in x.modifiers:
		if _same(e, m):
			e["chip"] = true  # shown by this one
			on = true
	return on

func _flip(x: Dictionary, m: Dictionary) -> void:
	if _has(x, m):
		x.modifiers = x.modifiers.filter(func(e): return not _same(e, m))
	else:
		x.modifiers.append(m.duplicate())

# ---------- what's in the book ----------

func _have() -> Control:
	var mine := Book.of(d.kind, d.year)
	return K.VB(6, [q._cap("IN YOUR RULEBOOKS: TAP TO CHANGE"), q._flow(mine.map(func(e): return q._chip(str(e.name), false, func():
		_edit(e, d.kind)
		_again(), 13.5)), 7)])

func _take_out() -> void:
	q._window("Take %s out?" % was, [q._l("Characters that have it keep it. It's gone from the lists for new ones.", 15, null, {"wrap": true}),
		K.HB(10, [K.expand(q._ghost("Take it out", func():
			Book.take_out(d.kind, _open)
			q._close_win()
			_start(d.kind, d.year)
			_again())), K.expand(q._gold("Leave it", q._close_win))])])

# sure: they said Yes to the question in _twice_win.
func _add(sure := false) -> void:
	var r := BP.build(d)
	if not r.ok:
		q._window("Not yet", [q._l(str(r.why).trim_suffix(".") + ".", 15, null, {"wrap": true}), q._gold("OK", q._close_win)])
		return
	var there := Book.find(d.kind, str(r.entry.year), str(r.entry.name), str(r.entry.get("class", "")))
	if not sure and not there.is_empty() and not _is_open(there):
		_twice_win([str(there.name)], _add.bind(true))
		return
	# In the opened one's place only while it's of the same year and class: the name it had, looked for in
	# another year or class, was somebody else's there, and that one went (the third review, 2026-12-23).
	var stays: bool = not _open.is_empty() and str(_open.year) == str(r.entry.year) and str(_open.get("class", "")) == str(r.entry.get("class", ""))
	Book.keep(d.kind, r.entry, was if stays else "")
	# Its class changed: it moves there. (Another year's rules: a second one, the first stays.)
	if not _open.is_empty() and str(_open.year) == str(r.entry.year) and str(_open.get("class", "")) != str(r.entry.get("class", "")):
		Book.take_out(d.kind, _open)
	if not _many.is_empty():
		_many.added.append(str(r.entry.name))
		_many_next()
		return
	if not then.is_valid():
		_clean_page(d.kind, d.year, [str(r.entry.name)])
		return
	var go := func():
		leave()
		then.call(Book.find(d.kind, d.year, str(r.entry.name), str(d.get("class", ""))))
		_again()
	if str(d.year) == _for_year or any_year:
		go.call()
		return
	# Made for the other year's rules than the character's: it went in the book and nothing else happened, with
	# no word why (the review, 2026-12-23).
	q._window("For the %s rules" % d.year, [q._l("%s is in your rulebooks, for characters who play by the %s rules. This one plays by the %s rules, so it isn't on them." % [r.entry.name, d.year, _for_year], 15, null, {"wrap": true}), q._gold("OK", q._close_win)])
	q._on_close = go

# Is it the entry this page was opened with? Changing that one needs no question.
func _is_open(e: Dictionary) -> bool:
	return not _open.is_empty() and str(_open.name).to_lower() == str(e.name).to_lower() and str(_open.year) == str(e.get("year", "")) and str(_open.get("class", "")) == str(e.get("class", ""))

# Another of that name is there: the new one took its place without a word (2026-12-23).
func _twice_win(names: Array, yes: Callable) -> void:
	var one := names.size() == 1
	q._on_close = Callable()
	q._window("Replace the one you have?" if one else "Replace the %d you have?" % names.size(), [
		q._l("%s %s in your rulebooks already. The new %s, and characters that have the old %s keep it." % [_some(names), "is" if one else "are", "one takes its place" if one else "ones take their place", "one" if one else "ones"], 15, null, {"wrap": true}),
		K.HB(10, [K.expand(q._ghost("Not now", q._close_win)), K.expand(q._gold("Replace it" if one else "Replace them", func():
			q._close_win()
			yes.call()))])])

# ---------- reading a page ----------

func _read_link() -> void:
	var url := Reader.tidy(_link)
	if url != "":
		_pasted = url
		read_one(url, "")

func read_one(url: String, title: String, which := "") -> void:
	_doing = {"url": url, "title": title, "which": which}
	_get_md(_ask_it)

# The page's words, then go: for a new link, and for one of theirs once something on the page itself is asked for.
func _get_md(go: Callable) -> void:
	if not has_wizard.call():
		_wizard_win()
		return
	_wait_win("Getting the page…")
	var mine := _doing
	fetch.call(q, str(_doing.url), func(r: Dictionary):
		if not is_same(mine, _doing):
			return  # let go meanwhile
		if not r.ok:
			_failed(str(r.why))
			return
		_doing["md"] = str(r.markdown)
		if _doing.title == "":
			_doing["title"] = str(r.title)
		go.call())

func _chosen(which: String) -> void:
	for x in _doing.get("found", []):
		if x.name == which and x.link != "":  # the page only links to it
			var deep := int(_doing.get("deep", 0)) + 1
			if deep > 2:
				_failed("That page has only names and links.")
				return
			read_one(x.link, "", "")
			_doing.merge({"listed": which, "deep": deep}, true)
			return
	_doing = _doing.duplicate()
	_doing["which"] = which
	_ask_it()

func _ask_it() -> void:
	if not _doing.has("md"):
		_get_md(_ask_it)
		return
	_wait_win("Your wizard is reading it…")
	var mine := _doing
	var kind: String = d.kind
	var links := []
	var text := BP.cut(_doing.md, _doing.which, _doing.url if _doing.which == "" else "", links)
	_asking = ask.call(q, BP.brief(kind), BP.question(kind, _doing.url, _doing.title, text, _doing.which, str(_doing.get("listed", ""))), func(r: Dictionary):
		if not is_same(mine, _doing):
			return
		_asking = null
		if not r.ok:
			_failed(str(r.why))
			return
		var a := BP.answer(kind, str(r.text), links)
		var theirs: bool = _doing.which == "" and Pages.same(_doing.url, _pasted)
		if a.has("several") and _doing.which == "":
			if theirs:
				Pages.keep(_doing.url, _doing.title, a.year, a.several)
			_doing["page_year"] = a.year
			_several(a.several, a.year if a.year != "" else str(d.year))
		elif a.has("none"):
			_failed(str(a.get("why", "There's no %s in it, your wizard says: %s" % [BP.what(kind, d.year), a.none])))
		elif not a.has("draft"):
			_failed("Your wizard's answer wasn't something the app can use. Try again.")
		else:
			if theirs:
				Pages.keep(_doing.url, _doing.title, a.draft.year, [{"kind": a.draft.kind, "name": a.draft.name, "class": a.draft.get("class", "")}])
			_own_words(a.draft))

# ---------- several on one page ----------
# The user, 2026-12-22: "are all of those imported if it's on the linked page?", then "let's just use your
# tick marks idea". Opened for one thing (a race for this character, a feat at a level-up), it's still one.

func _several(found: Array, year: String) -> void:
	if not then.is_valid():
		_doing.merge({"year": year, "found": found}, true)
		for x in found:
			x["had"] = _had_word(x, year)
		if found.size() == 1 and (found[0].had == "" or (found[0].had == "in your rulebooks" and not _doing.get("kept", false))):
			_take_these(found)
		else:
			_ticks_win(found)
		return
	var kind: String = d.kind
	var mine := found.filter(func(x): return x.kind == kind)
	if mine.is_empty():
		_failed("There's no %s in it, only: %s." % [BP.what(kind, d.year), _some(found.map(func(x): return x.name))])
		return
	_doing["found"] = mine
	if mine.size() == 1:
		_chosen(mine[0].name)
	else:
		_which_win(mine.map(func(x): return x.name))

# Why it needn't be read again, or can't be: "" for one to tick. A 2014 race's page has its subraces, and
# the free rules only one of those: that's known once it's read.
func _had_word(x: Dictionary, year: String) -> String:
	if x.kind == "subclasses" and not Maker.classes(year).has(x["class"]):
		return "no %s in the app yet" % x["class"] if x["class"] != "" else ""
	if BP.is_free({"kind": x.kind, "year": year, "class": x["class"]}, x.name) and not (x.kind == "species" and year == "2014" and x.link != ""):
		return "in the app"
	if not Book.find(x.kind, year, x.name, x["class"]).is_empty():
		return "in your rulebooks"
	return SOME if x.link != "" and Book.of(x.kind, year).any(func(e): return str(e.get("url", "")) == x.link) else ""

const SOME := "some in your rulebooks"  # a 2014 race's page has several of it: they're in it by their own names

# Names in a line, the first ones when there are many.
static func _some(names: Array, most := 8) -> String:
	return ", ".join(names) if names.size() <= most + 1 else "%s and %d more" % [", ".join(names.slice(0, most)), names.size() - most]

# By kind, and by the book or the heading the page has them under: each of those ticked in one tap too, for
# a player who has that book (the user, 2026-12-22: "they can uncheck or untick what they don't have").
# A list can be 200 long (every feat there is), so a tick changes its own row, not the window.
func _ticks_win(found: Array) -> void:
	var rows := K.VB(6)
	var year := str(_doing.get("year", d.year))
	var on := {}
	var slots := {}  # a row's place, by its number
	var heads := []  # [place, its words, its numbers]
	var foot := K.VB(0)
	var can: Array = range(found.size()).filter(func(i): return found[i].had == "")
	var fill := func(slot: Control, x: Control) -> void:
		for c in slot.get_children():
			slot.remove_child(c)
			c.queue_free()
		slot.add_child(x)
	var turn := [Callable()]  # turn[0].call(numbers, on or off)
	var draw := func(some: Array) -> void:
		for i in some:
			fill.call(slots[i], _tick_row(found[i], on.has(i), func(): turn[0].call([i], not on.has(i))))
		for h in heads:
			var full: bool = h[2].all(func(i): return on.has(i))
			fill.call(h[0], _group_head(h[1], full, func(): turn[0].call(h[2], not full)))
		var all := can.size() > 0 and can.all(func(i): return on.has(i))
		var go: Control = q._gold("Tick what you want" if on.is_empty() else ("Read it" if on.size() == 1 else "Read these %d" % on.size()), func():
			if on.size():
				_take_these(range(found.size()).filter(func(i): return on.has(i)).map(func(i): return found[i])))
		if on.is_empty():
			go.modulate.a = 0.45
		fill.call(foot, K.HB(10, ([K.expand(q._ghost("None of them" if all else "All of them", func(): turn[0].call(can if not all else on.keys(), not all)))] if can.size() else []) + [K.expand(go)]))
	turn[0] = func(some: Array, to: bool) -> void:
		for i in some:
			if to:
				on[i] = true
			else:
				on.erase(i)
		draw.call(some)
	for k in KINDS:
		var of := range(found.size()).filter(func(i): return found[i].kind == k[0])
		var groups := {}
		for i in of:
			var g: String = found[i].from
			groups[g] = groups.get(g, []) + [i]
		for g in groups:
			var cap := _kind_cap(k[0], year, of.size() > 1, g)
			var its: Array = groups[g].filter(func(i): return i in can)
			if groups.size() > 1 and its.size() > 1:
				heads.append([K.VB(0), cap, its])
				rows.add_child(heads[-1][0])
			else:
				rows.add_child(q._cap(cap.to_upper()))
			for i in groups[g]:
				slots[i] = K.VB(0)
				rows.add_child(slots[i])
	draw.call(range(found.size()))
	var about := "Your wizard reads what you tick, one at a time, and you can check each one as it's read. Nothing goes in your rulebooks until you say so."
	if year != d.year:
		about = "They're for the %s rules. " % year + about
	var again := []
	if _doing.get("kept", false):  # the page may have more on it by now
		var link := K.P({}, q._l("Look at the page again", 14, t.accent), [0, 3, 14, 4])
		link.set_meta("say", "Look at the page again")
		again = [K.HB(0, [K.on_tap(link, read_one.bind(str(_doing.url), "")), K.expand(K.gap(0))])]
	q._on_close = Callable()
	q._window("What do you want from it?", [q._dim(about)] + again + [rows], foot)
	q._win.set_meta("stays", true)  # a tap beside it doesn't lose what the wizard found
	q._on_close = _let_go

func _group_head(cap: String, full: bool, fn: Callable) -> Control:
	var x := K.P({}, q._l("None" if full else "All", 13.5, t.accent), [14, 5, 4, 5])
	x.set_meta("say", "%s of %s" % ["None" if full else "All", cap])
	return K.HB(8, [K.expand(K.center_v(q._cap(cap.to_upper()))), K.on_tap(x, fn)])

func _tick_row(x: Dictionary, on: bool, fn: Callable) -> Control:
	var box := K.P({"fill": t.accent if on else t.chip.fill, "radius": 6, "border": t.accent, "bw": 1.3}, K.glyph("check", t.bg.fill2, 15) if on else K.gap(15, 15), [4, 4, 4, 4])
	var row := [K.center_v(box), K.expand(K.center_v(q._l(x.name, 16, t.accent if on else t.text, {"wrap": true})))]
	var never: bool = not x.had in ["", "in your rulebooks", SOME]
	var side: String = x.had if never else ", ".join([x["class"], x.had].filter(func(s): return s != ""))
	if side != "":
		row.append(K.center_v(q._l(side, 12.5, t.text2)))
	var p := K.P(q._lit().merged({"radius": 12}, true) if on else {"fill": Color(t.text2, 0.07), "radius": 12, "border": Color(t.text2, 0.2), "bw": 1.0}, K.HB(12, row), [12, 9, 13, 9])
	p.set_meta("say", x.name)
	if never:  # nothing to add
		box.modulate.a = 0.0
		p.modulate.a = 0.6
		return p
	return K.on_tap(p, fn)

func _take_these(items: Array) -> void:
	if not has_wizard.call():
		_wizard_win()
		return
	if not _doing.has("md") and items.any(func(x): return x.link == ""):
		_get_md(_take_these.bind(items))
		return
	var page := {"state": "", "url": _doing.url, "title": _doing.title, "md": _doing.get("md", ""), "deep": 0, "on": true}
	var all: Array = items.map(func(x): return x.merged(page).merged({"which": x.name if x.link == "" else ""}))
	for i in all.size():
		all[i]["n"] = i
	_many = {"year": d.year, "page_year": str(_doing.get("page_year", "")), "at": 0, "added": [], "had": [], "items": all,
		"list": all.size() > 1, "look": {}, "stopped": false, "next": all.size(), "scroll": 0, "url": str(_doing.url), "title": str(_doing.title)}
	_read_on()
	_list_keep()
	if _listing():
		q._on_close = Callable()
		q._drop_win()
		_again()
	else:
		_many_show()

# The next of them nobody has read yet, of those still ticked; one at a time.
func _read_on() -> void:
	var items: Array = _many.get("items", [])
	if items.any(func(x): return x.state == "reading"):
		return
	var left := items.filter(_to_read)
	if left.is_empty():
		return
	left[0].state = "reading"
	_list_touch(left[0])
	_open_it(left[0])

func _to_read(x: Dictionary) -> bool:
	return x.state == "" and x.get("on", true) and (not _many.get("stopped", false) or x.get("now", false))

# Its own page first, when the list had only its name and a link; or the page again, for a list kept for later
# (the page's words aren't kept).
func _open_it(x: Dictionary) -> void:
	if x.link == "" and str(x.get("md", "")) == "" and _many.get("pages", {}).has(x.url):
		x.md = _many.pages[x.url]
	if not _needs_page(x):
		_read_it(x)
	elif not x.get("coming", false):
		_get_page(x)

func _needs_page(x: Dictionary) -> bool:
	return x.link != "" or str(x.get("md", "")) == ""

func _get_page(x: Dictionary) -> void:
	var m := _many
	var again: bool = x.link == ""
	var url: String = x.url if again else x.link
	x["coming"] = true
	fetch.call(q, url, func(r: Dictionary):
		if not is_same(m, _many):
			return
		x.coming = false
		if r.ok and again:
			x.md = str(r.markdown)
			if not m.has("pages"):
				m["pages"] = {}
			m.pages[url] = x.md
		elif r.ok:
			x.merge({"link": "", "url": url, "title": str(r.title), "md": str(r.markdown), "deep": x.deep + 1}, true)
		if x.state != "reading":  # fetched ahead: read when its turn comes, or asked for again then
			return
		if r.ok:
			_read_it(x)
		else:
			x.why = str(r.why)
			_many_done(x, "failed"))

func _read_it(x: Dictionary) -> void:
	var m := _many
	for y in m["items"]:  # the next one's page meanwhile
		if y.state == "" and y.get("on", true) and _needs_page(y) and not (y.link == "" and m.get("pages", {}).has(y.url)):
			if not y.get("coming", false) and not (y.link == "" and y.url == x.url):
				_get_page(y)
			break
	var links := []
	var text := BP.cut(x.md, x.which, x.url if x.which == "" else "", links)
	_asking = ask.call(q, BP.brief(x.kind), BP.question(x.kind, x.url, x.title, text, x.which, x.name), func(r: Dictionary):
		if not is_same(m, _many) or x.state != "reading":
			return  # let go, or stopped meanwhile
		_asking = null
		var a: Dictionary = BP.answer(x.kind, str(r.text), links, m.page_year) if r.ok else {}
		if a.has("several") and x.which == "":
			_its_kinds(x, a.several.filter(func(o): return o.kind == x.kind))
			return
		if not a.has("draft"):
			x.why = str(r.why) if not r.ok else (str(a.get("why", "Your wizard says: %s" % a.none)) if a.has("none") else "Your wizard's answer wasn't something the app can use.")
			_many_done(x, "failed")
			return
		x.draft = a.draft
		x.draft.url = x.url
		x.draft.site = FillIn.site_of(x.url)
		if x.get("renamed", false):
			x.draft.name = x.name
		if x.kind == "subclasses" and x["class"] in Maker.classes(x.draft.year):
			x.draft["class"] = x["class"]
		if BP.is_free(x.draft, str(x.draft.name)):
			_many_done(x, "had")
			return
		_reword(x.draft, x.md, func(): return is_same(m, _many) and x.state == "reading", _many_done.bind(x, "ready")))

# The page behind a link has several of its own (a 2014 elf's: each kind of elf): all of them take its place,
# without what the app has or the list has already.
func _its_kinds(x: Dictionary, found: Array) -> void:
	found = found.filter(func(o): return o.link == "" or x.deep < 2)
	if found.is_empty():
		x.why = "Its page has only names too."
		_many_done(x, "failed")
		return
	if found.size() == 1:
		x.merge({"which": found[0].name if found[0].link == "" else "", "link": found[0].link}, true)
		_open_it(x)
		return
	var year: String = _many.page_year if _many.page_year != "" else _many.year
	var items: Array = _many["items"]
	var more := []
	for o in found:
		if _had_word(o, year) == "in the app":
			_many.had.append(o.name)
		elif not items.any(func(y): return not is_same(x, y) and y.kind == o.kind and y.name.to_lower() == o.name.to_lower()):
			more.append(o.merged({"state": "", "url": x.url, "title": x.title, "md": x.md, "deep": x.deep, "which": o.name if o.link == "" else "",
				"on": x.get("on", true), "n": _many.next}).merged({"class": x["class"]} if o["class"] == "" else {}, true))
			_many.next += 1
	if more.is_empty():
		_many_done(x, "had")
		return
	var i := range(items.size()).filter(func(n): return is_same(items[n], x))[0] as int
	_many["items"] = items.slice(0, i) + more + items.slice(i + 1)
	if not _listing():  # one became several: the list, in place of "Your wizard is reading it"
		_many.list = true
		q._on_close = Callable()
		q._drop_win()
	_read_on()
	_list_keep()
	if _many.look.is_empty():
		_again()

func _many_done(x: Dictionary, state: String) -> void:
	x.state = state
	x.erase("now")
	if state == "had" and not U.dg(x, "draft").is_empty():
		_many.had.append(str(x.draft.name))
	if state == "ready":
		x["look"] = _why_not(x.draft)
	_read_on()
	_list_keep()
	if _listing():
		_list_touch(x)
	elif is_same(_many["items"][_many.at], x):
		_many_show()
	else:
		_many_say()

# The one whose turn it is: on the page once it's read.
func _many_show() -> void:
	var x: Dictionary = _many["items"][_many.at]
	match x.state:
		"ready":
			d = BP.blank(x.kind, _many.year)  # the year they chose, to say when the page is the other's
			_got(x.draft)
		"had":
			_many_next()
		"failed":
			_doing = {}
			q._on_close = Callable()
			q._window("Couldn't read %s" % x.name, [q._l(x.why, 15, null, {"wrap": true}), K.HB(10, [K.expand(q._ghost("Skip it", _many_next)), K.expand(q._gold("Try again", func():
				x.state = ""
				_read_on()
				_many_show()))])])
			q._win.set_meta("stays", true)
			q._on_close = _let_go
		_:
			_doing = {"url": x.url, "title": x.title, "md": x.md, "which": x.name}
			_wait_win("Your wizard is reading it…" if _many["items"].size() == 1 else "Your wizard is reading it, %d of %d…" % [_many.at + 1, _many["items"].size()])

func _many_next() -> void:
	_many.at += 1
	if _many.at < _many["items"].size():
		_many_show()
	else:
		_many_end()

# All of them seen, or stopped: a clean page, saying what went in the book.
func _many_end() -> void:
	if _listing():
		Pages.drop_list(str(_many.url))
	var added: Array = _many.added
	var had: Array = _many.had
	var kind: String = _many["items"][0].kind
	var year: String = _many.page_year if _many.page_year != "" else _many.year
	_drop_many()
	q._on_close = Callable()
	q._drop_win()
	_clean_page(kind, year, added, had)

func _clean_page(kind: String, year: String, added: Array, had := []) -> void:
	_link = ""
	_start(kind, year)
	_note = " ".join([["In your rulebooks now", added], ["In the app already", had]].filter(func(x): return x[1].size()).map(func(x): return "%s: %s." % [x[0], _some(x[1])]))
	_again()

func _drop_many() -> void:
	if _many.is_empty():
		return
	_many = {}
	_slots = {}
	if is_instance_valid(_asking):
		_asking.cancel()
	_asking = null

func _let_go() -> void:
	super()
	if not _many.is_empty():
		_many_end.call_deferred()

# Where they are in it. Only this row changes while the next is read: they may be typing in the page.
func _many_say() -> void:
	if not is_instance_valid(_many_row) or _many.is_empty():
		return
	for c in _many_row.get_children():
		_many_row.remove_child(c)
		c.queue_free()
	var items: Array = _many["items"]
	if _listing():
		var heading := str(_many.look.get("from", ""))
		_many_row.add_child(q._cap("FROM THIS PAGE" + (" · " + heading.to_upper() if heading != "" else "")))
		return
	if items.size() < 2:
		return
	var after: Array = items.slice(_many.at + 1)
	var said: Array = after.map(func(x): return str(x.name) + {"ready": " (read)", "reading": " (being read)", "failed": " (not read)"}.get(x.state, ""))
	var from: String = items[_many.at].from
	_many_row.add_child(K.VB(2, [q._cap("%d OF %d FROM THIS PAGE%s" % [_many.at + 1, items.size(), " · " + from.to_upper() if from != "" else ""]), q._dim("Next: %s." % _some(said, 3) if said.size() else "The last one.")]))

# ---------- the list that fills in ----------
# The user's pick, 2026-12-22 ("for the big list, let's go with your suggestion": A of
# mockups/shots/app/book-all-options.jpg): they're all read while the player watches or does something else;
# a tap checks one, what they don't want is unticked, and the lot goes in the book in one tap, the ones read so
# far too while the rest are read.

func _listing() -> bool:
	return _many.get("list", false)

# The rules the page is for, or the ones they chose.
func _list_year() -> String:
	return str(_many.page_year) if str(_many.page_year) != "" else str(_many.year)

# A kind's heading, and the page's own heading for it: "RACES · HILLS AND MOORS".
func _kind_cap(kind: String, year: String, several: bool, heading: String) -> String:
	var word := BP.what(kind, year)
	var many := word if word.ends_with("s") else word + ("es" if word.ends_with("ss") else "s")
	return (many if several else word) + (" · " + heading if heading != "" else "")

func _list_page(col: Control, v: Control, foot: Control) -> void:
	col.add_child(q._head("From this page"))
	_list_top = K.VB(8)
	v.add_child(_list_top)
	_slots = {}
	var items: Array = _many["items"]
	for k in KINDS:
		var of := items.filter(func(x): return x.kind == k[0])
		var groups := {}
		for x in of:
			var g := str(x.get("from", ""))
			groups[g] = groups.get(g, []) + [x]
		for g in groups:
			var rows := [q._cap(_kind_cap(k[0], _list_year(), of.size() > 1, g).to_upper())]
			for x in groups[g]:
				_slots[x.n] = K.VB(0, [_list_row(x)])
				rows.append(_slots[x.n])
			v.add_child(K.VB(6, rows))
	_list_foot = K.VB(0)
	foot.add_child(_list_foot)
	_list_fill()

# One row again, and what's above and under the list: the rest stays as it is, they may be scrolling.
func _list_touch(x: Dictionary) -> void:
	if not _listing() or not _many.look.is_empty():
		return
	var slot = _slots.get(x.get("n", -1))
	if is_instance_valid(slot):
		for c in slot.get_children():
			slot.remove_child(c)
			c.queue_free()
		slot.add_child(_list_row(x))
	_list_fill()

func _list_fill() -> void:
	if not is_instance_valid(_list_top) or not is_instance_valid(_list_foot):
		return
	for slot in [_list_top, _list_foot]:
		for c in slot.get_children():
			slot.remove_child(c)
			c.queue_free()
	var wanted: Array = _many["items"].filter(func(x): return x.get("on", true) or not x.state in ["", "reading"])
	var done := wanted.filter(func(x): return not x.state in ["", "reading"])
	var failed := done.filter(func(x): return x.state == "failed").size()
	var going := _going()
	var short := done.size() < wanted.size()
	var n := _addable().size()
	var said: String
	if going:
		said = "%d of %d read." % [done.size(), wanted.size()] + (" You can add what's ready now." if n else "")
	elif short:
		said = "Stopped at %d of %d." % [done.size(), wanted.size()]
	elif failed:
		said = "All read but one: tap it to see why." if failed == 1 else "All read but %d: tap them to see why." % failed
	else:
		said = "All read."
	_list_top.add_child(q._l(said, 14.5, null, {"wrap": true}))
	_list_top.add_child(K.bar(float(done.size()) / maxf(1.0, wanted.size()), Color(t.text2, 0.18), t.accent, 7.0))
	if not going and short:
		var more := K.P({}, q._l("Read the rest", 14, t.accent), [0, 3, 14, 4])
		more.set_meta("say", "Read the rest")
		_list_top.add_child(K.HB(0, [K.on_tap(more, _read_rest), K.expand(K.gap(0))]))
	if _list_year() != str(_many.year):
		_list_top.add_child(q._dim("They're for the %s rules." % _list_year()))
	_list_top.add_child(q._dim("Tap one to check it. Untick what you don't want."))
	if n == 0 and not going:
		_list_foot.add_child(q._gold("Done", _done))
		return
	var go: Control = q._gold("Nothing ready yet" if n == 0 else ("Add this one" if n == 1 else "Add these %d" % n), _add_these)
	if n == 0:
		go.modulate.a = 0.45
	_list_foot.add_child(K.HB(10, [K.expand(q._ghost("Stop" if going else "Done", _stop if going else _done)), K.expand(go)]))

func _list_row(x: Dictionary) -> Control:
	var st: String = x.state
	var on: bool = x.get("on", true) and not st in ["had", "added"]
	var stopped: bool = _many.get("stopped", false) and not x.get("now", false)
	var said: Array  # its words, their colour, and whether a tap opens it
	match st:
		"reading": said = ["being read…", t.text2, false]
		"ready": said = ["read", t.success, true] if str(x.get("look", "")) == "" else ["needs a look", t.accent, true]
		"failed": said = ["couldn't read", t.danger, true]
		"had": said = ["in the app", t.text2, false]
		"added": said = ["in your rulebooks", t.success, false]
		_: said = [("not read" if stopped else "waiting") if on else "", t.text2, false]
	var right := [K.center_v(q._l(said[0], 12.5, said[1]))] if said[0] != "" else []
	if said[2]:
		right.append(K.center_v(K.icon("chevron", said[1], 11)))
	var name_ := str(U.dg(x, "draft").get("name", x.name))  # once read, as it was checked
	var body := K.P({}, K.HB(8, [K.expand(K.center_v(q._l(name_, 16, t.accent if on else t.text, {"wrap": true})))] + right), [0, 3, 0, 3])
	body.set_meta("say", name_)
	var kids := []
	if st in ["had", "added"]:  # nothing to tick: where the box would be, so the names line up
		kids.append(K.center_v(K.gap(23, 23)))
	else:
		K.on_tap(body, _look.bind(x))
		var box := K.P({"fill": t.accent if on else t.chip.fill, "radius": 6, "border": t.accent, "bw": 1.3}, K.glyph("check", t.bg.fill2, 15) if on else K.gap(15, 15), [4, 4, 4, 4])
		var hit := K.P({}, box, [0, 2, 6, 2])
		hit.set_meta("say", ("Untick " if on else "Tick ") + name_)
		kids.append(K.center_v(K.on_tap(hit, _flip_one.bind(x))))
	var p := K.P(q._lit().merged({"radius": 12}, true) if on else {"fill": Color(t.text2, 0.07), "radius": 12, "border": Color(t.text2, 0.2), "bw": 1.0},
		K.HB(10, kids + [K.expand(body)]), [12, 7, 13, 7])
	if st in ["had", "added"]:
		p.modulate.a = 0.6
	return p

# Something is still to be read: a ticked one waiting, or the one being read.
func _going() -> bool:
	return _many["items"].any(func(x): return x.state == "reading" or _to_read(x))

# Ticked, read, and right as it is.
func _addable() -> Array:
	return _many.get("items", []).filter(func(x): return x.get("on", true) and x.state == "ready" and str(x.get("look", "")) == "")

# Why it can't go in the book as it is ("" when it can).
func _why_not(x: Dictionary) -> String:
	var r := BP.build(x)
	if not r.ok:
		return str(r.why).trim_suffix(".") + "."
	if x.traits.any(func(y): return str(y.text) == ""):
		return "One has no words: your wizard's were the page's own. Tap it to write yours."
	return ""

# Unticked, one still to be read isn't read; ticked again, it is.
func _flip_one(x: Dictionary) -> void:
	x.on = not x.get("on", true)
	if x.on and x.state == "" and _many.get("stopped", false):
		x["now"] = true
	_read_on()
	_list_keep()
	_list_touch(x)

func _look(x: Dictionary) -> void:
	match x.state:
		"ready":
			_many.look = x
			_many.scroll = q._sc.scroll_vertical if is_instance_valid(q._sc) else 0
			if is_instance_valid(q._sc):
				q._sc.set_meta("page", "")  # the page opens at its top, not where the list was
			d = x.draft
			_opened(Book.find(d.kind, d.year, d.name, str(d.get("class", ""))))
			_note = str(x.get("look", ""))
			if d.year != str(_many.year):
				_note = ("It's written for the %s rules. Check that your rulebook is too. " % d.year + _note).strip_edges()
			_again()
		"failed":
			_failed_win(x)
		"", "reading":
			_flip_one(x)

# Back to the list: what they changed is kept, and it's ticked or not.
func _to_list(keep: bool) -> void:
	var x: Dictionary = _many.look
	x.draft = d
	x.on = keep
	x["look"] = _why_not(d)
	_many.look = {}
	_list_keep()
	_start(x.kind, str(_many.year))
	if is_instance_valid(q._sc):
		q._sc.set_meta("page", "")
	_again()
	q._scroll_to.call_deferred(int(_many.scroll))

func _looks_right() -> void:
	var why := _why_not(d)
	if why != "":
		q._window("Not yet", [q._l(why, 15, null, {"wrap": true}), q._gold("OK", q._close_win)])
		return
	_to_list(true)

func _failed_win(x: Dictionary) -> void:
	q._on_close = Callable()
	q._window("Couldn't read %s" % x.name, [q._l(str(x.get("why", "")), 15, null, {"wrap": true}), K.HB(10, [
		K.expand(q._ghost("Leave it out", func():
			x.on = false
			q._close_win()
			_list_keep()
			_list_touch(x))),
		K.expand(q._gold("Try again", func():
			x.merge({"state": "", "on": true, "now": true}, true)
			q._close_win()
			_read_on()
			_list_keep()
			_list_touch(x)))])])

func _stop() -> void:
	_many.stopped = true
	for x in _many["items"]:
		x.erase("now")
		if x.state == "reading":
			x.state = ""
	if is_instance_valid(_asking):
		_asking.cancel()
	_asking = null
	_list_keep()
	_again()

func _read_rest() -> void:
	_many.stopped = false
	_read_on()
	_again()

# Ones whose tick already said "in your rulebooks" were read again on purpose.
func _add_these(sure := false) -> void:
	var these := _addable()
	if these.is_empty():
		return
	var twice := these.filter(func(x): return str(x.get("had", "")) != "in your rulebooks" and not Book.find(x.draft.kind, x.draft.year, str(x.draft.name).strip_edges(), str(x.draft.get("class", ""))).is_empty())
	if twice.size() and not sure:
		_twice_win(twice.map(func(x): return str(x.draft.name)), _add_these.bind(true))
		return
	for x in these:
		var r := BP.build(x.draft)
		if not r.ok:
			continue
		Book.keep(x.draft.kind, r.entry, str(Book.find(x.draft.kind, x.draft.year, str(r.entry.name), str(x.draft.get("class", ""))).get("name", "")))
		x.state = "added"
		_many.added.append(str(r.entry.name))
	q._close_win()
	if _going() or _to_check().size():
		_list_keep()
		_again()  # the rest are still read, or some need a look
	else:
		_many_end()

# Finished with the list: what's ticked and not in the book is asked about first, the ones that need a look too.
func _done() -> void:
	if _addable().size() or _to_check().size():
		_unadded_win()
	else:
		_many_end()

# Ticked and read, but something in it is still for them to do.
func _to_check() -> Array:
	return _many.get("items", []).filter(func(x): return x.get("on", true) and x.state == "ready" and str(x.get("look", "")) != "")

func _unadded_win() -> void:
	var n := _addable().size()
	var m := _to_check().size()
	var one := func(k: int, a: String, b: String) -> String: return a if k == 1 else b
	var out := func():
		q._drop_win()
		_many_end()
	q._on_close = Callable()
	if n == 0:  # only ones that need a look
		q._window("Leave out the %s that %s a look?" % [one.call(m, "one", str(m)), one.call(m, "needs", "need")], [
			q._l("Your wizard read %s, but %s something from you before %s can go in your rulebooks." % [one.call(m, "it", "them"), one.call(m, "it needs", "each needs"), one.call(m, "it", "they")], 15, null, {"wrap": true}),
			K.HB(10, [K.expand(q._ghost(one.call(m, "Leave it out", "Leave them out"), out)), K.expand(q._gold(one.call(m, "Check it", "Check them"), func():
				q._close_win()
				_look(_to_check()[0])))])])
		return
	var said := "%s read and ready. Left out, %s not in your rulebooks." % [one.call(n, "It's", "They're"), one.call(n, "it's", "they're")]
	if m:
		said += " %s first: close this to check %s." % [one.call(m, "One more needs a look", "%d more need a look" % m), one.call(m, "it", "them")]
	q._window("Add the %s you ticked?" % one.call(n, "one", str(n)), [q._l(said, 15, null, {"wrap": true}),
		K.HB(10, [K.expand(q._ghost(one.call(n + m, "Leave it out", "Leave them out"), out)), K.expand(q._gold(one.call(n, "Add it", "Add them"), _add_these))])])

# ---------- a list kept for later ----------

# Something on it is still to be read or added.
func _worth_keeping() -> bool:
	return _many.get("items", []).any(func(x): return x.get("on", true) and x.state in ["", "reading", "ready", "failed"])

func _list_keep() -> void:
	if not _listing():
		return
	if _worth_keeping():
		Pages.keep_list(_many)
	else:
		Pages.drop_list(str(_many.url))

# Back from the list: kept as it is for later (the card on the first page), and the reading stops.
func _list_away() -> void:
	if not _worth_keeping():
		_many_end()
		return
	var kind: String = _many["items"][0].kind
	var year := _list_year()
	_list_keep()
	_drop_many()
	q._on_close = Callable()
	q._drop_win()
	_clean_page(kind, year, [])

func _unfinished(m: Dictionary) -> Control:
	var items: Array = m["items"].filter(func(x): return x.on)
	var read := items.filter(func(x): return x.state == "ready").size()
	var left := items.filter(func(x): return x.state in ["", "failed"]).size()
	var title: String = m.title if m.title != "" else FillIn.site_of(m.url)
	var said := []
	if read:
		said.append("%d read, not in your rulebooks yet" % read)
	if left:
		said.append("%d still to read" % left)
	var x := K.P(q._lit().merged({"radius": 12, "fill": Color(t.accent, 0.08), "bw": 1.0}, true), K.HB(10, [
		K.expand(K.VB(1, [q._cap("NOT FINISHED"), q._l(title, 16, null, {"wrap": true}), q._dim(" · ".join(said))])),
		K.center_v(q._l("Open", 14, t.accent)), K.center_v(K.icon("chevron", t.accent, 12))]), [13, 9, 12, 10])
	x.set_meta("say", "Not finished: " + title)
	K.on_hold(x, _forget_win.bind(title, str(m.url)))
	return K.on_tap(x, _list_back.bind(str(m.url)))

# As it was when they left it; what's still to read waits for "Read the rest".
func _list_back(url: String) -> void:
	var m := Pages.the_list(url)
	if m.is_empty():
		_again()
		return
	_many = m.merged({"at": 0, "list": true, "look": {}, "scroll": 0, "stopped": m["items"].any(func(x): return x.on and x.state == ""),
		"next": 1 + m["items"].reduce(func(a, x): return maxi(a, int(x.n)), 0)}, true)
	for x in _many["items"]:
		if x.state == "ready":
			x["look"] = _why_not(x.draft)
	if is_instance_valid(q._sc):
		q._sc.set_meta("page", "")
	_again()

func _forget_win(title: String, url: String) -> void:
	q._window("Forget this list?", [q._l("%s. What's read and not added is gone; what you added stays in your rulebooks." % title, 15, null, {"wrap": true}),
		K.HB(10, [K.expand(q._ghost("Forget it", func():
			Pages.drop_list(url)
			q._close_win()
			_again())), K.expand(q._gold("Keep it", q._close_win))])])

func _own_words(x: Dictionary) -> void:
	x.url = _doing.url
	x.site = FillIn.site_of(_doing.url)
	if BP.copied(x, _doing.md).size():
		_wait_win("Your wizard is putting it in its own words…")
	var mine := _doing
	_reword(x, _doing.md, func(): return is_same(mine, _doing), _got.bind(x))

# The page's own sentences don't go in the app: those are asked for again, twice at most.
# still: is this reading going on?
func _reword(x: Dictionary, page_: String, still: Callable, done: Callable, turn := 1) -> void:
	var near := BP.copied(x, page_)
	if near.is_empty() or turn > 2:
		done.call()
		return
	_asking = ask.call(q, BP.brief(x.kind), BP.reword(x, near, page_), func(r: Dictionary):
		if not still.call():
			return
		_asking = null
		BP.reworded(x, near, str(r.get("text", "")), page_, turn == 2)
		_reword(x, page_, still, done, turn + 1))

func _got(x: Dictionary) -> void:
	_doing = {}
	_note = ""
	if x.year != d.year:
		_note = "It's written for the %s rules. Check that your rulebook is too." % x.year
	d = x
	_opened(Book.find(d.kind, d.year, d.name, str(d.get("class", ""))))
	if d.traits.any(func(y): return str(y.text) == ""):
		_note += (" " if _note != "" else "") + "One has no words: your wizard's were the page's own. Tap it to write yours."
	if was != "":
		_note += (" " if _note != "" else "") + "One by this name is in your rulebooks already: keep this one, and it takes its place."
	q._on_close = Callable()
	q._drop_win()
	_again()
