# The map's menu (the user's pick A, 2026-12-09: mockups/shots/app/token-menu-options.png; "A is more
# traditional, and the pc or laptop users will most likley try to right-click right off the bat on the
# map"): hold a token or a square, or right-click it, for a short list beside it, in words.
#   The DM, a token: Copy at full HP ×1 ×2 ×3 ×5 (a DM's request: adding them one at a time "can be a
#     pain"), Hide from players (Show to players; ui/map_eye.gd), Sees all round (or Looks one way, with the house rule
#     on: core/look.gd), Measure from here, Raise / Lower, Remove.
#   The DM, a square: Insert here (the + Token window: a token, an encounter or a piece of furniture), Measure from
#     here, Point here; on a door's knob, Lock the door (or Unlock it). A piece held has a row to its card (ui/map_furnish.gd).
#     On a hidden player's: Found (core/hide.gd).
#   A player: Hide on their own token (or Stop hiding), Measure from here and Point here (aiming is the token tap's chip); by a door they
#     see, The door… (its card: a token standing in the doorway takes a tap on the door's outline).
# The Ruler left the bar for it: the bar shows it only while measuring, to stop.
extends RefCounted

const K := preload("res://ui/kit.gd")
const TableNet := preload("res://core/table_net.gd")
const Monsters := preload("res://core/monsters.gd")
const TokenCopy := preload("res://core/token_copy.gd")
const InApp := preload("res://core/in_app.gd")
const U := preload("res://core/util.gd")
const Walls := preload("res://core/walls.gd")
const MapEye := preload("res://ui/map_eye.gd")
const DoorCard := preload("res://ui/door_card.gd")
const Fight := preload("res://core/fight.gd")
const Hide := preload("res://core/hide.gd")
const Textures3D := preload("res://ui/textures_3d.gd")
const Things := preload("res://core/things.gd")
const Furnish := preload("res://ui/map_furnish.gd")
const Look := preload("res://core/look.gd")

const COPIES := [1, 2, 3, 5]
static var hint_file := "user://map_menu.cfg"  # tests: their own

# The DM's word on whether this one sees all round, whatever its stat block says (core/look.gd all_round).
static func sees_round(mv, tk: Dictionary, on: bool) -> void:
	mv._fresh(tk)["round"] = on
	mv._changed()
	mv._canvas.queue_redraw()
	mv.map_note("%s %s." % [MapEye._name(tk), "sees all round" if on else "sees only what's in front of it"], sees_round.bind(mv, tk, not on))

