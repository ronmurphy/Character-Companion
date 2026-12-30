# The free rules' spells of level 6 to 9, and the faults in the app's own spell data found beside them (SRD 5.1 and
# 5.2, spells; docs/srd/spells-6.md to spells-8.md): the data, characters made before, what hangs on a creature's hit
# points on the DM's device, who's in a wall, Meteor Swarm's points, Conjure Celestial's two lights, the good ones.
# With tests/srd_second_check.gd's sheet and helpers. Through tests/all.sh (spells_high), in its own HOME.
extends "res://tests/srd_second_check.gd"

const Lands := preload("res://tests/srd_area_check.gd")
const Area := preload("res://core/area.gd")
const InApp := preload("res://core/in_app.gd")
const ItemPlay := preload("res://core/item_play.gd")
const Checks := preload("res://core/checks.gd")
const CombatLog := preload("res://ui/combat_log.gd")
const PlayHistory := preload("res://core/play_history.gd")
const HitCard := preload("res://ui/hit_card.gd")
const CHECKS := 95

var ran := 0
var th: Dictionary

func ok(what: String, good: bool, got = "") -> void:
	ran += 1
	super(what, good, got)

func _run() -> void:
	th = load("res://ui/themes.gd").get_theme("obsidian")
	net = load("res://core/table_net.gd").get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.save_cb = func(): pass
	Sub.source_code = "extends \"res://ui/sheet.gd\"\nfunc _aim_first(what: String, reach_ft: int, max_ft := -1, many := false) -> String:\n\treturn \" → Sorrel\"\n" \
		+ "var placing := false\nfunc _area_wanted() -> bool:\n\treturn placing\nfunc _worth_ok(sp: Dictionary, n := 1) -> bool:\n\treturn true\n" \
		+ "func _aim_more(what: String, reach: int, most: int, desc := \"\", leap := false) -> Dictionary:\n\treturn {\"to\": []}\n" \
		+ "var says := []\nvar asked := []\nfunc _ask_type(name: String, picks: Array, last: String, words := {}, ask := \"\", hint := \"\") -> String:\n\tasked.append([name, picks, ask, hint])\n\treturn str(says.pop_front()) if says.size() else \"\"\n" \
		+ "var rolled := []\nfunc _roll_text_real(expr: String, title: String, dmg := false) -> Array:\n\trolled.append(expr)\n\treturn await super(expr, title, dmg)\n" \
		+ "var nat := 12\nfunc _hit_roll(bonus: int, title := \"Attack\", a := {}) -> Array:\n\treturn [\"%d + %d\" % [nat, bonus], nat + bonus, nat, []]\n"
	var err := Sub.reload()
	ok("the check's own sheet loads", err == OK, err)
	if err == OK:
		_data()
		_before()
		_numbers()
		_good()
		await _dies()
		await _harm()
		await _words()
		await _wall()
		await _swarm()
		await _lights()
		await _fey()
		await _strike()
		await _feast()
		await _minor()
	if ran != CHECKS:
		print("FAIL %d checks ran, not %d: one crashed on the way (or CHECKS is old)" % [ran, CHECKS])
		fails += 1
	print("spells_high: ", "all passed" if fails == 0 else "%d failed" % fails)
	quit(1 if fails else 0)

# ---------- the data ----------

func _data() -> void:
	for x in [["Simulacrum", "12 hours"], ["Hallow", "24 hours"], ["Awaken", "8 hours"], ["Plant Growth", "1 action"], ["Scrying", "10 minutes"], ["Heroes' Feast", "10 minutes"]]:
		ok("2024 %s takes %s" % x, str(SrdSpells.find(x[0], "2024").castingTime) == x[1], SrdSpells.find(x[0], "2024").castingTime)
	var wrong := []
	for w in SrdSpells.WAS_TIME:
		for n in SrdSpells.WAS_TIME[w]:
			if str(SrdSpells.find(n, "2024").get("castingTime", w)) == w:
				wrong.append(n)
	ok("none keeps its old time", wrong.is_empty(), wrong)
	for y in ["2014", "2024"]:
		ok(y + "'s Heroes' Feast has no save and no damage", SrdSpells.find("Heroes' Feast", y).save == null and SrdSpells.find("Heroes' Feast", y).damage == null)
		ok(y + "'s Gaseous Form asks for no save", SrdSpells.find("Gaseous Form", y).save == null)
	var cc := SrdSpells.find("Conjure Celestial", "2024")
	ok("2024 Conjure Celestial: 6d12 radiant, DEX, and again", str(cc.damage.dice) == "6d12" and str(cc.save) == "dex" and str(cc.damageWhen) == "again", cc)

