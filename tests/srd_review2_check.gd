# The second code review of 2026-12-23: what changes a monster's save (Fey Ancestry, Two Heads, Hideous
# Laughter, Sleep, Ensnaring Strike, True Polymorph, a rakshasa and the slot used), areas the words gave in
# another way, later damage told as magic, a failed save's worded effect, "No effect" and the cover chip, the
# Aura of Protection's +1, level 20's scores, the Land druid's cantrip, a Lore bard's two spells, the dice kept
# over a Refresh, and what Slow and Grease look like. Each fails without its fix.
# Then the third review's of the same day: a scroll's later damage, spells by D&D Beyond's names, a 2024 Lore bard's
# Discoveries always prepared.
# Run through tests/all.sh (srd_review2), in its own HOME.
extends "res://tests/srd_area_check.gd"

const SaveEdge := preload("res://core/save_edge.gd")
const Monsters := preload("res://core/monsters.gd")
const Rules := preload("res://core/engine.gd")
const Maker := preload("res://core/maker.gd")
const LevelUp := preload("res://core/level_up.gd")
const Build := preload("res://core/build_plan.gd")
const SpellList := preload("res://core/spell_list.gd")
const Refresh := preload("res://core/refresh.gd")
const Effects := preload("res://core/effects.gd")
const SpellFx := preload("res://ui/fx/spell_fx.gd")
const HitCard := preload("res://ui/hit_card.gd")
const ItemSpells := preload("res://core/item_spells.gd")
const AttackFx := preload("res://ui/fx/attack_fx.gd")

var ends := 0

func _run() -> void:
	net = load("res://core/table_net.gd").get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.save_cb = func(): pass
	var im := Image.create(400, 400, false, Image.FORMAT_RGB8)
	im.fill(Color(0.4, 0.4, 0.4))
	im.save_jpg("user://t.jpg")
	Sub.source_code = "extends \"res://ui/sheet.gd\"\nvar said := \"\"\nvar aims := []\nfunc _aim_first(what: String, reach_ft: int, max_ft := -1, many := false) -> String:\n\taims.append(what)\n\treturn \"\"\n" \
		+ "func _toast(a, b, c = null, d = 4.0, e = null) -> void:\n\tsaid += str(a) + str(b)\n"
	ok("the sheet stand-in reads", Sub.reload() == OK)
	_edges()
	_areas()
	_schools()
	_named()
	_made()
	_lore()
	_looks()
	await _later()
	await _scroll_later()
	await _named_cast()
	await _worded()
	await _cover_off()
	ok("every part ran to its end", ends == 12, ends)
	print("srd_review2: %s" % ("all passed" if fails == 0 else "%d failed" % fails))
	quit(0 if fails == 0 else 1)

static func _m(name: String, year: String) -> Dictionary:
	for k in Monsters.all(year):
		if str(Monsters.all(year)[k].get("name", "")) == name:
			return Monsters.all(year)[k]
	return {}

func _of(name: String, year: String, ab: String, how := {}) -> Dictionary:
	var st := _m(name, year)
	ok("%s is in %s's monsters" % [name, year], not st.is_empty())
	return SaveEdge.of(st, [], ab, {"magic": true, "year": year}.merged(how, true))

