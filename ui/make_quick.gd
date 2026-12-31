# Our own character creator: the first question (quick, or a build: mockups/shots/app/creator-build-flow.jpg),
# and the quick character (the user's pick, 2026-12-21, A with C's help:
# mockups/shots/app/creator-quick-options.jpg; "i want to pick my race and class, i don't care about
# anything else"). Opened from Add a character (ui/roster.gd make_one) over the whole list.
#
#   how    the first question
#   find   a build to follow: Tabletop Builds, another page, or their own (ui/make_build.gd)
#   plan   a build, level by level (ui/make_build.gd)
#   pick   one page: the class, the species, a name, the level and the rules' year
#   help   "Not sure? Help me pick": what sounds fun, by taps or in the player's own words (core/steer.gd)
#   fits   the three classes that fit and why, with a question when two are close
#   book   Add from rulebooks: what the free rules don't have (ui/my_book.gd)
#   meet   who they got: every line can be changed, then Play
#
# What the player picks is `c`, the choices of core/maker.gd; the maker fills in the rest, and every
# change makes the character again. Nothing is saved before Play (`made`).
# The faces are the app's own tokens (art/monsters), standing in until the classes have their own.
extends Control

signal made(ch: Dictionary)
signal kept(b: Dictionary)  # a plan for a character already in play ({}: none any more)
signal import_one  # they have one already: the roster's own ways in
signal open_file

const K := preload("res://ui/kit.gd")
const U := preload("res://core/util.gd")
const BackRule := preload("res://ui/back_rule.gd")
const Maker := preload("res://core/maker.gd")
const Steer := preload("res://core/steer.gd")
const Rules := preload("res://core/engine.gd")
const Portraits := preload("res://core/portraits.gd")
const FillIn := preload("res://core/fill_in.gd")
const MakeBuild := preload("res://ui/make_build.gd")
const MyBook := preload("res://ui/my_book.gd")
const LevelUp := preload("res://core/level_up.gd")

const FACE := {"Barbarian": "berserker", "Bard": "noble", "Cleric": "priest", "Druid": "druid", "Fighter": "gladiator", "Monk": "acolyte",
	"Paladin": "knight", "Ranger": "scout", "Rogue": "assassin", "Sorcerer": "mage", "Warlock": "cult-fanatic", "Wizard": "archmage"}
const AB := ["str", "dex", "con", "int", "wis", "cha"]

var t: Dictionary
var c := {"year": "2014", "class": "Barbarian"}
var own := {}  # what the player set themselves (species, name): a new class leaves those alone
var page := "pick"
var asks_how := false  # opened at the first question: Back goes there
var plan: RefCounted  # ui/make_build.gd, once they follow a build
var book: RefCounted  # ui/my_book.gd, once something is added from it
var wishes := {}
var words := ""
var fits := {}
var hero := {}
var _sc: ScrollContainer
var _pad: Control  # under everything, as tall as the phone's keyboard
var _win: Control
var _on_close := Callable()  # a window whose changes the page shows once it's closed
var _name: LineEdit

func setup(theme_: Dictionary, year := "2014") -> Control:
	t = theme_
	c.year = "2024" if year == "2024" else "2014"
	_class_picked(c["class"])
	return self

func _ready() -> void:
	name = "MakeQuick"
	K.full(self)
	mouse_filter = Control.MOUSE_FILTER_STOP
	BackRule.claim(self, back)
	resized.connect(show_page)
	show_page()

func back() -> void:
	if is_instance_valid(_win):
		_close_win()
		return
	match page:
		"help": page = "pick"
		"fits": page = "help"
		"meet": page = "plan" if c.has("build") else "pick"
		"plan" when plan.who.is_empty(): page = "find"
		"find": page = "how" if plan.who.is_empty() else "plan"
		"book" when book.from_page != "": book.leave()
		"pick" when asks_how: page = "how"
		_:
			queue_free()
			return
	show_page()

# The page, and the window over it, end above the phone's keyboard.
func _process(_d: float) -> void:
	var h := K.keyboard(self)
	if is_instance_valid(_pad) and absf(_pad.custom_minimum_size.y - h) > 1.0:
		_pad.custom_minimum_size.y = h
		_show_typed(_sc)
	if is_instance_valid(_win):
		var holder: Control = _win.get_meta("holder")
		var want := int(h + 8 * K.S)
		if holder.get_theme_constant("margin_bottom") != want:
			holder.add_theme_constant_override("margin_bottom", want)
			(_win.get_meta("fit") as Callable).call()
			_show_typed(_win.get_meta("sc"))

# The box being typed in stays in sight as the room above the keyboard changes.
func _show_typed(sc: ScrollContainer) -> void:
	await get_tree().process_frame
	var f := get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	if f != null and is_instance_valid(sc) and sc.is_ancestor_of(f):
		sc.ensure_control_visible(f)

# ---------- parts, from the kit ----------

func _l(s: String, size := 14.0, col = null, extra := {}) -> Label:
	return K.L(s, t.fb, size, t.text if col == null else col, HORIZONTAL_ALIGNMENT_LEFT, extra)

func _dim(s: String, size := 13.0) -> Label:
	return K.L(s, t.fb, size, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})

func _cap(s: String) -> Label:
	return K.L(s, t.fb, 11, t.text2)

func _lit() -> Dictionary:  # a picked thing's panel
	return {"fill": Color(t.accent, 0.2), "border": t.accent, "bw": 1.6}

func _chip(s: String, on: bool, fn: Callable, size := 14.0) -> Control:
	var p: Dictionary = t.chip.duplicate()
	p.radius = 16
	if on:
		p.merge({"border": t.accent, "bw": 1.4, "fill": Color(t.accent, 0.2), "fill2": Color(t.accent, 0.14)}, true)
	var x := K.P(p, _l(s, size, t.accent if on else t.text), [13, 8, 13, 9])
	x.set_meta("say", s)
	return K.on_tap(x, fn)

func _gold(s: String, fn: Callable) -> Control:
	var x := K.P({"fill": t.accent, "fill2": Color(t.accent.darkened(0.12)), "radius": 13, "top_hi": Color(1, 1, 1, 0.2)},
		K.center(_l(s, 17, t.bg.fill2)), [0, 12, 0, 13])
	x.set_meta("say", s)
	return K.on_tap(x, fn)

func _ghost(s: String, fn: Callable) -> Control:
	var x := K.P(t.roll_btn, K.center(_l(s, 16, t.accent)), [0, 11, 0, 12])
	x.set_meta("say", s)
	return K.on_tap(x, fn)

func _link(s: String, fn: Callable) -> Control:
	var x := K.P({}, _l(s, 15, t.accent), [14, 9, 14, 9])
	x.set_meta("say", s)
	return K.center(K.on_tap(x, fn))

func _flow(kids: Array, sep := 8.0) -> Control:
	var f := K.flow(sep)
	for k in kids:
		f.add_child(k)
	return f

