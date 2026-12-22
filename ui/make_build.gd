# Follow a build (mockups/shots/app/creator-build-flow.jpg). "Find a build": Tabletop Builds' own list, any
# page's link, or their own, level by level. A page is read by the wizard (core/page_reader.gd,
# core/build_page.gd): only its picks are taken, its site is named and linked, and the player looks the plan
# over before anything is made. Then the page for a plan, "Check the plan": the scores, what's allowed and what's weak, each level with what it brings and a
# Pick where the player has a choice, and Start at level 1. The plan and its rules: core/build_plan.gd.
# One of ui/make_quick.gd's pages: q draws the parts, the windows and who they got.
extends RefCounted

const K := preload("res://ui/kit.gd")
const U := preload("res://core/util.gd")
const Rules := preload("res://core/engine.gd")
const LevelUp := preload("res://core/level_up.gd")
const Maker := preload("res://core/maker.gd")
const Multi := preload("res://core/multiclass.gd")
const Build := preload("res://core/build_plan.gd")
const FillIn := preload("res://core/fill_in.gd")
const Page := preload("res://core/build_page.gd")
const Reader := preload("res://core/page_reader.gd")
const AgentLink := preload("res://core/agent_link.gd")
const FreeWizard := preload("res://ui/free_wizard.gd")

var q: Control  # ui/make_quick.gd
var t: Dictionary
var b := {}
var who := {}  # a character already in play: its levels are done, the plan goes on from them
var cache := []  # core/build_plan.gd walk's
var _read := {}  # the choice whose words are shown in a level's window: {key: id}
var _feat_open := false
var _sub_open := false
var _all_names := false  # every name the free rules lack, not only the first few

# Finding one.
static var list := []  # the site's builds, once read (core/build_page.gd menu)
var kind := "Builds"
var _no_list := ""  # why there's no list
var _listing := false
var _link := ""  # what's typed in the field
var _doing := {}  # the page being read: {url, title, md, which}
var _asking: Node
var _note := ""  # what to say on top of a plan just read
var fetch: Callable = Reader.fetch  # a check gives its own page and its own wizard
var ask: Callable = Reader.ask
var has_wizard: Callable = AgentLink.set_up

func _init(quick: Control) -> void:
	q = quick
	t = q.t
	b = Build.blank(str(q.c.year))

func for_character(ch: Dictionary) -> void:
	who = ch
	b = Build.caught_up(ch)

# ---------- find a build ----------

func find_page(col: Control, v: Control, foot: Control) -> void:
	if who.is_empty():
		q.c.year = b.year
	var slim: bool = q.size.x < 390 * K.S
	col.add_child(q._head("Follow a build", null if slim or not who.is_empty() else _years()))
	if slim and who.is_empty():
		v.add_child(K.HB(8, [K.expand(q._cap("RULES")), _years()]))
	if who.is_empty() and b.levels.size():
		v.add_child(_way("Go on with your plan", "%s, %d level%s." % [Build.title(b), b.levels.size(), "" if b.levels.size() == 1 else "s"], func():
			q.page = "plan"
			_again()))
	if not has_wizard.call():
		var x := K.P({"fill": Color(t.accent, 0.12), "radius": 12, "border": Color(t.accent, 0.7), "bw": 1.0},
			K.HB(10, [K.expand(q._l("A wizard reads the page for you, and none is set up yet.", 14, null, {"wrap": true})), K.center_v(q._chip("Set one up", true, _wizard_win, 13.5))]), [13, 10, 10, 11])
		v.add_child(x)
	v.add_child(_site_card())
	v.add_child(_link_card())
	v.add_child(_way("Write my own", "Pick each level yourself. No wizard needed.", func():
		if who.is_empty() and str(b.url) != "":  # the one they read is somebody's: theirs starts empty
			b = Build.blank(b.year)
			_note = ""
		q.page = "plan"
		_again()))

func _way(title: String, words: String, fn: Callable) -> Control:
	var x: Control = q._card([K.HB(10, [K.expand(K.VB(2, [K.L(title, t.fh, 18, t.text), q._dim(words)])), K.center_v(K.icon("chevron", t.accent, 14))])])
	x.set_meta("say", title)
	return K.on_tap(x, fn)