# ---------- what changes a monster's save ----------
func _edges() -> void:
	var e := _of("Drow", "2014", "dex", {"spell": "Fireball"})
	ok("a drow's Fey Ancestry is nothing against a Fireball", e.adv.is_empty() and e.mode == 0, e)
	e = _of("Drow", "2014", "wis", {"spell": "Charm Person", "cond": ["Charmed"]})
	ok("…against being charmed it counts", e.adv == ["Fey Ancestry"], e)
	e = _of("Ettin", "2014", "con", {"spell": "Blindness/Deafness", "cond": ["Blinded"]})
	ok("an ettin's Two Heads: against being blinded, a CON save too", e.adv.size() == 1 and str(e.adv[0]).begins_with("Two Heads"), e)
	ok("…not against a poison", _of("Ettin", "2014", "con", {"spell": "Ray of Sickness", "cond": ["Poisoned"]}).adv.is_empty())
	var dull := {}
	for k in Monsters.all("2014"):
		var st: Dictionary = Monsters.all("2014")[k]
		if st.get("abilities") is Array and int(st.abilities[3]) in [4, 5]:
			dull[int(st.abilities[3])] = st
	ok("2014 has creatures of INT 4 and 5", dull.size() == 2, dull.keys())
	var laugh := {"magic": true, "year": "2014", "spell": "Hideous Laughter"}
	ok("2014 Hideous Laughter: nothing at INT 4", SaveEdge.of(dull[4], [], "wis", laugh).none and not SaveEdge.of(dull[5], [], "wis", laugh).none)
	ok("…2024's has no such line", not SaveEdge.of(dull[4], [], "wis", laugh.merged({"year": "2024"}, true)).none)
	e = _of("Zombie", "2024", "wis", {"spell": "Sleep"})
	ok("2024 Sleep: one that can't be exhausted succeeds", (str(_m("Zombie", "2024").get("cond_immune", "")).to_lower().contains("exhaustion")) == (e.sure == 1), e)
	var tired := 0
	for k in Monsters.all("2024"):
		var st: Dictionary = Monsters.all("2024")[k]
		if str(st.get("cond_immune", "")).to_lower().contains("exhaustion"):
			tired += 1 if SaveEdge.of(st, [], "wis", {"magic": true, "year": "2024", "spell": "Sleep"}).sure == 1 else 0
	ok("…all of them (%d)" % tired, tired > 30, tired)
	ok("…a bandit rolls", _of("Bandit", "2024", "wis", {"spell": "Sleep"}).sure == 0)
	ok("2024 Ensnaring Strike: a Large one has advantage", _of("Ogre", "2024", "str", {"spell": "Ensnaring Strike"}).mode == 1)
	ok("…a Medium one hasn't", _of("Bandit", "2024", "str", {"spell": "Ensnaring Strike"}).mode == 0)
	ok("2014 True Polymorph: nothing to a shapechanger", _of("Doppelganger", "2014", "wis", {"spell": "True Polymorph"}).none and not _of("Bandit", "2014", "wis", {"spell": "True Polymorph"}).none)
	ok("2014 rakshasa: a Fireball does nothing", _of("Rakshasa", "2014", "dex", {"spell": "Fireball"}).none)
	ok("…with a level 6 slot neither", _of("Rakshasa", "2014", "dex", {"spell": "Fireball", "lv": 6}).none)
	e = _of("Rakshasa", "2014", "dex", {"spell": "Fireball", "lv": 7})
	ok("…with a level 7 slot it's a level 7 spell: a save, with advantage", not e.none and e.mode == 1, e)
	ok("the slot comes with the attack", int(SaveEdge.how_of({"magic": true, "attack": "Fireball", "lv": 7.0}).lv) == 7 and int(SaveEdge.how_of({"magic": true, "lv": "x"}).lv) == 0)
	ends += 1

# ---------- areas said another way ----------
func _areas() -> void:
	var a := func(n: String, y: String) -> String:
		var x: Dictionary = Area.of_spell(SrdSpells.find(n, y))
		return "" if x.is_empty() else "%s %d" % [x.shape, int(x.size)]
	for y in ["2014", "2024"]:
		ok("%s Confusion: a 10-foot sphere" % y, a.call("Confusion", y) == "sphere 10", a.call("Confusion", y))
		ok("%s Gust of Wind: a 60-foot line" % y, a.call("Gust of Wind", y) == "line 60", a.call("Gust of Wind", y))
		ok("%s Storm of Vengeance: a big sphere" % y, a.call("Storm of Vengeance", y) in ["sphere 360", "sphere 300"], a.call("Storm of Vengeance", y))
	ok("a range of Sight is far, not from you", Area._range_feet({"range": {"origin": "Sight"}}) == 5280, Area._range_feet({"range": {"origin": "Sight"}}))
	ok("Zone of Truth and 2014 Gust of Wind: asked as their turn starts", InApp.save_cond_of("Zone of Truth", "2014").get("at_turn", false) and InApp.save_cond_of("Zone of Truth", "2024").get("at_turn", false)
		and InApp.save_cond_of("Gust of Wind", "2014").get("at_turn", false) and str(InApp.save_cond_of("Gust of Wind", "2014").note).contains("starts its turn"))
	ok("…2024 Gust of Wind: at once, and as their turn ends", not InApp.save_cond_of("Gust of Wind", "2024").get("at_turn", false) and str(InApp.save_cond_of("Gust of Wind", "2024").note).contains("ends its turn"))
	ends += 1

