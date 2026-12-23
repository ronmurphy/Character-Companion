# Spell materials (core/materials.gd, the house rule in core/house.gd): what each free rules spell asks
# for, what in the gear does, a pouch or a focus by class and year, what a cast uses up and gives back,
# the sheet's card and cast, the table's switch, and gems in the loot. Run through tests/all.sh (materials).
extends SceneTree

const M := preload("res://core/materials.gd")
const Play := preload("res://core/play.gd")
const Loot := preload("res://core/loot.gd")
const SRD := preload("res://core/srd_items.gd")
const Spells := preload("res://core/srd_spells.gd")
const Maker := preload("res://core/maker.gd")
const TableNet := preload("res://core/table_net.gd")
const U := preload("res://core/util.gd")

var failed := 0

func ok(name: String, cond: bool, got = null) -> void:
	print(("PASS " if cond else "FAIL ") + name + ("" if cond else "  got: " + str(got)))
	if not cond:
		failed += 1

func _initialize() -> void:
	create_timer(50).timeout.connect(func():
		print("FAIL materials: stopped partway")
		quit(1))
	_run.call_deferred()

static func spell(name: String, year: String, source := "Cleric", more := {}) -> Dictionary:
	var e := Spells.find(name, year)
	return {"name": name, "level": int(e.level), "source": source, "prepared": true, "castingTime": str(e.get("castingTime", "1 action")), "components": str(e.components),
		"range": e.get("range", {}), "duration": str(e.get("duration", "")), "usesSlot": int(e.level) > 0, "uses": null, "ritual": e.get("ritual", false)}.merged(more, true)

static func item(name: String, qty := 1, more := {}) -> Dictionary:
	return {"id": "own-" + name.to_lower().replace(" ", "-"), "name": name, "quantity": qty, "weight": 0.0, "type": "Own", "description": ""}.merged(more, true)

static func pc(year: String, cls: String, items: Array, spells: Array, more := {}) -> Dictionary:
	return {"id": "pc", "identity": {"name": "Eri"}, "meta": {"rules": year}, "classes": [{"name": cls, "level": 9, "hitDie": 8, "spellcasting": {"ability": "wis"}}],
		"abilities": {"wis": {"base": 16}, "con": {"base": 12}}, "hp": {"base": 50}, "state": {}, "features": [], "items": items, "spells": spells, "currency": {"cp": 5, "gp": 10},
		"spellSlots": {"standard": range(1, 6).map(func(l): return {"level": l, "max": 3, "used": 0})}}.merged(more, true)

func names(ch: Dictionary) -> Array:
	return ch.items.map(func(x): return "%s x%d" % [x.name, int(x.quantity)])

func _run() -> void:
	_reads()
	_gear()
	_focus()
	_spends()
	_counted()
	_subtle()
	_kits()
	await _sheet()
	await _asked()
	_table()
	_loot()
	M.rule = "off"
	print("materials: %d failed" % failed)
	quit(1 if failed else 0)

