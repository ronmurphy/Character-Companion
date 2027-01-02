# Wild Shape (the user, 2026-12-09: "one player is a druid and always uses the shape shift just for
# the animal temp HP boost, so that has to be in the code"; the picture in mockups/shots/app/
# batch-hp-options.png): the free rules' beasts the druid may become, the most hit points first,
# each with its picture. Become one: a Wild Shape use, its temporary HP (core/play.gd take_shape:
# 2014 the beast's own hit points, 2024 the druid's level, three times it for the Moon) and its
# picture on your token (ui/map_view.gd _token_pic). Leave the shape puts you back.
# 2024: the druid's known forms (4, 6 or 8: core/play.gd forms_known) are picked here too, "Pick your forms", and from
# then on only those show. Not picked: every beast allowed, as before.
#   WildShape.open(tree, theme, ch, func(r): ..., may)   r = {did: "shape" | "leave" | "forms" (picked) | "", name}
#   may (optional): may(what) for "shape" or "leave", false to stop it (the turn lock, which says why:
#   ui/turn_ui.gd _wild_shape; leaving is a bonus action, Duet's SRD gaps #27); the card closes.
extends Control

const K := preload("res://ui/kit.gd")
const HoldTurn := preload("res://ui/hold_turn.gd")
const Edition := preload("res://core/edition.gd")
const Play := preload("res://core/play.gd")
const U := preload("res://core/util.gd")
const MapView := preload("res://ui/map_view.gd")

var t: Dictionary
var ch: Dictionary
var _cb: Callable
var _may: Callable  # may(what) -> bool: the turn's say before a shape is taken or left (none: free)
var _pick := {}  # the beast tapped: {key, name, cr, hp}
var _tiles: GridContainer
var _gives: Control
var _go: Control
var _go_l: Label
var _sent := false
var _q := ""  # the search box's words: only beasts whose name has them
var _none: Label
var _all := false  # all the beasts, not only the top 6 (the user, 2026-12-09: "a search box, and the top 6")
var _more: Control  # "All 31 beasts"
var _sc: ScrollContainer
var _water := false  # the Water chip: beasts that swim faster than they walk (the Land chip: the rest)
var _wheres: HBoxContainer
var _split := false  # both kinds among the beasts: the chips show
var _picking := false  # the known forms are being picked: a tap takes one or leaves it
var _find: LineEdit
var _forms: VBoxContainer  # the known forms' line, with its button
const TOP := 6
var _quit_back := true

static func open(tree: SceneTree, theme: Dictionary, character: Dictionary, done: Callable, may := Callable()) -> Control:
	var old := tree.root.get_node_or_null("WildShape")
	if old != null:
		old.name = "WildShapeGone"
		old.queue_free()
	var p = load("res://ui/wild_shape.gd").new()
	p.t = theme
	p.ch = character
	p._cb = done
	p._may = may
	p.name = "WildShape"
	tree.root.add_child(p)
	return p

func _enter_tree() -> void:
	add_to_group("cc_modal")
	HoldTurn.by(self)  # its answer goes back to the sheet: a turned phone waits for it
	_quit_back = get_tree().quit_on_go_back
	get_tree().quit_on_go_back = false

func _exit_tree() -> void:
	get_tree().quit_on_go_back = _quit_back

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and load("res://ui/back_rule.gd").once(self):  # Android 16 sends it twice
		_finish({"did": ""})

static func cr_text(cr: float) -> String:
	return {0.125: "1/8", 0.25: "1/4", 0.5: "1/2"}.get(cr, str(int(cr)))

