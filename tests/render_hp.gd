# Pictures of the HP pad, the short rest's Hit Dice, Wild Shape, the DM's Hurt or heal, Stand up and
# the phone's cone (tests/hp_rest_check.gd checks them), on a phone-sized window, from the root
# viewport (their cards open on the tree's root).
#   ~/.config/plasmallm/tools/godot-offscreen.sh 824x1830 --path app -s res://tests/render_hp.gd -- SAMPLE OUTDIR [spec…]
#   MAP=the table photo for "cone", "range" and "standup".
extends SceneTree

const K := preload("res://ui/kit.gd")
const ImportDDB := preload("res://core/import_ddb.gd")
const Sheet := preload("res://ui/sheet.gd")
const Play := preload("res://core/play.gd")
const Fight := preload("res://core/fight.gd")

func _initialize() -> void:
	load("res://tests/roll_tap.gd").on(self)  # the roll box's Roll, pressed
	OS.low_processor_usage_mode = false
	K.S = 1.0  # as the app: the window's stretch scales it (project.godot: 412 x 915, canvas_items)
	_run.call_deferred()

func tap(c: Node) -> void:
	while c is Control:
		if (c as Control).mouse_default_cursor_shape == Control.CURSOR_POINTING_HAND:
			var d := InputEventMouseButton.new()
			d.button_index = MOUSE_BUTTON_LEFT
			d.pressed = true
			c.gui_input.emit(d)
			var u: InputEventMouseButton = d.duplicate()
			u.pressed = false
			c.gui_input.emit(u)
			return
		c = c.get_parent()

func frames(n := 4) -> void:
	for k in n:
		await process_frame

var vp: SubViewport
var holder: Control

func _clear() -> void:
	for c in root.get_children():
		if c.name != "TableNet":
			c.queue_free()
	vp = SubViewport.new()
	vp.size = Vector2i(824, 1830)
	vp.size_2d_override = Vector2i(412, 915)  # drawn at twice the size, laid out as a phone's 412 x 915
	vp.size_2d_override_stretch = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	holder = Control.new()
	vp.add_child(holder)
	holder.size = Vector2(412, 915)

