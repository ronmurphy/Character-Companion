# Pictures of a monster's spells on the DM's card (ui/dm_cast.gd): a Spiritual Weapon on a later turn, a pit fiend's Recharge
# (ready, half cast, used), a magma mephit's Heat Metal and an Acid Arrow that missed, in a dark theme and a light one.
# With "entry" after the folder: the spells with an entry of their own (tests/monster_entry_check.gd) and a dragon's legendary ones.
# Through godot-offscreen.sh, with HOME and XDG_* in /tmp. -- OUT_DIR [entry]
extends "res://tests/monster_cast_check.gd"

var cols: HBoxContainer

func _run() -> void:
	create_timer(50).timeout.connect(quit)
	out = OS.get_cmdline_user_args()[0]
	await _table()
	mv.visible = false
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	K.S = 2.0
	for theme in ["obsidian", "vellum"]:
		var t: Dictionary = Themes.get_theme(theme)
		mv.t = t
		var bg := ColorRect.new()
		bg.color = t.bg.fill
		K.full(bg)
		root.add_child(bg)
		cols = HBoxContainer.new()
		cols.add_theme_constant_override("separation", 24)
		cols.position = Vector2(20, 20)
		root.add_child(cols)
		if "entry" in OS.get_cmdline_user_args():
			await _entries(t)
		else:
			await _shots(t)
		for i in 6:
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(out.path_join("monster-cast-%s.png" % theme))
		bg.free()
		cols.free()
	quit()

func _col(title: String, t: Dictionary) -> void:
	var v := K.VB(8, [K.L(title, t.fb, 12, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}), box()])
	var r: Control = DmCard._result(mv, gob, Monsters.of(gob), DmCard._acts(Monsters.of(gob)), state())
	if r != null:
		v.add_child(r)
	v.custom_minimum_size.x = 300 * K.S
	cols.add_child(v)

func _entries(t: Dictionary) -> void:
	net.fight.cur = "g1"
	for k in ["spent", "leg", "leg_once"]:
		Fight.entry(net.fight, "g1").erase(k)
	fresh("drider", "2024")
	_col("Drider, all it casts", t)
	await press("Web, level 2")
	if mv.area_place != null:
		mv.area_place._finish({"origin": Vector2(10, 10)})
	await _frames()
	_col("…its Web cast", t)
	fresh("ancient-bronze-dragon", "2024")
	level_tap("day1")
	await press("Control Water, level 4")
	_col("Control Water, no whirlpool yet", t)
	fresh("priest", "2024")
	level_tap("own:Divine Aid")
	await press("Bless, level 1")
	_col("Priest, one of three used", t)
	fresh("adult-red-dragon", "2024")
	net.fight.cur = "eri"
	mv._sync_turn()
	var legs: Callable = func() -> Control: return DmCard._legendary(mv, gob, Monsters.of(gob), state())
	for used_ in [false, true]:
		if used_:
			for a in Monsters.of(gob).legendary:
				if str(a.name).begins_with("Fiery Rays"):
					await DmCard.leg_use(mv, gob, Monsters.of(gob), a, state())
		var v := K.VB(8, [K.L("Red dragon, " + ("Fiery Rays used" if used_ else "its legendary actions"), t.fb, 12, t.text2), legs.call()])
		if used_:
			v.add_child(DmCard._result(mv, gob, Monsters.of(gob), DmCard._acts(Monsters.of(gob)), state()))
		v.custom_minimum_size.x = 300 * K.S
		cols.add_child(v)

func _shots(t: Dictionary) -> void:
	fresh("cult-fanatic")
	level_tap("2nd level")
	await press("Spiritual Weapon, level 2")
	net.fight.round += 1
	state().lines = []
	_col("Cult fanatic, its next turn", t)
	fresh("pit-fiend", "2024")
	level_tap("its")
	_col("Pit fiend 2024, ready", t)
	await press("Hold Monster, level 7")
	state().lines = []
	_col("One of its use cast", t)
	await press("Fireball, level 5")
	state().lines = []
	net.fight.round += 1
	_col("Used", t)
	DmCard.TableNet.running(self).fight_op({"op": "leg", "id": "g1", "k": "back", "name": "Hellfire Spellcasting"})
	fresh("magma-mephit")
	level_tap("day1")
	await press("Heat Metal, level 2")
	_col("Magma mephit, Heat Metal", t)
	fresh("lich")
	level_tap("2nd level")
	for i in 200:
		gob["day"] = {}
		seed(i)
		await press("Acid Arrow, level 2")
		if state().get("send", {}).get("miss", false):
			break
	_col("Lich, an Acid Arrow that missed", t)
