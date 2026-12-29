# Magic items, section 13's small rules (docs/srd/13-magic-items.md, 2026-12-28): potions that end conditions, cursed
# armor and demons, a Ring of Elemental Command worn, four 2024 horns, the Avatar of Death, and items' own powers.
# With tests/item_powers_check.gd's helpers. Through tests/all.sh (items_small): its own settings. -- OUT_DIR
extends "res://tests/item_powers_check.gd"

const ALL_SMALL := 123

const Walls := preload("res://core/walls.gd")
const MapView := preload("res://ui/map_view.gd")

func _run() -> void:
	var net = Net.get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.save_cb = func(): pass
	var im := Image.create(400, 400, false, Image.FORMAT_RGB8)
	im.fill(Color(0.4, 0.4, 0.4))
	im.save_jpg("user://t.jpg")
	Sub.source_code = "extends \"res://ui/sheet.gd\"\nvar said := \"\"\nfunc _aim_first(what: String, reach_ft: int, max_ft := -1, many := false) -> String:\n\treturn \"\"\n" \
		+ "func _toast(a, b, c = null, d = 4.0, e = null) -> void:\n\tsaid += str(a) + str(b)\n" \
		+ "func _roll_text_real(expr: String, title: String, dmg := false) -> Array:\n\treturn _roll_text(expr)\n"
	ok("the sheet stand-in reads", Sub.reload() == OK)
	_list()
	await _potions()
	for y in ["2014", "2024"]:
		_cursed(y)
		_worn_by(y)
		await _foes(y)
		await _items(y)
		await _dm_side(y)
	if ran != ALL_SMALL:
		print("FAIL %d checks ran, not %d: one crashed on the way (or ALL_SMALL is old)" % [ran, ALL_SMALL])
		failed += 1
	print("items_small: %d failed" % failed)
	quit(1 if failed else 0)

func _list() -> void:
	var horns := SRD.all("2024").filter(func(e): return str(e.name).begins_with("Horn of Valhalla")).map(func(e): return [e.name, e.rarity])
	ok("2024's Horn of Valhalla: a row for each metal, its own rarity", horns == [["Horn of Valhalla (Silver)", "rare"], ["Horn of Valhalla (Brass)", "rare"], ["Horn of Valhalla (Bronze)", "very rare"], ["Horn of Valhalla (Iron)", "legendary"]], horns)
	ok("…the old row, on a sheet already, is still found", str(SRD.find("Horn of Valhalla", "2024").get("description", "")).contains("Ysgard"))
	var av := Monsters.stats("avatar-of-death", "2014")
	ok("2014's Avatar of Death: its stat block", int(av.get("ac", 0)) == 20 and str(av.hp_roll).contains("half") and av.abilities.all(func(n): return int(n) == 16) and str(av.speed).contains("fly 60 ft. (hover)") and str(av.cond_immune).contains("Unconscious"), av)
	ok("…its scythe rolls no attack: 1d8 + 3 slashing and 1d8 necrotic", not av.actions[0].has("hit") and av.actions[0].dmg.map(func(d): return [d.dice, d.type]) == [["1d8+3", "slashing"], ["1d8", "necrotic"]])
	ok("…with a picture; 2024's deck has none", MapView._stand_in("avatar-of-death") == "wraith" and not SRD.all("2024").any(func(e): return str(e.name).begins_with("Deck of Many")))

# ---------- potions that end conditions (2024) ----------

