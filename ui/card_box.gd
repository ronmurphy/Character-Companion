# The DM's box of cards in a fight (the user's pick A, 2026-12-19, of mockups/shots/app/card-box-options.jpg:
# "every card during that combat stays open (think like a rolodex, or a box of written code cards) so
# it's a quick reference for any opened up card during that combat, but it can be hidden again").
# Beside the turn order and its card, a strip down the column's outer edge: a face for every card
# opened this fight, the one showing ringed gold. A face shows its card; the arrow at the top folds
# the card away (the list and the strip stay) and brings it back. One face per kind of monster (the
# user: "last night Gabe did 12 bandits and 1 bandit leader, in the end that's only 2 cards actually
# needed to be shown, vs 13"): it opens the bandit opened last, or whose turn it is, and counts them.
# Players, plain tokens and spells each have their own. Each fight has its own box (the party split),
# emptied when the fight ends.
extends RefCounted

const K := preload("res://ui/kit.gd")
const Monsters := preload("res://core/monsters.gd")
const TableNet := preload("res://core/table_net.gd")
const DmDock := preload("res://ui/dm_dock.gd")

const W := 38.0  # the strip's width (scaled by K.S)
const GAP := 6.0  # between the strip and the card beside it
const FACE := 30.0

# The token's kind: a monster's stat block in its year, else the token itself.
static func kind(tk: Dictionary) -> String:
	if tk.has("of") or tk.get("me", false) or str(tk.get("owner", "")) != "" or str(tk.get("art", "")) == "" or Monsters.of(tk).is_empty():
		return "id:" + str(tk.get("id", ""))
	return "art:%s|%s" % [str(tk.art), str(tk.get("ed", ""))]

static func _net(mv):
	return TableNet.running(mv.get_tree()) if mv.is_inside_tree() else null

# The running fight's box ({} outside a fight): {faces: [{k, id}], folded, last (the face's id shown
# last)}. Boxes of fights that ended go.
static func box(mv) -> Dictionary:
	var net = _net(mv)
	if net == null or not net.in_fight():
		if not mv.card_box.is_empty():
			mv.card_box.clear()
		return {}
	var fid := str(net.fight.get("id", ""))
	var live := [fid]
	for h in net.held:
		if h is Dictionary:
			live.append(str(h.get("id", "")))
	for k in mv.card_box.keys():
		if not (k in live):
			mv.card_box.erase(k)
	if not mv.card_box.has(fid):
		mv.card_box[fid] = {"faces": [], "folded": false, "last": ""}
	return mv.card_box[fid]

# Its faces, each still on the map: a token gone, the face goes to another of its kind, else away.
static func faces(mv) -> Array:
	var b := box(mv)
	if b.is_empty():
		return []
	var toks: Array = mv._tokens()
	var keep := []
	for f in b.faces:
		if mv._token_index(str(f.id)) < 0:
			var other := ""
			for tk in toks:
				if tk is Dictionary and kind(tk) == str(f.k) and str(tk.get("id", "")) != "":
					other = str(tk.id)
					break
			if other == "":
				continue
			f.id = other
		keep.append(f)
	b.faces = keep
	return keep

# A card opened (open: false when it's only its turn and the box is folded): its kind's face points
# at it now, a new face at the end for a new kind.
static func add(mv, tk: Dictionary, open := true) -> void:
	var b := box(mv)
	var id := str(tk.get("id", ""))
	if b.is_empty() or id == "":
		return
	var k := kind(tk)
	var found := false
	for f in b.faces:
		if str(f.k) == k:
			f.id = id
			found = true
	if not found:
		b.faces.append({"k": k, "id": id})
	b.last = id
	if open:
		b.folded = false

# × on a card in a fight: its face leaves the box.
static func drop(mv, tk: Dictionary) -> void:
	var b := box(mv)
	if b.is_empty():
		return
	var k := kind(tk)
	b.faces = (b.faces as Array).filter(func(f): return str(f.k) != k)

static func folded(mv) -> bool:
	return box(mv).get("folded", false) == true

# The strip shows: the turn order in the DM's column and a face in the box.
static func strip_on(mv) -> bool:
	var b := box(mv)  # (a fight over: its box emptied)
	if b.is_empty() or (b.faces as Array).is_empty():
		return false
	return mv._turn_docked()

# How many of a kind are on the map (a monster's; 1 for the others).
static func count(mv, k: String) -> int:
	if not k.begins_with("art:"):
		return 1
	var n := 0
	for tk in mv._tokens():
		if tk is Dictionary and kind(tk) == k:
			n += 1
	return n

# The arrow folds toward the list (left column: ‹), and opens away from it.
static func _arrow(fold: bool) -> String:
	var left := DmDock.side() == "left"
	return ("‹" if left else "›") if fold else ("›" if left else "‹")

static func _fold(mv) -> void:
	var b := box(mv)
	if b.is_empty():
		return
	b.folded = true
	mv._sel = -1
	mv._show_token_bar()
	mv._canvas.queue_redraw()

