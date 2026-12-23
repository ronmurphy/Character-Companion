# The dice on the screen (ui/dice_tray.gd, ui/dice_mesh.gd, core/dice_looks.gd): they land with the
# app's numbers on top, whole on the screen, say so once, and clear themselves away; the 1 falls
# apart; every look has what it needs and every digit is really drawn.
# godot --headless --path . -s res://tests/dice_tray_check.gd -- OUT_DIR
extends SceneTree

const Shapes := preload("res://core/dice_shapes.gd")
const Looks := preload("res://core/dice_looks.gd")
const DiceMesh := preload("res://ui/dice_mesh.gd")
const Tray := preload("res://ui/dice_tray.gd")
const Themes := preload("res://ui/themes.gd")

var failed := 0

func ok(name: String, cond: bool, got = null) -> void:
	print(("PASS " if cond else "FAIL ") + name + ("" if cond else "  got: " + str(got)))
	if not cond:
		failed += 1

func _initialize() -> void:
	_run.call_deferred()

# A tray moved on by hand, s seconds in all.
func _play(tr, s: float) -> void:
	for i in int(s / 0.04):
		if is_instance_valid(tr) and not tr.is_queued_for_deletion():
			tr._process(0.04)

func _throw(opts: Dictionary):
	var tr = Tray.throw(self, opts)
	if tr != null:
		tr.set_process(false)
	return tr

