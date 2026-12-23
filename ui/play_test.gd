# The play test's two windows (the user's pick, 2026-12-22: mockups/shots/app/girls-start-and-auto.jpg).
# Starting it, from ••• on the DM's map: the four, who plays by herself, the level, and Put them on this map.
# After a fight: how it went in short (rounds, who went down, what it took), then a rest, the same fight
# again, or on. The test itself is core/play_test.gd, its cards ui/girls_bar.gd.
extends Control

const K := preload("res://ui/kit.gd")
const PT := preload("res://core/play_test.gd")
const Bar := preload("res://ui/girls_bar.gd")
const Style := preload("res://core/party_style.gd")

static var _was := {"level": 5, "auto": {}, "foes_auto": true, "leader": Style.FIRST}  # as last time (this run of the app)

var t: Dictionary
var mv
var pt
var rep := {}  # the fight's report: this is that window
var _list: VBoxContainer
var _scroll: ScrollContainer
var _card: Control
var _title: Label
var _foot: HBoxContainer
var _why := ""

static func open(map) -> Control:
	var v := _new(map.get_tree(), map.t)
	v.mv = map
	map.get_tree().root.add_child(v)
	return v

static func report(tree: SceneTree, theme: Dictionary, play, r: Dictionary) -> Control:
	var v := _new(tree, theme)
	v.pt = play
	v.rep = r
	# Over the hits still counting down (ui/hit_card.gd's layer).
	var cl := CanvasLayer.new()
	cl.layer = 90
	tree.root.add_child(cl)
	cl.add_child(v)
	v.tree_exited.connect(cl.queue_free)
	return v

static func _new(tree: SceneTree, theme: Dictionary) -> Control:
	for old in tree.get_nodes_in_group("cc_play_test_window"):
		old.queue_free()
	var v = load("res://ui/play_test.gd").new()
	v.t = theme
	v.name = "PlayTestWindow"
	v.add_to_group("cc_play_test_window")
	return v

func _ready() -> void:
	K.full(self)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.03, 0.05, 0.5)
	K.full(dim)
	add_child(dim)
	K.on_tap(dim, close)
	load("res://ui/back_rule.gd").claim(self, close)
	_list = K.VB(8)
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	K.slim_scrollbar(_scroll, t)
	_scroll.add_child(_list)
	_title = K.L("Play test", t.fh, 21, t.accent, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})
	_foot = K.HB(8)
	_card = K.P({"fill": Color(t.sheet.fill, 0.98), "radius": 18, "border": t.accent, "bw": 1.5, "shadow": true}, K.VB(10, [_title, _scroll, _foot]), [20, 16, 20, 16])
	_card.mouse_filter = Control.MOUSE_FILTER_STOP
	var center := CenterContainer.new()
	K.full(center)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(_card)
	add_child(center)
	resized.connect(_fit)
	_list.minimum_size_changed.connect(func(): _measure.call_deferred())
	_fill()

func _fit() -> void:
	_card.custom_minimum_size.x = minf(get_viewport_rect().size.x - 24 * K.S, 480 * K.S)
	_measure.call_deferred()

func _measure() -> void:
	if is_inside_tree():
		_scroll.custom_minimum_size.y = minf(_list.get_combined_minimum_size().y, maxf(110 * K.S, get_viewport_rect().size.y - 160 * K.S))

func close() -> void:
	queue_free()

func _clear() -> void:
	for box in [_list, _foot]:
		for c in box.get_children():
			box.remove_child(c)
			c.queue_free()

func _fill() -> void:
	_clear()
	if rep.is_empty():
		_start()
	else:
		_after()
	_fit()

func _words(text: String, size := 12.5, col = null) -> Control:
	return K.L(text, t.fb, size, t.text2 if col == null else col, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})

func _box(nm: String, content: Control) -> Control:
	var p := K.P({"fill": Color(t.accent, 0.05), "radius": 10, "border": Color(t.accent, 0.25), "bw": 1.0}, content, [10, 7, 10, 7])
	p.name = nm
	return p

