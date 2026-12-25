# Pictures of what else a hit can do (ui/after_hit.gd): the player's card, the DM's rows under a hit, and a deflected
# attack thrown back (the user's pick A, 2026-12-25).
# godot-offscreen.sh 1000x700 env HOME=/tmp/x … godot --path . -s res://tests/render_after.gd -- OUT.png WHAT WxH [SCALE] [THEME]
# WHAT: ask (nothing picked), pick, old (2014), dm, dmsaved (the CON save made), order (the turn order after it), back
# (thrown back, two near), back14; a rogue's Cunning Strike (ui/cunning.gd): cunask (no kit), cun, cun14, and the DM's
# card, cundm, cunout. W x H in the app's units (412x915: a phone).
extends SceneTree

const K := preload("res://ui/kit.gd")
const Check := preload("res://tests/after_hit_check.gd")
const Themes := preload("res://ui/themes.gd")
const HitCard := preload("res://ui/hit_card.gd")

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	OS.low_processor_usage_mode = false
	var a := OS.get_cmdline_user_args()
	var what: String = a[1]
	K.S = float(a[3]) if a.size() > 3 else 2.0
	var th: String = a[4] if a.size() > 4 else "obsidian"
	var t: Dictionary = Themes.get_theme(th)
	var size := Vector2i(Vector2(int(a[2].get_slice("x", 0)), int(a[2].get_slice("x", 1))) * K.S)
	var vp := SubViewport.new()
	vp.size = size
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	root.size = size
	var net = load("res://core/table_net.gd").get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.save_cb = func(): pass
	var ck = Check.new()
	ck.out = a[0].get_base_dir()
	var y := "2014" if what in ["old", "back14"] else "2024"
	var feats := ["Stunning Strike", "Open Hand Technique"]
	if what.begins_with("back"):
		feats = ["Deflect Missiles" if y == "2014" else "Deflect Attacks"]
	var me: Dictionary = Check.monk(5, y, feats, 1)
	var Rogue := load("res://tests/cunning_check.gd")
	if what.begins_with("cun"):
		me = Rogue.rogue(14 if what == "cun14" else 5, "2024", [Rogue.KIT] if what != "cunask" else [])
	me["display"] = {"theme": th}
	ck.table_of(net, me)
	net.lock_off = true
	me.maps[0].tokens[1].merge({"name": "Bandit Captain", "art": "bandit-captain"}, true)
	me.maps[0].tokens[2].merge({"name": "Bandit", "art": "bandit"}, true)
	var bg := ColorRect.new()
	bg.color = t.bg.fill
	K.full(bg)
	vp.add_child(bg)
	var sh = load("res://ui/sheet.gd").new().setup(me)
	vp.add_child(sh)
	sh.size = Vector2(size)
	for i in 20:
		await process_frame
	var before := root.get_children()
	match what:
		"ask", "pick", "old":
			var atk: Dictionary = ck.atk(me, "Unarmed Strike")
			sh._after_ask({"name": "Unarmed Strike", "a": atk, "at": {"turns": true, "flurry": true}, "turn": "x:1", "ms": Time.get_ticks_msec(), "seen": [], "tg": net.my_target().duplicate(), "log": "l1", "said": "9 bludgeoning"})
			for i in 10:
				await process_frame
			if what != "ask":
				for n in ["Do_Stun", "Do_Topple"]:
					ck.tap(root.find_child(n, true, false))
					for i in 3:
						await process_frame
		"cunask", "cun", "cun14":
			var w := {"name": "Rapier", "n": 7 if what == "cun14" else 3, "crit": false, "typ": "piercing", "why": "Holt is beside it", "iff": false, "wm": "", "turn": "x:1", "off": false,
				"ms": Time.get_ticks_msec(), "seen": [], "tg": net.my_target().duplicate()}
			sh._sneak_ask(w)
			for i in 10:
				await process_frame
			for n in {"cun": ["Do_Trip"], "cun14": ["Do_Trip", "Do_Dazed"]}.get(what, []):
				ck.tap(root.find_child(n, true, false))
				for i in 3:
					await process_frame
		"cundm", "cunout":
			sh.queue_free()
			ck._dm_table(net, [Check.tok("og", "Bandit Captain", "bandit-captain", 11, 10, {"hp": 65, "hp_max": 65, "ac": 15})])
			net.sheets["dev1"] = me
			var base := {"who": "Eri", "dev": "dev1", "to_id": "og", "nofx": true, "type": "piercing"}
			HitCard.player_attack(self, t, base.merged({"attack": "Rapier", "dmg": 9, "roll": 19, "log": "hit1"}), net)
			HitCard.player_attack(self, t, base.merged({"attack": "Sneak Attack", "dmg": 14, "log": "sn1", "after": {"on": "", "do": (["Poison", "Trip"] if what == "cundm" else ["Knock", "Trip"]).map(func(p): return {"p": p, "dc": 30, "y24": true})}}), net)
			for i in 10:
				await process_frame
		"back", "back14":
			net.fight.cur = "g1"
			var far := y == "2014"
			HitCard.hit(self, me, {"id": "h1", "from": "Bandit Captain", "from_id": "g1", "attack": "Hand Crossbow" if far else "Scimitar", "kind": "ranged" if far else "melee", "type": "piercing" if far else "slashing", "taken": 3, "dmg": 3, "hp_was": 30, "hp": 27})
			for i in 5:
				await process_frame
			for l in root.find_children("*", "Label", true, false):
				if l.text == feats[0]:
					ck.tap(ck._up(l))
					break
			for i in 10:
				await process_frame
		"dm", "dmsaved", "order":
			sh.queue_free()
			var big := Check.tok("og", "Bandit Captain", "bandit-captain", 11, 10, {"hp": 65, "hp_max": 65, "ac": 15})
			ck._dm_table(net, [big])
			net.sheets["dev1"] = me
			var base := {"who": "Eri", "dev": "dev1", "to_id": "og", "nofx": true}
			HitCard.player_attack(self, t, base.merged({"attack": "Unarmed Strike", "dmg": 9, "type": "bludgeoning", "roll": 19, "log": "hit1"}), net)
			var dc := 30 if what != "dmsaved" else 1
			HitCard.player_attack(self, t, base.merged({"attack": "Stunning Strike and Topple", "dmg": 0, "type": "", "after": {"on": "hit1", "do": [{"p": "Stun", "dc": dc, "y24": true}, {"p": "Push", "dc": 14, "y24": true}, {"p": "Addle", "dc": 14, "y24": true}]}}), net)
			if what == "order":
				for c in root.get_children():
					if c.name == "HitCards":
						c.queue_free()
				var ui = load("res://ui/turn_ui.gd").new()
				vp.add_child(ui)
				ui.size = Vector2(size)
				ui.set_character(net.ch, th)
				ui.active = true
				ui._set_tracker("list")
				ui.mark_dirty()
	for i in 6:
		await process_frame
	for c in root.get_children():  # what opened over the window
		if not c in before and c != vp and (c is Control or c is CanvasLayer):
			if c is CanvasLayer:
				for x in c.get_children():
					if x is Control:
						x.reparent(vp)
			else:
				c.reparent(vp)
				c.size = Vector2(size)
	for i in 40:
		await process_frame
	await RenderingServer.frame_post_draw
	vp.get_texture().get_image().save_png(a[0])
	print("wrote ", a[0])
	net.role = ""
	quit()
