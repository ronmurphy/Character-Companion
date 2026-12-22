# Renders the DM's wizard (ui/dm_ask.gd) to OUT, the chat's words made up (no agent runs):
#   on (the tablet, a fight on: Ask lit, the chat in the drawer, the hat), hat (the chat shut, an
#   answer waiting: the gold dot), history (History opened: the chat shut, the hat stays), off (put
#   away), home (the DM screen on a phone, with "Ask the wizard"), page (its chat on a page), kb (the
#   tablet with a pretend keyboard up: the drawer stays above it), host (Host on the DM screen, then
#   Ask: one bar, nothing behind it), plan (the wizard's plan to tick, core/dm_do.gd, its ghosts on the
#   map), done (the plan done: the note on the map with Undo), asks (••• with "Wizard asks before doing").
# Needs a window (godot-offscreen.sh); its own table ports and chat folder, so it never meets a real
# table or the app's own chats:
#   CC_TABLE_PORTS=500 CC_AGENT_FILES=OUT/agent_files godot --path app -s res://tests/render_dm_ask.gd -- OUT MAP_JPG [SHOT...]
extends SceneTree

const K := preload("res://ui/kit.gd")
const DmHome := preload("res://ui/dm_home.gd")
const AgentDesk := preload("res://core/agent_desk.gd")

var out := ""
var map_jpg := ""

func _initialize() -> void:
	OS.low_processor_usage_mode = false  # draw every frame: renders wait for one
	K.S = 1.5
	_run.call_deferred()

func _frames(n := 8) -> void:
	for i in n:
		await process_frame
	await RenderingServer.frame_post_draw

func _chat(d) -> void:
	d.messages = []
	var at := Time.get_datetime_string_from_system(false, true)
	d.messages.append({"who": "me", "text": "Goblin 2 is next to Sela and Harrok. What would it do?", "at": at})
	d.messages.append({"who": "agent", "shown": true, "at": at, "text": "**Nimble Escape**: it can Disengage as a bonus action, step out of reach with no opportunity attacks, then shoot its **shortbow** (+4 to hit, 1d6 + 2 piercing). Sela's AC is 13 and Harrok's 16, so Sela is the likelier hit.", "sources": [{"title": "SRD 5.1 · Goblin", "url": "https://open5e.com"}]})
	d.messages.append({"who": "me", "text": "Roll its Stealth, just for me.", "at": at})
	d.messages.append({"who": "roll", "text": "Goblin 2 Stealth: 1d20+6 (11) = 17", "short": "Goblin 2 Stealth: 17", "at": at})
	d.changed.emit()