# A character made in the app before: only what the app itself had wrong.
func _before() -> void:
	var old := {"Simulacrum": {"castingTime": "1 hour"}, "Heroes' Feast": {"castingTime": "1 minute", "damage": {"dice": "2d10", "type": "poison", "scaling": null, "steps": []}}, "Scrying": {"castingTime": "1 minute"}}
	var ch := _pc("2024", "Wizard", 17, old.keys(), {"meta": {"rules": "2024", "source": "made"}})
	for sp in ch.spells:
		sp.merge(old[sp.name], true)
	ch.spells[2].castingTime = "1 bonus action"  # the player's own
	ok("a character made before is put right", SrdSpells.follow(ch) and str(ch.spells[0].castingTime) == "12 hours" and str(ch.spells[1].castingTime) == "10 minutes" and ch.spells[1].damage == null, ch.spells)
	ok("…what was typed there stays, and it's done once", str(ch.spells[2].castingTime) == "1 bonus action" and not SrdSpells.follow(ch), ch.spells[2].castingTime)
	var im := _pc("2024", "Wizard", 17, ["Simulacrum"], {"meta": {"rules": "2024", "source": "dndbeyond-pdf"}})
	im.spells[0].castingTime = "1 hour"
	SrdSpells.follow(im)
	ok("…an import's stays as it came", str(im.spells[0].castingTime) == "1 hour", im.spells[0].castingTime)
	var hf := _pc("2014", "Cleric", 11, ["Heroes' Feast"], {"meta": {"rules": "2014", "source": "made"}})
	hf.spells[0].save = "wis"
	ok("…2014's Heroes' Feast loses its save", SrdSpells.follow(hf) and hf.spells[0].save == null, hf.spells[0].save)

func _numbers() -> void:
	for y in ["2014", "2024"]:
		var con := SrdSpells.find("Confusion", y)
		ok(y + "'s Confusion: 10 ft, 5 more a slot above 4", [Area.of_spell(con).size, Area.of_spell(con, 4).size, Area.of_spell(con, 6).size] == [10, 10, 20], Area.of_spell(con, 6))
		var g := _pc(y, "Bard", 17, ["Geas"])
		var days := []
		for lv in [5, 7, 8, 9]:
			g.spells[0]["castAt"] = lv
			days.append(SrdSpells.days_of(g, "Geas"))
		ok(y + "'s Geas: 30 days, a year, until it's ended", days == [30, 365, 365, -1], days)
	var ch := _pc("2024", "Druid", 13, ["Conjure Minor Elementals"], {"state": {"concentration": "Conjure Minor Elementals", "concLevel": 6}})
	ok("2024 Conjure Minor Elementals at 6: 4d8", str(SrdSpells.rider_of(ch, "Conjure Minor Elementals").dice) == "4d8", SrdSpells.rider_of(ch, "Conjure Minor Elementals"))
	ch.state.concLevel = 4
	ok("…at 4: 2d8", str(SrdSpells.rider_of(ch, "Conjure Minor Elementals").dice) == "2d8")
	ok("Fireball's size has no part in that", Area.of_spell(SrdSpells.find("Fireball", "2014"), 9).size == 20)

