# The hidden 3D figures (core/figures.gd) and the thinner they share with Panel Maker (core/lighten.gd):
# which file stands for which token, a model made light, its kept copy, and nothing of the player's own
# file or of a model on show changed. The models here are made by the check itself.
#   godot --headless --path app -s res://tests/figures_check.gd -- OUTDIR
extends SceneTree

const Figures := preload("res://core/figures.gd")
const Lighten := preload("res://core/lighten.gd")

var fails := 0

func ok(what: String, cond: bool, got = null) -> void:
	print(("PASS " if cond else "FAIL ") + what + ("" if cond or got == null else ": got %s" % [got]))
	if not cond:
		fails += 1

func _ball(name: String, r: float, rings: int, at: Vector3, m: Material) -> MeshInstance3D:
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2.0
	s.radial_segments = rings * 2
	s.rings = rings
	var a := ArrayMesh.new()
	a.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, s.get_mesh_arrays())
	a.surface_set_material(0, m)
	var mi := MeshInstance3D.new()
	mi.name = name
	mi.mesh = a
	mi.position = at
	return mi

# A "person": a body of about 80,000 triangles, two pairs of eyes of about 110.
func _model(inside := "", look := 0) -> Node3D:
	var im := Image.create(1024, 1024, false, Image.FORMAT_RGB8)
	im.fill(Color(0.2, 0.6, 0.3))
	var skin := StandardMaterial3D.new()
	skin.albedo_texture = ImageTexture.create_from_image(im)
	skin.normal_enabled = true
	skin.normal_texture = skin.albedo_texture
	var top := Node3D.new()
	top.name = "Person"
	if inside != "":
		top.set_meta("extras", {"name": inside, "height": 0.7, "faces": JSON.stringify({"stand": ["open", "x", "x"]})})
	if look > 0:
		top.get_meta("extras")["style"] = look
	for p in [_ball("Body", 0.5, 140, Vector3(0, 0.9, 0), skin), _ball("eyes_open", 0.05, 6, Vector3(0.1, 1.1, 0.5), StandardMaterial3D.new()), _ball("eyes_shut", 0.05, 6, Vector3(0.1, 1.1, 0.5), StandardMaterial3D.new())]:
		top.add_child(p)
	return top

func _save(path: String, inside := "", look := 0) -> void:
	var top := _model(inside, look)
	for c in top.get_children():
		c.owner = top
	var doc := GLTFDocument.new()
	var st := GLTFState.new()
	ok("(a model written for the check: %s)" % path.get_file(), doc.append_from_scene(top, st) == OK and doc.write_to_filesystem(st, path) == OK)
	top.free()

