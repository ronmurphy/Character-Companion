# The intro tour (the user's pick, 2026-12-12: A, started by D's question; mockups/shots/app/
# intro-tour-options.jpg): on a first run the list asks "I'm a player" or "I'm the DM" (or Not now),
# then that one's tour, a part on each screen as it opens: the screen dimmed, one control lit with
# a gold ring, a card with a line, Skip and Next. Any time again from the list's gear: Show me around.
# Controls are marked where they're built (K.tour(c, "add")); every screen rebuilds itself, so a step
# looks its control up again on every frame. A step whose control isn't on screen is left out (Join
# on a wide screen, where Play together is), or shows its card alone in the middle (the turn strip).
#   Tour.first_run(tree, t, no_characters)   the question, once, on a new phone
#   Tour.welcome(tree, t)                    the question (the gear's Show me around)
#   Tour.opened(tree, "player_sheet", t)     a screen opened: its part, if the tour waits for it
extends CanvasLayer

const K := preload("res://ui/kit.gd")
const DmDock := preload("res://ui/dm_dock.gd")

const ASKED := "tour"  # app.cfg: the first run's question was shown
const PENDING := "tour_next"  # app.cfg: the part waiting for its screen to open

# Each part's steps: [mark, line, shown alone when its control isn't there].
const PARTS := {
	"player_list": [
		["add", "Your character goes here. Paste its D&D Beyond link, or open the PDF you saved from D&D Beyond. No character yet? Try the sample.", true],
		["char", "Tap your character to open the sheet.", false],
		["gear", "Settings: your dice, sounds and the phone's buzz. Show me around, in here, starts this again.", false]],
	"player_sheet": [
		["abilities", "Tap any number to roll it. Hold it to see where it comes from.", false],
		["hp", "Took a hit, or got healed? − and + change your hit points.", false],
		["join", "Join: find your DM's table on the same Wi-Fi. Your token goes on their map.", false],
		["together", "Play together: find your DM's table on the same Wi-Fi. Your token goes on their map.", false],
		["tabs", "Your spells, skills, features, gear and notes.", false],
		["ask", "Ask: a rules question, answered from the free rules.", false],
		["", "In a fight, your turn comes up at the bottom of the screen: tap what you do, and End turn when you're done.", true]],
	"dm_list": [
		["dm", "The DM starts here: your maps, the monsters and the fight. No sheet needed.", true],
		["gear", "Settings: dice, sounds, and whether a monster's turn asks who it attacks. Show me around, in here, starts this again.", false]],
	"dm_home": [
		["dm_maps", "Maps: add a picture of your map, from a file or a photo. The grid goes over it.", true]],
	"dm_map": [
		["maps", "Your maps: switch between them here.", false],
		["token", "+ Token: monsters and tokens onto the map. Hold one for its menu.", false],
		["tools", "Tools: rooms, doors, fog and lights.", false],
		["together", "Play together: host the table. The players Join from their phones.", false],
		["fight", "Fight!: everyone rolls initiative, and Next moves the turn on.", false]],
}
# The part that follows each one, shown when its screen opens.
const AFTER := {"player_list": "player_sheet", "dm_list": "dm_home", "dm_home": "dm_map"}

var t: Dictionary
var part := ""
var steps := []  # this part's steps that are shown
var at := 0
var _root: Control
var _card: Control
var _hole := Rect2()
var _quit_back := true

static func running(tree: SceneTree):
	return tree.root.get_node_or_null("Tour")

static func _new(tree: SceneTree, theme: Dictionary):
	if running(tree) != null:
		return null
	var tu = load("res://ui/tour.gd").new()
	tu.t = theme
	tu.name = "Tour"
	tree.root.add_child(tu)
	return tu

# A new phone (no characters, never asked): the question.
static func first_run(tree: SceneTree, theme: Dictionary, no_characters: bool) -> void:
	if DmDock.pref(ASKED, "") == "" and no_characters:
		welcome(tree, theme)

static func welcome(tree: SceneTree, theme: Dictionary) -> void:
	var tu = _new(tree, theme)
	if tu != null:
		DmDock.set_pref(ASKED, "1")
		tu._ask()

