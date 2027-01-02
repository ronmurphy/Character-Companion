# "Add a spell" on the Spells tab (the user, 2026-12-13: "yes to the add a spell … along with the
# spells allowed by class, the wizards spell book, spell slots, etc."; then "you have permission for
# making decisions"; my pick A with D's note, mockups/shots/app/add-spell-options.jpg). A sheet with
# the class's own spells (core/spell_list.gd): search, a chip per level, Add on each row; a tap on a
# row shows its text. A wizard's Add is free while the level-ups have left picks, then asks: copy it
# (the gold comes off the coins) or free (the DM says so). The note on top of the Spells tab, when
# spells are left to pick, opens this too.
#   SpellAdd.open(sheet, class_name := "")
extends RefCounted

const K := preload("res://ui/kit.gd")
const U := preload("res://core/util.gd")
const SpellList := preload("res://core/spell_list.gd")
const ItemSpells := preload("res://core/item_spells.gd")
const Rules := preload("res://core/engine.gd")

var h  # the sheet (ui/sheet.gd)
var cls := ""
var level := -2  # -2: not picked yet (the newest level, or Cantrips when only those are open), -1: all
var query := ""
var open_name := ""  # the row showing its text
# What this sheet did, for Undo while it's open: "<class>|<spell>" -> {kind: "add" | "prepare",
# paid: {coin: how many}} (a multiclass caster's two lists each their own; Antigravity's read).
var added := {}
var search: LineEdit
var secrets := false  # a bard's Magical Secrets: the other classes' lists too
var list_v: VBoxContainer
var head_v: VBoxContainer
var holder: Control
var list_sc: ScrollContainer

func _fit(v: Control) -> void:
	if not is_instance_valid(list_sc) or not is_instance_valid(v):
		return
	var room: float = h.size.y - float(h._kb_h()) - (v.size.y - list_sc.size.y) - 80 * K.S
	var want := clampf(room, 120 * K.S, clampf(h.size.y / K.S * 0.5, 220, 520) * K.S)
	if absf(list_sc.custom_minimum_size.y - want) > 2.0:
		list_sc.custom_minimum_size.y = want

static func open(sheet, cname := "") -> void:
	var a = load("res://ui/spell_add.gd").new()
	a.h = sheet
	var cs := SpellList.casters(sheet.ch, sheet.s)
	if cs.is_empty():
		return
	a.cls = cs[0].name
	for c in cs:
		if cname != "" and c.name.to_lower() == cname.to_lower():
			a.cls = c.name
	if cname == "":  # the first class with places open
		for o in SpellList.open(sheet.ch, sheet.s):
			a.cls = o.name
			break
	for o in SpellList.open(sheet.ch, sheet.s):  # only a Lore bard's two of any class left: those lists shown
		if o.name == a.cls and int(o.cantrips) + int(o.spells) == 0 and int(o.secret) > 0:
			a.secrets = true
	a._show()

func _c() -> Dictionary:
	return SpellList.caster(h.ch, cls, h.s)

func _show() -> void:
	var t: Dictionary = h.t
	var v := K.VB(10)
	head_v = K.VB(8)
	v.add_child(head_v)
	v.add_child(K.line(Color(t.accent, 0.35)))
	search = h._field(query, "Search the %s spells" % cls)
	search.text_changed.connect(func(txt: String):
		query = txt
		_fill())
	v.add_child(search)
	list_v = K.VB(8)
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.custom_minimum_size = Vector2(0, clampf(h.size.y / K.S * 0.5, 220, 520)) * K.S
	list_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(list_v)
	v.add_child(sc)
	v.add_child(K.HB(10, [h._button("Done", t.roll_btn, t.accent, func(): _close())]))
	holder = h._sheet(v)
	holder.set_meta("spell_add", self)  # kept alive while the sheet is open
	# The phone's keyboard (typing a search) lifts the sheet: the list gets shorter so the title and
	# the search box stay on screen.
	list_sc = sc
	var tm := Timer.new()
	tm.wait_time = 0.15
	tm.autostart = true
	tm.timeout.connect(_fit.bind(v))
	holder.add_child(tm)
	holder.tree_exiting.connect(func():
		if added.size():
			h.rebuild.call_deferred())
	_head()
	_fill()

func _close() -> void:
	if is_instance_valid(holder):
		holder.queue_free()

