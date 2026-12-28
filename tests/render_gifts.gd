# Pictures of what species' traits and feats do in play (core/gifts.gd): a goliath's question after a hit,
# Savage Attacker's two rolls, the bonus actions (Adrenaline Rush, Large Form), the DM's cards (Hill's
# Tumble, Storm's Thunder).
# godot-offscreen.sh 412x915 env HOME=/tmp/x … godot --path . -s res://tests/render_gifts.gd -- OUT_DIR ask|roll|bonus|dm [theme]
extends SceneTree

const Check := preload("res://tests/mastery_check.gd")
const Themes := preload("res://ui/themes.gd")

func _initialize() -> void:
	load("res://tests/roll_tap.gd").on(self)  # the roll box's Roll, pressed
	var a := OS.get_cmdline_user_args()
	var th: String = a[2] if a.size() > 2 else "obsidian"
	var net = load("res://core/table_net.gd").get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.save_cb = func(): pass
	var ck = Check.new()
	var gs: Dictionary = Check.weapon("Greatsword", "2d6", "Slashing", ["Heavy", "Two-Handed"])
	var fe := [{"name": "Savage Attacker", "kind": "feat"}, {"name": "Fire's Burn", "kind": "species"}, {"name": "Adrenaline Rush", "kind": "species"}, {"name": "Large Form", "kind": "species"}]
	var me: Dictionary = Check.hero("Fighter", 5, [gs], "2024", {"features": fe, "resources": [{"name": "Fire's Burn", "max": 3, "used": 0, "reset": "long"},
		{"name": "Adrenaline Rush", "max": 3, "used": 0, "reset": "short"}, {"name": "Large Form", "max": 1, "used": 0, "reset": "long"}]})
	me["display"] = {"theme": th}
	ck.table_of(net, me)
	net.lock_off = true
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
	ui.active = a[1] == "bonus"
	for i in 30:
		await process_frame
	match a[1]:
		"ask":
			sh._gift_wait = [{"name": "Greatsword", "crit": false, "ms": Time.get_ticks_msec(), "seen": [], "tg": net.my_target().duplicate()}]
			net._log_merge({"id": "c2", "k": "hit", "from": "Greatsword (Eri)", "to": "Goblin", "by_dev": net.device_id(), "miss": false, "down": false, "undone": false, "dmg": 9, "taken": 9})
			sh._verdict("_gift_wait")
		"roll":
			net.role = ""
			seed(11)
			sh._roll_damage(ck.atk(me, "Greatsword"))
			for i in 30:
				await process_frame
			ck.tap(ck_up(ck, "Not now"))
		"bonus":
			ui._bonus_list()
		"dm":
			sh.queue_free()
			net.role = "host"
			net._dm = ""
			var HC = load("res://ui/hit_card.gd")
			for g in net.table_tokens():
				if g.has("art"):
					g.merge({"hp": 7, "hp_max": 7, "ac": 13, "ed": "2024"}, true)
			HC.player_attack(self, Themes.get_theme(th), {"who": "Eri", "from_id": "eri", "to_id": "g1", "attack": "Hill's Tumble", "dmg": 0, "type": "", "mastery": {"p": "Tumble"}}, net)
			HC.react(self, Themes.get_theme(th), {"id": "r1", "who": "Eri", "name": "Storm's Thunder", "effect": "rebuke", "dmg": 5, "type": "thunder", "dc": 0, "save": "", "target": "Grik", "target_id": "g2",
				"lines": ["→ Grik · no save", "5 thunder · 1d8 (5)"]}, net)
	for i in 200 if a[1] == "roll" else 60:  # (the dice lie still first)
		await process_frame
	root.get_texture().get_image().save_png(a[0].path_join("gifts-%s.png" % a[1]))
	quit()

func ck_up(ck, text: String) -> Control:
	var find := func(n: Node, f: Callable):
		if n is Label and str(n.text) == text and n.is_visible_in_tree():
			return n
		for c in n.get_children():
			var got = f.call(c, f)
			if got != null:
				return got
		return null
	var l = find.call(root, find)
	return ck._up(l) if l != null else null
