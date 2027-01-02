# The fight on screen, over every view (main.gd keeps one): the turn tracker, the call for
# initiative, and on your turn the turn strip. The user's picks, 2026-12-07:
# - the tracker as a bar across the top (A) or a list down the side (B) of
#   mockups/shots/app/turn-order-options.png, each person's choice, switched on the tracker and
#   saved on the device;
# - the turn strip A of mockups/shots/app/turn-actions-options.png (Action with a dot per attack,
#   Bonus action, Move with Reset, Reaction, End turn); its Action opens B's list;
# - a player who only uses the sheet gets it all too, along the bottom (no map).
# The fight itself is core/table_net.gd's (core/fight.gd); this only shows it and asks for changes.
extends Control

const U := preload("res://core/util.gd")
const K := preload("res://ui/kit.gd")
const Fight := preload("res://core/fight.gd")
const AttackMode := preload("res://core/attack_mode.gd")
const Play := preload("res://core/play.gd")
const Ammo := preload("res://core/ammo.gd")
const Rules := preload("res://core/engine.gd")
const RollPad := preload("res://ui/roll_pad.gd")
const DiceHand := preload("res://ui/dice_hand.gd")
const TargetPick := preload("res://ui/target_pick.gd")
const HelpOut := preload("res://ui/help_out.gd")
const Themes := preload("res://ui/themes.gd")
const Portraits := preload("res://core/portraits.gd")
const DeathSaves := preload("res://ui/death_saves.gd")
const Bonus := preload("res://core/bonus.gd")
const GearUse := preload("res://core/gear_use.gd")
const ItemPlay := preload("res://core/item_play.gd")
const ItemSpells := preload("res://core/item_spells.gd")
const Effects := preload("res://core/effects.gd")
const HealTo := preload("res://core/heal_to.gd")
const Channel := preload("res://core/channel.gd")
const Oath := preload("res://core/oath.gd")
const Breath := preload("res://core/breath.gd")
const ClassPlay := preload("res://core/class_play.gd")
const Again := preload("res://core/again.gd")
const SlotsBack := preload("res://core/slots_back.gd")
const Clock := preload("res://core/clock.gd")
const PREFS := "user://app.cfg"
const DmDock := preload("res://ui/dm_dock.gd")
const MapShade := preload("res://ui/fx/map_shade.gd")
const MP := preload("res://core/map_photo.gd")
const Icons := preload("res://ui/icons.gd")
const Grapple := preload("res://core/grapple.gd")
const Fits := preload("res://core/fits.gd")
const MoreFold := preload("res://ui/more_fold.gd")
const Edition := preload("res://core/edition.gd")
const Steed := preload("res://core/steed.gd")
const Rewards := preload("res://core/rewards.gd")
const Loot := preload("res://core/loot.gd")
const Bodies := preload("res://core/bodies.gd")
const Monsters := preload("res://core/monsters.gd")
const MonsterNames := preload("res://core/monster_names.gd")
const Reminders := preload("res://core/reminders.gd")
const TurnDue := preload("res://core/turn_due.gd")
const Lasting := preload("res://core/lasting.gd")
const TurnHarm := preload("res://core/turn_harm.gd")
const TurnDueUi := preload("res://ui/turn_due.gd")
const HitBackUi := preload("res://ui/hit_back.gd")
const Don := preload("res://core/don.gd")
const Moments := preload("res://ui/moments.gd")
const WalkBar := preload("res://ui/walk_bar.gd")
const Gifts := preload("res://core/gifts.gd")

var t: Dictionary = {}
var ch: Dictionary = {}  # the open character ({} for the DM's screen)
var active := false  # main.gd: a character or the DM's screen is open (not the list)

var net = null
var _dirty := true
var _area := Rect2()
var _on_map := false
var _map = null
var _tracker: Control
var _strip: Control
var _pill: Control  # down at 0 HP: the death save circles, top centre of the map
var _ds_sig := ""  # this character's hit points and death saves when last drawn
var _ds_at := 0
var _pdeath := {}  # this build: a player entry's {state, success, fail} (see _player_death)
var _ask: Control
var _pop: Control
var _later := ""  # the fight whose initiative call the player put off ("Later")
var _no_swap := ""  # the fight whose Alert swap the player answered (_swap_card)
var _rounds := -1  # the DM's rounds for the next condition put on (-1: until removed)
var _kit := {}
var _scroll: ScrollContainer  # the bar's faces, or the list's rows: sized once they're measured
var _inner: Control
var _kit_for := ""
# This player's fight waits (the party split): their own fight's order shows, greyed, "Waiting ·"
# (the downside of 2026-12-13: the phone showed the other room's fight under the note).
var _waits := false

func _ready() -> void:
	add_to_group("cc_turn_ui")  # the sheet's roll messages go above the strip (ui/sheet.gd _toast)
	K.full(self)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

# The top of what this covers along the bottom of the screen (the turn strip, and the tracker
# under a sheet alone) across `over`, in global pixels; INF when nothing is there.
func covered_top(over: Rect2) -> float:
	var top := INF
	for c in [_strip, _tracker, _line]:
		if is_instance_valid(c) and c.is_visible_in_tree():
			var r: Rect2 = c.get_global_rect()
			# Only what sits in the lower part (the list down the side starts near the top: not that).
			if r.position.y > get_viewport_rect().size.y * 0.45 and r.position.x < over.end.x and r.end.x > over.position.x:
				top = minf(top, r.position.y)
	return top

# The turn order's bar along the bottom of a sheet, with no strip of yours under it (global; else empty). The gold
# "Your move" line too, which lies over it.
func order_at_foot() -> Rect2:
	if is_instance_valid(_line) and _line.is_visible_in_tree():
		return _line.get_global_rect()
	if _on_map or not is_instance_valid(_tracker) or is_instance_valid(_strip) or not _tracker.is_visible_in_tree():
		return Rect2()
	return _tracker.get_global_rect()

# The lowest edge of the turn bar or the strip where they sit across the top of the screen and
# overlap `over` sideways (-INF when nothing does): pop-ups start below it (the user, 2026-12-07:
# the target picker and the round counter overlapped). A list down the side doesn't count.
func covered_bottom(over: Rect2) -> float:
	var low := -INF
	var vs := get_viewport_rect().size
	for c in [_strip, _tracker]:
		if is_instance_valid(c) and c.is_visible_in_tree():
			var r: Rect2 = c.get_global_rect()
			if r.position.y < vs.y * 0.45 and r.size.y < vs.y * 0.3 and r.position.x < over.end.x and r.end.x > over.position.x:
				low = maxf(low, r.end.y)
	return low

# A pop-up's rect (global) moved clear of the turn order and the strip (the user, 2026-12-07: the
# DM's "Who is it attacking?" opened under the list down the side): below a bar across the top,
# beside a list down a side, and stopping above the strip at the bottom.
func clear_of(want: Rect2) -> Rect2:
	var vs := get_viewport_rect().size
	for c in [_tracker, _strip, _line]:
		if not (is_instance_valid(c) and c.is_visible_in_tree()):
			continue
		var r: Rect2 = c.get_global_rect()
		if not r.intersects(want):
			continue
		if r.position.y > vs.y * 0.45:  # the strip, or a bar at the bottom
			want.size.y = maxf(120 * K.S, minf(want.size.y, r.position.y - 10 * K.S - want.position.y))
		elif r.size.y < vs.y * 0.3:  # a bar across the top
			want.position.y = r.end.y + 10 * K.S
		elif r.get_center().x < vs.x / 2.0:  # a list down the left
			want.position.x = r.end.x + 12 * K.S
		else:  # down the right
			want.position.x = r.position.x - want.size.x - 12 * K.S
	return want

static func avoid(tree: SceneTree, want: Rect2) -> Rect2:
	for tu in tree.get_nodes_in_group("cc_turn_ui"):
		if tu.is_inside_tree():
			want = tu.clear_of(want)
	return want

# The same, asked of whichever turn bar is on screen (none: -INF).
static func top_clear(tree: SceneTree, over: Rect2) -> float:
	var low := -INF
	for tu in tree.get_nodes_in_group("cc_turn_ui"):
		if tu.is_inside_tree():
			low = maxf(low, tu.covered_bottom(over))
	return low

# A condition's amber (the turn order's line): darker on a light theme (Vellum), so it reads.
func _amber() -> Color:
	return Color("#e0a050") if t.bg.fill.get_luminance() < 0.5 else Color("#9a5a14")

# The character's theme changed (the sheet's art menu): the turn order and its pop-ups follow.
func apply_theme(theme_id: String) -> void:
	t = Themes.get_theme(theme_id)
	_close_pop()
	_dirty = true

func set_character(c: Dictionary, theme_id := "") -> void:
	ch = c
	t = Themes.get_theme(theme_id if theme_id != "" else "obsidian")
	_kit_for = ""
	_close_pop()
	_dirty = true

func _pref(key: String, def: String) -> String:
	var cf := ConfigFile.new()
	cf.load(PREFS)
	return str(cf.get_value("app", key, def))

func _set_pref(key: String, v: String) -> void:
	var cf := ConfigFile.new()
	cf.load(PREFS)
	cf.set_value("app", key, v)
	cf.save(PREFS)

var force_mode := ""  # renders: "bar" or "list", without touching the device's choice

func list_mode() -> bool:
	if force_mode != "":
		return force_mode == "list"
	if _map != null and is_instance_valid(_map):
		# A phone: while a card is open the turn order folds to its bar, so the map stays in view
		# between them (2026-12-09, mockups/shots/app/dm-turn-card.png 3).
		if _map.phone and _map.has_method("card_shown") and _map.card_shown():
			return false
		# The DM's column (a tablet or a computer): always the list (the user, 2026-12-19: the bar
		# form "would take up too much of the map", now a monster's turn opens its row in the list).
		if _map.has_method("dock_ok") and _map.dock_ok():
			return true
	return _pref("tracker", "bar") == "list"

func _set_tracker(mode: String) -> void:
	if _map != null and is_instance_valid(_map) and _map.has_method("dock_ok") and _map.dock_ok():
		DmDock.set_pref("dm_tracker", mode)
	else:
		_set_pref("tracker", mode)
	if _map != null and is_instance_valid(_map) and _map.has_method("_show_token_bar") and _map.has_method("dock_ok") and _map.dock_ok():
		_map._show_token_bar()  # the card takes the column, or shares it again

func mark_dirty() -> void:
	_dirty = true

var _dock := {}  # the DM's map: where the list goes (map_view.dock_turn), {} elsewhere
var _tdrag := {}

func _hook(n) -> void:
	if n == net:
		return
	net = n
	if net != null:
		for sig in ["fight_changed", "turn_changed", "map_changed", "sheets_changed"]:
			net.connect(sig, func(): _dirty = true)
		net.map_changed.connect(func(): _near_due = Time.get_ticks_msec() + 300)
		net.combat_changed.connect(func():  # a player's hit under Hideous Laughter, how their save went (core/turn_due.gd _players)
			_saves_look = net != null and net.is_dm())

var _turn_at := ["", 0]  # the turn that's on, and when it began here
var _near_due := 0  # someone moved: once the map has drawn who's in sight, an open Action list looks at who's beside them again
var _saves_look := false
var _saves_said := "[]"  # the DM's lines of players' saves, as shown: made again only when they change (a tap would be lost)

func _saves_now() -> String:
	return str(TurnDue.rows(net).filter(func(r): return r.kind == "save").map(func(r): return [r.k, r.lead, r.text, r.adv, TurnDue.asked_said(r) if r.has("did") else ""])) if net.is_dm() else "[]"

func _process(_d: float) -> void:
	_hook(get_tree().root.get_node_or_null("TableNet"))
	_move_line()
	var want: bool = active and net != null and net.in_fight() and not t.is_empty()
	if not want:
		if get_child_count() > (1 if is_instance_valid(_line) else 0):
			_clear()
			HitBackUi.watch(self)  # its cards go with the fight
		return
	var pl := _place()
	if pl[0] != _area or pl[1] != _on_map:
		_area = pl[0]
		_on_map = pl[1]
		_dirty = true
	_map = pl[2]
	# A save the last player's phone hasn't asked for by now is the DM's to ask (core/turn_due.gd _missed).
	if str(_turn_at[0]) != net._turn_key():
		_turn_at = [net._turn_key(), Time.get_ticks_msec()]
	elif int(_turn_at[1]) > 0 and Time.get_ticks_msec() - int(_turn_at[1]) > TurnDue.late_ms + 200:
		_turn_at[1] = 0
		_saves_look = net.is_dm()
	if _saves_look and not _dirty:
		_dirty = _saves_now() != _saves_said
	_saves_look = false
	# Hit points or death saves changed (a hit, a heal on the sheet): the strip and circles follow.
	var now := Time.get_ticks_msec()
	if now - _ds_at > 400 and not ch.is_empty():
		_ds_at = now
		var st = ch.get("state", {})
		var sig := str(st.get("damage", 0)) + "/" + str(st.get("deathSaves", "")) if st is Dictionary else ""
		if sig != _ds_sig:
			_ds_sig = sig
			_dirty = true
			if _map != null and is_instance_valid(_map._canvas):
				_map._canvas.queue_redraw()  # your token darkens when you're down (map_view._player_down)
	if _dirty and not _typing_here():
		_dirty = false
		_saves_said = _saves_now()
		_build()
		var k := _all_down_key(net.fight)
		if k != "" and k != _end_asked:
			_end_wait = k
	if _near_due > 0 and now >= _near_due:
		_near_due = 0
		if is_instance_valid(_pop) and _pop.has_meta("near") and net.is_my_turn() and _pop.get_meta("near") != _near_me():
			_action_list()
	_check_all_down()

# Where it goes: under a map's top bar (the map in view), else along the bottom of the screen
# over the sheet, above its tabs.
func _place() -> Array:
	for m in get_tree().get_nodes_in_group("cc_maps"):
		if m.is_visible_in_tree() and m.size.x > 0 and m.has_method("turn_area"):
			return [m.turn_area(), true, m]
	var vr := K.room(self)
	return [Rect2(global_position, Vector2(vr.x, vr.y - 50 * K.S)), false, null]

func _clear() -> void:
	for c in get_children():
		if c != _line:
			c.queue_free()
	_report_used(0.0)
	_tracker = null
	_strip = null
	_pill = null
	_ask = null
	_pop = null
	_foot_said()
	if is_inside_tree():
		get_tree().call_group("cc_ask_pill", "_pill_place")  # nothing over the bottom now

# The DM typing a roll into the monster's row (I rolled): the list waits, so the boxes stay.
func _typing_here() -> bool:
	if not is_instance_valid(_turn_box) or _map == null or not is_instance_valid(_map):
		return false
	var fo := get_viewport().gui_get_focus_owner()
	if not (fo is LineEdit) or not _turn_box.is_ancestor_of(fo):
		return false
	var m := _monster_now()
	return not m.is_empty() and int(_map.card_state.get(str(m.e.id), {}).get("typing", -1)) >= 0

var _scrolled_turn := ""  # the turn the list last scrolled to the monster's row for

# Built again (a roll, a hit point), the list stays scrolled where it was; a new monster's turn
# brings its row into view, and a new roll its answer.
func _scroll_after(keep: int) -> void:
	await get_tree().process_frame
	await get_tree().process_frame  # the scroll's own size settles a frame after the list's
	if not is_instance_valid(_scroll) or not is_instance_valid(_inner):
		return
	_scroll.scroll_vertical = keep
	if not is_instance_valid(_turn_box) or not _scroll.is_ancestor_of(_turn_box):
		return
	var key := "%s:%s:%s" % [str(net.fight.get("id", "")), str(net.fight.get("round", "")), str(net.fight.get("cur", ""))]
	var res := _turn_box.find_child("RollResult", true, false)
	if key != _scrolled_turn:
		# Its name at the top, its row under it (the box alone hid whose it was).
		_scrolled_turn = key
		var row = _turn_box.get_meta("row", null)
		_scroll.scroll_vertical = int((row as Control).position.y) if is_instance_valid(row) and row is Control else int(_turn_box.position.y)
	elif res != null and res.get_meta("new", false):
		_scroll.ensure_control_visible(res)

func _build() -> void:
	var keep_scroll: int = _scroll.scroll_vertical if is_instance_valid(_scroll) and _scroll.vertical_scroll_mode != ScrollContainer.SCROLL_MODE_DISABLED else 0
	var keep_pop := is_instance_valid(_pop)
	for c in get_children():
		if c != _pop and c != _line:
			c.queue_free()
	if not keep_pop:
		_pop = null
	_waits = net.fight_waits()
	var f: Dictionary = net.my_fight() if _waits else net.fight
	var me: Dictionary = net.my_any_entry()  # waiting: still asked for initiative
	var mine: bool = net.is_my_turn()
	var narrow := _area.size.x < 600 * K.S
	_pdeath = {}
	_pill = null
	# The tracker.
	var at := Vector2.INF  # the list's place in the window
	_dock = _map.dock_turn() if _on_map and _map != null and _map.has_method("dock_turn") else {}
	if _on_map and list_mode() and not _dock.is_empty():
		# The DM's column, or popped out of it (ui/dm_dock.gd): a strip on top, Dock ▾ or Dock it.
		var mode: String = _dock.mode
		var strip := DmDock.strip(t, "Drag to move" if mode == "float" else "Turn order", mode, func(m: String):
			DmDock.set_mode("turn", m)
			_dirty = true
			if is_instance_valid(_map):
				_map._show_token_bar()
				_map._canvas.queue_redraw(),
			func(ev: InputEvent): DmDock.drag(ev, _tracker, self, "turn", _tdrag, float(_dock.top) - global_position.y), true,
			Callable(_map, "dock_menu") if mode != "float" else Callable())  # docked: the column's first strip, Dock ▾ (the UI audit #11)
		_tracker = _list(f, strip)
		at = _dock.at
		_tracker.custom_minimum_size.x = _dock.w
		_tracker.size = Vector2(_dock.w, 0)
	elif _on_map and list_mode():
		_tracker = _list(f)
		at = _area.position + Vector2(8, 0) * K.S
		_tracker.custom_minimum_size.x = 260 * K.S
		_tracker.size = Vector2(260 * K.S, 0)
	else:
		_tracker = _bar(f, not _on_map)
	add_child(_tracker)
	if at != Vector2.INF:
		_tracker.global_position = at  # (only once it's in the tree: before that it's the place in this screen, which starts under the "Update needed" bar)
	if _waits:
		# Greyed: its faces and words, not its background (the gauntlet, 2026-12-15: the faded
		# strip let the sheet's rows show through it).
		for c in _tracker.get_children():
			if c is MarginContainer:
				c.modulate = Color(1, 1, 1, 0.6)
	# The call for initiative, or your turn.
	var bottom: Control = null
	if not me.is_empty() and me.get("init") == null and _later != str(f.get("id", "")):
		bottom = _ask_card(me)
	elif not me.is_empty() and not Fight.swap_with(f, str(me.id)).is_empty() and Gifts.swaps_init(ch) and _no_swap != _swap_key(f, me):
		bottom = _swap_card(f, me)
	elif mine:
		bottom = _turn_strip(narrow)
	if bottom != null:
		add_child(bottom)
		_strip = bottom
	# Down at 0 HP: the circles top centre of the map, a reminder on every turn (the user, 2026-12-07).
	var dstate := _my_death_state()
	if _on_map and dstate != "":
		_pill = _death_pill(dstate)
		add_child(_pill)
	_layout.call_deferred()
	get_tree().process_frame.connect(_layout, CONNECT_ONE_SHOT)
	_flash_turn()
	HitBackUi.watch(self)
	if _on_map and list_mode():
		_scroll_after(keep_scroll)
	if _map != null and is_instance_valid(_map._canvas):
		_map._canvas.queue_redraw()  # a player down or up again: their token (map_view._player_down)
	if keep_pop:
		move_child(_pop, -1)

# Bars sit by their content's size: placed once it's known.
func _layout() -> void:
	var docked: bool = _on_map and list_mode() and not _dock.is_empty() and is_instance_valid(_tracker)
	if docked and is_instance_valid(_scroll) and is_instance_valid(_inner):
		# As tall as its rows need, up to max_h (half the column while a card shares it): the rows scroll.
		_scroll.custom_minimum_size = Vector2.ZERO
		var over: float = _tracker.get_combined_minimum_size().y
		_scroll.custom_minimum_size = Vector2(0, maxf(40 * K.S, minf(_inner.get_combined_minimum_size().y, float(_dock.max_h) - over)))
		_tracker.global_position = _dock.at
		_tracker.size = Vector2(_dock.w, 0)
		_tracker.size = Vector2(_dock.w, minf(_tracker.get_combined_minimum_size().y, float(_dock.max_h)))
		_report_used(_tracker.size.y if _dock.mode != "float" else 0.0)
	elif is_instance_valid(_scroll) and is_instance_valid(_inner):
		_report_used(0.0)
		var m := _inner.get_combined_minimum_size()
		if _on_map and list_mode():
			_scroll.custom_minimum_size = Vector2(0, minf(m.y, _area.size.y - 140 * K.S))
		else:
			# The faces scroll in what the bar's other buttons leave (Round, Undo, Next, Attack, ≡,
			# End, "1 more fight ›"): a set width pushed End off the screen with six or more in the
			# fight (Antigravity's review, 2026-12-14).
			var others := 0.0
			if is_instance_valid(_tracker):
				others = _tracker.get_combined_minimum_size().x - _scroll.get_combined_minimum_size().x
			_scroll.custom_minimum_size = Vector2(maxf(60 * K.S, minf(m.x, _area.size.x - 16 * K.S - others)), m.y)
			_show_face.call_deferred()
	if is_instance_valid(_tracker) and not (_on_map and list_mode()):
		var w: float = minf(_tracker.get_combined_minimum_size().x, _area.size.x - 16 * K.S)
		_tracker.size = Vector2(w, 0)
		var y := _area.position.y if _on_map else _area.end.y - _tracker.get_combined_minimum_size().y - 6 * K.S
		if not _on_map and is_instance_valid(_strip):
			y = _area.end.y - _strip.get_combined_minimum_size().y - _tracker.get_combined_minimum_size().y - 12 * K.S
		_tracker.global_position = Vector2(_area.position.x + (_area.size.x - w) / 2.0, y)
		if not _on_map and is_inside_tree():
			get_tree().call_group("cc_ask_pill", "_pill_place")
		# Its bottom moved (it came, or grew a row): the map's floating card goes under it again.
		var bb := bar_bottom()
		if bb != _bar_bottom_was:
			_bar_bottom_was = bb
			if _map != null and is_instance_valid(_map) and _map.has_method("_lay_card"):
				_map._lay_card()
	if is_instance_valid(_tracker) and _on_map and list_mode() and not docked:
		var room := _area.size.y - (_strip.get_combined_minimum_size().y + 14 * K.S if is_instance_valid(_strip) else 0.0)
		_tracker.size.y = minf(_tracker.get_combined_minimum_size().y, room)
	if is_instance_valid(_strip):
		var sw := minf(_strip.get_combined_minimum_size().x, _area.size.x - 12 * K.S)
		_strip.size = Vector2(sw, 0)
		var sh := _strip.get_combined_minimum_size().y
		_strip.global_position = Vector2(_area.position.x + (_area.size.x - sw) / 2.0, _area.end.y - sh - 6 * K.S)
	_foot_said()
	# The circles: top centre, under the bar across the top (beside a list down the side).
	if is_instance_valid(_pill):
		var pm := _pill.get_combined_minimum_size()
		_pill.size = pm
		var want := Rect2(Vector2(_area.position.x + (_area.size.x - pm.x) / 2.0, _area.position.y + 6 * K.S), pm)
		if is_instance_valid(_tracker) and not (_on_map and list_mode()):
			want.position.y = _tracker.global_position.y + _tracker.get_combined_minimum_size().y + 8 * K.S
		elif is_instance_valid(_tracker):
			var tr := Rect2(_tracker.global_position, _tracker.size)
			if tr.intersects(want):
				want.position.x = maxf(want.position.x, tr.end.x + 12 * K.S)
		_pill.global_position = want.position

# More faces than fit (a phone): a new turn brings its face to the middle of the bar; else the bar
# stays where it was scrolled to (it's built again on every change).
func _show_face() -> void:
	await get_tree().process_frame
	if not is_instance_valid(_scroll) or not is_instance_valid(_cur_face) or not _scroll.is_ancestor_of(_cur_face) or (_on_map and list_mode()):
		return
	var key := "%s:%s:%s" % [str(net.fight.get("id", "")), str(net.fight.get("round", "")), str(net.fight.get("cur", ""))]
	if key != _face_turn:
		_face_turn = key
		_face_x = int(_cur_face.position.x + _cur_face.size.x / 2.0 - _scroll.size.x / 2.0)
	_scroll.scroll_horizontal = _face_x
	if not _scroll.has_meta("kept"):
		_scroll.set_meta("kept", true)
		var sc := _scroll
		sc.gui_input.connect(func(_ev): _face_x = sc.scroll_horizontal)

# The turn order as a bar on the map: its bottom edge (global), or -1 (a list, or not on the map).
# ui/map_view.gd _dock_top puts a floating card under it: a phone's card had its heading under the
# bar (seen in the UI audit's renders, 2026-12-20).
func bar_bottom() -> float:
	if not active or not _on_map or list_mode() or not is_instance_valid(_tracker) or not _tracker.is_visible_in_tree():
		return -1.0
	return _tracker.get_global_rect().end.y

# The turn order popped out of the DM's column (global), or an empty rect: the map's note keeps
# clear of it (ui/map_view.gd _note_clear).
func float_rect() -> Rect2:
	if not active or not _on_map or str(_dock.get("mode", "")) != "float" or not is_instance_valid(_tracker) or not _tracker.is_visible_in_tree():
		return Rect2()
	return _tracker.get_global_rect()

var _bar_bottom_was := -2.0

# Where the map's drawers end (ui/map_view.gd drawer_foot): said when it moved.
var _foot_was := INF

func _foot_said() -> void:
	var now := covered_top(Rect2(Vector2.ZERO, get_viewport_rect().size)) if is_inside_tree() else INF
	if now != _foot_was:
		_foot_was = now
		if is_inside_tree():
			get_tree().call_group("cc_sheets", "relift")  # a card open on the sheet: clear of the bar that came
		if _map != null and is_instance_valid(_map) and _map.has_signal("strip_moved"):
			_map.strip_moved.emit()

# The DM's map: how much of its column the list takes (the card goes under it).
func _report_used(h: float) -> void:
	if _map != null and is_instance_valid(_map) and _map.has_method("turn_used"):
		_map.turn_used(h)

# ---------- faces ----------

# The fight's list as this screen shows it: a monster under the fog (its room not revealed yet) is
# a "?" on a player's screen, so its name and picture don't give it away (ui/map_view.gd).
func _seen_list(f: Dictionary) -> Array:
	var list: Array = f.get("list", []) if f.get("list") is Array else []
	var hides := Callable()
	if _map != null and is_instance_valid(_map) and _map.has_method("fog_hides_id"):
		hides = _map.fog_hides_id
	else:
		# No map on the screen (the phone held upright, on the sheet): the table's map worked out
		# without its picture, so a monster in the dark or the fog is a "?" here too.
		var hid := _hidden_now()
		if hid.is_empty():
			return list
		hides = func(id: String) -> bool: return hid.has(id)
	return list.map(func(e):
		if not (e is Dictionary) or not hides.call(str(e.get("id", ""))):
			return e
		var x: Dictionary = e.duplicate()
		x["name"] = "?"
		x["art"] = ""
		x["color"] = "#3a3f4c"
		# What only the DM knows of it (core/table_net.gd "cond": "sec") waits till it's seen, "seen" or not: a "?"
		# that's Turned would say an undead stands there.
		x["conds"] = (e.get("conds", []) as Array).filter(func(c): return not (c is Dictionary and c.get("sec", false))) if e.get("conds") is Array else []
		return x)

var _hid_key := 0
var _hid := {}
var _vision := -1  # this player's darkvision in feet (-1: not read yet)

# The table map's tokens this player doesn't see (ui/fx/map_shade.gd hidden_ids), worked out again
# only when the map's fog, light or tokens change.
func _hidden_now() -> Dictionary:
	if net == null or net.role == "" or net.is_dm():
		return {}
	var rec: Dictionary = net.host_rec()
	var key := [rec.get("fog"), rec.get("rooms"), rec.get("light"), rec.get("lights"), rec.get("things"), rec.get("tokens"), rec.get("walls"), rec.get("explore"), rec.get("seen"), rec.get("fog_areas"), rec.get("fog_see"), rec.get("veils"), MapShade.Walls.spell_key(rec)].hash()
	if key != _hid_key:
		_hid_key = key
		if _vision < 0:
			_vision = MapShade.darkvision(ch)
		_hid = MapShade.hidden_ids(rec, false, _vision, MapShade.Veils.of_sheet(ch) if MapShade.Veils.of(rec).size() else {})
	return _hid

func _tex_of(e: Dictionary) -> Texture2D:
	if str(e.get("art", "")) != "":
		return load("res://ui/map_view.gd").monster_pic(str(e.art))
	if str(e.get("dev", "")) != "" and str(e.dev) == net.device_id() and not ch.is_empty():
		return Portraits.texture(str(ch.get("id", "")))
	if str(e.get("dev", "")) != "":
		return net.pic_texture(str(e.dev))
	return null

# dead: a monster at 0 HP or a dead player: darkened with a skull, as its token on the map (the
# user, 2026-12-11: "when a enemy dies, put a skull over their init token too").
func _face(e: Dictionary, sz: float, on: bool, dim: bool, dead := false) -> Control:
	var tex := _tex_of(e)
	var col := Color(str(e.get("color", "#888888"))) if str(e.get("color", "")) != "" else Color(0.5, 0.5, 0.55)
	var name := str(e.get("name", "?"))
	return K.drawn(Vector2(sz, sz), func(c: Control):
		var at := c.size / 2.0
		var r := sz * K.S / 2.0 - 2 * K.S
		var a := 0.45 if dim else 1.0
		if tex != null:
			var pts := K.frame_points("circle", at, r)
			var ts := Vector2(tex.get_size())
			var side := minf(ts.x, ts.y)
			var o := Vector2((ts.x - side) / 2.0, (ts.y - side) * 0.25)
			var uvs := PackedVector2Array()
			for q in pts:
				uvs.append((o + (Vector2(0.5, 0.5) + (q - at) / (2.0 * r)) * side) / ts)
			c.draw_colored_polygon(pts, Color(1, 1, 1, a), uvs, tex)
		else:
			c.draw_circle(at, r, Color(col, a))
			var ini: String = load("res://ui/map_view.gd")._initials(name)
			var fs := int(r * 0.85)
			var w: float = t.fb.get_string_size(ini, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			c.draw_string(t.fb, at + Vector2(-w / 2, fs * 0.36), ini, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1, 1, 1, a) if col.get_luminance() < 0.55 else Color(0.08, 0.08, 0.1, a))
		if dead:
			c.draw_circle(at, r, Color(0.05, 0.05, 0.07, 0.55))
			K.draw_glyph(c, "skull", Color(0.93, 0.9, 0.85, 0.95), 2.0 * r / K.S, 0.78, at)
		c.draw_arc(at, r, 0, TAU, 32, t.accent if on else (Color(0.91, 0.2, 0.2) if dead else Color(t.text2, 0.6 * a)), (3.0 if on else (2.0 if dead else 1.2)) * K.S, true))

# Surprised, while it still changes something (core/fight.gd surprised_now, in the fight it's in).
func _surprised_e(e: Dictionary) -> bool:
	return Fight.surprised_now(net.my_fight() if _waits else net.fight, e)

# The conditions list's first chip while the fight is young: this one is surprised, or not after all
# (the whole side: the Fight! picker). Null when it can't change anything any more.
func _surprise_chip(e: Dictionary) -> Control:
	var on := str(e.get("surp", "")) != ""
	var y: String = str(e.surp) if on else net._surprise_year(str(e.get("dev", "")))
	if not Fight.surprise_open(net.fight, e, y):
		return null
	var c := _chip("Surprised", func():
		net.fight_op({"op": "surprise", "id": str(e.id), "on": not on})
		_close_pop(), on, 12)
	c.name = "Surprised"
	c.tooltip_text = "No move, action or reaction until its first turn is over" if y == "2014" else "Disadvantage on its initiative roll"
	return c

# ---------- what's on them: chips (the user's pick A, 2026-12-16: "A is PERFECT",
# mockups/shots/app/tracker-options.jpg): the sheet's own icons and colours, red stops a turn, orange
# hinders, purple charms, blue helps, green is concentration. On the bar three small ones above each
# face, then "+2"; in the list each with its word. Rounds left on both. ----------

const RED_FIRST := {"danger": 0, "warn": 1, "charm": 2, "help": 3, "conc": 4}

# [{key: its icon, n: its word, more: all of it (the tooltip), left: rounds (0: no end), tone, badge}],
# the worst first.
func _marks(e: Dictionary) -> Array:
	var out := []
	if _surprised_e(e):
		out.append({"key": "Surprised", "n": "Surprised", "tone": "danger"})
	var dm: bool = net == null or net.is_dm()
	for c in e.get("conds", []):
		var n := str(c.n)
		if c.get("sec", false) and not c.get("seen", false) and not dm:
			continue  # the DM's to tell (core/table_net.gd "cond"): a chip here would say what it is
		if n == "Dodging" or n == "Invisible":
			out.append({"key": n, "n": n, "left": int(c.get("left", -1)), "tone": "help"})
		elif n.begins_with("Hidden "):  # a creature's Stealth total, the DM's alone (core/hide.gd creature)
			out.append({"key": "Invisible", "n": n, "more": "%s: its next attack has advantage on whoever doesn't notice it, and ends it" % n, "left": -1, "tone": "help"})
		elif n == "Beacon of Hope":  # on a creature (core/table_net.gd send_buff_token)
			out.append({"key": "effect", "n": n, "more": "Beacon of Hope: advantage on Wisdom saves, and any healing gives the most it can", "left": int(c.get("left", -1)), "tone": "help"})
		elif Lasting.is_one(n):
			out.append({"key": Lasting.icon(n), "n": n, "more": "%s: %s" % [n, Lasting.rule(n, Monsters.table_year() == "2024" if n != Lasting.CONFUSED else TurnDue.wild_24(net, e), false)], "left": int(c.get("left", -1)), "tone": "warn"})
		else:
			var tired := AttackMode.tired([n])  # a creature's Exhaustion: its level in the corner, as a player's below
			out.append({"key": n if Icons.ICONS.has(n) else ("Frightened" if n == Channel.TURNED else ("exhaustion" if tired > 0 else "effect")), "n": n, "left": int(c.get("left", -1)),
				"tone": "danger" if n in Play.INCAPACITATING else ("charm" if n == "Charmed" else "warn")}.merged({"badge": str(tired)} if tired > 0 else {}))
	for w in TurnHarm.words(e):  # Burning, swallowed (core/turn_harm.gd)
		out.append({"key": "rage" if w == "Burning" else "effect", "n": w, "tone": "warn"})
	if int(e.get("exh", 0)) > 0:
		out.append({"key": "exhaustion", "n": "Exhaustion %d" % int(e.exh), "badge": str(int(e.exh)), "tone": "warn"})
	# 2024's Weapon Mastery on it (core/fight.gd mast_put).
	var had := []
	for m in e.get("mast", []) if e.get("mast") is Array else []:
		var w := Fight.mast_word(m)
		if w != "" and not (w in had):
			had.append(w)
			var k := w.get_slice(" ", 0)  # (Brutal Strike's three: the mastery's mark that means nearly the same)
			out.append({"key": {"Oiled": "effect", "Hamstrung": "Slowed", "Staggered": "Sapped", "Sundered": "Vexed", "Half": "Slowed", "Addled": "Sapped", "No": "Sapped", "Guiding": "Vexed", "Outlined": "Vexed", "Baned": "Sapped"}.get(k, k) if not Fight.cantrip(m) else {"Slow": "Slowed", "Lit": "Vexed"}.get(str(m.p), "Sapped"), "n": w, "more": (w + ": " + Fight.spell_said(m, str(m.get("name", "?")))) if Fight.cantrip(m) else w, "tone": "warn"})
	# The Help action on them (core/fight.gd help_add): a foe distracted, an ally's check.
	for h in e.get("help", []) if e.get("help") is Array else []:
		out.append({"key": "Help", "n": "%s's Help" % str(h.get("name", "?")), "more": "%s distracts it: the next attack on it has advantage" % str(h.get("name", "?")), "tone": "warn"})
	if e.get("help_check") is Array and not (e.help_check as Array).is_empty():
		out.append({"key": "Help", "n": "Helped", "more": "Helped: advantage on their next check of that kind", "tone": "help"})
	if str(e.get("conc", "")) != "":
		out.append({"key": "concentration", "n": str(e.conc), "more": "Concentrating on " + str(e.conc), "tone": "conc"})
	if dm and str(e.get("mconc", "")) != "":  # a monster's: the DM's to know
		out.append({"key": "concentration", "n": str(e.mconc), "more": "Concentrating on " + str(e.mconc), "tone": "conc"})
	for k in out.size():
		out[k]["at"] = k
	out.sort_custom(func(a, b): return [RED_FIRST[a.tone], a.at] < [RED_FIRST[b.tone], b.at])
	return out

func _mark_col(m: Dictionary) -> Color:
	return tone_col(t, str(m.tone))

static func tone_col(th: Dictionary, tone: String) -> Color:
	var dark: bool = th.bg.fill.get_luminance() < 0.5
	match tone:
		"danger": return th.danger
		"charm": return Color("#aa7dd2") if dark else Color("#7a48ab")
		"help": return Color("#6496dc") if dark else Color("#2f62ab")
		"conc": return th.success
	return Color("#e0a050") if dark else Color("#9a5a14")  # _amber

