# The table's map as a still picture, for a phone held upright (no map there: the sheet and its
# questions only; the user, 2026-12-08). The map's picture with the tokens as they stand and each
# one's name over it; pinch (or the mouse wheel) to zoom, drag to look around. Nothing on it moves
# or is picked: it's for seeing who's where (the user's pick A in
# mockups/shots/app/portrait-map-pick-options.png), the list beside it does the choosing. The
# sheet's Map button shows it full screen (ui/table_map.gd).
#   var pic = MapStill.make(net, ch, t, picked)   # null without a table map; picked: id → true, shown in gold
#   pic.renew(net)   # the tokens (and map) as they are now, the view kept
# ask_area(): "Fireball · who's in it?" — the picture, the names to tick, Cancel / Cast on N.
extends Control

const K := preload("res://ui/kit.gd")
const MP := preload("res://core/map_photo.gd")
const Monsters := preload("res://core/monsters.gd")
const Themes := preload("res://ui/themes.gd")
const Area := preload("res://core/area.gd")
const SpellFx := preload("res://ui/fx/spell_fx.gd")
const AttackFx := preload("res://ui/fx/attack_fx.gd")
const MapShade := preload("res://ui/fx/map_shade.gd")
const RoughGround := preload("res://ui/fx/rough_ground.gd")
const MapThings := preload("res://ui/fx/map_things.gd")
const NameTags := preload("res://ui/name_tags.gd")
const MonsterNames := preload("res://core/monster_names.gd")
const Fight := preload("res://core/fight.gd")
const Bodies := preload("res://core/bodies.gd")
const Lying := preload("res://core/lying.gd")
const DEAD_RED := Color(0.91, 0.2, 0.2)  # as the map sideways (ui/map_view.gd)
const BAG_GOLD := Color(0.87, 0.66, 0.28)

signal done(r: Dictionary)
signal sight_changed  # this player's darkvision, with the map open, or a spell that lies there came, moved or went
signal tapped(at: Vector2i, tk: Dictionary)  # a tap (not a drag): the square, and the token there ({} for none)

var t: Dictionary
var tex: Texture2D
var _lit := {}  # the map's lights, for the flame on whoever has one a player cast (core/shine.gd)
var walls: Array = []  # the map's walls: its doors drawn for a player (MapShade.draw_doors)
var door_look := ""  # the map's own door look
var _stops: Array = []  # the same, its grates known, for an area spell (core/area.gd walled)
var dm_here := false
var g0 := Vector2.ZERO  # the grid's corner on the picture, px
var sq := Vector2(64, 64)  # a square on the picture, px
var _net = null  # the table, from renew()
var toks: Array = []  # a copy, as they stood when it opened (renew() takes them again)
var picked: Dictionary = {}  # token id → true: drawn in gold (the list's ticks)
var _scale := 1.0
var _off := Vector2.ZERO
var _fit_for := Vector2.ZERO
var _shown := []  # the squares show_squares brought into view, [a, b], until the view is moved by hand
var _own_view := false  # zoomed or dragged by hand since it was last fitted
var _touch := {}  # finger → where
var _pinch := 0.0
var _drag_from = null
var _tap_at = null  # where a press began, while it may still be a tap
var _tap_far := false  # it moved (a drag) or became a pinch: not a tap
# Moving your token (the Map screen, ui/table_map.gd): the squares lit, and a line at the top.
var lit: Dictionary = {}  # Vector2i → true
var _things := []  # the furniture (core/things.gd)
var _rough := {}  # rough ground (core/footing.gd): {Vector2i: true}
var lit2 := []  # more of them, paler: a Wall of Fire's hot side as it's drawn
var lit_col = null  # those squares' own colour (ui/wall_place.gd), else blue
var lit_fly := false  # flying: paler, as on the map sideways
var banner := ""
# An area spell (ask_area): its shape drawn on the picture (the user, 2026-12-09: Burning Hands'
# cone "didn't show" on the phone); a tap aims it (area_now).
var area_spec := {}
var aim = null  # Vector2, in squares: where the area points or sits
var me_tok := {}
var sq_feet := 5
var ch: Dictionary = {}  # this player's character (their darkvision)
var _shade: Control  # the fog and the dark over the picture (ui/fx/map_shade.gd), as on the map sideways
var _vision := -1  # this player's darkvision in feet, from their sheet (-1: not read yet)
var _vision_at := 0  # msec: when it was read

static func make(net, ch: Dictionary, theme: Dictionary, chosen: Dictionary = {}) -> Control:
	if net == null:
		return null
	var p = load("res://ui/map_still.gd").new()
	p.name = "MapStill"  # the debug log's name for a tap on it (core/trail.gd)
	p.t = theme
	p.picked = chosen
	p.ch = ch
	p.clip_contents = true
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	if not p.renew(net):
		p.free()
		return null
	return p

var _map_key := ""  # the map file and when it was written: a new map is loaded and fitted again

# The table's map and tokens as they are now (the open Map screen follows the table, ui/table_map.gd);
# false when the table has no map. Zoom and where it looks stay, unless the map itself changed.
func renew(net) -> bool:
	_net = net
	if not net.map_here():
		return false  # just joined, or back from a long sleep: not last week's map, or the one before
	var rec: Dictionary = net.host_rec()
	var path := str(rec.get("map", ""))
	if path == "" or not FileAccess.file_exists(path):
		return false
	var key := "%s@%d" % [path, FileAccess.get_modified_time(path)]
	if key != _map_key or tex == null:
		var img := Image.load_from_file(path)
		if img == null or img.is_empty():
			return false
		img.generate_mipmaps()
		tex = ImageTexture.create_from_image(img)
		_map_key = key
		_fit_for = Vector2.ZERO  # fitted again on this map
	var ts := Vector2(tex.get_size())
	var g: Dictionary = rec.get("grid", {}) if rec.get("grid") is Dictionary else {}
	if float(g.get("w", 0)) > 0:
		g0 = Vector2(float(g.get("x", 0)) * ts.x, float(g.get("y", 0)) * ts.y)
		sq = Vector2(float(g.w) * ts.x, float(g.get("h", g.w)) * ts.y)
	dm_here = net.is_dm()
	# A dead enemy that's off this screen's map isn't drawn, named or tapped here either (core/bodies.gd), nor on the
	# host's a player who isn't at the table (the map sideways has them at its edge, ui/map_view.gd _bench).
	toks = (rec.get("tokens", []) as Array).filter(func(tk): return not (tk is Dictionary) or (Bodies.look(tk, dm_here) != "gone" and (net.role != "host" or net.present(tk)))).duplicate(true)
	walls = MapShade.Walls.of(rec)
	_lit = {"lights": MapShade.Walls.lights_of(rec)}
	door_look = MapShade.Walls.door_tex(rec)
	_rough = MapShade.Walls.rough_of(rec)
	_things = MapThings.Things.good(rec)
	_stops = MapShade.Walls.sight_walls(rec, "burst")
	sq_feet = MP.feet(rec)
	_shade_renew(net, rec)
	if _fit_for == Vector2.ZERO and size.x > 0:
		_fit()
	queue_redraw()
	return true

# The fog and the dark, as on the map sideways (the review, 2026-12-10: the phone held upright
# showed the hidden rooms and the monsters in them): a monster a player doesn't see isn't drawn,
# named or listed here.
var _hid: Array = []  # those: an area spell holds them all the same (area_hid), and nobody stops on their square

# Again once a second at most, as the map sideways (ui/map_view.gd _computed): a Darkvision spell or goggles while the map
# is open (read once, the phone stayed dark until its picture was made anew: 2026-12-26). True when it's another.
func _read_vision() -> bool:
	if _vision >= 0 and Time.get_ticks_msec() - _vision_at < 1000:
		return false
	_vision_at = Time.get_ticks_msec()
	var was := _vision
	_vision = MapShade.darkvision(ch)
	return _vision != was

func _shade_renew(net, rec: Dictionary) -> void:
	if _shade == null:
		_shade = MapShade.new()
	if _shade.get_parent() == null and _back != null:
		_back.add_child(_shade)
	var dm: bool = net.is_dm()
	var me := {}
	for tk in toks:
		if tk is Dictionary and tk.get("me", false):
			me = tk
	_hid = []
	_read_vision()
	_shade.eyes = MapShade.Veils.of_sheet(ch) if not dm and MapShade.Veils.of(rec).size() else {}
	_shade.lies = Lying.on(net, rec, toks)
	_lies_sig = Lying.sig(net)
	_shade.renew(rec, toks, tex, -g0 / sq, (Vector2(tex.get_size()) - g0) / sq, dm, me, _vision if not dm else 0, MapShade.Look.mine(rec, me))
	_shade.visible = _shade.fog_img != null or _shade.light_img != null or MapShade.Veils.of(rec).size() > 0 or _shade.lies.size() > 0
	if not dm and not _shade.unseen.is_empty():  # (one the DM hides by hand too, on a map with no fog)
		var keep := []
		for i in toks.size():
			(_hid if _shade.unseen.has(i) else keep).append(toks[i])
		toks = keep

