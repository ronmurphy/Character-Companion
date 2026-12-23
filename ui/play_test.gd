# The play test's two windows (the user's pick, 2026-12-22: mockups/shots/app/girls-start-and-auto.jpg).
# Starting it, from ••• on the DM's map: the four, who plays by herself, the level, and Put them on this map.
# After a fight: how it went in short (rounds, who went down, what it took), then a rest, the same fight
# again, or on. Explore (the strip): who leads and the objective, and at the end what the run was like, for
# whoever made the level. The test itself is core/play_test.gd, its cards ui/girls_bar.gd, the exploring
# core/adventure.gd.
extends Control

const K := preload("res://ui/kit.gd")
const PT := preload("res://core/play_test.gd")
const Bar := preload("res://ui/girls_bar.gd")
const Style := preload("res://core/party_style.gd")
const Adventure := preload("res://core/adventure.gd")

static var _was := {"level": 5, "auto": {}, "foes_auto": true, "leader": Style.FIRST, "goal": ""}  # as last time (this run of the app)

var t: Dictionary
var mv
var pt
var rep := {}  # the fight's report: this is that window
var run := {}  # the report of a time through the map: that window
var going := false  # Explore's window: who leads, and the objective
var _list: VBoxContainer
var _scroll: ScrollContainer
var _card: Control
var _title: Label
var _foot: HBoxContainer
var _why := ""
var _show := false  # asked: this map isn't the players' (core/play_test.gd start)

static func open(map) -> Control:
	var v := _new(map.get_tree(), map.t)
	v.mv = map
	map.get_tree().root.add_child(v)
	return v

# Explore was tapped on the strip.
static func explore(map, play) -> Control:
	var v := _new(map.get_tree(), map.t)
	v.mv = map
	v.pt = play
	v.going = true
	map.get_tree().root.add_child(v)
	return v

# r: a fight's report, or a whole run's (core/adventure.gd report).
static func report(tree: SceneTree, theme: Dictionary, play, r: Dictionary) -> Control:
	var v := _new(tree, theme)
	v.pt = play
	v.mv = play.mv
	if r.has("how"):
		v.run = r
	else:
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
	if going:
		_explore()
	elif not run.is_empty():
		_ran()
	elif rep.is_empty():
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
	_lead_row()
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
	_foot.add_child(K.expand(_button("Go", "Show it and start" if _show else "Put them on this map", _go, true)))
	_foot.add_child(_button("NotNow", "Not now", close))

func _lead_row() -> void:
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
	var got: Dictionary = PT.start(mv, {"level": int(_was.level), "auto": _was.auto.duplicate(), "foes_auto": _was.foes_auto, "leader": str(_was.leader), "show": _show})
	if got.has("why"):
		_why = str(got.why)
		_show = got.get("show", false)
		_fill()
		_scroll.set_deferred("scroll_vertical", 99999)  # it's below the four
		return
	mv._rebuild_bar()
	close()

# ---------- exploring ----------

func _explore() -> void:
	_title.text = "Explore"
	_list.add_child(_words("They find their own way, room by room, knowing only what they've seen. A monster in sight starts a fight. Between fights they heal and rest."))
	_lead_row()
	_list.add_child(K.L("THE OBJECTIVE", t.fb, 11, t.accent))
	var foes: Array = pt.hostiles()
	foes.sort_custom(func(a, b): return _xp(a) > _xp(b) if _xp(a) != _xp(b) else str(a.name).naturalnocasecmp_to(str(b.name)) < 0)
	if not foes.any(func(m): return str(m.id) == str(_was.goal)):
		_was.goal = ""
	var f := HFlowContainer.new()
	f.name = "Goals"
	for c in ["h_separation", "v_separation"]:
		f.add_theme_constant_override(c, int(6 * K.S))
	f.add_child(_goal("", "Clear the map"))
	if foes.size():
		f.add_child(K.center_v(K.L("or kill one:", t.fb, 12.5, t.text2)))
	for m in foes:
		f.add_child(_goal(str(m.id), str(m.name)))
	_list.add_child(f)
	var mine: Array = PT.GIRLS.filter(func(g): return not pt.auto.get(g.key, true)).map(func(g): return str(g.name))
	if mine.size():
		_list.add_child(_words("You play %s in the fights, as now. Between them she walks with the others." % " and ".join(mine)))
	if pt.adv != null:
		var w := _words("They remember what they saw last time. For a fresh start, tap Reset map first.", 12.5, t.accent)
		w.name = "Knows"
		_list.add_child(w)
	_foot.add_child(K.expand(_button("Go", "Go in", _go_in, true)))
	_foot.add_child(_button("NotNow", "Not now", close))

static func _xp(m: Dictionary) -> int:
	return int(PT.U.num(PT.Monsters.of(m).get("xp", 0)))