# ---------- reminders as a turn starts (core/reminders.gd; the user's picks, 2026-12-24: D for the DM,
# both for the players, mockups/shots/app/reminders-options-dm.jpg) ----------

# The one whose turn it is: what to remember, with its colour. Down, waiting or switched off: nothing.
func _turn_reminders(e: Dictionary) -> Array:
	if e.is_empty() or _waits or not Reminders.on() or int(net.fight.get("round", 0)) <= 0 or str(net.fight.get("cur", "")) != str(e.get("id", "-")) or _down(e):
		return []
	var out: Array = Reminders.of(net, e, not net.is_dm(), {} if net.is_dm() else _hidden_now())
	for r in out:
		r["col"] = tone_col(t, str(r.tone))
	return out

# What's due as this turn starts or ends, with its button (core/turn_due.gd, ui/turn_due.gd). Shown with the reminders
# switched off too: these do something.
var _due_ticks := {}  # an aura's line → whom the DM ticked or unticked

func _due_rows() -> Array:
	if _waits:
		return []
	var out: Array = TurnDue.rows(net, _hidden_now())
	return out if net.is_dm() else out.filter(func(r): return r.at != "now")  # (a player's is a card of its own: HitBackUi.watch)

# The lines that stay all turn, or null.
func _reminder_lines(e: Dictionary) -> Control:
	var rs := _turn_reminders(e)
	var due: Control = TurnDueUi.lines(self, _due_rows()) if not e.is_empty() else null
	if rs.is_empty():
		return due
	var v := K.VB(3)
	v.name = "Reminders"
	if due != null:
		v.add_child(due)
	for r in rs:
		v.add_child(K.P({"fill": Color(r.col, 0.16), "radius": 9, "border": Color(r.col, 0.85), "bw": 1.5},
			K.HB(7, [K.center_v(K.glyph(str(r.key), r.col, 17, 0.85)), K.expand(K.L(str(r.long), t.fb, 12, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))]), [8, 4, 8, 5]))
	return v

var _flashed := ""  # the turn last flashed

# As a turn starts: the ring on its token (the DM's map), or the glow round this player's name (the
# sheet; their token when the map covers it). Once a turn; one that isn't on screen yet waits.
func _flash_turn() -> void:
	if _waits or int(net.fight.get("round", 0)) <= 0:
		return
	var key := "%s:%s:%s" % [str(net.fight.get("id", "")), str(net.fight.round), str(net.fight.get("cur", ""))]
	if key == _flashed:
		return
	var e := Fight.entry(net.fight, str(net.fight.get("cur", "")))
	var on_map: bool = _on_map and _map != null and is_instance_valid(_map) and _map.has_method("turn_flash")
	if net.is_dm():
		if on_map:
			_flashed = key
			_map.turn_flash(str(e.get("id", "")), _flash_words(e))
		return
	_flashed = key
	var rs := _flash_words(e) if net.is_my_turn() else []
	if rs.is_empty():
		return
	var sh = _sheet()
	if sh != null and sh.has_method("remind") and sh.remind(rs):
		return
	if on_map:
		_map.turn_flash(str(e.id), rs)

# The ring's few words: what's due now first (Burning, Regeneration), two in all.
func _flash_words(e: Dictionary) -> Array:
	var due := _due_rows().filter(func(r): return str(r.short) != "" and r.at == "start" and not r.has("did"))
	return (due.map(func(r): return {"key": "rage" if str(r.get("h", {}).get("type", "")) == "fire" else ("hp" if r.kind == "regen" else "effect"), "short": r.short, "long": "%s: %s" % [r.lead, r.text], "tone": "warn", "col": tone_col(t, "warn")}) + _turn_reminders(e)).slice(0, Reminders.MOST)

func _mark_why(m: Dictionary) -> String:
	var n := int(m.get("left", 0))
	return str(m.get("more", m.n)) + ((": %d round%s left" % [n, "" if n == 1 else "s"]) if n > 0 else "")

# On the bar: a round chip, rounds left (or the exhaustion's level) in its corner.
func _mark_dot(m: Dictionary, sz: float) -> Control:
	var col := _mark_col(m)
	var badge := str(m.get("badge", int(m.left) if int(m.get("left", 0)) > 0 else ""))
	var c := K.drawn(Vector2(sz, sz), func(c: Control):
		var at := c.size / 2.0
		var r := sz * K.S / 2.0
		c.draw_circle(at, r, Color(t.bg.fill2, 1.0))
		c.draw_circle(at, r, Color(col, 0.2))
		c.draw_arc(at, r - 0.6 * K.S, 0, TAU, 24, Color(col, 0.85), 1.1 * K.S, true)
		K.draw_glyph(c, str(m.key), col, sz, 0.58, at)
		if badge != "":
			var br := 4.6 * K.S
			var ba := at + Vector2(r - 2.6 * K.S, r - 2.6 * K.S)
			c.draw_circle(ba, br, col)
			var fs := int(8.0 * K.S)
			var w: float = t.fb.get_string_size(badge, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			c.draw_string(t.fb, ba + Vector2(-w / 2.0, fs * 0.35), badge, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, t.bg.fill2))
	c.tooltip_text = _mark_why(m)
	c.mouse_filter = Control.MOUSE_FILTER_PASS
	c.name = "Mark_" + str(m.key)
	return c

const DOT := 17.0

# A face's chips on the bar, always as tall (a face with none keeps its place in the row).
func _mark_dots(e: Dictionary) -> Control:
	var hb := K.HB(1)
	hb.name = "Marks"
	hb.custom_minimum_size.y = DOT * K.S
	hb.mouse_filter = Control.MOUSE_FILTER_PASS
	var ms := _marks(e)
	var n := ms.size() if ms.size() <= 3 else 3
	for k in n:
		hb.add_child(_mark_dot(ms[k], DOT))
	if ms.size() > n:
		var more := K.center_v(K.L("+%d" % (ms.size() - n), t.fb, 10, t.text2))
		more.tooltip_text = "\n".join(ms.slice(n).map(_mark_why))
		hb.add_child(more)
	return hb

# In the list: icon, word and rounds in a pill.
func _mark_pill(m: Dictionary) -> Control:
	var col := _mark_col(m)
	var n := int(m.get("left", 0))
	var p := K.P({"fill": Color(col, 0.16), "radius": 10, "border": Color(col, 0.6), "bw": 1.0},
		K.HB(3, [K.center_v(K.glyph(str(m.key), col, 13, 0.8)), K.center_v(K.L(str(m.n) + ((" %d" % n) if n > 0 else ""), t.fb, 11, col))]), [6, 1, 8, 1])
	p.tooltip_text = _mark_why(m)
	p.mouse_filter = Control.MOUSE_FILTER_PASS
	p.name = "Mark_" + str(m.key)
	return p

func _down(e: Dictionary) -> bool:
	if str(e.get("dev", "")) != "":
		return str(_player_death(e).get("state", "")) != ""
	for tk in (_map._tokens() if _map != null else (net.table_tokens() if net != null else [])):
		if tk is Dictionary and str(tk.get("id", "")) == str(e.id):
			return tk.has("hp") and int(tk.hp) <= 0
	return false

# Dead: a monster at 0 HP (as its token on the map shows it), or a player whose death saves ran out.
func _dead(e: Dictionary) -> bool:
	if str(e.get("dev", "")) != "":
		return str(_player_death(e).get("state", "")) == "dead"
	# (A troll at 0 isn't dead yet: only the DM's screen says so, till its turn comes.)
	return _down(e) and not (net != null and net.is_dm() and TurnDue.clings(net, str(e.id)))

func _hp(e: Dictionary) -> String:
	if _map == null or not net.is_dm():
		return ""
	for tk in _map._tokens():
		if str(tk.get("id", "")) == str(e.id) and tk.has("hp"):
			return "%d HP" % int(tk.hp) + (" · not dead yet" if int(tk.hp) <= 0 and TurnDue.clings(net, str(e.id)) else "")
	return ""

# ---------- the dead (core/bodies.gd): one line for those that are a loot bag now, or off the map ----------

var _dead_open := false  # their rows are shown too

func _off_order(e) -> bool:
	if not (e is Dictionary) or str(e.get("dev", "")) != "" or str(e.get("art", "")) == "" or str(e.get("id", "")) == str(net.fight.get("cur", "")):
		return false
	for tk in (_map._tokens() if _map != null and is_instance_valid(_map) else net.table_tokens()):
		if tk is Dictionary and str(tk.get("id", "")) == str(e.id):
			return Bodies.cleared(tk)
	return false

# The rows in the order's own order, without the dead while they're folded away.
func _in_order(f: Dictionary, dead: Array) -> Array:
	var list := _seen_list(f)
	return list if _dead_open else list.filter(func(e): return not (e in dead))

func _fold_dead() -> void:
	_dead_open = not _dead_open
	_dirty = true

# "2 dead · 75 XP" (the XP: the DM's alone).
func _dead_row(dead: Array) -> Control:
	var xp := 0
	for e in dead:
		xp += int(Monsters.of(e).get("xp", 0))
	var row := K.P({"fill": Color(t.text, 0.04), "radius": 10, "border": Color(t.text2, 0.3), "bw": 1.0},
		K.HB(8, [K.center_v(K.glyph("skull", t.text2, 18)), K.expand(K.center_v(K.L("%d dead%s" % [dead.size(), " · %d XP" % xp if net.is_dm() and xp > 0 else ""], t.fb, 13, t.text2))), K.center_v(K.L("Hide" if _dead_open else "Show", t.fb, 12, t.accent))]), [8, 6, 10, 6])
	row.name = "DeadRow"
	row.mouse_filter = Control.MOUSE_FILTER_STOP
	row.tooltip_text = "Hide them" if _dead_open else "Show them"
	K.on_tap(row, _fold_dead)
	return row

func _chip(text: String, fn: Callable, main := false, size := 13.0) -> Control:
	return _chip_of(K.L(text, t.fb, size, t.bg.fill2 if main else t.text, HORIZONTAL_ALIGNMENT_CENTER), fn, main)

func _chip_of(what: Control, fn: Callable, main := false) -> Control:
	var p := K.P({"fill": Color(t.accent, 0.92) if main else Color(t.bg.fill2, 0.95), "radius": 14,
		"border": Color(t.accent, 0.5), "bw": 1.0}, what, [10, 5, 10, 5])
	K.on_tap(p, fn)
	# After on_tap (it sets PASS): a chip inside a row that taps too (Attack ▾ on the monster's
	# row) is the only one tapped; the row's pop-up opened with it (seen 2026-12-09).
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	return p

func _panel(content: Control, pad := [8, 6, 8, 6]) -> Control:
	# Over the map a little of it shows through; over the sheet, solid (the gauntlet, 2026-12-15: the
	# Gear tab's rows showed through the turn strip's and card's words).
	var p := K.P({"fill": Color(t.bg.fill2, 0.93 if _on_map else 1.0), "radius": 14, "border": Color(t.accent, 0.3), "bw": 1.0, "shadow": true}, content, pad)
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	return p

# Its initiative, or (the house rule init "order", core/fight.gd party_first) its place in the party: "#2".
static func _init_text(e: Dictionary) -> String:
	return "#%d" % int(e.ord) if e.has("ord") else str(int(e.init))

func _round_text(f: Dictionary) -> String:
	var pre := "Waiting · " if _waits else ""
	if _between_here(f):
		return pre + "Round %d over · moves outside" % (int(net.walk.btw.get("r", 1)) - 1)
	if int(f.get("round", 0)) == 0:
		var w := Fight.waiting(f).size()
		return pre + "Initiative" + (" · %d to roll" % w if w > 0 else "")
	return pre + "Round %d" % int(f.round)

# ---------- the players outside the fight (core/table_net.gd walk_by_rounds; the user's pick B,
# 2026-12-21, mockups/shots/app/walk-in-fight-options.jpg): a row after the fight's last, "Outside:
# Boston, Eri", lit while they move between the rounds; the DM's question there the first time, and
# after Stay with the fight, "Skipped · Let them move". ----------

# The moves outside this fight are on now (its round is over, the next not begun).
func _between_here(f: Dictionary) -> bool:
	return net.between_on() and str(net.walk.btw.get("f", "")) == str(f.get("id", ""))

func _next_text(f: Dictionary, plain: String) -> String:
	if int(f.get("round", 0)) == 0:
		return "Begin ›"
	return "Back to the fight ›" if _between_here(f) else plain

# The row (the list), or null: Turns off, nobody outside, or the fight not begun.
func _outside_row(f: Dictionary) -> Control:
	if not net.walk_by_rounds() or int(f.get("round", 0)) < 1:
		return null
	var order: Array = net.walk_order()
	if order.is_empty():
		return null
	var on := _between_here(f)
	var ask: bool = on and net.walk.btw.get("ask", false) == true
	var dm: bool = net.is_dm()
	var now: String = net.walk_mover() if on else ""
	var names := ", ".join(order.map(func(d): return net.walk_name(d)))
	var title := ("%s's move%s" % [net.walk_name(now), " · away" if net.walk_away(now) else ""]) if now != "" else "Outside: " + names
	var sub := ""
	if net.walk_stay():
		sub = "Skipped: staying with the fight"
	elif ask:
		sub = "Their moves now, one at a time? Ask the table first." if dm else "The DM is asking the table"
	elif on:
		var after: Array = net.between_left().filter(func(d): return d != now).map(func(d): return net.walk_name(d))
		sub = ("then " + ", ".join(after)) if after.size() else "then the next round"
	else:
		sub = "their moves, after the round"
	var info := K.VB(0, [K.L(title, t.fb, 14, t.text if on else t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"clip": true}),
		K.L(sub, t.fb, 11, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})])
	var mark := K.L("↦", t.fn, 15, t.accent if on else t.text2, HORIZONTAL_ALIGNMENT_CENTER)
	mark.custom_minimum_size.x = 26 * K.S
	var line := K.HB(8, [K.center_v(mark), K.expand(info)])
	if dm and net.walk_stay():
		var let := _chip("Let them move", func(): net.walk_op("out_let"))
		let.name = "OutsideLet"
		let.tooltip_text = "Their moves again, after this round"
		line.add_child(K.center_v(let))
	var v := K.VB(6, [line])
	if dm and ask:
		var st := _chip("Stay with the fight", func(): net.walk_op("out_stay"))
		st.name = "OutsideStay"
		st.tooltip_text = "Skip the players outside the fight until it's over"
		var go := _chip("Their moves", func(): net.walk_op("out_go"), true)
		go.name = "OutsideGo"
		go.tooltip_text = "The players outside the fight move, one at a time"
		v.add_child(K.HB(6, [K.expand(K.gap(0)), st, go]))
	var row := K.P({"fill": Color(t.accent, 0.18) if on else Color(t.text, 0.02), "radius": 10, "border": Color(t.accent, 0.7) if on else Color(t.text2, 0.25), "bw": 1.0},
		v, [6, 4, 8, 4])
	row.name = "OutsideRow"
	row.mouse_filter = Control.MOUSE_FILTER_PASS
	return row

# The bar's: a small chip after the faces, gold while they move.
func _outside_chip(f: Dictionary) -> Control:
	if not net.walk_by_rounds() or int(f.get("round", 0)) < 1 or net.walk_order().is_empty():
		return null
	var on := _between_here(f)
	var c := K.P({"fill": t.accent if on else Color(0, 0, 0, 0), "radius": 12, "border": t.accent if on else Color(t.text2, 0.5), "bw": 1.0},
		K.L(("Outside · skipped" if net.walk_stay() else "Outside · %d" % net.walk_order().size()), t.fb, 11, t.bg.fill2 if on else t.text2), [8, 2, 8, 2])
	c.name = "OutsideChip"
	c.tooltip_text = "The players outside the fight: their moves after each round"
	return c

# ---------- A: the bar ----------

var _cur_face: Control = null  # whose turn it is, on the bar: kept in view (_layout)
var _face_x := 0  # where the bar's faces were scrolled to
var _face_turn := ""

func _bar(f: Dictionary, sheet_only: bool) -> Control:
	var hb := K.HB(8)
	if net.is_dm():
		hb.add_child(_back_btn(f, true))
	var rt := _round_text(f)
	if _area.size.x < 600 * K.S and rt.begins_with("Round ") and rt.count(" ") == 1:
		# A phone: the number under the word, the room for the faces.
		hb.add_child(K.center_v(K.VB(-2, [K.L("Round", t.fb, 10, t.text2, HORIZONTAL_ALIGNMENT_CENTER), K.L(rt.substr(6), t.fb, 15, t.text2, HORIZONTAL_ALIGNMENT_CENTER)])))
	else:
		hb.add_child(K.center_v(K.L(rt, t.fb, 12, t.text2)))
	var faces := K.HB(6)
	var cur := str(f.get("cur", ""))
	var small := 26.0 if sheet_only else 30.0
	_cur_face = null
	var dead: Array = _seen_list(f).filter(_off_order)
	for e in _in_order(f, dead):
		var on := str(e.id) == cur
		var waiting: bool = e.get("init") == null
		var col := K.VB(1)
		var pd := _player_death(e)
		if not pd.is_empty() and pd.state == "down":
			col.add_child(K.center(DeathSaves.pips(t, int(pd.success), int(pd.fail), 7.0)))
		elif not pd.is_empty():
			col.add_child(K.L("Stable" if pd.state == "stable" else "Dead", t.fb, 9, t.success if pd.state == "stable" else t.danger, HORIZONTAL_ALIGNMENT_CENTER))
		else:
			col.add_child(K.center(_mark_dots(e)))
		col.add_child(K.center(_face(e, small + (8 if on else 0), on, waiting or _down(e), _dead(e))))
		col.add_child(K.L("?" if waiting else _init_text(e), t.fn, 10, t.accent if on else t.text2, HORIZONTAL_ALIGNMENT_CENTER))
		col.mouse_filter = Control.MOUSE_FILTER_STOP
		K.on_tap(col, _detail.bind(str(e.id)))
		faces.add_child(col)
		if on:
			_cur_face = col
	var sc := ScrollContainer.new()
	sc.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	if dead.size():
		var dc := _chip_of(K.HB(3, [K.center_v(K.glyph("skull", t.bg.fill2 if _dead_open else t.text2, 15)), K.center_v(K.L(str(dead.size()), t.fb, 13, t.bg.fill2 if _dead_open else t.text2))]), _fold_dead, _dead_open)
		dc.name = "DeadChip"
		dc.tooltip_text = "Hide the dead" if _dead_open else "%d dead: show them" % dead.size()
		faces.add_child(K.center_v(dc))
	var oc := _outside_chip(f)
	if oc != null:
		faces.add_child(K.center_v(oc))
	sc.add_child(faces)
	sc.mouse_filter = Control.MOUSE_FILTER_PASS
	_scroll = sc
	_inner = faces
	hb.add_child(sc)
	if net.is_dm():
		hb.add_child(K.center_v(_chip(_next_text(f, "Next ›"), func(): net.fight_op({"op": "next"}), true)))
	if not sheet_only:
		var sw := _chip("≡", func():
			_set_tracker("list")
			_dirty = true)
		sw.tooltip_text = "Show the turn order as a list"
		hb.add_child(K.center_v(sw))
	if not net.is_dm() and not net.is_my_turn():
		hb.add_child(K.center_v(_heart()))
	if net.is_dm():
		hb.add_child(K.center_v(_chip("End", _end_fight)))
	var hurt := [] if sheet_only else _hurt_start(f)
	# A phone's DM: the reminder under the faces.
	var rem: Control = _reminder_lines(Fight.entry(f, cur)) if net.is_dm() and hurt.is_empty() else null
	if rem != null:
		rem.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		rem.custom_minimum_size.x = minf(340 * K.S, _area.size.x - 40 * K.S)
		return _panel(K.VB(6, [hb, rem]))
	if not hurt.is_empty():
		var line := _hurt_line(f, hurt)
		line.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		line.custom_minimum_size.x = 320 * K.S
		return _panel(K.VB(6, [hb, line]))
	return _panel(hb)

# ---------- the DM: the monster on its turn ----------
# Who it attacks is picked in its row in the list (_turn_panel), or on its card with the turn order
# as a bar or on a phone (ui/dm_card.gd target_chips): the bar's Attack ▾ went with the UI audit #1
# (the user's pick C, 2026-12-20; it was a second picker, in its own look, beside the card's).

# The DM, on a monster's turn, with the map on screen: {e: its entry, tk: its token}, or {}.
func _monster_now() -> Dictionary:
	if not net.is_dm() or not _on_map or _map == null or not is_instance_valid(_map):
		return {}
	var e := Fight.entry(net.fight, str(net.fight.get("cur", "")))
	if e.is_empty() or str(e.get("dev", "")) != "":
		return {}
	for tk in _map._tokens():
		if str(tk.get("id", "")) == str(e.id):
			return {"e": e, "tk": tk}
	return {}

# ---------- B: a monster's turn in the list ----------
# The user's pick B, 2026-12-19 (mockups/shots/app/tracker-attacks-options.jpg; Gabe, game night
# 2026-12-18, closed the monster card and couldn't find its roll again): on its turn, in the DM's
# list, its row opens by itself: "Attacking" with its attacks counted against its Multiattack, the
# players as chips (the user's idea, 2026-12-19: "show the players names as chips"; 12 players fit,
# mockups/shots/app/tracker-targets-options.jpg C), its attacks and their answer (ui/dm_card.gd
# turn_panel). Its move under the chips (ui/dm_card.gd move_line). A tap on its row (or any row)
# opens that one's card (the UI audit #4, 2026-12-20: _detail); the Card chip went with it.

var _turn_box: Control = null  # the open monster's box in the list, to scroll to

# Whether the list shows this monster's attacks now (ui/dm_card.gd leaves them off its card then).
func shows_attacks(id: String) -> bool:
	if not active or net == null or not net.in_fight() or not _on_map or not list_mode() or not is_visible_in_tree():
		return false
	var m := _monster_now()
	return not m.is_empty() and str(m.e.id) == id

func _turn_panel(m: Dictionary) -> Control:
	var DmCard = load("res://ui/dm_card.gd")
	var me: Dictionary = m.tk
	var cnt: Array = DmCard.attack_count(_map, me)
	var v := K.VB(6)
	var rem := _reminder_lines(m.e)
	if rem != null:
		v.add_child(rem)
	v.add_child(K.HB(6, [K.expand(K.center_v(K.L("Attacking", t.fb, 12, t.accent))), DmCard.attack_counter(t, int(cnt[0]), int(cnt[1]))]))
	# Who, then its move (the UI audit #1 + #2, the user's pick C, 2026-12-20: the whole turn here,
	# the card only its stat block), then its attacks.
	var again := func(): _dirty = true
	v.add_child(DmCard.target_chips(_map, me, again))
	if rem == null or _map.held_by(me) == "":  # held: the reminder has said so
		var mvl: Control = DmCard.move_line(_map, me, again)
		if mvl != null:
			v.add_child(mvl)
	v.add_child(DmCard.turn_panel(_map, me))
	var p := K.P({"fill": Color(t.accent, 0.07), "radius": 10, "border": Color(t.accent, 0.55), "bw": 1.0}, v, [8, 6, 8, 8])
	p.name = "MonsterTurn"
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	return p

# ---------- B: the list ----------

func _list(f: Dictionary, strip: Control = null) -> Control:
	_turn_box = null
	var v := K.VB(4)
	if strip != null:
		v.add_child(strip)
	var head := K.HB(6, [K.expand(K.L(_round_text(f), t.fh, 16, t.accent))])
	if not (_map != null and is_instance_valid(_map) and _map.has_method("dock_ok") and _map.dock_ok()):
		# The bar's switch, but not in the DM's column (always the list there).
		var sw := _chip("▭", func():
			_set_tracker("bar")
			_dirty = true)
		sw.tooltip_text = "Show the turn order as a bar"
		head.add_child(sw)
	if net.is_dm():
		head.add_child(_chip("End", _end_fight))
	elif not net.is_my_turn():
		head.add_child(_heart())
	v.add_child(head)
	var rows := K.VB(3)
	var cur := str(f.get("cur", ""))
	var m := _monster_now()
	var dead: Array = _seen_list(f).filter(_off_order)
	for e in _in_order(f, dead) + ([null] if dead.size() else []):
		if e == null:
			rows.add_child(_dead_row(dead))
			continue
		var on := str(e.id) == cur
		var waiting: bool = e.get("init") == null
		var info := K.VB(0)
		info.add_child(K.L(str(e.name), t.fb, 14, t.text if not _down(e) else t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"clip": true}))
		var marks := _marks(e)
		var hp := _hp(e)
		var pd := _player_death(e)
		if not pd.is_empty():
			# A player down at 0 HP: their death saves (the DM sees every pass or fail).
			var dl := K.HB(6, [K.center_v(K.L("Stable" if pd.state == "stable" else ("Dead" if pd.state == "dead" else "Down"), t.fb, 11, t.danger if pd.state != "stable" else t.success))])
			if pd.state == "down":
				dl.add_child(K.center_v(DeathSaves.pips(t, int(pd.success), int(pd.fail), 11.0)))
			info.add_child(dl)
		elif marks.is_empty() and hp != "":
			info.add_child(K.L(hp, t.fb, 11, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"clip": true}))
		elif marks.size():
			var flow := K.flow(4, 3)
			flow.name = "Marks"
			flow.mouse_filter = Control.MOUSE_FILTER_PASS
			if hp != "":
				flow.add_child(K.L(hp, t.fb, 11, t.text2))
			for m2 in marks:
				flow.add_child(_mark_pill(m2))
			info.add_child(flow)
		var num := K.L("?" if waiting else _init_text(e), t.fn, 15, t.accent if on else t.text2, HORIZONTAL_ALIGNMENT_CENTER)
		num.custom_minimum_size.x = 26 * K.S
		var line := K.HB(8, [K.center_v(num), K.center_v(_face(e, 28, on, waiting or _down(e), _dead(e))), K.expand(info)])
		var cc := _card_chip(str(e.id))
		if cc != null:
			line.add_child(K.center_v(cc))
		var atk := on and not m.is_empty() and str(m.e.id) == str(e.id)
		var row := K.P({"fill": Color(t.accent, 0.18) if on else Color(t.text, 0.04), "radius": 10, "border": Color(t.accent, 0.7) if on else Color(0, 0, 0, 0), "bw": 1.0},
			line, [6, 4, 8, 4])
		row.mouse_filter = Control.MOUSE_FILTER_STOP
		K.on_tap(row, _detail.bind(str(e.id)))
		rows.add_child(row)
		if atk:
			# Its turn: its row opens by itself (the user's pick B, 2026-12-19).
			_turn_box = _turn_panel(m)
			_turn_box.set_meta("row", row)
			rows.add_child(_turn_box)
		elif on and net.is_dm():
			var rem := _reminder_lines(e)  # a player's turn: what the DM should have in mind
			if rem != null:
				rows.add_child(rem)
	var orow := _outside_row(f)
	if orow != null:
		rows.add_child(orow)
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	K.slim_scrollbar(sc, t)
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(rows)
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll = sc
	_inner = rows
	v.add_child(sc)
	var hurt := _hurt_start(f)
	if not hurt.is_empty():
		v.add_child(_hurt_line(f, hurt))
	if net.is_dm():
		var nx := _chip(_next_text(f, "Next turn ›"), func(): net.fight_op({"op": "next"}), true, 14)
		nx.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		# The save call (the user, 2026-12-09): any players, for anything (a trap, a spell the map doesn't know).
		var sv := _chip("Call a save", func(): load("res://ui/save_call.gd").open(get_tree(), t, net), false, 14)
		sv.name = "CallSave"
		sv.tooltip_text = "Call a save: their phones ask them to roll"
		# Hurt or heal players for anything else: a fall, a potion (ui/hurt_heal.gd).
		var hh := _chip("Hurt / heal", func(): load("res://ui/hurt_heal.gd").open(get_tree(), t, net), false, 14)
		hh.name = "HurtHeal"
		hh.tooltip_text = "Damage, healing or temp HP for players: typed or rolled"
		# Back on the left and Next on the right, the save call and Hurt / heal under them: the four don't
		# fit across the narrow column (dm_column check).
		v.add_child(K.HB(6, [_back_btn(f, false), nx]))
		for b2 in [sv, hh]:
			b2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		v.add_child(K.HB(6, [sv, hh]))
		# The DM's +1 attack for a player (Haste, a magic item) is on that player's card now, by "In
		# the order" (the UI audit's odd controls, 2026-12-20: it took a row here on every player's turn).
	return _panel(v, [10, 8, 10, 10])

# ---------- the DM, before Begin: monsters still hurt from before ----------
# B (the user's pick, 2026-12-09: mockups/shots/app/dm-full-hp-options.png): "Bandit and Goblin
# start hurt" with Full HP, above Begin; asked once at the start ("after that don't show again"):
# Full HP or Keep answers it, and Begin keeps them as they are.

var _hp_asked := ""  # the fight (its id) whose question was answered

# The monsters in this fight, up but under their full HP: [{id, name, hp, max}].
func _hurt_start(f: Dictionary) -> Array:
	if not net.is_dm() or _map == null or not is_instance_valid(_map) or int(f.get("round", 0)) != 0 or _hp_asked == str(f.get("id", "")):
		return []
	var ids := {}
	for e in f.get("list", []):
		ids[str(e.get("id", ""))] = true
	var out := []
	for tk in _map._tokens():
		if not ids.has(str(tk.get("id", ""))) or tk.get("me", false) or str(tk.get("owner", "")) != "" or not tk.has("hp"):
			continue
		var mx := int(tk.get("hp_max", load("res://core/monsters.gd").of(tk).get("hp", 0)))
		if int(tk.hp) > 0 and int(tk.hp) < mx:
			out.append({"id": str(tk.id), "name": str(tk.get("name", "")), "hp": int(tk.hp), "max": mx})
	return out

func _hurt_line(f: Dictionary, hurt: Array) -> Control:
	var names: Array = hurt.map(func(x): return str(x.name))
	var who: String = ("%d monsters" % names.size()) if names.size() > 3 else (names[0] if names.size() == 1 else ", ".join(names.slice(0, -1)) + " and " + str(names[-1]))
	var title := K.L("%s start%s hurt" % [who, "s" if names.size() == 1 else ""], t.fb, 12, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})
	var sub := K.L(" · ".join(hurt.map(func(x): return "%s %d/%d" % [x.name, x.hp, x.max])), t.fb, 10, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"clip": true})
	var fid := str(f.get("id", ""))
	var full := _chip("Full HP", func(): _full_hp(fid, hurt), true, 12)
	full.tooltip_text = "Every monster here back to its full hit points"
	var keep := _chip("Keep", func():
		_hp_asked = fid
		_dirty = true, false, 12)
	keep.tooltip_text = "They start the fight as hurt as they are"
	var box := K.P({"fill": Color(t.accent, 0.16), "radius": 10, "border": Color(t.accent, 0.8), "bw": 1.0},
		K.HB(6, [K.expand(K.VB(1, [title, sub])), K.center_v(full), K.center_v(keep)]), [10, 6, 6, 6])
	box.mouse_filter = Control.MOUSE_FILTER_STOP
	return box

func _full_hp(fid: String, hurt: Array) -> void:
	_hp_asked = fid
	if _map != null and is_instance_valid(_map):
		for x in hurt:
			for tk in _map._tokens():
				if str(tk.get("id", "")) == str(x.id):
					tk["hp_max"] = int(x.max)
					tk["hp"] = int(x.max)
		_map._changed()
		if _map._sel >= 0:
			_map._show_token_bar()
		_map._canvas.queue_redraw()
		var names: Array = hurt.map(func(x): return str(x.name))
		net.log_put({"k": "fight", "text": "%s back to full HP for the fight." % ", ".join(names), "at": Time.get_unix_time_from_system()})
	_dirty = true

# What the DM picked for each enemy still standing (core/bodies.gd FATES), kept while this fight lasts:
# "Not yet" and End again finds it as it was. {the fight's id: {entry id: "fled" | "surrendered"}}.
var _fate_pick := {}

func _end_fight(why := "", clear := false) -> void:
	var body := [K.L(why, t.fb, 15, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})] if why != "" else []
	var fid := str(net.fight.get("id", ""))
	if not _fate_pick.has(fid):
		_fate_pick = {fid: {}}
	var picks: Dictionary = _fate_pick[fid]
	var clear_log := [clear]
	# on: there's XP or loot to give out. The buttons go by it, so the card is made again when it turns.
	var share := {"on": false, "turned": func(): _end_fight.call_deferred(why, clear_log[0])}
	var foes := K.VB(5)
	foes.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var sum := K.L("", t.fb, 14, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})
	sum.name = "ToShare"
	_fate_rows(foes, sum, picks, share)
	if foes.get_child_count() > 0:
		var fsc := ScrollContainer.new()
		fsc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		K.slim_scrollbar(fsc, t)
		fsc.add_child(foes)
		# As tall as its rows, up to 40% of the screen; they're measured once they're on the screen, so
		# the card is put in the middle again then.
		var fit := func():
			if is_instance_valid(fsc) and is_instance_valid(foes):
				fsc.custom_minimum_size.y = minf(foes.get_combined_minimum_size().y, get_viewport_rect().size.y * 0.4)
				if is_instance_valid(_pop) and _pop.has_meta("place"):
					_pop.get_meta("place").call_deferred()
		fit.call()
		foes.minimum_size_changed.connect(fit)
		body.append(fsc)
	else:
		foes.free()
	sum.visible = share.on  # (in the card either way: the rows write in it, and it goes when the card goes)
	body.append(sum)
	# With another fight waiting (the party split), which one (the gauntlet, 2026-12-15).
	var title := "End %s?" % Fight.label(net.fight) if not net.held.is_empty() else "End the fight?"
	# The UI audit #8 (the user's pick B, 2026-12-20: mockups/shots/app/ui-audit-08-end-fight.jpg): End
	# was one of three buttons in three places (the table menu's Clear all targets, History's Clear the
	# history). The targets go with it now, Undo on the banner; a tick for the history, off (kept:
	# the players scroll back through it; History has its own Clear).
	body.append(K.L("The targets (arrows) go too." if net.held.is_empty() else "Its targets (arrows) go too; the other fight's stay.", t.fb, 13, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	var RewardsLog = load("res://ui/rewards_log.gd")
	var box := K.HB(0)
	var draw_tick := func():
		for c in box.get_children():
			c.queue_free()
		var row := K.HB(10, [K.center_v(RewardsLog._tick(t, clear_log[0])), K.center_v(K.L("Clear the history too", t.fb, 14, t.text))])
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		for c in row.find_children("*", "Control", true, false):
			c.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_child(row)
	draw_tick.call()
	var tick := K.P({"fill": Color(0, 0, 0, 0), "radius": 8}, box, [2, 6, 10, 6])
	tick.name = "ClearHistoryTick"
	tick.mouse_filter = Control.MOUSE_FILTER_STOP
	K.on_tap(tick, func():
		clear_log[0] = not clear_log[0]
		draw_tick.call())
	body.append(K.HB(0, [tick, K.expand(K.gap(0))]))
	var end := func(quiet: bool):
		_close_pop()
		net.fates[fid] = picks.duplicate()
		net.quiet_end = quiet
		_end_now(clear_log[0], picks.keys().filter(func(id): return picks[id] == "fled"))
	# "End and share ›" opens Rewards, as End it did; "End only" leaves them waiting there.
	_popup(title, body, [["End and share ›", end.bind(false)], ["End only", end.bind(true)], ["Not yet", _close_pop]] if share.on
		else [["End it", end.bind(false)], ["Not yet", _close_pop]])

# End fight's enemies (the user's pick, 2026-12-24: mockups/shots/app/dead-enemies-options.jpg): the
# dead in one line, then each one still standing with Fled (XP, no loot), Surrendered (both) or Still
# fighting (nothing), and what there is to share. Built again on each pick.
func _fate_rows(v: VBoxContainer, sum: Label, picks: Dictionary, share: Dictionary) -> void:
	for c in v.get_children():
		v.remove_child(c)
		c.queue_free()
	var toks: Array = net.table_tokens()
	if toks.is_empty() and _map != null and is_instance_valid(_map):
		toks = _map._tokens()
	var r: Dictionary = Rewards.from_fight(net.fight, net.combat_log, toks, Time.get_unix_time_from_system(), picks)
	if r.who.is_empty():
		share.on = false
		return  # no players in it: nobody to share with
	var dead: Array = r.foes.filter(func(fo): return not fo.get("up", false))
	var up: Array = r.foes.filter(func(fo): return fo.get("up", false))
	var ids := {}
	for e in net.fight.get("list", []):
		ids[str(e.get("id", ""))] = true
	up = up.filter(func(fo): return ids.has(str(fo.id)))  # one that walked out of the room isn't in it now
	if dead.size():
		var xp := 0
		for fo in dead:
			xp += int(fo.xp)
		var names: String = net._and(dead.slice(0, 4).map(func(fo): return MonsterNames.short(str(fo.name)))) if dead.size() < 5 else "%d enemies" % dead.size()
		v.add_child(K.P({"fill": Color(t.text, 0.05), "radius": 10}, K.HB(8, [K.center_v(K.glyph("skull", t.text2, 20)), K.expand(K.VB(0, [K.L(names, t.fb, 14, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"clip": true}),
			K.L("Dead · %d XP" % xp, t.fb, 11, t.text2)]))]), [8, 5, 10, 5]))
	var again := func():
		var was: bool = share.on
		_fate_rows(v, sum, picks, share)
		if share.on != was:
			share.turned.call()
	var row := func(what: Control, name: String, now: String, pick: Callable) -> void:
		var chips := K.HB(5)
		for x in Bodies.FATES:
			var k: String = x[0]
			var c := _chip(str(x[1]), func():
				pick.call(k)
				again.call(), now == k, 12)
			c.name = "Fate_%s_%s" % [name, k if k != "" else "fighting"]
			chips.add_child(c)
		chips.size_flags_horizontal = Control.SIZE_SHRINK_END
		var side := get_viewport_rect().size.x >= 480 * K.S  # a phone held upright: the choices under the name
		v.add_child(K.P({"fill": Color(t.text, 0.05), "radius": 10}, K.HB(6, [K.expand(K.center_v(what)), K.center_v(chips)]) if side else K.VB(5, [what, chips]), [8, 6, 8, 6]))
	# The DM's NPCs last, and never in "All": one may be the party's friend.
	var npcs := {}
	for tk in toks:
		if tk is Dictionary and str(tk.get("npc", "")) != "":
			npcs[str(tk.get("id", ""))] = true
	var mine: Array = up.filter(func(fo): return npcs.has(str(fo.id)))
	up = up.filter(func(fo): return not npcs.has(str(fo.id)))
	if up.size() > 2:
		var same := str(picks.get(str(up[0].id), ""))
		if up.any(func(fo): return str(picks.get(str(fo.id), "")) != same):
			same = "?"
		row.call(K.L("All %d standing" % up.size(), t.fb, 14, t.accent), "all", same, func(k: String):
			for fo in up:
				picks[str(fo.id)] = k)
	for fo in up + mine:
		var id := str(fo.id)
		var fate := str(picks.get(id, ""))
		var n := 0
		for g in Loot.gear_of(Monsters.stats(str(fo.art), "")):
			n += int(g.qty)
		var gives: String = {"fled": "%d XP · no loot" % int(fo.xp), "surrendered": "%d XP · %s" % [int(fo.xp), _count(n, "item")]}.get(fate, "Your NPC" if npcs.has(id) else "Nothing for it")
		row.call(K.HB(8, [K.center_v(_face(Fight.entry(net.fight, id), 28, false, false)), K.expand(K.VB(0, [K.L(str(fo.name), t.fb, 14, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"clip": true}),
			K.L(gives, t.fb, 11, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"clip": true})]))]), id, fate, func(k: String): picks[id] = k)
	var items := 0
	for g in Loot.build(r):
		if str(g.get("kind", "")) == "gear" and g.get("on", false):
			items += int(g.qty)
	var xp_all := Rewards.total_xp(r)
	share.on = xp_all > 0 or items > 0
	sum.text = "%d XP" % xp_all + (" and %s" % _count(items, "item") if items > 0 else "") + " to share"

