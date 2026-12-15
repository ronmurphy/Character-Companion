# Renders the DM's way in (ui/dm_home.gd) to OUT: dm-list (the character list with the DM card),
# dm-home (the DM screen), dm-map (the DM's map, with ‹), dm-fight (a fight started with nobody at
# the table), dm-fight-down (every monster down), dm-roster | dm-roster-all | dm-roster-phone | dm-roster-upright (+ Token
# on the map's roster, on All with its stars, a phone on its side and upright), dm-enc-pick | dm-enc-tab | dm-enc-edit |
# dm-enc-place | dm-enc-place-phone | dm-enc-place-top (its bar steps down off a room at the top) | dm-enc-kept | dm-enc-in (encounters: ui/enc_place.gd),
# dm-room-pick | dm-room-pick-phone (Fight!'s room: ui/fight_pick.gd), dm-fogarea (a fog area over the grove; MAP the woods 30 × 20, DRAW=shape), dm-walk | dm-walk-speed | dm-walk-moves | dm-walk-loot | dm-walk-npc | dm-walk-npc-card | dm-walk-notes (hosting with Turns on / Moves: Speed: ui/walk_bar.gd; the rail's Moves card open; run it on
# its own: it hosts), dm-split | dm-split-round (a fight in each room: ui/fight_chips.gd; each on its own),
# dm-flash-fight | dm-flash-fight-atk | dm-flash-walk (the DM's laptop screen with its column, hosting with Eri and Jenna: every frame
# after Jenna's End turn, or after Turns, saved as dm-flash-*-N.png, to find what shows for a frame or two). Needs a window (godot-offscreen.sh):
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
		if shot.begins_with("dm-flash"):
			await _flash(shot, out)
			continue
		var vp := SubViewport.new()
		vp.size = Vector2i(int(412 * K.S), int(915 * K.S)) if not (shot in ["dm-map", "dm-roster-phone", "dm-enc-place-phone", "dm-enc-place-top", "dm-room-pick-phone"] or shot.begins_with("dm-fight")) else Vector2i(int(915 * K.S), int(412 * K.S))
		if shot.begins_with("dm-fight") or shot in ["dm-fogarea", "dm-roster", "dm-roster-all", "dm-enc-pick", "dm-enc-place", "dm-enc-kept", "dm-enc-in", "dm-room-pick", "dm-walk", "dm-walk-tap", "dm-walk-speed", "dm-walk-moves", "dm-walk-loot", "dm-walk-npc", "dm-walk-npc-card", "dm-walk-notes", "dm-split", "dm-split-round"]:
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
		if shot == "dm-fogarea":
			# Fog areas (Gabe's grove; the user's pick A, 2026-12-15): MAP the woods (30 × 20), by
			# daylight, Explore, the grove drawn as a fog area, the Fog tool's bar with FOG AREA and SEE.
			c._open_map()
			await process_frame
			var Walls = load("res://core/walls.gd")
			var rec: Dictionary = c.mv.current()
			rec["grid"] = {"x": 0.0, "y": 0.0, "w": 1.0 / 30, "h": 0.05, "across": 30, "down": 20, "feet": 5}
			rec["light"] = "day"
			rec["fog"] = true
			rec["explore"] = true
			rec["fog_see"] = 15
			rec["fog_areas"] = [Walls.new_fog_area(PackedVector2Array([Vector2(17, 2.2), Vector2(20.5, 0.6), Vector2(25, 0.4), Vector2(28.6, 1.8), Vector2(29.4, 6), Vector2(28.4, 10.6), Vector2(25, 13), Vector2(21, 12.8), Vector2(18, 11.4), Vector2(16.4, 7.5)]))]
			rec["tokens"] = [{"id": "p1", "name": "Gwark", "owner": "x", "color": "#4fb36b", "c": 19, "r": 8}, {"id": "p2", "name": "Kheldar", "owner": "y", "color": "#c84646", "c": 14, "r": 11},
				{"id": "b1", "name": "Bandit", "art": "bandit", "c": 20, "r": 9}, {"id": "b2", "name": "Bandit 2", "art": "bandit", "c": 24, "r": 5}, {"id": "b3", "name": "Bandit 3", "art": "bandit", "c": 26, "r": 8}]
			for at in [Vector2(16.8, 10.2), Vector2(18.2, 9.4), Vector2(19.5, 8.5), Vector2(20.4, 6.2), Vector2(21.0, 3.4), Vector2(20.3, 6.2), Vector2(19.5, 8.5)]:
				Walls.lift(rec, [{"at": at, "eyes": 1.5}], [])
			load("res://ui/dm_rail.gd").set_mode("prep")  # the DM's tools are in Prep
			for k in 30:
				await process_frame
			c.mv._close_pop()
			c.mv._rebuild_bar()
			if c.mv.get_node_or_null("DmStrip") == null:
				load("res://ui/dm_strip.gd").toggle(c.mv)
			c.mv.get_node("DmStrip").pick("fog")
			c.mv.get_node("DmStrip").fog_draw = OS.get_environment("DRAW")  # DRAW=shape: Shape picked on the bar
			c.mv.get_node("DmStrip")._fog_bar_show()
			c.mv._canvas.queue_redraw()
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
				if shot == "dm-walk" or shot == "dm-walk-moves":
					net.walk = {"on": true, "cur": "devE"}
				if shot == "dm-walk-speed":
					net.pace = {"on": true, "n": 3, "done": ["devE"]}  # Moves: Speed, no Turns; Eri's done
				c.mv.refresh()
				if shot == "dm-walk-notes":
					# The DM's notes on the map (ui/map_notes.gd), the Note tool picked.
					var MN = load("res://ui/map_notes.gd")
					MN.set_hidden(false)
					MN.put(c.mv.current(), {"id": "n1", "text": "Put 2 bandits and a witch in here", "x": 3.2, "y": 2.4})
					MN.put(c.mv.current(), {"id": "n2", "text": "Trapdoor under the rug (DC 15)", "x": 15.0, "y": 9.0})
					load("res://ui/dm_rail.gd").set_mode("prep")
					for k in 30:
						await process_frame
					c.mv._close_pop()
					c.mv._rebuild_bar()
					if c.mv.get_node_or_null("DmStrip") == null:
						load("res://ui/dm_strip.gd").toggle(c.mv)
					c.mv.get_node("DmStrip").pick("note")
					c.mv._canvas.queue_redraw()
				if shot == "dm-walk-loot":
					# Prep's rail: Loot, its page open on a table (ui/loot_page.gd).
					var MP2 = load("res://core/map_prep.gd")
					var lt = MP2.new_loot(c.mv.current())
					lt.name = "Bandit stash"
					lt.rows = MP2.parse_rows("2d6 gp, Potion of Healing, Shortsword, 1d4 Arrows")
					lt.rows[1].chance = 50
					lt.rows[2].chance = 25
					MP2.put_loot(c.mv.current(), lt)
					var lt2 = MP2.new_loot(c.mv.current())
					lt2.name = "Captain's chest"
					MP2.put_loot(c.mv.current(), lt2)
					load("res://ui/dm_rail.gd").set_mode("prep")
					for k in 30:
						await process_frame
					c.mv._close_pop()
					c.mv._rebuild_bar()
					load("res://ui/loot_page.gd").toggle(c.mv)
					c.mv._rebuild_bar()
				if shot.begins_with("dm-walk-npc"):
					# Prep's rail: NPCs, its page open on Mara (ui/npc_page.gd), Mara on the map as
					# "The innkeeper"; -card: her token's card instead (ui/dm_card.gd npc_box).
					var MP3 = load("res://core/map_prep.gd")
					var rec3: Dictionary = c.mv.current()
					var mara: Dictionary = MP3.new_npc(rec3, "2014")
					mara.merge({"name": "Mara", "who": "Innkeeper, the Rusty Flagon", "mood": "friendly", "shown": "The innkeeper",
						"notes": "Knows where the bandits hide. Tells for 10 gp, or a DC 13 Persuasion."}, true)
					MP3.put_npc(rec3, mara)
					var aldric: Dictionary = MP3.new_npc(rec3, "2014")
					aldric.merge({"name": "Lord Aldric", "who": "Owns the mill; owes the bandits", "key": "noble"}, true)
					MP3.put_npc(rec3, aldric)
					var wren: Dictionary = MP3.new_npc(rec3, "2014")
					wren.merge({"name": "Wren", "who": "Bandit lookout, in the stables", "key": "spy", "mood": "hostile"}, true)
					MP3.put_npc(rec3, wren)
					load("res://ui/dm_rail.gd").set_mode("prep")
					for k in 30:
						await process_frame
					c.mv._close_pop()
					c.mv._rebuild_bar()
					var NP = load("res://ui/npc_page.gd")
					NP.toggle(c.mv, str(mara.id))
					NP.put_on_map(c.mv, MP3.npc(rec3, str(mara.id)))
					if shot == "dm-walk-npc-card":
						NP.toggle(c.mv)
						c.mv._sel = MP3.npc_token(rec3, str(mara.id))
						c.mv._show_token_bar()
					else:
						NP.fill(c.mv)
					c.mv._rebuild_bar()
				if shot == "dm-walk-moves":
					# The rail's Moves, open: Turns and Free | Speed beside it.
					for k in 30:
						await process_frame
					c.mv._close_pop()  # the edition's question (a 2014 goblin)
					c.mv._moves_pop()
				if shot == "dm-walk-tap":
					# The DM taps Turns: each of the frames after it (the user, 2026-12-13: "a modal flash").
					for k in 10:
						await process_frame
						c.mv._close_pop()
					var tc: Control = c.mv.find_child("TurnsChip", true, false)
					if tc == null and c.mv.find_child("MovesChip", true, false) != null:
						c.mv._moves_pop()  # the DM's rail: Turns is in Moves' card
						await process_frame
						tc = c.mv.find_child("TurnsChip", true, false)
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