func _goal(id: String, text: String) -> Control:
	var lit: bool = str(_was.goal) == id
	var p := K.P({"fill": t.accent if lit else Color(t.text2, 0.1), "radius": 12, "border": Color(t.accent, 0.4), "bw": 1.0},
		K.L(text, t.fb, 13, t.bg.fill2 if lit else t.text), [10, 6, 10, 6])
	p.name = "Goal_" + (id if id != "" else "clear")
	K.on_tap(p, func():
		_was.goal = id
		_fill())
	p.mouse_filter = Control.MOUSE_FILTER_PASS  # a swipe on it scrolls the window
	return p

func _go_in() -> void:
	pt.leader = str(_was.leader)
	var goal := {}
	for m in pt.hostiles():
		if str(m.id) == str(_was.goal):
			goal = {"id": str(m.id), "name": str(m.name)}
	close()
	pt.explore(goal)

# ---------- what the run was like ----------

static func ran(r: Dictionary) -> String:
	match str(r.how):
		"met": return "Objective met: %s is dead" % str(r.goal.get("name", "it"))
		"lost": return "The party is lost" if r.fights.is_empty() else "The party fell in fight %d" % r.fights.size()
		"stopped": return "Stopped exploring"
	if not r.goal.is_empty():
		return "They never found %s" % str(r.goal.name)
	return "The map is clear" if r.never.is_empty() and r.left.is_empty() else "Nothing left to explore"

static func _n(n: int, one: String, many := "") -> String:
	return "%d %s" % [n, one if n == 1 else (many if many != "" else one + "s")]

func _ran() -> void:
	_title.text = ran(run)
	var long: int = run.rests.filter(func(x): return x.long).size()
	var short: int = run.rests.size() - long
	var line := "Level %d, %s rules, %s leading (%s). " % [int(run.level), str(run.year), str(PT.girl(str(run.leader)).name), str(Style.of(str(run.leader)).word)]
	line += "%s, %s" % [_n(run.fights.size(), "fight"), _n(run.fights.reduce(func(n, f): return n + int(f.rounds), 0), "round")]
	line += ", %s" % (_n(short, "short rest") if long == 0 else ((_n(short, "short rest") + " and " if short else "") + _n(long, "long rest"))) if run.rests.size() else ", no rest"
	line += ". They saw %d%% of the map" % roundi(float(run.share) * 100) + (", %d of its %d rooms." % [int(run.been), int(run.rooms)] if int(run.rooms) > 0 else ".")
	_list.add_child(_words(line, 13.5, t.text))
	var worst := Adventure.hardest(run) if run.fights.size() > 1 else -1
	for i in run.fights.size():
		_list.add_child(_fought(i, run.fights[i], i == worst))
	var notes := _notes()
	if notes.size():
		_list.add_child(K.L("TO LOOK AT ON THE MAP", t.fb, 11, t.accent))
	for x in notes:
		_list.add_child(_note(str(x[0]), str(x[1]), x[2]))
	var before: Array = pt.runs.filter(func(r): return not is_same(r, run)) if is_instance_valid(pt) else []
	if before.size():
		_list.add_child(K.L("EARLIER RUNS", t.fb, 11, t.accent))
		for r in before.slice(-5):
			var l: int = r.rests.filter(func(x): return x.long).size()
			_list.add_child(_words("%s leading, level %d: %s. %s, %s." % [str(PT.girl(str(r.leader)).name), int(r.level), ran(r).left(1).to_lower() + ran(r).substr(1), _n(r.fights.size(), "fight"), _n(l, "long rest") if l else _n(r.rests.size(), "short rest")], 12.5, t.text))
	_log_row()
	_foot.add_child(_button("Reset", "Reset map", _reset))
	_foot.add_child(K.expand(_button("Close", "Go on", close, true)))

# One of its fights: a tap shows where on the map.
func _fought(i: int, f: Dictionary, worst: bool) -> Control:
	var where := str(f.place) if str(f.place) != "" else "outside the rooms"
	var how := _n(int(f.rounds), "round") + ". "
	if f.dead.size():
		how += "%s died. " % " and ".join(f.dead)
	var downs: Array = f.downs.filter(func(x): return not x in f.dead)
	if downs.size():
		how += "%s went down. " % " and ".join(downs)
	elif f.dead.is_empty():
		how += "Nobody went down. "
	how += "The party had %d%% of its hit points after it." % roundi(float(f.hp) * 100)
	if int(f.left) > 0:
		how += " %d of %d still up." % [int(f.left), f.foes.size()]
	var kids: Array = [K.L("%d · %s" % [i + 1, where] + ("  ·  the hardest" if worst else ""), t.fb, 14.5, t.danger if f.downs.size() or f.dead.size() else t.text), _words(foes(f.foes) + ". " + how, 12)]
	var p := _box("Fight_%d" % (i + 1), K.VB(1, kids))
	_shows_place(p, f.at, "Fight %d" % (i + 1))
	return p

