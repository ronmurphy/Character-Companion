# Laptop tool: the real app (main.tscn, with the laptop's own characters, maps and known devices)
# opened as the DM and hosting a table, with no hands on it, so a phone can join it while the
# laptop is locked (run it through godot-offscreen.sh; cc-dm-host.sh does both).
#   godot --path app -s res://tools/dm_host.gd -- CONTROL_DIR
# Every 10 s it prints the table: who's in, who's waiting. In CONTROL_DIR: a file "shot" makes it
# save what the DM's screen shows as shot.png (then deletes "shot"); a file "stop" quits it.
# Hands (cc-dm-host.sh do …): one command per line appended to CONTROL_DIR/in, done with real
# mouse clicks through the window, answers in CONTROL_DIR/out.log:
#   texts [WORD]          the texts on screen with where they are (x y w h), or only those with WORD
#   tap TEXT              tap the text (the last one drawn when there are several); tap TEXT #2: the second
#   tapat X Y | hold X Y  tap (or long-press) a spot of the window
#   what X Y              what a tap there lands on (and its parents' mouse filters)
#   drag X1 Y1 X2 Y2      press, move in steps, let go
#   toks                  the map's tokens: name, square, where on the screen
#   taptok NAME           tap a token on the map
#   type TEXT | enter     type into what has the focus | press Enter
#   shot OUT.png          save the screen
#   letin                 let everyone waiting in (the host's Let in)
extends SceneTree

const DmHome := preload("res://ui/dm_home.gd")
const TableNet := preload("res://core/table_net.gd")
const MapView := preload("res://ui/map_view.gd")

var dir := ""

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	dir = args[0] if args.size() else "/tmp/cc-dm-host"
	DirAccess.make_dir_recursive_absolute(dir)
	_go.call_deferred()

func _go() -> void:
	var main = load("res://main.tscn").instantiate()
	root.add_child(main)
	for i in 20:
		await process_frame
	var home = _find(root)
	if home == null:
		main.show_dm()
		for i in 10:
			await process_frame
		home = _find(root)
	if home == null:
		print("no DM screen: quitting")
		quit(1)
		return
	home._host()  # "Host a table as DM"
	var net = TableNet.running(self)
	print("hosting: ", net.table_name if net != null else "?", " · ", net.status if net != null else "no table")
	var last := ""
	var t := 0.0
	while true:
		await create_timer(1.0).timeout
		t += 1.0
		if FileAccess.file_exists(dir.path_join("stop")):
			DirAccess.remove_absolute(dir.path_join("stop"))
			print("stop asked: quitting")
			root.propagate_notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
			await create_timer(1.0).timeout
			quit(0)
			return
		await _commands()
		if FileAccess.file_exists(dir.path_join("shot")):
			DirAccess.remove_absolute(dir.path_join("shot"))
			# Drawn now: the app sleeps between frames when nothing moves (low-processor mode), and
			# waiting for the next frame hung here (and stopped the table's 10 s lines).
			RenderingServer.force_draw()
			root.get_texture().get_image().save_png(dir.path_join("shot.png"))
			print("shot saved")
		if net == null:
			net = TableNet.running(self)
		if net != null and fmod(t, 10.0) == 0.0:
			var now := "%s · players: %s" % [str(net.status), ", ".join(net.players().map(func(p): return str(p.get("name", "?")) + (" (away)" if p.get("away", false) else "")))]
			if now != last:
				print(Time.get_time_string_from_system(), " ", now)
				last = now

func _find(n: Node) -> Node:
	if n.get_script() == DmHome:
		return n
	for c in n.get_children():
		var f = _find(c)
		if f != null:
			return f
	return null

# ---------- hands ----------

var _done_lines := 0

func _out(s: String) -> void:
	print(s)
	var f := FileAccess.open(dir.path_join("out.log"), FileAccess.READ_WRITE if FileAccess.file_exists(dir.path_join("out.log")) else FileAccess.WRITE)
	f.seek_end()
	f.store_line(s)
	f.close()

func _commands() -> void:
	var p := dir.path_join("in")
	if not FileAccess.file_exists(p):
		return
	var lines := FileAccess.get_file_as_string(p).split("\n", false)
	while _done_lines < lines.size():
		var line := lines[_done_lines].strip_edges()
		_done_lines += 1
		_out("> " + line)
		await _do(line)
		for i in 6:  # let what it opened lay itself out
			RenderingServer.force_draw()
			await process_frame