# A face, or the arrow with no card showing: that card (another of its kind if its token went).
static func open(mv, id: String) -> void:
	var i: int = mv._token_index(id)
	if i < 0:
		faces(mv)
		var b := box(mv)
		i = mv._token_index(str(b.get("last", "")))
		if i < 0 and not (b.get("faces", []) as Array).is_empty():
			i = mv._token_index(str(b.faces[-1].id))
	if i < 0:
		return
	mv._sel = i
	mv._show_token_bar()
	mv._canvas.queue_redraw()

static func _shown_id(mv) -> String:
	var toks: Array = mv._tokens()
	return str(toks[mv._sel].get("id", "")) if mv._sel >= 0 and mv._sel < toks.size() else ""

# The strip: the arrow, then a face per card. Named for the checks ("CardBoxStrip", "BoxFold",
# "BoxFace_<id>").
static func build(mv) -> Control:
	var t = mv.t
	var shown := _shown_id(mv)
	var kids: Array = []
	var arrow := K.P({"fill": Color(t.bg.fill2, 0.95), "radius": 8, "border": Color(t.accent, 0.45), "bw": 1.0},
		K.L(_arrow(shown != ""), t.fb, 18, t.accent, HORIZONTAL_ALIGNMENT_CENTER), [0, 0, 0, 2])
	arrow.name = "BoxFold"
	arrow.custom_minimum_size = Vector2(W - 8, 28) * K.S
	arrow.tooltip_text = "Fold the cards away (their faces stay here)" if shown != "" else "Show the cards again"
	arrow.mouse_filter = Control.MOUSE_FILTER_STOP
	K.on_tap(arrow, func():
		if _shown_id(mv) != "":
			_fold(mv)
		else:
			open(mv, str(box(mv).get("last", ""))))
	kids.append(arrow)
	var ring := shown if shown != "" else str(box(mv).get("last", ""))  # folded: the one › brings back
	for f in faces(mv):
		var i: int = mv._token_index(str(f.id))
		if i < 0:
			continue
		var tk: Dictionary = mv._tokens()[i]
		kids.append(_face(mv, tk, str(f.k), str(f.id) == ring))
	var col := K.VB(8, kids)
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	sc.add_child(col)
	var p := K.P(t.sheet, sc, [4, 6, 4, 6])
	p.name = "CardBoxStrip"
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	p.set_meta("sc", sc)
	p.set_meta("col", col)
	return p

static func _face(mv, tk: Dictionary, k: String, on: bool) -> Control:
	var t = mv.t
	var tex: Texture2D = mv._token_pic(tk)
	var name := str(tk.get("name", "?"))
	var n := count(mv, k)
	var col := Color(str(tk.get("color", "#888888"))) if str(tk.get("color", "")) != "" else Color(0.5, 0.5, 0.55)
	var dead := tk.has("hp") and int(tk.hp) <= 0
	var d := K.drawn(Vector2(FACE, FACE), func(c: Control):
		var at := c.size / 2.0
		var r := FACE * K.S / 2.0 - 2 * K.S
		if tex != null:
			var pts := K.frame_points("circle", at, r)
			var ts := Vector2(tex.get_size())
			var side := minf(ts.x, ts.y)
			var o := Vector2((ts.x - side) / 2.0, (ts.y - side) * 0.25)
			var uvs := PackedVector2Array()
			for q in pts:
				uvs.append((o + (Vector2(0.5, 0.5) + (q - at) / (2.0 * r)) * side) / ts)
			c.draw_colored_polygon(pts, Color.WHITE, uvs, tex)
		else:
			c.draw_circle(at, r, col)
			var ini: String = mv._initials(name)
			var fs := int(r * 0.85)
			var w: float = t.fb.get_string_size(ini, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			c.draw_string(t.fb, at + Vector2(-w / 2, fs * 0.36), ini, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, mv._ink(col))
		if dead and n <= 1:
			c.draw_circle(at, r, Color(0.05, 0.05, 0.07, 0.55))
			K.draw_glyph(c, "skull", Color(0.93, 0.9, 0.85, 0.95), 2.0 * r / K.S, 0.78, at)
		c.draw_arc(at, r, 0, TAU, 32, t.accent if on else Color(t.text2, 0.6), (3.0 if on else 1.2) * K.S, true)
		if n > 1:
			# How many of its kind: one card stands for all of them.
			var txt := str(n)
			var fs2 := int(9 * K.S)
			var tw: float = t.fb.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs2).x
			var bw := maxf(tw + 6 * K.S, 13 * K.S)
			var br := Rect2(c.size.x - bw + 1 * K.S, c.size.y - 12 * K.S, bw, 12 * K.S)
			c.draw_style_box(_pill(t), br)
			c.draw_string(t.fb, Vector2(br.get_center().x - tw / 2, br.end.y - 3 * K.S), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs2, Color(0.08, 0.08, 0.1)))
	d.name = "BoxFace_" + str(tk.get("id", ""))
	var tip := name if n <= 1 else "%s (one card for the %d on the map)" % [name, n]
	d.tooltip_text = tip
	d.mouse_filter = Control.MOUSE_FILTER_STOP
	var id := str(tk.get("id", ""))
	K.on_tap(d, func(): open(mv, id))
	# No hover on a tablet: a long press says whose it is.
	K.on_hold(d, func(): mv.map_note(tip, Callable(), 2.5))
	return K.center(d)

static func _pill(t) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = t.accent
	s.set_corner_radius_all(int(6 * K.S))
	return s