func _ready() -> void:
	# The map's picture is drawn behind, by its own layer, so a spell's effect can play between it
	# and the tokens (the tokens stay in sight, as on the map sideways).
	_back = Control.new()
	_back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_back.show_behind_parent = true
	_back.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_back.draw.connect(_draw_back)
	add_child(_back, false, Node.INTERNAL_MODE_FRONT)
	draw.connect(_back.queue_redraw)
	if _shade != null and _shade.get_parent() == null:
		_back.add_child(_shade)
	SpellFx.warm_up.call_deferred(self)  # the spell effects ready before the first one plays
	resized.connect(func():
		if size != _fit_for:
			var was := _fit_for
			if _shown.size() and lit.size():  # your turn's bar stepped aside for the lit squares: they fill the new room
				show_squares(_shown[0], _shown[1])
			elif _own_view and was.x == size.x:  # looked at by hand: what's in the middle stays there
				_off += (size - was) / 2.0
			else:
				_fit()
			_fit_for = size
		queue_redraw())
	# Areas cast at the table flash on the picture too (the user, 2026-12-09: the pegboard showed none).
	var net = get_tree().root.get_node_or_null("TableNet")
	if net != null:
		for e in net.combat_log:
			if str(e.get("k", "")) in ["area", "heal", "fx"] and net.line_age(e) >= 1.0:
				_flash_seen[str(e.get("id", ""))] = true  # only the new ones
	set_process(true)

# ---------- areas cast at the table: the spell's effect, as on the map sideways ----------
# (ui/fx/spell_fx.gd: its look in the area's shape, coloured by its damage type); a spell with
# none: the shape flashes and fades.
const FLASH_S := 2.2
var _back: Control  # the map's picture, behind the effects
var _flashes: Array = []  # [{area, t0, fx, dt, feet, mid, rect, from}]
var _swings: Array = []  # attacks playing (ui/fx/attack_fx.gd start)
var _flash_seen := {}
var _flash_check := 0.0
var _lies_sig := 0

func _process(d: float) -> void:
	_aura_step(d)
	if _shade != null:
		_shade.step(d)
	_flash_check += d
	if _flash_check >= 0.4:
		_flash_check = 0.0
		var net = get_tree().root.get_node_or_null("TableNet") if is_inside_tree() else null
		if net != null and _shade != null and _shade.visible and not dm_here and _read_vision():
			renew(net)
			sight_changed.emit()
		elif net != null and tex != null and _lies_sig != Lying.sig(net):  # a Web cast, a Moonbeam moved, one over
			renew(net)
			sight_changed.emit()
		if net != null:
			for e in net.combat_log:
				var id := str(e.get("id", ""))
				if str(e.get("k", "")) in ["heal", "fx"] and not _flash_seen.has(id):
					_flash_seen[id] = true
					if e.has("auras"):
						queue_redraw()  # a ring on, or off (_draw_auras)
					if net.line_age(e) < 8.0 and not e.get("undone", false):
						_token_fx(e, net)
					continue
				if str(e.get("k", "")) == "area" and not _flash_seen.has(id):
					_flash_seen[id] = true
					if net.line_age(e) < 8.0 and not e.has("wall"):
						var f := {"area": Area.from_entry(e), "t0": Time.get_ticks_msec(), "fx": str(e.get("fx", "")),
							"dt": str(e.get("dt", "")), "feet": int(e.get("feet", 20))}
						if e.has("mx"):
							f["mid"] = Vector2(float(e.mx), float(e.my))
							if e.has("fc"):
								f["from"] = Vector2(float(e.fc), float(e.get("fr", 0)))  # it flies there first
						if SpellFx.shader(f.fx) != null:
							var r := ColorRect.new()
							r.mouse_filter = Control.MOUSE_FILTER_IGNORE
							r.show_behind_parent = true
							r.visible = not f.has("from")
							r.material = SpellFx.material(f.fx, f.dt, f.area)
							add_child(r, false, Node.INTERNAL_MODE_FRONT)
							f["rect"] = r
						_flashes.append(f)
	if not _flashes.is_empty() or not _swings.is_empty():
		queue_redraw()

# An attack (ui/fx/attack_fx.gd): from the attacker's token to its target's, on this picture.
func _attack_in(e: Dictionary, net) -> void:
	if net.line_age(e) > AttackFx.FRESH:
		return
	var a := {}
	var b := {}
	for tk in toks:
		if not (tk is Dictionary and tk.has("c")):
			continue
		var id := str(tk.get("id", ""))
		if id != "" and id == str(e.get("from_id", "")):
			a = tk
		if id != "" and id == str(e.get("to_id", "")):
			b = tk
	if a.is_empty() or b.is_empty() or a == b:
		return
	_swings.append(AttackFx.start(e, a, b))

# A heal, a teleport, a Wild Shape (ui/fx/spell_fx.gd token_effects): on the token, 3 squares wide.
func _token_fx(e: Dictionary, net) -> void:
	if str(e.get("fx", "")) == "attack":
		_attack_in(e, net)
		return
	for x in SpellFx.token_effects(e, toks, str(net.device_id())):
		if SpellFx.shader(str(x.fx)) == null:
			continue
		var life := SpellFx.life_for(str(x.fx))
		var r := ColorRect.new()
		r.mouse_filter = Control.MOUSE_FILTER_IGNORE
		r.show_behind_parent = true
		r.visible = false
		r.material = SpellFx.material(str(x.fx), "", {"shape": "sphere"}, life, bool(x.arriving))
		add_child(r, false, Node.INTERNAL_MODE_FRONT)
		var n := _span(x.tk) if not (x.tk as Dictionary).is_empty() else 1
		var f := {"tok": n, "sq": x.sq, "t0": Time.get_ticks_msec() + int(float(x.delay) * 1000.0), "rect": r, "life": life,
			"tid": str((x.tk as Dictionary).get("id", ""))}
		if x.has("shape_from"):
			f["shape_from"] = str(x.shape_from)
		_flashes.append(f)

# While a Wild Shape's swirl rises, the token's picture before it: the beast's key, "" for their
# own, null when none plays (as on the map sideways, ui/map_view.gd _shape_hold).
func _shape_hold(tk: Dictionary):
	var id := str(tk.get("id", "-"))
	for f in _flashes:
		if str(f.get("tid", "")) == id and f.has("shape_from"):
			if float(Time.get_ticks_msec() - int(f.t0)) / 1000.0 < float(f.life) * 0.45:
				return str(f.shape_from)
	return null

# A token's picture: a creature's own, a player's beast while they're in Wild Shape (the review,
# 2026-12-09: the druid stayed initials on the phone), else the player's portrait, as on the map
# sideways (the gauntlet, 2026-12-15: Holt's upright phone drew "Ho" and "Er" while every other
# screen had their faces). null: initials.
func _pic_of(tk: Dictionary, net) -> Texture2D:
	var MV = load("res://ui/map_view.gd")
	if str(tk.get("art", "")) != "":
		return MV.monster_pic(str(tk.art))
	if net == null:
		return null
	var o := str(tk.get("owner", ""))
	if o == "" and tk.get("me", false):
		o = str(net.device_id())  # the host's own token, on the host's device
	if o == "":
		return null
	var hold = _shape_hold(tk)
	var key: String = str(hold) if hold != null else str(net.shape_of(o))
	if key != "" and MV.monster_pic(key) != null:
		return MV.monster_pic(key)
	if tk.get("me", false) or o == str(net.device_id()):
		var mine: Texture2D = load("res://core/portraits.gd").texture(str(ch.get("id", ""))) if not ch.is_empty() else null
		if mine != null:
			return mine
	return net.pic_texture(o)

