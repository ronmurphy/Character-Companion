# Cover as built (core/cover.gd): the monster's card, the DM's hit card, the player's target list and
# save card, the table's rule.
# godot-offscreen.sh 1200x800 env HOME=/tmp/x … godot --path . -s res://tests/render_cover.gd -- OUT_DIR card|hit|pick|save|rule
extends SceneTree

const TableNet := preload("res://core/table_net.gd")
const Monsters := preload("res://core/monsters.gd")
const MapView := preload("res://ui/map_view.gd")
const Themes := preload("res://ui/themes.gd")

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var out: String = args[0]
	var shot: String = args[1]
	var img := Image.create(1600, 1000, false, Image.FORMAT_RGB8)
	for y in 1000:
		for x in 1600:
			var s := 0.30 + 0.03 * float((x / 50 + y / 50) % 2) + 0.015 * float((x * 7 + y * 13) % 5) / 5.0
			img.set_pixel(x, y, Color(s * 0.95, s * 0.9, s * 0.8))
	img.save_png(out.path_join("m.png"))
	var th: Dictionary = Themes.get_theme("obsidian")
	var me := {"identity": {"name": "Holt"}, "classes": [{"name": "Fighter", "level": 5}], "abilities": {"dex": {"base": 14}, "con": {"base": 14}}, "hp": {"base": 40},
		"state": {}, "display": {"theme": "obsidian"}}
	var gob := {"id": "g1", "name": "Snig", "art": "goblin", "hp": 7, "hp_max": 7, "ac": 15, "target": "holt", "c": 10, "r": 8}
	var grik := {"id": "g2", "name": "Grik", "art": "goblin", "hp": 7, "hp_max": 7, "ac": 15, "c": 12, "r": 8}
	var orc := {"id": "o1", "name": "Orc", "art": "orc", "hp": 15, "hp_max": 15, "ac": 13, "c": 13, "r": 11}
	var holt := {"id": "holt", "name": "Holt", "owner": "dev1", "target": "g1", "color": "#4f9fd0", "c": 15, "r": 8}
	var rec := {"map": out.path_join("m.png"), "table": true, "grid": {"across": 32, "down": 20}, "tokens": [gob, grik, orc, holt]}
	var net = TableNet.get_net(self)
	net.ch = {"id": "dm", "identity": {"name": "DM"}, "maps": [rec], "display": {"theme": "obsidian"}}
	net.shared_file = "m.png"
	net.role = "guest"
	net._dm = net.device_id()
	net.sheets["dev1"] = me
	await process_frame
	var bg := ColorRect.new()
	bg.color = th.bg.fill
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(bg)
	if shot in ["pick", "save"]:
		holt.erase("owner")
		holt["me"] = true
		net._dm = "someone"
		net.ch["display"] = me.display
	var mv = null
	if shot != "save":
		mv = MapView.new().setup(net.ch, th)
		mv.set_anchors_preset(Control.PRESET_FULL_RECT)
		root.add_child(mv)
	for i in 20:
		await process_frame
	match shot:
		"card":
			mv._sel = 0
			mv._show_token_bar()
			for i in 10:
				await process_frame
			var st: Dictionary = mv.card_state.get("g1", {})
			print("state ", st)
		"hit":
			load("res://ui/hit_card.gd").player_attack(self, th, {"who": "Holt", "dev": "dev1", "to_id": "g1", "attack": "Longbow", "dmg": 5, "type": "piercing", "roll": 16, "rolls": [{"t": "to hit d20 (10) + 6 = 16"}]}, net)
		"pick":
			var p = load("res://ui/target_pick.gd").new()
			p.setup(self, th, "Longbow", 80)
			root.add_child(p)
		"save":
			var a = load("res://ui/save_ask.gd").new()
			var dex := int(load("res://core/engine.gd").compute(me).saves.dex.total)
			a.setup(th, me, {"ask": true, "attack": "Fire Breath", "save_ab": "dex", "dc": 15, "cover": 2, "dmg": 24, "type": "fire", "half": true}, "dex", dex + 2)
			root.add_child(a)
		"rule":
			mv._table_menu()
	for i in 90:
		await process_frame
	root.get_texture().get_image().save_png(out.path_join("cover-%s.png" % shot))
	quit()