# The DM's laptop screen, hosting with Eri and Jenna in; every frame after a change saved, to see what
# shows for a frame or two and then goes (the user, 2026-12-13: "something flash quick on the DM
# screen" when Jenna ended her turn, and "a modal flash" when the DM tapped Turns).
# dm-flash-fight: Jenna's turn, then her End turn reaches the host (the goblin is next, nobody to attack yet);
# dm-flash-fight-turns: the same with Turns on (Bo, outside the fight, has the move); dm-flash-walk: no fight, the DM
# turns Turns on; dm-flash-walk-next: Turns on, then the DM gives Jenna the move.
func _flash(shot: String, out: String) -> void:
	var DmDock := load("res://ui/dm_dock.gd")
	var Fight := load("res://core/fight.gd")
	DmDock.PREFS = out.path_join("app.cfg")  # never the app's own
	DmDock._memo = {}
	load("res://ui/map_menu.gd").hint_file = out.path_join("menu-hint.cfg")  # the hint was seen long ago
	var hf := FileAccess.open(out.path_join("menu-hint.cfg"), FileAccess.WRITE)
	hf.store_string("[map]\n\nmenu_seen=true\n")
	hf.close()
	var st = load("res://core/storage.gd").new(out.path_join("chars"))
	var vp := SubViewport.new()
	vp.size = Vector2i(int(1200 * K.S), int(800 * K.S))  # a laptop tall enough for the DM's column
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var c: Control = DmHome.new().setup(st)
	c.size = Vector2(vp.size)
	vp.add_child(c)
	var tu: Control = load("res://ui/turn_ui.gd").new()  # over every screen, as main.gd has it
	vp.add_child(tu)
	tu.set_character({}, DmHome.dm_theme(c.dm))
	tu.active = true
	await process_frame
	var net = load("res://core/table_net.gd").get_net(self)
	c._host()  # Host a table, as the DM's button does: the map opens on it
	await process_frame
	var Walls = load("res://core/walls.gd")
	var rec: Dictionary = c.mv.current()
	var ra: Dictionary = Walls.new_room(Walls.box_pts(Vector2(2, 2), Vector2(9, 9)))
	var rb: Dictionary = Walls.new_room(Walls.box_pts(Vector2(9, 3), Vector2(16, 10)))
	rec["rooms"] = [ra, rb]
	rec.tokens = [{"name": "Goblin", "art": "goblin", "color": "#3a8a3a", "c": 5, "r": 5, "id": "g", "hp": 7},
		{"name": "Bandit", "art": "bandit", "c": 7, "r": 7, "id": "b", "hp": 11},
		{"name": "Eri", "owner": "devE", "color": "#5a96e6", "c": 3, "r": 3, "id": "e"},
		{"name": "Jenna", "owner": "devJ", "color": "#5aa3a4", "c": 6, "r": 4, "id": "j"}]
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.peers = {1: {"tcp": null, "out": [], "device": "devE", "name": "Eri's phone", "char": "Eri", "state": "in"},
		2: {"tcp": null, "out": [], "device": "devJ", "name": "Jenna's phone", "char": "Jenna", "state": "in"}}
	if shot.contains("turns"):
		net.peers[3] = {"tcp": null, "out": [], "device": "devB", "name": "Bo's phone", "char": "Bo", "state": "in"}  # no token: out of the fight
	net.share(rec)
	c.mv.refresh()
	for k in 6:
		await process_frame
	if shot.contains("turns") or shot == "dm-flash-walk-next":
		net.walk_op("on")  # the DM turned Turns on earlier
		for k in 10:
			await process_frame
	if not shot.begins_with("dm-flash-walk"):
		c.mv._start_fight()
		for k in 4:
			await process_frame
		for p in [["j", 18], ["g", 15], ["e", 12], ["b", 9]]:
			Fight.set_init(net.fight, p[0], p[1])
		net._fight_send()
		await process_frame
		net.fight_op({"op": "next"})  # Begin: Jenna first
	# Let it settle (the card, the turn order, the bars), then a quiet picture of how it stands.
	for k in 40:
		await process_frame
	await RenderingServer.frame_post_draw
	vp.get_texture().get_image().save_png(out.path_join(shot + "-before.png"))
	if shot == "dm-flash-fight-atk":
		# Jenna's attack on the goblin comes to the DM's screen (a hit card).
		net._attack_ui({"id": "a1", "dev": "devJ", "attack": "Longsword", "to": "Goblin", "to_id": "g", "roll": 17, "dmg": 6, "type": "slashing", "who": "Jenna"})
		for k in 30:
			await process_frame
		await RenderingServer.frame_post_draw
		vp.get_texture().get_image().save_png(out.path_join(shot + "-hit.png"))
	print("BEFORE ", _flash_look(c, tu))
	# As it comes in the app: in the table's own _process (the last node of the tree), after every
	# screen has had its frame's _process, and before the frame is drawn.
	var late := Late.new()
	root.add_child(late)
	if shot == "dm-flash-walk":
		late.fn = func(): net.walk_op("on")  # the DM taps Turns
	elif shot == "dm-flash-walk-next":
		late.fn = func(): net.walk_op("give", "devJ")  # the DM gives Jenna the move
	else:
		late.fn = func(): net._fight_apply("devJ", {"op": "next"})  # Jenna's End turn reaches the host
	for k in 14:
		await RenderingServer.frame_post_draw
		vp.get_texture().get_image().save_png(out.path_join("%s-%02d.png" % [shot, k]))
		print("FRAME %02d " % k, _flash_look(c, tu))
	net.fight = {}
	net.walk = {}
	late.queue_free()
	vp.queue_free()
	await process_frame