func _good() -> void:
	var on := func(y: String, n: String, more := {}) -> Dictionary:
		var ch := _pc(y, "Rogue", 5)
		ItemPlay.add_spell(ch, {"name": n, "by": "", "from": "", "hours": 1.0}.merged(more))
		return ch
	for y in ["2014", "2024"]:
		var f: Dictionary = on.call(y, "Foresight")
		ok(y + "'s Foresight: advantage on attacks, checks and saves", ["attack", "check", "save"].all(func(k): return ItemPlay.adv_for(f, k, "wis").size() == 1), ItemPlay.records(f))
		ok(y + "'s Holy Aura: on saves only", ItemPlay.adv_for(on.call(y, "Holy Aura"), "save", "dex").size() == 1 and ItemPlay.adv_for(on.call(y, "Holy Aura"), "check", "dex").is_empty())
		ok(y + "'s Mind Blank: immune to psychic", JSON.stringify(Rules.compute(on.call(y, "Mind Blank")).get("defenses", ItemPlay.mods(on.call(y, "Mind Blank")))).to_lower().contains("psychic"))
		ok(y + "'s True Seeing: truesight 120", JSON.stringify(Rules.compute(on.call(y, "True Seeing")).senses).contains("120"), Rules.compute(on.call(y, "True Seeing")).senses)
		ok(y + "'s Gaseous Form: advantage on DEX saves", ItemPlay.adv_for(on.call(y, "Gaseous Form"), "save", "dex").size() == 1)
		var hf: Dictionary = on.call(y, "Heroes' Feast", {"hp": 13, "hours": 24.0})
		ok(y + "'s Heroes' Feast: 13 more hit points", int(Rules.compute(hf).hitPoints.max) - int(Rules.compute(_pc(y, "Rogue", 5)).hitPoints.max) == 13, Rules.compute(hf).hitPoints)
		ok(y + "'s Heroes' Feast: advantage on WIS saves in 2014 only", ItemPlay.adv_for(hf, "save", "wis").size() == (1 if y == "2014" else 0))
		var gl: Dictionary = on.call(y, "Glibness")
		var r := {"d": 3, "line": ""}
		Play.least(gl, "cha", r)
		var w := {"d": 3, "line": ""}
		Play.least(gl, "wis", w)
		ok(y + "'s Glibness: a 3 is a 15 on Charisma, nowhere else", int(r.d) == 15 and str(r.line).contains("Glibness") and int(w.d) == 3, [r, w])
		var least := 20
		for k in 30:
			least = mini(least, int(Play.roll_d20(gl, "check", "cha").d))
		ok(y + "'s Glibness reaches the dice", least >= 15, least)
		ok("…and a check a player is asked for", int(Checks.roll_player(gl, {"ability": "cha", "skill": "Persuasion"}, 10, 2).d) == 15)
		var ea := InApp.buff_of("Enhance Ability", y)
		ok(y + "'s Enhance Ability: %d to pick from, one more a slot" % (6 if y == "2014" else 5), (ea.choose as Dictionary).size() == (6 if y == "2014" else 5) and int(ea.up) == 1, ea)
	ok("2024's Jump and Gaseous Form take one more a slot, 2014's don't", ["Jump", "Gaseous Form"].all(func(n): return int(InApp.buff_of(n, "2024").get("up", 0)) == 1 and int(InApp.buff_of(n, "2014").get("up", 0)) == 0))
	ok("2024's Freedom of Movement: a Swim Speed", JSON.stringify(ItemPlay.mods(on.call("2024", "Freedom of Movement"))).contains("swimming") and not JSON.stringify(ItemPlay.mods(on.call("2014", "Freedom of Movement"))).contains("swimming"))

# ---------- the DM's device ----------

# The DM's card for one spell at Sorrel, who has hp of 200 hit points.
func _at(hp: int, r: Dictionary, year: String, art := "bandit") -> Dictionary:
	var tk: Dictionary = net.ch.maps[0].tokens[1]
	tk.merge({"hp": hp, "hp_max": 200, "art": art}, true)
	HitCard.player_attack(self, th, {"who": "Wren", "to": "Sorrel", "to_id": "b1", "dmg": 0, "type": "", "crit": false, "save": false, "spell": true, "ed": year}.merged(r, true), net)
	var h := _hits()
	return h[-1] if h.size() else {}

