# Lay on Hands' window (core/lay_hands.gd has the rules): who you touch, how many hit points out of
# the pool, and what it ends for 5 points each. Opened by ui/turn_ui.gd lay_hands, from the turn's lists
# and from the sheet, in a fight or not.
#   var r: Dictionary = await load("res://ui/lay_hands.gd").ask(get_tree(), t, ch)
#   r = {to: a target (core/heal_to.gd targets), n: hit points, cure: ["Poisoned"]} | {cancel: true}
extends Control

const K := preload("res://ui/kit.gd")
const Themes := preload("res://ui/themes.gd")
const LayHands := preload("res://core/lay_hands.gd")
const HealTo := preload("res://core/heal_to.gd")
const Play := preload("res://core/play.gd")
const Fight := preload("res://core/fight.gd")

signal done(r: Dictionary)

var t: Dictionary
var _ch: Dictionary
var _net = null
var _targets := []
var _to := 0  # which of them
var _n := 0
var _cure := []
var _sent := false
var _card: Control
var _list: VBoxContainer
var _foot: VBoxContainer  # the buttons, under the list: in sight on a phone held sideways too
var _sc: ScrollContainer
var _w := 0.0
var _quit_back := true

# The phone's Back is "not now", not closing the app; a map under it stays.
func _enter_tree() -> void:
	add_to_group("cc_modal")
	_quit_back = get_tree().quit_on_go_back
	get_tree().quit_on_go_back = false

func _exit_tree() -> void:
	get_tree().quit_on_go_back = _quit_back

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and load("res://ui/back_rule.gd").once(self):  # Android 16 sends it twice
		_finish({"cancel": true})

func _unhandled_input(ev: InputEvent) -> void:
	if ev is InputEventKey and ev.pressed and ev.keycode == KEY_ESCAPE:
		_finish({"cancel": true})

static func ask(tree: SceneTree, theme: Dictionary, ch: Dictionary) -> Dictionary:
	var p = load("res://ui/lay_hands.gd").new()
	p.name = "LayHands"
	p.setup(tree, theme, ch)
	tree.root.add_child(p)
	var r: Dictionary = await p.done
	return r

func _finish(r: Dictionary) -> void:
	if _sent:
		return
	_sent = true
	done.emit(r)
	queue_free()

func setup(tree: SceneTree, theme: Dictionary, ch: Dictionary) -> void:
	t = theme if not theme.is_empty() else Themes.get_theme("obsidian")
	_ch = ch
	_net = load("res://core/table_net.gd").at(tree)
	_targets = HealTo.targets(_net, ch, LayHands.REACH)
	_targets.append({"kind": "other", "id": "", "name": "Someone else", "ft": -1, "away": false, "tk": {}})
	_start()
	K.full(self)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.03, 0.05, 0.45)
	K.full(dim)
	add_child(dim)
	K.on_tap(dim, _finish.bind({"cancel": true}))
	var head := K.VB(4, [K.grip(t), K.HB(8, [K.expand(K.L("Lay on Hands", t.fh, 20, t.accent)),
		K.center_v(K.L("%d of %d left" % [LayHands.left(ch), int(LayHands.pool(ch).get("max", 0))], t.fn, 13, t.text2))])])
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
	K.drag_keep(_card, head, "hands")
	_place.call_deferred()
	tree.process_frame.connect(_place, CONNECT_ONE_SHOT)

func _place() -> void:
	if is_instance_valid(_card) and is_inside_tree():
		_w = K.pick_width(get_viewport_rect().size)
		_card.custom_minimum_size.x = _w
		K.place_card(self, _card, _sc, _list, _w, "hands")

func _tg() -> Dictionary:
	return _targets[_to]

# What to start on for the one picked: you, what you're missing; anyone else, 5 (their hit points
# are on their own screen); never more than is left.
func _start() -> void:
	_n = mini(_missing() if str(_tg().kind) == "me" else 5, LayHands.left(_ch))
	_cure = []

func _missing() -> int:
	return maxi(0, int(_targets[0].hp_max) - int(_targets[0].hp))

# The conditions the one picked is known to have; null when this screen can't know.
func _known():
	var tg := _tg()
	if str(tg.kind) == "me":
		return Play.conditions(_ch)
	if _net != null and _net.in_fight():
		for e in _net.fight.get("list", []):
			if (str(tg.kind) == "player" and str(e.get("dev", "")) == str(tg.id)) or (str(tg.kind) == "token" and str(e.get("id", "")) == str(tg.id)):
				return (e.get("conds", []) as Array).map(func(c): return str(c.get("n", "")))
	return null

# What's offered to end: Poisoned (and 2014's disease) always, the rest when they have it, or when
# this screen can't tell.
func _offers() -> Array:
	var k = _known()
	return LayHands.cures(_ch).filter(func(c): return c in ["Poisoned", LayHands.DISEASE] or k == null or c in k)