# ---------- three healing spells' schools: the SRD 5.1's own PDF, not Open5e's ----------
func _schools() -> void:
	for w in [["Mass Cure Wounds", "2014", "Evocation"], ["Mass Heal", "2014", "Evocation"], ["Revivify", "2014", "Necromancy"],
			["Mass Cure Wounds", "2024", "Abjuration"], ["Mass Heal", "2024", "Abjuration"], ["Revivify", "2024", "Necromancy"]]:
		ok("%s %s is %s" % [w[1], w[0], w[2]], str(SrdSpells.find(w[0], w[1]).get("school", "")) == w[2], SrdSpells.find(w[0], w[1]).get("school"))
	ends += 1

# ---------- a spell by the name D&D Beyond has for it ----------
const THEIRS := {"Tasha's Hideous Laughter": "Hideous Laughter", "Evard's Black Tentacles": "Black Tentacles", "Otto's Irresistible Dance": "Irresistible Dance",
	"Otiluke's Resilient Sphere": "Resilient Sphere", "Bigby's Hand": "Arcane Hand", "Mordenkainen's Sword": "Arcane Sword", "Melf's Acid Arrow": "Acid Arrow",
	"Nystul's Magic Aura": "Arcanist's Magic Aura", "Leomund's Tiny Hut": "Tiny Hut"}

func _named() -> void:
	for n in THEIRS:
		ok("%s is the free rules' %s" % [n, THEIRS[n]], SrdSpells.called(n) == THEIRS[n], SrdSpells.called(n))
	ok("a name of their own stays", SrdSpells.called("Hunter's Mark") == "Hunter's Mark" and SrdSpells.called("Ada’s Odd Glow") == "Ada’s Odd Glow" and SrdSpells.called("Fireball") == "Fireball")
	for y in ["2014", "2024"]:
		for n in THEIRS:
			var want := InApp.save_cond_of(THEIRS[n], y)
			ok("%s %s does the same" % [y, n], InApp.save_cond_of(n, y) == want and InApp.buff_of(n, y) == InApp.buff_of(THEIRS[n], y)
				and SrdSpells.summon_move({"name": n}) == SrdSpells.summon_move({"name": THEIRS[n]})
				and AttackFx.kind_of(n, "force", false, true) == AttackFx.kind_of(THEIRS[n], "force", false, true), InApp.save_cond_of(n, y))
		ok("%s: a failed save against Tasha's Hideous Laughter does something" % y, "Prone" in InApp.save_cond_of("Tasha's Hideous Laughter", y).get("cond", []))
	ok("2014 Tasha's Hideous Laughter: nothing to an INT of 4 or less", SaveEdge.of({"abilities": [10, 10, 10, 3, 10, 10]}, [], "wis", {"magic": true, "year": "2014", "spell": "Tasha's Hideous Laughter"}).none)
	ends += 1

# ---------- characters made and levelled ----------
static func _score(ch: Dictionary, a: String) -> int:
	return int(Rules.compute(ch).abilities[a].score)

