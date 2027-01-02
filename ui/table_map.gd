# The table's map on a phone held upright, full screen over the sheet (the sheet's ● Map button,
# ui/table_button.gd; the user's pick B, 2026-12-08). On top: a round back arrow to the sheet, the
# table's name and who's at it, and your HP (tap: the HP pad; no hold since the UI audit, 2026-12-20).
# No Leave chip here (the user, 2026-12-14: read as "leave the map"): a tap on the title (its ▾) opens
# the table's card, who's at it with Leave the table at its foot (the UI audit's #13 C, 2026-12-20).
# The host also sees who asks to join. Under it, the map
# as a picture (ui/map_still.gd) with every token and its name, yours in gold, following the table
# while it's open: pinch to zoom, drag to look around. Tap your token, then a lit square, to move it
# (the user's pick A, 2026-12-08, mockups/shots/app/portrait-move-options.png): a simple mode for
# the upright phone; the map sideways stays the full one.
#   TableMap.open(sheet, t)   # beside the sheet, under the turn order and the table's messages
extends Control

const K := preload("res://ui/kit.gd")
const TableNet := preload("res://core/table_net.gd")
const Walls := preload("res://core/walls.gd")
const TablePanel := preload("res://ui/table_panel.gd")
const Nights := preload("res://ui/nights.gd")
const Moments := preload("res://ui/moments.gd")
const BackRule := preload("res://ui/back_rule.gd")
const MapStill := preload("res://ui/map_still.gd")
const MP := preload("res://core/map_photo.gd")
const Fight := preload("res://core/fight.gd")
const Footing := preload("res://core/footing.gd")
const Opp := preload("res://core/opp.gd")
const Reminders := preload("res://core/reminders.gd")
const TargetPick := preload("res://ui/target_pick.gd")
const Rules := preload("res://core/engine.gd")
const WalkBar := preload("res://ui/walk_bar.gd")
const LightPick := preload("res://ui/light_pick.gd")
const DoorCard := preload("res://ui/door_card.gd")
const DoorHost := preload("res://ui/door_host.gd")

const GREEN := Color("#58c25f")  # the dot: at the table

var t: Dictionary
var _top: VBoxContainer  # the table's name (its card: Leave the table), who's there, your HP
var _body: Control  # the map's frame, or "no map yet"
var _pic: Control  # the picture (ui/map_still.gd), null without a map
var _key := ""
var _margin: MarginContainer
var _lift := -1.0  # how far the turn strip reaches up over the bottom (a fight)
var _quit_on_back := true

static func open(sheet: Control, theme: Dictionary) -> Control:
	var m = load("res://ui/table_map.gd").new()
	m.t = theme
	m.sheet = sheet
	var parent := sheet.get_parent()
	parent.add_child(m)
	parent.move_child(m, sheet.get_index() + 1)
	# Gone with the sheet (the phone turned sideways, the list opened). Its own method, so the
	# link goes when the screen does (a lambda kept it and logged an error later).
	sheet.tree_exiting.connect(m.close, CONNECT_ONE_SHOT)
	return m

var _pops: Control
var sheet: Control  # the sheet it covers: its HP and the HP pad (the HP chip)

# The sheet's questions and roll messages while this screen covers it (ui/sheet.gd pop_layer): over
# the map, not under it (the user, 2026-12-13, Jenna on the phone: Bonus action > Shield of Faith >
# Cast showed nothing, and ‹ found "Cast it with a higher slot?" waiting on the sheet: "the modal
# needs to be topmost of the upright mode phone map").
func pops() -> Control:
	if not is_instance_valid(_pops):
		_pops = Control.new()
		_pops.name = "Pops"
		K.full(_pops)
		_pops.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(_pops)
	elif _pops.get_index() != get_child_count() - 1:
		move_child(_pops, -1)
	return _pops

func _ready() -> void:
	K.full(self)
	mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(K.background(t))
	# Back (Android) comes back to the sheet here, instead of closing the app.
	_quit_on_back = get_tree().quit_on_go_back
	get_tree().quit_on_go_back = false
	add_to_group("cc_back_self")  # it answers Back itself (ui/back_rule.gd leaves it be)
	add_to_group("cc_table_map")  # ui/turn_ui.gd _line_wanted
	var m := MarginContainer.new()
	_margin = m
	K.full(m)
	m.add_theme_constant_override("margin_left", int(12 * K.S))
	m.add_theme_constant_override("margin_right", int(12 * K.S))
	m.add_theme_constant_override("margin_top", int(30 * K.S))
	m.add_theme_constant_override("margin_bottom", int(14 * K.S))
	add_child(m)
	var v := K.VB(10)
	m.add_child(v)
	_top = K.VB(8)
	v.add_child(_top)
	_body = K.VB(6)
	_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(_body)
	var net = TableNet.running(get_tree())
	if net != null:
		net.changed.connect(_on_changed)
		net.map_changed.connect(_on_map)
		net.light_aged.connect(_on_light_aged)
		net.turn_changed.connect(_on_turn)  # Dash while moving: more squares lit
		net.fight_changed.connect(_on_turn)
		net.sheets_changed.connect(_on_turn)  # a player's sheet: Invisible outside a fight fades its token
		net.walk_changed.connect(_on_changed)  # the DM's Turns (ui/walk_bar.gd): whose move it is
		net.walk_changed.connect(_on_turn)  # the DM's Speed: the lit squares again
		net.pace_changed.connect(_on_changed)  # your feet outside a fight: the line again
		net.fight_changed.connect(_on_changed)  # (one in the fight takes the fight's turns instead)
	if is_instance_valid(sheet) and sheet.has_signal("play_changed"):
		sheet.play_changed.connect(_hp_changed)  # a method: it lets go when this screen goes
	_on_changed()
	_on_map()

