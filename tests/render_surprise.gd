# Surprise as built (core/fight.gd): the Fight! picker, the player's roll (2024) and first turn (2014,
# and a barbarian's), the conditions list, the turn order, the monster's card, the table's rule.
# godot-offscreen.sh 1200x800 env HOME=/tmp/x … godot --path . -s res://tests/render_surprise.gd -- OUT_DIR picker|roll|turn|feral|conds|order|card|rule
extends SceneTree

const TableNet := preload("res://core/table_net.gd")
const Monsters := preload("res://core/monsters.gd")
const MapView := preload("res://ui/map_view.gd")
const Fight := preload("res://core/fight.gd")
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
	var gob := {"id": "g1", "name": "Snig", "art": "goblin", "hp": 7, "hp_max": 7, "ac": 15, "target": "holt", "ed": "2014", "c": 10, "r": 8}
	var grik := {"id": "g2", "name": "Grik", "art": "goblin", "ed": "2014", "hp": 7, "hp_max": 7, "ac": 15, "c": 12, "r": 8}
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
	var player := shot in ["roll", "turn", "feral"]
	var year := "2024" if shot == "roll" else "2014"
	if player:
		holt.erase("owner")
		holt["me"] = true
		net._dm = "someone"
		for k in ["identity", "classes", "abilities", "hp", "state", "display"]:
			net.ch[k] = me[k]
		net.ch["meta"] = {"rules": year}
		if shot == "feral":
			net.ch.classes = [{"name": "Barbarian", "level": 7}]
			net.ch["features"] = [{"name": "Rage"}, {"name": "Feral Instinct"}]
	if shot != "picker" and shot != "rule":
		var toks: Array = rec.tokens
		var f := Fight.start(toks, net.device_id(), [], {}, [], Callable(), {"g1": "2014", "g2": "2014", "o1": "2014"} if not player else {"holt": year}, "group")
		if shot != "roll":
			for x in [["g1", 17], ["g2", 17], ["holt", 14], ["o1", 9]]:
				Fight.set_init(f, x[0], x[1])
			Fight.next(f)
			if player:
				Fight.next(f)
				Fight.next(f)
		net.fight = f
	var mv = MapView.new().setup(net.ch, th)
	mv.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(mv)
	for i in 20:
		await process_frame
	var tu = null
	if not shot in ["picker", "rule"]:
		tu = load("res://ui/turn_ui.gd").new()  # the turn order, as the app has it over every screen
		root.add_child(tu)
		tu.set_character(net.ch, "obsidian")
		tu.active = true
		tu.net = net
		for i in 20:
			await process_frame
	match shot:
		"picker":
			var p = load("res://ui/fight_pick.gd").open(mv)
			await process_frame
			p._whole_map()
			p.surprised = "party"
			p._build_bar()
		"card":
			mv._sel = 0
			mv._show_token_bar()
		"conds":
			tu.cond_pop("holt")
		"rule":
			load("res://ui/house_rules.gd").open(self, th, net)
	for i in 60:
		await process_frame
	root.get_texture().get_image().save_png(out.path_join("surprise-%s.png" % shot))
	quit()