func _made() -> void:
	# A paladin's own aura, at a CHA under 12.
	for cha in [[8, 1], [10, 1], [16, 3]]:
		var pal: Dictionary = Maker.make({"year": "2014", "class": "Paladin", "level": 6, "name": "Ada", "id": "ada", "scores": {"str": 15, "dex": 10, "con": 12, "int": 10, "wis": 10, "cha": cha[0]}, "species": "Dwarf"})
		var mine := 0
		for p in Rules.compute(pal).saves.str.parts:
			if str(p.label).begins_with("Aura of Protection"):
				mine = int(p.value)
		var want: int = maxi(1, int(Rules.compute(pal).abilities.cha.mod))
		ok("Aura of Protection at CHA %d: %+d on their own saves" % [cha[0], want], mine == want and mine == int(Effects.aura_of(pal)[0]), [mine, want])
	# Level 20.
	for y in ["2014", "2024"]:
		var b19: Dictionary = Maker.make({"year": y, "class": "Barbarian", "level": 19, "name": "Ada", "id": "ada"})
		var b20: Dictionary = b19.duplicate(true)
		var rec: Dictionary = Maker.level(b20)
		var top := 24 if y == "2014" else 25
		ok("%s Primal Champion: STR and CON up by 4, %d at most" % [y, top], ["str", "con"].all(func(a): return _score(b20, a) == mini(top, _score(b19, a) + 4)), [_score(b19, "str"), _score(b20, "str"), _score(b19, "con"), _score(b20, "con")])
		var more: int = int(Rules.compute(b20).hitPoints.max) - int(Rules.compute(b19).hitPoints.max)
		ok("…its CON is in the level's hit points", more == int(rec.hp_add) and more > 20 + LevelUp.average(12), [more, rec.hp_add])
		var raw := b19.duplicate(true)
		raw.abilities.str["override"] = null
		raw.abilities.str.base = 23
		raw.modifiers = raw.modifiers.filter(func(m): return m.subType != "strength-score")
		Maker.level(raw)
		ok("…from 23: %d, no higher" % top, _score(raw, "str") == top, _score(raw, "str"))
		LevelUp.undo(b20, 0)
		ok("…taken back with the level", ["str", "con"].all(func(a): return _score(b20, a) == _score(b19, a)), [_score(b20, "str"), _score(b19, "str")])
		var m20: Dictionary = Maker.make({"year": y, "class": "Monk", "level": 20, "name": "Ada", "id": "ada"})
		var m19: Dictionary = Maker.make({"year": y, "class": "Monk", "level": 19, "name": "Ada", "id": "ada"})
		var by := 4 if y == "2024" else 0
		ok("%s monk 20: DEX and WIS up by %d" % [y, by], ["dex", "wis"].all(func(a): return _score(m20, a) == mini(25 if by > 0 else 30, _score(m19, a) + by)), [_score(m19, "dex"), _score(m20, "dex")])
	# 2014's Circle of the Land.
	for lv in [[2, 3], [4, 4], [11, 5]]:
		var dr: Dictionary = Maker.make({"year": "2014", "class": "Druid", "level": lv[0], "name": "Ada", "id": "ada"})
		ok("a 2014 Land druid %d: %d cantrips" % lv, SpellList.caster(dr, "Druid").cantrips == [lv[1], lv[1]], [dr.classes[0].subclass, SpellList.caster(dr, "Druid").cantrips])
	var d24: Dictionary = Maker.make({"year": "2024", "class": "Druid", "level": 4, "name": "Ada", "id": "ada", "picks": {"order": ["Warden"]}})
	ok("…2024's gives none", int(SpellList.caster(d24, "Druid").cantrips[1]) == 3, SpellList.caster(d24, "Druid").cantrips)
	# The dice come along at a Refresh.
	var old: Dictionary = Maker.make({"class": "Monk"})
	old["dice"] = {"worn": "ember", "nat20": 7}
	ok("a Refresh keeps the dice worn and earned", Refresh.merge(old, Maker.make({"class": "Monk"})).get("dice", {}) == old.dice, Refresh.merge(old, Maker.make({"class": "Monk"})).get("dice"))
	ends += 1

