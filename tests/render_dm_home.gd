# Renders the DM's way in (ui/dm_home.gd) to OUT: dm-list (the character list with the DM card),
# dm-home (the DM screen), dm-map (the DM's map, with ‹), dm-fight (a fight started with nobody at
# the table), dm-fight-down (every monster down), dm-roster | dm-roster-all | dm-roster-phone | dm-roster-upright (+ Token
# on the map's roster, on All with its stars, a phone on its side and upright), dm-enc-pick | dm-enc-tab | dm-enc-edit |
# dm-enc-place | dm-enc-place-phone | dm-enc-place-top (its bar steps down off a room at the top) | dm-enc-kept | dm-enc-in (encounters: ui/enc_place.gd),
# dm-room-pick | dm-room-pick-phone (Fight!'s room: ui/fight_pick.gd), dm-walk | dm-walk-speed (hosting with Turns on / Moves: Speed: ui/walk_bar.gd; run it on
# its own: it hosts), dm-split | dm-split-round (a fight in each room: ui/fight_chips.gd; each on its own). Needs a window (godot-offscreen.sh):
#   godot --path app -s res://tests/render_dm_home.gd -- OUT CHARACTER_JSON MAP_JPG [SHOT...]
extends SceneTree

const K := preload("res://ui/kit.gd")
const Roster := preload("res://ui/roster.gd")
const DmHome := preload("res://ui/dm_home.gd")

func _initialize() -> void:
	OS.low_processor_usage_mode = false  # draw every frame: renders wait for one
	K.S = 2.0
	_run.call_deferred()