func _run() -> void:
	await process_frame
	# ---- the looks ----
	var ids := Themes.IDS + Themes.DM_IDS
	ok("every art theme has a set of its own", ids.all(func(i): return Looks.THEMES.has(i)), ids.filter(func(i): return not Looks.THEMES.has(i)))
	var bodies := {}
	for i in Looks.THEMES:
		bodies[Looks.THEMES[i][0]] = true
	ok("…no two with the same body colour", bodies.size() == Looks.THEMES.size())
	ok("twelve skins to earn, each with its picture", Looks.SKINS.size() == 12 and Looks.SKINS.keys().all(func(i): return ResourceLoader.exists(Looks.look(i).tex)),
		Looks.SKINS.keys().filter(func(i): return not ResourceLoader.exists(Looks.look(i).tex)))
	ok("a character's dice: the starter set until they choose, the theme's when they say so", Looks.id_for({}, "walnut") == "starter" and Looks.id_for({"dice": {"nat20": 3}}, "walnut") == "starter" and Looks.id_for({"dice": {"look": "theme"}}, "walnut") == "theme:walnut" and Looks.id_for({"dice": {"look": "metal"}}, "walnut") == "metal")
	ok("a look this app doesn't know: the theme's", Looks.id_for({"dice": {"look": "plaid"}}, "walnut") == "theme:walnut" and Looks.look("plaid").id == "theme:obsidian" and Looks.id_for({"dice": {"look": "theme"}}, "?") == "theme:obsidian")
	# ---- sets where each die has a color of its own (the user's own dice, 2026-12-23) ----
	var seven := ["d4", "d6", "d8", "d10", "d%", "d12", "d20"]
	var light := func(c: Color) -> float:
		var l := c.srgb_to_linear()
		return 0.2126 * l.r + 0.7152 * l.g + 0.0722 * l.b + 0.05
	for id in Looks.SETS:
		var seen := {}
		var pale := []
		for k in seven:
			var l: Dictionary = Looks.look(id, k)
			seen[str(l.body) + l.tex] = true
			var a: float = light.call(l.body)
			var b: float = light.call(l.num)
			if l.tex == "" and maxf(a, b) / minf(a, b) < 2.0:
				pale.append([k, maxf(a, b) / minf(a, b)])
		ok("%s: seven dice, no two alike" % id, Looks.SETS[id].each.keys().size() == 7 and seen.size() == 7 and Looks.known(id), seen.keys())
		ok("%s: its pictures are there" % id, seven.all(func(k): return Looks.look(id, k).tex == "" or ResourceLoader.exists(Looks.look(id, k).tex)))
		ok("%s: its numbers can be read" % id, pale.is_empty(), pale)
	var pct: Array = load("res://ui/dice_hand.gd").dice_of(100, 42)
	ok("a d100's tens are a die of their own in a set, its ones the d10", DiceMesh.which("d10", pct[0].face) == "d%" and DiceMesh.which("d10", pct[1].face) == "d10" and DiceMesh.which("d10", {}) == "d10" and DiceMesh.which("d20", {}) == "d20")
	var body_of := func(kind: String, look: String, face := {}): return DiceMesh.die(kind, look, face).get_node("Body").material_override
	ok("…each its own color", body_of.call("d10", "starter", pct[0].face).albedo_color == Looks.look("starter", "d%").body and body_of.call("d10", "starter", pct[1].face).albedo_color == Looks.look("starter", "d10").body and body_of.call("d4", "starter").albedo_color == Looks.look("starter", "d4").body)
	var area := func(m: Mesh) -> float:
		var v: PackedVector3Array = m.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		var sum := 0.0
		for i in range(0, v.size(), 3):
			sum += (v[i + 1] - v[i]).cross(v[i + 2] - v[i]).length() / 2.0
		return sum
	for k in Shapes.KINDS:
		var a: float = area.call(DiceMesh._body(k))
		var b: float = area.call(DiceMesh._engraved(k))
		var uv2: PackedVector2Array = DiceMesh._engraved(k).surface_get_arrays(0)[Mesh.ARRAY_TEX_UV2]
		ok("%s engraved: its faces covered once, the edges at 0" % k, absf(a - b) < 0.001 and Array(uv2).any(func(p): return p.x < 0.0001) and Array(uv2).all(func(p): return p.x >= -0.0001), [a, b])
	ok("gummi: the far side shows through; engraved and gems: three draws", DiceMesh.die("d8", "gummi").get_child_count() == 3 and DiceMesh.die("d8", "gummi").get_child(0).name == "Inside" and DiceMesh.die("d8", "engraved").get_child_count() == 2 and DiceMesh.die("d8", "gems").get_child_count() == 2)
	ok("a gems d6: its number has a dark outline, under it (gold on white and blue couldn't be read)", DiceMesh.die("d6", "gems").get_children().map(func(c): return str(c.name)) == ["Body", "NumEdge", "Nums"] and DiceMesh.die("d6", "starter").get_child_count() == 2)
	ok("engraved: the ring and the curls fade on a small die", DiceMesh.ENGRAVED.contains("band * near") and DiceMesh.ENGRAVED.contains("lines * mix("))
	ok("…and each breaks on a natural 1", ["starter", "gummi", "gems", "engraved"].all(func(i): return DiceMesh.broken("d20", i).get_child_count() == 20))
	# ---- the numbers: a font's 6 and 9 weren't drawn at all (2026-12-21) ----
	var bare := []
	for c in "0123456789":
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		DiceMesh._print(st, "d6", Shapes.solid("d6").labels[0], c, Vector3.ZERO)
		var m := st.commit()
		if m.get_surface_count() == 0 or m.surface_get_array_len(0) < 20:
			bare.append(c)
	ok("every digit is drawn", bare.is_empty(), bare)
	var parts := []
	for k in Shapes.KINDS:
		var d := DiceMesh.die(k, "dragon")
		if d.get_child_count() != 3 or d.get_children().any(func(c): return c.mesh.get_surface_count() != 1):
			parts.append(k)
		d.free()
	ok("each die: a body, rims and numbers, one draw each", parts.is_empty(), parts)

	# ---- a throw ----
	seed(3)
	var said := []
	var win := root.get_visible_rect()
	var tr = _throw({"dice": [{"kind": "d20", "n": 17}, {"kind": "d6", "n": 4}, {"kind": "d10", "n": 10}, {"kind": "d4", "n": 2}], "at": win.get_center(), "tag": "Bee", "landed": func(): said.append(1)})
	ok("four dice on the screen, the player's name by them", tr != null and tr.dice.size() == 4 and tr.get_node_or_null("Tag") != null)
	_play(tr, 0.5)
	ok("still rolling after half a second", said.is_empty() and not tr._is_landed)
	_play(tr, 2.6 - 0.5)
	ok("landed, said once", said.size() == 1, said)
	ok("the app's numbers on top: 17, 4, 10, 2", tr.dice.map(func(d): return Shapes.value_up(d.kind, d.node.basis)) == [17, 4, 10, 2], tr.dice.map(func(d): return Shapes.value_up(d.kind, d.node.basis)))
	_play(tr, 3.0)
	ok("gone by itself after a moment", tr.is_queued_for_deletion() and said.size() == 1)
	await process_frame
	# Nearly upright for the reader: the number's top toward the top of the screen.
	var tilted := 0
	for i in 60:
		var th: Array = Tray._pick("d20", 1 + i % 20)
		var up: Vector3 = Shapes.solid("d20").labels.filter(func(l): return l.n == 1 + i % 20)[0].up
		var u: Vector3 = Basis(Vector3.UP, th[1]) * (load("res://core/dice_throws.gd").pose("d20", th[0], 99.0, 1 + i % 20).basis * up)
		if absf(atan2(u.x, -u.z)) > 0.6:
			tilted += 1
	ok("the number on top reads nearly upright (57 of 60 at least)", tilted <= 3, tilted)
	# ---- by the edge: whole on the screen ----
	tr = _throw({"dice": range(5).map(func(i): return {"kind": "d6", "n": i + 1}), "at": Vector2(2, win.size.y - 2)})
	_play(tr, 2.6)
	var off: Array = tr.dice.filter(func(d): return not win.grow(1).encloses(Rect2(tr.at + Tray._flat(d.spot) * tr.ppu, Vector2.ZERO).grow(tr.ppu)))
	ok("asked for at the corner: every die still on the screen whole", off.is_empty(), [tr.at, tr.ppu, off.size()])
	tr.free()
	# ---- many, none, nonsense ----
	tr = _throw({"dice": range(40).map(func(i): return {"kind": "d6", "n": 6})})
	ok("40d6 (Meteor Swarm): twelve are drawn", tr.dice.size() == 12, tr.dice.size())
	tr.free()
	ok("no dice, or none there's a shape for: nothing", _throw({"dice": []}) == null and _throw({"dice": [{"kind": "d7", "n": 3}, {"kind": "d6", "n": 9}]}) == null)
	# ---- advantage: the die not kept goes dull; the moments are the kept one's ----
	tr = _throw({"dice": [{"kind": "d20", "n": 20, "drop": true}, {"kind": "d20", "n": 1}], "nat": 1})
	_play(tr, 2.8)
	ok("the die not kept is dimmed, the other isn't", tr.dice[0].node.get_child(0).material_overlay != null and tr.dice[1].node.get_child(0).material_overlay == null)
	ok("the 1 holds a moment first", tr.dice[1].node.visible or tr._t - tr._rest > 0.45, tr._t - tr._rest)
	_play(tr, maxf(0.0, tr._rest + 1.1 - tr._t))
	ok("then the kept die, the 1, falls apart in twenty pieces", tr.dice[1].pieces != null and tr.dice[1].pieces.get_child_count() == 20 and not tr.dice[1].node.visible and tr.dice[0].node.visible)
	var sunk: Array = tr.dice[1].pieces.get_children().filter(func(p): return (tr.dice[1].pieces.transform * p.position).y < 0.0) if tr.dice[1].pieces != null else ["none"]
	ok("…none of them under the table", sunk.is_empty(), sunk.size())
	tr.free()
	tr = _throw({"dice": [{"kind": "d20", "n": 20}], "nat": 20, "tell": 1.0})
	_play(tr, 0.6)
	var mid: float = tr._telling(tr.dice[0])
	_play(tr, tr._rest + 0.6 - tr._t)
	ok("a 20 glows as it rolls, and not after", mid > 0.5 and tr._telling(tr.dice[0]) < 0.05, [mid, tr._telling(tr.dice[0])])
	tr.free()
	# ---- the first throw's work done ahead, once; what the throws share stays (Christmas, 2026-12-21:
	# 80 ms at the start of every throw, its shaders made again each time) ----
	Tray.warm(self, "theme:obsidian")
	ok("warming up: a small picture under everything, no taps taken", root.get_node_or_null("DiceWarm") != null and root.get_node("DiceWarm").layer < 0)
	for i in 20:
		await process_frame
	ok("…gone again in a moment", root.get_node_or_null("DiceWarm") == null)
	ok("…every kind of die made: body, rims, numbers", Shapes.KINDS.all(func(k): return ["body " + k, "rims %s %s" % [k, 0.04], "nums %s %s" % [k, {}]].all(func(m): return DiceMesh._meshes.has(m))), DiceMesh._meshes.keys())
	Tray.warm(self, "metal")
	ok("only once", root.get_node_or_null("DiceWarm") == null)
	var kept := [Tray._shade_mat, Tray._dull, Tray._add]
	tr = _throw({"dice": [{"kind": "d20", "n": 4, "drop": true}, {"kind": "d20", "n": 9}]})
	_play(tr, 2.8)
	ok("the dull die, the glow and the shadow use the ones kept", tr.dice[0].node.get_child(0).material_overlay == kept[1] and tr._fx.material == kept[2] and not kept.has(null)
		and tr.dice[0].shade.material_override != tr.dice[1].shade.material_override and tr.dice[0].shade.material_override.albedo_texture == kept[0].albedo_texture)
	tr.free()
	print("dice_tray_check: %d failed" % failed)
	quit(1 if failed else 0)
