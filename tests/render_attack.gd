# Pictures of the attack effects (ui/fx/attack_fx.gd) on the map beside the sheet, each frozen at
# its moment: the shots (Flame Arrows' hit, a miss off course, a dodge, Magic Missile, a crossbow
# bolt, a thrown handaxe, a sling stone) and the swings (sword, axe, club, staff, spear, a missed
# swing, claws, bite).
#   MAP=the map picture ~/.config/plasmallm/tools/godot-offscreen.sh 1600x1000 --path app -s res://tests/render_attack.gd -- SAMPLE OUTDIR
extends SceneTree

const K := preload("res://ui/kit.gd")
const ImportDDB := preload("res://core/import_ddb.gd")
const AttackFx := preload("res://ui/fx/attack_fx.gd")

func _initialize() -> void:
	OS.low_processor_usage_mode = false
	K.S = 1.0
	_run.call_deferred()

func frames(n := 4) -> void:
	for k in n:
		await process_frame

func _tok(id: String, name: String, c: int, r: int, monster := "", owner := "", color := "") -> Dictionary:
	var tk := {"id": id, "name": name, "c": c, "r": r}
	if monster != "":
		tk["art"] = monster
		tk["hp"] = 7
	if owner != "":
		tk["owner"] = owner
		tk["color"] = color
	return tk

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var ch: Dictionary = JSON.parse_string(JSON.stringify(ImportDDB.convert(JSON.parse_string(FileAccess.get_file_as_string(args[0])))))
	ch["display"] = {"theme": "obsidian"}
	var out: String = args[1]
	var map := OS.get_environment("MAP")
	var net = load("res://core/table_net.gd").get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.ch = ch
	net.role = "guest"
	net.table_name = "Morrow's table"
	net.shared_file = map.get_file()
	var t: Dictionary = load("res://ui/themes.gd").get_theme("obsidian")
	# [name, the attacker, its target, the line, the moment (in its flight or swing: seconds)]
	var sets := {
		"shots": [
			[_tok("a1", "Gwark", 1, 1, "", "y", "#4fb36b"), _tok("b1", "Goblin", 8, 1, "goblin"), {"attack": "Longbow", "type": "piercing", "glow": "fire", "how": "hit"}, 0.78],
			[_tok("a2", "Gwark", 1, 4, "", "y", "#4fb36b"), _tok("b2", "Goblin", 8, 4, "goblin"), {"attack": "Longbow", "type": "piercing", "how": "miss"}, 1.0],
			[_tok("a3", "Kheldar", 1, 7, "", "x", "#d94f4f"), _tok("b3", "Goblin", 8, 7, "goblin"), {"attack": "Sacred Flame", "type": "radiant", "how": "save", "spell": true}, 0.95],
			[_tok("a4", "Sela", 10, 4, "", "z", "#4f8fd9"), _tok("b4", "Goblin", 15, 2, "goblin"), {"attack": "Magic Missile", "type": "force", "how": "hit", "spell": true}, 0.7],
			[_tok("a5", "Goblin", 10, 1, "goblin"), _tok("b5", "Eri", 15, 0, "", "w", "#e07bb5"), {"attack": "Shortbow", "type": "piercing", "how": "hit"}, 1.05],
			[_tok("a6", "Gwark", 10, 7, "", "y", "#4fb36b"), _tok("b6", "Goblin", 15, 7, "goblin"), {"attack": "Handaxe", "type": "slashing", "how": "hit"}, 0.6],
			[_tok("a7", "Goblin", 10, 9, "goblin"), _tok("b7", "Eri", 15, 9, "", "w", "#e07bb5"), {"attack": "Sling", "type": "bludgeoning", "how": "hit"}, 0.55],
		],
		# The spells' own looks (the user's pick D, 2026-12-13): beams, rays, bolts, and their bursts on a hit.
		"spells": [
			[_tok("a1", "Sela", 1, 1, "", "z", "#4f8fd9"), _tok("b1", "Goblin", 7, 1, "goblin"), {"attack": "Fire Bolt", "type": "fire", "how": "hit", "spell": true}, 0.65],
			[_tok("a2", "Sela", 1, 3, "", "z", "#4f8fd9"), _tok("b2", "Goblin", 7, 3, "goblin"), {"attack": "Fire Bolt", "type": "fire", "how": "hit", "spell": true}, 1.45],
			[_tok("a3", "Morrow", 1, 5, "", "q", "#9b6bd9"), _tok("b3", "Orc", 7, 5, "orc"), {"attack": "Eldritch Blast", "type": "force", "how": "hit", "spell": true}, 1.5],
			[_tok("a4", "Sela", 1, 7, "", "z", "#4f8fd9"), _tok("b4", "Orc", 7, 7, "orc"), {"attack": "Ray of Frost", "type": "cold", "how": "hit", "spell": true}, 1.6],
			[_tok("a5", "Kheldar", 1, 9, "", "x", "#d94f4f"), _tok("b5", "Goblin", 7, 9, "goblin"), {"attack": "Guiding Bolt", "type": "radiant", "how": "hit", "spell": true}, 1.5],
			[_tok("a6", "Morrow", 9, 1, "", "q", "#9b6bd9"), _tok("b6", "Goblin", 15, 1, "goblin"), {"attack": "Chill Touch", "type": "necrotic", "how": "hit", "spell": true}, 1.45],
			[_tok("a7", "Sela", 9, 3, "", "z", "#4f8fd9"), _tok("b7", "Orc", 15, 3, "orc"), {"attack": "Witch Bolt", "type": "lightning", "how": "hit", "spell": true, "crit": true}, 1.6],
			[_tok("a8", "Sela", 9, 5, "", "z", "#4f8fd9"), _tok("b8", "Goblin", 15, 5, "goblin"), {"attack": "Scorching Ray", "type": "fire", "how": "miss", "spell": true}, 0.9],
			[_tok("a9", "Morrow", 9, 7, "", "q", "#9b6bd9"), _tok("b9", "Orc", 15, 7, "orc"), {"attack": "Acid Splash", "type": "acid", "how": "hit", "spell": true}, 1.5],
			[_tok("a10", "Kheldar", 9, 9, "", "x", "#d94f4f"), _tok("b10", "Orc", 15, 9, "orc"), {"attack": "Mind Sliver", "type": "psychic", "how": "hit", "spell": true}, 1.5],
		],
		# Divine Smite (2026-12-16): the radiant star on the one hit, no bolt; early, middle, late, a critical hit.
		"smite": [
			[_tok("a1", "Holt", 1, 1, "", "x", "#d9a84f"), _tok("b1", "Bandit", 2, 1, "bandit"), {"attack": "Divine Smite", "type": "radiant", "how": "hit"}, 4.0],
			[_tok("a2", "Holt", 5, 1, "", "x", "#d9a84f"), _tok("b2", "Bandit", 6, 1, "bandit"), {"attack": "Divine Smite", "type": "radiant", "how": "hit"}, 8.0],
			[_tok("a3", "Holt", 9, 1, "", "x", "#d9a84f"), _tok("b3", "Bandit", 10, 1, "bandit"), {"attack": "Divine Smite", "type": "radiant", "how": "hit"}, 14.0],
			[_tok("a4", "Holt", 13, 1, "", "x", "#d9a84f"), _tok("b4", "Zombie", 14, 1, "zombie"), {"attack": "Divine Smite", "type": "radiant", "how": "hit", "crit": true}, 6.0],
		],
		"swings": [
			[_tok("a1", "Kheldar", 1, 1, "", "x", "#d94f4f"), _tok("b1", "Orc", 2, 1, "orc"), {"attack": "Longsword", "type": "slashing", "how": "hit"}, 0.9],
			[_tok("a2", "Gwark", 5, 1, "", "y", "#4fb36b"), _tok("b2", "Orc", 6, 1, "orc"), {"attack": "Greataxe", "type": "slashing", "how": "hit"}, 0.92],
			[_tok("a3", "Kheldar", 9, 1, "", "x", "#d94f4f"), _tok("b3", "Orc", 10, 1, "orc"), {"attack": "Mace", "type": "bludgeoning", "how": "hit"}, 1.0],
			[_tok("a4", "Sela", 13, 1, "", "z", "#4f8fd9"), _tok("b4", "Orc", 14, 1, "orc"), {"attack": "Quarterstaff", "type": "bludgeoning", "how": "hit"}, 0.8],
			[_tok("a5", "Eri", 1, 5, "", "w", "#e07bb5"), _tok("b5", "Orc", 2, 5, "orc"), {"attack": "Rapier", "type": "piercing", "how": "hit"}, 0.75],
			[_tok("a6", "Kheldar", 5, 5, "", "x", "#d94f4f"), _tok("b6", "Orc", 6, 5, "orc"), {"attack": "Longsword", "type": "slashing", "how": "miss"}, 0.98],
			[_tok("a7", "Wolf", 9, 5, "wolf"), _tok("b7", "Sela", 10, 5, "", "z", "#4f8fd9"), {"attack": "Claws", "type": "slashing", "how": "hit"}, 1.0],
			[_tok("a8", "Wolf", 13, 5, "wolf"), _tok("b8", "Eri", 14, 5, "", "w", "#e07bb5"), {"attack": "Bite", "type": "piercing", "how": "hit"}, 0.9],
			[_tok("a9", "Gwark", 1, 8, "", "y", "#4fb36b"), _tok("b9", "Orc", 2, 8, "orc"), {"attack": "Spear", "type": "piercing", "how": "miss"}, 0.85],
			[_tok("a10", "Kheldar", 5, 8, "", "x", "#d94f4f"), _tok("b10", "Orc", 6, 8, "orc"), {"attack": "Spiritual Weapon", "type": "force", "how": "hit"}, 0.85],
			[_tok("a11", "Kheldar", 9, 8, "", "x", "#d94f4f"), _tok("b11", "Orc", 10, 8, "orc"), {"attack": "Warhammer", "type": "bludgeoning", "how": "hit", "crit": true}, 1.05],
			[_tok("a12", "Ogre", 13, 8, "ogre"), _tok("b12", "Sela", 15, 8, "", "z", "#4f8fd9"), {"attack": "Greatclub", "type": "bludgeoning", "how": "hit"}, 1.0],
		],
	}
	for name in sets:
		for c in root.get_children():
			if c.name != "TableNet":
				c.queue_free()
		await frames(2)
		var toks := []
		for s in sets[name]:
			toks.append(s[0])
			toks.append(s[1])
		ch["maps"] = [{"map": map, "table": true, "grid": {"x": 0.0, "y": 0.0, "w": 1.0 / 16, "h": 0.1, "across": 16, "down": 10, "feet": 5}, "tokens": toks}]
		net._guest_players = [{"name": "Kheldar", "id": net.device_id()}, {"name": "Morrow", "id": "q", "dm": true}]
		var vp := SubViewport.new()
		vp.size = Vector2i(1600, 1000)
		vp.size_2d_override = Vector2i(800, 500)
		vp.size_2d_override_stretch = true
		vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		root.add_child(vp)
		var holder := Control.new()
		vp.add_child(holder)
		holder.size = Vector2(800, 500)
		var mv = load("res://ui/map_view.gd").new().setup(ch, t)
		holder.add_child(mv)
		mv.size = holder.size
		await frames(6)
		var plays := []
		for s in sets[name]:
			var e: Dictionary = s[2].duplicate()
			e["id"] = str(s[0].id) + name
			var p: Dictionary = AttackFx.start(e, s[0], s[1])
			plays.append([p, float(s[3])])
			mv._swings.append(p)
		# Frozen: each at its moment (a share of its flight or swing, then into the spark).
		for k in 3:
			var now := Time.get_ticks_msec()
			for x in plays:
				var p: Dictionary = x[0]
				var age: float = float(p.hit_t) / (0.85 if not AttackFx.is_shot(str(p.kind)) else 1.0) * float(x[1])
				p.t0 = now - int(age * 1000.0)
			mv._canvas.queue_redraw()
			await RenderingServer.frame_post_draw
		vp.get_texture().get_image().save_png(out.path_join("attack-%s.png" % name))
		print("saved ", out.path_join("attack-%s.png" % name), " kinds: ", plays.map(func(x): return x[0].kind))
	quit()
