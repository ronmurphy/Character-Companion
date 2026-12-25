# Equipment (core/srd_items.gd, core/engine.gd, core/play.gd, core/gear_use.gd, ui/turn_ui.gd, ui/sheet.gd,
# ui/hit_card.gd): what the SRD read of section 7 found wrong (docs/srd/07-equipment.md, 2026-12-25).
# With tests/mastery_check.gd's table and helpers. Through tests/all.sh (equipment): its own settings. -- OUT_DIR
extends "res://tests/mastery_check.gd"

const Play := preload("res://core/play.gd")
const SRD := preload("res://core/srd_items.gd")
const GearUse := preload("res://core/gear_use.gd")
const Bonus := preload("res://core/bonus.gd")
const Pdf := preload("res://core/import_pdf.gd")
const U := preload("res://core/util.gd")
const ALL_OF_THEM := 72

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	out = args[0] if args.size() else "/tmp"
	_lists()
	_packs()
	_attacks()
	await _pack_page()
	await _kit()
	await _throws("2014")
	await _throws("2024")
	await _net_row()
	await _loading()
	await _holy()
	if ran != ALL_OF_THEM:
		print("FAIL %d checks ran, not %d: one crashed on the way (or ALL_OF_THEM is old)" % [ran, ALL_OF_THEM])
		failed += 1
	print("equipment: %d failed" % failed)
	quit(1 if failed else 0)

func _lists() -> void:
	var nums := func(n: String, y: String) -> Array:
		var w: Dictionary = SRD.find(n, y).get("weapon", {})
		return [w.get("damage"), str(U.orv(w.get("versatile"), "")), w.get("properties")]
	ok("2024's Lance: 1d10, Heavy, Reach, Two-Handed", nums.call("Lance", "2024") == ["1d10", "", ["Heavy", "Reach", "Two-Handed"]], nums.call("Lance", "2024"))
	ok("…Trident 1d8 (1d10), War Pick and Warhammer Versatile", [nums.call("Trident", "2024")[0], nums.call("Trident", "2024")[1]] == ["1d8", "1d10"]
		and "Versatile" in nums.call("War Pick", "2024")[2] and nums.call("War Pick", "2024")[1] == "1d10" and SRD.find("Warhammer", "2024").weight == 5.0, [nums.call("Trident", "2024"), nums.call("War Pick", "2024")])
	ok("…2014's stay: Lance 1d12, Trident 1d6", nums.call("Lance", "2014")[0] == "1d12" and nums.call("Trident", "2014")[0] == "1d6" and not "Versatile" in nums.call("War Pick", "2014")[2])
	ok("…a 2024 magic Trident has them too", SRD.find("+1 Trident", "2024").get("weapon", {}).get("damage") == "1d8" or SRD.find("Trident +1", "2024").get("weapon", {}).get("damage") == "1d8" or SRD.find("Trident of Fish Command", "2024").get("weapon", {}).get("damage") == "1d8",
		SRD.all("2024").filter(func(e): return str(e.name).contains("Trident")).map(func(e): return [e.name, e.get("weapon", {}).get("damage")]))
	var row := {"name": "Trident", "qty": 1, "weight": 4.0, "attuned": false}
	ok("…and one from a 2024 character's PDF", Pdf._item(row, 0, {}, "2024").weapon.damage == "1d8" and Pdf._item(row, 0, {}).weapon.damage == "1d6")
	ok("2024's Net is gear, 2014's a weapon", not SRD.find("Net", "2024").has("weapon") and str(SRD.find("Net", "2024").get("type", "")) == "Gear" and SRD.find("Net", "2014").has("weapon"), SRD.find("Net", "2024"))
	ok("2024 has one Rope, 5 lb, 1 gp; 2014 hempen and silk", SRD.find("Rope", "2024").weight == 5.0 and SRD.all("2024").filter(func(e): return str(e.name) == "Rope" or str(e.name).begins_with("Rope,")).size() == 1
		and SRD.all("2014").filter(func(e): return str(e.name).begins_with("Rope,")).size() == 2,
		SRD.all("2014").map(func(e): return e.name).filter(func(n): return n.begins_with("Rope")))
	ok("…a hempen one from an older table's loot: the Rope's numbers, its own name", SRD.find("Rope, hempen (50 feet)", "2024").get("weight") == 5.0 and SRD.find("Rope, hempen (50 feet)", "2024").name == "Rope, hempen (50 feet)"
		and SRD.find("Rope", "2014").get("weight") == 10.0)
	for y in ["2014", "2024"]:
		var c := hero("Fighter", 5, [], y)
		var kit = Play.item(c, Play.add_item(c, SRD.find("Healer's Kit", y)))
		ok("%s: a new Healer's Kit has ten uses, back on no rest" % y, int(kit.charges.max) == 10 and str(kit.charges.reset) == "other", kit.charges)
		ok("…Holy Water %s" % ("2d8" if y == "2024" else "2d6"), SRD.use_of({"name": "Holy Water (flask)"}, y).roll == ("2d8" if y == "2024" else "2d6"))
	ok("a kit from a PDF comes back on no rest either", str(Pdf._item({"name": "Healer's Kit", "qty": 1, "weight": 3.0, "attuned": false}, 0, {}).charges.reset) == "other")