# The menu for what's under p (the map view's own position): a token, else its square.
static func open(mv, p: Vector2) -> void:
	var t: Dictionary = mv.t
	var i: int = -1 if mv.on_knob(p) else mv._token_at(p)  # right on a door's knob: the door's menu
	if i >= 0 and mv._bench().has(i):
		return  # a player not at the table, in the strip beside the map
	_seen()
	var sq: Vector2i = mv._square_at(p)
	var rec: Dictionary = mv.current()
	var dm: bool = mv._runs_tokens(rec)
	var at_table: bool = mv._table_map(rec)
	var v := K.VB(2)
	v.name = "MapMenu"
	# Beside what was held: the token's edge, or the square's.
	var mid: Vector2 = mv._square_center(sq)
	var half: float = mv._grid()[1].x * mv._scale / 2.0
	mv._menu_mark = {}
	if i < 0:
		mv._menu_mark = {"sq": sq}
	var near_door: int = DoorCard.door_near(mv, p, 1.0) if not mv._dm_here() else -1
	if i >= 0:
		var tk: Dictionary = mv._tokens()[i]
		mid = mv._token_pos(i, tk, {})
		half = mv._token_r(tk, mv._grid()[1].x * mv._scale)
		v.add_child(_title(t, tk))
		if dm and TokenCopy.can_copy(tk):
			v.add_child(_copy_row(mv, i))
		if mv._dm_here() and MapEye.can_hide(tk):
			if MapEye.MapShade.veiled(tk):
				v.add_child(row(mv, "Show to players", func(): MapEye.show(mv, tk), t.accent, "only you see it now"))
				var n: int = MapEye.group(mv._tokens(), tk).size()
				if n > 1:
					v.add_child(row(mv, "Show all %d" % n, func(): MapEye.show_all(mv, tk), t.accent, "every one that waits with it"))
			else:
				v.add_child(row(mv, "Hide from players", func(): MapEye.hide(mv, tk), t.accent, "only you see it"))
		if mv._dm_here() and Look.ruled(TableNet.running(mv.get_tree())) and Look.guard(rec, tk):
			var every: bool = Look.all_round(tk)
			var rr := row(mv, "Looks one way" if every else "Sees all round", func(): sees_round(mv, tk, not every), null, "it sees all round now" if every else "many eyes or heads")
			rr.name = "Menu_Round"
			v.add_child(rr)
		var mine: bool = tk.get("me", false)
		var net_h = TableNet.running(mv.get_tree())
		var hid: int = Hide.on_token(tk, net_h, mv.ch) if at_table and net_h != null else 0
		if dm and hid > 0 and not mine:
			var dev := str(tk.get("owner", ""))
			var who := str(tk.get("name", "They"))
			v.add_child(row(mv, "Found", func():
				net_h.found_hid(dev, "")
				mv.map_note("%s isn't hidden any more." % who, func(): net_h.found_hid(dev, "", true)), t.accent, "hidden %d · they're told" % hid))
		elif mine and at_table and not mv.ch.is_empty() and not dm:
			var sh = load("res://ui/turn_ui.gd").pick_sheet(mv.get_tree(), mv.ch)
			if hid > 0:
				v.add_child(row(mv, "Stop hiding", func(): net_h.hide_me(0), t.accent, "hidden %d" % hid))
			elif sh != null:
				var cost: Array = sh.hide_cost()
				var st: Array = sh.s.get("skills", []).filter(func(x): return str(x.get("id", "")) == "stealth")
				v.add_child(row(mv, "Hide", func(): sh.hide_go(cost), t.accent, "Stealth %s%s" % [U.signed(int(st[0].total)) if st.size() else "", {"": "", "action": " · action", "bonus": " · bonus action"}[str(cost[0])]]))
		if near_door >= 0:
			v.add_child(_door_row(mv, near_door))
		# A player's aim at someone else's token: its tap's chip (Attack it ›, Target it, Stop
		# targeting: ui/map_view.gd _attack_chip), not rows here too (the UI audit #5, 2026-12-20).
		_move_spell(mv, v, p)
		v.add_child(row(mv, "Measure from here", func(): mv.measure_from(Vector2i(int(tk.c), int(tk.r)), str(tk.get("id", ""))), null, "ruler"))
		if not dm and mine and at_table:
			v.add_child(row(mv, "Point here", func(): mv.point(Vector2i(int(tk.c), int(tk.r))), null, "every screen"))
		# A monster whose stat block names a teleport spell (an archmage's Misty Step; core/in_app.gd):
		# its squares light, and the DM drags it there.
		if dm and str(tk.get("id", "")) != "":
			for tp in InApp.teleports_in(Monsters.of(tk)):
				v.add_child(row(mv, str(tp.name), func(): mv.start_token_jump(tk, str(tp.name), int(tp.ft)), null, "teleport %d ft" % int(tp.ft)))
		if dm:
			# No "Open its card": a tap on it, or on its row in the turn order, opens it (the UI audit
			# #4, the user's pick B, 2026-12-20).
			# A fight in one room (ui/fight_pick.gd): someone from outside it brought in (an archer
			# next door), or one taken out.
			var netf = TableNet.running(mv.get_tree())
			if netf != null and netf.in_fight() and str(tk.get("id", "")) != "" and not tk.has("of") and not mv._bench().has(i):
				var in_it: bool = netf._busy_ids().has(str(tk.id))  # in this fight, or one waiting (the party split)
				v.add_child(row(mv, "Take out of the fight" if in_it else "Add to the fight", func(): mv.fight_join(tk, not in_it), null, "no more turns" if in_it else "rolls initiative"))
			v.add_child(_layer_row(mv, tk))
			v.add_child(_line(t))
			v.add_child(row(mv, "Remove", func(): mv.remove_token(mv._tokens().find(tk)), t.danger))
	else:
		# A door's knob (the DM's map): lock it, so a monster's walk doesn't open it (the user,
		# 2026-12-10), or unlock it. A tap on the knob still opens and shuts it.
		var dk: int = mv.door_at(p)
		var wk: int = mv.wall_at(p) if (dk < 0 and dm and mv.has_method("wall_at")) else -1
		if dk >= 0:
			var locked: bool = Walls.locked(Walls.of(rec)[dk])
			v.add_child(row(mv, "Unlock the door" if locked else "Lock the door", func(): mv.lock_door(dk, not locked), null, "locked" if locked else "monsters can't open it"))
			v.add_child(_dc_row(mv, dk))
			if dm and mv.has_method("set_segment_tex"):
				v.add_child(_door_tex_box(mv, dk))
				v.add_child(_line(t))
		elif wk >= 0 and mv.has_method("set_segment_tex"):
			v.add_child(_wall_tex_box(mv, wk))
			v.add_child(_line(t))
		if near_door >= 0:
			v.add_child(_door_row(mv, near_door))
		var spot: Vector2 = mv.squares_at(p)
		var th := Things.under(rec, spot) if mv._dm_here() and dk < 0 and wk < 0 else -1
		if th >= 0:
			var x: Dictionary = Things.of(rec)[th]
			var r := row(mv, "The %s…" % Things.name_of(x).to_lower(), func(): Furnish.select(mv, str(x.id)), t.accent, "size, turn, copy, remove")
			r.name = "Menu_Thing"
			v.add_child(r)
			if Things.ALL[x.k].has("fire"):
				var f := row(mv, "%s the %s" % ["Put out" if Things.burns(x) else "Light", Things.name_of(x).to_lower()], func(): Furnish.do_light(mv, str(x.id)))
				f.name = "Menu_Fire"
				v.add_child(f)
		if dm:
			# One row for all three (the user, 2026-12-31: "then it's all in 1 place"): the + Token window's tabs.
			if mv._dm_here():
				v.add_child(row(mv, "Insert here", func(): mv.add_token_at(sq, spot), null, "token, encounter or piece"))
			else:
				v.add_child(row(mv, "Add a token here", func(): mv.add_token_at(sq)))
		_move_spell(mv, v, p)
		v.add_child(row(mv, "Measure from here", func(): mv.measure_from(sq), null, "ruler"))
		if at_table:
			v.add_child(row(mv, "Point here", func(): mv.point(sq), null, "every screen"))
	# No 2D / 3D row here (the UI audit's odd controls, 2026-12-20): the hold menu is about the
	# square; a bar too narrow for View has it in •••.
	# On its right, else its left: clear of the map's edge and of a floating sheet (the card is
	# 300 wide).
	var w: float = 324 * K.S
	var at := Vector2(mid.x + half + 8 * K.S, clampf(mid.y - 30 * K.S, 8 * K.S, maxf(8 * K.S, mv.size.y - 200 * K.S)))
	var avoid: Rect2 = mv.avoid
	if at.x + w > mv.size.x or (avoid.size.x > 0 and Rect2(at, Vector2(w, 260 * K.S)).intersects(avoid)):
		at.x = maxf(8 * K.S, mid.x - half - 8 * K.S - w)
	mv._pop(v, at / K.S, 520.0)
	if i < 0:
		mv._menu_mark["pop"] = mv._pop_node
		mv._canvas.queue_redraw()