# ---------- the free rules' words ----------
func _reads() -> void:
	var one := func(n: String, y: String) -> Dictionary:
		return M.needs_of(str(Spells.find(n, y).components))[0]
	var r24: Dictionary = one.call("Revivify", "2024")
	ok("2024's Revivify: one diamond worth 300+, used up", r24.words == "a diamond worth 300+ gp" and r24.gp == 300.0 and r24.used and not r24.sum, r24)
	var r14: Dictionary = one.call("Revivify", "2014")
	ok("2014's: \"diamonds worth 300 gp\", so three of 100 do", r14.gp == 300.0 and r14.used and r14.sum, r14)
	var idn: Dictionary = one.call("Identify", "2014")
	ok("Identify's pearl isn't used up", idn.words == "a pearl worth 100+ gp" and not idn.used, idn)
	var cl: Array = M.needs_of(str(Spells.find("Clone", "2014").components))
	ok("Clone: the diamond is used up, the vessel isn't", cl.size() == 2 and cl[0].used and cl[0].gp == 1000.0 and not cl[1].used and cl[1].gp == 2000.0, cl)
	var ll: Array = M.needs_of(str(Spells.find("Legend Lore", "2014").components))
	ok("2014's Legend Lore: 250 gp of incense used up, four ivory strips kept (our data had \"250 inches\")", ll.size() == 2 and ll[0].gp == 250.0 and ll[0].used and ll[1].gp == 200.0 and not ll[1].used, ll)
	var ff: Dictionary = one.call("Find Familiar", "2014")
	ok("\"10 gp worth of charcoal, incense, and herbs … consumed\"", ff.words == "charcoal, incense, and herbs worth 10+ gp" and ff.used, ff)
	ok("Create Undead: \"one 150 gp black onyx stone\"", one.call("Create Undead", "2014").any == ["black onyx"] and one.call("Create Undead", "2014").gp == 150.0, one.call("Create Undead", "2014"))
	ok("2024's Gentle Repose: two copper pieces", one.call("Gentle Repose", "2024").get("coin") == [2, "cp"])
	ok("no cost: nothing here (Mage Armor, Light, Fireball)", ["Mage Armor", "Light", "Fireball"].all(func(n): return M.needs_of(str(Spells.find(n, "2024").components)).is_empty()))
	ok("True Strike's weapon isn't a material to find", M.needs_of(str(Spells.find("True Strike", "2024").components)).is_empty())
	# Every costly spell of both years can be met by something named after its own words, and says its worth.
	var odd := []
	var n := 0
	for y in ["2014", "2024"]:
		for k in Spells.data()[y]:
			for x in M.needs_of(str(Spells.data()[y][k].components)):
				n += 1
				if x.has("coin") or "holy symbol" in x.any:
					continue
				var nm: String = ("Ruby" if x.gem else str(x.any[0]).capitalize() if x.any.size() else "?") + (" Dust" if x.dust and not ("holy water" in x.any or "incense" in x.any or "salt" in x.any or "mercury" in x.any) else "")
				var ch := pc(y, "Cleric", [item("%s (%s gp)" % [nm, M._gp(maxf(1.0, x.gp))])], [])
				if not M._find(ch, x).ok or (x.gp > 0.0 and not str(x.words).contains("worth ")) or str(x.words).length() < 3:
					odd.append([y, k, x, nm])
	ok("every costly spell in both books can be met (%d needs)" % n, odd.is_empty() and n > 100, odd)

# ---------- the gear ----------
func _gear() -> void:
	M.rule = "costly"
	var rev := spell("Revivify", "2024")
	var why := func(items: Array, sp := rev, y := "2024") -> String:
		return M.why_not(pc(y, "Cleric", items, [sp]), sp)
	ok("no diamond: why", why.call([]) == "Revivify needs a diamond worth 300+ gp. There's none in your Gear.", why.call([]))
	ok("a cheap one: why", why.call([item("Diamond (50 gp)")]) == "Revivify needs a diamond worth 300+ gp. Your Diamond (50 gp) isn't worth enough.", why.call([item("Diamond (50 gp)")]))
	ok("the right one", why.call([item("Diamond (300 gp)")]) == "")
	ok("typed another way", why.call([item("300gp diamond")]) == "" and why.call([item("Flawless Diamond", 1, {"description": "A stone worth 500 gp."})]) == "")
	ok("D&D Beyond's cost", why.call([item("Diamond", 1, {"worth": 5000})]) == "" and why.call([item("Diamond", 1, {"worth": 50})]) != "")
	ok("its worth written nowhere: it counts, and says so", why.call([item("Diamond")]) == "" and M.lines(pc("2024", "Cleric", [item("Diamond")], [rev]), rev)[1][0].contains("isn't written down"))
	ok("dust isn't a diamond, nor a diamond dust", why.call([item("Diamond Dust (1,000 gp)")]) != "" and why.call([item("Diamond (5,000 gp)")], spell("Greater Restoration", "2024")) != "")
	ok("three of 100: 2014's \"diamonds\", not 2024's \"a diamond\"", why.call([item("Diamond (100 gp)", 3)], spell("Revivify", "2014"), "2014") == "" and why.call([item("Diamond (100 gp)", 3)]) != "")
	ok("a Pearl of Power isn't Identify's pearl", why.call([item("Pearl of Power", 1, {"magic": true})], spell("Identify", "2024")) != "")
	ok("none left (0 of them)", why.call([item("Diamond (300 gp)", 0)]) != "")
	ok("a plain spell asks nothing here", why.call([], spell("Mage Armor", "2024")) == "")
	ok("a holy symbol for 2024's Bless", why.call([], spell("Bless", "2024")) != "" and why.call([item("Amulet (holy symbol)")], spell("Bless", "2024")) == "")
	ok("a sheet with only the letters (a PDF): the free rules' words", why.call([], rev.merged({"components": "V, S, M"}, true)) != "")
	ok("a spell nobody has the words of: nothing costly to find", why.call([], {"name": "Homemade", "level": 1, "source": "Cleric", "components": "V, S, M"}) == "")
	M.rule = "off"
	ok("not needed: nothing asked", why.call([]) == "" and M.lines(pc("2024", "Cleric", [], [rev]), rev).is_empty())

