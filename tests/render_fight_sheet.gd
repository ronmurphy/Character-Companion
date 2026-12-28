# Renders a fight for a player who only uses the sheet (a phone held upright, no map): the turn
# order along the bottom, their turn strip; and the number pad for a real roll (ui/roll_pad.gd).
# Needs a window: godot --path app -s res://tests/render_fight_sheet.gd -- <D&D Beyond JSON> <out dir>
# (CC_TABLE_CFG set; through ~/.config/plasmallm/tools/godot-offscreen.sh while the screen is locked.)
extends SceneTree
const K := preload("res://ui/kit.gd")
const ImportDDB := preload("res://core/import_ddb.gd")
const Sheet := preload("res://ui/sheet.gd")
const Fight := preload("res://core/fight.gd")

func _initialize() -> void:
	load("res://tests/roll_tap.gd").on(self)  # the roll box's Roll, pressed
	OS.low_processor_usage_mode = false
	K.S = 2.0
	_run.call_deferred()

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var obj = JSON.parse_string(FileAccess.get_file_as_string(args[0]))
	# Our own file (a PDF import, say) as it is; D&D Beyond's JSON converted.
	var ch: Dictionary = obj if obj is Dictionary and obj.get("format") == "dndv-character" else JSON.parse_string(JSON.stringify(ImportDDB.convert(obj)))
	ch["display"] = {"theme": "obsidian"}
	var base := ch
	var only := args.slice(2)
	# SIZE=1280x800 (a tablet on its side) or 1440x900 (a laptop): another screen than the upright phone.
	var sz := Vector2i(412, 915)
	if OS.get_environment("SIZE") != "":
		var p := OS.get_environment("SIZE").split("x")
		sz = Vector2i(int(p[0]), int(p[1]))
	for spec in ["locknot", "lockused", "lockfrozen", "sheetturn", "pad", "actions", "pick", "pickfar", "slotask", "down", "stable", "pickpic", "areapic", "bonus", "bonusstep", "healpick", "offhand", "offhandstep", "actionlist", "gearlist", "actionused", "itembonus", "itemgear", "itemcast", "itemcaststep"]:
		if only.size() and not (spec in only):
			continue
		# down: at 0 HP on my turn, 1 success and 1 fail: the Hit Points card and the strip's death save.
		# stable: three successes (the card says how she gets up).
		ch = base
		if spec in ["itembonus", "itemgear"]:
			ch = base.duplicate(true)
			load("res://tests/render_status.gd").give_items(ch)
		if spec in ["itemcast", "itemcaststep"]:
			# Casting from items (2026-12-13): a Wand of Fireballs (5 of 7 charges), a Staff of Healing,
			# a scroll of Web and one whose spell isn't named.
			ch = base.duplicate(true)
			for it in ch.get("items", []):
				it["attuned"] = false
			var SRD = load("res://core/srd_items.gd")
			for n in ["Wand of Fireballs", "Staff of Healing"]:
				var d: Dictionary = SRD.find(n, load("res://core/edition.gd").of(ch))
				d["equipped"] = true
				var id: String = load("res://core/play.gd").add_item(ch, d)
				load("res://core/play.gd").set_attuned(ch, id, true)
				if n == "Wand of Fireballs":
					load("res://core/play.gd").item(ch, id).charges["used"] = 2
			ch.items.append({"id": "sc1", "name": "Spell Scroll (Web)", "quantity": 1, "type": "Scroll"})
			ch.items.append({"id": "sc2", "name": "Spell Scroll (1st Level)", "quantity": 1, "type": "Scroll"})
		if spec in ["down", "stable"]:
			ch = base.duplicate(true)
			if not (ch.get("state") is Dictionary):
				ch["state"] = {}
			ch.state["damage"] = int(load("res://core/engine.gd").compute(ch).hitPoints.max)
			load("res://core/play.gd").set_death_saves(ch, 3 if spec == "stable" else 1, 0 if spec == "stable" else 1)
		var vp := SubViewport.new()
		vp.size = Vector2i(int(sz.x * K.S), int(sz.y * K.S))
		vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		root.add_child(vp)
		var sh = Sheet.new().setup(ch)
		vp.add_child(sh)
		sh.size = Vector2(vp.size)
		var net = load("res://core/table_net.gd").get_net(self)
		net.process_mode = Node.PROCESS_MODE_DISABLED
		net.role = ""
		net.ch = ch
		var toks := [{"id": "a", "name": "Tamsin Vale", "owner": net.device_id()}, {"id": "b", "name": "Goblin", "art": "goblin"},
			{"id": "c", "name": "Sela", "owner": "y", "color": "#4f8fd9"}, {"id": "d", "name": "Ogre", "art": "ogre"}]
		var f := Fight.start(toks, net.device_id())
		Fight.set_init(f, "a", 18, 14)
		Fight.set_init(f, "c", 11, 9)
		Fight.next(f)
		Fight.set_cond(f, "b", "Prone", true, 1)
		net.fight = f
		if spec.begins_with("lock"):
			# The turn lock (the user's pick A, 2026-12-12): a player at someone else's table.
			net.role = "guest"
			net._dm = "dmdev"
			if spec == "locknot":
				Fight.next(f)  # Sela's turn
			elif spec == "lockused":
				net.turn_use("attack")
				net.turn_use("attack")
			elif spec == "lockfrozen":
				net.frozen = true
				net._frozen_here()
				var bn = load("res://ui/table_banner.gd").new()
				vp.add_child(bn)
				bn.size = Vector2(vp.size)
		var ui = load("res://ui/turn_ui.gd").new()
		vp.add_child(ui)
		ui.size = Vector2(vp.size)
		ui.set_character(ch, "obsidian")
		ui.active = true
		if spec == "actions":
			await process_frame
			ui._attack_list()
		if spec == "actionlist":  # the Action list: Grapple ›, Shove ›, Use an object › (2026-12-11)
			for k in 3:
				await process_frame
			ui._action_list()
		if spec == "actionused":  # after a Shove: the Action list again, with "Not used after all" (the user, 2026-12-11)
			for k in 3:
				await process_frame
			net.turn_use("attack", "Shove")
			ui._action_list()
		if spec == "gearlist":  # Use an object ›: the pack's combat gear (core/gear_use.gd)
			ch.items.append_array([{"id": "g1", "name": "Caltrops (bag of 20)", "quantity": 1}, {"id": "g2", "name": "Acid (vial)", "quantity": 2},
				{"id": "g3", "name": "Healer's Kit", "quantity": 1}, {"id": "g4", "name": "Ball Bearings (bag of 1,000)", "quantity": 1}])
			for k in 3:
				await process_frame
			ui._gear_list()
		if spec in ["pick", "pickfar"]:
			# pickfar: my target, the Goblin, 4 squares off; my Mace reaches 1 (the red row, pick B).
			net.shared_file = "render-map.jpg"
			ch["maps"] = [{"map": "user://render-map.jpg", "tokens": [{"id": "a", "name": "Tamsin Vale", "me": true, "c": 3, "r": 3, "target": "b"},
				{"id": "b", "name": "Goblin", "art": "goblin", "c": 7 if spec == "pickfar" else 4, "r": 3}, {"id": "d", "name": "Ogre", "art": "ogre", "c": 9, "r": 1},
				{"id": "e", "name": "Hell Hound", "art": "hell-hound", "c": 5, "r": 7}, {"id": "c", "name": "Sela", "owner": "y", "c": 2, "r": 2}]}]
			await process_frame
			root.size = vp.size  # the picker sizes itself to the screen, as on a real phone
			for k in 2:
				await process_frame
			var tp = load("res://ui/target_pick.gd").new()
			if spec == "pickfar":
				tp.setup(self, ui.t, "Mace", 5, 5)
			else:
				tp.setup(self, ui.t, "Fire Bolt · 120 ft.", 120)
			vp.add_child(tp)
			tp.size = Vector2(vp.size)
		if spec in ["pickpic", "areapic"]:
			# A phone held upright, no map (the user, 2026-12-08): the question shows a still picture
			# of the table's map with names over the tokens (ui/map_still.gd; MAP env: a JPEG).
			net.role = "guest"
			net.shared_file = OS.get_environment("MAP").get_file()
			ch["maps"] = [{"map": OS.get_environment("MAP"), "table": true, "grid": {"x": 0.0, "y": 0.0, "w": 1.0 / 30, "h": 0.05, "across": 30, "down": 20},
				"tokens": [{"id": "a", "name": "Tamsin Vale", "me": true, "c": 12, "r": 12, "target": "b"},
				{"id": "b", "name": "Goblin", "art": "goblin", "c": 14, "r": 8}, {"id": "b2", "name": "Goblin 2", "art": "goblin", "c": 16, "r": 9},
				{"id": "d", "name": "Ogre", "art": "ogre", "c": 19, "r": 7}, {"id": "c", "name": "Sela", "owner": "y", "color": "#4f8fd9", "c": 11, "r": 10}]}]
			await process_frame
			if spec == "pickpic":
				var tp = load("res://ui/target_pick.gd").new()
				tp.setup(self, ui.t, "Fire Bolt · 120 ft.", 120)
				vp.add_child(tp)
				tp.size = Vector2(vp.size)
			else:
				load("res://ui/map_still.gd").ask_area(self, ui.t, ch, {"shape": "sphere", "size": 20, "range": 150, "title": "Fireball · 8d6 fire · DEX DC 13, half on a save"})
				await process_frame
				var dlg = root.get_child(root.get_child_count() - 1)
				dlg.reparent(vp)
		if spec in ["itembonus", "itemgear"]:
			# Items in play (2026-12-13): the Bonus list's Flame Tongue, boots and potions; Use an
			# object's magic items (the wings).
			for k in 3:
				await process_frame
			if spec == "itembonus":
				ui._bonus_list()
			else:
				ui._gear_list()
		if spec in ["itemcast", "itemcaststep"]:
			for k in 3:
				await process_frame
			if spec == "itemcast":
				ui._spell_list("action")
			else:
				for o in load("res://core/item_spells.gd").options(ch):
					if str(o.spell) == "Fireball":
						ui._ic_n = 2
						ui._item_cast(o)
		if spec in ["bonus", "bonusstep"]:
			# The Bonus action list (the user's pick, 2026-12-08: A), and Healing Light's second step
			# with two other players at the table (an upright screen: the card at the bottom).
			net.role = "guest"
			net._guest_players = [{"name": "Tamsin Vale", "id": net.device_id()}, {"name": "Wren", "id": "y"}, {"name": "Snag", "id": "z"}, {"name": "The DM", "id": "q", "dm": true}]
			net.shared_file = "t.jpg"
			ch["maps"] = [{"map": "user://t.jpg", "table": true, "grid": {"feet": 5, "across": 30, "down": 20}, "tokens": [
				{"id": "a", "name": "Tamsin Vale", "me": true, "c": 2, "r": 2}, {"id": "s", "name": "Wren", "owner": "y", "c": 4, "r": 5},
				{"id": "g", "name": "Snag", "owner": "z", "c": 18, "r": 2}, {"id": "o", "name": "Owl", "color": "#a08050", "c": 3, "r": 2},
				{"id": "gb", "name": "Goblin", "art": "goblin", "c": 10, "r": 4}]}]
			for k in 3:
				await process_frame
			ui._bonus_list()
			if spec == "bonusstep":
				var e: Dictionary = load("res://core/bonus.gd").options(ch, load("res://core/engine.gd").compute(ch))[0]
				ui._bsel = {"n": 2, "to": "player:y"}
				ui._bonus_step(e)
		if spec in ["offhand", "offhandstep"]:
			# The off-hand attack (2026-12-11): in the Bonus list after the Attack action, then its weapons.
			for k in 3:
				await process_frame
			net.turn_use("attack")
			ui._bonus_list()
			if spec == "offhandstep":
				for e in ui._bonus_opts():
					if str(e.kind) == "offhand":
						ui._offhand_list(e)
		if spec == "healpick":
			# Cure Wounds from the sheet: "Who is it for?" (the user, 2026-12-08), with the map's still
			# picture on an upright phone (MAP env: a JPEG); the Owl (a familiar) next to Tamsin.
			net.role = "guest"
			net._guest_players = [{"name": "Tamsin Vale", "id": net.device_id()}, {"name": "Sela", "id": "y"}, {"name": "Snag", "id": "z", "away": true}, {"name": "The DM", "id": "q", "dm": true}]
			net.shared_file = OS.get_environment("MAP").get_file()
			ch["maps"] = [{"map": OS.get_environment("MAP"), "table": true, "grid": {"x": 0.0, "y": 0.0, "w": 1.0 / 30, "h": 0.05, "across": 30, "down": 20, "feet": 5},
				"tokens": [{"id": "a", "name": "Tamsin Vale", "me": true, "c": 12, "r": 12},
				{"id": "o", "name": "Owl", "color": "#a08050", "c": 13, "r": 12}, {"id": "b", "name": "Goblin", "art": "goblin", "c": 14, "r": 8},
				{"id": "c", "name": "Sela", "owner": "y", "color": "#4f8fd9", "c": 11, "r": 11}, {"id": "g", "name": "Snag", "owner": "z", "color": "#c04040", "c": 20, "r": 14},
				{"id": "b2", "name": "Goblin 2", "art": "goblin", "c": 15, "r": 8}]}]
			await process_frame
			var hp = load("res://ui/heal_pick.gd").new()
			hp.setup(self, ui.t, ch, "Cure Wounds · Touch · 1d8+3", 5, 1)
			vp.add_child(hp)
			hp.size = Vector2(vp.size)
		if spec == "slotask":
			# "Cast it with a higher slot?" rises above the turn strip (the tablet, 2026-12-07).
			for k in 3:
				await process_frame
			sh._info_sheet("Magic Missile", ui.t.accent, "No level 1 slots left. Cast it with a higher slot?", [["Magic Missile, level 2 (3 left)", ui.t.accent, func(): pass], ["Not now", ui.t.text, func(): pass]])
		if spec == "pad":
			await process_frame
			var p = load("res://ui/roll_pad.gd").new()
			p.setup(ui.t, "Sling, +1 to hit", "d20", 7, "Advantage: roll two d20s and keep the higher. (Invisible)")
			vp.add_child(p)
			p.size = Vector2(vp.size)
			p._press("1")
			p._press("4")
		if spec.begins_with("lock"):
			# Scrolled to the Attacks card, its chips locked and the reason under them.
			for i in 4:
				await process_frame
			sh._refresh_locks()
			var why: Control = sh.find_child("LockWhy", true, false)
			var sc: Node = why
			while sc != null and not (sc is ScrollContainer):
				sc = sc.get_parent()
			if sc != null:
				sc.ensure_control_visible(why)
		for i in 14:
			await process_frame
		await RenderingServer.frame_post_draw
		vp.get_texture().get_image().save_png(args[1] + "/fight-%s.png" % spec)
		if spec.begins_with("lock"):
			net.frozen = false
			net.role = ""
			net.turn = {}
			net.dismiss()
		vp.queue_free()
		ui.queue_free()
		await process_frame
	quit()