# The caster's own Moonbeam or Flaming Sphere (core/lying.gd mine_to_move): "you can use an action to move the beam up to 60 feet in any
# direction". Its middle goes to the crossing nearest the finger, as it's cast. Dim when it can't: a tap says why.
static func _move_spell(mv, v: Control, p: Vector2) -> void:
	var Lying = load("res://core/lying.gd")
	var net = load("res://core/table_net.gd").running(mv.get_tree())
	var e: Dictionary = Lying.mine_to_move(net) if net != null and is_same(mv.current(), net.host_rec()) else {}
	if e.is_empty():
		return
	var to: Vector2 = Lying.to_at(e, mv.squares_at(p))
	var act: bool = net.in_fight() and not net.my_entry().is_empty()
	var r := row(mv, "Move %s here" % str(e.name), func():
		var why: String = Lying.go(net, e, to)
		if why != "":
			net.say("turn", why, net.read_secs(why)), mv.t.text2 if Lying.stuck(net, e, to) != "" else null, Lying.price(e) if act else "")
	r.name = "Menu_MoveSpell"
	v.add_child(r)

# A player's way to a door's card from the menu (the door's outline under a token can't be tapped).
static func _door_row(mv, k: int) -> Control:
	var walls: Array = Walls.of(mv.current())
	return row(mv, "The door…", func(): DoorCard.open(mv, k), null, DoorCard.state_word(mv, walls[k]))