# ---------- a pouch or a focus ----------
func _focus() -> void:
	M.rule = "all"
	var can := func(year: String, cls: String, it: String, sp_name := "Light", more := {}) -> bool:
		var sp := spell(sp_name, year, cls)
		return M.why_not(pc(year, cls, [item(it)] if it != "" else [], [sp], more), sp) == ""
	ok("a Component Pouch for everyone", ["Bard", "Cleric", "Druid", "Paladin", "Ranger", "Sorcerer", "Warlock", "Wizard"].all(func(c): return can.call("2014", c, "Component Pouch") and can.call("2024", c, "Component Pouch")))
	ok("nothing: no", not can.call("2014", "Wizard", "") and not can.call("2024", "Cleric", ""))
	ok("each class's own focus", can.call("2014", "Cleric", "Amulet (holy symbol)") and can.call("2014", "Druid", "Sprig of Mistletoe") and can.call("2014", "Bard", "Lute") and can.call("2014", "Wizard", "Crystal (arcane focus)")
		and can.call("2014", "Sorcerer", "Orb") and can.call("2014", "Warlock", "Wand") and can.call("2014", "Paladin", "Emblem"))
	ok("not another's", not can.call("2014", "Cleric", "Wand (arcane focus)") and not can.call("2014", "Wizard", "Amulet (holy symbol)") and not can.call("2014", "Bard", "Crystal (arcane focus)"))
	ok("a ranger: 2024's druidic focus, 2014's only the pouch", can.call("2024", "Ranger", "Sprig of Mistletoe") and not can.call("2014", "Ranger", "Sprig of Mistletoe"))
	ok("2024's wizard has the spellbook", can.call("2024", "Wizard", "") and not can.call("2014", "Wizard", "Spellbook"))
	ok("a Quarterstaff is a focus in 2024 only", can.call("2024", "Druid", "Quarterstaff") and not can.call("2014", "Sorcerer", "Quarterstaff"))
	ok("2024's Pact of the Blade", can.call("2024", "Warlock", "", "Light", {"features": [{"name": "Pact of the Blade", "kind": "option", "description": "Until the bond ends, you can use it as a Spellcasting Focus."}]}))
	ok("the pouch doesn't do for a costly one, nor for one used up", not can.call("2014", "Cleric", "Component Pouch", "Revivify") and not can.call("2014", "Cleric", "Component Pouch", "Protection from Evil and Good")
		and can.call("2014", "Cleric", "Holy Water (flask)", "Protection from Evil and Good"))
	ok("no material in the spell: nothing (Cure Wounds)", can.call("2014", "Cleric", "", "Cure Wounds"))
	var foe := spell("Mage Armor", "2014", "Armor of Shadows")
	var lock := pc("2014", "Warlock", [], [foe], {"features": [{"name": "Armor of Shadows", "description": "You can cast mage armor on yourself at will, without expending a spell slot or material components."}]})
	ok("2014's Armor of Shadows needs none", M.why_not(lock, foe) == "")
	var own := spell("Mage Armor", "2014", "Wizard")
	lock.spells.append(own)
	ok("…the wizard's own copy still does", M.why_not(lock, own) != "" and M.why_not(lock, foe) == "")
	var arch := pc("2014", "Druid", [], [], {"features": [{"name": "Archdruid", "description": "You can ignore any material components that lack a cost and aren't consumed by a spell."}]})
	ok("2014's Archdruid: not the plain ones, still the costly", M.why_not(arch, spell("Light", "2014", "Druid")) == "" and M.why_not(arch, spell("Awaken", "2014", "Druid")) != "")
	ok("from a scroll or a wand: none", M.why_not(pc("2014", "Cleric", [], []), spell("Revivify", "2014", "Cleric", {"item": {"name": "Spell Scroll", "scroll": true}})) == "")
	ok("why, by the class", M.why_not(pc("2014", "Cleric", [], []), spell("Light", "2014")) == "Light needs a Component Pouch or a holy symbol. There's none in your Gear.", M.why_not(pc("2014", "Cleric", [], []), spell("Light", "2014")))