# Where the parts of the DM's screen are this frame (global rects), to read beside the pictures.
func _flash_look(c: Control, tu: Control) -> String:
	var parts := {"tracker": tu._tracker, "strip": tu._strip, "tu_pop": tu._pop, "card": c.mv._card_node,
		"mv_pop": c.mv._pop_node, "bar": c.mv._bar}
	for w in c.mv.get_children():  # every walk bar there is, the ones going too
		if w.has_meta("cc_walk"):
			parts["walk%s%s" % [w.get_index(), "(going)" if w.is_queued_for_deletion() else ""]] = w.get_child(0) if w.get_child_count() else null
	var s := []
	for k in parts:
		var n = parts[k]
		if n != null and is_instance_valid(n) and n is Control and n.is_inside_tree():
			var r: Rect2 = n.get_global_rect()
			s.append("%s=%s%s%s" % [k, "" if n.is_visible_in_tree() else "(hidden)", "" if n.modulate.a >= 1.0 else "(a=%.1f)" % n.modulate.a, [int(r.position.x), int(r.position.y), int(r.size.x), int(r.size.y)]])
	s.append("sel=%d mv_kids=%d tu_kids=%d" % [c.mv._sel, c.mv.get_child_count(), tu.get_child_count()])
	return " ".join(s)

# Runs `fn` once, from its own _process: it is the last node of the tree, as the table is.
class Late extends Node:
	var fn := Callable()
	func _process(_d: float) -> void:
		if fn.is_valid():
			var f := fn
			fn = Callable()
			f.call()