func _run() -> void:
	var a := OS.get_cmdline_user_args()
	var out: String = a[0]
	DirAccess.make_dir_recursive_absolute(out)
	DmHome.PATH = out.path_join("dm.json")
	if OS.get_environment("THEME") != "":
		# THEME=crimson_ledger…: the DM's own theme, as the DM screen's Theme keeps it.
		var f := FileAccess.open(DmHome.PATH, FileAccess.WRITE)
		f.store_string(JSON.stringify({"id": "dm", "kind": "dm", "identity": {"name": "Dungeon Master"}, "maps": [], "display": {"theme": OS.get_environment("THEME")}}))
		f.close()
	load("res://core/monsters.gd").dir = out.path_join("mon")
	var st = load("res://core/storage.gd").new(out.path_join("chars"))
	var ch: Dictionary = Roster.read_character_file(a[1]).character
	ch["maps"] = [{"map": a[2], "at": "2026-12-05 20:30:00", "grid": {"across": 24, "down": 16, "feet": 5},
		"tokens": [{"name": "Goblin", "art": "goblin", "color": "#3a8a3a", "c": 5, "r": 5}, {"name": ch.identity.name, "me": true, "color": "#d94f4f", "c": 3, "r": 3}]}]
	st.save(ch)
	var shots := ["dm-list", "dm-home", "dm-map", "dm-monsters", "dm-fight", "dm-fight-down"]
	if a.size() > 3:
		shots = a.slice(3)
	for shot in shots:
		var vp := SubViewport.new()
		vp.size = Vector2i(int(412 * K.S), int(915 * K.S)) if not (shot in ["dm-map", "dm-roster-phone", "dm-enc-place-phone", "dm-enc-place-top", "dm-room-pick-phone"] or shot.begins_with("dm-fight")) else Vector2i(int(915 * K.S), int(412 * K.S))
		if shot.begins_with("dm-fight") or shot in ["dm-roster", "dm-roster-all", "dm-enc-pick", "dm-enc-place", "dm-enc-kept", "dm-enc-in", "dm-room-pick", "dm-walk", "dm-walk-tap", "dm-walk-speed", "dm-split", "dm-split-round"]:
			vp.size = Vector2i(int(1100 * K.S), int(700 * K.S))  # the laptop
		vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		root.add_child(vp)
		var c: Control
		if shot == "dm-list":
			c = Roster.new().setup(st)
		else:
			c = DmHome.new().setup(st)
			c.phone = shot in ["dm-map", "dm-roster-phone", "dm-roster-upright", "dm-enc-edit", "dm-enc-place-phone", "dm-enc-place-top", "dm-room-pick-phone"]
		c.size = Vector2(vp.size)
		vp.add_child(c)
		await process_frame
		if shot == "dm-map":
			c._open_map()
		if shot == "dm-monsters":
			c._monsters()
		if shot.begins_with("dm-roster"):
			# The map's roster (core/map_prep.gd): bandits, their captain, a thug, wolves, a veteran.
			c._open_map()
			await process_frame
			var rec: Dictionary = c.mv.current()
			rec.erase("roster")
			var list := [["bandit", ""], ["bandit-captain", ""], ["thug", ""], ["wolf", ""], ["veteran", ""], ["cultist", ""]]
			if shot != "dm-roster-all":
				for e in list:
					load("res://core/map_prep.gd").flip(rec, e[0], e[1])
			await c.mv._open_picker()
			if shot == "dm-roster-all":
				for e in list.slice(0, 3):
					load("res://core/map_prep.gd").flip(rec, e[0], e[1])
				call_group("roster_stars", "queue_redraw")
		if shot.begins_with("dm-enc"):
			# Encounters (ui/enc_place.gd): Ambush (3 bandits and a wolf) in a room; The captain's in a box.
			c._open_map()
			await process_frame
			var MapPrep = load("res://core/map_prep.gd")
			var Walls = load("res://core/walls.gd")
			var EncPlace = load("res://ui/enc_place.gd")
			var rec: Dictionary = c.mv.current()
			rec["roster"] = [{"key": "bandit", "ed": ""}, {"key": "bandit-captain", "ed": ""}, {"key": "thug", "ed": ""}, {"key": "wolf", "ed": ""}]
			var room: Dictionary = Walls.new_room(Walls.box_pts(Vector2(9, 0), Vector2(15, 5)) if shot == "dm-enc-place-top" else Walls.box_pts(Vector2(9, 4), Vector2(15, 10)))
			rec["rooms"] = [room]
			var en: Dictionary = MapPrep.new_encounter(rec)
			en.name = "Ambush"
			en.who = [{"key": "bandit", "ed": "", "n": 3}, {"key": "wolf", "ed": "", "n": 1}]
			en.room = str(room.id)
			MapPrep.put_encounter(rec, en)
			var e2: Dictionary = MapPrep.new_encounter(rec)
			e2.name = "The captain"
			e2.who = [{"key": "bandit-captain", "ed": "", "n": 1}, {"key": "thug", "ed": "", "n": 2}]
			if shot == "dm-enc-kept":
				e2.box = [17, 9, 4, 4]
			MapPrep.put_encounter(rec, e2)
			c.mv._canvas.queue_redraw()
			match shot:
				"dm-enc-pick":
					await c.mv._open_picker()
				"dm-enc-tab":
					# + Token's Encounters tab (the user's pick A, 2026-12-13).
					await c.mv._open_picker()
					var tb: Control = c.mv._picker.find_child("Tab_encounters", true, false)
					for down in [true, false]:
						var ev := InputEventMouseButton.new()
						ev.button_index = MOUSE_BUTTON_LEFT
						ev.pressed = down
						tb.gui_input.emit(ev)
				"dm-enc-edit":
					EncPlace.edit(c.mv, str(en.id))
				"dm-enc-place", "dm-enc-place-phone", "dm-enc-place-top":
					EncPlace.start(c.mv, str(en.id))
				"dm-enc-in":
					var rng := RandomNumberGenerator.new()
					rng.seed = 5
					EncPlace.start(c.mv, str(en.id)).bring(rng)
		if shot.begins_with("dm-room") or shot.begins_with("dm-walk") or shot.begins_with("dm-split"):
			# Two rooms: Eri, a goblin and a bandit in the left one, two wolves next door, Jenna outside.
			c._open_map()
			await process_frame
			var Walls = load("res://core/walls.gd")
			var rec: Dictionary = c.mv.current()
			var ra: Dictionary = Walls.new_room(Walls.box_pts(Vector2(2, 2), Vector2(9, 9)))
			var rb: Dictionary = Walls.new_room(Walls.box_pts(Vector2(9, 3), Vector2(16, 10)))
			rec["rooms"] = [ra, rb]
			rec.tokens = [{"name": "Goblin", "art": "goblin", "color": "#3a8a3a", "c": 5, "r": 5, "id": "g"},
				{"name": "Bandit", "art": "bandit", "c": 7, "r": 7, "id": "b"},
				{"name": "Wolf", "art": "wolf", "c": 11, "r": 5, "id": "w1"}, {"name": "Wolf", "art": "wolf", "c": 13, "r": 8, "id": "w2"},
				{"name": "Eri", "owner": "devE", "color": "#5a96e6", "c": 3, "r": 3, "id": "e"},
				{"name": "Jenna", "owner": "devJ", "color": "#5aa3a4", "c": 18, "r": 12, "id": "j"}]
			c.mv._canvas.queue_redraw()
			if shot.begins_with("dm-split"):
				# The party split (ui/fight_chips.gd): a fight in each room, the right one running.
				rec.tokens[5].c = 12
				rec.tokens[5].r = 6
				var net = load("res://core/table_net.gd").get_net(self)
				net.host(c.dm, c._save)
				net.process_mode = Node.PROCESS_MODE_DISABLED
				net.peers = {1: {"tcp": null, "out": [], "device": "devE", "name": "Eri's phone", "char": "Eri", "state": "in"},
					2: {"tcp": null, "out": [], "device": "devJ", "name": "Jenna's phone", "char": "Jenna", "state": "in"}}
				net.share(rec)
				net.fight_op({"op": "start", "ids": ["g", "b", "e"], "area": {"room": str(ra.id)}})
				load("res://core/fight.gd").set_init(net.fight, "e", 14)
				net.fight.round = 2
				net.fight.cur = "b"
				net.fight_op({"op": "start", "ids": ["w1", "w2", "j"], "area": {"room": str(rb.id)}})
				load("res://core/fight.gd").set_init(net.fight, "j", 12)
				net.fight.round = 3
				net.fight.cur = "j"
				net._fight_send()
				c.mv.refresh()
				if shot == "dm-split-round":
					load("res://ui/fight_chips.gd").watch(c.mv)
					net.fight.round = 4
					load("res://ui/fight_chips.gd").watch(c.mv)
				for k in 8:
					await process_frame
					c.mv._close_pop()  # the table's year (not this shot's)
			elif shot.begins_with("dm-walk"):
				var net = load("res://core/table_net.gd").get_net(self)
				net.host(c.dm, c._save)
				net.process_mode = Node.PROCESS_MODE_DISABLED
				net.peers = {1: {"tcp": null, "out": [], "device": "devE", "name": "Eri's phone", "char": "Eri", "state": "in"},
					2: {"tcp": null, "out": [], "device": "devJ", "name": "Jenna's phone", "char": "Jenna", "state": "in"}}
				net.share(rec)
				if shot == "dm-walk":
					net.walk = {"on": true, "cur": "devE"}
				if shot == "dm-walk-speed":
					net.pace = {"on": true, "n": 3, "done": ["devE"]}  # Moves: Speed, no Turns; Eri's done
				c.mv.refresh()
				if shot == "dm-walk-tap":
					# The DM taps Turns: each of the frames after it (the user, 2026-12-13: "a modal flash").
					for k in 10:
						await process_frame
						c.mv._close_pop()
					var tc: Control = c.mv.find_child("TurnsChip", true, false)
					for down in [true, false]:
						var ev := InputEventMouseButton.new()
						ev.button_index = MOUSE_BUTTON_LEFT
						ev.pressed = down
						tc.gui_input.emit(ev)
					for k in 4:
						await RenderingServer.frame_post_draw
						vp.get_texture().get_image().save_png(out.path_join("dm-walk-tap-%d.png" % k))
			else:
				var FightPick = load("res://ui/fight_pick.gd")
				var EncPlace = load("res://ui/enc_place.gd")
				var pl = FightPick.open(c.mv)
				await process_frame
				var mid: Vector2 = EncPlace._to_screen(c.mv, Vector2(5.5, 3.5))
				pl.press(mid)
				pl.release(mid)
				var toks: Array = c.mv._tokens()
				var wp: Vector2 = c.mv._token_pos(2, toks[2], {})
				pl.press(wp)
				pl.release(wp)  # the wolf by the door: added
		var tu: Control = null
		if shot.begins_with("dm-fight"):
			# dm-fight: the DM starts a fight with nobody at the table (the user, 2026-12-07: a bar
			# lay over the top toolbar). dm-fight-down: every monster down: "End the fight?".
			c._open_map()
			root.size = vp.size
			var net = load("res://core/table_net.gd").get_net(self)
			net.role = ""
			if shot.contains("host"):
				# Hosting, with nobody in yet (dm-fight-host-bar, dm-fight-host-list).
				net.host(c.dm, c._save)
				net.share(c.mv.current())
				c.mv._rebuild_bar()
			tu = load("res://ui/turn_ui.gd").new()
			tu.force_mode = "bar" if shot.ends_with("bar") else ("list" if shot.ends_with("list") else "")
			vp.add_child(tu)
			tu.size = Vector2(vp.size)
			tu.set_character({}, DmHome.dm_theme(c.dm))  # as the app does once the DM screen is up
			tu.active = true
			for i in 3:
				await process_frame
			c.mv._start_fight()
			if shot.contains("begin"):
				# Begin: the first monster's turn with nobody to attack (dm-fight-host-begin-bar).
				for i in 3:
					await process_frame
				net.fight_op({"op": "next"})
				if shot.contains("undo"):  # a second Next: the DM's ‹ Undo beside Next (dm-fight-host-begin-undo-bar)
					for i in 3:
						await process_frame
					net.fight_op({"op": "next"})
			if shot == "dm-fight-down":
				for i in 3:
					await process_frame
				for tk in c.mv._tokens():
					if str(tk.get("art", "")) != "":
						tk["hp"] = 0
				net.map_changed.emit()
		for i in 10:
			await process_frame
		await RenderingServer.frame_post_draw
		vp.get_texture().get_image().save_png(out.path_join(shot + ".png"))
		print("saved ", shot)
		if tu != null:
			load("res://core/table_net.gd").get_net(self).fight = {}
			load("res://core/table_net.gd").get_net(self).stop()
		vp.queue_free()
		await process_frame
	quit()