static func lb(c: Dictionary) -> float:
	var n := 0.0
	for i in c.items:
		n += float(i.weight) * int(i.quantity)
	return n

func _packs() -> void:
	for y in ["2014", "2024"]:
		var wrong := []
		for pk in SRD.PACKS:
			var c := hero("Fighter", 5, [], y)
			var e: Dictionary = SRD.find(pk, y)
			var id := Play.add_item(c, e)
			var box = Play.item(c, id)
			var inside: Array = c.items.filter(func(i): return str(i.get("containerId")) == id)
			var ids := {}
			for i in c.items:
				ids[i.id] = true
			var strange: Array = SRD.PACK_ITEMS[pk][y].filter(func(x): return x.size() < 3 and SRD.find(x[0], y).is_empty())
			if not U.truthy(box.isContainer) or inside.size() != c.items.size() - 1 or ids.size() != c.items.size() or absf(lb(c) - float(e.weight)) > 0.01 or strange.size():
				wrong.append([pk, lb(c), e.weight, strange])
		ok("%s: each pack comes as its container and its things, weighing the same in all" % y, wrong.is_empty(), wrong)
	var c14 := hero("Fighter", 5, [], "2014")
	Play.add_item(c14, SRD.find("Explorer's Pack", "2014").merged({"quantity": 2}, true))
	var has := func(c: Dictionary, n: String) -> int:
		for i in c.items:
			if str(i.name) == n:
				return int(i.quantity)
		return 0
	ok("two of them: two of everything", has.call(c14, "Torch") == 20 and has.call(c14, "Backpack") == 2, c14.items.map(func(i): return [i.name, i.quantity]))
	ok("2014's has rope and a mess kit, 2024's two flasks of oil", has.call(c14, "Mess Kit") == 2 and has.call(c14, "Oil (flask)") == 0
		and SRD.pack_items({"name": "Explorer's Pack"}, "2024").any(func(i): return i.name == "Oil (flask)" and i.quantity == 2))
	# One that was a single item, with a player's words on it.
	var old := {"id": "p1", "name": "Explorer’s Pack", "quantity": 1, "weight": 59.0, "containerId": "bag", "equipped": false, "description": "Has %s. Mum's old one." % SRD.PACKS["Explorer's Pack"]["2014"][2]}
	var c := hero("Fighter", 5, [{"id": "bag", "name": "Sack", "quantity": 1, "weight": 0.5, "isContainer": true}, old], "2024")
	ok("an old one unpacks, once", Play.unpack(c, "p1") and Play.item(c, "p1") == null and not Play.unpack(c, "p1") and not Play.unpack(c, "bag"))
	var bp: Dictionary = c.items.filter(func(i): return i.name == "Backpack")[0]
	ok("…by its own text's year, its words kept on the backpack, where the pack was", has.call(c, "Mess Kit") == 1 and str(bp.description) == "Mum's old one." and str(bp.containerId) == "bag" and absf(lb(c) - 59.5) < 0.01, [bp, lb(c)])
	# One that weighed less than its things do (D&D Beyond's, or a weight typed in): still that much in all.
	for w in [10.0, 0.0]:
		var light := hero("Fighter", 5, [old.merged({"id": "p2", "weight": w, "containerId": null}, true)], "2014")
		ok("…one of %d lb: %d lb in all, unpacked" % [w, w], Play.unpack(light, "p2") and light.items.size() > 5 and absf(lb(light) - w) < 0.01, lb(light))
	ok("…and the backpack isn't a pack", SRD.pack_of(bp) == "" and SRD.pack_of({"name": "Backpack"}) == "")
	# The DM takes back a pack given by mistake.
	var g := hero("Fighter", 5, [], "2014")
	Play.add_item(g, SRD.find("Priest's Pack", "2014"))
	Play.set_quantity(g, str(g.items.filter(func(i): return i.name == "Candle")[0].id), 4)
	ok("taken back: all of it goes, and what was used is said", Play.take_pack(g, "Priest's Pack", 1) == ["6 Candle"] and g.items.is_empty() and Play.take_pack(g, "Priest's Pack", 1) == null, g.items)