func _site_card() -> Control:
	var open := K.P({}, q._l("Open the site", 13.5, t.accent), [8, 3, 0, 5])
	open.set_meta("say", "Open the site")
	K.on_tap(open, func(): OS.shell_open(Page.SITE + "category/builds/"))
	var kids := [K.HB(8, [K.expand(K.L(Page.SITE_NAME, t.fh, 20, t.accent)), K.center_v(open)]),
		q._dim("Written by the people at tabletopbuilds.com. The app reads the one you pick.")]
	if list.is_empty():
		if _no_list == "":
			kids.append(q._l("Looking at the site…", 14, t.text2))
			_load_list.call_deferred()
		else:
			kids.append(q._l(_no_list, 14, null, {"wrap": true}))
			kids.append(K.HB(0, [q._chip("Try again", false, func():
				_no_list = ""
				_again()), K.expand(K.gap(0))]))
		return q._card(kids, false, 8)
	kids.append(q._flow(Page.KINDS.filter(func(k): return list.any(func(e): return e.kind == k)).map(func(k): return q._chip(k, kind == k, func():
		kind = k
		_again(), 13.5)), 7))
	var rows := K.VB(0)
	var these := list.filter(func(e): return e.kind == kind)
	for i in these.size():
		if i > 0:
			rows.add_child(K.line(Color(t.text2, 0.14)))
		var e: Dictionary = these[i]
		rows.add_child(_row_of(str(e.title), Page.was_read(e.url), read_one.bind(str(e.url), str(e.title))))
	kids.append(rows)
	return q._card(kids, false, 8)

func _row_of(title: String, had: bool, fn: Callable) -> Control:
	var x := K.P({}, K.HB(8, [K.expand(q._l(title, 15, null, {"wrap": true}))] + ([K.center_v(q._l("Read", 12, t.success))] if had else []) + [K.center_v(K.icon("chevron", t.text2, 12))]), [0, 9, 0, 10])
	x.set_meta("say", title)
	return K.on_tap(x, fn)

func _load_list() -> void:
	if _listing:
		return
	_listing = true
	fetch.call(q, Page.SITE, func(r: Dictionary):
		_listing = false
		list = Page.menu(str(r.get("html", ""))) if r.ok else []
		_no_list = "" if list.size() else (str(r.why) if not r.ok else "The app can't find the list on the site any more. Open the site, and paste a build's link below.")
		if q.page == "find":
			_again())

func _link_card() -> Control:
	var le := _field("BuildLink", _link, "https://…", func(x: String): _link = x)
	le.max_length = 400
	le.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_URL
	le.text_submitted.connect(func(_x): _read_link())
	var go := K.P({"fill": t.accent, "radius": 11}, K.center(q._l("Read it", 15, t.bg.fill2)), [15, 8, 15, 9])
	go.set_meta("say", "Read it")
	K.on_tap(go, _read_link)
	return q._card([K.L("Another site", t.fh, 18, t.text), q._dim("Found one somewhere else? Paste its link."),
		K.HB(8, [K.expand(le), go]), q._dim("Your wizard reads the page. Check the year: 2014 and 2024 builds don't mix.")], false, 8)

func _read_link() -> void:
	var url := Reader.tidy(_link)
	if url == "":
		return
	read_one(url, "")

func _wizard_win() -> void:
	var f = FreeWizard.new()
	f.t = t
	f.intro = "Reading a page needs a wizard. It's free with an account you may already have, and it takes a minute:"
	f.outro = "Other ways are behind the gear on the character list."
	f.done.connect(func(_p):
		AgentLink.reset_all(q.get_tree())
		q._close_win()
		_again())
	q._window("Set up your wizard", [f])

# ---------- reading it ----------