# A player's token: "" (up), "down", "stable" or "dead": yours from your sheet; another player's on
# the DM's device from their sheet, else from the fight they're in or as their device last told the
# table, between fights too (core/table_net.gd down_of).
# Worked out again only when that sheet's damage or saves change (drawn every frame).
var _pdown := {}  # "me" or the owner's device → [the sheet's damage and saves, the state]
func _player_down(tk: Dictionary, net) -> String:
	if str(tk.get("art", "")) != "":
		return ""
	var key := ""
	var sh: Dictionary = {}
	if tk.get("me", false) or (net != null and str(tk.get("owner", "")) == str(net.device_id()) and str(tk.get("owner", "")) != ""):
		key = "me"
		sh = ch if not load("res://core/table_net.gd").is_dm_profile(ch) else {}
	else:
		key = str(tk.get("owner", ""))
		if key == "" or net == null:
			return ""
		if net.is_dm() and str(net.role) != "":
			sh = net.sheet_for(key)
		if sh.is_empty():
			return net.down_of(key, tk)  # the fight they're in, else as their device last told the table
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

func _draw_flashes() -> void:
	var now := Time.get_ticks_msec()
	var keep := []
	for f in _flashes:
		var age := float(now - int(f.t0)) / 1000.0
		var rect = f.get("rect")
		if f.has("tok"):  # on one token
			if age > float(f.life):
				if is_instance_valid(rect):
					rect.queue_free()
				continue
			keep.append(f)
			if is_instance_valid(rect):
				rect.visible = age >= 0.0
				var side: float = sq.x * _scale * 3.0 * float(f.tok)
				var mid: Vector2 = _off + (g0 + (f.sq + Vector2(f.tok, f.tok) * 0.5) * sq) * _scale
				rect.position = mid - Vector2(side, side) / 2.0
				rect.size = Vector2(side, side)
				(rect.material as ShaderMaterial).set_shader_parameter("age", maxf(age, 0.0))
			continue
		if f.has("from"):  # the bead first, as on the map sideways
			age -= SpellFx.FLY
			if is_instance_valid(rect):
				rect.visible = age >= 0.0
			if age < 0.0:
				keep.append(f)
				SpellFx.bead(self, _off + (g0 + f.from * sq) * _scale, _off + (g0 + f.mid * sq) * _scale, 1.0 + age / SpellFx.FLY, K.S)
				continue
		if age > (SpellFx.LIFE if rect != null else FLASH_S):
			if rect != null and is_instance_valid(rect):
				rect.queue_free()
			continue
		keep.append(f)
		var al := clampf(1.0 - age / FLASH_S, 0.0, 1.0)
		var a: Dictionary = f.area
		var col := Color(1.0, 0.5, 0.15)
		var to := func(q: Vector2) -> Vector2: return _off + (g0 + q * sq) * _scale
		if rect != null and is_instance_valid(rect):
			var rr := SpellFx.rect_for(a, sq_feet, to, sq.x * _scale, f.get("mid"), int(f.feet))
			rect.position = rr.position
			rect.size = rr.size
			(rect.material as ShaderMaterial).set_shader_parameter("age", age)
		elif str(a.get("shape", "sphere")) == "sphere":
			var rad := float(a.get("size", 20)) / sq_feet * sq.x * _scale * (0.6 + 0.4 * minf(1.0, age * 3.0))
			draw_circle(to.call(a.at), rad, Color(col, 0.35 * al))
			draw_arc(to.call(a.at), rad, 0, TAU, 96, Color(col, 0.9 * al), 3.0 * K.S, true)
		else:
			var pts := PackedVector2Array()
			for q in Area.outline(a, sq_feet):
				pts.append(to.call(q))
			if pts.size() >= 3:
				draw_colored_polygon(pts, Color(col, 0.35 * al))
				pts.append(pts[0])
				draw_polyline(pts, Color(col, 0.9 * al), 3.0 * K.S, true)
	_flashes = keep

# ---------- rings that stay on a token while a spell lasts (as on the map sideways, ui/map_view.gd) ----------
# Between the map and the tokens, as the effects are. Each player's from their device's line
# (core/table_net.gd auras_of), yours too.
var _aura_rects := {}  # "token id|spell" → its ColorRect
var _aura_t := 0.0
var _aura_set := 0.0

func _draw_auras() -> void:
	var net = get_tree().root.get_node_or_null("TableNet") if is_inside_tree() else null
	var seen := {}
	if net != null:
		for tk in toks:
			if not (tk is Dictionary and tk.has("c")):
				continue
			var dev := str(net.device_id()) if tk.get("me", false) else str(tk.get("owner", ""))
			for a in net.auras_of(dev) if dev != "" else net.mon_auras(tk):
				var key := "%s|%s" % [str(tk.get("id", "")), str(a.get("name", ""))]
				seen[key] = true
				var sig := JSON.stringify(a)
				var r = _aura_rects.get(key)
				if not (is_instance_valid(r) and r is ColorRect) or str(r.get_meta("sig", "")) != sig:
					if is_instance_valid(r) and r is ColorRect:
						r.queue_free()
					r = ColorRect.new()
					r.mouse_filter = Control.MOUSE_FILTER_IGNORE
					r.show_behind_parent = true
					r.material = SpellFx.aura_material(a)
					r.set_meta("sig", sig)
					(r.material as ShaderMaterial).set_shader_parameter("t", _aura_t)
					add_child(r, false, Node.INTERNAL_MODE_FRONT)
					_aura_rects[key] = r
				var mid: Vector2 = _off + _at(tk) * _scale
				var tr: float = maxf(sq.x * _scale * 0.42 * _span(tk), 8 * K.S)
				var pl: Array = SpellFx.aura_place(a, mid, tr, sq.x * _scale, sq_feet, _span(tk))
				r.position = pl[0].position
				r.size = pl[0].size
				(r.material as ShaderMaterial).set_shader_parameter("ring", pl[1])
				(r.material as ShaderMaterial).set_shader_parameter("inner", pl[2])
	for key in _aura_rects.keys():
		if not seen.has(key):
			if is_instance_valid(_aura_rects[key]):
				_aura_rects[key].queue_free()
			_aura_rects.erase(key)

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

func _span(tk: Dictionary) -> int:
	return Monsters.squares(Monsters.token_size(tk))

func _at(tk: Dictionary) -> Vector2:  # the token's middle on the picture, px
	var n := _span(tk)
	var off := AttackFx.offset(_swings, str(tk.get("id", ""))) if not _swings.is_empty() else Vector2.ZERO  # a dodge, a flinch
	return g0 + (Vector2(float(tk.get("c", 0)), float(tk.get("r", 0))) + Vector2(n, n) * 0.5 + off) * sq

# Opens on the tokens: all of them in view with a little room around, not the whole map.
func _fit() -> void:
	_fit_for = size
	_shown = []
	_own_view = false
	if size.x <= 0 or tex == null:
		return
	var box := Rect2()
	var first := true
	for tk in toks:
		if tk is Dictionary and tk.has("c"):
			var p := _at(tk)
			if first:
				box = Rect2(p, Vector2.ZERO)
				first = false
			else:
				box = box.expand(p)
	if first:
		box = Rect2(Vector2.ZERO, Vector2(tex.get_size()))
	box = box.grow_individual(sq.x * 2.5, sq.y * 3.5, sq.x * 2.5, sq.y * 2.0)  # room for the names around them
	# Aiming a spell cast at a distance: its whole range in view too, as far as the map goes (the
	# review, 2026-12-09: Fireball's 150 ft went past the edges of the zoomed picture).
	var rng := int(area_spec.get("range", 0))
	if rng > 0 and not area_spec.get("from_self", false) and not me_tok.is_empty():
		var rr := float(rng) / sq_feet * sq.x
		var ring := Rect2(_at(me_tok) - Vector2(rr, rr), Vector2(rr, rr) * 2.0).intersection(Rect2(Vector2.ZERO, Vector2(tex.get_size())))
		if ring.has_area():
			box = box.merge(ring)
	if area_spec.has("cloud"):  # and 2024's Call Lightning's cloud
		var cr := Vector2.ONE * float(Area.CLOUD_FT) / sq_feet
		var under := Rect2(g0 + (Area.cloud_at(area_spec) - cr) * sq, cr * 2.0 * sq).intersection(Rect2(Vector2.ZERO, Vector2(tex.get_size())))
		if under.has_area():
			box = box.merge(under)
	_scale = minf(size.x / box.size.x, size.y / box.size.y)
	_off = size / 2.0 - box.get_center() * _scale

# How the names show (the review, 2026-12-08: side by side they ran into each other, "Khe Owl lk").
# The user's pick, 2026-12-08 (option C): each token's ring its own colour, its name's label the
# same colour, and a name that would cover another name or a token moves beside it, with a line.
const RINGS := ["#d94f4f", "#4f8fd9", "#4fb36b", "#d9a84f", "#9b5fd0", "#e07bb5", "#5fc9c9", "#e0e0e0"]

