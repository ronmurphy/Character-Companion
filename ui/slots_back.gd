# Spell slots got back or made (core/slots_back.gd has the rules; the user's pick A, 2026-12-25:
# mockups/shots/app/srd-4-6-options-slots-back.jpg). One window, three uses:
#   Arcane Recovery, Natural Recovery   your slots as diamonds: a tap on a spent one brings it back, another lets
#                                       it go; it opens with the highest that fit already picked;
#   Font of Magic                       points into a slot, or a slot into points, the price on each button;
#   Wild Shape                          Wild Resurgence and Nature Magician, a button each.
#   var r: Dictionary = await load("res://ui/slots_back.gd").ask(get_tree(), t, ch, "Arcane Recovery")
#   r = {picked: {level: how many}} | {make: a level} | {give: a slot's key} | {wild: "use" | "slot" | "mage", n}
#     | {cancel: true}
# ctx: {no_bonus: why your bonus action can't be used now, no_use: why a slot can't become a Wild Shape now}.
extends "res://ui/lay_hands.gd"

const SlotsBack := preload("res://core/slots_back.gd")
const MAGIC := "Font of Magic"
const WILD := "Wild Shape"

var _what := ""
var _ctx := {}
var _picked := {}  # recovery: {level: how many}
var _sel := {}  # Font of Magic: {make: level} or {give: key}
var _said := ""  # why the last tap did nothing
var _tally: Label

static func ask(tree: SceneTree, theme: Dictionary, ch: Dictionary, what := MAGIC, ctx := {}) -> Dictionary:
	var p = load("res://ui/slots_back.gd").new()
	p.name = "SlotsBack"
	p._what = what
	p._ctx = ctx
	p.setup(tree, theme, ch)
	tree.root.add_child(p)
	var r: Dictionary = await p.done
	return r

func setup(tree: SceneTree, theme: Dictionary, ch: Dictionary) -> void:
	t = theme if not theme.is_empty() else Themes.get_theme("obsidian")
	_ch = ch
	if _what == MAGIC:
		var m := SlotsBack.magic(ch)
		var can: Array = m.get("make", []).filter(func(x): return x.ok) if str(_ctx.get("no_bonus", "")) == "" else []
		if can.size():
			_sel = {"make": int(can.back().level)}
	elif _what != WILD:
		_picked = SlotsBack.best(SlotsBack.recovery(ch, _what))
	K.full(self)
	load("res://ui/hold_turn.gd").by(self)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.03, 0.05, 0.45)
	K.full(dim)
	add_child(dim)
	K.on_tap(dim, _finish.bind({"cancel": true}))
	_tally = K.L("", t.fn, 13, t.text2)
	_tally.name = "Tally"
	var head := K.VB(4, [K.grip(t), K.HB(8, [K.expand(K.L(_what, t.fh, 20, t.accent)), K.center_v(_tally)])])
	head.name = "Grip"
	_list = K.VB(9)
	_foot = K.VB(0)
	_fill()
	_sc = ScrollContainer.new()
	_sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	K.slim_scrollbar(_sc, t)
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sc.add_child(_list)
	_card = K.P(t.sheet, K.VB(8, [head, _sc, _foot]), [16, 12, 16, 14])
	_card.name = "Card"
	_card.mouse_filter = Control.MOUSE_FILTER_STOP
	_w = K.pick_width(tree.root.get_visible_rect().size)
	_card.custom_minimum_size.x = _w
	add_child(_card)
	K.drag_keep(_card, head, "slots")
	_place.call_deferred()
	tree.process_frame.connect(_place, CONNECT_ONE_SHOT)

func _place() -> void:
	if is_instance_valid(_card) and is_inside_tree():
		_w = K.pick_width(get_viewport_rect().size)
		_card.custom_minimum_size.x = _w
		K.place_card(self, _card, _sc, _list, _w, "slots")

func _fill() -> void:
	for box in [_list, _foot]:
		for c in box.get_children():
			box.remove_child(c)
			c.queue_free()
	match _what:
		MAGIC:
			_fill_magic()
		WILD:
			_fill_wild()
		_:
			_fill_back()
	_place.call_deferred()
	if is_inside_tree() and not get_tree().process_frame.is_connected(_place):  # (wrapped words know their height a frame later)
		get_tree().process_frame.connect(_place, CONNECT_ONE_SHOT)

