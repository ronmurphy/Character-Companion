# Renders the status row and its sheets (phone size, 2x, Obsidian) for a D&D Beyond character.
# Needs a window: godot --path app -s res://tests/render_status.gd -- <D&D Beyond JSON> <out dir> <spec>...
# spec: row (Inspiration, Hex, Poisoned, advantage on the next roll) | menu (the Status sheet)
# | many (all 18) | cond (Poisoned's sheet) | roll (an attack with advantage) | conc (the check after 9 damage) | taps (three − taps, then the check) | empty (nothing on)
extends SceneTree
const K := preload("res://ui/kit.gd")
const ImportDDB := preload("res://core/import_ddb.gd")
const Sheet := preload("res://ui/sheet.gd")
const Play := preload("res://core/play.gd")
func _initialize() -> void:
	load("res://tests/roll_tap.gd").on(self)  # the roll box's Roll, pressed
	OS.low_processor_usage_mode = false  # draw every frame: renders wait for one
	K.S = 2.0
	_run.call_deferred()
# A Flame Tongue (lit), Boots of Speed and Wings of Flying (off), and a giant's Strength and Heroism drunk.
static func give_items(ch: Dictionary) -> void:
	var SRD = load("res://core/srd_items.gd")
	var IP = load("res://core/item_play.gd")
	var y: String = IP.year_of(ch)
	for it in ch.get("items", []):
		it["attuned"] = false
	var ids := []
	for n in ["Flame Tongue (Longsword)" if y == "2014" else "Flame Tongue Longsword", "Boots of Speed", "Wings of Flying", "Potion of Hill Giant Strength" if y == "2014" else "Potion of Giant Strength (Hill)", "Potion of Heroism"]:
		var d: Dictionary = SRD.find(n, y)
		if d.is_empty():
			d = SRD.find("Potion of Giant Strength", y)
			d["name"] = n
		d["equipped"] = not n.begins_with("Potion")
		var id: String = Play.add_item(ch, d)
		if d.get("requiresAttunement", false):
			Play.set_attuned(ch, id, true)
		ids.append(id)
	IP.set_switch(ch, Play.item(ch, ids[0]), true)
	IP.drink(ch, Play.item(ch, ids[3]))
	IP.drink(ch, Play.item(ch, ids[4]))
	Play.give_temp(ch, 10)

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var raw = JSON.parse_string(FileAccess.get_file_as_string(args[0]))
	for spec in args.slice(2):
		var ch: Dictionary = JSON.parse_string(JSON.stringify(ImportDDB.convert(raw)))
		ch["display"] = {"theme": "obsidian"}
		if spec != "empty":
			Play.set_inspiration(ch, true)
			Play.concentrate(ch, "Hex")
			Play.set_condition(ch, "Poisoned", true)
			Play.set_next_roll(ch, "adv")
		if spec == "rage":  # a barbarian raging: the chip, and the Status menu's Abilities in play
			ch.classes.append({"name": "Barbarian", "level": 3})
			ch.features.append({"name": "Rage", "description": ""})
			ch.features.append({"name": "Reckless Attack", "description": ""})
			ch.resources.append({"name": "Rage", "max": 3, "used": 0, "reset": "long"})
			load("res://core/effects.gd").set_on(ch, "Rage", true)
		if spec == "itemtime":  # items whose time is used up: the boots' last 4 minutes and none, the wings' wait
			give_items(ch)
			var IP = load("res://core/item_play.gd")
			var at := {}
			for it in ch.items:
				at[str(it.name)] = str(it.get("id", ""))
			IP._time(ch, at["Boots of Speed"], 600 if OS.get_environment("SPENT") != "" else 360)
			IP._put(ch, IP.all_on(ch) + [{"key": "wait:" + at["Wings of Flying"], "kind": "wait", "id": at["Wings of Flying"], "name": "Wings of Flying (folded)", "fam": "Wings of Flying",
				"at": int(Time.get_unix_time_from_system()), "fight": "", "round": 0, "rounds": 0, "hours": 9.0, "e": {"text": "Used: it can't be used again until this is over."}}])
		if spec in ["items", "itemrow"]:  # items in play (core/item_play.gd): a lit Flame Tongue, boots off, two potions drunk
			give_items(ch)
		if spec == "steed":  # Find Steed (core/steed.gd): a warhorse, ridden; its card
			var Sd = load("res://core/steed.gd")
			Sd.start(ch, Sd.make(ch, "warhorse", "Celestial", 2, 5), "sd1")
			Sd.ride(ch, true)
		if spec == "spells":  # spells on you (data/in_app.json "buff"): Sela's Bless and Aid, your own Shield of Faith
			var IP = load("res://core/item_play.gd")
			Play.end_concentration(ch)
			Play.concentrate(ch, "Shield of Faith")
			IP.add_spell(ch, {"name": "Bless", "level": 1, "by": "Sela", "from": "dev-sela", "conc": "Bless", "rounds": 10})
			IP.add_spell(ch, {"name": "Aid", "level": 2, "by": "Sela", "from": "dev-sela", "hp": 5, "hours": 8.0})
			IP.add_spell(ch, {"name": "Shield of Faith", "level": 1, "from": "", "conc": "Shield of Faith", "hours": 0.17})
		if spec == "many":  # all 18 at once: two rows of 9
			for c in Play.CONDITIONS:
				Play.set_condition(ch, c, true)
			Play.set_exhaustion(ch, 2)
			Play.concentrate(ch, "Hex")  # Incapacitated ended it
		var vp := SubViewport.new()
		vp.size = Vector2i(int(int(OS.get_environment("W") if OS.get_environment("W") != "" else "412") * K.S), int(915 * K.S))
		vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		root.add_child(vp)
		var sh = Sheet.new()
		sh.setup(ch)
		sh.size = Vector2(vp.size)
		vp.add_child(sh)
		for i in 4:
			await process_frame
		match spec:
			"menu", "rage", "items", "itemtime", "spells": sh._status_menu()
			"steed": sh.steed_info()
			"cond": sh._cond_info("Poisoned")
			"roll":
				Play.set_condition(ch, "Poisoned", false)
				sh._roll_attack(sh.s.attacks[0])
			"conc":
				sh._conc_dmg = 9
				sh._conc_ask()
			"taps":  # three − taps, then the wait: the check must come up (the sheet rebuilds on each tap)
				for k in 3:
					sh._hp_step(-1)
					await process_frame
				await create_timer(3.0).timeout
		for i in 10:
			await process_frame
		await RenderingServer.frame_post_draw
		vp.get_texture().get_image().save_png(args[1] + "/status-%s.png" % spec)
		vp.queue_free()
		await process_frame
	quit()
