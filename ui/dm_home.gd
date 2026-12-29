# The DM's screen (the user's pick A, 2026-12-07: mockups/shots/app/dm-button-options.png): opened
# from the "Run the game (DM)" card on the character list. A DM profile, not a character: a name at
# the table and maps, no sheet and no token. Host a table as the DM, or join one as the DM (the host
# taps "Let in as DM"). The maps are the DM's own, plus copies of the ones on this device's
# characters (their monsters, not the players' tokens), kept in user://dm.json.
extends Control

signal back_requested

const K := preload("res://ui/kit.gd")
const Themes := preload("res://ui/themes.gd")
const MapView := preload("res://ui/map_view.gd")
const MapPhoto := preload("res://ui/map_photo.gd")
const MP := preload("res://core/map_photo.gd")
const TableNet := preload("res://core/table_net.gd")
const Monsters := preload("res://core/monsters.gd")
const DmCard := preload("res://ui/dm_card.gd")
const DmAsk := preload("res://ui/dm_ask.gd")

static var PATH := "user://dm.json"  # tests use their own

var storage
var phone := false
var t: Dictionary
var dm: Dictionary  # {"id": "dm", "kind": "dm", "identity": {"name"}, "maps": [...]}
var mv: Control

func setup(store) -> Control:
	storage = store
	return self

static func load_profile() -> Dictionary:
	var d = JSON.parse_string(FileAccess.get_file_as_string(PATH)) if FileAccess.file_exists(PATH) else null
	if not (d is Dictionary):
		d = {}
	d["id"] = "dm"
	d["kind"] = "dm"
	if not (d.get("identity") is Dictionary):
		d["identity"] = {"name": "Dungeon Master"}
	if not (d.get("maps") is Array):
		d["maps"] = []
	for r in d.maps:  # the DM has no token of their own (an older + Token made one)
		if r is Dictionary and r.get("tokens") is Array:
			r["tokens"] = (r.tokens as Array).filter(func(tk): return not (tk is Dictionary and tk.get("me", false)))
	return d

func _save() -> void:
	var f := FileAccess.open(PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(dm, "\t"))
		f.close()
		if PATH == "user://dm.json":
			load("res://core/backup.gd").keep(dm)  # the maps list, for after an uninstall

# The maps of this device's characters: copies, with their monsters only (no players' tokens).
# A copy follows its character's map when that changes, until the DM changes the copy (the user,
# 2026-12-07). A map the DM took off their list stays off.
func _gather_maps() -> void:
	if storage == null:
		return
	var have := {}
	for r in dm.maps:
		if r is Dictionary:
			have[MP.map_file(r)] = r
	var removed: Array = dm.get("maps_removed", []) if dm.get("maps_removed") is Array else []
	for row in storage.list():
		var c = storage.get_character(row.id)
		if not (c is Dictionary):
			continue
		for r in c.get("maps", []):
			var file := MP.map_file(r) if r is Dictionary else ""
			if file == "" or r.has("table") or file in removed or not FileAccess.file_exists(str(r.get("map", ""))):
				continue
			var x: Dictionary = have.get(file, {})
			var edited := str(r.get("edited", r.get("at", "")))
			if not x.is_empty():
				var mine_since: bool = str(x.get("edited", "")) > str(x.get("copied", ""))
				if str(x.get("from", "")) != str(c.get("id", "")) or mine_since or edited <= str(x.get("copied", "")):
					continue
				dm.maps.erase(x)
			x = r.duplicate(true)
			x["tokens"] = (x.get("tokens", []) as Array).filter(func(tk): return tk is Dictionary and str(tk.get("owner", "")) == "" and not tk.get("me", false))
			x["from"] = str(c.get("id", ""))
			x["copied"] = edited
			x["edited"] = edited
			dm.maps.append(x)
			have[file] = x
	dm.maps.sort_custom(func(a, b): return str(a.get("at", "")) > str(b.get("at", "")))
	_save()

func _ready() -> void:
	add_to_group("cc_dm_home")  # ui/opp_card.gd to_map
	K.full(self)
	dm = load_profile()
	var net = TableNet.running(get_tree())
	if net == null or not net.testing():
		# The app was closed in the middle of a play test: its party goes, and its maps are as they were before
		# it, before the DM sees them (_gather_maps saves it).
		for r in dm.maps:
			if r is Dictionary:
				TableNet.sweep_testers(r)
	_use_theme(dm_theme(dm))
	_gather_maps()
	if net != null and net.role != "" and TableNet.is_dm_profile(net.ch):
		dm = net.ch  # at a table as the DM already: straight to the map
		_open_map()
	elif (net == null or str(net.role) == "") and not TableNet.seat_for(dm).is_empty():
		# Back after the app restarted mid-game: to that table by itself (core/table_net.gd rejoin),
		# on the map as Back to the table is.
		TableNet.get_net(get_tree()).rejoin(dm, _save)
		_open_map()
	else:
		_home()

