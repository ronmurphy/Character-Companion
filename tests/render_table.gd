# Renders the table view (tablets in landscape, wide windows) for a D&D Beyond character,
# landscape tablet size (1465 x 915 units, as a 1920 x 1200 tablet shows the app), 1.5x.
# Needs a window: godot --path app -s res://tests/render_table.gd -- <D&D Beyond JSON> <out dir> <spec>...
# spec: float | left | right | folded | slid (folded on the left with Spells slid out) | wide (docked left, 560 wide) | list (the character list, wide) | coins (docked right, Gear in the panel, Coins open)
# phone | phonerail | phoneslid: a phone on its side (915 × 412), the rail tucked away / out / with Spells.
# tablehost | tablejoin: floating, with the map, the Play together panel (made-up people).
# tablespeed: hosting as a player, the DM's Speed on outside a fight: 20 ft left, the bar with Reset and Done.
# tablelost: a player's view when the host went quiet (ui/table_banner.gd).
# tablefightback | phonefightback: hosting again after the app closed mid-fight: the question (ui/table_banner.gd).
# tableaway: hosting with the panel shut; a missing player's token in the "Not here" strip.
# railstatus: folded, with a few statuses (icons under the portrait).
# railhigher: Fireball's level used up ("0 · n higher", the higher-slot choice). railchip: a status chip tapped.
# railroll | railcast: folded, the rail's first attack / first spell tapped (its message over the map).
# mappick: + Token's monster pictures, and monster tokens on the map.
# mapcard24 | mapcard24look: a 2024 table, the DM taps an adult red dragon: its card / its stat block.
# fightcharge: a 2024 boar walks 20 ft straight at Sela and Gores her: its charge added by itself.
# fightleg: a 2024 adult red dragon in a fight, in its lair: its card counts what it used.
# fightonslaught: the 2024 Tarrasque's Onslaught used on Sela's turn: its Claw and Tail rows lit.
# mappick24 | mapswap: a 2024 table: + Token's year switch on All / the swap card for 2014 monsters.
# fightdown | fightdownlist | fightdowndm | fightstable (the third success rolled): down at 0 HP: my turn's death save (bar; list after a roll), the DM's view.
# fightbar | fightlist | fightturn | fightask | fightdm | fightphone | fightlistturn: a fight (ui/turn_ui.gd), made up:
#   the tracker as a bar or a list, my turn (the strip, the glow), the call for initiative, the
#   DM's card for a goblin (conditions), a phone on its side on my turn.
# fightadv | fightadvpick: the goblin's card with Sela prone 4 squares off (the rules' way, or the DM's pick).
# fightjump: my turn, Misty Step cast: the squares within 30 ft violet.
# fightrisk | fightriskdm: risk stripes and monsters' names: my turn by a goblin and four bandits (one's reaction used); the DM's map on the goblin's turn.
#   fightriskfar: fightrisk zoomed far out (the names' first letters).
# fightmenu | fightmenucopy | fightmenusquare: the map's menu (ui/map_menu.gd): the goblin right-clicked;
#   after Copy ×3 (the note with Undo); an empty square's, with a ruler from the goblin and Eri's Point here.
# mapfloat | mapdock | maprail: with the map in the MAP env (a JPEG) and a few tokens; floating, or docked with the Map tab.
# (While the screen is locked, run it through ~/.config/plasmallm/tools/godot-offscreen.sh.)
extends SceneTree
const K := preload("res://ui/kit.gd")
const ImportDDB := preload("res://core/import_ddb.gd")
const Table := preload("res://ui/table.gd")
const Roster := preload("res://ui/roster.gd")
const Storage := preload("res://core/storage.gd")
const Play := preload("res://core/play.gd")

