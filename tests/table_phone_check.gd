# Play together with the phone held upright (ui/table_button.gd, ui/table_map.gd), two devices on
# one computer: the guest's sheet shows Join; a tap opens the tables found, a tap on the table's
# Join asks to come in; let in, the card closes and the button turns to ● Map; Map opens the map
# with the tokens; the host moves a goblin and the open map follows it (the zoom kept); tapping my
# token then a square moves it, and the host keeps it there; a long
# press on Map asks "Leave …?" (and isn't also a tap); Leave leaves, the Map screen goes, the
# button says Join again, and the host sees one player.
# Always with CC_TABLE_PORTS=300 (its own ports: never a real table) and CC_TABLE_CFG=<dir>/{h,g}.cfg.
#   CC_TABLE_ID=aaaa godot --headless --path app -s res://tests/table_phone_check.gd -- host /tmp/dir &
#   CC_TABLE_ID=cccc CC_TABLE_ASK=127.0.0.1 godot --headless --path app -s res://tests/table_phone_check.gd -- guest /tmp/dir
# The guest prints PASS/FAIL lines; the host stops by itself when the guest has left (or after 60 s).
extends SceneTree

const Net := preload("res://core/table_net.gd")
const Sheet := preload("res://ui/sheet.gd")
const TableButton := preload("res://ui/table_button.gd")
const TableMap := preload("res://ui/table_map.gd")

var _fails := 0

func _initialize() -> void:
	_run.call_deferred()

func ok(what: String, good: bool, got = "") -> void:
	print(("PASS " if good else "FAIL ") + what + ("" if good else "  got: " + str(got)))
	if not good:
		_fails += 1

func _wait(cond: Callable, ms: int) -> bool:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < ms:
		if cond.call():
			return true
		await process_frame
	return cond.call()

func _sample_char(id: String, name: String) -> Dictionary:
	var ch: Dictionary = JSON.parse_string(JSON.stringify(load("res://tests/test_char.gd").load_char()))
	ch.merge({"id": id, "identity": {"name": name}}, true)
	return ch

func _find_all(n: Node, cond: Callable, out: Array) -> Array:
	if cond.call(n):
		out.append(n)
	for c in n.get_children():
		_find_all(c, cond, out)
	return out

func _labels(n: Node, text: String) -> Array:
	return _find_all(n, func(x): return x is Label and x.text == text and x.is_visible_in_tree() and not x.is_queued_for_deletion(), [])

# A finger's press and release on a control (K.on_tap and K.on_hold listen to gui_input).
func _press(c: Control, down: bool) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = down
	ev.position = Vector2(4, 4)
	ev.global_position = c.global_position + Vector2(4, 4)
	c.gui_input.emit(ev)

func _tap(c: Control) -> void:
	_press(c, true)
	_press(c, false)

# A tap on a square of the map picture (its middle), as a mouse makes it.
func _tap_pic(pic: Control, q: Vector2i) -> void:
	var p: Vector2 = pic._off + (pic.g0 + (Vector2(q) + Vector2(0.5, 0.5)) * pic.sq) * pic._scale
	for down in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = down
		ev.position = p
		pic._gui_input(ev)