func _card(kids: Array, on := false, sep := 6.0) -> Control:
	var p: Dictionary = t.card.duplicate()
	if on:
		p.merge(_lit(), true)
		p.erase("fill2")
	return K.P(p, K.VB(sep, kids), [14, 12, 14, 13])

func _face(cls: String, w: float, h: float) -> Control:
	var path := "res://art/monsters/%s.png" % str(FACE.get(cls, "commoner"))
	var tex: Texture2D = load(path) if ResourceLoader.exists(path) else null
	var x := K.drawn(Vector2(w, h), func(x: Control):
		if tex == null:
			return
		var sz := tex.get_size()
		var part := x.size / maxf(x.size.x / sz.x, x.size.y / sz.y)
		x.draw_texture_rect_region(tex, Rect2(Vector2.ZERO, x.size), Rect2(Vector2((sz.x - part.x) / 2.0, minf((sz.y - part.y) * 0.25, 14.0)), part)))
	x.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return x

func _pic(item: String, s: float) -> Control:
	var r := TextureRect.new()
	var path := "res://art/items/%s.png" % item
	if ResourceLoader.exists(path):
		r.texture = load(path)
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	r.custom_minimum_size = Vector2(s, s) * K.S
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r

# How hard a class is to play (SRD 5.2's Complexity): one to three dots.
func _dots(n: int) -> Control:
	var x := K.drawn(Vector2(28, 8), func(x: Control):
		for i in 3:
			var at := Vector2(4 + i * 10, 4) * K.S
			if i < n:
				x.draw_circle(at, 3.2 * K.S, t.accent)
			else:
				x.draw_arc(at, 2.8 * K.S, 0, TAU, 20, Color(t.text2, 0.7), 1.0 * K.S, true))
	x.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return x

func _stat(k: String, v: String) -> Control:
	return K.expand(K.P(t.abil_card, K.VB(0, [K.center(K.L(k, t.fb, 10.5, t.text2)), K.center(K.L(v, t.fn, 21, t.text))]), [2, 7, 2, 8]))

# ---------- the page ----------

func show_page() -> void:
	if not is_inside_tree():
		return
	var at := _sc.scroll_vertical if is_instance_valid(_sc) and _sc.get_meta("page", "") == page else 0
	for x in get_children():
		if x is Control and x != _win:  # not a page being fetched, or the wizard reading the next one
			remove_child(x)
			x.queue_free()
	add_child(K.background(t))
	var m := MarginContainer.new()
	m.mouse_filter = Control.MOUSE_FILTER_PASS
	K.full(m)
	var side := maxi(int(16 * K.S), int((size.x - 620 * K.S) / 2.0))
	m.add_theme_constant_override("margin_left", side)
	m.add_theme_constant_override("margin_right", side - int(8 * K.S))  # the scrollbar's own strip (_in)
	m.add_theme_constant_override("margin_top", int(18 * K.S + K.safe_top(get_viewport())))
	m.add_theme_constant_override("margin_bottom", int(14 * K.S))
	add_child(m)
	var col := K.VB(12)
	m.add_child(col)
	_sc = ScrollContainer.new()
	_sc.set_meta("page", page)
	_sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_sc.mouse_filter = Control.MOUSE_FILTER_PASS
	K.slim_scrollbar(_sc, t)
	var v := K.VB(12)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sc.add_child(_in(v))
	var foot := K.VB(4)
	match page:
		"how": _how_page(col, v, foot)
		"find": plan.find_page(col, v, foot)
		"plan": plan.page(col, v, foot)
		"book": book.page(col, v, foot)
		"help": _help_page(col, v, foot)
		"fits": _fits_page(col, v, foot)
		"meet": _meet_page(col, v, foot)
		_: _pick_page(col, v, foot)
	col.add_child(_sc)
	col.add_child(_in(foot))
	_pad = K.gap(0)
	col.add_child(_pad)
	if is_instance_valid(_win):
		move_child(_win, -1)
	if at > 0:
		_scroll_to.call_deferred(at)

# Clear of the strip on the right where the scrollbar runs.
func _in(x: Control) -> Control:
	var m := MarginContainer.new()
	m.mouse_filter = Control.MOUSE_FILTER_PASS
	m.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	m.add_theme_constant_override("margin_right", int(8 * K.S))
	m.add_child(x)
	return m

func _scroll_to(at: int) -> void:
	await get_tree().process_frame
	if is_instance_valid(_sc):
		_sc.scroll_vertical = at

func _head(title: String, right: Control = null) -> Control:
	var b := K.P({"fill": Color(t.text2, 0.1), "radius": 18}, K.glyph("back", t.accent, 20), [8, 8, 8, 8])
	b.set_meta("say", "Back")
	K.on_tap(b, back)
	var row := K.HB(10, [K.center_v(b), K.expand(K.L(title, t.fh, 23, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"clip": true}))])
	if right != null:
		row.add_child(K.center_v(right))
	return _in(row)

func _year_chips() -> Control:
	var row := K.HB(6)
	for y in ["2014", "2024"]:
		row.add_child(_chip(y, c.year == y, _set_year.bind(y), 13.5))
	return row

func _set_year(y: String) -> void:
	if c.year == y:
		return
	c.year = y
	if own.get("species", false) and Maker.species_of(c).is_empty():
		own.erase("species")  # a Half-Orc isn't in 2024's free rules
	_class_picked(c["class"])
	show_page()

# A class: what goes with the last one is let go, what the player set themselves stays.
func _class_picked(cn: String) -> void:
	var cl: Dictionary = Maker.classes(c.year)[cn]
	var was := c.duplicate()
	c = {"year": was.year, "class": cn, "species": was.species if own.get("species", false) else cl.species[0], "level": was.get("level", 1),
		"name": was.name if own.get("name", false) else cl.names[0]}

# ---------- the first question ----------

func _how_page(col: Control, v: Control, foot: Control) -> void:
	col.add_child(_head("Make a character"))
	v.add_child(_dim("How do you want to make it?", 14.5))
	for w in [["Quick character", "Pick a class, a species and a name. The app does the rest.", ["Barbarian", "Ranger", "Wizard"], _quick],
			["Follow a build", "You have a plan, or want a strong one. The app keeps it with you as you level up.", ["Paladin", "Monk", "Rogue"], _follow]]:
		var words := [K.L(w[0], t.fh, 21, t.accent), _l(w[1], 14.5, null, {"wrap": true})]
		var x: Control
		if size.x >= 600 * K.S:  # a tablet: the faces beside the words
			x = _card([K.HB(16, [K.HB(6, w[2].map(func(cn): return _face(cn, 78, 90))), K.expand(K.center_v(K.VB(4, words)))])])
		else:
			x = _card([K.HB(6, w[2].map(func(cn): return K.expand(_face(cn, 90, 78 if size.y > 700 * K.S else 56))))] + words, false, 7)
		x.set_meta("say", w[0])
		v.add_child(K.on_tap(x, w[3]))
	v.add_child(_dim("Same kind of character either way. You can add a build to a quick one later."))
	v.add_child(_link("Add from rulebooks", add_from_book.bind("species", c.year)))
	foot.add_child(K.line(Color(t.text2, 0.25)))
	foot.add_child(K.gap(2))
	foot.add_child(_cap("ALREADY HAVE ONE?"))
	foot.add_child(K.HB(10, [K.expand(_ghost("From D&D Beyond", func(): import_one.emit())), K.expand(_ghost("Open a file", func(): open_file.emit()))]))