func _initialize() -> void:
	OS.low_processor_usage_mode = false  # draw every frame: renders wait for one
	K.S = 1.5
	_run.call_deferred()

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	# The map menu's hint: a file of the render's own, never the app's (seen: no hint over the pictures).
	var mm = load("res://ui/map_menu.gd")
	mm.hint_file = args[1].path_join("menu-hint.cfg")
	var hcf := ConfigFile.new()
	hcf.set_value("map", "menu_seen", true)
	hcf.save(mm.hint_file)
	var raw = JSON.parse_string(FileAccess.get_file_as_string(args[0]))
	for spec in args.slice(2):
		var ch: Dictionary = JSON.parse_string(JSON.stringify(ImportDDB.convert(raw)))
		ch["display"] = {"theme": "obsidian"}
		var vp := SubViewport.new()
		vp.size = Vector2i(int(1465 * K.S), int(915 * K.S))
		if spec.begins_with("phone"):
			vp.size = Vector2i(int(915 * K.S), int(412 * K.S))  # a phone on its side
		vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		root.add_child(vp)
		if spec == "list":
			# Its own folder next to the pictures, never the app's real characters.
			var st = Storage.new(args[1].path_join("list-chars"))
			st.save(ch)
			var ch2: Dictionary = ch.duplicate(true)
			ch2.id = "ddb-2"
			ch2.identity.name = "Snag"
			st.save(ch2)
			var ch3: Dictionary = ch.duplicate(true)
			ch3.id = "ddb-3"
			ch3.identity.name = "Tamsin Vale"
			st.save(ch3)
			var ro = Roster.new().setup(st)
			vp.add_child(ro)
			ro.size = Vector2(vp.size)
			for i in 12:
				await process_frame
			await RenderingServer.frame_post_draw
			vp.get_texture().get_image().save_png(args[1] + "/table-list.png")
			for id in [str(ch.id), "ddb-2", "ddb-3"]:
				st.remove(id)
			vp.queue_free()
			await process_frame
			continue
		if spec.begins_with("fightphone"):
			vp.size = Vector2i(int(915 * K.S), int(412 * K.S))
		if spec.begins_with("map") or spec.begins_with("rail") or spec.begins_with("table") or spec.begins_with("phone") or spec.begins_with("fight"):
			ch["maps"] = [{"map": OS.get_environment("MAP"), "photo": "", "at": "2026-12-05 20:30:00",
				"grid": {"x": 0.0, "y": 0.0, "w": 1.0 / 30, "h": 0.05, "across": 30, "down": 20},
				"tokens": [{"name": "Snag", "me": true, "c": 20, "r": 3}, {"name": "Pink", "color": "#e07bb5", "c": 23, "r": 1},
					{"name": "Grey", "color": "#e0e0e0", "c": 26, "r": 3}, {"name": "Blue", "color": "#4f8fd9", "c": 23, "r": 5}]},
				{"map": OS.get_environment("MAP"), "photo": "", "at": "2026-11-28 22:10:00", "grid": {"w": 0.05, "h": 0.05, "across": 20, "down": 20}}]
		if spec in ["railstatus", "railchip"]:
			Play.set_inspiration(ch, true)
			Play.concentrate(ch, "Hex")
			Play.set_condition(ch, "Poisoned", true)
			Play.set_condition(ch, "Prone", true)
			Play.set_exhaustion(ch, 2)
			Play.set_next_roll(ch, "adv")
		var tb = Table.new().setup(ch)
		tb.phone = spec.begins_with("phone") or spec.begins_with("fightphone")
		vp.add_child(tb)
		tb.size = Vector2(vp.size)
		for i in 3:
			await process_frame
		if tb.phone:
			# phone: the rail tucked away; phonerail: out; phoneslid: out, with Spells slid out.
			tb.rail_open = spec != "phone"
			tb.slid = spec == "phoneslid"
			if tb.slid:
				tb.panel_sheet.tab = "Spells"
				tb.panel_sheet.rebuild()
			tb._layout()
			for i in 12:
				await process_frame
			if spec in ["phonecard", "phonecardlook"]:
				# The DM on a phone taps the dragon: its card down the right; a roll at Snag.
				var mv = tb.map_view
				mv._place_token("young-red-dragon")
				var toks: Array = mv._tokens()
				toks[-1].c = 16
				toks[-1].r = 3
				mv.refresh()
				mv._sel = toks.size() - 1
				var st: Dictionary = mv.DmCard._state(mv, toks[-1])
				var gw: int = toks.find(toks.filter(func(x): return str(x.get("name", "")) == "Snag")[0]) if toks.any(func(x): return str(x.get("name", "")) == "Snag") else -1
				mv.aim(toks.size() - 1, gw)
				st = mv.DmCard._state(mv, toks[-1])
				st["look"] = spec == "phonecardlook"
				seed(3)
				st.lines = mv.DmCard._roll(mv.Monsters.stats("young-red-dragon"), mv.Monsters.stats("young-red-dragon").actions[1], mv, st)
				mv._show_token_bar()
				for i in 6:
					await process_frame
			if spec == "phone":
				var mv = tb.map_view
				var me_at: Vector2 = mv._square_center(Vector2i(int(mv._tokens()[mv._my_token()].c), int(mv._tokens()[mv._my_token()].r)))
				print("PHONE START: my token ", "IN THE MIDDLE" if me_at.distance_to(mv._view_area().get_center()) < 4 else "ELSEWHERE (FAIL) %s vs %s" % [me_at, mv._view_area().get_center()])
				# A real tap on the corner portrait brings the rail out (the user's phone, 2026-12-06).
				var at: Vector2 = tb._phone_pic.get_global_rect().get_center()
				for down in [true, false]:
					var ev := InputEventMouseButton.new()
					ev.button_index = MOUSE_BUTTON_LEFT
					ev.pressed = down
					ev.position = at
					ev.global_position = at
					vp.push_input(ev)
					await process_frame
				print("PHONE TAP: rail ", "OPENS" if tb.rail_open else "STAYS SHUT (FAIL)")
				tb.set_rail(false)
				for i in 4:
					await process_frame
			if spec == "phonefightback":
				_fight_back(vp, ch)
				for i in 6:
					await process_frame
			await RenderingServer.frame_post_draw
			if spec.begins_with("fight"):
				await _fight(spec, tb, vp, ch)
				for k in 12:
					await process_frame
				await RenderingServer.frame_post_draw
			vp.get_texture().get_image().save_png(args[1] + "/table-%s.png" % spec)
			vp.queue_free()
			await process_frame
			continue
		tb.float_rect = Rect2(1465 - 400 - 32, 24, 400, 760)
		tb.mode = "float" if spec in ["float", "mapfloat", "mappick", "mapplain", "mapplainhp", "mapplainpick", "mapsizes", "mapcard", "mapcardphone", "mapcardchecks", "mapcard24", "mapcard24look", "mappick24", "mapswap", "maptarget", "mapdown", "maptargets", "maparrows", "maparrowsall", "maphistory", "maprolls", "fightbar", "fightlist", "fightturn", "fightask", "fightdm", "fightlistturn", "fightmonster", "fightmonsterwalls", "fightleg", "fightonslaught", "fightcharge", "fightopp", "fightrisk", "fightriskdm", "fightriskfar", "fightadv", "fightadvpick", "fightmenu", "fightmenucopy", "fightmenusquare", "fightdmhit", "fightdmray", "fightdmwait", "fightdmgrapple", "fightarea", "fightcone", "fightline", "fightcube", "fightfx", "fightfxcone", "fightfxline", "fightfxcube", "fightfxcold", "fightpick", "fightlistpick", "fightlistatk", "fightbaratk", "fightdown", "fightdownlist", "fightdowndm", "fightstable", "tablehost", "tabledm", "tablejoin", "tableaway", "tablelost", "tablespeed"] else ("right" if spec in ["right", "coins"] else "left")
		tb.panel_w = 560.0 if spec == "wide" else 400.0
		tb.folded = spec in ["folded", "slid", "maprail", "railroll", "railcast", "railstatus", "railhigher", "railchip"]
		tb.slid = false
		tb._layout()
		if spec == "mapdock":
			# Docked, the area is always the map (the UI audit's #21, pick C, 2026-12-20).
			await process_frame
			tb.map_view.refresh()
		if spec in ["tablehost", "tabledm", "tablejoin", "tableaway", "tablelost", "tablespeed", "tablefightback"]:
			# Play together: the panel, with made-up people (no network: the table node is paused).
			await process_frame
			var net = load("res://core/table_net.gd").get_net(self)
			net.process_mode = Node.PROCESS_MODE_DISABLED
			if spec not in ["tablejoin", "tablelost", "tablefightback"]:
				net.role = "host"
				net.table_name = "Tamsin's table"
				net.ch = ch
				net.peers = {1: {"tcp": StreamPeerTCP.new(), "buf": PackedByteArray(), "out": [], "device": "x", "name": "Tablet", "char": "Snag Bentnose", "state": "waiting"},
					2: {"tcp": StreamPeerTCP.new(), "buf": PackedByteArray(), "out": [], "device": "y", "name": "Phone", "char": "Sela", "state": "in"}}
				# Blue's player (y) is in; Grey's isn't here, so the host sees Grey faded.
				if spec == "tabledm" or spec == "tablespeed":
					net.dm = "y"  # Sela is the DM: the host's bar has no + Token
					net.peers[1]["device"] = "x"
				if spec == "tablehost":
					net._save_last_dm("y")  # Sela was DM last time: her button underlined
				if spec == "tableaway":
					net.peers.erase(1)  # nobody waiting, so the panel stays shut
					# Frames and a portrait on tokens: Pink a monster in a shield, Blue (y, in) a
					# player in a d20 with a made-up portrait.
					var img := Image.create(96, 128, false, Image.FORMAT_RGB8)
					for yy in 128:
						for xx in 96:
							img.set_pixel(xx, yy, Color(0.2 + xx / 200.0, 0.3, 0.5 + yy / 300.0))
					net.pics = {"y": Marshalls.raw_to_base64(img.save_jpg_to_buffer())}
					net.peers[2]["frame"] = "hex"
				var toks: Array = tb.map_view._tokens()
				toks[3]["owner"] = "y"
				toks[2]["owner"] = "gone"
				for i in 4:
					toks[i].c = 10 + i * 2  # out from under the sheet
					toks[i].r = 10
				if spec == "tableaway":
					toks[1]["frame"] = "shield"
				tb.map_view.refresh()
			else:
				net.role = ""
				net.peers = {}
				net.found = {"a": {"name": "Tamsin's table", "device": "Computer", "players": 2, "ip": "192.168.1.20", "port": 47232, "at": 0}}
			if spec == "tablefightback":
				# The host's app closed mid-fight; hosting that map again asks (core/table_net.gd fight_resume).
				_fight_back(vp, ch)
			elif spec == "tablelost":
				# A player's view when the host went quiet: the banner over everything.
				net.role = "guest"
				net.peers = {}
				net.table_name = "Snag's table"
				net.say("lost", "Lost Snag's table. Trying to get back in…")
				var bn = load("res://ui/table_banner.gd").new()
				vp.add_child(bn)
				bn.size = Vector2(vp.size)
			elif spec == "tablespeed":
				# The DM's Speed outside a fight (core/table_net.gd pace): Snag walked 10 ft of 30.
				net.peers[1].state = "in"
				net.pace = {"on": true, "n": 5, "done": ["x"]}
				var mi: int = tb.map_view._my_token()
				var mt: Dictionary = tb.map_view._tokens()[mi]
				net.my_free_move()
				tb.map_view._drop(mt, Vector2i(int(mt.c), int(mt.r) - 2))
				tb.map_view._rebuild_bar()
			elif spec not in ["tableaway", "tablefightback"]:
				tb.map_view._table_menu()
			tb.map_view._net_changed()  # the bar's chip as it would be
			if spec == "tablejoin" and net._udp != null:
				net._udp.close()
				net._udp = null
		if spec in ["mapcard", "mapcardphone", "mapcardchecks", "mapcard24", "mapcard24look"]:
			# The DM taps the ettin: its card; Roll on the battleaxe with Snag as the target.
			# mapcard24 / mapcard24look: a 2024 table (SRD 5.2), an adult red dragon's Rend rolled /
			# its stat block open (legendary actions with their count).
			await process_frame
			var mv = tb.map_view
			var who := "ettin"
			if spec.begins_with("mapcard24"):
				load("res://core/edition.gd").lock = "2024"
				who = "adult-red-dragon"
			mv._place_token(who)
			var toks: Array = mv._tokens()
			toks[-1].c = 8
			toks[-1].r = 4
			toks[-1]["hp"] = 61 if who == "ettin" else 190
			mv._sel = toks.size() - 1
			var st: Dictionary = mv.DmCard._state(mv, toks[-1])
			var gw: int = toks.find(toks.filter(func(x): return str(x.get("name", "")) == "Snag")[0]) if toks.any(func(x): return str(x.get("name", "")) == "Snag") else -1
			mv.aim(toks.size() - 1, gw)
			st = mv.DmCard._state(mv, toks[-1])
			seed(7)
			var mst: Dictionary = mv.Monsters.of(toks[-1])
			st.lines = mv.DmCard._roll(mst, mst.actions[1], mv, st)
			mv.refresh()
			mv._sel = toks.size() - 1
			if spec == "mapcardchecks":
				# Save or check › open (2026-12-11), its DEX save rolled.
				st["checks"] = true
				seed(4)
				mv.DmCard._check_roll(mv, toks[-1], st, "DEX save", mv.Monsters.save_bonus(mv.Monsters.stats("ettin"), "dex"))
			if spec == "mapcardphone":
				tb.size = Vector2(900, 700)  # a phone-sized map: one column
				mv.size = Vector2(900, 700)
				mv.avoid = Rect2()
			mv._show_token_bar()
			if spec == "mapcard24look":
				mv.DmCard._block(mv, mst)
		if spec == "mapdown":
			# A goblin at 0 HP: darkened with a skull; its card has Down / Stays up at 1.
			await process_frame
			var mv = tb.map_view
			mv._place_token("goblin")
			mv._place_token("goblin")
			var toks: Array = mv._tokens()
			mv.DmCard.set_hp(mv, toks[-2], 0)
			mv._sel = toks.size() - 2
			mv.refresh()
			mv._sel = toks.size() - 2
			mv._show_token_bar()
		if spec in ["mapplain", "mapplainhp", "mapplainpick"]:
			# A plain token (no stat block) named Owl: its card asks for a stat block or its HP (the
			# user, 2026-12-08); mapplainhp: HP typed; mapplainpick: the stat block list, "owl" searched.
			await process_frame
			var mv = tb.map_view
			mv._place_token("plain")
			var toks: Array = mv._tokens()
			toks[-1].name = "Owl"
			toks[-1].c = 6
			toks[-1].r = 4
			if spec == "mapplainhp":
				toks[-1]["hp_max"] = 5
				toks[-1]["hp"] = 3
				toks[-1]["hp_set"] = true
			mv._sel = toks.size() - 1
			mv.refresh()
			mv._sel = toks.size() - 1
			mv._show_token_bar()
			if spec == "mapplainpick":
				await mv._open_picker(str(toks[-1].id), mv.search_word("Owl"))
		if spec == "maptarget":
			# The hill giant's Target list: three players at different distances (reach 10 ft.).
			await process_frame
			var mv = tb.map_view
			var toks: Array = mv._tokens()
			for p in [["Brin", "#c86ec8", 9, 5], ["Sela", "#6a8ce6", 14, 7], ["Mossy", "#dcaa46", 4, 12]]:
				toks.append({"name": p[0], "color": p[1], "c": p[2], "r": p[3], "id": p[0]})
			mv._place_token("hill-giant")
			toks[-1].c = 6
			toks[-1].r = 5
			mv._sel = toks.size() - 1
			mv.refresh()
			mv._sel = toks.size() - 1
			mv._show_token_bar()  # who it's attacking: its name chips (the UI audit #1, 2026-12-20)
		if spec in ["maptargets", "maparrows", "maparrowsall", "maphistory", "maprolls"]:
			# Who's attacking whom: three goblins on Snag, Sela (mine) on Goblin 2, Pink on Goblin 1;
			# Sela tapped, so her arrow shows.
			await process_frame
			var mv = tb.map_view
			var toks: Array = mv._tokens()
			var find := func(n: String) -> int:
				for i in toks.size():
					if str(toks[i].get("name", "")) == n:
						return i
				return -1
			var gw: int = find.call("Snag")
			toks[gw].c = 10
			toks[gw].r = 6
			for k in 3:
				mv._place_token("goblin")
				toks[-1].c = [9, 12, 10][k]
				toks[-1].r = [4, 5, 9][k]
				mv.aim(toks.size() - 1, gw)
			var me: int = mv._my_token()
			toks[me].c = 15
			toks[me].r = 8
			mv.aim(me, toks.size() - 2)
			var pk: int = find.call("Pink")
			if pk >= 0:
				toks[pk].c = 6
				toks[pk].r = 5
				mv.aim(pk, toks.size() - 3)
			if spec != "maptargets":
				# At a table (paused: no network): Sela's "My target", or the DM's "All targets".
				var net = load("res://core/table_net.gd").get_net(self)
				net.process_mode = Node.PROCESS_MODE_DISABLED
				net.role = "host"
				net.ch = ch
				net.shared_file = mv.MP.map_file(mv.current())
				for tk in toks:
					if str(tk.get("id", "")) == "":
						tk["id"] = net.new_id()
				net.aim_show = "all" if spec == "maparrowsall" else str(toks[me].id)
			mv.refresh()
			mv._sel = me if spec == "maptargets" else -1
			mv._show_token_bar()
			mv._canvas.queue_redraw()
			if spec == "maphistory":
				# The combat history, as the DM sees it: hits sent and taken, a reaction, one undone.
				var net = load("res://core/table_net.gd").get_net(self)
				net.aim_show = ""
				net.combat_log = [
					{"id": "a", "k": "hit", "from": "Goblin 1", "art": "goblin", "to": "Snag", "to_dev": "y", "dmg": 5, "taken": 5, "type": "slashing", "hp": 30, "hp_max": 35},
					{"id": "b", "k": "hit", "from": "Goblin 2", "art": "goblin", "to": "Sela", "to_dev": "z", "dmg": 4, "taken": 4, "type": "piercing", "hp": 14, "hp_max": 31},
					{"id": "b:r", "k": "react", "who": "Sela", "name": "Hellish Rebuke", "result": "Goblin 2 failed the save: 11 fire"},
					{"id": "c", "k": "hit", "from": "Hellish Rebuke (Sela)", "to": "Goblin 2", "art": "goblin", "taken": 11, "hp": 0, "hp_max": 7, "monster": true},
					{"id": "d", "k": "down", "who": "Goblin 2", "art": "goblin"},
					{"id": "e", "k": "hit", "from": "Goblin 3", "art": "goblin", "to": "Snag", "to_dev": "y", "dmg": 6, "taken": 3, "note": "resistant to slashing", "type": "slashing", "hp": 27, "hp_max": 35, "undone": true},
					{"id": "f", "k": "hit", "from": "Goblin 1", "art": "goblin", "to": "Snag", "to_dev": "y", "dmg": 7, "type": "slashing"},
					# The DM's damage card's own lines (ui/hit_card.gd _dm_log): a miss, a save, a hit undone (its down line hidden).
					{"id": "g", "k": "hit", "from": "Fire Bolt (Sela)", "to": "Orc", "art": "orc", "type": "fire", "monster": true, "taken": 0, "miss": true, "how": "9 vs AC 13", "hp": 15, "hp_max": 15},
					{"id": "h", "k": "hit", "from": "Sacred Flame (Snag)", "to": "Orc", "art": "orc", "type": "radiant", "monster": true, "taken": 0, "saved": true, "hp": 15, "hp_max": 15},
					{"id": "i", "k": "hit", "from": "Magic Missile (Sela)", "to": "Goblin 1", "art": "goblin", "type": "force", "monster": true, "taken": 10, "hp": 0, "hp_max": 7, "down": true, "undone": true},
					{"id": "i:down", "k": "down", "who": "Goblin 1", "art": "goblin", "undone": true},
					# Heals (2026-12-08): to a player, one told out loud (away), a creature on the map, one undone.
					{"id": "j", "k": "heal", "who": "Tamsin Vale", "to": "Snag", "what": "Healing Light", "n": 7, "got": 7, "hp": 34, "hp_max": 35, "to_dev": "y"},
					{"id": "k", "k": "heal", "who": "Tamsin Vale", "to": "Sela", "what": "Cure Wounds", "n": 9, "to_dev": "z", "told": true},
					{"id": "l", "k": "heal", "who": "Tamsin Vale", "to": "Owl", "what": "Potion of Healing", "n": 6, "got": 1, "hp": 1, "hp_max": 1, "tok": "ow"},
					{"id": "m", "k": "heal", "who": "Tamsin Vale", "to": "Tamsin Vale", "what": "Second Wind", "n": 8, "got": 8, "hp": 31, "hp_max": 31, "to_dev": "x", "undone": true}]
				load("res://ui/combat_log.gd").toggle(mv)
				mv._rebuild_bar()
			if spec == "maprolls":
				# The roll log (the user's pick A + C, 2026-12-11): each line's dice under it, the DM's view.
				var net = load("res://core/table_net.gd").get_net(self)
				var CL = load("res://ui/combat_log.gd")
				net.aim_show = ""
				CL.set_rolls_on(true)
				net.combat_log = [
					{"id": "r0", "k": "fight", "text": "The fight begins: roll for initiative!"},
					{"id": "r1", "k": "fight", "text": "The monsters' initiative", "dm_only": true, "rolls": [CL.roll("Goblin 1", "d20 (13) + 2 = 15", "", false, true), CL.roll("Goblin 2", "d20 (6) + 2 = 8", "", false, true)]},
					{"id": "r2", "k": "fight", "text": "Sela: initiative 19.", "rolls": [CL.roll("initiative", "d20 (16) + 3 = 19")]},
					{"id": "r3", "k": "hit", "from": "Scimitar (Sela)", "to": "Goblin 1", "art": "goblin", "type": "slashing", "monster": true, "taken": 7, "hp": 0, "hp_max": 7, "down": true,
						"rolls": [CL.roll("to hit", "Hit: d20 (14) + 5 = 19", "AC 15"), CL.roll("damage", "1d6 (4) + 3 = 7 slashing")]},
					{"id": "r4", "k": "hit", "from": "Goblin 2", "art": "goblin", "to": "Snag", "attack": "Scimitar", "miss": true,
						"rolls": [CL.roll("to hit", "d20 (9) + 4 = 13", "AC 16", false, true), CL.roll("damage", "1d6 (5) + 2 = 7 slashing", "", false, true)]},
					{"id": "r5", "k": "hit", "from": "Fire Bolt (Sela)", "to": "Orc", "art": "orc", "type": "fire", "monster": true, "taken": 0, "miss": true, "how": "9 vs AC 13", "hp": 15, "hp_max": 15,
						"rolls": [CL.roll("", "Advantage: 6 and 3 (the Orc is Prone)"), CL.roll("to hit", "Hit: d20 (6) + 3 = 9", "AC 13"), CL.roll("damage", "1d10 (8) = 8 fire")]},
					{"id": "r6", "k": "hit", "from": "Goblin 2", "art": "goblin", "to": "Sela", "to_dev": "z", "dmg": 4, "taken": 4, "type": "piercing", "hp": 14, "hp_max": 31,
						"rolls": [CL.roll("to hit", "d20 (17) + 4 = 21", "AC 13", false, true), CL.roll("damage", "1d6 (2) + 2 = 4 piercing", "", false, true)]}]
				load("res://ui/combat_log.gd").toggle(mv)
				mv._rebuild_bar()
		if spec == "mapsizes":
			# Sizes from the SRD: an imp (Tiny), a goblin, an ettin and a dragon (Large), a hill giant (Huge).
			await process_frame
			var mv = tb.map_view
			for k in ["imp", "goblin", "ettin", "young-red-dragon", "hill-giant"]:
				mv._place_token(k)
			var toks: Array = mv._tokens()
			var at := [[6, 12], [8, 12], [10, 12], [13, 12], [6, 15]]
			for i in 5:
				toks[toks.size() - 5 + i].c = at[i][0]
				toks[toks.size() - 5 + i].r = at[i][1]
			mv._sel = -1
			mv._show_token_bar()
			mv.refresh()
		if spec in ["mappick24", "mapswap"]:
			# A 2024 table. mappick24: + Token's year switch on All, "og" searched (both ogres, their
			# year tags). mapswap: Friday's 2014 goblins, a hurt ogre and an orc; the table moved to
			# 2024: the swap card (the user's idea, 2026-12-12).
			await process_frame
			var mv = tb.map_view
			for k in ["goblin", "goblin", "ogre", "orc"]:
				mv._place_token(k, "2014")
			var toks: Array = mv._tokens()
			toks[-2]["hp"] = 30
			toks[-2]["hp_max"] = 59
			load("res://core/edition.gd").lock = "2024"
			mv._sel = -1
			mv._show_token_bar()
			mv.refresh()
			await process_frame
			if spec == "mapswap":
				mv._check_table_year()
			else:
				mv.current()["rules_seen"] = "2024"
				mv._add_token()
				for i in 3:
					await process_frame
				var sw: Control = mv._picker.find_child("YearSwitch", true, false)
				for down in [true, false]:
					var ev := InputEventMouseButton.new()
					ev.button_index = MOUSE_BUTTON_LEFT
					ev.pressed = down
					sw.get_child(2).gui_input.emit(ev)
				var le: LineEdit = mv._picker.find_children("", "LineEdit", true, false)[0]
				le.text = "og"
				le.text_changed.emit("og")
			for i in 4:
				await process_frame
		if spec == "mappick":
			# + Token with your own token there: the monster pictures; two goblins on the map.
			await process_frame
			tb.map_view._place_token("goblin")
			tb.map_view._place_token("goblin")
			tb.map_view._place_token("young-red-dragon")
			tb.map_view._sel = -1
			tb.map_view._show_token_bar()
			tb.map_view._add_token()
			for i in 3:
				await process_frame
			# A press inside the list (as a scroll starts) keeps it; one outside closes it.
			var card: Control = tb.map_view._pop_node.get_child(0)
			var press := func(at: Vector2):
				for down in [true, false]:
					var ev := InputEventMouseButton.new()
					ev.button_index = MOUSE_BUTTON_LEFT
					ev.pressed = down
					ev.position = at
					ev.global_position = at
					vp.push_input(ev)
					await process_frame
			# A scroll: press, drag up 80 px, let go (no tap: it moved).
			var from := card.get_global_rect().position + Vector2(40, card.size.y - 30)
			for k in 3:
				var ev
				if k == 1:
					ev = InputEventMouseMotion.new()
					ev.button_mask = MOUSE_BUTTON_MASK_LEFT
					ev.relative = Vector2(0, -80)
				else:
					ev = InputEventMouseButton.new()
					ev.button_index = MOUSE_BUTTON_LEFT
					ev.pressed = k == 0
				ev.position = from + (Vector2(0, -80) if k > 0 else Vector2.ZERO)
				ev.global_position = ev.position
				vp.push_input(ev)
				await process_frame
			print("PICKER: a scroll inside ", "KEEPS IT" if is_instance_valid(tb.map_view._pop_node) and not tb.map_view._pop_node.is_queued_for_deletion() else "CLOSES IT (FAIL)")
			await press.call(Vector2(vp.size) - Vector2(300, 100))
			await process_frame
			print("PICKER: a press outside ", "CLOSES IT" if not is_instance_valid(tb.map_view._pop_node) or tb.map_view._pop_node.is_queued_for_deletion() else "KEEPS IT (FAIL)")
			tb.map_view._add_token()
			if OS.get_environment("PICK_FIND") != "":  # PICK_FIND=bear: the search, both headings
				await process_frame
				var le: LineEdit = tb.map_view._pop_node.find_children("*", "LineEdit", true, false)[0]
				le.text = OS.get_environment("PICK_FIND")
				le.text_changed.emit(le.text)
		if spec.begins_with("fight") and not tb.phone:
			await _fight(spec, tb, vp, ch)
		if spec == "mapfloat":
			await process_frame
			tb.map_view._sel = 1  # Pink, a monster: its menu has the frames
			tb.map_view._show_token_bar()
		if spec == "railhigher":
			# Fireball's level (3) used up: the rail says "0 · n higher" and offers a higher slot.
			await process_frame
			for sl in ch.spellSlots.standard:
				if int(sl.level) == 3:
					sl.used = sl.max
			ch.spellSlots.standard.append({"level": 4, "max": 2, "used": 0})  # made up: a higher slot to offer
			tb._layout()
			await process_frame
			var fb := Play.rail_picks(ch, tb.panel_sheet.s).filter(func(p): return p.kind == "spell" and int(tb.panel_sheet.s.spells[p.i].level) == 3)
			if fb.size():
				tb.panel_sheet.rail_cast(fb[0].i)
		if spec == "railchip":
			await process_frame
			var sts: Array = tb.panel_sheet.status_list()
			tb.panel_sheet.show_from_rail(sts[0].info)
		if spec in ["railroll", "railcast"]:
			await process_frame
			var picks: Array = Play.rail_picks(ch, tb.panel_sheet.s)
			if spec == "railroll":
				tb.panel_sheet.rail_attack(picks[0].a)
			else:
				tb.panel_sheet.rail_cast(picks.filter(func(p): return p.kind == "spell")[0].i)
		if spec == "slid":
			tb._rail_tab("Spells")
		if spec == "coins":
			# Gear in the panel (#21: the area is the map, so Gear isn't there any more).
			tb.panel_sheet.tab = "Gear"
			tb.panel_sheet.rebuild()
			await process_frame
			tb.panel_sheet._coins_pop()
		for i in 12:
			await process_frame
		await RenderingServer.frame_post_draw
		vp.get_texture().get_image().save_png(args[1] + "/table-%s.png" % spec)
		vp.queue_free()
		await process_frame
	quit()