func _go(word: String, can: bool, r: Dictionary, no := "Cancel") -> Control:
	var f := _flow()
	if word != "":
		var go := _chip(word, can, func():
			if can:
				_finish(r), "Go")
		go.modulate.a = 1.0 if can else 0.5
		f.add_child(go)
	f.add_child(_chip(no, false, _finish.bind({"cancel": true}), "Cancel"))
	return f

# A button that can't be tapped now: greyed.
func _grey(text: String, nm: String) -> Control:
	var p := K.P({"fill": Color(t.bg.fill2, 0.6), "radius": 14, "border": Color(t.accent, 0.2), "bw": 1.0}, K.L(text, t.fb, 15, t.text2, HORIZONTAL_ALIGNMENT_CENTER), [13, 7, 13, 7])
	p.name = nm
	p.modulate.a = 0.6
	return p

# ---------- Arcane Recovery, Natural Recovery ----------

func _fill_back() -> void:
	var rec := SlotsBack.recovery(_ch, _what)
	if rec.is_empty():  # (the sheet changed under it)
		_list.add_child(_small("No spent slot to get back now."))
		_foot.add_child(_go("", false, {}, "Close"))
		return
	_tally.text = "%d of %d level%s picked" % [SlotsBack.levels(_picked), int(rec.most), "" if int(rec.most) == 1 else "s"]
	for s in rec.rows:
		_list.add_child(_slot_row(rec, s))
	_list.add_child(K.HB(12, [_legend(true, t.accent, "still yours"), _legend(true, t.success, "coming back"), _legend(false, t.text2, "spent")]))
	_list.add_child(_small(_said if _said != "" else "Tap a spent slot to get it back. As a short rest ends, once until a long rest.", t.accent if _said != "" else null))
	var n := SlotsBack.count(_picked)
	_foot.add_child(_go("Get %d slot%s back" % [n, "" if n == 1 else "s"] if n > 0 else "Pick a slot", n > 0, {"picked": _picked.duplicate()}, "Not now"))

func _legend(full: bool, col: Color, word: String) -> Control:
	return K.HB(5, [K.center_v(K.pips(1, 1 if full else 0, col, col, 5.0, "diamond", 1.0)), K.L(word, t.fb, 12, t.text2)])

func _slot_row(rec: Dictionary, s: Dictionary) -> Control:
	var lv := int(s.level)
	var left := int(s.max) - int(s.used)
	var got := int(_picked.get(lv, 0))
	var words := K.VB(0, [K.L("Level %d" % lv, t.fb, 16, t.text), K.L("%s of %d left" % [str(left) if left > 0 else "none", int(s.max)], t.fb, 12, t.text2)])
	var pips := K.HB(0)
	for i in int(s.max):
		var mine: bool = i < left
		var back: bool = not mine and i < left + got
		var dot := K.pips(1, 1 if mine or back else 0, t.accent if mine else t.success, t.text2, 10.0, "diamond", 1.0)
		dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var p := K.P({"fill": Color(t.success, 0.22 if back else 0.0), "radius": 12, "border": Color(t.success, 0.8 if back else 0.0), "bw": 1.0}, K.center_v(K.center(dot)), [0, 0, 0, 0])
		p.name = "Pip_%d_%d" % [lv, i]
		p.custom_minimum_size = Vector2(44 if int(s.max) <= 4 else 36, 44) * K.S
		if not mine:
			K.on_tap(p, _tap.bind(rec, lv, back))
			p.mouse_filter = Control.MOUSE_FILTER_STOP
		pips.add_child(p)
	return K.HB(6, [K.expand(K.center_v(words)), pips])

func _tap(rec: Dictionary, lv: int, back: bool) -> void:
	_said = ""
	if back:
		SlotsBack.take(_picked, lv)
	else:
		var p := SlotsBack.add(rec, _picked, lv)
		if p == _picked:
			_said = "%d level%s in all: no room for another." % [int(rec.most), "" if int(rec.most) == 1 else "s"]
		_picked = p
	_fill()

# ---------- Font of Magic ----------