func _dies() -> void:
	var ss = await _sheet(_pc("2014", "Wizard", 17))
	net.role = "host"
	var kill := {"attack": "Power Word Kill", "cond": [], "fail": "it dies with 100 hit points or fewer", "fate": {"hit": true, "how": ""}}
	var tk: Dictionary = net.ch.maps[0].tokens[1]
	var s := _at(100, kill, "2014")
	ok("2014 Power Word Kill at 100: it dies", int(tk.hp) == 0 and str(s.how) == "it dies", [tk.hp, s])
	var line: Dictionary = net.log_entry(str(s.log_id))
	ok("…its hit points aren't in History's line", not PlayHistory.for_player(line).has("hp") and int(line.taken) == 0 and str(CombatLog.words(PlayHistory.for_player(line), th)).contains("dies"), [PlayHistory.for_player(line), CombatLog.words(line, th)])
	s = _at(101, kill, "2014")
	ok("…at 101: nothing", int(tk.hp) == 101 and str(s.how).contains("no effect") and not s.options[s.pick].on, s)
	s = _at(100, {"attack": "Power Word Kill", "dmg": 70, "type": "psychic"}, "2024")
	ok("2024's at 100: it dies", int(tk.hp) == 0, [tk.hp, s])
	s = _at(101, {"attack": "Power Word Kill", "dmg": 70, "type": "psychic"}, "2024")
	ok("…at 101: the 12d12", int(tk.hp) == 31, [tk.hp, s])
	var stun := {"attack": "Power Word Stun", "cond": ["Stunned"], "fate": {"hit": true, "how": ""}}
	ok("Power Word Stun at 150: Stunned", _at(150, stun, "2014").get("cond", []) == ["Stunned"])
	s = _at(151, stun, "2014")
	ok("…at 151, 2014: nothing", not s.has("cond") and not s.options[s.pick].on, s)
	s = _at(151, stun, "2024")
	ok("…2024: speed 0", not s.has("cond") and s.options[s.pick].on and str(s.how).contains("speed 0"), s)
	var word := {"attack": "Divine Word", "save": true, "save_ab": "cha", "dc": 60, "half": false, "cond": [], "fail": "by its hit points", "cond_note": ""}
	for x in [[51, []], [50, ["Deafened"]], [40, ["Blinded", "Deafened"]], [30, ["Blinded", "Deafened", "Stunned"]]]:
		s = _at(x[0], word, "2014")
		ok("Divine Word at %d: %s" % [x[0], ", ".join(x[1]) if x[1].size() else "nothing"], s.get("cond", []) == x[1] and int(tk.hp) == x[0], s)
	s = _at(20, word, "2024")
	ok("…at 20 it dies, on a failed save only", int(tk.hp) == 0 and int(s.options[1].k) == 0, s)
	s = _at(120, word, "2024", "imp")
	ok("…a fiend goes home, whatever it has", str(s.get("fail", "")).contains("plane") and int(tk.hp) == 120, s)
	await _bye(ss)

func _harm() -> void:
	var ss = await _sheet(_pc("2014", "Cleric", 11))
	net.role = "host"
	var tk: Dictionary = net.ch.maps[0].tokens[1]
	var harm := {"attack": "Harm", "dmg": 50, "type": "necrotic", "save": true, "save_ab": "con", "dc": 60, "half": true, "cond": [], "fail": "its hit point maximum drops by as much"}
	var s := _at(120, harm, "2014")
	ok("Harm: the damage, and its maximum lower by as much", int(tk.hp) == 70 and int(tk.hp_max) == 150, tk)
	var holder: Node = root.get_node("HitCards/Box").get_child(-1)
	HitCard._dm_apply(self, th, net, s, holder, 1)
	ok("…\"It saved\": half, and its maximum again", int(tk.hp) == 95 and int(tk.hp_max) == 200, tk)
	HitCard._dm_apply(self, th, net, s, holder, 0)
	ok("…and back", int(tk.hp) == 70 and int(tk.hp_max) == 150, tk)
	_at(30, harm, "2014")
	ok("2014's never under 1 hit point", int(tk.hp) == 1, tk)
	_at(30, harm, "2024")
	ok("2024's goes to 0", int(tk.hp) == 0, tk)
	s = _at(120, {"attack": "Feeblemind", "dmg": 14, "type": "psychic", "save": true, "save_ab": "int", "dc": 60, "half": false, "cond": [], "fail": "its mind is broken"}, "2014")
	ok("2014 Feeblemind: the damage on a success too", int(s.options[1].k) == 14, s.options)
	await _bye(ss)

# ---------- the caster's side ----------

func _words() -> void:
	var ss = await _sheet(_pc("2014", "Wizard", 17, ["Power Word Kill", "Irresistible Dance", "Power Word Stun"]))
	var a := await _cast(ss, "Power Word Kill", 9)
	ok("2014 Power Word Kill goes to the DM, with no save", a.size() == 1 and a[0].save == false and a[0].has("fate") and not a[0].has("save_ab"), a)
	ok("…the caster hears the rule, no hit points", _said(ss).contains("100 hit points or fewer") and not _said(ss).contains("30"), _said(ss))
	a = await _cast(ss, "Irresistible Dance", 6)
	ok("2014 Irresistible Dance: no save, it dances", a.size() == 1 and a[0].save == false and str(a[0].fail).contains("dances"), a)
	ss.ch.spells[2]["save"] = "con"  # as an import may have it: the save that ends it, not one at the cast
	ss._changed()
	a = await _cast(ss, "Power Word Stun", 8)
	ok("Power Word Stun: no save at the cast", a.size() == 1 and a[0].save == false and not a[0].has("save_ab") and a[0].cond == ["Stunned"], a)
	await _bye(ss)