# The DM's theme (the DM screen's Theme: Obsidian or one of the DM's own), kept in the profile
# as a character keeps its own (display.theme), so the table's cards read it the same way.
static func dm_theme(p: Dictionary) -> String:
	var d = p.get("display")
	var id := str(d.get("theme", "obsidian")) if d is Dictionary else "obsidian"
	return id if id in Themes.DM_IDS else "obsidian"

func _use_theme(id: String) -> void:
	t = Themes.get_theme(id)
	if is_inside_tree():
		get_tree().call_group("cc_turn_ui", "apply_theme", id)
		get_tree().call_group("cc_banner", "apply_theme", id)

func _set_dm_theme(id: String, menu: Control) -> void:
	menu.queue_free()
	if not (dm.get("display") is Dictionary):
		dm["display"] = {}
	dm.display["theme"] = id
	_save()
	_use_theme(id)
	_home()

# The DM's themes, as the character's art menu shows its own: four colour swatches, the name, a tick.
func _theme_menu() -> void:
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.03, 0.05, 0.55)
	K.full(dim)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	var v := K.VB(8, [K.L("Theme for the DM screen", t.fh, 20, t.text)])
	for id in Themes.DM_IDS:
		var th: Dictionary = Themes.get_theme(id)
		var sw := K.HB(4)
		for c in [th.bg.fill, th.card.fill, th.accent, th.text]:
			sw.add_child(K.P({"fill": c, "radius": 7, "border": Color(t.text2, 0.4), "bw": 1.0}, K.gap(14, 14), 0))
		var on: bool = id == t.id
		var rowc := K.HB(12, [sw, K.expand(K.L(th.name, th.fh, 17, t.text)), K.icon("check" if on else "none", t.accent, 18)])
		var row := K.P({"fill": Color(t.accent, 0.12 if on else 0.0), "radius": 10, "border": Color(t.accent, 0.5 if on else 0.15), "bw": 1.0}, rowc, [10, 8, 10, 8])
		row.mouse_filter = Control.MOUSE_FILTER_STOP
		K.on_tap(row, _set_dm_theme.bind(id, dim))
		v.add_child(row)
	var card := K.P(t.sheet, v, [18, 14, 18, 16])
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	var holder := MarginContainer.new()
	holder.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	holder.grow_vertical = Control.GROW_DIRECTION_BEGIN
	holder.add_theme_constant_override("margin_left", K.sheet_side(size.x))
	holder.add_theme_constant_override("margin_right", K.sheet_side(size.x))
	holder.add_theme_constant_override("margin_bottom", int(8 * K.S))
	holder.add_child(card)
	dim.add_child(holder)
	K.on_tap(dim, dim.queue_free)
	load("res://ui/back_rule.gd").claim(dim, dim.queue_free)  # the phone's Back too
	add_child(dim)
	for tu in get_tree().get_nodes_in_group("cc_turn_ui"):  # above a fight's turn order, which lay over two of them
		var over: float = get_global_rect().end.y - tu.covered_top(get_global_rect())
		if over > 0:
			holder.add_theme_constant_override("margin_bottom", int(over + 8 * K.S))

func _clear() -> void:
	for c in get_children():
		c.queue_free()
	mv = null