# A page of theirs or the site's: fetched, "Which one?" when it has several, read by the wizard, then the plan.
func read_one(url: String, title: String, which := "") -> void:
	if Page.kept(url, which).size():
		_got(Page.kept(url, which))
		return
	if not has_wizard.call():
		_wizard_win()
		return
	_doing = {"url": url, "title": title, "which": which}
	_wait_win("Getting the page…")
	var mine := _doing
	fetch.call(q, url, func(r: Dictionary):
		if not is_same(mine, _doing):
			return  # let go meanwhile
		if not r.ok:
			_failed(str(r.why))
			return
		_doing["md"] = str(r.markdown)
		if title == "":
			_doing["title"] = str(r.title)
		var parts := Page.parts(_doing.md)
		if parts.size() and which == "":
			_which_win(parts)
		else:
			_ask_it())

func _ask_it() -> void:
	_wait_win("Your wizard is reading it…")
	var mine := _doing
	_asking = ask.call(q, Page.BRIEF, Page.question(_doing.url, _doing.title, Page.cut(_doing.md, _doing.which), _doing.which), func(r: Dictionary):
		if not is_same(mine, _doing):
			return
		_asking = null
		if not r.ok:
			_failed(str(r.why))
			return
		var a := Page.answer(str(r.text))
		if a.has("builds") and _doing.which == "":
			_which_win(a.builds)
		elif a.has("none"):
			_failed("There's no build in it, your wizard says: %s" % a.none)
		elif not a.has("plan"):
			_failed("Your wizard's answer wasn't a build the app can follow. Try again.")
		else:
			var d: Dictionary = a.plan
			d["url"] = _doing.url
			d["site"] = Page.SITE_NAME if str(_doing.url).begins_with(Page.SITE) else ""
			if str(d.get("name", "")) == "":
				d["name"] = _doing.which if _doing.which != "" else _doing.title
			var c := Build.clean(d)
			if not c.ok:
				_failed(str(c.why))
				return
			Page.keep(_doing.url, _doing.which, c.build)
			_got(c.build))

# What's going on, with the seconds: a page takes the wizard ten seconds or a minute.
func _wait_win(words: String) -> void:
	var secs: Label = q._dim("")
	var at := Time.get_ticks_msec()
	var tick := Timer.new()
	tick.wait_time = 1.0
	tick.autostart = true
	tick.timeout.connect(func(): secs.text = "%d seconds" % int((Time.get_ticks_msec() - at) / 1000.0))
	q._on_close = Callable()
	q._window(str(_doing.which) if str(_doing.which) != "" else (str(_doing.title) if str(_doing.title) != "" else "Reading the page"),
		[q._l(words, 16, null, {"wrap": true}), secs, q._ghost("Stop", q._close_win), tick])
	q._on_close = _let_go

func _let_go() -> void:
	_doing = {}
	if is_instance_valid(_asking):
		_asking.cancel()
	_asking = null

func _which_win(names: Array) -> void:
	var rows := K.VB(0)
	for i in names.size():
		var n := str(names[i])
		if i > 0:
			rows.add_child(K.line(Color(t.text2, 0.14)))
		rows.add_child(_row_of(n, Page.kept(_doing.url, n).size() > 0, func():
			if Page.kept(_doing.url, n).size():
				_got(Page.kept(_doing.url, n))
				return
			_doing = _doing.duplicate()
			_doing["which"] = n
			_ask_it()))
	q._on_close = Callable()
	q._window("Which one?", [q._dim("The page has %d builds." % names.size()), rows])
	q._on_close = _let_go

func _failed(why: String) -> void:
	var url := str(_doing.url)
	var title := str(_doing.title)
	var which := str(_doing.which)
	_doing = {}
	q._on_close = Callable()
	q._window("Couldn't read it", [q._l(why, 15, null, {"wrap": true}),
		K.HB(10, [K.expand(q._ghost("Open the page", func(): OS.shell_open(url))), K.expand(q._gold("Try again", read_one.bind(url, title, which)))])])

# A plan read: looked over by the player first. One already in play keeps the levels it has.
func _got(plan: Dictionary) -> void:
	_doing = {}
	_note = ""
	_all_names = false
	plan = Build.clean(plan).build  # one read before comes from a file, its numbers with a point
	if who.is_empty():
		if plan.year != b.year:
			_note = "It's written for the %s rules, so this character is made with them." % plan.year
		b = plan
	elif plan.year != b.year:
		q._on_close = Callable()
		q._window("The other year's rules", [q._l("That build is written for the %s rules, and %s plays by %s's. They don't mix." % [plan.year, who.identity.name, b.year], 15, null, {"wrap": true}), q._gold("OK", q._close_win)])
		return
	else:
		var then := who.duplicate()
		then["build"] = plan
		b = Build.caught_up(then)
	cache.clear()
	q._on_close = Callable()
	q._drop_win()
	q.page = "plan"
	_again()

