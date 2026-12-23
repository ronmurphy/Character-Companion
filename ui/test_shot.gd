# The map from above as a picture in a file, for the play test's log (core/test_log.gd): the squares numbered
# along the edges, the walls and doors, each creature with its name. Drawn off the screen, so it's the same in
# 3D, zoomed in or with the cards over it.
extends Control

const Walls := preload("res://core/walls.gd")
const Monsters := preload("res://core/monsters.gd")
const LONG := 2200.0  # its long side, at most
const EDGE := 34.0  # the numbers' strip

var tex: Texture2D
var at := Rect2()  # the map in the picture
var step := Vector2.ONE  # a square in the picture
var g0 := Vector2.ZERO
var across := 0
var down := 0
var walls: Array = []
var toks: Array = []
var hp := {}

# was: token id → {name, hp, max} (core/test_log.gd _was). Everything's copied first: it shows this moment,
# though the picture is loaded, drawn and saved over the next few frames.
static func take(tree: SceneTree, rec: Dictionary, was: Dictionary, file: String) -> void:
	var path := str(rec.get("map", ""))
	var g: Dictionary = rec.get("grid", {}) if rec.get("grid") is Dictionary else {}
	if not FileAccess.file_exists(path) or float(g.get("w", 0)) <= 0:
		return
	var c = load("res://ui/test_shot.gd").new()
	c.across = int(g.get("across", 0))
	c.down = int(g.get("down", 0))
	c.walls = Walls.of(rec).duplicate(true)
	c.toks = (rec.get("tokens", []) as Array).filter(func(x): return x is Dictionary and not x.has("of")).duplicate(true)
	c.hp = was
	var part := Rect2(float(g.get("x", 0)), float(g.get("y", 0)), float(g.w), float(g.get("h", g.w)))
	# Off the main thread: a big map's picture takes a tenth of a second here, more on a phone.
	var got := [null]
	var job := WorkerThreadPool.add_task(func():
		var img := Image.load_from_file(path)
		if img != null and not img.is_empty():
			var k := minf(1.0, (LONG - EDGE) / maxf(img.get_width(), img.get_height()))
			if k < 1.0:
				img.resize(int(img.get_width() * k), int(img.get_height() * k), Image.INTERPOLATE_BILINEAR)
			got[0] = img)
	while not WorkerThreadPool.is_task_completed(job):
		await tree.process_frame
	WorkerThreadPool.wait_for_task_completion(job)
	if got[0] == null:
		c.free()
		return
	c.tex = ImageTexture.create_from_image(got[0])
	c.at = Rect2(Vector2(EDGE, EDGE), Vector2(got[0].get_size()))
	c.step = part.size * c.at.size
	c.g0 = c.at.position + part.position * c.at.size
	var vp := SubViewport.new()
	vp.name = "TestShot"
	vp.size = Vector2i(c.at.end)
	vp.disable_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	c.size = Vector2(vp.size)
	vp.add_child(c)
	tree.root.add_child(vp)
	# Two frames drawn, or a second and a half and one by force (a window that's hidden draws none).
	var n := [0]
	var drawn := func(): n[0] += 1
	RenderingServer.frame_post_draw.connect(drawn)
	var till := Time.get_ticks_msec() + 1500
	while n[0] < 2 and Time.get_ticks_msec() < till:
		await tree.process_frame
	RenderingServer.frame_post_draw.disconnect(drawn)
	if n[0] < 2:
		RenderingServer.force_draw(false)
	var out := vp.get_texture().get_image()
	vp.queue_free()
	if out != null and not out.is_empty():
		WorkerThreadPool.add_task(func(): out.save_jpg(file, 0.88))

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("#10141c"))
	draw_texture_rect(tex, at, false)
	var font := ThemeDB.fallback_font
	var fs := int(clampf(step.x * 0.42, 11, 20))
	for c in across + 1:
		var x := g0.x + c * step.x
		draw_line(Vector2(x, at.position.y), Vector2(x, at.end.y), Color(1, 1, 1, 0.34 if c % 5 == 0 else 0.14), 1.0)
		if c < across:
			draw_string(font, Vector2(x, EDGE - 10), str(c), HORIZONTAL_ALIGNMENT_CENTER, step.x, fs, Color.WHITE)
	for r in down + 1:
		var y := g0.y + r * step.y
		draw_line(Vector2(at.position.x, y), Vector2(at.end.x, y), Color(1, 1, 1, 0.34 if r % 5 == 0 else 0.14), 1.0)
		if r < down:
			draw_string(font, Vector2(0, y + step.y / 2 + fs * 0.36), str(r), HORIZONTAL_ALIGNMENT_CENTER, EDGE, fs, Color.WHITE)
	for w in walls:
		if not (w is Dictionary):
			continue
		var col := Color("#5fd0ff")
		if str(w.get("k", "")) == "door":
			col = Color("#5fe08a") if w.get("open", false) else (Color("#ff5a5a") if Walls.locked(w) else Color("#ffb03a"))
		elif str(w.get("k", "")) == "window":
			col = Color("#d9b8ff")
		draw_line(g0 + Walls.a_of(w) * step, g0 + Walls.b_of(w) * step, col, 5.0 if str(w.get("k", "")) == "door" else 3.0)
	for tk in toks:
		var n := maxi(1, Monsters.squares(Monsters.token_size(tk)))
		var mid := g0 + (Vector2(int(tk.get("c", 0)), int(tk.get("r", 0))) + Vector2(n, n) / 2.0) * step
		var x: Dictionary = hp.get(str(tk.get("id", "")), {})
		var gone: bool = int(x.get("max", -1)) > 0 and int(x.get("hp", 1)) <= 0
		var rad := step.x * 0.42 * n
		draw_circle(mid, rad, Color(0, 0, 0, 0.75))
		draw_circle(mid, rad * 0.86, Color(Color.from_string(str(tk.get("color", "")), Color("#888888")), 0.35 if gone else 0.95))
		if gone:
			draw_line(mid - Vector2(rad, rad) * 0.6, mid + Vector2(rad, rad) * 0.6, Color.WHITE, 2.5)
			draw_line(mid + Vector2(-rad, rad) * 0.6, mid + Vector2(rad, -rad) * 0.6, Color.WHITE, 2.5)
		elif str(tk.get("owner", "")) != "":
			draw_arc(mid, rad, 0, TAU, 32, Color.WHITE, 2.5)  # the party: a white ring
		var nm := str(tk.get("name", "?")).get_slice(" (", 0)
		var wide := font.get_string_size(nm, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var p := mid + Vector2(-wide / 2, rad + fs)
		draw_rect(Rect2(p + Vector2(-3, -fs + 1), Vector2(wide + 6, fs + 4)), Color(0, 0, 0, 0.72))
		draw_string(font, p, nm, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color.WHITE)