# ---------- used up, and given back ----------
func _spends() -> void:
	M.rule = "costly"
	var ch := pc("2024", "Cleric", [item("Diamond (5,000 gp)"), item("Diamond (300 gp)", 2), item("Diamond")], [spell("Revivify", "2024")])
	ok("Revivify cast: the cheapest that does goes", Play.cast(ch, 0) == 3 and names(ch) == ["Diamond (5,000 gp) x1", "Diamond (300 gp) x1", "Diamond x1"], names(ch))
	ok("taken back: the slot and the diamond", Play.unspend(ch, Play.last_spent) == "your 3rd-level slot and your Diamond (300 gp)" and names(ch)[1] == "Diamond (300 gp) x2" and int(ch.spellSlots.standard[2].used) == 0, names(ch))
	ch.items = [item("Diamond (300 gp)")]
	Play.cast(ch, 0)
	ok("the last one: gone from the gear", ch.items.is_empty(), names(ch))
	ok("…so it can't be cast again, with slots left", not Play.can_cast(ch, 0) and int(ch.spellSlots.standard[2].used) == 1)
	Play.unspend(ch, Play.last_spent)
	ok("…and back, as it was", names(ch) == ["Diamond (300 gp) x1"], names(ch))
	ch.items = [item("Diamond (300 gp)", 1, {"id": "77"})]
	Play.cast(ch, 0)
	Play.unspend(ch, Play.last_spent)
	ok("one from D&D Beyond, given back: not remembered as removed", names(ch) == ["Diamond (300 gp) x1"] and not ("77" in ch.state.get("gearRemoved", [])), ch.state)
	var old := pc("2014", "Cleric", [item("Diamond (100 gp)", 5)], [spell("Revivify", "2014")])
	Play.cast(old, 0)
	ok("2014: three diamonds of 100", names(old) == ["Diamond (100 gp) x2"] and M.words(Play.last_spent.mats) == "3 × Diamond (100 gp)", names(old))
	var gr := pc("2024", "Cleric", [item("Diamond Dust (1,000 gp)")], [spell("Greater Restoration", "2024")])
	Play.cast(gr, 0)
	ok("dust: 100 gp of it, the rest stays", names(gr) == ["Diamond Dust (900 gp) x1"], names(gr))
	Play.unspend(gr, Play.last_spent)
	ok("…taken back: the full vial, no spare one", names(gr) == ["Diamond Dust (1,000 gp) x1"], names(gr))
	var idn := pc("2024", "Wizard", [item("Pearl (100 gp)")], [spell("Identify", "2024", "Wizard")])
	Play.cast(idn, 0)
	ok("Identify keeps its pearl", names(idn) == ["Pearl (100 gp) x1"] and not Play.last_spent.has("mats"), names(idn))
	var rep := pc("2024", "Cleric", [], [spell("Gentle Repose", "2024")])
	Play.cast(rep, 0)
	ok("Gentle Repose: two copper", int(rep.currency.cp) == 3)
	Play.unspend(rep, Play.last_spent)
	ok("…and back", int(rep.currency.cp) == 5)
	M.rule = "off"
	ch.items = [item("Diamond (300 gp)")]
	Play.cast(ch, 0)
	ok("not needed: the diamond stays", names(ch) == ["Diamond (300 gp) x1"] and not Play.last_spent.has("mats"))

