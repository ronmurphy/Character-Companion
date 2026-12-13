# Renders the wizard's fill-ins (core/fill_in.gd, ui/fill_card.gd; the user's pick C + D, 2026-12-12)
# on an upright phone, for the pictures: the level-up window's "Ask the wizard" (ask), its ticked
# card after the answer (cards), the Features tab (features; a name-only feat: feat) and the chat's
# change card (chat).
# Needs a window, and its own wizard settings so nothing reaches a real wizard:
#   CC_AGENT_CFG=<dir>/agent.cfg CC_AGENT_FILES=<dir>/files godot --path app -s res://tests/render_fill_in.gd -- <D&D Beyond JSON> <out dir> [spec...]
# with agent.cfg holding [agent] kind="api" (a link that's never asked anything here);
# through ~/.config/plasmallm/tools/godot-offscreen.sh while the screen is locked.
extends SceneTree
const K := preload("res://ui/kit.gd")
const ImportDDB := preload("res://core/import_ddb.gd")
const Sheet := preload("res://ui/sheet.gd")
const LevelUpUI := preload("res://ui/level_up.gd")
const FillIn := preload("res://core/fill_in.gd")

const URL := "https://dnd5e.wikidot.com/warlock:celestial"
const SOUL := {"op": "fill_in", "kind": "feature", "name": "Radiant Soul", "group": "Warlock 6", "feature_kind": "class", "source_url": URL,
	"text": "You resist radiant damage. When a spell of yours deals radiant or fire damage, add your CHA (+3) to one of its damage rolls, against one target.",
	"modifiers": [{"type": "resistance", "subType": "radiant"}, {"type": "bonus", "subType": "spell-damage-radiant", "ability": "cha", "restriction": "one target"}, {"type": "bonus", "subType": "spell-damage-fire", "ability": "cha", "restriction": "one target"}]}
const FEY := {"op": "fill_in", "kind": "feat", "name": "Fey Touched", "group": "Feat", "source_url": "https://dnd5e.wikidot.com/feat:fey-touched",
	"text": "You learn Misty Step and one 1st-level divination or enchantment spell. Each can be cast once without a slot, back after a long rest. +1 to INT, WIS or CHA (your pick).",
	"uses": {"max": 1, "reset": "long"}, "activation": "bonus action"}

func _initialize() -> void:
	OS.low_processor_usage_mode = false
	K.S = 2.0
	_run.call_deferred()

func _shot(vp: SubViewport, path: String) -> void:
	for i in 10:
		await process_frame
	await RenderingServer.frame_post_draw
	vp.get_texture().get_image().save_png(path)

func _run() -> void:
	if OS.get_environment("CC_AGENT_CFG") == "":
		print("Set CC_AGENT_CFG (and CC_AGENT_FILES) to a folder of the render's own.")
		quit(1)
		return
	var args := OS.get_cmdline_user_args()
	var raw = JSON.parse_string(FileAccess.get_file_as_string(args[0]))
	var only := args.slice(2)
	for spec in ["ask", "cards", "features", "feat", "chat"]:
		if only.size() and not (spec in only):
			continue
		var ch: Dictionary = JSON.parse_string(JSON.stringify(ImportDDB.convert(raw)))
		ch["display"] = {"theme": "obsidian", "pictureAsked": true}
		ch.classes[0]["level"] = 5  # Warlock 5 → 6, so The Celestial has a feature to show
		ch.identity["xp"] = 14500
		ch.identity["levelAsked"] = 6
		ch["id"] = "render-fill-" + spec
		ch.features.append({"name": "Fey Touched", "source": "Feat", "kind": "feat", "description": ""})
		var vp := SubViewport.new()
		vp.size = Vector2i(int(412 * K.S), int(915 * K.S))
		vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		root.add_child(vp)
		var sh = Sheet.new().setup(ch)
		vp.add_child(sh)
		sh.size = Vector2(vp.size)
		for i in 4:
			await process_frame
		var d = sh.desk()
		d.read_page(URL, "(the page)")
		d.read_page(str(FEY.source_url), "(the page)")
		if spec in ["ask", "cards"]:
			LevelUpUI.open_level(sh, 0)
			await process_frame
			var w = sh.find_child("LevelUpWindow", true, false).get_meta("w")
			if spec == "cards":
				w.st.wz = "asking"
				w.st["wz_from"] = d._next
				w._wz_desk = d
				d.changed.connect(w._wizard_changed)
				d.asking = "levelup"
				d.propose([SOUL], "")
				w.st.wz = "done"
				w.st.wz_note = "Nothing else is new from The Celestial at 6. Your spells known go up by one: pick it on D&D Beyond or from your book."
				d.asking = ""
				w._refill()
			for i in 4:
				await process_frame
			var box: VBoxContainer = w.v
			for c in box.get_children():
				if c is Label and (c as Label).text.begins_with("NEW AT"):
					w._sc.scroll_vertical = int(c.global_position.y - box.global_position.y - 4 * K.S)
		elif spec == "feat":
			sh.tab = "Features"
			sh.rebuild()
			for i in 4:
				await process_frame
			var pill: Control = sh.find_child("FillIn_FeyTouched", true, false)
			for sc in sh.find_children("*", "ScrollContainer", true, false):
				if sc.is_ancestor_of(pill):
					sc.scroll_vertical = int(pill.global_position.y - sc.global_position.y - 560 * K.S)
		elif spec == "features":
			FillIn.put(ch, FillIn.build(ch, SOUL, d.pages))
			ch.features = ch.features.filter(func(f): return f.name != "Radiant Soul") + ch.features.filter(func(f): return f.name == "Radiant Soul")
			sh.tab = "Features"
			sh.rebuild()
			for i in 4:
				await process_frame
			for l in sh.find_children("*", "Label", true, false):
				if (l as Label).text == "Radiant Soul":
					for sc in sh.find_children("*", "ScrollContainer", true, false):
						if sc.is_ancestor_of(l):
							sc.scroll_vertical = int((l as Control).global_position.y - sc.global_position.y - 520 * K.S)
		elif spec == "chat":
			d.say("me", "Fill in my feat Fey Touched, please.")
			d.say("agent", "I read the Fey Touched page on dnd5e.wikidot.com (2014 rules). Here it is in my own words, with its free Misty Step once per long rest as a counter. Pick your +1 on the sheet's scores.")
			d.propose([FEY], "Fey Touched, filled in")
			sh._ask_open(false)
		await _shot(vp, args[1] + "/fill-%s.png" % spec)
		vp.queue_free()
		await process_frame
	quit()