# End it: the fight ends, its targets go (the DM's map: all of them, or only this fight's with another
# waiting), the history too when ticked; the banner says so, with Undo for the targets.
static func _count(n: int, word: String) -> String:
	return "no loot" if n == 0 else "%d %s%s" % [n, word, "" if n == 1 else "s"]

func _end_now(clear_history: bool, fled: Array = []) -> void:
	var only: Dictionary = Fight.ids_in(net.fight) if not net.held.is_empty() else {}
	net.fight_op({"op": "end"})
	var mp = _map if _map != null and is_instance_valid(_map) and _map.has_method("clear_targets") else null
	var was: Dictionary = mp.clear_targets(only) if mp != null else {}
	# Those that fled leave the map; Undo puts them back with the targets.
	var names: Array = net.table_tokens().filter(func(tk): return tk is Dictionary and str(tk.get("id", "")) in fled).map(func(tk): return MonsterNames.short(str(tk.get("name", ""))))
	var off: Array = net.tokens_off(fled)
	net.fled_keep(off)
	if off.size() and mp != null:
		mp._sel = -1
		mp._show_token_bar()
	if clear_history:
		net.clear_log()
	var said := "The fight is over." + (" Targets and history cleared." if clear_history else " Targets cleared.") if mp != null else ""
	if said == "" and clear_history:
		said = "The fight is over. History cleared."
	if off.size():
		said = (said if said != "" else "The fight is over.") + " Off the map: %s." % (net._and(names) if names.size() < 5 else "the %d that fled" % names.size())
	if said == "":
		return
	net.aims_undo = (func():
		net.tokens_back(off)
		if mp != null and is_instance_valid(mp):
			mp.aims_back(was)) if off.size() or (mp != null and not was.is_empty()) else Callable()
	net.say("fight_over", said, 12, {"undo_aims": net.aims_undo.is_valid()})

# The DM: when every monster in the fight is down, "End the fight?" comes up once (the user's
# suggestion, 2026-12-07), after the damage card has gone (an Undo there would bring one back).
# "Not yet" keeps it away until a monster joins or gets up and they're all down again.
var _end_asked := ""  # the fight and its monsters when last asked
var _end_wait := ""  # all down: waiting for the cards to go

func _all_down_key(f: Dictionary) -> String:
	if not net.is_dm() or not net.in_fight():
		return ""
	var mons: Array = f.get("list", []).filter(func(e): return str(e.get("dev", "")) == "")
	if mons.is_empty():
		return ""
	var toks: Array = net.table_tokens()
	if toks.is_empty() and _map != null:
		toks = _map._tokens()
	var ids := []
	for e in mons:
		var tk: Dictionary = {}
		for x in toks:
			if x is Dictionary and str(x.get("id", "")) == str(e.id):
				tk = x
				break
		if tk.is_empty() or not tk.has("hp") or (int(tk.hp) > 0 and not load("res://ui/hit_card.gd").knocked(net, str(e.id))) or TurnDue.clings(net, str(e.id)):
			return ""
		ids.append(str(e.id))
	if TurnDue.bursts(net, true).size():
		return ""  # the last one bursts first
	return str(f.get("id", "")) + ":" + ",".join(ids)

func _check_all_down() -> void:
	if _end_wait == "":
		return
	var cards = get_tree().root.get_node_or_null("HitCards/Box")
	if (cards != null and cards.get_child_count() > 0) or is_instance_valid(_pop):
		return
	var key := _all_down_key(net.fight)
	if key == _end_wait:
		_end_asked = key
		_end_fight("Every monster is down.")
	_end_wait = ""

# ---------- one creature: conditions, place, initiative ----------
# The DM's tap on a row (or a face on the bar) opens that one's card (the UI audit #4, the user's pick
# B, 2026-12-20: mockups/shots/app/ui-audit-04-row-tap.jpg): its conditions and its place in the order
# are on it (ui/dm_card.gd fight_rows: + Add opens cond_pop, Turn order › order_pop). This pop-up is
# a player's (what's on them, their own Roll initiative), and the DM's for one with no token here.

func _detail(id: String) -> void:
	if _open_card(id):
		return
	var shown: Dictionary = net.my_fight() if _waits else net.fight  # the fight its rows are of
	var e: Dictionary = Fight.entry(shown, id)
	if e.is_empty():
		return
	for x in _seen_list(shown):  # one the fog hides is a "?" here too
		if x is Dictionary and str(x.get("id", "")) == id:
			e = x
	var dm: bool = net.is_dm()
	var own: bool = str(e.get("dev", "")) == net.device_id()
	var body := []
	var line := "Waiting for their initiative roll" if e.get("init") == null else "Initiative %d%s · %s in the order" % [int(e.init), (" (d20 %d)" % int(e.d)) if int(e.get("d", 0)) > 0 else "", _nth(Fight.place(shown, id))]
	body.append(K.L(line, t.fb, 13, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	var have := {}  # the DM's chips; a player's are _marks, which leaves out what only the DM knows
	for c in e.get("conds", []):
		have[str(c.n)] = int(c.get("left", -1))
	if have.is_empty() if dm else _marks(e).is_empty():
		body.append(K.L("No conditions.", t.fb, 13, t.text2))
	if dm:
		var rr := HFlowContainer.new()
		rr.add_theme_constant_override("h_separation", int(6 * K.S))
		rr.add_child(K.center_v(K.L("Rounds:", t.fb, 12, t.text2)))
		for n in [-1, 1, 2, 3, 10]:
			rr.add_child(_chip("until removed" if n < 0 else str(n), func():
				_rounds = n
				_detail(id), _rounds == n, 12))
		body.append(rr)
		var frm := _from_row(e, _detail.bind(id))
		if frm != null:
			body.append(frm)
		var flow := K.flow()
		var sp := _surprise_chip(e)
		if sp != null:
			flow.add_child(sp)
		for n in Play.CONDITIONS + Lasting.of(e.get("conds", [])):
			var on := have.has(n)
			var label: String = n + ((" · %d" % have[n]) if on and int(have[n]) > 0 else "")
			flow.add_child(_chip(label, func():
				net.fight_op({"op": "cond", "id": id, "n": n, "on": not on, "left": _rounds, "who": _from_now(e)})
				_from.erase(id)
				_close_pop(), on, 12))
		for hc in _harm_chips(e):
			flow.add_child(hc)
		body.append(flow)
	else:
		var flow2 := K.flow()
		for m in _marks(e):
			flow2.add_child(_mark_pill(m))
		body.append(flow2)
	var btns := []
	if own and e.get("init") == null:
		btns.append(["Roll initiative", func():
			_close_pop()
			_later = ""
			_dirty = true])
	if dm and e.get("init") != null and str(net.fight.get("cur", "")) != id and int(net.fight.get("round", 0)) > 0:
		# Gabe at the game (2026-12-11): "click on a enemy and then set it as their turn".
		btns.append(["Make it their turn", func():
			net.fight_op({"op": "set_turn", "id": id})
			_close_pop()])
	if dm:
		var i: int = Fight.index_of(net.fight, id)
		btns.append(["Earlier", func():
			net.fight_op({"op": "order", "id": id, "to": maxi(0, i - 1)})
			_close_pop()])
		btns.append(["Later", func():
			net.fight_op({"op": "order", "id": id, "to": i + 1})
			_close_pop()])
		btns.append_array(_init_btns(e))
		btns.append(["Take out of the fight", func():
			net.fight_op({"op": "remove", "id": id})
			_close_pop()])
	_popup(str(e.name), body, btns)

# The DM, with the map on screen: its token picked and its card up, beside the list (a phone: over
# the map). False when it has no token on this map (then the pop-up).
func _open_card(id: String) -> bool:
	if net == null or not net.is_dm() or not _on_map or _map == null or not is_instance_valid(_map):
		return false
	var k: int = _map._token_index(id)
	if k < 0:
		return false
	_close_pop()
	# The list beside the map: a row tap picks its token (its ring on the map), the card waits for
	# the row's Card chip (map_view card_by_button; the user's test, 2026-12-20).
	if not _map.card_by_button():
		_map.card_for = id
	_map._sel = k
	_map._show_token_bar()
	_map._canvas.queue_redraw()
	_dirty = true  # the rows' Card chips follow
	return true

# The row's Card chip, at its right end (the user, 2026-12-19 and 2026-12-20: "a button at the right
# end of the tracker for that char, it's a reference"): opens that one's card beside the list, and
# closes it when it's the one open. Null with no token of theirs on this map.
func _card_chip(id: String) -> Control:
	if net == null or not net.is_dm() or not _on_map or _map == null or not is_instance_valid(_map) or not _map.card_by_button():
		return null
	if _map._token_index(id) < 0:
		return null
	var open: bool = _map.card_for == id and _map.card_shown()
	var hb := K.HB(4, [K.center_v(K.glyph("card", t.bg.fill2 if open else t.accent, 13)), K.center_v(K.L("Card", t.fb, 12, t.bg.fill2 if open else t.accent))])
	var c := K.P({"fill": t.accent if open else Color(t.bg.fill2, 0.95), "radius": 14, "border": Color(t.accent, 0.7), "bw": 1.0}, hb, [7, 3, 9, 3])
	var mp = _map
	K.on_tap(c, func():
		if not is_instance_valid(mp):
			return
		if mp.card_for == id and mp.card_shown():
			mp.card_for = ""
			mp._show_token_bar()
			mp._canvas.queue_redraw()
		elif mp._token_index(id) >= 0:
			mp.open_card(mp._token_index(id))
		_dirty = true)
	c.mouse_filter = Control.MOUSE_FILTER_STOP
	c.name = "CardChip_" + id
	c.tooltip_text = "Close the card" if open else "Open the card: hit points, saves, conditions, the stat block"
	return c

# The card's + Add (ui/dm_card.gd fight_rows): how many rounds, then the condition (a tap puts it on,
# or takes it off).
func cond_pop(id: String) -> void:
	var e: Dictionary = Fight.entry(net.fight, id)
	if e.is_empty() or not net.is_dm():
		return
	var have := {}
	for c in e.get("conds", []):
		have[str(c.n)] = int(c.get("left", -1))
	var rr := HFlowContainer.new()
	rr.add_theme_constant_override("h_separation", int(6 * K.S))
	rr.add_child(K.center_v(K.L("Rounds:", t.fb, 12, t.text2)))
	for n in [-1, 1, 2, 3, 10]:
		rr.add_child(_chip("until removed" if n < 0 else str(n), func():
			_rounds = n
			cond_pop(id), _rounds == n, 12))
	var frm := _from_row(e, cond_pop.bind(id))
	var flow := K.flow()
	flow.name = "CondList"
	var sp := _surprise_chip(e)
	if sp != null:
		flow.add_child(sp)
	for n in Play.CONDITIONS + Lasting.of(e.get("conds", [])):
		var on := have.has(n)
		var label: String = n + ((" · %d" % have[n]) if on and int(have[n]) > 0 else "")
		var c := _chip(label, func():
			var op := {"op": "cond", "id": id, "n": n, "on": not on, "left": _rounds, "who": _from_now(e)}
			var by := _held_now(id)
			if by != "" and (n != "Prone" or _held.has(id)):  # (knocked down is no spell's to hold)
				op.merge({"by": "m:" + by, "spell": net.conc_of(by)})
			net.fight_op(op)
			_held.erase(id)
			_from.erase(id)
			_close_pop(), on, 12)
		c.name = "Cond_" + n
		flow.add_child(c)
	for hc in _harm_chips(e):
		flow.add_child(hc)
	_popup("Conditions · %s" % str(e.name), [rr, frm, _held_row(id), flow, _tired_rows(e)].filter(func(x): return x != null), [])

# A creature's Exhaustion, the level picked as on the sheet's Status: its rolls and its speed follow (core/save_edge.gd
# tired, ui/map_view.gd slowed_ft). Null for a player: theirs is on their own sheet.
func _tired_rows(e: Dictionary) -> Control:
	if str(e.get("dev", "")) != "":
		return null
	var id := str(e.id)
	var now := AttackMode.tired(e.get("conds", []))
	var row := K.flow(6, 4)
	row.name = "TiredRow"
	row.add_child(K.center_v(K.L("Exhaustion%s:" % (" (immune)" if "Exhaustion" in load("res://ui/hit_card.gd")._immune_to(Monsters.of(net.table_token(id))) else ""), t.fb, 12, t.text2)))
	for n in 7:
		var c := _chip(str(n), func():
			if n > 0 and n != now:
				net.fight_op({"op": "cond", "id": id, "n": "Exhaustion %d" % n, "on": true, "left": -1})
			if now > 0 and n != now:
				net.fight_op({"op": "cond", "id": id, "n": "Exhaustion %d" % now, "on": false, "left": -1, "swap": n > 0})
			_close_pop(), n == now, 12)
		c.name = "Tired_%d" % n
		row.add_child(c)
	if now <= 0:
		return row
	var year := Monsters.table_year()
	var said := Play.exhaustion_rule({"meta": {"rules": year}}, now).trim_suffix(" A long rest removes a level.")
	return K.VB(4, [row, K.L(said + (" Its hit points are yours to change." if now >= 6 or (now >= 4 and year != "2024") else ""), t.fb, 12, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})])

# Burning in the DM's list of conditions, and what else holds on to it now (Swallowed: core/turn_harm.gd).
func _harm_chips(e: Dictionary) -> Array:
	var id := str(e.id)
	var on := TurnHarm.chips(e)
	var fire := on.any(func(x): return x.tie == "Burning")
	var out := []
	for w in ([] if fire else [{"n": "Burning", "tie": "", "uid": ""}]) + on:
		var c := _chip(str(w.n), func():
			if w.tie != "":
				net.harm_off(id, w.tie, w.uid)
			else:
				net.harm_put(id, TurnHarm.burning(Reminders.year_of(net, e)))
			_close_pop(), w.tie != "", 12)
		c.name = "Harm_" + str(w.n).validate_node_name()
		out.append(c)
	return out

# What a monster can concentrate on (core/monsters.gd conc_spells): a tap and it does.
func conc_pop(id: String) -> void:
	var tk: Dictionary = net.table_token(id)
	var flow := K.flow()
	flow.name = "ConcList"
	for sp in Monsters.conc_spells(Monsters.of(tk), str(tk.get("ed", Monsters.table_year()))):
		flow.add_child(_chip(sp, func():
			net.conc_put(id, sp)
			_close_pop(), sp == net.conc_of(id), 12))
	_popup("Concentrating · %s" % str(tk.get("name", "")), [flow], [])

# A condition that goes when a monster stops concentrating: whose spell holds the next one, the DM's tap. The one
# whose turn it is, when its spell is one that puts a condition on. {} nobody's.
var _held := {}  # the entry it's for → the monster tapped, "" nobody

func _held_now(id: String) -> String:
	if _held.has(id):
		return str(_held[id])
	var cur := str(net.fight.get("cur", ""))
	var sp: String = net.conc_of(cur)
	return cur if sp != "" and (sp.contains("nvisib") or not load("res://core/in_app.gd").save_cond_of(sp, Monsters.table_year()).is_empty()) else ""

func _held_row(id: String) -> Control:
	var on: Array = net.fight.get("list", []).filter(func(x): return str(x.get("mconc", "")) != "")
	if on.is_empty():
		return null
	var row := K.flow(6, 4)
	row.name = "HeldRow"
	var lab := K.L("Ends with:", t.fb, 12, t.text2)
	lab.tooltip_text = "The spell that holds it: when the caster stops concentrating, the condition goes"
	row.add_child(K.center_v(lab))
	for o in [["", "no spell"]] + on.map(func(x): return [str(x.id), "%s's %s" % [Reminders.short_name(str(x.name)), str(x.mconc)]]):
		row.add_child(_chip(str(o[1]), func():
			_held[id] = str(o[0])
			cond_pop(id), _held_now(id) == str(o[0]), 12))
	return row

# Who the next Grappled, Restrained, Frightened or Charmed comes from, so the reminders can say "Held by
# Kenny": the one whose turn it is, when it's on the other side, else whoever the DM taps; "" nobody.
var _from := {}  # the entry it's for → who was tapped

func _from_now(e: Dictionary) -> String:
	if _from.has(str(e.id)):
		return str(_from[str(e.id)])
	var cur := Fight.entry(net.fight, str(net.fight.get("cur", "")))
	return str(cur.id) if not cur.is_empty() and int(net.fight.get("round", 0)) > 0 and (str(cur.get("dev", "")) == "") != (str(e.get("dev", "")) == "") else ""

func _from_row(e: Dictionary, again: Callable) -> Control:
	var others: Array = net.fight.get("list", []).filter(func(x): return (str(x.get("dev", "")) == "") != (str(e.get("dev", "")) == "") and not _dead(x))
	if others.is_empty() or not Reminders.on():
		return null
	var row := K.flow(6, 4)
	row.name = "FromRow"
	var lab := K.L("From:", t.fb, 12, t.text2)
	lab.tooltip_text = "Who holds, charms or scares it: the reminders say so when its turn starts"
	row.add_child(K.center_v(lab))
	var now := _from_now(e)
	for o in [["", "nobody"]] + others.map(func(x): return [str(x.id), Reminders.short_name(str(x.name))]):
		row.add_child(_chip(str(o[1]), func():
			_from[str(e.id)] = str(o[0])
			again.call(), now == str(o[0]), 12))
	return row

# The card's Turn order › (ui/dm_card.gd fight_rows): its initiative and place, Make it their turn
# (Gabe at the game, 2026-12-11: "click on a enemy and then set it as their turn"), Earlier, Later,
# Set initiative, Take out of the fight.
func order_pop(id: String) -> void:
	var e: Dictionary = Fight.entry(net.fight, id)
	if e.is_empty() or not net.is_dm():
		return
	var line := "Waiting for their initiative roll" if e.get("init") == null else "Initiative %d%s · %s in the order" % [int(e.init), (" (d20 %d)" % int(e.d)) if int(e.get("d", 0)) > 0 else "", _nth(Fight.place(net.fight, id))]
	var btns := []
	if e.get("init") != null and str(net.fight.get("cur", "")) != id and int(net.fight.get("round", 0)) > 0:
		btns.append(["Make it their turn", func():
			net.fight_op({"op": "set_turn", "id": id})
			_close_pop()])
	var i: int = Fight.index_of(net.fight, id)
	btns.append(["Earlier", func():
		net.fight_op({"op": "order", "id": id, "to": maxi(0, i - 1)})
		_close_pop()])
	btns.append(["Later", func():
		net.fight_op({"op": "order", "id": id, "to": i + 1})
		_close_pop()])
	btns.append_array(_init_btns(e))
	btns.append(["Take out of the fight", func():
		net.fight_op({"op": "remove", "id": id})
		_close_pop()])
	_popup(str(e.name), [K.L(line, t.fb, 13, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})], btns)

# Set initiative, for one; and for all those that share its roll (a kind of monster, or every enemy).
func _init_btns(e: Dictionary) -> Array:
	var out := [["Set initiative", func():
		_close_pop()
		_type_init(e)]]
	var n: int = Fight.mates(net.fight, str(e.id)).size()
	if n > 1:
		out.append([("Set the d20 for all %d enemies" % n) if str(e.get("pack", "")) == Fight.ALL else "Set it for %s" % Fight.mates_name(e, n), func():
			_close_pop()
			_type_init(e, n)])
	return out

# The DM types an initiative total said out loud. A halfling's natural 1 (the total is 1 and their sheet's
# bonus) is rolled again: the pad asks once more (core/play.gd lucky; the user's ok, 2026-12-22).
func _type_init(e: Dictionary, n := 1) -> void:
	var title := "Initiative · %s" % Fight.mates_name(e, n)
	if n > 1 and str(e.get("pack", "")) == Fight.ALL:
		var one: Dictionary = await RollPad.ask(get_tree(), t, title, "d20", 0, "One d20 for all of them. Each adds its own bonus.")
		if one.has("n") or one.get("app", false):
			net.fight_op({"op": "init", "id": str(e.id), "d": int(one.n) if one.has("n") else randi_range(1, 20), "pack": true})
		return
	var r: Dictionary = await RollPad.ask(get_tree(), t, title, "total", 0, "Their d20 plus their bonus, added up." + (" Surprised: the lower of two d20s." if str(e.get("surp", "")) == "2024" else ""))
	if not r.has("n"):
		return
	var total := int(r.n)
	var sh: Dictionary = net.sheet_for(str(e.get("dev", "")))
	if not sh.is_empty() and Play.lucky(sh) != "" and str((sh.get("identity", {}) as Dictionary).get("name", "")) == str(e.name):
		var ini = Rules.compute(sh).get("initiative")
		var b := (int(ini.get("total", 0)) if ini is Dictionary else 0) - int(Play.d20_effects(sh, "init", "dex").minus)
		if total == 1 + b:
			var again: Dictionary = await RollPad.lucky_again(get_tree(), t, title, b, {"n": 1, "total": total}, Play.lucky(sh), "", str(e.name))
			total = int(again.n) + b
	net.fight_op({"op": "init", "id": str(e.id), "total": total, "d": 0, "pack": n > 1})

# The DM's ‹ Back, on the left of the bar and of the list's Next, always there (the user, 2026-12-16:
# "undo should be like a left hand type 'back' button area, the dm is going back a turn or a round"):
# a tap goes back a turn, held to the round's start (core/table_net.gd undo_next, undo_round; Gabe at
# the game, 2026-12-11: a Next tapped twice skips someone). Dim with nothing before.
func _can_back(f: Dictionary) -> bool:
	return int(f.get("undo_n", 0)) > 0 or Fight.back(f, net._down_ids(), true)

func _back_btn(f: Dictionary, tall: bool) -> Control:
	var can := _can_back(f)
	var col: Color = t.text if can else Color(t.text2, 0.45)
	var c: Control
	if tall:
		c = K.P({"fill": Color(t.bg.fill, 0.9), "radius": 10, "border": Color(t.accent, 0.5 if can else 0.15), "bw": 1.0},
			K.center_v(K.VB(-3, [K.L("‹", t.fb, 22, col, HORIZONTAL_ALIGNMENT_CENTER), K.L("Back", t.fb, 10, col, HORIZONTAL_ALIGNMENT_CENTER)])), [8, 0, 8, 2])
		c.custom_minimum_size.x = 42 * K.S
	else:
		c = _chip("‹ Back", func(): pass, false, 14)
		c.modulate.a = 1.0 if can else 0.45
	if can:
		K.on_tap(c, func(): net.fight_op({"op": "undo_next"}))
		K.on_hold(c, func(): net.fight_op({"op": "undo_round"}))
	c.mouse_filter = Control.MOUSE_FILTER_STOP
	c.name = "TurnBack"
	c.set_meta("can", can)
	c.tooltip_text = "Back a turn. Hold: back to the start of the round" if can else "Nothing before this turn"
	return c

static func _nth(n: int) -> String:
	if n <= 0:
		return "not yet"
	var suf := "th"
	if n % 100 < 11 or n % 100 > 13:
		suf = {1: "st", 2: "nd", 3: "rd"}.get(n % 10, "th")
	return "%d%s" % [n, suf]

# side: a small word at the title's right ("one per turn"). dock: on an upright screen (a phone
# held upright) the card sits at the bottom edge, full width, in thumb reach.
func _popup(title: String, body: Array, btns: Array, first_main := true, side := "", dock := false, wide := 460) -> void:
	_close_pop()
	var dim := Control.new()
	K.full(dim)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	var shade := ColorRect.new()
	shade.color = Color(0, 0, 0, 0.35)
	K.full(shade)
	dim.add_child(shade)
	K.on_tap(shade, _close_pop)
	var v := K.VB(10)
	if side != "":
		v.add_child(K.HB(8, [K.expand(K.L(title, t.fh, 20, t.accent)), K.center_v(K.L(side, t.fb, 12, t.text2))]))
	else:
		v.add_child(K.L(title, t.fh, 20, t.accent))
	for b in body:
		v.add_child(b)
	if btns.size():
		var flow := K.flow(8)
		for b in btns:
			var main: bool = first_main and is_same(b, btns[0])
			flow.add_child(_chip_of(b[0], b[1], main) if b[0] is Label else _chip(b[0], b[1], main, 14))  # (a label its card changes)
		v.add_child(flow)
	var card := K.P(t.sheet, v, [18, 14, 18, 16])
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	var vs0 := K.room(self)
	var low := dock and vs0.y > vs0.x * 1.15
	var w := minf(wide * K.S, vs0.x - 24 * K.S) if not low else vs0.x - 16 * K.S
	card.custom_minimum_size.x = w
	dim.add_child(card)
	add_child(dim)
	_pop = dim
	load("res://ui/back_rule.gd").claim(dim, _close_pop)  # Back closes the card, not the app
	var place := func():
		if is_instance_valid(card):
			var vs := K.room(self)
			card.size = Vector2(w, 0)
			if dim.has_meta("fit"):  # a part that scrolls (More's rows): as tall as it needs, or the height that's left
				var sc: ScrollContainer = dim.get_meta("fit")
				sc.custom_minimum_size.y = 0
				var rest := card.get_combined_minimum_size().y
				sc.custom_minimum_size.y = maxf(90 * K.S, minf(sc.get_child(0).get_combined_minimum_size().y, vs.y - 24 * K.S - rest))
			var h := card.get_combined_minimum_size().y
			card.position = Vector2((vs.x - w) / 2.0, maxf(12 * K.S, vs.y - h - 10 * K.S if low else (vs.y - h) / 2.0))
	dim.set_meta("place", place)
	place.call_deferred()

func _close_pop() -> void:
	if is_instance_valid(_pop):
		_pop.queue_free()
	_pop = null

# ---------- the call for initiative ----------

func _ask_card(me: Dictionary) -> Control:
	var c: Dictionary = Rules.compute(ch) if not ch.is_empty() else {}
	var bonus := int(c.get("initiative", {}).get("total", 0)) if c.get("initiative") is Dictionary else 0
	var adv: bool = c.get("initiative", {}).get("advantage", false) if c.get("initiative") is Dictionary else false
	var v := K.VB(8)
	v.add_child(K.L("Roll for initiative!", t.fh, 19, t.accent))
	# Surprised (core/fight.gd): 2024's is disadvantage on this roll; 2014's is about the first turn.
	var surp := str(me.get("surp", ""))
	var more := {"adv": c.get("initiative", {}).get("advFrom", []) if c.get("initiative") is Dictionary else [], "dis": ["Surprised"] if surp == "2024" else []}
	v.add_child(K.L("%s: d20 %s %d%s" % [str(me.name), "+" if bonus >= 0 else "−", absi(bonus), " with advantage" if adv and surp != "2024" else ""], t.fb, 14, t.text))
	if surp != "":
		var sl := K.L("You're surprised: " + (("disadvantage on this roll, two d20s and the lower one counts." if not adv else "its disadvantage and your advantage cancel out, one d20.") if surp == "2024" \
			else "no move, action or reaction until your first turn is over."), t.fb, 13, _amber(), HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})
		sl.name = "AskSurprised"
		v.add_child(sl)
	var real := RollPad.real_dice()
	var app_roll := func():
		if _init_asking or _hand.rolling():
			return  # what can still help it is being asked about (_init_again)
		var r := Play.roll_d20(ch, "init", "dex", "", more)
		var total := int(r.d) + bonus - int(r.minus)
		var said := "d20 (%s) %s %d" % [", ".join(r.dice.map(func(x): return str(x))), "+" if bonus >= 0 else "−", absi(bonus)]
		if str(r.get("luck", "")) != "":
			said = "%s: %s" % [str(r.luck), said]  # a halfling's 1 rolled again (core/play.gd luck_dice)
		_hand.add_d20(r)
		_hand.fly(get_tree(), ch, {"n": total, "what": ": initiative"})
		load("res://ui/dice_moment.gd").d20(get_tree(), ch, _hand, int(r.d), "init")
		if Again.has(ch, "init").size():
			await _hand.wait()  # seen before the question
		for p in await _init_again(r, bonus):
			total += int(p[0])
			said += " + %d %s" % [int(p[0]), str(p[1])]
		_hand.then(net.fight_op.bind({"op": "init", "id": str(me.id), "total": total, "d": int(r.d)}))
		_hand.then(net.say.bind("init", "Initiative: %s = %d" % [said, total], 5))
	# Real dice: what the app's own roll would count too (Codex's review, 2026-12-16): advantage or
	# disadvantage, and a penalty (back from the dead, 2024's exhaustion) taken off the bonus.
	var pad_roll := func():
		if _init_asking:
			return
		var fx: Dictionary = Play.d20_effects(ch, "init", "dex", "", more)
		var a: bool = fx.adv.size() > 0
		var d: bool = fx.dis.size() > 0
		var note := ""
		if a != d:
			note = "%s: roll two d20s and keep the %s. (%s)" % ["Advantage" if a else "Disadvantage", "higher" if a else "lower", ", ".join(fx.adv if a else fx.dis)]
		if int(fx.minus) > 0:
			note += (" " if note != "" else "") + "−%d for %s, taken off already." % [int(fx.minus), str(fx.minus_why)]
		var r: Dictionary = await RollPad.ask(get_tree(), t, "Initiative · %s" % str(me.name), "d20", bonus - int(fx.minus), note)
		# A halfling's 1: rolled again, and the new roll counts (core/play.gd lucky; initiative is a DEX check).
		r = await RollPad.lucky_again(get_tree(), t, "Initiative · %s" % str(me.name), bonus - int(fx.minus), r, Play.lucky(ch), ("adv" if a else "dis") if a != d else "")
		if r.has("n"):
			load("res://ui/dice_moment.gd").d20(get_tree(), ch, null, int(r.n), "init")
			if Play.next_roll(ch) != "":
				Play.set_next_roll(ch, "")  # the one-roll advantage or disadvantage, used up (as Play.roll_d20)
			var more_n := 0
			for p in await _init_again({"d": int(r.n), "real": true}, bonus - int(fx.minus)):
				more_n += int(p[0])
			net.fight_op({"op": "init", "id": str(me.id), "total": int(r.total) + more_n, "d": int(r.n), "real": true})
		elif r.has("app"):
			app_roll.call()
	var later := func():
		_later = str(net.my_fight().get("id", ""))  # the fight that asked (a waiting one too)
		_dirty = true
	var row := K.HB(8)
	if real:
		row.add_child(_chip("Enter my roll", pad_roll, true, 15))
		row.add_child(_chip("Roll it for me", app_roll, false, 15))
	else:
		row.add_child(_chip("Roll d20 %s %d" % ["+" if bonus >= 0 else "−", absi(bonus)], app_roll, true, 15))
		row.add_child(_chip("I rolled real dice", pad_roll, false, 15))
	row.add_child(_chip("Later", later, false, 15))
	v.add_child(row)
	return _panel(v, [16, 12, 16, 14])

# 2024's Alert, once this player has rolled (core/fight.gd swap_with): one tap on who swaps with them. The
# ally agrees at the table; the card goes when the first turn begins. A new roll asks again.
func _swap_key(f: Dictionary, me: Dictionary) -> String:
	return "%s/%d/%d" % [str(f.get("id", "")), int(me.init), int(me.get("d", 0))]

func _swap_card(f: Dictionary, me: Dictionary) -> Control:
	var key := _swap_key(f, me)
	var v := K.VB(8)
	v.name = "SwapCard"
	v.add_child(K.L("Alert: swap initiative?", t.fh, 19, t.accent))
	var said := "You have %d. Swap with someone who agrees?" % int(me.init)
	var late := Fight.waiting(f).filter(func(e): return str(e.get("dev", "")) != "").map(func(e): return str(e.name))
	if late.size():
		said += " Still to roll: %s." % ", ".join(late)
	var l := K.L(said, t.fb, 14, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})
	l.custom_minimum_size.x = minf(320 * K.S, _area.size.x - 60 * K.S)
	v.add_child(l)
	var flow := K.flow(8)
	for e in Fight.swap_with(f, str(me.id)):
		flow.add_child(_chip("%s · %d" % [str(e.name), int(e.init)], func():
			_no_swap = key
			_dirty = true
			net.fight_op({"op": "init_swap", "id": str(me.id), "with": str(e.id), "has": int(me.init), "sees": int(e.init)})
			_swap_wait(key), false, 15))
	flow.add_child(_chip("Keep %d" % int(me.init), func():
		_no_swap = key
		_dirty = true, true, 15))
	v.add_child(flow)
	return _panel(v, [16, 12, 16, 14])

# The host didn't do it (someone else swapped first, or its app is older): said, and the card comes back while a swap
# can still be made, with the numbers as they are now.
const SWAP_S := 4.0

func _swap_wait(key: String) -> void:
	await get_tree().create_timer(SWAP_S).timeout
	if not is_inside_tree() or net == null or _no_swap != key:
		return
	var f: Dictionary = net.my_fight()
	var me := Fight.entry(f, str(net.my_any_entry().get("id", "")))
	if me.is_empty() or me.get("swapped", false) or me.get("init") == null or _swap_key(f, me) != key:
		return
	_no_swap = ""
	_dirty = true
	net.say("turn", "The swap wasn't done: you still have %d." % int(me.init), 5.0)

# Initiative is a Dexterity check: a bard's die, Dark One's Own Luck and 2014's Peerless Skill are asked about before
# it's sent (ui/sheet.gd _again, core/again.gd). What they added: [[n, name]…].
var _init_asking := false
var _hand := DiceHand.new()  # the 3D dice of the rolls made here

func _init_again(r: Dictionary, bonus: int) -> Array:
	var sh = _sheet()
	if sh == null or Again.has(ch, "init").is_empty():
		return []
	_init_asking = true
	var q := {"kind": "init", "ab": "dex", "title": "Initiative", "d": int(r.d), "dice": r.get("dice", []), "bonus": bonus, "minus": int(r.get("minus", 0)),
		"minus_why": str(r.get("minus_why", "")), "real": r.get("real", false) == true}
	await sh._again(q)
	_init_asking = false
	return q.get("plus", [])

# ---------- your turn: the strip ----------

func _turn_kit() -> Dictionary:
	var id := Fight.kit_key(ch)
	if _kit_for != id or _kit.is_empty():
		_kit = Fight.turn_kit(ch, Rules.compute(ch)) if not ch.is_empty() else Fight.turn_kit({}, {})
		_kit_for = id
	return _kit

# Brutal Strike on the turn's bar while Reckless Attack is on (core/class_play.gd brutal_now): a tap makes the
# next Strength attack the brutal one (ui/sheet.gd _hit_roll), another takes it back. It glows until this
# turn's first attack, so it isn't forgotten. null when it isn't offered.
func _brutal_chip(tu: Dictionary, short := false) -> Control:
	var now := ClassPlay.brutal_now(ch, tu)
	if now == "" or Play.cant_act(ch) != "":
		return null
	var on: bool = now == "on"
	var c := _chip(("Brutal ✓" if on else "Brutal?") if short else ("Brutal Strike: next attack ✓" if on else "Brutal Strike"), func():
		tu["brutal"] = "" if on else "on"
		_dirty = true, on, 12.0 if short else 14.0)
	c.name = "BrutalChip"
	if not on and int(tu.get("attacks", 0)) == 0:
		c.ready.connect(func():
			var tw := c.create_tween().set_loops()
			tw.tween_property(c, "self_modulate", Color(1.9, 1.7, 1.2), 0.7).set_trans(Tween.TRANS_SINE)
			tw.tween_property(c, "self_modulate", Color.WHITE, 0.7).set_trans(Tween.TRANS_SINE))
	return c