func _fill() -> void:
	for box in [_list, _foot]:
		for c in box.get_children():
			box.remove_child(c)
			c.queue_free()
	var left := LayHands.left(_ch)
	_list.add_child(_head("WHO YOU TOUCH"))
	var who := _flow()
	var far := false
	for i in _targets.size():
		var tg: Dictionary = _targets[i]
		var ft := int(tg.get("ft", -1))
		var label := str(tg.name)
		if str(tg.kind) == "me":
			label = "You %d/%d" % [int(tg.hp), int(tg.hp_max)]
		elif str(tg.get("state", "")) == "dead":
			label += " (dead)"
		elif str(tg.get("state", "")) in ["down", "stable"]:
			label += " (at 0 HP)"
		elif tg.get("away", false):
			label += " (away)"
		if ft > LayHands.REACH:
			label += " · %d ft" % ft
		var c := _chip(label, i == _to, func():
			_to = i
			_start()
			_fill(), "Who_%d" % i)
		if ft > LayHands.REACH or str(tg.get("state", "")) == "dead":
			c.modulate.a = 0.5  # out of reach: still yours to pick (the app counts, it never stops anyone)
			far = far or ft > LayHands.REACH
		who.add_child(c)
	_list.add_child(who)
	if far:
		_list.add_child(_small("Greyed: farther than a touch (5 ft) on the map."))
	var why := LayHands.why_not(_ch, _tg())
	if why != "":
		_list.add_child(_small(why, t.accent))
		_foot.add_child(_buttons(false, ""))
		_place.call_deferred()
		return
	_list.add_child(_head("HIT POINTS"))
	var num := K.L(str(_n), t.fn, 26, t.text, HORIZONTAL_ALIGNMENT_CENTER)
	num.name = "Points"
	num.custom_minimum_size.x = 52 * K.S
	_list.add_child(K.HB(8, [_step(-5), _step(-1), K.center_v(num), _step(1), _step(5)]))
	var most := maxi(0, left - LayHands.cost(0, _cure))
	var quick := _flow()
	if str(_tg().kind) == "me" and _missing() > 0:
		quick.add_child(_chip("To full: %d" % mini(_missing(), most), _n == mini(_missing(), most), _set_n.bind(_missing()), "ToFull"))
	quick.add_child(_chip("All: %d" % most, _n == most and most > 0, _set_n.bind(most), "All"))
	quick.add_child(_chip("None", _n == 0, _set_n.bind(0), "None"))
	_list.add_child(quick)
	_list.add_child(_head("ALSO END (5 POINTS EACH)"))
	var ends := _flow()
	for c in _offers():
		ends.add_child(_chip(str(c).capitalize() if c == LayHands.DISEASE else str(c), c in _cure, _toggle.bind(c), "End_" + str(c).replace(" ", "_")))
	_list.add_child(ends)
	var takes := LayHands.cost(_n, _cure)
	var line := "Pick hit points, or something to end." if takes == 0 else "Takes %d point%s: %d left after." % [takes, "" if takes == 1 else "s", left - takes]
	if str(_tg().kind) == "me" and _n > _missing():
		line += " You're only missing %d." % _missing()
	_list.add_child(_small(line))
	_foot.add_child(_buttons(takes > 0, _go_word()))
	_place.call_deferred()

func _go_word() -> String:
	var ends := LayHands.words(_cure)
	if _n <= 0:
		return ends.left(1).to_upper() + ends.substr(1).replace("nds ", "nd ").replace("ures ", "ure ") if ends != "" else "Heal"
	return "Heal %d" % _n + ((", " + ends.replace("ends ", "end ").replace("cures ", "cure ")) if ends != "" else "")

func _buttons(can: bool, word: String) -> Control:
	var f := _flow()
	if word != "":
		var go := _chip(word, can, func():
			if can:
				_finish({"to": _tg(), "n": _n, "cure": _cure.duplicate()}), "Go")
		go.modulate.a = 1.0 if can else 0.5
		f.add_child(go)
	f.add_child(_chip("Cancel", false, _finish.bind({"cancel": true}), "Cancel"))
	return f

func _set_n(n: int) -> void:
	_n = clampi(n, 0, maxi(0, LayHands.left(_ch) - LayHands.cost(0, _cure)))
	_fill()

# A thing to end, on or off. Its 5 points come out of the hit points when the pool can't cover both.
func _toggle(c: String) -> void:
	if c in _cure:
		_cure.erase(c)
	elif LayHands.cost(0, _cure) + LayHands.COST <= LayHands.left(_ch):
		_cure.append(c)
	_set_n(_n)

func _step(d: int) -> Control:
	var c := _chip(("+%d" % d) if d > 0 else ("−%d" % -d), false, func(): _set_n(_n + d), ("Up%d" % d) if d > 0 else ("Down%d" % -d))
	c.custom_minimum_size = Vector2(44, 40) * K.S
	return K.center_v(c)

func _flow() -> HFlowContainer:
	var f := HFlowContainer.new()
	f.add_theme_constant_override("h_separation", int(7 * K.S))
	f.add_theme_constant_override("v_separation", int(7 * K.S))
	return f

func _head(s: String) -> Control:
	return K.L(s, t.fb, 11, t.text2)

func _small(s: String, col = null) -> Control:
	return K.L(s, t.fb, 13, t.text2 if col == null else col, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})

func _chip(text: String, on: bool, fn: Callable, nm: String) -> Control:
	var p := K.P({"fill": Color(t.accent, 0.92) if on else Color(t.bg.fill2, 0.95), "radius": 14, "border": Color(t.accent, 0.9 if on else 0.4), "bw": 1.0},
		K.L(text, t.fb, 15, t.bg.fill2 if on else t.text, HORIZONTAL_ALIGNMENT_CENTER), [13, 7, 13, 7])
	p.name = nm
	K.on_tap(p, fn)
	p.mouse_filter = Control.MOUSE_FILTER_STOP  # after on_tap
	return p