# The plan of a character already in play (ui/level_up.gd): its levels so far, and those to come.
func setup_plan(theme_: Dictionary, ch: Dictionary) -> Control:
	setup(theme_, str(Rules.Edition.own(ch)))
	plan = MakeBuild.new(self)
	plan.for_character(ch)
	page = "plan"
	return self

# Something the free rules don't have, from the player's own book; then_: what to do with it once it's in.
func add_from_book(kind: String, year: String, more := {}, then_ := Callable()) -> void:
	if book == null:
		book = MyBook.new(self)
	_on_close = Callable()
	_drop_win()
	book.open(kind, year, more, then_)

# That page alone, over the level-up window (ui/level_up.gd): Back closes it.
func setup_book(theme_: Dictionary, year: String, kind: String, more: Dictionary, then_: Callable) -> Control:
	setup(theme_, year)
	add_from_book(kind, year, more, func(e: Dictionary):
		then_.call(e)
		queue_free())
	book.from_page = ""
	return self

func _quick() -> void:
	_class_picked(c["class"])
	page = "pick"
	show_page()

func _follow() -> void:
	if plan == null:
		plan = MakeBuild.new(self)
	page = "find"
	show_page()

# ---------- pick ----------

func _pick_page(col: Control, v: Control, foot: Control) -> void:
	var slim := size.x < 390 * K.S  # a small phone: no room beside the title
	col.add_child(_head("Quick character", null if slim else _year_chips()))
	if slim:
		v.add_child(K.HB(8, [K.expand(_cap("RULES")), _year_chips()]))
	v.add_child(_class_cap())
	v.add_child(_class_grid(c["class"], func(cn: String):
		_class_picked(cn)
		show_page()))
	var cls := Maker.classes(c.year)
	var cl: Dictionary = cls[c["class"]]
	v.add_child(_l("%s: %s" % [c["class"], str(cl.line)], 14, null, {"wrap": true}))
	v.add_child(_cap("SPECIES"))
	var row := []
	for s in Maker.species(c.year):
		row.append(_chip(str(s.name), s.name == c.species, func():
			c.species = s.name
			for k in ["lineage", "dragon", "size", "up", "free_skills", "languages"]:
				c.erase(k)
			own["species"] = true
			show_page()))
	row.append(_chip("+ From rulebooks", false, func():
		add_from_book("species", c.year, {}, func(e: Dictionary):
			c.year = str(e.year)
			own["species"] = true
			c.species = e.name
			_class_picked(c["class"]))
		book.any_year = true))
	v.add_child(_flow(row))
	var sp := Maker.species_of(c)
	v.add_child(_dim("%s: %s" % [sp.name, sp.line] + ("" if c.species in cl.species else " (A %s often picks %s.)" % [str(c["class"]).to_lower(), " or ".join(cl.species)]), 14))
	v.add_child(_cap("NAME"))
	v.add_child(_name_row())
	foot.add_child(_link("Not sure? Help me pick", func():
		page = "help"
		show_page()))
	foot.add_child(_gold("Make my character", _meet))

func _class_cap(text := "CLASS") -> Control:
	return K.HB(0, [K.expand(_cap(text)), K.center_v(K.HB(6, [K.center_v(_dots(1)), _cap("easy"), K.gap(0, 4), K.center_v(_dots(3)), _cap("tricky")]))])

# The twelve classes, a face each; `on` is lit.
func _class_grid(on: String, fn: Callable) -> Control:
	var g := GridContainer.new()
	g.mouse_filter = Control.MOUSE_FILTER_PASS
	g.columns = 4 if size.x < 700 * K.S else 6
	g.add_theme_constant_override("h_separation", int(8 * K.S))
	g.add_theme_constant_override("v_separation", int(8 * K.S))
	var cls := Maker.classes(c.year)
	for cn in cls:
		var p: Dictionary = t.abil_card.duplicate()
		if cn == on:
			p.merge(_lit(), true)
		var tile := K.P(p, K.VB(3, [K.center(_face(cn, 64, 58)), K.center(_l(cn, 12.5, t.accent if cn == on else t.text)), K.center(_dots(int(cls[cn].hard)))]), [3, 6, 3, 8])
		tile.set_meta("say", cn)
		K.on_tap(tile, fn.bind(cn))
		g.add_child(K.expand(tile))
	return g

# The name, another one by a tap, and the level.
func _name_row() -> Control:
	_name = LineEdit.new()
	_name.text = str(c.name)
	_name.max_length = 40
	_name.placeholder_text = "Your character's name"
	K.field(_name, t)
	_name.text_changed.connect(func(x: String):
		c.name = x
		own["name"] = x.strip_edges() != "")
	var die := K.P(t.roll_btn, K.center_v(K.icon("d20", t.accent, 22)), [13, 10, 13, 10])
	die.tooltip_text = "Another name"
	die.set_meta("say", "Another name")
	K.on_tap(die, _another_name)
	var lv := K.P(t.chip, K.center_v(_l("Level %d  ▾" % int(c.level), 14.5)), [13, 11, 13, 12])
	lv.set_meta("say", "Level")
	K.on_tap(lv, _level_win)
	return K.HB(8, [K.expand(_name), die, lv])

func _another_name() -> void:
	var all := []
	for cn in Maker.classes(c.year):
		all += Maker.classes(c.year)[cn].names
	all.erase(str(c.name))
	c.name = all.pick_random()
	own["name"] = true
	_name.text = c.name

func _level_win() -> void:
	var row := []
	for i in 20:
		row.append(_chip(str(i + 1), int(c.level) == i + 1, func():
			c.level = i + 1
			_close_win()
			show_page(), 15))
	_window("What level?", [_dim("New to the game? Start at level 1. Joining friends? Ask your DM."), _flow(row)])

func _meet() -> void:
	if str(c.get("name", "")).strip_edges() == "":
		c.name = Maker.classes(c.year)[c["class"]].names[0]
	page = "meet"
	show_page()

# ---------- help ----------