func _home() -> void:
	_clear()
	add_child(K.background(t))
	var m := MarginContainer.new()
	K.full(m)
	for side in ["left", "right"]:
		m.add_theme_constant_override("margin_" + side, int(16 * K.S))
	m.add_theme_constant_override("margin_top", int(30 * K.S))
	m.add_theme_constant_override("margin_bottom", int(16 * K.S))
	add_child(m)
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	K.slim_scrollbar(sc, t)
	m.add_child(sc)
	var col := K.VB(12)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var cc := CenterContainer.new()
	cc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.custom_minimum_size.x = minf(520.0 * K.S, maxf(200.0, size.x - 32 * K.S))
	cc.add_child(col)
	sc.add_child(cc)
	var back := K.HB(10, [K.center_v(K.L("‹", t.fb, 30, t.accent)), K.L("Run the game", t.fh, 26, t.accent)])
	K.on_tap(back, func(): back_requested.emit())
	col.add_child(back)
	col.add_child(K.L("Your name at the table", t.fb, 13, t.text2))
	var name := K.field(LineEdit.new(), t)
	name.text = TableNet.char_name(dm)
	name.add_theme_font_override("font", t.fb)
	name.add_theme_font_size_override("font_size", int(18 * K.S))
	name.custom_minimum_size.y = 44 * K.S
	name.text_changed.connect(func(x: String):
		dm.identity["name"] = x.strip_edges() if x.strip_edges() != "" else "Dungeon Master"
		_save())
	col.add_child(name)
	col.add_child(_row("Theme", str(t.name), _theme_menu))
	var n: int = dm.maps.filter(func(r): return r is Dictionary and FileAccess.file_exists(str(r.get("map", "")))).size()
	col.add_child(K.tour(_row("Maps", "%d map%s on this device" % [n, "" if n == 1 else "s"], _open_map), "dm_maps"))
	var mine: int = Monsters.all().keys().filter(func(k): return Monsters._mine.has(k)).size()
	col.add_child(_row("Monsters", "%d in the app%s" % [Monsters.all().size() - mine, (" · %d of yours" % mine) if mine else (" · yours need file access: tap" if Monsters.blocked() else "")], _monsters))
	var rules := _row("House rules", load("res://core/house.gd").short(TableNet.get_net(get_tree())), _house_rules)
	rules.name = "HomeHouseRules"
	col.add_child(rules)
	col.add_child(_row("Ask the wizard", "rules, monsters, the party's sheets, a name in a hurry", _ask_page))
	col.add_child(K.gap(8))
	var net0 = TableNet.running(get_tree())
	if net0 != null and net0.role != "" and TableNet.is_dm_profile(net0.ch):
		var back_in := _big("Back to the table", str(net0.status) if net0.role == "guest" else "Hosting " + str(net0.table_name), true)
		K.on_tap(back_in, _open_map)
		col.add_child(back_in)
		return
	# One way in, named as everywhere else (the UI audit's #13 C, 2026-12-20): the map opens with the
	# table's card, Host this table at its top and the tables on this Wi-Fi to join as the DM.
	var play := _big("Play together", "host this table, or join one as the DM", true)
	play.name = "PlayTogether"
	K.on_tap(play, _join)
	col.add_child(play)
	var net = TableNet.running(get_tree())
	if net != null and str(net.status) != "" and net.role == "":
		col.add_child(K.L(str(net.status), t.fb, 13, t.danger, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))

func _row(title: String, sub: String, fn: Callable) -> Control:
	var r := K.HB(10, [K.expand(K.VB(2, [K.L(title, t.fb, 17, t.text), K.L(sub, t.fb, 13, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})]))])
	if fn.is_valid():
		r.add_child(K.center_v(K.icon("chevron", t.accent, 16)))
	var p := K.P(t.card, r, [14, 10, 14, 10])  # the theme's card: its grain, stitching, edge
	if fn.is_valid():
		K.on_tap(p, fn)
	return p

func _big(title: String, sub: String, gold: bool) -> Control:
	var v := K.VB(2, [K.L(title, t.fb, 19, t.bg.fill2 if gold else t.accent, HORIZONTAL_ALIGNMENT_CENTER),
		K.L(sub, t.fb, 13, Color(t.bg.fill2, 0.75) if gold else t.text2, HORIZONTAL_ALIGNMENT_CENTER)])
	return K.P({"fill": t.accent if gold else t.bg.fill2, "radius": 16, "border": t.accent, "bw": 2.0}, v, [14, 12, 14, 12])

# The House rules window, with no table running too (the user asked where it was, 2026-12-22: it was only in
# the table's menu). What's set here is this device's, and goes along to a table where this DM runs the game.
func _house_rules() -> void:
	var w: Control = load("res://ui/house_rules.gd").open(get_tree(), t, TableNet.get_net(get_tree()))
	w.tree_exited.connect(func():
		if is_inside_tree() and mv == null and find_child("HomeHouseRules", true, false) != null:
			_home.call_deferred())  # its line says what's on now

func _host() -> void:
	var net = TableNet.get_net(get_tree())
	var err: String = net.host(dm, _save)
	if err != "":
		net.status = err
		_home()
		return
	_open_map()

func _join() -> void:
	_open_map()
	mv.call_deferred("_table_menu")  # the tables on this Wi-Fi, to join as the DM

# The map, when this screen shows its first page or the wizard's (an attack to roll: ui/opp_card.gd).
func to_map() -> void:
	if not is_instance_valid(mv):
		_open_map()

func _open_map() -> void:
	_clear()
	add_child(K.background(t))
	mv = MapView.new().setup(dm, t)
	mv.on_save = _save
	mv.on_back = _home
	mv.on_new = _map_photo
	mv.phone = phone
	K.full(mv)
	add_child(mv)
	add_child(DmAsk.new().setup(self, mv))  # the wizard: Ask in the bar, its hat on the map
	load("res://ui/tour.gd").opened(get_tree(), "dm_map", t)  # the intro tour, when it waits for the map