# ---------- the page ----------

func page(col: Control, v: Control, foot: Control) -> void:
	if not who.is_empty():
		_plan_page(col, v, foot)
		return
	q.c.year = b.year
	var read: bool = str(b.url) != ""
	col.add_child(q._head("Check the plan" if read else "Your own build", null if read or q.size.x < 390 * K.S else _years()))
	if not read and q.size.x < 390 * K.S:
		v.add_child(K.HB(8, [K.expand(q._cap("RULES")), _years()]))
	if b.levels.is_empty():
		v.add_child(q._dim("Which class comes first? It trains you in the most, and has the most hit points at level 1.", 14.5))
		v.add_child(q._class_cap("FIRST CLASS"))
		v.add_child(q._class_grid("", _first))
		return
	var chk := Build.check(b, cache)
	var hero: Dictionary = cache[0].ch
	v.add_child(K.VB(1, [K.L(Build.title(b), t.fh, 22, t.accent, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})]
		+ ([q._dim(Build.classes_text(b), 14)] if read and str(b.name) != "" and b.levels.size() else []) + ([_from()] if read else [])))
	if _note != "":
		v.add_child(_line({"kind": "note", "text": _note}))
	v.add_child(_row("SPECIES", str(hero.identity.species), _species_win))
	var ab: Dictionary = Rules.compute(hero).abilities
	var six := K.HB(6)
	for a in Maker.ABILS:
		six.add_child(q._stat(a.to_upper(), str(ab[a].score)))
	six.set_meta("say", "Scores")
	six.mouse_filter = Control.MOUSE_FILTER_PASS
	v.add_child(_row("ABILITY SCORES", chk.points if chk.points != "" else "The usual six for a %s" % b.levels[0]["class"], _scores_win))
	v.add_child(K.on_tap(six, _scores_win))
	for i in chk.lines.size():
		var no: bool = chk.lines[i].kind == "no"
		v.add_child(_line(chk.lines[i]))
		if no and chk.points != "Rolled scores" and (i + 1 == chk.lines.size() or chk.lines[i + 1].kind != "no"):
			v.add_child(_fit_part(hero))
	v.add_child(_levels(chk.rows))
	v.add_child(_add_part())
	v.add_child(q._cap("NAME"))
	if str(q.c.get("name", "")).strip_edges() == "":
		q.c["name"] = Maker.classes(b.year)[b.levels[0]["class"]].names[0]
	v.add_child(q._name_row())
	var todo: int = chk.rows.filter(func(r): return r.open.size() > 0).size()
	if todo > 0:
		v.add_child(q._dim("What you don't pick, the app picks for you. You can still change it when that level comes."))
	foot.add_child(q._gold("Start at level %d" % int(q.c.level), _go))

# The plan of a character already in play: what it has is what it is, the levels to come are to plan.
func _plan_page(col: Control, v: Control, foot: Control) -> void:
	col.add_child(q._head("Your build"))
	var chk := Build.check(b, cache, who)
	v.add_child(K.VB(1, [K.L(Build.title(b), t.fh, 22, t.accent, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})] + ([_from()] if str(b.url) != "" else [])))
	var ab: Dictionary = Rules.compute(who).abilities
	var six := K.HB(6)
	for a in Maker.ABILS:
		six.add_child(q._stat(a.to_upper(), str(ab[a].score)))
	v.add_child(six)
	if chk.rows.all(func(r): return r.done):
		v.add_child(q._dim("Add the levels to come: each says what it brings, and the level-up window follows them.", 14.5))
	for l in chk.lines:
		v.add_child(_line(l))
	v.add_child(_levels(chk.rows))
	v.add_child(_add_part())
	v.add_child(K.HB(0, [q._chip("Read one from a page", false, func():
		q.page = "find"
		_again()), K.expand(K.gap(0))]))
	var row := []
	if who.get("build") is Dictionary:
		row.append(K.expand(q._ghost("Take it off", func(): q.kept.emit({}))))
	row.append(K.expand(q._gold("Keep this build", func(): q.kept.emit(b))))
	foot.add_child(K.HB(10, row))