func _count(n: Node, part := "") -> int:
	var sum := 0
	for mi in n.find_children("*", "MeshInstance3D", true, false):
		if part == "" or String(mi.name) == part:
			sum += Lighten.count(mi.mesh)
	return sum

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var out: String = OS.get_cmdline_user_args()[0]
	Figures.dir_for_test = out.path_join("Figures")
	Figures.keep_dir = out.path_join("keep")
	ok("no folder yet: no figures, no fuss", Figures.all().is_empty())
	DirAccess.make_dir_recursive_absolute(Figures.dir_for_test)
	_save(Figures.dir_for_test.path_join("goblin.glb"))
	_save(Figures.dir_for_test.path_join("Goblin-Boss 2.GLB"))
	_save(Figures.dir_for_test.path_join("download(3).glb"), "Skeleton")
	FileAccess.open(Figures.dir_for_test.path_join("ogre.glb"), FileAccess.WRITE).store_string("not a model")
	FileAccess.open(Figures.dir_for_test.path_join("readme.txt"), FileAccess.WRITE).store_string("hello")

	# Which file stands for which token.
	var figs := Figures.all()
	ok("three models found; the broken one and the text left out", figs.size() == 3, figs.map(func(f): return f.path.get_file()))
	var who := func(names: Array) -> String:
		var f := Figures.pick(figs, names)
		return "" if f.is_empty() else str(f.path).get_file()
	ok("\"Goblin 3\": the goblin", who.call(["Goblin 3"]) == "goblin.glb", who.call(["Goblin 3"]))
	ok("\"Goblin Boss\": the boss, more words fit", who.call(["Goblin Boss"]) == "Goblin-Boss 2.GLB", who.call(["Goblin Boss"]))
	ok("a token with a name of its own: by its monster", who.call(["Snell", "goblin"]) == "goblin.glb", who.call(["Snell", "goblin"]))
	ok("a renamed file: by the name inside it", who.call(["Skeleton"]) == "download(3).glb", who.call(["Skeleton"]))
	ok("nobody's: none (\"Ogre\", \"Hobgoblin\")", who.call(["Ogre"]) == "" and who.call(["Hobgoblin"]) == "", [who.call(["Ogre"]), who.call(["Hobgoblin"])])

	# The three looks: one person, the look the player picked, or the nearest there is.
	var three := []
	for x in [["bandit.glb", 0], ["bandit-boss.glb", 3], ["bandit-joking.glb", 1]]:
		_save(Figures.dir_for_test.path_join(x[0]), "Bandit", x[1])
	three = Figures.all()
	var looks := func(list: Array, nm: String) -> Array:
		return [1, 2, 3].map(func(n): return str(Figures.pick(list, [nm], n).get("path", "")).get_file())
	ok("Joking, Every day, Boss fight: each its own file", looks.call(three, "Bandit 2") == ["bandit-joking.glb", "bandit.glb", "bandit-boss.glb"], looks.call(three, "Bandit 2"))
	ok("nothing said: Boss fight", str(Figures.pick(three, ["Bandit"]).path).get_file() == "bandit-boss.glb")
	var two := three.filter(func(f): return f.path.get_file() != "bandit-boss.glb")
	ok("no Boss fight one: Every day, not Joking", looks.call(two, "Bandit") == ["bandit-joking.glb", "bandit.glb", "bandit.glb"], looks.call(two, "Bandit"))
	ok("somebody else's \"goblin boss\" (no look told) is still the Goblin Boss", looks.call(three, "Goblin Boss") == ["Goblin-Boss 2.GLB", "Goblin-Boss 2.GLB", "Goblin-Boss 2.GLB"], looks.call(three, "Goblin Boss"))

	# Made light.
	var bones: Dictionary = Figures.pick(figs, ["Skeleton"])
	var md5 := FileAccess.get_md5(bones.path)
	var before := _model()
	var whole := _count(before)
	var fig := Figures.make(bones.path)
	ok("it opens", fig != null)
	if fig == null:
		quit(1)
		return
	var body := _count(fig, "Body")
	ok("the body: from %d triangles to about 12,000" % whole, whole > 70000 and body > 5000 and body < 19000, body)
	ok("a small part stays whole", _count(fig, "eyes_open") == _count(before, "eyes_open"), [_count(fig, "eyes_open"), _count(before, "eyes_open")])
	ok("a face no pose shows is left out", fig.find_child("eyes_shut", true, false) == null)
	var mi: MeshInstance3D = fig.find_child("Body", true, false)
	var lods: Array = RenderingServer.mesh_get_surface(mi.mesh.get_rid(), 0).get("lods", [])
	ok("coarser sets for far away are in it", lods.size() > 0, lods.size())
	var skin := mi.mesh.surface_get_material(0) as BaseMaterial3D
	ok("its picture 512 wide, no normal map", skin.albedo_texture != null and skin.albedo_texture.get_width() == 512 and not skin.normal_enabled, skin.albedo_texture)
	ok("its height told by the file, and measured", is_equal_approx(fig.get_meta("height"), 0.7) and absf(fig.get_meta("tall") - 1.0) < 0.06, [fig.get_meta("height"), fig.get_meta("tall")])
	var low := (mi.get_parent() as Node3D).position.y + mi.position.y - 0.5
	var up := mi.get_parent()
	while up != fig and up != null:
		up = up.get_parent()
		if up is Node3D and up != fig:
			low += up.position.y
	ok("its feet on the floor", absf(low) < 0.06, low)
	fig.free()

	# The kept copy.
	var ps := Figures.ready_scene(bones)
	ok("a kept copy is made", ps != null and FileAccess.file_exists(Figures.kept_path(bones)))
	var t0 := Time.get_ticks_msec()
	var again := Figures.ready_scene(bones).instantiate()
	print("the kept copy opens in ", Time.get_ticks_msec() - t0, " ms")
	ok("the kept copy: the same figure", _count(again, "Body") == body and is_equal_approx(again.get_meta("height"), 0.7), _count(again, "Body"))
	again.free()
	ok("the player's own file is as it was", FileAccess.get_md5(bones.path) == md5)
	DirAccess.remove_absolute(bones.path)
	Figures.tidy(Figures.all())
	ok("the model gone: its kept copy too", not FileAccess.file_exists(Figures.kept_path(bones)))

	# The way in for a model that's loaded already (Panel Maker's): the original stays as it was.
	var own: MeshInstance3D = before.find_child("Body", false, false)
	var mesh0 := own.mesh
	var m0 := mesh0.surface_get_material(0) as BaseMaterial3D
	Lighten.scene(before, 12000, 512, func(n: String) -> bool: return n != "eyes_shut")
	ok("a loaded model thinned in place", own.mesh != mesh0 and absi(_count(before, "Body") - body) < 3000, _count(before, "Body"))
	ok("…its first mesh and material unchanged", Lighten.count(mesh0) > 70000 and m0.normal_enabled and m0.albedo_texture.get_width() == 1024)
	ok("…the light one has the small picture", (own.mesh.surface_get_material(0) as BaseMaterial3D).albedo_texture.get_width() == 512)
	before.free()

	# Hidden until it's found.
	var V3 := load("res://ui/map_view_3d.gd")
	V3.CFG_PATH = out.path_join("prefs.cfg")
	V3.pref_set("map_token_3d", "figures")
	ok("not found yet: standees, whatever was kept", V3.saved_token_style() == "standees", V3.saved_token_style())
	V3.pref_set("map_figures", "on")
	ok("found: figures", V3.saved_token_style() == "figures", V3.saved_token_style())

	ok("the look: Boss fight at first", V3.figures_look() == 3, V3.figures_look())
	V3.pref_set("map_figures_look", "1")
	ok("…and kept", V3.figures_look() == 1, V3.figures_look())

	# Models put in with "Add models".
	var other := out.path_join("other")
	DirAccess.make_dir_recursive_absolute(other)
	_save(other.path_join("wolf.glb"), "Wolf")
	_save(other.path_join("lich.glb"), "Lich", 3)
	DirAccess.rename_absolute(other.path_join("lich.glb"), other.path_join("1000012"))  # as Android's picker can name one
	FileAccess.open(other.path_join("notes.glb"), FileAccess.WRITE).store_string("not a model at all, only words in a file")
	var told := Figures.take_in(PackedStringArray([other.path_join("wolf.glb"), other.path_join("1000012"), other.path_join("notes.glb")]))
	ok("two taken in, the third named as no model", told.begins_with("Added: wolf.glb, lich-boss.glb.") and "notes.glb isn't a 3D model" in told, told)
	ok("…and found", str(Figures.pick(Figures.all(), ["Lich"]).get("path", "")).get_file() == "lich-boss.glb" and str(Figures.pick(Figures.all(), ["Wolf 2"]).get("path", "")).get_file() == "wolf.glb")
	var in_it := Figures.dir_for_test.path_join("wolf.glb")
	var was := FileAccess.get_md5(in_it)
	ok("one picked in the folder itself stays whole", Figures.take_in(PackedStringArray([in_it])) == "Added: wolf.glb." and FileAccess.get_md5(in_it) == was)

	await _seven_taps(out, V3)
	await _table_view(out, V3)

	print("figures: %d failed" % fails)
	quit(1 if fails else 0)

