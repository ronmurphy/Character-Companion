# Pictures of what else a hit can do (ui/after_hit.gd): the player's card, the DM's rows under a hit, and a deflected
# attack thrown back (the user's pick A, 2026-12-25).
# godot-offscreen.sh 1000x700 env HOME=/tmp/x … godot --path . -s res://tests/render_after.gd -- OUT.png WHAT WxH [SCALE] [THEME]
# WHAT: ask (nothing picked), pick, old (2014), dm, dmsaved (the CON save made), order (the turn order after it), back
# (thrown back, two near), back14; a rogue's Cunning Strike (ui/cunning.gd): cunask (no kit), cun, cun14, and the DM's
# card, cundm, cunout; an item's charges (core/item_hit.gd, with tests/item_hit_check.gd's hero): strike, wither, storm,
# monkstaff (beside a monk's), bow (the Attacks card), bowturn (the turn's list), slay (is it one?), last (the d20), and
# the DM's, witherdm, slaydm. W x H in the app's units (412x915: a phone).
extends SceneTree

const K := preload("res://ui/kit.gd")
const Check := preload("res://tests/after_hit_check.gd")
const Themes := preload("res://ui/themes.gd")
const HitCard := preload("res://ui/hit_card.gd")
const Play := preload("res://core/play.gd")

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
	var Item = load("res://tests/item_hit_check.gd")
	var held: String = {"strike": "Staff of Striking", "monkstaff": "Staff of Striking", "last": "Staff of Striking", "wither": "Staff of Withering", "witherdm": "Staff of Withering", "storm": "Staff of Thunder and Lightning"}.get(what, "")
	if held != "" or what.begins_with("bow") or what.begins_with("slay"):
		var m2: Dictionary = Item.armed([held if held != "" else "Longbow"], "2024")
		m2.identity["name"] = "Wren"
		Play.add_item(m2, {"name": "Arrows", "quantity": 18, "type": "Ammunition"})
		Play.add_item(m2, {"name": "Arrows, +1", "quantity": 5, "type": "Ammunition", "magic": true})
		Play.add_item(m2, {"name": "Arrow of Dragon Slaying", "quantity": 1, "type": "Ammunition", "magic": true})
		if held == "Staff of Striking":
			Item.it_of(m2, held).charges["used"] = 3
		if what == "monkstaff":
			me.items = m2.items
		else:
			me = m2
		if what.begins_with("bow"):
			load("res://core/ammo.gd").pick(me, "arrows", str(Item.it_of(me, "Arrows, +1").id))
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
		"strike", "wither", "storm", "monkstaff":
			sh._after_ask({"name": held, "a": ck.atk(me, held).merged({"monk": what == "monkstaff"}, true), "at": {"turns": true}, "turn": "", "ms": Time.get_ticks_msec(), "seen": [], "tg": net.my_target().duplicate(), "log": "l1", "said": "9 bludgeoning"})
			for i in 10:
				await process_frame
			for n in {"strike": ["Item_force2"], "wither": ["Item_wither1"], "storm": ["Item_storm"], "monkstaff": ["Do_Stun", "Item_force1"]}[what]:
				ck.tap(root.find_child(n, true, false))
				for i in 3:
					await process_frame
		"last":
			var it: Dictionary = Item.it_of(me, held)
			it.charges["used"] = int(it.charges.max)
			sh._last_charge(str(it.id))
		"bow":
			for x in sh.find_children("*", "ScrollContainer", true, false):
				x.scroll_vertical = 100000
		"bowturn":
			var ui = load("res://ui/turn_ui.gd").new()
			vp.add_child(ui)
			ui.size = Vector2(size)
			ui.set_character(me, th)
			ui.active = true
			for i in 5:
				await process_frame
			ui._attack_list()
		"slay":
			me.maps[0].tokens[1].merge({"name": "Winged Shadow", "art": ""}, true)
			sh._slay_ask({"name": "Longbow", "m": load("res://core/ammo.gd").magic_of({"name": "Arrow of Dragon Slaying"}), "ms": Time.get_ticks_msec(), "seen": [], "tg": net.my_target().duplicate()})
		"witherdm", "slaydm":
			sh.queue_free()
			var drake: bool = what == "slaydm"
			ck._dm_table(net, [Check.tok("og", "Young Red Dragon", "young-red-dragon", 11, 10, {"hp": 178, "hp_max": 178, "ac": 18}) if drake else Check.tok("og", "Bandit Captain", "bandit-captain", 11, 10, {"hp": 65, "hp_max": 65, "ac": 15})])
			net.sheets["dev1"] = me
			var b0 := {"who": "Wren", "dev": "dev1", "to_id": "og", "nofx": true}
			HitCard.player_attack(self, t, b0.merged({"attack": "Longbow" if drake else held, "dmg": 9, "type": "piercing" if drake else "bludgeoning", "roll": 21, "log": "hit1"}), net)
			if drake:
				HitCard.player_attack(self, t, b0.merged({"attack": "Arrow of Dragon Slaying", "dmg": 33, "type": "force", "save": true, "save_ab": "con", "dc": 17, "half": true, "magic": true, "slays": "dragon"}), net)
			else:
				HitCard.player_attack(self, t, b0.merged({"attack": "Staff of Withering, 1 charge", "dmg": 12, "type": "necrotic", "log": "sn1", "after": {"on": "", "do": [{"p": "Wither", "dc": 25, "y24": true, "name": "Withering"}]}}), net)
			for i in 10:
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