static func opened(tree: SceneTree, which: String, theme: Dictionary) -> void:
	if DmDock.pref(PENDING, "") == which:
		var tu = _new(tree, theme)
		if tu != null:
			tu._part(which)

func _ready() -> void:
	layer = 80  # over the hit cards (60) and notes (71, 72)
	_root = Control.new()
	K.full(_root)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP  # the screen under it waits: Next, Skip
	_root.draw.connect(_dim)
	add_child(_root)

# The phone's Back skips the tour (not the app).
func _enter_tree() -> void:
	add_to_group("cc_modal")
	_quit_back = get_tree().quit_on_go_back
	get_tree().quit_on_go_back = false

func _exit_tree() -> void:
	get_tree().quit_on_go_back = _quit_back

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		skip()

func _unhandled_input(e: InputEvent) -> void:
	if e.is_action_pressed("ui_cancel"):
		skip()
		get_viewport().set_input_as_handled()
	elif e.is_action_pressed("ui_accept") and part != "":
		next()
		get_viewport().set_input_as_handled()

# ---------- the question ----------

func _ask() -> void:
	var title := K.L("Welcome!", t.fh, 24, t.text, HORIZONTAL_ALIGNMENT_CENTER)
	var line := K.L("A quick look round? It takes a minute. Are you playing a character, or running the game?", t.fb, 16, t.text, HORIZONTAL_ALIGNMENT_CENTER, {"wrap": true})
	var v := K.VB(12, [title, line, Control.new()])
	for x in [["I'm a player", "PlayerTour", "player_list"], ["I'm the DM", "DmTour", "dm_list"]]:
		var b := K.P({"fill": t.accent, "radius": 22}, K.L(str(x[0]), t.fb, 16, t.bg.fill2, HORIZONTAL_ALIGNMENT_CENTER), [16, 10, 16, 10])
		b.name = str(x[1])
		b.mouse_filter = Control.MOUSE_FILTER_STOP
		var which := str(x[2])
		K.on_tap(b, func(): _part(which))
		v.add_child(b)
	var later := K.P({"fill": Color(0, 0, 0, 0), "radius": 8}, K.L("Not now", t.fb, 14, t.text2, HORIZONTAL_ALIGNMENT_CENTER), [8, 6, 8, 6])
	later.name = "NotNow"
	later.mouse_filter = Control.MOUSE_FILTER_STOP
	K.on_tap(later, skip)
	v.add_child(later)
	v.add_child(K.L("Any time: the gear on the list, then Show me around.", t.fb, 12, t.text2, HORIZONTAL_ALIGNMENT_CENTER, {"wrap": true}))
	_put_card(v)

# ---------- a part: one step at a time ----------

func _part(which: String) -> void:
	part = which
	DmDock.set_pref(PENDING, "")
	if is_instance_valid(_card):
		_card.queue_free()
	_hole = Rect2()
	_root.queue_redraw()
	await get_tree().create_timer(0.35).timeout  # the screen built and laid out
	steps = (PARTS.get(which, []) as Array).filter(func(s): return s[2] or _find(str(s[0])) != null)
	at = 0
	if steps.is_empty():
		_done()
	else:
		_show()

func next() -> void:
	if at + 1 >= steps.size():
		_done()
	else:
		at += 1
		_show()

func skip() -> void:
	DmDock.set_pref(PENDING, "")
	queue_free()

func _done() -> void:
	DmDock.set_pref(PENDING, str(AFTER.get(part, "")))
	queue_free()