func _attacks() -> void:
	var by := func(st: int, dx: int, items: Array, y := "2024", mods := []) -> Dictionary:
		return hero("Fighter", 5, items, y, {"abilities": {"str": {"base": st}, "dex": {"base": dx}, "con": {"base": 12}}}.merged({"modifiers": mods} if mods.size() else {}))
	var dart := weapon("Dart", "1d4", "Piercing", ["Finesse", "Thrown"], {"attack": "ranged", "range": 20, "longRange": 60, "category": "simple"})
	for y in ["2014", "2024"]:
		ok("%s: a Dart by Strength when it's better" % y, int(atk(by.call(18, 10, [dart], y), "Dart").toHit) == 7 and str(atk(by.call(18, 10, [dart], y), "Dart").damage) == "1d4+4 Piercing"
			and int(atk(by.call(10, 18, [dart], y), "Dart").toHit) == 7, atk(by.call(18, 10, [dart], y), "Dart"))
	var hx := weapon("Hand Crossbow", "1d6", "Piercing", ["Ammunition", "Light", "Loading"], {"attack": "ranged", "range": 30, "longRange": 120, "baseType": "Crossbow, hand"})
	var a24 := atk(by.call(10, 16, [hx]), "Hand Crossbow")
	ok("2024: a Hand Crossbow is Light: an off-hand attack, no modifier in it", str(a24.get("offhand", "")) == "1d6 Piercing", a24)
	ok("…2014's needs melee weapons", not atk(by.call(10, 16, [hx], "2014"), "Hand Crossbow").has("offhand"))
	var c2 := by.call(10, 16, [hx, weapon("Shortsword", "1d6", "Piercing", ["Finesse", "Light"])]) as Dictionary
	var kit := func(c: Dictionary) -> bool: return Bonus.options(c, Rules.compute(c)).any(func(e): return str(e.name) == "Off-hand attack")
	ok("…so a Shortsword and it offer the bonus action", kit.call(c2))
	for n in ["hand-crossbow", "crossbow-hand"]:
		for b in ["Hand Crossbow", "Crossbow, hand"]:
			var c := by.call(10, 16, [hx.merged({"weapon": hx.weapon.merged({"baseType": b}, true)}, true)], "2014", [{"type": "proficiency", "subType": n}]) as Dictionary
			ok("proficiency \"%s\" covers a \"%s\"" % [n, b], atk(c, "Hand Crossbow").proficient == true)
	ok("…not a Heavy Crossbow", atk(by.call(10, 16, [weapon("Heavy Crossbow", "1d10", "Piercing", [], {"attack": "ranged", "baseType": "Crossbow, heavy"})], "2014", [{"type": "proficiency", "subType": "hand-crossbow"}]), "Heavy Crossbow").proficient != true)
	var net := weapon("Net", "", "", ["Thrown"], {"attack": "ranged", "range": 5, "longRange": 15})
	ok("a Net on a sheet: no damage, no Strength to it", str(atk(by.call(16, 14, [net], "2014"), "Net").damage) == "—" and atk(by.call(16, 14, [net], "2014"), "Net").get("whole") == true and not atk(by.call(16, 14, [net]), "Net").has("whole"), atk(by.call(16, 14, [net], "2014"), "Net"))

# ---------- on the screen ----------

func _sheet_for(c: Dictionary) -> Control:
	var sh = load("res://ui/sheet.gd").new().setup(c)
	root.add_child(sh)
	return sh

# At the table, on my turn, the turn lock on: [the sheet, the turn strip].
func _seat(net, c: Dictionary) -> Array:
	table_of(net, c)
	net.lock_off = false
	net.fight.cur = "eri"
	var sh := _sheet_for(c)
	var ui = load("res://ui/turn_ui.gd").new()
	root.add_child(ui)
	ui.set_character(c, "obsidian")
	ui.active = true
	ui.net = net
	await _frames(6)
	return [sh, ui]