func _ready() -> void:
	K.full(self)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.03, 0.05, 0.55)
	K.full(dim)
	add_child(dim)
	K.on_tap(dim, _finish.bind({"did": ""}))
	var v := K.VB(10)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_top = v
	var head := K.HB(8, [K.expand(K.L("Wild Shape", t.fh, 21, t.accent))])
	var wk := Play.wild_key(ch)
	for tr in Play.trackers(ch):
		if str(tr.key) == wk:
			var left := int(tr.max) - int(tr.used)
			head.add_child(K.center_v(K.L("%d use%s left" % [left, "" if left == 1 else "s"], t.fb, 13, t.text2 if left > 0 else t.danger)))
	v.add_child(head)
	var lim := Play.wild_limits(ch)
	var r24 := Edition.is_2024(ch)
	var bits := ["Druid %d" % Play.druid_level(ch)]
	if Play.moon_druid(ch):
		bits.append("Circle of the Moon")
	bits.append("up to CR %s" % cr_text(float(lim.cr)))
	if lim.no_fly:
		bits.append("no flying" + (" or swimming" if lim.no_swim else ""))
	bits.append("2024 rules" if r24 else "2014 rules")
	v.add_child(K.L(" · ".join(bits), t.fb, 13, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	var sh := Play.shape(ch)
	if not sh.is_empty():
		var leave := K.P({"fill": Color(t.accent, 0.12), "radius": 12, "border": Color(t.accent, 0.5), "bw": 1.0},
			K.HB(8, [K.expand(K.L("You're a %s now" % str(sh.name), t.fb, 15, t.text)),
				K.center_v(_btn("Leave the shape", false, _leave, "LeaveShape"))]), [12, 8, 12, 8])
		v.add_child(leave)
	_forms = K.VB(6)
	_forms.visible = Play.forms_known(ch) > 0
	v.add_child(_forms)
	var beasts := Play.wild_beasts(ch)
	# A search box when the list is long (a Moon druid at level 6 has some 30 beasts, three a row).
	if beasts.size() > 9:
		var find := LineEdit.new()
		_find = find
		find.name = "FindBeast"
		find.placeholder_text = "Find a beast: wolf, bear, ape…"
		find.clear_button_enabled = true
		K.field(find, t, 15)
		find.text_changed.connect(func(x: String):
			_q = x.strip_edges().to_lower()
			_redraw_tiles())
		v.add_child(find)
	# Land / Water (the user, 2026-12-09: sea beasts topped the list, no use on land). The search
	# looks through both.
	_wheres = K.HB(6)
	v.add_child(_wheres)
	_kinds()  # (shown only when there are both)
	_none = K.L("No beast by that name you can become.", t.fb, 13, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})
	_none.visible = false
	v.add_child(_none)
	_tiles = GridContainer.new()
	_tiles.columns = 3
	_tiles.add_theme_constant_override("h_separation", int(8 * K.S))
	_tiles.add_theme_constant_override("v_separation", int(8 * K.S))
	if beasts.is_empty():
		v.add_child(K.L("No beasts yet: Wild Shape starts at druid level 2.", t.fb, 14, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	for b in _shown():
		_tiles.add_child(_tile(b))
	_sc = ScrollContainer.new()
	_sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	K.slim_scrollbar(_sc, t)
	_tiles.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sc.add_child(_tiles)
	_more = _btn("All %d beasts" % beasts.size(), false, func():
		_all = true
		_redraw_tiles(), "AllBeasts")
	_gives = K.VB(2)
	_go_l = K.L("Pick a beast", t.fb, 17, t.bg.fill2, HORIZONTAL_ALIGNMENT_CENTER)
	_go = K.P({"fill": t.accent, "radius": 24}, _go_l, [16, 12, 16, 12])
	_go.name = "BecomeBeast"
	_go.mouse_filter = Control.MOUSE_FILTER_STOP
	K.on_tap(_go, func():
		if _picking:
			_pick_forms(false)
		else:
			_become())
	_foot = K.VB(10, [_gives, _go, K.HB(8, [K.expand(K.gap(0)), _btn("Close", false, _finish.bind({"did": ""}), "CloseShape")])])
	_top_sc = ScrollContainer.new()
	_top_sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	K.slim_scrollbar(_top_sc, t)
	_top_sc.add_child(_top)
	_side = K.VB(10, [_top_sc])
	_side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list = K.VB(10, [_sc, K.HB(0, [_more, K.expand(K.gap(0))])])
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_parts = BoxContainer.new()
	_parts.vertical = true
	_parts.add_child(_side)
	_parts.add_child(_list)
	_parts.add_child(_foot)
	var card := K.P({"fill": Color(t.sheet.fill, 0.98), "radius": 18, "border": t.accent, "bw": 1.5, "shadow": true}, _parts, [18, 14, 18, 14])
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	_card = card
	var center := CenterContainer.new()
	K.full_room(center)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(card)
	add_child(center)
	resized.connect(_shape)
	_top.minimum_size_changed.connect(_shape)
	_shape()
	_fit()  # (again: the tiles' height is right only once they're on the screen; the second row was cut off)
	_show()

func _btn(text: String, main: bool, fn: Callable, nm := "") -> Control:
	var p := K.P({"fill": Color(t.accent, 0.9) if main else Color(t.text, 0.06), "radius": 14, "border": Color(t.accent, 0.55), "bw": 1.0},
		K.L(text, t.fb, 14, t.bg.fill2 if main else t.text, HORIZONTAL_ALIGNMENT_CENTER), [12, 6, 12, 6])
	if nm != "":
		p.name = nm
	K.on_tap(p, fn)
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	return p

func _tile(b: Dictionary) -> Control:
	var tex: Texture2D = MapView.monster_pic(str(b.key))
	var pic: Control = K.framed(tex, 64, "circle", t) if tex != null else K.portrait(str(b.name), 64, t, null, "")
	var mid := CenterContainer.new()
	mid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mid.add_child(pic)
	var v := K.VB(2, [mid,
		K.L(str(b.name), t.fb, 13, t.text, HORIZONTAL_ALIGNMENT_CENTER, {"clip": true}),
		K.L("CR %s · %d HP" % [cr_text(float(b.cr)), int(b.hp)], t.fb, 11, t.text2, HORIZONTAL_ALIGNMENT_CENTER)])
	var on: bool = b.key in U.ag(U.dg(ch, "state"), "forms") if _picking else str(_pick.get("key", "")) == str(b.key)
	var p := K.P({"fill": Color(t.accent, 0.14) if on else Color(t.text, 0.04), "radius": 12, "border": Color(t.accent, 0.9) if on else Color(t.text, 0.12), "bw": 2.0 if on else 1.0},
		v, [6, 8, 6, 8])
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p.name = "Beast_" + str(b.key).validate_node_name()
	K.on_tap(p, func():
		if _picking:
			_full = not Play.set_form(ch, str(b.key), not on)
			_formed = _formed or not _full
		else:
			_pick = b
		_redraw_tiles())
	return p

# ---------- 2024's known forms ----------

var _parts: BoxContainer  # the window's parts: its top, the beasts, its foot (_shape)
var _card: Control
var _side: VBoxContainer
var _list: VBoxContainer
var _top: VBoxContainer
var _top_sc: ScrollContainer
var _foot: VBoxContainer
var _full := false  # one more was tapped with all of them known
var _formed := false  # the known forms changed

# The beasts to choose from: the known forms once they're picked, else every one the druid may take.
func _beasts() -> Array:
	var mine := [] if _picking else Play.forms(ch)
	return mine if mine.size() else Play.wild_beasts(ch)

func _kinds() -> void:
	var l := _beasts()
	_split = (_picking or Play.forms(ch).is_empty()) and l.any(func(b): return b.water) and l.any(func(b): return not b.water)
	_wheres.visible = _split
	if _find != null:
		_find.visible = l.size() > 9
	if not _split:
		_water = false

func _pick_forms(on: bool) -> void:
	_picking = on
	_all = on
	_full = false
	_q = ""
	if _find != null:
		_find.text = ""
	if not _beasts().any(func(b): return str(b.key) == str(_pick.get("key", ""))):
		_pick = {}
	_kinds()
	_redraw_tiles()

func _form_line() -> void:
	for c in _forms.get_children():
		c.name = "Gone%d" % c.get_instance_id()
		c.queue_free()
	var most := Play.forms_known(ch)
	var n := Play.forms(ch).size()
	if most == 0:
		return
	var said := "You know %d forms. Pick them, and only those show here." % most
	if _picking:
		said = "Your forms: %d of %d. Tap a beast to take it or leave it." % [n, most]
	elif n >= most:
		said = "Your %d forms. After a long rest you can change one." % most
	elif n > 0:
		said = "%d of your %d forms: %d more to pick." % [n, most, most - n]
	var row := K.HB(8, [K.expand(K.center_v(K.L(said, t.fb, 13, t.accent if _picking else t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})))])
	if not _picking:
		row.add_child(K.center_v(_btn("Change" if n >= most else "Pick", n == 0, _pick_forms.bind(true), "PickForms")))
	_forms.add_child(row)
	if _picking and n == 0:
		_forms.add_child(K.HB(0, [_btn("Rat, Riding Horse, Spider, Wolf", false, func():
			_formed = true
			for k in Play.FORMS_GOOD:
				Play.set_form(ch, k, true)
			_redraw_tiles(), "GoodForms"), K.expand(K.gap(0))]))
	if _full:
		_forms.add_child(K.L("You know %d already: tap one of yours to leave it first." % most, t.fb, 13, t.danger, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))

# The beasts shown, the most hit points first: the top 6 until "All N beasts", or what the search
# box finds among all of them.
func _shown() -> Array:
	var all := _beasts()
	if _q != "":
		return all.filter(func(b): return str(b.name).to_lower().contains(_q))
	var here := _group()
	if _picking:  # the ones they know first
		var mine := U.ag(U.dg(ch, "state"), "forms")
		return here.filter(func(b): return b.key in mine) + here.filter(func(b): return not b.key in mine)
	return here if _all or Play.forms(ch).size() else here.slice(0, TOP)

# The beasts under the Land or Water chip (all of them when there's only one kind).
func _group() -> Array:
	var all := _beasts()
	if not _split:
		return all
	return all.filter(func(b): return bool(b.water) == _water)

func _chips() -> void:
	for c in _wheres.get_children():
		c.name = "Gone%d" % c.get_instance_id()
		c.queue_free()
	for w in [[false, "Land"], [true, "Water"]]:
		var water: bool = w[0]
		var n := _beasts().filter(func(b): return bool(b.water) == water).size()
		_wheres.add_child(_btn("%s · %d" % [w[1], n], water == _water and _q == "", func():
			_water = water
			_all = false
			_redraw_tiles(), "Where_" + str(w[1])))

# Low and wide (a phone on its side): the beasts beside the rest, each half scrolling by itself, Become always in sight.
# One over the other is taller than that screen: the title and Close were cut off.
func _shape() -> void:
	var room := K.room(self)
	var low := room.x >= 640 * K.S and room.y < 500 * K.S
	_card.custom_minimum_size = Vector2(minf(room.x - 20 * K.S, (820 if low else 480) * K.S), room.y - 16 * K.S if low else 0.0)
	if low != (_foot.get_parent() == _side):
		_foot.get_parent().remove_child(_foot)
		(_side if low else _parts).add_child(_foot)
		_parts.vertical = not low
		_parts.add_theme_constant_override("separation", int((18 if low else 10) * K.S))
		for c in [_top_sc, _sc]:
			c.size_flags_vertical = Control.SIZE_EXPAND_FILL if low else Control.SIZE_FILL
		_fit.call_deferred()
	_top_sc.custom_minimum_size.y = 0.0 if low else _top.get_combined_minimum_size().y

# The list as tall as its rows, up to three rows (then it scrolls); "All N beasts" while some are hidden.
func _fit() -> void:
	var cap := minf(get_viewport_rect().size.y * 0.45, 3 * 128 * K.S)
	# Worked out from the new tiles (the old ones are still children until they're freed).
	var fresh := _tiles.get_children().filter(func(c): return not c.is_queued_for_deletion())
	var rows := ceili(fresh.size() / 3.0)
	var tile_h: float = (fresh[0] as Control).get_combined_minimum_size().y if fresh.size() else 0.0
	_sc.custom_minimum_size.y = 0.0 if not _parts.vertical else minf(rows * tile_h + maxi(0, rows - 1) * 8 * K.S, cap)
	_more.visible = not _all and _q == "" and _group().size() > _shown().size()
	_form_line()
	var ml: Label = _more.find_children("*", "Label", true, false)[0]
	ml.text = ("All %d %s beasts" % [_group().size(), "water" if _water else "land"]) if _split else "All %d beasts" % _group().size()
	_chips()

func _redraw_tiles() -> void:
	var shown := _shown()
	for c in _tiles.get_children():
		c.name = "Gone%d" % c.get_instance_id()
		c.queue_free()
	for b in shown:
		_tiles.add_child(_tile(b))
	_none.visible = shown.is_empty() and _q != ""
	_fit()
	_show()

# What the picked beast gives, and the button.
func _show() -> void:
	for c in _gives.get_children():
		c.queue_free()
	if _picking:
		_go_l.text = "Done"
		_go.modulate.a = 1.0
		return
	if _pick.is_empty():
		_go_l.text = "Pick a beast"
		_go.modulate.a = 0.45
		return
	var n := Play.wild_temp(ch, int(_pick.hp))
	var r24 := Edition.is_2024(ch)
	var why := ("%s × druid level (Circle of the Moon)" % "3" if Play.moon_druid(ch) else "your druid level") if r24 \
		else "the %s's own hit points: damage takes them first, what's left over carries on to yours" % str(_pick.name)
	var have := int(load("res://core/engine.gd").compute(ch).hitPoints.temp)
	var line := K.L("+%d temp HP" % n, t.fn, 26, Color("#6ea0dc"))
	_gives.add_child(line)
	_gives.add_child(K.L(why + ((". You have %d: the higher stays" % have) if have >= n else ""), t.fb, 12, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	_go_l.text = "Become a %s" % str(_pick.name)
	var none := _none_left()
	if none != "":
		_gives.add_child(K.L(none, t.fb, 13, t.danger, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	_go.modulate.a = 0.45 if none != "" else 1.0

# No Wild Shape use left (core/play.gd wild_left; Duet's SRD gaps, 2026-12-20, #10: Become took the
# shape anyway): Become stays dim and says so, in the turn's Bonus list's words. "" when there's one.
func _none_left() -> String:
	if Play.wild_left(ch) != 0:
		return ""
	var reset := ""
	for tr in Play.trackers(ch):
		if str(tr.key) == Play.wild_key(ch):
			reset = str(tr.get("reset", ""))
	return "None left: %s them back." % {"short": "a short or long rest brings", "long": "a long rest brings"}.get(reset, "a rest brings")

func _become() -> void:
	# None left: in a fight it's refused, the old shape staying; outside one Become is dim but works
	# (MUST_KNOW §3: outside a fight the app counts and never stops anyone).
	var fighting: bool = _in_fight()
	if _pick.is_empty() or _sent or (_none_left() != "" and fighting):
		return
	if _may.is_valid() and not _may.call("shape"):
		_finish({"did": ""})
		return
	if not Play.shape(ch).is_empty():
		Play.leave_shape(ch)  # one shape at a time: the old one's HP go (2014) before the new one's
	Play.take_shape(ch, str(_pick.key), str(_pick.name), int(_pick.hp), fighting)
	_finish({"did": "shape", "name": str(_pick.name)})

func _in_fight() -> bool:
	var net = get_tree().root.get_node_or_null("TableNet") if is_inside_tree() else null
	return net != null and net.has_method("in_fight") and net.in_fight()

func _leave() -> void:
	if _may.is_valid() and not _may.call("leave"):
		_finish({"did": ""})
		return
	var name := str(Play.shape(ch).get("name", ""))
	Play.leave_shape(ch)
	_finish({"did": "leave", "name": name})

func _finish(r: Dictionary) -> void:
	if _sent:
		return
	_sent = true
	if _formed and str(r.get("did", "")) == "":
		r = {"did": "forms"}  # the known forms changed: whoever opened it saves the character
	name = "WildShapeGone"
	queue_free()
	_cb.call(r)