# The top: redrawn when who's there or the table's state changes. Off the table, the screen goes.
func _on_changed() -> void:
	var net = TableNet.running(get_tree())
	if net == null or net.role == "":
		queue_free()
		return
	var host: bool = net.role == "host"
	var waits: Array = net.waiting() if host else []
	var walking: bool = WalkBar.shows(net)
	var key := "%s|%s|%s|%s|%d|%s|%s" % [net.role, net.status, net.table_name, TablePanel.players_line(net), waits.size(),
		WalkBar.state_key(net) if walking else "", _hp_key()]
	if key == _key:
		return
	_key = key
	for c in _top.get_children():
		c.queue_free()
	var name := str(net.table_name) if str(net.table_name) != "" else "The table"
	var at: bool = host or str(net.status).begins_with("At ")
	var lost: bool = str(net.status).begins_with("Lost")
	var dot_col: Color = GREEN if at else (t.danger if lost else t.accent)
	var dot := K.drawn(Vector2(10, 10), func(c: Control): c.draw_circle(c.size / 2, c.size.x / 2, dot_col))
	# The name, then its ▾ beside it: as wide as the name, cut short only when the row is narrower.
	var name_l := K.L(name, t.fh, 21, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"clip": true})
	var title := K.HB(8, [K.center_v(dot), name_l, K.center_v(K.icon("chevron_down", t.accent, 14)), K.expand(K.gap(0))])
	title.name = "TableTitle"
	var ls: LabelSettings = name_l.label_settings
	var full_w: float = ls.font.get_string_size(name, HORIZONTAL_ALIGNMENT_LEFT, -1, ls.font_size).x + 2
	title.resized.connect(func():
		var room: float = title.size.x - (10 + 14 + 8 * 3) * K.S
		name_l.custom_minimum_size.x = clampf(full_w, 0.0, maxf(room, 0.0)))
	var who := TablePanel.players_line(net)
	var sub := who if at and who != "" else str(net.status)
	if host:
		sub = "Hosting" + (" · " + who if who != "" else "")
	var words := K.VB(2, [title, K.L(sub, t.fb, 13, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})])
	# The title and its line open the table's card, with Leave the table (the UI audit's #13 C).
	words.mouse_filter = Control.MOUSE_FILTER_STOP
	words.tooltip_text = "The table: who's at it, and Leave the table"
	K.on_tap(words, table_card)
	# Two buttons (the user, 2026-12-14): a round back arrow (the ‹ looked "primitive"), and your HP.
	# No Leave chip here: players read it as "leave the map" and left the table by it.
	var back := K.P({"fill": Color(t.chip.fill, 0.95), "radius": 21, "border": Color(t.accent, 0.5), "bw": 1.0}, K.glyph("back", t.text, 22), [10, 10, 10, 10])
	back.name = "Back"
	K.on_tap(back, close)
	back.mouse_filter = Control.MOUSE_FILTER_STOP
	back.tooltip_text = "Back to the sheet"
	K.tour(back, "map_back")  # the intro tour's map part (ui/tour.gd)
	var bar := K.HB(10, [K.center_v(back), K.expand(words)])
	var hpc := _hp_chip()
	if hpc != null:
		bar.add_child(K.center_v(hpc))
	_top.add_child(bar)
	for w in TablePanel.waiting(net, t) if host else []:
		_top.add_child(w)
	if walking:
		var wp := K.P(WalkBar.box_style(net, t, 12), WalkBar.row(net, t, false, func(c: int, r: int): _put_back(Vector2i(c, r))), [12, 6, 12, 6])
		wp.name = "WalkPanel"
		_top.add_child(wp)