func _help_page(col: Control, v: Control, foot: Control) -> void:
	col.add_child(_head("What sounds fun?"))
	v.add_child(_dim("Say it in your own words, or tap what you like. No D&D words needed.", 14.5))
	var le := LineEdit.new()
	le.name = "OwnWords"
	le.text = words
	le.max_length = 200
	le.placeholder_text = "I want to be…"
	K.field(le, t)
	le.text_changed.connect(func(x: String): words = x)
	le.text_submitted.connect(func(_x): _show_fits())
	v.add_child(le)
	var rows := []
	for k in Steer.buttons():
		var on: bool = int(wishes.get(k, 0)) > 0
		var w: Dictionary = Steer.WISHES[k]
		var mark: Control = K.glyph("check", t.accent, 18) if on else K.gap(18, 18)
		var x := _card([K.HB(12, [K.center_v(_pic(str(w.pic), 40)), K.expand(K.center_v(_l(str(w.button), 16, t.accent if on else t.text, {"wrap": true}))), K.center_v(mark)])], on)
		x.set_meta("say", str(w.button))
		K.on_tap(x, func():
			if on:
				wishes.erase(k)
			else:
				wishes[k] = 1
			show_page())
		rows.append(x)
	if size.x >= 600 * K.S:
		var g := GridContainer.new()
		g.mouse_filter = Control.MOUSE_FILTER_PASS
		g.columns = 2
		g.add_theme_constant_override("h_separation", int(8 * K.S))
		g.add_theme_constant_override("v_separation", int(8 * K.S))
		for x in rows:
			g.add_child(K.expand(x))
		v.add_child(g)
	else:
		v.add_child(K.VB(8, rows))
	foot.add_child(_gold("Show me who fits", _show_fits))

func _show_fits() -> void:
	var all := Steer.read(words)
	all.merge(wishes, true)
	fits = Steer.fit(all, c.year)
	if fits.fits.is_empty():
		var typed := words.strip_edges() != ""
		_window("I didn't catch that" if typed else "Tell me what sounds fun", [_dim(("Try a word or two, like \"animals\", \"magic\", \"sneaky\" or \"big sword\"." if typed else "Write a few words, or tap one or two of the lines.") + " Fighter is the easiest class to start with.", 15),
			K.HB(10, [K.expand(_ghost("Make a Fighter", func():
				_close_win()
				_take({"species": [], "give": {"spells": [], "skills": []}}, "Fighter"))), K.expand(_gold("Try again", _close_win))])])
		return
	page = "fits"
	show_page()

func _fits_page(col: Control, v: Control, foot: Control) -> void:
	col.add_child(_head("Who fits you" if fits.fits.size() > 1 else "This one fits you"))
	if not fits.ask.is_empty():
		var q: Dictionary = fits.ask
		v.add_child(_card([K.L(str(q.q), t.fh, 18, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}),
			_ghost(str(q.a[0][1]), _take.bind(fits, str(q.a[0][0]))), _ghost(str(q.a[1][1]), _take.bind(fits, str(q.a[1][0])))], false, 9))
	var cls := Maker.classes(c.year)
	for i in fits.fits.size():
		var f: Dictionary = fits.fits[i]
		var cn: String = f["class"]
		var sp: Array = Steer.species_for(fits, cn, c.year)
		var kids := [K.HB(8, [K.expand(K.L(cn, t.fh, 20, t.accent if i == 0 else t.text)), K.center_v(_dots(int(cls[cn].hard)))]),
			_l(str(f.why), 14.5, null, {"wrap": true}), _dim("Goes well with %s" % " or ".join(sp.slice(0, 2)), 13)]
		var x := _card([K.HB(14, [K.center_v(_face(cn, 84, 100)), K.expand(K.center_v(K.VB(4, kids)))])], i == 0)
		x.set_meta("say", cn)
		K.on_tap(x, _take.bind(fits, cn))
		v.add_child(x)
	v.add_child(_dim("Tap one to make them. You can change anything after.", 14))
	foot.add_child(_link("See all 12 classes", func():
		page = "pick"
		show_page()))

# One of the fits, made at once: its species, spells and skills from what they said.
func _take(f: Dictionary, cn: String) -> void:
	var keep := {"level": c.get("level", 1)}
	if own.get("name", false):
		keep["name"] = c.name
	own.erase("species")
	c = Steer.choices(f, cn, c.year)
	c.merge(keep)
	if not c.has("name"):
		c["name"] = Maker.classes(c.year)[cn].names[0]
	_meet()

# ---------- meet ----------

func _title(id: String) -> String:
	return Rules.tongue(id) if id == "thieves-cant" else U.title(id).replace(" Of ", " of ")

