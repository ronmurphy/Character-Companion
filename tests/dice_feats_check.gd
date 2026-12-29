# The dice skins earned by feats (core/dice_feats.gd, ui/dice_moment.gd): what counts and what doesn't,
# the card as the dice land, Wear it, the History line, the others' banner once the turn is over, the
# locked tiles. The user's picks, 2026-12-21 (dice-rewards-options.jpg: D, A's tiles, C).
# godot --headless --path . -s res://tests/dice_feats_check.gd
extends SceneTree

const Hand := preload("res://ui/dice_hand.gd")
const Feats := preload("res://core/dice_feats.gd")
const Looks := preload("res://core/dice_looks.gd")
const Moment := preload("res://ui/dice_moment.gd")
const TableNet := preload("res://core/table_net.gd")
const Fight := preload("res://core/fight.gd")

var failed := 0

func ok(name: String, cond: bool, got = null) -> void:
	print(("PASS " if cond else "FAIL ") + name + ("" if cond else "  got: " + str(got)))
	if not cond:
		failed += 1

func _initialize() -> void:
	load("res://tests/roll_tap.gd").on(self)  # the roll box's Roll, pressed
	_run.call_deferred()

func _frames(n := 4) -> void:
	for i in n:
		await process_frame

func _land() -> void:
	for tr in root.get_children().filter(func(c): return c is CanvasLayer and c.get("dice") is Array and not c.is_queued_for_deletion()):
		tr._t = tr._rest
	await _frames(8)  # (after a throw the card gives the damage's box three frames to come up first)

func _clear() -> void:
	for tr in root.get_children().filter(func(c): return c is CanvasLayer and c.get("dice") is Array):
		tr.free()

func _tap(c: Control) -> void:
	for held in [true, false]:
		var mb := InputEventMouseButton.new()
		mb.button_index = MOUSE_BUTTON_LEFT
		mb.pressed = held
		c.gui_input.emit(mb)

func _said(text: String) -> bool:
	return root.find_children("*", "Label", true, false).any(func(l): return str(l.text).contains(text) and l.is_visible_in_tree())

func _forget() -> void:
	var cf := ConfigFile.new()
	cf.load(Feats.PREFS)
	cf.set_value("app", "dice_earned", "")
	cf.save(Feats.PREFS)

func _hero(id: String) -> Dictionary:
	return {"id": id, "meta": {"rules": "2014"}, "identity": {"name": "Eri"}, "classes": [{"name": "Fighter", "level": 5, "hitDie": 10}],
		"abilities": {"str": {"base": 16}, "con": {"base": 14}}, "items": [], "spells": [], "features": [], "hp": {"base": 44}, "state": {}}