# Hosting again after the app closed mid-fight: the question over everything (made-up fight).
func _fight_back(vp: SubViewport, ch: Dictionary) -> void:
	var net = load("res://core/table_net.gd").get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.role = "host"
	net.ch = ch
	net.say("fight_saved", net.fight_back_text({"at": Time.get_unix_time_from_system() - 3 * 86400, "held": [{}],
		"fight": {"on": true, "round": 3, "cur": "g", "list": [{"id": "g", "name": "Goblin"}, {"id": "e", "name": "Eri", "dev": "x"}, {"id": "j", "name": "Jenna", "dev": "y"}]}}))
	var bn = load("res://ui/table_banner.gd").new()
	vp.add_child(bn)
	bn.size = Vector2(vp.size)

# A made-up fight on the map (ui/turn_ui.gd) for the fight* specs.
func _fight(spec: String, tb, vp: SubViewport, ch: Dictionary) -> void:
		await process_frame
		var net = load("res://core/table_net.gd").get_net(self)
		net.process_mode = Node.PROCESS_MODE_DISABLED
		net.role = ""
		net.ch = ch
		var toks: Array = tb.map_view._tokens()
		toks[1]["art"] = "goblin"
		toks[1]["name"] = "Goblin"
		toks[2]["art"] = "orc"
		toks[2]["name"] = "Orc"
		toks[2]["hp"] = 0
		toks[3]["name"] = "Sela"
		toks[3]["owner"] = "y"
		if spec == "fightcharge":
			toks[1]["art"] = "boar"
			toks[1]["ed"] = "2024"
			toks[1]["name"] = "Boar"
		if spec == "fightleg":
			toks[2] = {"name": "Arvo", "art": "adult-red-dragon", "ed": "2024", "hp": 190, "lair": true, "lr": 1}
		if spec == "fightonslaught":
			toks[2] = {"name": "Tarrasque", "art": "tarrasque", "ed": "2024", "hp": 697}
		if spec in ["fightpick", "fightpickfar"]:
			for k in 6:
				toks.append({"name": "Bandit %d" % (k + 1), "art": "bandit"})
		if spec in ["fightrisk", "fightriskdm", "fightriskfar"]:
			for b in ["Kenny", "Moll", "Hesk", "Dunstan"]:
				toks.append({"name": "%s (Bandit)" % b, "art": "bandit"})
		for i in toks.size():
			toks[i]["id"] = "t%d" % i
			if spec != "fightphone":
				toks[i].c = 9 + i * 2
				toks[i].r = 9 + (i % 2) * 2
		var Fight = load("res://core/fight.gd")
		var f: Dictionary = Fight.start(toks.map(func(x):
			var y: Dictionary = x.duplicate()
			if y.get("me", false):
				y.erase("me")
				y["owner"] = net.device_id()
			return y), net.device_id())
		Fight.set_init(f, "t3", 17, 15)
		Fight.set_init(f, "t1", 12, 10)
		Fight.set_init(f, "t2", 6, 4)
		if spec != "fightask":
			Fight.set_init(f, "t0", 19, 16)
			Fight.next(f)
			f.round = 2
		if spec in ["fightbar", "fightlist", "fightdm", "fightopp", "fightleg", "fightonslaught"]:
			f.cur = "t3"
		if spec in ["fightmonster", "fightcharge", "fightmonsterwalls", "fightadv", "fightadvpick", "fightdmhit", "fightdmray", "fightdmwait", "fightdmgrapple", "fightlistpick", "fightlistatk", "fightbaratk"]:
			f.cur = "t1"
		Fight.set_cond(f, "t1", "Prone", true, 1)
		Fight.set_cond(f, "t3", "Blessed", true, 8)
		Fight.set_cond(f, "t1", "Frightened", true)
		# Down at 0 HP (the user's pick, 2026-12-07): my turn with 1 success and 1 fail; the list
		# after a roll; the DM's screen with Sela down and her roll's card.
		var PlayR = load("res://core/play.gd")
		if spec in ["fightdown", "fightdownlist", "fightstable"]:
			if not (ch.get("state") is Dictionary):
				ch["state"] = {}
			ch.state["damage"] = int(load("res://core/engine.gd").compute(ch).hitPoints.max)
			PlayR.set_death_saves(ch, 3 if spec == "fightstable" else (2 if spec == "fightdownlist" else 1), 0 if spec == "fightstable" else 1)
		if spec == "fightdowndm":
			var sela: Dictionary = ch.duplicate(true)
			if not (sela.get("state") is Dictionary):
				sela["state"] = {}
			sela.state["damage"] = int(load("res://core/engine.gd").compute(sela).hitPoints.max)
			PlayR.set_death_saves(sela, 2, 1)
			net.sheets["y"] = sela
			f.cur = "t3"
		net.fight = f
		var ui = load("res://ui/turn_ui.gd").new()
		ui.force_mode = "list" if spec in ["fightlist", "fightlistturn", "fightlistpick", "fightlistatk", "fightdownlist", "fightdowndm"] else "bar"
		vp.add_child(ui)
		ui.size = Vector2(vp.size)
		ui.set_character(ch, "obsidian")
		ui.active = true
		if spec in ["fightturn", "fightphone", "fightlistturn"]:
			var tu: Dictionary = net.my_turn()
			tu.attacks = 1
			tu.moved = 10
			tu.from = [toks[0].c, toks[0].r]
			tb.map_view._ruler_on = spec == "fightturn"
			tb.map_view._ruler = [Vector2i(int(toks[0].c), int(toks[0].r)), Vector2i(int(toks[1].c), int(toks[1].r))]
		if spec == "fightjump":  # Misty Step cast on my turn: its squares violet (core/in_app.gd)
			net.start_jump("Misty Step", 30)
		if spec == "fightdm":
			net.dm = ""
			for i in 3:
				await process_frame
			ui._rounds = 1
			ui.cond_pop("t1")  # the DM's conditions (from its card's + Add since the UI audit #4)
		if spec in ["fightmenu", "fightmenucopy", "fightmenusquare"]:
			var mv = tb.map_view
			f.cur = "t1"
			toks[1].c = 9
			toks[1].r = 9
			toks[1]["hp"] = 4
			for i in 4:
				await process_frame
			var gp: Vector2 = mv._token_pos(1, toks[1], {})
			if spec == "fightmenu":
				mv.MapMenu.open(mv, gp)
			elif spec == "fightmenucopy":
				mv.MapMenu.copy(mv, toks[1], 3)
			else:
				mv.measure_from(Vector2i(9, 9), "t1")
				mv._ruler = [Vector2i(9, 9), Vector2i(13, 11)]
				mv._points.append({"sq": Vector2i(6, 12), "who": "Eri", "t0": Time.get_ticks_msec() - 600})
				mv.MapMenu.open(mv, mv._square_center(Vector2i(5, 6)))
		if spec in ["fightadv", "fightadvpick"]:
			# Sela is prone, 4 squares from the goblin (A of mockups/shots/app/attack-conditions-
			# options.png): the card sets the way each attack rolls and says why; its Shortbow rolled.
			var mv = tb.map_view
			f.list.filter(func(e): return str(e.id) == "t1")[0].conds = []
			var sela: Dictionary = ch.duplicate(true)
			PlayR.set_condition(sela, "Prone", true)
			net.sheets["y"] = sela
			toks[1].c = 9
			toks[1].r = 9
			toks[3].c = 13
			toks[3].r = 9
			toks[0].c = 3  # Snag well away (next to the goblin, its bow would have disadvantage anyway)
			mv.aim(1, 3)
			mv._sync_turn()  # the goblin's turn starts (it clears the card's last roll)
			var st: Dictionary = mv.DmCard._state(mv, toks[1])
			if spec == "fightadvpick":
				st["adv_dm"] = 1  # the DM's own call (Faerie Fire)
				st["adv_on"] = "t3"
			var bow: Dictionary = mv.Monsters.stats("goblin").actions.filter(func(a): return str(a.name) == "Shortbow")[0]
			seed(11)
			st.lines = mv.DmCard._roll(mv.Monsters.stats("goblin"), bow, mv, st, toks[1])
			mv._sel = 1
			mv._show_token_bar()
		if spec == "fightmonsterwalls":
			# The goblin's turn inside a room (the user, 2026-12-11: "it's just a blue 'frame'"): its
			# squares, and their edge, stop at the walls instead of a square drawn across them.
			var mv = tb.map_view
			var W = load("res://core/walls.gd")
			var rec: Dictionary = mv.current()
			rec["walls"] = []
			var pts := PackedVector2Array([Vector2(8, 7), Vector2(15, 7), Vector2(15, 13), Vector2(8, 13)])
			var room: Dictionary = W.new_room(pts)
			rec["rooms"] = [room]
			W.outline(rec.walls, pts, str(room.id))
			W.put_door(rec.walls, PackedVector2Array([Vector2(15, 10)]), "door", true)
			toks[1].c = 9
			toks[1].r = 9
			mv.monster_turn = {"key": "x", "id": "t1", "moved": 0}
			mv.refresh()
		if spec in ["fightrisk", "fightriskdm", "fightriskfar"]:
			# Risk stripes and monsters' names (the user's picks A and B, 2026-12-12): my turn next to
			# a goblin, four bandits near (one has used its reaction: no stripes); the DM's map on the
			# goblin's turn, the players' reach striped.
			var mv = tb.map_view
			toks[1]["name"] = "Bertha (Goblin)"
			toks[1].c = 11
			toks[1].r = 10
			toks[0].c = 10
			toks[0].r = 10
			toks[3].c = 13
			toks[3].r = 12
			for b in [[4, 15, 9], [5, 16, 9], [6, 16, 10], [7, 15, 11]]:
				toks[b[0]].c = b[1]
				toks[b[0]].r = b[2]
			Fight.entry(f, "t7")["reacted"] = true  # Dunstan has used his reaction: no stripes
			if spec == "fightriskdm":
				f.cur = "t1"
				mv.monster_turn = {"key": "x", "id": "t1", "moved": 0}
			else:
				f.cur = "t0"
			mv.refresh()
			if spec == "fightriskfar":
				# Zoomed far out: the names go small, then down to their first letters.
				await process_frame
				mv._zoom(0.3, mv.size / 2.0)
		if spec == "fightmonster":
			# The goblin's turn: Scimitar on Sela, 3 squares off: it walks up, rolls, and the card
			# offers Move (what's left) or End turn.
			var mv = tb.map_view
			toks[1].c = 9
			toks[1].r = 9
			toks[3].c = 13
			toks[3].r = 9
			mv.monster_turn = {"key": "x", "id": "t1", "moved": 0}
			mv.aim(1, 3)
			var st: Dictionary = mv.DmCard._state(mv, toks[1])
			var sc: Dictionary = mv.Monsters.stats("goblin").actions.filter(func(a): return str(a.name) == "Scimitar")[0]
			var near: Dictionary = await mv.DmCard._close_in(mv, toks[1], sc, st)
			seed(3)
			st.lines = near.lines + mv.DmCard._roll(mv.Monsters.stats("goblin"), sc, mv, st)
			if st.has("send"):
				st.send["dm_call"] = "miss"
			mv._sel = 1
			mv._show_token_bar()
		if spec == "fightcharge":
			# A charge (the user's pick C with A, 2026-12-12): the 2024 boar walks 20 ft straight at
			# Sela and Gores her: the charge added by itself, Prone with it, × to take it off.
			var mv = tb.map_view
			toks[0].r = 13  # Snag out of its way (round him isn't straight)
			toks[1].c = 8
			toks[1].r = 9
			toks[3].c = 13
			toks[3].r = 9
			mv.monster_turn = {"key": "x", "id": "t1", "moved": 0, "trail": [Vector2i(8, 9)], "trail_from": 0}
			mv.aim(1, 3)
			var cst: Dictionary = mv.DmCard._state(mv, toks[1])
			var bst: Dictionary = mv.Monsters.of(toks[1])
			var gore: Dictionary = bst.actions.filter(func(a): return str(a.name) == "Gore")[0]
			var cnear: Dictionary = await mv.DmCard._close_in(mv, toks[1], gore, cst)
			seed(5)
			cst.lines = cnear.lines + mv.DmCard._roll(bst, gore, mv, cst, toks[1])
			mv.DmCard._charge_after(mv, toks[1], bst, gore, cst)
			mv._sel = 1
			mv._show_token_bar()
		if spec == "fightleg":
			# A legendary monster's counts (the user's pick B with D, 2026-12-12): Arvo's card in its
			# lair, Fiery Rays and Fire Breath used, one Legendary Resistance gone.
			var mv = tb.map_view
			var le: Dictionary = Fight.entry(f, "t2")
			le["leg"] = 1
			le["leg_once"] = ["Fiery Rays"]
			le["spent"] = {"Fire Breath": 5}
			mv._sel = 2
			mv._show_token_bar()
		if spec == "fightonslaught":
			# "one Claw or Tail attack" (the user's pick A, 2026-12-12): the Tarrasque's Onslaught used
			# on Sela's turn: its Claw and Tail rows lit.
			var mv = tb.map_view
			mv._sel = 2
			mv._show_token_bar()
			var tq: Dictionary = mv._tokens()[2]
			var tst: Dictionary = load("res://core/monsters.gd").of(tq)
			var DmC = load("res://ui/dm_card.gd")
			await DmC.leg_use(mv, tq, tst, (tst.legendary as Array).filter(func(x): return str(x.name) == "Onslaught")[0], DmC._state(mv, tq))
		# An opportunity attack (ui/opp_card.gd, the user's pick A, 2026-12-11): on the DM's
		# screen as Sela leaves the goblin's reach (its Scimitar); on a phone, Snag's card as the
		# goblin leaves his (his melee weapons).
		if spec in ["fightopp", "fightphoneopp"]:
			var dm_view := spec == "fightopp"
			if not dm_view:
				f.cur = "t1"
				net.role = "guest"
				net._dm = "dm-x"
			root.size = vp.size
			for i in 3:
				await process_frame
			var oq := {"id": "o1", "mover": "Sela" if dm_view else "Goblin", "mover_id": "t3" if dm_view else "t1", "mover_art": "" if dm_view else "goblin",
				"foe": "Goblin" if dm_view else "Snag", "foe_id": "t1" if dm_view else "t0", "foe_art": "goblin" if dm_view else "", "from_dev": "y"}
			if not dm_view:
				# A fighter's belt: more melee weapons than a phone on its side has room for (they scroll).
				var sh = load("res://ui/turn_ui.gd").pick_sheet(self, ch)
				for w in [["Dagger", 5, "1d4+3 Piercing"], ["Handaxe", 5, "1d6+3 Slashing"], ["Light Hammer", 5, "1d4+3 Bludgeoning"]]:
					sh.s.attacks.append({"name": w[0], "toHit": w[1], "damage": w[2], "notes": "Finesse, Light"})
			var oc = load("res://ui/opp_card.gd").open(self, net, oq)
			print(spec, ": card ", oc != null)
			if oc != null:
				oc.reparent(vp)
		if spec in ["fightdmhit", "fightdmray", "fightdmwait", "fightdmgrapple"]:
			# The DM's screen as Sela's spells land (ui/hit_card.gd player_attack): Magic Missile can't
			# miss, a Fire Bolt that misses, Sacred Flame with the orc's save rolled for it.
			net.shared_file = load("res://core/map_photo.gd").map_file(tb.map_view.current())
			toks[1]["hp"] = 7
			toks[2]["hp"] = 15
			root.size = vp.size  # the cards place themselves on the window
			for i in 4:
				await process_frame  # the round counter is up first, as at a real table
			seed(5)
			var HC = load("res://ui/hit_card.gd")
			var th: Dictionary = load("res://ui/themes.gd").get_theme("obsidian")
			if spec == "fightdmwait":
				# Sela's Fireball: the goblin and the orc roll on the DM's card; Snag rolls his own save
				# with real dice, so his row waits, with "Type the number" (the user's pick A, 2026-12-08).
				for m in [["t1", 9], ["t2", 16]]:
					HC.player_attack(self, th, {"who": "Sela", "attack": "Fireball", "to_id": m[0], "dmg": 28, "type": "fire", "save": true, "save_ab": "dex", "dc": 14, "half": true}, net)
				HC.save_wait(self, th, {"hid": "w1", "dev": "zz", "who": "Sela", "what": "Fireball", "to": "Snag", "ab": "dex", "dc": 14, "bonus": 2, "half": true}, net)
			elif spec == "fightdmgrapple":
				# Snag shoves the orc (2026-12-11): the DM's device rolls the orc's side, the card says who
				# won and the history's line has it, with the DM's overrule.
				net.log_put({"id": "gr1", "k": "grapple", "who": "Snag", "to": "Orc", "to_id": "t2", "what": "Shove", "how": "prone", "rules": "2014", "roll": 16, "size": 1,
					"dev": "zz", "at": Time.get_unix_time_from_system()})
				load("res://ui/combat_log.gd").toggle(tb.map_view)
				tb.map_view._rebuild_bar()
			elif spec == "fightdmray":
				# Scorching Ray, three rays close together: one card, a row for each (the user's pick A).
				for ray in [["t1", 7, 18], ["t2", 7, 9], ["t2", 6, 17]]:
					HC.player_attack(self, th, {"who": "Sela", "attack": "Scorching Ray", "to_id": ray[0], "dmg": ray[1], "type": "fire", "roll": ray[2]}, net)
			else:
				HC.player_attack(self, th, {"who": "Sela", "attack": "Magic Missile", "to": "Goblin", "to_id": "t1", "dmg": 9, "type": "force", "save": false}, net)
				HC.player_attack(self, th, {"who": "Sela", "attack": "Fire Bolt", "to": "Orc", "to_id": "t2", "dmg": 7, "type": "fire", "save": false, "roll": 9}, net)
				HC.player_attack(self, th, {"who": "Sela", "attack": "Sacred Flame", "to": "Orc", "to_id": "t2", "dmg": 6, "type": "radiant", "save": true, "save_ab": "dex", "dc": 13, "half": false}, net)
			root.get_node("HitCards").reparent(vp)
			tb.map_view.refresh()
		if spec == "fightfx":
			# Sela's Fireball landing in the real map (ui/map_view.gd _area_landed): 1 s into the fire.
			toks[2]["hp"] = 15
			root.size = vp.size
			for i in 3:
				await process_frame
			net.combat_log.append({"id": "fx1", "k": "area", "who": "Sela", "name": "Fireball", "in": ["Goblin", "Orc"], "c": 14.0, "r": 10.0,
				"fc": 15.5, "fr": 11.5, "feet": 20, "fx": "fire_ball", "at": Time.get_unix_time_from_system()})
			tb.map_view._area_landed()
			await create_timer(1.6).timeout
		if spec == "fightphoneslid":
			# A phone on its side with Spells slid out over the map casts Fireball (last night's
			# downside: it went to one target): the sheet slides back in and the map takes the placing.
			tb.rail_open = true
			tb.slid = true
			tb.panel_sheet.tab = "Spells"
			tb.panel_sheet.rebuild()
			tb._layout()
			root.size = vp.size
			for i in 4:
				await process_frame
			net.role = "host"  # at a table (the fights here are made up off one): the map is the table's
			net.shared_file = load("res://core/map_photo.gd").map_file(tb.map_view.current())
			await tb.panel_sheet._bring_map()
			print("fightphoneslid: slid ", tb.slid, " panel shown ", tb.panel.visible, " map shown ", tb.map_view.is_visible_in_tree())
			load("res://ui/area_place.gd").ask(self, load("res://ui/themes.gd").get_theme("obsidian"),
				{"shape": "sphere", "size": 20, "range": 150, "title": "Fireball · 8d6 fire · DEX DC 14, half on a save"}, 0)
			await process_frame
			tb.map_view.area_place.origin = Vector2(14, 10)
			tb.map_view.area_place._build_bar()
			tb.map_view.refresh()
		if spec in ["fightfxcone", "fightfxline", "fightfxcube", "fightfxcold"]:
			# A cone's, a line's and a cube's effect landing (Antigravity's looks, ui/fx/spell_fx.gd),
			# coloured by the damage type: Burning Hands, Lightning Bolt, Thunderwave, Cone of Cold.
			toks[2]["hp"] = 15
			root.size = vp.size
			for i in 3:
				await process_frame
			var ap = load("res://ui/area_place.gd").new()
			ap.mv = tb.map_view
			ap.t = load("res://ui/themes.gd").get_theme("obsidian")
			var sp: Dictionary = {"fightfxcone": {"shape": "cone", "size": 15, "name": "Burning Hands", "dt": "fire"},
				"fightfxline": {"shape": "line", "size": 100, "width": 5, "name": "Lightning Bolt", "dt": "lightning"},
				"fightfxcube": {"shape": "cube", "size": 15, "name": "Thunderwave", "dt": "thunder"},
				"fightfxcold": {"shape": "cone", "size": 60, "name": "Cone of Cold", "dt": "cold"}}[spec]
			ap.spec = {"shape": sp.shape, "size": sp.size, "width": sp.get("width", 5), "range": 0, "from_self": true, "title": sp.name}
			tb.map_view.add_child(ap)
			ap._start()
			ap.origin = Vector2(14, 10)
			ap.aim = {"fightfxcone": Vector2(11.5, 11.5), "fightfxline": Vector2(13.5, 9.5), "fightfxcube": Vector2(11.5, 11.5), "fightfxcold": Vector2(10.5, 10.5)}[spec]
			var a: Dictionary = ap._area()
			ap.queue_free()
			tb.map_view.area_place = null
			var SFX = load("res://ui/fx/spell_fx.gd")
			net.combat_log = net.combat_log.filter(func(x): return str(x.get("k", "")) != "area")  # the last spec's
			var e := {"id": "fx-" + spec, "k": "area", "who": "Sela", "name": sp.name, "in": ["Goblin", "Orc"],
				"fx": SFX.pick(sp.name, sp.dt, sp.shape), "dt": sp.dt, "at": Time.get_unix_time_from_system()}
			e.merge(load("res://core/area.gd").to_entry(a))
			var am: Vector2 = load("res://core/area.gd").middle(a, 5)  # as a cast has it (ui/area_place.gd)
			e["mx"] = am.x
			e["my"] = am.y
			print(spec, ": ", e.fx, " ", e.shape)
			net.combat_log.append(e)
			tb.map_view._area_landed()
			await create_timer(float(OS.get_environment("FX_AT")) if OS.get_environment("FX_AT") != "" else 1.0).timeout
		if spec in ["fightarea", "fightcone", "fightline", "fightcube"]:
			# Placing Sela's Fireball (ui/area_place.gd, the user's pick A): who's in it glows; an
			# ally kept safe by Sculpt Spells; the bar with Cancel and Cast here.
			toks[2]["hp"] = 15
			root.size = vp.size
			for i in 3:
				await process_frame
			var ap = load("res://ui/area_place.gd").new()
			ap.mv = tb.map_view
			ap.t = load("res://ui/themes.gd").get_theme("obsidian")
			ap.sculpt = 4
			ap.spec = {"shape": "sphere", "size": 20, "range": 150, "title": "Fireball · 8d6 fire · DEX DC 14, half on a save"}
			if spec == "fightcone":
				ap.spec = {"shape": "cone", "size": 15, "range": 0, "from_self": true, "title": "Burning Hands · 3d6 fire · DEX DC 14, half on a save"}
			elif spec == "fightline":
				ap.spec = {"shape": "line", "size": 100, "width": 5, "range": 0, "from_self": true, "title": "Lightning Bolt · 8d6 lightning · DEX DC 14, half on a save"}
			elif spec == "fightcube":
				ap.spec = {"shape": "cube", "size": 15, "range": 0, "from_self": true, "title": "Thunderwave · 2d8 thunder · CON DC 14, half on a save"}
			tb.map_view.add_child(ap)
			ap._start()
			ap.origin = Vector2(14, 10)
			ap.aim = {"fightcone": Vector2(11.5, 11.5), "fightline": Vector2(13.5, 9.5), "fightcube": Vector2(11.5, 11.5)}.get(spec, ap.aim)
			ap.safe = {"t3": true}
			ap._build_bar()
			tb.map_view.refresh()
		if spec in ["fightpick", "fightpickfar"]:
			# My turn, a crowd of monsters: the list starts below the round counter (the user, 2026-12-07).
			# fightpickfar: my target, the Goblin, 4 squares off and my Mace reaches 1 (the red row).
			f.cur = "t0"
			if spec == "fightpickfar":
				toks[1].c = 13
				toks[1].r = 9
				toks[0]["target"] = "t1"
			if OS.get_environment("REAL_MAP") != "":
				# As a player's tablet has it: the table's map on screen (no still picture in the question).
				net.role = "guest"
				tb.map_view.current()["table"] = true
			net.shared_file = load("res://core/map_photo.gd").map_file(tb.map_view.current())
			root.size = vp.size
			for i in 3:
				await process_frame
			var tp = load("res://ui/target_pick.gd").new()
			if spec == "fightpickfar":
				tp.setup(self, load("res://ui/themes.gd").get_theme("obsidian"), "Mace", 5, 5)
			else:
				tp.setup(self, load("res://ui/themes.gd").get_theme("obsidian"), "Fire Bolt · 120 ft.", 120)
			vp.add_child(tp)
			tp.size = Vector2(vp.size)
			if OS.get_environment("PICK_AT") != "":  # option pictures: the card moved across (fraction of the width)
				for k in 4:
					await process_frame
				var card: Control = tp.get_child(tp.get_child_count() - 1)
				card.position.x = vp.size.x * float(OS.get_environment("PICK_AT"))
		if spec == "fightlistpick":
			# Who it's attacking, with the turn order as a list down the left (the user's laptop,
			# 2026-12-07): its name chips, in its row (the UI audit #1, 2026-12-20).
			for i in 4:
				await process_frame
			var mv = tb.map_view
			mv._sel = 1
			mv._show_token_bar()
		if spec == "fightdownlist":
			net.my_turn()["dsave"] = {"d": 14, "said": "a success", "success": 2, "fail": 1, "state": "down"}
		if spec == "fightstable":
			net.my_turn()["dsave"] = {"d": 16, "said": "a success: stable", "success": 3, "fail": 0, "state": "stable"}
		if spec == "fightdowndm":
			root.size = vp.size
			for i in 4:
				await process_frame
			load("res://ui/hit_card.gd").death_card(self, load("res://ui/themes.gd").get_theme("obsidian"), {"who": "Sela", "d": 7, "said": "a fail", "success": 2, "fail": 1, "state": "down"})
			root.get_node("HitCards").reparent(vp)
		if spec in ["fightlistatk", "fightbaratk"]:
			# The goblin's turn, out of reach (the bar's Attack ▾ went with the UI audit #1, 2026-12-20:
			# its name chips are in the list's row, or on its card).
			toks[1].c = 9
			toks[1].r = 9
			toks[0].c = 10
			toks[0].r = 10
			for i in 3:
				await process_frame
		tb.map_view._rebuild_bar()
		tb.map_view._canvas.queue_redraw()