# ---------- a Lore bard's two spells of any class ----------
func _lore() -> void:
	for y in ["2014", "2024"]:
		var b5: Dictionary = Maker.make({"year": y, "class": "Bard", "level": 5, "name": "Ada", "id": "ada"})
		var b6: Dictionary = b5.duplicate(true)
		Maker.level(b6, {}, false)
		var o := SpellList.open(b6, Rules.compute(b6))
		ok("%s Lore bard 6: two more to pick, said" % y, o.size() == 1 and int(o[0].secret) == 2 and SpellList.open_text(o[0]).contains("2 spells from any class (Additional Magical Secrets)" if y == "2014" else "2 spells from the Cleric, Druid or Wizard list (Magical Discoveries)"), o)
		ok("…not at level 5", SpellList.open(b5, Rules.compute(b5)).is_empty() and SpellList.caster(b5, "Bard").free == [0, 0], SpellList.open(b5, Rules.compute(b5)))
		Maker.fill_spells(b6)
		var mine: Array = b6.spells.filter(func(x): return x.get("added") is Dictionary and x.added.get("secret", false)).map(func(x): return str(x.name))
		ok("…made in the app: picked, off the bard's list", mine == ["Counterspell", "Fireball"] and SpellList.open(b6, Rules.compute(b6)).is_empty(), [mine, SpellList.open(b6, Rules.compute(b6))])
		var c := SpellList.caster(b6, "Bard", Rules.compute(b6))
		ok("…and they aren't counted with the others", c.spells[0] == c.spells[1] and c.free == [2, 2], c)
		# One of the bard's own list, or an import's with no mark, takes such a place.
		for x in b6.spells:
			if x.name == "Fireball":
				x.erase("added")
		c = SpellList.caster(b6, "Bard", Rules.compute(b6))
		ok("…an unmarked one (an import's) isn't one too many", c.spells[0] == c.spells[1] and c.free == [2, 2], c)
		# A plan that names one: it's taken there.
		var b7: Dictionary = b5.duplicate(true)
		b7["build"] = {"year": y, "spells": ["Revivify", "Wish"], "levels": []}
		var rec: Dictionary = Maker.level(b7, {}, false)
		ok("…a plan's Revivify goes in one of the two", "Revivify" in Build.learn(b7, rec) and b7.spells.any(func(x): return x.name == "Revivify" and x.added.get("secret", false)), b7.spells.map(func(x): return x.name))
	# 2024: "You always have the chosen spells prepared": never two too many.
	for lv in [5, 6, 10, 14]:
		var b: Dictionary = Maker.make({"year": "2024", "class": "Bard", "level": lv, "name": "Ada", "id": "ada"})
		var lim: Dictionary = Play.prepare_limits(b, Rules.compute(b))[0]
		ok("2024 Lore bard %d: as many prepared as they may" % lv, lim.count == lim.max, lim)
		var two: Array = b.spells.filter(func(x): return x.get("alwaysPrepared", false) and x.source == "Bard")
		ok("…the two Discoveries always are, and can still be taken off", two.size() == (0 if lv < 6 else 2) and two.all(func(x): return SpellList.removable(b, b.spells.find(x))), two.map(func(x): return x.name))
		for x in two:  # made by a version before
			x["alwaysPrepared"] = false
		lim = Play.prepare_limits(b, Rules.compute(b))[0]
		ok("…one made before that: not two too many either", lim.count == lim.max, lim)
	# D&D Beyond's, one of them on the Bard list as well (a wizard's Dispel Magic).
	var dd: Dictionary = Maker.make({"year": "2024", "class": "Bard", "level": 6, "name": "Ada", "id": "ada"})
	dd.spells = dd.spells.filter(func(x): return x.name != "Counterspell" and x.name != "Dispel Magic")
	for x in dd.spells:
		x.erase("added")
	dd.spells.append(SrdSpells.find("Dispel Magic", "2024").merged({"source": "Bard", "prepared": true, "alwaysPrepared": true}, true))
	ok("2024: an always prepared one of the bard's own list is a Discovery too", SpellList.caster(dd, "Bard").free == [2, 2], SpellList.caster(dd, "Bard"))
	var dn: Dictionary = Maker.make({"year": "2024", "class": "Bard", "level": 6, "name": "Ada", "id": "ada"})
	for x in dn.spells:
		if x.get("added") is Dictionary and x.added.get("secret", false):
			x.erase("added")
			x["alwaysPrepared"] = true
	ok("2024: always prepared and off the list (D&D Beyond's): those are the two", SpellList.caster(dn, "Bard").free == [2, 2] and SpellList.open(dn, Rules.compute(dn)).is_empty(), SpellList.caster(dn, "Bard"))
	ends += 1