# The wizard's chat on a page of its own (ui/dm_ask.gd); its × comes back here.
func _ask_page() -> void:
	_clear()
	add_child(K.background(t))
	add_child(DmAsk.new().setup(self))

func _map_photo() -> void:
	var mp: Control = MapPhoto.new().setup(dm, t)
	mp.saved.connect(func(_rec: Dictionary):
		_save()
		if is_instance_valid(mv):
			mv.refresh()
		load("res://ui/tour.gd").opened(get_tree(), "dm_map", t))  # the first map: the tour's map part, if it waits
	var root: Node = get_tree().current_scene if get_tree().current_scene != null else self
	root.add_child(mp)

# The monsters + Token offers: the app's and the DM's own (theirs marked), with Reload for after
# editing monsters.json (the user, 2026-12-07).
var _asked := false  # sent to Android's "All files access" switch: reload on coming back

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_IN and _asked:
		_asked = false
		Monsters.forget()
		load("res://core/in_app.gd").forget()  # in_app.json sits beside monsters.json
		MapView._art_cache.clear()
		_monsters.call_deferred()  # later: a redraw while this notification goes round fails (the list's did, 2026-12-14)

func _monsters() -> void:
	_clear()
	add_child(K.background(t))
	var m := MarginContainer.new()
	K.full(m)
	for side in ["left", "right"]:
		m.add_theme_constant_override("margin_" + side, int(16 * K.S))
	m.add_theme_constant_override("margin_top", int(30 * K.S))
	m.add_theme_constant_override("margin_bottom", int(16 * K.S))
	add_child(m)
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	K.slim_scrollbar(sc, t)
	m.add_child(sc)
	var col := K.VB(8)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(col)
	var back := K.HB(10, [K.center_v(K.L("‹", t.fb, 30, t.accent)), K.L("Monsters", t.fh, 26, t.accent)])
	K.on_tap(back, _home)
	var reload := K.P({"fill": t.bg.fill2, "radius": 16, "border": Color(t.accent, 0.5), "bw": 1.0},
		K.HB(6, [K.center_v(K.icon("refresh", t.accent, 14)), K.L("Reload", t.fb, 14, t.accent)]), [12, 6, 12, 6])
	K.on_tap(reload, func():
		Monsters.forget()
		load("res://core/in_app.gd").forget()  # in_app.json sits beside monsters.json
		MapView._art_cache.clear()
		_monsters())
	col.add_child(K.HB(10, [K.expand(back), K.center_v(reload)]))
	if Monsters.blocked():
		var allow := K.P({"fill": t.accent, "radius": 16}, K.L("Allow reading your monsters file", t.fb, 15, t.bg.fill2, HORIZONTAL_ALIGNMENT_CENTER), [14, 10, 14, 10])
		K.on_tap(allow, func():
			_asked = true
			OS.request_permission(Monsters.ALL_FILES))
		col.add_child(allow)
		col.add_child(K.L("Android shows the pictures but hides monsters.json until \"All files access\" is on for Character Companion. The switch opens; turn it on and come back.", t.fb, 13, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	col.add_child(K.L("Add your own in Documents/CharacterCompanion/Monsters: monsters.json (the same shape as the app's, a stat block per name; put one in a \"2014\" or \"2024\" section and it shows only at a table of that year) and a picture named after each, like owlbear-chief.png. An in_app.json there says what a spell does in the app (Misty Step: teleport 30 ft). Then Reload.", t.fb, 13, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	var keys: Array = Monsters.keys(MapView.MONSTERS + MapView.BEASTS)
	keys.sort_custom(func(a, b): return MapView.monster_name(a) < MapView.monster_name(b))
	for key in keys:
		var st: Dictionary = Monsters.stats(key)
		var sub := "%s %s · CR %s" % [str(st.get("size", "")), str(st.get("type", "")), DmCard.cr_text(st.get("cr", 0))] if not st.is_empty() else "no stat block"
		var info := K.VB(0, [K.L(MapView.monster_name(key), t.fb, 16, t.text), K.L(sub, t.fb, 12, t.text2)])
		var kids := [K.center_v(K.framed(MapView.monster_pic(key), 40, "circle", t) if MapView.monster_pic(key) != null else K.portrait(MapView.monster_name(key), 40, t, null, "")), K.expand(info)]
		if Monsters._mine.has(key):
			kids.append(K.center_v(K.P({"fill": Color(t.accent, 0.85), "radius": 10}, K.L("yours", t.fb, 11, t.bg.fill2), [8, 2, 8, 2])))
		col.add_child(K.P({"fill": Color(t.bg.fill2, 0.6), "radius": 10}, K.HB(10, kids), [10, 6, 10, 6]))