func _show() -> void:
	var st: Array = steps[at]
	var n := steps.size()
	var dots := K.drawn(Vector2(n * 14, 14), func(c: Control):
		for i in n:
			var p := Vector2((7 + i * 14) * K.S, 7 * K.S)
			if i == at:
				c.draw_circle(p, 4.5 * K.S, t.accent)
			else:
				c.draw_arc(p, 3.5 * K.S, 0, TAU, 16, t.text2, 1.2 * K.S, true))
	var sk := K.P({"fill": Color(0, 0, 0, 0), "radius": 8}, K.L("Skip", t.fb, 14, t.text2), [8, 6, 8, 6])
	sk.name = "TourSkip"
	sk.mouse_filter = Control.MOUSE_FILTER_STOP
	K.on_tap(sk, skip)
	var nx := K.P({"fill": t.accent, "radius": 18}, K.L("Next ›" if at + 1 < n else "Done", t.fb, 15, t.bg.fill2, HORIZONTAL_ALIGNMENT_CENTER), [16, 7, 16, 7])
	nx.name = "TourNext"
	nx.mouse_filter = Control.MOUSE_FILTER_STOP
	K.on_tap(nx, next)
	var txt := K.L(str(st[1]), t.fb, 16, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})
	txt.name = "TourLine"
	_put_card(K.VB(12, [txt, K.HB(10, [K.expand(K.center_v(dots)), K.center_v(sk), nx])]))

func _put_card(content: Control) -> void:
	if is_instance_valid(_card):
		_card.queue_free()
	_card = K.P({"fill": t.bg.fill2, "radius": 16, "border": t.accent, "bw": 2.0}, content, [18, 16, 16, 12])
	_card.name = "TourCard"
	_card.mouse_filter = Control.MOUSE_FILTER_STOP
	_card.custom_minimum_size.x = minf(_root.get_viewport_rect().size.x - 24 * K.S, 440 * K.S)
	_root.add_child(_card)
	_place()

# The step's control on screen now (a rebuilt screen has a new one), or null.
func _find(mark: String) -> Control:
	if mark == "":
		return null
	var vp := _root.get_viewport_rect()
	for n in get_tree().get_nodes_in_group("cc_tour"):
		if n is Control and str(n.get_meta("tour", "")) == mark and n.is_visible_in_tree():
			var r: Rect2 = n.get_global_rect()
			if r.has_area() and vp.intersects(r):
				return n
	return null

func _process(_d: float) -> void:
	if part == "" or steps.is_empty() or at >= steps.size():
		_place()
		return
	var c := _find(str(steps[at][0]))
	var h := c.get_global_rect() if c != null else Rect2()
	if h != _hole:
		_hole = h
		_root.queue_redraw()
	_place()

# Under the lit control, else over it; in the middle when nothing's lit.
func _place() -> void:
	if not is_instance_valid(_card):
		return
	var vp := _root.get_viewport_rect().size
	var sz := _card.get_combined_minimum_size()
	_card.size = sz
	var m := 12 * K.S
	var gap := 16 * K.S
	var p := (vp - sz) / 2.0
	if _hole.has_area():
		var h := _hole.grow(6 * K.S)
		p.x = clampf(h.get_center().x - sz.x / 2.0, m, maxf(m, vp.x - sz.x - m))
		if h.end.y + gap + sz.y <= vp.y - m:
			p.y = h.end.y + gap
		elif h.position.y - gap - sz.y >= m:
			p.y = h.position.y - gap - sz.y
		else:
			p.y = clampf(p.y, m, maxf(m, vp.y - sz.y - m))
	_card.position = p

func _dim() -> void:
	var vp := _root.size
	var col := Color(0.02, 0.025, 0.04, 0.68)
	if not _hole.has_area():
		_root.draw_rect(Rect2(Vector2.ZERO, vp), col)
		return
	var h := _hole.grow(6 * K.S)
	_root.draw_rect(Rect2(0, 0, vp.x, h.position.y), col)
	_root.draw_rect(Rect2(0, h.end.y, vp.x, vp.y - h.end.y), col)
	_root.draw_rect(Rect2(0, h.position.y, h.position.x, h.size.y), col)
	_root.draw_rect(Rect2(h.end.x, h.position.y, vp.x - h.end.x, h.size.y), col)
	for g in [[9.0, 0.16], [5.0, 0.3], [0.0, 1.0]]:
		var sb := StyleBoxFlat.new()
		sb.draw_center = false
		sb.border_color = Color(t.accent, g[1])
		sb.set_border_width_all(int(maxf(2.0, 3.0 * K.S)))
		sb.set_corner_radius_all(int(14 * K.S + g[0]))
		sb.anti_aliasing = true
		_root.draw_style_box(sb, h.grow(g[0] * K.S))