func _note(nm: String, text: String, at) -> Control:
	var p := _box(nm, _words(text, 12.5, t.text))
	if at is Array:
		_shows_place(p, at, "")
	return p

func _shows_place(p: Control, at: Array, what: String) -> void:
	p.tooltip_text = "Tap: show it on the map"
	K.on_tap(p, func():
		if not is_instance_valid(mv):
			return
		close()
		mv.show_place(Vector2(float(at[0]), float(at[1])), what))
	p.mouse_filter = Control.MOUSE_FILTER_PASS

# What whoever made the level may want to look at: [name, words, where].
func _notes() -> Array:
	var out := []
	var here := func(place) -> String: return " (%s)" % str(place) if str(place) != "" else ""
	for i in run.locks.size():
		var l: Dictionary = run.locks[i]
		if l.ok:
			out.append(["Lock_%d" % i, "A locked door%s, DC %d: %s got it open on try %d." % [here.call(l.place), int(l.dc), str(l.by), int(l.tries)], l.at])
		else:
			out.append(["Lock_%d" % i, "A locked door%s beat them: %s against DC %d. Is there a key, or another way?" % [here.call(l.place), _n(int(l.tries), "try", "tries"), int(l.dc)], l.at])
	for i in run.secrets.size():
		out.append(["Secret_%d" % i, "A secret door%s: they never look for those. What would tell real players it's there?" % here.call(run.secrets[i].place), run.secrets[i].at])
	if str(run.how) == "done" or str(run.how) == "met":
		if run.missed.size():
			out.append(["Missed", "%s they never saw: %s." % [_n(run.missed.size(), "room"), ", ".join(run.missed.map(func(x): return str(x.name)))], run.missed[0].at])
		var saw: Array = run.never.filter(func(x): return x.seen)
		var never: Array = run.never.filter(func(x): return not x.seen)
		if never.size():
			out.append(["Never", "Never met: %s." % foes(never.map(func(x): return _kind(str(x.name)))), never[0].at])
		if saw.size() and str(run.how) == "done":
			out.append(["Saw", "Seen, but they found no way to: %s." % foes(saw.map(func(x): return _kind(str(x.name)))), saw[0].at])
	if run.left.size() and str(run.how) != "lost":
		out.append(["Left", "They couldn't finish %s: nobody could get to anybody." % foes(run.left.map(func(x): return _kind(str(x.name)))), run.left[0].at])
	if run.dead.size():
		out.append(["Dead", "%s died and stayed dead: the others went on without her." % " and ".join(run.dead) if str(run.how) != "lost" else "%s died." % " and ".join(run.dead), null])
	return out

# "Tansy (Skeleton)" → "Skeleton".
static func _kind(nm: String) -> String:
	var m := RegEx.create_from_string("\\(([^()]+)\\)$").search(nm)
	return m.get_string(1) if m != null else nm

func _reset() -> void:
	if is_instance_valid(pt):
		pt.reset_map()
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
	_log_row()
	if pt != null and is_instance_valid(pt) and pt.can_again():
		_foot.add_child(_button("Again", "Same fight again", func():
			close()
			pt.again()))
	_foot.add_child(_button("Reset", "Reset map", _reset))
	_foot.add_child(_button("Rest", "Long rest", func():
		if is_instance_valid(pt):
			pt.rest(true)
			pt.note = "Everyone's rested: hit points, spell slots and uses are back."
			pt.changed.emit()
		close()))
	_foot.add_child(K.expand(_button("Close", "Go on", close, true)))

# The log of it (core/test_log.gd): its folder on a computer, its words to paste on a phone or tablet.
func _log_row() -> void:
	var at: String = pt.jot.last if pt != null and is_instance_valid(pt) and pt.jot != null else ""
	if at == "":
		return
	var phone := OS.has_feature("mobile")
	var said := K.L("Copy the log" if phone else "Open the log", t.fb, 13, t.accent)
	var b := K.P({"fill": Color(t.text2, 0.1), "radius": 10, "border": Color(t.accent, 0.4), "bw": 1.0}, said, [10, 6, 10, 6])
	b.name = "Log"
	K.on_tap(b, func():
		if phone:
			DisplayServer.clipboard_set(FileAccess.get_file_as_string(at.path_join("log.txt")))
			said.text = "Copied"
		else:
			OS.shell_open(ProjectSettings.globalize_path(at)))
	b.mouse_filter = Control.MOUSE_FILTER_STOP
	_list.add_child(K.HB(10, [K.expand(K.center_v(_words("Written down: every move and roll, and the map at the start and the end.", 12))), K.center_v(b)]))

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
		var nm := _kind(re.sub(str(x), ""))
		n[nm] = int(n.get(nm, 0)) + 1
	return ", ".join(n.keys().map(func(k): return str(k) if n[k] == 1 else "%s ×%d" % [k, n[k]]))