# The title, the counts, the classes (a multiclass caster) and the level chips.
func _head() -> void:
	var t: Dictionary = h.t
	for c in head_v.get_children():
		head_v.remove_child(c)
		c.queue_free()
	var c := _c()
	if c.is_empty():
		return
	var right := ""
	if c.kind == "book":
		right = "%d in your book" % _book_size()
	elif int(c.spells[1]) > 0:
		right = "%d of %d %s" % [int(c.spells[0]), int(c.spells[1]), c.what]
	head_v.add_child(h._title_row("Add a %s spell" % cls, right))
	head_v.add_child(h._small(_note(c)))
	var cs := SpellList.casters(h.ch, h.s)
	if cs.size() > 1:
		var chips := []
		for x in cs:
			chips.append(h._choice("%s %d" % [x.name, x.level], x.name == cls, func():
				cls = x.name
				if is_instance_valid(search):
					search.placeholder_text = "Search the %s spells" % cls
				level = -2
				open_name = ""
				_head()
				_fill()))
		head_v.add_child(h._chip_flow(chips))
	var waits: Array = c.arcana.keys().filter(func(l): return int(c.arcana[l]) == 0)
	if level == -2 and waits.size() and int(c.cantrips[1]) <= int(c.cantrips[0]) and int(c.spells[1]) <= int(c.spells[0]):
		level = int(waits[0])  # only a Mystic Arcanum left to pick
	if level == -2:
		level = 0 if int(c.cantrips[1]) > int(c.cantrips[0]) and int(c.spells[1]) <= int(c.spells[0]) else int(c.max_level)
	var lv_chips := [h._choice("All", level == -1, _set_level.bind(-1))]
	if int(c.cantrips[1]) > 0:
		lv_chips.append(h._choice("Cantrips", level == 0, _set_level.bind(0)))
	for lv in range(1, maxi(int(c.max_level), int(c.get("arcanum", 0))) + 1):
		lv_chips.append(h._choice(("Level %d" if lv <= int(c.max_level) else "Arcanum %d") % lv, level == lv, _set_level.bind(lv)))
	if not (c.get("secrets", []) as Array).is_empty():
		lv_chips.append(h._choice("Magical Secrets", secrets, func():
			secrets = not secrets
			_head()
			_fill()))
	head_v.add_child(h._chip_flow(lv_chips))

func _book_size() -> int:
	var n := 0
	for sp in U.ag(h.ch, "spells"):
		if sp is Dictionary and str(sp.get("source", "")).to_lower() == "wizard" and int(U.num(sp.get("level"))) > 0 and not sp.get("alwaysPrepared", false):
			n += 1
	return n

# What's open, in a line: "2 free picks left (Wizard 5) and 1 cantrip", "All 6 known: …".
func _note(c: Dictionary) -> String:
	var ns := int(c.spells[1]) - int(c.spells[0])
	var nc := int(c.cantrips[1]) - int(c.cantrips[0])
	var bits := []
	match str(c.kind):
		"book":
			if ns > 0:
				bits.append("%d free %s left (%s %d)" % [ns, "pick" if ns == 1 else "picks", cls, int(c.level)])
				if int(c.get("savant", 0)) > 0:
					bits.append("%d of the book's are Evocation Savant's: evocation spells" % int(c.savant))
			else:
				var cost := SpellList.copy_cost(1)
				bits.append("From a scroll or book: %d gp and %d hours a spell level" % [int(cost.gp), int(cost.hours)])
		"knows":
			bits.append(("%d more to learn" % ns) if ns > 0 else ("%d too many known" % -ns if ns < 0 else "All %d known: to swap one at a level-up, remove one first" % int(c.spells[1])))
		_:
			# 2014 clerics, druids and paladins and the 2024 tables' preparers have the Book's diamonds;
			# a 2024 bard, sorcerer or warlock changes one at a level-up: Remove, then Add.
			var diamonds: bool = load("res://core/play.gd").prepare_limits(h.ch, h.s).any(func(l): return str(l.className) == cls)
			bits.append(("%d more to prepare" % ns) if ns > 0 else ("%d too many prepared" % -ns if ns < 0 else ("All %d prepared: unprepare one in Book to change" if diamonds else "All %d prepared: to change one, open it and Remove, then Add") % int(c.spells[1])))
	if nc > 0:
		bits.append("%d %s to pick" % [nc, "cantrip" if nc == 1 else "cantrips"])
	elif nc < 0:
		bits.append("%d too many cantrips" % -nc)
	if SpellList.arcana_text(c.arcana) != "":
		bits.append(SpellList.arcana_text(c.arcana))
	var nf := int(c.free[1]) - int(c.free[0])
	if nf > 0:
		bits.append("%s: tap Magical Secrets" % SpellList.secret_text(nf, c.secrets) if not secrets else SpellList.secret_text(nf, c.secrets))
	return "Up to level %d · %s" % [int(c.max_level), " · ".join(bits)] if int(c.max_level) > 0 else " · ".join(bits)

func _set_level(lv: int) -> void:
	level = lv
	open_name = ""
	_head()
	_fill()