# Each token's ring colour: its own (a player's, one the DM picked), else one from the list; one
# too like an earlier token's (two reds) takes the list's next colour unlike them all. Nobody's is
# gold here: gold is what's ticked (the review, 2026-12-09: an Ogre's gold ring looked picked).
func _rings() -> Array:
	var out := []
	var gold: Color = t.accent if t.has("accent") else Color("#d9a84f")
	for tk in toks:
		var c := str(tk.get("color", "")) if tk is Dictionary else ""
		var col := Color(c) if c != "" else Color(RINGS[out.size() % RINGS.size()])
		if tk is Dictionary and tk.has("of") and c != "":
			out.append(col)  # a summoned weapon: its caster's colour, the same on purpose
			continue
		if _near(col, gold) or out.any(func(o): return _near(o, col)):
			for k in RINGS.size():
				var p := Color(RINGS[(out.size() + k) % RINGS.size()])
				if not _near(p, gold) and not out.any(func(o): return _near(o, p)):
					col = p
					break
		out.append(col)
	return out

# A token's ring on this picture, for the list under it: the same colour beside the same name (the
# user, 2026-12-09: "the list needs the same ring colors").
func ring_for(id: String) -> Color:
	var rings := _rings()
	for i in toks.size():
		if toks[i] is Dictionary and str(toks[i].get("id", "")) == id:
			return rings[i]
	return Color(1, 1, 1, 0.5)

static func _near(a: Color, b: Color) -> bool:
	return Vector3(a.r - b.r, a.g - b.g, a.b - b.b).length() < 0.22

func _draw_back() -> void:
	if tex == null:
		return
	_back.draw_rect(Rect2(Vector2.ZERO, size), Color(t.bg.fill, 1.0))
	_back.draw_set_transform(_off, 0.0, Vector2(_scale, _scale))
	_back.draw_texture(tex, Vector2.ZERO)
	_back.draw_set_transform(Vector2.ZERO)
	if _rough.size():
		RoughGround.draw(_back, _rough, _off + g0 * _scale, sq * _scale, Rect2(Vector2.ZERO, size), false, K.S)
	MapThings.draw(_back, _things, _off + g0 * _scale, sq * _scale, Rect2(Vector2.ZERO, size))
	if _shade != null:
		_shade.lay(Rect2(_off, Vector2(tex.get_size()) * _scale))

