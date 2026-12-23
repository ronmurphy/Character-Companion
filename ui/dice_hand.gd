# The dice this device rolls, on their way to the screen: whatever rolls puts its dice in here (the
# numbers are made already, by core/play.gd and the sheet), then they fly together (ui/dice_tray.gd)
# and whatever says how it went waits until they lie still. Nothing is decided here, and with the 3D
# dice off (Settings), real dice typed in, or no screen, all of it goes on at once, as before.
#   hand.add(8, 5)             # a d8 that showed 5
#   hand.add_d20(r)            # core/play.gd roll_d20's: both dice with advantage, the 20's or 1's moment
#   hand.throw(tree, opts)     # what's been added flies (opts: ui/dice_tray.gd's look, at, size, tag)
#   hand.then(fn)              # fn once they lie still, or now when nothing rolls
#   await hand.wait()          # for what can't go on without the number seen
# then() hangs on the tray, not on whoever rolled: an attack rolled on a sheet that's gone before the
# dice land (the phone turned) still reaches the DM.
extends RefCounted

const Shapes := preload("res://core/dice_shapes.gd")
const PREFS := "user://app.cfg"
const TEASE := 0.45  # how strongly some 18s and 19s glow, against a 20's 1.0
const TEASE_ONE_IN := 4

static var force := false  # the checks: dice with no screen

var due: Array = []  # dice added and not thrown yet
var tray: CanvasLayer = null  # the last ones thrown

# ---------- this device's settings ----------

static func pref(key: String, or_else: String) -> String:
	var cf := ConfigFile.new()
	cf.load(PREFS)
	return str(cf.get_value("app", key, or_else))

static func set_pref(key: String, to: String) -> void:
	var cf := ConfigFile.new()
	cf.load(PREFS)
	cf.set_value("app", key, to)
	cf.save(PREFS)

static func wanted() -> bool:
	return pref("dice3d", "on") != "off"

static func on() -> bool:
	return (force or DisplayServer.get_name() != "headless") and wanted()

static func tells() -> bool:
	return pref("dice_tells", "on") != "off"

# A monster's rolls on the DM's screen: its 3D dice first, or the quick message, the answer at once
# (the user, 2026-12-21: "the monster's rolls can be the old notif system, however, we should offer
# the dm the choice"). The DM's pick, in the map's View menu; the message until they do.
static func monsters_wanted() -> bool:
	return pref("dice_monsters", "msg") == "3d"

static func monsters() -> bool:
	return on() and monsters_wanted()

# The dice made ready a moment after a sheet or the DM's map opens, so the first throw doesn't stop
# to make them (ui/dice_tray.gd warm).
static func ready_soon(on_node: Node, look: String) -> void:
	if not on() or not on_node.is_inside_tree():
		return
	var tree := on_node.get_tree()
	tree.create_timer(1.5).timeout.connect(func(): load("res://ui/dice_tray.gd").warm(tree, look))

# Where this player's own dice land beside a map: "sheet" or "map" (a tablet's View menu).
static func where() -> String:
	return "map" if pref("dice_where", "sheet") == "map" else "sheet"

# ---------- the dice ----------

# A die of `sides` that showed n. A d100 is two d10s, the tens and the ones; a die there's no shape
# for (a d3) isn't shown.
static func dice_of(sides: int, n: int, drop := false) -> Array:
	if sides == 100 and n >= 1 and n <= 100:
		var tens := {10: "00"}
		var ones := {10: "0"}
		for k in range(1, 10):
			tens[k] = "%d0" % k
			ones[k] = str(k)
		var a := (n / 10) % 10
		var b := n % 10
		return [{"kind": "d10", "n": a if a > 0 else 10, "drop": drop, "face": tens}, {"kind": "d10", "n": b if b > 0 else 10, "drop": drop, "face": ones}]
	var kind := "d%d" % sides
	return [{"kind": kind, "n": n, "drop": drop}] if kind in Shapes.KINDS and n >= 1 and n <= sides else []

# A throw of nothing, to see a look by: a d20 and a d6, or all seven of a set whose dice each have a
# color of their own.
static func some_of(look: String) -> Array:
	var some := [{"kind": "d20", "n": randi_range(2, 19)}, {"kind": "d6", "n": randi_range(1, 6)}]
	if load("res://core/dice_looks.gd").SETS.has(look):
		some = dice_of(100, randi_range(1, 100)) + some
		for n in [4, 8, 12]:
			some.append_array(dice_of(n, randi_range(1, n)))
	return some

