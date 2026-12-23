# Pictures of the play test (core/play_test.gd, ui/girls_bar.gd, ui/play_test.gd): the start window, a fight on
# Auto, her turn on Me, the report. Run off the screen, with a HOME of its own:
#   godot-offscreen.sh 1400x900 env HOME=/tmp/x XDG_DATA_HOME=/tmp/x/d XDG_CONFIG_HOME=/tmp/x/c CC_TABLE_PORTS=-19900 \
#     CC_TABLE_CFG=/tmp/x/t.cfg godot --audio-driver Dummy --path . --resolution 1400x900 -s res://tests/render_play_test.gd -- OUT NAME SCALE YEAR [which…]
# which: start auto me sheet report (all without one). explore: the Explore window, them on their way, the run's
# report (with CC_DM a DM's own file and CC_DM_MAP the map in it, 0 the first; CC_AT "c,r": where they start;
# CC_LEAD, CC_LEVEL; CC_GOAL: the start of a monster's name; CC_FIGHTS, CC_STEPS: stopped after so many).
extends SceneTree

const DmHome := preload("res://ui/dm_home.gd")
const TableNet := preload("res://core/table_net.gd")
const PT := preload("res://core/play_test.gd")
const K := preload("res://ui/kit.gd")

var out := ""
var nm := ""
var which := []

func _initialize() -> void:
	create_timer(50, true, false, true).timeout.connect(func(): print("STOPPED PARTWAY"); quit(1))
	_run.call_deferred()

func _shot(what: String) -> void:
	for i in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_jpg(out.path_join("%s-%s.jpg" % [nm, what]), 0.9)
	print("shot ", what)

func _run() -> void:
	var a := OS.get_cmdline_user_args()
	out = a[0]
	nm = a[1]
	K.S = float(a[2])
	var ed: String = a[3]
	which = a.slice(4)
	var dir := OS.get_environment("HOME")
	DirAccess.make_dir_recursive_absolute(dir.path_join("mon"))
	DirAccess.make_dir_recursive_absolute(out)
	load("res://core/monsters.gd").dir = dir.path_join("mon")
	DmHome.PATH = dir.path_join("dm.json")
	var pic := OS.get_environment("CC_MAP") if OS.get_environment("CC_MAP") != "" else dir.path_join("map.png")
	if OS.get_environment("CC_MAP") == "":
		var img := Image.create(960, 640, false, Image.FORMAT_RGB8)
		for x in 24:
			for y in 16:
				img.fill_rect(Rect2i(x * 40, y * 40, 40, 40), Color(0.27, 0.36, 0.25) if (x + y) % 2 else Color(0.3, 0.39, 0.27))
		img.save_png(pic)
	var toks := []
	for i in 5:
		toks.append({"name": "Goblin %d" % (i + 1), "art": "goblin" if ed == "2014" else "goblin-warrior", "ed": ed, "c": 14 + (i % 3) * 2, "r": 5 + (i / 3) * 3, "id": "m%d" % i})
	var f := FileAccess.open(DmHome.PATH, FileAccess.WRITE)
	f.store_string(JSON.stringify({"id": "dm", "kind": "dm", "identity": {"name": "Dungeon Master"}, "display": {"theme": "obsidian"}, "maps": [
		{"map": pic, "at": "2026-12-22 20:00:00", "grid": {"across": 24, "down": 16, "feet": 5, "x": 0, "y": 0, "w": 1.0 / 24, "h": 1.0 / 16}, "named": true, "walls": [], "rooms": [], "tokens": toks}]}))
	f.close()
	if OS.get_environment("CC_DM") != "":
		var dm = JSON.parse_string(FileAccess.get_file_as_string(OS.get_environment("CC_DM")))
		dm.maps = [dm.maps[int(OS.get_environment("CC_DM_MAP"))]]
		f = FileAccess.open(DmHome.PATH, FileAccess.WRITE)
		f.store_string(JSON.stringify(dm))
		f.close()
	var vs := Vector2(root.size)
	var home: Control = DmHome.new().setup(load("res://core/storage.gd").new(dir.path_join("chars")))
	home.phone = minf(vs.x, vs.y) / K.S < 600  # as main.gd: a phone's turn list never docks beside the map
	home.size = vs
	root.add_child(home)
	var tu: Control = load("res://ui/turn_ui.gd").new()  # over every screen, as main.gd has it
	root.add_child(tu)
	tu.set_character({}, DmHome.dm_theme(home.dm))
	tu.active = true
	for i in 3: await process_frame
	home._open_map()
	for i in 20: await process_frame
	var mv = home.mv
	var net = TableNet.get_net(self)
	load("res://core/edition.gd").lock = ed
	if which.is_empty() or "start" in which:
		mv._play_test()
		await _shot("start")
		get_first_node_in_group("cc_play_test_window").close()
	if "explore" in which:
		await _explore(mv)
		quit()
		return
	print("START ", PT.start(mv, {"level": 5, "auto": {"dorothy": not ("me" in which or which.is_empty())}}))
	mv._rebuild_bar()
	var pt = PT.of(self)
	await _shot("before")
	mv._start_fight()
	Engine.time_scale = 6.0
	var at := Time.get_ticks_msec()
	var did := {}
	while pt.reports.is_empty() and Time.get_ticks_msec() - at < 38000:
		await process_frame
		if net.in_fight() and int(net.fight.get("round", 0)) == 0 and net.fight.list.all(func(e): return e.get("init") != null):
			net.fight_op({"op": "next"})
		if pt.up() == "dorothy" and not pt.auto.dorothy and pt.seats.dorothy.is_my_turn():
			if not did.has("me"):
				did["me"] = true
				Engine.time_scale = 1.0
				for c in pt.bar._row.get_children(): print(c.name, " min ", c.get_combined_minimum_size().x / K.S, " ", c.find_children("*", "HBoxContainer", true, false).map(func(x): return x.get_combined_minimum_size().x / K.S))
				await _shot("me")
				await pt.act("dorothy", pt.moves("dorothy")[0].id)
				await _shot("me2")
				if "sheet" in which or which.is_empty():
					var gs = load("res://ui/girls_sheet.gd").open(mv, pt, "dorothy") if ResourceLoader.exists("res://ui/girls_sheet.gd") else null
					if gs != null:
						for i in 20: await process_frame
						await _shot("sheet")
						gs.close()
						await _shot("shut")
				Engine.time_scale = 6.0
				pt.set_auto("dorothy", true)
		if not did.has("auto") and pt.up() == "rose":
			did["auto"] = true
			await _shot("auto")
		if "me" in which and did.has("me") and which.size() == 1:
			break
	Engine.time_scale = 1.0
	await _shot("report")
	var w = get_first_node_in_group("cc_play_test_window")
	if w != null:
		w.close()
	pt.stop()
	mv._rebuild_bar()
	await _shot("after")
	quit()