func _leave(net, s: Array) -> void:
	for n in s:
		n.queue_free()
	net.fight = {}
	net.role = ""
	await _frames()

func _pack_page() -> void:
	var c := hero("Fighter", 5, [{"id": "p1", "name": "Dungeoneer's Pack", "quantity": 1, "weight": 61.5}], "2014")
	var sh := _sheet_for(c)
	await _frames()
	sh._item_pop("p1")
	await _frames()
	ok("a pack's page has Unpack", _label("Unpack") != null)
	tap(_up(_label("Unpack")))
	await _frames()
	ok("…tapped: its ten torches are rows to use", c.items.any(func(i): return i.name == "Torch" and int(i.quantity) == 10) and Play.item(c, "p1") == null and _label("Unpack") == null, c.items.map(func(i): return i.name))
	sh.queue_free()
	await _frames()

func _kit() -> void:
	var net = Net.get_net(self)
	var c := hero("Fighter", 5, [{"id": "hk", "name": "Healer's Kit", "quantity": 1}], "2014")
	var s: Array = await _seat(net, c)
	var ui = s[1]
	var e: Dictionary = GearUse.options(c)[0]
	ui._gear_do(e)
	await _frames()
	ok("a Healer's Kit with nobody down: nothing spent, no action", not net.my_turn().get("action", false) and not U.dg(c.items[0], "charges").has("used") and int(c.items[0].quantity) == 1, [net.my_turn(), c.items[0]])
	net.fight.list[2]["ds"] = {"state": "down", "success": 1, "fail": 2}
	ui._pdeath.clear()
	sent(net)
	ui._gear_do(e)
	await _frames()
	ok("someone down: it asks who, and nothing is spent yet", _label_with("Holt · ") != null and not net.my_turn().get("action", false), _labels(ui).map(func(l): return l.text))
	tap(_up(_label_with("Holt · ")))
	await _frames()
	var told: Array = sent(net).filter(func(m): return str(m).contains("stable"))
	ok("…picked: they're told they're Stable, by the kit, with no check", told.size() == 1 and str(told[0]).contains("dev2") and str(told[0].m.how) == "Healer's Kit", told)
	ok("…the action, and one of ten uses (a kit that came with no count)", net.my_turn().get("action", false) == true and int(c.items[0].charges.max) == 10 and int(c.items[0].charges.used) == 1, [net.my_turn(), c.items[0]])
	c.items[0].charges.used = 10
	ok("…an empty kit isn't offered", GearUse.options(c).is_empty())
	c.items[0].quantity = 2
	c.items[0].charges.used = 9
	net.turn = {}
	ui._kit_use(net.fight.list[2], "hk")
	ok("…two kits: the second one is whole", int(c.items[0].quantity) == 1 and int(c.items[0].charges.used) == 0 and GearUse.options(c).size() == 1, c.items[0])
	c.items[0].merge({"quantity": 2, "charges": {"max": 10, "used": 9, "reset": "other"}}, true)
	var r: Dictionary = Play.use_item(c, "hk")
	ok("…used from Gear out of a fight: the second one is whole too", r.ok and int(c.items[0].quantity) == 1 and int(c.items[0].charges.used) == 0 and str(r.text).contains("10 "), [r, c.items[0]])
	c.items[0].merge({"quantity": 2, "charges": {"max": 10, "used": 10, "reset": "other"}}, true)  # saved so before the fix
	ok("…a row of two whose first was empty already: the second is offered", GearUse.options(c).size() == 1 and Play.use_item(c, "hk").ok and int(c.items[0].quantity) == 1 and int(c.items[0].charges.used) == 1, c.items[0])
	c.items[0].charges.used = 10
	ok("…the last one empty: nothing left", not Play.use_item(c, "hk").ok and GearUse.options(c).is_empty(), c.items[0])
	await _leave(net, s)