# The map: the picture follows the tokens; a map put up (or taken down) swaps the frame.
func _on_map() -> void:
	var net = TableNet.running(get_tree())
	if net == null:
		return
	_on_changed()  # your steed beside you now, or not: its button on the walking line
	var mine := _mine(net)
	if is_instance_valid(_pic):
		_pic.picked = mine
		if _pic.renew(net):
			_light_put(net)
			return
	for c in _body.get_children():
		c.queue_free()
	_pic = MapStill.make(net, net.ch, t, mine)
	if _pic == null:
		var msg := ("The table's map is on the way." if net.map_there == true else "The DM hasn't put a map on the table yet.") if str(net.status).begins_with("At ") or net.role == "host" else str(net.status)
		var l := K.L(msg, t.fb, 15, t.text2, HORIZONTAL_ALIGNMENT_CENTER, {"wrap": true})
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.size_flags_vertical = Control.SIZE_SHRINK_CENTER  # the middle of the frame, across its width
		var empty := K.P({"fill": Color(t.bg.fill2, 0.6), "radius": 12, "border": Color(t.text2, 0.3), "bw": 1.0}, l, [20, 20, 20, 20])
		empty.size_flags_vertical = Control.SIZE_EXPAND_FILL
		_body.add_child(empty)
		return
	_pic.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_pic.tapped.connect(_on_tap)
	_pic.sight_changed.connect(func(): _light_put(TableNet.running(get_tree())))  # (the button says Darkvision while nothing's lit)
	_moving = false
	# Dash, at the map's bottom right while you move on your turn with the Action free (the
	# strip is folded then): the same as the Action list's Dash, and more squares light at once.
	_dash = TablePanel.chip(t, "Dash", _dash_now)
	_dash.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	_dash.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_dash.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_dash.position -= Vector2(10, 10) * K.S
	_dash.visible = false
	_pic.add_child(_dash)
	_light_put(net)
	var frame := K.P({"fill": Color(0, 0, 0, 0), "radius": 10, "border": Color(t.text2, 0.4), "bw": 1.5}, _pic, [0, 0, 0, 0])
	frame.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body.add_child(frame)
	_body.add_child(K.L("Tap your token (in gold) to move it. Pinch to zoom, drag to look around.", t.fb, 12, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	_tour.call_deferred()

# The intro tour's map part (ui/tour.gd), the first time there's a map here, if the tour waits for it.
func _tour() -> void:
	if is_inside_tree() and is_visible_in_tree():
		load("res://ui/tour.gd").at_table_map(get_tree(), t)

# ---------- your HP: a tap, the HP pad ----------
# A hold was Take a rest, hidden and nothing to do with HP; Rest is on the sheet's header (the UI
# audit's odd controls, 2026-12-20: mockups/shots/app/ui-audit-odd-controls.jpg, row 6).

func _hp() -> Dictionary:
	if not is_instance_valid(sheet) or not (sheet.get("s") is Dictionary):
		return {}
	var hp = sheet.s.get("hitPoints")
	return hp if hp is Dictionary and int(hp.get("max", 0)) > 0 else {}

func _hp_key() -> String:
	var hp := _hp()
	return "%d/%d/%d" % [int(hp.current), int(hp.max), int(hp.get("temp", 0))] if not hp.is_empty() else ""

func _hp_chip() -> Control:
	var hp := _hp()
	if hp.is_empty():
		return null
	var row := K.HB(6, [K.center_v(K.glyph("hp", t.danger, 17)), K.center_v(K.L(str(int(hp.current)), t.fn, 18, t.text)),
		K.center_v(K.L("/ %d" % int(hp.max), t.fb, 13, t.text2))])
	if int(hp.get("temp", 0)) > 0:
		row.add_child(K.center_v(K.L("+%d" % int(hp.temp), t.fb, 13, t.success)))
	var c := TablePanel.chip_of(t, row, _hp_pad, false)
	c.name = "HpChip"
	K.tour(c, "map_hp")
	c.tooltip_text = "Hit points: tap to change them"
	return c

func _hp_pad() -> void:
	if is_instance_valid(sheet):
		load("res://ui/hp_pad.gd").open(get_tree(), t, sheet.ch, sheet._hp_pad_done)

func _hp_changed() -> void:
	_on_changed()  # the key has the HP in it: redrawn only when it changed
	if is_instance_valid(_pic):
		_pic.queue_redraw()  # your token: down or up again (Antigravity's review, 2026-12-16)

# ---------- your light: a torch from your gear (ui/light_pick.gd) ----------

var _light: Control  # the Light button, at the map's bottom left (Dash is at its right)

# Put again on every change: shown where it's dim or dark or while you carry a light, gold while lit.
func _on_light_aged() -> void:
	_light_put(TableNet.running(get_tree()))

func _light_put(net) -> void:
	_light_chip(net)
	_beam_put(net)

func _light_chip(net) -> void:
	if is_instance_valid(_light):
		_light.queue_free()
	_light = null
	if net == null or not is_instance_valid(_pic):
		return
	var me := my_token(net)
	if not LightPick.wanted(net, net.host_rec(), me):
		return
	var lit := Walls.token_light(me)
	var holder := {}
	var c := TablePanel.chip_of(t, LightPick.content(t, lit, _pic._vision, "Darkvision", LightPick.left(net.ch, lit)), func():
		var n = TableNet.running(get_tree())
		var b: Control = holder.get("c")
		if n != null and is_instance_valid(b):
			LightPick.tap(self, t, n.ch, n, b.get_global_rect(), lit, func(): _light_put(n)), lit != "")
	holder["c"] = c
	c.name = "LightChip"
	K.tour(c, "map_light")
	c.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	c.grow_vertical = Control.GROW_DIRECTION_BEGIN
	c.position += Vector2(10, -10) * K.S
	_pic.add_child(c)
	_light = c

# ---------- your Moonbeam, your Flaming Sphere: the button over the Light one, then a tap where it goes (core/lying.gd go) ----------

const Lying := preload("res://core/lying.gd")
const Landing := preload("res://core/landing.gd")
const SpellWalls := preload("res://core/spell_walls.gd")
var _into := Vector2i(-1, -1)  # the square in a Wall of Fire they were warned about
var _beam: Control
var _beaming := false:
	set(v):
		_beaming = v
		_step_aside()

func _beam_put(net) -> void:
	if is_instance_valid(_beam):
		_beam.queue_free()
	_beam = null
	var e: Dictionary = Lying.mine_to_move(net) if net != null and is_instance_valid(_pic) else {}
	if e.is_empty():
		if _beaming:
			_stop()
		return
	var c := TablePanel.chip(t, "Move " + str(e.name), _beam_start)
	c.name = "BeamChip"
	c.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	c.grow_vertical = Control.GROW_DIRECTION_BEGIN
	c.position += Vector2(10, -58 if is_instance_valid(_light) else -10) * K.S
	_pic.add_child(c)
	_beam = c

func _beam_start() -> void:
	var net = TableNet.running(get_tree())
	var e: Dictionary = Lying.mine_to_move(net)
	if e.is_empty() or _beaming:
		_stop()
		return
	var why: String = Lying.stuck(net, e, Lying.spot(e))
	_stop()
	if why != "":
		net.say("turn", why, net.read_secs(why))
		return
	_beaming = true
	_pic.banner = "Tap where %s goes%s" % [str(e.name), " · " + Lying.price(e) if net.in_fight() and not net.my_entry().is_empty() else ""]
	_pic.queue_redraw()

func _beam_go(net) -> void:
	var e: Dictionary = Lying.mine_to_move(net)
	_stop()
	var why: String = Lying.go(net, e, Lying.to_at(e, _pic.squares_at(_pic.last_tap))) if not e.is_empty() else ""
	if why != "":
		net.say("turn", why, net.read_secs(why))

# ---------- moving your token: tap it, then a lit square ----------

var _moving := false:
	set(v):
		_moving = v
		_step_aside()

# Your token picked up, or a spell of yours on its way: your turn's bar folds, so the map has its room, and opens
# again after (ui/turn_ui.gd _folded).
var _asides := false

func _step_aside() -> void:
	var on := _moving or _beaming
	if on != _asides and is_inside_tree():
		_asides = on
		get_tree().call_group("cc_turn_ui", "step_aside", on)

var _reach := {}  # the squares lit: Vector2i → true
var _free := false  # any square (out of a fight, or not your turn)
var _dash: Control  # the Dash button on the map, while moving on your turn

# Dash with your Action: your speed again this turn (the turn strip counts it the same way).
func _dash_now() -> void:
	var net = TableNet.running(get_tree())
	if net == null or not net.is_my_turn():
		return
	net.turn_use("action", "Dash")  # turn_changed: the squares light again (_on_turn)
	if _moving and is_instance_valid(_pic):
		_start(net, true)  # and the view takes the bigger area in

# This device's own token on the table's map (the record itself, not the picture's copy).
static func my_token(net) -> Dictionary:
	for tk in net.table_tokens():
		if tk is Dictionary and (tk.get("me", false) or str(tk.get("owner", "")) == TableNet.device_id()):
			return tk
	return {}

# The steed you ride: a tap on it picks up the two of you.
static func _my_steed(net, tk: Dictionary) -> bool:
	var Steed = load("res://core/steed.gd")
	return Steed.riding(net.ch) and str(tk.get("id", "-")) == str(Steed.of(net.ch).get("id", ""))

func _on_tap(at: Vector2i, tk: Dictionary) -> void:
	var net = TableNet.running(get_tree())
	if _beaming and net != null and is_instance_valid(_pic):
		_beam_go(net)
		return
	var me := my_token(net) if net != null else {}
	if me.is_empty() or not is_instance_valid(_pic):
		return
	var from := Vector2i(int(me.c), int(me.r))
	if not _moving:
		if tk.is_empty() and not net.is_dm():
			# A door: its card, as on the map sideways (the user's test, 2026-12-21: "can't tap to open
			# a door on phone upright map mode?"). Before their arrow, which lies over the door they face.
			var host = DoorHost.make(self, _pic, t, net.ch)
			var k: int = DoorCard.door_near(host, _pic.last_tap)
			if k >= 0:
				DoorCard.open(host, k)
				return
		if _pic.on_arrow():
			net.face_me(load("res://core/look.gd").facing(me) + 45)
		elif str(tk.get("id", "")) != "" and (str(tk.get("id", "")) == str(me.get("id", "")) or _my_steed(net, tk)):
			_start(net, true)
		return
	var go := at != from and (_reach.has(at) or (_free and _can_stand(net, at, me)))
	# Out of a fight too, walls and closed doors stand in the way, as on the map sideways (ui/map_view.gd
	# _drop; Antigravity's review, 2026-12-11: a phone walked into a locked room).
	var walled: bool = go and _free and not _reach.has(at) and not _walk_ok(net, from, at, me)
	if walled:
		go = false
	var taken: bool = go and not Fight.in_the_way(_here(net), me, at).is_empty()  # by one you don't see (_can_stand)
	if taken:
		go = false
		net.say("walls", "Someone's there already: you can't stop on the same square.", 3)
	# A wall spell in the way (core/spell_walls.gd): a solid one stops you, into any other a second tap goes.
	var jp: Dictionary = net.jump_now()
	if not go and not taken and at != from and jp.get("sight", false) and not net.is_dm() and Fight.squares_between(from, at) * MP.feet(net.host_rec()) <= int(jp.ft) and _can_stand(net, at, me):
		# It goes on waiting: another square can be tapped. The same one again walks there, or lets it go off your turn.
		var walks: bool = net.act_block("move") == ""
		if _into != at:
			_into = at
			net.say("walls", Landing.said(str(jp.what)) + (" Tap there again to walk." if walks else " Tap there again to let it go."), 6.0)
			return
		_into = Vector2i(-1, -1)
		net.jump_done()
		_stop()
		if walks:
			_start(net, false)
			_on_tap(at, tk)
		return
	var sw: Dictionary = SpellWalls.meets(net, net.host_rec(), from, at, _pic._span(me), not jp.is_empty() and not jp.get("walk", false), net.flying(Fight.turn_kit(net.ch, Rules.compute(net.ch)))) if go else {}
	if sw.size() and (_into != at or sw.solid):
		var words := str(sw.say).left(1).to_upper() + str(sw.say).substr(1) + ("" if sw.solid else " Tap there again to go in.")
		net.say("walls", words, net.read_secs(words))
		if not sw.solid:
			_into = at
			return
		go = false
	_into = Vector2i(-1, -1)
	_stop()  # a tap anywhere else (yourself too) stops
	if walled:
		net.say("walls", "A wall or a closed door is in the way.", 3)
	if not go:
		return
	if net.move_why(from, at, MP.feet(net.host_rec())) != "":
		# Someone else's turn, or the DM's Freeze: no move, the banner says why (the turn lock, the
		# user's pick A, 2026-12-12; it was "Move anyway?").
		net.say("turn", net.act_block("move"), 3.0)
		return
	_move_to(net, me, at)
	if sw.has("id") and Vector2i(int(me.get("c", -1)), int(me.get("r", -1))) == at:
		load("res://ui/wall_burn.gd").go(get_tree(), t, net, str(sw.id), str(me.get("id", "")))

# Picks your token up: on your turn in a fight, the squares you can still reach light up (the
# turn's walking, Dash and flying, as the map sideways counts them) and the view takes them in.
func _start(net, zoom: bool) -> void:
	var me := my_token(net)
	if me.is_empty():
		return
	if not _moving:
		_up_for = _now_for(net)
	_moving = true
	_reach = {}
	_free = true
	var from := Vector2i(int(me.c), int(me.r))
	var rec: Dictionary = net.host_rec()
	var text := "Tap where to go · tap yourself to stop"
	var jp: Dictionary = net.jump_now()
	if not jp.is_empty():
		# A teleport (core/in_app.gd: Misty Step): any free square within its feet, no feet spent.
		_free = false
		var n := int(jp.ft) / maxi(1, MP.feet(rec))
		text = "%s · tap a lit square, up to %d ft" % [str(jp.what), int(jp.ft)]
		var g: Dictionary = rec.get("grid", {}) if rec.get("grid") is Dictionary else {}
		var hi := Vector2i(int(g.get("across", 0)) - 1, int(g.get("down", 0)) - 1)
		var walls: Array = Walls.of(rec) if jp.get("walk", false) else []  # a readied move goes round them
		var foot := _footing(net, me) if jp.get("walk", false) else {}
		if foot.size():
			n = int(net.ready_walk_ft()) / maxi(1, MP.feet(rec))
		var rounds: bool = walls.size() > 0 or foot.size() > 0
		var can: Dictionary = Walls.reach(walls, from, n, hi.x + 1, hi.y + 1, 1, {}, foot) if rounds else {}
		if jp.get("sight", false) and not net.is_dm():  # Misty Step: only where you see (core/landing.gd)
			rounds = true
			can = Landing.mine(net, rec, _here(net), me, int(jp.ft), Rules.compute(net.ch))
		for x in range(maxi(0, from.x - n), (mini(hi.x, from.x + n) if hi.x >= 0 else from.x + n) + 1):
			for y in range(maxi(0, from.y - n), (mini(hi.y, from.y + n) if hi.y >= 0 else from.y + n) + 1):
				var q := Vector2i(x, y)
				if q != from and _can_stand(net, q, me) and (not rounds or can.has(q)):
					_reach[q] = true
		if _reach.is_empty() and jp.get("sight", false):
			text = "%s · no square in sight to go to" % str(jp.what)
		if zoom and n > 0:
			_pic.show_squares(from - Vector2i(n, n), from + Vector2i(n, n))
		_set_dash(false)
	elif net.in_fight() and net.is_my_turn():
		_free = false
		var tu: Dictionary = net.my_turn()
		var ml: Array = load("res://ui/turn_ui.gd").move_left(tu, Fight.turn_kit(net.ch, Rules.compute(net.ch)), net.ch)
		var n: int = int(ml[0]) / net.step_cost() / maxi(1, MP.feet(rec))
		var mode := str(tu.get("mode", "walk"))
		var along: Array = load("res://core/reminders.gd").drags(net, net.my_entry(), Vector2i(-1, -1), load("res://ui/fx/map_shade.gd").hidden_ids(rec, false, load("res://ui/fx/map_shade.gd").darkvision(net.ch), load("res://core/veils.gd").of_sheet(net.ch)) if net.role != "" and not net.is_dm() else {})
		var how: String = "Dragging " + load("res://core/reminders.gd").names(along) if along.size() else ("Crawl" if load("res://core/play.gd").has_condition(net.ch, "Prone") else mode.capitalize())
		text = "%s · %d ft left · tap a lit square" % [how, int(ml[0])] if n > 0 else "No movement left this turn"
		var walls: Array = Walls.of(rec)  # round the walls and closed doors (core/walls.gd)
		var gw: Dictionary = rec.get("grid", {}) if rec.get("grid") is Dictionary else {}
		var foot := _footing(net, me)  # rough ground, an enemy in the way (core/footing.gd)
		if foot.size() and net.is_my_turn():
			n = _raw_feet(net) / maxi(1, MP.feet(rec))
		var rounds: bool = walls.size() > 0 or foot.size() > 0
		var can: Dictionary = Walls.reach(walls, from, n, int(gw.get("across", 0)), int(gw.get("down", 0)), 1, {}, foot) if rounds else {}
		for dx in range(-n, n + 1):
			for dy in range(-n, n + 1):
				var q := from + Vector2i(dx, dy)
				if q != from and _can_stand(net, q, me) and (not rounds or can.has(q)):
					_reach[q] = true
		if zoom and n > 0:
			_pic.show_squares(from - Vector2i(n, n), from + Vector2i(n, n))
		var free_action: bool = not tu.get("action", false) and int(tu.get("attacks", 0)) == 0
		if is_instance_valid(_dash):
			var speed := int(Fight.turn_kit(net.ch, Rules.compute(net.ch)).get(mode, 0))
			_set_dash(free_action, "Dash · +%d ft" % speed if speed > 0 else "Dash")
	elif net.pace_counts() and net.act_block("move") == "":
		# The DM's Speed outside a fight (core/table_net.gd pace): up to your speed, round the walls.
		_free = false
		var left: int = net.free_left(Fight.turn_kit(net.ch, Rules.compute(net.ch)))
		var n := left / maxi(1, MP.feet(rec))
		text = "Walk · %d ft left · tap a lit square" % left if n > 0 else "No movement left: Done, or Reset"
		var walls: Array = Walls.of(rec)
		var gw: Dictionary = rec.get("grid", {}) if rec.get("grid") is Dictionary else {}
		var foot := _footing(net, me)  # rough ground, an enemy in the way (core/footing.gd)
		if foot.size() and net.is_my_turn():
			n = _raw_feet(net) / maxi(1, MP.feet(rec))
		var rounds: bool = walls.size() > 0 or foot.size() > 0
		var can: Dictionary = Walls.reach(walls, from, n, int(gw.get("across", 0)), int(gw.get("down", 0)), 1, {}, foot) if rounds else {}
		for dx in range(-n, n + 1):
			for dy in range(-n, n + 1):
				var q := from + Vector2i(dx, dy)
				if q != from and _can_stand(net, q, me) and (not rounds or can.has(q)):
					_reach[q] = true
		if zoom and n > 0:
			_pic.show_squares(from - Vector2i(n, n), from + Vector2i(n, n))
		_set_dash(false)
	elif net.in_fight() and not net.my_entry().is_empty():
		text = "Not your turn"
	# Grappled, Restrained, Unconscious… (core/play.gd speed_zero; riding: core/steed.gd stuck): no squares, and why. A teleport
	# (Misty Step) still goes: speed 0 doesn't stop it.
	var stuck: String = "" if net.is_dm() else load("res://core/steed.gd").stuck(net.ch)  # the DM is never stopped
	if stuck != "" and jp.is_empty():
		_reach = {}
		_free = false
		_set_dash(false)
		text = "%s: you can't move" % stuck
	_pic.lit = _reach
	_pic.lit_fly = net.in_fight() and net.is_my_turn() and str(net.my_turn().get("mode", "walk")) == "fly"
	_pic.banner = text
	_pic.queue_redraw()

func _set_dash(on: bool, text := "Dash") -> void:
	if not is_instance_valid(_dash):
		return
	_dash.visible = on
	var ls := _dash.find_children("*", "Label", true, false)
	if ls.size():
		(ls[0] as Label).text = text

func _stop() -> void:
	_moving = false
	_beaming = false
	_reach = {}
	_set_dash(false)
	if is_instance_valid(_pic):
		_pic.lit = {}
		_pic.banner = ""
		_pic.queue_redraw()

# Whose turn or move it was when the token was picked up: put down when that passes, or your next turn began with the
# bar still folded (the review, 2027-01-02). Not with a teleport or a readied move waiting for its square.
var _up_for := ""

static func _now_for(net) -> String:
	return "%s/%s" % [net._turn_key(), net.waits_key()]

func _on_turn() -> void:
	var net = TableNet.running(get_tree())
	if _moving and net != null and _up_for != _now_for(net) and net.jump_now().is_empty():
		_stop()
	if _moving and net != null and is_instance_valid(_pic):
		_start(net, false)
	elif is_instance_valid(_pic):
		_pic.queue_redraw()  # a condition changed (Invisible: its token fades)

# A walk from one square to another round the walls and closed doors (core/walls.gd); the DM's
# device walks anywhere.
func _walk_ok(net, from: Vector2i, to: Vector2i, me: Dictionary) -> bool:
	var rec: Dictionary = net.host_rec()
	var walls: Array = Walls.of(rec)
	if walls.is_empty() or net.is_dm():
		return true
	var g: Dictionary = rec.get("grid", {}) if rec.get("grid") is Dictionary else {}
	return Walls.walk_steps(walls, from, to, int(g.get("across", 0)), int(g.get("down", 0)), _pic._span(me) if is_instance_valid(_pic) else 1) >= 0

# Who stands on the map: on the host's, not a player who isn't at the table (ui/map_still.gd doesn't draw them; the map
# sideways has them on its bench).
static func _here(net) -> Array:
	return net.table_tokens().filter(func(tk): return not (tk is Dictionary) or net.present(tk)) if net.role == "host" else net.table_tokens()

# What the ground costs your token and whose squares are closed to it (core/footing.gd), as the map sideways has it.
func _footing(net, me: Dictionary, at := Vector2i(-1, -1)) -> Dictionary:
	var hide := {}
	if not net.is_dm() and is_instance_valid(_pic):
		for tk in _pic._hid:
			hide[str(tk.get("id", ""))] = true
	var fought: bool = net.is_my_turn() or net.jump_now().get("walk", false)
	return Footing.priced(Footing.of(net, net.host_rec(), me, _here(net), hide, net.flying(Fight.turn_kit(net.ch, Rules.compute(net.ch)))),
		net.step_cost(at) if fought else 1, net.step_cost(at, true) if fought else 2)

# This turn's feet, not divided by what a square costs.
func _raw_feet(net) -> int:
	return int(load("res://ui/turn_ui.gd").move_left(net.my_turn(), Fight.turn_kit(net.ch, Rules.compute(net.ch)), net.ch)[0])

# The walk there as its feet count it: core/walls.gd walk's {steps, rough, cost}; shut off (the DM walks anywhere): straight.
func _way(net, me: Dictionary, was: Vector2i, at: Vector2i) -> Dictionary:
	var rec: Dictionary = net.host_rec()
	var g: Dictionary = rec.get("grid", {}) if rec.get("grid") is Dictionary else {}
	var w := Walls.walk(Walls.of(rec), was, at, int(g.get("across", 0)), int(g.get("down", 0)), 1, {}, _footing(net, me, at))
	return w if w.size() else {"steps": Fight.squares_between(was, at), "rough": 0}

# The squares of that walk, for whose reach it leaves.
func _path(net, me: Dictionary, was: Vector2i, at: Vector2i) -> Array:
	var g: Dictionary = net.host_rec().get("grid", {}) if net.host_rec().get("grid") is Dictionary else {}
	return Walls.walk_path(Walls.of(net.host_rec()), was, at, int(g.get("across", 0)), int(g.get("down", 0)), 1, {}, _footing(net, me, at))

# On the map, and nobody else there (core/fight.gd in_the_way: the same rule as the map's drag).
func _can_stand(net, q: Vector2i, me: Dictionary) -> bool:
	var g: Dictionary = net.host_rec().get("grid", {}) if net.host_rec().get("grid") is Dictionary else {}
	if q.x < 0 or q.y < 0 or (int(g.get("across", 0)) > 0 and q.x >= int(g.across)) or (int(g.get("down", 0)) > 0 and q.y >= int(g.down)):
		return false
	# One this player doesn't see leaves its square lit, or the gap would tell (_on_tap says someone's there).
	var hid: Array = _pic._hid.map(func(tk): return str(tk.get("id", ""))) if is_instance_valid(_pic) else []
	return Fight.in_the_way(_here(net).filter(func(tk): return not (tk is Dictionary and str(tk.get("id", "")) in hid)) if hid.size() else _here(net), me, q).is_empty()

# The move, as the map sideways makes it: this device's map, the turn's feet, and the table told.
func _move_to(net, me: Dictionary, at: Vector2i) -> void:
	var rec: Dictionary = net.host_rec()
	var was := Vector2i(int(me.c), int(me.r))
	if Opp.waits(net):
		net.say("turn", "Waiting for the DM: an opportunity attack?", 3.5)
		return
	# Leaving an enemy's reach: it stops on the last square in it, and the DM is asked (core/opp.gd, as the map sideways).
	var hides := TargetPick.hides_of(TargetPick.table_toks(get_tree()))
	var opp := {}
	if net.in_fight() and str(me.get("id", "")) != "" and Opp.my_walk(net):
		opp = Opp.leaving(net, rec, me, was, at, {"mine": true, "steps": _path(net, me, was, at), "ground": _footing.bind(net, me, at), "hid": load("res://core/hide.gd").on_token(me, net, net.ch),
			"hides": func(k: int) -> bool: return hides.is_valid() and hides.call(str(rec.tokens[k].get("id", ""))), "done": Opp.let_go(net, me, was)})
		if opp.stop.has("s"):
			at = opp.stop.at
			if at == was:
				Opp.stopped(net, me, opp.stop)
				return
	var jp: Dictionary = net.jump_now()
	if jp.get("walk", false):  # a readied move, paid for first (as ui/map_view.gd has it): rough ground can cost more than is left
		var rw := _way(net, me, was, at)
		if not net.ready_walk(int(rw.steps) * MP.feet(rec), at, int(rw.rough) * MP.feet(rec)):
			net.say("turn", "That's farther than this move: %d ft." % int(jp.ft), 4.0)
			return
	net.free_start()  # Speed: the move begins where it stands (a DM's drag seen) before it goes
	var way := _way(net, me, was, at)
	me.c = at.x
	me.r = at.y
	MP.touch(rec)
	net._saved()
	var file := MP.map_file(rec)
	if net.role == "host":
		net.tokens_changed(rec)
	elif net.is_dm():
		net.dm_tokens(file, rec.get("tokens", []))
	else:
		net.move_mine(file, at.x, at.y)
	if jp.get("walk", false):
		pass  # (counted above)
	elif not jp.is_empty() and Fight.squares_between(was, at) * MP.feet(rec) <= int(jp.ft):
		load("res://ui/fx/spell_fx.gd").jumped(net, me, was, at, str(jp.get("what", "")))
		net.jump_done(true)  # a teleport: no feet spent
	elif net.is_my_turn() or net.pace_counts():
		if net.is_my_turn():
			net.turn_moved(int(way.steps), MP.feet(rec), at, int(way.rough))
		else:
			net.free_moved(int(way.steps), MP.feet(rec), int(way.rough))  # the DM's Speed
	var fear := Reminders.fear_said(net, me, was, true, hides)
	if fear != "":
		net.say("turn", fear, 5.0)
	for f in opp.get("quiet", []):
		Opp.ask(net, me, f, true)
	if opp.get("stop", {}).has("s"):
		Opp.stopped(net, me, opp.stop)
	net.map_changed.emit()  # this picture and the sheet's map

# Reset outside a fight (ui/walk_bar.gd): your token back where the move started, no feet counted.
func _put_back(at: Vector2i) -> void:
	if put_back(TableNet.running(get_tree()), at):
		_stop()

# Your token back on a square, no feet counted, the table told: Reset outside a fight, and the turn
# strip's ↺ Reset with no wide map on screen (a phone held upright: the user's test, 2026-12-20,
# "resets movement, does NOT move the token back"). False with no token of yours.
static func put_back(net, at: Vector2i) -> bool:
	var me := my_token(net) if net != null else {}
	if me.is_empty():
		return false
	me.c = at.x
	me.r = at.y
	var rec: Dictionary = net.host_rec()
	MP.touch(rec)
	net._saved()
	if net.role == "host":
		net.tokens_changed(rec)
	elif net.is_dm():
		net.dm_tokens(MP.map_file(rec), rec.get("tokens", []))
	else:
		net.move_mine(MP.map_file(rec), at.x, at.y)
	net.map_changed.emit()
	return true

# This device's own token, drawn in gold: {id: true}.
static func _mine(net) -> Dictionary:
	for tk in net.table_tokens():
		if tk is Dictionary and str(tk.get("id", "")) != "" and (tk.get("me", false) or str(tk.get("owner", "")) == TableNet.device_id()):
			return {str(tk.id): true}
	return {}

func close() -> void:
	# A teleport waiting for its square (Misty Step) goes with the Map: Back is "not now".
	var net = TableNet.running(get_tree()) if is_inside_tree() else null
	if net != null:
		net.jump_done()
	if not is_queued_for_deletion():
		queue_free()

# The screen that's open beside this sheet, or null.
# Move first (ui/target_pick.gd: your target out of reach; the user, 2026-12-09: "the first move in
# the phone mode should offer the peg board map"): the Map screen open, your peg picked up, the
# squares you can still reach lit.
static func move_now(sheet: Control, theme: Dictionary) -> Control:
	var m: Control = open_by(sheet)
	if m == null:
		m = open(sheet, theme)
	for k in 30:  # the picture comes with the table's map
		if not is_instance_valid(m) or is_instance_valid(m._pic):
			break
		await m.get_tree().process_frame
	var net = TableNet.running(m.get_tree()) if is_instance_valid(m) and m.is_inside_tree() else null
	if net != null and is_instance_valid(m._pic) and (not m._moving or not net.jump_now().is_empty()):
		m._start(net, true)  # a teleport waiting (Misty Step): its squares, even while walking
	return m

static func open_by(sheet: Control) -> Control:
	var parent := sheet.get_parent() if is_instance_valid(sheet) else null
	if parent != null:
		for c in parent.get_children():
			if c.get_script() == load("res://ui/table_map.gd") and not c.is_queued_for_deletion():
				return c
	return null

func _exit_tree() -> void:
	get_tree().quit_on_go_back = _quit_on_back
	get_tree().call_group("cc_turn_ui", "step_aside", false)

func _notification(what: int) -> void:
	# Not while a question is up over it (who's it for, who's in it): Back cancels that one.
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and not BackRule.modal_up(get_tree()) and BackRule.once(self):
		_back()

# The window on top over the map closes first, as a tap beside it does: the sheet's question here
# (pops), the turn order's card, the roll pad (ui/back_rule.gd). Only ones over the map: one left
# open on the sheet under it isn't on screen, and the turn order's card is drawn over pops
# (Antigravity's review, 2026-12-14).
func _back() -> void:
	if not BackRule.close_top(get_tree(), self):
		close()

# In a fight the turn strip sits over the bottom of the screen: the map and its hint stay above it.
func _process(_d: float) -> void:
	var area := get_global_rect()
	var top := INF
	for tu in get_tree().get_nodes_in_group("cc_turn_ui"):
		if tu.has_method("covered_top") and tu.is_visible_in_tree():
			top = minf(top, tu.covered_top(area))
	var lift := maxf(0.0, area.end.y - top) if top < INF else 0.0
	if lift != _lift:
		_lift = lift
		_margin.add_theme_constant_override("margin_bottom", int(14 * K.S + lift))

func _unhandled_input(ev: InputEvent) -> void:
	# As Back: not while a window is up over it (Wild Shape, a light, the tour), which Escape
	# would close the map under (Antigravity's review, 2026-12-13).
	if ev is InputEventKey and ev.pressed and ev.keycode == KEY_ESCAPE and not BackRule.modal_up(get_tree()):
		get_viewport().set_input_as_handled()
		_back()

# The title's card: the table, who's at it, and Leave the table (Stop hosting for the host) in red
# at its foot; Back to the map, a tap beside it or the phone's Back keep the table. One card, not
# a card then a question: it's reached by a tap on the table's own name, and says what it ends.
# With the sheet's questions (pops), so Back closes it first and keeps the map (Antigravity's
# review, 2026-12-13).
func table_card() -> void:
	var net = TableNet.running(get_tree())
	if net == null or net.role == "":
		return
	var host: bool = net.role == "host"
	var name := str(net.table_name) if str(net.table_name) != "" else "The table"
	var who := TablePanel.players_line(net)
	var line := ("At the table: " + who) if who != "" else str(net.status)
	line += "\n" + ("Stop hosting lets everyone go. Your map and tokens stay on this device." if host
		else "Leaving keeps your map and tokens on this device. Join again any time.")
	var over := {}  # the card, for its rows to close
	var shut := func():
		if is_instance_valid(over.get("dim")):
			over.dim.queue_free()
	var rows := [Moments.row(t, func():
			shut.call()
			Moments.open(get_tree(), t, net)),
		Nights.row(t, net, net.ch, func():
			shut.call()
			Nights.open(get_tree(), t, net, net.ch))]
	var dim: Control = TablePanel.ask(pops(), t, name, line, "Back to the map", "Stop hosting" if host else "Leave the table", func():
		var n = TableNet.running(get_tree()) if is_inside_tree() else null
		if n != null:
			n.stop(), true, rows)
	over["dim"] = dim
	dim.name = "TableCard"
	dim.add_to_group("cc_popup")