func _years() -> Control:
	var row := K.HB(6)
	for y in ["2014", "2024"]:
		row.add_child(q._chip(y, b.year == y, func():
			if b.year == y:
				return
			b.year = y
			if b.levels.size():  # names the other year doesn't have become the nearest it has
				b = Build.clean(b).build
			q.c.year = y
			_again(), 13.5))
	return row

func _from() -> Control:
	var x := K.P({}, q._l("From %s · %s rules  ›" % [b.site, b.year], 13, t.accent), [0, 2, 8, 4])
	x.set_meta("say", "Open the page")
	return K.on_tap(x, func(): OS.shell_open(str(b.url)))

func _row(what: String, val: String, fn: Callable) -> Control:
	var x := K.P({}, K.HB(10, [K.expand(K.VB(1, [q._cap(what), q._l(val, 15, null, {"wrap": true})])), K.center_v(q._l("Change", 14, t.accent))]), [0, 2, 0, 2])
	x.set_meta("say", what)
	return K.on_tap(x, fn)

# What the check says, by its kind: the rules' no, allowed, weak, and words.
func _line(l: Dictionary) -> Control:
	var look: Array = {"no": [t.danger, "close"], "ok": [t.success, "check"], "weak": [t.accent, "heart"], "book": [t.text2, "book"]}.get(l.kind, [t.text2, "dot"])
	var x := K.P({"fill": Color(look[0], 0.1), "radius": 11, "border": Color(look[0], 0.5), "bw": 1.0},
		K.HB(10, [K.center_v(K.icon(look[1], look[0], 15)), K.expand(q._l(str(l.all if l.has("all") and _all_names else l.text), 14, null, {"wrap": true}))]), [12, 8, 12, 9])
	x.set_meta("say", "check_" + str(l.kind))
	if l.has("all"):
		K.on_tap(x, func():
			_all_names = not _all_names
			_again())
	return x

# Not allowed by the scores: 27 points spent so it is, one tap away.
func _fit_part(hero: Dictionary) -> Control:
	var fit := Build.fit_scores(b, hero.made.up)
	if fit.is_empty():
		return q._dim("No 27 points reach all of these. Take a class out, roll your scores, or ask your DM.")
	return K.HB(0, [q._chip("Set scores that fit", true, func():
		b["scores"] = fit
		b["up"] = hero.made.up
		_again()), K.expand(K.gap(0))])

func _levels(rows: Array) -> Control:
	var body := K.VB(0, [q._cap("LEVEL BY LEVEL"), K.gap(4)])
	for i in rows.size():
		var r: Dictionary = rows[i]
		var bad: bool = r.why.size() > 0
		var num := K.P({"fill": Color(t.danger if bad else t.text2, 0.18), "radius": 15}, K.center(K.L(str(r.n), t.fn, 14, t.danger if bad else t.text)), 0)
		num.custom_minimum_size = Vector2(30, 30) * K.S
		var bits := [K.center_v(num), K.expand(K.VB(0, [q._l("%s %d" % [r["class"], r.to], 15.5), K.L(str(r.line), t.fb, 12.5, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})]))]
		if r.done:
			bits.append(K.center_v(K.icon("check", t.success, 14)))
		elif r.open.size():
			var p: Dictionary = t.chip.duplicate()
			p.merge({"radius": 15, "border": t.accent, "bw": 1.3, "fill": Color(t.accent, 0.14)}, true)
			p.erase("fill2")
			bits.append(K.center_v(K.P(p, q._l("Pick", 13.5, t.accent), [12, 6, 12, 7])))
		else:
			bits.append(K.center_v(K.icon("chevron", t.text2, 12)))
		var x := K.P({}, K.HB(11, bits), [0, 7, 0, 7])
		x.set_meta("say", "Level %d" % r.n)
		if r.done:
			x.modulate.a = 0.7
		else:
			K.on_tap(x, _open_level.bind(i))
		if i > 0:
			body.add_child(K.line(Color(t.text2, 0.12)))
		body.add_child(x)
	return K.P(t.card, body, [14, 11, 12, 6])

