# The character list (design A, mockups/shots/app/roster-a-cards.png): each character a card
# in their own art theme, then "Add a character", which opens the add sheet (design D):
# make one here (ui/make_quick.gd), paste a D&D Beyond link, open a file, or try the sample.
extends Control

signal open_character(ch: Dictionary)
signal report_requested  # the gear's Report a problem (main.gd opens it over any screen)
signal open_dm  # the "Run the game (DM)" card (the user's pick A, 2026-12-07)

const K := preload("res://ui/kit.gd")
const U := preload("res://core/util.gd")
const Update := preload("res://core/update.gd")
const Themes := preload("res://ui/themes.gd")
const Rules := preload("res://core/engine.gd")
const ImportDDB := preload("res://core/import_ddb.gd")
const ImportPDF := preload("res://core/import_pdf.gd")
const PdfText := preload("res://core/pdf_text.gd")
const Fetch := preload("res://core/ddb_fetch.gd")
const Refresh := preload("res://core/refresh.gd")
const Portraits := preload("res://core/portraits.gd")
const Backup := preload("res://core/backup.gd")
const AgentSetup := preload("res://ui/agent_setup.gd")
const AgentPrefs := preload("res://core/agent_prefs.gd")
const AgentLink := preload("res://core/agent_link.gd")
const SAMPLE := "res://samples/sample.dndv.json"

var storage
var t: Dictionary
var overlay: Control
var fetcher: Node
var link: LineEdit
var status: Label
var busy := false
var refreshing := ""  # the id being refreshed from D&D Beyond, or ""
var portraits: Node    # core/portraits.gd: the app's picture downloads (they outlive the list)

func setup(store) -> Control:
	storage = store
	return self

func _ready() -> void:
	K.full(self)
	fetcher = Fetch.new()
	add_child(fetcher)
	fetcher.finished.connect(_on_fetched)
	portraits = Portraits.downloads(get_tree())
	portraits.finished.connect(_portrait_done)  # a method: it lets go when the list goes
	resized.connect(func():
		if _columns() != _built_cols:
			rebuild())
	# A newer version on GitHub (core/update.gd): checked by itself now and then, a banner when there is.
	var up = Update.get_up(get_tree())
	up.changed.connect(_update_changed)  # a method: it lets go when the list goes
	up.check(true)
	Backup.catch_up(storage)  # once a run: a copy of each character that has none yet
	rebuild()

var _built_cols := 1

# Cards across: one on a phone; on wider screens as many 380-wide cards as fit (up to 3).
func _columns() -> int:
	return clampi(int((size.x / K.S - 32) / 380.0), 1, 3)