static func _wall_tex_box(mv, wk: int) -> Control:
	var t: Dictionary = mv.t
	var rec: Dictionary = mv.current()
	var walls: Array = Walls.of(rec)
	var w: Dictionary = walls[wk]
	var cur := Walls.seg_tex(w)
	var map_def := Walls.wall_tex(rec)
	var room_id := str(w.get("room", ""))
	var room_walls := 0
	if room_id != "":
		for x in walls:
			if x is Dictionary and str(x.get("k", "wall")) != "door" and str(x.get("room", "")) == room_id:
				room_walls += 1
	var box := K.VB(5)
	box.name = "WallTexBox"
	box.add_child(K.L("3D wall look", t.fh, 14, t.accent))
	var gr := GridContainer.new()
	gr.columns = 3
	gr.add_theme_constant_override("h_separation", int(4 * K.S))
	gr.add_theme_constant_override("v_separation", int(4 * K.S))
	var map_chip := Textures3D.swatch_chip(t, Textures3D.wall_tex(map_def), "Map", cur == "", func():
		mv._close_pop()
		mv.set_segment_tex(wk, ""), true)
	map_chip.name = "SegWallTex_map"
	gr.add_child(map_chip)
	for item in Textures3D.WALL_LIST:
		var wid: String = str(item[0])
		if wid == "auto":
			continue
		var wlbl: String = str(item[1])
		var sw := Textures3D.swatch_chip(t, Textures3D.wall_tex(wid), wlbl, cur == wid, func():
			mv._close_pop()
			mv.set_segment_tex(wk, wid), true)
		sw.name = "SegWallTex_" + wid
		gr.add_child(sw)
	box.add_child(gr)
	if room_id != "" and room_walls >= 2:
		var eff := cur if cur != "" else (map_def if map_def != "auto" else "stone")
		var apply_lbl := K.L("Apply %s to all %d walls of this room" % [Textures3D.wall_short(eff), room_walls], t.fb, 12, t.accent, HORIZONTAL_ALIGNMENT_CENTER)
		apply_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var apply_btn := K.P({"fill": Color(t.accent, 0.14), "radius": 8, "border": t.accent, "bw": 1.0}, apply_lbl, [8, 5, 8, 5])
		apply_btn.name = "ApplyRoomTex"
		K.on_tap(apply_btn, func():
			mv._close_pop()
			mv.set_room_wall_tex(room_id, eff))
		apply_btn.mouse_filter = Control.MOUSE_FILTER_STOP
		box.add_child(apply_btn)
	return K.P({"fill": Color(0, 0, 0, 0)}, box, [8, 4, 8, 4])

static func _door_tex_box(mv, dk: int) -> Control:
	var t: Dictionary = mv.t
	var rec: Dictionary = mv.current()
	var w: Dictionary = Walls.of(rec)[dk]
	var cur := Walls.seg_tex(w)
	var map_def := Walls.door_tex(rec)
	var box := K.VB(5)
	box.name = "DoorTexBox"
	box.add_child(K.L("3D door look", t.fh, 14, t.accent))
	var gr := GridContainer.new()
	gr.columns = 3
	gr.add_theme_constant_override("h_separation", int(4 * K.S))
	gr.add_theme_constant_override("v_separation", int(4 * K.S))
	var map_chip := Textures3D.swatch_chip(t, Textures3D.door_tex(map_def), "Map", cur == "", func():
		mv._close_pop()
		mv.set_segment_tex(dk, ""), true)
	map_chip.name = "SegDoorTex_map"
	gr.add_child(map_chip)
	for item in Textures3D.DOOR_LIST:
		var did: String = str(item[0])
		var dlbl: String = str(item[1])
		var sw := Textures3D.swatch_chip(t, Textures3D.door_tex(did), dlbl, cur == did, func():
			mv._close_pop()
			mv.set_segment_tex(dk, did), true)
		sw.name = "SegDoorTex_" + did
		gr.add_child(sw)
	box.add_child(gr)
	return K.P({"fill": Color(0, 0, 0, 0)}, box, [8, 4, 8, 4])

