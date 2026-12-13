# Pictures of notes by familiar (needs a window: ~/.config/plasmallm/tools/godot-offscreen.sh):
#   fam OUT.png            the six familiars, two moments each (1400x700)
#   write OUT.png BG.jpg   the Send a note panel over it (705x1568)
#   rwlist OUT.png MAP.jpg the DM's Rewards list: given out tonight, Take back, the message's Undo (1468x918)
#   back OUT.png BG.jpg    the DM took back the spoils: the note on a player's phone (705x1568)
#   reward OUT.png BG.jpg  a player's Spoils of the fight card over a phone's screen (705x1568)
#   claim OUT.png BG.jpg   the loot claim on a phone (705x1568): OUT.png your turn, OUT-wait.png
#                          someone else's, OUT-strip.png the card closed (the strip over the sheet)
#   claimdm OUT.png MAP.jpg the DM's Rewards: the claim's ticks before Give out (OUT.png), then the
#                          claim going (OUT-live.png) (1468x918)
#   ask OUT.png BG.jpg     the DM asks for a save, on a phone (705x1568); OUT-fail.png: a trap's save failed
#   call OUT.png BG.jpg    the DM's Call for a save, over the DM's screen (1468x918)
#   note OUT.png BG.jpg    a note from Gwark arriving over a phone's screen, then opened (705x1568):
#                          OUT-fly.png while the raven crosses, OUT.png opened
extends SceneTree

const K := preload("res://ui/kit.gd")
const Fam := preload("res://ui/familiars.gd")
const Note := preload("res://ui/familiar_note.gd")
const Net := preload("res://core/table_net.gd")

func _initialize() -> void:
	OS.low_processor_usage_mode = false  # draw every frame: renders wait for one
	_run.call_deferred()

func _frames(n := 6) -> void:
	for i in n:
		await process_frame
	await RenderingServer.frame_post_draw

func _save(out: String) -> void:
	await _frames(3)
	root.get_texture().get_image().save_png(out)
	print("saved ", out)