# The button a label is on (K.P: label → margin → panel).
func _chip(l: Label) -> Control:
	return l.get_parent().get_parent()

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var dir: String = args[1]
	if OS.get_environment("CC_TABLE_PORTS") == "":
		print("FAIL set CC_TABLE_PORTS=300, so this test can't join a real table")
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(dir)
	var net = Net.get_net(self)
	if args[0] == "host":
		net.maps_dir = dir + "/host"
		var img := Image.create(64, 48, false, Image.FORMAT_RGB8)
		img.fill(Color(0.4, 0.3, 0.2))
		img.save_jpg(dir + "/table-map.jpg")
		var ch := _sample_char("h1", "Tamsin Vale")
		ch["maps"] = [{"map": dir + "/table-map.jpg", "at": "2026-12-08 18:00:00", "grid": {"across": 8, "down": 6},
			"tokens": [{"name": "Goblin", "art": "goblin", "c": 6, "r": 5, "id": "gob1"}]}]
		print("host: ", net.host(ch, func(): pass))
		net.share(ch.maps[0])
		var t0 := Time.get_ticks_msec()
		var in_at := 0
		var moved := false
		while Time.get_ticks_msec() - t0 < 60000:
			await process_frame
			for w in net.waiting():
				print("host: letting in ", w.char)
				net.let_in(w.id, true)
			var n: int = net.players().size()
			if n == 2 and in_at == 0:
				in_at = Time.get_ticks_msec()
			# 3 s after the guest came in (time to open its Map): the goblin moves.
			if in_at > 0 and not moved and Time.get_ticks_msec() - in_at > 3000:
				moved = true
				for tk in ch.maps[0].tokens:
					if tk.get("id", "") == "gob1":
						tk.c = 2
						tk.r = 1
				net.tokens_changed(ch.maps[0])
				print("host: the goblin moved to 2,1")
			if moved and n == 1:
				print("host: the guest left; its token: ", JSON.stringify(ch.maps[0].tokens.filter(func(x): return str(x.get("owner", "")) == "cccc")))
				print("host: the guest left; players: ", n)
				break
		net.stop()
		quit()
		return
	# guest: the sheet as a phone held upright shows it, beside nothing (as in main)
	net.maps_dir = dir + "/guest"
	var gch := _sample_char("g1", "Snag Bentnose")
	gch["maps"] = []
	var holder := Control.new()
	root.add_child(holder)
	holder.size = Vector2(412, 915)
	var sh = Sheet.new().setup(gch)
	holder.add_child(sh)
	sh.size = holder.size
	for k in 4:
		await process_frame
	var btns := _find_all(sh, func(x): return x.get_script() == TableButton, [])
	ok("the sheet has the table button", btns.size() == 1, btns)
	if btns.is_empty():
		quit(1)
		return
	var btn: Control = btns[0]
	ok("it says Play together (the UI audit's #13 C), not Join", btn._state == "" and _labels(btn, "Play\ntogether").size() == 1 and _labels(btn, "Join").is_empty())
	_tap(btn)
	ok("a tap opens the Join card", await _wait(func(): return _labels(sh.overlay, "Play together").size() == 1, 3000))
	ok("the table is found and listed", await _wait(func(): return _labels(sh.overlay, "Tamsin Vale's table").size() == 1 or _labels(sh.overlay, "Tamsin's table").size() == 1, 8000), net.found)
	var joins := _labels(sh.overlay, "Join")
	ok("its Join", joins.size() >= 2, joins.size())  # the table's, and the address's
	if joins.size() < 2:
		quit(1)
		return
	_tap(_chip(joins[0]))
	ok("let in", await _wait(func(): return str(net.status).begins_with("At "), 8000), net.status)
	ok("the card closes", await _wait(func(): return btn._join == null and _labels(sh.overlay, "Play together").is_empty(), 3000))
	ok("the button turns to ● Map", await _wait(func(): return btn._state == "in" and _labels(btn, "Map").size() == 1, 3000), btn._state)
	ok("the map came", await _wait(func(): return gch.maps.size() == 1, 8000), gch.maps.size())
	_tap(btn)
	await process_frame
	var maps := _find_all(holder, func(x): return x.get_script() == TableMap, [])
	ok("Map opens the Map screen beside the sheet", maps.size() == 1 and maps[0].get_parent() == holder, maps)
	if maps.is_empty():
		quit(1)
		return
	var ms: Control = maps[0]
	ok("it has the map, with the tokens", await _wait(func(): return is_instance_valid(ms._pic) and ms._pic.toks.size() >= 2, 5000),
		ms._pic.toks if is_instance_valid(ms._pic) else "no picture")
	ok("its title is the table's name", _labels(ms, str(net.table_name)).size() == 1, net.table_name)
	ok("no Leave on it (players took it for \"leave the map\"; the sheet's Map button, held, leaves)", _labels(ms, "Leave").is_empty())
	ok("the round back arrow and your HP on it", ms.find_child("Back", true, false) != null and ms.find_child("HpChip", true, false) != null)
	# The intro tour's map part (ui/tour.gd), when the tour waits for it (after the sheet's part):
	# the back arrow, your HP, then the fog's card alone (Light only shows where it's dim or dark).
	var Tour = load("res://ui/tour.gd")
	var DmDock = load("res://ui/dm_dock.gd")
	DmDock.set_pref(Tour.PENDING, "player_map")
	ms._tour()
	await _wait(func(): return Tour.running(self) != null and not (Tour.running(self).steps as Array).is_empty(), 3000)
	var tu = Tour.running(self)
	var tmarks: Array = tu.steps.map(func(x): return str(x[0])) if tu != null else []
	ok("the tour's map part: the back arrow, your HP, the fog's card", tmarks == ["map_back", "map_hp", ""], tmarks)
	if tu != null:
		tu.skip()
	await process_frame
	ok("skipped: gone, nothing waiting", Tour.running(self) == null and DmDock.pref(Tour.PENDING, "x") == "", DmDock.pref(Tour.PENDING, "x"))
	var mine: Dictionary = ms._pic.picked if is_instance_valid(ms._pic) else {}
	ok("my token in gold", mine.size() == 1 and ms._pic.toks.any(func(x): return x.get("me", false) and mine.has(str(x.get("id", "")))), mine)
	ms._pic._scale = 1.234  # zoomed in by the player
	var pic: Control = ms._pic
	ok("the open map follows the goblin", await _wait(func(): return is_instance_valid(ms) and ms._pic.toks.any(func(x): return str(x.get("id", "")) == "gob1" and int(x.c) == 2 and int(x.r) == 1), 10000),
		ms._pic.toks if is_instance_valid(ms) and is_instance_valid(ms._pic) else "gone")
	ok("same picture, zoom kept", is_instance_valid(ms) and ms._pic == pic and is_equal_approx(pic._scale, 1.234), pic._scale if is_instance_valid(pic) else "gone")
	# Moving my token: tap it, then a square (out of a fight: any free square).
	var me: Dictionary = TableMap.my_token(net)
	var from := Vector2i(int(me.get("c", 0)), int(me.get("r", 0)))
	_tap_pic(pic, from)
	ok("tapping my token picks it up", ms._moving and pic.banner != "", pic.banner)
	var to := from + Vector2i(1, 0)
	for q in [from + Vector2i(1, 0), from + Vector2i(0, 1), from + Vector2i(-1, 0), from + Vector2i(0, -1)]:
		if ms._can_stand(net, q, me):
			to = q
			break
	_tap_pic(pic, to)
	ok("a square moves it there", int(me.c) == to.x and int(me.r) == to.y and not ms._moving and pic.banner == "", [me.c, me.r, to])
	await _wait(func(): return false, 2500)  # the host's list comes back
	var me2: Dictionary = TableMap.my_token(net)
	ok("the host kept it there", int(me2.get("c", -1)) == to.x and int(me2.get("r", -1)) == to.y, me2)
	ok("the picture shows it", pic.toks.any(func(x): return x.get("me", false) and int(x.c) == to.x and int(x.r) == to.y))
	_tap_pic(pic, to)
	_tap_pic(pic, to)
	ok("tapping myself again stops, without moving", not ms._moving and int(me2.c) == to.x, [ms._moving, me2.c])
	# A door beside me (the user's test, 2026-12-21: "can't tap to open a door on phone upright map
	# mode?"): a tap on its line opens the door card (ui/door_host.gd), as on the map sideways, and
	# Open it opens it. Put on this phone's copy of the map: the host doesn't know it (it ignores it).
	var rec: Dictionary = net.host_rec()
	var mc := Vector2i(int(me2.c), int(me2.r))
	if not (rec.get("walls") is Array):
		rec["walls"] = []
	var door := {"k": "door", "a": [mc.x + 1, mc.y], "b": [mc.x + 1, mc.y + 1]}
	rec.walls.append(door)
	pic.renew(net)
	await process_frame
	var dp: Vector2 = pic._off + (pic.g0 + Vector2(mc.x + 1, mc.y + 0.5) * pic.sq) * pic._scale
	for down in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = down
		ev.position = dp
		pic._gui_input(ev)
	await process_frame
	var dcard := _find_all(ms, func(x): return x.name == "DoorCard", [])
	ok("a tap on a door opens its card on the Map screen", dcard.size() == 1 and _labels(ms, "Door").size() >= 1, dcard)
	ok("not a move: my token stays put", not ms._moving, ms._moving)
	var open_rows := _find_all(ms, func(x): return x.name == "Door_open", [])
	ok("with Open it", open_rows.size() == 1, open_rows)
	if open_rows.size() == 1:
		_tap(open_rows[0])
		await process_frame
		await process_frame
		var k_door: int = load("res://core/checks.gd").find_door(load("res://core/walls.gd").of(net.host_rec()), door.a, door.b)
		ok("Open it opens the door, the card closed", k_door >= 0 and net.host_rec().walls[k_door].get("open", false) == true
			and _find_all(ms, func(x): return x.name == "DoorCard" and not x.is_queued_for_deletion(), []).is_empty(), net.host_rec().walls[k_door] if k_door >= 0 else "no door")
	ok("the debug log names the square: \"square %d,%d\"" % [mc.x + 1, mc.y], pic.trail_where(dp) == "square %d,%d" % [mc.x + 1, mc.y], pic.trail_where(dp))
	(rec.walls as Array).erase(door)
	# The house rule "look" (core/look.gd): a tap on your own arrow turns you.
	net.house["look"] = "on"
	pic.renew(net)
	pic.last_tap = pic.my_arrow().get("at", Vector2.INF)
	var way: int = pic.MapShade.Look.facing(TableMap.my_token(net))
	var on_it: bool = pic.on_arrow()
	ms._on_tap(Vector2i(0, 0), {})
	ok("a tap on your arrow turns you an eighth of the way round, and picks nobody up", on_it and int(TableMap.my_token(net).get("facing", -1)) == posmod(way + 45, 360) and not ms._moving, [pic.my_arrow(), TableMap.my_token(net).get("facing"), way])
	# …but the door they stand at and face, under that arrow, is the door's tap; and a tap nearer themself picks them up.
	TableMap.my_token(net)["facing"] = 0
	var mt := TableMap.my_token(net)
	rec.walls.append({"k": "door", "a": [int(mt.c) + 1, int(mt.r)], "b": [int(mt.c) + 1, int(mt.r) + 1]})
	pic.renew(net)
	var ar: Dictionary = pic.my_arrow()
	pic.last_tap = ar.at
	on_it = pic.on_arrow()
	ms._on_tap(pic.square_at(ar.at), pic.token_at(ar.at))
	await process_frame
	var opened := _find_all(ms, func(x): return x.name == "DoorCard" and not x.is_queued_for_deletion(), [])
	ok("a tap on the door they face opens its card, though their arrow lies over it", on_it and opened.size() == 1 and int(TableMap.my_token(net).facing) == 0, [on_it, opened, TableMap.my_token(net).facing])
	for x in opened:
		x.queue_free()
	(rec.walls as Array).pop_back()
	pic.renew(net)
	var mid: Vector2 = pic._off + pic._at(TableMap.my_token(net)) * pic._scale
	pic.last_tap = mid.lerp(pic.my_arrow().at, 0.45)
	ok("a tap on their token's own side of the arrow isn't the arrow's", not pic.on_arrow() and pic.last_tap.distance_to(pic.my_arrow().at) > 0, [pic.last_tap, pic.my_arrow()])
	net.house["look"] = "off"
	pic.renew(net)
	ms.close()
	await process_frame
	await process_frame
	# Move first (the attack picker, your target out of reach): the pegboard, the peg already up.
	var mv: Control = await TableMap.move_now(sh, sh.t)
	ok("Move first opens the Map screen with my peg picked up", is_instance_valid(mv) and mv._moving and is_instance_valid(mv._pic) and mv._pic.banner != "",
		[mv._moving, mv._pic.banner] if is_instance_valid(mv) and is_instance_valid(mv._pic) else "no map screen")
	ok("only one Map screen", _find_all(holder, func(x): return x.get_script() == TableMap and not x.is_queued_for_deletion(), []).size() == 1)
	if is_instance_valid(mv):
		mv.close()
	await process_frame
	await process_frame
	# A hold on Map (the user's test, 2026-12-21: they held it to leave and the map opened): the Map
	# screen with the table's card up, as a tap on its title gives (the UI audit's #13 C).
	_press(btn, true)
	await _wait(func(): return false, 800)
	_press(btn, false)
	await process_frame
	await process_frame
	var screens := _find_all(holder, func(x): return x.get_script() == TableMap and not x.is_queued_for_deletion(), [])
	ok("a long press on Map opens the Map screen", screens.size() == 1, screens)
	if screens.is_empty():
		quit(1)
		return
	var held: Control = screens[0]
	ok("with the table's card, Leave the table at its foot", _find_all(held, func(x): return x.name == "TableCard", []).size() == 1 and _labels(held, "Leave the table").size() == 1)
	ok("the hold didn't count as a tap too (one Map screen, no Join)", _find_all(holder, func(x): return x.get_script() == TableMap and not x.is_queued_for_deletion(), []).size() == 1)
	for c in _find_all(held, func(x): return x.name == "TableCard", []):
		c.queue_free()  # Back to the map: the title's card next
	await process_frame
	var ts: Control = held
	var titles := _find_all(ts, func(x): return x is Control and x.name == "TableTitle", [])
	ok("its title has the table's name and a ▾", titles.size() == 1 and _labels(titles[0], str(net.table_name)).size() == 1, titles)
	if titles.is_empty():
		quit(1)
		return
	_tap(titles[0].get_parent())  # the title and its line take the tap
	await process_frame
	ok("a tap on the title opens the table's card", _labels(ts, str(net.table_name)).size() == 2 and _find_all(ts, func(x): return x.name == "TableCard", []).size() == 1)
	ok("it says who's at the table", _find_all(ts, func(x): return x is Label and str(x.text).begins_with("At the table: ") and x.is_visible_in_tree(), []).size() == 1)
	ok("with Back to the map", _labels(ts, "Back to the map").size() == 1)
	var leave := _labels(ts, "Leave the table")
	ok("and Leave the table", leave.size() == 1)
	if leave.is_empty():
		quit(1)
		return
	_tap(_chip(leave[0]))
	ok("Leave the table leaves the table", await _wait(func(): return net.role == "", 3000), net.role)
	ok("the Map screen goes with it", await _wait(func(): return not is_instance_valid(ts) or ts.is_queued_for_deletion(), 2000))
	ok("the button says Play together again", await _wait(func(): return btn._state == "" and _labels(btn, "Play\ntogether").size() == 1, 2000), btn._state)
	# Turning the phone sideways frees the sheet: an open Map screen goes with it.
	print("%d failed" % _fails)
	await _wait(func(): return false, 1500)  # the host hears the goodbye
	quit(1 if _fails else 0)
