# The intro tour (the user's pick, 2026-12-12: A, started by D's question; mockups/shots/app/
# intro-tour-options.jpg): on a first run the list asks "I'm a player" or "I'm the DM" (or Not now),
# then that one's tour, a part on each screen as it opens: the screen dimmed, one control lit with
# a gold ring, a card with a line, Skip and Next. Any time again from the list's gear: Show me around.
# Controls are marked where they're built (K.tour(c, "add")); every screen rebuilds itself, so a step
# looks its control up again on every frame. A step whose control isn't on screen is left out (Join
# on a wide screen, where Play together is), lights ••• when a narrow bar put it there, or shows its
# card alone in the middle (the turn strip, Moves with no table open). A tap on the lit control works where it's safe (Add, a
# character, Maps, the tabs, Tools; PARTS' last field); elsewhere Next flashes.
#   Tour.first_run(tree, t, no_characters)   the question, once, on a new phone
#   Tour.welcome(tree, t)                    the question (the gear's Show me around)
#   Tour.opened(tree, "player_sheet", t)     a screen opened: its part, if the tour waits for it
extends CanvasLayer

const K := preload("res://ui/kit.gd")
const DmDock := preload("res://ui/dm_dock.gd")

const ASKED := "tour"  # app.cfg: the first run's question was shown
const PENDING := "tour_next"  # app.cfg: the part waiting for its screen to open
const GEAR_LATER := "tour_gear"  # app.cfg: "player" or "dm" when a tap went on before the list's gear