func _explore(mv) -> void:
	var lead := OS.get_environment("CC_LEAD") if OS.get_environment("CC_LEAD") != "" else "rose"
	print("START ", PT.start(mv, {"level": maxi(1, int(OS.get_environment("CC_LEVEL"))), "leader": lead}))
	mv._rebuild_bar()
	var pt = PT.of(self)
	var W = load("res://ui/play_test.gd")
	W._was.leader = lead
	while pt.net.players().size() < 5:
		await process_frame
	var at := OS.get_environment("CC_AT").split(",")
	if at.size() == 2:
		mv._drop(pt.token("dorothy"), Vector2i(int(at[0]), int(at[1])))
	if OS.get_environment("CC_3D") != "":
		mv.set_view_mode(OS.get_environment("CC_3D"))
		await _shot("placed")
	elif which.size() < 2:
		await _shot("placed")
	for m in pt.hostiles():
		if OS.get_environment("CC_GOAL") != "" and str(m.name).begins_with(OS.get_environment("CC_GOAL")):
			W._was.goal = str(m.id)
	W.explore(mv, pt)
	await _shot("explore")
	var got := []
	pt.explored.connect(func(r): got.append(r))
	get_first_node_in_group("cc_play_test_window")._go_in()
	Engine.time_scale = 30.0
	var t0 := Time.get_ticks_msec()
	var shot := false
	var most := int(OS.get_environment("CC_FIGHTS"))  # stopped after so many
	while got.is_empty() and Time.get_ticks_msec() - t0 < 16000 and (most <= 0 or pt.adv.fights.size() < most):
		await process_frame
		if OS.get_environment("CC_STEPS") != "" and pt.adv._steps >= int(OS.get_environment("CC_STEPS")):
			shot = true
			Engine.time_scale = 1.0
			await _shot("onway")
			break
		if not shot and pt.exploring() and not pt.net.in_fight() and pt.adv.fights.size() >= 1 and pt.adv._steps > 12:
			shot = true
			Engine.time_scale = 1.0
			await _shot("onway")
			Engine.time_scale = 30.0
	Engine.time_scale = 1.0
	if got.is_empty():
		pt.stop_exploring()
	for i in 20: await process_frame
	await _shot("ran")
	var w = get_first_node_in_group("cc_play_test_window")
	if w != null and w._scroll.get_v_scroll_bar().max_value > w._scroll.size.y:
		w._scroll.scroll_vertical = 100000
		await _shot("ran2")
	if w != null:
		w.close()
	await _shot("ranshut")
	pt.reset_map()
	await _shot("reset")
	pt.stop()