# The cards open on the tree's root: into the picture's viewport with them.
func _shot(out: String) -> void:
	for c in root.get_children():
		if c != vp and c.name != "TableNet" and c is Control:
			c.reparent(holder, false)
			(c as Control).set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	await frames(6)
	await RenderingServer.frame_post_draw
	vp.get_texture().get_image().save_png(out)
	print("saved ", out)

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var base: Dictionary = JSON.parse_string(JSON.stringify(ImportDDB.convert(JSON.parse_string(FileAccess.get_file_as_string(args[0])))))
	base["display"] = {"theme": "obsidian"}
	var out: String = args[1]
	var only := args.slice(2)
	var map := OS.get_environment("MAP")
	for spec in ["pad", "rest", "wild", "hurt", "standup", "cone", "range", "beast", "landed", "plain", "askpic", "addpic", "harm", "tgrey", "placeweb", "notice", "ring", "summon", "ringside", "dmsummon", "deadtok"]:  # plain: the sheet as it opens
		if only.size() and not (spec in only):
			continue
		_clear()
		await frames(2)
		var ch: Dictionary = base.duplicate(true)
		Play.heal(ch, 999)
		var net = load("res://core/table_net.gd").get_net(self)
		net.process_mode = Node.PROCESS_MODE_DISABLED
		net.ch = ch
		net.role = ""
		net.fight = {}
		net.turn = {}
		if spec in ["standup", "cone", "hurt", "range", "landed", "harm", "tgrey", "placeweb", "notice", "ring", "summon", "ringside", "dmsummon", "deadtok"]:
			net.role = "guest"
			net.table_name = "Morrow's table"
			net.shared_file = map.get_file()
			ch["maps"] = [{"map": map, "table": true, "grid": {"x": 0.0, "y": 0.0, "w": 1.0 / 30, "h": 0.05, "across": 30, "down": 20, "feet": 5},
				"tokens": [{"id": "a", "name": "Kheldar", "me": true, "c": 12, "r": 12},
				{"id": "k", "name": "Sela", "owner": "y", "color": "#4f8fd9", "c": 10, "r": 13},
				{"id": "b", "name": "Goblin", "art": "goblin", "c": 14, "r": 11, "hp": 7}, {"id": "b2", "name": "Goblin 2", "art": "goblin", "c": 15, "r": 12, "hp": 7},
				{"id": "b3", "name": "Goblin 3", "art": "goblin", "c": 12, "r": 15, "hp": 7}]}]
			net._guest_players = [{"name": "Kheldar", "id": net.device_id()}, {"name": "Sela", "id": "y"}, {"name": "Eri", "id": "e"}, {"name": "Morrow", "id": "q", "dm": true}]
			if spec in ["summon", "ringside"]:  # Kheldar's Spiritual Weapon beside Goblin 3 (core/table_net.gd _summon_in)
				ch.maps[0].tokens.append({"id": "w1", "name": "Spiritual Weapon", "of": net.device_id(), "who": "Kheldar", "color": "#d94f4f", "frame": "hex", "c": 13, "r": 15})
			if spec in ["harm", "tgrey", "summon"]:  # one more, farther off: past the spell's or the sword's reach
				ch.maps[0].tokens.append({"id": "o1", "name": "Ogre", "art": "ogre", "c": 19, "r": 8, "hp": 59})
		if spec == "askpic":  # imported without a picture: the question, and Add a picture under the portrait
			ch["id"] = "render-askpic"
			ch.identity["avatarUrl"] = null
			ch.display["askPicture"] = true
		if spec == "addpic":  # no picture, the question answered: Add a picture beside the name
			ch["id"] = "render-addpic"
			ch.identity["avatarUrl"] = null
			ch.display["pictureAsked"] = true
		if spec in ["wild", "beast"]:
			ch.classes = [{"name": "Druid", "subclass": "Circle of the Moon", "level": 6, "hitDie": 8, "hitDiceUsed": 0}]
			ch["resources"] = [{"name": "Wild Shape", "max": 2, "used": 0, "reset": "short"}]
		var sh = Sheet.new().setup(ch)
		holder.add_child(sh)
		sh.size = holder.size
		await frames(3)
		var t: Dictionary = sh.t
		match spec:
			"pad":
				Play.damage(ch, 9)
				Play.set_temp(ch, 4)
				sh._changed()
				await frames(2)
				var pad = load("res://ui/hp_pad.gd").open(self, t, ch, sh._hp_pad_done)
				pad.type = "fire"
				pad.press("1")
				pad.press("4")
				pad._fill()
			"rest":
				Play.damage(ch, 14)
				sh._changed()
				await frames(2)
				sh._short_rest_menu()
				await frames(2)
				# Two dice rolled, as after + and Roll.
				tap(sh.overlay.find_child("HdPlus", true, false))
				await frames(2)
				tap(sh.overlay.find_child("HdRoll", true, false))
			"wild":
				var ws = load("res://ui/wild_shape.gd").open(self, t, ch, func(_r): pass)
				await frames(2)
				for b in Play.wild_beasts(ch):
					if b.key == "giant-octopus":
						ws._pick = b
				ws._redraw_tiles()
			"hurt":
				net.peers = {}
				var hh = load("res://ui/hurt_heal.gd").open(self, t, net)
				await frames(1)
				hh._what.text = "A collapsing floor"
				hh._amt.text = "3d6 bludgeoning"
				for d in hh._who:
					hh._who[d] = true
				hh._fill()
			"standup":
				Play.set_condition(ch, "Prone", true)
				sh._changed()
				var f: Dictionary = Fight.start([{"id": "a", "name": "Kheldar", "owner": net.device_id()}, {"id": "b", "name": "Goblin", "art": "goblin"}], net.device_id())
				Fight.set_init(f, "a", 18, 14)
				Fight.set_init(f, "b", 4, 0)
				Fight.next(f)
				net.fight = f
				var ui = load("res://ui/turn_ui.gd").new()
				holder.add_child(ui)
				ui.size = holder.size
				ui.set_character(ch, "obsidian")
				ui.active = true
			"cone":
				var spec_a := {"shape": "cone", "size": 15, "range": 0, "from_self": true, "title": "Burning Hands · 3d6 fire, DEX save"}
				load("res://ui/map_still.gd").ask_area(self, t, ch, spec_a)
			"beast":
				# In the bear's shape: its card over the sheet, the Attacks card the bear's.
				Play.take_shape(ch, "brown-bear", "Brown Bear", 34)
				Play.damage(ch, 9)
				sh._changed()
				await frames(2)
				sh._shape_info()
			"deadtok":
				# Sela dead after three failed saves, on Kheldar's upright phone (ui/map_still.gd; the
				# gauntlet, 2026-12-15: she still looked alive): darkened, a skull.
				net.fight = {"on": true, "id": "f1", "round": 2, "list": [{"id": "k", "name": "Sela", "dev": "y", "ds": {"state": "dead", "fail": 3}},
					{"id": "b", "name": "Goblin", "art": "goblin"}]}
				var pic = load("res://ui/map_still.gd").make(net, ch, t)
				holder.add_child(pic)
				pic.size = holder.size
				await frames(3)
			"landed":
				# Sela's Cone of Cold landing (ui/map_still.gd: the effect between the map and the tokens),
				# on the picture of the Map screen (ui/table_map.gd).
				var pic = load("res://ui/map_still.gd").make(net, ch, t)
				holder.add_child(pic)
				pic.size = holder.size
				await frames(3)
				var e := {"id": "cold1", "k": "area", "who": "Sela", "name": "Cone of Cold", "fx": "frost_crystals", "dt": "cold",
					"shape": "cone", "feet": 30, "ax": 11.0, "ay": 13.5, "dx": 0.8, "dy": -0.6, "w": 5, "mx": 13.0, "my": 12.4,
					"at": Time.get_unix_time_from_system()}
				net.combat_log.append(e)
				# and Eri's Cure Wounds on Sela (ui/fx/spell_fx.gd token_effects): on her token.
				net.combat_log.append({"id": "heal1", "k": "heal", "who": "Eri", "to": "Sela", "to_dev": "y", "what": "Cure Wounds", "n": 8,
					"at": Time.get_unix_time_from_system()})
				await create_timer(1.4).timeout
			"range":
				# Shatter (60 ft) aimed 90 ft away: the range circle, grey, "Out of range".
				var spec_r := {"shape": "sphere", "size": 10, "range": 60, "from_self": false, "title": "Shatter · 3d8 thunder, CON save"}
				load("res://ui/map_still.gd").ask_area(self, t, ch, spec_r)
				await frames(3)
				var asker: Node = null
				for c in root.get_children():
					if c.get("_pic") is Control:
						asker = c
				if asker != null:
					asker._pic.tapped.emit(Vector2i(28, 12), {})
			"harm":
				# Spirit Guardians' Damage later: who takes it, the ogre past 15 ft greyed.
				var hk = load("res://ui/heal_pick.gd").new()
				hk._harm = true
				hk.setup(self, t, ch, "Spirit Guardians · 3d8", 15, 99)
				root.add_child(hk)
				await frames(2)
				hk._tap(hk._targets[0])
			"tgrey":
				var tp = load("res://ui/target_pick.gd").new()
				tp.setup(self, t, "Longsword", 5)
				root.add_child(tp)
			"placeweb":
				load("res://ui/map_still.gd").ask_area(self, t, ch, {"shape": "cube", "size": 20, "range": 60, "from_self": false, "title": "Web · 2d4 fire, DEX save · damage later", "later": true})
			"ring":
				# Kheldar's Spirit Guardians (gold spirits at 15 ft) and Sela's chill Fire Shield (blue
				# flames), on the Map screen's picture (ui/map_still.gd _draw_auras).
				net.combat_log.append({"id": "au1", "k": "fx", "fx": "aura", "dev": net.device_id(), "who": "Kheldar",
					"auras": [{"kind": "spirits", "name": "Spirit Guardians", "feet": 15, "dt": "radiant"}], "at": Time.get_unix_time_from_system()})
				net.combat_log.append({"id": "au2", "k": "fx", "fx": "aura", "dev": "y", "who": "Sela",
					"auras": [{"kind": "flames", "name": "Fire Shield", "feet": 5, "dt": OS.get_environment("RING_DT") if OS.get_environment("RING_DT") != "" else "cold"}],
					"at": Time.get_unix_time_from_system()})
				var pic = load("res://ui/map_still.gd").make(net, ch, t)
				holder.add_child(pic)
				pic.size = holder.size
				await frames(3)
				pic._aura_t = float(OS.get_environment("RING_T")) if OS.get_environment("RING_T") != "" else 1.3
				pic._aura_set = -1.0
				pic._aura_step(0.0)
				pic.queue_redraw()
			"summon":
				# Its turn: who it goes for, the distances from it (ui/target_pick.gd ask_from).
				load("res://ui/target_pick.gd").ask_from(self, t, "Spiritual Weapon · moves up to 20 ft", "w1", 20)
				await frames(3)
			"ringside":
				# The map beside the sheet (ui/map_view.gd _draw_auras): over the map, the tokens under
				# the rings; Kheldar's Spirit Guardians from his sheet, Sela's warm Fire Shield from her line.
				Play.concentrate(ch, "Spirit Guardians")
				net.combat_log.append({"id": "au2", "k": "fx", "fx": "aura", "dev": "y", "who": "Sela",
					"auras": [{"kind": "flames", "name": "Fire Shield", "feet": 5, "dt": "fire"}], "at": Time.get_unix_time_from_system()})
				sh.queue_free()
				var mv = load("res://ui/map_view.gd").new().setup(ch, t)
				holder.add_child(mv)
				mv.size = holder.size
				await frames(4)
				mv.center_me()
				await frames(2)
				mv._aura_t = float(OS.get_environment("RING_T")) if OS.get_environment("RING_T") != "" else 1.3
				mv._aura_set = -1.0
				mv._aura_step(0.0)
				mv._canvas.queue_redraw()
				await frames(3)
			"dmsummon":
				# The DM's map (ui/map_view.gd): Sela's Spiritual Weapon tapped, its card (ui/dm_card.gd
				# summon); its little hex mark on Goblin 3 beside Sela's dot; Sela's spirits, evil: necrotic.
				net._dm = net.device_id()
				var toks: Array = ch.maps[0].tokens
				for tk in toks:
					if tk.id == "a":
						tk.erase("me")
						tk["owner"] = "x"
					if tk.id == "k":
						tk["target"] = "b3"
				toks.append({"id": "w2", "name": "Spiritual Weapon", "of": "y", "who": "Sela", "color": "#4f8fd9", "frame": "hex", "c": 11, "r": 15, "target": "b3"})
				net.combat_log.append({"id": "au3", "k": "fx", "fx": "aura", "dev": "y", "who": "Sela",
					"auras": [{"kind": "spirits", "name": "Spirit Guardians", "feet": 15, "dt": "necrotic"}], "at": Time.get_unix_time_from_system()})
				sh.queue_free()
				var mv = load("res://ui/map_view.gd").new().setup(ch, t)
				holder.add_child(mv)
				mv.size = holder.size
				await frames(4)
				mv.open_card(toks.size() - 1)
				mv._aura_t = 1.3
				mv._aura_set = -1.0
				mv._aura_step(0.0)
				mv._canvas.queue_redraw()
				await frames(4)
			"notice":
				var sg: Dictionary = load("res://core/srd_spells.gd").find("Spirit Guardians", "2014")
				sg["prepared"] = true
				sg["uses"] = {"max": 2, "used": 0}
				ch.spells.append(sg)
				sh.rebuild()
				await frames(2)
				sh._cast(ch.spells.size() - 1, -1)
				await frames(3)
		await _shot(out.path_join("hp-%s.png" % spec))
	quit(0)