# Each part's steps: [mark, line, shown alone when its control isn't there, a tap on it]. A tap on the
# lit control: "go" does it and ends this part (its screen opens; the next part waits for it), "next"
# does it and the tour steps aside a moment, then the next step; "" (HP, Join, a fight…) is stopped,
# and Next flashes instead.
const PARTS := {
	"player_list": [
		["add", "Your character goes here. No character yet? Make one: pick a class and a species, and the app does the rest. Got one on D&D Beyond? Paste its link, or open its PDF.", true, "go"],
		["char", "Tap your character to open the sheet.", false, "go"],
		["gear", "Settings: your dice, sounds and the phone's buzz. Show me around, in here, starts this again.", false, "go"]],
	"player_sheet": [
		["me", "Your picture: tap it for your actions, and Sheet › for the whole sheet (rolls, hit points, spells).", false, "next"],
		["back", "‹ goes back to your characters; so does the phone's Back.", false, ""],
		["abilities", "Tap any number to roll it. Hold it to see where it comes from.", false, "next"],
		["hp", "Took a hit, or got healed? − and + change your hit points.", false, ""],
		["status", "Status: what's on you. + adds advantage, a condition, Rage, or a magic item you switch on (a Flame Tongue's flames, Boots of Speed); a potion you drink shows here while it lasts.", false, ""],
		["join", "Game night: when your DM opens a table on this Wi-Fi, it comes up here by itself, and you tap Join. Play together looks for it too.", false, ""],
		["together", "Game night: when your DM opens a table on this Wi-Fi, it comes up here by itself, and you tap Join. Then the DM's map is here, with your token on it.", false, ""],
		["tabs", "Your spells, skills, features, gear and notes. New spells: Add a spell, under your spells.", false, "next"],
		["ask", "Ask: a rules question, answered from the free rules.", false, ""],
		["", "In a fight, your turn comes up at the bottom of the screen: tap what you do, and End turn when you're done. With the phone or tablet on its side, you can tap an enemy on the map too, then Attack it ›. Your potions and magic items are in Bonus and in Action › Use an object.", true, ""]],
	# The table's map, the first time a player sees it at a table (out of a fight): the upright
	# phone's (ui/table_map.gd) or the map on its side (ui/map_view.gd); a step whose control isn't
	# there is left out.
	"player_map": [
		["map_back", "The table's map. Tap your token (in gold), then a square, to move it. This arrow goes back to your sheet; to leave the table, tap the table's name.", false, ""],
		["map_hp", "Your hit points, here too: tap to change them. Rest is on your sheet.", false, ""],
		["map_light", "Light: a torch or a lantern from your gear. With darkvision you see in the dark too, in grey.", false, ""],
		["view", "View: the map flat, in 3D, or through your character's eyes. Only your own screen changes.", false, ""],
		["", "In the fog you see what your token sees, and where the party has been stays in grey. In the DM's fog areas, a grove in the woods, you see only a few steps around you.", true, ""]],
	"dm_list": [
		["dm", "The DM starts here: your maps, the monsters and the fight. No sheet needed.", true, "go"],
		["gear", "Settings: your dice and sounds. Show me around, in here, starts this again.", false, "go"]],
	# The list's gear, back on the list, when a tap on Add, a character or the DM card went on before it.
	"gear_player": [
		["gear", "One more: Settings, for your dice, sounds and the phone's buzz. Show me around, in here, starts the tour again.", false, "go"]],
	"gear_dm": [
		["gear", "One more: Settings, for your dice and sounds. Show me around, in here, starts the tour again.", false, "go"]],
	"dm_home": [
		["dm_maps", "Maps: your maps, with the monsters and the fight on them. Tap it.", false, "go"]],
	"dm_map": [
		["new_map", "No map yet. Map from a photo: photograph the table's map and straighten it, and the grid goes over it. The rest of the tour comes when your first map opens.", false, "go"],
		["maps", "Your maps: switch between them here, or add one from a photo.", false, ""],
		["rail_switch", "Prep or Play: the buttons down the left for this part of the night. Prep, for setting up; Play, for exploring. A fight brings its own; the rest are in •••.", false, ""],
		["token", "+ Token: monsters and tokens onto the map. The star on a monster keeps it in This map, a short list for this map; + Encounter there sets who waits where. Hold a token for its menu.", false, ""],
		["tools", "Tools: rooms, doors, fog, lights, and notes on the map only you see. The wand gets a map's walls from a colour copy an AI paints. Fog's Explore lifts as the players see; a fog area fogs just a grove in the woods. The flag paints where the players start.", false, "next"],
		["loot", "Loot: this map's loot tables. An encounter can name one, rolled when its monsters are beaten; Roll it now opens a chest at the table.", false, ""],
		["npcs", "NPCs: the people the party meets here, with your notes and their mood. Put one on the map and everyone sees the token; a tap on it shows you the rest.", false, ""],
		["dm_ask", "Ask: the wizard knows the table, the party and the monsters' stat blocks. It answers rules questions and rolls dice only you see.", false, ""],
		["view", "View: the map flat, in 3D, or through a token's eyes. Only your own screen changes.", false, ""],
		["together", "Play together: host the table. It comes up on the players' phones by itself, and they tap Join.", false, ""],
		# Moves and the clock are there only at a table, House rules always in •••: one step for the three.
		["moves", "Moves, while you host: the players walk one at a time, or only as far as their speed. The clock on the bar keeps the game's time, and House rules, in •••, are how your table plays. They stay as you leave them.", true, ""],
		["fight", "Fight! Tap the room where it is (or Whole map): those in it roll initiative, and Next moves the turn on.", false, ""]],
}
# The part that follows each one, shown when its screen opens.
const AFTER := {"player_list": "player_sheet", "player_sheet": "player_map", "dm_list": "dm_home", "dm_home": "dm_map"}

var t: Dictionary
var part := ""
var steps := []  # this part's steps that are shown
var at := 0
var _root: Dim
var _card: Control
var _next_btn: Control
var _paused := false  # out of the way: after a tap on the lit control, or while a pop-up is open
var _down_at := Vector2(-1, -1)  # a press on the lit control, where
var _down_ms := 0

# The dimmed screen: it stops taps, but lets one through to the lit control when that step allows it.
class Dim extends Control:
	var pass_rect := Rect2()
	func _has_point(p: Vector2) -> bool:
		return not pass_rect.has_point(p)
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

# The list shown again (main.gd show_list): its gear, if a tap went on before that step.
static func gear_later(tree: SceneTree, theme: Dictionary) -> void:
	var who := str(DmDock.pref(GEAR_LATER, ""))
	if who != "" and running(tree) == null and str(DmDock.pref(PENDING, "")) == "":
		var tu = _new(tree, theme)
		if tu != null:
			DmDock.set_pref(GEAR_LATER, "")
			tu._part("gear_" + who)