func _meet_page(col: Control, v: Control, foot: Control) -> void:
	hero = Maker.make(c)
	var f: Dictionary = hero.made
	var s := Rules.compute(hero)
	var cn: String = f["class"]
	var cl: Dictionary = Maker.classes(f.year)[cn]
	var kinds := " / ".join(hero.classes.map(func(x): return "%s %d%s" % [x.name, int(x.level), " (%s)" % x.subclass if x.subclass != null else ""]))
	col.add_child(_head("Meet %s" % hero.identity.name))
	v.add_child(K.HB(14, [K.P({"fill": t.bg.fill2, "radius": 10, "border": t.accent, "bw": 1.6}, _face(cn, 76, 88), 3),
		K.expand(K.center_v(K.VB(3, [K.L(str(hero.identity.name), t.fh, 25, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"clip": true}),
			_dim("%s %s · %s rules" % [hero.identity.species, kinds, f.year], 14)])))]))
	var walk := 0
	for x in s.speeds:
		if x.type == "walk":
			walk = int(x.value)
	v.add_child(K.HB(8, [_stat("HIT POINTS", str(s.hitPoints.max)), _stat("ARMOR", str(s.armorClass.total)), _stat("SPEED", str(walk)), _stat("INITIATIVE", U.signed(s.initiative.total))]))
	var ab := K.HB(6)
	for a in AB:
		ab.add_child(_stat(a.to_upper(), str(s.abilities[a].score)))
	v.add_child(ab)
	var rows := []
	var row := func(what: String, val: String, fn = null, act := "Change") -> void:
		var r := K.HB(10, [K.expand(K.VB(1, [_cap(what), _l(val, 15, null, {"wrap": true})]))])
		if fn is Callable:
			r.add_child(K.center_v(_l(act, 14, t.accent)))
		var box := K.P({}, r, [0, 5, 0, 5])
		box.set_meta("say", what)
		if fn is Callable:
			K.on_tap(box, fn)
		rows.append(box)
	# What they'd really use first: the best to hit, then the bigger die (the kit's own order).
	var atk: Array = s.attacks.filter(func(a): return a.kind != "unarmed" or cn == "Monk")
	var top: int = atk.map(func(a): return int(a.toHit)).max() if atk.size() else 0
	atk = atk.filter(func(a): return int(a.toHit) == top) + atk.filter(func(a): return int(a.toHit) != top)
	if atk.size():
		row.call("FIGHTS WITH", "\n".join(atk.slice(0, 3).map(func(a): return "%s: %s to hit, %s" % [a.name, U.signed(a.toHit), a.damage])), _kit_win if cl.kits.size() > 1 else null)
	var styles: Array = hero.features.filter(func(x): return x.source == "Fighting Style").map(func(x): return str(x.name))
	if styles.size():
		if c.has("build"):
			row.call("FIGHTING STYLE", ", ".join(styles), back, "In the plan")
		else:
			row.call("FIGHTING STYLE", str(f.style), _style_win)
	row.call("SPECIAL", _special(), _special_win, "Read")
	if hero.spells.size():
		row.call("SPELLS", ", ".join(hero.spells.map(func(x): return str(x.name))) + ". Swap them on the sheet's Spells tab.", null)
	row.call("GOOD AT", ", ".join(s.skills.filter(func(x): return x.prof >= 1).map(func(x): return str(x.name))), _skills_win)
	if Maker.species_of(f).has("pick") and (U.dg(Maker.species_of(f), "pick").has("lineage") or f.has("dragon") or _sizes(f).size() > 1):
		row.call("YOUR KIND OF %s" % str(f.species).to_upper(), str(f.get("lineage", "%s dragon" % f.dragon if f.has("dragon") else f.size)), _kind_win)
	if U.dg(Maker.species_of(f), "pick").has("feat"):
		var ft := Maker._feat(f) if f.year == "2024" else str(f.get("feat", ""))
		row.call("A FEAT, AS A %s" % str(f.species).to_upper(), ft if ft != "" else "Yours to pick.", _feat_win, "Change" if ft != "" else "Pick")
	row.call("BACKGROUND", "%s. %s" % [f.background, Maker.background_of(f).line], _background_win)
	row.call("ABILITY SCORES", "Set for a %s. Roll them, buy them or move them." % cn if not c.has("scores") else "Your own.", _scores_win)
	row.call("SPEAKS", ", ".join(f.languages.map(func(x): return _title(x))), _languages_win)
	row.call("ALIGNMENT", str(f.alignment) if Maker.ALIGNMENTS.has(str(f.get("alignment", ""))) else "Yours to pick, or leave it.", _alignment_win, "Change" if Maker.ALIGNMENTS.has(str(f.get("alignment", ""))) else "Pick")
	if s.proficiencies.tools.size():
		row.call("TOOLS", ", ".join(s.proficiencies.tools), _tools_win if Maker.tool_asks(f).size() else (_skills_win if Maker.skilled(f) > 0 else null))
	# (A pack by its name, not the dozen things in it: core/play.gd add_pack.)
	row.call("CARRIES", ", ".join(hero["items"].filter(func(i): return i.get("containerId") == null).map(func(i): return str(i.get("pack", i.name)) + (" × %d" % int(i.quantity) if int(i.quantity) > 1 else "")) + ["%d gp" % int(hero.currency.gp)]), _kit_win if f.year == "2024" else null)
	var body := K.VB(3)
	for i in rows.size():
		if i > 0:
			body.add_child(K.line(Color(t.text2, 0.16)))
		body.add_child(rows[i])
	v.add_child(K.P(t.card, body, [14, 9, 14, 9]))
	v.add_child(_dim("The app chose what you didn't. Change any line now, or later on the sheet."))
	foot.add_child(_gold("Play %s" % hero.identity.name, _play))

func _sizes(f: Dictionary) -> Array:
	var z = Maker.species_of(f).size
	return z if z is Array else [z]

# What they can do that others can't, in a line: the counted things first.
func _special() -> String:
	var bits := []
	for r in hero.resources:
		var n := int(U.num(r.max))
		bits.append("%s, %s" % [r.name, ("%d points" % n) if str(r.name).contains("Points") or str(r.name).to_lower().begins_with("lay on") else ("once" if n == 1 else "%d times" % n)] + (" a rest" if r.reset == "short" else " a day") if n < 1000 else "%s, unlimited" % r.name)  # (9999: a 2014 barbarian 20's Rages; a paladin 20's Lay on Hands is 100)
	for x in hero.features:
		if bits.size() < 5 and x.kind in ["class", "species"] and not hero.resources.any(func(r): return str(x.name).begins_with(str(r.name))) \
				and not str(x.name).begins_with("Spellcasting") and not str(x.name) in ["Pact Magic", "Darkvision", "Fighting Style", "Weapon Mastery", "Domain Spells", "Divine Domain", "Otherworldly Patron", "Sorcerous Origin"]:
			bits.append(str(x.name))
	return ". ".join(bits.slice(0, 5)) + "."

# Everything they can do, in the rules' words.
func _special_win() -> void:
	var kids := []
	for x in hero.features:
		if str(x.name).begins_with("Spellcasting"):
			continue
		kids.append(K.VB(2, [K.L(str(x.name), t.fh, 16, t.accent, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}), _dim(FillIn.plain_text(x.description), 13.5)]))
	_window("What %s can do" % hero.identity.name, kids)

func _play() -> void:
	var id: String = hero.id
	# Their face is the class's, until they set their own (the sheet's pencil).
	var path := "res://art/monsters/%s.png" % str(FACE[hero.made["class"]])
	if ResourceLoader.exists(path):
		var img: Image = (load(path) as Texture2D).get_image()
		if img != null:
			if img.is_compressed():
				img.decompress()
			Portraits.save_bytes(id, img.save_png_to_buffer())
	made.emit(hero)

# ---------- the windows that change a line ----------

func _close_win() -> void:
	_drop_win()
	var then := _on_close
	_on_close = Callable()
	if then.is_valid():
		then.call()

func _drop_win() -> void:
	if is_instance_valid(_win):
		remove_child(_win)
		_win.queue_free()
	_win = null