func _fill_magic() -> void:
	var m := SlotsBack.magic(_ch)
	if m.is_empty():
		_list.add_child(_small("No sorcery points on this sheet."))
		_foot.add_child(_go("", false, {}, "Close"))
		return
	_tally.text = "%d of %d points" % [int(m.left), int(m.max)]
	var no := str(_ctx.get("no_bonus", ""))
	_list.add_child(_head("POINTS INTO A SLOT (A BONUS ACTION)"))
	var f := _flow()
	for x in m.make:
		var word := "Level %d · %d pts" % [int(x.level), int(x.cost)]  # (two in a row on a phone)
		if x.ok and no == "":
			f.add_child(_chip(word, int(_sel.get("make", 0)) == int(x.level), func():
				_sel = {"make": int(x.level)}
				_fill(), "Make_%d" % int(x.level)))
		else:
			f.add_child(_grey(word, "NoMake_%d" % int(x.level)))
	_list.add_child(f)
	if no != "":
		_list.add_child(_small(no, t.accent))
	_list.add_child(_head("A SLOT INTO POINTS (%s)" % ("FREE" if m.free else "A BONUS ACTION")))
	var g := _flow()
	for x in m.give:
		var word := "%s %d · +%d" % ["Pact level" if x.pact else "Level", int(x.level), int(x.gain) if int(x.gain) > 0 else int(x.level)]
		if int(x.gain) > 0 and (m.free or no == ""):
			g.add_child(_chip(word, str(_sel.get("give", "")) == str(x.key), func():
				_sel = {"give": str(x.key), "gain": int(x.gain)}
				_fill(), "Give_" + str(x.key).replace(":", "")))
		else:
			g.add_child(_grey(word, "NoGive_" + str(x.key).replace(":", "")))
	if m.give.is_empty():
		_list.add_child(_small("No slot left to trade."))
	else:
		_list.add_child(g)
	var note := "A slot made this way is gone after a long rest."
	if int(m.left) >= int(m.max):
		note += " Your points are full: a slot gives none."
	elif m.give.any(func(x): return int(x.gain) < int(x.level)):
		note += " You can't have more than %d points." % int(m.max)
	_list.add_child(_small(note))
	var word := "Pick one"
	var r := {}
	if _sel.has("make"):
		word = "Make a level %d slot" % int(_sel.make)
		r = {"make": int(_sel.make)}
	elif _sel.has("give"):
		word = "Get %d point%s" % [int(_sel.gain), "" if int(_sel.gain) == 1 else "s"]
		r = {"give": str(_sel.give)}
	_foot.add_child(_go(word, not r.is_empty(), r))

# ---------- Wild Resurgence, Nature Magician ----------

func _fill_wild() -> void:
	var w := SlotsBack.wild(_ch)
	if w.is_empty():
		_list.add_child(_small("No Wild Shape on this sheet to trade."))
		_foot.add_child(_go("", false, {}, "Close"))
		return
	_tally.text = "%d of %d left" % [int(w.left), int(w.max)]
	_list.add_child(_head("WILD RESURGENCE (NO ACTION)"))
	var f := _flow()
	f.add_child(_chip("A Wild Shape into a level 1 slot", true, _finish.bind({"wild": "slot"}), "WildSlot") if w.one else _grey("A Wild Shape into a level 1 slot", "NoWildSlot"))
	var no := str(_ctx.get("no_use", ""))
	var slot: Dictionary = w.slot
	var word := "A level %d slot into a Wild Shape" % int(slot.level) if not slot.is_empty() else "A slot into a Wild Shape"
	f.add_child(_chip(word, true, _finish.bind({"wild": "use"}), "WildUse") if not slot.is_empty() and no == "" else _grey(word, "NoWildUse"))
	_list.add_child(f)
	_list.add_child(_small("The first is once until a long rest. The second only when no Wild Shape is left%s." % (", once on each of your turns" if _ctx.get("fight", false) else "")))
	if no != "" and not slot.is_empty():
		_list.add_child(_small(no, t.accent))
	if w.has_mage:
		_list.add_child(_head("NATURE MAGICIAN (NO ACTION)"))
		var g := _flow()
		for n in w.mage:
			g.add_child(_chip("%d Wild Shape%s into a level %d slot" % [n, "" if n == 1 else "s", 2 * n], false, _finish.bind({"wild": "mage", "n": n}), "Mage_%d" % n))
		if (w.mage as Array).is_empty():
			g.add_child(_grey("Wild Shapes into one slot", "NoMage"))
		_list.add_child(g)
		_list.add_child(_small("Once until a long rest."))
	_foot.add_child(_go("", false, {}))
