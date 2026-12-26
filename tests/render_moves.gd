# Pictures of falling, jumps and a creature's Exhaustion and Dodge (tests/moves_check.gd), a 360-wide phone at twice its size.
# godot-offscreen.sh 720x1560 env HOME=/tmp/x … godot --path . -s res://tests/render_moves.gd -- OUT_DIR WHAT [THEME]
# WHAT: fall water monster fell jumps jumps14 tired tired14 dodge card
extends SceneTree

const K := preload("res://ui/kit.gd")
const Check := preload("res://tests/mastery_check.gd")
const Themes := preload("res://ui/themes.gd")
const Fight := preload("res://core/fight.gd")
const Monsters := preload("res://core/monsters.gd")
const DmCard := preload("res://ui/dm_card.gd")

func _initialize() -> void:
	_run.call_deferred()

func _frames(n := 8) -> void:
	for i in n:
		await process_frame

func _run() -> void:
	OS.low_processor_usage_mode = false
	var a := OS.get_cmdline_user_args()
	var what: String = a[1]
	var th: String = a[2] if a.size() > 2 else "obsidian"
	var t: Dictionary = Themes.get_theme(th)
	K.S = 2.0
	root.size = Vector2i(720, 3300 if what == "card" else 1560)  # card: all of the monster's card
	root.content_scale_size = root.size
	var y := "2014" if what.ends_with("14") else "2024"
	var bg := ColorRect.new()
	bg.color = t.bg.fill
	K.full(bg)
	root.add_child(bg)
	var net = load("res://core/table_net.gd").get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.save_cb = func(): pass
	var me: Dictionary = Check.hero("Fighter", 7, [], y, {"display": {"theme": th}, "speeds": {"walk": 30}, "features": [{"name": "Remarkable Athlete"}]})
	me.identity.name = "Holt"
	if what in ["jumps", "jumps14", "fell"]:
		net.ch = me
		var sh = load("res://ui/sheet.gd").new().setup(me)
		K.full(sh)
		root.add_child(sh)
		await _frames(20)
		if what == "fell":
			var h := {"id": "f1", "from": "A fall of 30 ft", "attack": "", "dmg": 11, "type": "bludgeoning", "fall": 30}
			net.take_hit(h)
		else:
			if what == "jumps":
				load("res://core/item_play.gd").add_spell(me, {"name": "Jump"})
				sh.rebuild()
			sh._breakdown("Speed", "30", sh._speed_parts())
	else:
		Monsters.dm_year = y
		var pic := a[0].path_join("moves-%s.png" % what)
		Image.create(960, 640, false, Image.FORMAT_RGB8).save_png(pic)
		var gob := {"id": "g1", "name": "Mossback", "art": "ogre", "ed": y, "hp": 44, "hp_max": 59, "ac": 11, "target": "p1", "c": 11, "r": 8}
		net.ch = {"id": "dm", "kind": "dm", "identity": {"name": "Morrow"}, "display": {"theme": th}, "maps": [{"map": pic, "table": true, "grid": {"across": 24, "down": 16, "feet": 5},
			"tokens": [gob, {"id": "p1", "name": "Holt", "owner": "dev1", "c": 10, "r": 8}, {"id": "p2", "name": "Mira", "owner": "dev2", "c": 9, "r": 9}], "npcs": []}]}
		net.role = "host"
		net.shared_file = load("res://core/map_photo.gd").map_file(net.ch.maps[0])
		net.away = {"dev1": {"char": "Holt", "name": "", "until": Time.get_ticks_msec() + 600000}, "dev2": {"char": "Mira", "name": "", "until": Time.get_ticks_msec() + 600000}}
		net.sheets = {"dev1": me, "dev2": Check.hero("Rogue", 5, [], y)}
		net.fight = Fight.start(net.ch.maps[0].tokens, net.my_id())
		net.fight["round"] = 2
		net.fight["cur"] = "g1"
		if what in ["dodge", "card"]:
			Fight.set_cond(net.fight, "g1", "Exhaustion 2", true)
			Fight.set_cond(net.fight, "g1", "Dodging", true)
		var mv = load("res://ui/map_view.gd").new().setup(net.ch, t)
		K.full(mv)
		root.add_child(mv)
		var tu = load("res://ui/turn_ui.gd").new()
		tu.set_character(net.ch, th)
		tu.active = true
		K.full(tu)
		root.add_child(tu)
		await _frames(20)
		match what:
			"fall", "water", "monster":
				var hh = load("res://ui/hurt_heal.gd").open(self, t, net, gob if what == "monster" else {})
				await _frames()
				if what != "monster":
					hh._mode = "fall"
					hh._who = {"dev1": true, "dev2": what == "water"}
					hh._water = what == "water"
				hh._amt.text = "30"
				hh._fill()
			"tired", "tired14":
				Fight.set_cond(net.fight, "g1", "Exhaustion 3", true)
				tu.mark_dirty()
				tu.cond_pop("g1")
	await _frames(40)
	root.get_texture().get_image().save_png(a[0].path_join("%s.png" % what))
	quit()