# The same window again (a choice in it changed) stays where it was scrolled to.
# foot: buttons that stay under a long list, in sight.
func _window(title: String, kids: Array, foot: Control = null) -> void:
	var at := 0
	if is_instance_valid(_win) and _win.get_meta("title", "") == title:
		at = (_win.get_meta("sc") as ScrollContainer).scroll_vertical
	_drop_win()
	# The page's box is left, and the phone's keyboard with it: "Reading the page" opened behind it, and
	# the tap to see what was there stopped the reading (the user's phone, 2026-12-22).
	var typed := get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	if typed is LineEdit or typed is TextEdit:
		typed.release_focus()
	var dim := ColorRect.new()
	dim.name = "Window"
	dim.set_meta("title", title)
	dim.color = Color(0.02, 0.03, 0.05, 0.6)
	K.full(dim)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	K.on_tap(dim, func():
		if not dim.get_meta("stays", false):
			_close_win())
	var body := K.VB(10, kids)
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.mouse_filter = Control.MOUSE_FILTER_PASS
	K.slim_scrollbar(sc, t)
	sc.add_child(_in(body))
	dim.set_meta("sc", sc)
	var x := K.P({"fill": Color(t.text2, 0.12), "radius": 16}, K.icon("close", t.text2, 14), [9, 9, 9, 9])
	x.set_meta("say", "Close")
	K.on_tap(x, _close_win)
	var card := K.P(t.sheet, K.VB(12, [K.HB(8, [K.expand(K.L(title, t.fh, 21, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})), K.center_v(x)]), sc] + ([_in(foot)] if foot != null else [])), [18, 16, 18, 18])
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	var holder := MarginContainer.new()
	holder.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	holder.grow_vertical = Control.GROW_DIRECTION_BEGIN
	holder.add_theme_constant_override("margin_bottom", int(8 * K.S))
	for side in ["left", "right"]:
		holder.add_theme_constant_override("margin_" + side, K.sheet_side(size.x))
	holder.add_child(card)
	dim.add_child(holder)
	dim.set_meta("holder", holder)
	_win = dim
	add_child(dim)
	# As tall as what's in it, up to most of the screen, or what the keyboard leaves of it.
	var fit_ := func():
		if is_instance_valid(sc) and is_instance_valid(body):
			var room := minf(size.y * 0.72, size.y - K.keyboard(self) - 130 * K.S) - (foot.get_combined_minimum_size().y if is_instance_valid(foot) else 0.0)
			sc.custom_minimum_size.y = minf(body.get_combined_minimum_size().y, maxf(room, 90 * K.S))
	dim.set_meta("fit", fit_)
	body.minimum_size_changed.connect(fit_)
	fit_.call()
	fit_.call_deferred()
	if at > 0:
		(func():
			await get_tree().process_frame
			if is_instance_valid(sc):
				sc.scroll_vertical = at).call_deferred()

func _changed(set_: Dictionary) -> void:
	c.merge(set_, true)
	if c.has("build"):
		plan.take(set_)  # the scores and the background are the plan's too
	_close_win()
	show_page()

# A row to pick: its name, its words, lit when it's the one now.
func _option(name_: String, text: String, on: bool, fn: Callable) -> Control:
	var x := _card([K.HB(10, [K.expand(K.VB(2, [K.L(name_, t.fh, 17, t.accent if on else t.text), _dim(text, 13.5)])), K.center_v(K.glyph("check", t.accent, 18) if on else K.gap(18, 18))])], on)
	x.set_meta("say", name_)
	return K.on_tap(x, fn)

# 2024: the class's gear or coins, and the background's or coins (core/maker.gd COINS).
func _kit_win() -> void:
	var f: Dictionary = hero.made
	var kits: Array = Maker.classes(f.year)[f["class"]].kits
	var y24: bool = f.year == "2024"
	var coins := U.ag(f, "coins")
	var things := func(k: Dictionary) -> String:
		return ", ".join(k.get("items", []).map(func(x): return "%s × %d" % x if x is Array else str(x)) + (["%d gp" % int(k.gold)] if y24 else []))
	var rows := []
	for i in kits.size():
		if not Maker.kit_ok(f, kits[i]):
			continue
		var set_ := {"kit": i, "coins": coins.filter(func(k): return k != "class")}
		if kits[i].has("style"):
			set_["style"] = kits[i].style
		rows.append(_option(kits[i].name, things.call(kits[i]), int(f.kit) == i and not "class" in coins, _changed.bind(set_)))
	if y24:
		var buy := func(k: String, n: int) -> Control:
			return _option("%d gp instead" % n, "Buy your own: add it on the sheet's Gear tab.", k in coins, _changed.bind({"coins": coins.filter(func(x): return x != k) + [k]}))
		var bg := Maker.background_of(f)
		rows.push_front(_cap("YOUR CLASS: %s" % str(f["class"]).to_upper()))
		rows.append_array([buy.call("class", int(Maker.COINS[f["class"]])), _cap("YOUR BACKGROUND: %s" % str(f.background).to_upper()),
			_option("Its gear", things.call(bg), not "background" in coins, _changed.bind({"coins": coins.filter(func(k): return k != "background")})),
			buy.call("background", int(Maker.COINS.background))])
	_window("What do you start with?" if y24 else "What do you fight with?", rows)

func _style_win() -> void:
	var f: Dictionary = hero.made
	var all := Maker.styles_for(f.year, f["class"])
	_window("Fighting style", all.keys().map(func(n): return _option(n, all[n], f.style == n, _changed.bind({"style": n}))))

func _background_win() -> void:
	var f: Dictionary = hero.made
	var rows := []
	for b in Maker.backgrounds(f.year):
		var more: String = ", ".join(b.skills.map(func(x): return _title(x)))
		if b.has("feat"):
			more += ". Feat: %s" % b.feat
		rows.append(_option(b.name, "%s %s." % [b.line, more], f.background == b.name, func():
			c.erase("up")
			c.erase("skills")
			_changed({"background": b.name})))
	rows.append(_book_row("backgrounds", func(e: Dictionary):
		if str(e.year) != str(c.year):
			return  # (the book's page said why: ui/my_book.gd _add)
		c.erase("up")
		c.erase("skills")
		_changed({"background": e.name})))
	_window("What did you do before?", rows)

func _book_row(kind: String, then_: Callable) -> Control:
	return K.HB(0, [_chip("+ From rulebooks", false, add_from_book.bind(kind, c.year, {}, then_)), K.expand(K.gap(0))])

# The feat a 2024 human or a book's species gives.
func _feat_win() -> void:
	var f: Dictionary = hero.made
	var rows := []
	for n in Maker.free_feats(f):
		rows.append(_option(n, FillIn.plain_text(Maker.feat_of(f.year, n.get_slice(" (", 0)).get("text", "")).substr(0, 260), n == str(Maker._feat(f) if f.year == "2024" else f.get("feat", "")), _changed.bind({"feat": n})))
	rows.append(_book_row("feats", func(e: Dictionary):
		if str(e.year) == str(c.year):
			_changed({"feat": e.name})))
	_window("Which feat?", rows)

func _kind_win() -> void:
	var f: Dictionary = hero.made
	var pick := U.dg(Maker.species_of(f), "pick")
	var kids := []
	for l in pick.get("lineage", []):
		kids.append(_option(l.name, l.line, f.get("lineage", "") == l.name, _changed.bind({"lineage": l.name})))
	if pick.has("dragon"):
		kids.append(_dim("Your dragon: what you breathe, and what hurts you half as much."))
		kids.append(_flow(pick.dragon.keys().map(func(d): return _chip("%s · %s" % [d, pick.dragon[d][0]], f.dragon == d, _changed.bind({"dragon": d})))))
	if _sizes(f).size() > 1:
		kids.append(_cap("SIZE"))
		kids.append(_flow(_sizes(f).map(func(z): return _chip(z, f.size == z, _changed.bind({"size": z})))))
	_window("Your kind of %s" % str(f.species).to_lower(), kids)