func _throws(y: String) -> void:
	var net = Net.get_net(self)
	var c := hero("Fighter", 5, [weapon("Longsword", "1d8", "Slashing"), {"id": "ac", "name": "Acid (vial)", "quantity": 9}, {"id": "oi", "name": "Oil (flask)", "quantity": 9}, {"id": "ne", "name": "Net", "quantity": 9}], y, {"features": [{"name": "Weapon Mastery"}, {"name": "Extra Attack"}]})
	var s: Array = await _seat(net, c)
	var ui = s[1]
	var op := {}
	for e in GearUse.options(c):
		op[str(e.gear.name)] = e
	var why := func() -> String: return net.act_block("attack")
	for n in ["Acid", "Oil", "Net"]:
		net.turn = {}
		sent(net)
		await ui._gear_do(op[n])
		var tu: Dictionary = net.my_turn()
		if y == "2014":
			ok("2014: %s thrown takes the action: no swing left" % n, tu.get("action", false) == true and int(tu.get("attacks", 0)) == 0 and why.call() != "" and int(tu.get("rolls", 0)) == 1, tu)
		else:
			ok("2024: %s takes one of the two attacks" % n, not tu.get("action", false) and int(tu.get("attacks", 0)) == 1 and why.call() == "", tu)
	ok("…one of each used up", c.items.slice(1).all(func(i): return int(i.quantity) == 8), c.items.slice(1).map(func(i): return i.quantity))
	net.turn = {}
	net.turn_use("attack")
	await ui._gear_do(op["Oil"])
	var used: bool = int(Play.item(c, "oi").quantity) == 7
	ok("%s: after one swing, a flask is %s" % [y, "the second attack" if y == "2024" else "too late, and not used up"], used == (y == "2024"), net.my_turn())
	if y == "2024":
		# Readied: off your turn, with your reaction (a review, 2026-12-25: it cost nothing).
		net.turn = {}
		net.reaction_used = false
		net.my_turn()
		net.turn_use("action", "Ready")
		net.fight.cur = "g1"
		var had := int(Play.item(c, "ac").quantity)
		await ui._gear_do(op["Acid"])
		ok("2024: a flask thrown on the goblin's turn, readied: your reaction", net.reaction_used and int(Play.item(c, "ac").quantity) == had - 1 and int(net.turn.get("attacks", 0)) == 0 and why.call() != "", [net.turn, net.reaction_used])
		await ui._gear_do(op["Acid"])
		ok("…and only the one", int(Play.item(c, "ac").quantity) == had - 1)
		net.fight.cur = "eri"
		net.reaction_used = false
	if y == "2014":
		var fx: Dictionary = s[0]._target_fx(GearUse.attack_of(c, op["Acid"]))
		ok("2014: a flask with a goblin beside you: disadvantage", fx.get("dis", []).any(func(w): return str(w).contains("within 5 ft of you")), fx)
		c.maps[0].tokens[1].c = 7
		c.maps[0].tokens[2].c = 9
		c.maps[0].tokens[3].c = 9
		ok("…a Net at 10 ft: past its 5, a flask isn't past its 20", s[0]._target_fx(GearUse.attack_of(c, op["Net"])).get("dis", []).any(func(w): return str(w).contains("normal range (5 ft)"))
			and s[0]._target_fx(GearUse.attack_of(c, op["Acid"])).get("dis", []).is_empty(), s[0]._target_fx(GearUse.attack_of(c, op["Net"])))
	await _leave(net, s)

func _net_row() -> void:
	var net = Net.get_net(self)
	var c := hero("Fighter", 5, [weapon("Longsword", "1d8", "Slashing"), weapon("Net", "", "", ["Thrown"], {"attack": "ranged", "range": 5, "longRange": 15})], "2014", {"features": [{"name": "Weapon Mastery"}, {"name": "Extra Attack"}]})
	var s: Array = await _seat(net, c)
	await s[0].rail_attack(atk(c, "Net"))
	ok("2014: the Net's own row: the whole action", net.my_turn().get("action", false) == true and int(net.my_turn().get("attacks", 0)) == 0, net.my_turn())
	net.turn = {}
	net.my_turn()["hasteAtk"] = true
	net.my_turn()["haste_at"] = 0
	await s[0].rail_attack(atk(c, "Net"))
	ok("…as Haste's one attack: the action is still there", not net.my_turn().get("action", false) and int(net.my_turn().get("attacks", 0)) == 1, net.my_turn())
	net.turn = {}
	await s[0].rail_attack(atk(c, "Longsword"))
	await s[0].rail_attack(atk(c, "Net"))
	ok("…not after a swing", int(net.my_turn().get("attacks", 0)) == 1 and not net.my_turn().get("action", false), net.my_turn())
	await _leave(net, s)