func _wall() -> void:
	for x in [["2014", "Wall of Fire", 4], ["2024", "Blade Barrier", 6], ["2014", "Fire Storm", 7], ["2024", "Tsunami", 8]]:
		var ss = await _sheet(_pc(x[0], "Druid", 17, [x[1]]))
		ss.placing = true
		net._out.clear()
		ss._cast(0, x[2])
		await _frames()
		if Lands._drawn(root):
			await _frames()
		var got := await _answer([{"kind": "token", "id": "b1", "name": "Sorrel"}, {"kind": "token", "id": "b2", "name": "Moss"}])
		await _frames()
		var a := _sent(net, "attack")
		ok("%s %s: one roll for each one ticked" % [x[0], x[1]], got and a.size() == 2 and [a[0].to_id, a[1].to_id] == ["b1", "b2"] and int(a[0].dmg) == int(a[1].dmg) and a[0].save, a)
		# Players ticked: their own save on their own device, the caster too (found 2026-12-27: they were dropped).
		net._out.clear()
		ss._cast(0, x[2])
		await _frames()
		if Lands._drawn(root):
			await _frames()
		got = await _answer([{"kind": "token", "id": "b1", "name": "Sorrel"}, {"kind": "player", "id": "dev-ash", "name": "Ash", "tk": {"id": "ash1", "name": "Ash"}}])
		await _frames()
		a = _sent(net, "attack")
		var hs := _sent(net, "hit")
		ok("%s %s: a player ticked gets it on their own device, with the save" % [x[0], x[1]], got and a.size() == 1 and a[0].to_id == "b1" and hs.size() == 1 and str(hs[0].h.to_dev) == "dev-ash" and str(hs[0].h.save_ab) == str(a[0].save_ab) and int(hs[0].h.dmg) == int(a[0].dmg) and hs[0].h.half == true, [a, hs])
		await _bye(ss)

# The map on this screen, for ui/area_place.gd.
var keeps := 0  # how many of its own the last one asked could keep safe
func _placer(what: Dictionary) -> String:
	for i in 40:
		await process_frame
		for p in root.find_children("*", "", true, false):
			if p.get_script() == load("res://ui/area_place.gd") and not p.is_queued_for_deletion():
				var title := str(p.spec.title)
				keeps = p.sculpt
				p._finish(what)
				await _frames()
				return title
	return ""

func _map(ss: Node) -> Node:
	Image.create(400, 400, false, Image.FORMAT_RGB8).save_png("user://t.png")
	net.ch.maps[0].merge({"map": "user://t.png", "grid": {"across": 20, "down": 20}}, true)
	net.shared_file = "t.png"
	ss.placing = true
	var mv = load("res://ui/map_view.gd").new().setup(net.ch, th)
	root.add_child(mv)
	await _frames()
	return mv

static func _spot(monsters: Array, allies := [], safe := {}) -> Dictionary:
	return {"origin": Vector2(3, 3), "mid": Vector2(3, 3), "from": null, "monsters": monsters, "allies": allies, "safe": safe, "feet": 40, "shape": "sphere", "area": {}}

func _swarm() -> void:
	var ss = await _sheet(_pc("2024", "Wizard", 17, ["Meteor Swarm"], {"features": [{"name": "Sculpt Spells"}]}))
	var mv = await _map(ss)
	var b1 := {"id": "b1", "name": "Sorrel"}
	var b2 := {"id": "b2", "name": "Moss"}
	net._out.clear()
	ss._cast(0, 9)
	var t1 := await _placer(_spot([b1], [{"id": "me1", "name": "Wren", "me": true}], {"me1": true}))
	var kept := [keeps]
	var t2 := await _placer(_spot([b1, b2]))
	kept.append(keeps)
	await _placer({"cancel": true})
	await _frames(20)
	ok("Meteor Swarm asks for its points", t1.contains("point 1 of 4") and t2.contains("point 2 of 4"), [t1, t2])
	var areas: Array = net.combat_log.filter(func(e): return str(e.get("k", "")) == "area" and str(e.get("name", "")) == "Meteor Swarm")
	ok("…a creature in two of them is hit once", areas.map(func(e): return e.in_ids) == [["b1"], ["b2"]], areas)
	ok("…an evoker's Sculpt Spells counts over all of them", kept == [10, 9], kept)
	ok("…one roll, said once", ss.rolled.filter(func(d): return str(d).begins_with("20d6")).size() == 2 and areas.filter(func(e): return e.has("rolls")).size() == 1, [ss.rolled, areas])
	mv.queue_free()
	await _bye(ss)