func _do(line: String) -> void:
	var sp := line.find(" ")
	var cmd := line if sp < 0 else line.substr(0, sp)
	var rest := "" if sp < 0 else line.substr(sp + 1).strip_edges()
	var nums := Array(rest.split(" ", false)).map(func(x): return float(x))
	match cmd:
		"texts":
			for e in _texts(root):
				if rest == "" or e.text.to_lower().contains(rest.to_lower()):
					_out("  %-40s %d %d %d %d" % [e.text.replace("\n", " ").left(40), e.r.position.x, e.r.position.y, e.r.size.x, e.r.size.y])
		"tap":
			var nth := 0
			var want := rest
			var m := RegEx.create_from_string("^(.*) #(\\d+)$").search(rest)
			if m != null:
				want = m.get_string(1)
				nth = int(m.get_string(2))
			var hits: Array = _texts(root).filter(func(e): return e.text.to_lower().contains(want.to_lower()))
			if hits.is_empty():
				_out("  not on screen: " + want)
				return
			var e: Dictionary = hits[nth - 1] if nth > 0 and nth <= hits.size() else hits[-1]
			_out("  tapped \"%s\" at %s" % [e.text.replace("\n", " ").left(40), e.r.get_center()])
			await _tap(e.r.get_center())
		"tapat":
			await _tap(Vector2(nums[0], nums[1]))
		"hold":
			await _tap(Vector2(nums[0], nums[1]), 0.8)
		"wheel":
			# wheel X Y N: N mouse-wheel notches at X Y (down when N > 0), e.g. a scrolled panel.
			var at := _win(Vector2(nums[0], nums[1]))
			var mm := InputEventMouseMotion.new()
			mm.position = at
			mm.global_position = at
			root.push_input(mm)
			await process_frame
			for i in absi(int(nums[2])):
				for down in [true, false]:
					var w := InputEventMouseButton.new()
					w.button_index = MOUSE_BUTTON_WHEEL_DOWN if nums[2] > 0 else MOUSE_BUTTON_WHEEL_UP
					w.pressed = down
					w.factor = 1.0
					w.position = at
					w.global_position = at
					root.push_input(w)
				await process_frame
		"drag":
			var a := Vector2(nums[0], nums[1])
			var b := Vector2(nums[2], nums[3])
			_mouse(a, true)
			await process_frame
			for i in range(1, 13):
				var at := _win(a.lerp(b, i / 12.0))
				var mm := InputEventMouseMotion.new()
				mm.position = at
				mm.global_position = at
				mm.button_mask = MOUSE_BUTTON_MASK_LEFT
				mm.relative = (b - a) / 12.0
				root.push_input(mm)
				await process_frame
			_mouse(b, false)
		"what":  # what a tap there lands on, and its parents' mouse filters
			var at := _win(Vector2(nums[0], nums[1]))
			var mm := InputEventMouseMotion.new()
			mm.position = at
			mm.global_position = at
			root.push_input(mm)
			await process_frame
			var c = root.gui_get_hovered_control()
			var names := ["stop", "pass", "ignore"]
			while c != null:
				_out("  %s %s %s" % [c.get_class(), names[c.mouse_filter], str(c.get_global_rect())])
				c = c.get_parent() if c.get_parent() is Control else null
		"toks":
			var mv = _map_view()
			if mv == null:
				_out("  no map")
				return
			var bench: Dictionary = mv._bench()
			var toks: Array = mv._tokens()
			for i in toks.size():
				var at: Vector2 = mv.get_global_transform() * mv._token_pos(i, toks[i], bench)
				_out("  %-20s square %s,%s  at %d %d%s" % [str(toks[i].get("name", "?")), toks[i].get("c"), toks[i].get("r"), at.x, at.y, "  (not here)" if bench.has(i) else ""])
		"taptok":
			var mv = _map_view()
			var toks: Array = mv._tokens() if mv != null else []
			for i in toks.size():
				if str(toks[i].get("name", "")).to_lower() == rest.to_lower():
					var at: Vector2 = mv.get_global_transform() * mv._token_pos(i, toks[i], mv._bench())
					_out("  tapped %s at %s" % [toks[i].name, at])
					await _tap(at)
					return
			_out("  no token named " + rest)
		"type":
			var f = root.gui_get_focus_owner()
			if f is LineEdit or f is TextEdit:
				f.insert_text_at_caret(rest)
				if f is LineEdit:
					f.text_changed.emit(f.text)
			else:
				_out("  nothing has the focus")
		"enter":
			var k := InputEventKey.new()
			k.keycode = KEY_ENTER
			k.pressed = true
			root.push_input(k)
			k = k.duplicate()
			k.pressed = false
			root.push_input(k)
		"shot":
			RenderingServer.force_draw()
			root.get_texture().get_image().save_png(rest)
			_out("  saved " + rest)
		"letin":
			var net = TableNet.running(self)
			for w in (net.waiting() if net != null else []):
				net.let_in(int(w.get("id", w.get("peer", -1))), true)
				_out("  let in " + str(w.get("char", "?")))
		_:
			_out("  unknown command")

# The app's coordinates (what texts and toks print) in the window's: they differ when the window
# came out smaller than asked and the app is scaled to fit (seen 2026-12-09: 1247 × 779 for 1468 × 918).
func _win(at: Vector2) -> Vector2:
	return root.get_final_transform() * at

func _mouse(at: Vector2, down: bool) -> void:
	at = _win(at)
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = down
	ev.position = at
	ev.global_position = at
	ev.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	root.push_input(ev)

func _tap(at: Vector2, hold_s := 0.0) -> void:
	var mm := InputEventMouseMotion.new()
	mm.position = _win(at)
	mm.global_position = _win(at)
	root.push_input(mm)
	await process_frame
	_mouse(at, true)
	if hold_s > 0.0:
		await create_timer(hold_s).timeout
	else:
		await process_frame
	_mouse(at, false)

# The visible texts, in drawing order: labels, buttons, fields (their text or placeholder).
func _texts(n: Node, out: Array = []) -> Array:
	if n is CanvasItem and not n.is_visible_in_tree():
		return out
	if n is Control:
		var s := ""
		if n is Label or n is Button or n is RichTextLabel:
			s = n.get_parsed_text() if n is RichTextLabel else n.text
		elif n is LineEdit:
			s = n.text if n.text != "" else n.placeholder_text
		if s.strip_edges() != "":
			var r: Rect2 = n.get_global_rect()
			if r.intersects(Rect2(Vector2.ZERO, root.get_visible_rect().size)):
				out.append({"text": s.strip_edges(), "r": r})
	for c in n.get_children():
		_texts(c, out)
	return out

func _map_view() -> Node:
	var found: Array = root.find_children("*", "Control", true, false).filter(func(c): return c.get_script() == MapView and c.is_visible_in_tree())
	return found[-1] if found.size() else null