# How far the player may still move this turn, in feet, in the mode chosen (walk or fly).
# On your steed: how far it may still go (core/steed.gd left), its feet apart from yours.
static func move_left(tu: Dictionary, kit: Dictionary, ch := {}) -> Array:
	if Steed.riding(ch):
		return Steed.left(tu, kit, ch)
	if str(tu.get("aim", "")) != "":
		return [0, 0]  # Steady Aim: "your Speed is 0 until the end of the current turn"
	if not ch.is_empty() and Play.speed_zero(ch) != "":
		return [0, 0]  # Grappled, Restrained, … (core/play.gd speed_zero)
	var speed := int(kit.get(str(tu.get("mode", "walk")), 0))
	if speed <= 0:
		speed = int(kit.get("walk", 30))
	var allowed := speed * (1 + int(tu.get("dash", 0))) + int(tu.get("free_ft", 0)) + int(tu.get("free_more", 0))  # (Forceful Blow's: core/table_net.gd free_walk)
	return [maxi(0, allowed - int(tu.get("moved", 0))), allowed]

# A phone held upright: the strip opens as your turn begins and goes at End turn. It folds to one line by itself
# while your token is picked up on the Map screen (ui/table_map.gd), and opens again once it's down; folded by
# hand, it stays shut for that turn only (the user's pick B, 2027-01-02, mockups/shots/app/action-bar-options.jpg;
# game night, 2027-01-01: it was shut on the Map, and Faith had to be told where "open" is).
var _shut := ""  # the turn it was folded by hand in
var _aside := false  # the token's picked up
var _folded: bool:
	get:
		return _aside or (_shut != "" and net != null and _shut == net._turn_key())
	set(v):
		_shut = net._turn_key() if v and net != null else ""
		if not v:
			_aside = false

func step_aside(on: bool) -> void:
	if on != _aside:
		_aside = on
		_dirty = true

# ---------- your move outside a fight, while you read your sheet (the user's pick D, 2027-01-02,
# mockups/shots/app/your-turn-options.jpg): a gold line over the tabs, and the map a tap away ----------
var _line: Control
var _line_key := ""

func _line_wanted() -> bool:
	if not active or net == null or t.is_empty() or ch.is_empty() or not net.my_walk() or K.keyboard(self) > 0.0:
		return false
	# Not over a card that's open: its buttons were under the line (the review, 2027-01-02). One opened later goes above it.
	if not is_instance_valid(_line) and (get_tree().get_nodes_in_group("cc_popup") + get_tree().get_nodes_in_group("cc_back")).any(
			func(n): return not n.is_queued_for_deletion() and (not n is CanvasItem or n.is_visible_in_tree())):
		return false
	for m in get_tree().get_nodes_in_group("cc_maps") + get_tree().get_nodes_in_group("cc_table_map"):
		if m.is_visible_in_tree() and not m.is_queued_for_deletion():
			return false  # the map's own bar is gold
	var sh = _sheet()
	return sh != null and sh.is_visible_in_tree()

# "25 of 30 ft left", worked out again when you've moved, else once a second (it reads the whole character: each
# frame would slow a phone, the review, 2027-01-02).
var _line_feet := ["", "", 0]  # [its words, for which move and feet, when]

func _feet_now() -> String:
	var sig := "%s|%s" % [net.pace, net.free_turn]
	if sig != _line_feet[1] or Time.get_ticks_msec() - int(_line_feet[2]) > 1000:
		_line_feet = [WalkBar.feet_line(net), sig, Time.get_ticks_msec()]
		_line_feet[1] = "%s|%s" % [net.pace, net.free_turn]  # (reading it can begin the move)
	return _line_feet[0]

func _move_line() -> void:
	var key := ""
	if _line_wanted():
		key = "%s|%s" % [str(t.get("id", "")), _feet_now()]
	if key != _line_key:
		_line_key = key
		if is_instance_valid(_line):
			_line.queue_free()
		_line = null
		if key != "":
			var feet := _feet_now()
			var ink: Color = WalkBar.gold(t).text
			var b := K.P({"fill": ink, "radius": 10}, K.L("Open the map", t.fb, 14, t.accent, HORIZONTAL_ALIGNMENT_CENTER), [14, 7, 14, 7])
			b.mouse_filter = Control.MOUSE_FILTER_IGNORE  # the whole line takes the tap
			_line = K.P(WalkBar.box_style(net, t, 14).merged({"shadow": true}), K.HB(10, [
				K.expand(K.center_v(K.L("Your move" + (" · " + feet if feet != "" else ""), t.fh, 17, ink, HORIZONTAL_ALIGNMENT_LEFT, {"clip": true}))), K.center_v(b)]), [14, 8, 8, 8])
			_line.name = "MoveLine"
			add_child(_line)
			K.on_tap(_line, _walk_on_map)
			_line.mouse_filter = Control.MOUSE_FILTER_STOP
		_line_at = Rect2()
		get_tree().call_group.call_deferred("cc_ask_pill", "_pill_place")
	if is_instance_valid(_line):
		var vr := K.room(self)
		var foot := global_position.y + vr.y - 50 * K.S
		if is_instance_valid(_tracker) and _tracker.is_visible_in_tree() and not _on_map:
			foot = _tracker.global_position.y
		var h := _line.get_combined_minimum_size().y
		var w := minf(vr.x - 16 * K.S, 520 * K.S)
		var at := Rect2(global_position.x + (vr.x - w) / 2.0, foot - h - 6 * K.S, w, h)
		if at != _line_at:
			_line_at = at
			_line.size = at.size
			_line.global_position = at.position
			get_tree().call_group.call_deferred("cc_ask_pill", "_pill_place")

var _line_at := Rect2()
var _narrow := false

func _turn_strip(narrow: bool) -> Control:
	_narrow = narrow
	var dstate := _my_death_state()
	if dstate != "":
		return _death_strip(narrow, dstate)
	var tu: Dictionary = net.my_turn()
	if _folded and not _on_map and not net.turn_lost():
		# Three real buttons ("▴ open" was small print: game night, 2027-01-01), and what may need you now over them.
		var e2 := _big_btn("End turn", true, _end_turn)
		e2.name = "EndTurn"
		var op := _big_btn("▴ Actions", false, func():
			_folded = false
			_dirty = true)
		op.name = "OpenActions"
		var row := []
		# Reckless Attack's question (below) folded too: a chip that opens the bar on it.
		if tu.get("reckless_ask", false) and int(tu.get("attacks", 0)) == 0:
			var rk := _chip("Reckless?", func():
				_folded = false
				_dirty = true)
			rk.name = "RecklessFolded"
			row.append(rk)
		row.append_array(_let_go_chips())
		var bf := _brutal_chip(tu, true)
		if bf != null:
			row.append(bf)
		var col := K.VB(6)
		if row.size():
			var more := K.flow(8, 6)
			for c in row:
				more.add_child(c)
			col.add_child(more)
		col.add_child(K.HB(8, [K.expand(op), K.center_v(_heart(18.0, [14, 9, 14, 9])), K.expand(e2)]))
		var rf := _reminder_lines(net.my_entry())
		if rf != null:
			col.add_child(rf)
		col.custom_minimum_size.x = minf(_area.size.x - 32 * K.S, 420 * K.S)
		return _panel(col, [10, 6, 10, 6])
	var folds: bool = not _on_map and not net.turn_lost()  # (Surprised: nothing to fold)
	var title := K.L("%s's turn  %s" % [str(net.my_entry().get("name", "Your")), "▾ fold" if folds else ""], t.fb, 12, t.accent)
	if folds:
		title.mouse_filter = Control.MOUSE_FILTER_STOP
		K.on_tap(title, func():
			_folded = true
			_dirty = true)
	if net.turn_lost():
		return _surprised_strip(narrow, title)
	var kit := _turn_kit()
	# A phone held upright: two rows of three equal columns (the user's pick B, 2026-12-24,
	# mockups/shots/app/turn-bar-phone-options.jpg): what you use once a turn on top, then Move over two
	# columns with End turn under the thumb; the heart is in the title's corner. Wider: one row.
	var flow: Container = K.VB(8) if narrow else K.HB(8)
	var top: Container = K.HB(8) if narrow else flow
	var low: Container = K.HB(8) if narrow else flow
	if narrow:
		flow.add_child(top)
		flow.add_child(low)
	var third := _third()
	# Action: a dot per attack (Extra Attack: two) beside the word (the user, 2026-12-24: a fighter's
	# grow in number, so they have the box's width); another action done shows its name.
	var attacks: int = int(kit.attacks) * net.attack_acts(tu)  # Action Surge's two actions, less one taken by Dash or a spell
	var used := int(tu.get("attacks", 0))
	var others: Array = tu.get("did", []).filter(func(x): return x != "" and not x.begins_with("Bonus:"))
	var act_sub: Control
	var act_dots: Control = null
	var extra: int = net.more_attacks() + net.own_more() + (1 if tu.get("hasteAtk", false) else 0) + int(tu.get("flurry", 0)) if not net.one_attack() else 0
	# A cantrip took the whole action (core/table_net.gd _cantrip_block): its name, used.
	var by_cantrip: bool = str(tu.get("cantrip", "")) != "" and net.act_block("attack") != ""
	if by_cantrip:
		act_sub = _tile_words(str(tu.cantrip), t.text2)
	elif attacks == 0 or (used == 0 and tu.get("action", false)):
		act_sub = _tile_words(", ".join(others) if others.size() else "Used", t.text2)
	else:
		# The dots are the Attack action's swings (core/table_net.gd main_swings): Haste's attack and a
		# bonus action's strikes aren't, so they take none (they emptied a dot the turn lock still
		# called "1 attack left"; the user's report on those words, 2026-12-20).
		var left: int = attacks - mini(net.main_swings(tu), attacks)
		act_dots = _attack_dots(attacks, left, int(kit.attacks))
		var more: int = attacks + extra - used  # none of the action's own left: Haste's, the DM's +1…
		if left > 0:
			act_sub = _tile_words("%d attack%s%s" % [left, "" if left == 1 else "s", "" if left == attacks else " left"], t.text)
		elif more > 0:
			act_sub = _tile_words("+%d attack%s" % [more, "" if more == 1 else "s"], t.text)
		else:
			act_sub = _tile_words("Used", t.text2)
	# Used up: no swing left (Haste's and the DM's extra ones count; Antigravity's review, 2026-12-16)
	# or the turn's actions all taken by something else.
	var all_used: bool = by_cantrip or (used >= attacks + extra) or (net.attack_acts(tu) == 0 and used >= extra)
	# Incapacitated, or Stunned, Paralyzed, Petrified, Unconscious (core/play.gd cant_act): no
	# action, bonus action or reaction; each tile says why. Moving is the Move tile's own rule.
	var stop: String = Play.cant_act(ch) if not ch.is_empty() else ""
	var why := func(): net.say("turn", "%s: no actions, bonus actions or reactions." % stop, 3.0)
	if stop != "":
		act_sub = _tile_words(stop, t.text2)
		act_dots = null
	top.add_child(_tile("Action", act_sub, t.accent, all_used or stop != "", _action_list if stop == "" else why, act_dots))
	# The Bonus action tile: the one thing to do, "N ready", "Used: X", or "None" (nothing on the
	# sheet gives one; it still opens the list).
	var bonus_used: bool = tu.get("bonus", false)
	var bopts: Array = _bonus_opts().filter(func(x): return x.ok)
	var bn := "Used: " + bonus_by(tu) if bonus_used else ("None" if bopts.is_empty() else (str(bopts[0].name).split(" ×")[0] if bopts.size() == 1 else "%d ready" % bopts.size()))
	var wild: bool = stop == "" and TurnDue.wild_24(net, net.my_entry())  # 2024's Confusion takes it
	if stop != "" or wild:
		bn = stop if stop != "" else Lasting.CONFUSED
	top.add_child(_tile("Bonus action", _tile_words(bn, t.text if not bonus_used and bopts.size() and stop == "" and not wild else t.text2, true), BONUS_COL, bonus_used or bopts.is_empty() or stop != "" or wild,
		why if stop != "" else ((func(): _blocked("bonus")) if wild else _bonus_list)))
	low.add_child(_move_tile(tu, kit))
	var ru: bool = net.reaction_used
	var slow := Lasting.no_react(Play.conditions(ch)) if not ch.is_empty() else ""  # the Slow spell and its kin
	if stop != "" or slow != "":
		top.add_child(_tile("Reaction", _tile_words(stop if stop != "" else slow, t.text2), Color("#6cc08a"), true, why if stop != "" else func(): net.say("turn", "%s: no reactions." % slow, 3.0)))
	else:
		top.add_child(_tile("Reaction", _tile_words("Used" if ru else "Ready", t.text if not ru else t.text2), Color("#6cc08a"), ru, _react_tap))
	var end := K.P({"fill": t.accent, "radius": 12, "top_hi": Color(1, 1, 1, 0.2)}, K.L("End turn", t.fb, 16, t.bg.fill2, HORIZONTAL_ALIGNMENT_CENTER), [8, 10, 8, 10] if narrow else [16, 10, 16, 10])
	end.mouse_filter = Control.MOUSE_FILTER_STOP
	end.name = "EndTurn"
	K.on_tap(end, _end_turn)
	low.add_child(K.center_v(end) if not narrow else end)
	var head: Control = title
	if narrow:
		for x in top.get_children():
			x.custom_minimum_size.x = third
		low.get_child(0).custom_minimum_size.x = 2 * third + 8 * K.S
		end.custom_minimum_size.x = third
		head = K.HB(8, [K.expand(K.center_v(title)), _heart(16.0, [16, 6, 16, 6])])
	else:
		flow.add_child(K.center_v(_heart(20.0, [12, 10, 12, 10])))
	var v := K.VB(6 if narrow else 4, [head, flow])
	# Concentrating: the line under the title (the user, 2026-12-08), with Drop and Move the mark.
	var shc = _sheet()
	if shc != null and shc.has_method("conc_line_ui"):
		var cl = shc.conc_line_ui(12, func(): _dirty = true)
		if cl != null:
			v.add_child(cl)
			v.move_child(cl, 1)
	# Reckless Attack ended as this turn began (core/table_net.gd my_turn): again this turn? It's
	# decided at your first attack, so the question goes once you've attacked (off, then).
	if tu.get("reckless_ask", false) and int(tu.get("attacks", 0)) == 0:
		var keep_it := func():
			Effects.set_on(ch, "Reckless Attack", true)
			tu.erase("reckless_ask")
			net._saved()
			_dirty = true
		var drop_it := func():
			tu.erase("reckless_ask")
			_dirty = true
		var rl := K.HB(6, [K.expand(K.center_v(K.L("Attack recklessly again this turn?", t.fb, 13, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))),
			_chip("Keep it", keep_it, true, 12), _chip("Drop it", drop_it, false, 12)])
		rl.name = "RecklessAsk"
		v.add_child(rl)
		v.move_child(rl, 1)
	# 2024's Brutal Strike (the user's pick A, 2026-12-24, mockups/shots/app/srd-3-options-brutal-strike.jpg).
	var bc := _brutal_chip(tu)
	if bc != null:
		var say := "Your next Strength attack: no advantage, +%s if it hits. Tap again to take it back." if str(tu.get("brutal", "")) == "on" else "Give up advantage on one Strength attack: +%s and an effect if it hits."
		var bl := K.HB(8, [K.center_v(bc), K.expand(K.center_v(K.L(say % str(ClassPlay.brutal(ch).dice), t.fb, 12, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})))])
		bl.name = "BrutalRow"
		v.add_child(bl)
	# Held, charmed, frightened…: right under the title, all turn.
	var rl2 := _reminder_lines(net.my_entry())
	if rl2 != null:
		v.add_child(rl2)
		v.move_child(rl2, 1)
	return _panel(v, [10, 6, 10, 8])

# ---------- down at 0 HP: death saves (the user's pick, 2026-12-07: A with C's Hit Points card,
# mockups/shots/app/death-saves-options.png; the circles also top centre of the map) ----------

# This device's character: "" (up), "down", "stable" or "dead". The DM's screen: "".
func _my_death_state() -> String:
	if ch.is_empty() or net == null or net.is_dm_profile(ch) or net.my_entry().is_empty():
		return ""
	return Play.death_state(ch)

# A player in the turn order who is down: {state, success, fail}, or {} (up, or a monster). Yours
# from your sheet; another player's from the fight (their device sends it), else the DM's copy
# of their sheet.
func _player_death(e: Dictionary) -> Dictionary:
	var dev := str(e.get("dev", ""))
	if dev == "" or net == null:
		return {}
	var id := str(e.get("id", ""))
	if _pdeath.has(id):
		return _pdeath[id]
	var sh: Dictionary = {}
	if dev == net.device_id():
		sh = ch if not ch.is_empty() and not net.is_dm_profile(ch) else {}
	elif e.get("ds") is Dictionary and not e.ds.is_empty():
		# Another player's, as their device told the fight: every player sees it.
		_pdeath[id] = {"state": str(e.ds.get("state", "down")), "success": int(e.ds.get("success", 0)), "fail": int(e.ds.get("fail", 0))}
		return _pdeath[id]
	elif net.is_dm():
		sh = net.sheet_for(dev)
	var out := {}
	if not sh.is_empty():
		var st: String = Play.death_state(sh)
		if st != "":
			var ds: Dictionary = Play.death_saves(sh)
			out = {"state": st, "success": int(ds.success), "fail": int(ds.fail)}
	_pdeath[id] = out
	return out

# Your turn while down: unconscious, so no action, bonus action, move or reaction; a death save
# instead. End turn is always there (the app never stops anyone).
# Surprised, 2014's rule (core/fight.gd cant_yet): the first turn only passes. A barbarian's Feral
# Instinct: rage first (the bonus action), then it's a turn like any other.
func _surprised_strip(narrow: bool, title: Control) -> Control:
	var feral: bool = net.feral_instinct() == "rage"
	var words := K.VB(2, [K.L("Surprised", t.fh, 18, _amber()),
		K.L("You can't move or act on this turn, or react until it's over." + (" Feral Instinct: rage first, and you can." if feral else ""), t.fb, 13, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})])
	var tile := K.P({"fill": Color(t.bg.fill, 0.97).lerp(Color(_amber(), 0.97), 0.1), "radius": 12, "border": _amber(), "bw": 1.5}, words, [12, 6, 12, 8])
	tile.custom_minimum_size.x = (_area.size.x - 40 * K.S) if narrow else 340 * K.S
	var btns := K.HB(8)
	if feral:
		var rg := _chip("Bonus action: Rage ›", _bonus_list, false, 15)
		rg.name = "FeralRage"
		btns.add_child(K.center_v(rg))
	var end := _chip("End turn", _end_turn, true, 16)
	end.name = "SurprisedEnd"
	btns.add_child(K.center_v(end))
	btns.add_child(K.center_v(_heart(18.0)))
	var flow: Container = K.VB(8, [tile, btns]) if narrow else K.HB(10, [tile, K.center_v(btns)])
	var due: Control = TurnDueUi.lines(self, _due_rows())
	var p := _panel(K.VB(4, [title, due, flow] if due != null else [title, flow]), [10, 6, 10, 8])
	p.name = "SurprisedStrip"
	return p

