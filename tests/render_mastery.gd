# Pictures of 2024's Weapon Mastery (core/mastery.gd): the tags on the sheet's attacks, the window
# (a level 9 Fighter's swaps), the DM's card for a toppling and a pushing hit, Cleave's question, Nick.
# godot-offscreen.sh 412x915 env HOME=/tmp/x … godot --path . -s res://tests/render_mastery.gd -- OUT_DIR sheet|window|dm|cleave|nick [theme]
extends SceneTree

const Check := preload("res://tests/mastery_check.gd")
const Themes := preload("res://ui/themes.gd")
const M := preload("res://core/mastery.gd")

func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	var th: String = a[2] if a.size() > 2 else "obsidian"
	var net = load("res://core/table_net.gd").get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.save_cb = func(): pass
	var ck = Check.new()
	var W := Check.weapon
	var ls: Dictionary = W.call("Longsword", "1d8", "Slashing", ["Versatile"], {"versatile": "1d10"})
	var kit := [ls, W.call("Greataxe", "1d12", "Slashing", ["Heavy", "Two-Handed"]), W.call("Longbow", "1d8", "Piercing", ["Ammunition"], {"attack": "ranged", "range": 150, "longRange": 600}),
		W.call("Maul", "2d6", "Bludgeoning", ["Heavy", "Two-Handed"])]
	if a[1] == "nick":
		kit = [W.call("Shortsword", "1d6", "Piercing", ["Finesse", "Light"]), W.call("Dagger", "1d4", "Piercing", ["Finesse", "Light"])]
	var me: Dictionary = Check.hero("Rogue" if a[1] == "nick" else "Fighter", 9 if a[1] == "window" else 3, kit)
	me["display"] = {"theme": th}
	ck.table_of(net, me)
	var bg := ColorRect.new()
	bg.color = Themes.get_theme(th).bg.fill
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(bg)
	var sh = load("res://ui/sheet.gd").new().setup(me)
	sh.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(sh)
	sh.rebuild()
	var ui = load("res://ui/turn_ui.gd").new()
	root.add_child(ui)
	ui.net = net
	ui.set_character(me, th)
	ui.active = a[1] == "nick"
	for i in 30:
		await process_frame
	match a[1]:
		"sheet":
			var tag = sh.find_child("MastTag", true, false)
			var sc = tag
			while sc != null and not (sc is ScrollContainer):
				sc = sc.get_parent()
			if sc != null:
				sc.scroll_vertical = int(tag.global_position.y - 330)
		"window":
			load("res://ui/mastery.gd").ask(self, Themes.get_theme(th), me, "Maul")
		"cleave":
			sh._cleave_wait = [{"name": "Greataxe", "a": ck.atk(me, "Greataxe"), "ms": Time.get_ticks_msec(), "seen": [], "tg": net.my_target().duplicate()}]
			net._log_merge({"id": "c2", "k": "hit", "from": "Greataxe (Eri)", "to": "Goblin", "by_dev": net.device_id(), "miss": false, "down": false, "undone": false, "taken": 6})
			sh._verdict("_cleave_wait")
		"nick":
			net.my_turn()["light_swung"] = true
			net.my_turn()["attacks"] = 1
			ui._bonus_list()
		"dm":
			sh.queue_free()
			net.role = "host"
			net._dm = ""
			var HC = load("res://ui/hit_card.gd")
			for g in net.table_tokens():
				if g.has("art"):
					g.merge({"hp": 7, "hp_max": 7, "ac": 13, "ed": "2024"}, true)
			seed(4)
			HC.player_attack(self, Themes.get_theme(th), {"who": "Eri", "from_id": "eri", "to_id": "g1", "attack": "Maul", "dmg": 5, "type": "bludgeoning", "roll": 18, "mastery": {"p": "Topple", "mod": 3, "dc": 17}}, net)
			HC.player_attack(self, Themes.get_theme(th), {"who": "Holt", "from_id": "eri", "to_id": "g3", "attack": "Warhammer", "dmg": 4, "type": "bludgeoning", "roll": 16, "mastery": {"p": "Push", "mod": 3, "dc": 13}}, net)
			HC.player_attack(self, Themes.get_theme(th), {"who": "Kas", "from_id": "eri", "to_id": "g2", "attack": "Greatsword", "dmg": 9, "type": "slashing", "roll": 8, "mastery": {"p": "Graze", "mod": 3, "dc": 13}}, net)
	for i in 40:
		await process_frame
	root.get_texture().get_image().save_png(a[0].path_join("mastery-%s.png" % a[1]))
	quit()