# The table's map on a player's screen (ui/table_map.gd, ui/map_view.gd): its part, once, when the
# tour waits for it; not in a fight (the dimmed screen would hold up their turn) nor for the DM.
static func at_table_map(tree: SceneTree, theme: Dictionary) -> void:
	if str(DmDock.pref(PENDING, "")) != "player_map":
		return
	var net = load("res://core/table_net.gd").running(tree)
	if net == null or net.role == "" or net.is_dm() or net.in_fight():
		return
	opened(tree, "player_map", theme)

static func opened(tree: SceneTree, which: String, theme: Dictionary) -> void:
	if DmDock.pref(PENDING, "") == which:
		var tu = _new(tree, theme)
		if tu != null:
			tu._part(which)

func _ready() -> void:
	layer = 80  # over the hit cards (60) and notes (71, 72)
	_root = Dim.new()
	K.full(_root)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP  # the screen under it waits: Next, Skip
	_root.draw.connect(_dim)
	_root.gui_input.connect(func(e: InputEvent):
		if e is InputEventMouseButton and not e.pressed and part != "" and not _paused:
			_nudge())
	add_child(_root)

# The phone's Back skips the tour (not the app). Given back as the tour ends, not when it's freed at
# the end of the frame: the next part's tour may start in that same frame (a tap on a character), and
# would take "off" for the app's own setting.
var _has_back := false

func _enter_tree() -> void:
	add_to_group("cc_modal")
	if not _has_back:
		_has_back = true
		_quit_back = get_tree().quit_on_go_back
		get_tree().quit_on_go_back = false

func _exit_tree() -> void:
	_give_back()

func _give_back() -> void:
	if _has_back:
		_has_back = false
		get_tree().quit_on_go_back = _quit_back
	if is_in_group("cc_modal"):
		remove_from_group("cc_modal")

# Skipped just after: the engine looks at quit_on_go_back once this notification is through, and a skip
# now would have put the app's "quit" back already (seen on the emulator: Back closed the app).
func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and _has_back and takes_back() and load("res://ui/back_rule.gd").once(self):
		skip.call_deferred()

# Back is the tour's (a skip), except while it has stepped aside for a pop-up: then the pop-up (where
# a number comes from) is the one on screen, and Back closes that (ui/back_rule.gd), not the hidden
# tour behind it (Antigravity's review, 2026-12-14). One closed by this same Back counts: it goes at
# the frame's end, and the tour hears Back after the rule has closed it.
func takes_back() -> bool:
	if not _paused or not is_inside_tree():
		return true
	for g in ["cc_popup", "cc_back"]:
		for n in get_tree().get_nodes_in_group(g):
			if n is CanvasItem and n.is_visible_in_tree():
				return false
	return true

# A tap on the lit control, when its step lets it through: seen here, before the control has it, so a
# "go" ends this part first and the screen the tap opens can start its own.
func _input(e: InputEvent) -> void:
	if not (e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT):
		return
	if _paused:
		return
	var pr: Rect2 = _root.pass_rect
	if e.pressed:
		_down_at = e.position if pr.has_point(e.position) else Vector2(-1, -1)
		_down_ms = Time.get_ticks_msec()
		return
	var tapped: bool = _down_at.x >= 0 and pr.has_point(e.position) and e.position.distance_to(_down_at) < 12 * K.S
	_down_at = Vector2(-1, -1)
	if not tapped:
		return
	if _tap_mode() == "go":
		var gi := steps.map(func(s): return str(s[0])).find("gear")
		if part in ["player_list", "dm_list"] and gi > at:
			DmDock.set_pref(GEAR_LATER, "dm" if part == "dm_list" else "player")  # its gear when the list's back
		_end(_after())
	else:
		_step_aside()

func _unhandled_input(e: InputEvent) -> void:
	if _paused:
		return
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
	if popup_up(get_tree()) and not await _wait_out(0.0):  # a question first (a new character's picture)
		return
	steps = (PARTS.get(which, []) as Array).filter(func(s): return s[2] or _find(str(s[0])) != null)
	if steps.any(func(s): return str(s[0]) == "new_map"):
		steps = steps.filter(func(s): return str(s[0]) == "new_map")  # no map yet: that, the rest later
	at = 0
	if steps.is_empty():
		# Its screen isn't up, the next part's is (the gauntlet, 2026-12-15: at a hosted table, Run
		# the game went straight to the map, and the DM page's step showed over it): that part now.
		var nx := str(AFTER.get(which, ""))
		if nx != "" and (PARTS.get(nx, []) as Array).any(func(x): return _find(str(x[0])) != null):
			_part(nx)
			return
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
	DmDock.set_pref(GEAR_LATER, "")
	_end("")