func _death_strip(narrow: bool, state: String) -> Control:
	var tu: Dictionary = net.my_turn()
	var ds: Dictionary = Play.death_saves(ch)
	var who := str(net.my_entry().get("name", "Your"))
	var col: Color = t.success if state == "stable" else t.danger
	var title := K.L("%s's turn · %s" % [who, DeathSaves.state_text(state)], t.fb, 12, col)
	var rolled: Dictionary = tu.get("dsave", {}) if tu.get("dsave") is Dictionary else {}
	var row: Container = HFlowContainer.new() if narrow else K.HB(12)
	row.add_theme_constant_override("h_separation", int(12 * K.S))
	row.add_theme_constant_override("v_separation", int(8 * K.S))
	row.add_child(K.center_v(DeathSaves.pips(t, int(ds.success), int(ds.fail), 18.0, Callable(), true)))
	var inner := K.VB(4, [K.L("Death save", t.fb, 11, t.text2), row])
	if state == "down" and rolled.is_empty():
		var real := RollPad.real_dice()
		row.add_child(K.center_v(_red_btn("Enter my roll" if real else "Roll d20", _roll_death.bind(real), true)))
		row.add_child(K.center_v(_red_btn("Roll it for me" if real else "I rolled real dice", _roll_death.bind(not real), false)))
		inner.add_child(K.L("No bonus. 10 or more: a success · a 1: two fails · a 20: up with 1 HP", t.fb, 11, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": narrow}))
	elif not rolled.is_empty():
		var good := str(rolled.get("said", "")).begins_with("a success")
		row.add_child(K.center_v(K.L("%d: %s" % [int(rolled.get("d", 0)), str(rolled.get("said", ""))], t.fh, 18, t.success if good else t.danger)))
		inner.add_child(K.L(DeathSaves.after_text(state), t.fb, 11, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": narrow}))
	else:
		inner.add_child(K.L(DeathSaves.after_text(state), t.fb, 12, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": narrow}))
	var tile := K.P({"fill": Color(t.bg.fill, 0.97).lerp(Color(col, 0.97), 0.1), "radius": 12, "border": col, "bw": 1.5}, inner, [12, 6, 12, 8])
	# End turn: bright once the save is rolled (or there's none to roll).
	var ready := not rolled.is_empty() or state != "down"
	var end := K.P({"fill": t.accent if ready else Color(t.bg.fill, 0.97).lerp(Color(t.accent, 0.97), 0.3), "radius": 12, "top_hi": Color(1, 1, 1, 0.2) if ready else Color(0, 0, 0, 0)},
		K.L("End turn", t.fb, 16, t.bg.fill2 if ready else t.text2, HORIZONTAL_ALIGNMENT_CENTER), [16, 10, 16, 10])
	end.mouse_filter = Control.MOUSE_FILTER_STOP
	K.on_tap(end, _end_turn)
	var hrt := _heart(20.0, [12, 10, 12, 10])
	var flow: Container = K.VB(8, [tile, K.HB(8, [K.expand(end), hrt])]) if narrow else K.HB(10, [tile, K.center_v(end), K.center_v(hrt)])
	if narrow:
		tile.custom_minimum_size.x = _area.size.x - 40 * K.S
	var due: Control = TurnDueUi.lines(self, _due_rows())
	return _panel(K.VB(4, [title, due, flow] if due != null else [title, flow]), [10, 6, 10, 8])

# The heart (the user, 2026-12-24: "a simple heart button" on the player's bar, for the action just
# done "either previous or current", with a few words): ui/moments.gd. On the strip on your turn, at
# the end of the turn order on the others'.
func _heart(sz := 16.0, pad := [10, 5, 10, 5]) -> Control:
	var h: Control = Moments.heart(t, func(): Moments.open(get_tree(), t, net), true, sz, pad)
	h.tooltip_text = "Mark a moment to remember"
	return h

# A button of the folded strip: gold (End turn) or outlined (Actions), as tall as a thumb needs.
func _big_btn(text: String, main: bool, fn: Callable) -> Control:
	var p := K.P({"fill": t.accent if main else t.bg.fill2, "radius": 12, "border": t.accent, "bw": 1.5},
		K.L(text, t.fb, 16, t.bg.fill2 if main else t.accent, HORIZONTAL_ALIGNMENT_CENTER), [14, 9, 14, 9])
	K.on_tap(p, fn)
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	return p

func _red_btn(text: String, fn: Callable, main: bool) -> Control:
	var p := K.P({"fill": t.danger if main else Color(t.danger, 0.12), "radius": 10, "border": t.danger, "bw": 1.5},
		K.L(text, t.fb, 15, t.bg.fill2 if main else t.danger, HORIZONTAL_ALIGNMENT_CENTER), [14, 6, 14, 6])
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	K.on_tap(p, fn)
	return p

func _roll_death(real: bool) -> void:
	var r: Dictionary = await DeathSaves.roll(get_tree(), t, ch, real, Callable())
	if str(r.get("said", "")).begins_with("up"):
		load("res://ui/hit_card.gd").note(get_tree(), ch, "Death save: a 20! You're up with 1 HP.", "1 HP")
	_dirty = true

# The reminder top centre of the map while down: the circles (stable or dead: the word).
func _death_pill(state: String) -> Control:
	var ds: Dictionary = Play.death_saves(ch)
	var col: Color = t.success if state == "stable" else t.danger
	var row := K.HB(10, [K.center_v(K.L(DeathSaves.state_text(state), t.fb, 13, col))])
	if state == "down":
		row.add_child(K.center_v(DeathSaves.pips(t, int(ds.success), int(ds.fail), 16.0, Callable(), true)))
	var p := K.P({"fill": Color(t.bg.fill2, 0.94), "radius": 14, "border": Color(col, 0.8), "bw": 1.5}, row, [12, 5, 12, 5])
	_no_mouse(p)  # the map under it still takes taps
	return p

static func _no_mouse(c: Control) -> void:
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for k in c.get_children():
		if k is Control:
			_no_mouse(k)

# The words in a tile, as big as fits: 15, or down to 12 in an upright phone's thirds, then cut with "…".
func _tile_words(text: String, col: Color, clip := false) -> Control:
	var sz := 15.0
	if _narrow:
		var room := _third() - 23 * K.S
		while sz > 12.0 and t.fb.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, int(sz * K.S)).x > room:
			sz -= 1.0
	return K.L(text, t.fb, sz, col, HORIZONTAL_ALIGNMENT_LEFT, {"clip": true} if _narrow or clip else {})

# How wide each of an upright phone's three columns is: the panel's edges, its padding and two gaps off.
func _third() -> float:
	return floorf((_area.size.x - 56 * K.S) / 3.0)

# The Action's dots, beside its word: full ones are attacks still to make. One row up to four; more
# (Action Surge with three or four attacks an action) go in two, a row for each action.
func _attack_dots(total: int, left: int, per: int) -> Control:
	var each := total if total <= 4 else maxi(per, ceili(total / 2.0))
	var r := 4.5 if each == total else 3.0
	if _narrow:  # beside "Action" in a third
		var room: float = _third() / K.S - 23.0 - t.fb.get_string_size("Action", HORIZONTAL_ALIGNMENT_LEFT, -1, int(11 * K.S)).x / K.S - 7.0
		r = clampf((room / each - 3.0) / 2.0, 2.0, r)
	var v := K.VB(1)
	v.name = "ActionDots"
	for i in ceili(total / float(each)):
		var n := mini(each, total - i * each)
		v.add_child(K.pips(n, clampi(left - i * each, 0, n), t.accent, Color(t.text2, 0.6), r, "circle", 3.0))
	return v

func _tile(title: String, sub: Control, col: Color, done: bool, fn: Callable, by: Control = null) -> Control:
	var tl := K.L(title, t.fb, 11, t.text2)
	var v := K.VB(2, [tl if by == null else K.HB(7, [K.center_v(tl), K.center_v(by)]), sub])
	var p := K.P({"fill": Color(t.bg.fill, 0.9), "radius": 12, "border": Color(col, 0.35) if done else col, "bw": 1.5}, v, [10, 5, 10, 6])
	p.custom_minimum_size.x = 118 * K.S  # an upright phone's three are set by _turn_strip
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	K.on_tap(p, fn)
	return p

var _ways_for := "-"  # the turn whose Move box shows Climb and Swim, asked for with its More ›

func _move_tile(tu: Dictionary, kit: Dictionary) -> Control:
	var ml := move_left(tu, kit, ch)
	var left: int = ml[0]
	var allowed: int = ml[1]
	var riding: bool = Steed.riding(ch)
	var head := K.HB(6, [K.expand(K.L("Move" if not riding else "On your steed", t.fb, 11, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"clip": true} if _narrow and riding else {}))])
	if riding:
		var face := TextureRect.new()
		var art := "res://art/monsters/%s.png" % str(Steed.of(ch).get("art", ""))
		face.texture = load(art) if ResourceLoader.exists(art) else null
		face.visible = face.texture != null
		face.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		face.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		face.custom_minimum_size = Vector2(16, 16) * K.S
		face.mouse_filter = Control.MOUSE_FILTER_IGNORE
		head.add_child(face)
		head.move_child(face, 0)
	# Climb and Swim, both years: each foot costs one more, unless they have that speed: then it's what counts
	# (core/table_net.gd climbs). A new turn walks again. They're under More › unless one is on, you have that speed, or the
	# DM says there's water or climbing here (core/fits.gd ways); without a map nobody can say, so they show.
	var f := TargetPick.table_toks(get_tree()) if is_inside_tree() else {}
	var all: bool = f.is_empty() or int(f.mine) < 0 or Fits.ways(_table_rec(f)) or _ways_for == str(tu.get("key", ""))
	var folded := false
	var cloud: bool = not riding and not ch.is_empty() and ItemPlay.cloud(ch)  # Gaseous Form: it flies, and nothing else
	for m in ["fly"] if cloud else ["walk"] + (["fly"] if int(kit.fly) > 0 else []) + ["climb", "swim"]:
		var on: bool = str(tu.get("mode", "walk")) == m
		var l := K.L(m.capitalize(), t.fb, 11, t.accent if on else t.text2)
		l.name = "Mode_" + m
		l.mouse_filter = Control.MOUSE_FILTER_STOP
		if m in ["climb", "swim"]:
			l.tooltip_text = ("Your %s speed: %d ft" % [m, int(kit.get(m, 0))]) if int(kit.get(m, 0)) > 0 else "Each foot costs one more" if net.climbs(m) else "No extra feet for climbing"
		K.on_tap(l, func():
			tu.mode = m if not on else "walk"
			if tu.mode == "walk":
				tu.erase("up")  # down from where the last turn left them
			net.turn_changed.emit())
		l.visible = all or on or not (m in ["climb", "swim"]) or int(kit.get(m, 0)) > 0
		folded = folded or not l.visible
		head.add_child(l)
	if folded:
		var mo := K.L("More ›", t.fb, 11, t.text2)
		mo.name = "Mode_more"
		mo.tooltip_text = "Climb or swim"
		mo.mouse_filter = Control.MOUSE_FILTER_STOP
		K.on_tap(mo, func():
			_ways_for = str(tu.get("key", ""))
			net.turn_changed.emit())
		head.add_child(mo)
	var bar := K.bar(float(left) / maxf(1.0, allowed), Color(t.text2, 0.22), Color("#5a96e6"), 14.0)
	bar.custom_minimum_size.x = 0.0 if _narrow else 150 * K.S
	var txt := K.L("%d of %d ft left" % [left, allowed], t.fb, 12, t.text)
	var reset := K.L("↺ Reset", t.fb, 12, t.accent if int(tu.get("moved", 0)) > 0 or Steed.moved(tu) > 0 else Color(t.text2, 0.5))
	reset.mouse_filter = Control.MOUSE_FILTER_STOP
	reset.tooltip_text = "Back to where your turn started, with all your movement"
	K.on_tap(reset, _reset_move)
	var v := K.VB(3, [head, bar, K.HB(8, [K.expand(txt), reset])])
	# Beside each other in the wide tile of an upright phone, so End turn beside it stays a button's height.
	var extras: Container = HFlowContainer.new() if _narrow else K.VB(3)
	extras.add_theme_constant_override("h_separation", int(6 * K.S))
	extras.add_theme_constant_override("v_separation", int(4 * K.S))
	# Held, with Freedom of Movement on you: out of it for 5 feet, no check (both years).
	if not ch.is_empty() and Play.has_condition(ch, "Grappled") and ItemPlay.free_of(ch) in ["Freedom of Movement", "Oil of Slipperiness"]:
		var can_slip := _slip_left(tu, kit) >= 5
		var sl := K.P({"fill": Color(t.accent, 0.9) if can_slip else Color(t.text2, 0.3), "radius": 12},
			K.L("Get free · 5 ft", t.fb, 12, t.bg.fill2, HORIZONTAL_ALIGNMENT_CENTER), [10, 3, 10, 3])
		sl.name = "SlipFree"
		sl.mouse_filter = Control.MOUSE_FILTER_STOP
		sl.tooltip_text = "Freedom of Movement: 5 ft of your movement, no check" if can_slip else "Not enough movement left"
		K.on_tap(sl, func():
			if can_slip:
				_slip_free())
		extras.add_child(sl)
	# Prone: "Stand up · 15 ft" on the tile; it takes half your speed (the user's pick A, 2026-12-09).
	if not ch.is_empty() and Play.has_condition(ch, "Prone"):
		var half := int(kit.get("fly" if cloud else "walk", 30)) / 2
		var can_up: bool = left >= half and half > 0  # (at speed 0 nobody stands up, both years)
		var su := K.P({"fill": Color(t.accent, 0.9) if can_up else Color(t.text2, 0.3), "radius": 12},
			K.L("Stand up · %d ft" % half, t.fb, 12, t.bg.fill2, HORIZONTAL_ALIGNMENT_CENTER), [10, 3, 10, 3])
		su.name = "StandUp"
		su.mouse_filter = Control.MOUSE_FILTER_STOP
		su.tooltip_text = "Standing up takes half your speed" if can_up else ("Not enough movement left to stand up" if half > 0 else "Your speed is 0: you can't stand up")
		K.on_tap(su, func():
			if can_up:
				_stand_up(half))
		extras.add_child(su)
	elif not ch.is_empty() and not riding and not cloud and Play.immune_to(ch, "Prone") == "" and (allowed > 0 or Bonus.rules(ch) != "2024"):  # 2024: "you can't do so if your Speed is 0"
		var dp := _chip("Drop prone · free", _drop_prone, false, 12)
		dp.name = "DropProne"
		dp.tooltip_text = "No action and no movement. Getting up again takes half your speed"
		extras.add_child(dp)
	if not Steed.of(ch).is_empty():
		for c in _steed_chips(tu, riding):
			extras.add_child(c)
	for lg in _let_go_chips():
		extras.add_child(lg)
	if extras.get_child_count():
		v.add_child(extras)
	else:
		extras.free()
	var p := K.P({"fill": Color(t.bg.fill, 0.9), "radius": 12, "border": Color("#5a96e6"), "bw": 1.5}, v, [10, 5, 10, 6])
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	# No map on screen (the sheet only): a tap brings the map up to walk your token, which counts the
	# feet (the user, 2026-12-09: a tap on Gwark's phone spent all his movement and he hadn't moved);
	# a phone held upright gets the pegboard with your peg picked up, as Move first does. A table
	# with no map at all: a tap spends the rest of the movement, or gives it back.
	if _map == null:
		K.on_tap(p, func():
			if str(net.shared_file) != "" and _walk_on_map():
				return
			if Steed.riding(ch):
				Steed.part(tu).moved = 0 if Steed.moved(tu) > 0 else allowed
			else:
				tu.moved = 0 if int(tu.get("moved", 0)) > 0 else allowed
			net.turn_changed.emit())
	return p

# The steed on the turn bar (core/steed.gd; the user's pick, mockups/shots/app/steed-actions-options.jpg). On it: its own
# three actions, one a turn, beside yours, and Get off; beside it: Ride it. Getting on or off takes half your own speed.
func _steed_chips(tu: Dictionary, riding: bool) -> Array:
	var sh = _sheet()
	var out := []
	if riding:
		var done := Steed.act(tu)
		var row := K.HB(6)
		for a in Steed.ACTS:
			var c := _chip(a + (" ✓" if a == done else ""), _steed_act.bind(a), a == done, 12)
			c.name = "Steed" + a
			c.tooltip_text = {"Dash": "It can go its speed once more this turn", "Disengage": "Its moves draw no opportunity attacks this turn",
				"Dodge": "Attacks on your steed have disadvantage till your next turn"}[a] + ". Its own action, beside yours"
			if done != "" and a != done:
				c.modulate = Color(1, 1, 1, 0.45)
			row.add_child(c)
		out.append(row)
	if sh == null:
		return out
	var gap: int = sh._steed_gap()
	if not riding and gap > 1:
		return out  # too far to get on
	var why: String = net.act_block("move")
	if why == "":
		why = Steed.why_not(ch, tu, not riding, gap)
	var on := _chip(("Get off · %d ft" if riding else "Ride your steed · %d ft") % Steed.cost(ch), sh._steed_ride.bind(not riding), false, 12)
	on.name = "SteedRide"
	on.tooltip_text = why if why != "" else "Half your own speed. Your steed's steps are its own"
	if why != "":
		on.modulate = Color(1, 1, 1, 0.45)
	out.append(on)
	return out

# Its action: one a turn. A tap on the one it took takes it back (a Dash once its extra feet are used stays).
func _steed_act(what: String) -> void:
	var tu: Dictionary = net.my_turn()
	if tu.is_empty() or not Steed.riding(ch):
		return
	var stop: String = net.act_block("move")  # surprised (2014), or the DM paused it
	if stop != "":
		net.say("turn", stop, 4.0)
		return
	var was := Steed.act(tu)
	if was != "" and was != what:
		net.say("turn", "Your steed has one action a turn: it took %s. Tap that to take it back." % was, 4.0)
		return
	if was == "Dash" and Steed.moved(tu) > int(Steed.left(tu, _turn_kit(), ch)[1]) / 2:
		net.say("turn", "It has used its Dash's feet already. Reset the move first.", 4.0)
		return
	Steed.part(tu).act = "" if was == what else what
	if what == "Dodge":
		net.steed_dodge(was != what)
	net.turn_changed.emit()

# "Let go of Kenny": whoever this player holds, before walking off without them (dragging costs double;
# core/reminders.gd step_cost). Letting go takes no action.
func _let_go_chips() -> Array:
	var out := []
	for h in Reminders.holds(net, net.my_entry(), _hidden_now()) if net.in_fight() else []:
		var lg := _chip("Let go of %s" % str(h.name), func():
			Reminders.let_go(net, h)
			net.say("cond", "You let go of %s." % str(h.name), 4)
			_dirty = true, false, 12)
		lg.name = "LetGo"
		lg.tooltip_text = "No action. While you hold %s, walking off drags them along%s" % [str(h.name), "" if h.light else ", and each foot costs more"]
		out.append(lg)
	return out

# The map, to walk your token on: beside the sheet (a tablet showing Spells) or the pegboard
# (ui/table_map.gd). False when there's no sheet to open it from.
func _walk_on_map() -> bool:
	var sh = _sheet()
	if sh == null or not sh.is_inside_tree():
		return false
	var p = sh.get_parent()
	while p != null and not p.has_method("show_map_for_area"):
		p = p.get_parent()
	if p != null:
		p.show_map_for_area()
		return true
	load("res://ui/table_map.gd").move_now(sh, t)
	return true

func _reset_move() -> void:
	var tu: Dictionary = net.my_turn()
	if tu.is_empty():
		return
	load("res://core/opp.gd").over(net)
	if tu.get("from") is Array and tu.from.size() == 2:
		if _map != null:
			_map.turn_reset_token(int(tu.from[0]), int(tu.from[1]))
		else:
			load("res://ui/table_map.gd").put_back(net, Vector2i(int(tu.from[0]), int(tu.from[1])))  # the phone's upright map
	tu.moved = int(tu.get("slipped", 0))  # (out of a grapple for 5 ft: they stay free, _slip_free)
	var sq: Array = Steed.turn_reset(ch, tu)
	if sq.size() == 2:  # got on it this turn: it's back where it stood
		net.summon_put(str(Steed.of(ch).id), str(Steed.of(ch).get("name", "Steed")), int(sq[0]), int(sq[1]))
	if not Steed.of(ch).is_empty():
		_bonus_saved()
	# Stood up from prone this turn: prone again, with the feet back (_stand_up). Dropped by choice: up again.
	if int(tu.get("stood", 0)) > 0 or tu.get("dropped", false):
		Play.set_condition(ch, "Prone", not tu.get("dropped", false))
		tu.erase("stood")
		tu.erase("dropped")
		tu.did.erase("Dropped prone")
		_bonus_saved()
	net.turn_changed.emit()

# Prone on your turn (the user's pick A, 2026-12-09: mockups/shots/app/standup-options.png):
# standing up takes half your speed (both editions); Reset makes you prone again.
func _stand_up(half: int) -> void:
	var tu: Dictionary = net.my_turn()
	if tu.is_empty() or not Play.has_condition(ch, "Prone"):
		return
	Play.set_condition(ch, "Prone", false)
	tu.moved = int(tu.get("moved", 0)) + half
	tu["stood"] = half
	tu.did.append("Stood up")
	_bonus_saved()
	net.turn_changed.emit()

# The feet they'd have but for what holds them (move_left says 0 while they're Grappled).
func _slip_left(tu: Dictionary, kit: Dictionary) -> int:
	return move_left(tu, kit)[0] if Play.cant_act(ch) == "" else 0

# Freedom of Movement, both years: "The target can also spend 5 feet of movement to automatically escape from nonmagical
# restraints, such as manacles or a creature that has it grappled." The DM's device takes it off (ui/hit_card.gd player_escape).
func _slip_free() -> void:
	var tu: Dictionary = net.my_turn()
	var me: Dictionary = net.my_entry()
	if tu.is_empty() or me.is_empty() or not Play.has_condition(ch, "Grappled") or _slip_left(tu, _turn_kit()) < 5:
		return
	if Time.get_ticks_msec() - int(tu.get("slip_at", -9999)) < 4000:  # a double tap: Grappled comes off on the DM's device
		return
	tu["slip_at"] = Time.get_ticks_msec()
	tu.moved = int(tu.get("moved", 0)) + 5
	tu["slipped"] = int(tu.get("slipped", 0)) + 5
	tu.did.append("Got free")
	# (ab, tot: for a DM's older app, which knows only a check's total. It says "Freedom of Movement 99 against DC 14: free".)
	net.log_put({"k": "fight", "text": "%s slips free: 5 ft of movement (%s)." % [str(me.get("name", net.char_name(ch))), ItemPlay.free_of(ch)], "dev": net.device_id(),
		"free": {"id": str(me.get("id", "")), "slip": ItemPlay.free_of(ch), "ab": ItemPlay.free_of(ch), "tot": 99}, "who": net.char_name(ch), "at": Time.get_unix_time_from_system()})
	net.turn_changed.emit()

# "You can drop prone without using any of your speed" (2014), "without using an action or any of your Speed" (2024).
func _drop_prone() -> void:
	var tu: Dictionary = net.my_turn()
	if tu.is_empty() or Play.has_condition(ch, "Prone"):
		return
	Play.set_condition(ch, "Prone", true)
	if int(tu.get("stood", 0)) <= 0:
		tu["dropped"] = true
	tu.did.append("Dropped prone")
	_bonus_saved()
	net.turn_changed.emit()

# B's list, from the Action chip: what an action can be. Attack takes a dot (the sheet's attack
# rolls do too); the others use the action.
# What fits now stays in view, always in the same order; the rest is under More ›, the last one (core/fits.gd,
# ui/more_fold.gd; the user's pick A, 2026-12-28: "only showing what's applicable, the rest on a fold").
func _action_list() -> void:
	var kit := _turn_kit()
	var tu: Dictionary = net.my_turn()
	var body := [K.L("Attack or cast a spell: you pick what with, then who. Rolls from your sheet count here too.", t.fb, 13, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})]
	var flow := K.flow()
	var mark := func(kind: String, what: String):
		if kind == "action" and _blocked("action"):
			return
		net.turn_use(kind, what)
		_close_pop()
		if what == "Dodge":
			get_tree().call_group("cc_sheets", "outside_hit", 0)  # its chip on the sheet's status row
	flow.add_child(_dim("Attack ›", _attack_from_strip, "attack", true))
	flow.add_child(_dim("Cast a spell ›", _spell_list.bind("action"), "cast", true))
	var y24 := Bonus.rules(ch) == "2024"
	var comp: Dictionary = Rules.compute(ch)
	var near := _near_me()
	var more := []  # More's rows
	var put := func(fits: bool, text: String, said: String, fn: Callable, kind: String) -> void:
		if fits:
			flow.add_child(_dim(text, fn, kind))
		else:
			more.append(MoreFold.row("More_" + text.trim_suffix(" ›"), text, said, fn, {"locked": kind != "" and net.act_block(kind) != ""}))
	if _sheet() != null:  # (the aim and the roll are the sheet's)
		for what in ["Grapple", "Shove"]:
			put.call(near.touch and Fits.holds(ch, comp), what + " ›", "Hold a creature beside you: it can't move" if what == "Grapple" else "Push a creature beside you 5 ft away, or knock it prone", _grapple.bind(what), "attack")
	var on_steed := Steed.riding(ch)
	for a in ["Dash", "Disengage", "Dodge", "Help", "Hide", "Ready", "Search"] + (["Influence", "Study"] if y24 else []):
		var said: String = {"Disengage": "Your moves draw no opportunity attacks this turn", "Dodge": "Attacks on you have disadvantage till your next turn",
			"Help": "Give a friend advantage on an attack or a check", "Hide": "Roll your Stealth, out of their sight", "Ready": "Act later, when something you wait for happens",
			"Search": "Look for something: a Wisdom check" if y24 else "Look for something: Perception or Investigation", "Influence": "Talk a creature into something: the DM answers",
			"Study": "Work something out: an Intelligence check"}.get(a, "")
		if on_steed and a in ["Dash", "Disengage"]:
			said = "Your own feet, for after you get off. Your steed has its own Dash" if a == "Dash" else "Your own steps only. Your steed has its own Disengage"
		var fits: bool = (a == "Dash" and not on_steed) or (a == "Disengage" and near.reach and not on_steed) or (a == "Hide" and Fits.trained(comp, "stealth"))
		if a == "Help" and net.in_fight() and not net.my_entry().is_empty():
			put.call(fits, "Help ›", said, _help_list, "action")  # an ally's advantage
		elif a == "Ready":
			put.call(fits, "Ready ›", said, _ready_list, "action")
		elif a == "Hide" and _sheet() != null:
			put.call(fits, a, said, func():
				_close_pop()
				_sheet().hide_go(["action", ""]), "action")  # the Stealth roll (core/hide.gd), and the action with it
		elif a in ["Search", "Influence"] and _sheet() != null:
			put.call(fits, a + " ›", said, func():
				_close_pop()
				_sheet().act_check(a), "action")  # the skill, its roll, and the action with it
		else:
			put.call(fits, a, said, mark.bind("action", a), "action")
	if net.in_fight() and Play.has_condition(ch, "Grappled") and _sheet() != null:
		var ec := _dim("Escape the grapple ›", _escape_list, "action")
		ec.name = "EscapeChip"
		flow.add_child(ec)
	if net.in_fight() and not _downed().is_empty():
		flow.add_child(_dim("Stabilize ›", _stable_list, "action"))  # someone's down
	var why_a: String = net.act_block("attack")
	if why_a != "" and net.act_block("action") != "":
		body.append(K.L(why_a, t.fb, 13, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	var LH = load("res://core/lay_hands.gd")
	if not LH.pool(ch).is_empty() and LH.turn(ch) == "action":  # 2014's; 2024's is in the Bonus list
		var hc := _dim("Lay on Hands · %d ›" % LH.left(ch), lay_hands, "action")
		hc.name = "HandsChip"
		flow.add_child(hc)
	# A cleric's uses are actions; a paladin's may be part of the Attack action, or a bonus action (core/oath.gd):
	# greyed only when none can go now.
	var cd := Channel.menu(ch)
	if cd.size():
		var now := cd.filter(func(o): return net.act_block(Channel.turn_of(ch, o)) == "")
		var cc := _dim("Channel Divinity · %d ›" % Channel.left_all(ch), channel, Channel.turn_of(ch, now[0] if now.size() else cd[0]))
		cc.name = "ChannelChip"
		flow.add_child(cc)
	if Bonus.rules(ch) != "2024" and not Oath.pool(ch, Oath.SENSE).is_empty():  # 2014's: an action, by its own counter
		var sc := _dim("Divine Sense · %d ›" % Channel.left_of(ch, Oath.SENSE), channel.bind(Oath.SENSE), "action")
		sc.name = "SenseChip"
		flow.add_child(sc)
	if Bonus.rules(ch) != "2024" and Effects.has_feature(ch, ClassPlay.DREAD):  # 2024's is in the Bonus list
		var dc := _dim(ClassPlay.DREAD + " ›", dread, "action")
		dc.name = "DreadChip"
		flow.add_child(dc)
	var bw := Breath.of(ch)
	if not bw.is_empty() and _sheet() != null:  # a dragonborn's: 2024's in place of one attack
		var bc := _dim("%s · %d ›" % [Breath.NAME, int(bw.left)], func():
			_close_pop()
			_sheet().breathe(), str(bw.turn))
		bc.name = "BreathChip"
		flow.add_child(bc)
	for x in _sheet().feature_acts() if _sheet() != null else []:  # Divine Intervention, Wild Companion, Land's Aid
		var fa := _dim("%s%s ›" % [x.name, " · %d" % int(x.left) if int(x.left) >= 0 else ""], func():
			_close_pop()
			x.go.call(), str(x.turn))
		fa.name = "FeatureChip"
		flow.add_child(fa)
	put.call(false, "Utilize: use an object ›" if y24 else "Use an object ›", "Something from your pack, or in the room", _gear_list, "")  # the pack's gear (core/gear_use.gd)
	# Find Steed's steed (core/steed.gd): its card, to ride it or send it in.
	if not load("res://core/steed.gd").of(ch).is_empty() and _sheet() != null:
		flow.add_child(_chip("Your steed ›", func():
			_close_pop()
			_sheet().steed_info(), false, 14))
	if Play.druid_level(ch) >= 2 and Bonus.rules(ch) == "2014" and not Play.moon_druid(ch):
		flow.add_child(_chip("Wild Shape ›", func():
			_close_pop()
			_wild_shape("action"), false, 14))
	# Action Surge spends a use (Duet's classes check, 2026-12-17: it never did); none left: no chip.
	# A sheet without the counter (typed in by hand) still gets it.
	var surge_tr := {}
	for tr in Play.trackers(ch):
		if str(tr.name).begins_with("Action Surge") and str(tr.kind) == "resource":
			surge_tr = tr
	if kit.surge and not tu.get("surge", false) and (surge_tr.is_empty() or int(surge_tr.used) < int(surge_tr.max)):
		var surge := func():
			if not surge_tr.is_empty():
				Play.set_used(ch, str(surge_tr.key), int(surge_tr.used) + 1)
				net._saved()
			mark.call("surge", "Action Surge")
		var sc := _chip("Action Surge: one more action", surge, false, 14)
		sc.name = "SurgeChip"
		flow.add_child(sc)
	# Hasted (a Potion of Speed, core/item_play.gd): one more action, of a short list.
	var hasted := ItemPlay.haste(ch)
	if hasted != "" and not tu.get("haste", false):
		flow.add_child(_chip("Haste: one more action ›", _haste_list, false, 14))
	# A potion with your Action (the review, 2026-12-08: a second potion was only in the Bonus list):
	# the same step as the Bonus list's, for you or a player next to you.
	for e in _bonus_opts():
		if str(e.kind) == "offhand" and e.has("nick"):  # part of this action (2024's Nick)
			var nc := _chip("Off-hand attack (Nick) ›", _offhand_list.bind(e), true, 14)
			nc.name = "NickChip"
			flow.add_child(nc)
		if str(e.kind) == "potion" and e.ok:
			var pe: Dictionary = e.duplicate()
			pe.turn = "action"
			pe.note = "With your Action"
			pe["from_action"] = true
			flow.add_child(_chip("%s ›" % str(e.name).split(" ×")[0], _bonus_do.bind(pe, "Drink"), false, 14))
	var turn_key := str(tu.get("key", ""))
	var open := _more_for == turn_key
	var mc := _chip(MoreFold.word(open), func():
		_more_for = "-" if open else turn_key
		_action_list(), false, 14)
	mc.name = "MoreChip"
	flow.add_child(mc)
	body.append(flow)
	# Many rows on a phone held sideways: they scroll inside the card (_popup's place gives them the height that's left).
	var vs := get_viewport_rect().size
	var wide := open and vs.x > vs.y * 1.15 and vs.x >= 640 * K.S  # a phone held sideways, a screen: two columns
	var list := MoreFold.list(t, more, open, 2 if wide else 1)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.visible = open
	sc.add_child(list)
	K.slim_scrollbar(sc, t)
	body.append(sc)
	var undo := ["Not used after all", func():
		if _help_gone(tu):
			_close_pop()
			net.say("turn", "Your Help was already used: an ally rolled with it.", 4.0)
			return
		if _influenced(tu):
			_close_pop()
			net.say("turn", "The DM has answered your Influence already.", 4.0)
			return
		var said := _bonus_undo("act_undo")  # a potion drunk with the Action: back in the pack, its healing gone
		_grapple_undo(tu)
		if "Help" in tu.did and net.in_fight() and not net.my_entry().is_empty():
			net.fight_op({"op": "help_off", "by": str(net.my_entry().id)})  # the ally's advantage goes too
		tu.attacks = 0
		tu.erase("haste_at")  # no swing before Haste's attack now (core/table_net.gd haste_made)
		tu.erase("known_swings")  # nor the swings seen (core/table_net.gd swung)
		tu.erase("light_swung")
		tu.erase("light_with")
		tu.erase("monk_swung")
		tu.erase("ready")
		tu.action = false
		tu.acts = 0  # every action of the turn (core/table_net.gd attack_acts)
		tu.did = tu.did.filter(func(x): return x.begins_with("Bonus:") or x in ["Stood up", "Dropped prone"])
		tu.dash = 0
		net.turn_changed.emit()
		_close_pop()
		if said != "":
			_bonus_toast("Not used after all", said)]
	# Not after a real roll (the turn lock: roll, undo, roll again); the DM's +1 attack is for a mis-tap.
	# Nor after an ally rolled with your Help (Codex's review, 2026-12-15: the action came back and
	# the ally kept the advantage).
	_popup("Your action", body, [undo] if (int(tu.get("attacks", 0)) > 0 or tu.get("action", false)) and int(tu.get("rolls", 0)) == 0 and not _help_gone(tu) and not _influenced(tu) else [], true, "", false, 680 if wide else 460)
	_pop.set_meta("near", near)
	if open:
		_pop.set_meta("fit", sc)

var _more_for := "-"  # the turn whose Action list has More open ("-": none), so Back finds it as it was

# Who's beside me on the table's map, as my own screen shows it (core/fits.gd near).
func _near_me() -> Dictionary:
	var f := TargetPick.table_toks(get_tree())
	if f.net == null or int(f.mine) < 0:
		return Fits.UNKNOWN
	var hides := TargetPick.hides_of(f)
	var foes: Array = f.toks.filter(func(tk): return tk is Dictionary and TargetPick._monster(tk) and not (hides.is_valid() and hides.call(str(tk.get("id", "")))))
	return Fits.near(net, f.toks[int(f.mine)], foes, _table_rec(f), TargetPick.feet_of(net))

# The table's map as this screen has it. f: ui/target_pick.gd table_toks'.
func _table_rec(f: Dictionary) -> Dictionary:
	return f.map.current() if f.map != null else net.host_rec() if net != null else {}

# Whether the DM has answered this turn's Influence (core/table_net.gd influence): the check is on its way, or needs no roll.
func _influenced(tu: Dictionary) -> bool:
	return (tu.get("grapple_ids", []) as Array).any(func(id):
		var e: Dictionary = net.log_entry(str(id))
		return e.get("influence", false) == true and e.get("answered", false) == true)

# Whether the Help this turn sent is gone already: an ally's roll used it.
func _help_gone(tu: Dictionary) -> bool:
	return tu.get("helpSent", false) == true and net.in_fight() and not Fight.help_by(net.fight, str(net.my_entry().get("id", "")))

# Help (both years' free rules; my pick A of mockups/shots/app/help-action-options.jpg, 2026-12-15):
# an ally gets advantage, kept in the fight until your next turn starts (core/fight.gd help_add).
# An attack: a foe within 5 ft of you, picked as an attack aims; 2014 then the ally you aid (their
# first attack on it), 2024 any ally's next attack on it. A check: the ally; 2024 then one of your
# skills. Their device says so; their roll shows "Advantage (Holt's Help)" and uses it up.
func _help_list() -> void:
	if _blocked("action"):
		return
	var y14 := Bonus.rules(ch) == "2014"
	var flow := K.flow()
	flow.add_child(_chip("An attack ›", _help_attack, true, 14))
	flow.add_child(_chip("A check ›", _help_check_ally, true, 14))
	var body := [K.L("An ally gets advantage, until your next turn starts.", t.fb, 13, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}), flow,
		K.L("An attack: a foe within 5 ft of you. %s" % ("The ally you pick has advantage on their first attack on it." if y14 else "The next attack on it by any ally has advantage."), t.fb, 12, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}),
		K.L("A check: %s" % ("the ally's next check, for the task you help with." if y14 else "the ally's next check with one of your skills."), t.fb, 12, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})]
	_popup("Help with what?", body, [["Just mark it", _help_mark]], false)

# Help marked only, as before (no map to pick the foe on, or the table says how).
func _help_mark() -> void:
	if _blocked("action"):
		return
	net.turn_use("action", "Help")
	_close_pop()

func _help_attack() -> void:
	_close_pop()
	var r: Dictionary = await TargetPick.ask(get_tree(), t, "Help", 5, 5, "", "Which foe are you distracting?")
	if r.has("skip"):
		_help_mark()
		return
	if str(r.get("id", "")) == "":
		return  # closed, or nobody in particular
	var foe := {"id": str(r.id), "name": str(r.get("name", "it"))}
	if Bonus.rules(ch) == "2014":
		_help_ally("Whose attack on %s are you helping?" % foe.name, func(al: Dictionary): _help_send("attack", foe, al), str(foe.id))
	else:
		_help_send("attack", foe, {})

func _help_check_ally() -> void:
	_help_ally("Whose check are you helping?", func(al: Dictionary):
		if Bonus.rules(ch) == "2014":
			_help_task(al)
		else:
			_help_skill(al))

# 2014: the task you help with, as the check it needs (Codex's review, 2026-12-15: it was any
# check): a skill's, or a plain ability check (a lock with thieves' tools is Dexterity).
func _help_task(al: Dictionary) -> void:
	var flow := K.flow()
	for sk in Rules.SKILLS:
		flow.add_child(_chip(str(sk[2]), _help_send.bind("check", al, {}, str(sk[2])), true, 14))
	var abs_ := K.flow()
	for ab in ["str", "dex", "con", "int", "wis", "cha"]:
		abs_.add_child(_chip(str(Rules.FULL[ab]).capitalize(), _help_send.bind("check", al, {}, "", ab), false, 14))
	var sh = _sheet()
	var lock := HelpOut.lock_line(sh.s if sh != null else {})
	_popup("Which check is the task?", [K.L("%s's next check for it has advantage: the one the DM calls for." % str(al.get("name", "Their")), t.fb, 13, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}), flow,
		K.L(lock, t.fb, 12, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}), abs_], [], false)

# Stabilize (both years' free rules; my pick A of mockups/shots/app/stabilize-options.jpg,
# 2026-12-15): a DC 10 Wisdom (Medicine) check from your sheet with your action (2024: the Help
# action); on a success the downed one is Stable on their own device (core/table_net.gd send_stable).
func _downed() -> Array:
	return _help_allies().filter(func(e): return str(_player_death(e).get("state", "")) == "down")

func _stable_list() -> void:
	if _blocked("action"):
		return
	_stable_pick("Stabilize who?", "A Wisdom (Medicine) check, DC 10, with your action%s: first aid, beside them." % (" (the Help action)" if Bonus.rules(ch) == "2024" else ""), _stable_roll, 5, false)

# reach: in feet (the user, 2026-12-15: "don't you need to be beside a player at 0 hp"); ranged:
# through a window too (a spell's range), not for hands-on first aid or a touch.
func _stable_pick(q: String, note: String, fn: Callable, reach: int, ranged: bool) -> bool:
	var down := _downed()
	if down.is_empty():
		net.say("turn", "Nobody in this fight is down.", 3.0)
		return false
	var flow := K.flow()
	var far := []
	for e in down:
		var why := _out_of_reach(e, reach, ranged)
		if why != "":
			far.append("%s (%s)" % [str(e.get("name", "?")), why])
			continue
		var pd := _player_death(e)
		flow.add_child(_chip("%s · %s" % [str(e.get("name", "?")), Play.death_count(int(pd.get("success", 0)), int(pd.get("fail", 0)))], fn.bind(e), true, 14))
	var body: Array = [K.L(note, t.fb, 13, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})]
	if flow.get_child_count():
		body.append(flow)  # none in reach: no empty row (seen on the phone, 2026-12-15)
	if far.size():
		body.append(K.L("Out of reach: %s." % ", ".join(far), t.fb, 12, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	_popup(q, body, [], false)
	return true

# Why the entry's token is out of reach of mine ("25 ft away", "a wall between"), "" when it's in
# reach or either token isn't on the map (nothing held back then).
func _out_of_reach(e: Dictionary, reach: int, ranged: bool) -> String:
	var g := _gap_to(e)
	if g.is_empty():
		return ""
	if int(g.ft) > reach:
		return "%d ft away" % int(g.ft)
	if TargetPick.walled(g.walls, g.me, g.tk, ranged):
		return "a wall between"
	return ""

# My token, theirs, the feet between and the map's walls; {} when either isn't on the map.
func _gap_to(e: Dictionary) -> Dictionary:
	var f := TargetPick.table_toks(get_tree())
	if int(f.mine) < 0:
		return {}
	var dev := str(e.get("dev", ""))
	for tk in f.toks:
		if tk is Dictionary and not tk.get("me", false) and (str(tk.get("id", "")) == str(e.get("id", "")) or (dev != "" and str(tk.get("owner", "")) == dev)):
			return {"ft": TargetPick.gap(f.toks[f.mine], tk) * maxi(1, int(net.grid_feet())), "me": f.toks[f.mine], "tk": tk, "walls": TargetPick.walls_of(f)}
	return {}

func _stable_roll(e: Dictionary) -> void:
	if _blocked("action"):
		return
	var sh = _sheet()
	if sh == null:
		return
	_close_pop()
	var med := {}
	for sk in sh.s.get("skills", []):
		if sk is Dictionary and str(sk.get("id", "")) == "medicine":
			med = sk
	var nm := str(e.get("name", "?"))
	var r: Array = await sh._d20("check", "wis", int(med.get("total", 0)), "Medicine: stabilize %s (DC 10)" % nm, "", {"adv": med.get("advFrom", []), "dis": med.get("disFrom", []), "prof": U.num(med.get("prof")) >= 1, "dc": 10})
	if r.is_empty():
		return
	net.turn_use("action", "Help" if Bonus.rules(ch) == "2024" else "Stabilize")
	net.turn["rolls"] = int(net.turn.get("rolls", 0)) + 1  # rolled: the turn lock, as an attack's roll
	var won := int(r[1]) >= 10
	if won:
		net.send_stable(str(e.get("dev", "")), net.char_name(ch), "Medicine %d vs DC 10" % int(r[1]), int(r[2]))
	else:
		net.log_put({"k": "fight", "text": "%s tried to stabilize %s: Medicine %d, DC 10." % [net.char_name(ch), nm, int(r[1])], "nat": int(r[2]), "roller": net.my_id(), "who": net.char_name(ch), "at": Time.get_unix_time_from_system()})
	sh._toast("Stabilize %s" % nm, r[3] + [[r[0], sh.t.text], ["%s is stable: no more death saves." % nm if won else "Not this time (DC 10).", sh.t.success if won else sh.t.danger]], [[str(r[1]), sh.t.text]])
	net.turn_changed.emit()

# Spare the Dying, cast from the sheet (ui/sheet.gd _cast): one who's down becomes Stable, no roll
# (2014: touch; 2024: 15 ft, 30 at level 5, 60 at 11, 120 at 17). False when nobody is.
func spare_the_dying() -> bool:
	if net == null:
		return false
	if not net.in_fight():
		return _spare_out()
	var r := _spare_reach()
	return _stable_pick("Spare the Dying: who?", "They become Stable, no roll (%s)." % ("touch" if r <= 5 else "within %d ft" % r), func(e: Dictionary):
		_close_pop()
		net.send_stable(str(e.get("dev", "")), net.char_name(ch), "Spare the Dying"), r, r > 5)

# Out of a fight (a fall, a trap): the other players' tokens within its reach; the one picked
# becomes Stable on their own device if they're down (core/table_net.gd _stable_in). False when
# none is on the map in reach.
func _spare_out() -> bool:
	var f := TargetPick.table_toks(get_tree())
	if int(f.mine) < 0:
		return false
	var r := _spare_reach()
	var flow := K.flow()
	for tk in f.toks:
		if not (tk is Dictionary) or tk.get("me", false) or str(tk.get("owner", "")) in ["", net.device_id()]:
			continue
		var e := {"id": str(tk.get("id", "")), "dev": str(tk.owner), "name": str(tk.get("name", "?"))}
		if _out_of_reach(e, r, r > 5) == "":
			flow.add_child(_chip(str(e.name), _spare_send.bind(str(e.dev)), true, 14))
	if flow.get_child_count() == 0:
		flow.free()
		return false
	_popup("Spare the Dying: who?", [K.L("If they're down at 0 HP, they become Stable on their own phone (%s)." % ("touch" if r <= 5 else "within %d ft" % r), t.fb, 13, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}), flow], [], false)
	return true

# Revivify, Raise Dead, Resurrection, True Resurrection cast from the sheet (ui/sheet.gd _cast; my
# pick A of mockups/shots/app/revive-options.jpg, with the DM's Bring back): who's dead at the
# table, in reach of a touch; Revivify's minute (10 rounds) when they died in this fight. Their own
# device brings them back (core/table_net.gd _revive_in). False when nobody's dead.
func revive(spell: String) -> bool:
	if net == null or str(net.role) == "":
		return false
	var r: Dictionary = Play.revive_spell(spell)
	if dead_players().is_empty():
		return false
	var who := _revive_who(spell)
	var flow := K.flow()
	flow.name = "ReviveWho"
	var unsure := []
	for e in who.ok:
		var sub := ""
		if int(e.get("died", 0)) > 0:
			sub = " · died in round %d" % int(e.died)
		elif r.has("rounds") and int(e.get("ago", -1)) >= 0:
			sub = " · died %s ago" % Clock.passed(int(e.ago))
		elif r.has("rounds"):
			unsure.append(str(e.get("name", "?")))
		var npc: bool = str(e.get("dev", "")) == ""
		var b := _chip(str(e.get("name", "?")) + sub, _revive_npc.bind(e, str(r.get("name", spell))) if npc else _revive_send.bind(str(e.get("dev", "")), str(r.get("name", spell))), true, 14)
		b.name = "Revive_" + str(e.id if npc else e.get("dev", ""))
		flow.add_child(b)
	var back := "all their hit points" if int(r.get("hp", 1)) < 0 else "1 hit point"
	var took: Array = Play.last_spent.get("mats", [])  # this table asks for the diamond: which one went
	var note := "Back to life with %s. A touch; it uses up %s." % [back, Play.Materials.yours(took) if took.size() else str(r.get("cost", "its components"))]
	if r.has("rounds"):
		note += " Only within a minute (10 rounds) of dying."
	if int(r.get("minus", 0)) > 0:
		note += " They take −%d on attack rolls, saves and checks, one less each long rest." % int(r.minus)
	var body: Array = [K.L(note, t.fb, 13, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})]
	if flow.get_child_count():
		body.append(flow)
	# Died outside this fight (between fights, or before it began): the app can't tell how long ago
	# in the game, so they can be picked; the DM says (and can take it back). Codex's review, 2026-12-16.
	if unsure.size():
		body.append(K.L("%s died outside this fight: only if it was within a minute. The DM can take it back." % ", ".join(unsure), t.fb, 12, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	if who.late.size():
		body.append(K.L("Too late for %s: %s. Raise Dead still can." % [str(r.get("name", spell)), ", ".join(who.late)], t.fb, 12, t.danger, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	if who.far.size():
		body.append(K.L("Out of reach: %s." % ", ".join(who.far), t.fb, 12, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	_popup("%s: who?" % str(r.get("name", spell)), body, [], false)
	return true

# Who `spell` can bring back now: {ok: the dead in a touch's reach and in time (dead_players'
# entries), late: ["Kip (died 14 rounds ago)"], far: ["Eri (30 ft away)"]}.
func _revive_who(spell: String) -> Dictionary:
	var r: Dictionary = Play.revive_spell(spell)
	var out := {"ok": [], "late": [], "far": []}
	for e in dead_players():
		var nm := str(e.get("name", "?"))
		var why := _out_of_reach(e, 5, false)
		if why != "":
			out.far.append("%s (%s)" % [nm, why])
			continue
		if r.has("rounds") and net.in_fight() and int(e.get("died", 0)) > 0:
			var ago := int(net.fight.get("round", 0)) - int(e.died)
			if ago > int(r.rounds):
				out.late.append("%s (died %d rounds ago)" % [nm, ago])
				continue
		elif r.has("rounds") and int(e.get("ago", -1)) > int(r.rounds) * 6:
			out.late.append("%s (died %s ago)" % [nm, Clock.passed(int(e.ago))])  # by the game clock
			continue
		out.ok.append(e)
	return out

# Before such a spell is cast (ui/sheet.gd _cast): why it isn't cast (the slot kept), "" when it
# can be: nobody at the table dead, or (with the spell) nobody dead it can reach in time (Codex's
# review, 2026-12-16: the slot was spent, then the list had nobody to pick).
func revive_why_not(spell := "") -> String:
	if net == null or str(net.role) == "":
		return ""
	if dead_players().is_empty():
		return "Nobody at the table is dead."
	if spell == "":
		return ""
	var who := _revive_who(spell)
	if not who.ok.is_empty():
		return ""
	var why := []
	if who.late.size():
		why.append("Too late for %s: %s." % [str(Play.revive_spell(spell).get("name", spell)), ", ".join(who.late)])
	if who.far.size():
		why.append("Out of reach (a touch): %s." % ", ".join(who.far))
	return " ".join(why)

# The dead: the other players in this fight ({id, dev, name, died: the round, 0 unknown,
# ago: seconds since by the game clock, -1 unknown}),
# then the others at the table, as their devices last told it (core/table_net.gd down_of).
func dead_players() -> Array:
	var out := []
	var seen := {}
	if net.in_fight():
		for e in _help_allies():
			var pd := _player_death(e)
			if str(pd.get("state", "")) == "dead":
				var x: Dictionary = e.duplicate()
				x["died"] = int(e.ds.get("died", 0)) if e.get("ds") is Dictionary else 0
				x["ago"] = net.died_ago(int(e.ds.get("e", -1))) if e.get("ds") is Dictionary else -1
				out.append(x)
			seen[str(e.get("dev", ""))] = true
	var toks: Array = TargetPick.table_toks(get_tree()).get("toks", [])
	for pl in net.players():
		var dev := str(pl.get("id", ""))
		if dev == "" or dev == net.device_id() or pl.get("dm", false) or seen.has(dev):
			continue
		var tk := {}
		for x in toks:
			if x is Dictionary and str(x.get("owner", "")) == dev:
				tk = x
		if net.down_of(dev, tk) == "dead":
			out.append({"id": str(tk.get("id", "")), "dev": dev, "name": str(pl.get("name", "?")), "died": 0, "ago": net.died_ago(int(tk.get("de", -1)))})
	# And the DM's NPCs at 0 hit points: the DM's device keeps those (_revive_npc).
	var hides := TargetPick.hides_of(TargetPick.table_toks(get_tree()))
	for tk in toks:
		if tk is Dictionary and str(tk.get("npc", "")) != "" and TargetPick._monster(tk) and tk.has("hp") and int(tk.hp) <= 0 and not (hides.is_valid() and hides.call(str(tk.get("id", "")))):
			out.append({"id": str(tk.id), "dev": "", "name": str(tk.get("name", "?")), "died": 0, "ago": -1, "hp_max": int(tk.get("hp_max", 999))})
	return out

func _revive_send(dev: String, spell: String) -> void:
	_close_pop()
	net.send_revive(dev, net.char_name(ch), spell)

func _revive_npc(e: Dictionary, spell: String) -> void:
	_close_pop()
	HealTo.give(net, ch, {"kind": "token", "id": str(e.id), "name": str(e.name)}, int(e.hp_max) if int(Play.revive_spell(spell).get("hp", 1)) < 0 else 1, spell)

func _spare_send(dev: String) -> void:
	_close_pop()
	net.send_stable(dev, net.char_name(ch), "Spare the Dying")

func _spare_reach() -> int:
	if Bonus.rules(ch) == "2014":
		return 5
	var ft := ClassPlay.spare_ft(Rewards.level_of(ch))
	for sp in U.ag(ch, "spells"):  # a druid 15's cantrips reach 300 ft more
		if sp is Dictionary and str(sp.get("name", "")) == "Spare the Dying":
			return ft + ClassPlay.far(ch, sp)
	return ft

# Before the cantrip is cast (ui/sheet.gd _cast): why it would do nothing in this fight (nobody's
# down, or nobody who is within its reach), "" when someone can be picked, or out of a fight.
func spare_why_not() -> String:
	if net == null or not net.in_fight():
		return ""
	var down := _downed()
	if down.is_empty():
		return "Nobody in this fight is down."
	var r := _spare_reach()
	if down.any(func(e): return _out_of_reach(e, r, r > 5) == ""):
		return ""
	return "Nobody who's down is %s." % ("in reach of your touch" if r <= 5 else "within %d ft of you" % r)

# The others in the fight on players' devices: who Help can be for.
func _help_allies() -> Array:
	var me := str(net.my_entry().get("id", ""))
	return net.fight.get("list", []).filter(func(e): return e is Dictionary and str(e.get("dev", "")) != "" and str(e.get("id", "")) != me)

# The DM's NPCs in the fight (their tokens carry "npc": ui/npc_page.gd), not foe: a 2014 attack
# Help can be for one (Codex's review, 2026-12-15); the DM's card rolls its attack and uses it.
func _help_npcs(foe: String) -> Array:
	var npc := {}
	var f := TargetPick.table_toks(get_tree())
	var hides := TargetPick.hides_of(f)
	for tk in f.toks:
		if tk is Dictionary and str(tk.get("npc", "")) != "" and not (hides.is_valid() and hides.call(str(tk.get("id", "")))):
			npc[str(tk.get("id", ""))] = true
	return net.fight.get("list", []).filter(func(e): return e is Dictionary and str(e.get("dev", "")) == "" and npc.has(str(e.get("id", ""))) and str(e.get("id", "")) != foe)

# foe: a 2014 attack's foe; the NPCs are listed too, after the players.
func _help_ally(q: String, fn: Callable, foe := "") -> void:
	var flow := K.flow()
	for e in _help_allies() + (_help_npcs(foe) if foe != "" else []):
		# How far they are (Codex's review, 2026-12-15): a check Help needs them near enough to help,
		# the DM's call (no number in either year's rules).
		var g := _gap_to(e)
		flow.add_child(_chip(str(e.get("name", "?")) + (" · %d ft" % int(g.ft) if not g.is_empty() else ""), fn.bind(e), true, 14))
	var body: Array = [flow]
	if flow.get_child_count() == 0:
		flow.free()
		body = [K.L("Nobody else in this fight plays from a device.", t.fb, 13, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})]
	_popup(q, body, [["Just mark it", _help_mark]], false)

# 2024: one of your skill proficiencies; their next check with it has advantage.
func _help_skill(al: Dictionary) -> void:
	var sh = _sheet()
	var flow := K.flow()
	for sk in (sh.s.get("skills", []) if sh != null else []):
		if sk is Dictionary and float(sk.get("prof", 0)) >= 1:
			flow.add_child(_chip(str(sk.get("name", "")), _help_send.bind("check", al, {}, str(sk.get("name", ""))), true, 14))
	# Your tools by name (Codex's review, 2026-12-15: "A tool you know" counted for any check).
	for tl in ((sh.s.get("proficiencies", {}) as Dictionary).get("tools", []) if sh != null and sh.s.get("proficiencies") is Dictionary else []):
		flow.add_child(_chip(str(tl), _help_send.bind("check", al, {}, str(tl)), false, 14))
	_popup("Which of your skills or tools?", [K.L("%s's next check with it has advantage." % str(al.get("name", "Their")), t.fb, 13, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}), flow], [["Just mark it", _help_mark]], false)

# tgt: the foe ({id, name}, kind "attack") or the ally's entry (kind "check"); ally: 2014's ally for
# an attack, {} for any ally; skill: a check's skill or tool; ab: 2014's ability check ("str").
func _help_send(kind: String, tgt: Dictionary, ally: Dictionary, skill := "", ab := "") -> void:
	if _blocked("action"):
		return
	var me: Dictionary = net.my_entry()
	if me.is_empty() or not net.in_fight():
		return
	var mine := str(me.get("name", "?"))
	net.fight_op({"op": "help", "kind": kind, "id": str(tgt.get("id", "")), "by": str(me.get("id", "")), "for": str(ally.get("id", "")), "skill": skill, "ab": ab}.merged(HelpOut.knows(_sheet(), kind == "check" and Bonus.rules(ch) == "2014")))
	var devs := []
	var told := ""
	var said := ""
	var what := skill if skill != "" else str(Rules.FULL.get(ab, "")).capitalize()
	var sk := (what + " ") if what != "" else ""
	if kind == "check":
		devs = [str(tgt.get("dev", ""))]
		told = "%s helps you: advantage on your next %scheck, until %s's next turn." % [mine, sk, mine]
		said = "%s has advantage on their next %scheck, until your next turn." % [str(tgt.get("name", "?")), sk]
	elif not ally.is_empty():
		devs = [str(ally.get("dev", ""))]
		told = "%s helps you: advantage on your first attack on %s, until %s's next turn." % [mine, str(tgt.get("name", "it")), mine]
		said = "%s's first attack on %s has advantage, until your next turn." % [str(ally.get("name", "?")), str(tgt.get("name", "it"))]
	else:
		for e in _help_allies():
			if not (str(e.dev) in devs):
				devs.append(str(e.dev))
		told = "%s is distracting %s: the next attack on it by one of you has advantage, until %s's next turn." % [mine, str(tgt.get("name", "it")), mine]
		said = "The next attack on %s by one of your allies has advantage, until your next turn." % str(tgt.get("name", "it"))
	net.help_tell(devs, told)
	net.turn_use("action", "Help")
	net.my_turn()["helpSent"] = true  # its Undo goes once an ally rolls with it (_help_gone)
	_close_pop()
	_bonus_toast("Help", said)

# Haste's extra action (both years): one weapon attack, Dash, Disengage, Hide, or Use an Object
# (2024: Utilize). The attack adds one to the turn's attacks (core/table_net.gd act_block). Its name is
# each year's: SRD 5.1 "the Attack (one weapon attack only)", SRD 5.2 "the Attack (one attack only)".
func _haste_list() -> void:
	var tu: Dictionary = net.my_turn()
	var flow := K.flow()
	var y24: bool = Bonus.rules(ch) == "2024"
	var go := func(what: String):
		tu["haste"] = true
		if what == "attack":
			tu["hasteAtk"] = true
			# Only a swing from now on is Haste's (core/table_net.gd haste_made), as flurry_at.
			tu["haste_at"] = net.weapon_swings(tu)
		elif what == "Dash":
			tu.dash = int(tu.get("dash", 0)) + 1
		tu.did.append("Haste: " + ("one attack" if what == "attack" else what))
		net.turn_changed.emit()
		_close_pop()
		if what == "attack":
			_attack_list(true)
	flow.add_child(_chip("One attack ›" if y24 else "One weapon attack ›", go.bind("attack"), true, 14))
	for a in ["Dash", "Disengage", "Hide", "Utilize" if y24 else "Use an Object"]:
		var fn := go.bind(a)
		if a == "Hide" and _sheet() != null:
			fn = func():
				_close_pop()
				if await _sheet().hide_go(["", ""]):
					go.call("Hide")
		flow.add_child(_chip(a, fn, false, 14))
	_popup("Haste: one more action", [K.L("From %s. One %sattack only (not a spell), or one of these." % [ItemPlay.haste(ch), "" if y24 else "weapon "], t.fb, 13, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}), flow],
		[["Back", _action_list]], false, "haste", true)

# Held: your action to get free, Athletics or Acrobatics, your pick (both years). The DM's device has the escape
# DC and takes Grappled off (ui/hit_card.gd player_escape); an older one shows the line, and the DM does it.
func _escape_list() -> void:
	if _blocked("action"):
		return
	var sks: Array = _sheet().s.get("skills", []).filter(func(k): return k is Dictionary and str(k.get("id", "")) in ["athletics", "acrobatics"])
	sks.sort_custom(func(a, b): return int(a.get("total", 0)) > int(b.get("total", 0)))
	_popup("Escape the grapple", [K.L("Your action: a check against whoever holds you.", t.fb, 13, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})],
		sks.map(func(k): return ["%s %s" % [str(k.name), U.signed(int(k.get("total", 0)))], _escape_roll.bind(k)]))

func _escape_roll(sk: Dictionary) -> void:
	_close_pop()
	var sh = _sheet()
	if sh == null or _blocked("action"):
		return
	var nm := str(sk.name)
	# A mimic's: "Ability checks made to escape this grapple have disadvantage".
	var by: Dictionary = net.table_token(str(Reminders.grip(net, net.my_entry()).get("by_id", "")))
	var glue := [str(by.get("name", "Its grip"))] if not by.is_empty() and Grapple.hold_words(Monsters.of(by)).to_lower().contains("to escape this grapple have disadvantage") else []
	var r: Array = await sh._d20("check", "str" if str(sk.id) == "athletics" else "dex", int(sk.get("total", 0)), nm + ": escape the grapple", "",
		{"adv": sk.get("advFrom", []) + Grapple.escape_adv(ch), "dis": sk.get("disFrom", []) + glue, "prof": U.num(sk.get("prof")) >= 1, "contest": Edition.of(ch) != "2024"})
	if r.is_empty() or not is_instance_valid(sh):
		return
	net.turn_use("action", "Escape")
	net.turn["rolls"] = int(net.turn.get("rolls", 0)) + 1  # rolled: the turn lock, as an attack's roll
	sh._toast(nm + ": escape the grapple", r[3] + [[r[0], sh.t.text]], [[str(r[1]), sh.t.accent]])
	var me: Dictionary = net.my_entry()
	net.log_put({"k": "fight", "text": "%s tries to get free: %s %d." % [str(me.get("name", net.char_name(ch))), nm, int(r[1])], "dev": net.device_id(),
		"free": {"id": str(me.get("id", "")), "ab": nm, "tot": int(r[1])}, "nat": int(r[2]), "who": net.char_name(ch), "at": Time.get_unix_time_from_system()})
	net.turn_changed.emit()

# Grapple and Shove (core/grapple.gd): each takes one attack of the Attack action, at a creature
# within 5 ft. The DM rolls the target's side and sets the condition on its token.
func _grapple(what: String) -> void:
	if _blocked("attack"):
		return
	_close_pop()
	var sh = _sheet()
	if sh == null:
		return
	var at: String = await sh._aim_first(what, 5, -1, true)  # who, when more than one is beside you
	if at == "-" or not is_instance_valid(sh):
		return  # tapped away, or moving first: nothing used
	var tg: Dictionary = net.my_target() if at != "" else {}
	var size := Grapple.size_ok(ch, tg)
	if tg.is_empty() and at != "":
		tg = {"name": at.trim_prefix(" → ")}  # another player's token: its name, its size unknown
	if size == 0:
		_bonus_toast(what, "%s is more than one size larger than you: you can't %s it." % [str(tg.get("name", "It")), what.to_lower()])
		return
	if what != "Shove":
		var full := Grapple.hands_full(ch, Reminders.holds(net, net.my_entry()).map(func(h): return str(h.name)))
		if full.is_empty():
			_grapple_go(what, "", tg, size)
			return
		_popup("Grapple%s: a free hand?" % at, [K.L("It takes a free hand, one for each creature you hold. In yours: %s. Dropping a weapon or letting go of someone is free; taking off a shield is an action." % net._and(full), t.fb, 13, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})], [
			["A hand is free", func():
				_close_pop()
				_grapple_go(what, "", tg, size)],
			["Not now", _close_pop]])
		return
	# A shove: push or knock Prone, the shover's pick (both editions).
	_popup("Shove" + at, [K.L("Push it 5 ft away, or knock it Prone?", t.fb, 13, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})], [
		["Push 5 ft", func():
			_close_pop()
			_grapple_go(what, "push", tg, size)],
		["Knock Prone", func():
			_close_pop()
			_grapple_go(what, "prone", tg, size)]], false)

