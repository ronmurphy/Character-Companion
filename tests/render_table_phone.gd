# Renders Play together on a phone held upright (ui/table_button.gd, ui/table_map.gd; the user's
# pick B, 2026-12-08): the sheet's Join above Rest, the Join card with tables found, ● Map once at
# the table, the Map screen (MAP env: a JPEG), with no map yet, the long press's "Leave …?", and a
# host with a player asking to come in. mapask: on the map in a fight, a spell from the strip asks
# "Cast it with a higher slot?" over the map (ui/sheet.gd pop_layer, 2026-12-13). light, lightcard:
# a dark map, a character with darkvision: the Light button says Darkvision; its card open.
# Needs a window: godot --path app -s res://tests/render_table_phone.gd -- <D&D Beyond JSON> <out dir> [only…]
# (CC_TABLE_CFG set; through ~/.config/plasmallm/tools/godot-offscreen.sh while the screen is locked.)
extends SceneTree
const K := preload("res://ui/kit.gd")
const ImportDDB := preload("res://core/import_ddb.gd")
const Sheet := preload("res://ui/sheet.gd")
const TableMap := preload("res://ui/table_map.gd")

func _initialize() -> void:
	load("res://tests/roll_tap.gd").on(self)  # the roll box's Roll, pressed
	OS.low_processor_usage_mode = false
	K.S = 2.0
	_run.call_deferred()