static func _title(t: Dictionary, tk: Dictionary) -> Control:
	var hp := ""
	var st := Monsters.of(tk)
	var mx := int(tk.get("hp_max", st.get("hp", 0)))
	if mx > 1 and not tk.get("me", false) and str(tk.get("owner", "")) == "":
		hp = "%d / %d HP" % [int(tk.get("hp", mx)), mx]
	var name_l := K.L(str(tk.get("name", "")), t.fh, 17, t.text)
	name_l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_l.clip_text = true
	var h := K.HB(8, [K.expand(name_l)] + ([K.center_v(K.L(hp, t.fb, 12, t.text2))] if hp != "" else []))
	return K.P({"fill": Color(0, 0, 0, 0)}, h, [8, 2, 8, 6])

# One line of the menu: tapped, the menu shuts and it happens.
static func row(mv, text: String, fn: Callable, col = null, sub := "") -> Control:
	var t: Dictionary = mv.t
	var parts: Array = [K.expand(K.L(text, t.fb, 15, col if col != null else t.text))]
	if sub == "ruler":
		parts.append(K.center_v(_ruler_icon(t)))
	elif sub != "":
		parts.append(K.center_v(K.L(sub, t.fb, 12, t.text2)))
	var p := K.P({"fill": Color(t.text, 0.04), "radius": 8}, K.HB(8, parts), [10, 9, 10, 9])
	p.name = "Menu_" + text.replace(" ", "")
	K.on_tap(p, func():
		mv._close_pop()
		fn.call())
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	return p

static func _ruler_icon(t: Dictionary) -> Control:
	return K.drawn(Vector2(26, 12), func(c: Control):
		var col: Color = t.accent
		c.draw_rect(Rect2(Vector2(1, 1) * K.S, c.size - Vector2(2, 2) * K.S), col, false, 1.5 * K.S)
		for k in range(1, 5):
			var x := c.size.x * k / 5.0
			c.draw_line(Vector2(x, 1 * K.S), Vector2(x, (5 if k % 2 else 3.5) * K.S), col, 1.0 * K.S))

static func _line(t: Dictionary) -> Control:
	return K.drawn(Vector2(10, 9), func(c: Control):
		c.draw_line(Vector2(8 * K.S, c.size.y / 2), Vector2(c.size.x - 8 * K.S, c.size.y / 2), Color(t.text, 0.15), 1.0 * K.S))

static func _copy_row(mv, i: int) -> Control:
	var t: Dictionary = mv.t
	var tk: Dictionary = mv._tokens()[i]
	var chips := K.HB(6)
	for n in COPIES:
		var c: Control = mv._chip(K.L("×%d" % n, t.fb, 14, t.accent), func():
			mv._close_pop()
			copy(mv, tk, n))
		c.name = "Copy_%d" % n
		chips.add_child(c)
	var box := K.VB(6, [K.L("Copy at full HP", t.fb, 15, t.text), chips])
	return K.P({"fill": Color(t.text, 0.04), "radius": 8}, box, [10, 8, 10, 10])

# How hard the door is to pick, force or bash (core/checks.gd; the SRD's DCs: 10 easy, 15 medium,
# 20 hard, 25 very hard). Its own DC, else the checks' (15).
const DCS := [10, 15, 20, 25]

static func _dc_row(mv, dk: int) -> Control:
	var t: Dictionary = mv.t
	var w: Dictionary = Walls.of(mv.current())[dk]
	var now: int = load("res://core/checks.gd").dc(w, load("res://core/checks.gd").of("pick_lock"))
	var chips := K.HB(6)
	for n in DCS:
		var on: bool = n == now
		var c: Control = mv._chip(K.L(str(n), t.fb, 14, t.bg.fill2 if on else t.accent), func():
			mv._close_pop()
			var ws: Array = Walls.of(mv.current())
			if dk < ws.size():
				ws[dk]["dc"] = n
				mv.walls_saved(), on)
		c.name = "DC_%d" % n
		chips.add_child(c)
	var box := K.VB(6, [K.HB(8, [K.expand(K.L("How hard to open", t.fb, 15, t.text)), K.center_v(K.L("lock or bash, DC", t.fb, 12, t.text2))]), chips])
	return K.P({"fill": Color(t.text, 0.04), "radius": 8}, box, [10, 8, 10, 10])

