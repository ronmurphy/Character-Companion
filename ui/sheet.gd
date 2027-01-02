# The character sheet, table-first (mockups/shots/5-mine-table-first-obsidian.png): what a
# player uses every turn on the first screen, the rest in tabs along the bottom.
# Built from the character file (our format) and Rules.compute(); play changes go through
# core/play.gd and are saved straight away.
extends Control

signal back_requested
signal refresh_requested(ch: Dictionary)  # main goes to the list and refreshes from D&D Beyond there
signal play_changed  # something was saved (HP, slots, gear, notes): the table view refreshes the other half

const K := preload("res://ui/kit.gd")
const Edition := preload("res://core/edition.gd")
const Lasting := preload("res://core/lasting.gd")
const Themes := preload("res://ui/themes.gd")
const CombatLog := preload("res://ui/combat_log.gd")
const Rules := preload("res://core/engine.gd")
const Play := preload("res://core/play.gd")
const Materials := preload("res://core/materials.gd")
const Attune := preload("res://core/attune.gd")
const Hide := preload("res://core/hide.gd")
const Checks := preload("res://core/checks.gd")
const ToolUse := preload("res://core/tool_use.gd")
const Effects := preload("res://core/effects.gd")
const Sfx := preload("res://core/sfx.gd")
const U := preload("res://core/util.gd")
const Portraits := preload("res://core/portraits.gd")
const Refresh := preload("res://core/refresh.gd")
const DdbFetch := preload("res://core/ddb_fetch.gd")
const SRD := preload("res://core/srd_items.gd")
const AgentDesk := preload("res://core/agent_desk.gd")
const AgentLink := preload("res://core/agent_link.gd")
const AgentPrefs := preload("res://core/agent_prefs.gd")
const AgentMemory := preload("res://core/agent_memory.gd")
const AskChat := preload("res://ui/ask_chat.gd")
const FillIn := preload("res://core/fill_in.gd")
const FillCard := preload("res://ui/fill_card.gd")
const MapPhoto := preload("res://ui/map_photo.gd")
const MapCore := preload("res://core/map_photo.gd")
const MapView := preload("res://ui/map_view.gd")
const Area := preload("res://core/area.gd")
const Breath := preload("res://core/breath.gd")
const AreaPlace := preload("res://ui/area_place.gd")
const Veils := preload("res://core/veils.gd")
const Lying := preload("res://core/lying.gd")
const SpellWalls := preload("res://core/spell_walls.gd")
const WallPlace := preload("res://ui/wall_place.gd")
const MapStill := preload("res://ui/map_still.gd")
const TableButton := preload("res://ui/table_button.gd")
const SrdSpells := preload("res://core/srd_spells.gd")
const ItemRules := preload("res://core/item_rules.gd")
const ItemPlay := preload("res://core/item_play.gd")
const TextSize := preload("res://core/text_size.gd")
const ItemSpells := preload("res://core/item_spells.gd")
const Steed := preload("res://core/steed.gd")
const SpellList := preload("res://core/spell_list.gd")
const SpellAdd := preload("res://ui/spell_add.gd")
const ItemLook := preload("res://core/item_look.gd")
const InApp := preload("res://core/in_app.gd")
const SpellFx := preload("res://ui/fx/spell_fx.gd")
const TargetPick := preload("res://ui/target_pick.gd")
const Reminders := preload("res://core/reminders.gd")
const HoldTurn := preload("res://ui/hold_turn.gd")
const Cover := preload("res://core/cover.gd")
const Ammo := preload("res://core/ammo.gd")
const HealPick := preload("res://ui/heal_pick.gd")
const LayHands := preload("res://core/lay_hands.gd")
const Channel := preload("res://core/channel.gd")
const Bonus := preload("res://core/bonus.gd")
const Metamagic := preload("res://core/metamagic.gd")
const Empower := preload("res://ui/empower.gd")
const Maker := preload("res://core/maker.gd")
const SaveEdge := preload("res://core/save_edge.gd")
const Mastery := preload("res://core/mastery.gd")
const BeastHit := preload("res://core/beast_hit.gd")
const Gifts := preload("res://core/gifts.gd")
const GearUse := preload("res://core/gear_use.gd")
const Shine := preload("res://core/shine.gd")
const ClassPlay := preload("res://core/class_play.gd")
const Again := preload("res://core/again.gd")
const SlotsBack := preload("res://core/slots_back.gd")
const AfterHit := preload("res://core/after_hit.gd")
const ItemHit := preload("res://core/item_hit.gd")
const Don := preload("res://core/don.gd")
const AfterUi := preload("res://ui/after_hit.gd")
const Cunning := preload("res://core/cunning.gd")
const CunningUi := preload("res://ui/cunning.gd")
const AgainUi := preload("res://ui/again.gd")
const HealTo := preload("res://core/heal_to.gd")
const Clock := preload("res://core/clock.gd")
const HpPad := preload("res://ui/hp_pad.gd")
const HpPool := preload("res://core/hp_pool.gd")
const WildShape := preload("res://ui/wild_shape.gd")
const RollPad := preload("res://ui/roll_pad.gd")
const RollBox := preload("res://ui/roll_box.gd")
const HelpOut := preload("res://ui/help_out.gd")
const DiceHand := preload("res://ui/dice_hand.gd")
const DicePic := preload("res://ui/dice_pic.gd")
const DiceLooks := preload("res://core/dice_looks.gd")
const DiceFeats := preload("res://core/dice_feats.gd")
const DiceMoment := preload("res://ui/dice_moment.gd")
const DeathSaves := preload("res://ui/death_saves.gd")
const AgentToolsMap := preload("res://core/agent_tools.gd")

const TABS := ["Sheet", "Spells", "Skills", "Features", "Gear", "Notes"]

var ch: Dictionary
var storage  # core/storage.gd, or null (pictures, tests)
var t: Dictionary
var s: Dictionary
var tab := "Sheet"
# Table view (tablets, wide windows): the big area beside the sheet panel is a sheet in
# "area" mode (its tabs along the top, no name header); `top_margin` is the space above
# the header (30 on a phone for the status bar, less inside a panel).
var area := false
const AREA_TABS := ["Map", "Spells", "Skills", "Features", "Gear", "Notes"]
var top_margin := 30.0
var table_button := true  # Join / ● Map above Rest; not in the table view, whose map has Play together
var hide_nav := false  # no tabs along the bottom: the tablet's rail has them (ui/table.gd, the UI audit's #21)
const AREA_MAX_W := 820.0
var scroll: ScrollContainer
var overlay: Control
var _scroll_keep := {}
var _bg: Control
var _bg_theme := ""

func setup(character: Dictionary, store = null) -> Control:
	ch = character
	storage = store
	if Play.ensure_ddb_base(ch) and storage != null:
		storage.save(ch)
	# Spells with no text (a PDF imported before the app had the free rules' spells): filled now;
	# and those filled from the other edition's free rules (left at a DM's table): refilled.
	var moved := SrdSpells.follow(ch)
	# Made before the app knew its class's languages and immunities: they come now (core/maker.gd).
	if (ch.get("made") is Dictionary or U.ag(ch, "classes").any(func(c): return c is Dictionary and c.get("joined", false))) and load("res://core/maker.gd").catch_up(ch) > 0:
		moved = true
	if load("res://core/import_pdf.gd").spell_uses(ch) > 0:  # a species' or a feat's spell, from a PDF read before the app counted them
		moved = true
	ItemSpells.clean(ch)  # a spell from an item left by a cast that didn't finish
	if (SrdSpells.fill(ch) > 0 or moved) and storage != null:
		storage.save(ch)
	_ed_seen = Edition.of(ch)
	return self

func _ready() -> void:
	K.full(self)
	add_to_group("cc_sheets")  # the DM's damage arrives through core/table_net.gd take_hit
	Portraits.downloads(get_tree()).finished.connect(_portrait_came)
	rebuild()
	DiceHand.ready_soon(self, DiceLooks.id_for(ch, str(t.id)))
	if storage != null:
		DiceFeats.share(DiceFeats.earned(ch))  # a character from another phone brings its skins here
	# Asked once: just imported without one (askPicture), or a character from before the question
	# was there, on its first open since (the review, 2026-12-09). Only the app's sheets (storage).
	# Not the table view's area sheet, which is always hidden now (#21): the panel's asks.
	if not area and (U.dg(ch, "display").get("askPicture", false) or (storage != null and not U.dg(ch, "display").get("pictureAsked", false) and _no_picture())):
		_ask_picture.call_deferred()
	elif not area and storage != null:
		_hunter_ask.call_deferred()

# A Hunter made before the app asked their choices (core/maker.gd hunter_due): asked when the sheet opens, not in a
# fight nor under the intro tour. Closed: the next time the app runs. after: a level was just taken (ui/level_up.gd), maybe
# with a subclass picked late: what it brings from the levels before is asked at once.
static var _hunter_later := {}  # by the character's id

func _hunter_ask(after := false) -> void:
	var M = load("res://core/maker.gd")
	var net = _table()
	if after:
		_hunter_later.erase(str(ch.get("id", "")))
	if not is_inside_tree() or _hunter_later.has(str(ch.get("id", ""))) or (net != null and net.in_fight() and not after) or load("res://ui/tour.gd").running(get_tree()) != null:
		return
	for due in M.hunter_due(ch):
		var got := await _ask_type(str(due.name), due.from.map(func(e): return e.id), "", {}, "which one?",
			("It comes with your subclass, from level %d.\n" % int(due.lv) if after else "The app never asked this when you took the level.\n") + "\n".join(due.from.map(func(e): return "%s: %s" % [e.name, e.text])))
		if not is_inside_tree():
			return  # asked on the new one
		if got == "":
			_hunter_later[str(ch.get("id", ""))] = true
			return
		M.hunter_take(ch, due, got)
		_changed()

# The DM's damage (or a hit given back) changed this character from outside: redraw, save,
# and the concentration check as after a − tap. The table view's area sheet only redraws.
func outside_hit(dmg: int) -> void:
	if not is_inside_tree():
		return
	if area:
		rebuild()
		_shape_dropped_say()
		return
	# What the last roll or cast said stays up: the rebuild frees the overlay, and it was gone in a frame when casting had just
	# ended your own Invisibility (the review, 2027-01-02).
	var said: Control = _toast_node if is_instance_valid(_toast_node) and not _toast_node.is_queued_for_deletion() and _toast_node.get_parent() == overlay else null
	if said != null:
		overlay.remove_child(said)
	_changed()
	if said != null and not said.is_queued_for_deletion():
		overlay.add_child(said)
	_shape_dropped_say()  # after the rebuild: its message takes that one's place
	if dmg != 0:
		_conc_hit(dmg)

var _ed_seen := ""  # the rules edition the spells' text was last matched to

func rebuild() -> void:
	if Edition.of(ch) != _ed_seen:
		# The DM's table set the edition, or it ended: a PDF's spells follow (saved with the next change).
		_ed_seen = Edition.of(ch)
		SrdSpells.follow(ch)
	if scroll:
		_scroll_keep[tab] = scroll.scroll_vertical
	t = Themes.get_theme(str(U.dg(ch, "display").get("theme", "obsidian")))
	_item_spells_sweep()
	if Effects.prune(ch, _fight_id(), _fight_round()).size():  # its minute ran out while this device was away
		_changed_quiet()
	s = Rules.compute(ch)
	# The concentration question on the sheet goes with this redraw: asked again below.
	var conc_again: bool = not area and (not _conc_looked or (is_instance_valid(_conc_pop) and not _conc_pop.is_queued_for_deletion() and _conc_pop.get_parent() == overlay))
	_conc_looked = true
	# Keep the background (the costliest part) unless the theme changed, and a picture's download
	# from D&D Beyond under way (_picture_from_ddb).
	for c in get_children():
		if (c != _bg or _bg_theme != t.id) and c != ddb_fetch and not c.has_meta("reminder"):  # (a reminder goes by itself)
			c.queue_free()
	# The level-up pop-up's check (_level_check), each second; made again with each rebuild.
	var lt := Timer.new()
	lt.wait_time = 1.0
	lt.autostart = true
	lt.timeout.connect(_level_check)
	add_child(lt)
	if _bg_theme != t.id or not is_instance_valid(_bg):
		_bg = K.background(t)
		_bg_theme = t.id
		add_child(_bg)
	var m := MarginContainer.new()
	K.full(m)
	m.mouse_filter = Control.MOUSE_FILTER_PASS
	# In the table view's area the content stays a readable width, centred.
	var side := 16.0
	if area and size.x > 0.0 and tab != "Map":
		side = maxf(16.0, (size.x / K.S - AREA_MAX_W) / 2.0)
	m.add_theme_constant_override("margin_left", int(side * K.S))
	m.add_theme_constant_override("margin_right", int(side * K.S))
	m.add_theme_constant_override("margin_top", int(top_margin * K.S))
	add_child(m)
	var vb := K.VB(10)
	m.add_child(vb)
	if area:
		vb.add_child(_area_tabs())
	else:
		vb.add_child(_header())
	scroll = ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.mouse_filter = Control.MOUSE_FILTER_PASS
	K.slim_scrollbar(scroll, t)
	scroll.gui_input.connect(_swipe_input)
	vb.add_child(scroll)
	if tab == "Map":
		# The battle map takes the whole area, unscrolled (the docked table view).
		scroll.visible = false
		scroll.size_flags_vertical = Control.SIZE_FILL
		var mv := map_view()
		mv.size_flags_vertical = Control.SIZE_EXPAND_FILL
		vb.add_child(mv)
	var page := K.VB(10)
	page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(page)
	match tab:
		"Sheet": _page_sheet(page)
		"Spells": _page_spells(page)
		"Skills": _page_skills(page)
		"Features": _page_features(page)
		"Gear": _page_gear(page)
		"Notes": _page_notes(page)
		"Map": pass
	_refresh_locks()  # at once, not at the timer's first tick
	page.add_child(K.gap(12))
	if not area and not hide_nav:
		vb.add_child(_bottom_nav())
	elif hide_nav:
		_nav = null  # the old one is only queued to go
	if not area:
		_ask_pill()
		if storage != null:
			_swipe_hint.call_deferred()
	overlay = Control.new()
	K.full(overlay)
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(overlay)
	var keep: int = _scroll_keep.get(tab, 0)
	if keep > 0:
		_scroll_to.call_deferred(scroll.get_instance_id(), keep)
	if conc_again and Play.conc_due(ch).size():
		(func(): _conc_sheet(Play.conc_due(ch))).call_deferred()  # what's owed by then: two Undos in a row
	if _ask_reopen:
		_ask_reopen = false
		_ask_open(false)

func _changed() -> void:
	# A switched-on item just put away, unattuned or removed (the Gear tab): off now, with its
	# Invisible, not when the Sheet tab is next opened (Antigravity's read).
	ItemPlay.prune(ch, _fight_id(), _fight_round())
	if _table() != null:
		_table().blade_light(ch)  # a Flame Tongue lit or put out: your token's light
	if storage != null:
		storage.save(ch)
	rebuild()
	play_changed.emit()

# The area's tabs, along its top (table view).
func _area_tabs() -> Control:
	var seg := K.HB(0)
	for name in AREA_TABS:
		var on: bool = name == tab
		var c := K.P({"fill": Color(t.accent, 0.18) if on else Color(0, 0, 0, 0), "radius": 12}, K.L(name, t.fb, 15, t.accent if on else t.text2), [14, 7, 14, 7])
		K.on_tap(c, _go.bind(name))
		seg.add_child(c)
	return K.HB(8, [K.P(t.chip, seg, [2, 2, 2, 2]), K.expand(K.gap(0))])

# ---------- header ----------

const PORTRAIT := 78.0  # as tall as the name, the class line and the XP bar
const XpBar := preload("res://ui/xp_bar.gd")
const HandoutList := preload("res://ui/handout_list.gd")
const LevelUpUI := preload("res://ui/level_up.gd")
const LevelUp := preload("res://core/level_up.gd")

# The XP and level window (a tap on the XP bar).
func open_xp() -> void:
	LevelUpUI.open_xp(self)

# The level-up pop-up (the user, 2026-12-12: "it should auto-pop up when the player levels up"):
# once for each new level the XP reaches, when nothing else is open (the DM's reward card, the
# loot claim, another window) and not in a fight. The main sheet only (not the table view's area).

func _level_check() -> void:
	if area or not is_visible_in_tree():
		return
	var lv := LevelUp.due(ch)
	if lv == 0 or lv <= LevelUp.asked(ch):
		return
	if get_tree().get_nodes_in_group("cc_popup").size() > 0:
		return
	if load("res://ui/reward_card.gd").showing(get_tree()) != null or load("res://ui/loot_strip.gd").showing(get_tree()) != null:
		return
	var net = _table()
	if net != null and net.fight is Dictionary and net.fight.get("on", false):
		return
	LevelUp.mark_asked(ch, lv)
	if storage != null:
		storage.save(ch)
	LevelUpUI.open_level(self, -1)

# A reminder as this player's turn starts (ui/turn_ui.gd _flash_turn; the user's pick, 2026-12-24): their
# name glows with a few words under it, 5 seconds. False when the name isn't on screen (the map covers it).
func remind(rs: Array) -> bool:
	if load("res://ui/table_map.gd").open_by(self) != null:
		return false  # the upright Map is over it: the glow went round nothing there (walkthrough, 2027-01-02); the turn's bar says it
	var who = find_child("WhoLine", true, false)
	if who == null or not is_visible_in_tree() or not (who as Control).is_visible_in_tree():
		return false
	for f in get_children():
		if f.has_meta("reminder"):
			f.queue_free()
	# Found again each time: the header is built anew when the sheet changes.
	var fl: Control = load("res://ui/turn_flash.gd").put(self, t, func() -> Dictionary:
		var w = find_child("WhoLine", true, false)
		if w == null or not (w as Control).is_visible_in_tree():
			return {}
		var g: Rect2 = (w.get_parent() as Control).get_global_rect()
		return {"rect": Rect2(g.position - global_position, g.size)}, rs)
	fl.z_index = 1  # over the sheet, when it's built again under it
	return true

func _header() -> Control:
	var id := U.dg(ch, "identity")
	var cls := []
	for c in U.ag(ch, "classes"):
		if c is Dictionary and c.get("name") != null:  # a class with no name (a broken file): not "<null> 4"
			cls.append("%s %d" % [c.get("name"), int(U.num(c.get("level")))])
	# Short, so it fits a phone (the user's pick D, 2026-12-13: mockups/shots/app/header-class-
	# options.jpg; Gwark's "Kobold (2021 UA) · Ranger 10 (…" was cut): the year, the species without
	# its brackets, the classes without subclasses. A tap opens all of it (_who_card).
	var sub_text := " · ".join([Edition.of(ch), _species(id).get_slice(" (", 0), " / ".join(cls)].filter(func(x): return x != "")) + "  ›"
	# No picture yet: "Add a picture" on the portrait's lower edge (_portrait_frame), where the pencil
	# sits once there is one; the name keeps the row (beside it, the pill left "Sir B" on a 360 dp
	# phone, or no name at all beside Play together: a downside of the UI audit, 2026-12-20).
	var name_row: Control = K.L(str(id.get("name", "?")), t.fh, 25, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"clip": true})
	# The XP bar under the class line (the user's pick B, 2026-12-12); the picture as tall as the
	# three rows. A tap on the bar: the XP and level window (ui/level_up.gd).
	var xpb: Control = XpBar.new().setup(t, ch)
	K.on_tap(xpb, open_xp)
	xpb.mouse_filter = Control.MOUSE_FILTER_STOP  # after on_tap: not the name's menu as well
	var who := K.L(sub_text, t.fb, 13, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"clip": true})
	who.name = "WhoLine"
	K.on_tap(who, _who_card)
	who.mouse_filter = Control.MOUSE_FILTER_STOP  # after on_tap: not the name's menu as well
	var sub := K.VB(0, [name_row, who, K.gap(0, 4), xpb])
	sub.alignment = BoxContainer.ALIGNMENT_CENTER
	K.on_tap(sub, _menu)
	var portrait: Control = K.on_tap(_portrait_frame(PORTRAIT * K.portrait_scale), func(): back_requested.emit())
	# The UI audit's #20, pick C (2026-12-20: mockups/shots/app/ui-audit-20-back.jpg): a ‹ left of the
	# portrait goes back to the character list, as ‹ does everywhere else ("‹ Run the game", "‹ Sheet");
	# only the portrait's own tap did, and nothing said so (it still does). The phone's Back does the
	# same when nothing is open over the sheet (main.gd, ui/back_rule.gd). 20 dp to see, as tall as
	# the portrait to tap; the name gives up those 20 dp (a long one already clips).
	var back := K.P({"fill": Color(0, 0, 0, 0)}, K.L("‹", t.fb, 30, t.accent, HORIZONTAL_ALIGNMENT_CENTER), [0, 0, 0, 0])
	back.name = "BackToList"
	back.custom_minimum_size = Vector2(20, PORTRAIT * K.portrait_scale) * K.S
	back.tooltip_text = "Back to your characters"
	K.on_tap(back, func(): back_requested.emit())
	back.mouse_filter = Control.MOUSE_FILTER_STOP
	K.tour(back, "back")  # the intro tour: where your characters are
	portrait = K.HB(0, [back, portrait])
	if not table_button:
		var rest1 := K.on_tap(K.P(t.chip, K.L("Rest", t.fb, 14, t.accent, HORIZONTAL_ALIGNMENT_CENTER), [12, 6, 12, 6]), _rest_menu)
		return K.HB(12, [portrait, K.expand(sub), K.center_v(rest1)])
	# Join, then ● Map, above Rest (the user's pick B, 2026-12-08): playing together with the phone
	# upright. Rest sits by the class line. Each one's tap area is half the header's height and a
	# little wider than it looks (two small buttons stacked were hard to hit), the header no taller.
	var hit := maxf(30.0, PORTRAIT * K.portrait_scale / 2.0)
	var chip := K.P(t.chip, K.L("Rest", t.fb, 14, t.accent, HORIZONTAL_ALIGNMENT_CENTER), [12, 4, 12, 4])
	chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var rest := MarginContainer.new()
	rest.add_theme_constant_override("margin_left", int(10 * K.S))
	rest.custom_minimum_size.y = hit * K.S
	rest.add_child(chip)
	K.on_tap(rest, _rest_menu)
	var table := TableButton.new().setup(t, ch, self, _map_saved, _sheet)
	K.tour(table, "join")
	table.hit_h = hit
	# The envelope (a note by familiar, ui/note_write.gd), at a table only.
	var env: Control = load("res://ui/note_write.gd").envelope(t, self)
	return K.HB(2, [portrait, K.gap(0, 8), K.expand(sub), K.center_v(env), K.gap(0, 6), K.center_v(K.VB(0, [table, rest]))])

# ---------- status: conditions, concentration, inspiration, advantage on the next roll ----------
# The user's pick (2026-12-06): A, a row of pills under hit points, each with an x to end it
# and "+ Status" to add; advantage or disadvantage for the next roll also rings the portrait
# (B's idea), and two d20s show both numbers.

var _status_flow: HFlowContainer
var _rings := []  # the portrait rings (header and the table's rail) to redraw

func _status_row() -> Control:
	_status_flow = K.flow()
	_fill_status(_status_flow)
	return _status_flow

func _fill_status(flow: HFlowContainer) -> void:
	for c in flow.get_children():
		c.queue_free()
	for st in status_list():
		flow.add_child(_status_chip(st, 34))
	var add := K.P({"fill": t.chip.fill, "radius": 17}, K.L("+", t.fb, 20, t.text2, HORIZONTAL_ALIGNMENT_CENTER), 0)
	add.custom_minimum_size = Vector2(34, 34) * K.S
	add.tooltip_text = "Add a status"
	K.on_tap(add, _status_menu)
	flow.add_child(K.tour(add, "status"))  # the intro tour (ui/tour.gd)

# What's on, in the row's order: [{key (the icon), name (the tooltip), col, info (a tap), badge}].
# Advantage and disadvantage can't both be on, so at most 18; 9 fit across a phone.
func status_list() -> Array:
	var out := []
	match Play.next_roll(ch):
		"adv": out.append({"key": "adv", "name": "Advantage on the next roll", "col": t.success, "info": _next_info})
		"dis": out.append({"key": "dis", "name": "Disadvantage on the next roll", "col": t.danger, "info": _next_info})
	if Play.inspiration(ch):
		out.append({"key": "inspiration", "name": "Heroic Inspiration" if _rules() == "2024" else "Inspiration", "col": t.accent, "info": _insp_info})
	# A bard's Bardic Inspiration die held here (core/play.gd inspired), its size on the badge.
	var bi := Play.inspired(ch)
	if not bi.is_empty():
		out.append({"key": "inspiration", "name": inspired_name(bi), "col": COND_BLUE, "info": _inspired_info, "badge": "d%d" % int(bi.die)})
	var conc := Play.concentration(ch)
	if conc != "":
		out.append({"key": "concentration", "name": "Concentrating on " + conc, "col": t.success, "info": _conc_info})
	for n in Effects.active(ch):
		out.append({"key": str(Effects.TOGGLES.get(n, {}).get("icon", "effect")), "name": "Raging" if n == "Rage" else n, "col": FX_COL, "info": _fx_info.bind(n)})
	# Items in play (core/item_play.gd): switched on, or drunk and lasting. What has run out goes first.
	if ItemPlay.prune(ch, _fight_id(), _fight_round()).size() or ItemPlay.conc_check(ch, Play.concentration(ch)).size():
		_changed_quiet.call_deferred()
	out.append_array(_shine_rows())
	for r in ItemPlay.records(ch).filter(func(x): return not (str(x.kind) in ["wait", "light", "glow"])):  # (Wings of Flying folded: on the Status card)
		var word := str(ItemPlay.entry_of(ch, r).get("state", "")) if str(r.kind) == "switch" else ItemPlay.time_line(ch, r, _fight_id(), _fight_round())
		out.append({"key": "effect", "name": str(r.name) + ((": " + word) if word != "" else ""), "col": FX_COL,
			"info": steed_info if str(r.kind) == "mount" else _item_on_info.bind(str(r.key))})  # (two bolts while you ride: both have Get off)
	var shp := Play.shape(ch)
	if not shp.is_empty():
		out.append({"key": "effect", "name": "Wild Shape: " + str(shp.get("name", "")), "col": FX_COL, "info": _shape_info})
	var sd := Steed.of(ch)
	if not sd.is_empty():
		out.append({"key": "effect", "name": "Your steed: %s%s" % [str(sd.get("name", "")), " (riding)" if Steed.riding(ch) else ""], "col": hit_col(), "info": steed_info})
	# Another player's Help on my next check, out of a fight (core/help_out.gd).
	for h in HelpOut.Core.on_me(_table(), ch):
		out.append({"key": "Help", "name": "%s's Help: %s" % [str(h.get("name", "?")), HelpOut.Core.what(h)], "col": COND_BLUE, "info": HelpOut.info.bind(self, h)})
	# Dodge: until your next turn (core/table_net.gd dodging; the DM's card rolls with disadvantage).
	var netd = _table()
	if netd != null and netd.dodging():
		out.append({"key": "effect", "name": "Dodging until your next turn", "col": COND_BLUE, "info": func():
			_info_sheet("Dodging", COND_BLUE, "Attacks against you have disadvantage until the start of your next turn, if you can see the attacker: the DM's screen counts it. Your DEX saves have advantage too, counted for you.", [["OK", t.text, func(): pass]])})
	# A lasting spell (Divine Favor in 5.2): on until ended or the fight it was cast in is over.
	for n in SrdSpells.lasting_active(ch, _fight_id(), _fight_round()):
		out.append({"key": "effect", "name": str(n), "col": FX_COL, "info": _lasting_info.bind(str(n))})
	# Its damage comes later, no concentration line to hold its Damage (Fire Shield, Glyph of Warding).
	for n in SrdSpells.later_on(ch):
		if _all_dealt(n):
			continue  # the guardian has done its 60 (an Undo on the DM's card brings it back)
		out.append({"key": "effect", "name": "%s: its damage comes later" % n, "col": dmg_col(), "info": _later_info.bind(str(n))})
	# A summoned weapon (Spiritual Weapon): Move and attack, each turn (_summon_info).
	for x in SrdSpells.summons_on(ch):
		out.append({"key": "effect", "name": "%s: move and attack" % str(x.name), "col": hit_col(), "info": _summon_info.bind(str(x.name))})
	for c in Play.conditions(ch):
		out.append({"key": c if not Lasting.is_one(c) else Lasting.icon(c), "name": c, "col": cond_col(c), "info": _cond_info.bind(c)})
	# What ended with the last fight (core/table_net.gd _my_fight_over), for 10 minutes: Keep them.
	var netf = _table()
	if netf != null and not netf.fight_end_kept().is_empty():
		out.append({"key": "effect", "name": "Ended with the fight", "col": t.text2, "info": _fight_end_info})
	var ex := Play.exhaustion(ch)
	if ex > 0:
		out.append({"key": "exhaustion", "name": "Exhaustion level %d" % ex, "col": cond_col("Exhaustion"), "info": _exh_info, "badge": str(ex)})
	return out

# A condition's colour by how bad it is (the user's pick, B): red can't act, orange hindered,
# purple charmed, blue helps you.
const COND_ORANGE := Color("#d68c46")
const FX_COL := Color("#e8743b")  # Rage and other abilities in play (core/effects.gd)
const COND_PURPLE := Color("#aa7dd2")
const COND_BLUE := Color("#6496dc")
func cond_col(c: String) -> Color:
	if c in Play.INCAPACITATING:
		return t.danger
	match c:
		"Charmed": return COND_PURPLE
		"Invisible": return COND_BLUE
	return COND_ORANGE

# A round status chip, `sz` units: its icon (and a level badge), the full name on mouse-over,
# a tap opens what it means (with End it / Remove effect).
func _status_chip(st: Dictionary, sz: float, tap := true) -> Control:
	var col: Color = st.col
	var p := K.P({"fill": Color(col, 0.16), "radius": sz / 2.0, "border": Color(col, 0.75), "bw": 1.4}, null, 0)
	p.custom_minimum_size = Vector2(sz, sz) * K.S
	var g := K.glyph(str(st.key), col, sz, 0.56)
	p.add_child(g)
	if st.get("badge"):
		var b := K.P({"fill": col, "radius": 7}, K.L(str(st.badge), t.fb, 10, t.card.fill, HORIZONTAL_ALIGNMENT_CENTER), [4, 0, 4, 0])
		b.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var m := Control.new()
		m.mouse_filter = Control.MOUSE_FILTER_IGNORE
		m.add_child(b)
		b.position = Vector2(sz - 12, sz - 14) * K.S
		if str(st.badge).length() > 2:  # "58m": held by its right edge, off the next chip
			b.anchor_left = 1.0
			b.anchor_right = 1.0
			b.grow_horizontal = Control.GROW_DIRECTION_BEGIN
			b.offset_left = 2 * K.S
			b.offset_right = 2 * K.S
		p.add_child(m)
	p.tooltip_text = str(st.name)
	if tap:
		K.on_tap(p, st.info)
	else:
		p.mouse_filter = Control.MOUSE_FILTER_PASS
	return p

func _exh_info() -> void:
	var ex := Play.exhaustion(ch)
	_info_sheet("Exhaustion %d" % ex, cond_col("Exhaustion"), Play.exhaustion_rule(ch, ex) + "\n\nNot this time leaves it out of your next d20 roll only.",
		[["One level less", t.text, _status_set.bind("exh", ex - 1)], ["Not this time", t.text, func():
			Play.skip_once(ch, "Exhaustion")
			_status_saved()], ["Remove effect", t.text, _status_set.bind("exh", 0)]])

# Change one thing: "next" (""/"adv"/"dis"), "insp" (bool), "conc" (a spell or ""), "cond:<name>"
# (bool), "exh" (0–6). Saved; the row, the rings and the other views follow.
func _status_set(what: String, val, quiet := false) -> void:
	var ended := ""
	var shape_said := ""
	match what:
		"next": Play.set_next_roll(ch, val)
		"insp": Play.set_inspiration(ch, val)
		"conc":
			if val == "":
				Play.end_concentration(ch)
			else:
				Play.concentrate(ch, val, _fight_id())
		"exh": Play.set_exhaustion(ch, val)
		_:
			if what.begins_with("cond:"):
				var imm: String = Play.immune_to(ch, what.substr(5)) if val else ""
				if imm != "" and not quiet:
					_toast(what.substr(5), "You're immune to it: %s." % imm, "")
				var raged := Effects.is_on(ch, "Rage")
				ended = Play.set_condition(ch, what.substr(5), val)
				if raged and not Effects.is_on(ch, "Rage") and not quiet:
					_toast("Rage", "Your Rage ends: you're %s." % what.substr(5).to_lower(), "")
				shape_said = _shape_ended_line()  # Wild Shape ends with it (2014 Unconscious, 2024 Incapacitated)
			elif what.begins_with("fx:"):
				var said := _fx_switch(what.substr(3), val)
				if said != "" and not quiet:
					_toast(what.substr(3), said, "")
				return
	_status_saved()
	if ended != "" and not quiet:
		_toast(what.substr(5), "%s ends: you can't keep concentrating while %s.%s" % [ended, what.substr(5).to_lower(), (" " + shape_said) if shape_said != "" else ""], "")
	elif shape_said != "" and not quiet:
		_toast("Wild Shape", shape_said, "")

# The switches that take the bonus action in a fight: their through_turn words (ui/turn_ui.gd).
const FX_TURN := {"Rage": "rage", "Innate Sorcery": "innate", "Large Form": "form", "Draconic Flight": "form", "Dragon Wings": "form", "Holy Nimbus": "form", "Empty Body": "form"}

# A switch of core/effects.gd on or off, free (_status_set, the Status card), and the sheet made again:
# its numbers follow (Rage's damage, Innate Sorcery's DC; outside a fight Rage's +2 waited for the next
# rebuild, found 2026-12-22). What the player should hear, "" for nothing.
func _fx_switch(n: String, to: bool) -> String:
	var said := Effects.set_on(ch, n, to, _fight_id(), _fight_round())
	_changed()
	return said

func _status_saved() -> void:
	_changed_quiet()
	if is_instance_valid(_status_flow):
		_fill_status(_status_flow)
	_redraw_rings()
	play_changed.emit()

# Help on a check came, ended or was used (core/table_net.gd _help_seen): the Status row follows, and
# nothing open on the sheet closes, as a sheet made again would.
func help_seen() -> void:
	if is_inside_tree():
		_status_saved()

# A minute less on a Light or a torch (core/table_net.gd _light_ages): the row's badge.
func lights_aged() -> void:
	if is_inside_tree() and is_instance_valid(_status_flow):
		_fill_status(_status_flow)

# A one-roll advantage or disadvantage was used up by a roll.
func _roll_spent() -> void:
	_status_saved()

func _redraw_rings() -> void:
	_rings = _rings.filter(func(r): return is_instance_valid(r))
	for r in _rings:
		r.queue_redraw()

# The portrait's ring while the next roll has advantage (the success colour) or disadvantage
# (the danger colour), with a small ADV or DIS tag. Lies over a portrait of `size`.
func adv_ring(size: float) -> Control:
	var c := K.drawn(Vector2(size, size), func(c: Control):
		var mode := Play.next_roll(ch)
		if mode == "":
			return
		var col: Color = t.success if mode == "adv" else t.danger
		var r := size * K.S / 2.0
		# A soft glow outside the ring (the user liked the idea, 2026-12-06).
		for g in 5:
			c.draw_arc(Vector2(r, r), r + (3.0 + g * 2.0) * K.S, 0, TAU, 64, Color(col, 0.28 * (1.0 - g / 5.0)), 2.5 * K.S, true)
		c.draw_arc(Vector2(r, r), r + 1.0 * K.S, 0, TAU, 64, col, 3.0 * K.S, true)
		var tag := "ADV" if mode == "adv" else "DIS"
		var fs := int(10 * K.S)
		var tw: float = t.fb.get_string_size(tag, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var box := Rect2(Vector2(-4 * K.S, -2 * K.S), Vector2(tw + 10 * K.S, 16 * K.S))
		c.draw_style_box(_tag_box(col), box)
		c.draw_string(t.fb, box.position + Vector2(5 * K.S, 12 * K.S), tag, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, t.card.fill))
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rings.append(c)
	return c

func _tag_box(col: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = col
	sb.set_corner_radius_all(int(6 * K.S))
	return sb

# ---------- the Status sheet: everything to add or end ----------

func _status_menu() -> void:
	var v := K.VB(10)
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	K.slim_scrollbar(sc, t)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(v)
	sc.custom_minimum_size.y = minf(560 * K.S, size.y * 0.75)
	_sheet(sc)
	_fill_status_menu(v)

func _fill_status_menu(v: VBoxContainer) -> void:
	for c in v.get_children():
		c.queue_free()
	var again := func(what: String, val):
		_status_set(what, val)
		_fill_status_menu(v)
	v.add_child(K.L("Status", t.fh, 20, t.text))
	# The next roll
	v.add_child(K.L("NEXT ROLL", t.fb, 11, t.text2))
	var nr := Play.next_roll(ch)
	v.add_child(_chip_flow([
		_toggle("Advantage", nr == "adv", t.success, again.bind("next", "" if nr == "adv" else "adv"), "adv"),
		_toggle("Disadvantage", nr == "dis", t.danger, again.bind("next", "" if nr == "dis" else "dis"), "dis")]))
	v.add_child(_small("For one d20 roll (an attack, check or save), then it ends. Conditions add their own when they apply. Both at once cancel out."))
	# Inspiration
	var insp := Play.inspiration(ch)
	v.add_child(K.L("INSPIRATION", t.fb, 11, t.text2))
	v.add_child(_chip_flow([_toggle("Heroic Inspiration" if _rules() == "2024" else "Inspiration", insp, t.accent, again.bind("insp", not insp), "inspiration")]))
	# A bard's die held here: what it is and Drop it (_inspired_info).
	var bi := Play.inspired(ch)
	if not bi.is_empty():
		v.add_child(_chip_flow([_toggle("%s · %d min left" % [inspired_name(bi), Play.inspired_left(ch)], true, COND_BLUE, _inspired_info, "inspiration")]))
	# Concentration: the concentration spells the character can cast
	var conc := Play.concentration(ch)
	v.add_child(K.L("CONCENTRATING ON", t.fb, 11, t.text2))
	var cline := conc_line_ui(14, _fill_status_menu.bind(v))
	if cline != null:
		v.add_child(cline)
	var opts := []
	for sp in s.spells:
		if sp.get("concentration") and (int(sp.level) == 0 or sp.prepared):
			opts.append(_toggle(str(sp.name), conc == str(sp.name), t.success, again.bind("conc", "" if conc == str(sp.name) else str(sp.name)), "concentration"))
	if conc != "" and not opts.any(func(o): return o.get_meta("label", "") == conc):
		opts.push_front(_toggle(conc, true, t.success, again.bind("conc", ""), "concentration"))
	if opts.is_empty():
		v.add_child(_small("No concentration spells prepared. Casting one starts it here."))
	else:
		v.add_child(_chip_flow(opts))
	# Abilities in play: Rage and the like, while on (core/effects.gd), for those who have them.
	var fx := Effects.toggles(ch)
	if fx.size():
		v.add_child(K.L("ABILITIES IN PLAY", t.fb, 11, t.text2))
		# In a fight, Rage on goes through the turn (the bonus action; ui/turn_ui.gd through_turn, the UI
		# audit #9); a hold just switches it (a fix-up). Reckless Attack takes no action.
		var fx_go := func(n: String, to: bool):
			var said := _fx_switch(n, to)
			await _status_stays(v)  # the sheet was made again, which closed it
			if said != "":
				_toast(n, said, "")
		var fx_tap := func(n: String):
			var to := not Effects.is_on(ch, n)
			if FX_TURN.has(n) and _through_turn(str(FX_TURN[n]), n, to):
				_status_stays(v)
				return
			fx_go.call(n, to)
		v.add_child(_chip_flow(fx.map(func(n):
			var tg := _toggle(n, Effects.is_on(ch, n), FX_COL, fx_tap.bind(n), str(Effects.TOGGLES[n].get("icon", "effect")))
			if FX_TURN.has(n):
				K.on_hold(tg, _just_switch.bind(n, func(): fx_go.call(n, not Effects.is_on(ch, n))))
			return tg)))
		var turned := fx.filter(func(n): return FX_TURN.has(n))
		v.add_child(_small("While on, the app counts it: resistances when the DM's damage comes, advantage on rolls, extra damage, a higher save DC." + ((" In a fight, %s from here uses your bonus action, as the strip does (hold it to just switch it)." % " or ".join(turned)) if turned.size() else "") + " A rest ends it."))
	# A paladin's Sacred Weapon and Divine Sense (core/oath.gd): started in Channel Divinity's window, ended here.
	# Hidden (core/hide.gd) is here too, with the total to beat.
	var feats := ItemPlay.records(ch).filter(func(r): return str(r.kind) in ["feature", "hide"])
	if feats.size():
		if fx.is_empty():
			v.add_child(K.L("ABILITIES IN PLAY", t.fb, 11, t.text2))
		v.add_child(_chip_flow(feats.map(func(r):
			var tl := ItemPlay.time_line(ch, r, _fight_id(), _fight_round())
			if str(r.kind) == "hide":
				tl = str(int(U.num(r.get("n"))))
			return _toggle(str(r.name) + ((" · " + tl) if tl != "" else ""), true, FX_COL, _item_on_info.bind(str(r.key)), "effect"))))
	# Items in play (core/item_play.gd; the user's pick A, 2026-12-13): the items this character can
	# switch on, and the potions drunk that still last.
	var sws := ItemPlay.switches(ch)
	var pots := ItemPlay.records(ch).filter(func(r): return str(r.kind) in ["potion", "coat"])
	var spl := ItemPlay.records(ch).filter(func(r): return str(r.kind) == "spell")
	if spl.size():
		# Spells on you (data/in_app.json "buff"): what each does, how long, End.
		v.add_child(K.L("SPELLS ON YOU", t.fb, 11, t.text2))
		v.add_child(_chip_flow(spl.map(func(r):
			var tl := ItemPlay.time_line(ch, r, _fight_id(), _fight_round())
			return _toggle(str(r.name) + ((" · " + tl) if tl != "" else ""), true, t.success, _item_on_info.bind(str(r.key)), "concentration" if str(r.get("conc", "")) != "" else "effect"))))
	if sws.size() or pots.size():
		v.add_child(K.L("ITEMS IN PLAY", t.fb, 11, t.text2))
		var chips := []
		for w in sws:
			var free_it := func():
				item_switch(str(w.id), not w.on)
				_fill_status_menu(v)
			# Its time left once some is used, or its wait (a tap: how long, with End it).
			var wait: Dictionary = ItemPlay.waiting(ch, str(w.id)) if not w.on else {}
			var had := ItemPlay.switch_note(ch, str(w.id), w.e) if (w.e as Dictionary).has("in_all") else ""
			var tl := "not for " + ItemPlay.time_line(ch, wait).trim_suffix(" left") if not wait.is_empty() else ("" if had == "" else ("no time left" if ItemPlay.time_left(ch, str(w.id), w.e) <= 0 else Clock.left_words(ItemPlay.time_left(ch, str(w.id), w.e)) + " left"))
			var sw_chip := _toggle(str(w.name) + ((" · " + tl) if tl != "" else ""), w.on, FX_COL, func():
				if not wait.is_empty():
					_item_on_info(str(wait.key))
					return
				# In a fight, through the turn: what the item takes (a bonus action, an action), the turn
				# lock (ui/turn_ui.gd through_turn, the UI audit #9). A hold: just switch it.
				if _through_turn("item", str(w.id), not w.on):
					_status_stays(v)
					return
				free_it.call(), "effect")
			K.on_hold(sw_chip, _just_switch.bind(str(w.name), free_it))
			chips.append(sw_chip)
		for r in pots:
			var tl := ItemPlay.time_line(ch, r, _fight_id(), _fight_round())
			chips.append(_toggle(str(r.name) + ((" · " + tl) if tl != "" else ""), true, FX_COL, _item_on_info.bind(str(r.key)), "effect"))
		v.add_child(_chip_flow(chips))
		v.add_child(_small("While on, the app counts it: speed, AC, resistances, Strength, advantage, Invisible, extra damage. In a fight a tap here uses what it takes of your turn, as the strip does (hold one to just switch it); out of a fight it's free. A rest ends most of them."))
	# Wild Shape (a druid): the beasts (ui/wild_shape.gd)
	if Play.druid_level(ch) >= 2:
		v.add_child(K.L("WILD SHAPE", t.fb, 11, t.text2))
		var shp := Play.shape(ch)
		# In a fight, through the turn (the action, or the bonus action: ui/turn_ui.gd through_turn, the UI
		# audit #9); a hold opens the beasts without it.
		var ws := _toggle(("A %s: change or leave ›" % str(shp.name)) if not shp.is_empty() else "Take a beast's shape ›", not shp.is_empty(), FX_COL,
			func():
				if not _through_turn("shape"):
					wild_shape(), "effect")
		K.on_hold(ws, _just_switch.bind("Wild Shape", wild_shape, "Open the beasts ›"))
		v.add_child(_chip_flow([ws]))
	# Conditions
	v.add_child(K.L("CONDITIONS", t.fb, 11, t.text2))
	var have := Play.conditions(ch)
	var conds := []
	for c in Play.CONDITIONS + Lasting.of(have):
		var ct := ItemPlay.cond_time(ch, c)  # the DM's call gave it a time
		var tg := _toggle(c + (" · " + ItemPlay.time_line(ch, ct, _fight_id(), _fight_round()) if not ct.is_empty() else ""), c in have, cond_col(c), again.bind("cond:" + c, not (c in have)), c if c in Play.CONDITIONS else Lasting.icon(c))
		K.on_hold(tg, _cond_info.bind(c))
		conds.append(tg)
	v.add_child(_chip_flow(conds))
	v.add_child(_small("Tap to add or end one; hold one for what it does."))
	# Exhaustion
	var ex := Play.exhaustion(ch)
	v.add_child(K.HB(6, [K.center_v(K.glyph("exhaustion", t.text2, 14, 0.85)), K.L("EXHAUSTION", t.fb, 11, t.text2)]))
	var lv := []
	for i in 7:
		var b := _toggle(str(i), i == ex, t.accent if i == 0 else cond_col("Exhaustion"), again.bind("exh", i))
		b.custom_minimum_size.x = 40 * K.S
		lv.append(b)
	v.add_child(_chip_flow(lv))
	v.add_child(_small(Play.exhaustion_rule(ch, ex)))

func _rules() -> String:
	return Edition.of(ch)

func _small(text: String) -> Control:
	return K.L(text, t.fb, 12, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})

func _chip_flow(kids: Array) -> Control:
	var f := K.flow()
	for k in kids:
		f.add_child(k)
	return f

# A chip that's on (filled in its colour) or off (plain); a tap calls fn.
func _toggle(text: String, on: bool, col: Color, fn: Callable, icon := "") -> Control:
	var row := K.HB(5)
	if icon != "":
		row.add_child(K.center_v(K.glyph(icon, col if on else t.text2, 17, 0.85)))
	var l := K.L(text, t.fb, 14, col if on else t.text, HORIZONTAL_ALIGNMENT_CENTER)
	# Too long for the card it's on (its sides, its scrollbar, the chip's own icon and edges): on two lines. It pushed
	# the Status card off the screen's right side ("Potion of Hill Giant Strength · 1 hour · since 13:14", 2026-12-28).
	var room := size.x - 2.0 * K.sheet_side(size.x) - (40 + 8 + 24 + (22 if icon != "" else 0)) * K.S
	if room > 100 * K.S and t.fb.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, l.label_settings.font_size).x > room:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		l.custom_minimum_size.x = room
	row.add_child(l)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	var p := K.P({"fill": Color(col, 0.18) if on else t.chip.fill, "radius": 15, "border": col if on else Color(0, 0, 0, 0), "bw": 1.2}, row, [12, 7, 12, 7])
	p.set_meta("label", text)
	K.on_tap(p, fn)
	return p

# ---------- what each pill means ----------

func _info_sheet(title: String, col: Color, text: String, buttons: Array) -> Control:
	var v := K.VB(10)
	v.add_child(K.L(title, t.fh, 20, col, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))  # (a 2024 steed's name is longer than a phone is wide)
	v.add_child(K.L(text, t.fb, 14, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	# Three buttons: the first gets its own row (the long "Roll CON save +2"), the rest share one. One with a fourth
	# thing in it (true) has a row of its own too.
	var first: HBoxContainer = K.HB(10) if buttons.size() > 2 else null
	var row := K.HB(10)
	if first != null:
		v.add_child(first)
	v.add_child(row)
	var holder := _sheet(v)
	for i in buttons.size():
		var b: Array = buttons[i]
		var fn: Callable = b[2]
		var line := first if first != null and i == 0 else row
		if b.size() > 3 and b[3]:
			line = K.HB(10)
			v.add_child(line)
			v.move_child(line, row.get_index())
		line.add_child(_button(b[0], t.roll_btn, b[1], func():
			holder.queue_free()
			fn.call()))
	return holder

# In a fight, Status's switches and Gear's Drink go through the turn (ui/turn_ui.gd through_turn, the
# UI audit #9, the user's pick B, 2026-12-20): true when the turn took it (or said no), false to do it
# here, free (no fight, or it takes no action).
func _through_turn(what: String, id := "", on := true) -> bool:
	if not is_inside_tree() or _fight_id() == "":
		return false
	for tu in get_tree().get_nodes_in_group("cc_turn_ui"):
		if tu.has_method("through_turn") and tu.active and is_same(tu.ch, ch):
			return tu.through_turn(what, id, on)
	return false

# Status after the turn took a tap (Rage on, an item lit): open still, showing it (the sheet is made
# again after the turn's mark, which closed it: a downside seen in the UI audit #9's check).
func _status_stays(v: VBoxContainer) -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	if is_instance_valid(v) and v.is_inside_tree():
		_fill_status_menu(v)
	else:
		_status_menu()

# A hold on one of them: do it without using the turn (a fix-up: the DM says you raged, the app
# missed it). fn: the free switch.
func _just_switch(title: String, fn: Callable, word := "Just switch it") -> void:
	_info_sheet(title, FX_COL, "Without using your turn: for a fix-up (the DM says you did, or the app missed it). A tap uses your turn in a fight, as the strip does.", [[word, t.text, fn], ["Not now", t.text2, func(): pass]])

func _cond_info(c: String) -> void:
	if Lasting.is_one(c) and Lasting.weak([c]) == "":  # (nothing of it is on a d20's advantage)
		var net = _table()
		_info_sheet(c, t.danger, Play.condition_rule(ch, c, load("res://core/turn_due.gd").year(net, net.my_entry(), c, _rules()) if net != null else ""), [["Remove effect", t.text, _status_set.bind("cond:" + c, false)]])
		return
	var eg: String = {"Grappled": " (you attack the one holding you, say)", "Frightened": " (the source of your fear is out of sight, say)", "Invisible": " (the target can see you, say)"}.get(c, "")
	_info_sheet(c, t.danger, Play.condition_rule(ch, c) + "\n\nNot this time leaves it out of your next d20 roll only%s." % eg,
		[["Not this time", t.text, func():
			Play.skip_once(ch, c)
			_status_saved()], ["Remove effect", t.text, _status_set.bind("cond:" + c, false)]])

func _next_info() -> void:
	var adv := Play.next_roll(ch) == "adv"
	_info_sheet("Advantage" if adv else "Disadvantage", t.success if adv else t.danger,
		"Your next d20 roll (an attack, check or save) rolls two d20s and keeps the %s. The message shows both." % ("higher" if adv else "lower"),
		[["End it", t.text, _status_set.bind("next", "")]])

func _insp_info() -> void:
	if _rules() == "2024":
		var pass_on := [["Got another? Give it…", t.text, _give_insp]] if _insp_to().size() else []
		_info_sheet("Heroic Inspiration", t.accent, "Spend it to reroll any one die right after rolling it; you must use the new roll." + (" You can only have one: if you're given another, it can go to a player who has none." if pass_on.size() else ""),
			[["Reroll my last d20", t.accent, _heroic_reroll]] + ([["Reroll the %d (d%d damage)" % [_low_dmg(), int(_last_dmg.die)], t.accent, _heroic_damage, true]] if _low_dmg() > 0 else [])
				+ pass_on + [["Remove", t.text, _status_set.bind("insp", false)]])
	else:
		var give := [["Give it to…", t.text, _give_insp]] if _insp_to().size() else []
		_info_sheet("Inspiration", t.accent, "Spend it for advantage on one attack roll, saving throw or ability check." + (" Or give it to another player who did something great." if give.size() else ""),
			[["Use it", t.accent, func():
				Play.set_inspiration(ch, false)
				_status_set("next", "adv")]] + give + [["Remove", t.text, _status_set.bind("insp", false)]])

# Inspiration for another player. 2014 (SRD 5.1 p. 60): "you can give up your inspiration to give that character
# inspiration". 2024 (SRD 5.2 p. 8) only one gained while you have one already: yours stays. Nobody has two: their
# phone sends it back when they have it (core/table_net.gd _insp_in).
func _insp_to() -> Array:
	var net = _table()
	return net.players().filter(func(pl): return not str(pl.get("id", "")) in ["", net.my_id()] and pl.get("dm", false) != true) if net != null and net.role != "" else []

func _give_insp() -> void:
	var y24 := _rules() == "2024"
	var box := {}
	var kids := _insp_to().map(func(pl):
		var nm := str(pl.get("name", "?"))
		var b := _toggle(nm + (" · away" if pl.get("away", false) else ""), false, t.accent, func():
			box.dim.queue_free()
			if y24 or Play.inspiration(ch):
				if _table().give_inspiration(str(pl.id), nm, y24):
					_status_saved()
				else:
					_toast("Not given", "This phone is on its way back to the table. %s, then try again." % ("Wait till it's there" if y24 else "Yours stays with you: wait till it's there"), ""))
		b.name = "Insp_" + str(pl.id)
		return b)
	box["dim"] = _sheet(K.VB(10, [K.L("Who gets it?", t.fh, 20, t.accent),
		K.L("The new one. Yours stays with you." if y24 else "You give yours up.", t.fb, 13, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}), _chip_flow(kids)]))
	box.dim.name = "GiveInsp"

# A bard's die held here (core/play.gd inspired): "Inspired: d8 from Lyra".
static func inspired_name(bi: Dictionary) -> String:
	return "Inspired: d%d from %s" % [int(bi.get("die", 6)), str(bi.get("from", "a bard"))]

# Its chip: the bard's rule (by the bard's year, as ui/turn_ui.gd gift_words), the time left, Drop it.
func _inspired_info() -> void:
	var bi := Play.inspired(ch)
	if bi.is_empty():
		_status_saved()  # run out since the row was made
		return
	var rule := ("Once, when you fail an ability check, attack roll or saving throw, roll the d%d and add it: it may turn the failure into a success." if str(bi.get("rules", "")) == "2024"
		else "Once, roll the d%d and add it to one ability check, attack roll or saving throw. You can wait until after the d20, but decide before the DM says how it went.") % int(bi.die)
	_info_sheet(inspired_name(bi), COND_BLUE, "%s After each d20 roll, the app asks before the roll goes on. %d min left; a rest ends it, and a new die from a bard takes its place." % [rule, Play.inspired_left(ch)],
		[["Drop it", t.danger, func():
			Play.drop_inspired(ch)
			_status_saved()], ["Keep it", t.text, func(): pass]])

# 2024: spend Heroic Inspiration to reroll the d20 just rolled (within 2 minutes); the new roll stands. With two d20s
# "you can reroll only one die, not both" (SRD 5.2, page 8): the lower one, which is never the worse pick. The other
# d20, Bless's d4 and a bard's die stay as they fell (the SRD read, 2026-12-25: they dropped out of the total).
func _heroic_reroll() -> void:
	if _last_d20.is_empty() or Time.get_ticks_msec() - int(_last_d20.ms) > 120000:
		_toast("Heroic Inspiration", "Roll first, then use it to reroll that d20. It's still yours.", "")
		return
	var was := _last_d20
	var title := str(was.get("title", "that d20"))
	var mode := str(was.get("mode", ""))
	var dice: Array = (was.get("dice", [was.d]) as Array).duplicate()
	var q := {"kind": str(was.get("kind", "check")), "mode": mode, "dice": dice, "d": int(dice[0]) if dice.size() == 1 else int(was.d), "real": was.get("real", false) and RollPad.real_dice()}
	var got: Dictionary = await AgainUi.one_again(get_tree(), t, ch, q, "Heroic Inspiration · " + title, int(was.bonus) - int(was.minus))
	if got.is_empty() or not is_inside_tree():
		return  # not used after all
	dice = got.dice
	var said := str(got.luck)
	var fell := int(got.d)
	if not got.typed:
		_hand.add_d20({"d": fell, "dice": dice})
	_status_set("insp", false)
	var rt := {"d": fell, "line": ""}
	if was.get("prof", false):
		Play.reliable(ch, rt)  # still that check: a rogue's 9 or lower counts as a 10
	if str(was.get("kind", "check")) == "check":
		Play.least(ch, str(was.get("ab", "")), rt)
	var nd := int(rt.d)
	var total: int = nd + int(was.bonus) - int(was.minus)
	var txt := "d20 (%s) %s %d" % [str(nd) if dice.size() == 1 else "%d, %d" % [int(dice[0]), int(dice[1])], "+" if was.bonus >= 0 else "−", absi(was.bonus)]
	if int(was.minus) > 0:
		txt += " − %d %s" % [int(was.minus), str(was.get("minus_why", "exhaustion"))]
	for p in was.get("plus", []):
		total += int(p[0])
		txt += " + %d %s" % [int(p[0]), str(p[1])]
	var might := ClassPlay.might(ch, str(was.get("kind", "check")), str(was.get("ab", "")))
	txt += " = %d%s" % [total, "  natural 20!" if nd == 20 else ("  natural 1" if nd == 1 else "")]
	if total < might:
		total = might
		txt += "; Indomitable Might: %d, your Strength score" % might
	_dice_said = {"n": total, "what": ": a reroll"}
	var first := "The d20 (%d) rerolled: %d" % [int(was.d), fell]
	if said != "":
		first += " (%s)" % said
	if str(rt.line) != "":
		first += ". " + str(rt.line)
	_toast("Heroic Inspiration", [[first, t.accent], [txt, t.text]], [[str(total), t.accent]])
	# In History, so the DM hears of it (an attack's hit or miss is theirs to call again).
	_log_id = ""
	_check_said("%s, rerolled (Heroic Inspiration)" % title, [txt, total, nd, []])
	_last_d20 = {}
	DiceMoment.d20(get_tree(), ch, _hand, fell, "check")

# …or a damage die: "any die" (SRD 5.2, page 8). The app's own dice only, of the last damage rolled here: the lowest one.
# The DM has the damage already, so the message and History say how much more (or less) it is.
var _last_dmg := {}  # {what, die, dice, sum, gwf, ms}

func _dmg_was(what: String, die: int, dice: Array, sum: int, gwf := "") -> void:
	_last_dmg = {"what": what, "die": die, "dice": dice, "sum": sum, "gwf": gwf, "ms": Time.get_ticks_msec()}

# The die it would take: 0 with no damage rolled in the last 2 minutes, or nothing but the highest.
func _low_dmg() -> int:
	if _last_dmg.is_empty() or Time.get_ticks_msec() - int(_last_dmg.ms) > 120000:
		return 0
	var low := int((_last_dmg.dice as Array).min())
	return low if low < int(_last_dmg.die) else 0

func _heroic_damage() -> void:
	var low := _low_dmg()
	if low <= 0 or not Play.inspiration(ch):
		return
	var was := _last_dmg
	_last_dmg = {}
	var g: Array = Play.gwf_die(randi_range(1, int(was.die)), int(was.die), str(was.gwf))
	_hand.add(int(was.die), int(g[0]))
	var more := int(g[0]) - low
	var total := maxi(0, int(was.sum) + more)
	_dice_rolled(total)
	_status_set("insp", false)
	var said := "the d%d (%d) rerolled: %s" % [int(was.die), low, str(g[1])]
	var now := "the same damage" if more == 0 else "%d %s: %d in all" % [absi(more), "more" if more > 0 else "less", total]
	_toast("Heroic Inspiration", [[said.substr(0, 1).to_upper() + said.substr(1), t.accent], ["%s: %s" % [str(was.what), now], t.text]], [[str(total), dmg_col()]])
	_check_said("%s damage, rerolled (Heroic Inspiration)" % str(was.what), ["%s, %s" % [said, now], total, 0, []])

# Wild Shape: the beasts, from the status menu or the shape's chip (the turn's Action or Bonus
# action list opens them too, and marks it: ui/turn_ui.gd _wild_shape).
func wild_shape() -> void:
	# The status menu under it closes: the beasts are a card of their own.
	for layer in [overlay, pop_layer()]:
		for c in layer.get_children():
			if c is ColorRect:
				c.queue_free()
	WildShape.open(get_tree(), t, ch, _shape_said)

func _shape_said(r: Dictionary) -> void:
	match str(r.get("did", "")):
		"forms":  # 2024's known forms were picked: only saved
			_status_saved()
		"shape":
			var hp: Dictionary = Rules.compute(ch).hitPoints
			_changed()
			_toast("Wild Shape", [["You're a %s" % str(r.get("name", "")), t.text], ["%d temp HP" % int(hp.temp), t.text2]], [["+%d" % int(Play.shape(ch).get("temp", 0)), Color("#6ea0dc")]])
		"leave":
			_changed()
			_toast("Wild Shape", "You're back in your own shape" + ("" if _rules() == "2024" else ": the beast's hit points went with it"), "")

# 2014: the beast's hit points ran out (core/play.gd damage): back in your own shape, said once. So is
# a shape a condition ended (2014 Unconscious, 2024 Incapacitated: _shape_ended_line).
func _shape_dropped_say() -> void:
	var st = ch.get("state")
	if st is Dictionary and str(st.get("shapeDropped", "")) != "":
		var nm := str(st.shapeDropped)
		st.erase("shapeDropped")
		_toast("Wild Shape", "The %s's hit points ran out: you're back in your own shape, and the rest of the damage carried on to yours." % nm, "")
	var se := _shape_ended_line()
	if se != "":
		_toast("Wild Shape", se, "")

# A condition ended your Wild Shape (core/play.gd _shape_ends; Duet's SRD gaps #26): what to say, once
# ("" when it didn't).
func _shape_ended_line() -> String:
	var st = ch.get("state")
	if not (st is Dictionary and st.get("shapeEnded") is Dictionary):
		return ""
	var by := str(st.shapeEnded.get("by", ""))
	st.erase("shapeEnded")
	return "Your Wild Shape ends: you're %s, back in your own shape." % by.to_lower()

# The beast's card (the review, 2026-12-09: there was none): its size, AC, speeds and bodily scores,
# its traits and the attacks that aren't rolls (Multiattack); its attacks are in the Attacks card
# (core/engine.gd puts the beast's there), its hit points as the rules say.
func _shape_info() -> void:
	var shp := Play.shape(ch)
	var bm: Dictionary = load("res://core/monsters.gd").stats(str(shp.get("key", "")), str(shp.get("rules", "")))
	var lines := []
	if not bm.is_empty():
		var ab: Array = bm.get("abilities", [])
		lines.append("%s %s · AC %d · %s" % [str(bm.get("size", "")), str(bm.get("type", "beast")), int(bm.get("ac", 10)), str(bm.get("speed", ""))])
		if ab.size() >= 3:
			lines.append("STR %d · DEX %d · CON %d (your INT, WIS and CHA stay yours)" % [int(ab[0]), int(ab[1]), int(ab[2])])
		for tr in bm.get("traits", []) + (bm.get("actions", []) as Array).filter(func(a): return a is Dictionary and not a.has("hit")):
			if tr is Dictionary:
				lines.append("%s: %s" % [str(tr.get("name", "")), str(tr.get("desc", ""))])
		var atk := (bm.get("actions", []) as Array).filter(func(a): return a is Dictionary and a.has("hit")).map(func(a): return str(a.name))
		if atk.size():
			lines.append("Its %s: in your Attacks card." % " and ".join(atk))
	var hp: Dictionary = s.hitPoints
	if _rules() != "2024":
		lines.append("Its hit points: %d / %d, your temporary HP here. Damage takes them first, and what's left over carries on to yours (%d / %d); heals go to the beast's. Leaving the shape (or a long rest) ends it."
			% [int(hp.temp), int(shp.get("temp", 0)), int(hp.current), int(hp.max)])
	else:
		lines.append("You got temporary HP when you took the shape; they stay when you leave it. A long rest ends the shape.")
	# In a fight both go through the turn (leaving is a bonus action, both years; Duet's SRD gaps #27).
	_info_sheet("Wild Shape: " + str(shp.get("name", "")), FX_COL, "\n".join(lines),
		[["Leave the shape", t.text, func():
			if _through_turn("leave"):
				return
			var nm := str(Play.shape(ch).get("name", ""))
			Play.leave_shape(ch)
			_shape_said({"did": "leave", "name": nm})], ["Another beast", t.accent, func():
			if not _through_turn("shape"):
				wild_shape()]])

func _fx_info(n: String) -> void:
	_info_sheet("Raging" if n == "Rage" else n, FX_COL, Effects.text(ch, n), [["End it", t.text, _status_set.bind("fx:" + n, false)]])

# An item in play (core/item_play.gd): what it does, how long, and End.
func _item_on_info(key: String) -> void:
	var rs := ItemPlay.records(ch).filter(func(r): return str(r.key) == key)
	if rs.is_empty():
		return
	var r: Dictionary = rs[0]
	var tl := ItemPlay.time_line(ch, r, _fight_id(), _fight_round())
	var e := ItemPlay.entry_of(ch, r)
	var off := str(e.get("off", ""))
	var words := ItemPlay.text_of(ch, r) + ("\n\nIt lasts " + tl + "." if tl != "" else "")
	if str(r.kind) == "switch" and off == "bonus":
		words += "\n\nEnding it takes a bonus action: in a fight, use the Bonus list."
	var btns := []
	if str(r.kind) == "feature" and str(r.name) == Channel.Oath.SENSE:  # while it lasts: what has come into reach since?
		for tu in get_tree().get_nodes_in_group("cc_turn_ui"):
			if tu.has_method("sense_ask") and is_same(tu.ch, ch) and _table() != null and _table().role != "":
				btns = [["Ask the DM again", t.accent, func():
					_toast(str(r.name), "The DM has been asked: the answer comes as a note." if tu.sense_ask() else "The DM isn't here now.", "")]]
	_info_sheet(str(r.name), FX_COL, words, btns + [["End it", t.danger, func():
		var said := ItemPlay.end(ch, key)
		_status_saved()
		_changed()
		if said != "":
			_toast(str(r.name), said, "")], ["Keep it", t.text, func(): pass]])

# Switch an item on or off (Status, or the turn's lists: ui/turn_ui.gd). Returns what was said.
func item_switch(id: String, on: bool) -> String:
	var it = Play.item(ch, id)
	if not (it is Dictionary):
		return ""
	var said := ItemPlay.set_switch(ch, it, on, _fight_id(), maxi(0, _fight_round()))
	var oath := ItemPlay.sworn(ch)
	if on and str(oath.get("id", "")) == id and _to_dm():  # the one aimed at
		oath["who"] = str(_table().my_target().get("id", ""))
		said = "%s is your sworn enemy." % str(_table().my_target().get("name", "It"))
	if on and ItemPlay.form(ch, id) != "":
		_rod_form(id)
	if on and str(it.name).begins_with("Carpet of Flying") and ItemPlay.is_on(ch, id):
		_carpet_size(it)
	_status_saved()
	_changed()
	if on and not ItemPlay.is_on(ch, id):  # no charges, no time left, a wait
		_toast(str(it.name), said, "")
		return said
	var e := ItemPlay.switch_entry(ItemPlay.switch_fam(str(it.name)), ItemPlay.year_of(ch))
	_toast(str(it.name), [[str(e.get("text", "")) if on else "Off.", t.text]] + ([[said, t.text2]] if said != "" else []), "")
	if on and str(it.name).begins_with("Robe of Scintillating Colors"):
		_dazzles()
	return said

# Those in the robe's bright light as it starts: a DC 15 Wisdom save each on the DM's card, or Stunned until it ends.
func _dazzles() -> void:
	if not _area_wanted():
		return
	var sp: Dictionary = ItemSpells.power_of("Dazzling Hues", _rules()).merged({"computed": {"dc": 15}})
	var area := Area.of_spell(sp, 0).merged({"title": "Robe of Scintillating Colors · WIS DC 15 or Stunned", "pick": true}, true)
	await _bring_map()
	var place: Dictionary = await AreaPlace.ask(get_tree(), t, area, 0)
	if place.has("skip"):
		place = await MapStill.ask_area(get_tree(), t, ch, area)
	if place.has("origin") and is_inside_tree():
		_send_area(sp, place, 0, "", _sc_how(sp, sp.sc, sp.sc.cond).merged({"save_only": true}))

# Which of the four sizes a Carpet of Flying is: the DM's pick, kept on the carpet (the item's "flies"), so it's asked
# only out of a fight once it's known.
func _carpet_size(it: Dictionary) -> void:
	if it.has("flies") and _table() != null and _table().in_fight():
		return
	var sizes: Dictionary = ItemPlay.CARPETS
	var pick := await _ask_type("Carpet of Flying", sizes.keys(), str(it.get("flies", "")), sizes, "which size?", "Your DM says which it is, or rolls. The bigger it is, the slower.")
	if pick != "":
		it["flies"] = pick
		_changed()

# A Rod of Lordly Might's button: which weapon it becomes (the fiery longsword until that's said).
func _rod_form(id: String) -> void:
	var forms: Dictionary = ItemPlay.switch_entry("Rod of Lordly Might", ItemPlay.year_of(ch)).forms
	var pick := await _ask_type("Rod of Lordly Might", forms.keys(), "", forms, "which button?", "")
	for r in ItemPlay.records(ch):
		if pick != "" and str(r.get("id", "")) == id:
			r["form"] = pick
	_changed()

# Drink a potion that lasts (the item card, or the turn's Bonus or Action list): one is used up and
# its effect is in play (core/item_play.gd). Resistance asks for the type first: the DM's choice.
# Returns false when nothing was drunk.
var drunk := {}  # the last one's record, for the turn's Undo
func drink_item(id: String) -> bool:
	var it = Play.item(ch, id)
	if not (it is Dictionary) or int(U.num(it.get("quantity", 1))) <= 0:
		return false
	var e := ItemPlay.potion_entry(ItemPlay.potion_fam(str(it.name)), ItemPlay.year_of(ch))
	if e.is_empty():
		return false
	var pick := ""
	if e.get("pick", false) and ItemRules.picked(it) == "":
		pick = await _ask_type(str(it.name), ItemRules.PICK_TYPES + ["roll"], "", {"roll": "Roll d10"}, "which type?",
			"Your DM chooses the type, or rolls for it. Tap the one they say.")
		if pick == "":
			return false
		if pick == "roll":
			pick = ItemRules.PICK_TYPES[randi_range(0, 9)]
	var blade = null  # an Oil of Sharpness: the weapon it goes on
	if e.get("weapon", false):
		var called := {}
		for x in U.ag(ch, "items"):
			if x.get("weapon") is Dictionary and str(x.weapon.get("damageType", "")) in ["Slashing", "Piercing"] \
					and (not e.get("for_good", false) or (str(x.weapon.get("attack", "")) != "ranged" and not U.truthy(x.get("magic")))):
				called[str(x.id)] = str(x.name)
		var on := await _ask_type(str(it.name), called.keys(), "", called, "which weapon?", str(e.text))
		blade = Play.item(ch, on) if on != "" else null
		if not (blade is Dictionary):
			return false
	it["quantity"] = int(U.num(it.get("quantity", 1))) - 1
	if e.get("for_good", false):  # 2024: "turning the coated weapon into a +3 Weapon"
		if int(U.num(blade.get("quantity", 1))) > 1:  # one of a stack
			blade["quantity"] = int(blade.quantity) - 1
			blade = Play.item(ch, Play.add_item(ch, blade.duplicate(true).merged({"quantity": 1}, true)))
		blade["name"] = str(blade.name) + ", +3"
		blade["magic"] = true
		blade["modifiers"] = U.ag(blade, "modifiers") + [{"type": "bonus", "subType": "magic", "value": 3}]
		drunk = {}  # (not an earlier potion's: the turn's Undo reads it)
		_changed()
		_toast(str(it.name), "It's a %s now, for good." % str(blade.name), "", 6.0)
		return true
	var r: Dictionary = ItemPlay.drink(ch, it, pick, _fight_id(), maxi(0, _fight_round()), str(blade.id) if blade is Dictionary else "")
	drunk = r.rec
	var lines := [[ItemPlay.text_of(ch, r.rec), t.text]]
	if int(r.temp) > 0:
		lines.append(["You gain %d temporary HP" % int(r.temp) if Play.give_temp(ch, int(r.temp), str(r.rec.key)) else "Your temporary HP are already %d or more: they stay" % int(r.temp), t.accent])
	if str(r.said) != "":
		lines.append([str(r.said), t.text2])
	_status_saved()
	_changed()
	_toast(str(it.name), lines, "", 6.0)
	return true

func _conc_info() -> void:
	var conc := Play.concentration(ch)
	var mk := SrdSpells.mark_of(ch, conc)
	var btns := [["End it", t.text, _status_set.bind("conc", "")]]
	if "mark" in SrdSpells.tags(ch, conc):
		btns.push_front(["Move the mark" if not mk.is_empty() else "Mark someone", t.accent, move_mark])
	var left := ""  # by the DM's game clock
	for r in Clock.left(ch):
		if str(r.what) == "conc":
			left = "%s left of its %s. " % [Clock.left_words(int(r.left)), Clock.long(int(r.s))]
	_info_sheet("Concentrating on " + conc + ((" (%s)" % mk.name) if not mk.is_empty() else ""), t.success,
		left + "It ends if you cast another concentration spell, become incapacitated, or fail the CON save after taking damage (DC 10, or half the damage if higher). Tap − on your hit points and the app asks for the save.",
		btns)

# ---------- the concentration check after damage ----------
# The − button takes 1 at a time, so taps up to 2.5 s apart add up before the check is asked
# (the user, 2026-12-06: a longer wait).

var _conc_dmg := 0
var _conc_pop: Control  # the question on screen: a redraw of the sheet brings it back (rebuild)
var _conc_looked := false  # a save still owed from before the app closed: asked when the sheet opens
var _conc_rolling := false
var _conc_gen := 0  # only the last tap's wait asks

# A tree timer, not a child Timer: every − tap rebuilds the sheet, which frees its children.
# whole: one hit (the DM's damage, a number on the HP pad, the agent's), its own save: "If you
# take damage from multiple sources, such as an arrow and a dragon's breath, you make a separate
# saving throw for each source" (SRD 5.1; 5.2 the same; Duet's SRD check, 2026-12-17). Only the
# − taps, 1 at a time, add up into one.
func _conc_hit(dmg: int, whole := true) -> void:
	if Play.concentration(ch) == "" or not is_inside_tree() or (Play.conc_proof(ch) != "" and int(Rules.compute(ch).hitPoints.current) > 0):
		return
	if whole:
		Play.conc_due_set(ch, Play.conc_due(ch) + [dmg])
	else:
		_conc_dmg += dmg
	_conc_gen += 1
	var gen := _conc_gen
	get_tree().create_timer(2.5).timeout.connect(func():
		if gen == _conc_gen:
			_conc_ask())

func _conc_ask() -> void:
	var hits: Array = Play.conc_due(ch) + ([_conc_dmg] if _conc_dmg > 0 else [])
	_conc_dmg = 0
	var conc := Play.concentration(ch)
	if conc == "" or hits.is_empty():
		return
	if int(Rules.compute(ch).hitPoints.current) <= 0:
		_status_set("conc", "")
		_toast(conc, "%s ends: you dropped to 0 hit points." % conc, "")
		return
	Play.conc_due_set(ch, hits)
	_changed_quiet()  # owed until answered, an app restart or not
	if not _conc_rolling:  # else asked after the ones being rolled now
		_conc_sheet(hits)

# The question for these hits (asked again with the saves left when a roll pad is closed).
func _conc_sheet(hits: Array) -> void:
	var conc := Play.concentration(ch)
	if conc == "" or hits.is_empty() or not is_inside_tree():
		return
	if is_instance_valid(_conc_pop):
		_conc_pop.queue_free()
	var dcs: Array = hits.map(func(n): return Play.concentration_dc(ch, int(n)))
	var bonus := int(s.saves.con.total)
	var said: String
	if hits.size() == 1:
		said = "You took %d damage while keeping %s.\nCON save, DC %d (half the damage, at least 10)." % [int(hits[0]), conc, int(dcs[0])] if int(hits[0]) > 0 else "You're in the sleet while keeping %s.\nCON save, DC %d." % [conc, int(dcs[0])]
	else:
		said = "You took %s damage while keeping %s: a CON save for each hit, DC %s (half its damage, at least 10)." % [
			" and ".join(hits.map(func(n): return str(n) if int(n) > 0 else "the sleet's")), conc, " and ".join(dcs.map(func(n): return str(n)))]
	_conc_pop = _info_sheet("Concentration check", t.success, said,
		[["Roll CON save%s %s" % ["" if hits.size() == 1 else "s", U.signed(bonus)], t.success, _conc_roll.bind(hits, bonus)],
		["Lost it", t.danger, _status_set.bind("conc", "")], ["Kept it", t.text, func():
			Play.conc_due_set(ch, [])
			_status_saved()]])

# hits: one save each (DC half its damage, at least 10), in turn; the first that fails ends it. A roll
# pad closed: the question again for the saves not rolled yet (Codex's review, 2026-12-17: the
# second save was lost), after the ones made.
func _conc_roll(hits: Array, bonus: int) -> void:
	var conc := Play.concentration(ch)
	var list: Array = hits.map(func(n): return Play.concentration_dc(ch, int(n)))
	var lines: Array = []
	var last := 0
	var kept := true
	_conc_rolling = true
	if Play.conc_due(ch).size() < hits.size():
		Play.conc_due_set(ch, hits)
	for k in list.size():
		var dc := int(list[k])
		_must = true
		var r: Array = await _d20("save", "con", bonus, "Concentration save" + ("" if list.size() == 1 else " %d of %d" % [k + 1, list.size()]), "", {"adv": Play.concentration_adv(ch), "dc": dc})
		if not is_inside_tree():
			return  # still owed: the next sheet asks for it
		if r.is_empty():
			_conc_rolling = false
			if k > 0:
				_toast("Concentration save" + ("" if k == 1 else "s"), lines, [[str(last), t.success]])
			_conc_sheet(Play.conc_due(ch))
			return
		await _dice_wait()
		kept = int(r[1]) >= dc
		_check_said("Concentration save", r, {"said": ("keeps %s" if kept else "%s ends") % conc})
		last = int(r[1])
		lines += r[3] + [[r[0], t.text], ["DC %d: %s" % [dc, ("you keep " + conc) if kept else (conc + " ends")], t.success if kept else t.danger]]
		if not kept:
			break
		Play.conc_due_set(ch, Play.conc_due(ch).slice(1))  # this one is made
	_conc_rolling = false
	if not kept:
		_status_set("conc", "")
	else:
		_status_saved()
		_conc_sheet(Play.conc_due(ch))  # hit again meanwhile
	_toast("Concentration save" + ("" if list.size() == 1 else "s"), lines, [[str(last), t.success if kept else t.danger]])

# ---------- portrait ----------

# "Portrait" is reached from a row in the name-tap menu and from a pencil badge on the portrait
# (the user's pick: A plus the badge, so players can see it's there).
# The UI audit's #19, pick C (2026-12-20: mockups/shots/app/ui-audit-19-picture.jpg): one way in at
# a time. With no picture yet, only the "Add a picture" pill by the name (the phone's photos, as
# before) and no badge: a gold + beside a gold pill looked the same and did something else. With a
# picture, the pencil, which opens Portrait at once instead of the whole name menu.
# The user, 2026-12-20, after it: "all of that is supposed to be in that pencil edit button menu"
# (the Portrait row, the theme, the frame, the text size, the dice to come): the pencil opens the
# whole name menu again, as before #19 (the user's pick B); its Portrait row opens Portrait.
# The user, 2026-12-20, after #19: "i thought that it would offer a 'refresh from dnd beyond' if it
# was a linked url, if not, then it would do the file browser". A character brought in by its D&D
# Beyond link (_linked) gets "From D&D Beyond" first, beside Choose a picture: in the pill's small
# menu and in Portrait. One not linked (a PDF, made by hand) goes from the pill to the file browser.

func _portrait_frame(size: float) -> Control:
	var f := K.portrait(str(U.dg(ch, "identity").get("name", "?")), size, t, Portraits.texture(str(ch.get("id", ""))), _frame())
	var holder := Control.new()
	holder.custom_minimum_size = Vector2(size, size) * K.S
	holder.add_child(f)
	holder.add_child(adv_ring(size))
	if _no_picture():
		# No picture yet: "Add a picture" over the portrait's lower edge (the user's pick C, 2026-12-09,
		# had it beside the name, the header no taller; it moved here so the name keeps its row on a
		# narrow phone, 2026-12-20). No badge until a picture is set (the UI audit's #19, pick C).
		var add := K.P({"fill": t.accent, "radius": 9, "border": t.bg.fill, "bw": 1.5}, K.L("Add a picture", t.fb, 11, t.bg.fill2, HORIZONTAL_ALIGNMENT_CENTER), [6, 2, 6, 2])
		add.name = "AddPicture"
		K.on_tap(add, _add_picture)
		add.mouse_filter = Control.MOUSE_FILTER_STOP  # after on_tap: not the portrait's tap as well
		var foot := CenterContainer.new()
		foot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		foot.position = Vector2(-10, size - 20) * K.S
		foot.size = Vector2(size + 20, 22) * K.S
		foot.add_child(add)
		holder.add_child(foot)
		return holder
	# The badge is 22 dp to see; its touch area is 40 dp, and it stops the tap reaching the
	# portrait.
	var b := K.P({"fill": t.card.fill, "radius": 11, "border": Color(t.accent, 0.8), "bw": 1.2},
		K.icon("pencil", t.accent, 11), [5, 5, 5, 5])
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var hit := Control.new()
	hit.name = "PictureBadge"
	hit.custom_minimum_size = Vector2(40, 40) * K.S
	hit.size = hit.custom_minimum_size
	hit.position = Vector2(size - 29, size - 29) * K.S
	b.position = Vector2(9, 9) * K.S
	hit.add_child(b)
	K.on_tap(hit, _menu)  # the whole menu: Portrait first, then the theme and the rest
	hit.mouse_filter = Control.MOUSE_FILTER_STOP
	holder.add_child(hit)
	return holder

# Brought in by its D&D Beyond link (ui/roster.gd's import): the name menu's "Refresh from D&D
# Beyond" asks the same (core/refresh.gd can_refresh: its D&D Beyond id; not the sample). A PDF
# import, or a character made by hand, isn't linked.
func _linked() -> bool:
	return Refresh.can_refresh(ch)

# "Add a picture" (no picture yet): linked, a small menu, From D&D Beyond or Choose a picture; not
# linked, the phone's file browser at once, as before.
func _add_picture() -> void:
	if _linked():
		_portrait_menu(true)
	else:
		_choose_picture(null)

# The Portrait sheet: a large preview, your own picture, D&D Beyond's, the initials. Adding (the
# pill's, for a linked character): only the two ways to get a picture.
func _portrait_menu(adding := false) -> void:
	var v := K.VB(10)
	v.add_child(K.L("Add a picture" if adding else "Portrait", t.fh, 20, t.text))
	var holder := _sheet(v)
	holder.name = "PictureMenu"
	if not adding:
		v.add_child(K.center(_big_portrait()))
	var mode := str(U.dg(ch, "display").get("portrait", ""))
	var rows := []
	# Linked: always on, even when D&D Beyond's is the picture now (it may have changed there, or
	# its download failed). The old picture stays until the new one has come (_picture_from_ddb).
	if _linked():
		rows.append(["From D&D Beyond", "Downloads the picture on the character's D&D Beyond sheet", true, _picture_from_ddb.bind(holder)])
	rows.append(["Choose a picture", "From your phone's photos or files", true, _choose_picture.bind(holder)])
	if not adding:
		# On too with no picture on the device: before 2026-12-20 this row's download never came
		# (_portrait_mode), which left D&D Beyond's as the picture with nothing to show, and the row grey.
		if not _linked() and U.truthy(U.dg(ch, "identity").get("avatarUrl")):  # the sample: no D&D Beyond id
			rows.append(["Use D&D Beyond's picture", "The one on the character's D&D Beyond sheet", mode in ["own", "initials"] or Portraits.texture(str(ch.get("id", ""))) == null, _portrait_mode.bind("", holder)])
		rows.append(["Use the initials", "No picture", mode != "initials", _portrait_mode.bind("initials", holder)])
	# The agent offers a picture with its set_portrait tool (core/agent_tools.gd), Yes or No in Ask:
	# the row opens Ask with a first line typed, only when an agent is set up (#19, pick C; it was a
	# greyed "Coming with the agent link"). A DM's profile has no portrait tool.
	if not adding and AgentLink.set_up() and not load("res://core/table_net.gd").is_dm_profile(ch):
		rows.append(["Ask the agent for a portrait", "Opens Ask with the question typed: send it with ↑ (or add to it). It finds one, you say Yes", true, func(): holder.queue_free(); _ask_portrait()])
	for r in rows:
		var on: bool = r[2]
		# The second line wraps: the narrowest docked panel (340) cut it off (Christmas, 2026-12-20).
		var row := K.HB(10, [K.expand(K.VB(0, [K.L(r[0], t.fb, 16, t.text if on else t.text2), K.L(r[1], t.fb, 12, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})])), K.center_v(K.icon("chevron", t.accent if on else Color(t.text2, 0.4), 14))])
		var p := K.P({"fill": Color(t.accent, 0.06 if on else 0.0), "radius": 10, "border": Color(t.accent, 0.35 if on else 0.12), "bw": 1.0}, row, [12, 8, 10, 8])
		if on and r[3].is_valid():
			K.on_tap(p, r[3])
		v.add_child(p)

# Ask, with a first line in its box for the player to send or add to (what the picture should
# show): nothing goes to the agent until they send it.
func _ask_portrait() -> void:
	_ask_open()
	if not is_instance_valid(_chat) or not is_instance_valid(_chat.field):
		return
	var first := str(U.dg(ch, "identity").get("name", "")).split(" ")[0]
	_chat.field.text = "Find a portrait for %s, a picture from the web that fits the sheet, and offer it to me." % (first if first != "" else "my character")
	_chat.field.caret_column = _chat.field.text.length()

# Long press on an attack or a spell: put it on the rail's quick actions (the sheet folded beside
# the map: a tablet, a laptop, a phone on its side; "(tablet)" went, the UI audit's odd controls,
# row 10), or take it off. Pinned ones come first there, before the most used.
func _pin_menu(key: String, name: String) -> void:
	var v := K.VB(10)
	v.add_child(K.L(name, t.fh, 20, t.text))
	var holder := _sheet(v)
	var on := Play.is_pinned(ch, key)
	var row := K.HB(10, [K.expand(K.VB(0, [K.L("Take it off the rail" if on else "Pin it to the rail", t.fb, 16, t.text),
		K.L("The quick actions beside the map when the sheet is folded", t.fb, 12, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})])),
		K.center_v(K.icon("chevron", t.accent, 14))])
	var p := K.P({"fill": Color(t.accent, 0.06), "radius": 10, "border": Color(t.accent, 0.35), "bw": 1.0}, row, [12, 8, 10, 8])
	K.on_tap(p, func():
		holder.queue_free()
		Play.set_pin(ch, key, not on)
		_changed())
	v.add_child(p)

# No picture for the token: none of its own, none from D&D Beyond to download, and the initials
# not chosen on purpose; a DM's profile has no token (the user's pick A + C, 2026-12-09:
# mockups/shots/app/token-ask-options.jpg).
func _no_picture() -> bool:
	return Portraits.texture(str(ch.get("id", ""))) == null and not U.truthy(U.dg(ch, "identity").get("avatarUrl")) \
		and str(U.dg(ch, "display").get("portrait", "")) != "initials" and not load("res://core/table_net.gd").is_dm_profile(ch)

# Just imported without a picture (ui/roster.gd _add marks it): asked once, when the sheet opens.
# Choose a picture opens the phone's photos or files (_choose_picture: big ones made smaller); at a
# table the picture goes to everyone, the DM too (core/table_net.gd pics).
func _ask_picture() -> void:
	var d := U.dg(ch, "display")
	if not d.get("askPicture", false) and d.get("pictureAsked", false):
		return  # the other sheet of the table view asked already
	_set_display("pictureAsked", true)
	ch.display.erase("askPicture")
	_changed_quiet()
	if not _no_picture() or not is_inside_tree():
		return
	var first := str(U.dg(ch, "identity").get("name", "")).split(" ")[0]
	var v := K.VB(10)
	var big := Control.new()
	big.custom_minimum_size = Vector2(112, 112) * K.S
	big.add_child(_big_portrait())
	var plus := K.P({"fill": t.accent, "radius": 14, "border": t.bg.fill2, "bw": 2.0}, K.icon("plus", t.bg.fill2, 14), [6, 6, 6, 6])
	plus.position = Vector2(84, 84) * K.S
	big.add_child(plus)
	v.add_child(K.center(big))
	v.add_child(K.L("No picture for your token", t.fh, 20, t.text))
	v.add_child(K.L("%s came in without a picture. Would you like to set one? It shows on the map, and the DM and the other players get it too." % first,
		t.fb, 14, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	var row := K.HB(10)
	v.add_child(row)
	var holder := _sheet(v)
	holder.name = "AskPicture"
	row.add_child(K.expand(_button("Not now", t.chip, t.text2, func(): holder.queue_free())))
	row.add_child(K.expand(_button("Choose a picture", {"fill": t.accent, "radius": 12}, t.bg.fill2, _choose_picture.bind(holder))))

# The picture downloaded after the sheet opened (just imported from a link): shown at once, unless
# something is open over the sheet, which a redraw would close; then with the next redraw.
func _portrait_came(id: String, ok: bool) -> void:
	if not ok or id != str(ch.get("id", "")) or not is_inside_tree():
		return
	var br = load("res://ui/back_rule.gd")
	if br.top(get_tree(), self) == null and not br.modal_up(get_tree()):
		rebuild()

func _big_portrait() -> Control:
	return K.portrait(str(U.dg(ch, "identity").get("name", "?")), 112, t, Portraits.texture(str(ch.get("id", ""))), _frame())

func _set_display(key: String, val) -> void:
	if not (ch.get("display") is Dictionary):
		ch["display"] = {}
	ch.display[key] = val

func _portrait_mode(mode: String, holder: Control) -> void:
	holder.queue_free()
	var id := str(ch.get("id", ""))
	if mode == "initials":
		Portraits.remove(id)
	elif mode == "":
		# D&D Beyond's picture again, from the link the character came with (the sample: no D&D Beyond
		# id to ask by). It removed the old picture first and downloaded on a node of the sheet's own,
		# which the redraw just after (_changed) freed with the download in it: the picture was gone
		# and never came (the user, 2026-12-20). Now as From D&D Beyond: the app's own downloader,
		# the old picture kept until the new one is saved; _ddb_pic_came sets it or says why not.
		if _ddb_busy:
			_toast("Portrait", "Still getting the picture…", "")
			return
		var url := str(U.dg(ch, "identity").get("avatarUrl", ""))
		if not url.begins_with("https://"):  # the downloader takes only https
			_toast("Portrait", "The app can't download the picture from that link. Your picture stays as it was.", "", 6.0)
			return
		_toast("Portrait", "Getting the picture from D&D Beyond…", "", 30.0)
		_ddb_download(url)
		return
	_set_display("portrait", mode)
	_changed()

func _choose_picture(holder) -> void:
	if is_instance_valid(holder) and holder is Node:
		holder.queue_free()
	var fd := FileDialog.new()
	fd.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	fd.access = FileDialog.ACCESS_FILESYSTEM
	fd.use_native_dialog = true
	fd.filters = PackedStringArray(["*.png, *.jpg, *.jpeg, *.webp ; Pictures"])
	fd.title = "Choose a portrait"
	add_child(fd)
	fd.file_selected.connect(func(path: String):
		fd.queue_free()
		if Portraits.save_bytes(str(ch.get("id", "")), FileAccess.get_file_as_bytes(path)):
			_set_display("portrait", "own")
			_changed()
		else:
			_toast("Portrait", "That file isn't a picture the app can read (PNG, JPEG or WebP).", ""))
	fd.canceled.connect(fd.queue_free)
	fd.popup_centered_ratio(0.9)

# "From D&D Beyond": the character's D&D Beyond sheet again (core/ddb_fetch.gd, by its id, as the
# list's Refresh), for the picture that's there now (one added or changed since the import), then
# that picture through the app's own downloader, as the import does (ui/roster.gd _get_portrait).
# The old picture stays until the new one is saved: offline, or with no picture there, nothing
# changes and a toast says so. Only the picture: the rest of the sheet is the list's Refresh.
var ddb_fetch: Node = null  # core/ddb_fetch.gd, made on first use, kept through redraws; a check puts its own
var _ddb_busy := false
var _ddb_url := ""  # the picture on its way from D&D Beyond, or ""

func _picture_from_ddb(holder) -> void:
	if is_instance_valid(holder) and holder is Node:
		holder.queue_free()
	if _ddb_busy:
		_toast("Portrait", "Still getting the picture…", "")
		return
	if not is_instance_valid(ddb_fetch):
		ddb_fetch = DdbFetch.new()
	if ddb_fetch.get_parent() == null:
		add_child(ddb_fetch)
	if not ddb_fetch.finished.is_connected(_ddb_came):
		ddb_fetch.finished.connect(_ddb_came)
	_ddb_busy = true
	_toast("Portrait", "Getting the picture from D&D Beyond…", "", 30.0)
	var sid = U.dg(ch, "meta").get("sourceId")  # a saved file reads it back as a float
	ddb_fetch.fetch(str(int(sid)) if (sid is float or sid is int) else str(sid))

func _ddb_came(character: Dictionary, err: String) -> void:
	if err != "":
		_ddb_busy = false
		_toast("Portrait", "%s Your picture stays as it was." % err, "", 6.0)
		return
	var url = U.dg(character, "identity").get("avatarUrl")
	_ddb_url = str(url) if U.truthy(url) else ""
	if not _ddb_url.begins_with("https://"):  # the downloader takes only https
		_ddb_busy = false
		_ddb_url = ""
		var first := str(U.dg(ch, "identity").get("name", "")).split(" ")[0]
		_toast("Portrait", "There's no picture on %s's D&D Beyond sheet. Your picture stays as it was." % first, "", 6.0)
		return
	_ddb_download(_ddb_url)

# The picture at this link through the app's own downloader (core/portraits.gd downloads): it sits
# under the root, so the sheet's redraw can't cut it off, and it writes over the old picture only
# once the new one has come whole and is a picture. Also "Use D&D Beyond's picture" (_portrait_mode).
func _ddb_download(url: String) -> void:
	_ddb_busy = true
	_ddb_url = url
	Portraits.ddb_then(str(ch.get("id", "")), url, storage)  # set where it lands: this sheet may be closed by then
	var dl := Portraits.downloads(get_tree())
	if not dl.finished.is_connected(_ddb_pic_came):
		dl.finished.connect(_ddb_pic_came)  # a method: it lets go when the sheet goes
	dl.fetch(str(ch.get("id", "")), _ddb_url)

func _ddb_pic_came(id: String, ok: bool) -> void:
	if id != str(ch.get("id", "")) or _ddb_url == "":
		return
	var url := _ddb_url
	_ddb_url = ""
	_ddb_busy = false
	if not ok:
		_toast("Portrait", "Couldn't download the picture from D&D Beyond. Check the internet connection and try again. Your picture stays as it was.", "", 6.0)
		return
	Portraits.mark_ddb(ch, url)  # the downloader did too (ddb_picture_on); a check's fake one doesn't
	# Saved; redrawn unless something is open over the sheet, which a redraw would close (as
	# _portrait_came): then with the next redraw.
	var br = load("res://ui/back_rule.gd")
	if br.top(get_tree(), self) == null and not br.modal_up(get_tree()):
		_changed()
	else:
		_changed_quiet()
		play_changed.emit()
	_toast("Portrait", "The picture from D&D Beyond is on.", "")

# The picture from D&D Beyond landed (core/portraits.gd _ddb_on, which saved it in the file): this
# sheet's copy says so too, or its next save would write the old "own" or "initials" back. The
# redraw is _portrait_came's.
func ddb_picture_on(id: String, url: String) -> void:
	if id == str(ch.get("id", "")):
		Portraits.mark_ddb(ch, url)

# "School of Evocation" → "Evocation", so the header line keeps the rules year on a phone.
# The header's line in full (the user's pick D): the rules, the species, each class with its
# subclass, the character's level.
func _who_card() -> void:
	var id := U.dg(ch, "identity")
	var lines := ["Rules: %s (%s)" % [Edition.of(ch), "SRD 5.2" if Edition.of(ch) == "2024" else "SRD 5.1"], "Species: %s" % _species(id)]
	var lv := 0
	for c in U.ag(ch, "classes"):
		lv += int(U.num(c.get("level")))
		lines.append("%s %d%s" % [c.get("name"), int(U.num(c.get("level"))), (": " + str(c.subclass)) if U.truthy(c.get("subclass")) else ""])
	lines.append("Character level %d" % lv)
	if str(U.orv(id.get("background"), "")) != "":
		lines.append("Background: %s" % str(id.background))
	var al := str(U.orv(id.get("alignment"), ""))
	if al != "":
		lines.append("Alignment: %s" % al)
	_info_sheet(str(id.get("name", "?")), t.accent, "\n".join(lines), [["Alignment", t.accent, _alignment_pick], ["Close", t.text, func(): pass]])

# One of the nine, or none: a character brought in, or made before the app asked (ui/make_quick.gd _alignment_win).
func _alignment_pick() -> void:
	var words := {}
	for n in Maker.ALIGNMENTS:
		words[n] = n
	var got := await _ask_type(str(U.dg(ch, "identity").get("name", "")), Maker.ALIGNMENTS.keys(), str(U.orv(U.dg(ch, "identity").get("alignment"), "")), words, "which alignment?", "What they're like. An evil one? Ask your DM first.")
	if got != "" and ch.get("identity") is Dictionary:
		if not ch.identity.has("alignWas"):  # what D&D Beyond said, for a Refresh (core/refresh.gd)
			ch.identity["alignWas"] = str(U.orv(ch.identity.get("alignment"), ""))
		ch.identity["alignment"] = got
		_changed()

static func short_subclass(name: String) -> String:
	for pre in ["The ", "School of ", "Path of the ", "Path of ", "College of ", "Circle of the ", "Circle of ", "Oath of the ", "Oath of ", "Way of the ", "Way of "]:
		if name.begins_with(pre):
			return name.trim_prefix(pre)
	return name.trim_suffix(" Domain")

func _species(id: Dictionary) -> String:
	var sp := str(U.orv(id.get("species"), ""))
	return sp.replace(" (Variant)", "")

# ---------- Sheet tab ----------

func _page_sheet(page: VBoxContainer) -> void:
	page.add_child(_hp_card())
	page.add_child(_status_row())
	page.add_child(_chips())
	page.add_child(_abilities())
	var tr := _trackers_card()
	if tr:
		page.add_child(tr)
	_atk_box = K.VB(0, [_attacks_card()])
	page.add_child(_atk_box)

# An arrow picked, or the last one of its kind shot: this card alone made again (what a hit asks may be up).
var _atk_box: Control

func _attacks_again() -> void:
	s = Rules.compute(ch)
	if is_instance_valid(_atk_box) and _atk_box.is_inside_tree():
		for c in _atk_box.get_children():
			_atk_box.remove_child(c)
			c.queue_free()
		_atk_box.add_child(_attacks_card())
		_refresh_locks()
	_status_saved()

# While your own dice roll, the card keeps the hit points it showed, so a heal isn't given away before
# they land (the user's test, 2026-12-21); then this card alone is made again.
var _hp_seen := {}  # {current, temp}: what it shows
var _hp_waits := false

func _hp_held(hp: Dictionary) -> Dictionary:
	var now := {"current": int(hp.current), "temp": int(hp.temp)}
	if (_hand.due.is_empty() and not _hand.rolling()) or _hp_seen.is_empty() or _hp_seen == now:
		_hp_seen = now
		return hp
	if not _hp_waits:
		_hp_waits = true
		_hp_land.call_deferred()
	return hp.merged(_hp_seen, true)

func _hp_land() -> void:
	_dice_go()
	_hand.then(func():
		_hp_waits = false
		_hp_seen = {}
		var old := find_child("HpCard", true, false) if is_inside_tree() else null
		if old == null or old.is_queued_for_deletion():
			return
		var at := old.get_parent()
		var i := old.get_index()
		old.name = "HpCardWas"
		at.remove_child(old)
		old.queue_free()
		var card := _hp_card()
		at.add_child(card)
		at.move_child(card, i))

func _hp_card() -> Control:
	var hp: Dictionary = _hp_held(s.hitPoints)
	var hpnum := K.HB(4, [K.L(str(hp.current), t.fn, 40, t.text), K.center_v(K.L("/ %d" % hp.max, t.fn, 20, t.text2))])
	if hp.temp > 0:
		hpnum.add_child(K.center_v(K.P({"fill": Color(t.success, 0.18), "radius": 8}, K.L("+%d temp" % hp.temp, t.fb, 13, t.success), [8, 2, 8, 2])))
	var info := "Temp %d  ·  Hit dice %s" % [hp.temp, Play.hit_dice_text(ch)]
	if Play.back_minus(ch) > 0:
		info += "  ·  −%d on d20 rolls (back from the dead)" % Play.back_minus(ch)
	if Play.hp_cuts(ch).size():
		info += "  ·  maximum down %d%s" % [Play.hp_cut_all(ch), " until a long rest" if Play.hp_cuts(ch).all(func(x): return not U.truthy(x.get("stay"))) else ""]
	var dstate: String = Play.death_state(ch) if (int(hp.current) <= 0 and int(hp.max) > 0) or Play.exhaustion(ch) >= 6 else ""  # Exhaustion 6: dead
	var label := K.L("HIT POINTS" + ({"down": " · DOWN", "stable": " · STABLE", "dead": " · DEAD"}.get(dstate, "")), t.fb, 11, t.text2 if dstate == "" else (t.success if dstate == "stable" else t.danger))
	var col := K.VB(4, [label, hpnum,
		K.bar(float(hp.current) / maxf(1, hp.max), Color(t.text2, 0.2), t.danger, 8), K.L(info, t.fb, 12, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})])
	# The line wraps: a multiclass's hit dice ("4 of 4 d8, 3 of 3 d12") made the card wider than the
	# narrowest panel (400), pushing its − and + off the side (the render, 2026-12-21).

	# A tap: the HP pad (Damage, Heal, Temp HP; the user's pick A, 2026-12-09); hold or right-click:
	# where the maximum comes from, as on the other numbers.
	col.name = "HpNumbers"
	K.on_tap(col, func(): HpPad.open(get_tree(), t, ch, _hp_pad_done))
	K.on_hold(col, _breakdown.bind("Hit points", "%d max" % hp.max, hp.parts))
	var minus := K.P(t.round_btn_red, K.L("−", t.fn, 28, t.danger, HORIZONTAL_ALIGNMENT_CENTER), 0)
	minus.custom_minimum_size = Vector2(52, 52) * K.S
	var plus := K.P(t.round_btn_green, K.L("+", t.fn, 28, t.success, HORIZONTAL_ALIGNMENT_CENTER), 0)
	plus.custom_minimum_size = Vector2(52, 52) * K.S
	K.on_tap(minus, _hp_step.bind(-1))
	K.on_tap(plus, _hp_step.bind(1))
	var inner: Control = K.HB(10, [K.expand(col), K.center_v(minus), K.center_v(plus)])
	K.tour(inner, "hp")
	if dstate != "":
		inner = K.VB(8, [inner, _death_row(dstate)])  # its own line: a phone is too narrow beside the buttons
		if dstate != "down":
			inner.add_child(K.L(DeathSaves.after_text(dstate), t.fb, 12, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	var card := _hl(K.P(t.card, inner, [16, 12, 12, 12]), ["HP", "Temp HP"])
	card.name = "HpCard"
	return card

# Down at 0 HP (the user's pick, 2026-12-07, C): the death saves on the Hit Points card. A tap on
# a circle fixes a mistake (it fills up to that one, or empties the last one); Roll rolls one.
func _death_row(state: String) -> Control:
	var ds: Dictionary = Play.death_saves(ch)
	var tap := func(kind: String, i: int):
		var cur: Dictionary = Play.death_saves(ch)
		var n := int(cur[kind])
		var to := i if n == i + 1 else i + 1
		if kind == "success":
			Play.set_death_saves(ch, to, int(cur.fail))
		else:
			Play.set_death_saves(ch, int(cur.success), to)
		_changed()
	var row := K.HB(10, [K.center_v(K.L("Death saves", t.fb, 12, t.text2)), K.center_v(DeathSaves.pips(t, int(ds.success), int(ds.fail), 20.0, tap))])
	if state == "down":
		var b := K.P({"fill": t.danger, "radius": 10}, K.L("Roll", t.fb, 14, t.bg.fill2, HORIZONTAL_ALIGNMENT_CENTER), [14, 4, 14, 4])
		K.on_tap(b, _roll_death)
		b.mouse_filter = Control.MOUSE_FILTER_STOP
		row.add_child(K.center_v(b))
	return row

func _roll_death() -> void:
	var r: Dictionary = await DeathSaves.roll(get_tree(), t, ch, RollPad.real_dice(), _changed)
	if r.is_empty():
		return
	var said := str(r.get("said", ""))
	var good := said.begins_with("a success") or said.begins_with("up")
	var lines := [[said.substr(0, 1).to_upper() + said.substr(1), t.success if good else t.danger]]
	if str(r.get("state", "")) == "down":
		lines.append(["Still at 0 HP and unconscious", t.text2])
	_toast("Death save%s" % (" (your die)" if r.get("real", false) else ""), lines, [[str(int(r.get("d", 0))), t.success if good else t.danger]])

# What the HP pad gave (ui/hp_pad.gd): r = {mode: damage|heal|temp, n, type, text (a roll)}.
func _hp_pad_done(r: Dictionary) -> void:
	var n := int(r.get("n", 0))
	var rolled := str(r.get("text", ""))
	var lines := []
	if (r.get("dice", []) as Array).size():
		_show_dice(r.dice, {}, {"n": n, "what": {"heal": ": healing", "temp": ": temporary hit points"}.get(str(r.get("mode", "")), " damage")})
	if rolled != "":
		lines.append(["%s = %d" % [rolled, n], t.text2])
	match str(r.get("mode", "")):
		"damage":
			var ty := str(r.get("type", ""))
			var less := Play.resisted(ch, n, ty, _table())
			var a: Array = Play.after_defenses(ch, n - less, ty, false, false, {"unsure": true})
			if less > 0:
				a[1] = "Resistance: %d less" % less + ("; " + str(a[1]) if str(a[1]) != "" else "")
			var taken := int(a[0])
			var hp0 := int(Rules.compute(ch).hitPoints.current)
			var mx := int(Rules.compute(ch).hitPoints.max)
			var temp0 := int(Rules.compute(ch).hitPoints.temp)
			var fails0 := int(Play.death_saves(ch).fail)
			Play.damage(ch, taken)
			_wake_me(taken)
			if _table() != null:
				_table().bond_hurt(taken)  # Warding Bond's caster takes it too
			# Relentless Endurance and the like at 0 HP, as for the DM's hits (core/table_net.gd take_hit).
			# Killed outright counts only what got past the temporary HP (core/play.gd damage).
			if hp0 > 0 and int(Rules.compute(ch).hitPoints.current) <= 0 and taken - temp0 - hp0 < mx:
				var z: Dictionary = Play.zero_hp(ch)
				if str(z.said) != "":
					lines.append([str(z.said), t.accent if z.up else t.danger])
			if str(a[1]) != "":
				lines.append(["%s%s: %d taken" % [str(a[1]).substr(0, 1).to_upper(), str(a[1]).substr(1), taken], t.text])
			var hp: Dictionary = Rules.compute(ch).hitPoints
			if ch.get("state") is Dictionary and str(ch.state.get("shapeDropped", "")) != "":
				lines.append(["The %s's hit points ran out: you're yourself again" % str(ch.state.shapeDropped), t.accent])
				ch.state.erase("shapeDropped")
			var se := _shape_ended_line()  # down at 0 HP in a shape (core/play.gd _go_down)
			if se != "":
				lines.append([se, t.accent])
			lines.append(["Now %d / %d HP%s" % [int(hp.current), int(hp.max), (" · %d temp" % int(hp.temp)) if int(hp.temp) > 0 else ""], t.text])
			# At a table, a line in its history (the DM sees it, and can Undo it).
			var net = _table()
			if net != null:
				net.hurt_said({"dmg": n, "type": ty, "taken": taken, "note": str(a[1]), "hp_lost": hp0 - int(hp.current), "temp_lost": temp0 - int(hp.temp),
					"fails": maxi(0, int(Play.death_saves(ch).fail) - fails0) if hp0 <= 0 else 0, "hp": int(hp.current), "hp_max": int(hp.max),
					"down": int(hp.current) <= 0, "dead": Play.death_state(ch) == "dead"})
			_changed()
			if taken > 0:
				_conc_hit(taken)
			_toast("Damage" + ((" · " + ty) if ty != "" else ""), lines, [["−%d" % taken, t.danger]])
		"heal":
			var net = _table()
			var g: Dictionary = HealTo.give(net, ch, {"kind": "me"}, n, "Healing")
			lines.append([str(g.get("line", "")), t.text])
			_changed()
			_toast("Healing", lines, [["+%d" % int(g.get("healed", n)), t.success]])
		"temp":
			var had := int(Rules.compute(ch).hitPoints.temp)
			var up := Play.give_temp(ch, n)
			lines.append(["Temp HP %d" % n if up else "You had %d temp HP: the higher stays" % had, t.text])
			if up and had > 0:
				lines.append(["They don't add up: %d replaced %d" % [n, had], t.text2])
			_changed()
			_toast("Temp HP", lines, [["%d" % (n if up else had), t.success]])

var _minus_burst := {}  # the last − tap: {at} (ms)

func _hp_step(d: int) -> void:
	var c0: Dictionary = Rules.compute(ch).hitPoints
	if d > 0 and Play.heal_blocked(ch) != "":
		_toast("Healing", Play.heal_blocked(ch), "")
		return
	if d < 0:
		# Taps less than 8 s apart are one hit (as their history line is): at 0 HP, one failed death
		# save for them, not one a tap (Duet's code check, 2026-12-17: three taps for one hit killed).
		var now := Time.get_ticks_msec()
		var same: bool = not _minus_burst.is_empty() and now - int(_minus_burst.at) < 8000
		var ds0 := Play.death_saves(ch)
		Play.damage(ch, -d)
		_wake_me(-d)
		if _table() != null:
			_table().bond_hurt(-d)
		if same:
			Play.set_death_saves(ch, int(ds0.success), int(ds0.fail))
		_minus_burst = {"at": now}
		_conc_hit(-d, false)  # taps add up
	else:
		Play.heal(ch, d)
	_step_said(d, int(c0.current), int(c0.temp))
	_changed()

# The − and + taps at a table: a line in its history (the review, 2026-12-09: only the pad's damage
# had one), taps of the same kind less than 8 s apart adding up to one line ("−4", not four "−1"s).
var _step := {}  # {id, kind, n, hp_lost, temp_lost, got, at}
func _step_said(d: int, hp0: int, temp0: int) -> void:
	var net = _table()
	if net == null or str(net.role) == "":
		return
	var kind := "hit" if d < 0 else "heal"
	var now := Time.get_ticks_msec()
	var e: Dictionary = net.log_entry(str(_step.get("id", ""))) if not _step.is_empty() else {}
	if _step.is_empty() or str(_step.kind) != kind or now - int(_step.at) > 8000 or e.is_empty() or e.get("undone", false):
		_step = {"id": "", "kind": kind, "n": 0, "hp_lost": 0, "temp_lost": 0, "got": 0}
	var hp: Dictionary = Rules.compute(ch).hitPoints
	_step.n += absi(d)
	_step.at = now
	if kind == "hit":
		_step.hp_lost += hp0 - int(hp.current)
		_step.temp_lost += temp0 - int(hp.temp)
		_step.id = net.hurt_said({"id": _step.id, "dmg": _step.n, "type": "", "taken": _step.n, "note": "", "hp_lost": _step.hp_lost, "temp_lost": _step.temp_lost,
			"hp": int(hp.current), "hp_max": int(hp.max), "down": int(hp.current) <= 0, "dead": Play.death_state(ch) == "dead"})
	else:
		_step.got += int(hp.current) - hp0
		if str(_step.id) == "":
			_step.id = net.heal_said("+ on the sheet", _step.n, int(hp.current), int(hp.max), _step.got)
		else:
			net.log_put({"id": _step.id, "k": "heal", "n": _step.n, "got": _step.got, "hp": int(hp.current), "hp_max": int(hp.max)})

func _chips() -> Control:
	var walk = s.speeds.filter(func(x): return x.type == "walk")
	var fly = s.speeds.filter(func(x): return x.type == "fly") if walk.is_empty() else []  # only that: Gaseous Form
	var chips := [["AC", str(s.armorClass.total), "Armor class", s.armorClass.parts],
		["INIT", U.signed(s.initiative.total), "Initiative", s.initiative.parts],
		["FLY" if fly.size() else "SPEED", str((walk + fly)[0].value if (walk + fly).size() else 0), "Speed", _speed_parts()],
		["PROF", U.signed(s.profBonus), "Proficiency bonus", [{"label": "Character level %d" % s.level, "value": s.profBonus}]]]
	if s.casting.size() > 0:
		var cst: Dictionary = s.casting[0]
		var am: int = s.abilities[cst.ability].mod
		var ab: String = Rules.SHORT[cst.ability]
		var innate := int(cst.has("advFrom"))  # Innate Sorcery on (core/engine.gd)
		var dc_parts := [{"label": "Base", "value": 8, "plain": true}, {"label": "Proficiency", "value": s.profBonus}, {"label": ab + " modifier", "value": am}]
		if innate:
			dc_parts.append({"label": "Innate Sorcery", "value": 1})
		var dc_more: int = int(cst.dc) - 8 - int(s.profBonus) - am - innate  # a Wand of the War Mage and the like
		if dc_more != 0:
			dc_parts.append({"label": "Items and features", "value": dc_more})
		var atk_parts := [{"label": "Proficiency", "value": s.profBonus}, {"label": ab + " modifier", "value": am}]
		var atk_more: int = int(cst.attack) - int(s.profBonus) - am
		if atk_more != 0:
			atk_parts.append({"label": "Items and features", "value": atk_more})
		chips.append(["SPELL DC", str(cst.dc), "Spell save DC (%s)" % cst.className, dc_parts])
		chips.append(["SPELL", U.signed(cst.attack), "Spell attack (%s)" % cst.className, atk_parts])
	var row := K.HB(6)
	for c in chips:
		var pc := K.P(t.chip, K.VB(0, [K.L(c[0], t.fb, 10, t.text2, HORIZONTAL_ALIGNMENT_CENTER), K.L(c[1], t.fn, 21, t.text, HORIZONTAL_ALIGNMENT_CENTER)]), [2, 7, 2, 7])
		pc.add_child(K.corner_dot(Color(t.accent, 0.8)))
		# Initiative rolls on a tap; every chip shows its breakdown when held (or right-clicked). The
		# rest have nothing to roll, so a tap shows it too. SPELL rolled a bare spell attack on a tap,
		# tied to no spell (no slot, no damage, nothing sent), rarely the right tap: now its tap shows
		# the breakdown too, with that roll as a button in it, for a spell the app doesn't know (the
		# UI audit's odd controls, 2026-12-20: mockups/shots/app/ui-audit-odd-controls.jpg, row 5).
		var more := [["Roll a spell attack anyway", _roll_check.bind("Spell attack", int(s.casting[0].attack), "attack", "", {"adv": s.casting[0].get("advFrom", [])})]] if c[0] == "SPELL" else []
		var show := _breakdown.bind(c[2], c[1], c[3], more)
		match c[0]:
			"INIT": K.on_tap(pc, _roll_check.bind("Initiative", int(s.initiative.total), "init", "dex", {"adv": s.initiative.get("advFrom", [])}))  # Feral Instinct, Alert…: as the turn order's call rolls it
			_: K.on_tap(pc, show)
		K.on_hold(pc, show)
		if c[0] == "AC":
			_hl(pc, ["AC"])
		row.add_child(K.expand(pc))
	return row

func _speed_parts() -> Array:
	var out := []
	for sp in s.speeds:
		out.append({"label": str(sp.type).capitalize(), "value": "%d ft." % sp.value, "plain": true})
		# What it comes from, where something changes it (core/engine.gd speedParts); a beast's or a steed's isn't made of it.
		var parts: Array = s.get("speedParts", {}).get(str(sp.type), [])
		if parts.size() > 1 and parts.reduce(func(n, p): return n + int(p.value), 0) == int(sp.value):
			for k in parts.size():
				out.append({"label": " ·  " + str(parts[k].label), "value": "%d ft." % int(parts[k].value) if k == 0 else "%s ft." % U.signed(int(parts[k].value))})
	var j: Dictionary = Play.jumps(ch, s)
	out.append({"label": "Long jump · standing %d ft." % j.long0, "value": "%d ft." % j.long})
	out.append({"label": "High jump · standing %d ft." % j.high0, "value": "%d ft." % j.high})
	if j.leap != "":
		out.append({"label": "%s: once a turn, for 10 ft. of movement" % j.leap, "value": "30 ft."})
	for w in j.why:
		out.append({"label": "Jumps: %s" % w[0], "value": str(w[1])})
	out.append({"label": "A jump: after 10 ft. on foot. Each foot of it is a foot of your movement.", "value": ""})
	return out

func _abilities() -> Control:
	var row := K.HB(6)
	for a in Rules.ABILS:
		var ab: Dictionary = s.abilities[a]
		var sv: Dictionary = s.saves[a]
		var prof: bool = sv.get("prof", false)
		var save := K.HB(3, [K.L("save " + U.signed(sv.total), t.fb, 11, t.accent if prof else t.text2)])
		save.alignment = BoxContainer.ALIGNMENT_CENTER
		if prof:
			save.add_child(K.center_v(K.icon("dot", t.accent, 7)))
		# A tap on the save line rolls the saving throw (its own touch area, the card's width).
		var save_hit := K.P({"fill": Color(t.accent, 0.07), "radius": 6}, save, [0, 4, 0, 4])
		K.on_tap(save_hit, _roll_check.bind(Rules.FULL[a].capitalize() + " saving throw", int(sv.total), "save", a))
		K.on_hold(save_hit, _ability_breakdown.bind(a))
		save_hit.mouse_filter = Control.MOUSE_FILTER_STOP
		var col := K.VB(0, [K.L(Rules.SHORT[a], t.fb, 11, t.accent, HORIZONTAL_ALIGNMENT_CENTER), K.L(U.signed(ab.mod), t.fn, 24, t.text, HORIZONTAL_ALIGNMENT_CENTER),
			K.L(str(ab.score), t.fn, 13, t.text2, HORIZONTAL_ALIGNMENT_CENTER), K.gap(2), save_hit])
		var pc := K.P(t.abil_card_prof if prof else t.abil_card, col, [3, 8, 3, 6])
		# Tap: an ability check. Hold (or right-click): the breakdown.
		K.on_tap(pc, _roll_check.bind(Rules.FULL[a].capitalize() + " check", int(s.checks[a].total), "check", a))  # 2014 Jack of All Trades too (core/engine.gd _ability_check)
		K.on_hold(pc, _ability_breakdown.bind(a))
		row.add_child(K.expand(pc))
	var hint := K.L("Tap to roll · hold or right-click for the details", t.fb, 11, Color(t.text2, 0.8), HORIZONTAL_ALIGNMENT_CENTER)
	K.tour(row, "abilities")
	return K.VB(4, [row, hint])

func _trackers_card() -> Control:
	var trs: Array = Play.trackers(ch)
	if trs.is_empty():
		return null
	var g := GridContainer.new()
	g.columns = 3
	g.mouse_filter = Control.MOUSE_FILTER_PASS
	g.add_theme_constant_override("h_separation", int(10 * K.S))
	g.add_theme_constant_override("v_separation", int(12 * K.S))
	for tr in trs:
		var left: int = tr.max - tr.used
		var on: Color = t.success if tr.kind == "resource" else t.accent
		var reset: String = {"short": "short rest", "long": "long rest", "dawn": "dawn"}.get(tr.reset, "")
		var col := K.VB(4, [K.L(str(tr.name).to_upper(), t.fb, 10, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"clip": true})])
		if tr.max <= 8:
			var r := 7.0 if tr.max <= 5 else 5.0
			# One shape per kind, everywhere (the UI audit's #22, pick B, 2026-12-20: mockups/shots/app/
			# ui-audit-22-uses.jpg): diamonds for spells (slots, a spell's own uses, as on the Spells tab
			# and an item's charges on Gear), circles for a feature's uses (here, the Features tab, the
			# turn strip). The slots here were circles.
			var p := K.pips(tr.max, left, on, on, r, "circle" if tr.kind == "resource" else "diamond")
			p.gui_input.connect(_pip_input.bind(p, tr, r))
			col.add_child(p)
		else:
			col.add_child(K.L("%d / %d" % [left, tr.max] if tr.max < 1000 else "Unlimited", t.fn, 18, t.text))  # (a 2014 barbarian 20's Rage)
		col.add_child(K.L("%d of %d%s" % [left, tr.max, (" · " + reset) if reset != "" else ""] if tr.max < 1000 else "", t.fb, 11, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"clip": true}))
		if tr.kind == "resource" and LayHands.is_name(str(tr.name)):
			col.add_child(K.HB(0, [_hands_chip()]))
		elif tr.kind == "resource" and Channel.opens(ch, str(tr.key)) != "":
			col.add_child(K.HB(0, [_hands_chip("channel", "ChannelUse", "Use ›", Channel.opens(ch, str(tr.key)))]))
		elif tr.kind == "resource" and str(tr.name) == "Bardic Inspiration" and not ClassPlay.font(ch).is_empty():
			col.add_child(K.HB(0, [_font_chip()]))
		elif tr.kind == "resource" and str(ClassPlay.cunning(ch).get("res", "")) == str(tr.key):
			col.add_child(K.HB(0, [_cunning_chip()]))
		elif tr.kind == "resource":
			var trade := _slots_chip(str(tr.name), str(tr.key))
			if trade != null:
				col.add_child(K.HB(0, [trade]))
		g.add_child(_hl(K.expand(col), [str(tr.name)]))
	return K.P(t.card, g, [14, 10, 10, 10])

# Lay on Hands' way in from the sheet (ui/turn_ui.gd lay_hands: in a fight it goes through the turn).
# Its counter could only be counted down (the user's list, 2026-12-22).
# fn: the turn bar's (Channel Divinity's is "channel", what: what its window opens at).
func _hands_chip(fn := "lay_hands", nm := "HandsUse", word := "Use ›", what := "") -> Control:
	var b := K.P(t.roll_btn, K.L(word, t.fb, 14, t.accent, HORIZONTAL_ALIGNMENT_CENTER), [12, 5, 12, 5])
	b.name = nm
	K.on_tap(b, func():
		for tu in get_tree().get_nodes_in_group("cc_turn_ui"):
			if tu.has_method(fn):
				tu.callv(fn, [what] if what != "" else [])
				return)
	return b

# The way into ui/slots_back.gd by a counter or a feature (core/slots_back.gd): Arcane or Natural Recovery with a
# spent slot to get back, a sorcerer's points, a 2024 druid's Wild Shape with something to trade. null for others.
func _slots_chip(name: String, key := "") -> Control:
	if Breath.is_name(name) and not Breath.of(ch, s).is_empty():
		var bb := K.P(t.roll_btn, K.L("Use ›", t.fb, 14, t.accent, HORIZONTAL_ALIGNMENT_CENTER), [12, 5, 12, 5])
		bb.name = "BreathUse"
		K.on_tap(bb, breathe)
		return bb
	for x in feature_acts():
		if str(x.on) == name:
			var fb := K.P(t.roll_btn, K.L("Use ›", t.fb, 14, t.accent, HORIZONTAL_ALIGNMENT_CENTER), [12, 5, 12, 5])
			fb.name = "FeatureUse"
			K.on_tap(fb, x.go)
			return fb
	if SlotsBack.RECOVER.has(name):
		if SlotsBack.recovery(ch, name).is_empty():
			return null
		var b := K.P(t.roll_btn, K.L("Slots back ›", t.fb, 14, t.accent, HORIZONTAL_ALIGNMENT_CENTER), [12, 5, 12, 5])
		b.name = "SlotsBackUse"
		K.on_tap(b, func(): _slots_back(name))
		return b
	var font := name.begins_with("Font of Magic") or name.begins_with("Flexible Casting")
	if font or (key != "" and str(SlotsBack.Bonus.sorcery(ch).get("key", "")) == key):
		return _hands_chip("font_magic", "FontMagicUse", "Trade ›") if not SlotsBack.magic(ch).is_empty() else null
	if (name in ["Wild Resurgence", "Archdruid"] or (key != "" and Play.wild_key(ch) == key)) and SlotsBack.wild_any(ch):
		return _hands_chip("wild_trade", "WildTradeUse", "Trade ›")
	return null

# Arcane Recovery or Natural Recovery: which slots come back.
func _slots_back(name: String) -> void:
	var net = _table()
	if net != null and net.role != "" and net.in_fight():
		_toast(name, "It comes as you finish a short rest: not during a fight.", "")
		return
	var r: Dictionary = await load("res://ui/slots_back.gd").ask(get_tree(), t, ch, name)
	if r.get("cancel", false) or not is_inside_tree():
		return
	var said := SlotsBack.recover(ch, name, r.picked)
	if said != "":
		_changed()
	_toast(name, [[said if said != "" else "Not done: your slots have changed. Try again.", t.text]], "")

# What a rest leaves to ask, one after the other: a Fiend warlock's damage type, a 2024 Hunter's options, then the slots a
# short one brings.
func _rest_asks(long: bool) -> void:
	await _resilience_ask()
	await _hunter_swap()
	await _book_ask()
	if long:
		await _land_ask()
	for n in SlotsBack.RECOVER if not long else {}:
		if is_inside_tree() and not SlotsBack.recovery(ch, n).is_empty():
			await _slots_back(n)

# 2024's Font of Inspiration, under Bardic Inspiration's circles while one is spent and a slot is left.
func _font_chip() -> Control:
	var b := K.P(t.roll_btn, K.L("+1 for a slot", t.fb, 14, t.accent, HORIZONTAL_ALIGNMENT_CENTER), [12, 5, 12, 5])
	b.name = "FontUse"
	b.tooltip_text = "Font of Inspiration: a level %d slot for one use" % int(ClassPlay.font(ch).level)
	K.on_tap(b, func():
		var said := ClassPlay.font_go(ch)
		if said != "":
			_changed()
			_toast("Font of Inspiration", [[said, t.text]], ""))
	return b

# A warlock's Magical Cunning (2024) or Eldritch Master (2014), under its circle while a pact slot is spent: a
# minute's rite, so not in a fight.
func _cunning_chip() -> Control:
	var n := int(ClassPlay.cunning(ch).n)
	var b := K.P(t.roll_btn, K.L("%d slot%s back" % [n, "" if n == 1 else "s"], t.fb, 14, t.accent, HORIZONTAL_ALIGNMENT_CENTER), [12, 5, 12, 5])
	b.name = "CunningUse"
	K.on_tap(b, func():
		var c := ClassPlay.cunning(ch)
		var net = _table()
		if net != null and net.role != "" and net.in_fight():
			_toast(str(c.get("name", "Magical Cunning")), "It takes a minute: not during a fight.", "")
			return
		var said := ClassPlay.cunning_go(ch)
		if said != "":
			_changed()
			_toast(str(c.name), [[said, t.text]], ""))
	return b

# Tap a pip: tapping a filled one spends down to it, an empty one gets back up to it.
func _pip_input(ev: InputEvent, p: Control, tr: Dictionary, r: float) -> void:
	if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT and ev.pressed:
		p.set_meta("down_at", ev.global_position)
	if not (ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT and not ev.pressed):
		return
	# A swipe or a scroll that ends on the pips isn't a tap.
	if not p.has_meta("down_at") or ev.global_position.distance_to(p.get_meta("down_at")) > 12 * K.S:
		return
	p.remove_meta("down_at")
	var i := clampi(int(ev.position.x / ((r * 2 + 6) * K.S)), 0, tr.max - 1)
	var left: int = tr.max - tr.used
	left = i if i < left else i + 1
	Play.set_used(ch, tr.key, tr.max - left)
	_changed()

func _attacks_card() -> Control:
	var v := K.VB(8)
	var as_beast: String = str(s.attacks[0].get("beast", "")) if s.attacks.size() else ""  # Wild Shape: the beast's (core/engine.gd)
	v.add_child(K.HB(8, [K.L("Attacks" + ((" · as a " + as_beast) if as_beast != "" else ""), t.fh, 18, t.accent, HORIZONTAL_ALIGNMENT_LEFT, {"clip": true} if as_beast != "" else {}),  # (the line beside it gets the rest)
		K.L("tap a name to read, a bonus to attack", t.fb, 12, t.text2, HORIZONTAL_ALIGNMENT_RIGHT, {"clip": true})]))
	var first := true
	for a in s.attacks:
		if not first:
			v.add_child(K.line(Color(t.text2, 0.18)))
		first = false
		var kind: String = {"weapon": "Weapon", "unarmed": "Melee", "spell": "Cantrip", "power": "%s save" % str(U.dg(a, "power").get("save", "")).to_upper()}.get(a.kind, "")
		var note := str(a.get("notes", ""))
		if a.has("ammo"):
			kind = Ammo.with_words(a.ammo, Ammo.player_kind(a))  # (first: the line is cut short beside a Mastery)
		var rm := RegEx.create_from_string("Range \\(([^)]*)\\)").search(note)
		var sub: String = kind + (" · " + rm.get_string(1) + " ft" if rm else (" · " + note if a.kind == "spell" else ""))
		var amw: String = Ammo.mine_words(ch, a)  # "19 arrows", when the DM counts them
		if amw != "":
			sub += " · " + amw
		if not GearUse.coat_on(ch, str(a.name)).is_empty():
			sub += " · poisoned"
		var off: bool = a.kind == "unarmed" and note.begins_with("Martial Arts is off")
		# (off, a monk's: which thing does it, whole)
		var sub_l: Control = K.L(sub + ((" · " + note) if off else ""), t.fb, 12, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true} if off else {"clip": true})
		if a.has("hands") or a.has("mastTag") or a.has("handsNo") or (a.has("fist") and not off):
			sub_l = K.HB(6, [sub_l])
			if a.has("fist"):
				sub_l.add_child(K.center_v(_fist_tag(a)))  # a 2024 monk's: force, or its own type
			if a.has("hands") or a.has("handsNo"):
				sub_l.add_child(K.center_v(_hands_tag(a)))  # a Versatile weapon: one hand or two
			if a.has("mastTag"):
				sub_l.add_child(K.center_v(_mast_tag(a)))
		var name_col := K.VB(0, [K.L(a.name, t.fb, 16, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"clip": true}), sub_l])
		if a.has("sacred"):
			name_col.add_child(K.HB(0, [_sacred_tag(a)]))
		if a.has("fist") and off:
			name_col.add_child(K.HB(0, [_fist_tag(a)]))  # (beside those words it squeezed them)
		var d20 := K.icon("d20", t.accent, 15)
		var hit := K.P(t.roll_btn, K.HB(5, [d20, K.L(U.signed(a.toHit) if not a.has("power") else "DC %d" % int(a.power.dc), t.fn, 17, t.text)]), [9, 5, 10, 5])
		d20.visible = not a.has("power")  # (the DM's device rolls that save)
		hit.custom_minimum_size.x = 72 * K.S  # same width for +2 and +11, so the column lines up
		# The whole attack in one tap, as the rail and the turn strip's Attack › (the UI audit #3, the
		# user's pick B, 2026-12-20: mockups/shots/app/ui-audit-03-attack-tap.jpg): the to-hit alone
		# reached the DM only with a second tap, on the damage, and a forgotten one lost the attack.
		K.on_tap(hit, rail_attack.bind(a))
		_lockable(hit, "attack" if not a.has("power") else str(a.power.turn), d20 if not a.has("power") else null, _beams(a), a)
		var dmg_parts := str(a.damage).strip_edges().split(" ", false, 1)
		var dmg := K.VB(0, [K.L(dmg_parts[0] if dmg_parts.size() else "", t.fn, 16, t.text, HORIZONTAL_ALIGNMENT_RIGHT),
			K.L(dmg_parts[1].to_lower() if dmg_parts.size() > 1 else "", t.fb, 12, t.text2, HORIZONTAL_ALIGNMENT_RIGHT)])
		dmg.custom_minimum_size = Vector2(74, 0) * K.S
		K.on_tap(dmg, _roll_damage.bind(a) if not a.has("power") else rail_attack.bind(a))
		_lockable(dmg, "turn")
		# What it is, in a tap on its name (game night, 2027-01-01: a player "thought that tapping the spell name on the
		# Sheet tab would show it"; the user left it to me: here, not by a jump to the Spells tab).
		var read := _attack_read(a)
		if read.is_valid():
			K.on_tap(name_col, read)
			name_col.name = "AttackName"
		if a.kind != "spell":
			K.on_hold(name_col, _pin_menu.bind("a:" + str(a.name), str(a.name)))
		for c in name_col.find_children("*", "Control", true, false):
			if c.gui_input.get_connections().size():
				c.mouse_filter = Control.MOUSE_FILTER_STOP  # its tags (two hands ⇄, a Mastery) keep their own taps
		v.add_child(K.HB(10, [K.expand(name_col), K.center_v(hit), dmg]))
		var arrows := ammo_row(a)
		if arrows != null:
			v.add_child(arrows)
	# Why they're locked (the turn lock): "Not your turn: Ann is up.", "Both attacks used (2 of 2)."
	_lock_why = K.L("", t.fb, 13, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})
	_lock_why.name = "LockWhy"
	_lock_why.visible = false
	v.add_child(_lock_why)
	_refresh_locks()
	return K.P(t.card, v, [14, 12, 14, 12])

# What a tap on an attack's name opens: a spell's text, a weapon's own card (as in Gear); nothing for what has neither
# (an Unarmed Strike, a beast's bite).
func _attack_read(a: Dictionary) -> Callable:
	if a.kind == "spell":
		for i in s.spells.size():
			if str(s.spells[i].name) == str(a.name):
				return _spell_read.bind(i)
	elif str(a.get("item", "")) != "" and U.ag(ch, "items").any(func(it): return str(it.get("id", "")) == str(a.item)):
		return _item_pop.bind(str(a.item))
	return Callable()

# The whole text of a spell (the Spells tab's More, and its name on the Sheet tab).
func _spell_read(i: int) -> void:
	var sp: Dictionary = s.spells[i]
	_text_sheet(sp.name, "%s · %s · %s\n%s\n\n%s" % [sp.castingTime, sp.computed.rangeText, sp.get("duration", ""), sp.get("components", ""), plain(sp.get("description"))])

# A Versatile weapon's hands (core/engine.gd; the pick B of mockups/shots/app/versatile-options.jpg,
# Duet's night list, 2026-12-20): "two hands ⇄" or "one hand ⇄", a tap switches it (kept for that
# weapon, state.hands); with a shield on, "one hand · shield", no switch.
# A Two-Handed one with a shield on: "two hands · shield", in red, a tap says why.
func _hands_tag(a: Dictionary) -> Control:
	var no: bool = a.has("handsNo")
	var two := int(a.get("hands", 1)) == 2 or no
	var locked := str(a.get("handsLock", "")) != "" or no
	var col: Color = t.danger if no else (t.text2 if locked else t.accent)
	var tag := K.P({"fill": Color(col, 0.0 if locked else 0.14), "radius": 9, "border": Color(col, 0.45 if locked else 0.75), "bw": 1.0},
		K.L(("two hands" if two else "one hand") + (" · shield" if locked else "  ⇄"), t.fb, 11, col), [7, 1, 7, 2])
	tag.name = "HandsTag"
	if no:
		tag.mouse_filter = Control.MOUSE_FILTER_STOP
		K.on_tap(tag, func(): _toast(str(a.name), _hands_no(a), "", 5.0))
	if not locked:
		tag.mouse_filter = Control.MOUSE_FILTER_STOP
		K.on_tap(tag, _hands_switch.bind(a))
	return tag

# 2024's Empowered Strikes (core/engine.gd "fist"): "force ⇄" on the Unarmed Strike, a tap makes it its own type again.
func _fist_tag(a: Dictionary) -> Control:
	var tag := K.P({"fill": Color(t.accent, 0.14), "radius": 9, "border": Color(t.accent, 0.75), "bw": 1.0},
		K.L(str(a.damage).get_slice(" ", 1).to_lower() + "  ⇄", t.fb, 11, t.accent), [7, 1, 7, 2])
	tag.name = "FistTag"
	tag.mouse_filter = Control.MOUSE_FILTER_STOP
	K.on_tap(tag, _fist_switch)
	return tag

func _fist_switch() -> void:
	var st := Play._state(ch)
	if str(st.get("fist", "")) == "own":
		st.erase("fist")
	else:
		st["fist"] = "own"
	_changed()
	for b in s.attacks:
		if b.has("fist"):
			_toast(str(b.name), "%s. Empowered Strikes: force or %s, as you like." % [str(b.damage), str(b.fist).to_lower()], "", 3.0)

# What a Two-Handed weapon with a shield on means, in words ("" without): the shield is theirs to put away.
static func _hands_no(a: Dictionary) -> String:
	if a.has("offNo"):  # an off-hand attack (2014)
		return "An off-hand attack needs that hand free, and your %s is in it: put it away first (Gear); its AC goes with it." % str(a.offNo)
	return "" if not a.has("handsNo") else "%s needs both hands%s, and your %s is in one of them: put it away first (Gear); its AC goes with it." % [str(a.name),
		" unless you're mounted" if str(a.get("notes", "")).contains("mounted") else "", str(a.handsNo)]

# 2024's Weapon Mastery on a weapon's line (core/mastery.gd): its property, a tap says what it does and
# changes it (ui/mastery.gd). Grey: not one of the kinds they've picked, or turned off.
func _mast_tag(a: Dictionary) -> Control:
	var m: Dictionary = a.mastTag
	var on: bool = m.on and not Mastery.is_off(ch, str(m.p))
	var col: Color = t.accent if on else t.text2
	var tag := K.P({"fill": Color(col, 0.14 if on else 0.0), "radius": 9, "border": Color(col, 0.75 if on else 0.45), "bw": 1.0},
		K.L(str(m.p) + ("" if on else (" · off" if m.on else " · not picked")), t.fb, 11, col), [7, 1, 7, 2])
	tag.name = "MastTag"
	tag.mouse_filter = Control.MOUSE_FILTER_STOP
	K.on_tap(tag, mast_info.bind(str(m.kind)))
	return tag

# A paladin's Sacred Weapon on this one (core/oath.gd), and how long: a tap says what it does, with End it.
func _sacred_tag(a: Dictionary) -> Control:
	var words := "Sacred"
	for r in ItemPlay.records(ch):
		if str(r.key) == str(a.sacred):
			var tl := ItemPlay.time_line(ch, r, _fight_id(), _fight_round()).get_slice(" · ", 0).replace("minutes", "min")
			words += (" · " + tl) if tl != "" else ""
	var tag := K.P({"fill": t.accent, "radius": 9}, K.L(words, t.fb, 11, t.card.fill), [7, 1, 7, 2])
	tag.name = "SacredTag"
	tag.mouse_filter = Control.MOUSE_FILTER_STOP
	K.on_tap(tag, _item_on_info.bind(str(a.sacred)))
	return tag

# A hit with a 2024 Sacred Weapon: "its normal damage type or Radiant damage", asked before the damage goes, the last
# pick first. The attack is rolled by then, so a closed question is the weapon's own type, not "no attack".
# 2024's Shillelagh (force) and True Strike (radiant) the same: "or the weapon's normal damage type (your choice)" (a.either).
func _sacred_hit(a: Dictionary) -> Dictionary:
	var own := _dmg_type(a)
	if a.get("pact", false) == true and not a.has("either") and _rules() == "2024" and own != "":
		return await _pact_hit(a, own)
	var may := []
	for ty in (["radiant"] if a.has("sacred") else []) + a.get("either", []):
		if ty != own and not ty in may:
			may.append(ty)
	if may.is_empty() or _rules() != "2024" or own == "":
		return a
	var st := Play._state(ch)
	var typ := await _ask_type(str(a.name), may + [own], str(st.get("sacredLast", "")), {}, "which damage, if it hits?", "%s: %s, or the weapon's own. Close this for its own." % ["Sacred Weapon" if a.has("sacred") else "Your spell on it", " or ".join(may)])
	if typ != "":
		st["sacredLast"] = typ
		_changed_quiet()
	return a.merged({"damage": "%s %s" % [str(a.damage).get_slice(" ", 0), typ.capitalize()]}, true) if typ in may else a

# A 2024 warlock's pact weapon: "you can cause the weapon to deal Necrotic, Psychic, or Radiant damage or its normal
# damage type", asked as Sacred Weapon's is.
func _pact_hit(a: Dictionary, own: String) -> Dictionary:
	var st := Play._state(ch)
	var typ := await _ask_type(str(a.name), [own] + ["necrotic", "psychic", "radiant"].filter(func(x): return x != own), str(st.get("pactLast", "")), {}, "which damage, if it hits?",
		"Pact of the Blade: one of these, or the weapon's own. Close this for its own.")
	if typ != "":
		st["pactLast"] = typ
		_changed_quiet()
	return a if typ in ["", own] else a.merged({"damage": "%s %s" % [str(a.damage).get_slice(" ", 0), typ.capitalize()]}, true)

func mast_info(kind := "") -> void:
	if await load("res://ui/mastery.gd").ask(get_tree(), t, ch, kind):
		_changed()

func _hands_switch(a: Dictionary) -> void:
	var st := Play._state(ch)
	var h: Dictionary = st.hands if st.get("hands") is Dictionary else {}
	h[str(a.get("handsItem", ""))] = 1 if int(a.get("hands", 1)) == 2 else 2
	st["hands"] = h
	_changed()
	for b in s.attacks:
		if str(b.get("handsItem", "")) == str(a.get("handsItem", "")) and b.has("hands"):
			_toast(str(b.name), "%s: %s." % ["Two hands" if int(b.hands) == 2 else "One hand", str(b.damage)], "", 3.0)

# ---------- the turn lock (core/table_net.gd act_block; the user's pick A, 2026-12-12:
# mockups/shots/app/turn-lock-options.jpg): what isn't allowed now is greyed, its d20 a lock, and the
# card says why; a tap says it too and rolls nothing. ----------
var _locks := []  # [{c, kind, icon, lock, n}]
var _lock_why: Label = null
var _lock_timer: Timer = null

func _table():
	return load("res://core/table_net.gd").at(get_tree(), ch) if is_inside_tree() else null

# Whether this player doesn't see a token: under the fog, in the dark, hidden by the DM (ui/map_eye.gd). A spell's area
# holds it all the same; what's said here doesn't name it, and its record goes to the DM as "unseen".
func _sightless() -> Callable:
	var h := TargetPick.hides_of(TargetPick.table_toks(get_tree())) if is_inside_tree() else Callable()
	return func(tk) -> bool: return h.is_valid() and tk is Dictionary and h.call(str(tk.get("id", ""))) == true

# How its record goes to the DM's card (ui/hit_card.gd): its lines are the DM's alone; its chip too, when it was the DM
# who hid it and not only the fog.
static func _unseen_mark(tk: Dictionary) -> Dictionary:
	return {"unseen": true, "seen": tk.get("hide", false) != true}

func _lockable(c: Control, kind: String, icon: Control = null, n := 0, a := {}) -> void:
	var lk: Control = null
	if icon != null:
		lk = K.icon("lock", t.text2, 15)
		lk.visible = false
		icon.add_sibling(lk)
	_locks.append({"c": c, "kind": kind, "icon": icon, "lock": lk, "n": n, "a": a, "base": c.modulate})
	# A redraw only queues the old one to go: taken for alive, every second redraw was left with none, and its locks stayed as
	# they were when the turn went on (walkthrough, 2027-01-02: the spells looked open on someone else's turn).
	if not is_instance_valid(_lock_timer) or _lock_timer.is_queued_for_deletion():
		_lock_timer = Timer.new()
		_lock_timer.wait_time = 0.4
		_lock_timer.autostart = true
		_lock_timer.timeout.connect(_refresh_locks)
		add_child(_lock_timer)

func _refresh_locks() -> void:
	var net = _table()
	_locks = _locks.filter(func(x): return is_instance_valid(x.c))
	var first := ""
	for x in _locks:
		var why: String = net.act_block(str(x.kind), int(x.n), x.a) if net != null else ""
		x.c.modulate = Color(1, 1, 1, 0.45) if why != "" else x.base
		if x.icon != null and is_instance_valid(x.icon):
			x.icon.visible = why == ""
			x.lock.visible = why != ""
		if first == "" and why != "":
			first = why
	if _lock_why != null and is_instance_valid(_lock_why) and (_lock_why.text != first or _lock_why.visible != (first != "")):
		_lock_why.text = first
		_lock_why.visible = first != ""

# No spell now, said on a toast, and true: raging (core/effects.gd no_casting), or armour worn without
# its training (2014 and 2024; core/item_rules.gd untrained; 2024's shield only loses its AC). _cast
# and a cantrip's attack from the rail or the Attacks card alike (a helper's look at Duet's SRD gaps,
# 2026-12-20: the cantrip asked only about Rage, so Fire Bolt went off in untrained chain mail).
# again: does it once more, after the question about a missing pouch (_material_ask).
# wordless: core/effects.gd no_casting's.
func _no_casting(what: String, spd := {}, again := Callable(), quick := false, wordless := false) -> bool:
	var why := Effects.no_casting(ch, what, spd, wordless)  # a beast's shape too; Beast Spells asks which spell; a Silence
	var untrained := ItemRules.untrained(ch, [], true) if why == "" else ""
	if untrained != "":
		why = "You can't cast spells while wearing %s: you're not trained with it. Take it off first (Gear)." % untrained
	if why == "":
		return _material_ask(what, spd, again, quick)
	_toast(what, why, "")
	return true

# No material for it (the table's house rule), and true. A costly one: said, with what to add once they have
# it. Only the pouch or the focus missing: many sheets just never listed it, so it can be added here, and the
# cast goes on (a downside the user asked to fix, 2026-12-22); or 2024's Subtle Spell, for a sorcery point.
func _material_ask(what: String, spd := {}, again := Callable(), quick := false) -> bool:
	var why := _no_material(what, spd)
	if why == "":
		return false
	var sp: Dictionary = spd
	for x in (U.ag(ch, "spells") if spd.is_empty() else []):
		if sp.is_empty() and x is Dictionary and str(x.get("name", "")) == what and not (x.get("item") is Dictionary):
			sp = x
	var plain: Dictionary = Materials.check(ch, sp).get("plain", {})
	if plain.is_empty() or not again.is_valid():
		_toast(what, (why + " " + Materials.tip(ch, sp)).strip_edges(), "")
		return true
	var btns := [["I have a Component Pouch", t.accent, func():
		Play.add_item(ch, load("res://core/srd_items.gd").find("Component Pouch"))
		_tell_history("%s added a Component Pouch to their Gear, to cast %s." % [_who(), what])
		rebuild()
		play_changed.emit()
		again.call()]]
	if plain.get("could", false) and not quick:  # one Metamagic option on a spell: not with Quickened
		btns.append(["Subtle Spell, 1 point", t.accent, func():
			Materials.subtle = Materials.key(sp)
			await again.call()
			Materials.subtle = ""])
	btns.append(["Not now", t.text, func(): pass])
	_info_sheet(what, t.accent, "%s needs %s, and there's none in your Gear. If you do have a pouch, it goes in your Gear and the spell is cast." % [what, plain.does], btns)
	return true

func _who() -> String:
	return str(U.dg(ch, "identity").get("name", "A player"))

# A line in the table's history, so the DM knows what a player's word was taken for.
func _tell_history(text: String) -> void:
	var net = _table()
	if net != null and net.role != "":
		net.log_put({"k": "fight", "text": text, "at": Time.get_unix_time_from_system()})

# Before the cast: a gem with no worth written on it is asked about once, and a Yes writes it down (it counted
# as enough, whatever it was). False: not worth it, or closed, so nothing is cast.
func _worth_ok(sp: Dictionary, many := 1) -> bool:
	for n in 4:  # Clone: a diamond and a vessel
		var u: Dictionary = Materials.unsaid(ch, sp, many)
		if u.is_empty():
			return true
		var got := {"yes": false}
		var gp: String = Materials._gp(u.gp)
		var holder := _info_sheet(str(sp.name), t.accent, "It needs %s. Your %s has no worth written on it. Is it worth %s gp or more?" % [u.words, u.name, gp],
			[["Yes, %s gp" % gp, t.accent, func(): got.yes = true], ["No", t.text, func(): pass]])
		await holder.tree_exited
		if not is_inside_tree():
			return false  # the sheet was closed with its question
		if not got.yes:
			_toast(sp.name, "It isn't cast. You can write what your %s is worth in its name, in Gear, like %s." % [u.name, Materials.priced(str(u.name), 50)], "")
			return false
		var it = Play.item(ch, str(u.id))
		if it is Dictionary:
			it["name"] = Materials.priced(str(it.name), u.gp)
			_tell_history("%s says their %s is worth %s gp, to cast %s." % [_who(), u.name, gp, sp.name])
			play_changed.emit()
	return true

# A material for each corpse or creature (Create Undead, Astral Projection): how many, up to what the gear and
# the slot allow. 0: closed, nothing is cast.
func _how_many(i: int, sp: Dictionary, at_level: int) -> int:
	var a: Dictionary = Materials.asks(ch, sp)
	if a.is_empty():
		return 1
	if a.by == "gp":  # 2014's Imprisonment: 500 gp per Hit Die of the target
		var got := {"yes": false}
		var holder := _info_sheet(str(sp.name), t.accent, "Your component is worth enough for a target with up to %d %s. Does the target have more?" % [a.most, a.one if a.most == 1 else a.many],
			[["No, cast it", t.accent, func(): got.yes = true], ["Not now", t.text, func(): pass]])
		await holder.tree_exited
		return 1 if got.yes else 0
	var most: int = mini(a.most, Materials.allows(sp, _cast_level(i, at_level)))
	if most <= 1:
		return 1
	var pick := await _ask_type(str(sp.name), range(1, most + 1).map(func(n): return str(n)), "", {}, "how many %s?" % a.many, "One material each: your Gear has enough for %d. A tap casts it." % a.most)
	return int(pick)

# Why a spell can't be cast for want of its material (the table's house rule: core/materials.gd), or "".
# spd: the spell cast (one from an item asks for none); else the sheet's own of that name.
func _no_material(what: String, spd := {}) -> String:
	if Materials.rule == "off":
		return ""
	for sp in ([spd] if not spd.is_empty() else U.ag(ch, "spells")):
		if sp is Dictionary and str(sp.get("name", "")) == what and not (sp.get("item") is Dictionary and spd.is_empty()):
			return Materials.why_not(ch, sp)
	return ""

# Blocked now: the reason on the banner for a moment (long enough to read: core/table_net.gd
# read_secs), and true (nothing is rolled).
func _blocked(kind: String, n := 0, a := {}) -> bool:
	var net = _table()
	var why: String = net.act_block(kind, n, a) if net != null else ""
	if why != "":
		net.say("turn", why, net.read_secs(why))
	return why != ""

# What casting it takes, for the turn lock: the bonus action, the reaction, the action, or (a minute
# or more) only the turn.
func _cast_kind(sp: Dictionary) -> String:
	var ct := str(sp.get("castingTime", "")).to_lower().get_slice(" or ", 0)  # (Plant Growth: "1 action or 8 hours")
	if ct.contains("attack"):
		return "attack"  # in place of one, or with it (a Javelin of Lightning's bolt)
	return "bonus" if ct.contains("bonus") else ("reaction" if ct.contains("reaction") else ("turn" if ct.contains("minute") or ct.contains("hour") else "cast"))

# Loading (both years): one shot from it per action, whatever Extra Attack gives (not with Crossbow
# Expert, 2014's or 2024's). In a fight on your turn: one for the Attack action, two with Action Surge.
# "Only one piece of ammunition from it": each weapon has its own shot, two of a kind two.
func _loading_block(a: Dictionary) -> bool:
	if not str(a.get("notes", "")).contains("Loading") or Effects.has_feature(ch, "Crossbow Expert"):
		return false
	var net = _table()
	if net == null or net.lock_off or net.is_dm() or not net.is_my_turn():
		return false
	var tu: Dictionary = net.my_turn()
	if int(U.dg(tu, "loading").get(str(a.name), 0)) >= int(a.get("qty", 1)) * (2 if tu.get("surge", false) else 1):
		net.say("turn", "%s has Loading: one shot per action, even with more attacks." % str(a.name), 3.0)
		return true
	return false

func _loading_used(a: Dictionary) -> void:
	var net = _table()
	if str(a.get("notes", "")).contains("Loading") and net != null and net.is_my_turn():
		var tu: Dictionary = net.my_turn()
		tu["loading"] = U.dg(tu, "loading").merged({str(a.name): int(U.dg(tu, "loading").get(str(a.name), 0)) + 1}, true)

# Magic ammunition in Gear for this bow: which one it shoots, picked before the shot, and it stays picked (core/ammo.gd;
# the user's pick A, 2026-12-25: mockups/shots/app/srd-7-14-options-spend-on-hit.jpg). null with none. In the turn's
# list too (ui/turn_ui.gd _attack_list): after() once one is tapped.
func ammo_row(a: Dictionary, after := Callable()) -> Control:
	var k := Ammo.player_kind(a)
	var ms := Ammo.magics(ch, k)
	if ms.is_empty():
		return null
	var on := str(a.get("ammo", {}).get("id", ""))
	var flow := K.flow()
	var n := Ammo.have(ch, k)
	for m in [{"id": "", "t": "Plain", "n": n}] + ms:
		var c := K.P({"fill": Color(0, 0, 0, 0), "radius": 14}, K.L(str(m.t) + (" (%d)" % int(m.n) if int(m.n) >= 0 else ""), t.fb, 13, t.accent if str(m.id) == on else t.text), [12, 6, 12, 6])
		c.add_theme_stylebox_override("panel", _chip_box(str(m.id) == on))
		c.name = "Ammo_" + (str(m.t).replace(" ", "") if str(m.id) != "" else "Plain")
		K.on_tap(c, func():
			Ammo.pick(ch, k, str(m.id))
			_attacks_again()
			if after.is_valid():
				after.call())
		c.mouse_filter = Control.MOUSE_FILTER_STOP
		flow.add_child(c)
	var one := k.trim_suffix("s")
	var v := K.VB(5, [K.L(("%s, and how many are left" % (one.left(1).to_upper() + one.substr(1))).to_upper(), t.fb, 10, t.text2), flow])
	v.name = "AmmoRow"
	return v

# A bow with the arrow picked by now: its button (the rail's, the turn's list) may be from before the pick, or from
# before the last one was shot.
func _bow_now(a: Dictionary) -> Dictionary:
	var k := Ammo.player_kind(a)
	if k == "" or str(a.get("ammo", {}).get("id", "")) == str(Ammo.picked(ch, k).get("id", "")):
		return a
	for x in Rules.compute(ch).attacks:
		if str(x.name) == str(a.name) and str(x.get("item", "")) == str(a.get("item", "-")):
			var out := a.merged(x, true)
			if not x.has("ammo"):
				out.erase("ammo")
			return out
	return a

# Ammunition, when the DM counts it (core/ammo.gd, the table's rule; the user, 2026-12-19: "needs
# to also count for the players if the DM has the option enabled"). Before the shot: with none of
# that kind in Gear, how many (10 · 20 · 40, put in Gear); with none left, "Roll anyway" (arrows the
# app doesn't know about). True: nothing rolled.
func _ammo_block(a: Dictionary) -> bool:
	var k: String = Ammo.player_kind(a) if Ammo.on() and not a.has("ammo") else ""  # (a magic one is picked: it's there)
	if k == "":
		return false
	var n: int = Ammo.have(ch, k)
	if n < 0:
		var pick := await _ask_type(str(a.name), ["10", "20", "40"], "", {}, "how many %s?" % k,
			"None in your Gear yet: they go in it. The DM counts ammunition at this table: each shot takes one, and you pick up half after the fight.")
		if pick == "":
			return true
		Ammo.add_stack(ch, k, int(pick))
		_changed_quiet()
		return false
	if n == 0:
		var go := await _ask_type(str(a.name), ["anyway"], "", {"anyway": "Roll anyway"}, "out of %s" % k,
			"Your Gear has none left. Roll anyway if you have some the app doesn't know about (add them in Gear).")
		return go != "anyway"
	return false

# After the to-hit: one fewer, said under the roll ("19 arrows left").
# The roll card's last line ("18 arrows left"), [] when nothing was counted: under the to-hit and
# damage, so the numbers keep their place, and not in the table's History (it isn't a roll).
# A magic one always goes, whether the DM counts or not: "once it hits a target, the ammunition is no longer magical".
func _ammo_used(a: Dictionary) -> Array:
	if a.has("ammo"):
		var m: Dictionary = a.ammo
		var kd := Ammo.player_kind(a)
		var left := Ammo.use_magic(ch, str(m.id), kd if kd != "" else str(m.kind))
		_attacks_again.call_deferred()
		return [["%s: %s" % [m.t, "%d left" % left if left > 0 else "that was your last one"], t.text2 if left > 0 else t.danger]]
	var k: String = Ammo.player_kind(a) if Ammo.on() else ""
	if k == "" or Ammo.have(ch, k) <= 0:
		return []
	var n: int = Ammo.use_one(ch, k)
	return [[("%s left" % Ammo.words(n, k)) if n > 0 else ("That was your last of the %s" % k), t.text2 if n > 0 else t.danger]]

# A cantrip of beams (Eldritch Blast at level 5 or more) on the Attacks card: its entry there, {} else.
func _beam_attack(sp: Dictionary) -> Dictionary:
	if int(U.num(sp.get("level"))) != 0:
		return {}
	for a in s.attacks:
		if a is Dictionary and str(a.get("kind", "")) == "spell" and str(a.get("name", "")) == str(sp.get("name", "")) and _beams(a) > 1:
			return a
	return {}

# Eldritch Blast's beams: one attack roll each (2 at level 5, 3 at 11, 4 at 17); 0 for the rest.
func _beams(a: Dictionary) -> int:
	if str(a.get("name", "")) != "Eldritch Blast":
		return 0
	var lv := 0
	for c in ch.get("classes", []):
		lv += int(c.get("level", 0)) if c is Dictionary else 0
	return 1 + int(lv >= 5) + int(lv >= 11) + int(lv >= 17)

# ---------- rolls (a plain result for now; the 3D dice tray comes later) ----------

# The to-hit alone, its damage tapped next (_roll_damage). Not on the Attacks card since the UI audit
# #3 (2026-12-20: its tap is rail_attack); the checks still use it for the ammo and turn-lock paths
# it shares with rail_attack.
func _roll_attack(a: Dictionary) -> void:
	if a.has("off"):  # a Sun Blade with no blade out (core/engine.gd)
		_toast(str(a.name), str(a.off), "")
		return
	if str(a.get("kind", "")) == "spell" and _no_casting(str(a.name), {}, _roll_attack.bind(a)):  # a cantrip on the attacks card
		return
	if _blocked("attack", _beams(a), a) or _loading_block(a) or await _ammo_block(a):
		return
	var at: String = await _aim_first(str(a.name), TargetPick.attack_reach(a), TargetPick.attack_reach_max(a))
	if at == "-":
		return
	var h: Array = await _hit_roll(int(a.toHit) + _hit_vs(a), "%s to hit" % a.name, a)
	if h.is_empty():
		return
	Play.count_use(ch, "a:" + str(a.name))
	Effects.rage_kept(ch, "attack", _table() != null and _table().is_my_turn())  # an attack keeps Rage going
	var am: Array = _ammo_used(a)
	_changed_quiet()
	_turn_used("attack", a)
	_loading_used(a)
	_last_hit = {"name": str(a.name), "roll": int(h[1]), "crit": h[2] == 20, "auto": h[2] != 20 and h[2] != 1 and (_target_fx(a).get("crit", false) == true or int(h[2]) >= int(Play.crit_range(ch, a).min)),
		"miss": h[2] == 1, "ms": Time.get_ticks_msec(), "turn": _my_turn_key(), "mode": str(h[4]) if h.size() > 4 else "?",
		"rolls": _hit_rolls(h), "brutal": _brutal == str(a.name)}
	_toast("%s to hit%s" % [a.name, at], h[3] + [[h[0], hit_col()]] + am, [[str(h[1]), hit_col()]])
	if h[2] == 1:
		_nat1_said(str(a.name), h)  # its damage won't be sent: the miss is its line

# d20 + bonus for an attack: ["To hit: d20 (14) + 5 = 19  natural 20!", 19, the d20, lines before it,
# its mode ("adv", "dis" or "")].
# Advantage or disadvantage (conditions, or the one set for the next roll) rolls two d20s;
# the line before says both numbers and why.
func _hit_roll(bonus: int, title := "Attack", a := {}) -> Array:
	var fx := _target_fx(a)
	# Heavily encumbered: a Strength or Dexterity attack has disadvantage (core/play.gd heavy_load);
	# a spell's (its casting ability) doesn't.
	var load_dis: String = Play.heavy_load(ch) if str(a.get("ab", "")) in ["str", "dex"] else ""
	if load_dis != "":
		fx = fx.duplicate()
		fx["dis"] = (fx.get("dis", []) as Array) + [load_dis]
	if str(a.get("ab", "")) == "str" and Lasting.weak(Play.conditions(ch).filter(func(c): return not c in U.ag(U.dg(ch, "state"), "skipOnce"))) != "":  # a gold dragon's breath, on a thrown one too
		fx = fx.duplicate()
		fx["dis"] = (fx.get("dis", []) as Array) + ["Weakened"]
	# The turn bar's "Attack recklessly again this turn?" not answered (ui/turn_ui.gd): off for this
	# turn, said on the swing it would have counted for.
	var net = _table()
	var unasked: bool = net != null and net.is_my_turn() and net.turn.get("reckless_ask", false) == true and _reckless_ab(a) != ""
	if str(a.get("kind", "spell")) == "spell":
		fx = fx.duplicate()
		fx["spell"] = true  # (a dice skin's feat: core/dice_feats.gd)
		fx["power"] = a.get("power", false) == true  # (an item's own: no Seeking Spell)
	if a.get("advFrom") is Array:  # Innate Sorcery, on a Sorcerer spell (core/engine.gd)
		fx = fx.duplicate()
		fx["adv"] = (fx.get("adv", []) as Array) + a.advFrom
	var aimed: bool = net != null and net.is_my_turn() and str(net.turn.get("aim", "")) == "on"
	if aimed:
		fx = fx.duplicate()
		fx["adv"] = (fx.get("adv", []) as Array) + ["Steady Aim"]
	var studied := _studies(net)
	if studied:
		fx = fx.duplicate()
		fx["adv"] = (fx.get("adv", []) as Array) + ["Studied Attacks, after your last miss on it"]
	var brutal: bool = net != null and net.is_my_turn() and _reckless_ab(a) != "" and ClassPlay.brutal_now(ch, net.turn) == "on"
	if brutal:
		fx = fx.duplicate()
		fx["no_adv"] = "Brutal Strike"
	_brutal = ""
	# 2014, hidden: no advantage on one whose passive Perception finds you.
	if Hide.plain(ch) and net != null and not _aimed(net).is_empty() and TargetPick._monster(_aimed(net)) \
			and not Hide.from(Hide.total(ch), _aimed(net), load("res://ui/dm_card.gd")._fight_conds(net, str(_aimed(net).get("id", "")))):
		fx = fx.duplicate()
		fx["noticed"] = true
	var r: Array = await _d20("attack", _reckless_ab(a), bonus, title, "", fx)
	if r.is_empty():
		return []
	if fx.get("noticed", false):
		(r[3] as Array).append(["It notices you there: no advantage for hiding", t.text2])
	if fx.get("seen", false):
		(r[3] as Array).append(["It sees you: no advantage for being Invisible", t.text2])
	if aimed:
		net.turn["aim"] = "used"
	if studied:
		_studied.erase(str(_aimed(net).get("id", "")))
	if brutal:
		if _gave_up:
			net.turn["brutal"] = "used"
			net.turn_changed.emit()
			_brutal = str(a.get("name", ""))
			(r[3] as Array).append(["Brutal Strike: no advantage on this one", t.accent])
		else:
			(r[3] as Array).append(["Not a Brutal Strike: this roll has disadvantage. It waits for your next attack", t.text2])
	_help_spent(fx.get("help", {}))
	_vex_spent(fx.get("vex", {}))
	_mocked_spent()
	if a.has("handsNo") or a.has("offNo"):
		(r[3] as Array).append([_hands_no(a), t.danger])
	if fx.get("strike", false):  # 2014's True Strike: that was the one, nothing's left to concentrate on
		Play.end_concentration(ch)
		_status_saved()
	if unasked:
		(r[3] as Array).append(["Reckless Attack: off this turn (not kept on the turn bar)", t.text2])
	return ["To hit: " + r[0], r[1], r[2], r[3], r[4], r[5], (_last_d20.get("dice", []) as Array).duplicate()]

# Allies' Help on my next check, {bys, name, id, kind} or {}: in a fight, on my entry; out of one, on
# my character (core/help_out.gd); a skill's
# Help counts for that skill's check only, which its title starts with ("Athletics check",
# "Athletics: shove", "Stealth"); 2014's ability Help for a check of that ability (ab).
func _help_check(kind: String, title: String, ab := "") -> Dictionary:
	if kind != "check" or not is_inside_tree():
		return {}
	var net = _table()
	if net == null:
		return {}
	var skill := ""
	for sk in s.get("skills", []):
		if sk is Dictionary and title.begins_with(str(sk.get("name", "-"))):
			skill = str(sk.name)
	return load("res://core/help_out.gd").got(net, ch, skill, ab)

# Allies' Help, used by the roll it counted for: gone for everyone (core/table_net.gd help_used).
func _help_spent(h: Dictionary) -> void:
	var net = _table()
	if h.is_empty() or net == null:
		return
	if h.get("out", false) == true:
		net.help_out_done(h.bys)
		return
	var field := "help_check" if str(h.get("kind", "")) == "check" else "help"
	for by in h.get("bys", []):
		if net.role == "guest" and net.fight is Dictionary:
			# Gone here at once too: a second attack (Extra Attack) before the host's copy comes back
			# doesn't get it again.
			load("res://core/fight.gd").help_use(net.fight, str(h.get("id", "")), field, str(by))
		net.fight_op({"op": "help_used", "id": str(h.get("id", "")), "kind": str(h.get("kind", "")), "by": str(by)})

# The target's conditions on my attack roll (core/attack_mode.gd, as the monsters' attacks have them;
# the user, 2026-12-11: "yes to the prone or grappled advantage"): Prone within 5 ft advantage,
# farther disadvantage; Restrained, Stunned, Paralyzed, Unconscious, Blinded advantage; Invisible,
# Dodging disadvantage (Grappled changes nothing for the attacker). My target in the fight, from
# my token; {} with no fight or no target.
# a: the attack (a weapon's or a spell's): a ranged one (a bow, a thrown dagger past its reach, a
# ranged spell) has disadvantage past its normal range and with a living enemy beside you (both
# years); its own disFrom (a Heavy weapon: core/engine.gd) counts in a fight or not.
func _target_fx(a := {}) -> Dictionary:
	var own: Array = a.get("disFrom", []) if a.get("disFrom") is Array else []
	var net = _table()
	var opp: bool = a.get("opp", false) == true
	var steed: bool = a.get("steed", false) == true  # its attack (steed_attack): what's on the target only, nothing of mine
	if net == null or not (net.fight is Dictionary) or net.fight.is_empty() or not (opp or a.get("readied", false) == true or TargetPick.wanted(get_tree())):
		if steed:
			return {}
		# Off my turn: not my last target's conditions (an opportunity attack's are the one leaving's, aimed at by
		# ui/opp_card.gd: the SRD read, 2026-12-25, a Prone one crawling off gave no advantage); an ally's Help on it
		# still counts.
		var off := {"dis": own} if own.size() else {}
		var hf := _help_fx(net)
		if not hf.is_empty():
			off["adv"] = [hf.why]
			off["help"] = hf.help
		var vo := _vex_fx(net)
		if not vo.is_empty():
			off["adv"] = off.get("adv", []) + [vo.why]
			off["vex"] = vo
		return off
	var tg: Dictionary = _aimed(net)
	if tg.is_empty():
		return {"dis": own} if own.size() else {}
	var Fight = load("res://core/fight.gd")
	var conds: Array = Fight.entry(net.fight, str(tg.get("id", ""))).get("conds", [])
	if Fight.lit(Fight.entry(net.fight, str(tg.get("id", "")))):
		conds = conds.filter(func(c): return str(c.get("n", "") if c is Dictionary else c) != "Invisible")  # Faerie Fire, Starry Wisp: it "can't benefit" from it
	if ItemPlay.sees_invisible(ch) and not steed:
		conds = conds.filter(func(c): return (str(c.get("n", "")) if c is Dictionary else str(c)) != "Invisible")
	var f := TargetPick.table_toks(get_tree())
	var gap := TargetPick.gap(f.toks[f.mine], tg) if f.mine >= 0 else 1
	if steed:  # from its own token, wherever its rider is
		var its := _steed_tok()
		gap = TargetPick.gap(its, tg) if its.size() else 1
	if a.has("flies"):
		gap = 1  # a Dancing Sword is beside it, wherever you stand
	if opp and a.get("ranged", false) != true:  # "right before the creature leaves your reach": its token may have moved on already (a caught missile thrown back isn't one)
		gap = clampi(gap, 1, maxi(1, TargetPick.arm(a) / maxi(1, int(net.grid_feet()))))
	# 2014's Feral Senses: "your inability to see it doesn't impose disadvantage on your attack rolls against it".
	var feral: bool = not steed and not Edition.is_2024(ch) and load("res://core/effects.gd").has_feature(ch, "Feral Senses")
	if feral:
		conds = conds.filter(func(c): return str(c.get("n", "") if c is Dictionary else c) != "Invisible")
	# Who sees whom in the map's light (core/sight.gd): from my token, or my steed's for its own attack.
	var Sight = load("res://core/sight.gd")
	var lit: Dictionary = f.map.current() if f.map != null else net.host_rec()
	var by_light: bool = f.mine >= 0 and Sight.on(net)
	var from_tk: Dictionary = {} if f.mine < 0 else _steed_tok() if steed else f.toks[f.mine]
	# Blindsight or truesight that reaches sees the Invisible one all the same, either way round (Sight.sees_unseen).
	var eyes: Dictionary = Sight.of_block(load("res://core/monsters.gd").of(from_tk)) if steed else Sight.of_sheet(ch, s)
	if Sight.sees_unseen(eyes, gap * int(net.grid_feet()), not steed and "Blinded" in Play.conditions(ch)):
		conds = conds.filter(func(c): return str(c.get("n", "") if c is Dictionary else c) != "Invisible")
	var seen: bool = not steed and "Invisible" in Play.conditions(ch) and (Fight.lit(net.my_entry()) or Sight.sees_unseen(Sight.of_tok(net, tg), gap * int(net.grid_feet()), conds.any(func(c): return str(c.get("n", "") if c is Dictionary else c) == "Blinded")))  # (Fight.lit: outlined by a Faerie Fire, no use to you)
	var ex := {"unseen": not steed and "Invisible" in Play.conditions(ch) and not seen}
	var dark := ""  # why it isn't seen from here, whether that costs the attack anything or not
	if by_light and from_tk.size():
		var sees: Dictionary = Sight.between(lit, f.toks, from_tk, tg, eyes, Sight.of_tok(net, tg), gap * int(net.grid_feet()), net.fight)
		dark = sees.no_see
		var its_name := str(tg.get("name", "the target"))
		if sees.no_see != "" and not feral and (steed or not "Blinded" in Play.conditions(ch)):
			ex["no_see"] = "%s can't see %s %s" % ["it" if steed else "you", its_name, Sight.Veils.said(sees.no_see)]
		if sees.not_seen != "" and not ex.unseen:
			ex["not_seen"] = "%s can't see %s %s" % [its_name, "it" if steed else "you", Sight.Veils.said(sees.not_seen)]
	var r: Dictionary = load("res://core/attack_mode.gd").mode([], conds, gap, false, str(tg.get("name", "the target")), ex)
	var dis: Array = own + r.dis
	var its_block: Dictionary = load("res://core/monsters.gd").of(tg)
	if not steed and ItemRules.demon_curse(ch, its_block) != "":
		dis.append(ItemRules.demon_curse(ch, its_block))
	if load("res://core/monsters.gd").blurred(tg, conds.map(func(c): return str(c.n))):
		dis.append("%s is blurred" % str(tg.get("name", "the target")))
	if steed:
		return {"adv": r.adv, "dis": dis, "crit": r.crit}
	# An ally's Help on it (core/fight.gd help_for): advantage on my first attack on it.
	var adv: Array = (r.adv as Array).duplicate()
	var hf := _help_fx(net)
	if not hf.is_empty():
		adv.append(hf.why)
	var vx := _vex_fx(net, dark == "")
	if not vx.is_empty():
		adv.append(vx.why)
	if ItemRules.elemental_ring(ch, its_block) != "":
		adv.append(ItemRules.elemental_ring(ch, its_block))
	# 2014's True Strike: "on your next turn, you gain advantage on your first attack roll against the target".
	var ts := U.dg(Play._state(ch), "strikeAt")
	var struck: bool = Play.concentration(ch) == "True Strike" and not opp and net.is_my_turn() and not ts.is_empty() and str(ts.get("id", "")) == str(tg.get("id", "")) \
		and str(ts.get("fight", "")) == str(net.fight.get("id", "")) and int(ts.get("round", 0)) + 1 == int(net.fight.get("round", 0))
	if struck:
		adv.append("True Strike: your first attack on %s" % str(tg.get("name", "it")))
	# 2014's Shocking Grasp: "advantage on the attack roll if the target is wearing armor made of metal", as its stat
	# block has it (rivets on leather aren't that).
	if str(a.get("name", "")) == "Shocking Grasp" and _rules() == "2014":
		for ar in U.ag(load("res://core/monsters.gd").of(tg), "armor"):
			if RegEx.create_from_string("(?i)chain|scale|plate|splint|ring mail").search(str(ar)) != null:
				adv.append("Shocking Grasp: %s wears metal (%s)" % [str(tg.get("name", "it")), str(ar)])
	# The Grappler feat: advantage against a creature I hold (both years; core/gifts.gd grappler).
	var grip: Dictionary = load("res://core/reminders.gd").grip(net, Fight.entry(net.fight, str(tg.get("id", ""))))
	if str(grip.get("by_id", "")) != "" and str(grip.by_id) == str(net.my_entry().get("id", "-")) and Gifts.grappler(ch):
		adv.append("Grappler: you're holding %s" % str(tg.get("name", "it")))
	var ally := _pack_ally(net, f, tg)
	if ally != "":
		adv.append("Pack Tactics: %s is next to %s" % [ally, str(tg.get("name", "it"))])
	if ClassPlay.precise(ch, str(tg.get("id", ""))):
		adv.append("Precise Hunter: %s has your mark" % str(tg.get("name", "it")))
	var sq := maxi(1, int(net.grid_feet()))
	var reach := TargetPick.attack_reach(a) if not a.is_empty() else 5
	# An Oathbow's sworn enemy: advantage on it, however far; disadvantage with every other weapon while it lives.
	var oath: Dictionary = ItemPlay.sworn(ch)
	var swears: bool = not oath.is_empty() and str(a.get("item", "-")) == str(oath.id)
	if swears and str(oath.get("who", "")) in ["", str(tg.get("id", ""))]:
		adv.append("Oathbow: %s is your sworn enemy" % str(tg.get("name", "it")))
		reach = TargetPick.attack_reach_max(a)
	elif not swears and str(a.get("kind", "")) == "weapon" and not f.toks.any(func(tk): return str(tk.get("id", "")) == str(oath.get("who", "-")) and int(tk.get("hp", 1)) <= 0) and not oath.is_empty():
		dis.append("Your Oathbow's sworn enemy lives, and this isn't the bow")
	var ranged: bool = a.get("ranged", false) == true or (str(a.get("kind", "")) == "weapon" and str(a.get("notes", "")).contains("Thrown") and gap * sq > TargetPick.arm(a))
	if a.get("lance", false) and f.mine >= 0 and gap * sq <= 5:
		dis.append("a Lance, and %s is within 5 ft" % str(tg.get("name", "the target")))
	if ranged and f.mine >= 0:
		if str(a.get("kind", "")) == "weapon" and gap * sq > reach:
			dis.append("%s is past your normal range (%d ft)" % [str(tg.get("name", "the target")), reach])
		var me: Dictionary = f.toks[f.mine]
		var walls := TargetPick.walls_of(f)
		for tk in f.toks:
			if "Invisible" in Play.conditions(ch) and tk is Dictionary and not Sight.sees_unseen(Sight.of_tok(net, tk), int(net.grid_feet())):
				continue  # "who can see you"
			if Hide.from(Hide.total(ch), tk):
				continue  # hidden from this one (2014)
			# An NPC's mood stays with the DM: it's an enemy here once it goes for one of the party.
			if tk is Dictionary and str(tk.get("npc", "")) != "" and not f.toks.any(func(o): return str(o.get("id", "")) == str(tk.get("target", "-")) and not TargetPick._monster(o)):
				continue
			if not (tk is Dictionary) or not TargetPick._monster(tk) or (tk.has("hp") and int(tk.hp) <= 0) or TargetPick.gap(me, tk) > 1 or TargetPick.walled(walls, me, tk) or TargetPick._veiled(f, tk):
				continue
			var tc: Array = Fight.entry(net.fight, str(tk.get("id", ""))).get("conds", []).map(func(c): return str(c.get("n", "")) if c is Dictionary else str(c))
			if tc.any(func(c): return c in Play.INCAPACITATING) or ("Blinded" in tc and not Sight.sees_unseen(Sight.of_tok(net, tk), int(net.grid_feet()), true)):
				continue  # (one Blinded with blindsight sees you all the same)
			if by_light and Sight.between(lit, f.toks, me, tk, {}, Sight.of_tok(net, tk), int(net.grid_feet())).not_seen != "":
				continue  # it can't see you in the dark
			dis.append("%s is within 5 ft of you (a ranged attack)" % (str(tk.get("name", "an enemy")) if not _sightless().call(tk) else "A creature you can't see"))
			break
	if adv.is_empty() and dis.is_empty() and not r.crit and not seen:
		return {}
	# crit: it's paralyzed or unconscious and you're within 5 ft: a hit is a critical hit (both years;
	# the DM's card still says whether it hits).
	var out := {"adv": adv, "dis": dis, "crit": r.crit and not ranged_far(a, gap, sq)}
	if seen:
		out["seen"] = true
	if not hf.is_empty():
		out["help"] = hf.help
	if not vx.is_empty():
		out["vex"] = vx
	if struck:
		out["strike"] = true
	return out

# In the shape of a beast with Pack Tactics (its statistics are yours, both years): who of the party is within 5 ft of the
# target and not Incapacitated, "" for nobody. f: TargetPick.table_toks'. An NPC's side is the DM's to know.
func _pack_ally(net, f: Dictionary, tg: Dictionary) -> String:
	var sh: Dictionary = Play.shape(ch)
	if sh.is_empty() or f.mine < 0:
		return ""
	var beast: Dictionary = load("res://core/monsters.gd").stats(str(sh.get("key", "")), "2024" if Play.shape_rules(ch) == "2024" else "2014")
	if not U.ag(beast, "traits").any(func(x): return x is Dictionary and str(x.get("name", "")).begins_with("Pack Tactics")):
		return ""
	var Fight = load("res://core/fight.gd")
	for i in f.toks.size():
		var tk: Dictionary = f.toks[i]
		if i == f.mine or str(tk.get("owner", "")) == "" or str(tk.owner) == net.my_id() or str(tk.get("id", "")) == str(tg.get("id", "-")) or TargetPick.gap(tk, tg) > 1:
			continue
		if net.down_of(str(tk.owner), tk) == "" and not Fight.entry(net.fight, str(tk.get("id", ""))).get("conds", []).any(func(c): return str(c.get("n", "") if c is Dictionary else c) in Play.INCAPACITATING):
			return str(tk.get("name", "an ally"))
	return ""

# Who this roll is at: my target, or the creature a ray of Scorching Ray (_cast) or a summoned weapon (summon_turn) goes at.
var _ray_at := {}

func _aimed(net) -> Dictionary:
	return net.my_target() if _ray_at.is_empty() else _ray_at

# 2024's Vex: a hit of mine on my target gives my next attack roll on it advantage; anyone's does on one that saved
# against Stunning Strike (core/fight.gd next_adv): {why, id (its entry), uses: [{p, by}]}, {} without. sees: it's in
# sight, for a Faerie Fire's outline.
func _vex_fx(net, sees := true) -> Dictionary:
	if net == null or not (net.fight is Dictionary) or net.fight.is_empty() or net.is_dm():
		return {}
	var tg := str(_aimed(net).get("id", ""))
	var me := str(net.my_entry().get("id", ""))
	if tg == "" or me == "":
		return {}
	var Fight = load("res://core/fight.gd")
	var x: Dictionary = Fight.next_adv(Fight.entry(net.fight, tg), me, "Vex, from your last hit on it", sees and not "Blinded" in Play.conditions(ch))
	return {} if x.is_empty() else {"why": " and ".join(x.why), "id": tg, "uses": x.uses}

# That roll is made: gone for everyone, and here at once (as _help_spent).
func _vex_spent(v: Dictionary) -> void:
	var net = _table()
	if v.is_empty() or net == null:
		return
	for u in v.uses:
		if net.role == "guest" and net.fight is Dictionary:
			load("res://core/fight.gd").mast_use(net.fight, str(v.id), str(u.p), str(u.by))
		net.fight_op({"op": "mastery_used", "id": str(v.id), "p": str(u.p), "by": str(u.by)})

# A monster's Vicious Mockery spoils one attack roll: that was it (core/lasting.gd MOCKED).
func _mocked_spent() -> void:
	if not Play.has_condition(ch, Lasting.MOCKED):
		return
	var net = _table()
	if net != null and net.in_fight() and str(net.my_entry().get("id", "")) != "":
		net.fight_op({"op": "cond", "id": str(net.my_entry().id), "n": Lasting.MOCKED, "on": false})
	Play.set_condition(ch, Lasting.MOCKED, false)

# Allies' Help on my target (core/fight.gd help_all): {why: "Holt's Help", help: core/fight.gd help_got's}, {}
# when none.
func _help_fx(net) -> Dictionary:
	if net == null or not (net.fight is Dictionary) or net.fight.is_empty() or net.is_dm():
		return {}
	var tg: Dictionary = _aimed(net)
	if tg.is_empty():
		return {}
	var F = load("res://core/fight.gd")
	var h: Dictionary = F.help_got(F.help_all(F.entry(net.fight, str(tg.get("id", ""))), str(net.my_entry().get("id", ""))), str(tg.get("id", "")), "attack")
	if h.is_empty():
		return {}
	return {"why": str(h.name), "help": h}

# A ranged attack from more than 5 ft isn't "within 5 feet" (a crit on a paralyzed creature needs it).
static func ranged_far(a: Dictionary, gap: int, sq: int) -> bool:
	return gap * sq > 5 and not a.is_empty()

# A Thrown weapon at my target in the fight past its reach: thrown, so a ranged attack (as _target_fx
# reads it), and no Divine Smite (_smite). false with no fight or nobody aimed at (it can't tell).
# "str" when this attack uses Strength the way Reckless Attack wants it (core/effects.gd TOGGLES:
# advantage on [attack, str]), else "": 2014, a melee weapon attack using Strength (a thrown one
# past your reach isn't); 2024, any attack roll using Strength (Duet's SRD check, 2026-12-17: it
# never counted, the roll asked with no ability). 2014's is "during this turn": not on an opportunity attack or a
# readied one, off your turn (Duet's list, 2026-12-30, M4); 2024's "until the start of your next turn" takes them in.
func _reckless_ab(a: Dictionary) -> String:
	if str(a.get("ab", "")) != "str":
		return ""
	if Edition.is_2024(ch):
		return "str"
	var net = _table()
	if net != null and net.in_fight() and not net.my_entry().is_empty() and not net.is_my_turn():
		return ""
	return "" if a.get("ranged", false) or _thrown_far(a) else "str"

func _thrown_far(a: Dictionary) -> bool:
	if a.get("opp", false) == true:
		return false  # an opportunity attack is a melee one, wherever the creature's token stands by now
	var notes := str(a.get("notes", ""))
	if str(a.get("kind", "")) != "weapon" or not notes.contains("Thrown") or not is_inside_tree():
		return false
	var net = _table()
	if net == null or not (net.fight is Dictionary) or net.fight.is_empty():
		return false
	var tg: Dictionary = net.my_target()
	var f := TargetPick.table_toks(get_tree())
	if tg.is_empty() or f.mine < 0:
		return false
	return TargetPick.gap(f.toks[f.mine], tg) * maxi(1, int(net.grid_feet())) > TargetPick.arm(a)

# A spell's attack as _target_fx reads it: ranged when the spell says so, and unless it's Touch (or Self) when it says
# nothing. A melee spell attack made from afar (Spiritual Weapon, Thorn Whip) minds no enemy beside you.
static func _spell_aim(sp: Dictionary) -> Dictionary:
	var out := {"kind": "spell", "name": str(sp.get("name", "")), "ranged": str(sp.get("attack", "")) == "ranged" or (TargetPick.spell_reach(sp) > 5 and str(sp.get("attack", "")) != "melee")}  # (Produce Flame's own range is Self)
	if sp.get("computed") is Dictionary and sp.computed.has("advFrom"):
		out["advFrom"] = sp.computed.advFrom
	if sp.get("readied", false):
		out["readied"] = true
	if sp.get("power", false) == true:
		out["power"] = true
	return out

# What was readied (core/table_net.gd readied), now that its time has come: not once your own turn has started
# (a question left open till then). True: nothing's rolled.
func _ready_gone(what: String, a := {}) -> bool:
	if _table() != null and _table().readied(a):
		return false
	_toast(what, "Too late for what you readied: your reaction is spent, or your next turn has come. Nothing was rolled.", "")
	return true

# Readying a spell, on your turn: its slot is spent and its concentration begins now (core/play.gd held_spell). It goes
# off with your reaction: "Cast it now" on the concentration line, or its own Cast (_cast).
func ready_spell(i: int, at_level := 0, pact := false) -> void:
	var sp: Dictionary = s.spells[i]
	if at_level == 0:
		at_level = Play.quick_level(ch, i)
		if at_level < 0:
			_higher_slot_ask(i, true, false, ready_spell)
			return
	at_level = at_level if at_level > 0 and ch.spells[i].get("uses") == null else -1
	var again := func():
		var j := _spell_again(i, sp)
		if j >= 0:
			await ready_spell(j, maxi(at_level, 0), pact)
	if _blocked("cast", 0, {"spell": sp}) or _no_casting(str(sp.name), sp, again):
		return
	var many := await _how_many(i, sp, at_level)
	if many <= 0 or not await _worth_ok(sp, many):
		return
	i = _spell_again(i, sp)
	if i < 0 or _blocked("cast", 0, {"spell": sp}):
		return
	var info: Dictionary = load("res://core/fight.gd").spell_info(ch.spells[i])  # before the cast spends its use
	var got := Play.cast(ch, i, at_level, many, pact)
	if got < 0:
		_toast(sp.name, "No slots left. A rest brings them back.", "")
		return
	info["slot"] = str(Play.last_spent.get("key", "")) != ""
	var spent: Dictionary = Play.last_spent.duplicate()
	var net = _table()
	net.turn_use("action", "Ready")
	net.turn["rolls"] = int(net.turn.get("rolls", 0)) + 1  # cast: the turn lock, as any spell
	net.turn["ready"] = "spell"
	net.turn["ready_spent"] = spent
	net.spell_cast(info)
	var gives := _cast_ends(sp)
	var was := Play.concentrate(ch, str(sp.name) + Play.HELD, _fight_id(), got)
	var lines := [["Held until your next turn starts, by concentration. When what you wait for happens: Cast it now, with your reaction.", t.text]]
	if info.slot:
		lines.append(["Its level %d slot is spent, used or not." % got, t.text2])
	lines.append_array(gives)
	if was != "":
		lines.append(["%s ends: holding a readied spell takes your concentration" % was, t.text2])
	_changed()
	_toast("Ready: " + str(sp.name), lines, "", 7.0)

# This is the spell you readied, and it's time: it goes off with no slot (core/play.gd held_out).
func _ready_out(sp: Dictionary) -> bool:
	var net = _table()
	if net == null or sp.get("item") is Dictionary or Play.held_spell(ch) != str(sp.get("name", "")) or not net.readied():
		return false
	ch.state["heldOut"] = true
	return true

# Something else than what you readied (said, nothing done). A Ready with no word of what it's for (an item's
# spell, a lever: "Another action") is the table's to judge, but a spell of your own is held from the moment you ready it.
func _ready_wrong(what: String, spell: bool, item := false) -> bool:
	var net = _table()
	if net == null or net.lock_off or not net.readied() or net.reaction_used:
		return false
	var r := str(net.turn.get("ready", ""))
	if r == "" or (r == "attack" and not spell) or (r == "other" and (not spell or item)) or (spell and not item and Play.held_spell(ch) == what):
		return false
	if r == "spell":
		_toast(what, "You readied %s." % Play.held_spell(ch) if Play.held_spell(ch) != "" else "The spell you readied is gone: your concentration on it ended.", "")
	else:
		_toast(what, "A readied spell is picked on your turn (Ready ›, A spell): its slot is spent then. You readied %s." % ("an attack" if r == "attack" else "another action"), "")
	return true

# "Holding onto the spell's magic requires concentration" (both years): a readied spell ends the one you hold.
func _ready_held() -> Array:
	if Play.held_spell(ch) != "":
		Play.end_concentration(ch)  # it's the one that goes off
		return []
	var was: String = Play.end_concentration(ch) if Play.concentration(ch) != "" else ""
	return [["%s ends: holding a readied spell takes your concentration" % was, t.text2]] if was != "" else []

# The roll box before a roll of mine (ui/roll_box.gd; the user's pick A, 2026-12-28: "the app should show a roll box of
# some kind, say what it's for, and the player click or tap"): true when Roll was tapped, false when it was closed.
# The last roll's dice land first. main: a damage or healing roll's.
func _box(more: Dictionary, main := false) -> bool:
	await _dice_wait()
	if not is_inside_tree():
		return false
	var go: bool = await RollBox.ask(get_tree(), t, more)
	_tap_now(main)
	return go

# The player just answered (a box, the number pad, a card): a small extra that follows at once (Bless, Sneak Attack)
# rolls with that tap, so one attack isn't four boxes.
var _tap_at := -10
var _tap_main := false  # …on a damage or healing roll's box

func _tap_now(main := false) -> void:
	_tap_at = Engine.get_process_frames()
	_tap_main = main

func _just_tapped() -> bool:
	return Engine.get_process_frames() - _tap_at <= 1

# The next d20's box has no Cancel: a concentration save (closed, its own sheet asks again: _conc_roll).
var _must := false
# …and it comes back when it's closed (a tap outside, Back, the number pad's Cancel): the slot is spent and this roll says
# what the spell does. A ray after the first, a twin's second attack, a Dispel Magic's check (Duet's night list, 2026-12-29:
# closing one lost it, or got out of Contact Other Plane's save).
var _due_now := false

# A box asked before anything is spent, whose dice come later (a spell with no to-hit, a damage tapped on its own):
# whose they are, so their own box doesn't ask again (_ahead_now). Cancel there leaves everything as it was.
var _ahead := ""

func _box_ahead(of: String, title: String, dice: String, plus: int, note := "") -> bool:
	_ahead = ""
	var more := {"title": title, "note": note, "cancel": true, "die": int(dice.get_slice("d", 1)),
		"sub": dice + (" %s %d" % ["+" if plus > 0 else "−", absi(plus)] if plus != 0 else "")}
	if not await _box(more, true):
		return false
	_ahead = of
	return true

func _ahead_now(title: String) -> bool:
	if _ahead == "" or not title.begins_with(_ahead):
		return false
	_ahead = ""
	_tap_now(true)
	return true

# The to-hit just rolled, on its damage's box ({was: "14 + 5 = 19", was_for}); any roll message clears it (_toast).
var _box_was := {}

# Before damage or healing. Closed (false): the app rolls all the same, own dice or not: a hit or a spent slot isn't lost.
func _dmg_box(title: String, dice: String, plus: int, note := "") -> bool:
	_throw_word = " healing" if title.to_lower().contains("healing") else (" damage" if title.contains(" damage") else "")
	if _ahead_now(title):
		return true
	var said := dice + (" %s %d" % ["+" if plus > 0 else "−", absi(plus)] if plus != 0 else "")
	var more := {"title": title, "sub": said, "note": note, "die": int(dice.get_slice("d", 1))}
	if _box_was.size() and not title.ends_with(" healing"):
		more.merge({"was": _box_was.was, "was_for": _box_was.was_for, "sub": "", "btn": "Roll the damage, " + said}, true)
	_box_was = {}
	return await _box(more, true)

# One dart's or ray's damage, with the tap that rolled it: on the pad with own dice, unless Empowered Spell needs to
# know each die (_empower).
func _each_dice(expr: String, title: String) -> Array:
	return await _roll_text_real(expr, title) if RollPad.real_dice() and not Metamagic.knows(ch, "Empowered") else _roll_text(expr)

# "2d6 + 3" → ["2d6", 3].
static func _dice_plus(expr: String) -> Array:
	var m := RegEx.create_from_string("^\\s*(\\d+d\\d+)\\s*(?:([+-])\\s*(\\d+))?").search(expr)
	return [expr, 0] if m == null else [m.get_string(1), int(m.get_string(2) + m.get_string(3))]

# "d20 (14) + 5" → "14 + 5"; two dice are left as they are.
static func _bare_said(said: String) -> String:
	var m := RegEx.create_from_string("^(your )?d20 \\((\\d+)\\)").search(said)
	return said if m == null else m.get_string(2) + said.substr(m.get_end())

# On the box, before the roll: nothing is used up yet.
static func _two_said(r: Dictionary) -> String:
	return "%s: two d20s, the %s one counts (%s)" % ["Advantage" if r.mode == "adv" else "Disadvantage", "higher" if r.mode == "adv" else "lower", str(r.why).replace(" (used up now)", "")] if r.mode != "" else ""

# With real dice, two d20s: what the pad asks for, and what to say of the one they kept. r: core/play.gd roll_d20's.
static func _two_dice(r: Dictionary) -> String:
	return "%s: roll two d20s and keep the %s. (%s)" % ["Advantage" if r.mode == "adv" else "Disadvantage", "higher" if r.mode == "adv" else "lower", r.why] if r.mode != "" else ""

static func _kept(r: Dictionary, n: int) -> String:
	return "%s (%s): you kept %d" % ["Advantage" if r.mode == "adv" else "Disadvantage", r.why, n] if r.mode != "" else ""

# A d20 roll: [text "d20 (14) + 5 = 19", total, the d20 that counts, lines [[text, Color]...]
# to show before it (advantage, disadvantage, exhaustion, an automatic fail), its mode].
# With real dice (Settings → Dice), the number pad asks what the d20 showed (ui/roll_pad.gd);
# advantage says to roll two and keep the higher. [] when the player tapped away (no roll).
# extra: "adv" or "dis" the roll's own (a skill's, core/grapple.gd athletics).
func _d20(kind: String, ab: String, bonus: int, title := "", extra := "", more := {}) -> Array:
	_log_id = ""  # (an earlier roll's line, when something could still help that one)
	# An ally's Help on my next check (core/fight.gd help_check_for).
	var hc := _help_check(kind, title, ab)
	if not hc.is_empty():
		more = more.duplicate()
		more["adv"] = (more.get("adv", []) as Array) + [str(hc.name)]
	if kind == "save" and _table() != null and not _table().save_more(ab).is_empty():
		more = more.duplicate()
		more["adv"] = (more.get("adv", []) as Array) + _table().save_more(ab).adv
	var had := Play.next_roll(ch) != ""
	var r := Play.roll_d20(ch, kind, ab, extra, more)
	_gave_up = r.get("brutal", false) == true
	_box_was = {}
	var called := title if title != "" else kind.capitalize()
	var add := bonus - int(r.minus)
	var at := str(_aimed(_table()).get("name", "")) if kind == "attack" and _table() != null and _table().role != "" else ""
	var owed := _due_now
	var must := _must or owed  # a roll that is owed has no Cancel
	_must = false
	_due_now = false
	var asks := {"title": called, "save": ab if kind == "save" and not must else "", "cancel": not must, "sub": ("At %s · " % at if at != "" else "") + "d20" + (" %s %d" % ["+" if add > 0 else "−", absi(add)] if add != 0 else ""),
			"note": "Fails on its own (%s)" % r.fail if str(r.fail) != "" else _two_said(r)}
	var got := {}
	while true:
		var go: bool = await _box(asks)
		if go and RollPad.real_dice():
			got = await RollPad.ask(get_tree(), t, title if title != "" else kind.capitalize(), "d20", bonus - int(r.minus), _two_dice(r))
			# A halfling's 1: rolled again, and the new roll counts (core/play.gd lucky).
			got = await RollPad.lucky_again(get_tree(), t, title if title != "" else kind.capitalize(), bonus - int(r.minus), got, Play.lucky(ch), str(r.mode))
			go = not got.has("cancel")
		if go:
			break
		if not owed or not is_inside_tree():
			Play.unroll(ch, r)  # closed: no roll, and the one-roll mode and "not this time" come back
			return []
		asks["note"] = ("%s. " % str(asks.note) if str(asks.note) != "" and not asks.has("asked") else "") + "The spell is cast already, so this one has to be rolled"
		asks["asked"] = true
		await get_tree().process_frame
	if RollPad.real_dice():
		_tap_now()
		if got.has("n"):
			r.d = int(got.n)
			r.dice = [r.d]
			r.line = _kept(r, r.d)
			if got.has("luck"):
				r.line = (str(r.line) + ". " if str(r.line) != "" else "") + str(got.luck)
			if kind == "check" and more.get("prof", false) == true:
				Play.reliable(ch, r)
			if kind == "check":
				Play.least(ch, ab, r)
			r["real"] = true
	if not hc.is_empty():
		_help_spent(hc)
	if had:
		_roll_spent()
	var d: int = r.d
	_hand.add_d20(r)
	_dice_go.call_deferred()  # with the damage, when that's rolled in the same breath
	DiceMoment.d20(get_tree(), ch, _hand, d, kind, more.get("spell", false) == true)
	var pre := []
	if r.line != "":
		pre.append([r.line, t.success if r.mode == "adv" else (t.danger if r.mode == "dis" else t.text2)])
	# The roll and all that's in it (core/again.gd's words for one).
	var q := {"kind": kind, "ab": ab, "title": title if title != "" else kind.capitalize(), "d": d, "dice": r.dice, "mode": str(r.mode), "bonus": bonus,
		"minus": int(r.minus), "minus_why": str(r.get("minus_why", "exhaustion")), "plus": [], "real": r.get("real", false) == true, "fail": str(r.fail),
		"might": ClassPlay.might(ch, kind, ab), "dc": int(more.get("dc", 0)), "contest": more.get("contest", false) == true, "logs": more.get("logs", false) == true, "missed": kind == "attack" and d == 1, "spell": more.get("spell", false) == true and more.get("power", false) != true}  # (a 1 misses whatever its total)
	if kind == "attack":  # at a creature on the table's map: the DM's device says whether it hit (_send_attack, _turn_watch)
		var dmn = _table()
		q["told"] = dmn != null and dmn.role != "" and not dmn.is_dm() and not dmn.my_target().is_empty()
	# Bless from a Potion of Heroism (core/item_play.gd): a d4 on attack rolls and saving throws.
	var blessed := ItemPlay.bless(ch) if kind in ["attack", "save"] else ""
	if blessed != "":
		var b4: Array = await _roll_text_real("1d4", "Bless")
		if not b4.is_empty():
			q.plus.append([int(b4[1]), "Bless"])
	if kind == "check" and not ItemPlay.chosen(ch, "Guidance", title).is_empty():  # 2024's: the picked skill's checks
		var g4: Array = await _roll_text_real("1d4", "Guidance")
		if not g4.is_empty():
			q.plus.append([int(g4[1]), "Guidance"])
	_dice_said = _said_for(kind, title, Again.total(q))
	# What can still help it (core/again.gd: a bard's die, Indomitable, Tactical Mind…): asked on this roll's result
	# before it goes on (sent to the DM, compared with a DC).
	await _again(q)
	if not is_inside_tree():
		return []  # the sheet was left meanwhile: nothing follows from the roll
	d = int(q.d)
	for n in q.get("notes", []):
		pre.append([n, t.accent])
	var total: int = Again.total(q)
	var bare: int = Again.total(q.merged({"might": 0}, true))
	var txt := Again.said(q) + " = %d%s" % [bare, "  natural 20!" if d == 20 else ("  natural 1" if d == 1 else "")]
	if total > bare:
		txt += "; Indomitable Might: %d, your Strength score" % total
	# Attacking ends a Potion of Invisibility (and 2014's Ring of Invisibility).
	if kind == "attack":
		# …and hiding, hit or miss (both years: core/hide.gd). A Thief's Stealth Attack may keep it (_sneak_leave).
		_hid_was = Hide.rec(ch)
		var seen := ItemPlay.broken_by(ch, "attack").filter(func(n): return n != "Hidden")
		if _hid_was.size():
			pre.append(["Attacking gives you away: you're not hidden any more", t.text2])
			_status_saved.call_deferred()
		if seen.size():
			pre.append(["Attacking ends your %s" % " and ".join(seen) + (": you're visible" if seen != ["Sanctuary"] else ""), t.text2])
			_status_saved.call_deferred()  # the Invisible chip goes now, not at the next rebuild
	if r.fail != "":
		pre.append(["Fails on its own (%s)" % r.fail, t.danger])
	if r.skipped != "":
		pre.append(["Left out this time: " + r.skipped, t.text2])
	if kind == "attack":  # its damage's box says it (_dmg_box)
		_box_was = {"was": _bare_said(Again.said(q)) + " = %d%s" % [bare, "  natural 20!" if d == 20 else ""], "was_for": called}
	_last_d20 = {"d": d, "bonus": bonus, "minus": int(r.minus), "ms": Time.get_ticks_msec(), "prof": kind == "check" and more.get("prof", false) == true,
		"minus_why": str(r.get("minus_why", "exhaustion")), "dice": (q.dice as Array).duplicate(), "mode": str(r.mode), "plus": q.plus, "title": title if title != "" else kind.capitalize(), "kind": kind, "ab": ab, "real": r.get("real", false) == true}
	# A 20 or a 1 sounds (core/sfx.gd); an attack's at a table with a target as the attack lands on
	# the map (its critical hit, its womp), or after a moment if that doesn't come.
	if (d == 20 or d == 1) and (r.get("real", false) or not DiceHand.on()):  # (a 3D die sounds as it lands)
		var net = _table()
		if kind == "attack" and net != null and net.role != "" and not net.my_target().is_empty():
			Sfx.natural_later(get_tree(), d)
		else:
			Sfx.natural(get_tree(), d)
	# Stroke of Luck, 2014: a 1 it made a hit doesn't miss, and isn't a critical one either: a 2 to whoever asks.
	return [txt, total, 2 if q.get("sure", false) and d == 1 else d, pre, str(r.mode), q.get("sure", false) == true]

# What can still help this roll (core/again.gd; ui/again.gd has the card and its dice), asked before it goes on. With
# no DC known the player says whether it failed: the roll is in History first (q.logs), so the DM can answer. Not
# in the intro tour's practice. q is changed: core/again.gd.
var _log_id := ""  # the History line that roll has already (_check_said puts what it came to on the same one)

func _again(q: Dictionary) -> void:
	var opts: Array = Again.options(ch, q)
	if opts.is_empty() or not is_inside_tree() or load("res://ui/tour.gd").running(get_tree()) != null:
		return
	var hold: Node = HoldTurn.start(self)
	await _again_ask(q, opts)
	HoldTurn.let_go(hold)

func _again_ask(q: Dictionary, opts: Array) -> void:
	await _dice_wait()  # the roll seen before the question
	if not is_inside_tree():
		return
	var net = _table()
	if q.get("logs", false) and int(q.get("dc", 0)) <= 0 and net != null and net.role != "" and opts.any(func(o): return o.failed):
		_log_id = net.new_id()
		_check_said(str(q.title), [Again.said(q) + " = %d" % Again.total(q), Again.total(q), 0, []])  # (0: its natural 20 or 1 is told with what it comes to)
	var had := {"n": (q.get("used", []) as Array).size()}
	var up := {}
	await AgainUi.offer(get_tree(), t, ch, q, func(box: Control): up["h"] = _sheet(box), func():
		if is_instance_valid(up.get("h")):
			up.h.queue_free(), _hand, func():
		_dice_said = _said_for(str(q.kind), str(q.title), Again.total(q))
		await _dice_wait())
	if (q.used as Array).size() > int(had.n):
		_status_saved()

var _last_d20 := {}  # the last d20 roll, for 2024's Heroic Inspiration reroll

# The rail's attack: the to-hit and the damage in one message, each in its own colour. A
# natural 20 rolls the damage dice twice (a critical hit); a natural 1 misses.
# bonus: the bonus action it is (the turn strip's "Off-hand attack"), not an attack of the Action.
# opp: an opportunity attack (ui/opp_card.gd): at the one leaving my reach, no question, with my
# reaction (not the turn's Attack).
# free: 2024's Weapon Mastery (core/mastery.gd), an attack that takes neither an attack of the Action nor
# the bonus action: "Nick" (the off-hand attack as part of the Attack action), "Cleave" (at a second
# creature beside the one just hit, aimed at already: _cleave_ask). And "Throw", a flask of 2014's: the whole
# action (ui/turn_ui.gd _gear_do asked for it already).
func rail_attack(a: Dictionary, bonus := "", opp := false, free := "") -> void:
	if a.has("off"):  # a Sun Blade with no blade out, a cloud's (core/engine.gd)
		_toast(str(a.name), str(a.off), "")
		return
	if a.has("power"):
		await _beast_power(a)
		return
	if free in ["", "Nick"]:
		a = _bow_now(a)
	# A cantrip on the rail. Cast already, so no words now: Produce Flame's fire hurled from the hand, a readied one let go.
	var cast_before: bool = Play.held_spell(ch) == str(a.name) or (str(a.name) == "Produce Flame" and ItemPlay.has_spell(ch, "Produce Flame"))
	if str(a.get("kind", "")) == "spell" and _no_casting(str(a.name), {}, rail_attack.bind(a, bonus, opp), false, cast_before):
		return
	if opp:
		a = a.merged({"opp": true})  # off my turn, at the one leaving my reach: its conditions count (_target_fx)
	var rd: bool = not opp and bonus == "" and free == "" and _table() != null and not _table().lock_off and _table().readied(a)
	if rd and _ready_wrong(str(a.name), str(a.get("kind", "")) == "spell"):
		return
	if rd:
		a = a.merged({"readied": true})  # with my reaction, at my target (_target_fx)
	# 2014's Net: its one attack is the whole action too, unless it's Haste's.
	var tu0: Dictionary = _table().my_turn() if _table() != null else {}
	var whole: bool = free == "Throw" or (a.get("whole", false) == true and not opp and not rd and bonus == "" and (not tu0.get("hasteAtk", false) or _table().haste_made(tu0)))
	if free == "":
		if _blocked("reaction" if opp else ("bonus" if bonus != "" else ("action" if whole else "attack")), 0 if opp or bonus != "" else _beams(a), {} if opp or bonus != "" else a):
			return
		if bonus != "" and _table() != null and _table().one_attack() and int(tu0.get("attacks", 0)) > 0:  # 2014's Slow: the off hand's is a second one
			_toast(str(a.name), _table().act_block("attack"), "")
			return
		if not opp and bonus == "" and _loading_block(a):
			return
	elif free == "Nick" and _blocked("turn"):
		return
	if await _ammo_block(a):
		return
	var aimed := opp or free == "Cleave"  # at the one aimed at now, no question
	var tg0: Dictionary = _table().my_target() if aimed and is_inside_tree() else {}
	var at: String = (" → " + str(tg0.get("name", ""))) if aimed else await _aim_first(str(a.name), TargetPick.attack_reach(a), TargetPick.attack_reach_max(a))
	if aimed:
		at = await _charm_stop(str(a.name), at, str(tg0.get("id", "")))
	if at == "-":
		if opp and _table() != null:
			_table().use_reaction(false)  # (the card had spent it)
		return
	a = await _typed(a)
	if a.has("beast") and not opp:
		a = await _ran(a)
	if a.is_empty():
		if opp and _table() != null:
			_table().use_reaction(false)
		return
	if rd:
		if _ready_gone(str(a.name), a):
			return
		_table().ready_use(a, _beams(a))
	var si := _spell_at(str(a.name)) if str(a.get("kind", "")) == "spell" and Hide.total(ch) > 0 else -1
	var spoke := si >= 0 and _spoke(s.spells[si])
	var h: Array = await _hit_roll(int(a.toHit) + _hit_vs(a), "%s to hit" % a.name, a)
	if h.is_empty():
		if spoke:
			_unspoke()
		if opp and free == "" and _table() != null:
			_table().use_reaction(false)  # tapped away from its to-hit: no attack, the reaction kept (the review, 2026-12-17)
		elif rd:
			_table().ready_back()
		return
	if rd and str(a.get("kind", "")) == "spell":
		h[3].append_array(_ready_held())
	if spoke:
		h[3].append(["Its words give you away: you're not hidden any more", t.text2])
		_status_saved.call_deferred()
	Play.count_use(ch, "a:" + str(a.name))
	Effects.rage_kept(ch, "attack", _table() != null and _table().is_my_turn())  # an attack keeps Rage going
	var am: Array = _ammo_used(a)
	var coat := GearUse.coat_on(ch, str(a.name)).duplicate()
	GearUse.coat_shot(ch, str(a.name))
	_changed_quiet()
	if str(a.name) == "Produce Flame" and ItemPlay.broken_by(ch, "hurl").size():  # 2014: "doing so ends the spell"
		_status_saved.call_deferred()
	if a.get("spent") is Callable:
		a.spent.call()  # 2024's True Strike: its cast (_true_strike)
	elif opp or rd:
		pass  # the reaction (ui/opp_card.gd marked it, or ready_use above)
	elif whole:
		_turn_used("whole", a)
	elif free != "":
		if free == "Nick" and _table() != null and not _table().my_turn().is_empty():
			_table().my_turn()["nicked"] = true
			_table().my_turn().did.append("Nick: " + str(a.name))
			_table().turn_changed.emit()
	elif bonus != "":
		for tu in get_tree().get_nodes_in_group("cc_turn_ui"):
			tu._bonus_mark("bonus", bonus)
	else:
		_turn_used("attack", a)
		_loading_used(a)
	var mast := Mastery.sent(ch, a)
	var half := _half_on_miss(a)
	if h[2] == 1 and half:
		var hd: Array = await _damage_roll(a, false)
		_toast(a.name + at, h[3] + [[h[0], hit_col()], ["A natural 1: it misses, and deals half of it (Potent Cantrip)", t.danger], ["Damage: " + hd[0], dmg_col()]] + _emp_atk.lines + am,
			[[str(h[1]), hit_col()], [" / ", t.text2], [str(int(hd[1]) / 2), dmg_col()]])
		_send_attack(str(a.name), int(h[1]), false, int(hd[1]), _dmg_type(a), false,
			{"rolls": _hit_rolls(h) + [CombatLog.roll("damage", str(hd[0]))], "nat1": true, "miss_half": true}.merged(_emp_watch(int(_emp_atk.cost), true)))
		return
	if h[2] == 1:
		var gz := Mastery.graze(mast)
		_toast(a.name + at, h[3] + [[h[0], hit_col()], ["A miss, no damage." if gz <= 0 else "A miss. Graze: %d %s all the same" % [gz, _dmg_type(a)], t.text2]] + am,
			[[str(h[1]), hit_col()]] + ([[" / ", t.text2], [str(gz), dmg_col()]] if gz > 0 else []))
		if gz > 0 and _to_dm():
			# Graze deals its damage on a natural 1 too: this miss goes to the DM's device, which writes its line.
			_send_attack(str(a.name), int(h[1]), false, 0, _dmg_type(a), false, {"rolls": _hit_rolls(h), "mastery": mast, "nat1": true})
			return
		_miss_fx(str(a.name), _dmg_type(a))
		_nat1_said(str(a.name), h)
		return
	a = await _sacred_hit(a)
	# Paralyzed or unconscious, and you're within 5 ft: a hit is a critical hit (its dice doubled; the
	# DM's card still compares the roll with its AC).
	# A Champion's 19 (or 18) is one too if it hits, the same way (core/play.gd crit_range).
	var cr := Play.crit_range(ch, a)
	var by_range: bool = h[2] != 20 and int(h[2]) >= int(cr.min)
	var auto: bool = h[2] != 20 and (_target_fx(a).get("crit", false) == true or by_range)
	var dm: Array = await _damage_roll(a, h[2] == 20 or auto)
	var emp := _emp_atk
	var brutal: bool = _brutal != "" and _brutal == str(a.name)
	var rr: Dictionary = await _rider_roll(a, h[2] == 20 or auto, str(h[4]) if h.size() > 4 else "?", h[2] == 20)
	_reduced(dm, rr)
	if brutal:
		await _brutal_dice(a, h[2] == 20 or auto, rr)
	# Divine Smite: at a table it waits for the DM's device to say it hit (_smite_ask); the user's
	# test, 2026-12-16: this one-tap attack never asked.
	await _smite(a, h[2] == 20 or auto, true, rr)
	await _gift(a, h[2] == 20 or auto, true, rr)
	_coat(a, h[2] == 20 or auto, rr, coat)
	await _slay(a, rr)
	_feeble(a, dm, rr)
	await _after(a, true, int(h[1]), int(dm[1]) + int(rr.add), rr, h[2] == 20 or auto)
	_dmg_thrown(dm, int(rr.add))
	if free in ["", "True Strike"]:
		_cleave_watch(a if free == "" else _plain_swing(a))
	_send_attack(str(a.name), int(h[1]), h[2] == 20, int(dm[1]) + int(rr.add), _dmg_type(a), false,
		{"rolls": _hit_rolls(h) + [CombatLog.roll("damage", str(dm[0]))] + _said_rolls(rr.lines), "parts": rr.parts, "mastery": mast, "critical": h[2] == 20 or auto}.merged({"miss_half": true} if half else {}).merged(GearUse.on_hit("net", _rules() == "2024") if a.has("net") else {}).merged({"wm": "magic"} if a.has("ammo") else {}).merged({"melee": true} if a.get("opp", false) == true and a.get("ranged", false) != true else {}).merged(_emp_watch(int(emp.cost), half)))  # (its last magic arrow is gone from the bow by now)
	if half:
		h[3].append(["On a miss, half of it all the same (Potent Cantrip)", t.text2])
	var ml := Mastery.if_line(ch, a)
	if ml != "":
		h[3].append([ml, t.accent])
	if by_range:
		h[3].append(["A critical hit if it hits: %s, %d-20 (its dice doubled)" % [str(cr.why), int(cr.min)], t.accent])
	elif auto:
		h[3].append(["A critical hit if it hits: it can't move and you're within 5 ft (its dice doubled)", t.accent])
	_toast(a.name + at, h[3] + [[h[0], hit_col()], ["Damage: " + dm[0], dmg_col()]] + emp.lines + _rider_lines(rr, int(dm[1])) + am,
		[[str(h[1]), hit_col()], [" / ", t.text2], [str(dm[1]) if dm.size() < 3 else "—", dmg_col()]] + _rider_right(rr))

# A beast's charge or pounce (core/beast_hit.gd run): asked before the roll, since the app counts the feet walked and not
# whether they went straight. Not when it can't have been: it's too big, or on this turn the token hasn't gone that far.
# {} when the question is closed: no attack.
func _ran(a: Dictionary) -> Dictionary:
	var r := BeastHit.run(ch, a)
	if r.is_empty():
		return a
	var net = _table()
	if net != null and net.role != "":
		var tu: Dictionary = net.my_turn()
		var was := U.ag(tu, "from")
		var now: Array = net._my_square()
		if was.size() == 2 and now.size() == 2 and maxi(int(tu.get("moved", 0)), maxi(absi(int(now[0]) - int(was[0])), absi(int(now[1]) - int(was[1]))) * int(net.grid_feet())) < int(r.ft):
			return a
		if _too_big(str(r.get("size", "")), net.my_target()):
			return a
	var more := " and ".join(([("%s %s more" if str(r.do) == "extra" else "%s %s in all") % [str(r.dice), str(r.type)]] if str(r.dice) != "" else [])
		+ (["a %s save, DC %d, or %s" % [str(r.rec.ab).to_upper(), int(r.rec.dc), " and ".join(r.rec.conds)]] if r.has("rec") else ([str(r.cond)] if r.has("cond") else [])))
	var got := await _ask_type(str(a.name), ["yes", "no"], "", {"yes": "Yes", "no": "No"}, "after a %d ft run?" % int(r.ft),
		"%d ft or more straight at it, just before this. A hit is then %s%s." % [int(r.ft), more, " (%s or smaller)" % r.size if r.has("size") else ""])
	if got == "":
		return {}
	return BeastHit.charged(a, r) if got == "yes" else a

# Whether the one aimed at is known to be bigger than size ("Medium"): as it is now, Enlarge and the like in it.
func _too_big(size: String, tg: Dictionary) -> bool:
	return size != "" and not tg.is_empty() and load("res://core/footing.gd").rank(_table(), tg) > load("res://core/grapple.gd").size_rank(size)

# What a beast does with a save in place of an attack roll (core/beast_hit.gd power: 2024's Constrict, Web, Roar): who, its
# dice, and the save on the DM's device, as a spell's. Closed on the way: nothing spent.
func _beast_power(a: Dictionary) -> void:
	var p: Dictionary = a.power
	if _blocked(str(p.turn), 0, a):
		return
	var at := await _aim_first(str(a.name), int(p.feet))
	if at == "-" or not is_inside_tree() or _blocked(str(p.turn), 0, a):
		return
	var tg: Dictionary = _table().my_target().duplicate() if _to_dm() else {}
	if _too_big(str(p.size), tg):
		_toast(str(a.name), "%s is too big: %s or smaller." % [_cap(str(tg.get("name", "it"))), str(p.size)], "")
		return
	var r: Array = await _roll_text_real(str(p.dice), "%s damage" % a.name, true) if str(p.dice) != "" else ["", 0]
	if r.is_empty() or not is_inside_tree():
		return
	if str(p.turn) != "turn":
		_turn_used("whole" if str(p.turn) == "action" else "attack", a)
	var dmg := "%s %s" % [r[0], p.type]
	var on := " and ".join((["the damage"] if str(p.dice) != "" else []) + p.cond) + (" (%s)" % p.note if str(p.note) != "" else "")
	var lines := [["Damage: " + dmg, dmg_col()]] if str(p.dice) != "" else []
	lines.append(["A %s save, DC %d%s, or %s" % [str(p.save).to_upper(), int(p.dc), ", if it's %s or smaller" % p.size if str(p.size) != "" else "", on], t.text2])
	if str(p.again).begins_with("Recharge"):
		lines.append(["%s: a d6 as each of your turns starts brings it back" % p.again, t.text2])
	_toast(str(a.name) + at, lines, [[str(r[1]), dmg_col()]] if str(p.dice) != "" else "")
	_send_attack("%s's %s" % [a.beast, a.name], null, false, int(r[1]), str(p.type), true, {"save_ab": str(p.save), "dc": int(p.dc), "half": p.half, "cond": p.cond, "cond_note": str(p.note),
		"till": str(p.till), "aim": tg, "rolls": [CombatLog.roll("damage", dmg)] if str(p.dice) != "" else []})

# A cantrip on the rail with a type to pick each time (2024's Sorcerous Burst), asked as its cast asks it: its damage
# is that type's, with Elemental Affinity when it's theirs (the review, 2026-12-25: it went to the DM with no type,
# so no resistance ever counted). {} when the question is closed: no attack.
func _typed(a: Dictionary) -> Dictionary:
	if str(a.get("kind", "")) != "spell" or _dmg_type(a) != "":
		return a
	var i := _spell_at(str(a.name))
	var picks = U.dg(SrdSpells.find(str(a.name), Edition.of(ch)), "damage").get("choose")
	if i < 0 or not (picks is Array) or s.spells[i].computed.damage == null:
		return a
	var typ := await _ask_type(str(a.name), picks, str(ch.spells[i].get("lastType", "")))
	i = _spell_at(str(a.name))
	if typ == "" or i < 0:
		return {}
	ch.spells[i]["lastType"] = typ
	_changed_quiet()
	var dm: Dictionary = _as_cast(i).computed.damage
	var add := int(dm.bonus) + int(dm.get("once", 0))
	return a.merged({"damage": "%s%s %s" % [str(dm.dice), U.signed(add) if add else "", typ.capitalize()]}, true)

# A cantrip on the rail whose miss still deals half its damage: a 2024 evoker's (core/class_play.gd potent_cantrip).
func _half_on_miss(a: Dictionary) -> bool:
	if str(a.get("kind", "")) != "spell":
		return false
	for x in U.ag(ch, "spells"):
		if x is Dictionary and str(x.get("name", "")) == str(a.name) and int(U.num(x.get("level"))) == 0:
			return ClassPlay.potent_cantrip(ch, x, "miss")
	return false

# A d20 check, save or attack (a skill, an ability, initiative, the spell attack): d20 + bonus,
# with advantage or disadvantage when something gives it.
# more.hide: it's a Hide (core/hide.gd): [what it takes, by what] (hide_cost), or "skill", the Skills tab's Stealth.
# more.sight: it may be by sight (Perception): asked first where it's dim or dark on the map (_by_sight).
# False: the dice pad was closed, nothing rolled.
func _roll_check(title: String, bonus: int, kind := "check", ab := "", more := {}) -> bool:
	if more.has("sight"):
		more = await _by_sight(title, more)
		if more.is_empty():
			return false
	# During the intro tour (ui/tour.gd: "Tap any number to roll it") a roll is practice: shown, but
	# not in the table's History.
	var practice: bool = is_inside_tree() and load("res://ui/tour.gd").running(get_tree()) != null
	_log_id = ""
	var r: Array = await _d20(kind, ab, bonus, title, "", more.merged({"logs": kind != "init"}))
	if r.is_empty():
		return false
	if int(more.get("dc", 0)) > 0:  # one the rules give (a tool's): how it went, here and in History
		var made: bool = int(r[1]) >= int(more.dc)
		r[3].append(["DC %d: %s" % [int(more.dc), "it works" if made else "it doesn't work"], t.success if made else t.danger])
	var hid := _hide_done(int(r[1]), more.hide) if more.has("hide") and not practice and _table() != null and _table().role != "" else {}
	if more.has("act") and not practice and _table() != null:
		hid = _act_done(str(more.act[0]), str(more.act[1]))
	if practice:
		pass
	elif kind == "init":
		_initiative_rolled(r)  # its History line comes with the turn order's (core/table_net.gd "init")
	else:
		_check_said(title, r, hid.get("e", {}))
	var col: Color = hit_col() if kind == "attack" else t.text
	if hid.has("undo"):
		_dice_go()
		_hand.then(_toast_now.bind(title, r[3] + [[r[0], col]] + hid.lines, [[str(r[1]), t.accent]], 8.0, hid.undo))
	else:
		_toast(("Practice · " if practice else "") + title, r[3] + [[r[0], col]] + hid.get("lines", []), [[str(r[1]), t.accent]], 7.0 if hid.size() else 4.0)
	return true

# ---------- hiding (core/hide.gd; the user's pick D, 2026-12-10: mockups/shots/app/stealth-options.jpg) ----------

# A Perception check in dim light or the dark (core/hide.gd gloom): by sight, or by ear and nose? {}: not rolled.
func _by_sight(title: String, more: Dictionary) -> Dictionary:
	var g: String = load("res://core/hide.gd").gloom(get_tree(), ch) if is_inside_tree() else ""
	if g == "":
		return more
	var dim := g == "dim"
	var got := await _ask_type(title, ["sight", "not"], "", {"sight": "By sight: disadvantage" if dim else "By sight: it fails", "not": "Not by sight"},
		"by sight?", "It's %s where your token stands. If what you look at is lit, pick Not by sight." % g)
	if got == "sight" and not dim:
		var paid: Dictionary = _act_done(str(more.act[0]), str(more.act[1])) if more.has("act") and _table() != null else {}  # the Search is made, and fails
		_toast(title, "By sight it fails: it's too dark to see." + (" Your action is used." if paid.size() else ""), "")
	if got == "" or (got == "sight" and not dim):
		return {}
	return more.merged({"dis": (more.get("dis", []) as Array) + ["dim light"]}, true) if got == "sight" else more

# What hiding takes now: ["", ""] with no fight, ["bonus", "Cunning Action"] (Vanish too) while the bonus action is
# there, else ["action", ""].
func hide_cost() -> Array:
	var net = _table()
	if net == null or not net.in_fight() or net.my_entry().is_empty():
		return ["", ""]
	for e in load("res://core/bonus.gd").options(ch, s):
		if "Hide" in e.get("btns", []) and net.act_block("bonus") == "":
			return ["bonus", str(e.name)]
	return ["action", ""]

# The Hide action: the turn's lists (ui/turn_ui.gd), the token's menu (ui/map_menu.gd). False: not rolled.
func hide_go(cost := hide_cost()) -> bool:
	if str(cost[0]) != "" and _blocked(str(cost[0])):
		return false
	for sk in s.get("skills", []):
		if str(sk.get("id", "")) == "stealth":
			return await _roll_check("Stealth: hide", int(sk.total), "check", str(sk.get("ability", "dex")), {"adv": sk.get("advFrom", []), "dis": sk.get("disFrom", []), "prof": U.num(sk.get("prof")) >= 1, "hide": cost})
	return false

# The Search and Influence actions (core/checks.gd ACTION_SKILLS): the skill first, then its roll, and the action with it.
# Influence waits for the DM, who says how the creature feels (core/table_net.gd influence); with no DM on another
# device it's rolled at once.
func act_check(what: String) -> bool:
	if _blocked("action"):
		return false
	var words := {}
	for sk in s.get("skills", []):
		if str(sk.get("id", "")) in Checks.ACTION_SKILLS[Edition.of(ch)].get(what, []):
			words[str(sk.id)] = "%s %s" % [str(sk.name), U.signed(int(sk.total))]
	var got := await _ask_type(what, Checks.ACTION_SKILLS[Edition.of(ch)].get(what, []).filter(func(k): return words.has(k)), "", words, "with which skill?",
		"A tap rolls it." if what == "Search" else "Say whom, and what you want. The DM says how they feel about you, then you roll.")
	var net = _table()
	if got == "" or net == null or _blocked("action"):  # (the turn may have gone on while it was asked)
		return false
	if what == "Influence" and net.role != "" and not net.is_dm() and net.dm_device() != "":
		net.turn_use("action", what)
		net.influence(str(_skill_of(got).get("ability", "cha")), got)
		return true
	return await act_roll(what, got)

func _skill_of(id: String) -> Dictionary:
	for sk in s.get("skills", []):
		if str(sk.get("id", "")) == id:
			return sk
	return {}

# line: the Influence that nobody answered ("Roll it now" in the history): its action is used already.
func act_roll(what: String, skill: String, line := "") -> bool:
	var sk := _skill_of(skill)
	if sk.is_empty():
		return false
	return await _roll_check("%s: %s" % [str(sk.name), what.to_lower()], int(sk.total), "check", str(sk.get("ability", "")), {"adv": sk.get("advFrom", []), "dis": sk.get("disFrom", []), "prof": U.num(sk.get("prof")) >= 1, "act": [what, line]} \
		.merged({"sight": true} if skill == "perception" else {}))

# It's rolled: the action goes, with no "Not used after all" and another try.
func _act_done(what: String, line: String) -> Dictionary:
	var net = _table()
	if line != "":
		net.log_put({"id": line, "answered": true, "said": "rolled"})
		return {}
	if net.my_turn().is_empty():
		return {}
	net.turn_use("action", what)
	net.my_turn()["rolls"] = int(net.my_turn().get("rolls", 0)) + 1
	return {"lines": [["Your action", t.text2]], "e": {"cost": "action"}}

# A Stealth roll came to n: hidden or not, what the turn paid, and what's said: {lines, e: for its History line,
# undo: the Skills tab's, for a roll that was for something else}.
func _hide_done(n: int, how) -> Dictionary:
	var net = _table()
	var skill: bool = how is String
	var cost: Array = hide_cost() if skill else how
	if skill and str(cost[0]) != "" and net.act_block(str(cost[0])) != "":
		return {"lines": [["Just the roll: in a fight, hiding takes your action, on your turn", t.text2]]}
	var what := "Hide" if str(cost[0]) != "bonus" else "Bonus: %s: Hide" % str(cost[1])
	if str(cost[0]) != "":
		net.turn_use(str(cost[0]), what)
		if not skill and str(cost[0]) == "action" and not net.my_turn().is_empty():
			net.my_turn()["rolls"] = int(net.my_turn().get("rolls", 0)) + 1  # rolled: no "Not used after all" and another try
	var ok := Hide.made(ch, n)
	var c := Checks.of("hide")
	var y24 := Edition.is_2024(ch)
	var lines := [[("Hidden. It takes a Perception check of %d to find you" if y24 else "Hidden from those with a passive Perception under %d") % n, t.accent] if ok else ["%s It takes %d" % [str(c.fail), int(c.dc)], t.danger]]
	var why := Hide.seen_said(Hide.seen_by(get_tree())) if ok and not Play.has_condition(ch, "Invisible") else ""
	if why != "":
		lines.append([why, t.text2])
	if str(cost[0]) != "":
		lines.append(["Your action" if str(cost[0]) == "action" else "Your bonus action (%s)" % str(cost[1]), t.text2])
	var was := Hide.total(ch)
	if ok:
		_hand.then(net.hide_me.bind(n))
	var out := {"lines": lines, "e": {"said": str(c.ok if ok else c.fail).trim_suffix(".").to_lower(), "note": why, "cost": {"": "", "action": "action", "bonus": "bonus action"}[str(cost[0])]}}
	if skill:
		if _log_id == "":
			_log_id = net.new_id()
		out["undo"] = _hide_undo.bind(was, str(cost[0]), what, _log_id)
	return out

func _hide_undo(was: int, cost: String, what: String, log_id: String) -> void:
	var net = _table()
	if net == null or net.role == "":
		return
	net.hide_me(was)
	net.log_put({"id": log_id, "undone": true})
	var tu: Dictionary = net.my_turn()
	var j: int = (tu.get("did", []) as Array).rfind(what)
	if cost == "" or j < 0:
		return  # nothing paid, or the turn's over
	tu.did.remove_at(j)
	if cost == "bonus":
		tu.bonus = false
		tu.erase("bonus_by")
	else:
		tu["acts"] = maxi(0, net.other_acts(tu) - 1)
		tu["action"] = int(tu.acts) > 0
	net.turn_changed.emit()

var _hid_was := {}  # what the last attack roll ended (_d20)
var _heard := {}  # and the last spell cast (_spoke), for a cast taken back
var _broke := []  # …and what else it ended (an Invisibility, 2024's Sanctuary: core/item_play.gd broken_by)

# A spell with a spoken part ends hiding, before its own attack roll (2024: "a spell with a Verbal component"; 2014:
# "you give away your position if you make noise"). Not a Subtle one. True when it did.
func _spoke(sp: Dictionary) -> bool:
	_heard = {}
	if Hide.total(ch) <= 0 or not Hide.voiced(sp, ch) or Materials.subtle == Materials.key(sp):
		return false
	_heard = Hide.rec(ch)
	Hide.stop(ch)
	return true

# What casting it ends, done and in words: hiding, an Invisibility (a ritual's, one readied; _cast says its own).
func _cast_ends(sp: Dictionary) -> Array:
	var out := [["Its words give you away: you're not hidden any more", t.text2]] if _spoke(sp) else []
	var unseen := ItemPlay.broken_by(ch, "cast")
	if unseen.size():
		out.append(["Casting ends your %s" % " and ".join(unseen) + (": you're visible" if unseen != ["Sanctuary"] else ""), t.text2])
	return out

func _unspoke() -> void:
	var back := _broke + ([_heard] if not _heard.is_empty() else [])
	_broke = []
	_heard = {}
	if back.size():
		ItemPlay.undo_end(ch, back)

# A check or save rolled on the sheet at a table goes in History with its dice (the roll log; the
# user, 2026-12-11: "for each roll ... all honestly"): "Kheldar: Athletics check · 17".
# more: what came of it (_hide_done): said, cost, and a note among its rolls.
func _check_said(title: String, r: Array, more := {}) -> void:
	var net = _table()
	if net == null or net.role == "":
		return
	_dice_go()
	var e := {"k": "check", "who": str(U.dg(ch, "identity").get("name", "")), "what": title, "total": int(r[1]), "dev": net.my_id(),
		"rolls": _said_rolls(r[3] + ([[more.note]] if str(more.get("note", "")) != "" else [])) + [CombatLog.roll("", str(r[0]))], "at": Time.get_unix_time_from_system()}
	e["nat"] = int(r[2]) if int(r[2]) in [1, 20] else 0  # its heart (core/naturals.gd)
	for k in ["said", "cost"]:
		if str(more.get(k, "")) != "":
			e[k] = str(more[k])
	if _log_id != "":
		e["id"] = _log_id
	_hand.then(net.log_put.bind(e))

# The themed d20 button with a skill's bonus; a tap rolls the check.
func _skill_btn(sk: Dictionary, size := 15.0) -> Control:
	var pr: bool = U.num(sk.prof) >= 1
	var b := K.P(t.roll_btn, K.HB(4, [K.center_v(K.icon("d20", t.accent, 13)), K.L(U.signed(sk.total), t.fn, size, t.accent if pr else t.text)]), [8, 4, 8, 4])
	b.custom_minimum_size.x = 64 * K.S
	# Rolled with what the sheet says gives it advantage or disadvantage (an item, loud armour).
	K.on_tap(b, _roll_check.bind(sk.name + " check", int(sk.total), "check", str(sk.get("ability", "")), {"adv": sk.get("advFrom", []), "dis": sk.get("disFrom", []), "prof": pr}.merged({"hide": "skill"} if str(sk.get("id", "")) == "stealth" else ({"sight": true} if str(sk.get("id", "")) == "perception" else {}))))
	K.on_hold(b, _skill_card.bind(sk))
	return K.center_v(b)

func _roll_damage(a: Dictionary) -> void:
	# The damage for your own last hit still comes after the turn has moved on (the DM tapped Next
	# first), for a minute; not while the DM has frozen the game.
	var net0 = _table()
	var late_ok: bool = str(_last_hit.get("name", "")) == str(a.name) and Time.get_ticks_msec() - int(_last_hit.get("ms", 0)) < 60000 \
		and net0 != null and not net0.frozen
	if not late_ok and _blocked("turn"):
		return
	a = await _typed(a)
	if a.is_empty():
		return
	a = await _sacred_hit(a)
	var lh := _last_hit
	var recent := hit_goes_with(lh, str(a.name), Time.get_ticks_msec(), _my_turn_key())
	_ahead = ""
	if not recent:  # tapped on its own: it can be taken back
		var one := _dice_plus(str(a.get("damage", "")))
		if RegEx.create_from_string("^\\d+d\\d+$").search(str(one[0])) != null and not await _box_ahead(str(a.name), "%s damage" % a.name, str(one[0]), int(one[1])):
			return
	var dm: Array = await _damage_roll(a, recent and (lh.get("crit", false) or lh.get("auto", false)))
	var emp := _emp_atk
	var rr: Dictionary = await _rider_roll(a, recent and (lh.get("crit", false) or lh.get("auto", false)),
		"?" if not recent else ("miss" if lh.get("miss", false) else str(lh.get("mode", "?"))), lh.get("crit", false) == true)
	_reduced(dm, rr)
	if recent and lh.get("brutal", false) and not lh.get("miss", false):
		await _brutal_dice(a, lh.get("crit", false) or lh.get("auto", false), rr)
	await _smite(a, recent and (lh.get("crit", false) or lh.get("auto", false)), recent and not lh.get("miss", false), rr)
	await _gift(a, recent and (lh.get("crit", false) or lh.get("auto", false)), recent and not lh.get("miss", false), rr)
	if recent and not lh.get("miss", false):
		await _slay(a, rr)
	_feeble(a, dm, rr)
	await _after(a, recent and not lh.get("miss", false), int(lh.get("roll", 0)), int(dm[1]) + int(rr.add), rr, recent and (lh.get("crit", false) or lh.get("auto", false)))
	_dmg_thrown(dm, int(rr.add))
	_toast("%s damage" % a.name, [[dm[0], dmg_col()]] + emp.lines + _rider_lines(rr, int(dm[1])), [[str(dm[1]) if dm.size() < 3 else "—", dmg_col()]] + _rider_right(rr))
	if not (recent and lh.get("miss", false)):
		_send_attack(str(a.name), int(lh.roll) if recent else null, recent and lh.get("crit", false), int(dm[1]) + int(rr.add), _dmg_type(a), false,
			{"rolls": (lh.get("rolls", []) if recent else []) + [CombatLog.roll("damage", str(dm[0]))] + _said_rolls(rr.lines), "parts": rr.parts, "mastery": Mastery.sent(ch, a),
				"critical": recent and (lh.get("crit", false) or lh.get("auto", false))}.merged({"miss_half": true} if recent and _half_on_miss(a) else {}).merged(_emp_watch(int(emp.cost), _half_on_miss(a))))
	_last_hit = {}

var _last_hit := {}  # the last attack roll from the sheet: its damage, tapped next, goes with it

# Does the last to-hit roll go with this damage? The same attack, rolled in the last 90 s or on this
# same turn of yours in a fight (the review, 2026-12-07: "does 17 hit?", a talk with the DM, then the
# damage tapped later reached the DM without its roll).
static func hit_goes_with(lh: Dictionary, attack: String, now_ms: int, turn_key: String) -> bool:
	if lh.is_empty() or str(lh.get("name", "")) != attack:
		return false
	var same_turn: bool = turn_key != "" and str(lh.get("turn", "")) == turn_key
	return same_turn or now_ms - int(lh.get("ms", 0)) < 90000

# The roll log (ui/combat_log.gd roll_lines): a to-hit's lines for History, what came before it
# (advantage: both d20s and why) and the roll itself. The DM's device adds "vs AC 15".
# (d, the d20 that counts, and sure, a miss made a hit, go no further than this device: _turn_watch, _send_attack.)
static func _hit_rolls(h: Array) -> Array:
	return _said_rolls(h[3]) + [CombatLog.roll("to hit", str(h[0])).merged({"d": int(h[2]), "sure": h.size() > 5 and h[5] == true}).merged(
		{"mode": str(h[4]), "dice": h[6]} if h.size() > 6 and str(h[4]) != "" and (h[6] as Array).size() == 2 else {})]

# A natural 1 never reaches the DM (a miss the player's own dice settle): its History line from here,
# "Scimitar (Sela) → Goblin 1 · missed", with the d20.
# mine: not the steed's, whose miss gives no Studied Attacks.
func _nat1_said(what: String, h: Array, at := {}, mine := true) -> void:
	var net = _table()
	if net == null or net.role == "" or net.is_dm():
		return
	var tg: Dictionary = net.my_target() if at.is_empty() else at
	if tg.is_empty():
		return
	if mine:
		_studied_miss(net, {"to_id": str(tg.get("id", "")), "nat1": true})
	# (2024's Sundering Blow: this was "the next attack roll made by another creature".)
	var HC = load("res://ui/hit_card.gd")
	HC.sunder_off(net, str(tg.get("id", "")), HC.sundered(net, str(tg.get("id", "")), str(net.my_entry().get("id", "")) if mine else str(Steed.of(ch).get("id", ""))))
	_dice_go()
	_hand.then(net.log_put.bind({"k": "hit", "from": "%s (%s)" % [what, str(U.dg(ch, "identity").get("name", ""))], "to": str(tg.get("name", "")), "art": str(tg.get("art", "")),
		"monster": true, "miss": true, "undone": false, "rolls": _hit_rolls(h), "roller": net.my_id(), "at": Time.get_unix_time_from_system()}))

# Lines as the sheet's message shows them ([[text, Color]...]) as roll lines.
static func _said_rolls(lines: Array) -> Array:
	var out := []
	for l in lines:
		var txt := str(l[0]) if l is Array and l.size() else str(l)
		if txt.strip_edges() != "":
			out.append(CombatLog.roll("", txt))
	return out

# "fight:round:whose turn" while it's this player's turn in a fight, else "".
func _my_turn_key() -> String:
	var net = _table()
	if net == null or not net.is_my_turn():
		return ""
	return "%s:%d:%s" % [str(net.fight.get("id", "")), int(net.fight.get("round", 0)), str(net.fight.get("cur", ""))]

# Where the page was, once it's laid out again. By its id: the sheet can be made again twice in a
# frame (the window's size changed), and the first one's page is gone by then (tests/text_size_check.gd,
# "Lambda capture … was freed").
static func _scroll_to(id: int, at: int) -> void:
	var sc = instance_from_id(id)
	if sc is ScrollContainer:
		sc.scroll_vertical = at

static func _dmg_type(a: Dictionary) -> String:
	var d := str(a.get("damage", ""))
	return d.get_slice(" ", 1).to_lower() if d.contains(" ") else ""

# The slot level each spell was last cast with, by name: a 2014 rakshasa shrugs off level 6 and lower
# (core/save_edge.gd).
var _lv_of := {}

# The roll and damage go to the DM when this player's token aims at a monster (core/table_net.gd
# send_attack): the DM's device works out hit or miss and the monster's HP goes down at once
# (ui/hit_card.gd player_attack). roll: the attack roll's total, null for none (a total can be under 0:
# a 1 with −2 to hit is −1, a roll; the audit, 2026-12-22: "roll >= 0" sent it as no roll). extra: a
# save's {save_ab, dc, half}; parts: of dmg, a rider's own types (_rider_add), left out when none.
func _send_attack(what: String, roll, crit: bool, dmg: int, type: String, save: bool, extra := {}) -> void:
	# 2024: dealing damage ends Invisibility, at a table or not; your steed's doesn't (extra.steed).
	if dmg > 0 and not extra.get("steed", false) and ItemPlay.broken_by(ch, "damage").size():
		_status_saved.call_deferred()
	extra = extra.duplicate()
	var steed: bool = extra.get("steed", false) == true
	extra.erase("steed")
	# extra.aim: the one it goes to, when it isn't who's aimed at now (a Smite waiting on the DM's
	# device goes to the one the swing hit, though the player aimed elsewhere since).
	var aim: Dictionary = extra.get("aim") if extra.get("aim") is Dictionary else {}
	extra.erase("aim")
	var net = _table()
	if extra.get("mastery") is Dictionary and (extra.mastery as Dictionary).is_empty():
		extra.erase("mastery")
	if net == null or net.role == "" or net.is_dm() or (dmg <= 0 and not _owed(what) and not extra.has("cond") and not extra.get("nat1", false) and not extra.has("after") and not extra.has("then") and not str(U.dg(extra, "mastery").get("p", "")) in Mastery.NO_DAMAGE):
		return  # (a condition on a failed save goes with no damage: Hold Person; Graze's natural 1; a swing something waits on)
	var tg: Dictionary = aim if not aim.is_empty() else net.my_target()
	if tg.is_empty():
		return
	var r := {"who": str(U.dg(ch, "identity").get("name", "")), "attack": what, "to": str(tg.get("name", "")), "to_id": str(tg.get("id", "")),
		"dmg": dmg, "type": type, "crit": crit, "save": save, "glow": _glow_for(what), "spell": _spell_at(what) >= 0}
	if r.spell:
		r["ed"] = _rules()  # what the spell does to a creature's kind is by the caster's rules (core/save_edge.gd)
		r["lv"] = int(_lv_of.get(what, 0))
	else:
		# (The off hand's and Cleave's own names: ui/turn_ui.gd _offhand_list, _cleave_ask. A review, 2026-12-25.)
		for a in s.attacks:
			if str(a.get("name", "")) == what.trim_suffix(" (off-hand)").trim_suffix(" (Cleave)"):
				if not extra.has("wm"):
					r["wm"] = Play.weapon_stuff(ch, a)
				if what.begins_with("Vorpal"):
					r["past"] = "slashing"  # a resistance it ignores (core/monsters.gd after_defences)
				break
		if steed:
			r["wm"] = "plain"
	if extra.get("parts") is Array and (extra.parts as Array).is_empty():
		extra.erase("parts")  # a hit with no parts reads as before
	if roll != null and not steed and _melee_now(what):
		r["melee"] = true  # a Parry, a Heated Body (ui/hit_back.gd)
	r.merge(extra)
	if str(r.get("log", "")) in _line_gave:
		r.erase("log")  # (one casting at several: each its own line)
	if save:
		_heavy_put(r, str(r.to_id))
	_vital_watch(net, r)
	_prey_watch(net, r)
	if roll != null:
		r["roll"] = int(roll)
	var nc := _no_cover(what, save)
	if nc > 0:
		r["no_cover"] = nc
	if roll != null and not steed:
		for w in _after_wait:
			if str(w.name) == what and not w.has("said"):  # its own line in History, by the id it was given
				w["said"] = ("%d %s" % [dmg, type]).strip_edges()
				r["log"] = w.log
				break
		if not r.get("nat1", false) and ClassPlay.repels(ch, what):  # Repelling Blast: the DM's device moves it
			if r.has("mastery"):
				r["mastery"] = (r.mastery as Dictionary).merged({"push": true})  # with what the cantrip leaves on it (Chill Touch)
			else:
				r["mastery"] = {"p": "Push", "mod": 0, "dc": 10}.merged({} if _rules() == "2024" else {"any": true})
		_studied_miss(net, r)
		_walk_watch(net, r)
		_turn_watch(net, r)
	_line_ids(r)
	_dice_go()
	_hand.then(net.send_attack.bind(r))

# Every attack goes with the id its History line is to have (r.log), kept by what waits on it or was used with it: two
# swings with one weapon, or two rays at one creature, are told apart whatever order the DM's device answers in.
var _line_gave := []  # the last ids given out

func _line_ids(r: Dictionary) -> void:
	if str(r.get("log", "")) == "":
		r["log"] = _table().new_id()
	_line_gave.append(r.log)
	if _line_gave.size() > 60:
		_line_gave.pop_front()
	for k in OWED:
		var had := []  # one of each: the next one is the next ray's
		for w in get(k):
			if str(w.get("name", "")) == str(r.attack) and str(U.dg(w, "tg").get("id", "")) == str(r.to_id) and not w.has("sent") and not str(w.get("strike", "")) in had:
				had.append(str(w.get("strike", "")))
				w["sent"] = r.log
	for w in [_sneak, _savage] + _rider_used.values():
		if str(w.get("from", "")) == _line_from(str(r.attack)) and str(w.get("line", "")) == "" and not w.has("sent"):
			w["sent"] = r.log

func _line_from(attack: String) -> String:
	return "%s (%s)" % [attack, str(U.dg(ch, "identity").get("name", ""))]

# A melee attack, a weapon's (not thrown past its reach) or a spell's, as it's made now.
func _melee_now(what: String) -> bool:
	var i := _spell_at(what)
	if i >= 0:
		return str(s.spells[i].get("attack", "")) == "melee" or not _spell_aim(s.spells[i]).ranged
	for a in s.get("attacks", []):
		if a is Dictionary and str(a.get("name", "")) == what.trim_suffix(" (off-hand)").trim_suffix(" (Cleave)"):
			return a.get("ranged", false) != true and not _thrown_far(a)
	return false

# An attack goes to the DM's device now: at a table, not the DM, aimed at someone.
func _to_dm() -> bool:
	var net = _table()
	return net != null and net.role != "" and not net.is_dm() and not net.my_target().is_empty()

# …and it can answer: not while a guest DM's phone is asleep. Then an attack goes as with no table: what a hit does more
# is asked at once, "if it hits", and it's all in the line that says it wasn't delivered.
func _dm_hears() -> bool:
	return _to_dm() and not _table().dm_asleep()

# What an attack being sent has waiting on it (w, in the list key: OWED), for the DM's device to say it hit. Asleep: asked
# once it's sent, "if it hits" (w.iff).
func _wait_on(key: String, w: Dictionary) -> void:
	if _table().dm_asleep():
		w["iff"] = true
		call_deferred(OWED[key].ask, w)
		return
	get(key).append(w)
	_hear(_table(), _verdicts)

# Cover this attack or spell pays no heed to (core/cover.gd ignores, spell_ignores): 0, 2 or 5. The
# DM's card leaves it out.
func _no_cover(what: String, save: bool) -> int:
	var i := _spell_at(what)
	if i >= 0:
		return Cover.spell_ignores(s.spells[i]) if save else Cover.ignores(ch, "spell")
	for a in s.get("attacks", []):
		if a is Dictionary and str(a.get("name", "")) == what:
			if str(ItemPlay.sworn(ch).get("id", "-")) == str(a.get("item", "")) and str(ItemPlay.sworn(ch).get("who", "")) in ["", str(_table().my_target().get("id", ""))]:
				return 5  # an Oathbow at its sworn enemy
			return Cover.ignores(ch, "ranged" if str(a.get("notes", "")).contains("Range (") else "melee")
	return 0

# A weapon's effect on the map burns (ui/fx/attack_fx.gd): Flame Arrows on a bow's or a sling's shot.
func _glow_for(what: String) -> String:
	var w := what.to_lower()
	if Play.concentration(ch) == "Flame Arrows" and (w.contains("bow") or w.contains("sling")):
		return "fire"
	return ""

# A miss the player's own dice settle (a natural 1, never sent to the DM): on every map all the
# same, from their token (or their summoned weapon's) to who they were attacking.
func _miss_fx(what: String, type: String, from_id := "", to_id := "") -> void:
	var net = _table()
	if net == null or net.role == "":
		return
	if to_id == "":
		to_id = str(net.my_target().get("id", ""))
	var r := {"attack": what, "type": type, "dev": net.my_id(), "glow": _glow_for(what), "spell": _spell_at(what) >= 0, "nat1": true}
	if from_id != "":
		r["from_id"] = from_id
	_dice_go()
	_hand.then(load("res://ui/hit_card.gd").attack_fx_line.bind(net, r, to_id, "miss"))

# The area bar's first line: "Fireball · 8d6 fire · DEX DC 14, half on a save".
# dice: a later bolt's own ("4d10 lightning").
func _area_title(sp: Dictionary, dice := "") -> String:
	var pl := SrdSpells.plus_of(ch, sp)  # Ice Storm: "2d8 bludgeoning + 4d6 cold"
	var dm = sp.computed.damage  # null: a condition only (Entangle)
	var bits := [str(sp.name), (dice if dice != "" else str(dm.get("text", "") if dm is Dictionary else "").to_lower()) + ((" + %s %s" % [str(pl.get("dice", "")), str(pl.get("type", "")).to_lower()]) if not pl.is_empty() else "")]
	var sv := str(U.orv(sp.get("save"), ""))
	if sv != "":
		bits.append("%s DC %d%s" % [sv.substr(0, 3).to_upper(), int(U.orv(sp.computed.get("dc"), 0)), ", half on a save" if SrdSpells.half(sp) or ClassPlay.potent_cantrip(ch, sp, "save") else ""])
	return " · ".join(bits.filter(func(x): return str(x) != ""))

# An area spell that landed (ui/area_place.gd): the same damage roll for everyone in it. Each
# monster goes to the DM (one card, a row each: ui/hit_card.gd); a player in it rolls their own
# save on their device (core/table_net.gd send_area_hit), unless Sculpt Spells keeps them safe.
# later: a spell whose damage comes later (Web, Moonbeam): only its look on every map and a line in
# the history, nobody hit. how.save_only: a condition on a failed save and no damage now (Entangle, Web:
# _sc_how), for each creature in it: the monsters' on the DM's card, a player's on their own device.
func _send_area(sp: Dictionary, place: Dictionary, dmg: int, type: String, how: Dictionary, later := false, dice := "") -> void:
	if dmg > 0 and ItemPlay.broken_by(ch, "damage").size():  # as _send_attack: a dragonborn's breath, Land's Aid
		_status_saved.call_deferred()
	var net = _table()
	var only: bool = how.get("save_only", false) == true
	if net == null or net.role == "" or (dmg <= 0 and not later and not how.has("each") and not only):
		return
	how = how.duplicate()
	var not_me: bool = how.get("not_me", false) == true  # 2024 Entangle: "other than you"
	how.erase("not_me")
	var hit_type := "" if only else type
	var each: Dictionary = how.get("each", {})  # what each creature takes of its own (Prismatic Spray), by its token
	how.erase("each")
	var who := str(U.dg(ch, "identity").get("name", ""))
	var names := []
	var ids := []  # and which tokens: two creatures can have one name (core/play_history.gd _show_named)
	var kept := []
	var attacks := []
	# Cover comes from where it lands (a Fireball's middle), or from the caster when it starts there (a
	# cone, a line, Thunderwave): core/cover.gd, on DEX saves.
	var pa: Dictionary = place.get("area", {}) if place.get("area") is Dictionary else {}
	var at = null
	if not (str(pa.get("shape", "sphere")) in ["cone", "line"]) and place.get("from") is Vector2:
		at = pa.at if pa.get("at") is Vector2 else (place.mid if place.get("mid") is Vector2 else null)
	var nc := Cover.spell_ignores(sp)
	var hid := _sightless()
	for tk in (place.monsters if not later or only else []):
		var r := {"who": who, "attack": str(sp.name), "to": str(tk.get("name", "")), "to_id": str(tk.get("id", "")), "dmg": dmg, "type": hit_type, "crit": false, "save": how.has("save_ab"),
			"magic": true, "ed": _rules(), "lv": int(_lv_of.get(str(sp.name), 0)),  # core/save_edge.gd
			"nofx": true}  # the area's own effect plays (Lightning Bolt's bolts down the line), not a shot at one of them
		r.merge(how)
		if how.has("magic"):
			r["magic"] = how.magic  # a dragonborn's breath: no spell
		r.merge(each.get(str(tk.get("id", "")), {}), true)
		if at is Vector2:
			r["origin"] = [at.x, at.y]
		if nc > 0:
			r["no_cover"] = nc
		if U.dg(place, "safe").has(str(tk.get("id", ""))):  # an NPC of the party's, a friend's steed, one left out
			if not (place.get("careful", false) == true and how.get("half", false) == true and how.has("save_ab")):
				if not hid.call(tk):
					kept.append(str(tk.get("name", "")))
				continue
			r["save_by"] = "Careful Spell"
		_heavy_put(r, str(tk.get("id", "")))
		attacks.append(r)
		if hid.call(tk):
			r.merge(_unseen_mark(tk), true)
			continue
		names.append(str(tk.get("name", "")))
		ids.append(str(tk.get("id", "")))
	var hits := []
	for tk in (place.allies if not later or only else []):
		if not_me and tk.get("me", false):
			continue
		var spared: bool = place.safe.has(str(tk.get("id", "")))
		var halved: bool = spared and place.get("careful", false) == true and how.get("half", false) == true and how.has("save_ab")  # 2014's Careful Spell
		if spared and not halved:
			kept.append(str(tk.get("name", "")))
			continue
		var dev: String = str(net.my_id()) if tk.get("me", false) else str(tk.get("owner", ""))
		var h := {"from": "%s's %s" % [who, sp.name], "who": who, "attack": str(sp.name), "to": str(tk.get("name", "")), "dmg": dmg, "type": hit_type, "magic": true}  # a spell
		h.merge(how)
		if h.get("at_turn", false) == true or h.has("cond_again"):
			h["ed"] = _rules()  # (2014's Stinking Cloud goes round corners: core/table_net.gd _zone_shape; which year's Confusion: core/turn_due.gd wild_24)
		if how.has("magic"):
			h["magic"] = how.magic
		var mine: Dictionary = each.get(str(tk.get("id", "")), {})
		h.merge(mine, true)
		_heavy_put(h, str(tk.get("id", "")))
		if halved:
			h["save_by"] = "Careful Spell"
		if h.get("cond") is Array:
			if (h.cond as Array).size() or h.get("at_turn", false) == true:
				h["cond_fail"] = ", ".join(h.cond)  # put on by their own failed save, both of them (core/table_net.gd take_hit)
				h["save_only"] = int(h.dmg) <= 0
				h["from_dev"] = net.my_id()
				if h.get("conc", false) == true:
					net.hold_on(dev, str(h.get("conc_sp", sp.name)))  # off when this concentration ends
			h.erase("cond")
		if str(how.get("save_ab", "")).to_lower().begins_with("dex") and place.get("listed", false) != true:
			var cov := int(TargetPick.cover_of(get_tree(), "" if at is Vector2 else _my_token_id(net), str(tk.get("id", "")), at, true).get("n", 0))
			if cov > nc:
				h["cover"] = cov
		hits.append({"dev": dev, "h": h})
		names.append(str(tk.get("name", "")))
		ids.append(str(tk.get("id", "")))
	# A pool of hit points (2014's Sleep): one message with everyone in it, the players too, for the DM's
	# device to share out (core/hp_pool.gd).
	if int(how.get("pool", 0)) > 0:
		var all: Array = (place.monsters as Array) + (place.allies as Array)
		var shown := all.filter(func(tk): return not hid.call(tk))
		names = shown.map(func(tk): return str(tk.get("name", "")))
		ids = shown.map(func(tk): return str(tk.get("id", "")))
		var marks := {}
		for tk in all:
			if hid.call(tk):
				marks[str(tk.get("id", ""))] = _unseen_mark(tk)
		hits = []
		attacks = [{"who": who, "attack": str(sp.name), "to_id": "", "dmg": 0, "type": "", "crit": false, "save": false, "magic": true, "ed": _rules(),
			"lv": int(_lv_of.get(str(sp.name), 0)), "nofx": true, "ids": all.map(func(tk): return str(tk.get("id", ""))), "marks": marks}.merged(how)] if all.size() else []
	if place.get("listed", false) == true:  # ticked in a list (a wall): no spot on the map for a look of its own
		_dice_go()
		_hand.then(net.area_after.bind(0.0, attacks, hits))
		return
	# The effect plays on every screen first (ui/map_view.gd _area_landed); the damage after it.
	# Its look (ui/fx/spell_fx.gd) in the area's shape, coloured by the damage type (dt).
	var a: Dictionary = place.get("area", {})
	var fx := SpellFx.pick(str(sp.name), type, str(a.get("shape", "sphere")))
	var e := {"k": "area", "who": who, "name": str(sp.name), "in": names, "in_ids": ids, "safe": kept, "fx": fx, "dt": SpellFx.tint(str(sp.name), type), "at": Time.get_unix_time_from_system(),
		"dev": net.my_id()}  # its sound plays here (core/sfx.gd)
	e.merge(Area.to_entry(a) if not a.is_empty() else {"shape": "sphere", "feet": int(place.feet), "c": float(place.origin.x), "r": float(place.origin.y)})
	if how.get("magic", true) == false:
		e["uses"] = true  # "Eri uses Breath Weapon", not "casts"
	if how.get("rolls") is Array and how.rolls.size():
		e["rolls"] = how.rolls  # its damage dice, in the cast's History line (the roll log)
	if place.get("mid") is Vector2:
		e["mx"] = place.mid.x
		e["my"] = place.mid.y
	if place.get("from") is Vector2:
		e["fc"] = place.from.x
		e["fr"] = place.from.y
	if later:
		e["later"] = true
		e["dice"] = dice  # ui/combat_log.gd: "its damage (2d10 radiant) comes later: Sela rolls it…"
	var lies := Lying.stays(net, str(sp.name), sp.get("concentration", false) == true, _rules())
	if not lies.is_empty():
		e["stays"] = lies.merged({"lv": int(_lv_of.get(str(sp.name), 0))})  # its picture and outline stay on the map till it's over (core/lying.gd)
	if how.get("at_turn", false) == true and how.get("conc", false) == true:
		# What it asks of whoever starts a turn in it later, or once an app was closed (core/table_net.gd _zones_back).
		e["zone"] = how.merged({"ed": _rules(), "map": net.shared_file})
		for pl in net.players():
			if pl.get("dm", false) != true and str(pl.get("id", "")) != net.my_id():
				net.hold_on(str(pl.id), str(sp.name))
	_dice_go()
	_hand.then(net.log_put.bind(e))
	if not later or only:
		_hand.then(net.area_after.bind(SpellFx.delay(fx, place.get("from") is Vector2), attacks, hits))

# ---------- Darkness, Fog Cloud and Silence (core/veils.gd) ----------

# Where it goes, placed on the table's map before the slot is spent: {area, at…} as ui/area_place.gd has it, "on" too when
# it goes with my token; {} with no map to put it on; {cancel}.
func _veil_ask(sp: Dictionary, lv: int) -> Dictionary:
	var net = _table()
	if not _area_wanted() or not net.map_here():
		return {}
	var area := Area.of_spell(sp, lv)
	if str(sp.name) in ["Light", "Continual Flame"]:  # by touch, on one square
		area = {"shape": "cube", "size": 5, "flat": true, "range": 5, "from_self": false}
	if area.is_empty():
		return {}
	# 2014's Darkness: "on an object you are holding or one that isn't being worn or carried, the darkness emanates from
	# the object and moves with it". 2024 has only the second.
	if str(sp.name) == "Darkness" and _rules() == "2014" and _my_token_id(net) != "":
		var on := await _ask_type(str(sp.name), ["spot", "me"], "", {"me": "On something I hold: it goes with me", "spot": "At a spot on the map"}, "where does it go?", "15 ft of darkness all round it.")
		if on == "":
			return {"cancel": true}
		if on == "me":
			var tk: Dictionary = net.table_token(_my_token_id(net))
			return {"on": str(tk.get("id", "")), "area": {"shape": "sphere", "size": int(area.size), "at": Veils.mid(tk)}}
	area["title"] = _area_title(sp)
	area["round"] = Area.goes_round(sp)
	await _bring_map()
	var place: Dictionary = await AreaPlace.ask(get_tree(), t, area, 0)
	if place.has("skip"):  # a phone held upright: only where it goes
		place = await MapStill.ask_area(get_tree(), t, ch, area.merged({"later": true, "none": true, "calm": true}))
	return place if place.has("cancel") or place.has("origin") else {}

# A Light or a Continual Flame, on what somebody else has (to: ui/heal_pick.gd's row) or at a spot (place: _veil_ask's).
# What the caster reads of it.
func _shine_put(sp: Dictionary, lv: int, to: Dictionary, place: Dictionary) -> Array:
	var net = _table()
	var tk: Dictionary = to.get("tk", {}) if to.get("tk") is Dictionary else {}
	if net == null or net.role == "" or not (str(tk.get("id", "")) != "" or place.has("origin")):
		return [["Where it shines is the DM's to light", t.text2]]
	var n := str(sp.name)
	var on := str(tk.get("id", ""))
	var at: Vector2 = Veils.mid(tk) if on != "" else Vector2(place.origin)
	Shine.put(net, Shine.kind(n, lv), on, str(to.get("id", "")) if str(to.get("kind", "")) == "player" else "", at, "from something %s has" % str(to.get("name", "?")) if on != "" else "at a spot on the map")
	var out := [["It shines on the map. The sun under your hit points ends it.", t.success]]
	if on != "" and str(to.get("kind", "")) != "player" and _rules() == "2014" and n == "Light":
		out.append(["A hostile creature holding it makes a DC %d DEX save first: if it saves, end the light" % int(U.orv(U.dg(sp, "computed").get("dc"), 0)), t.text2])
	return out

# Why it stays dark round the light just cast, when that's in one of the DM's fog areas (core/spell_light.gd fog_words), or "".
# lit: "me", "them" (to: whose, as _shine_put has it) or "spot" (place).
func _lit_in_fog(lit: String, to: Dictionary, place: Dictionary) -> String:
	var net = _table()
	if lit == "" or net == null or net.role == "":
		return ""
	var tk: Dictionary = net.table_token(_my_token_id(net)) if lit == "me" else U.dg(to, "tk")
	if tk.is_empty() and not place.has("origin"):
		return ""
	return load("res://core/spell_light.gd").fog_words(net.host_rec(), Veils.mid(tk) if not tk.is_empty() else Vector2(place.origin))

# The lights I cast that shine: the row under my hit points. [{key: "sun", name, col, info, badge}].
func _shine_rows() -> Array:
	var out := []
	for r in ItemPlay.records(ch):
		if str(r.kind) in ["light", "glow"]:
			var tl := ItemPlay.time_line(ch, r, _fight_id(), _fight_round())
			out.append({"key": "sun", "name": str(r.name) + (" (%s)" % str(r.where) if r.has("where") else "") + (": " + tl if tl != "" else ""), "col": t.accent, "info": _shine_info.bind(str(r.key)), "badge": Shine.badge(ch, r)})
	var fl: Dictionary = U.dg(U.dg(ch, "state"), "flame")
	if str(fl.get("k", "")) != "":
		var lit_f: bool = fl.get("on", false) == true
		out.append({"key": "sun", "name": "Continual Flame on something you hold" + ("" if lit_f else ": covered"), "col": t.accent if lit_f else t.text2, "info": _shine_info.bind("flame")})
	return out

# One of them: where it shines, how long, and End it. key: its record's, or "flame" for the Flame I hold.
func _shine_info(key: String) -> void:
	var net = _table()
	var done := func(words: String):
		_status_saved()
		_changed()
		_toast("Light" if key != "flame" else "Continual Flame", words, "")
	if key == "flame":
		var fl: Dictionary = U.dg(U.dg(ch, "state"), "flame")
		if str(fl.get("k", "")) == "":
			return
		var on: bool = fl.get("on", false) == true
		_info_sheet("Continual Flame", t.accent, "It's on something you hold: 20 ft of bright light and 20 ft more of dim. %s\n\nIt lasts until it's dispelled. End it takes it off your sheet for good." % ("It shines now. Covered, it stays lit but nobody sees it." if on else "It's covered now: no light comes from it."),
			[["Cover it" if on else "Uncover it", t.text, func():
				if on:
					GearUse.cover(ch)
					Shine.show_own(net, ch)
				elif net != null and net.role != "":
					net.light_my_token(str(fl.k), "Continual Flame")
				else:
					fl["on"] = true
				done.call("Covered." if on else "It shines again.")], ["End it", t.danger, func():
				ch.state.erase("flame")
				Shine.show_own(net, ch)
				done.call("It's gone.")], ["Keep it", t.text, func(): pass]])
		return
	var rs := ItemPlay.records(ch).filter(func(x): return str(x.key) == key)
	if rs.is_empty():
		return
	var r: Dictionary = rs[0]
	var held := str(r.kind) == "light"
	var k := str(r.get("k", ""))
	var sz: Array = load("res://core/walls.gd").LIGHTS.get(k, [0, 0])
	var tl := ItemPlay.time_line(ch, r, _fight_id(), _fight_round())
	var words := "It shines %s: %d ft of bright light and %d ft more of dim." % [str(r.get("where", "from something you hold")), int(sz[0]), int(sz[1]) - int(sz[0])] + ("\n\nTime: %s." % tl if tl != "" else "")
	if k in GearUse.FLAMES:
		words += "\n\nIt lasts until it's dispelled."
	elif k == "light":
		words += "\n\nIt ends when you cast Light again" + (", or as an action." if _rules() == "2014" else ".")
	_info_sheet(str(r.name), t.accent, words, [["End it" if held or k == "light" else "End it (the DM's word)", t.danger, func():
		if held:
			Shine.hold_out(net, ch)
		else:
			ItemPlay.end(ch, key)
			if net != null:
				Shine.tick(net)
		done.call("It's out.")], ["Keep it", t.text, func(): pass]])

# On everyone's map, from its line in History (core/table_net.gd _veil_line). What the caster reads of it.
func _veil_send(sp: Dictionary, place: Dictionary, lv := 0) -> Array:
	var net = _table()
	if net == null or net.role == "" or not (place.has("origin") or place.has("on")):
		return []
	var k := Veils.kind(str(sp.name))
	net.log_put(Veils.line(net, sp, _who(), place, {"lv": lv} if lv > 0 else {}))
	return [[{"dark": "On the map: nobody sees into it, through it or out of it, darkvision or not",
		"fog": "On the map: nobody sees into it, through it or out of it",
		"hush": "On the map: whoever is entirely inside is Deafened and immune to thunder, and casts no spell with words"}[k] + (". It goes with you" if place.has("on") else ""), t.text2]]

# Class features that do something here, for the turn's Action list and their own counters: [{name, left, on (the counter
# with a button for it, "" none), turn (what it takes: "action", or "" for nothing), go}].
func feature_acts() -> Array:
	var out := []
	for tr in Play.trackers(ch):
		if str(tr.name) == ClassPlay.INTERVENE and Effects.class_level(ch, "Cleric") >= 10:
			out.append({"name": str(tr.name), "left": int(tr.max) - int(tr.used), "on": str(tr.name), "turn": "action", "go": intervene.bind(str(tr.key))})
	var wild := Bonus.left_of(ch, Play.wild_key(ch))
	if Edition.is_2024(ch) and Effects.has_feature(ch, "Wild Companion"):
		out.append({"name": "Wild Companion", "left": wild, "on": "", "turn": "action", "go": companion})
	if not ClassPlay.lands_aid(ch).is_empty():
		out.append({"name": "Land's Aid", "left": wild, "on": "", "turn": "action", "go": lands_aid})
	var net = _table()
	if not ClassPlay.metabolism(ch).is_empty() and (net == null or not net.in_fight() or int(net.fight.get("round", 0)) <= 1):  # "when you roll Initiative"
		out.append({"name": "Uncanny Metabolism", "left": 1, "on": "Uncanny Metabolism", "turn": "", "go": metabolize})
	if Effects.has_feature(ch, "Superior Defense") and not Effects.is_on(ch, "Superior Defense"):
		var ki := Effects.ki_of(ch)
		out.append({"name": "Superior Defense", "left": (int(ki.get("max", 0)) - int(ki.get("used", 0))) / int(Effects.TOGGLES["Superior Defense"].points), "on": "", "turn": "", "go": func():
			var said := _fx_switch("Superior Defense", true)
			_toast("Superior Defense", said if said != "" else "For a minute: resistance to all damage but force.", "")})
	if not Edition.is_2024(ch) and Effects.has_feature(ch, "Countercharm") and net != null and net.is_my_turn():
		out.append({"name": "Countercharm", "left": -1, "on": "", "turn": "action", "go": countercharm})
	return out

# 2014's Countercharm (core/table_net.gd my_charm): friends' phones give the advantage by themselves.
func countercharm() -> void:
	var net = _table()
	if net == null or _blocked("action"):
		return
	net.charm_on(true)
	net.turn_use("action", "Countercharm")
	net.undo_keep({"turn": "action", "what": "Countercharm", "charm": true})
	_toast("Countercharm", "Until the end of your next turn: you, and friends within 30 ft who hear you, have advantage on saves against being frightened or charmed.", "")

# Uncanny Metabolism (core/class_play.gd metabolism): the points back, and the Martial Arts die + the monk's level healed.
func metabolize() -> void:
	var m := ClassPlay.metabolism(ch)
	if m.is_empty() or not ClassPlay.spend_one(ch, str(m.key)):
		return
	Play.set_used(ch, str(m.ki), 0)
	var nm := "Uncanny Metabolism"
	var r: Array = await _roll_text_real("1d%d+%d" % [int(m.die), int(m.plus)], nm, true)
	var g: Dictionary = HealTo.give(_table(), ch, {"kind": "me", "name": "You"}, int(r[1]), nm, str(r[0]))
	_changed()
	_toast(nm, [["All your Focus Points are back", t.success], [str(g.get("line", "")), t.success]], str(r[1]))

# 2024's Superior Hunter's Prey (core/class_play.gd prey): once the DM's device says the marked one took damage, the mark's
# dice to another within 30 ft of it, once a turn.
var _prey_wait := []  # as _smite_wait
var _preyed := ""  # the turn it was used in

func _prey_watch(net, r: Dictionary) -> void:
	var dice := ClassPlay.prey(ch, str(r.to_id))
	if dice != "" and not (_preyed != "" and _preyed == _turn_now(net)):
		_wait_on("_prey_wait", {"name": str(r.attack), "dice": dice, "ms": Time.get_ticks_msec(), "seen": _smite_seen(net), "tg": {"id": r.to_id, "name": r.to}, "turn": _turn_now(net)})

func _prey_ask(w: Dictionary) -> void:
	if not await _ask_turn("_prey_wait", w):
		return
	var net = _table()
	var first: Array = TargetPick.table_toks(get_tree()).toks.filter(func(x): return x is Dictionary and str(x.get("id", "")) == str(w.tg.id))
	if first.is_empty() or (_preyed != "" and _preyed == str(w.turn)):
		_ask_done(w)
		return
	var words := {}
	for x in _foes_near(first[0], 30, str(w.tg.id), true):
		words[str(x.id)] = str(x.get("name", "?"))
	if words.is_empty():
		_ask_done(w)
		return
	words["no"] = "Nobody"
	var nm := "Superior Hunter's Prey"
	var got := await _ask_type(nm, words.keys(), "", words, "if it does damage, who else does the mark hurt?" if w.get("iff", false) else "who else does the mark hurt?", "%s force to another creature within 30 ft of %s, once a turn." % [str(w.dice), str(w.tg.name)])
	_ask_done(w)
	if got in ["", "no"] or not _still_on("_prey_wait", w, nm, got):
		return
	if not w.get("iff", false):  # (nobody has said whether that one hit: the next may)
		_preyed = str(w.turn)
	var r: Array = await _weaker(await _roll_text_real(str(w.dice), nm, true))
	_toast(nm + " → " + words[got], [["Damage: %s force" % r[0], dmg_col()], ["If your %s does damage" % str(w.name) if w.get("iff", false) else "Sent to the DM", t.text2]], [[str(r[1]), dmg_col()]])
	_hand.then(net.send_attack.bind({"who": str(U.dg(ch, "identity").get("name", "")), "attack": nm, "to": words[got], "to_id": got, "dmg": int(r[1]), "type": "force", "crit": false, "save": false, "magic": true, "nofx": true,
		"rolls": [CombatLog.roll("damage", "%s force" % r[0])]}))

# Divine Intervention (core/class_play.gd): 2024's spell picked by its level, 2014's d100.
func intervene(key: String) -> void:
	var nm := ClassPlay.INTERVENE
	var lv := Effects.class_level(ch, "Cleric")
	if _blocked("action"):
		return
	if Bonus.left_of(ch, key) <= 0:
		var n := int(U.num(U.dg(ch, "state").get("intervened", 1)))
		_toast(nm, "Used: it comes back after %s." % ("a long rest" if n <= 1 else "%d long rests" % n), "")
		return
	if Edition.is_2024(ch):
		var words := {"1": "Level 1", "2": "Level 2", "3": "Level 3", "4": "Level 4", "5": "Level 5"}
		if lv >= 20:
			words["Wish"] = "Wish"
		var got := await _ask_type(nm, words.keys(), "", words, "a spell of which level?", "Any Cleric spell, with no slot and no materials, as your action.")
		if got != "" and got != "Wish":
			got = await _ask_type(nm, ClassPlay.intervene_spells(int(got)), "", {}, "which spell?", "A tap casts it.")
		if got == "":
			return
		await cast_by(nm, "Cleric", got, key)
		if got == "Wish" and Bonus.left_of(ch, key) <= 0:
			var d: Array = await _roll_text_real("2d4", "Wish: long rests until %s is back" % nm)
			ClassPlay.intervened(ch, maxi(2, int(d[1]) if d.size() > 1 else 2))
			_changed()
		return
	var r: Array = ["", 0] if lv >= 20 else await _roll_text_real("1d100", "%s: %d or less" % [nm, lv])
	if r.is_empty() or _blocked("action") or not ClassPlay.spend_one(ch, key):
		return
	var yes := int(r[1]) <= lv
	if yes:
		ClassPlay.intervened(ch, 7)
	_changed()
	_turn_used("whole", {"name": nm, "kind": "feature"})
	var said: String = ("your deity intervenes: the DM chooses how. Back in 7 days." if yes else "no answer this time. Back after a long rest.")
	var net = _table()
	if net != null and net.role != "":
		net.log_put({"k": "check", "who": str(U.dg(ch, "identity").get("name", "")), "what": nm, "total": int(r[1]), "said": (str(r[0]) + ": " if lv < 20 else "") + said, "dev": net.my_id(), "at": Time.get_unix_time_from_system()})
	_toast(nm, [[str(r[0]), t.text2]] + [[_cap(said), t.success if yes else t.text]] if lv < 20 else [[_cap(said), t.success]], "")

# 2024's Wild Companion: "As a Magic action, you can expend a spell slot or a use of Wild Shape to cast the Find Familiar
# spell without Material components".
func companion() -> void:
	var nm := "Wild Companion"
	var words := {}
	var wk := Play.wild_key(ch)
	if Bonus.left_of(ch, wk) > 0:
		words[wk] = "A Wild Shape (%d left)" % Bonus.left_of(ch, wk)
	for sl in Play.std_slots(ch):
		if int(sl.max) > int(sl.used):
			words["slot:%d" % int(sl.level)] = "A level %d slot" % int(sl.level)
			break
	if words.is_empty():
		_toast(nm, "No Wild Shape and no spell slot left.", "")
		return
	var got := await _ask_type(nm, words.keys(), "", words, "what does it take?", "Your familiar is Fey, and goes when you finish a long rest.")
	if got != "":
		await cast_by(nm, "Druid", "Find Familiar", got)

# 2024's Land's Aid (core/class_play.gd lands_aid): placed as an area spell is, a CON save each, and one of those in it
# healed. Closed on the way: nothing spent.
func lands_aid() -> void:
	var nm := "Land's Aid"
	var a := ClassPlay.lands_aid(ch)
	if a.is_empty() or _blocked("action"):
		return
	if Bonus.left_of(ch, str(a.key)) <= 0:
		_toast(nm, "It takes a Wild Shape: none left.", "")
		return
	var dc := 0
	for x in s.casting:
		if str(x.className) == "Druid" or dc == 0:
			dc = int(x.dc)
	var place := {}
	if _area_wanted():
		var area: Dictionary = (a.area as Dictionary).merged({"title": "%s · %s necrotic · CON DC %d, half on a save" % [nm, a.dice, dc]})
		await _bring_map()
		place = await AreaPlace.ask(get_tree(), t, area, 0)
		if place.has("skip"):
			place = await MapStill.ask_area(get_tree(), t, ch, area)
		if place.has("cancel") or not is_inside_tree():
			return
	# Who it heals: one of those in it, whether they were left out of the thorns or not.
	var net = _table()
	var who := {}
	var words := {}
	for tk in place.get("allies", []):
		var id: String = str(net.my_id()) if tk.get("me", false) else str(tk.get("owner", ""))
		if id != "":
			who[id] = {"kind": "me" if tk.get("me", false) else "player", "id": id, "name": str(tk.get("name", ""))}
			words[id] = str(tk.get("name", ""))
	var heal := {}
	if who.size():
		words["no"] = "Nobody"
		var got := await _ask_type(nm, words.keys(), "", words, "who does it heal?", "%s hit points to one creature in it." % a.dice)
		if got == "":
			return
		heal = who.get(got, {})
	if _blocked("action") or not ClassPlay.spend_one(ch, str(a.key)):  # (asked again: the turn may have gone on)
		return
	_turn_used("whole", {"name": nm, "kind": "feature"})
	var r: Array = await _roll_text_real(str(a.dice), nm + " damage", true)
	var lines := [["Damage: %s necrotic" % r[0], dmg_col()], ["Each creature you chose in it: a CON save, DC %d, for half" % dc, t.text2]]
	if place.has("origin") and not heal.is_empty():
		var h: Array = await _roll_text_real(str(a.dice), nm + " healing", true)
		lines.append([str(HealTo.give(net, ch, heal, int(h[1]), nm, str(h[0])).get("line", "")), t.success])
	elif not place.has("origin"):
		lines.append(["And %s hit points to one of them: tell the DM" % a.dice, t.text2])
	_changed()
	_toast(nm, lines, str(r[1]))
	var how := {"save_ab": "con", "dc": dc, "half": true, "magic": false, "rolls": [CombatLog.roll("damage", "%s necrotic" % r[0])]}
	if place.has("origin"):
		_send_area({"name": nm}, place, int(r[1]), "necrotic", how)
	else:
		_send_attack(nm, null, false, int(r[1]), "necrotic", true, how)

# Improved Blessed Strikes' temporary hit points (core/class_play.gd vitality): asked once the DM's device says the cantrip
# dealt damage.
var _vital_wait := []  # as _smite_wait

func _vital_watch(net, r: Dictionary) -> void:
	var i := _spell_at(str(r.attack))
	var n := ClassPlay.vitality(ch, ch.spells[i]) if i >= 0 else 0
	if n > 0:
		_wait_on("_vital_wait", {"name": str(r.attack), "n": n, "ms": Time.get_ticks_msec(), "seen": _smite_seen(net), "tg": {"id": r.to_id, "name": r.to}})

func _vital_ask(w: Dictionary) -> void:
	if not await _ask_turn("_vital_wait", w):
		return
	var net = _table()
	var words := {"me": "You"}
	for pl in net.players() if net != null else []:
		if str(pl.id) != str(net.my_id()) and not pl.get("away", false):
			words[str(pl.id)] = str(pl.name)
	words["no"] = "Nobody"
	var nm := "Potent Spellcasting"
	var got := await _ask_type(nm, words.keys(), str(U.dg(ch, "state").get("vitalLast", "")), words, ("if it does damage, " if w.get("iff", false) else "") + "who gets %d temporary hit points?" % int(w.n), "Someone within 60 ft of you. Your last pick first.")
	_ask_done(w)
	if got == "" or got == "no" or _missed_now("_vital_wait", w):
		return
	Play._state(ch)["vitalLast"] = got
	if got != "me":
		net.send_heal(got, {"from": net.char_name(ch), "to": words[got], "what": nm, "n": 0, "temp": int(w.n)})
	elif Play.give_temp(ch, int(w.n)):
		_toast(nm, "%d temporary hit points." % int(w.n), "")
	_changed()

# A dragonborn's Breath Weapon (core/breath.gd), from its counter or the turn's Action list: 2024's shape asked, the
# area placed as a spell's is, the dice, then a save each. Closed on the way: nothing spent.
func breathe() -> void:
	var b := Breath.of(ch, s)
	var nm: String = Breath.NAME
	if b.is_empty():
		return
	var net = _table()
	var fighting: bool = net != null and net.in_fight() and not net.my_entry().is_empty() and not net.lock_off
	# 2024: "when you take the Attack action on your turn", so not readied, nor with Haste's or Flurry's own attacks.
	if _blocked("action" if fighting and not net.is_my_turn() else str(b.turn)):
		return
	if fighting and str(b.turn) == "attack" and net.main_swings(net.my_turn()) >= net.per_action() * net.attack_acts(net.my_turn()):
		net.say("turn", "It takes the place of one of your Attack action's attacks: they're used.", 3.0)
		return
	if int(b.left) <= 0:
		_toast(nm, "None left: a %s rest brings it back." % ("long" if str(b.turn) == "attack" else "short or long"), "")
		return
	var shape: String = b.shapes.keys()[0]
	if b.shapes.size() > 1:
		shape = await _ask_type(nm, b.shapes.keys(), str(U.dg(ch, "state").get("breathAs", "")), {"15-ft cone": "15-ft cone", "30-ft line": "30-ft line"}, "which shape?", "Your last pick first.")
		if shape == "":
			return
		Play._state(ch)["breathAs"] = shape
	var place := {}
	if _area_wanted():
		var area: Dictionary = (b.shapes[shape] as Dictionary).merged({"title": "%s · %s %s · %s DC %d, half on a save" % [nm, b.dice, b.type, str(b.save).to_upper(), int(b.dc)]})
		await _bring_map()
		place = await AreaPlace.ask(get_tree(), t, area, 0)
		if place.has("skip"):
			place = await MapStill.ask_area(get_tree(), t, ch, area)
		if place.has("cancel") or not is_inside_tree():
			return
	if _blocked(str(b.turn)) or not Breath.spend(ch, b):  # (asked again: the turn may have gone on)
		return
	_turn_used("whole" if str(b.turn) == "action" else "attack", {"name": nm, "kind": "breath"})
	if fighting and str(b.turn) == "attack":
		net.my_turn().did.append(nm)
		net.turn_changed.emit()
	var r: Array = await _roll_text_real(str(b.dice), nm + " damage", true)
	var words := "%s %s" % [r[0], b.type]
	var how := {"save_ab": str(b.save), "dc": int(b.dc), "half": true, "magic": false, "rolls": [CombatLog.roll("damage", words)]}
	_changed()
	_toast(nm, [["Damage: " + words, dmg_col()], ["Each creature in the %s: a %s save, DC %d, for half" % [shape, str(b.save).to_upper(), int(b.dc)], t.text2]], str(r[1]))
	if place.has("origin"):
		_send_area({"name": nm}, place, int(r[1]), str(b.type), how)
	else:
		_send_attack(nm, null, false, int(r[1]), str(b.type), true, how)

# My token's id on the table's map, "" when it isn't there.
func _my_token_id(net) -> String:
	for tk in net.table_tokens():
		if tk is Dictionary and not tk.has("of") and (tk.get("me", false) or str(tk.get("owner", "")) == net.my_id()):
			return str(tk.get("id", ""))
	return ""

# An attack's damage: ["1d8 (6) + 3 = 9 piercing", 9]. crit: the dice twice.
# The fight's id ("" out of one): a lasting spell belongs to the fight it was cast in.
func _fight_id() -> String:
	var net = _table()
	return str(net.my_fight().get("id", "")) if net != null else ""

func _fight_round() -> int:
	var net = _table()
	var f: Dictionary = net.my_fight() if net != null else {}
	return int(f.get("round", 0)) if not f.is_empty() else -1

# Damage put in by hand ends a Sleep on you too (core/table_net.gd wake_me).
func _wake_me(n: int) -> void:
	var net = _table()
	if n > 0 and net != null and net.role != "":
		net.wake_me(n)

# Move the mark of the spell you concentrate on (Hunter's Mark, Hex): pick again; on your turn in a
# fight it takes your bonus action. From the concentration line, the opened spell, the Status card.
func move_mark() -> void:
	var conc := Play.concentration(ch)
	var reach := 90
	for sp in s.spells:
		if str(sp.name) == conc:
			reach = HealPick.reach_of(sp)  # (TargetPick.spell_reach: -1, no question of the cast's)
	var was := SrdSpells.mark_of(ch, conc)
	var netb = _table()
	# Moved (nobody marked yet: the cast's own pick, still to come): "if the target drops to 0 hit points", for the bonus
	# action, both years. One gone from the map, or whose hit points nobody counts, may be down.
	if not was.is_empty():
		if _blocked("bonus"):
			return
		if netb != null and netb.is_my_turn() and not netb.lock_off and int(netb.table_token(str(was.id)).get("hp", 0)) > 0:
			var why := "%s is still up: %s moves once it drops to 0 hit points." % [was.name, conc]
			netb.say("turn", why, netb.read_secs(why))
			return
	var who := await _pick_mark(conc, reach)
	if who == "":
		return
	if not was.is_empty() and _blocked("bonus"):  # (asked again: the turn may have gone on)
		SrdSpells.set_mark(ch, conc, str(was.id), str(was.name))
	elif netb != null and not was.is_empty() and netb.is_my_turn():
		netb.turn_use("bonus", "Bonus: move " + conc)
	_changed()

# The concentration line (the user, 2026-12-08: on the turn strip and in the Status card):
# "◎ Concentrating: Hunter's Mark on Goblin" with Drop, and Move the mark when the marked one is
# down (or nobody is marked yet). null when not concentrating.
func conc_line_ui(size := 13.0, after := Callable()) -> Control:
	var net = _table()
	var cl := SrdSpells.conc_line(ch, net)
	if cl.is_empty():
		return null
	var text := "Concentrating: " + str(cl.spell)
	if str(cl.on) != "":
		text += (" · %s is down" if cl.down else " on %s") % str(cl.on)
	var row := K.HB(8, [K.center_v(K.glyph("concentration", t.success, size + 6, 0.8)),
		K.expand(K.L(text, t.fb, size, t.success, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))])
	var chip := func(label: String, fn: Callable, gold: bool) -> Control:
		var c := K.P({"fill": Color(t.accent, 0.9) if gold else Color(0, 0, 0, 0), "radius": 12, "border": t.accent if gold else t.text2, "bw": 1.2},
			K.L(label, t.fb, size, t.bg.fill2 if gold else t.text2), [10, 4, 10, 4])
		c.mouse_filter = Control.MOUSE_FILTER_STOP
		K.on_tap(c, fn)
		return K.center_v(c)
	# `after`: what shows the line draws itself again (the Status card, the turn strip; the
	# tablet, 2026-12-08: Drop ended it but the open card still showed it).
	var then := func():
		if after.is_valid():
			after.call()
	if cl.mark and net != null and net.role != "" and (cl.down or str(cl.on) == ""):
		row.add_child(chip.call("Move the mark" if cl.down else "Mark someone", func():
			await move_mark()
			then.call(), true))
	if Play.held_spell(ch) != "" and net != null and net.readied():
		var go: Control = chip.call("Cast it now", func():
			var hi := _spell_at(Play.held_spell(ch))
			if hi >= 0:
				await rail_cast(hi)
			then.call(), true)
		go.name = "ReadyGo"
		row.add_child(go)
	var si := _spell_at(str(cl.spell))
	if si >= 0 and s.spells[si].computed.damage != null and SrdSpells.damage_when(ch, str(cl.spell)) in ["later", "again"]:
		row.add_child(chip.call("Damage", func():
			await roll_later(_spell_at(str(cl.spell)))  # by its name on the tap: the list may have changed
			then.call(), false))
	if str(cl.spell) == "Telekinesis" and si >= 0:
		row.add_child(chip.call("Again", func():
			await _grip_again()
			then.call(), false))
	var due := Play.conc_due(ch)
	if due.size():  # the question was closed unanswered
		var ask_chip: Control = chip.call("Save DC %d" % Play.concentration_dc(ch, int(due[0])), func():
			_conc_sheet(Play.conc_due(ch))
			then.call(), true)
		ask_chip.name = "ConcSave"
		row.add_child(ask_chip)
	# "End it", as everywhere else concentration ends (the UI audit's names, 2026-12-20: mockups/shots/
	# app/ui-audit-names.jpg, row 6; it said Drop).
	row.add_child(chip.call("End it", func():
		_status_set("conc", "")
		then.call(), false))
	if row.get_child_count() > 3:
		# Two buttons (End it, wider than Drop was, with Damage or Mark someone) left the words a narrow
		# column on a phone (a downside of the UI audit, 2026-12-20): they go under the words, at the end.
		var btns := K.HB(8)
		btns.name = "ConcButtons"
		btns.alignment = BoxContainer.ALIGNMENT_END
		while row.get_child_count() > 2:
			var c := row.get_child(2)
			row.remove_child(c)
			btns.add_child(c)
		return K.VB(4, [row, btns])
	return row

# The sheet's spell by its name (-1 when it hasn't got it).
func _spell_at(name: String) -> int:
	var at := -1
	for k in s.spells.size():
		if str(s.spells[k].get("name", "")) == name:
			if s.spells[k].get("item") is Dictionary:
				return k  # cast from an item and still lasting: that's the one in play
			if at < 0:
				at = k
	return at

# Who a mark spell is on: the target picker at a table ("" without one, or cancelled).
func _pick_mark(spell: String, reach_ft: int) -> String:
	if not is_inside_tree() or not TargetPick.wanted(get_tree()):
		return ""
	var r: Dictionary = await TargetPick.ask(get_tree(), t, "%s · who is it on?" % spell, reach_ft)
	if r.has("cancel") or str(r.get("id", "")) == "":
		return ""
	SrdSpells.set_mark(ch, spell, str(r.id), str(r.get("name", "")))
	_changed_quiet()
	return str(r.get("name", ""))

# Spells that add to your weapon hits (Hunter's Mark, Hex, Divine Favor), each on its own line
# under the weapon's damage (the user's pick B, 2026-12-08). A marked one counts only on its
# creature: aiming at it, its dice go to the DM with the damage; at another, it says so; with no
# target known (no table), "if it's your marked target". Then the magic weapon's own riders
# (core/item_rules.gd RIDERS). {lines, add (sent to the DM), more (a mark's, only if), maybe (a
# weapon's, on its own line with its "if …", not counted in the number on the right), parts (of add,
# those of their own damage type: _rider_add)}. A rogue's Sneak Attack comes first (_sneak_roll); mode:
# the attack roll's (core/play.gd sneak_now), "miss" for none. A spell attack's a has its type.
func _rider_roll(a: Dictionary, crit: bool, mode := "?", nat := true) -> Dictionary:
	var out := {"lines": [], "add": 0, "more": 0, "maybe": 0, "parts": []}
	var own := _dmg_type(a) if a.has("damage") else str(a.get("type", "")).to_lower()
	# A spell attack (Eldritch Blast with Hex): only the spells that add to "an attack", not "a weapon
	# attack": Hex (both years) and 2024's Hunter's Mark (Duet's classes check, 2026-12-17).
	var spell_atk := str(a.get("kind", "")) == "spell"
	if not (str(a.get("kind", "")) in ["weapon", "unarmed"] or spell_atk):
		return out
	var net = _table()
	var aim: Dictionary = _aimed(net) if net != null and net.role != "" else {}
	await _sneak_roll(a, crit, mode, out, net, aim)
	if mode != "miss":
		await _turn_rider(a, crit, out, net, "Divine Strike", ClassPlay.divine_strike(ch, a), own)
		await _turn_rider(a, crit, out, net, "Primal Strike", ClassPlay.primal_strike(ch, a), own)
		await _colossus(a, crit, out, net, own)
		await _turn_rider(a, crit, out, net, "Frenzy", {"dice": ClassPlay.frenzy(ch, a, _reckless_ab(a) != ""), "type": own}, own)
		# A warlock's, on their pact weapon: 2014's Lifedrinker on every hit, 2024's and Eldritch Smite once a turn.
		var drink := ClassPlay.lifedrinker(ch, a)
		if drink.has("n"):
			out.lines.append(["Lifedrinker: %d %s" % [int(drink.n), drink.type], t.accent])
			_rider_add(out, int(drink.n), str(drink.type), own)
		else:
			await _turn_rider(a, crit, out, net, "Lifedrinker", drink, own)
		await _turn_rider(a, crit, out, net, "Eldritch Smite", ClassPlay.eldritch_smite(ch, a), own)
		await _turn_rider(a, false, out, net, "Hurl Through Hell", ClassPlay.hurl(ch, _aim_type()), own)  # (its damage isn't the attack's: never doubled)
	for rd in SrdSpells.riders_now(ch, _fight_id(), _fight_round()):
		if spell_atk and not (str(rd.name) == "Hex" or (str(rd.name) == "Hunter's Mark" and Edition.of(ch) == "2024") or str(rd.name) == "Conjure Minor Elementals"):
			continue
		if str(rd.name) == "Divine Favor" and str(a.get("kind", "")) == "unarmed" and Edition.is_2024(ch):
			continue  # "your attacks with weapons", and an Unarmed Strike isn't one (SRD 5.2 p. 190)
		if str(rd.name) == "Conjure Minor Elementals":  # on a creature in its 15-foot Emanation, and the type's picked at each attack
			var f := TargetPick.table_toks(get_tree()) if not aim.is_empty() else {"mine": -1}
			if int(f.mine) >= 0 and TargetPick.gap(f.toks[f.mine], aim) * int(net.grid_feet()) > 15:
				out.lines.append(["%s: only within 15 ft of you" % rd.name, t.text2])
				continue
			var typ := await _ask_type(str(rd.name), ["acid", "cold", "fire", "lightning"], "", {}, "which type?", "")
			rd = rd.merged({"type": typ if typ != "" else "fire"}, true)
		var sure := true
		if rd.mark:
			var mk := SrdSpells.mark_of(ch, str(rd.name))
			if not mk.is_empty() and not aim.is_empty():
				if str(aim.get("id", "")) != str(mk.id):
					var down := false
					for tk in net.table_tokens():
						if tk is Dictionary and str(tk.get("id", "")) == str(mk.id) and tk.has("hp") and int(tk.hp) <= 0:
							down = true
					out.lines.append([("%s is down: move your %s from the spell (a bonus action)" % [mk.name, rd.name]) if down
						else ("Not your marked target (%s): no %s" % [mk.name, rd.name]), t.text2])
					continue
			else:
				sure = false  # no table, or nobody marked yet: the player knows
		var m := RegEx.create_from_string("^(\\d+)d(\\d+)").search(str(rd.dice))
		var dice := ("%dd%s" % [int(m.get_string(1)) * 2, m.get_string(2)]) if crit and m != null else str(rd.dice)
		var r: Array = await _roll_text_real(dice, "%s (%s)" % [rd.name, a.name])
		if r.is_empty():
			continue
		out.lines.append(["%s: %s%s" % [rd.name, r[0], (" " + str(rd.type)) if rd.get("type") != null else ""], t.accent])
		if sure:
			# Hex's necrotic, 2024 Hunter's Mark's force, Divine Favor's radiant: their own type; 2014
			# Hunter's Mark names none, so it's the weapon's (SRD 5.1: "an extra 1d6 damage").
			_rider_add(out, int(r[1]), str(rd.type) if rd.get("type") != null else "", own)
		else:
			out.more += int(r[1])
	# Enlarged by a Potion of Growth (core/item_play.gd): +1d4 with weapons (doubled on a critical hit).
	# (2024: "or Unarmed Strikes". Reduced: 1d4 less, which isn't one of the attack's damage dice; _reduced.)
	for wd in ItemPlay.weapon_dice(ch) if str(a.get("kind", "")) == "weapon" or (str(a.get("kind", "")) == "unarmed" and Edition.is_2024(ch)) else []:
		if str(wd.dice).begins_with("-"):
			var rl: Array = await _roll_text_real(str(wd.dice).trim_prefix("-"), "Reduced (%s)" % a.name)
			out["less"] = int(out.get("less", 0)) + (int(rl[1]) if not rl.is_empty() else 0)
			continue
		var dice := "2d4" if crit else str(wd.dice)
		var r: Array = await _roll_text_real(dice, "Enlarged (%s)" % a.name)
		if not r.is_empty():
			out.lines.append(["Enlarged: %s" % r[0], t.accent])
			out.add += int(r[1])
	# Paladin 11: 2014's Improved Divine Smite, 2024's Radiant Strikes (core/play.gd radiant_strikes): 1d8
	# radiant on the hit, doubled on a critical hit.
	var rs := Play.radiant_strikes(ch, a)
	if rs != "":
		var r: Array = await _roll_text_real("2d8" if crit else "1d8", "%s (%s)" % [rs, a.name])
		if not r.is_empty():
			out.lines.append(["%s: %s radiant" % [rs, r[0]], t.accent])
			_rider_add(out, int(r[1]), "radiant", own)
	# The weapon's own (core/item_rules.gd RIDERS): Flame Tongue's fire, Holy Avenger on a fiend or an
	# undead (the aimed-at creature's stat block says which it is; unknown: rolled "if it's …").
	var ctype := _aim_type()
	for rd in a.get("riders", []):
		if str(rd.get("if", "")) == "thrown" and _thrown_far(a):
			rd = rd.merged({"if": ""}, true)  # a Dwarven Thrower past its reach: thrown, no need to ask
		var now: Dictionary = ItemRules.rider_now(rd, crit, ctype, nat)
		if now.go == "" or (rd.get("sworn", false) and not str(ItemPlay.sworn(ch).get("who", "")) in ["", str(aim.get("id", ""))]):
			continue
		var label := ItemRules.rider_family(str(rd.name)).trim_suffix(" Weapon")
		label = str(rd.name) if label == "" else label  # True Strike's
		if rd.get("save") is Dictionary:  # its own save: once the DM's device says it hit
			var sv: Dictionary = rd.save
			var does := "a %s save, DC %d, or %s%s" % [str(sv.save_ab).to_upper(), int(sv.dc), " and ".join(["%s %s" % [now.dice, rd.type]] + U.ag(sv, "cond")).to_lower(), " (half on a success)" if sv.get("half", false) else ""]
			if _dm_hears():
				_strike_wait.append({"strike": label, "name": str(a.name), "d": {"dice": now.dice, "type": rd.type, "save": sv, "item": rd.id}, "crit": false, "turn": "", "ms": Time.get_ticks_msec(), "seen": _smite_seen(net), "tg": net.my_target().duplicate()})
				_hear(net, _verdicts)
			out.lines.append(["%s: %s" % [label, does if not _dm_hears() else "once it hits, " + does], t.accent])
			continue
		if rd.get("once", false):
			ItemPlay.end(ch, "sw:" + str(rd.id))
			_changed_quiet()
		if str(now.dice) != "":
			var m := RegEx.create_from_string("^(\\d+)d(\\d+)").search(str(now.dice))
			var dice := ("%dd%s" % [int(m.get_string(1)) * 2, m.get_string(2)]) if crit and not rd.get("crit", false) and m != null else str(now.dice)
			var r: Array = await _roll_text_real(dice, "%s (%s)" % [label, a.name])
			if r.is_empty():
				continue
			var typ := str(rd.type) if str(rd.type) != "" else _dmg_type(a)
			var sure: bool = now.go == "yes"
			out.lines.append(["%s: %s%s%s" % [label, r[0], (" " + typ) if typ != "" else "", "" if sure else ", if " + str(now.cond)], t.accent if sure else t.text2])
			if sure:
				_rider_add(out, int(r[1]), typ, own)  # Flame Tongue's fire
			else:
				out.maybe += int(r[1])
			if rd.get("temp", false) and int(r[1]) > 0:  # Life Stealing: as many temporary HP
				if sure and Play.give_temp(ch, int(r[1])):
					out.lines.append(["You gain %d temporary HP" % int(r[1]), t.accent])
					_changed_quiet()
				elif not sure:
					out.lines.append(["(then you gain %d temporary HP)" % int(r[1]), t.text2])
		if str(rd.get("note", "")) != "":
			out.lines.append(["%s: %s" % [label, rd.note], t.text2])
	return out

# The weapon's own damage with Reduce's 1d4 off it: "this can't reduce the damage below 1".
static func _reduced(dm: Array, rr: Dictionary) -> void:
	var less := mini(int(rr.get("less", 0)), int(dm[1]) - 1)
	if less > 0:
		dm[1] = int(dm[1]) - less
		dm[0] = "%s, %d less (Reduced): %d" % [dm[0], less, dm[1]]

# Sure rider damage, n of typ, into _rider_roll's out: add (what's sent), and when typ isn't the attack's
# own (Hex's necrotic on a sword's slashing), parts too: [{n, type}], a breakdown of that add, so the
# DM's device puts each type through the creature's resistances on its own (ui/hit_card.gd _defended).
# The audit, 2026-12-22: a goblin resistant to slashing halved the Hex dice too.
static func _rider_add(out: Dictionary, n: int, typ: String, own: String) -> void:
	out.add = int(out.add) + n
	var ty := typ.strip_edges().to_lower()
	if n <= 0 or ty == "" or ty == own.strip_edges().to_lower():
		return
	if not (out.get("parts") is Array):
		out["parts"] = []
	for p in out.parts:
		if str(p.type) == ty:
			p.n = int(p.n) + n
			return
	out.parts.append({"n": n, "type": ty})

# A rogue's Sneak Attack on this hit (core/play.gd sneak_now), into _rider_roll's out: its dice, doubled
# on a critical hit, of the weapon's type, so sent with its damage; or one grey line saying why not.
func _sneak_roll(a: Dictionary, crit: bool, mode: String, out: Dictionary, net, aim: Dictionary) -> void:
	var n := Play.sneak_dice(ch)
	if n <= 0 or mode == "miss" or not Play.sneak_weapon(a):
		return
	var turn := _any_turn_key(net)
	var near = TargetPick.ally_by(get_tree(), str(aim.get("id", ""))) if not aim.is_empty() else null
	var cunning := Cunning.on(ch)
	var waits: bool = cunning and _dm_hears() and str(net.dm_device()) != ""
	var used := _sneak_used(turn, net)
	var now: Dictionary = Play.sneak_now(mode, near, "" if waits and used == "ask" else used)  # (asked once the hit before is settled too)
	if now.go == "":
		out.lines.append(["No Sneak Attack: %s" % now.why, t.text2])
		return
	var typ := _dmg_type(a)
	if waits:  # 2024's Cunning Strike is picked before the dice, once the DM's device says it hit (_sneak_ask)
		_sneak_wait.append({"name": str(a.name), "n": n, "crit": crit, "typ": typ, "why": str(now.why), "iff": now.go == "if", "wm": Play.weapon_stuff(ch, a), "turn": turn,
			"off": turn != "" and not net.is_my_turn(), "ms": Time.get_ticks_msec(), "seen": _smite_seen(net), "tg": net.my_target().duplicate()})
		_hear(net, _verdicts)
		out.lines.append(["Sneak Attack: %s once it hits (%s%s)" % [Cunning.dice(n, crit), "if " if now.go == "if" else "", now.why], t.accent])
		return
	var picks := []
	if cunning:
		picks = await _sneak_pick("%s: if it hits" % str(a.name), ("if " if now.go == "if" else "") + str(now.why), {"n": n, "crit": crit, "off": turn != "" and not net.is_my_turn()})
	var dice := Cunning.dice(n - Cunning.cost(picks), crit)
	var r: Array = (await _roll_text_real(dice, "Sneak Attack (%s)" % a.name)) if dice != "" else ["no dice left", 0]
	if r.is_empty():
		return
	var said := "Sneak Attack: %s%s" % [r[0], (" " + typ) if typ != "" and dice != "" else ""]
	var more := picks.map(func(o): return [Cunning.line(o), t.accent if now.go == "yes" else t.text2])
	_sneak_leave(picks)
	if now.go == "if":
		out.lines.append([said + ", if " + str(now.why), t.text2])
		out.lines.append_array(more)
		out.maybe += int(r[1])
		return
	out.lines.append(["%s (%s)" % [said, now.why], t.accent])
	out.lines.append_array(more)
	out.add += int(r[1])
	if turn != "":
		_sneak = {"turn": turn, "from": "%s (%s)" % [str(a.name), str(U.dg(ch, "identity").get("name", ""))], "seen": _smite_seen(net)}

# ---------- 2024's Cunning Strike (core/cunning.gd, ui/cunning.gd) ----------
# At a table Sneak Attack's dice wait for the DM's device to say it hit, by the hit's own words (as Divine Strike's
# question does, so with any version of the DM's app), then go to it as damage of their own with what was picked.
const UNSURE := "your hit before this one missed"  # (as core/play.gd sneak_now says it)
var _sneak_wait := []  # [{name, n (its d6), crit, typ, why, iff (the app can't tell that it counts), wm, turn, off, ms, seen, tg}]

func _sneak_ask(w: Dictionary) -> void:
	var net = _table()
	if not await _ask_turn("_sneak_wait", w):
		return
	var to := str(w.tg.get("name", "it"))
	var used := _sneak_used(str(w.turn), net)
	if used == "yes":
		_ask_done(w)
		return  # another swing this turn had it
	if used == "ask" and not w.get("unsure", false):  # one the DM's device never got (its phone was asleep) had it: only they know
		w.merge({"unsure": true, "iff": true, "why": UNSURE + (", and " + str(w.why) if w.iff else "")}, true)
	var down: bool = w.get("down", false) == true or _fell(w)
	var picks = await _sneak_away(w, to) if down else await _sneak_pick("%s hits" % str(w.name), ("if " if w.iff else "") + str(w.why), w)
	if not is_inside_tree():
		return  # asked again on the new sheet (_carry)
	if _missed_now("_sneak_wait", w) or picks == null or (down and picks.is_empty()):
		_ask_done(w)
		return
	if not down and _fell(w):  # someone else dropped it while this was asked
		_ask_done(w)
		_toast("Sneak Attack", "%s is down already" % to, "")
		return
	var r: Array = ["", 0]
	var dice := Cunning.dice(int(w.n) - Cunning.cost(picks), w.crit)
	if not down and dice != "":
		r = await _roll_text_real(dice, "Sneak Attack (%s)" % w.name)
	_ask_done(w)  # (after its dice: with two swings that hit, the second one's card came up over your own dice's pad)
	if r.is_empty() or (not down and not _still_on("_sneak_wait", w, "Sneak Attack")):
		return
	if str(w.turn) != "":
		_sneak = {"turn": w.turn, "from": "%s (%s)" % [w.name, str(U.dg(ch, "identity").get("name", ""))], "seen": w.seen, "line": str(w.get("line", ""))}
	_sneak_leave(picks)
	var lines: Array = [["Sneak Attack: %s %s (%s)" % [r[0], w.typ, w.why], t.accent]] if str(r[0]) != "" else []
	lines.append_array(picks.map(func(o): return [Cunning.line(o), t.accent]))
	_toast("Sneak Attack", lines, [[str(r[1]), dmg_col()]] if int(r[1]) > 0 else "")
	if down:
		return
	var more := {"rolls": _said_rolls(lines), "aim": w.tg, "wm": w.wm, "nofx": true, "log": net.new_id()}.merged(_rides(w))
	var saves: Array = picks.filter(func(o): return str(o.save) != "")
	if saves.size():
		more["after"] = {"on": "", "do": saves.map(func(o): return {"p": o.p, "dc": o.dc, "y24": true})}
		_after_told.append({"log": more.log, "ms": Time.get_ticks_msec(), "to": to})
		_hear(net, _after_heard)
	_send_attack("Sneak Attack", null, false, int(r[1]), str(w.typ), false, more)

# The card: the options picked, [] for all the dice (tapped away too), null for no Sneak Attack. w: {n, crit, iff, off, tg}.
func _sneak_pick(title: String, right: String, w: Dictionary):
	var net = _table()
	var id := str(U.dg(w, "tg").get("id", ""))
	var M = load("res://core/monsters.gd")
	var big: bool = id != "" and net.table_tokens().any(func(tk): return tk is Dictionary and str(tk.get("id", "")) == id and M.squares(M.token_size(tk)) > 2)
	var at := {"n": int(w.n), "crit": w.crit, "most": Cunning.most(ch), "opts": Cunning.options(ch, {"big": big, "off": w.get("off", false), "still": _aiming(net)}), "iff": right if w.get("iff", false) else ""}
	return await _card_ask(func(done: Callable): return CunningUi.card(t, title, right, at, done), null if at.iff != "" else [], _called_off.bind(w))

# Steady Aim this turn: "your Speed is 0 until the end of the current turn".
func _aiming(net) -> bool:
	return net != null and net.role != "" and str(net.my_turn().get("aim", "")) != ""

# The swing dropped it on its own. Sneak Attack's dice would have been part of it, so Withdraw is still the rogue's to
# take, asked only with another foe within 10 ft.
func _sneak_away(w: Dictionary, to: String) -> Array:
	var o: Array = Cunning.options(ch, {"off": w.off, "still": _aiming(_table())}).filter(func(x): return x.p == "Withdraw" and x.no == "")
	if o.is_empty() or w.iff or str(w.turn) == "" or _foes_near({}, 10, str(w.tg.get("id", ""))).is_empty():
		return []
	var got := await _ask_type("Cunning Strike", ["yes", "no"], "", {"yes": "Withdraw · up to %d ft" % int(o[0].ft), "no": "Stay here"}, "step away?",
		"Your %s dropped %s. For 1d6 of your Sneak Attack you can walk away, and nobody gets an opportunity attack." % [str(w.name).to_lower(), to])
	return o if got == "yes" else []

# Withdraw: "Immediately after the attack, you move up to half your Speed without provoking Opportunity Attacks."
func _sneak_leave(picks: Array) -> void:
	for o in picks:
		if str(o.p) == "Withdraw":
			_free_feet(int(o.ft))
		elif str(o.p) == "Stealth" and not _hid_was.is_empty() and Hide.total(ch) <= 0 and _table() != null:
			_table().hide_me(int(_hid_was.n))  # "this attack doesn't end that condition on you" (core/cunning.gd says where they must end)

# Feet to walk now on top of the turn's own, with no opportunity attacks (core/table_net.gd free_walk).
func _free_feet(ft: int) -> void:
	var net = _table()
	if net == null or not net.is_my_turn():
		return
	var left: int = net.free_walk_ft()  # (a second one in a turn: what the first gave stays, walked or not)
	net.turn["free_more"] = int(net.turn.get("free_more", 0)) + int(net.turn.get("free_ft", 0)) - left
	net.turn["free_at"] = int(net.turn.get("moved", 0))
	net.turn["free_ft"] = left + ft
	net.turn_changed.emit()

# A class feature's dice "once on each of your turns" on a hit (core/class_play.gd: Divine Strike, 2024's
# Frenzy), doubled on a critical hit: d {dice, type}. In a fight on this player's own turn only (not on an
# opportunity attack), and once: when the DM's device hasn't said how the last swing went, rolled "if that
# one missed" and not counted. Outside a fight there are no turns to count.
# d.picks: a choice of type ("choose when you hit"), asked as Chromatic Orb's is, the last pick lit
# (state.strikeLast, by the feature's name). Closed: kept for a later hit this turn. At a table, aimed at
# someone, it's asked once the DM's device says it hit, and goes to it as its own damage, as Divine Smite does
# (_strike_ask): the swing never waits on the question (the review, 2026-12-24: a phone turned with it open
# lost the whole attack).
var _rider_used := {}  # name: as _sneak

func _turn_rider(a: Dictionary, crit: bool, out: Dictionary, net, name: String, d: Dictionary, own: String) -> void:
	var turn := _any_turn_key(net)
	if str(d.get("dice", "")) == "" or (turn != "" and not net.is_my_turn() and not d.get("any", false)):
		return
	var used := _once_used(_rider_used.get(name, {}), turn, net)
	if used == "yes" or (used == "ask" and d.has("slot") and not _dm_hears()):  # (no slot spent on an "if")
		return
	var typ := str(d.type)
	if d.get("picks") is Array:
		if _dm_hears():
			_strike_wait.append({"strike": name, "name": str(a.name), "d": d, "crit": crit, "turn": turn, "ms": Time.get_ticks_msec(), "seen": _smite_seen(net), "tg": net.my_target().duplicate()})
			_hear(net, _verdicts)
			return
		typ = await _strike_type(name, d, crit)
		if typ == "":
			out.lines.append(["%s: kept for a later hit" % name, t.text2])
			return
	var r: Array = await _roll_text_real(crit_dice(str(d.dice)) if crit else str(d.dice), "%s (%s)" % [name, a.name])
	if r.is_empty() or not _strike_pays(d):
		return
	var said := "%s: %s%s" % [name, r[0], (" " + typ) if typ != "" else ""]
	if str(d.get("then", "")) != "":
		said += " · " + str(d.then)
	if used == "ask":
		out.lines.append([said + ", if your last attack missed (once a turn)", t.text2])
		out.maybe += int(r[1])
		return
	out.lines.append([said, t.accent])
	_rider_add(out, int(r[1]), typ, own)
	if d.get("heals", false):
		_drink_heals.call_deferred()
	if turn != "":
		_rider_used[name] = {"turn": turn, "from": "%s (%s)" % [str(a.name), str(U.dg(ch, "identity").get("name", ""))], "seen": _smite_seen(net)}

# What a strike costs, spent once its dice are rolled (Eldritch Smite's pact slot). False when it's gone.
func _strike_pays(d: Dictionary) -> bool:
	if d.has("res"):
		var paid := ClassPlay.spend_one(ch, str(d.res))
		_changed_quiet()
		return paid
	if not d.has("slot"):
		return true
	if not Play.smite_spend(ch, str(d.slot)):
		return false
	_changed_quiet()
	return true

# Its question: the type picked, kept as the next one's first; "" when closed.
# iff: "if …, " in front of the question.
func _strike_type(name: String, d: Dictionary, crit: bool, to := "", iff := "") -> String:
	if d.has("save"):  # an item's: nothing to ask
		return str(d.type)
	if d.has("words"):  # yes or no: it costs something
		var got := await _ask_type(name, ["yes", "no"], "", {"yes": str(d.words) % (crit_dice(str(d.dice)) if crit else str(d.dice)), "no": "Not now"}, iff + str(d.ask),
			str(d.hint) if d.has("hint") else "Once a turn%s. %d pact slot%s left." % [(", on " + to) if to != "" else "", int(d.left), "" if int(d.left) == 1 else "s"])
		return str(d.type) if got == "yes" else ""
	var st: Dictionary = Play._state(ch)
	var kept: Dictionary = st.strikeLast if st.get("strikeLast") is Dictionary else {}
	var last := str(kept[name]) if str(kept.get(name, "")) in d.picks else str(d.type)
	var typ := await _ask_type(name, d.picks, last, {}, iff + "which type?", "%s more%s, once %s turn. Close this to keep it for a later hit." % [crit_dice(str(d.dice)) if crit else str(d.dice), (" on " + to) if to != "" else "", "a" if d.get("any", false) else "on your"])
	if typ != "":
		kept[name] = typ
		Play._state(ch)["strikeLast"] = kept
		_changed_quiet()
	return typ

# The swings whose strike waits for the DM's device's word: [{strike, name (the attack's), d, crit, turn, ms, seen, tg}].
# More than one: a second swing before the DM has said how the first went.
var _strike_wait := []

func _strike_ask(w: Dictionary) -> void:
	var net = _table()
	if not await _ask_turn("_strike_wait", w):
		return
	var used := _once_used(_rider_used.get(w.strike, {}), str(w.turn), net)
	if used == "yes":
		_ask_done(w)
		return  # another swing this turn had it
	if w.get("down", false) or _fell(w):  # (only one that heals comes this far: _asks_down)
		await _drink_down(w)
		return
	var typ := await _strike_type(str(w.strike), w.d, w.crit, str(w.tg.get("name", "it")), "if %s, " % UNSURE if used == "ask" else "")  # (as _sneak_ask)
	if typ == "" or _missed_now("_strike_wait", w):
		_ask_done(w)
		return
	if _fell(w):  # someone else dropped it while this was asked
		if w.d.get("heals", false):
			await _drink_down(w)
			return
		_ask_done(w)
		_toast(str(w.strike), "%s is down already%s" % [str(w.tg.get("name", "it")), ": no slot spent" if w.d.has("slot") else ""], "")
		return
	var r: Array = await _roll_text_real(crit_dice(str(w.d.dice)) if w.crit else str(w.d.dice), "%s (%s)" % [w.strike, w.name])
	_ask_done(w)  # (after its dice: the next swing's question looks at what this one used)
	if r.is_empty() or not _still_on("_strike_wait", w, str(w.strike)) or not _strike_pays(w.d):
		return
	_strike_had(w)
	var lines := [["%s: %s %s" % [w.strike, r[0], typ], t.accent]]
	_toast(str(w.strike), lines, [[str(r[1]), dmg_col()]])
	var more := {"rolls": _said_rolls(lines), "aim": w.tg}.merged(_rides(w))
	if str(w.d.get("then", "")) != "":
		lines.append([_cap(str(w.d.then)), t.text2])
		more["then"] = str(w.d.then)  # on the DM's card
	if w.d.has("save"):  # a Dagger of Venom's poison: used up by the hit, and all of it on its save
		more.merge(w.d.save)
		ItemPlay.end(ch, "sw:" + str(w.d.item))
		_changed_quiet()
	_send_attack(str(w.strike), null, false, int(r[1]), typ, w.d.has("save") or w.d.has("how"), more.merged(w.d.get("how", {})))
	if w.d.get("heals", false):
		await _drink_heals()

# This turn's one of it is had.
func _strike_had(w: Dictionary) -> void:
	if str(w.turn) != "":
		_rider_used[w.strike] = {"turn": w.turn, "from": "%s (%s)" % [w.name, str(U.dg(ch, "identity").get("name", ""))], "seen": w.seen, "line": str(w.get("line", ""))}

# 2024's Lifedrinker on a hit that dropped it: no more damage to do, but "when you hit" gives the Hit Die all the same
# (Duet's list, 2026-12-30, #13). Not taken, it's there for the next swing.
func _drink_down(w: Dictionary) -> void:
	_ask_done(w)
	if await _drink_heals():
		_strike_had(w)

# 2024's Lifedrinker, with its damage: "you can expend one of your Hit Point Dice to roll it and regain a number of
# Hit Points equal to the roll plus your Constitution modifier (minimum of 1 Hit Point)". Asked while hurt, with a die left.
func _drink_heals() -> bool:
	var hp: Dictionary = Rules.compute(ch).hitPoints
	var dice: Array = Play.hit_dice(ch).filter(func(d): return int(d.left) > 0)
	if dice.is_empty() or int(hp.current) >= int(hp.max) or int(hp.current) <= 0:
		return false
	var words := {"no": "Not now"}
	for d in dice:
		words[str(d.die)] = "Spend a d%d · %d left" % [int(d.die), int(d.left)]
	var got := await _ask_type("Lifedrinker", dice.map(func(d): return str(d.die)) + ["no"], "", words, "a Hit Die to heal?",
		"You're at %d of %d. The die and your Constitution modifier come back to you, at least 1." % [int(hp.current), int(hp.max)])
	if got in ["", "no"]:
		return false
	var r: Array = await _roll_text_real("1d" + got, "Lifedrinker (a Hit Die)")
	if r.is_empty() or Play.spend_hit_dice(ch, int(got), 1) < 1:
		return false
	var back := Play.hit_die_hp(ch, int(r[1]), int(got))
	Play.heal(ch, back)
	_changed()
	_toast("Lifedrinker", [["%s, and Constitution: %d HP back" % [str(r[0]), back], t.success]], [["+%d" % back, t.success]])
	return true

# ---------- what a hit still owes ----------
# What waits for the DM's device to say a swing hit (Divine Smite, Brutal Strike, a goliath's gift, Cleave, a strike
# with a type to pick), and the question each asks then, one at a time.
# down: asked too when that hit dropped its target. wound: only when it took damage. no: what's done when it isn't asked.
# In the order one swing makes them.
const OWED := {"_sneak_wait": {"ask": "_sneak_ask", "down": true}, "_strike_wait": {"ask": "_strike_ask"}, "_brutal_wait": {"ask": "_brutal_ask"},
	"_smite_wait": {"ask": "_smite_ask"}, "_gift_wait": {"ask": "_gift_ask", "wound": true}, "_coat_wait": {"ask": "_coat_go", "no": "_coat_off"},
	"_slay_wait": {"ask": "_slay_ask", "wound": true}, "_drain_wait": {"ask": "_drain_ask", "down": true}, "_after_wait": {"ask": "_after_ask"},
	"_cleave_wait": {"ask": "_cleave_ask", "down": true}, "_vital_wait": {"ask": "_vital_ask", "down": true, "wound": true},
	"_prey_wait": {"ask": "_prey_ask", "down": true, "wound": true}, "_walk_wait": {"ask": "_walk_ask", "down": true}, "_turn_wait": {"ask": "_turn_ask"}}
var _missed := []  # the swings the DM's device called a miss: [{key, w}], for a minute more
var _asks := []  # the questions on hits: [{key, w}], the first one up, the others behind it

# The history changed: the DM's device's line for each swing waited on.
func _verdicts() -> void:
	for k in OWED:
		if k != "_turn_wait":  # (that one waits for a miss: _turn_verdict)
			_verdict(k)

# A hit: its question. A miss, a creature the hit dropped already, or no word in a minute: nothing asked, nothing spent.
func _verdict(key: String) -> void:
	var waits: Array = get(key)
	for w in waits.duplicate():
		var word := _word(key, w)
		if word == "":
			continue
		waits.erase(w)
		for o in waits:  # that line is this swing's, not the next one's with the same weapon
			if str(o.get("strike", "")) == str(w.get("strike", "")):  # (another strike of this same swing waits on it too: Lifedrinker, Eldritch Smite)
				(o.seen as Array).append(str(w.get("line", "")))
		if word == "hit":
			call(OWED[key].ask, w)
		elif OWED[key].has("no"):
			call(OWED[key].no, w)

# What the DM's device says of the swing w waits on: "" (nothing yet), "hit" or "no" (a miss, a creature it dropped
# already, or no word in a minute).
func _word(key: String, w: Dictionary) -> String:
	var net = _table()
	if net == null or net.role == "" or Time.get_ticks_msec() - int(w.ms) > 60000:
		return "no"
	var e := _hit_line(net, w)
	if e.is_empty():
		return ""
	w["line"] = str(e.get("id", ""))
	return _line_says(key, w, e)

# A miss is kept: the DM can still call it a hit ("It hits" on their card), and then it's asked (_missed_verdict).
func _line_says(key: String, w: Dictionary, e: Dictionary) -> String:
	if e.get("dm_away", false):
		return "no"  # it never reached the DM's device (core/table_net.gd send_attack)
	if e.get("miss", false) or e.get("undone", false):
		w["ms"] = Time.get_ticks_msec()
		_missed.append({"key": key, "w": w})
		_hear(_table(), _missed_verdict)
		return "no"
	w["down"] = e.get("down", false) == true
	if w.down and not _asks_down(key, w):
		return "no"
	if (OWED[key].get("wound", false) or (key == "_coat_wait" and w.coat.p.once)) and int(e.get("taken", 1)) <= 0:
		return "no"  # ("and deal damage to it"; a poison that needs a wound)
	return "hit"

# Asked too when that hit dropped its target: by its kind (OWED), and Lifedrinker for its Hit Die.
func _asks_down(key: String, w: Dictionary) -> bool:
	return OWED[key].get("down", false) or U.dg(w, "d").get("heals", false) == true

func _missed_verdict() -> void:
	var net = _table()
	for m in _missed.duplicate():
		var e: Dictionary = net.log_entry(str(m.w.line)) if net != null and net.role != "" and Time.get_ticks_msec() - int(m.w.ms) <= 60000 else {}
		if e.is_empty():
			_missed.erase(m)
		elif not (e.get("miss", false) or e.get("undone", false)):
			_missed.erase(m)
			if _line_says(m.key, m.w, e) == "hit":
				call(OWED[m.key].ask, m.w)

# w's question's turn: behind the ones up already. False when the sheet went meanwhile (asked on the new one: _carry).
func _ask_turn(key: String, w: Dictionary) -> bool:
	_asks.append({"key": key, "w": w})
	await get_tree().process_frame
	while is_inside_tree() and not is_same(_asks[0].w, w):
		await get_tree().process_frame
	if is_inside_tree() and (_missed_now(key, w) or (not _asks_down(key, w) and _fell(w))):  # (the question before this one's dice dropped it)
		_ask_done(w)
		return false
	return is_inside_tree()

# The DM called w's hit a miss after all ("It misses", or Undo on their card).
func _called_off(w: Dictionary) -> bool:
	var net = _table()
	var e: Dictionary = net.log_entry(str(w.get("line", ""))) if net != null and net.role != "" and str(w.get("line", "")) != "" else {}
	return e.get("miss", false) == true or e.get("undone", false) == true

# …while its question waited or was up: not asked now, but again if they call it a hit once more (_missed_verdict).
func _missed_now(key: String, w: Dictionary) -> bool:
	if key == "_turn_wait" or not _called_off(w):
		return false
	_line_says(key, w, _table().log_entry(str(w.line)))
	return true

# The one a swing hit is down by now: nothing more is asked, or spent, for it.
func _fell(w: Dictionary) -> bool:
	var net = _table()
	var id := str(U.dg(w, "tg").get("id", ""))
	return net != null and id != "" and net.table_tokens().any(func(tk): return tk is Dictionary and str(tk.get("id", "")) == id and tk.has("hp") and int(tk.hp) <= 0)

# Whether w's hit still stands once its question, or its dice, is answered: the DM hasn't called it a miss and nobody else
# dropped its target meanwhile. Looked at before anything is paid for it (a smite's slot went on a miss: the audit,
# 2026-12-26). to: the one picked instead of w's own target.
func _still_on(key: String, w: Dictionary, what: String, to := "") -> bool:
	if _missed_now(key, w):
		return false
	var tg: Dictionary = U.dg(w, "tg") if to == "" else _table().table_token(to)
	if _fell({"tg": tg}):
		_toast(what, "%s is down already: nothing spent" % str(tg.get("name", "it")), "")
		return false
	return true

func _ask_done(w: Dictionary) -> void:
	_asks = _asks.filter(func(q): return not is_same(q.w, w))

# A swing with something waiting on it goes to the DM's device with no damage too (a dagger's 1 − 1): its word is
# what's waited for. The review, 2026-12-24: unsent, the next hit's line was taken for its own.
func _owed(attack: String) -> bool:
	for k in OWED:
		if get(k).any(func(w): return str(w.get("name", "")) == attack):
			return true
	return false

# Turning a phone or unfolding one makes the sheet anew (main.gd _on_resize): what a hit still waits for or asks,
# and what's used this turn, goes over to the new one.
const CARRY := ["_steed_new", "_emp_wait", "_meta_on", "_smite_wait", "_brutal_wait", "_gift_wait", "_cleave_wait", "_strike_wait", "_turn_wait", "_after_wait", "_coat_wait", "_after_told", "_after_spent", "_stunned", "_missed", "_drain_wait", "_sneak_wait", "_sneak", "_savage", "_rider_used", "_cleaved", "_last_hit", "_walk_wait", "_vital_wait", "_prey_wait", "_preyed", "_studied", "_slay_wait", "_last_due", "_line_gave"]

func _hear(net, verdict: Callable) -> void:
	if not net.combat_changed.is_connected(verdict):
		net.combat_changed.connect(verdict)

func _exit_tree() -> void:
	var over := {}
	for k in CARRY + ["_asks"]:
		if not get(k).is_empty():
			over[k] = get(k)
	if not over.is_empty():
		_carry.bind(get_tree(), ch, over).call_deferred()

static func _carry(tree: SceneTree, of: Dictionary, over: Dictionary) -> void:
	for sh in tree.get_nodes_in_group("cc_sheets"):
		if not sh.area and is_same(sh.ch, of) and not sh.is_queued_for_deletion():
			sh._carried(over)
			return

func _carried(over: Dictionary) -> void:
	for k in CARRY:
		if over.has(k) and get(k).is_empty():
			set(k, over[k])
	var net = _table()
	if net == null or net.role == "":
		return
	for q in over.get("_asks", []):  # every question, the one that was up first
		call(OWED[q.key].ask, q.w)
	for m in _missed:
		m.w["ms"] = Time.get_ticks_msec()
		_hear(net, _missed_verdict)
	for k in OWED:
		for w in get(k):
			w["ms"] = Time.get_ticks_msec()
	_hear(net, _verdicts)
	_verdicts()
	if _turn_wait.size():
		_hear(net, _turn_verdict)
		_turn_verdict()
	if _emp_wait.size():
		_hear(net, _emp_verdict)
	if _after_told.size():
		_hear(net, _after_heard)
	if _after_spent.size():
		_hear(net, _after_back)
	if _last_due.size():
		_last_go()

# ---------- a miss that can still be turned (core/again.gd: Stroke of Luck, 2024's Peerless Skill) ----------
# Only the DM's device knows an attack missed. The attack goes with the id its History line is to have (r.log), so
# its miss is known for its own; then the question, and the same attack once more on that line (r.again,
# ui/hit_card.gd player_attack). A DM's app from before 2026-12-25 writes a line of its own: nothing's asked.
var _turn_wait := []  # [{name, r (what was sent), d (its d20), tg, ms}], and once Peerless Skill's die is on it: owed

static func _to_hit_in(rolls) -> Dictionary:
	for x in rolls if rolls is Array else []:
		if x is Dictionary and x.has("d"):
			return x
	return {}

# A spell of theirs, not an item's own power (the Ring of the Ram's): what Metamagic goes on.
func _is_spell(what: String) -> bool:
	var i := _spell_at(what)
	return i >= 0 and s.spells[i].get("power", false) != true

func _turn_watch(net, r: Dictionary) -> void:
	var th := _to_hit_in(r.get("rolls"))
	if th.is_empty() or r.get("nat1", false):
		return
	if th.get("sure", false):
		r["sure"] = true  # (a natural 1 turned already: _d20)
		return
	var spell := _is_spell(str(r.attack))  # (now: one cast from an item is off the sheet by the time it's asked)
	if Again.options(ch, {"kind": "attack", "d": int(th.d), "missed": true, "spell": spell}).is_empty():
		return
	if str(r.get("log", "")) == "":
		r["log"] = net.new_id()
	_turn_wait.append({"name": str(r.attack), "r": r.duplicate(true), "d": int(th.d), "spell": spell, "ms": Time.get_ticks_msec(), "tg": {"id": r.to_id, "name": r.to}})
	_hear(net, _turn_verdict)

func _turn_verdict() -> void:
	var net = _table()
	for w in _turn_wait.duplicate():
		if net == null or net.role == "" or Time.get_ticks_msec() - int(w.ms) > 60000:
			_turn_wait.erase(w)
			continue
		var e: Dictionary = net.log_entry(str(w.r.log))
		if w.has("owed"):
			if not e.get("again", false):
				continue  # (the miss from before the die)
			_turn_wait.erase(w)
			var hit: bool = not e.get("miss", false) and not e.get("undone", false)
			for o in w.owed:
				if hit:
					Again.spend(ch, o)
			if hit:
				_status_saved()
			var name := " and ".join((w.owed as Array).map(func(o): return str(o.name)))
			_toast(name, [["%s: it hits %s" % [name, str(w.tg.name)] if hit else "%s: it still misses, so the use isn't spent" % name, t.success if hit else t.text2]], "")
		elif e.get("miss", false) and not e.get("undone", false):  # (one the DM calls a miss after all, too)
			_turn_wait.erase(w)
			_turn_ask(w)

func _turn_ask(w: Dictionary) -> void:
	if not await _ask_turn("_turn_wait", w):
		return
	var hold: Node = HoldTurn.start(self)
	await _turn_asked(w)
	HoldTurn.let_go(hold)

# The uses put on a miss that the DM's device hasn't answered yet: spent if it hits.
func _turn_held() -> Dictionary:
	var out := {}
	for w in _turn_wait:
		for o in w.get("owed", []):
			out[o.key] = int(out.get(o.key, 0)) + 1
	return out

func _turn_asked(w: Dictionary) -> void:
	# Peerless Skill's die on the miss before this one: whether it was spent is a moment away.
	var since := Time.get_ticks_msec()
	while not _turn_held().is_empty() and Time.get_ticks_msec() - since < 6000:
		await get_tree().process_frame
	var net = _table()
	if net == null or net.role == "":
		_ask_done(w)
		return
	var r: Dictionary = (w.r as Dictionary).duplicate(true)
	var th := _to_hit_in(r.rolls)
	var q := {"kind": "attack", "title": str(r.attack), "what": str(w.tg.name), "d": int(w.d), "bonus": int(r.roll) - int(w.d), "missed": true, "real": RollPad.real_dice(), "held": _turn_held,
		"spell": w.get("spell", false) == true, "mode": str(th.get("mode", "")), "dice": U.ag(th, "dice"),
		"was": str(th.t).trim_prefix("to hit ").get_slice(" = ", 0)}
	var up := {}
	var shut := func():
		if is_instance_valid(up.get("h")):
			up.h.queue_free()
	var told := func():  # the DM called it a hit meanwhile
		if not net.log_entry(str(r.log)).get("miss", false):
			shut.call()
	net.combat_changed.connect(told)
	await AgainUi.offer(get_tree(), t, ch, q, func(box: Control): up["h"] = _sheet(box), shut, _hand, func(): await _dice_wait())
	net.combat_changed.disconnect(told)
	if not is_inside_tree() or is_queued_for_deletion():
		return  # asked again on the new sheet (_carry)
	_ask_done(w)
	if (q.used as Array).is_empty():
		return
	_status_saved()
	r["again"] = true
	if int(q.d) == 20:  # 2024's Stroke of Luck: a 20 is a critical hit
		r["roll"] = int(r.roll) - int(w.d) + 20
		r["crit"] = true
		await _turn_crit(r)
		if not is_inside_tree():
			return
		for m in _missed:  # what else waits on this swing doubles its dice too
			if str(m.w.get("line", "")) == str(r.log):
				m.w["crit"] = true
	else:
		r["roll"] = Again.total(q)
		if q.get("sure", false):
			r["sure"] = true
		elif int(q.d) == 1:
			r["nat1"] = true  # (Seeking Spell's new roll: it misses whatever its total)
	th["t"] = "to hit %s = %d" % [Again.said(q) if int(q.d) != 20 else "d20 (20) %s %d" % ["+" if int(q.bonus) >= 0 else "−", absi(int(q.bonus))], int(r.roll)]
	r.rolls = _said_rolls(q.notes) + r.rolls
	if q.has("owed"):
		_turn_wait.append(w.merged({"r": r, "owed": q.owed, "ms": Time.get_ticks_msec()}, true))
	var new_ones := (r.rolls as Array).filter(func(x): return x.has("d") or str(x.t).begins_with(CRIT_AGAIN))  # (its damage was said with the swing)
	var said := (q.notes as Array).map(func(n): return [str(n), t.accent]) + new_ones.map(func(x): return [str(x.t).substr(0, 1).to_upper() + str(x.t).substr(1), hit_col() if x.has("d") else dmg_col()])
	if new_ones.size() > 1:
		said.append(["With the %d from before: %d" % [int(w.r.dmg), int(r.dmg)], t.text2])
	_toast("%s → %s" % [str(r.attack), str(w.tg.name)], said, [[str(r.roll), hit_col()], [" / ", t.text2], [str(r.dmg), dmg_col()]])
	_dice_go()
	_hand.then(net.send_attack.bind(r))

# A swing that's a critical hit after all: the damage it rolled stays, and its dice are rolled once more on top (not
# those of an "if"). What each was is in its words: "Sneak Attack: 10d6 (…) = 34 piercing".
const CRIT_AGAIN := "Critical, its dice again: "

func _turn_crit(r: Dictionary) -> void:
	var had: bool = r.get("critical", false) == true  # doubled already (a creature that can't move)
	r["critical"] = true
	if had:
		return
	var re := RegEx.create_from_string("(\\d+d\\d+) \\(.*?\\) ?.*?= \\d+ ?([a-z]*)")
	var past := false
	for x in (r.rolls as Array).duplicate():
		var m := re.search(str(x.t)) if past and not str(x.t).contains(", if ") else null
		past = past or x.has("d")
		if m == null:
			continue
		var got: Array = await _roll_text_real(m.get_string(1), "%s, a critical hit" % str(r.attack))
		if got.is_empty():
			continue
		r["dmg"] = int(r.dmg) + int(got[1])
		var typ := m.get_string(2)
		for p in r.get("parts", []):
			if str(p.type) == typ:
				p.n = int(p.n) + int(got[1])
		r.rolls.append(CombatLog.roll("", CRIT_AGAIN + "%s%s" % [got[0], (" " + typ) if typ != "" else ""]))

# A Hunter's Colossus Slayer (core/class_play.gd colossus): once a turn, anyone's (an opportunity attack on another's
# counts anew). Whether the creature is hurt is the DM's to know: sent when History has a hit on it with damage;
# else rolled and shown with its condition, as Sneak Attack's "if".
func _colossus(a: Dictionary, crit: bool, out: Dictionary, net, own: String) -> void:
	var d := ClassPlay.colossus(ch, a)
	if d.is_empty():
		return
	var turn := _any_turn_key(net)
	var used := _once_used(_rider_used.get("Colossus Slayer", {}), turn, net)
	if used == "yes":
		return
	var r: Array = await _roll_text_real(crit_dice(str(d.dice)) if crit else str(d.dice), "Colossus Slayer (%s)" % a.name)
	if r.is_empty():
		return
	var ifs := (["your last attack missed (once a turn)"] if used == "ask" else []) + ([] if _is_hurt(net) else ["it was hurt before this hit"])
	var said := "Colossus Slayer: %s%s" % [r[0], (" " + own) if own != "" else ""]
	if ifs.size():
		out.lines.append([said + ", if " + " and ".join(ifs), t.text2])
		out.maybe += int(r[1])
		return
	out.lines.append([said, t.accent])
	_rider_add(out, int(r[1]), own, own)
	if turn != "":
		_rider_used["Colossus Slayer"] = {"turn": turn, "from": "%s (%s)" % [str(a.name), str(U.dg(ch, "identity").get("name", ""))], "seen": _smite_seen(net)}

# Whether the players know my target is hurt: History has a hit on it (core/hurt.gd seen).
func _is_hurt(net) -> bool:
	var tg: Dictionary = net.my_target() if net != null and net.role != "" else {}
	return not tg.is_empty() and load("res://core/hurt.gd").seen(net.combat_log, tg)

# The Sneak Attack last sent with a hit: {turn, from, seen (the history's hit lines there were)}.
var _sneak := {}

# "fight/round/whose turn" of my fight, anyone's turn; "" with no fight or before its first turn.
func _any_turn_key(net) -> String:
	var f: Dictionary = net.my_fight() if net != null and net.role != "" else {}
	return "%s/%d/%s" % [str(f.get("id", "")), int(f.round), str(f.get("cur", ""))] if int(f.get("round", 0)) > 0 else ""

# Whether this turn's Sneak Attack is used: "" (no: none yet, or the DM's device says that attack missed,
# or its hit was undone), "yes", or "ask" (it hasn't said yet).
func _sneak_used(turn: String, net) -> String:
	return _once_used(_sneak, turn, net)

# The same for anything that's once a turn and only counts on a hit: w is what was noted with it, as _sneak.
func _once_used(w: Dictionary, turn: String, net) -> String:
	if turn == "" or str(w.get("turn", "")) != turn:
		return ""
	var line := str(w.get("line", ""))  # its own, when it's known (a strike's)
	var e: Dictionary = net.log_entry(line) if line != "" else _own_line(net, w, str(w.from))
	if e.is_empty() or e.get("dm_away", false):  # (nobody has said whether that one hit)
		return "ask"
	return "" if e.get("miss", false) or e.get("undone", false) else "yes"

# 2024's Savage Attacker (core/gifts.gd): "Once per turn when you hit a target with a weapon, you can roll the
# weapon's damage dice twice and use either roll against the target" (SRD 5.2). The better roll is kept for
# them; a swing the DM's device calls a miss doesn't use it up. Outside a fight there are no turns to count.
var _savage := {}  # as _sneak

func _savage_free() -> bool:
	var net = _table()
	return _once_used(_savage, _any_turn_key(net), net) == ""

func _savage_note(attack: String) -> void:
	var net = _table()
	var turn := _any_turn_key(net)
	if turn != "":
		_savage = {"turn": turn, "from": "%s (%s)" % [attack, str(U.dg(ch, "identity").get("name", ""))], "seen": _smite_seen(net)}

# Divine Smite after a hit with a melee weapon (2024: or an Unarmed Strike; core/play.gd smite_rules):
# a chip for each slot level it can spend (2024: Free, once a long rest), your last pick first, and
# No smite. Its radiant dice on their own line under the weapon's, added to what goes to the DM (rr,
# _rider_roll's). An undead or a fiend aimed at: +1d8; nobody aimed at: that d8 rolled "if it's an
# undead or a fiend", not counted. 2024: the bonus action, so not when it's used.
# At a table, aimed at someone: only the DM's device knows its AC, so the question waits until it
# says the hit landed (_smite_ask), and the Smite goes to the DM as its own radiant damage (the
# user's test, 2026-12-16: Bee's swing missed AC 12, and a slot picked before that would have been
# spent on the miss).
func _smite(a: Dictionary, crit: bool, hit: bool, rr: Dictionary) -> void:
	_hit_crit = {"name": str(a.get("name", "")), "crit": crit, "miss": not hit, "ms": Time.get_ticks_msec(), "turn": _my_turn_key()}
	var yr := Play.smite_rules(ch)
	var kind := str(a.get("kind", ""))
	# (2024: "after hitting a target with a Melee weapon", thrown or not; 2014: "a melee weapon attack".)
	if yr == "" or not hit or a.get("ranged", false) == true or (yr == "2014" and _thrown_far(a)) or not (kind == "weapon" or (yr == "2024" and kind == "unarmed")):
		return
	var net = _table()
	if _dm_hears():
		_smite_wait.append({"name": str(a.name), "a": a.duplicate(), "crit": crit, "ms": Time.get_ticks_msec(), "seen": _smite_seen(net), "tg": net.my_target().duplicate()})
		_hear(net, _verdicts)
		return
	var got := await _smite_roll(a, crit, net)
	if not got.is_empty():
		rr.lines.append_array(got.lines)
		_rider_add(rr, int(got.add), "radiant", _dmg_type(a))
		rr.maybe += int(got.maybe)

# The swings whose Smite waits for the DM's device to say whether they landed: [{name, a, crit, ms, seen (the history's
# hit lines there were), tg (who the swing was aimed at)}]. More than one: a second swing before the DM's word on the first.
var _smite_wait := []

func _smite_seen(net) -> Array:
	return (net.combat_log as Array).filter(func(e): return e is Dictionary and str(e.get("k", "")) == "hit").map(func(e): return str(e.get("id", "")))

# The question, then its radiant damage to the DM, for the one the swing hit.
func _smite_ask(w: Dictionary) -> void:
	if not await _ask_turn("_smite_wait", w):
		return
	var got := await _smite_roll(w.a, w.crit, _table(), func(): return not _still_on("_smite_wait", w, "Divine Smite"), U.dg(w, "tg"))
	_ask_done(w)
	if got.is_empty() or int(got.add) <= 0:
		return  # (no bonus action left: not said after every hit)
	_toast("Divine Smite", got.lines, [[str(got.add), dmg_col()]])
	_send_attack("Divine Smite", null, false, int(got.add), "radiant", false, {"rolls": _said_rolls(got.lines), "aim": w.get("tg", {})}.merged(_rides(w)))

# ---------- a 2024 fighter's Studied Attacks (13), a 2024 Champion's walk after a critical hit ----------
# "If you make an attack roll against a creature and miss, you have Advantage on your next attack roll against that
# creature before the end of your next turn." The last attack on each creature, by its token: {log (its History line,
# where the DM's device says it missed), nat1, fight, till (the round my next turn is in)}. The next roll on it takes it off.
var _studied := {}

func _studied_miss(net, r: Dictionary) -> void:
	if not net.in_fight() or not ClassPlay.studies(ch) or str(r.get("to_id", "")) == "":
		return
	if not r.get("nat1", false) and str(r.get("log", "")) == "":
		r["log"] = net.new_id()
	var F = load("res://core/fight.gd")
	var come: bool = F.turn_come(net.fight, str(net.my_entry().get("id", "")))
	_studied[str(r.to_id)] = {"log": str(r.get("log", "")), "nat1": r.get("nat1", false) == true, "fight": _fight_id(), "till": int(net.fight.get("round", 0)) + (1 if come else 0)}

# Whether my next attack on my target has it.
func _studies(net) -> bool:
	if net == null or not net.in_fight() or _studied.is_empty():
		return false
	var w: Dictionary = _studied.get(str(_aimed(net).get("id", "")), {})
	if w.is_empty() or str(w.fight) != _fight_id() or not (w.nat1 or net.log_entry(str(w.log)).get("miss", false) == true):
		return false
	var now := int(net.fight.get("round", 0))
	return now < int(w.till) or (now == int(w.till) and (net.is_my_turn() or not load("res://core/fight.gd").turn_come(net.fight, str(net.my_entry().get("id", "")))))

# 2024's Remarkable Athlete: "immediately after you score a Critical Hit, you can move up to half your Speed without
# provoking Opportunity Attacks": once the DM's device says it hit (a 19 may miss). Off my turn (an opportunity attack's)
# before the turn moves on, on the map as a readied move goes (core/table_net.gd off_walk).
var _walk_wait := []  # as _smite_wait

func _walk_watch(net, r: Dictionary) -> void:
	if (r.get("crit", false) or r.get("critical", false)) and net.in_fight() and Edition.is_2024(ch) and Effects.has_feature(ch, "Remarkable Athlete"):
		_wait_on("_walk_wait", {"name": str(r.attack), "ms": Time.get_ticks_msec(), "seen": _smite_seen(net), "tg": {"id": r.to_id, "name": r.to}})

func _walk_ask(w: Dictionary) -> void:
	if w.get("iff", false):
		await _dice_wait()  # (said after "the DM is away", with it: there's one line for both)
	var net = _table()
	if net == null or not net.in_fight() or Cunning.half(ch) <= 0:
		return
	if net.is_my_turn():
		_free_feet(Cunning.half(ch))
	else:
		net.off_walk = {"ft": Cunning.half(ch), "when": net._turn_key()}
		net.map_changed.emit()
	if w.get("iff", false):
		net.say("turn", "The DM is away: tell them about your %s. If that critical hit lands, Remarkable Athlete: you can move %d ft more now, with no opportunity attacks." % [str(w.name), Cunning.half(ch)], 8.0)
		return
	net.say("turn", "Remarkable Athlete: a critical hit, so you can move %d ft more now, with no opportunity attacks." % Cunning.half(ch), 5.0)

# ---------- 2024's Brutal Strike (core/class_play.gd brutal; armed on the turn's bar) ----------
# Its dice go with the attack's damage, of the same type; its effect is asked once the DM's device says it hit, as
# a Divine Smite is, and goes to the DM's device as a hit with no damage (ui/hit_card.gd _mast_apply).
var _gave_up := false  # the last d20 gave up its advantage for one (core/play.gd roll_d20)
var _brutal := ""  # the attack just rolled as one
var _brutal_wait := []  # as _smite_wait

func _brutal_dice(a: Dictionary, crit: bool, rr: Dictionary) -> void:
	_brutal = ""
	var b := ClassPlay.brutal(ch)
	if b.is_empty():
		return
	var own := _dmg_type(a)
	var r: Array = await _roll_text_real(crit_dice(str(b.dice)) if crit else str(b.dice), "Brutal Strike (%s)" % a.name)
	if not r.is_empty():
		rr.lines.append(["Brutal Strike: %s%s" % [r[0], (" " + own) if own != "" else ""], t.accent])
		_rider_add(rr, int(r[1]), own, own)
	var net = _table()
	if not _dm_hears():
		rr.lines.append(["If it hits: " + " or ".join((b.effects as Array).map(func(x): return str(x))), t.text2])
		return
	_brutal_wait.append({"name": str(a.name), "ms": Time.get_ticks_msec(), "seen": _smite_seen(net), "tg": net.my_target().duplicate()})
	_hear(net, _verdicts)

func _brutal_ask(w: Dictionary) -> void:
	var net = _table()
	if not await _ask_turn("_brutal_wait", w):
		return
	var b := ClassPlay.brutal(ch)
	var from: Array = (b.get("effects", []) as Array).duplicate()
	var got := []
	for i in mini(int(b.get("picks", 0)), from.size()):
		var words := {}
		for x in from:
			words[x] = "%s · %s" % [x, ClassPlay.BRUTAL[x].short]
		var one := await _ask_type("Brutal Strike", from, "", words, "what does it do to %s?" % str(w.tg.get("name", "it")),
			"Pick one." if int(b.picks) == 1 else ("Pick two, one at a time." if i == 0 else "And the second one."))
		if one == "":
			break
		got.append(one)
		from.erase(one)
	_ask_done(w)
	if not is_inside_tree():
		return  # asked again on the new sheet (_carry)
	if got.size() and not _still_on("_brutal_wait", w, "Brutal Strike"):
		return
	for x in got:
		if x == "Forceful Blow":
			_free_feet(Cunning.half(ch))
		_send_attack("Brutal Strike", null, false, 0, "", false, {"aim": w.get("tg", {}), "mastery": {"p": ClassPlay.BRUTAL[x].p}}.merged(_rides(w)))
	if got.size():
		_toast("Brutal Strike", got.map(func(x): return ["%s: %s" % [x, ClassPlay.BRUTAL[x].does], t.accent]), "")

# ---------- a 2024 goliath's gift on a hit (core/gifts.gd ON_HIT) ----------
# "When you hit a target with an attack roll and deal damage to it, you can also…" (SRD 5.2): any attack
# roll, a spell's too, as often a day as the proficiency bonus. Asked as Divine Smite is: at a table once the
# DM's device says it hit, so a miss spends nothing; with no table, at once, its dice beside the attack's.
var _gift_wait := []  # as _smite_wait

func _gift(a: Dictionary, crit: bool, hit: bool, rr: Dictionary) -> void:
	if not hit or Gifts.on_hit(ch).is_empty():
		return
	var net = _table()
	if net != null and net.role != "" and not net.is_dm() and not net.dm_asleep() and not _aimed(net).is_empty():  # (a ray's own target)
		_gift_wait.append({"name": str(a.name), "crit": crit, "ms": Time.get_ticks_msec(), "seen": _smite_seen(net), "tg": _aimed(net).duplicate()})
		_hear(net, _verdicts)
		return
	var got := await _gift_roll(str(a.name), crit, {}, Callable(), int(a.get("ray", 0)))
	if not got.is_empty():
		rr.lines.append_array(got.lines)
		_rider_add(rr, int(got.add), str(got.type), _dmg_type(a) if a.has("damage") else str(a.get("type", "")).to_lower())

func _gift_ask(w: Dictionary) -> void:
	if not await _ask_turn("_gift_wait", w):
		return
	var got := await _gift_roll(str(w.name), w.crit, w.tg, func(): return not _still_on("_gift_wait", w, str(Gifts.on_hit(ch).get("name", ""))))
	_ask_done(w)
	if got.is_empty():
		return
	_toast(str(got.name), got.lines, [[str(got.add), dmg_col()]] if int(got.add) > 0 else "")
	_send_attack(str(got.name), null, false, int(got.add), str(got.type), false,
		{"rolls": _said_rolls(got.lines) if int(got.add) > 0 else [], "aim": w.get("tg", {}), "mastery": {"p": str(got.mast)} if str(got.mast) != "" else {}}.merged(_rides(w)))

# ---------- Vampiric Touch ----------
# "On a hit, the target takes 3d6 necrotic damage, and you regain hit points equal to half the amount of necrotic
# damage dealt" (both years): once the DM's device says it hit, by what it took after its resistances. own: the
# spell's own damage; rr's (Hex) isn't the spell's, so its share of what was taken is left out.
var _drain_wait := []  # as _smite_wait, with own and all (the whole hit)

func _drain(sp: Dictionary, own: int, rr: Dictionary) -> void:
	if SrdSpells.called(str(sp.name)) != "Vampiric Touch":
		return
	var net = _table()
	if not _dm_hears():
		rr.lines.append(["If it hits, you regain %d hit points: half its damage" % (own / 2), heal_col()])
		return
	_drain_wait.append({"name": str(sp.name), "own": own, "all": own + int(rr.add), "ms": Time.get_ticks_msec(), "seen": _smite_seen(net), "tg": net.my_target().duplicate()})
	_hear(net, _verdicts)

func _drain_ask(w: Dictionary) -> void:
	if not await _ask_turn("_drain_wait", w):
		return
	_ask_done(w)
	var had := U.dg(Play._state(ch), "drained")  # kept: the DM may change that hit later (core/table_net.gd drained)
	had[str(w.line)] = {"name": str(w.name), "own": int(w.own), "all": int(w.all), "n": 0}
	while had.size() > 10:
		had.erase(had.keys()[0])
	Play._state(ch)["drained"] = had
	var back: int = _table().drained(str(w.line), true)
	if back <= 0:
		return
	_changed()
	_toast(str(w.name), [["You regain %d hit points: half the damage it dealt" % back, heal_col()]], [["+%d" % back, heal_col()]])

# The question, its dice and its use: {name, lines, add, type, mast}; {} when left for another hit. off: as _smite_roll's.
# ray: which of Scorching Ray's it's about, when they're asked one after another.
func _gift_roll(attack: String, crit: bool, tg := {}, off := Callable(), ray := 0) -> Dictionary:
	var g := Gifts.on_hit(ch)
	if g.is_empty():
		return {}
	var dice := str(g.get("dice", ""))
	if dice != "" and crit:
		dice = crit_dice(dice)
	var got := await _ask_type(str(g.name), ["yes", "no"], "", {"yes": "Use it · %s" % (dice if dice != "" else "Prone"), "no": "Not now"}, "on this hit?" if ray <= 0 else "if Ray %d hits?" % ray,
		"%s. %d left until a long rest." % [str(g.does).substr(0, 1).to_upper() + str(g.does).substr(1) + (" (doubled: a critical hit)" if dice != "" and crit else ""), int(g.left)])
	if got != "yes" or (off.is_valid() and off.call()):
		return {}
	var out := {"name": str(g.name), "lines": [], "add": 0, "type": str(g.get("type", "")), "mast": str(g.get("mast", ""))}
	if dice != "":
		var r: Array = await _roll_text_real(dice, "%s (%s)" % [g.name, attack])
		if r.is_empty() or (off.is_valid() and off.call()):
			return {}  # tapped away from the dice: nothing spent
		out.add = int(r[1])
		out.lines.append(["%s: %s %s" % [g.name, r[0], g.type], t.accent])
	else:
		out.lines.append(["%s: %s falls prone, if it's Large or smaller" % [g.name, str(tg.get("name", "it"))], t.accent])
	for tr in Play.trackers(ch):
		if str(tr.key) == str(g.key):
			Play.set_used(ch, str(g.key), int(tr.used) + 1)
	_changed_quiet()
	return out

# ---------- poison on a weapon (core/gear_use.gd poison_of, coat) ----------
# Gear's Use one: which weapon, then the turn (an action, 2024's bonus action). On a hit it goes by itself, once the
# DM's device says it hit, as an attack of its own: the creature's save on the DM's card.
var _coat_wait := []  # as _smite_wait, one for each swing, with coat (its record in play)

func _coat_use(id: String) -> void:
	var it = Play.item(ch, id)
	var p: Dictionary = GearUse.poison_of(ch, it) if it is Dictionary else {}
	if p.is_empty() or int(U.num(it.get("quantity", 1))) <= 0:
		return
	var from := GearUse.coatable(ch)
	if from.is_empty():
		_toast(str(p.name), "It goes on a slashing or piercing weapon, or its ammunition: equip one first.", "")
		return
	var on := await _ask_type(str(p.name), from, "", {}, "on which weapon?", "A hit with it: %s. %s" % [p.does, "It lasts a minute." if int(p.rounds) > 0 else "It stays till it's delivered."])
	if on == "" or not is_inside_tree() or _through_turn("use", id):
		return
	it["quantity"] = int(U.num(it.get("quantity", 1))) - 1
	var r := GearUse.coat(ch, p, on, _fight_id(), maxi(0, _fight_round()))
	var net = _table()
	for k in ["act_undo", "bonus_undo"]:  # "Not used after all" takes it off again
		if net != null and str(U.dg(net.my_turn(), k).get("item", "")) == id:
			net.my_turn()[k]["drank"] = str(r.key)
	_changed()
	_toast(str(p.name), str(r.e.text), "", 5.0)

# Dust of Disappearance (both years): "you and each creature and object within 10 feet of you" Invisible for 2d4 minutes,
# each till they attack or cast a spell (2024: deal damage too: data/in_app.json). Who's near is ticked as Pass without
# Trace's are, before anything is spent.
const DUST := "Dust of Disappearance"

func _dust_use(id: String) -> void:
	var me := {"kind": "me", "name": "You"}
	var sp := {"name": DUST, "level": 0}
	var ans := {"targets": [me]}
	var net = _table()
	if net != null and str(net.role) != "":
		ans = await _buff_ask(-1, sp, 0)
	var it = Play.item(ch, id)
	if not ans.has("targets") or not (it is Dictionary) or int(U.num(it.get("quantity", 1))) <= 0 or not is_inside_tree() or _through_turn("use", id):
		return
	if not ans.targets.any(func(x): return str(x.get("kind", "")) == "me"):
		ans.targets.push_front(me)  # you're in it whoever else is
	it["quantity"] = int(U.num(it.get("quantity", 1))) - 1
	var r: Array = await _roll_text_real("2d4", "%s: minutes" % DUST)
	sp["duration"] = "%d minutes" % int(r[1])
	var lines: Array = [["%s minutes" % r[0], t.text]] + await _buff_cast(-1, sp, 0, ans)
	for k in ["act_undo", "bonus_undo"]:  # "Not used after all" takes it off again
		if net != null and str(U.dg(net.my_turn(), k).get("item", "")) == id:
			for x in ItemPlay.records(ch):
				if str(x.get("name", "")) == DUST:
					net.my_turn()[k]["drank"] = str(x.key)
			net.my_turn()[k]["drank_on"] = {"name": DUST, "devs": ans.targets.filter(func(x): return str(x.get("kind", "")) == "player").map(func(x): return str(x.get("id", "")))}
	_status_saved()
	_changed()
	_toast(DUST, lines, "", 8.0)

func _coat(a: Dictionary, crit: bool, rr: Dictionary, coat: Dictionary) -> void:
	if coat.is_empty() or not (_dmg_type(a) in ["piercing", "slashing"]):
		return
	var net = _table()
	if not _dm_hears():
		rr.lines.append(["If it hits, %s: %s%s" % [coat.p.name, coat.p.does, ". Then take it off in Status" if coat.p.once and int(coat.shots) == 0 else ""], t.accent])
		return
	_coat_wait.append({"name": str(a.name), "coat": coat, "crit": crit, "ms": Time.get_ticks_msec(), "seen": _smite_seen(net), "tg": net.my_target().duplicate()})
	_hear(net, _verdicts)

# The poisoned swing asks nothing: when it dropped its target, with the poison in the wound, the blade is clean all the same.
func _coat_off(w: Dictionary) -> void:
	if w.get("down", false) == true and w.coat.p.once and int(w.coat.shots) == 0 and int(_table().log_entry(str(w.line)).get("taken", 1)) > 0:
		ItemPlay.end(ch, str(w.coat.key))
		_status_saved()
		_changed_quiet()

func _coat_go(w: Dictionary) -> void:
	if not await _ask_turn("_coat_wait", w):
		return
	var p: Dictionary = w.coat.p
	var one: bool = p.once and int(w.coat.shots) == 0  # (a shot has its own dose)
	if one and GearUse.coat_on(ch, str(w.coat.on)).is_empty():
		_ask_done(w)
		return  # the hit before this one had it
	var got: Array = await _roll_text_real(crit_dice(str(p.dice)) if w.crit and int(p.dc) <= 0 else str(p.dice), str(p.name)) if str(p.dice) != "" else ["", 0]
	_ask_done(w)
	if got.is_empty() or not is_inside_tree() or _missed_now("_coat_wait", w):
		return
	if one:
		ItemPlay.end(ch, str(w.coat.key))
		_status_saved()
		_changed_quiet()
	var more := {"aim": w.tg, "rolls": [CombatLog.roll("damage", str(got[0]))] if str(p.dice) != "" else []}.merged(_rides(w))
	if int(p.dc) > 0:
		more.merge({"save_ab": "con", "dc": int(p.dc), "half": p.half})
	if str(p.cond) != "":
		more.merge({"cond": [str(p.cond)], "cond_note": "for 1 hour" + ("; failed by 5 or more: Unconscious too, till damage or a shake wakes it" if p.get("sleep", false) else "")})
	_toast(str(p.name), [["%s: %s" % [str(w.tg.get("name", "it")), p.does], t.accent]] + ([["Damage: %s" % got[0], dmg_col()]] if str(p.dice) != "" else []), [[str(got[1]), dmg_col()]] if str(p.dice) != "" else "")
	_send_attack(str(p.name), null, false, int(got[1]), "poison", int(p.dc) > 0, more)

# Which hit these dice ride on, by its line in the history: the DM's device takes them off with it when a Parry turns
# that hit aside (ui/hit_back.gd _riders).
static func _rides(w: Dictionary) -> Dictionary:
	var id := str(w.get("line", w.get("log", "")))
	return {"rides": id} if id != "" else {}

# The DM's device's line in the history for an attack w waits on ({name, seen, tg, sent}), {} while there's none. By its id;
# an older DM's app writes a line of its own (before 2026-12-25 for every attack, till 2026-12-26 for one with no roll to
# hit): then the first new one of that weapon's at the same creature, none that has another attack's id.
func _hit_line(net, w: Dictionary) -> Dictionary:
	if w.has("log"):  # it was sent with its line's id (_after)
		return net.log_entry(str(w.log))
	return _own_line(net, w, _line_from(str(w.name)))

func _own_line(net, w: Dictionary, from: String) -> Dictionary:
	var own: Dictionary = net.log_entry(str(w.sent)) if w.has("sent") else {}
	if not own.is_empty():
		return own
	for e in net.combat_log:
		if e is Dictionary and str(e.get("k", "")) == "hit" and str(e.get("from", "")) == from and str(e.get("by_dev", "")) == net.my_id() \
				and not (w.seen as Array).has(str(e.get("id", ""))) and not str(e.get("id", "")) in _line_gave and (not w.has("tg") or str(e.get("to_id", "")) in ["", str(w.tg.get("id", ""))]):
			return e
	return {}

# ---------- what else a hit can do (core/after_hit.gd: Stunning Strike, Open Hand) ----------
# One card for all of it (ui/after_hit.gd). At a table, aimed at someone, it waits for the DM's device to say it hit, as
# Divine Smite does, but by the id its History line is to have (r.log, as _turn_watch's): Flurry of Blows' strikes
# come close together under one name. What's picked goes on that hit's own card there. A DM's app from before
# 2026-12-25 writes a line of its own: nothing's asked. With no table: at once, "if it hits".
var _after_wait := []  # [{name, a, at (core/after_hit.gd groups), turn, ms, tg, log, said (its damage, once it's sent)}]
var _after_told := []  # what the DM's device was asked for: [{log, ms, to}], until it says what came of it
var _stunned := ""  # the turn 2024's Stunning Strike was used in (anyone's: an opportunity attack can stun too)

func _after(a: Dictionary, hit: bool, total: int, dmg: int, rr: Dictionary, crit := false) -> void:
	if not hit:
		return
	var net = _table()
	var turn := _any_turn_key(net)
	var tu: Dictionary = net.my_turn() if net != null and net.role != "" and net.is_my_turn() else {}
	var nth := int(tu.get("attacks", 0)) - int(tu.get("flurry_at", 0))  # (this swing counted already)
	var at := {"far": _thrown_far(a), "crit": crit, "bonus": _bonus_free(turn), "turns": turn != "", "stunned": turn != "" and _stunned == turn,
		"flurry": str(tu.get("bonus_by", "")).begins_with("Flurry of Blows") and nth >= 1 and nth <= int(tu.get("flurry", 0))}
	var groups := AfterHit.groups(ch, a, at)
	if groups.is_empty():
		return
	if _dm_hears():
		_after_wait.append({"name": str(a.name), "a": a.duplicate(), "at": at, "turn": turn, "ms": Time.get_ticks_msec(), "seen": [], "tg": net.my_target().duplicate(), "log": net.new_id()})
		_hear(net, _verdicts)
		return
	var picks := await _after_pick("%s: if it hits" % str(a.name), "%d to hit · %s" % [total, ("%d %s" % [dmg, _dmg_type(a)]).strip_edges()], groups, "the target")
	var r: Array = await _item_dice(picks)
	for o in _after_paid(picks, turn):
		if not ItemHit.is_ours(o):
			rr.lines.append(["%s: %s" % [str(o.t), AfterHit.sentence("the target", [o])], t.accent])
			continue
		if str(o.dice) != "":
			rr.lines.append(["%s: %s %s" % [ItemHit.title([o]), r[0], o.type], t.accent])
			_rider_add(rr, int(r[1]), str(o.type), _dmg_type(a))
		var sv := ItemHit.save(o)
		if not sv.is_empty():
			rr.lines.append(["%s: a CON save against DC %d, or %s" % [sv.name, int(sv.dc), ItemHit.or_else(o)], t.accent])
		_last_charge(str(o.id))

# The bonus action is there to take: no turns to count by, or it's mine and it isn't used.
func _bonus_free(turn: String) -> bool:
	var net = _table()
	return turn == "" or net == null or (net.is_my_turn() and net.act_block("bonus") == "")

func _after_ask(w: Dictionary) -> void:
	if not await _ask_turn("_after_wait", w):
		return
	# As it is now: the last point or this turn's Stunning Strike may have gone to the question before it.
	# (A miss turned into a 20 meanwhile: _turn_asked says crit.)
	var groups := AfterHit.groups(ch, w.a, (w.at as Dictionary).merged({"stunned": str(w.turn) != "" and _stunned == str(w.turn), "bonus": _bonus_free(str(w.turn)), "crit": w.at.get("crit", false) or w.get("crit", false)}, true))
	var picks := []
	if groups.size():
		picks = await _after_pick("%s hits" % str(w.name), str(w.get("said", "")), groups, str(w.tg.get("name", "it")), _called_off.bind(w))
		if not is_inside_tree():
			return  # asked again on the new sheet (_carry)
	if picks.size() and _fell(w):  # someone else dropped it while this was asked
		picks = []
		_toast(str(w.name), "%s is down already: nothing spent" % str(w.tg.get("name", "it")), "")
	var r: Array = await _item_dice(picks)  # before it's paid for: a phone turned while the dice are typed asks again
	if not is_inside_tree():
		return
	_ask_done(w)
	if _missed_now("_after_wait", w) or picks.is_empty() or not _still_on("_after_wait", w, str(w.name)):
		return
	picks = _after_paid(picks, str(w.turn))
	if picks.is_empty():
		return
	var ours := picks.filter(func(o): return ItemHit.is_ours(o))
	picks = picks.filter(func(o): return not ItemHit.is_ours(o))
	var stun: bool = picks.any(func(o): return str(o.p) == "Stun")
	if stun or ours.size():
		_after_spent.append({"line": str(w.log), "turn": str(w.turn), "name": str(w.name), "off": false, "ms": Time.get_ticks_msec(), "stun": stun, "items": ours, "did": int(r[1])})
		_hear(_table(), _after_back)
	if ours.size():
		_item_strike(ours, r, w)
	if picks.is_empty():
		return
	var names := " and ".join(picks.map(func(o): return str(o.t)))
	_after_told.append({"log": str(w.log), "ms": Time.get_ticks_msec(), "to": str(w.tg.get("name", "it"))})
	_hear(_table(), _after_heard)
	_send_attack(names, null, false, 0, "", false, {"aim": w.tg, "nofx": true, "after": {"on": str(w.log), "do": picks.map(func(o): return {"p": o.p, "dc": o.dc, "y24": o.y24})}})

# An item's dice among the picks, rolled: ["", 0] with none.
func _item_dice(picks: Array) -> Array:
	for o in picks:
		if ItemHit.is_ours(o) and str(o.dice) != "":
			return await _roll_text_real(str(o.dice), ItemHit.title([o]))
	return ["", 0]

# What an item's charges add to a hit (core/item_hit.gd), paid already: damage of its own on the DM's device, with its own
# Undo as Sneak Attack's has, and the save with it. r: its dice.
func _item_strike(ours: Array, r: Array, w: Dictionary) -> void:
	var net = _table()
	var name := ItemHit.title(ours)
	var typ := ""
	for o in ours:
		typ = str(o.type) if str(o.type) != "" else typ
	var saves := ours.map(func(o): return ItemHit.save(o)).filter(func(x): return not x.is_empty())
	var lines := [["%s: %s %s" % [name, r[0], typ], t.accent]] if str(r[0]) != "" else []
	lines.append_array(saves.map(func(x): return ["%s: a CON save against DC %d" % [x.name, int(x.dc)], t.accent]))
	_toast(name, lines, [[str(r[1]), dmg_col()]] if int(r[1]) > 0 else "")
	var more := {"rolls": _said_rolls(lines), "aim": w.tg, "wm": "magic", "nofx": true}.merged(_rides(w))
	if saves.size():
		more.merge({"log": net.new_id(), "after": {"on": "", "do": saves}})
		_after_told.append({"log": more.log, "ms": Time.get_ticks_msec(), "to": str(w.tg.get("name", "it"))})
		_hear(net, _after_heard)
	_send_attack(name, null, false, int(r[1]), typ, false, more)
	_last_charge(str(ours[0].id))

# ---------- a slaying arrow (core/ammo.gd SLAY) ----------
# "If a creature of the associated type takes damage from the ammunition": known once the DM's device says so. Whether it's
# one: its stat block, when this device has it, or the player says. The DM's device has the last word (r.slays: "No effect").
var _slay_wait := []  # [{name, m (core/ammo.gd magic_of), ms, seen, tg}]

func _slay(a: Dictionary, rr: Dictionary) -> void:
	var m := U.dg(a, "ammo")
	if str(m.get("slay", "")) == "":
		return
	if _dm_hears():
		var net = _table()
		_slay_wait.append({"name": str(a.name), "m": m, "ms": Time.get_ticks_msec(), "seen": _smite_seen(net), "tg": net.my_target().duplicate()})
		_hear(net, _verdicts)
		return
	if await _ask_type(str(m.name), ["yes", "no"], "", {"yes": "Yes, roll %s" % Ammo.SLAY.dice, "no": "No"}, "is it %s?" % Ammo.a_foe(str(m.slay)), "Only if it hits and does damage.") != "yes":
		return
	var r: Array = await _roll_text_real(str(Ammo.SLAY.dice), str(m.name))
	rr.lines.append(["%s: %s %s if it takes damage, half of it on a CON save against DC %d" % [str(m.name), r[0], _slay_type(), int(Ammo.SLAY.dc)], t.accent])
	rr.maybe = int(rr.maybe) + int(r[1])

func _slay_type() -> String:
	return "force" if _rules() == "2024" else "piercing"

func _slay_ask(w: Dictionary) -> void:
	if not await _ask_turn("_slay_wait", w):
		return
	var slay := str(w.m.slay)
	var to := str(w.tg.get("name", "it"))
	var st: Dictionary = load("res://core/monsters.gd").of(w.tg)
	var known: bool = slay in Ammo.FOES and str(st.get("type", "")) != ""
	if known and not load("res://core/save_edge.gd")._is(st, slay):
		_ask_done(w)
		return
	if not known:
		var got := await _ask_type(str(w.m.name), ["yes", "no"], "", {"yes": "Yes, roll %s" % Ammo.SLAY.dice, "no": "No"}, "is %s %s?" % [to, Ammo.a_foe(slay)],
			"It takes %s %s more, or half of it on a CON save against DC %d. On any other creature it's only an arrow." % [Ammo.SLAY.dice, _slay_type(), int(Ammo.SLAY.dc)])
		if not is_inside_tree():
			return  # asked again on the new sheet (_carry)
		if got != "yes":
			_ask_done(w)
			return
	var r: Array = await _roll_text_real(str(Ammo.SLAY.dice), str(w.m.name))
	if not is_inside_tree():
		return
	_ask_done(w)
	if _missed_now("_slay_wait", w):
		return
	if _fell(w):
		_toast(str(w.m.name), "%s is down already" % to, "")
		return
	var lines := [["%s: %s %s" % [str(w.m.name), r[0], _slay_type()], t.accent]]
	_toast(str(w.m.name), lines + [["%s makes a CON save against DC %d for half" % [_cap(to), int(Ammo.SLAY.dc)], t.text2]], [[str(r[1]), dmg_col()]])
	_send_attack(str(w.m.name), null, false, int(r[1]), _slay_type(), true, {"save_ab": "con", "dc": int(Ammo.SLAY.dc), "half": true, "magic": true, "aim": w.tg, "nofx": true,
		"rolls": _said_rolls(lines), "slays": slay}.merged(_rides(w)))

# ---------- an item's last charge (core/item_hit.gd last) ----------
# "If you expend the last charge, roll a d20": asked once what it did is done. Tapped away, the app rolls it: the item
# doesn't leave it out.
var _last_due := []  # the items' ids, the first one asked now

func _last_charge(id: String) -> void:
	if ItemHit.last(ch, id).is_empty() or id in _last_due:
		return
	_last_due.append(id)
	if _last_due.size() == 1:
		_last_go.call_deferred()

func _last_go() -> void:
	while _last_due.size() and is_inside_tree():
		var l := ItemHit.last(ch, str(_last_due[0]))
		if l.is_empty():  # its charge came back meanwhile (that hit was a miss)
			_last_due.pop_front()
			continue
		var how = await _card_ask(func(done: Callable): return AfterUi.last_card(t, l, RollPad.real_dice(), done), "app", func(): return ItemHit.last(ch, str(l.id)).is_empty())
		if not is_inside_tree():
			return  # asked again on the new sheet (_carry)
		if ItemHit.last(ch, str(l.id)).is_empty():
			continue
		var d := randi_range(1, 20)
		if how == "own":
			var got: Dictionary = await RollPad.ask(get_tree(), t, "%s: its last charge" % str(l.item), "1d20", 0)
			if not is_inside_tree():
				return
			if not got.has("n"):
				continue  # the pad closed: the question again
			d = int(got.n)
		else:
			_hand.add(20, d)
			_dice_rolled(d)
		_last_due.pop_front()
		_last_done(l, d)

func _last_done(l: Dictionary, d: int) -> void:
	var said := []
	var by := {}  # what that charge went on, if it was a hit's: the DM may call it a miss yet (_items_back)
	for w in _after_spent:
		for o in w.get("items", []):
			if not w.off and str(o.id) == str(l.id):
				by = o
	if d == 1 and str(l.one) != "":
		if by.size():
			ItemHit.before_last(ch, by)
		ItemHit.spent_out(ch, str(l.id), l)
		said.append([_cap(str(l.one)) + ".", t.danger])
	elif d == 20 and str(l.back) != "":
		var r := _roll_text(str(l.back))
		var was := int(U.num(U.dg(Play.item(ch, str(l.id)), "charges").get("used")))
		ItemHit.some_back(ch, str(l.id), int(r[1]))
		by["gave"] = was - int(U.num(U.dg(Play.item(ch, str(l.id)), "charges").get("used")))
		said.append(["%s charges back" % r[0], t.success])
	else:
		said.append(["Nothing happens to it.", t.text2])
	_attacks_again()
	_toast("%s: its last charge" % str(l.item), [["d20: %d" % d, t.text]] + said, [[str(d), t.danger if d == 1 else t.accent]])

# What was picked, its point or its charges spent; without what there's none left for.
func _after_paid(picks: Array, turn: String) -> Array:
	var out := picks.filter(func(o): return ItemHit.spend(ch, o) if ItemHit.is_ours(o) else (str(o.p) != "Stun" or AfterHit.spend(ch)))
	if out.any(func(o): return str(o.p) == "Stun" and not ItemHit.is_ours(o)):
		_stunned = turn
	for o in out:
		if o.get("alone", false) and turn != "":  # Thunder and Lightning at once: "as a Bonus Action"
			_table().turn_use("bonus", "Bonus: " + ItemHit.title([o]))
	if picks.size():
		_changed_quiet()
	return out

# The DM calls that hit a miss within a minute: no Stunning Strike was used, so its point comes back and this turn may
# still have one. Called a hit again, the DM's device puts it back on: spent again. An item's charges the same way; the
# damage they did has a card of its own, for the DM to undo.
var _after_spent := []  # [{line, turn, name, off, ms, stun, items: the picks (core/item_hit.gd), did: their damage}]

func _after_back() -> void:
	var net = _table()
	for w in _after_spent.duplicate():
		if net == null or net.role == "" or Time.get_ticks_msec() - int(w.ms) > 60000 or net.log_entry(str(w.line)).is_empty():
			_after_spent.erase(w)
			continue
		var off := _called_off(w)
		if off == w.off:
			continue
		w["off"] = off
		w["ms"] = Time.get_ticks_msec()
		if w.get("items", []).size():
			_items_back(w, off)
		if not w.get("stun", true):
			continue
		if off:
			AfterHit.unspend(ch)
			if _stunned == str(w.turn):
				_stunned = ""
		else:
			AfterHit.spend(ch)
			_stunned = str(w.turn)
		_changed_quiet()
		_toast("Stunning Strike", [["%s missed after all: your point is back" % str(w.name) if off else "%s hits after all: 1 point" % str(w.name), t.accent]], "")

func _items_back(w: Dictionary, off: bool) -> void:
	var net = _table()
	for o in w["items"]:
		if off:
			ItemHit.unspend(ch, o)
		else:
			ItemHit.spend(ch, o)
		if o.get("alone", false) and str(w.turn) != "" and str(w.turn) == _any_turn_key(net):
			var what := "Bonus: " + ItemHit.title([o])
			var tu: Dictionary = net.my_turn()
			if not off:
				net.turn_use("bonus", what)
			elif (tu.get("did", []) as Array).has(what):
				tu.did.erase(what)
				tu.bonus = false
				tu.erase("bonus_by")
				net.turn_changed.emit()
	_status_saved()
	var its := ItemHit.charges_said(w["items"]) if not w["items"][0].has("dawn") else "its use for today"
	var said := "%s missed after all: %s back." % [str(w.name), its] if off else "%s hits after all: %s spent." % [str(w.name), its]
	if off and w["items"].any(func(o): return o.has("broken")):
		said += " It's whole again: no last charge, no d20."
	if off and int(w.get("did", 0)) > 0 and (net == null or str(net.log_entry(str(w.line)).get("parry", "")) == ""):  # (a Parry takes it off too)
		said += " The %d it did is on a card of its own: the DM can undo it." % int(w.did)
	_toast(str(w["items"][0].item), [[said, t.accent]], "")

func _after_pick(title: String, right: String, groups: Array, to: String, off := Callable()) -> Array:
	var st: Dictionary = ch.get("state", {}) if ch.get("state") is Dictionary else {}
	var picks: Array = await _card_ask(func(done: Callable): return AfterUi.card(t, title, right, groups, to, str(st.get("handLast", "")), done), [], off)
	for o in picks:
		if str(o.p) != "Stun" and not ItemHit.is_ours(o) and ch.get("state") is Dictionary:
			ch.state["handLast"] = str(o.p)
	return picks

# A card's answer once the dice are down (build(done) makes it), or none when it's tapped away. Closed by nobody (its
# layer went): up again. off(): whether there's nothing to ask any more (the DM called it a miss): then it goes, none.
func _card_ask(build: Callable, none, off := Callable()):
	var hold: Node = HoldTurn.start(self)
	var got = await _card_asked(build, none, off)
	HoldTurn.let_go(hold)
	_tap_now()
	return got

func _card_asked(build: Callable, none, off: Callable):
	await _dice_wait()
	var got := {"v": none, "again": true}
	while got.again and is_inside_tree():
		got.again = false
		var up := {}
		up["h"] = _sheet(build.call(func(v):
			got.v = v
			if is_instance_valid(up.h):
				up.h.queue_free()))
		var h: Control = up.h
		h.tree_exiting.connect(func(): got.again = not h.is_queued_for_deletion())
		var net = _table()
		var told := func():
			if off.is_valid() and off.call():
				h.queue_free()
		if net != null:
			net.combat_changed.connect(told)
		await h.tree_exited
		if is_instance_valid(net):
			net.combat_changed.disconnect(told)
		if got.again and is_inside_tree():
			await get_tree().process_frame
	return got.v

# The DM's device has settled it: said once, here too ("Bandit Captain: Stunned until Eri's next turn starts").
func _after_heard() -> void:
	var net = _table()
	for w in _after_told.duplicate():
		var e: Dictionary = net.log_entry(str(w.log)) if net != null and net.role != "" else {}
		if str(e.get("after", "")) != "":
			_after_told.erase(w)
			_toast(str(w.to), [[str(e.after), t.accent]], "")
		elif Time.get_ticks_msec() - int(w.ms) > 60000:
			_after_told.erase(w)

# A deflected attack thrown back at to {id, name}, its point spent (ui/after_hit.gd throw_row; b: core/after_hit.gd
# throw_back). 2024: a DEX save or the damage, rolled here and settled on the DM's device. 2014: an attack roll with
# what was caught, part of the reaction taken already.
func throw_back(b: Dictionary, to: Dictionary) -> void:
	_changed_quiet()
	var net = _table()
	if net == null:
		return
	if not b.y24:
		var was := str(net.my_target().get("id", ""))
		var made := func() -> int: return int(U.num(U.dg(U.dg(ch, "state"), "railUses").get("a:Caught missile")))
		var n0: int = made.call()
		net.aim_my_token(str(to.id))
		await rail_attack(AfterHit.missile(b), "", true, "Throw back")
		net.aim_my_token(was)
		if made.call() == n0:  # tapped away from its to-hit: nothing thrown, the point kept
			AfterHit.unspend(ch)
			_changed_quiet()
		return
	var dice := "2d%d%s" % [int(b.die), U.signed(int(b.dex)) if int(b.dex) != 0 else ""]
	var r: Array = await _weaker(await _roll_text_real(dice, "Deflect Attacks, thrown back"))
	if r.is_empty():
		return
	var n := maxi(0, int(r[1]))
	_toast("Deflect Attacks", [["At %s: DEX save, DC %d, or %s %s" % [str(to.name), int(b.dc), str(r[0]), str(b.type)], t.accent]], [[str(n), dmg_col()]])
	_send_attack("Deflect Attacks", null, false, n, str(b.type), true, {"save_ab": "dex", "dc": int(b.dc), "half": false, "aim": {"id": str(to.id), "name": str(to.name)},
		"rolls": [CombatLog.roll("damage", str(r[0]))]})

# ---------- 2024's Cleave (core/mastery.gd) ----------
# "If you hit a creature with a melee attack roll using this weapon, you can make a melee attack roll with
# the weapon against a second creature within 5 feet of the first that is also within your reach. … You
# can make this extra attack only once per turn." Whether it hit is the DM's device's to say, so it
# waits for its line, as Divine Smite does; then asks who, when there's a second one there.
var _cleave_wait := []  # [{name, a, ms, seen, tg (the first one), turn}]
var _cleaved := ""  # the turn it was used in (anyone's: an opportunity attack can cleave too)

func _turn_now(net) -> String:
	return "%s:%d:%s" % [str(net.fight.get("id", "")), int(net.fight.get("round", 0)), str(net.fight.get("cur", ""))] if net != null and net.in_fight() else ""

# True Strike's hit cleaves as any does, and the second attack is the weapon's own: no spell's ability, type or dice on it.
func _plain_swing(a: Dictionary) -> Dictionary:
	var own: Array = s.attacks.filter(func(x): return str(x.get("kind", "")) == "weapon" and str(x.name) == str(a.name))
	return {} if own.is_empty() else own[0].merged({"readied": a.get("readied", false) == true})

func _cleave_watch(a: Dictionary) -> void:
	var net = _table()
	if str(a.get("mastery", "")) != "Cleave" or not a.has("cleave") or not _dm_hears() or (_cleaved != "" and _cleaved == _turn_now(net)):
		return
	_cleave_wait.append({"name": str(a.name), "a": a.duplicate(), "ms": Time.get_ticks_msec(), "seen": _smite_seen(net), "tg": net.my_target().duplicate(), "turn": _turn_now(net)})
	_hear(net, _verdicts)

# The foes within feet of from (a token; {}: my own) that a hit can go on to: alive, in my fight, seen, no wall between
# them and me. Not not_id, the one it hit. sight: one I only have to see, so through a window too.
func _foes_near(from: Dictionary, feet: int, not_id: String, sight := false) -> Array:
	var f := TargetPick.table_toks(get_tree())
	if f.mine < 0:
		return []
	var me: Dictionary = f.toks[f.mine]
	var sq := maxi(1, int(f.net.grid_feet()))
	var walls := TargetPick.walls_of(f)
	var mates: Dictionary = f.net.fight_mates(str(me.get("id", "")))
	var hid := _sightless()
	return f.toks.filter(func(x): return x is Dictionary and TargetPick._monster(x) and not hid.call(x) and str(x.get("id", "")) != not_id \
		and not (x.has("hp") and int(x.hp) <= 0) and (mates.is_empty() or mates.has(str(x.get("id", "")))) \
		and TargetPick.gap(me if from.is_empty() else from, x) * sq <= feet and not TargetPick.walled(walls, me, x, sight))

# Cleave's: beside the first one, in this weapon's reach.
func _cleave_foes(net, first: Dictionary, a: Dictionary) -> Array:
	var id := str(first.get("id", ""))
	var mine := _foes_near({}, TargetPick.attack_reach(a), id)
	return _foes_near(first, maxi(1, int(net.grid_feet())), id).filter(func(x): return x in mine)

func _cleave_ask(w: Dictionary) -> void:
	var net = _table()
	if not await _ask_turn("_cleave_wait", w):
		return
	var foes := _cleave_foes(net, w.tg, w.a)
	if foes.is_empty() or (_cleaved != "" and _cleaved == str(w.get("turn", ""))):  # (used by another swing since)
		_ask_done(w)
		return
	var words := {"no": "Nobody"}
	for x in foes:
		words[str(x.id)] = str(x.get("name", "?"))
	var got := await _ask_type("Cleave", foes.map(func(x): return str(x.id)) + ["no"], "", words, "who else?",
		"One more attack with your %s, once a turn: +%d to hit, %s damage." % [str(w.a.name), int(w.a.toHit), str(w.a.cleave).to_lower()])
	if got in ["", "no"] or not _still_on("_cleave_wait", w, "Cleave", got):
		_ask_done(w)
		return
	var was := str(net.my_target().get("id", ""))
	var x: Dictionary = w.a.duplicate()
	x["spent"] = func(): _cleaved = _turn_now(net)  # with its roll: closed before that, it's still there this turn
	x.name = str(w.a.name) + " (Cleave)"
	x.damage = str(w.a.cleave)
	for k in ["mastery", "cleave", "thrownDamage"]:
		x.erase(k)
	net.aim_my_token(got)
	await rail_attack(x, "", false, "Cleave")
	net.aim_my_token(was)
	_ask_done(w)  # (after its roll: another swing that hit looks at whether this one used it)

# The question, its dice and what it spends: {lines, add, maybe}; {} when nothing was picked. off(): the hit doesn't stand
# any more (_still_on). tg: who the swing hit, not who's aimed at since.
func _smite_roll(a: Dictionary, crit: bool, net, off := Callable(), tg := {}) -> Dictionary:
	var yr := Play.smite_rules(ch)
	var out := {"lines": [], "add": 0, "maybe": 0}
	if yr == "2024" and (Effects.no_casting(ch, "Divine Smite") != "" or ItemRules.untrained(ch, [], true) != ""):
		return {}  # a spell there: not while raging, in a beast's shape, in a Silence, or in armour without its training (as _no_casting)
	if yr == "2024" and net != null and net.in_fight():
		# A bonus action: on your own turn only (not an opportunity attack's hit).
		var why: String = net.act_block("bonus") if net.is_my_turn() else "It takes a bonus action: on your turn only."
		if why != "":
			out.lines.append(["Divine Smite: no. %s" % why, t.text2])
			return out
	# 2024's Divine Smite is a spell: one spell slot a turn (SRD 5.2, One Spell with a Spell Slot per
	# Turn; core/fight.gd spell_block). A slot spent on a spell this turn already: only the free smite
	# (Duet's SRD gaps, 2026-12-20, #24: a slotted smite and a slotted spell went in one turn).
	var slot_why := ""
	if yr == "2024" and net != null and net.in_fight() and net.is_my_turn():
		var tu: Dictionary = net.my_turn()
		slot_why = load("res://core/fight.gd").spell_block("2024", tu.get("spells", []) if tu.get("spells") is Array else [], {"lv": 1, "slot": true, "ct": "bonus"})
	var picks := []
	var words := {}
	var level_of := {}
	if Play.smite_free(ch):
		picks.append("free")
		words["free"] = "Free · %dd8" % (Play.smite_d8(ch, 1, false) * (2 if crit else 1))
		level_of["free"] = 1
	for o in Play.smite_slots(ch) if slot_why == "" else []:
		picks.append(str(o.key))
		words[str(o.key)] = "%s · %dd8" % ["Pact %d" % int(o.level) if o.pact else Play._nth_level(int(o.level)).trim_suffix("-level"), Play.smite_d8(ch, int(o.level), false) * (2 if crit else 1)]
		level_of[str(o.key)] = int(o.level)
	if picks.is_empty():
		if slot_why != "" and not Play.smite_slots(ch).is_empty():
			out.lines.append(["Divine Smite: no. %s" % slot_why, t.text2])
			return out
		return {}
	picks.append("no")
	words["no"] = "No smite"
	var st: Dictionary = ch.get("state", {}) if ch.get("state") is Dictionary else {}
	var got := await _ask_type("Divine Smite", picks, str(st.get("smiteLast", "")), words, "on this hit?",
		"Radiant damage for a spell slot%s%s. Your last pick first.%s" % [" (doubled: a critical hit)" if crit else "", ", as your bonus action" if yr == "2024" else "",
		" Melee only: not if you threw it." if yr == "2014" and str(a.get("notes", "")).contains("Thrown") else ""] + (" A spell slot is spent this turn already: the free one only." if slot_why != "" else ""))
	if got == "":
		return {}
	if ch.get("state") is Dictionary:
		ch.state["smiteLast"] = got
	if got == "no":
		_changed_quiet()
		return {}
	if off.is_valid() and off.call():
		return {}
	var ctype := _aim_type(tg).to_lower()
	var uf := ctype.contains("undead") or ctype.contains("fiend")
	var n := Play.smite_d8(ch, int(level_of.get(got, 1)), uf) * (2 if crit else 1)
	var r: Array = await _roll_text_real("%dd8" % n, "Divine Smite (%s)" % a.name)
	if r.is_empty() or (off.is_valid() and off.call()) or not Play.smite_spend(ch, got):
		return {}  # tapped away from the dice: nothing spent
	out.lines.append(["Divine Smite: %s radiant%s" % [r[0], " (+1d8: %s)" % ("an undead" if ctype.contains("undead") else "a fiend") if uf else ""], t.accent])
	out.lines.append([Play.smite_spent(ch, got, int(level_of.get(got, 1))), t.text2])
	out.add = int(r[1])
	if ctype == "":
		var x: Array = await _roll_text_real("%dd8" % (2 if crit else 1), "Divine Smite, if it's an undead or a fiend")
		if not x.is_empty():
			out.lines.append(["Divine Smite: %s more, if it's an undead or a fiend" % x[0], t.text2])
			out.maybe = int(x[1])
	if yr == "2024" and net != null and net.in_fight() and net.is_my_turn():
		net.turn_use("bonus", "Bonus: Divine Smite")
		net.spell_cast({"lv": int(level_of.get(got, 1)), "slot": got != "free", "ct": "bonus"})  # one slot a turn: a spell after it sees this one
		ClassPlay.smite_aura(ch, "Divine Smite", _fight_id())
	_changed_quiet()
	return out

# A smite cast from the spell list (D&D Beyond's Divine Smite in the bonus actions, Searing Smite…):
# its range says Self, but its damage comes through a melee hit, so whoever it goes to must be in
# your melee reach (the user, 2026-12-16: "as long as Devine smite knows that the two (one attacker,
# one defender) has to be side by side then I am ok").
static func smite_spell(sp: Dictionary) -> bool:
	var c: Dictionary = sp.get("computed", {}) if sp.get("computed") is Dictionary else {}
	return str(sp.get("name", "")).to_lower().contains("smite") and (c.get("damage") != null or sp.get("damage") != null)

# The last hit from the sheet was a critical one (a natural 20, or on one that can't move), on this turn of yours or
# within a minute and a half: a smite cast on it doubles its dice too (both years: the attack's damage dice twice).
var _hit_crit := {}  # as _last_hit, once its damage is rolled

func _hit_was_crit() -> bool:
	var lh: Dictionary = _last_hit if not _last_hit.is_empty() else _hit_crit
	return hit_goes_with(lh, str(lh.get("name", "")), Time.get_ticks_msec(), _my_turn_key()) and not lh.get("miss", false) and (lh.get("crit", false) or lh.get("auto", false))

# Your melee reach: 5 ft, 10 with a Reach weapon (a glaive, a whip).
func _melee_reach() -> int:
	var ft := 5
	for a in s.get("attacks", []):
		if a is Dictionary and str(a.get("kind", "")) == "weapon" and a.get("ranged", false) != true:
			ft = maxi(ft, TargetPick.arm(a))
	return ft

# How far your weapons reach, a bow's long range too: 2014's Branding Smite goes with any weapon attack.
func _weapon_reach(ranged := true) -> int:
	var far := 5
	for a in s.get("attacks", []):
		if a is Dictionary and str(a.get("kind", "")) == "weapon" and (ranged or a.get("ranged", false) != true):
			far = maxi(far, TargetPick.attack_reach_max(a))
	return far

# The aimed-at creature's type from its stat block ("" with nobody aimed at, or unknown). at: the one a hit waited on.
func _aim_type(at := {}) -> String:
	var net = _table()
	var aim: Dictionary = at if not at.is_empty() else (net.my_target() if net != null and net.role != "" else {})
	return str(load("res://core/monsters.gd").of(aim).get("type", "")) if not aim.is_empty() else ""

# A weapon's more to hit on this creature type (the Mace of Smiting on a construct: core/item_rules.gd HIT_VS).
func _hit_vs(a: Dictionary) -> int:
	return ItemRules.hit_vs(str(a.get("name", "")), _aim_type()) if str(a.get("kind", "")) == "weapon" else 0

# The lines a weapon roll shows for its riders, and the number on the right.
func _rider_lines(rr: Dictionary, dmg: int) -> Array:
	var lines: Array = rr.lines.duplicate()
	if int(rr.more) > 0:
		lines.append(["%d with it, if it's your marked target" % (dmg + int(rr.add) + int(rr.more)), t.text2])
	return lines

func _rider_right(rr: Dictionary) -> Array:
	var n := int(rr.add) + int(rr.more)
	return [[" +%d" % n, t.accent]] if n > 0 else []

# A Versatile weapon held in two hands, thrown (far: the target out of reach): in one hand, its own
# die and no Great Weapon Fighting (core/engine.gd thrownDamage); 2014's Rage is off a thrown one
# too. Else the attack as it is.
static func throw_line(a: Dictionary, far: bool) -> Dictionary:
	if not a.has("thrownDamage") or not far:
		return a
	var b := a.duplicate()
	b["damage"] = a.thrownDamage
	b.erase("gwf")
	return b

func _damage_roll(a: Dictionary, crit: bool) -> Array:
	_emp_atk = {"cost": 0, "lines": []}
	if a.has("thrownDamage"):
		a = throw_line(a, _thrown_far(a))
	var m := RegEx.create_from_string("(\\d+)d(\\d+)\\s*([+-]\\s*\\d+)?").search(str(a.damage))
	var typ := str(a.damage).get_slice(" ", 1).to_lower() if str(a.damage).contains(" ") else ""
	if m == null:
		# A flat number (a Blowgun's 1 + DEX, an unarmed strike's): summed ("1+2".to_int() is 12).
		var f := RegEx.create_from_string("^\\s*(\\d+)\\s*([+-]\\s*\\d+)?").search(str(a.damage))
		if f != null:
			var n := maxi(0, int(f.get_string(1)) + (int(f.get_string(2).replace(" ", "")) if f.get_string(2) != "" else 0))
			return await _weaker(["%s%s" % [str(a.damage).strip_edges(), (" = %d" % n) if f.get_string(2) != "" else ""], n])
		# No dice at all (a Net; a weapon typed in without them): said, not a 0 that reads like a roll
		# (the game, 2026-12-11: Ann saw a 0).
		if str(a.get("kind", "")) == "weapon":
			return ["no damage dice on the sheet for %s" % a.name, 0, true]
		return [str(a.damage), 0]
	var die := int(m.get_string(2))
	# 2014's Brutal Critical and Savage Attacks: more of the weapon's dice on a critical hit in melee
	# (core/play.gd crit_more).
	var more: Dictionary = Play.crit_more(ch, a, not _thrown_far(a)) if crit else {"n": 0, "why": ""}
	var n := int(m.get_string(1)) * (2 if crit else 1) + int(more.n)
	var crit_said := "" if not crit else ("  critical!" + ((" (+%dd%d %s)" % [int(more.n), die, more.why]) if int(more.n) > 0 else ""))
	var bonus := int(m.get_string(3).replace(" ", "")) if m.get_string(3) != "" else 0
	# Great Weapon Fighting with real dice: the pad says how to count them (Duet's night list,
	# 2026-12-20: only the app's own dice had it). The pad takes the dice's total, not each die.
	var gw := str(a.get("gwf", ""))
	var gnote := "" if gw == "" else ("Great Weapon Fighting: count any 1 or 2 as a 3." if gw == "2024" else "Great Weapon Fighting: roll any 1 or 2 again (once) and count the new roll.")
	var by_app: bool = not await _dmg_box("%s damage" % a.name, "%dd%d" % [n, die], bonus, ("A critical hit: the dice twice" + (", +%d %s" % [int(more.n), more.why] if int(more.n) > 0 else "")) if crit else "")
	var savage: bool = Gifts.savage(ch, a) and _savage_free()
	if savage:
		gnote = (gnote + " " if gnote != "" else "") + "Savage Attacker: roll the dice twice and enter the better total (once a turn)."
	var real: Array = [] if by_app else await _real_dice("%dd%d" % [n, die], bonus, "%s damage%s" % [a.name, "" if not crit else (" (critical: dice twice%s)" % ((", +%d %s" % [int(more.n), more.why]) if int(more.n) > 0 else ""))], gnote)
	var own := n if str(a.get("kind", "")) == "weapon" else 0
	if savage:
		_savage_note(str(a.name))
	if real.size():
		_feat_typed(n, die, int(real[1]) - bonus, own)
		return await _weaker(await _burst(str(a.name), await _emp_attack(a, ["%s%s%s" % [real[0], " " + typ if typ != "" else "", crit_said], real[1]])))
	_feat_start(own)
	var sets := []  # [[the dice as they count], [as they're said], their sum]; two with Savage Attacker
	for k in 2 if savage else 1:
		var one := [[], [], 0]
		for i in n:
			var g: Array = Play.gwf_die(randi_range(1, die), die, str(a.get("gwf", "")))  # Great Weapon Fighting (core/engine.gd)
			one[0].append(int(g[0]))
			one[1].append(str(g[1]))
			one[2] += int(g[0])
		sets.append(one)
	sets.sort_custom(func(x, y): return x[2] > y[2])
	var sum: int = bonus + int(sets[0][2])
	for x in sets[0][0]:
		_hand.add(die, x)
	_dice_rolled(sum)
	_dmg_was(str(a.name), die, sets[0][0], sum, str(a.get("gwf", "")))
	var txt := "%dd%d (%s)" % [n, die, ", ".join(sets[0][1])]
	if bonus != 0:
		txt += " %s %d" % ["+" if bonus > 0 else "−", absi(bonus)]
	if savage:
		crit_said += " (Savage Attacker: kept over %s)" % ", ".join(sets[1][1])
	return await _weaker(await _burst(str(a.name), await _emp_attack(a, ["%s = %d%s%s" % [txt, sum, " " + typ if typ != "" else "", crit_said], sum])))

# Empowered Spell on a cantrip's damage from the Attacks list, asked as its cast asks it (Duet's list, 2026-12-30, #9).
# _emp_atk: what the last damage roll's took and said, for the message and for a miss (_emp_watch).
var _emp_atk := {"cost": 0, "lines": []}

func _emp_attack(a: Dictionary, r: Array) -> Array:
	if str(a.get("kind", "")) != "spell":
		return r
	_emp_atk = await _empower({"name": str(a.name)}, _dmg_type(a), [r])
	return _emp_atk.rolls[0]

# What takes a die off each of your damage rolls (core/lasting.gd: 2024's Weakening Breath, Ray of Enfeeblement), and
# half of a Strength weapon's (2014's ray). r: the damage as rolled, [words, total].
# ours: rolled by the app, as Magic Missile's darts and Scorching Ray's rays are.
func _weaker(r: Array, ours := false) -> Array:
	for d in Lasting.dice(Play.conditions(ch)):
		var off: Array = _roll_text(d) if ours else await _roll_text_real(d, "Weakened: off your damage")
		r[1] = maxi(0, int(r[1]) - int(off[1]))
		r[0] = "%s, less %s (Weakened): %d" % [r[0], off[0], r[1]]
	return r

func _feeble(a: Dictionary, dm: Array, rr: Dictionary) -> void:
	# (An Unarmed Strike is one of 2014's melee weapon attacks.)
	if str(a.get("ab", "")) != "str" or not str(a.get("kind", "")) in ["weapon", "unarmed"] or not Play.has_condition(ch, Lasting.FEEBLE):
		return
	var add := int(rr.add)
	var parts: Array = rr.parts if rr.get("parts") is Array else []
	var own := add - Play.parts_sum(parts)
	for p in parts:
		p.n = int(p.n) / 2
	dm[1] = (int(dm[1]) + own) / 2  # (each type halved on its own)
	rr.add = Play.parts_sum(parts)
	dm[0] = "%s: half, %d (Enfeebled)" % [dm[0] + (" + %d" % own if own > 0 else ""), dm[1]]

# 2024's Sorcerous Burst: "if you roll an 8 on a d8 for this spell, you can roll another d8, and add it", at most the
# casting modifier of them. r: its damage as rolled, [words, total]; any other spell's comes back as it is. With their
# own dice the pad knows only the total: asked for each 8 there may be in it.
func _burst(name: String, r: Array) -> Array:
	var i := _spell_at(name) if name == "Sorcerous Burst" else -1
	var m := RegEx.create_from_string("(\\d+)d8 \\((yours: )?([\\d, ]+)\\)").search(str(r[0]))
	if i < 0 or m == null:
		return r
	var most := int(U.dg(s.abilities, str(s.spells[i].computed.get("ability", ""))).get("mod", 0))
	var real := m.get_string(2) != ""
	var eights := (int(m.get_string(3)) - int(m.get_string(1))) / 7 if real else Array(m.get_string(3).split(", ")).count("8")
	var more := []
	while eights > 0 and more.size() < most:
		var x := randi_range(1, 8)
		if real:
			var got: Array = await _real_dice("1d8", 0, name + ": one more d8", "Only for an 8 you rolled, %d more at most. No 8? Close this." % (most - more.size()))
			if got.is_empty():
				break
			x = int(got[1])
		else:
			_hand.add(8, x)
		more.append(x)
		eights += 0 if x == 8 else -1
	if more.is_empty():
		return r
	var sum: int = int(r[1]) + more.reduce(func(a, b): return a + b, 0)
	if not real:
		_dice_rolled(sum)
	return ["%s, and for an 8 %dd8 more (%s) = %d" % [r[0], more.size(), ", ".join(more.map(func(x): return str(x))), sum], sum]

# ---------- the 3D dice (ui/dice_hand.gd) ----------
# Every roll the app makes here puts its dice in _hand; those of one breath (the to-hit and its
# damage) fly together, thrown by the first thing that says how it went or at the end of the frame.
# The message, and what goes to the DM and in History, wait till they lie still. The sheet itself
# (the slot, the action) is marked at once, so a second tap finds it spent.
var _hand := DiceHand.new()
var _dice_said := {}  # {n, what}: the throw in words, for the others' screens ("Eri rolled 17 to hit the Thug")

func _said_for(kind: String, title: String, total: int) -> Dictionary:
	if kind == "attack":
		var net = _table()
		var to := str(net.my_target().get("name", "")) if net != null and net.role != "" else ""
		return {"n": total, "what": " to hit" + (" " + to if to != "" else "")}
	return {"n": total, "what": ": " + ("initiative" if kind == "init" else title)}

# Damage or healing dice, rolled: their total, unless a to-hit goes with them.
func _dice_rolled(sum: int) -> void:
	if _dice_said.is_empty() or not _hand.due.any(func(x): return x.kind == "d20"):
		_dice_said = {"n": sum, "what": _throw_word}
	_dice_go.call_deferred()

var _throw_word := ""  # what the dice of the last box are, for the others' screens: " damage", " healing" ("Eri rolled 6 damage")

# An attack's damage is all rolled (its Sneak Attack and the rest with it): the throw says the whole of it.
func _dmg_thrown(dm: Array, add: int) -> void:
	if dm.size() < 3 and _hand.due.size() and not _hand.due.any(func(x): return x.kind == "d20"):
		_dice_said = {"n": int(dm[1]) + add, "what": " damage"}

# A hit's damage dice, for the skins they may earn (core/dice_feats.gd): from here on in _hand, own of
# them the weapon's (0: a spell's), up to the next hit's or the throw.
var _feat_from := -1
var _feat_own := 0

func _feat_start(own: int) -> void:
	_feat_end()
	_feat_from = _hand.due.size()
	_feat_own = own

func _feat_end() -> void:
	if _feat_from < 0:
		return
	var dice: Array = _hand.due.slice(_feat_from).filter(func(x): return x.kind != "d20").map(func(x): return [int(str(x.kind).substr(1)), int(x.n)])
	_feat_from = -1
	DiceMoment.damage(get_tree() if is_inside_tree() else null, ch, _hand, dice, _feat_own)

# Real dice typed: only their total is known, so all at the top or none (one die: what it showed).
func _feat_typed(n: int, die: int, sum: int, own: int) -> void:
	DiceMoment.damage(get_tree() if is_inside_tree() else null, ch, null, range(n).map(func(_i): return [die, die if sum >= n * die else (sum if n == 1 else 0)]), own)

func _dice_go() -> void:
	_feat_end()
	if _hand.due.is_empty():
		return
	var said := _dice_said
	_dice_said = {}
	_throw_word = ""
	if not is_inside_tree() or not DiceHand.on():
		_hand.due.clear()
		return
	_hand.fly(get_tree(), ch, said)

# Dice rolled somewhere else (the HP pad, a level up, the agent) fly over this sheet now: rolled is
# core/play.gd take_dice's, d20 its roll_d20's.
func _show_dice(rolled: Array, d20: Dictionary, said: Dictionary) -> void:
	_hand.add_all(rolled)
	if not d20.is_empty():
		_hand.add_d20(d20)
	_dice_said = said
	_dice_go()

func _dice_wait() -> void:
	_dice_go()
	await _hand.wait()

var _toast_node: Control
var toast_host: Control  # the table puts roll messages over the map when the sheet is folded

# Roll colours, the theme's own: the to-hit and its roll in one, damage and its roll in
# another, so the two numbers are never mixed up (the user, 2026-12-05).
func hit_col() -> Color:
	return t.accent
func dmg_col() -> Color:
	return t.danger
func heal_col() -> Color:
	return t.success

# A roll message: up for `seconds` (4 for one roll; item uses add 1 per extra dart or charge,
# the user's rule), then it fades. detail: a String, or lines [[text, Color], ...]; total: a
# value, or parts [[text, Color], ...] shown side by side.
# With 3D dice it comes as they land (ui/dice_hand.gd).
func _toast(title: String, detail, total, seconds := 4.0) -> void:
	_box_was = {}
	_dice_go()
	_hand.then(_toast_now.bind(title, detail, total, seconds))

func _toast_layer() -> Control:
	return toast_host if is_instance_valid(toast_host) and toast_host.is_visible_in_tree() else pop_layer()

# How far above its layer's bottom a message goes: over the turn strip in a fight (ui/turn_ui.gd), not under it (the
# user, 2026-12-07).
func _toast_lift(host: Control) -> int:
	var lift := (24 if host != overlay else 72) * K.S
	for tu in get_tree().get_nodes_in_group("cc_turn_ui"):
		var top: float = tu.covered_top(host.get_global_rect())
		var bottom: float = host.get_global_rect().end.y
		if top < bottom:
			lift = maxf(lift, bottom - top + 8 * K.S)
	return int(lift)

# btns: [[words, colour, what it does], ...] and foot, a small line under them: one that asks, up till it's tapped (the
# message itself: as the last button) or another message comes.
func _toast_now(title: String, detail, total, seconds := 4.0, undo := Callable(), btns := [], foot := "") -> void:
	if is_instance_valid(_toast_node):
		_toast_node.queue_free()
	var words := K.VB(2, [K.L(title, t.fb, 13, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"clip": true})])
	if detail is Array:
		for ln in detail:
			words.add_child(K.L(str(ln[0]), t.fn, 15, ln[1], HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	else:
		words.add_child(K.L(str(detail), t.fn, 15, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if undo.is_valid():
		var ub := _small_btn("Undo", func():
			if is_instance_valid(_toast_node):
				_toast_node.queue_free()
			undo.call())
		ub.name = "ToastUndo"
		ub.mouse_filter = Control.MOUSE_FILTER_STOP
		words.add_child(K.HB(8, [ub, K.expand(K.center_v(K.L("not hiding", t.fb, 12, t.text2)))]))
	if btns.size():
		var row := K.HB(10)
		for b in btns:
			var bt := _button(str(b[0]), t.roll_btn, b[1], func():
				if is_instance_valid(_toast_node):
					_toast_node.queue_free()
				b[2].call())
			bt.name = "Toast" + str(b[0]).to_pascal_case()
			bt.mouse_filter = Control.MOUSE_FILTER_STOP
			row.add_child(bt)
		words.add_child(K.gap(4))
		words.add_child(row)
		if foot != "":
			words.add_child(K.L(foot, t.fb, 13, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	var big := K.HB(0)
	if total is Array:
		for part in total:
			big.add_child(K.L(str(part[0]), t.fn, 34, part[1]))
	else:
		big.add_child(K.L(str(total), t.fn, 34, t.accent))
	var v := K.HB(14, [words, K.center_v(big)])
	var card := K.P(t.sheet, v, [16, 10, 16, 10])
	var host := _toast_layer()
	var w: float = host.size.x if host != overlay else size.x
	var holder := MarginContainer.new()
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	holder.add_theme_constant_override("margin_left", maxi(int(14 * K.S), K.sheet_side(w, 520)))
	holder.add_theme_constant_override("margin_right", maxi(int(14 * K.S), K.sheet_side(w, 520)))
	holder.add_theme_constant_override("margin_bottom", _toast_lift(host))
	holder.grow_vertical = Control.GROW_DIRECTION_BEGIN
	holder.add_child(card)
	host.add_child(holder)
	_toast_node = holder
	if btns.size():
		holder.set_meta("asks", true)
		tree_exiting.connect(holder.queue_free)  # (never left on a map screen without its sheet)
		K.on_tap(card, func():
			holder.queue_free()
			btns[-1][2].call())
		return
	K.on_tap(card, holder.queue_free)
	var tw := holder.create_tween()
	tw.tween_interval(seconds)
	tw.tween_property(holder, "modulate:a", 0.0, 0.4)
	tw.tween_callback(holder.queue_free)

# ---------- bottom sheets: breakdown, rest, menu ----------

# A sheet that slides up from the bottom; tap outside to close.
var _lift_raise := 0.0  # px: the one-line chat sits above the tab row
var _lift: MarginContainer  # the open pop-up's holder, lifted above the on-screen keyboard

# Keep the open pop-up above the on-screen keyboard (phones); as in roster.gd.
var _kb_was := -1.0
var _kb_fake := -1.0  # tests: a pretend keyboard height
func _process(_d: float) -> void:
	if not _steed_new.is_empty():
		_steed_ask()
	_steed_seat()
	if not is_instance_valid(_lift):
		return
	var kb := _kb_h()
	if kb != _kb_was:
		_kb_was = kb
		if is_instance_valid(_chat):
			_chat.fit()  # the chat shrinks so its box stays above the keyboard
	var want := int(maxf(8 * K.S + _lift_raise + float(_lift.get_meta("over_strip", 0.0)), kb + 8 * K.S))
	if _lift.get_theme_constant("margin_bottom") != want:
		_lift.add_theme_constant_override("margin_bottom", want)

# The on-screen keyboard's height in this view's pixels (0 when it's down).
func _kb_h() -> float:
	if _kb_fake >= 0.0:
		return _kb_fake
	return K.keyboard(self)

# Where a question or a roll message goes: this sheet's own layer, or over the upright Map screen
# while it covers the sheet (ui/table_map.gd pops; the user, 2026-12-13, Jenna's Shield of Faith
# from the Bonus action on the map: "the modal needs to be topmost of the upright mode phone map").
func pop_layer() -> Control:
	if not area:
		var m = load("res://ui/table_map.gd").open_by(self)
		if m != null and m.is_inside_tree():
			return m.pops()
	return overlay

# The turn's bar came, grew or went with a card open here: the card keeps clear of it (ui/turn_ui.gd _foot_said).
func relift() -> void:
	if is_instance_valid(_lift) and _lift.has_meta("relift"):
		(_lift.get_meta("relift") as Callable).call()
	# A message too: a cast's went up before the strip grew its concentration line, which then lay over it (walkthrough, 2027-01-02).
	if is_instance_valid(_toast_node) and not _toast_node.is_queued_for_deletion() and _toast_node.get_parent() is Control:
		_toast_node.add_theme_constant_override("margin_bottom", _toast_lift(_toast_node.get_parent()))

func _sheet(content: Control) -> Control:
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.03, 0.05, 0.55)
	K.full(dim)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	dim.add_to_group("cc_popup")  # the intro tour (ui/tour.gd) waits while one is open
	var layer := pop_layer()
	# The sheet tucked away (a phone on its side, the tablet folded to its rail): it comes out with
	# its question, as the rail's own does (show_from_rail): Chromatic Orb's type, the steed, a
	# concentration check from the strip waited out of sight (Antigravity's review, 2026-12-13).
	if layer == overlay and is_inside_tree() and not is_visible_in_tree() and reveal.is_valid():
		reveal.call()
	layer.add_child(dim)
	var card := K.P(t.sheet, content, [20, 16, 20, 22])
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	var holder := MarginContainer.new()
	holder.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	holder.grow_vertical = Control.GROW_DIRECTION_BEGIN
	holder.add_theme_constant_override("margin_left", K.sheet_side(size.x))
	holder.add_theme_constant_override("margin_right", K.sheet_side(size.x))
	holder.add_theme_constant_override("margin_bottom", int(8 * K.S))
	holder.add_child(card)
	dim.add_child(holder)
	# Above the turn strip when it's over this screen (the tablet, 2026-12-07: "Cast it with a
	# higher slot?" opened with its buttons under the strip).
	var over_strip := func():
		if is_instance_valid(holder) and is_inside_tree() and is_instance_valid(layer):
			var area := layer.get_global_rect()
			var top := INF
			for tu in get_tree().get_nodes_in_group("cc_turn_ui"):
				top = minf(top, tu.covered_top(area))
			holder.set_meta("over_strip", maxf(0.0, area.end.y - top) if top < INF else 0.0)  # _process keeps it (with the keyboard's lift)
	holder.set_meta("relift", over_strip)
	over_strip.call_deferred()
	# A sheet over another (the journal menu over Ask) gives the lift back when it closes, so the
	# one under it still rises over the keyboard and folds to one line after a Yes.
	# The one under by its id, not the node: a sheet opened as another closes (the menu's Portrait,
	# Text size) finds the closing one still there, freed by the time this one closes, and a freed
	# node in a lambda logs "Lambda capture … was freed".
	var under_id := _lift.get_instance_id() if is_instance_valid(_lift) else 0
	_lift = holder
	dim.tree_exiting.connect(func():
		if _lift == holder:
			var under = instance_from_id(under_id) if under_id else null
			_lift = under if is_instance_valid(under) else null)
	K.on_tap(dim, dim.queue_free)
	dim.modulate.a = 0.0
	var tw := dim.create_tween()
	tw.tween_property(dim, "modulate:a", 1.0, 0.15)
	return dim

# `more`: [[words, fn]], buttons under the parts; a tap closes the breakdown first.
# A skill's number, what's in it, and the skill with another ability ("Strength (Intimidation)", SRD 5.1 page 78; 5.2 page 9).
func _skill_card(sk: Dictionary) -> void:
	var up := {}
	var tail := K.VB(6, [K.L("WITH ANOTHER ABILITY, IF THE DM SAYS SO", t.fb, 11, t.text2), _ability_chips(func(a): return {"ability": a, "skill": str(sk.id), "other": true}, func(a: String, pb: Dictionary):
		up.h.queue_free()
		_roll_check("%s (%s) check" % [str(sk.name), Rules.SHORT[a]], int(pb.bonus), "check", a, pb.more), str(sk.ability))])
	up["h"] = _breakdown(str(sk.name), U.signed(sk.total), sk.parts, [], tail)

# A chip for each ability but one, with what this check comes to: "STR +5". c: the ability → the check (core/checks.gd
# player_bonus). A tap: fn(the ability, player_bonus's answer).
func _ability_chips(c: Callable, fn: Callable, but := "") -> Control:
	var out := []
	for a in Rules.ABILS.filter(func(x): return x != but):
		var pb := Checks.player_bonus(ch, c.call(a))
		var chip := _toggle("%s %s" % [Rules.SHORT[a], U.signed(int(pb.bonus))], false, t.accent, fn.bind(a, pb))
		chip.name = "With_" + a
		out.append(chip)
	return _chip_flow(out)

# A tool they know, from Training (the Skills tab): what 2024 says it does, each with its DC, and any other check with it.
# both: a skill they know fits that check too, which is 2024's advantage (SRD 5.2 page 93).
func _tool_card(name: String, both := false) -> void:
	var y24 := _rules() == "2024"
	var use: Dictionary = ToolUse.of(name) if y24 else {}
	var up := {}
	var of := func(a): return {"ability": a, "tool": name}
	var roll := func(a: String, pb: Dictionary, what := "", dc := 0):
		var more: Dictionary = (pb.more as Dictionary).duplicate()
		if both:
			more["adv"] = (more.adv as Array) + [Play.SKILL_TOO]
		if dc > 0:
			more["dc"] = dc
			var net = _table()
			if net != null and net.in_fight() and net.is_my_turn():
				if net.act_block("action") != "":
					_toast(name, str(net.act_block("action")), "")
					return
				more["act"] = ["Utilize", ""]
		up.h.queue_free()
		_roll_check("%s: %s" % [name, what.substr(0, 1).to_lower() + what.substr(1)] if what != "" else "%s (%s) check" % [name, Rules.SHORT[a]], int(pb.bonus), "check", a, more)
	var v := K.VB(8)
	v.name = "ToolCard"
	v.add_child(K.L(name, t.fh, 20, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	v.add_child(K.line(Color(t.accent, 0.35)))
	if use.size():
		var pb := Checks.player_bonus(ch, of.call(use.ab))
		v.add_child(K.L("UTILIZE: AN ACTION IN A FIGHT", t.fb, 11, t.text2))
		for d in use.does:
			var row := K.P(t.chip, K.HB(10, [K.expand(K.VB(0, [K.L(str(d[0]), t.fb, 16, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}), K.L("%s · DC %d" % [Rules.SHORT[use.ab], int(d[1])], t.fb, 12, t.text2)])),
				K.center_v(K.icon("d20", t.accent, 14)), K.center_v(K.L(U.signed(int(pb.bonus)), t.fn, 18, t.accent))]), [12, 8, 12, 8])
			K.on_tap(row, roll.bind(str(use.ab), pb, str(d[0]), int(d[1])))
			v.add_child(row)
	v.add_child(K.L("ANOTHER CHECK WITH IT" if use.size() else "A CHECK WITH IT: THE DM SAYS WHICH ABILITY", t.fb, 11, t.text2))
	v.add_child(_ability_chips(of, roll))
	if y24:
		v.add_child(_chip_flow([_toggle("A skill I know fits too: advantage", both, t.success, func():
			up.h.queue_free()
			_tool_card(name, not both))]))
	if str(use.get("makes", "")) != "":
		v.add_child(K.L("Makes: " + str(use.makes), t.fb, 13, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	up["h"] = _sheet(v)

func _breakdown(title: String, total: String, parts: Array, more := [], tail: Control = null) -> Control:
	var v := K.VB(8)
	v.add_child(K.HB(8, [K.expand(K.L(title, t.fh, 20, t.text)), K.L(total, t.fn, 30, t.accent)]))
	v.add_child(K.line(Color(t.accent, 0.35)))
	for p in parts:
		var val = p.get("value")
		var txt: String = str(val) if (val is String or p.get("plain", false)) else U.signed(val)
		if (val is float or val is int) and p.get("plain", false):
			txt = U.ns(val)
		v.add_child(K.HB(8, [K.expand(K.L(str(p.get("label", "")), t.fb, 15, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})), K.L(txt, t.fn, 16, t.text)]))
	if parts.is_empty():
		v.add_child(K.L("No parts recorded for this number.", t.fb, 14, t.text2))
	var holder := _sheet(v)
	for m in more:
		var fn: Callable = m[1]
		v.add_child(K.gap(2))
		v.add_child(_button(str(m[0]), t.chip, t.accent, func():
			holder.queue_free()
			fn.call()))
	if tail != null:
		v.add_child(tail)
	return holder

func _ability_breakdown(a: String) -> void:
	var ab: Dictionary = s.abilities[a]
	var sv: Dictionary = s.saves[a]
	var v := K.VB(8)
	v.add_child(K.HB(8, [K.expand(K.L(str(Rules.FULL[a]).capitalize(), t.fh, 20, t.text)), K.L("%d (%s)" % [ab.score, U.signed(ab.mod)], t.fn, 26, t.accent)]))
	v.add_child(K.line(Color(t.accent, 0.35)))
	for p in ab.parts:
		var val = p.get("value")
		v.add_child(K.HB(8, [K.expand(K.L(str(p.label), t.fb, 15, t.text2)), K.L(U.ns(val) if p.get("plain", false) else str(val), t.fn, 16, t.text)]))
	v.add_child(K.gap(4))
	v.add_child(K.HB(8, [K.expand(K.L("Saving throw" + (" (proficient)" if sv.get("prof", false) else ""), t.fh, 17, t.text)), K.L(U.signed(sv.total), t.fn, 20, t.accent)]))
	for p in sv.parts:
		v.add_child(K.HB(8, [K.expand(K.L(str(p.label), t.fb, 15, t.text2)), K.L(U.signed(p.value), t.fn, 16, t.text)]))
	_sheet(v)

func _button(text: String, style: Dictionary, col: Color, fn: Callable) -> Control:
	var b := K.P(style, K.L(text, t.fb, 17, col, HORIZONTAL_ALIGNMENT_CENTER), [0, 12, 0, 12])
	K.on_tap(b, fn)
	return K.expand(b)

func _rest_menu() -> void:
	if _no_rest():
		return
	var v := K.VB(10)
	var holder: Control
	v.add_child(K.L("Take a rest", t.fh, 20, t.text))
	v.add_child(K.L("Short rest: %s come back.\nLong rest: all hit points, slots and uses, and %s your hit dice." % [_short_back().to_lower(), "all" if _rules() == "2024" else "half"], t.fb, 13, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	var no_long: String = Play.rest_blocked(ch, true)
	var no_short: String = Play.rest_blocked(ch, false)
	if no_long != "":
		v.add_child(K.L(no_long if no_short in ["", no_long] else "At 0 hit points there's no rest: you need at least 1 hit point to start one. Be stabilized and healed first (a stable character gets 1 HP back after 1d4 hours: the DM can give it).", t.fb, 13, t.danger, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	elif _rest_soon() >= 0:
		v.add_child(K.L(_soon_text(), t.fb, 13, t.danger, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	var row := K.HB(10)
	v.add_child(row)
	holder = _sheet(v)
	var short_b := _button("Short rest", t.roll_btn, t.text, func():
		if Play.rest_blocked(ch, false) == "":
			holder.queue_free()
		_short_rest_menu())
	short_b.name = "ShortRestGo"
	if no_short != "":
		short_b.modulate.a = 0.45  # a tap says why
	row.add_child(short_b)
	var long_b := _button("Long rest" if _rest_soon() < 0 else "Rest anyway", t.roll_btn, t.text, _do_rest.bind(true, holder, true))
	long_b.name = "LongRest"
	if no_long != "":
		long_b.modulate.a = 0.45  # a tap says why (_do_rest)
	row.add_child(long_b)

# A short rest with Hit Dice (the user's pick A, 2026-12-09: mockups/shots/app/batch-turns-options.png):
# pick how many, roll them (the app's dice or your own), as often as you like; Rest spends them,
# adds up the hit points and then does the short rest (pact slots, short-rest uses).
func _short_rest_menu(title := "") -> void:
	if _no_rest():  # its menu opened before the fight began (Antigravity's review, 2026-12-13)
		return
	if _rest_stopped(false):
		return
	var v := K.VB(10)
	var st := {"n": 0, "die": 0, "rolls": [], "hp": 0}  # rolls: [{die, n, text, hp}]
	if title != "":
		st["title"] = title
	var holder := _sheet(v)
	holder.name = "ShortRest"
	var dice := Play.hit_dice(ch)
	if dice.size():
		st.die = int(dice[0].die)
		for d in dice:
			if int(d.left) > 0:
				st.die = int(d.die)
				break
	var hp: Dictionary = s.hitPoints
	if int(hp.current) < int(hp.max):
		st.n = 1 if _hd_left(st) > 0 else 0
	_hd_fill(v, st, holder)

# 2024's Prayer of Healing on you: the Hit Dice of a short rest, now (its uses are back already: core/play.gd
# prayed). Nothing to ask at full hit points or with none left.
func hit_dice_now(what: String) -> void:
	if int(s.hitPoints.current) < int(s.hitPoints.max) and Play.hit_dice(ch).any(func(d): return int(d.left) > 0):
		_short_rest_menu(what)

func _hd_left(st: Dictionary) -> int:
	for d in Play.hit_dice(ch):
		if int(d.die) == int(st.die):
			var pending := 0
			for r in st.rolls:
				if int(r.die) == int(st.die):
					pending += int(r.n)
			return int(d.left) - pending
	return 0

func _hd_fill(v: VBoxContainer, st: Dictionary, holder: Control) -> void:
	for c in v.get_children():
		c.name = "Gone%d" % c.get_instance_id()
		c.queue_free()
	var con: int = int(s.abilities.get("con", {}).get("mod", 0))
	var hp: Dictionary = s.hitPoints
	v.add_child(K.L(str(st.get("title", "Short rest")), t.fh, 20, t.accent))
	var hd_txt := Play.hit_dice_text(ch)
	v.add_child(K.L("HP %d / %d · Hit Dice %s · CON %s" % [int(hp.current), int(hp.max), hd_txt if hd_txt != "" else "none", U.signed(con)], t.fb, 13, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	var again := _hd_fill.bind(v, st, holder)
	var sizes := Play.hit_dice(ch)
	if sizes.size() > 1:
		var chips := []
		for d in sizes:
			var die := int(d.die)
			chips.append(_toggle("d%d" % die, die == int(st.die), t.accent, func():
				st.die = die
				st.n = mini(int(st.n), _hd_left(st))
				again.call(), ""))
		v.add_child(_chip_flow(chips))
	var left := _hd_left(st)
	v.add_child(K.L("SPEND HIT DICE" + ("  ·  %d d%d left" % [left, int(st.die)] if int(st.die) > 0 else ""), t.fb, 11, t.text2))
	var num := K.L(str(int(st.n)), t.fn, 26, t.text, HORIZONTAL_ALIGNMENT_CENTER)
	num.custom_minimum_size.x = 40 * K.S
	var minus := _button("−", t.roll_btn, t.text, func():
		st.n = maxi(0, int(st.n) - 1)
		again.call())
	minus.name = "HdMinus"
	var plus := _button("+", t.roll_btn, t.text, func():
		st.n = mini(left, int(st.n) + 1)
		again.call())
	plus.name = "HdPlus"
	var roll := _button("Roll", t.roll_btn, t.accent, func():
		if int(st.n) <= 0:
			return
		Play.take_dice()
		var r: Dictionary = Play.roll("%dd%d" % [int(st.n), int(st.die)])
		_hand.add_all(Play.take_dice())
		_dice_said = {"n": int(r.total), "what": ": Hit Dice"}
		_dice_go()
		var got := 0
		for x in str(r.text).get_slice("(", 1).get_slice(")", 0).split(","):
			got += Play.hit_die_hp(ch, int(x.strip_edges()), int(st.die))
		st.rolls.append({"die": int(st.die), "n": int(st.n), "text": str(r.text), "hp": got})
		st.n = 0
		_song_roll(st)
		_hand.then(func():
			if is_instance_valid(holder):
				again.call()))
	roll.name = "HdRoll"
	var own := _button("I rolled", t.roll_btn, t.text, func():
		if int(st.n) <= 0:
			return
		var n := int(st.n)
		var r: Dictionary = await RollPad.ask(get_tree(), t, "Hit Dice", "%dd%d" % [n, int(st.die)], n * con)
		if not r.has("n"):
			if r.get("app", false):
				roll_hit_dice_app(st)
				again.call()
			return
		st.rolls.append({"die": int(st.die), "n": n, "text": "%dd%d (your dice: %d)" % [n, int(st.die), int(r.n)], "hp": Play.hit_dice_hp(ch, int(r.n), n, int(st.die))})
		st.n = 0
		await _song_roll(st, true)
		if is_instance_valid(holder):
			again.call())
	own.name = "HdOwn"
	# Room around the words (the sheet's buttons have none at the sides; "I rolled" touched its edges).
	roll.custom_minimum_size.x = 76 * K.S
	own.custom_minimum_size.x = 100 * K.S
	var ok := left > 0 or int(st.n) > 0
	for b in [minus, plus, roll, own]:
		b.modulate.a = 1.0 if ok else 0.45
	v.add_child(K.HB(8, [K.center_v(minus), K.center_v(num), K.center_v(plus), K.expand(K.gap(0)), K.center_v(roll), K.center_v(own)]))
	var total := 0
	for r in st.rolls:
		total += int(r.hp)
		v.add_child(K.L("%s %s %s = %d HP" % [str(r.text), "+" if con >= 0 else "−", ("%d × %d" % [absi(con), int(r.n)]) if int(r.n) > 1 else str(absi(con)), int(r.hp)], t.fb, 14, t.success, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	if st.get("song") is Dictionary:
		total += int(st.song.n)
		v.add_child(K.L("%s: %s HP" % [_song_name(st.song), str(st.song.text)], t.fb, 14, t.success, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	elif st.rolls.is_empty() and not _song().is_empty():
		v.add_child(_small("%s: spend a Hit Die and you get 1d%d more." % [_song_name(_song()), int(_song().die)]))
	st.hp = total
	if left <= 0 and st.rolls.is_empty() and int(st.die) > 0:
		v.add_child(_small("No Hit Dice left: a long rest brings %s of them back." % ("all" if _rules() == "2024" else "half")))
	v.add_child(_small("Then %s come back, as before." % _short_back().to_lower() if not st.has("title") else "A short rest's benefits, with no hour of rest. %s are back." % _short_back()))
	var to := mini(int(hp.max), maxi(0, int(hp.current)) + total)
	var go := _button("Rest: HP %d / %d" % [to, int(hp.max)] if total > 0 else "Rest" if not st.has("title") else "Done", t.roll_btn, t.accent, func():
		holder.queue_free()
		_finish_short_rest(st))
	go.name = "HdRest"
	go.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_child(go)

# A 2014 bard's Song of Rest for this rest (core/class_play.gd song): this character's own, or the best at the
# table: {die, from ("": their own)}, or {}.
func _song() -> Dictionary:
	var net = _table()
	var best: Dictionary = net.song_here() if net != null else {}
	var own := ClassPlay.song(ch)
	return {"die": own, "from": ""} if own > 0 and own >= int(best.get("die", 0)) else best

func _song_name(x: Dictionary) -> String:
	return "Song of Rest" + (" (%s)" % str(x.from) if str(x.from) != "" else "")

# Its one die, with the first Hit Dice rolled (own: they rolled real ones, so the pad asks for this one too).
func _song_roll(st: Dictionary, own := false) -> void:
	var x := _song()
	if x.is_empty() or st.get("song") is Dictionary:
		return
	var expr := "1d%d" % int(x.die)
	if own:
		var got: Dictionary = await RollPad.ask(get_tree(), t, _song_name(x), expr, 0)
		if got.has("n"):
			st["song"] = x.merged({"n": int(got.n), "text": "%s (your die) = %d" % [expr, int(got.n)]})
			return
	var r: Dictionary = Play.roll(expr)  # (the pad closed: the app rolls it, so nobody misses it)
	Play.take_dice()  # not thrown with the Hit Dice, whose sum it isn't in
	st["song"] = x.merged({"n": int(r.total), "text": "%s = %d" % [str(r.text), int(r.total)]})

# "Roll it for me" from the dice pad: the app's dice for the count picked.
func roll_hit_dice_app(st: Dictionary) -> void:
	var r: Dictionary = Play.roll("%dd%d" % [int(st.n), int(st.die)])
	var got := 0
	for x in str(r.text).get_slice("(", 1).get_slice(")", 0).split(","):
		got += Play.hit_die_hp(ch, int(x.strip_edges()), int(st.die))
	st.rolls.append({"die": int(st.die), "n": int(st.n), "text": str(r.text), "hp": got})
	st.n = 0
	_song_roll(st)

# In a fight there's no rest: a message says why (core/play.gd NO_REST). Also when the menu was
# opened before the fight began.
func _no_rest() -> bool:
	# Any fight at the table, this player's or another room's (time passes for everyone).
	var net = _table()
	if net == null or not net.in_fight():
		return false
	# Not in it (the party split, or your fight just ended): say whose fight it is (the gauntlet,
	# 2026-12-15: Holt's Rest said "Not during a fight" while the Cobb fight ran in another room).
	var why: String = Play.NO_REST
	var dev: String = net.my_id()
	var mine: bool = ([net.fight] + net.held).any(func(f): return f is Dictionary and net._dev_in(f, dev))
	if not mine and not (net.fight.get("list", []) as Array).is_empty():
		why = "Not while %s goes on: a short rest takes an hour and a long rest 8 hours, and time passes for everyone at the table. Rest when it's over." % load("res://core/fight.gd").label(net.fight)
	_toast("Rest", why, "")
	return true

# What a short rest brings back, in words: pact slots only for a character with them (the
# gauntlet, 2026-12-15: Holt and Eri were told "pact slots" come back).
func _short_back() -> String:
	return "Pact slots and short-rest uses" if Play.trackers(ch).any(func(x): return str(x.key) == "pact") else "Short-rest uses"

# No rest for the dead, nor (a long one; 2024: either) at 0 hit points: a message says why (core/play.gd
# rest_blocked; the gauntlet, 2026-12-15: Eri, dying, rested to full).
func _rest_stopped(long: bool) -> bool:
	var why: String = Play.rest_blocked(ch, long)
	if why != "":
		_toast("Long rest" if long else "Short rest", why, "")
	return why != ""

# One long rest a day (core/clock.gd rest_soon), known while the DM uses the game clock: hours since the
# last one ended when it's too soon, else -1. The DM may still allow it ("Rest anyway").
func _rest_soon() -> int:
	var net = _table()
	return Clock.rest_soon(ch, net.the_clock()) if net != null and net.role != "" else -1

func _soon_text() -> String:
	var h := _rest_soon()
	return "Your last long rest ended %s ago by the game clock. The rules allow one a day: 16 hours have to pass before the next one starts." % ("%d hour%s" % [h, "" if h == 1 else "s"] if h > 0 else "less than an hour")

# The rest the DM offered (core/table_net.gd rest_taken): a short one has its Hit Dice.
func rest_offered(long: bool) -> void:
	if _no_rest():
		return
	if long:
		_do_rest(true, null)
	else:
		_short_rest_menu()

# The table hears of a rest: the DM is asked for its hours (core/table_net.gd rest_told).
func _rest_done(long: bool) -> void:
	var net = _table()
	if net == null or net.role == "":
		return
	if long:
		Clock.rested(ch, net.the_clock())
	Lying.rested(net)
	net.rest_told(long)

func _finish_short_rest(st: Dictionary) -> void:
	if _no_rest() or _rest_stopped(false):
		return
	var spent := 0
	for r in st.rolls:
		spent += Play.spend_hit_dice(ch, int(r.die), int(r.n))
	var lines := []
	if int(st.hp) > 0:
		var net = _table()
		var g: Dictionary = HealTo.give(net, ch, {"kind": "me"}, int(st.hp), "Hit Dice%s (%s)" % [" and Song of Rest" if st.get("song") is Dictionary else "", str(st.get("title", "short rest"))])
		lines.append(["%d Hit %s%s: +%d HP" % [spent, "Die" if spent == 1 else "Dice", " and %s" % _song_name(st.song) if st.get("song") is Dictionary else "", int(g.get("healed", st.hp))], t.success])
		lines.append([str(g.get("line", "")), t.text])
	if st.has("title"):  # Prayer of Healing: no hour of rest, and what it brings back is back
		if lines.size():
			_changed()
			_toast(str(st.title), lines, "")
		return
	var regained: Array = Play.short_rest(ch)
	_rest_done(false)
	lines.append([_short_back() + " are back", t.text2])
	for x in regained.filter(_class_got):
		lines.append([str(x), t.success])
	regained = regained.filter(func(x): return not _class_got(x))
	if regained.size():
		lines.append(["Items regained charges: " + ", ".join(regained), t.text2])
	_changed()
	_toast("Short rest", lines, "")
	_rest_asks(false)

# What a rest brought by a class feature or regeneration (core/play.gd short_rest), not an item's charges.
static func _class_got(x) -> bool:
	return str(x).begins_with("Sorcerous Restoration") or (str(x).contains("Regeneration") and str(x).contains(": +") and str(x).contains(" HP"))

func _do_rest(long: bool, holder: Control, anyway := false) -> void:
	if _rest_stopped(long):
		return
	if holder != null:
		holder.queue_free()
	if _no_rest():
		return
	if long and not anyway and _rest_soon() >= 0:
		_rest_menu()  # it says why, with "Rest anyway"
		return
	var twice := long and Effects.has_feature(ch, "Resourceful") and Play.inspiration(ch)
	var regained: Array = Play.long_rest(ch) if long else Play.short_rest(ch)
	_rest_done(long)
	_changed()
	var own := regained.filter(_class_got)
	if twice:
		own.append("Heroic Inspiration: you have it already, so a player with none can have the new one. Tap yours on Status.")
	regained = regained.filter(func(x): return not _class_got(x))
	if regained.size() or own.size():
		_toast("Long rest" if long else "Short rest", "\n".join(own + (["Items regained charges:"] + regained if regained.size() else [])), "")
	_rest_asks(long)

# A Fiend warlock's Fiendish Resilience (10, both years): the damage type chosen as a rest ends (core/effects.gd
# resilience), the last one first. Closed: it stays.
func _resilience_ask() -> void:
	if not Effects.has_feature(ch, "Fiendish Resilience") or not is_inside_tree():
		return
	var y24 := Edition.is_2024(ch)
	var now := Effects.resilience(ch)
	var got := await _ask_type("Fiendish Resilience", Effects.DAMAGE.filter(func(k): return not y24 or k != "force"), now, {}, "which damage do you resist?",
		("Now: %s. Close this to keep it." % now if now != "" else "You resist it until you choose another after a rest.") + ("" if y24 else " A magical or silvered weapon's damage ignores it: tell the DM."))
	if got == "" or got == now:
		return
	Play._state(ch)["resilience"] = got
	_changed()

# A 2024 Hunter's Prey and Defensive Tactics, the other one if they like as a rest ends (core/maker.gd hunter_swaps). Closed: it stays.
func _hunter_swap() -> void:
	for x in Maker.hunter_swaps(ch):
		if not is_inside_tree():
			return
		var got := await _ask_type(str(x.name), x.from.keys(), str(x.now), {}, "which one now?",
			"Now: %s. Close this to keep it.\n" % x.now + "\n".join(x.from.keys().map(func(k): return "%s: %s" % [k, x.from[k]])))
		if got != "" and got != str(x.now):
			Maker.hunter_swap(ch, x, got)
			_changed()

# A 2024 Book of Shadows, conjured again as a rest ends: other spells in it if they like, one at a time (core/swap_option.gd
# book_swaps). Closed: they stay.
func _book_ask() -> void:
	while is_inside_tree():
		var can: Dictionary = load("res://core/swap_option.gd").book_swaps(ch)
		if can.is_empty():
			return
		var words := {}
		for n in can:
			words[n] = n
			for x in can[n]:
				words[x] = x
		var gone := await _ask_type("Book of Shadows", can.keys(), "", words, "change a spell in it?", "Tap the one to change. Close this to keep them all.")
		if gone == "":
			return
		var to := await _ask_type("Book of Shadows", can[gone], "", words, "what instead of %s?" % gone, "Close this to keep %s." % gone)
		if to != "":
			load("res://core/swap_option.gd").book_swap(ch, gone, to)
			_changed()

# A 2024 Land druid's land, chosen as a long rest ends (core/maker.gd change_land). Closed: it stays.
func _land_ask() -> void:
	if Maker.land_class(ch) < 0 or not is_inside_tree():
		return
	var now := Maker.land(ch)
	var got := await _ask_type("Circle Spells", Maker.LANDS["2024"].keys(), now, {}, "which land today?", "Now: %s. Its spells are always prepared. Close this to keep it." % now)
	if got != "" and got != now:
		Maker.change_land(ch, got)
		_changed()

# Tap the name: the character's art theme.
func _menu() -> void:
	var v := K.VB(10)
	# Scrolls when it's taller than most of the screen (small phones; the frame grid made it longer).
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	K.slim_scrollbar(sc, t)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(v)
	var holder := _sheet(sc)
	# The Portrait row
	var prow := K.HB(12, [K.portrait(str(U.dg(ch, "identity").get("name", "?")), 40, t, Portraits.texture(str(ch.get("id", ""))), _frame()),
		K.expand(K.VB(0, [K.L("Portrait", t.fb, 17, t.text), K.L("Your own picture, D&D Beyond's, or initials", t.fb, 12, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})])), K.center_v(K.icon("chevron", t.accent, 14))])
	var pp := K.P({"fill": Color(t.accent, 0.06), "radius": 10, "border": Color(t.accent, 0.35), "bw": 1.0}, prow, [10, 8, 10, 8])
	pp.name = "PortraitRow"
	K.on_tap(pp, func(): holder.queue_free(); _portrait_menu())
	v.add_child(pp)
	v.add_child(_own_dice_row(holder))
	v.add_child(_rules_row(holder))
	if Refresh.can_refresh(ch):
		var checked := str(U.dg(ch, "meta").get("checkedAt", U.dg(ch, "meta").get("importedAt", "")))
		var rrow := K.HB(12, [K.center(K.icon("refresh", t.accent, 22)),
			K.expand(K.VB(0, [K.L("Refresh from D&D Beyond", t.fb, 17, t.text), K.L("Checked %s. Keeps your hit points and slots." % Refresh.ago(checked), t.fb, 12, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})])),
			K.center_v(K.icon("chevron", t.accent, 14))])
		var rp := K.P({"fill": Color(t.accent, 0.06), "radius": 10, "border": Color(t.accent, 0.35), "bw": 1.0}, rrow, [10, 8, 10, 8])
		K.on_tap(rp, func(): holder.queue_free(); refresh_requested.emit(ch))
		v.add_child(rp)
	# A battle map from a photo of the table's map (the players photograph it at the end of a session).
	# Beside the map (the table view: a tablet, a laptop, a phone on its side) it's the map's own,
	# its first-open button and Maps ▾, so not here (the UI audit's odd controls, 2026-12-20: mockups/
	# shots/app/ui-audit-odd-controls.jpg, row 7). An upright phone has no map of its own to have it.
	if table_button:
		var mrow := K.HB(12, [K.center(K.icon("hex", t.accent, 22)),
			K.expand(K.VB(0, [K.L("Map from a photo", t.fb, 17, t.text), K.L("Take or choose a photo of the table's map, then straighten it", t.fb, 12, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})])),
			K.center_v(K.icon("chevron", t.accent, 14))])
		var mp := K.P({"fill": Color(t.accent, 0.06), "radius": 10, "border": Color(t.accent, 0.35), "bw": 1.0}, mrow, [10, 8, 10, 8])
		K.on_tap(mp, func(): holder.queue_free(); _open_map_photo())
		v.add_child(mp)
	# The text size (core/text_size.gd): on screens with room to zoom (tablets, computers), not an
	# upright phone (the user, 2026-12-20: "text is fine on a upright phone … it's just the people on
	# windows laptops or tablets with the larger displays"; here, not the table's View menu).
	if is_inside_tree() and TextSize.can_zoom(get_window()):
		v.add_child(_text_size_row(holder))
	v.add_child(K.gap(2))
	v.add_child(K.L("Art theme for this character", t.fh, 20, t.text))
	for id in Themes.IDS:
		var th: Dictionary = Themes.get_theme(id)
		var sw := K.HB(4)
		for c in [th.bg.fill, th.card.fill, th.accent, th.text]:
			sw.add_child(K.P({"fill": c, "radius": 7, "border": Color(t.text2, 0.4), "bw": 1.0}, K.gap(14, 14), 0))
		var on: bool = id == t.id
		# The name wraps: a long one in its own heading font made the menu wider than the narrowest
		# docked panel (340), its right side cut off (Christmas, 2026-12-20).
		sw.size_flags_vertical = Control.SIZE_SHRINK_CENTER  # round, not stretched when the name takes two lines
		sw.name = "ThemeSwatches"
		var rowc := K.HB(12, [sw, K.expand(K.L(th.name, th.fh, 17, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})), K.icon("check" if on else "none", t.accent, 18)])
		var row := K.P({"fill": Color(t.accent, 0.12 if on else 0.0), "radius": 10, "border": Color(t.accent, 0.5 if on else 0.15), "bw": 1.0}, rowc, [10, 8, 10, 8])
		K.on_tap(row, _set_theme.bind(id, holder))
		v.add_child(row)
	v.add_child(K.gap(2))
	v.add_child(K.L("Dice for this character", t.fh, 20, t.text))
	v.add_child(_dice_row(holder))
	# The frame around the character's portrait (the user, 2026-12-05: the frame is a player's
	# option, beside the theme; the agent's picture has its own, tapped in Ask).
	var tex := Portraits.texture(str(ch.get("id", "")))
	if tex != null:
		v.add_child(K.gap(2))
		v.add_child(K.L("Portrait frame", t.fh, 20, t.text))
		var cur := _frame()
		v.add_child(_frame_grid(func(shape): return K.portrait(str(U.dg(ch, "identity").get("name", "?")), 46, t, tex, shape), cur,
			func(shape): _set_frame(shape, holder)))
	sc.custom_minimum_size.y = minf(v.get_combined_minimum_size().y, size.y * 0.8)

# The character's dice (core/dice_looks.gd): the sets with a color for each die, the theme's own, the ones anyone can wear and the
# skins earned on this device (core/dice_feats.gd), each shown as its d20; then the locked ones, grey,
# with how far this character is. The one worn is saved with the character (ch.dice.look) and goes to
# the others' screens.
func _dice_row(holder: Control) -> Control:
	var worn := DiceLooks.id_for(ch, str(t.id))
	var open: Array = DiceFeats.open_to(ch)
	var pics := []  # [where, id, grey]: drawn one a frame, so the menu opens at once on an old tablet
	var hint := K.L("Tap a locked one to see what earns it. Your rolls and treasure at a table count, real dice too.", t.fb, 12, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})
	hint.name = "DiceHint"
	var grid := _dice_grid("DiceLooks")
	for id in (DiceLooks.SETS.keys() + ["theme:" + str(t.id)] + DiceLooks.FREE.keys()).filter(func(i): return not DiceFeats.FEATS.has(i)) + open:
		var on: bool = id == worn
		var c := _dice_tile(str(id), on, pics, K.L(DiceLooks.name_of(id), t.fb, 11, t.text if on else t.text2, HORIZONTAL_ALIGNMENT_CENTER, {"wrap": true}))
		K.on_tap(c, _set_dice.bind(id, holder))
		grid.add_child(c)
	var locked := _dice_grid("DiceLocked")
	for id in DiceFeats.FEATS:
		if id in open:
			continue
		var p: Array = DiceFeats.progress(ch, id)
		var words := K.VB(2, [K.L(DiceLooks.name_of(id), t.fb, 11, Color(t.text2, 0.8), HORIZONTAL_ALIGNMENT_CENTER, {"wrap": true})])
		if int(p[1]) > 1:
			var part := float(p[0]) / float(p[1])
			var bar := K.drawn(Vector2(20, 4), func(cc: Control):
				cc.draw_rect(Rect2(Vector2.ZERO, cc.size), Color(t.text2, 0.25))
				cc.draw_rect(Rect2(Vector2.ZERO, Vector2(cc.size.x * part, cc.size.y)), t.accent))
			bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			words.add_child(bar)
			words.add_child(K.L("%d/%d" % p, t.fb, 10, t.text2, HORIZONTAL_ALIGNMENT_CENTER))
		var c := _dice_tile(str(id), id == worn, pics, words, true)  # (worn from before it had to be earned: it stays till they change)
		K.on_tap(c, func(): hint.text = "%s: %s" % [DiceLooks.name_of(id), DiceFeats.said(ch, id)])
		locked.add_child(c)
	_dice_pics.call_deferred(pics)
	var v := K.VB(8, [grid, K.L("Dice achievements unlocked, %d of %d" % [open.size(), DiceFeats.FEATS.size()], t.fb, 14, t.accent)])
	if locked.get_child_count() > 0:
		v.add_child(locked)
		v.add_child(hint)
	else:
		locked.free()
		hint.free()
	return v

func _dice_grid(called: String) -> GridContainer:
	var g := GridContainer.new()
	g.name = called
	g.columns = 5
	g.add_theme_constant_override("h_separation", int(6 * K.S))
	g.add_theme_constant_override("v_separation", int(6 * K.S))
	g.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return g

func _dice_tile(id: String, on: bool, pics: Array, words: Control, locked := false) -> Control:
	var at := Control.new()
	at.custom_minimum_size = Vector2.ONE * 40 * K.S
	at.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	at.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if locked:
		var lock: Control = K.icon("lock", Color(t.text2, 0.9), 12)
		lock.position = Vector2(34, -3) * K.S
		at.add_child(lock)
	pics.append([at, id, locked])
	var c := K.P({"fill": Color(t.accent, 0.12 if on else 0.0), "radius": 10, "border": Color(t.accent, 0.6 if on else 0.15), "bw": 1.0}, K.VB(2, [at, words]), [2, 6, 2, 5])
	c.name = "Dice_" + id.replace(":", "_")
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return c

func _dice_pics(pics: Array) -> void:
	for x in pics:
		await get_tree().process_frame  # before the first too: drawn as the menu opened, it stayed empty (2026-12-23)
		if not is_inside_tree() or not is_instance_valid(x[0]):
			return  # the menu closed meanwhile
		var pic: Control = DicePic.of(x[1], 40)
		if x[2]:
			DicePic.grey(pic)
		x[0].add_child(pic)
		x[0].move_child(pic, 0)

func _set_dice(id: String, holder: Control) -> void:
	if not (ch.get("dice") is Dictionary):
		ch["dice"] = {}
	ch.dice["look"] = "theme" if id.begins_with("theme:") else id  # "theme": it follows the art theme when that changes
	_changed()
	holder.queue_free()
	_menu.call_deferred()
	if DiceHand.on():  # a throw to see them, of nothing
		load("res://ui/dice_tray.gd").throw(get_tree(), {"dice": DiceHand.some_of(id),
			"look": DiceLooks.id_for(ch, str(t.id)), "at": get_global_rect().get_center() - Vector2(0, size.y * 0.3), "hold": 0.9, "skip": true})

# Who rolls, the app or the player with real dice: the gear's Dice (ui/roster.gd dice_flip), here too (the user,
# 2027-01-01: "going out form the char profile to get to it is annoying … the dice > app rolls / i roll button, let's
# copy that over to the player's token's pencil / customize menu"). One setting, for this device.
func _own_dice_row(holder: Control) -> Control:
	var real := RollPad.real_dice()
	var seg := K.HB(0)
	for x in [["The app rolls", false, "DiceApp"], ["I roll my own", true, "DiceOwn"]]:
		var on: bool = x[1] == real
		var c := K.P({"fill": t.accent if on else Color(0, 0, 0, 0), "radius": 9}, K.L(x[0], t.fb, 15, t.bg.fill2 if on else t.text, HORIZONTAL_ALIGNMENT_CENTER), [7, 5, 7, 5])
		c.name = x[2]
		c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if not on:
			K.on_tap(c, _set_own_dice.bind(x[1], holder))
		seg.add_child(c)
	var words := K.VB(0, [K.L("Who rolls the dice", t.fb, 17, t.text), K.L("A number pad asks what your dice showed, for every roll." if real else "Roll your own, and a number pad asks what they showed.", t.fb, 12, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})])
	words.name = "OwnDiceWords"
	var box := K.VB(6, [K.HB(12, [K.center(K.icon("d20", t.accent, 22)), K.expand(words)]), K.P(t.chip, seg, [2, 2, 2, 2])])
	seg.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var row := K.P({"fill": Color(t.accent, 0.06), "radius": 10, "border": Color(t.accent, 0.35), "bw": 1.0}, box, [10, 8, 10, 8])
	row.name = "OwnDiceRow"
	return row

func _set_own_dice(on: bool, holder: Control) -> void:
	RollPad.set_real_dice(on)
	get_tree().call_group("cc_turn_ui", "mark_dirty")  # its buttons say who rolls (a death save's)
	holder.queue_free()
	_menu.call_deferred()

# Text size: Normal · Large · Larger · Largest, for this device (not the character).
func _text_size_row(holder: Control) -> Control:
	var cur := TextSize.chosen()
	var seg := K.HB(0)
	for step in TextSize.STEPS:
		var on: bool = step == cur
		var c := K.P({"fill": t.accent if on else Color(0, 0, 0, 0), "radius": 9}, K.L(step, t.fb, 14, t.bg.fill2 if on else t.text, HORIZONTAL_ALIGNMENT_CENTER), [7, 5, 7, 5])
		c.name = "TextSize" + step
		c.size_flags_horizontal = Control.SIZE_EXPAND_FILL  # the four share the row: they fit the narrowest panel (340)
		if not on:
			K.on_tap(c, _set_text_size.bind(step, holder))
		seg.add_child(c)
	var sub := "Bigger words and buttons, on this device only. Each device keeps its own."
	var base := TextSize.unzoomed(get_window())
	var want := float(TextSize.ZOOM[cur])
	var got := TextSize.zoom_for(cur, base)
	if got < want - 0.001:
		sub = "This screen has room for %d%%, not %d%%: turn it on its side, or make the window bigger." % [roundi(got * 100), roundi(want * 100)]
	var words := K.VB(0, [K.L("Text size: " + cur, t.fb, 17, t.text), K.L(sub, t.fb, 12, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})])
	words.name = "TextSizeWords"
	var top := K.HB(12, [K.center(K.L("Aa", t.fh, 20, t.accent, HORIZONTAL_ALIGNMENT_CENTER)), K.expand(words)])
	var box := K.VB(6, [top, K.P(t.chip, seg, [2, 2, 2, 2])])
	seg.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return K.P({"fill": Color(t.accent, 0.06), "radius": 10, "border": Color(t.accent, 0.35), "bw": 1.0}, box, [10, 8, 10, 8])

# The whole app zooms at once; the menu opens again at the new size, to try the next step.
func _set_text_size(step: String, holder: Control) -> void:
	holder.queue_free()
	TextSize.set_chosen(step)
	TextSize.apply(get_window())
	_menu.call_deferred()

func _open_map_photo() -> void:
	var mp: Control = MapPhoto.new().setup(ch, t)
	mp.saved.connect(func(rec: Dictionary):
		_changed()
		_toast("Map saved", "In Documents/CharacterCompanion/Maps:\n" + str(rec.map).get_file(), "")
		# To the computer now if connected (else when the chat next starts), for the other devices.
		var link = AgentLink.running(desk(), get_tree())
		if link != null and link.has_method("sync_maps"):
			link.sync_maps())
	# The agent finds the border when it can read the photo on a computer: through Plasma LLM
	# (sent over Tailscale) or an agent on this computer. Not with an API key: that would send
	# the picture through the chat (the user: files never go through the agent).
	if AgentLink.set_up() and str(AgentPrefs.value("kind", "none")) in ["relay", "claude", "acp"]:
		mp.ask_border = _map_ask_border
		mp.ask_count = _map_ask_count
		mp.agent_name = AgentMemory.name_of(ch)
	var root: Node = get_tree().current_scene if get_tree().current_scene != null else self
	root.add_child(mp)

# Asks the agent about a map picture: the border in the table photo, or the squares in the
# straightened map. done(reply_text, error_text).
func _map_ask_border(img: Image, done: Callable) -> void:
	_map_ask(img, "map photo.jpg", "find the map's border and the figures in a photo", MapCore.border_prompt, done)

func _map_ask_count(img: Image, done: Callable) -> void:
	_map_ask(img, "map to count.jpg", "count the squares on the straightened map", MapCore.count_prompt, done)

# The picture goes to the agent's computer over Tailscale (relay: put_file), or into this
# device's agent folder for an agent here; only its name goes in the prompt (never the picture:
# files don't go through the chat). One file per kind, replaced each time, so copies don't pile up.
func _map_ask(img: Image, name: String, what: String, prompt_fn: Callable, done: Callable) -> void:
	var d = desk()
	var link = AgentLink.for_desk(d, get_tree())
	if link == null:
		done.call("", AgentLink.why_not())
		return
	if d.busy:
		done.call("", "%s is still answering something else. Try again in a moment." % AgentMemory.name_of(ch))
		return
	var bytes: PackedByteArray = MapCore.agent_copy(img)
	var where: String
	var local := ""
	if str(AgentPrefs.value("kind", "")) == "relay":
		if link.state not in ["ready", "busy"]:
			link.start()
			var t0 := Time.get_ticks_msec()
			while is_inside_tree() and link.state == "connecting" and Time.get_ticks_msec() - t0 < 30000:
				await get_tree().process_frame
			if link.state not in ["ready", "busy"]:
				done.call("", link.error if str(link.error) != "" else "Your computer didn't answer.")
				return
		var res := []
		link.put_file(name, bytes, func(e: String): res.append(e))
		while res.is_empty() and is_inside_tree() and is_instance_valid(link) and link.state in ["ready", "busy"]:  # (a connection lost meanwhile never says)
			await get_tree().process_frame
		if res.is_empty() or res[0] != "":
			done.call("", "Couldn't send the picture to your computer: " + (res[0] if res.size() else "gone"))
			return
		where = "the file \"%s\" in the character's folder (%s)" % [name, link.char_dir()]
	else:
		local = AgentToolsMap.files_dir(ch).path_join(name)
		var f := FileAccess.open(local, FileAccess.WRITE)
		if f == null:
			done.call("", "Couldn't keep a copy of the picture for the agent.")
			return
		f.store_buffer(bytes)
		f.close()
		where = "the file " + ProjectSettings.globalize_path(local)
	load("res://core/page_reader.gd").wait(d, link, func(r: Dictionary):
		if local != "":
			DirAccess.remove_absolute(ProjectSettings.globalize_path(local))
		done.call(str(r.get("last", "")), str(r.why)))
	d.say("app", "Asked %s to %s" % [AgentMemory.name_of(ch), what])
	link.prompt(prompt_fn.call(where))

# The character's portrait frame ("circle" until the player picks one).
func _frame() -> String:
	var f := str(U.dg(ch, "display").get("frame", "circle"))
	return f if f in K.FRAMES else "circle"

func _set_frame(shape: String, holder: Control) -> void:
	holder.queue_free()
	_set_display_key("frame", shape)
	_changed()

func _set_display_key(key: String, val) -> void:
	if not (ch.get("display") is Dictionary):
		ch["display"] = {}
	ch.display[key] = val

# The six frame shapes as a 3-column grid of pictures, the chosen one marked; a tap calls pick(shape).
func _frame_grid(pic: Callable, cur: String, pick: Callable) -> Control:
	return K.frame_grid(t, pic, cur, pick)

# The rules this character plays by, 2014 or 2024 (core/edition.gd), in the name menu under
# Portrait: the user's pick A, 2026-12-11 (mockups/shots/app/edition-options.jpg). The import
# guesses; this is for a wrong guess or a mixed build. A Refresh from D&D Beyond keeps it.
func _rules_row(holder: Control) -> Control:
	var cur := Edition.of(ch)
	# At a table that plays one edition (the DM's, core/table_net.gd _sync_edition): shown, greyed,
	# with why; the player's own comes back when they leave (the user's pick D of the same picture).
	var locked := Edition.lock != ""
	var seg := K.HB(0)
	for ed in Edition.EDITIONS:
		var on: bool = ed == cur
		var c := K.P({"fill": Color(t.accent, 0.45 if locked else 1.0) if on else Color(0, 0, 0, 0), "radius": 9}, K.L(ed, t.fb, 15, t.bg.fill2 if on else Color(t.text, 0.4 if locked else 1.0), HORIZONTAL_ALIGNMENT_CENTER), [14, 5, 14, 5])
		c.name = "Rules" + ed
		if not on and not locked:
			K.on_tap(c, _set_rules.bind(ed, holder))
		seg.add_child(c)
	var sub := "Potions, Wild Shape, exhaustion, Inspiration and spells' text follow it. Your class features stay as they were built."
	if locked:
		sub = "The table plays %s rules (the DM's choice). Your own, %s, comes back when you leave." % [cur, Edition.own(ch)]
	var words := K.VB(0, [K.L("Rules", t.fb, 17, t.text), K.L(sub, t.fb, 12, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})])
	words.name = "RulesWords"
	var row := K.HB(12, [K.center(K.icon("d20", t.accent, 22)), K.expand(words), K.center_v(K.P(t.chip, seg, [2, 2, 2, 2]))])
	return K.P({"fill": Color(t.accent, 0.06), "radius": 10, "border": Color(t.accent, 0.35), "bw": 1.0}, row, [10, 8, 10, 8])

func _set_rules(ed: String, holder: Control) -> void:
	if not Play.shape(ch).is_empty():
		# The shape's hit points work differently in each edition: switch in your own shape.
		_toast("Rules", "Leave Wild Shape first, then switch the rules.", "")
		return
	holder.queue_free()
	Edition.set_own(ch, ed)
	SrdSpells.refill(ch)  # a PDF's spells: the new edition's text
	_changed()
	_toast("Now %s rules" % ed, Edition.what_changes(ed), "", 7.0)

func _set_theme(id: String, holder: Control) -> void:
	holder.queue_free()
	if not (ch.get("display") is Dictionary):
		ch["display"] = {}
	ch.display["theme"] = id
	_changed()
	# Everything else on screen follows at once: the turn order and its pop-ups, the table's
	# messages (the user, 2026-12-08: the chosen theme didn't carry over to them).
	get_tree().call_group("cc_turn_ui", "apply_theme", id)
	get_tree().call_group("cc_banner", "apply_theme", id)

# ---------- bottom navigation ----------

func _bottom_nav() -> Control:
	var hb := K.HB(0)
	for name in TABS:
		var on: bool = name == tab
		var lab := K.L(name, t.fb, 13, t.accent if on else t.text2, HORIZONTAL_ALIGNMENT_CENTER)
		var col := K.VB(6, [K.line(t.accent if on else Color(0, 0, 0, 0), 2.5), lab, K.gap(8)])
		K.on_tap(col, _go.bind(name))
		hb.add_child(K.expand(col))
	# The nav runs edge to edge: the theme's top highlight becomes a plain line along the top
	# (the shader's highlight would also run down the sides).
	var style: Dictionary = t.nav.duplicate()
	var top: Color = style.get("top_hi", Color(0, 0, 0, 0))
	style.erase("top_hi")
	var nav := K.P(style, hb, [0, 0, 0, 6])
	_nav = nav
	K.tour(nav, "tabs")
	var wrap := MarginContainer.new()
	wrap.mouse_filter = Control.MOUSE_FILTER_PASS
	wrap.add_theme_constant_override("margin_left", int(-16 * K.S))
	wrap.add_theme_constant_override("margin_right", int(-16 * K.S))
	wrap.add_child(K.VB(0, [K.line(top, 1.0), nav]))
	return wrap

func _go(name: String) -> void:
	if name != tab:
		_scroll_keep[tab] = scroll.scroll_vertical
		tab = name
		scroll = null
		rebuild()

# ---------- the other tabs (first pass: plain themed lists) ----------

func _card(title: String, rows: Array) -> Control:
	var v := K.VB(8, [K.L(title, t.fh, 18, t.accent)])
	for i in rows.size():
		if i > 0:
			v.add_child(K.line(Color(t.text2, 0.18)))
		v.add_child(rows[i])
	return K.P(t.card, v, [14, 12, 14, 12])

func _row(left: String, sub: String, right: String, right_col = null) -> Control:
	var lc := K.VB(0, [K.L(left, t.fb, 16, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"clip": true})])
	if sub != "":
		lc.add_child(K.L(sub, t.fb, 12, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"clip": true}))
	return K.HB(10, [K.expand(lc), K.center_v(K.L(right, t.fn, 16, right_col if right_col != null else t.text, HORIZONTAL_ALIGNMENT_RIGHT))])

static func plain(html) -> String:
	var txt := str(html if html != null else "")
	txt = RegEx.create_from_string("<br\\s*/?>|</p>|</li>").sub(txt, "\n", true)
	txt = RegEx.create_from_string("<[^>]+>").sub(txt, "", true)
	for pair in [["&nbsp;", " "], ["&amp;", "&"], ["&lt;", "<"], ["&gt;", ">"], ["&rsquo;", "’"], ["&ldquo;", "“"], ["&rdquo;", "”"], ["&mdash;", "—"], ["\r", ""], ["**", ""]]:
		txt = txt.replace(pair[0], pair[1])
	return RegEx.create_from_string("\\n{3,}").sub(txt, "\n\n", true).strip_edges()

# ---------- Spells: level cards with their slots, Cast on each row, tap a row to open it ----------

var spell_view := "ready"  # "ready", "book" (every spell, unprepared ones dimmed) or "rituals"
var show_spent := false  # the opened spell also shows its spent slot levels
var open_spell := -1       # index in ch.spells of the row opened in place

func _page_spells(page: VBoxContainer) -> void:
	var casts := SpellList.casters(ch, s)
	var note = _spells_note()
	if note != null:
		page.add_child(note)
	if s.spells.is_empty():
		if casts.is_empty():
			page.add_child(_card("Spells", [K.L("No spells.", t.fb, 14, t.text2)]))
			return
		# A caster with none yet: the slots still show below (a paladin's Divine Smite), then Add.
		page.add_child(_card("Spells", [K.L("No spells yet. Add your %s spells below." % casts[0].name, t.fb, 14, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})]))
	var n_ready := 0
	for sp in s.spells:
		if sp.prepared:
			n_ready += 1
	var n_rit := 0
	for i in s.spells.size():
		if Play.can_ritual(ch, i):
			n_rit += 1
	# One segmented bar of views (the user's pick, B): Ready and Spellbook when some spells
	# aren't prepared, Rituals when any spell can be cast as one. "Book" when there are three.
	# A class that prepares has its Book (the diamonds) even with every spell prepared, so one can be
	# unprepared to make room (Antigravity's read).
	var book: bool = n_ready < s.spells.size() or (s.spells.size() > 0 and not Play.prepare_limits(ch, s).is_empty())
	var filters := []
	if book or n_rit > 0:
		filters.append(["ready", "Ready", n_ready])
	if book:
		filters.append(["book", "Book" if n_rit > 0 else "Spellbook", s.spells.size()])
	if n_rit > 0:
		filters.append(["rituals", "Rituals", n_rit])
	# The view went away (the last ritual removed, say): back to Ready, not a blank tab.
	if not filters.any(func(f): return f[0] == spell_view):
		spell_view = "ready"
	var bar := K.HB(8)
	if filters.size() > 1:
		var seg := K.HB(0)
		for f in filters:
			var on: bool = f[0] == spell_view
			var st: Dictionary = {"fill": Color(t.accent, 0.18) if on else Color(0, 0, 0, 0), "radius": 12}
			var c := K.P(st, K.HB(5, [K.L(f[1], t.fb, 14, t.accent if on else t.text2), K.L(str(f[2]), t.fn, 12, t.text2)]), [10, 6, 10, 6])
			K.on_tap(c, _set_spell_view.bind(f[0]))
			seg.add_child(c)
		bar.add_child(K.P(t.chip, seg, [2, 2, 2, 2]))
	bar.add_child(K.spacer())
	if s.casting.size() > 0:
		bar.add_child(K.center_v(K.L("DC %d · %s" % [s.casting[0].dc, U.signed(s.casting[0].attack)], t.fn, 14, t.text2)))
	page.add_child(bar)
	if spell_view == "book":
		for lim in Play.prepare_limits(ch, s):
			var over: bool = lim.count > lim.max
			var txt := "%d of %d prepared" % [lim.count, lim.max]
			if Play.prepare_limits(ch, s).size() > 1:
				txt = lim.className + ": " + txt
			if over:
				txt += " · %d too many. Tap a diamond to unprepare." % (lim.count - lim.max)
			else:
				txt += " · tap a diamond to prepare or unprepare"
			page.add_child(K.L(txt, t.fb, 13, t.danger if over else t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	var by := {}
	for i in s.spells.size():
		if s.spells[i].get("item") is Dictionary:
			continue  # one being cast from an item (cast_from_item): not the character's own
		if spell_view == "ready" and not s.spells[i].prepared:
			continue
		if spell_view == "rituals" and not Play.can_ritual(ch, i):
			continue
		by.get_or_add(int(s.spells[i].level), []).append(i)
	# A level with slots shows even with no spells in it, so its slots are there to tap (a
	# paladin's Divine Smite, a new level's slots before its spells are picked).
	if spell_view != "rituals":
		for tr in Play.trackers(ch):
			if str(tr.key).begins_with("slot:"):
				by.get_or_add(int(str(tr.key).substr(5)), [])
			elif tr.key == "pact":
				by.get_or_add(int(U.num(U.dg(ch, "spellSlots").pact.level)), [])
	var levels := by.keys()
	levels.sort()
	for lv in levels:
		var v := K.VB(8, [_spell_level_head(lv)])
		for i in by[lv]:
			v.add_child(K.line(Color(t.text2, 0.18)))
			v.add_child(_spell_open(i) if i == open_spell else _spell_row(i))
		if by[lv].is_empty():
			v.add_child(K.line(Color(t.text2, 0.18)))
			v.add_child(K.L(("No level %d spells prepared." if spell_view == "ready" else "No level %d spells yet.") % lv, t.fb, 13, t.text2))
		page.add_child(K.P(t.card, v, [14, 12, 14, 12]))
	if not casts.is_empty():
		page.add_child(_add_spell_btn())

# "+ Add a spell" under the spells (ui/spell_add.gd).
func _add_spell_btn() -> Control:
	var row := K.HB(8, [K.center_v(K.icon("plus", t.accent, 14)), K.L("Add a spell", t.fb, 16, t.accent)])
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	var b := K.P(t.roll_btn, row, [14, 10, 14, 10])
	K.on_tap(b, SpellAdd.open.bind(self, ""))
	K.tour(b, "add_spell")
	return b

# The note on top when spells are left to pick (a level-up, a new character): Pick opens the list;
# Not now hides it until what's open changes.
func _spells_note():
	var open := SpellList.open(ch, s)
	if open.is_empty() or str(U.dg(ch, "display").get("spellNote", "")) == SpellList.open_key(ch, s):
		return null
	var o: Dictionary = open[0]
	var lc := K.VB(2, [K.L(SpellList.open_text(o), t.fb, 16, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}),
		K.L("%s %d%s" % [o.name, int(o.level), (" · and %d more %s" % [open.size() - 1, "class" if open.size() == 2 else "classes"]) if open.size() > 1 else ""], t.fb, 12, t.text2)])
	lc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var pick := K.P(t.roll_btn, K.L("Pick  ›", t.fb, 15, t.accent, HORIZONTAL_ALIGNMENT_CENTER), [14, 8, 14, 8])
	K.on_tap(pick, SpellAdd.open.bind(self, str(o.name)))
	var later := K.P({"fill": Color(0, 0, 0, 0), "radius": 10}, K.L("Not now", t.fb, 13, t.text2), [6, 8, 6, 8])
	K.on_tap(later, func():
		if not (ch.get("display") is Dictionary):
			ch["display"] = {}
		ch.display["spellNote"] = SpellList.open_key(ch, s)
		_changed())
	var st := {"fill": Color(t.accent, 0.14), "radius": 14, "border": Color(t.accent, 0.7), "bw": 1.2}
	return K.P(st, K.HB(8, [K.expand(lc), K.center_v(later), K.center_v(pick)]), [12, 10, 12, 10])

func _set_spell_view(v: String) -> void:
	spell_view = v
	rebuild()

# "Level 2" with that level's slots as tappable diamonds (and the pact slots at their level).
func _spell_level_head(lv: int) -> Control:
	var hb := K.HB(8, [K.expand(K.L("Cantrips" if lv == 0 else "Level %d" % lv, t.fh, 18, t.accent))])
	if lv == 0:
		hb.add_child(K.center_v(K.L("at will", t.fb, 12, t.text2)))
	if spell_view == "rituals":
		hb.add_child(K.center_v(K.L("no slot · +10 min", t.fb, 12, t.text2)))
		return hb
	for tr in Play.trackers(ch):
		if (tr.key == "slot:%d" % lv) or (tr.key == "pact" and int(U.num(U.dg(ch, "spellSlots").pact.level)) == lv):
			var left: int = tr.max - tr.used
			if tr.key == "pact":
				hb.add_child(K.center_v(K.L("pact", t.fb, 12, t.text2)))
			var p := K.pips(tr.max, left, t.accent, Color(t.accent, 0.7), 6.0, "diamond")
			p.gui_input.connect(_pip_input.bind(p, tr, 6.0))
			hb.add_child(K.center_v(p))
			hb.add_child(K.center_v(K.L("%d/%d" % [left, tr.max], t.fn, 13, t.text2)))
			_hl(hb, [str(tr.name)])
	return hb

func _spell_meta(sp: Dictionary) -> String:
	var meta := []
	var u = sp.get("uses")
	if u is Dictionary and U.num(u.get("max")) > 0:
		meta.append("%d/%d left" % [int(u.max) - int(U.num(u.get("used"))), int(u.max)])
	elif sp.get("apart", false) and not sp.get("usesSlot", true):  # a warlock's invocation (core/invocations.gd)
		meta.append("at will" if not str(sp.castingTime).contains("+ 10 minutes") else "no slot")
	meta.append_array([str(sp.castingTime), str(sp.computed.get("rangeOnly", sp.computed.rangeText))])
	if sp.get("concentration"):
		meta.append("conc.")
	if sp.get("ritual"):
		meta.append("ritual")
	return " · ".join(meta)

func _spell_numbers(sp: Dictionary) -> String:
	var cmp: Dictionary = sp.computed
	var right := ""
	if sp.get("attack") != null and int(sp.level) > 0:  # a cantrip's to-hit is on its d20 button
		right = U.signed(cmp.toHit)
	elif sp.get("save") != null:
		right = "%s %d" % [Rules.SHORT[sp.save], cmp.dc]
	if cmp.damage != null:
		right += ("  " if right != "" else "") + str(cmp.damage.dice) + (U.signed(cmp.damage.bonus) if cmp.damage.bonus else "")
		var pl := SrdSpells.plus_of(ch, sp)  # Ice Storm's second part: "2d8 + 4d6"
		if not pl.is_empty():
			right += " + " + str(pl.get("dice", ""))
	elif sp.get("healing") != null:
		right += ("  " if right != "" else "") + str(sp.healing)
	return right

func _spell_row(i: int, opened := false) -> Control:
	var sp: Dictionary = s.spells[i]
	var dim: bool = not sp.prepared and spell_view != "rituals"
	var col: Color = Color(t.text, 0.45) if dim else t.text
	# The prepared mark; in the spellbook view a tap prepares or unprepares the spell.
	var mark := K.center(K.pips(1, 1 if sp.prepared else 0, t.accent, Color(t.text2, 0.6), 5.0, "diamond"))
	mark.custom_minimum_size = Vector2(22, 36) * K.S
	if spell_view == "book" and int(sp.level) > 0 and not sp.get("alwaysPrepared", false):
		K.on_tap(mark, _toggle_prepared.bind(i))
	var lc := K.VB(0, [K.L(sp.name, t.fb, 16, col, HORIZONTAL_ALIGNMENT_LEFT, {"clip": true}),
		K.L(_spell_meta(sp), t.fb, 12, Color(t.text2, 0.5 if dim else 1.0), HORIZONTAL_ALIGNMENT_LEFT, {"clip": true})])
	var body := K.HB(8, [K.expand(lc), K.center_v(K.L(_spell_numbers(sp), t.fn, 15, col, HORIZONTAL_ALIGNMENT_RIGHT))])
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	K.on_tap(body, _open_spell.bind(-1 if opened else i))
	K.on_hold(body, _pin_menu.bind("s:" + str(sp.name), str(sp.name)))
	return K.HB(6, [mark, body, K.center_v(_spell_button(i))])

# Cast (a slot or a use, or a cantrip by its name), or the d20 for an attack cantrip.
func _spell_button(i: int) -> Control:
	var sp: Dictionary = s.spells[i]
	var b: Control
	if int(sp.level) == 0:
		if sp.get("attack") != null:
			var d20 := K.icon("d20", t.accent, 14)
			b = K.P(t.roll_btn, K.HB(4, [d20, K.L(U.signed(sp.computed.toHit), t.fn, 15, t.text)]), [8, 5, 8, 5])
			K.on_tap(b, _cast.bind(i, -1))
			_lockable(b, _cast_kind(sp), d20, 0, {"spell": sp})
		else:
			# No attack to roll: its name to tap, as a spell with a slot. Outside a fight there's no Action list, so without
			# it there was no way to cast it (the user, 2026-12-30: "i can't cast it outside of combat?", of Light).
			var spot := Control.new()
			spot.mouse_filter = Control.MOUSE_FILTER_IGNORE
			b = K.P(t.roll_btn, K.HB(4, [spot, K.expand(_cast_label(str(sp.name), 0, t.accent))]), [8, 6, 8, 6])
			K.on_tap(b, _cast.bind(i, -1))
			_lockable(b, _cast_kind(sp), spot, 0, {"spell": sp})
	elif spell_view == "rituals":
		b = K.P(t.roll_btn, K.L("Ritual", t.fb, 14, t.accent, HORIZONTAL_ALIGNMENT_CENTER), [8, 6, 8, 6])
		K.on_tap(b, _cast.bind(i, -1, true))
	else:
		var ready: bool = sp.prepared and Play.quick_level(ch, i) >= 0 and _no_material(str(sp.name), sp) == ""
		var spot := Control.new()  # the turn lock's lock goes here
		spot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b = K.P(t.roll_btn if ready else t.chip, K.HB(4, [spot, K.expand(_cast_label(str(sp.name), Play.plain_level(ch, i), t.accent if ready else t.text2))]), [8, 6, 8, 6])
		K.on_tap(b, _quick_cast.bind(i))
		_lockable(b, _cast_kind(sp), spot, 0, {"spell": sp})
	b.custom_minimum_size.x = 64 * K.S
	return b

# "Fireball, level 3" on two lines, the level always whole on the last one (the user's pick A, 2026-12-28:
# mockups/shots/app/cast-button-options.jpg). A long name wraps, so the row keeps room for its own.
func _cast_label(spell: String, lv: int, col: Color) -> Label:
	var l := K.wrap_at(K.L(spell + (",\nlevel %d" % lv if lv > 0 else ""), t.fb, 13, col, HORIZONTAL_ALIGNMENT_CENTER, {"wrap": true, "spacing": -2}), 104)
	l.name = "CastWords"
	return l

# The row's Cast: the spell's own slot level only. When those are spent it asks, as the rail and the
# turn strip do (the UI audit #10, the user's pick B, 2026-12-20: mockups/shots/app/ui-audit-10-cast-
# no-slot.jpg): "No level 1 slots left. Cast it with a higher slot?" with the two lowest left. Before,
# it opened the spell to find a higher level there (casting Magic Missile had kept taking level 2
# and 3 slots by itself: a higher slot is still picked on purpose).
func _quick_cast(i: int) -> void:
	if _ready_out(s.spells[i]):
		_cast(i, -1)
		return
	var lv := Play.quick_level(ch, i)
	if not s.spells[i].prepared or lv >= 0:
		_cast(i, lv if lv > 0 and ch.spells[i].get("uses") == null else -1)
		return
	_higher_slot_ask(i, false)

# The row opened in place: facts, the start of the description, Cast at each slot level.
func _spell_open(i: int) -> Control:
	var sp: Dictionary = s.spells[i]
	var v := K.VB(8, [_spell_row(i, true)])
	var facts := []
	for f in [sp.computed.get("areaText", ""), sp.get("school"), str(sp.get("components", "")).split(" (")[0], sp.get("duration"), sp.get("source")]:
		if U.truthy(f):
			facts.append(str(f))
	v.add_child(K.L(" · ".join(facts), t.fb, 12, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	var desc := plain(sp.get("description"))
	v.add_child(K.L(desc.left(200) + ("…" if desc.length() > 200 else ""), t.fb, 13, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	# What it needs, and what you have for it, when the table asks (core/materials.gd).
	var mats: Array = Materials.lines(ch, sp)
	if mats.size():
		var mv0 := K.VB(1)
		mv0.name = "SpellMaterials"
		for x in mats:
			mv0.add_child(K.L(str(x[0]), t.fb, 13, {"need": t.text2, "ok": t.success, "no": t.danger}[x[1]], HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
		v.add_child(mv0)
	var mat_ok: bool = _no_material(str(sp.name), sp) == ""
	# Not in the free rules: the player types in what it does (the user's pick A, 2026-12-08,
	# mockups/shots/app/spell-gaps-options.png); typed in before: they can change it.
	# A mark spell you concentrate on: who it's on, and Move the mark (when it drops: a bonus action).
	if "mark" in SrdSpells.tags(ch, str(sp.name)) and Play.concentration(ch) == str(sp.name):
		var mk := SrdSpells.mark_of(ch, str(sp.name))
		# "Mark someone", as the concentration line says it (the UI audit's names, row 7; it said
		# "Pick who it's on").
		var mv := K.P({"fill": Color(0, 0, 0, 0), "radius": 12, "border": t.accent, "bw": 1.2}, K.L("Move the mark" if not mk.is_empty() else "Mark someone", t.fb, 14, t.accent), [10, 6, 10, 6])
		K.on_tap(mv, move_mark)
		v.add_child(K.HB(10, [K.expand(K.L(("Marked: " + str(mk.name)) if not mk.is_empty() else "Nobody marked yet", t.fb, 14, t.text)), K.center_v(mv)]))
	var srd := str(ch.spells[i].get("srd", "-"))
	if ch.spells[i].get("fill") is Dictionary:
		var fv := FillIn.view_of(ch, "spell", sp)
		v.add_child(FillCard.uses(t, fv.chips, fv.site, fv.read))
	if srd in ["", "mine"]:
		var add := K.P({"fill": Color(0, 0, 0, 0), "radius": 12, "border": t.accent, "bw": 1.5},
			K.L("+ Add what it does" if srd == "" else "Change what it does", t.fb, 15, t.accent, HORIZONTAL_ALIGNMENT_CENTER), [10, 8, 10, 8])
		K.on_tap(add, _spell_basics.bind(i))
		v.add_child(add)
		# Not in the free rules and not filled in yet: the wizard can look it up (the user, 2026-12-12).
		if srd == "" and not (ch.spells[i].get("fill") is Dictionary):
			v.add_child(K.HB(0, [_fill_pill("spell", str(sp.name), ""), K.expand(Control.new())]))
	var meta_v := _meta_box(i)
	if meta_v != null:
		v.add_child(meta_v)
	# A level a row, as wide as the card: "Fireball, level 4", what it does there and the slots left (the user's
	# pick A, 2026-12-28: mockups/shots/app/cast-button-options.jpg). The one the plain Cast uses is filled.
	var hb := K.flow(8)
	var lvs := K.VB(6)
	lvs.name = "CastLevels"
	var plain_lv := Play.quick_level(ch, i)
	# Spent levels are left out (a rest brings them back), unless "show spent" was tapped.
	var spent := 0
	for o in Play.cast_options(ch, i):
		if o.left == 0 and not show_spent:
			spent += 1
			continue
		var can: bool = o.left > 0 and sp.prepared and mat_ok
		var main: bool = can and o.level == plain_lv
		if main:
			plain_lv = -1  # (pact slots at the same level: one filled row)
		var dice := upcast_note(sp, o.level)
		if dice == "":
			dice = _dice_at(sp, o.level) if sp.computed.damage != null and _upcast_known(sp, o.level) else ""
		var ink: Color = t.bg.fill2 if main else t.accent if can else t.text2
		var info := " · ".join([dice, "%d%s left" % [o.left, " pact" if o.pact else ""]].filter(func(x): return x != ""))
		var b := K.P({"fill": t.accent if main else Color(0, 0, 0, 0), "radius": 12, "border": Color(t.accent, 1.0 if can else 0.3), "bw": 1.2},
			K.HB(8, [K.expand(K.L(Play.cast_words(str(sp.name), o.level), t.fb, 15, ink, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})),
				K.center_v(K.L(info, t.fb, 13, ink if main else t.text2, HORIZONTAL_ALIGNMENT_RIGHT))]), [14, 9, 14, 9])
		b.name = "CastLv%d%s" % [o.level, "Pact" if o.pact else ""]
		K.on_tap(b, _cast_meta.bind(i, o.level, o.pact))
		lvs.add_child(b)
	if lvs.get_child_count():
		v.add_child(lvs)
	else:
		lvs.free()
	if _meta_picks(sp).size() and Play.cast_options(ch, i).is_empty():  # a cantrip, or a spell with uses of its own: no level to tap
		var mb := K.P(t.roll_btn, K.L(Play.cast_words(str(sp.name), Play.plain_level(ch, i)), t.fb, 14, t.accent, HORIZONTAL_ALIGNMENT_CENTER), [14, 8, 14, 8])
		mb.name = "MetaCast"
		K.on_tap(mb, _cast_meta.bind(i, -1))
		hb.add_child(mb)
	if Play.can_ritual(ch, i):
		var rb := K.P(t.roll_btn, K.VB(0, [K.L("Ritual", t.fb, 13, t.accent, HORIZONTAL_ALIGNMENT_CENTER),
			K.L("no slot", t.fn, 12, t.text2, HORIZONTAL_ALIGNMENT_CENTER)]), [10, 5, 10, 5])
		K.on_tap(rb, _cast.bind(i, -1, true))
		hb.add_child(rb)
	var free: bool = Play.circle_free(ch, sp) and sp.prepared and mat_ok
	if free:  # a 2024 Land druid's Natural Recovery, as Ritual above
		var fb := K.P(t.roll_btn, K.VB(0, [K.L("Free", t.fb, 13, t.accent, HORIZONTAL_ALIGNMENT_CENTER),
			K.L("no slot", t.fn, 12, t.text2, HORIZONTAL_ALIGNMENT_CENTER)]), [10, 5, 10, 5])
		fb.name = "CircleFree"
		K.on_tap(fb, _cast_meta.bind(i, 0))
		hb.add_child(fb)
	var note: Control = null  # under the level buttons when the spell's own slots are spent
	if not free and sp.prepared and Play.quick_level(ch, i) < 0:
		var higher := false
		for o in Play.cast_options(ch, i):
			higher = higher or (o.level > int(sp.level) and o.left > 0)
		note = K.L("No level %d slots left. Tap a higher level to cast it with a bigger slot." % int(sp.level) if higher else "No slots left. A rest brings them back.",
			t.fb, 13, t.danger, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})
	var dw := SrdSpells.damage_when(ch, str(sp.name)) if sp.computed.damage != null else ""
	if dw != "" and (dw != "again" or Play.concentration(ch) == str(sp.name) or str(sp.name) in SrdSpells.later_on(ch)):
		# Its damage comes later or in a rare case: rolled when it happens (roll_later). Again (Call
		# Lightning): only while you hold it.
		var lv := maxi(int(ch.spells[i].get("castAt", 0)), int(sp.level))
		var db := K.P(t.roll_btn, K.VB(0, [K.L("Damage", t.fb, 13, t.accent, HORIZONTAL_ALIGNMENT_CENTER),
			K.L(str(SrdSpells.second_of(ch, str(sp.name), lv, SrdSpells.grown(ch) + 1).get("dice", _dice_at(_as_cast(i), lv, _once_left(i)))), t.fn, 12, t.text2, HORIZONTAL_ALIGNMENT_CENTER)]), [10, 5, 10, 5])
		K.on_tap(db, roll_later.bind(i))
		hb.add_child(db)
	var more := K.P({"fill": Color(0, 0, 0, 0), "radius": 10}, K.L("More", t.fb, 14, t.accent), [8, 10, 8, 10])
	K.on_tap(more, _spell_read.bind(i))
	hb.add_child(more)
	if SpellList.removable(ch, i):
		var rm := K.P({"fill": Color(0, 0, 0, 0), "radius": 10}, K.L("Remove", t.fb, 13, t.text2), [6, 10, 6, 10])
		K.on_tap(rm, _remove_spell.bind(i))
		hb.add_child(rm)
	if spent > 0 or show_spent:
		var sw := K.P({"fill": Color(0, 0, 0, 0), "radius": 10}, K.L("Hide spent" if show_spent else "Spent (%d)" % spent, t.fb, 13, t.text2), [6, 10, 6, 10])
		K.on_tap(sw, func():
			show_spent = not show_spent
			rebuild())
		hb.add_child(sw)
	v.add_child(hb)
	if note:
		v.add_child(note)
	return K.P({"fill": Color(t.accent, 0.07), "radius": 10, "border": Color(t.accent, 0.35), "bw": 1.0}, v, [8, 6, 8, 8])

# Take a spell off: learned by mistake, or swapped at a level-up. One from D&D Beyond comes back
# with a Refresh while D&D Beyond still has it.
func _remove_spell(i: int) -> void:
	var sp: Dictionary = ch.spells[i]
	var from_ddb: bool = not (sp.get("added") is Dictionary) and Refresh.can_refresh(ch)
	var where := "your spellbook" if str(sp.get("source", "")) == "Wizard" and int(U.num(sp.get("level"))) > 0 else "your spells"
	_info_sheet("Remove %s?" % sp.name, t.danger, "It comes off %s.%s" % [where, " D&D Beyond still has it, so a Refresh brings it back: remove it there too." if from_ddb else ""],
		[["Remove", t.danger, func():
			open_spell = -1
			SpellList.remove(ch, i)
			_changed()], ["Keep it", t.text, func(): pass]])

func _open_spell(i: int) -> void:
	if i != open_spell:
		show_spent = false  # each spell opens with its spent levels hidden
	open_spell = i
	rebuild()

func _toggle_prepared(i: int) -> void:
	Play.set_prepared(ch, i, not ch.spells[i].get("prepared", false))
	_changed()

# Which one thing a Restoration ends on this one: what they have now is first and says so (your own sheet;
# another's from the fight, where everyone sees the conditions). "" when it's closed: nothing cast.
func _ask_ends(name: String, picks: Array, to: Dictionary) -> String:
	var net = _table()
	var has := []
	if str(to.get("kind", "me")) == "me":
		has = Play.conditions(ch).duplicate()
		if Play.exhaustion(ch) > 0:
			has.append(LayHands.TIRED)
		if Play.hp_cuts(ch).size():
			has.append(LayHands.LOWERED)
	elif net != null and net.in_fight():
		has = load("res://core/attack_mode.gd").names(load("res://core/fight.gd").entry(net.fight, str(to.get("tk", {}).get("id", ""))).get("conds", []))
		if "Exhaustion" in has:
			has.append(LayHands.TIRED)
	var words := {}
	for p in picks:
		var said := str(p).substr(0, 1).to_upper() + str(p).substr(1)
		words[p] = said + (" · on now" if p in has else "")
	var first := picks.filter(func(p): return p in has)
	return await _ask_type(name, first + picks.filter(func(p): return not p in has), "", words, "what does it end?",
		"One of these, on %s. A tap casts it." % ("you" if str(to.get("kind", "me")) == "me" else str(to.get("name", "them"))))

# "Chromatic Orb · which type?": a chip each, the last one first; a tap answers ("" when closed). A redraw of the
# sheet (a hit, a heal, an aura from the table) takes its pop-ups away: this one comes back.
func _ask_type(name: String, picks: Array, last: String, words := {}, ask := "which type?", hint := "Your last pick first. A tap rolls it.") -> String:
	var hold: Node = HoldTurn.start(self)  # (an attack or a spell waits on it)
	var got := await _ask_type_up(name, picks, last, words, ask, hint)
	HoldTurn.let_go(hold)
	_tap_now()
	return got

func _ask_type_up(name: String, picks: Array, last: String, words: Dictionary, ask: String, hint: String) -> String:
	await _dice_wait()  # (Divine Smite's question: the hit seen first)
	var got := {"t": "", "again": true}
	while got.again:
		got.again = false
		await _ask_type_once(name, picks, last, words, ask, hint, got)
		if got.again:
			if not is_inside_tree():
				break  # the sheet itself went (a phone turned: _carry)
			await get_tree().process_frame
			if not is_inside_tree():
				break
	return got.t

func _ask_type_once(name: String, picks: Array, last: String, words: Dictionary, ask: String, hint: String, got: Dictionary) -> void:
	var order := picks.duplicate()
	if last in order:
		order.erase(last)
		order.push_front(last)
	var v := K.VB(10, [K.L("%s · %s" % [name, ask], t.fh, 20, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})])
	var flow := K.flow(8)
	v.add_child(flow)
	v.add_child(K.L(hint, t.fb, 13, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	var holder := _sheet(v)
	for p in order:
		var c := K.P({"fill": Color(0, 0, 0, 0), "radius": 16}, K.L(str(words.get(p, str(p).capitalize())), t.fb, 16, t.text), [14, 8, 14, 8])
		c.add_theme_stylebox_override("panel", _chip_box(p == last))
		K.on_tap(c, func():
			got.t = str(p)
			holder.queue_free())
		flow.add_child(c)
	holder.tree_exiting.connect(func(): got.again = not holder.is_queued_for_deletion())  # closed by nobody: its layer went
	await holder.tree_exited

# The fight's end ended these (the user, 2026-12-09); a spell may last longer by the rules.
func _fight_end_info() -> void:
	var net = _table()
	var names: Array = net.fight_end_kept() if net != null else []
	if names.is_empty():
		return
	var said := ", ".join(names.slice(0, names.size() - 1)) + " and " + str(names[-1]) if names.size() > 1 else str(names[0])
	_info_sheet("Ended with the fight", t.text2, "%s ended when the fight did. If one goes on (Hunter's Mark can last an hour), Keep them puts them all back." % said,
		[["Keep them", t.accent, func(): net.undo_fight_end()], ["OK", t.text, func():
			net.fight_end_forget()
			_changed_quiet()]])

func _later_info(n: String) -> void:
	var i := _spell_at(n)
	var dice := ""
	if i >= 0 and s.spells[i].computed.damage != null:
		var lv := maxi(int(ch.spells[i].get("castAt", 0)), int(s.spells[i].level))
		dice = ("%s %s" % [SrdSpells.grown_dice(n, _dice_at(_as_cast(i), lv, _once_left(i)), _grown_turns(n)), str(U.orv(s.spells[i].computed.damage.get("type"), "")).to_lower()]).strip_edges()
	var sec := SrdSpells.second_of(ch, n, int(ch.spells[i].get("castAt", 0))) if i >= 0 else {}
	if not sec.is_empty():
		dice = _second_dice(s.spells[i], sec)
	var btns := []
	if i >= 0:
		btns.append(["Roll the damage", dmg_col(), roll_later.bind(i)])
	btns.append(["It's over", t.danger, func():
		SrdSpells.end_later(ch, n)
		_changed()])
	btns.append(["Not now", t.text, func(): pass])
	_info_sheet(n, dmg_col(), "Its damage%s comes %s. When it's needed, roll it here and report it to the DM.%s It stays here until %syou say it's over, or a long rest." % [" (%s)" % dice if dice != "" else "",
		str(sec.get("say", "when it's triggered")), (" %s." % _cap(str(sec.then))) if sec.has("then") else "", "it's rolled, " if sec.get("once", false) else ""]
		+ (" It has dealt %d of the %d it can." % [_dealt(n), int(SrdSpells.GONE_AT[n])] if SrdSpells.GONE_AT.has(n) else ""), btns)

# What a spell on the status row has dealt since it was cast, by the hits the DM's device settled (Guardian of
# Faith: SrdSpells.GONE_AT), and whether that's all it can.
func _dealt(n: String) -> int:
	var net = _table()
	var since := U.num(U.dg(U.dg(U.dg(ch, "state"), "later"), n).get("at", 0))
	var sum := 0
	for e in net.combat_log if net != null and net.role != "" else []:
		if e is Dictionary and str(e.get("k", "")) == "hit" and str(e.get("by_dev", "")) == str(net.my_id()) and str(e.get("from", "")).begins_with(n + " (") \
				and not e.get("undone", false) and U.num(e.get("at", 0)) >= since:
			sum += int(U.num(e.get("taken", 0)))
	return sum

func _all_dealt(n: String) -> bool:
	return SrdSpells.GONE_AT.has(n) and _dealt(n) >= int(SrdSpells.GONE_AT[n])

func _lasting_info(n: String) -> void:
	var rd := SrdSpells.rider_of(ch, n)
	_info_sheet(n, FX_COL, ("Your weapon hits deal an extra %s%s. " % [rd.dice, (" " + str(rd.type)) if rd.get("type") != null else ""] if not rd.is_empty() else "")
		+ "On for its duration (a minute: 10 rounds), or until you end it.", [["End it", t.danger, func():
			SrdSpells.end_lasting(ch, n)
			_changed()], ["Keep it", t.text, func(): pass]])

# ---------- a spell the free rules haven't got: what it does, typed in ----------

const DMG_TYPES := ["acid", "bludgeoning", "cold", "fire", "force", "lightning", "necrotic", "piercing", "poison", "psychic", "radiant", "slashing", "thunder"]

# A row of chips to pick one (or none) from: pick holds the value under `key`.
func _pick_row(opts: Array, pick: Dictionary, key: String) -> HFlowContainer:
	var flow := K.flow()
	var chips := []
	for o in opts:  # [label, value]
		var c := K.P({"fill": Color(t.accent, 0.0), "radius": 14, "border": t.text2, "bw": 1.2}, K.L(str(o[0]), t.fb, 13, t.text2), [10, 4, 10, 4])
		chips.append([c, o[1]])
		flow.add_child(c)
	var paint := func():
		for x in chips:
			x[0].add_theme_stylebox_override("panel", _chip_box(pick.get(key) == x[1]))
	for x in chips:
		K.on_tap(x[0], func():
			pick[key] = x[1]
			paint.call())
	paint.call()
	return flow

# A text box in the theme: the sheet's fill, a quiet edge, gold when typing in it.
func _edit_style(le: LineEdit) -> void:
	K.field(le, t, 15, 8)

func _chip_box(on: bool) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(t.accent, 0.22) if on else Color(0, 0, 0, 0)
	sb.border_color = t.accent if on else Color(t.text2, 0.6)
	sb.set_border_width_all(int(1.5 * K.S))
	sb.set_corner_radius_all(int(14 * K.S))
	return sb

func _spell_basics(i: int) -> void:
	var sp: Dictionary = ch.spells[i]
	var dm = sp.get("damage")
	var rd0 = sp.get("rider")
	if rd0 is Dictionary:
		dm = rd0  # a rider's dice are shown as its damage
	var pick := {"type": dm.get("type") if dm is Dictionary else null, "save": sp.get("save"), "attack": sp.get("attack"), "all": true,
		"rider": rd0 is Dictionary, "mark": "mark" in (sp.get("inApp", []) if sp.get("inApp") is Array else [])}
	var edit := func(text: String, hint: String) -> LineEdit:
		var le := LineEdit.new()
		le.text = text
		le.placeholder_text = hint
		le.add_theme_font_override("font", t.fb)
		le.add_theme_font_size_override("font_size", int(15 * K.S))
		le.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_edit_style(le)
		return le
	var dice: LineEdit = edit.call(str(dm.get("dice", "")) if dm is Dictionary else "", "Damage dice, e.g. 1d6")
	var heal: LineEdit = edit.call(str(sp.get("healing", "")) if sp.get("healing") != null else "", "Healing dice, if it heals")
	var plain_note := plain(sp.get("description")).replace("Typed in by you: the free rules haven't got this spell.", "").replace(SrdSpells.NOT_FREE, "").strip_edges()
	var note: LineEdit = edit.call(plain_note, "A short note: what it does")
	var lab := func(x: String) -> Control: return K.L(x, t.fb, 13, t.text2)
	var v := K.VB(8)
	v.add_child(K.L("%s: what it does" % sp.name, t.fh, 20, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	v.add_child(K.L("The free rules haven't got it, so the app needs you: at least its damage dice.", t.fb, 13, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	v.add_child(dice)
	v.add_child(lab.call("Damage type"))
	v.add_child(_pick_row([["None", null]] + DMG_TYPES.map(func(x): return [x.capitalize(), x]), pick, "type"))
	v.add_child(lab.call("Save"))
	v.add_child(_pick_row([["None", null], ["STR", "str"], ["DEX", "dex"], ["CON", "con"], ["INT", "int"], ["WIS", "wis"], ["CHA", "cha"]], pick, "save"))
	v.add_child(lab.call("Spell attack"))
	v.add_child(_pick_row([["None", null], ["Melee", "melee"], ["Ranged", "ranged"]], pick, "attack"))
	v.add_child(lab.call("In the app (Hunter's Mark, Ensnaring Strike…)"))
	v.add_child(_pick_row([["A roll of its own", false], ["Adds its dice to my weapon hits", true]], pick, "rider"))
	v.add_child(_pick_row([["On anyone I hit", false], ["Only on one creature I mark", true]], pick, "mark"))
	v.add_child(heal)
	v.add_child(note)
	v.add_child(_pick_row([["For all my characters (this device)", true], ["Only this one", false]], pick, "all"))
	var err := K.L("", t.fb, 13, t.danger, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})
	v.add_child(err)
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	K.slim_scrollbar(sc, t)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var outer := K.VB(10, [sc])
	sc.add_child(v)
	sc.custom_minimum_size.y = minf(560.0, size.y / K.S * 0.62) * K.S
	var row := K.HB(10)
	outer.add_child(row)
	var holder := _sheet(outer)
	var dice_ok := func(x: String) -> bool:
		return x == "" or RegEx.create_from_string("^\\d+d\\d+\\s*([+-]\\s*\\d+)?$").search(x) != null
	row.add_child(_button("Cancel", t.roll_btn, t.text2, holder.queue_free))
	row.add_child(_button("Save", t.roll_btn, t.accent, func():
		var d := dice.text.strip_edges().replace(" ", "")
		var h := heal.text.strip_edges().replace(" ", "")
		if not dice_ok.call(d) or not dice_ok.call(h):
			err.text = "Dice like 1d6, 2d8 or 1d4+1, please."
			return
		if d == "" and h == "" and pick.save == null and pick.attack == null:
			err.text = "At least its damage dice (or healing, a save or an attack)."
			return
		var e := {"name": str(sp.name), "dice": d, "type": pick.type if d != "" else null, "save": pick.save, "attack": pick.attack, "healing": h, "note": note.text.strip_edges(),
			"rider": pick.rider and d != "", "mark": pick.rider and pick.mark}
		e["own"] = SrdSpells.still_own(ch.spells[i], e)  # what the wizard filled in beyond the form, where it still fits
		e["t"] = int(Time.get_unix_time_from_system())
		SrdSpells.apply_mine(ch.spells[i], e)
		if pick.all:
			SrdSpells.save_mine(e)
		holder.queue_free()
		_changed()))

static func dice_at(sp: Dictionary, base: String, lv: int) -> String:
	return SrdSpells.dice_at(sp, base, lv)

# A spell's second damage part (core/srd_spells.gd plus_of: Ice Storm's cold) with a slot of level lv:
# its own steps, if any (2024 Flame Strike's radiant grows too; 2014's, the fire only).
static func plus_dice(sp: Dictionary, pl: Dictionary, lv: int) -> String:
	return dice_at({"level": sp.get("level"), "damage": pl}, str(pl.get("dice", "")), lv)

# What a higher slot adds when it isn't extra damage dice: Magic Missile's darts.
const MULTI := SrdSpells.MULTI

static func upcast_note(sp: Dictionary, lv: int) -> String:
	var m = MULTI.get(str(sp.get("name", "")))
	return "%d %s" % [darts(sp, lv), m[1]] if m != null else ""

static func darts(sp: Dictionary, lv: int) -> int:
	return SrdSpells.darts(sp, lv)

# The damage at slot lv is known: the spell's own level, or it adds dice per level.
func _upcast_known(sp: Dictionary, lv: int) -> bool:
	var sl = U.dg(sp, "damage").get("slots")
	return lv <= int(sp.level) or str(U.dg(sp, "damage").get("scaling", "")) != "slot-level" or not U.ag(U.dg(sp, "damage"), "steps").is_empty() or (sl is Dictionary and sl.has(str(lv)))

# once: with what's added to one damage roll of the spell (core/class_play.gd spell_more), unless this roll isn't it.
func _dice_at(sp: Dictionary, lv: int, once := true) -> String:
	var dm: Dictionary = sp.computed.damage
	var add := int(dm.bonus)
	# "1d8 + your spellcasting ability modifier" (Spiritual Weapon): the modifier, when the sheet
	# hasn't already added it.
	# (The wizard's add_modifier: on top of any other bonus, and of a number its dice have.)
	if (add == 0 or sp.get("addMod", false) == true) and SrdSpells.adds_mod(sp):
		add += int(s.abilities.get(str(sp.computed.get("ability", "")), {}).get("mod", 0))
	if once:
		add += int(dm.get("once", 0))
	if str(sp.name) == "Call Lightning" and ch.spells.any(func(x): return str(x.get("name", "")) == "Call Lightning" and x.get("storm", false)):
		lv += 1  # in a storm: 1d10 more, as a slot level adds
	return dice_at(sp, SrdSpells.with_plus(str(dm.dice), add), lv)

# The type is this one now (Chromatic Orb's pick): Elemental Affinity goes with it or not.
func _once_for(sp: Dictionary, typ: String) -> void:
	var more := ClassPlay.spell_more(ch, sp, typ, s.abilities)
	sp.computed.damage["once"] = int(more.get("n", 0))
	sp.computed.damage["onceWhy"] = str(more.get("why", ""))

# The spell at i as it was last cast: a type picked then (Dragon's Breath's fire, Fire Shield's chill) decides
# whether Elemental Affinity goes with its later damage (the review, 2026-12-25). A copy: the sheet's own stays.
func _as_cast(i: int) -> Dictionary:
	var sp: Dictionary = (s.spells[i] as Dictionary).duplicate(true)
	var last := str(ch.spells[i].get("lastType", "")) if i < U.ag(ch, "spells").size() else ""
	if last != "" and sp.computed.damage != null:
		_once_for(sp, last)
	var into := U.ag(ch.spells[i], "castType") if i < U.ag(ch, "spells").size() else []  # Transmuted Spell, as it was cast
	if into.size() == 2 and sp.computed.damage != null and str(sp.computed.damage.get("type", "")).to_lower() == str(into[0]):
		sp.computed.damage["type"] = str(into[1])
		_once_for(sp, str(into[1]))
	return sp

# That one damage roll is made: the same casting's later ones go without (roll_later). A new casting starts again.
func _once_used_up(i: int, sp: Dictionary) -> void:
	i = _spell_again(i, sp)
	if i >= 0 and int(sp.computed.damage.get("once", 0)) > 0:
		ch.spells[i]["onceUsed"] = true

# Damage of a type of its own (Ice Knife's burst, the Arcane Hand's crush): its dice, with what's added to one damage
# roll of the spell when that's still to come. Asked just before it's rolled.
func _second_more(i: int, sp: Dictionary, typ: String, dice: String) -> String:
	var n := int(ClassPlay.spell_more(ch, sp, typ, s.abilities).get("n", 0)) if _once_left(i) else 0
	if n > 0 and i >= 0:
		ch.spells[i]["onceUsed"] = true
	return SrdSpells.with_plus(dice, n)

func _once_left(i: int) -> bool:
	return i < 0 or i >= ch.spells.size() or ch.spells[i].get("onceUsed", false) != true

# Concentrating on a spell just cast with a slot of level lv: the line that says so, "" when it needs none.
# One that needs none but takes a minute or more to cast (a ritual too) still ends the spell held.
func _concentrate_on(sp: Dictionary, lv: int, ritual := false) -> String:
	if not sp.get("concentration") or SrdSpells.no_conc(ch, str(sp.name), lv) != "":
		if Play.concentration(ch) == "" or not Play.long_cast(sp, ritual):
			return ""
		return "%s ends: so long a casting takes your concentration" % Play.end_concentration(ch)
	if Play.concentration(ch) == str(sp.name):
		ItemPlay.end_spell(ch, str(sp.name), "")  # the last casting's copy on you ends too (cast on you again: it's put back)
		var netr = _table()
		if netr != null and netr.role != "":
			netr.conc_recast(str(sp.name))  # Haste on another friend: off the first one
	var was := Play.concentrate(ch, str(sp.name), _fight_id(), lv)
	return "Concentrating on %s%s" % [sp.name, " (%s ends)" % was if was != "" else ""]

# Cast: spend the slot or use, then show the attack and damage rolls.
# The spell at i again after a wait (Antigravity's read, 2026-12-13): a spell added or removed while
# a cast waits on the player (Add a spell, an item's spell ending, a Refresh) moves the others, and a
# cast that kept its number would spend or mark another (a wand's charge, its lastType). The same
# spell: its name, its class and its item (sp: the computed copy, as s.spells[i] was); -1 when gone.
func _spell_again(i: int, sp: Dictionary) -> int:
	var key := _spell_key(sp)
	var list := U.ag(ch, "spells")
	if i >= 0 and i < list.size() and _spell_key(list[i]) == key:
		return i
	for j in list.size():
		if _spell_key(list[j]) == key:
			return j
	return -1

static func _spell_key(x) -> String:
	if not (x is Dictionary):
		return ""
	var it = x.get("item")
	return "%s|%s|%s" % [str(x.get("name", "")), str(x.get("source", "")), str(it.get("key", "")) if it is Dictionary else ""]

# quick: with Quickened Spell (Metamagic; Duet's SRD gaps, 2026-12-20, #15; the owner's design, from the
# turn's Bonus list, ui/turn_ui.gd): an action spell cast as the bonus action for 2 sorcery points,
# spent with its slot (and given back with it, Play.unspend), the action left free.
# pact: with the Pact Magic slot of that level (Play.cast).
# meta: the Metamagic options on it (core/metamagic.gd), tapped in the opened spell (_cast_meta).
# A ritual in the middle of a fight: 10 minutes more than the spell, with concentration all the while (SRD 5.1 pages
# 101 and 102, 5.2 pages 104 and 105). Asked first; the DM may have a reason (the fight's as good as over).
func _ritual_now(sp: Dictionary) -> bool:
	var net = _table()
	if net == null or not net.in_fight() or net.my_entry().is_empty():
		return true
	return await _ask_type("%s, a ritual" % str(sp.name), ["cast", "no"], "", {"cast": "Cast it anyway", "no": "Not now"}, "in a fight?",
		"It takes 10 minutes longer than the spell: 100 rounds, and your concentration all the while.") == "cast"

# A reaction spell (Counterspell, Feather Fall, Shield) with the reaction spent: "you can't take another one until the
# start of your next turn" (both years). Asked, not refused: the mark may be a slip, or the DM's word (Duet, 2027-01-02, 1).
func _react_again(sp: Dictionary) -> bool:
	var net = _table()
	if net == null or _cast_kind(sp) != "reaction" or not net.reaction_spent():
		return true
	return await _ask_type(str(sp.name), ["cast", "no"], "", {"cast": "Cast anyway", "no": "Not now"}, "your reaction is used",
		"It's one a round, back as your next turn starts.") == "cast"

# The dice a spell with no to-hit rolls as it's cast (its damage, its healing, Sleep's hit points), known before its slot
# goes: {title, dice, plus, note}, or {} when none, or its to-hit asks first. As _cast rolls them.
func _first_roll(i: int, sp: Dictionary, at_level: int, when: String, sc: Dictionary, heal_to: Array) -> Dictionary:
	var lv := maxi(_cast_level(i, at_level), int(U.num(sp.get("level"))))
	var title := ""
	var expr := ""
	var note := ""
	if sp.computed.damage != null:
		if sp.get("attack") != null or not when in ["", "again"]:
			return {}
		if str(sp.name) == "Prismatic Spray":
			return {"title": "%s: which ray hits" % sp.name, "dice": "1d8", "plus": 0, "note": ""}
		if upcast_note(sp, lv) != "":
			title = "%s: %d %s" % [sp.name, darts(sp, lv), MULTI[sp.name][1]]
			expr = _dice_at(sp, int(sp.level), false)
			note = "Each one rolls its own"
		else:
			title = "%s damage" % sp.name
			expr = _dice_at(sp, lv)
			if str(sp.name) == "Divine Smite" and (_aim_type().to_lower().contains("undead") or _aim_type().to_lower().contains("fiend")):
				expr = "%dd8" % Play.smite_d8(ch, maxi(lv, 1), true)
			if smite_spell(sp) and _hit_was_crit():
				expr = crit_dice(expr)
				note = "A critical hit: the dice twice"
	elif heal_to.size() or HealTo.spell_expr(ch, sp, -1, s.abilities) != "":
		expr = HealTo.spell_expr(ch, sp, lv, s.abilities)
		title = "%s healing" % sp.name
		if HealTo.life(ch, lv if int(U.num(sp.get("level"))) > 0 else 0, true).most:
			return {}
	elif str(sc.get("pool", "")) != "":
		expr = HpPool.dice(str(sc.pool), str(sc.get("pool_up", "")), lv - int(sp.level))
		title = "%s: the hit points it can affect" % sp.name
	var one := _dice_plus(expr)
	if not RegEx.create_from_string("^\\s*\\d+d\\d+$").search(str(one[0])):
		return {}
	return {"title": title, "dice": str(one[0]).strip_edges(), "plus": int(one[1]), "note": note}

func _cast(i: int, at_level: int, ritual := false, quick := false, pact := false, meta := []) -> void:
	if i < 0 or i >= s.spells.size():
		return
	var sp: Dictionary = s.spells[i]
	var again := func():  # after a question about its materials
		var j := _spell_again(i, sp)
		if j >= 0:
			await _cast(j, at_level, ritual, quick, pact, meta)
	if ritual:
		# A ritual is a casting too: not while raging or in a beast's shape, and its material's needed (Find
		# Familiar's incense), nor while Stunned or down, nor on someone else's turn.
		if _blocked("cast", 0, {"ritual": true}) or _no_casting(str(sp.name), sp, again) or not await _ritual_now(sp) or not await _worth_ok(sp):
			return
		i = _spell_again(i, sp)
		if i < 0:
			return
		var veil_r := await _veil_ask(sp, int(sp.level)) if Veils.kind(str(sp.name)) != "" else {}
		i = _spell_again(i, sp)
		if veil_r.has("cancel") or i < 0:
			return
		var used_up: Array = Materials.take(ch, sp)
		Metamagic.extend(ch, str(sp.name), false)  # (cast with Extended Spell before: this one lasts as written)
		var rl := ["No slot spent. It takes 10 minutes longer to cast (%s + 10 minutes).%s" % [sp.castingTime,
			(" Used up: %s." % Materials.words(used_up)) if used_up.size() else ""]]
		# It's concentrated on as when it's cast with a slot (both years: only the time and the slot differ;
		# Duet, 2026-12-23: Silence and Detect Magic weren't).
		var held := _concentrate_on(sp, int(sp.level), true)
		if held != "":
			rl.append(held + ".")
		for x in _veil_send(sp, veil_r):
			rl.append(str(x[0]) + ".")
		# Its damage comes later (Forbiddance): on the status row, as from a slot.
		var rlater: bool = sp.computed.damage != null and SrdSpells.damage_when(ch, str(sp.name)) == "later"
		if rlater:
			ch.spells[i]["castAt"] = int(sp.level)
			ch.spells[i].erase("lastType")  # its type (Forbiddance) is this casting's: asked as it's rolled
			if Play.concentration(ch) != str(sp.name):
				SrdSpells.start_later(ch, str(sp.name))
		var gives := _cast_ends(sp)
		rl.append_array(gives.map(func(x): return str(x[0]) + "."))
		if used_up.size() or held != "" or rlater or gives.size():
			_changed()  # saved, then the sheet drawn again: before the message, which it would take away
		_toast(sp.name + " · ritual", " ".join(rl), "")
		if SrdSpells.DCS.has(str(sp.name)):
			await _own_save(sp)
		return
	var plain_sp := sp
	var lit_meta: bool = meta.size() > 0
	if lit_meta:
		var no := _meta_no(i, meta, _cast_level(i, at_level)) if not _ready_out(sp) else "You cast it as you readied it: Metamagic goes on as a spell is cast."
		if no != "":
			_toast(sp.name, no, "")
			return
		quick = quick or "Quickened" in meta
		meta = meta.duplicate()
		plain_sp = sp
		sp = Metamagic.shaped(sp, meta)
	var twin24: bool = "Twinned" in meta and _rules() == "2024"  # one level higher, for one creature more
	var twin14: bool = "Twinned" in meta and not twin24  # the same spell on a second creature
	var twin_of := []  # [how many were picked, how many it takes without Twinned], where the app asks
	if not quick and _cast_kind(sp) == "cast" and _ready_wrong(str(sp.name), true, sp.get("item") is Dictionary):
		return
	var out: bool = not quick and _ready_out(sp)  # what you readied goes off: its slot is spent already
	if out:
		at_level = int(U.num(ch.state.get("concLevel", 0))) if int(U.num(ch.state.get("concLevel", 0))) > 0 else -1
	var Bn = load("res://core/bonus.gd")
	var qpts: Dictionary = Bn.sorcery(ch) if quick else {}
	if quick:
		if not Bn.quick_ok(sp):
			_toast("Quickened Spell", "Only a spell cast with 1 action can be quickened.", "")
			return
		if not _beam_attack(sp).is_empty():
			# (Eldritch Blast's beams go through the Attack's path, which knows no bonus action yet.)
			_toast("Quickened Spell", "Eldritch Blast's beams can't be quickened here yet: cast it with your action.", "")
			return
		var left := int(qpts.get("max", 0)) - int(qpts.get("used", 0))
		if qpts.is_empty() or left < int(Bn.QUICK_COST):
			_toast("Quickened Spell", "It takes %d sorcery points: you have %d. A long rest brings them back." % [int(Bn.QUICK_COST), maxi(0, left)], "")
			return
	# Eldritch Blast with two beams or more (level 5, 11, 17): the Attacks card's way, a beam a tap,
	# each its own roll, from the Spells tab and the turn's Cast too (Duet's SRD gaps, 2026-12-20, #2:
	# they made one beam and took the whole action).
	var beam_a := _beam_attack(sp)
	if not beam_a.is_empty():
		await rail_attack(beam_a)
		return
	if int(sp.level) > 0 and not sp.prepared:
		_toast(sp.name, "Not prepared. Prepare it in the spellbook first.", "")
		return
	var pw: bool = sp.get("power", false) == true  # an item's own power (core/item_spells.gd POWERS): aimed and sent as a spell, but none is cast
	if _blocked("bonus" if quick else _cast_kind(sp), 0, {"spell": sp if at_level != 0 else sp.merged({"usesSlot": false}, true), "quick": quick} if not pw and not out else {}):  # the one-spell rules too (core/fight.gd spell_block)
		return
	# (Subtle Spell isn't offered for a missing pouch on top of all it may have, or without a point left for it.)
	var full: bool = quick or (meta.size() > 0 and (meta.size() >= Metamagic.most(ch)
		or int(Metamagic.points(ch).get("left", 0)) <= Metamagic.cost_all(ch, meta, _cast_level(i, at_level))))
	if not pw and not out and _no_casting(str(sp.name), sp, again, full, "Subtle" in meta):
		return
	if not await _react_again(sp):
		return
	i = _spell_again(i, sp)
	if i < 0:
		return
	# Readied (the Ready action): cast off your turn, with your reaction.
	var rd: bool = out or not quick and _cast_kind(sp) == "cast" and _table() != null and not _table().lock_off and _table().readied()
	# A bead still held, or one that waits to be rolled: it goes off as this casting ends the last one's
	# concentration (both years), so it's rolled first, at its own slot and turns (the review of 2026-12-23:
	# the second casting took its place). Closed: nothing cast.
	if SrdSpells.GROWS.has(str(sp.name)) and sp.computed.damage != null and _bead_waits(str(sp.name)) and Play.can_cast(ch, i, at_level):
		await roll_later(i, true)
		if _bead_waits(str(sp.name)):
			return
		i = _spell_again(i, sp)
		if i < 0:
			return
	var many := 1 if out else await _how_many(i, sp, at_level)
	if many <= 0 or not (out or await _worth_ok(sp, many)):
		return
	i = _spell_again(i, sp)
	if i < 0:
		return
	if str(sp.name) == "True Strike" and _rules() == "2024":
		await _true_strike(sp, quick, rd, qpts)
		return
	# Produce Flame: the flame in your hand first. 2024: "you can take a Magic action to hurl fire", so nothing's hurled
	# by the cast (a bonus action); from Attacks, later. 2014: "When you cast this spell, or as an action on a later
	# turn": asked, and hurling it ends it.
	var hurled := false
	if str(sp.name) == "Produce Flame":
		if _rules() != "2024":
			var hw := await _ask_type(str(sp.name), ["hurl", "keep"], "", {"hurl": "Hurl it", "keep": "Keep it lit"}, "hurl it now?", "Hurled, it goes out. Kept, it's your light for 10 minutes, and your action hurls it later, from Attacks.")
			i = _spell_again(i, sp)
			if hw == "" or i < 0:
				return
			hurled = hw == "hurl"
		sp = sp.duplicate(true)
		if hurled:
			sp.computed.range = {"origin": "Ranged", "feet": SrdSpells.hurl_ft(ch) * (2 if "Distant" in meta else 1)}
		else:
			sp.computed.damage = null
			sp.attack = null
	# Arcane Hand (both years): "When you cast the spell and as a bonus action on your" later turns, any of its ways:
	# asked first; only the fist rolls to hit (the others: _hand_form, once it's on the map).
	var hand := ""
	if SrdSpells.called(str(sp.name)) == "Arcane Hand" and sp.computed.damage != null and Play.can_cast(ch, i, at_level):
		hand = await _ask_type(str(sp.name), ["Fist", "Push", "Grapple", "Guard"], "Fist", {"Guard": "Stand in the way"}, "what does it do?", "Then who it goes for.")
		i = _spell_again(i, sp)
		if hand == "" or i < 0:
			return
		if hand != "Fist":
			sp = sp.duplicate(true)
			sp.computed.damage = null
			sp.attack = null
	# Damage that comes later (Spirit Guardians, Moonbeam 2014, Spike Growth) or only in a rare case
	# (Dimension Door): nothing placed, aimed or rolled now; roll_later() rolls it when it happens. Damage
	# that comes again (Call Lightning, Heat Metal): placed, aimed and rolled now as any, and again later.
	var when := SrdSpells.damage_when(ch, str(sp.name)) if sp.computed.damage != null else ""
	# An area spell at a table (the user's pick, 2026-12-07: A in
	# mockups/shots/app/area-spell-options.png): placed on the map first; Cancel casts nothing.
	# A spell whose damage comes later (Web, Moonbeam) is placed too, to be drawn on every map; no
	# damage goes with it (_send_area's later).
	var place := {}
	var cloud := {}  # 2024's Call Lightning: where its cloud is
	var careful := Metamagic.upto(_cha_mod()) if "Careful" in meta else 0
	# A condition on a failed save (data/in_app.json "save_cond", by the rules year), also when the
	# spell's damage comes later (Web's burning webs; Duet's SRD gaps, 2026-12-20, #1). One with no damage
	# at all is placed too (Entangle, Fear), so everyone in it saves, the players as well (found 2026-12-23:
	# it went to the one creature aimed at); not one creature's with a size of its own (Phantasmal Force: "one").
	var sc := InApp.save_cond_in(sp, _rules())
	# On yourself only (Boots of Levitation, a Cloak of the Bat, Ascendant Step): no creature to save. It had gone to
	# the one aimed at last (Duet's list, 2027-01-01, 1).
	if sc.get("one", false) == true and str(U.dg(sp, "range").get("origin", "")) == "Self":
		sc = {}
	# Its save comes after the hit or the damage: in words on the DM's card, nothing on by itself.
	var sc_then := _then_words(sp, sc)
	if SrdSpells.saves_after(sp):
		sc = {}
	# (With an attack, no damage and no save of its own at the cast, it comes on the hit: 2014 Ray of Enfeeblement.)
	var sc_hit: bool = not sc.is_empty() and sp.get("attack") != null and sp.computed.damage == null
	# no_save: words with a creature to go to and no save at the cast (Power Word Stun, 2014 Irresistible Dance).
	var sc_on: bool = not sc.is_empty() and not sc_hit and (str(U.orv(sp.get("save"), "")) != "" or sc.get("no_save", false) == true) and (sp.computed.damage == null or when in ["later", "special"]) and sc.get("later", false) != true
	# With the damage of the cast itself (Sunburst's Blinded; found 2026-12-23: only the damage went): on the
	# same failed save, or on its hit (2024 Ray of Sickness).
	var sc_dmg: bool = not sc.is_empty() and sp.computed.damage != null and when in ["", "again"] and sc.get("later", false) != true
	# 2014's Sleep and Color Spray: no save, but dice of hit points it can affect (core/hp_pool.gd; Duet, 2026-12-24).
	var pool_on := str(sc.get("pool", "")) != ""
	var nm := SrdSpells.called(str(sp.name))
	# Ten cubes or a wall: no shape to place, so who's in it is ticked (SrdSpells.TICKED), one roll for all.
	var tick_on: bool = nm in SrdSpells.TICKED and sp.computed.damage != null and when in ["", "again"] and _area_wanted() and Play.can_cast(ch, i, at_level)
	var ticked := []
	# A wall: where it stands, drawn before the slot is spent (the user, 2026-12-30; core/spell_walls.gd).
	var wall := {}
	if not SpellWalls.kind(nm).is_empty() and _area_wanted() and Play.can_cast(ch, i, at_level):
		wall = await WallPlace.ask(get_tree(), t, ch, str(sp.name), int(U.num(U.dg(sp, "range").get("feet"))), _table().table_token(_my_token_id(_table())))
		i = _spell_again(i, sp)
		if wall.has("cancel") or i < 0:
			return
	var in_wall: Array = SpellWalls.who(_table(), wall.wall) if wall.has("wall") else []
	if tick_on:
		var kr: Dictionary = await HealPick.ask(get_tree(), t, ch, str(sp.name), HealPick.reach_of(sp), 99, true, 0, false, true, true, in_wall)
		if kr.has("cancel"):
			return
		ticked = (kr.get("to", []) as Array).filter(func(x): return str(x.get("kind", "")) in ["token", "player", "me"]).map(_ticked_one)
	var swarm := []  # Meteor Swarm's other points: the creatures no earlier one has (both years: "affected only once")
	# Not one about you or on what you touch (Fire Shield, Glyph of Warding, Symbol): nothing to place.
	if not tick_on and (sc_on or pool_on or sp.computed.damage != null) and when != "special" and not (when == "later" and HealPick.reach_of(sp) <= 5 and not sc_on) and sc.get("one", false) != true and _area_wanted() and Play.can_cast(ch, i, at_level):
		var area := Area.of_spell(sp, _cast_level(i, at_level))
		if pool_on and sc.get("area") is Dictionary:  # Sleep: "creatures within 20 feet of a point you choose"
			area = (sc.area as Dictionary).merged({"range": int(U.num(U.dg(sp, "range").get("feet"))), "from_self": false})
		if not area.is_empty():
			area["title"] = _area_title(sp) + (" · %s hit points" % HpPool.dice(str(sc.pool), str(sc.get("pool_up", "")), _cast_level(i, at_level) - int(sp.level)) if pool_on else "") + (" · damage later" if when == "later" else "")
			area["round"] = Area.goes_round(sp)  # Fireball, 2014: round a corner, where walls stop the others
			await _bring_map()
			if (sc_on or sc_dmg) and sc.get("pick", false) == true:
				area["pick"] = true  # "each creature of your choice" (2024 Sleep)
				if int(sc.get("most", 0)) > 0:  # "up to six creatures of your choice" (Slow)
					area["most"] = int(sc.most)
					area["title"] += " · up to %d creatures" % int(sc.most)
			if nm == "Conjure Celestial":  # a light for each: Searing, or Healing for those left out of it
				area.merge({"pick": true, "kept": "Healing Light"})
			if nm == "Meteor Swarm":
				area["title"] = "%s · point 1 of 4" % sp.name
			if nm == "Call Lightning" and _rules() == "2024":
				cloud = _cloud_here()
				if cloud.size():
					area["cloud"] = cloud
			if careful > 0:
				area["spare_by"] = "Careful Spell"
			place = await AreaPlace.ask(get_tree(), t, area, Area.sculpt_max(ch, sp, at_level) + careful)
			if place.has("skip"):
				# No map on this screen (a phone held upright): who's in it, from a still picture of
				# the table's map and a list to tick (the user's pick A, 2026-12-08); a spell whose
				# damage comes later, only where it goes (ui/map_still.gd's later).
				var a2 := area.duplicate()
				if when == "later" and not sc_on:
					a2["later"] = true
				if sc_on:
					a2["none"] = true  # it lies there for who comes later (Web across a doorway)
				place = await MapStill.ask_area(get_tree(), t, ch, a2)
				if careful > 0 and place.has("origin") and not await _careful_ask(str(sp.name), place, careful):
					return
			if place.has("cancel"):
				return
			if sp.get("spare", false) == true and place.has("origin") and _table() != null:  # 2014's javelin: its target is attacked, not in the line
				var struck := str(_table().my_target().get("id", ""))
				place["monsters"] = (place.get("monsters", []) as Array).filter(func(tk): return str(tk.get("id", "")) != struck)
			if nm == "Meteor Swarm" and place.has("origin") and not place.has("picked"):
				var hit_ids: Array = (place.monsters + place.allies).map(func(tk): return str(tk.get("id", "")))
				var keeps: int = Area.sculpt_max(ch, sp, at_level) + careful - U.dg(place, "safe").size()  # (Sculpt Spells: so many in all)
				for k in 3:
					area["title"] = "%s · point %d of 4 (Cancel: no more points)" % [sp.name, k + 2]
					var p2: Dictionary = await AreaPlace.ask(get_tree(), t, area, maxi(0, keeps))
					if not p2.has("origin"):
						break
					keeps -= U.dg(p2, "safe").size()
					for side in ["monsters", "allies"]:
						p2[side] = p2[side].filter(func(tk): return not (str(tk.get("id", "")) in hit_ids))
						hit_ids.append_array(p2[side].map(func(tk): return str(tk.get("id", ""))))
					swarm.append(p2)
			if careful > 0 and place.has("origin"):
				if area.get("pick", false) == true or ([place] + swarm).all(func(p): return U.dg(p, "safe").is_empty()):
					meta.erase("Careful")  # nobody of theirs in it: no point spent
				elif _rules() == "2014" and Area.sculpt_max(ch, sp, at_level) == 0:
					for p in [place] + swarm:
						p["careful"] = true  # their save succeeds: half of it, where a success halves it (_send_area)
	# A healing spell: who it's for first (ui/heal_pick.gd: you, a player, a creature on the map);
	# tapping away casts nothing (the user, 2026-12-08).
	var heal_to := []
	i = _spell_again(i, sp)  # (after each wait: the list may have changed; _spell_again)
	if i < 0:
		return
	if nm != "Conjure Celestial" and HealTo.spell_expr(ch, sp, -1, s.abilities) != "" and Play.can_cast(ch, i, at_level) and is_inside_tree():  # (its light: _healing_light)
		var hr: Dictionary = await HealPick.ask(get_tree(), t, ch, str(sp.name), HealPick.reach_of(sp), HealPick.most_of(sp) + int(twin14), false, HealTo.pool_of(sp), SrdSpells.not_undead(sp), true, str(sp.get("description", "")).contains("centered on that point"))
		if hr.has("cancel"):
			return
		heal_to = hr.get("to", [])
		twin_of = [heal_to.size(), HealPick.most_of(sp)]
	# A Restoration: who it's for, then which one thing it ends (core/srd_spells.gd RESTORES).
	var ends_to := {}
	var ends_one := ""
	var ends_more := []  # [[who, what]…], with Twinned Spell
	var restores: Array = SrdSpells.restores_of(ch, str(sp.name))
	if restores.size() and Play.can_cast(ch, i, at_level) and is_inside_tree():
		var er: Dictionary = await HealPick.ask(get_tree(), t, ch, str(sp.name), HealPick.reach_of(sp), 1 + int(twin14), false, 0, false, false)
		if er.has("cancel"):
			return
		var er_to: Array = er.get("to", [])
		twin_of = [er_to.size(), 1]
		for x in er_to if er_to.size() else [{}]:
			var one := str(restores[0])
			if restores.size() > 1:
				one = await _ask_ends(str(sp.name), restores, x)
				if one == "":
					return
			if ends_one == "":
				ends_to = x
				ends_one = one
			else:
				ends_more.append([x, one])  # 2014's Twinned Spell
		i = _spell_again(i, sp)
		if i < 0:
			return
	# A spell on friends (Bless, Haste: data/in_app.json "buff"): who it's for first, as healing; tapping
	# away casts nothing (the review, 2026-12-17).
	var buff_ans := {}
	if ends_one != "" and not InApp.buff_of(str(sp.name), _rules()).is_empty():  # Protection from Poison: on the same one
		buff_ans = {"targets": [ends_to if not ends_to.is_empty() else {"kind": "me", "name": "You"}] + ends_more.map(func(x): return x[0])}
	elif heal_to.size() and not InApp.buff_of(str(sp.name), _rules()).is_empty():  # Regenerate: on whoever it heals
		buff_ans = {"targets": heal_to.map(func(x): return (x as Dictionary).duplicate())}
	elif Play.can_cast(ch, i, at_level) and is_inside_tree():
		buff_ans = await _buff_ask(i, sp, _cast_level(i, at_level), 1 if twin14 else (int(InApp.buff_of(str(sp.name), _rules()).get("up", 0)) if twin24 else 0))
		if buff_ans.has("cancel"):
			return
		if buff_ans.has("targets"):
			var bf := InApp.buff_of(str(sp.name), _rules())
			twin_of = [(buff_ans.targets as Array).size(), int(bf.get("who", 1)) + int(bf.get("up", 0)) * maxi(0, _cast_level(i, at_level) - int(sp.level))]
		i = _spell_again(i, sp)
		if i < 0:
			return
	# On your turn at a table: who it's aimed at first (ui/target_pick.gd); tapping away casts nothing.
	var at := ""
	i = _spell_again(i, sp)
	if i < 0:
		return
	# A condition on a failed save (sc, above): aimed at its creature first, even one that spreads from
	# you (Fear's 30-ft cone: that far), so the condition goes to the one picked now, not the last one
	# aimed at. Placed on the map (Web): those in it.
	var sc_more := []  # the creatures after the first (a higher slot's: _aim_more)
	var by_who: bool = buff_ans.has("targets") and InApp.buff_of(str(sp.name), _rules()).get("foe", false) == true
	var foes := []  # by_who: the ones picked who make its save
	if tick_on:
		at = " → " + ", ".join(ticked.map(func(x): return str(x.name))) if ticked.size() else ""
	elif by_who:
		# Levitate, Polymorph, Resilient Sphere: "an unwilling creature" saves, a friend doesn't (an NPC's token is taken as a
		# friend's, as Enlarge's). Someone not on the map: the save in words.
		foes = (buff_ans.targets as Array).filter(func(x): return str(x.get("kind", "")) == "token" and str(U.dg(x, "tk").get("npc", "")) == "").map(func(x): return x.tk)
		at = " → " + ", ".join(foes.map(func(x): return str(x.name))) if foes.size() else ""
		sc_on = sc_on and (foes.size() > 0 or (buff_ans.targets as Array).any(func(x): return str(x.get("kind", "")) == "other"))
	elif Play.can_cast(ch, i, at_level) and not place.has("origin") and (hurled or not buff_ans.has("targets")) and (when in ["", "again"] or sc_on):  # (Sanctuary's ward: who it's for is picked already; a hurled flame's "on you" is its light)
		var reach := TargetPick.spell_reach(sp)
		if reach <= 0 and smite_spell(sp):
			reach = _melee_reach() if _rules() != "2024" else _weapon_reach(false)  # (2024's go with a thrown melee weapon's hit too)
		if reach <= 0 and sp.get("attack") == "melee":
			reach = 5  # Vampiric Touch: range Self, "a creature within your reach" (a glaive's Reach is its own attacks')
		if str(sp.name) == "True Strike":
			reach = 30  # 2014's: "a target in range", with no attack, damage or save to tell spell_reach
		if str(sp.name) == "Magic Circle":
			reach = 0  # a circle on the ground: its save is for one that tries to teleport through
		if reach <= 0 and sc_on:
			reach = int(U.num(U.dg(sp.computed, "range").get("aoeValue")))
		if reach > 0:
			at = await _aim_first(str(sp.name), reach)
			if at == "-":
				return
			# One more creature for each slot level above the spell's (data/in_app.json save_cond "up":
			# Hold Person with a 4th-level slot, three): the picker again after the first. Closed: not cast.
			# (many: at its own level already, Bane's three.)
			# (With damage and a save too: the wizard's more_per_slot.)
			var most := maxi(1, int(sc.get("many", 1))) + int(sc.get("up", 0)) * maxi(0, _cast_level(i, at_level) + int(twin24) - int(sp.level)) + int(twin14 and sc_on) \
				if sc_on or (sc_dmg and int(sc.get("up", 0)) > 0 and sp.get("attack") == null) else 1
			if most > 1 and at != "":
				var more := await _aim_more(str(sp.name), reach, most, str(sp.get("description", "")))
				if more.has("cancel"):
					return
				sc_more = more.get("to", [])
				if sc_more.size():
					at += ", " + ", ".join(sc_more.map(func(x): return str(x.name)))
				twin_of = [1 + sc_more.size(), most - int(twin14) - (int(sc.get("up", 0)) if twin24 else 0)]
	# Counterspell: whose spell it is; Dispel Magic: what it's cast on. Tapped away: not cast.
	var foe := {}
	if str(sp.name) in ["Counterspell", "Dispel Magic"] and Play.can_cast(ch, i, at_level) and is_inside_tree():
		if str(sp.name) == "Counterspell":
			var netq = _table()
			foe = await TargetPick.ask_from(get_tree(), t, "Counterspell", _my_token_id(netq) if netq != null and netq.role != "" else "", 55, "Who's casting?")
		else:
			var dq: Dictionary = await HealPick.ask(get_tree(), t, ch, "Dispel Magic", HealPick.reach_of(sp), 1, false, 0, false, false)
			foe = dq if dq.has("cancel") else (dq.get("to", [{}]) as Array)[0]
		if foe.has("cancel"):
			return
		at = " → " + str(foe.name) if str(foe.get("name", "")) != "" else ""
	# Call Lightning (both years): "outdoors in stormy conditions" you control that storm, 1d10 more with every bolt.
	if str(sp.name) == "Call Lightning" and Play.can_cast(ch, i, at_level) and is_inside_tree():
		var storm := await _ask_type(str(sp.name), ["no", "yes"], "", {"no": "No: its own cloud", "yes": "Yes: 1d10 more"}, "are you outdoors in a storm?", "Every bolt of this casting counts it.")
		i = _spell_again(i, sp)
		if storm == "" or i < 0:
			return
		ch.spells[i]["storm"] = storm == "yes"
	# Daylight, Light or Continual Flame: on something you hold its light is your token's; Light and the Flame can go on
	# something somebody else has, or at a spot (core/shine.gd). In daylight Light asks nothing: it's on what you hold.
	var lit := ""
	var shines_on := {}  # who has what Light is on: a row of ui/heal_pick.gd's
	var sun := {}  # where a Daylight, a Light or a Flame goes, before the slot is spent (core/spell_light.gd)
	var sun_n := str(sp.name) if str(sp.name) in ["Daylight", "Light", "Continual Flame"] else ""
	if sun_n != "" and Play.can_cast(ch, i, at_level) and _table() != null and _table().role != "" and not _table().is_dm() and _my_token_id(_table()) != "":
		var by_day: bool = load("res://core/walls.gd").place(_table().host_rec()) == "day"
		if sun_n == "Light" and by_day:
			lit = "me"
		elif sun_n == "Daylight" and _rules() == "2024" and (not by_day or Veils.of(_table().host_rec()).any(func(v): return str(v.k) == "dark")):
			lit = "spot"  # 2024: "an object that isn't being worn or carried"
		elif sun_n != "Daylight" or not by_day or Veils.of(_table().host_rec()).any(func(v): return str(v.k) == "dark"):
			var theirs := "On something a friend then carries" if sun_n == "Light" and _rules() == "2024" else "On something somebody else has"
			lit = await _ask_type(sun_n, ["me", "spot"] if sun_n == "Daylight" else ["me", "them", "spot"], "", {"me": "On something I hold", "them": theirs, "spot": "At a spot on the map"}, "where does it shine from?",
				"%d ft of bright light, %d ft more of dim.%s" % (([60, 60] if sun_n == "Daylight" else [20, 20]) + [{"Light": " It lasts an hour.", "Continual Flame": " It lasts until it's dispelled."}.get(sun_n, "")]))
			i = _spell_again(i, sp)
			if lit == "" or i < 0:
				return
	if lit == "them":
		var who_l: Dictionary = await HealPick.ask(get_tree(), t, ch, sun_n, 5, 1, false, 0, false, false)
		i = _spell_again(i, sp)
		if who_l.has("cancel") or i < 0:
			return
		shines_on = (who_l.get("to", [{}]) as Array)[0]
		if str(shines_on.get("kind", "")) == "me":
			lit = "me"
	if lit == "spot":
		sun = await _veil_ask(sp, _cast_level(i, at_level))
		i = _spell_again(i, sp)
		if sun.has("cancel") or i < 0:
			return
	# Darkness, Fog Cloud, Silence: where it goes, before the slot is spent.
	var veil := {}
	if Veils.kind(str(sp.name)) != "" and Play.can_cast(ch, i, at_level):
		veil = await _veil_ask(sp, _cast_level(i, at_level))
		i = _spell_again(i, sp)
		if veil.has("cancel") or i < 0:
			return
	# Magic Missile's darts and Scorching Ray's rays: "at one target or several" (both years; the SRD read,
	# 2026-12-25: all went at the first).
	var ray_to := []
	if MULTI.has(str(sp.name)) and at != "" and Play.can_cast(ch, i, at_level):
		var rt := await _aim_rays(sp, darts(sp, _cast_level(i, at_level)))
		if rt.has("cancel"):
			return
		ray_to = rt.to
		if ray_to.size():
			at = _rays_words(ray_to)
	# Chain Lightning (both years; Duet, 2026-12-24: its three other bolts were left out): the bolt leaps to up to
	# three more within 30 ft of the first, one more for each slot level above the 6th.
	var leap_to := []
	if SrdSpells.called(str(sp.name)) == "Chain Lightning" and at != "" and Play.can_cast(ch, i, at_level):
		var lv_c := _cast_level(i, at_level) + int(twin24)
		var more_c := await _aim_more(str(sp.name), 30, 1 + SrdSpells.CHAIN + maxi(0, lv_c - 6), "", true)
		if more_c.has("cancel"):
			return
		leap_to = more_c.get("to", [])
		twin_of = [1 + leap_to.size(), 1 + SrdSpells.CHAIN + maxi(0, lv_c - int(twin24) - 6)]
		if leap_to.size():
			at += ", " + ", ".join(leap_to.map(func(x): return str(x.name)))
	# 2014's Acid Splash: "one creature within range, or two within range that are within 5 feet of each other". Asked
	# only with another foe that near on the map.
	if str(sp.name) == "Acid Splash" and _rules() == "2014" and at != "" and TargetPick.foe_beside(get_tree(), str(_table().my_target().get("id", ""))):
		var more_a := await _aim_more(str(sp.name), 5, 2, "", true)
		if more_a.has("cancel"):
			return
		leap_to = more_a.get("to", [])
		if leap_to.size():
			at += ", " + str(leap_to[0].name)
	# Wind Wall (both years): "each creature within its area", wherever the wall runs: the others asked for too.
	if str(sp.name) == "Wind Wall" and at != "" and Play.can_cast(ch, i, at_level):
		var more_w := await _aim_more(str(sp.name), TargetPick.spell_reach(sp), 12, "")
		if more_w.has("cancel"):
			return
		leap_to = more_w.get("to", [])
		if leap_to.size():
			at += ", " + ", ".join(leap_to.map(func(x): return str(x.name)))
	# 2014's Twinned Spell on an attack or a save: "target a second creature in range with the same spell".
	var twin := {}  # an attack's: rolled again at it, on its own (_twin_attack)
	if twin14 and at != "" and not sc_on and Play.can_cast(ch, i, at_level):
		var more_t := await _aim_more(str(sp.name), maxi(5, TargetPick.spell_reach(sp)), 2, "")
		if more_t.has("cancel"):
			return
		twin_of = [1 + (more_t.to as Array).size(), 1]
		if (more_t.to as Array).size():
			at += ", " + str(more_t.to[0].name)
			if sp.get("attack") != null:
				twin = more_t.to[0]
			else:
				leap_to = more_t.to
	# No second creature picked: nothing is twinned, and no point is spent (as Careful's with nobody).
	var alone: bool = "Twinned" in meta and twin_of.size() == 2 and int(twin_of[0]) <= int(twin_of[1])
	if alone:
		meta = meta.filter(func(n): return n != "Twinned")
	# Heightened Spell: which of them saves at disadvantage; Transmuted Spell: into which type.
	var heavy := []  # [id, name]
	if "Heightened" in meta and (when in ["", "again"] or sc_on):
		var hk := await _heavy_ask(sp, place, swarm, foes if by_who else ticked, sc_more + leap_to, at != "", sc.get("not_me", false) == true)
		if hk.has("cancel"):
			return
		heavy = hk.get("to", [])
	var into := []  # [from, to]
	var kind_of := ""  # Fire Shield's warm or chill, asked before what its damage becomes
	if "Transmuted" in meta:
		var shield: Dictionary = SrdSpells.AURAS.get(str(sp.name), {})
		if shield.has("pick"):
			kind_of = await _ask_type(str(sp.name), shield.pick.keys(), str(ch.spells[i].get("lastType", "")) if i < U.ag(ch, "spells").size() else "", shield.pick, str(shield.ask))
			if kind_of == "":
				return
		into = await _into_ask(sp, kind_of)
		if into.is_empty():
			return
	i = _spell_again(i, sp)  # the slot or charge spent is this spell's, not one that moved into its place
	if i < 0:
		return
	# One condition or disease of several (Blindness/Deafness, 2014 Contagion): before anything is spent, so the question
	# closed casts nothing (it cost the slot and sent nothing; the review, 2026-12-26).
	var ill := ""
	if (sc_on or sc_dmg or sc_hit) and Play.can_cast(ch, i, at_level):
		if sc.get("choose") is Dictionary and _to_dm():
			ill = await _ask_type(str(sp.name), sc.choose.keys(), "", {}, "which disease?", "On a hit it has this one.")
			if ill == "":
				return
		elif not await _sc_pick(sp, sc):
			return
		i = _spell_again(i, sp)
		if i < 0:
			return
	# Spare the Dying with nobody it can reach in the fight: not cast, the action kept (the user,
	# 2026-12-15: "don't you need to be beside a player at 0 hp").
	# Revivify and the like with nobody dead it can reach in time: not cast (ui/turn_ui.gd revive_why_not).
	if not Play.revive_spell(str(sp.name)).is_empty() and is_inside_tree():
		for tu in get_tree().get_nodes_in_group("cc_turn_ui"):
			if tu.has_method("revive_why_not"):
				var why_r: String = tu.revive_why_not(str(sp.name))
				if why_r != "":
					_toast(sp.name, why_r + " It isn't cast.", "")
					return
				break
	if str(sp.name) == "Spare the Dying" and is_inside_tree():
		for tu in get_tree().get_nodes_in_group("cc_turn_ui"):
			if tu.has_method("spare_why_not"):
				var why: String = tu.spare_why_not()
				if why != "":
					_toast(sp.name, why + " It isn't cast.", "")
					return
				break
	if rd and _ready_gone(str(sp.name)):
		return
	var fr := _first_roll(i, sp, at_level, when, sc, heal_to)
	_ahead = ""
	if fr.size():
		if not await _box_ahead(str(sp.name), str(fr.title), str(fr.dice), int(fr.plus), str(fr.note)):
			return
		i = _spell_again(i, sp)
		if i < 0 or (rd and _ready_gone(str(sp.name))):
			return
	var cast_info: Dictionary = load("res://core/fight.gd").spell_info(ch.spells[i], {}, quick)  # before the cast spends its use (core/fight.gd)
	var got := Play.cast(ch, i, at_level, many, pact)
	var spent: Dictionary = Play.last_spent.duplicate()  # given back if the DM takes the heal back
	# 2024's Contact Patron, its free casting: "you automatically succeed on the spell's saving throw". With a slot, it's rolled.
	var patron: bool = spent.has("uses") and _rules() == "2024" and str(sp.name) == "Contact Other Plane" and Effects.has_feature(ch, "Contact Patron") and not Play.free_cast(ch, ch.spells[i]).get("item", false)
	cast_info["slot"] = str(spent.get("key", "")) != "" or str(U.dg(spent, "item").get("res", "")).begins_with("slot")  # a slot was spent (2024: one a turn)
	if got < 0:
		var what := "uses" if ch.spells[i].get("uses") is Dictionary else ("level %d slots" % at_level if at_level > 0 else "slots")
		_toast(sp.name, "No %s left. A rest brings them back." % what, "")
		return
	if quick:  # Quickened Spell's points, with the slot: given back with it (Play.unspend)
		Play.set_used(ch, str(qpts.key), int(U.num(Play._target(ch, str(qpts.key)).get("used"))) + int(Bn.QUICK_COST))
		spent["quick"] = {"key": str(qpts.key), "n": int(Bn.QUICK_COST)}
	# The other Metamagic's points, given back with it too. (Subtle's went with the materials already: core/materials.gd take.)
	var by_mats: bool = U.ag(spent, "mats").any(func(r): return r.has("points"))
	var meta_paid := meta.filter(func(n): return n != "Quickened" and not (n == "Subtle" and by_mats))
	if meta_paid.size():
		spent["meta"] = Metamagic.spend(ch, Metamagic.cost_all(ch, meta_paid, maxi(got, int(sp.level))))
	Metamagic.extend(ch, str(sp.name), "Extended" in meta)
	var unlit: bool = lit_meta and str(_meta_on.get("of", "")) == Materials.key(sp)
	if unlit:
		_meta_on = {}  # lit no more: it's cast (from the question about a missing pouch too)
	Play.count_use(ch, "s:" + str(sp.name))
	if str(sp.name) == "True Strike" and _table() != null and _table().is_my_turn():  # 2014's (2024's went to _true_strike): who it's at, till your next turn (_target_fx)
		Play._state(ch)["strikeAt"] = {"id": str(_table().my_target().get("id", "")), "fight": _fight_id(), "round": _fight_round()}
	# Spare the Dying (both years): who's down, from the turn panel's list (ui/turn_ui.gd).
	if str(sp.name) == "Spare the Dying" and is_inside_tree():
		for tu in get_tree().get_nodes_in_group("cc_turn_ui"):
			if tu.has_method("spare_the_dying") and tu.spare_the_dying():
				break
	# Revivify, Raise Dead, Resurrection, True Resurrection: who's dead (ui/turn_ui.gd revive).
	if not Play.revive_spell(str(sp.name)).is_empty() and is_inside_tree():
		for tu in get_tree().get_nodes_in_group("cc_turn_ui"):
			if tu.has_method("revive") and tu.revive(str(sp.name)):
				break
	var spoke := not pw and _spoke(sp)
	var on_me := ItemPlay.all_on(ch)
	var unseen := ItemPlay.broken_by(ch, "cast") if not pw else []  # casting ends a Potion of Invisibility (and 2014's ring)
	var still_on := ItemPlay.all_on(ch).map(func(x): return str(x.get("key", "")))
	_broke = on_me.filter(func(x): return not (str(x.get("key", "")) in still_on)) if unseen.size() else []
	var let_go := ItemPlay.broke_from  # whoever concentrates on it hears once this cast can't be taken back, and has its own targets (below)
	ItemPlay.broke_from = []
	# The turn strip: a bonus-action spell uses the bonus action, a reaction one the reaction, else the action.
	# Quickened: the bonus action, and the action stays free (#15).
	var ct := "1 bonus action" if quick else str(sp.get("castingTime", "")).to_lower().get_slice(" or ", 0)
	var did_as := ("Quickened " if quick else "") + str(sp.name)  # its line in the turn (and what an Undo takes off)
	var netc = _table()
	if netc != null and not ct.contains("minute") and not ct.contains("hour"):
		if ct.contains("bonus"):
			netc.turn_use("bonus", "Bonus: " + did_as)
		elif ct.contains("reaction"):
			netc.turn_use("reaction")
		elif rd:
			netc.ready_use()
			sp = sp.merged({"readied": true})  # its attack roll: at your target, as on your turn (_target_fx)
		elif ct.contains("attack"):  # a javelin's bolt: 2024 in place of an attack, 2014 with the one still to come
			if ct == "1 attack":
				netc.turn_use("attack", str(sp.name))
		else:
			netc.turn_use("action", str(sp.name))
			if not netc.turn.is_empty():
				netc.turn["rolls"] = int(netc.turn.get("rolls", 0)) + 1
		if netc.is_my_turn() and not pw:
			spent["told"] = netc.spell_cast(cast_info)  # the one-spell rules (core/fight.gd spell_block); taken back with the slot
			ClassPlay.smite_aura(ch, str(sp.name), _fight_id())
	# Damage of a type you pick (Chromatic Orb, Dragon's Breath): asked first, your last pick first
	# (the user's pick A, 2026-12-08). The pick goes with the roll and to the DM.
	var picks = U.dg(ch.spells[i], "damage").get("choose")
	if not (picks is Array) and sp.computed.damage != null:
		# D&D Beyond's own Chromatic Orb has no list: the free rules' (by name) say which types.
		picks = U.dg(SrdSpells.find(str(sp.name), Edition.of(ch)), "damage").get("choose")
	# A ring's colour (core/srd_spells.gd AURAS): Fire Shield's warm or chill, asked even when the
	# sheet has no damage for it (its ring shows anyway).
	var aura: Dictionary = SrdSpells.AURAS.get(str(sp.name), {})
	if not (picks is Array) and aura.has("pick"):
		picks = aura.pick.keys()
	var fixed: String = SrdSpells.aura_type_fixed(ch, str(sp.name))  # Spirit Guardians: the sheet's alignment says
	if fixed != "":
		if sp.computed.damage != null:
			sp.computed.damage["type"] = fixed
		ch.spells[i]["lastType"] = fixed
		_changed_quiet()
	elif picks is Array and picks.size() and (sp.computed.damage != null or aura.has("pick")):
		var typ := kind_of
		if typ == "":
			typ = await _ask_type(str(sp.name), picks, str(ch.spells[i].get("lastType", "")), aura.get("pick", {}), str(aura.get("ask", "which type?")))
		if typ != "":
			if sp.computed.damage != null:
				sp.computed.damage["type"] = typ
				_once_for(sp, typ)
			i = _spell_again(i, sp)
			if i >= 0:
				ch.spells[i]["lastType"] = typ
			_changed_quiet()
	i = _spell_again(i, sp)
	if i >= 0:
		ch.spells[i].erase("castType")
	if into.size():
		if sp.computed.damage != null and str(sp.computed.damage.get("type", "")).to_lower() == into[0]:
			sp.computed.damage["type"] = into[1]
			_once_for(sp, into[1])
		if i >= 0:
			ch.spells[i]["castType"] = into  # its damage on later turns too (_as_cast)
	# A ring with no damage on the sheet (a Fire Shield imported without its dice): on the status
	# row all the same, so its ring shows until It's over or a long rest.
	if aura.has("pick") and sp.computed.damage == null and not sp.get("concentration"):
		SrdSpells.start_later(ch, str(sp.name))
	i = _spell_again(i, sp)
	if i >= 0:
		ch.spells[i].erase("onceUsed")  # a new casting: its one damage roll with Elemental Affinity is still to come
		ch.spells[i].erase("hitUsed")  # (and Branding Smite's one hit)
	# Each line [text, colour]: the to-hit in the hit colour, damage in the damage colour.
	var lines := []
	var hit_total = null
	var dmg_total = null
	var spell_rolls := []  # its to-hit and damage for the History line (the roll log)
	var later_dice := ""  # a spell whose damage isn't rolled now: its dice, for the notice and the history
	var dmg2 := 0  # a second part of another type (Ice Storm's cold): its roll and type, sent beside the first
	var type2 := ""
	var rider_parts := []  # of dmg_total, a rider's own type (Hex's necrotic): _rider_add
	var emp_n := 0  # the points Empowered Spell took on it: back if the attack missed (_emp_watch)
	var multi: bool = sp.computed.damage != null and upcast_note(sp, got) != ""
	# A spell attack's natural 20 doubles its damage dice; a natural 1 misses (both years; Duet's
	# classes check, 2026-12-17: a spell's crit wasn't doubled, its 1 still sent damage).
	var spell_crit := false
	var spell_nat1 := false
	# Paralyzed or unconscious and you're within 5 ft: a hit is a critical hit, a spell's as a weapon's
	# (_target_fx; both years. Duet's night list, 2026-12-18: only a natural 20 doubled a spell's dice).
	# Its dice doubled; the DM's card still compares the roll with the AC (crit stays the natural 20).
	var spell_auto := smite_spell(sp) and when in ["", "again"] and _hit_was_crit()  # (a smite's dice are the hit's: doubled with it)
	var potent := ClassPlay.potent_cantrip(ch, sp, "miss")  # an evoker's cantrips, 2024
	var miss_half := SrdSpells.miss_half(ch, str(sp.name)) or potent  # Acid Arrow: half of it on a miss, a natural 1 too
	if sp.get("attack") != null and not multi and when != "later":  # (Flame Blade: the attack is your action, after)
		var h: Array = await _hit_roll(int(sp.computed.toHit), "%s to hit" % sp.name, _spell_aim(sp))
		if h.is_empty():
			_cast_undo(sp, spent, ct)  # the pad closed with no number: not cast, as a weapon's attack
			return
		else:
			hit_total = h[1]
			spell_rolls.append_array(_hit_rolls(h))
			spell_crit = int(h[2]) == 20
			spell_nat1 = int(h[2]) == 1
			spell_auto = not spell_crit and not spell_nat1 and _target_fx(_spell_aim(sp)).get("crit", false) == true
		lines.append_array(h[3])
		lines.append([h[0], hit_col()])
		if spell_auto:
			lines.append(["A critical hit if it hits: it can't move and you're within 5 ft (its dice doubled)", t.accent])
		if spell_nat1:
			lines.append(["A natural 1: it misses" + (", and deals half of it (Potent Cantrip)" if potent else ", and splashes for half of it" if miss_half else ""), t.danger])
			if not miss_half:
				_nat1_said(str(sp.name), h)
	if out and (heal_to.size() or ends_one != ""):
		spent = U.dg(netc.turn, "ready_spent")  # the DM's Undo of the heal gives its slot back, as any heal's
	var prays := false  # 2024's Prayer of Healing on you, and it helps
	var dart_to := {}  # Magic Missile at several creatures: {id: {name, dmg, each (its darts), line}}
	var rays := []  # Scorching Ray: each ray to the DM on its own, {roll, crit, dmg, rolls}
	var spray := {}  # Prismatic Spray: each creature's own ray (_prismatic)
	var orb := ""  # 2024's Chromatic Orb: its damage dice, for its leaps (_orb_leaps)
	if str(sp.name) == "Prismatic Spray" and sp.computed.damage != null:
		spray = await _prismatic(sp, place, into)
		if spray.is_empty():
			_cast_undo(sp, spent, ct, "nobody was said to be in the cone")
			return
		lines.append_array(spray.lines)
	elif multi:
		# Magic Missile, Scorching Ray: each dart or ray rolls its own damage (each dart its own 1d4+1: the
		# user's pick of the two readings, 2026-12-23, don't change it); each ray also its own
		# attack, sent on its own, so the DM's card compares each with the AC (a row each). A natural 1
		# or a pad closed sends nothing for that ray; a natural 20 doubles its dice; Hex on each hit
		# (Codex's review, 2026-12-17: all three rays went as one hit with no roll).
		var n := darts(sp, maxi(got, int(sp.level)))
		var word: String = MULTI[sp.name][1]
		var dice := _dice_at(sp, int(sp.level), false)
		var once := int(sp.computed.damage.get("once", 0))  # Empowered Evocation: on one of them
		var typ := str(U.orv(sp.computed.damage.get("type"), "")).to_lower()
		var each := []
		var hits := []
		var sum := 0
		var pre_said := false
		var riders := []
		var darts0 := []  # one damage roll, the darts all at once: Empowered Spell's dice are any of them
		if sp.get("attack") == null:
			var one := _dice_plus(dice)
			var by_app: bool = not await _dmg_box("%s: %d %s" % [sp.name, n, word], one[0], one[1], "Each one rolls its own")
			for k in n:
				darts0.append(_roll_text(dice) if by_app else await _each_dice(dice, "%s, dart %d" % [sp.name, k + 1]))
			var em0 := await _empower(sp, typ, darts0, range(n).map(func(k): return "Dart %d" % (k + 1)))
			darts0 = em0.rolls
			lines.append_array(em0.lines)
		for k in n:
			var to: Dictionary = ray_to[k] if k < ray_to.size() else {}
			if sp.get("attack") == null:
				var r0: Array = darts0[k].duplicate()
				if once > 0 and k == 0:
					r0[1] = int(r0[1]) + once
				r0 = await _weaker(r0, true)
				each.append(str(r0[1]))
				sum += int(r0[1])
				if not to.is_empty():
					var x: Dictionary = dart_to.get_or_add(to.id, {"name": to.name, "dmg": 0, "each": []})
					x.dmg += int(r0[1])
					x.each.append(str(r0[1]))
				continue
			# Each ray is its own attack; a one-roll advantage counts for all of them.
			var keep := Play.next_roll(ch)
			_ray_at = to  # its conditions, Help and distance count, not your target's
			for tk in _table().table_tokens() if not to.is_empty() else []:
				if tk is Dictionary and str(tk.get("id", "")) == str(to.id):
					_ray_at = tk
			_due_now = k > 0
			var h: Array = await _hit_roll(int(sp.computed.toHit), "%s, attack %d%s" % [sp.name, k + 1, (" → " + str(to.name)) if not to.is_empty() else ""], _spell_aim(sp))
			Play.set_next_roll(ch, keep)
			if h.is_empty() and k == 0:
				_ray_at = {}
				_cast_undo(sp, spent, ct)  # the first ray's pad closed: not cast
				return
			if h.is_empty():
				hits.append("—")
				each.append("not rolled")
				continue
			var d: int = h[2]
			if h[3].size() and not pre_said:
				lines.append_array(h[3])
				pre_said = true
			hits.append("%s%d%s" % [(str(to.name) + " ") if not to.is_empty() else "", h[1], " (nat 20)" if d == 20 else (" (nat 1)" if d == 1 else "")])
			if d == 1:
				each.append("miss")
				_nat1_said(str(sp.name), h, _ray_at)
				continue
			var auto: bool = d != 20 and _target_fx(_spell_aim(sp)).get("crit", false) == true  # within 5 ft of a paralyzed one
			var r: Array = await _each_dice(crit_dice(dice) if d == 20 or auto else dice, "%s, attack %d: its damage" % [sp.name, k + 1])
			var rr: Dictionary = await _rider_roll({"kind": "spell", "name": str(sp.name), "type": typ}, d == 20 or auto)
			await _gift({"kind": "spell", "name": str(sp.name), "type": typ, "ray": k + 1}, d == 20 or auto, true, rr)  # (any attack roll: each ray's)
			riders.append_array(rr.lines)
			each.append(str(r[1]) + (" (critical)" if d == 20 else (" (critical if it hits)" if auto else "")))
			sum += int(r[1]) + int(rr.add)
			rays.append({"aim": to, "roll": int(h[1]), "crit": d == 20, "critical": d == 20 or auto, "dmg": int(r[1]) + int(rr.add), "parts": rr.parts, "r": r, "at": each.size() - 1,
				"rolls": _hit_rolls(h) + [CombatLog.roll("damage", "%s %s" % [str(r[0]), typ])] + _said_rolls(rr.lines)})
		_ray_at = {}
		if rays.size():  # each ray's damage is a roll of its own: a point for each Empowered Spell goes on
			var em1 := await _empower(sp, typ, rays.map(func(x): return x.r), rays.map(func(x): return "Ray %d" % (int(x.at) + 1)), false)
			for q in rays.size():
				var was_r: Array = rays[q].r
				var now_r: Array = em1.rolls[q]
				if not (q in em1.did):
					continue
				rays[q].r = now_r
				rays[q].dmg += int(now_r[1]) - int(was_r[1])
				sum += int(now_r[1]) - int(was_r[1])
				each[int(rays[q].at)] = str(each[int(rays[q].at)]).replace(str(was_r[1]), str(now_r[1]))
				rays[q].rolls = (rays[q].rolls as Array).map(func(x): return CombatLog.roll("damage", "%s %s" % [str(now_r[0]), typ]) if str(x.t) == "damage %s %s" % [str(was_r[0]), typ] else x)
				rays[q]["emp"] = true
			lines.append_array(em1.lines)
		if once > 0 and rays.size():
			# The ray with the best roll: at one creature it hits if any does.
			var best: Dictionary = rays[0]
			for ray in rays:
				if int(ray.roll) > int(best.roll) or (ray.crit and not best.crit):
					best = ray
			best.dmg = int(best.dmg) + once
			best.rolls = best.rolls + [CombatLog.roll("damage", "+%d %s" % [once, str(sp.computed.damage.onceWhy)])]
			best["once"] = once
			sum += once
		var weak := []
		for ray in rays:  # Weakened: a die off each ray's damage (what goes with it, Hex's, is no roll of the spell's)
			var own := int(ray.r[1]) + int(ray.get("once", 0))
			var w0: Array = await _weaker([str(ray.r[0]), own], true)
			if int(w0[1]) == own:
				continue
			ray.dmg = int(ray.dmg) - own + int(w0[1])
			sum += int(w0[1]) - own
			weak.append(own - int(w0[1]))
			ray.rolls = ray.rolls + [CombatLog.roll("damage", "−%d Weakened" % weak[-1])]
		if weak.size():
			lines.append(["Weakened: %s off" % ", ".join(weak), t.text2])
		elif sp.get("attack") == null and Lasting.dice(Play.conditions(ch)).size():
			lines.append(["Weakened: %s off each, in these" % ", ".join(Lasting.dice(Play.conditions(ch))), t.text2])
		if sp.get("attack") != null:
			lines.append(["To hit: " + ", ".join(hits), hit_col()])
			lines.append(["Damage: %s each: %s %s, for the rays that hit" % [dice, " + ".join(each), typ], dmg_col()])
			lines.append_array(riders)
		else:
			lines.append(["Damage: %d %s, %s each: %s = %d %s" % [n, word, dice, " + ".join(each), sum, typ], dmg_col()])
		if sp.get("attack") == null:
			spell_rolls.append_array(_said_rolls(lines.slice(-1)))  # (each ray's go with it)
			for x in dart_to.values():
				x["line"] = ["%s: %s = %d %s" % [x.name, " + ".join(x.each), x.dmg, typ], dmg_col()]
				lines.append(x.line)
		if once > 0 and sum > 0:
			lines.append(["+%d on one of them: %s" % [once, str(sp.computed.damage.onceWhy)], t.text2])
		dmg_total = sum
	elif sp.computed.damage != null and when != "" and when != "again":
		i = _spell_again(i, sp)
		if i >= 0:
			ch.spells[i]["castAt"] = maxi(got, int(sp.level))  # its dice when the damage comes (roll_later)
		if when == "later" and not sp.get("concentration"):
			SrdSpells.start_later(ch, str(sp.name))  # on the status row: no concentration line to hold it
		if SrdSpells.DCS.has(str(sp.name)):  # Contact Other Plane: your own save, asked at once (_own_save)
			lines.append(["Contact Patron: your save succeeds by itself. Up to five questions." if patron else "Your %s save, DC %d, now." % [str(sp.save).to_upper(), int(sp.computed.dc)], t.text2])
		else:
			later_dice = ("%s %s" % [_dice_at(sp, maxi(got, int(sp.level))), str(U.orv(sp.computed.damage.get("type"), "")).to_lower()]).strip_edges()
			lines.append([later_words(sp, later_dice, when, SrdSpells.again_cost(ch, str(sp.name))), dmg_col() if when == "later" else t.text2])
		if SrdSpells.GROWS.has(str(sp.name)):
			lines.append(["1d6 more at the end of each of your turns, counted in a fight. It goes off when you roll it, or when your concentration ends.", t.text2])
	elif sp.computed.damage != null and spell_nat1 and not miss_half:
		pass  # missed: no damage rolled or sent
	elif sp.computed.damage != null:
		var dx := _dice_at(sp, maxi(got, int(sp.level)))
		if str(sp.name) == "Divine Smite":  # "The damage increases by 1d8 if the target is a Fiend or an Undead"
			var kind := _aim_type().to_lower()
			if kind.contains("undead") or kind.contains("fiend"):
				dx = "%dd8" % Play.smite_d8(ch, maxi(got, 1), true)
				lines.append(["+1d8: %s" % ("an undead" if kind.contains("undead") else "a fiend"), t.accent])
			elif kind == "":
				lines.append(["%dd8 more if it's an undead or a fiend: roll it and tell the DM" % (2 if spell_auto else 1), t.text2])
		var pl := SrdSpells.plus_of(ch, sp)
		if into.size() and str(pl.get("type", "")).to_lower() == into[0] and str(sp.computed.damage.get("type", "")).to_lower() != into[1]:
			pl = pl.merged({"type": into[1]}, true)  # Transmuted: Ice Storm's cold
		# 2014's Flame Strike: "the fire damage or the radiant damage (your choice) increases".
		if nm == "Flame Strike" and _rules() == "2014" and got > int(sp.level) and not pl.is_empty():
			var ty1 := str(sp.computed.damage.get("type", "")).to_lower()
			if await _ask_type(str(sp.name), [ty1, str(pl.type)], "", {}, "which damage grows with the slot?", "") == str(pl.type):
				dx = _dice_at(sp, int(sp.level))
				pl = pl.merged({"scaling": "slot-level", "steps": [{"dice": "1d6", "level": 1}]}, true)
		var r: Array = await _roll_text_real(crit_dice(dx) if spell_crit or spell_auto else dx, "%s damage%s" % [sp.name, " (critical: dice twice)" if spell_crit or spell_auto else ""], true)
		# Its second part of another type (Ice Storm's 4d6 cold), rolled on its own: the DM's card takes each
		# through the creature's resistances and halves each on a save (Duet's SRD gaps, 2026-12-20, #7).
		var r2 := []
		if not pl.is_empty():
			var px := plus_dice(sp, pl, maxi(got, int(sp.level)))
			if int(sp.computed.damage.get("once", 0)) == 0:  # (Elemental Affinity with this part's type)
				var more := ClassPlay.spell_more(ch, sp, str(pl.get("type", "")), s.abilities)
				px += U.signed(more.n) if not more.is_empty() else ""
			type2 = str(pl.get("type", "")).to_lower()
			r2 = await _roll_text_real(crit_dice(px) if spell_crit or spell_auto else px, "%s damage, %s" % [sp.name, type2])
		var ty0 := str(U.orv(sp.computed.damage.get("type"), "")).to_lower()
		# Empowered Spell on the two of them at once: one damage roll. (Typed in, only their sums are known: the first's.)
		var both: bool = r2.size() > 0 and not [r, r2].any(func(x): return Metamagic.dice_in(str(x[0])).get("own", true) == true)
		var em := await _empower(sp, "damage" if both else ty0, [r, r2] if both else [r], [ty0.capitalize(), type2.capitalize()] if both else [])
		emp_n = int(em.cost)
		r = em.rolls[0]
		if both:
			r2 = em.rolls[1]
		if nm == "Chromatic Orb" and _rules() == "2024" and sp.get("attack") != null:
			orb = str(r[0])
			if _orb_pair(orb) == 1:
				lines.append(["Two of its dice match: if it hits, the orb leaps to another creature within 30 ft of it, with a new roll to hit and new damage.", t.accent])
		r = await _burst(str(sp.name), r)
		lines.append_array(em.lines)
		_once_used_up(i, sp)
		if spell_crit:
			r[0] = str(r[0]) + "  critical!"
		lines.append(["Damage: %s %s" % [r[0], str(U.orv(sp.computed.damage.get("type"), "")).to_lower()], dmg_col()])
		spell_rolls.append(CombatLog.roll("damage", "%s %s" % [r[0], str(U.orv(sp.computed.damage.get("type"), "")).to_lower()]))
		dmg_total = r[1]
		if not r2.is_empty():
			dmg2 = int(r2[1])
			lines.append(["Damage: %s %s" % [r2[0], type2], dmg_col()])
			spell_rolls.append(CombatLog.roll("damage", "%s %s" % [r2[0], type2]))
		if nm == "Conjure Celestial":
			lines.append_array(await _healing_light(sp, maxi(got, int(sp.level)), ((place.get("allies", []) as Array) + (place.get("monsters", []) as Array)).filter(func(tk): return U.dg(place, "safe").has(str(tk.get("id", "")))) if place.has("origin") and not place.has("picked") else null, true, str(spent.get("key", "")) != ""))
		if sp.get("attack") != null and not spell_nat1:
			# Hex on its marked creature (2024's Hunter's Mark too): its dice with the spell's.
			var rr: Dictionary = await _rider_roll({"kind": "spell", "name": str(sp.name), "type": str(U.orv(sp.computed.damage.get("type"), "")).to_lower()}, spell_crit or spell_auto)
			await _gift({"kind": "spell", "name": str(sp.name), "type": str(U.orv(sp.computed.damage.get("type"), "")).to_lower()}, spell_crit or spell_auto, true, rr)
			_drain(sp, int(r[1]), rr)
			lines.append_array(rr.lines)
			spell_rolls.append_array(_said_rolls(rr.lines))
			dmg_total = int(dmg_total) + int(rr.add)
			rider_parts = rr.parts  # Hex's necrotic beside Eldritch Blast's force (_rider_add)
	elif heal_to.size() or HealTo.spell_expr(ch, sp, -1, s.abilities) != "":
		var hx := HealTo.spell_expr(ch, sp, got, s.abilities)
		# Power Word Heal (2024): "all its Hit Points" (data/srd_spells.json healing "all"): no
		# roll, more than anyone's maximum (a heal stops at the maximum).
		# The Life domain (core/heal_to.gd life): Supreme Healing rolls nothing, Disciple of Life adds to each.
		var life := HealTo.life(ch, maxi(got, int(U.num(sp.get("level")))) if int(U.num(sp.get("level"))) > 0 else 0, str(spent.get("key", "")) != "")
		var r: Array = ["all their hit points", 999] if hx == "all" else (HealTo.highest(hx) if life.most else await _roll_text_real(hx, "%s healing" % sp.name))
		if hx != "all" and HealTo.pool_of(sp) <= 0:
			r = HealTo.with_life(r, int(life.add))
		lines.append(["Heals " + r[0] + (", divided" if HealTo.pool_of(sp) > 0 else ""), heal_col()])
		if life.most and hx.contains("d"):
			lines.append(["Supreme Healing: the most the dice can give", t.text2])
		dmg_total = r[1] if hx != "all" else null
		# To whoever it's for: you at once, a player's device, the DM's for a creature (core/heal_to.gd).
		var neth = _table()
		var ends: Array = SrdSpells.ends_of(ch, str(sp.name))  # Heal: Blinded, Deafened, 2024 Poisoned
		var heal_id := ""
		if SrdSpells.called(str(sp.name)) == "Prayer of Healing" and _rules() == "2024":  # and a short rest's benefits, each
			prays = heal_to.any(func(x): return str(x.get("kind", "me")) == "me") and U.dg(ch, "state").get("prayed", false) != true
			heal_to = heal_to.map(func(x): return (x as Dictionary).merged({"rest": true}))
		for tg in heal_to:
			var share := int(tg.get("share", r[1]))  # Mass Heal's points, divided
			if share <= 0:
				continue
			if tg.has("share") and int(life.add) > 0:
				share += int(life.add)
				lines.append(["%d with Disciple of Life" % share, t.text2])
			var gv: Dictionary = HealTo.give(neth, ch, tg, share, str(sp.name), "" if hx == "all" else (str(share) if tg.has("share") else str(r[0])),
				ends if str(tg.kind) != "me" else ends.filter(func(c): return Play.has_condition(ch, str(c))))
			var gl := str(gv.line)
			# One other player or creature: the DM's Undo of it gives back the slot and the action
			# (core/table_net.gd heal_back). Several (Mass Cure Wounds): one slot for all, kept spent.
			if neth != null and heal_to.size() == 1 and str(tg.get("kind", "")) in ["player", "token", "me", "other"]:
				heal_id = str(gv.get("id", ""))
				neth.heal_spent_keep(heal_id, did_as, spent, "ready" if rd else "bonus" if ct.contains("bonus") else ("" if ct.contains("reaction") or ct.contains("minute") or ct.contains("hour") else "action"))
			if hx == "all":
				gl = gl.replace("+999 HP", "all their hit points")  # Power Word Heal: not a number
			lines.append([gl, heal_col() if str(tg.kind) == "me" else t.text])
		if int(life.back) > 0 and heal_to.any(func(x): return str(x.get("kind", "me")) != "me" and int(x.get("share", 1)) > 0):
			var bh: Dictionary = HealTo.give(neth, ch, {"kind": "me"}, int(life.back), "Blessed Healer")
			lines.append(["Blessed Healer: " + str(bh.line), heal_col()])
			if neth != null:
				neth.heal_spent_also(heal_id, str(bh.get("id", "")))  # the DM's Undo of the heal takes this one too
	if prays:
		lines.append(["A short rest's benefits too: %s are back. Once until a long rest." % _short_back().to_lower(), t.success])
	var pool_n := 0
	var pool_rolls := []
	if pool_on:
		var pr: Array = await _roll_text_real(HpPool.dice(str(sc.pool), str(sc.get("pool_up", "")), maxi(got, int(sp.level)) - int(sp.level)), "%s: the hit points it can affect" % sp.name)
		pool_n = int(pr[1])
		pool_rolls.append(CombatLog.roll("hit points", str(pr[0])))
		lines.append(["Hit points it can affect: %s" % pr[0], dmg_col()])
		var pool_hid := _sightless()
		var in_it: Array = (place.get("monsters", []) + place.get("allies", [])).filter(func(tk): return tk is Dictionary and not pool_hid.call(tk))
		lines.append([("The DM's card shares them out over %s, the lowest hit points first" % ", ".join(in_it.map(func(tk): return "you" if tk.get("me", false) else str(tk.get("name", ""))))) if in_it.size() \
			else ("Nobody you can see is in it" if place.has("origin") else "Lowest current hit points first: each creature with no more than what's left is %s, and its hit points come off the total" % " and ".join(sc.cond).to_lower()), t.text2])
	if ends_one != "":
		var gr: Dictionary = HealTo.give(_table(), ch, ends_to if not ends_to.is_empty() else {"kind": "me"}, 0, str(sp.name), "", [ends_one])
		if _table() != null:
			_table().heal_spent_keep(str(gr.get("id", "")), did_as, spent, "ready" if rd else "" if ct.contains("reaction") or ct.contains("minute") or ct.contains("hour") else ("bonus" if ct.contains("bonus") else "action"))
		lines.append([str(gr.line), heal_col()])
		for x in ends_more:
			lines.append([str(HealTo.give(_table(), ch, x[0], 0, str(sp.name), "", [x[1]]).line), heal_col()])
	if multi and sp.get("attack") != null:
		Play.set_next_roll(ch, "")
	var sec: Dictionary = SrdSpells.second_of(ch, str(sp.name), maxi(got, int(sp.level))) if when == "again" else {}
	var net_b = _table()
	var burst_table: bool = net_b != null and net_b.role != "" and not net_b.is_dm()
	if when == "again" and sp.computed.damage != null:
		# Its damage again on later turns, at this slot's dice, with no new slot (roll_later; Duet's SRD
		# gaps, 2026-12-20, #5: casting it again was the only way, a second slot spent).
		i = _spell_again(i, sp)
		if i >= 0:
			ch.spells[i]["castAt"] = maxi(got, int(sp.level))
			if cloud.size():
				ch.spells[i]["cloud"] = cloud  # it stays there: the later bolts go by it (_bolt_place)
			else:
				ch.spells[i].erase("cloud")  # (an earlier casting's)
			if SrdSpells.later_only(ch, str(sp.name)):
				ch.spells[i]["castOn"] = _this_turn()
		if sec.is_empty():
			if not sp.get("concentration"):
				SrdSpells.start_later(ch, str(sp.name))  # on the status row, as below
			lines.append([again_words(SrdSpells.again_cost(ch, str(sp.name)), sp.get("concentration") == true), t.text2])
		elif sec.get("now", false) and not burst_table:  # Ice Knife away from a table: its burst with it
			var bt := str(into[1]) if into.size() and str(sec.type) == str(into[0]) else str(sec.type)  # (Transmuted Spell)
			var br: Array = await _roll_text_real(_second_more(i, sp, bt, str(sec.dice)), "%s, the burst" % sp.name)
			lines.append(["It bursts, hit or miss: %s %s, %s DC %d or nothing, for it and each creature within 5 ft" % [br[0], bt, str(sec.save).to_upper(), int(U.orv(sp.computed.get("dc"), 0))], dmg_col()])
		elif not (spell_nat1 and not sec.get("now", false)):
			if not sp.get("concentration"):
				SrdSpells.start_later(ch, str(sp.name))  # on the status row: no concentration line to hold it
			if not sec.get("now", false):
				lines.append([second_words(sec, _second_dice(sp, sec), sp.get("concentration") == true), t.text2])
	if out:
		Play.end_concentration(ch)  # not held any more; what it concentrates on itself begins now
	var held := _concentrate_on(sp, maxi(got, int(U.num(sp.get("level")))))
	if rd and not sp.get("concentration"):
		lines.append_array(_ready_held())
	if held != "":
		lines.append([held, t.success])
	elif sp.get("concentration"):  # a slot high enough to free it (Bestow Curse at 5; Duet, 2026-12-23)
		var how_long := SrdSpells.no_conc(ch, str(sp.name), maxi(got, int(U.num(sp.get("level")))))
		lines.append(["No concentration with this slot: it lasts %s" % how_long, t.success])
	if hurled:
		ItemPlay.broken_by(ch, "hurl")  # one lit before: "ends if you cast it again"
	else:
		lines.append_array(await _buff_cast(_spell_again(i, sp), sp, got, buff_ans))  # what it does to its targets (data/in_app.json "buff")
	ItemPlay.broke_from.append_array(let_go)
	if SrdSpells.called(str(sp.name)) == "Goodberry":
		var had = U.ag(ch, "items").filter(func(it): return it is Dictionary and str(it.get("name", "")) == "Goodberry")
		if had.size():
			had[0]["quantity"] = int(U.num(had[0].get("quantity"))) + 10
		else:
			Play.add_item(ch, {"name": "Goodberry", "quantity": 10, "magic": true, "type": "Adventuring Gear",
				"description": "%s, eat one: it restores 1 hit point and feeds you for a day. They lose their magic 24 hours after the spell was cast." % ("As a Bonus Action" if _rules() == "2024" else "As an action")})
		lines.append(["Ten berries in your Gear: each heals 1 hit point", t.success])
	if SrdSpells.called(str(sp.name)) == "Expeditious Retreat" and netc != null and not netc.my_turn().is_empty():
		netc.my_turn()["dash"] = int(netc.my_turn().get("dash", 0)) + 1  # it's the Dash action too; again from the bonus actions (core/bonus.gd)
		netc.my_turn()["bonus_undo"] = {"dash": true}  # "Not used after all" takes it back
		netc.turn_changed.emit()
		lines.append(["You Dash: your movement this turn doubles", t.accent])
	var steed_was := str(Steed.of(ch).get("id", ""))
	if not InApp.steed_of(str(sp.name), _rules()).is_empty():
		lines.append_array(await _steed_cast(maxi(got, int(sp.level))))  # Find Steed (core/steed.gd)
	var steed_new := not Steed.of(ch).is_empty() and str(Steed.of(ch).get("id", "")) != steed_was
	# inApp tags (the user's idea, 2026-12-08): a mark asks who it's on (its dice only on that one);
	# a lasting one (Divine Favor in 5.2) stays on until it's ended or this fight is over.
	var tg := SrdSpells.tags(ch, str(sp.name))
	if "mark" in tg:
		var who := await _pick_mark(str(sp.name), HealPick.reach_of(sp))
		if who != "":
			lines.append(["Marked: " + who, t.accent])
		if who != "" and SrdSpells.called(str(sp.name)) == "Hex":
			var ab_h := await _ask_type(str(sp.name), ["Strength", "Dexterity", "Constitution", "Intelligence", "Wisdom", "Charisma"], "", {}, "disadvantage on which checks?", "%s has disadvantage on ability checks with it." % who)
			if ab_h != "":
				lines.append(["Its %s checks have disadvantage" % ab_h, t.accent])
				if netc != null and netc.role != "":
					netc.log_put({"k": "fight", "text": "%s's Hex on %s: disadvantage on its %s checks." % [str(U.dg(ch, "identity").get("name", "")), who, ab_h], "at": Time.get_unix_time_from_system()})
	if "lasts" in tg:
		var rounds := SrdSpells.rounds_of(str(sp.get("duration", "")))
		SrdSpells.start_lasting(ch, str(sp.name), _fight_id(), maxi(0, _fight_round()), rounds)
		lines.append(["%s is on for %s, or until you end it" % [sp.name, str(sp.get("duration", "")).to_lower() if str(sp.get("duration", "")) != "" else "1 minute"], t.success])
	# A teleport (data/in_app.json: Misty Step, 30 ft; the user, 2026-12-09: it "didn't do
	# anything"): at a table with your token on its map, the map comes up with the squares in reach
	# lit, and the move there spends no feet. Elsewhere it says how far.
	var jump_ft := InApp.teleport_in(sp)
	var jump_go := false
	if jump_ft > 0:
		var netj = _table()
		jump_go = netj != null and netj.role != "" and str(netj.shared_file) != "" and not load("res://ui/table_map.gd").my_token(netj).is_empty()
		lines.append(["Teleport: move your token to a lit square on the map, up to %d ft away" % jump_ft if jump_go else "You teleport up to %d ft, to a space %s" % [jump_ft, InApp.teleport_where(sp)], t.accent])
	i = _spell_again(i, sp)
	var raw: Dictionary = ch.spells[i] if i >= 0 else sp
	var isp = raw.get("item")
	var head: String = sp.name + at + (" · level %d slot" % got if got > 0 and int(sp.level) > 0 and str(spent.get("key", "")) != "" and not (isp is Dictionary) else "")
	if isp is Dictionary:  # from an item (core/item_spells.gd)
		head = sp.name + at + (" · level %d" % got if got > int(sp.level) else "")
		lines.append([("From %s: the scroll is used up." % isp.name) if isp.get("scroll", false) else ("From %s%s." % [isp.name,
			(": %d charge%s spent" % [int(isp.n), "" if int(isp.n) == 1 else "s"]) if int(isp.n) > 0 else ""]), t.text2])
	# A free cast (2024's Favored Enemy, a feat's or a species' spell, its own uses): said, with how
	# many are left; a slot once they're gone says its level above (Duet's SRD gaps, 2026-12-20, #23).
	if spent.has("mats"):  # Revivify's diamond (core/materials.gd)
		if spent.mats.any(func(r): return r.has("points")):
			var sn: Dictionary = Bn.sorcery(ch)
			lines.append(["Subtle Spell: no materials, 1 sorcery point (%d left)" % maxi(0, int(sn.get("max", 0)) - int(sn.get("used", 0))), t.accent])
		else:
			lines.append(["Used up: %s" % Materials.words(spent.mats), t.accent])
	if spent.has("uses") or spent.has("free"):
		lines.append([Play.free_words(Play.free_cast(ch, raw)), t.text2])
	if spent.has("once"):
		lines.append([Play.free_words({"name": spent.name}), t.text2])
	if quick:
		var qn: Dictionary = Bn.sorcery(ch)
		lines.append(["Quickened Spell: your bonus action, %d sorcery points (%d left)" % [int(Bn.QUICK_COST), maxi(0, int(qn.get("max", 0)) - int(qn.get("used", 0)))], t.text2])
	lines.append_array(_meta_lines(sp, meta, {"heavy": heavy, "into": into, "twin": twin, "at": at, "place": place, "careful": careful, "alone": alone, "asked": twin_of.size() == 2, "by_mats": by_mats, "lv": maxi(got, int(sp.level)), "plain": plain_sp}))
	# A condition on a failed save (data/in_app.json "save_cond": Hold Person's Paralyzed): to the DM's
	# card, which rolls the save; no damage now (Web's fire comes later: sc_on). At the creature aimed at
	# (_aim_first).
	var sc_conds := []
	if sc_on:
		sc_conds = (sc.get("cond", []) as Array).duplicate()
		if sc.get("fails") is Array:  # Bestow Curse: which one, in words on the DM's card
			var fp := await _ask_type(str(sp.name), sc.fails, "", {}, "which curse?", "Your pick: it has that curse if it fails the save.")
			if fp != "":
				sc["fail"] = fp
		var sc_hid := _sightless()
		var sc_names: Array = (foes if by_who else _save_cond_to(place) + sc_more).filter(func(tk): return not sc_hid.call(tk)).map(func(tk): return str(tk.get("name", "")))
		if sc.get("no_save", false) == true:
			lines.append(["%s%s (no save: the DM's card has it)" % [", ".join(sc_names) + ": " if sc_names.size() else "", _sc_words(sc, sc_conds)], t.text2])
		elif sc_conds.size() and sc_names.size():
			lines.append(["%s: on a failed %s save, %s (the DM's card rolls it)" % [", ".join(sc_names), str(sp.save).to_upper(), _sc_words(sc, sc_conds)] if not (sc.get("at_turn", false) and _fight_id() != "") else "%s: a %s save as its turn starts there, or %s (the DM's card rolls it then)" % [", ".join(sc_names), str(sp.save).to_upper(), _sc_words(sc, sc_conds)], t.text2])
		elif sc_conds.size():
			lines.append(["On a failed %s save: %s" % [str(sp.save).to_upper(), _sc_words(sc, sc_conds)], t.text2])
		elif str(sc.get("fail", "")) != "":  # no condition of the rules: in words (2024 Phantasmal Force)
			lines.append(["%sn a failed %s save, %s%s" % [", ".join(sc_names) + ": o" if sc_names.size() else "O", str(sp.save).to_upper(), sc.fail,
				" (the DM's card rolls it)" if sc_names.size() else ""], t.text2])
		var caught: Array = (place.get("allies", []) as Array).filter(func(tk): return not (place.get("safe") is Dictionary and place.safe.has(str(tk.get("id", "")))) \
			and not (sc.get("not_me", false) == true and tk.get("me", false))).map(func(tk): return "you" if tk.get("me", false) else str(tk.get("name", "")))
		if caught.size():
			lines.append(["In it too, each with a save of their own: %s" % ", ".join(caught), t.danger])
	if sc_then != "" and (dmg_total != null or hit_total != null) and not spell_nat1:
		lines.append([("If it hits: " if sp.get("attack") != null else "Then: ") + sc_then + " (the DM does that save)", t.text2])
	var sc_w := _sc_words(sc, sc.get("cond", []))
	if (sc_dmg or (sc_hit and not sc.get("choose") is Dictionary)) and sc_w != "":
		lines.append([("If it hits, also: %s" % sc_w) if sp.get("attack") != null else ("On a failed %s save, also: %s" % [str(sp.save).to_upper(), sc_w]), t.text2])
	var sc_send: bool = sc_conds.size() > 0 or (sc_on and str(sc.get("fail", "")) != "")
	if lit == "me" and _table() != null:
		if sun_n == "Daylight":
			_table().light_my_token("daylight")
		else:
			_table().light_my_token(Shine.kind(sun_n, maxi(got, int(sp.level))), sun_n)
		lines.append(["Its light is on your token on the map; your Light button %s it%s." % (["covers", ""] if sun_n == "Continual Flame" else ["puts", " out"]), t.success])
	if lit == "spot" and sun_n == "Daylight":
		if sun.has("origin") and _table() != null and _table().role != "":
			var shines := Veils.line(_table(), sp, _who(), sun)
			shines.erase("veil")
			_table().log_put(shines.merged({"stays": Lying.stays(_table(), str(sp.name), false, _rules()).merged({"lv": maxi(got, int(sp.level))})}))
			lines.append(["It lights the map there for an hour", t.success])
		else:
			lines.append(["Where it shines is the DM's to light", t.text2])
	elif lit in ["them", "spot"]:
		lines.append_array(_shine_put(sp, maxi(got, int(sp.level)), shines_on, sun))
	var foggy := _lit_in_fog(lit, shines_on, sun)
	if foggy != "":
		lines.append([foggy, t.text2])
	lines.append_array(_veil_send(sp, veil, maxi(got, int(sp.level))))
	if wall.has("wall") and _table() != null and _table().role != "":
		var burns := SpellWalls.hurt(str(sp.name), _rules(), int(U.num(U.orv(sp.computed.get("dc"), 0))), maxi(got, int(sp.level)))
		if into.size() and str(burns.get("type", "")) == str(into[0]):  # Transmuted Spell
			burns["type"] = str(into[1])
		_table().log_put(SpellWalls.line(_table(), str(sp.name), _who(), wall.wall, sp.get("concentration", false) == true, _rules(), {}, {"h": burns, "hot": wall.get("hot", [])}))
		lines.append(["It stands on the map till it ends", t.text2])
	if str(sp.name) in ["Counterspell", "Dispel Magic"]:
		lines.append_array(_stops_words(sp, foe, maxi(got, int(sp.level))))
	if sp.computed.damage != null and SrdSpells.then_of(ch, str(sp.name), int(U.orv(sp.computed.get("dc"), 0))) != "":
		lines.append([_cap(SrdSpells.then_of(ch, str(sp.name), int(U.orv(sp.computed.get("dc"), 0)))), t.text2])
	if lines.is_empty():
		lines.append(["Cast." if int(sp.level) == 0 else "Slot spent.", t.text])
	if spoke:
		lines.append(["Its words give you away: you're not hidden any more", t.text2])
	if unseen.size():
		lines.append(["Casting ends your %s" % " and ".join(unseen) + (": you're visible" if unseen != ["Sanctuary"] else ""), t.text2])
	if int(sp.level) > 0 or sp.get("concentration") or later_dice != "" or when == "again" or unseen.size() or spoke or held != "" or not InApp.buff_of(str(sp.name), _rules()).is_empty() or unlit or lit != "":  # (Mending: a cantrip of a minute; Shillelagh: the staff's line)
		_changed()
	else:
		_changed_quiet()
	var dcol: Color = heal_col() if sp.computed.damage == null else dmg_col()
	var total := []
	if hit_total != null:
		total.append([str(hit_total), hit_col()])
	if dmg_total != null:
		if total.size():
			total.append([" / ", t.text2])
		total.append([str(int(dmg_total) + dmg2) if dmg2 > 0 else str(dmg_total), dcol])
	if steed_new:  # (where to find it was said for 4 seconds, and missed: the user, 2026-12-29)
		_box_was = {}
		_dice_go()
		_hand.then(_steed_asks.bind({"id": str(Steed.of(ch).id), "title": head, "lines": lines}))
	else:
		_toast(head, lines, total, 9.0 if later_dice != "" or foggy != "" else 4.0)  # longer: it's a thing to remember
	if jump_go:
		_start_jump(str(sp.name), jump_ft, InApp.teleport_where(sp))
	if prays:
		hit_dice_now(str(sp.name))
	_heavy = str(heavy[0]) if heavy.size() else ""
	_lv_of[str(sp.name)] = maxi(got, int(sp.level)) if not pw or int(sp.level) > 0 else 9  # (a power is no low-level spell for a rakshasa to shrug off)
	if later_dice != "":
		# In the table's history too, for the player and the DM (the user, 2026-12-09: "a notification
		# showed and logged"): on the area's line when it was placed, else a line of its own.
		if when == "later" and place.has("origin") and sc_send:
			pass  # with its condition, below: one line in the history
		elif when == "later" and place.has("origin"):
			_send_area(sp, place, 0, str(U.orv(sp.computed.damage.get("type"), "")).to_lower(), {}, true, later_dice)
		else:
			var netl = _table()
			if netl != null and netl.role != "":
				netl.log_put({"k": "later", "who": str(U.dg(ch, "identity").get("name", "")), "name": str(sp.name), "dice": later_dice, "when": when,
					"at": Time.get_unix_time_from_system()})
	if not spray.is_empty():
		var sh := {"save_ab": str(U.orv(sp.get("save"), "dex")), "dc": int(U.orv(sp.computed.get("dc"), 0)), "half": true}
		if place.has("origin"):
			_send_area(sp, place, 0, "", sh.merged({"each": spray.each}))
		else:
			for x in spray.each.values():
				_send_attack(str(sp.name), null, false, int(x.dmg), str(x.type), true, sh.merged(x))
	if sp.computed.damage != null and dmg_total != null:
		var saves := _spell_saves(sp)
		var how := {}
		if saves:
			# The DM's device rolls the monster's save against this DC; half on a save when the spell says so.
			how = {"save_ab": str(U.orv(sp.get("save"), "")), "dc": int(U.orv(sp.computed.get("dc"), 0)), "half": SrdSpells.half(sp) or ClassPlay.potent_cantrip(ch, sp, "save")}
		if spell_rolls.size():
			how["rolls"] = spell_rolls
		if not SaveEdge.kind(str(sp.name), _rules()).get("max", []).is_empty():
			how["dmg_max"] = SrdSpells.most(_dice_at(sp, maxi(got, int(sp.level))))  # 2014 Blight, on a plant
		if dmg2 > 0:
			how.merge({"dmg2": dmg2, "type2": type2})  # each monster's row on the DM's card, each player caught in it (take_hit)
		if not rider_parts.is_empty():
			how["parts"] = rider_parts
		var then := SrdSpells.then_of(ch, str(sp.name), int(U.orv(sp.computed.get("dc"), 0)))
		if then != "" or sc_then != "":
			how["then"] = then if then != "" else sc_then  # on the DM's card (Heat Metal's save to keep hold of it)
		how.merge(SrdSpells.leaves(ch, str(sp.name)))
		if sc_dmg:
			how.merge(_sc_how(sp, sc, sc.get("cond", [])))  # its half on a save stays as it is
		if place.has("origin"):
			_send_area(sp, place, int(dmg_total), str(U.orv(sp.computed.damage.get("type"), "")).to_lower(), how)  # how: its save, if any, and its dice
			how.erase("rolls")  # (said once, on the first)
			for p2 in swarm:
				_send_area(sp, p2, int(dmg_total), str(U.orv(sp.computed.damage.get("type"), "")).to_lower(), how)
		elif multi and sp.get("attack") != null:
			for ray in rays:  # Scorching Ray: a row each on the DM's card, each with its own roll
				_send_attack(str(sp.name), int(ray.roll), ray.crit, int(ray.dmg), str(U.orv(sp.computed.damage.get("type"), "")).to_lower(), false,
					{"aim": ray.aim, "rolls": ray.rolls, "parts": ray.parts, "critical": ray.critical}.merged(_emp_watch(1 if ray.get("emp", false) else 0)))
		elif not dart_to.is_empty():  # Magic Missile at several: each with its own darts
			for id in dart_to:
				_send_attack(str(sp.name), null, false, int(dart_to[id].dmg), str(U.orv(sp.computed.damage.get("type"), "")).to_lower(), saves, how.merged({"aim": {"id": id, "name": dart_to[id].name}, "rolls": _said_rolls([dart_to[id].line])}, true))
		elif not sp.get("spare", false):
			how["critical"] = spell_crit or spell_auto
			how["mastery"] = Mastery.of_spell(str(sp.name), _rules())  # what a cantrip leaves on it (Ray of Frost)
			if hit_total != null:
				how.merge(_emp_watch(emp_n, miss_half))
			if miss_half:
				how["miss_half"] = true  # the DM's card: half of it on "It misses"
				if spell_nat1:
					how["nat1"] = true
			var pals := ticked.filter(func(x): return x.get("pal", false) == true)
			if pals.size():  # the players in it, you too: their own save on their own device, as in a Fireball
				_send_area(sp, {"listed": true, "monsters": [], "allies": pals, "safe": {}}, int(dmg_total), str(U.orv(sp.computed.damage.get("type"), "")).to_lower(), how)
			for tk in ticked.filter(func(x): return x.get("pal", false) != true) if tick_on else [{}] + leap_to + (sc_more if sc_dmg else []):  # Chain Lightning: the same roll for each, each with a save of its own
				_send_attack(str(sp.name), int(hit_total) if hit_total != null else null, spell_crit, int(dmg_total), str(U.orv(sp.computed.damage.get("type"), "")).to_lower(), saves, how.merged({"aim": tk}))
	if sc_hit and hit_total != null and not spell_nat1 and not sc.get("choose") is Dictionary:  # (2014 Contagion asks which first, below)
		var sc_h := _sc_how(sp, sc, sc.get("cond", []))
		sc_h.erase("save_ab")  # no save at the cast: the card compares the roll with its AC
		sc_h.erase("dc")
		_send_attack(str(sp.name), int(hit_total), spell_crit, 0, "", false, sc_h.merged({"rolls": spell_rolls}))
	if sc_then != "" and hit_total != null and not spell_nat1 and sp.computed.damage == null:  # no damage: its save after the hit alone
		_send_attack(str(sp.name), int(hit_total), spell_crit, 0, "", false, {"then": sc_then, "rolls": spell_rolls})
	if pool_n > 0 and place.has("origin"):
		_send_area(sp, place, 0, "", _sc_how(sp, sc, sc.cond).merged({"save_only": true, "pool": pool_n, "unmoved": sc.get("unmoved", []), "rolls": pool_rolls}))
	if sc_send:
		var sc_x := _sc_how(sp, sc, sc_conds)
		if place.has("origin"):
			_send_area(sp, place, 0, str(U.orv(U.dg(sp.computed, "damage").get("type"), "")).to_lower(), sc_x.merged({"save_only": true}), when == "later", later_dice)
		for tk in foes if by_who else (_save_cond_to(place) if not place.has("origin") else []) + sc_more:
			_send_attack(str(sp.name), null, false, 0, "", sc_x.has("save_ab"), sc_x.merged({"aim": tk}))  # a row each on the DM's card
	# 2014 Contagion: an attack with no damage, and on a hit "a disease of your choice", on the DM's card (the read of
	# 2026-12-25: the to-hit was rolled and nothing went).
	if ill != "" and hit_total != null and not spell_nat1:
		_send_attack(str(sp.name), int(hit_total), spell_crit, 0, "", false, _sc_how(sp.merged({"save": null}, true), sc.choose[ill].merged({"three": sc.get("three")}), sc.choose[ill].get("cond", [])).merged({"rolls": spell_rolls}))
	if not twin.is_empty():
		await _twin_attack(sp, twin, maxi(got, int(sp.level)), sc if sc_dmg or sc_hit else {}, miss_half)
	if orb != "":
		await _orb_leaps(sp, maxi(got, int(sp.level)), orb)
	if str(sp.name) == "Telekinesis" and sc.is_empty():
		await _grip_contest(sp)
	if sec.get("now", false) and burst_table:  # Ice Knife's burst: who's within 5 ft of it, asked now
		await roll_later(_spell_again(i, sp))
	if str(sp.name) in ["Counterspell", "Dispel Magic"]:
		await _stops(sp, foe, maxi(got, int(sp.level)))
	# A weapon it summons (Spiritual Weapon): on the map beside its target, then sent each turn.
	if SrdSpells.SUMMONS.has(SrdSpells.called(str(sp.name))):
		i = _spell_again(i, sp)
		if i >= 0:
			_summon_start(i, maxi(got, int(sp.level)))
	if hand in ["Push", "Grapple"]:
		var to: Dictionary = _table().my_target() if at != "" and _table() != null else {}
		await _hand_form(hand, s.spells[i], maxi(got, int(sp.level)), to if not to.is_empty() else {"skip": true})
	elif hand == "Guard":
		_toast(str(sp.name) + at, "It stands in the way: half cover for you.", "")
	_heavy = ""
	if SrdSpells.DCS.has(str(sp.name)) and not patron:
		await _own_save(sp)

# ---------- Metamagic on it (core/metamagic.gd; the user's pick A, 2026-12-25) ----------
var _meta_on := {}  # what's tapped in the opened spell: {of (Materials.key), picks, why (a grey one tapped)}
var _heavy := ""  # whose saves against the spell being sent have disadvantage (Heightened): a token's id
var _emp_wait := []  # Empowered Spell on an attack the DM's device hasn't judged: [{log, n (points), back, ms}]

func _cha_mod() -> int:
	return int(U.dg(s.abilities, "cha").get("mod", 0))

# Why spell i can't be cast at this level with these, "" when it can.
func _meta_no(i: int, picks: Array, lv: int) -> String:
	var sp: Dictionary = s.spells[i]
	if not _beam_attack(sp).is_empty():
		return "Eldritch Blast's beams can't take Metamagic here yet: tell the DM."
	if str(sp.name) == "True Strike" and _rules() == "2024" and picks != ["Quickened"]:
		return "True Strike is your weapon's attack: only Quickened goes on it here."
	return Metamagic.stop(ch, sp, picks, lv)

# A level tapped in the opened spell, with what's lit above it. Lit no more once it's cast (_cast).
func _cast_meta(i: int, at_level: int, pact := false) -> void:
	var sp: Dictionary = s.spells[i]
	var picks := _meta_picks(sp)
	if picks.is_empty():
		await _cast(i, at_level, false, false, pact)
		return
	if "Subtle" in picks:
		Materials.subtle = Materials.key(sp)
	await _cast(i, at_level, false, false, pact, picks)
	if "Subtle" in picks:
		Materials.subtle = ""

func _meta_picks(sp: Dictionary) -> Array:
	return U.ag(_meta_on, "picks").duplicate() if str(_meta_on.get("of", "")) == Materials.key(sp) else []

# The opened spell's Metamagic row: a button for each option known, grey when it isn't for this spell (tapped, it says
# why), and what the lit one does. Null for one who knows none.
func _meta_box(i: int) -> Control:
	var sp: Dictionary = s.spells[i]
	var known: Array = Metamagic.known(ch)
	if known.is_empty() or (int(sp.level) > 0 and not sp.prepared):
		return null
	var pts: Dictionary = Metamagic.points(ch)
	var lv := _cast_level(i, -1)
	var picks := _meta_picks(sp)
	var v := K.VB(6)
	v.name = "Metamagic"
	v.add_child(K.HB(8, [K.expand(K.L("METAMAGIC", t.fb, 12, t.accent)), K.L("%d of %d points" % [int(pts.left), int(pts.max)], t.fb, 13, t.text2)]))
	var flow := K.flow(8)
	for n in known:
		var why := _meta_no(i, [n], lv)
		var on: bool = n in picks
		var b := K.P({"fill": t.accent if on else Color(0, 0, 0, 0), "radius": 15, "border": t.accent if on else Color(t.text2, 0.3 if why != "" else 0.9), "bw": 1.3},
			K.L("%s · %d" % [n, Metamagic.cost(ch, n, lv)], t.fb, 14, t.bg.fill2 if on else (Color(t.text2, 0.5) if why != "" else t.text)), [11, 6, 11, 6])
		b.name = "Meta_" + n
		K.on_tap(b, _meta_tap.bind(i, n, why))
		flow.add_child(b)
	# 2014's Elemental Affinity (core/effects.gd): resistance to the spell's type for an hour, with a spell that deals it.
	var ea := Effects.AFFINITY
	if ea in Effects.toggles(ch) and sp.computed.damage != null and str(U.orv(sp.computed.damage.get("type"), "")).to_lower() == ClassPlay.affinity(ch):
		var ea_on := Effects.is_on(ch, ea)
		var eb := K.P({"fill": t.accent if ea_on else Color(0, 0, 0, 0), "radius": 15, "border": t.accent if ea_on else Color(t.text2, 0.9), "bw": 1.3},
			K.L("Resist %s%s" % [ClassPlay.affinity(ch), "" if ea_on else " · 1"], t.fb, 14, t.bg.fill2 if ea_on else t.text), [11, 6, 11, 6])
		eb.name = "Meta_Affinity"
		K.on_tap(eb, func():
			var said_ea := "" if Effects.is_on(ch, ea) else _fx_switch(ea, true)
			_toast(ea, said_ea if said_ea != "" else Effects.text(ch, ea), ""))
		flow.add_child(eb)
	v.add_child(flow)
	var said := str(_meta_on.get("why", "")) if str(_meta_on.get("of", "")) == Materials.key(sp) else ""
	if said == "" and picks.size():
		said = " ".join(picks.map(func(n): return "%s: %s." % [n, Metamagic.does(ch, sp, n, _cha_mod())])) + (" Now tap a level to cast it." if int(sp.level) > 0 else " Now tap Cast.")
	if said != "":
		var l := K.L(said, t.fb, 13, t.text2 if str(_meta_on.get("why", "")) != "" else t.text, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})
		l.name = "MetaSaid"
		v.add_child(l)
	return v

func _meta_tap(i: int, n: String, why: String) -> void:
	var sp: Dictionary = s.spells[i]
	var picks := _meta_picks(sp)
	if n in picks:
		picks.erase(n)
		why = ""
	elif why == "":
		if picks.size() >= Metamagic.most(ch):
			picks.pop_front()  # one at a time (two with Sorcery Incarnate)
		picks.append(n)
	_meta_on = {"of": Materials.key(sp), "picks": picks, "why": why}
	rebuild()

# Careful Spell with no map on this screen: whose saves it makes, one tap each. False: closed, not cast.
func _careful_ask(what: String, place: Dictionary, n: int) -> bool:
	var hid := _sightless()
	var left: Array = ((place.get("allies", []) as Array) + (place.get("monsters", []) as Array)).filter(func(tk): return not tk.get("me", false) and not hid.call(tk))
	var safe := {}
	while left.size() and safe.size() < n:
		var words := {"done": "That's all" if safe.size() else "Nobody"}
		for tk in left:
			words[str(tk.id)] = str(tk.get("name", "?"))
		var got := await _ask_type(what, left.map(func(tk): return str(tk.id)) + ["done"], "", words, "whose save does Careful Spell make?", "%d of %d picked." % [safe.size(), n])
		if got == "":
			return false
		if got == "done":
			break
		safe[got] = true
		left = left.filter(func(tk): return str(tk.id) != got)
	place["safe"] = safe
	return true

# One ticked as caught by a wall (ui/heal_pick.gd's rows): a creature as it is, a player (you too: "pal") as their
# token, for _send_area. (Found 2026-12-27: a ticked player was dropped, and took nothing.)
func _ticked_one(x: Dictionary) -> Dictionary:
	if str(x.kind) == "token":
		return x
	var me: bool = str(x.kind) == "me"
	var tk: Dictionary = x.get("tk", {}) if x.get("tk") is Dictionary else {}
	return {"pal": true, "me": me, "id": str(tk.get("id", "")), "owner": "" if me else str(x.get("id", "")), "name": str(U.dg(ch, "identity").get("name", "You")) if me else str(x.get("name", "?"))}

# Heightened Spell: which one of those it's cast on. {to: [id, name]}, {} with nobody known, or {cancel: true}.
func _heavy_ask(sp: Dictionary, place: Dictionary, swarm: Array, ticked: Array, more: Array, aimed: bool, not_me: bool) -> Dictionary:
	var all := []
	var hid := _sightless()
	if place.has("origin"):
		for p in [place] + swarm:
			for tk in (p.get("monsters", []) as Array) + (p.get("allies", []) as Array):
				if tk is Dictionary and not U.dg(p, "safe").has(str(tk.get("id", ""))) and not hid.call(tk) and not (not_me and tk.get("me", false)):
					all.append([str(tk.get("id", "")), "You" if tk.get("me", false) else str(tk.get("name", "?"))])
	elif ticked.size():
		all = ticked.map(func(x): return [str(x.get("id", "")), str(x.get("name", "?"))])
	elif aimed and _table() != null and not _table().my_target().is_empty():
		all = ([_table().my_target()] + more).map(func(x): return [str(x.get("id", "")), str(x.get("name", "?"))])
	if all.size() < 2:
		return {"to": all[0]} if all.size() else {}
	var words := {}
	for x in all:
		words[x[0]] = x[1]
	var got := await _ask_type(str(sp.name), words.keys(), "", words, "whose save has disadvantage?", "Heightened Spell: one of them.")
	return {"cancel": true} if got == "" else {"to": [got, words[got]]}

func _heavy_put(r: Dictionary, id: String) -> void:
	if _heavy == "" or id != _heavy or str(r.get("save_ab", "")) == "":
		return
	r["heavy"] = true
	if _rules() == "2024" and r.has("cond_again"):  # "Disadvantage on saves against the spell": the later ones too
		r["heavy_all"] = true
		r["cond_again"] = str(r.cond_again) + ", disadvantage"
	if _rules() == "2024" and r.has("cond_hurt"):
		r["cond_hurt"] = str(r.cond_hurt) + ", disadvantage"
	if _rules() == "2024" and r.has("cond_three"):
		r["cond_three"] = r.cond_three.merged({"again": str(r.cond_three.again) + ", disadvantage"}, true)

# Transmuted Spell: which type becomes which. []: closed, not cast.
# is_now: its type, when it's picked at the cast.
func _into_ask(sp: Dictionary, is_now := "") -> Array:
	var of: Array = Metamagic.changes(ch, sp) if is_now == "" else [is_now]
	var from := str(of[0])
	if of.size() > 1:
		from = await _ask_type(str(sp.name), of, "", {}, "which damage changes?", "Transmuted Spell: one type.")
		if from == "":
			return []
	var to := await _ask_type(str(sp.name), Metamagic.TYPES.filter(func(x): return x != from), "", {}, "its %s damage becomes?" % from, "Transmuted Spell. A tap casts it.")
	return [from, to] if to != "" else []

# What the Metamagic on this casting did, for its message, and the points it took.
func _meta_lines(sp: Dictionary, meta: Array, x: Dictionary) -> Array:
	var out := []
	var sum := 0
	if int(x.careful) > 0 and not ("Careful" in meta):
		out.append(["Careful Spell: nobody of yours to protect, so no point is spent", t.text2])
	if x.alone:
		out.append(["Twinned Spell: no second creature picked, so no point is spent", t.text2])
	for n in meta:
		if n == "Quickened" or (n == "Subtle" and x.by_mats):
			continue  # (said already)
		sum += Metamagic.cost(ch, n, int(x.lv))
		var said := Metamagic.does(ch, x.plain, n, _cha_mod())
		match n:
			"Careful":
				var safe := U.dg(x.place, "safe")
				if safe.size():
					var names: Array = ((x.place.get("allies", []) as Array) + (x.place.get("monsters", []) as Array)).filter(func(tk): return safe.has(str(tk.get("id", "")))).map(func(tk): return str(tk.get("name", "")))
					said = "%s: the save succeeds%s" % [", ".join(names), ", for half" if x.place.get("careful", false) and SrdSpells.half(sp) else ""]
				else:
					said += ". Tell the DM who"
			"Heightened":
				said = "%s with disadvantage" % (("your save is" if x.heavy[1] == "You" else "%s saves" % x.heavy[1])) if (x.heavy as Array).size() else said + ". Tell the DM who"
			"Transmuted":
				said = "%s damage, not %s" % [str(x.into[1]), str(x.into[0])]
			"Twinned":
				if not x.asked:
					said += ". Tell the DM who"
		out.append(["%s Spell: %s" % [n, said], t.accent])
	if sum > 0:
		out.append(["%s spent, %d left" % [Metamagic.points_said(sum), int(Metamagic.points(ch).get("left", 0))], t.text2])
	return out

# 2024's Chromatic Orb: "If you roll the same number on two or more of the d8s, the orb leaps to a different target of your
# choice within 30 feet of the target. Make an attack roll against the new target, and make a new damage roll": as many
# leaps as the slot's level, each creature once. The DM says what hit, so a miss is "That's all".
func _orb_leaps(sp: Dictionary, lv: int, dice: String) -> void:
	await _dice_wait()
	var net = _table()
	var first: Dictionary = net.my_target() if net != null and str(net.role) != "" else {}
	if first.is_empty():
		return  # nobody aimed at: its line said it
	var picked := [{"id": str(first.get("id", "")), "name": str(first.get("name", ""))}]
	for k in maxi(1, lv):
		var pair := _orb_pair(dice)
		if pair == 0 or not is_inside_tree():
			return
		var r: Dictionary = await TargetPick.ask_more(get_tree(), t, str(sp.name), 30, picked,
			("Two dice match. If it hit %s, where does the orb leap?" if pair == 1 else "Did two of your dice match, and it hit %s? Where does the orb leap?") % picked[-1].name,
			"Leap %d of %d at most." % [k + 1, maxi(1, lv)], picked[-1].id)
		if str(r.get("id", "")) == "":
			return
		picked.append({"id": str(r.id), "name": str(r.get("name", ""))})
		dice = await _twin_attack(sp, picked[-1], lv, {}, false)

# Whether two of a damage roll's dice match: 1 yes, 0 no, -1 when only their sum is known (the player's own dice).
static func _orb_pair(dice: String) -> int:
	var d := Metamagic.dice_in(dice)
	if d.is_empty():
		return 0
	if d.own:
		return -1
	return 1 if (d.vals as Array).any(func(v): return d.vals.count(v) > 1) else 0

# 2014's Twinned Spell on an attack, and a leap of 2024's Chromatic Orb: the second creature's own roll to hit, and its
# damage. Its damage dice, in words ("" when none were rolled).
func _twin_attack(sp: Dictionary, to: Dictionary, lv: int, sc: Dictionary, miss_half: bool) -> String:
	await _dice_wait()
	var net = _table()
	if net == null or not is_inside_tree():
		return ""
	_ray_at = to  # its conditions, Help and distance count, not your target's
	for tk in net.table_tokens():
		if tk is Dictionary and str(tk.get("id", "")) == str(to.id):
			_ray_at = tk
	var head := "%s → %s" % [sp.name, to.name]
	_due_now = true
	var h: Array = await _hit_roll(int(sp.computed.toHit), "%s to hit" % head, _spell_aim(sp))
	if h.is_empty():
		_ray_at = {}
		_toast(head, "Not rolled: nothing goes to the DM.", "")
		return ""
	var dm = sp.computed.damage
	var dice := ""
	var typ := str(U.orv(dm.get("type"), "")).to_lower() if dm is Dictionary else ""
	var crit := int(h[2]) == 20
	var nat1 := int(h[2]) == 1
	var auto: bool = not crit and not nat1 and _target_fx(_spell_aim(sp)).get("crit", false) == true
	var said: Array = h[3] + [[h[0], hit_col()]]
	var rolls := _hit_rolls(h)
	var dmg := 0
	var emp := 0
	var rr := {"lines": [], "add": 0, "parts": []}
	if nat1 and not miss_half:
		_ray_at = {}
		_nat1_said(str(sp.name), h, to)
		_miss_fx(str(sp.name), typ, "", str(to.id))
		_toast(head, said + [["A natural 1: it misses", t.danger]], [[str(h[1]), hit_col()]])
		return ""
	if dm is Dictionary:
		var at_i := _spell_again(_spell_at(str(sp.name)), sp)
		var dx := _dice_at(sp, lv, _once_left(at_i))  # (Elemental Affinity goes on one damage roll: the first, unless a natural 1 made none)
		_once_used_up(at_i, sp)
		var r: Array = await _roll_text_real(crit_dice(dx) if crit or auto else dx, "%s damage%s" % [head, " (critical: dice twice)" if crit or auto else ""], true)
		var em := await _empower(sp, typ, [r])
		emp = int(em.cost)
		r = em.rolls[0]
		dice = str(r[0])
		if not nat1:
			rr = await _rider_roll({"kind": "spell", "name": str(sp.name), "type": typ}, crit or auto)  # Hex
		dmg = int(r[1]) + int(rr.add)
		said += [["Damage: %s %s%s" % [r[0], typ, "  critical!" if crit else ""], dmg_col()]] + em.lines + rr.lines
		rolls += [CombatLog.roll("damage", "%s %s" % [r[0], typ])] + _said_rolls(rr.lines)
	_ray_at = {}
	var how := {"aim": to, "rolls": rolls, "parts": rr.parts, "critical": crit or auto, "mastery": Mastery.of_spell(str(sp.name), _rules())}
	if miss_half:
		how["miss_half"] = true
		if nat1:
			how["nat1"] = true
	if not sc.is_empty() and not sc.get("choose") is Dictionary:
		how.merge(_sc_how(sp, sc, sc.get("cond", [])))
		how.erase("save_ab")  # no save at the cast: on its hit
		how.erase("dc")
	if _then_words(sp, InApp.save_cond_in(sp, _rules())) != "":
		how["then"] = _then_words(sp, InApp.save_cond_in(sp, _rules()))
	how.merge(_emp_watch(emp, miss_half))
	_toast(head, said, [[str(h[1]), hit_col()], [" / ", t.text2], [str(dmg), dmg_col()]] if dmg > 0 else [[str(h[1]), hit_col()]])
	_send_attack(str(sp.name), int(h[1]), crit, dmg, typ, false, how)
	return dice

# Empowered Spell on damage just rolled (ui/empower.gd): rolls [[text, total]…], titles for more than one; whole: they're
# one damage roll. Not asked with every die at its average or better. {rolls (the new ones), lines, cost}.
func _empower(sp: Dictionary, typ: String, rolls: Array, titles := [], whole := true) -> Dictionary:
	var what := str(sp.name)
	var out := {"rolls": rolls, "lines": [], "cost": 0, "did": []}  # did: which rolls it went on (a die can come up the same)
	var left := int(Metamagic.points(ch).get("left", 0)) if Metamagic.knows(ch, "Empowered") else 0
	if left < 1 or not is_inside_tree() or load("res://ui/tour.gd").running(get_tree()) != null or sp.get("power", false) == true:  # (an item's own power: no spell)
		return out
	var most := Metamagic.upto(_cha_mod())
	var read: Array = rolls.map(func(r): return Metamagic.dice_in(str(r[0])))
	if read.any(func(d): return d.is_empty()):
		return out
	var own: bool = read.size() == 1 and read[0].own
	if not own and read.all(func(d): return Metamagic.worst(d.vals, int(d.die), 1).is_empty()):
		return out
	if own and int(rolls[0][1]) - int(read[0].plus) >= int(read[0].n) * int(read[0].die):
		return out
	var sum: int = rolls.reduce(func(a, r): return a + int(r[1]), 0)
	var hold: Node = HoldTurn.start(self)
	await _dice_wait()  # the roll seen before the question
	if not is_inside_tree():
		HoldTurn.let_go(hold)
		return out
	var got := {"on": [], "again": true}
	var up := {}
	var pick := func(on: Array):
		got.on = on
		up.h.queue_free()
	var title := "%s: %d %s" % [what, sum, typ]
	var many := titles if rolls.size() > 1 else [""]
	while got.again:  # a redraw of the sheet (a hit, a heal) takes its pop-ups away: this one comes back (as _ask_type's)
		got.again = false
		var box: Control = Empower.own_card(t, title, "Keep %d" % sum, most, pick) if own else Empower.card(t, title, "Keep %d" % sum,
			range(rolls.size()).map(func(k): return {"title": str(many[k]), "vals": read[k].vals, "die": read[k].die}), most, whole, left, pick)
		up["h"] = _sheet(box)
		up.h.tree_exiting.connect(func(): got.again = not up.h.is_queued_for_deletion())  # closed by nobody: its layer went
		await up.h.tree_exited
		if got.again:
			if is_inside_tree():
				await get_tree().process_frame
			if not is_inside_tree():
				break
	if not is_inside_tree() or (got.on as Array).is_empty():
		HoldTurn.let_go(hold)
		return out
	if own:
		var d: Dictionary = read[0]
		var again: Array = await _real_dice("%dd%d" % [d.n, d.die], int(d.plus), "%s, Empowered" % what, "All %d dice, with the new numbers." % int(d.n))
		HoldTurn.let_go(hold)
		if again.is_empty():
			return out
		var less := Metamagic.still_less(str(d.rest), int(again[1]))
		out.rolls = [[str(again[0]) + str(less[0]), less[1]]]
		out.cost = 1
		out.lines = [["Empowered Spell: %d, not %d" % [int(less[1]), int(rolls[0][1])], t.accent]]
	else:
		var was := []
		var now := []
		out.rolls = rolls.duplicate()
		for k in rolls.size():
			var new := {}
			for d in got.on[k]:
				new[d] = randi_range(1, int(read[k].die))
				_hand.add(int(read[k].die), int(new[d]))
				was.append(str(read[k].vals[d]))
				now.append(str(new[d]))
			if new.size():
				out.rolls[k] = Metamagic.again(str(rolls[k][0]), new)
				out.did.append(k)
				out.cost = 1 if whole else int(out.cost) + 1
		_dice_rolled(out.rolls.reduce(func(a, r): return a + int(r[1]), 0))
		out.lines = [["Empowered Spell: %s rolled again, %s" % [", ".join(was), ", ".join(now)], t.accent]]
		HoldTurn.let_go(hold)
	Metamagic.spend(ch, int(out.cost))
	_changed_quiet()
	out.lines.append(["%s, %d left" % [Metamagic.points_said(int(out.cost)), int(Metamagic.points(ch).get("left", 0))], t.text2])
	return out

# "When you roll damage for a spell": the app rolls it before the DM's device says whether the attack hit, so the
# point comes back on a miss. What goes with the attack: its History line's id, to know it by.
# lands: half of it is dealt on a miss (Acid Arrow, Potent Cantrip), so only an attack taken back gives it back.
func _emp_watch(n: int, lands := false) -> Dictionary:
	var net = _table()
	if n <= 0 or not _to_dm():
		return {}
	var id: String = net.new_id()
	_emp_wait.append({"log": id, "n": n, "back": false, "lands": lands, "ms": Time.get_ticks_msec()})
	_hear(net, _emp_verdict)
	return {"log": id}

func _emp_verdict() -> void:
	var net = _table()
	for w in _emp_wait.duplicate():
		if net == null or net.role == "" or Time.get_ticks_msec() - int(w.ms) > 60000:
			_emp_wait.erase(w)
			continue
		var e: Dictionary = net.log_entry(str(w.log))
		var missed: bool = (e.get("miss", false) == true and w.get("lands", false) != true) or e.get("undone", false) == true
		if e.is_empty() or missed == bool(w.back):
			continue
		w.back = missed  # (the DM may call it a hit after all, or Seeking Spell make it one: spent again)
		Metamagic.spend(ch, -int(w.n) if missed else int(w.n))
		_status_saved()
		if missed:
			_toast("Empowered Spell", "It missed, so its point is back." if int(w.n) == 1 else "It missed, so its %d points are back." % int(w.n), "")

# 2014's Telekinesis: "an ability check with your spellcasting ability contested by the creature's Strength check".
# Yours rolled here; the DM rolls the creature's, so what a win does is in words.
func _grip_contest(sp: Dictionary) -> void:
	var ab := str(sp.computed.get("ability", ""))
	if not s.checks.has(ab):
		return
	_due_now = true
	var r: Array = await _d20("check", ab, int(s.checks[ab].total), "%s: %s check" % [sp.name, ab.to_upper()], "", {"contest": true, "logs": true})
	if r.is_empty():
		return
	await _dice_wait()
	_check_said("%s: %s check, against its Strength check" % [sp.name, ab.to_upper()], r)
	_toast(str(sp.name), r[3] + [[r[0], t.text], ["Its Strength check under %d: you move it up to 30 ft and it's restrained until the end of your next turn. Tell the DM." % int(r[1]), t.accent]], [[str(r[1]), t.accent]], 6.0)

# Telekinesis again on a later turn, your action (both years), on the same creature or another: from the
# concentration line, no new slot.
func _grip_again() -> void:
	var i := _spell_at("Telekinesis")
	if i < 0 or _blocked("action"):
		return
	var sp: Dictionary = s.spells[i]
	var at := await _aim_first(str(sp.name), TargetPick.spell_reach(sp))
	if at == "-":
		return
	_again_spent(sp, "action")
	var sc := InApp.save_cond_of(str(sp.name), _rules())
	if sc.is_empty():
		await _grip_contest(sp)
		return
	_toast(str(sp.name) + at, "On a failed STR save, DC %d: you move it up to 30 ft and it's restrained until the end of your next turn." % int(U.orv(sp.computed.get("dc"), 0)), "")
	_send_attack(str(sp.name), null, false, 0, "", true, _sc_how(sp, sc, sc.cond))

# Contact Other Plane, both years: the caster's own save, DC 15 whatever theirs is. Failed: 6d6 psychic, and until
# a long rest 2024's Incapacitated (off with that rest: core/play.gd) or 2014's insanity, which is no condition of
# the rules and stays in words (the read of 2026-12-25: no save was asked, and the damage "a rare case").
func _own_save(sp: Dictionary) -> void:
	var dc := int(sp.computed.dc)
	var ab := str(sp.save)
	_due_now = true
	var r: Array = await _d20("save", ab, int(s.saves[ab].total), "%s: %s save, DC %d" % [sp.name, ab.to_upper(), dc], "", {"dc": dc, "logs": true})
	if r.is_empty():
		return
	await _dice_wait()
	_check_said("%s: %s save" % [sp.name, ab.to_upper()], r)
	var made: bool = int(r[1]) >= dc
	var col: Color = t.success if made else t.danger
	_toast(str(sp.name), r[3] + [[r[0], t.text], ["DC %d: %s" % [dc, "made. Up to five questions." if made else "failed."], col]], [[str(r[1]), col]])
	if made:
		return
	var y24 := _rules() == "2024"
	var d: Array = await _roll_text_real(str(sp.computed.damage.dice), "%s damage" % sp.name, true)
	if y24:
		Play.set_condition(ch, "Incapacitated", true)
		Play._state(ch)["otherPlane"] = true
	_hp_pad_done({"mode": "damage", "n": int(d[1]), "type": "Psychic", "text": str(d[0])})
	_info_sheet(str(sp.name), t.danger, "Until you finish a long rest, or a Greater Restoration ends it: " + ("you're Incapacitated." if y24
		else "you're insane. You can't take actions, understand what others say or read, and you speak only in gibberish."), [["OK", t.text, func(): pass]])

# 2024's True Strike: "you make one attack with the weapon used in the spell's casting", with your spellcasting ability, its
# own damage or radiant, and more radiant from level 5. The weapon's own attack (rail_attack), so all that goes with a hit
# goes with it; the action (or what else the cast takes) is spent with its roll. "a weapon with which you have proficiency".
func _true_strike(sp: Dictionary, quick: bool, rd: bool, pts: Dictionary) -> void:
	var names: Array = s.attacks.filter(func(x): return x.kind == "weapon" and x.get("proficient", false) and not x.has("off") and not x.has("beast")).map(func(x): return str(x.name))
	if names.is_empty():
		_toast(str(sp.name), "It's cast with a weapon you're proficient with: equip one first.", "")
		return
	var st := Play._state(ch)
	var words := {}
	for n in names:
		words[n] = n
	var with: String = names[0] if words.size() == 1 else await _ask_type(str(sp.name), words.keys(), str(st.get("trueStrikeLast", "")), words, "with which weapon?", "Your last pick first. A tap attacks with it.")
	if with == "":
		return
	st["trueStrikeLast"] = with
	var c: Dictionary = Rules.compute(ch.merged({"strike": with}, true))
	var a: Dictionary = c.attacks.filter(func(x): return str(x.name) == with and str(x.notes).contains("True Strike"))[0]
	var lv := int(c.level)
	if sp.computed.has("advFrom"):  # Innate Sorcery: the attack is the spell's (the user's ruling, 2026-12-30)
		a["advFrom"] = sp.computed.advFrom
	if lv >= 5:
		a["riders"] = a.get("riders", []) + [{"name": "True Strike", "dice": "%dd6" % (1 + int(lv >= 11) + int(lv >= 17)), "type": "radiant"}]
	if rd:
		a["readied"] = true
	a["spent"] = func():
		var net = _table()
		var info: Dictionary = load("res://core/fight.gd").spell_info(sp, {}, quick)
		Play.count_use(ch, "s:" + str(sp.name))
		if quick:
			Play.set_used(ch, str(pts.key), int(U.num(pts.used)) + int(load("res://core/bonus.gd").QUICK_COST))
		if net == null:
			return
		if rd:
			net.ready_use()
			if Play.held_spell(ch) == str(sp.name):
				Play.end_concentration(ch)  # let go: not held any more
			return
		net.turn_use("bonus" if quick else "action", ("Bonus: Quickened " if quick else "") + str(sp.name))
		if not quick and not net.turn.is_empty():
			net.turn["rolls"] = int(net.turn.get("rolls", 0)) + 1
		if net.is_my_turn():
			net.spell_cast(info)
	await rail_attack(a, "", false, "True Strike")

# ---------- Counterspell and Dispel Magic ----------
# Both years' Dispel Magic, and 2014's Counterspell: a spell of the slot's level or lower ends (fails) outright; a
# higher one on an ability check with your spellcasting ability, DC 10 + its level. 2024's Counterspell: its caster's CON
# save instead. The app knows the buffs on the players' sheets and the conditions held by a player's spell; of any other
# spell the DM knows the level, so it's asked.
func _stops_words(sp: Dictionary, foe: Dictionary, lv: int) -> Array:
	var who := str(foe.get("name", ""))
	if str(sp.name) == "Counterspell" and _rules() == "2024":
		return [["%s a CON save, DC %d: on a failure the spell is wasted, with the action it took; its slot isn't.%s" % [(who + " makes") if who != "" else "Its caster makes", int(U.orv(sp.computed.get("dc"), 0)),
			" The DM's card rolls it." if str(foe.get("id", "")) != "" else ""], t.text2]]
	return [["%s of level %d or lower %s. A higher one: your check, DC 10 + its level." % ["Its spell" if str(sp.name) == "Counterspell" else "Each spell on it", lv, "fails" if str(sp.name) == "Counterspell" else "ends"], t.text2]]

func _stops(sp: Dictionary, foe: Dictionary, lv: int) -> void:
	var net = _table()
	var on := str(foe.get("name", ""))
	if str(sp.name) == "Counterspell":
		if _rules() != "2024":
			await _spell_level(sp, on, lv)
		elif str(foe.get("id", "")) != "":
			_send_attack(str(sp.name), null, false, 0, "", true, {"aim": foe, "save_ab": "con", "dc": int(U.orv(sp.computed.get("dc"), 0)), "half": false, "cond": [], "fail": "its spell is wasted",
				"cond_note": "The action, bonus action or reaction it took is gone too; a spell slot isn't spent."})
		return
	match str(foe.get("kind", "")):
		"me":
			var d := ItemPlay.dispel(ch, lv)
			if net != null:
				net.dispelled(d.held)
			if d.ended.size():
				_changed()
				_toast(str(sp.name), [["Ended on you: %s" % ", ".join(d.ended), t.success]], "")
			for x in d.left:
				if await _stop_check(str(sp.name), str(x.name), int(x.level), str(sp.computed.get("ability", "int"))):
					var more := ItemPlay.dispel(ch, lv, [str(x.key)])
					if net != null:
						net.dispelled(more.held)
					_changed()
			if d.ended.size() or d.left.size():
				return
		"player":
			if net != null and net.role != "" and not foe.get("away", false):
				net.send_dispel(str(foe.id), {"lv": lv, "ab": str(sp.computed.get("ability", "int")), "ask": true})
				return
		"token":
			if net != null and net.role != "":
				net.send_dispel_token(str(foe.id), {"lv": lv})
	await _spell_level(sp, on, lv)

# The level only the DM knows, then the check: closed, or nothing above the slot's level, no roll.
func _spell_level(sp: Dictionary, on: String, lv: int) -> void:
	var words := {"low": "Level %d or lower" % lv}
	for k in range(lv + 1, 10):
		words[str(k)] = "Level %d · DC %d" % [k, 10 + k]
	var said := await _ask_type(str(sp.name), words.keys(), "", words, "what level is the spell?", "Ask the DM. Up to level %d it %s; above, a tap rolls your check." % [lv, "fails" if str(sp.name) == "Counterspell" else "ends"]) if lv < 9 else "low"
	if said == "":
		return
	if said == "low":
		var net = _table()
		if net != null and net.role != "":
			net.log_put({"k": "fight", "text": "%s's %s%s: a spell of level %d or lower %s." % [net.char_name(ch), sp.name, (" on " + on) if on != "" else "", lv, "fails" if str(sp.name) == "Counterspell" else "ends"], "at": Time.get_unix_time_from_system()})
		return
	await _stop_check(str(sp.name), on, int(said), str(sp.computed.get("ability", "int")))

# The check itself, said to the table: whether the spell of that level is stopped. on: that spell, or whose it is.
func _stop_check(what: String, on: String, level: int, ab: String) -> bool:
	var dc := 10 + level
	_due_now = true
	var r: Array = await _d20("check", ab, int(U.dg(s.checks, ab).get("total", 0)), "%s%s: DC %d" % [what, (" on " + on) if on != "" else "", dc], "", {"dc": dc})
	if r.is_empty():
		return false
	var won := int(r[1]) >= dc
	var end := ("the spell fails" if what == "Counterspell" else "the spell ends") if won else "the spell goes on"
	_toast(what, r[3] + [[r[0], t.text], ["DC %d: %s." % [dc, end], t.success if won else t.danger]], [[str(r[1]), t.success if won else t.danger]])
	var net = _table()
	if net != null and net.role != "":
		net.log_put({"k": "fight", "text": "%s's %s%s: %d against DC %d, %s." % [net.char_name(ch), what, (" on " + on) if on != "" else "", int(r[1]), dc, end], "nat": int(r[2]), "roller": net.my_id(), "who": net.char_name(ch), "at": Time.get_unix_time_from_system()})
	return won

# Blink, as your turn ends (core/table_net.gd _blink_turn): a d20, gone on 11 or higher; 2024 a d6, on 4 to 6.
func blink_roll() -> void:
	var y24 := _rules() == "2024"
	var r: Array = await _roll_text_real("1d6" if y24 else "1d20", "Blink")
	var on := ItemPlay.records(ch).filter(func(x): return str(x.get("name", "")) == "Blink")
	if r.is_empty() or on.is_empty():
		return
	var gone := int(r[1]) >= (4 if y24 else 11)
	on[0]["gone"] = gone
	_changed()
	_toast("Blink", [["In the Ethereal Plane until your next turn starts." if gone else "You stay where you are.", t.success if gone else t.text]], [[str(r[1]), t.success if gone else t.text]])
	var net = _table()
	if net != null and net.role != "":
		net.log_put({"k": "fight", "text": "%s's Blink: %d, %s." % [net.char_name(ch), int(r[1]), "in the Ethereal Plane until their next turn starts" if gone else "still here"], "at": Time.get_unix_time_from_system()})

# A player's device answers a Dispel Magic (core/table_net.gd _dispel_in): those above the slot's level, a check each;
# none it knows of (an enemy's Hold Person): the DM says the level.
func dispel_left(dev: String, d: Dictionary) -> void:
	if d.get("none", false) == true:
		await _spell_level({"name": "Dispel Magic", "computed": {"ability": str(d.get("ab", "int"))}}, str(d.get("name", "")).left(40), clampi(int(d.get("lv", 3)), 3, 9))
	var won := []
	for x in d.get("left", []):
		if x is Dictionary and await _stop_check("Dispel Magic", str(x.get("name", "")), clampi(int(x.get("level", 0)), 0, 9), str(d.get("ab", "int"))):
			won.append(str(x.get("key", "")))
	if won.size() and _table() != null:
		_table().send_dispel(dev, {"lv": 0, "keys": won})

# Conjure Celestial's Healing Light (SRD 5.2), for those in the Cylinder who don't get the Searing one. to: their
# tokens; null: asked, and closed is nobody. cast: it's being cast now (by_slot: with a slot), so the Life domain's extra
# hit points come too, as with any healing spell: 2024's are for "the turn you cast the spell", not its later ones.
func _healing_light(sp: Dictionary, lv: int, to = null, cast := false, by_slot := true) -> Array:
	var ab := str(sp.computed.get("ability", ""))
	var mod := int(s.abilities[ab].mod) if s.abilities.has(ab) else 0
	var dice := "%dd12%s" % [4 + maxi(0, lv - 7), U.signed(mod) if mod else ""]
	var net = _table()
	var who := []
	if to == null:
		who = (await HealPick.ask(get_tree(), t, ch, "%s · Healing Light %s · tap away for nobody" % [sp.name, dice], HealPick.reach_of(sp), 99)).get("to", [])
	else:
		for tk in to:
			var own := str(tk.get("owner", ""))
			who.append({"kind": "me" if tk.get("me", false) or (net != null and own == net.my_id()) else "player" if own != "" else "token",
				"id": own if own != "" else str(tk.get("id", "")), "name": str(tk.get("name", ""))})
	if who.is_empty():
		return []
	var life := HealTo.life(ch, lv if cast else 0, by_slot)
	var r: Array = HealTo.highest(dice) if life.most else await _roll_text_real(dice, "Healing Light")
	r = HealTo.with_life(r, int(life.add))
	var out := [["Healing Light: " + str(r[0]), heal_col()]] + who.map(func(tg): return [str(HealTo.give(net, ch, tg, int(r[1]), str(sp.name), str(r[0])).line), heal_col()])
	if int(life.back) > 0 and who.any(func(tg): return str(tg.get("kind", "me")) != "me"):
		out.append(["Blessed Healer: " + str(HealTo.give(net, ch, {"kind": "me"}, int(life.back), "Blessed Healer").line), heal_col()])
	return out

# Prismatic Spray (SRD 5.1 and 5.2; Duet, 2026-12-23: one ray for everyone, 2014, or nothing sent, 2024):
# a d8 for each creature in the cone picks its ray, an 8 two of them (8s rolled again); a colour's damage is
# rolled once for all it hits. Off the map: the one aimed at, or as many as the player says.
# into: [a type, what it is now], Transmuted Spell's.
# {lines, each: {token's id: {dmg, type, dmg2, type2, cond, cond_note, rolls}}}; {} when that's closed.
func _prismatic(sp: Dictionary, place: Dictionary, into := []) -> Dictionary:
	var to := []  # [id, name; "" for one you don't see: rolled last, and nothing said of it]
	var net = _table()
	if place.has("origin"):
		var hid := _sightless()
		for tk in place.get("monsters", []) + place.get("allies", []):
			if tk is Dictionary and not (place.get("safe") is Dictionary and place.safe.has(str(tk.get("id", "")))):
				to.append([str(tk.get("id", "")), str(tk.get("name", "?")) if not hid.call(tk) else ""])
		to = to.filter(func(x): return x[1] != "") + to.filter(func(x): return x[1] == "")
	elif net != null and net.role != "" and not net.my_target().is_empty():
		to.append([str(net.my_target().get("id", "")), str(net.my_target().get("name", "?"))])
	else:
		var said := await _ask_type(str(sp.name), range(1, 9).map(func(k): return str(k)), "", {}, "how many are in the cone?", "Each gets a ray of its own.")
		if said == "":
			return {}  # closed: not cast
		var n := maxi(1, int(said))
		for k in n:
			to.append([str(k), "Creature %d" % (k + 1) if n > 1 else "It"])
	# The free rules' dice by its name: a sheet's own copy may have the die that picks the ray (1d8), or none.
	var dice := str(U.dg(SrdSpells.find(str(sp.name), _rules()), "damage").get("dice", sp.computed.damage.dice))
	var rolled := {}
	var plus := 0  # Elemental Affinity, Empowered Evocation: on one damage roll, the first ray it can go on
	var out := {"lines": [], "each": {}}
	for x in to:
		var got := [await _ray_die(str(x[1]))]
		if got[0] == 8:
			got = []
			while got.size() < 2:
				var d := await _ray_die(str(x[1]))
				if d != 8:
					got.append(d)
		var h := {"dmg": 0, "type": "", "rolls": []}
		var words := []
		var had := []  # the rays it has already
		for g in got:
			var ray: Array = SrdSpells.RAYS[g]
			if str(ray[1]) == "":
				if not ray[2] in h.get("cond", []):
					h["cond"] = h.get("cond", []) + [ray[2]]
					h["cond_note"] = " ".join([str(h.get("cond_note", "")), str(ray[3])]).strip_edges()
				words.append("%s (%s on a failed save)" % [ray[0], str(ray[2]).to_lower()])
				continue
			var key := str(ray[1]) + ("+" if g in had else "")  # the same ray twice on one creature
			had.append(g)
			var hue := str(into[1]) if into.size() == 2 and str(ray[1]) == str(into[0]) else str(ray[1])
			if not rolled.has(key):
				var more := int(ClassPlay.spell_more(ch, sp, hue, s.abilities).get("n", 0)) if plus == 0 else 0
				plus += more
				if x[1] == "":
					rolled[key] = _roll_text(SrdSpells.with_plus(dice, more))
				else:
					rolled[key] = await _weaker(await _roll_text_real(SrdSpells.with_plus(dice, more), "%s, %s: %s damage" % [sp.name, str(ray[0]).to_lower(), hue]))
					out.lines.append(["%s: %s %s" % [ray[0], rolled[key][0], hue], dmg_col()])
			var hurt := int(rolled[key][1])
			if h.type == "":
				h.merge({"dmg": hurt, "type": hue}, true)
			else:
				h.merge({"dmg2": hurt, "type2": hue}, true)
			h.rolls.append(CombatLog.roll("damage", "%s %s" % [rolled[key][0], hue]))
			words.append("%s (%d %s)" % [ray[0], hurt, hue])
		if h.type == "" and h.has("dmg2"):
			h.erase("dmg2")
		out.each[x[0]] = h
		if x[1] != "":
			out.lines.append(["%s: %s" % [x[1], " and ".join(words)], t.text])
	out.lines.append(["Each makes one %s save: half the damage, and no condition, on a success" % str(U.orv(sp.get("save"), "dex")).to_upper(), t.text2])
	return out

func _ray_die(who: String) -> int:
	if who == "":
		return clampi(int(_roll_text("1d8")[1]), 1, 8)
	var r: Array = await _roll_text_real("1d8", "Prismatic Spray: which ray hits %s?" % who)
	return clampi(int(r[1]), 1, 8)

# Whether a spell's damage lets the creature save (the DM's card rolls it: none on a save, or half when
# the spell says "half as much"). Not Heat Metal's (both years: whoever touches the object takes it;
# the save only decides dropping it) nor 2024 Searing Smite's (the hit's extra fire and each burn
# after: the save only ends the spell). Duet's SRD gaps, 2026-12-20, #6: both went to 0 on a save.
func _spell_saves(sp: Dictionary) -> bool:
	var nm := str(sp.get("name", ""))
	# Nor 2024 Ensnaring Strike's, Phantasmal Force's or Geas's, whose save was the cast's own.
	# Web's fire asks for none (both years: "to any creature that starts its turn in the fire").
	# Bestow Curse's extra 1d8 is the curse's: its save was the cast's (both years).
	if nm in ["Heat Metal", "Geas", "Web", "Bestow Curse"] or (nm in ["Searing Smite", "Ensnaring Strike", "Phantasmal Force"] and _rules() == "2024"):
		return false
	if SrdSpells.saves_after(sp):
		return false
	return sp.get("attack") == null and (sp.get("save") != null or str(sp.get("description", "")).contains("saving throw"))

# A spell's condition on a failed save (data/in_app.json save_cond, its year's own; conds: with the caster's
# pick), as it goes to the DM's card and to a player caught in its area (_send_area).
# What a failed save (or a hit) does, in words: its conditions, and what else it does (core/fill_in.gd on_fail.words).
static func _sc_words(sc: Dictionary, conds: Array) -> String:
	if str(sc.get("fail", "")) != "":  # (Slow's word is its condition here too: core/lasting.gd)
		conds = conds.filter(func(c): return not Lasting.is_one(c))
	return ", ".join([" and ".join(conds).to_lower(), str(sc.get("fail", ""))].filter(func(x): return x != ""))

# "The caster picks one" with its damage or on its hit (sc.choose): asked now, and sc has the answer.
# False: closed with none picked, so nothing is cast or rolled.
func _sc_pick(sp: Dictionary, sc: Dictionary) -> bool:
	if not (sc.get("choose") is Array):
		return true
	var pk := await _ask_type(str(sp.name), sc.choose, "", {}, "which?", "Your pick: it has that condition if %s." % ("it's hit" if sp.get("attack") != null else "it fails the save"))
	if pk == "":
		return false
	sc.erase("choose")
	sc["cond"] = [pk]
	return true

# A save after the hit or the damage (SrdSpells.saves_after): "CON save, DC 15, or poisoned", for the DM's card. "" when
# it isn't one.
func _then_words(sp: Dictionary, sc: Dictionary) -> String:
	if not SrdSpells.saves_after(sp):
		return ""
	var what := " or ".join(sc.choose).to_lower() if sc.get("choose") is Array else ""
	what = ", ".join([what, _sc_words(sc, sc.get("cond", []))].filter(func(x): return x != ""))
	var n := int(sc.get("turns", 0))
	if what != "" and (n > 0 or sc.get("resave", false) == true):
		what += " (%s)" % ", ".join([("%d turn%s" % [n, "" if n == 1 else "s"]) if n > 0 else "", "it saves again each turn" if sc.get("resave", false) == true else ""].filter(func(x): return x != ""))
	return "%s save, DC %d%s" % [str(sp.save).to_upper(), int(U.orv(sp.computed.get("dc"), 0)), ", or " + what if what != "" else " (see the spell)"]

func _sc_how(sp: Dictionary, sc: Dictionary, conds: Array) -> Dictionary:
	var dc := int(U.orv(sp.computed.get("dc"), 0))
	var x := {"save_ab": str(sp.save), "dc": dc, "half": false} if sp.get("save") != null and sc.get("no_save", false) != true else {}  # (none: on its hit)
	if sc.get("no_save", false) == true:
		x["fate"] = {"hit": true, "how": ""}  # the DM's card settles it (ui/hit_card.gd _by_hp)
	x.merge({"cond": conds, "conc": sp.get("concentration") == true,
		"cond_note": str(sc.get("note", "")).replace("your spell save DC", "DC %d" % dc)})
	if sp.has("held"):  # a Crystal Ball's Suggestion: over when that concentration is
		x.merge({"conc": true, "conc_sp": str(sp.held)}, true)
	if str(sc.get("fail", "")) != "":
		x["fail"] = str(sc.fail)
	if sc.get("stays") is Array and (sc.stays as Array).size():
		x["cond_stays"] = sc.stays  # Earthquake's Prone: it lies there when the spell ends too
	if int(sc.get("turns", 0)) > 0:
		x["cond_left"] = int(sc.turns) * (2 if int(sc.turns) >= 10 and Metamagic.extended(ch, str(sp.name)) else 1)  # 2024 Color Spray: no concentration to end it, so its turns
	for k in ["mark", "till"]:  # Guiding Bolt's advantage; until the end of your next turn (2024 Ray of Sickness)
		if sc.has(k):
			x[k] = str(sc[k])
	for k in ["not_me", "at_turn", "cond_all", "breaks"]:
		if sc.get(k, false) == true:
			x[k] = true
	if sc.get("shakes", false) == true:
		x["conc_dc"] = dc
	if sc.get("resave", false) == true:
		x["cond_again"] = "%s save, DC %d" % [str(sp.save).to_upper(), dc]
	if sc.get("three") is Dictionary:  # (words of its own: an older DM's app would end it at the first save made)
		x["cond_three"] = {"again": "%s save, DC %d" % [str(sc.three.ab).to_upper(), dc], "then": sc.three.then}
	if str(sc.get("hurt", "")) != "":
		x["cond_hurt"] = "%s save, DC %d%s" % [str(sp.save).to_upper(), dc, {"adv": ", with advantage", "ours": load("res://core/turn_due.gd").OURS}.get(sc.hurt, "")]
	if sc.get("wake", false) == true:
		x["cond_wake"] = true  # Sleep: damage ends it (core/table_net.gd wake)
	return x

# Who a spell's condition on a failed save goes to (_cast, data/in_app.json "save_cond"): the
# creatures in its area when it was placed on the map (Web; a phone's "where does it go?" lists none),
# else the one aimed at. None away from a table.
func _save_cond_to(place: Dictionary) -> Array:
	var net = _table()
	if net == null or net.role == "":
		return []
	if place.has("origin"):
		return (place.get("monsters", []) as Array).filter(func(tk): return tk is Dictionary and str(tk.get("id", "")) != "" and not U.dg(place, "safe").has(str(tk.id)))
	return [net.my_target()] if not net.my_target().is_empty() else []

# The slot level a cast will use, before it's spent (Play.cast): the one picked, else the lowest with
# one left; an item's own level; the spell's own level at least.
func _cast_level(i: int, at_level: int) -> int:
	var raw: Dictionary = ch.spells[i]
	var lv := int(U.num(raw.get("level")))
	if raw.get("item") is Dictionary:
		return maxi(lv, int(raw.item.get("level", lv)))
	if at_level >= 0:  # (0: Natural Recovery's, with no slot: core/play.gd circle_free)
		return maxi(lv, at_level)
	for o in Play.cast_options(ch, i):
		if int(o.left) > 0:
			return maxi(lv, int(o.level))
	return lv

const ORDINALS := ["First", "Second", "Third", "Fourth", "Fifth", "Sixth", "Seventh", "Eighth", "Ninth"]

# More creatures for a spell that takes one more for each slot level above its own (data/in_app.json
# save_cond "up"; Duet's SRD gaps, 2026-12-20, #20, the owner's design): after the first (_aim_first),
# the picker again, "Second target (Hold Person, 2 of 3)", those picked not listed, That's all to stop
# early (ui/target_pick.gd ask_more). Each gets its own save on the DM's card (_cast). {to: [{id, name}]
# after the first} or {cancel: true} (a picker closed: nothing cast). No picker (out of a fight, not
# your turn): the first only, as before.
# leap: the distances from the first one, not from you (Chain Lightning's bolts).
func _aim_more(what: String, reach_ft: int, most: int, text: String, leap := false) -> Dictionary:
	var net = _table()
	var first: Dictionary = net.my_target() if net != null else {}
	if first.is_empty():
		return {"to": []}
	var picked := [{"id": str(first.get("id", "")), "name": str(first.get("name", ""))}]
	# SRD 5.1's Hold Person, Hold Monster and Charm Person: "within 30 feet of each other" (the data's
	# Hold Monster has "o f").
	var m := RegEx.create_from_string("within (\\d+) feet o ?f each other").search(text)
	var note := ("They must be within %s ft of each other." % m.get_string(1)) if m != null else ""
	if leap:
		note = "The others must be within %d ft of %s." % [reach_ft, picked[0].name]
	while picked.size() < most:
		var k := picked.size()
		var r: Dictionary = await TargetPick.ask_more(get_tree(), t, what, reach_ft, picked,
			"%s target (%s, %d of %d)" % [ORDINALS[k] if k < ORDINALS.size() else "Next", what, k + 1, most], note, picked[0].id if leap else "")
		if r.has("cancel"):
			return {"cancel": true}
		if str(r.get("id", "")) == "":
			break  # That's all, or no picker
		if await _charm_stop(what, "", str(r.id)) == "-":
			continue
		picked.append({"id": str(r.id), "name": str(r.get("name", ""))})
	return {"to": picked.slice(1)}

# Who each dart or ray goes at, one entry each: [{id, name}…], [] when they're all at the first (nobody else
# in the fight, or no picker), as {to}, or {cancel: true}.
func _aim_rays(sp: Dictionary, n: int) -> Dictionary:
	var net = _table()
	var first: Dictionary = net.my_target() if net != null else {}
	if first.is_empty():
		return {"to": []}
	var word: String = str(MULTI[sp.name][1]).trim_suffix("s")
	var picked := [{"id": str(first.get("id", "")), "name": str(first.get("name", ""))}]
	while picked.size() < n:
		var k := picked.size()
		var r: Dictionary = await TargetPick.ask_more(get_tree(), t, str(sp.name), TargetPick.spell_reach(sp), picked,
			"%s %s (%d of %d)" % [ORDINALS[k] if k < ORDINALS.size() else "Next", word, k + 1, n], "", "", true)
		if r.has("cancel"):
			return {"cancel": true}
		if str(r.get("id", "")) == "":  # "The rest at …", or nobody else to go at
			while picked.size() < n:
				picked.append(picked[k - 1])
			break
		picked.append({"id": str(r.id), "name": str(r.get("name", ""))})
	return {"to": picked if picked.any(func(x): return x.id != picked[0].id) else []}

# " → Goblin ×2, Orc"
static func _rays_words(to: Array) -> String:
	var by := {}
	for x in to:
		by[x.id] = [x.name, int(by[x.id][1]) + 1 if by.has(x.id) else 1]
	return " → " + ", ".join(by.values().map(func(x): return str(x[0]) + (" ×%d" % x[1] if x[1] > 1 else "")))

# A spell attack's to-hit pad closed with no number: not cast, as a weapon's attack isn't made. The
# slot or use back, and the action or bonus action it marked (Codex's review, 2026-12-17: its damage
# went to the DM as a hit with no roll, which the DM's card takes as a hit).
func _cast_undo(sp: Dictionary, spent: Dictionary, ct: String, why := "the to-hit roll was closed") -> void:
	var back := Play.unspend(ch, spent)
	_unspoke()
	var net = _table()
	var tu: Dictionary = net.my_turn() if net != null and net.role != "" else {}
	if net != null:
		net.spell_uncast(str(spent.get("told", "")))
	if sp.get("readied", false) and net != null:
		net.ready_back()
	elif not tu.is_empty() and not ct.contains("minute") and not ct.contains("hour") and not ct.contains("reaction"):
		var what := ("Quickened " if spent.get("quick") is Dictionary else "") + str(sp.name)  # (as _cast put it in the turn)
		var did: Array = tu.get("did", [])
		if ct.contains("bonus"):
			tu["bonus"] = false
			what = "Bonus: " + what
		else:
			tu["acts"] = maxi(0, net.other_acts(tu) - 1)
			tu["action"] = int(tu.acts) > 0
			tu["rolls"] = maxi(0, int(tu.get("rolls", 0)) - 1)
		var j := did.rfind(what)
		if j >= 0:
			did.remove_at(j)
		net.turn_changed.emit()
	_changed()
	_toast(str(sp.name), "Not cast: %s.%s" % [why, (" Given back: %s." % back) if back != "" else ""], "")

# ---------- a summoned weapon (the user's pick B, 2026-12-09) ----------
# Spiritual Weapon, Arcane Sword, Arcane Hand (core/srd_spells.gd SUMMONS): its token goes on the
# table's map beside who it was cast at (else beside you); each turn, Move and attack on the status
# row: "the player assigns it a target every turn and it tries to go to the target within it's
# range and tries to attack" (the user). It goes when it's over, at a long rest, or with the
# concentration that holds it (core/table_net.gd _summon_tick).
func _summon_start(i: int, lvl: int) -> void:
	var raw: Dictionary = ch.spells[i]  # (the saved list: the computed one may be older)
	var n := str(raw.name)
	SrdSpells.end_summon(ch, n)  # cast again: the old one goes
	var id: String = load("res://core/table_net.gd").new_id()
	SrdSpells.start_summon(ch, n, id, lvl, bool(raw.get("concentration")), _fight_id(), _this_turn())
	_changed()
	var net = _table()
	if net == null or net.role == "":
		return
	var aim: Dictionary = net.my_target()
	var sq = net.summon_square(aim)
	if sq is Vector2i:
		net.summon_put(id, n, sq.x, sq.y, str(aim.get("id", "")))

# The turn it is now, "" outside a fight; and whether a spell cast on it must wait for a later one (SrdSpells.LATER_ONLY).
func _this_turn() -> String:
	var net = _table()
	return net._turn_key() if net != null and net.role != "" else ""

func _too_soon(n: String, on: String) -> bool:
	if on == "" or on != _this_turn() or not SrdSpells.later_only(ch, n) or _table().lock_off:
		return false
	_table().say("turn", "%s: again on your later turns, not the one you cast it on." % n, 4.0)
	return true

func _summon_info(n: String) -> void:
	var i := _spell_at(n)
	var move: int = SrdSpells.summon_move(s.spells[i]) if i >= 0 else int(SrdSpells.SUMMONS.get(SrdSpells.called(n), 20))
	var conc: bool = i >= 0 and bool(s.spells[i].get("concentration"))
	var hand: bool = SrdSpells.called(n) == "Arcane Hand" and i >= 0
	_info_sheet(n, hit_col(), "On your turn (a bonus action), pick who it goes for: it moves up to %d ft toward them and attacks if it gets within 5 ft. Its hit goes to the DM. It stays until you say it's over%s.%s" % [move, " or your concentration ends" if conc else ", or a long rest",
		" It has AC 20 and %d hit points; at 0 it's over. Interposing: half cover for you." % int(s.hitPoints.max) if hand else ""],
		[["Move and attack", hit_col(), _hand_ask.bind(n) if hand else summon_turn.bind(n)], ["It's over", t.danger, func():
			SrdSpells.end_summon(ch, n)
			_changed()], ["Not now", t.text, func(): pass]])

# Its turn: who it goes for (ui/target_pick.gd ask_from: the distances from it), it walks there by
# the monsters' pathfinding (core/table_net.gd summon_path), and attacks when it got within 5 ft.
# Off a table, or its token not on the map: the roll only, to tell the DM.
# form: the Arcane Hand's other ways (_hand_form), "" its fist and every weapon's attack.
func summon_turn(n: String, form := "") -> void:
	if _blocked("bonus"):  # its attack is the bonus action, on your turn (the cast's own was one already)
		return
	if form == "" and ItemPlay.cloud(ch):  # (the attack is yours: a Spiritual Weapon out since before)
		_toast(n, ItemPlay.CLOUD_WHY, "")
		return
	var i := _spell_at(n)
	var rec := {}
	for x in SrdSpells.summons_on(ch):
		if str(x.name) == n:
			rec = x
	if i < 0 or rec.is_empty() or not is_inside_tree() or s.spells[i].computed.damage == null or (form != "Crush" and _too_soon(n, str(rec.on))):
		return  # (its crush may come on the turn it's cast, both years: the user's ruling, 2026-12-27)
	var sp: Dictionary = s.spells[i]
	var move := SrdSpells.summon_move(sp)
	var net = _table()
	# Its token gone from the map (an Undo brought the spell back, the map was changed): back beside you.
	if net != null and net.role != "" and not net.table_tokens().any(func(x): return str(x.get("id", "")) == str(rec.id)):
		var sq = net.summon_square({})
		if sq is Vector2i:
			net.summon_put(str(rec.id), n, sq.x, sq.y)
			await get_tree().create_timer(0.4).timeout
			if not is_inside_tree():
				return
	var r: Dictionary = await TargetPick.ask_from(get_tree(), t, "%s · moves up to %d ft" % [n, move], str(rec.id), move)
	if r.has("cancel") or (not r.has("skip") and str(r.get("id", "")) == ""):
		return
	var to_name := str(r.get("name", ""))
	var bonus: bool = net != null and net.role != "" and net.is_my_turn()
	if bonus:
		net.turn_use("bonus", "Bonus: " + n)
	var stood: Dictionary = net.table_token(str(rec.id)).duplicate() if not r.has("skip") else {}
	if not r.has("skip"):
		var w: Dictionary = net.summon_path(str(rec.id), str(r.id), move)
		var steps: int = (w.path as Array).size()
		net.summon_walk(str(rec.id), w.path, str(r.id))  # with no step too: its mark goes on who it's after
		if steps:
			await get_tree().create_timer(steps * net.SUMMON_STEP + 0.15).timeout
			if not is_inside_tree():
				return
		if not w.reached:
			_toast(n + " → " + to_name, [["It moves %d ft toward %s but can't get within 5 ft this turn. Nothing rolled." % [steps * int(net.grid_feet()), to_name], t.text2]], "")
			return
	if form != "":
		await _hand_form(form, sp, maxi(int(rec.castAt), int(sp.level)), r)
		return
	_ray_at = net.table_token(str(r.id)) if not r.has("skip") else {}  # its conditions, not your target's
	var h: Array = await _hit_roll(int(U.orv(sp.computed.toHit, 0)), "%s to hit" % n, _spell_aim(sp))
	var auto: bool = not h.is_empty() and h[2] != 20 and _target_fx(_spell_aim(sp)).get("crit", false) == true  # within 5 ft of a paralyzed one
	_ray_at = {}
	if h.is_empty():
		if is_inside_tree():
			_summon_back(n, str(rec.id), stood, bonus)
		return
	var head := n + (" → " + to_name if to_name != "" else "")
	var tell: bool = r.has("skip")
	var typ := str(U.orv(sp.computed.damage.get("type"), "")).to_lower()
	if h[2] == 1:
		_toast(head, h[3] + [[h[0], hit_col()], ["A miss, no damage.", t.text2]], [[str(h[1]), hit_col()]])
		if not tell:
			_miss_fx(n, typ, str(rec.id), str(r.id))
		return
	i = _spell_again(i, sp)
	var dx := _dice_at(sp, maxi(int(rec.castAt), int(sp.level)), _once_left(i))  # (Empowered Evocation: one damage roll of the spell)
	_once_used_up(i, sp)
	var dm: Array = await _damage_roll({"name": n, "damage": "%s %s" % [dx, typ]}, h[2] == 20 or auto)
	var lines: Array = h[3] + [[h[0], hit_col()], ["Damage: " + dm[0], dmg_col()]]
	if tell:
		lines.append(["Report it to the DM", t.accent])
	_toast(head, lines, [[str(h[1]), hit_col()], [" / ", t.text2], [str(dm[1]), dmg_col()]], 6.0 if tell else 4.0)
	if not tell and net != null and int(dm[1]) > 0:
		_hand.then(net.send_attack.bind({"who": str(U.dg(ch, "identity").get("name", "")), "attack": n, "to": to_name, "to_id": str(r.id),
			"dmg": int(dm[1]), "type": typ, "crit": h[2] == 20, "critical": h[2] == 20 or auto, "save": false, "roll": int(h[1]), "from_id": str(rec.id)}))

# Its to-hit closed (Cancel): it goes back to the square it stood on, and the bonus action is there again (Duet's night
# list, 2026-12-29). stood: its token as it was, {} with none on the map.
func _summon_back(n: String, id: String, stood: Dictionary, bonus: bool) -> void:
	var net = _table()
	var said := []
	if net != null and stood.has("c"):
		var now: Dictionary = net.table_token(id)
		if int(now.get("c", stood.c)) != int(stood.c) or int(now.get("r", stood.r)) != int(stood.r):
			said.append("it's back where it was")
		net.summon_put(id, n, int(stood.c), int(stood.r), str(stood.get("target", "")))
	if bonus and net != null and net.is_my_turn():
		var tu: Dictionary = net.my_turn()
		tu["bonus"] = false
		var j: int = (tu.get("did", []) as Array).rfind("Bonus: " + n)
		if j >= 0:
			tu.did.remove_at(j)
		net.turn_changed.emit()
		said.append("your bonus action is too" if said.size() else "you have your bonus action back")
	_toast(n, "No attack: the to-hit roll was closed%s." % ("; " + " and ".join(said) if said.size() else ""), "")

func _hand_ask(n: String) -> void:
	var way := await _ask_type(n, ["Fist", "Push", "Grapple", "Crush"], "Fist", {"Crush": "Crush the one it's grappling"}, "what does it do?", "Then who it goes for.")
	if way != "":
		await summon_turn(n, "" if way == "Fist" else way)

# The Arcane Hand's Forceful Hand (Push), Grasping Hand (Grapple) and its crush, once it's beside them (r: who,
# as summon_turn asked). 2024: a save on the DM's card. 2014: a contest with the hand's Strength of 26, rolled here
# with advantage against a Medium or smaller creature; the DM rolls the creature's.
func _hand_form(form: String, sp: Dictionary, lv: int, r: Dictionary) -> void:
	var n := str(sp.name)
	var y24 := _rules() == "2024"
	var mod := int(U.dg(s.abilities, str(sp.computed.get("ability", ""))).get("mod", 0))
	var aim := {"id": str(r.get("id", "")), "name": str(r.get("name", ""))}
	var head := "%s: %s%s" % [n, form.to_lower(), (" → " + str(aim.name)) if aim.name != "" else ""]
	var told: bool = not r.has("skip")
	if form == "Crush":
		var dice := _second_more(_spell_at(n), sp, "bludgeoning", SrdSpells.with_plus("%dd6" % ((4 if y24 else 2) + 2 * (lv - 5)), mod))
		var d: Array = await _weaker(await _roll_text_real(dice, "%s: crush" % n, true))
		_toast(head, [["Damage: %s bludgeoning, to one it's grappling" % d[0], dmg_col()]] + ([] if told else [["Report it to the DM", t.accent]]), [[str(d[1]), dmg_col()]])
		if told:
			_send_attack(n, null, false, int(d[1]), "bludgeoning", false, {"aim": aim, "rolls": [CombatLog.roll("damage", "%s bludgeoning" % d[0])]})
		return
	var does := "pushed up to %d ft" % maxi(5, 5 + 5 * mod) if form == "Push" else "grappled"
	if y24:
		var ab := "str" if form == "Push" else "dex"
		_toast(head, "On a failed %s save, DC %d: %s." % [ab.to_upper(), int(U.orv(sp.computed.get("dc"), 0)), does], "")
		if told:
			_send_attack(n, null, false, 0, "", true, _sc_how(sp.merged({"save": ab}, true), {"fail": does, "note": "Huge or smaller. The hand goes with it."} if form == "Push"
				else {"note": "Huge or smaller. Escaping: your spell save DC."}, [] if form == "Push" else ["Grappled"]).merged({"aim": aim}))
		return
	var tk: Dictionary = _table().table_token(str(aim.id)) if told and _table() != null else {}
	var small: bool = not tk.is_empty() and load("res://core/grapple.gd").size_rank(load("res://core/monsters.gd").token_size(tk)) in [0, 1, 2]
	var c: Array = await _roll_text_real("1d20+8", "%s: the hand's Strength check" % n)
	var lines := [["Strength check: " + str(c[0]), t.text]]
	if small:
		var c2: Array = await _roll_text_real("1d20+8", "%s: again, for its advantage" % n)
		lines.append(["Advantage, it's Medium or smaller: " + str(c2[0]), t.text2])
		c = c2 if int(c2[1]) > int(c[1]) else c
	_check_said("%s, the hand's Strength" % head, [str(c[0]), int(c[1]), 0, []])
	_toast(head, lines + [["Its check under %d: %s. Tell the DM.%s" % [int(c[1]), does, "" if small or told else " (Advantage for you if it's Medium or smaller.)"], t.accent]], [[str(c[1]), t.accent]], 6.0)

# A spell's damage that comes after the cast (SrdSpells.damage_when: Spirit Guardians as a creature
# starts its turn there, Moonbeam, a Web set alight), rolled when it happens, with the dice of the
# level it was cast at. At a table, who takes it is asked (off your turn too), and it goes to the DM
# with the save to roll, like the cast's own damage.
# first: before another casting of it (_cast): the bead held till now.
func roll_later(i: int, first := false) -> void:
	if i < 0 or i >= s.spells.size() or s.spells[i].computed.damage == null:
		return
	var sp := _as_cast(i)
	if _all_dealt(str(sp.name)):
		_toast(str(sp.name), "It's gone: it has dealt the %d damage it can." % int(SrdSpells.GONE_AT[str(sp.name)]), "")
		return
	var lv := maxi(int(ch.spells[i].get("castAt", 0)), int(sp.level))
	# Its damage again on a later turn (damageWhen "again": Call Lightning, Heat Metal; Duet's SRD gaps,
	# 2026-12-20, #5): what that takes of your turn (SrdSpells.again_cost), asked of the turn lock first and
	# spent once it's rolled; one with an attack (Vampiric Touch, Flame Blade) rolls to hit, as the cast.
	var cost := SrdSpells.again_cost(ch, str(sp.name))
	# "The next time you hit": one hit for each casting (2014 Branding Smite).
	if sp.name == "Branding Smite" and ch.spells[i].get("hitUsed", false) == true:
		_toast(sp.name, "Its extra damage was dealt already: one hit for each casting.", "")
		return
	# On your turn, yours or a creature's doing: Dragon's Breath is whoever you touched's action, Flaming
	# Sphere burns by itself unless you ram it into someone. Off your turn it's never yours.
	var asks: Dictionary = SrdSpells.WHOSE.get(str(sp.name), {})
	if not asks.is_empty() and _table() != null and _table().is_my_turn():
		var whose := await _ask_type(str(sp.name), ["you", "other"], "", asks, str(asks.ask), str(asks.hint))
		if whose == "":
			return
		cost = str(asks.cost) if whose == "you" and not Lying.paid(_table(), str(sp.name), false) else ""  # (a Flaming Sphere rolled there on the map: paid)
		i = _spell_again(i, sp)
		if i < 0:
			return
	if cost != "" and (_blocked(cost) or _too_soon(str(sp.name), str(ch.spells[i].get("castOn", "")))):
		return
	if cost != "" and sp.get("attack") != null:
		await _again_attack(i, sp, lv, cost)
		return
	if str(SrdSpells.BITES.get(SrdSpells.called(str(sp.name)), "")) == _rules():
		var my := str(sp.computed.get("ability", ""))
		await _again_attack(i, sp.merged({"computed": sp.computed.merged({"toHit": int(s.profBonus) + (int(s.abilities[my].mod) if s.abilities.has(my) else 0)}, true)}, true), lv, "")
		return
	# Delayed Blast Fireball: 1d6 more for each of your turns that ended while it waited, and it's over once
	# it goes off (core/srd_spells.gd GROWS; Duet, 2026-12-23). Counted in a fight; elsewhere it asks.
	var grows: bool = SrdSpells.GROWS.has(str(sp.name))
	var dice := _dice_at(sp, lv, _once_left(i))
	# One that comes back as something else (core/srd_spells.gd SECOND: Wall of Ice's cold air, Acid Arrow's
	# second splash), or by the turn (Storm of Vengeance), counted in a fight; elsewhere it asks.
	var by_turn := SrdSpells.turns_of(ch, str(sp.name))
	var turn := SrdSpells.grown(ch) + 1
	if not by_turn.is_empty() and (turn < 2 or _fight_id() == ""):
		var words := {}
		for k in by_turn:
			words[str(k)] = "Turn %s: %s" % [str(k) + (" on" if k == by_turn.keys()[-1] and str(sp.name) != "Tsunami" else ""), _second_dice(sp, SrdSpells.second_of(ch, str(sp.name), lv, int(k)))]
		var said := await _ask_type(str(sp.name), words.keys(), "", words, "which of your turns is it?", "The turn you cast it on is the first.")
		if said == "":
			return
		turn = int(said)
	var sec := SrdSpells.second_of(ch, str(sp.name), lv, turn)
	if sec.has("dice"):
		dice = str(sec.dice)
	if grows:
		var turns := _grown_turns(str(sp.name))
		if turns == 0 and _fight_id() == "":
			var said := await _ask_type(str(sp.name), range(0, 11).map(func(k): return str(k)), "", {}, "how many of your turns did it wait?", "1d6 more for each: a turn is 6 seconds.")
			if said == "":
				return
			turns = int(said)
		dice = SrdSpells.grown_dice(str(sp.name), dice, turns)
	if str(sp.name) == "Conjure Celestial":
		var light := await _ask_type(str(sp.name), ["Searing Light", "Healing Light"], "", {}, "which light?", "")
		if light == "Healing Light":
			var hl := await _healing_light(sp, lv)
			if hl.size():
				_changed()
				_toast(str(sp.name), hl, "")
		if light != "Searing Light":
			return
	# At a table: tick each creature it hits (several walk into Spirit Guardians at once), one roll.
	var to := []
	var net = _table()
	var place := await _bolt_place(i, sp, dice) if str(sp.name) == "Call Lightning" and _rules() == "2024" else {}
	if place.has("cancel"):
		return
	if place.has("origin"):
		var hid := _sightless()
		to = (place.monsters + place.allies).filter(func(tk): return not hid.call(tk)).map(func(tk): return {"kind": "token", "id": str(tk.get("id", "")), "name": str(tk.get("name", ""))})
	elif net != null and net.role != "" and not net.is_dm():
		var r: Dictionary = await HealPick.ask(get_tree(), t, ch, ("%s · %s" if not first else "The %s you hold goes off first · %s") % [sp.name, dice], harm_reach(sp) if not smite_spell(sp) else _weapon_reach(), 99, true, 0, false, true, HealPick.reach_of(sp) > 0)
		if r.has("cancel"):
			return
		to = r.get("to", [])
	if smite_spell(sp) and sec.is_empty() and _hit_was_crit():
		dice = crit_dice(dice)  # 2014's Branding Smite, on the hit it waited for
	var typ := str(U.orv(sp.computed.damage.get("type"), "")).to_lower()
	i = _spell_again(i, sp)  # (after the wait for who it hits)
	if SrdSpells.AURAS.get(str(sp.name), {}).has("pick") and i >= 0 and str(ch.spells[i].get("lastType", "")) != "":
		typ = str(ch.spells[i].lastType)  # Fire Shield's chill: cold (the sheet's own says fire); evil spirits: necrotic
	# A type picked at the cast (a glyph's thunder, Forbiddance's radiant), or asked now: a ritual asked
	# nothing, and Prismatic Wall's layers come one at a time.
	var kinds = SrdSpells.LAYERS.get(str(sp.name), U.dg(SrdSpells.find(str(sp.name), _rules()), "damage").get("choose"))
	if kinds is Array and i >= 0:
		var last := str(ch.spells[i].get("lastType", ""))
		if SrdSpells.LAYERS.has(str(sp.name)) or not (last in kinds):
			last = await _ask_type(str(sp.name), kinds, last)
			if last == "":
				return
			i = _spell_again(i, sp)
			if i >= 0:
				ch.spells[i]["lastType"] = last
			_once_for(sp, last)
			if not sec.has("dice") and not grows:
				dice = _dice_at(sp, lv, _once_left(i))
		typ = last
	typ = str(sec.get("type", typ))
	var into := U.ag(ch.spells[i], "castType") if i >= 0 else []
	if into.size() == 2 and typ == str(into[0]):
		typ = str(into[1])
	var sc := InApp.save_cond_in(sp, _rules())
	var sc_then := _then_words(sp, sc)
	if sc_then != "" or not (sc.get("again", false) == true or sc.get("later", false) == true):
		sc = {}  # (its condition was the cast's, or is in words)
	if not await _sc_pick(sp, sc):
		return  # nothing rolled, nothing used
	i = _spell_again(i, sp)
	if sec.has("dice"):
		dice = _second_more(i, sp, typ, dice)
	var rr: Array = await _roll_text_real(dice, "%s damage" % sp.name, true)
	var em := await _empower(sp, typ, [rr])
	rr = em.rolls[0]
	if not sec.has("dice"):
		_once_used_up(i, sp)
	if sp.name == "Branding Smite" and i >= 0:
		ch.spells[i]["hitUsed"] = true
		_changed_quiet()
	if sec.get("once", false):  # Acid Arrow's, Vitriolic Sphere's: that was all of it
		SrdSpells.end_later(ch, str(sp.name))
		_changed()
	if grows:
		if Play.concentration(ch) == str(sp.name):
			Play.end_concentration(ch)
		SrdSpells.end_later(ch, str(sp.name))
		_changed()  # now, not after the message: the sheet drawn again would take that away
	if cost != "":
		_again_spent(sp, cost)
	var names: Array = to.map(func(x): return str(x.get("name", "")))
	var saves: bool = str(sec.save) != "" if sec.has("save") else _spell_saves(sp)
	var sent := to.filter(func(x): return str(x.get("kind", "")) == "token")
	# 2014's Black Tentacles: one "already restrained by the tentacles takes 3d6 bludgeoning damage", no save.
	var held := []
	if sc.get("held", false) == true and net != null and net.in_fight():
		var Fight = load("res://core/fight.gd")
		held = sent.filter(func(x): return Fight.holds_of(Fight.entry(net.fight, str(x.id)), str(sc.cond[0])).any(func(h): return str(U.dg(h, "by").get("spell", "")) == str(sp.name))).map(func(x): return str(x.id))
	# Nobody the app can send it to (no table, someone not on the map): the player tells the DM.
	var tell: bool = (sent.size() < to.size() or to.is_empty()) and not place.has("origin") and not (net != null and net.role != "" and net.is_dm())
	var tl := [["Damage: %s %s" % [rr[0], typ], dmg_col()]] + (em.lines as Array)
	if sent.size():
		tl.append(["Sent to the DM%s" % ("" if not saves or held.size() == sent.size() else (": each rolls its save" + (", but one it holds already" if held.size() else ""))), t.text2])
	if tell:
		tl.append(["Report it to the DM", t.accent])
	if str(sec.get("then", "")) != "":
		tl.append([_cap(str(sec.then)), t.text2])
	if sc_then != "":
		tl.append(["Then: %s (the DM does that save)" % sc_then, t.text2])
	if _sc_words(sc, sc.get("cond", [])) != "" and saves and (to.is_empty() or held.size() < to.size()):  # (all held already: no save)
		tl.append(["On a failed %s save, also: %s" % [str(U.orv(sp.get("save"), "")).to_upper(), _sc_words(sc, sc.get("cond", []))], t.text2])
	_toast(str(sp.name) + (" → " + ", ".join(names) if names.size() else ""), tl, [[str(rr[1]), dmg_col()]], 6.0 if tell else 4.0)
	var who := str(U.dg(ch, "identity").get("name", ""))
	if tell and net != null and net.role != "" and int(rr[1]) > 0:
		net.log_put({"k": "later", "who": who, "name": str(sp.name), "rolled": int(rr[1]), "type": typ, "at": Time.get_unix_time_from_system()})
	if int(rr[1]) > 0 and ItemPlay.broken_by(ch, "damage").size():
		_status_saved.call_deferred()  # 2024: its damage now ends Invisibility too
	if place.has("origin"):  # a bolt placed on the map lands as the cast's did
		_lv_of[str(sp.name)] = lv
		_send_area(sp, place, int(rr[1]), typ, {"save_ab": str(U.orv(sp.get("save"), "")), "dc": int(U.orv(sp.computed.get("dc"), 0)), "half": SrdSpells.half(sp),
			"rolls": [CombatLog.roll("damage", "%s %s" % [rr[0], typ])]})
		return
	var by_save := saves
	for x in sent:
		saves = by_save and not str(x.get("id", "")) in held
		# Each to the DM with the save to roll, as an area spell's monsters (_send_area).
		var a := {"who": who, "attack": str(sp.name), "to": str(x.get("name", "")), "to_id": str(x.get("id", "")), "dmg": int(rr[1]), "type": typ, "crit": false, "save": saves,
			"magic": true, "ed": _rules(), "lv": lv,  # (not from ch.spells: a scroll's spell is off it by now) as _send_area's: Magic Resistance, a shapechanger in Moonbeam (core/save_edge.gd)
			"nofx": true}  # Spirit Guardians' or Moonbeam's burn: nothing flies from the caster
		if saves:
			a.merge({"save_ab": str(sec.get("save", U.orv(sp.get("save"), ""))), "dc": int(U.orv(sp.computed.get("dc"), 0)), "half": bool(sec.get("half", SrdSpells.half(sp)))})
		if saves and (sc.get("again", false) == true or sc.get("later", false) == true):
			a.merge(_sc_how(sp, sc, sc.get("cond", [])))  # the same save again (Sunbeam, Black Tentacles)
		_heavy_put(a, str(x.get("id", "")))  # (Ice Knife's burst, with the cast)
		if str(sec.get("then", "")) != "":
			a["then"] = str(sec.then)  # on the DM's card: Searing Smite's CON save, after its burn
		elif SrdSpells.then_of(ch, str(sp.name), int(U.orv(sp.computed.get("dc"), 0))) != "":
			a["then"] = SrdSpells.then_of(ch, str(sp.name), int(U.orv(sp.computed.get("dc"), 0)))
		elif sc_then != "":
			a["then"] = sc_then
		if int(rr[1]) > 0:
			_hand.then(net.send_attack.bind(a))

# 2024's Call Lightning: its cloud is straight above whoever casts it, and stays there. {x, y, map} in squares, {} off the map.
func _cloud_here() -> Dictionary:
	var net = _table()
	var tk: Dictionary = net.table_token(_my_token_id(net))
	return {} if not tk.has("c") else {"x": Veils.mid(tk).x, "y": Veils.mid(tk).y, "map": str(net.shared_file)}

# Where a later bolt of it lands, placed as the first was ({}: no map here, it's ticked in the list). With no range of its
# own: the cloud was cast within it, and how far you've gone since doesn't matter. On another map there's no cloud to go by.
func _bolt_place(i: int, sp: Dictionary, dice: String) -> Dictionary:
	if not _area_wanted() or not _table().map_here():
		return {}
	var area := Area.of_spell(sp).merged({"range": 0, "title": _area_title(sp, ("%s %s" % [dice, str(U.orv(sp.computed.damage.get("type"), "")).to_lower()]).strip_edges())}, true)
	var cloud := U.dg(ch.spells[i], "cloud")
	if cloud.has("x") and str(cloud.get("map", "")) == str(_table().shared_file):
		area["cloud"] = cloud
	await _bring_map()
	var place: Dictionary = await AreaPlace.ask(get_tree(), t, area, 0)
	if place.has("skip"):
		place = await MapStill.ask_area(get_tree(), t, ch, area)
	return place if place.has("cancel") or place.has("origin") else {}

# A growing spell (Delayed Blast Fireball) cast before and not gone off yet: held, or on the status row.
func _bead_waits(n: String) -> bool:
	return Play.concentration(ch) == n or n in SrdSpells.later_on(ch)

# The turns a growing spell waited: still concentrated on, or since its concentration ended (core/play.gd).
func _grown_turns(n: String) -> int:
	if Play.concentration(ch) == n:
		return SrdSpells.grown(ch)
	return int(U.num(U.dg(U.dg(U.dg(ch, "state"), "later"), n).get("grown", 0)))

# The turn's action or bonus action, for a spell's damage again (roll_later).
func _again_spent(sp: Dictionary, cost: String) -> void:
	var net = _table()
	if net == null or net.role == "":
		return
	if cost == "bonus":
		net.turn_use("bonus", "Bonus: %s again" % sp.name)
	else:
		net.turn_use("action", "%s again" % sp.name)

# Vampiric Touch's or Flame Blade's attack again on a later turn (roll_later): who it's at, its own
# to-hit roll and then the turn's action, as a cantrip's from the rail (a natural 1 misses and sends
# nothing; a natural 20 doubles its dice). A pad closed spends nothing.
# cost "": the hound's bite (SrdSpells.BITES), nothing of your turn, and not your own attack: no Hex with it.
func _again_attack(i: int, sp: Dictionary, lv: int, cost: String) -> void:
	var bite := cost == ""
	var reach := TargetPick.spell_reach(sp) if not bite else 105  # within 5 ft of the hound, which stays within 100 ft of you
	if reach <= 0:
		reach = 5  # a touch or a blade of flame in your hand (range Self)
	var at := await _aim_first(str(sp.name), reach)
	if at == "-":
		return
	var sc := InApp.save_cond_in(sp, _rules())  # what its hit does beside the damage (2024 Conjure Fey's Frightened)
	if _then_words(sp, sc) == "" and sc.get("again", false) == true and not await _sc_pick(sp, sc):
		return
	i = _spell_again(i, sp)
	var h: Array = await _hit_roll(int(U.orv(sp.computed.toHit, 0)), "%s to hit" % sp.name, _spell_aim(sp) if not bite else {})
	if h.is_empty():
		return
	if not bite:
		_again_spent(sp, cost)
	var typ := str(U.orv(sp.computed.damage.get("type"), "")).to_lower()
	var head := str(sp.name) + at
	if int(h[2]) == 1:
		_toast(head, h[3] + [[h[0], hit_col()], ["A natural 1: it misses", t.danger]], [[str(h[1]), hit_col()]])
		_miss_fx(str(sp.name), typ)
		_nat1_said(str(sp.name), h)
		return
	var crit := int(h[2]) == 20
	var auto: bool = not crit and not bite and _target_fx(_spell_aim(sp)).get("crit", false) == true  # within 5 ft of a paralyzed one
	var dx := _dice_at(sp, lv, _once_left(i))
	_once_used_up(i, sp)
	var r: Array = await _roll_text_real(crit_dice(dx) if crit or auto else dx, "%s damage%s" % [sp.name, " (critical: dice twice)" if crit or auto else ""], true)
	var em := await _empower(sp, typ, [r])
	r = em.rolls[0]
	var rr := {"lines": [], "add": 0, "parts": []}
	if not bite:
		rr = await _rider_roll({"kind": "spell", "name": str(sp.name), "type": typ}, crit or auto)  # Hex
		await _gift({"kind": "spell", "name": str(sp.name), "type": typ}, crit or auto, true, rr)
		_drain(sp, int(r[1]), rr)
	var dmg := int(r[1]) + int(rr.add)
	var sc_then := _then_words(sp, sc)
	var also := []
	if sc_then != "":
		also.append(["If it hits: %s (the DM does that save)" % sc_then, t.text2])
	elif sc.get("again", false) == true:
		if _sc_words(sc, sc.get("cond", [])) != "":
			also.append(["If it hits, also: %s" % _sc_words(sc, sc.get("cond", [])), t.text2])
	_toast(head, h[3] + [[h[0], hit_col()], ["Damage: %s %s%s" % [r[0], typ, "  critical!" if crit else ""], dmg_col()]] + em.lines + rr.lines + also,
		[[str(h[1]), hit_col()], [" / ", t.text2], [str(dmg), dmg_col()]])
	_send_attack(str(sp.name), int(h[1]), crit, dmg, typ, false, _emp_watch(int(em.cost)).merged({"rolls": _hit_rolls(h) + [CombatLog.roll("damage", "%s %s" % [r[0], typ])] + _said_rolls(rr.lines), "parts": rr.parts, "critical": crit or auto}).merged(
		{"then": sc_then} if sc_then != "" else (_sc_how(sp, sc, sc.get("cond", [])) if sc.get("again", false) == true else {})))

# What the player is told (and the table's history keeps, ui/combat_log.gd) when a spell's damage
# isn't rolled at the cast (the user, 2026-12-09: "if something is supposed to do damage and we don't
# do it, there needs to be a notification showed and logged"). dice: "3d8 radiant".
static func later_words(sp: Dictionary, dice: String, when: String, cost := "") -> String:
	if when == "later" and sp.get("attack") != null:  # Flame Blade
		return "No attack at the cast. Attack with it (%s, this turn or later): Damage on the concentration line (%s)." % ["your bonus action" if cost == "bonus" else "your action", dice]
	if when == "later":
		return "Not rolled now: its damage (%s) comes later. When it's needed, roll it with Damage %s and report it to the DM." % [dice,
			"on the concentration line" if sp.get("concentration") else "on the spell"]
	return "Not rolled: its damage (%s) only comes in a rare case (see the spell). If it happens, roll it with Damage on the spell and report it to the DM." % dice

# How a spell's damage comes again (damageWhen "again"), said at the cast. cost: what it takes of your
# turn (SrdSpells.again_cost), "" when a creature sets it off.
static func again_words(cost: String, conc := true) -> String:
	var on := "concentration line" if conc else "status row"
	if cost == "":
		return "Again while it lasts, when a creature sets it off: Damage on the %s, no new slot." % on
	return "Again on your later turns: Damage on the %s (%s), no new slot." % [on, "your bonus action" if cost == "bonus" else "your action"]

# Damage that comes back as something else (core/srd_spells.gd SECOND), said at the cast.
static func second_words(sec: Dictionary, dice: String, conc: bool) -> String:
	return "%s %s: Damage on the %s, no new slot." % [_cap(dice), str(sec.get("say", "")), "concentration line" if conc else "status row"]

# "2d4 acid": what comes after the cast's damage (SrdSpells.second_of); "More damage" by the turn.
func _second_dice(sp: Dictionary, sec: Dictionary) -> String:
	if sec.has("turns"):
		return "more damage"
	var i := _spell_at(str(sp.name))
	var lv := maxi(int(ch.spells[i].get("castAt", 0)) if i >= 0 else 0, int(sp.level))
	return ("%s %s" % [str(sec.get("dice", _dice_at(sp, lv))), str(sec.get("type", U.orv(sp.computed.damage.get("type"), ""))).to_lower()]).strip_edges()

static func _cap(w: String) -> String:
	return w.left(1).to_upper() + w.substr(1)

# How far a later spell's damage reaches from you, for the greyed rows of who takes it: a Self
# spell's area or its words (Spirit Guardians: "to a distance of 15 feet", 2024's "15-foot
# Emanation"; Fire Shield: "within 5 feet of you"), else 5; Touch 5; else its range (60 if none).
static func harm_reach(sp: Dictionary) -> int:
	var c = sp.get("computed")
	var rg = c.get("range") if c is Dictionary and c.get("range") is Dictionary else sp.get("range")
	var origin := str(rg.get("origin", "")) if rg is Dictionary else ""
	if origin == "Touch":  # Dragon's Breath: its cone from whoever you touched
		var cone := Area.of_spell(sp)
		return int(cone.size) if str(cone.get("shape", "")) == "cone" else 5
	if origin != "Self":
		return int(float(rg.feet)) if rg is Dictionary and rg.get("feet") != null and float(rg.feet) > 0 else 60
	var a := Area.of_spell(sp)
	if not a.is_empty():
		return maxi(5, int(a.get("size", 5)))
	var m := RegEx.create_from_string("(?i)(\\d+)-foot emanation|distance of (\\d+) feet|within (\\d+) feet of you").search(str(sp.get("description", "")))
	if m != null:
		for g in [1, 2, 3]:
			if m.get_string(g) != "":
				return int(m.get_string(g))
	return 5

# The rail's spell: cast at its own lowest level, as the row's Cast does; when that level is
# spent it says so (the sheet may be folded away, so it can't open the spell).
# The table (ui/table.gd) slides the folded sheet out, so a pop-up from the rail can be seen.
var reveal := Callable()

func show_from_rail(fn: Callable) -> void:
	if reveal.is_valid():
		reveal.call()
	fn.call()

func rail_cast(i: int, quick := false) -> void:  # quick: Quickened Spell (_cast)
	if not quick and _ready_out(s.spells[i]):
		_cast(i, -1)
		return
	var lv := Play.quick_level(ch, i)
	if s.spells[i].prepared or int(s.spells[i].level) == 0:
		if lv < 0:
			_higher_slot_ask(i, true, quick)
			return
	_cast(i, lv if lv > 0 and ch.spells[i].get("uses") == null else -1, false, quick)

# Its own level is spent: the lowest higher slots left, two at most (the user, 2026-12-06), or "No
# slots left". from_rail: from the tablet's or sideways rail (show_from_rail: the folded sheet
# slides out); else the Spells tab's Cast (_quick_cast, the UI audit #10).
func _higher_slot_ask(i: int, from_rail: bool, quick := false, then := Callable()) -> void:  # then: ready_spell
	var higher := Play.cast_options(ch, i).filter(func(o): return o.level > int(s.spells[i].level) and o.left > 0)
	var free: bool = Play.circle_free(ch, s.spells[i]) and not then.is_valid()  # a 2024 Land druid's Natural Recovery
	if higher.is_empty() and not free:
		_toast(s.spells[i].name, "No slots left. A rest brings them back.", "")
		return
	var btns := []
	var sp0: Dictionary = s.spells[i]
	if free:
		btns.append(["Free: Natural Recovery", t.accent, func():
			var j := _spell_again(i, sp0)
			if j >= 0:
				_cast(j, 0, false, quick)])
	for o in higher.slice(0, 1 if free else 2):
		# Found again on the tap: the list may have changed meanwhile (a spell added, an
		# item's taken off; Antigravity's review, 2026-12-13).
		var lv_o: int = o.level
		btns.append(["%s (%d%s left)" % [Play.cast_words(str(sp0.name), o.level), o.left, " pact" if o.pact else ""], t.accent, func():
			var j := _spell_again(i, sp0)
			if j >= 0 and then.is_valid():
				then.call(j, lv_o, o.pact)
			elif j >= 0:
				_cast(j, lv_o, false, quick, o.pact)])
	btns.append(["Not now", t.text, func(): pass])
	var ask := _info_sheet.bind(s.spells[i].name, t.accent, ("No level %d slots left. Cast it with a higher slot?" if higher.size() else "No level %d slots left. Cast it without one?") % int(s.spells[i].level), btns)
	if from_rail:
		show_from_rail(ask)
	else:
		ask.call()

# What a spell does to its targets (data/in_app.json "buff", core/item_play.gd; the user, 2026-12-13:
# "the in app tag system works for items and such having its effects applied, we need for that to
# be kept up"): who it's for first ("Who is it for?": you, the players near, creatures on the map;
# up to its number, more with a higher slot), the caster's pick of a damage type or a form, then on
# each one's sheet: yours here, a player's sent to their device (TableNet.send_buff), a creature's
# the DM's to count. Lines for the cast's message.
# How far a buff reaches: the spell's range, or the step's own for one of range Self that reaches
# others (Pass without Trace: 30 feet; Antigravity's review, 2026-12-13).
static func buff_reach(fx: Dictionary, sp: Dictionary) -> int:
	return int(fx.get("reach", HealPick.reach_of(sp)))

# A buff's questions (who it's for, a type, Enlarge or Reduce), asked before anything is spent, as a
# healing spell's (the review, 2026-12-17: tapped away after the slot, the action and your
# concentration were spent, Bless was on nobody). {} when there's nothing to ask, {cancel: true}
# when tapped away, else {targets, pick, choose}. lv: the level it's cast at.
func _buff_ask(i: int, sp: Dictionary, lv: int, extra := 0) -> Dictionary:
	var fx := InApp.buff_of(str(sp.name), _rules())
	if fx.is_empty():
		return {}
	var base := int(sp.get("level", 0))
	lv = maxi(lv, base)
	var most := int(fx.get("who", 1)) + int(fx.get("up", 0)) * maxi(0, lv - base) + extra  # (extra: Twinned Spell's)
	var targets := [{"kind": "me", "name": "You"}]
	var reach := buff_reach(fx, sp)
	if most > 0 and reach > 0 and is_inside_tree():
		var hr: Dictionary = await HealPick.ask(get_tree(), t, ch, "%s · %s" % [sp.name, str(fx.get("text", "")).get_slice(":", 0)], reach, most)
		if hr.has("cancel"):
			return {"cancel": true}
		targets = hr.get("to", [])
	if fx.get("not_me", false) and targets.any(func(x): return str(x.get("kind", "")) == "me"):
		_toast(str(sp.name), "It goes on another creature, not on you. Not cast.", "")
		return {"cancel": true}
	# Magic Weapon on you with more than one it can go on: which. (A friend's: their own device knows their gear.)
	var weapon := ""
	if fx.has("weapon_plus") and targets.any(func(x): return str(x.get("kind", "")) == "me"):
		var can := ItemPlay.plain_weapons(ch).filter(func(it): return str(it.get("id", "")) != "")
		var names := {}
		for it in can:
			names[str(it.id)] = str(it.get("name", "Weapon"))
		if can.size() > 1:
			weapon = await _ask_type(str(sp.name), names.keys(), "", names, "which weapon?", "One that isn't magical, equipped.")
			if weapon == "":
				return {"cancel": true}
	var pick := ""
	if fx.get("pick") is Array:
		i = _spell_again(i, sp)
		pick = await _ask_type(str(sp.name), fx.pick, str(ch.spells[i].get("lastType", "")) if i >= 0 else "", {}, "which type?", "Your pick: its resistance is to that type.")
		if pick == "":
			return {"cancel": true}
		i = _spell_again(i, sp)
		if i >= 0:
			ch.spells[i]["lastType"] = pick
	var choose := ""
	if fx.get("of") is Array:  # 2024's Guidance (a skill) and Resistance (a damage type)
		i = _spell_again(i, sp)
		choose = await _ask_type(str(sp.name), fx.of, str(ch.spells[i].get("lastType", "")) if i >= 0 else "", {"Sleight of Hand": "Sleight of Hand"}, str(fx.ask), str(fx.hint))
		if choose == "":
			return {"cancel": true}
		i = _spell_again(i, sp)
		if i >= 0:
			ch.spells[i]["lastType"] = choose
	if fx.get("choose") is Dictionary:
		var each: bool = fx.get("each", false) == true and targets.size() > 1  # 2024's Enhance Ability: "a different ability for each target"
		var whose := func(x: Dictionary) -> String: return "which for %s?" % ("you" if str(x.get("kind", "")) == "me" else str(x.get("name", "")))
		choose = await _ask_type(str(sp.name), (fx.choose as Dictionary).keys(), "", {}, whose.call(targets[0]) if each else str(fx.get("ask", "which?")), str(fx.get("hint", "Your pick: it lasts as long as the spell.")))
		if choose == "":
			return {"cancel": true}
		for x in targets if each else []:
			x["choose"] = choose if is_same(x, targets[0]) else await _ask_type(str(sp.name), (fx.choose as Dictionary).keys(), choose, {}, whose.call(x), "Your pick for each of them.")
			if x.choose == "":
				return {"cancel": true}
		if fx.choose[choose] == null:  # (Thaumaturgy's other wonders)
			targets = []
	return {"targets": targets, "pick": pick, "choose": choose, "weapon": weapon}

# ans: _buff_ask's answers (asked before the cast); none given, they're asked now.
func _buff_cast(i: int, sp: Dictionary, got: int, ans := {}) -> Array:
	var fx := InApp.buff_of(str(sp.name), _rules())
	if fx.is_empty():
		return []
	var base := int(sp.get("level", 0))
	var lv := maxi(got, base)
	if not ans.has("targets"):
		ans = await _buff_ask(i, sp, lv)
		if not ans.has("targets"):
			return [["%s: on nobody (nothing picked)" % sp.name, t.text2]]
	var targets: Array = ans.targets
	var pick := str(ans.get("pick", ""))
	var choose := str(ans.get("choose", ""))
	var rounds := SrdSpells.rounds_of(str(sp.get("duration", "")))
	var ab := str(sp.get("computed", {}).get("ability", "")) if sp.get("computed") is Dictionary else ""
	var net = _table()
	var rec := {"name": str(sp.name), "level": lv, "by": str(U.dg(ch, "identity").get("name", "")), "pick": pick, "choose": choose,
		"mod": int(s.abilities[ab].mod) if s.abilities.has(ab) else 0, "conc": str(sp.name) if sp.get("concentration") or fx.get("bond", false) else "",
		"at": int(Time.get_unix_time_from_system()), "fight": _fight_id(), "round": maxi(0, _fight_round()),
		"rounds": rounds if rounds <= 10 else 0, "hours": float(rounds) / 600.0 if rounds > 10 else 0.0}
	if int(fx.get("hp_up", 0)) > 0:
		rec["hp"] = 5 + int(fx.hp_up) * maxi(0, lv - base)
	if fx.has("hours"):  # its good outlasts the casting (Heroes' Feast: a day)
		rec.merge({"hours": float(fx.hours), "rounds": 0}, true)
	var out := []
	var others := []
	if fx.get("bond", false) and net != null:
		net.bond_over()  # cast again: the last one ends
	if fx.get("once", false):  # "ends early if you cast it again", with no concentration to tell them by
		ItemPlay.end_spell(ch, str(sp.name), "", true)
		var made := U.dg(Play._state(ch), "madeOn")
		for dev in U.ag(made, str(sp.name)) if net != null else []:
			net.take_back_buff(str(dev), str(sp.name))
		made[str(sp.name)] = targets.filter(func(x): return str(x.get("kind", "")) == "player").map(func(x): return str(x.get("id", "")))
		Play._state(ch)["madeOn"] = made
	var form: Dictionary = U.dg(U.dg(fx, "choose"), choose)
	if str(rec.conc) != "":  # on one with no sheet here too (core/table_net.gd _conc_empty)
		Play._state(ch)["concMore"] = str(rec.conc) if targets.any(func(x): return not str(x.get("kind", "")) in ["me", "player"]) else ""
	for tg in targets:
		if fx.has("hp_dice"):  # each their own roll (Heroes' Feast's 2d10)
			var rh: Array = await _roll_text_real(str(fx.hp_dice), "%s: your hit points" % sp.name) if str(tg.get("kind", "")) == "me" else _roll_text(str(fx.hp_dice))
			rec = rec.merged({"hp": int(rh[1])}, true)
			out.append(["%s: %s hit points" % [str(tg.get("name", "")), rh[0]], heal_col()])
		if str(tg.get("choose", "")) != "":  # (each their own: _buff_ask)
			rec = rec.merged({"choose": str(tg.choose)}, true)
		if str(form.get("temp_dice", "")) != "":  # Bear's Endurance
			var tr: Array = await _roll_text_real(str(form.temp_dice), "%s: temporary hit points" % choose)
			rec["temp"] = int(tr[1])
			out.append(["Temporary hit points: %s" % tr[0], heal_col()])
		match str(tg.get("kind", "")):
			"me":
				var mine: Dictionary = rec.duplicate()
				if str(ans.get("weapon", "")) != "":
					mine["weapon"] = str(ans.weapon)
				mine["from"] = ""
				mine["by"] = ""
				if fx.get("temp") is Array:  # False Life: rolled now; 2014's go with its hour, 2024's stay (instant)
					var tx := "%s + %d" % [fx.temp[0], int(fx.temp[1]) + int(fx.get("temp_up", 0)) * maxi(0, lv - base)]
					# 2024's Fiendish Vigor (its row takes no slot): "you automatically get the highest number on the die".
					var vigor: bool = _rules() == "2024" and sp.get("usesSlot", true) == false and not sp.get("item") is Dictionary and Effects.has_feature(ch, "Fiendish Vigor")
					var tr: Array = HealTo.highest(tx) if vigor else await _roll_text_real(tx, "%s: temporary hit points" % sp.name)
					if int(tr[1]) <= int(U.num(Play._state(ch).get("tempHp"))):
						out.append(["%s: you keep the %d temporary HP you have" % [tr[0], int(U.num(ch.state.tempHp))], t.text2])
						continue
					if not fx.get("instant", false):
						ItemPlay.add_spell(ch, mine)
					Play.give_temp(ch, int(tr[1]), str(mine.get("key", "")))
					out.append(["%s temporary HP%s" % [tr[0], "" if fx.get("instant", false) else ", for an hour"], heal_col()])
					continue
				var said := ItemPlay.add_spell(ch, mine)
				out.append(["On you: " + ItemPlay.text_of(ch, mine) + ((" " + said) if said != "" else ""), t.success])
			"player":
				if net != null and net.role != "":
					net.send_buff(str(tg.get("id", "")), rec)
					others.append(str(tg.get("name", "")))
			_:
				if fx.get("heal_max", false) and str(tg.get("kind", "")) == "token" and net != null and str(net.role) != "" and net.send_buff_token(str(tg.get("id", "")), str(sp.name), rounds):
					out.append(["On %s: the DM's screen counts it" % str(tg.get("name", "")), t.success])
				elif fx.get("foe", false) == true and str(tg.get("kind", "")) == "token" and str(U.dg(tg, "tk").get("npc", "")) == "":
					pass  # its save goes with the cast (_cast, foes)
				elif form.has("foe") and str(tg.get("kind", "")) == "token" and str(U.dg(tg, "tk").get("npc", "")) == "":
					# An unwilling creature: its CON save on the DM's card. (An NPC's token is taken as a friend's.)
					var what := choose.to_lower() + "d"
					_send_attack(str(sp.name), null, false, 0, "", true, _sc_how(sp, {"fail": what, "note": str(form.foe)}, []).merged({"aim": {"id": str(tg.get("id", "")), "name": str(tg.get("name", ""))}}))
					out.append(["%s: on a failed CON save, %s (the DM's card rolls it)" % [str(tg.get("name", "")), what], t.text2])
				else:
					out.append(["%s: the DM counts it (not a player's sheet)" % str(tg.get("name", "")), t.text2])
	if others.size():
		out.append(["Sent to %s's sheet%s" % [" and ".join(others), "s" if others.size() > 1 else ""], t.success])
	_buff_fx(net, str(sp.name), targets)
	return out

# A spell on friends, seen at the table: its look (ui/fx/spell_fx.gd BY_NAME: Bless and Shield of
# Faith's ring of runes) on each target's token, on every screen, as a teleport's is (an "fx" line;
# the user, 2026-12-13: "i thought that shield of faith was supposed to have a shield shader").
# Targets not on the map: none.
func _buff_fx(net, spell: String, targets: Array) -> void:
	if net == null or str(net.role) == "":
		return
	var fx := SpellFx.pick(spell, "")
	if SpellFx.shader(fx) == null:
		return
	var toks: Array = net.table_tokens()
	for tg in targets:
		var tk = tg.get("tk")
		if str(tg.get("kind", "")) == "me" and not (tk is Dictionary and tk.has("c")):
			tk = null
			for x in toks:  # a spell on you alone (Self, or no picker): your own token
				if x is Dictionary and (x.get("me", false) or (str(x.get("owner", "")) != "" and str(x.owner) == net.my_id())):
					tk = x
		if not (tk is Dictionary and tk.has("c")):
			continue
		net.log_put({"k": "fx", "fx": fx, "what": spell, "who": str(U.dg(ch, "identity").get("name", "")), "tid": str(tk.get("id", "")),
			"c": int(tk.get("c", 0)), "r": int(tk.get("r", 0)), "at": Time.get_unix_time_from_system()})

# Find Steed (core/steed.gd): its form (2014) or look (2024), its type, then its token beside you.
# Cast again: the old one goes (2024: replaced; 2014: the same steed back at full HP).
func _steed_cast(level: int) -> Array:
	var c := Steed.choices(ch)
	var forms: Array = c.forms
	if forms.is_empty():
		return []
	var words := {}
	for f in forms:
		words[f] = str(f).replace("-", " ").capitalize()
	var wee := forms.map(func(f): return Steed.small(ch, str(f))).filter(func(n): return n != "")
	var form := await _ask_type("Find Steed", forms, str(Steed.of(ch).get("form", "")), words, "which form?" if _rules() != "2024" else "what does it look like?",
		"Its stat block: the %s." % ("form's own" if _rules() != "2024" else "Otherworldly Steed (the same for every look)")
			+ (" By the book, too small for you to ride: %s." % ", ".join(wee) if wee.size() else ""))
	if form == "":
		return [["Find Steed: no steed (the picker was closed)", t.text2]]
	var type := await _ask_type("Find Steed", c.types, str(Steed.of(ch).get("type", "")), {}, "which type?", "Celestial, fey or fiend%s." % (": its slam's damage and its bonus action" if _rules() == "2024" else " instead of a beast"))
	if type == "":
		type = "Celestial"
	var atk := Steed.spell_hit(s.get("casting", []))
	var old := Steed.end(ch)
	var net = _table()
	if old != "" and net != null:
		net.summon_gone(old)
	var sd := Steed.make(ch, form, type, level, atk)
	var id: String = load("res://core/table_net.gd").new_id()
	Steed.start(ch, sd, id)
	_changed()
	if net != null and net.role != "":
		var sq = net.summon_square({})
		if sq is Vector2i:
			net.summon_put(id, str(sd.name), sq.x, sq.y, "", {"steed": true, "art": str(sd.art), "hp": int(sd.hp), "hp_max": int(sd.hp_max), "ac": int(sd.ac)})
	return [["Your steed: %s · AC %d · %d HP · %d ft." % [sd.name, int(sd.ac), int(sd.hp_max), int(sd.speed)], hit_col()]]

# "Ride it" on the cast's own message (the user's pick B, 2026-12-29: mockups/shots/app/steed-after-cast-options.jpg), up till
# it's answered. Looked after each frame (_process) while it waits: it's back after another message, after the sheet is made
# again (a tab, a hit) or anew (the phone turned: CARRY) and on the layer in use now (the sheet folded, the Map screen); it
# keeps above the turn strip, waits out of sight while a window is open, and goes once the steed is ridden, or gone.
var _steed_new := {}  # {id, title, lines}

func _steed_asks(what: Dictionary) -> void:
	_steed_new = what
	_steed_ask(true)

# now: in place of the message that's up.
func _steed_ask(now := false) -> void:
	if _steed_new.is_empty() or not is_inside_tree():
		return
	var up := is_instance_valid(_toast_node) and not _toast_node.is_queued_for_deletion()
	var asks := up and _toast_node.has_meta("asks")
	var sd := Steed.of(ch)
	if str(sd.get("id", "")) != str(_steed_new.id) or Steed.riding(ch):
		_steed_new = {}
		if asks:
			_toast_node.queue_free()
		return
	var layer := _toast_layer()
	var here := up and _toast_node.get_parent() == layer
	var busy := get_tree().get_nodes_in_group("cc_popup").any(func(p): return p.is_visible_in_tree() and not p.is_queued_for_deletion())
	if asks and here:
		_toast_node.visible = not busy
		if _toast_node.get_theme_constant("margin_bottom") != _toast_lift(layer):
			_toast_node.add_theme_constant_override("margin_bottom", _toast_lift(layer))
		return
	if busy or (here and not now):
		return  # after that one
	_toast_now(str(_steed_new.title), _steed_new.lines, "", 0.0, Callable(), [["Ride it", t.accent, func():
		_steed_new = {}
		_steed_ride(true, true)], ["Not now", t.text2, func(): _steed_new = {}]], "Later: tap the lightning bolt on the Sheet tab.")

# On it, or off it. asked: from the cast's own message, whose player may not know its card yet. In a fight it costs half your
# own speed, on your turn (core/steed.gd why_not, turn_ride). free: as the DM says so ("I was on it already").
func _steed_ride(on: bool, asked := false, free := false) -> void:
	var sd := Steed.of(ch)
	if sd.is_empty():  # (it dropped to 0 hit points while the message was up)
		_toast("Find Steed", "Your steed is gone. Cast it again to bring it back.", "")
		return
	var net = _table()
	var paid := 0
	if _steed_costs() and not free:
		var tu: Dictionary = net.my_turn()
		var why: String = net.act_block("move") if not tu.is_empty() else ""  # surprised (2014), or the DM paused it
		if why == "":
			why = Steed.why_not(ch, tu, on, _steed_gap())
		if why != "":
			_toast(str(sd.name), why, "", 5.0)
			return
		var at := _steed_tok()
		paid = Steed.cost(ch)
		Steed.turn_ride(ch, tu, on, [int(at.c), int(at.r)] if at.has("c") else [])
		net.turn_changed.emit()
	elif on and Play.has_condition(ch, "Prone"):
		_toast(str(sd.name), "You're Prone: stand up first.", "")
		return
	else:
		if not on and _steed_costs():
			Steed.off_free(net.my_turn())
		Steed.ride(ch, on)
	_status_saved()
	_changed()
	var feet := " It took %d ft of your own movement." % paid if paid > 0 else ""
	var wee := Steed.small(ch, str(sd.get("form", ""))) if on else ""
	if wee != "":
		feet += " By the book a mount is at least one size larger than its rider, so this one (%s) is too small. Ask your DM." % wee
	_toast(str(sd.name), ("You're riding it: its speed is yours, and it moves with you." + feet + (" To get off, tap the lightning bolt on the Sheet tab." if asked else "")) if on
		else "You're off it: it stays where it is." + feet, "", 8.0 if wee != "" else 6.0 if asked else 4.0)

# In a fight at the table, with a place in it: getting on or off is part of a turn's move.
func _steed_costs() -> bool:
	var net = _table()
	return net != null and net.role != "" and net.in_fight() and not net.my_entry().is_empty()

# How many squares off it stands, -1 with no map or no token to go by.
func _steed_gap() -> int:
	var f := TargetPick.table_toks(get_tree())
	var at := _steed_tok()
	return -1 if at.is_empty() or int(f.mine) < 0 else TargetPick.gap(f.toks[f.mine], at)

# "If you're knocked prone while mounted" (both years): a DC 10 DEX save, or you fall off, Prone, within 5 ft of it. Whatever
# made you Prone (a failed save, the DM's card, your own Status, 0 hit points), it's asked here, once nothing else is open.
# Made: you keep your seat, so you're not Prone after all (docs/srd-rulings.md, "Riding").
var _holding := false

func _steed_seat() -> void:
	if _holding or not Steed.riding(ch) or not Play.has_condition(ch, "Prone") or not is_inside_tree() or load("res://ui/turn_ui.gd").pick_sheet(get_tree(), ch) != self:
		return
	if get_tree().get_nodes_in_group("cc_popup").any(func(p): return p.is_visible_in_tree() and not p.is_queued_for_deletion()):
		return  # after that one
	_hold_on("You're knocked Prone")

# The save to stay on it. what: why, for its title.
func _hold_on(what: String) -> void:
	if _holding or not Steed.riding(ch):
		return
	_holding = true
	var no: String = str(Play.d20_effects(ch, "save", "dex").get("fail", ""))
	if no != "":  # Stunned, Unconscious…: it fails by itself
		_holding = false
		_steed_fall("%s: you fall off your steed (%s)." % [what, no])
		return
	_must = true  # (no Cancel: it's owed)
	var roll: Array = await _d20("save", "dex", int(s.saves.dex.total), "Stay on your steed (DC 10)", "", {"dc": 10})
	_holding = false
	if roll.is_empty() or not Steed.riding(ch):
		return  # the number pad was closed: a rider who's Prone is asked again
	var made: bool = int(roll[1]) >= 10
	if made:
		if Play.has_condition(ch, "Prone"):
			Play.set_condition(ch, "Prone", false)
			_status_saved()
			_changed()
		_toast("Stay on your steed (DC 10)", roll[3] + [[roll[0], t.text], ["You stay on it.", t.success]], [[str(roll[1]), t.success]])
		_steed_told("stays on the steed (DEX save %d, DC 10)" % int(roll[1]))
	else:
		_steed_fall("You fall off, Prone beside it.", roll)

func _steed_fall(words: String, roll := []) -> void:
	if _steed_costs():
		Steed.off_free(_table().my_turn())
	if not Play.has_condition(ch, "Prone"):  # (what made them Prone keeps its mark: the DM's Undo takes it back)
		Play.set_condition(ch, "Prone", true)
	Steed.unseat(ch)
	_status_saved()
	_changed()
	if roll.size():
		_toast("Stay on your steed (DC 10)", roll[3] + [[roll[0], t.text], [words, t.danger]], [[str(roll[1]), t.danger]])
		_steed_told("falls off the steed (DEX save %d, DC 10)" % int(roll[1]))
	else:
		_toast(str(Steed.of(ch).get("name", "Your steed")), words, "", 5.0)
		_steed_told("falls off the steed")

func _steed_told(did: String) -> void:
	var net = _table()
	if net != null and net.role != "":
		net.log_put({"k": "fight", "text": "%s %s." % [net.char_name(ch), did], "at": Time.get_unix_time_from_system()})

# What the DM says happened to the steed under you: pushed or dragged, both years the save. Knocked Prone: 2024 the same save;
# 2014: "you can use your reaction to dismount it as it falls and land on your feet. Otherwise, you are dismounted and fall prone".
func _steed_shaken() -> void:
	var y24 := Steed.year_of(ch) == "2024"
	var btns := [["It's pushed or dragged", t.accent, _hold_on.bind("Your steed is moved")], ["It's knocked Prone", t.accent, _hold_on.bind("Your steed falls") if y24 else _steed_down]]
	_info_sheet("What happened to your steed?", hit_col(), "Pushed or dragged against its will: a DC 10 DEX save, or you fall off, Prone beside it.\n" + ("Knocked Prone: the same save." if y24
		else "Knocked Prone: your reaction lets you land on your feet. Without it you fall off, Prone beside it."), btns)

func _steed_down() -> void:
	var net = _table()
	var can: bool = Play.cant_act(ch) == "" and Lasting.no_react(Play.conditions(ch)) == "" and not (_steed_costs() and (net.reaction_spent() or net.surprised()))
	if not can:
		_steed_fall("It falls, and you with it: you're Prone beside it.")
		return
	_info_sheet("Your steed falls", hit_col(), "Your reaction: get off it as it falls, and land on your feet.", [["Use your reaction", t.accent, func():
		if _steed_costs():
			net.use_reaction(true)
			Steed.off_free(net.my_turn())
		Steed.ride(ch, false)
		_status_saved()
		_changed()
		_toast("Your steed falls", "You land on your feet beside it.", "")
		_steed_told("jumps off the falling steed and lands on their feet")],
		["Fall", t.danger, _steed_fall.bind("It falls, and you with it: you're Prone beside it.")]])

# Its card (Status, or the turn's Action list): its numbers, Ride it / Get off, its attacks, Dismiss.
func steed_info() -> void:
	var sd := Steed.of(ch)
	if sd.is_empty():
		return
	var net = _table()
	var tk: Dictionary = net.table_token(str(sd.get("id", ""))) if net != null and net.role != "" else {}
	var hp := int(tk.get("hp", sd.get("hp", 0))) if not tk.is_empty() else int(sd.get("hp", 0))
	var lines := ["AC %d · HP %d / %d · Speed %d ft%s" % [int(sd.ac), hp, int(sd.hp_max), int(sd.speed), (" · Fly %d ft" % int(sd.fly)) if int(sd.get("fly", 0)) > 0 else ""]]
	var atks := Steed.attacks(ch, s.get("casting", []))
	for a in atks:
		lines.append(Steed.attack_line(a))
	for n in sd.get("notes", []):
		lines.append(str(n))
	var btns := []
	var riding := Steed.riding(ch)
	var costs := _steed_costs()
	btns.append([("Get off" if riding else "Ride it") + (" · %d ft" % Steed.cost(ch) if costs else ""), t.accent, _steed_ride.bind(not riding)])
	if costs:  # "I was on it already"
		btns.append(["%s, no feet: the DM's word" % ("Off" if riding else "On"), t.text2, _steed_ride.bind(not riding, false, true)])
	if riding:
		btns.append(["It's pushed, or falls ›", t.text2, _steed_shaken])
	for a in atks:
		btns.append([str(a.name) + " ›", t.text2 if _steed_held() else hit_col(), steed_attack.bind(a)])
	btns.append(["Dismiss", t.danger, func():
		var id := Steed.end(ch)
		if id != "" and net != null:
			net.summon_gone(id)
		_status_saved()
		_changed()])
	_info_sheet("Your steed: " + str(sd.name), hit_col(), "\n".join(lines), btns)

# 2024: "it functions as a controlled mount while you ride it", with those three actions only. 2014 lets a rider leave it
# to act by itself, so its attack stays (docs/srd-rulings.md, "Riding").
func _steed_held() -> bool:
	return Steed.riding(ch) and _steed_costs() and Steed.year_of(ch) == "2024"

# Its token on the table's map, {} without one.
func _steed_tok() -> Dictionary:
	for x in TargetPick.table_toks(get_tree()).toks:
		if x is Dictionary and str(x.get("id", "")) == str(Steed.of(ch).get("id", "-")):
			return x
	return {}

# The steed attacks (its own roll: its bonus, or 2024's your spell attack): at your target, its
# damage to the DM's card as yours is. Aimed from its own token: sent in, it may be far from yours.
# opp: its opportunity attack, at the one leaving its reach (ui/opp_card.gd aimed at it, and marked its reaction).
func steed_attack(a: Dictionary, opp := false) -> void:
	var nm := "Steed's %s" % str(a.name)
	if _steed_held():
		_toast(nm, "While you ride it, your steed takes only the Dash, Disengage or Dodge action. Get off it first.", "", 5.0)
		return
	_aim_stand = str(Steed.of(ch).get("id", "")) if not opp else ""
	var at: String = await _aim_first(nm, 5) if not opp else await _charm_stop(nm, " → " + str(_table().my_target().get("name", "")), str(_table().my_target().get("id", "")))
	if at == "-":
		if opp:
			Steed.react(_table(), false)
		return
	# Real dice: the number pad; tapped away, no attack (as yours: _d20). "Roll it for me": the app's
	# d20 (the sweep, 2026-12-17: a closed pad rolled the app's d20 and sent the attack all the same).
	var fx := _target_fx({"steed": true, "opp": opp})
	var r := Play.roll_d20({}, "attack", "", "", fx)  # ({}: nobody's sheet, its own roll)
	var goes_at := str(_aimed(_table()).get("name", "")) if _table() != null and _table().role != "" else ""
	if not await _box({"title": nm + " to hit", "cancel": true, "sub": ("At %s · " % goes_at if goes_at != "" else "") + "d20 %s %d" % ["+" if int(a.hit) >= 0 else "−", absi(int(a.hit))], "note": _two_said(r)}):
		if opp:
			Steed.react(_table(), false)
		return
	if RollPad.real_dice():
		var got: Dictionary = await RollPad.ask(get_tree(), t, nm + " to hit", "d20", int(a.hit), _two_dice(r))
		if got.has("cancel"):
			if opp:
				Steed.react(_table(), false)
			return
		var n := clampi(int(got.get("n", 0)), 0, 20)
		if n > 0:
			r.merge({"d": n, "dice": [n], "real": true, "line": _kept(r, n)}, true)
	var d := int(r.d)
	_hand.add_d20(r)
	_dice_go.call_deferred()
	DiceMoment.d20(get_tree(), ch, _hand, d, "attack")
	var hit := d + int(a.hit)
	_dice_said = _said_for("attack", nm, hit)
	var pre := [[str(r.line), t.success if r.mode == "adv" else (t.danger if r.mode == "dis" else t.text2)]] if str(r.line) != "" else []
	var h := ["To hit: d20 (%d) %s %d = %d%s" % [d, "+" if int(a.hit) >= 0 else "−", absi(int(a.hit)), hit, "  natural 20!" if d == 20 else ""], hit, d, pre, str(r.mode), false, r.dice]
	if d == 1:
		_toast(nm + at, pre + [["d20 (1): a miss", hit_col()]], [[str(hit), hit_col()]])
		_nat1_said(nm, h, {}, false)
		return
	var auto: bool = d != 20 and fx.get("crit", false) == true
	var dice := str(a.dice)
	if d == 20 or auto:
		var m := RegEx.create_from_string("^(\\d+)d(\\d+)").search(dice)
		if m != null:
			dice = "%dd%s" % [int(m.get_string(1)) * 2, m.get_string(2)] + dice.substr(m.get_end())
	_box_was = {"was": "%d %s %d = %d%s" % [d, "+" if int(a.hit) >= 0 else "−", absi(int(a.hit)), hit, "  natural 20!" if d == 20 else ""], "was_for": nm + " to hit"}
	var one := _dice_plus(dice)
	var by_app: bool = not await _dmg_box(nm + " damage", one[0], one[1], "A critical hit: the dice twice" if d == 20 or auto else "")
	var dm: Array = _roll_text(dice) if by_app else await _roll_text_real(dice, nm + " damage")
	_send_attack(nm, hit, d == 20, int(dm[1]), str(a.type), false, {"steed": true, "critical": d == 20 or auto, "rolls": _hit_rolls(h) + [CombatLog.roll("damage", str(dm[0]))],
		"from_id": str(_steed_tok().get("id", ""))}.merged({"after": {"on": "", "do": [{"p": "Bite", "dc": int(a.dc), "y24": false}]}} if a.has("dc") else {}))  # (its cover, and where it flies from, on the DM's card: its own; without a token, its rider's)
	if auto:
		pre.append(["A critical hit if it hits: it can't move and it's within 5 ft (its dice doubled)", t.accent])
	var also := [[Steed.also(a), t.accent]] if Steed.also(a) != "" else []
	_toast(nm + at, pre + [[h[0], hit_col()], ["Damage: %s %s" % [dm[0], str(a.type)], dmg_col()]] + also,
		[[str(hit), hit_col()], [" / ", t.text2], [str(dm[1]), dmg_col()]])

# Cast a spell from an item (core/item_spells.gd; the user's picks A and C, 2026-12-13): the free
# rules' spell joins the character's spells for the cast (the item's DC and attack bonus, its
# charges instead of a slot: core/play.gd cast), goes through _cast like any spell (placed, aimed,
# rolled, sent to the DM), and leaves again. n: the charges spent. A scroll of a higher level than
# you can cast asks for the spellcasting check first (both years; a failure loses the scroll).
func cast_from_item(o: Dictionary, n: int) -> void:
	if str(o.spell) == "Regain a Slot":  # a Pearl of Power: nothing to aim or roll
		if _blocked("cast"):
			return
		var got := SlotsBack.pearl(ch)
		if got != "":
			ItemSpells.spend(ch, ItemSpells.spell_entry(ch, o, n).item)
			if _table() != null:
				_table().turn_use("action", str(o.item))
			_changed()
		_toast(str(o.item), got if got != "" else "No spent slot it can bring back.", "")
		return
	var why := ItemSpells.why_not(ch, o)
	if why != "":
		_toast(str(o.item), why, "")
		return
	var e := ItemSpells.spell_entry(ch, o, n)
	if e.is_empty():
		return
	# Raging, in a beast's shape or (2024) in a Silence: said before the scroll's check, which could lose it (Duet, 2026-12-23).
	var cant := Effects.no_casting(ch, str(e.name), e) if e.get("power", false) != true else ""
	if cant != "":
		_toast(str(o.item), cant, "")
		return
	if _scroll_check(o):
		if _blocked(_cast_kind(o.sp)):
			return
		if ItemRules.untrained(ch, [], true) != "":
			_toast(str(o.item), "You can't cast spells while wearing %s: you're not trained with it." % ItemRules.untrained(ch, [], true), "")
			return
		var ab := str(e.get("ability", "int"))
		var dc := 10 + int(o.sp.level)
		var r: Array = await _d20("check", ab, int(U.dg(s.checks, ab).get("total", 0)), "%s check: DC %d" % [str(Rules.FULL.get(ab, "ability")).capitalize(), dc], "", {"dc": dc})
		if r.is_empty():
			return
		_check_said("%s: %s check" % [str(o.item), str(Rules.FULL.get(ab, "ability")).capitalize()], r, {"said": "it can be cast" if int(r[1]) >= dc else "the scroll crumbles"})
		if int(r[1]) < dc:
			_item_failed(o, "the scroll failed")
			_toast(str(o.item), r[3] + [[r[0], t.text], ["Under DC %d: the spell fades from the scroll, and the scroll crumbles." % dc, t.danger]], [[str(r[1]), t.danger]])
			return
	# A Wind Fan again before dawn: 20% more each time that it tears instead (both years).
	if int(o.more.get("torn", 0)) > 0:
		if _blocked(_cast_kind(o.sp)):
			return
		var r: Array = await _roll_text_real("1d100", "%s: it tears on %d or less" % [str(o.item), int(o.more.torn)])
		if r.is_empty():
			return
		if int(r[1]) <= int(o.more.torn):
			_item_failed(o, "the fan tore")
			_toast(str(o.item), [[r[0], t.text], ["%d or less: it doesn't work, and tears into useless tatters." % int(o.more.torn), t.danger]], [[str(r[1]), t.danger]])
			return
	var went: bool = await _cast_entry(e)
	if went and e.get("spare", false) == true:  # 2014's javelin, hurled: its own hit has 4d6 more (core/item_play.gd SWITCHES)
		ItemPlay.set_switch(ch, Play.item(ch, str(o.id)), true, _fight_id(), maxi(0, _fight_round()))
		_changed()
	if went and str(o.item).begins_with("Gem of Brightness"):
		ItemPlay.end(ch, "sw:" + str(o.id))  # its light: "until you use another function of the gem"
		var gem = Play.item(ch, str(o.id))
		if gem is Dictionary and int(ItemSpells.charges(gem)[0]) <= 0:
			gem.merge({"name": "Jewel (a spent Gem of Brightness)", "magic": false, "rarity": null, "charges": null, "description": "A nonmagical jewel worth 50 gp."}, true)
		_changed()
	if went and o.more.get("bursts") is Array:
		await _bursts(o)
	if went and int(U.num(e.item.get("n", 0))) > 0:  # (a Staff of the Woodlands' Pass without Trace is free: no charge was its last)
		_last_charge(str(o.id))

# A spell that isn't on the sheet, cast by a class feature: the feature's use (key: its counter's, or a slot's) for a
# slot, no materials, in one action. As an item's is, on the sheet for the cast only.
func cast_by(feature: String, cls: String, spell: String, key: String) -> void:
	var e: Dictionary = SrdSpells.find(spell, _rules()).duplicate(true)
	if e.is_empty():
		return
	e.merge({"prepared": true, "usesSlot": false, "source": cls, "ability": "wis", "castingTime": "1 action", "components": str(e.get("components", "")).get_slice(", M", 0).get_slice("(", 0).strip_edges(),
		"item": {"id": "", "key": "by:" + feature, "name": feature, "n": 1, "level": int(e.level), "scroll": false, "dc": null, "atk": null, "res": key}}, true)
	await _cast_entry(e)

# Whether it was cast (its use spent).
func _cast_entry(e: Dictionary) -> bool:
	if not (ch.get("spells") is Array):
		ch["spells"] = []
	ch.spells.append(e)
	s = Rules.compute(ch)
	ItemSpells.casting += 1
	Play.last_spent = {}
	await _cast(ch.spells.size() - 1, int(e.item.level))
	ItemSpells.casting = maxi(0, ItemSpells.casting - 1)
	var went: bool = str(U.dg(Play.last_spent, "item").get("key", "")) == str(e.item.key)
	# Held while it lasts (a Wall of Fire concentrated on, a spell whose damage comes later, a
	# Spiritual Weapon on the map): its Damage or its turn needs it. _item_spells_sweep lets it go after.
	if not ItemSpells.lasting(ch, str(e.name)):
		ch.spells.erase(e)
	_changed()
	return went

# A Horn of Blasting: "Each use of the horn's magic has a 20 percent chance of causing the horn to explode" (both
# years): to the one who blew it, and the horn is gone.
func _bursts(o: Dictionary) -> void:
	var r: Array = await _roll_text_real("1d100", "%s: it explodes on 20 or less" % str(o.item))
	if r.is_empty():
		return
	if int(r[1]) > 20:
		_toast(str(o.item), [["d100: %s. It holds (it explodes on 20 or less)." % r[0], t.text]], [[str(r[1]), t.success]])
		return
	var it = Play.item(ch, str(o.id))
	if it is Dictionary:
		it["quantity"] = maxi(0, int(U.num(it.get("quantity", 1))) - 1)
	var d: Array = await _roll_text_real(str(o.more.bursts[0]), "%s explodes: damage to you" % str(o.item))
	if d.is_empty():
		d = _roll_text(str(o.more.bursts[0]))
	_changed()
	_toast(str(o.item), [["d100: %s. It explodes, and it's gone." % r[0], t.danger], ["%s %s to you" % [d[0], str(o.more.bursts[1])], dmg_col()]], [[str(d[1]), dmg_col()]])
	_harm_me(str(o.item), int(d[1]), str(o.more.bursts[1]))

# Damage an item of yours does to you (a horn that explodes, a Potion of Poison), and the save that goes with it, asked
# as another player's area is: your resistances, the DM's Undo and concentration as with any hit. save: {save_ab, dc, cond_fail, cond_left}.
func _harm_me(what: String, n: int, typ: String, save := {}) -> void:
	var net = _table()
	var me := str(U.dg(ch, "identity").get("name", ""))
	if net != null and net.role != "" and not net.is_dm():
		for h in [{"dmg": n, "type": typ}] + ([save.merged({"dmg": 0, "type": "", "save_only": true, "half": false})] if not save.is_empty() else []):
			net.send_area_hit(net.my_id(), h.merged({"from": what, "attack": what, "to": me, "magic": true}))
		return
	Play.damage(ch, int(Play.after_defenses(ch, n, typ.capitalize(), true)[0]))
	_changed()

# A cast from an item that failed: the item is lost, and the turn's action (or what it takes) with it.
func _item_failed(o: Dictionary, why: String) -> void:
	var it = Play.item(ch, str(o.id))
	if it is Dictionary:
		it["quantity"] = maxi(0, int(U.num(it.get("quantity", 1))) - 1)
	ItemPlay.broken_by(ch, "cast")  # trying to cast it counts as casting
	var net = _table()
	if net != null and net.role != "":
		var kind := _cast_kind(o.sp)  # a bonus-action or reaction spell's scroll spends that
		kind = kind if kind in ["bonus", "reaction"] else "action"
		if kind == "action" and net.readied():
			net.ready_use()  # readied: the reaction goes with it
		else:
			net.turn_use(kind, ("Bonus: " if kind == "bonus" else "") + "%s (%s)" % [str(o.spell), why])
	_changed()

# A spell from an item held while it lasted (cast_from_item): gone once it doesn't.
func _item_spells_sweep() -> void:
	if ItemSpells.casting > 0 or not (ch.get("spells") is Array):
		return  # a cast from an item is under way (on this sheet or another of the same character)
	var n: int = ch.spells.size()
	ItemSpells.clean(ch)
	if ch.spells.size() != n and storage != null:
		storage.save(ch)

# Reading this scroll asks for the check: its spell is of a higher level than your slots, or your Mystic Arcanum, reach.
func _scroll_check(o: Dictionary) -> bool:
	return o.scroll and int(o.sp.get("level", 0)) > maxi(_top_slot(), ItemSpells.scroll_arcanum(ch, o))

# The highest spell slot level the character has (pact slots too), 0 with none.
func _top_slot() -> int:
	var top := 0
	var slots := U.dg(ch, "spellSlots")
	for sl in Play.std_slots(ch):
		top = maxi(top, int(sl.level))
	var pact = slots.get("pact")
	if pact is Dictionary and U.num(pact.get("max")) > 0:
		top = maxi(top, int(U.num(pact.get("level"))))
	return top

# Placing an area spell: at a table, as a player, on your turn in a fight or any time outside one
# (last night's downside: a Fireball to open a fight went to one target).
func _area_wanted() -> bool:
	var net = _table()
	return net != null and net.role != "" and not net.is_dm() and (net.is_my_turn() or not net.in_fight() or net.readied())

# An area spell is placed on the table's map, so the map comes up first (last night's downside: a
# sheet slid out over the map, or the Spells tab in the area, fell back to one target). Only the
# table view (sideways, tablets): a phone held upright is the sheet and messages only (the user,
# 2026-12-08), so there it goes to one target as before.
func _bring_map() -> void:
	if not is_inside_tree():
		return
	var p := get_parent()
	while p != null and not p.has_method("show_map_for_area"):
		p = p.get_parent()
	if p == null:
		return
	p.show_map_for_area()
	for k in 3:
		await get_tree().process_frame

# A teleport's square (Misty Step): the table waits for it (TableNet.start_jump) and the map comes
# up, the squares in reach lit: the map beside the sheet, or the Map screen on a phone.
func _start_jump(what: String, ft: int, where := "") -> void:
	var net = _table()
	if net == null:
		return
	net.start_jump(what, ft, where)
	var p := get_parent()
	while p != null and not p.has_method("show_map_for_area"):
		p = p.get_parent()
	if p != null:
		p.show_map_for_area()
		return
	await load("res://ui/table_map.gd").move_now(self, t)

var _aim_stand := ""  # my steed's token, while it's the one attacking: the next question measures from it

# On your turn in a fight: "Who are you attacking?" first (ui/target_pick.gd; the user,
# 2026-12-07). " → Goblin" for the roll's title, "" (no question, or nobody), "-" tapped away.
# many: ask even with a target in reach when more than one enemy is beside you (Grapple, Shove:
# the user, 2026-12-11, "asking who if more than one enemy").
func _aim_first(what: String, reach_ft: int, max_ft := -1, many := false) -> String:
	var stand := _aim_stand
	_aim_stand = ""
	if not is_inside_tree() or not TargetPick.wanted(get_tree()):
		return ""
	# Still standing from the last attack and still in reach: the same target, no question (the user,
	# 2026-12-07). Out of reach (you moved, or a bow's target and now a dagger: the review,
	# 2026-12-07), the question again. A ranged weapon reaches to its long range (max_ft).
	# Another one: tap its token, or "Target: … · change" in the turn strip's Attack list.
	# An enemy come up beside you while your target is further off (the user, 2026-12-10:
	# "immediate threats"): the question again, saying who.
	var tg: Dictionary = _table().my_target()  # never one in another room's fight
	var up := TargetPick.threat_near(get_tree(), str(tg.get("id", "")), stand) if not tg.is_empty() else {}
	if not tg.is_empty() and not (tg.has("hp") and int(tg.hp) <= 0) and TargetPick.can_reach(get_tree(), str(tg.get("id", "")), max_ft if max_ft > 0 else reach_ft, stand) and up.is_empty() \
			and not (many and TargetPick.beside_count(get_tree()) > 1):
		return await _charm_stop(what, " → " + str(tg.get("name", "")), str(tg.get("id", "")))
	# Nobody targeted (or they're down) and the map showing: the map asks first, "Tap your target for
	# Divine Smite" with From a list, as the turn strip's Attack › does (the user's test, 2026-12-21:
	# Bonus › Divine Smite › Cast opened the list). Someone out of reach tapped: the list, with its
	# Move first.
	if tg.is_empty() or (tg.has("hp") and int(tg.hp) <= 0):
		var m = TargetPick.table_toks(get_tree()).get("map")
		if m != null and m.has_method("ask_who_on_map_for") and not ch.get("tester", false):  # (a play test: the map is the DM's, its taps too)
			var r0: Dictionary = await m.ask_who_on_map_for(what)
			if not is_inside_tree():
				return "-"
			if r0.has("cancel"):
				return "-"
			if str(r0.get("id", "")) != "" and TargetPick.can_reach(get_tree(), str(r0.id), max_ft if max_ft > 0 else reach_ft, stand):
				return await _charm_stop(what, " → " + str(r0.name), str(r0.id))
	var why := ("%s is right beside you." % str(up.get("name", "An enemy"))) if not up.is_empty() and not (tg.has("hp") and int(tg.hp) <= 0) else ""
	var r: Dictionary = await TargetPick.ask(get_tree(), t, what, reach_ft, max_ft, why, "", stand)
	if not up.is_empty() and not r.has("cancel"):
		TargetPick.told(str(tg.get("id", "")), str(up.get("id", "")))
	if r.get("move", false):
		_move_first(what)  # nothing rolled
		return "-"
	if r.has("cancel"):
		return "-"
	return await _charm_stop(what, (" → " + str(r.name)) if str(r.get("name", "")) != "" else "", str(r.get("id", "")))

# Charmed (both years): no attack on the charmer, and nothing harmful aimed at them. "-" unless "Anyway" (the DM
# may have ended it); asked only when the app knows who it was.
func _charm_stop(what: String, at: String, id: String) -> String:
	var net = _table()
	var c: Dictionary = Reminders.from_whom(net, net.my_entry(), "Charmed") if net != null and id != "" else {}
	if str(c.get("id", "-")) != id:
		return at
	var go := await _ask_type(what, ["anyway"], "", {"anyway": "Anyway"}, "you're Charmed by %s" % str(c.name),
		"You can't attack %s, or aim anything harmful there, while it lasts. Close this and pick another target." % str(c.name))
	return at if go == "anyway" else "-"

# Move first (your target out of reach, ui/target_pick.gd): beside a map (a tablet, a phone on its
# side, a wide window) the map comes up to drag your token on; a phone held upright opens the
# pegboard (ui/table_map.gd) with your peg already picked up (the user, 2026-12-09).
func _move_first(what: String) -> void:
	if not is_inside_tree():
		return
	var p := get_parent()
	while p != null and not p.has_method("show_map_for_area"):
		p = p.get_parent()
	if p != null:
		_toast(what, "Move your token on the map, then attack again.", "")
		p.show_map_for_area()
		return
	await load("res://ui/table_map.gd").move_now(self, t)

# The turn strip counts what the player does (core/table_net.gd my_turn): an attack from the sheet.
func _turn_used(kind: String, a := {}) -> void:
	var net = _table()
	if net != null:
		if kind == "attack" and str(a.get("kind", "")) == "spell":
			net.cantrip_used(a, _beams(a))  # a cantrip: a whole action (core/table_net.gd _cantrip_block)
		else:
			if kind in ["attack", "whole"] and not a.is_empty():
				net.swung(a)  # with a light weapon or not: the off-hand attack's reminder
			if kind == "whole":  # one attack that takes the whole action (2014's thrown flasks and Net)
				net.turn_use("action", str(a.name))
			else:
				net.turn_use(kind)
		if kind in ["attack", "whole"] and not net.turn.is_empty():
			net.turn["rolls"] = int(net.turn.get("rolls", 0)) + 1  # rolled, not marked: no undo (ui/turn_ui.gd)

# Initiative from the sheet answers the DM's call (sheet-only players too): r = _d20's.
func _initiative_rolled(r: Array) -> void:
	var net = _table()
	if net == null or not net.in_fight():
		return
	var e: Dictionary = net.my_any_entry()  # a waiting fight's call too
	if not e.is_empty() and e.get("init") == null:
		_dice_go()
		_hand.then(net.fight_op.bind({"op": "init", "id": str(e.id), "total": int(r[1]), "d": int(r[2]), "real": RollPad.real_dice()}))

# With real dice: what the dice showed (the number pad), plus the bonus: ["2d6 (yours: 7) + 3 = 10", 10],
# or [] with the app's dice (or the player tapped away: the app rolls then).
func _real_dice(dice: String, bonus: int, title: String, note := "") -> Array:
	if not RollPad.real_dice():
		return []
	var got: Dictionary = await RollPad.ask(get_tree(), t, title, dice, bonus, note)
	_tap_now(_tap_main)
	if not got.has("n"):
		return []
	var txt := "%s (yours: %d)" % [dice, int(got.n)]
	if bonus != 0:
		txt += " %s %d" % ["+" if bonus > 0 else "−", absi(bonus)]
	return ["%s = %d" % [txt, int(got.total)], int(got.total)]

# Every die's count doubled, the bonus kept: "1d10 + 4" → "2d10 + 4" (a critical hit).
static func crit_dice(expr: String) -> String:
	var out := ""
	var at := 0
	for m in RegEx.create_from_string("(\\d+)d(\\d+)").search_all(expr):
		out += expr.substr(at, m.get_start() - at) + "%dd%s" % [int(m.get_string(1)) * 2, m.get_string(2)]
		at = m.get_end()
	return out + expr.substr(at)

# dmg: a spell's damage (the dice skins' feats count it).
func _roll_text_real(expr: String, title: String, dmg := false) -> Array:
	var m := RegEx.create_from_string("(\\d+)d(\\d+)\\s*([+-]\\s*\\d+)?").search(expr)
	if m != null:
		var plus := int(m.get_string(3).replace(" ", "")) if m.get_string(3) != "" else 0
		var main := dmg or title.ends_with(" healing")
		var by_app := false
		if _ahead_now(title):
			_throw_word = " healing" if title.ends_with(" healing") else (" damage" if title.contains(" damage") else "")
		elif not _just_tapped() or (main and not _tap_main):
			by_app = not await _dmg_box(title, "%sd%s" % [m.get_string(1), m.get_string(2)], plus)
		var real: Array = [] if by_app else await _real_dice("%sd%s" % [m.get_string(1), m.get_string(2)], plus, title)
		if real.size():
			if dmg:
				_feat_typed(int(m.get_string(1)), int(m.get_string(2)), int(real[1]) - plus, 0)
			return await _weaker(real) if dmg and title.contains("damage") else real
		if dmg:
			_feat_start(0)
	var r := _roll_text(expr)
	if not (dmg and title.contains("damage")):
		return r
	var fell := RegEx.create_from_string("\\(([\\d, ]+)\\)").search(str(r[0]))
	if m != null and fell != null:
		_dmg_was(title.get_slice(" damage", 0), int(m.get_string(2)), Array(fell.get_string(1).split(", ")).map(func(x): return int(x)), int(r[1]))
	return await _weaker(r)

# Rolls "2d6+3" → ["2d6 (4, 1) + 3 = 8", 8].
func _roll_text(expr: String) -> Array:
	var m := RegEx.create_from_string("(\\d+)d(\\d+)\\s*([+-]\\s*\\d+)?").search(expr)
	if m == null:
		return [expr, expr.to_int()]
	var n := int(m.get_string(1))
	var die := int(m.get_string(2))
	var bonus := int(m.get_string(3).replace(" ", "")) if m.get_string(3) != "" else 0
	var rolls := []
	var sum := bonus
	for k in n:
		var r := randi_range(1, die)
		rolls.append(str(r))
		sum += r
		_hand.add(die, r)
	_dice_rolled(sum)
	var txt := "%dd%d (%s)" % [n, die, ", ".join(rolls)]
	if bonus != 0:
		txt += " %s %d" % ["+" if bonus > 0 else "−", absi(bonus)]
	return ["%s = %d" % [txt, sum], sum]

# Skills (the user's pick, C): passives on top, proficient skills large, the rest in two
# columns. Every number is a d20 button that rolls the check; the name shows the breakdown.
func _page_skills(page: VBoxContainer) -> void:
	page.add_child(_passive_chips())
	page.add_child(HelpOut.new().setup(self))  # Help someone, or who helps me (at a table, no fight)
	var pro := []
	var rest := []
	for sk in s.skills:
		if U.num(sk.prof) >= 1:
			var lc := K.expand(K.VB(0, [K.L(sk.name, t.fb, 16, t.text), K.L("%s · %s" % [Rules.SHORT[sk.ability], "expertise" if U.num(sk.prof) >= 2 else "proficient"], t.fb, 12, t.text2)]))
			K.on_tap(lc, _skill_card.bind(sk))
			pro.append(K.HB(8, [lc, _skill_btn(sk)]))
		else:
			var nm := K.expand(K.L(sk.name, t.fb, 13, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"clip": true}))
			K.on_tap(nm, _skill_card.bind(sk))
			rest.append(K.HB(4, [nm, _skill_btn(sk, 13)]))
	if pro.size():
		page.add_child(_card("Proficient", pro))
	page.add_child(K.P(t.card, K.VB(8, [K.L("Everything else" if pro.size() else "Skills", t.fh, 18, t.accent), _grid(2, rest)]), [14, 12, 14, 12]))
	var known := _training_rows()
	if known.size():
		page.add_child(_card("Training", known))

# What else they're trained in, and the languages: in words; a tool opens its card (_tool_card).
func _training_rows() -> Array:
	var out := []
	for k in [["tools", "Tools · %s to the check" % U.signed(s.profBonus)], ["languages", "Languages"], ["armor", "Armor"], ["weapons", "Weapons"]]:
		var names: Array = s.proficiencies[k[0]].map(func(n): return n + (" (expertise, %s)" % U.signed(2 * int(s.profBonus)) if k[0] == "tools" and n in s.toolExpertise else ""))
		if names.size() and k[0] == "tools":  # each one to tap: a check with it
			var chips := []
			for i in names.size():
				chips.append(_toggle(str(names[i]), false, t.accent, _tool_card.bind(str(s.proficiencies.tools[i]))))
				chips[-1].name = "Tool%d" % i
			out.append(K.VB(5, [K.L(k[1], t.fb, 12, t.text2), _chip_flow(chips)]))
		elif names.size():
			out.append(K.VB(1, [K.L(k[1], t.fb, 12, t.text2), K.L(", ".join(names), t.fb, 15, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})]))
	return out

func _grid(cols: int, kids: Array) -> GridContainer:
	var g := GridContainer.new()
	g.columns = cols
	g.add_theme_constant_override("h_separation", int(10 * K.S))
	g.add_theme_constant_override("v_separation", int(8 * K.S))
	for k in kids:
		k.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		g.add_child(k)
	return g

func _passive_chips() -> Control:
	var hb := K.HB(8)
	for p in s.passives:
		var nm := str(p.get("name", p.id)).replace("Passive ", "")
		var c := K.P(t.chip, K.VB(0, [K.L(str(p.total), t.fn, 20, t.text, HORIZONTAL_ALIGNMENT_CENTER),
			K.L("passive " + nm.to_lower(), t.fb, 11, t.text2, HORIZONTAL_ALIGNMENT_CENTER)]), [6, 6, 6, 6])
		K.on_tap(c, _breakdown.bind(str(p.get("name", p.id)), str(p.total), p.parts))
		hb.add_child(K.expand(c))
	return hb

# Features (the user's pick, B): limited uses pinned on top with their circles, then a card
# per species, class (all levels together) and background, each feature with a few lines.
func _page_features(page: VBoxContainer) -> void:
	var used := []
	for f in U.ag(ch, "features"):
		var u := _feat_uses(f)
		if u:
			var col := K.VB(0, [K.L(str(f.name), t.fb, 16, t.text), K.L(str(f.get("source", "")), t.fb, 12, t.text2)])
			if f.get("fill") is Dictionary:
				col.add_child(FillCard.source_line(t, str(f.fill.get("site", "")), f.fill.get("read", true) != false))
			used.append(K.HB(8, [K.expand(col), K.center_v(u)]))
	if used.size():
		page.add_child(_card("Limited uses", used))
	for g in _feat_groups():
		var rows := []
		for f in g[1]:
			var counted := _feat_uses(f)
			if counted:
				counted.free()  # (it's in the card on top already)
				continue
			var d := plain(f.get("description")).replace("\n", " ")
			var v := K.VB(2, [K.L(str(f.name), t.fb, 15, t.text)])
			if d != "":
				v.add_child(K.L(d.left(150) + ("…" if d.length() > 150 else ""), t.fb, 12, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
			if f.get("fill") is Dictionary:
				# The wizard's fill-in: what the app runs, and where it came from (ui/fill_card.gd).
				var fv := FillIn.view_of(ch, "feature", f)
				v.add_child(FillCard.uses(t, fv.chips, fv.site, fv.read))
			elif d == "":
				v.add_child(K.L("No text yet: from a book, kept by its name.", t.fb, 12, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
				v.add_child(K.HB(0, [_fill_pill("feat" if str(f.get("kind", "")) == "feat" else "feature", str(f.name), str(f.get("source", ""))), K.expand(Control.new())]))
			K.on_tap(v, _text_sheet.bind(str(f.name), plain(f.get("description"))))
			var trade := _slots_chip(str(f.name))  # Font of Magic, Wild Resurgence: their counters go by other names
			if trade != null:
				trade.mouse_filter = Control.MOUSE_FILTER_STOP  # (not the row's tap too)
				v.add_child(K.HB(0, [trade]))
			rows.append(v)
		if rows.size():
			page.add_child(_card(g[0], rows))
	if U.ag(ch, "features").is_empty():
		page.add_child(_card("Features", [K.L("No features.", t.fb, 14, t.text2)]))

# [[title, [features]]] in the character's order; a class's levels ("Wizard 2") share one card.
func _feat_groups() -> Array:
	var order := []
	var by := {}
	for f in U.ag(ch, "features"):
		if str(f.get("kind", "")) == "class" and str(f.get("name", "")) == "Hit Points":
			continue  # D&D Beyond's filler; hit points and hit dice are on the Sheet tab
		var src := str(f.get("source", "Other"))
		var key := src.split(" ")[0] if str(f.get("kind", "")) == "class" else src
		if not by.has(key):
			order.append(key)
		by.get_or_add(key, []).append(f)
	var out := []
	for k in order:
		out.append([k, by[k]])
	return out

# The uses of a feature that has a tracker (Arcane Recovery): tappable circles and "0/1 long".
# Circles in the feature's colour, as on the Sheet tab (#22, pick B; they were gold diamonds, the
# spells' shape).
func _feat_uses(f: Dictionary) -> Control:
	for tr in Play.trackers(ch):
		if tr.kind == "resource" and LayHands.is_name(str(tr.name)) and LayHands.is_name(str(f.name)):
			return K.HB(8, [K.center_v(K.L("%d of %d · %s" % [tr.max - tr.used, tr.max, tr.reset], t.fn, 13, t.text2)), K.center_v(_hands_chip())])
		if tr.kind == "resource" and tr.name == str(f.name):
			if tr.max >= 1000:  # a 2014 barbarian 20's Rage: 9,999 circles went far off the side
				return K.HB(6, [K.center_v(K.L("Unlimited", t.fn, 12, t.text2))])
			var p := K.pips(tr.max, tr.max - tr.used, t.success, t.success, 6.0, "circle")
			p.gui_input.connect(_pip_input.bind(p, tr, 6.0))
			var uses := K.HB(6, [K.center_v(p), K.center_v(K.L("%d/%d %s" % [tr.max - tr.used, tr.max, tr.reset], t.fn, 12, t.text2))])
			if Channel.opens(ch, str(tr.key)) != "":
				uses.add_child(K.center_v(_hands_chip("channel", "ChannelUse", "Use ›", Channel.opens(ch, str(tr.key)))))
			var trade := _slots_chip(str(tr.name), str(tr.key))
			if trade != null:
				uses.add_child(K.center_v(trade))
			return uses
	return null

# ---------- Gear (the user's pick, D): a compact table grouped by where things are ----------
# Equipped, Carried, then one group per container; a tap on a heading folds it. The box at
# the start of a row equips or unequips in one tap; a tap on the rest opens the item.
# Coins and Add are buttons on top that open pop-ups (the user's idea).

func _gear_groups() -> Array:
	var items := U.ag(ch, "items")
	var ids := {}
	for it in items:
		ids[str(it.get("id"))] = true
	var eq := []
	var carried := []
	var boxes := []
	for it in items:
		if U.truthy(it.get("equipped")):
			eq.append(it)
		elif it.get("containerId") == null or not ids.has(str(it.containerId)):
			carried.append(it)
		if U.truthy(it.get("isContainer")):
			boxes.append(it)
	var out := [{"key": "eq", "title": "Equipped", "items": eq}, {"key": "carried", "title": "Carried", "items": carried}]
	for b in boxes:
		var inside := items.filter(func(i): return not U.truthy(i.get("equipped")) and str(i.get("containerId")) == str(b.id))
		out.append({"key": "box:" + str(b.id), "title": str(b.name), "items": inside, "box": b})
	return out

func _page_gear(page: VBoxContainer) -> void:
	var top := K.HB(8, [_coins_chip()])
	var needs := U.ag(ch, "items").filter(func(i): return U.truthy(i.get("requiresAttunement")) or U.truthy(i.get("attuned")))
	if needs.size():
		var n := Play.attuned_count(ch)
		top.add_child(K.P(t.chip, K.L("Worn counts as attuned", t.fb, 12, t.text2), [10, 6, 10, 6]) if Play.worn_rule(ch) else K.P(t.chip, K.HB(6, [K.center_v(K.L("Attuned", t.fb, 12, t.text2)),
			K.center_v(K.pips(Play.attune_max(ch), n, t.accent, Color(t.accent, 0.7), 5.0, "diamond")),
			K.center_v(K.L("%d/%d" % [n, Play.attune_max(ch)], t.fn, 12, t.text2))]), [10, 6, 10, 6]))
	top.add_child(K.expand(K.gap(0)))
	var add := K.P(t.roll_btn, K.HB(5, [K.center_v(K.icon("plus", t.accent, 12)), K.L("Add", t.fb, 14, t.accent)]), [12, 6, 14, 6])
	K.on_tap(add, _add_pop)
	top.add_child(add)
	page.add_child(top)

	var v := K.VB(0)
	# List, Grid (the user's idea, 2026-12-13: mockups/shots/app/gear-idea-grid-user.jpg) or Simple
	# (the plain rows from before the pictures; the user, 2026-12-13: "yes let's add in Simple"):
	# kept with the character's display choices. The switch has a line of its own, with the count:
	# three choices don't fit beside the columns' names on a phone.
	var view := str(U.dg(ch, "display").get("gearView", "list"))
	if not view in ["list", "grid", "simple"]:
		view = "list"
	var grid := view == "grid"
	var simple := view == "simple"
	var seg := K.HB(0)
	for vw in [["list", "List"], ["grid", "Grid"], ["simple", "Simple"]]:
		var on: bool = vw[0] == view
		var c := K.P({"fill": Color(t.accent, 0.18) if on else Color(0, 0, 0, 0), "radius": 10}, K.L(vw[1], t.fb, 12, t.accent if on else t.text2), [10, 3, 10, 3])
		c.name = "GearView_" + str(vw[0])
		K.on_tap(c, func():
			_set_display("gearView", vw[0])
			_changed())
		seg.add_child(c)
	var view_sw := K.P(t.chip, seg, [2, 2, 2, 2])
	var n_items := U.ag(ch, "items").size()
	v.add_child(K.HB(8, [K.expand(K.center_v(K.L("%d item%s" % [n_items, "" if n_items == 1 else "s"], t.fb, 11, t.text2))), view_sw]))
	if simple:
		v.add_child(K.gap(6))
		v.add_child(K.HB(8, [K.gap(0, 30), K.expand(K.L("ITEM", t.fb, 11, t.text2)), _gear_col(K.L("QTY", t.fb, 11, t.text2, HORIZONTAL_ALIGNMENT_RIGHT), 34),
			_gear_col(K.L("LB", t.fb, 11, t.text2, HORIZONTAL_ALIGNMENT_RIGHT), 38)]))
	elif not grid:
		v.add_child(K.gap(6))
		v.add_child(K.HB(8, [K.gap(0, 42), K.expand(K.L("ITEM", t.fb, 11, t.text2)), _gear_col(K.L("QTY", t.fb, 11, t.text2, HORIZONTAL_ALIGNMENT_RIGHT), 30),
			_gear_col(K.L("LB", t.fb, 11, t.text2, HORIZONTAL_ALIGNMENT_RIGHT), 34), K.gap(0, 30)]))
	v.add_child(K.gap(6))
	var folded: Dictionary = U.dg(ch, "display").get("gearFolded", {})
	for g in _gear_groups():
		var box = g.get("box")
		if g.key == "carried" and g.items.is_empty():
			continue
		var w := 0.0
		for it in g.items:
			w += Rules.counted_weight(ch, it)
		var right := _lb(w)
		if box is Dictionary and U.num(box.get("contentsWeight", 1.0)) == 0.0:
			right = "weightless"
		var shut: bool = folded.get(g.key, false)
		# Containers reset a child's rotation, so the arrow is drawn pointing right or down.
		var arrow := K.drawn(Vector2(10, 10), func(c: Control):
			var z := c.size
			var pts := PackedVector2Array([Vector2(z.x * 0.35, z.y * 0.2), Vector2(z.x * 0.7, z.y * 0.5), Vector2(z.x * 0.35, z.y * 0.8)]) if shut \
				else PackedVector2Array([Vector2(z.x * 0.2, z.y * 0.35), Vector2(z.x * 0.5, z.y * 0.7), Vector2(z.x * 0.8, z.y * 0.35)])
			c.draw_polyline(pts, t.accent, 1.6 * K.S, true))
		var head := K.HB(8, [K.center_v(arrow), K.expand(K.L(g.title, t.fh, 15, t.accent, HORIZONTAL_ALIGNMENT_LEFT, {"clip": true})),
			K.center_v(K.L(("%d · " % g.items.size() if shut else "") + right, t.fn, 13, t.accent))])
		var hp := K.P({"fill": Color(t.accent, 0.08), "radius": 6}, head, [8, 6, 8, 6])
		K.on_tap(hp, _fold_gear.bind(g.key))
		v.add_child(hp)
		if not shut:
			if g.items.is_empty():
				v.add_child(K.P({"fill": Color(0, 0, 0, 0)}, K.L("Empty" if box is Dictionary else "Nothing yet. Tap a box below to equip.", t.fb, 13, t.text2), [38, 8, 6, 8]))
			if grid and not g.items.is_empty():
				var gc := GridContainer.new()
				gc.columns = 2 if size.x < 900 * K.S else 3
				gc.add_theme_constant_override("h_separation", int(8 * K.S))
				gc.add_theme_constant_override("v_separation", int(8 * K.S))
				var wide := size.x if size.x > 0 else get_viewport_rect().size.x
				for it in g.items:
					gc.add_child(_gear_card(it, g.key == "equipped", (wide - 40 * K.S) / gc.columns))
				v.add_child(K.P({"fill": Color(0, 0, 0, 0)}, gc, [0, 6, 0, 2]))
			else:
				for it in g.items:
					v.add_child(_gear_plain_row(it) if simple else _gear_row(it))
					v.add_child(K.line(Color(t.text2, 0.12)))
		v.add_child(K.gap(6))
	if U.ag(ch, "items").is_empty():
		v.add_child(K.L("No items yet. Tap Add to put in what you carry.", t.fb, 14, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
		v.add_child(K.gap(8))
	v.add_child(_weight_footer())
	page.add_child(K.P(t.card, v, [10, 12, 10, 12]))

func _gear_col(c: Control, w: float) -> Control:
	c.custom_minimum_size.x = w * K.S
	return c

func _lb(x: float) -> String:
	return "–" if x <= 0.0 else U.ns(round(x * 100.0) / 100.0)

# The equip box: one tap. Its touch area is the row's height and 30 dp wide.
func _equip_hit(id: String, on: bool) -> Control:
	var st := {"fill": Color(t.accent, 0.2) if on else Color(0, 0, 0, 0), "radius": 7, "border": t.accent if on else Color(t.text2, 0.6), "bw": 1.3}
	var box := K.P(st, K.icon("check", t.accent if on else Color(0, 0, 0, 0), 11), [3, 3, 3, 3])
	var hit := CenterContainer.new()
	hit.name = "EquipBox"
	hit.custom_minimum_size = Vector2(30, 0) * K.S
	hit.add_child(box)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	K.on_tap(hit, _toggle_equip.bind(id))
	hit.mouse_filter = Control.MOUSE_FILTER_STOP
	return hit

# A row in the Simple view: the equip box first, the name with its attunement and charges, then
# quantity and weight. No picture, no line, no tags (the Gear tab before 0666ede).
func _gear_plain_row(it: Dictionary) -> Control:
	var id := str(it.get("id"))
	var nl := K.L(str(it.get("name", "?")), t.fb, 14, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"clip": true})
	nl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var name_bits: Array = [nl]
	if U.truthy(it.get("attuned")):
		name_bits.append(K.center_v(K.pips(1, 1, t.accent, t.accent, 3.5, "diamond")))
	elif U.truthy(it.get("requiresAttunement")):
		name_bits.append(K.center_v(K.pips(1, 0, t.accent, Color(t.accent, 0.6), 3.5, "diamond")))
	var c = it.get("charges")
	if c is Dictionary and U.num(c.get("max")) > 0:
		name_bits.append(K.center_v(K.L("%d/%d" % [int(U.num(c.max)) - int(U.num(c.get("used"))), int(U.num(c.max))], t.fn, 11, t.accent)))
	var q := int(U.num(it.get("quantity")))
	var row := K.HB(8, [_equip_hit(id, U.truthy(it.get("equipped"))), K.expand(K.HB(5, name_bits)),
		_gear_col(K.L(str(q), t.fn, 14, t.text if q > 0 else t.danger, HORIZONTAL_ALIGNMENT_RIGHT), 34),
		_gear_col(K.L(_lb(U.num(it.get("weight")) * q), t.fn, 14, t.text2, HORIZONTAL_ALIGNMENT_RIGHT), 38)])
	var rp := K.P({"fill": Color(0, 0, 0, 0)}, row, [0, 7, 6, 7])
	rp.set_meta("plain_row", true)
	K.on_tap(rp, _item_pop.bind(id))
	var nmk := str(it.get("name", "?"))
	return _hl(rp, ["item:" + nmk, "equipped:" + nmk, "attuned:" + nmk])

func _gear_row(it: Dictionary) -> Control:
	var id := str(it.get("id"))
	var hit := _equip_hit(id, U.truthy(it.get("equipped")))
	var name_bits := [K.L(str(it.get("name", "?")), t.fb, 14, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"clip": true})]
	name_bits[0].size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_bits[0].size_flags_stretch_ratio = 1.0
	if U.truthy(it.get("attuned")):
		name_bits.append(K.center_v(K.pips(1, 1, t.accent, t.accent, 3.5, "diamond")))
	elif U.truthy(it.get("requiresAttunement")):
		name_bits.append(K.center_v(K.pips(1, 0, t.accent, Color(t.accent, 0.6), 3.5, "diamond")))
	var nm := K.HB(5, name_bits)  # (its charges are in the line under it: core/item_look.gd)
	var q := int(U.num(it.get("quantity")))
	# Its picture, what it is, and what it does in play (core/item_look.gd; the user's idea,
	# 2026-12-13: mockups/shots/app/gear-idea-list-user.jpg).
	var mid := K.VB(1, [nm])
	var ln := ItemLook.line(it)
	if ln != "":
		mid.add_child(K.L(ln, t.fb, 12, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"clip": true}))
	var tags := ItemLook.tags(it, _rules(), 2)
	# A tag no wider than the row leaves it, so a 360-wide phone's card stays on the screen: a long
	# one ("Bonus action: Bring out the blade") ends in "…". The row's own room once it's laid out
	# (its width less the picture, quantity, weight, equip box, gaps and the chip's margins: 182 dp);
	# a first guess from the sheet's width before that, on the small side.
	var fits := []
	if tags.size():
		var tf := K.flow(4, 3)
		var guess := size.x - (182 + 60) * K.S
		for tg in tags:
			var tl := K.L(str(tg), t.fb, 11, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"clip": true})
			var tw: float = t.fb.get_string_size(str(tg), HORIZONTAL_ALIGNMENT_LEFT, -1, int(11 * K.S)).x + 2 * K.S
			tl.custom_minimum_size.x = minf(tw, guess) if guess > 40 * K.S else 0.0
			fits.append([tl, tw])
			var chip := K.P({"fill": Color(t.accent, 0.1), "radius": 6, "border": Color(t.accent, 0.3), "bw": 1.0}, tl, [6, 1, 6, 2])
			chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
			tf.add_child(chip)
		tf.mouse_filter = Control.MOUSE_FILTER_IGNORE
		mid.add_child(tf)
	var row := K.HB(8, [K.center_v(_item_tile(it, 42)), K.expand(K.center_v(mid)), K.center_v(_gear_col(K.L(str(q), t.fn, 14, t.text if q > 0 else t.danger, HORIZONTAL_ALIGNMENT_RIGHT), 30)),
		K.center_v(_gear_col(K.L(_lb(U.num(it.get("weight")) * q), t.fn, 14, t.text2, HORIZONTAL_ALIGNMENT_RIGHT), 34)), hit])
	var rp := K.P({"fill": Color(0, 0, 0, 0)}, row, [0, 6, 2, 6])
	if fits.size():
		# The row's room from the sheet's own width, not the row's: a row is never narrower than
		# its tags, so the sheet made narrower (the table's panel dragged smaller) left them as wide
		# and its quantity, weight and equip box off the edge (Antigravity's review, 2026-12-13).
		var fit := func():
			if not rp.is_inside_tree():
				return
			var side := rp.global_position.x - global_position.x  # the sheet's margin, each side
			var room := maxf(0.0, minf(rp.size.x, size.x - 2.0 * side) - 182 * K.S)
			for f in fits:
				var w := minf(float(f[1]), room)
				if absf(f[0].custom_minimum_size.x - w) > 1.0:
					f[0].custom_minimum_size.x = w
		rp.resized.connect(fit)
		resized.connect(fit)
		rp.tree_exiting.connect(func():
			if resized.is_connected(fit):
				resized.disconnect(fit))
	K.on_tap(rp, _item_pop.bind(id))
	var nmk := str(it.get("name", "?"))
	return _hl(rp, ["item:" + nmk, "equipped:" + nmk, "attuned:" + nmk])

# A card in the Grid view (the user's idea: mockups/shots/app/gear-idea-grid-user.jpg): its picture
# with Equipped ✓ (a tap equips or unequips) and its attunement, then its name, line, quantity,
# weight and first tag. A tap on the card opens it.
var tg_fit: Array = []  # _gear_card: its tag's label and words' width, for the card's resized

func _gear_card(it: Dictionary, _in_equipped: bool, card_w := 0.0) -> Control:
	var id := str(it.get("id"))
	var on := U.truthy(it.get("equipped"))
	var pic := Control.new()
	pic.custom_minimum_size = Vector2(0, 86) * K.S
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tex := ItemLook.texture(it)
	if tex != null:
		var tr := TextureRect.new()
		tr.texture = tex
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		K.full(tr)
		tr.offset_top = 4 * K.S
		tr.offset_bottom = -4 * K.S
		pic.add_child(tr)
	else:
		var letter := K.L(str(it.get("name", "?")).left(1).to_upper(), t.fh, 34, t.text2, HORIZONTAL_ALIGNMENT_CENTER)
		K.full(letter)
		letter.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		pic.add_child(letter)
	# Equipped ✓ (or Carried), bottom left: a tap equips or unequips.
	var bl := K.HB(3, [K.L("Equipped" if on else "Carried", t.fb, 11, Color(t.bg.fill2) if on else t.text)])
	if on:
		bl.add_child(K.center_v(K.icon("check", Color(t.bg.fill2), 9)))
	var badge := K.P({"fill": Color(t.accent, 0.85) if on else Color(t.bg.fill2, 0.9), "radius": 6, "border": Color(t.accent, 0.6), "bw": 1.0}, bl, [6, 1, 6, 2])
	badge.name = "EquipBadge"
	badge.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	badge.grow_vertical = Control.GROW_DIRECTION_BEGIN
	badge.position += Vector2(6, -6) * K.S
	K.on_tap(badge, _toggle_equip.bind(id))
	badge.mouse_filter = Control.MOUSE_FILTER_STOP
	pic.add_child(badge)
	if U.truthy(it.get("attuned")) or U.truthy(it.get("requiresAttunement")):
		var d := K.pips(1, 1 if U.truthy(it.get("attuned")) else 0, t.accent, Color(t.accent, 0.6), 4.0, "diamond")
		d.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
		d.position += Vector2(-12, 8) * K.S
		pic.add_child(d)
	var q := int(U.num(it.get("quantity")))
	var words := K.VB(1, [K.L(str(it.get("name", "?")), t.fb, 14, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"clip": true})])
	var ln := ItemLook.line(it)
	if ln != "":
		words.add_child(K.L(ln, t.fb, 11, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"clip": true}))
	words.add_child(K.L("Qty %d · %s lb" % [q, _lb(U.num(it.get("weight")) * q)], t.fn, 11, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"clip": true}))
	var tags := ItemLook.tags(it, _rules(), 1)
	if tags.size():
		# No wider than the card (a phone's two columns): a long tag ends in "…" (Antigravity's read).
		var tl := K.L(str(tags[0]), t.fb, 11, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"clip": true})
		var tw: float = t.fb.get_string_size(str(tags[0]), HORIZONTAL_ALIGNMENT_LEFT, -1, int(11 * K.S)).x + 2 * K.S
		var room := card_w - 44 * K.S  # a first guess; the card's real width below
		tl.custom_minimum_size.x = minf(tw, room) if size.x > 0 and room > 40 * K.S else 0.0
		tg_fit = [tl, tw]
		var tg := K.P({"fill": Color(t.accent, 0.1), "radius": 6, "border": Color(t.accent, 0.3), "bw": 1.0}, tl, [6, 1, 6, 2])
		words.add_child(K.HB(0, [tg, K.expand(K.gap(0))]))
	var top := K.P({"fill": Color(t.text2, 0.08), "radius": 10}, pic, [0, 0, 0, 0])
	var card := K.P({"fill": Color(t.bg.fill, 0.6), "radius": 12, "border": Color(t.accent, 0.5) if on else Color(t.text2, 0.25), "bw": 1.2}, K.VB(6, [top, K.P({"fill": Color(0, 0, 0, 0)}, words, [8, 0, 8, 6])]), [4, 4, 4, 4])
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if tg_fit.size():
		# Its tag as wide as its words, but never wider than the card (card, words and chip margins,
		# 40 dp): a phone's two columns stay on the screen (Antigravity's read).
		var fit: Array = tg_fit
		card.resized.connect(func():
			var w := minf(float(fit[1]), maxf(0.0, card.size.x - 40 * K.S))
			if absf(fit[0].custom_minimum_size.x - w) > 1.0:
				fit[0].custom_minimum_size.x = w)
		tg_fit = []
	K.on_tap(card, _item_pop.bind(id))
	var nmk := str(it.get("name", "?"))
	return _hl(card, ["item:" + nmk, "equipped:" + nmk, "attuned:" + nmk])

# An item's picture in a rounded tile (art/items), or its first letter when it has none.
func _item_tile(it: Dictionary, sz: float) -> Control:
	var inner: Control
	var tex := ItemLook.texture(it)
	if tex != null:
		var tr := TextureRect.new()
		tr.texture = tex
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		inner = tr
	else:
		inner = K.L(str(it.get("name", "?")).left(1).to_upper(), t.fh, sz * 0.45, t.text2, HORIZONTAL_ALIGNMENT_CENTER)
	# Inside the panel's margin, so the picture stays off its border and rounded corners.
	var tile := K.P({"fill": Color(t.text2, 0.1), "radius": 8, "border": Color(t.text2, 0.25), "bw": 1.0}, inner, [2, 2, 2, 2])
	tile.custom_minimum_size = Vector2(sz, sz) * K.S
	tile.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return tile

func _toggle_equip(id: String) -> void:
	var it = Play.item(ch, id)
	if it is Dictionary:
		var on: bool = not U.truthy(it.get("equipped"))
		if Don.kind(it) != "" and _don_asks():
			_don(id, on)
		else:
			_equip(id, on)

func _equip(id: String, on: bool) -> Array:
	var it: Dictionary = Play.item(ch, id)
	if _stuck(id, on):
		return []
	var off: Array = Play.set_equipped(ch, id, on)
	if str(Don.later(ch).get("id", "")) == id:
		if not on:
			Don.put_away(ch, Don.later(ch))
		Don.clear(ch)
	_changed()
	if off.size():
		_toast(str(it.get("name", "")), "Took off %s: one at a time." % " and ".join(off), "")
	return off

# Cursed armor in the way: said, and nothing changes.
func _stuck(id: String, on: bool) -> bool:
	var no := Play.stuck(ch, id, on)
	if no != "":
		_toast(no, "It's cursed: it can't come off until Remove Curse or the like (Curse lifted, on its card).", "", 6.0)
	return no != ""

# ---------- armor and shields in a fight (core/don.gd; the user's pick A, 2026-12-25) ----------

# In a fight that's under way, this player's: putting armor or a shield on, or off, takes time.
func _don_asks() -> bool:
	return not Don.fight(_table()).is_empty()

func _don(id: String, on: bool) -> void:
	if _stuck(id, on):
		return
	var it: Dictionary = Play.item(ch, id)
	var net = _table()
	var name := str(it.get("name", ""))
	var shield: bool = Don.kind(it) == "shield"
	var why: String = net.act_block("action") if shield else ""
	var waits: bool = str(Don.later(ch).get("id", "")) == id and not Don.due(ch, str(Don.fight(net).get("id", "")), str(Don.later(ch).get("at", ""))).is_empty()
	var ac := Don.ac_with(ch, id, on)
	var held: Dictionary = Don.held(ch, id) if shield and on else {}
	var words: Array = [] if shield else Don.words(ch, it, on)
	if shield:
		words = [("Put the %s on?" if on else "Take the %s off?") % name, "It takes your action."]
		if not held.is_empty():
			words[1] = "The %s comes off first, and each takes an action: off now, on with your next turn's." % str(held.get("name", ""))
		if why == "Your action is used.":
			words[1] = "Your action is used this turn." if held.is_empty() else words[1] + " Yours is used this turn."
		elif why != "":
			words[1] += " " + why
		if on and Don.untrained(ch, id):
			words[1] += " You aren't trained with shields, so it adds nothing to your AC."
	var btns := []
	if shield and why == "":
		btns.append(["Use my action", "act"])
	if waits:
		btns.append(["Never mind", "never"])
	elif not shield:
		btns.append(["After the fight", "end"])
	elif why != "":
		btns.append(["Remind me next turn" if net.is_my_turn() else "Remind me on my turn", "turn"])
	btns.append(["Cancel", ""])
	btns.append(["It was %s already" % ("on" if on else "off"), "was"])
	var got = await _card_ask(func(done: Callable): return _don_card(str(words[0]), "AC %d → %d" % [int(s.armorClass.total), ac] if shield else "AC %d" % ac, str(words[1]), btns, done), "")
	if not is_inside_tree() or not (Play.item(ch, id) is Dictionary) or U.truthy(Play.item(ch, id).get("equipped")) == on:
		return  # (on, or off, by itself meanwhile: what waited, as the fight ended)
	if str(got) in ["act", "turn", "end"] and not _don_asks():
		_equip(id, on)  # the fight ended under the card: nothing to wait for
		return
	match str(got):
		"act":
			if not _blocked("action"):
				don_go(id, on)
		"was":
			_equip(id, on)
			if net.in_fight():
				net.log_put({"k": "fight", "text": "%s's %s was %s already: AC %d." % [net.char_name(ch), name, "on" if on else "off", int(s.armorClass.total)], "at": Time.get_unix_time_from_system()})
		"turn", "end":
			_don_wait(id, on, str(got))
		"never":
			Don.clear(ch)
			_changed()
			net.turn_changed.emit()

func _don_wait(id: String, on: bool, at: String) -> void:
	var net = _table()
	Don.set_later(ch, id, on, str(Don.fight(net).get("id", "")), at, net._turn_key() if net.is_my_turn() else "")
	_changed()
	_toast(str(Play.item(ch, id).get("name", "")), "Your next turn asks." if at == "turn" else "It goes %s when the fight is over." % ("on" if on else "off"), "")
	net.turn_changed.emit()

# This turn's part of it: the shield on or off, or the one that's in its way off first and this one next turn.
func don_go(id: String, on: bool) -> void:
	var held: Dictionary = Don.held(ch, id) if on else {}
	if held.is_empty():
		don_now(id, on)
	else:
		don_now(str(held.id), false, true)
		_don_wait(id, on, "turn")

# A shield, with your action (from the card, or the line on your next turn: ui/turn_due.gd). swap: another one follows it.
func don_now(id: String, on: bool, swap := false) -> void:
	var net = _table()
	var name := str(Play.item(ch, id).get("name", ""))
	_equip(id, on)
	var what := ("Put on: " if on else "Took off: ") + name
	var line: String = net.new_id()
	net.log_put({"id": line, "k": "fight", "text": "%s %s the %s (action): AC %d." % [net.char_name(ch), "puts on" if on else "takes off", name, int(s.armorClass.total)], "at": Time.get_unix_time_from_system()})
	net.turn_use("action", what)
	net.undo_keep({"what": what, "turn": "action", "don": {"id": id, "on": on, "swap": swap}, "log": line})  # "Not used after all"

func _don_card(title: String, right: String, says: String, btns: Array, done: Callable) -> Control:
	var row := K.flow(8)
	for i in btns.size():
		var b := AfterUi._pill(t, btns[i][0], t.accent if i == 0 else t.text, i == 0, func(): done.call(btns[i][1]))
		b.name = "Don_" + (str(btns[i][1]) if btns[i][1] != "" else "cancel")
		row.add_child(b)
	var v := K.VB(10, [K.HB(10, [K.expand(K.L(title, t.fh, 20, t.accent, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})), K.center_v(K.L(right, t.fb, 14, t.text2))]),
		K.L(says, t.fb, 15, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}), row])
	v.name = "DonCard"
	return v

func _fold_gear(key: String) -> void:
	var f: Dictionary = U.dg(ch, "display").get("gearFolded", {}).duplicate()
	if f.get(key, false):
		f.erase(key)
	else:
		f[key] = true
	_set_display("gearFolded", f)
	_changed()

func _weight_footer() -> Control:
	var w: Dictionary = s.weight
	var cap := float(w.capacity)
	var carried := float(w.carried)
	var bad: bool = w.status in ["over", "heavy"]
	var warn: bool = w.status == "encumbered"
	var col: Color = t.danger if bad else (Color("#d9a441") if warn else t.accent)
	var frac := clampf(carried / maxf(1.0, cap), 0.0, 1.0)
	var bar := K.drawn(Vector2(0, 8), func(cc: Control):
		var a := StyleBoxFlat.new()
		a.bg_color = Color(t.text2, 0.18)
		a.set_corner_radius_all(int(4 * K.S))
		cc.draw_style_box(a, Rect2(Vector2.ZERO, cc.size))
		var b := StyleBoxFlat.new()
		b.bg_color = col
		b.set_corner_radius_all(int(4 * K.S))
		cc.draw_style_box(b, Rect2(Vector2.ZERO, Vector2(maxf(cc.size.x * frac, 8 * K.S), cc.size.y)))
		if w.rule == "variant":
			for at in [w.encumberedAt, w.heavyAt]:
				var x: float = cc.size.x * float(at) / maxf(1.0, cap)
				cc.draw_line(Vector2(x, -2 * K.S), Vector2(x, cc.size.y + 2 * K.S), Color(t.text, 0.5), 1.0 * K.S))
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var strength: int = s.abilities.str.score
	var msg := ""
	match str(w.status):
		"over": msg = "Over capacity: speed 5 ft%s. You can only push, drag or lift up to %s lb." % [", disadvantage on Strength, Dexterity and Constitution rolls" if w.rule == "variant" else "", U.ns(w.pushDragLift)]
		"heavy": msg = "Heavily encumbered (over %s lb): speed −20 ft, disadvantage on Strength, Dexterity and Constitution rolls." % U.ns(w.heavyAt)
		"encumbered": msg = "Encumbered (over %s lb): speed −10 ft." % U.ns(w.encumberedAt)
		_:
			if w.rule == "none":
				msg = "Encumbrance is off for this character (D&D Beyond setting)." if Edition.weigh == "" else "Weight isn't counted at this table."
			else:
				msg = "Not encumbered · Strength %d carries up to %s lb" % [strength, U.ns(cap)]
				if w.rule == "variant":
					msg += " (slowed past %s)" % U.ns(w.encumberedAt)
	if w.countCoins and float(w.coins) > 0.0:
		msg += " · coins %s lb" % U.ns(w.coins)
	var ok_icon := K.center_v(K.icon("check" if w.status == "ok" else "dot", t.success if w.status == "ok" else col, 12))
	return K.P({"fill": Color(0, 0, 0, 0)}, K.VB(6, [
		K.HB(8, [K.expand(K.L("Carrying", t.fb, 13, t.text2)), K.L("%s of %s lb" % [U.ns(carried), U.ns(cap)], t.fn, 15, col if (bad or warn) else t.text)]),
		bar, K.HB(6, [ok_icon, K.expand(K.L(msg, t.fb, 12, col if (bad or warn) else t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))])]), [6, 4, 6, 0])

# ---------- coins chip and pop-ups ----------

func _money_text(cp: int) -> String:
	if cp >= 100:
		return "%s gp" % U.ns(cp / 100)
	if cp >= 10:
		return "%d sp" % (cp / 10)
	return "%d cp" % cp

func _coins_chip() -> Control:
	var c := K.P(t.chip, K.HB(6, [_coin_dot(Color("#e0b74f")), K.L(_money_text(Play.coins_cp(ch)), t.fn, 14, t.text),
		K.center_v(K.icon("chevron", t.text2, 10))]), [10, 6, 10, 6])
	K.on_tap(c, _coins_pop)
	return _hl(c, AgentDesk.COIN_NAMES.values())

func _coin_dot(col: Color, r := 6.0) -> Control:
	return K.center_v(K.drawn(Vector2(r * 2, r * 2), func(c: Control):
		c.draw_circle(c.size / 2, r * K.S, col)
		c.draw_arc(c.size / 2, (r - 1.5) * K.S, 0, TAU, 24, Color(1, 1, 1, 0.35), 1.0 * K.S, true)))

var _pop_v: VBoxContainer       # the open gear pop-up's content
var _pop_build: Callable        # fills _pop_v again after a change
var _gear_dirty := false        # the page under the pop-up needs rebuilding when it closes

func _gear_pop(build: Callable) -> void:
	_pop_v = K.VB(10)
	_pop_build = build
	build.call(_pop_v)
	var dim := _sheet(_pop_v)
	dim.tree_exiting.connect(func():
		if _gear_dirty:
			_gear_dirty = false
			rebuild.call_deferred())

func _pop_redraw() -> void:
	if not is_instance_valid(_pop_v):
		return
	for c in _pop_v.get_children():
		_pop_v.remove_child(c)
		c.queue_free()
	_pop_build.call(_pop_v)

func _gear_save() -> void:
	_gear_dirty = true
	ItemPlay.prune(ch, _fight_id(), _fight_round())  # a switched-on item unattuned, packed or removed on its card: off now
	if storage != null:
		storage.save(ch)
	play_changed.emit()

func _close_pop() -> void:
	if is_instance_valid(_pop_v):
		var n: Node = _pop_v
		while n != null and not (n is ColorRect and n.is_in_group("cc_popup")):  # its dim, here or over the Map screen
			n = n.get_parent()
		if n != null:
			n.queue_free()

func _field(text: String, placeholder := "", w := 0.0, numeric := false) -> LineEdit:
	var le := LineEdit.new()
	le.text = text
	le.placeholder_text = placeholder
	var sb := StyleBoxFlat.new()
	sb.bg_color = t.field.fill
	sb.border_color = t.field.border
	sb.set_border_width_all(int(maxf(1, t.field.bw * K.S)))
	sb.set_corner_radius_all(int(t.field.radius * K.S))
	sb.set_content_margin_all(9 * K.S)
	for st in ["normal", "focus", "read_only"]:
		le.add_theme_stylebox_override(st, sb)
	le.add_theme_font_override("font", t.fn if numeric else t.fb)
	le.add_theme_font_size_override("font_size", int(16 * K.S))
	le.add_theme_color_override("font_color", t.text)
	le.add_theme_color_override("font_placeholder_color", Color(t.text2, 0.7))
	le.add_theme_color_override("caret_color", t.accent)
	if numeric:
		le.alignment = HORIZONTAL_ALIGNMENT_CENTER
		le.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_NUMBER
	if w > 0.0:
		le.custom_minimum_size.x = w * K.S
	else:
		le.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return le

func _step_btn(sym: String, fn: Callable) -> Control:
	var b := K.P(t.roll_btn, K.L(sym, t.fn, 18, t.accent, HORIZONTAL_ALIGNMENT_CENTER), [0, 4, 0, 4])
	b.custom_minimum_size = Vector2(40, 0) * K.S
	K.on_tap(b, fn)
	return b

func _small_btn(text: String, fn: Callable, col = null) -> Control:
	var b := K.P(t.roll_btn, K.L(text, t.fb, 15, t.accent if col == null else col, HORIZONTAL_ALIGNMENT_CENTER), [14, 8, 14, 8])
	K.on_tap(b, fn)
	return b

func _choice(text: String, on: bool, fn: Callable) -> Control:
	var st := {"fill": Color(t.accent, 0.18) if on else Color(0, 0, 0, 0), "radius": 12, "border": Color(t.accent, 0.6) if on else Color(t.text2, 0.4), "bw": 1.0}
	var c := K.P(st, K.L(text, t.fb, 13, t.accent if on else t.text2), [10, 6, 10, 6])
	K.on_tap(c, fn)
	return c

func _check(text: String, on: bool, fn: Callable) -> Control:
	var st := {"fill": Color(t.accent, 0.2) if on else Color(0, 0, 0, 0), "radius": 7, "border": t.accent if on else Color(t.text2, 0.6), "bw": 1.3}
	var row := K.HB(6, [K.center_v(K.P(st, K.icon("check", t.accent if on else Color(0, 0, 0, 0), 11), [3, 3, 3, 3])), K.center_v(K.L(text, t.fb, 13, t.text))])
	var hold := K.P({"fill": Color(0, 0, 0, 0)}, row, [0, 4, 4, 4])
	K.on_tap(hold, fn)
	return hold

func _title_row(title: String, right: String) -> Control:
	return K.HB(8, [K.expand(K.L(title, t.fh, 20, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"clip": true})), K.center_v(K.L(right, t.fn, 13, t.text2))])

# ----- Coins -----

const COIN_ROWS := [["pp", "Platinum", "#cfd6df"], ["gp", "Gold", "#e0b74f"], ["ep", "Electrum", "#b9c27a"], ["sp", "Silver", "#b8bec8"], ["cp", "Copper", "#c47a4a"]]
var _pay_kind := "gp"
var _pay_msg := ""

func _coins_pop() -> void:
	_pay_msg = ""
	_gear_pop(_coins_build)

func _coins_build(v: VBoxContainer) -> void:
	var cp := Play.coins_cp(ch)
	var worth := "worth %s gp" % U.ns(round(cp) / 100.0)
	var worth_lab := K.L(worth, t.fn, 13, t.text2)
	v.add_child(K.HB(8, [K.expand(K.L("Coins", t.fh, 20, t.text)), K.center_v(worth_lab)]))
	v.add_child(K.line(Color(t.accent, 0.35)))
	var cur := U.dg(ch, "currency")
	for row in COIN_ROWS:
		var k: String = row[0]
		var n := int(U.num(cur.get(k)))
		var le := _field(str(n), "0", 80, true)
		le.text_changed.connect(func(txt: String):
			Play.set_coin(ch, k, txt.to_int())
			worth_lab.text = "worth %s gp" % U.ns(round(Play.coins_cp(ch)) / 100.0)
			_gear_dirty = true)
		le.focus_exited.connect(_gear_save)
		le.text_submitted.connect(func(_x): _gear_save())
		v.add_child(K.HB(10, [_coin_dot(Color(row[2]), 9), K.expand(K.center_v(K.VB(0, [K.L(row[1], t.fb, 15, t.text), K.L(k, t.fb, 11, t.text2)]))),
			_step_btn("−", _coin_step.bind(k, -1)), le, _step_btn("+", _coin_step.bind(k, 1))]))
	v.add_child(K.line(Color(t.text2, 0.18)))
	v.add_child(K.L("Pay or receive", t.fb, 12, t.text2))
	var amt := _field("", "amount", 0, true)
	var kinds := K.HB(4)
	for row in COIN_ROWS:
		kinds.add_child(_choice(row[0], _pay_kind == row[0], func(): _pay_kind = row[0]; _pop_redraw()))
	v.add_child(K.HB(8, [amt, kinds]))
	var msg_lab := K.L(_pay_msg, t.fb, 13, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})
	msg_lab.visible = _pay_msg != ""
	# Two ways to pay (the user's call: players differ): only that coin, or let the app make change.
	v.add_child(K.HB(8, [_small_btn("Pay in " + _pay_kind, func(): _pay(amt.text.to_int(), "exact")), _small_btn("Pay with change", func(): _pay(amt.text.to_int(), "change")),
		_small_btn("Receive", func(): _pay(amt.text.to_int(), ""))]))
	v.add_child(msg_lab)
	if Edition.weigh != "":  # the table's house rule: this switch waits till you leave
		v.add_child(K.L("This table counts weight, coins too (50 to a pound)." if Edition.weigh == "on" else "Weight isn't counted at this table.", t.fb, 12, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
		return
	var on: bool = U.dg(ch, "state").get("coinWeight", U.dg(ch, "gearRules").get("coinWeight", false))
	v.add_child(_check("Coins have weight (50 to a pound): %s lb" % U.ns(round(Play.coins_count(ch) / 50.0 * 100.0) / 100.0), on, func():
		Play._state(ch)["coinWeight"] = not on
		_gear_save()
		_pop_redraw()))

func _coin_step(k: String, d: int) -> void:
	Play.set_coin(ch, k, int(U.num(U.dg(ch, "currency").get(k))) + d)
	_gear_save()
	_pop_redraw()

func _pay(n: int, mode: String) -> void:
	if n <= 0:
		_pay_msg = "Type an amount first."
	elif mode == "":
		Play.receive(ch, n, _pay_kind)
		load("res://ui/dice_moment.gd").loot(get_tree(), ch, {_pay_kind: n})  # (treasure earns dice: core/dice_feats.gd)
		_pay_msg = "Received %d %s." % [n, _pay_kind]
	elif Play.pay(ch, n, _pay_kind, mode):
		_pay_msg = "Paid %d %s%s." % [n, _pay_kind, " with change" if mode == "change" else ""]
	else:
		_pay_msg = ("Not enough %s. Try Pay with change." % _pay_kind) if mode == "exact" and Play.coins_cp(ch) >= n * int(Play.COIN_CP[_pay_kind]) else "Not enough money for %d %s." % [n, _pay_kind]
	_gear_save()
	_pop_redraw()

# ----- Add an item -----

var _add := {}  # the form: name, quantity, weight, where, magic, attune, charges, notes, pick

func _add_pop() -> void:
	_add = {"name": "", "quantity": 1, "weight": "", "where": "carried", "magic": false, "attune": false, "charges": "", "notes": "", "pick": {}}
	_gear_pop(_add_build)

func _where_choices(current: String, skip_id: String, fn: Callable) -> Control:
	var flow := K.flow()
	var opts := [["eq", "Equipped"], ["carried", "Carried"]]
	for it in U.ag(ch, "items"):
		if U.truthy(it.get("isContainer")) and str(it.id) != skip_id and not _inside(str(it.id), skip_id):
			opts.append(["box:" + str(it.id), str(it.name)])
	for o in opts:
		flow.add_child(_choice(o[1], current == o[0], fn.bind(o[0])))
	return flow

# Is item `id` inside `outer` (at any depth)?
func _inside(id: String, outer: String) -> bool:
	if outer == "":
		return false
	var it = Play.item(ch, id)
	var seen := 0
	while it is Dictionary and it.get("containerId") != null and seen < 8:
		if str(it.containerId) == outer:
			return true
		it = Play.item(ch, str(it.containerId))
		seen += 1
	return false

func _add_build(v: VBoxContainer) -> void:
	v.add_child(_title_row("Add an item", "found, bought, made"))
	v.add_child(K.line(Color(t.accent, 0.35)))
	v.add_child(K.L("Name", t.fb, 12, t.text2))
	var name_le := _field(_add.name, "Longsword, rope, a strange key…")
	v.add_child(name_le)
	var sugg := K.VB(4)
	v.add_child(sugg)
	var fill_sugg := func(txt: String):
		for c in sugg.get_children():
			c.queue_free()
		if _add.pick.get("name", "") == txt:
			return
		for e in SRD.search(txt, 3, Edition.of(ch)):
			var c := K.P(t.chip, K.VB(0, [K.L(e.name, t.fb, 14, t.text), K.L(e.line, t.fb, 11, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"clip": true})]), [10, 6, 10, 6])
			K.on_tap(c, func():
				_add.pick = e
				_add.name = e.name
				_add.weight = U.ns(e.weight)
				_add.magic = e.get("magic", false)
				_add.attune = e.get("requiresAttunement", false)
				_add.charges = str(e.get("charges", "")) if int(U.num(e.get("charges"))) > 0 else ""
				_pop_redraw())
			sugg.add_child(c)
	name_le.text_changed.connect(func(txt: String):
		_add.name = txt
		if _add.pick.get("name", "") != txt:
			_add.pick = {}
		fill_sugg.call(txt))
	fill_sugg.call(_add.name)
	var qty := _field(str(_add.quantity), "1", 52, true)
	qty.text_changed.connect(func(txt: String): _add.quantity = maxi(1, txt.to_int()))
	var wt := _field(str(_add.weight), "0", 0, true)
	wt.text_changed.connect(func(txt: String): _add.weight = txt)
	v.add_child(K.HB(12, [K.VB(6, [K.L("Quantity", t.fb, 12, t.text2), K.HB(6, [_step_btn("−", func(): _add.quantity = maxi(1, int(_add.quantity) - 1); _pop_redraw()), qty,
		_step_btn("+", func(): _add.quantity = int(_add.quantity) + 1; _pop_redraw())])]), K.expand(K.VB(6, [K.L("Weight each (lb)", t.fb, 12, t.text2), wt]))]))
	v.add_child(K.L("Where", t.fb, 12, t.text2))
	v.add_child(_where_choices(_add.where, "", func(w: String): _add.where = w; _pop_redraw()))
	var chg := _field(str(_add.charges), "–", 50, true)
	chg.text_changed.connect(func(txt: String): _add.charges = txt)
	v.add_child(K.HB(14, [_check("Magic", _add.magic, func(): _add.magic = not _add.magic; _pop_redraw()),
		_check("Attunement", _add.attune, func(): _add.attune = not _add.attune; _pop_redraw()),
		K.HB(6, [K.center_v(K.L("Charges", t.fb, 13, t.text)), chg])]))
	var notes := _field(_add.notes, "Notes (where you found it, what it does)")
	notes.text_changed.connect(func(txt: String): _add.notes = txt)
	v.add_child(notes)
	var where_name := "Carried"
	if _add.where == "eq":
		where_name = "Equipped"
	elif str(_add.where).begins_with("box:"):
		var b = Play.item(ch, str(_add.where).substr(4))
		where_name = str(b.name) if b is Dictionary else "Carried"
	v.add_child(K.HB(8, [K.expand(K.gap(0)), _small_btn("Add to " + where_name, _do_add)]))

func _do_add() -> void:
	var nm := str(_add.name).strip_edges()
	if nm == "":
		return
	var d := {"name": nm, "quantity": int(_add.quantity), "weight": str(_add.weight).to_float(), "magic": _add.magic,
		"requiresAttunement": _add.attune, "charges": str(_add.charges).to_int(), "description": _add.notes,
		"equipped": _add.where == "eq", "containerId": str(_add.where).substr(4) if str(_add.where).begins_with("box:") else null}
	var pick: Dictionary = _add.pick
	if pick.get("name", "") == nm:
		for k in ["weapon", "armor", "isContainer", "contentsWeight", "resetText", "reset", "type", "modifiers", "rarity"]:
			if pick.has(k):
				d[k] = pick[k]
		if str(pick.get("description", "")) != "":  # the rules' text, then the player's own notes
			d.description = str(pick.description) + ("\n\n" + str(_add.notes) if str(_add.notes).strip_edges() != "" else "")
	Play.add_item(ch, d)
	_gear_save()
	_close_pop()

# ----- One item -----

var _item_id := ""
var _confirm_remove := false
var _confirm_sell := false

var _item_spend := 1  # charges to spend on the next use
var _attune_ok := ""  # the item that isn't for them (core/attune.gd): said once, the next tap attunes all the same

func _item_pop(id: String) -> void:
	_item_id = id
	_item_spend = 1
	_attune_ok = ""
	_confirm_remove = false
	_confirm_sell = false
	_gear_pop(_item_build)

func _item_build(v: VBoxContainer) -> void:
	var it = Play.item(ch, _item_id)
	if not (it is Dictionary):
		return
	var sub := []
	sub.append(str(U.orv(it.get("type"), "item")).to_lower())
	var rare := SRD.rarity_of(it, _rules()) if it.get("rarity") != null else ""
	if rare != "":
		sub.append("rarity varies" if rare == "varies" else rare)
	if U.num(it.get("weight")) > 0:
		sub.append("%s lb each" % U.ns(it.weight))
	var worth: int = SRD.worth(it, _rules())
	if worth > 0:
		sub.append("worth about %s gp" % SRD.thousands(worth))
	v.add_child(K.VB(0, [K.L(str(it.name), t.fh, 20, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}), K.L(" · ".join(sub), t.fb, 12, t.text2)]))
	v.add_child(K.line(Color(t.accent, 0.35)))
	# Its damage type (or giant) is the DM's choice (the user, 2026-12-13): the DM picks it in the
	# Rewards window; one added here or from D&D Beyond takes the one they say.
	var picks := ItemRules.choices(str(it.name))
	if picks.size() and (U.truthy(it.get("own")) or str(it.name).begins_with("Potion")):
		v.add_child(K.L(("Which giant? " if picks == ItemRules.GIANT_PICKS else "Its damage type: ") + "your DM's choice. Until then it does nothing; tap the one they give you.",
			t.fb, 12, t.accent, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
		var chips := []
		for p in picks:
			chips.append(_toggle(str(p), false, t.accent, func():
				it["name"] = ItemRules.with_pick(str(it.name), str(p))
				_gear_save()
				_pop_redraw()))
		v.add_child(_chip_flow(chips))
	var c = it.get("charges")
	var use: Dictionary = SRD.use_of(it, Edition.of(ch))
	if c is Dictionary and U.num(c.get("max")) > 0:
		var mx := int(U.num(c.max))
		var left := mx - int(U.num(c.get("used")))
		var how := str(c.get("resetText", ""))
		if how == "":
			how = {"short": "back on a short rest", "long": "back on a long rest", "dawn": "back at dawn (long rest)"}.get(str(c.get("reset")), "")
		v.add_child(K.HB(10, [K.expand(K.VB(4, [K.L("Charges" + (" · " + how if how != "" else ""), t.fb, 12, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}),
			K.HB(8, [K.center_v(K.pips(mx, left, t.accent, Color(t.accent, 0.7), 8.0 if mx <= 10 else 5.0, "diamond")), K.center_v(K.L("%d/%d" % [left, mx], t.fn, 13, t.text2))])])),
			K.center_v(_step_btn("+", func(): Play.set_charges_used(ch, _item_id, int(U.num(c.used)) - 1); _gear_save(); _pop_redraw()))]))
		_item_spend = clampi(_item_spend, 1, maxi(1, left))
		var row := K.HB(8)
		var pw := ItemSpells.power(ch, it)  # a power that isn't a spell: Shooting Stars' 1 to 3 charges
		if pw.size():
			_item_spend = clampi(_item_spend, int(pw[0]), maxi(int(pw[0]), mini(int(pw[1]), left)))
			if int(pw[1]) > int(pw[0]) and left > int(pw[0]):
				row.add_child(_step_btn("−", func(): _item_spend = maxi(int(pw[0]), _item_spend - 1); _pop_redraw()))
				row.add_child(K.center_v(K.L("%d charge%s" % [_item_spend, "s" if _item_spend > 1 else ""], t.fn, 13, t.text)))
				row.add_child(_step_btn("+", func(): _item_spend = mini(mini(int(pw[1]), left), _item_spend + 1); _pop_redraw()))
		elif not ItemSpells.entry(ItemSpells.family(str(it.name)), ItemSpells.year_of(ch)).is_empty():
			row.visible = false  # its charges cast its spells (below), not a plain "Use"
		elif use.has("each") and left > 1:
			# How many charges: more charges, more darts.
			row.add_child(_step_btn("−", func(): _item_spend = maxi(1, _item_spend - 1); _pop_redraw()))
			row.add_child(K.center_v(K.L("%d charge%s · %d %ss" % [_item_spend, "s" if _item_spend > 1 else "", int(use.count) + _item_spend - 1, use.each], t.fn, 13, t.text)))
			row.add_child(_step_btn("+", func(): _item_spend = mini(left, _item_spend + 1); _pop_redraw()))
		row.add_child(K.expand(K.gap(0)))
		if left > 0 and (pw.is_empty() or left >= int(pw[0])):
			row.add_child(_use_btn("Use %d" % _item_spend, str(it.name), use.get("kind", "") == "heal"))  # a charge that heals heals you
		else:
			row.add_child(K.center_v(K.L("No charges left" if left <= 0 else "Not enough charges: it takes %d" % int(pw[0]), t.fb, 13, t.danger)))
		v.add_child(row)
	elif SRD.is_consumable(it):
		var row := K.HB(8)
		var q := int(U.num(it.get("quantity")))
		if use.is_empty():
			row.add_child(K.center_v(K.L("Used up one at a time", t.fb, 12, t.text2)))
		else:
			var doses := int(U.num(it.get("doses")))  # an open jar's
			row.add_child(K.center_v(K.L("%s %s%s" % [use.roll, "hit points" if use.kind == "heal" else str(use.get("type", "")) + " damage", (" · " + use.note) if use.has("note") else (" · %d dose%s left in the jar" % [doses, "" if doses == 1 else "s"]) if doses > 0 else ""], t.fb, 12, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})))
		row.add_child(K.expand(K.gap(0)))
		if q <= 0:
			row.add_child(K.center_v(K.L("None left", t.fb, 13, t.danger)))
		else:
			# In a fight, Drink goes through the turn (the bonus action or the action, by the table's rule;
			# the turn lock: ui/turn_ui.gd through_turn, the UI audit #9); a hold just drinks it.
			var drink_id := _item_id
			if use.get("kind", "") == "heal":
				var salve := not SRD.is_potion(it)  # a salve isn't drunk (core/bonus.gd has the same)
				var dk := _small_btn("Use" if salve else "Drink", func():
					if _through_turn("potion", drink_id):
						_close_pop()
						return
					_use_item(true))
				K.on_hold(dk, _just_switch.bind(str(it.name), _use_item.bind(true), "Just use it" if salve else "Just drink it"))
				row.add_child(dk)
			elif ItemPlay.lasts(it, ItemPlay.year_of(ch)):  # its effect lasts: in play on Status (core/item_play.gd)
				var oil := str(it.name).begins_with("Oil")
				var drink_free := func():
					_close_pop()
					if await drink_item(drink_id):
						_gear_save()
				var dl := _small_btn("Apply" if oil else "Drink", func():
					if not oil and (_through_turn("potion", drink_id) or _through_turn("use", drink_id)):
						_close_pop()
						return
					drink_free.call())
				if not oil:
					K.on_hold(dl, _just_switch.bind(str(it.name), drink_free, "Just drink it"))
				row.add_child(dl)
			# Beside Drink or Apply, "Use one" (spend one, no roll) wasn't explained (the UI audit's odd
			# controls, 2026-12-20: ui-audit-odd-controls.jpg, row 9). Alone (a ration), it says enough.
			var beside: bool = use.get("kind", "") == "heal" or ItemPlay.lasts(it, ItemPlay.year_of(ch))
			# Mark one used is a count kept (no roll, no use in the fight); Use one goes through the turn.
			row.add_child(_small_btn("Mark one used", _use_item.bind(false)) if beside else _use_btn("Use one", str(it.name), false))
			if beside:
				# Two buttons squeezed the line ("2d4 + 2 hit points") to three lines on a phone (a
				# downside of the UI audit, 2026-12-20): the line goes above them, on its own.
				var line := row.get_child(0)
				row.remove_child(line)
				line.name = "ItemLine"
				v.add_child(line)
		v.add_child(row)
	if SRD.pack_of(it) != "" and int(U.num(it.get("quantity"))) > 0:  # one item (from before, or D&D Beyond's): its things can't be used
		v.add_child(K.HB(8, [K.expand(K.center_v(K.L("Unpacked, each thing in it is a row of its own.", t.fb, 12, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))),
			_small_btn("Unpack", func():
				Play.unpack(ch, _item_id)
				_gear_save()
				_close_pop())]))
	var book_ab := ItemRules.score_book(it)
	if book_ab != "" and int(U.num(it.get("quantity"))) > 0:
		var full_ab := str(Rules.FULL[book_ab]).capitalize()
		if _fight_id() != "":
			v.add_child(K.L("48 hours of study over 6 days or fewer: not during a fight.", t.fb, 12, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
		elif int(Rules.own_scores(ch).get(book_ab, 10)) >= 30:
			v.add_child(K.L("%s is already 30, the highest a score goes." % full_ab, t.fb, 12, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
		else:
			var how_up := "+2 %s and its maximum (48 hours in 6 days)." % full_ab if _rules() != "2024" else "+2 %s, up to 30 (48 hours in 6 days)." % full_ab
			v.add_child(K.HB(8, [K.expand(K.center_v(K.L(how_up, t.fb, 12, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))),
				_small_btn("Read it", func():
					var r: Dictionary = Play.read_book(ch, _item_id)
					if not r.get("ok", false):
						return
					_gear_save()
					_gear_dirty = false
					_close_pop()
					rebuild()
					var shown := "%s (your own) %d → %d" % [full_ab, int(r.own_was), int(r.own)] if int(r.was) == int(r.now) and int(r.own) != int(r.now) else "%s %d → %d" % [full_ab, int(r.was), int(r.now)]
					# It's for good, and one tap away: the message stays till it's answered.
					_toast_now(str(r.name), "%s%s. Its magic is gone for a century." % [shown, " (maximum %d)" % int(r.cap) if not r.y24 else ""], str(r.now), 0.0, Callable(), [
						["Undo", t.text, func():
							if Play.unread_book(ch, r):
								_gear_save()
								_gear_dirty = false
								_close_pop()
								rebuild()],
						["Keep it", t.accent, func(): pass]]))]))
	# Its spells (core/item_spells.gd): cast from here outside a fight too (in one, the turn's Cast a
	# spell and Use an object list them).
	var said_why := ""
	for o in ItemSpells.options(ch).filter(func(x): return str(x.id) == _item_id):
		var why := ItemSpells.why_not(ch, o)
		var lo := ItemSpells.least(o)
		var hi := ItemSpells.most(o)
		var n := clampi(_item_spend, lo, hi) if hi > lo else lo
		var step := maxi(1, int(o.cost)) if o.more.get("per_level", false) else 1
		var row := K.HB(8)
		var what := str(o.spell) if str(o.spell) != "" else "Its spell"
		if str(o.spell) != "" and int(o.sp.get("level", 0)) > 0:
			what += " · level %d" % ItemSpells.level_for(o, n)
		if int(o.cost) > 0:
			what += " · %d charge%s" % [n, "" if n == 1 else "s"]
		if hi > lo:
			row.add_child(_step_btn("−", func(): _item_spend = maxi(lo, n - step); _pop_redraw()))
		row.add_child(K.expand(K.center_v(K.L(what, t.fb, 13, t.text if why == "" else t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))))
		if hi > lo:
			row.add_child(_step_btn("+", func(): _item_spend = mini(hi, n + step); _pop_redraw()))
		if why == "":
			row.add_child(_small_btn("Use" if o.sp.get("power", false) else "Cast" if str(o.spell) == "" else Play.cast_words(str(o.spell), ItemSpells.level_for(o, n)), func():
				_close_pop()
				cast_from_item(o, n)))
		v.add_child(row)
		if why != "" and why != said_why:  # not worn: once, not under each of a helm's spells
			v.add_child(K.L(why, t.fb, 12, t.accent, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
		said_why = why if o.get("off", false) else ""
	if it.get("byWear", false) == true or (not U.truthy(it.get("attuned")) and Play.wear_attunes(ch, it)):
		v.add_child(K.L("Attuned while you wear or hold it: your table's rule." if U.truthy(it.get("attuned")) else "Not attuned: wear it or hold it, and it is (your table's rule).", t.fb, 12, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	elif U.truthy(it.get("requiresAttunement")) or U.truthy(it.get("attuned")):
		var att := U.truthy(it.get("attuned"))
		var by := Attune.who(ch, it)
		var not_me := "" if att else Attune.why_not(ch, it)
		var note := K.L("Attuned" if att else ("Its magic does nothing until you attune it. " if ItemLook.dull(it) else "") + "%d of %d slots used%s" % [Play.attuned_count(ch), Play.attune_max(ch), " · " + by if by != "" else ""], t.fb, 12, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})
		v.add_child(K.HB(8, [_choice("End attunement" if att else "Attune", att, func():
			if not_me != "" and _attune_ok != _item_id:
				_attune_ok = _item_id
				note.text = not_me + " Tap Attune again if your DM says you can."
				note.label_settings.font_color = t.accent
				return
			if not Play.set_attuned(ch, _item_id, not att):
				note.text = "It's cursed: only once the curse is lifted." if att else "You're attuned to another one of these: one copy at a time." if Play.copy_attuned(ch, _item_id) else "All %d attunement slots are taken. End one first." % Play.attune_max(ch)
				note.label_settings.font_color = t.danger
				return
			_gear_save()
			_pop_redraw()), K.expand(K.center_v(note))]))
	if ItemRules.curses(it) and (U.truthy(it.get("cursed")) or U.truthy(it.get("attuned"))):  # on or off, until it's lifted
		v.add_child(K.HB(8, [K.expand(K.center_v(K.L("Cursed%s until Remove Curse or the like." % (", worn or not," if ItemRules.PICKS.has(ItemRules.family(str(it.name))) else ""), t.fb, 12, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))),
			_small_btn("Curse lifted", func():
				Play.lift_curse(ch, _item_id)
				_gear_save()
				_pop_redraw())]))
	var where := "eq" if U.truthy(it.get("equipped")) else ("carried" if it.get("containerId") == null or not (Play.item(ch, str(it.containerId)) is Dictionary) else "box:" + str(it.containerId))
	v.add_child(K.L("Where", t.fb, 12, t.text2))
	v.add_child(_where_choices(where, _item_id, _move_to))
	var q := int(U.num(it.get("quantity")))
	var qf := _field(str(q), "0", 60, true)
	qf.text_changed.connect(func(txt: String): Play.set_quantity(ch, _item_id, txt.to_int()); _gear_dirty = true)
	qf.focus_exited.connect(_gear_save)
	v.add_child(K.HB(8, [K.center_v(K.L("Quantity", t.fb, 12, t.text2)), K.expand(K.gap(0)),
		_step_btn("−", func(): Play.set_quantity(ch, _item_id, q - 1); _gear_save(); _pop_redraw()), qf,
		_step_btn("+", func(): Play.set_quantity(ch, _item_id, q + 1); _gear_save(); _pop_redraw())]))
	var body := plain(it.get("description"))
	if body != "":
		v.add_child(K.line(Color(t.text2, 0.18)))
		var lab := K.L(body, t.fb, 14, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})
		lab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var sc := ScrollContainer.new()
		sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		sc.custom_minimum_size = Vector2(0, mini(220, 40 + body.length() / 3)) * K.S
		sc.add_child(lab)
		v.add_child(sc)
	var own: bool = str(it.id).begins_with("own-")
	var price: Array = Play.coins_of(SRD.sells_for(it, _rules())) if int(U.num(it.get("quantity"))) > 0 else []
	if _confirm_remove:
		v.add_child(K.L("Remove %s from %s's gear?" % [it.name, U.dg(ch, "identity").get("name", "the character")], t.fb, 14, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
		v.add_child(K.HB(8, [_small_btn("Remove", func(): Play.remove_item(ch, _item_id); _gear_save(); _close_pop(), t.danger),
			_small_btn("Keep it", func(): _confirm_remove = false; _pop_redraw()), K.expand(K.gap(0))]))
	elif _confirm_sell:
		v.add_child(K.L("Sell one %s for %s, if someone here is buying?" % [it.name, " ".join(price.map(func(x): return "%d %s" % x))], t.fb, 14, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
		v.add_child(K.HB(8, [_small_btn("Sell", func(): Play.sell_one(ch, _item_id); _gear_save(); _close_pop()),
			_small_btn("Keep it", func(): _confirm_sell = false; _pop_redraw()), K.expand(K.gap(0))]))
	else:
		var rm := K.L("Remove", t.fb, 14, t.danger)
		var rmp: Control = K.P({"fill": Color(0, 0, 0, 0)}, rm, [0, 6, 12, 6])
		K.on_tap(rmp, func(): _confirm_remove = true; _pop_redraw())
		if price.size():
			rmp = K.HB(8, [rmp, K.P({"fill": Color(0, 0, 0, 0)}, K.L("Sell one", t.fb, 14, t.accent), [12, 6, 12, 6])])
			K.on_tap(rmp.get_child(1), func(): _confirm_sell = true; _pop_redraw())
		v.add_child(K.HB(8, [rmp, K.expand(K.gap(0)), K.center_v(K.L("your own item" if own else "from D&D Beyond", t.fb, 11, t.text2))]))

# Gear's Use one (or Use 1) (the user's test, 2026-12-20: Rations used in a fight showed nothing in the
# combat history, and the turn still had its 2 attacks; "we need to check the SRD, it may fall under use
# an item / object"). In a fight it goes through the turn (ui/turn_ui.gd through_turn "use", by the item's
# own words, core/gear_use.gd turn_of): caltrops, holy water, a scroll take the action (the turn's Use an
# object), or the turn lock says no; a ration is the free object interaction, with its line in the
# history. Out of a fight, free as before. A hold just uses it (a fix-up), as Drink's does (the UI audit #9).
func _use_btn(text: String, nm: String, heal_me: bool) -> Control:
	var id := _item_id
	var b := _small_btn(text, func():
		if not GearUse.poison_of(ch, U.orv(Play.item(ch, id), {})).is_empty():
			_close_pop()
			_coat_use(id)
			return
		if nm.begins_with(DUST):
			_close_pop()
			_dust_use(id)
			return
		if _through_turn("use", id):
			_close_pop()
			return
		_use_item(heal_me))
	K.on_hold(b, _just_switch.bind(nm, _use_item.bind(heal_me), "Just use it"))
	return b

# Use the open item: a charge (or several) or one of it, and show what it rolled.
func _use_item(heal_me: bool) -> void:
	Play.take_dice()
	var r: Dictionary = Play.use_item(ch, _item_id, _item_spend, heal_me)
	if not r.get("ok", false):
		return
	_hand.add_all(Play.take_dice())
	_dice_said = {"n": int(str(r.total).to_int()), "what": ": " + str(r.title)}
	_last_charge(_item_id)
	_gear_save()
	# Rebuild now (not when the pop-up closes) so the roll message lands on the new page.
	_gear_dirty = false
	_close_pop()
	rebuild()
	_toast(str(r.title), str(r.text), str(r.total), 4.0 + int(r.get("extra", 0)))
	if str(r.get("kind", "")) == "harm":  # a Potion of Poison: its damage whatever the save, and the save for Poisoned
		_harm_me(str(r.title), int(r.total), "poison", {"save_ab": "con", "dc": 13, "cond_fail": "Poisoned"})

func _move_to(where: String) -> void:
	var it = Play.item(ch, _item_id)
	if Don.kind(it) != "" and _don_asks() and (where == "eq") != U.truthy(it.get("equipped")):
		var id := _item_id
		_close_pop()
		await _don(id, where == "eq")
		if where.begins_with("box:") and is_inside_tree() and Play.item(ch, id) is Dictionary:  # into its bag once it's off
			var l := {"id": id, "box": where.substr(4)}
			if not U.truthy(Play.item(ch, id).get("equipped")):
				Don.put_away(ch, l)
				_changed()
			elif str(Don.later(ch).get("id", "")) == id:
				Don.later(ch)["box"] = l.box
				_gear_save()
		return
	if (where == "eq") != U.truthy(it.get("equipped")) and _stuck(_item_id, where == "eq"):
		return
	if where == "eq":
		Play.move_item(ch, _item_id, null)  # worn or in hand: out of its bag (Duet: armour from a Bag of Holding weighed 0)
		var off: Array = Play.set_equipped(ch, _item_id, true)
		if off.size():
			_toast(str(Play.item(ch, _item_id).get("name", "")), "Took off %s: one at a time." % " and ".join(off), "")
	else:
		Play.set_equipped(ch, _item_id, false)
		Play.move_item(ch, _item_id, where.substr(4) if where.begins_with("box:") else null)
	_gear_save()
	_pop_redraw()

# Notes (the user's pick, B): a chip per section, the picked one below as text you can edit.
# Edits are kept in state.notes, so a refresh from D&D Beyond doesn't overwrite them.
const NOTE_KEYS := AgentDesk.NOTE_PAGES
var note_tab := ""

func note_text(k: String) -> String:
	var mine := U.dg(U.dg(ch, "state"), "notes")
	if mine.has(k):
		return str(mine[k])
	return plain(U.dg(ch, "text").get(k))

func _page_notes(page: VBoxContainer) -> void:
	# What the DM has shown them (ui/handout_list.gd), over the pages.
	var hand: Control = HandoutList.player_section(ch, t, get_tree(), _handouts_saved, _handouts_again)
	if hand != null:
		page.add_child(hand)
	var net = HandoutList.TableNet.running(get_tree())
	if net != null and not net.handouts_changed.is_connected(_handouts_again):
		net.handouts_changed.connect(_handouts_again)
	if note_tab == "":
		note_tab = "mine" if note_text("mine") != "" else "backstory"
	var flow := K.flow()
	var title := ""
	for kv in NOTE_KEYS:
		var on: bool = kv[0] == note_tab
		if on:
			title = kv[1]
		var empty := note_text(kv[0]) == ""
		var c := K.P({"fill": Color(t.accent, 0.18), "radius": 14, "border": Color(t.accent, 0.7), "bw": 1.2} if on else t.chip,
			K.L(kv[1], t.fb, 13, t.accent if on else Color(t.text2, 0.55 if empty else 1.0)), [10, 5, 10, 5])
		K.on_tap(c, _set_note_tab.bind(kv[0]))
		flow.add_child(c)
	page.add_child(flow)
	var te := TextEdit.new()
	te.text = note_text(note_tab)
	te.placeholder_text = "Write here. It's kept on this device." if note_tab == "mine" else "Nothing yet. Tap to write."
	te.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	te.custom_minimum_size = Vector2(0, 300) * K.S
	te.scroll_fit_content_height = false
	_style_text(te)
	# Kept in memory as you type and written to disk a second after the last key (and on
	# leaving the field), so nothing is lost when the tab or character changes.
	te.text_changed.connect(_save_note.bind(te, note_tab, false))
	te.focus_exited.connect(_save_note.bind(te, note_tab, true))
	var head := K.HB(8, [K.expand(K.L(title, t.fh, 18, t.accent)), K.center_v(K.icon("pencil", t.text2, 13))])
	page.add_child(K.P(t.card, K.VB(8, [head, te]), [14, 12, 14, 12]))
	if note_tab != "mine" and U.dg(U.dg(ch, "state"), "notes").has(note_tab) and plain(U.dg(ch, "text").get(note_tab)) != note_text(note_tab):
		page.add_child(K.L("Edited here. A refresh from D&D Beyond keeps your version.", t.fb, 12, t.text2))

func _handouts_saved() -> void:
	if storage != null:
		storage.save(ch)

# One came in, was opened or taken away: the Notes tab again, unless they're writing there (it shows
# the next time the page is drawn).
func _handouts_again() -> void:
	if not is_inside_tree() or tab != "Notes":
		return
	var f := get_viewport().gui_get_focus_owner()
	if not (f is TextEdit and is_ancestor_of(f)):
		rebuild.call_deferred()

func _style_text(te: TextEdit) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(t.field.fill, 0.5)
	sb.border_color = Color(t.field.border, 0.6)
	sb.set_border_width_all(int(maxf(1, t.field.bw * K.S)))
	sb.set_corner_radius_all(int(t.field.radius * K.S))
	sb.set_content_margin_all(10 * K.S)
	for st in ["normal", "focus", "read_only"]:
		te.add_theme_stylebox_override(st, sb)
	te.add_theme_font_override("font", t.fb)
	te.add_theme_font_size_override("font_size", int(15 * K.S))
	te.add_theme_color_override("font_color", t.text)
	te.add_theme_color_override("font_placeholder_color", Color(t.text2, 0.7))
	te.add_theme_color_override("caret_color", t.accent)
	te.add_theme_color_override("background_color", Color(0, 0, 0, 0))

func _set_note_tab(k: String) -> void:
	var f := get_viewport().gui_get_focus_owner()
	if f is TextEdit:
		f.release_focus()  # saves the open section first
	note_tab = k
	rebuild()

var _note_timer: SceneTreeTimer

func _save_note(te: TextEdit, k: String, now: bool) -> void:
	if te.text != note_text(k):
		_put_note(k, te.text)
	if now:
		_note_timer = null
		if storage != null:
			storage.save(ch)
		play_changed.emit()
		return
	var tm := get_tree().create_timer(1.0)
	_note_timer = tm
	var who: WeakRef = weakref(self)
	var store = storage
	var c := ch
	tm.timeout.connect(func():
		# Saved even when the sheet has closed meanwhile; skipped when a newer key came.
		var me: Object = who.get_ref()
		if (me == null or me.get("_note_timer") == tm) and store != null:
			store.save(c))

func _put_note(k: String, text: String) -> void:
	var st := U.dg(ch, "state")
	if not (ch.get("state") is Dictionary):
		ch["state"] = st
	if not (st.get("notes") is Dictionary):
		st["notes"] = {}
	st.notes[k] = text

# "Fill in with the wizard" (the user's pick D, 2026-12-12): the wizard reads about it on the web and
# asks, with Yes and No in the chat, to write it in the app's own format (core/fill_in.gd).
func _fill_pill(kind: String, name: String, where: String) -> Control:
	var b := K.P({"fill": Color(t.accent, 0.16), "radius": 14, "border": Color(t.accent, 0.8), "bw": 1.2},
		K.HB(6, [K.center_v(K.L("✦", t.fb, 13, t.accent)), K.center_v(K.L("Fill in with the wizard", t.fb, 13, t.accent))]), [12, 6, 12, 6])
	b.name = "FillIn_" + name.replace(" ", "")
	K.on_tap(b, _fill_ask.bind(kind, name, where))
	b.mouse_filter = Control.MOUSE_FILTER_STOP
	return b

func _fill_ask(kind: String, name: String, where: String) -> void:
	var d = desk()
	if not (is_instance_valid(_chat) and _chat.is_inside_tree()):
		_ask_open()
	var link = AgentLink.for_desk(d, get_tree())
	if link == null:
		d.say("note", AgentLink.why_not())
		return
	if d.busy:
		d.say("note", "%s is still answering something else. Ask again in a moment." % AgentMemory.name_of(ch))
		return
	d.say("me", "Fill in my %s %s, please." % [kind, name])
	link.prompt(FillIn.fill_question(ch, kind, name, where))

func _text_sheet(title: String, body: String) -> void:
	var lab := K.L(body, t.fb, 14, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.custom_minimum_size = Vector2(0, mini(420, 60 + body.length() / 2)) * K.S
	lab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(lab)
	_sheet(K.VB(8, [K.L(title, t.fh, 20, t.text), K.line(Color(t.accent, 0.35)), sc]))


# ---------- swipe between tabs ----------
# A quick sideways swipe over the page (a quarter of its width, mostly sideways) goes to the
# next or previous tab. Taps and scrolls are untouched; text boxes keep their own drags.

var _swipe_at := Vector2.INF
var _swipe_ms := 0

func _swipe_input(ev: InputEvent) -> void:
	if not (ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT):
		return
	if ev.pressed:
		_swipe_at = ev.global_position
		_swipe_ms = Time.get_ticks_msec()
		return
	if _swipe_at == Vector2.INF:
		return
	var d: Vector2 = ev.global_position - _swipe_at
	_swipe_at = Vector2.INF
	if absf(d.x) < size.x * 0.25 or absf(d.x) < absf(d.y) * 2.0 or Time.get_ticks_msec() - _swipe_ms > 700:
		return
	var tabs: Array = AREA_TABS if area else TABS
	var i := tabs.find(tab)
	var j := i + (1 if d.x < 0 else -1)
	if i < 0 or j < 0 or j >= tabs.size():
		return
	_go(tabs[j])
	tab_swiped.emit(tabs[j])
	_slide_in(-1.0 if d.x < 0 else 1.0)

# The new page slides in from the side the finger came from.
func _slide_in(dir: float) -> void:
	await get_tree().process_frame
	var pg: Control = scroll.get_child(0) if scroll and scroll.get_child_count() else null
	if pg == null:
		return
	pg.position.x = -dir * size.x * 0.35
	pg.modulate.a = 0.3
	var tw := pg.create_tween().set_parallel()
	tw.tween_property(pg, "position:x", 0.0, 0.2).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(pg, "modulate:a", 1.0, 0.2)

# ---------- highlights ----------
# Numbers and rows the agent can change carry the names of what they show (core/agent_desk.gd
# snapshot names), so a Yes can light them up.

func _hl(c: Control, keys: Array) -> Control:
	var old: Array = c.get_meta("hl", [])
	c.set_meta("hl", old + keys)
	return c

func _hl_find(n: Node, keys: Array, out: Array) -> void:
	if n is Control and n.has_meta("hl"):
		for k in n.get_meta("hl"):
			if k in keys:
				out.append(n)
				break
	for c in n.get_children():
		_hl_find(c, keys, out)

# Lights up what changed, where it can be seen on the page now. Returns how many.
func highlight(keys: Array, seconds := 5.0) -> int:
	if scroll == null or not is_instance_valid(overlay):
		return 0
	var found := []
	_hl_find(scroll, keys, found)
	var view := scroll.get_global_rect()
	var n := 0
	for c in found:
		var r: Rect2 = (c as Control).get_global_rect()
		if not view.intersects(r):
			continue
		n += 1
		var glow := K.drawn(Vector2.ZERO, func(g: Control):
			var a := 0.55 + 0.45 * sin(Time.get_ticks_msec() / 160.0)
			g.draw_rect(Rect2(Vector2.ZERO, g.size), Color(t.accent, 0.12 * a))
			g.draw_rect(Rect2(Vector2.ZERO, g.size), Color(t.accent, a), false, 2.0 * K.S)
			g.queue_redraw())
		glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
		glow.position = r.position - global_position - Vector2(4, 4) * K.S
		glow.size = r.size + Vector2(8, 8) * K.S
		overlay.add_child(glow)
		var tw := glow.create_tween()
		tw.tween_interval(seconds - 0.5)
		tw.tween_property(glow, "modulate:a", 0.0, 0.5)
		tw.tween_callback(glow.queue_free)
	return n

# ---------- Ask: the agent's chat ----------
# A small "Ask" pill just above the tab row, bottom right by default (most people use their
# right thumb). While the page scrolls it slides down over the tab row, out of the middle of
# the screen where people look; when the scrolling stops it slides back up, freeing the tabs.
# Drag it sideways to move it to the other side (remembered); a drag up or down scrolls the
# page. A tap opens the chat as a sheet that starts short and grows with the conversation.
# The agent can only ask to change the character: its change shows with "Should I make that
# change for you?" and Yes / No, and only the player's answer applies it (core/agent_desk.gd).
# After a Yes the chat shrinks to one line for 5 seconds while the changed numbers light up.
# (The user's design, 2026-12-05.)

const PREFS := "user://app.cfg"
const PILL := Vector2(78, 38)
const HL_SECONDS := 5.0
var _nav: Control
var _pill: Control
var _pill_side := "right"
var _pill_low := false  # down over the tab row while scrolling
var _pill_up_ms := -10000
var _pill_drag := false
var _pill_down := Vector2.INF
var _pill_dx := 0.0
var _tuck_timer: Timer
var _ask_reopen := false
var _ask_dim: ColorRect
var _chat: Control  # the open chat (ui/ask_chat.gd), or null
var ASK_FACE := "lead"  # where the agent's picture goes in the chat's header (ui/ask_chat.gd FACE)
var _desk: RefCounted

signal tab_swiped(name: String)

func desk() -> RefCounted:
	if _desk == null:
		_desk = AgentDesk.for_character(ch)
	if not _desk.maps_synced.is_connected(_maps_synced):
		_desk.maps_synced.connect(_maps_synced)
	return _desk

# Maps came from the computer (another device's): keep them. In the table view the panel's
# sheet saves and tells the area (play_changed); the area's own sheet leaves it to that one.
func _maps_synced(n: int) -> void:
	if area:
		return
	_changed()
	_toast("Maps from your computer", "%d map%s new or changed on your other devices." % [n, "" if n == 1 else "s"], "")

# The battle map (ui/map_view.gd), wired to this sheet: save, a new map, maps from the computer.
func map_view() -> Control:
	if t.is_empty():  # asked before this sheet was first drawn (the table view)
		t = Themes.get_theme(str(U.dg(ch, "display").get("theme", "obsidian")))
	var mv: Control = MapView.new().setup(ch, t)
	mv.on_save = _map_saved
	mv.on_new = _open_map_photo
	if str(AgentPrefs.value("kind", "")) == "relay" and AgentLink.set_up():
		mv.on_sync = _map_sync
	return mv

var _map_sync_timer: SceneTreeTimer

# A token moved: saved now, and sent to the computer a few seconds after the last change.
func _map_saved() -> void:
	_changed_quiet()
	if is_instance_valid(_status_flow):
		_fill_status(_status_flow)  # what the table changed on you shows (Reckless Attack ended at your turn)
	play_changed.emit()
	var link = AgentLink.running(desk(), get_tree())
	if link == null or not link.has_method("sync_maps") or link.state not in ["ready", "busy"]:
		return
	var tm := get_tree().create_timer(4.0)
	_map_sync_timer = tm
	tm.timeout.connect(func():
		if _map_sync_timer == tm and is_instance_valid(link):
			link.sync_maps())

# "Get maps": connects to Plasma LLM on the computer if need be (Tailscale), then syncs.
func _map_sync(done: Callable) -> void:
	var link = AgentLink.for_desk(desk(), get_tree())
	if link == null or not link.has_method("sync_maps"):
		done.call(0, 0, "Maps travel through Plasma LLM on your computer (agent settings: Through my computer).")
		return
	if link.state not in ["ready", "busy"]:
		link.start()
		var t0 := Time.get_ticks_msec()
		while is_inside_tree() and link.state == "connecting" and Time.get_ticks_msec() - t0 < 30000:
			await get_tree().process_frame
		if link.state not in ["ready", "busy"]:
			done.call(0, 0, link.error if str(link.error) != "" else "Your computer didn't answer.")
			return
	link.sync_maps(done)

# The agent's dot (Ask pill and chat): grey when none is set up, amber while connecting, red when
# it couldn't connect, green otherwise (set up, or connected).
func _agent_dot() -> Color:
	return AskChat.dot_for(desk(), get_tree(), t)

func _ask_pill() -> void:
	var cf := ConfigFile.new()
	cf.load(PREFS)
	_pill_side = str(cf.get_value("app", "ask_side", "right"))
	var pdot := K.drawn(Vector2(8, 8), func(c: Control): c.draw_circle(c.size / 2, 4 * K.S, _agent_dot()))
	desk().changed.connect(pdot.queue_redraw)
	var dot := K.center_v(pdot)
	var body := K.HB(6, [dot, K.center_v(K.L("Ask", t.fb, 15, t.accent))])
	body.alignment = BoxContainer.ALIGNMENT_CENTER
	_pill = K.P({"fill": t.sheet.fill, "radius": 19, "border": Color(t.accent, 0.7), "bw": 1.3, "shadow": true, "shadow_a": 0.5, "shadow_size": 10}, body, [0, 0, 0, 0])
	_pill.size = PILL * K.S
	_pill.mouse_filter = Control.MOUSE_FILTER_STOP
	_pill.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_pill.gui_input.connect(_pill_input)
	K.tour(_pill, "ask")
	add_child(_pill)
	add_to_group("cc_ask_pill")  # the turn order tells it when it moved (ui/turn_ui.gd _layout)
	_tuck_timer = Timer.new()
	_tuck_timer.one_shot = true
	_tuck_timer.wait_time = 0.6
	_tuck_timer.timeout.connect(_pill_up)
	_pill.add_child(_tuck_timer)
	scroll.get_v_scroll_bar().value_changed.connect(func(_v: float): _pill_down_low())
	_pill_low = false
	_pill_place.call_deferred()
	if not resized.is_connected(_pill_resized):
		resized.connect(_pill_resized)

# Where the pill rests: on its side, just above the tab row; or, low, over the tab row.
func _pill_rest(low := false) -> Vector2:
	var w := size.x / K.S
	var nav_top := size.y / K.S - 58.0
	var nav_h := 58.0
	# The tab row is always at the bottom: measure from there (its position can lag a resize).
	if hide_nav:  # no tab row (the tablet's rail has the tabs): just above the bottom, and no lower
		nav_h = 0.0
		nav_top = size.y / K.S
		low = false
	elif is_instance_valid(_nav) and _nav.size.y > 0.0:
		nav_h = _nav.size.y / K.S + 1.0
		nav_top = size.y / K.S - nav_h
	var y := nav_top + (nav_h - PILL.y) / 2.0 if low else nav_top - PILL.y - 10.0
	var x := w - PILL.x - 12.0 if _pill_side == "right" else 12.0
	var at := Vector2(x, y) * K.S
	# The turn order along the bottom on somebody else's turn, wide enough to reach it: just above it
	# (half of it was under the bar, 2026-12-24). On your own turn the strip has the bottom to itself.
	if not low and is_inside_tree():
		for tu in get_tree().get_nodes_in_group("cc_turn_ui"):
			var bar: Rect2 = tu.order_at_foot()
			if bar.has_area() and bar.grow(4 * K.S).intersects(Rect2(global_position + at, PILL * K.S)):
				at.y = bar.position.y - global_position.y - (PILL.y + 8.0) * K.S
	return at

func _pill_resized() -> void:
	_pill_place.call_deferred()

func _pill_place() -> void:
	if is_instance_valid(_pill) and not _pill_drag:
		_pill.position = _pill_rest(_pill_low)

func _pill_input(ev: InputEvent) -> void:
	if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT:
		if ev.pressed:
			_pill_down = ev.global_position
			_pill_dx = ev.global_position.x - _pill.global_position.x
		else:
			if _pill_drag:
				_pill_drag = false
				var mid := _pill.position.x + _pill.size.x / 2
				_pill_side = "left" if mid < size.x / 2 else "right"
				if storage != null:  # pictures and tests never touch the app's settings
					var cf := ConfigFile.new()
					cf.load(PREFS)
					cf.set_value("app", "ask_side", _pill_side)
					cf.save(PREFS)
				var tw := _pill.create_tween()
				tw.tween_property(_pill, "position", _pill_rest(_pill_low), 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			elif _pill_down != Vector2.INF and ev.global_position.distance_to(_pill_down) < 12 * K.S:
				# Over the tab row (or just back from it), a tap was meant for the tab under it.
				if (_pill_low or Time.get_ticks_msec() - _pill_up_ms < 300) and not hide_nav:
					_tap_tab_at(ev.global_position)
				else:
					_ask_open()
			_pill_down = Vector2.INF
		_pill.accept_event()
	elif ev is InputEventMouseMotion and _pill_down != Vector2.INF:
		var d: Vector2 = ev.global_position - _pill_down
		if not _pill_drag and absf(d.x) >= 12 * K.S and absf(d.x) > absf(d.y):
			_pill_drag = true
		if _pill_drag:
			_pill.position.x = clampf(ev.global_position.x - _pill_dx - global_position.x, 0.0, size.x - _pill.size.x)
		elif absf(d.y) >= 12 * K.S and scroll:
			# Up or down: the page scrolls, as if the finger were on it.
			scroll.scroll_vertical -= int(ev.relative.y)
			_pill_down = Vector2(_pill_down.x, -1e9)  # never a tap now
		_pill.accept_event()

# Scrolling: the pill slides down over the tab row; it comes back up when the scrolling stops.
func _pill_down_low() -> void:
	if not is_instance_valid(_pill) or _pill_drag:
		return
	if not _pill_low:
		_pill_low = true
		_pill.pivot_offset = _pill.size / 2
		var tw := _pill.create_tween().set_parallel()
		tw.tween_property(_pill, "position", _pill_rest(true), 0.15).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.tween_property(_pill, "scale", Vector2(0.8, 0.8), 0.15)
	_tuck_timer.start()

func _pill_up() -> void:
	if is_instance_valid(_pill) and not _pill_drag:
		_pill_low = false
		_pill_up_ms = Time.get_ticks_msec()
		var tw := _pill.create_tween().set_parallel()
		tw.tween_property(_pill, "position", _pill_rest(), 0.2).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.tween_property(_pill, "scale", Vector2.ONE, 0.2)

func _ask_max_h() -> float:
	# With the keyboard up, what's left above it, less the header, status and box (~190).
	var room := (size.y - _kb_h()) / K.S - 190.0
	return clampf(minf(size.y / K.S * 0.58, room), 80.0, 620.0)

# Saved, without redrawing the whole sheet under the chat.
func _changed_quiet() -> void:
	if storage != null:
		storage.save(ch)

# The chat (ui/ask_chat.gd): a card over the tab (tap outside or × to close).
func _ask_open(fade := true) -> void:
	_chat = AskChat.new().setup(ch, t, self)
	_chat.FACE = ASK_FACE
	_chat.line_tapped.connect(_ask_full_size)
	var dim := _sheet(_chat)
	_ask_dim = dim
	if not fade:
		dim.modulate.a = 1.0

# The chat's host (ui/ask_chat.gd): its cards, its room, its ×, a Yes, the agent's picture.
func ask_present(content: Control) -> Control:
	return _sheet(content)

func ask_max_h() -> float:
	return _ask_max_h()

func ask_close() -> void:
	if is_instance_valid(_ask_dim):
		_ask_dim.queue_free()

# The agent rolled for the player (core/agent_tools.gd): its line in the chat comes as the dice land.
func ask_rolled(rolled: Array, d20: Dictionary, said: Dictionary, then: Callable) -> void:
	_show_dice(rolled, d20, said)
	_hand.then(then)

func ask_status_used() -> void:
	_status_saved()

func ask_display(key: String, val) -> void:
	_set_display_key(key, val)
	_changed_quiet()

# A Yes changed the character: save, redraw the sheet under the chat, keep the chat open.
# If a changed number is on the page, the chat shrinks to one line and gets out of the way
# while it lights up, then comes back.
func ask_applied() -> void:
	var keys: Array = _chat.keys if is_instance_valid(_chat) else []
	if storage != null:
		storage.save(ch)
	# Damage the agent applied: the concentration save, as after tapping −.
	var dd: int = desk().last_damage
	desk().last_damage = 0
	_wake_me(dd)
	if dd > 0:
		_conc_hit(dd)
	play_changed.emit()
	_ask_reopen = true
	rebuild()
	await get_tree().process_frame
	await get_tree().process_frame
	if highlight(keys, HL_SECONDS) > 0:
		_ask_one_line()
		get_tree().create_timer(HL_SECONDS).timeout.connect(_ask_full_size)

func _ask_one_line() -> void:
	if not is_instance_valid(_ask_dim) or not is_instance_valid(_chat):
		return
	_chat.one_line()
	# See-through and tap-through around the line, so the sheet is all there.
	_ask_dim.color.a = 0.0
	_ask_dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lift_raise = _nav.size.y if is_instance_valid(_nav) else 0.0
	if is_instance_valid(_lift):
		_lift.mouse_filter = Control.MOUSE_FILTER_IGNORE

func _ask_full_size() -> void:
	if not is_instance_valid(_ask_dim) or not is_instance_valid(_chat) or not _chat.is_one_line():
		return
	_chat.full_size()
	_ask_dim.color.a = 0.55
	_ask_dim.mouse_filter = Control.MOUSE_FILTER_STOP
	_lift_raise = 0.0
	if is_instance_valid(_lift):
		_lift.mouse_filter = Control.MOUSE_FILTER_STOP

# The tab under a point of the tab row (for a tap that landed on the lowered pill).
func _tap_tab_at(gp: Vector2) -> void:
	if not is_instance_valid(_nav):
		return
	var hb: Node = _nav.get_child(0)
	for i in hb.get_child_count():
		var c: Control = hb.get_child(i)
		if gp.x >= c.global_position.x and gp.x < c.global_position.x + c.size.x and i < TABS.size():
			_go(TABS[i])
			return

# The first time a sheet opens in the app: "Swipe to change tabs", above the tab row, once.
func _swipe_hint() -> void:
	var cf := ConfigFile.new()
	cf.load(PREFS)
	if cf.get_value("app", "swipe_hint", false) or not is_instance_valid(overlay):
		return
	cf.set_value("app", "swipe_hint", true)
	cf.save(PREFS)
	show_swipe_hint()

func show_swipe_hint() -> void:
	var p := K.P({"fill": t.sheet.fill, "radius": 16, "border": Color(t.accent, 0.6), "bw": 1.0, "shadow": true, "shadow_a": 0.5},
		K.HB(8, [K.center_v(K.L("‹", t.fn, 18, t.accent)), K.center_v(K.L("Swipe to change tabs", t.fb, 14, t.text)), K.center_v(K.L("›", t.fn, 18, t.accent))]), [14, 6, 14, 6])
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.add_child(p)
	await get_tree().process_frame
	if not is_instance_valid(p):
		return
	var nav_h := _nav.size.y if is_instance_valid(_nav) else 58 * K.S
	p.position = Vector2((size.x - p.size.x) / 2, size.y - nav_h - p.size.y - 60 * K.S)
	var tw := p.create_tween()
	tw.tween_interval(3.5)
	tw.tween_property(p, "modulate:a", 0.0, 0.5)
	tw.tween_callback(p.queue_free)