# Pick n from a list: chips that go on and off; the oldest lets go when there's one too many.
# A group: {cap, n, from, on}, and maybe parts: [[name, ids]] under small headings, after `from` (more: the
# chip that unfolds them), or among: the number of the group whose picks are the ones to pick from.
func _pick_some(title: String, groups: Array, done: Callable) -> void:
	var kids := []
	var draws := []
	var again := func():
		for d in draws:
			d.call()
	for g in groups:
		kids.append(_cap(g.cap))
		var box := K.VB(7)
		var chips := func(ids: Array) -> Control:
			var out := []
			for id in ids:
				# Picked in another group: dim, or it would be had twice and the app would swap one.
				var taken: bool = not id in g.on and not g.has("among") and groups.any(func(o): return not o.has("among") and id in o.on)
				out.append(_chip(_pick_name(id), id in g.on, func():
					if taken:
						return
					if id in g.on:
						g.on.erase(id)
					else:
						g.on.append(id)
						if g.on.size() > int(g.n):
							g.on.pop_front()
					again.call()))
				out[-1].modulate.a = 0.4 if taken else 1.0
			return _flow(out)
		var draw := func():
			for x in box.get_children():
				box.remove_child(x)
				x.queue_free()
			if g.has("among"):
				g.from = groups[g.among].on
				g.on = g.on.filter(func(x): return x in g.from)
				if g.on.is_empty():
					g.on = g.from.slice(-1)
			if g.from.size():
				box.add_child(chips.call(g.from))
			var parts: Array = g.get("parts", [])
			if g.has("more") and parts.size() and not g.get("open", false) and not parts.any(func(p): return p[1].any(func(x): return x in g.on)):
				box.add_child(K.HB(0, [_chip(str(g.more), false, func():
					g["open"] = true
					again.call()), K.expand(K.gap(0))]))
				return
			for p in parts:
				box.add_child(_dim(str(p[0]), 13))
				box.add_child(chips.call(p[1]))
		draws.append(draw)
		draw.call()
		kids.append(box)
	_window(title, kids, _gold("Done", func(): done.call(groups)))

func _skills_win() -> void:
	var f: Dictionary = hero.made
	var cl: Dictionary = Maker.classes(f.year)[f["class"]]
	var fixed := Maker.fixed_skills(f)
	var groups := [{"cap": "AS A %s: PICK %d" % [str(f["class"]).to_upper(), int(cl.skills.n)], "n": int(cl.skills.n), "from": cl.skills.from.filter(func(s): return not s in fixed), "on": f.skills.duplicate()}]
	var pick := U.dg(Maker.species_of(f), "pick")
	var n := int(pick.get("skill", 0))
	if n > 0:
		groups.append({"cap": "AS A %s: PICK %d" % [str(f.species).to_upper(), n], "n": n,
			"from": (pick.skill_from if pick.has("skill_from") else Rules.SKILLS.map(func(x): return x[0])).filter(func(s): return not s in fixed), "on": f.free_skills.slice(0, n)})
	var twice := Maker.twice(f)
	if twice.size():  # 2014: "a different proficiency of the same kind"
		groups.append({"cap": "%s CAME TWICE: PICK %s INSTEAD" % [" AND ".join(twice.map(func(x): return _title(x).to_upper())), "ANOTHER" if twice.size() == 1 else str(twice.size())], "n": twice.size(),
			"from": Rules.SKILLS.map(func(x): return x[0]).filter(func(s): return not s in fixed), "on": f.free_skills.slice(n)})
	if Maker.skilled(f) > 0:
		var had := Maker.tools_of(f)
		groups.append({"cap": "SKILLED: PICK %d SKILLS OR TOOLS" % (3 * Maker.skilled(f)), "n": 3 * Maker.skilled(f), "from": Rules.SKILLS.map(func(x): return x[0]).filter(func(s): return not s in fixed),
			"on": f.free_skills.slice(n), "parts": Maker.tool_parts(Maker.tools().filter(func(x): return not x in had)), "more": "Or tools  ▾"})
	_pick_some("What are you good at?", groups, func(g: Array):
		var free := []
		for i in range(1, g.size()):
			free += g[i].on.filter(func(s): return not s in g[0].on and not s in free)
		_changed({"skills": g[0].on, "free_skills": free} if g.size() > 1 else {"skills": g[0].on}))
	if fixed.size():
		_win_note("You already have %s." % ", ".join(fixed.map(func(x): return _title(x))))

func _win_note(s: String) -> void:
	var body: Node = (_win.get_meta("sc") as ScrollContainer).get_child(0).get_child(0)
	body.add_child(_dim(s))
	body.move_child(body.get_child(-1), 0)

# The tools that are the player's to pick, and which of a bard's instruments is in the pack.
func _tools_win() -> void:
	var f: Dictionary = hero.made
	var groups := []
	for a in Maker.tool_asks(f):
		var own: Array = f.tools[a.key]
		var other: Array = (Maker.tools_of(f) + f.free_skills).filter(func(x): return not x in own)
		var from: Array = a.from.filter(func(x): return not x in other)
		var parts := Maker.tool_parts(from)
		groups.append({"key": a.key, "cap": ("AS A %s: PICK %d" % [str(a.of).to_upper(), int(a.n)]) if not a.has("twice") else "%s CAME TWICE: PICK %s INSTEAD" % [" AND ".join(a.twice.map(func(x): return Rules.tool_name(x).to_upper())), "ANOTHER" if int(a.n) == 1 else str(int(a.n))], "n": int(a.n), "from": from if parts.size() < 2 else [], "parts": parts if parts.size() > 1 else [], "on": own.duplicate()})
	if f.has("carries"):
		groups.append({"key": "carries", "cap": "THE ONE IN YOUR PACK", "n": 1, "from": [], "among": groups.size() - 1, "on": [f.carries]})
	_pick_some("Tools and instruments", groups, func(g: Array):
		var set_ := {"tools": {}}
		for x in g:
			if x.key != "carries":
				set_.tools[x.key] = x.on
			elif x.on.size():
				set_["carries"] = x.on[0]
		_changed(set_))

func _pick_name(id: String) -> String:
	return Rules.tool_name(id) if id in Maker.tools() else _title(id)

func _languages_win() -> void:
	var f: Dictionary = hero.made
	var base: Array = Maker.species_of(f).get("languages", ["common"])
	var n: int = f.languages.size() - base.size()
	_pick_some("What do you speak?", [{"cap": "PICK %d MORE" % n, "n": n, "from": Maker.LANGUAGES[f.year].filter(func(x): return not x in base), "on": f.languages.filter(func(x): return not x in base),
		"parts": [["If your DM allows it:", Maker.RARE[f.year].filter(func(x): return not x in base)]], "more": "Rarer ones, if your DM allows it  ▾"}],
		func(g: Array): _changed({"languages": g[0].on}))
	_win_note("Everyone speaks Common." if base.size() == 1 else "You already speak %s." % " and ".join(base.map(func(x): return _title(x))))