func _run() -> void:
	await _frames(1)
	# ---- the feats ----
	ok("fourteen feats: the engraved gold, the gemstones, and one for each skin", Feats.FEATS.keys() == ["engraved", "gems"] + Looks.SKINS.keys(), Feats.FEATS.keys())
	var c := _hero("c")
	ok("the first roll at a table: Wood grain", Feats.d20(c, 7, "check") == ["wood"])
	ok("…once", Feats.d20(c, 7, "check").is_empty())
	ok("a 20: nothing yet", Feats.d20(c, 20, "attack").is_empty())
	ok("another right after: Gold leaf", Feats.d20(c, 20, "check") == ["goldleaf"])
	ok("a 20 on a spell attack: Arcane runes", Feats.d20(c, 20, "attack", true) == ["runes"])
	ok("a 20 on a death save: Phoenix", Feats.d20(c, 20, "death") == ["phoenix"])
	var e := _hero("e")
	Feats.d20(e, 20, "check")
	Feats.d20(e, 5, "check")
	ok("a roll between two 20s: no Gold leaf", Feats.d20(e, 20, "check").is_empty() and not ("goldleaf" in Feats.earned(e)), Feats.earned(e))
	Feats.d20(e, 5, "check")
	ok("a 20 in one fight, a 1 in the next: no Marble", Feats.d20(e, 20, "attack", false, "f1").is_empty() and Feats.d20(e, 1, "attack", false, "f2").is_empty())
	ok("…both in one: Marble", Feats.d20(e, 20, "save", false, "f2") == ["marble"])
	var g := _hero("g")
	var when := []
	for i in 20:
		Feats.d20(g, 5, "check")
		if "dragon" in Feats.d20(g, 20, "check"):
			when.append(i + 1)
	ok("the 20th natural 20: Dragon scale", when == [20], when)
	for i in 9:
		Feats.d20(g, 1, "check")
	ok("nine 1s: how far, in words", Feats.progress(g, "cracked") == [9, 10] and Feats.said(g, "cracked") == "10 natural 1s · 9 so far", Feats.said(g, "cracked"))
	ok("the tenth: Cracked bone", Feats.d20(g, 1, "check") == ["cracked"])
	for i in 24:
		Feats.d20(g, 9, "save")
	ok("the 25th saving throw: Warded stone", Feats.d20(g, 9, "save") == ["stone"], Feats.progress(g, "stone"))
	var n: int = g.dice.n.rolls
	for i in 499 - n:
		Feats.d20(g, 9, "check")
	ok("the 500th roll: Starfield", Feats.d20(g, 9, "check") == ["stars"], g.dice.n)
	var h := _hero("h")
	Feats.d20(h, 9, "check")
	ok("a longsword's d8 at 7: nothing", Feats.damage(h, [[8, 7]], 1).is_empty())
	ok("…at 8: Honed steel, and one die isn't Molten", Feats.damage(h, [[8, 8]], 1) == ["steel"])
	ok("a greatsword's 6 and 5: no Molten", Feats.damage(h, [[6, 6], [6, 5]], 2).is_empty())
	ok("6 and 6, with a rider's d4 at 2: not every die", Feats.damage(h, [[6, 6], [6, 6], [4, 2]], 2).is_empty())
	ok("6 and 6: Molten", Feats.damage(h, [[6, 6], [6, 6]], 2) == ["molten"])
	var sp := _hero("sp")
	Feats.d20(sp, 9, "check")
	ok("a spell's die at its top isn't a weapon's", Feats.damage(sp, [[10, 10]], 0).is_empty())
	for i in 24:
		Feats.kill(sp)
	ok("25 last blows: Blood moon", Feats.kill(sp, -1).is_empty() and Feats.kill(sp).is_empty() and Feats.kill(sp) == ["bloodmoon"], sp.dice.n)
	var tr := _hero("tr")
	ok("99 gp, 9 sp and 9 cp: not 100 gold pieces yet", Feats.loot(tr, {"gp": 99, "sp": 9, "cp": 9}).is_empty() and Feats.progress(tr, "engraved") == [99, 100] and Feats.said(tr, "engraved") == "100 gold pieces collected · 99 so far", Feats.said(tr, "engraved"))
	ok("…one copper more: Engraved gold", Feats.loot(tr, {"cp": 1}) == ["engraved"] and Feats.progress(tr, "engraved") == [100, 100], tr.dice)
	ok("10 pp are 100 gp", Feats.loot(_hero("pp"), {"pp": 10}) == ["engraved"])
	ok("nine treasures, one taken back, two more: Gemstones", Feats.loot(tr, {}, 9).is_empty() and Feats.loot(tr, {}, 1, -1).is_empty() and Feats.loot(tr, {}, 1).is_empty() and Feats.loot(tr, {}, 1) == ["gems"], tr.dice)
	var junk := {"dice": {"n": "?", "earned": ["dragon", "nonsense", 4], "fight": 3, "last20": "x"}}
	ok("nonsense in a file: only what's a skin, and no error", Feats.earned(junk) == ["dragon"] and Feats.d20(junk, 20, "check", false, "f") == ["wood"], junk)
	var back: Dictionary = JSON.parse_string(JSON.stringify(g))
	ok("saved and read again: the same", Feats.earned(back) == Feats.earned(g) and Feats.progress(back, "stone") == [25, 25] and Feats.progress(back, "bloodmoon") == [0, 25])
	# ---- on the sheet: only at a table ----
	Hand.force = true
	Hand.set_pref("dice3d", "on")
	_forget()
	var p := _hero("p")
	var net = TableNet.get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.role = ""
	net.ch = p
	var sh = load("res://ui/sheet.gd").new().setup(p)
	root.add_child(sh)
	await _frames()
	sh._roll_check("Athletics check", 6, "check", "str")
	await _frames(2)
	await _land()
	ok("a roll with no table: not counted", not p.has("dice") or not p.dice.has("n"), p.get("dice"))
	_clear()
	net.role = "guest"
	net._tcp = StreamPeerTCP.new()
	sh._roll_check("Athletics check", 6, "check", "str")
	await _frames(3)
	ok("at a table: counted at once, no card while the die rolls", int(p.dice.n.rolls) == 1 and not root.has_node("DiceMoment"), p.get("dice"))
	await _land()
	var card = root.get_node_or_null("DiceMoment")
	ok("it lands: New skin: Wood grain, inside the screen", card != null and _said("New skin: Wood grain") and _said("Your first game at a table") and root.get_visible_rect().encloses(card.get_node("Card").get_global_rect()), card.get_node("Card").get_global_rect() if card != null else null)
	var feats: Array = net.combat_log.filter(func(x): return str(x.get("k", "")) == "feat")
	ok("History has it, for everyone", feats.size() == 1 and str(feats[0].who) == "Eri" and load("res://ui/combat_log.gd").words(feats[0], sh.t).slice(0, 2) == ["Eri earned Wood grain", "Your first game at a table"], feats)
	ok("no banner on the one's own screen", not root.has_node("DiceBanner"))
	if card != null:
		_tap(card.find_child("Later", true, false))
		await _frames(3)
	ok("Later: gone, the dice as they were", not root.has_node("DiceMoment") and not p.dice.has("look"))
	_clear()
	# An attack: the weapon's own dice, typed ones too; the sheet isn't sent again for a count.
	ok("the counts aren't sent with the sheet", not TableNet.sheet_of(p).has("dice"))
	var sword := {"name": "Longsword", "kind": "weapon", "toHit": 6, "damage": "1d8+3 slashing", "ab": "str"}
	# (The two that lucky real dice could win on the way are theirs already: their cards came between, one run in fifty.)
	p.dice["earned"] = Feats.earned(p) + ["goldleaf", "marble"].filter(func(id): return not (id in Feats.earned(p)))
	for i in 200:
		if "steel" in Feats.earned(p):
			break
		await sh.rail_attack(sword)
		await _frames(1)
	await _land()
	# Two natural 20s on the way (real dice) earn Gold leaf too, and its card comes first: past it.
	for i in 3:
		var up = root.get_node_or_null("DiceMoment")
		if up == null or _said("New skin: Honed steel"):
			break
		_tap(up.find_child("Later", true, false))
		await _frames(4)
	ok("top damage on the longsword's d8: Honed steel's card", "steel" in Feats.earned(p) and _said("New skin: Honed steel"), p.dice)
	# (the others that came up in those attacks wait their turn)
	for i in 6:
		var m = root.get_node_or_null("DiceMoment")
		if m == null:
			break
		var steel := _said("New skin: Honed steel")
		_tap(m.find_child("WearIt" if steel else "Later", true, false))
		await _frames(3)
		if steel:
			ok("Wear it: worn, and a throw shows them", str(p.dice.look) == "steel" and root.get_children().any(func(x): return x is CanvasLayer and x.get("dice") is Array and not x.is_queued_for_deletion() and x.dice[0].look == "steel"), p.dice.get("look"))
	ok("every card answered", not root.has_node("DiceMoment"))
	_clear()
	var typed := _hero("typed")
	net.ch = typed
	Moment.damage(self, typed, null, [[6, 0], [6, 0]], 2)
	sh.ch = typed
	sh._feat_typed(2, 6, 12, 2)
	ok("real dice typed: 12 on 2d6 is both at the top", "molten" in Feats.earned(typed) and "steel" in Feats.earned(typed), typed.dice)
	sh.ch = p
	net.ch = p
	await _frames(3)
	for i in 6:
		if root.has_node("DiceMoment"):
			_tap(root.get_node("DiceMoment").find_child("Later", true, false))
			await _frames(3)
	# The agent's rolls and another character's sheet: not counted.
	var was := int(p.dice.n.rolls)
	var desk = load("res://core/agent_desk.gd").new()
	desk.ch = p
	load("res://core/agent_tools.gd").run(desk, "check", {"what": "Strength check"})
	Moment.d20(self, _hero("someone else"), null, 20, "check")
	ok("the agent's check, another character's sheet: not counted", int(p.dice.n.rolls) == was, p.dice.n)
	# An attack's 20 and its damage, one throw, a skin each (2026-12-21: the second was dropped).
	_forget()
	var both := _hero("both")
	net.ch = both
	Feats.d20(both, 20, "check")
	both.dice.earned = []
	var hand := Hand.new()
	hand.add(20, 20)
	hand.add(8, 8)
	hand.throw(self, {"look": "theme:obsidian", "at": root.get_visible_rect().get_center()})
	Moment.d20(self, both, hand, 20, "attack")
	Moment.damage(self, both, hand, [[8, 8]], 1)
	await _frames(3)
	ok("both wait for the throw", hand.rolling() and not root.has_node("DiceMoment"))
	await _land()
	var cards := []
	for i in 6:
		if root.has_node("DiceMoment"):
			cards.append_array(["Gold leaf", "Honed steel"].filter(func(n): return _said("New skin: " + n)))
			_tap(root.get_node("DiceMoment").find_child("Later", true, false))
			await _frames(3)
	ok("the 20's skin and the damage's: a card each", cards == ["Gold leaf", "Honed steel"], cards)
	_clear()
	# Two in one roll: one card after the other.
	_forget()
	var two := _hero("two")
	net.ch = two
	Feats.d20(two, 20, "check")
	two.dice.earned = []
	Moment.d20(self, two, null, 20, "death")
	await _frames(3)
	ok("three at once: the first card", _said("New skin: Phoenix") and not _said("New skin: Gold leaf"))
	_tap(root.get_node("DiceMoment").find_child("Later", true, false))
	await _frames(3)
	ok("…then the next", _said("New skin: Gold leaf"))
	for i in 3:
		if root.has_node("DiceMoment"):
			_tap(root.get_node("DiceMoment").find_child("Later", true, false))
			await _frames(3)
	# The next character on this device: it may wear them, and earns them for itself with no fuss.
	var nyx := _hero("nyx")
	net.ch = nyx
	ok("another character here may wear them", Feats.open_to(nyx) == ["phoenix", "goldleaf", "wood"] and Feats.earned(nyx).is_empty(), Feats.open_to(nyx))
	Moment.d20(self, nyx, null, 8, "check")
	await _frames(3)
	ok("…and earning one again is quiet, kept in its own file", Feats.earned(nyx) == ["wood"] and not root.has_node("DiceMoment"), Feats.earned(nyx))
	# ---- treasure: the DM's rewards, a thing claimed, Receive ----
	_forget()
	var rich := _hero("rich")
	net.ch = rich
	sh.ch = rich
	var Card = load("res://ui/reward_card.gd")
	net._reward_in({"id": "r1", "xp": 0, "coins": {"gp": 60, "sp": 50}, "items": [{"name": "Potion of Healing", "qty": 3}, {"name": "Rope", "qty": 1}]})
	ok("a reward: 65 gp and two treasures counted (three potions are one)", Feats.progress(rich, "engraved") == [65, 100] and Feats.progress(rich, "gems") == [2, 10], rich.dice)
	net._reward_in({"id": "r1", "xp": 0, "coins": {"gp": 60}})
	ok("the same one again: not twice", Feats.progress(rich, "engraved") == [65, 100], rich.dice)
	net._reward_back_in("r1")
	ok("the DM takes it back: off again", Feats.progress(rich, "engraved") == [0, 100] and Feats.progress(rich, "gems") == [0, 10], rich.dice)
	await _frames(3)
	if Card.showing(self) != null:
		Card.showing(self).close()
	await _frames(3)
	net._reward_in({"id": "r2", "xp": 0, "coins": {"pp": 12}})
	await _frames(6)
	ok("100 gp: the spoils card first, the dice wait behind it", "engraved" in Feats.earned(rich) and Card.showing(self) != null and not root.has_node("DiceMoment"), rich.dice)
	if Card.showing(self) != null:
		Card.showing(self).close()
	await create_timer(0.5).timeout
	await _frames(3)
	ok("…closed: New skin: Engraved gold", _said("New skin: Engraved gold") and _said("100 gold pieces collected"))
	if root.has_node("DiceMoment"):
		_tap(root.get_node("DiceMoment").find_child("Later", true, false))
	await _frames(3)
	var Loot = load("res://core/loot.gd")
	var role_was: String = net.role
	net.role = "host"
	net.claim = Loot.start("r3", [{"dev": net.my_id(), "name": "Eri"}], [{"k": "a", "name": "Arrow", "kind": "ammo", "qty": 1}, {"k": "b", "name": "Shield", "kind": "gear", "qty": 1}], 1000.0)
	net._claim_apply(net.my_id(), {"op": "claim", "k": "a", "as": "Arrow"})
	ok("arrows picked up again aren't treasure", Feats.progress(rich, "gems") == [0, 10] and rich["items"].any(func(i): return i.name == "Arrow"), rich.dice)
	net._claim_apply(net.my_id(), {"op": "claim", "k": "b", "as": "Shield"})
	ok("a thing claimed is", Feats.progress(rich, "gems") == [1, 10], rich.dice)
	net.role = role_was
	net.claim = {}
	var cp_was := int(rich.dice.n.cp)
	sh._pay_kind = "gp"
	sh._pay(7, "")
	ok("Receive 7 gp on the sheet: counted", int(rich.dice.n.cp) == cp_was + 700, rich.dice)
	sh._pay(7, "change")
	ok("…paying isn't", int(rich.dice.n.cp) == cp_was + 700, rich.dice)
	net.role = ""
	sh._pay(7, "")
	ok("…nor is Receive with no table", int(rich.dice.n.cp) == cp_was + 700, rich.dice)
	net.role = role_was
	rich.dice.n["treasures"] = 9
	net._reward_in({"id": "r4", "xp": 0, "coins": {}, "items": [{"name": "Lantern", "qty": 1}]})
	if Card.showing(self) != null:
		Card.showing(self).close()
	await create_timer(0.5).timeout
	await _frames(3)
	ok("the tenth: New skin: Gemstones", _said("New skin: Gemstones") and _said("Your 10th treasure"), rich.dice)
	var made: Control = load("res://ui/dice_pic.gd").of("gems", 40)
	var eye: SubViewport = made.get_child(0)
	root.add_child(made)
	ok("its picture isn't drawn in the frame it comes (it stayed empty)…", eye.render_target_update_mode == SubViewport.UPDATE_DISABLED)
	await _frames(2)
	ok("…but in the next", eye.render_target_update_mode == SubViewport.UPDATE_ONCE)
	made.free()
	_clear()
	if root.has_node("DiceMoment"):
		_tap(root.get_node("DiceMoment").find_child("WearIt", true, false))
	await _frames(1)
	var gem_throw = root.get_children().filter(func(x): return x is CanvasLayer and x.get("dice") is Array and not x.is_queued_for_deletion()).back()
	ok("Wear it: all seven are thrown", rich.dice.get("look") == "gems" and gem_throw != null and gem_throw.dice.size() == 7, rich.dice.get("look"))
	_clear()
	_forget()
	Feats.share(["phoenix", "goldleaf", "wood"])
	net.ch = nyx
	# ---- the last blow ----
	net._log_merge({"id": "k1", "k": "hit", "monster": true, "down": true, "by_dev": net.device_id(), "to": "Thug", "at": Time.get_unix_time_from_system()})
	net._log_merge({"id": "k2", "k": "hit", "monster": true, "down": true, "by_dev": "someone", "to": "Thug", "at": Time.get_unix_time_from_system()})
	net._log_merge({"id": "k1", "k": "hit", "monster": true, "down": true, "by_dev": net.device_id(), "note": "again"})
	ok("a monster my hit brought down: one, not another's, not twice", int(nyx.dice.n.kills) == 1, nyx.dice.n)
	net._log_merge({"id": "k1", "undone": true})
	ok("the DM's Undo takes it back", int(nyx.dice.n.kills) == 0, nyx.dice.n)
	# ---- the Dice row ----
	sh.ch = nyx
	nyx.dice.n["nat1"] = 7
	var row: Control = sh._dice_row(Control.new())
	root.add_child(row)
	await _frames(30)  # a picture a frame
	var open_g: Control = row.find_child("DiceLooks", true, false)
	var lock_g: Control = row.find_child("DiceLocked", true, false)
	ok("the row: seven anyone has, the three earned here, eleven locked", open_g.get_child_count() == 10 and lock_g.get_child_count() == 11 and _said("Dice achievements unlocked, 3 of 14"), [open_g.get_child_count(), lock_g.get_child_count()])
	ok("…each with its picture", (open_g.get_children() + lock_g.get_children()).all(func(x): return x.find_children("*", "TextureRect", true, false).size() == 1))
	ok("…how far: 7/10", lock_g.get_node("Dice_cracked").find_children("*", "Label", true, false).any(func(l): return l.text == "7/10"))
	_tap(lock_g.get_node("Dice_cracked"))
	ok("a tap on a locked one: what earns it, and nothing is worn", _said("Cracked bone: 10 natural 1s · 7 so far") and not nyx.dice.has("look"))
	row.free()
	sh.ch = p
	sh.free()
	# ---- on the others' screens ----
	var now := Time.get_unix_time_from_system()
	var line := {"k": "feat", "who": "Bee", "look": "dragon", "what": "Dragon scale", "how": "20 natural 20s", "dev": "bee"}
	net._log_merge(line.merged({"id": "f1", "at": now}))
	await _frames(3)
	ok("someone earned one, no map up: a line at the top", root.has_node("DiceLine") and _said("Bee earned Dragon scale"))
	root.get_node("DiceLine").free()
	net._log_merge(line.merged({"id": "f1b", "at": now, "look": "gems"}, true))
	await _frames(3)
	ok("…the gemstones too", root.has_node("DiceLine") and _said("Bee earned Gemstones"))
	if root.has_node("DiceLine"):
		root.get_node("DiceLine").free()
	Image.create(320, 320, false, Image.FORMAT_RGB8).save_png("user://feat.png")
	var toks := [{"id": "bee1", "name": "Bee", "owner": "bee", "c": 3, "r": 3}, {"id": "t1", "name": "Thug", "art": "bandit", "c": 6, "r": 3}]
	var pm := _hero("m")
	pm["maps"] = [{"map": "user://feat.png", "table": true, "named": true, "grid": {"x": 0.0, "y": 0.0, "w": 0.05, "h": 0.05, "across": 20, "down": 20}, "tokens": toks}]
	var map = load("res://ui/map_view.gd").new()
	map.setup(pm, load("res://ui/themes.gd").get_theme("obsidian"))
	map.on_save = func(): pass
	map.size = Vector2(400, 800)
	root.add_child(map)
	await _frames(3)
	net.fight = Fight.start(toks, net.device_id())
	net.fight.cur = "bee1"
	net._log_merge(line.merged({"id": "f2", "at": now}))
	await create_timer(1.0).timeout
	ok("in a fight: held back while that turn lasts", not root.has_node("DiceBanner"))
	net.fight.cur = "t1"
	await create_timer(0.8).timeout
	var b = root.get_node_or_null("DiceBanner")
	ok("the turn is over: the banner over the map, inside it", b != null and _said("Bee earned Dragon scale") and _said("20 natural 20s") and map.get_global_rect().encloses(b.get_node("Banner").get_global_rect()), b.get_node("Banner").get_global_rect() if b != null else null)
	ok("…taps go through it", b != null and ([b.get_node("Banner")] + b.find_children("*", "Control", true, false)).all(func(x): return x.mouse_filter == Control.MOUSE_FILTER_IGNORE))
	await create_timer(3.6).timeout
	ok("…and it's gone after 3 seconds", not root.has_node("DiceBanner"))
	net._log_merge(line.merged({"id": "f3", "at": now - 4000}))
	net._log_merge(line.merged({"id": "f4", "at": now, "look": "nonsense"}))
	net.fight = {}
	net.combat_log = []
	map.free()
	net.role = ""
	print("dice_feats_check: %d failed" % failed)
	quit(1 if failed else 0)