# ---------- what a spell with no damage type looks like ----------
func _looks() -> void:
	for n in [["Slow", "cube"], ["Grease", "cube"], ["Gust of Wind", "line"], ["Web", "cube"], ["Some Cube", "cube"], ["Some Cone", "cone"]]:
		var fx := SpellFx.pick(n[0], SpellFx.tint(n[0], ""), n[1])
		ok("%s doesn't burn" % n[0], fx != "" and not fx.begins_with("fire") and SpellFx.shader(fx) != null and SpellFx.ramp_key(fx, SpellFx.tint(n[0], "")) != "fire", fx)
	ok("Burning Hands still does", SpellFx.pick("Burning Hands", "fire", "cone") == "fire_wave")
	ends += 1

# ---------- later damage: magic, by the caster's rules, with its slot ----------
func _later() -> void:
	var ch := _pc("2014", ["Moonbeam", "Fireball"])
	var ss = await _sheet(ch)
	await _cast(ss, "Moonbeam", 7)
	net._out.clear()
	ss.roll_later(_idx(ss, "Moonbeam"))
	await _pick_first()
	var r := _sent(net, "attack")
	ok("Moonbeam's later damage says it's magic, the rules and the slot", r.size() == 1 and r[0].get("magic", false) == true and str(r[0].get("ed", "")) == "2014" and int(r[0].get("lv", 0)) == 7, r)
	if r.size():
		var how := SaveEdge.how_of(r[0])
		ok("…so a shapechanger has disadvantage", SaveEdge.of(_m("Doppelganger", "2014"), [], "con", how).mode == -1, how)
	Play.end_concentration(ch)
	var f := await _cast(ss, "Fireball", 7)
	ok("a Fireball from a level 7 slot says so", f.sent.size() == 2 and f.sent.all(func(x): return int(x.get("lv", 0)) == 7), f.sent)
	await _bye(ss)
	ends += 1

# ---------- later damage of a spell cast from a scroll: the spell is off the sheet by then ----------
func _scroll_later() -> void:
	for n in ["Acid Arrow", "Delayed Blast Fireball"]:
		var ch := _pc("2014", [], {"items": [{"id": "sc", "name": "Spell Scroll (%s)" % n, "quantity": 30}]})
		var ss = await _sheet(ch)
		for k in 30:  # (an arrow that misses leaves nothing for later)
			ss.cast_from_item(ItemSpells.options(ch).filter(func(o): return str(o.spell) == n)[0], 0)
			for w in 40:  # (the Fireball's card: who's in it)
				await process_frame
				var p := _still()
				if p != null and p._cast != null:
					await _frames(3)
					_press(p._cast)
					break
			await _frames(20)
			if ItemSpells.casting == 0 and _idx(ss, n) >= 0:
				break
		var i := _idx(ss, n)
		ok("%s from a scroll: its damage is still to come" % n, i >= 0, ss.said)
		if i >= 0:
			net._out.clear()
			ss.said = ""
			if n != "Acid Arrow":
				ch.state["grown"] = {"1": true}  # it waited a turn (else it asks how many)
			ss.roll_later(i)
			await _pick_first()
			var r := _sent(net, "attack")
			ok("…rolled: it reaches the DM", r.size() == 1 and r[0].attack == n and int(r[0].dmg) > 0 and int(r[0].lv) == (2 if n == "Acid Arrow" else 7), [r, ss.said])
			ok("…and the scroll's spell is gone from the sheet", not ch.spells.any(func(x): return x.name == n), ch.spells.map(func(x): return x.name))
		await _bye(ss)
	ends += 1

