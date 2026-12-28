# Renders app screens with the sample character to mockups/shots/app/<name>.png, at 2x.
# Needs a window (not --headless): godot --path app -s res://tests/render_shots.gd [-- name ...]
# Names: <theme>[:<tab>][:breakdown|:rest|:theme|:roll][:pages], e.g. walnut, obsidian:Spells, journal:breakdown
# ":pages" saves the whole tab as phone screens, scrolled one after another (<name>-1.png, -2.png…).
# CC_SHOT_CHAR: another character file (ours or D&D Beyond's JSON); CC_SHOT_OUT: another folder.
extends SceneTree

const K := preload("res://ui/kit.gd")
const Sheet := preload("res://ui/sheet.gd")
const ImportDDB := preload("res://core/import_ddb.gd")

const W := 412
const H := 915

func _initialize() -> void:
	load("res://tests/roll_tap.gd").on(self)  # the roll box's Roll, pressed
	OS.low_processor_usage_mode = false  # draw every frame: renders wait for one
	K.S = 2.0
	_run.call_deferred()

func _run() -> void:
	var root_dir := ProjectSettings.globalize_path("res://").path_join("..")
	var out_dir := OS.get_environment("CC_SHOT_OUT").path_join("") if OS.get_environment("CC_SHOT_OUT") != "" else root_dir.path_join("mockups/shots/app/")
	DirAccess.make_dir_recursive_absolute(out_dir)
	var char_file := OS.get_environment("CC_SHOT_CHAR") if OS.get_environment("CC_SHOT_CHAR") != "" else root_dir.path_join("samples/ddb-100000001.json")
	var raw = JSON.parse_string(FileAccess.get_file_as_string(char_file))
	var names := OS.get_cmdline_user_args()
	if names.is_empty():
		names = ["obsidian", "walnut", "hearthstone", "journal", "vellum"]
	seed(4)
	for name in names:
		if name.begins_with("roster"):
			await _roster(name, out_dir, raw)
			continue
		var bits: PackedStringArray = name.split(":")
		var ch: Dictionary = raw.duplicate(true) if raw is Dictionary and raw.get("format") == "dndv-character" else ImportDDB.convert(raw)
		ch = JSON.parse_string(JSON.stringify(ch))
		ch["display"] = {"theme": bits[0]}
		var vp := SubViewport.new()
		vp.size = Vector2i(int(W * K.S), int(H * K.S))
		vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		root.add_child(vp)
		var sh: Control = Sheet.new().setup(ch)
		sh.size = Vector2(vp.size)
		vp.add_child(sh)
		await process_frame
		for b in bits.slice(1):
			match b:
				"pages": pass
				"breakdown": sh._breakdown("Armor class", str(sh.s.armorClass.total), sh.s.armorClass.parts)
				"ability": sh._ability_breakdown("cha")
				"rest": sh._rest_menu()
				"theme": sh._menu()
				"roll": sh._roll_attack(sh.s.attacks[0])
				_: sh._go(b)
			await process_frame
		for i in 8:
			await process_frame
		await RenderingServer.frame_post_draw
		var file := name.replace(":", "-").replace("-pages", "")
		if not ("pages" in bits):
			vp.get_texture().get_image().save_png(out_dir + file + ".png")
		else:
			# One phone screen at a time, each overlapping the last by an eighth.
			var page := 1
			while true:
				vp.get_texture().get_image().save_png(out_dir + "%s-%d.png" % [file, page])
				var sc: ScrollContainer = sh.scroll
				var bar := sc.get_v_scroll_bar()
				var step := int(sc.size.y * 0.875)
				if sc.scroll_vertical + sc.size.y >= bar.max_value - 2 or page >= 12:
					break
				sc.scroll_vertical += step
				page += 1
				await create_timer(2.0).timeout  # the Ask pill slides back up once scrolling stops
				await RenderingServer.frame_post_draw
		print("saved ", name)
		vp.queue_free()
		await process_frame
	quit()

# The real character list, from a temporary folder holding the sample.
func _roster(name: String, out_dir: String, raw) -> void:
	var tmp := OS.get_cache_dir().path_join("dndv-shots-%d" % Time.get_ticks_usec())
	var st = load("res://core/storage.gd").new(tmp)
	st.save(ImportDDB.convert(raw))
	var vp := SubViewport.new()
	vp.size = Vector2i(int(W * K.S), int(H * K.S))
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var r: Control = load("res://ui/roster.gd").new().setup(st)
	r.size = Vector2(vp.size)
	vp.add_child(r)
	await process_frame
	if name.ends_with(":add") or name.ends_with(":addplain"):
		r.show_add()
		if name.ends_with(":add"):
			r._say("That isn't a D&D Beyond character link. It looks like dndbeyond.com/characters/12345678.", true)
	for i in 8:
		await process_frame
	await RenderingServer.frame_post_draw
	vp.get_texture().get_image().save_png(out_dir + name.replace(":", "-") + ".png")
	print("saved ", name)
	vp.queue_free()
	for f in DirAccess.get_files_at(tmp):
		DirAccess.remove_absolute(tmp.path_join(f))
	DirAccess.remove_absolute(tmp)
	await process_frame
