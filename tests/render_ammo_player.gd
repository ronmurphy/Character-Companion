# Renders a player's arrows counted from their Gear (core/ammo.gd; the user, 2026-12-19: the counter
# "needs to also count for the players if the DM has the option enabled"), on a phone held upright:
# Attack with… with "19 arrows" on the bow's chip, the first shot's "how many arrows?", and a shot's
# "18 arrows left". Needs a window (godot-offscreen.sh, HOME in /tmp):
# godot --path app -s res://tests/render_ammo_player.gd -- <out dir>   (CC_TABLE_CFG set)
extends SceneTree
const K := preload("res://ui/kit.gd")
const Sheet := preload("res://ui/sheet.gd")
const Fight := preload("res://core/fight.gd")

func _initialize() -> void:
	load("res://tests/roll_tap.gd").on(self)  # the roll box's Roll, pressed
	OS.low_processor_usage_mode = false
	K.S = 2.0
	_run.call_deferred()

func _frames(n := 4) -> void:
	for i in n:
		await process_frame

static func ranger(arrows: int) -> Dictionary:
	var items := [{"id": "lb", "name": "Longbow", "quantity": 1, "equipped": true, "weight": 2, "weapon": {"category": "martial", "attack": "ranged", "baseType": "Longbow",
			"damage": "1d8", "damageType": "Piercing", "properties": ["Ammunition", "Heavy", "Two-Handed"], "range": 150, "longRange": 600}},
		{"id": "ss", "name": "Shortsword", "quantity": 1, "equipped": true, "weight": 2, "weapon": {"category": "martial", "attack": "melee", "baseType": "Shortsword",
			"damage": "1d6", "damageType": "Piercing", "properties": ["Finesse", "Light"]}}]
	if arrows >= 0:
		items.append({"id": "ar", "name": "Arrows", "quantity": arrows, "weight": 0.05, "type": "Ammunition"})
	return {"id": "rg", "format": "dndv-character", "meta": {"rules": "2014"}, "identity": {"name": "Ann Brightwater", "race": "Wood Elf"},
		"classes": [{"name": "Ranger", "level": 3, "hitDie": 10}], "abilities": {"str": {"base": 10}, "dex": {"base": 17}, "con": {"base": 14}, "int": {"base": 10}, "wis": {"base": 14}, "cha": {"base": 8}},
		"hp": {"base": 28}, "spells": [], "features": [], "state": {}, "items": items, "display": {"theme": "obsidian"}}

func _run() -> void:
	var out: String = OS.get_cmdline_user_args()[0]
	DirAccess.make_dir_recursive_absolute(out)
	var sz := Vector2i(412, 915)
	for spec in ["list", "ask", "shot"]:
		var ch := ranger(-1 if spec == "ask" else 19)
		var vp := SubViewport.new()
		vp.size = Vector2i(int(sz.x * K.S), int(sz.y * K.S))
		vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		root.add_child(vp)
		root.size = vp.size
		var net = load("res://core/table_net.gd").get_net(self)
		net.process_mode = Node.PROCESS_MODE_DISABLED
		net.role = "guest"
		net._dm = "dmdev"
		net.ch = ch
		net.house = {"potion": "bonus", "rules": "own", "ammo": "on"}  # the DM's rule, from the host
		var sh = Sheet.new().setup(ch)
		vp.add_child(sh)
		sh.size = Vector2(vp.size)
		var f := Fight.start([{"id": "a", "name": "Ann Brightwater", "owner": net.device_id()}, {"id": "b", "name": "Goblin", "art": "goblin"}], net.device_id())
		Fight.set_init(f, "a", 18, 14)
		Fight.set_init(f, "b", 5, 5)
		Fight.next(f)
		net.fight = f
		net.turn = {}
		var ui = load("res://ui/turn_ui.gd").new()
		vp.add_child(ui)
		ui.size = Vector2(vp.size)
		ui.set_character(ch, "obsidian")
		ui.active = true
		ui.net = net
		await _frames(4)
		var bow: Dictionary = sh.s.attacks.filter(func(x): return str(x.name) == "Longbow")[0]
		if spec == "list":
			ui._attack_list()
		elif spec == "ask":
			sh._roll_attack(bow)
		else:
			sh._roll_attack(bow)
		await _frames(10)
		await RenderingServer.frame_post_draw
		vp.get_texture().get_image().save_png(out.path_join("ammo-player-%s.png" % spec))
		print("wrote ", out.path_join("ammo-player-%s.png" % spec))
		for c in root.get_children():
			if c != net and c != vp and c is Control:
				c.queue_free()  # a question or toast put on the root
		vp.queue_free()
		await _frames(2)
	net_stop()
	quit(0)

func net_stop() -> void:
	var net = load("res://core/table_net.gd").get_net(self)
	net.peers.clear()
	net.stop()