# One more level: a class the plan has, or another.
func _add_part() -> Control:
	if b.levels.size() >= 20:
		return q._dim("Level 20: the plan is full.")
	var n := {}
	for s in b.levels:
		n[s["class"]] = int(n.get(s["class"], 0)) + 1
	var row := []
	for cn in n:
		row.append(q._chip("+ %s %d" % [cn, n[cn] + 1], false, _add.bind(cn)))
	row.append(q._chip("+ Another class", false, _other_win))
	return K.VB(6, [q._cap("LEVEL %d" % (b.levels.size() + 1)), q._flow(row)])

func _again() -> void:
	q.show_page()

func _first(cn: String) -> void:
	b.levels = [{"class": cn}]
	if str(b.species) == "":
		b.species = Maker.classes(b.year)[cn].species[0]
	_again()

func _add(cn: String) -> void:
	b.levels.append({"class": cn})
	_again()

# Another class: those the scores allow by then first, the rest with what they ask for.
func _other_win() -> void:
	var kids := [q._dim("It goes to level 1 of the new class. The rules ask for 13 in the main scores of every class you have and the new one.")]
	var rows := []
	for o in Multi.offers(cache[-1].ch):
		var can: bool = o.why.is_empty()
		rows.append(q._option(o.name, "%s%s" % [Maker.classes(b.year)[o.name].line, "" if can else "  Asks for %s." % o.needs], false, func():
			b.levels.append({"class": o.name})
			q._close_win()
			_again()))
		if not can:
			rows[-1].modulate.a = 0.6
	q._window("Which class?", kids + rows)

# ---------- who it is ----------

func _species_win() -> void:
	var rows := []
	for s in Maker.species(b.year):
		rows.append(q._option(str(s.name), str(s.line), b.species == s.name, func():
			b.species = s.name
			for k in ["lineage", "species_said", "up"]:
				b.erase(k)
			q._close_win()
			_again()))
	q._window("Species", rows)

# The quick character's scores window, for the plan's first level.
func _scores_win() -> void:
	q.c = Build.choices(b, {"name": q.c.get("name", ""), "level": int(q.c.get("level", 1))})
	q.hero = Maker.make(Build.choices(b, {"level": 1}))
	q._scores_win("points" if b.has("scores") and Build.points(b.scores) in range(0, 28) else ("own" if b.has("scores") else "usual"))

# A choice made in the quick character's windows that's the plan's too.
func take(set_: Dictionary) -> void:
	for k in ["scores", "up", "background", "lineage"]:
		if set_.has(k):
			b[k] = set_[k]
	if set_.has("background"):
		b.erase("up")

# ---------- one level ----------

func _open_level(i: int) -> void:
	_read = {}
	_feat_open = false
	_sub_open = false
	_level_win(i)

func _level_win(i: int) -> void:
	var rows := Build.walk(b, cache, i + 1, who)
	var r: Dictionary = rows[i]
	var step: Dictionary = b.levels[i]
	var kids := []
	for w in r.why:
		kids.append(_line({"kind": "no", "text": w + ". Take it only if your DM says so."}))
	kids += _sub_part(i, r)
	if r.asi != "":
		kids += _asi_part(i, r, step)
	for a in r.asks:
		kids += _ask_part(i, a, step)
	var what := [q._cap("WHAT IT BRINGS"), q._l(Build.line(b.year, r["class"], r.to, Maker.step_of(b, i), 99) + ".", 14.5, null, {"wrap": true})]
	kids = what + kids + [_class_part(i, step)]  # what there is to pick first: the class is seldom changed
	var out := []
	if b.levels.size() > 1:
		out.append(K.expand(q._ghost("Take it out", func():
			b.levels.remove_at(i)
			q._close_win())))
	out.append(K.expand(q._gold("Done", q._close_win)))
	kids.append(K.HB(10, out))
	q._window("Level %d: %s %d" % [i + 1, r["class"], r.to], kids)
	q._on_close = _again

