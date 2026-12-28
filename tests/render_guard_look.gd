# Pictures of which way everyone looks (ui/guard_look.gd, ui/fx/map_shade.gd): the DM's map with the card, or a player's.
# godot-offscreen.sh WxH env HOME=/tmp/x CC_TABLE_CFG=/tmp/x/t.cfg godot --path . -s res://tests/render_guard_look.gd -- OUT.png 2d|orbit WxH SCALE THEME [dark] [many] [eri] [explore]
# dark: a dark map with a torch. many: six guards. WxH: in units, times SCALE for the picture.
# eri: Eri's own map instead (she sees only what's in front of her), and explore: with Explore's fog on it.
extends SceneTree

const K := preload("res://ui/kit.gd")
const Walls := preload("res://core/walls.gd")

func _initialize() -> void:
	_run.call_deferred()

func _wait(n: int) -> void:
	for i in n:
		await process_frame

# A floor of flagstones, no map of anybody's.
func _floor(to: String) -> void:
	var img := Image.create(1280, 768, false, Image.FORMAT_RGB8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for y in 12:
		for x in 20:
			img.fill_rect(Rect2i(x * 64, y * 64, 64, 64), Color(0.27, 0.25, 0.22))
			img.fill_rect(Rect2i(x * 64 + 1, y * 64 + 1, 62, 62), Color(0.44, 0.41, 0.36) * rng.randf_range(0.88, 1.08))
	img.save_png(to)

func _run() -> void:
	OS.low_processor_usage_mode = false
	var a := OS.get_cmdline_user_args()
	var out: String = a[0]
	K.S = float(a[3])
	var dir := out.get_base_dir()
	load("res://ui/map_view_3d.gd").CFG_PATH = dir.path_join("view.cfg")
	load("res://ui/map_menu.gd").hint_file = dir.path_join("menu.cfg")
	var pic := dir.path_join("guard-floor.png")
	_floor(pic)
	var size := Vector2i(Vector2(int(a[2].get_slice("x", 0)), int(a[2].get_slice("x", 1))) * K.S)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = size
	var walls := [Walls.make(Vector2(0, 0), Vector2(20, 0)), Walls.make(Vector2(20, 0), Vector2(20, 12)), Walls.make(Vector2(20, 12), Vector2(0, 12)), Walls.make(Vector2(0, 12), Vector2(0, 0)),
		Walls.make(Vector2(11, 0), Vector2(11, 4)), Walls.make(Vector2(11, 4), Vector2(11, 5), "door").merged({"open": true}), Walls.make(Vector2(11, 5), Vector2(11, 12))]
	var toks := [{"id": "p1", "name": "Eri", "owner": "d1", "c": 3, "r": 9, "color": "#c86fd6"}, {"id": "p2", "name": "Holt", "owner": "d2", "c": 1, "r": 2, "color": "#5890e0"},
		{"id": "b1", "name": "Bram (Bandit)", "art": "bandit", "c": 4, "r": 4, "hp": 11, "hp_max": 11, "facing": 0}, {"id": "g1", "name": "Grik (Goblin)", "art": "goblin", "c": 16, "r": 3, "hp": 7, "hp_max": 7, "facing": 100}]
	if a.has("many"):
		for i in 4:
			toks.append({"id": "m%d" % i, "name": ["Snag", "Moll", "Pike", "Tuck"][i] + " (Goblin)", "art": "goblin", "c": [8, 14, 18, 1][i], "r": [9, 9, 8, 7][i], "hp": 7, "hp_max": 7, "facing": [200, 300, 180, 330][i]})
	var rec := {"map": pic, "table": true, "grid": {"across": 20, "down": 12, "x": 0.0, "y": 0.0, "w": 0.05, "h": 1.0 / 12.0}, "walls": walls, "tokens": toks}
	if a.has("dark"):
		rec.merge({"light": "dark", "lights": [{"at": [6.5, 1.0], "k": "torch"}]})
	if a.has("explore"):
		rec.merge({"fog": true, "explore": true, "rooms": []})
	var eri := a.has("eri")
	if eri:
		toks[0].erase("owner")
		toks[0]["me"] = true
	var net = load("res://core/table_net.gd").get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.save_cb = func(): pass
	net.ch = {"id": "dm", "kind": "dm", "identity": {"name": "DM"}, "state": {}, "maps": [rec]} if not eri else {"id": "eri", "identity": {"name": "Eri"}, "state": {}, "maps": [rec]}
	net.shared_file = "guard-floor.png"
	net.role = "host"
	net.make_dm(net.device_id())
	net.set_house("look", "on")
	if eri:
		net.dm = "d9"
	for x in [[1, "d1", "Eri"], [2, "d2", "Holt"]]:
		net.peers[x[0]] = {"tcp": null, "state": "in", "device": x[1], "name": x[2], "char": x[2], "out": []}
	var bg := ColorRect.new()
	bg.color = load("res://ui/themes.gd").get_theme(a[4]).bg.fill
	K.full(bg)
	root.add_child(bg)
	var mv = load("res://ui/map_view.gd").new().setup(net.ch, load("res://ui/themes.gd").get_theme(a[4]))
	mv.start_on_me = false
	root.add_child(mv)
	mv.size = Vector2(size)
	await _wait(20)
	mv.set_view_mode(a[1])
	await _wait(30)
	for x in [["p1", 7, 7], ["p2", 8, 3]]:  # they walk into its sight
		var tk: Dictionary = mv._tokens()[mv._token_index(x[0])]
		tk.c = x[1]
		tk.r = x[2]
		mv._changed()
		mv._canvas.queue_redraw()
		await _wait(3)
	if eri:
		net.face_me(0)
	await _wait(60)
	print("could see: ", mv.guards.pairs())
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out)
	print("wrote ", out)
	net.role = ""
	quit()