func _grapple_go(what: String, how: String, tg: Dictionary, size: int) -> void:
	var sh = _sheet()
	if sh == null:
		return
	var comp: Dictionary = Rules.compute(ch)
	var e := {"id": net.new_id(), "k": "grapple", "who": net.char_name(ch), "to": str(tg.get("name", "")), "to_id": str(tg.get("id", "")),
		"what": what, "how": how, "rules": Edition.of(ch), "size": size, "dev": net.device_id(), "at": Time.get_unix_time_from_system()}
	var title := "%s%s" % [what, (" → " + e.to) if e.to != "" else ""]
	if e.rules == "2024":
		e["dc"] = Grapple.dc(ch, comp)
		_bonus_toast(title, Grapple.words(e)[1])
	else:
		var ath: Dictionary = Grapple.athletics(comp)
		var r: Array = await sh._d20("check", "str", int(ath.total), "Athletics: " + title, str(ath.mode), {"prof": ath.prof, "contest": true})
		if r.is_empty() or not is_instance_valid(sh):
			return  # tapped away: no roll, nothing used
		e["roll"] = int(r[1])
		e["nat"] = int(r[2])
		e["ath"] = int(ath.total)  # the monster's escape is a contest with it (ui/hit_card.gd grapple_escape)
		sh._toast("Athletics: " + title, r[3] + [[r[0], sh.t.text], [Grapple.words(e)[1].get_slice(": ", 1), sh.t.text2]], [[str(r[1]), sh.t.accent]])
	net.swung({"name": what})  # not a light weapon (the off-hand attack's reminder)
	net.turn_use("attack", what)
	Effects.rage_kept(ch, "attack", true)  # a Grapple or Shove keeps Rage going (2024: an enemy's save)
	var tu: Dictionary = net.my_turn()
	if not tu.is_empty():
		var ids: Array = tu.get("grapple_ids", [])
		ids.append(e.id)
		tu["grapple_ids"] = ids  # "Not used after all" marks these lines undone
	net.log_put(e)

# "Not used after all": the history's grapple and shove lines this turn, undone.
func _grapple_undo(tu: Dictionary) -> void:
	for id in tu.get("grapple_ids", []):
		net.log_put({"id": str(id), "undone": true})
	tu.erase("grapple_ids")

# ---------- the bonus action (the user's pick, 2026-12-08: A in
# mockups/shots/app/bonus-action-options.png; on an upright screen the card sits at the bottom) ----------

const BONUS_COL := Color("#c88ce0")
var _bsel := {}  # the second step's picks: {n: dice, to: device ("" = you)}

# What a bonus action was used for this turn ("" if none).
static func bonus_by(tu: Dictionary) -> String:
	if str(tu.get("bonus_by", "")) != "":
		return str(tu.bonus_by)
	for d in tu.get("did", []):
		if str(d).begins_with("Bonus: "):
			return str(d).trim_prefix("Bonus: ")
	return "a bonus action" if tu.get("bonus", false) else ""

# The Bonus action list's rows, with the table's potion rule (the user, 2026-12-08: "we treat a
# potion as a bonus action, but only 1 bonus action potion per turn, another potion is your
# action"): once the bonus action is used, a potion takes the Action.
func _bonus_opts() -> Array:
	if ch.is_empty():
		return []
	var opts: Array = Bonus.options(ch, Rules.compute(ch), net.house_rule("potion") if net != null else "")
	var tu: Dictionary = net.my_turn() if net != null else {}
	var by_rules: bool = net != null and net.house_rule("potion") == "srd"  # SRD 5.2: a potion is a bonus action, never the Action
	for e in opts:
		if str(e.kind) == "potion" and str(e.turn) == "bonus" and tu.get("bonus", false) and not e.get("salve", false) and not by_rules:
			e.turn = "action"
			e.note = "Your bonus action is used: another potion takes your Action"
		elif str(e.kind) == "offhand" and int(tu.get("attacks", 0)) <= 0 and not tu.is_empty():
			e.note = "Attack first: it comes after your Attack action"
		elif str(e.kind) == "offhand" and not tu.is_empty() and int(tu.get("attacks", 0)) <= int(tu.get("cantrip_took", 0)):
			# Only a cantrip rolled: that isn't the Attack action (core/table_net.gd _cantrip_block).
			e.note = "Attack with a weapon first: a cantrip isn't the Attack action"
		elif str(e.kind) == "offhand" and not tu.is_empty() and not tu.get("light_swung", false) and int(tu.get("known_swings", 0)) >= net.weapon_swings(tu):
			# Every swing seen, none with a light weapon (core/table_net.gd swung; Duet's SRD night list,
			# 2026-12-21, #1): a Longsword swing doesn't start it. Extra Attack's swing left can.
			e.note = ("Attack with a Light weapon first" if Bonus.rules(ch) == "2024" else "Attack with a light melee weapon first") + ": this turn's swings weren't with one"
		elif str(e.kind) == "offhand" and not tu.is_empty() and tu.get("nicked", false):
			e.note = "Used this turn, with Nick"
		elif str(e.kind) == "offhand" and not _nick_ready(e, tu).is_empty():
			e["nick"] = _nick_ready(e, tu)
			var nick: Array = e.nick.filter(func(a): return not _same_hand(a, tu))
			if nick.size():
				e.note = "Nick: with your %s it's part of your Attack action, so your bonus action stays free" % " or ".join(nick.map(func(a): return str(a.name)))
		elif str(e.name).begins_with("Martial Arts") and str(e.note) != "":
			pass  # armor or a shield is on (core/bonus.gd arts_off): that's what to say
		elif (str(e.name) == "Flurry of Blows" or str(e.name).begins_with("Martial Arts")) and Bonus.rules(ch) != "2024" and not tu.is_empty() and int(tu.get("attacks", 0)) <= int(tu.get("cantrip_took", 0)):
			# 2014: "Immediately after you take the Attack action" (SRD 5.1; Codex's review, 2026-12-17);
			# Martial Arts' strike too ("When you use the Attack action…"). 2024's need no Attack action first (SRD 5.2).
			e.note = "Attack first: it comes right after your Attack action"
		elif str(e.name).begins_with("Martial Arts") and Bonus.rules(ch) != "2024" and not tu.is_empty() and not tu.get("monk_swung", false) and int(tu.get("known_swings", 0)) >= net.weapon_swings(tu):
			# Every swing seen, none unarmed or with a monk weapon (core/table_net.gd swung), as the
			# off-hand attack above. Flurry of Blows comes after any Attack action.
			e.note = "Attack with an unarmed strike or a monk weapon first: this turn's swings weren't with one"
		if e.has("hand_no") and str(e.note) != str(e.hand_no):
			e.note = "%s. %s" % [e.hand_no, e.note]
		if str(e.kind) == "offhand" and not tu.get("nicked", false):
			var same: Array = (e.get("weapons", []) as Array).filter(func(a): return _same_hand(a, tu))
			if same.size():
				e.note = ("%s. " % e.note if str(e.note) != "" else "") + "You attacked with your %s: this one is with a different light weapon" % str(same[0].name)
	return opts

# The one light weapon swung this turn, with no second of it in the other hand (two daggers in one row): "a different light
# melee weapon" (2014), "a different Light weapon" (2024). Said, never refused (Duet, 2027-01-02, M4).
func _same_hand(a: Dictionary, tu: Dictionary) -> bool:
	return str(tu.get("light_with", "")) != "" and str(a.get("item", "")) == str(tu.light_with) and int(a.get("qty", 1)) < 2

# A tap on the Reaction tile. "Used" gives it back, a slip. "Ready" only says how it goes: a new player tapped it first
# thing on her turn to set one up, and it was marked used, so nothing asked her later (the user, from Friday's game,
# 2027-01-02). "I used it" marks one the app didn't see (ui/table_banner.gd).
func _react_tap() -> void:
	if net.reaction_used:
		net.use_reaction(false)
		return
	var said := "Nothing to react to yet, so there's nothing to set up. When something happens you can react to, like an attack that hits you, the app asks you by itself."
	if net.readied():
		said = "You have something readied: it takes your reaction. When what you wait for happens, tap the attack or the spell."
	net.say("react", said, 10.0)

# 2024's Nick (core/mastery.gd): "When you make the extra attack of the Light property, you can make it as
# part of the Attack action instead of as a Bonus Action. You can make this extra attack only once per
# turn." The off-hand weapons with it, once an attack with a Light weapon has been seen this turn and
# the off-hand attack hasn't been made yet, either way; [] otherwise.
func _nick_ready(e: Dictionary, tu: Dictionary) -> Array:
	if tu.is_empty() or not tu.get("light_swung", false) or tu.get("nicked", false) or (tu.get("bonus", false) and bonus_by(tu).contains("Off-hand")):
		return []
	if load("res://core/lasting.gd").one_attack(U.ag(U.dg(ch, "state"), "conditions"), true):
		return []  # Slowed: one attack in its Attack action, and Nick's would be the second
	return (e.get("weapons", []) as Array).filter(func(a): return str(a.get("mastery", "")) == "Nick")