func _draw() -> void:
	if tex == null:
		return
	# The squares you can reach: the map sideways' blue (paler flying), so both look alike.
	var cell := sq * _scale
	var lc: Color = lit_col if lit_col != null else (Color(0.62, 0.8, 1.0) if lit_fly else Color(0.35, 0.6, 0.95))
	for q in lit2:
		draw_rect(Rect2(_off + (g0 + Vector2(q) * sq) * _scale + Vector2.ONE, cell - Vector2.ONE * 2.0), Color(lc, 0.26))
	for q in lit:
		var o: Vector2 = _off + (g0 + Vector2(q) * sq) * _scale
		var r := Rect2(o + Vector2.ONE * 2.0, cell - Vector2.ONE * 4.0)
		draw_rect(r, Color(lc, 0.55 if lit_col != null else (0.16 if lit_fly else 0.24)))
		draw_rect(r, Color(lc, 0.6), false, 1.5 * K.S)
	if not dm_here and not walls.is_empty():
		MapShade.draw_doors(self, walls, func(p: Vector2) -> Vector2: return _off + (g0 + p * sq) * _scale,
			Color(t.accent if t.has("accent") else Color("#d9a84f"), 0.95), _shade if _shade != null and _shade.visible else null, door_look)
	_draw_area()
	_draw_flashes()
	_draw_auras()
	var spells := []  # the names of what lies there: a token's goes beside them
	if _shade != null and _shade.visible:
		var px := func(p: Vector2) -> Vector2: return _off + (g0 + p * sq) * _scale
		_shade.veil.names(self, _shade, t.fb, px, K.S)
		spells = _shade.veil.name_spots(_shade, t.fb, px, K.S).map(func(x): return x[2])
	var f: Font = t.fb
	var fs := int(12 * K.S)
	var names := []  # [token's middle, its radius, name, its colour, picked]
	var rings := _rings()
	var net = get_tree().root.get_node_or_null("TableNet") if is_inside_tree() else null
	for i in _bags_first():
		var tk: Dictionary = toks[i]
		var at: Vector2 = _off + _at(tk) * _scale
		var r: float = maxf(sq.x * _scale * 0.42 * _span(tk), 8 * K.S)
		var on := picked.has(str(tk.get("id", "")))
		var body := Bodies.look(tk, dm_here)
		if body == "bag":
			_draw_bag(at, maxf(sq.x * _scale * 0.31, 8 * K.S))
			continue
		var pts := PackedVector2Array()
		var uvs := PackedVector2Array()
		for k in 28:
			var a := TAU * k / 28.0
			pts.append(at + Vector2(cos(a), sin(a)) * r)
			uvs.append(Vector2(0.5, 0.45) + Vector2(cos(a), sin(a)) * 0.5)
		var hid: bool = dm_here and MapShade.veiled(tk)  # the DM hides it from the players: dimmed here, with its eye
		var fa := 0.35 if Fight.invisible(tk, net, ch) else (0.6 if hid else 1.0)  # invisible: faded, as on the big map
		draw_colored_polygon(pts, Color(0, 0, 0, 0.4 * fa))
		var pic: Texture2D = _pic_of(tk, net)
		var col := Color(str(tk.get("color", "#9a9aa6")))
		if pic != null:
			draw_colored_polygon(pts, Color(1, 1, 1, fa), uvs, pic)
		else:
			draw_colored_polygon(pts, Color(col, fa))
			var ini := _initials(str(tk.get("name", "")))
			var isz := int(maxf(8, r * 0.8))
			var iw := f.get_string_size(ini, HORIZONTAL_ALIGNMENT_LEFT, -1, isz).x
			draw_string(f, at + Vector2(-iw / 2.0, isz * 0.36), ini, HORIZONTAL_ALIGNMENT_LEFT, -1, isz, Color(0.08, 0.08, 0.1) if col.get_luminance() > 0.55 else Color.WHITE)
		if tk.has("hp") and int(tk.hp) <= 0:
			draw_colored_polygon(pts, Color(0.05, 0.05, 0.07, 0.55))
		# A player down at 0 HP darkened, a skull once dead, as on the map sideways (the gauntlet,
		# 2026-12-15: Eri dead after three failed saves still looked alive on Holt's phone).
		var pd := _player_down(tk, net)
		if pd != "":
			draw_colored_polygon(pts, Color(0.05, 0.05, 0.07, 0.55))
		var dead := body == "skull" or pd == "dead"
		if dead:
			K.draw_glyph(self, "skull", Color(0.96, 0.93, 0.88, fa), r / K.S, 1.5, at)  # as big as the map sideways draws it
		var ring := pts.duplicate()
		ring.append(pts[0])
		var rc: Color = Color(DEAD_RED if dead else rings[i], fa)
		if not on:
			draw_polyline(ring, Color(0, 0, 0, 0.7), 5.0 * K.S, true)  # dark edge: the colour shows on any map
			draw_polyline(ring, rc, 3.0 * K.S, true)
		else:
			draw_polyline(ring, t.accent, 3.0 * K.S, true)
		if MapShade.Walls.token_light(tk) != "" or MapShade.Walls.light_on_it(_lit, tk) != "":
			MapShade.flame(self, at + Vector2(r * 0.74, r * 0.74), maxf(r * 0.36, 6 * K.S))  # it carries a light
		if hid:
			load("res://ui/map_eye.gd").draw(self, t, at, r, true, true)  # (a mark: no tap shows it here)
		var hn: int = load("res://core/hide.gd").on_token(tk, net, ch)
		if hn > 0:
			load("res://ui/map_eye.gd").draw_hid(self, t, at, r, hn)
		names.append([at, r, MonsterNames.short(str(tk.get("name", "?"))), rc, on])  # "Kenny (Bandit)" → "Kenny"
	var arrow := my_arrow()
	if not arrow.is_empty():
		load("res://ui/guard_look.gd").draw_arrow(self, arrow.col, arrow.at, _shade.way, arrow.r)
	# The names last, over every token, each where it meets no other name (top ones first; placed by
	# ui/name_tags.gd, which the map sideways shares).
	names.sort_custom(func(x, y): return x[0].y < y[0].y or (x[0].y == y[0].y and x[0].x < y[0].x))
	var th := fs * 1.45
	var spots := NameTags.place(names.map(func(n): return [n[0], n[1], f.get_string_size(str(n[2]), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + 12 * K.S]), th, false, spells)
	for k in names.size():
		var n: Array = names[k]
		var at: Vector2 = n[0]
		var r: float = n[1]
		var box: Rect2 = spots[k][0]
		var moved: bool = spots[k][1]
		var on: bool = n[4]
		var bg: Color = t.accent if on else Color(n[3], 0.95)
		var fg: Color = Color(t.bg.fill) if on else (Color(0.08, 0.08, 0.1) if bg.get_luminance() > 0.5 else Color.WHITE)
		if moved:
			# Not right above its token: a thin line to it.
			var ends := NameTags.line_ends(box, at, r)
			draw_line(ends[0], ends[1], bg, 1.5 * K.S, true)
		var sb := StyleBoxFlat.new()
		sb.bg_color = bg
		sb.set_corner_radius_all(int(6 * K.S))
		if not on:
			sb.border_color = Color(0, 0, 0, 0.6)
			sb.set_border_width_all(int(1 * K.S))
		draw_style_box(sb, box)
		draw_string(f, Vector2(box.position.x + 6 * K.S, box.position.y + th * 0.72), str(n[2]), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, fg)
	_draw_swings()
	_draw_banner()

# The tokens on the map in the order they're drawn: the loot bags under everyone's feet, as sideways.
func _bags_first() -> Array:
	var bags := []
	var steeds := []  # (under their riders, as on the big map)
	var rest := []
	for i in toks.size():
		if toks[i] is Dictionary and toks[i].has("c"):
			(bags if Bodies.look(toks[i], dm_here) == "bag" else steeds if toks[i].get("steed", false) == true else rest).append(i)
	return bags + steeds + rest

# Where an enemy fell (core/bodies.gd): a small loot bag, no name.
func _draw_bag(at: Vector2, r: float) -> void:
	draw_circle(at + Vector2(0, r * 0.12), r * 1.05, Color(0, 0, 0, 0.45))
	draw_circle(at, r, Color(0.08, 0.08, 0.1, 0.92))
	draw_arc(at, r, 0, TAU, 32, Color(BAG_GOLD, 0.95), 1.6 * K.S, true)
	K.draw_glyph(self, "bag", BAG_GOLD, r / K.S, 1.25, at)

# The attacks playing (ui/fx/attack_fx.gd), over the tokens and their names.
func _draw_swings() -> void:
	_swings = _swings.filter(func(p): return not AttackFx.done(p))
	if _swings.is_empty():
		return
	var to_px := func(q: Vector2) -> Vector2: return _off + (g0 + q * sq) * _scale
	for p in _swings:
		AttackFx.draw(self, p, to_px, sq.x * _scale)

# The area spell's shape, as the map sideways draws it (ui/area_place.gd draw_on): orange, see-through.
func _draw_area() -> void:
	var a := _walled(MapShade.seen_part.bind(_shade))  # drawn by the walls this player sees; area_ids has them all
	if a.is_empty():
		return
	var to := func(q: Vector2) -> Vector2: return _off + (g0 + q * sq) * _scale
	# The spell's range around you (blue), as on the laptop's map (ui/area_place.gd draw_on); the
	# area goes grey when it's past it.
	var rng := int(area_spec.get("range", 0))
	if rng > 0 and not me_tok.is_empty() and not area_spec.get("from_self", false):
		draw_arc(to.call(_mid_of(me_tok)), float(rng) / sq_feet * sq.x * _scale, 0, TAU, 96, Color(0.5, 0.7, 1.0, 0.6), 2.0 * K.S, true)
	if area_spec.has("cloud"):
		draw_arc(to.call(Area.cloud_at(area_spec)), float(Area.CLOUD_FT) / sq_feet * sq.x * _scale, 0, TAU, 96, Area.CLOUD_RING, 2.5 * K.S, true)
	var edge := Color(0.6, 0.6, 0.6, 0.9) if area_far() else Color(1.0, 0.6, 0.2, 0.95)
	var sqs = Area.squares(a, sq_feet)
	if sqs != null:
		load("res://ui/area_place.gd").draw_squares(self, sqs, to, edge)
		if a.has("at"):
			draw_circle(to.call(a.at), 4 * K.S, Color(1.0, 0.8, 0.5))
		return
	if str(a.shape) == "sphere":
		var at: Vector2 = to.call(a.at)
		var rad := float(a.size) / sq_feet * sq.x * _scale
		draw_circle(at, rad, Color(edge, 0.2))
		draw_arc(at, rad, 0, TAU, 96, edge, 2.5 * K.S, true)
		draw_circle(at, 4 * K.S, Color(1.0, 0.8, 0.5))
		return
	var pts := PackedVector2Array()
	for q in Area.outline(a, sq_feet):
		pts.append(to.call(q))
	if pts.size() < 3:
		return
	draw_colored_polygon(pts, Color(edge, 0.2))
	pts.append(pts[0])
	draw_polyline(pts, edge, 2.5 * K.S, true)

func _span_of(tk: Dictionary) -> int:
	return _span(tk) if not tk.is_empty() else 1

func _mid_of(tk: Dictionary) -> Vector2:
	return Vector2(float(tk.get("c", 0)), float(tk.get("r", 0))) + Vector2.ONE * _span_of(tk) * 0.5

# The area as it's aimed now, in squares (core/area.gd covers), as ui/area_place.gd _area works it
# out: a cone or line from your token toward the aim, a cube beside you (from yourself) or on the
# aim, a sphere on you (from yourself) or on the aim. {} with no area or no aim.
func area_now(known := Callable()) -> Dictionary:
	if area_spec.is_empty() or aim == null:
		return {}
	var shape := str(area_spec.get("shape", "sphere"))
	var size := int(area_spec.get("size", 20))
	var from_self: bool = area_spec.get("from_self", false) == true
	match shape:
		"cone", "line":
			var mid := _mid_of(me_tok) if not me_tok.is_empty() else (aim as Vector2)
			var d: Vector2 = (aim as Vector2) - mid
			var dir := d.normalized() if d.length() > 0.01 else Vector2(1, 0)
			var half := _span_of(me_tok) * 0.5 if not me_tok.is_empty() else 0.0
			return {"shape": shape, "size": size, "width": int(area_spec.get("width", 5)), "at": mid + dir * half, "dir": dir}
		"cube":
			var n := maxi(1, int(round(float(size) / sq_feet)))
			var want: Vector2 = (aim as Vector2) - Vector2(n, n) / 2.0
			if from_self and not me_tok.is_empty():
				return {"shape": "cube", "size": size, "box": Area.cube_beside(Vector2i(int(me_tok.c), int(me_tok.r)), _span_of(me_tok), n, want)}
			return _placed({"shape": "cube", "size": size, "box": Rect2(Vector2(roundf(want.x), roundf(want.y)), Vector2(n, n))}, known)
	if from_self and not me_tok.is_empty():
		return {"shape": "sphere", "size": size, "at": _mid_of(me_tok)}
	return _placed({"shape": "sphere", "size": size, "at": aim}, known)

# Not past a wall (core/area.gd placed).
func _placed(a: Dictionary, known: Callable) -> Dictionary:
	return a if me_tok.is_empty() else Area.placed(a, _stops, Rect2i(int(me_tok.c), int(me_tok.r), _span_of(me_tok), _span_of(me_tok)), known)

# It stops short at a wall this player sees (ui/area_place.gd says it too).
func area_short() -> bool:
	return area_now(MapShade.seen_part.bind(_shade)).get("short", false)

# 2024's Call Lightning past its cloud, in words, or "" (ui/area_place.gd says it too).
func area_cloudy() -> String:
	return Area.cloud_words(area_spec, area_now(MapShade.seen_part.bind(_shade)), sq_feet)

# The same, stopped by the map's walls (as ui/area_place.gd _walled): who's in it, and what's coloured.
func _walled(known := Callable()) -> Dictionary:
	return Area.walled(area_now(known), _stops, sq_feet, null if me_tok.is_empty() else _mid_of(me_tok), area_spec.get("from_self", false) == true, area_spec.get("round", false) == true, known)

# How far the area is from you, in feet (-1: no area, or no token of yours).
func area_away_ft() -> int:
	var a := area_now()
	if a.is_empty() or me_tok.is_empty():
		return -1
	return Area.feet_from(me_tok, a, sq_feet)  # the table's count, to the area's point (as ui/area_place.gd)

# Past the spell's range (ui/area_place.gd _far): a spell from yourself never is.
func area_far() -> bool:
	var rng := int(area_spec.get("range", 0))
	return rng > 0 and not area_spec.get("from_self", false) and area_away_ft() > rng

# The tokens' ids the area covers now (not you, for a cone, line or cube from yourself).
func area_ids() -> Array:
	var a := _walled()
	if a.is_empty():
		return []
	var skip := toks.find(me_tok) if area_spec.get("from_self", false) == true or str(a.shape) in ["cone", "line"] else -1
	var out := []
	for i in Area.in_area(toks, a, sq_feet, func(tk): return _span_of(tk), skip):
		if not Area.nobody(_net, toks[i]):
			out.append(str(toks[i].get("id", "")))
	return out

# The tokens the area covers that this player doesn't see, as on the map sideways (ui/area_place.gd _inside): not
# marked, listed or counted here; the DM's device gets them as "unseen" (ui/sheet.gd _send_area).
func area_hid() -> Array:
	var a := _walled()
	if a.is_empty():
		return []
	return Area.in_area(_hid, a, sq_feet, func(tk): return _span_of(tk), -1).map(func(i): return _hid[i]).filter(func(tk): return not Area.nobody(_net, tk))

# The line at the top while moving ("Walk · 20 ft left · tap a lit square").
func _draw_banner() -> void:
	if banner == "":
		return
	var f: Font = t.fb
	var fs := int(14 * K.S)
	var tw := f.get_string_size(banner, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var h := fs * 1.9
	var box := Rect2(Vector2((size.x - tw) / 2.0 - 12 * K.S, 8 * K.S), Vector2(tw + 24 * K.S, h))
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(t.bg.fill, 0.92)
	sb.border_color = t.accent
	sb.set_border_width_all(int(1.5 * K.S))
	sb.set_corner_radius_all(int(h / 2.0))
	draw_style_box(sb, box)
	draw_string(f, Vector2(box.position.x + 12 * K.S, box.position.y + h * 0.66), banner, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, t.text)

# The square under a point on the picture, and the token there ({} for none).
func square_at(p: Vector2) -> Vector2i:
	var q := ((p - _off) / _scale - g0) / sq
	return Vector2i(floori(q.x), floori(q.y))

# The debug log (core/trail.gd): a tap's square and the token there ("square 12,7 · Goblin").
func trail_where(p: Vector2) -> String:
	if tex == null:
		return ""
	var q := square_at(p)
	var tk := token_at(p)
	return "square %d,%d" % [q.x, q.y] + (" · " + str(tk.get("name", "a token")) if not tk.is_empty() else "")

func token_at(p: Vector2) -> Dictionary:
	var best := {}
	var bd := INF
	var under := func(tk: Dictionary) -> int: return 0 if Bodies.look(tk, dm_here) == "bag" else (1 if tk.get("steed", false) == true else 2)
	for i in _bags_first():
		var tk: Dictionary = toks[i]
		var lower: int = 0 if best.is_empty() else under.call(tk) - under.call(best)
		var d := (_off + _at(tk) * _scale).distance_to(p)
		var r: float = maxf(sq.x * _scale * 0.5 * _span(tk), 14 * K.S)  # a finger's room on a small token
		# Whoever stands on a bag before the bag, and a steed's rider before the steed.
		if d <= r and lower >= 0 and (d < bd or lower > 0):
			bd = d
			best = tk
	return best

# The view on these squares (a token's reach): all of them, with a square's room around.
func show_squares(a: Vector2i, b: Vector2i) -> void:
	if size.x <= 0 or tex == null:
		return
	_shown = [a, b]
	_own_view = false
	var box := Rect2(g0 + Vector2(a) * sq, Vector2(b - a + Vector2i.ONE) * sq).grow_individual(sq.x, sq.y * 1.6, sq.x, sq.y)
	_scale = clampf(minf(size.x / box.size.x, size.y / box.size.y), 0.05, 6.0)
	_off = size / 2.0 - box.get_center() * _scale
	queue_redraw()

static func _initials(name: String) -> String:
	var parts := name.strip_edges().split(" ", false)
	if parts.is_empty():
		return "?"
	if parts.size() == 1:
		return parts[0].substr(0, 1).to_upper() + parts[0].substr(1, 1)
	return (parts[0].substr(0, 1) + parts[-1].substr(0, 1)).to_upper()

# ---------- pinch, wheel and drag: only the view changes ----------

func _zoom(by: float, about: Vector2) -> void:
	var fit := minf(size.x / maxf(1.0, tex.get_size().x), size.y / maxf(1.0, tex.get_size().y))
	var ns := clampf(_scale * by, fit * 0.8, 6.0)
	_off = about - (about - _off) * (ns / _scale)
	_own_view = true
	_shown = []
	_scale = ns
	queue_redraw()

func _gui_input(ev: InputEvent) -> void:
	if tex == null:
		return  # the question around the picture, not the picture
	if _shade != null and not (ev is InputEventMouseMotion and ev.button_mask == 0):
		_shade.touched = Time.get_ticks_msec()  # the fog drifts again
	var mobile := OS.has_feature("mobile")  # a touch there comes as a mouse event too: one of them
	if ev is InputEventScreenTouch and mobile:
		if ev.pressed:
			_touch[ev.index] = ev.position
			_tap_press(ev.position, _touch.size() > 1)
		else:
			_touch.erase(ev.index)
			if _touch.is_empty():
				_tap_release(ev.position)
		_pinch = 0.0
		accept_event()
	elif ev is InputEventScreenDrag and mobile:
		var was: Vector2 = _touch.get(ev.index, ev.position)
		_touch[ev.index] = ev.position
		if _tap_at != null and ev.position.distance_to(_tap_at) > 12 * K.S:
			_tap_far = true
		if _touch.size() >= 2:
			var ps: Array = _touch.values()
			var d: float = (ps[0] as Vector2).distance_to(ps[1])
			if _pinch > 0.0:
				_zoom(d / _pinch, ((ps[0] as Vector2) + (ps[1] as Vector2)) / 2.0)
			_pinch = d
		else:
			_off += ev.position - was
			_own_view = true
			_shown = []
			queue_redraw()
		accept_event()
	elif ev is InputEventMouseButton and not mobile:
		if ev.button_index == MOUSE_BUTTON_WHEEL_UP and ev.pressed:
			_zoom(1.15, ev.position)
		elif ev.button_index == MOUSE_BUTTON_WHEEL_DOWN and ev.pressed:
			_zoom(1.0 / 1.15, ev.position)
		elif ev.button_index == MOUSE_BUTTON_LEFT:
			_drag_from = ev.position if ev.pressed else null
			if ev.pressed:
				_tap_press(ev.position, false)
			else:
				_tap_release(ev.position)
		accept_event()
	elif ev is InputEventMouseMotion and not mobile and _drag_from != null:
		if _tap_at != null and ev.position.distance_to(_tap_at) > 12 * K.S:
			_tap_far = true
		_off += ev.position - (_drag_from as Vector2)
		_own_view = true
		_shown = []
		_drag_from = ev.position
		queue_redraw()
		accept_event()
	elif ev is InputEventMagnifyGesture:
		_zoom(ev.factor, ev.position)
		accept_event()

# A tap is a press and release close together with one finger; a drag or a pinch isn't.
func _tap_press(p: Vector2, second_finger: bool) -> void:
	if second_finger:
		_tap_far = true
		return
	_tap_at = p
	_tap_far = false

# A point of the picture, in squares.
func squares_at(p: Vector2) -> Vector2:
	return ((p - _off) / _scale - g0) / sq

var last_tap := Vector2(-1e6, -1e6)  # where the last tap was, on the picture: a door near it (ui/door_host.gd)

# This player's own arrow, when they see only what's in front of them (core/look.gd): {at, r, col}, on the screen; {}: none.
func my_arrow() -> Dictionary:
	if _shade == null or not _shade.visible or _shade.way < 0:
		return {}
	for tk in toks:
		if tk is Dictionary and tk.get("me", false) and tk.has("c"):
			var r := clampf(sq.x * _scale * 0.17, 7 * K.S, 14 * K.S)
			return {"at": _off + _at(tk) * _scale + MapShade.Look.dir(_shade.way) * (sq.x * _scale * _span(tk) * 0.5 + r), "r": r,
				"col": Color(str(tk.get("color", "#d9a84f")))}
	return {}

# The last tap was on it (ui/table_map.gd turns them an eighth of the way round, as a tap on it does sideways). Nearer a
# token's middle, it's for that token (ui/guard_look.gd _grab).
func on_arrow() -> bool:
	var a := my_arrow()
	if a.is_empty():
		return false
	var d := last_tap.distance_to(a.at)
	return d <= a.r + 8 * K.S and not toks.any(func(tk): return tk is Dictionary and tk.has("c") and last_tap.distance_to(_off + _at(tk) * _scale) < d)

func _tap_release(p: Vector2) -> void:
	if _tap_at != null and not _tap_far and p.distance_to(_tap_at) < 12 * K.S:
		last_tap = p
		tapped.emit(square_at(p), token_at(p))
	_tap_at = null

# ---------- "who's in it?" for an area spell, on a phone held upright ----------

# spec: core/area.gd of_spell (+ title). Returns like ui/area_place.gd: {monsters, allies, safe,
# feet, origin, mid, from, area: {}} — mid the middle of those picked, so the spell still bursts
# on the other screens' maps — or {cancel}, or {skip} (no table map here).
static func ask_area(tree: SceneTree, theme: Dictionary, ch: Dictionary, spec: Dictionary) -> Dictionary:
	var net = tree.root.get_node_or_null("TableNet")
	var chosen := {}
	var pic: Control = make(net, ch, theme, chosen)
	if pic == null:
		return {"skip": true}
	var p = load("res://ui/map_still.gd").new()
	p.t = theme
	p._modal = true
	p._ask_area(tree, net, pic, chosen, spec)
	tree.root.add_child(p)
	var r: Dictionary = await p.done
	return r

var _rows: Array = []  # [{tk, ally, far}]
var _cast: Control
var _cast_l: Label
var _pic: Control  # the picture being aimed on (its area_far)
var _far_l: Label  # "Out of range: …", under the picture
var _sent := false
var _later := false  # only where it goes (a spell whose damage comes later)
var _none_ok := false  # nobody need be in it (spec.none: Web across a doorway, Entangle: they lie there)
var _most := 0  # this many ticks at most (spec.most: Slow's six); 0: no limit
var _modal := false  # the question (not the picture in it): Back and Escape cancel it
var _quit_back := true

# The phone's Back cancels the question (the user, 2026-12-09: stuck in Burning Hands' list, they
# had to leave the table), instead of closing the app; a map under it stays (ui/table_map.gd).
func _enter_tree() -> void:
	if _modal:
		add_to_group("cc_modal")
		_quit_back = get_tree().quit_on_go_back
		get_tree().quit_on_go_back = false

func _exit_tree() -> void:
	if _modal:
		get_tree().quit_on_go_back = _quit_back

func _notification(what: int) -> void:
	if _modal and what == NOTIFICATION_WM_GO_BACK_REQUEST and load("res://ui/back_rule.gd").once(self):  # Android 16 sends it twice
		_finish({"cancel": true})

func _ask_area(tree: SceneTree, net, pic: Control, chosen: Dictionary, spec: Dictionary) -> void:
	K.full(self)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.03, 0.05, 0.55)
	K.full(dim)
	add_child(dim)
	var me: Dictionary = {}
	for tk in pic.toks:
		if tk is Dictionary and (tk.get("me", false) or (str(tk.get("owner", "")) != "" and str(tk.owner) == net.device_id())):
			me = tk
	var TP = load("res://ui/target_pick.gd")
	for tk in pic.toks:
		if not (tk is Dictionary) or str(tk.get("id", "")) == "" or Area.nobody(net, tk):
			continue
		var ally: bool = not TP._monster(tk)
		_rows.append({"tk": tk, "ally": ally, "me": is_same(tk, me), "far": TP.gap(me, tk) * 5 if not me.is_empty() else -1})
	_rows.sort_custom(func(x, y):
		if x.ally != y.ally:
			return not x.ally  # the monsters first
		return x.far < y.far)
	# The area on the picture (the user, 2026-12-09): aimed at the one you're aiming at, else the
	# nearest monster; a tap on the picture aims it again and the ticks follow (they can still be
	# changed by hand).
	pic.area_spec = spec
	pic.me_tok = me
	pic._fit_for = Vector2.ZERO  # fitted again, with the spell's range in view
	_sq_feet_q = pic.sq_feet
	var aim := str(me.get("target", ""))
	var aim_tok := {}
	for row in _rows:
		if (aim != "" and str(row.tk.get("id", "")) == aim) or (aim == "" and aim_tok.is_empty() and not row.ally):
			aim_tok = row.tk
	if not aim_tok.is_empty():
		pic.aim = pic._mid_of(aim_tok)
	elif not me.is_empty():
		pic.aim = pic._mid_of(me) + Vector2(3, 0)
	# "Each creature of your choice" (2024 Sleep): the allies there aren't ticked unless you do.
	# "Up to six creatures of your choice" (Slow): the first six.
	_most = int(spec.get("most", 0)) if spec.get("pick", false) == true else 0
	var tick := func() -> void:
		for id in pic.area_ids():
			if not (spec.get("pick", false) == true and _rows.any(func(x): return x.ally and str(x.tk.get("id", "")) == id)) and (_most <= 0 or chosen.size() < _most):
				chosen[id] = true
	tick.call()
	if aim != "" and pic.aim == null:
		chosen[aim] = true
	# A spell whose damage comes later (Web, Moonbeam: spec.later, ui/sheet.gd _cast): only where it
	# goes, drawn on every map; nobody ticked, nobody hit now (the review, 2026-12-09: an upright
	# phone didn't place them at all).
	_later = spec.get("later", false) == true
	_none_ok = spec.get("none", false) == true
	var title := str(spec.get("title", ""))
	var cut := title.find(" · ")
	var head := (title.substr(0, cut) if cut >= 0 else title) + (" · where does it go?" if _later else " · who's in it?")
	var v := K.VB(8, [K.L(head, t.fh, 19, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})])
	if cut >= 0:
		v.add_child(K.L(title.substr(cut + 3), t.fb, 13, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	var frame := K.P({"fill": Color(0, 0, 0, 0), "radius": 10, "border": Color(t.text2, 0.4), "bw": 1.5}, pic, [0, 0, 0, 0])
	v.add_child(frame)
	var shape_word: String = "square" if spec.get("flat", false) == true else {"cone": "cone", "line": "line", "cube": "cube"}.get(str(spec.get("shape", "")), "circle")
	var hint := ("Tap the map to aim the %s; who's in it gets ticked. Pinch to zoom, drag to look around." % shape_word) \
		if not (spec.get("from_self", false) and str(spec.get("shape", "")) == "sphere") else "Pinch to zoom, drag to look around."
	if _later:
		# (spec.calm: it never hurts anyone, a Daylight, a Darkness, a Fog Cloud, a Silence: ui/sheet.gd _veil_ask.)
		var when_ := "" if spec.get("calm", false) == true else " Nobody takes damage now: it's rolled when it happens."
		hint = "Tap the map to place the %s.%s Pinch to zoom, drag to look around." % [shape_word, when_] \
			if not spec.get("from_self", false) else "It's around you." + when_
	v.add_child(K.L(hint, t.fb, 12, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	_pic = pic
	_far_l = K.L("", t.fb, 13, t.danger, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})
	_far_l.visible = false
	v.add_child(_far_l)
	var list := K.VB(6)
	var fill_rows := func():
		for c in list.get_children():
			c.queue_free()
		for row in _rows:
			list.add_child(_area_row(row, chosen, pic))
		if _rows.is_empty():
			list.add_child(K.L("Nobody on the map.", t.fb, 13, t.text2))
	fill_rows.call()
	pic.tapped.connect(func(at: Vector2i, tk: Dictionary):
		pic.aim = pic._mid_of(tk) if not tk.is_empty() else Vector2(at) + Vector2(0.5, 0.5)
		chosen.clear()
		tick.call()
		pic.queue_redraw()
		fill_rows.call()
		_count(chosen))
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	K.slim_scrollbar(sc, t)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(list)
	v.add_child(sc)
	if _later:
		sc.visible = false  # nobody to tick
	var cancel := _button("Cancel", false, func(): _finish({"cancel": true}))
	_cast = _button("Cast on 0", true, func():
		if (chosen.is_empty() and not _later and not _none_ok) or pic.area_far():
			return
		if _later or chosen.is_empty():
			var a: Dictionary = pic.area_now()
			_finish(_result({}, me, spec, a) if not a.is_empty() else {"skip": true})
			return
		_finish(_result(chosen, me, spec, pic.area_now())))
	v.add_child(K.HB(10, [K.expand(cancel), K.expand(_cast)]))
	var card := K.P(t.sheet, v, [16, 14, 16, 12])
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(card)
	_count(chosen)
	# Laid out on this screen's size (and again if the phone turns): the list takes what's left
	# under the picture. Again whenever what's in it changes size: the first time, before the title
	# had wrapped to the card's width (a word a line), the card came out taller than the screen and
	# Cancel and Cast were under its bottom edge (the user's phone, 2026-12-09).
	# Pinned to the screen's edges, not sized by hand: a size set by hand stayed grown after a long
	# line had wrapped (the "Out of range" line, 2026-12-09: the card ran off the bottom, Cast with it).
	var place := func():
		if not is_instance_valid(card) or size.x <= 0:
			return
		var cw := minf(460 * K.S, size.x - 20 * K.S)
		pic.custom_minimum_size.y = clampf(size.y * 0.36, 160 * K.S, 420 * K.S)
		card.custom_minimum_size = Vector2(cw, 0)
		if _later:
			# Nobody to tick: the picture as tall as the map's shape needs (stretched to fill the card,
			# it had dark bands above and below: the review, 2026-12-09), the card in the middle.
			var ts: Vector2 = Vector2(pic.tex.get_size()) if pic.get("tex") != null else Vector2(4, 3)
			pic.custom_minimum_size.y = clampf((cw - 32 * K.S) * ts.y / maxf(1.0, ts.x), 160 * K.S, size.y * 0.6)
			card.anchor_left = 0.5
			card.anchor_right = 0.5
			card.anchor_top = 0.5
			card.anchor_bottom = 0.5
			var h := minf(card.get_combined_minimum_size().y, size.y - 40 * K.S)
			card.offset_left = -cw / 2.0
			card.offset_right = cw / 2.0
			card.offset_top = -h / 2.0
			card.offset_bottom = h / 2.0
			return
		card.anchor_left = 0.5
		card.anchor_right = 0.5
		card.anchor_top = 0.0
		card.anchor_bottom = 1.0
		card.offset_left = -cw / 2.0
		card.offset_right = cw / 2.0
		card.offset_top = 40 * K.S
		card.offset_bottom = -30 * K.S
	resized.connect(place)
	card.minimum_size_changed.connect(place, CONNECT_DEFERRED)
	place.call_deferred()

func _button(text: String, main: bool, fn: Callable) -> Control:
	var l := K.L(text, t.fb, 16, Color(t.bg.fill) if main else t.text2, HORIZONTAL_ALIGNMENT_CENTER)
	if main:
		_cast_l = l
	var b := K.P({"fill": t.accent if main else Color(0, 0, 0, 0), "radius": 12, "border": t.accent if main else t.text2, "bw": 1.5}, l, [12, 10, 12, 10])
	b.mouse_filter = Control.MOUSE_FILTER_STOP
	K.on_tap(b, fn)
	return b

# The Cast button says how many: "Cast on 2"; dim with nobody ticked.
func _count(chosen: Dictionary) -> void:
	if not is_instance_valid(_cast):
		return
	# Out of range (the circle on the picture): it says how far, and Cast waits for a nearer aim.
	var far: bool = is_instance_valid(_pic) and _pic.area_far()
	if is_instance_valid(_far_l):
		var short: bool = not far and is_instance_valid(_pic) and _pic.area_short()
		var cloudy: String = "" if far or not is_instance_valid(_pic) else _pic.area_cloudy()  # said only: Cast still works
		_far_l.visible = far or short or cloudy != ""
		_far_l.label_settings.font_color = t.accent if cloudy != "" else t.danger
		if short or cloudy != "":
			_far_l.text = "\n".join([load("res://ui/area_place.gd").WALL_WORDS if short else "", cloudy].filter(func(x): return x != ""))
		if far:
			_far_l.text = "Out of range: %d ft away (range %d ft). Tap nearer to aim it." % [_pic.area_away_ft(), int(_pic.area_spec.get("range", 0))]
	if is_instance_valid(_cast_l):
		_cast_l.text = "Out of range" if far else ("Place it" if _later else (("Cast on %d" % chosen.size()) if chosen.size() else ("Place it" if _none_ok else "Tick who's in it")))
	_cast.modulate.a = 1.0 if (chosen.size() or _later or _none_ok) and not far else 0.5

func _area_row(row: Dictionary, chosen: Dictionary, pic: Control) -> Control:
	var tk: Dictionary = row.tk
	var id := str(tk.get("id", ""))
	var box := K.drawn(Vector2(24, 24), func(c: Control):
		var on := chosen.has(id)
		var r := Rect2(Vector2.ZERO, c.size).grow(-1.0)
		var sb := StyleBoxFlat.new()
		sb.bg_color = t.accent if on else Color(0, 0, 0, 0)
		sb.border_color = t.accent if on else t.text2
		sb.set_border_width_all(int(2 * K.S))
		sb.set_corner_radius_all(int(5 * K.S))
		c.draw_style_box(sb, r)
		if on:
			var s := c.size
			c.draw_polyline(PackedVector2Array([s * Vector2(0.22, 0.52), s * Vector2(0.42, 0.72), s * Vector2(0.78, 0.28)]), Color(t.bg.fill), 2.5 * K.S, true))
	var far := ("%d ft away" % int(row.far)) if int(row.far) >= 0 else ""
	if row.ally:
		far = "you" if row.get("me", false) else "ally" + ((" · %d ft" % int(row.far)) if int(row.far) >= 0 else "")
	# Its face in its ring's colour, as on the picture above (the user, 2026-12-09: "no monster
	# token faces, no colors to show who is who").
	var face: Control = load("res://ui/target_pick.gd").token_face(tk, str(tk.get("name", "?")).left(1).to_upper(), pic.ring_for(id) if pic.has_method("ring_for") else Color(1, 1, 1, 0.5))
	var r := K.P({"fill": Color(t.text2, 0.08), "radius": 10}, K.HB(12, [K.center_v(box), K.center_v(face),
		K.expand(K.center_v(K.L(str(tk.get("name", "?")), t.fb, 16, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"clip": true}))),
		K.center_v(K.L(far, t.fb, 13, t.accent if row.ally else t.text2))]), [12, 5, 12, 5])
	r.mouse_filter = Control.MOUSE_FILTER_STOP
	K.on_tap(r, func():
		if chosen.has(id):
			chosen.erase(id)
		elif _most <= 0 or chosen.size() < _most:
			chosen[id] = true
		box.queue_redraw()
		pic.queue_redraw()
		_count(chosen))
	return r

func _result(chosen: Dictionary, me: Dictionary, spec: Dictionary, a := {}) -> Dictionary:
	var mons := []
	var allies := []
	var mid := Vector2.ZERO
	for row in _rows:
		if chosen.has(str(row.tk.get("id", ""))):
			(allies if row.ally and not row.tk.has("of") else mons).append(row.tk)  # (a steed's hit points are the DM's, as in ui/area_place.gd)
			mid += Vector2(float(row.tk.get("c", 0)) + 0.5, float(row.tk.get("r", 0)) + 0.5)
	mid /= maxf(1.0, float(mons.size() + allies.size()))
	if not _later and _most <= 0 and is_instance_valid(_pic):  # (one of so many "of your choice" is one you know of)
		mons.append_array(_pic.area_hid())
	var from = null
	if not me.is_empty() and not spec.get("from_self", false) and not (str(spec.get("shape", "")) in ["cone", "line"]):
		from = Vector2(float(me.get("c", 0)) + 0.5, float(me.get("r", 0)) + 0.5)
	# The shape as aimed on the picture, so the other screens play a cone as a cone (it was always a
	# burst in the middle of those ticked).
	if not a.is_empty():
		var am: Vector2 = Area.middle(a, sq_feet_of(me))
		return {"monsters": mons, "allies": allies, "safe": {}, "feet": int(spec.get("size", 20)), "shape": str(a.shape),
			"origin": a.at if a.has("at") else am, "mid": am, "from": from, "area": a, "picked": true}
	return {"monsters": mons, "allies": allies, "safe": {}, "feet": int(spec.get("size", 20)), "shape": "sphere",
		"origin": mid, "mid": mid, "from": from, "area": {}, "picked": true}

var _sq_feet_q := 5  # the picture's feet per square, for the result (_result)
func sq_feet_of(_me: Dictionary) -> int:
	return _sq_feet_q

func _unhandled_input(ev: InputEvent) -> void:
	if _modal and ev is InputEventKey and ev.pressed and ev.keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		_finish({"cancel": true})

func _finish(r: Dictionary) -> void:
	if _sent:
		return
	_sent = true
	queue_free()
	done.emit(r)