# Over / under (the UI audit #7, the user's pick B, 2026-12-20: mockups/shots/app/ui-audit-07-raise-
# lower.jpg): Raise and Lower here only, beside Copy and Remove (no card needs to be open, and a
# laptop's right-click finds it); the card's Look ▾ has colour and frame. Before, the row said "Move
# it", which reads as moving it on the map, and the card had them too. Dimmed when it's already over
# (or under) all it overlaps; a hold: to the very top (or bottom), as the card's did.
static func _layer_row(mv, tk: Dictionary) -> Control:
	var t: Dictionary = mv.t
	var was_sel: int = mv._sel
	mv._sel = mv._tokens().find(tk)
	var can := {1: mv._can_layer(1), -1: mv._can_layer(-1)}
	mv._sel = was_sel
	var b := []
	for s in [["Raise", 1, "Over the next token it overlaps (a hound at a giant's feet). Hold: to the very top"],
			["Lower", -1, "Under the next token it overlaps. Hold: to the very bottom"]]:
		var step: int = s[1]
		var go := func(far: bool):
			mv._close_pop()
			var i: int = mv._tokens().find(tk)
			var was_open: bool = mv._sel == i
			mv._sel = i
			mv._layer(step, far)
			if not was_open:
				mv._sel = -1
				mv._show_token_bar()
		var c: Control = mv._chip(K.L(s[0], t.fb, 13, t.text), go.bind(false))
		K.on_hold(c, go.bind(true))
		c.name = "Menu_" + s[0]
		c.tooltip_text = s[2]
		if not can[step]:
			c.modulate.a = 0.4
		b.append(c)
	var h := K.HB(6, [K.expand(K.L("Over / under", t.fb, 15, t.text))] + b)
	return K.P({"fill": Color(t.text, 0.04), "radius": 8}, h, [10, 6, 10, 6])

# n copies of tk at full HP beside it (core/token_copy.gd), then a note with Undo.
static func copy(mv, tk: Dictionary, n: int) -> Array:
	var toks: Array = mv._tokens()
	var g: Dictionary = mv.current().get("grid", {})
	var made := TokenCopy.copies(toks, tk, n, int(g.get("across", 0)), int(g.get("down", 0)), func(): return TableNet.new_id(), mv.names_on())
	if made.is_empty():
		mv.map_note("No empty square near %s for a copy." % str(tk.get("name", "it")))
		return made
	for c in made:
		toks.append(c)
	mv._changed()
	mv._canvas.queue_redraw()
	var names: Array = made.map(func(c): return str(c.name))
	var who: String = (", ".join(names.slice(0, -1)) + " and " + names[-1]) if names.size() in [2, 3] else (names[0] if names.size() == 1 else "%s to %s" % [names[0], names[-1]])
	var mx := int(tk.get("hp_max", Monsters.of(tk).get("hp", 0)))
	var text := "%s, at full HP%s." % [who, (" (%d%s)" % [mx, " each" if names.size() > 1 else ""]) if mx > 1 else ""]
	if made.size() < n:
		text += " No room for more beside it."
	var ids: Array = made.map(func(c): return str(c.id))
	mv.map_note(text, func():
		var l: Array = mv._tokens()
		for k in range(l.size() - 1, -1, -1):
			if str(l[k].get("id", "")) in ids:
				l.remove_at(k)
		for id in ids:
			mv.untarget(id)
		mv._sel = -1
		mv._changed()
		mv._show_token_bar()
		mv._canvas.queue_redraw())
	return made

# Until the menu has been opened once on this device, the map says where it is.
static func seen() -> bool:
	var cf := ConfigFile.new()
	return cf.load(hint_file) == OK and cf.get_value("map", "menu_seen", false) == true

static func _seen() -> void:
	if seen():
		return
	var cf := ConfigFile.new()
	cf.set_value("map", "menu_seen", true)
	cf.save(hint_file)

static func hint() -> String:
	return "Hold a token or a square for more: copy, measure, point" + ("" if OS.has_feature("mobile") else " (or right-click it)")