# ---------- one for each corpse or creature ----------
func _counted() -> void:
	M.rule = "costly"
	for y in ["2014", "2024"]:
		var cu := spell("Create Undead", y)
		var ch := pc(y, "Cleric", [item("Black Onyx (50 gp)"), item("Black Onyx (150 gp)", 2), item("Black Onyx (200 gp)")], [cu])
		ok(y + "'s Create Undead: a stone for each corpse, three here (not the 50 gp one)", M.asks(ch, cu) == {"one": "corpse", "many": "corpses", "by": "each", "most": 3}, M.asks(ch, cu))
		ok("…its card", M.lines(ch, cu).map(func(x): return x[0]) == ["Needs: black onyx stone worth 150+ gp for each corpse", "In your Gear: 2 × Black Onyx (150 gp), Black Onyx (200 gp), enough for 3 corpses"], M.lines(ch, cu))
		ok("…not used up (the spell doesn't say so)", M.take(ch, cu, 3).is_empty() and names(ch).size() == 3)
		var ap := spell("Astral Projection", y)
		var az := pc(y, "Cleric", [item("Jacinth (1,000 gp)", 4), item("Silver Bar (100 gp)", 3)], [ap])
		ok(y + "'s Astral Projection: three, by the silver bars", M.asks(az, ap).most == 3 and M.asks(az, ap).many == "creatures", M.asks(az, ap))
		var took: Array = M.take(az, ap, 3)
		ok("…all used up", names(az) == ["Jacinth (1,000 gp) x1"] and M.words(took) == "3 × Jacinth (1,000 gp), 3 × Silver Bar (100 gp)", [names(az), M.words(took)])
		M.give_back(az, took)
		ok("…and given back", names(az) == ["Jacinth (1,000 gp) x4", "Silver Bar (100 gp) x3"], names(az))
	ok("the slot's own most: three corpses with a 6th-level one, five with an 8th", M.allows({"name": "Create Undead"}, 6) == 3 and M.allows({"name": "Create Undead"}, 8) == 5 and M.allows({"name": "Astral Projection"}, 9) == 9)
	var im := spell("Imprisonment", "2014", "Wizard")
	var wz := pc("2014", "Wizard", [item("Statuette (5,000 gp)")], [im])
	ok("2014's Imprisonment: 500 gp per Hit Die, so ten of them", M.asks(wz, im).most == 10 and M.asks(wz, im).by == "gp", M.asks(wz, im))
	ok("the others aren't counted", M.asks(pc("2024", "Cleric", [item("Diamond (300 gp)", 3)], []), spell("Revivify", "2024")).is_empty())
	# Every costly spell can be met from the app's own gear list, so nobody has to know what to type.
	var all: Array = SRD.GEAR.map(func(g): return item(str(g[0]), 9))
	var odd := []
	for y in ["2014", "2024"]:
		for k in Spells.data()[y]:
			for x in M.needs_of(str(Spells.data()[y][k].components)):
				if x.has("coin"):
					continue
				var nm: String = M.called(x)
				if nm == "" or not M._find(pc(y, "Cleric", all.filter(func(e): return e.name == nm.get_slice(" × ", nm.get_slice_count(" × ") - 1)), []), x).ok:
					odd.append([y, k, x.words, nm])
	ok("every costly spell's material is in the gear list, by a name that does for it", odd.is_empty(), odd)
	var hf := spell("Heroes' Feast", "2024")
	ok("…and said", M.tip(pc("2024", "Cleric", [], [hf]), hf) == "When you get it, add it in Gear as Gem-Encrusted Bowl (1,000 gp).", M.tip(pc("2024", "Cleric", [], [hf]), hf))

# ---------- 2024's Subtle Spell ----------
func _subtle() -> void:
	M.rule = "all"
	var mk := func(y: String, sp_name: String, used := 0) -> Dictionary:
		return pc(y, "Sorcerer", [], [spell(sp_name, y, "Sorcerer")], {"features": [{"name": "Metamagic: Subtle Spell"}], "resources": [{"name": "Sorcery Points", "max": 5, "used": used, "reset": "long"}]})
	var ch: Dictionary = mk.call("2024", "Fireball")
	var sp: Dictionary = ch.spells[0]
	ok("no pouch: not without choosing Subtle Spell, and the card offers it", not Play.can_cast(ch, 0) and M.lines(ch, sp)[-1][0] == "Or Subtle Spell, for 1 sorcery point", M.lines(ch, sp))
	M.subtle = M.key(sp)
	ok("Subtle Spell: cast, a slot and 1 sorcery point", Play.can_cast(ch, 0) and Play.cast(ch, 0) == 3 and int(ch.resources[0].used) == 1 and int(ch.spellSlots.standard[2].used) == 1, [ch.resources, ch.spellSlots])
	ok("…taken back: both", Play.unspend(ch, Play.last_spent) == "your 3rd-level slot and 1 sorcery point (Subtle Spell)" and int(ch.resources[0].used) == 0 and int(ch.spellSlots.standard[2].used) == 0, ch.resources)
	ch.items = [item("Component Pouch")]
	Play.cast(ch, 0)
	ok("with a pouch no point goes", int(ch.resources[0].used) == 0 and not Play.last_spent.has("mats"), ch.resources)
	for x in [["2014", "Fireball", 0, "2014's leaves out only words and gestures"], ["2024", "Chromatic Orb", 0, "not a costly one"], ["2024", "Fireball", 5, "no points left"]]:
		var c: Dictionary = mk.call(x[0], x[1], x[2])
		M.subtle = M.key(c.spells[0])
		ok("…" + x[3], not Play.can_cast(c, 0), M.lines(c, c.spells[0]))
	M.subtle = ""