func _loading() -> void:
	var net = Net.get_net(self)
	var hx := func(n: String, q := 1) -> Dictionary: return weapon(n, "1d6", "Piercing", ["Light", "Loading"], {"attack": "ranged", "range": 30, "longRange": 120}).merged({"quantity": q}, true)
	var c := hero("Fighter", 5, [hx.call("Hand Crossbow"), hx.call("Light Crossbow"), hx.call("Pistol", 2)], "2024")
	var s: Array = await _seat(net, c)
	var shoot := func(n: String) -> bool:
		var a := atk(c, n)
		var no: bool = s[0]._loading_block(a)
		if not no:
			s[0]._loading_used(a)
		return not no
	ok("Loading: one shot from each weapon", shoot.call("Hand Crossbow") and not shoot.call("Hand Crossbow") and shoot.call("Light Crossbow") and not shoot.call("Light Crossbow"), net.my_turn())
	ok("…two of a kind, two", shoot.call("Pistol") and shoot.call("Pistol") and not shoot.call("Pistol"))
	net.my_turn()["surge"] = true
	ok("…Action Surge: one more from each", shoot.call("Hand Crossbow") and not shoot.call("Hand Crossbow"))
	await _leave(net, s)

func _holy() -> void:
	var net = Net.get_net(self)
	var th: Dictionary = Themes.get_theme("obsidian")
	Image.create(400, 400, false, Image.FORMAT_RGB8).save_png(out.path_join("eq.png"))
	var toks := [{"id": "eri", "name": "Eri", "owner": "dev1", "c": 10, "r": 10}]
	for x in [["g1", "Goblin", "goblin"], ["g2", "Bones", "skeleton"], ["g3", "Imp", "imp"]]:
		toks.append({"id": x[0], "name": x[1], "art": x[2], "ed": "2024", "hp": 30, "hp_max": 30, "ac": 15, "c": 11, "r": 10 + toks.size()})
	net.ch = {"id": "dm", "identity": {"name": "DM"}, "maps": [{"map": out.path_join("eq.png"), "table": true, "grid": {"across": 40, "down": 40}, "tokens": toks}]}
	net.shared_file = "eq.png"
	net.role = "host"
	net.fight = fight3()
	net.combat_log = []
	var mv = load("res://ui/map_view.gd").new().setup(net.ch, th)
	root.add_child(mv)
	await _frames()
	var hit := func(id: String, more := {}) -> Dictionary:
		HitCard.player_attack(self, th, {"who": "Eri", "dev": "dev1", "to_id": id, "attack": "Holy Water", "dmg": 9, "type": "radiant", "nofx": true}.merged(more, true), net)
		return root.get_node("HitCards/Box").get_child(-1).get_meta("s")
	var hp := func(i: int) -> int: return int(toks[i].hp)
	var fails := {"save": true, "save_ab": "dex", "dc": 40, "half": false}
	var s: Dictionary = hit.call("g1", {"roll": 18})
	var seen: String = CombatLog.words(net.log_entry(str(s.log_id)), th, false)[1]
	ok("Holy Water on a goblin: no damage, and the DM's card says why", hp.call(1) == 30 and str(s.how).contains("fiends and undead"), [hp.call(1), s.how])
	ok("…the players see \"no effect\", not why", seen == "no effect", seen)
	s = hit.call("g1", {"roll": 3})
	ok("…a miss is a miss: nothing about its kind", CombatLog.words(net.log_entry(str(s.log_id)), th, false)[1].begins_with("missed") and not str(s.how).contains("undead"), s.how)
	s = hit.call("g1", fails)
	ok("…2024's failed save: no effect either", hp.call(1) == 30 and str(s.options[s.pick].t) == "No effect", s.options[s.pick])
	seen = CombatLog.words(net.log_entry(str(s.log_id)), th, false)[1]
	ok("…and the players read that, not \"saved\" (that's for a spell's wrong target)", seen == "no effect", seen)
	hit.call("g2", {"roll": 18})
	hit.call("g3", fails)
	ok("…a skeleton and an imp take it", hp.call(2) == 21 and hp.call(3) == 21, [hp.call(2), hp.call(3)])
	HitCard.player_attack(self, th, {"who": "Eri", "dev": "dev1", "to_id": "g1", "attack": "Acid", "dmg": 9, "type": "acid", "nofx": true, "roll": 18}, net)
	ok("…acid hurts anyone", hp.call(1) == 21, hp.call(1))
	mv.queue_free()
	for r in root.get_children():
		if r.name.begins_with("HitCards"):
			r.queue_free()
	net.fight = {}
	net.role = ""
	await _frames()
