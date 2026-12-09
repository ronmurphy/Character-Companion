# Renders the hit cards over the phone sheet (Obsidian, 2x): the red card with the gold reaction
# card, and the DM's card for a reaction. Needs a window (godot-offscreen.sh 830x1840):
# godot --path . -s res://tests/render_hit.gd -- <D&D Beyond JSON> <out dir>
extends SceneTree
const K := preload("res://ui/kit.gd")
const ImportDDB := preload("res://core/import_ddb.gd")
const Sheet := preload("res://ui/sheet.gd")
const TableNet := preload("res://core/table_net.gd")
const HitCard := preload("res://ui/hit_card.gd")
func _initialize() -> void:
	OS.low_processor_usage_mode = false  # draw every frame: renders wait for one
	pass  # the window stretches 412 × 915 to 2x
	_run.call_deferred()
func _shot(path: String) -> void:
	for i in 8:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(path)
func _run() -> void:
	var args := OS.get_cmdline_user_args()
	get_root().size = Vector2i(824, 1830)
	var ch: Dictionary = JSON.parse_string(JSON.stringify(ImportDDB.convert(JSON.parse_string(FileAccess.get_file_as_string(args[0])))))
	ch["display"] = {"theme": "obsidian"}
	ch.spellSlots.pact["used"] = 0
	var sh = Sheet.new().setup(ch)
	root.add_child(sh)
	var net = TableNet.get_net(self)
	net.ch = ch
	await process_frame
	net.take_hit({"id": "h1", "from": "Goblin 1", "art": "goblin", "attack": "Scimitar", "dmg": 5, "type": "slashing", "roll": 19, "ac": 17})
	await _shot(args[1].path_join("hit-player.png"))
	for c in root.get_node("HitCards/Box").get_children():
		c.free()
	var t: Dictionary = load("res://ui/themes.gd").get_theme("obsidian")
	# The goblin on the table's map: the app rolls its save, a green check on that button (2026-12-09).
	net.shared_file = "render-map.jpg"
	ch["maps"] = [{"map": "user://render-map.jpg", "tokens": [{"id": "g1", "name": "Goblin 1", "art": "goblin", "c": 3, "r": 3}]}]
	seed(7)
	HitCard.react(self, t, {"who": "Tamsin Vale", "name": "Hellish Rebuke", "effect": "rebuke", "dmg": 11, "type": "fire", "dc": 13, "save": "Dexterity", "target": "Goblin 1", "target_id": "g1", "lines": ["→ Goblin 1 · DC 13 Dexterity save", "11 fire · 3d10 (4, 2, 5) · half on a save"]}, net)
	HitCard.react(self, t, {"who": "Tamsin Vale", "name": "Shield", "effect": "shield", "misses": true, "lines": ["AC 17 → 22 · Goblin 1 rolled 19: it misses"]}, null)
	await _shot(args[1].path_join("hit-dm.png"))
	quit()