func _bonus_list() -> void:
	var tu: Dictionary = net.my_turn()
	var opts: Array = _bonus_opts()
	var body := []
	if tu.get("bonus", false):
		body.append(K.L("Used: %s. %s" % [bonus_by(tu), "Fleet Step: Step of the Wind is still yours, right after it." if load("res://core/class_play.gd").fleet(ch, tu) else "One bonus action a turn; a second is the DM's call."], t.fb, 13, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	elif opts.is_empty():
		body.append(K.L("Nothing on your sheet gives you a bonus action. A spell, a feature or a potion would show here.", t.fb, 13, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	var list := K.VB(6)
	var group := ""
	for e in opts:
		if str(e.group) != group:
			group = str(e.group)
			list.add_child(K.L(group.to_upper(), t.fb, 11, t.text2))
		list.add_child(_bonus_row(e))
	if opts.size() > 4:
		# A long list scrolls inside the card, so the buttons stay on the screen.
		var sc := ScrollContainer.new()
		sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		sc.custom_minimum_size.y = minf(get_viewport_rect().size.y * 0.55, (opts.size() * 70 + 60) * K.S)
		list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sc.add_child(list)
		body.append(sc)
	elif opts.size():
		body.append(list)
	var btns := [["Something else", func():
		net.turn_use("bonus", "Bonus: other")
		_close_pop()]]
	if tu.get("bonus", false):
		btns.push_front(["Not used after all", func():
			var said := _bonus_undo()
			tu.bonus = false
			tu.erase("bonus_by")
			tu.did = tu.did.filter(func(x): return not str(x).begins_with("Bonus: "))
			net.turn_changed.emit()
			_close_pop()
			if said != "":
				_bonus_toast("Not used after all", said)])
	btns.append(["Close", _close_pop])
	_popup("Your bonus action", body, btns, false, "one per turn", true)

# A row: the name with its uses as dots, what it does, and the button that does it.
func _bonus_row(e: Dictionary) -> Control:
	var ok: bool = e.get("ok", true)
	var head := K.HB(8, [K.L(str(e.name), t.fb, 16, t.text if ok else t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"clip": true})])
	var u: Dictionary = e.get("uses", {})
	if not u.is_empty():
		if int(u.max) <= 8:
			head.add_child(K.center_v(K.pips(int(u.max), int(u.left), BONUS_COL, Color(t.text2, 0.5), 5.0)))
		else:
			head.add_child(K.center_v(K.L("%d of %d left" % [int(u.left), int(u.max)], t.fb, 13, t.text2)))
	var words := K.VB(2, [head])
	if str(e.line) != "":
		words.add_child(K.L(str(e.line), t.fb, 13, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	if str(e.get("note", "")) != "":
		words.add_child(K.L(str(e.note), t.fb, 12, t.accent, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var chips := K.HB(6)
	for b in e.btns:
		var says := str(b)
		if str(e.kind) == "spell" and int(e.spell) < U.ag(ch, "spells").size():  # "Healing Word, level 1"
			says = Play.cast_words(str(e.name), Play.plain_level(ch, int(e.spell)))
		chips.add_child(K.center_v(_paid_chip(e, str(b)) if e.has("paid") else _chip_of(K.wrap_at(K.L(says, t.fb, 14, t.bg.fill2 if ok else t.text, HORIZONTAL_ALIGNMENT_CENTER), 150), _bonus_do.bind(e, str(b)), ok)))
	var stripe := ColorRect.new()
	stripe.color = BONUS_COL if ok else Color(BONUS_COL, 0.35)
	stripe.custom_minimum_size = Vector2(3 * K.S, 0)
	var inner: Control
	if e.btns.size() > 1:
		words.add_child(chips)  # several buttons (Dash, Disengage, Hide): under the words
		inner = K.HB(10, [stripe, words])
	else:
		inner = K.HB(10, [stripe, words, K.center_v(chips)])
	return K.P({"fill": Color(t.bg.fill, 0.9), "radius": 10}, inner, [8, 8, 10, 8])

# A button on a row where some are free (a 2024 monk's: core/bonus.gd _focus): the one that spends a
# point is the gold one with a dot, grey with none left (a tap still says why); the free one is plain.
func _paid_chip(e: Dictionary, b: String) -> Control:
	var fn := _bonus_do.bind(e, b)
	if not Bonus.pays(e, b):
		return _chip(b, fn, false, 14)
	var u: Dictionary = e.get("uses", {})
	var can: bool = u.is_empty() or int(u.left) > 0
	var ink: Color = t.bg.fill2 if can else t.text2
	var dot := K.pips(1, 1, ink, ink, 3.5)
	dot.name = "PaidDot"
	var p := K.P({"fill": Color(t.accent, 0.92) if can else Color(t.bg.fill2, 0.95), "radius": 14, "border": Color(t.accent, 0.5 if can else 0.2), "bw": 1.0},
		K.HB(5, [K.L(b, t.fb, 14, ink, HORIZONTAL_ALIGNMENT_CENTER), K.center_v(dot)]), [10, 5, 6, 5])
	K.on_tap(p, fn)
	p.mouse_filter = Control.MOUSE_FILTER_STOP  # after on_tap, as _chip
	p.tooltip_text = "Spends a point" if can else "No points left"
	return p

# A row's button. Healing that could go to someone else, and Bardic Inspiration, ask first.
func _bonus_do(e: Dictionary, b: String) -> void:
	var sh = _sheet()
	var no_left := func():
		var u: Dictionary = e.get("uses", {})
		var back: String = {"short": "a short or long rest brings", "long": "a long rest brings"}.get(str(u.get("reset", "")), "a rest brings")
		_bonus_toast(str(e.name), "None left: %s %s back." % [back, "them" if int(u.get("max", 1)) > 1 else "it"])
	if str(e.name) == "Bardic Inspiration" and b != "Use":  # Font of Inspiration: no action, so the list stays
		var got: String = load("res://core/class_play.gd").font_go(ch)
		_bonus_saved()
		_bonus_list()
		_bonus_toast("Font of Inspiration", got if got != "" else "No slot left, or no use to get back.")
		return
	if str(e.name) == "Wild Shape" and b != "Choose ›":  # Wild Resurgence, the same
		var why := _wild_why()
		var got: String = SlotsBack.wild_use(ch) if why == "" else ""
		if got != "":
			_wild_used()
			_bonus_saved()
		_bonus_list()
		_bonus_toast("Wild Resurgence", why if why != "" else (got if got != "" else "No slot left, or a Wild Shape is still there."))
		return
	match str(e.kind):
		"magic":
			font_magic()
			return
		"spell":
			_close_pop()
			if sh != null:
				# The spell found again by its name and class: the list may have changed since it opened.
				var j: int = sh._spell_again(int(e.spell), {"name": str(e.name), "source": str(e.get("spell_src", ""))})
				if j >= 0:
					sh.rail_cast(j)  # the cast marks the bonus action (sheet._cast)
			return
		"item_on":
			_item_switch(e, "bonus")
			return
		"item_ready":
			_item_ready(str(e.item))
			return
		"hands":
			lay_hands()
			return
		"sense":
			channel(Oath.SENSE)
			return
		"dread":
			dread()
			return
		"shape":
			_close_pop()
			_wild_shape(str(e.get("turn", "bonus")))  # 2014, not a Moon druid: the Action
			return
		"offhand":
			_offhand_list(e)
			return
		"item_atk":
			_close_pop()
			if sh != null:
				sh.rail_attack(e.attack, str(e.name))
			return
		"quicken":
			# Quickened Spell (#15): your action spells, a tap casts one as the bonus action (ui/sheet.gd _cast
			# quick); under 2 points it says so.
			if not e.ok:
				_bonus_toast(str(e.name), "%s. A long rest brings them back." % str(e.note))
				return
			_spell_list("quick")
			return
		"pool", "potion", "give":
			if e.get("lasting", false):  # a potion that lasts (core/item_play.gd): no target, no roll
				_drink_lasting(e)
				return
			if (str(e.kind) != "potion" and Bonus.left_of(ch, str(e.uses.get("key", ""))) <= 0) or (str(e.kind) == "potion" and not e.ok):
				no_left.call()
				return
			_bsel = {"n": mini(2, Bonus.pool_most(ch, e)) if str(e.kind) == "pool" else 1, "to": "" if not e.get("only_ally", false) else "?"}  # to: _tg_key
			_bonus_step(e)
			return
	if str(e.kind) in ["innate", "form"] and Effects.is_on(ch, str(e.name)):
		_bonus_toast(str(e.name), "It's on already.")
		return
	var key := str(e.get("uses", {}).get("key", ""))
	var pays := Bonus.pays(e, b)
	if (not e.ok and str(e.kind) != "rage") or (e.has("paid") and pays and key != "" and Bonus.left_of(ch, key) <= 0):
		no_left.call()
		return
	var said := ""
	var undo := {"what": str(e.name), "key": key, "n": 1 if key != "" and pays and Bonus.left_of(ch, key) > 0 else 0}
	if str(e.name) == "Step of the Wind" and net.my_turn().get("bonus_undo") is Dictionary and load("res://core/class_play.gd").fleet(ch, net.my_turn()):
		undo["before"] = net.my_turn().bonus_undo  # Fleet Step: the bonus action before it is given back with it
	if str(e.kind) in ["heal", "temp", "form"] and str(e.get("turn", "bonus")) == "action":  # Tireless, 2014's Wholeness of Body and Holy Nimbus
		if _blocked("action"):
			return
		undo["turn"] = "action"  # its undo is the Action's "Not used after all" (_bonus_undo)
	match str(e.kind):
		"rage":
			var r := ""
			if b == "Keep raging":
				# 2024: the bonus action extends it to the end of your next turn (core/effects.gd rage_kept).
				undo.rage_kept = str(Play._state(ch).get("rageKept", ""))
				Effects.rage_kept(ch, "bonus", true)
				said = "Still raging, until the end of your next turn."
				_bonus_mark("bonus", "Keep raging")
			else:
				# 2024's Mindless Rage ends Charmed and Frightened: back with "Not used after all", rounds and all.
				var mind: Array = Play.mind_conds(ch) if Effects.has_feature(ch, "Mindless Rage") and Edition.is_2024(ch) else []
				for x in mind:
					for c in net.my_entry().get("conds", []):
						if str(c.n) == str(x.n) and int(c.get("left", -1)) > 0:
							x.merge({"left": int(c.left), "round": int(net.fight.get("round", 0)), "fight": str(net.fight.get("id", ""))})
				undo.mind = mind
				r = Effects.set_on(ch, "Rage", true)
			if r.begins_with("No "):
				_bonus_toast("Rage", r)
				return
			if b != "Keep raging":
				said = ("Raging." if Effects.heavy_armor(ch) != "" else "Raging: +%d melee damage, resistance to bludgeoning, piercing and slashing." % Effects.rage_bonus(ch)) + ((" " + r) if r != "" else "")
				undo.rage = true
				_bonus_mark("bonus", "Rage")
				# 2024's Instinctive Pounce (Barbarian 7): "you can move up to half your Speed", opportunity attacks and all.
				var tu: Dictionary = net.my_turn()
				var leap: int = load("res://core/cunning.gd").half(ch) if not tu.is_empty() and Edition.is_2024(ch) and Effects.has_feature(ch, "Instinctive Pounce") else 0
				if leap > 0:
					undo.feet = ["free_at", "free_ft", "free_more"].map(func(k): return int(tu.get(k, 0)))
					tu["free_more"] = int(tu.get("free_more", 0)) + leap
					net.turn_changed.emit()
					said += " Instinctive Pounce: %d ft more to move now." % leap
		"innate", "form":
			var pts := Effects.points_for(ch, str(e.name)) if int(undo.n) == 0 else {}  # (no use left: sorcery points)
			var r := Effects.set_on(ch, str(e.name), true, str(net.fight.get("id", "")) if net.in_fight() else "", int(net.fight.get("round", 0)) if net.in_fight() else -1)
			if r.begins_with("No "):
				_bonus_toast(str(e.name), r)
				return
			if not pts.is_empty():
				undo.key = str(pts.key)
				undo.n = int(Effects.POINTS[str(e.name)])
			said = ("For a minute your Sorcerer spells have +1 to their save DC and advantage on their attack rolls." if str(e.kind) == "innate" else str(e.line) + ".") + ((" " + r) if r != "" else "")
			undo.fx = str(e.name)
			if Effects.TOGGLES[str(e.name)].has("points"):
				undo.n = int(Effects.TOGGLES[str(e.name)].points)
			_bonus_mark(str(e.get("turn", "bonus")), str(e.name))
		"heal":
			Bonus.spend(ch, e)
			var r: Array = await _heal_roll(str(e.roll), str(e.name))
			var g: Dictionary = HealTo.give(net, ch, {"kind": "me", "name": "You"}, maxi(int(e.get("least", 0)), int(r[1])), str(e.name), str(r[0]))
			undo.healed = int(g.get("healed", 0))
			undo.saves = g.get("saves", [])
			undo.log = str(g.get("id", ""))
			said = "%s · %s" % [str(r[0]), str(g.line)]
			_bonus_mark(str(e.get("turn", "bonus")), str(e.name))
			# 2024's Tactical Shift (Fighter 5): "you can move up to half your Speed without provoking Opportunity Attacks".
			var half: int = load("res://core/cunning.gd").half(ch) if str(e.name) == "Second Wind" and Edition.is_2024(ch) and Effects.has_feature(ch, "Tactical Shift") else 0
			if half > 0 and sh != null and net.is_my_turn():
				undo.feet = ["free_at", "free_ft", "free_more"].map(func(k): return int(net.my_turn().get(k, 0)))
				sh._free_feet(half)
				said += " · Tactical Shift: %d ft more to move now, with no opportunity attacks" % half
		"aim":  # Steady Aim (core/class_play.gd): on the turn, for the next attack (ui/sheet.gd _hit_roll) and move_left
			var no := ClassPlay.aim_no(net.my_turn())
			if no != "":
				_bonus_toast(str(e.name), no)
				return
			if not net.my_turn().is_empty():
				net.my_turn()["aim"] = "on"
			else:
				Play.set_next_roll(ch, "adv")
			undo.aim = true
			said = "Advantage on your next attack this turn. You can't move until your turn ends."
			_bonus_mark("bonus", str(e.name))
		"temp":
			var was := int(U.num(Play._state(ch).get("tempHp")))
			Bonus.spend(ch, e)
			var r: Array = await _heal_roll(str(e.temp), "%s: temporary HP" % str(e.name))
			var got := maxi(1, int(r[1]))
			if Play.give_temp(ch, got):
				undo.temp = [was, got]
				said = "%s temporary HP." % str(r[0])
			else:
				said = "%s: you keep the %d temporary HP you have." % [str(r[0]), was]
			_bonus_mark(str(e.get("turn", "bonus")), str(e.name))
		"veil":  # Nature's Veil: this turn's end and the next one's, in a fight
			Bonus.spend(ch, e)
			Play.set_condition(ch, "Invisible", true)
			undo.cond = "Invisible"
			_bonus_mark("bonus", str(e.name))
			if net.in_fight() and not net.my_entry().is_empty():
				net.fight_op({"op": "cond", "id": str(net.my_entry().id), "n": "Invisible", "on": true, "left": 2})
			said = "Invisible until the end of your next turn." + ("" if net.in_fight() else " Outside a fight, take it off yourself (Status).")
		"move":
			if b == "Hide" and sh != null:
				# Hide is a Stealth check: the sheet rolls it, marks the bonus action and says what came of it (core/hide.gd).
				_close_pop()
				if await sh.hide_go(["bonus", str(e.name)]):
					tu_set_by("%s: %s" % [str(e.name), b])
					undo.hide = true
					_bonus_undo_keep(undo)
					_bonus_saved()
				return
			if pays:
				Bonus.spend(ch, e)
			var does := b.split(" + ")  # a 2024 monk's point buys two at once
			if "Dash" in does:
				undo.dash = true
				net.turn_use("bonus", "Dash")
				if does.size() > 1 and not net.my_turn().is_empty():
					net.my_turn().did.append("Bonus: %s: %s" % [str(e.name), " + ".join(Array(does).filter(func(x): return x != "Dash"))])
				tu_set_by("%s: %s" % [str(e.name), b])
			else:
				_bonus_mark("bonus", "%s: %s" % [str(e.name), b])
			said = " ".join(Array(does).map(func(x): return {"Dash": "Your movement this turn doubles.", "Disengage": "No opportunity attacks against you this turn.",
				"Hide": "Your Stealth check is the DM's to compare.", "Dodge": "Attacks against you have disadvantage until your next turn."}.get(x, "")))
			if pays and str(e.name) == "Step of the Wind" and e.has("paid"):
				said += " Your jumps go twice as far this turn."
				if str(e.get("note", "")) != "":
					said += " A willing creature within 5 ft (Large or smaller) moves with you."
			if pays and str(e.get("temp", "")) != "":
				# Heightened Focus: two Martial Arts dice of temporary HP; they don't add up, the higher stays.
				var was := int(U.num(Play._state(ch).get("tempHp")))
				var r: Array = await _heal_roll(str(e.temp), "%s: temporary HP" % str(e.name))
				if Play.give_temp(ch, int(r[1])):
					undo.temp = [was, int(r[1])]
					said = "%s temporary HP. %s" % [str(r[0]), said]
				else:
					said = "%s: you keep the %d temporary HP you have. %s" % [str(r[0]), was, said]
		_:
			Bonus.spend(ch, e)
			_bonus_mark("bonus", str(e.name))
			var u: Dictionary = e.get("uses", {})
			said = ("Used: %d of %d left." % [Bonus.left_of(ch, str(u.key)), int(u.max)]) if not u.is_empty() else "Marked as your bonus action."
	_close_pop()
	_bonus_undo_keep(undo)
	_bonus_saved()
	_bonus_toast(str(e.name), said)

# ---------- Status and Gear in a fight (the UI audit #9) ----------
# The user's pick B, 2026-12-20 (mockups/shots/app/ui-audit-09-free-actions.jpg): Status's switches and
# Gear's Drink started for free what the strip charges for. In a fight they go through the turn's own
# row now, as the strip's Bonus ›, Use an object and potion chips do: the bonus action or the action
# marked, and the turn lock says no when it isn't your turn. True when the turn took it (or said no);
# false to do it on the sheet, free: no fight, not in it, ending one, or a switch that takes no action.
#   what: "rage", "innate" (Innate Sorcery), "form" (id: Large Form, Draconic Flight, Dragon Wings), "item" (id, on: what the tap does), "shape", "leave" (the shape), "potion" (id),
#   "use" (id: Gear's Use one; false after the turn is marked too, for the sheet to spend it)
func through_turn(what: String, id := "", on := true) -> bool:
	if net == null or ch.is_empty() or not net.in_fight() or net.my_entry().is_empty():
		return false
	match what:
		"rage", "innate", "form":
			if not on:
				return false  # ending it: no action
			for e in _bonus_opts():
				if str(e.kind) == what and (what != "form" or str(e.name) == id):
					if _blocked(str(e.turn)):  # (2014's Holy Nimbus: the action)
						return true
					_bonus_do(e, "Rage" if what == "rage" else "Start")
					return true
		"item":
			for w in ItemPlay.switches(ch):
				if str(w.id) != id or bool(w.on) == on:
					continue
				var cost := str((w.e as Dictionary).get("on" if on else "off", ""))
				if cost == "bonus":
					for e in _bonus_opts():
						if str(e.kind) == "item_on" and str(e.get("item", "")) == id:
							_item_switch(e, "bonus")  # the turn lock first
							return true
				elif cost == "action":
					var verbs: Array = (w.e as Dictionary).get("verbs", ["Switch on", "Switch off"])
					_item_switch({"name": str(w.name), "item": id, "on": on, "btns": [str(verbs[0] if on else verbs[1])]}, "action")
					return true
		"shape":
			var turn := "action" if Bonus.rules(ch) == "2014" and not Play.moon_druid(ch) else "bonus"
			# In a shape the card leaves it too, a bonus action (Duet's SRD gaps #27: a 2014 druid's used
			# Action stopped that): it opens while either is free, and each choice asks for its own.
			if (Play.shape(ch).is_empty() or net.act_block("bonus") != "") and _blocked(turn):
				return true
			_wild_shape(turn)
			return true
		"leave":
			if _blocked("bonus"):
				return true
			var nm := str(Play.shape(ch).get("name", ""))
			Play.leave_shape(ch)
			_shape_left(nm)
			return true
		"potion":
			for e in _bonus_opts():
				if str(e.kind) == "potion" and str(e.get("item", "")) == id:
					if not _blocked(str(e.turn)):
						if str(e.turn) == "action":
							e["from_action"] = true
						_bonus_do(e, "Drink")
					return true
		"use":
			return _gear_used(id)
	return false

# Gear's Use one (or Use 1) in a fight, by the item's own words (core/gear_use.gd turn_of; the user's
# test, 2026-12-20: Rations used from Gear left nothing in the combat history and the turn as it was).
# Caltrops, holy water, a healer's kit: the turn's own Use an object row. A scroll, a potion, Basic
# Poison, a wand: the action (Use an object; 2024 Utilize, or a Magic action for a magic item), the bonus
# action or the reaction, the turn lock first. Anything else (a ration, a torch) is the free object
# interaction: no action, but on your turn only, and one a turn (SRD 5.1 "interact with one object ...
# for free"; SRD 5.2 "If you want to interact with a second object, you need to take the Utilize
# action"): a second takes the action. Each goes in the combat history, for the DM. True when the turn
# did it all or said no; false for the sheet to spend it (the turn marked, the line written).
func _gear_used(id: String) -> bool:
	var it = Play.item(ch, id)
	if not (it is Dictionary):
		return false
	var cost := GearUse.turn_of(ch, it, str(net.house_rule("potion")))
	if cost == "ammo":
		return false  # part of the attack: free, and no line for each arrow
	if cost == "hit":
		return false  # part of the attack that hit (2014's Staff of Power), on an opportunity attack too
	if cost == "gear":
		for e in GearUse.options(ch):
			if str(e.id) == id:
				var k := str(e.gear.kind)
				if not _blocked("attack" if k == "throw" else ("bonus" if k == "drink" and Bonus.rules(ch) == "2024" else "action")):
					_gear_do(e)
				return true
		return false
	var y24 := Bonus.rules(ch) == "2024"
	var nm := str(it.get("name", ""))
	var magic: bool = it.get("magic", false) == true
	var act := ("Magic action" if magic else "Utilize") if y24 else "Use an object"
	var said := ""
	if cost == "":
		if _blocked("turn"):
			return true
		var tu: Dictionary = net.my_turn()
		if str(tu.get("obj", "")) == "":
			tu["obj"] = nm
			_gear_log({"name": nm}, "", "no action: one object a turn is free")
			return false
		cost = "action"
		said = "a second object this turn: it takes the action (%s)" % act
	elif cost == "bonus" and GearUse.is_potion(it) and net.my_turn().get("bonus", false) and net.house_rule("potion") != "srd":
		cost = "action"  # as the potion step does (_bonus_opts): another potion takes the Action
	if cost == "reaction":
		if _blocked("reaction"):
			return true
		if net.reaction_spent():
			net.say("turn", "Your reaction is used.", 3.0)
			return true
	elif _blocked(cost):
		return true
	var what: String = {"action": act + ": ", "bonus": "Bonus: "}.get(cost, "") + nm
	net.turn_use(cost, what)
	if cost == "bonus":
		tu_set_by(nm)
	if cost != "reaction" and not (it.get("charges") is Dictionary):
		_bonus_undo_keep({"what": what, "item": id, "turn": "action" if cost == "action" else "", "thing": nm})  # "Not used after all" gives it back
	if said == "":
		said = {"action": "it takes the action (%s)" % act, "bonus": "it takes the bonus action", "reaction": "it takes the reaction"}.get(cost, "")
	_gear_log({"name": nm}, "", said)
	return false

# An item switched on or off (core/item_play.gd) with the bonus action, or the Action ("Use an
# object": 2014 an action, 2024 a Magic action). e: {name, item, on, btns}.
# A switch item not ready (core/item_play.gd switch_waits): attune to it and take it in hand here, in
# the strip's own window (the sheet's item card can be folded away or under the map).
func _item_ready(id: String) -> void:
	var it = Play.item(ch, id)
	if not (it is Dictionary):
		return
	var att: bool = bool(it.get("requiresAttunement", false)) and not bool(it.get("attuned", false))
	# A switch worn or carried (a Gem of Seeing): attuning is enough, no hands needed.
	var fam := ItemPlay.switch_fam(str(it.get("name", "")))
	var carried: bool = fam != "" and bool(ItemPlay.switch_entry(fam, ItemPlay.year_of(ch)).get("carried", false))
	var hand: bool = not bool(it.get("equipped", false)) and not carried
	if att and not bool(it.get("equipped", false)) and Play.wear_attunes(ch, it):  # the table's rule: worn is attuned
		att = false
		hand = true
	var what := "Attune and equip" if att and hand else ("Attune" if att else "Equip")
	var line := "Attuning to a magic item takes a short rest with it; the DM may let it count now." if att else ("Put it on to use it." if ItemSpells.unworn(it) else "Take it in hand to use it.")
	var not_me: String = load("res://core/attune.gd").why_not(ch, it) if att else ""
	if not_me != "":
		what += " all the same"
	_popup(str(it.get("name", "")), ([K.L(not_me, t.fb, 13, t.accent, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})] if not_me != "" else []) + [K.L(line, t.fb, 13, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})], [[what, func():
		_close_pop()
		if att and not Play.set_attuned(ch, id, true):
			_bonus_toast(str(it.get("name", "")), "You're attuned to another one of these: one copy at a time." if Play.copy_attuned(ch, id) else "Three items are attuned already: end one's attunement on the Gear tab first.")
			return
		var sh = _sheet()
		if hand and Don.kind(it) != "" and sh != null and sh._don_asks():  # an Animated Shield in a fight: with your action, as any shield
			if att:
				sh._changed()
			sh._don(id, true)
			return
		if hand:
			Play.set_equipped(ch, id, true)
		if sh != null:
			sh._changed()
		net.turn_changed.emit()
		_bonus_toast(str(it.get("name", "")), "Ready: it's in your Bonus list or Use an object now.")], ["Not now", _close_pop]])

func _item_switch(e: Dictionary, kind: String) -> void:
	if _blocked(kind):
		return
	var sh = _sheet()
	_close_pop()
	if sh == null:
		return
	sh.item_switch(str(e.item), bool(e.on))
	if bool(e.on) and not ItemPlay.is_on(ch, str(e.item)):
		return  # (no charges, no time left: said there)
	var what := "%s: %s" % [str(e.btns[0]), str(e.name)]
	if kind == "bonus":
		_bonus_mark("bonus", what)
	else:
		what = ("Magic action: " if Bonus.rules(ch) == "2024" else "Use an object: ") + what
		net.turn_use("action", what)
	_bonus_undo_keep({"what": what, "switch": str(e.item), "was": not bool(e.on), "turn": "action" if kind == "action" else ""})
	_bonus_saved()

# A potion that lasts (core/item_play.gd), drunk with the bonus action (2024, or the table's rule) or
# the Action (2014): the sheet drinks it (Resistance asks the type), then the turn is marked.
func _drink_lasting(e: Dictionary) -> bool:
	var act := str(e.get("turn", "bonus")) == "action"
	if _blocked("action" if act else "bonus"):
		return false
	var sh = _sheet()
	_close_pop()
	if sh == null or not e.ok:
		return false
	if not await sh.drink_item(str(e.item)):
		return false
	var nm := str(e.name).split(" ×")[0]
	var key := ""
	for r in ItemPlay.records(ch):
		if str(r.kind) == "potion" and str(r.fam) == ItemPlay.potion_fam(nm):
			key = str(r.key)
	var what := "Drink: " + nm
	if act:
		net.turn_use("action", what)
	else:
		_bonus_mark("bonus", what)
	if sh.drunk.is_empty():  # an oil that's on its weapon for good: nothing to take back
		_bonus_saved()
		return true
	_bonus_undo_keep({"what": what, "item": str(e.item), "drank": key, "cured": sh.drunk, "turn": "action" if act else ""})
	_bonus_saved()
	return true

# The off-hand attack: which light weapon (core/bonus.gd), then the sheet's own attack roll, target
# and all (ui/sheet.gd rail_attack), marked as the bonus action, not an attack of the Action.
func _offhand_list(e: Dictionary) -> void:
	var sh = _sheet()
	var flow := K.flow()
	for a in e.get("weapons", []):
		var x: Dictionary = a.duplicate()
		x.name = str(a.name) + " (off-hand)"
		x.damage = str(a.offhand)
		if a.has("offhandNo"):
			x["offNo"] = str(a.offhandNo)  # its roll says so too (ui/sheet.gd _hands_no)
		x.erase("thrownDamage")  # the main hand's line, with its ability modifier
		if a.has("offhandThrown"):
			x["thrownDamage"] = str(a.offhandThrown)
		# With Nick it's part of the Attack action (rail_attack marks it as that, not the bonus action).
		var nick: bool = (e.get("nick", []) as Array).any(func(y): return str(y.name) == str(a.name))
		var go := func():
			_close_pop()
			if sh != null:
				if nick:
					sh.rail_attack(x, "", false, "Nick")
				else:
					sh.rail_attack(x, "Off-hand attack")
		flow.add_child(_chip("%s%s · %s · %s" % ["Nick: " if nick else "", str(a.name), ("+%d" if int(a.toHit) >= 0 else "%d") % int(a.toHit), str(a.offhand).get_slice(" ", 0)], go, true, 14))
	var body: Array = [K.L(str(e.line), t.fb, 13, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}), flow]
	if str(e.get("note", "")) != "":
		body.insert(1, K.L(str(e.note), t.fb, 12, t.accent, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	_popup("Off-hand attack", body, [["Back", _bonus_list]], false, "bonus action", true)

# "Use an object ›" (core/gear_use.gd; the user's pick A, mockups/shots/app/use-object-options.jpg):
# the pack's gear that does something in a fight, a row each with what the free rules say it does.
# "Something else" only marks the action, as the plain chip did.
func _gear_list() -> void:
	var opts := GearUse.options(ch)
	var body := []
	var magic := _magic_rows()
	if opts.is_empty() and magic.is_empty():
		body.append(K.L("Nothing in your pack does something in a fight by itself (caltrops, ball bearings, acid, alchemist's fire, holy water, oil, a net, a hunting trap, a healer's kit, antitoxin).", t.fb, 13, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	# One list, scrolled when long: the magic items first (the user's pick C, 2026-12-13: what you
	# switch on or cast with your action), then the pack's gear.
	var list := K.VB(6)
	if magic.size():
		list.add_child(K.L("MAGIC ITEMS", t.fb, 11, t.text2))
		for m in magic:
			list.add_child(m)
		if opts.size():
			list.add_child(K.L("IN YOUR PACK", t.fb, 11, t.text2))
	for e in opts:
		var words := K.VB(2, [K.L("%s%s" % [str(e.gear.name), (" ×%d" % int(e.qty)) if int(e.qty) > 1 else ""], t.fb, 16, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"clip": true}),
			K.L(str(e.text), t.fb, 13, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})])
		words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var go: Control = _chip(str(e.gear.btn), _gear_do.bind(e), true, 14)
		go.name = "Gear_" + str(e.gear.name).replace(" ", "").replace("'", "")
		list.add_child(K.P({"fill": Color(t.accent, 0.05), "radius": 10, "border": Color(t.accent, 0.25), "bw": 1.0}, K.HB(8, [words, K.center_v(go)]), [10, 6, 8, 6]))
	var n := opts.size() + magic.size()
	if n > 3:
		var sc := ScrollContainer.new()
		sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		sc.custom_minimum_size.y = minf(get_viewport_rect().size.y * 0.55, (n * 90 + 40) * K.S)
		list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sc.add_child(list)
		body.append(sc)
	elif n:
		body.append(list)
	_popup("Use an object", body, [["Something else", func():
		net.turn_use("action", "Use an object")
		_close_pop()], ["Back", _action_list]], false, "your action", true)

# One piece of gear used: laid down, thrown (2014 the sheet's attack roll; 2024 the creature's DEX
# save on the DM's card, ui/hit_card.gd), a kit's use or a drink; the history tells the DM.
func _gear_do(e: Dictionary) -> void:
	var g: Dictionary = e.gear
	var ed := Bonus.rules(ch)
	var said := str(e.text)
	_close_pop()
	match str(g.kind):
		"area":
			net.turn_use("action", "Use an object: " + str(g.name))
			_gear_log(g, "", said)
			_bonus_toast(str(g.name), said)
		"kit":
			# Who (as Stabilize asks), then one of its ten uses: Stable, no check (both years: "expend one
			# of its uses to stabilize ... without needing to make a ... (Medicine) check").
			_stable_pick("Healer's Kit: who?", "They become Stable, no roll: one use of the kit, with your action, beside them.", _kit_use.bind(str(e.id)), 5, false)
		"drink":
			# In play for its hour (core/item_play.gd), as a potion that lasts. 2024's Antitoxin is a bonus action.
			if await _drink_lasting({"name": str(e.name), "item": str(e.id), "ok": true, "turn": "bonus" if ed == "2024" else "action"}):
				_gear_log(g, "", said)
		"throw":
			var sh = _sheet()
			# 2014: "As an action" (a flask), one attack whatever Extra Attack gives (a Net): the whole action.
			# 2024: "When you take the Attack action, you can replace one of your attacks".
			if sh == null or _blocked("attack" if ed == "2024" else "action") or not Bonus.take_item(ch, str(e.id)):
				return
			var tu: Dictionary = net.my_turn()
			var rd: bool = not net.lock_off and net.readied()  # off your turn, with your reaction (core/table_net.gd turn_use)
			var had: int = int(tu.get("attacks", 0)) + net.other_acts(tu)
			var a := GearUse.attack_of(ch, e)
			var none := false  # tapped away (the target, the roll's pad): not thrown, nothing used
			if ed != "2024" and str(g.dmg) != "":
				await sh.rail_attack(a, "", false, "Throw")  # the sheet's attack: target, roll, damage to the DM
			else:
				var at: String = await sh._aim_first(str(g.name), int(g.ft) if ed == "2024" else TargetPick.attack_reach(a), int(g.ft))
				none = at == "-" or (rd and sh._ready_gone(str(g.name)))
				if not none:
					var dmg := str(g.get("dmg24", g.dmg)) if ed == "2024" else ""
					if ed != "2024":  # oil, a net, Alchemist's Fire: the attack roll; what a hit does is in the history
						# The attack counted only once rolled (the sweep, 2026-12-17: a closed pad kept the
						# flask thrown and the attack used).
						var r: Array = await sh._hit_roll(int(a.toHit), str(g.name), a)
						none = r.is_empty()
						if not none:
							Effects.rage_kept(ch, "attack", true)
							sh._turn_used("whole", a)
							sh._toast(str(g.name) + at, r[3] + [[r[0], sh.hit_col()]], [[str(r[1]), t.accent]])
							# The DM's device compares it with the AC and puts on what it does, and writes its line.
							if not sh._to_dm():
								_gear_log(g, at, "Attack %d. %s" % [int(r[1]), said])
							elif int(r[2]) == 1:
								sh._nat1_said(str(g.name), r)
							else:
								sh._send_attack(str(g.name), int(r[1]), int(r[2]) == 20, 0, "", false, {"rolls": sh._hit_rolls(r)}.merged(GearUse.on_hit(str(g.key), false)))
					elif dmg != "":
						net.swung({"name": str(g.name)})
						net.turn_use("attack", str(g.name))
						var dm: Array = await sh._damage_roll({"name": str(g.name), "damage": dmg}, false)
						sh._send_attack(str(g.name), null, false, int(dm[1]), dmg.get_slice(" ", 1), true, {"save_ab": "dex", "dc": int(e.dc), "half": false}.merged(GearUse.on_hit(str(g.key), true)))
						sh._toast(str(g.name) + at, [["DEX save, DC %d, or %s" % [int(e.dc), dm[0]], sh.dmg_col()]], [[str(dm[1]), sh.dmg_col()]])
					else:
						net.swung({"name": str(g.name)})
						net.turn_use("attack", str(g.name))
						if sh._to_dm():
							sh._send_attack(str(g.name), null, false, 0, "", true, {"save_ab": "dex", "dc": int(e.dc), "half": false}.merged(GearUse.on_hit(str(g.key), true)))
						else:
							_gear_log(g, at, said)
						_bonus_toast(str(g.name) + at, said)
			if none or (not tu.is_empty() and int(tu.get("attacks", 0)) + net.other_acts(tu) == had):
				Play.item(ch, str(e.id))["quantity"] = int(Play.item(ch, str(e.id)).get("quantity", 0)) + 1  # not thrown after all
			elif not rd:
				_bonus_undo_keep({"item": str(e.id), "turn": "action"})  # "Not used after all" gives it back
			_bonus_saved()

# A Healer's Kit used on someone down (who): one of its uses, ten for a kit that came without a count.
func _kit_use(who: Dictionary, id: String) -> void:
	var it = Play.item(ch, id)
	if _blocked("action") or not (it is Dictionary):
		return
	_close_pop()
	var left := Play.kit_spend(it)
	net.turn_use("action", "Use an object: Healer's Kit")
	net.turn["rolls"] = int(net.turn.get("rolls", 0)) + 1  # sent to them: no undo, as the check's
	_bonus_saved()
	net.send_stable(str(who.get("dev", "")), net.char_name(ch), "Healer's Kit")  # their device writes the line
	_bonus_toast("Healer's Kit", "%s is stable: no more death saves. %d use%s left in the kit." % [str(who.get("name", "They")), left, "" if left == 1 else "s"])

# The magic items' rows in "Use an object": items switched on or off with an action (2014) or a
# Magic action (2024) (core/item_play.gd), each with what it does and its button.
func _magic_rows() -> Array:
	var out := []
	# Spells cast from items (the user's pick C, 2026-12-13): the item, then its spell.
	for o in ItemSpells.options(ch):
		var ct := str(o.sp.get("castingTime", "1 action")).to_lower()
		if not (ct.contains("reaction") or ct.contains("minute") or ct.contains("hour") or ct.contains("bonus")):
			out.append(_item_spell_row(o))
	for w in ItemPlay.switches(ch):
		var we: Dictionary = w.e
		if str(we.get("off" if w.on else "on", "")) != "action":
			continue
		var verbs: Array = we.get("verbs", ["Switch on", "Switch off"])
		var e := {"name": str(w.name), "item": str(w.id), "on": not w.on, "btns": [str(verbs[1] if w.on else verbs[0])]}
		var line := ("On (%s)." % str(we.get("state", "on"))) if w.on else str(we.get("text", ""))
		var c = Play.item(ch, str(w.id)).get("charges") if Play.item(ch, str(w.id)) is Dictionary else null
		if int(we.get("charge", 0)) > 0 and c is Dictionary and int(c.get("max", 0)) > 0:
			line += " %d of %d charges left." % [int(c.max) - int(c.get("used", 0)), int(c.max)]
		line = (line + " " + ItemPlay.switch_note(ch, str(w.id), we)).strip_edges()
		var words := K.VB(2, [K.L(str(w.name), t.fb, 16, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"clip": true}),
			K.L(line, t.fb, 13, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})])
		words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var go: Control = _chip(str(e.btns[0]), _item_switch.bind(e, "action"), w.on or ItemPlay.switch_no(ch, str(w.id), we) == "", 14)
		out.append(K.P({"fill": Color(t.accent, 0.05), "radius": 10, "border": Color(t.accent, 0.25), "bw": 1.0}, K.HB(8, [words, K.center_v(go)]), [10, 6, 8, 6]))
	# Not ready yet (a Ring of Invisibility not attuned): said, with Attune or Equip.
	for w in ItemPlay.switch_waits(ch):
		if str((w.e as Dictionary).get("on", "")) != "action":
			continue
		var words := K.VB(2, [K.L(str(w.name), t.fb, 16, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"clip": true}),
			K.L("Not attuned yet: attune to it to use it." if w.why == "attune" else "Not in hand: equip it to use it.", t.fb, 13, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})])
		words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var go: Control = _chip("Attune" if w.why == "attune" else "Equip", _item_ready.bind(str(w.id)), false, 14)
		out.append(K.P({"fill": Color(t.text2, 0.05), "radius": 10, "border": Color(t.text2, 0.25), "bw": 1.0}, K.HB(8, [words, K.center_v(go)]), [10, 6, 8, 6]))
	return out

func _gear_log(g: Dictionary, at: String, said: String) -> void:
	net.log_put({"k": "gear", "who": net.char_name(ch), "name": str(g.name), "to": at.trim_prefix(" → "), "said": said, "at": Time.get_unix_time_from_system()})

# Wild Shape from the turn (kind "action" or "bonus"): the beasts (ui/wild_shape.gd); taking one
# marks the action or bonus action, leaving the shape the bonus action (both years: SRD 5.1 "revert
# ... by using a bonus action on your turn", SRD 5.2 "leave the form early as a Bonus Action"; Duet's
# SRD gaps #27: it cost nothing). The turn lock is asked at the tap (may), each for its own.
func _wild_shape(kind: String) -> void:
	var sh = _sheet()
	var may := func(what: String) -> bool:
		return not _blocked("bonus" if what == "leave" else kind)
	var done := func(r: Dictionary):
		if str(r.get("did", "")) == "leave":
			_shape_left(str(r.get("name", "")))
			return
		if str(r.get("did", "")) == "forms":  # 2024's known forms were picked: only saved
			_bonus_saved()
			return
		if str(r.get("did", "")) == "shape":
			net.turn_use(kind, ("Bonus: " if kind == "bonus" else "") + "Wild Shape: " + str(r.get("name", "")))
			if kind == "bonus":
				tu_set_by("Wild Shape")
		if sh != null:
			sh.outside_hit(0)
		net.turn_changed.emit()
	load("res://ui/wild_shape.gd").open(get_tree(), t, ch, done, may)

# Out of the shape through the turn (the card's Leave, Status's): the bonus action marked, and the
# sheet says it as it does out of a fight.
func _shape_left(nm: String) -> void:
	_bonus_mark("bonus", "Leave the shape")
	var sh = _sheet()
	if sh != null:
		sh._shape_said({"did": "leave", "name": nm})
	net.turn_changed.emit()

func tu_set_by(what: String) -> void:
	var tu: Dictionary = net.my_turn()
	if not tu.is_empty():
		tu["bonus_by"] = what

func _bonus_mark(kind: String, what: String) -> void:
	net.turn_use(kind, ("Bonus: " + what) if kind == "bonus" else what)
	if kind == "bonus":
		tu_set_by(what)
	# A bonus action that brings its own strikes, past the Attack action's (core/table_net.gd
	# act_block): Flurry of Blows' two (or three); Martial Arts' one unarmed strike, and 2014 Frenzy's one melee
	# attack while raging (Duet's SRD gaps, 2026-12-20, #3a and #3e: "Both attacks used").
	var strikes := Bonus.flurry(ch) if what.begins_with("Flurry of Blows") else (1 if what.begins_with("Martial Arts") or (what.begins_with("Frenzy") and Bonus.rules(ch) != "2024" and Effects.is_on(ch, "Rage")) else 0)
	if strikes > 0:
		var tu: Dictionary = net.my_turn()
		if not tu.is_empty():
			tu["flurry"] = strikes
			tu["flurry_at"] = int(tu.get("attacks", 0))  # the strikes after it are its own (main_swings)

func _bonus_saved() -> void:
	net._saved()
	get_tree().call_group("cc_sheets", "outside_hit", 0)
	_kit = {}
	_dirty = true

func _bonus_toast(title: String, text: String) -> void:
	var sh = _sheet()
	if sh != null:
		sh._toast(title, text, "", 5.0)
	else:
		load("res://ui/hit_card.gd").note(get_tree(), ch, "%s: %s" % [title, text])

# A heal target's key for the step's picks (core/heal_to.gd targets): "" for you, else kind:id.
static func _tg_key(tg: Dictionary) -> String:
	return "" if str(tg.get("kind", "me")) == "me" else "%s:%s" % [str(tg.kind), str(tg.get("id", ""))]

# The second step: how many dice (a pool), and who it's for.
func _bonus_step(e: Dictionary) -> void:
	var body := []
	var kind := str(e.kind)
	if kind == "pool":
		var most := Bonus.pool_most(ch, e)
		body.append(K.L("How many d%d? (up to %d at once, %d left)" % [int(e.die), most, Bonus.left_of(ch, str(e.uses.key))], t.fb, 13, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
		var row := K.HB(8)
		for k in range(1, most + 1):
			row.add_child(_pick_chip(str(k), int(_bsel.n) == k, func():
				_bsel.n = k
				_bonus_step(e)))
		body.append(row)
	elif kind == "potion":
		body.append(K.L("Heals %s.%s" % [str(e.roll), (" " + str(e.note) + ".") if str(e.get("note", "")) != "" else ""], t.fb, 13, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	elif kind == "give":
		body.append(K.L(str(e.line) + ".", t.fb, 13, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	body.append(K.L("Who is it for?", t.fb, 13, t.text2))
	var who := K.flow(8)
	# You, the players (greyed past the reach, or away), the creatures in reach: an NPC, a familiar
	# (the user, 2026-12-08).
	var tgs: Array = HealTo.targets(net, ch, int(e.get("reach", 9999)), e.get("only_ally", false))
	var far := false
	var others := 0
	for tg in tgs:
		var tk := str(tg.kind)
		var ft := int(tg.get("ft", -1))
		var label := "You %d/%d" % [int(tg.hp), int(tg.hp_max)] if tk == "me" else str(tg.name) + (" · %d ft" % ft if ft >= 0 else "") + (" (away)" if tg.get("away", false) else "")
		# A wall between: no clear path (a die of Bardic Inspiration only needs to hear you).
		var walled: bool = kind != "give" and tg.get("walled", false) == true
		if walled:
			label += " · behind a wall"
		var key := _tg_key(tg)
		var c := _pick_chip(label, str(_bsel.to) == key, func():
			_bsel.to = key
			_bonus_step(e))
		if tk != "me":
			others += 1
		if tk == "player" and (ft > int(e.get("reach", 9999)) or tg.get("away", false)):
			c.modulate.a = 0.5  # out of reach, or not connected: still yours to pick
			far = far or ft > int(e.get("reach", 9999))
		if walled:
			c.modulate.a = 0.5
		who.add_child(c)
	body.append(who)
	if others == 0:
		body.append(K.L("Nobody else is at the table.", t.fb, 12, t.text2))
	elif far:
		body.append(K.L("Greyed: more than %d ft away on the map." % int(e.get("reach", 0)), t.fb, 12, t.text2))
	var go_word := ""
	match kind:
		"pool":
			go_word = "Roll %dd%d" % [int(_bsel.n), int(e.die)]
		"potion":
			go_word = ("Use it" if e.get("salve", false) else "Drink") if str(_bsel.to) == "" else "Give it"
		"give":
			go_word = "Give it"
	var btns := []
	if str(_bsel.to) != "?":
		btns.append([go_word, _bonus_go.bind(e)])
	btns.append(["Back", _action_list if e.get("from_action", false) else _bonus_list])
	_popup(str(e.name), body, btns, true, "", true)

# A healing roll: the player's own dice when they use real ones (the sheet's roll pad), else the
# app's. [text, total].
func _heal_roll(expr: String, title: String) -> Array:
	var sh = _sheet()
	if sh != null:
		return await sh._roll_text_real(expr, title)
	var r: Dictionary = Play.roll(expr)
	return ["%s = %d" % [str(r.text), int(r.total)], int(r.total)]

func _pick_chip(text: String, on: bool, fn: Callable) -> Control:
	var p := K.P({"fill": Color(BONUS_COL, 0.9) if on else Color(t.bg.fill2, 0.95), "radius": 14,
		"border": BONUS_COL if on else Color(t.text2, 0.5), "bw": 1.0}, K.L(text, t.fb, 14, t.bg.fill2 if on else t.text, HORIZONTAL_ALIGNMENT_CENTER), [12, 5, 12, 5])
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	K.on_tap(p, fn)
	return p

# What a bard's Bardic Inspiration tells the one who gets it ("Bram gives you Bardic Inspiration: …"),
# by the bard's rules year (Duet's SRD gaps, 2026-12-20, #9: a 2024 bard's said 2014's rule). SRD 5.1:
# once within the next 10 minutes, on one ability check, attack roll or saving throw. SRD 5.2: once
# within the next hour, when they fail a D20 Test, rolled and added to the d20.
static func gift_words(ch: Dictionary, die: int) -> String:
	if Bonus.rules(ch) == "2024":
		return "a d%d: within the next hour, when you fail a D20 Test (an ability check, attack roll or saving throw), roll it and add it to the d20" % die
	return "a d%d to add to one ability check, attack roll or saving throw in the next 10 minutes" % die

func _bonus_go(e: Dictionary) -> void:
	var kind := str(e.kind)
	var key := str(_bsel.get("to", ""))
	var tg := {"kind": "me", "name": "You"} if key == "" else {}
	for x in HealTo.targets(net, ch, 999999, e.get("only_ally", false)):
		if key != "" and _tg_key(x) == key:
			tg = x
	if tg.is_empty():
		_bonus_toast(str(e.name), "They've gone from the table: pick again.")
		_bonus_step(e)
		return
	var to_name := "" if str(tg.kind) == "me" else str(tg.name)
	var away: bool = tg.get("away", false) == true
	_close_pop()
	var what := str(e.name).split(" ×")[0]
	var undo := {"what": what, "turn": str(e.get("turn", "bonus")), "ally": to_name}
	if kind == "give":
		var u0 := Bonus.left_of(ch, str(e.uses.get("key", "")))
		if not Bonus.spend(ch, e):
			return
		undo.key = str(e.uses.key)
		undo.n = u0 - Bonus.left_of(ch, str(e.uses.key))
		var gift := gift_words(ch, int(e.die))
		# The die and the bard's year go with it: their device holds it on their sheet until a roll
		# uses it (core/play.gd inspired; Duet's SRD gaps, 2026-12-20, #8). Their phone asleep: it
		# waits for them as a heal does (core/table_net.gd _relay_or_wait), not only said out loud.
		var g := {"from": net.char_name(ch), "to": to_name, "what": what, "n": 0, "text": gift, "die": int(e.die), "rules": Bonus.rules(ch)}
		net.send_heal(str(tg.id), g)
		_bonus_mark("bonus", "%s to %s" % [what, to_name])
		_bonus_undo_keep(undo)
		_bonus_saved()
		_bonus_toast(what, ("Sent to %s: a d%d." if not away else "Sent to %s: a d%d. Their phone is away: it reaches their sheet when they're back.") % [to_name, int(e.die)])
		return
	var expr := str(e.roll) if kind == "potion" else "%dd%d" % [int(_bsel.n), int(e.die)]
	if kind == "potion":
		if not Bonus.take_item(ch, str(e.item)):
			return
		undo.item = str(e.item)
	else:
		var u0 := Bonus.left_of(ch, str(e.uses.get("key", "")))
		Bonus.spend(ch, e, int(_bsel.n))
		undo.key = str(e.uses.key)
		undo.n = u0 - Bonus.left_of(ch, str(e.uses.key))
	var r: Array = await _heal_roll(expr, what)
	# You at once, a player's device, the DM's for a creature, or told out loud (core/heal_to.gd).
	var g: Dictionary = HealTo.give(net, ch, tg, int(r[1]), what, str(r[0]), e.get("cure", []))
	undo.healed = int(g.get("healed", 0))
	undo.saves = g.get("saves", [])
	undo.cured = g.get("cured", [])  # (a salve's Poisoned)
	if str(tg.kind) == "me":
		undo.log = str(g.get("id", ""))
	_bonus_mark(str(e.get("turn", "bonus")), what if to_name == "" else "%s to %s" % [what, to_name])
	_bonus_undo_keep(undo)
	_bonus_saved()
	_bonus_toast(what, "%s · %s" % [str(r[0]), str(g.line)])

# Lay on Hands (core/lay_hands.gd): its window, from the Action list (2014), the Bonus list (2024) or the
# sheet (ui/sheet.gd). On your turn in a fight the action or the bonus action goes with it, the turn lock
# first, and "Not used after all" gives the points back.
func lay_hands() -> void:
	var LH = load("res://core/lay_hands.gd")
	var kind: String = LH.turn(ch)
	var fighting: bool = net != null and net.in_fight() and not net.my_entry().is_empty()
	if fighting and _blocked(kind):
		return
	_close_pop()
	if LH.left(ch) <= 0:
		_bonus_toast("Lay on Hands", "None left: a long rest brings the pool back.")
		return
	var r: Dictionary = await load("res://ui/lay_hands.gd").ask(get_tree(), t, ch)
	if r.get("cancel", false) or not is_inside_tree() or (fighting and _blocked(kind)):
		return
	var g: Dictionary = LH.use(net, ch, r.to, int(r.n), r.cure)
	if g.is_empty():
		_bonus_toast("Lay on Hands", "Not used: the pool or the one you picked has changed. Try again.")
		return
	if fighting:
		_bonus_mark(kind, str(g.what))
		_bonus_undo_keep({"what": str(g.what), "turn": kind, "ally": "" if str(r.to.get("kind", "me")) == "me" else str(r.to.get("name", "")),
			"key": str(g.key), "n": int(g.cost), "healed": int(g.get("healed", 0)), "saves": g.get("saves", []), "cured": g.get("cured", []),
			"spent_id": str(g.get("id", "")), "log": str(g.get("id", "")) if str(r.to.get("kind", "me")) == "me" else ""})
	_bonus_saved()
	_bonus_toast("Lay on Hands", "%s · %d left" % [str(g.line), LH.left(ch)])

# Channel Divinity (core/channel.gd): its window, from the Action list or the sheet (ui/sheet.gd), as Lay on
# Hands' is. The use is spent once the window's answer goes, and its dice have landed.
# first: what it opens at (a counter's button, the Bonus list's Divine Sense); 2014's Divine Sense, no use of
# Channel Divinity, has the window to itself.
func channel(first := "") -> void:
	var fighting: bool = net != null and net.in_fight() and not net.my_entry().is_empty()
	var opts: Array = load("res://ui/channel.gd").offers(ch, first)
	if opts.is_empty():
		return
	if fighting and not opts.any(func(o): return net.act_block(Channel.turn_of(ch, o)) == ""):
		_blocked(Channel.turn_of(ch, opts[0]))
		return
	_close_pop()
	if opts.all(func(o): return Channel.left_of(ch, o) <= 0):
		if opts == [Oath.SENSE] and Bonus.rules(ch) != "2024":
			_bonus_toast(Oath.SENSE, "None left: a long rest brings them back.")
		else:
			_bonus_toast("Channel Divinity", "None left: a short rest brings %s back." % ("it" if Bonus.rules(ch) == "2014" else "one use"))
		return
	var r: Dictionary = await load("res://ui/channel.gd").ask_at(get_tree(), t, ch, first)
	if r.get("cancel", false) or not is_inside_tree():
		return
	var kind := Channel.turn_of(ch, str(r.do))
	if fighting and _blocked(kind):
		return
	var at_table: bool = net != null and str(net.role) != ""
	var who := str(U.dg(ch, "identity").get("name", ""))
	var rolled := []
	var undo := {"turn": kind, "n": 1, "ally": ""}
	match str(r.do):
		Channel.TURN:
			if Channel.sear(ch) != "":
				rolled = await _heal_roll(Channel.sear(ch), "Sear Undead")
				if rolled.is_empty():
					return  # tapped away from the dice: nothing spent
		Channel.SPARK:
			rolled = HealTo.highest(Channel.spark(ch)) if str(r["as"]) == "heal" and Channel.supreme(ch) else await _heal_roll(Channel.spark(ch), Channel.SPARK)
			if rolled.is_empty():
				return
	undo.key = Channel.spend(ch, str(r.do))
	if str(undo.key) == "":
		_bonus_toast(str(r.do), "Not used: none left.")
		return
	var what := str(r.do)
	var line := ""
	var asked := false  # a foe was sent a save
	match what:
		Channel.TURN:
			var dice: Array = [load("res://ui/combat_log.gd").roll("Sear Undead", str(rolled[0]))] if rolled.size() else []
			if at_table and net.dm_here():
				net.send_attack(Channel.turn_message(ch, who, r.ids, r.out, int(rolled[1]) if rolled.size() else 0, dice))
				if fighting and Bonus.rules(ch) == "2024":
					Play._state(ch)["turning"] = str(net.fight.get("id", ""))  # over if you're Incapacitated (core/table_net.gd _turning_watch)
				line = "The DM's screen rolls each one's WIS save (DC %d)." % Channel.dc(ch)
				undo.ally = "The DM"
				asked = not (r.ids as Array).is_empty()
			else:
				line = "Each undead within 30 ft: a WIS save, DC %d." % Channel.dc(ch)
			if rolled.size():
				line = "Sear Undead: %s radiant to each that fails. %s" % [str(rolled[0]), line]
		Channel.SPARK:
			var to: Dictionary = r.to
			var n := maxi(0, int(rolled[1]))
			if str(to.kind) != "other":
				what += " on " + str(to.name) if str(r["as"]) != "heal" else " to " + str(to.name)
			if str(r["as"]) == "heal":
				var g: Dictionary = HealTo.give(net, ch, to, n, Channel.SPARK, str(rolled[0]))
				if at_table and str(g.get("id", "")) != "":
					net.heal_spent_keep(str(g.id), what, {"pool": str(undo.key), "n": 1}, "action")
					undo.spent_id = str(g.id)
				undo.ally = str(to.name)
				line = "%s · %s" % [str(rolled[0]), str(g.line)]
			else:
				line = "%s %s · a CON save, DC %d, for half" % [str(rolled[0]), str(r["as"]), Channel.dc(ch)]
				if at_table and str(to.kind) == "token" and net.dm_here():
					net.send_attack(Channel.spark_message(ch, who, to, n, str(r["as"]), [load("res://ui/combat_log.gd").roll("damage", str(rolled[0]))]))
					undo.ally = "The DM"
					asked = true
		Channel.LIFE:
			var said := []
			for x in r.give:
				var tg: Dictionary = (x[0] as Dictionary).merged({"to_half": true})
				var g: Dictionary = HealTo.give(net, ch, tg, int(x[1]), Channel.LIFE)
				if str(tg.kind) == "me":
					undo.healed = int(g.get("healed", 0))
					undo.saves = g.get("saves", [])
					undo.log = str(g.get("id", ""))
				else:
					undo.ally = str(tg.name) if undo.ally == "" else "Everyone else"
				if (r.give as Array).size() == 1 and at_table and str(g.get("id", "")) != "":
					net.heal_spent_keep(str(g.id), what, {"pool": str(undo.key), "n": 1}, "action")
					undo.spent_id = str(g.id)
				said.append("%s +%d" % [str(tg.name), int(x[1])])
			line = ", ".join(said) + " HP"
		Oath.SACRED:
			undo.drank = Oath.light(ch, str(r.id), str(net.fight.get("id", "")) if fighting else "", int(net.fight.get("round", 0)) if fighting else 0)
			line = "Your %s: %s on its attack rolls, for %s" % [str(r.name), U.signed(Oath.cha(ch)), "10 minutes" if kind == "attack" else "1 minute"]
			if at_table and load("res://core/walls.gd").place(net.host_rec()) != "day":
				line += ". It gives light too: the map's Light button"
		Oath.UNHOLY:
			line = "Each fiend and undead within 30 ft: a WIS save, DC %d" % Oath.dc(ch)
			if at_table and net.dm_here():
				net.send_attack(Channel.unholy_message(ch, who, r.ids, r.out))
				line = "The DM's screen rolls each one's WIS save (DC %d)" % Oath.dc(ch)
				undo.ally = "The DM"
		Oath.ABJURE:
			line = "Up to %d you can see within 60 ft: a WIS save, DC %d, or Frightened" % [Oath.cha(ch), Oath.dc(ch)]
			if at_table and net.dm_here() and (r.foes as Array).size():
				for x in r.foes:
					net.send_attack(Oath.abjure_message(ch, who, x))
				line = "The DM's screen rolls each one's WIS save (DC %d)" % Oath.dc(ch)
				undo.ally = "The DM"
				asked = true
		Oath.SENSE:
			undo.drank = Oath.sense(ch)
			line = "Ask your DM which celestials, fiends and undead are within 60 ft"
			if sense_ask():
				line = "The DM has been asked: the answer comes as a note"
				undo.ally = "The DM"
	undo.what = what
	if fighting and asked:
		_rage_saves(undo)
	if fighting and kind == "attack":  # Sacred Weapon in 2024: with the Attack action, which its first swing takes
		net.my_turn().did.append(what)
		net.turn_changed.emit()
	elif fighting:
		_bonus_mark(kind, what)
		_bonus_undo_keep(undo)
	_bonus_saved()
	_bonus_toast(str(r.do), "%s · %d left" % [line.trim_suffix("."), Channel.left_of(ch, str(r.do))])

# 2024: "Force an enemy to make a saving throw" keeps a Rage going; "Not used after all" takes that back too.
func _rage_saves(undo: Dictionary) -> void:
	if Bonus.rules(ch) == "2024":
		undo.rage_kept = str(Play._state(ch).get("rageKept", ""))
		Effects.rage_kept(ch, "attack", net.is_my_turn())

# A Berserker's Intimidating Presence (core/class_play.gd DREAD): the DM's screen rolls the saves.
func dread() -> void:
	var what: String = ClassPlay.DREAD
	var kind := Channel.turn_of(ch, what)
	var fighting: bool = net != null and net.in_fight() and not net.my_entry().is_empty()
	if fighting and _blocked(kind):
		return
	_close_pop()
	var r: Dictionary = await load("res://ui/channel.gd").ask_at(get_tree(), t, ch, what)
	if r.get("cancel", false) or not is_inside_tree() or (fighting and _blocked(kind)):
		return
	var from := ClassPlay.dread_pool(ch)
	if not ClassPlay.spend_one(ch, str(from.key)):
		_bonus_toast(what, "Not used: none left.")
		return
	var sent: bool = net != null and str(net.role) != "" and net.dm_here() and (r.foes as Array).size() > 0
	for x in r.foes if sent else []:
		net.send_attack(ClassPlay.dread_message(ch, str(U.dg(ch, "identity").get("name", "")), x, r.more))
	if fighting:
		_bonus_mark(kind, what)
		var undo := {"turn": kind, "what": what, "key": str(from.key), "n": 1 if str(from.key) != "" else 0, "ally": "The DM" if sent else ""}
		if sent:
			_rage_saves(undo)
		_bonus_undo_keep(undo)
	_bonus_saved()
	_bonus_toast(what, "Frightened until the end of your next turn." if r.more else "%s WIS save (DC %d), or Frightened." % ["The DM's screen rolls each one's" if sent else "A", ClassPlay.dread_dc(ch)])

# Divine Sense's question to the DM (core/oath.gd): false with none to ask. While 2024's lasts, its card in Status
# asks again (ui/sheet.gd _item_on_info).
func sense_ask() -> bool:
	return net != null and str(net.role) != "" and not net.is_dm() and net.dm_here() and net.send_note("dm", Oath.question(ch)) != ""

# Font of Magic (core/slots_back.gd): its window, from the Bonus list or the sheet. In a fight, points into a slot
# take the bonus action (2014: a slot into points too), the turn lock first, and "Not used after all" takes it back.
func font_magic() -> void:
	var fighting: bool = net != null and net.in_fight() and not net.my_entry().is_empty()
	var m := SlotsBack.magic(ch)
	if m.is_empty():
		return
	if fighting and not m.free and _blocked("bonus"):
		return
	_close_pop()
	var r: Dictionary = await load("res://ui/slots_back.gd").ask(get_tree(), t, ch, "Font of Magic", {"no_bonus": net.act_block("bonus") if fighting else ""})
	if r.get("cancel", false) or not is_inside_tree():
		return
	var bonus: bool = r.has("make") or not m.free
	if fighting and bonus and _blocked("bonus"):
		return
	var u := SlotsBack.make_slot(ch, int(r.make)) if r.has("make") else SlotsBack.to_points(ch, str(r.give))
	if u.is_empty():
		_bonus_toast("Font of Magic", "Not done: your points or slots have changed. Try again.")
		return
	if fighting and bonus:
		_bonus_mark("bonus", "Font of Magic")
		_bonus_undo_keep({"what": "Font of Magic", "turn": "bonus", "ally": "", "slots": u})
	_bonus_saved()
	var left := int(SlotsBack.magic(ch).left)
	_bonus_toast("Font of Magic", ("A level %d slot, until a long rest · %d point%s left" % [int(u.level), left, "" if left == 1 else "s"]) if r.has("make")
		else "+%d point%s for a level %d slot · %d now" % [int(u.got), "" if int(u.got) == 1 else "s", int(u.level), left])

# Why a slot can't become a Wild Shape now ("Once on each of your turns"), "" when it can. Outside a fight there are no turns.
func _wild_why() -> String:
	if net == null or not net.in_fight() or net.my_entry().is_empty() or net.lock_off:
		return ""
	if not net.is_my_turn():
		return "A slot into a Wild Shape: on your turn."
	return "A slot into a Wild Shape: once on each of your turns." if net.my_turn().get("wild_back", false) else ""

func _wild_used() -> void:
	var tu: Dictionary = net.my_turn() if net != null else {}
	if not tu.is_empty():
		tu["wild_back"] = true

# A 2024 druid's Wild Resurgence and Nature Magician (core/slots_back.gd): their window, from the sheet. No action.
func wild_trade() -> void:
	var fighting: bool = net != null and net.in_fight() and not net.my_entry().is_empty()
	_close_pop()
	var r: Dictionary = await load("res://ui/slots_back.gd").ask(get_tree(), t, ch, "Wild Shape", {"no_use": _wild_why(), "fight": fighting})
	if r.get("cancel", false) or not is_inside_tree():
		return
	var said := ""
	match str(r.wild):
		"use":
			said = SlotsBack.wild_use(ch) if _wild_why() == "" else ""
			if said != "":
				_wild_used()
		"slot":
			said = SlotsBack.wild_slot(ch)
		"mage":
			said = SlotsBack.mage(ch, int(r.n))
	if said != "":
		_bonus_saved()
	_bonus_toast("Nature Magician" if str(r.wild) == "mage" else "Wild Resurgence", said if said != "" else "Not done: your Wild Shapes, slots or turn have changed. Try again.")

# What the last bonus action spent, for "Not used after all": the uses, the potion, your own
# healing, Rage. Healing that went to another player stays theirs (the DM can fix it).
# The Action's (undo.turn "action": Tireless, a potion with it) is kept apart from the bonus action's: a turn has both.
func _bonus_undo_keep(undo: Dictionary) -> void:
	net.undo_keep(undo)

func _bonus_undo(of := "bonus_undo") -> String:
	var tu: Dictionary = net.my_turn()
	var u: Dictionary = tu.get(of, {}) if tu.get(of) is Dictionary else {}
	tu.erase(of)
	if u.get("before") is Dictionary:
		tu[of] = u.before
		u.erase("before")
		var one := _bonus_undo_said(u, of, tu)
		return ". ".join([one, _bonus_undo(of)].filter(func(x): return x != ""))
	return _bonus_undo_said(u, of, tu)

func _bonus_undo_said(u: Dictionary, of: String, tu: Dictionary) -> String:
	if of == "bonus_undo":
		tu.erase("flurry")  # Flurry of Blows not used after all: its strikes go too
		tu.erase("flurry_at")
	var back := []
	if str(u.get("key", "")) != "" and int(u.get("n", 0)) > 0:
		for tr in Play.trackers(ch):
			if str(tr.key) == str(u.key):
				Play.set_used(ch, str(u.key), maxi(0, int(tr.used) - int(u.n)))
				var pts: bool = load("res://core/lay_hands.gd").is_name(str(tr.name))
				back.append(("%d point%s" % [int(u.n), "" if int(u.n) == 1 else "s"]) if pts else ("the use" if int(u.n) == 1 else "%d uses" % int(u.n)))
	if u.get("slots") is Dictionary:  # Font of Magic
		var was: String = SlotsBack.undo(ch, u.slots)
		if was == "":
			return "The turn has its bonus action back. What it gave is spent already, so your slots and points stay."
		back.append(was)
	if str(u.get("spent_id", "")) != "":
		net.heal_spent().erase(str(u.spent_id))  # given back here: the DM's Undo of it doesn't again
	if str(u.get("item", "")) != "":
		var it = Play.item(ch, str(u.item))
		if it is Dictionary:
			Play.back_one(it)
			back.append(str(u.get("thing", "the potion")))  # Gear's Use one keeps its item's name (_gear_used)
	if int(u.get("healed", 0)) > 0:
		var st: Dictionary = Play._state(ch)
		st["damage"] = int(st.get("damage", 0) if st.get("damage") != null else 0) + int(u.healed)
		back.append("the %d HP healed" % int(u.healed))
		var sv = u.get("saves")
		if sv is Array and sv.size() == 2 and int(Rules.compute(ch).hitPoints.current) <= 0:
			Play.set_death_saves(ch, int(sv[0]), int(sv[1]))  # back down: the death saves you had
			back.append("your death saves")
		Play.back_down(ch)  # at 0 HP again: Unconscious again (the review, 2026-12-15)
	if u.get("cured") is Array and (u.cured as Array).size():
		load("res://core/lay_hands.gd").back_on(ch, u.cured)
		back.append(" and ".join(u.cured) + " (on again)")
	if u.get("temp") is Array:
		# What you had before, unless a hit has taken more since.
		var ts: Dictionary = Play._state(ch)
		ts["tempHp"] = mini(int(u.temp[0]), int(U.num(ts.get("tempHp"))))
		back.append("the temporary HP")
	if str(u.get("log", "")) != "":
		net.log_put({"id": str(u.log), "undone": true})  # the history says so too
	if u.get("hide", false) and load("res://core/hide.gd").total(ch) > 0:
		net.hide_me(0)
		back.append("you're not hidden")
	if u.get("rage", false):
		Effects.set_on(ch, "Rage", false)
		back.append("Rage is off")
		if u.get("mind") is Array and (u.mind as Array).size():
			Play.mind_on(ch, u.mind)
			back.append(" and ".join((u.mind as Array).map(func(x): return str(x.n))) + " (on again)")
	if u.get("don") is Dictionary:  # a shield (ui/sheet.gd don_now)
		var don = Play.item(ch, str(u.don.id))
		if don is Dictionary:
			Play.set_equipped(ch, str(u.don.id), not u.don.on)
			if u.don.get("swap", false):
				Don.clear(ch)  # the other shield, for next turn: not that either
			back.append("the %s is %s again" % [str(don.get("name", "")), "off" if u.don.on else "on"])
	if u.get("lies") is Dictionary:  # a Moonbeam moved (core/lying.gd go)
		net.log_put(u.lies)
		back.append("%s is back where it was" % str(u.get("thing", "")))
	if u.get("charm", false):
		net.charm_on(false)
		back.append("the performance is over")
	if u.get("aim", false):
		if str(tu.get("aim", "")) == "used":
			back.append("the attack you aimed keeps its advantage")  # (so no aiming again, and still no moving)
		else:
			tu.erase("aim")
	if u.get("feet") is Array:  # Tactical Shift's
		for i in 3:
			tu[["free_at", "free_ft", "free_more"][i]] = int(u.feet[i])
	if str(u.get("cond", "")) != "":  # Nature's Veil's
		Play.set_condition(ch, str(u.cond), false)
		back.append("%s is off" % str(u.cond))
	if str(u.get("fx", "")) != "":
		Effects.set_on(ch, str(u.fx), false)
		back.append("%s is off" % str(u.fx))
	if u.has("rage_kept"):
		# Keep raging not used after all: only what kept it before. (A swing since keeps it as well.)
		if int(tu.get("attacks", 0)) > 0:
			pass
		elif str(u.rage_kept) == "":
			Play._state(ch).erase("rageKept")
		else:
			Play._state(ch)["rageKept"] = str(u.rage_kept)
	if str(u.get("switch", "")) != "":
		var sw = Play.item(ch, str(u.switch))
		if sw is Dictionary:
			var ce := ItemPlay.switch_entry(ItemPlay.switch_fam(str(sw.get("name", ""))), ItemPlay.year_of(ch))
			var charged: bool = int(ce.get("charge", 0)) > 0 and sw.get("charges") is Dictionary
			var was := bool(u.get("was", false))
			# Its charge back either way: off by mistake (refunded first, so turning it on again, which
			# spends one, works even at none left), or on by mistake (that charge, after).
			if charged and was:
				sw.charges["used"] = maxi(0, int(sw.charges.get("used", 0)) - int(ce.charge))
			var fi := str(net.fight.get("id", "")) if net.in_fight() else ""
			if ce.get("next_dawn", false) and was:
				U.dg(Play._state(ch), "itemDawn").erase("sw:" + str(u.switch))  # (off by mistake: no wait for dawn)
			ItemPlay.set_switch(ch, sw, was, fi, maxi(0, int(net.fight.get("round", 0))) if fi != "" else 0, true)  # an Animated Shield's rounds in this fight
			if charged and not was:
				sw.charges["used"] = maxi(0, int(sw.charges.get("used", 0)) - int(ce.charge))
			if (ce.get("dawn", false) or ce.get("next_dawn", false)) and not was:
				U.dg(Play._state(ch), "itemDawn").erase("sw:" + str(u.switch))
			back.append("%s is %s again" % [str(sw.get("name", "")), "on" if u.get("was", false) else "off"])
	if str(u.get("drank", "")) != "":
		ItemPlay.end(ch, str(u.drank))
		for dev in U.ag(U.dg(u, "drank_on"), "devs"):  # the friends it was on too (Dust of Disappearance)
			net.take_back_buff(str(dev), str(u.drank_on.name))
		back.append("its effect")
	ItemPlay.undrink(ch, U.dg(u, "cured"))
	if u.get("dash", false):
		tu.dash = maxi(0, int(tu.get("dash", 0)) - 1)
		var i: int = tu.did.find("Dash")
		if i >= 0:
			tu.did.remove_at(i)
		back.append("the Dash")
	if str(u.get("turn", "")) == "action":
		tu.acts = maxi(0, net.other_acts(tu) - 1)  # one action given back (Action Surge's other stays)
		tu.action = int(tu.acts) > 0
		tu.did = tu.did.filter(func(x): return str(x) != str(u.get("what", "")))
	if back.is_empty():
		return ""
	_bonus_saved()
	return "Given back: " + ", ".join(back) + "." + (" %s keeps what was sent." % str(u.ally) if str(u.get("ally", "")) != "" else "")

# The open character's sheet (ui/sheet.gd): its rolls do the attack or spell, target and all.
func _sheet():
	return pick_sheet(get_tree(), ch)

# The sheet the strip's actions go through: this character's, the one on screen. The table view
# has two, the area's (hidden while the map fills the screen) and the panel's; a pop-up on the
# hidden one is never seen (2026-12-11 at the table: Ice Knife with no level 1 slot left said
# nothing, though "Cast it with a higher slot?" was asked). Folded to the rail, the panel's slides
# out for it (Sheet.reveal).
static func pick_sheet(tree: SceneTree, c: Dictionary):
	var mine := []
	var any = null
	for sh in tree.get_nodes_in_group("cc_sheets"):
		if not (sh.s is Dictionary) or sh.s.is_empty():
			continue
		if is_same(sh.ch, c):
			mine.append(sh)
		elif any == null:
			any = sh
	for sh in mine:
		if sh.is_visible_in_tree():
			return sh
	for sh in mine:
		if sh.reveal.is_valid():
			return sh
	return mine[0] if mine.size() else any

# A tap on someone else's token, your turn: "Attack it ›" (ui/map_view.gd _attack_chip) aimed at
# it, and this opens Attack with… with it as the target.
func attack_now() -> void:
	if net != null and net.is_my_turn() and not ch.is_empty():
		_attack_list()

# The strip's Attack › (the UI audit #5, the user's pick D, 2026-12-20: their idea, 2026-12-09):
# nobody targeted and the map in view: "Tap who you're attacking" on it (ui/map_view.gd
# ask_who_on_map), then Attack with… aimed at them. A target already, or no map in view (a phone
# held upright): Attack with… at once, as before (an attack in it asks who).
func _attack_from_strip() -> void:
	# Your action goes first (the user's test, 2026-12-20: it stayed up over the map's "Tap who you're
	# attacking"); what comes next opens its own.
	_close_pop()
	if net != null and net.my_target().is_empty() and _on_map and _map != null and is_instance_valid(_map) \
			and _map.has_method("ask_who_on_map") and _map.ask_who_on_map(attack_now, _attack_who_list):
		return
	_attack_list()

# "From a list" under the map's "Tap who you're attacking" (the user's test, 2026-12-20: "tapping
# 'from a list' should directly show the list, keeping the attack that was clicked prior"). It
# opened Attack with… instead, as if Attack › hadn't been tapped, and only a weapon's tap there
# asked who. Now "Who are you attacking?" at once, then Attack with… aimed at the one picked, as a
# tap on the map does; a weapon tapped there rolls at them with no second question when they're in
# its reach (ui/sheet.gd _aim_first), else Move first or Attack anyway, as ever. The list outlines
# and greys by the farthest of the sheet's attacks (a bow's long range). Closed: nothing aimed,
# nothing opened (MUST_KNOW.md section 3: a closed question passes nothing).
func _attack_who_list() -> void:
	var sh = _sheet()
	var near := 5
	var most := 5
	if sh != null:
		for a in sh.s.get("attacks", []):
			if a is Dictionary and not a.has("off"):
				near = maxi(near, TargetPick.attack_reach(a))
				most = maxi(most, TargetPick.attack_reach_max(a))
	var r: Dictionary = await TargetPick.ask(get_tree(), t, "Attack", near, most)
	if r.has("skip"):
		_attack_list()  # no question here (the turn went on, or no token of mine): Attack with…, as before
	elif not r.has("cancel"):
		attack_now()

# "Attack with…": the sheet's attacks; a tap asks who (ui/target_pick.gd), then rolls.
const HASTE_WEAPON := "Haste's attack is one weapon attack, not a spell."

# weapons: Haste's one attack, a weapon attack only (not a spell; Codex, 2026-12-15).
func _attack_list(weapons := false) -> void:
	var sh = _sheet()
	var flow := K.flow()
	# What the turn lock won't take now is left out, with its reason: a cantrip after a swing (the
	# gauntlet, 2026-12-15: Holt's second swing offered Fire Bolt), a swing after a cantrip, a second
	# cantrip (core/table_net.gd _cantrip_block); Eldritch Blast's next beam stays.
	var left_out := ""
	var ends := ""  # a cantrip now ends the Attack action begun: the swings it leaves
	var arrows := {}
	var tu0: Dictionary = net.my_turn()
	var used0: int = net.main_swings(tu0)  # Haste's one weapon attack isn't the Attack action's
	var k0: int = net.per_action() if not tu0.is_empty() else 1
	if sh != null:
		for a in sh.s.get("attacks", []):
			var why: String = net.act_block("attack", sh._beams(a), a) if not a.has("off") else ""
			if a.has("power"):  # a beast's Constrict or Web: an action of its own, not an attack
				why = net.act_block(str(a.power.turn), 0, a) if not weapons else "Haste's attack is one weapon attack."
			if ItemPlay.cloud(sh.ch):
				why = ItemPlay.CLOUD_WHY
			if weapons and str(a.get("kind", "")) == "spell":
				why = HASTE_WEAPON
			if why != "":
				left_out = why if left_out == "" else left_out
				continue
			# Action Surge, a swing made, then a cantrip (the downside of 2026-12-15): the cantrip takes
			# the next whole action, and this one's other swings go; said before, not found out after.
			if str(a.get("kind", "")) == "spell" and ends == "" and used0 % k0 != 0 and not Play.cantrip_swings(ch) \
					and not (str(tu0.get("cantrip", "")) == str(a.get("name", "")) and int(tu0.get("cantrip_rolls", 0)) < int(tu0.get("cantrip_n", 1))):
				var gone := k0 - used0 % k0
				ends = "A spell now uses your second action, and %s in this one %s lost." % (["the swing left", "is"] if gone == 1 else ["the %d swings left" % gone, "are"])
			var go := func(x: Dictionary):
				_close_pop()
				sh.rail_attack(x)
			var amw: String = Ammo.mine_words(sh.ch, a) if not a.has("ammo") else Ammo.with_words(a.ammo, Ammo.player_kind(a))  # "19 arrows", when the DM counts them
			flow.add_child(_chip("%s · %s%s" % [str(a.name), "DC %d" % int(a.power.dc) if a.has("power") else ("+%d" if int(a.toHit) >= 0 else "%d") % int(a.toHit), (" · " + amw) if amw != "" else ""], go.bind(a), true, 14))
			var shoots: String = Ammo.player_kind(a)  # its magic arrows (ui/sheet.gd ammo_row): once for two bows
			if shoots != "" and not arrows.has(shoots):
				var row: Control = sh.ammo_row(a, func():
					_close_pop()
					_attack_list(weapons))
				if row != null:
					arrows[shoots] = row
	var just := func():
		if _blocked("attack"):
			return
		net.turn_use("attack", "")
		_close_pop()
	var body: Array = [flow]
	body.append_array(arrows.values())
	if left_out != "":
		body.append(K.L(left_out, t.fb, 13, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	if ends != "":
		body.append(K.L(ends, t.fb, 13, t.accent, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	var tg: Dictionary = net.my_target()
	var tl := K.L("Target: %s  ·  change" % str(tg.get("name", "")) if not tg.is_empty() else "Target: you pick when you attack", t.fb, 14, t.accent)
	tl.mouse_filter = Control.MOUSE_FILTER_STOP
	K.on_tap(tl, func():
		_close_pop()
		await TargetPick.ask(get_tree(), t, "Your target", 5)
		_attack_list(weapons))
	body.push_front(tl)
	_popup("Attack with…", body, [["Just mark it", just]], false)

# The spells castable as an action (or a bonus action): prepared ones and cantrips. [[index, spell]]
func _spells(kind: String) -> Array:
	var sh = _sheet()
	var out := []
	if sh == null:
		return out
	var list: Array = sh.s.get("spells", [])
	for i in list.size():
		var sp: Dictionary = list[i]
		if sp.get("item") is Dictionary:
			continue  # from an item, held while it lasts: FROM YOUR ITEMS casts it again
		var ct := str(sp.get("castingTime", "")).to_lower().get_slice(" or ", 0)
		var bonus := ct.contains("bonus")
		if ct.contains("reaction") or ct.contains("minute") or ct.contains("hour") or bonus != (kind == "bonus"):
			continue
		if int(sp.get("level", 0)) > 0 and not sp.get("prepared", false):
			continue
		out.append([i, sp])
	return out

func _spell_index(n: String) -> int:
	for x in _spells("bonus"):
		if str(x[1].name) == n:
			return int(x[0])
	return -1

# kind "quick": Quickened Spell's list (the Bonus list's row, #15): the action spells of 1 action, each
# cast as the bonus action for 2 sorcery points.
func _spell_list(kind: String) -> void:
	var sh = _sheet()
	var quick := kind == "quick"
	var held := kind == "ready"  # to hold until it's time (_ready_list)
	var flow := K.flow()
	for x in _spells("action" if quick or held else kind):
		var sp: Dictionary = x[1]
		if quick and (not Bonus.quick_ok(sp) or not sh._beam_attack(sp).is_empty()):
			continue  # (Eldritch Blast's beams: the Attack's path, cast with the action)
		var lv := int(sp.get("level", 0))
		var go := func(i: int, spd: Dictionary):
			_close_pop()
			var j: int = sh._spell_again(i, spd)  # the list may have changed since the chips were made
			if j >= 0 and held:
				sh.ready_spell(j)
			elif j >= 0:
				sh.rail_cast(j, quick)
		var c := _chip(Play.cast_words(str(sp.name), Play.plain_level(ch, int(x[0]))), go.bind(int(x[0]), sp), false, 14)
		if lv > 0 and Play.quick_level(ch, int(x[0])) < 0 and Play.cast_options(ch, int(x[0])).filter(func(o): return o.left > 0).is_empty():
			c.modulate.a = 0.45  # no slots left
		elif Play.Materials.why_not(ch, sp) != "":
			c.modulate.a = 0.45  # its material isn't in the gear: the tap says which (ui/sheet.gd _no_casting)
		flow.add_child(c)
	if flow.get_child_count() == 0:
		flow.add_child(K.L("No prepared spells cast with %s." % ("a bonus action" if kind == "bonus" else "an action"), t.fb, 13, t.text2))
	var body: Array = [flow]
	if quick:
		var qn: Dictionary = Bonus.sorcery(ch)
		body.push_front(K.L("Cast one as your bonus action: %d sorcery points (%d left). Your action stays free." % [Bonus.QUICK_COST, maxi(0, int(qn.get("max", 0)) - int(qn.get("used", 0)))],
			t.fb, 13, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
		_popup("Quickened Spell", body, [["Back", _bonus_list]], false, "bonus action", true)
		return
	if held:
		body.push_front(K.L("Its slot is spent now, and holding it takes your concentration until your next turn starts.", t.fb, 13, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
		_popup("Ready a spell", body, [["Back", _ready_list]], false)
		return
	# From your items (the user's pick A, 2026-12-13; core/item_spells.gd): wands, staffs, scrolls.
	var rows := _item_spell_rows(kind)
	if rows.size():
		var il := K.VB(6, [K.L("FROM YOUR ITEMS", t.fb, 11, t.text2)])
		for r in rows:
			il.add_child(r)
		if rows.size() > 3:
			var sc := ScrollContainer.new()
			sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
			sc.custom_minimum_size.y = minf(get_viewport_rect().size.y * 0.45, (rows.size() * 64 + 30) * K.S)
			il.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			sc.add_child(il)
			body.append(sc)
		else:
			body.append(il)
	var just := func():
		if _blocked("bonus" if kind == "bonus" else "cast"):
			return
		net.turn_use("bonus" if kind == "bonus" else "action", "Bonus: a spell" if kind == "bonus" else "Cast a spell")
		_close_pop()
	_popup("Cast a spell" + (" (bonus action)" if kind == "bonus" else ""), body, [["Just mark it", just]], false)

# The spells your items cast with an action (kind "action") or a bonus action: a row each, its item,
# DC and charges; a tap casts it (several charges: how many first). [] when none.
func _item_spell_rows(kind: String) -> Array:
	var out := []
	for o in ItemSpells.options(ch):
		var ct := str(o.sp.get("castingTime", "1 action")).to_lower()
		if ct.contains("reaction") or ct.contains("minute") or ct.contains("hour") or ct.contains("bonus") != (kind == "bonus") or o.sp.get("power", false):
			continue  # (a power that isn't a spell is under Use an object only)
		out.append(_item_spell_row(o))
	return out

func _item_spell_row(o: Dictionary) -> Control:
	var why := ItemSpells.why_not(ch, o)
	var name := str(o.spell) if str(o.spell) != "" else str(o.item)
	var head := K.HB(8, [K.L(name, t.fb, 16, t.text if why == "" else t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"clip": true})])
	if int(o.max) > 0 and int(o.max) <= 7:  # more would squeeze the name (its line says how many)
		head.add_child(K.center_v(K.pips(int(o.max), int(o.left), t.accent, Color(t.accent, 0.5), 4.5, "diamond")))
	var words := K.VB(2, [head, K.L(ItemSpells.line(o) if why == "" or str(o.spell) != "" else why, t.fb, 13, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})])
	if str(o.more.get("note", "")) != "":
		var nt := str(o.more.note)
		words.add_child(K.L(nt[0].to_upper() + nt.substr(1), t.fb, 12, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	if why != "" and str(o.spell) != "":
		words.add_child(K.L(why, t.fb, 12, t.accent, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var off: bool = o.get("off", false)  # a circlet in the pack: Equip in place of Cast
	var says := _item_says(o, ItemSpells.least(o)) + (" ›" if ItemSpells.most(o) > ItemSpells.least(o) else "")
	var go: Control = _chip("Equip", _item_ready.bind(str(o.id)), false, 14) if off else _chip_of(K.wrap_at(K.L(says, t.fb, 14, t.bg.fill2 if why == "" else t.text, HORIZONTAL_ALIGNMENT_CENTER), 130), _item_cast.bind(o), why == "")
	go.name = "ItemCast_" + name.replace(" ", "")
	if why != "" and not off:
		go.modulate.a = 0.45
	return K.P({"fill": Color(t.accent, 0.05), "radius": 10, "border": Color(t.accent, 0.25), "bw": 1.0}, K.HB(8, [words, K.center_v(go)]), [10, 6, 8, 6])

# What its button says: "Fireball, level 5" for that many charges, or Use for a power that isn't a spell.
func _item_says(o: Dictionary, n: int) -> String:
	return "Use" if o.sp.get("power", false) else "Cast" if str(o.spell) == "" else Play.cast_words(str(o.spell), ItemSpells.level_for(o, n))

# Cast it: more charges for a higher level asks how many first (the picture's stepper), then the
# sheet casts it (ui/sheet.gd cast_from_item), which marks the turn as any spell does.
var _ic_n := 0
func _item_cast(o: Dictionary) -> void:
	var why := ItemSpells.why_not(ch, o)
	var sh = _sheet()
	if why != "" or sh == null:
		if why != "":
			_bonus_toast(str(o.item), why)
		return
	var lo := ItemSpells.least(o)
	var hi := ItemSpells.most(o)
	if hi <= lo:
		_close_pop()
		sh.cast_from_item(o, lo)
		return
	_ic_n = clampi(_ic_n, lo, hi) if _ic_n > 0 else lo
	var step := maxi(1, int(o.cost)) if o.more.get("per_level", false) else 1
	var lab := K.L("", t.fb, 15, t.text)
	var says := K.L("", t.fb, 14, t.bg.fill2, HORIZONTAL_ALIGNMENT_CENTER)
	var show := func():
		says.text = _item_says(o, _ic_n)
		var lv := ItemSpells.level_for(o, _ic_n)
		var dm = o.sp.get("damage")
		var dice := ""
		if dm is Dictionary and str(dm.get("dice", "")) != "":
			var each: String = str(ItemSpells.spell_entry(ch, o, _ic_n).damage.dice)
			dice = " · %s %s" % [str(sh.dice_at(o.sp, each, lv)), str(dm.get("type", ""))]
		lab.text = "%d charge%s%s%s" % [_ic_n, "" if _ic_n == 1 else "s", " · level %d" % lv if lv > 0 else "", dice]
	show.call()
	var less := _chip("−", func():
		_ic_n = maxi(lo, _ic_n - step)
		show.call(), false, 16)
	var more := _chip("+", func():
		_ic_n = mini(hi, _ic_n + step)
		show.call(), false, 16)
	var body := [K.L("%s · %s" % [str(o.spell), ItemSpells.line(o)], t.fb, 13, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}),
		K.HB(10, [K.center_v(less), K.center_v(lab), K.center_v(more)])]
	for k in ["note", "item_note"]:
		if str(o.more.get(k, "")) != "":
			var nt := str(o.more[k])
			body.append(K.L(nt[0].to_upper() + nt.substr(1), t.fb, 12, t.accent if k == "note" else t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	_popup("%s from the %s" % [str(o.spell), str(o.item).to_lower().get_slice(" of ", 0)], body, [[says, func():
		_close_pop()
		sh.cast_from_item(o, _ic_n)], ["Back", _spell_list.bind("bonus" if str(o.sp.get("castingTime", "")).to_lower().contains("bonus") else "action")]], true, "charges", true)

# End turn: a line for the history ("Snag: 2 attacks, moved 25 ft, Second Wind"), then Next.
func _end_turn() -> void:
	var tu: Dictionary = net.my_turn()
	var parts := []
	if int(tu.get("attacks", 0)) > 0:
		parts.append("%d attack%s" % [int(tu.attacks), "" if int(tu.attacks) == 1 else "s"])
	for d in tu.get("did", []):
		parts.append(str(d).trim_prefix("Bonus: "))
	if int(tu.get("moved", 0)) > 0:
		parts.append("moved %d ft" % int(tu.moved))
	parts.append_array(Steed.turn_said(tu, ch))
	if tu.get("dsave") is Dictionary:
		parts.append("death save %d, %s" % [int(tu.dsave.get("d", 0)), str(tu.dsave.get("said", ""))])
	var who := str(net.my_entry().get("name", "?"))
	net.end_my_turn("%s ends their turn%s." % [who, (": " + ", ".join(parts)) if parts.size() else ""])

# Ready: what for (core/table_net.gd readied). A spell is cast now and held (ui/sheet.gd ready_spell).
const READY := {"attack": "When it happens, before your next turn: one attack from your sheet, with your reaction.",
	"move": "When it happens, before your next turn: move your token, up to %d ft, with your reaction.",
	"other": "When it happens, before your next turn: tell the DM, and tap your Reaction."}

func _ready_list() -> void:
	if _blocked("action"):
		return
	var kit := _turn_kit()
	var ft := int(kit.get(str(net.my_turn().get("mode", "walk")), 0))
	ft = ft if ft > 0 else int(kit.get("walk", 30))
	ft = 0 if Play.speed_zero(ch) != "" else ft
	var pick := func(what: String):
		if _blocked("action"):
			return
		net.turn_use("action", "Ready")
		net.turn["ready"] = what
		net.turn["ready_ft"] = ft
		_close_pop()
		_bonus_toast("Ready", READY[what] % ft if what == "move" else READY[what])
	var btns := [["An attack", pick.bind("attack")]]
	if _sheet() != null and not _spells("action").is_empty():
		btns.append(["A spell ›", _spell_list.bind("ready")])
	if ft > 0:
		btns.append(["A move, up to %d ft" % ft, pick.bind("move")])
	btns.append(["Another action", pick.bind("other")])
	_popup("Ready what?", [K.L("Tell the DM what you wait for. It takes your action now, and your reaction when it happens.", t.fb, 13, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})], btns, false)

# The turn lock (core/table_net.gd act_block): blocked now says why on the banner and does nothing.
# Up long enough to read (read_secs: the lock's words can be two sentences).
func _blocked(kind: String) -> bool:
	var why: String = net.act_block(kind) if net != null else ""
	if why != "":
		net.say("turn", why, net.read_secs(why))
	return why != ""

# A chip of the Action list that the turn lock may stop (kind: act_block's). Stopped now: greyed, a
# lock before it, and plain even when it's a main (gold) one (the user's test, 2026-12-20: after the
# first of two attacks "Cast a spell ›" stayed gold beside its lock, looking ready). It still says
# why on a tap, through the step it starts.
func _dim(text: String, fn: Callable, kind: String, main := false) -> Control:
	var locked: bool = net != null and net.act_block(kind) != ""
	var c := _chip(text, fn, main and not locked, 14)
	if not locked:
		return c
	c.modulate = Color(1, 1, 1, 0.45)
	return K.HB(4, [K.center_v(K.icon("lock", t.text2, 13)), c])