func _class_part(i: int, step: Dictionary) -> Control:
	var chips := []
	var names := Maker.classes(b.year).keys()
	if i > 0:  # the plan's own classes first, then the ones its scores allow by then
		var ch: Dictionary = cache[i - 1].ch
		var have := Multi.names(ch)
		names = have + Multi.offers(ch).map(func(o): return o.name)
		for cn in names:
			var can: bool = cn in have or Multi.why_not(Multi.scores_of(ch), have, cn).is_empty()
			var x: Control = q._chip(cn if can else "%s · %s" % [cn, Multi.needs_text(cn)], step["class"] == cn, _set_class.bind(i, cn), 13.5)
			if not can and step["class"] != cn:
				x.modulate.a = 0.6
			chips.append(x)
	else:
		for cn in names:
			chips.append(q._chip(cn, step["class"] == cn, _set_class.bind(i, cn), 13.5))
	return K.VB(7, [q._cap("THIS LEVEL GOES TO"), q._flow(chips, 7)])

func _set_class(i: int, cn: String) -> void:
	if b.levels[i]["class"] != cn:
		b.levels[i] = {"class": cn}
		_feat_open = false
	_level_win(i)

# The level its class chooses a subclass at: the free rules' one, or a name from a book.
func _sub_part(i: int, r: Dictionary) -> Array:
	var cn: String = r["class"]
	var subs: Dictionary = LevelUp.data(b.year).classes[cn].get("subclasses", {})
	var mine := str(b.subs.get(cn, ""))
	if subs.is_empty() or not subs.keys().any(func(k): return int(subs[k].keys().map(func(x): return int(x)).min()) == int(r.to)):
		return []
	var known: bool = mine == "" or subs.has(mine)
	var chips := []
	for k in subs:
		chips.append(q._chip(k, (mine == k or mine == "") and not _sub_open, func():
			b.subs[cn] = k
			_sub_open = false
			_level_win(i), 13.5))
	chips.append(q._chip("One from my book" if known else mine, _sub_open or not known, func():
		_sub_open = true
		_level_win(i), 13.5))
	var out := [q._cap("SUBCLASS"), q._flow(chips, 7)]
	if _sub_open or not known:
		out.append(_field("SubName", "" if known else mine, "Its name", func(x: String):
			if x.strip_edges() != "":
				b.subs[cn] = x.strip_edges()
			else:
				b.subs.erase(cn)))
		out.append(q._dim("The app has the free rules' %s only. It keeps this name, and your book says what it does." % ", ".join(subs.keys())))
	return out

func _field(name_: String, text: String, hint: String, fn: Callable) -> LineEdit:
	var le := LineEdit.new()
	le.name = name_
	le.text = text
	le.max_length = 60
	le.placeholder_text = hint
	K.field(le, t, 15, 8)
	le.text_changed.connect(fn)
	return le