func _potions() -> void:
	var net = Net.get_net(self)
	var me := hero("Fighter", 5, [], "2024")
	add(me, "Elixir of Health", false)
	add(me, "Potion of Vitality", false)
	var sh = await sheet_of(me)
	for c in ["Blinded", "Poisoned", "Prone"]:
		Play.set_condition(me, c, true)
	var ui = load("res://ui/turn_ui.gd").new()
	root.add_child(ui)
	ui.net = net
	ui.active = true
	ui.set_character(me, "obsidian")
	await _frames()
	var row := func(n: String) -> Dictionary: return ui._bonus_opts().filter(func(e): return str(e.name) == n)[0]
	net.turn = {}
	await ui._drink_lasting(row.call("Elixir of Health"))
	ok("Elixir of Health: Blinded and Poisoned end, Prone stays, and nothing of it lasts", Play.conditions(me) == ["Prone"] and ItemPlay.records(me).is_empty() and sh.said.contains("Over: Blinded, Poisoned"), [Play.conditions(me), sh.said])
	ok("…a bonus action, and one fewer", net.my_turn().get("bonus", false) and int(me.items[0].quantity) == 0, net.my_turn())
	ui._bonus_undo()
	ok("…taken back: they're on again", "Blinded" in Play.conditions(me) and "Poisoned" in Play.conditions(me) and int(me.items[0].quantity) == 1, Play.conditions(me))
	Play.set_condition(me, "Blinded", false)
	Play.set_exhaustion(me, 3)
	ok("a Hit Die's 1, before", Play.hit_die_hp(me, 1, 10) == 1 + int(Rules.compute(me).abilities.con.mod))
	net.turn = {}
	await ui._drink_lasting(row.call("Potion of Vitality"))
	ok("Potion of Vitality: no Exhaustion, no Poisoned", Play.exhaustion(me) == 0 and not "Poisoned" in Play.conditions(me), Play.conditions(me))
	var con := int(Rules.compute(me).abilities.con.mod)
	ok("…a Hit Die gives its most, real dice too", Play.hit_die_hp(me, 1, 10) == 10 + con and Play.hit_dice_hp(me, 4, 3, 10) == 30 + 3 * con, [Play.hit_die_hp(me, 1, 10), Play.hit_dice_hp(me, 4, 3, 10)])
	Play.spend_hit_dice(me, 10, 0)
	var st := {"die": 10, "n": 2, "rolls": []}
	sh.roll_hit_dice_app(st)
	ok("…on the rest's window", int(st.rolls[0].hp) == 20 + 2 * con, st)
	ui._bonus_undo()
	ok("…taken back: tired again, the dice as they were", Play.exhaustion(me) == 3 and not ItemPlay.full_dice(me), Play.exhaustion(me))
	ItemPlay.drink(me, Play.item(me, str(me.items[1].id)))
	ItemPlay.rest(me, true)
	ok("…24 hours: past one long rest, not two", ItemPlay.full_dice(me))
	ItemPlay.rest(me, true)
	ok("…over", not ItemPlay.full_dice(me))
	ok("2014 has neither", not ItemPlay.lasts({"name": "Elixir of Health"}, "2014") and not ItemPlay.lasts({"name": "Potion of Vitality"}, "2014"))
	ui.queue_free()
	sh.queue_free()
	await _frames()

# ---------- cursed items ----------

func _cursed(y: String) -> void:
	var c := hero("Fighter", 5, [], y)
	var axe := add(c, "Berserker Axe (Greataxe)" if y == "2014" else "Berserker Greataxe")
	if axe == "":
		axe = add(c, str(SRD.all(y).filter(func(e): return str(e.name).begins_with("Berserker"))[0].name))
	ok(y + " Berserker Axe: its attunement doesn't end", not Play.set_attuned(c, axe, false) and U.truthy(Play.item(c, axe).attuned))
	Play.lift_curse(c, axe)
	ok("…the curse lifted: it's over", not U.truthy(Play.item(c, axe).attuned))
	ok("…another item's ends as ever", Play.set_attuned(c, add(c, "Ring of Protection"), false))
	var dn := "Demon Armor" if y == "2014" else str(SRD.all(y).filter(func(e): return str(e.name).begins_with("Demon "))[0].name)
	var da := add(c, dn)
	var plate := add(c, "Plate" if not SRD.find("Plate", y).is_empty() else "Plate Armor", false)
	Play.set_equipped(c, da, false)
	ok("Demon Armor: it can't come off", U.truthy(Play.item(c, da).equipped) and Play.stuck(c, da, false) == dn)
	Play.set_equipped(c, plate, true)
	ok("…nor for another suit", U.truthy(Play.item(c, da).equipped) and not U.truthy(Play.item(c, plate).equipped))
	Play.lift_curse(c, da)
	Play.set_equipped(c, plate, true)
	ok("…the curse lifted: it does", not U.truthy(Play.item(c, da).equipped) and U.truthy(Play.item(c, plate).equipped))
	Play.set_equipped(c, da, true)
	Play.set_equipped(c, da, false)
	ok("…put on again, not attuned: cursed again, its curse too", U.truthy(Play.item(c, da).equipped) and ItemRules.demon_curse(c, Monsters.stats("vrock", y)) != "")
	Play.lift_curse(c, da)
	ok("…lifted, still on: no curse", U.truthy(Play.item(c, da).equipped) and ItemRules.demon_curse(c, Monsters.stats("vrock", y)) == "")
	var v := add(hero("Fighter", 5, [], y), "Armor of Vulnerability" + (" (Plate Armor)" if y == "2024" else ""))
	ok("…an Armor of Vulnerability can come off (its curse stays)", v != "" and Play.stuck(c, v, false) == "")