func _find(n: Node, script: Script) -> Node:
	if n.get_script() == script:
		return n
	for c in n.get_children():
		var f = _find(c, script)
		if f != null:
			return f
	return null

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var obj = JSON.parse_string(FileAccess.get_file_as_string(args[0]))
	var base: Dictionary = obj if obj is Dictionary and obj.get("format") == "dndv-character" else JSON.parse_string(JSON.stringify(ImportDDB.convert(obj)))
	base["display"] = {"theme": OS.get_environment("THEME") if OS.get_environment("THEME") != "" else "obsidian"}  # THEME=vellum…
	var only := args.slice(2)
	var sz := Vector2i(412, 915)
	var map := OS.get_environment("MAP")
	for spec in ["join", "joincard", "asking", "mapbtn", "map", "nomap", "leave", "host", "mapfight", "movefight", "moveoff", "jump", "mapask", "light", "lightcard", "explore"]:
		if only.size() and not (spec in only):
			continue
		var ch := base.duplicate(true)
		var net = load("res://core/table_net.gd").get_net(self)
		net.process_mode = Node.PROCESS_MODE_DISABLED
		net.role = ""
		net.status = ""
		net.found = {}
		net.ch = ch
		net.table_name = "Morrow's table"
		if spec in ["mapbtn", "map", "nomap", "leave", "mapfight", "movefight", "moveoff", "jump", "mapask", "light", "lightcard", "explore"]:
			net.role = "guest"
			net.status = "At Morrow's table"
			net._guest_players = [{"name": "Tamsin Vale", "id": net.device_id()}, {"name": "Sela", "id": "y"}, {"name": "Snag Bentnose", "id": "z", "away": true}, {"name": "Morrow", "id": "q", "dm": true}]
		if spec in ["mapbtn", "map", "leave", "host", "mapfight", "movefight", "moveoff", "jump", "mapask", "light", "lightcard", "explore"]:
			net.shared_file = map.get_file()
			ch["maps"] = [{"map": map, "table": true, "grid": {"x": 0.0, "y": 0.0, "w": 1.0 / 30, "h": 0.05, "across": 30, "down": 20, "feet": 5},
				"tokens": [{"id": "a", "name": "Tamsin Vale", "owner": net.device_id(), "c": 12, "r": 12},
				{"id": "k", "name": "Sela", "owner": "y", "color": "#4f8fd9", "c": 11, "r": 10},
				{"id": "g", "name": "Snag Bentnose", "owner": "z", "color": "#c04040", "c": 15, "r": 13},
				{"id": "b", "name": "Goblin", "art": "goblin", "c": 14, "r": 8}, {"id": "b2", "name": "Goblin 2", "art": "goblin", "c": 16, "r": 9}]}]
		if spec in ["light", "lightcard"]:  # a dark place; darkvision 60 ft and a torch
			ch.maps[0]["light"] = "dark"
			ch.maps[0].tokens[0]["me"] = true  # as TableNet._mark_mine marks it on a phone at the table
			ch["modifiers"] = (ch.get("modifiers") if ch.get("modifiers") is Array else []) + [{"type": "sense", "subType": "darkvision", "value": 60}]
			ch["items"] = (ch.get("items") if ch.get("items") is Array else []) + [{"name": "Torch", "quantity": 5}]
		if spec == "explore":  # Explore's fog: lifted where Tamsin walked with a torch, in the dark
			var W = load("res://core/walls.gd")
			var mr: Dictionary = ch.maps[0]
			mr["light"] = "dark"
			mr["fog"] = true
			mr["explore"] = true
			mr.tokens[0]["me"] = true
			mr.tokens[0]["light"] = OS.get_environment("TORCH")  # TORCH=torch: still carried
			var path := [Vector2(4.5, 18.5), Vector2(6.5, 16.5), Vector2(8.5, 14.5), Vector2(10.5, 13.5), Vector2(12.5, 12.5)]
			if OS.get_environment("PLACE") == "day":  # PLACE=day: by daylight, a wall down x = 16 and one across to the east at y = 6;
				# the party went east of it (Goblin 2's side) and came back: remembered in grey there, the room north of it still fogged
				mr["light"] = "day"
				mr["walls"] = [W.make(Vector2(16, 0), Vector2(16, 20)), W.make(Vector2(16, 6), Vector2(30, 6))]
				path = [Vector2(20.5, 15.5)] + path
			if OS.get_environment("PLACE") == "grove":  # PLACE=grove (MAP: the woods, 30 × 20): by daylight, a fog area
				# over the grove (Gabe's; the user's pick A, 2026-12-15); Tamsin went in, scouted north and came back
				mr["light"] = "day"
				var grove := PackedVector2Array([Vector2(17, 2.2), Vector2(20.5, 0.6), Vector2(25, 0.4), Vector2(28.6, 1.8), Vector2(29.4, 6), Vector2(28.4, 10.6), Vector2(25, 13), Vector2(21, 12.8), Vector2(18, 11.4), Vector2(16.4, 7.5)])
				mr["fog_areas"] = [W.new_fog_area(grove)]
				mr["fog_see"] = 15
				mr.tokens[0]["c"] = 19
				mr.tokens[0]["r"] = 8
				mr.tokens[1]["c"] = 14  # Sela on the path, outside
				mr.tokens[1]["r"] = 11
				mr.tokens[2]["c"] = 9  # Snag further back
				mr.tokens[2]["r"] = 13
				mr.tokens[3]["c"] = 20  # a goblin beside Tamsin: seen
				mr.tokens[3]["r"] = 9
				mr.tokens[4]["c"] = 24  # one in the clearing: hidden
				mr.tokens[4]["r"] = 5
				path = [Vector2(16.8, 10.2), Vector2(18.2, 9.4), Vector2(19.5, 8.5), Vector2(20.4, 6.2), Vector2(21.0, 3.4), Vector2(20.3, 6.2), Vector2(19.5, 8.5)]
			for at in path:
				W.lift(mr, [{"at": at, "eyes": 1.5}], [{"at": at, "bright": 4.0, "dim": 8.0}])
		if spec == "nomap":
			net.shared_file = ""
		if spec == "joincard":
			net.found = {"192.168.1.20:47231": {"name": "Morrow's table", "device": "Computer", "players": 3, "ip": "192.168.1.20", "port": 47231, "at": 1 << 40},
				"192.168.1.31:47231": {"name": "Snag Bentnose's table", "device": "Tablet", "players": 1, "ip": "192.168.1.31", "port": 47231, "at": 1 << 40}}
		if spec == "host":
			# Someone asks to come in: what the host's waiting() lists (no real connection here).
			net.role = "host"
			net.table_name = "Sela's table"
			net.peers = {}  # the one asking comes in after the sheet is up: the Map screen opens by itself
		var ui = null  # the turn order, in a fight
		var vp := SubViewport.new()
		vp.size = Vector2i(int(sz.x * K.S), int(sz.y * K.S))
		vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		root.add_child(vp)
		var holder := Control.new()  # as main is: the Map screen opens beside the sheet
		vp.add_child(holder)
		holder.size = Vector2(vp.size)
		var sh = Sheet.new().setup(ch)
		holder.add_child(sh)
		sh.size = Vector2(vp.size)
		for k in 3:
			await process_frame
		if spec in ["mapfight", "movefight", "moveoff", "jump", "mapask"]:
			# A fight: the turn order and my turn's strip over the bottom (ui/turn_ui.gd).
			var Fight = load("res://core/fight.gd")
			var f: Dictionary = Fight.start([{"id": "a", "name": "Tamsin Vale", "owner": net.device_id()}, {"id": "b", "name": "Goblin", "art": "goblin"},
				{"id": "k", "name": "Sela", "owner": "y"}], net.device_id())
			Fight.set_init(f, "a", 30 if spec in ["movefight", "jump", "mapask"] else 18, 14)
			Fight.set_init(f, "k", 11, 9)
			Fight.set_init(f, "b", 22, 0)
			Fight.next(f)
			net.fight = f
			if spec == "movefight":  # my turn, 10 ft walked already
				net.my_turn()["moved"] = 10
			ui = load("res://ui/turn_ui.gd").new()
			holder.add_child(ui)
			ui.size = Vector2(vp.size)
			ui.set_character(ch, str(ch.display.theme))
			ui.active = true
			for k in 3:
				await process_frame
		var btn = _find(sh, load("res://ui/table_button.gd"))
		if btn == null:
			print("FAIL no table button")
			quit(1)
			return
		match spec:
			"joincard":
				btn._open_join()
			"asking":
				btn._open_join()
				net.role = "guest"  # tapped Join on a table: asking
				net.status = "Waiting for Morrow's table to let you in…"
			"map", "nomap", "mapfight", "light", "explore":
				btn._tap()
			"lightcard":
				btn._tap()
				for i in 4:
					await process_frame
				var ms = _find(holder, TableMap)
				print("lightcard: the button there: ", ms._light != null)
				if ms._light != null:
					load("res://ui/light_pick.gd").tap(ms, ms.t, net.ch, net, ms._light.get_global_rect(), "")
			"movefight", "jump":
				if spec == "jump":  # Misty Step cast: the squares within 30 ft (core/in_app.gd)
					net.start_jump("Misty Step", 30)
				btn._tap()
				for i in 4:
					await process_frame
				var ms = _find(holder, TableMap)
				ms._on_tap(Vector2i(12, 12), {"id": "a"})  # tap my token
				print("movefight: ", ms._pic.banner, " · ", ms._reach.size(), " squares lit · strip folded: ", ui._folded, " · Dash shown: ", ms._dash.visible)
				if OS.get_environment("DASH") != "":
					ms._dash_now()
					print("movefight: after Dash: ", ms._pic.banner, " · ", ms._reach.size(), " squares lit · Dash shown: ", ms._dash.visible)
			"moveoff":
				# The goblin's turn: tap my token, then a square: "It's not your turn".
				btn._tap()
				for i in 4:
					await process_frame
				var ms = _find(holder, TableMap)
				ms._on_tap(Vector2i(12, 12), {"id": "a"})
				print("moveoff: ", ms._pic.banner)
				ms._on_tap(Vector2i(13, 14), {})
			"mapask":
				# Level 1 slots spent, a level 2 left: the strip's Cast (Sheet.rail_cast) asks.
				btn._tap()
				for i in 4:
					await process_frame
				ch["spellSlots"] = {"standard": [{"level": 1, "max": 2, "used": 2}, {"level": 2, "max": 1, "used": 0}]}
				var at := -1
				for i in ch.spells.size():
					if int(sh.s.spells[i].level) == 1 and sh.s.spells[i].prepared:
						at = i
						break
				print("mapask: spell ", sh.s.spells[at].name if at >= 0 else "none")
				if at >= 0:
					load("res://ui/turn_ui.gd").pick_sheet(self, ch).rail_cast(at)
			"host":
				net.peers = {7: {"state": "waiting", "char": "Tamsin Vale", "name": "Phone", "as_dm": false}}
			"leave":  # the upright map's title card (the UI audit's #13 C)
				btn._tap()
				for i in 4:
					await process_frame
				var ms = _find(holder, TableMap)
				if ms != null:
					ms.table_card()
		for i in 14:
			await process_frame
		print(spec, ": button says ", btn._state if btn._state != "" else "Play together")
		if ui != null and spec != "mapfight":
			var ms = _find(holder, TableMap)
			if ms != null:
				print(spec, ": strip folded while the map is open: ", ui._folded)
		await RenderingServer.frame_post_draw
		vp.get_texture().get_image().save_png(args[1] + "/table-%s.png" % spec)
		net.role = ""
		net.peers = {}
		net.fight = {}
		vp.queue_free()
		await process_frame
	quit()