# An Ability Score Improvement, a feat, or an Epic Boon.
func _asi_part(i: int, r: Dictionary, step: Dictionary) -> Array:
	var before: Dictionary = cache[i - 1].ch
	var feats := LevelUp.feats(before, r.asi, i + 1)
	var feat := str(step.get("feat", ""))
	var known := {}
	for f in feats:
		if str(f.name) == feat:
			known = f
	var other: bool = _feat_open or (feat != "" and known.is_empty())
	var chips := []
	if r.asi == "asi":
		chips.append(q._chip("Ability scores", feat == "" and not other, func():
			step.erase("feat")
			step.erase("up")
			_feat_open = false
			_level_win(i), 13.5))
	for f in feats:
		chips.append(q._chip(str(f.name), feat == str(f.name), func():
			step["feat"] = str(f.name)
			step.erase("up")
			_feat_open = false
			_level_win(i), 13.5))
	chips.append(q._chip("One from my book", other, func():
		if known.size():
			step.erase("feat")
			step.erase("up")
		_feat_open = true
		_level_win(i), 13.5))
	var out := [q._cap("EPIC BOON" if r.asi == "boon" else "ABILITY SCORES GO UP, OR A FEAT"), q._flow(chips, 7)]
	var limit := 2
	var from: Array = Maker.ABILS
	if other:
		limit = 1
		out.append(_field("FeatName", feat, "The feat's name", func(x: String):
			if x.strip_edges() != "":
				step["feat"] = x.strip_edges()
			else:
				step.erase("feat")))
		out.append(q._dim("Does it add 1 to a score? Tap that too."))
	elif feat != "":
		limit = 1 if known.get("asi") is Dictionary else 0
		if limit and known.asi.get("from") is Array:
			from = Maker.ABILS.filter(func(a): return Rules.FULL[a] in known.asi.from)
		out.append(q._dim(FillIn.plain_text(known.text)))
	elif r.asi == "boon":
		limit = 0
		out.append(q._dim("Not picked yet: the app raises the scores a %s uses most." % r["class"]))
	else:
		out.append(q._dim("Tap a score: +2 to one, or +1 to two." + ("" if step.has("up") else " Until you do, the app raises what a %s uses most." % r["class"])))
	if limit > 0:
		var ab: Dictionary = Rules.compute(before).abilities
		var up := U.dg(step, "up")
		var row := []
		for a in from:
			var add := int(U.num(up.get(a, 0)))
			row.append(q._chip("%s %d%s" % [a.to_upper(), int(ab[a].score), " → %d" % (int(ab[a].score) + add) if add else ""], add > 0, func():
				_bump(step, a, int(ab[a].score), limit, 30 if r.asi == "boon" else 20)
				_level_win(i), 13.5))
		out.append(q._flow(row, 7))
	return out

# One more on a score, up to the limit and the cap, or none again. At the limit, the other lets go.
static func _bump(step: Dictionary, a: String, score: int, limit: int, cap: int) -> void:
	var up := U.dg(step, "up").duplicate()
	var mine := int(U.num(up.get(a, 0)))
	var used := 0
	for k in up:
		used += int(U.num(up[k]))
	if mine > 0 and (mine >= limit or used >= limit or score + mine >= cap):
		up.erase(a)
	elif score + mine < cap:
		if used >= limit:
			up = {up.keys()[-1]: 1} if limit > 1 else {}
		up[a] = mine + 1
	if up.is_empty():
		step.erase("up")
	else:
		step["up"] = up

# A choice inside a feature: rows with their words when there's one to pick, chips when there are more (the
# words of the last one tapped under them).
func _ask_part(i: int, a: Dictionary, step: Dictionary) -> Array:
	var on := Build.picked(step, a)
	var out := [q._cap(str(a.title).to_upper() + ("" if int(a.n) == 1 else ": PICK %d" % int(a.n)))]
	var tap := func(id: String) -> void:
		var now := on.duplicate()
		if id in now:
			now.erase(id)
		else:
			now.append(id)
			if now.size() > int(a.n):
				now.pop_front()
		Build.set_pick(step, a.key, now)
		_read[a.key] = id
		_level_win(i)
	if a.key in ["style", "order"]:
		for e in a.from:
			out.append(q._option(str(e.name), str(e.text), e.id in on, tap.bind(str(e.id))))
	else:
		out.append(q._flow(a.from.map(func(e): return q._chip(str(e.name), e.id in on, tap.bind(str(e.id)), 13.5)), 7))
		for e in a.from:
			if e.id == _read.get(a.key, "") and str(e.text) != "":
				out.append(q._dim("%s: %s" % [e.name, e.text]))
	if on.size() < int(a.n):
		var app: Array = a.pick.filter(func(x): return not x in on).slice(0, int(a.n) - on.size())
		out.append(q._dim("Until you pick, the app takes %s." % " and ".join(app.map(func(x): return _name_of(a, x)))))
	return out

func _name_of(a: Dictionary, id: String) -> String:
	for e in a.from:
		if e.id == id:
			return str(e.name)
	return U.title(id)

# ---------- play ----------

func _go() -> void:
	var keep := {"name": str(q.c.get("name", "")), "level": int(q.c.get("level", 1))}
	for k in ["kit", "skills", "languages", "free_skills"]:  # what they changed on the last page, if they came back
		if q.c.has(k) and str(q.c.get("class", "")) == b.levels[0]["class"]:
			keep[k] = q.c[k]
	q.c = Build.choices(b, keep)
	q.page = "meet"
	q.show_page()