# A new character's own starting gear holds a pouch or a focus, so the free rules' way stops nobody's
# plain spells on day one.
func _kits() -> void:
	M.rule = "all"
	var bad := []
	for y in ["2014", "2024"]:
		for c in ["Bard", "Cleric", "Druid", "Sorcerer", "Warlock", "Wizard"]:
			var ch := Maker.make({"class": c, "year": y, "species": "Human", "level": 1, "id": "k"})
			var sp := spell("Light", y, c)
			if M.why_not(ch, sp) != "":
				bad.append([y, c, ch.items.map(func(x): return x.name)])
	ok("every caster's starting gear does for plain spells (both years)", bad.is_empty(), bad)

# ---------- the sheet ----------
func _labels(n: Node) -> Array:
	return n.find_children("*", "Label", true, false).filter(func(l): return not l.is_queued_for_deletion()).map(func(l): return str(l.text))

func _frames(n := 6) -> void:
	for i in n:
		await process_frame

func _sheet() -> void:
	M.rule = "costly"
	var net = TableNet.get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.save_cb = func(): pass
	var ch := pc("2024", "Cleric", [], [spell("Greater Restoration", "2024"), spell("Find Familiar", "2024", "Wizard")])
	Spells.fill(ch)
	net.ch = ch
	var sh = load("res://ui/sheet.gd").new().setup(ch)
	root.add_child(sh)
	await _frames()
	var card: Control = sh._spell_open(0)
	root.add_child(card)
	ok("the spell's card: what it needs, and none", "Needs: diamond dust worth 100+ gp, used up" in _labels(card) and "None in your Gear" in _labels(card), _labels(card))
	card.queue_free()
	await sh._cast(0, -1)
	await _frames()
	ok("cast without it: said, and no slot spent", _labels(root).any(func(x): return x.contains("needs diamond dust worth 100+ gp")) and int(ch.spellSlots.standard[4].used) == 0, _labels(root).slice(-8))
	ch.items = [item("Diamond Dust (100 gp)")]
	sh.rebuild()
	card = sh._spell_open(0)
	root.add_child(card)
	ok("the card with it", "In your Gear: Diamond Dust (100 gp)" in _labels(card), _labels(card))
	card.queue_free()
	# Greater Restoration asks who it's for, then which one thing it ends (ui/sheet.gd _ask_ends), before
	# anything is spent.
	sh._cast(0, -1)
	await _frames()
	ok("who it's for: no roll spoken of", "only said: nothing changes here" in _labels(root) and not "only the roll" in _labels(root), _labels(root).slice(-10))
	ok("…you", await _press("You"), _labels(root).slice(-10))
	await _frames()
	ok("asked what it ends, nothing spent yet", "Greater Restoration · what does it end?" in _labels(root) and int(ch.spellSlots.standard[4].used) == 0 and ch.items.size() == 1, _labels(root).slice(-10))
	ok("…its title wraps, inside a phone's width", root.find_children("*", "Label", true, false).filter(func(l): return l.text == "Greater Restoration · what does it end?")[0].autowrap_mode != TextServer.AUTOWRAP_OFF)
	ok("…a curse", await _press("A curse"), _labels(root).slice(-10))
	await _frames()
	ok("cast: the slot and the dust, said", int(ch.spellSlots.standard[4].used) == 1 and ch.items.is_empty() and _labels(root).any(func(x): return x.contains("Used up: Diamond Dust (100 gp)")), [ch.items, _labels(root).slice(-8)])
	await sh._cast(1, -1, true)
	await _frames()
	ok("a ritual needs its incense too", _labels(root).any(func(x): return x.contains("needs burning incense worth 10+ gp")), _labels(root).slice(-8))
	ch.items = [item("Incense (25 gp)")]
	await sh._cast(1, -1, true)
	await _frames()
	ok("…and uses 10 gp of it, no slot", names(ch) == ["Incense (15 gp) x1"] and int(ch.spellSlots.standard[0].used) == 0, names(ch))
	sh.queue_free()
	await _frames()

