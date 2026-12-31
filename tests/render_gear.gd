# Renders the Gear tab and its pop-ups for a D&D Beyond character with sample items added
# (a Bag of Holding, a wand with charges, armour, weapons, things in the bag), 2x, Obsidian.
# Needs a window: godot --path app -s res://tests/render_gear.gd -- <D&D Beyond JSON> <out dir> <spec>...
# spec: page | page-folded | grid | simple | sunblade | coins | add | add-typed | item | item-attune | heavy | potion | wand-used | sheet | who | worn | worn-item
# CC_W=360 for a narrower phone (412 wide unless said).
# (While the screen is locked, run it through ~/.config/plasmallm/tools/godot-offscreen.sh.)
extends SceneTree
const K := preload("res://ui/kit.gd")
const ImportDDB := preload("res://core/import_ddb.gd")
const Sheet := preload("res://ui/sheet.gd")
const Play := preload("res://core/play.gd")
const SRD := preload("res://core/srd_items.gd")

func _initialize() -> void:
	OS.low_processor_usage_mode = false  # draw every frame: renders wait for one
	K.S = 2.0
	_run.call_deferred()

func _srd(name: String) -> Dictionary:
	for e in SRD.all():
		if e.name == name:
			return e.duplicate(true)
	return {"name": name}

func _sample(ch: Dictionary) -> void:
	var add := func(name: String, extra := {}) -> String:
		var d := _srd(name)
		d.merge(extra, true)
		return Play.add_item(ch, d)
	add.call("Quarterstaff", {"equipped": true})
	add.call("Dagger", {"equipped": true, "quantity": 2})
	add.call("Leather Armor", {"equipped": true})
	var cloak: String = add.call("Cloak of Protection", {"equipped": true})
	Play.set_attuned(ch, cloak, true)
	var wand: String = add.call("Wand of Magic Missiles", {"equipped": true})
	Play.set_charges_used(ch, wand, 2)
	add.call("Pearl of Power")
	var pack: String = add.call("Backpack")
	for n in ["Bedroll", "Rations (1 day)", "Waterskin", "Rope, hempen (50 feet)", "Tinderbox", "Torch"]:
		add.call(n, {"containerId": pack, "quantity": 5 if n == "Rations (1 day)" else (3 if n == "Torch" else 1)})
	var bag: String = add.call("Bag of Holding")
	for n in ["Potion of Greater Healing", "Clothes, fine", "Book"]:
		add.call(n, {"containerId": bag})
	ch.currency = {"pp": 3, "gp": 172, "ep": 0, "sp": 45, "cp": 12}

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var raw = JSON.parse_string(FileAccess.get_file_as_string(args[0]))
	for spec in args.slice(2):
		var ch: Dictionary = JSON.parse_string(JSON.stringify(ImportDDB.convert(raw)))
		ch["display"] = {"theme": "obsidian"}
		_sample(ch)
		if spec == "heavy":
			ch.gearRules = {"encumbrance": "variant", "coinWeight": true}
			Play.add_item(ch, _srd("Chain Mail"))
		if spec == "grid":  # the Grid view (the user's idea, 2026-12-13)
			ch["display"]["gearView"] = "grid"
		if spec == "simple":  # the Simple view: the plain rows (the user, 2026-12-13)
			ch["display"]["gearView"] = "simple"
		if spec == "sunblade":  # the List with a long tag: it ends in "…" on a phone
			ch.items = []
			for n in ["Sun Blade", "Boots of Speed", "Flame Tongue"]:
				var sb := _srd(n)
				sb["equipped"] = true
				Play.add_item(ch, sb)
		if spec == "page-folded":
			ch.display["gearFolded"] = {"carried": true}
		if spec in ["worn", "worn-item"]:  # the house rule "Worn counts as attuned" (2026-12-31)
			for n in ["Ring of Protection", "Amulet of Health", "Gauntlets of Ogre Power"]:
				Play.add_item(ch, _srd(n).merged({"equipped": true}, true))
			Play.set_worn_rule(ch, true)
		var vp := SubViewport.new()
		vp.size = Vector2i(int(float(OS.get_environment("CC_W") if OS.get_environment("CC_W") != "" else "412") * K.S), int(915 * K.S))
		vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		root.add_child(vp)
		var sh = Sheet.new()
		sh.tab = "Sheet" if spec in ["sheet", "who"] else "Gear"
		sh.setup(ch)
		sh.size = Vector2(vp.size)
		vp.add_child(sh)
		for i in 4:
			await process_frame
		match spec:
			"coins": sh._coins_pop()
			"who": sh._who_card()  # the header's line in full (the user's pick D, 2026-12-13)
			"add": sh._add_pop()
			"add-typed":
				sh._add_pop()
				sh._add.name = "long"
				sh._pop_redraw()
			"potion", "wand-used":
				for it in ch.items:
					if it.name == ("Potion of Greater Healing" if spec == "potion" else "Wand of Magic Missiles"):
						sh._item_pop(str(it.id))
				if spec == "wand-used":
					sh._item_spend = 2
					sh._use_item(false)
			"worn-item":
				sh._item_pop(str(ch.items.filter(func(x): return x.name == "Amulet of Health")[0].id))
			"item", "item-attune":
				for it in ch.items:
					if it.name == ("Wand of Magic Missiles" if spec == "item" else "Pearl of Power"):
						sh._item_pop(str(it.id))
		for i in 12:
			await process_frame
		await RenderingServer.frame_post_draw
		vp.get_texture().get_image().save_png(args[1] + "/%s.png" % spec)
		vp.queue_free()
		await process_frame
	quit()