func rebuild() -> void:
	# An open sheet (e.g. "What changed") survives the redraw: it moves to the new overlay.
	var keep := []
	if is_instance_valid(overlay):
		for c in overlay.get_children():
			if not c.is_queued_for_deletion():
				overlay.remove_child(c)
				keep.append(c)
	for c in get_children():
		if c.is_in_group("cc_back") and not c.is_queued_for_deletion():
			remove_child(c)  # a question over the list too ("Leave the table to open Eri?", ui/table_panel.gd ask)
			keep.append(c)
		elif c != fetcher and c != portraits:
			c.queue_free()
	t = Themes.get_theme("obsidian")
	_built_cols = _columns()
	add_child(K.background(t))
	var m := MarginContainer.new()
	K.full(m)
	m.mouse_filter = Control.MOUSE_FILTER_PASS
	for side in ["left", "right"]:
		m.add_theme_constant_override("margin_" + side, int(16 * K.S))
	m.add_theme_constant_override("margin_top", int(30 * K.S))
	m.add_theme_constant_override("margin_bottom", int(16 * K.S))
	add_child(m)
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.mouse_filter = Control.MOUSE_FILTER_PASS
	K.slim_scrollbar(sc, t)
	m.add_child(sc)
	var v := K.VB(12)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(v)
	# The settings gear (design C), with a dot: green when an agent is set up.
	var set_up := _agent_ready()
	var gear := Control.new()
	gear.custom_minimum_size = Vector2(34, 34) * K.S
	var gi := K.icon("gear", t.accent, 22)
	gi.position = Vector2(6, 6) * K.S
	gear.add_child(gi)
	gear.add_child(K.drawn(Vector2(34, 34), func(c: Control):
		c.draw_circle(Vector2(29, 7) * K.S, 4.5 * K.S, t.bg.fill2)
		c.draw_circle(Vector2(29, 7) * K.S, 3.2 * K.S, t.success if set_up else Color(t.text2, 0.8))))
	gear.get_child(1).mouse_filter = Control.MOUSE_FILTER_IGNORE
	gear.tooltip_text = AgentPrefs.summary()
	K.on_tap(gear, _gear_menu)
	K.tour(gear, "gear")
	v.add_child(K.HB(8, [K.expand(K.L("Your characters", t.fh, 26, t.text)), K.center_v(gear)]))
	var ub := _update_box(false)
	if ub != null:
		v.add_child(ub)
	var rows: Array = storage.list()
	if rows.is_empty():
		var wb := _welcome_back()
		if wb != null:
			v.add_child(wb)
	# Wide screens (a tablet in landscape, a laptop window): the cards in a grid.
	var cols := _columns()
	var list: Container = v
	if cols > 1:
		var g := GridContainer.new()
		g.columns = cols
		g.add_theme_constant_override("h_separation", int(12 * K.S))
		g.add_theme_constant_override("v_separation", int(12 * K.S))
		v.add_child(g)
		list = g
	for row in rows:
		var ch = storage.get_character(row.id)
		if ch != null:
			list.add_child(K.expand(_card(ch, row)))
	# The DM card and Add a character are tiles in the same grid on a wide screen (the user's
	# tablet, 2026-12-07: they ran the whole width beside one narrow character card).
	list.add_child(K.expand(_dm_card()))
	if rows.is_empty():
		v.add_child(K.L("No characters yet. Tap Add a character: make one here, or bring one from D&D Beyond.", t.fb, 14, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	var add := K.HB(10, [K.center_v(K.icon("plus", t.accent, 18)), K.L("Add a character", t.fb, 16, t.accent)])
	add.alignment = BoxContainer.ALIGNMENT_CENTER
	var addp := K.P({"fill": Color(t.accent, 0.06), "radius": 16, "stitch": Color(t.accent, 0.7), "stitch_inset": 1.5, "dash": 9}, add, [0, 16, 0, 16])
	K.on_tap(addp, show_add)
	K.tour(addp, "add")
	list.add_child(K.expand(addp))
	overlay = Control.new()
	K.full(overlay)
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(overlay)
	for c in keep:
		overlay.add_child(c)

# The DM's way in: a gold card under the characters (mockups/shots/app/dm-button-options.png, A).
func _dm_card() -> Control:
	var info := K.VB(2, [K.L("Run the game (DM)", t.fh, 19, t.accent),
		K.L("Your maps and monsters. No sheet, no token.", t.fb, 13, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})])
	info.alignment = BoxContainer.ALIGNMENT_CENTER  # in the middle when the grid makes it taller
	var badge := K.P({"fill": Color(t.accent, 0.12), "radius": 28, "border": t.accent, "bw": 2.0}, K.center(K.icon("d20", t.accent, 28)), [12, 12, 12, 12])
	var top := K.HB(14, [K.center_v(badge), K.expand(info), K.center_v(K.icon("chevron", t.accent, 16))])
	var card := K.P({"fill": Color(t.accent, 0.08), "radius": 16, "border": t.accent, "bw": 2.0}, top, [14, 12, 12, 12])
	K.on_tap(card, func(): open_dm.emit())
	K.tour(card, "dm")
	return card

func _card(ch: Dictionary, row: Dictionary) -> Control:
	var th := Themes.get_theme(row.theme)
	var s := Rules.compute(ch)
	var spv = U.dg(ch, "identity").get("species")
	var sp := str(spv).replace(" (Variant)", "") if spv != null else ""  # none (a broken file): not "<null>"
	var cls := []
	for c in ch.get("classes", []):
		if c is Dictionary and c.get("name") != null:  # a class with no name (a broken file): left out, not "<null> 4"
			cls.append("%s %d" % [c.get("name"), int(U.num(c.get("level", 0)))])
	var stats := K.HB(4, [K.icon("heart", th.danger, 13), K.L("%d/%d" % [s.hitPoints.current, s.hitPoints.max], th.fn, 14, th.text), K.gap(0, 6),
		K.icon("shield", th.accent, 13), K.L(str(s.armorClass.total), th.fn, 14, th.text)])
	var info := K.VB(2, [K.L(row.name, th.fh, 19, th.text, HORIZONTAL_ALIGNMENT_LEFT, {"clip": true}),
		K.L(" · ".join([sp, " / ".join(cls)].filter(func(x): return x != "")), th.fb, 13, th.text2, HORIZONTAL_ALIGNMENT_LEFT, {"clip": true}), stats])
	var top := K.HB(14, [K.center_v(K.portrait(row.name, 56 * K.portrait_scale, th, Portraits.texture(str(ch.id)), str(ch.get("display", {}).get("frame", "")) if ch.get("display") is Dictionary else "")), K.expand(info), K.center_v(K.icon("chevron", th.accent, 16))])
	K.on_tap(top, func(): open_character.emit(ch))
	var body := K.VB(8, [top])
	var meta: Dictionary = ch.get("meta", {})
	if Refresh.can_refresh(ch):
		# The footer: when it was last checked, and Refresh.
		var on: bool = refreshing == str(ch.id)
		var when := "checking…" if on else "checked " + Refresh.ago(str(meta.get("checkedAt", meta.get("importedAt", ""))))
		var btn := K.HB(5, [K.center_v(K.icon("refresh", th.accent, 14)), K.L("Refresh", th.fb, 14, th.accent if not on else th.text2)])
		var tap := K.P({"fill": Color(0, 0, 0, 0), "radius": 8}, btn, [8, 4, 2, 4])
		K.on_tap(tap, _refresh.bind(ch))
		body.add_child(K.line(Color(th.text2, 0.2)))
		body.add_child(K.HB(6, [K.expand(K.center_v(K.L("D&D Beyond · " + when, th.fb, 12, th.text2, HORIZONTAL_ALIGNMENT_LEFT, {"clip": true}))), tap]))
	var card := K.P(th.card, body, [14, 12, 12, 8 if body.get_child_count() > 1 else 12])
	K.on_hold(card, _ask_remove.bind(ch, row.name))
	K.tour(card, "char")
	return card

# ---------- after an uninstall ----------

var _asked_files := false  # sent to Android's "All files access" switch: look again on coming back

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_IN and _asked_files:
		_asked_files = false
		# Later: the app is mid-way through adding its screens here (the emulator, 2026-12-14: a
		# redraw now failed and left the screen grey).
		rebuild.call_deferred()

# An empty list with copies an uninstall left in Documents (core/backup.gd): "Welcome back", once
# (the user's pick A, 2026-12-14: mockups/shots/app/backup-options.jpg). Android hides a former
# install's copies until All files access is on, so there it asks to look first.
func _welcome_back() -> Control:
	if Backup.asked():
		return null
	var hidden := Backup.blocked()
	var found: Array = [] if hidden else Backup.found(storage)
	var books: Array = [] if hidden else Backup.files_found()
	if not hidden and found.is_empty() and books.is_empty():
		return null
	var v := K.VB(8)
	var chars: Array = found.filter(func(x): return not x.dm)
	var dm: bool = found.any(func(x): return x.dm)
	if hidden:
		v.add_child(K.L("Had characters on this phone before?", t.fh, 20, t.accent, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
		v.add_child(K.L("An uninstall leaves a copy of each in Documents. Android hides it until \"All files access\" is on for Character Companion: the switch opens; turn it on and come back.", t.fb, 13, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	else:
		v.add_child(K.L("Welcome back", t.fh, 20, t.accent))
		var parts := []
		if chars.size():
			parts.append("1 character" if chars.size() == 1 else "%d characters" % chars.size())
		if dm:
			parts.append("the DM's maps")
		if books.size():
			parts.append("what you added from your rulebooks")
		var what: String = parts[-1] if parts.size() == 1 else ", ".join(parts.slice(0, -1)) + " and " + parts[-1]
		what = what[0].to_upper() + what.substr(1)
		v.add_child(K.L("%s from before %s on this device." % [what, "are" if chars.size() > 1 or parts.size() > 1 else "is"], t.fb, 15, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
		var faces := K.HB(6)
		for x in chars.slice(0, 5):
			var th: Dictionary = Themes.get_theme(str(x.ch.get("display", {}).get("theme", "obsidian")) if x.ch.get("display") is Dictionary else "obsidian")
			faces.add_child(K.portrait(x.name, 36, th, Backup.portrait(str(x.ch.id)), ""))
		if chars.size() > 5:
			faces.add_child(K.center_v(K.L("+%d" % (chars.size() - 5), t.fb, 14, t.text2)))
		if chars.size():
			v.add_child(faces)
		var last: int = (found.map(func(x): return int(x.saved)) + books.map(func(p): return Backup.file_saved(p))).max()
		v.add_child(K.L("Last saved " + Refresh.ago(Time.get_datetime_string_from_unix_time(last)), t.fb, 12, t.text2))
	var go := K.P({"fill": t.accent, "radius": 18}, K.L("Look for them" if hidden else "Bring them back", t.fb, 16, t.bg.fill2, HORIZONTAL_ALIGNMENT_CENTER), [14, 10, 14, 10])
	K.on_tap(go, func():
		if hidden:
			_asked_files = true
			if OS.request_permission(Backup.ALL_FILES):  # on already
				_asked_files = false
				rebuild()
		else:
			Backup.bring_back(storage, found)
			Backup.set_asked()
			rebuild())
	var fresh := K.P({"radius": 18, "border": t.accent, "bw": 1.5}, K.L("Start fresh", t.fb, 14, t.accent, HORIZONTAL_ALIGNMENT_CENTER), [14, 8, 14, 8])
	K.on_tap(fresh, func():
		Backup.set_asked()
		rebuild())
	v.add_child(go)
	v.add_child(fresh)
	return K.P({"fill": t.card.fill, "radius": 16, "border": t.accent, "bw": 1.5}, v, [16, 14, 16, 14])

# ---------- bottom sheets ----------

# A sheet sliding up from the bottom over a dimmed list; tap outside to close.
func _sheet(v: Control, tap_out := true) -> ColorRect:
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.03, 0.05, 0.6)
	K.full(dim)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	overlay.add_child(dim)
	if tap_out:
		K.on_tap(dim, dim.queue_free)
		load("res://ui/back_rule.gd").claim(dim, dim.queue_free)  # the phone's Back too
	# Taller than the screen (Settings on a phone): it scrolls. Its top used to be cut off, out of reach.
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.mouse_filter = Control.MOUSE_FILTER_PASS
	sc.follow_focus = true
	K.slim_scrollbar(sc, t)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(v)
	var card := K.P(t.sheet, sc, [20, 18, 20, 22])
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	var holder := MarginContainer.new()
	holder.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	holder.grow_vertical = Control.GROW_DIRECTION_BEGIN
	holder.add_theme_constant_override("margin_bottom", int(8 * K.S))
	for side in ["left", "right"]:
		holder.add_theme_constant_override("margin_" + side, K.sheet_side(size.x))
	holder.add_child(card)
	dim.add_child(holder)
	dim.set_meta("holder", holder)
	dim.set_meta("scroll", sc)
	v.minimum_size_changed.connect(_fit_sheet.bind(dim))
	_fit_sheet(dim)
	return dim

# Keeps an open sheet above the on-screen keyboard (phones; 0 on the laptop) and below the screen's top.
func _fit_sheet(dim: Control) -> void:
	var holder: MarginContainer = dim.get_meta("holder")
	var sc: ScrollContainer = dim.get_meta("scroll")
	if sc.get_child_count() == 0:
		return
	var low := int(K.keyboard(self) + 8 * K.S)
	if holder.get_theme_constant("margin_bottom") != low:
		holder.add_theme_constant_override("margin_bottom", low)
	var room := size.y - low - (30 + 18 + 22) * K.S  # under the status bar, less the card's own edges
	var high := maxf(80 * K.S, minf(room, ceilf((sc.get_child(0) as Control).get_combined_minimum_size().y)))
	if not is_equal_approx(sc.custom_minimum_size.y, high):
		sc.custom_minimum_size.y = high
	# A holder that was taller keeps its old edges when it shrinks: put back at the bottom, as tall as it is.
	var tall := holder.get_combined_minimum_size().y
	if not is_equal_approx(holder.size.y, tall) or not is_equal_approx(holder.offset_top, -tall):
		holder.offset_bottom = 0.0
		holder.offset_top = 0.0  # (the same number again would change nothing)
		holder.offset_top = -tall
	# The keyboard came or went: the box being typed in stays in sight.
	if not is_equal_approx(sc.size.y, float(sc.get_meta("was_high", sc.size.y))):
		var f := get_viewport().gui_get_focus_owner() if is_inside_tree() else null
		if f != null and sc.is_ancestor_of(f):
			sc.ensure_control_visible(f)
	sc.set_meta("was_high", sc.size.y)

func _process(_d: float) -> void:
	for dim in overlay.get_children():
		if dim.has_meta("holder") and not dim.is_queued_for_deletion():
			_fit_sheet(dim)

func _ask_remove(ch: Dictionary, name: String) -> void:
	var v := K.VB(12)
	v.add_child(K.L("Remove %s?" % name, t.fh, 21, t.text))
	v.add_child(K.L("The character leaves this list. A backup copy stays in the app's folder, and you can import the character again at any time.", t.fb, 13, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	var row := K.HB(10)
	v.add_child(row)
	var dim := _sheet(v)
	var keep := K.P(t.chip, K.L("Keep", t.fb, 17, t.text, HORIZONTAL_ALIGNMENT_CENTER), [0, 12, 0, 12])
	K.on_tap(keep, dim.queue_free)
	var rem := K.P({"fill": Color(t.danger, 0.16), "radius": 12, "border": Color(t.danger, 0.7), "bw": 1.2}, K.L("Remove", t.fb, 17, t.danger, HORIZONTAL_ALIGNMENT_CENTER), [0, 12, 0, 12])
	K.on_tap(rem, _remove.bind(str(ch.id)))
	row.add_child(K.expand(keep))
	row.add_child(K.expand(rem))

func _remove(id: String) -> void:
	storage.remove(id)
	rebuild()

# ---------- the agent settings ----------

func _agent_ready() -> bool:
	return AgentLink.set_up()

# The gear: the agent's setup, and Report a problem (the user's pick A, 2026-12-07).
# Settings' line when the copies for after an uninstall can't be written (Android: a folder an
# earlier install made, until All files access is on). Nothing when they can.
func _copies_row() -> Array:
	if not Backup.blocked() or Backup.writable():
		return []
	return [["file", "Copies for after an uninstall: off", "Android needs \"All files access\" to keep a copy of your characters in Documents. Tap: the switch opens; turn it on and come back.", func():
		_asked_files = true
		OS.request_permission(Backup.ALL_FILES)]]

# What you added from your rulebooks on an earlier install, when this one's book lacks it (core/backup.gd
# earlier_book): after "Start fresh" it was in a folder nobody looks in (the user's ok, 2026-12-22).
func _old_book_row() -> Array:
	var old := Backup.earlier_book()
	if old.is_empty():
		return []
	var names: Array = old.map(func(x): return str(x.e.name))
	var said := ", ".join(names.slice(0, 3)) + (" and %d more" % (names.size() - 3) if names.size() > 3 else "")
	return [["book", "From your rulebooks before", said + ". Added on an earlier install. Tap to put %s in your rulebooks." % ("it" if names.size() == 1 else "them"), func():
		Backup.bring_earlier()
		_gear_menu()]]

func _gear_menu() -> void:
	var v := K.VB(10, [K.L("Settings", t.fh, 22, t.text)])
	var dim := [null]  # a lambda keeps a copy of a plain variable, so a box it can see filled later
	var RollPad = load("res://ui/roll_pad.gd")
	var real: bool = RollPad.real_dice()
	var dice_flip := func():
		RollPad.set_real_dice(not RollPad.real_dice())
		_gear_menu()
	var Buzz = load("res://core/buzz.gd")
	var buzz_on: bool = Buzz.on()
	var buzz_flip := func():
		Buzz.set_on(not buzz_on)
		_gear_menu()
	var Rem = load("res://core/reminders.gd")
	var rem_on: bool = Rem.on()
	var rem_flip := func():
		Rem.set_on(not rem_on)
		_gear_menu()
	var Call = load("res://ui/turn_call.gd")
	var call_on: bool = Call.on()
	var call_flip := func():
		Call.set_on(not call_on)
		_gear_menu()
	var Sfx = load("res://core/sfx.gd")
	var sfx_on: bool = Sfx.on()
	var sfx_flip := func():
		Sfx.set_on(not sfx_on)
		if not sfx_on:
			Sfx.play(get_tree(), "turn")  # turned on: a sound, to hear how loud it is
		_gear_menu()
	var Hand = load("res://ui/dice_hand.gd")
	var d3: bool = Hand.wanted()
	var d3_flip := func():
		Hand.set_pref("dice3d", "off" if d3 else "on")
		_gear_menu()
	var tell: bool = Hand.tells()
	var tell_flip := func():
		Hand.set_pref("dice_tells", "off" if tell else "on")
		_gear_menu()
	var dice3d := [["d20", "3D dice: %s" % ("on" if d3 else "off"), ("They roll on the screen for every roll the app makes, yours and the table's. A tap skips to the number. For monsters' rolls the DM picks, in the map's View menu. Tap to turn them off, on this device." if d3 else "Tap to see the app's dice roll on this device."), d3_flip]]
	if d3:
		dice3d.append(["star", "Dice tells: %s" % ("on" if tell else "off"), ("A die glows as it rolls when it may be a 20. Tap to turn the glow off." if tell else "Tap to have a die glow as it rolls when it may be a 20."), tell_flip])
	for x in [["d20", "Dice: %s" % ("I roll real dice" if real else "the app rolls"), ("A number pad asks what your dice showed, for every roll. Tap for the app's dice." if real else "Tap if you roll your own dice: a number pad asks what they showed."), dice_flip]] + dice3d + [
			["buzz", "Buzz: %s" % ("on" if buzz_on else "off"), ("Two long: your turn. A tap: you're next. One: you're hit. Three quick: roll a save. While the app is open. Tap to turn it off." if buzz_on else "Tap to have the phone buzz on your turn, when you're next, when you're hit and when you're asked for a save."), buzz_flip],
			["Grappled", "Turn reminders: %s" % ("on" if rem_on else "off"), ("Held, charmed, frightened and the like: your name glows as your turn starts, and your turn's bar says what it means. Tap to turn them off." if rem_on else "Tap to be reminded as your turn starts when you're held, charmed, frightened and the like."), rem_flip],
			["sound", "Sounds: %s" % ("on" if sfx_on else "off"), ("Swords, arrows, spells, a natural 20 or 1, critical hits and your turn, on the device of whoever acted. Tap to turn them off." if sfx_on else "Tap to hear swords, arrows, spells, a natural 20 or 1, critical hits and your turn."), sfx_flip],
			["eye", "Your turn on screen: %s" % ("on" if call_on else "off"), ("For a muted device: the edges glow and big words say it's your turn, until you move the mouse, tap or type. Tap to turn it off." if call_on else "For a muted device: tap to have the edges glow and big words say it's your turn."), call_flip],
			["book", "Show me around", "A short tour of the app, for a player or the DM", func(): load("res://ui/tour.gd").welcome(get_tree(), t)],
			["gear", "Agent and API key", AgentPrefs.summary(), show_agent_setup], ["file", "Report a problem", "Send the app's log to the host, or save it to email", func(): report_requested.emit()]] + _copies_row() + _old_book_row():
		var ic: Control = K.glyph(x[0], t.accent, 18) if load("res://ui/icons.gd").ICONS.has(x[0]) else K.icon(x[0], t.accent, 18)
		var row := K.HB(12, [K.center_v(ic), K.expand(K.VB(0, [K.L(x[1], t.fb, 16, t.text), K.L(x[2], t.fb, 12, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})])), K.center_v(K.icon("chevron", t.text2, 14))])
		var rp := K.P(t.chip, row, [12, 10, 12, 10])
		var fn: Callable = x[3]
		K.on_tap(rp, func():
			dim[0].queue_free()
			fn.call())
		v.add_child(rp)
	var us := _update_box(true)
	if us != null:
		v.add_child(us)
	# Which build this is (the user, 2026-12-07: "which build was the laptop running?").
	var stamp = JSON.parse_string(FileAccess.get_file_as_string("res://build_stamp.json")) if FileAccess.file_exists("res://build_stamp.json") else null
	var build := K.L("Build " + (str(stamp.get("built", "?")) if stamp is Dictionary else "from the editor"), t.fb, 12, t.text2, HORIZONTAL_ALIGNMENT_CENTER)
	build.custom_minimum_size.y = 34 * K.S  # room for a finger: seven taps find the figures
	build.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	K.on_tap(build, _build_tapped.bind(build))
	build.mouse_default_cursor_shape = Control.CURSOR_ARROW  # (nothing gives it away)
	v.add_child(build)
	# A row flipped near the bottom stays in view: Settings is made again after each tap.
	var was := 0
	for d in overlay.get_children():
		if d.has_meta("settings"):
			was = d.get_meta("scroll").scroll_vertical
	dim[0] = _sheet(v)
	dim[0].set_meta("settings", true)
	if was > 0:
		for i in 3:  # its rows get their height over a frame or two
			await get_tree().process_frame
		if is_instance_valid(dim[0]):
			dim[0].get_meta("scroll").scroll_vertical = was

# The hidden 3D figures (a player's idea; the user's pick A, 2026-12-26,
# mockups/shots/app/figures-switch-options.jpg): seven quick taps on the build's date find them, and it
# counts the last three. Seven more hide them again. They're then the third choice in a 3D map's Table view.
const BUILD_TAPS := 7
var _taps := 0
var _tap_ms := 0

func _build_tapped(line: Control) -> void:
	var now := Time.get_ticks_msec()
	_taps = _taps + 1 if now - _tap_ms < 1500 else 1
	_tap_ms = now
	var left := BUILD_TAPS - _taps
	if left > 3:
		return
	if left > 0:
		_pill(line, "%d more tap%s…" % [left, "" if left == 1 else "s"])
		return
	_taps = 0
	var V3 := load("res://ui/map_view_3d.gd")
	var hide: bool = V3.figures_found()
	V3.pref_set("map_figures", "" if hide else "on")
	_pill(line, "The 3D figures are hidden again." if hide else "You found the 3D figures! They're in Table view, on a 3D map.", 5.0)

# A few words over the sheet, just above `line`; they go by themselves.
func _pill(line: Control, text: String, secs := 1.5) -> void:
	var old := overlay.find_child("Pill", false, false)
	if old != null:
		old.name = "PillGone"
		old.queue_free()
	var words := K.L(text, t.fb, 15, t.text, HORIZONTAL_ALIGNMENT_CENTER, {"wrap": true})
	words.custom_minimum_size.x = minf(size.x - 80 * K.S, t.fb.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, words.label_settings.font_size).x + 2)
	var p := K.P({"fill": Color(t.bg.fill2, 0.97), "radius": 18, "border": t.accent, "bw": 1.5}, words, [18, 9, 18, 9])
	p.name = "Pill"
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.add_child(p)
	p.reset_size()
	var at := line.get_global_rect()
	p.global_position = Vector2(at.get_center().x - p.size.x / 2.0, at.position.y - p.size.y - 8 * K.S)
	p.create_tween().tween_callback(p.queue_free).set_delay(secs)  # its own: goes with it

func _update_changed() -> void:
	if is_inside_tree():
		rebuild()
	for h in get_tree().get_nodes_in_group("cc_update_settings"):
		var p := h.get_parent()
		var i := h.get_index()
		h.queue_free()
		var nb := _update_box(true)
		if nb != null:
			p.add_child(nb)
			p.move_child(nb, i)

# A new version (the user's pick A + B, 2026-12-11: mockups/shots/app/update-check-options.jpg).
# The banner on the list (in_settings false): only when there's one, until Later or it's installed.
# Settings: always, with Check now. Android: Download → Open the folder → tap the file (DroidACP's way).
func _update_box(in_settings: bool) -> Control:
	var up = Update.get_up(get_tree())
	var st := str(up.status)
	if not in_settings and (not (st in ["new", "downloading", "downloaded"]) or (st in ["new", "downloaded"] and up.dismissed())):
		return null
	if in_settings and up.mine() == "":
		return null  # run from the editor: no build to compare
	var tag_when: String = up.when(str(up.latest.get("digits", "")))
	var mine_when: String = up.when(up.mine())
	var title := ""
	var sub := ""
	var btns := []
	match st:
		"new":
			title = "A new version is out"
			sub = "Build %s · yours is %s" % [tag_when, mine_when]
			if not in_settings:
				btns.append(_up_btn("Later", false, func(): up.later()))
			btns.append(_up_btn("Download", true, func(): up.download()))
		"downloading":
			title = "Downloading the new version…"
			sub = up.progress()
		"downloaded":
			title = "Downloaded: install it from the Download folder"
			sub = "Open the folder, then tap %s. The first time, Android asks to let Files install apps: allow it." % up.file_name()
			if not in_settings:
				btns.append(_up_btn("Later", false, func(): up.later()))
			btns.append(_up_btn("Open the folder", true, func():
				if not up.open_folder():
					load("res://ui/hit_card.gd").note(get_tree(), {}, "Open your Files app → Download → %s, and tap it." % up.file_name())))
		"checking":
			title = "Updates"
			sub = "Checking GitHub…"
		"error":
			title = "Updates"
			sub = str(up.said)
			if OS.get_name() == "Android" and up.latest.has("apk") and up.newer(str(up.latest.get("digits", "")), up.mine()):
				btns.append(_up_btn("Download in the browser", false, func(): up.browser()))
			btns.append(_up_btn("Check now", false, func(): up.check()))
		_:
			title = "Updates"
			sub = ("You have the newest version (build %s)." % mine_when) if st == "none" else "Build %s. Check GitHub for a newer one." % mine_when
			btns.append(_up_btn("Check now", false, func(): up.check()))
	if in_settings and st == "downloaded":
		btns.append(_up_btn("Check now", false, func(): up.check()))
	var sl := K.L(sub, t.fb, 12, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})
	var col := K.VB(6, [K.L(title, t.fb, 16, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}), sl])
	if st == "downloading":
		var tm := Timer.new()  # the MB so far, every half second
		tm.wait_time = 0.5
		tm.autostart = true
		tm.timeout.connect(func(): sl.text = up.progress())
		col.add_child(tm)
	if btns.size():
		var row := K.HB(8, [K.expand(K.gap(0))] + btns)
		col.add_child(row)
	var gold := not in_settings or st in ["new", "downloaded"]
	var box := K.P({"fill": Color(t.accent, 0.14) if gold else Color(t.bg.fill, 0.5), "radius": 14, "border": t.accent if gold else Color(t.text2, 0.3), "bw": 1.5}, col, [14, 10, 14, 10])
	if in_settings:
		box.add_to_group("cc_update_settings")  # redrawn in place as the check goes (_update_changed)
	return box

func _up_btn(text: String, main: bool, fn: Callable) -> Control:
	var b := K.P({"fill": t.accent if main else Color(t.text, 0.05), "radius": 12, "border": Color(t.accent, 0.6), "bw": 1.0},
		K.L(text, t.fb, 14, t.bg.fill2 if main else t.text, HORIZONTAL_ALIGNMENT_CENTER), [12, 6, 12, 6])
	b.mouse_filter = Control.MOUSE_FILTER_STOP
	K.on_tap(b, fn)
	return b

func show_agent_setup() -> void:
	var a = AgentSetup.new()
	a.t = t
	a.present = _sheet  # OpenRouter's sheet, over the settings
	var dim := _sheet(a)
	a.close_me.connect(dim.queue_free)
	a.changed.connect(func(): AgentLink.reset_all(get_tree()))
	dim.tree_exited.connect(func(): if is_inside_tree(): rebuild())

# ---------- the add sheet ----------

func show_add() -> void:
	var v := K.VB(12)
	v.add_child(K.L("Add a character", t.fh, 22, t.text))
	# Our own first (the user, 2026-12-21: "the very first night the players got the app, their very first
	# questions was 'how do i make a char?'"): ui/make_quick.gd.
	var mk := K.HB(12, [K.center_v(K.icon("star", t.accent, 22)), K.expand(K.VB(1, [K.L("Make a character", t.fh, 18, t.accent),
		K.L("Quick, or by a build. No D&D Beyond needed.", t.fb, 13, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})])), K.center_v(K.icon("chevron", t.accent, 15))])
	var mkp := K.P({"fill": Color(t.accent, 0.1), "radius": 14, "border": t.accent, "bw": 1.6}, mk, [14, 13, 14, 14])
	mkp.name = "MakeOne"
	K.on_tap(mkp, make_one)
	v.add_child(mkp)
	v.add_child(K.L("FROM D&D BEYOND", t.fb, 11, t.text2))
	link = LineEdit.new()
	link.placeholder_text = "dndbeyond.com/characters/…"
	_style_field(link)
	link.text_submitted.connect(func(_x): _on_import())
	v.add_child(link)
	v.add_child(K.L("Paste the character's link. It must be public: on D&D Beyond, Edit → Home → Character Privacy → Public.", t.fb, 12, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	var imp := K.HB(8, [K.center_v(K.icon("link", t.bg.fill2, 16)), K.L("Import", t.fb, 17, t.bg.fill2)])
	imp.alignment = BoxContainer.ALIGNMENT_CENTER
	var impb := K.P({"fill": t.accent, "fill2": Color(t.accent.darkened(0.12)), "radius": 12, "top_hi": Color(1, 1, 1, 0.2)}, imp, [0, 12, 0, 12])
	K.on_tap(impb, _on_import)
	v.add_child(impb)
	status = K.L("", t.fb, 13, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})
	status.visible = false
	v.add_child(status)
	v.add_child(K.gap(2))
	v.add_child(K.line(Color(t.accent, 0.3)))
	v.add_child(K.L("OR", t.fb, 11, t.text2))
	# The sample stays on the computer that builds the app (samples/ is never published), so a public
	# build has no "Try the sample" until our own examples exist.
	var ways := [["file", "Open a file", "D&D Beyond's character sheet PDF, or a .json you saved", _on_file]]
	if FileAccess.file_exists(SAMPLE):
		ways.append(["star", "Try the sample", "Tamsin Vale, Warlock 4", _on_sample])
	for x in ways:
		var row := K.HB(12, [K.center_v(K.icon(x[0], t.accent, 18)), K.expand(K.VB(0, [K.L(x[1], t.fb, 16, t.text), K.L(x[2], t.fb, 12, t.text2)])), K.center_v(K.icon("chevron", t.text2, 14))])
		var rp := K.P(t.chip, row, [12, 10, 12, 10])
		K.on_tap(rp, x[3])
		v.add_child(rp)
	_sheet(v)

# Our own character creator, over the whole list. The rules' year starts as most of the characters here
# (none yet: 2014, as the table plays).
func make_one() -> void:
	for c in overlay.get_children():
		c.queue_free()
	var n := 0
	for row in storage.list():
		n += 1 if str(row.rules) == "2024" else -1
	var mq: Control = load("res://ui/make_quick.gd").new().setup(t, "2024" if n > 0 else "2014")
	mq.page = "how"
	mq.asks_how = true
	mq.made.connect(_add)
	mq.import_one.connect(func():
		mq.queue_free()
		show_add())
	mq.open_file.connect(func():
		mq.queue_free()
		_on_file())
	overlay.add_child(mq)

func _style_field(le: LineEdit) -> void:
	K.field(le, t)

func _say(msg: String, bad := false) -> void:
	if is_instance_valid(status):
		status.visible = msg != ""
		status.text = msg
		status.label_settings.font_color = t.danger if bad else t.text2

func _on_import() -> void:
	if busy:
		return
	if Fetch.parse_id(link.text) == "":
		_say("That isn't a D&D Beyond character link. It looks like dndbeyond.com/characters/12345678.", true)
		return
	busy = true
	_say("Downloading from D&D Beyond…")
	fetcher.fetch(link.text)

func _on_fetched(ch: Dictionary, err: String) -> void:
	busy = false
	if refreshing != "":
		_refreshed(ch, err)
		return
	if err != "":
		_say(err, true)
		return
	_add(ch)

# ---------- refresh from D&D Beyond ----------

# From the sheet's menu: refresh once the list is ready.
# Closing the result sheet goes back to the character's sheet.
var back_to := ""

func refresh_later(ch: Dictionary) -> void:
	back_to = str(ch.id)
	(func(): _refresh(ch)).call_deferred()

func _close_result(dim: Control) -> void:
	dim.queue_free()
	if back_to != "":
		var c = storage.get_character(back_to)
		back_to = ""
		if c != null:
			open_character.emit(c)

func _refresh(ch: Dictionary) -> void:
	if busy:
		return
	busy = true
	refreshing = str(ch.id)
	rebuild()
	fetcher.fetch(source_id(ch))

func _refreshed(new: Dictionary, err: String) -> void:
	var id := refreshing
	refreshing = ""
	var old = storage.get_character(id)
	var net = _seated(id)
	if net != null and old != null:
		old = (net.ch as Dictionary).duplicate(true)  # at a table: its copy is the newest
	if err != "" or old == null:
		rebuild()
		_message("Couldn't refresh", err if err != "" else "The character is no longer in the list.", false)
		return
	_update(old, new)

# Save the new download over the old, keeping the play state, and say what changed.
func _update(old: Dictionary, new: Dictionary) -> void:
	var merged := Refresh.merge(old, new)
	merged.meta["checkedAt"] = Time.get_datetime_string_from_system(true) + "Z"
	var diff := Refresh.changes(old, merged)
	var err = storage.save(merged)
	_get_portrait(merged, old)
	rebuild()
	if err != OK:
		_message("Couldn't save", "The update couldn't be saved (error %d)." % err, false)
		return
	# At a table as this character: the table's copy becomes the refreshed one, in place, so the
	# sheet, the map and the DM's view have it (Duet, 2026-12-17: the old copy was saved back over
	# the refresh on the next hit point tap).
	var net = _seated(str(merged.get("id", "")))
	if net != null:
		net.ch.clear()
		net.ch.merge(merged.duplicate(true))
	var name := str(merged.get("identity", {}).get("name", "?"))
	var v := K.VB(10)
	var title := "%s was updated" % name if diff.size() else "%s is up to date" % name
	v.add_child(K.HB(8, [K.expand(K.L(title, t.fh, 20, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})), K.center_v(K.icon("check", t.success, 18))]))
	v.add_child(K.L("From D&D Beyond, just now" if diff.size() else "Nothing changed on D&D Beyond.", t.fb, 13, t.text2))
	if diff.size():
		v.add_child(K.line(Color(t.accent, 0.35)))
		for r in diff:
			v.add_child(K.HB(10, [K.L(r[0], t.fb, 15, t.text2), K.expand(K.L(r[1], t.fn, 15, t.text, HORIZONTAL_ALIGNMENT_RIGHT, {"wrap": true}))]))
		v.add_child(K.line(Color(t.text2, 0.2)))
		var s := Rules.compute(merged)
		v.add_child(K.L("Kept from this app: hit points (%d of %d), spell slots and uses spent, hit dice." % [s.hitPoints.current, s.hitPoints.max], t.fb, 13, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	_done_button(v)

# The table this character sits at (core/table_net.gd), or null.
func _seated(id: String):
	var net = get_tree().root.get_node_or_null("TableNet") if is_inside_tree() else null
	if net != null and str(net.role) != "" and net.ch is Dictionary and id != "" and str(net.ch.get("id", "")) == id:
		return net
	return null

# The D&D Beyond id as digits. A saved file reads numbers back as floats (29030658.0).
static func source_id(ch: Dictionary) -> String:
	var v = ch.get("meta", {}).get("sourceId") if ch.get("meta") is Dictionary else null
	if v is float or v is int:
		return str(int(v))
	return str(v) if v != null else ""

# Download the character's picture when there's none yet, or its link changed.
func _get_portrait(ch: Dictionary, old: Dictionary) -> void:
	var url := avatar_url(ch)
	# The player chose their own picture or the initials: leave it alone.
	if url == "" or str(ch.get("display", {}).get("portrait", "")) in ["own", "initials"]:
		return
	if Portraits.texture(str(ch.id)) == null or url != avatar_url(old):
		portraits.fetch(str(ch.id), url)

func _portrait_done(_id: String, ok: bool) -> void:
	if ok and is_inside_tree():
		rebuild()

static func avatar_url(ch: Dictionary) -> String:
	var u = ch.get("identity", {}).get("avatarUrl") if ch.get("identity") is Dictionary else null
	return str(u) if u != null else ""

func _message(title: String, text: String, good: bool) -> void:
	var v := K.VB(10, [K.L(title, t.fh, 20, t.text), K.L(text, t.fb, 14, t.text2 if good else t.danger, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})])
	_done_button(v)

# Done at the bottom and a close ✕ at the top right; the sheet stays until one is tapped.
func _done_button(v: VBoxContainer) -> void:
	var done := K.P(t.roll_btn, K.L("Done", t.fb, 17, t.text, HORIZONTAL_ALIGNMENT_CENTER), [0, 12, 0, 12])
	v.add_child(done)
	var dim := _sheet(v, false)
	K.on_tap(done, _close_result.bind(dim))
	load("res://ui/back_rule.gd").claim(dim, _close_result.bind(dim))  # the phone's Back is Done
	var x := K.P({"fill": Color(t.text2, 0.12), "radius": 16}, K.icon("close", t.text2, 14), [9, 9, 9, 9])
	K.on_tap(x, _close_result.bind(dim))
	var top := v.get_child(0)
	var at := top.get_index()
	v.remove_child(top)
	if top is HBoxContainer:
		top.add_child(K.center_v(x))
		v.add_child(top)
	else:
		top.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		v.add_child(K.HB(8, [top, K.center_v(x)]))
	v.move_child(v.get_child(v.get_child_count() - 1), at)

func _on_sample() -> void:
	var ch = JSON.parse_string(FileAccess.get_file_as_string(SAMPLE))
	if ch is Dictionary:
		ch.meta["sample"] = true  # no Refresh footer: it isn't the player's own character
		_add(ch)
	else:
		_say("The sample is missing from this build.", true)

func _on_file() -> void:
	var fd := FileDialog.new()
	fd.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	fd.access = FileDialog.ACCESS_FILESYSTEM
	fd.use_native_dialog = true
	fd.filters = PackedStringArray(["*.pdf, *.json ; Character files"])
	fd.title = "Open a character file"
	add_child(fd)
	fd.file_selected.connect(_on_file_chosen.bind(fd))
	fd.canceled.connect(fd.queue_free)
	fd.popup_centered_ratio(0.9)

func _on_file_chosen(path: String, fd: Node) -> void:
	fd.queue_free()
	# Read beside the screen, not in its way: a PDF takes a second or two on a phone (Android's
	# picker gives a content:// link, so the name may not say it's a PDF).
	_say("Reading the file…")
	var th := Thread.new()
	th.start(read_character_file.bind(path))
	while th.is_alive():
		await get_tree().process_frame
	var result: Dictionary = th.wait_to_finish()
	_say("")
	if result.error != "":
		_say(result.error, true)
	else:
		_add(result.character)

# A file is our own format, a D&D Beyond character JSON, or D&D Beyond's character sheet PDF
# (read right here: core/pdf_text.gd, then core/import_pdf.gd); JSON and PDF are converted.
static func read_character_file(path: String) -> Dictionary:
	var bytes := FileAccess.get_file_as_bytes(path)
	if bytes.is_empty():
		return {"error": "Couldn't read that file.", "character": {}}
	if PdfText.Doc.find_in(bytes.slice(0, 1024), "%PDF", 0) >= 0:
		return read_pdf(bytes, path.uri_decode().get_file())
	var text := bytes.get_string_from_utf8()
	var json := JSON.new()
	var obj = json.data if json.parse(text) == OK else null
	if obj is Dictionary and obj.get("format") == "dndv-character":
		return {"error": "", "character": obj}
	if ImportDDB.is_ddb(obj):
		return {"error": "", "character": ImportDDB.convert(obj)}
	return {"error": "That file isn't a character (neither ours nor D&D Beyond's).", "character": {}}

# D&D Beyond's PDF -> a character. Its id comes from D&D Beyond's number in the file's name
# (Name_123456789.pdf -> pdf-123456789), so a newer PDF of the same character updates it.
static func read_pdf(bytes: PackedByteArray, file_name: String) -> Dictionary:
	var t0 := Time.get_ticks_msec()
	var pdf := PdfText.read(bytes)
	print("PDF read in %d ms: %s" % [Time.get_ticks_msec() - t0, pdf.error if pdf.error != "" else "%d pages" % pdf.pages.size()])
	if pdf.error != "":
		return {"error": pdf.error, "character": {}}
	var idm := RegEx.create_from_string("_(\\d{5,})\\.pdf$").search(file_name)
	var res := ImportPDF.convert(pdf.pages, {"id": idm.get_string(1) if idm != null else "", "file": file_name})
	if res.error != "":
		return {"error": res.error, "character": {}}
	return {"error": "", "character": res.character}

func _add(ch: Dictionary) -> void:
	# Already in the list: the same as a refresh, so play tracked here is kept.
	var old = storage.get_character(str(ch.get("id", "")))
	if old != null:
		for c in overlay.get_children():
			c.queue_free()
		_update(old, ch)
		return
	# No picture came with it (a PDF, a D&D Beyond sheet without one): the sheet asks once whether
	# to set one for the token (the user's pick A, 2026-12-09; ui/sheet.gd _ask_picture).
	var idn = ch.get("identity")
	if Portraits.texture(str(ch.get("id", ""))) == null and not (idn is Dictionary and str(idn.get("avatarUrl", "") if idn.get("avatarUrl") != null else "") != "") and not load("res://core/table_net.gd").is_dm_profile(ch):
		if not (ch.get("display") is Dictionary):
			ch["display"] = {}
		ch.display["askPicture"] = true
	var err = storage.save(ch)
	if err != OK:
		_say("Couldn't save the character (error %d)." % err, true)
		return
	_get_portrait(ch, {})
	open_character.emit(storage.get_character(ch.id))