func _button(nm: String, text: String, fn: Callable, hot := false) -> Control:
	var p := K.P({"fill": t.accent if hot else Color(t.text2, 0.1), "radius": 12, "border": Color(t.accent, 0.5), "bw": 1.0},
		K.L(text, t.fb, 14.5, t.bg.fill2 if hot else t.text, HORIZONTAL_ALIGNMENT_CENTER), [14, 9, 14, 9])
	p.name = nm
	K.on_tap(p, fn)
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	return p

# ---------- starting it ----------

func _start() -> void:
	_list.add_child(_words("A party on this device: no other players needed. On Auto she plays herself; on Me you play her."))
	_list.add_child(K.L("WHO LEADS", t.fb, 11, t.accent))
	var who := K.HB(6)
	who.name = "Leaders"
	for g in PT.GIRLS:
		who.add_child(_leader(g, str(g.key) == str(_was.leader)))
	_list.add_child(who)
	var st := Style.of(str(_was.leader))
	var how := _words("%s %s" % [str(st.word) + ("" if str(st.word).ends_with("!") else "."), str(st.does)], 12.5, t.text)
	how.name = "LeadsHow"
	_list.add_child(how)
	_list.add_child(K.L("LEVEL", t.fb, 11, t.accent))
	var lv := K.HB(6)
	lv.name = "Levels"
	lv.add_child(_level("−", clampi(int(_was.level) - 1, 1, 20), false))
	for n in PT.LEVELS:
		lv.add_child(_level(str(n), n, n == int(_was.level)))
	if not int(_was.level) in PT.LEVELS:
		lv.add_child(_level(str(int(_was.level)), int(_was.level), true))
		lv.move_child(lv.get_child(-1), 1 + PT.LEVELS.filter(func(n): return n < int(_was.level)).size())
	lv.add_child(_level("+", clampi(int(_was.level) + 1, 1, 20), false))
	_list.add_child(lv)
	_list.add_child(K.L("WHO PLAYS THEM", t.fb, 11, t.accent))
	for g in PT.GIRLS:
		var k := str(g.key)
		var me: bool = not _was.auto.get(k, true)
		var sw := Bar.auto_me(t, me, func():
			_was.auto[k] = me
			_fill())
		sw.name = "AutoMe"
		_list.add_child(_box("Row_" + k, K.HB(10, [K.center_v(Bar.circle(t, g, 36)),
			K.expand(K.VB(0, [K.L("%s · %s" % [g.name, g["class"]], t.fb, 15, t.text), _words(PT.does(g, str(_was.leader)), 12)])), K.center_v(sw)])))
	var foes := Bar.auto_me(t, not _was.foes_auto, func():
		_was.foes_auto = not _was.foes_auto
		_fill())
	foes.name = "AutoMe"
	_list.add_child(_box("Row_foes", K.HB(10, [K.expand(K.VB(0, [K.L("The monsters", t.fb, 15, t.text),
		_words("Go for the nearest they can reach, and attack" if _was.foes_auto else "You play them from their cards, as in any fight", 12)])), K.center_v(foes)])))
	_list.add_child(_words("Made by the character maker, by this table's rules. No XP or loot for them. When the test ends they're gone, and this map's monsters, doors and explored squares are as they were."))
	if _why != "":
		var w := _words(_why, 13.5, t.danger)
		w.name = "Why"
		_list.add_child(w)
	_foot.add_child(K.expand(_button("Go", "Put them on this map", _go, true)))
	_foot.add_child(_button("NotNow", "Not now", close))

func _mid(c: Control) -> Control:
	var m := CenterContainer.new()
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m.add_child(c)
	return m

# One of the four as the leader: the whole party plays her way (core/party_style.gd).
func _leader(g: Dictionary, on: bool) -> Control:
	var k := str(g.key)
	var p := K.P({"fill": Color(t.accent, 0.22) if on else Color(t.text2, 0.1), "radius": 10, "border": t.accent if on else Color(t.accent, 0.25), "bw": 2.0 if on else 1.0},
		K.VB(3, [_mid(Bar.circle(t, g, 30)), K.L(str(g.name), t.fb, 13, t.text if on else t.text2, HORIZONTAL_ALIGNMENT_CENTER)]), [4, 7, 4, 6])
	p.name = "Lead_" + k
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	K.on_tap(p, func():
		_was.leader = k
		_fill())
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	return p