func _fill() -> void:
	var t: Dictionary = h.t
	for c in list_v.get_children():
		list_v.remove_child(c)
		c.queue_free()
	var rows := SpellList.choices(h.ch, cls, level, query, secrets)
	if rows.is_empty():
		list_v.add_child(h._small("No %s spells match." % cls if query != "" else "None at this level."))
		return
	var c := _c()
	var last := -1
	for r in rows:
		if level == -1 and int(r.level) != last:
			last = int(r.level)
			list_v.add_child(K.L("Cantrips" if last == 0 else "Level %d" % last, t.fh, 16, t.accent))
		elif list_v.get_child_count() > 0:
			list_v.add_child(K.line(Color(t.text2, 0.18)))
		list_v.add_child(_row(r, c))

func _meta(e: Dictionary) -> String:
	var lv := int(e.get("level", 0))
	var bits := ["Cantrip" if lv == 0 else "Level %d" % lv, str(e.get("school", "")), str(e.get("castingTime", "")), Rules.range_text(e.get("range", {}), false)]
	if e.get("concentration", false):
		bits.append("conc.")
	if e.get("ritual", false):
		bits.append("ritual")
	return " · ".join(bits.filter(func(b): return str(b) != ""))

func _row(r: Dictionary, c: Dictionary) -> Control:
	var t: Dictionary = h.t
	var e: Dictionary = r.entry
	var name := str(r.name)
	var lc := K.VB(0, [K.L(name, t.fb, 16, Color(t.text, 0.55) if r.have and not added.has(_key(name)) else t.text, HORIZONTAL_ALIGNMENT_LEFT, {"clip": true}),
		K.L(("%s · " % ", ".join(e.get("classes", []))) + _meta(e) if r.get("secret", false) else _meta(e), t.fb, 12, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"clip": true})])
	lc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	K.on_tap(lc, func():
		open_name = "" if open_name == name else name
		_fill())
	var right: Control
	if added.has(_key(name)):
		right = _pill("Added ✓  Undo", t.text2, _undo.bind(name))
	elif r.have:
		var i := _index_of(name)
		if c.kind == "prepares" and i >= 0 and not h.ch.spells[i].get("prepared", false) and int(r.level) > 0:
			right = _pill("Prepare", t.accent, func():
				h.ch.spells[i]["prepared"] = true
				added[_key(name)] = {"kind": "prepare"}
				_saved())
		else:
			right = K.L({"book": "In your book", "knows": "Known", "prepares": "Yours"}[c.kind] if int(r.level) > 0 else "Known", t.fb, 13, t.text2)
	else:
		right = _pill("Add", t.accent, _add.bind(name, int(r.level)))
	var v := K.VB(6, [K.HB(10, [lc, K.center_v(right)])])
	if open_name == name:
		var txt := str(h.plain(e.get("description", "")))
		v.add_child(K.L(txt.left(700) + ("…" if txt.length() > 700 else ""), t.fb, 13, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
		var facts := [str(e.get("components", "")), str(e.get("duration", ""))]
		v.add_child(K.L(" · ".join(facts.filter(func(f): return f != "")), t.fb, 12, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	return v

func _pill(text: String, col: Color, fn: Callable) -> Control:
	var p := K.P(h.t.roll_btn, K.L(text, h.t.fb, 14, col, HORIZONTAL_ALIGNMENT_CENTER), [14, 6, 14, 6])
	K.on_tap(p, fn)
	return p

func _index_of(name: String) -> int:
	var arr: Array = U.ag(h.ch, "spells")
	for i in arr.size():
		var sp = arr[i]
		if sp is Dictionary and str(sp.get("source", "")).to_lower() == cls.to_lower():
			var n := str(sp.get("name", "")).to_lower()
			var e := load("res://core/srd_spells.gd").find(n, SpellList.rules(h.ch)) as Dictionary
			if n == name.to_lower() or (not e.is_empty() and str(e.name).to_lower() == name.to_lower()):
				return i
	return -1

func _add(name: String, lv: int) -> void:
	var c := _c()
	if c.kind == "book" and lv > 0 and int(c.spells[1]) - int(c.spells[0]) <= 0:
		_ask_copy(name, lv)
		return
	_do_add(name, "free")

func _key(name: String) -> String:
	return cls + "|" + name

func _do_add(name: String, how: String) -> void:
	var before: Dictionary = U.dg(h.ch, "currency").duplicate()
	var r := SpellList.add(h.ch, cls, name, how, h.s)
	if not r.ok:
		if r.error == "gold":
			h._toast(name, "Not enough gold to copy it.", "")
		return
	# The coins as they were taken (a platinum broken into change, say), to give back the same.
	var paid := {}
	for k in before:
		var d := int(U.num(before[k])) - int(U.num(U.dg(h.ch, "currency").get(k)))
		if d != 0:
			paid[k] = d
	added[_key(name)] = {"kind": "add", "paid": paid}
	_saved()

# A wizard with no free picks left: copy it (gold and time) or free (a scroll the DM gave, a level-up
# the app didn't see).
func _ask_copy(name: String, lv: int) -> void:
	var half := SpellList.copy_half(h.ch, name)
	var cost := SpellList.copy_cost(lv, half)
	var have_gp := int(load("res://core/play.gd").coins_cp(h.ch)) / 100
	var can := have_gp >= int(cost.gp)
	var from := _scroll(name)
	var by_scroll := []
	if not from.is_empty() and can:
		by_scroll = [["From your scroll · DC %d, %d gp" % [10 + lv, int(cost.gp)], h.t.accent, _copy_scroll.bind(name, lv, str(from.id))]]
	h._info_sheet("Copy %s into your book?" % name, h.t.accent,
		"Copying a level %d spell from a scroll or another wizard's book takes %d hours and %d gp of inks (the free rules%s). You have %d gp.%s%s\n\nA level-up pick the app didn't see, or one the DM gives you: Free." % [lv, int(cost.hours), int(cost.gp), ", halved by Evocation Savant" if half else "", have_gp, "" if can else " Not enough for this one.",
			"" if by_scroll.is_empty() else "\n\nFrom your scroll: an Arcana check, and the scroll is used up either way. The gold only if it works."],
		by_scroll + [["Copy it · %d gp" % int(cost.gp) if by_scroll.is_empty() else "From a book", h.t.accent if can else h.t.text2, func():
			if can:
				_do_add(name, "copied")], ["Free", h.t.text, _do_add.bind(name, "gift")], ["Cancel", h.t.text2, func(): pass]])

# A scroll of this spell in Gear, or {}.
func _scroll(name: String) -> Dictionary:
	for it in U.ag(h.ch, "items"):
		if it is Dictionary and int(U.num(it.get("quantity", 1))) > 0 and ItemSpells.is_scroll(it) \
				and ItemSpells.scroll_spell(str(it.get("name", "")), ItemSpells.year_of(h.ch)).to_lower() == name.to_lower():
			return it
	return {}

# Copied from a scroll (both years): an Intelligence (Arcana) check of DC 10 + the spell's level, and "whether the
# check succeeds or fails, the spell scroll is destroyed". The gold only when it's copied (docs/srd-rulings.md).
func _copy_scroll(name: String, lv: int, id: String) -> void:
	var Play = load("res://core/play.gd")
	var sk: Dictionary = h._skill_of("arcana")
	var dc := 10 + lv
	var r: Array = await h._d20("check", str(sk.get("ability", "int")), int(sk.get("total", 0)), "Arcana, to copy %s: DC %d" % [name, dc], "",
		{"dc": dc, "adv": sk.get("advFrom", []), "dis": sk.get("disFrom", []), "prof": U.num(sk.get("prof")) >= 1})
	var it = Play.item(h.ch, id) if is_instance_valid(h) else null
	if r.is_empty() or not (it is Dictionary) or int(U.num(it.get("quantity", 1))) <= 0:
		return
	var won := int(r[1]) >= dc
	Play.take_one(it)
	if won:
		_do_add(name, "copied")
		if added.has(_key(name)):
			added[_key(name)]["scroll"] = id
	else:
		_saved()
	h._toast("Copy " + name, r[3] + [[r[0], h.t.text], ["DC %d: %s The scroll is used up." % [dc, "it's in your book." if won else "it isn't copied, and no gold is spent."], h.t.success if won else h.t.danger]],
		[[str(r[1]), h.t.success if won else h.t.danger]])

# Found again by its name and class each time (not by a place in the list, which can change).
func _undo(name: String) -> void:
	var a: Dictionary = added.get(_key(name), {})
	var j := _index_of(name)
	if j >= 0:
		if str(a.get("kind", "")) == "add" and h.ch.spells[j].get("added") is Dictionary:
			var Play = load("res://core/play.gd")
			for k in U.dg(a, "paid"):
				Play.set_coin(h.ch, k, int(U.num(U.dg(h.ch, "currency").get(k))) + int(a.paid[k]))
			var sc = Play.item(h.ch, str(a.get("scroll", "")))
			if sc is Dictionary:
				Play.back_one(sc)
			SpellList.remove(h.ch, j)
		elif str(a.get("kind", "")) == "prepare":
			h.ch.spells[j]["prepared"] = false
	added.erase(_key(name))
	_saved()

func _saved() -> void:
	if h.storage != null:
		h.storage.save(h.ch)
	h.s = Rules.compute(h.ch)
	h.play_changed.emit()
	_head()
	_fill()
