# Renders the free ways to a wizard (ui/free_wizard.gd) to OUT: ask (a character's Ask with no
# wizard: Gemini, OpenRouter, Other ways), gemini (back from Google: a key found on the clipboard),
# openrouter (its sheet over Ask), setup (the agent settings: the free card on top), setup_on
# (Gemini in use), dm (the DM's Ask on the tablet). No browser opens and no key is real.
# Needs a window (godot-offscreen.sh); its own settings, chats and table ports:
#   CC_AGENT_CFG=OUT/agent.cfg CC_AGENT_FILES=OUT/agent_files CC_TABLE_PORTS=700 godot --path app -s res://tests/render_free_wizard.gd -- OUT DDB_JSON MAP_JPG [SHOT...]
extends SceneTree

const K := preload("res://ui/kit.gd")
const Prefs := preload("res://core/agent_prefs.gd")
const FreeKeys := preload("res://core/free_keys.gd")
const ImportDDB := preload("res://core/import_ddb.gd")
const Sheet := preload("res://ui/sheet.gd")
const Roster := preload("res://ui/roster.gd")
const DmHome := preload("res://ui/dm_home.gd")

const GKEY := "AIzaSyD3m0-k3y_f0r_p1ctur3s_0nly_abk3Qf"

func _initialize() -> void:
	OS.low_processor_usage_mode = false  # draw every frame: renders wait for one
	K.S = 2.0
	_run.call_deferred()

func _frames(n := 8) -> void:
	for i in n:
		await process_frame

func _tap_text(n: Node, text: String) -> void:
	var ls := n.find_children("*", "Label", true, false).filter(func(l): return l.text == text)
	var c: Node = ls[0] if ls.size() else null
	while c != null:
		for down in [true, false]:
			var ev := InputEventMouseButton.new()
			ev.button_index = MOUSE_BUTTON_LEFT
			ev.pressed = down
			ev.global_position = Vector2(4, 4)
			c.gui_input.emit(ev)
		if c is PanelContainer:
			break
		c = c.get_parent()

func _run() -> void:
	var a := OS.get_cmdline_user_args()
	if OS.get_environment("CC_AGENT_CFG") == "" or OS.get_environment("CC_AGENT_FILES") == "" or OS.get_environment("CC_TABLE_PORTS") == "":
		printerr("set CC_AGENT_CFG, CC_AGENT_FILES and CC_TABLE_PORTS (see the top of this file)")
		quit(1)
		return
	var out: String = a[0]
	var raw = JSON.parse_string(FileAccess.get_file_as_string(a[1]))
	var map_jpg: String = a[2]
	FreeKeys.opened = []
	DirAccess.make_dir_recursive_absolute(out)
	for shot in (a.slice(3) if a.size() > 3 else ["ask", "gemini", "openrouter", "setup", "setup_on", "dm"]):
		Prefs.set_values({"kind": "none", "provider": "anthropic", "model": ""})
		Prefs.set_api_key("", "gemini")
		if shot == "setup_on":
			FreeKeys.use_key("gemini", GKEY)
		var tablet: bool = shot == "dm"
		var vp := SubViewport.new()
		vp.size = Vector2i(int(1465 * K.S), int(915 * K.S)) if tablet else Vector2i(int(412 * K.S), int(915 * K.S))
		vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		root.add_child(vp)
		root.size = vp.size
		if shot in ["ask", "gemini", "openrouter"]:
			var ch: Dictionary = JSON.parse_string(JSON.stringify(ImportDDB.convert(raw)))
			ch["display"] = {"theme": "obsidian"}
			ch["id"] = "render-free-" + shot
			var sh = Sheet.new()
			sh.setup(ch)
			vp.add_child(sh)
			sh.size = Vector2(vp.size)
			await _frames(3)
			sh._ask_open(false)
			await _frames()
			if shot == "gemini":
				_tap_text(sh._chat, "Google Gemini")
				await _frames(3)
				sh._chat._tail.clipboard_seen(GKEY)
			elif shot == "openrouter":
				_tap_text(sh._chat, "OpenRouter")
		elif shot in ["setup", "setup_on"]:
			var dir := out.path_join("chars")
			var store = load("res://core/storage.gd").new(dir)
			var r = Roster.new().setup(store)
			vp.add_child(r)
			r.size = Vector2(vp.size)
			await _frames(3)
			r.show_agent_setup()
		else:
			DmHome.PATH = out.path_join("dm.json")
			load("res://core/monsters.gd").dir = out.path_join("mon")
			var f := FileAccess.open(DmHome.PATH, FileAccess.WRITE)
			f.store_string(JSON.stringify({"id": "dm", "kind": "dm", "identity": {"name": "Dungeon Master"}, "display": {"theme": "obsidian"},
				"maps": [{"map": map_jpg, "at": "2026-12-11 20:00:00", "grid": {"across": 24, "down": 16, "feet": 5},
					"tokens": [{"name": "Goblin", "art": "goblin", "c": 9, "r": 6, "id": "g1", "hp": 7}, {"name": "Sela", "color": "#d94f4f", "c": 11, "r": 9, "id": "p1"}]}]}))
			f.close()
			var c: Control = DmHome.new().setup(load("res://core/storage.gd").new(out.path_join("chars")))
			c.size = Vector2(vp.size)
			vp.add_child(c)
			await _frames(3)
			c._open_map()
			await _frames(3)
			c.get_node("DmAsk").toggle_on()
		await _frames(12)
		await RenderingServer.frame_post_draw
		vp.get_texture().get_image().save_png(out.path_join("free-%s.png" % shot))
		print("saved ", shot)
		vp.queue_free()
		await _frames(3)
	print("opened (not really): ", FreeKeys.opened)
	quit()