# Presses the button with these words, newest first.
func _press(text: String) -> bool:
	var l := root.find_children("*", "Label", true, false).filter(func(x): return not x.is_queued_for_deletion() and str(x.text) == text)
	var n: Node = l[-1] if l.size() else null
	while n is Control and n.gui_input.get_connections().is_empty():
		n = n.get_parent()
	if not (n is Control):
		return false
	for down in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = down
		n.gui_input.emit(ev)
	await _frames()
	return true

# ---------- the questions before a cast ----------
func _asked() -> void:
	M.rule = "all"
	var net = TableNet.get_net(self)
	var ch := pc("2024", "Sorcerer", [], [spell("See Invisibility", "2024", "Sorcerer"), spell("Revivify", "2024"), spell("Astral Projection", "2024")],
		{"features": [{"name": "Subtle Spell"}], "resources": [{"name": "Sorcery Points", "max": 5, "used": 0, "reset": "long"}]})
	ch.spellSlots.standard = [2, 3, 9].map(func(l): return {"level": l, "max": 4, "used": 0})
	Spells.fill(ch)
	net.ch = ch
	net.role = "guest"
	net._dm = "dmdev"
	net.combat_log = []
	var told := func(x: String) -> bool: return net.combat_log.any(func(e): return str(e.get("text", "")) == x)
	var sh = load("res://ui/sheet.gd").new().setup(ch)
	root.add_child(sh)
	await _frames()
	var used := func() -> Array: return ch.spellSlots.standard.map(func(x): return int(x.used))
	sh._cast(0, -1)
	await _frames()
	ok("no pouch: asked, nothing spent", _labels(root).any(func(x): return x.contains("If you do have a pouch")) and used.call() == [0, 0, 0], _labels(root).slice(-6))
	ok("…Not now: nothing", await _press("Not now") and used.call() == [0, 0, 0] and ch.items.is_empty())
	sh._cast(0, -1)
	await _frames()
	ok("…Subtle Spell: cast for a point", await _press("Subtle Spell, 1 point") and used.call() == [1, 0, 0] and int(ch.resources[0].used) == 1 and M.subtle == "", [used.call(), ch.resources, M.subtle])
	ok("…and said", _labels(root).any(func(x): return x.contains("Subtle Spell: no materials, 1 sorcery point (4 left)")), _labels(root).slice(-6))
	sh._cast(0, -1)
	await _frames()
	ok("…I have a Component Pouch: in the gear, and cast", await _press("I have a Component Pouch") and names(ch) == ["Component Pouch x1"] and used.call() == [2, 0, 0] and int(ch.resources[0].used) == 1, [names(ch), used.call()])
	ok("…the DM reads it in the history", told.call("Eri added a Component Pouch to their Gear, to cast See Invisibility."), net.combat_log)
	ch.items = [item("Diamond")]
	sh.rebuild()
	sh._cast(1, -1)
	await _frames()
	ok("a diamond with no worth: asked, nothing spent", _labels(root).any(func(x): return x.contains("Is it worth 300 gp or more?")) and used.call() == [2, 0, 0], _labels(root).slice(-6))
	ok("…No: not cast, the diamond stays", await _press("No") and used.call() == [2, 0, 0] and names(ch) == ["Diamond x1"], names(ch))
	ch.items = [item("Diamond", 2)]
	sh.rebuild()
	sh._cast(1, -1)
	await _frames()
	ok("…Yes: cast, one gone, and its worth is written on the other", await _press("Yes, 300 gp") and used.call() == [2, 1, 0] and names(ch) == ["Diamond (300 gp) x1"], [names(ch), used.call()])
	ok("…the DM reads that too", told.call("Eri says their Diamond is worth 300 gp, to cast Revivify."), net.combat_log)
	ch.items = [item("Jacinth (1,000 gp)", 3), item("Silver Bar (100 gp)", 2)]
	sh.rebuild()
	sh._cast(2, -1)
	await _frames()
	ok("Astral Projection: how many, up to two", _labels(root).any(func(x): return x.contains("how many creatures?")) and _labels(root).has("2") and used.call() == [2, 1, 0], _labels(root).slice(-6))
	ok("…two: two of each used up", await _press("2") and used.call() == [2, 1, 1] and names(ch) == ["Jacinth (1,000 gp) x1"], [names(ch), used.call()])
	net.role = ""
	sh.queue_free()
	await _frames()