func add(sides: int, n: int) -> void:
	due.append_array(dice_of(sides, n))

# What core/play.gd roll() rolled (Play.take_dice).
func add_all(rolled: Array) -> void:
	for x in rolled:
		add(int(x[0]), int(x[1]))

# A d20 roll (core/play.gd roll_d20): two with advantage or disadvantage, the one not kept dull. The
# kept one's 20 or 1 has its moment, and glows as it rolls (the tell).
func add_d20(r: Dictionary) -> void:
	if r.get("real", false):
		return  # their own dice, typed in: nothing to act out
	due.append_array(d20s(int(r.get("d", 0)), r.get("dice", [])))

static func d20s(d: int, both: Array) -> Array:
	var out := []
	var kept := false
	for n in (both if both.size() else [d]):
		var keep: bool = not kept and int(n) == d
		var x := dice_of(20, int(n), not keep)
		if keep and x.size():
			kept = true
			x[0]["nat"] = d if d == 20 or d == 1 else 0
			x[0]["tell"] = tell_for(d)
		out.append_array(x)
	return out

# How strongly a d20 glows as it rolls: a 20 always, now and then an 18 or a 19, more faintly, so
# the glow is a hope and not a promise (the user's pick, 2026-12-21).
static func tell_for(d: int) -> float:
	if not tells():
		return 0.0
	return 1.0 if d == 20 else (TEASE if d in [18, 19] and randi() % TEASE_ONE_IN == 0 else 0.0)

func throw(tree: SceneTree, opts: Dictionary) -> CanvasLayer:
	var dice := due
	due = []
	if dice.is_empty() or tree == null or not on():
		return null
	opts = opts.duplicate()
	opts["dice"] = dice
	opts["skip"] = true  # a tap: they lie still at once
	var tr = load("res://ui/dice_tray.gd").throw(tree, opts)
	if tr == null:
		return null
	if is_instance_valid(tray) and not tray.is_queued_for_deletion():
		tray.sweep()  # the last ones off the table; what waited on them goes on
	tray = tr
	# The 20's or the 1's sound as it lands (one of each at most), on the device that rolled.
	for n in [20, 1]:
		if tr.dice.any(func(x): return int(x.nat) == n):
			tr.landed.connect(load("res://core/sfx.gd").natural.bind(tree, n, true), CONNECT_ONE_SHOT)
			break
	return tr

# A player's throw from outside the sheet (a death save, the save card, the turn strip): over the
# sheet or by their token, in their own dice, and on the others' screens. words: {n, what}.
func fly(tree: SceneTree, ch: Dictionary, words: Dictionary) -> void:
	if tree == null:
		return
	var theme := str(ch.get("display", {}).get("theme", "obsidian")) if ch.get("display") is Dictionary else "obsidian"
	var opts := {"look": load("res://core/dice_looks.gd").id_for(ch, theme), "at": tree.root.get_visible_rect().get_center()}
	for sh in tree.get_nodes_in_group("cc_sheets"):
		if sh.is_visible_in_tree() and is_same(sh.ch, ch):
			opts.at = sh.get_global_rect().get_center()
	if where() == "map":
		for mv in tree.get_nodes_in_group("cc_maps"):
			if mv.is_visible_in_tree():
				opts.merge(mv.dice_spot(""), true)
				break
	var tr = throw(tree, opts)
	var net = tree.root.get_node_or_null("TableNet")
	if tr != null and net != null and load("res://ui/tour.gd").running(tree) == null:
		net.show_dice(str(ch.get("identity", {}).get("name", "")) if ch.get("identity") is Dictionary else "", tr.sent(), str(opts.look), words)

# A monster's throw, by its token (tid; "": the middle of the map), on the DM's screen only. With the
# quick message nothing flies, and what waits on it (then, wait) goes on at once.
func fly_monster(tree: SceneTree, tid: String, tag := "") -> void:
	if tree == null or not monsters():
		due = []
		return
	var opts := {"look": "theme:obsidian", "at": tree.root.get_visible_rect().get_center(), "size": 64.0, "hold": 1.0, "tag": tag}
	for mv in tree.get_nodes_in_group("cc_maps"):
		if mv.is_visible_in_tree():
			opts.merge(mv.dice_spot(tid if tid != "" else "-"), true)  # "-": nobody's, the middle
			break
	throw(tree, opts)