func _run() -> void:
	var a := OS.get_cmdline_user_args()
	out = a[0]
	if OS.get_environment("CC_TABLE_PORTS") == "" or OS.get_environment("CC_AGENT_FILES") == "":
		printerr("set CC_TABLE_PORTS and CC_AGENT_FILES (see the top of this file)")
		quit(1)
		return
	map_jpg = a[1]
	DirAccess.make_dir_recursive_absolute(out)
	DmHome.PATH = out.path_join("dm.json")
	load("res://core/monsters.gd").dir = out.path_join("mon")
	DirAccess.make_dir_recursive_absolute(out.path_join("mon"))
	var shots: Array = a.slice(2) if a.size() > 2 else ["on", "hat", "history", "off", "kb", "home", "page"]
	for shot in shots:
		var phone: bool = shot in ["home", "page"]
		var vp := SubViewport.new()
		vp.size = Vector2i(int(412 * K.S), int(915 * K.S)) if phone else Vector2i(int(1465 * K.S), int(915 * K.S))
		vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		root.add_child(vp)
		root.size = vp.size
		var f := FileAccess.open(DmHome.PATH, FileAccess.WRITE)
		f.store_string(JSON.stringify({"id": "dm", "kind": "dm", "identity": {"name": "Dungeon Master"}, "display": {"theme": "obsidian"},
			"maps": [{"map": map_jpg, "at": "2026-12-11 20:00:00", "grid": {"across": 24, "down": 16, "feet": 5, "x": 0, "y": 0, "w": 1.0 / 24, "h": 1.0 / 16},
				"tokens": [{"name": "Goblin", "art": "goblin", "c": 9, "r": 6, "id": "g1", "hp": 7}, {"name": "Goblin 2", "art": "goblin", "c": 12, "r": 8, "id": "g2", "hp": 7},
					{"name": "Sela", "color": "#d94f4f", "c": 11, "r": 9, "id": "p1"}, {"name": "Harrok", "color": "#4f7fd9", "c": 13, "r": 9, "id": "p2"}]}]}))
		f.close()
		var st = load("res://core/storage.gd").new(out.path_join("chars"))
		var c: Control = DmHome.new().setup(st)
		c.size = Vector2(vp.size)
		c.phone = phone
		vp.add_child(c)
		await _frames(3)
		_chat(AgentDesk.for_character(c.dm))
		var net = load("res://core/table_net.gd").get_net(self)
		var tu: Control = null
		if shot == "page":
			c._ask_page()
		elif shot == "host":
			net.role = ""
			c._host()  # Host on the DM screen: the map opens and shares itself (one bar, 2026-12-08)
			await _frames(3)
			c.get_node("DmAsk").toggle_on()
		elif not phone:
			c._open_map()
			net.role = ""
			net.host(c.dm, c._save)
			net.share(c.mv.current())
			tu = load("res://ui/turn_ui.gd").new()
			tu.force_mode = "bar"
			vp.add_child(tu)
			tu.size = Vector2(vp.size)
			tu.set_character({}, "obsidian")
			tu.active = true
			await _frames(3)
			if not shot in ["plan", "done", "asks"]:
				c.mv._start_fight()
			await _frames(3)
			var da: Control = c.get_node("DmAsk")
			da.toggle_on()  # Ask in the bar
			if shot == "kb":
				da._kb_fake = 380 * K.S
			if shot == "hat":
				da.close_chat()
				var d = da.desk()
				d.messages.append({"who": "me", "text": "A name for the innkeeper?", "at": Time.get_datetime_string_from_system(false, true)})
				d.messages.append({"who": "agent", "text": "Brannoc Tallow: stout, flour on his sleeves, laughs before he answers.", "at": Time.get_datetime_string_from_system(false, true)})
				d.changed.emit()
			if shot == "history":
				for k in c.mv._bar.find_children("*", "Label", true, false):
					if k.text == "History":
						var chip: Control = k.get_parent().get_parent()
						var ev := InputEventMouseButton.new()
						ev.button_index = MOUSE_BUTTON_LEFT
						ev.pressed = true
						chip.gui_input.emit(ev)
						ev = ev.duplicate()
						ev.pressed = false
						chip.gui_input.emit(ev)
			if shot == "off":
				da.toggle_on()  # Ask again: put away
			if shot in ["plan", "done"]:
				var d = da.desk()
				d.messages = [{"who": "me", "text": "Four goblins jump out of the trees on the right. Mark the spot, make it dusk, and start the fight.", "at": Time.get_datetime_string_from_system(false, true)}]
				var r: Dictionary = load("res://core/agent_tools.gd").run(d, "do", {"title": "Goblins from the trees", "steps": [{"do": "add_monster", "monster": "goblin", "count": 4, "at": [18, 5]},
					{"do": "map_note", "text": "The goblins hid here", "at": [19, 4]}, {"do": "daylight", "to": "dim"}, {"do": "start_fight"}]})
				print(r)
				await _frames(3)
				if shot == "done":
					await create_timer(0.5).timeout  # the map glides to the ghosts
					d.plan_tick(r.wait, 2)
					d.answer(r.wait, true)
					await create_timer(1.2).timeout
			if shot == "asks":
				da.close_chat()
				c.mv._more_menu([])
		await _frames(12)
		vp.get_texture().get_image().save_png(out.path_join("dm-ask-%s.png" % shot))
		print("saved dm-ask-", shot)
		if tu != null:
			net.fight = {}
		net.stop()
		vp.queue_free()
		await process_frame
	quit()