func _press(c: Control) -> void:
	for down in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = down
		c.gui_input.emit(ev)

# Seven quick taps on the build's date in Settings; it counts the last three. Seven more hide them again.
func _seven_taps(out: String, V3) -> void:
	V3.pref_set("map_figures", "")
	var vp := SubViewport.new()
	vp.size = Vector2i(412, 800)
	root.add_child(vp)
	var r = load("res://ui/roster.gd").new().setup(load("res://core/storage.gd").new(out.path_join("none")))
	vp.add_child(r)
	r.size = Vector2(vp.size)
	for i in 4:
		await process_frame
	r._gear_menu()
	for i in 6:
		await process_frame
	for d in r.overlay.get_children():
		if d.has_meta("scroll"):
			d.get_meta("scroll").scroll_vertical = 100000  # the date is the last line
	for i in 2:
		await process_frame
	var line: Control
	for l in r.overlay.find_children("*", "Label", true, false):
		if str(l.text).begins_with("Build "):
			line = l
	var says := func() -> String:
		var p: Node = r.overlay.find_child("Pill", false, false)
		return "" if p == null else str(p.find_children("*", "Label", true, false)[0].text)
	var told := []
	for i in 6:
		_press(line)
		told.append(says.call())
	ok("the first three say nothing, then it counts", told == ["", "", "", "3 more taps…", "2 more taps…", "1 more tap…"], told)
	ok("six taps: not found", not V3.figures_found())
	_press(line)
	ok("seven: found", V3.figures_found() and "You found the 3D figures!" in says.call(), says.call())
	for i in 3:
		await process_frame
	var pill: Rect2 = r.overlay.find_child("Pill", false, false).get_global_rect()
	ok("the words are on the screen", pill.position.x >= 0 and pill.end.x <= vp.size.x and pill.position.y >= 0 and pill.end.y <= vp.size.y, pill)
	for i in 6:
		_press(line)
	r._tap_ms -= 2000  # a pause
	_press(line)
	ok("a pause starts the count again", V3.figures_found() and r._taps == 1, r._taps)
	for i in 6:
		_press(line)
	ok("seven more: hidden again", not V3.figures_found() and "hidden again" in says.call(), says.call())
	r.queue_free()
	vp.queue_free()
	for i in 2:
		await process_frame