func _level(text: String, to: int, on: bool) -> Control:
	var p := K.P({"fill": t.accent if on else Color(t.text2, 0.1), "radius": 10, "border": Color(t.accent, 0.4), "bw": 1.0},
		K.L(text, t.fb, 15, t.bg.fill2 if on else t.text, HORIZONTAL_ALIGNMENT_CENTER), [4, 7, 4, 7])
	p.name = "Lv_" + {"−": "less", "+": "more"}.get(text, text)
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	K.on_tap(p, func():
		_was.level = to
		_fill())
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	return p

func _go() -> void:
	var got: Dictionary = PT.start(mv, {"level": int(_was.level), "auto": _was.auto.duplicate(), "foes_auto": _was.foes_auto, "leader": str(_was.leader)})
	if got.has("why"):
		_why = str(got.why)
		_fill()
		return
	mv._rebuild_bar()
	close()

# ---------- how a fight went ----------

static func headline(r: Dictionary) -> String:
	var n := int(r.rounds)
	var rounds := "%d round%s" % [n, "" if n == 1 else "s"]
	if int(r.left) == 0:
		return "The party won in " + rounds
	if r.girls.all(func(g): return str(g.state) != ""):
		return "The party lost in " + rounds
	return "Stopped after " + rounds

func _after() -> void:
	_title.text = headline(rep)
	var down: int = rep.girls.filter(func(g): return int(g.down) > 0).size()
	var line := "Level %d, %s rules, %s leading (%s), against %s." % [int(rep.level), str(rep.year), str(PT.girl(str(rep.leader)).name), str(Style.of(str(rep.leader)).word), foes(rep.foe_names)]
	if int(rep.left) > 0:
		line += " %d of %d still up." % [int(rep.left), int(rep.foes)]
	line += " " + ("Nobody went down." if down == 0 else ("%d of 4 went down." % down))
	_list.add_child(_words(line, 13.5, t.text))
	for g in rep.girls:
		var share := float(g.hp) / maxf(1.0, float(g.max))
		var state: String = {"": "", "down": "down", "stable": "down, stable", "dead": "dead"}.get(str(g.state), str(g.state))
		var said := []
		if int(g.down) > 0:
			said.append("Went down in round %d" % int(g.down) + ("" if state != "" else ", back up"))
		said.append("Used " + ", ".join(g.spent) if g.spent.size() else "Used no slots or uses")
		var hp := K.L("%d / %d" % [int(g.hp), int(g.max)] + (" · " + state if state != "" else ""), t.fn, 13.5, t.text if share > Bar.LOW else t.danger)
		_list.add_child(_box("Row_" + str(g.key), K.HB(10, [K.center_v(Bar.circle(t, PT.girl(str(g.key)), 34)),
			K.expand(K.VB(3, [K.HB(8, [K.expand(K.L(str(g.name), t.fb, 15, t.text)), hp]),
				K.bar(share, Color(t.text2, 0.25), t.success if share > Bar.LOW else t.danger, 6),
				_words(". ".join(said) + ". " + left(g), 12)]))])))
	if pt != null and is_instance_valid(pt) and pt.can_again():
		_foot.add_child(_button("Again", "Same fight again", func():
			close()
			pt.again()))
	_foot.add_child(_button("Rest", "Long rest", func():
		if is_instance_valid(pt):
			pt.rest(true)
			pt.note = "Everyone's rested: hit points, spell slots and uses are back."
			pt.changed.emit()
		close()))
	_foot.add_child(K.expand(_button("Close", "Go on", close, true)))

# "Left: 2 of 4 level 1 slots, Action Surge 0 of 1".
static func left(g: Dictionary) -> String:
	var out := []
	for x in g.left:
		var nm := "level %d" % int(x.level) if str(x.k) == "slot" else str(x.name)
		out.append("%s %d of %d" % [nm, int(x.left), int(x.max)])
	return "Left: " + ", ".join(out) + "." if out.size() else ""

# "3 goblins and an ogre" as names: "Goblin ×3, Ogre".
static func foes(names: Array) -> String:
	var n := {}
	for x in names:
		var re := RegEx.create_from_string("\\s+\\d+$")
		var nm := re.sub(str(x), "")
		n[nm] = int(n.get(nm, 0)) + 1
	return ", ".join(n.keys().map(func(k): return str(k) if n[k] == 1 else "%s ×%d" % [k, n[k]]))