# One of the nine, or none (SRD 5.1 page 58, SRD 5.2's step 4).
func _alignment_win() -> void:
	var now := str(hero.made.get("alignment", ""))
	_window("What are they like?", Maker.ALIGNMENTS.keys().map(func(n): return _option(n, Maker.ALIGNMENTS[n], now == n, _changed.bind({"alignment": n}))))
	_win_note("An evil character? Ask your DM first.")

# The scores: the usual six, rolled (4d6, the lowest left out), bought with 27 points, or typed in from
# the player's own dice (SRD 5.2's three ways, and "Real dice are always welcome").
func _scores_win(mode := "", now := {}, picked := "") -> void:
	var f: Dictionary = hero.made
	var cl: Dictionary = Maker.classes(f.year)[f["class"]]
	if now.is_empty():
		now = f.scores.duplicate()
	if mode == "":
		mode = str(c.get("score_way", "usual"))
	var modes := K.HB(6)
	var again := func(m: String, n: Dictionary, p := ""): _scores_win(m, n, p)
	var order := Maker.by_use(cl)
	var place := func(nums: Array) -> Dictionary:  # the best number where the class needs it most
		nums.sort()
		nums.reverse()
		var out := {}
		for i in 6:
			out[order[i]] = nums[i]
		return out
	var go := func(m: String) -> void:
		if m == "usual" or m == "points":
			again.call(m, cl.scores.duplicate())
		elif m == "roll":
			var nums := []
			for i in 6:
				var d := []
				for j in 4:
					d.append(randi_range(1, 6))
				d.sort()
				nums.append(d[1] + d[2] + d[3])
			again.call("roll", place.call(nums))
		else:
			again.call("own", now)
	for m in [["usual", "The usual"], ["roll", "Roll"], ["points", "Points"], ["own", "My dice"]]:
		modes.add_child(_chip(m[1], mode == m[0], go.bind(m[0]), 13.5))
	var spent := 0
	for a in AB:
		spent += int(Maker.COST.get(int(now[a]), 0))
	var g := GridContainer.new()
	g.mouse_filter = Control.MOUSE_FILTER_PASS
	g.columns = 3
	g.add_theme_constant_override("h_separation", int(8 * K.S))
	g.add_theme_constant_override("v_separation", int(8 * K.S))
	var step := mode in ["points", "own"]
	for a in AB:
		var add := int(f.up.get(a, 0))
		var kids := [K.center(_cap(a.to_upper() + (" +%d" % add if add else ""))), K.center(K.L(str(int(now[a]) + add), t.fn, 24, t.accent if picked == a else t.text))]
		if step:
			var btn := func(s: String, d: int) -> Control:
				var b := K.P(t.chip, K.center(K.L(s, t.fn, 18, t.accent)), [0, 5, 0, 6])
				b.set_meta("say", "%s %s" % [a, s])
				K.on_tap(b, func():
					var n := now.duplicate()
					n[a] = int(n[a]) + d
					var lo := 8 if mode == "points" else 3
					var hi := 15 if mode == "points" else 18
					if n[a] < lo or n[a] > hi or (mode == "points" and d > 0 and spent - int(Maker.COST[int(now[a])]) + int(Maker.COST[n[a]]) > 27):
						return
					again.call(mode, n))
				return K.expand(b)
			kids.append(K.HB(6, [btn.call("−", -1), btn.call("+", 1)]))
		var p: Dictionary = t.abil_card.duplicate()
		if picked == a:
			p.merge(_lit(), true)
		var cell := K.P(p, K.VB(4, kids), [8, 8, 8, 9])
		cell.set_meta("say", a)
		if not step:
			K.on_tap(cell, func():
				if picked == "":
					again.call(mode, now, a)
				else:
					var n := now.duplicate()
					n[a] = now[picked]
					n[picked] = now[a]
					again.call(mode, n))
		g.add_child(K.expand(cell))
	var tip: String = {"usual": "The usual six numbers, the best where a %s needs it. Tap two to swap them." % f["class"], "roll": "4d6 each, the lowest die left out. Tap two to swap them, or Roll again.",
		"points": "%d of 27 points spent." % spent, "own": "Rolled your own dice? Put the numbers in."}[mode]
	var kids := [modes, _dim(tip), g]
	var pick := U.dg(Maker.species_of(f), "pick")
	if f.year == "2024" or pick.has("up") or pick.has("up_ways"):
		kids.append(_cap("YOUR %s ADDS" % ("BACKGROUND" if f.year == "2024" else "SPECIES")))
		var ways := Maker.up_ways(f)
		if ways.size() > 15:  # a book's own ways: the best for this class first
			var best := []
			for i in 11:
				best.append(Maker.best_up(now, cl, ways))
				ways.erase(best[-1])
			ways = best if best.any(func(u): return _same(u, f.up)) else [f.up] + best
			ways.append({})
		kids.append(_flow(ways.map(func(u): return _chip("Another…", false, _ups_win.bind(mode, now), 13) if u.is_empty() else _chip(", ".join(u.keys().map(func(k): return "%s +%d" % [k.to_upper(), u[k]])), _same(u, f.up), func():
			c["up"] = u
			hero = Maker.make(c)
			again.call(mode, now), 13)), 6))
	kids.append(_gold("Done", func(): _changed({"scores": now, "score_way": mode, "up": hero.made.up})))
	_window("Ability scores", kids)

func _same(a: Dictionary, b: Dictionary) -> bool:
	return a.size() == b.size() and a.keys().all(func(k): return int(b.get(k, 0)) == int(a[k]))

# A book's own ways to raise the scores, one tap at a time: what goes up by 2, then by 1.
func _ups_win(mode: String, now: Dictionary, picked := {}) -> void:
	var f: Dictionary = hero.made
	var fixed: Dictionary = Maker.species_of(f).up
	var ways: Array = Maker.up_ways(f).filter(func(u): return picked.keys().all(func(a): return int(u.get(a, 0)) == int(picked[a])))
	if ways.size() == 1:
		c["up"] = ways[0]
		hero = Maker.make(c)
		_scores_win(mode, now)
		return
	var kids := []
	for n in [2, 1]:
		var from := AB.filter(func(a): return not fixed.has(a) and not picked.has(a) and ways.any(func(u): return int(u.get(a, 0)) == n))
		if from.size():
			kids.append(_cap("+%d TO" % n))
			kids.append(_flow(from.map(func(a): return _chip("%s %d" % [a.to_upper(), int(now[a])], false, _ups_win.bind(mode, now, picked.merged({a: n}))))))
	if picked.size():
		kids.push_front(_l("Now: " + ", ".join(picked.keys().map(func(a): return "%s +%d" % [a.to_upper(), int(picked[a])])), 15, t.accent))
	_window("What goes up?", kids)