# Table view on the map: as ever until the figures are found, then the third choice and its looks.
func _table_view(out: String, V3) -> void:
	V3.pref_set("map_figures", "")
	V3.pref_set("map_figures_look", "3")
	V3.pref_set("map_token_3d", "standees")
	var img := Image.create(400, 300, false, Image.FORMAT_RGB8)
	img.save_png(out.path_join("map.png"))
	var rec := {"map": out.path_join("map.png"), "table": true, "grid": {"x": 0.0, "y": 0.0, "w": 0.1, "h": 0.1, "across": 10, "down": 10, "feet": 5},
		"tokens": [{"id": "g1", "name": "Goblin 1", "art": "goblin", "c": 4, "r": 5, "hp": 7, "hp_max": 7}, {"id": "g2", "name": "Ogre", "art": "ogre", "c": 6, "r": 5, "hp": 7, "hp_max": 7}]}
	var ch := {"kind": "dm", "identity": {"name": "Morrow"}, "maps": [rec]}
	var net = load("res://core/table_net.gd").get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.role = "host"
	net.ch = ch
	net.shared_file = load("res://core/map_photo.gd").map_file(rec)
	var vp := SubViewport.new()
	vp.size = Vector2i(900, 700)
	root.add_child(vp)
	var mv = load("res://ui/map_view.gd").new().setup(ch, load("res://ui/themes.gd").get_theme("obsidian"))
	vp.add_child(mv)
	mv.size = Vector2(vp.size)
	for i in 4:
		await process_frame
	mv.set_view_mode("iso")
	mv._view_pop()
	var pop := func(nm: String) -> Control:
		return mv._pop_node.find_child(nm, true, false) if is_instance_valid(mv._pop_node) else null
	ok("not found: Standees or Pucks, no word of figures", pop.call("TokenStyleChip") != null and pop.call("TokenStyle_figures") == null)
	V3.pref_set("map_figures", "on")
	mv._view_pop()
	mv._view_pop() if pop.call("TokenStyle_figures") == null else null  # (a second tap on it closes it first)
	ok("found: Figures is the third choice", pop.call("TokenStyle_figures") != null and pop.call("TokenStyle_pucks") != null and pop.call("FigureLook_3") == null)
	_press(pop.call("TokenStyle_figures"))
	for i in 6:
		await process_frame
	ok("picked: kept, with the three looks and a way to add models", V3.saved_token_style() == "figures" and pop.call("FigureLook_1") != null and pop.call("FigureLook_3") != null and pop.call("AddFigures") != null, V3.saved_token_style())
	_press(pop.call("FigureLook_1"))
	for i in 3:
		await process_frame
	ok("Joking picked: kept", V3.figures_look() == 1, V3.figures_look())
	var v3 = mv._view3d
	var on_map := func() -> int:
		return v3.find_children("Figure*", "Node3D", true, false).filter(func(n): return n.has_meta("tall")).size()
	var t0 := Time.get_ticks_msec()
	while on_map.call() == 0 and Time.get_ticks_msec() - t0 < 30000:
		await process_frame
	ok("the goblin's model stands on the map, the ogre keeps its standee", on_map.call() == 1, on_map.call())
	mv.queue_free()
	vp.queue_free()
	await process_frame