# ---------- worn ----------

func _worn_by(y: String) -> void:
	var c := hero("Fighter", 5, [], y)
	add(c, "Belt of Dwarvenkind")
	var said := func(ch: Dictionary) -> String: return str(Rules.compute(ch).defenses) + str(Rules.compute(ch).proficiencies.languages)
	ok(y + " Belt of Dwarvenkind: Dwarvish, and its advantage in this year's words", said.call(c).contains("Dwarvish") and said.call(c).contains("against poison" if y == "2014" else "to avoid or end Poisoned")
		and said.call(c).contains("against poison") == (y == "2014") and str(Rules.compute(c).senses).to_lower().contains("darkvision"), [said.call(c), Rules.compute(c).senses])
	c.identity["species"] = "Hill Dwarf"
	c["modifiers"] = []
	ok("…not the second half on a dwarf", not "Poison" in Rules.compute(c).defenses.resistances and not said.call(c).to_lower().contains("poison") and not str(Rules.compute(c).senses).to_lower().contains("darkvision")
		and said.call(c).contains("Dwarvish") == (y == "2024"), [said.call(c), Rules.compute(c).senses])

	c = hero("Fighter", 5, [], y)
	var cape := add(c, "Cape of the Mountebank", false)
	ok(y + " Cape of the Mountebank in the pack: not cast", ItemSpells.why_not(c, opt(c, "Dimension Door")).contains("Not worn"))
	Play.set_equipped(c, cape, true)
	ok("…worn: cast", ItemSpells.why_not(c, opt(c, "Dimension Door")) == "")

	c = hero("Fighter", 5, [], y)
	add(c, "Cloak of Displacement")
	var hid := func(conds: Array) -> bool: return str(ItemRules.against_you(c, false, conds, "Eri").dis).contains("Displacement")
	ok(y + " Cloak of Displacement: Grappled stops it; Incapacitated or Stunned only in 2014", hid.call([]) and not hid.call(["Grappled"]) and hid.call(["Stunned"]) == (y == "2024") and hid.call(["Incapacitated"]) == (y == "2024"))
	c.state["itemsOn"] = [{"key": "l", "kind": "spell", "name": "Lethargy (Haste ended)", "tired": true, "rounds": 1, "fight": "", "at": int(Time.get_unix_time_from_system()), "year": y}]
	ok("…and Speed 0 from Haste's end", not hid.call([]), Play.speed_zero(c))

	# The ring, by its plane.
	var ring := func(p: String) -> Dictionary:
		var x := hero("Fighter", 5, [], y, {"modifiers": [{"type": "set", "subType": "innate-speed-walking", "value": 30}]})
		Play.item(x, add(x, "Ring of Elemental Command"))["name"] = "Ring of Elemental Command (%s)" % p
		return Rules.compute(x)
	var air: Dictionary = ring.call("Air")
	var fire: Dictionary = ring.call("Fire")
	var water: Dictionary = ring.call("Water")
	var earth: Dictionary = ring.call("Earth")
	var tongues := [air, earth, fire, water].map(func(x): return str(x.proficiencies.languages))
	ok(y + " Ring of Elemental Command: its plane's tongue", tongues[0].contains("Auran") and tongues[1].contains("Terran") and tongues[2].contains("Ignan") and tongues[3].contains("Aquan"), tongues)
	if y == "2014":
		ok("…fire: resistance to fire; the others' come with a slain elemental", "Fire" in fire.defenses.resistances and air.defenses.resistances.is_empty() and earth.defenses.resistances.is_empty())
	else:
		ok("…lightning, acid; immune to fire", "Lightning" in air.defenses.resistances and "Acid" in earth.defenses.resistances and "Fire" in fire.defenses.immunities)
		var goes := func(c2: Dictionary, k: String) -> int: return c2.speeds.reduce(func(n, x): return int(x.value) if str(x.type) == k else n, 0)
		ok("…air flies as fast as it walks, water swims 60 ft", goes.call(air, "fly") == 30 and goes.call(water, "swim") == 60, [air.speeds, water.speeds])