func _done() -> void:
	_end(_after())

# The part waiting for its screen after this one: none, or the map's once a first map is made.
func _after() -> String:
	if part == "dm_map" and steps.any(func(s): return str(s[0]) == "new_map"):
		return "dm_map"
	return str(AFTER.get(part, ""))

# Gone at once (renamed, hidden): a screen opened by the same tap may start the next part now.
func _end(pending: String) -> void:
	DmDock.set_pref(PENDING, pending)
	_give_back()
	name = "TourDone"
	visible = false
	_root.visible = false
	set_process_input(false)
	queue_free()

# This step's tap on its control: "go", "next" or "" (stopped). Not through •••, which stands in.
func _tap_mode() -> String:
	if part == "" or at >= steps.size() or (steps[at] as Array).size() < 4:
		return ""
	var c := _find(str(steps[at][0]))
	return str(steps[at][3]) if c != null and not c.has_meta("tour_in") else ""

# The control did its thing (a roll, a tab): out of the way a moment (and while what it opened is
# open: where a number comes from), then the next step.
func _step_aside() -> void:
	if await _wait_out(1.5):
		next()

# Hidden for at least `least` seconds and while a pop-up is open; false if the tour ended meanwhile.
func _wait_out(least: float) -> bool:
	_paused = true
	_show_all(false)
	var t0 := Time.get_ticks_msec()
	while true:
		await get_tree().create_timer(0.2).timeout
		if not is_inside_tree() or is_queued_for_deletion():
			return false
		if Time.get_ticks_msec() - t0 >= least * 1000 and not popup_up(get_tree()):
			break
	_paused = false
	_show_all(true)
	return true

# A pop-up on screen (the sheet's: "No picture for your token", where a number comes from).
static func popup_up(tree: SceneTree) -> bool:
	return tree.get_nodes_in_group("cc_popup").any(func(n): return n is CanvasItem and n.is_visible_in_tree() and not n.is_queued_for_deletion())

func _show_all(on: bool) -> void:
	visible = on
	_root.visible = on

# A tap that was stopped: Next flashes, so it's plain what moves on.
var nudged := 0  # how many times (for the checks)
var _shake := 0.0  # px: the card's shake after a stopped tap

func _nudge() -> void:
	if not is_instance_valid(_next_btn):
		return
	nudged += 1
	create_tween().tween_method(func(v: float): _shake = sin(v * PI * 6.0) * 9.0 * K.S * (1.0 - v), 0.0, 1.0, 0.45)
	var tw := _next_btn.create_tween()
	for i in 2:
		tw.tween_property(_next_btn, "modulate", Color(1.7, 1.7, 1.7), 0.12)
		tw.tween_property(_next_btn, "modulate", Color.WHITE, 0.18)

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
	_next_btn = nx
	var line := str(st[1])
	var c := _find(str(st[0]))
	if c != null and c.has_meta("tour_in"):
		line = "In •••, " + line  # a narrow bar put it in the ••• menu
	var txt := K.L(line, t.fb, 16, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})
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

# The step's control on screen now (a rebuilt screen has a new one), or the ••• it went into
# (meta tour_in, ui/map_view.gd), or null.
func _find(mark: String) -> Control:
	if mark == "":
		return null
	var vp := _root.get_viewport_rect()
	var more: Control = null
	for n in get_tree().get_nodes_in_group("cc_tour"):
		if n is Control and n.is_visible_in_tree():
			var r: Rect2 = n.get_global_rect()
			if not (r.has_area() and vp.intersects(r)):
				continue
			if str(n.get_meta("tour", "")) == mark:
				return n
			if mark in (n.get_meta("tour_in", []) as Array):
				more = n
	return more

func _process(_d: float) -> void:
	if _paused:
		return
	if part == "" or steps.is_empty() or at >= steps.size():
		_root.pass_rect = Rect2()
		_place()
		return
	var c := _find(str(steps[at][0]))
	var h := c.get_global_rect() if c != null else Rect2()
	_root.pass_rect = h if _tap_mode() != "" else Rect2()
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
	_card.position = p + Vector2(_shake, 0)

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