func _lights() -> void:
	var ss = await _sheet(_pc("2024", "Cleric", 15, ["Conjure Celestial"]))
	var mv = await _map(ss)
	ss.ch.state["damage"] = 60
	net._out.clear()
	ss._cast(0, 8)
	await _placer(_spot([{"id": "b1", "name": "Sorrel"}], [{"id": "me1", "name": "Wren", "me": true}], {"me1": true}))
	await _frames(20)
	ok("Conjure Celestial: 7d12 at level 8, 5d12 and the modifier to who's left out of the Searing Light", ss.rolled.has("7d12") and ss.rolled.has("5d12+3"), ss.rolled)
	ok("…who has the hit points", int(ss.ch.state.damage) < 60 and _said(ss).contains("Healing Light"), [ss.ch.state.get("damage"), _said(ss)])
	ss.placing = false
	ss.says = ["Healing Light"]
	var was := int(ss.ch.state.damage)
	ss.roll_later(0)
	await _frames()
	await _answer([{"kind": "me", "id": "", "name": "You"}])
	await _frames()
	ok("…again later: which light first", ss.asked[-1][1] == ["Searing Light", "Healing Light"] and int(ss.ch.state.damage) < was, [ss.asked, ss.ch.state.damage])
	mv.queue_free()
	await _bye(ss)

func _fey() -> void:
	var ss = await _sheet(_pc("2024", "Druid", 13, ["Conjure Fey"]))
	var a := await _cast(ss, "Conjure Fey", 6)
	ok("2024 Conjure Fey: its hit frightens", a.size() == 1 and a[0].get("cond", []) == ["Frightened"] and int(a[0].get("cond_left", 0)) == 1, a)
	ok("…and it's the bonus action later", SrdSpells.again_cost(ss.ch, "Conjure Fey") == "bonus")
	net._out.clear()
	ss.roll_later(0)
	await _frames(12)
	a = _sent(net, "attack")
	ok("…with an attack of its own, that frightens too", a.size() == 1 and a[0].has("roll") and a[0].get("cond", []) == ["Frightened"], a)
	await _bye(ss)

func _strike() -> void:
	for x in [["radiant", ["4d6", "6d6"]], ["fire", ["6d6", "4d6"]]]:
		var ss = await _sheet(_pc("2014", "Cleric", 13, ["Flame Strike"]))
		ss.says = [x[0]]
		await _cast(ss, "Flame Strike", 7)
		ok("2014 Flame Strike at 7, the %s grows" % x[0], ss.rolled.slice(0, 2) == x[1], ss.rolled)
		await _bye(ss)

func _feast() -> void:
	var ss = await _sheet(_pc("2024", "Cleric", 11, ["Heroes' Feast"]))
	var hp := int(Rules.compute(ss.ch).hitPoints.max)
	ss._cast(0, 6)
	await _frames()
	await _answer([{"kind": "me", "id": "", "name": "You"}])
	await _frames(20)
	var r: Dictionary = ItemPlay.records(ss.ch)[0] if ItemPlay.records(ss.ch).size() else {}
	ok("Heroes' Feast: 2d10 more hit points for a day", ss.rolled == ["2d10"] and int(Rules.compute(ss.ch).hitPoints.max) - hp == int(r.get("hp", -1)) and float(r.get("hours", 0)) == 24.0, [ss.rolled, r])
	await _bye(ss)

func _minor() -> void:
	var ss = await _sheet(_pc("2024", "Druid", 13, ["Conjure Minor Elementals"], {"state": {"concentration": "Conjure Minor Elementals", "concLevel": 5}}))
	ss.says = ["cold"]
	var rr: Dictionary = await ss._rider_roll({"kind": "spell", "name": "Fire Bolt", "type": "fire"}, false)
	ok("2024 Conjure Minor Elementals: with a spell's attack, 3d8 of the type picked", ss.rolled == ["3d8"] and rr.parts.size() == 1 and str(rr.parts[0].type) == "cold", [ss.rolled, rr])
	net.ch.maps[0].tokens[1].c = 9
	rr = await ss._rider_roll({"kind": "spell", "name": "Fire Bolt", "type": "fire"}, false)
	ok("…not on one 40 ft away", int(rr.add) == 0 and str(rr.lines).contains("15 ft"), rr)
	await _bye(ss)