func _run() -> void:
	OS.set_environment("CC_HISTORY_DIR", OS.get_cache_dir().path_join("cc-render-history"))  # a pretend table's history: never in Documents
	var a := OS.get_cmdline_user_args()
	var font: Font = load("res://fonts/Fraunces.ttf")
	if a[0] == "fam":
		K.S = 1.0
		var c := K.drawn(Vector2.ZERO, func(cv: Control):
			cv.draw_rect(Rect2(Vector2.ZERO, cv.size), Color(0.118, 0.106, 0.086))
			for i in Net.FAMILIARS.size():
				var kind: String = Net.FAMILIARS[i]
				var cell := Vector2(i % 3 * 466, i / 3 * 350)
				cv.draw_string(font, cell + Vector2(24, 40), Fam.a(kind).capitalize(), HORIZONTAL_ALIGNMENT_LEFT, -1, 26, Color(0.87, 0.55, 0.24))
				Fam.draw(cv, kind, cell + Vector2(150, 200), 96, 0.05 if Fam.flies(kind) else 0.12)
				Fam.draw(cv, kind, cell + Vector2(370, 220), 56, 0.2 if kind != "frog" else 0.25, false, false))
		K.full(c)
		root.add_child(c)
		await _save(a[1])
	elif a[0] == "write":
		var bg := TextureRect.new()
		bg.texture = ImageTexture.create_from_image(Image.load_from_file(a[2]))
		bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		bg.stretch_mode = TextureRect.STRETCH_SCALE
		K.full(bg)
		root.add_child(bg)
		var net = Net.get_net(self)
		net.role = "guest"  # a pretend table: Eri with Gwark, Kheldar and the DM
		net.status = "At Brad's table"
		net._dm = "d"
		net._guest_players = [{"name": "Eri", "id": Net.device_id()}, {"name": "Dungeon Master", "id": "d", "dm": true},
			{"name": "Gwark", "id": "g"}, {"name": "Kheldar Silk", "id": "k"}]
		net.ch = {"display": {"theme": "obsidian", "familiar": "owl"}, "spells": [{"name": "Find Familiar"}]}
		var w: Control = load("res://ui/note_write.gd").open(self, net, "g")
		await _frames()
		w.field.text = "Meet me by the stables after dark, and bring the map."
		w._refresh()
		await _save(a[1])
		net.role = ""
	elif a[0] == "ask" or a[0] == "call":
		var bg := TextureRect.new()
		bg.texture = ImageTexture.create_from_image(Image.load_from_file(a[2]))
		bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		bg.stretch_mode = TextureRect.STRETCH_SCALE
		K.full(bg)
		root.add_child(bg)
		var t: Dictionary = load("res://ui/themes.gd").get_theme("obsidian")
		if a[0] == "ask":
			var c := {"identity": {"name": "Eri"}, "classes": [{"name": "Wizard", "level": 5}], "abilities": {"dex": {"base": 14}, "con": {"base": 12}},
				"hp": {"base": 27}, "display": {"theme": "obsidian"}}
			var h := {"from": "Young Red Dragon", "art": "young-red-dragon", "attack": "Fire Breath", "dmg": 52, "type": "fire", "dc": 17, "half": true, "ask": true}
			var p = load("res://ui/save_ask.gd").new()
			p.setup(t, c, h, "dex", 2)
			root.add_child(p)
			await _frames(20)
			await _save(a[1])
			p.queue_free()
			load("res://ui/hit_card.gd").save_card(self, c, {"from": "A pit trap", "save_made": false,
				"save_said": "CON save: d20 (7) + 1 = 8 vs DC 13: failed"})
			await _frames(20)
			await _save(a[1].replace(".png", "-fail.png"))
		else:
			var net = Net.get_net(self)
			net.role = "guest"  # a pretend table: the DM with three players
			net.status = "At Brad's table"
			net._dm = Net.device_id()
			net._guest_players = [{"name": "Dungeon Master", "id": Net.device_id(), "dm": true}, {"name": "Eri", "id": "e"},
				{"name": "Kheldar Silk", "id": "k"}, {"name": "Gwark", "id": "g", "away": true}]
			var w: Control = load("res://ui/save_call.gd").open(self, t, net)
			await _frames()
			w._what.text = "The floor gives way: a pit trap"
			w._dmg.text = "2d6 bludgeoning"
			w._ab = "DEX"
			w._dc = 13
			w._fill()
			await _save(a[1])
			net.role = ""
	elif a[0] == "rwlist":
		# The DM's Rewards list, Given out tonight (one asking first), and the "Given out" message's
		# Undo (D of mockups/shots/app/rewards-undo-options.png), over a map (1468x918).
		var rec := {"map": a[2], "grid": {"across": 30, "down": 20}, "tokens": []}
		var mv = load("res://ui/map_view.gd").new().setup({"maps": [rec]}, load("res://ui/themes.gd").get_theme("obsidian"))
		K.full(mv)
		root.add_child(mv)
		var net = Net.get_net(self)
		net.ch = {"state": {}}
		var now := Time.get_unix_time_from_system()
		var who := [{"dev": "c", "name": "Cuprum", "on": true}, {"dev": "e", "name": "Eri", "on": true}]
		net.rewards().append({"id": "r1", "title": "Fight · 15:02", "way": "split", "given": true, "given_at": now - 5400, "who": who, "foes": [], "loot": [],
			"sent": {"c": {"xp": 50, "coins": {"gp": 6}, "items": []}, "e": {"xp": 50, "coins": {"gp": 6}, "items": []}}})
		net.rewards().append({"id": "r2", "title": "Fight · 16:41", "way": "split", "given": true, "given_at": now - 60, "who": who, "foes": [], "loot": [],
			"sent": {"c": {"xp": 250, "coins": {}, "items": []}, "e": {"xp": 250, "coins": {}, "items": [{"name": "Potion of Healing", "qty": 1}]}}})
		await _frames()
		mv.set_meta("rw_ask", "r1")
		load("res://ui/rewards_log.gd").toggle(mv)
		var bn: Control = load("res://ui/table_banner.gd").new()
		root.add_child(bn)
		bn.size = Vector2(root.size)  # the app's banner fills its screen
		net.say("rewards", "Given out: XP and loot are on the players' sheets.", 15, {"reward": "r2"})
		await _frames(10)
		await _save(a[1])
		net.rewards().clear()
	elif a[0] == "back":
		# The DM took back the spoils (core/table_net.gd _reward_back_in): the note on the player's phone.
		var bg := TextureRect.new()
		bg.texture = ImageTexture.create_from_image(Image.load_from_file(a[2]))
		bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		bg.stretch_mode = TextureRect.STRETCH_SCALE
		K.full(bg)
		root.add_child(bg)
		load("res://ui/hit_card.gd").note(self, {"display": {"theme": "obsidian"}}, "The DM took back the spoils: −250 XP, Potion of Healing.", "XP 6500")
		await _frames(20)
		await _save(a[1])
	elif a[0] == "reward":
		var bg := TextureRect.new()
		bg.texture = ImageTexture.create_from_image(Image.load_from_file(a[2]))
		bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		bg.stretch_mode = TextureRect.STRETCH_SCALE
		K.full(bg)
		root.add_child(bg)
		var c := {"identity": {"name": "Eri", "xp": 6933}, "classes": [{"name": "Wizard", "level": 5}], "display": {"theme": "obsidian"}, "meta": {"source": "dndbeyond"}}
		load("res://ui/reward_card.gd").came(self, {"id": "x", "from": "Dungeon Master", "at": Time.get_unix_time_from_system(), "way": "split", "xp": 83,
			"coins": {"gp": 4, "sp": 2, "cp": 4}, "items": [{"name": "Potion of Healing", "qty": 1}], "foes": ["Goblin 1", "Goblin 2", "Wolf", "Orc"],
			"loot_coins": "12 gp 7 sp"}, {"ch": c})
		await _frames(20)
		await _save(a[1])
	elif a[0] == "claim":
		var Loot = load("res://core/loot.gd")
		var bg := TextureRect.new()
		bg.texture = ImageTexture.create_from_image(Image.load_from_file(a[2]))
		bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		bg.stretch_mode = TextureRect.STRETCH_SCALE
		K.full(bg)
		root.add_child(bg)
		var net = Net.get_net(self)
		net.ch = {"identity": {"name": "Kheldar", "xp": 3400}, "classes": [{"name": "Warlock", "level": 4}], "display": {"theme": "obsidian"}, "state": {},
			"modifiers": [{"type": "proficiency", "subType": "simple-weapons"}, {"type": "proficiency", "subType": "light-armor"}]}
		var me: String = net.device_id()
		var items := [{"k": "g-longsword", "name": "Longsword", "art": "longsword", "qty": 1}, {"k": "g-half-plate-armor", "name": "Half Plate Armor", "art": "half-plate-armor", "qty": 1},
			{"k": "g-shield", "name": "Shield", "art": "shield", "qty": 2}, {"k": "g-shortbow", "name": "Shortbow", "art": "shortbow", "qty": 1},
			{"k": "g-scimitar", "name": "Scimitar", "art": "scimitar", "qty": 2}, {"k": "d-climb", "name": "Potion of Climbing", "art": "potion-of-climbing", "qty": 1}]
		net.claim = Loot.start("r1", [{"dev": "e", "name": "Eri"}, {"dev": me, "name": "Kheldar"}, {"dev": "c", "name": "Cuprum"}], items, Time.get_unix_time_from_system())
		Loot.claim(net.claim, "e", "d-climb", "Potion of Climbing", Time.get_unix_time_from_system())
		load("res://ui/reward_card.gd").came(self, {"id": "r1:" + me, "from": "Dungeon Master", "at": Time.get_unix_time_from_system(), "way": "split", "xp": 75,
			"coins": {"gp": 5}, "foes": ["Goblin Warrior 1", "Goblin Warrior 2", "Bandit", "Hobgoblin Warrior"], "loot_coins": "15 gp"}, net)
		await _frames(20)
		await _save(a[1])
		net.claim = Loot.start("r1", [{"dev": "e", "name": "Eri"}, {"dev": me, "name": "Kheldar"}, {"dev": "c", "name": "Cuprum"}], items.duplicate(true), Time.get_unix_time_from_system())
		net.claim_changed.emit()
		await _frames(10)
		await _save(a[1].replace(".png", "-wait.png"))
		load("res://ui/reward_card.gd").showing(self).close()
		load("res://ui/loot_strip.gd").follow(self, net)
		await _frames(20)
		await _save(a[1].replace(".png", "-strip.png"))
		# Two players, round 2: Kheldar went last, so goes first ("again").
		var c2: Dictionary = Loot.start("r1", [{"dev": "g", "name": "Gwark"}, {"dev": me, "name": "Kheldar"}], items.duplicate(true), Time.get_unix_time_from_system())
		Loot.claim(c2, "g", "g-scimitar", "Scimitar", Time.get_unix_time_from_system())
		Loot.claim(c2, me, "g-shortbow", "Shortbow", Time.get_unix_time_from_system())
		net.claim = c2
		net.claim_changed.emit()
		await _frames(20)
		await _save(a[1].replace(".png", "-strip-again.png"))
		load("res://ui/reward_card.gd").came(self, {"claim_only": true, "rid": "r1", "at": Time.get_unix_time_from_system()}, net)
		await _frames(20)
		await _save(a[1].replace(".png", "-again.png"))
	elif a[0] == "claimdm":
		var Loot = load("res://core/loot.gd")
		var rec := {"map": a[2], "grid": {"across": 30, "down": 20}, "tokens": []}
		var mv = load("res://ui/map_view.gd").new().setup({"maps": [rec]}, load("res://ui/themes.gd").get_theme("obsidian"))
		K.full(mv)
		root.add_child(mv)
		var net = Net.get_net(self)
		net.ch = {"state": {}}
		var who := [{"dev": "e", "name": "Eri", "on": true}, {"dev": "k", "name": "Kheldar", "on": true}, {"dev": "c", "name": "Cuprum", "on": true}]
		var r: Dictionary = {"id": "r1", "title": "Fight · 21:38", "way": "split", "given": false, "who": who, "extra": [], "loot": [{"what": "15 gp", "coins": {"gp": 15}, "to": "party"}],
			"foes": [{"id": "g1", "name": "Goblin Warrior 1", "art": "goblin-warrior", "xp": 50, "on": true, "dmg": {}}, {"id": "g2", "name": "Goblin Warrior 2", "art": "goblin-warrior", "xp": 50, "on": true, "dmg": {}},
				{"id": "b1", "name": "Bandit", "art": "bandit", "xp": 25, "on": true, "dmg": {}}, {"id": "h1", "name": "Hobgoblin Warrior", "art": "hobgoblin-warrior", "xp": 100, "on": true, "dmg": {}}]}
		r["pool"] = Loot.build(r)
		for e in r.pool:
			if str(e.name) in ["Leather Armor", "Longbow", "Light Crossbow"]:
				e.on = false
			elif int(e.of) > 1:
				e.qty = int(e.of) - 1
		net.rewards().append(r)
		await _frames()
		load("res://ui/rewards_log.gd").toggle(mv)
		await _frames(10)
		await _save(a[1])
		r.given = true
		net.claim = Loot.start("r1", who.map(func(w): return {"dev": w.dev, "name": w.name}), Loot.in_claim(r.pool), Time.get_unix_time_from_system())
		Loot.claim(net.claim, "e", str(net.claim.items[-1].k), str(net.claim.items[-1].name), Time.get_unix_time_from_system())
		net.claim["away_turn"] = Loot.turn_key(net.claim)  # Kheldar isn't here: the count to his skip
		net.claim["away_at"] = Time.get_unix_time_from_system()
		net.claim["away_s"] = 60.0
		net.reward_changed()
		await _frames(10)
		await _save(a[1].replace(".png", "-live.png"))
		net.rewards().clear()
	else:
		pass  # the app's own scale (the window is stretched to a phone's size)
		var bg := TextureRect.new()
		bg.texture = ImageTexture.create_from_image(Image.load_from_file(a[2]))
		bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		bg.stretch_mode = TextureRect.STRETCH_SCALE
		K.full(bg)
		root.add_child(bg)
		await _frames()
		var n := {"id": "r1", "from": "Gwark", "from_dev": "g", "to": "e", "fam": "raven", "at": Time.get_unix_time_from_system(),
			"text": "Don't trust the innkeeper. Meet me by the stables after dark, and bring the map."}
		Note.came(self, n, {"ch": {"display": {"theme": "obsidian"}}})
		var t0 := Time.get_ticks_msec()
		while Time.get_ticks_msec() - t0 < 900:
			await process_frame
		await _save(a[1].replace(".png", "-fly.png"))
		while Time.get_ticks_msec() - t0 < 1500:
			await process_frame
		await _save(a[1].replace(".png", "-drop.png"))
		while Time.get_ticks_msec() - t0 < 3600:
			await process_frame
		await _save(a[1])
	quit()