func rolling() -> bool:
	return is_instance_valid(tray) and not tray.is_queued_for_deletion() and not tray.is_down()

# Two that wait on one throw may be the same function with other words (an attack's 20 and its damage,
# each earning a skin): to connect() those are one, and the second was dropped. So each in its own.
func then(fn: Callable) -> void:
	if rolling():
		tray.landed.connect(func():
			if fn.is_valid():  # (a message of a sheet that's gone: the phone turned while they rolled)
				fn.call(), CONNECT_ONE_SHOT)
	else:
		fn.call()

func wait() -> void:
	if rolling():
		await tray.landed

# ---------- another player's dice (core/table_net.gd show_dice) ----------

# "Eri rolled 17 to hit the Thug".
static func said(m: Dictionary) -> String:
	var who := str(m.get("who", "")) if str(m.get("who", "")) != "" else "Someone"
	return "%s rolled %d%s" % [who, int(m.get("n", 0)), str(m.get("what", ""))]

# Someone else's throw came: by their token on the map this device shows, the same throw as on theirs;
# with no map up (a phone held upright), one line at the top once the dice would lie still.
static func came(tree: SceneTree, m: Dictionary) -> void:
	if tree == null or not on() or (m.get("dice", []) as Array).is_empty():
		return
	for mv in tree.get_nodes_in_group("cc_maps"):
		if mv.is_visible_in_tree():
			var spot: Dictionary = mv.dice_spot(str(m.get("tid", "")))
			if not spot.is_empty():
				load("res://ui/dice_tray.gd").throw(tree, {"dice": m.dice, "look": str(m.get("look", "")), "at": spot.at, "beside": int(spot.get("beside", 0)), "size": 46.0,
					"tag": str(m.get("who", "")), "tag2": str(int(m.get("n", 0))), "hold": 1.6})
			return
	var secs := 0.0
	for d in m.dice:
		secs = maxf(secs, load("res://core/dice_throws.gd").length(str(d.kind), int(d.get("throw", 0))))
	await tree.create_timer(secs).timeout
	line(tree, said(m), m.dice.any(func(d): return int(d.get("nat", 0)) == 20))

# One line at the top of the screen for a moment; the next takes its place. It takes no taps.
static func line(tree: SceneTree, text: String, gold := false) -> CanvasLayer:
	var old := tree.root.get_node_or_null("DiceLine")
	if old != null:
		old.name = "DiceLineGone"
		old.queue_free()
	var K = load("res://ui/kit.gd")
	var t: Dictionary = load("res://ui/themes.gd").get_theme("obsidian")
	for sh in tree.get_nodes_in_group("cc_sheets"):
		if sh.is_visible_in_tree():
			t = sh.t
	var l := CanvasLayer.new()
	l.name = "DiceLine"
	l.layer = 58
	var words: Label = K.L(text, t.fb, 14, t.accent if gold else t.text, HORIZONTAL_ALIGNMENT_CENTER)
	var win := tree.root.get_visible_rect().size
	var p: Control = K.P({"fill": Color(t.bg.fill2, 0.96), "radius": 14, "border": Color(t.accent, 0.7), "bw": 1.2}, K.HB(7, [K.center_v(K.icon("d20", t.accent, 15)), words]), [12, 5, 12, 5])
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_child(p)
	tree.root.add_child(l)
	p.reset_size()
	if p.size.x > win.x - 16 * K.S:  # a long name: cut short, on the screen whole
		words.clip_text = true
		words.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		words.custom_minimum_size.x = win.x - 16 * K.S - (p.size.x - words.size.x)
		p.reset_size()
	p.position = Vector2((win.x - p.size.x) / 2.0, 6 * K.S + K.safe_top(tree.root))
	var tw := l.create_tween()
	tw.tween_interval(2.4)
	tw.tween_property(p, "modulate:a", 0.0, 0.35)
	tw.tween_callback(l.queue_free)
	return l