# ---------- against demons and elementals ----------

func _foes(y: String) -> void:
	var net = Net.get_net(self)
	var me := hero("Fighter", 5, [weapon("Longsword", "1d8", "Slashing")], y)
	add(me, "Demon Armor" if y == "2014" else str(SRD.all(y).filter(func(e): return str(e.name).begins_with("Demon "))[0].name))
	Play.item(me, add(me, "Ring of Elemental Command"))["name"] = "Ring of Elemental Command (Fire)"
	var sh = await sheet_of(me)
	var at := func(art: String) -> Dictionary:
		me.maps[0].tokens[1].merge({"art": art, "ed": y}, true)
		return sh._target_fx(atk(me, "Longsword"))
	ok(y + " Demon Armor: disadvantage on attacks on a demon", str(at.call("vrock").get("dis", [])).contains("Demon Armor") and not str(at.call("goblin" if y == "2014" else "goblin-warrior")).contains("Demon Armor"), at.call("vrock"))
	ok("…a devil is no demon", not str(at.call("imp")).contains("Demon Armor"))
	at.call("vrock")
	ok("…a vrock's spores: disadvantage", str(net.save_more("con", {"from_id": "g1", "from": "Vrock"}).get("dis", [])).contains("Demon Armor"), net.save_more("con", {"from_id": "g1"}))
	ok("…sent with its picture and no token: too", str(net.save_more("con", {"art": "vrock"}).get("dis", [])).contains("Demon Armor"))
	sh.said = ""
	sh._equip(str(me.items[-2].id), false)
	ok("…taken off by a tap: it says why not", U.truthy(me.items[-2].equipped) and sh.said.contains("cursed"), sh.said)
	at.call("bandit")
	ok("…a bandit's: none", not net.save_more("con", {"from_id": "g1"}).has("dis"))
	ok(y + " Ring of Elemental Command: advantage on a fire elemental", str(at.call("fire-elemental").get("adv", [])).contains("Elemental Command"), at.call("fire-elemental"))
	ok("…on a water elemental %s" % ("not: another plane's" if y == "2014" else "too"), str(at.call("water-elemental").get("adv", [])).contains("Elemental Command") == (y == "2024"))
	ok("…not on a vrock", not str(at.call("vrock").get("adv", [])).contains("Elemental Command"))
	sh.queue_free()
	await _frames()

# ---------- their own powers ----------

