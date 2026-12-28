# Renders the spell gaps filled (the user's picks, 2026-12-08, mockups/shots/app/spell-gaps-options.png):
# "Thunderclap: what it does" (a spell the free rules haven't got), "Chromatic Orb · which type?",
# a weapon's damage with Hunter's Mark on its own line, Hunter's Mark opened ("Marked: Goblin ·
# Move the mark"), and a lasting Divine Favor's chip under hit points (a 2024 character).
# Needs a window: CC_MY_SPELLS=<file> godot --path app -s res://tests/render_spell_gaps.gd -- <our .dndv.json> <out dir>
extends SceneTree
const K := preload("res://ui/kit.gd")
const Sheet := preload("res://ui/sheet.gd")
const Play := preload("res://core/play.gd")
const SrdSpells := preload("res://core/srd_spells.gd")

func _initialize() -> void:
	load("res://tests/roll_tap.gd").on(self)  # the roll box's Roll, pressed
	OS.low_processor_usage_mode = false
	K.S = 2.0
	_run.call_deferred()

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var base: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(args[0]))
	base["display"] = {"theme": OS.get_environment("THEME") if OS.get_environment("THEME") != "" else "obsidian"}  # THEME=vellum…
	seed(3)
	for spec in ["basics", "type", "rider", "mark", "lasting", "concstrip", "concstatus"]:
		var ch: Dictionary = base.duplicate(true)
		if spec in ["rider", "mark", "concstrip", "concstatus"]:
			var hm := SrdSpells.find("Hunter's Mark", "2014")
			hm.merge({"prepared": true, "source": "Warlock", "usesSlot": true}, true)
			ch.spells.append(hm)
			Play.concentrate(ch, "Hunter's Mark")
			if spec != "rider":
				SrdSpells.set_mark(ch, "Hunter's Mark", "g1", "Goblin")
		if spec == "lasting":
			ch.meta["rules"] = "2024"
			var df := SrdSpells.find("Divine Favor", "2024")
			df.merge({"prepared": true, "source": "Warlock", "usesSlot": true}, true)
			ch.spells.append(df)
			SrdSpells.start_lasting(ch, "Divine Favor", "")
		var vp := SubViewport.new()
		vp.size = Vector2i(int(412 * K.S), int(915 * K.S))
		vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		root.add_child(vp)
		var net = load("res://core/table_net.gd").get_net(self)
		net.process_mode = Node.PROCESS_MODE_DISABLED
		net.role = ""
		net.fight = {}
		if spec in ["concstrip", "concstatus"]:
			# At a table, the marked Goblin down (Move the mark shows); concstrip: my turn in a fight.
			net.role = "guest"
			net.ch = ch
			net.shared_file = "t.jpg"
			ch["maps"] = [{"map": "user://t.jpg", "table": true, "tokens": [{"id": "me1", "name": "Tamsin Vale", "me": true, "c": 1, "r": 1},
				{"id": "g1", "name": "Goblin", "art": "goblin", "c": 2, "r": 1, "hp": 0}, {"id": "g2", "name": "Goblin 2", "art": "goblin", "c": 3, "r": 1, "hp": 7}]}]
		var sh = Sheet.new().setup(ch)
		vp.add_child(sh)
		sh.size = Vector2(vp.size)
		if spec == "concstrip":
			var Fight = load("res://core/fight.gd")
			var f: Dictionary = Fight.start([{"id": "me1", "name": "Tamsin Vale", "owner": net.device_id()}, {"id": "g2", "name": "Goblin 2", "art": "goblin"}], net.device_id())
			Fight.set_init(f, "me1", 20, 14)
			Fight.set_init(f, "g2", 5, 0)
			Fight.next(f)
			net.fight = f
			var ui = load("res://ui/turn_ui.gd").new()
			vp.add_child(ui)
			ui.size = Vector2(vp.size)
			ui.set_character(ch, str(ch.display.theme))
			ui.active = true
		if not (spec in ["rider", "lasting", "concstrip", "concstatus"]):
			sh.tab = "Spells"
			sh.rebuild()
		for k in 3:
			await process_frame
		match spec:
			"basics":
				for i in ch.spells.size():
					if ch.spells[i].name == "Thunderclap":
						sh._spell_basics(i)
			"type":
				sh._ask_type("Chromatic Orb", ["acid", "cold", "fire", "lightning", "poison", "thunder"], "fire")
			"concstatus":
				sh._status_menu()
			"mark":
				sh._open_spell(ch.spells.size() - 1)
				for k in 2:
					await process_frame
				var sc: ScrollContainer = sh.scroll
				sc.scroll_vertical = int(sc.get_v_scroll_bar().max_value)
			"rider":
				for a in sh.s.attacks:
					if str(a.get("kind", "")) == "weapon":
						sh._roll_damage(a)
						break
		for i in 12:
			await process_frame
		await RenderingServer.frame_post_draw
		vp.get_texture().get_image().save_png(args[1] + "/gaps-%s.png" % spec)
		print("saved ", spec)
		vp.queue_free()
		net.role = ""
		net.fight = {}
		await process_frame
	quit()