# ---------- a spell by D&D Beyond's name, cast at the table ----------
func _named_cast() -> void:
	var ch := _pc("2014", ["Hideous Laughter"])
	ch.spells[0]["name"] = "Tasha's Hideous Laughter"
	var ss = await _sheet(ch)
	var c := await _cast(ss, "Tasha's Hideous Laughter")
	ok("Tasha's Hideous Laughter reaches the DM, with what a failed save does", c.sent.size() == 1 and "Prone" in c.sent[0].get("cond", []), c.sent)
	await _bye(ss)
	ch = _pc("2014", ["Arcane Sword"])
	ch.spells[0]["name"] = "Mordenkainen's Sword"
	ss = await _sheet(ch)
	await _cast(ss, "Mordenkainen's Sword")
	ok("Mordenkainen's Sword: on the map, sent each turn", SrdSpells.summons_on(ch).size() == 1, SrdSpells.summons_on(ch))
	await _bye(ss)
	ends += 1

# ---------- a failed save with a worded effect, on the player's own card ----------
func _worded() -> void:
	var ch := _pc("2014", ["Slow"])
	var ss = await _sheet(ch)
	var slow := {"from": "Eri's Slow", "attack": "Slow", "save_ab": "wis", "cond_fail": "", "fail": "slowed", "cond_note": "Half speed, no reactions."}
	net._combat_in("eridev", _hit("w1", slow))
	await _frames()
	var p := _pad()
	ok("caught in Slow: the card says what a failure does", p != null and _text(p).contains("On a fail: slowed."), _text(p) if p != null else "no card")
	if p != null:
		p._finish({"n": 2})
	await _frames()
	var on := _text(root)
	ok("…failed: what it does, and the spell's note", on.contains("Slowed.") and on.contains("Half speed, no reactions.") and not on.contains("Your DM says what happens"), on.right(400))
	await _bye(ss)
	ends += 1

# ---------- "No effect" on the DM's card, and the cover ----------
func _cover_off() -> void:
	var ch := _pc("2014", [])
	var ss = await _sheet(ch)
	for x in ch.maps[0].tokens:
		if x.id == "b1":
			x.art = "rakshasa"
	var th: Dictionary = load("res://ui/themes.gd").get_theme("obsidian")
	var last := func() -> Dictionary:
		var out := {}
		var todo: Array = [root]
		while todo.size():
			var c: Node = todo.pop_back()
			if str(c.get_meta("kind", "")) == "dm_hit" and not c.is_queued_for_deletion():
				out = c.get_meta("s")
			todo.append_array(c.get_children())
		return out
	var ball := {"who": "Eri", "dev": "eridev", "attack": "Fireball", "to": "Sorrel", "to_id": "b1", "dmg": 20, "type": "fire", "crit": false, "save": true, "save_ab": "dex", "dc": 15, "half": true, "magic": true, "ed": "2014"}
	HitCard.player_attack(self, th, ball.merged({"id": "c1", "lv": 3}), net, 10, 12)
	await _frames()
	var s: Dictionary = last.call()
	ok("a rakshasa and a Fireball: No effect, and no cover to tap", str(s.options[int(s.pick)].t) == "No effect" and not HitCard._cover_fits(s), s)
	HitCard.player_attack(self, th, ball.merged({"id": "c2", "lv": 7}), net, 10, 12)
	await _frames()
	s = last.call()
	ok("…from a level 7 slot it saves, and cover can count", str(s.options[int(s.pick)].t) != "No effect" and HitCard._cover_fits(s), s)
	await _bye(ss)
	ends += 1