# ---------- the table ----------
func _table() -> void:
	M.rule = "off"
	var net = TableNet.get_net(self)
	var ch := pc("2024", "Cleric", [], [spell("Revivify", "2024"), spell("Light", "2024")])
	net.ch = ch
	net.role = "guest"
	net._dm = "dmdev"
	net.house = {"use": "on"}
	net._sync_edition()
	ok("a table as before: nothing asked", net.house_rule("materials") == "off" and M.rule == "off")
	net.house = {"use": "on", "materials": "costly"}
	net._sync_edition()
	ok("the DM asks for costly ones: this sheet too", M.rule == "costly" and M.missing(ch) == ["Revivify"], [M.rule, M.missing(ch)])
	net.house = {"use": "off", "ammo": "on"}
	net._sync_edition()
	ok("house rules off, even from before this rule: the free rules' way", net.house_rule("materials") == "all" and M.rule == "all" and M.missing(ch) == ["Revivify", "Light"], [M.rule, M.missing(ch)])
	var said: String = load("res://core/agent_desk.gd")._apply_op(ch, {"op": "cast", "spell": "Revivify"})
	ok("a cast the player's wizard proposes: told why, nothing spent", said.begins_with("no_material: Revivify needs a diamond") and int(ch.spellSlots.standard[2].used) == 0, said)
	var desk = load("res://core/agent_desk.gd")
	var gem := pc("2024", "Cleric", [item("Diamond"), item("Jacinth (1,000 gp)", 2), item("Silver Bar (100 gp)", 2)], [spell("Revivify", "2024"), spell("Astral Projection", "2024")])
	gem.spellSlots.standard = [3, 9].map(func(l): return {"level": l, "max": 2, "used": 0})
	said = desk._apply_op(gem, {"op": "cast", "spell": "Revivify"})
	ok("…a diamond with no worth: it asks the player", said.begins_with("unknown_worth: it needs a diamond worth 300+ gp") and int(gem.spellSlots.standard[0].used) == 0, said)
	said = desk._apply_op(gem, {"op": "cast", "spell": "Astral Projection", "many": 3})
	ok("…three creatures with enough for two: no", said == "no_material: their Gear has enough for 2 creatures", said)
	desk._apply_op(gem, {"op": "cast", "spell": "Astral Projection", "many": 2})
	ok("…two: cast, two of each gone", names(gem) == ["Diamond x1"] and int(gem.spellSlots.standard[1].used) == 1, names(gem))
	var dt: String = load("res://core/agent_tools.gd").details(ch, "spell", "Revivify")
	ok("…and reads what it needs", dt.contains("This table asks for spell materials. Needs: a diamond worth 300+ gp, used up. None in your Gear."), dt.right(200))
	net.role = ""
	net._sync_edition()
	ok("away from the table: nothing asked", M.rule == "off")

# ---------- loot ----------
func _loot() -> void:
	var rng := RandomNumberGenerator.new()
	var drops := func() -> Array:
		rng.seed = 7
		return range(400).map(func(i): return str(Loot._pick("common" if i % 2 else "uncommon", [], rng).name))
	M.rule = "off"
	var off: Array = drops.call()
	M.rule = "costly"
	var some: Array = drops.call()
	M.rule = "all"
	var all: Array = drops.call()
	ok("gems drop when the table asks for them, not else", "Diamond (300 gp)" in some and "Pearl (100 gp)" in some and not ("Diamond (300 gp)" in off) and not ("Component Pouch" in off), off.slice(0, 5))
	ok("the pouch only when a pouch is asked for", "Component Pouch" in all and not ("Component Pouch" in some))
	var bad := []
	for tier in ["common", "uncommon", "plain"]:
		for e in Loot.drops().materials[tier]:
			if Loot.art_of(str(e.name)) != str(e.art) or SRD.find(str(e.name)).is_empty() or (tier != "plain" and M.worth({"name": e.name}) <= 0.0):
				bad.append(e.name)
	ok("each has its picture, its place in the gear list and its worth", bad.is_empty(), bad)
	ok("the type-ahead has them", SRD.search("diamond").any(func(e): return str(e.name) == "Diamond (300 gp)"), SRD.search("diamond").map(func(e): return e.name))