func _items(y: String) -> void:
	var old := y == "2014"
	var net = Net.get_net(self)
	var me := hero("Fighter", 5, [], y)
	var bead := add(me, "Bead of Force")
	Play.set_quantity(me, bead, 2)
	var sh = await sheet_of(me)
	var r := await use(sh, me, "Bead of Force", 0)
	ok(y + " Bead of Force: 5d4 force, a DC 15 Dexterity save for none of it, trapped in the sphere", r.size() > 0 and r[0].save_ab == "dex" and int(r[0].dc) == 15 and not r[0].half and r[0].type == "force" and str(r[0].rolls[-1].t).contains("5d4")
		and str(r[0].get("fail", "")).contains("sphere"), r)
	ok("…one used up", int(Play.item(me, bead).quantity) == 1, Play.item(me, bead).quantity)
	Play.set_quantity(me, bead, 0)
	ok("…none left: not there", opt(me, "Bead of Force").is_empty())
	var bn := "Iron Bands of Binding" if old else "Iron Bands"
	var bands := add(me, bn)
	r = []
	for i in 30:  # (a natural 1 sends nothing)
		seed(i)
		me.state.erase("itemDawn")
		net.turn = {}
		r = await use(sh, me, "Bands of Binding", 0)
		if r.size():
			break
	var plus := int(Rules.compute(me).abilities.dex.mod) + 3
	ok(y + " Iron Bands: d20 + DEX and proficiency, Restrained on a hit", r.size() == 1 and int(r[0].roll) == int(r[0].rolls[-1].get("d", -99)) + plus and r[0].cond == ["Restrained"] and not r[0].has("save_ab"), [plus, r])
	ok("…once a dawn", ItemSpells.why_not(me, opt(me, "Bands of Binding")).contains("dawn"), bands)
	var gem := add(me, "Gem of Brightness")
	net.turn = {}
	sh.item_switch(gem, true)
	ok(y + " Gem of Brightness: its light, no charge, 30 and 30 ft", left(me, gem) == 0 and Walls.gear_lights(me).any(func(g): return g.k == "bright gem" and str(g.name) == "Gem of Brightness") and Walls.LIGHTS["bright gem"] == [30, 60] and Walls.LIGHTS["bright robe"] == [30, 60], Walls.gear_lights(me))
	r = await use(sh, me, "Brilliant Beam")
	ok("…the beam: CON DC 15 or Blinded for a minute, saved again each turn; 1 charge, and the light's out", r.size() == 1 and r[0].save_ab == "con" and int(r[0].dc) == 15 and r[0].cond == ["Blinded"] and int(r[0].cond_left) == 10
		and str(r[0].get("cond_again", "")) == "CON save, DC 15" and left(me, gem) == 1 and not ItemPlay.is_on(me, gem), [r, Play.item(me, gem).charges])
	Play.set_charges_used(me, gem, 45)
	net.turn = {}
	r = await use(sh, me, "Blinding Flare", 5)
	ok("…the flare: a cone, 5 charges", r.size() == 2 and r[0].cond == ["Blinded"], r)
	ok("…the last ones: a jewel", str(Play.item(me, gem).name).begins_with("Jewel") and opt(me, "Brilliant Beam").is_empty() and not ItemPlay.switches(me).any(func(w): return str(w.id) == gem), Play.item(me, gem))
	sh.queue_free()

	me = hero("Fighter", 5, [], y)
	add(me, "Staff of Thunder and Lightning")
	sh = await sheet_of(me)
	r = await use(sh, me, "Lightning Strike", 0)
	ok(y + " Staff of Thunder and Lightning, Lightning Strike: a line, 9d6, DEX DC 17 for half", r.size() == 2 and r[0].save_ab == "dex" and int(r[0].dc) == 17 and r[0].half and r[0].type == "lightning" and str(r[0].rolls[-1].t).contains("9d6"), r)
	net.turn = {}
	r = await use(sh, me, "Thunderclap", 0)
	ok("…Thunderclap: all within 60 ft but you, 2d6, CON DC 17 for half, or Deafened a minute", r.size() == 3 and r[0].save_ab == "con" and int(r[0].dc) == 17 and r[0].half and r[0].cond == ["Deafened"] and int(r[0].cond_left) == 10 and str(r[0].rolls[-1].t).contains("2d6"), r)
	ok("…each once a dawn", ItemSpells.why_not(me, opt(me, "Lightning Strike")).contains("dawn") and ItemSpells.why_not(me, opt(me, "Thunderclap")).contains("dawn"))
	sh.queue_free()

	me = hero("Fighter", 5, [], y)
	var arm := add(me, "Armor of Invulnerability")
	var hurt := func(ty: String, magic: bool) -> int: return int(Play.after_defenses(me, 20, ty, magic)[0])
	ok(y + " Armor of Invulnerability: half", hurt.call("Slashing", false) == 10)
	ItemPlay.set_switch(me, Play.item(me, arm), true)
	ok("…its action: none, for 10 minutes", hurt.call("Slashing", false) == 0 and hurt.call("Fire", false) == (0 if old else 20) and hurt.call("Slashing", true) == (20 if old else 0), [hurt.call("Slashing", false), hurt.call("Fire", false), hurt.call("Slashing", true)])
	ok("…damage nobody called magical or not (typed by hand): half, never lost", int(Play.after_defenses(me, 20, "Fire", false, false, {"unsure": true})[0]) == (10 if old else 20), Play.after_defenses(me, 20, "Fire", false, false, {"unsure": true}))
	ItemPlay.set_switch(me, Play.item(me, arm), false)
	ok("…once a dawn", ItemPlay.set_switch(me, Play.item(me, arm), true).contains("dawn") and hurt.call("Slashing", false) == 10)

	me = hero("Fighter", 5, [], y)
	var robe := add(me, "Robe of Scintillating Colors")
	sh = await sheet_of(me)
	sent(net)
	sh.item_switch(robe, true)
	r = await _cast_card()
	ok(y + " Robe of Scintillating Colors: those in its light, WIS DC 15 or Stunned until your next turn ends", r.size() == 3 and r[0].save_only and r[0].save_ab == "wis" and int(r[0].dc) == 15 and r[0].cond == ["Stunned"] and str(r[0].get("till", "")) == "end", r)
	ok("…its light on the map", Walls.gear_lights(me).any(func(g): return g.k == "bright robe"), Walls.gear_lights(me))
	sh.queue_free()

	me = hero("Fighter", 5, [], y)
	var nl := str(SRD.all(y).filter(func(e): return str(e.name).begins_with("Nine Lives Stealer"))[0].name)
	var nine := add(me, nl)
	ItemSpells.options(me)
	var c: Dictionary = Play.item(me, nine).get("charges", {})
	ok(y + " Nine Lives Stealer: 1d8 + 1 charges, spent on its card", int(c.get("max", 0)) in range(2, 10) and ItemSpells.power(me, Play.item(me, nine)) == [1, 1, "hit"], c)
	ok("…its save on a hit", ItemRules.riders(Play.item(me, nine), y).size() == 1)
	Play.set_charges_used(me, nine, int(c.max))
	ok("…none left: none", ItemRules.riders(Play.item(me, nine), y).is_empty())

	me = hero("Fighter", 5, [], y)
	if old:
		ok("2014: no Thunderous Greatclub, no Elemental Compulsion", SRD.find("Thunderous Greatclub", y).is_empty() and ItemSpells.power_of("Elemental Compulsion", y).is_empty())
		await _frames()
		return
	add(me, "Thunderous Greatclub")
	add(me, "Ring of Elemental Command")
	sh = await sheet_of(me)
	r = await use(sh, me, "Clap of Thunder", 0)
	ok("Thunderous Greatclub, Clap of Thunder: a cone, STR DC 15 or Prone", r.size() == 2 and r[0].save_ab == "str" and int(r[0].dc) == 15 and r[0].cond == ["Prone"] and r[0].save_only, r)
	net.turn = {}
	r = await use(sh, me, "Earthquake (Greatclub)", 0)
	ok("…Earthquake: DEX DC 20 or Prone, once a dawn", r.size() >= 3 and r[0].save_ab == "dex" and int(r[0].dc) == 20 and r[0].cond == ["Prone"] and ItemSpells.why_not(me, opt(me, "Earthquake (Greatclub)")).contains("dawn") and ItemSpells.why_not(me, opt(me, "Clap of Thunder")) == "", r)
	net.turn = {}
	r = await use(sh, me, "Elemental Compulsion", 0)
	ok("Elemental Compulsion: WIS DC 18 or Charmed until your next turn starts", r.size() == 1 and r[0].save_ab == "wis" and int(r[0].dc) == 18 and r[0].cond == ["Charmed"] and str(r[0].get("till", "")) == "start", r)
	ok("…on an elemental only", SaveEdge.of(Monsters.stats("goblin-warrior", "2024"), [], "wis", {"spell": "Elemental Compulsion", "year": "2024", "magic": true}).none
		and not SaveEdge.of(Monsters.stats("fire-elemental", "2024"), [], "wis", {"spell": "Elemental Compulsion", "year": "2024", "magic": true}).none)
	sh.queue_free()
	await _frames()

