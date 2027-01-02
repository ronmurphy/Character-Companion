# The battle map on a tablet (mockups/shots/app/tablet-map-options.png, the user's pick
# 2026-12-05: docked → a Map tab beside Spells; floating → the map fills the screen behind the
# sheet; rail → the map beside a wider rail). One of the character's saved maps (ch.maps, made
# by ui/map_photo.gd, the same on every device through core/plasma_link.gd sync_maps), with
# tokens that snap to its squares. Drag the map to move it, pinch (or the mouse wheel) to zoom;
# drag a token to move it, tap it for Rename and Remove.
# A token: {name, color ("#rrggbb"), c, r (the square, from the grid's first square), me?}.
extends Control

const K := preload("res://ui/kit.gd")
const MP := preload("res://core/map_photo.gd")
const MapPack := preload("res://core/map_pack.gd")
const U := preload("res://core/util.gd")
const Portraits := preload("res://core/portraits.gd")
const TableNet := preload("res://core/table_net.gd")
const SpellFx := preload("res://ui/fx/spell_fx.gd")
const AttackFx := preload("res://ui/fx/attack_fx.gd")
const Area := preload("res://core/area.gd")
const Walls := preload("res://core/walls.gd")
const Monsters := preload("res://core/monsters.gd")
const Edition := preload("res://core/edition.gd")
const DmCard := preload("res://ui/dm_card.gd")
const Reminders := preload("res://core/reminders.gd")
const Bodies := preload("res://core/bodies.gd")
const BagCard := preload("res://ui/bag_card.gd")
const DmDock := preload("res://ui/dm_dock.gd")
const DmStrip := preload("res://ui/dm_strip.gd")
const Clock := preload("res://core/clock.gd")
const ClockCard := preload("res://ui/clock_card.gd")
const DmRail := preload("res://ui/dm_rail.gd")
const LootPage := preload("res://ui/loot_page.gd")
const NpcPage := preload("res://ui/npc_page.gd")
const MapNotes := preload("res://ui/map_notes.gd")
const Furnish := preload("res://ui/map_furnish.gd")
const Fight := preload("res://core/fight.gd")
const Footing := preload("res://core/footing.gd")
const Opp := preload("res://core/opp.gd")
const TablePanel := preload("res://ui/table_panel.gd")
const MapMenu := preload("res://ui/map_menu.gd")
const Checks := preload("res://core/checks.gd")
const DoorCard := preload("res://ui/door_card.gd")
const MonsterNames := preload("res://core/monster_names.gd")
const MapPrep := preload("res://core/map_prep.gd")
const EncPlace := preload("res://ui/enc_place.gd")
const Textures3D := preload("res://ui/textures_3d.gd")
const FightPick := preload("res://ui/fight_pick.gd")
const FightChips := preload("res://ui/fight_chips.gd")
const WalkBar := preload("res://ui/walk_bar.gd")
const NameTags := preload("res://ui/name_tags.gd")
const ClashTags := preload("res://ui/clash_tags.gd")
const MapView3D := preload("res://ui/map_view_3d.gd")
const DiceHand := preload("res://ui/dice_hand.gd")
const Nights := preload("res://ui/nights.gd")
const Moments := preload("res://ui/moments.gd")

const COLORS := ["#d94f4f", "#4f8fd9", "#4fb36b", "#d9a84f", "#9b5fd0", "#e07bb5", "#5fc9c9", "#e0e0e0"]

var ch: Dictionary
var t: Dictionary
signal tapped(tk: Dictionary)  # a tap (not a drag) on the map: the token tapped, or {}
var on_save: Callable    # the record changed (tokens): save the character
var on_new: Callable     # "Map from a photo"
var on_sync: Callable    # on_sync(done(sent, fetched, err)): maps from the computer, or invalid
var on_back: Callable    # the DM's screen (ui/dm_home.gd): a ‹ chip first in the bar, or invalid
var on_ask: Callable     # the DM's wizard (ui/dm_ask.gd): Ask in the bar, or invalid
var on_history: Callable # History opened: the wizard's chat shuts (the same edge)
var ask_on := false      # the wizard is on: Ask lit
var ask_switch: Callable  # "Wizard asks before doing" (ui/dm_ask.gd): with no argument, is it on; (true / false) sets it
var ghost_list: Callable  # the monsters a waiting plan would put down (core/dm_do.gd ghosts), or invalid
var _drag_ghost := {}  # the one under the DM's finger
var ask_bar: Callable    # the wizard's face for Ask while it's in the bar (null when its hat is on the map)
var ask_tap: Callable    # Ask while the wizard is in the bar: its chat

var _which := ""  # the map shown (its file name); "" = the newest
var _tex: Texture2D
var _tex_path := ""
var _scale := 1.0
var _off := Vector2.ZERO
var _fit_for := Vector2.ZERO
var _canvas: Control
var _view3d: Control
var _view_mode := ""  # "" until read from user://app.cfg ("2d" | "iso" | "orbit" | "fps")
var _bar: Control
var _token_bar: Control
var _sel := -1
var _touch := {}  # finger index → position
var _press_at := Vector2.ZERO
var _moved := false
var _drag_token := -1
var _drag_to := Vector2i.ZERO
var guards = load("res://ui/guard_look.gd").new(self)  # which way each guard looks: the DM's (a house rule)
var _pinch := 0.0
var _status := ""
var _peek := false  # the DM at someone else's table, looking at a map of their own (not shown to the others)
var _remove_armed := ""  # the map file whose Remove was tapped once

static var _cache := {}  # path → Texture2D (a map is a 2048 px JPEG: load it once)
static var _views := {}  # map file → [scale, offset, view size]: kept when the sheet is redrawn
static var _fitted := {}  # map file → [scale, offset] of the app's own last fit (not moved since: fit again)
var _sig := ""

func setup(character: Dictionary, theme: Dictionary) -> Control:
	ch = character
	t = theme
	return self

func _ready() -> void:
	add_to_group("cc_maps")  # ui/target_pick.gd finds the map on screen here
	SpellFx.warm_up.call_deferred(self)  # the spell effects ready before the first one plays
	DiceHand.ready_soon(self, "theme:obsidian")  # and the dice
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	_canvas = Control.new()
	_canvas.name = "Map2D"  # its taps in the debug log (core/trail.gd): "tap Map2D (map_view) at square 12,7"
	_canvas.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS  # the map's mipmaps (_load_tex)
	K.full(_canvas)
	_canvas.mouse_filter = Control.MOUSE_FILTER_STOP
	_canvas.draw.connect(_draw_map)
	_canvas.gui_input.connect(_on_input)
	add_child(_canvas)
	# The map's picture on a layer of its own, behind the canvas's drawing (show_behind_parent), so
	# a ring can go between it and the tokens (_draw_auras; ui/map_still.gd does the same).
	_back = Control.new()
	_back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_back.show_behind_parent = true
	K.full(_back)
	_back.draw.connect(_draw_back)
	_canvas.add_child(_back, false, Node.INTERNAL_MODE_FRONT)
	_canvas.draw.connect(_back.queue_redraw)
	_canvas.draw.connect(_place_zoom)
	_canvas.draw.connect(_place_notes)
	# Whoever can add tokens gets the picker built while the splash is still up, so + Token opens
	# at once (the user, 2026-12-07).
	get_tree().create_timer(0.4).timeout.connect(func():
		if is_inside_tree() and not is_instance_valid(_picker) and _runs_tokens(current()):
			_picker = _build_picker()
		if is_inside_tree():
			_check_table_year())
	resized.connect(func():
		if _fit_for != size:
			_fit(false)
		if is_instance_valid(_bar) and (absf(size.x - _bar_w) > 1.0 or _rail_was != _rail_on(current())):
			_rebuild_bar.call_deferred()  # turned, or the window: buttons in or out of •••, the rail
		_place_rail()
		_fit_empty()
		_canvas.queue_redraw())
	var net = TableNet.running(get_tree())
	if net != null:
		_net_hook(net)
		if net.role != "" and net.shared_file != "":
			_which = net.shared_file  # the table's map, not the newest: opened mid-fight, a host put another one up for everyone (the review, 2026-12-26)
		_cards_back(net)
	var watch := Timer.new()
	watch.wait_time = 0.5
	watch.autostart = true
	watch.timeout.connect(_shape_watch)
	add_child(watch, false, Node.INTERNAL_MODE_FRONT)  # internal: a refresh frees only the others
	_shape_watch()
	refresh()

# Wild Shape with no table (no Play together): the swirl on your own token here, as the table's
# shape lines play it everywhere else (core/table_net.gd _shape_tick); checked twice a second.
var _my_shape = null  # your shape's key as last seen ("" in your own); null: not looked yet

func _shape_watch() -> void:
	var shp = ch.get("state", {}).get("shape") if ch.get("state") is Dictionary else null
	var key := str(shp.get("key", "")) if shp is Dictionary else ""
	if _my_shape == null or key == str(_my_shape):
		_my_shape = key
		return
	var was := str(_my_shape)
	_my_shape = key
	var net = TableNet.running(get_tree())
	if (net != null and str(net.role) != "") or not is_visible_in_tree():
		_canvas.queue_redraw()  # a table plays it from its shape line; a hidden map just shows the shape
		return
	for tk in _tokens():
		if tk is Dictionary and tk.get("me", false) and tk.has("c"):
			var b := _tok_burst(tk, "morph_swirl", "")
			if not b.is_empty():
				b["tid"] = str(tk.get("id", ""))
				b["shape_from"] = was
			break
	_canvas.queue_redraw()

# The maps changed (one saved, or fetched from the computer): show the chosen one again.
# Once at a time: sharing the map (net.share) says "the map changed", which asks for this again while
# it runs; that one waits and runs after (the user's screenshot, 2026-12-08: a second bar behind).
var _refreshing := false
var _refresh_again := false

# The drawers from the right edge (ui/combat_log.gd, notes_log.gd, rewards_log.gd) stay open through a
# refresh: a player's map refreshes whenever the table's map changes (anyone's token moves) or their
# own sheet saves, and History closed with it (the user, 2026-12-11: "for a player, the history chip
# goes away after any click, not so for the dm"). Each fills itself from the table as lines come.
const DRAWERS := ["CombatLog", "NotesLog", "RewardsLog", "LootPage", "NpcPage", "DisplayPage"]

func refresh() -> void:
	if _refreshing:
		_refresh_again = true
		return
	_refreshing = true
	_refresh_body()
	_refreshing = false
	if _refresh_again:
		_refresh_again = false
		refresh()

func _refresh_body() -> void:
	for c in get_children():
		if c != _canvas and c != area_place and c != _fx_layer and c != _note_node and str(c.name) != "DmStrip" and not (str(c.name) in DRAWERS) and not c.has_meta("cc_walk") and not c.has_meta("cc_stay"):  # placing an area spell, the effects, a note (its Undo), an open drawer and the Turns box stay (WalkBar.put in _put_bar: it keeps or takes away its box; a new one was out of sight for a frame, a blink)
			c.queue_free()
	# The card stays open through a refresh (a player's move, an echo from the host), found by id.
	var keep_id := str(_tokens()[_sel].get("id", "")) if _sel >= 0 and _sel < _tokens().size() else ""
	var keep_map := _which
	_sel = -1
	_sig = _signature()
	var net = TableNet.running(get_tree())
	if net != null and net.role == "guest" and not (_peek and net.is_dm()) and net.shared_file != "" and _which != net.shared_file and maps().any(func(r): return MP.map_file(r) == net.shared_file):
		_which = net.shared_file  # a guest sees the table's map
	var rec := current()
	if net != null and net.role == "host" and not _peek:
		net.share(rec)
	_load(rec)
	_fit(false)
	_sync_view_mode()
	_put_bar()
	if rec.is_empty():
		add_child(_empty())
	_token_bar = Control.new()
	add_child(_token_bar)
	_canvas.queue_redraw()
	mark_3d_dirty()
	if keep_id != "" and _which == keep_map:
		var toks := _tokens()
		for i in toks.size():
			if str(toks[i].get("id", "")) == keep_id:
				_sel = i
				_show_token_bar()
				break
	# Over the new bar and token card, as when they opened: what's being placed, a note with its
	# Undo (the same map only: another map's Undo isn't this one's), then an open drawer.
	if area_place != null and is_instance_valid(area_place) and area_place.get_parent() == self:
		move_child(area_place, -1)
	if is_instance_valid(_note_node):
		if _which != keep_map or (_note_node.has_meta("elsewhere") and _table_map(rec)):  # shown, or back on the players' map
			_note_node.queue_free()
		else:
			move_child(_note_node, -1)
	# The DM's tools stay out, with their Undo, on the same map (a player's move closed them, 2026-12-21).
	var strip := get_node_or_null("DmStrip")
	if strip != null:
		if strip.stays(rec):
			move_child(strip, -1)
			strip.map_refreshed()
		else:
			strip.name = "DmStripClosing"
			strip.queue_free()
			walls_edit = null
	Furnish.place(self)
	guards.place()
	for n in DRAWERS:
		if get_node_or_null(n) != null:
			move_child(get_node(n), -1)
	LootPage.follow(self)  # another map: its own tables (or shut, no map)
	NpcPage.follow(self)  # and its own NPCs
	if is_inside_tree():
		_monster_turn.call_deferred(net)  # a monster's turn that came while this map was hidden

func maps() -> Array:
	return (ch.get("maps", []) as Array).filter(func(r): return r is Dictionary and _exists(str(r.get("map", ""))))

# Whether a map's file is there, asked of the disk at most every 2 s: drawing asks dozens of
# times a frame, and on a tablet's shared storage each ask is slow (the tablet, 2026-12-07:
# 100 ms a frame, 4 frames a second while panning).
var _seen := {}  # path → [msec, exists]
func _exists(p: String) -> bool:
	var now := Time.get_ticks_msec()
	var hit: Array = _seen.get(p, [])
	if hit.is_empty() or now - int(hit[0]) > 2000:
		hit = [now, FileAccess.file_exists(p)]
		_seen[p] = hit
	return hit[1]

func current() -> Dictionary:
	var ms := maps()
	for r in ms:
		if MP.map_file(r) == _which:
			return r
	return ms[0] if ms.size() else {}

func _load(rec: Dictionary) -> void:
	var p := str(rec.get("map", ""))
	if p == _tex_path:
		return
	_tex_path = p
	_tex = null
	if p == "":
		return
	if _cache.has(p):
		_tex = _cache[p]
		return
	var img := Image.load_from_file(p)
	if img != null and not img.is_empty():
		# Mipmaps: smaller copies the graphics chip reads when the map is zoomed out, instead of
		# the whole picture every frame (slow tablets, 2026-12-07); smoother to look at too.
		# A debug build skips them when user://nomip exists (to measure the difference).
		if not (OS.is_debug_build() and FileAccess.file_exists("user://nomip")):
			img.generate_mipmaps()
		_tex = ImageTexture.create_from_image(img)
		_cache[p] = _tex

# ---------- the view: fit, zoom, move ----------

# Only when the maps or their tokens changed (the other half of the table view saved
# something else, like hit points, and tells this one).
func refresh_if_changed() -> void:
	if _signature() != _sig:
		refresh()

func _signature() -> String:
	# Invisible or not too: your token fades the moment you drink the potion (Antigravity's read).
	var inv := "i" if not ch.is_empty() and load("res://core/play.gd").has_condition(ch, "Invisible") else ""
	inv += str(load("res://core/hide.gd").total(ch)) if not ch.is_empty() else ""
	return str(hash(JSON.stringify(ch.get("maps", [])))) + _which + inv

func _fit(force := true) -> void:
	_fit_for = size
	_stop_glide()
	if _tex == null or size.x < 1:
		return
	var k := MP.map_file(current())
	# A phone reuses only a view it saved itself (the sheet's other map view shares _views).
	var theirs: bool = start_on_me and _views.has(k) and not (_views[k].size() > 3 and _views[k][3] == get_instance_id())
	if not force and _views.has(k) and _views[k][2] == size and not theirs:
		_scale = _views[k][0]
		_off = _views[k][1]
		return
	var mine: bool = _views.has(k) and _views[k].size() > 3 and _views[k][3] == get_instance_id()
	if not force and start_on_me and mine and not _auto_view:
		# A phone's rail came out or went, or it turned: the same view, kept centred.
		_scale = _views[k][0]
		_off = _views[k][1] + (size - _views[k][2]) / 2.0
		_keep()
		return
	var ts := Vector2(_tex.get_size())
	var r := _view_area()
	_scale = minf(r.size.x / ts.x, r.size.y / ts.y)
	# A phone opens on your own token, a little closer (the user, 2026-12-06); after that the
	# map stays where the player puts it until they tap the centre button.
	if start_on_me and not force and _my_token() >= 0:
		center_me()
		return
	# Up against the bar (no empty band above it), centred across.
	_off = Vector2(r.position.x + (r.size.x - ts.x * _scale) / 2, r.position.y)
	_keep()
	_fitted[k] = [_scale, _off]

# Floating: the part of the screen the sheet doesn't cover, so the map fits beside it.
var fit_area := Rect2()
var phone := false  # a phone: the DM card is a panel down the right (ui/dm_card.gd)
var start_on_me := false  # a phone: a map first shown opens on your own token
var _auto_view := false  # the view is the app's (centred on you), not yet moved by the player

# The part of the map view that shows the map: under the bar, beside a floating sheet.
func _view_area() -> Rect2:
	# The DM's column (ui/dm_dock.gd): the map's part is beside it (Fit fits there; the bar centres there).
	# No column: beside the DM's rail (ui/dm_rail.gd), not under it.
	if not is_inside_tree():
		return _area_beside(Rect2())
	return _area_beside(column_rect())

# Beside `col` (a column, or none) and always right of the rail: a column down the right with the
# rail down the left leaves the map between them (Antigravity, 2026-12-14: Fit went under the rail).
func _area_beside(col: Rect2) -> Rect2:
	var top := 50 * K.S  # under the bar
	var r := fit_area if fit_area.size.x > 0 else Rect2(Vector2.ZERO, size)
	var rr := rail_rect()
	if rr.size.x > 0 and rr.end.x + 4 * K.S > r.position.x:
		r = Rect2(rr.end.x + 4 * K.S, r.position.y, r.end.x - rr.end.x - 4 * K.S, r.size.y)
	if col.size.x > 0:
		if col.position.x < size.x / 2.0:
			r = Rect2(col.end.x + 4 * K.S, r.position.y, r.end.x - col.end.x - 4 * K.S, r.size.y)
		else:
			r.size.x = col.position.x - 4 * K.S - r.position.x
	return Rect2(r.position.x, maxf(r.position.y, top), r.size.x, r.end.y - maxf(r.position.y, top))

func _my_token() -> int:
	var toks := _tokens()
	for i in toks.size():
		if toks[i].get("me", false):
			return i
	return -1

# Your own token in the middle, a little zoomed in from the whole map (not a lot).
func center_me() -> void:
	var i := _my_token()
	if _tex == null or i < 0:
		return
	var r := _view_area()
	var ts := Vector2(_tex.get_size())
	var whole := minf(r.size.x / ts.x, r.size.y / ts.y)
	_scale = clampf(whole * 1.8, _min_scale(), _min_scale() * 20.0)
	_off = Vector2.ZERO
	var tk: Dictionary = _tokens()[i]
	var at := _square_center(Vector2i(int(tk.c), int(tk.r)))  # with _off at zero: map position
	_off = r.get_center() - at
	_auto_view = true
	_keep()
	_canvas.queue_redraw()
	if is_3d() and is_instance_valid(_view3d):
		_view3d.center_on_token(i)

# The DM's column in a fight: when it comes, goes or changes sides, the map glides sideways out
# from under it (the user saw the Bandit half under it, 2026-12-09). A whole map stays whole (as big
# as fits beside the column); a zoomed-in one keeps its zoom and what was in the middle. Not for a
# card opened outside a fight: the map would slide at every tap on a token.
var _note_col := Rect2()  # the column when the map's note was last placed clear of it
var _note_float := []  # ...and what floated over the map then (_floating_parts)
var _col_was := Rect2()  # the fight's column, across only, when last looked at
var _col_for := Vector2.ZERO  # ...at this size (a resize has its own fit)
var _glide: Tween

func _follow_column() -> void:
	var net = TableNet.running(get_tree()) if is_inside_tree() else null
	var fight: bool = net != null and net.in_fight()
	var cr := column_rect()
	var fl := _floating_parts()
	if cr != _note_col or fl != _note_float:
		_note_col = cr
		_note_float = fl
		if is_instance_valid(_note_node):
			_place_note(_note_node)  # a note over the map: clear of the column again, and of what floats
	if not fight:
		_peek_card()
	var col := column_rect() if fight else Rect2()
	col = Rect2(col.position.x, 0, col.size.x, 0)
	if size != _col_for:
		_col_for = size
		_col_was = col
		return
	if col == _col_was:
		return
	var was := _area_beside(_col_was)
	var now := _area_beside(col)
	_col_was = col
	if _tex == null or was.size.x < 1 or now.size.x < 1:
		return
	var ts := Vector2(_tex.get_size())
	var sc := _scale
	var off := _off
	if absf(_scale - minf(was.size.x / ts.x, was.size.y / ts.y)) < _scale * 0.002:
		sc = minf(now.size.x / ts.x, now.size.y / ts.y)
		off = Vector2(now.position.x + (now.size.x - ts.x * sc) / 2, _off.y if is_equal_approx(sc, _scale) else now.position.y)
	else:
		var mw := ts.x * _scale
		off.x += now.get_center().x - was.get_center().x
		off.x = clampf(off.x, now.position.x, now.end.x - mw) if mw <= now.size.x else clampf(off.x, now.end.x - mw, now.position.x)
	_glide_to(sc, off)

# Outside a fight a card opens in the column too (the user, 2026-12-09, yes to the map moving
# there as well): the map glides sideways, the zoom kept, only when the token just tapped would be
# under the card, so it isn't sliding at every tap. Once per token picked.
var _peeked := -2

func _peek_card() -> void:
	var col := column_rect()
	if col.size.x <= 0 or _sel < 0 or _sel >= _tokens().size() or _tex == null:
		_peeked = -2
		return
	if _peeked == _sel:
		return
	_peeked = _sel
	var bench := _bench()
	if bench.has(_sel):
		return  # the bench stays beside the column by itself
	var at := _token_pos(_sel, _tokens()[_sel], bench)
	var sq: float = _grid()[1].x * _scale
	if at.x + sq * 0.5 < col.position.x or at.x - sq * 0.5 > col.end.x:
		return
	var dx := (col.end.x + sq * 1.5 - at.x) if col.position.x < size.x / 2.0 else (col.position.x - sq * 1.5 - at.x)
	_glide_to(_scale, _off + Vector2(dx, 0))

# These tokens (or ghosts) in view, clear of what covers the map (`cover`, on the screen: the wizard's
# chat): the map glides just far enough, the zoom kept when they fit. Nothing when they're in view already, or when
# no room is left (a phone's chat covers the map).
func bring_in(toks: Array, cover := Rect2()) -> void:
	if toks.is_empty() or _tex == null or not is_inside_tree():
		return
	var sq: Vector2 = _grid()[1] * _scale
	var box := Rect2()
	var mids := Vector2.ZERO
	for tk in toks:
		var n := _span(tk)
		var at := _square_center(Vector2i(int(tk.c), int(tk.r))) - sq / 2.0
		var one := Rect2(at, sq * n).grow(sq.x * 0.6)
		box = one if box.size.x <= 0 else box.merge(one)
		mids += Vector2(int(tk.c), int(tk.r)) + Vector2(n, n) * 0.5
	var r := _view_area()
	var span := free_span()
	r = Rect2(maxf(r.position.x, span.x), r.position.y, minf(r.end.x, span.y) - maxf(r.position.x, span.x), r.size.y)
	if cover.size.x > 0:
		var cx := cover.position.x - global_position.x
		if cx + cover.size.x / 2.0 > size.x / 2.0:
			r.size.x = minf(r.end.x, cx) - r.position.x
		else:
			r = Rect2(cx + cover.size.x, r.position.y, r.end.x - cx - cover.size.x, r.size.y)
	if r.size.x < sq.x * 3 or r.encloses(box):
		return
	if is_3d():
		if is_instance_valid(_view3d) and str(_view3d.view_mode) != "fps":
			_view3d.center_on(mids / toks.size())
		return
	_auto_view = false
	var small := minf(r.size.x / box.size.x, r.size.y / box.size.y)
	if small < 1.0:  # too far apart to fit beside it: a little further out
		var sc := maxf(_scale * small, _min_scale())
		_glide_to(sc, r.get_center() - (box.get_center() - _off) * sc / _scale)
		return
	var d := Vector2.ZERO
	for k in 2:
		d[k] = maxf(0.0, r.position[k] - box.position[k]) + minf(0.0, r.end[k] - box.end[k])
	_glide_to(_scale, _off + d)

# The view goes along with a token that walks by itself (the test party exploring): nothing while it's well in
# view, else it's in the middle again, the zoom kept. below: how much of the map's bottom is covered.
func follow(tk: Dictionary, below := 0.0) -> void:
	if tk.is_empty() or _tex == null or not is_inside_tree() or (_glide != null and _glide.is_running()):
		return
	var r := _view_area()
	var span := free_span()
	r = Rect2(maxf(r.position.x, span.x), r.position.y, minf(r.end.x, span.y) - maxf(r.position.x, span.x), r.size.y - below)
	if r.size.x <= 0 or r.size.y <= 0:
		return
	var n := _span(tk)
	var mid := Vector2(int(tk.c), int(tk.r)) + Vector2(n, n) * 0.5
	var well := r.grow_individual(-r.size.x * 0.12, -r.size.y * 0.12, -r.size.x * 0.12, -r.size.y * 0.12)
	if is_3d():
		if is_instance_valid(_view3d) and str(_view3d.view_mode) != "fps" and not well.has_point(_view3d.sq_to_screen(mid)):
			_view3d.look_to(mid)
		return
	var at := _square_center(Vector2i(int(tk.c), int(tk.r)))
	if well.has_point(at):
		return
	# In the middle, but never past the map's edge: one that fits stays whole.
	var to := _off + r.get_center() - at
	var ms := Vector2(_tex.get_size()) * _scale
	for k in 2:
		to[k] = r.position[k] + (r.size[k] - ms[k]) / 2.0 if ms[k] <= r.size[k] else clampf(to[k], r.end[k] - ms[k], r.position[k])
	if to.distance_to(_off) < 4.0:
		return
	_auto_view = false
	_glide_to(_scale, to)

# A place (in squares) in the middle of the view, with a ring on it for a moment and what it is (the test
# party's report: where a fight was).
func show_place(mid: Vector2, what := "") -> void:
	if is_3d() and is_instance_valid(_view3d):
		_view3d.look_to(mid)
	else:
		_auto_view = false
		var g := _grid()
		_glide_to(_scale, _off + _view_area().get_center() - (_off + (g[0] + mid * g[1]) * _scale))
	var net = TableNet.running(get_tree())
	if net != null:
		net.pointed.emit(net.shared_file, Vector2i(mid.floor()), what)  # the Point here ring, on this screen only

func _stop_glide() -> void:
	if _glide != null and _glide.is_valid():
		_glide.kill()

func _glide_to(sc: float, off: Vector2) -> void:
	_stop_glide()
	var s0 := _scale
	var o0 := _off
	_glide = create_tween()
	_glide.tween_method(func(k: float):
		_scale = lerpf(s0, sc, k)
		_off = o0.lerp(off, k)
		_keep()
		_canvas.queue_redraw(), 0.0, 1.0, 0.22).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)

func set_fit_area(r: Rect2) -> void:
	if r != fit_area:
		fit_area = r
		_fit()
		_canvas.queue_redraw()

func _keep() -> void:
	_views[MP.map_file(current())] = [_scale, _off, size, get_instance_id()]

func _min_scale() -> float:
	return 0.5 * minf(size.x / maxf(1, _tex.get_width()), size.y / maxf(1, _tex.get_height())) if _tex else 0.1

# + and − for zooming with a laptop's touchpad (the game, 2026-12-11, via the user: "+ / - on the map
# for zoom in and out for the touchpad users"; a Windows touchpad has no pinch here). On computers
# and tablets, for the DM and the players (the user, 2026-12-14: on the tablet the players had none,
# "it needs to be on both sides"); a phone pinches, its map has no room to spare: two round buttons
# at the middle of the map's right edge, beside the DM's column when it's docked there.
# Fit is a third under them (the UI audit #14, the user's pick B, 2026-12-20: it was a bar chip, on
# the rail only in Prep): everywhere, alone on a phone and in 3D (the 3D view's pad has + and −).
var _zoom_box: Control
static var _tablet_is := -1  # U.is_tablet, asked once

static func zoom_wanted(mobile: bool, tablet: bool) -> bool:
	return not mobile or tablet

func _place_zoom() -> void:
	var pm := true  # + and −
	if not OS.has_feature("zoom_btns") and OS.has_feature("mobile"):
		if _tablet_is < 0:
			_tablet_is = 1 if U.is_tablet() else 0
		pm = zoom_wanted(true, _tablet_is == 1)
	if not is_instance_valid(_zoom_box):
		_zoom_box = K.VB(6)
		_zoom_box.name = "ZoomButtons"
		for z in [["+", 1.25], ["−", 1.0 / 1.25], ["Fit", 0.0]]:
			var f: float = z[1]
			var b := K.P({"fill": Color(t.bg.fill2, 0.92), "radius": 18, "border": Color(t.accent, 0.55), "bw": 1.2},
				K.L(str(z[0]), t.fb, 20 if f > 0.0 else 12, t.text, HORIZONTAL_ALIGNMENT_CENTER), [0, 0, 0, 0])
			b.custom_minimum_size = Vector2(36, 36) * K.S
			b.tooltip_text = "Zoom in" if f > 1.0 else ("Zoom out" if f > 0.0 else "The whole map on the screen")
			b.name = "ZoomIn" if f > 1.0 else ("ZoomOut" if f > 0.0 else "ZoomFit")
			if f > 0.0:
				K.on_tap(b, func():
					var a := _view_area()
					_zoom(f, a.get_center()))
			else:
				K.on_tap(b, fit_all)
			b.mouse_filter = Control.MOUSE_FILTER_STOP
			_zoom_box.add_child(b)
		add_child(_zoom_box)
		for n in DRAWERS:  # under an open drawer (they lay over the ticks in Rewards, 2026-12-24)
			var dr := get_node_or_null(n)
			if dr != null and dr.get_index() < _zoom_box.get_index():
				move_child(_zoom_box, dr.get_index())
	var on3d := is_3d() and not current().is_empty()
	for nm in ["ZoomIn", "ZoomOut"]:
		(_zoom_box.get_node(nm) as Control).visible = pm and not on3d
	_zoom_box.visible = _tex != null
	var a := _view_area()
	var sz := _zoom_box.get_combined_minimum_size()
	_zoom_box.size = sz
	var at := Vector2(a.end.x - sz.x - 10 * K.S, a.position.y + (a.size.y - sz.y) / 2.0)
	# Not under a player's floating sheet (ui/table.gd, a tablet or a computer): beside it.
	if avoid.size.x > 0 and Rect2(at, sz).intersects(avoid):
		at.x = maxf(a.position.x, avoid.position.x - sz.x - 10 * K.S)
	var girls := get_node_or_null("GirlsBar")
	if girls != null and not girls.is_queued_for_deletion():
		at.y = maxf(a.position.y + 4 * K.S, minf(at.y, girls.top() - sz.y - 8 * K.S))  # over a play test's cards
	_zoom_box.position = at

# The whole map on the screen, in 2D and in 3D (the round Fit under + and −).
func fit_all() -> void:
	_fit()
	_canvas.queue_redraw()
	if is_3d() and is_instance_valid(_view3d):
		_view3d.fit_map(true)

func _zoom(f: float, at: Vector2) -> void:
	if _tex == null:
		return
	_auto_view = false
	_stop_glide()
	var ns := clampf(_scale * f, _min_scale(), _min_scale() * 20.0)
	_off = at - (at - _off) * (ns / _scale)
	_scale = ns
	_keep()
	_canvas.queue_redraw()

# The grid in map pixels: [origin, square size].
func _grid() -> Array:
	var g: Dictionary = current().get("grid", {})
	if _tex == null or float(g.get("w", 0)) <= 0:
		return [Vector2.ZERO, Vector2(64, 64)]
	var ts := Vector2(_tex.get_size())
	return [Vector2(float(g.x) * ts.x, float(g.y) * ts.y), Vector2(float(g.w) * ts.x, float(g.h) * ts.y)]

func _square_at(screen: Vector2) -> Vector2i:
	var g := _grid()
	var p: Vector2 = ((screen - _off) / _scale - g[0]) / g[1]
	return Vector2i(floori(p.x), floori(p.y))

# The square in the middle of what's on screen (the test party goes down there: core/play_test.gd).
func view_square() -> Vector2i:
	return _square_at(size / 2.0)

func _square_center(sq: Vector2i) -> Vector2:
	var g := _grid()
	return _off + (g[0] + (Vector2(sq) + Vector2(0.5, 0.5)) * g[1]) * _scale

func _tokens() -> Array:
	var rec := current()
	if not (rec.get("tokens") is Array):
		rec["tokens"] = []
	return rec.tokens

# The debug log (core/trail.gd where): the square under a point of the window and the token on it
# ("square 12,7 · Goblin"); in 3D, ui/map_view_3d.gd's own.
func trail_where(p: Vector2) -> String:
	var at: Vector2 = _canvas.get_global_transform_with_canvas().affine_inverse() * p
	return trail_square(_square_at(at), _token_at(at))

func trail_square(sq: Vector2i, ti: int) -> String:
	var toks := _tokens()
	return "square %d,%d" % [sq.x, sq.y] + (" · " + str(toks[ti].get("name", "a token")) if ti >= 0 and ti < toks.size() else "")

# skip: one to look under (mine_under).
func _token_at(screen: Vector2, skip := -1) -> int:
	var toks := _tokens()
	var r: float = _grid()[1].x * _scale * 0.5
	var bench := _bench()
	var bag := -1  # a loot bag is under whoever stands on it
	var steed := -1  # …and a steed under its rider, as they're drawn (the user's test, 2026-12-30: it took every touch)
	for i in range(toks.size() - 1, -1, -1):
		if i == skip or _fog_hides(i):
			continue
		var lying := _body(i) == "bag"
		var rr := _bench_r() if bench.has(i) and i != _drag_token else (r if lying else r * _span(toks[i]))
		if _token_pos(i, toks[i], bench).distance_to(screen) <= maxf(rr, 18 * K.S):
			if lying:
				bag = i if bag < 0 else bag
			elif toks[i].get("steed", false) == true:
				steed = i if steed < 0 else steed
			else:
				return i
	return steed if steed >= 0 else bag

# The finger is on token i, which this player can't move: their own token when it's what they're really dragging, the steed
# they ride (they go together) or something of a player's that shares their square (a summoned weapon). -1 for neither.
# next: the token under the finger without i.
func mine_under(i: int, next: int) -> int:
	var tk: Dictionary = _tokens()[i]
	var me := _my_token()
	if me < 0 or not tk.has("of"):
		return -1
	var Steed = load("res://core/steed.gd")
	return me if next == me or (Steed.riding(ch) and str(tk.get("id", "-")) == str(Steed.of(ch).get("id", ""))) else -1

# Squares a token covers on a side (a young dragon 2, a hill giant 3), and where its middle is
# when its top left square is sq.
func _span(tk: Dictionary) -> int:
	return Monsters.squares(Monsters.token_size(tk))

func _span_center(sq: Vector2i, n: int) -> Vector2:
	return _square_center(sq) + _grid()[1] * _scale * (n - 1) * 0.5

func _token_r(tk: Dictionary, sq: float) -> float:
	var n := _span(tk)
	if n == 1:
		return sq * (0.3 if Monsters.token_size(tk).begins_with("T") else 0.42)
	return sq * n * 0.47

# The tokens of players not at the table, on the host's view (the user, 2026-12-06: "moved to the
# side of the map", so a faded one isn't taken for something on it). index → its place in the strip.
func _bench() -> Dictionary:
	var out := {}
	var net = TableNet.running(get_tree()) if is_inside_tree() else null
	if net == null or net.role != "host":
		return out
	var toks := _tokens()
	for i in toks.size():
		if not net.present(toks[i]):
			out[i] = out.size()
	return out

# A token's radius in the strip: the screen's, not the map's (the user, 2026-12-20: zoomed in, the
# "Not here" box grew with the map).
func _bench_r() -> float:
	return 16 * K.S

# The strip beside the map's left edge (the floating sheet often covers the right): outside it
# when there's room, else just inside.
func _bench_x() -> float:
	var r := _bench_r()
	# Beside the DM's rail, and the DM's column when it's down the left (they would hide the bench).
	var left := 0.0
	var rr := rail_rect()
	if rr.size.x > 0:
		left = rr.end.x + 4 * K.S
	var col := column_rect()
	if col.size.x > 0 and col.position.x < size.x / 2.0:
		left = col.end.x + 4 * K.S
	return _off.x - r * 1.5 if _off.x - left > r * 2.8 else maxf(_off.x, left) + r * 1.5

# How many fit down the strip before it wraps to another column (a phone held sideways is short,
# and its corner portrait sits at the bottom left).
func _bench_rows() -> int:
	var r := _bench_r()
	var top := maxf(_off.y, 52 * K.S)
	return maxi(1, int((size.y - top - r * 1.6 - 100 * K.S) / (r * 2.5)))

func _token_pos(i: int, tk: Dictionary, bench: Dictionary) -> Vector2:
	if bench.has(i) and i != _drag_token:
		var r := _bench_r()
		var n: int = bench[i]
		var rows := _bench_rows()
		return Vector2(_bench_x() + (n / rows) * r * 2.5, maxf(_off.y, 52 * K.S) + r * 2.4 + (n % rows) * r * 2.5)
	var at := _span_center(Vector2i(int(tk.c), int(tk.r)), _span(tk))
	if not _swings.is_empty():  # stepping aside from a shot, leaning back from a swing, a flinch
		at += AttackFx.offset(_swings, str(tk.get("id", ""))) * _grid()[1] * _scale
	return at

# ---------- drawing ----------

func _draw_map() -> void:
	var _t0 := Time.get_ticks_usec()
	_marks.clear()
	_marking = slow_log_test or (OS.is_debug_build() and OS.has_feature("mobile"))
	_draw_map_inner()
	var took := Time.get_ticks_usec() - _t0
	PERF[0] += took
	PERF[1] += 1
	if _marking and took > slow_us:
		_log_slow(_t0, took)

static var PERF := [0, 0, 0, 0]  # debug: draw µs, draws, input µs, inputs

# A slow map draw's parts, in the device log (debug builds on a phone or tablet): game night
# 2026-12-18, Christmas's draws took 100 to 700 ms and the parts couldn't be told apart afterwards.
# "CCSLOW map draw 172 ms: fog and sight 120 (remade light, line of sight) | tokens 31 | …", at most
# one a second. _mark(part) after each part of _draw_map_inner.
static var slow_us := 30000  # a draw slower than this is logged (µs)
static var slow_log_test := false  # a check's: marks on the laptop too
static var last_slow := ""  # the last line (a check reads it)
var _marks := []  # [part, µs when it ended]
var _marking := false
var _slow_at := -100000

func _mark(part: String) -> void:
	if _marking:
		_marks.append([part, Time.get_ticks_usec()])

func _log_slow(t0: int, took: int) -> void:
	if Time.get_ticks_msec() - _slow_at < 1000 and not slow_log_test:
		return
	_slow_at = Time.get_ticks_msec()
	var parts := []
	var was := t0
	for m in _marks:
		parts.append([m[0], m[1] - was])
		was = m[1]
	parts.sort_custom(func(a, b): return a[1] > b[1])
	var bits := []
	for pr in parts:
		if pr[1] >= 1000 or bits.is_empty() or slow_log_test:
			var name: String = pr[0]
			if name == "fog and sight" and is_instance_valid(_shade) and not _shade.remade.is_empty():
				name += " (remade %s)" % ", ".join(_shade.remade)
			bits.append("%s %d" % [name, pr[1] / 1000])
	last_slow = "CCSLOW map draw %d ms: %s | %d tokens, %d walls" % [took / 1000, " | ".join(bits), _tokens().size(), Walls.of(current()).size()]
	print(last_slow)

var _back: Control  # the map's picture and its grid, behind the rings and the tokens

func _draw_back() -> void:
	var c := _back
	c.draw_rect(Rect2(Vector2.ZERO, c.size), Color(t.bg.fill, 1.0))
	if _tex == null:
		return
	var ts := Vector2(_tex.get_size())
	c.draw_texture_rect(_tex, Rect2(_off, ts * _scale), false)
	# The grid, faintly, so tokens are seen to sit in squares.
	var g := _grid()
	var sq: Vector2 = g[1] * _scale
	if sq.x >= 10 * K.S:
		var o: Vector2 = _off + g[0] * _scale
		var col := Color(1, 1, 1, 0.16)
		var x0 := o.x - floorf((o.x - _off.x) / sq.x) * sq.x
		var x := x0
		while x <= _off.x + ts.x * _scale + 0.5:
			c.draw_line(Vector2(x, _off.y), Vector2(x, _off.y + ts.y * _scale), col, 1.0)
			x += sq.x
		var y := o.y - floorf((o.y - _off.y) / sq.y) * sq.y
		while y <= _off.y + ts.y * _scale + 0.5:
			c.draw_line(Vector2(_off.x, y), Vector2(_off.x + ts.x * _scale, y), col, 1.0)
			y += sq.y
	if rough_set().size():
		RoughGround.draw(c, _rough_set, _sq_px(Vector2.ZERO), sq, Rect2(Vector2.ZERO, c.size), _painting_rough(), K.S)
	MapThings.draw(c, MapThings.Things.good(current()), _sq_px(Vector2.ZERO), sq, Rect2(Vector2.ZERO, c.size))

func _draw_map_inner() -> void:
	_follow_column()
	_dim_layer_chips()
	var c := _canvas
	if _tex == null:
		return
	var g := _grid()
	var sq: Vector2 = g[1] * _scale
	var toks := _tokens()
	_auto_reveal_check(toks)
	guards.watch(toks)
	_mark("auto reveal")
	_fog_update(toks)
	_mark("fog and sight")
	_draw_reach(c, toks, sq.x)
	_mark("movement squares")
	_draw_risk(c, toks, _bench())
	_mark("risk squares")
	guards.draw_cones(c)
	_draw_walls(c)  # over a turn's squares: their edge runs along the walls, which stay in sight
	_mark("walls and doors")
	# The host sees a missing player's token in a strip beside the map; the others don't get it.
	var bench := _bench()
	var net_host = TableNet.running(get_tree()) if is_inside_tree() else null
	if net_host != null and net_host.role != "host":
		net_host = null
	if not bench.is_empty():
		var r := _bench_r()
		var top := maxf(_off.y, 52 * K.S)
		var rows := _bench_rows()
		var cols := ceili(float(bench.size()) / rows)
		var box := Rect2(_bench_x() - r * 1.35, top, r * 2.7 + (cols - 1) * r * 2.5, r * 1.6 + mini(bench.size(), rows) * r * 2.5)
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(Color(t.bg.fill2), 0.88)
		sb.set_corner_radius_all(int(10 * K.S))
		sb.border_color = Color(t.text2, 0.3)
		sb.set_border_width_all(maxi(1, int(K.S)))
		c.draw_style_box(sb, box)
		var f: Font = t.fn
		var fs := int(10 * K.S)
		var w := f.get_string_size("Not here", HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		c.draw_string(f, Vector2(box.get_center().x - w / 2, top + r * 0.95), "Not here", HORIZONTAL_ALIGNMENT_LEFT, -1, fs, t.text2)
	_mark("strip beside the map")
	_tok_drawn.clear()
	# The loot bags first, under everyone's feet; then a player's steed: its rider is drawn over it (core/steed.gd).
	var order := range(toks.size())
	var layer := order.map(func(i): return 0 if _body(i) == "bag" else (1 if toks[i].get("steed", false) == true else 2))
	order.sort_custom(func(a, b): return layer[a] < layer[b] or (layer[a] == layer[b] and a < b))
	for i in order:
		var tk: Dictionary = toks[i]
		if _fog_hides(i):
			continue
		var at := _span_center(_drag_to, _span(tk)) if i == _drag_token else _token_pos(i, tk, bench)
		var r2 := _bench_r() if bench.has(i) and i != _drag_token else _token_r(tk, sq.x)
		var fade := 0.75 if bench.has(i) and i != _drag_token else (0.6 if _unseen(i) and i != _drag_token else 1.0)
		if _invisible(tk):
			fade = minf(fade, 0.35)
		if _body(i) == "bag":
			_draw_bag(c, at, sq.x * 0.31, i == _sel or i == _drag_token, fade)
			continue
		_draw_token(c, tk, at, r2, i == _sel or i == _drag_token, fade)
		if not bench.has(i):
			_tok_drawn.append([tk, at, r2])
		# Away (screen off, another app): the token stays, with a small "z" on it.
		var o := str(tk.get("owner", ""))
		if not bench.has(i) and (tk.get("away", false) or (net_host != null and o != "" and net_host.is_away(o))):
			var br := maxf(r2 * 0.42, 7 * K.S)
			var bc := at + Vector2(r2 * 0.78, -r2 * 0.78)
			c.draw_circle(bc, br, Color(0.1, 0.1, 0.16, 0.95))
			c.draw_arc(bc, br, 0, TAU, 24, Color(1, 1, 1, 0.8), 1.2 * K.S, true)
			_text_mid(c, t.fb, bc + Vector2(0, br * 1.3 * 0.34), "z", br * 1.3, Color(0.8, 0.85, 1.0))
		if not bench.has(i) and (Walls.token_light(tk) != "" or Walls.light_on_it(current(), tk) != ""):
			MapShade.flame(c, at + Vector2(r2 * 0.74, r2 * 0.74), maxf(r2 * 0.36, 7 * K.S))  # it carries a light
	_mark("tokens")
	_draw_floor_lights(c)
	_draw_auras()
	_mark("lights and auras")
	_draw_names(c, toks, bench, sq.x)
	_mark("names")
	_draw_targets(c, toks, bench, sq.x)
	_draw_shut(c)
	guards.draw_arrows(c)
	_draw_knobs(c)
	_draw_veils(c, toks)
	for m in _eye_mids():
		MapEye.draw(c, t, m[1], m[2])
	for d in _tok_drawn:
		var hn := _hid_n(d[0])
		if hn > 0:
			MapEye.draw_hid(c, t, d[1], d[2], hn)
	_draw_order(c, toks, bench, sq.x)
	_mark("targets and turn order")
	_draw_ruler(c)
	_draw_points(c)
	_draw_fog_pills(c)
	_draw_menu_mark(c)
	Furnish.paint(self, c)  # the DM's tapped piece of furniture
	_draw_ghosts(c, sq.x)
	if _dm_here():
		EncPlace.draw_markers(self, c)  # kept encounters: the DM's own
		FightChips.draw(self, c)  # more than one fight: This fight by each room
	if area_place != null and is_instance_valid(area_place):
		area_place.draw_on(c)
	_mark("ruler, notes, DM markers")
	_draw_bursts(c)
	_draw_swings(c)
	_mark("effects")

# ---------- fog of war and light (the user, 2026-12-10; ui/fx/map_shade.gd) ----------
# Once the DM switches fog on for a map, the players see only the rooms the DM revealed: the rest is
# dark, softly clouded. With the place Dim or Dark (the Light tool), light stops at the walls and
# each player's darkvision sees the dark in grey on their own screen. A monster (any token not a
# player's) under the fog or in the dark isn't drawn and can't be tapped; the DM sees through both,
# dimmed, with the monsters there dimmed too. Over the map's picture (a child of _back), under the
# walls and the tokens.
const MapShade := preload("res://ui/fx/map_shade.gd")
const Lying := preload("res://core/lying.gd")
const Landing := preload("res://core/landing.gd")
const InApp := preload("res://core/in_app.gd")
const SpellWalls := preload("res://core/spell_walls.gd")
const LightPick := preload("res://ui/light_pick.gd")
const MapEye := preload("res://ui/map_eye.gd")
const RoughGround := preload("res://ui/fx/rough_ground.gd")
const MapThings := preload("res://ui/fx/map_things.gd")
var _shade: Control  # MapShade

func _fog_update(toks: Array) -> void:
	var rec := current()
	var way: int = guards.my_way()
	var lies := Lying.on(TableNet.running(get_tree()), rec, toks) if is_inside_tree() else []
	if _tex == null or (not Walls.fog_on(rec) and Walls.place(rec) == "day" and way < 0 and MapShade.Veils.of(rec).is_empty() and lies.is_empty()):
		if is_instance_valid(_shade):
			_shade.visible = false
			_shade.unseen = {}
			_shade.lies = []
			_shade.veil.lies = []
		return
	if not is_instance_valid(_shade):
		_shade = MapShade.new()
		_back.add_child(_shade)
	var g := _grid()
	var from: Vector2 = -g[0] / g[1]
	var to: Vector2 = (Vector2(_tex.get_size()) - g[0]) / g[1]
	var mi := _my_token()
	var dm := _dm_here()
	_shade.eyes = MapShade.Veils.of_sheet(ch, _computed()) if mi >= 0 and not dm and MapShade.Veils.of(rec).size() else {}
	_shade.lies = lies
	_shade.renew(rec, toks, _tex, from, to, dm, toks[mi] if mi >= 0 and not dm else {}, _darkvision() if mi >= 0 and not dm else 0, way)
	var a := _sq_px(from)
	_shade.lay(Rect2(a, _sq_px(to) - a))
	_shade.visible = true
	if _shade.drifts():
		set_process(true)  # it drifts

# Rough ground (core/footing.gd), on the picture under the fog (_draw_back); stronger while the DM paints it.
var _rough_key := []
var _rough_set := {}

func rough_set() -> Dictionary:
	var list = current().get("rough")
	var key := [str(current().get("file", "")), list.hash() if list is Array else 0]
	if _rough_key != key:
		_rough_key = key
		_rough_set = Walls.rough_of(current())
	return _rough_set

func _painting_rough() -> bool:
	return _drawing() and walls_edit.tool == "nogo" and walls_edit.ground == "rough"

# The no-go squares in red and the start area in green while the DM's No-go tool is picked (ui/dm_strip.gd; the
# players never see them), and the brush under the finger.
func _draw_nogo(c: Control, we) -> void:
	# (Rough ground picked: its own squares are on the floor already, _draw_rough; the no-go ones stay in sight.)
	_draw_painted(c, Walls.nogo_of(current()), Color(0.9, 0.27, 0.22))
	_draw_painted(c, Walls.nogo_of({"nogo": current().get("start")}), Color(0.3, 0.82, 0.45))
	if we.press.x > -9999 and we.now.x > -9999:
		var one: Vector2 = _sq_px(Vector2.ONE) - _sq_px(Vector2.ZERO)
		var lw := maxf(1.5, 2.0 * K.S)
		var r: int = (int(we.nogo_brush) - 1) / 2
		var at := Vector2i(Vector2(we.now).floor())
		c.draw_rect(Rect2(_sq_px(Vector2(at - Vector2i(r, r))), one * (2 * r + 1)), Color(1, 1, 1, 0.9), false, lw)

func _draw_painted(c: Control, set: Dictionary, ink: Color) -> void:
	var hatch := Color(ink.lerp(Color.WHITE, 0.8), 0.3)
	var one: Vector2 = _sq_px(Vector2.ONE) - _sq_px(Vector2.ZERO)
	var lw := maxf(1.5, 2.0 * K.S)
	for q in set:
		var o := _sq_px(Vector2(q))
		c.draw_rect(Rect2(o, one), Color(ink, 0.3))
		c.draw_line(o + Vector2(0, one.y), o + Vector2(one.x, 0), hatch, 1.0, true)
		c.draw_line(o + Vector2(0, one.y * 0.5), o + Vector2(one.x * 0.5, 0), hatch, 1.0, true)
		c.draw_line(o + Vector2(one.x * 0.5, one.y), o + Vector2(one.x, one.y * 0.5), hatch, 1.0, true)
		# The edge of the painted area.
		if not set.has(q + Vector2i(0, -1)):
			c.draw_line(o, o + Vector2(one.x, 0), ink, lw)
		if not set.has(q + Vector2i(0, 1)):
			c.draw_line(o + Vector2(0, one.y), o + one, ink, lw)
		if not set.has(q + Vector2i(-1, 0)):
			c.draw_line(o, o + Vector2(0, one.y), ink, lw)
		if not set.has(q + Vector2i(1, 0)):
			c.draw_line(o + Vector2(one.x, 0), o + one, ink, lw)

# Auto-reveal (the user, 2026-12-10: "when they walk in to the new room, as a DM option ... basically
# the same as the DM clicking the reveal button ... this should be a dm option to have enabled"): on
# the DM's device, a player's token in a hidden room reveals it (and the rooms that are almost it)
# for everyone. The note's Undo hides it again, and it stays hidden while a player is still in it.
# The DM's own setting (the Fog bar), off until switched on.
static func auto_reveal() -> bool:
	var cf := ConfigFile.new()
	cf.load("user://app.cfg")
	return str(cf.get_value("app", "auto_reveal", "off")) == "on"

static func set_auto_reveal(on: bool) -> void:
	var cf := ConfigFile.new()
	cf.load("user://app.cfg")
	cf.set_value("app", "auto_reveal", "on" if on else "off")
	cf.save("user://app.cfg")

var _auto_key := []
var _auto_no := {}  # room id → true: hidden again by Undo while a player stood in it

func _auto_reveal_check(toks: Array) -> void:
	var rec := current()
	if not Walls.fog_on(rec) or Walls.rooms_of(rec).is_empty() or not _dm_here() or not _table_map(rec):
		return
	var rooms: Array = Walls.rooms_of(rec)
	var bench := _bench()
	var key := [rooms.hash()]
	var at := []  # [the room a player is in, their name]
	for i in toks.size():
		var tk = toks[i]
		if not (tk is Dictionary) or bench.has(i) or tk.has("of") or not (tk.get("me", false) or str(tk.get("owner", "")) != ""):
			continue
		key.append([tk.get("c"), tk.get("r")])
		at.append([Walls.room_at(rooms, MapShade.mid(tk)), str(tk.get("name", "A player"))])
	if key == _auto_key:
		return
	_auto_key = key
	var inside := {}
	for a in at:
		if int(a[0]) >= 0:
			inside[str(rooms[a[0]].get("id", a[0]))] = true
	for id in _auto_no.keys():
		if not inside.has(id):
			_auto_no.erase(id)  # nobody in it now: it reveals again next time
	if not auto_reveal():
		return
	var opened := []
	var who := ""
	for a in at:
		var ri: int = a[0]
		if ri < 0 or rooms[ri].get("shown", false) == true or _auto_no.has(str(rooms[ri].get("id", ri))):
			continue
		for g in Walls.room_groups(rooms):
			if ri in g:
				for j in g:
					if not (j in opened):
						opened.append(j)
		if who == "":
			who = str(a[1])
	if not opened.is_empty():
		_reveal_now.call_deferred(opened, who)

func _reveal_now(opened: Array, who: String) -> void:
	var rec := current()
	var rooms: Array = Walls.rooms_of(rec)
	var ids := []
	for j in opened:
		if j < rooms.size() and rooms[j] is Dictionary:
			Walls.reveal(rec, j, true)
			ids.append(str(rooms[j].get("id", j)))
	walls_saved()
	map_note("%s walked into a hidden room: revealed for everyone." % who, func():
		for k in Walls.rooms_of(rec).size():
			var r = Walls.rooms_of(rec)[k]
			if r is Dictionary and str(r.get("id", k)) in ids:
				Walls.reveal(rec, k, false)
				_auto_no[str(r.get("id", k))] = true
		walls_saved(), 8.0)

# The lights put down on the map, as small flames: the DM's screen only (the players see their light).
func _draw_floor_lights(c: Control) -> void:
	var ls := Walls.lights_of(current())
	if ls.is_empty() or not _dm_here():
		return
	var tool_on: bool = _drawing() and walls_edit.tool == "light"
	var day := Walls.place(current()) == "day"
	for l in ls:
		if l is Dictionary and l.get("at") is Array and str(l.get("on", "")) == "":  # (one on what somebody has: at their token)
			var at := _sq_px(Vector2(float(l.at[0]), float(l.at[1])))
			c.draw_set_transform(Vector2.ZERO)
			MapShade.flame(c, at, (11.0 if tool_on else 8.0) * K.S)
			if day:
				c.draw_circle(at, (11.0 if tool_on else 8.0) * K.S, Color(0, 0, 0, 0.45))  # daylight: unlit

# How far this player sees in the dark, in feet, from their sheet (0: none, "it will be black"): ui/fx/map_shade.gd dark_sight.
func _darkvision() -> int:
	return int(MapShade.dark_of(_computed().get("senses", [])).ft)

# A token under the fog or in the dark (hidden from a player, dimmed for the DM).
# Invisible (a potion, a ring, the spell): its token faded on every map, so the table sees it (the
# user's test, 2026-12-13: "token on map did not fade as to indicate was invisible"). This device's
# own token from its sheet; the others' from the fight's conditions.
func _invisible(tk: Dictionary) -> bool:
	return Fight.invisible(tk, TableNet.running(get_tree()) if is_inside_tree() else null, ch)

# A hidden player's Stealth total (core/hide.gd), 0 when not.
func _hid_n(tk: Dictionary) -> int:
	return load("res://core/hide.gd").on_token(tk, TableNet.running(get_tree()) if is_inside_tree() else null, ch)

func _unseen(i: int) -> bool:
	if is_instance_valid(_shade) and _shade.visible and _shade.unseen.has(i):
		return true
	var toks := _tokens()
	return i >= 0 and i < toks.size() and MapShade.veiled(toks[i])

# The fog areas in the Fog tool (Explore; Gabe's grove): a pale blue dashed edge, no walls.
const AREA_INK := Color(0.63, 0.71, 0.9)

func _draw_fog_areas(c: Control, we) -> void:
	if not Walls.explore_on(current()):
		return
	var lw := maxf(1.5, 2.5 * K.S)
	for a in Walls.fog_areas_of(current()):
		if not (a is Dictionary):
			continue
		var pts := Walls.pts_of(a)
		for i in pts.size():
			c.draw_dashed_line(_sq_px(pts[i]), _sq_px(pts[(i + 1) % pts.size()]), Color(0, 0, 0, 0.5), lw + 2 * K.S, 9 * K.S, true)
			c.draw_dashed_line(_sq_px(pts[i]), _sq_px(pts[(i + 1) % pts.size()]), AREA_INK, lw, 9 * K.S, true)

# The Fog tool's Reveal (hidden room) and Hide (revealed room) in each room's middle, over the
# tokens; in Explore, "Fog area ✕" in each fog area's.
func _draw_fog_pills(c: Control) -> void:
	if not _drawing() or walls_edit.tool != "fog":
		return
	var f: Font = t.fb
	var fs := int(walls_edit.PILL_PX * K.S)
	for ap in walls_edit.area_pills():
		var r: Rect2 = walls_edit.area_pill_rect(ap)
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(t.bg.fill2, 0.92)
		sb.set_corner_radius_all(int(r.size.y / 2.0))
		sb.border_color = Color(AREA_INK, 0.9)
		sb.set_border_width_all(maxi(1, int(1.5 * K.S)))
		sb.shadow_color = Color(0, 0, 0, 0.35)
		sb.shadow_size = int(3 * K.S)
		c.draw_style_box(sb, r)
		var tw := f.get_string_size(walls_edit.AREA_PILL, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		c.draw_string(f, Vector2(r.get_center().x - tw / 2.0, r.get_center().y + fs * 0.36), walls_edit.AREA_PILL, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, t.text)
	for pl in walls_edit.fog_pills():
		var r: Rect2 = walls_edit.pill_rect(pl)
		var text := "Hide" if pl[2] else "Reveal"
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(t.bg.fill2, 0.92) if pl[2] else Color(t.accent, 0.96)
		sb.set_corner_radius_all(int(r.size.y / 2.0))
		sb.border_color = Color(0, 0, 0, 0.75)
		sb.set_border_width_all(maxi(1, int(1.5 * K.S)))
		sb.shadow_color = Color(0, 0, 0, 0.35)
		sb.shadow_size = int(3 * K.S)
		c.draw_style_box(sb, r)
		var tw := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		c.draw_string(f, Vector2(r.get_center().x - tw / 2.0, r.get_center().y + fs * 0.36), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, t.text if pl[2] else t.bg.fill2)

# The tokens the DM hid by hand, on the DM's own map: [[index, middle on screen, radius]] (ui/map_eye.gd).
func _eye_mids() -> Array:
	var out := []
	var toks := _tokens()
	if not toks.any(MapShade.veiled) or not _dm_here():
		return out
	var bench := _bench()
	var sqx: float = _grid()[1].x * _scale
	for i in toks.size():
		if MapShade.veiled(toks[i]) and not bench.has(i) and _body(i) == "":
			var at := _span_center(_drag_to, _span(toks[i])) if i == _drag_token else _token_pos(i, toks[i], bench)
			out.append([i, at, _token_r(toks[i], sqx)])
	return out

# The eye under p: that token's index, -1 for none.
func _eye_at(p: Vector2) -> int:
	var mids := _eye_mids()
	if mids.is_empty():
		return -1
	var bench := _bench()
	var toks := _tokens()
	return MapEye.under(p, mids, range(toks.size()).filter(func(i): return not bench.has(i) and _body(i) != "gone").map(func(i): return _token_pos(i, toks[i], bench)))

# The same, by the token's id (ui/turn_ui.gd: a "?" in the fight's list).
func fog_hides_id(id: String) -> bool:
	var i := _token_index(id) if id != "" else -1
	return i >= 0 and _unseen(i) and not _dm_here()  # not a dead enemy off the map: that one isn't a secret

# A token the player here doesn't see (under the fog, in the dark, or hidden by the DM: ui/map_eye.gd).
func _fog_hides(i: int) -> bool:
	return (_unseen(i) and not _dm_here()) or _body(i) == "gone"

# A dead enemy on this screen (core/bodies.gd look): "" for anyone else, "skull", "bag" or "gone".
func _body(i: int) -> String:
	var toks := _tokens()
	if i < 0 or i >= toks.size() or not (toks[i] is Dictionary) or not Bodies.fallen(toks[i]):
		return ""
	return Bodies.look(toks[i], not is_inside_tree() or _dm_rules())

func _fog_drifts() -> bool:
	return is_instance_valid(_shade) and _shade.visible and _shade.drifts()

# The players' fog drifts, and rests a minute after the map was last touched; a touch sets it going again.
func _fog_step(d: float) -> void:
	if _fog_drifts():
		_shade.step(d)

# ---------- area spells (ui/area_place.gd places one; the burst shows where one landed) ----------

var area_place = null  # placing an area spell: it takes the taps and drags
var walls_edit = null  # the DM's tool strip while it's out (ui/dm_strip.gd): with a tool picked, it takes the taps and drags

# A DM tool is picked on the strip: the map's taps (and, for some, one-finger drags) draw.
func _drawing() -> bool:
	return walls_edit != null and is_instance_valid(walls_edit) and walls_edit.drawing()

# Squares (floats: a square's top-left corner is c, r) at a screen point, and back.
func squares_at(p: Vector2) -> Vector2:
	var g := _grid()
	return ((p - _off) / _scale - g[0]) / g[1]

func _sq_px(v: Vector2) -> Vector2:
	var g := _grid()
	return _off + (g[0] + v * g[1]) * _scale

# The walls changed (drawn, or a door opened): saved with the map, sent to every screen.
func walls_saved() -> void:
	if is_instance_valid(walls_edit):
		walls_edit.did()  # what this step changed, for its Undo
	MP.touch(current())
	if on_save.is_valid():
		on_save.call()
	mark_3d_dirty()
	var net = TableNet.running(get_tree()) if is_inside_tree() else null
	if net != null and net.role != "":
		net.walls_changed(current())
	_reach_key = []
	_canvas.queue_redraw()
	mark_3d_dirty()

# Only the DM sees the walls (the players see the picture's own).
func _dm_here() -> bool:
	var net = TableNet.running(get_tree()) if is_inside_tree() else null
	return (net != null and net.role != "" and net.is_dm()) or TableNet.is_dm_profile(ch)

# The knobs the DM taps to open or close a door; red with a shackle when it's locked. Over the
# arrows and the tokens' rings, so an aim through a doorway never hides one (the user, 2026-12-10).
func _draw_knobs(c: Control) -> void:
	var walls: Array = Walls.of(current())
	if walls.is_empty() or not (_drawing() or _dm_here()) or (_drawing() and walls_edit.copy_check()):
		return
	var col := Color(0.4, 0.75, 1.0)
	for w in walls:
		if not (w is Dictionary) or str(w.get("k", "")) != "door":
			continue
		var m := (_sq_px(Walls.a_of(w)) + _sq_px(Walls.b_of(w))) / 2.0
		var kc: Color = Color(0.92, 0.3, 0.25) if Walls.locked(w) else col
		if Walls.locked(w):
			c.draw_arc(m - Vector2(0, 7 * K.S), 4 * K.S, PI, TAU, 12, Color(0, 0, 0, 0.6), 4 * K.S, true)
			c.draw_arc(m - Vector2(0, 7 * K.S), 4 * K.S, PI, TAU, 12, kc, 2 * K.S, true)
		c.draw_circle(m, 7 * K.S, Color(0.08, 0.1, 0.14, 0.92))
		c.draw_arc(m, 7 * K.S, 0, TAU, 20, kc, 1.5 * K.S, true)
		if w.get("open", false) != true:
			c.draw_circle(m, 3.2 * K.S, kc)

# The DM's: a spell's name and whose on the top of its circle ("Darkness · Eri"; core/veils.gd).
func _draw_veils(c: Control, toks: Array) -> void:
	if is_instance_valid(_shade) and _shade.visible:
		_shade.veil.names(c, _shade, t.fb, _sq_px, K.S)
	if not _dm_here():
		return
	for v in MapShade.Veils.of(current()):
		var said: String = MapShade.Veils.title(v, toks)
		var fs := int(12 * K.S)
		var box := ClashTags.veil_box(self, v, toks, _sq_px)
		var st := StyleBoxFlat.new()
		st.bg_color = Color(0.07, 0.09, 0.12, 0.94)
		st.set_corner_radius_all(int(10.5 * K.S))
		st.set_border_width_all(maxi(1, int(1.2 * K.S)))
		st.border_color = {"dark": Color(0.62, 0.47, 0.93), "fog": Color(0.92, 0.95, 0.98), "hush": Color(0.5, 0.78, 0.98)}[v.k]
		c.draw_style_box(st, box)
		c.draw_string(t.fb, box.position + Vector2(9 * K.S, 15 * K.S), said, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0.95, 0.96, 0.98))
	ClashTags.paint(c, self, _sq_px)

func _draw_walls(c: Control) -> void:
	var walls: Array = Walls.of(current())
	var editing: bool = _drawing()
	if editing and walls_edit.copy_check():
		walls_edit.copy.draw(c)  # the colour copy's walls, up for the check, in place of the map's own
		return
	if not walls.is_empty() and not editing and not _dm_here():
		MapShade.draw_doors(c, walls, _sq_px, Color(t.accent, 0.95), _shade if is_instance_valid(_shade) else null, Walls.door_tex(current()))
		return
	if (walls.is_empty() and not editing) or not (editing or _dm_here()):
		return
	var lw := 3.0 * K.S
	if editing and walls_edit.tool != "fog":
		# The rooms, lightly tinted, so the DM sees which are closed; a room inside a room (or a
		# yard) is cut out of the one round it, so it isn't tinted twice.
		var rooms: Array = Walls.rooms_of(current())
		for ri in rooms.size():
			for poly in Walls.area_polys(rooms, ri):
				var pts := PackedVector2Array()
				for q in poly:
					pts.append(_sq_px(q))
				if pts.size() >= 3 and Geometry2D.triangulate_polygon(pts).size() > 0:
					c.draw_colored_polygon(pts, Color(t.accent, 0.16))
	for w in walls:
		if not (w is Dictionary):
			continue
		var a := _sq_px(Walls.a_of(w))
		var b := _sq_px(Walls.b_of(w))
		match str(w.get("k", "wall")):
			"door":
				var col := Color(0.4, 0.75, 1.0)
				if w.get("open", false) == true:
					c.draw_dashed_line(a, b, Color(col, 0.75), lw * 0.8, 6 * K.S, true)
				else:
					c.draw_line(a, b, Color(0, 0, 0, 0.5), lw * 2.2, true)
					c.draw_line(a, b, col, lw * 1.5, true)
			"window":
				c.draw_line(a, b, Color(0, 0, 0, 0.4), lw * 1.8, true)
				c.draw_line(a, b, Color(0.7, 0.95, 1.0), lw * 0.7, true)
				c.draw_dashed_line(a, b, Color(1.0, 0.62, 0.2), lw * 1.2, 4 * K.S, true)
			_:
				c.draw_line(a, b, Color(0, 0, 0, 0.45), lw * 1.9, true)
				c.draw_line(a, b, Color(1.0, 0.62, 0.2), lw, true)
		if editing:
			if walls_edit.tool == "handles":
				for q in [a, b]:  # square handles to drag
					c.draw_rect(Rect2(q - Vector2(5, 5) * K.S, Vector2(10, 10) * K.S), Color(0, 0, 0, 0.7))
					c.draw_rect(Rect2(q - Vector2(4, 4) * K.S, Vector2(8, 8) * K.S), Color.WHITE)
			else:
				c.draw_circle(a, 3 * K.S, Color.WHITE)
				c.draw_circle(b, 3 * K.S, Color.WHITE)
	if not editing:
		return
	var we = walls_edit
	if we.tool == "nogo":
		_draw_nogo(c, we)
		return
	if we.tool == "fog":
		_draw_fog_areas(c, we)  # its buttons go over the tokens (_draw_fog_pills)
		if we.fog_draw == "":
			return
	else:
		# Loose ends, red: a wall's end that meets no other wall (a gap a walk could get through).
		for q in we.loose_ends():
			var lp := _sq_px(q)
			c.draw_circle(lp, 6.5 * K.S, Color(0, 0, 0, 0.6))
			c.draw_circle(lp, 5 * K.S, Color(0.92, 0.27, 0.22))
	var area_ink: Color = AREA_INK if we.tool == "fog" else t.accent
	if we.tool == "things" and not we.many.last.is_empty():
		# The area just filled, while its card is up (Again, Thinner, Thicker).
		var pts: PackedVector2Array = we.many.last.pts
		for i in pts.size():
			c.draw_dashed_line(_sq_px(pts[i]), _sq_px(pts[(i + 1) % pts.size()]), Color(area_ink, 0.8), 2 * K.S, 8 * K.S, true)
	if we.area_way() == "shape":
		for i in we.run.size() - 1:  # an area has no walls to show its corners joined so far
			c.draw_line(_sq_px(Vector2(we.run[i])), _sq_px(Vector2(we.run[i + 1])), area_ink, maxf(1.5, 2.5 * K.S), true)
	if we.run.size() > 0:
		# Shape: the first corner ringed (back to it closes the room), the last one where the next
		# piece starts, and (a mouse) the line to the pointer.
		var first := _sq_px(Vector2(we.run[0]))
		var from := _sq_px(Vector2(we.run[we.run.size() - 1]))
		if we.run.size() >= 3:
			c.draw_arc(first, 11 * K.S, 0, TAU, 24, Color(t.accent, 0.95), 2.5 * K.S, true)
		c.draw_circle(from, 7 * K.S, Color(1, 1, 1, 0.25))
		c.draw_arc(from, 7 * K.S, 0, TAU, 20, Color.WHITE, 1.5 * K.S, true)
		if we.hover.x >= 0:
			var to := _sq_px(we.pt(squares_at(we.hover)))
			c.draw_dashed_line(from, to, Color(1, 1, 1, 0.85), 2 * K.S, 6 * K.S, true)
			c.draw_arc(to, 9 * K.S, 0, TAU, 20, Color.WHITE, 2 * K.S, true)
	if we.press != we.NONE:
		var ink := Color(1, 1, 1, 0.9)
		if we.painting():
			c.draw_arc(_sq_px(we.now), we.many.reach() * (_sq_px(Vector2(1, 0)) - _sq_px(Vector2.ZERO)).x, 0, TAU, 40, area_ink, 2 * K.S, true)
		match str(we.area_way() if we.tool in ["fog", "things"] else we.tool):
			"loop":
				var line := PackedVector2Array()
				for q in we.path:
					line.append(_sq_px(q))
				if line.size() >= 2:
					c.draw_polyline(line, Color(0, 0, 0, 0.5), 5 * K.S, true)
					c.draw_polyline(line, area_ink, 2.5 * K.S, true)
					c.draw_dashed_line(line[line.size() - 1], line[0], area_ink, 2 * K.S, 6 * K.S, true)
			"box":
				var a := _sq_px(we.pt(we.press))
				var b := _sq_px(we.pt(we.now))
				for e in [[a, Vector2(b.x, a.y)], [Vector2(b.x, a.y), b], [b, Vector2(a.x, b.y)], [Vector2(a.x, b.y), a]]:
					c.draw_dashed_line(e[0], e[1], ink, 2 * K.S, 7 * K.S, true)
			"round":
				var ro: Array = we.ring_of(we.press, we.now)
				var o: Vector2 = ro[0]
				var pts := Walls.ring_pts(o, ro[1])
				for i in pts.size():
					if i % 2 == 0:
						c.draw_line(_sq_px(pts[i]), _sq_px(pts[(i + 1) % pts.size()]), ink, 2 * K.S, true)
				c.draw_circle(_sq_px(o), 4 * K.S, ink)
			"door", "window":
				var line := PackedVector2Array()
				for q in we.path:
					line.append(_sq_px(q))
				if line.size() >= 2:
					c.draw_polyline(line, Color(0.4, 0.75, 1.0, 0.9) if we.tool == "door" else Color(0.55, 0.9, 0.95, 0.9), 6 * K.S, true)

# The DM taps a door's knob: it opens or closes (opening a locked one unlocks it). True when one
# was tapped.
func _door_tap(p: Vector2) -> bool:
	var k := door_at(p)
	if k < 0:
		return false
	var w: Dictionary = Walls.of(current())[k]
	w["open"] = w.get("open", false) != true
	if w.open:
		w.erase("locked")
		w.erase("lock_side")  # a player's bolt goes with the lock (else the DM's next lock is their bolt)
	walls_saved()
	return true

# The door whose knob is under p (the DM's map; within r, scaled), else -1.
func door_at(p: Vector2, r := 14.0) -> int:
	if not _dm_here():
		return -1
	var walls: Array = Walls.of(current())
	for k in walls.size():
		var w = walls[k]
		if w is Dictionary and str(w.get("k", "")) == "door" and p.distance_to((_sq_px(Walls.a_of(w)) + _sq_px(Walls.b_of(w))) / 2.0) <= r * K.S:
			return k
	return -1

# A press right on a knob (its drawn circle, a little more): the door's, not the token's standing in
# the doorway (the user, 2026-12-10).
func on_knob(p: Vector2) -> bool:
	return door_at(p, 9.0) >= 0

var _menu_wall := -1  # set by 3D wall raycast right before MapMenu.open

# The non-door wall or window segment right under p (the DM's map; never triggered at a square's
# middle), else -1.
func wall_at(p: Vector2, r := 12.0) -> int:
	if not _dm_here():
		return -1
	var walls: Array = Walls.of(current())
	if _menu_wall >= 0 and _menu_wall < walls.size():
		return _menu_wall
	var sq_px_w := maxf(1.0, _grid()[1].x * _scale)
	var tol := clampf((r * K.S) / sq_px_w, 0.08, 0.24)
	var sq := squares_at(p)
	var best := -1
	var best_d := tol
	for k in walls.size():
		var w = walls[k]
		if not (w is Dictionary) or str(w.get("k", "wall")) == "door":
			continue
		var d := sq.distance_to(Geometry2D.get_closest_point_to_segment(sq, Walls.a_of(w), Walls.b_of(w)))
		if d <= best_d:
			best_d = d
			best = k
	return best

func set_map_wall_tex(tex_id: String) -> void:
	var rec := current()
	if rec.is_empty():
		return
	if tex_id == "" or tex_id == "auto" or not (tex_id in Walls.WALL_TEX_IDS):
		rec.erase("wall_tex")
	else:
		rec["wall_tex"] = tex_id
	walls_saved()
	mark_3d_dirty()

func set_map_door_tex(tex_id: String) -> void:
	var rec := current()
	if rec.is_empty():
		return
	if tex_id == "" or tex_id == "oak" or not (tex_id in Walls.DOOR_TEX_IDS):
		rec.erase("door_tex")
	else:
		rec["door_tex"] = tex_id
	if tex_id == "secret":  # hidden (again): also those a player has shut
		for w in Walls.of(rec):
			if w is Dictionary and Walls.seg_tex(w) == "":
				w.erase("found")
	walls_saved()
	mark_3d_dirty()

func set_segment_tex(idx: int, tex_id: String) -> void:
	var walls: Array = Walls.of(current())
	if idx < 0 or idx >= walls.size() or not (walls[idx] is Dictionary):
		return
	var w: Dictionary = walls[idx]
	var cleaned := Walls.seg_tex({"k": str(w.get("k", "wall")), "tex": tex_id})
	w.erase("found")
	if cleaned == "":
		w.erase("tex")
		w.erase("solo")
	else:
		w["tex"] = cleaned
		if str(w.get("k", "wall")) != "door":
			w["solo"] = true
	walls_saved()
	mark_3d_dirty()

func set_room_wall_tex(room_id: String, tex_id: String) -> int:
	if room_id == "":
		return 0
	var rec := current()
	var walls: Array = Walls.of(rec)
	var cleaned := Walls.seg_tex({"k": "wall", "tex": tex_id})
	var touched_room := false
	for rm in Walls.rooms_of(rec):
		if rm is Dictionary and str(rm.get("id", "")) == room_id:
			if cleaned == "":
				rm.erase("wall_tex")
			else:
				rm["wall_tex"] = cleaned
			touched_room = true
	var count := 0
	for w in walls:
		if w is Dictionary and str(w.get("k", "wall")) != "door" and str(w.get("room", "")) == room_id:
			w.erase("solo")
			if cleaned == "":
				w.erase("tex")
			else:
				w["tex"] = cleaned
			count += 1
	if count > 0 or touched_room:
		walls_saved()
		mark_3d_dirty()
	return count

# Locks a door (shut: a monster's walk doesn't open it; the user, 2026-12-10) or unlocks it, from
# the map menu on its knob.
func lock_door(k: int, on: bool) -> void:
	var walls: Array = Walls.of(current())
	if k < 0 or k >= walls.size() or str(walls[k].get("k", "")) != "door":
		return
	# The DM's lock is a lock, not a player's bolt from one side (core/checks.gd lock_side).
	walls[k].erase("lock_side")
	if on:
		walls[k]["locked"] = true
		walls[k]["open"] = false
	else:
		walls[k].erase("locked")
	walls_saved()
var _bursts: Array = []  # [{at, feet, t0, from (or null), fx, rect}]: spells landing (ui/fx/spell_fx.gd)
var _swings: Array = []  # attacks playing (ui/fx/attack_fx.gd start): arrows flying, swords swinging
var _burst_seen := {}
var _fx_layer: Control  # the effects' shader rects, over the tokens, under the bars
var _fx_top: Control  # over the effects: the tokens caught in one, see-through, so they aren't lost in the fire
var _tok_drawn: Array = []  # [token, where, radius] as last drawn on the map

# A new "area" line in the table's history (core/table_net.gd): the bead flies from the caster,
# then the spell's effect burns over the area (the user, 2026-12-08), on every screen.
# Whether the monster's card open here shows this asked save (core/table_net.gd _card_shows):
# then the DM's floating card for it isn't needed.
func asked_open(hid: String) -> bool:
	if not is_inside_tree() or _sel < 0 or _sel >= _tokens().size() or not is_instance_valid(_card_node) or not _card_node.is_visible_in_tree():
		return false
	var st: Dictionary = card_state.get(str(_tokens()[_sel].get("id", "")), {})
	for x in st.get("asked", []):
		if str(x.get("id", "")) == hid:
			return true
	return st.get("goes_sent") is Dictionary and str(st.goes_sent.get("id", "")) == hid  # the save that went with a hit

# A save the DM asked for came back (ui/dm_card.gd _asked_rows): the monster's card shows it.
func _asked_back() -> void:
	var net = TableNet.running(get_tree()) if is_inside_tree() else null
	if net == null or _sel < 0 or _sel >= _tokens().size():
		return
	var st: Dictionary = card_state.get(str(_tokens()[_sel].get("id", "")), {})
	if not (st.has("asked") or st.has("goes_sent")) or int(st.get("typing", -1)) >= 0:
		return
	var sig := ""
	for x in st.get("asked", []) + ([st.goes_sent] if st.has("goes_sent") else []):
		var e: Dictionary = net.log_entry(str(x.id))
		sig += "%s%d%d," % [str(x.id), int(e.has("taken")), int(e.get("undone", false))]
	if sig != str(st.get("asked_sig", "")):
		st["asked_sig"] = sig
		_show_token_bar()

func _area_landed() -> void:
	var net = TableNet.running(get_tree())
	if net == null:
		return
	for e in net.combat_log:
		var k := str(e.get("k", ""))
		if k in ["area", "heal", "fx"] and not _burst_seen.has(str(e.id)):
			_burst_seen[str(e.id)] = true
			if k != "area":
				if e.has("auras"):
					_canvas.queue_redraw()  # a ring on, or off (_draw_auras)
				if net.line_age(e) < 8.0 and not e.get("undone", false):
					_one_landed(e, net)
				continue
			if net.line_age(e) < 8.0 and (e.has("c") or e.has("mx")):
				var from = Vector2(float(e.fc), float(e.fr)) if e.has("fc") else null
				var area: Dictionary = Area.from_entry(e)
				var mid := Vector2(float(e.mx), float(e.my)) if e.has("mx") else Vector2(float(e.get("c", 0)), float(e.get("r", 0)))
				_bursts.append({"at": mid, "area": area, "feet": int(e.get("feet", 20)), "t0": Time.get_ticks_msec(), "from": from,
					"fx": str(e.get("fx", "")), "dt": str(e.get("dt", "")), "has": SpellFx.shader(str(e.get("fx", ""))) != null})
	if _bursts.size():
		set_process(true)
	if is_instance_valid(_shade) and _shade.veil.lies.size() + Lying.lines(net).size() > 0:
		_canvas.queue_redraw()  # one lies there now, moved or is over
	mark_3d_dirty()

# ---------- effects on one creature (ui/fx: a heal, a teleport, a Wild Shape), on every screen ----------

# A heal (its line in the history: the token of who got it) or an "fx" line (a teleport: where it
# left and where it landed).
func _one_landed(e: Dictionary, net) -> void:
	if str(e.get("fx", "")) == "attack":
		_attack_landed(e)
		return
	for x in SpellFx.token_effects(e, _tokens(), str(net.device_id())):
		if MapShade.veiled(x.tk) and not _dm_here():
			continue
		var b := _tok_burst(x.tk, x.fx, "", float(x.delay), bool(x.arriving), x.sq)
		if x.has("shape_from") and not b.is_empty():
			# Wild Shape: the token keeps its old picture until the swirl is at its brightest (_shape_hold).
			b["tid"] = str(x.tk.get("id", ""))
			b["shape_from"] = str(x.shape_from)

# An attack (ui/fx/attack_fx.gd): from the attacker's token to its target's, both on this map.
func _attack_landed(e: Dictionary) -> void:
	var net = TableNet.running(get_tree())
	if net == null or net.line_age(e) > AttackFx.FRESH:
		return
	var a := {}
	var b := {}
	var bench := _bench()
	var toks := _tokens()
	for i in toks.size():
		if bench.has(i):
			continue
		var id := str(toks[i].get("id", ""))
		if id != "" and id == str(e.get("from_id", "")):
			a = toks[i]
		if id != "" and id == str(e.get("to_id", "")):
			b = toks[i]
	if a.is_empty() or b.is_empty() or a == b:
		return
	_swings.append(AttackFx.start(e, a, b))
	set_process(true)
	mark_3d_dirty()

func _draw_swings(c: Control) -> void:
	_swings = _swings.filter(func(p): return not AttackFx.done(p))
	if _swings.is_empty():
		return
	var g := _grid()
	var to_px := func(q: Vector2) -> Vector2: return _off + (g[0] + q * g[1]) * _scale
	for p in _swings:
		AttackFx.draw(c, p, to_px, g[1].x * _scale)

# An effect around a token: a square 3 of its squares wide on its middle (its rim at 0.4 in the
# shader). at: its top left square, if not where it stands now (a teleport's start); delay: seconds.
func _tok_burst(tk: Dictionary, fx: String, dt: String, delay := 0.0, arriving := false, at = null) -> Dictionary:
	if SpellFx.shader(fx) == null:
		return {}
	var n := _span(tk)
	var sq: Vector2 = at if at is Vector2 else Vector2(float(tk.get("c", 0)), float(tk.get("r", 0)))
	var mid := sq + Vector2(n, n) * 0.5
	var b := {"at": mid, "area": {"shape": "sphere", "size": 5, "at": mid}, "feet": 5, "from": null,
		"t0": Time.get_ticks_msec() + int(delay * 1000.0), "fx": fx, "dt": dt, "has": true, "tok": n,
		"life": SpellFx.life_for(fx), "arriving": arriving}
	_bursts.append(b)
	set_process(true)
	mark_3d_dirty()
	return b

# While a Wild Shape's swirl rises, the token's picture before it: the beast's key, "" for their
# own, null when none plays (the user, 2026-12-09: the effect, then the token becomes the shape).
func _shape_hold(tk: Dictionary):
	var id := str(tk.get("id", "-"))
	for b in _bursts:
		if str(b.get("tid", "")) == id and b.has("shape_from"):
			if float(Time.get_ticks_msec() - int(b.t0)) / 1000.0 < float(b.life) * 0.45:
				return str(b.shape_from)
	return null

# A teleport made on this device (Misty Step, the DM's monster's): its line for every screen.
func _jump_said(tk: Dictionary, was: Vector2i, to: Vector2i, what: String) -> void:
	SpellFx.jumped(TableNet.running(get_tree()) if is_inside_tree() else null, tk, was, to, what)

func _fx_rect(b: Dictionary) -> ColorRect:
	if is_instance_valid(b.get("rect")) and b.get("rect") is ColorRect:
		return b.rect
	if not is_instance_valid(_fx_layer):
		_fx_layer = Control.new()
		_fx_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_fx_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		add_child(_fx_layer)
		move_child(_fx_layer, _canvas.get_index() + 1)
	var r := ColorRect.new()
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Its look, coloured by the damage type, in the area's shape (Antigravity's effects, 2026-12-09).
	r.material = SpellFx.material(str(b.fx), str(b.get("dt", "")), b.area, float(b.get("life", SpellFx.LIFE)), bool(b.get("arriving", false)))
	_fx_layer.add_child(r)
	if not is_instance_valid(_fx_top):
		_fx_top = Control.new()
		_fx_top.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_fx_top.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_fx_top.draw.connect(_draw_fx_top)
		_fx_layer.add_child(_fx_top)
	_fx_layer.move_child(_fx_top, -1)
	b["rect"] = r
	return r

# The tokens under a burning effect, drawn again over it: faint while the fire is bright, then
# whole again as it dies down, with their rim always clear (last night's downside: the fire hid
# them for 3 seconds).
func _draw_fx_top() -> void:
	var now := Time.get_ticks_msec()
	for td in _tok_drawn:
		var at: Vector2 = td[1]
		var rt: float = td[2]
		var a := 0.0
		for b in _bursts:
			if not (is_instance_valid(b.get("rect")) and b.get("rect") is ColorRect) or not b.rect.visible:
				continue
			var rr: Rect2 = Rect2(b.rect.position, b.rect.size)
			if at.distance_to(rr.get_center()) > rr.size.x / 2.4 * 1.42 + rt:  # a cube's corners too
				continue
			var age := float(now - int(b.t0)) / 1000.0 - (SpellFx.FLY if b.from != null else 0.0)
			# 0.55 while it burns, up to 1.0 over its last second.
			a = maxf(a, 0.55 + 0.45 * clampf((age - (SpellFx.LIFE - 1.0)) / 1.0, 0.0, 1.0))
		if a > 0.0:
			_draw_token(_fx_top, td[0], at, rt, false, a)

# ---------- rings that stay on a token while a spell lasts (the user's pick D, 2026-12-09) ----------
# Spirit Guardians' spirits circling at its 15 ft, Fire Shield's flames close round the token
# (ui/fx/aura_ring.gdshader), following the token: yours from your sheet, a player's from their
# device's line (core/table_net.gd auras_of). Between the map's picture and the tokens.
var _aura_rects := {}  # "token id|spell" → its ColorRect
var _aura_t := 0.0
var _aura_set := 0.0

func _auras_for(tk: Dictionary) -> Array:
	if tk.get("me", false):
		return [] if TableNet.is_dm_profile(ch) else SpellFx.auras_of_sheet(ch)
	var o := str(tk.get("owner", ""))
	var net = TableNet.running(get_tree()) if is_inside_tree() else null
	return (net.auras_of(o) if o != "" else net.mon_auras(tk)) if net != null else []

func _draw_auras() -> void:
	var seen := {}
	var g := _grid()
	var sqx: float = g[1].x * _scale
	for td in _tok_drawn:
		var tk: Dictionary = td[0]
		for a in _auras_for(tk):
			var key := "%s|%s" % [str(tk.get("id", "")), str(a.get("name", ""))]
			seen[key] = true
			var sig := JSON.stringify(a)
			var r = _aura_rects.get(key)
			if not (is_instance_valid(r) and r is ColorRect) or str(r.get_meta("sig", "")) != sig:
				if is_instance_valid(r) and r is ColorRect:
					r.queue_free()
				r = ColorRect.new()
				r.mouse_filter = Control.MOUSE_FILTER_IGNORE
				r.show_behind_parent = true  # after the map's picture (_back), before the tokens
				r.material = SpellFx.aura_material(a)
				r.set_meta("sig", sig)
				(r.material as ShaderMaterial).set_shader_parameter("t", _aura_t)
				_canvas.add_child(r, false, Node.INTERNAL_MODE_FRONT)
				_aura_rects[key] = r
			var pl: Array = SpellFx.aura_place(a, td[1], maxf(float(td[2]), 9 * K.S), sqx, MP.feet(current()), _span(tk))
			r.position = pl[0].position
			r.size = pl[0].size
			(r.material as ShaderMaterial).set_shader_parameter("ring", pl[1])
			(r.material as ShaderMaterial).set_shader_parameter("inner", pl[2])
	for key in _aura_rects.keys():
		if not seen.has(key):
			if is_instance_valid(_aura_rects[key]):
				_aura_rects[key].queue_free()
			_aura_rects.erase(key)
	if not _aura_rects.is_empty():
		set_process(true)

# The rings move (12 times a second on a phone, 20 on a computer, while the map shows).
func _aura_step(d: float) -> void:
	if _aura_rects.is_empty() or not is_visible_in_tree():
		return
	_aura_t += d
	if _aura_t - _aura_set < SpellFx.aura_step_s():  # 12 times a second on a phone, 20 on a computer
		return
	_aura_set = _aura_t
	for r in _aura_rects.values():
		if is_instance_valid(r):
			(r.material as ShaderMaterial).set_shader_parameter("t", _aura_t)

# Redraws while a burst plays, then stops.
func _process(_d: float) -> void:
	_aura_step(_d)
	_fog_step(_d)
	if is_3d():
		if not _bursts.is_empty() or not _swings.is_empty() or not _points.is_empty() or _fog_drifts():
			wake_3d_fx()
		elif _aura_rects.is_empty():
			set_process(false)
		return
	if not _swings.is_empty():
		_canvas.queue_redraw()
	if _bursts.is_empty() and not _points.is_empty():
		_canvas.queue_redraw()
		return
	if _bursts.is_empty():
		if _aura_rects.is_empty() and _swings.is_empty() and not _fog_drifts():
			set_process(false)
		if is_instance_valid(_fx_top):
			_fx_top.queue_redraw()  # clears the last tokens it drew
		return
	_canvas.queue_redraw()
	if is_instance_valid(_fx_top):
		_fx_top.queue_redraw()

func _draw_bursts(c: Control) -> void:
	var now := Time.get_ticks_msec()
	var g := _grid()
	var keep := []
	for b in _bursts:
		var el := float(now - int(b.t0)) / 1000.0
		var fly: float = SpellFx.FLY if b.from != null else 0.0
		var at: Vector2 = _off + (g[0] + b.at * g[1]) * _scale
		var r: float = float(b.feet) / MP.feet(current()) * g[1].x * _scale
		var has_fx: bool = b.get("has", false)
		var age := el - fly
		if age > (float(b.get("life", SpellFx.LIFE)) + (0.1 if b.has("tok") else 0.8) if has_fx else 1.3):
			if is_instance_valid(b.get("rect")) and b.get("rect") is ColorRect:
				b.rect.queue_free()
			continue
		keep.append(b)
		if age < 0.0 and b.from == null:
			continue  # waiting its turn (a teleport's arrival)
		if age < 0.0:
			SpellFx.bead(c, _off + (g[0] + b.from * g[1]) * _scale, at, el / fly, K.S)
		elif has_fx:
			var rect := _fx_rect(b)
			var to_px := func(q: Vector2) -> Vector2: return _off + (g[0] + q * g[1]) * _scale
			var rr := SpellFx.rect_for(b.area, MP.feet(current()), to_px, g[1].x * _scale, b.at, int(b.feet))
			if b.has("tok"):  # on one creature: 3 of its squares wide
				var side: float = g[1].x * _scale * 3.0 * float(b.tok)
				rr = Rect2(to_px.call(b.at) - Vector2(side, side) / 2.0, Vector2(side, side))
			rect.position = rr.position
			rect.size = rr.size
			(rect.material as ShaderMaterial).set_shader_parameter("age", age)
		elif str(b.area.get("shape", "sphere")) != "sphere":
			# A cone, a line or a cube with no look of its own: the shape flashes and fades.
			var f := clampf(age / 1.3, 0.0, 1.0)
			var pts := PackedVector2Array()
			for q in Area.outline(b.area, MP.feet(current())):
				pts.append(_off + (g[0] + q * g[1]) * _scale)
			if pts.size() >= 3:
				c.draw_colored_polygon(pts, Color(1.0, 0.6, 0.2, 0.55 * (1.0 - f)))
				pts.append(pts[0])
				c.draw_polyline(pts, Color(1.0, 0.85, 0.4, 1.0 - f), (5.0 - 3.0 * f) * K.S, true)
		else:
			var f := clampf(age / 1.3, 0.0, 1.0)
			c.draw_circle(at, r * (0.3 + 0.7 * f), Color(1.0, 0.55, 0.15, 0.45 * (1.0 - f)))
			for k in 3:
				var rk := r * clampf(f * 1.25 - k * 0.18, 0.05, 1.0)
				c.draw_arc(at, rk, 0, TAU, 64, Color(1.0, 0.75 - k * 0.2, 0.3, (1.0 - f) * 0.9), (6 - k * 1.5) * K.S, true)
	_bursts = keep

# ---------- the fight on the map (core/fight.gd, ui/turn_ui.gd) ----------

var _ruler_on := false
var _ruler: Array = []  # [from square, to square] while measuring
var _ruler_fixed := false  # Measure from here: the start stays, presses move the end
var _ruler_tok := ""  # …from this token: the line starts at its middle, counts from its nearest square
var _fight_chip_on := false

# ---------- the map's menu (ui/map_menu.gd): hold or right-click ----------

var _hold_timer: Timer
var _held := false  # the press became a hold: its lifting does nothing else

func _hold_start() -> void:
	if not is_instance_valid(_hold_timer):
		_hold_timer = Timer.new()
		_hold_timer.one_shot = true
		_hold_timer.wait_time = 0.5
		add_child(_hold_timer)
		_hold_timer.timeout.connect(func():
			if _moved or _touch.size() > 1 or not is_inside_tree():
				return
			_held = true
			_drag_token = -1
			_canvas.queue_redraw()
			if _dm_here() and _token_at(_press_at) < 0 and FightChips.hold(self, _press_at):
				return  # a paused fight's chip: End it
			MapMenu.open(self, _press_at))
	_hold_timer.start()

func _hold_stop() -> void:
	if is_instance_valid(_hold_timer):
		_hold_timer.stop()

# Measure from here: the ruler on, from a square or a token, until the bar's Ruler stops it.
func measure_from(sq: Vector2i, tok_id := "") -> void:
	_ruler_on = true
	_ruler_fixed = true
	_ruler_tok = tok_id
	_ruler = [sq, sq]
	_rebuild_bar()
	_canvas.queue_redraw()
	map_note("Drag or tap where to. Double-tap, or Ruler × on the bar, stops it." if OS.has_feature("mobile") else "Click or drag where to. Double-click, right-click, Esc or Ruler × on the bar stops it.", Callable(), 5.0)

# Esc puts the ruler away too (before the Map screen's Esc, which closes it).
func _unhandled_input(ev: InputEvent) -> void:
	if _ruler_on and ev is InputEventKey and ev.pressed and ev.keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		stop_ruler()

# A double-tap (a double-click) anywhere on the map while measuring puts the ruler away (the user,
# 2026-12-11, after the game: the players' first question was "how do i make the ruler go away", and
# "double-clicking on a drawn ruler would remove the ruler and turn off ruler mode"). Anywhere, as the
# line is thin to hit on a phone; its lifting does nothing else (a token there isn't picked).
func _ruler_double() -> void:
	_hold_stop()
	stop_ruler()
	_held = true
	_drag_token = -1

func stop_ruler() -> void:
	_ruler_on = false
	_ruler_fixed = false
	_ruler_tok = ""
	_ruler = []
	_rebuild_bar()
	_canvas.queue_redraw()

# Insert here (Add a token here, for a player's own map): the + Token window, what's picked on this square.
var _place_at = null  # Vector2i, or null: the middle of the view
var _place_spot := Vector2.ZERO  # just where it was held (squares): a piece two squares wide goes to the side held

func add_token_at(sq: Vector2i, spot = null) -> void:
	_place_at = sq
	_place_spot = spot if spot is Vector2 else Vector2(sq) + Vector2(0.5, 0.5)
	await _open_picker()

# Where a piece from the window goes (ui/pieces_tab.gd): the place held, else the middle of what's on the screen.
func insert_spot() -> Vector2:
	if _place_at != null:
		return _place_spot
	if is_3d() and is_instance_valid(_view3d):
		return Vector2(_view3d.cam_focus.x, _view3d.cam_focus.z)
	return squares_at(size / 2.0)

func remove_token(i: int) -> void:
	var toks := _tokens()
	if i < 0 or i >= toks.size():
		return
	_close_pop()
	var gone_id := str(toks[i].get("id", ""))
	toks.remove_at(i)
	untarget(gone_id)  # nobody attacks a token that's gone
	_sel = -1
	_changed()
	_show_token_bar()
	_canvas.queue_redraw()

# The square held, while its menu is open.
var _menu_mark := {}

func _draw_menu_mark(c: Control) -> void:
	if _menu_mark.is_empty():
		return
	var pop = _menu_mark.get("pop")
	if pop == null or not is_instance_valid(pop) or pop.is_queued_for_deletion():
		_menu_mark = {}
		return
	var side: Vector2 = _grid()[1] * _scale
	var r := Rect2(_square_center(_menu_mark.sq) - side / 2.0, side)
	c.draw_rect(r, Color(t.accent, 0.3))
	c.draw_rect(r, t.accent, false, 2.5 * K.S)

# Point here: a ring on the square on every screen at the table, for a few seconds.
const POINT_MS := 3500
var _points: Array = []  # [{sq, who, t0}]

func point(sq: Vector2i) -> void:
	_points.append({"sq": sq, "who": "", "t0": Time.get_ticks_msec()})
	set_process(true)
	wake_3d_fx()
	var net = TableNet.running(get_tree()) if is_inside_tree() else null
	if net != null and net.role != "":
		var who := "The DM" if TableNet.is_dm_profile(ch) or net.is_dm() else str(U.dg(ch, "identity").get("name", ""))
		net.point_at(net.shared_file, sq, who)

# Where a player's dice land on this map (ui/dice_hand.gd), in the window: beside their token (id; "":
# this device's own), on the side away from whoever it's attacking, inside the part of the map that
# shows. The middle of that part when the token isn't here to see. {at, beside: 1 right of `at`, -1
# left of it, 0 round it}, {} with no map up.
func dice_spot(id: String) -> Dictionary:
	if current().is_empty() or not is_visible_in_tree():
		return {}
	var a := _view_area()
	var at := a.get_center()
	var side := 0
	var toks := _tokens()
	for i in toks.size():
		var tk: Dictionary = toks[i]
		if not (tk.get("me", false) == true if id == "" else str(tk.get("id", "")) == id) or _fog_hides(i):
			continue
		var here := _dice_foot(i, tk)
		if here.x <= -9000.0:
			break
		side = 1
		for k in toks.size():
			if str(tk.get("target", "")) != "" and str(toks[k].get("id", "")) == str(tk.target) and _dice_foot(k, toks[k]).x > here.x + 1.0:
				side = -1
		var r: float = _grid()[1].x * _scale * _span(tk) * 0.5 if not is_3d() else 30 * K.S
		var room := 150 * K.S  # two dice and a bit
		if (side == 1 and here.x + r + room > a.end.x) or (side == -1 and here.x - r - room < a.position.x):
			side = -side
		at = here + Vector2(side * (r + 4 * K.S), 0)
		break
	var edge := Vector2(20, 44) * K.S
	if a.size.x > edge.x * 2.0 and a.size.y > edge.y * 2.0:
		at = at.clamp(a.position + edge, a.end - edge)
	return {"at": get_global_transform_with_canvas() * at, "beside": side}

# The middle of a token's square on this view, 2D or 3D (-9999: behind the eye).
func _dice_foot(i: int, tk: Dictionary) -> Vector2:
	if is_3d() and is_instance_valid(_view3d):
		var n := _span(tk)
		return _view3d.world_to_screen(Vector3(float(tk.c) + n / 2.0, 0.1, float(tk.r) + n / 2.0))
	return _token_pos(i, tk, _bench())

func _net_pointed(file: String, sq: Vector2i, who: String) -> void:
	if not is_inside_tree() or not _table_map(current()) or MP.map_file(current()) != file:
		return
	_points.append({"sq": sq, "who": who, "t0": Time.get_ticks_msec()})
	set_process(true)
	wake_3d_fx()

func _draw_points(c: Control) -> void:
	var now := Time.get_ticks_msec()
	var keep := []
	var side: float = _grid()[1].x * _scale
	for pt in _points:
		var el := float(now - int(pt.t0)) / POINT_MS
		if el >= 1.0:
			continue
		keep.append(pt)
		var at := _square_center(pt.sq)
		var fade := 1.0 - clampf((el - 0.75) / 0.25, 0.0, 1.0)
		for k in 3:
			var f := fposmod(el * 3.0 + k / 3.0, 1.0)
			c.draw_arc(at, side * (0.3 + f * 0.9), 0, TAU, 48, Color(t.accent, (1.0 - f) * 0.9 * fade), 3.0 * K.S, true)
		c.draw_circle(at, side * 0.12, Color(t.accent, fade))
		if str(pt.who) != "":
			var fs := int(14 * K.S)
			var w: float = t.fb.get_string_size(str(pt.who), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			var lp := at + Vector2(-w / 2.0, -side * 0.9)
			var sb := StyleBoxFlat.new()
			sb.bg_color = Color(0.08, 0.08, 0.1, 0.9 * fade)
			sb.set_corner_radius_all(int(8 * K.S))
			c.draw_style_box(sb, Rect2(lp - Vector2(8 * K.S, fs), Vector2(w + 16 * K.S, fs * 1.5)))
			c.draw_string(t.fb, lp + Vector2(0, -fs * 0.05), str(pt.who), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(t.accent, fade))
	_points = keep

static func _let_through(c: Control) -> void:
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for k in c.get_children():
		if k is Control:
			_let_through(k)

static var _hinted := false  # the menu's hint, once a run until it's been opened

# A note over the top of the map for a few seconds, with Undo when there's something to undo.
var _note_node: Control

func map_note(text: String, undo := Callable(), secs := 10.0, label := "Undo", lit := false) -> void:
	if is_instance_valid(_note_node):
		_note_node.queue_free()
	var parts: Array = [K.expand(K.L(text, t.fb, 14, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))]
	if undo.is_valid():
		var u := _chip(K.L(label, t.fb, 13, t.bg.fill2 if lit else t.accent), func():
			if is_instance_valid(_note_node):
				_note_node.queue_free()
			undo.call(), lit)
		u.name = "NoteUndo"
		parts.append(K.center_v(u))
	var card := K.P({"fill": Color(t.sheet.fill, 0.97), "radius": 12, "border": t.accent, "bw": 1.5, "shadow": true}, K.HB(10, parts), [14, 8, 10, 8])
	card.name = "MapNote"
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	_place_note(card)
	if not undo.is_valid():
		_let_through(card)  # just words: taps go on to the map under it
	add_child(card)
	# As tall as its words: they wrap at no width at first, and a card doesn't shrink by itself (the
	# wizard's "done" note came out as tall as the map, the render, 2026-12-22).
	card.minimum_size_changed.connect(func(): card.set_deferred("size", Vector2(card.size.x, 0)))
	_note_node = card
	# A fight's turn bar may come over a note already up (its words showed through the bar, 2026-12-23):
	# just words, it goes; with a button (Undo), it moves below the bar, over a card there.
	var has_btn := undo.is_valid()
	var look := Timer.new()
	look.wait_time = 0.1
	look.autostart = true
	look.timeout.connect(func():
		if load("res://ui/turn_ui.gd").top_clear(get_tree(), card.get_global_rect()) <= card.global_position.y:
			return
		if has_btn:
			_place_note(card)
			move_child(card, -1)
		else:
			card.queue_free())
	card.add_child(look)
	var wn: WeakRef = weakref(card)
	get_tree().create_timer(secs).timeout.connect(func():
		var n = wn.get_ref()
		if n != null:
			n.queue_free())

# Over the map, clear of a floating sheet, the DM's rail and column, and below the fight's turn bar.
# Again when the column widens or narrows (a card beside the list): it was left behind the card
# (the render, 2026-12-19: the first-time hint under the card). Clear of a turn order or card popped
# out of the column too (_note_clear).
func _place_note(card: Control) -> void:
	var y := 56 * K.S
	var span := free_span(Vector2(y, y + 60 * K.S))
	var w := minf(span.y - span.x - 24 * K.S, 520 * K.S)
	var x := span.x + (span.y - span.x - w) / 2.0
	if is_inside_tree():
		var low: float = load("res://ui/turn_ui.gd").top_clear(get_tree(), Rect2(global_position + Vector2(x, y), Vector2(w, 60 * K.S)))
		if low > -INF:
			y = maxf(y, low - global_position.y + 8 * K.S)
	var at := _note_clear(Rect2(x, y, w, 60 * K.S), span)
	card.custom_minimum_size.x = at.size.x
	card.size.x = at.size.x
	card.position = at.position

# What floats over the DM's map, popped out of the column (local): the turn order, the card.
func _floating_parts() -> Array:
	var out := []
	if not is_inside_tree() or not dock_ok():
		return out
	for tu in get_tree().get_nodes_in_group("cc_turn_ui"):
		if tu.has_method("float_rect"):
			var r: Rect2 = tu.float_rect()
			if r.size.x > 0:
				out.append(Rect2(r.position - global_position, r.size))
	if card_shown() and _card_float:
		var cr := _card_node.get_global_rect()
		out.append(Rect2(cr.position - global_position, cr.size))
	return out

# The note's rect (local) moved clear of what floats over the map (2026-12-20, after the popped-out
# turn order moved beside the column: a note's right end and its Undo went under the list).
# Only the note: free_span leaves them out, so the bars and the 3D view's focus keep the whole span.
# Where it isn't over one it stays; else beside them, in the widest stretch of the span they leave
# (narrower if it must); none 200 wide (a narrow window): under them.
func _note_clear(want: Rect2, span: Vector2) -> Rect2:
	var gap := 8 * K.S
	var parts := _floating_parts().filter(func(r: Rect2): return r.position.y < want.end.y and r.end.y > want.position.y)
	if not parts.any(func(r: Rect2): return r.intersects(want)):
		return want
	var free := [span]
	for r in parts:
		var cut := []
		for s in free:
			if r.position.x - gap > s.x:
				cut.append(Vector2(s.x, minf(s.y, r.position.x - gap)))
			if r.end.x + gap < s.y:
				cut.append(Vector2(maxf(s.x, r.end.x + gap), s.y))
		free = cut
	var best := Vector2.ZERO
	for s in free:
		if s.y - s.x > best.y - best.x:
			best = s
	if best.y - best.x >= 200 * K.S:
		var w := minf(best.y - best.x - 24 * K.S, 520 * K.S)
		return Rect2(best.x + (best.y - best.x - w) / 2.0, want.position.y, w, want.size.y)
	var y := want.position.y
	for r in parts:
		if r.intersects(want):
			y = maxf(y, r.end.y + gap)
	return Rect2(want.position.x, y, want.size.x, want.size.y)

# Your turn: the squares you can still reach glow (the user's table: a diagonal step is one
# square). Blue walking, paler flying. Walls aren't known: the glow is a guide.
# A teleport waiting (core/in_app.gd: Misty Step): the squares within its feet glow violet, on or
# off your turn; dropping your token on one spends no feet (_drop).
var _reach_key := []  # the squares a walk reaches around the walls, kept while nothing changes
var _reach_can := {}

# A monster's squares on its turn: orange (the user, 2026-12-11: "it's not used often and easily
# different form the blue"), the players' blue; redder than the DM's amber walls.
const MONSTER_AREA := Color(0.96, 0.45, 0.12)
const MONSTER_INK := Color(1.0, 0.85, 0.7)

func _draw_reach(c: Control, toks: Array, sqx: float) -> void:
	_shut_marks = []
	var net = TableNet.running(get_tree()) if is_inside_tree() else null
	# The DM's monster teleporting (the token menu's Misty Step): around that token.
	var jp: Dictionary = token_jump_now()
	var i := _token_index(str(jp.get("id", ""))) if not jp.is_empty() else -1
	var whose := "your token"
	var mt := -1  # a monster's turn on the DM's map: its squares too, like a player's
	var tester_ft := 0  # one of the play test's party, played by the DM
	if i >= 0:
		whose = str(toks[i].get("name", "it"))
	else:
		if net == null:
			return
		jp = net.jump_now()
		if jp.is_empty() and not net.is_my_turn():
			mt = _turn_monster_index(net)
			var pt = TableNet.play_test(get_tree())
			if pt != null and pt.walk_shown()[1] > 0:
				i = _token_index(pt.walk_shown()[0])  # one of the test party the DM plays: her squares
				tester_ft = pt.walk_shown()[1]
				whose = str(toks[i].get("name", "she")) if i >= 0 else whose
			elif mt >= 0:
				i = mt
			elif net.pace_counts() and net.act_block("move") == "":
				i = _my_token()  # the DM's Speed outside a fight: your squares, as on a fight turn
			else:
				return
		else:
			i = _my_token()
	if i < 0:
		return
	var n := 0
	var col := Color(0.72, 0.5, 1.0, 0.24)
	if not jp.is_empty():
		n = int(jp.ft) / maxi(1, MP.feet(current()))
	elif tester_ft > 0:
		n = tester_ft / maxi(1, MP.feet(current()))
		col = Color(0.35, 0.6, 0.95, 0.22)
	elif mt >= 0:
		n = squares_left(toks[mt])
		col = Color(MONSTER_AREA, 0.22)
	else:
		var tu: Dictionary = net.my_turn()
		n = my_feet_left() / maxi(1, MP.feet(current()))
		var fly := str(tu.get("mode", "walk")) == "fly"
		col = Color(0.62, 0.8, 1.0, 0.16) if fly else Color(0.35, 0.6, 0.95, 0.22)
	var tk: Dictionary = toks[i]
	if n <= 0:
		if mt >= 0 and not flashing(str(tk.get("id", ""))):
			_reach_label(c, no_move_text(tk), _square_center(Vector2i(int(tk.c), int(tk.r))), _square_center(Vector2i(int(tk.c), int(tk.r))).y - _grid()[1].y * _scale / 2.0, _grid()[1].y * _scale + 14 * K.S, Color(MONSTER_AREA, 0.8), MONSTER_INK, true)
		return
	var at := Vector2i(int(tk.c), int(tk.r))
	var g := _grid()
	var side: Vector2 = g[1] * _scale
	var gr: Dictionary = current().get("grid", {}) if current().get("grid") is Dictionary else {}
	var across := int(gr.get("across", 0))
	var down := int(gr.get("down", 0))
	# Around the walls (core/walls.gd); a teleport goes over them. A monster's also round the
	# DM's no-go squares (a river).
	var walls: Array = Walls.of(current()) if jp.is_empty() or jp.get("walk", false) else []
	var nogo: Dictionary = Walls.nogo_of(current()) if mt >= 0 else {}
	# Fewer over rough ground, and round an enemy (core/footing.gd): the feet undivided, each square at its own cost.
	var foot := footing(tk) if jp.is_empty() or jp.get("walk", false) else {}
	n = walk_budget(tk, n, mt >= 0, jp, tester_ft > 0)
	var can := {}
	var round_any: bool = walls.size() > 0 or nogo.size() > 0 or foot.size() > 0
	if round_any:
		var key := [at, n, _span(tk), walls.hash(), nogo.hash(), foot.hash()]
		if _reach_key != key:
			_reach_key = key
			_reach_can = Walls.reach(walls, at, n, across, down, _span(tk), nogo, foot)
		can = _reach_can
	if jp.get("sight", false):  # Misty Step: only where it sees (core/landing.gd)
		round_any = true
		can = landing(tk, jp)
	var inside := {at: true}
	for x in range(maxi(0, at.x - n), (mini(across - 1, at.x + n) if across > 0 else at.x + n) + 1):
		for y in range(maxi(0, at.y - n), (mini(down - 1, at.y + n) if down > 0 else at.y + n) + 1):
			var q := Vector2i(x, y)
			if q == at or (round_any and not can.has(q)):
				continue
			inside[q] = true
			var ctr := _square_center(q)
			c.draw_rect(Rect2(ctr - side / 2.0 + Vector2.ONE, side - Vector2.ONE * 2), col)
	_shut_marks = shut_marks(foot, inside) if mt < 0 else []
	# Its edge goes round the squares it can reach, not one square across the walls (the user,
	# 2026-12-11: "it's just a blue 'frame'": outside a room the old frame had nothing in it).
	var edge := Color(col, 0.7)
	var lw := 2.0 * K.S
	# The label goes just above the squares it can reach (round the walls, they can be well short
	# of the whole square).
	var top_y := INF
	var bot_y := -INF
	for q in inside:
		top_y = minf(top_y, _square_center(q).y - side.y / 2.0)
		bot_y = maxf(bot_y, _square_center(q).y + side.y / 2.0)
	var ext := Vector2.ONE * lw / 2.0
	for q in inside:
		var tl: Vector2 = _square_center(q) - side / 2.0
		if not inside.has(q + Vector2i.UP):
			c.draw_line(tl - Vector2(ext.x, 0), tl + Vector2(side.x + ext.x, 0), edge, lw)
		if not inside.has(q + Vector2i.DOWN):
			c.draw_line(tl + Vector2(-ext.x, side.y), tl + side + Vector2(ext.x, 0), edge, lw)
		if not inside.has(q + Vector2i.LEFT):
			c.draw_line(tl - Vector2(0, ext.y), tl + Vector2(0, side.y + ext.y), edge, lw)
		if not inside.has(q + Vector2i.RIGHT):
			c.draw_line(tl + Vector2(side.x, -ext.y), tl + side + Vector2(0, ext.y), edge, lw)
	if not jp.is_empty():
		# What to do, over the violet (the phone's Map screen says it in its banner).
		_reach_label(c, jump_words(jp, whose, inside.size() > 1), _square_center(at), top_y, bot_y - top_y, Color(0.72, 0.5, 1.0, 0.8), Color(0.88, 0.8, 1.0))
	elif tester_ft > 0:
		_reach_label(c, "%s · %d ft left" % [whose, tester_ft], _square_center(at), top_y, bot_y - top_y, Color(0.35, 0.6, 0.95, 0.8), Color(0.85, 0.92, 1.0))
	elif mt >= 0:
		# The monster's counter (the user, 2026-12-10: "i didn't have a block / speed counter").
		var ft := MP.feet(current())
		_reach_label(c, reach_words(tk), _square_center(at), top_y, bot_y - top_y, Color(MONSTER_AREA, 0.8), MONSTER_INK)

# The enemies beside your lit squares whose space is closed to you (core/footing.gd): the user's pick's red sign, at the top
# right of their squares, over the tokens.
var _shut_marks := []

# Your own turn: an enemy you'd walk through but for the rules wears a "no way" sign. foot: footing's; inside: the lit squares.
static func shut_marks(foot: Dictionary, inside: Dictionary) -> Array:
	var out := []
	for q in foot.get("shut", {}):
		for d in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
			if inside.has(q + d) and not foot.shut.has(q + Vector2i.UP) and not foot.shut.has(q + Vector2i.RIGHT):
				out.append(q)
				break
	return out

static func shut_sign(c: Control, at: Vector2, r: float) -> void:
	c.draw_circle(at, r, Color(0.1, 0.08, 0.08, 0.95))
	c.draw_arc(at, r, 0, TAU, 20, Color(0.92, 0.33, 0.27), r * 0.28, true)
	c.draw_line(at + Vector2(-r, r) * 0.6, at + Vector2(r, -r) * 0.6, Color(0.92, 0.33, 0.27), r * 0.28, true)

func _draw_shut(c: Control) -> void:
	var side: Vector2 = _grid()[1] * _scale
	var r := clampf(side.x * 0.13, 4 * K.S, 9 * K.S)
	for q in _shut_marks:
		shut_sign(c, _square_center(q) + Vector2(side.x, -side.y) * 0.36, r)

# A label over a token's squares (centred on `mid`, just above `top`; below them, `tall` down, when
# the turn order's bar is there).
# under: always below (a creature that can't move: above, the label went behind whoever holds it).
func _reach_label(c: Control, txt: String, mid: Vector2, top: float, tall: float, edge: Color, ink: Color, under := false) -> void:
	var fs := int(15 * K.S)
	var f: Font = t.fb
	var w := f.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var lo := rail_rect().end.x + 12 * K.S if rail_rect().size.x > 0 else 12 * K.S  # not behind the DM's rail
	var lp := Vector2(clampf(mid.x - w / 2.0, lo, maxf(lo, c.size.x - w - 12 * K.S)),
		clampf(top - 10 * K.S, fs + 8 * K.S, maxf(fs + 8 * K.S, c.size.y - 8 * K.S)))
	# Under the turn order's bar (the top of the map): below the squares instead.
	var box := Rect2(lp - Vector2(10 * K.S, fs), Vector2(w + 20 * K.S, fs * 1.6))
	var want := Rect2(c.get_global_transform() * box.position, box.size)
	# Under the turn order's bar or the map's own along the top: below the squares instead.
	if under or load("res://ui/turn_ui.gd").avoid(get_tree(), want) != want or (is_instance_valid(_bar) and _bar.is_visible_in_tree() and _bar.get_global_rect().intersects(want)):
		lp.y = clampf(top + tall + fs + 10 * K.S, fs + 8 * K.S, maxf(fs + 8 * K.S, c.size.y - 8 * K.S))
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.08, 0.08, 0.1, 0.9)
	sb.set_corner_radius_all(int(8 * K.S))
	sb.border_color = edge
	sb.set_border_width_all(maxi(1, int(1.5 * K.S)))
	c.draw_style_box(sb, Rect2(lp - Vector2(10 * K.S, fs), Vector2(w + 20 * K.S, fs * 1.6)))
	c.draw_string(f, lp + Vector2(0, -fs * 0.05), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, ink)

# On the DM's map, the monster whose turn it is (on the map, not the bench): its index, or -1.
func _turn_monster_index(net) -> int:
	if net == null or not net.is_dm() or not net.in_fight():
		return -1
	_sync_turn()
	var i := _token_index(str(monster_turn.get("id", "")))
	return -1 if i < 0 or _bench().has(i) else i

# The DM's token menu: a monster teleports (core/in_app.gd: its stat block names Misty Step).
# {id, what, ft, at, when}: its squares violet; dropped on one, no feet counted. Until it's used,
# the turn moves on or 5 minutes pass.
# sight: only to a square it sees (core/landing.gd): the others aren't lit, and the DM's drop there is told of it.
var token_jump := {}

# The squares a waiting teleport that needs sight may go to, this player's own or the DM's monster's.
func landing(tk: Dictionary, jp: Dictionary) -> Dictionary:
	var net = TableNet.running(get_tree()) if is_inside_tree() else null
	var bench := _bench()
	var toks := _tokens()
	toks = range(toks.size()).filter(func(i): return not bench.has(i)).map(func(i): return toks[i])
	if tk.get("me", false) and net != null and not jp.has("id"):
		return Landing.mine(net, current(), toks, tk, int(jp.ft), _computed())
	return Landing.monster(net, current(), toks, tk, int(jp.ft))

# A waiting teleport, over its violet squares. any: there's one to go to.
func jump_words(jp: Dictionary, whose: String, any: bool) -> String:
	if not any and jp.get("sight", false):
		return "%s · no square in sight to go to" % str(jp.what)
	return "%s · drag %s to a violet square, up to %d ft" % [str(jp.what), whose, int(jp.ft)]

func start_token_jump(tk: Dictionary, what: String, ft: int) -> void:
	var net = TableNet.running(get_tree()) if is_inside_tree() else null
	token_jump = {"id": str(tk.get("id", "")), "what": what, "ft": ft, "sight": InApp.needs_sight(InApp.teleport_to(what)), "at": Time.get_ticks_msec(), "when": net._turn_key() if net != null else ""}
	_canvas.queue_redraw()
	mark_3d_dirty()

# Its casting was taken back (ui/dm_cast.gd last_row): walking counts its feet again.
func end_token_jump(id: String, what: String) -> void:
	if str(token_jump.get("id", "")) == id and str(token_jump.get("what", "")) == what:
		token_jump = {}
		_canvas.queue_redraw()
		mark_3d_dirty()

func token_jump_now() -> Dictionary:
	var net = TableNet.running(get_tree()) if is_inside_tree() else null
	if not token_jump.is_empty() and (Time.get_ticks_msec() - int(token_jump.at) > 300000 or str(token_jump.when) != (net._turn_key() if net != null else "")):
		token_jump = {}
	return token_jump

func _token_index(id: String) -> int:
	if id == "":
		return -1
	var toks := _tokens()
	for k in toks.size():
		if str(toks[k].get("id", "")) == id:
			return k
	return -1

var _reach_kit := {}
var _reach_at := -100000

# On your turn in a fight: the feet you can still move (walking or flying, Dash counted: the
# turn strip's own count, ui/turn_ui.gd move_left); -1 when it isn't your turn. fresh: the sheet
# read again now (a move about to be capped), else at most a second old.
func my_feet_left(fresh := false, at := Vector2i(-1, -1)) -> int:
	var net = TableNet.running(get_tree()) if is_inside_tree() else null
	if net != null and net.role != "" and not net.is_dm() and not net.is_dm_profile(ch) and load("res://core/steed.gd").stuck(ch) != "":
		return 0  # Grappled, Restrained, Unconscious… (core/play.gd speed_zero; riding: core/steed.gd stuck), in a fight or not
	if net == null or not (net.is_my_turn() or net.pace_counts()):
		return -1
	if net.turn_lost():
		return 0  # surprised, 2014's rule: no squares lit, no step
	if fresh:
		_computed_at = -100000
		_reach_at = -100000
	if _reach_kit.is_empty() or Time.get_ticks_msec() - _reach_at > 1000:
		_reach_kit = Fight.turn_kit(ch, _computed())
		_reach_at = Time.get_ticks_msec()
	if not net.is_my_turn():
		return net.free_left(_reach_kit)  # the DM's Speed outside a fight (core/table_net.gd pace)
	# (Prone, or dragging someone: as far as it gets at two feet or more for each; core/table_net.gd
	# turn_moved counts them. at: the square it goes to, for one it can hold on to from there.)
	return int(load("res://ui/turn_ui.gd").move_left(net.my_turn(), _reach_kit, ch)[0]) / net.step_cost(at)

# The same feet undivided, as a walk's cost is counted (_way): after my_feet_left.
func my_feet_raw() -> int:
	var net = TableNet.running(get_tree()) if is_inside_tree() else null
	if net == null or my_feet_left() <= 0 or not net.is_my_turn():
		return my_feet_left()
	return int(load("res://ui/turn_ui.gd").move_left(net.my_turn(), _reach_kit, ch)[0])

# The sheet worked out (its speeds and senses), again once a second at most: Fly, Wild Shape or
# winged boots change it while the map is open (Antigravity's review, 2026-12-14: kept forever, the
# reach stayed 30 ft while the Speed line said 60).
var _computed_cache := {}
var _computed_at := -100000
func _computed_stale() -> bool:
	return Time.get_ticks_msec() - _computed_at > 1000
func _computed() -> Dictionary:
	if _computed_cache.is_empty() or _computed_stale():
		_computed_cache = load("res://core/engine.gd").compute(ch)
		_computed_at = Time.get_ticks_msec()
	return _computed_cache

# In a fight: each token's place in the turn order, small at its top left (the user's idea,
# 2026-12-06: mockups/shots/app/turn-order-players.png), and a gold ring on whose turn it is.
# Where leaving draws an opportunity attack (the user's idea, 2026-12-11: "a hatch marked area for
# oppurtunity or risk areas for the players and dm"; their pick A, mockups/shots/app/
# risk-area-options.jpg): in a fight, on your own turn every monster's reach in crimson stripes, and
# on the DM's map on a monster's turn every player's (a glaive's 10 ft from their sheet, as _opp_reach
# has it). Only round those _opp_check would ask (core/opp.gd able) and this player sees, nor after Disengage
# or for a teleport. Round the walls (a reach doesn't go through one).
# The stripes lean the other way from the DM's No-go paint, and aren't filled.
const RISK := Color(0.91, 0.14, 0.28)
var _risk_key := []
var _risk_zones := []  # [{square: true}] one per foe
var _risk_reach := {}  # token id → reach in squares, worked out once a turn (a player's reads their sheet)
var _risk_turn := ""

func _draw_risk(c: Control, toks: Array, bench: Dictionary) -> void:
	if risk_zones(toks, bench).is_empty():
		return
	var one: Vector2 = _sq_px(Vector2.ONE) - _sq_px(Vector2.ZERO)
	var lw := maxf(1.5, 2.0 * K.S)
	var stripe := Color(RISK, 0.8)
	var all := {}
	for zone in _risk_zones:
		all.merge(zone)
	for q in all:
		var o := _sq_px(Vector2(q))
		c.draw_line(o, o + one, stripe, lw, true)
		c.draw_line(o + Vector2(one.x * 0.5, 0), o + Vector2(one.x, one.y * 0.5), stripe, lw, true)
		c.draw_line(o + Vector2(0, one.y * 0.5), o + Vector2(one.x * 0.5, one.y), stripe, lw, true)
	# The outer edge of them all, strong; where one foe's reach ends inside another's, a faint line,
	# so a crowd's edges don't criss-cross (seen in the 2026-12-12 render) but each still shows.
	var edge := Color(RISK, 0.95)
	var inner := Color(RISK, 0.35)
	var sides := [[Vector2i(0, -1), Vector2.ZERO, Vector2(1, 0)], [Vector2i(0, 1), Vector2(0, 1), Vector2.ONE],
		[Vector2i(-1, 0), Vector2.ZERO, Vector2(0, 1)], [Vector2i(1, 0), Vector2(1, 0), Vector2.ONE]]
	for q in all:
		var o := _sq_px(Vector2(q))
		for s in sides:
			if not all.has(q + s[0]):
				c.draw_line(o + one * s[1], o + one * s[2], edge, lw)
	if _risk_zones.size() < 2:
		return
	for zone in _risk_zones:
		for q in zone:
			var o := _sq_px(Vector2(q))
			for s in sides:
				if not zone.has(q + s[0]) and all.has(q + s[0]):
					c.draw_line(o + one * s[1], o + one * s[2], inner, maxf(1.0, lw * 0.6))

# Each foe's reach where leaving draws an opportunity attack, for _draw_risk: [{square: true}], one
# per foe; [] when nobody's move is watched now. Worked out again only when something in it moves.
func risk_zones(toks: Array, bench: Dictionary) -> Array:
	var net = TableNet.running(get_tree()) if is_inside_tree() else null
	if net == null or not net.in_fight():
		return []
	var me_i := -1
	var players := false  # the foes are the players (the DM's map, a monster's turn)
	if net.is_my_turn():
		var tu: Dictionary = net.my_turn()
		me_i = _my_token()
		if me_i < 0 or not Opp.my_walk(net) or slips_by(toks[me_i]):
			return []
	elif net.is_dm():
		me_i = _turn_monster_index(net)
		if me_i < 0 or not token_jump_now().is_empty() or monster_turn.get("disengage", false) == true or slips_by(toks[me_i]):
			return []
		players = true
	else:
		return []
	var turn := "%s|%s" % [str(net.fight.get("round", "")), str(net.fight.get("cur", ""))]
	if turn != _risk_turn:
		_risk_turn = turn
		_risk_reach.clear()
	var walls: Array = Walls.of(current())
	var key := [walls.hash()]
	var foes := []
	var how := _opp_how(toks[me_i], players)
	how["stripes"] = true
	if not _dm_here():
		how["hid"] = 0  # hidden, 2014: stripes gone from round a monster told its player that it hasn't noticed them; the question keeps the rule
	for k in Opp.able(net, current(), toks[me_i], how):
		var o: Dictionary = toks[k]
		if bench.has(k) or _fog_hides(k):
			continue  # (one this player doesn't see: the question keeps it quiet too)
		var id := str(o.get("id", ""))
		if not _risk_reach.has(id):
			_risk_reach[id] = _opp_reach(o)
		foes.append([o, int(_risk_reach[id])])
		key.append([id, int(o.c), int(o.r), _span(o), int(_risk_reach[id])])
	if key != _risk_key:
		_risk_key = key
		_risk_zones = []
		var gr: Dictionary = current().get("grid", {}) if current().get("grid") is Dictionary else {}
		var across := int(gr.get("across", 0))
		var down := int(gr.get("down", 0))
		for fo in foes:
			var o: Dictionary = fo[0]
			var n: int = fo[1]
			var orect := Rect2i(int(o.c), int(o.r), _span(o), _span(o))
			var zone := {}
			for x in range(orect.position.x - n, orect.end.x + n):
				for y in range(orect.position.y - n, orect.end.y + n):
					var q := Vector2i(x, y)
					if x < 0 or y < 0 or (across > 0 and x >= across) or (down > 0 and y >= down):
						continue
					# Its own squares too: no box drawn round the token, just the reach's outer edge.
					if orect.has_point(q) or Walls.in_reach(walls, Rect2i(q, Vector2i.ONE), orect, n):
						zone[q] = true
			_risk_zones.append(zone)
	return _risk_zones

# A monster's own name under its token, "Kenny" of "Kenny (Bandit)" (the user's pick B,
# mockups/shots/app/name-tag-options.jpg, 2026-12-12): in a crowd it goes where it meets no other
# name, with a thin line back (ui/name_tags.gd, as the upright phone's map does). The standing ones
# placed first, the fallen dimmed. Zoomed far out, smaller; further still, only the first letter (no
# two monsters' start the same while there are names left, core/monster_names.gd). In a fight, one
# whose reaction is spent says so ("Kenny · reaction used"): no stripes round it, and this is why.
# Under the target dots and the turn numbers, which stay on top.
# What the wizard's plan would put down, see-through in a dashed ring, on the DM's screen only,
# until the DM says do it (core/dm_do.gd). A drag moves one (_down).
func _ghosts() -> Array:
	return ghost_list.call() if ghost_list.is_valid() and _dm_here() else []

func _ghost_at(p: Vector2) -> Dictionary:
	for g in _ghosts():
		if _span_center(Vector2i(int(g.c), int(g.r)), _span(g)).distance_to(p) <= maxf(_token_r(g, _grid()[1].x * _scale), 18 * K.S):
			return g
	return {}

func _draw_ghosts(c: Control, sqx: float) -> void:
	for g in _ghosts():
		var sq := _drag_to if is_same(g, _drag_ghost) else Vector2i(int(g.c), int(g.r))
		ghost_mark(c, g, _span_center(sq, _span(g)), _token_r(g, sqx))

func ghost_mark(c: Control, g: Dictionary, at: Vector2, r: float) -> void:
	_draw_token(c, g, at, r, false, 0.55)
	for k in 12:
		c.draw_arc(at, r + 5 * K.S, k * TAU / 12.0, (k + 0.55) * TAU / 12.0, 6, t.accent, 2.5 * K.S, true)
	var fs := 12 * K.S
	var nm := MonsterNames.short(str(g.get("name", "")))
	var w: float = t.fb.get_string_size(nm, HORIZONTAL_ALIGNMENT_LEFT, -1, _font_px(fs)).x * fs / _font_px(fs) + 12 * K.S
	var box := Rect2(at + Vector2(-w / 2.0, r + 8 * K.S), Vector2(w, fs * 1.5))
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.08, 0.08, 0.1, 0.9)
	sb.set_corner_radius_all(int(6 * K.S))
	c.draw_style_box(sb, box)
	_text_mid(c, t.fb, Vector2(at.x, box.position.y + fs * 1.05), nm, fs, t.accent)

func _draw_names(c: Control, toks: Array, bench: Dictionary, sqx: float) -> void:
	var fs := clampf(sqx * 0.24, 8 * K.S, 14 * K.S)
	var initial := sqx < 16 * K.S
	var q := _font_px(fs)
	var f: Font = t.fb
	var net = TableNet.running(get_tree()) if is_inside_tree() else null
	var fight: bool = net != null and net.in_fight()
	var list := []  # [down, middle, radius, name]
	var others := []  # every other token, and the names of the spells that lie there: not to be covered either
	if is_instance_valid(_shade) and _shade.visible:
		others = _shade.veil.name_spots(_shade, t.fb, _sq_px, K.S).map(func(x): return x[2])
	for i in toks.size():
		if bench.has(i) or _fog_hides(i) or _body(i) == "bag":
			continue
		var tk: Dictionary = toks[i]
		var at := _span_center(_drag_to, _span(tk)) if i == _drag_token else _token_pos(i, tk, bench)
		var r := _token_r(tk, sqx)
		var nm := MonsterNames.short(str(tk.get("name", "")))
		if not _is_monster(tk) or tk.has("of") or nm == "":
			others.append(Rect2(at - Vector2(r, r), Vector2(r, r) * 2.0))
			continue
		var down: bool = tk.has("hp") and int(tk.hp) <= 0
		if initial:
			nm = nm.substr(0, 1)
		elif fight and not down and _opp_reacted(net, tk):
			nm += " · reaction used"
		list.append([down, at, r, nm])
	if list.is_empty():
		return
	list.sort_custom(func(a, b): return (not a[0] and b[0]) or (a[0] == b[0] and (a[1].y < b[1].y or (a[1].y == b[1].y and a[1].x < b[1].x))))
	var th := fs * 1.5
	var pad := (6 if initial else 12) * K.S
	var spots := NameTags.place(list.map(func(x): return [x[1], x[2], maxf(th, f.get_string_size(str(x[3]), HORIZONTAL_ALIGNMENT_LEFT, -1, q).x * fs / q + pad)]), th, true, others)
	for k in list.size():
		var x: Array = list[k]
		var box: Rect2 = spots[k][0]
		var a := 0.55 if x[0] else 1.0
		if spots[k][1]:
			var ends := NameTags.line_ends(box, x[1], x[2])
			c.draw_line(ends[0], ends[1], Color(MONSTER_AREA, 0.85 * a), 1.5 * K.S, true)
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.08, 0.08, 0.1, 0.88 * a)
		sb.set_corner_radius_all(int(6 * K.S))
		sb.border_color = Color(MONSTER_AREA, 0.85 * a)
		sb.set_border_width_all(maxi(1, int(1 * K.S)))
		c.draw_style_box(sb, box)
		_text_mid(c, f, Vector2(box.get_center().x, box.position.y + th * 0.7), str(x[3]), fs, Color(MONSTER_INK, a))

func _draw_order(c: Control, toks: Array, bench: Dictionary, sqx: float) -> void:
	var net = TableNet.running(get_tree()) if is_inside_tree() else null
	if net == null or not net.in_fight():
		return
	var cur := str(net.fight.get("cur", ""))
	for i in toks.size():
		if bench.has(i) or _fog_hides(i) or _body(i) == "bag":
			continue
		var tk: Dictionary = toks[i]
		var id := str(tk.get("id", ""))
		var place: int = Fight.place(net.fight, id)
		if place <= 0:
			continue
		var at := _token_pos(i, tk, bench)
		var r := _token_r(tk, sqx)
		if id == cur and int(net.fight.get("round", 0)) > 0:
			c.draw_arc(at, r + 4 * K.S, 0, TAU, 40, t.accent, 3.0 * K.S, true)
		var br := maxf(r * 0.36, 8 * K.S)
		var bc := at + Vector2(-r * 0.8, -r * 0.8)
		c.draw_circle(bc, br, Color(0.08, 0.08, 0.1, 0.95))
		c.draw_arc(bc, br, 0, TAU, 24, t.accent if id == cur else Color(1, 1, 1, 0.7), 1.3 * K.S, true)
		_text_mid(c, t.fn, bc + Vector2(0, br * 1.25 * 0.36), str(place), br * 1.25, t.accent if id == cur else Color.WHITE)

# The ruler (the user's idea, 2026-12-07): drag from square to square; the feet show on the line.
func _draw_ruler(c: Control) -> void:
	if not _ruler_on or _ruler.size() != 2:
		return
	var a := _square_center(_ruler[0])
	var b := _square_center(_ruler[1])
	var n := Fight.squares_between(_ruler[0], _ruler[1])
	if _ruler_tok != "":
		# From a token: its middle, counted from the nearest square it covers (a Large one's 2 × 2).
		for tk in _tokens():
			if str(tk.get("id", "")) == _ruler_tok:
				var at := Vector2i(int(tk.c), int(tk.r))
				var span := _span(tk)
				a = _span_center(at, span)
				n = 9999
				for dx in span:
					for dy in span:
						n = mini(n, Fight.squares_between(at + Vector2i(dx, dy), _ruler[1]))
				break
	c.draw_line(a, b, Color(0, 0, 0, 0.6), 6 * K.S, true)
	c.draw_line(a, b, Color(1, 0.85, 0.3), 3 * K.S, true)
	c.draw_circle(a, 5 * K.S, Color(1, 0.85, 0.3))
	c.draw_circle(b, 5 * K.S, Color(1, 0.85, 0.3))
	var txt := "%d ft" % (n * MP.feet(current()))
	var fs := int(16 * K.S)
	var f: Font = t.fb
	var w := f.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var lp := b + Vector2(12, -14) * K.S
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.08, 0.08, 0.1, 0.9)
	sb.set_corner_radius_all(int(8 * K.S))
	c.draw_style_box(sb, Rect2(lp - Vector2(8 * K.S, fs), Vector2(w + 16 * K.S, fs * 1.5)))
	c.draw_string(f, lp + Vector2(0, -fs * 0.05), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1, 0.85, 0.3))

# The turn strip came, went or changed its height (ui/turn_ui.gd): the drawers end above it.
signal strip_moved

# How far down a drawer goes, across from..to (here): to the turn strip where that's over it, else to the bottom.
func drawer_foot(from: float, to: float) -> float:
	var foot := size.y
	for tu in get_tree().get_nodes_in_group("cc_turn_ui") if is_inside_tree() else []:
		foot = minf(foot, tu.covered_top(Rect2(global_position + Vector2(from, 0), Vector2(to - from, size.y))) - global_position.y - 6 * K.S)
	return foot

# Where ui/turn_ui.gd puts the tracker and the turn strip: the map's part of the screen, under
# its top bar, beside a floating sheet. Global coordinates.
func turn_area() -> Rect2:
	var r := _view_area()
	var top := r.position.y
	if is_instance_valid(_bar):
		top = maxf(top, _bar.get_global_rect().end.y - global_position.y + 4 * K.S)
	return Rect2(global_position + Vector2(r.position.x, top), Vector2(r.size.x, r.end.y - top))

# Reset (the user, 2026-12-07: "oh, no wait…"): your token back where your turn started.
func turn_reset_token(c: int, r: int) -> void:
	var i := _my_token()
	if i < 0:
		return
	var tk: Dictionary = _tokens()[i]
	tk.c = c
	tk.r = r
	_opp_over()
	_changed()
	_canvas.queue_redraw()

# Fight!: the DM picks where it is first (a room, a box, or the whole map; ui/fight_pick.gd).
func _fight_pick() -> void:
	FightPick.open(self)

# The DM starts the fight: every token on the map joins, or those in ids (a fight in one room: its
# area, and who in it the DM left out); monsters roll, players are asked.
# surp: who's surprised (ids).
func _start_fight(ids: Array = [], area := {}, out: Array = [], surp: Array = []) -> void:
	var net = TableNet.get_net(get_tree())
	var op := {"op": "start"}
	if not surp.is_empty():
		op["surp"] = surp
	if not ids.is_empty():
		op["ids"] = ids
		op["area"] = area
		op["out"] = out
	net.fight_op(op, _fight_tokens())
	_rebuild_bar()

# The map's tokens as the table has them (each with an id, your own as yours), for a fight off a
# table (the host and a guest DM use the host's).
func _fight_tokens() -> Array:
	var net = TableNet.get_net(get_tree())
	for tk in _tokens():
		if str(tk.get("id", "")) == "":
			tk["id"] = TableNet.new_id()
	return _tokens().map(func(x):
		var y: Dictionary = x.duplicate()
		if y.get("me", false):
			y.erase("me")
			y["owner"] = net.device_id()
		return y)

# The DM's hold menu in a fight: a token into it (rolls initiative), or out of it.
func fight_join(tk: Dictionary, on: bool) -> void:
	var net = TableNet.running(get_tree())
	if net == null or not net.in_fight() or str(tk.get("id", "")) == "":
		return
	net.fight_op({"op": "join" if on else "remove", "id": str(tk.id)}, _fight_tokens())

# Who's attacking whom (the user's pick, 2026-12-07: option D of
# mockups/shots/app/combat-target-markers-options.png): a dot on a target's rim for each token
# aiming at it, red for a monster, a player's own colour for a player; the token you tap shows
# arrows, to its target and from whoever is aiming at it.
func _draw_targets(c: Control, toks: Array, bench: Dictionary, sqx: float) -> void:
	var at_id := {}
	for i in toks.size():
		if not bench.has(i) and not _fog_hides(i) and str(toks[i].get("id", "")) != "":
			at_id[str(toks[i].id)] = i
	var on := {}  # target index → [attacker index]
	for i in toks.size():
		var aim := str(toks[i].get("target", ""))
		if bench.has(i) or _fog_hides(i) or aim == "" or not at_id.has(aim) or at_id[aim] == i:
			continue
		var j: int = at_id[aim]
		if not on.has(j):
			on[j] = []
		on[j].append(i)
	var pos := func(i: int) -> Vector2:
		return _span_center(_drag_to, _span(toks[i])) if i == _drag_token else _token_pos(i, toks[i], bench)
	# The arrows first, under the dots: the tapped token's, and those shown to the whole table.
	var shown := _aims_shown()
	var sel_ok := _sel >= 0 and _sel < toks.size() and not bench.has(_sel)
	for j in on:
		for i in on[j]:
			if (sel_ok and (i == _sel or j == _sel)) or shown == "all" or (shown != "" and str(toks[i].get("id", "")) == shown):
				_arrow(c, pos.call(i), _token_r(toks[i], sqx), pos.call(j), _token_r(toks[j], sqx), aim_color(toks[i]))
	if aim_says(shown, on.size() > 0):
		_aim_banner(c, toks, shown)
	for j in on:
		var r := maxf(_token_r(toks[j], sqx), 9 * K.S)
		var ctr: Vector2 = pos.call(j)
		var n: int = on[j].size()
		# Big enough to see on a zoomed-out phone (the user, 2026-12-07).
		var pr := clampf(r * 0.26, (7.0 if phone else 5.0) * K.S, 11 * K.S)
		var step := minf(0.55, PI * 0.9 / maxf(1, n - 1)) if n > 1 else 0.0
		for k in n:
			var ang := -PI / 2 + (k - (n - 1) / 2.0) * step
			var pp := ctr + Vector2(cos(ang), sin(ang)) * (r + pr * 0.4)
			# A player's dot has a white rim, a monster's a dark one (a red player isn't a monster).
			var monster := _is_monster(toks[on[j][k]])
			if toks[on[j][k]].has("of"):
				# A summoned weapon's mark is a little hex, its token's shape, beside its caster's dot
				# in the same colour (the review, 2026-12-09: there was no sign of who it was going for).
				c.draw_colored_polygon(K.frame_points("hex", pp, pr * 1.08 + 1.5 * K.S), Color(1, 1, 1, 0.95))
				c.draw_colored_polygon(K.frame_points("hex", pp, pr * 1.08), aim_color(toks[on[j][k]]))
				continue
			c.draw_circle(pp, pr + 1.5 * K.S, Color(0, 0, 0, 0.85) if monster else Color(1, 1, 1, 0.95))
			c.draw_circle(pp, pr, aim_color(toks[on[j][k]]))

# Whether the box at the bottom says whose arrows these are: everyone's only while there's one to see (All targets
# stays on after a fight, and it covered the map's bottom for nothing: the review, 2026-12-31).
static func aim_says(shown: String, arrows: bool) -> bool:
	return arrows if shown == "all" else shown != ""

func _aims_shown() -> String:
	var net = TableNet.running(get_tree()) if is_inside_tree() else null
	if net == null or net.role == "" or not _table_map(current()):
		return ""
	return net.aims_now()

# "Sela is attacking Tiamat" (or the DM's "Everyone's targets") at the bottom of every screen,
# above a token's card when one is open, so nobody wonders why arrows appeared.
func _aim_banner(c: Control, toks: Array, shown: String) -> void:
	var text := "Everyone's targets, shown by the DM"
	var col: Color = t.accent
	if shown != "all":
		var me := {}
		for tk in toks:
			if str(tk.get("id", "")) == shown:
				me = tk
		if me.is_empty() or fog_hides_id(shown):
			return
		col = aim_color(me)
		var target := ""
		for tk in toks:
			if str(tk.get("id", "")) != "" and str(tk.id) == str(me.get("target", "")) and not fog_hides_id(str(tk.id)):
				target = str(tk.get("name", ""))
		text = "%s is attacking %s" % [me.get("name", ""), target] if target != "" else "%s isn't attacking anyone" % me.get("name", "")
	var f: Font = t.fb
	var fs := int(16 * K.S)
	var w := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var bottom := size.y - 16 * K.S
	var cx := size.x / 2.0
	if is_instance_valid(_card_node) and _card_node.is_visible_in_tree():
		var cr: Rect2 = _card_node.get_global_rect()
		if cr.position.x - global_position.x < cx and cr.end.x - global_position.x > cx:
			bottom = minf(bottom, cr.position.y - get_global_rect().position.y - 8 * K.S)
	if avoid.size.x > 0:
		cx = avoid.position.x / 2.0 if avoid.position.x > size.x - avoid.end.x else (avoid.end.x + size.x) / 2.0
	var box := Rect2(cx - w / 2 - 18 * K.S, bottom - 38 * K.S, w + 36 * K.S, 38 * K.S)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(Color(t.bg.fill2), 0.94)
	sb.set_corner_radius_all(int(12 * K.S))
	sb.border_color = col
	sb.set_border_width_all(maxi(2, int(2 * K.S)))
	c.draw_style_box(sb, box)
	c.draw_string(f, Vector2(box.position.x + 18 * K.S, box.position.y + 25 * K.S), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, t.text)

# A monster's marks are red; a player's (or a plain token's) are their token's colour.
func aim_color(tk: Dictionary) -> Color:
	if _is_monster(tk):
		return Color("eb5046")
	return Color(str(tk.get("color", COLORS[0])))

# Nobody attacks the token with this id any more (removed, or a monster down at 0 HP).
func untarget(id: String) -> void:
	if id == "":
		return
	for x in _tokens():
		if str(x.get("target", "")) == id:
			x["target"] = ""

func _is_monster(tk: Dictionary) -> bool:
	return Opp.is_monster(tk)

func _arrow(c: Control, a: Vector2, ra: float, b: Vector2, rb: float, col: Color) -> void:
	var d := b - a
	if d.length() < ra + rb + 6 * K.S:
		return
	var u := d.normalized()
	# A little to its own right, so two tokens attacking each other show two lines, not one.
	var side := Vector2(-u.y, u.x) * 5 * K.S
	var s0 := a + u * (ra + 2 * K.S) + side
	var e0 := b - u * (rb + 5 * K.S) + side
	var w := 3.0 * K.S
	c.draw_line(s0, e0, Color(0, 0, 0, 0.7), w + 3 * K.S, true)
	c.draw_line(s0, e0, col, w, true)
	var px := Vector2(-u.y, u.x)
	var hl := 10 * K.S
	c.draw_colored_polygon(PackedVector2Array([e0 + u * 3 * K.S, e0 - u * hl + px * hl * 0.7, e0 - u * hl - px * hl * 0.7]), col)

# Aims token i at token j (-1: at nobody). Your own token at someone else's table goes through the
# host; the rest is the map's own change (the host's, the DM's, or a map of your own).
func aim(i: int, j: int) -> void:
	var toks := _tokens()
	if i < 0 or i >= toks.size():
		return
	var id := ""
	if j >= 0 and j < toks.size():
		if str(toks[j].get("id", "")) == "" and not _guest_map(current()):
			toks[j]["id"] = TableNet.new_id()
		id = str(toks[j].get("id", ""))
	toks[i]["target"] = id
	var net = TableNet.running(get_tree()) if is_inside_tree() else null
	if net != null and _guest_map(current()) and not net.is_dm() and toks[i].get("me", false):
		net.aim_mine(MP.map_file(current()), id)
	else:
		_changed()
	_canvas.queue_redraw()

const DEAD_RED := Color(0.91, 0.2, 0.2)
const BAG_GOLD := Color(0.87, 0.66, 0.28)

# The loot bag where an enemy fell (core/bodies.gd): small, the same on every theme, picked = a ring.
func _draw_bag(c: Control, at: Vector2, r: float, on: bool, fade := 1.0) -> void:
	r = maxf(r, 8 * K.S)
	c.draw_circle(at + Vector2(0, r * 0.12), r * 1.05, Color(0, 0, 0, 0.45 * fade))
	c.draw_circle(at, r, Color(0.08, 0.08, 0.1, 0.92 * fade))
	c.draw_arc(at, r, 0, TAU, 32, t.accent if on else Color(BAG_GOLD, 0.95 * fade), (3.0 if on else 1.6) * K.S, true)
	var rq := _font_px(r)
	c.draw_set_transform(at, 0.0, Vector2.ONE * (r / rq))
	K.draw_glyph(c, "bag", Color(BAG_GOLD, fade), rq / K.S, 1.25, Vector2.ZERO)
	c.draw_set_transform(Vector2.ZERO)

func _draw_token(c: Control, tk: Dictionary, at: Vector2, r: float, on: bool, fade := 1.0) -> void:
	r = maxf(r, 9 * K.S)
	# In its player's frame (the user, 2026-12-06: it helps tell people apart; the DM picks one
	# for a monster, a shield for "its defence is up").
	var shape := _token_frame(tk)
	var pts := K.frame_points(shape, at, r)
	var shadow := K.frame_points(shape, at + Vector2(0, r * 0.12), r * 1.04)
	c.draw_colored_polygon(shadow, Color(0, 0, 0, 0.45 * fade))  # its shadow on the map
	var tex := _token_pic(tk)
	var col := Color(str(tk.get("color", COLORS[0])))
	if tex != null:
		# Cover: the picture's centred square, a little toward the top (faces sit high).
		var ts := Vector2(tex.get_size())
		var side := minf(ts.x, ts.y)
		var o := Vector2((ts.x - side) / 2.0, (ts.y - side) * 0.25)
		var uvs := PackedVector2Array()
		for q in pts:
			uvs.append((o + (Vector2(0.5, 0.5) + (q - at) / (2.0 * r)) * side) / ts)
		c.draw_colored_polygon(pts, Color(1, 1, 1, fade), uvs, tex)
	else:
		c.draw_colored_polygon(pts, Color(col, fade))
		_text_mid(c, t.fb, at + Vector2(0, r * 0.9 * 0.36), _initials(str(tk.get("name", ""))), r * 0.9, Color(_ink(col), fade))
	# A monster down at 0 HP: darkened, with a big skull and a red ring, so everyone sees it at a glance
	# (the user: "the emoji is a bit too small, the skull"; pick D, 2026-12-24).
	var down := _is_monster(tk) and tk.has("hp") and int(tk.hp) <= 0
	# A player down at 0 HP (death saves): darkened, a skull once dead. Your own token, and every
	# player's on the DM's map (it has their sheets).
	var pdown := "" if _is_monster(tk) else _player_down(tk)
	if pdown == "down" or pdown == "stable":
		c.draw_colored_polygon(pts, Color(0.05, 0.05, 0.07, 0.55 * fade))
		col = Color(0.45, 0.45, 0.45)
	down = down or pdown == "dead"
	if down:
		c.draw_colored_polygon(pts, Color(0.05, 0.05, 0.07, 0.5 * fade))
		var rq := _font_px(r)
		c.draw_set_transform(at, 0.0, Vector2.ONE * (r / rq))
		K.draw_glyph(c, "skull", Color(0.96, 0.93, 0.88, fade), rq / K.S, 1.5, Vector2.ZERO)
		c.draw_set_transform(Vector2.ZERO)
	var ring := pts.duplicate()
	ring.append(pts[0])
	if down:
		if on:
			c.draw_polyline(ring, t.accent, maxf(6.0 * K.S, r * 0.26), true)
		c.draw_polyline(ring, Color(DEAD_RED, fade), maxf(3.0 * K.S, r * 0.13), true)
		return
	# The rim in the token's colour when it shows a portrait, so people still match the colours.
	var rim: Color = t.accent if on else (Color(col, 0.95 * fade) if tex != null else Color(1, 1, 1, 0.9 * fade))
	c.draw_polyline(ring, rim, (3.0 if on else (2.0 if tex != null else 1.5)) * K.S, true)

# A player's token: "" (up), "down", "stable" or "dead": yours from your sheet; another player's on
# the DM's device from their sheet, else from the fight or what their device last told the table
# (core/table_net.gd down_of). A sheet's is worked out again only when its damage or saves change:
# tokens are drawn every frame.
var _pdown := {}  # "me" or the owner's device → [the sheet's damage and saves, the state]

func _player_down(tk: Dictionary) -> String:
	var key := "me" if tk.get("me", false) else str(tk.get("owner", ""))
	if key == "":
		return ""
	var sh: Dictionary = {}
	if key == "me":
		sh = ch if not TableNet.is_dm_profile(ch) else {}
	elif is_inside_tree():
		var net = TableNet.running(get_tree())
		if net == null or str(net.role) == "":
			return ""
		if net.is_dm():
			sh = net.sheet_for(key)
		if sh.is_empty():
			# The fight they're in (the one on or one waiting), else as their device last told the
			# table, between fights too (core/table_net.gd down_of; the user, 2026-12-16).
			return net.down_of(key, tk)
	if sh.is_empty():
		return ""
	var st = sh.get("state")
	var sig := (str(st.get("damage", 0)) + "/" + str(st.get("deathSaves", ""))) if st is Dictionary else ""
	var had = _pdown.get(key)
	if had is Array and had[0] == sig:
		return had[1]
	var out: String = load("res://core/play.gd").death_state(sh)
	_pdown[key] = [sig, out]
	return out

# The token's frame: its own (a monster's, or a player's from the table), else your own choice
# for your token.
func _token_frame(tk: Dictionary) -> String:
	var fr := str(tk.get("frame", ""))
	if fr == "" and tk.get("me", false):
		fr = TableNet.my_frame(ch)
	return fr if fr in K.FRAMES else "circle"

func _token_pic(tk: Dictionary) -> Texture2D:
	if str(tk.get("art", "")) != "":
		return monster_pic(str(tk.art))
	var hold = _shape_hold(tk)
	if hold != null and str(hold) != "" and monster_pic(str(hold)) != null:
		return monster_pic(str(hold))
	if tk.get("me", false):
		# Wild Shape: the beast's picture while you're in its shape (ui/wild_shape.gd).
		var shp = ch.get("state", {}).get("shape") if ch.get("state") is Dictionary else null
		if hold != null:
			shp = null  # their own picture until the swirl's height
		if shp is Dictionary and monster_pic(str(shp.get("key", ""))) != null:
			return monster_pic(str(shp.key))
		return Portraits.texture(str(ch.get("id", "")))
	var o := str(tk.get("owner", ""))
	var net = TableNet.running(get_tree()) if o != "" and is_inside_tree() else null
	if net != null:
		var beast: String = net.shape_of(o) if hold == null else ""
		if beast != "" and monster_pic(beast) != null:
			return monster_pic(beast)
	return net.pic_texture(o) if net != null else null

# Text whose size follows the zoom is drawn at one of a few font sizes, scaled to the exact size:
# the engine keeps a copy of the font for every size it draws, and a pinch passes through
# hundreds (the tablet, 2026-12-07: 61 MB to 405 MB while zooming).
const FONT_PX := [8, 10, 12, 14, 16, 18, 20, 24, 28, 32, 36, 40, 48, 56, 64, 80, 96, 128, 160]

static func _font_px(px: float) -> int:
	for q in FONT_PX:
		if q >= px:
			return q
	return FONT_PX[-1]

# Centred on base.x, with its baseline at base.y.
static func _text_mid(c: CanvasItem, f: Font, base: Vector2, txt: String, px: float, col: Color) -> void:
	var q := _font_px(px)
	var w := f.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, q).x
	c.draw_set_transform(base, 0.0, Vector2.ONE * (px / q))
	c.draw_string(f, Vector2(-w / 2, 0), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, q, col)
	c.draw_set_transform(Vector2.ZERO)

static func _initials(name: String) -> String:
	var parts := name.strip_edges().split(" ", false)
	if parts.is_empty():
		return "?"
	if parts.size() == 1:
		return parts[0].substr(0, 1).to_upper() + parts[0].substr(1, 1)  # "Kh" for tamsin
	return (parts[0].substr(0, 1) + parts[-1].substr(0, 1)).to_upper()

static func _ink(bg: Color) -> Color:
	return Color(0.08, 0.08, 0.1) if bg.get_luminance() > 0.55 else Color.WHITE

# ---------- touch and mouse ----------

func _on_input(ev: InputEvent) -> void:
	var _t0 := Time.get_ticks_usec()
	if not (ev is InputEventMouseMotion and ev.button_mask == 0):
		if is_instance_valid(_shade):
			_shade.touched = Time.get_ticks_msec()  # the fog drifts again (_fog_drifts)
		if _fog_drifts():
			set_process(true)
	_on_input_inner(ev)
	PERF[2] += Time.get_ticks_usec() - _t0
	PERF[3] += 1

func _on_input_inner(ev: InputEvent) -> void:
	# Touches come as touches; the mouse copies Android makes of them are skipped.
	if ev is InputEventMouse and ev.device == InputEvent.DEVICE_ID_EMULATION:
		return
	if ev is InputEventMouseMotion and ev.button_mask == 0:
		# The notes are pictures (the map takes their presses): the mouse over one, its tip.
		_canvas.tooltip_text = MapNotes.TIP if MapNotes.under(self, ev.position) != null else ""
	if ev is InputEventScreenTouch:
		if ev.pressed:
			_touch[ev.index] = ev.position
			if _touch.size() == 1 and ev.double_tap and _ruler_on:
				_ruler_double()
			elif _touch.size() == 1:
				_down(ev.position)
			else:
				_drag_token = -1  # a second finger: zooming, not moving a token
				if _drag_note != "":
					MapNotes.cancel(self, _drag_note)  # nor a note
					_drag_note = ""
				if _drag_thing:
					_drag_thing = false
					if Furnish.of(self) != null:
						Furnish.of(self).cancel()  # nor a piece of furniture
				guards.cancel()  # nor turning a guard
				_moved = true
				if _drawing():
					walls_edit.cancel()  # and not drawing: two fingers move the map
				if area_place != null and is_instance_valid(area_place) and area_place.has_method("two_fingers"):
					area_place.two_fingers()  # a spell's or an encounter's area stays as it was
				_hold_stop()
				_pinch = _spread()
		else:
			_touch.erase(ev.index)
			if _touch.is_empty():
				_up(ev.position)
			_pinch = _spread()
	elif ev is InputEventScreenDrag:
		var before := _mid()
		_touch[ev.index] = ev.position
		if _touch.size() >= 2:
			var sp := _spread()
			if _pinch > 0 and sp > 0:
				_zoom(sp / _pinch, _mid())
			_pinch = sp
			_stop_glide()
			_off += _mid() - before
			_keep()
			_canvas.queue_redraw()
		else:
			_move(ev.position, ev.relative)
	elif ev is InputEventMouseButton:
		match ev.button_index:
			MOUSE_BUTTON_LEFT:
				if ev.pressed and ev.double_click and _ruler_on:
					_ruler_double()
				elif ev.pressed:
					_down(ev.position)
				else:
					_up(ev.position)
			MOUSE_BUTTON_RIGHT:
				if ev.pressed and _ruler_on:
					# Measuring: a right-click puts the ruler away (the user, 2026-12-11 at the table:
					# "people have issues making the ruler go away"); the next one opens the menu again.
					_hold_stop()
					stop_ruler()
				elif ev.pressed and area_place == null:
					_hold_stop()
					MapMenu.open(self, ev.position)
			MOUSE_BUTTON_WHEEL_UP:
				if ev.pressed:
					_zoom(1.12, ev.position)
			MOUSE_BUTTON_WHEEL_DOWN:
				if ev.pressed:
					_zoom(1.0 / 1.12, ev.position)
	elif ev is InputEventMouseMotion and ev.button_mask & MOUSE_BUTTON_MASK_LEFT:
		_move(ev.position, ev.relative)
	elif ev is InputEventMouseMotion and ev.button_mask & MOUSE_BUTTON_MASK_MIDDLE:
		# The mouse's wheel button held: the map moves (the left button draws with a DM tool).
		_stop_glide()
		_off += ev.relative
		_auto_view = false
		_keep()
		_canvas.queue_redraw()
	elif ev is InputEventMouseMotion and walls_edit != null and is_instance_valid(walls_edit):
		walls_edit.hover = ev.position  # the line from the last corner follows the mouse
		_canvas.queue_redraw()
	elif ev is InputEventMagnifyGesture:
		_zoom(ev.factor, ev.position)
	elif ev is InputEventPanGesture:
		_stop_glide()
		_off -= ev.delta * 8 * K.S
		_keep()
		_canvas.queue_redraw()

func _spread() -> float:
	var ps: Array = _touch.values()
	return ps[0].distance_to(ps[1]) if ps.size() >= 2 else 0.0

func _mid() -> Vector2:
	var ps: Array = _touch.values()
	if ps.is_empty():
		return Vector2.ZERO
	var m := Vector2.ZERO
	for p in ps:
		m += p
	return m / ps.size()

var _grab := Vector2i.ZERO
var avoid := Rect2():  # a floating sheet over the map (ui/table.gd): cards go beside it
	set(r):
		avoid = r
		_fit_empty()
var _empty_box: Control  # "No maps yet" (_empty), centred in the room beside the floating sheet

# "No maps yet" in the middle of the map's free room, not under a floating sheet (the render,
# 2026-12-20: at a bigger text size, core/text_size.gd, it was half under the laptop's sheet).
func _fit_empty() -> void:
	if not is_instance_valid(_empty_box) or not is_inside_tree():
		return
	var span := free_span()
	var full := size.x if size.x > 0 else get_viewport_rect().size.x
	_empty_box.offset_left = span.x
	_empty_box.offset_right = -(full - span.y)
var card_state := {}  # the DM card's target and last roll, by token id (ui/dm_card.gd)

# A turned phone makes the map anew: a monster's roll not sent yet went with the old one, its reaction spent and the
# mover told yes (the review, 2026-12-26). Kept with the table, for this turn: [the turn, card_state, whose card was open].
var _card_kept := ""  # the one to open on the new map, before whose turn it is (_monster_turn)

func _exit_tree() -> void:
	var net = TableNet.running(get_tree())
	if net != null and net.in_fight() and card_state.size():
		net.set_meta("cards_kept", [net._turn_key(), card_state, str(_tokens()[_sel].get("id", "")) if _sel >= 0 and _sel < _tokens().size() else ""])

func _cards_back(net) -> void:
	var was = net.get_meta("cards_kept", [])
	if net.has_meta("cards_kept"):
		net.remove_meta("cards_kept")
	if was.size() != 3 or not net.in_fight() or was[0] != net._turn_key():
		return
	card_state = was[1]
	var st: Dictionary = card_state.get(was[2], {})
	if (st.get("lines", []) as Array).size() and not st.has("sent"):
		_card_kept = was[2]

func _down(p: Vector2) -> void:
	_press_at = p
	_moved = false
	_held = false
	# Something being placed (an area spell, an encounter) takes the press before a DM tool, as
	# its drag and release do (Antigravity's review, 2026-12-13: a Box tool left on started a wall).
	if area_place != null and is_instance_valid(area_place):
		area_place.press(p)
		_drag_token = -1
		return
	if _drawing():
		_drag_token = -1  # a DM tool: a tap draws; for Box, Round, Door, Window a drag draws too
		if walls_edit.tool == "note" and _note_press(p):
			return  # the Note tool: a press on a note takes it (a drag moves it, a tap opens it)
		if walls_edit.tool == "things" and _thing_press(p, walls_edit.many.how == "one"):
			return  # the Furniture tool: a press on a piece takes it (Paint and Fill go over them)
		if walls_edit.drags() or walls_edit.tool in ["handles", "light"]:
			walls_edit.press_at(p)  # Handles: a press on a wall's end grabs it; Light: on a light (else the drag moves the map)
		return
	_hold_start()
	if _ruler_on:
		# Measuring from a token or a square (the map's menu): the line starts there, the finger
		# moves its end; else a press starts a new line.
		_ruler = [_ruler[0], _square_at(p)] if _ruler_fixed and _ruler.size() == 2 else [_square_at(p), _square_at(p)]
		_drag_token = -1
		_canvas.queue_redraw()
		return
	if _note_press(p):
		_hold_stop()
		return
	if _thing_press(p, false):
		_hold_stop()  # the tapped piece of furniture, or its knob: a drag moves or turns it
		return
	if not on_knob(p) and guards.press(p):
		_hold_stop()  # a guard's arrow: a drag turns it
		_drag_token = -1
		return
	_drag_ghost = _ghost_at(p)
	if not _drag_ghost.is_empty():
		_hold_stop()
		_drag_token = -1
		_drag_to = Vector2i(int(_drag_ghost.c), int(_drag_ghost.r))
		return
	_drag_token = -1 if on_knob(p) else _token_at(p)
	var net = TableNet.running(get_tree())
	var held := _drag_token
	if _drag_token >= 0 and net != null and not net.may_move(_tokens()[_drag_token], current()):
		_drag_token = mine_under(held, _token_at(p, held))  # at someone else's table: only your own token moves
	if _drag_token >= 0:
		var tk: Dictionary = _tokens()[_drag_token]
		_drag_to = Vector2i(int(tk.c), int(tk.r))
		# Which of a big token's squares was taken hold of, so it moves under the finger (the steed's, under its rider).
		var n := _span(_tokens()[held])
		_grab = (_square_at(p) - _drag_to).clamp(Vector2i.ZERO, Vector2i(n - 1, n - 1)) if not _bench().has(_drag_token) else Vector2i.ZERO

func _move(p: Vector2, rel: Vector2) -> void:
	if _held:
		# The menu opened, and the finger goes on moving: a slow drag after all. The menu shuts
		# and the token (or the map) moves as it would have.
		if p.distance_to(_press_at) < 24 * K.S:
			return
		_close_pop()
		_down(_press_at)
		_hold_stop()
	if not _moved and p.distance_to(_press_at) < 10 * K.S:
		return
	_moved = true
	_hold_stop()
	if _drag_note != "":
		MapNotes.drag(self, _drag_note, p)
		return
	if _drag_thing:
		if Furnish.of(self) != null:
			Furnish.of(self).drag(p, squares_at(p))
		return
	if guards.turning():
		guards.drag(squares_at(p))
		return
	if area_place != null and is_instance_valid(area_place) and area_place.drag(p):
		return
	if _ruler_on and _ruler.size() == 2:
		_ruler[1] = _square_at(p)
		_canvas.queue_redraw()
		return
	if _drawing() and walls_edit.drags():
		walls_edit.drag(p)
		return
	if not _drag_ghost.is_empty():
		_drag_to = _square_at(p)
	elif _drag_token >= 0:
		_drag_to = _square_at(p) - _grab
	else:
		_stop_glide()
		_off += rel
		_auto_view = false
	_canvas.queue_redraw()

# A token dragged to a square: moved there, the turn's feet counted, the table told.
# Steps of a walk around the walls (core/walls.gd), -1 when they shut it off.
func _walk(tk: Dictionary, was: Vector2i, to: Vector2i) -> int:
	var g: Dictionary = current().get("grid", {}) if current().get("grid") is Dictionary else {}
	return Walls.walk_steps(Walls.of(current()), was, to, int(g.get("across", 0)), int(g.get("down", 0)), _span(tk))

# The same as its feet count it, over rough ground and round whoever's in the way (core/footing.gd): {steps, rough, cost
# (in squares of movement)}, {} when it's shut off.
func _way(tk: Dictionary, was: Vector2i, to: Vector2i) -> Dictionary:
	var g: Dictionary = current().get("grid", {}) if current().get("grid") is Dictionary else {}
	return Walls.walk(Walls.of(current()), was, to, int(g.get("across", 0)), int(g.get("down", 0)), _span(tk), {}, footing(tk, to))

# The squares of movement it has now, undivided (n: divided by what a plain square costs it), for a reach with its footing.
func walk_budget(tk: Dictionary, n: int, monster: bool, jp: Dictionary, tester: bool) -> int:
	if tester or (not jp.is_empty() and not jp.get("walk", false)):
		return n
	if monster:
		return spare_squares(tk)
	if not jp.is_empty():
		return int(TableNet.running(get_tree()).ready_walk_ft()) / maxi(1, MP.feet(current()))
	return my_feet_raw() / maxi(1, MP.feet(current()))

# What the ground costs it and whose squares are closed to it, while its feet count. at: the square it goes to (step_cost).
func footing(tk: Dictionary, at := Vector2i(-1, -1)) -> Dictionary:
	var net = TableNet.running(get_tree()) if is_inside_tree() else null
	if net == null:
		return {}
	var bench := _bench()
	var toks := _tokens()
	var here := range(toks.size()).filter(func(i): return not bench.has(i)).map(func(i): return toks[i])
	if not tk.get("me", false):
		return Footing.priced(Footing.of(net, current(), tk, here, {}, way_of(tk) == "" and Footing.monster_flies(tk, is_prone(tk))), step_cost(tk, at), step_cost(tk, at, true))
	var hide := {}
	if not _dm_here():
		for i in toks.size():
			if _unseen(i):
				hide[str(toks[i].get("id", ""))] = true
	var fought: bool = net.is_my_turn() or net.jump_now().get("walk", false)
	return Footing.priced(Footing.of(net, current(), tk, here, hide, net.flying(_reach_kit)), net.step_cost(at) if fought else 1, net.step_cost(at, true) if fought else 2)

# Why a walk is shut off: whoever stands in the way, else the walls.
func _shut_why(tk: Dictionary, was: Vector2i, to: Vector2i) -> String:
	var sw := SpellWalls.meets(TableNet.running(get_tree()), current(), was, to, int(_span(tk)))
	if sw.get("solid", false):
		return str(sw.say).left(1).to_upper() + str(sw.say).substr(1)
	return "A wall or a closed door is in the way." if _walk(tk, was, to) < 0 else "You can't go through an enemy's square, and there's no way round."

# "", or what made a walk longer than it looks.
static func _rough_said(way: Dictionary) -> String:
	return " (rough ground costs double)" if int(way.get("rough", 0)) > 0 else ""

# A wall spell in its way (core/spell_walls.gd; the user, 2026-12-30: "if a player or dm moves in … or tries to, warn them"):
# true when the token stays. A solid one stops a player; else the note's button does it.
var _wall_ok := false

func _wall_stops(tk: Dictionary, was: Vector2i, to: Vector2i) -> bool:
	var net = TableNet.running(get_tree()) if is_inside_tree() else null
	if _wall_ok or net == null or net.role == "":
		return false
	var mine: bool = tk.get("me", false) == true
	var jp: Dictionary = net.jump_now() if mine else token_jump_now()
	var over: bool = not jp.is_empty() and not jp.get("walk", false) and (mine or str(tk.get("id", "-")) == str(jp.get("id", "")))
	var flies: bool = net.flying(_reach_kit) if mine else (way_of(tk) == "" and Footing.monster_flies(tk, is_prone(tk)))
	var w := SpellWalls.meets(net, current(), was, to, int(_span(tk)), over, flies)
	if w.is_empty():
		return false
	var id := str(tk.get("id", ""))
	var stop: bool = w.solid and mine and not _dm_here()
	map_note(str(w.say).left(1).to_upper() + str(w.say).substr(1), Callable() if stop else (func():
		var i := _token_index(id)
		if i >= 0:
			_wall_ok = true
			_drop(_tokens()[i], to)
			_wall_ok = false
			i = _token_index(id)
			if w.has("id") and i >= 0 and Vector2i(int(_tokens()[i].c), int(_tokens()[i].r)) == to:
				load("res://ui/wall_burn.gd").go(get_tree(), t, net, str(w.id), id)), 4.0 if stop else 12.0, "Move it" if w.solid else "Go in")
	_canvas.queue_redraw()
	return true

func _drop(tk: Dictionary, to: Vector2i) -> void:
	var was := Vector2i(int(tk.c), int(tk.r))
	# On the map: a token (a Large one's whole body) stays inside the grid (Duet's code check,
	# 2026-12-17: dropped off its edge, half a Large one hung off).
	var gd: Dictionary = current().get("grid", {}) if current().get("grid") is Dictionary else {}
	if int(gd.get("across", 0)) > 0 and int(gd.get("down", 0)) > 0:
		var sp: int = int(_span(tk))
		to = Vector2i(clampi(to.x, 0, maxi(0, int(gd.across) - sp)), clampi(to.y, 0, maxi(0, int(gd.down) - sp)))
	# One of the test party on her turn, played by the DM: she walks there by the rules (core/play_test.gd).
	var pt = TableNet.play_test(get_tree()) if is_inside_tree() else null
	if pt != null and pt.drag(tk, to):
		return
	if not _opp_wait.is_empty() and str(tk.get("id", "")) == str(_opp_wait.mover_id):
		if Time.get_ticks_msec() - int(_opp_wait.at) < OPP_WAIT_MS:
			map_note("Waiting for %s: an opportunity attack?" % _opp_waiting_for(), Callable(), 3.5)
			_canvas.queue_redraw()
			return
		_opp_go_on()  # no answer in time: on it goes (and isn't stopped there again)
	# A player's own token doesn't stop on someone's square (the rules; core/fight.gd in_the_way). The
	# DM's drag may (a shove, a rider, two in a doorway), and is told.
	var bench := _bench()
	var toks := _tokens()
	var on_it: Dictionary = Fight.in_the_way(range(toks.size()).filter(func(i): return not bench.has(i)).map(func(i): return toks[i]), tk, to)
	if not on_it.is_empty() and tk.get("me", false) and not _dm_here():
		map_note("%s there already: you can't stop on the same square." % (("%s is" % str(on_it.get("name", "Someone"))) if not fog_hides_id(str(on_it.get("id", ""))) else "Someone's"), Callable(), 3.0)
		_canvas.queue_redraw()
		return
	# A teleport to a square it doesn't see (core/landing.gd): a player's stays, the DM is told once it's there.
	var hop: Dictionary = {}
	if is_inside_tree() and TableNet.running(get_tree()) != null and tk.get("me", false):
		hop = TableNet.running(get_tree()).jump_now()
	elif str(token_jump_now().get("id", "-")) == str(tk.get("id", "")):
		hop = token_jump_now()
	var blind_hop: bool = hop.get("sight", false) and to != was and Fight.squares_between(was, to) * MP.feet(current()) <= int(hop.ft) and not landing(tk, hop).has(to)
	if blind_hop and tk.get("me", false) and not _dm_here():
		# It goes on waiting for another square, and never holds their own feet (the review, 2027-01-01: in the dark, with no
		# square in sight, every drop was sent back till the turn was over).
		var nj = TableNet.running(get_tree())
		var id := str(tk.get("id", ""))
		var walks: bool = nj.act_block("move") == ""
		map_note(Landing.said(str(hop.what)), func():
			nj.jump_done()
			var i := _token_index(id)
			if walks and i >= 0:
				_drop(_tokens()[i], to)
			_canvas.queue_redraw()
			mark_3d_dirty(), 10.0, "Walk there" if walks else "Let it go")
		_canvas.queue_redraw()
		return
	if _wall_stops(tk, was, to):
		return
	# Leaving an enemy's reach: it stops on the last square in it, and they're asked (ui/opp_card.gd).
	var opp := _opp_check(tk, was, to)
	if not opp.is_empty():
		to = opp.at
	var netm = TableNet.running(get_tree())
	if netm != null and tk.get("me", false):
		netm.free_start()  # Speed: the move begins where it stands (a DM's drag seen) before it goes
	tk.c = to.x
	tk.r = to.y
	var jp: Dictionary = netm.jump_now() if netm != null and tk.get("me", false) else {}
	var tj := token_jump_now()
	if not tj.is_empty() and str(tk.get("id", "-")) == str(tj.id) and Fight.squares_between(was, to) * MP.feet(current()) <= int(tj.ft):
		_jump_said(tk, was, to, str(tj.get("what", "")))
		token_jump = {}  # the DM's monster teleported: no feet counted
	elif not jp.is_empty() and not jp.get("walk", false) and Fight.squares_between(was, to) * MP.feet(current()) <= int(jp.ft):
		_jump_said(tk, was, to, str(jp.get("what", "")))
		netm.jump_done(true)  # a teleport (Misty Step): no feet spent
	elif tk.get("me", false) and netm != null and my_feet_left() == 0 and load("res://core/steed.gd").stuck(ch) != "":
		# Grappled, Restrained, Unconscious… (core/play.gd speed_zero): back where it was.
		tk.c = was.x
		tk.r = was.y
		map_note("%s: you can't move." % load("res://core/steed.gd").stuck(ch), Callable(), 3.0)
		_canvas.queue_redraw()
		return
	elif tk.get("me", false) and Walls.of(current()).size() and not _dm_here() and _walk(tk, was, to) < 0:
		# A wall or a closed door between (core/walls.gd): back where it was.
		tk.c = was.x
		tk.r = was.y
		map_note("A wall or a closed door is in the way.", Callable(), 3.0)
		_canvas.queue_redraw()
		return
	elif jp.get("walk", false):  # a readied move
		var way := _way(tk, was, to)
		if way.is_empty() or not netm.ready_walk(int(way.steps) * MP.feet(current()), to, int(way.rough) * MP.feet(current())):
			tk.c = was.x
			tk.r = was.y
			map_note(_shut_why(tk, was, to) if way.is_empty() else "That's %d ft away%s: this move is %d ft." % [int(way.steps) * MP.feet(current()), _rough_said(way), int(jp.ft)], Callable(), 3.5)
			_canvas.queue_redraw()
			return
	elif tk.get("me", false) and netm != null and netm.is_my_turn():
		# Never past the feet left (the user, 2026-12-10: "i put her 1 block past where i should have
		# been able to"): the blue squares were only a guide, so a drop farther goes back.
		var left := my_feet_left(true, to)
		var way := _way(tk, was, to)
		var steps := int(way.get("steps", 0))
		if way.is_empty() or int(way.cost) * MP.feet(current()) > my_feet_raw():
			tk.c = was.x
			tk.r = was.y
			var along: Array = Reminders.drags(netm, netm.my_entry(), to)
			for h in along:
				if fog_hides_id(str(h.id)):
					h.name = "something"
			if way.is_empty():
				map_note(_shut_why(tk, was, to), Callable(), 3.5)
				_canvas.queue_redraw()
				return
			if int(way.rough) > 0 and left > 0:
				map_note("That takes %d ft of movement%s: you have %d ft left." % [int(way.cost) * MP.feet(current()), _rough_said(way), my_feet_raw()], Callable(), 3.5)
				_canvas.queue_redraw()
				return
			if along.size() and steps * MP.feet(current()) <= left * netm.step_cost(to):
				map_note("That's %d ft away: dragging %s, you can go %d ft." % [steps * MP.feet(current()), Reminders.names(along), left], func():
					for h in along:
						Reminders.let_go(netm, h), 6.0, "Let go")
				_canvas.queue_redraw()
				return
			map_note((("That's %d ft away: climbing or swimming, you can go %d ft." if netm.climbs() and not load("res://core/play.gd").has_condition(ch, "Prone") else "That's %d ft away: you can crawl %d ft, or stand up first.") % [steps * MP.feet(current()), left]) if left > 0 and netm.step_cost() > 1 else ("That's %d ft away: you have %d ft left this turn." % [steps * MP.feet(current()), left]) if left > 0 else "No movement left this turn.", Callable(), 3.5)
			_canvas.queue_redraw()
			return
		netm.turn_moved(steps, MP.feet(current()), to, int(way.rough))
	elif tk.get("me", false) and netm != null and netm.pace_counts():
		# The DM's Speed outside a fight (the user, 2026-12-13): never past the feet left, as on a turn.
		var left := my_feet_left(true)
		var way := _way(tk, was, to)
		var steps := int(way.get("steps", 0))
		if way.is_empty() or int(way.cost) * MP.feet(current()) > left:
			tk.c = was.x
			tk.r = was.y
			map_note(_shut_why(tk, was, to) if way.is_empty() else ("That takes %d ft of movement%s: you have %d ft left. Reset puts you back where you started." % [int(way.cost) * MP.feet(current()), _rough_said(way), left]) if left > 0 else
				("No movement left: tap Done, or Reset." if not netm.pace_done_here() else "You're done moving: the others are still going."), Callable(), 3.5)
			_canvas.queue_redraw()
			return
		netm.free_moved(steps, MP.feet(current()), int(way.rough))
	elif is_turn_of(tk):
		var way := _way(tk, was, to)  # around the walls and whoever's in the way, as its squares count them
		if way.is_empty():  # shut off: the DM's word, straight there
			var st := Fight.squares_between(was, to)
			way = {"steps": st, "rough": 0, "cost": st * step_cost(tk, to)}
		var steps := int(way.steps)
		var left := squares_left(tk, to)
		var swim := allowed_squares(tk, true) - int(monster_turn.get("moved", 0)) - int(monster_turn.get("extra", 0))
		# (Water painted as rough ground costs a swimmer nothing more.)
		if int(way.cost) > spare_squares(tk) and allowed_squares(tk, true) > allowed_squares(tk) and steps * step_cost(tk, to) <= swim:
			# Past its blue squares, inside its swimming speed (a crocodile's 30 in the water, 20 on land):
			# the app doesn't know the water, so the DM's drag stands, and it says so.
			map_note("%s: %d ft at its best speed (%s)." % [str(tk.get("name", "It")), allowed_squares(tk, true) * MP.feet(current()), str(Monsters.of(tk).get("speed", ""))], Callable(), 3.5)
		elif int(way.cost) > spare_squares(tk):
			# Never past its blue squares on its turn, as a player's (the user, 2026-12-11: "the dm
			# can't drag past it"); off its turn the DM moves it freely (a shove, a push, a fix).
			tk.c = was.x
			tk.r = was.y
			var ft := MP.feet(current())
			var who := str(tk.get("name", "It"))
			var why := held_by(tk)
			if why != "":
				map_note("%s is %s: it can't move." % [who, why.to_lower()], Callable(), 3.5)
				_canvas.queue_redraw()
				return
			var along := dragged(tk, to)
			if along.size() and steps <= spare_squares(tk):
				map_note("That's %d ft away: dragging %s, %s can go %d ft." % [steps * ft, Reminders.names(along), who, left * ft], func():
					for h in along:
						let_go(h), 6.0, "Let go")
				_canvas.queue_redraw()
				return
			if is_prone(tk) and spare_squares(tk) > 0:
				map_note("That's %d ft away: %s is Prone and can crawl %d ft. Stand up is on its move line." % [steps * ft, who, left * ft], Callable(), 3.5)
				_canvas.queue_redraw()
				return
			if int(way.rough) > 0 and left > 0:
				map_note("That takes %d ft of movement%s: %s has %d ft left this turn (Dash on its card for more)." % [int(way.cost) * ft, _rough_said(way), who, spare_squares(tk) * ft], Callable(), 3.5)
				_canvas.queue_redraw()
				return
			map_note(("That's %d ft away: %s has %d ft left this turn (Dash on its card for more)." % [steps * ft, who, left * ft]) if left > 0 else "%s has no movement left this turn." % who, Callable(), 3.5)
			_canvas.queue_redraw()
			return
		_walked(tk, steps, to, int(way.rough))
		trail_add(tk)
	if blind_hop and Vector2i(int(tk.c), int(tk.r)) == to:
		map_note("%s can't see that square: %s only goes where it can see. Your call." % [str(tk.get("name", "It")), str(hop.what)], Callable(), 6.0)
	if not on_it.is_empty() and opp.is_empty():
		map_note("%s and %s are on the same square." % [str(tk.get("name", "It")), str(on_it.get("name", "someone"))], Callable(), 3.0)
	guards.walked(tk, Vector2(was) + Vector2.ONE * _span(tk) / 2.0)
	_changed()
	_canvas.queue_redraw()
	if Vector2i(int(tk.c), int(tk.r)) == to:
		var fear: String = Reminders.fear_said(netm, tk, was, tk.get("me", false) == true, fog_hides_id) if netm != null and (tk.get("me", false) or is_turn_of(tk)) else ""
		if fear != "":
			map_note(fear, Callable(), 5.0)
		_opp_hush(tk)
		if not opp.is_empty():
			_opp_send(tk, opp)

func _up(p: Vector2) -> void:
	_hold_stop()
	if _drag_note != "":
		var id := _drag_note
		_drag_note = ""
		MapNotes.let_go(self, id, _moved)
		return
	if _drag_thing:
		_drag_thing = false
		if Furnish.of(self) != null:
			Furnish.of(self).let_go()
		return
	if guards.turning():
		# A tap where a door is goes to the door, though their arrow lies over it: a drag still turns them.
		var dk: int = DoorCard.door_near(self, p) if not _moved and not _dm_here() and _token_at(p) < 0 else -1
		if dk < 0:
			guards.let_go(_moved)
		else:
			guards.cancel()
			DoorCard.open(self, dk)
		return
	if not _drag_ghost.is_empty():
		var g := _drag_ghost
		_drag_ghost = {}
		if _moved:
			var gd: Dictionary = current().get("grid", {}) if current().get("grid") is Dictionary else {}
			g.c = clampi(_drag_to.x, 0, maxi(0, int(gd.get("across", 1)) - _span(g)))
			g.r = clampi(_drag_to.y, 0, maxi(0, int(gd.get("down", 1)) - _span(g)))
		_canvas.queue_redraw()
		return
	if _held:
		_held = false
		_drag_token = -1
		return  # the hold opened the menu
	if area_place != null and is_instance_valid(area_place):
		if not _moved or area_place._grab:
			area_place.release(p)
		return
	if _drawing():
		if not _moved:
			walls_edit.cancel()
			walls_edit.tap(p)
		elif walls_edit.drags():
			walls_edit.release(p)
		_drag_token = -1
		_canvas.queue_redraw()
		return
	if _ruler_on:
		if not _moved and not _ruler_fixed:
			_ruler = []  # a tap clears the line; the ruler stays on until its chip is tapped
		_canvas.queue_redraw()
		return
	# A play test: Move on her card, then a tap on the square (core/play_test.gd).
	var pt = TableNet.play_test(get_tree()) if not _moved and is_inside_tree() else null
	if pt != null and pt.tap(_square_at(p)):
		_drag_token = -1
		return
	if _drag_token >= 0 and _moved:
		var tk: Dictionary = _tokens()[_drag_token]
		if Vector2i(int(tk.c), int(tk.r)) != _drag_to:
			var netm = TableNet.running(get_tree())
			var to := _drag_to
			if tk.get("me", false) and netm != null and netm.move_why(Vector2i(int(tk.c), int(tk.r)), to, MP.feet(current())) != "":
				# Your own token on someone else's turn, or the DM's Freeze: it stays on its square, and the
				# banner says why (the turn lock, the user's pick A, 2026-12-12; it was "Move anyway?").
				netm.say("turn", netm.act_block("move"), 3.0)
				_canvas.queue_redraw()
			else:
				_drop(tk, to)
		# A drag only moves: the card opens on a deliberate tap (the user, 2026-12-07).
		_sel = _drag_token if _sel == _drag_token else -1
	elif not _moved and not ClashTags.at(self, p, _sq_px, _token_at(p) < 0).is_empty():
		_sel = -1
		ClashTags.open(self, ClashTags.at(self, p, _sq_px, true), p)  # two spells that clash: End it, Leave it
	elif not _moved and not _drawing() and _eye_at(p) >= 0:
		_sel = -1
		MapEye.show(self, _tokens()[_eye_at(p)])  # one tap: the ambush
	elif not _moved and _token_at(p) < 0 and _dm_here() and FightChips.at(self, p) != "":
		_sel = -1
		FightChips.tap(self, FightChips.at(self, p))  # the party split: go to that fight
	elif not _moved and _token_at(p) < 0 and _dm_here() and EncPlace.marker_at(self, p) != "":
		_sel = -1  # a token's card open: it closes (below), the placer over the map
		EncPlace.start(self, EncPlace.marker_at(self, p))  # a kept encounter: Bring them in
	elif not _moved and (on_knob(p) or _token_at(p) < 0) and _door_tap(p):
		pass  # the DM opened or closed a door
	elif not _moved and _token_at(p) < 0 and not _dm_here() and DoorCard.door_near(self, p) >= 0:
		DoorCard.open(self, DoorCard.door_near(self, p))  # a player's door card (C, the user's pick, 2026-12-10)
	elif not _moved and _sel < 0 and _token_at(p) < 0 and Furnish.tap(self, squares_at(p)):
		pass  # the DM: a piece of furniture's card (with a token's open, a tap there only closes that)
	elif not _moved:
		Furnish.close(self)
		_sel = _token_at(p)
		tapped.emit(_tokens()[_sel] if _sel >= 0 else {})
	_drag_token = -1
	_canvas.queue_redraw()  # a move waiting for "It's not your turn": back on its square meanwhile
	_keep()
	_show_token_bar()
	_canvas.queue_redraw()

# Layers (the user, 2026-12-07: hell hounds at a hill giant's feet): the later in the list, the
# higher it's drawn. Raise moves the token just over the next token up that it overlaps (one on
# the far side of the map changes nothing you'd see), Lower just under the next one down; held,
# they send it to the very top or bottom. Nothing it overlaps that way says so instead.
func _layer(step: int, all := false) -> void:
	var toks := _tokens()
	if _sel < 0 or _sel >= toks.size():
		return
	var j := -1
	var i := _sel + step
	while i >= 0 and i < toks.size():
		if _overlaps(_sel, i):
			j = i
			if not all:
				break
		i += step
	if j < 0:
		_layer_note("Already on top of what it touches" if step > 0 else "Already under what it touches")
		return
	var tk = toks[_sel]
	toks.remove_at(_sel)
	toks.insert(j, tk)
	_sel = j
	_changed()
	_show_token_bar()
	_canvas.queue_redraw()

# Whether Raise (1) or Lower (-1) would move the selected token: a token it overlaps that way.
var _layer_chips := []

# Again on every redraw of the map, so a token moved beside it by someone else counts.
func _dim_layer_chips() -> void:
	if _layer_chips.size() == 2 and is_instance_valid(_layer_chips[0]) and is_instance_valid(_layer_chips[1]):
		_layer_chips[0].modulate.a = 1.0 if _can_layer(1) else 0.4
		_layer_chips[1].modulate.a = 1.0 if _can_layer(-1) else 0.4

func _can_layer(step: int) -> bool:
	var toks := _tokens()
	if _sel < 0 or _sel >= toks.size():
		return false
	var i := _sel + step
	while i >= 0 and i < toks.size():
		if _overlaps(_sel, i):
			return true
		i += step
	return false

# Whether two tokens on the map cover a square in common (or touch, so a hound beside a giant's
# foot counts). Tokens waiting on the bench don't overlap anything.
func _overlaps(ia: int, ib: int) -> bool:
	var bench := _bench()
	if bench.has(ia) or bench.has(ib):
		return false
	var toks := _tokens()
	var a: Dictionary = toks[ia]
	var b: Dictionary = toks[ib]
	var ra := Rect2i(int(a.get("c", 0)), int(a.get("r", 0)), _span(a), _span(a)).grow(1)
	var rb := Rect2i(int(b.get("c", 0)), int(b.get("r", 0)), _span(b), _span(b))
	return ra.intersects(rb)

# Says it in the top bar for a few seconds, rebuilding only the bar (refresh() would close the
# card and fit the map again).
func _layer_note(text: String) -> void:
	_status = text
	_rebuild_bar()
	var tw := create_tween()
	tw.tween_interval(3.0)
	tw.tween_callback(func():
		if _status == text:
			_status = ""
			_rebuild_bar())

func _rebuild_bar() -> void:
	if not is_inside_tree() or not is_instance_valid(_bar):
		return
	_put_bar(_bar.get_index())

# The top bar, built again; every older one goes, so there's only ever one on the map.
func _put_bar(at := -1) -> void:
	for c in get_children():
		if c.has_meta("cc_bar") or c.has_meta("cc_rail"):
			c.queue_free()
	_bar = _top_bar(current())
	_bar.set_meta("cc_bar", true)
	add_child(_bar)
	if at >= 0:
		move_child(_bar, at)
	_rail = null
	if _rail_items.size():
		_rail = DmRail.build(t, _rail_items)
		_rail.set_meta("cc_rail", true)
		add_child(_rail)
		move_child(_rail, _bar.get_index())  # under the bar (its pop-ups over it)
		if _rail_had.size.x > 0:
			# Built again (a tap, a turn, a note): where the last one was until it's measured, so the
			# map isn't fitted again at every rebuild (Antigravity, 2026-12-14: a DM's pan snapped back).
			_rail.position = _rail_had.position
			_rail.size = _rail_had.size
		else:
			_place_rail()
		_place_rail.call_deferred()  # the bar's height known, its padding measured
	elif _rail_had.size.x > 0:
		# The rail went (a narrow window, a short one, a refresh): the map it was fitted beside goes
		# across again, and the tools, the card and the turn order come back to the edge.
		_rail_had = Rect2()
		if is_inside_tree():
			_rail_moved()
	_rail_items = []
	WalkBar.put(self)  # the DM's Turns: whose move it is

# ---------- the DM's rail (ui/dm_rail.gd; the user's pick C, 2026-12-14) ----------

var _rail: Control = null
var _rail_items := []  # the chips _top_bar put aside for the rail
var _rail_was := false  # whether the bar was last built with a rail
var _rail_had := Rect2()  # where the rail is, as last placed (empty: no rail); a rebuild of it the same size moves nothing
signal rail_moved  # the rail came, went or changed size: what sits beside it moves (ui/loot_page.gd)

# The DM's own map, or the table's map they run, on a tablet or a computer tall enough.
func _rail_on(rec: Dictionary) -> bool:
	if phone or rec.is_empty() or size.y / K.S < DmRail.MIN_H or size.x / K.S < DmRail.MIN_W or not _runs_tokens(rec):
		return false
	var net = TableNet.running(get_tree()) if is_inside_tree() else null
	return (net != null and net.role != "" and net.is_dm()) or TableNet.is_dm_profile(ch)

# The rail (local), or an empty rect without one. As last placed: while a refresh builds it again
# the map is still fitted beside it.
func rail_rect() -> Rect2:
	return _rail_had

# Down the left under the bar; what sits on the left moves over (the DM's column, the tools).
func _place_rail() -> void:
	if not is_instance_valid(_rail) or _rail.is_queued_for_deletion() or not is_inside_tree():
		return
	var was := _rail_had
	_rail.position = Vector2(8 * K.S, _dock_top())
	_rail.size = _rail.get_combined_minimum_size()
	_rail_had = Rect2(_rail.position, _rail.size)
	if _rail_had != was:
		_rail_moved()

# What sits beside the rail, moved to where it is now (or to the edge, the rail gone).
func _rail_moved() -> void:
	_clear_rail()
	var st := get_node_or_null("DmStrip")
	if st != null and st.has_method("_place"):
		st._place()
	get_tree().call_group("cc_turn_ui", "mark_dirty")
	_lay_card()
	_canvas.queue_redraw()
	rail_moved.emit()

# Moves: Turns and Free | Speed, beside the rail's chip or under the bar's (from •••: where ••• opens). Each switch works
# at once and the card stays, so the DM sees what's on now.
func _moves_pop() -> void:
	var net = TableNet.running(get_tree()) if is_inside_tree() else null
	if net == null or not net.is_dm():
		return
	var again := func():
		_rebuild_bar()
		_moves_pop.call_deferred()
	var tc := _slide_chip("Off", "On", net.walk_on(), func():
		net.walk_op("off" if net.walk_on() else "on")
		again.call())
	tc.name = "TurnsChip"
	var sc := _slide_chip("Free", "Speed", net.pace_on(), func():
		net.walk_op("speed_off" if net.pace_on() else "speed_on")
		again.call())
	sc.name = "SpeedChip"
	var row := func(title: String, sub: String, chip: Control) -> Control:
		return K.HB(10, [K.expand(K.VB(0, [K.L(title, t.fb, 15, t.text), K.L(sub, t.fb, 11, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})])), K.center_v(chip)])
	var v := K.VB(10)
	v.add_child(K.L("Moves outside a fight", t.fh, 19, t.accent))
	v.add_child(row.call("Turns", "the players move one at a time, in order; you move anyone", tc))
	v.add_child(row.call("How far", "Free: any distance. Speed: up to each one's speed, with Reset", sc))
	# The party's order (ui/party_order.gd; the user's pick B, 2026-12-21) and whether the fight's turns
	# go by it: Initiative Roll (as always) | Order (the party first, in its order).
	var names: Array = net.party_list(true).map(func(d): return net.walk_name(d))
	var oc := K.P({"fill": Color(t.accent, 0.12), "radius": 12, "border": t.accent, "bw": 1.0},
		K.L((", ".join(names) if names.size() else "Nobody yet") + " ›", t.fb, 13, t.accent, HORIZONTAL_ALIGNMENT_CENTER, {"clip": true}), [10, 4, 10, 4])
	oc.name = "OrderChip"
	oc.custom_minimum_size.x = 120 * K.S
	oc.tooltip_text = "Set the party's order: Turns go by it"
	K.on_tap(oc, func():
		_close_pop()
		load("res://ui/party_order.gd").open(get_tree(), t, net))
	oc.mouse_filter = Control.MOUSE_FILTER_STOP
	v.add_child(K.HB(10, [K.expand(K.VB(0, [K.L("Order", t.fb, 15, t.text), K.L("the party's, for Turns", t.fb, 11, t.text2)])), K.center_v(oc)]))
	var ic := _slide_chip("Roll", "Order", net.house_rule("init") == "order", func():
		net.set_house("init", "roll" if net.house_rule("init") == "order" else "order")
		again.call())
	ic.name = "InitChip"
	if net.house_rule("use") == "off":
		ic.free()  # house rules are off (ui/house_rules.gd): everyone rolls
	else:
		v.add_child(row.call("Initiative", "Roll: everyone rolls at Fight!. Order: the party first, in its order, then the monsters", ic))
	var at := Vector2(maxf(12.0, size.x / K.S - 300 - 24 - 10), 52)
	var chip: Control = _rail.find_child("MovesChip", true, false) if is_instance_valid(_rail) else null
	var on_bar: Control = _bar.find_child("MovesChip", true, false) if is_instance_valid(_bar) else null
	if chip != null and chip.is_visible_in_tree():
		at = Vector2(rail_rect().end.x + 8 * K.S, chip.global_position.y - global_position.y) / K.S
	elif on_bar != null and on_bar.is_visible_in_tree():
		# A phone's bar (the UI audit #12): under its chip, kept on the screen.
		var bx := (on_bar.global_position.x - global_position.x) / K.S
		at = Vector2(clampf(bx, 12.0, maxf(12.0, size.x / K.S - 300 - 24 - 10)), (on_bar.global_position.y - global_position.y + on_bar.size.y) / K.S + 6)
	_pop(v, at, 340.0)
	# Open again after a refresh: at someone else's table the switch flips when the host answers,
	# and that answer redraws the map (Antigravity, 2026-12-14: the card shut before it showed).
	_moves_open = true
	var node := _pop_node
	node.tree_exiting.connect(func():
		if _pop_node == node:  # shut, not drawn again
			_moves_open = false)

var _moves_open := false
var _view_open := false

# ---------- 2D / 3D tabletop view switcher (ui/map_view_3d.gd; the user's pick, 2026-12-17) ----------

func view_mode() -> String:
	if _view_mode == "":
		_view_mode = MapView3D.saved_view_mode()
	return _view_mode

func is_3d() -> bool:
	return view_mode() != "2d"

func mark_3d_dirty() -> void:
	if is_instance_valid(_view3d) and is_3d():
		_view3d.mark_dirty()

func wake_3d_fx() -> void:
	if is_instance_valid(_view3d) and is_3d():
		_view3d.wake_fx()

func screen_to_sq(p: Vector2) -> Vector2:
	if is_3d() and is_instance_valid(_view3d):
		return _view3d.screen_to_floor(p)
	return squares_at(p)

func _ensure_view3d() -> Control:
	if not is_instance_valid(_view3d):
		_view3d = MapView3D.new().setup(self)
		add_child(_view3d)
	if is_instance_valid(_canvas) and _view3d.get_index() != _canvas.get_index() + 1:
		move_child(_view3d, _canvas.get_index() + 1)
	return _view3d

func _sync_view_mode() -> void:
	var m := view_mode()
	var on3d := (m != "2d" and not current().is_empty())
	if is_instance_valid(_canvas):
		_canvas.visible = not on3d
	if is_instance_valid(_fx_layer):
		_fx_layer.visible = not on3d
	if is_instance_valid(_zoom_box):
		_place_zoom()  # in 3D only Fit (the UI audit #14)
	if on3d:
		var v3 := _ensure_view3d()
		if v3.view_mode != m:
			v3.set_mode(m)
		v3.set_active(true)
	else:
		if is_instance_valid(_view3d):
			_view3d.set_active(false)
		if is_instance_valid(_canvas):
			_canvas.queue_redraw()

# The 3D view's own buttons, where they are on the map; no size when they aren't out.
func cam_pad_rect() -> Rect2:
	var pad = _view3d._cam_pad if is_3d() and is_instance_valid(_view3d) else null
	if not is_instance_valid(pad) or not pad.is_visible_in_tree():
		return Rect2()
	return Rect2(pad.global_position - global_position, pad.size)

func set_view_mode(m: String) -> void:
	if not (m in MapView3D.MODES):
		return
	_view_mode = m
	MapView3D.pref_set("map_view_mode", m)
	if m != "2d":
		MapView3D.pref_set("map_last_3d", m)
	_sync_view_mode()
	_rebuild_bar()
	if is_instance_valid(walls_edit):
		walls_edit._place_fog_bar.call_deferred()

func _view_label_short() -> String:
	match view_mode():
		"iso": return "3D · Iso"
		"orbit": return "3D · Table"
		"fps": return "3D · 1st"
		_: return "View"

func _view_pop() -> void:
	var again := func():
		_rebuild_bar()
		_view_pop.call_deferred()
	var m := view_mode()
	var v := K.VB(10)
	v.name = "ViewPopover"
	v.add_child(K.L("Table view", t.fh, 19, t.accent))

	var mode_btns := []
	for opt in [["2d", "2D"], ["iso", "3D Iso"], ["orbit", "3D Table"], ["fps", "1st"]]:
		var code: String = opt[0]
		var lbl: String = opt[1]
		var lit := (m == code)
		var bc := _pick_chip(lbl, lit, func():
			set_view_mode(code)
			again.call())
		bc.name = "ViewMode_" + code
		bc.mouse_filter = Control.MOUSE_FILTER_STOP
		mode_btns.append(bc)
	var mode_sub: String = str({
		"2d": "Flat overhead map — the classic 2D view",
		"iso": "Angled 3D tabletop — even squares, drag to move, two fingers or right-drag to turn",
		"orbit": "Tilted 3D tabletop — natural depth, drag to move, two fingers or right-drag to turn",
		"fps": "From your token's eyes — drag to look around, tap a lit square or ▲ Step to walk",
	}.get(m, ""))
	v.add_child(K.VB(4, [K.HB(6, mode_btns), K.L(mode_sub, t.fb, 11, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})]))

	if m != "2d":
		var v3 := _ensure_view3d()
		var row := func(title: String, sub: String, right: Control) -> Control:
			return K.HB(10, [K.expand(K.VB(0, [K.L(title, t.fb, 14, t.text), K.L(sub, t.fb, 11, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})])), K.center_v(right)])
		if MapView3D.figures_found():
			v.add_child(_figures_rows(v3, again))
		else:
			var tok_sw := _slide_chip("Standees", "Pucks", v3.token_style == "pucks", func():
				v3.set_tokens_mode("standees" if v3.token_style == "pucks" else "pucks")
				again.call())
			tok_sw.name = "TokenStyleChip"
			v.add_child(row.call("Tokens", "upright paper miniatures, or round discs", tok_sw))

		var wall_btns := []
		for wopt in [["cutaway", "Cutaway"], ["low", "Low"], ["full", "Full"], ["off", "Off"]]:
			var wc: String = wopt[0]
			var wl: String = wopt[1]
			var wb := _pick_chip(wl, v3.wall_style == wc, func():
				v3.set_walls_mode(wc)
				again.call())
			wb.name = "WallStyle_" + wc
			wb.mouse_filter = Control.MOUSE_FILTER_STOP
			wall_btns.append(wb)
		var wall_hint := "Cutaway lowers front walls so tokens behind stay easy to tap"
		var wall_hint_col: Color = t.text2
		if Walls.of(current()).is_empty():
			wall_hint = "No walls drawn on this map yet — switch to 2D and use Tools to trace rooms and doors" if _dm_here() else "No walls drawn on this map yet — 3D shows the map floor, tokens and spell effects"
			wall_hint_col = t.accent if _dm_here() else t.text2
		v.add_child(K.VB(4, [
			K.L("3D walls & doors", t.fb, 14, t.text),
			K.HB(6, wall_btns),
			K.L(wall_hint, t.fb, 11, wall_hint_col, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}),
		]))

		if _dm_here():
			var rec_now := current()
			var cur_wt := Walls.wall_tex(rec_now)
			var cur_dt := Walls.door_tex(rec_now)
			var w_grid := GridContainer.new()
			w_grid.columns = 3
			w_grid.add_theme_constant_override("h_separation", int(5 * K.S))
			w_grid.add_theme_constant_override("v_separation", int(5 * K.S))
			for item in Textures3D.WALL_LIST:
				var wid: String = str(item[0])
				var wlbl: String = str(item[1])
				var sw := Textures3D.swatch_chip(t, Textures3D.wall_tex(wid), wlbl, cur_wt == wid, func():
					set_map_wall_tex(wid)
					again.call(), true)
				sw.name = "MapWallTex_" + wid
				w_grid.add_child(sw)
			var d_grid := GridContainer.new()
			d_grid.columns = 3
			d_grid.add_theme_constant_override("h_separation", int(5 * K.S))
			d_grid.add_theme_constant_override("v_separation", int(5 * K.S))
			for item in Textures3D.DOOR_LIST:
				var did: String = str(item[0])
				var dlbl: String = str(item[1])
				var dsw := Textures3D.swatch_chip(t, Textures3D.door_tex(did), dlbl, cur_dt == did, func():
					set_map_door_tex(did)
					again.call(), true)
				dsw.name = "MapDoorTex_" + did
				d_grid.add_child(dsw)
			v.add_child(K.line(Color(t.text2, 0.20)))
			v.add_child(K.VB(4, [
				K.L("Default wall look (this map)", t.fb, 13, t.text),
				w_grid,
				K.L("Default door look", t.fb, 13, t.text),
				d_grid,
				K.L("Auto samples the map floor, falling back to Stone on white maps. Hold or right-click any wall or door to override.", t.fb, 11, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}),
			]))

		var cam_btns := []
		for copt in [
			["↺ 45°", "CamLeft", func(): v3.rotate_by(-45.0)],
			["↻ 45°", "CamRight", func(): v3.rotate_by(45.0)],
			["Tilt", "CamTilt", func(): v3.tilt_step(0.0)],
			["Reset", "CamReset", func(): v3.fit_map(true)],
		]:
			var cfn: Callable = copt[2]
			var cb := _chip(K.L(str(copt[0]), t.fb, 13, t.text), cfn)
			cb.name = str(copt[1])
			cam_btns.append(cb)
		v.add_child(K.HB(6, cam_btns))

	# Your own 3D dice: over the sheet, or on the map by your token (the user's pick D, 2026-12-21).
	if DiceHand.wanted() and not _dm_here():
		var on_map: bool = DiceHand.where() == "map"
		var dsw := _slide_chip("Over the sheet", "On the map", on_map, func():
			DiceHand.set_pref("dice_where", "sheet" if on_map else "map")
			again.call())
		dsw.name = "DiceWhereChip"
		dsw.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		v.add_child(K.line(Color(t.text2, 0.20)))
		v.add_child(K.VB(4, [K.L("Your dice roll", t.fb, 14, t.text), dsw,
			K.L("By your token, where everyone looks" if on_map else "Everyone else still sees them by your token", t.fb, 11, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})]))

	# The DM's reminders when a turn starts (the user, 2026-12-24: "an optional DM Alert").
	if _dm_here():
		var rem := Reminders.on()
		var rsw := _slide_chip("Off", "On", rem, func():
			Reminders.set_on(not rem)
			if rem:
				turn_flash("", [])
			get_tree().call_group("cc_turn_ui", "mark_dirty")
			again.call())
		rsw.name = "RemindersChip"
		rsw.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		v.add_child(K.line(Color(t.text2, 0.20)))
		v.add_child(K.VB(4, [K.L("Reminders when a turn starts", t.fb, 14, t.text), rsw,
			K.L("Held, charmed, frightened…: a ring on the token, and a line in the turn order", t.fb, 11, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})]))

	# What becomes of a dead enemy (the user's pick D, 2026-12-24; core/bodies.gd).
	if _dm_here():
		var way := Bodies.way()
		var btns := []
		for w in Bodies.WAYS:
			var wk: String = w[0]
			var wb2 := _pick_chip(str(w[1]), way == wk, func():
				Bodies.set_way(wk)
				var netb = TableNet.running(get_tree())
				if netb != null:
					netb.bodies_again()
				again.call())
			wb2.name = "DeadWay_" + wk
			wb2.mouse_filter = Control.MOUSE_FILTER_STOP
			btns.append(wb2)
		var dead := K.VB(4, [K.L("Dead enemies", t.fb, 14, t.text), K.HB(6, btns), K.L(str({
			"bag": "A skull until the next turn starts, then a loot bag where it fell",
			"stay": "The skull stays where it fell",
			"gone": "A skull until the next turn starts, then off the map",
		}[way]) + ". The XP and loot always count.", t.fb, 11, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})])
		if way == "bag":
			var seen := Bodies.players_see()
			var ssw := _slide_chip("When you share the loot", "Always", seen, func():
				Bodies.set_players_see(not seen)
				again.call())
			ssw.name = "BagsSeenChip"
			ssw.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
			dead.add_child(K.L("Players see the bags", t.fb, 12, t.text2))
			dead.add_child(ssw)
		var off := Bodies.off_map(_tokens())
		if off.size():
			var bb := _chip(K.L("Bring back %d off the map" % off.size(), t.fb, 13, t.text), func():
				var put := {}
				for tk in off:
					put[str(tk.get("id", ""))] = "stay"
				var netb = TableNet.running(get_tree())
				if netb != null and netb.role != "":
					netb.bodies_put(put)
				else:
					for tk in off:
						tk["body"] = "stay"
					_changed()
				_canvas.queue_redraw()
				again.call())
			bb.name = "BringBack"
			bb.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
			dead.add_child(bb)
		v.add_child(K.line(Color(t.text2, 0.20)))
		v.add_child(dead)

	# The DM: a monster's rolls as the quick message, or in 3D dice first (the user, 2026-12-21).
	if DiceHand.wanted() and _dm_here():
		var m3 := DiceHand.monsters_wanted()
		var msw := _slide_chip("Quick message", "3D dice", m3, func():
			DiceHand.set_pref("dice_monsters", "msg" if m3 else "3d")
			again.call())
		msw.name = "MonsterDiceChip"
		msw.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		v.add_child(K.line(Color(t.text2, 0.20)))
		v.add_child(K.VB(4, [K.L("Monsters' rolls", t.fb, 14, t.text), msw,
			K.L("They roll on your screen first, about 2 seconds. A tap skips" if m3 else "The answer at once, no dice to wait for", t.fb, 11, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})]))

	var at := Vector2(maxf(12.0, size.x / K.S - 324 - 16), 52)
	var chip: Control = _bar.find_child("ViewChip", true, false) if is_instance_valid(_bar) else null
	if chip != null and chip.is_visible_in_tree():
		var cx := clampf((chip.global_position.x - global_position.x) / K.S, 10.0, maxf(10.0, size.x / K.S - 332.0))
		var cy := (chip.global_position.y - global_position.y + chip.size.y) / K.S + 6.0
		at = Vector2(cx, cy)
	_pop(v, at, 640.0)
	_view_open = true
	var node := _pop_node
	node.tree_exiting.connect(func():
		if _pop_node == node:
			_view_open = false)

# The rail came, went or changed: a view the app fitted and nobody moved since is fitted again,
# beside it; a view the DM zoomed keeps its zoom, and only slides out from under the rail when the
# whole map's width fits beside it. The DM's zoom is never lost.
func _clear_rail() -> void:
	if _tex == null or size.x < 1:
		return
	var k := MP.map_file(current())
	var f: Array = _fitted.get(k, [])
	if f.size() == 2 and is_equal_approx(f[0], _scale) and f[1].is_equal_approx(_off):
		_fit()
		_canvas.queue_redraw()
		return
	var r := rail_rect()
	if r.size.x <= 0:
		return
	var area := _view_area()
	var w := float(_tex.get_width()) * _scale
	if _off.x < area.position.x and w <= area.size.x:
		_off.x = area.position.x
		_keep()
		_canvas.queue_redraw()

# The DM's notes on the map (ui/map_notes.gd), where they belong each time the map is drawn.
func _place_notes() -> void:
	MapNotes.place(self)
	Furnish.place(self)

var _drag_note := ""  # the DM's note taken hold of (ui/map_notes.gd), or ""

func _note_press(p: Vector2) -> bool:
	_drag_note = MapNotes.at(self, p)
	if _drag_note != "":
		_drag_token = -1
	return _drag_note != ""

var _drag_thing := false  # the DM has hold of a piece of furniture (ui/map_furnish.gd)

# any: whichever piece is there (the Furniture tool is out), else only the tapped one; a token on it goes first.
func _thing_press(p: Vector2, any: bool) -> bool:
	_drag_thing = _dm_here() and (any or (Furnish.of(self) != null and _token_at(p) < 0)) and Furnish.press(self, p, squares_at(p), any)
	if _drag_thing:
		_drag_token = -1
	return _drag_thing

# Where the left's things start: right of the rail, else the map's edge.
func _left_x() -> float:
	var r := rail_rect()
	return r.end.x + 8 * K.S if r.size.x > 0 else 8 * K.S

# Across, the part clear for a bar or a note over the map (local x: from, to): beside a floating
# sheet, and beside the DM's rail and column where they reach down to `band` (y: from, to). The
# bars that centre over the map use it (ui/enc_place.gd, ui/area_place.gd, ui/walk_bar.gd).
func free_span(band := Vector2(-INF, INF)) -> Vector2:
	var full := size.x if size.x > 0 else get_viewport_rect().size.x
	var s := Vector2(0, full)
	if avoid.size.x > 0:
		if avoid.position.x > full - avoid.end.x:
			s.y = minf(s.y, avoid.position.x)
		else:
			s.x = maxf(s.x, avoid.end.x)
	for r in [rail_rect(), column_rect() if is_inside_tree() else Rect2()]:
		if r.size.x <= 0 or band.y < r.position.y or band.x > r.end.y:
			continue
		if r.position.x < full / 2.0:
			s.x = maxf(s.x, r.end.x)
		else:
			s.y = minf(s.y, r.position.x)
	return s

func _changed() -> void:
	MP.touch(current())
	if on_save.is_valid():
		on_save.call()
	mark_3d_dirty()
	var net = TableNet.running(get_tree())
	if net != null and net.role == "host":
		net.tokens_changed(current())
	elif net != null and _guest_map(current()) and net.is_dm():
		net.dm_tokens(MP.map_file(current()), _tokens())
	elif net != null and _guest_map(current()):
		for tk in _tokens():
			if tk.get("me", false):
				net.move_mine(MP.map_file(current()), int(tk.c), int(tk.r))

# ---------- the bar: which map, add a token, from the computer ----------

func _chip(content: Control, fn: Callable, primary := false) -> Control:
	var p := K.P({"fill": Color(t.accent, 0.9) if primary else Color(t.bg.fill2, 0.92), "radius": 16,
		"border": Color(t.accent, 0.5), "bw": 1.0}, content, [12, 6, 12, 6])
	K.on_tap(p, fn)
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	return p

# When the bar doesn't fit (a phone on its side, a narrow window), buttons go into ••• in this order,
# the DM's first (the user's pick, 2026-12-08: option B of mockups/shots/app/map-bar-more-options.jpg).
# The back button, the map, the table and ••• itself always stay; the tablet's bar fits as it is.
const LEAVE := ["Call a save", "Hurt / heal", "Loot", "NPCs", "All targets", "Tools", "House rules", "Play test", "Display", "Rewards", "View", "Ask", "Freeze", "Moves", "Show to the table", "+ Token", "Fight!", "My target", "Get maps",
	"Light", "Back to my token", "History", "Notes", "Send a note", "Test party", "Clock", "Ruler"]  # Ruler × last: the way to stop measuring stays in sight

var _bar_gap := 8
var _bar_w := 0.0  # the width the bar was fitted to: built again when the map's width changes

# One button of the bar: its chip, and its name and line in ••• if it has to leave ("" stays).
func _item(items: Array, node: Control, name := "", sub := "", fn := Callable(), lit := false) -> void:
	items.append({"node": node, "name": name, "sub": sub, "fn": fn, "lit": lit})

# The intro tour's map part (ui/tour.gd) for a player at the table, if the tour waits for it.
func _tour_map() -> void:
	if is_inside_tree() and is_visible_in_tree():
		load("res://ui/tour.gd").at_table_map(get_tree(), t)

# The game clock (core/clock.gd; the user's pick A, 2026-12-16: mockups/shots/app/clock-options.jpg):
# the day and time, for the DM always, for the players once the DM uses it. In a fight, its round and
# how long it has gone on ("the turn tracker can get cramped", the user), with the time after it where
# there's room. A tap: its window (ui/clock_card.gd).
func open_clock() -> void:
	var net = TableNet.running(get_tree()) if is_inside_tree() else null
	if net != null and net.role != "" and not net.the_clock().is_empty():
		ClockCard.open(get_tree(), t, net)

# A tool the DM pinned (ui/dm_strip.gd pins): in the column, or in ••• where there is none or no room.
func _pin_item(items: Array, k: String) -> void:
	var on: bool = walls_edit != null and is_instance_valid(walls_edit) and walls_edit.tool == k
	var ink: Color = t.bg.fill2 if on else t.accent
	var pic := K.drawn(Vector2(15, 15), func(c: Control): DmStrip.icon(c, k, c.size / 2.0, 15 * K.S, ink, on))
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var go := func(): DmStrip.pin_tap(self, k)
	var c := _chip(K.HB(5, [K.center_v(pic), K.center_v(K.L(DmStrip.PIN_NAMES[k], t.fb, 13, ink))]), go, on)
	c.name = "Pin" + k.capitalize()
	c.tooltip_text = "%s, one of your pinned tools. Hold it to take it off" % DmStrip.PIN_NAMES[k]
	K.on_hold(c, func(): DmStrip.pin_off(self, k))
	c.mouse_filter = Control.MOUSE_FILTER_STOP
	_item(items, c, "Pin:" + k, "one of your pinned tools", go, on)
	items[-1]["label"] = DmStrip.PIN_NAMES[k]
	items[-1]["more"] = not _rail_was

func _clock_text(net) -> String:
	var c: Dictionary = net.the_clock()
	var wide := size.x >= 700 * K.S
	var when := Clock.words(c) if wide else Clock.time(c)
	if not net.in_fight() or int(net.fight.get("round", 0)) <= 0:
		return when
	if size.x < 560 * K.S:
		return ClockCard.fight_time(net.fight)  # a phone upright: the turn order has the round
	var rd := "Round %d · %s" % [int(net.fight.round), ClockCard.fight_time(net.fight)]
	return "%s  |  %s" % [rd, when] if size.x >= 1000 * K.S else rd

func _clock_chip(net, pic := true) -> Control:
	var c: Dictionary = net.the_clock()
	var fighting: bool = net.in_fight() and int(net.fight.get("round", 0)) > 0
	var l := K.L(_clock_text(net), t.fb, 13, t.text)
	l.name = "ClockText"
	var p := _chip(K.HB(6, ([K.center_v(K.glyph("clock" if fighting else Clock.icon(c), t.accent, 15))] if pic else []) + [K.center_v(l)]), open_clock)
	p.name = "ClockChip"
	p.tooltip_text = "The game clock: %s. %s" % [Clock.words(c), "Move it on, or set it" if net.is_dm() else "What's running on you, and for how long"]
	return p

# The clock moved, or a round began: its words, or the whole bar when the chip comes or goes.
func _clock_moved() -> void:
	if not is_instance_valid(_bar):
		return
	var net = TableNet.running(get_tree()) if is_inside_tree() else null
	var l = _bar.find_child("ClockText", true, false)
	var want: bool = net != null and _clock_shows(net, current())
	if (l != null) != want or (l != null and l.text.length() != _clock_text(net).length()):
		_rebuild_bar()
	elif l != null and l.text != _clock_text(net):
		l.text = _clock_text(net)

# The minutes left on the Light button.
func _light_aged() -> void:
	if is_instance_valid(_bar) and _bar.find_child("LightChip", true, false) != null:
		_rebuild_bar()

func _clock_shows(net, rec: Dictionary) -> bool:
	if net.role == "" or not _table_map(rec):
		return false
	var c: Dictionary = net.the_clock()
	return not c.is_empty() and (net.is_dm() or c.get("on", false) == true)

func _top_bar(rec: Dictionary) -> Control:
	var items := []
	_rail_was = _rail_on(rec)  # the DM's rail: some buttons are built for it (Moves, Notes with ✉)
	if not rec.is_empty() and not _hinted and not MapMenu.seen():
		_hinted = true
		map_note.call_deferred(MapMenu.hint(), Callable(), 8.0)
	if on_back.is_valid():
		_item(items, _chip(K.L("‹", t.fb, 16, t.accent), on_back))
	var map_at := -1
	var map_text := ""
	if not rec.is_empty():
		var g: Dictionary = rec.get("grid", {})
		map_text = "%s · %d × %d%s" % ["%s", int(g.get("across", 0)), int(g.get("down", 0)), " · DM checked" if g.get("checked", false) else ""]
		map_at = items.size()
		_item(items, K.tour(_map_chip(map_text % _title(rec)), "maps"))
		if _runs_tokens(rec):
			if _table_map(rec):
				# No "DM" chip (the UI audit #6, the user's pick B, 2026-12-20: it opened the same menu as
				# the table's chip, "Hosting · 3").
				var neta = TableNet.running(get_tree())
				if neta.is_dm():
					# Call a save and Hurt / heal: on the rail's Play and fight sets (••• on a phone), the
					# turn order's names for them, in a fight or not (the UI audit #6: before, the table
					# menu's "Call for a save (a trap, a fall…)" and "Hurt or heal a player").
					var save_go := func(): load("res://ui/save_call.gd").open(get_tree(), t, neta)
					var sv := _chip(K.L("Call a save", t.fb, 13, t.text), save_go)
					sv.name = "CallSave"
					sv.tooltip_text = "Ask players for a saving throw (a trap, a fall, a spell)"
					_item(items, sv, "Call a save", "a trap, a fall, a spell", save_go)
					var hurt_go := func(): load("res://ui/hurt_heal.gd").open(get_tree(), t, neta)
					var hh := _chip(K.L("Hurt / heal", t.fb, 13, t.text), hurt_go)
					hh.name = "HurtHealMenu"
					hh.tooltip_text = "Damage or heal players (a trap, a potion, the DM's call)"
					_item(items, hh, "Hurt / heal", "damage or heal players", hurt_go)
					# The DM's Freeze (the user's pick A, 2026-12-12: mockups/shots/app/turn-lock-options.jpg):
					# every player paused, no moves or rolls, a strip on their screens; another tap lifts it.
					var fz: bool = neta.frozen
					var ftog := func(): neta.set_frozen(not neta.frozen)
					var fzc := _chip(K.L("Frozen · go on" if fz else "Freeze", t.fb, 13, t.bg.fill2 if fz else t.text), ftog, fz)
					fzc.name = "FreezeChip"
					_item(items, fzc, "Freeze", "pause every player: no moves or rolls", ftog, fz)
					# Turns outside a fight (the user's pick, 2026-12-13, ui/walk_bar.gd): the players move
					# one at a time; the DM moves anyone, never counted.
					var wk: bool = neta.walk_on()
					var sp: bool = neta.pace_on()
					# One Moves button for both, on the rail and a phone's bar (the UI audit #12, the user's pick
					# B, 2026-12-20: a phone had a Turns chip and a Free | Speed slide): it opens Turns and
					# Free | Speed in a card, and says what's on. They're for outside a fight, so in one it's in •••.
					var m_sub := ("turns · " if wk else "") + ("speed" if sp else "free")
					var mvc := _chip(K.VB(0, [K.L("Moves", t.fb, 13, t.bg.fill2 if wk or sp else t.text, HORIZONTAL_ALIGNMENT_CENTER),
						K.L(m_sub, t.fb, 11, Color(t.bg.fill2, 0.8) if wk or sp else t.text2, HORIZONTAL_ALIGNMENT_CENTER)]), _moves_pop, wk or sp)
					mvc.name = "MovesChip"
					mvc.tooltip_text = "Outside a fight: Turns (one at a time) and Free | Speed (how far)"
					K.tour(mvc, "moves")
					_item(items, mvc, "Moves", "outside a fight: turns, and how far", _moves_pop, wk or sp)
					items[-1]["more"] = neta.in_fight()
				if neta.is_dm():
					var all_on: bool = neta.aims_now() == "all"
					var aim_all := func(): neta.show_aims("" if neta.aims_now() == "all" else "all")
					_item(items, _chip(K.L("All targets", t.fb, 13, t.bg.fill2 if all_on else t.accent), aim_all, all_on), "All targets", "everyone's arrows", aim_all, all_on)
			_item(items, K.tour(_chip(K.L("+ Token", t.fb, 13, t.accent), _add_token), "token"), "+ Token", "a monster or a player", _add_token)
			var netf = TableNet.running(get_tree()) if is_inside_tree() else null
			var dm_here: bool = (netf != null and netf.role != "" and netf.is_dm()) or TableNet.is_dm_profile(ch)
			_fight_chip_on = netf != null and netf.in_fight()
			if dm_here:
				# The DM's tool strip (ui/dm_strip.gd): out again if it was out last time.
				if DmStrip.kept_open() and get_node_or_null("DmStrip") == null and not has_meta("strip_tried"):
					set_meta("strip_tried", true)
					(func():
						if is_inside_tree() and get_node_or_null("DmStrip") == null:
							DmStrip.toggle(self)
							_rebuild_bar()).call_deferred()
				var wl_on := get_node_or_null("DmStrip") != null
				var walls_t := func():
					DmStrip.toggle(self)
					_rebuild_bar()
				var wc := _chip(K.L("Tools", t.fb, 13, t.bg.fill2 if wl_on else t.text), walls_t, wl_on)
				wc.name = "WallsChip"
				K.tour(wc, "tools")
				wc.tooltip_text = "The DM's tools: rooms, walls, doors, windows"
				_item(items, wc, "Tools", "rooms, walls and doors: only you see them", walls_t, wl_on)
				for k in DmStrip.pins():
					_pin_item(items, k)
				# The map's loot tables (ui/loot_page.gd): on Prep's rail, else in •••.
				var lp_on := get_node_or_null("LootPage") != null
				var loot_t := func():
					LootPage.toggle(self)
					if LootPage.is_open(self) and on_history.is_valid():
						on_history.call()  # the wizard's chat shuts: one page at a time
					_rebuild_bar()
				var lpc := _chip(K.L("Loot", t.fb, 13, t.bg.fill2 if lp_on else t.text), loot_t, lp_on)
				lpc.name = "LootChip"
				lpc.tooltip_text = "This map's loot tables: rolled when an encounter is beaten, or now (a chest)"
				_item(items, K.tour(lpc, "loot"), "Loot", "this map's loot tables", loot_t, lp_on)
				# The map's NPCs (ui/npc_page.gd): on Prep's rail, else in •••.
				var np_on := get_node_or_null("NpcPage") != null
				var npc_t := func():
					NpcPage.toggle(self)
					if NpcPage.is_open(self) and on_history.is_valid():
						on_history.call()  # the wizard's chat shuts: one page at a time
					_rebuild_bar()
				var npc_c := _chip(K.L("NPCs", t.fb, 13, t.bg.fill2 if np_on else t.text), npc_t, np_on)
				npc_c.name = "NpcChip"
				npc_c.tooltip_text = "This map's NPCs: who they are, their mood and your notes; put one on the map"
				_item(items, K.tour(npc_c, "npcs"), "NPCs", "the people on this map", npc_t, np_on)
			if dm_here:
				# In a fight too: another one in another room (the party split, the user, 2026-12-13); then it
				# says so (the UI audit's odd controls, 2026-12-20: "Fight!" mid-fight started another one).
				var fc := _chip(K.L("Another fight…" if _fight_chip_on else "Fight!", t.fb, 13, t.bg.fill2 if not _fight_chip_on else t.text), _fight_pick, not _fight_chip_on)
				fc.tooltip_text = "Another fight, in another room: the one on now waits" if _fight_chip_on else "Start a fight: pick the room, then they roll initiative"
				if not _fight_chip_on:
					K.tour(fc, "fight")  # the tour's step is for starting one
				_item(items, fc, "Fight!", "another fight, in another room" if _fight_chip_on else "pick the room; they roll initiative", _fight_pick, not _fight_chip_on)
		# The ruler is in the map's menu (hold or right-click: Measure from here); the bar shows it
		# only while measuring, to stop (the user's pick A, 2026-12-09).
		if _ruler_on:
			var ru := _chip(K.L("Ruler  ×", t.fb, 13, t.bg.fill2), stop_ruler, true)
			ru.name = "RulerStop"
			ru.tooltip_text = "Stop measuring"
			_item(items, ru, "Ruler", "stop measuring", stop_ruler, true)
		var on3 := is_3d()
		var vcol: Color = t.bg.fill2 if on3 else t.text
		var vc := _chip(K.HB(5, [K.L(_view_label_short(), t.fb, 13, vcol), K.center_v(K.icon("chevron_down", t.bg.fill2 if on3 else t.accent, 10))]), _view_pop, on3)
		vc.name = "ViewChip"
		vc.tooltip_text = "Table view: 2D or 3D tabletop, camera and standees (hold to flip 2D / 3D)"
		K.on_hold(vc, func(): set_view_mode("2d" if is_3d() else MapView3D.saved_last_3d()))
		vc.mouse_filter = Control.MOUSE_FILTER_STOP
		K.tour(vc, "view")
		_item(items, vc, "View", "2D or 3D tabletop, camera and standees", _view_pop, on3)
		if _my_token() >= 0:
			var me_b := _chip(K.center(K.glyph("center", t.accent, 15)), center_me)
			me_b.tooltip_text = "Back to my token"
			_item(items, me_b, "Back to my token", "the map moves to you", center_me)
			var netm = TableNet.running(get_tree()) if is_inside_tree() else null
			var my_id := str(_tokens()[_my_token()].get("id", ""))
			if netm != null and _table_map(rec):
				_tour_map.call_deferred()
			if netm != null and netm.role != "" and _table_map(rec) and my_id != "":
				var mine_on: bool = netm.aims_now() == my_id
				var aim_mine := func(): netm.show_aims("" if netm.aims_now() == my_id else my_id)
				var mt := _chip(K.L("My target", t.fb, 13, t.bg.fill2 if mine_on else t.text), aim_mine, mine_on)
				mt.tooltip_text = "Shows your arrow on everyone's screen for 5 seconds"
				_item(items, mt, "My target", "your arrow on every screen for 5 seconds", aim_mine, mine_on)
			# Your light (ui/light_pick.gd): where it's dim or dark, or while you carry one; lit, a
			# tap puts it out. With darkvision and nothing lit, it says Darkvision.
			var my_tk: Dictionary = _tokens()[_my_token()]
			if netm != null and _table_map(rec) and LightPick.wanted(netm, rec, my_tk):
				var lit := Walls.token_light(my_tk)
				var holder := {}
				var light_fn := func():
					var c: Control = holder.get("c")
					var r := Rect2(global_position + Vector2(size.x - 320 * K.S, 50 * K.S), Vector2(300, 36) * K.S)
					if is_instance_valid(c) and c.is_visible_in_tree():
						r = c.get_global_rect()
					LightPick.tap(self, t, ch, netm, r, lit, _rebuild_bar)
				var dv := _darkvision()
				var dark: String = str(MapShade.dark_of(_computed().get("senses", [])).name)
				var lc := _chip(LightPick.content(t, lit, dv, dark, LightPick.left(ch, lit)), light_fn, lit != "")
				lc.name = "LightChip"
				K.tour(lc, "map_light")  # the intro tour's map part (ui/tour.gd)
				lc.tooltip_text = "Put your light out" if lit != "" else ("%s, or a light from your gear" % dark if dv > 0 else "Light a torch, a lantern or a candle from your gear")
				holder["c"] = lc
				_item(items, lc, "Light", "out" if lit != "" else ("%s, or a light from your gear" % dark.to_lower() if dv > 0 else "a light from your gear"), light_fn, lit != "")
	var netb = TableNet.running(get_tree()) if is_inside_tree() else null
	if netb != null and _clock_shows(netb, rec):
		_item(items, _clock_chip(netb), "Clock", Clock.words(netb.the_clock()), open_clock)
	var show := Callable()
	if netb != null and netb.role == "guest" and netb.is_dm() and not rec.is_empty() and not rec.has("table"):
		show = show_to_table
	elif netb != null and netb.role == "host" and not rec.is_empty() and MP.map_file(rec) != netb.shared_file:
		show = show_to_table
	if show.is_valid():
		_item(items, _chip(K.L("Show to the table", t.fb, 13, t.bg.fill2), show, true), "Show to the table", "the map you're looking at", show)
	if netb != null and netb.role != "":
		# The combat history (ui/combat_log.gd): everyone's, the DM's Undo.
		var open_log := get_node_or_null("CombatLog") != null
		var hist := func():
			if get_node_or_null("NotesLog") != null:
				load("res://ui/notes_log.gd").toggle(self)  # one drawer at a time
			if get_node_or_null("RewardsLog") != null:
				load("res://ui/rewards_log.gd").toggle(self)
			if get_node_or_null("DisplayPage") != null:
				load("res://ui/display_page.gd").toggle(self)
			load("res://ui/combat_log.gd").toggle(self)
			if get_node_or_null("CombatLog") != null and on_history.is_valid():
				on_history.call()  # the DM's wizard's chat shuts: one drawer at a time
			_rebuild_bar()
		_item(items, _chip(K.L("History", t.fb, 13, t.bg.fill2 if open_log else t.text), hist, open_log), "History", "the fight so far", hist, open_log)
	if netb != null and netb.role != "" and not netb.is_dm():
		# The envelope (ui/note_write.gd): a note by familiar; a player's sheet has one too, out of
		# sight while the phone is on its side. The DM's is on Notes (the UI audit #18, below).
		var nw := load("res://ui/note_write.gd")
		var send := func():
			if nw.at_table(netb):
				nw.open(get_tree(), netb)
		var env := _chip(K.center(nw.envelope_icon(t)), send)
		env.name = "Envelope"
		env.tooltip_text = "Send a note (a familiar carries it)"
		_item(items, env, "Send a note", "a familiar carries it", send)
	if netb.is_dm() if netb != null and netb.role != "" else TableNet.is_dm_profile(ch):
		# Notes passed by familiar (ui/notes_log.gd): the DM's count of the ones not read yet. Off a
		# table too, for the handouts a DM makes ready at home (ui/handout_list.gd).
		var open_notes := get_node_or_null("NotesLog") != null
		var unread: int = netb.notes_unread() if netb != null and netb.role != "" else 0
		_notes_seen = unread
		var nts := func():
			load("res://ui/notes_log.gd").toggle(self)
			if get_node_or_null("NotesLog") != null and on_history.is_valid():
				on_history.call()  # the wizard's chat shuts: one drawer at a time
			_rebuild_bar()
		var n_col: Color = t.bg.fill2 if open_notes else (t.accent if unread else t.text)
		# The envelope is on Notes, its drawer writes one (To everyone, To one player): one chip, on the
		# rail and a phone's bar (the UI audit #18, the user's pick B, 2026-12-20: a phone had the
		# envelope and Notes · N side by side; the user, 2026-12-11: "the DM does not have a message
		# icon in the toolbar"). It leaves the bar late, where the envelope did, so the count shows.
		var nl: Control = K.HB(6, [K.center_v(load("res://ui/note_write.gd").envelope_icon({"accent": n_col})),
			K.L("Notes" + (" · %d" % unread if unread else ""), t.fb, 13, n_col)])
		var nc := _chip(nl, nts, open_notes)
		nc.name = "NotesChip"
		_item(items, nc, "Notes", "handouts, and notes passed by familiar", nts, open_notes)
		# A small screen on the table (ui/display_page.gd, core/table_display.gd; the user's pick A, 2026-12-25).
		var open_dp := get_node_or_null("DisplayPage") != null
		var dps := func():
			load("res://ui/display_page.gd").toggle(self)
			if get_node_or_null("DisplayPage") != null and on_history.is_valid():
				on_history.call()  # the wizard's chat shuts: one drawer at a time
			_rebuild_bar()
		var dp := _chip(K.L("Display", t.fb, 13, t.bg.fill2 if open_dp else t.text), dps, open_dp)
		dp.name = "DisplayChip"
		dp.tooltip_text = "A small screen on the table: whose turn it is, your message, the clock"
		_item(items, dp, "Display", "a small screen on the table: turns, messages, the clock", dps, open_dp)
		items[-1]["more"] = true  # with no rail (a phone) in •••: the bar has no room for it beside the clock
		if netb != null:
			load("res://core/table_display.gd").again.call_deferred(netb, self)
		# Rewards after a fight (ui/rewards_log.gd): shown while one waits to be given out.
		var at_one: bool = netb != null and netb.role != ""
		var waiting: int = netb.rewards_open().size() if at_one else 0
		var open_rw := get_node_or_null("RewardsLog") != null
		if waiting > 0 or open_rw or (at_one and netb.rewards_given().size() > 0):  # given out tonight: Take back is there
			var rws := func():
				load("res://ui/rewards_log.gd").toggle(self)
				if get_node_or_null("RewardsLog") != null and on_history.is_valid():
					on_history.call()  # the wizard's chat shuts: one drawer at a time
				_rebuild_bar()
			var rl := K.L("Rewards" + (" · %d" % waiting if waiting else ""), t.fb, 13, t.bg.fill2 if open_rw else t.accent)
			_item(items, _chip(rl, rws, open_rw), "Rewards", "XP and loot from the fights", rws, open_rw)
	if on_ask.is_valid():
		# The DM's wizard (ui/dm_ask.gd): on puts its hat on the map and opens its chat; again puts it away.
		var in_bar: Control = ask_bar.call() if ask_bar.is_valid() and ask_tap.is_valid() else null
		if in_bar != null:
			# The DM's column down the right: the wizard sits here, not on the map (ui/dm_ask.gd).
			var ak := _chip(in_bar, ask_tap, true)
			K.on_hold(ak, on_ask)
			ak.mouse_filter = Control.MOUSE_FILTER_STOP
			ak.tooltip_text = "Tap: the wizard's chat · hold: put the wizard away"
			_item(items, K.tour(ak, "dm_ask"), "Ask", "the wizard's chat", ask_tap, true)
			items[-1]["hold"] = {"name": "Put the wizard away", "sub": "its hat and its chat", "fn": on_ask}  # in •••: no hold there, a row of its own
		else:
			var ak := _chip(K.L("Ask", t.fb, 13, t.bg.fill2 if ask_on else t.accent), on_ask, ask_on)
			ak.tooltip_text = "Put the wizard away (or hold its hat)" if ask_on else "The wizard: its chat, and its hat on the map"
			_item(items, K.tour(ak, "dm_ask"), "Ask", "the wizard and its hat", on_ask, ask_on)
	_item(items, K.tour(_chip(K.L(_table_chip_text(), t.fb, 13, t.accent), _table_menu), "together"))
	if is_inside_tree() and _dm_rules():
		# In ••• whatever the room, for the DM (the user asked where it was, 2026-12-22).
		_item(items, _chip(K.L("House rules", t.fb, 13, t.text), _open_house), "House rules", "what this table plays its own way", _open_house)
		items[-1]["more"] = true
		if netb == null or netb.role in ["", "host"]:
			if TableNet.play_test(get_tree()) != null:
				_item(items, _chip(K.L("Play test", t.fb, 13, t.bg.fill2), _play_test, true), "Test party", "hide or show their cards", _play_test, true)  # on the bar while it's on, if there's room
			else:
				_item(items, _chip(K.L("Play test", t.fb, 13, t.text), _play_test), "Play test", "a party of four plays this map by itself", _play_test)
				items[-1]["more"] = true
	if on_sync.is_valid():
		_item(items, _chip(K.HB(6, [K.center_v(K.icon("refresh", t.accent, 13)), K.L("Get maps", t.fb, 13, t.text)]), _sync), "Get maps", "from your computer", _sync)
	# The DM's rail (ui/dm_rail.gd, the user's pick C, 2026-12-14): this part of the night's buttons
	# down the left, Prep | Play on the bar after the map, the rest in •••. The DM chip goes: the
	# table's button opens the same menu.
	var pre_gone := []
	_rail_items = []
	if _rail_was:
		var netr = TableNet.running(get_tree()) if is_inside_tree() else null
		var m: String = DmRail.mode(netr)
		var map_it = items[map_at] if map_at >= 0 else null
		var keep := []
		for it in items:
			var where: String = DmRail.place(str(it.name), m)
			if where == "rail":
				_rail_items.append(it)
			else:
				keep.append(it)
				if where == "more":
					pre_gone.append(it)
		# In the list's order, so + Token and Tools keep their place at the top whatever the part.
		var fits := DmRail.fit(_rail_items, m, size.y - _dock_top() - 8 * K.S)
		_rail_items = fits.on.map(func(it): return it.node)
		keep.append_array(fits.out)
		pre_gone = fits.out + pre_gone
		var sw: Control
		if m == "fight":
			sw = _chip(K.L("In a fight", t.fb, 13, t.text), func(): map_note("A fight is on: the rail has its buttons. Prep and Play come back when it ends.", Callable(), 4.0))
			sw.tooltip_text = "The rail has the fight's buttons until it ends"
		else:
			var flip := func():
				var nn = TableNet.running(get_tree()) if is_inside_tree() else null
				DmRail.set_mode("play" if DmRail.mode(nn) == "prep" else "prep")
				_rebuild_bar()
				if DmRail.mode(nn) == "play":
					elsewhere_note()
			sw = _slide_chip("Prep", "Play", m == "play", flip)
			sw.tooltip_text = "Prep: the buttons for setting up. Play: for exploring. A fight brings its own."
			K.tour(sw, "rail_switch")  # the intro tour (ui/tour.gd); not "In a fight"
		sw.name = "RailSwitch"
		var sw_at: int = (keep.find(map_it) + 1) if map_it != null else mini(1, keep.size())
		keep.insert(sw_at, {"node": sw, "name": "", "sub": "", "fn": Callable(), "lit": false})
		items = keep
		map_at = items.find(map_it) if map_it != null else -1
	# Too wide: the map's date without its year, then buttons into ••• until the rest fits.
	_bar_w = size.x if size.x > 0 else get_viewport_rect().size.x
	_bar_gap = 6 if _bar_w < 480 * K.S else 8  # a phone upright: a little closer, for the clock
	var room := _bar_w - 20 * K.S
	var gone := pre_gone
	var forced := []  # in ••• whatever the room (Moves in a fight), in its place in LEAVE's order
	for it in items:
		if it.get("more", false) and not (it in gone):
			forced.append(it)
	gone.append_array(forced)
	if _row_w(items, gone) > room and map_at >= 0:
		items[map_at].node.free()
		items[map_at].node = K.tour(_map_chip(map_text % _short_title(rec)), "maps")
	for nm in LEAVE:
		if _row_w(items, gone) <= room:
			break
		if nm == "Clock" and map_at >= 0:
			# A phone upright: before the clock goes, the map's name without its size, then the clock
			# without its picture, then a long name cut short.
			var title := _short_title(rec)
			_new_node(items[map_at], K.tour(_map_chip(title), "maps"))
			for it in items:
				if it.name == "Clock" and _row_w(items, gone) > room:
					_new_node(it, _clock_chip(netb, false))
			while _row_w(items, gone) > room and title.length() > 6:
				title = title.trim_suffix("…").left(-1).strip_edges() + "…"
				_new_node(items[map_at], K.tour(_map_chip(title), "maps"))
			if _row_w(items, gone) <= room:
				break
		for it in items:
			if (it.name == nm or str(it.name).begins_with(nm + ":")) and not (it in gone):  # "Moves: speed"
				gone.append(it)
	for it in forced:
		gone.erase(it)  # all of them first: each finds its place among the rest
	for it in forced:
		var k := LEAVE.find(str(it.name).split(":")[0])
		var at := gone.size()
		for j in gone.size():
			if LEAVE.find(str(gone[j].name).split(":")[0]) > k:
				at = j
				break
		gone.insert(at, it)
	var kids := []
	var gone_marks := []  # the intro tour's marks on the buttons going into ••• (ui/tour.gd lights •••)
	for it in gone:
		if it.node.has_meta("tour"):
			gone_marks.append(str(it.node.get_meta("tour")))
	for it in items:
		if it in gone:
			it.node.free()
		elif it.name != "Clock":
			kids.append(it.node)
	# A note for a few seconds (Hidden from players, Up to date…) takes what room is left, cut short.
	var note := K.L(_status, t.fb, 12, t.text2, HORIZONTAL_ALIGNMENT_RIGHT)
	note.clip_text = true
	note.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	note.custom_minimum_size.x = 0
	var note_box := K.center_v(K.expand(note))
	note_box.name = "BarNote"
	_let_through(note_box)  # it fills the bar's empty middle: presses there go on to the map (Antigravity, batch 7)
	kids.insert(kids.size() - (1 if on_sync.is_valid() and not gone.any(func(x): return x.name == "Get maps") else 0), note_box)
	for it in items:
		if it.name == "Clock" and not (it in gone):
			kids.append(it.node)  # at the bar's right end
	if gone.size() or ask_switch.is_valid():
		var more := _chip(K.L("•••", t.fb, 13, t.accent), _more_menu.bind(gone))
		more.tooltip_text = "More: " + ", ".join(gone.map(func(x): return x.get("label", x.name)) + (["Wizard asks before doing"] if ask_switch.is_valid() else []))
		if gone_marks.size():
			K.tour(more, "more").set_meta("tour_in", gone_marks)
		kids.append(more)
	var bar := MarginContainer.new()
	bar.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	for side in ["left", "right", "top"]:
		bar.add_theme_constant_override("margin_" + side, int(10 * K.S))
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var hb := K.HB(_bar_gap, kids)
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_child(hb)
	return bar

# Another chip for one of the bar's buttons, before the bar is on screen.
func _new_node(it: Dictionary, node: Control) -> void:
	it.node.free()
	it.node = node

func _map_chip(text: String) -> Control:
	return _chip(K.HB(6, [K.L(text, t.fb, 13, t.text), K.center_v(K.icon("chevron_down", t.accent, 11))]), _open_maps)

# How wide the bar's row is without the buttons gone (and with ••• if any have gone).
func _row_w(items: Array, gone: Array) -> float:
	var w := 0.0
	var n := 0
	for it in items:
		if not (it in gone):
			w += _min_w(it.node)
			n += 1
	if gone.size() or ask_switch.is_valid():
		w += 44 * K.S  # •••, about (its gap: n)
		n += 1
	return w + _bar_gap * K.S * n  # a gap between each two, the note's in the empty middle too (BarNote)

# A control's least width before it's on screen: Godot leaves a chip's padding and a row's gaps out of
# get_combined_minimum_size until a frame after it's added (a chip came out 24 short), so those are
# added here from the chip's own style and the row's own gap.
static func _min_w(n: Control) -> float:
	var kids: Array = n.get_children().filter(func(c): return c is Control and c.visible)
	var w := 0.0
	if n is PanelContainer:
		for c in kids:
			w = maxf(w, _min_w(c))
		var sb: StyleBox = n.get_theme_stylebox("panel")
		w += sb.get_minimum_size().x if sb != null else 0.0
	elif n is HBoxContainer:
		for c in kids:
			w += _min_w(c)
		w += n.get_theme_constant("separation") * maxf(0, kids.size() - 1)
	elif n is MarginContainer:
		for c in kids:
			w = maxf(w, _min_w(c))
		w += n.get_theme_constant("margin_left") + n.get_theme_constant("margin_right")
	elif n is Container:
		for c in kids:
			w = maxf(w, _min_w(c))
	else:
		w = n.get_combined_minimum_size().x
	return maxf(w, n.custom_minimum_size.x)

# ••• : the buttons that didn't fit, one a row with a line saying what each does; a lit one ticked.
func _more_menu(gone: Array) -> void:
	var v := K.VB(4)
	for it in gone:
		var row := K.HB(10, [K.expand(K.VB(0, [K.L(it.get("label", it.name), t.fb, 15, t.accent if it.lit else t.text), K.L(it.sub, t.fb, 11, t.text2)])),
			K.center_v(K.icon("check" if it.lit else "none", t.accent, 14))])
		var p := K.P({"fill": Color(t.accent, 0.1 if it.lit else 0.03), "radius": 10}, row, [10, 6, 10, 6])
		var fn: Callable = it.fn
		K.on_tap(p, func():
			_close_pop()
			fn.call())
		v.add_child(p)
		if it.has("hold"):  # what its hold does on the bar (Ask: put the wizard away)
			var hp := K.P({"fill": Color(t.accent, 0.03), "radius": 10}, K.VB(0, [K.L(it.hold.name, t.fb, 15, t.text), K.L(it.hold.sub, t.fb, 11, t.text2)]), [10, 6, 10, 6])
			hp.name = "More_" + str(it.hold.name).replace(" ", "")
			var hfn: Callable = it.hold.fn
			K.on_tap(hp, func():
				_close_pop()
				hfn.call())
			v.add_child(hp)
	if ask_switch.is_valid():
		# The user's own idea, 2026-12-22: "we could add a dm option to the ... menu 'Wizard asks before
		# doing' as a yes / no slide control" (core/dm_do.gd asks).
		var on: bool = ask_switch.call()
		var flip := func():
			ask_switch.call(not on)
			_close_pop()
			_more_menu(gone)
		var sw := _slide_chip("No", "Yes", on, flip)
		sw.name = "WizardAsks"
		var words := K.VB(0, [K.L("Wizard asks before doing", t.fb, 15, t.text), K.L("It shows its plan, and you tick it" if on else "It does things at once, with an Undo", t.fb, 11, t.text2)])
		v.add_child(K.P({"fill": Color(t.accent, 0.03), "radius": 10}, K.HB(10, [K.expand(words), K.center_v(sw)]), [10, 6, 10, 6]))
	_pop(v, Vector2(maxf(12.0, size.x / K.S - 300 - 24 - 10), 52))

# A map taken off the list: "Get maps" doesn't bring it back, and its picture goes when no
# character (nor the DM's screen) still has it.
func _forget_map(r: Dictionary) -> void:
	if not (ch.get("maps_removed") is Array):
		ch["maps_removed"] = []
	var file := MP.map_file(r)
	if not (file in ch.maps_removed):
		ch.maps_removed.append(file)
	var path := str(r.get("map", ""))
	if path == "" or not FileAccess.file_exists(path):
		return
	var others := []
	var st = load("res://core/storage.gd").new()
	for row in st.list():
		var c = st.get_character(row.id)
		if c is Dictionary and str(c.get("id", "")) != str(ch.get("id", "")):
			others.append(c)
	if str(ch.get("id", "")) != "dm":
		others.append(load("res://ui/dm_home.gd").load_profile())
	for c in others:
		for x in c.get("maps", []):
			if x is Dictionary and str(x.get("map", "")) == path:
				return
	DirAccess.remove_absolute(path)

static func _when(rec: Dictionary) -> String:
	var at := str(rec.get("at", ""))  # "2026-12-05 20:29:00", local time
	return at.substr(0, 16) if at.length() >= 16 else "Map"

# A map's title: the name it was given (Rename in the Maps list; the user's pick A, 2026-12-21,
# mockups/shots/app/map-name-options.jpg), else its date. The name stays on the DM's own devices
# (core/map_photo.gd DM_ONLY): the players' bar keeps the date.
static func _title(rec: Dictionary) -> String:
	var n := str(rec.get("name", "")).strip_edges()
	return n if n != "" else _when(rec)

# The top bar's, when the bar is short of room: "12-11 20:00", or the name cut to 14 letters.
static func _short_title(rec: Dictionary) -> String:
	var n := str(rec.get("name", "")).strip_edges()
	if n != "":
		return n if n.length() <= 15 else n.substr(0, 14).strip_edges() + "…"
	var when := _when(rec)  # "2026-12-11 20:00" → "12-11 20:00"
	return when.substr(5) if when.length() >= 16 else when

const NAME_MAX := 40

func _empty() -> Control:
	var v := K.VB(10)
	v.add_child(K.L("No maps yet", t.fh, 22, t.text, HORIZONTAL_ALIGNMENT_CENTER))
	# The DM's tools (the rail: + Token, Loot, NPCs) need a map to sit beside: say so, or a new DM
	# looks for them (the user on a new tablet, 2026-12-15: "the rail in DM mode isnt there").
	var words := "Add the map you'll run: take or choose a photo of it, then straighten it. Your DM tools (+ Token, Loot, NPCs) open beside it." if TableNet.is_dm_profile(ch) else "Photograph the table's map at the end of a session, straighten it, and it shows here with your tokens on it."
	v.add_child(K.L(words, t.fb, 14, t.text2, HORIZONTAL_ALIGNMENT_CENTER, {"wrap": true}))
	var btns := K.HB(10)
	if on_new.is_valid():
		btns.add_child(K.tour(_chip(K.L("Map from a photo", t.fb, 15, t.bg.fill2), on_new, true), "new_map"))
	if on_sync.is_valid():
		btns.add_child(_chip(K.L("Get maps from your computer", t.fb, 15, t.text), _sync))
	if TableNet.is_dm_profile(ch):
		var imp := _chip(K.L("Import a map", t.fb, 15, t.text), _import_map)
		imp.name = "ImportMap"
		btns.add_child(imp)
	v.add_child(K.center(btns))
	var card := K.P(t.sheet, v, [24, 20, 24, 20])
	card.custom_minimum_size.x = 420 * K.S
	var c := CenterContainer.new()
	K.full(c)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.add_child(card)
	_empty_box = c
	c.ready.connect(_fit_empty)
	return c

var _renaming := ""  # the map file whose name is being typed in the Maps list

func _open_maps() -> void:
	_renaming = ""
	_maps_menu()

func _maps_menu() -> void:
	var ms := maps()
	var v := K.VB(6)
	v.add_child(K.L("Maps", t.fh, 19, t.text))
	var net0 = TableNet.running(get_tree())
	if net0 != null and ((net0.role == "guest" and net0.is_dm()) or net0.role == "host"):
		v.add_child(K.L("Another map opens only on this device, until you tap Show to the table.", t.fb, 12, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	for r in ms:
		var on: bool = r == current()
		var g: Dictionary = r.get("grid", {})
		var n: int = (r.get("tokens", []) as Array).size() if r.get("tokens") is Array else 0
		# Named: the name, its date under it (the user's pick A, mockups/shots/app/map-name-options.jpg).
		var named := str(r.get("name", "")).strip_edges() != ""
		var sub := "%s%d × %d squares of %d ft%s%s" % [(_when(r) + " · ") if named else "", int(g.get("across", 0)), int(g.get("down", 0)), MP.feet(r),
			(", %d token%s" % [n, "" if n == 1 else "s"]) if n else "", (" · " + str(r.label)) if str(r.get("label", "")) != "" else ""]
		var typing: bool = on and _renaming != "" and _renaming == MP.map_file(r)
		var row := K.HB(10, [K.expand(K.VB(0 if not typing else 4, [_name_box(r) if typing else K.L(_title(r), t.fb, 15, t.accent if on else t.text),
			K.L(sub, t.fb, 12, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})])),
			K.center_v(K.icon("check" if on and not typing else "none", t.accent, 16))])  # typing: the box's ✓ alone
		var p := K.P({"fill": Color(t.accent, 0.12 if on else 0.03), "radius": 10}, row, [10, 6, 10, 6])
		if not typing:
			K.on_tap(p, func():
				_close_pop()
				# The DM at someone else's table looks at their own maps privately, then "Show to the table".
				var net = TableNet.running(get_tree())
				# The host too (the user, 2026-12-07): looking at a map doesn't put it up.
				_peek = net != null and ((net.role == "guest" and net.is_dm() and not r.has("table")) or (net.role == "host" and MP.map_file(r) != net.shared_file))
				_which = MP.map_file(r)
				refresh()
				elsewhere_note())
		v.add_child(p)
		# The shown map's square size, changeable here (not on a table someone else hosts).
		if on and not _guest_map(r):
			v.add_child(feet_row(t, MP.feet(r), func(ft: int):
				if not (r.get("grid") is Dictionary):
					r["grid"] = {}
				r.grid["feet"] = ft
				_changed()))
		# Export this map (the DM's, into a file for another device: core/map_pack.gd; the user's pick A,
		# 2026-12-21, mockups/shots/app/map-export-options.jpg), beside Remove. A flow: on an upright
		# phone the three wrap rather than widen the list past the screen.
		var acts := K.flow()
		# Rename: any map that's yours (not the table's own on a guest's device), on its row.
		if on and not typing and not _guest_map(r):
			var rn := _chip(K.L("Rename" if named else "Name this map", t.fb, 13, t.accent), func():
				_renaming = MP.map_file(r)
				_remove_armed = ""
				_maps_menu())
			rn.name = "RenameMap"
			acts.add_child(rn)
		if on and TableNet.is_dm_profile(ch) and FileAccess.file_exists(str(r.get("map", ""))):
			var ex := _chip(K.L("Export this map", t.fb, 13, t.accent), _export_map.bind(r))
			ex.name = "ExportMap"
			acts.add_child(ex)
		# Remove a map from this list (two taps; not the one at the table now, nor the one a fight is on).
		# A fight saved on it goes with it (TableNet.forget_saved_fight).
		var netr = TableNet.running(get_tree())
		if on and not (netr != null and netr.role != "" and MP.map_file(r) in [netr.shared_file, netr.fight_on_map()]):
			var armed := _remove_armed == MP.map_file(r)
			var rm := _chip(K.L("Tap again to remove it" if armed else "Remove this map", t.fb, 13, t.danger if armed else t.text2), func():
				if _remove_armed != MP.map_file(r):
					_remove_armed = MP.map_file(r)
					_maps_menu()
					return
				_remove_armed = ""
				(ch.maps as Array).erase(r)
				TableNet.forget_saved_fight(MP.map_file(r), netr)
				_forget_map(r)
				_which = ""
				_close_pop()
				if on_save.is_valid():
					on_save.call()
				refresh())
			rm.name = "RemoveMap"
			acts.add_child(rm)
		if acts.get_child_count() > 0:
			v.add_child(acts)
		else:
			acts.free()
	if on_new.is_valid():
		var nw := K.P({"fill": Color(t.accent, 0.06), "radius": 10, "border": Color(t.accent, 0.35), "bw": 1.0},
			K.HB(10, [K.center_v(K.icon("hex", t.accent, 18)), K.L("Map from a photo", t.fb, 15, t.text)]), [10, 8, 10, 8])
		K.on_tap(nw, func():
			_close_pop()
			on_new.call())
		v.add_child(nw)
	if TableNet.is_dm_profile(ch):
		var imp := K.P({"fill": Color(t.accent, 0.06), "radius": 10, "border": Color(t.accent, 0.35), "bw": 1.0},
			K.HB(10, [K.center_v(K.icon("file", t.accent, 18)), K.L("Import a map", t.fb, 15, t.text)]), [10, 8, 10, 8])
		imp.name = "ImportMap"
		K.on_tap(imp, _import_map)
		v.add_child(imp)
	_pop(v, Vector2(12, 52))

# The name being typed, in the open map's row (Rename; the user's pick A, 2026-12-21,
# mockups/shots/app/map-name-options.jpg): Enter or ✓ keeps it, an empty box gives the date back.
func _name_box(r: Dictionary) -> Control:
	var field := K.field(LineEdit.new(), t, 15, 6)
	field.name = "MapName"
	field.text = str(r.get("name", ""))
	field.placeholder_text = _when(r)
	field.max_length = NAME_MAX
	field.select_all_on_focus = true
	var keep := func(): rename_map(r, field.text)
	field.text_submitted.connect(func(_x): keep.call())
	var ok := _chip(K.icon("check", t.bg.fill2, 14), keep, true)
	ok.name = "MapNameKeep"
	field.ready.connect(func(): field.grab_focus.call_deferred())
	return K.HB(6, [K.expand(field), K.center_v(ok)])

# A map's name kept (a check calls it straight): the list and the top bar show it.
func rename_map(r: Dictionary, text: String) -> void:
	var n := text.strip_edges().substr(0, NAME_MAX).strip_edges()
	_renaming = ""
	if n != str(r.get("name", "")):
		if n == "":
			r.erase("name")
		else:
			r["name"] = n
		MP.touch(r)
		if on_save.is_valid():
			on_save.call()
	_put_bar(_bar.get_index() if is_instance_valid(_bar) and _bar.get_parent() == self else -1)  # in its place, under the drawers
	_maps_menu()

# ---------- a map to another device, in a file (core/map_pack.gd) ----------
# Gabe preps on his PC and plays from the laptop (the user, 2026-12-21; their pick A of
# mockups/shots/app/map-export-options.jpg): Export this map and Import a map in the Maps list, through the
# device's own Save and Open windows. The DM's maps only.
func _file_window(save: bool, title: String, file := "", filter := "*.zip ; A map from Character Companion") -> FileDialog:
	var fd := FileDialog.new()
	fd.file_mode = FileDialog.FILE_MODE_SAVE_FILE if save else FileDialog.FILE_MODE_OPEN_FILE
	fd.access = FileDialog.ACCESS_FILESYSTEM
	fd.use_native_dialog = true
	fd.filters = PackedStringArray([filter])
	fd.title = title
	if file != "":
		fd.current_file = file
	add_child(fd)
	fd.canceled.connect(fd.queue_free)
	return fd

func _export_map(r: Dictionary) -> void:
	_close_pop()
	var fd := _file_window(true, "Export this map", MapPack.file_name(r))
	fd.file_selected.connect(func(path: String):
		fd.queue_free()
		export_to(r, path))
	fd.popup_centered_ratio(0.9)

# The file written at path (a check calls it straight, without the window).
func export_to(r: Dictionary, path: String) -> String:
	if not path.contains("://") and path.get_extension().to_lower() != "zip":
		path += ".zip"
	var err := MapPack.export_map(r, path)
	map_note(err if err != "" else "Saved %s. On the other device: Maps, then Import a map." % path.get_file(), Callable(), 10.0)
	return err

func _import_map() -> void:
	_close_pop()
	var fd := _file_window(false, "Import a map")
	fd.file_selected.connect(func(path: String):
		fd.queue_free()
		import_from(path))
	fd.popup_centered_ratio(0.9)

# A map's file read: in at once when it's new here, else the question (a check calls it straight).
func import_from(path: String) -> void:
	var pack := MapPack.read(path)
	if str(pack.error) != "":
		map_note(str(pack.error), Callable(), 10.0)
		return
	var here := MapPack.same(ch.maps, pack)
	if here.is_empty():
		_import_go(pack, "add")
	else:
		_import_ask(pack, here)

# "This map is already here": the two side by side, when each was changed and what's on it; Replace it
# with the file's, Keep both, Cancel (mockups/shots/app/map-export-import-question.jpg). Not Replace
# for the map at the table now: the players have it.
func _import_ask(pack: Dictionary, here: Dictionary) -> void:
	var v := K.VB(8)
	v.name = "ImportAsk"
	v.add_child(K.L("This map is already here", t.fh, 19, t.text))
	var what := ("%s, the map of %s" % [_title(pack.record), _when(pack.record)]) if _title(pack.record) != _when(pack.record) else "the map of " + _when(pack.record)
	v.add_child(K.L("The file has %s, and so does this device." % what, t.fb, 13, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	var nw := MapPack.newer(here, pack.record)
	var cols: BoxContainer = K.HB(8) if size.x / K.S >= 640 else K.VB(8)
	for side in [[here, "On this device", nw < 0], [pack.record, "In the file", nw > 0]]:
		var col := K.VB(4, [K.L(side[1], t.fb, 15, t.accent if side[2] else t.text),
			K.L("changed " + MapPack.changed(side[0]) + ("  (newer)" if side[2] else ""), t.fb, 12, t.accent if side[2] else t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})])
		# Named differently on the two devices: each card says its own.
		if _title(here) != _title(pack.record):
			col.add_child(K.L(("named " + _title(side[0])) if str(side[0].get("name", "")).strip_edges() != "" else "no name", t.fb, 13, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
		for line in MapPack.summary(side[0]):
			col.add_child(K.L(line, t.fb, 13, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
		var card := K.P({"fill": Color(t.accent, 0.12 if side[2] else 0.04), "radius": 10, "border": Color(t.accent, 0.6 if side[2] else 0.15), "bw": 1.0}, col, [10, 8, 10, 8])
		card.custom_minimum_size.x = 220 * K.S
		cols.add_child(K.expand(card))
	v.add_child(cols)
	var net = TableNet.running(get_tree())
	# Nor the map a fight is on now (it plays on the map's tokens).
	var at_table: bool = net != null and net.role != "" and MP.map_file(here) in [str(net.shared_file), net.fight_on_map()]
	var btns := K.HB(8)
	if not at_table:
		# The gold one: Replace only when the file's copy is the newer; else Keep both (Replace would lose
		# this device's later work).
		var rep := _chip(K.L("Replace it with the file's", t.fb, 14, t.bg.fill2 if nw > 0 else t.text), func():
			_close_pop()
			_import_go(pack, "replace"), nw > 0)
		rep.name = "ImportReplace"
		btns.add_child(rep)
	var both := _chip(K.L("Keep both", t.fb, 14, t.text if nw > 0 and not at_table else t.bg.fill2), func():
		_close_pop()
		_import_go(pack, "both"), not (nw > 0 and not at_table))
	both.name = "ImportBoth"
	btns.add_child(both)
	btns.add_child(_chip(K.L("Cancel", t.fb, 14, t.text2), _close_pop))
	v.add_child(btns)
	if at_table:
		var why := "A fight is on it now" if MP.map_file(here) == net.fight_on_map() else "It's on the table now"
		v.add_child(K.L(why + ", so it can't be replaced: keep both, or replace it after the game.", t.fb, 12, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	else:
		v.add_child(K.L("Replace: this device's copy goes (its tokens, fog and lists, and a fight saved on it). Keep both: the file's comes in beside it, as %s." % MapPack.LABEL, t.fb, 12, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	_pop(v, Vector2(12, 52))

func _import_go(pack: Dictionary, how: String) -> void:
	var got := MapPack.import_map(ch.maps, pack, how)
	if str(got.error) != "":
		map_note(str(got.error), Callable(), 10.0)
		return
	var r: Dictionary = got.record
	# Opened at once; at a table only on this device, as a map picked from the list is.
	var net = TableNet.running(get_tree())
	# Replaced: a fight saved on the old copy goes (its tokens are gone; the user, 2026-12-21).
	if how == "replace":
		TableNet.forget_saved_fight(MP.map_file(r), net)
	_peek = net != null and ((net.role == "guest" and net.is_dm()) or (net.role == "host" and MP.map_file(r) != net.shared_file))
	_which = MP.map_file(r)
	if on_save.is_valid():
		on_save.call()
	refresh()
	var bits := [MapPack.summary(r)[0].get_slice(", ", 1)]
	if not (got.added as Array).is_empty():
		bits.append("%d of your own monster%s" % [got.added.size(), "" if got.added.size() == 1 else "s"])
	var words := "Imported the map: " + ", ".join(bits) + "."
	if not (got.kept as Array).is_empty():
		words += " Kept this device's own %s." % ", ".join(got.kept)
	if str(got.get("monsters_note", "")) != "":
		words += " " + str(got.monsters_note)
	if not elsewhere_note(words + " "):
		map_note(words, Callable(), 10.0)

# "1 square = 5 ft, or [10] ft" (the user, 2026-12-06: 5, or a number they type, 10 to start).
# Used when a map is made (ui/map_photo.gd) and in the Maps list to change it later.
static func feet_row(t: Dictionary, feet: int, on_change: Callable) -> Control:
	var five := K.P({"fill": Color(t.accent, 0.12), "radius": 14, "border": Color(t.accent, 0.7), "bw": 1.0},
		K.L("5 ft", t.fb, 14, t.text, HORIZONTAL_ALIGNMENT_CENTER), [12, 5, 12, 5])
	var field := K.field(LineEdit.new(), t, 14, 8)
	field.text = "10" if feet == 5 else str(feet)
	field.custom_minimum_size.x = 52 * K.S
	field.alignment = HORIZONTAL_ALIGNMENT_CENTER
	field.max_length = 3
	field.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_NUMBER
	field.add_theme_font_override("font", t.fb)
	field.add_theme_font_size_override("font_size", int(14 * K.S))
	var other := K.P({"fill": Color(t.accent, 0.12), "radius": 14, "border": Color(t.accent, 0.7), "bw": 1.0},
		K.HB(4, [field, K.center_v(K.L("ft", t.fb, 14, t.text))]), [8, 2, 10, 2])
	var show := func(n: int):
		five.modulate.a = 1.0 if n == 5 else 0.45
		other.modulate.a = 1.0 if n != 5 else 0.45
	show.call(feet)
	K.on_tap(five, func():
		field.release_focus()
		show.call(5)
		on_change.call(5))
	var typed := func():
		var n := int(field.text) if field.text.is_valid_int() else 0
		if n >= 1 and n <= 500:
			show.call(n)
			on_change.call(n)
	field.focus_entered.connect(typed)
	field.text_changed.connect(func(_x): typed.call())
	field.text_submitted.connect(func(_x): field.release_focus())
	return K.HB(8, [K.center_v(K.L("1 square =", t.fb, 14, t.text2)), K.center_v(five), K.center_v(K.L("or", t.fb, 13, t.text2)), K.center_v(other), K.spacer()])

var _pop_node: Control

# tall: the most it grows to (logical px) when the screen has room; the DM's table menu asks more,
# so its rules sit above the fold on a laptop or tablet (seen 2026-12-11: capped at 420, they didn't).
# over: a menu of the DM's column's own (its Dock ▾) opens over the column, in a layer above the
# turn order, rather than being moved clear of it: the turn order sits over the map, in looks and
# presses, so a card of the map's there is hidden, and moved clear it opened under the whole list
# (the user's test, 2026-12-20: "when docked to the left, the menu shows up 'under' the dock").
func _pop(content: Control, at: Vector2, tall := 420.0, over := false) -> void:
	_close_pop()
	# Another card in its place: the Moves card and the Table menu aren't open now (their callers set
	# theirs again after this), or a redraw would bring them back (Antigravity, batch 7).
	_moves_open = false
	_table_open = false
	_view_open = false
	var dim := Control.new()
	K.full(dim)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	K.slim_scrollbar(sc, t)
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(content)
	sc.custom_minimum_size = Vector2(300, minf(tall, size.y / K.S - at.y - 20)) * K.S
	var card := K.P(t.sheet, sc, [12, 10, 12, 10])
	card.position = at * K.S
	# Clear of the turn order and the strip (they sit over the map): beside a list, below a bar.
	if is_inside_tree() and not over:
		var pad := Vector2(24, 20) * K.S
		var want := Rect2(global_position + card.position, sc.custom_minimum_size + pad)
		var moved: Rect2 = load("res://ui/turn_ui.gd").avoid(get_tree(), want)
		if moved != want:
			card.position = moved.position - global_position
			var room := size.y - card.position.y - 20 * K.S
			sc.custom_minimum_size.y = maxf(120 * K.S, minf(moved.size.y - pad.y, room - pad.y))
	sc.set_meta("full_h", sc.custom_minimum_size.y)  # as tall as it may be (_pop_refit)
	# Only a press outside the card closes it: presses inside come up here too (scrolling the
	# monster list on a phone closed it and moved the map, 2026-12-06).
	dim.gui_input.connect(func(ev):
		if ev is InputEventMouseButton and ev.pressed and not card.get_global_rect().has_point(ev.global_position):
			_close_pop())
	dim.add_child(card)
	if over and is_inside_tree():
		var layer := CanvasLayer.new()
		layer.layer = 2  # over the turn order and the banner, under the hit cards (60)
		add_child(layer)
		dim.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
		dim.position = global_position  # the layer's units are the window's: the map's own rect
		dim.size = size
		layer.add_child(dim)
		dim.tree_exited.connect(layer.queue_free)  # closed (_close_pop frees the dim): the layer goes too
	else:
		add_child(dim)
	_pop_node = dim
	load("res://ui/back_rule.gd").claim(dim, _close_pop)  # Back closes the card, not the app
	# No taller than what's in it (a short list left a tall empty card), measured once it's in.
	# Weak refs: when it's redrawn twice in a frame (a player let in), the first is gone by then
	# ("Lambda capture … was freed", found 2026-12-09).
	var wsc: WeakRef = weakref(sc)
	var wcontent: WeakRef = weakref(content)
	var wcard: WeakRef = weakref(card)
	var fit := func():
		var s2 = wsc.get_ref()
		var c2 = wcontent.get_ref()
		var k2 = wcard.get_ref()
		if s2 != null and c2 != null and k2 != null:
			s2.custom_minimum_size.y = minf(s2.custom_minimum_size.y, c2.get_combined_minimum_size().y + 4 * K.S)
			k2.size = Vector2(k2.size.x, 0)
	fit.call_deferred()

# What's in an open card changed (+ Token's tabs, its •••): as tall as it may be again, then no
# taller than what's in it (the review, 2026-12-14: opened on a short Encounters tab, Tokens was
# left in a 120 px slit).
func _pop_refit(content: Control) -> void:
	var sc = content.get_parent() if is_instance_valid(content) else null
	if not (sc is ScrollContainer) or not sc.has_meta("full_h"):
		return
	sc.custom_minimum_size.y = float(sc.get_meta("full_h"))
	var ws: WeakRef = weakref(sc)
	var wc: WeakRef = weakref(content)
	(func():
		var s2 = ws.get_ref()
		var c2 = wc.get_ref()
		if s2 == null or c2 == null:
			return
		s2.custom_minimum_size.y = minf(float(s2.get_meta("full_h")), c2.get_combined_minimum_size().y + 4 * K.S)
		var k2 = s2.get_parent()
		while k2 != null and not (k2 is PanelContainer):
			k2 = k2.get_parent()
		if k2 is Control:
			k2.size = Vector2(k2.size.x, 0)).call_deferred()

func _close_pop() -> void:
	if not _menu_mark.is_empty() and is_instance_valid(_canvas):
		_canvas.queue_redraw()  # the held square's mark goes with its menu
	if is_instance_valid(_picker) and _picker.get_parent() != null:
		_picker.get_parent().remove_child(_picker)  # kept for next time
	if is_instance_valid(_pop_node):
		_pop_node.queue_free()

func _sync() -> void:
	_status = "Asking your computer…"
	refresh()
	on_sync.call(func(sent: int, fetched: int, err: String):
		if not is_inside_tree():
			return
		if err != "":
			_status = err
		elif fetched == 0 and sent == 0:
			_status = "Up to date"
		else:
			_status = ("%d new" % fetched if fetched else "") + (", " if fetched and sent else "") + ("%d sent" % sent if sent else "")
		refresh()
		var tw := create_tween()
		tw.tween_interval(5.0)
		tw.tween_callback(func():
			_status = ""
			if is_inside_tree():
				refresh()))

# ---------- tokens ----------

# The first monsters with a picture (art/monsters/<key>.png, cut from the user's Gemini sheets in
# art-source/, 2026-12-06): SRD 5.1 creatures only. They come first in the + Token picker. Any other
# art/monsters/<key>.png shows too (docs/token-art lists the ones still to draw).
const MONSTERS := ["goblin", "hobgoblin", "bugbear", "kobold", "orc", "gnoll", "skeleton", "zombie", "ghoul", "bandit",
	"cultist", "guard", "wolf", "dire-wolf", "giant-rat", "giant-spider", "ogre", "troll", "owlbear", "wight",
	"ghost", "wraith", "vampire-spawn", "mummy", "gargoyle", "harpy", "medusa", "minotaur", "basilisk", "hell-hound",
	"imp", "quasit", "green-hag", "ettin", "hill-giant", "lizardfolk", "sahuagin", "wyvern", "young-green-dragon", "young-red-dragon"]
# The beasts a Circle of the Moon druid can become, by CR (the user's Gemini sheets
# art-source/moon-*.jpg, 2026-12-07; the list from the SRD 5.1). Wolf, Dire Wolf, Giant Rat and Giant
# Spider are in MONSTERS. Their stat blocks come with Wild Shape (TASKLIST).
const BEASTS := ["baboon", "badger", "bat", "cat", "crab", "deer", "eagle", "frog", "goat", "hawk", "hyena", "jackal",
	"lizard", "octopus", "owl", "rat", "raven", "scorpion", "spider", "vulture",
	"blood-hawk", "camel", "flying-snake", "giant-crab", "giant-weasel", "mastiff", "mule", "poisonous-snake", "pony",
	"axe-beak", "boar", "constrictor-snake", "draft-horse", "elk", "giant-badger", "giant-bat", "giant-centipede", "giant-frog",
	"giant-lizard", "giant-owl", "giant-poisonous-snake", "giant-wolf-spider", "panther", "pteranodon", "riding-horse",
	"ape", "black-bear", "crocodile", "giant-goat", "giant-sea-horse", "giant-wasp", "reef-shark", "warhorse",
	"brown-bear", "giant-eagle", "giant-hyena", "giant-octopus", "giant-toad", "giant-vulture", "lion", "tiger",
	"allosaurus", "giant-boar", "giant-constrictor-snake", "giant-elk", "hunter-shark", "plesiosaurus", "polar-bear", "rhinoceros", "saber-toothed-tiger",
	"ankylosaurus", "giant-scorpion", "killer-whale", "elephant", "giant-crocodile", "giant-shark", "triceratops", "mammoth",
	"air-elemental", "earth-elemental", "fire-elemental", "water-elemental"]

# The DM's switch in Add a token (on unless switched off): a monster placed or copied gets a name
# of its own, "Kenny (Bandit)", instead of "Bandit 5".
static func names_on() -> bool:
	return DmDock.pref("monster_names", "1") == "1"

static func set_names_on(on: bool) -> void:
	DmDock.set_pref("monster_names", "1" if on else "0")

# The monsters on this map without a name of their own ("Bandit 5" on a map saved before names came
# in, 2026-12-12; or placed while names were off). Only its kind, numbered or not: a name the DM
# typed ("Captain Vex") stays.
func unnamed_monsters() -> Array:
	return _tokens().filter(func(x):
		var kind := MonsterNames.kind_of(x)
		var nm := str(x.get("name", "")).strip_edges().to_lower()
		return _is_monster(x) and not x.has("of") and kind != "" and (nm == "" or nm == kind.to_lower() \
			or (nm.begins_with(kind.to_lower() + " ") and nm.substr(kind.length() + 1).is_valid_int())))

# Each monster without a name of its own "Kenny (Bandit)", as a new one would be (an old map, as it
# loads: _name_old_map); the fight's list follows the tokens' names. How many got one.
func name_all() -> int:
	var toks := _tokens()
	var named := 0
	for tk in unnamed_monsters():
		var nm := MonsterNames.pick(toks.map(func(x): return str(x.get("name", ""))), MonsterNames.kind_of(tk))
		if nm == "":
			break
		tk.name = nm
		named += 1
	if named:
		_changed()
		_show_token_bar()
		_canvas.queue_redraw()
	return named

static func monster_name(key: String) -> String:
	var n := str(Monsters.stats(key).get("name", ""))
	return n if n != "" else key.replace("-", " ").capitalize()

static func is_monster(key: String) -> bool:
	return key != "" and key not in ["plain"] and (key in MONSTERS or key in BEASTS or not Monsters.stats(key).is_empty())

static var _art_cache := {}

static func monster_pic(key: String) -> Texture2D:
	if not is_monster(key):
		return null
	if not _art_cache.has(key):
		var mine := Monsters.my_pic(key)
		# Any picture in art/monsters, so a new sheet's cuts show without a list to update; else a
		# near one stands in (_stand_in).
		var tex: Texture2D = mine
		for k in ([key, _stand_in(key)] if mine == null else []):
			var path := "res://art/monsters/%s.png" % k
			if tex == null and k != "" and ResourceLoader.exists(path):
				tex = load(path)
		_art_cache[key] = tex
	return _art_cache[key]

# Until a creature has its own picture, a near one stands in (2026-12-09): a lycanthrope's animal
# form, a swarm's one creature, the plain undead, and a dragon's other age of the same colour.
const STAND_IN := {"werewolf-wolf": "wolf", "wererat-rat": "giant-rat", "wereboar-boar": "boar", "weretiger-tiger": "tiger",
	"werebear-bear": "brown-bear", "vampire-bat": "bat", "giant-rat-diseased": "giant-rat", "swarm-of-bats": "bat",
	"swarm-of-rats": "rat", "swarm-of-ravens": "raven", "swarm-of-spiders": "spider", "swarm-of-poisonous-snakes": "poisonous-snake",
	"swarm-of-centipedes": "giant-centipede", "swarm-of-wasps": "giant-wasp", "ogre-zombie": "zombie", "minotaur-skeleton": "skeleton", "avatar-of-death": "wraith",
	# The 2024 rules' renamed creatures (SRD 5.2); its new ones have their own (sheet 12, docs/token-art).
	"animated-flying-sword": "flying-sword", "animated-rug-of-smothering": "rug-of-smothering", "azer-sentinel": "azer",
	"bugbear-warrior": "bugbear", "centaur-trooper": "centaur", "cultist-fanatic": "cult-fanatic", "giant-venomous-snake": "giant-poisonous-snake",
	"gnoll-warrior": "gnoll", "goblin-warrior": "goblin", "hobgoblin-warrior": "hobgoblin", "kobold-warrior": "kobold",
	"sahuagin-warrior": "sahuagin", "merfolk-skirmisher": "merfolk", "seahorse": "sea-horse",
	"shrieker-fungus": "shrieker", "piranha": "quipper", "swarm-of-piranhas": "swarm-of-quippers", "venomous-snake": "poisonous-snake",
	"swarm-of-venomous-snakes": "swarm-of-poisonous-snakes", "priest-acolyte": "acolyte", "warrior-veteran": "veteran", "tough": "thug",
	"half-dragon": "half-red-dragon-veteran", "succubus": "succubus-incubus", "incubus": "succubus-incubus"}

static func _stand_in(key: String) -> String:
	if STAND_IN.has(key):
		return STAND_IN[key]
	var m := RegEx.create_from_string("^(?:(?:young|adult|ancient)-([a-z]+)-dragon|([a-z]+)-dragon-wyrmling)$").search(key)
	if m == null:
		return ""
	var col := m.get_string(1) + m.get_string(2)
	for f in ["young-%s-dragon", "adult-%s-dragon", "ancient-%s-dragon", "%s-dragon-wyrmling"]:
		if f % col != key and ResourceLoader.exists("res://art/monsters/%s.png" % (f % col)):
			return f % col
	return ""

# + Token: your own token first; after that, a monster from the pictures or a plain token.
func _add_token() -> void:
	_place_at = null  # the bar's + Token: the middle of the view
	# Your own token first, once; the DM's profile has none (the user, 2026-12-07: + Token made one).
	if not TableNet.is_dm_profile(ch) and not _tokens().any(func(x): return x.get("me", false)):
		_place_token("")
		return
	await _open_picker()

# The + Token list. give_to: a plain token's id, to give it the stat block picked instead of
# adding a token (the user, 2026-12-08: "the DM should try to use from established tokens with
# stats preferred"); q: what the search starts with (its name).
func _open_picker(give_to := "", q := "") -> void:
	_give_to = give_to
	# Built once and kept (the user, 2026-12-07: it lagged on the tablet, rebuilding ~340
	# pictures every time). New monster files need an app restart, as the user expects.
	if not is_instance_valid(_picker):
		_picker = _build_picker()
	_picker.get_meta("mode").call(give_to != "", q)
	# As tall as the screen lets it (the gauntlet, 2026-12-15: 3 rows of pictures on the big tablet,
	# with room for many more); _pop keeps it on the screen.
	_pop(_picker, Vector2(12, 52), size.y / K.S)
	# Apply the filters now: it makes the list measure itself at once (the tablet, 2026-12-07:
	# 10 s before the list would scroll, until All was tapped).
	# What a chip tap does, a frame later: rebuild the chips and re-filter, which makes the
	# scroll area measure the list (applying alone changed nothing, so nothing was re-measured).
	await get_tree().process_frame
	if is_instance_valid(_picker) and _picker.is_inside_tree():
		_picker.get_meta("redo").call()
		_picker.get_meta("apply").call()
		_picker.update_minimum_size()
		var sc := _picker.get_parent()
		if sc is Container:
			sc.queue_sort()

var _picker: Control
var _give_to := ""  # the plain token the picker gives a stat block to ("": + Token adds one)

# A plain token's name as a search: "Owl 2" → "owl".
static func search_word(name: String) -> String:
	return RegEx.create_from_string("\\s*\\d+$").sub(name.strip_edges(), "").to_lower()

# The picker's choice for a plain token: its stat block (HP, AC, attacks, the DM's card) and its
# picture; its name, place and colour stay. Damage it already took stays taken.
func _give_stats(id: String, key: String, year := "") -> void:
	_give_to = ""
	var y := year if year in Edition.EDITIONS else Monsters.table_year()
	for tk in _tokens():
		if str(tk.get("id", "")) != id:
			continue
		var st := Monsters.stats(key, y)
		tk["art"] = key
		tk["ed"] = y
		if st.has("hp"):
			var lost := maxi(0, int(tk.hp_max) - int(tk.get("hp", tk.hp_max))) if int(tk.get("hp_max", 0)) > 1 else 0
			tk["hp_max"] = int(st.hp)
			tk["hp"] = maxi(0, int(st.hp) - lost)
	_changed()
	_show_token_bar()
	_canvas.queue_redraw()

# The map's monsters of the other year, offered for swapping (the user's idea and pick A,
# 2026-12-12: mockups/shots/app/monster-swap-options.jpg): what happens to each, then Swap or
# Keep. Asked once for the same monsters and year; then: after the answer (the picker again).
# Says whether it asked.
var _kept_swap := {}  # year → the monsters' ids last asked about

func _offer_swap(year: String, title: String, then := Callable()) -> bool:
	var list := Monsters.swap_list(_tokens(), year)
	var ids := ",".join(list.map(func(e): return str(e.tk.get("id", ""))))
	if list.is_empty() or str(_kept_swap.get(year, "")) == ids or not _runs_tokens(current()):
		return false
	_kept_swap[year] = ids
	var other := "2014" if year == "2024" else "2024"
	var can := list.filter(func(e): return e.to != "")
	var n := list.size()
	var v := K.VB(8, [K.L(title, t.fh, 19, t.accent),
		K.L("%s on the map %s %s's. %s" % ["1 monster" if n == 1 else "%d monsters" % n, "is" if n == 1 else "are", other,
			("Swap %s for %s's?" % ["it" if n == 1 else "them", year]) if can.size() else "None has a %s version." % year],
			t.fb, 14, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})])
	# One row per kind: "Goblin ×3 → Goblin Warrior", with what happens to its hit points.
	var groups := {}
	for e in list:
		var g := str(e.tk.art) + ">" + str(e.to)
		if not groups.has(g):
			groups[g] = []
		groups[g].append(e)
	for g in groups:
		var es: Array = groups[g]
		var e0: Dictionary = es[0]
		var was := monster_name(str(e0.tk.art))
		var count := " ×%d" % es.size() if es.size() > 1 else ""
		var line := ""
		var sub := ""
		if e0.to == "":
			line = "%s%s: no %s version" % [was, count, year]
			sub = "stays as it is"
		else:
			var now := str(Monsters.stats(str(e0.to), year).get("name", e0.to))
			line = "%s%s → %s" % [was, count, ("the %s %s" % [year, now]) if now == was else now]
			var probe: Dictionary = e0.tk.duplicate(true)
			Monsters.swap_token(probe, str(e0.to), year)
			if es.size() > 1:
				sub = "hit points: the same share each"
			elif e0.tk.has("hp") and probe.has("hp_max"):
				sub = "HP %d of %d → %d of %d" % [int(e0.tk.hp), int(e0.tk.get("hp_max", Monsters.of(e0.tk).get("hp", 0))), int(probe.hp), int(probe.hp_max)]
			else:
				sub = "HP %d" % int(Monsters.stats(str(e0.to), year).get("hp", 0))
		var pic := monster_pic(str(e0.tk.art))
		var face: Control = K.framed(pic, 34, "circle", t) if pic != null else K.portrait(was, 34, t, null, "")
		v.add_child(K.HB(10, [K.center_v(face), K.expand(K.VB(0, [K.L(line, t.fb, 14, t.text if e0.to != "" else t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}),
			K.L(sub, t.fb, 11, t.text2)]))]))
	var done := func():
		_close_pop()
		if then.is_valid():
			then.call()
	var buttons := K.HB(8)
	if can.size():
		var yes := K.P({"fill": t.accent, "radius": 12}, K.L("Swap %d" % can.size(), t.fb, 16, t.bg.fill2, HORIZONTAL_ALIGNMENT_CENTER), [18, 10, 18, 10])
		yes.name = "SwapYes"
		K.on_tap(yes, func(): _do_swap(can, list.size() - can.size(), year, then))
		buttons.add_child(yes)
	var no := K.P({"fill": Color(t.text, 0.06), "radius": 12}, K.L("Keep them as they are" if can.size() else "OK", t.fb, 16, t.text, HORIZONTAL_ALIGNMENT_CENTER), [16, 10, 16, 10])
	no.name = "SwapNo"
	K.on_tap(no, done)
	buttons.add_child(no)
	v.add_child(buttons)
	v.add_child(K.L("Names, places, conditions and turn order stay.", t.fb, 11, t.text2))
	_pop(v, Vector2(maxf(12, (size.x / K.S - 380) / 2), 52))
	return true

# Swaps them, then says what couldn't be done (the user: "let them know the issues").
func _do_swap(can: Array, left: int, year: String, then: Callable) -> void:
	var notes := []
	for e in can:
		var said := Monsters.swap_token(e.tk, str(e.to), year)
		if said != "":
			notes.append(said)
	if left:
		notes.append("%s kept as %s's: %s no %s version" % ["1 monster" if left == 1 else "%d monsters" % left, "2014" if year == "2024" else "2024", "it has" if left == 1 else "they have", year])
	_changed()
	_show_token_bar()
	_canvas.queue_redraw()
	_close_pop()
	if notes.is_empty():
		_layer_note("Swapped %d for %s's" % [can.size(), year])
		if then.is_valid():
			then.call()
		return
	var v := K.VB(8, [K.L("Swapped %d for %s's" % [can.size(), year], t.fh, 19, t.accent)])
	for x in notes:
		v.add_child(K.L("· " + x, t.fb, 14, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	var ok := K.P({"fill": Color(t.text, 0.06), "radius": 12}, K.L("OK", t.fb, 16, t.text, HORIZONTAL_ALIGNMENT_CENTER), [16, 10, 16, 10])
	ok.name = "SwapOk"
	K.on_tap(ok, func():
		_close_pop()
		if then.is_valid():
			then.call())
	v.add_child(ok)
	_pop(v, Vector2(maxf(12, (size.x / K.S - 380) / 2), 52))

# The table's rules moved to a year: the map's monsters of the other year are offered for
# swapping, once per map and year (its "rules_seen"). Not for "each sheet's own".
func _check_table_year() -> void:
	_name_old_map()
	var rec := current()
	var y := Monsters.set_year()
	if rec.is_empty() or y == "" or str(rec.get("rules_seen", "")) == y or not _runs_tokens(rec):
		return
	rec["rules_seen"] = y
	_offer_swap(y, "The table now plays %s" % y)

# A map saved before names came in (2026-12-12): its "Bandit 5"s get names once, as it loads (the UI
# audit #16, the user's pick B, 2026-12-20: the hold menu's "Name the monsters" went). Once per map
# ("named"), so a plain "Goblin" the DM types later stays; with the names switch off, not yet.
func _name_old_map() -> void:
	var rec := current()
	if rec.is_empty() or rec.get("named", false) or not names_on() or not TableNet.is_dm_profile(ch):
		return
	rec["named"] = true
	name_all()

# The kept picker isn't in the tree while closed: free it with the map view.
func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and is_instance_valid(_picker) and _picker.get_parent() == null:
		_picker.free()

func _build_picker() -> Control:
	var dm := TableNet.is_dm_profile(ch)
	var title := K.L("Add a token", t.fh, 19, t.text)
	# Tabs across the top (the user's pick A, 2026-12-13, mockups/shots/app/token-panel-options.jpg:
	# "let's go with A> Tabs across the top"): the DM's Tokens, the map's Encounters and (2026-12-31) the furniture's Pieces (loot and NPC
	# lists join them); a player's picker, and a plain token's stat block, keep their title. The
	# plain token and the names switch went into •••, so the pictures come sooner.
	var tabs := K.HB(0)
	tabs.name = "PickerTabs"
	var tabs_box := K.P(t.chip, tabs, [2, 2, 2, 2])
	var more := K.P({"fill": Color(t.text, 0.06), "radius": 10}, K.icon("dots", t.text, 18), [9, 7, 9, 7])
	more.name = "PickerMore"
	more.tooltip_text = "A plain token, and monsters' names"
	more.mouse_filter = Control.MOUSE_FILTER_STOP
	var v := K.VB(8, [K.HB(8, [K.center_v(title), K.center_v(tabs_box), K.expand(K.gap(0)), K.center_v(more)])])
	var extras := K.VB(8)
	extras.name = "PickerExtras"
	extras.visible = false
	v.add_child(extras)
	K.on_tap(more, func():
		extras.visible = not extras.visible
		_pop_refit(_picker))
	var plain := K.P({"fill": Color(t.accent, 0.06), "radius": 10, "border": Color(t.accent, 0.35), "bw": 1.0},
		K.L("A plain token (colour and initials)", t.fb, 14, t.text), [10, 8, 10, 8])
	K.on_tap(plain, func():
		_close_pop()
		_place_token("plain"))
	extras.add_child(plain)
	# The DM's switch: monsters get names of their own ("Kenny (Bandit)", core/monster_names.gd).
	var sw := K.drawn(Vector2(40, 22), func(c: Control):
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(t.accent, 0.8) if names_on() else Color(t.text2, 0.3)
		sb.set_corner_radius_all(int(11 * K.S))
		c.draw_style_box(sb, Rect2(Vector2.ZERO, c.size))
		c.draw_circle(Vector2(c.size.x - c.size.y / 2 if names_on() else c.size.y / 2, c.size.y / 2), c.size.y / 2 - 3 * K.S, Color.WHITE))
	var names_row := K.HB(10, [K.center_v(sw), K.expand(K.VB(0, [K.L("Give monsters names", t.fb, 14, t.text),
		K.L("\"Kenny (Bandit)\" instead of \"Bandit 5\"", t.fb, 11, t.text2)]))])
	names_row.name = "NamesSwitch"
	K.on_tap(names_row, func():
		set_names_on(not names_on())
		sw.queue_redraw())
	extras.add_child(names_row)
	extras.add_child(K.line(Color(t.text2, 0.25)))
	# Search: "gob" leaves the goblins (not focused at first, so a phone's keyboard stays down).
	var find := K.field(LineEdit.new(), t, 14, 8)
	find.placeholder_text = "Search"
	find.clear_button_enabled = true
	find.add_theme_font_override("font", t.fb)
	find.add_theme_font_size_override("font_size", int(14 * K.S))
	# The year switch by it (the user's idea and pick A, 2026-12-12: mockups/shots/app/
	# monster-year-picker-options.jpg): 2014 · 2024 · All, starting on the table's year.
	var years := K.HB(4)
	years.name = "YearSwitch"
	var search_row := K.HB(8, [K.expand(find), K.center_v(years)])
	v.add_child(search_row)
	# The user's pick A with D's headings (mockups/shots/app/picker-chips-options.png, 2026-12-07):
	# one row of chips, All · Monsters · NPCs · Beasts · CR ▾; every stat block, easiest first,
	# under CR headings while CR is Any.
	# kind: "" all, monster, npc, creature; cr: a PICK_CR index; year: "2014", "2024" or "all";
	# table: the table's year when the switch was last set by it.
	var f := {"kind": "", "cr": 0, "q": "", "give": false, "year": Monsters.table_year(), "table": Monsters.table_year(), "tab": "tokens"}
	# A flow, so "This map" doesn't widen the picker past an upright phone: the chips wrap.
	var chips := K.flow()
	chips.name = "KindChips"
	v.add_child(chips)
	var cr_row := K.HB(6)
	cr_row.name = "CrRow"
	cr_row.visible = false
	v.add_child(cr_row)
	# The map's roster (core/map_prep.gd; the user's idea as a DM, 2026-12-13, and my pick A of
	# mockups/shots/app/map-roster-options.jpg): "This map" first in the chips, opened first when
	# the map has a list, each creature with its HP and AC; the star on any picture adds it or
	# takes it off. The DM's alone.
	var map_grid := GridContainer.new()
	map_grid.name = "MapRoster"
	map_grid.columns = 4
	map_grid.add_theme_constant_override("h_separation", int(6 * K.S))
	map_grid.add_theme_constant_override("v_separation", int(6 * K.S))
	map_grid.visible = false
	# The whole map added up (ui/enc_whole.gd), on top of the encounters.
	var whole_box := K.VB()
	whole_box.name = "MapWhole"
	whole_box.visible = false
	v.add_child(whole_box)
	# The map's encounters above its creatures (ui/enc_place.gd): a tap opens one on the map (where
	# they wait, Bring them in); + Encounter makes one from the creatures below.
	var enc_row := K.flow()
	enc_row.name = "MapEncounters"
	enc_row.visible = false
	v.add_child(enc_row)
	var enc_hint := K.L("A group of this map's creatures waits in a room or a box until you bring them in. Tap one to see where it waits.", t.fb, 12, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})
	enc_hint.name = "EncHint"
	enc_hint.visible = false
	v.add_child(enc_hint)
	var fill_enc := func():
		for c in enc_row.get_children() + whole_box.get_children():
			c.get_parent().remove_child(c)
			c.queue_free()
		var EncWhole = load("res://ui/enc_whole.gd")
		var whole: Dictionary = load("res://core/enc_budget.gd").whole(current(), _tokens())
		var party: Dictionary = EncWhole.party(self)
		whole_box.visible = int(whole.all.n) > 0
		if whole_box.visible:
			whole_box.add_child(EncWhole.card(self, t, whole, party))
		for en in MapPrep.encounters(current()):
			var its: Dictionary = whole.rows.filter(func(r): return r.id == str(en.id))[0]
			var where := "no place yet"
			if en.in:
				where = "brought in"
			elif not MapPrep.room_of(current(), en).is_empty():
				where = "in a room"
			elif (en.box as Array).size() == 4:
				where = "in a box"
			# Brought in: those still up, however many were planned.
			var words := K.VB(0, [K.L(str(en.name) if en.in and int(its.sum.n) == 0 else "%s · %d" % [str(en.name), int(its.sum.n)], t.fb, 14, t.text), K.L(EncWhole.where(its, where), t.fb, 11, t.text2)])
			if int(its.sum.n) > 0:
				words.add_child(EncWhole.pill(t, its.sum, party))
			var chip := K.P({"fill": Color(t.accent, 0.08), "radius": 12, "border": Color(t.accent, 0.4 if en.in else 0.85), "bw": 1.5}, words, [12, 5, 12, 5])
			chip.name = "Enc"
			chip.set_meta("id", str(en.id))
			var id := str(en.id)
			K.on_tap(chip, func(): EncPlace.start(self, id))
			chip.mouse_filter = Control.MOUSE_FILTER_STOP
			enc_row.add_child(chip)
		var add := K.P({"fill": Color(0, 0, 0, 0), "radius": 12, "border": Color(t.text2, 0.5), "bw": 1.0},
			K.L("+ Encounter", t.fb, 14, t.accent, HORIZONTAL_ALIGNMENT_CENTER), [12, 9, 12, 9])
		add.name = "EncAdd"
		K.on_tap(add, func(): EncPlace.edit(self, ""))
		add.mouse_filter = Control.MOUSE_FILTER_STOP
		enc_row.add_child(add)
	var map_head := K.L("Tap one to put it on the map; its star takes it off this list.", t.fb, 12, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})
	map_head.name = "MapRosterHead"
	map_head.visible = false
	v.add_child(map_head)
	v.add_child(map_grid)
	var map_hint := K.L("No creatures for this map yet. Tap All, then the star on a picture to add it here.", t.fb, 13, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})
	map_hint.name = "MapRosterHint"
	map_hint.visible = false
	v.add_child(map_hint)
	# The furniture (ui/pieces_tab.gd): the DM's third tab.
	var pieces: Control = load("res://ui/pieces_tab.gd").make(self)
	pieces.visible = false
	v.add_child(pieces)
	# Each CR's heading and grid, made as a year's creatures come in: a year's pictures are made
	# the first time it's shown (all ~340 at once lagged on the tablet, 2026-12-07).
	var sections := {}  # cr → [heading, grid, cr]
	var built := {}  # year → true
	var both := {}  # keys the same in both years (the DM's own, pictures alone): one picture, every year
	var rank := func(cr: float) -> float: return 999.0 if cr < 0 else cr  # no stat block last
	var section := func(cr: float) -> GridContainer:
		if sections.has(cr):
			return sections[cr][1]
		var head := K.L("CR " + _cr_text(cr) if cr >= 0 else "No stat block", t.fh, 14, t.accent)
		var gr := GridContainer.new()
		gr.columns = 4
		gr.add_theme_constant_override("h_separation", int(6 * K.S))
		gr.add_theme_constant_override("v_separation", int(6 * K.S))
		v.add_child(head)
		v.add_child(gr)
		var next = null
		for c in sections:
			if rank.call(c) > rank.call(cr) and (next == null or rank.call(c) < rank.call(next)):
				next = c
		if next != null:
			v.move_child(head, sections[next][0].get_index())
			v.move_child(gr, head.get_index() + 1)
		sections[cr] = [head, gr, cr]
		return gr
	var add_year := func(y: String):
		if built.has(y):
			return
		built[y] = true
		for key in _picker_keys(y):
			var same: bool = Monsters.stats(key, "2014") == Monsters.stats(key, "2024")
			if same and both.has(key):
				continue
			if same:
				both[key] = true
			var gr: GridContainer = section.call(_cr_of(key, y))
			_fill_picker(gr, [key], "" if same else y)
			# The same creature's other year beside it (All: the 2014 and 2024 Ogre side by side).
			var cell: Control = gr.get_child(gr.get_child_count() - 1)
			for c in gr.get_children():
				if c != cell and c.get_meta("key") == key:
					gr.move_child(cell, c.get_index() + 1)
					break
	var apply_now := func():
		var encs: bool = f.tab == "encounters" and dm and not f.give
		var bits: bool = f.tab == "pieces" and dm and not f.give
		pieces.visible = bits
		more.visible = not f.give and not bits  # a plain token and the monsters' names: not about these
		extras.visible = extras.visible and not bits
		if bits:
			pieces.custom_minimum_size.x = v.custom_minimum_size.x
			pieces.fill()
		enc_row.visible = encs
		whole_box.visible = false  # fill_enc shows it when there's something to add up
		enc_hint.visible = encs
		search_row.visible = not encs and not bits
		chips.visible = not encs and not bits
		if encs or bits:
			cr_row.visible = false
			if encs:
				fill_enc.call()
			for c in [map_grid, map_hint, map_head]:
				c.visible = false
			for sec in sections.values():
				sec[0].visible = false
				sec[1].visible = false
			return
		var on_map: bool = f.kind == "map"
		map_grid.visible = on_map
		map_hint.visible = false
		map_head.visible = false
		if on_map:
			for c in map_grid.get_children():
				map_grid.remove_child(c)
				c.queue_free()
			var list := MapPrep.roster(current()).filter(func(e): return not f.give or _cr_of(e.key, e.ed) >= 0)
			var twice := {}  # a creature on the list in both years: each shows its year
			for e in list:
				_fill_picker(map_grid, [e.key], e.ed, true)
				twice[e.key] = twice.has(e.key)
			# Its search and CR chip, as on All (Antigravity's review, 2026-12-13); not its year
			# switch: the DM picked each one's year when starring it.
			var lo_hi: Array = PICK_CR[int(f.cr)][1]
			for c in map_grid.get_children():
				var cr := _cr_of(str(c.get_meta("key")), str(c.get_meta("year")))
				c.visible = (str(f.q) == "" or str(c.get_meta("name")).contains(str(f.q))) and (int(f.cr) == 0 or (cr >= lo_hi[0] and cr <= lo_hi[1]))
				var tg: Control = c.get_meta("tag")
				tg.visible = str(c.get_meta("year")) != "" and twice.get(c.get_meta("key"), false)
				var bd: Control = tg.get_meta("badge")
				bd.visible = bd.get_meta("cr") or tg.visible
			map_hint.visible = list.is_empty()
			map_head.visible = not list.is_empty() and not f.give
			for sec in sections.values():
				sec[0].visible = false
				sec[1].visible = false
			return
		if f.year == "all":
			add_year.call("2014")
			add_year.call("2024")
		else:
			add_year.call(f.year)
		var q := str(f.q)
		var lo_hi: Array = PICK_CR[int(f.cr)][1]
		for sec in sections.values():
			var any := false
			var cr_ok: bool = (int(f.cr) == 0 or (sec[2] >= lo_hi[0] and sec[2] <= lo_hi[1])) and (sec[2] >= 0 or not f.give)
			for c in sec[1].get_children():
				var cy := str(c.get_meta("year"))
				c.visible = cr_ok and (q == "" or str(c.get_meta("name")).contains(q)) and (f.kind == "" or c.get_meta("group") == f.kind) \
					and (f.year == "all" or cy == "" or cy == f.year)
				var tg: Control = c.get_meta("tag")
				tg.visible = f.year == "all" and cy != ""
				var bd: Control = tg.get_meta("badge")
				bd.visible = bd.get_meta("cr") or tg.visible
				any = any or c.visible
			sec[0].visible = any and int(f.cr) == 0
			sec[1].visible = any
	# Each change measures the card again (the gauntlet, 2026-12-15: opened on This map's short list,
	# then All, the big tablet showed 3 rows of pictures in a card that stayed that short).
	var apply := func():
		apply_now.call()
		if v.is_inside_tree():
			_pop_refit(v)
	var redo_chips := func(self_ref: Callable):
		for c in tabs.get_children():
			tabs.remove_child(c)  # now, so the new ones keep their names (Tab_tokens), and none is there twice for a frame (it widened the card for good)
			c.queue_free()
		var n_enc := MapPrep.encounters(current()).size()
		for tb in [["tokens", "Tokens"], ["encounters", "Encounters %d" % n_enc if n_enc else "Encounters"], ["pieces", "Pieces"]]:
			var on: bool = f.tab == tb[0]
			var c := K.P({"fill": Color(t.accent, 0.18) if on else Color(0, 0, 0, 0), "radius": 10}, K.L(tb[1], t.fb, 14, t.accent if on else t.text2), [12, 5, 12, 5])
			c.name = "Tab_" + str(tb[0])
			c.mouse_filter = Control.MOUSE_FILTER_STOP
			K.on_tap(c, func():
				# The same width on either tab (the gauntlet, 2026-12-15: it jumped between them).
				v.custom_minimum_size.x = maxf(v.custom_minimum_size.x, v.size.x)
				f.tab = tb[0]
				self_ref.call(self_ref)
				apply.call()
				# Measured once the new chips are in their rows (as CR's row below): sooner, it was a line too tall.
				await get_tree().process_frame
				_pop_refit(_picker))
			tabs.add_child(c)
		for c in chips.get_children():
			chips.remove_child(c)
			c.queue_free()
		var kinds := [["All", ""], ["Monsters", "monster"], ["NPCs", "npc"], ["Beasts", "creature"]]
		if dm:
			var n := MapPrep.roster(current()).size()
			kinds.push_front(["This map %d" % n if n else "This map", "map"])
		for k in kinds:
			var on: bool = f.kind == k[1]
			chips.add_child(_pick_chip(k[0], on, func():
				f.kind = k[1]
				self_ref.call(self_ref)
				apply.call()))
		# CR opens a row of ranges inside the picker (a PopupMenu couldn't be tapped on the
		# tablet, 2026-12-07).
		var flip := func():
			cr_row.visible = not cr_row.visible
			# The card grows (or shrinks) with the row (Antigravity's review, 2026-12-16), measured
			# once the row is laid out.
			await get_tree().process_frame
			_pop_refit(v)
		chips.add_child(_pick_chip("CR", int(f.cr) != 0, flip, true))
		for c in cr_row.get_children():
			cr_row.remove_child(c)
			c.queue_free()
		for i in PICK_CR.size():
			cr_row.add_child(_pick_chip(PICK_CR[i][0], i == int(f.cr), func():
				f.cr = i
				cr_row.visible = false
				self_ref.call(self_ref)
				apply.call()))
		for c in years.get_children():
			years.remove_child(c)
			c.queue_free()
		for y in ["2014", "2024", "all"]:
			years.add_child(_pick_chip("All" if y == "all" else y, f.year == y, func():
				f.year = y
				v.set_meta("year", y)
				self_ref.call(self_ref)
				apply.call()
				# A year: the map's monsters of the other one may be swapped (the user, 2026-12-12).
				if y != "all":
					var give := _give_to
					var q0 := find.text
					_offer_swap(y, "Monsters: %s" % y, func(): _open_picker(give, q0))))
	redo_chips.call(redo_chips)
	find.text_changed.connect(func(q: String):
		f.q = q.strip_edges().to_lower()
		apply.call())
	v.set_meta("apply", apply)
	v.set_meta("redo", func(): redo_chips.call(redo_chips))
	# Adding a token, or a stat block for a plain one (only those with stats, its name searched).
	v.set_meta("mode", func(give: bool, q: String):
		title.text = "Its stat block" if give else "Add a token"
		title.visible = give or not dm
		tabs_box.visible = dm and not give
		more.visible = not give
		extras.visible = false
		# As wide as an upright phone lets it (2026-12-29: it ran off the right edge there).
		v.custom_minimum_size.x = minf(392.0, size.x / K.S - 48.0) * K.S
		f.give = give
		if give:
			f.tab = "tokens"
		# The map's list first when it has one; a plain token's name searches everything.
		var has_list := dm and not MapPrep.roster(current()).is_empty()
		var qn := q.strip_edges().to_lower()  # as the Search box's own (a search kept from All: "Goblin")
		if has_list and not give and qn == "":
			f.kind = "map"
		elif f.kind == "map" and (not has_list or (give and qn != "")):
			f.kind = ""
		# The table's year changed since the switch was set: it starts there again.
		if f.table != Monsters.table_year():
			f.table = Monsters.table_year()
			f.year = f.table
		v.set_meta("year", f.year)
		if give or find.text != "":
			find.text = q
			f.q = qn
		apply.call())
	return v

# CR ranges for the picker's CR chip: [label, [low, high]].
const PICK_CR := [["Any", [-1.0, 99.0]], ["0 – ½", [0.0, 0.5]], ["1 – 4", [1.0, 4.0]], ["5 – 10", [5.0, 10.0]], ["11 +", [11.0, 99.0]]]

# Table view's tokens once the hidden 3D figures are found (core/figures.gd): three to pick from, and
# for the figures which look, and a way to put models in.
func _figures_rows(v3, again: Callable) -> Control:
	var chips := func(opts: Array, lit, nm: String, fn: Callable) -> Control:
		var out := []
		for o in opts:
			var c := _pick_chip(o[1], o[0] == lit, func():
				fn.call(o[0])
				again.call())
			c.name = "%s_%s" % [nm, o[0]]
			c.mouse_filter = Control.MOUSE_FILTER_STOP
			out.append(c)
		return K.HB(6, out)
	var words := func(text: String) -> Label:
		return K.L(text, t.fb, 11, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})
	var kids := [K.L("Tokens", t.fb, 14, t.text),
		chips.call([["standees", "Standees"], ["pucks", "Pucks"], ["figures", "Figures"]], v3.token_style, "TokenStyle", v3.set_tokens_mode)]
	if v3.token_style != "figures":
		kids.append(words.call("upright paper miniatures, round discs, or your own 3D models"))
		return K.VB(4, kids)
	var Figures := load("res://core/figures.gd")
	var bad := []
	var figs: Array = Figures.all(bad)
	bad = v3.figures_failed(figs, bad)
	var n: int = figs.size()
	kids.append(chips.call(Figures.LOOKS.keys().map(func(k): return [k, Figures.LOOKS[k]]), v3.figures_look(), "FigureLook", v3.set_figures_look))
	var add := _pick_chip("Add models", n == 0, func(): _add_figures(again))
	add.name = "AddFigures"
	add.mouse_filter = Control.MOUSE_FILTER_STOP
	var say := "No models yet. A .glb file named like the token stands in for it: goblin.glb for every goblin." if n == 0 else \
		"%d model%s on this device. One named like the token stands in for it; the rest stay standees." % [n, "" if n == 1 else "s"]
	kids.append(K.HB(10, [K.expand(words.call(say)), K.center_v(add)]))
	if _figures_said != "":  # what came of "Add models": here, as the panel covers a note on the map
		var came := K.L(_figures_said, t.fb, 12, t.accent, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})
		came.name = "FiguresSaid"
		kids.append(came)
		_figures_said = ""
	if bad.size():
		var not_open: Label = words.call("Couldn't be opened: %s." % ", ".join(bad.slice(0, 6) + (["and %d more" % (bad.size() - 6)] if bad.size() > 6 else [])))
		not_open.name = "FiguresFailed"
		kids.append(not_open)
	return K.VB(4, kids)

# Copies the models picked into the figures' folder. (Android hides files another app put there, so this
# is the way in that always works.)
func _add_figures(again: Callable) -> void:
	var fd := _file_window(false, "Add 3D models", "", "*.glb ; 3D models")
	fd.file_mode = FileDialog.FILE_MODE_OPEN_FILES
	if OS.has_feature("mobile"):
		fd.filters = PackedStringArray()  # Android has no kind for .glb, and would grey them all out
	fd.files_selected.connect(func(paths: PackedStringArray):
		fd.queue_free()
		add_figures(paths)
		again.call())
	fd.popup_centered_ratio(0.9)

# The models taken in (a check calls it straight, without the window).
var _figures_said := ""
func add_figures(paths: PackedStringArray) -> void:
	_figures_said = load("res://core/figures.gd").take_in(paths)
	if not is_instance_valid(_pop_node):  # Table view was closed meanwhile
		map_note(_figures_said, Callable(), 10.0)
		_figures_said = ""
	if is_instance_valid(_view3d):
		_view3d.set_tokens_mode("figures")  # looks in the folder again

# Two words, the one that's on in a gold pill (a slide switch): a tap swaps them.
func _slide_chip(a: String, b: String, on_b: bool, fn: Callable) -> Control:
	var seg := func(text: String, lit: bool) -> Control:
		return K.P({"fill": t.accent if lit else Color(0, 0, 0, 0), "radius": 12}, K.L(text, t.fb, 13, t.bg.fill2 if lit else t.text2), [9, 2, 9, 2])
	var p := K.P({"fill": Color(t.bg.fill2, 0.92), "radius": 16, "border": Color(t.accent, 0.5), "bw": 1.0},
		K.HB(2, [seg.call(a, not on_b), seg.call(b, on_b)]), [4, 4, 4, 4])
	K.on_tap(p, fn)
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	return p

func _pick_chip(text: String, on: bool, fn: Callable, arrow := false) -> Control:
	var kids: Array = [K.L(text, t.fb, 13, t.bg.fill2 if on else t.text)]
	if arrow:
		kids.append(K.center_v(K.icon("chevron_down", t.bg.fill2 if on else t.accent, 10)))
	var p := K.P({"fill": t.accent if on else Color(t.accent, 0.06), "radius": 14, "border": t.accent, "bw": 1.5}, K.HB(4, kids), [10, 5, 10, 5])
	K.on_tap(p, fn)
	return p

# Every creature the picker offers: the pictures first (the classic monsters, beasts), then every
# SRD stat block and the player's own; each once.
func _picker_keys(year := "") -> Array:
	var out := []
	for k in Monsters.keys(MONSTERS, year) + Monsters.in_year(BEASTS, year) + Monsters.all(year).keys():
		if not (k in out):
			out.append(k)
	return out

# A creature's CR (-1: no stat block, e.g. a picture with no SRD numbers).
static func _cr_of(key: String, year := "") -> float:
	var st := Monsters.stats(key, year)
	return float(st.cr) if st.has("cr") and st.cr != null else -1.0

static func _cr_text(cr: float) -> String:
	if cr < 0:
		return "?"
	for x in [[0.125, "1/8"], [0.25, "1/4"], [0.5, "1/2"]]:
		if is_equal_approx(cr, x[0]):
			return x[1]
	return str(int(cr))

# The picker's kind for a creature: its stat block's group, a beast picture's "creature".
static func _group_of(key: String, year := "") -> String:
	var g := str(Monsters.stats(key, year).get("group", ""))
	if g != "":
		return g
	return "creature" if key in BEASTS else "monster"

# year: the stat blocks' year ("" one picture for both: the DM's own, a picture alone).
func _fill_picker(gr: GridContainer, keys: Array, year := "", on_map := false) -> void:
	for key in keys:
		var pic := Control.new()
		pic.custom_minimum_size = Vector2(52, 52) * K.S
		pic.mouse_filter = Control.MOUSE_FILTER_PASS  # a tap on the picture adds it too, not only its name (2026-12-09)
		pic.add_child(K.framed(monster_pic(key), 52, "circle", t) if monster_pic(key) != null else K.portrait(monster_name(key), 52, t, null, ""))
		# Its CR, top right; with All on, the year in the same badge, its half gold for 2024 and grey
		# for 2014 (the user's pick B, 2026-12-12: mockups/shots/app/year-badge-options.jpg).
		var cr := _cr_of(key, year)
		var new_rules := year == "2024"
		# 2024 solid gold, so 24 and 14 differ by more than the text's colour on a phone.
		var tag := K.P({"fill": t.accent if new_rules else Color(t.text2, 0.25), "radius": 8}, K.L(year.substr(2), t.fb, 10, t.bg.fill2 if new_rules else t.text), [4, 0, 4, 0])
		tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tag.visible = false
		var parts := K.HB(0, ([K.P({}, K.L(_cr_text(cr), t.fb, 10, t.accent), [4, 0, 3, 0])] if cr >= 0 else []) + [tag])
		var badge := K.P({"fill": Color(t.chip.fill, 0.95), "radius": 8, "border": Color(t.accent, 0.5), "bw": 1.0}, parts, [0, 0, 0, 0])
		badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		badge.visible = cr >= 0  # no CR: shown only with its year (apply, below)
		badge.set_meta("cr", cr >= 0)
		tag.set_meta("badge", badge)
		var corner := HBoxContainer.new()  # its right edge stays put as the year comes and goes
		corner.alignment = BoxContainer.ALIGNMENT_END
		corner.position = Vector2(-4, -4) * K.S
		corner.size = Vector2(62, 0) * K.S
		corner.mouse_filter = Control.MOUSE_FILTER_IGNORE
		corner.add_child(badge)
		pic.add_child(corner)
		if TableNet.is_dm_profile(ch):
			pic.add_child(_roster_star(key, year))
		var cell := K.VB(2, [K.center(pic), K.L(monster_name(key), t.fb, 11, t.text2, HORIZONTAL_ALIGNMENT_CENTER, {"wrap": true})])
		if on_map:
			var st := Monsters.stats(key, year)
			if st.has("hp"):
				cell.add_child(K.L("HP %d · AC %d" % [int(st.hp), int(st.get("ac", 0))], t.fb, 10, t.text2, HORIZONTAL_ALIGNMENT_CENTER))
		cell.custom_minimum_size.x = 64 * K.S
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		K.on_tap(cell, func():
			# One picture for both years: the switch's year (All: the table's).
			var y: String = year if year != "" else str(_picker.get_meta("year", "")) if is_instance_valid(_picker) else ""
			_close_pop()
			if _give_to != "":
				_give_stats(_give_to, key, y)
			else:
				_place_token(key, y))
		cell.set_meta("name", monster_name(key).to_lower())
		cell.set_meta("group", _group_of(key, year))
		cell.set_meta("key", key)
		cell.set_meta("year", year)
		cell.set_meta("tag", tag)
		gr.add_child(cell)

# The star on a picture in + Token: gold when the creature is on this map's roster; a tap adds it or
# takes it off (core/map_prep.gd), saved with the map.
func _roster_star(key: String, year: String) -> Control:
	var star := K.drawn(Vector2(24, 24), func(c: Control):
		var on := MapPrep.in_roster(current(), key, year)
		var mid := c.size / 2
		c.draw_circle(mid, c.size.x / 2, Color(t.chip.fill, 0.92))
		var pts := PackedVector2Array()
		for i in 10:
			var a := -PI / 2 + i * PI / 5
			pts.append(mid + Vector2(cos(a), sin(a)) * c.size.x * (0.4 if i % 2 == 0 else 0.17))
		if on:
			c.draw_colored_polygon(pts, t.accent)
		else:
			pts.append(pts[0])
			c.draw_polyline(pts, t.text2, 1.4 * K.S, true))
	star.size = star.custom_minimum_size
	star.position = Vector2(-8, -6) * K.S
	star.name = "RosterStar"
	star.add_to_group("roster_stars")
	K.on_tap(star, func(): _roster_flip(key, year))
	star.mouse_filter = Control.MOUSE_FILTER_STOP  # its tap isn't the picture's (which places a token)
	return star

func _roster_flip(key: String, year: String) -> void:
	var on := MapPrep.flip(current(), key, year)
	MP.touch(current())
	if on_save.is_valid():
		on_save.call()
	mark_3d_dirty()
	get_tree().call_group("roster_stars", "queue_redraw")
	_layer_note(("%s: on this map's list" if on else "%s: off this map's list") % monster_name(key))
	if is_instance_valid(_picker):
		_picker.get_meta("redo").call()
		_picker.get_meta("apply").call()

# kind: "" your own token, "plain" a coloured one, else a monster's key.
# year: a monster's stat block year ("" or "all": the table's).
# extra: fields of its own (an NPC's name and id: ui/npc_page.gd).
func _place_token(kind: String, year := "", extra := {}) -> void:
	var toks := _tokens()
	var sq := _square_at(size / 2) if _place_at == null else Vector2i(_place_at)
	_place_at = null
	# The next free square from the middle of the view (or the one held: Insert here).
	var taken := {}
	for x in toks:
		taken[Vector2i(int(x.c), int(x.r))] = true
	while taken.has(sq):
		sq.x += 1
	var tk := _token_for(kind, year, sq, toks)
	tk.merge(extra, true)
	toks.append(tk)
	_sel = toks.size() - 1
	_changed()
	_show_token_bar()
	_canvas.queue_redraw()

# A monster's token on a square, named as + Token names one, for an encounter brought in
# (ui/enc_place.gd); the caller saves the map once they're all down.
func add_monster(kind: String, year: String, sq: Vector2i) -> Dictionary:
	var toks := _tokens()
	var tk := _token_for(kind, year, sq, toks)
	toks.append(tk)
	_canvas.queue_redraw()
	return tk

# A new token: "" is yours, "plain" a colour and initials, else a monster's key.
func _token_for(kind: String, year: String, sq: Vector2i, toks: Array) -> Dictionary:
	var mine := kind != ""
	var name := str(U.dg(ch, "identity").get("name", "Me")) if not mine else "Token %d" % (toks.size() + (0 if mine else 1))
	if is_monster(kind):
		# A name of its own, "Kenny (Bandit)" (core/monster_names.gd); with the DM's switch off, or
		# every name taken: Goblin, Goblin 2, Goblin 3, so the DM can tell them apart.
		var base := monster_name(kind)
		name = MonsterNames.pick(toks.map(func(x): return str(x.get("name", ""))), base) if names_on() else ""
		if name == "":
			name = base
			var n := 1
			while toks.any(func(x): return str(x.get("name", "")) == name):
				n += 1
				name = "%s %d" % [base, n]
	var tk := {"name": name, "color": COLORS[toks.size() % COLORS.size()], "c": sq.x, "r": sq.y, "id": TableNet.new_id()}
	if is_monster(kind):
		tk["art"] = kind
		tk["ed"] = year if year in Edition.EDITIONS else Monsters.table_year()  # its stat block's year stays with it (core/monsters.gd of)
	if not mine:
		tk["me"] = true
	return tk

func _swatches(tk: Dictionary) -> Control:
	var swatches := K.HB(4)
	if not tk.get("me", false):
		for col in COLORS:
			var on: bool = col == str(tk.get("color", ""))
			var sw := K.drawn(Vector2(22, 22), func(c: Control):
				c.draw_circle(c.size / 2, c.size.x * 0.4, Color(col))
				if on:
					c.draw_arc(c.size / 2, c.size.x * 0.48, 0, TAU, 24, t.accent, 2 * K.S, true))
			K.on_tap(sw, func():
				tk.color = col
				_look_done()
				_changed()
				_show_token_bar()
				_canvas.queue_redraw())
			swatches.add_child(sw)
	return swatches

func _frames(tk: Dictionary) -> Control:
	var flab := K.L("Frame", t.fn, 12, t.text2)
	flab.custom_minimum_size.x = 48 * K.S  # as wide as "Colour" above it in Look ▾ (they line up)
	var frames := K.HB(6, [K.center_v(flab)])
	for fr in K.FRAMES:
		var on: bool = fr == _token_frame(tk)
		var b := K.drawn(Vector2(30, 30), func(c: Control):
			var pts := K.frame_points(fr, c.size / 2, c.size.x * 0.36)
			c.draw_colored_polygon(pts, Color(str(tk.get("color", COLORS[0]))))
			if on:
				var ring := pts.duplicate()
				ring.append(pts[0])
				c.draw_polyline(ring, t.accent, 2.5 * K.S, true))
		b.tooltip_text = K.FRAME_NAMES[fr]
		K.on_tap(b, func():
			tk["frame"] = fr
			_look_done()
			_changed()
			_show_token_bar()
			_canvas.queue_redraw())
		frames.add_child(b)
	return frames

# In a fight with the turn order as a list beside the map (a tablet, a computer), a card is a look
# the DM asks for: its row's Card chip opens it (ui/turn_ui.gd _card_chip), not a tap on its row or
# its token, which only picks it (the user's test, 2026-12-20: "the dm tools rail, tracker, then the
# card is over 50% of the screen ... make it a button at the right end of the tracker for that char,
# it's a reference"). card_for: the token whose card was asked for; "" none.
var card_for := ""

func card_by_button() -> bool:
	if phone or not is_inside_tree():
		return false
	var net = TableNet.running(get_tree())
	if net == null or not net.in_fight() or not _runs_tokens(current()):
		return false
	for tu in get_tree().get_nodes_in_group("cc_turn_ui"):
		if tu._map == self and tu.list_mode():
			return true
	return false

# Token i's card, asked for (its row's Card chip; -1 closes it).
func open_card(i: int) -> void:
	_sel = i
	card_for = str(_tokens()[i].get("id", "")) if i >= 0 and i < _tokens().size() else ""
	_show_token_bar()
	_canvas.queue_redraw()

# Whether the picked token's card shows: always, but by its Card chip in a fight (card_by_button).
func _card_wanted() -> bool:
	if _sel < 0 or _sel >= _tokens().size():
		return false
	if Bodies.cleared(_tokens()[_sel]):
		return true  # a loot bag: its card comes at once
	return not card_by_button() or (card_for != "" and str(_tokens()[_sel].get("id", "")) == card_for)

var bag_full := ""  # the dead enemy whose whole card was asked for (ui/bag_card.gd)

func _show_token_bar() -> void:
	_sync_turn()
	if _sel >= 0 and _unseen(_sel) and not _dm_here():
		_sel = -1  # out of this player's sight since (the DM hid it): its card goes too
	if is_inside_tree():
		# The turn order follows: the column's split, a phone's bar while a card is open.
		get_tree().call_group("cc_turn_ui", "mark_dirty")
	# The same token's card built again (a roll, a hit point): it stays scrolled where it was.
	var tid := str(_tokens()[_sel].get("id", "")) if _sel >= 0 and _sel < _tokens().size() else ""
	var keep := 0
	var was_new := false
	if tid != "" and tid == _card_tok:
		if _card_want.has("keep"):  # built again before the last build's scroll was put back
			keep = int(_card_want.keep)
			was_new = _card_want.get("new", false)
		elif is_instance_valid(_card_scroll) and _card_scroll.is_inside_tree():
			keep = _card_scroll.scroll_vertical
	_card_tok = tid
	_card_want = {}
	if is_instance_valid(_token_bar):
		_token_bar.queue_free()
	_token_bar = Control.new()
	add_child(_token_bar)
	if _sel < 0 or _sel >= _tokens().size():
		bag_full = ""
		return
	var tk: Dictionary = _tokens()[_sel]
	if not _runs_tokens(current()):
		# The DM names and colours the table's tokens; a player taps someone else's to attack it.
		if _body(_sel) == "bag":
			_place_card(K.HB(8, [K.center_v(K.glyph("bag", BAG_GOLD, 20)), K.expand(K.center_v(K.L("%s's loot: the DM shares it out." % MonsterNames.short(str(tk.get("name", ""))), t.fb, 14, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})))]))
			return
		if _took_pick(_sel):
			return
		var chip := _attack_chip(tk)
		if chip != null:
			_place_card(K.HB(10, [K.center_v(K.L(str(tk.get("name", "")), t.fb, 15, t.text)), chip]))
		return
	# A dead enemy that's a loot bag, or off the map: its own small card, until Full card is asked for.
	if bag_full != str(tk.get("id", "")):
		bag_full = ""
	if Bodies.cleared(tk) and bag_full == "" and _dm_rules():
		_place_card(BagCard.build(self, tk, _chip(K.L("×", t.fb, 15, t.text2), func():
			_sel = -1
			card_for = ""
			_show_token_bar()
			_canvas.queue_redraw())), "Loot bag")
		return
	if not _card_wanted():
		return  # picked (its ring, to drag it), its card not asked for
	var field := K.field(LineEdit.new(), t, 14, 8)
	field.text = str(tk.get("name", ""))
	field.custom_minimum_size.x = 180 * K.S
	field.add_theme_font_override("font", t.fb)
	field.add_theme_font_size_override("font_size", int(15 * K.S))
	field.text_submitted.connect(func(x: String):
		tk.name = x.strip_edges() if x.strip_edges() != "" else tk.name
		_changed()
		field.release_focus()
		_canvas.queue_redraw())
	field.focus_exited.connect(func():
		if is_instance_valid(field) and field.text.strip_edges() != "" and field.text.strip_edges() != str(tk.name):
			tk.name = field.text.strip_edges()
			_changed()
			_canvas.queue_redraw())
	# One card for every token (the user's pick, 2026-12-09: mockups/shots/app/dm-dock-plan.png and
	# dm-turn-card.png): a monster's with its stat block, a player's from their sheet, a plain one's
	# hit points. "Look ▾" by the name holds its colour and frame; × closes it.
	var look := DmCard.look_button(self, tk, _look_parts.bind(tk))
	var close := _chip(K.L("×", t.fb, 15, t.text2), func():
		_sel = -1
		card_for = ""
		_show_token_bar()
		_canvas.queue_redraw())
	close.tooltip_text = "Close the card"
	var rows: Control
	var title := "Token"
	if tk.has("of"):
		rows = DmCard.summon(self, tk, field, close)
		title = "Spell"
	elif not Monsters.of(tk).is_empty():
		rows = DmCard.build(self, tk, field, look, close)
		title = "Monster card"
	elif tk.get("me", false) or str(tk.get("owner", "")) != "":
		rows = DmCard.player(self, tk, field, look, close)
		title = "Player card"
	else:
		rows = K.VB(8, [DmCard.head(self, field, look, close), _plain_hp_row(tk)])
	_place_card(rows, title)
	var res := rows.find_child("RollResult", true, false)
	_card_want = {"keep": keep, "new": was_new or (res != null and res.get_meta("new", false))}
	_card_scroll_to()

# Once the card is laid out: back where it was scrolled, then down to a new roll's answer.
func _card_scroll_to() -> void:
	var sc := _card_scroll
	if not is_inside_tree():
		return
	for i in 2:
		await get_tree().process_frame
	if not is_same(sc, _card_scroll):
		return  # built again meanwhile: that build puts it back
	if not is_instance_valid(sc) or not sc.is_inside_tree() or _card_want.is_empty():
		_card_want = {}
		return
	sc.scroll_vertical = int(_card_want.keep)
	var res: Control = _card_rows.find_child("RollResult", true, false) if is_instance_valid(_card_rows) else null
	if not _card_want.new or res == null or not res.is_inside_tree():
		_card_want = {}
		return
	# The rows move to the scroll a frame later; ensure_control_visible reads where they are, so
	# it waits for that (Antigravity's review, 2026-12-16: on the same frame it added the scroll
	# twice and put the answer above the card's top).
	await get_tree().process_frame
	if not is_same(sc, _card_scroll):
		return  # built again meanwhile: that build puts it back (_card_want goes with it)
	if is_instance_valid(sc) and is_instance_valid(res) and res.is_inside_tree():
		sc.ensure_control_visible(res)
	_card_want = {}

# What "Token ▾" drops down (made fresh each time it opens): colour, a monster's frame, then
# Raise, Lower and Remove.
# The card's Look ▾ (ui/dm_card.gd look_button): colour and frame (the UI audit #7, the user's pick B,
# 2026-12-20: Raise, Lower and Remove are the hold menu's, ui/map_menu.gd; they were in both).
func _look_parts(tk: Dictionary) -> Array:
	_layer_chips = []
	# A token of no player (a monster): the DM picks its frame. A player's is their own choice.
	var frames: Control = _frames(tk) if not tk.get("me", false) and str(tk.get("owner", "")) == "" else null
	var attack := _attack_chip(tk)  # the DM's own character's aim (a DM who plays a token too)
	return [_swatches(tk), frames, attack]

# A token with no stat block (a plain one, a picture with no SRD numbers): the app can't know its
# hit points, so a heal or a hit had nothing to count from (the review, 2026-12-08). A stat block
# first (the user: "the DM should try to use from established tokens with stats preferred"), else
# its HP typed; once it has HP, − and + as on the DM's card.
func _plain_hp_row(tk: Dictionary) -> Control:
	var amt := K.field(LineEdit.new(), t, 14, 8)
	amt.custom_minimum_size.x = 56 * K.S
	amt.alignment = HORIZONTAL_ALIGNMENT_CENTER
	amt.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_NUMBER
	amt.add_theme_font_override("font", t.fb)
	amt.add_theme_font_size_override("font_size", int(15 * K.S))
	var redo := func():
		_changed()
		_show_token_bar()
		_canvas.queue_redraw()
	var pick := _chip(K.L("Pick a stat block ›", t.fb, 13, t.accent), func(): _open_picker(str(tk.get("id", "")), search_word(str(tk.get("name", "")))))
	if int(tk.get("hp_max", 0)) <= 1 and not tk.has("hp_set"):
		amt.placeholder_text = "HP"
		var set_it := func(_x = null):
			var n := amt.text.to_int()
			if n > 0:
				tk["hp_max"] = n
				tk["hp"] = n
				tk["hp_set"] = true
				redo.call()
		amt.text_submitted.connect(set_it)
		return K.VB(6, [K.L("No stat block: the app doesn't know its hit points.", t.fb, 12, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}),
			K.HB(8, [K.center_v(pick), K.center_v(K.L("or its HP", t.fb, 13, t.text2)), K.center_v(amt), K.center_v(_chip(K.L("Set", t.fb, 13, t.text), set_it))])])
	var hp := int(tk.get("hp", tk.hp_max))
	amt.placeholder_text = "0"
	var change := func(sign_: int):
		var n := maxi(1, amt.text.to_int()) if amt.text.strip_edges() != "" else 1
		DmCard.set_hp(self, tk, hp + sign_ * n)
		redo.call()
	return K.HB(8, [K.VB(0, [K.L("HIT POINTS", t.fb, 10, t.text2), K.HB(4, [K.L(str(hp), t.fh, 20, t.danger if hp == 0 else t.text),
		K.center_v(K.L("/ %d" % int(tk.hp_max), t.fb, 13, t.text2))])]), K.center_v(amt),
		K.center_v(DmCard._round(self, "−", t.danger, func(): change.call(-1))), K.center_v(DmCard._round(self, "+", t.success, func(): change.call(1))),
		K.center_v(pick)])

# Someone else's token, tapped (the UI audit #5, the user's pick D, 2026-12-20: mockups/shots/app/
# ui-audit-05-aim.jpg): on your turn in a fight "Attack it ›" (aimed at it, then Attack with…, as
# the turn strip's Attack ›), with "Stop targeting" beside it when it's your target already; any
# other time "Target it" / "Stop targeting" (a dot in your colour on it, for everyone: your next
# attack's). Before, "Attack it" only aimed, even on your turn (the user, 2026-12-09: "should this
# initiate a fight?"), and the hold menu had three more names for it.
func _attack_chip(tk: Dictionary) -> Control:
	var mine := _my_token()
	if mine < 0 or tk.get("me", false) or tk.has("of"):  # of: a player's summoned weapon, nobody's target
		return null
	var toks := _tokens()
	var netm = TableNet.running(get_tree()) if is_inside_tree() else null
	if netm != null and netm.elsewhere_ids(str(toks[mine].get("id", ""))).has(str(tk.get("id", ""))):
		return null  # fighting in another room's fight (the party split)
	var already := str(tk.get("id", "")) != "" and str(toks[mine].get("target", "")) == str(tk.id)
	var j := _sel
	var stop: Control = null
	if already:
		stop = _chip(K.L("Stop targeting", t.fb, 13, t.text), func():
			aim(_my_token(), -1)
			_show_token_bar())
		stop.name = "StopTargeting"
		stop.tooltip_text = "Your token aims at nobody: its dot comes off"
	if netm != null and netm.is_my_turn():
		var go := _chip(K.L("Attack it ›", t.fb, 13, t.bg.fill2), func():
			if not already:
				aim(_my_token(), j)
			_sel = -1
			_show_token_bar()
			get_tree().call_group("cc_turn_ui", "attack_now"), true)
		go.name = "AttackIt"
		go.tooltip_text = "Aim at it, then pick what with"
		return K.HB(6, [go, stop]) if already else go
	if already:
		return stop
	var c := _chip(K.L("Target it", t.fb, 13, t.danger), func():
		aim(_my_token(), j)
		_show_token_bar())
	c.name = "TargetIt"
	c.tooltip_text = "Your token aims at this one: a dot in your colour on it, for everyone"
	return c

# The turn strip's Attack › with nobody targeted (ui/turn_ui.gd _attack_from_strip, the UI audit #5:
# the user's idea, 2026-12-09, "a attack button when in combat > choose / tap a map enemy … then
# show the attack or spell options"): words on the map, "Tap who you're attacking", with From a list
# (list(): "Who are you attacking?" at once, then Attack with… aimed; the user's test, 2026-12-20: it
# opened Attack with… first); a tap on someone aims at them, then then() (Attack with… aimed). One
# monster only: aimed at it straight away. False with nobody here to attack.
var _pick_who := {}
var _pick_n := 0  # each question's number: a late answer to an old one leaves the new one alone
func ask_who_on_map(then: Callable, list: Callable, words := "Tap who you're attacking") -> bool:
	var mine := _my_token()
	if mine < 0 or not is_visible_in_tree():
		return false
	var toks := _tokens()
	var who := []
	var monsters := []
	for k in toks.size():
		if _can_aim(k):
			who.append(k)
			var x: Dictionary = toks[k]
			if not x.get("me", false) and str(x.get("owner", "")) == "" and not (x.has("hp") and int(x.hp) <= 0):
				monsters.append(k)
	if who.is_empty():
		return false
	if monsters.size() == 1:
		aim(mine, int(monsters[0]))
		then.call()
		return true
	# Only a new tap answers it: a card left open (the map makes it again on many changes) doesn't.
	_sel = -1
	_show_token_bar()
	_pick_n += 1
	_pick_who = {"then": then, "until": Time.get_ticks_msec() + 20000, "n": _pick_n}
	map_note(words, func():
		_pick_who = {}
		list.call(), 20.0, "From a list")
	return true

# The sheet's attack or spell with nobody targeted (ui/sheet.gd _aim_first; the user's test,
# 2026-12-21: Bonus › Divine Smite › Cast opened the list, where Attack › asks on the map): the same
# question on the map, "Tap your target for Divine Smite", From a list under it. Answers
# {id, name} (aimed at them), {list: true}, {cancel: true} (no tap in 20 s) or {skip: true}
# (nobody here to ask about, or the map not showing).
class WhoWait extends RefCounted:
	signal done
	var said := false
	var r := {}
	func say(x: Dictionary) -> void:
		if not said:
			said = true
			r = x
			done.emit()

func ask_who_on_map_for(what: String) -> Dictionary:
	var w := WhoWait.new()
	var netm = TableNet.running(get_tree()) if is_inside_tree() else null
	var picked := func():
		var tg: Dictionary = netm.my_target() if netm != null else {}
		w.say({"id": str(tg.get("id", "")), "name": str(tg.get("name", ""))} if not tg.is_empty() else {"cancel": true})
	if not ask_who_on_map(picked, func(): w.say({"list": true}), "Tap your target for %s" % what):
		return {"skip": true}
	if not w.said:
		var n := _pick_n
		var me: WeakRef = weakref(self)
		get_tree().create_timer(20.5).timeout.connect(func():
			var m = me.get_ref()
			if m != null and int(m._pick_who.get("n", -1)) == n:
				m._pick_who = {}
			w.say({"cancel": true}))
		await w.done
	return w.r

# Token k can be aimed at by mine: not mine, not a summoned weapon, here, not in another fight.
func _can_aim(k: int) -> bool:
	var mine := _my_token()
	var toks := _tokens()
	if mine < 0 or k < 0 or k >= toks.size() or k == mine or toks[k].get("me", false) or toks[k].has("of") or _bench().has(k) or Bodies.cleared(toks[k]) or _fog_hides(k):
		return false
	var netm = TableNet.running(get_tree()) if is_inside_tree() else null
	return not (netm != null and netm.elsewhere_ids(str(toks[mine].get("id", ""))).has(str(toks[k].get("id", ""))))

# A tap while "Tap who you're attacking" is up: aimed at them, and Attack with… (ui/turn_ui.gd).
func _took_pick(k: int) -> bool:
	if _pick_who.is_empty() or Time.get_ticks_msec() > int(_pick_who.get("until", 0)) or not _can_aim(k):
		return false
	var netm = TableNet.running(get_tree()) if is_inside_tree() else null
	if netm == null or not netm.is_my_turn():
		_pick_who = {}  # the turn went on: a tap is an ordinary tap again
		return false
	var then: Callable = _pick_who.then
	_pick_who = {}
	if is_instance_valid(_note_node):
		_note_node.queue_free()
	aim(_my_token(), k)
	_sel = -1
	_show_token_bar()
	then.call()
	return true

# The card at the bottom, in the middle of the map that shows: beside a floating sheet, not under it.
var _card_node: Control
var _card_rows: Control
var _card_scroll: ScrollContainer
var _card_tok := ""  # whose card is up: built again for the same one, it keeps its scroll
var _card_want := {}  # the scroll to put back once the new card is laid out: {keep, new}
var _card_float := false
var _card_drag := {}
var _look_open := false  # "Look ▾" is down: a colour or frame picked closes it

func _look_done() -> void:
	if _look_open:
		_look_open = false
		_close_pop()

# A player tapping someone else's token: its name and Attack, along the bottom (title "").
# The DM's card (a title): in the column, or floating (see ui/dm_dock.gd).
func _place_card(rows: Control, title := "") -> void:
	if title == "":
		_place_bottom(rows)
		return
	_card_float = phone or not dock_ok() or DmDock.floats("card")
	var buttons := dock_ok()
	var mode := "float" if _card_float else DmDock.side()
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	K.slim_scrollbar(sc, t)
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(rows)
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	# Dock ▾ on the column's first strip: the card's when the turn order isn't in the column (the UI audit #11).
	var menu := Callable(self, "dock_menu") if not _card_float and not _turn_docked() else Callable()
	var card := K.P(t.sheet, K.VB(6, [DmDock.strip(t, "Drag to move" if _card_float else title, mode, _dock_mode.bind("card"),
		func(ev: InputEvent): DmDock.drag(ev, _card_node, self, "card", _card_drag, _dock_top()), buttons, menu), sc]), [10, 6, 8, 8])
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	_card_node = card
	_card_rows = rows
	_card_scroll = sc
	_token_bar.add_child(card)
	K.full(_token_bar)
	_token_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lay_card()
	_lay_card.call_deferred()  # again once the rows know their width (wrapped lines)

func _place_bottom(rows: Control) -> void:
	var card := K.P(t.sheet, rows, [12, 8, 12, 8])
	_card_node = card
	card.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var span := Vector2(0, size.x)
	if avoid.size.x > 0:
		span = Vector2(0, avoid.position.x) if avoid.position.x > size.x - avoid.end.x else Vector2(avoid.end.x, size.x)
	var holder := MarginContainer.new()
	holder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	holder.add_theme_constant_override("margin_bottom", int(16 * K.S))
	holder.add_theme_constant_override("margin_left", int(span.x + 8 * K.S))
	holder.add_theme_constant_override("margin_right", int(size.x - span.y + 8 * K.S))
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var col := VBoxContainer.new()
	col.alignment = BoxContainer.ALIGNMENT_END
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(card)
	holder.add_child(col)
	_token_bar.add_child(holder)
	K.full(_token_bar)
	_token_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE

# The card where it goes: the column under the turn order (filling it), or floating where it
# was put (a phone: down the right), as tall as its rows up to the screen's height.
func _lay_card() -> void:
	if not is_instance_valid(_card_node) or not is_instance_valid(_card_scroll) or _card_scroll.get_parent() == null:
		return
	var top := _dock_top()
	var over: float = _card_node.get_combined_minimum_size().y - _card_scroll.custom_minimum_size.y
	var rows_h: float = _card_rows.get_combined_minimum_size().y if is_instance_valid(_card_rows) else 0.0
	if not _card_float:
		var r := _card_rect()
		if _card_beside():
			r.size.y = minf(r.size.y, rows_h + over)  # beside the list: only as tall as it needs
		_card_node.position = r.position
		_card_node.size = r.size
		_card_scroll.custom_minimum_size = Vector2(0, maxf(60 * K.S, r.size.y - over))
		_card_node.size = r.size
		return
	var w := minf(DmDock.W * K.S, size.x - 60 * K.S)
	var room := size.y - top - 8 * K.S
	var h := minf(rows_h + over, room)
	_card_scroll.custom_minimum_size = Vector2(0, maxf(60 * K.S, h - over))
	var at := DmDock.float_at("card") * K.S
	if phone or at.x < 0:
		at = Vector2(size.x - w - 6 * K.S, top + (0.0 if phone else 8 * K.S))
	at = DmDock.clamp_at(at / K.S, w / K.S, size / K.S, top / K.S) * K.S
	_card_node.size = Vector2(w, 0)
	_card_node.position = at
	_card_node.size = Vector2(w, minf(_card_node.get_combined_minimum_size().y, room))

# ---------- the DM's column (ui/dm_dock.gd) ----------

# A tablet or a computer, tall enough, on the map the DM runs (the user, 2026-12-09: "for tablet
# mode is the trigger, not the phone rail mode, but actual tablet or PC mode").
func dock_ok() -> bool:
	return not phone and size.y / K.S >= DmDock.MIN_H and _runs_tokens(current())

func card_shown() -> bool:
	return is_instance_valid(_card_node) and is_instance_valid(_card_scroll) and _card_node.is_inside_tree() and _sel >= 0

func _card_docked() -> bool:
	return dock_ok() and not DmDock.floats("card") and _sel >= 0 and _sel < _tokens().size() and _card_wanted()

func _turn_docked() -> bool:
	var net = TableNet.running(get_tree()) if is_inside_tree() else null
	return dock_ok() and net != null and net.in_fight() and not DmDock.floats("turn")

# Under the map's top bar (local).
func _dock_top() -> float:
	var top := 50 * K.S
	if is_instance_valid(_bar):
		top = maxf(top, _bar.get_global_rect().end.y - global_position.y + 6 * K.S)
	# The turn order as a bar across the top (a phone): under it too (ui/turn_ui.gd bar_bottom).
	if is_inside_tree():
		for tu in get_tree().get_nodes_in_group("cc_turn_ui"):
			if tu.has_method("bar_bottom"):
				var b: float = tu.bar_bottom()
				if b > 0:
					top = maxf(top, b - global_position.y + 6 * K.S)
	return top

# The column (local), or an empty rect when nothing is docked in it.
func column_rect() -> Rect2:
	if not (_turn_docked() or _card_docked()):
		return Rect2()
	var top := _dock_top()
	var w := DmDock.W * K.S
	if _card_beside():
		w = w * 2 + 8 * K.S  # the list's column and the card's, side by side
	var x := _left_x() if DmDock.side() == "left" else size.x - w - 8 * K.S  # right of the rail
	return Rect2(x, top, w, size.y - top - 8 * K.S)

# In a fight, the card beside the turn order instead of under it (the user, 2026-12-19: "if the
# tracker is left docked or aligned, open the card on the right hand side of the tracker, and vice
# versa"; mockups/shots/app/card-beside-options.jpg A): a monster's turn opens its row in the list,
# which needs the whole column. Left: the list at the edge, the card on its right; right: mirrored.
func _card_beside() -> bool:
	return _card_docked() and _turn_docked()

# The list's part of the column, and the card's (both the whole column when not side by side).
func _turn_col() -> Rect2:
	var col := column_rect()
	if not _card_beside():
		return col
	var w := DmDock.W * K.S
	return Rect2(col.position.x if DmDock.side() == "left" else col.end.x - w, col.position.y, w, col.size.y)

func _card_col() -> Rect2:
	var col := column_rect()
	if not _card_beside():
		return col
	var w := DmDock.W * K.S
	return Rect2(col.end.x - w if DmDock.side() == "left" else col.position.x, col.position.y, w, col.size.y)

var _turn_used := 0.0  # the docked turn order's height (ui/turn_ui.gd says)

func turn_used(h: float) -> void:
	if absf(h - _turn_used) > 0.5:
		_turn_used = h
		_lay_card()
	_canvas.queue_redraw()  # the column may have come or gone (_follow_column)

func _card_rect() -> Rect2:
	if _card_beside():
		return _card_col()  # from the top, beside the list (_lay_card: as tall as its rows)
	var col := column_rect()
	var y := col.position.y + (_turn_used + 6 * K.S if _turn_used > 0 else 0.0)
	return Rect2(col.position.x, y, col.size.x, col.end.y - y)

# For ui/turn_ui.gd: where its list goes on the DM's map ({}: where it always went). mode is the
# column's side, or "float"; max_h: up to half the column while a card shares it.
func dock_turn() -> Dictionary:
	if not dock_ok():
		return {}
	var top := _dock_top()
	if DmDock.floats("turn"):
		var at := DmDock.float_at("turn") * K.S
		if at.x < 0:
			at = _turn_float_first(top)
		at = DmDock.clamp_at(at / K.S, DmDock.W, size / K.S, top / K.S) * K.S
		return {"mode": "float", "at": global_position + at, "w": DmDock.W * K.S, "max_h": size.y - at.y - 8 * K.S, "top": global_position.y + top}
	var col := _turn_col()
	if col.size.x <= 0:
		col = Rect2(_left_x() if DmDock.side() == "left" else size.x - (DmDock.W + 8) * K.S, top, DmDock.W * K.S, size.y - top - 8 * K.S)
	# The whole column: the card goes beside it (_card_beside), not under it.
	return {"mode": DmDock.side(), "at": global_position + col.position, "w": col.size.x,
		"max_h": col.size.y, "top": global_position.y + top}

# Where a popped-out turn order starts, till the DM drags it (local): at the top, beside the column
# on the map's side of it (the user's bug, 2026-12-20: it started on the column's own spot, over the
# card). The column's spot counts with no card in it yet: a card opened later goes there. A window
# too narrow for both: as far toward the map as the window lets it, so it covers the least of the
# column's edge, and never the rail or past the window's edge; under the card's strip, so the card's
# title and Dock ▾ stay in reach (at 720 wide the list covered Dock ▾ on the card's strip).
func _turn_float_first(top: float) -> Vector2:
	var w := DmDock.W * K.S
	var gap := 8 * K.S
	var left := DmDock.side() == "left"
	var col := column_rect()
	if col.size.x <= 0:
		col = Rect2(_left_x() if left else size.x - w - gap, top, w, 0)
	var x := col.end.x + gap if left else col.position.x - gap - w
	var lo := _left_x()  # right of the DM's rail
	var at := Vector2(clampf(x, lo, maxf(lo, size.x - w - gap)), top)
	if at.x < col.end.x and at.x + w > col.position.x:
		at.y += (DmDock.STRIP_H + 12) * K.S  # the card's strip and the card's margins above and below it
	return at

# Dock it, or a row of Dock ▾: the column moves, or the part pops out or back in.
func _dock_mode(mode: String, part: String) -> void:
	DmDock.set_mode(part, mode)
	_dock_refresh()

func _dock_refresh() -> void:
	_show_token_bar()
	get_tree().call_group("cc_turn_ui", "mark_dirty")
	_canvas.queue_redraw()

# Dock ▾ on the column's first strip (ui/dm_dock.gd strip; the UI audit #11, the user's pick D,
# 2026-12-20): the column's side, or which part pops out, in words; under the button.
func dock_menu(from: Control) -> void:
	var sd := DmDock.side()
	var v := K.VB(2)
	v.name = "DockMenuCard"
	var side_to := func(s2: String):
		DmDock.set_pref("dm_side", s2)  # the column, one piece: what floats stays out
		_dock_refresh()
	var r_left := MapMenu.row(self, "Column on the left", side_to.bind("left"), t.accent if sd == "left" else null, "now" if sd == "left" else "")
	r_left.name = "DockLeft"
	v.add_child(r_left)
	var r_right := MapMenu.row(self, "Column on the right", side_to.bind("right"), t.accent if sd == "right" else null, "now" if sd == "right" else "")
	r_right.name = "DockRight"
	v.add_child(r_right)
	if _turn_docked():
		var r_turn := MapMenu.row(self, "Pop out the turn order", _dock_mode.bind("float", "turn"), null, "drag it anywhere")
		r_turn.name = "PopTurn"
		v.add_child(r_turn)
	if _card_docked():
		var r_card := MapMenu.row(self, "Pop out the card", _dock_mode.bind("float", "card"), null, "drag it anywhere")
		r_card.name = "PopCard"
		v.add_child(r_card)
	# Just under the chip, its right edge on the chip's (the card is 300 + 24 wide), over the column
	# whichever side it's on; kept on the map and right of the DM's rail. `from` is the chip itself
	# (null till 2026-12-20, ui/dm_dock.gd strip: the menu always opened at the top left).
	var at := Vector2(40, 60)
	if is_instance_valid(from) and from.is_inside_tree():
		var g := Rect2((from.global_position - global_position) / K.S, from.size / K.S)
		var lo := _left_x() / K.S
		at = Vector2(clampf(g.end.x - 300 - 24, lo, maxf(lo, size.x / K.S - 300 - 24 - 8)), g.end.y + 4)
	_pop(v, at, 260.0, true)

# ---------- play together (core/table_net.gd) ----------
# The user's pick, 2026-12-06 (option C of mockups/shots/app/host-join-options.png): host this
# table, or pick one on the Wi-Fi and wait for the host's "Let in". The host's map is the table's.

# The map shared at a table this device is at (hosting or joined).
func _table_map(rec: Dictionary) -> bool:
	var net = TableNet.running(get_tree()) if is_inside_tree() else null
	if net == null or net.role == "" or rec.is_empty() or MP.map_file(rec) != net.shared_file:
		return false
	return net.role == "host" or rec.has("table")

# The players are on another map than the one open here: a fight would be on theirs, not this one (the
# review, 2026-12-23: the wizard's plan for "everyone on the map" started one there, or with nobody).
func fight_elsewhere() -> bool:
	var net = TableNet.running(get_tree()) if is_inside_tree() else null
	return net != null and net.role != "" and not _table_map(current())

# The DM opened another map than the players have, or tapped Play on one: a note says so for 10 seconds,
# with Show to the table (the user's pick A, 2026-12-29: mockups/shots/app/map-swap-message-options.jpg;
# they took the phone staying on the old map for a bug). `before`: words that come first (an import's).
# Whether it was said: not off a table, nor on the players' own map.
func elsewhere_note(before := "") -> bool:
	var net = TableNet.running(get_tree()) if is_inside_tree() else null
	if net == null or not (net.role == "host" or (net.role == "guest" and net.is_dm())) or current().is_empty() or _table_map(current()):
		return false
	if _own_copy(net):
		map_note("%sThis is your own copy of this map. The players are on the table's copy, with all that's happened there." % before, to_table_map, 10.0, "Go to theirs", true)
		_note_node.set_meta("elsewhere", true)
		return true
	var who := "The others are"
	if net.is_dm():
		who = "Your players are" if net.role == "guest" or net.peers.values().any(func(p): return p.state == "in") else "The table is"
	var there := "still on another map"
	if net.shared_file == "":
		there = "not on any map yet"
	else:
		# A map of the DM's own that went to someone else's table is "table-…" there, without its name.
		for f in [net.shared_file, net.shared_file.trim_prefix("table-")]:
			var named := maps().filter(func(r): return MP.map_file(r) == f and str(r.get("name", "")).strip_edges() != "")
			if named.size():
				there = "still on " + str(named[0].name).strip_edges()
				break
	map_note("%sOnly you see this map. %s %s." % [before, who, there], show_to_table, 10.0, "Show to the table", true)
	_note_node.set_meta("elsewhere", true)
	return true

# The DM at someone else's table looks at their own copy of the very map the players are on.
func _own_copy(net) -> bool:
	return net.role == "guest" and net.shared_file != "" and not _table_map(current()) and MP.map_file(current()).trim_prefix("table-") == net.shared_file.trim_prefix("table-")

# The DM puts the map open here up for everyone (Show to the table). Their own copy of the one that's up takes the place
# of the table's, monsters and all, and nothing brings that back: asked first (the review, 2026-12-29). sure: they said so.
func show_to_table(sure := false) -> void:
	var net = TableNet.running(get_tree()) if is_inside_tree() else null
	if net == null or net.role == "":
		return
	if _own_copy(net) and not sure:
		map_note("The players are on this map already. Yours would put its monsters, doors and fog back as they are in your copy.", show_to_table.bind(true), 12.0, "Replace theirs")
		return
	if net.role == "guest":
		if net.dm_share(current()):
			_peek = false
		return
	_peek = false
	refresh()

# The DM looked at another map: back to the one the players are on (ui/opp_card.gd: an attack is rolled on that one).
func to_table_map() -> void:
	var net = TableNet.running(get_tree()) if is_inside_tree() else null
	if net == null or net.shared_file == "" or not maps().any(func(r): return MP.map_file(r) == net.shared_file):
		return
	_peek = false
	_which = net.shared_file
	refresh()

# Whether this device adds, names and removes the tokens of this map: its own maps always, the
# table's only on the DM's device (the user, 2026-12-06: only the DM gets + Token).
func _runs_tokens(rec: Dictionary) -> bool:
	if not _table_map(rec):
		return true
	return TableNet.running(get_tree()).is_dm()

func _guest_map(rec: Dictionary) -> bool:
	var net = TableNet.running(get_tree()) if is_inside_tree() else null
	return net != null and net.role == "guest" and rec.has("table") and MP.map_file(rec) == net.shared_file

func _table_chip_text() -> String:
	var net = TableNet.running(get_tree()) if is_inside_tree() else null
	if net == null or net.role == "":
		return "Play together"
	# Once in, one name for host and guest (the UI audit's #13 C, 2026-12-20; it was "Hosting · 3",
	# "Table · 3" with the rail, or "At Morrow's table"); the host also sees who waits to come in.
	# A guest not in yet (asking, lost, the host away) reads the table's status instead.
	if net.role == "guest" and not str(net.status).begins_with("At "):
		return net.status if net.status != "" else "Play together"
	var w: int = net.waiting().size() if net.role == "host" else 0
	return "At the table · %d%s" % [net.players().size(), (" · %d waiting" % w) if w else ""]

var _table_open := false
# The table menu was opened before getting in (asking, waiting to be let in): it closes once in,
# as the sheet's Join card does (the gauntlet, 2026-12-15: "At X's table" stayed over the turn order).
var _table_joining := false

# What the table calls to save the character it changes. A method, not a lambda: once this map is
# gone (the sheet built again when the tablet turns), it reads as not valid, and the table saves
# the character itself (core/table_net.gd _saved). A lambda here still looked valid and crashed a
# death save (the tablet's log, 2026-12-07 23:21).
func _save_for_net() -> void:
	if on_save.is_valid():
		on_save.call()

func _net_hook(net) -> void:
	# The newest map of the table's character saves what the table changes (the one that joined
	# may have gone: the sheet is built again when the tablet turns).
	if net.role != "" and is_same(net.ch, ch):
		net.save_cb = _save_for_net
	if not net.changed.is_connected(_net_changed):
		net.changed.connect(_net_changed)
		net.map_changed.connect(_net_map_changed)
		net.clash_came.connect(_clash_note)
		net.clashes_changed.connect(_clashes_changed)
		net.sheets_changed.connect(_net_sheets_changed)
		net.aims_shown.connect(_net_aims_shown)
		net.pointed.connect(_net_pointed)
		net.opp_answered.connect(_opp_answered)
		net.fight_changed.connect(_net_fight_changed)
		net.turn_changed.connect(_net_fight_changed)
		net.walk_changed.connect(_rebuild_bar)
		net.clock_changed.connect(_clock_moved)
		net.light_aged.connect(_light_aged)
		net.combat_changed.connect(_area_landed)
		net.combat_changed.connect(_asked_back)
		net.notes_changed.connect(_net_notes_changed)
		net.rewards_ready.connect(_rewards_ready)
		net.rewards_changed.connect(_rewards_changed)

# A fight ended: the DM's Rewards drawer opens by itself (ui/rewards_log.gd).
func _rewards_ready(_id: String) -> void:
	var net = TableNet.running(get_tree()) if is_inside_tree() else null
	if net == null or not net.is_dm() or not is_visible_in_tree():
		return
	if net.quiet_end:  # End only: they wait in the list
		return
	load("res://ui/rewards_log.gd").toggle(self, true)
	if on_history.is_valid() and get_node_or_null("RewardsLog") != null:
		on_history.call()
	_rebuild_bar()

var _rewards_seen := -1
func _rewards_changed() -> void:
	var net = TableNet.running(get_tree()) if is_inside_tree() else null
	if net == null or not net.is_dm():
		return
	var n: int = net.rewards_open().size()
	if n != _rewards_seen:
		_rewards_seen = n
		_rebuild_bar()

# A note passed: the DM's Notes count on the bar.
var _notes_seen := -1
func _net_notes_changed() -> void:
	var net = TableNet.running(get_tree()) if is_inside_tree() else null
	if net == null or not net.is_dm():
		return
	var n: int = net.notes_unread()
	if n != _notes_seen:
		_notes_seen = n
		_rebuild_bar()

# The fight changed (whose turn, the order) or this player's turn did (moved, Dash): the glow and
# the order numbers; the top bar's Fight chip.
func _net_fight_changed() -> void:
	if not is_inside_tree():
		return
	_canvas.queue_redraw()
	mark_3d_dirty()
	var net = TableNet.running(get_tree())
	var on: bool = net != null and net.in_fight()
	if not on and _drags.size():
		drag_flash([])  # "Eri is dragging Kenny" goes with the fight (core/table_net.gd _grapple_tick looks only during one)
	if on != _fight_chip_on:
		_rebuild_bar()
	elif net != null:
		WalkBar.put(self)  # who's in the fight changed: who takes turns, or moves by Speed, outside it
	_monster_turn(net)
	if net != null and str(_opp_wait.get("key", "")) != net._turn_key():
		_opp_over()
	_leg_refresh()
	FightChips.watch(self)  # a round over with other fights waiting: the next one's round

# The open monster card's counts changed in the fight (legendary actions left, a breath used or back
# at its turn; a guest DM's change coming back from the host): the card again, unless a roll is
# being typed in it.
func _leg_refresh() -> void:
	if not is_inside_tree() or _sel < 0 or _sel >= _tokens().size() or not is_instance_valid(_card_rows):
		return
	var tk: Dictionary = _tokens()[_sel]
	_fight_rows_refresh(tk)
	if not _card_rows.has_meta("counts"):
		return
	if DmCard.counts_key(self, tk) == str(_card_rows.get_meta("counts")):
		return
	if int(card_state.get(str(tk.get("id", "")), {}).get("typing", -1)) < 0:
		_show_token_bar()

# The card's conditions and place in the order (ui/dm_card.gd fight_rows) changed in the fight: that
# box alone made again, in its place (the UI audit #4: a whole new card lost a name being typed).
func _fight_rows_refresh(tk: Dictionary) -> void:
	var old: Node = _card_rows.find_child("FightRows", true, false)
	if old == null or str(old.get_meta("key", "")) == DmCard.rows_key(self, tk):
		return
	var parent := old.get_parent()
	var at := old.get_index()
	parent.remove_child(old)
	old.queue_free()
	var nw: Control = DmCard.fight_rows(self, tk)
	if nw != null:
		parent.add_child(nw)
		parent.move_child(nw, at)

# A monster's turn on the DM's map: it's picked and its card opens, aimed at the nearest player in
# its reach when it has nobody (who it's attacking: its name chips, ui/dm_card.gd target_chips). Once
# a turn.
var _turn_seen := ""
var monster_turn := {}  # the monster whose turn it is: {key, id, moved (squares), trail, trail_from}

# The monster whose turn it is moved: its square on the trail (since its last attack, for a charge).
func trail_add(tk: Dictionary) -> void:
	if monster_turn.get("trail") is Array:
		monster_turn.trail.append(Vector2i(int(tk.get("c", 0)), int(tk.get("r", 0))))

# It attacked: the trail starts again where it stands ("moved 20+ feet straight toward it
# immediately before the hit": a second attack after the same run isn't a charge).
func trail_reset(tk: Dictionary) -> void:
	if is_turn_of(tk):
		monster_turn["trail"] = [Vector2i(int(tk.get("c", 0)), int(tk.get("r", 0)))]
		monster_turn["trail_from"] = int(monster_turn.get("moved", 0))

# Whether it's this token's turn in the fight (a monster's, on the DM's map).
func is_turn_of(tk: Dictionary) -> bool:
	_sync_turn()
	return str(tk.get("id", "")) != "" and str(monster_turn.get("id", "")) == str(tk.id)

# The monster whose turn it is, from the fight itself (not from having seen the turn change: a
# map that was hidden then, or opened later, knows it too). A new turn starts its movement at 0
# and clears its card (last turn's roll, "out of reach", Move / End turn).
func _sync_turn() -> void:
	var net = TableNet.running(get_tree()) if is_inside_tree() else null
	if net == null or not net.in_fight() or int(net.fight.get("round", 0)) <= 0:
		monster_turn = {}
		return
	var f: Dictionary = net.fight
	var key := "%s:%d:%s" % [str(f.get("id", "")), int(f.round), str(f.get("cur", ""))]
	if str(monster_turn.get("key", "")) == key:
		return
	for cs in card_state.values():
		if cs is Dictionary:
			cs.erase("lit")  # a legendary action's lit attacks (ui/dm_card.gd) last till that turn ends
	var e := Fight.entry(f, str(f.cur))
	if e.is_empty() or str(e.get("dev", "")) != "":
		monster_turn = {"key": key, "id": "", "moved": 0}
		return
	monster_turn = {"key": key, "id": str(e.id), "moved": 0}
	var mi := _token_index(str(e.id))
	if mi >= 0:
		# Where it went since its last attack, for a charge (ui/dm_card.gd charge_read).
		monster_turn["trail"] = [Vector2i(int(_tokens()[mi].get("c", 0)), int(_tokens()[mi].get("r", 0)))]
		monster_turn["trail_from"] = 0
	_opp_used.erase(str(e.id))  # its turn: its reaction is back
	# Cleared in place, not dropped: a Roll under way holds this very state and fills it next.
	var st = card_state.get(str(e.id))
	if st is Dictionary:
		st.lines = []
		st.typing = -1
		for k in ["send", "sent", "blocked", "pre", "adv_dm", "adv_open"]:  # adv_dm: the DM's own advantage pick (ui/dm_card.gd)
			st.erase(k)

# A monster's speed in squares (its stat block's walking speed, 30 ft. by default), and what's left this turn.
# Under 10 ft. on foot ("0 ft., fly 40 ft.": a ghost, a specter, a swarm of bats), its best speed
# (the monster sweep, 2026-12-17: they moved a square a turn).
# best: with its swimming, climbing or burrowing speed when that's more (speed_feet). walk: on foot, for a
# legendary action's "moves up to half its Speed". Prone, it only crawls: on foot too.
func speed_squares(tk: Dictionary, best := false, walk := false) -> int:
	if held_by(tk) != "":
		return 0
	var way := way_of(tk) if not walk and not is_prone(tk) else ""
	var ft := speed_feet(str(Monsters.of(tk).get("speed", "30")), best and way == "", walk or is_prone(tk) or way != "")
	if way != "" and way_ft(tk, way) > 0:
		ft = way_ft(tk, way)
	if ft <= 0:
		return 0  # (2014's shrieker: speed 0 ft.)
	var slow := slowed_ft(tk, ft)
	if slow > 0:
		return maxi(0, ft - slow) / maxi(1, MP.feet(current()))
	return maxi(1, ft / maxi(1, MP.feet(current())))

# Climb or Swim, picked on its turn (ui/dm_card.gd move_line): "climb", "swim" or "". way_ft: its speed for it, 0 without.
func way_of(tk: Dictionary) -> String:
	return str(monster_turn.get("way", "")) if is_turn_of(tk) else ""

static func way_ft(tk: Dictionary, way: String) -> int:
	var m := RegEx.create_from_string("(?i)\\b%s (\\d+)" % way).search(str(Monsters.of(tk).get("speed", "")))
	return int(m.get_string(1)) if m != null else 0

# Each foot costs it one more: crawling, or climbing or swimming without that speed (both years).
func goes_slow(tk: Dictionary) -> bool:
	return is_prone(tk) or (way_of(tk) != "" and way_ft(tk, way_of(tk)) <= 0)

# What stops it moving: Grappled, Restrained, Paralyzed, Petrified, Unconscious (speed 0, both years) or a
# 2014 monster's Stunned, as a player's (core/play.gd speed_zero). The condition's name, or "". Only its own
# movement: the DM still drags it off its turn (a shove, or whoever holds it takes it along).
func held_by(tk: Dictionary) -> String:
	var net = TableNet.running(get_tree()) if is_inside_tree() else null
	if net == null or not net.in_fight():
		return ""
	var have: Array = DmCard._fight_conds(net, str(tk.get("id", "")))
	var Play = load("res://core/play.gd")
	for n in Play.SPEED_ZERO + ([] if str(tk.get("ed", Monsters.table_year())) == "2024" else ["Stunned"]):
		if n in have:
			return n
	return "Exhaustion 5" if DmCard.AttackMode.tired(have) >= 5 and Monsters.table_year() != "2024" else ""

# Under its token with no squares left: "Kenny · Grappled: can't move", or "… · no movement left".
func no_move_text(tk: Dictionary) -> String:
	var why := held_by(tk)
	return "%s · %s" % [str(tk.get("name", "It")).get_slice(" (", 0), "no movement left" if why == "" else why + ": can't move"]

# Over its squares on its turn: "Kenny · 20 of 30 ft left", "… · crawling" while it's Prone, "… · dragging
# Eri" while it holds her (each costs more: the squares lit are how far it gets).
func reach_words(tk: Dictionary) -> String:
	var ft := MP.feet(current())
	var along := dragged(tk)
	return "%s · %d of %d ft left%s%s" % [str(tk.get("name", "It")), spare_squares(tk) * ft, allowed_squares(tk) * ft, " · crawling" if is_prone(tk) else {"climb": " · climbing", "swim": " · swimming"}.get(way_of(tk), ""), " · dragging " + Reminders.names(along) if along.size() else ""]

# ---------- reminders (core/reminders.gd; the user's pick D, 2026-12-24) ----------

var _flash: Control  # the turn's: the ring and its words
var _drags := {}  # a held creature's id → its flash (dragged off without it)

func flashing(id: String) -> bool:
	return is_instance_valid(_flash) and _flash.id == id and id != ""

# A turn starts: a ring round its token with a few words, 5 seconds. rs: [{key, short, col}].
func turn_flash(id: String, rs: Array) -> void:
	if is_instance_valid(_flash):
		_flash.queue_free()
	_flash = null
	if rs.is_empty() or _token_index(id) < 0 or (phone and card_shown()):  # a phone's card covers the map: the line under the faces says it
		return
	_flash = load("res://ui/turn_flash.gd").put(self, t, token_spot.bind(id), rs)
	_flash.id = id
	_flash.tree_exited.connect(func():
		if is_instance_valid(_canvas):
			_canvas.queue_redraw())  # its own label under it comes back
	_canvas.queue_redraw()

# Where a token is on this map's screen now, for a flash: {at, r}, or {} (out of sight).
func token_spot(id: String) -> Dictionary:
	var i := _token_index(id)
	if i < 0 or not is_visible_in_tree():
		return {}
	if is_3d():
		var tk: Dictionary = _tokens()[i]
		var v3 := _ensure_view3d()
		var mid := Vector2(int(tk.get("c", 0)), int(tk.get("r", 0))) + Vector2.ONE * _span(tk) / 2.0
		var a: Vector2 = v3.sq_to_screen(mid)
		if a.x < -9000:
			return {}
		var off: Vector2 = v3.global_position - global_position
		return {"at": a + off, "r": maxf(10.0 * K.S, a.distance_to(v3.sq_to_screen(mid + Vector2(_span(tk) * 0.42, 0))))}
	for td in _tok_drawn:
		if str(td[0].get("id", "")) == id:
			return {"at": td[1] + _canvas.global_position - global_position, "r": td[2]}
	return {}

# The DM's map (core/table_net.gd _drag_watch, twice a second): the held ones whose holder moved off
# without them. Said at once, with Bring along and Let go, till they're together again.
func drag_flash(all: Array) -> void:
	var now := {}
	for d in all:
		now[str(d.id)] = d
	if monster_turn.has("drag") and not all.any(func(d): return str(d.by_id) == str(monster_turn.get("id", ""))):
		monster_turn.erase("drag")  # together again: those feet are spent (let_go gives back the ones since)
	if not Reminders.on():
		now = {}
	for id in _drags.keys():
		if not now.has(id) or not is_instance_valid(_drags[id]):
			if is_instance_valid(_drags[id]):
				_drags[id].queue_free()
			_drags.erase(id)
	if _drag_token >= 0 or not _dm_here():
		return  # a token still under the finger: once it's down
	var net = TableNet.running(get_tree())
	for id in now:
		if _drags.has(id) or _token_index(id) < 0:
			continue
		var d: Dictionary = now[id]
		var col: Color = load("res://ui/turn_ui.gd").tone_col(t, "warn")
		var bring := func():
			var was: Vector2i = Reminders.bring(net, d)
			drag_flash(Reminders.dragging(net))
			if was.x < 0:
				map_note("No free square beside %s: drag %s there." % [str(d.by), str(d.name)], Callable(), 4.0)
			else:
				map_note("%s comes along with %s." % [str(d.name), str(d.by)], func():
					var tk: Dictionary = net.table_token(id)
					if not tk.is_empty():
						load("res://ui/hit_card.gd")._put_token(net, tk, was.x, was.y), 6.0)
		var free := func(): let_go(d)
		var f: Control = load("res://ui/turn_flash.gd").put(self, t, token_spot.bind(id), [{"key": "Grappled", "short": "%s is dragging %s" % [str(d.by), str(d.name)], "col": col}],
			[["Bring along ›", bring, true], ["Let go", free, false]], func(): return _drags.has(id))
		f.id = id
		_drags[id] = f

# Whom it holds and would drag along on its turn (core/reminders.gd drags).
func dragged(tk: Dictionary, at := Vector2i(-1, -1)) -> Array:
	var net = TableNet.running(get_tree()) if is_inside_tree() else null
	return Reminders.drags(net, Fight.entry(net.fight, str(tk.get("id", ""))), at) if net != null and net.in_fight() else []

# The DM's Let go (d: core/reminders.gd holds or dragging), with Undo. A monster that has walked off without
# the one it held gets the feet of dragging it back.
func let_go(d: Dictionary) -> void:
	var net = TableNet.running(get_tree())
	if net == null:
		return
	var back := 0
	if str(monster_turn.get("id", "")) == str(d.by_id) and Reminders.dragging(net).any(func(x): return str(x.id) == str(d.id)):
		back = int(monster_turn.get("drag", 0))
	Reminders.let_go(net, d)
	monster_turn["extra"] = int(monster_turn.get("extra", 0)) - back
	drag_flash(Reminders.dragging(net))
	var key = monster_turn.get("key")
	map_note("%s let go of %s." % [str(d.by), str(d.name)], func():
		Reminders.hold_again(net, d)
		if monster_turn.get("key") == key:
			monster_turn["extra"] = int(monster_turn.get("extra", 0)) + back
		if is_instance_valid(_canvas):
			_canvas.queue_redraw(), 6.0)
	_canvas.queue_redraw()

# In a player's Spirit Guardians: its speed is halved there. Not an NPC's: the caster may well spare them. And in a monster's
# of the other side ("m:…").
func in_spirits(tk: Dictionary) -> bool:
	var net = TableNet.running(get_tree()) if is_inside_tree() else null
	return net != null and net.spirits_on(tk).any(func(d): return not tk.has("npc") or str(d).begins_with("m:"))

# Feet a player's Slow takes off it now (2024's Weapon Mastery, core/fight.gd mast_put): 10, however
# many hits, or 0, and 10 for each other thing that slows (Ray of Frost: Fight.slows); Brutal Strike's 15; and half of ft (its best speed without one) for 2024's Stunning Strike
# it saved against, or Spirit Guardians round it.
func slowed_ft(tk: Dictionary, ft := -1) -> int:
	var net = TableNet.running(get_tree()) if is_inside_tree() else null
	if net == null or not net.in_fight():
		return 0
	var e := Fight.entry(net.fight, str(tk.get("id", "")))
	var half := 0
	# Its Exhaustion: 2014's level 2 halves its speed, 2024's takes 5 ft a level.
	var tired: int = DmCard.AttackMode.tired(e.get("conds", []))
	var y24: bool = Monsters.table_year() == "2024"
	if Fight.mast_by(e, "Daze").size() or load("res://core/lasting.gd").slow(e.get("conds", [])) != "" or in_spirits(tk) or (tired >= 2 and not y24):
		var all := ft if ft >= 0 else speed_feet(str(Monsters.of(tk).get("speed", "30")), false, is_prone(tk))
		half = all - all / 2
	return half + (5 * tired if y24 else 0) + (load("res://core/mastery.gd").SLOW_FT * Fight.slows(e)) + (load("res://core/mastery.gd").HAMSTRING_FT if Fight.mast_by(e, "Hamstring").size() else 0)

# The better of its walking and flying speed: a flier may fly on its turn (SRD 5.1 and 5.2: "all or part of
# its movement"), so an adult red dragon ("40 ft., climb 40 ft., fly 80 ft.") has 80, a stirge ("10 ft., fly
# 40 ft.") 40 (the SRD read, 2026-12-25: 200 blocks were held to their feet). best: swimming, climbing and
# burrowing too, for the DM's drag through water. walk: only on foot (crawling, standing up).
static func speed_feet(sp: String, best := false, walk := false) -> int:
	var all := RegEx.create_from_string("(\\d+)").search_all(sp)
	if all.is_empty():
		return 30
	var ft := int(all[0].get_string(1))
	if not walk:
		for m in RegEx.create_from_string("(?i)\\b(?:%s) (\\d+)" % ("fly|swim|climb|burrow" if best else "fly")).search_all(sp):
			ft = maxi(ft, int(m.get_string(1)))
	if ft < 10 and not (walk and ft > 0):  # (a Prone giant owl crawls and gets up by its feet, 5 ft; with none at all, by its best)
		for m in all:
			ft = maxi(ft, int(m.get_string(1)))
	return ft

# at: the square it goes to (step_cost).
func squares_left(tk: Dictionary, at := Vector2i(-1, -1)) -> int:
	return spare_squares(tk) / step_cost(tk, at)

# The same as its feet count them: crawling and dragging spend more for each square (step_cost), standing up
# half its speed (stand_up); all are in monster_turn.extra, over the squares it walked (moved).
func spare_squares(tk: Dictionary) -> int:
	return maxi(0, allowed_squares(tk) - (int(monster_turn.get("moved", 0)) + int(monster_turn.get("extra", 0)) if is_turn_of(tk) else 0))

# Prone in the fight.
func is_prone(tk: Dictionary) -> bool:
	var net = TableNet.running(get_tree()) if is_inside_tree() else null
	return net != null and net.in_fight() and "Prone" in DmCard._fight_conds(net, str(tk.get("id", "")))

# What a square costs it on its turn: more while it crawls or drags someone along (core/reminders.gd
# step_cost). own: by a move of its own off it (a legendary Pounce), the same.
func step_cost(tk: Dictionary, at := Vector2i(-1, -1), rough := false, own := false) -> int:
	if not is_turn_of(tk) and not own:
		return 2 if rough else 1
	var net = TableNet.running(get_tree()) if is_inside_tree() else null
	return Reminders.step_cost(net, Fight.entry(net.fight, str(tk.id)), goes_slow(tk), at, rough) if net != null else (2 if rough else 1)

# It walked that many squares, to at, rough of them on rough ground. drag: the squares that dragging cost since they were
# last together.
func _walked(tk: Dictionary, steps: int, at: Vector2i, rough := 0) -> void:
	var cost := (steps - rough) * step_cost(tk, at) + (rough * step_cost(tk, at, true) if rough > 0 else 0)
	monster_turn["extra"] = int(monster_turn.get("extra", 0)) + cost - steps
	monster_turn.moved = int(monster_turn.moved) + steps
	var more := cost - rough - steps * (2 if goes_slow(tk) else 1)
	if more > 0:
		monster_turn["drag"] = int(monster_turn.get("drag", 0)) + more

# Standing up: half its walking speed, in feet (rounded down, both years) and in the squares it takes off the
# turn. Up again, a dragon has the rest of its flying speed.
func stand_feet(tk: Dictionary) -> int:
	var ft := speed_feet(str(Monsters.of(tk).get("speed", "30")), false, true)
	return maxi(0, ft - slowed_ft(tk, ft)) / 2

func stand_squares(tk: Dictionary) -> int:
	return ceili(float(stand_feet(tk)) / maxi(1, MP.feet(current())))

# A Prone monster gets up on its turn, for half its speed; tapped again (back), it's down with its feet back.
func stand_up(tk: Dictionary, back := false) -> bool:
	var net = TableNet.running(get_tree()) if is_inside_tree() else null
	if net == null or not is_turn_of(tk):
		return false
	var n := stand_squares(tk)
	if back:
		if int(monster_turn.get("stood", -1)) < 0:
			return false
		monster_turn["extra"] = maxi(0, int(monster_turn.get("extra", 0)) - int(monster_turn.stood))
		monster_turn.erase("stood")
	else:
		if not is_prone(tk) or n <= 0 or spare_squares(tk) < n:  # (held: no feet to spend)
			return false
		monster_turn["extra"] = int(monster_turn.get("extra", 0)) + n
		monster_turn["stood"] = n
	net.fight_op({"op": "cond", "id": str(tk.id), "n": "Prone", "on": back, "left": -1})
	_canvas.queue_redraw()
	return true

# Down by choice: no action, no movement (both years; 2024 not at Speed 0). back: up again, before it has moved on.
func drop_prone(tk: Dictionary, back := false) -> void:
	var net = TableNet.running(get_tree()) if is_inside_tree() else null
	if net == null or not is_turn_of(tk) or is_prone(tk) != back:
		return
	if back:
		monster_turn.erase("dropped")
	else:
		monster_turn["dropped"] = int(monster_turn.get("moved", 0))
		monster_turn.erase("stood")
	net.fight_op({"op": "cond", "id": str(tk.id), "n": "Prone", "on": not back, "left": -1, "own": true})
	_canvas.queue_redraw()

# ---------- opportunity attacks (the user's pick A, 2026-12-11: mockups/shots/app/opp-attack-options.jpg) ----------
# "when a oppurtunity attack is able to happen, stop the drag for whoever is doing it, and then show
# the option to use it, if they click yes, rolls happen, if they click no, then let them continue
# dragging and moving, still with in the allowed area". Your own token on your turn, or the DM's
# monster on its turn, leaving an enemy's reach by its own move (not a teleport, not after a
# Disengage): it stops on the last square in reach and the enemy's device is asked; the next drag
# waits for the answer (or OPP_WAIT_MS; the DM's note has Go on, for a player who answers out loud).
const OPP_WAIT_MS := Opp.WAIT_MS
var _opp_wait := {}  # {mover_id, mover, me, at, sq, asks: {id: {foe_id, foe}}}: the answers still to come
var _opp_used := {}  # foe id → the round its reaction went (as this device heard it first; till its turn)
var _opp_done := {}  # {mover_id, at, foes}: answered (or not asked); leaving from there again isn't asked

# Flyby ("when it flies out of an enemy's reach": not while it's Prone) and 2024's Agile: no opportunity attack.
func slips_by(tk: Dictionary) -> bool:
	return Opp.slips_by(TableNet.running(get_tree()) if is_inside_tree() else null, tk, tk.get("me", false))

# Every enemy whose reach it leaves at the earliest step: {s, at (the last square in reach), foes:
# [{foe, dev}]} (two goblins either side: both are asked), or {}. s counts the steps from was.
# steps: the walk's own squares after was (walk_into_reach's way round), else straight, diagonal
# first. own_move: a monster's move off its turn that is still its own (a legendary Pounce's "moves
# up to half its Speed"), which draws opportunity attacks as on its turn.
func _opp_check(tk: Dictionary, was: Vector2i, to: Vector2i, steps: Array = [], own_move := false) -> Dictionary:
	_opp_quiet = []
	var net = TableNet.running(get_tree()) if is_inside_tree() else null
	var me_i := _token_index(str(tk.get("id", "")))
	if net == null or not net.in_fight() or was == to or me_i < 0 or _bench().has(me_i):
		return {}
	var mine: bool = tk.get("me", false) and Opp.my_walk(net)
	var turn := is_turn_of(tk)
	var mon: bool = net.is_dm() and (turn or own_move) and token_jump_now().is_empty() and not (turn and monster_turn.get("disengage", false) == true)
	if not (mine or mon):
		return {}
	var got := Opp.leaving(net, current(), tk, was, to, _opp_how(tk, mon).merged({"mine": mine, "steps": steps, "hides": _fog_hides, "ground": footing.bind(tk, to),
		"done": (_opp_done.get("foes", []) if str(_opp_done.get("mover_id", "")) == str(tk.get("id", "")) and _opp_done.get("at") == was else []) + (Opp.let_go(net, tk, was) if mine else [])}, true))  # (let go upright, and the phone turned)
	_opp_quiet = got.quiet
	return got.stop

# What this screen knows of who may make one (core/opp.gd able), for the question and the stripes alike.
func _opp_how(tk: Dictionary, mon: bool) -> Dictionary:
	return {"mine": not mon, "mon": mon, "used": _opp_used, "hid": _hid_n(tk) if not mon else 0, "down": _player_down}

# The foes whose reach my token just left without my seeing them (the fog, the dark, hidden by the DM): the DM is asked
# as ever, but my move isn't stopped and nothing here says so (a review, 2026-12-25: "You're leaving Grik's reach").
var _opp_quiet := []  # [{s, foe, dev}]

func _opp_hush(tk: Dictionary) -> void:
	var net = TableNet.running(get_tree()) if is_inside_tree() else null
	for f in _opp_quiet if net != null else []:
		Opp.ask(net, tk, f, true)
	_opp_quiet = []

func _opp_reacted(net, o: Dictionary) -> bool:
	return Opp.reacted(net, o, _opp_used)

func _opp_reach(o: Dictionary) -> int:
	return Opp.reach(TableNet.running(get_tree()) if is_inside_tree() else null, o, MP.feet(current()))

# "Eri", "Eri and Ann", "Eri, Ann and Sela".
static func _names(list: Array) -> String:
	if list.size() <= 1:
		return str(list[0]) if list.size() else ""
	return ", ".join(list.slice(0, -1)) + " and " + str(list[-1])

func _opp_send(tk: Dictionary, opp: Dictionary) -> void:
	var net = TableNet.running(get_tree())
	var mover := str(tk.get("name", "?"))
	var me: bool = tk.get("me", false)
	var sq := Vector2i(int(tk.c), int(tk.r))
	_opp_done = {"mover_id": str(tk.get("id", "")), "at": sq, "foes": []}
	if me:
		net.opp_walk = {}  # the phone turned while it waited upright: this question takes that one's place
	var asks := {}
	var away := []
	var no_phone := []
	for f in opp.foes:
		var o: Dictionary = f.foe
		var foe := str(o.get("name", "?"))
		if str(f.dev) == "":
			no_phone.append(foe)  # a token with no phone: asked out loud
			_opp_done.foes.append(str(o.get("id", "")))
			continue
		if not net.device_here(str(f.dev)):
			# Their phone is away (asleep, another app; gone, their token is in "Not here"): no
			# question that would go nowhere; it's asked out loud, and the next drag goes on.
			away.append(foe)
			_opp_done.foes.append(str(o.get("id", "")))
			continue
		asks[Opp.ask(net, tk, f)] = {"foe_id": str(o.get("id", "")), "foe": foe}
	var out_loud := ""
	if away.size():
		out_loud = ("The DM's device is away: ask out loud, then drag on." if me
			else "%s's phone is away: ask out loud, then drag on." % _names(away))
	if no_phone.size():
		out_loud = ("%s %s no phone here: ask out loud, then drag on." % [_names(no_phone), "has" if no_phone.size() == 1 else "have"]) + ((" " + out_loud) if out_loud != "" else "")
		away.append_array(no_phone)
	if asks.is_empty():
		map_note(("You're leaving %s's reach (an opportunity attack?). " % _names(away) if me else "%s is leaving %s's reach (an opportunity attack?). " % [mover, _names(away)]) + out_loud, Callable(), 8.0)
		return
	_opp_wait = {"mover_id": str(tk.get("id", "")), "mover": mover, "me": me, "at": Time.get_ticks_msec(), "sq": sq, "asks": asks, "key": net._turn_key()}
	var foes := _names(asks.values().map(func(x): return str(x.foe)))
	if me:
		map_note(("You're leaving %s's reach: the DM may make an opportunity attack. Waiting…" % foes) + ((" " + out_loud) if out_loud != "" else ""), Callable(), OPP_WAIT_MS / 1000.0)
		_opp_note = _note_node
	else:
		map_note(("%s is leaving %s's reach. Waiting for %s: an opportunity attack?" % [mover, foes, foes]) + ((" " + out_loud) if out_loud != "" else ""), _opp_go_on, OPP_WAIT_MS / 1000.0, "Go on")

# No more waiting (the DM's Go on, for an answer out loud; or no answer in time): on it goes, and
# leaving from that square isn't asked again.
func _opp_go_on() -> void:
	if _opp_wait.is_empty():
		return
	if str(_opp_done.get("mover_id", "")) == str(_opp_wait.mover_id) and _opp_done.get("at") == _opp_wait.sq:
		for x in _opp_wait.asks.values():
			_opp_done.foes.append(str(x.foe_id))
	_opp_wait = {}

# My own question still open at ↺ Reset, or as that turn ends: nothing to wait for any more, and its note goes.
var _opp_note: Control

func _opp_over() -> void:
	if not _opp_wait.get("me", false):
		return
	_opp_wait = {}
	if is_instance_valid(_opp_note):
		_opp_note.queue_free()

# Who it's still waiting for: "the DM" (my own move), or the players' names.
func _opp_waiting_for() -> String:
	return "the DM" if _opp_wait.get("me", false) else _names(_opp_wait.get("asks", {}).values().map(func(x): return str(x.foe)))

func _opp_answered(a: Dictionary) -> void:
	var id := str(a.get("id", ""))
	if _opp_wait.is_empty() or not _opp_wait.asks.has(id):
		return
	var net = TableNet.running(get_tree())
	var ask: Dictionary = _opp_wait.asks[id]
	_opp_wait.asks.erase(id)
	var yes: bool = a.get("yes", false)
	if yes and net != null:
		_opp_used[str(ask.foe_id)] = str(net.fight.get("round", ""))
	if str(_opp_done.get("mover_id", "")) == str(_opp_wait.mover_id) and _opp_done.get("at") == _opp_wait.sq:
		_opp_done.foes.append(str(ask.foe_id))
	var said: String
	if _opp_wait.me:
		said = Opp.said_me(net, str(ask.foe), yes, U.truthy(a.get("steed")))
	else:
		said = ("%s makes an opportunity attack on %s." if yes else "%s lets %s go.") % [str(ask.foe), str(_opp_wait.mover)]
	if _opp_wait.asks.is_empty():
		_opp_wait = {}
		map_note(said + " Carry on.", Callable(), 4.0)
	else:
		map_note(said + " Still waiting for %s." % _opp_waiting_for(), _opp_go_on if not _opp_wait.me else Callable(), OPP_WAIT_MS / 1000.0, "Go on")
		_opp_note = _note_node

# Its squares this turn: its speed, once more for each Dash on its card (ui/dm_card.gd move_line).
func allowed_squares(tk: Dictionary, best := false) -> int:
	return speed_squares(tk, best) * (1 + (int(monster_turn.get("dash", 0)) if is_turn_of(tk) else 0))

# The monster at index i walks into reach of token j (core/fight.gd approach), a square at a
# time so everyone can follow it. {moved (squares), reached, far (squares left between them)}.
# budget: squares it may move off its turn (a legendary action's "moves up to half its Speed").
var _walking := false  # a walk under way (a second Move tapped meanwhile waits for none)

func walk_into_reach(i: int, j: int, reach: int, budget := -1) -> Dictionary:
	var toks := _tokens()
	var bench := _bench()
	if i < 0 or j < 0 or i >= toks.size() or j >= toks.size() or bench.has(i) or bench.has(j) or _walking:
		return {"moved": 0, "reached": false, "far": -1}
	var tk: Dictionary = toks[i]
	# Stopped last time as it left someone's reach: it waits for their answer, as a drag does.
	if not _opp_wait.is_empty() and str(tk.get("id", "")) == str(_opp_wait.mover_id):
		if Time.get_ticks_msec() - int(_opp_wait.at) < OPP_WAIT_MS:
			return {"moved": 0, "reached": reaches(tk, toks[j], reach), "far": DmCard.gap(tk, toks[j], self), "waiting": _opp_waiting_for()}
		_opp_go_on()
	var rect := func(x: Dictionary) -> Rect2i: return Rect2i(int(x.get("c", 0)), int(x.get("r", 0)), _span(x), _span(x))
	var others := []
	var here := []
	for k in toks.size():
		if k == i or bench.has(k):
			continue
		others.append(rect.call(toks[k]))
		here.append(toks[k])
	# Not through a player's square (core/footing.gd: two sizes apart, it may), and rough ground costs double. One that
	# flies has only the squares closed: a doorway with somebody in it is no way over.
	var foot := Footing.of(TableNet.running(get_tree()) if is_inside_tree() else null, current(), tk, here)
	if way_of(tk) == "" and Footing.monster_flies(tk, is_prone(tk)):
		foot = {"shut": foot.get("shut", {})}
	foot = Footing.priced(foot, step_cost(tk, Vector2i(-1, -1), false, budget >= 0), step_cost(tk, Vector2i(-1, -1), true, budget >= 0))
	var g: Dictionary = current().get("grid", {})
	var walls: Array = Walls.of(current())
	# Through doors: a shut one opens as it gets there (the user, 2026-12-10), on every screen; not a
	# locked one, and a beast or an ooze opens none (no hands).
	var from := Vector2i(int(tk.c), int(tk.r))
	var target: Dictionary = toks[j]
	var goal: Rect2i = rect.call(target)
	var cols := int(g.get("across", 0))
	var rows := int(g.get("down", 0))
	var opens := opens_doors(tk)
	var sq := spare_squares(tk) if budget < 0 else budget
	var res := Fight.approach(from, _span(tk), goal, reach, [], others, cols, rows, sq, walls, SpellWalls.shuns(TableNet.running(get_tree()) if is_inside_tree() else null, current()), opens, false, foot)
	# A locked door in the way (for a bear, any shut one): it bashes it, its action (the user,
	# 2026-12-10: "some enemies could Bash open the door (a Str DC check), same for some larger
	# animals, bears"; core/checks.gd), when that gets it there, or closer than the way round.
	if not res.reached and Checks.can_bash(tk):
		var res2 := Fight.approach(from, _span(tk), goal, reach, [], others, cols, rows, sq, walls, SpellWalls.shuns(TableNet.running(get_tree()) if is_inside_tree() else null, current()), true, true, foot)
		var n := _span(tk)
		var after := func(x: Dictionary) -> int:  # squares between them where its walk ends
			var e: Vector2i = x.path[x.path.size() - 1] if x.path.size() else from
			return maxi(maxi(0, maxi(goal.position.x - (e.x + n - 1), e.x - (goal.end.x - 1))), maxi(0, maxi(goal.position.y - (e.y + n - 1), e.y - (goal.end.y - 1))))
		if res2.reached or int(after.call(res2)) < int(after.call(res)):
			res = res2
	var path: Array = res.path
	# Leaving a player's reach on the way (its own move: on its turn, or a legendary Pounce): it
	# stops on the last square in reach and they're asked, as when the DM drags it (_drop).
	var opp := _opp_check(tk, from, path[path.size() - 1], path, budget >= 0) if path.size() else {}
	if not opp.is_empty():
		path = path.slice(0, int(opp.s) - 1)
	# The doors on the way, by where they are (the list may change under a walk: a host's walls).
	var plan := []
	for d in res.get("doors", []):
		if int(d[1]) < walls.size():
			plan.append([int(d[0]), walls[int(d[1])].a, walls[int(d[1])].b])
	var info := {"opened": 0}
	_walking = true
	var went := 0
	# After each wait the token is found again by its id: the table's list may have come anew
	# meanwhile (a DM at someone else's table; Antigravity's review, 2026-12-11), and steps taken on
	# the old one were lost (the monster snapped back).
	for k in path.size():
		var held := await _door_steps(tk, plan, k, opens, info)
		tk = _fresh(tk)
		if not held:
			break
		tk.c = path[k].x
		tk.r = path[k].y
		went = k + 1
		if is_turn_of(tk):
			_walked(tk, 1, path[k], int(Walls.nogo_hits(foot.get("rough", {}), path[k], _span(tk))))  # a step at a time: right while the DM picks at a door
			trail_add(tk)
		_canvas.queue_redraw()
		await get_tree().create_timer(0.14).timeout
		if not is_inside_tree():
			break
		tk = _fresh(tk)
	if went == path.size() and opp.is_empty() and is_inside_tree():
		await _door_steps(tk, plan, path.size(), opens, info)  # the door its attack goes through
		tk = _fresh(tk)
	_walking = false
	if went:
		_changed()
	target = _fresh(target)
	var out := {"moved": went, "reached": reaches(tk, target, reach), "far": DmCard.gap(tk, target, self), "doors": int(info.opened)}
	if info.has("bash"):
		out["bash"] = info.bash
	if not opp.is_empty() and went == path.size() and is_inside_tree():
		out["opp"] = _names(opp.foes.map(func(x): return str(x.foe.get("name", "?"))))
		out["left"] = maxi(0, budget - Walls.path_cost(path, _span(tk), foot)) if budget >= 0 else -1
		_opp_send(tk, opp)
	return out

# A token found again by its id in the map's list now (the list may be new after a wait); itself
# when it has no id or is gone.
func _fresh(x: Dictionary) -> Dictionary:
	var id := str(x.get("id", ""))
	if id == "":
		return x
	for y in _tokens():
		if y is Dictionary and str(y.get("id", "")) == id:
			return y
	return x

# The doors before step k of a monster's walk (plan: [[k, a, b]…]): a shut one opens; a locked one
# (for a beast, any) it bashes: the roll, then the DM's pick (ui/door_card.gd), the dice's answer
# ticked. One bash a turn (it's its action). False: it stops here (the door held, or a second one).
func _door_steps(tk: Dictionary, plan: Array, k: int, opens: bool, info: Dictionary) -> bool:
	for d in plan:
		if int(d[0]) != k:
			continue
		var walls: Array = Walls.of(current())
		var wi := Checks.find_door(walls, d[1], d[2])
		if wi < 0:
			return false
		var w: Dictionary = walls[wi]
		if w.get("open", false) == true:
			continue
		var mid := Vector2(int(tk.c), int(tk.r)) + Vector2.ONE * _span(tk) / 2.0
		if opens and Checks.door_state(w, mid) in ["shut", "mine"]:
			Checks.apply(w, "burst")  # it opens it (a bolt on its own side, slid back)
			info.opened = int(info.opened) + 1
			walls_saved()
			continue
		if info.has("bash"):
			return false
		var c := Checks.of("bash_door")
		var r := Checks.roll_monster(tk, c, Checks.dc(w, c), -1, DmCard._fight_conds(TableNet.running(get_tree()), str(tk.get("id", ""))))
		var was := Checks.door_was(w)
		_changed()  # the steps so far, for every screen: the monster stands at the door it bashes
		var hand := DiceHand.new()
		for n in r.dice:
			hand.add(20, int(n))
		hand.fly_monster(get_tree(), str(tk.get("id", "")), "Bashes the door")
		await hand.wait()  # (3D dice, when the DM picked them)
		if not is_inside_tree():
			return false
		var pt = TableNet.play_test(get_tree())  # its monsters on Auto: the dice say, nobody's asked
		var ok: bool = r.ok if pt != null and pt.foes_auto else await DoorCard.dm_bash(self, tk, w, r)
		info["bash"] = {"ok": ok, "dice": r.ok, "total": int(r.total), "dc": int(r.dc), "sum": Checks.sum_said(r)}
		_bash_said(tk, d, r, ok, was, c, Walls.secret_shut(w, Walls.door_tex(current())))
		if not ok or not is_inside_tree():
			return false
		walls = Walls.of(current())  # found again: the DM's pick took a while
		wi = Checks.find_door(walls, d[1], d[2])
		if wi < 0:
			return false
		Checks.apply(walls[wi], "burst")
		walls_saved()
	return true

# The bash in the history: the roll, what the DM picked ("the DM's call" when it isn't the dice's),
# the DC on the DM's screen, an Undo there.
func _bash_said(tk: Dictionary, d: Array, r: Dictionary, ok: bool, was: Dictionary, c: Dictionary, hush := false) -> void:
	var net = TableNet.running(get_tree()) if is_inside_tree() else null
	if net == null or net.role == "":
		return
	var e := {"k": "check", "who": str(tk.get("name", "")), "art": str(tk.get("art", "")), "what": str(c.get("name", "Bash the door")), "a": d[1], "b": d[2],
		"total": int(r.total), "dc": int(r.dc), "ok": r.ok == true, "call": ok, "d": int(r.d), "said": str(c.get("ok", "")) if ok else str(c.get("fail", "")),
		"cost": "action", "at": Time.get_unix_time_from_system(),
		"rolls": [load("res://ui/combat_log.gd").d20("Strength", int(r.d), int(r.total), "DC %d" % int(r.dc), false, true)]}  # a monster's dice: the DM's
	if ok:
		e["was"] = was
	elif hush:
		e["dm_only"] = true  # a secret door that held: the players don't know it's there
	net.log_put(e)

# Whether a monster opens doors on its walk: not a beast or an ooze (a wolf has no hands).
static func opens_doors(tk: Dictionary) -> bool:
	var ty := str(Monsters.of(tk).get("type", "")).to_lower()
	return not (ty.begins_with("beast") or ty.begins_with("ooze"))

# Whether token a reaches token b (reach: squares) with no wall, window or shut door between them
# (core/walls.gd reach_line): a monster in reach across a wall isn't (the user, 2026-12-10), nor across a wall spell, as for a player's.
func reaches(a: Dictionary, b: Dictionary, reach: int) -> bool:
	var ra := Rect2i(int(a.get("c", 0)), int(a.get("r", 0)), _span(a), _span(a))
	var rb := Rect2i(int(b.get("c", 0)), int(b.get("r", 0)), _span(b), _span(b))
	return Walls.in_reach(Walls.sight_walls(current(), "aim"), ra, rb, reach)

func _monster_turn(net) -> void:
	if net == null or not net.in_fight() or not net.is_dm() or not is_visible_in_tree() or not _table_map(current()):
		return
	var f: Dictionary = net.fight
	if int(f.get("round", 0)) <= 0:
		return
	var key := "%s:%d:%s" % [str(f.get("id", "")), int(f.round), str(f.get("cur", ""))]
	if key == _turn_seen:
		return
	_turn_seen = key
	_sync_turn()
	var e := Fight.entry(f, str(f.cur))
	if e.is_empty():
		return
	# The next one's token is picked; a card asked for by its Card chip closes (card_by_button: with the
	# list beside the map the card waits for the chip, the user's test, 2026-12-20).
	card_for = ""
	# A play test's party has cards of its own, and a monster on Auto needs none: the map keeps its room.
	var pt = TableNet.play_test(get_tree())
	if pt != null and pt.plays(str(e.get("dev", ""))):
		if _sel >= 0:
			_sel = -1
			_show_token_bar()
		return
	var toks := _tokens()
	if _card_kept != "":
		_sel = _token_index(_card_kept)
		_card_kept = ""
		if _sel >= 0:
			_show_token_bar()
			_canvas.queue_redraw()
			return
	if str(e.get("dev", "")) != "":
		# A player's turn: their card (the user's idea, 2026-12-09: the card follows the turn).
		for i in toks.size():
			if str(toks[i].get("id", "")) == str(e.id) or (str(toks[i].get("owner", "")) == str(e.dev) and str(e.dev) != ""):
				_sel = i
				_show_token_bar()
				_canvas.queue_redraw()
				return
		return
	for i in toks.size():
		if str(toks[i].get("id", "")) == str(e.id):
			# Its card comes up (the user's yes, 2026-12-18), beside the turn order whose row has its
			# attacks (ui/turn_ui.gd _turn_panel, the user's pick B, 2026-12-19).
			_sel = i
			_show_token_bar()
			_canvas.queue_redraw()
			var st := DmCard._state(self, toks[i])
			st.erase("nobody")  # last turn's Nobody on purpose: this turn's roll asks again (DmCard.no_target)
			# Nobody to ask about with no players on the map (the DM alone, setting up).
			var players := toks.any(func(x): return x.get("me", false) or str(x.get("owner", "")) != "")
			# Nobody picked yet: the nearest player in its reach, if there's one (the user's pick B,
			# 2026-12-19: "the nearest in reach is picked already"; tap another to change).
			if str(st.target) == "" and players:
				var j := nearest_in_reach(i)
				if j >= 0:
					aim(i, j)
					st = DmCard._state(self, toks[i])
					_show_token_bar()  # its card, built above, says who now
			# Nobody in reach: its name chips are in the list's row or on its card (the UI audit #1, the
			# user's pick C, 2026-12-20; no pop-up, and no Settings switch for one).
			return

# The player nearest token i, in its reach with nothing between them (not one fighting in another
# room's fight, not off the map, not down at 0 HP), or -1.
func nearest_in_reach(i: int) -> int:
	var toks := _tokens()
	if i < 0 or i >= toks.size():
		return -1
	var me: Dictionary = toks[i]
	var reach: int = DmCard.reach_squares(Monsters.of(me))
	var bench := _bench()
	var net = TableNet.running(get_tree()) if is_inside_tree() else null
	var away: Dictionary = net.elsewhere_ids(str(me.get("id", ""))) if net != null else {}
	var best := -1
	var best_far := 9999
	for j in toks.size():
		var x: Dictionary = toks[j]
		if j == i or bench.has(j) or away.has(str(x.get("id", ""))) or not (x.get("me", false) or str(x.get("owner", "")) != ""):
			continue
		if _player_down(x) != "":
			continue
		var far := DmCard.gap(me, x, self)
		if far >= 0 and far <= reach and far < best_far and reaches(me, x, reach):
			best = j
			best_far = far
	return best

func _net_changed() -> void:
	if not is_inside_tree():
		return
	var net = TableNet.running(get_tree())
	# Someone asks to join: the host sees it at once.
	if net != null and net.role == "host" and net.waiting().size() and not _table_open:
		_table_menu()
	elif _table_open and _table_joining and net != null and net.role == "guest" and str(net.status).begins_with("At "):
		_close_table()  # let in: the map and its turn order, not the menu
	elif _table_open:
		_table_menu()
	_put_bar(_bar.get_index() if is_instance_valid(_bar) else -1)
	LootPage.follow(self)  # no longer the DM (the host gave it to someone else): the loot page shuts
	NpcPage.follow(self)  # and the NPCs
	if not _table_open:
		_check_table_year()

# A player's sheet changed (their hit points): the DM's open card shows it, unless a roll is being typed.
# Someone showed or hid arrows: redraw now, the button lit or not, and again when a player's
# 5 seconds are up.
func _net_aims_shown() -> void:
	if not is_inside_tree():
		return
	_rebuild_bar()
	_canvas.queue_redraw()
	mark_3d_dirty()
	var net = TableNet.running(get_tree())
	if net != null and net.aim_show_until > 0:
		get_tree().create_timer(maxf(0.1, (net.aim_show_until - Time.get_ticks_msec()) / 1000.0 + 0.1)).timeout.connect(func():
			if is_inside_tree():
				_rebuild_bar()
				_canvas.queue_redraw()
				mark_3d_dirty())

func _net_sheets_changed() -> void:
	if is_instance_valid(_canvas):
		_canvas.queue_redraw()  # a player down at 0 HP, or up again (_player_down)
	mark_3d_dirty()
	if not is_inside_tree() or _sel < 0 or _sel >= _tokens().size():
		return
	var st: Dictionary = card_state.get(str(_tokens()[_sel].get("id", "")), {})
	if str(st.get("target_dev", "")) == "":
		return
	# Only the target line's text changes (HP after a hit): the card stays as it is, a roll
	# being typed included.
	var tl = get_meta("target_label") if has_meta("target_label") else null
	if is_instance_valid(tl) and tl is Label and tl.has_meta("redo"):
		tl.text = str((tl.get_meta("redo") as Callable).call())
	elif int(st.get("typing", -1)) < 0:
		_show_token_bar()

# The DM: a Darkness and a spell's light meet, and the rules end one of them (core/spell_light.gd clashes).
func _clash_note(c: Dictionary) -> void:
	var net = TableNet.running(get_tree()) if is_inside_tree() else null
	if net == null or not net.is_dm() or not is_same(current(), net.host_rec()):
		return
	var said: Array = load("res://core/spell_light.gd").said(c)
	map_note(said[0], func(): net.clash_end(c), net.CLASH_SECS, said[1], true)

func _clashes_changed() -> void:
	_canvas.queue_redraw()
	mark_3d_dirty()

func _net_map_changed() -> void:
	if not is_inside_tree():
		return
	var net = TableNet.running(get_tree())
	if net != null and net.role != "" and net.shared_file != "" and not (_peek and (net.role == "host" or net.is_dm())):
		_which = net.shared_file  # a guest sees the table's map; a host the one the DM put up
	refresh()
	if _table_open:
		_table_menu()
	elif _moves_open:
		_moves_pop()
	elif _view_open:
		_view_pop()

# The DM: "Call for a save" for anything (a trap, a fall), outside a fight too (ui/save_call.gd).
func _close_table() -> void:
	_table_open = false
	_table_joining = false
	_close_pop()

# The fight's end (ui/turn_ui.gd _end_fight, the UI audit #8, the user's pick B, 2026-12-20: before,
# the table menu's "Clear all targets (the fight is over)"): who aims at whom goes. only: the ended
# fight's token ids, with another fight still waiting (the party split: its aims stay); empty: all.
# What it was, for the banner's Undo (aims_back).
func clear_targets(only := {}) -> Dictionary:
	var was := {}
	for x in _tokens():
		var id := str(x.get("id", ""))
		if not only.is_empty() and not only.has(id):
			continue
		if str(x.get("target", "")) != "" or x.has("aims_was"):
			was[id] = [str(x.get("target", "")), x.get("aims_was")]
		if str(x.get("target", "")) != "":
			x["target"] = ""
		x.erase("aims_was")  # a downed monster healed later doesn't take up this fight's aim
	_changed()
	var net = TableNet.running(get_tree())
	if net != null and not net.aims_now() in ["", "all"]:  # (All targets is the DM's switch: it stays as they left it)
		net.show_aims("")
	_canvas.queue_redraw()
	return was

# The banner's Undo after End: the targets back, on the tokens still here that aim at nobody since.
func aims_back(was: Dictionary) -> void:
	for x in _tokens():
		var id := str(x.get("id", ""))
		if id == "" or not was.has(id) or str(x.get("target", "")) != "":
			continue
		x["target"] = str(was[id][0])
		if was[id][1] != null:
			x["aims_was"] = was[id][1]
	_changed()
	_canvas.queue_redraw()

# This map is its DM's: at the table, or the DM's screen with no table running.
func _dm_rules() -> bool:
	var net = TableNet.running(get_tree())
	return net.is_dm() if net != null and net.role != "" else TableNet.is_dm_profile(ch)

# A test party on this map (core/play_test.gd): its window, or its cards hidden and shown while it's on.
func _play_test() -> void:
	var pt = TableNet.play_test(get_tree())
	if pt == null:
		load("res://ui/play_test.gd").open(self)
	elif is_instance_valid(pt.bar):
		pt.bar.folded = not pt.bar.folded
		pt.bar.refresh()
	else:
		pt._find_map()

func _open_house() -> void:
	load("res://ui/house_rules.gd").open(get_tree(), t, TableNet.get_net(get_tree()))

# The table's rules, in the Table menu: a line of what's on, and the House rules window
# (ui/house_rules.gd), where the DM sets them. The players can open it too, to read.
func _house_rules(net) -> Control:
	var ed: String = net.house_rule("rules")
	var sub := K.L(load("res://core/house.gd").line(net) + ("" if ed == "own" else ". Everyone plays %s" % ed), t.fb, 12, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})
	var p := K.P({"fill": Color(t.accent, 0.05), "radius": 10, "border": Color(t.accent, 0.25), "bw": 1.0},
		K.HB(8, [K.expand(K.VB(0, [K.L("House rules", t.fb, 15, t.text), sub])), K.center_v(K.icon("chevron", t.accent, 14))]), [10, 8, 10, 8])
	p.name = "HouseRulesRow"
	K.on_tap(p, func():
		_close_table()
		_open_house())
	return p

# A heart for a moment with no fight on (the player's bar only shows in one), and the saved nights, at a
# table and after it.
func _moment_row(net) -> Control:
	return Moments.row(t, func():
		_close_table()
		Moments.open(get_tree(), t, net))

func _nights_row(net) -> Control:
	return Nights.row(t, net, ch, func():
		_close_table()
		Nights.open(get_tree(), t, net, ch))

func _table_menu() -> void:
	var net = TableNet.get_net(get_tree())
	_net_hook(net)
	var v := K.VB(8)
	var row := func(name: String, sub: String, btns: Array) -> Control:
		var r := K.HB(8, [K.expand(K.VB(0, [K.L(name, t.fb, 15, t.text), K.L(sub, t.fb, 12, t.text2)]))])
		for b in btns:
			r.add_child(K.center_v(b))
		return K.P({"fill": Color(t.accent, 0.05), "radius": 10, "border": Color(t.accent, 0.25), "bw": 1.0}, r, [10, 6, 8, 6])
	var small := func(text: String, fn: Callable, gold := true) -> Control:
		return _chip(K.L(text, t.fb, 13, t.bg.fill2 if gold else t.text), fn, gold)
	match str(net.role):
		"host":
			v.add_child(K.L("Hosting: " + str(net.table_name), t.fh, 19, t.text))
			for w in TablePanel.waiting(net, t):
				v.add_child(w)
			v.add_child(K.L("AT THE TABLE", t.fb, 11, t.accent))
			for pl in net.players():
				var who := K.L("● %s%s%s%s" % [pl.name, (" · %s" % pl.device) if str(pl.device) != "" else "", " · host" if pl.get("host", false) else "", " · away" if pl.get("away", false) else ""], t.fb, 14, t.text)
				who.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				var pid := str(pl.get("id", ""))
				var tag: Control
				if pl.get("dm", false):
					tag = K.P({"fill": Color(t.accent, 0.9), "radius": 12}, K.L("DM", t.fb, 12, t.bg.fill2), [10, 3, 10, 3])
				elif TableNet.is_tester(pid):
					tag = K.L("test party", t.fb, 12, t.text2)
				else:
					tag = small.call("Make DM", func(): net.make_dm(pid), false)
					if pid == TableNet.last_dm():
						# DM last time: underlined, for the host to tap again (not made DM by itself).
						var line := K.drawn(Vector2(10, 2), func(c: Control):
							c.draw_line(Vector2(0, 1), Vector2(c.size.x, 1), t.accent, 1.5 * K.S))
						tag = _chip(K.VB(1, [K.L("Make DM", t.fb, 13, t.accent), line]), func(): net.make_dm(pid))
						tag.tooltip_text = "DM last time"
				v.add_child(K.HB(8, [who, K.center_v(tag)]))
			v.add_child(K.L("The DM adds monsters and moves any token; the others move their own. Not on the list? This device is %s." % (TableNet.my_address() if TableNet.my_address() != "" else "not on a Wi-Fi"), t.fb, 12, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
			v.add_child(_house_rules(net))
			v.add_child(_moment_row(net))
			v.add_child(_nights_row(net))
			v.add_child(K.HB(8, [small.call("Stop hosting", func():
				net.stop()
				_close_table()
				refresh(), false),
				small.call("Forget players", func():
					TableNet.forget_known()
					net.say("left", "Forgotten: everyone asks to join again next time.", 4), false)]))
		"guest":
			if not str(net.status).begins_with("At "):
				_table_joining = true
			v.add_child(K.L(str(net.status), t.fh, 18, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
			if net.players().size():
				v.add_child(K.L("AT THE TABLE", t.fb, 11, t.accent))
				for pl in net.players():
					v.add_child(K.L("● %s%s%s%s%s" % [pl.name, (" · %s" % pl.device) if str(pl.device) != "" else "", " · DM" if pl.get("dm", false) else "", " · host" if pl.get("host", false) else "", " · away" if pl.get("away", false) else ""], t.fb, 14, t.text))
			v.add_child(_house_rules(net))
			v.add_child(_moment_row(net))
			v.add_child(_nights_row(net))
			v.add_child(small.call("Leave the table", func():
				net.stop()
				_close_table()
				refresh(), false))
		_:
			v.free()  # not at a table: the list of tables is its own box (this one was left behind each time)
			v = TablePanel.join_list(net, ch, t, _save_for_net, func():
				refresh()
				_table_menu())
			v.add_child(_nights_row(net))
	_pop(v, Vector2(12, 52), 720.0)
	_table_open = true
	var node := _pop_node
	node.tree_exiting.connect(func():
		if _pop_node == node or not _table_open:  # closed, or another card in its place: not redrawn
			_table_open = false
			_table_joining = false
			if is_instance_valid(net):
				net.stop_looking())