# The "who's in it?" card, answered as it comes.
func _cast_card() -> Array:
	var net = Net.get_net(self)
	for k in 60:
		await process_frame
		for c in root.get_children():
			if c is Control and c.get("_modal") == true and not c.is_queued_for_deletion() and c.get("_cast") != null:
				await _frames(3)
				tap(c._cast)
				await _frames(16)
				return attacks_in(sent(net))
	return attacks_in(sent(net))

# ---------- the DM's card ----------

func _dm_side(y: String) -> void:
	var net = Net.get_net(self)
	var me := hero("Fighter", 5, [], y)
	add(me, "Spellguard Shield")
	Play.item(me, add(me, "Ring of Elemental Command"))["name"] = "Ring of Elemental Command (Fire)"
	Image.create(400, 400, false, Image.FORMAT_RGB8).save_png("user://mm.png")
	var foe := {"id": "g1", "name": "Vex", "art": "fire-elemental", "ed": y, "hp": 40, "hp_max": 40, "ac": 13, "target": "eri", "c": 11, "r": 10}
	net.ch = {"id": "dm", "identity": {"name": "DM"}, "maps": [{"map": "user://mm.png", "table": true, "grid": {"across": 40, "down": 40}, "tokens": [foe, {"id": "eri", "name": "Eri", "owner": "dev1", "target": "g1", "c": 10, "r": 10}], "npcs": []}]}
	net.shared_file = "mm.png"
	net.role = "host"
	net.fight = {}
	net.sheets["dev1"] = me
	var mv = MapView.new().setup(net.ch, Themes.get_theme("obsidian"))
	root.add_child(mv)
	await _frames()
	var DmCard = load("res://ui/dm_card.gd")
	var dis := func(art: String, a: Dictionary) -> String:
		foe["art"] = art
		return str(DmCard.adv_rules(mv, foe, Monsters.of(foe), a).get("dis", []))
	var claw := {"name": "Touch", "desc": "Melee Weapon Attack: +6 to hit, reach 5 ft., one target." if y == "2014" else "Melee Attack Roll: +6, reach 5 ft.", "hit": 6, "dmg": [{"dice": "2d6+3", "type": "fire"}]}
	ok(y + " Ring of Elemental Command: a fire elemental's attack on them at disadvantage", dis.call("fire-elemental", claw).contains("Ring of Elemental Command") and not dis.call("bandit", claw).contains("Elemental"), dis.call("fire-elemental", claw))
	ok("…a water elemental's %s" % ("not" if y == "2014" else "too"), dis.call("water-elemental", claw).contains("Ring of Elemental Command") == (y == "2024"))
	var bolt := {"name": "Fire Bolt", "desc": "Ranged Spell Attack: +5 to hit, range 120 ft., one target." if y == "2014" else "Ranged Attack Roll: +5, range 120 ft. Hit: 11 (2d10) Fire damage.", "hit": 5, "dmg": [{"dice": "2d10", "type": "fire"}]}
	var bow := {"name": "Shortbow", "desc": "Ranged Weapon Attack: +4 to hit, range 80/320 ft., one target." if y == "2014" else "Ranged Attack Roll: +4, range 80/320 ft. Hit: 5 (1d6 + 2) Piercing damage.", "hit": 4, "dmg": [{"dice": "1d6+2", "type": "piercing"}]}
	ok(y + " Spellguard Shield: a creature's spell attack at disadvantage, its bow not", dis.call("mage", bolt).contains("Spellguard Shield") and not dis.call("mage", bow).contains("Spellguard"), dis.call("mage", bolt))
	mv.queue_free()
	net.sheets.erase("dev1")
	net.role = "guest"
	await _frames()
